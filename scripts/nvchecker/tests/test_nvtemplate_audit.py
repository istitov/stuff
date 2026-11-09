"""Check PyPI selection against the nvchecker implementation used by CI."""
import asyncio
import importlib.util
import json
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import patch

from nvchecker.core import apply_list_options, substitute_version
from nvchecker_source.pypi import get_version


SPEC = importlib.util.spec_from_file_location(
    "nvtemplate_audit", Path(__file__).resolve().parents[1] / "nvtemplate_audit.py"
)
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)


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
