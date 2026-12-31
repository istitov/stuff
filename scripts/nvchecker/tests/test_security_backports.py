"""Offline checks for source-bound patches and disabled features."""

import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import security_backports as fixes
from security_audit import inventory
from security_pins import source_record

ROOT = Path(__file__).resolve().parents[3]
ARCHIVE = 'SRC_URI="https://example.invalid/pkg-1.tar.gz"\n'
PATCH = 'PATCHES=( "${FILESDIR}/${PN}-fix.patch" )\n'
CONFIGURE = """src_configure() {
    local mycmakeargs=(
        -DOPTION=OFF
    )
    cmake_src_configure
}
"""


class BackportTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.folder = self.root / "cat/pkg"
        (self.folder / "files").mkdir(parents=True)
        self.recipe = self.folder / "pkg-1-r2.ebuild"
        self.recipe.write_text(ARCHIVE + PATCH)
        self.patch = self.folder / "files/pkg-fix.patch"
        self.patch.write_bytes(b"reviewed")
        self.manifest = self.folder / "Manifest"
        self.manifest.write_text(
            "DIST pkg-1.tar.gz 1 BLAKE2B " + "1" * 128 + " SHA512 " + "2" * 128 + "\n"
        )
        self.row = {"package": "cat/pkg", "version": "1-r2", "id": "CVE-test"}
        self.record = {
            "package": "cat/pkg",
            "id": "CVE-test",
            "versions": {"1": source_record(self.recipe, "pkg-1.tar.gz")},
        }
        self.fix = self.record | {
            "patch": self.patch.name,
            "sha256": hashlib.sha256(b"reviewed").hexdigest(),
        }

    def errors(self, record):
        return fixes.backport_errors(self.root, inventory(self.root), [record])

    def test_revision_and_unrelated_edits(self):
        new = self.folder / "pkg-1-r3.ebuild"
        new.write_text(
            "EAPI=8\n# revised\n" + ARCHIVE + PATCH + 'pkg_postinst() { elog "Hi"; }\n'
        )
        self.assertEqual(self.errors(self.fix), [])
        for revision in ["1-r2", "1-r3"]:
            self.assertEqual(
                fixes.backport(self.root, self.row | {"version": revision}, [self.fix]),
                "cat/pkg/files/pkg-fix.patch",
            )
        new.write_text(ARCHIVE)
        self.assertIn("CVE-test 1-r3", self.errors(self.fix)[0])
        self.assertIsNone(
            fixes.backport(self.root, self.row | {"version": "1-r3"}, [self.fix])
        )
        new.unlink()
        self.recipe.rename(self.folder / "pkg-2.ebuild")
        self.assertIn("no matching ebuild", self.errors(self.fix)[0])

    def test_patch_requires_exact_input_and_unconditional_application(self):
        for changed in ({"version": "2"}, {"id": "other"}, {"commit": "a" * 40}):
            self.assertIsNone(fixes.backport(self.root, self.row | changed, [self.fix]))
        for source in (
            ARCHIVE + "# " + PATCH,
            ARCHIVE + PATCH + "src_prepare() { :; }\n",
            ARCHIVE
            + 'src_prepare() { use test && eapply "${FILESDIR}/pkg-fix.patch"; }\n',
            ARCHIVE.replace("pkg-1", "pkg-2") + PATCH,
        ):
            with self.subTest(source=source):
                self.recipe.write_text(source)
                self.assertTrue(self.errors(self.fix))
                self.assertIsNone(fixes.backport(self.root, self.row, [self.fix]))
        self.recipe.write_text(ARCHIVE + PATCH)
        self.patch.write_bytes(b"changed")
        self.assertIn("changed patch", self.errors(self.fix)[0])
        self.patch.write_bytes(b"reviewed")
        self.manifest.write_text(
            self.manifest.read_text().replace("1" * 128, "a" * 128)
        )
        self.assertTrue(self.errors(self.fix))
        self.assertIsNone(fixes.backport(self.root, self.row, [self.fix]))

    def test_component_and_mitigation(self):
        row = self.row | {"commit": "c" * 40}
        guard = self.record | {"disabled": "-DOPTION=OFF", "commit": row["commit"]}
        self.recipe.write_text(ARCHIVE + CONFIGURE)
        self.assertFalse(self.errors(guard))
        self.assertTrue(fixes.disabled_feature(self.root, row, [guard]))
        self.assertIsNone(
            fixes.disabled_feature(self.root, row | {"commit": "d" * 40}, [guard])
        )
        for changed in (
            CONFIGURE.replace("OFF", "ON"),
            CONFIGURE.replace("-DOPTION", "# -DOPTION"),
            CONFIGURE.replace("src_configure", "other"),
            CONFIGURE.replace("local my", "use test && local my"),
            CONFIGURE.replace("local my", "return\n local my"),
            CONFIGURE.replace(
                "cmake_src_configure",
                "mycmakeargs+=( -DOPTION=ON )\n cmake_src_configure",
            ),
            CONFIGURE.replace(
                "cmake_src_configure", "mycmakeargs=()\n cmake_src_configure"
            ),
        ):
            with self.subTest(changed=changed):
                self.recipe.write_text(ARCHIVE + changed)
                self.assertTrue(self.errors(guard))
                self.assertIsNone(fixes.disabled_feature(self.root, row, [guard]))

    def test_cmake_overrides_and_unrelated_postinst(self):
        switch = "-DOPTION=OFF"
        post = 'pkg_postinst() { elog "The previous -DOPTION=ON setting changed"; }'
        self.assertTrue(fixes.cmake_disables(CONFIGURE + post, switch))
        for command in (
            "unset mycmakeargs",
            "mycmakeargs+=( -D OPTION=ON )",
            'mycmakeargs+=( "-DOPTION:BOOL=ON" )',
            "override_args",
        ):
            with self.subTest(command=command):
                recipe = (
                    "override_args() { mycmakeargs+=( -DOPTION=ON ); }\n" + CONFIGURE
                )
                changed = recipe.replace(
                    "    cmake_src_configure", f"    {command}\n    cmake_src_configure"
                )
                self.assertFalse(fixes.cmake_disables(changed, switch))

    def test_global_cmake_overrides_deny_disabled_credit(self):
        switch = "-DGGML_RPC=OFF"
        configure = CONFIGURE.replace("-DOPTION=OFF", switch)
        row = self.row | {"commit": "c" * 40}
        guard = self.record | {"disabled": switch, "commit": row["commit"]}
        for global_args in (
            'MYCMAKEARGS="-DGGML_RPC=ON"',
            "export MYCMAKEARGS+=' -D GGML_RPC:BOOL=ON'",
            'if use test; then MYCMAKEARGS="-DGGML_RPC=ON"; fi',
            "MYCMAKEARGS=( -DGGML_RPC=ON )",
            "MYCMAKEARGS[0]=-DGGML_RPC=ON",
            'MYCMAKEARGS="${EXTRA_OPTIONS}"',
        ):
            with self.subTest(global_args=global_args):
                self.recipe.write_text(ARCHIVE + global_args + "\n" + configure)
                self.assertIn(
                    f"unverified CMake switch {switch}", self.errors(guard)[0]
                )
                self.assertIsNone(fixes.disabled_feature(self.root, row, [guard]))

        for harmless in (
            '# MYCMAKEARGS="-DGGML_RPC=ON"',
            'DESCRIPTION="MYCMAKEARGS=-DGGML_RPC=ON"',
            'MYCMAKEARGS="-DGGML_RPC_RDMA=ON"',
            'pkg_postinst() { elog "MYCMAKEARGS=-DGGML_RPC=ON"; }',
        ):
            with self.subTest(harmless=harmless):
                self.recipe.write_text(ARCHIVE + harmless + "\n" + configure)
                self.assertEqual(self.errors(guard), [])
                self.assertEqual(
                    fixes.disabled_feature(self.root, row, [guard]), switch
                )

    def test_bad_registry_keeps_valid_records(self):
        for bad in (
            None,
            {},
            self.fix | {"versions": []},
            self.fix | {"recipes": {}},
            self.fix | {"disabled": "-DOPTION=OFF"},
            self.fix | {"patch": "../fix.patch"},
        ):
            records, errors = fixes.validate_fixes([bad, self.fix])
            self.assertEqual(records, [self.fix])
            self.assertIn("security_backports.json[0]", errors[0])

    def test_checked_in_records(self):
        records = json.loads(
            (ROOT / "scripts/nvchecker/security_backports.json").read_text()
        )
        self.assertEqual(fixes.backport_errors(ROOT, inventory(ROOT), records), [])
