"""Offline checks for literal GitHub archive pins in retained recipes."""

import json
import subprocess
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path
from unittest.mock import Mock

HERE = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(HERE))
import snapshot_history as history

ATOM = "sci-libs/nexus"
CONF = {"source": "github", "github": "nexusformat/code"}
SHA = "a" * 40
RECIPE = f'COMMIT="{SHA}"\n' + 'SRC_URI="https://github.com/nexusformat/code/archive/${COMMIT}.tar.gz"\n'


def echo_commit(url):
    return json.dumps({"sha": url.rsplit("/", 1)[-1]}).encode()


class SnapshotTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        (self.root / ATOM).mkdir(parents=True)

    def write(self, text, pv="1.0_p20250101"):
        (self.root / ATOM / f"nexus-{pv}.ebuild").write_text(text)

    def test_supported_recipes(self):
        config = tomllib.loads((HERE / "nvchecker.toml").read_text())
        for atom in ("dev-lang/tcc", "media-libs/jxrlib", ATOM, "sci-ml/kineto", "dev-libs/pocketfft"):
            with self.subTest(atom=atom):
                self.assertTrue(history.supports(atom))
                rows = history.check(HERE.parents[1], atom, config[atom], echo_commit)
                self.assertTrue(rows)
                self.assertEqual({row[1] for row in rows}, {"verified"})
        self.assertFalse(history.supports("sci-libs/other"))

    def test_retained_revisions_and_live(self):
        self.write(RECIPE)
        self.write(RECIPE.replace(SHA, "b" * 40), "1.0_p20250101-r2")
        self.write("inherit git-r3", "9999-r1")
        get = Mock(side_effect=echo_commit)
        rows = history.check(self.root, ATOM, CONF, get)
        self.assertEqual([row[2] for row in rows], ["1.0_p20250101", "1.0_p20250101-r2"])
        self.assertEqual(get.call_count, 2)
        get.assert_any_call(f"https://api.github.com/repos/nexusformat/code/commits/{SHA}")
        self.assertTrue(all(r[:2] == (ATOM, "verified") and r[3] == "" for r in rows))

    def test_invalid_source_never_fetched_or_sourced(self):
        marker = self.root / "marker"
        get = Mock()
        for recipe in (
            RECIPE.replace(SHA, SHA[:12]),
            RECIPE.replace("nexusformat/code", "another/project"),
            RECIPE.replace(SHA, f"$(touch {marker})"),
            RECIPE + f"COMMIT={'b' * 40}\n",
            RECIPE + "if use test; then COMMIT=other; fi\n",
            "# " + RECIPE,
            RECIPE.replace("${COMMIT}", "${OTHER}"),
        ):
            self.write(recipe)
            self.assertEqual(history.check(self.root, ATOM, CONF, get)[0][1], "unverified")
        self.assertFalse(marker.exists())
        get.assert_not_called()

    def test_response_must_match_exactly_and_errors_are_redacted(self):
        self.write(RECIPE)
        different = json.dumps({"sha": SHA[:-1] + "b"}).encode()
        self.assertEqual(history.check(self.root, ATOM, CONF, lambda _: different)[0][1], "unverified")
        for get in (Mock(return_value=b"secret"), Mock(return_value=b"{}"),
                    Mock(side_effect=subprocess.CalledProcessError(22, "secret"))):
            row = history.check(self.root, ATOM, CONF, get)[0]
            self.assertEqual(row[1], "failed")
            self.assertNotIn("secret", str(row))
