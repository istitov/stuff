"""Check PyPI selection against the nvchecker implementation used by CI."""
import asyncio
import importlib.util
import json
import re
import tomllib
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from nvchecker.core import apply_list_options, substitute_version
from nvchecker_source.pypi import get_version

SPEC = importlib.util.spec_from_file_location(
    "nvtemplate_audit", Path(__file__).resolve().parents[1] / "nvtemplate_audit.py"
)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


class GitHubTemplateTests(unittest.TestCase):
    entries = tomllib.loads(Path(SPEC.origin).with_name("nvchecker.toml").read_text())

    def check_tags(self, atom, tags, expected):
        conf = self.entries[atom]
        self.assertTrue(conf["use_max_tag"])
        chosen = apply_list_options(tags, conf, atom)
        self.assertEqual(substitute_version(str(chosen), conf), expected)
        with patch.object(AUDIT, "ls_remote_tags", return_value=tags):
            result = AUDIT.audit_github(atom, conf, expected)
        self.assertEqual(result["upstream"], expected)
        self.assertEqual(result["verdict"], "OK", result)

    def test_qt6_stable_tags(self):
        atom = "dev-qt/qtdatavis3d"
        self.check_tags(atom, ["v6.12.1", "v6.13.0-beta1"], "6.12.1")
        # A future Qt 7 release should still prompt a template review.
        with patch.object(AUDIT, "ls_remote_tags", return_value=["v6.12.1", "v7.0.0"]):
            result = AUDIT.audit_github(atom, self.entries[atom], "6.12.1")
        self.assertEqual(result["upstream"], "6.12.1")
        self.assertEqual(result["verdict"], "OMISSION-SUSPECT")

    def test_archive_watches(self):
        cases = [
            ("dev-python/pyside", 'href="PySide6-6.12.1-src/"', 'href="PySide6-6.13.0-rc1-src/"', "6.12.1"),
            ("x11-libs/qscintilla", "/QScintilla_src-2.14.1.tar.gz", "/QScintilla-3.0.0.whl", "2.14.1"),
            ("games-roguelike/adom", '/current/adom_linux_debian_64_3.3.3.tar.gz"',
             '/current/adom_linux_debian_32_3.4.0.tar.gz"', "3.3.3"),
            ("media-gfx/dibuja", '/+download/dibuja-0.26.0.tar.gz"',
             '/+download/dibuja-0.27.0rc1.tar.gz"', "0.26.0"),
            ("sci-libs/pgplot", "Current version of PGPLOT is <b>5.2.2</b>",
             "earlier version of PGPLOT is <b>5.2.1</b>", "5.2.2"),
            ("sci-physics/bgmn", '/bgmn-4.2.23-x86_64.tar.gz"', '/bgmn-4.2.24-i686.tar.gz"', "4.2.23"),
            ("sci-physics/ifeffit", 'href="ifeffit_1.2.11d.orig.tar.gz"',
             'href="ifeffit_1.2.11d-1.debian.tar.xz"', "1.2.11d"),
            ("dev-vcs/fossil", ">version-2.28</span>", "Fossil 2.29", "2.28"),
            ("sci-mathematics/sofastatistics", "/sofastats-1.5.7.tar.gz", "/sofastats-1.5.8-1_all.deb", "1.5.7"),
            ("www-misc/httraqt", "/httraqt-1.4.11.tar.gz", "/httraqt-1.4.12rc1.tar.gz", "1.4.11"),
        ]
        for atom, good, other, version in cases:
            with self.subTest(atom=atom):
                self.assertEqual(re.findall(self.entries[atom]["regex"], good + " " + other), [version])

    def test_ifeffit_letter_suffix(self):
        atom = "sci-physics/ifeffit"
        versions = ["1.2.11d", "1.2.9d", "1.2.11c"]
        self.assertEqual(apply_list_options(versions, self.entries[atom], atom), "1.2.11d")

    def test_therock_patches_and_plain_minor_tags(self):
        for tags, expected in (
            (["therock-10.2", "therock-10.2.1", "therock-10.3-rc1"], "10.2.1"),
            (["therock-7.14.1", "therock-10.2"], "10.2.0"),
        ):
            self.check_tags("dev-build/rocm-cmake", tags, expected)

    def test_patch_releases_still_surface(self):
        for atom, stable, noise in (
            ("dev-python/mkl-fft", "2.4.0", "2.5.0dev0"),
            ("dev-util/bats-assert", "v2.2.4", "v2.2.5-0"),
            ("media-libs/openexr", "v3.5.5", "v3.5.6-rc"),
            ("sci-ml/amd-gaia", "v0.28.2", "v0.28.3-rc18"),
        ):
            with self.subTest(atom=atom):
                self.check_tags(atom, [stable, noise], stable.removeprefix("v"))
                patch_tag = stable.rsplit(".", 1)[0] + ".10"
                self.check_tags(atom, [stable, patch_tag, noise], patch_tag.removeprefix("v"))

    def test_xrt_uses_dated_tags(self):
        tags = ["2019.2.0.3", "2.23.244", "202620.2.26.149", "202610.2.23.244",
                "202620.2.26.0_Petalinux", "202710.2.27.0-rc1"]
        self.check_tags("dev-util/xrt", tags, "2.26.149")
        self.check_tags("dev-util/xrt", tags + ["202620.2.26.150"], "2.26.150")

    def test_pocketfft_cpp_snapshot(self):
        atom = "dev-libs/pocketfft"
        conf = self.entries[atom]
        self.assertFalse(conf.get("use_max_tag"))
        self.assertEqual(conf["branch"], "cpp")
        date = "2026.12.01"
        self.assertEqual(substitute_version("20261201.135238", conf), date)
        reply = {"sha": "a" * 40, "commit": {"committer": {"date": "2026-12-01T13:52:38Z"}}}
        with patch.object(AUDIT.subprocess, "run", return_value=SimpleNamespace(stdout=json.dumps(reply))) as run:
            result = AUDIT.audit_github(atom, conf, date)
        self.assertTrue(run.call_args.args[0][-1].endswith("/mreineck/pocketfft/commits/cpp"))
        self.assertEqual(result["upstream"], date)
        self.assertEqual(result["verdict"], "OK")


