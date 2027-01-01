import hashlib
import io
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from patches import (
    audit,
    classify,
    provenance,
    references,
    sections,
    targets_from,
    unconditional_patches,
)

PATCH = b"""Upstream: https://example.org/pull/12 (merged)
--- a/code.c
+++ b/code.c
@@ -1,5 +1,5 @@
 top
 first
-old
+new
 last
 bottom
"""
SOURCE = b"top\nfirst\nold\nlast\nbottom\n"


class PatchTests(unittest.TestCase):
    def test_expansion(self):
        names = ["lib-1.0.patch", "lib-1.1.patch", "lib-1.2.patch", "lib-1.3.patch"]
        text = """MYPN="${PN/-python2/}"
# "${FILESDIR}/lib-1.3.patch"
PATCHES=( "${FILESDIR}"/${MYPN}-${PV}.patch )
for p in 1.1 1.2; do
    eapply "${FILESDIR}/lib-${p}.patch"
done"""
        self.assertEqual(
            references(text, "lib-python2", "1.0-r1", names),
            {names[0]: 3, names[1]: 5, names[2]: 5},
        )
        text = 'eapply "${FILESDIR}/${PN}-1.{1,2}.patch"'
        self.assertEqual(
            references(text, "lib", "1.0", names), {names[1]: 1, names[2]: 1}
        )

    def test_match(self):
        for status, data in [
            ("clean", SOURCE),
            ("offset", b"header\n" + SOURCE),
            ("reverse-clean", SOURCE.replace(b"old", b"new")),
            ("fuzz", SOURCE.replace(b"top", b"changed")),
            ("no-match", SOURCE.replace(b"old", b"unrelated")),
        ]:
            with self.subTest(status=status):
                self.assertEqual(
                    classify(sections(PATCH), {"lib/code.c": data})[0], status
                )

    def test_backup_header_preserves_followup_patch(self):
        for old, new in [
            (b"a/lib/code.c.ORIG", b"b/lib/code.c"),
            (b"lib/code.c.orig", b"lib/code.c"),
            (b"code.c.orig", b"code.c"),
        ]:
            with self.subTest(old=old):
                first = PATCH.replace(b"b/code.c", new).replace(b"a/code.c", old)
                files = {"pkg/lib/code.c": SOURCE}
                self.assertEqual(
                    classify(sections(first), files, replay=True)[0], "clean"
                )
                second = PATCH.replace(b"-old\n+new", b"-new\n+updated")
                self.assertEqual(classify(sections(second), files)[0], "clean")
                unrelated = first.replace(new + b"\n@@", b"other.c\n@@")
                self.assertEqual(
                    classify(sections(unrelated), files)[0], "target-unavailable"
                )

    def test_provenance(self):
        self.assertEqual(
            provenance(PATCH),
            ("https://example.org/pull/12 (merged)", "https://example.org/pull/12"),
        )

    def test_ambiguous(self):
        files = {"lib/code.c": SOURCE, "other/code.c": SOURCE}
        self.assertEqual(classify(sections(PATCH), files)[0], "ambiguous")
        self.assertEqual(classify(sections(PATCH), {})[0], "target-unavailable")
        self.assertFalse(sections(PATCH.replace(b"a/code.c", b"../code.c")))
        self.assertFalse(sections(PATCH.replace(b"a/code.c", b"/dev/null")))

    def test_safe_members(self):
        with tempfile.TemporaryDirectory() as tmp:
            archive = Path(tmp) / "test.tar"
            with tarfile.open(archive, "w") as tar:
                for name in ("ok/code.c", "../code.c", "/tmp/code.c"):
                    member = tarfile.TarInfo(name)
                    member.size = len(SOURCE)
                    tar.addfile(member, io.BytesIO(SOURCE))
                link = tarfile.TarInfo("link/code.c")
                link.type = tarfile.SYMTYPE
                link.linkname = "/etc/passwd"
                tar.addfile(link)
            self.assertEqual(
                targets_from(archive, {"code.c": {"code.c"}}), {"ok/code.c": SOURCE}
            )

    def test_inventory(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            folder = root / "dev-libs/pkg"
            files = folder / "files"
            files.mkdir(parents=True)
            (files / "pkg.patch").write_bytes(PATCH)
            (files / "old.patch").write_bytes(PATCH)
            ebuild = b'PATCHES=( "${FILESDIR}/${PN}.patch" )'
            (folder / "pkg-1.ebuild").write_bytes(ebuild)
            cache = root / "metadata/md5-cache/dev-libs"
            cache.mkdir(parents=True)
            (cache / "pkg-1").write_text(
                f"EAPI=8\nSLOT=0\n_md5_={hashlib.md5(ebuild).hexdigest()}\nSRC_URI=https://example.org/pkg.tar\n"
            )
            archive = root / "pkg.tar"
            with tarfile.open(archive, "w") as tar:
                member = tarfile.TarInfo("pkg/code.c")
                member.size = len(SOURCE)
                tar.addfile(member, io.BytesIO(SOURCE))
            (folder / "Manifest").write_text(
                f"DIST pkg.tar {archive.stat().st_size} SHA512 {hashlib.sha512(archive.read_bytes()).hexdigest()}\n"
            )
            rows = audit(root, [root])
            self.assertEqual(
                [r["status"] for r in rows], ["unresolved-reference", "clean"]
            )
            self.assertEqual(rows[1]["same_contents"], "dev-libs/pkg/files/old.patch")
            archive.write_bytes(b"invalid")
            with self.assertRaisesRegex(ValueError, "size-mismatch"):
                audit(root, [root])

    def test_compressed_selection(self):
        names = ["pkg-1-applied.patch.xz", "pkg-2-unused.patch.xz"]
        text = """for p in "${FILESDIR}"/*.patch.xz; do
    xz -dc "${p}" > "${T}/patches/${b%.xz}" || die
done
for i in "${!PATCHES[@]}"; do
    b=${PATCHES[i]##*/}
done
eapply "${T}/patches/${P}-applied.patch"
"""
        self.assertEqual(references(text, "pkg", "1", names), {names[0]: 7})

    def test_ordered_stack_per_version(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            folder = root / "dev-libs/pkg"
            files = folder / "files"
            files.mkdir(parents=True)
            # Reverse alphabetical order. Second only fits after first.
            (files / "z.patch").write_bytes(PATCH)
            (files / "a.patch").write_bytes(
                PATCH.replace(b"-old\n+new", b"-new\n+last-change")
            )
            cache = root / "metadata/md5-cache/dev-libs"
            cache.mkdir(parents=True)
            for version, data in [
                ("1", b'PATCHES=( "${FILESDIR}/z.patch" "${FILESDIR}/a.patch" )'),
                (
                    "2",
                    b'PATCHES+=(\n "${FILESDIR}/z.patch"\n # comment\n "${FILESDIR}/a.patch"\n)',
                ),
                ("3", b'PATCHES=( "${FILESDIR}/a.patch" "${FILESDIR}/z.patch" )'),
            ]:
                (folder / f"pkg-{version}.ebuild").write_bytes(data)
                (cache / f"pkg-{version}").write_text(
                    f"EAPI=8\nSLOT=0\n_md5_={hashlib.md5(data).hexdigest()}\nSRC_URI=https://example.org/pkg.tar\n"
                )
            archive = root / "pkg.tar"
            with tarfile.open(archive, "w") as tar:
                member = tarfile.TarInfo("pkg/code.c")
                member.size = len(SOURCE)
                tar.addfile(member, io.BytesIO(SOURCE))
            (folder / "Manifest").write_text(
                f"DIST pkg.tar {archive.stat().st_size} SHA512 {hashlib.sha512(archive.read_bytes()).hexdigest()}\n"
            )
            rows = {
                (r["version"], Path(r["patch"]).name): r for r in audit(root, [root])
            }
            for version in ("1", "2"):
                for name in ("z.patch", "a.patch"):
                    self.assertEqual(rows[version, name]["status"], "clean")
            self.assertEqual(rows["3", "a.patch"]["status"], "no-match")
            self.assertIn("pristine", rows["3", "z.patch"]["detail"])

    def test_mixed_creation_replay(self):
        creation = b"--- /dev/null\n+++ b/new.c\n@@ -0,0 +1 @@\n+content\n"
        files = {"pkg/code.c": SOURCE}
        self.assertEqual(
            classify(sections(creation + PATCH), files, replay=True)[0], "clean"
        )
        self.assertEqual(files["new.c"], b"content\n")
        self.assertEqual(files["pkg/code.c"], SOURCE.replace(b"old", b"new"))
        followup = b"--- a/new.c\n+++ b/new.c\n@@ -1 +1 @@\n-content\n+updated\n"
        self.assertEqual(classify(sections(followup), files, replay=True)[0], "clean")
        self.assertEqual(files["new.c"], b"updated\n")
        self.assertFalse(sections(creation.replace(b"b/new.c", b"../outside")))
        self.assertFalse(sections(creation.replace(b"b/new.c", b"/tmp/outside")))
        self.assertEqual(
            classify(sections(creation), files, replay=True)[0], "ambiguous"
        )

    def test_incomplete_stack_does_not_change_input(self):
        files = {"pkg/code.c": SOURCE}
        incomplete = PATCH + PATCH.replace(b"code.c", b"missing.c")
        self.assertEqual(
            classify(sections(incomplete), files, replay=True)[0], "target-unavailable"
        )
        self.assertEqual(files, {"pkg/code.c": SOURCE})
        self.assertEqual(classify(sections(PATCH), files)[0], "clean")
        self.assertEqual(files, {"pkg/code.c": SOURCE})

    def test_dynamic_stack_is_not_replayed(self):
        from patches import _prepare_steps

        for text in (
            'eapply "${FILESDIR}/a.patch"',
            'PATCHES=( "${FILESDIR}/a.patch" ${EXTRA} )',
            'PATCHES=( "${FILESDIR}/a.patch" )\nPATCHES+=( "${FILESDIR}/b.patch" )',
            'PATCHES=( "${FILESDIR}"/*.patch )',
        ):
            steps = _prepare_steps(text, "pkg", "1", ["a.patch", "b.patch"])
            self.assertFalse(any(step.ordered for step in steps))

    def test_zip_and_wheel_members(self):
        import stat
        import zipfile

        with tempfile.TemporaryDirectory() as tmp:
            for extension in ("zip", "whl"):
                archive = Path(tmp) / f"pkg.{extension}"
                with zipfile.ZipFile(archive, "w") as z:
                    for name in ("pkg/code.c", "../code.c", "/code.c", "pkg/unused.c"):
                        z.writestr(name, SOURCE)
                    link = zipfile.ZipInfo("link/code.c")
                    link.external_attr = stat.S_IFLNK << 16
                    z.writestr(link, "/etc/passwd")
                self.assertEqual(
                    targets_from(archive, {"code.c": {"code.c"}}),
                    {"pkg/code.c": SOURCE},
                )

    def test_subdir(self):
        from patches import source_subdir

        subdir = source_subdir('S="${WORKDIR}"/${PN}-${PV}/core')
        self.assertEqual(subdir, "core")
        for text in (
            'S="${WORKDIR}/pkg/${VAR}"',
            'S="${WORKDIR}/pkg/../core"',
            'S="${WORKDIR}/pkg/core"\nS=elsewhere',
        ):
            self.assertIsNone(source_subdir(text))
        files = {"pkg/code.c": b"unrelated", "pkg/core/code.c": SOURCE}
        self.assertEqual(classify(sections(PATCH), files, subdir=subdir)[0], "clean")

    def test_implicit_creation_and_prepend(self):
        data = b"--- a/code.c\n+++ b/code.c\n@@ -0,0 +1 @@\n+hello\n"
        for original in ({}, {"pkg/code.c": SOURCE}):
            expected = b"hello\n" + next(iter(original.values()), b"")
            self.assertEqual(
                classify(sections(data), original, replay=True)[0], "clean"
            )
            self.assertEqual(list(original.values()), [expected])
        other = data.replace(b"b/code.c", b"b/other.c")
        self.assertEqual(classify(sections(other), {})[0], "target-unavailable")

    def test_backup_header(self):
        diff = PATCH.replace(b"a/code.c", b"code.c.orig").replace(
            b"b/code.c", b"code.c"
        )
        self.assertEqual(classify(sections(diff), {"pkg/code.c": SOURCE})[0], "clean")


class PreparationTests(unittest.TestCase):
    def applied(self, text):
        return unconditional_patches(
            text, "pkg", "1.1-r1", ["a.patch", "b.patch", "pkg-1.1.patch"]
        )

    def test_explicit_and_default_application_order(self):
        text = """
PATCHES=(
    "${WORKDIR}/debian/patches/pre.patch"
    "${FILESDIR}/b.patch" "${FILESDIR}/a.patch" "${FILESDIR}/b.patch"
)
src_prepare() {
    eapply -p0 "${FILESDIR}/${P}.patch"
    cmake_src_prepare
    eapply "${FILESDIR}/a.patch" || die
}
"""
        self.assertEqual(
            self.applied(text),
            ("pkg-1.1.patch", "b.patch", "a.patch", "b.patch", "a.patch"),
        )
        self.assertEqual(
            self.applied('PATCHES+=( "${FILESDIR}"/a.patch )'), ("a.patch",)
        )

    def test_arrays_must_be_applied(self):
        array = 'PATCHES=( "${FILESDIR}/a.patch" )\n'
        for body in (
            ":",
            "use test && default",
            "return; default",
            "if use test; then default; fi",
            "echo default",
            "unset PATCHES; default",
            "PATCHES=(); default",
        ):
            with self.subTest(body=body):
                self.assertEqual(
                    self.applied(array + "src_prepare() { " + body + "; }"), ()
                )
        self.assertEqual(self.applied("if use test; then " + array + "fi"), ())
        self.assertEqual(self.applied(array + "PATCHES[0]=other"), ())
        self.assertEqual(self.applied(array + "default() { :; }"), ())

    def test_calls_are_direct_commands_in_prepare(self):
        for command in (
            'use test && eapply "${FILESDIR}/a.patch"',
            'if use test; then eapply "${FILESDIR}/a.patch"; fi',
            'echo eapply "${FILESDIR}/a.patch"',
            'eapply --dry-run "${FILESDIR}/a.patch"',
            "eapply '${FILESDIR}/a.patch'",
            '# eapply "${FILESDIR}/a.patch"',
            'cat <<EOF\neapply "${FILESDIR}/a.patch"\nEOF',
        ):
            with self.subTest(command=command):
                self.assertEqual(
                    self.applied("src_prepare() {\n" + command + "\n:\n}"), ()
                )
        self.assertEqual(
            self.applied('src_install() { eapply "${FILESDIR}/a.patch"; }'), ()
        )

    def make_source(self, root, package, text, source=SOURCE):
        folder = root / "dev-libs" / package
        (folder / "files").mkdir(parents=True)
        (folder / "files" / "a.patch").write_bytes(PATCH)
        (folder / (package + "-1.ebuild")).write_text(text)
        cache = root / "metadata/md5-cache/dev-libs"
        cache.mkdir(parents=True, exist_ok=True)
        (cache / (package + "-1")).write_text(
            f"EAPI=8\nSLOT=0\n_md5_={hashlib.md5(text.encode()).hexdigest()}\nSRC_URI=https://example.org/{package}.tar\n"
        )
        archive = root / (package + ".tar")
        with tarfile.open(archive, "w") as tar:
            info = tarfile.TarInfo(package + "/code.c")
            info.size = len(source)
            tar.addfile(info, io.BytesIO(source))
        (folder / "Manifest").write_text(
            f"DIST {archive.name} {archive.stat().st_size} SHA512 {hashlib.sha512(archive.read_bytes()).hexdigest()}\n"
        )

    def multi_archive(self, trees, text='PATCHES=( "${FILESDIR}/a.patch" )'):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_source(root, "pkg", text)
            folder = root / "dev-libs/pkg"
            if "b.patch" in text:
                (folder / "files/b.patch").write_bytes(
                    PATCH.replace(b"code.c", b"two.c")
                )
            cache = root / "metadata/md5-cache/dev-libs/pkg-1"
            urls, entries = [], []
            for name, members in trees.items():
                archive = root / name
                with tarfile.open(archive, "w") as tar:
                    for path, data in members.items():
                        info = tarfile.TarInfo(path)
                        info.size = len(data)
                        tar.addfile(info, io.BytesIO(data))
                urls.append(f"https://example.org/{name}")
                digest = hashlib.sha512(archive.read_bytes()).hexdigest()
                entries.append(f"DIST {name} {archive.stat().st_size} SHA512 {digest}")
            cache.write_text(
                cache.read_text().split("SRC_URI=")[0] + "SRC_URI=" + " ".join(urls)
            )
            (folder / "Manifest").write_text("\n".join(entries) + "\n")
            return audit(root, [root])

    def test_default_source_beats_unrelated_paths_in_either_order(self):
        extra = {"tool/a/code.c": b"unrelated", "tool/b/code.c": b"unrelated"}
        for name in ("a.tar", "z.tar"):
            trees = {
                name: {"pkg-1/code.c": SOURCE},
                "lib.tar": {"lib/code.c": b"other"},
                "tool.tar": extra,
            }
            (row,) = self.multi_archive(trees)
            self.assertEqual((row["archive"], row["status"]), (name, "clean"))

    def test_do_not_hide_competing_archives(self):
        for other in (
            {"lib/code.c": SOURCE},
            {"lib/code.c": SOURCE.replace(b"old", b"new")},
            {"pkg-1/code.c": b"different release"},
        ):
            (row,) = self.multi_archive(
                {"pkg.tar": {"pkg-1/code.c": SOURCE}, "b.tar": other}
            )
            self.assertEqual(row["status"], "ambiguous")

    def test_no_default_source_guess_for_overrides_or_vendored_copies(self):
        patch = 'PATCHES=( "${FILESDIR}/a.patch" )'
        for text, path in (
            (patch, "vendor/pkg-1/code.c"),
            ('S="${WORKDIR}/vendor"\n' + patch, "pkg-1/code.c"),
        ):
            trees = {"a.tar": {path: SOURCE}, "b.tar": {"lib/code.c": b"other"}}
            (row,) = self.multi_archive(trees, text)
            self.assertEqual(row["status"], "ambiguous")

    def test_do_not_combine_a_stack_across_archives(self):
        text = 'PATCHES=( "${FILESDIR}/a.patch" "${FILESDIR}/b.patch" )'
        rows = self.multi_archive(
            {
                "a.tar": {"pkg-1/code.c": SOURCE},
                "b.tar": {"lib/code.c": b"other", "lib/two.c": SOURCE},
            },
            text,
        )
        self.assertEqual(rows[0]["status"], "ambiguous")

    def test_unreadable_source_keeps_other_results(self):
        from inventory import verify

        def verify_one(path, expected):
            if path.name == "broken.tar":
                raise PermissionError("test archive not readable")
            return verify(path, expected)

        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("broken", "ok"):
                self.make_source(root, name, 'PATCHES=( "${FILESDIR}/a.patch" )')
            with patch("patches.verify", side_effect=verify_one):
                rows = audit(root, [root])
            self.assertEqual([r["status"] for r in rows], ["unreadable", "clean"])
            self.assertEqual(rows[0]["archive"], "broken.tar")
            self.assertIn("test archive not readable", rows[0]["detail"])

    def test_crlf_normalization_is_ordered_and_scoped(self):
        sed = r"sed -i 's/\r$//' code.c two.c || die"
        apply = 'eapply "${FILESDIR}/a.patch"'
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name, body in (
                ("converted", [sed, apply]),
                ("ignored", ["use foo && " + sed, apply]),
                ("late", [apply, sed]),
                ("other", [sed.replace("code.c", "other.c"), apply]),
            ):
                text = "src_prepare() {\n" + "\n".join(body) + "\n}"
                self.make_source(root, name, text, SOURCE.replace(b"\n", b"\r\n"))
            rows = audit(root, [root])
            self.assertEqual(
                [r["status"] for r in rows],
                ["clean", "no-match", "no-match", "no-match"],
            )
            self.assertIn("CRLF normalized", rows[0]["detail"])

    def test_duplicate_array_member_is_replayed_twice(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            self.make_source(
                root,
                "repeat",
                'PATCHES=( "${FILESDIR}/a.patch" "${FILESDIR}/a.patch" )',
            )
            rows = audit(root, [root])
            self.assertEqual(
                [row["status"] for row in rows], ["clean", "reverse-clean"]
            )

    def test_security_requires_proven_implicit_hook(self):
        from patches import _prepare_steps

        array = 'PATCHES=( "${FILESDIR}/a.patch" )\n'
        for inherit in ("", "inherit cmake", "inherit distutils-r1"):
            with self.subTest(inherit=inherit):
                self.assertEqual(self.applied(inherit + "\n" + array), ("a.patch",))
        for inherit in (
            "inherit kernel-2",
            "inherit cmake unknown",
            'inherit "${HELPER}"',
            "DISTUTILS_OPTIONAL=1\ninherit distutils-r1",
            "inherit distutils-r1\npython_prepare_all() { :; }",
        ):
            with self.subTest(inherit=inherit):
                text = inherit + "\n" + array
                self.assertEqual(self.applied(text), ())
                # Generic patch QA can still probe the array.
                steps = list(_prepare_steps(text, "pkg", "1", ["a.patch"]))
                self.assertEqual([step.name for step in steps], ["a.patch"])
                self.assertEqual(
                    self.applied(text + "src_prepare() { default; }"), ("a.patch",)
                )

    def test_reversed_patch_gets_no_security_credit(self):
        array = 'PATCHES=( "${FILESDIR}/a.patch" )\n'
        for command in (
            'eapply -R "${FILESDIR}/a.patch"',
            'use test && eapply -p1 --reverse "${FILESDIR}/a.patch"',
            'patch -Rp1 < "${FILESDIR}/a.patch"',
            'eapply -R "${PATCHES[@]}"',
        ):
            with self.subTest(command=command):
                self.assertEqual(
                    self.applied(array + "src_prepare() { default; " + command + "; }"),
                    (),
                )
        text = array + 'src_prepare() { default; eapply -R "${FILESDIR}/b.patch"; }'
        self.assertEqual(self.applied(text), ("a.patch",))
