#!/usr/bin/env python3
"""Match released overlay ebuilds against public OSV and Gentoo advisories."""

import argparse
import hashlib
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
from tree_baseline import _released_ebuilds

OSV = "https://api.osv.dev/v1"
OPS = {
    "lt": operator.lt,
    "le": operator.le,
    "eq": operator.eq,
    "ge": operator.ge,
    "gt": operator.gt,
}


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


def osv_rows(projects):
    # Multiple revisions can share one query. Preserve every recipe in the report.
    keys = sorted(projects)
    hits = defaultdict(set)
    for start in range(0, len(keys), 100):
        batch = keys[start : start + 100]
        queries = [
            {"package": {"ecosystem": "PyPI", "name": name}, "version": v}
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
            for key in sorted(hits[record["id"]]):
                fixed = {
                    e["fixed"]
                    for affected in record["affected"]
                    if affected["package"]["ecosystem"] == "PyPI"
                    and canonicalize_name(affected["package"]["name"]) == key[0]
                    for span in affected.get("ranges", [])
                    if span["type"] != "GIT"
                    for e in span["events"]
                    if "fixed" in e
                }
                for atom, pv in projects[key]:
                    yield {
                        "package": atom,
                        "version": pv,
                        "id": record["id"],
                        "cves": sorted(
                            a for a in record.get("aliases", []) if a.startswith("CVE-")
                        ),
                        "fixed": sorted(fixed),
                        "url": f"https://osv.dev/vulnerability/{record['id']}",
                    }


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
    # Git tag watches can still have an explicit PyPI project homepage.
    pn = recipe.parent.name
    homepage = expand_vars(first_group(HOMEPAGE_RE.search(recipe.read_text())), pn)
    names = set(PYPI_PROJECT_URL_RE.findall(homepage or ""))
    if len(names) == 1 and canonicalize_name(next(iter(names))) == canonicalize_name(
        pn
    ):
        return pn
    return None


def backport(root, row, fixes):
    """Only credit an exact reviewed revision and the patch it applies."""
    for fix in fixes:
        if (
            row["package"] != fix["package"]
            or row["id"] != fix["id"]
            or row["version"] not in fix["versions"]
        ):
            continue
        folder = root / row["package"]
        recipe = folder / f"{folder.name}-{row['version']}.ebuild"
        patch = folder / "files" / fix["patch"]
        text = recipe.read_text().replace("${PN}", folder.name)
        expected = 'PATCHES=( "${FILESDIR}/' + patch.name + '" )'
        if (
            expected in text.splitlines()
            and patch.is_file()
            and hashlib.sha256(patch.read_bytes()).hexdigest() == fix["sha256"]
        ):
            return str(patch.relative_to(root))
    return None


def scan(root, config, gentoo):
    packages = inventory(root)
    masks = [
        Atom(line.strip())
        for line in (root / "profiles/package.mask").read_text().splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    projects = defaultdict(list)
    gaps = []
    for atom, releases in packages.items():
        for pv, recipe in releases:
            name = pypi_project(recipe, config.get(atom, {}))
            upstream = version(pv)
            snapshot = re.search(r"_p\d{5,}(?:-r\d+)?$", pv)
            if (
                not name
                or upstream is None
                or (snapshot and atom != "dev-python/tokenspeed-triton-bin")
            ):
                gaps.append(f"{atom}-{pv}")
                continue
            projects[canonicalize_name(name), str(upstream)].append((atom, pv))
    rows = list(osv_rows(projects))
    if gentoo:
        rows.extend(glsa_rows(packages, gentoo / "metadata/glsa"))
    fixes = json.loads((HERE / "security_backports.json").read_text())
    for row in rows:
        cpv = row["package"] + "-" + row["version"]
        row["masked"] = any(mask.match(cpv) for mask in masks)
        row["backport"] = backport(root, row, fixes)
        row["status"] = (
            "masked" if row["masked"] else "patched" if row["backport"] else "review"
        )
    return {
        "releases": sum(map(len, packages.values())),
        "pypi_queries": len(projects),
        "glsa": bool(gentoo),
        "outside_pypi": gaps,
        "findings": sorted(rows, key=lambda r: (r["package"], r["version"], r["id"])),
    }


def report(data, quiet=False):
    pending = [row for row in data["findings"] if row["status"] == "review"]
    if quiet and not pending:
        return
    print(
        f"{data['releases']} released ebuilds, {data['pypi_queries']} PyPI queries, "
        f"{len(data['outside_pypi'])} outside PyPI, GLSA {'enabled' if data['glsa'] else 'disabled'}"
    )
    for row in pending if quiet else data["findings"]:
        state = row["status"]
        fixes = ", ".join(row.get("fixed", row.get("unaffected", [])))
        print(
            f"{state} {row['package']}-{row['version']} {row['id']} "
            f"{' '.join(row['cves'])} {row['url']}"
            + (f" (upstream fixes {fixes})" if fixes else "")
        )
    if not data["findings"]:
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
    return int(
        args.fail_on_unmasked
        and any(item["status"] == "review" for item in data["findings"])
    )


if __name__ == "__main__":
    raise SystemExit(main())
