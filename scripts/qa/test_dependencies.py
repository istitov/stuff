"""Regression cases for Python dependency coverage and interpreter evidence."""

import hashlib
import io
import tarfile
import tempfile
import unittest
from pathlib import Path
from zipfile import ZipFile

from dependencies import (
    audit,
    compare,
    lint_targets,
    metadata,
    metadata_files,
    python_evidence,
)
from portage.versions import _pkg_str


class DependencyTests(unittest.TestCase):
    def test_spacy_release_metadata_and_missing_caps(self):
        contents = {
            "pyproject.toml": b'[build-system]\nrequires = ["cython>=3,<4"]\n',
            "spacy/about.py": (
                b'__title__ = "spacy"\n__version__ = "3.8.21"\n'
                b'raise RuntimeError("never execute release sources")\n'
            ),
            "setup.cfg": (
                b"[options]\npython_requires = >=3.10,<3.16\n"
                b"install_requires =\n    # CLI\n    click>=8.2.1,<9\n"
                b"    tqdm>=4.38.0,<5\n[options.extras_require]\nextra = other\n"
            ),
            "test/spacy/about.py": b"ignored",
            "../setup.cfg": b"ignored",
        }
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "spacy.tar.gz"
            with tarfile.open(path, "w:gz") as archive:
                for name, body in contents.items():
                    info = tarfile.TarInfo(f"release/{name}")
                    info.size = len(body)
                    archive.addfile(info, io.BytesIO(body))
            self.assertEqual(set(metadata_files(path)), {"pyproject.toml"})
            data = metadata_files(path, spacy=True)
        name, version, requires, _, runtime, build = metadata(data)
        self.assertEqual((name, version, requires), ("spacy", "3.8.21", ">=3.10,<3.16"))
        self.assertEqual(build, ["cython>=3,<4"])
        meta = {
            "EAPI": "8",
            "RDEPEND": ">=dev-python/click-8.2.1 >=dev-python/tqdm-4.38",
        }
        self.assertEqual(
            compare(runtime, ["3.15"], meta, ["RDEPEND"]),
            (2, [], ["click<9,>=8.2.1", "tqdm<5,>=4.38.0"]),
        )
        meta["RDEPEND"] += " <dev-python/click-9 <dev-python/tqdm-5"
        self.assertEqual(compare(runtime, ["3.15"], meta, ["RDEPEND"]), (2, [], []))
        with self.assertRaisesRegex(ValueError, "literal"):
            metadata(data | {"spacy/about.py": b"__title__ = get_project()"})

    def test_markers_and_normalization(self):
        meta = {
            "EAPI": "8",
            "RDEPEND": "test? ( dev-python/a-b ) sci-ml/pytorch dev-python/other-bin",
        }
        count, missing, bounds = compare(
            [
                "a_b",
                "torch",
                "other",
                "dev; extra == 'test'",
                "windows; sys_platform == 'win32'",
                "new; python_version >= '3.14'",
                "old; python_version < '3.13'",
            ],
            ["3.13", "3.14"],
            meta,
            ("RDEPEND",),
        )
        self.assertEqual(count, 4)
        self.assertEqual(missing, ['new; python_version >= "3.14"'])
        self.assertFalse(bounds)

    def test_bound_and_blocker(self):
        meta = {
            "EAPI": "8",
            "BDEPEND": ">=dev-python/a-1 !dev-python/b <dev-python/c-3",
        }
        self.assertEqual(
            compare(["a<3", "b", "c<3"], ["3.14"], meta, ("BDEPEND",)),
            (3, ["b"], ["a<3"]),
        )

    def test_core_metadata_or_static_fallback(self):
        files = {
            "pyproject.toml": b'[project]\nname="sample"\ndependencies=["base"]\n[build-system]\nrequires=["builder"]\n'
        }
        self.assertEqual(metadata(files)[-2:], (["base"], ["builder"]))
        files["PKG-INFO"] = (
            b"Name: sample\nRequires-Dist: active\nRequires-Python: <3.15\n"
        )
        self.assertEqual(metadata(files)[-2:], (["active"], ["builder"]))
        self.assertIsNone(metadata({"PKG-INFO": b"Name: old\n"})[-2])

    def test_python_evidence(self):
        self.assertEqual(python_evidence("3.15", "<3.15", ["3.15"], []), "excluded")
        self.assertEqual(python_evidence("3.15", ">=3.10", [], []), "allowed")
        self.assertEqual(python_evidence("3.15", "", ["3.15"], []), "classified")
        self.assertEqual(
            python_evidence("3.14", "", [], ["a-1-cp313-cp313-linux_x86_64.whl"]),
            "no-wheel-tag",
        )
        self.assertEqual(
            python_evidence("3.14", "", [], ["a-1-cp39-abi3-linux_x86_64.whl"]),
            "wheel-tag",
        )

    def test_archive_members(self):
        with tempfile.TemporaryDirectory() as d:
            archive = Path(d) / "demo.tar.gz"
            with tarfile.open(archive, "w:gz") as tf:
                for name in ("../PKG-INFO", "demo/tests/PKG-INFO", "demo/PKG-INFO"):
                    info = tarfile.TarInfo(name)
                    info.size = 1
                    tf.addfile(info, io.BytesIO(b"x"))
                info = tarfile.TarInfo("demo/pyproject.toml")
                info.type = tarfile.SYMTYPE
                info.linkname = "/etc/passwd"
                tf.addfile(info)
            self.assertEqual(metadata_files(archive), {"PKG-INFO": b"x"})
            wheel = Path(d) / "demo.whl"
            with ZipFile(wheel, "w") as zf:
                zf.writestr("a.dist-info/METADATA", "Name: a")
            self.assertEqual(metadata_files(wheel), {"PKG-INFO": b"Name: a"})

    def test_lint(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "lint"
            path.write_text(
                "dev-python/demo\n  PythonCompatUpdate: version 2.0-r1: PYTHON_COMPAT update available: python3_15\n"
            )
            self.assertEqual(
                lint_targets(path), {"dev-python/demo-2.0-r1": "python3_15"}
            )

    def test_digest_and_version_before_comparison(self):
        with tempfile.TemporaryDirectory() as d:
            root = Path(d)
            package = root / "dev-python/demo"
            package.mkdir(parents=True)
            cpv = _pkg_str("dev-python/demo-1-r2", slot="0", repo="stuff", eapi="8")
            ebuild = package / "demo-1-r2.ebuild"
            meta = {
                "SRC_URI": "https://example.org/source.zip -> demo.zip",
                "IUSE": "python_targets_python3_14",
                "EAPI": "8",
            }
            archive = root / "demo.zip"

            def write(version):
                with ZipFile(archive, "w") as zf:
                    zf.writestr(
                        "source/PKG-INFO",
                        f"Name: demo\nVersion: {version}\nRequires-Python: <3.14\nRequires-Dist: example\n",
                    )
                data = archive.read_bytes()
                (package / "Manifest").write_text(
                    f"DIST demo.zip {len(data)} SHA512 {hashlib.sha512(data).hexdigest()}\n"
                )

            def check():
                return audit(cpv, ebuild, meta, [root], {}, 10000)

            write("2")
            self.assertEqual(check()["status"], "check-version")
            write("1")
            row = check()
            self.assertEqual(row["target_conflict"], "3.14")
            self.assertEqual(row["runtime_review"], "example")
            archive.write_bytes(b"x" * archive.stat().st_size)
            self.assertEqual(check()["status"], "hash-mismatch")
