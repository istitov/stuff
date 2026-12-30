"""Public advisory matching using offline fixtures."""

import hashlib
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import security_audit as audit


class SecurityTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.package = self.root / "cat/pkg"
        self.package.mkdir(parents=True)
        for v in ("1.0_p1", "1.0_p1-r2", "9999"):
            (self.package / f"pkg-{v}.ebuild").write_text(
                'SLOT="0/1"\nHOMEPAGE="https://pypi.org/project/pkg/"\n'
            )
        (self.root / "profiles").mkdir()
        (self.root / "profiles/package.mask").write_text(
            "# rollback\n=cat/pkg-1.0_p1\n"
        )

    def test_batch_deduplicates_revisions_and_keeps_masks(self):
        record = {
            "id": "GHSA-test",
            "aliases": ["CVE-2026-1234", "PYSEC-2026-123"],
            "affected": [
                {
                    "package": {"ecosystem": "PyPI", "name": "Pkg"},
                    "ranges": [{"type": "ECOSYSTEM", "events": [{"fixed": "1.1"}]}],
                }
            ],
        }
        result = [{"vulns": [{"id": "GHSA-test"}, {"id": "old"}]}]
        with (
            patch.object(audit, "query_batch", return_value=result) as query,
            patch.object(
                audit,
                "advisory",
                side_effect=lambda i: (
                    record if i == record["id"] else {"withdrawn": "yesterday"}
                ),
            ),
        ):
            data = audit.scan(self.root, {}, None)
        query.assert_called_once_with(
            [{"package": {"name": "pkg", "ecosystem": "PyPI"}, "version": "1.0.post1"}]
        )
        self.assertEqual(data["releases"], 2)
        self.assertEqual([r["masked"] for r in data["findings"]], [True, False])
        self.assertEqual(data["findings"][0]["fixed"], ["1.1"])
        self.assertEqual(data["findings"][0]["cves"], ["CVE-2026-1234"])

    def test_no_guess_from_package_name(self):
        recipe = self.package / "pkg-1.0_p1.ebuild"
        recipe.write_text('HOMEPAGE="https://pypi.org/project/another/"')
        self.assertIsNone(audit.pypi_project(recipe, {}))
        self.assertEqual(audit.pypi_project(recipe, {"pypi": "mapped"}), "mapped")

    def test_backport_requires_exact_revision_advisory_and_applied_patch(self):
        recipe = self.package / "pkg-1.0_p1-r2.ebuild"
        recipe.write_text('PATCHES=( "${FILESDIR}/${PN}-fix.patch" )\n')
        (self.package / "files").mkdir()
        patch_file = self.package / "files/pkg-fix.patch"
        patch_file.write_bytes(b"reviewed")
        row = {"package": "cat/pkg", "version": "1.0_p1-r2", "id": "test"}
        fixes = [
            {
                "package": "cat/pkg",
                "versions": ["1.0_p1-r2"],
                "id": "test",
                "patch": patch_file.name,
                "sha256": hashlib.sha256(b"reviewed").hexdigest(),
            }
        ]
        self.assertEqual(
            audit.backport(self.root, row, fixes), "cat/pkg/files/pkg-fix.patch"
        )
        for change in ({"version": "1.0_p1"}, {"id": "different"}):
            self.assertIsNone(audit.backport(self.root, row | change, fixes))
        patch_file.write_bytes(b"changed")
        self.assertIsNone(audit.backport(self.root, row, fixes))
        patch_file.write_bytes(b"reviewed")
        recipe.write_text("# " + recipe.read_text())
        self.assertIsNone(audit.backport(self.root, row, fixes))

    def test_incomplete_feed_is_an_error(self):
        for result in ([], [{"error": "failed"}], [{"next_page_token": "more"}]):
            with (
                self.subTest(result=result),
                patch.object(audit, "query_batch", return_value=result),
                self.assertRaises(ValueError),
            ):
                list(audit.osv_rows({("pkg", "1"): [("cat/pkg", "1")]}))
        with self.assertRaises(ValueError):
            list(audit.glsa_rows({}, self.root))

    def test_glsa_revision_exception_and_slot(self):
        (self.root / "glsa-test.xml").write_text("""
        <glsa id="202601-01"><affected>
          <package name="cat/pkg" arch="amd64">
            <vulnerable range="lt" slot="0">2</vulnerable>
            <unaffected range="rge" slot="0/1">1.0_p1-r2</unaffected>
          </package>
        </affected><references><uri>CVE-2026-1234</uri></references></glsa>""")
        (row,) = audit.glsa_rows(audit.inventory(self.root), self.root)
        self.assertEqual(row["version"], "1.0_p1")
        self.assertEqual(row["arch"], "amd64")
        self.assertEqual(row["cves"], ["CVE-2026-1234"])

    def test_revision_ranges_and_unresolved_slot(self):
        node = ET.fromstring('<vulnerable range="rlt" slot="2">1.1-r10</vulnerable>')
        self.assertTrue(audit.matches(node, "1.1-r2", "2/3"))
        self.assertFalse(audit.matches(node, "1.0-r2", "2/3"))
        self.assertFalse(audit.matches(node, "1.1-r2", "3"))
        self.assertIsNone(audit.matches(node, "1.1-r2", None))
