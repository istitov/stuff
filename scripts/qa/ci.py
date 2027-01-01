"""Run metadata checks and a bounded set of source checks on a trusted tree."""

import argparse
import csv
import subprocess
import sys
import tempfile
from pathlib import Path

from inventory import inventory, manifest, sources, verify
from portage.dep import Atom

SAMPLE = (
    "dev-python/blis",
    "dev-python/caio",
    "dev-python/confection",
    "dev-python/curated-tokenizers",
    "dev-python/cymem",
    "dev-python/murmurhash",
    "dev-python/preshed",
    "dev-python/spacy",
    "dev-python/srsly",
    "dev-python/sse-starlette",
    "dev-python/thinc",
    "dev-python/weasel",
)
MIB = 1024**2
MAX_BYTES = 16 * MIB
# Allow growth in the retained spaCy release series without dropping older checks.
MAX_SAMPLE_BYTES = 96 * MIB
# Reviewed upstream bounds in this sample. A change to either side needs review.
BOUNDS = {
    "dev-python/caio-1.0.0": "build maturin<2,>=1.12",
    "dev-python/caio-1.0.1": "build maturin<2,>=1.12",
    "dev-python/curated-tokenizers-0.0.10": "build cython<3.2,>=3.0",
}


def allowed_source(cpv, uri):
    if cpv.cp == "dev-python/spacy":
        version = cpv.version.split("-r")[0]
        return uri == (
            "https://github.com/explosion/spacy/archive/refs/tags/"
            f"release-v{version}.tar.gz"
        )
    return uri.startswith("https://files.pythonhosted.org/packages/")


def sample_plan():
    """Check all expanded URIs and budget each distinct distfile before any fetch."""
    plan = {}
    for cpv, path, meta in inventory(Path(".")):
        if cpv.cp not in SAMPLE:
            continue
        records = dict(manifest(path.parent / "Manifest"))
        for name, uri in sources(meta):
            if not name.endswith(".tar.gz"):
                continue
            if not allowed_source(cpv, uri):
                raise ValueError(f"{cpv}: review new source for {name}")
            if name not in records:
                raise ValueError(f"{cpv}: missing Manifest entry for {name}")
            size, digests = records[name]
            if not digests or not 0 < size <= MAX_BYTES:
                raise ValueError(
                    f"{cpv}: expected a hashed archive up to {MAX_BYTES / MIB:g} MiB"
                )
            entry = plan.setdefault(name, (cpv, uri, size, digests))
            if entry[2:] != (size, digests):
                raise ValueError(f"{cpv}: conflicting Manifest entries for {name}")
    total = sum(size for _, _, size, _ in plan.values())
    usage = f"{len(plan)} archives, {total / MIB:.1f} of {MAX_SAMPLE_BYTES / MIB:g} MiB"
    if total > MAX_SAMPLE_BYTES:
        raise ValueError(f"sample exceeds download budget ({usage})")
    print(f"Source sample: {usage}", file=sys.stderr)
    return plan


def fetch_sample(directory):
    """Fetch the approved sample. Verify every archive before reading it."""
    for name, (cpv, uri, size, digests) in sample_plan().items():
        target = directory / name
        if target.is_file() and verify(target, (size, digests)) == "verified":
            continue
        result = subprocess.run(
            [
                "curl",
                "-q",
                "-fsSL",
                "--proto",
                "=https",
                "--retry",
                "2",
                "--max-time",
                "60",
                "--max-filesize",
                str(size),
                "-o",
                str(target),
                uri,
            ],
            stderr=subprocess.PIPE,
            check=False,
        )
        if result.returncode:
            raise ValueError(f"{cpv}: curl failed for {name} ({result.returncode})")
        if verify(target, (size, digests)) != "verified":
            raise ValueError(f"{cpv}: Manifest verification failed for {name}")


def failures(kind, rows):
    if not rows:
        yield f"{kind}: empty report"
    for row in rows:
        if kind == "dependencies":
            cpv = row["cpv"]
            if row["status"] != "parsed":
                yield f"{cpv}: {row['status']}"
            for field in (
                "runtime_review",
                "build_review",
                "target_conflict",
                "bound_review",
            ):
                item = row[field]
                if item and (field != "bound_review" or item != BOUNDS.get(cpv)):
                    yield f"{cpv}: {field} {item}"
        elif kind == "patches" and row["status"] not in ("clean", "offset"):
            yield f"{row['patch']} {row['version']}: {row['status']}"
        elif kind == "retention" and row["reason"] == "Review":
            yield f"Review retention of {row['package']}-{row['version']}"
        elif kind == "ml_stack" and row["review"]:
            yield f"vllm-{row['vllm']} {row['backend']} {row['python']} {row['scenario']}: {row['review']}"
        elif kind == "use_matrix" and row["direct_check"] != "pass":
            yield f"{row['package']}-{row['version']} {row['backend']} {row['python']}: {row['direct_check']}"


# This mask keeps Gentoo's Qt6-only revision from replacing the local
# Qt5 provider. Check the external target whenever Gentoo is available.
GENTOO_MASKS = {"=x11-libs/qscintilla-2.14.1-r2"}


def exact_mask_errors(root, gentoo=None):
    """Catch obsolete exact masks, including a revision left behind by a bump."""
    for line in (root / "profiles/package.mask").read_text().splitlines():
        text = line.partition("#")[0].strip()
        if not text:
            continue
        atom = Atom(text)
        if atom.operator != "=":
            continue
        local = root / atom.cp
        if not any(local.glob("*.ebuild")):
            yield f"{text} has no local package"
            continue
        external = text in GENTOO_MASKS
        if external and gentoo is None:
            continue
        directory = (gentoo if external else root) / atom.cp
        category = atom.cp.split("/")[0]
        if not any(atom.without_slot.match(f"{category}/{file.stem}")
                   for file in directory.glob("*.ebuild")):
            repo = "gentoo" if external else "stuff"
            yield f"{text} no longer matches an ebuild in ::{repo}. Review profiles/package.mask"


def run(output, gentoo, distdir):
    output.mkdir(parents=True, exist_ok=True)
    failed = False
    for error in exact_mask_errors(Path("."), gentoo):
        print(error, file=sys.stderr)
        failed = True
    for kind in ("retention", "use_matrix", "ml_stack", "dependencies", "patches"):
        report = output / f"{kind}.tsv"
        args = (
            ["--distdir", distdir, *SAMPLE]
            if kind in ("dependencies", "patches")
            else ["--gentoo", gentoo]
        )
        with report.open("w") as stream:
            result = subprocess.run(
                [sys.executable, Path(__file__).with_name(f"{kind}.py"), *args],
                stdout=stream,
                check=False,
            )
        if result.returncode:
            failed = True
        with report.open() as stream:
            for error in failures(kind, list(csv.DictReader(stream, delimiter="\t"))):
                print(error, file=sys.stderr)
                failed = True
    return int(failed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gentoo", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--distdir", type=Path)
    source.add_argument("--fetch", action="store_true")
    args = parser.parse_args()
    if args.distdir:
        return run(args.output, args.gentoo, args.distdir)
    with tempfile.TemporaryDirectory() as tmp:
        fetch_sample(Path(tmp))
        return run(args.output, args.gentoo, Path(tmp))


if __name__ == "__main__":
    sys.exit(main())
