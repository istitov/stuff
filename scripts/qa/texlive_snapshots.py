"""Review TeX snapshot changes separately from damaged or missing inputs."""

import hashlib
import re
from collections import defaultdict
from pathlib import Path

from inventory import manifest
from portage.versions import _pkg_str


def bind_indexes(indexes):
    """TLPDB is a QA download, so its DIST rows live beside the QA scripts."""
    rows = list(manifest(Path(__file__).with_name("texlive.Manifest")))
    pins = dict(rows)
    if len(pins) != len(rows) or set(pins) != {
        f"{label}.tlpdb.xz" for label in indexes
    }:
        raise ValueError("TLPDB Manifest and reviewed releases disagree")
    for label, entry in indexes.items():
        pin = pins[f"{label}.tlpdb.xz"]
        if set(pin[1]) != {"BLAKE2B", "SHA512"}:
            raise ValueError(f"{label}: missing TLPDB digests")
        entry["tlpdb"] = pin
    return indexes


def stamp(rows):
    """Hash sorted, deduplicated Manifest tuples, independently of ebuild revisions."""
    digest = hashlib.sha256()
    for row in sorted(rows):
        digest.update((row + "\n").encode())
    return digest.hexdigest()


def release(cpv):
    return re.sub(r"-r\d+$", "", str(cpv))


def family(cpv):
    """Match a successor only within the same package and TeX year."""
    version = _pkg_str(cpv)
    return version.cp, version.version.partition("_")[0]


class Snapshots:
    def __init__(self):
        self.containers = defaultdict(dict)

    def add(self, label, cpv, archives, expected):
        rows = []
        for name in archives:
            size, hashes = expected[name]
            rows.append(
                f"DIST {name} {size} BLAKE2B {hashes['BLAKE2B']} SHA512 {hashes['SHA512']}"
            )
        self.containers[label][str(cpv)] = stamp(rows)

    def review(self, indexes):
        """Detect drift first so the rolling issue survives independent failures."""
        drift = []
        for label in sorted(self.containers):
            if label not in indexes:
                drift.append(f"{label}: new TLPDB snapshot")
            elif any(
                release(cpv) not in indexes[label]["packages"]
                for cpv in self.containers[label]
            ):
                drift.append(f"{label}: collection versions changed")
        return drift

    def partition(self, indexes, prepared):
        """Check each unchanged release, defer only its unreviewed successors."""
        refs, commands = prepared
        live = {family(cpv) for offers in self.containers.values() for cpv in offers}
        expected = {
            pv: entry["containers_sha256"]
            for index in indexes.values()
            for pv, entry in index["packages"].items()
        }
        for label, revisions in self.containers.items():
            for cpv, digest in revisions.items():
                if release(cpv) in expected and digest != expected[release(cpv)]:
                    raise ValueError(f"{label}: container Manifests changed for {cpv}")
        active, reviewed, deferred = set(), set(), set()
        selected, limits = {}, {}
        for label, pin in indexes.items():
            previous = pin["packages"]
            current = self.containers.get(label, {})
            for pv, old in previous.items():
                if family(pv) not in live:
                    raise ValueError(f"{label}: lost collection coverage for {pv}")
                if not any(release(cpv) == pv for cpv in current):
                    deferred.update(old.get("reviewed", ()))
            for cpv in current:
                if release(cpv) not in previous:
                    continue
                old = previous[release(cpv)]
                if len(commands[cpv]) < old["bin_targets"]:
                    raise ValueError(f"{cpv}: bin_targets coverage fell")
                reviewed.update(old.get("reviewed", ()))
                active.add(cpv)
            present = {release(cpv) for cpv in current} & previous.keys()
            if present:
                selected[label] = {
                    key: owners & active
                    for key, owners in refs[label].items()
                    if owners & active
                }
                limits[label] = (
                    pin
                    if present == previous.keys()
                    else dict(
                        pin,
                        collections=len(present),
                        references=sum(previous[cpv]["references"] for cpv in present),
                        bin_targets=sum(
                            previous[cpv]["bin_targets"] for cpv in present
                        ),
                    )
                )
        selected_commands = {cpv: commands[cpv] for cpv in active}
        return (selected, selected_commands), limits, reviewed, deferred