class PyPITemplateTests(unittest.TestCase):
    def compare(self, options, releases):
        data = {"info": {"version": "99.0"}, "releases": releases}
        conf = {"source": "pypi", "pypi": "example", **options}

        class Cache:
            async def get_json(self, url):
                return data

        versions = asyncio.run(get_version("example", conf, cache=Cache()))
        expected = apply_list_options(versions, conf, "example")
        expected = substitute_version(str(expected), conf) if expected else None
        response = SimpleNamespace(returncode=0, stdout=json.dumps(data))
        with patch.object(AUDIT.subprocess, "run", return_value=response):
            actual = AUDIT.audit_pypi("example", conf, None)
        self.assertEqual(actual["upstream"], expected)
        self.assertEqual(actual["verdict"], "OK" if expected else "UNRESOLVED")

    def test_selection_options(self):
        releases = {
            "1.9": [{"yanked": False}],
            "1.10": [{"yanked": False}],
            "2.0": [{"yanked": True}],
            "3.0rc1": [{"yanked": False}],
            "invalid": [],
        }
        for options in (
            {},
            {"use_pre_release": True},
            {"include_regex": r"1\..*"},
            {"exclude_regex": r"1\.10"},
            {"ignored": "1.10"},
            {"include_regex": r"4\..*"},
            {"include_regex": "", "exclude_regex": ""},
        ):
            with self.subTest(options=options):
                self.compare(options, releases)

    def test_version_rewrite(self):
        self.compare(
            {"from_pattern": r"^(\d+\.\d+\.\d+)\.post(\d+)$",
             "to_pattern": r"\1_p\2"},
            {"1.2.3.post20261109": [{"yanked": False}]},
        )

    def test_empty_releases(self):
        self.compare({}, {})

    def test_unsupported_sort_is_explicit(self):
        with self.assertRaisesRegex(ValueError, "parse_version"):
            AUDIT.pypi_latest("example", {"sort_version_key": "vercmp"})


if __name__ == "__main__":
    unittest.main()
