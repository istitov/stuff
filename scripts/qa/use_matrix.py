#!/usr/bin/env python3
"""Check direct amd64 dependencies for CPU, CUDA, ROCm and Vulkan builds.

Run pmaint regen $PWD first. The matrix starts from ebuild IUSE defaults, tests
one backend and Python target at a time, and uses gfx1100 for ROCm. Checks
REQUIRED_USE on the parent and version, slot, keyword, repository mask and
declared USE flag support on providers. A match does not imply full resolution.
This omits profile and user settings, blockers, recursive dependencies, provider
REQUIRED_USE and actual builds.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import sys
from collections import Counter, defaultdict
from functools import cache
from pathlib import Path

from inventory import inventory
from portage.dep import Atom, check_required_use, match_from_list, use_reduce
from portage.versions import _pkg_str

PACKAGES = {"dev-python/vllm", "sci-misc/llama-cpp", "sci-misc/stable-diffusion-cpp"}
FIELDS = ("DEPEND", "RDEPEND", "BDEPEND", "IDEPEND", "PDEPEND")
BACKENDS = ("cpu", "cuda", "rocm", "vulkan")
PYTHON = "python_single_target_"
GPU = "amdgpu_targets_"


def configurations(meta):
    tokens = meta.get("IUSE", "").split()
    flags = {s.lstrip("+-") for s in tokens}
    defaults = {
        s[1:]
        for s in tokens
        if s.startswith("+") and not s[1:].startswith((GPU, PYTHON))
    }
    defaults.difference_update(BACKENDS)
    targets = sorted(f for f in flags if f.startswith(PYTHON))
    for backend in BACKENDS:
        if backend != "cpu" and backend not in flags:
            continue
        enabled = defaults | ({backend} & flags)
        if backend == "rocm":
            enabled.add(GPU + "gfx1100")
        for python in targets or [""]:
            use = enabled | ({python} if python else set())
            valid = use <= flags and check_required_use(
                meta.get("REQUIRED_USE", ""), use, flags.__contains__, eapi=meta["EAPI"]
            )
            yield backend, python.removeprefix(PYTHON), use, bool(valid)


def alternatives(tree):
    """Expand Portage's reduced opconvert lists into conjunctions of atoms."""
    if isinstance(tree, Atom):
        yield [] if tree.blocker else [tree]
    elif tree and tree[0] == "||":
        for branch in tree[1:]:
            yield from alternatives(branch)
    else:
        fixed = [node for node in tree if isinstance(node, Atom) and not node.blocker]
        groups = [node for node in tree if isinstance(node, list)]
        if not groups:
            yield fixed
        else:
            for choice in alternatives(groups[0]):
                for rest in alternatives(groups[1:]):
                    yield fixed + choice + rest


def supports(atoms, candidate, meta):
    """Check all requested flags on the same candidate, honoring (+) and (-)."""
    declared = {s.lstrip("+-") for s in meta.get("IUSE", "").split()}
    enabled, disabled = set(), set()
    for atom in atoms:
        if not match_from_list(atom.without_use, [candidate]):
            return False
        if atom.use:
            if (
                atom.use.enabled - declared - atom.use.missing_enabled
                or atom.use.disabled - declared - atom.use.missing_disabled
            ):
                return False
            enabled.update(atom.use.enabled & declared)
            disabled.update(atom.use.disabled & declared)
    return enabled.isdisjoint(disabled)


def check_direct(meta, use, providers):
    tree = []
    for field in FIELDS:
        tree.extend(
            use_reduce(
                meta.get(field, ""),
                uselist=use,
                token_class=Atom,
                eapi=meta["EAPI"],
                opconvert=True,
            )
        )
    best = None
    for branch in alternatives(tree):
        groups = defaultdict(set)
        for atom in branch:
            groups[atom.cp, atom.slot].add(atom)
        missing = []
        for (cp, _), atoms in sorted(groups.items(), key=lambda item: str(item[0])):
            if not any(supports(atoms, c, m) for c, m in providers(cp)):
                missing.append(" & ".join(sorted(map(str, atoms))))
        if not missing:
            return len(groups), []
        if best is None or len(missing) < len(best[1]):
            best = len(groups), missing
    if best is None:
        raise ValueError("Empty dependency alternative")
    return best


def gentoo_versions(gentoo, cp):
    category, _ = cp.split("/")
    for ebuild in sorted((gentoo / cp).glob("*.ebuild")):
        name = f"{category}/{ebuild.stem}"
        path = gentoo / "metadata/md5-cache" / name
        meta = dict(
            line.split("=", 1) for line in path.read_text().splitlines() if "=" in line
        )
        if meta.get("_md5_") != hashlib.md5(ebuild.read_bytes()).hexdigest():
            raise SystemExit(f"Stale Gentoo metadata for {name}")
        yield (
            _pkg_str(
                name, slot=meta["SLOT"], repo="gentoo", eapi=meta.get("EAPI", "0")
            ),
            meta,
        )


def repository(root, gentoo, overlay):
    masks = defaultdict(list)
    for repo in (root, gentoo):
        for line in (repo / "profiles/package.mask").read_text().splitlines():
            text = line.partition("#")[0].strip()
            if text and not text.startswith("-"):
                mask = Atom(text, allow_repo=True)
                masks[mask.cp].append(mask)

    @cache
    def providers(cp):
        result = []
        for candidate, meta in [*overlay[cp], *gentoo_versions(gentoo, cp)]:
            if not {"amd64", "~amd64"}.intersection(meta.get("KEYWORDS", "").split()):
                continue
            if any(match_from_list(atom, [candidate]) for atom in masks[cp]):
                continue
            result.append((candidate, meta))
        return result

    return providers


def matrix(root, gentoo):
    overlay = defaultdict(list)
    for cpv, _, meta in inventory(root):
        overlay[cpv.cp].append((cpv, meta))
    providers = repository(root, gentoo, overlay)
    for cp in sorted(PACKAGES):
        if not overlay[cp]:
            raise SystemExit(f"No ebuilds for {cp}")
        for cpv, meta in overlay[cp]:
            for backend, python, use, valid in configurations(meta):
                count, missing = (
                    check_direct(meta, use, providers) if valid else (0, [])
                )
                yield {
                    "package": cp,
                    "version": cpv.version,
                    "backend": backend,
                    "python": python,
                    "enabled_flags": " ".join(sorted(use)),
                    "required_use": "pass" if valid else "fail",
                    "direct_groups": count,
                    "direct_check": (
                        "skipped" if not valid else "review" if missing else "pass"
                    ),
                    "unmatched_on_best_branch": " | ".join(missing),
                }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--gentoo", type=Path, default=Path("/var/db/repos/gentoo"))
    args = parser.parse_args()
    rows = list(matrix(args.root, args.gentoo))
    writer = csv.DictWriter(
        sys.stdout, fieldnames=rows[0], delimiter="\t", lineterminator="\n"
    )
    writer.writeheader()
    writer.writerows(rows)
    counts = Counter(r["direct_check"] for r in rows)
    print(
        f"{len(rows)} configurations, {counts['pass']} direct matches, {counts['review']} to review, {counts['skipped']} failed REQUIRED_USE",
        file=sys.stderr,
    )
    return int(counts["pass"] != len(rows))


if __name__ == "__main__":
    sys.exit(main())
