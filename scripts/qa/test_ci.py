"""Regression cases for the scheduled QA reports."""

import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ci
from portage.versions import _pkg_str


class ReviewTests(unittest.TestCase):
    def test_release_source_is_specific_to_spacy_and_version(self):
        release = "https://github.com/explosion/spacy/archive/refs/tags/release-v3.8.20.tar.gz"
        spacy = _pkg_str("dev-python/spacy-3.8.20-r1")
        self.assertTrue(ci.allowed_source(spacy, release))
        self.assertFalse(ci.allowed_source(_pkg_str("dev-python/blis-1"), release))
        for uri in (
            release.replace("3.8.20", "3.8.21"),
            release.replace("explosion", "other"),
            release.replace("https:", "http:"),
        ):
            self.assertFalse(ci.allowed_source(spacy, uri))

    def test_combined_download_limit(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "Manifest").write_text(
                "DIST a.tar.gz 3 SHA512 00\nDIST b.tar.gz 3 SHA512 00\n"
            )
            meta = {
                "EAPI": "8",
                "SRC_URI": " ".join(
                    f"https://files.pythonhosted.org/packages/{name}.tar.gz"
                    for name in ("a", "b")
                ),
            }
            records = [(_pkg_str("dev-python/blis-1"), root / "blis-1.ebuild", meta)]
            with (
                patch.object(ci, "inventory", return_value=records),
                patch.object(ci, "MAX_SAMPLE_BYTES", 5),
                patch.object(ci, "verify", return_value="verified"),
                patch.object(ci.subprocess, "run") as curl,
            ):
                curl.return_value.returncode = 0
                with self.assertRaisesRegex(ValueError, "sample exceeds"):
                    ci.fetch_sample(root)
                curl.assert_not_called()

    def test_require_coverage(self):
        for kind in ("retention", "dependencies", "patches", "use_matrix"):
            with self.subTest(kind=kind):
                self.assertTrue(list(ci.failures(kind, [])))

    def test_check_bound_and_version_together(self):
        cpv, bound = next(iter(ci.BOUNDS.items()))
        row = {
            "cpv": cpv,
            "status": "parsed",
            "runtime_review": "",
            "build_review": "",
            "target_conflict": "",
            "bound_review": bound,
        }
        self.assertFalse(list(ci.failures("dependencies", [row])))
        for field in (
            "cpv",
            "status",
            "target_conflict",
            "runtime_review",
            "build_review",
            "bound_review",
        ):
            with self.subTest(field=field):
                self.assertTrue(
                    list(ci.failures("dependencies", [row | {field: "changed"}]))
                )

    def test_patch_coverage(self):
        for state in ("clean", "offset", "uncached", "reverse-clean", "fuzz", "mixed"):
            row = {"version": "1", "patch": "test.patch", "status": state}
            self.assertEqual(
                bool(list(ci.failures("patches", [row]))),
                state not in ("clean", "offset"),
            )

    def test_policy_review_and_failed_configuration(self):
        row = {"package": "cat/pkg", "version": "1", "backend": "cpu", "python": "3.15"}
        self.assertTrue(list(ci.failures("retention", [row | {"reason": "Review"}])))
        self.assertFalse(list(ci.failures("retention", [row | {"reason": "Manual"}])))
        self.assertTrue(
            list(ci.failures("use_matrix", [row | {"direct_check": "skipped"}]))
        )

    def test_sample_retains_older_spacy_releases_and_deduplicates(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            entries = []
            manifests = []
            for ver in range(5):
                release = f"3.8.{ver}"
                uri = f"https://github.com/explosion/spacy/archive/refs/tags/release-v{release}.tar.gz"
                cpv = _pkg_str("dev-python/spacy-" + release)
                entries.append(
                    (cpv, root / (str(ver) + ".ebuild"), {"EAPI": "8", "SRC_URI": uri})
                )
                manifests.append(
                    f"DIST release-v{release}.tar.gz {11 * ci.MIB} SHA512 00"
                )
            (root / "Manifest").write_text("\n".join(manifests))
            with patch.object(ci, "inventory", return_value=entries * 2):
                self.assertEqual(len(ci.sample_plan()), 5)

    def test_sample_rejects_conflicting_pins_and_oversize_members(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            entries = []
            for i in ("1", "2"):
                folder = root / i
                folder.mkdir()
                (folder / "Manifest").write_text(f"DIST pkg.tar.gz 1 SHA512 {i}{i}\n")
                entries.append(
                    (
                        _pkg_str("dev-python/blis-" + i),
                        folder / "pkg.ebuild",
                        {
                            "EAPI": "8",
                            "SRC_URI": "https://files.pythonhosted.org/packages/pkg.tar.gz",
                        },
                    )
                )
            with (
                patch.object(ci, "inventory", return_value=entries),
                patch.object(ci.subprocess, "run") as curl,
            ):
                with self.assertRaisesRegex(ValueError, "conflicting Manifest"):
                    ci.fetch_sample(root)
                (folder / "Manifest").write_text(
                    f"DIST pkg.tar.gz {ci.MAX_BYTES + 1} SHA512 00\n"
                )
                with self.assertRaisesRegex(ValueError, "hashed archive"):
                    ci.fetch_sample(root)
                curl.assert_not_called()
