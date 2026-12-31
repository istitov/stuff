#!/usr/bin/env python3
"""Check the preferred amd64 vLLM stack against shared transitive constraints.

Walk a bounded list of providers in consumer-first order. Report a conflict
when the newest eligible choice would need backtracking, even if an older
provider might work. This catches combinations that pass use_matrix.py but
fail in a clean Portage installation. Select CPU Triton on x86 CPU builds
and source Triton for GPU builds.
"""

import argparse
import csv
import sys
from collections import defaultdict
from functools import cmp_to_key
from pathlib import Path

from inventory import inventory
from portage.dep import Atom, check_required_use, use_reduce
from portage.versions import vercmp
from use_matrix import (
    FIELDS,
    GPU,
    PYTHON,
    alternatives,
    repository,
    supports,
)

VLLM = "dev-python/vllm"
COMPANIONS = ("media-gfx/comfyui", "sci-ml/unsloth")
CORE = (
    "dev-python/xgrammar",
    "dev-python/unsloth-zoo",
    "sci-ml/transformers",
    "sci-ml/tokenizers",
    "sci-ml/huggingface_hub",
    "sci-ml/torchvision",
    "sci-ml/torchaudio",
    "sci-ml/torchcodec",
    "sci-ml/pytorch",
    "sci-ml/caffe2",
    "virtual/triton",
    "dev-python/triton",
    "dev-python/triton-cpu-bin",
    "dev-python/numba",
    "dev-python/llvmlite",
    "dev-python/numpy",
)
MULTI = "python_targets_"


def configuration(cp, meta, backend, python):
    tokens = meta.get("IUSE", "").split()
    flags = {s.lstrip("+-") for s in tokens}
    enabled = {
        s[1:]
        for s in tokens
        if s.startswith("+") and not s[1:].startswith((PYTHON, MULTI, GPU))
    }
    enabled.difference_update(("cpu", "cuda", "rocm"))
    enabled.update({backend} & flags)
    for prefix in (PYTHON, MULTI):
        if any(f.startswith(prefix) for f in flags):
            enabled.add(prefix + python)
    if backend == "rocm" and any(f.startswith(GPU) for f in flags):
        enabled.add(GPU + "gfx1100")
    if cp in ("sci-ml/pytorch", "sci-ml/caffe2"):
        enabled.update(("distributed", "gloo"))
    if enabled <= flags and check_required_use(
        meta.get("REQUIRED_USE", ""), enabled, flags.__contains__, eapi=meta["EAPI"]
    ):
        return enabled


def satisfies(candidate, meta, use, atoms):
    if use is None or not supports(atoms, candidate, meta):
        return False
    flags = {s.lstrip("+-") for s in meta.get("IUSE", "").split()}
    return all(
        (a.use.enabled & flags <= use and a.use.disabled.isdisjoint(use))
        for a in atoms
        if a.use
    )


def requirements(meta, use):
    tree = use_reduce(
        " ".join(meta.get(field, "") for field in FIELDS),
        uselist=use | {"amd64"},
        token_class=Atom,
        eapi=meta["EAPI"],
        opconvert=True,
    )
    # For GPU builds the first virtual/triton branch selects the source build.
    # Other current any-of groups concern packages outside the matrix.
    return {atom for atom in next(alternatives(tree)) if atom.cp in CORE}


def newest(choices):
    return sorted(
        choices,
        key=cmp_to_key(lambda a, b: vercmp(a[0].version, b[0].version)),
        reverse=True,
    )


def check(roots, providers, backend, python):
    constraints = defaultdict(set)
    selected = {}
    for cp in (*roots, *CORE):
        if cp not in roots and not constraints[cp]:
            continue
        choices = [roots[cp]] if cp in roots else newest(providers(cp))
        for candidate, meta in choices:
            use = configuration(cp, meta, backend, python)
            if satisfies(candidate, meta, use, constraints[cp]):
                break
        else:
            return (
                selected,
                f"{cp}: no matching provider for {' & '.join(sorted(map(str, constraints[cp]))) or 'requested USE'}",
            )
        selected[cp] = (candidate, meta, use)
        deps = requirements(meta, use)
        if cp == VLLM:
            if backend not in use:
                return selected, f"Missing {backend} backend"
            if not any(
                a.cp == "sci-ml/torchaudio"
                and a.use
                and PYTHON + python in a.use.enabled
                for a in deps
            ):
                return selected, "TorchAudio is not bound to the selected Python target"
            if not any(
                a.cp == "sci-ml/pytorch" and a.operator in ("~", "=") for a in deps
            ):
                return selected, "Missing PyTorch version pin"
            if not any(
                a.cp == "virtual/triton"
                and a.use
                and "cpu" in (a.use.enabled if backend == "cpu" else a.use.disabled)
                for a in deps
            ):
                return selected, f"Missing Triton backend constraint for {backend}"
        for atom in sorted(deps, key=str):
            constraints[atom.cp].add(atom)
            if atom.cp in selected and not satisfies(*selected[atom.cp], [atom]):
                return (
                    selected,
                    f"{candidate} requires {atom}, selected {selected[atom.cp][0]}",
                )
    missing = {cp for cp, atoms in constraints.items() if atoms} - selected.keys()
    if missing:
        return selected, "Check provider ordering: " + ", ".join(sorted(missing))
    return selected, ""


def matrix(root, gentoo):
    overlay = defaultdict(list)
    for cpv, _, meta in inventory(root):
        overlay[cpv.cp].append((cpv, meta))
    providers = repository(root, gentoo, overlay)
    companions = {}
    for cp in (VLLM, *COMPANIONS):
        choices = newest([pair for pair in providers(cp) if pair[0].repo == "stuff"])
        if not choices:
            raise SystemExit(f"No visible overlay providers for {cp}")
        if cp == VLLM:
            versions = choices
        else:
            companions[cp] = choices[0]
    for cpv, meta in versions:
        targets = sorted(
            f.lstrip("+-").removeprefix(PYTHON)
            for f in meta["IUSE"].split()
            if f.lstrip("+-").startswith(PYTHON)
        )
        if not targets:
            raise SystemExit(f"No single Python targets on {cpv}")
        for extra in ({}, companions):
            for backend in ("cpu", "cuda", "rocm"):
                for python in targets:
                    roots = {VLLM: (cpv, meta), **extra}
                    selected, problem = check(roots, providers, backend, python)
                    needed = set(CORE)
                    other = (
                        "dev-python/triton"
                        if backend == "cpu"
                        else "dev-python/triton-cpu-bin"
                    )
                    needed.remove(other)
                    if other in selected:
                        problem = problem or f"Unexpected Triton provider: {other}"
                    if not extra:
                        needed.discard("dev-python/unsloth-zoo")
                    if backend == "rocm":
                        needed.discard("sci-ml/torchcodec")
                    if not problem and not needed <= selected.keys():
                        problem = "Missing dependencies: " + ", ".join(
                            sorted(needed - selected.keys())
                        )
                    yield {
                        "vllm": cpv.version,
                        "backend": backend,
                        "python": python,
                        "scenario": "combined" if extra else "standalone",
                        **{
                            cp: selected[cp][0].version if cp in selected else ""
                            for cp in (*COMPANIONS, *CORE)
                        },
                        "review": problem,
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
    count = sum(bool(row["review"]) for row in rows)
    print(f"{len(rows)} ML stack configurations, {count} to review", file=sys.stderr)
    return int(bool(count))


if __name__ == "__main__":
    sys.exit(main())
