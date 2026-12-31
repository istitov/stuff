"""Cross-check TeX Live snapshot inputs against local TLPDB indexes and Manifests."""

import argparse
import csv
import lzma
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

from inventory import inventory, manifest, sources, verify

SOURCE = re.compile(r"texlive-\d{8}-source\.tar\.xz")
MODULE = re.compile(r".+\.r\d+\.tar\.xz")
SNAPSHOT = re.compile(r"_p\d{5,}(?:-r\d+)?$")


def containers(record):
    """Match the data, documentation and source containers separately."""
    if not record.get("revision", "").isdigit():
        return
    for part in ("", "doc", "src"):
        digest = record.get(part + "containerchecksum", "")
        size = record.get(part + "containersize", "")
        if re.fullmatch("[0-9a-f]{128}", digest) and size.isdigit():
            suffix = {"": "", "doc": ".doc", "src": ".source"}[part]
            yield (
                f"{record['name']}{suffix}.r{record['revision']}.tar.xz",
                int(size),
                digest,
            )


def packages(lines):
    """Read TLPDB records, preserving each container's separate file list."""
    record = {}
    section = None
    for line in lines:
        if line.startswith(" "):
            if section:
                # The path may be followed by TLPDB attributes e.g. details.
                record[section].append(
                    line.strip().split(" details=", 1)[0].split(" language=", 1)[0]
                )
            continue
        key, _, value = line.strip().partition(" ")
        section = None
        if key == "name":
            if record.get("name"):
                yield record
            record = {"name": value}
        elif key in ("runfiles", "docfiles", "srcfiles", "binfiles"):
            section = key
            record.setdefault(key, [])
        elif key in (
            "revision",
            "catalogue-version",
            "catalogue-ctan",
            "catalogue",
        ) or key.startswith(("container", "doccontainer", "srccontainer")):
            record[key] = value
    if record.get("name"):
        yield record


def records(lines):
    for record in packages(lines):
        yield from containers(record)


def snapshots(root):
    for cpv, path, meta in inventory(root):
        if not SNAPSHOT.search(cpv.version):
            continue
        names = {name for name, uri in sources(meta)}
        if not (
            {"texlive-common", "texlive-module"} & set(meta.get("INHERIT", "").split())
            or any(SOURCE.fullmatch(n) for n in names)
        ):
            continue
        if not names:
            raise ValueError(f"{cpv}: missing source metadata")
        digests = dict(manifest(path.parent / "Manifest"))
        for name in sorted(names):
            yield str(cpv), name, digests[name]


def check(entries, indexes, distdir):
    cache = {}
    for cpv, name, expected in entries:
        size, hashes = expected
        evidence = ""
        jar = cpv.startswith("dev-texlive/texlive-binextra-") and name.endswith(".jar")
        if SOURCE.fullmatch(name) or jar:
            key = (name, size, tuple(sorted(hashes.items())))
            if key not in cache:
                cache[key] = verify(distdir / name, expected)
            status = cache[key]
            evidence = "Maven JAR" if jar else "source archive"
        elif MODULE.fullmatch(name):
            matches = indexes.get((name, size, hashes["SHA512"]), set())
            status = "indexed" if matches else "unmatched"
            evidence = ",".join(sorted(matches))
        else:
            status = "unknown"
        yield cpv, name, size, hashes.get("SHA512", ""), status, evidence


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--distdir", type=Path, required=True)
    parser.add_argument(
        "indexes", nargs="+", type=Path, help="local texlive.tlpdb.xz files"
    )
    args = parser.parse_args()
    indexes = defaultdict(set)
    if len({p.name for p in args.indexes}) != len(args.indexes):
        parser.error("give each index a distinct filename")
    for path in args.indexes:
        with lzma.open(path, "rt", encoding="utf-8") as stream:
            for container in records(stream):
                indexes[container].add(path.name)
    rows = list(check(snapshots(Path(".")), indexes, args.distdir))
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(("cpv", "file", "size", "sha512", "status", "evidence"))
    writer.writerows(rows)
    counts = Counter(row[4] for row in rows)
    print(
        f"{len({r[0] for r in rows})} ebuilds, {len({r[1] for r in rows})} files, "
        f"references {dict(counts)}",
        file=sys.stderr,
    )
    return int(not rows or bool(set(counts) - {"verified", "indexed"}))


if __name__ == "__main__":
    raise SystemExit(main())
