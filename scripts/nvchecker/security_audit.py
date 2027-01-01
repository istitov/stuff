#!/usr/bin/env python3
"""Match released overlay ebuilds against public OSV and Gentoo advisories."""

import argparse
import json
import operator
import re
import subprocess
import tomllib
import xml.etree.ElementTree as ET
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from generate import HOMEPAGE_RE, PYPI_PROJECT_URL_RE, expand_vars, first_group
from packaging.utils import canonicalize_name
from portage.dep import Atom
from portage.versions import vercmp
from release_audit import HERE, ROOT, get, version
from security_backports import (
    backport,
    backport_errors,
    disabled_feature,
    validate_fixes,
)
from security_pins import revisionless, verified_source
from tree_baseline import _released_ebuilds

OSV = "https://api.osv.dev/v1"
NO_SNAPSHOT_COMMIT = "snapshot without a verified source commit"
OPS = {
    "lt": operator.lt,
    "le": operator.le,
    "eq": operator.eq,
    "ge": operator.ge,
    "gt": operator.gt,
}


# Verified against published PyPI releases on 2026-12-31. Keep security
# identities separate from release watches (e.g. PyTorch pins Triton).
PYPI_ALIASES = {
    "dev-python/flydsl": "flydsl",
    "dev-python/llvmlite": "llvmlite",
    "dev-python/mkl-fft": "mkl-fft",
    "dev-python/numba": "numba",
    "dev-python/numba-cuda": "numba-cuda",
    "dev-python/numpy-python2": "numpy",
    "dev-python/pycairo-python2": "pycairo",
    "dev-python/pymupdf": "pymupdf",
    "dev-python/pymupdf-fonts": "pymupdf-fonts",
    "dev-python/pymupdf-layout-bin": "pymupdf-layout",
    "dev-python/setuptools-python2": "setuptools",
    "dev-python/setuptools_scm-python2": "setuptools-scm",
    "dev-python/sphinx-design": "sphinx-design",
    "dev-python/triton": "triton",
    "dev-python/triton-bin": "triton",
    "sci-libs/spglib": "spglib",
    "sci-ml/accelerate": "accelerate",
    "sci-ml/amd-gaia": "amd-gaia",
    "sci-ml/bitsandbytes": "bitsandbytes",
    "sci-ml/hf_xet": "hf-xet",
    "sci-ml/onnx": "onnx",
    "sci-ml/pytorch": "torch",
    "sci-ml/sentencepiece": "sentencepiece",
    "sci-ml/tokenizers": "tokenizers",
    "sci-ml/torchao": "torchao",
    "sci-ml/torchaudio": "torchaudio",
    "sci-ml/torchvision": "torchvision",
}

# Read only literal pins for public upstream archives. A hash in a comment,
# checksum, unused variable or distfile name is not a source identity.
PIN = re.compile(
    r"""^[ \t]*([A-Za-z_][A-Za-z0-9_]*)=(["']?)([0-9a-f]{40})\2[ \t]*(?:#.*)?$""",
    re.MULTILINE,
)
ARCHIVE = re.compile(
    r"https://(?:github\.com|codeberg\.org|gitlab\.com|gitlab\.freedesktop\.org)/"
    r"[\w./${}-]+?/archive/([0-9a-f]{40}|\$\{[A-Za-z_][A-Za-z0-9_]*\})(?=/|\.tar\.|\.zip)"
)


def git_pins(text, unresolved=None):
    """Return full source commits including conditional and component archives."""
    pins = defaultdict(set)
    for name, _, commit in PIN.findall(text):
        pins[name].add(commit)
    found = set()
    if "EGIT_COMMIT" in pins and re.search(
        r"""^[ \t]*EGIT_REPO_URI=["']?https://(?:github\.com|codeberg\.org|gitlab\.com)/""",
        text,
        re.MULTILINE,
    ):
        found.update(pins["EGIT_COMMIT"])
    for block in re.findall(r'^[ \t]*SRC_URI\+?="([^"]*)"', text, re.MULTILINE):
        for line in block.splitlines():
            if line.lstrip().startswith("#"):
                continue
            for ref in ARCHIVE.findall(line):
                if not ref.startswith("$"):
                    found.add(ref)
                    continue
                name = ref[2:-1]
                if name in pins:
                    found.update(pins[name])
                elif unresolved is not None and name.upper().endswith(
                    ("COMMIT", "COMMITID", "COMMIT_ID", "SHA", "SHA1")
                ):
                    unresolved.add(name)
    return found


