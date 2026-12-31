"""Generate TeX Live snapshot candidates offline, without updating reviewed data."""

import argparse
import json
import lzma
import re
import tarfile
import tempfile
from collections import defaultdict
from pathlib import Path

from texlive_components import inputs, load_index, matched, read
from texlive_identities import fingerprint, git_contents, git_paths, registry
from texlive_snapshots import Snapshots, family, release


def git_candidates(groups, members, directory):
    """Keep provenance manual. Derive only hashes from verified local inputs."""
    result = []
    for pin in groups:
        archive = pin["archive"]
        if archive not in members:
            raise ValueError(f"{archive}: no matching Git container")
        sha, paths = members[archive]
        if pin.get("sha512", sha) != sha:
            raise ValueError(f"{archive}: changed Git container")
        if not pin["repository"].strip() or ("paths" in pin) == ("suffixes" in pin):
            raise ValueError(f"{archive}: supply a repository and one Git selector")
        names = git_paths(pin, paths)
        candidate = {"archive": archive, "sha512": sha, **pin}
        candidate["paths_sha256"] = fingerprint(names)
        candidate["contents_sha256"] = git_contents(directory, candidate, names)
        result.append(candidate)
    return result


def collection_pins(containers, commands, archives, reviewed, url):
    """A single PV record must describe every revision still in the tree."""
    packages = {}
    for cpv, digest in sorted(containers.items()):
        selected = archives[cpv]
        entry = {
            "containers_sha256": digest,
            "references": len(selected),
            "bin_targets": len(commands[cpv]),
        }
        names = sorted(name for name, sha in selected if (name, sha) in reviewed)
        if names:
            entry["reviewed"] = names
        pv = release(cpv)
        if packages.setdefault(pv, entry) != entry:
            raise ValueError(f"{cpv}: conflicting revisions for {pv}")
    return {
        "url": url,
        "collections": len(packages),
        "references": sum(p["references"] for p in packages.values()),
        "bin_targets": sum(p["bin_targets"] for p in packages.values()),
        "packages": packages,
    }


def check_labels(containers, indexes):
    if containers.keys() != indexes.keys():
        raise ValueError(
            f"Update snapshot labels: {sorted(containers.keys() ^ indexes.keys())}"
        )
    owners = {}
    for label, revisions in containers.items():
        if not indexes[label]["url"].startswith("https://"):
            raise ValueError(f"{label}: expected an HTTPS index URL")
        for cpv in revisions:
            if owners.setdefault(release(cpv), label) != label:
                raise ValueError(f"{cpv}: revisions span multiple snapshots")
    live = {family(pv) for pv in owners}
    for index in indexes.values():
        for pv in index.get("packages", {}):
            if family(pv) not in live:
                raise ValueError(f"{pv}: lost collection coverage")


def generate(root, index_dir, replay):
    snapshots = Snapshots()
    refs, commands = inputs(root, {}, snapshots)
    indexes = read("indexes")
    check_labels(snapshots.containers, indexes)
    pending = {(cpv, path) for cpv, targets in commands.items() for path in targets}
    groups = read("git")
    wanted = {g["archive"] for g in groups}
    members = {}
    archives = defaultdict(set)
    identities = registry(read("sources"), read("maven"))
    unmatched = set(identities)
    for label, keys in refs.items():
        path = load_index(label, indexes, index_dir, fetch=False)
        with lzma.open(path, "rt", encoding="utf8") as stream:
            for cpv, (name, _, sha), _, part, paths in matched(stream, keys):
                archives[cpv].add((name, sha))
                if name in wanted and members.setdefault(name, (sha, paths)) != (
                    sha,
                    paths,
                ):
                    raise ValueError(f"{name}: inconsistent Git container")
                for member in paths:
                    unmatched.discard((name, sha, member))
                    if part == "run":
                        pending.discard((cpv, re.sub("^RELOC/", "texmf-dist/", member)))
    if pending:
        raise ValueError(f"Unmatched BINSCRIPTS entries: {sorted(pending)[:3]}")
    if unmatched:
        raise ValueError(f"{min(unmatched)[0]}: stale reviewed identity")

    git = git_candidates(groups, members, replay)
    reviewed = {(name, sha) for name, sha, _ in identities}
    reviewed.update((g["archive"], g["sha512"]) for g in git)
    pins = {
        label: collection_pins(
            snapshots.containers[label], commands, archives, reviewed, index["url"]
        )
        for label, index in indexes.items()
    }
    return {"indexes": pins, "git": git}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--index-dir", type=Path, required=True)
    parser.add_argument(
        "--replay", type=Path, required=True, help="Git container directory"
    )
    parser.add_argument("--output", type=Path, required=True, help="new directory")
    args = parser.parse_args()
    if args.output.exists() or args.output.is_symlink():
        parser.error(f"Output already exists: {args.output}")
    try:
        candidates = generate(args.root, args.index_dir, args.replay)
        # Publish both files together on the same filesystem.
        with tempfile.TemporaryDirectory(dir=args.output.parent) as tmp:
            for name, data in candidates.items():
                path = Path(tmp) / f"texlive_{name}.json"
                path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf8")
            Path(tmp).rename(args.output)
    except (
        OSError,
        EOFError,
        ValueError,
        KeyError,
        tarfile.TarError,
        lzma.LZMAError,
    ) as error:
        parser.error(str(error))


if __name__ == "__main__":
    main()
