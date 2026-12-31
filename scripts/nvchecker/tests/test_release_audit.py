"""Offline regression tests for retained versions and independent yank detection."""

import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import release_audit as audit

PYPI = {"source": "pypi", "pypi": "example"}


def check(pvs, tags, *, conf=PYPI, other=(), latest="", consumers=None, withdrawn=()):
    return list(audit.audit("cat/pkg", conf, pvs, other, latest, consumers or {},
                            set(tags), set(withdrawn)))


class ReleaseTests(unittest.TestCase):
    def test_held_major(self):
        rows = check(["0.0.9-r2"], ["0.0.9", "0.0.10", "0.0.11rc1", "2.0.1"],
                     latest="2.0.1", other=["2.0.1"])
        self.assertEqual(rows, [("maintenance", "0.0.9", "0.0.10", "")])

    def test_gentoo_only_covers_its_own_line(self):
        tags = ["1.2.9", "1.2.10", "1.3.0", "1.3.1"]
        rows = check(["1.2.9-r1", "1.3.0"], tags, other=["1.2.10-r3"], latest="1.3.1")
        self.assertEqual([r[0] for r in rows], ["gentoo", "latest"])
        self.assertEqual(check(["1.2.9"], tags, other=["1.3.0"])[0][0], "maintenance")

    def test_old_branch_defaults_to_rollback(self):
        rows = check(["1.2.1", "1.2.2-r10", "2.0.0"], ["1.2.2", "1.2.3", "2.0.0"])
        self.assertEqual(rows[0], ("rollback", "1.2.2", "1.2.3", ""))

    def test_minor_hint_preserves_patch_results(self):
        pvs = ["3.6.1", "3.7.2-r1", "5.0.1"]
        tags = [*pvs, "3.7.2", "3.7.3", "3.8.0", "3.9.0", "3.10.0rc1", "5.1.0"]
        rows = check(pvs, tags, withdrawn=["3.9.0"])
        self.assertIn(("rollback", "3.7.2", "3.7.3", ""), rows)
        self.assertEqual([r for r in rows if r[0] == "minor"],
                         [("minor", "3.7.2", "3.8.0", "")])
        report = [{"package": "cat/test", "status": "minor", "current": "3.7.2",
                   "target": "3.8.0", "detail": ""}]
        output = io.StringIO()
        with redirect_stdout(output):
            audit.report(report, [])
        self.assertEqual(output.getvalue(), "")
        with redirect_stdout(output):
            audit.report(report, [], details=True)
        self.assertIn("3.7.2 -> 3.8.0", output.getvalue())

    def test_minor_hint_obeys_caps_and_gentoo_coverage(self):
        pvs = ["3.7.3", "5.0.1"]
        tags = [*pvs, "3.8.0", "3.9.0"]
        caps = {"client": [("<", "3.9", "")]}
        rows = check(pvs, tags, consumers=caps)
        self.assertIn(("minor", "3.7.3", "3.8.0", "client"), rows)
        for kwargs in ({"consumers": caps, "other": ["3.8.0-r1"]},
                       {"consumers": {"client": [("<", "3.8", "")]}},
                       {"conf": {**PYPI, "ignored": "3.8.0 3.9.0"}}):
            with self.subTest(kwargs=kwargs):
                self.assertFalse(any(r[0] == "minor" for r in check(pvs, tags, **kwargs)))

    def test_consumer_cap_selects_newest_permitted_patch(self):
        rows = check(["0.12.9", "1.0.1"], ["0.12.9", "0.12.10", "0.12.11", "1.0.1"],
                     consumers={"other": [("<", "0.13", "")],
                                "aiofile": [(">=", "0.12", ""), ("<", "0.12.11", "")]})
        self.assertEqual(rows[0], ("maintenance", "0.12.9", "0.12.10", "aiofile"))

    def test_pin_and_blocker(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pkg = root / "cat/consumer"
            pkg.mkdir(parents=True)
            (pkg / "consumer-1.2.3-r1.ebuild").write_text(
                'RDEPEND="~cat/pkg-${PV}[python] !~cat/pkg-1.2.4" # <cat/pkg-1.2.0\n'
            )
            constraints = audit.constraints(root)["cat/pkg"]
        rows = check(["1.2.3"], ["1.2.3", "1.2.4"], consumers=constraints)
        self.assertEqual(rows[0], ("pinned", "1.2.3", "1.2.4", "cat/consumer-1.2.3-r1"))

    def test_star_pin_stops_at_component_boundary(self):
        pin = {"pinner": [("=", "1.2", "*")]}
        self.assertTrue(audit.accepts(pin["pinner"], audit.version("1.2.5")))
        self.assertFalse(audit.accepts(pin["pinner"], audit.version("1.20.0")))
        rows = check(["1.2.9", "1.20.0"], ["1.2.9", "1.2.10", "1.20.0"], consumers=pin)
        self.assertEqual(rows[0], ("maintenance", "1.2.9", "1.2.10", "pinner"))

    def test_all_retained_versions_checked_independently(self):
        rows = check(["18.1.0-r2", "19.0.1-r2", "19.0.2", "19.1.0"],
                     ["18.1.0", "18.1.1", "19.0.1", "19.0.2", "19.1.0"],
                     withdrawn=["18.1.0", "19.0.1"], latest="19.1.0", other=["18.1.1"])
        self.assertEqual([r for r in rows if r[0] == "withdrawn"], [
            ("withdrawn", "18.1.0-r2", "18.1.1", "https://pypi.org/project/example/18.1.0/"),
            ("withdrawn", "19.0.1-r2", "19.0.2", "https://pypi.org/project/example/19.0.1/"),
        ])

    def test_partial_yank_and_empty_release(self):
        data = {"releases": {"1.0.0": [{"yanked": True}, {"yanked": False}],
                             "1.0.1": [], "1.0.2": [{"yanked": True}]}}
        with patch.object(audit, "get", return_value=json.dumps(data).encode()):
            tags, yanked = audit.history(("pypi", "example"))
        self.assertEqual(tags, {"1.0.0", "1.0.2"})
        self.assertEqual(yanked, {"1.0.2"})
        self.assertEqual(check(["1.0.0"], tags, withdrawn=yanked)[0][0], "current")

    def test_filter_does_not_hide_withdrawal(self):
        rows = check(["1.0.0_p1-r2"], ["1.0.0.post1", "1.0.0.post2", "2.0.0"],
                     conf={**PYPI, "exclude_regex": r".*post1"}, withdrawn=["1.0.0.post1"])
        self.assertEqual(rows[0][:3], ("withdrawn", "1.0.0_p1-r2", "1.0.0.post2"))

    def test_build_ids_snapshots_and_date_post_releases(self):
        branches = audit.branches(["1.2.3-r4", "1.2.3_p20260810"])
        self.assertEqual(str(branches[1, 2]), "1.2.3")
        dated = audit.branches(["1.2.3_p20260810"], "dev-python/tokenspeed-triton-bin")
        self.assertEqual(str(dated[1, 2]), "1.2.3.post20260810")
        cudnn = audit.branches(["9.4.0.123-r1"], "dev-libs/cudnn")
        self.assertEqual(str(cudnn[9, 4]), "9.4.0")

    def test_releases_ignore_drafts_and_previews(self):
        data = [
            {"tag_name": "v1.0.3", "prerelease": False, "draft": True},
            {"tag_name": "v1.0.2", "prerelease": True, "draft": False},
            {"tag_name": "v1.0.1", "prerelease": False, "draft": False},
        ]
        with patch.object(audit, "get", return_value=json.dumps(data).encode()):
            actual = audit.history(("releases", "owner/project"))
        self.assertEqual(actual, ({"v1.0.1"}, set()))

    def test_release_pagination_stops_after_all_retained_lines(self):
        project = ("cat/pkg", {"prefix": "v"}, ["1.0.1", "2.0.0-r1"])

        def page(tag):
            return json.dumps([{"tag_name": tag, "prerelease": False, "draft": False}] * 100)

        with patch.object(audit, "get", side_effect=[page("v2.0.0"), page("v1.0.1")]) as get:
            tags, _ = audit.history(("releases", "owner/project"), [project])
        self.assertEqual(tags, {"v1.0.1", "v2.0.0"})
        self.assertEqual(get.call_count, 2)

    def test_exact_pin_stays_visible_when_latest_matches(self):
        rows = check(["1.0.0"], ["1.0.0", "1.0.1"], latest="1.0.1",
                     consumers={"parent": [("~", "1.0.0", "")]})
        self.assertEqual(rows[0], ("pinned", "1.0.0", "1.0.1", "parent"))

    def test_git_filter_before_rewrite_and_no_preview(self):
        conf = {"source": "github", "include_regex": r"^pkg-v.*", "prefix": "pkg-v",
                "from_pattern": "_", "to_pattern": "."}
        tags = ["pkg-v1_2_1", "pkg-v1_2_2", "pkg-v1_2_3-0", "pkg-v1_2_4rc1", "v1.2.9"]
        self.assertEqual(check(["1.2.1"], tags, conf=conf)[0][:3],
                         ("maintenance", "1.2.1", "1.2.2"))

    def test_tags_without_peeled_objects(self):
        refs = b"abc refs/tags/v1.0.0\x00caps\ndef refs/tags/v1.0.0^{}\n"
        with patch.object(audit, "get", return_value=refs):
            self.assertEqual(audit.history(("git", "https://example.org/a.git")),
                             ({"v1.0.0"}, set()))

    def test_missing_source_version_is_not_current(self):
        self.assertEqual(check(["1.2.4"], ["1.2.5"])[0][0], "unverified")


class RunnerTests(unittest.TestCase):
    def test_shared_source_and_failure_isolation(self):
        config = {"cat/a": PYPI, "cat/b": PYPI, "cat/c": {**PYPI, "pypi": "other"}}
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for atom in config:
                pkg = root / atom
                pkg.mkdir(parents=True)
                for pv in ["1.2.3-r2", "9999-r1"]:
                    (pkg / f"{pkg.name}-{pv}.ebuild").touch()
            with patch.object(audit, "history", side_effect=[
                ({"1.2.3", "1.2.4"}, set()), OSError("private detail"),
            ]) as get:
                rows = audit.scan(config, root, None, {}, 1)
        self.assertEqual(get.call_count, 2)
        self.assertEqual([r["status"] for r in rows], ["maintenance", "maintenance", "failed"])
        self.assertNotIn("private detail", str(rows))
        output = io.StringIO()
        with redirect_stdout(output):
            audit.report(rows, rows)
        self.assertEqual(output.getvalue(), "")
        with redirect_stdout(output):
            audit.report(rows, [])
        self.assertIn("cat/a 1.2.3 -> 1.2.4", output.getvalue())
        self.assertIn("cat/c (OSError)", output.getvalue())
