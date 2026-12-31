#!/usr/bin/env python3
"""Explain retention decisions as TSV. Review rows always require human judgement.

Run pmaint regen $PWD first. All conditional branches count, including alternatives.
This checks overlay versions and slots. Check USE satisfiability, external
consumers, runtime pins and ::gentoo alternatives separately. Recheck after
any decision to retain a reviewed consumer and before removing a dependency.
"""

from __future__ import annotations

import argparse
import csv
import re
import sys
from collections import Counter, defaultdict
from functools import cmp_to_key
from pathlib import Path

from inventory import inventory
from portage.dep import Atom, match_from_list, use_reduce
from portage.versions import vercmp

# Manual holds agreed on 2026-12-30. Apply to a release across revbumps.
MANUAL = {
    (
        "sci-ml/transformers",
        "5.24.1",
    ): "Revisit when Unsloth Studio lifts its <5.25 cap or Gentoo fixes the 5.23.0 conflict",
    ("dev-util/zluda", "7_pre26"): "Retain this ZLUDA snapshot by maintainer request",
    (
        "dev-python/amd-quark-bin",
        "0.12_p1",
    ): "Revisit when vLLM drops its optional ROCm pin to amd-quark 0.12.post1",
    (
        "media-gfx/darktable",
        "5.6.0",
    ): "Revisit when Gentoo drops 5.6.0 or offers USE=ai on it",
}
TOOLKIT = "dev-util/nvidia-cuda-toolkit"
COMFY = "media-gfx/comfyui"


def release(cpv):
    return re.sub(r"-r\d+$", "", cpv.version)


def baseline(versions):
    """Select the highest revision per release from a PMS-sorted package."""
    result = {}
    latest = {}
    for cpv in versions:
        pv = release(cpv)
        # Tagged git-r3 releases can also carry PROPERTIES=live.
        if re.fullmatch("9{4,}", pv):
            result[cpv] = ("Live", "Live ebuild")
        else:
            latest[pv] = cpv
    if latest and versions[0].cp == "dev-util/claude-code":
        newest = next(reversed(latest.values()))
        result[newest] = ("Recent", "Latest Claude Code installer only")
        return result
    majors = {}
    for pv, cpv in latest.items():
        if cpv.cp != "sci-misc/llama-swap":
            majors[re.split(r"[._-]", pv)[0]] = cpv
    for cpv in majors.values():
        result[cpv] = ("Major", "Last release of an earlier major series")
    for cpv in list(latest.values())[-3:]:
        result[cpv] = ("Recent", "One of three most recent releases")
    return result


def exceptions(packages, gentoo):
    toolkits = {release(c) for c in packages.get(TOOLKIT, [])}
    if gentoo:
        if not (gentoo / TOOLKIT).is_dir():
            raise SystemExit(f"Cannot read toolkit versions from {gentoo / TOOLKIT}")
        for path in (gentoo / TOOLKIT).glob("*.ebuild"):
            toolkits.add(
                re.sub(r"-r\d+$", "", path.stem.removeprefix("nvidia-cuda-toolkit-"))
            )
    for cp, versions in packages.items():
        latest = {release(v): v for v in versions}
        if cp == "sci-misc/llama-cpp":
            # Build snapshots and tagged releases have independent rollback windows.
            for snapshots in (True, False):
                series = [
                    v
                    for pv, v in latest.items()
                    if not re.fullmatch("9{4,}", pv) and ("_p" in pv) == snapshots
                ]
                for cpv in series[-3:]:
                    yield (
                        cpv,
                        "Lifecycle",
                        "Separate windows for llama.cpp tags and snapshots",
                    )
        for cpv in versions:
            pv = release(cpv)
            if cp in ("sys-kernel/pf-sources", "sys-kernel/pf-sources-extended"):
                yield cpv, "Lifecycle", "Kernel slot and patch lifecycle"
            elif cp.startswith("dev-python/comfyui-workflow-templates"):
                yield cpv, "Lifecycle", "Preserve the ComfyUI template chain"
            elif cp == "sci-ml/torchaudio":
                yield cpv, "Lifecycle", "Revision identifies the PyTorch ABI"
            elif cpv == latest[pv]:
                if (cp, pv) in MANUAL:
                    yield cpv, "Manual", MANUAL[cp, pv]
                elif cp == "sys-fs/google-drive-ocamlfuse" and pv == "0.8.2":
                    yield cpv, "Lifecycle", "Last FUSE 2 release"
                elif cp == "dev-python/cuda-bindings":
                    if pv in toolkits:
                        yield cpv, "Lifecycle", f"Matches packaged CUDA toolkit {pv}"
                    elif not gentoo:
                        yield (
                            cpv,
                            "Lifecycle",
                            "Supply --gentoo to check CUDA toolkit pairing",
                        )


def features(cpv, meta):
    caps = {"slot " + cpv.slot}
    caps.update("USE " + flag.lstrip("+-") for flag in meta.get("IUSE", "").split())
    for key in meta.get("KEYWORDS", "").split():
        if not key.startswith("-"):
            caps.update(("keyword " + key, "keyword ~" + key.lstrip("~")))
    return caps


def masked_versions(packages, lines):
    masked = set()
    for line in lines:
        text = line.partition("#")[0].strip()
        if text and not text.startswith("-"):
            atom = Atom(text, allow_repo=True)
            masked.update(match_from_list(atom, packages.get(atom.cp, [])))
    return masked


