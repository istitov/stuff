"""Audit expanded SRC_URI, Manifest integrity and extra-stuff publication."""

import argparse
import collections
import concurrent.futures
import json
import random
import subprocess
import sys
import threading
from pathlib import Path
from urllib.parse import urlsplit

from inventory import inventory, manifest, sources, verify

MIRRORS = {"cpan": "https://cpan.metacpan.org/", "gnome": "https://download.gnome.org/"}
REMOTE = "https://github.com/istitov/extra-stuff.git"


def probe(url, timeout=20):
    parsed = urlsplit(url)
    if parsed.scheme == "mirror" and parsed.netloc in MIRRORS:
        url = MIRRORS[parsed.netloc] + parsed.path.lstrip("/")
    if urlsplit(url).scheme not in ("http", "https"):
        return "unsupported"
    cmd = [
        "curl",
        "-q",
        "-sL",
        "--proto",
        "=http,https",
        "--max-time",
        str(timeout),
        "--connect-timeout",
        "7",
        "--max-redirs",
        "6",
        "-o",
        "/dev/null",
        "-w",
        "%{http_code}",
    ]
    result = subprocess.run(
        [*cmd, "-I", "--", url], capture_output=True, text=True, check=False
    )
    if result.stdout in ("403", "404", "405", "501"):
        # HEAD may be disabled. Bound the fallback even when Range is ignored.
        result = subprocess.run(
            [*cmd, "--range", "0-0", "--max-filesize", "1", "--", url],
            capture_output=True,
            check=False,
            text=True,
        )
    if result.returncode and not (
        result.returncode == 63 and result.stdout.startswith(("2", "4", "5"))
    ):
        return f"curl-{result.returncode}"
    return result.stdout


def tag_of(url):
    parsed = urlsplit(url)
    prefix = {
        "raw.githubusercontent.com": "/istitov/extra-stuff/",
        "codeberg.org": "/istitov/extra-stuff/raw/tag/",
        "gitlab.com": "/istitov/extra-stuff/-/raw/",
    }.get(parsed.netloc)
    if prefix and parsed.path.startswith(prefix):
        return parsed.path[len(prefix) :].split("/")[0]


def catalog(root, packages):
    urls = collections.defaultdict(dict)
    expected = {}
    owners = collections.defaultdict(set)
    seen = set()
    for cpv, path, meta in inventory(root):
        if packages and cpv.cp not in packages:
            continue
        if cpv.cp not in seen:
            for name, record in manifest(path.parent / "Manifest"):
                if expected.setdefault(name, record) != record:
                    raise ValueError(f"conflicting Manifest for {name}")
            seen.add(cpv.cp)
        for name, url in sources(meta):
            urls[name][url] = None
            owners[name].add(cpv.cp)
    if set(packages) - seen:
        raise ValueError(f"unknown packages: {sorted(set(packages) - seen)}")
    return urls, expected, owners


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--distdir", type=Path)
    parser.add_argument("--tags", action="store_true")
    parser.add_argument(
        "--timeout", type=int, default=20, help="Seconds per HTTP attempt"
    )
    parser.add_argument("--remote", choices=["all", "primary", "bundles", "standard"])
    parser.add_argument("--jobs", type=int, default=6, choices=range(1, 17))
    parser.add_argument("packages", nargs="*")
    args = parser.parse_args()
    if args.timeout <= 0:
        parser.error("--timeout must be positive")
    try:
        urls, expected, owners = catalog(args.root, args.packages)
    except ValueError as exc:
        parser.error(str(exc))
    problems = 0
    for name in sorted(urls.keys() ^ expected.keys()):
        print(
            json.dumps(
                {
                    "name": name,
                    "error": "missing Manifest entry"
                    if name in urls
                    else "unused Manifest entry",
                }
            )
        )
        problems += 1
    refs = {tag for group in urls.values() for u in group if (tag := tag_of(u))}
    if args.remote == "bundles" and not refs:
        parser.error("No extra-stuff tags found for the selected packages")
    if args.tags and refs:
        output = subprocess.check_output(
            ["git", "ls-remote", "--tags", "--refs", REMOTE], text=True
        )
        published = {line.split("refs/tags/", 1)[1] for line in output.splitlines()}
        for tag in sorted(refs - published):
            print(json.dumps({"error": "missing tag", "tag": tag}))
            problems += 1
    jobs = list(urls.keys() & expected.keys())
    if args.remote == "bundles" and not args.distdir:
        jobs = [name for name in jobs if any(tag_of(url) for url in urls[name])]
    jobs.sort()
    random.Random(42).shuffle(jobs)
    limits = {
        host: threading.BoundedSemaphore(4)
        for host in {urlsplit(u).netloc for group in urls.values() for u in group}
    }

    def inspect(name):
        row = {"name": name, "owners": sorted(owners[name]), "urls": {}}
        if args.distdir:
            try:
                row["cache"] = verify(args.distdir / name, expected[name])
            except OSError as exc:
                row["cache"] = "unreadable"
                row["error"] = str(exc)
        for url in urls[name]:
            if not args.remote or args.remote == "bundles" and not tag_of(url):
                continue
            if args.remote == "standard" and (
                "/texlive/" in url
                or "/tlnet/" in url
                or urlsplit(url).netloc == "static.crates.io"
            ):
                continue
            with limits[urlsplit(url).netloc]:
                status = probe(url, args.timeout)
            row["urls"][url] = status
            if args.remote == "primary" and status.startswith("2"):
                break
        return row

    with concurrent.futures.ThreadPoolExecutor(args.jobs) as pool:
        for future in concurrent.futures.as_completed(
            [pool.submit(inspect, n) for n in jobs]
        ):
            row = future.result()
            results = row["urls"].values()
            if (
                row.get("cache") == "unreadable"
                or row.get("cache", "").endswith("mismatch")
                or (results and not any(s.startswith("2") for s in results))
            ):
                problems += 1
            print(json.dumps(row, sort_keys=True), flush=True)
    print(
        f"{len(jobs)} files, {len(refs)} referenced tags, {problems} problems",
        file=sys.stderr,
    )
    return int(bool(problems))


if __name__ == "__main__":
    sys.exit(main())
