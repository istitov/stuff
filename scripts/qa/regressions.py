"""Compare complete pkgcheck JSON streams without suppressing new versions."""

import argparse
import json
import subprocess
import sys
from collections import Counter
from pathlib import Path


def findings(lines):
    result = Counter()
    for line in lines:
        item = json.loads(line)
        if not isinstance(item, dict) or not item.get("__class__"):
            raise ValueError("Expected pkgcheck scan -R JsonStream output")
        result[json.dumps(item, sort_keys=True, ensure_ascii=False)] += 1
    return result


def compare(before, after):
    for status, items in [("new", after - before), ("resolved", before - after)]:
        for record in sorted(items.elements()):
            print(status, record, sep="\t")
    print(
        f"{sum((after - before).values())} new, {sum((before - after).values())} resolved, {sum((after & before).values())} unchanged",
        file=sys.stderr,
    )
    return int(bool(after - before))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("baseline", type=Path)
    parser.add_argument(
        "current", type=Path, nargs="?", help="Defaults to running a full pkgcheck scan"
    )
    args = parser.parse_args()
    before = findings(args.baseline.read_text().splitlines())
    if args.current:
        text = args.current.read_text()
    else:
        text = subprocess.check_output(
            ["pkgcheck", "scan", "-R", "JsonStream"], text=True
        )
    return compare(before, findings(text.splitlines()))


if __name__ == "__main__":
    sys.exit(main())