def constraints(atoms, versions, excluded):
    """Preserve each nonempty version range, including intersecting bounds.

    Store one explanation per distinct set of matches. A consumer may mention
    different caps for separate branches, so this intentionally over-retains.
    """
    ranges = {}
    for atom in sorted(atoms, key=str):
        hits = frozenset(match_from_list(atom, versions)) - excluded
        if not hits:
            continue
        for previous, reason in list(ranges.items()):
            common = previous & hits
            if common and common != hits:
                ranges.setdefault(common, f"{reason} & {atom}")
        ranges[hits] = str(atom)
    return ranges


def dependencies(meta, packages, excluded, outside):
    consumers = defaultdict(set)
    edges = defaultdict(set)
    needs = []
    for cpv, data in meta.items():
        groups = defaultdict(set)
        for field in ("DEPEND", "BDEPEND", "RDEPEND", "PDEPEND", "IDEPEND"):
            for atom in use_reduce(
                data.get(field, ""),
                flat=True,
                matchall=True,
                token_class=Atom,
                eapi=data.get("EAPI", "0"),
            ):
                if (
                    isinstance(atom, Atom)
                    and not atom.blocker
                    and atom.repo in (None, "stuff")
                    and atom.cp in packages
                ):
                    groups[atom.cp].add(atom.without_use)
        for cp, atoms in groups.items():
            for hits, reason in constraints(atoms, packages[cp], excluded).items():
                for match in hits:
                    consumers[match].add(cpv)
                if cp.startswith("dev-python/comfy"):
                    edges[cpv].update(hits)
                if hits <= outside:
                    needs.append((cpv, reason, hits))
    roots = defaultdict(list)
    for root in packages.get(COMFY, []):
        queue = list(edges[root])
        seen = set()
        while queue:
            node = queue.pop()
            if node not in seen:
                seen.add(node)
                roots[node].append(root.version)
                queue.extend(edges[node])
    return consumers, roots, needs


def audit(meta, mask_lines=(), gentoo=None):
    packages = defaultdict(list)
    for cpv in meta:
        packages[cpv.cp].append(cpv)
    keep = {}
    for versions in packages.values():
        versions.sort(key=cmp_to_key(lambda a, b: vercmp(a.version, b.version)))
        keep.update(baseline(versions))
    outside = meta.keys() - keep.keys()
    live = {cpv for cpv, (kind, _) in keep.items() if kind == "Live"}
    masked = masked_versions(packages, mask_lines)
    for cpv, kind, reason in exceptions(packages, gentoo):
        if kind == "Manual" or cpv not in keep:
            keep[cpv] = (kind, reason)
    excluded = masked | live
    for versions in packages.values():
        # A masked or live version cannot replace the last usable capability.
        seen = set()
        available = [v for v in versions if v not in excluded]
        for cpv in available:
            if cpv in keep:
                seen.update(features(cpv, meta[cpv]))
        for cpv in reversed(available):
            lost = features(cpv, meta[cpv]) - seen
            if lost:
                keep[cpv] = ("Capability", ", ".join(sorted(lost)))
                seen.update(lost)

    consumers, roots, needs = dependencies(meta, packages, excluded, outside)
    # Start with the narrowest bounds. A newly held version may itself
    # require an older dependency that would otherwise be up for review.
    rank = {v: i for versions in packages.values() for i, v in enumerate(versions)}
    needs.sort(key=lambda t: (len(t[2]), t[0], t[1]))
    while True:
        before = len(keep)
        for cpv, reason, hits in needs:
            if cpv in keep and hits.isdisjoint(keep):
                match = max(hits, key=rank.__getitem__)
                keep[match] = ("Dependency", f"{cpv} references {reason}")
        if len(keep) == before:
            break

    for cp in sorted(packages):
        alternatives = ", ".join(
            c.version for c in packages[cp] if c in keep and c not in excluded
        )
        for cpv in packages[cp]:
            kind, reason = keep.get(
                cpv,
                (
                    "Review",
                    f"Check runtime pins and rollback needs against retained releases ({alternatives or 'none unmasked'})",
                ),
            )
            yield {
                "package": cp,
                "version": cpv.version,
                "outside_rolling_limit": "yes" if cpv in outside else "no",
                "reason": kind,
                "evidence": reason,
                "comfyui_releases": ", ".join(roots[cpv]),
                "matching_consumers": len(consumers[cpv]),
                "masked_in_overlay": "yes" if cpv in masked else "no",
            }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument(
        "--gentoo", type=Path, help="Local Gentoo tree for CUDA toolkit pairing"
    )
    args = parser.parse_args()
    meta = {cpv: m for cpv, _, m in inventory(args.root)}
    if not meta:
        parser.error("No ebuilds found")
    masks = (args.root / "profiles/package.mask").read_text().splitlines()
    rows = list(audit(meta, masks, args.gentoo))
    writer = csv.DictWriter(
        sys.stdout, fieldnames=rows[0], delimiter="\t", lineterminator="\n"
    )
    writer.writeheader()
    writer.writerows(rows)
    counts = Counter(r["reason"] for r in rows if r["outside_rolling_limit"] == "yes")
    print(
        f"{len(rows)} ebuilds, {sum(counts.values())} outside policy window, {counts['Review']} for manual review",
        file=sys.stderr,
    )


if __name__ == "__main__":
    main()
