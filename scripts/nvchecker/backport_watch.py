#!/usr/bin/env python3
"""Compare upstream backport evidence with a reviewed baseline."""

import argparse
import json
import os
import re
import subprocess
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from urllib.request import Request, urlopen

from security_audit import HERE, ROOT, advisory

PULL = re.compile(r"https://github\.com/([\w.-]+/[\w.-]+)/pull/(\d+)\b")
API = "https://api.github.com/repos/"
PLUGIN = "jchv/deadbeef-vgmstream"
# Track competing upstream proposals for as long as their backport is in use.
ALTERNATIVES = {"ggml-org/llama.cpp/pulls/35110": "ggml-org/llama.cpp/pulls/34105"}


def watches(records, root):
    """Derive coverage from the registry and the public PRs in its patches."""
    targets = defaultdict(set)
    for record in records:
        package = record["package"]
        for identifier in record.get("ids") or [record["id"]]:
            targets[identifier].add(package)
        if "patch" in record:
            patch = root / package / "files" / record["patch"]
            for repo, number in PULL.findall(patch.read_text()):
                key = f"{repo}/pulls/{number}"
                targets[key].add(package)
                if key in ALTERNATIVES:
                    targets[ALTERNATIVES[key]].add(package)
        if package == "media-plugins/deadbeef-vgmstream":
            targets[f"{PLUGIN}/git/trees/HEAD"].add(package)
    return targets


def revision(value):
    if not re.fullmatch("[0-9a-f]{40}", value):
        raise ValueError("invalid upstream revision")
    return value


def github(key):
    """Send credentials only to GitHub and never across a redirect."""
    request = Request(API + key)
    if token := os.environ.get("GITHUB_TOKEN"):
        request.add_unredirected_header("Authorization", "Bearer " + token)
    with urlopen(request, timeout=30) as response:
        return json.load(response)


def observe(key):
    if "/" not in key:
        data = advisory(key)
        if data.get("withdrawn"):
            return ["withdrawn"]
        return sorted(
            {
                f"{span.get('repo') or span['type']} {event['fixed']}"
                for affected in data["affected"]
                for span in affected.get("ranges", [])
                for event in span["events"]
                if "fixed" in event
            }
        )

    data = github(key)
    if key == f"{PLUGIN}/git/trees/HEAD":
        if data["truncated"]:
            raise ValueError("incomplete plugin tree")
        (link,) = [e for e in data["tree"] if e["path"] == "vgmstream"]
        if link["type"] != "commit" or link["mode"] != "160000":
            raise ValueError("decoder is no longer a Git submodule")
        return [revision(link["sha"])]

    if data["url"] != API + key or data["state"] not in ("open", "closed"):
        raise ValueError("unexpected pull request")
    if type(data["merged"]) is not bool:
        raise ValueError("missing merge status")
    if data["merged"]:
        return ["merged", revision(data["merge_commit_sha"])]
    return [data["state"], revision(data["head"]["sha"])]


def status(key, expected, current):
    if current == expected:
        return "ok"
    # Moving proposals and the plugin's default branch are context, not fixes.
    if expected and (
        key == f"{PLUGIN}/git/trees/HEAD"
        or (
            "/pulls/" in key
            and current[0] in ("open", "closed")
            and expected[0] == current[0]
        )
    ):
        return "info"
    return "review"


def compare(targets, baseline):
    def check(key):
        row = {
            "source": key,
            "packages": sorted(targets.get(key, ())),
            "expected": baseline.get(key),
        }
        if key not in targets:
            return dict(row, status="obsolete")
        try:
            current = observe(key)
        except (
            ValueError,
            KeyError,
            TypeError,
            OSError,
            subprocess.SubprocessError,
        ) as exc:
            return dict(row, status="error", error=str(exc))
        return dict(
            row,
            status=status(key, row["expected"], current),
            current=current,
        )

    with ThreadPoolExecutor(max_workers=5) as pool:
        return list(pool.map(check, sorted(set(targets) | set(baseline))))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", type=Path, help="write all observations")
    args = parser.parse_args()
    targets = watches(json.loads((HERE / "security_backports.json").read_text()), ROOT)
    baseline = json.loads((HERE / "backport_watch.json").read_text())
    rows = compare(targets, baseline)
    if args.json:
        args.json.write_text(json.dumps(rows, indent=2) + "\n")
    changes = [r for r in rows if r["status"] != "ok"]
    alerts = [r for r in changes if r["status"] != "info"]
    print(
        f"Backport monitoring checked {len(rows)} sources, {len(alerts)} need attention."
    )
    for row in changes:
        print(
            row["status"],
            ", ".join(row["packages"]),
            row["source"],
            row["expected"],
            "->",
            row.get("current", row.get("error", "obsolete")),
        )
    return int(bool(alerts) or not rows)


if __name__ == "__main__":
    raise SystemExit(main())