class RegistryObject(dict):
    """Preserve repeated members for queries only. Ambiguous pins cannot earn credit."""

    def __init__(self, pairs):
        super().__init__(pairs)
        self.pairs = pairs


def read_registry(name, errors):
    def checked(pairs):
        seen = set()
        for key, _ in pairs:
            if key in seen:
                errors.append(f"{name}: duplicate key {key!r}")
            seen.add(key)
        return RegistryObject(pairs)

    return json.loads((HERE / name).read_text(), object_pairs_hook=checked)


def members(record):
    if not isinstance(record, dict):
        return ()
    return record.pairs if isinstance(record, RegistryObject) else record.items()


def source_queries(records, errors):
    """Keep valid commits queryable even if the record cannot earn credit."""
    queries = {}
    invalid = set()
    fields = {"distfile", "size", "blake2b", "sha512", "commits", "evidence"}
    if not isinstance(records, dict) or not records:
        errors.append("security_sources.json: expected a nonempty mapping")
        return queries, invalid
    for key, record in members(records):
        labels = [
            pair
            for field, group in members(record)
            if field == "commits"
            for pair in members(group)
        ]
        commits = {
            value
            for _, value in labels
            if isinstance(value, str) and re.fullmatch("[0-9a-f]{40}", value)
        }
        pv_key = revisionless(key)
        queries.setdefault(pv_key, set()).update(commits)
        if (
            not commits
            or any(
                not name.strip() or not isinstance(sha, str) or sha not in commits
                for name, sha in labels
            )
            or set(record) != fields
            or not isinstance(record["evidence"], str)
            or not record["evidence"].strip()
            or pv_key != key
        ):
            invalid.add(pv_key)
            errors.append(f"{key}: malformed source record")
    return queries, invalid


def tracked_packages(queries):
    """Package names may contain hyphens, but a revisionless Gentoo PV cannot."""
    return {key.rpartition("-")[0] for key in queries}


def backport_queries(records):
    """Keep known component commits in scope if an ebuild drops its pin."""
    required = defaultdict(set)
    if isinstance(records, list):
        for fix in records:
            if not isinstance(fix, dict):
                continue
            pins = {
                value
                for field, value in members(fix)
                if field == "commit"
                and isinstance(value, str)
                and re.fullmatch("[0-9a-f]{40}", value)
            }
            if not pins:
                continue
            for field, versions in members(fix):
                if field == "versions" and isinstance(versions, (list, dict)):
                    for pv in versions:
                        key = f"{fix.get('package')}-{revisionless(str(pv))}"
                        required[key].update(pins)
    return required


def inventory(root):
    packages = {}
    for folder in sorted({p.parent for p in root.glob("*/*/*.ebuild")}):
        releases = _released_ebuilds(folder, folder.name)
        if releases:
            packages[str(folder.relative_to(root))] = sorted(releases)
    return packages


def query_batch(queries):
    response = subprocess.run(
        [
            "curl",
            "-q",
            "-fsS",
            "--max-time",
            "60",
            "--retry",
            "2",
            "-H",
            "Content-Type: application/json",
            "--data-binary",
            "@-",
            OSV + "/querybatch",
        ],
        input=json.dumps({"queries": queries}).encode(),
        capture_output=True,
        check=True,
        timeout=200,
    )
    return json.loads(response.stdout)["results"]


def advisory(identifier):
    if not re.fullmatch(r"[a-zA-Z0-9._-]+", identifier):
        raise ValueError("Invalid OSV identifier")
    data = json.loads(get(f"{OSV}/vulns/{identifier}"))
    if data["id"] != identifier:
        raise ValueError(f"Unexpected advisory for {identifier}")
    return data


