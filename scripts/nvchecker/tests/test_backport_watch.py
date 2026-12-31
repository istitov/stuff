"""Offline monitoring checks."""

import io
import json
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import backport_watch as watch


class WatchTests(unittest.TestCase):
    def test_auth_is_optional_and_not_redirected(self):
        for token in ("", "dummy"):
            with (
                self.subTest(token=token),
                patch.dict(os.environ, {"GITHUB_TOKEN": token}),
                patch.object(watch, "urlopen", return_value=io.BytesIO(b"{}")) as fetch,
            ):
                self.assertEqual(watch.github("owner/repo/pulls/8"), {})
                request = fetch.call_args.args[0]
                self.assertEqual(request.host, "api.github.com")
                self.assertNotIn("Authorization", request.headers)
                self.assertEqual(
                    request.get_header("Authorization"),
                    "Bearer dummy" if token else None,
                )

    def test_inventory(self):
        records = json.loads((watch.HERE / "security_backports.json").read_text())
        baseline = json.loads((watch.HERE / "backport_watch.json").read_text())
        self.assertEqual(set(watch.watches(records, watch.ROOT)), set(baseline))

    def test_alternative_rpc_proposal(self):
        key = "ggml-org/llama.cpp/pulls/34105"
        records = json.loads((watch.HERE / "security_backports.json").read_text())
        targets = watch.watches(records, watch.ROOT)
        self.assertEqual(targets[key], {"sci-misc/llama-cpp"})
        self.assertNotIn(key, watch.watches([], watch.ROOT))
        baseline = {key: ["open", "a" * 40]}
        for state, merged, head, status in (
            ("open", False, "a", "ok"),
            ("open", False, "b", "info"),
            ("closed", False, "a", "review"),
            ("closed", True, "a", "review"),
            ("open", False, "?", "error"),
        ):
            data = {
                "url": watch.API + key,
                "state": state,
                "merged": merged,
                "merge_commit_sha": "f" * 40,
                "head": {"sha": head * 40},
            }
            with (
                self.subTest(data=data),
                patch.object(watch, "github", return_value=data),
            ):
                (row,) = watch.compare({key: targets[key]}, baseline)
                self.assertEqual(row["status"], status)

    def test_cli_flags_replacement(self):
        baseline = json.loads((watch.HERE / "backport_watch.json").read_text())
        key = "ggml-org/llama.cpp/pulls/34105"
        for state, expected in (("open", 0), ("merged", 1)):
            current = {**baseline, key: [state, baseline[key][1]]}
            with (
                self.subTest(state=state),
                patch.object(sys, "argv", ["backport_watch.py"]),
                patch.object(watch, "observe", side_effect=current.__getitem__),
                patch("builtins.print"),
            ):
                self.assertEqual(watch.main(), expected)

    def test_pr(self):
        key = "a/b/pulls/42"
        data = {"url": watch.API + key, "head": {"sha": "a" * 40}}
        for state, merged, expected in (
            ("open", False, "open"),
            ("closed", False, "closed"),
            ("closed", True, "merged"),
        ):
            data.update(state=state, merged=merged, merge_commit_sha="b" * 40)
            with patch.object(watch, "github", return_value=data):
                self.assertEqual(
                    watch.observe(key), [expected, ("b" if merged else "a") * 40]
                )

    def test_head_movement_does_not_fail_cli(self):
        for key in ("ggml-org/llama.cpp/pulls/35110", f"{watch.PLUGIN}/git/trees/HEAD"):
            current = json.loads((watch.HERE / "backport_watch.json").read_text())
            current[key][-1] = "0" * 40
            with (
                self.subTest(key=key),
                patch.object(sys, "argv", ["backport_watch.py"]),
                patch.object(watch, "observe", side_effect=current.__getitem__),
                patch("builtins.print") as output,
            ):
                self.assertEqual(watch.main(), 0)
                self.assertEqual(output.call_args.args[0], "info")

    def test_gitlink(self):
        key = f"{watch.PLUGIN}/git/trees/HEAD"
        data = {
            "truncated": False,
            "tree": [
                {
                    "path": "vgmstream",
                    "type": "commit",
                    "mode": "160000",
                    "sha": "b" * 40,
                }
            ],
        }
        with patch.object(watch, "github", return_value=data):
            self.assertEqual(watch.observe(key), ["b" * 40])
        data["tree"].clear()
        with (
            patch.object(watch, "github", return_value=data),
            self.assertRaises(ValueError),
        ):
            watch.observe(key)

    def test_published_events(self):
        span = {"type": "ECOSYSTEM", "events": [{"last_affected": "1"}]}
        data = {"affected": [{"ranges": [span]}]}
        with patch.object(watch, "advisory", return_value=data):
            self.assertEqual(watch.observe("id"), [])
            span["events"].append({"fixed": "2"})
            self.assertEqual(watch.observe("id"), ["ECOSYSTEM 2"])
            data["withdrawn"] = "2026-12-30"
            self.assertEqual(watch.observe("id"), ["withdrawn"])

    def test_delta(self):
        targets = {k: {"cat/pkg"} for k in ("new", "changed", "failed", "same")}
        baseline = {k: [] for k in ("old", "changed", "failed", "same")}

        def fetch(key):
            if key == "failed":
                raise TimeoutError("offline")
            return ["open", "c" * 40] if key == "changed" else []

        with patch.object(watch, "observe", side_effect=fetch):
            result = watch.compare(targets, baseline)
        self.assertEqual(
            {r["source"]: r["status"] for r in result},
            {
                "old": "obsolete",
                "new": "review",
                "same": "ok",
                "changed": "review",
                "failed": "error",
            },
        )
