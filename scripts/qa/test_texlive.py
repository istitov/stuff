import hashlib
import tempfile
import unittest
from pathlib import Path

import texlive


class TexliveTests(unittest.TestCase):
    def test_components_and_boundaries(self):
        digest = "a" * 128
        lines = [
            "name fonts",
            "revision 123",
            "containersize 5",
            f"containerchecksum {digest}",
            "doccontainersize 7",
            f"doccontainerchecksum {digest}",
            "srccontainersize 11",
            f"srccontainerchecksum {digest}",
            "name empty",
            "revision 17",
            "name more",
            "revision 21",
            "containersize 3",
            f"containerchecksum {digest}",
        ]
        self.assertEqual(
            list(texlive.records(lines)),
            [
                ("fonts.r123.tar.xz", 5, digest),
                ("fonts.doc.r123.tar.xz", 7, digest),
                ("fonts.source.r123.tar.xz", 11, digest),
                ("more.r21.tar.xz", 3, digest),
            ],
        )

    def test_same_revision_repacked(self):
        name = "fonts.doc.r123.tar.xz"
        digest = "c" * 128
        entries = [("a/b-1", name, (3, {"SHA512": digest}))]
        for size, checksum in ((3, "d" * 128), (2, digest)):
            index = {(name, size, checksum): {"current"}}
            (row,) = texlive.check(entries, index, Path("."))
            self.assertEqual(row[4], "unmatched")
        index[(name, 3, digest)] = {"archive"}
        (row,) = texlive.check(entries, index, Path("."))
        self.assertEqual(row[4:], ("indexed", "archive"))

    def test_verify_each_manifest(self):
        name = "texlive-20260301-source.tar.xz"
        good = hashlib.sha512(b"x").hexdigest()
        entries = [
            (p, name, (1, {"SHA512": d}))
            for p, d in (("app/a-1", good), ("app/b-2", "a" * 128))
        ]
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.assertEqual(next(texlive.check(entries, {}, root))[4], "uncached")
            (root / name).write_bytes(b"x")
            self.assertEqual(
                [r[4] for r in texlive.check(entries, {}, root)],
                ["verified", "hash-mismatch"],
            )

    def test_invalid_or_incomplete_index(self):
        self.assertEqual(
            list(
                texlive.records(
                    [
                        "name example",
                        "revision 77",
                        "containerchecksum abcd",
                        "containersize 50",
                    ]
                )
            ),
            [],
        )