def git_fixes(record):
    """Show explicit OSV fix events only for an unambiguous upstream repo."""
    ranges = [
        span
        for package in record.get("affected", [])
        for span in package.get("ranges", [])
        if span["type"] == "GIT"
    ]
    repos = {span.get("repo") for span in ranges}
    if len(repos) != 1 or None in repos:
        return []
    return sorted(
        {
            event["fixed"]
            for span in ranges
            for event in span["events"]
            if re.fullmatch("[0-9a-f]{40}", event.get("fixed", ""))
        }
    )


def osv_rows(projects, commits=None, orphans=None):
    # Multiple revisions can share one query. Preserve every recipe in the report.
    commits = commits or {}
    keys = sorted(projects) + [(None, sha) for sha in sorted(commits)]
    hits = defaultdict(set)
    for start in range(0, len(keys), 100):
        batch = keys[start : start + 100]
        queries = [
            {"package": {"ecosystem": "PyPI", "name": name}, "version": v}
            if name is not None
            else {"commit": v}
            for name, v in batch
        ]
        for key, result in zip(batch, query_batch(queries), strict=True):
            if "error" in result or result.get("next_page_token"):
                raise ValueError(f"Incomplete OSV response for {key}")
            for item in result.get("vulns", []):
                hits[item["id"]].add(key)

    with ThreadPoolExecutor(max_workers=4) as pool:
        for record in pool.map(advisory, sorted(hits)):
            if record.get("withdrawn"):
                continue
            for key in sorted(hits[record["id"]], key=lambda k: (k[0] or "", k[1])):
                fixed = {
                    e["fixed"]
                    for affected in record.get("affected", [])
                    if key[0] is not None
                    and affected.get("package", {}).get("ecosystem") == "PyPI"
                    and canonicalize_name(affected["package"]["name"]) == key[0]
                    for span in affected.get("ranges", [])
                    if span["type"] != "GIT"
                    for e in span["events"]
                    if "fixed" in e
                }
                targets = projects[key] if key[0] is not None else commits[key[1]]
                evidence = {
                    "id": record["id"],
                    "cves": sorted(
                        a
                        for a in [record["id"], *record.get("aliases", [])]
                        if a.startswith("CVE-")
                    ),
                    "fixed": sorted(fixed),
                    **(
                        {"commit": key[1], "git_fixes": git_fixes(record)}
                        if key[0] is None
                        else {}
                    ),
                    "url": f"https://osv.dev/vulnerability/{record['id']}",
                }
                if key[0] is None and orphans and key[1] in orphans:
                    yield evidence | {
                        "records": sorted(orphans[key[1]]),
                        "status": "review",
                    }
                for atom, pv in targets:
                    yield evidence | {"package": atom, "version": pv}


def matches(node, pv, slot):
    """Return None if matching depends on an unresolved eclass-defined slot."""
    bound = node.text.strip()
    op = node.attrib["range"]
    if op.startswith("r"):
        if pv.split("-r")[0] != bound.split("-r")[0]:
            return False
        op = op[1:]
    if not OPS[op](vercmp(pv, bound), 0):
        return False
    wanted = node.get("slot", "*")
    if wanted == "*":
        return True
    if not slot:
        return None
    return wanted == (slot if "/" in wanted else slot.split("/")[0])


def glsa_rows(packages, directory):
    files = sorted(directory.glob("glsa-*.xml"))
    if not files:
        raise ValueError(f"No GLSAs in {directory}")
    for path in files:
        root = ET.parse(path).getroot()
        for pkg in root.findall("./affected/package"):
            atom = pkg.get("name")
            for pv, recipe in packages.get(atom, []):
                text = recipe.read_text()
                literal = re.search(
                    r"""^SLOT=["']?([\w./+-]+)["']?\s*$""", text, re.MULTILINE
                )
                slot = literal[1] if literal else None
                if not slot and re.search(
                    r"^inherit .*\bqt5-build\b", text, re.MULTILINE
                ):
                    slot = "5"
                vulnerable = [matches(v, pv, slot) for v in pkg.findall("vulnerable")]
                safe = [matches(v, pv, slot) for v in pkg.findall("unaffected")]
                if True in safe or not any(v is not False for v in vulnerable):
                    continue
                identifier = root.attrib["id"]
                refs = ET.tostring(root, encoding="unicode")
                yield {
                    "package": atom,
                    "version": pv,
                    "id": "GLSA-" + identifier,
                    "cves": sorted(set(re.findall(r"CVE-\d{4}-\d+", refs))),
                    "arch": pkg.get("arch", "*"),
                    "slot_review": None in vulnerable + safe,
                    "unaffected": [
                        v.attrib["range"] + " " + v.text.strip()
                        for v in pkg.findall("unaffected")
                    ],
                    "url": f"https://security.gentoo.org/glsa/{identifier}",
                }


