"""Public advisory matching using offline fixtures."""

import hashlib
import io
import json
import sys
import tempfile
import unittest
import xml.etree.ElementTree as ET
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import security_audit as audit
from security_pins import source_record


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
            data = audit.scan(self.root, {}, None, reviewed={}, fixes=[])
        query.assert_called_once_with(
            [{"package": {"name": "pkg", "ecosystem": "PyPI"}, "version": "1.0.post1"}]
        )
        self.assertEqual(data["releases"], 2)
        self.assertEqual([r["masked"] for r in data["findings"]], [True, False])
        self.assertEqual(data["findings"][0]["fixed"], ["1.1"])
        self.assertEqual(data["findings"][0]["cves"], ["CVE-2026-1234"])

    def test_collection_gaps_keep_revisions_and_never_grant_commit_credit(self):
        for category in ("dev-texlive", "app-text"):
            package = self.root / category / "texlive-test"
            package.mkdir(parents=True)
            (package / "texlive-test-2026_p80000-r2.ebuild").write_text('SLOT="0"\n')
        with patch.object(audit, "osv_rows", return_value=[]):
            data = audit.scan(self.root, {}, None, reviewed={}, fixes=[])
        self.assertEqual(len(data["git_gaps"]), 2)
        self.assertEqual(
            data["texlive_collection_gaps"], ["dev-texlive/texlive-test-2026_p80000-r2"]
        )
        self.assertEqual(data["git_sources"], {})
        self.assertEqual(data["git_queries"], 0)

    def test_no_guess_from_package_name(self):
        recipe = self.package / "pkg-1.0_p1.ebuild"
        recipe.write_text('HOMEPAGE="https://pypi.org/project/another/"')
        self.assertIsNone(audit.pypi_project(recipe, {}))
        self.assertEqual(audit.pypi_project(recipe, {"pypi": "mapped"}), "mapped")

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

    def test_public_archive_pins_only(self):
        pin = "f" * 40
        text = f"""
COMMIT="{pin}"
TEST_COMMIT={"b" * 40}
UNUSED={"c" * 40}
SRC_URI="https://github.com/org/pkg/archive/${{COMMIT}}.tar.gz
    test? ( https://gitlab.com/org/test/-/archive/${{TEST_COMMIT}}/a.tar.gz )
    https://private.invalid/a/b/archive/{"a" * 40}.tar.gz
    https://github.com/a/b/archive/abc123.tar.gz -> {"e" * 40}.tar.gz"
# SRC_URI="https://github.com/org/repo/archive/{"d" * 40}.tar.gz"
SRC_URI+=" https://codeberg.org/owner/repo/archive/{pin}.tar.gz"
"""
        self.assertEqual(audit.git_pins(text), {pin, "b" * 40})
        source = f'EGIT_COMMIT="{pin}"\n'
        self.assertFalse(audit.git_pins(source))
        self.assertEqual(
            audit.git_pins(
                source + 'EGIT_REPO_URI="https://github.com/example/repo.git"'
            ),
            {pin},
        )

    def test_case_sensitive_archive_variables(self):
        sha = "a" * 40
        text = f"""CommitId={sha}
COMMITID={"b" * 40}
SRC_URI="https://github.com/x/y/archive/${{CommitId}}.tar.gz
         https://github.com/x/z/archive/${{commitId}}.tar.gz"
"""
        missing = set()
        self.assertEqual(audit.git_pins(text, missing), {sha})
        self.assertEqual(missing, {"commitId"})

    def tracked_source(self):
        manifest = self.package / "Manifest"
        manifest.write_text(
            f"DIST pkg-1.0_p1.tar.gz 123 BLAKE2B {'b' * 128} SHA512 {'e' * 128}\n"
        )
        for path in self.package.glob("pkg-1*.ebuild"):
            path.write_text(
                'SRC_URI="https://example.org/release.tar.gz -> ${P}.tar.gz"\n'
            )
        recipe = self.package / "pkg-1.0_p1.ebuild"
        return recipe, source_record(recipe, "pkg-1.0_p1.tar.gz")

    def test_source_pins_select_one_distfile_with_both_digests(self):
        recipe, record = self.tracked_source()
        manifest = self.package / "Manifest"
        line = manifest.read_text()
        for invalid in (
            "",
            line + line,
            line.replace("pkg-", "old-"),
            line.replace("123", "124"),
            line.replace("e" * 128, "d" * 128),
            line.replace("b" * 128, "d" * 128),
            line.replace("BLAKE2B", "SHA512"),
            line.replace("SHA512", "SHA256"),
            line.strip() + " SHA512\n",
        ):
            with self.subTest(invalid=invalid):
                manifest.write_text(invalid)
                self.assertFalse(audit.verified_source(recipe, record))
        manifest.write_text(line)
        recipe.write_text(
            "EAPI=8\n# comment\n"
            + recipe.read_text()
            + 'pkg_postinst() { elog "message"; }\n'
        )
        self.assertTrue(audit.verified_source(recipe, record))
        manifest.unlink()
        self.assertFalse(audit.verified_source(recipe, record))

    def test_retained_distfile_cannot_verify_a_different_source(self):
        recipe, record = self.tracked_source()
        src = recipe.read_text().strip()
        for changed in (
            "# " + src,
            src + "\nunset SRC_URI",
            src + '\nif use other; then SRC_URI=""; fi',
            "pkg_postinst() { " + src + "; }",
            "if use debug; then " + src + "; fi",
            src.replace("${P}", "other"),
            src + '\nSRC_URI="https://example.org/new-source.tar.gz"',
            'SRC_URI="debug? ( https://example.org/${P}.tar.gz )"',
            'SRC_URI="https://example.org/${P}.tar.gz -> other.tar.gz"',
        ):
            with self.subTest(changed=changed):
                recipe.write_text(changed + "\n")
                self.assertFalse(audit.verified_source(recipe, record))

    def test_checked_in_source_records_still_match(self):
        errors = []
        records = audit.read_registry("security_sources.json", errors)
        queries, invalid = audit.source_queries(records, errors)
        self.assertEqual(errors, [])
        self.assertFalse(invalid)
        tracked = audit.tracked_packages(queries)
        matched = set()
        for atom, versions in audit.inventory(audit.ROOT).items():
            if atom not in tracked:
                continue
            for pvr, path in versions:
                key = f"{atom}-{audit.revisionless(pvr)}"
                with self.subTest(recipe=path):
                    self.assertIn(
                        key,
                        queries,
                        f"{key}: missing reviewed source for tracked package",
                    )
                    self.assertTrue(audit.verified_source(path, records[key]))
                    matched.add(key)
        self.assertEqual(matched, set(records))

    def cli(self, reviewed, fixes, ids=()):
        (self.root / "nvchecker.toml").write_text("")
        for filename, records in (
            ("security_sources.json", reviewed),
            ("security_backports.json", fixes),
        ):
            (self.root / filename).write_text(
                records if isinstance(records, str) else json.dumps(records)
            )
        output = self.root / "report.json"
        request = []

        def query(batch):
            request.extend(batch)
            return [{"vulns": [{"id": i} for i in ids]} for _ in batch]

        text = io.StringIO()
        with (
            patch.object(audit, "HERE", self.root),
            patch.object(audit, "ROOT", self.root),
            patch.object(audit, "query_batch", side_effect=query),
            patch.object(audit, "advisory", side_effect=lambda i: {"id": i}),
            patch.object(
                sys,
                "argv",
                [
                    "security_audit.py",
                    "--fail-on-unmasked",
                    "--quiet",
                    "--json",
                    str(output),
                ],
            ),
            redirect_stdout(text),
        ):
            code = audit.main()
        return code, json.loads(output.read_text()), request, text.getvalue()

    def test_stale_source_keeps_all_queries_but_denies_credit(self):
        recipe, source = self.tracked_source()
        sha = "a" * 40
        ids = ["CVE-a", "CVE-b", "CVE-c", "CVE-d", "CVE-e"]
        key = "cat/pkg-1.0_p1"
        record = source | {"commits": {"owner/pkg": sha}, "evidence": "tag"}
        base = {"package": "cat/pkg", "versions": {"1.0_p1": source}, "commit": sha}
        fixes = [
            base
            | {
                "ids": ids[:3],
                "patch": "fix.patch",
                "sha256": hashlib.sha256(b"reviewed").hexdigest(),
            },
            base | {"ids": ids[3:], "disabled": "-DGGML_RPC=OFF"},
        ]
        (self.root / "profiles/package.mask").write_text("")
        (self.package / "files").mkdir()
        (self.package / "files/fix.patch").write_bytes(b"reviewed")
        text = (
            recipe.read_text()
            + """
PATCHES=( "${FILESDIR}/fix.patch" )
src_configure() {
    local mycmakeargs=( -DGGML_RPC=OFF )
    cmake_src_configure
}
"""
        )
        recipe.write_text(text)
        second = self.package / "pkg-1.0_p1-r2.ebuild"
        second.write_text(text + 'pkg_postinst() { elog "revision"; }\n')
        code, data, queries, _ = self.cli({key: record}, fixes, ids)
        self.assertEqual((code, data["pin_errors"]), (0, []))
        self.assertEqual(queries, [{"commit": sha}])
        self.assertEqual(
            [r["status"] for r in data["findings"]],
            (["patched"] * 3 + ["disabled"] * 2) * 2,
        )
        # Both patch and switch still match. Only the source pin is stale.
        for records in (
            {key: record | {"blake2b": "0" * 128}},
            {key: record | {"commits": {"owner/pkg": sha, "bad": "invalid"}}},
            {},
        ):
            with self.subTest(records=records):
                code, data, queries, output = self.cli(records, fixes, ids)
                self.assertNotEqual(code, 0)
                self.assertIn(key, output)
                self.assertEqual(queries, [{"commit": sha}])
                self.assertEqual(len(data["findings"]), 10)
                for row in data["findings"]:
                    self.assertFalse(row["source_verified"])
                    self.assertEqual(row["status"], "review")
                    self.assertIsNone(row["backport"])
                    self.assertNotIn("disabled", row)

        # Only the second revision stops using the pinned source.
        second.write_text(text.replace("-> ${P}", "-> changed"))
        code, data, queries, output = self.cli({key: record}, fixes, ids)
        self.assertEqual(code, 2)
        self.assertIn(key + "-r2", output)
        self.assertEqual(queries, [{"commit": sha}])
        self.assertEqual(
            [r["status"] for r in data["findings"]],
            ["patched"] * 3 + ["disabled"] * 2 + ["review"] * 5,
        )

    def test_orphan_and_malformed_sources_fail_even_without_hits(self):
        _, source = self.tracked_source()
        sha = "f" * 40
        valid = source | {"commits": {"owner/source": sha}, "evidence": "tag"}
        orphan = "cat/pkg-2.0"
        missing = "cat/pkg-1.0_p1"
        code, data, queries, output = self.cli({orphan: valid, missing: None}, [])
        self.assertNotEqual(code, 0)
        self.assertIn(orphan, output)
        self.assertIn(missing, output)
        self.assertEqual(queries, [{"commit": sha}])
        self.assertEqual(data["git_sources"][sha], [])
        self.assertEqual(data["findings"], [])

    def test_orphan_sharing_commit_does_not_invent_release(self):
        _, source = self.tracked_source()
        sha = "a" * 40
        record = source | {"commits": {"owner/pkg": sha}, "evidence": "tag"}
        records = {"cat/pkg-1.0_p1": record, "cat/pkg-2.0": record}
        code, data, queries, _ = self.cli(records, [], ["CVE-test"])
        self.assertEqual(code, 2)
        self.assertEqual(queries, [{"commit": sha}])
        self.assertEqual(len(data["findings"]), 2)
        (orphan,) = data["orphan_findings"]
        self.assertEqual(orphan["records"], ["cat/pkg-2.0"])
        self.assertEqual(orphan["commit"], sha)

    def test_revisioned_backport_and_orphan_hits_stay_visible(self):
        _, source = self.tracked_source()
        active, orphan = "1" * 40, "2" * 40
        base = {"package": "cat/pkg", "id": "CVE-test", "disabled": "-DGGML_RPC=OFF"}
        fixes = [
            base | {"commit": active, "versions": {"1.0_p1-r7": source}},
            base | {"commit": orphan, "versions": {"invalid version-r4": source}},
        ]
        code, data, queries, output = self.cli({}, fixes, ["CVE-test"])
        self.assertEqual(code, 2)
        self.assertEqual(queries, [{"commit": active}, {"commit": orphan}])
        self.assertEqual(
            [row["version"] for row in data["findings"]], ["1.0_p1", "1.0_p1-r2"]
        )
        self.assertEqual(
            [row["status"] for row in data["findings"]], ["masked", "review"]
        )
        (row,) = data["orphan_findings"]
        self.assertEqual(row["records"], ["cat/pkg-invalid version"])
        self.assertEqual((row["commit"], row["id"]), (orphan, "CVE-test"))
        self.assertFalse(
            {"package", "version", "masked", "backport", "disabled"} & row.keys()
        )
        self.assertIn("Orphan pin cat/pkg-invalid version: CVE-test", output)

    def test_new_release_requires_review_only_for_tracked_packages(self):
        _, source = self.tracked_source()
        record = source | {"commits": {"owner/pkg": "a" * 40}, "evidence": "tag"}
        other = self.root / "cat/pkg-extra"
        other.mkdir()
        for folder in (self.package, other):
            (folder / f"{folder.name}-2.0.ebuild").write_text(
                'SRC_URI="https://github.com/x/y/archive/refs/tags/v2.0.tar.gz"'
            )
        code, data, _, output = self.cli({"cat/pkg-1.0_p1": record}, [])
        self.assertEqual(code, 2)
        self.assertIn("cat/pkg-2.0: missing reviewed source", output)
        self.assertNotIn("cat/pkg-extra", output)
        self.assertEqual(set(data["git_gaps"]), {"cat/pkg-2.0"})

    def test_duplicate_keys_deny_credit_and_retain_queries(self):
        recipe, source = self.tracked_source()
        key = "cat/pkg-1.0_p1"
        a, b = "a" * 40, "b" * 40
        record = source | {"commits": {"owner/pkg": a}, "evidence": "tag"}
        fix = {
            "package": "cat/pkg",
            "versions": {"1.0_p1": source},
            "commit": a,
            "id": "CVE-test",
            "disabled": "-DGGML_RPC=OFF",
        }
        recipe.write_text(
            recipe.read_text()
            + """
src_configure() {
    local mycmakeargs=( -DGGML_RPC=OFF )
    cmake_src_configure
}
"""
        )
        (self.root / "profiles/package.mask").write_text("")
        raw = json.dumps({key: record})
        duplicate = raw.replace(a, b)[:-1] + ", " + raw[1:]
        version = '"1.0_p1": ' + json.dumps(source)
        versions = json.dumps([fix]).replace(version, version + ", " + version)
        for records, fixes, name, field, expected in (
            (duplicate, [fix], "security_sources.json", key, [a, b]),
            (raw, versions, "security_backports.json", "1.0_p1", [a]),
        ):
            with self.subTest(name=name):
                code, data, queries, output = self.cli(records, fixes, ["CVE-test"])
                self.assertEqual(code, 2)
                self.assertIn(f"{name}: duplicate key {field!r}", output)
                self.assertEqual(queries, [{"commit": sha} for sha in expected])
                self.assertEqual(
                    [row["status"] for row in data["findings"]],
                    ["review"] * (2 * len(expected)),
                )

    def test_mixed_queries_and_shared_commit(self):
        sha = "1" * 40
        for path in self.package.glob("*.ebuild"):
            with path.open("a") as out:
                out.write(f'SRC_URI="https://github.com/x/y/archive/{sha}.tar.gz"\n')
        hit = {"vulns": [{"id": "test"}]}
        with (
            patch.object(audit, "query_batch", return_value=[hit, hit]) as query,
            patch.object(
                audit,
                "advisory",
                return_value={"id": "test", "affected": [{"ranges": []}]},
            ),
        ):
            data = audit.scan(self.root, {}, None, reviewed={}, fixes=[])
        self.assertEqual(query.call_args.args[0][-1], {"commit": sha})
        self.assertEqual(data["git_queries"], 1)
        self.assertEqual(len(data["git_sources"][sha]), 2)
        self.assertEqual(len(data["findings"]), 4)
        self.assertEqual(sum(r.get("commit") == sha for r in data["findings"]), 2)

    def test_git_fixes_exclude_last_affected_and_ambiguous_repositories(self):
        ranges = [
            {
                "type": "GIT",
                "repo": "https://github.com/x/y",
                "events": [{"last_affected": "c" * 40}, {"fixed": "short"}],
            }
        ]
        record = {"affected": [{"ranges": ranges}]}
        self.assertEqual(audit.git_fixes(record), [])
        ranges[0]["events"].extend([{"fixed": "a" * 40}, {"fixed": "b" * 40}])
        self.assertEqual(audit.git_fixes(record), ["a" * 40, "b" * 40])
        ranges.append(ranges[0] | {"repo": "https://github.com/x/z"})
        self.assertEqual(audit.git_fixes(record), [])

    def test_reviewed_package_aliases(self):
        recipe = self.root / "sci-ml/pytorch/pytorch-2.16.0-r90.ebuild"
        self.assertEqual(audit.pypi_project(recipe, {}), "torch")
        self.assertEqual(audit.pypi_project(recipe, {"pypi": "different"}), "different")

    def test_indented_alternative_pins_and_gaps(self):
        a, b = "1" * 40, "2" * 40
        text = f"""
if condition; then
    SRC_COMMIT={a}
else
    SRC_COMMIT="{b}"
fi
    SRC_URI+=" https://github.com/x/y/archive/${{SRC_COMMIT}}.zip
        https://github.com/x/z/archive/${{OTHER_COMMIT}}.tar.gz"
"""
        missing = set()
        self.assertEqual(audit.git_pins(text, missing), {a, b})
        self.assertEqual(missing, {"OTHER_COMMIT"})
