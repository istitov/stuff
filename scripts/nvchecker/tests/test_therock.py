"""Public AMD directory listings without network access."""

import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import release_audit
from therock import INSTALLERS, PACKAGE, SDKS


def links(*names):
    return "".join(f'<a href="{name}">{name}</a>' for name in names).encode()


def tarballs(*names):
    files = [{"name": n, "mtime": 1.0} for n in names]
    return ("const files = " + json.dumps(files) + ";").encode()


class TheRockTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.pkg = self.root / PACKAGE
        self.pkg.mkdir(parents=True)
        for pv in ("7.14.1-r1", "10.0.0", "10.2.0"):
            (self.pkg / f"therock-bin-{pv}.ebuild").touch()
        (self.pkg / "Manifest").write_text(
            "DIST rocm-installer-7.14.1-9.run 111\n"
            "DIST rocm-installer-10.0.0-1.run 111\n"
            "DIST therock-dist-linux-gfx90a-10.2.0.tar.gz 222\n"
            "DIST therock-dist-linux-gfx101X-dgpu-10.2.0.tar.gz 222\n"
        )
        self.pages = {
            INSTALLERS: links("rocm-rel-7.14.1/", "rocm-rel-10.0/", "rocm-rel-7.140/"),
            INSTALLERS + "rocm-rel-7.14.1/": links("rocm-installer-7.14.1-9.run"),
            INSTALLERS + "rocm-rel-10.0/": links("rocm-installer-10.0.0-1.run"),
            SDKS: tarballs(
                "therock-dist-linux-gfx90a-10.2.0.tar.gz",
                "therock-dist-linux-gfx101X-dgpu-10.2.0.tar.gz",
                "therock-dist-linux-gfx90a-tests-10.2.4.tar.gz",
                "therock-dist-linux-gfx90a-10.2.5rc1.tar.gz",
            ),
        }

    def scan(self):
        config = {PACKAGE: {"source": "github", "github": "ROCm/TheRock"}}
        with patch.object(
            release_audit, "get", side_effect=self.pages.__getitem__
        ) as get:
            rows = release_audit.scan(config, self.root, None, {}, 1)
        self.assertEqual(
            sum(call.args == (INSTALLERS,) for call in get.call_args_list), 1
        )
        return rows

    def test_published_without_tag(self):
        self.assertEqual([r["status"] for r in self.scan()], ["current"] * 3)
        self.pages[INSTALLERS] += links("rocm-rel-7.14.2/", "rocm-rel-7.14.3-rc/")
        self.pages[INSTALLERS + "rocm-rel-7.14.2/"] = links(
            "rocm-installer-7.14.2-2.run",
            "rocm-installer-7.14.9-2.run.sig",
            "rocm-installer-7.14.3-rc1.run",
            "rocm-installer-8.0.0-2.run",
        )
        rows = self.scan()
        output = io.StringIO()
        with redirect_stdout(output):
            release_audit.report(rows, [])
        self.assertIn("7.14.1 -> 7.14.2 (installer build 2)", output.getvalue())

    def test_build_numbers_are_numeric_and_distinct_from_patch_versions(self):
        self.pages[INSTALLERS + "rocm-rel-7.14.1/"] += links(
            "rocm-installer-7.14.1-10.run"
        )
        row = next(r for r in self.scan() if r["status"] == "artifact")
        self.assertEqual(row["target"], "")
        self.assertIn("build 9 -> 10", row["detail"])

    def test_incomplete_listing_never_reports_current(self):
        self.pages[INSTALLERS] += links("rocm-rel-7.14.2/")
        self.pages[SDKS] = b"<html>not an SDK listing</html>"
        rows = {r["current"]: r["status"] for r in self.scan()}
        self.assertEqual(
            rows, {"7.14.1": "failed", "10.0.0": "current", "10.2.0": "failed"}
        )

    def test_missing_installer_and_partial_family_rollout(self):
        self.pages[INSTALLERS + "rocm-rel-10.0/"] = links("rocm-installer-10.0.0-2.run")
        self.pages[SDKS] = tarballs(
            "therock-dist-linux-gfx90a-10.2.0.tar.gz",
            "therock-dist-linux-gfx101X-dgpu-10.2.0.tar.gz",
            "therock-dist-linux-gfx90a-10.2.1.tar.gz",
        )
        rows = self.scan()
        self.assertTrue(
            any("shipped AMD artifact missing" in r["detail"] for r in rows)
        )
        row = next(r for r in rows if r["target"] == "10.2.1")
        self.assertIn("gfx101X-dgpu", row["detail"])