def pypi_project(recipe, config):
    if config.get("pypi"):
        return config["pypi"]
    owner = "/".join(recipe.parent.parts[-2:])
    if owner in PYPI_ALIASES:
        return PYPI_ALIASES[owner]
    # Git tag watches can still have an explicit PyPI project homepage.
    pn = recipe.parent.name
    homepage = expand_vars(first_group(HOMEPAGE_RE.search(recipe.read_text())), pn)
    names = set(PYPI_PROJECT_URL_RE.findall(homepage or ""))
    if len(names) == 1 and canonicalize_name(next(iter(names))) == canonicalize_name(
        pn
    ):
        return pn
    return None


def scan(root, config, gentoo, *, reviewed=None, fixes=None):
    packages = inventory(root)
    masks = [
        Atom(line.strip())
        for line in (root / "profiles/package.mask").read_text().splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    projects = defaultdict(list)
    commits = defaultdict(list)
    duplicates = []
    if reviewed is None:
        reviewed = read_registry("security_sources.json", duplicates)
    if fixes is None:
        fixes = read_registry("security_backports.json", duplicates)
    required = backport_queries(fixes)
    fixes, errors = validate_fixes(fixes)
    errors.extend(duplicates)
    queries, malformed = source_queries(reviewed, errors)
    tracked = tracked_packages(queries)
    unmatched = set(queries) | set(required)
    invalid = set()
    git_gaps = {}
    gaps = []
    for atom, releases in packages.items():
        for pv, recipe in releases:
            unresolved = set()
            sources = git_pins(recipe.read_text(), unresolved)
            key = f"{atom}-{revisionless(pv)}"
            cpv = f"{atom}-{pv}"
            unmatched.discard(key)
            if key in queries:
                sources.update(queries[key])
                if key in malformed:
                    invalid.add(cpv)
                elif not verified_source(recipe, reviewed[key]):
                    invalid.add(cpv)
                    errors.append(
                        f"{cpv}: reviewed source no longer matches SRC_URI and Manifest"
                    )
            elif atom in tracked:
                invalid.add(cpv)
                errors.append(f"{cpv}: missing reviewed source for tracked package")
            if missing := required.get(key, set()) - sources:
                invalid.add(cpv)
                errors.append(
                    f"{cpv}: missing source for backport commit {', '.join(sorted(missing))}"
                )
                sources.update(missing)
            if cpv in invalid:
                unresolved.add("unverified source")
            for commit in sources:
                commits[commit].append((atom, pv))
            name = pypi_project(recipe, config.get(atom, {}))
            upstream = version(pv)
            snapshot = re.search(r"_p\d{5,}(?:-r\d+)?$", pv)
            if snapshot and not sources:
                unresolved.add(NO_SNAPSHOT_COMMIT)
            if unresolved:
                git_gaps[f"{atom}-{pv}"] = sorted(unresolved)
            if (
                not name
                or upstream is None
                or (snapshot and atom != "dev-python/tokenspeed-triton-bin")
            ):
                gaps.append(f"{atom}-{pv}")
                continue
            projects[canonicalize_name(name), str(upstream)].append((atom, pv))
    orphans = defaultdict(set)
    for key in unmatched:
        if key in queries:
            errors.append(f"{key}: no matching released ebuild")
        for sha in queries.get(key, set()) | required.get(key, set()):
            orphans[sha].add(key)
            commits.setdefault(sha, [])
    if fixes:
        errors.extend(backport_errors(root, packages, fixes))
    rows, orphan_findings = [], []
    for row in osv_rows(projects, commits, orphans):
        if "records" in row:
            orphan_findings.append(row)
        else:
            rows.append(row)
    if gentoo:
        rows.extend(glsa_rows(packages, gentoo / "metadata/glsa"))
    for row in rows:
        cpv = row["package"] + "-" + row["version"]
        row["masked"] = any(mask.match(cpv) for mask in masks)
        eligible = () if duplicates else fixes
        if cpv in invalid:
            row["source_verified"] = False
            eligible = ()
        row["backport"] = backport(root, row, eligible)
        disabled = disabled_feature(root, row, eligible)
        if disabled:
            row["disabled"] = disabled
        row["status"] = (
            "masked"
            if row["masked"]
            else "patched"
            if row["backport"]
            else "disabled"
            if disabled
            else "review"
        )
    return {
        "releases": sum(map(len, packages.values())),
        "pypi_queries": len(projects),
        "git_queries": len(commits),
        "git_gaps": git_gaps,
        # The independent TeX job inventories individual archives. This
        # cross-reference grants no commit or mitigation credit here.
        "texlive_collection_gaps": sorted(
            cpv
            for cpv, reasons in git_gaps.items()
            if cpv.startswith("dev-texlive/") and reasons == [NO_SNAPSHOT_COMMIT]
        ),
        "pin_errors": sorted(errors),
        "orphan_findings": orphan_findings,
        "git_sources": {
            commit: [f"{cp}-{pv}" for cp, pv in commits[commit]]
            for commit in sorted(commits)
        },
        "glsa": bool(gentoo),
        "outside_pypi": gaps,
        "findings": sorted(rows, key=lambda r: (r["package"], r["version"], r["id"])),
    }


def report(data, quiet=False):
    pending = [row for row in data["findings"] if row["status"] == "review"]
    for error in data["pin_errors"]:
        print(f"Unverified pin: {error}")
    for row in data["orphan_findings"]:
        print(
            f"Orphan pin {', '.join(row['records'])}: {row['id']} {row['commit']} {row['url']}"
        )
    if quiet and not pending:
        return
    print(
        f"{data['releases']} released ebuilds, {data['pypi_queries']} PyPI queries, "
        f"{data['git_queries']} Git queries, {len(data['git_gaps'])} Git gaps, "
        f"{len(data['outside_pypi'])} outside PyPI, GLSA {'enabled' if data['glsa'] else 'disabled'}"
    )
    collections = data["texlive_collection_gaps"]
    if collections:
        print(
            f"{len(collections)} Git gaps are TeX Live collections. "
            "Check the same revision's texlive-summary.json and match each "
            "full CPV in texlive-collections.tsv for partial component coverage."
        )
    for row in pending if quiet else data["findings"]:
        state = row["status"]
        fixes = ", ".join(row.get("fixed", row.get("unaffected", [])))
        git = ", ".join(row.get("git_fixes", []))
        print(
            f"{state} {row['package']}-{row['version']} {row['id']} "
            + " ".join([c for c in row["cves"] if c != row["id"]] + [row["url"]])
            + (" (source commit " + row["commit"] + ")" if "commit" in row else "")
            + (f" (upstream fixes {fixes})" if fixes else "")
            + (f" (OSV lists fix commits {git})" if git else "")
        )
    if not data["findings"] and not data["pin_errors"]:
        print("No matching published advisories in the checked feeds.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--gentoo", type=Path, help="Gentoo checkout with metadata/glsa"
    )
    parser.add_argument("--json", type=Path, help="Write findings and coverage as JSON")
    parser.add_argument(
        "--fail-on-unmasked",
        action="store_true",
        help="Fail on unmasked matches without a verified backport",
    )
    parser.add_argument(
        "--quiet", action="store_true", help="Only print unresolved findings"
    )
    args = parser.parse_args()
    config = tomllib.loads((HERE / "nvchecker.toml").read_text())
    data = scan(ROOT, config, args.gentoo)
    report(data, args.quiet)
    if args.json:
        args.json.write_text(json.dumps(data, indent=2) + "\n")
    if data["pin_errors"]:
        return 2
    return int(
        args.fail_on_unmasked
        and any(item["status"] == "review" for item in data["findings"])
    )


if __name__ == "__main__":
    raise SystemExit(main())
