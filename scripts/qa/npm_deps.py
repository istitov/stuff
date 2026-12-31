"""Generate npm-offline.eclass pins from a release's package-lock.json."""

import argparse
import base64
import hashlib
import json
import re
from pathlib import Path

REGISTRY = re.compile(
    r"https://registry\.npmjs\.org/(?P<name>(?:@[a-zA-Z0-9._-]+/)?"
    r"(?P<base>[a-zA-Z0-9._-]+))/-/(?P=base)-(?P<version>[0-9][a-zA-Z0-9.+-]*)\.tgz"
)


def supports(values, targets):
    """Match npm's positive and negative os/cpu selectors."""
    allowed = {item for item in values if not item.startswith("!")}
    return any(
        (not allowed or target in allowed) and f"!{target}" not in values
        for target in targets
    )


def pins(lock, cpus, distdir=None):
    if lock.get("lockfileVersion") != 3 or "" not in lock["packages"]:
        raise ValueError("expected an npm v3 lockfile with a root package")
    seen = {}
    for path, package in lock["packages"].items():
        if not path or package.get("inBundle"):
            continue
        if package.get("optional") and (
            not supports(package.get("os", []), {"linux"})
            or not supports(package.get("cpu", []), cpus)
        ):
            continue
        # The registry URL identifies the real package behind an npm alias.
        match = REGISTRY.fullmatch(package.get("resolved", ""))
        if not match or match["version"] != package["version"]:
            raise ValueError(f"{path}: unsupported registry URL or version")
        algo, _, value = package.get("integrity", "").partition("-")
        digest = base64.b64decode(value, validate=True)
        if algo != "sha512" or len(digest) != 64:
            raise ValueError(f"{path}: expected a SHA512 integrity pin")
        name, version = match["name"], match["version"]
        flat = name.removeprefix("@").replace("/", "+")
        filename = f"npm-{flat}-{version}.tgz"
        pin = f"{name}@{version}"
        if seen.setdefault(filename, (pin, digest)) != (pin, digest):
            raise ValueError(f"{path}: inconsistent pins for {filename}")
    if not seen:
        raise ValueError("no registry tarballs selected")
    if distdir is not None:
        for filename, (_, expected) in seen.items():
            with (distdir / filename).open("rb") as stream:
                if hashlib.file_digest(stream, "sha512").digest() != expected:
                    raise ValueError(f"{filename}: integrity mismatch")
    return sorted(pin for pin, _ in seen.values())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("lockfile", type=Path)
    parser.add_argument(
        "--cpu", action="append", required=True, choices=["x64", "arm64", "arm"]
    )
    parser.add_argument("--distdir", type=Path, help="verify tarballs against the lock")
    args = parser.parse_args()
    try:
        packages = pins(json.loads(args.lockfile.read_bytes()), args.cpu, args.distdir)
    except (ValueError, KeyError, OSError) as exc:
        parser.error(str(exc))
    print('NPM_PACKAGES="')
    for pin in packages:
        print(f"\t{pin}")
    print('"')


if __name__ == "__main__":
    main()
