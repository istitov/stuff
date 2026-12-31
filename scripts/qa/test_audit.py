import hashlib
import io
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path
from subprocess import CompletedProcess
from unittest.mock import patch

import distfiles
from distfiles import probe, tag_of
from inventory import manifest, sources, verify
from regressions import findings


class TestAudit(unittest.TestCase):
    def test_branches_and_renames(self):
        meta = {
            "EAPI": "8",
            "SRC_URI": "ui? ( https://a/b -> ui.tar ) !ui? ( mirror+https://b/cli.tar )",
        }
        self.assertEqual(
            list(sources(meta)),
            [("ui.tar", "https://a/b"), ("cli.tar", "https://b/cli.tar")],
        )

    def test_bundle_mirrors(self):
        for base in (
            "raw.githubusercontent.com/istitov/extra-stuff",
            "codeberg.org/istitov/extra-stuff/raw/tag",
            "gitlab.com/istitov/extra-stuff/-/raw",
        ):
            self.assertEqual(
                tag_of(f"https://{base}/llama-swap-287-r0-0/a/b/c.tar.xz"),
                "llama-swap-287-r0-0",
            )
        self.assertIsNone(tag_of("https://github.com/other/extra-stuff/test"))

    def test_manifest(self):
        with tempfile.TemporaryDirectory() as tmp:
            f = Path(tmp) / "file"
            digest = hashlib.sha512(b"abc").hexdigest()
            m = Path(tmp) / "Manifest"
            m.write_text("DIST file 3 SHA512 " + digest + "\n")
            expected = dict(manifest(m))["file"]
            self.assertEqual(verify(f, expected), "uncached")
            for data, status in [
                (b"abc", "verified"),
                (b"bad", "hash-mismatch"),
                (b"", "size-mismatch"),
            ]:
                f.write_bytes(data)
                self.assertEqual(verify(f, expected), status)
            m.write_text("DIST ../outside 3 SHA512 abc\n")
            with self.assertRaises(ValueError):
                list(manifest(m))

    @patch("distfiles.subprocess.run")
    def test_head_fallback(self, run):
        for code in ("404", "200", "206"):
            run.side_effect = [
                CompletedProcess([], 0, "405"),
                CompletedProcess([], 63, code),
            ]
            self.assertEqual(probe("https://test.invalid/file"), code)
        self.assertEqual(probe("file:///etc/hosts"), "unsupported")

    def test_findings(self):
        item = '{"__class__":"X","version":"1"}'
        self.assertEqual(
            findings([item]), findings(['{"version":"1","__class__":"X"}'])
        )
        self.assertTrue(findings([item, item]) - findings([item]))
        self.assertTrue(findings([item.replace("1", "2")]) - findings([item]))
        with self.assertRaises(ValueError):
            findings(["{}"])

    @patch("sys.argv", ["distfiles.py", "--tags", "--remote", "bundles"])
    @patch("distfiles.catalog")
    @patch("distfiles.subprocess.check_output")
    @patch("distfiles.probe")
    def test_publication(self, probe_url, ls_remote, catalog):
        a = "https://raw.githubusercontent.com/istitov/extra-stuff/v1/a/b"
        b = "https://codeberg.org/istitov/extra-stuff/raw/tag/v1/a/b"
        catalog.return_value = (
            {"b": {a: None, b: None}},
            {"b": (0, {})},
            {"b": {"a/b"}},
        )
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            ls_remote.return_value = "hash\trefs/tags/v1\n"
            probe_url.side_effect = ["200", "404"]
            self.assertEqual(distfiles.main(), 0)
            probe_url.side_effect = ["404", "404"]
            self.assertEqual(distfiles.main(), 1)
            ls_remote.return_value = "hash\trefs/tags/v10\n"
            probe_url.side_effect = ["200", "200"]
            self.assertEqual(distfiles.main(), 1)
