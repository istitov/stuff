"""Offline tests for nvchecker baselines shared with Gentoo."""

import io
import json
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import tree_baseline


class TreeBaselineTests(unittest.TestCase):
    def test_branch_live_does_not_hide_releases(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for pv in ("6.9999", "6.12.9999-r1"):
                (root / f"pkg-{pv}.ebuild").write_text("\tinherit git-r3\n")
            for pv in ("9", "6.12.1", "1.9999", "9999-r1"):
                (root / f"pkg-{pv}.ebuild").write_text("# inherit git-r3\n")
            released = tree_baseline._released_ebuilds(root, "pkg")
            self.assertEqual({pv for pv, _ in released}, {"9", "6.12.1", "1.9999"})

    def test_gtk2_feed_ignores_gtk3_but_counts_gentoo_gtk2_updates(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            scripts = root / "stuff/scripts/nvchecker"
            scripts.mkdir(parents=True)
            (scripts / "nvchecker.toml").write_text('["x11-libs/gtk+"]\nsource = "regex"\n')
            gentoo = root / "gentoo"
            (gentoo / "profiles").mkdir(parents=True)
            local = root / "stuff/x11-libs/gtk+"
            master = gentoo / "x11-libs/gtk+"
            local.mkdir(parents=True)
            master.mkdir(parents=True)
            (local / "gtk+-2.24.33-r100.ebuild").touch()
            (master / "gtk+-3.24.52.ebuild").touch()

            def baseline():
                with (
                    patch.object(tree_baseline, "__file__", str(scripts / "tree_baseline.py")),
                    patch.object(sys, "argv", ["tree_baseline", "--gentoo", str(gentoo)]),
                    redirect_stdout(io.StringIO()) as output,
                ):
                    self.assertEqual(tree_baseline.main(), 0)
                return json.loads(output.getvalue())["data"]["x11-libs/gtk+"]["version"]

            self.assertEqual(baseline(), "2.24.33")
            (master / "gtk+-2.24.34.ebuild").touch()
            self.assertEqual(baseline(), "2.24.34")
