import base64
import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from npm_deps import pins


def package(name="lib", **kwargs):
    base = name.split("/")[-1]
    digest = base64.b64encode(hashlib.sha512(b"test").digest()).decode()
    return {
        "version": "1.0.0",
        "resolved": f"https://registry.npmjs.org/{name}/-/{base}-1.0.0.tgz",
        "integrity": f"sha512-{digest}",
        **kwargs,
    }


def lock(*entries):
    packages = {"": {}}
    packages.update({f"node_modules/{i}": item for i, item in enumerate(entries)})
    return {"lockfileVersion": 3, "packages": packages}


class NpmDepsTest(unittest.TestCase):
    def test_cli_selects_32_bit_arm_separately(self):
        data = lock(
            package("arm-only", optional=True, cpu=["arm"]),
            package("arm64-only", optional=True, cpu=["arm64"]),
            package("common"),
        )
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "package-lock.json"
            path.write_text(json.dumps(data))
            tool = Path(__file__).with_name("npm_deps.py")
            output = subprocess.check_output(
                [sys.executable, tool, path, "--cpu", "x64", "--cpu", "arm"], text=True
            )
        self.assertIn("arm-only@1.0.0", output)
        self.assertIn("common@1.0.0", output)
        self.assertNotIn("arm64-only", output)

    def test_scopes_aliases_and_bundled_entries(self):
        data = lock(package(), package("@types/lib"), package(), {"inBundle": True})
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            for name in ("lib", "types+lib"):
                (directory / f"npm-{name}-1.0.0.tgz").write_bytes(b"test")
            self.assertEqual(
                pins(data, ["x64"], directory), ["@types/lib@1.0.0", "lib@1.0.0"]
            )
            (directory / "npm-types+lib-1.0.0.tgz").write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "integrity mismatch"):
                pins(data, ["x64"], directory)

    def test_only_filter_incompatible_optional_packages(self):
        data = lock(
            package("base", os=["darwin"]),
            package("mac", optional=True, os=["!linux"]),
            package("arm", optional=True, cpu=["arm64"]),
            package("linux", optional=True, os=["linux"], cpu=["!arm64"]),
        )
        self.assertEqual(pins(data, ["x64"]), ["base@1.0.0", "linux@1.0.0"])
        self.assertEqual(
            pins(data, ["x64", "arm64"]), ["arm@1.0.0", "base@1.0.0", "linux@1.0.0"]
        )

    def test_reject_unsupported_sources_and_inconsistent_pins(self):
        other = base64.b64encode(b"a" * 64).decode()
        for item in (
            package(resolved="git+https://example.org/a"),
            package(resolved="https://registry.npmjs.org/foo/-/lib-1.0.0.tgz"),
            package(integrity="sha512-YQ=="),
            package(integrity="sha512-" + other),
            package(version="2.0.0"),
            {"link": True},
        ):
            with self.subTest(item=item), self.assertRaises(ValueError):
                pins(lock(package(), item), ["x64"])
