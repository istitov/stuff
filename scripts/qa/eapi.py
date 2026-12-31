#!/usr/bin/env python3
"""List EAPI 9 migration blockers in the current inherited eclass graph."""

import argparse
import csv
import hashlib
import re
import sys
from functools import cache
from pathlib import Path

from inventory import inventory


@cache
def support(root, gentoo, name, digest):
    path = root / "eclass" / f"{name}.eclass"
    if not path.is_file():
        path = gentoo / "eclass" / path.name
    if not path.is_file() or hashlib.md5(path.read_bytes()).hexdigest() != digest:
        raise SystemExit(
            f"Missing or stale {path}, check --gentoo and run pmaint regen $PWD"
        )
    match = re.search(
        r"^#[ \t]*@SUPPORTED_EAPIS:([^\n]*)", path.read_text(), re.MULTILINE
    )
    return match[1].split() if match else []


def blockers(root, gentoo, meta):
    blocked, unknown = [], []
    fields = iter(meta.get("_eclasses_", "").split())
    for name, digest in zip(fields, fields, strict=True):
        versions = support(root, gentoo, name, digest)
        if not versions:
            unknown.append(name)
        elif "9" not in versions:
            blocked.append(name)
    return ",".join(blocked), ",".join(unknown)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--gentoo", type=Path, required=True)
    args = parser.parse_args()
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(("ebuild", "EAPI", "blocking_eclasses", "undeclared_support"))
    for cpv, _, meta in inventory(args.root):
        writer.writerow(
            (cpv, meta.get("EAPI", "0"), *blockers(args.root, args.gentoo, meta))
        )


if __name__ == "__main__":
    main()
