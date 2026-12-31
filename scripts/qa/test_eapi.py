import hashlib
import tempfile
import unittest
from pathlib import Path

from eapi import blockers


class EapiTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.master = self.root / "master"
        for root in self.root, self.master:
            (root / "eclass").mkdir(parents=True, exist_ok=True)

    def eclass(self, root, name, text):
        data = text.encode()
        (root / "eclass" / f"{name}.eclass").write_bytes(data)
        return f"{name}\t{hashlib.md5(data).hexdigest()}"

    def test_support(self):
        entries = [
            self.eclass(self.master, "legacy", "# @SUPPORTED_EAPIS: 7 8\n"),
            self.eclass(self.master, "current", "# @SUPPORTED_EAPIS: 8 9\n"),
            self.eclass(self.root, "unknown", "# no declaration\n"),
        ]
        meta = {"_eclasses_": "\t".join(entries)}
        self.assertEqual(blockers(self.root, self.master, meta), ("legacy", "unknown"))
        self.assertEqual(blockers(self.root, self.master, {}), ("", ""))

    def test_overlay_precedence_and_stale_cache(self):
        old = self.eclass(self.master, "foo", "# @SUPPORTED_EAPIS: 8\n")
        new = self.eclass(self.root, "foo", "# @SUPPORTED_EAPIS: 9\n")
        self.assertEqual(
            blockers(self.root, self.master, {"_eclasses_": new}), ("", "")
        )
        with self.assertRaisesRegex(SystemExit, "stale"):
            blockers(self.root, self.master, {"_eclasses_": old})
