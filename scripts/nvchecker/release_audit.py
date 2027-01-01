#!/usr/bin/env python3
"""Check retained release lines and withdrawn PyPI versions alongside nvchecker."""

from __future__ import annotations

import argparse
import json
import operator
import re
import subprocess
import tomllib
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import cpan_history
import snapshot_history
import therock
from nvtemplate_audit import matches, transform
from packaging.version import InvalidVersion, Version
from tree_baseline import _released_ebuilds

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
# Only these categories belong in the short report. Keep the evidence for
# pins, fallback releases and unsupported sources in the full inventory.
ALERTS = {
    "withdrawn": "Withdrawn PyPI releases",
    "maintenance": "Maintenance updates",
    "artifact": "AMD binary releases and installer revisions",
    "failed": "Release history fetch failures",
}


def version(text):
    """Use upstream ordering, ignoring the Gentoo revision of a recipe."""
    text = re.sub(r"-r\d+$", "", text)
    text = re.sub(r"_p(\d+)$", r".post\1", text)
    try:
        return Version(text)
    except InvalidVersion:
        return None


def stable(text):
    # In particular, do not interpret a Git tag like v2.2.5-0 as .post0.
    if re.fullmatch(r"v?\d+(?:\.\d+){1,3}(?:(?:\.post|_p)\d+)?", text, re.IGNORECASE):
        return version(text)
    return None


def shipped(root, atom):
    pkg = atom.split("/")[1]
    return sorted(pv for pv, _ in _released_ebuilds(root / atom, pkg))


def branches(pvs, atom=""):
    result = defaultdict(list)
    for pv in pvs:
        pv = re.sub(r"-r\d+$", "", pv)
        # Match tree_baseline's distinction between a snapshot and a
        # published PyPI post-release. The cuDNN feed omits the build ID.
        if atom != "dev-python/tokenspeed-triton-bin" and re.search(r"_p\d{5,}$", pv):
            continue
        if atom == "dev-libs/cudnn":
            pv = re.sub(r"^(\d+\.\d+\.\d+)\.\d+$", r"\1", pv)
        v = stable(pv)
        if v:
            result[v.release[:2]].append(v)
    return {line: max(vs) for line, vs in result.items()}


# Hints only. Read literal version constraints without sourcing ebuilds on
# an unprivileged CI runner. Group by consumer so a lower bound from one
# ebuild cannot be paired with another ebuild's upper bound.
BOUND = re.compile(
    r"""(?<![!<>\w])([<>]=?|=|~)([\w+.-]+/[\w+.-]+?)-(\d+(?:\.\d+)*(?:_p\d+)?)
        (?:-r\d+)?(\*?)(?=\s|$|[\[:"')])""", re.VERBOSE
)
COMPARE = {"~": operator.eq, "=": operator.eq, "<": operator.lt,
           "<=": operator.le, ">": operator.gt, ">=": operator.ge}


def constraints(root):
    consumers = defaultdict(lambda: defaultdict(list))
    for file in sorted(root.glob("*/*/*.ebuild")):
        pv = file.stem[len(file.parent.name) + 1:].split("-r")[0]
        consumer = f"{file.parent.parent.name}/{file.stem}"
        for line in file.read_text(errors="replace").splitlines():
            line = line.partition("#")[0].replace("${PV}", pv)
            for op, atom, bound, star in BOUND.findall(line):
                consumers[atom][consumer].append((op, bound, star))
    return consumers


def accepts(bounds, v):
    for op, bound, star in bounds:
        if star:
            # Portage matches =1.2* on a component boundary: 1.2.5, not 1.20.
            text, prefix = str(v), bound.replace("_p", ".post")
            if not text.startswith(prefix) or text[len(prefix):][:1].isdigit():
                return False
            continue
        if not COMPARE[op](v, version(bound)):
            return False
    return True


def classify(current, highest, choices, consumers):
    """Separate replacement candidates from pins and older rollback lines."""
    compatible = choices
    limiting = ""
    for consumer, bounds in consumers.items():
        if not accepts(bounds, current):
            continue
        # A broad lower bound alone does not require the older branch.
        if current < highest and accepts(bounds, highest):
            continue
        allowed = {v for v in compatible if accepts(bounds, v)}
        if not allowed:
            return "pinned", max(choices), consumer
        if not limiting or max(allowed) < max(compatible):
            limiting = consumer
        compatible = allowed
    if current < highest and not limiting:
        return "rollback", max(choices), ""
    return "maintenance", max(compatible), limiting


def get(url):
    return subprocess.run(
        ["curl", "-q", "-fsSL", "--proto", "=https", "--compressed",
         "--max-time", "30", "--retry", "1", "--retry-max-time", "35", url],
        capture_output=True, check=True, timeout=70,
    ).stdout


def source(conf, atom="", pv=""):
    # Select by retained PV so discontinued streams cannot compete with
    # the current upstream, or hide its results if an archive is down.
    if atom == "app-portage/portconf" and pv.startswith("1."):
        return "git", "https://github.com/megabaks/portconf.git"
    if atom in ("sci-visualization/gwyddion", "sci-visualization/gwyddion3"):
        major = "2" if atom.endswith("gwyddion") else "3"
        return "regex", ("https://gwyddion.net/download/",
                         rf'href="/download/({major}\.[0-9]+(?:\.[0-9]+)?)/"')
    if atom == "sci-physics/oommf":
        line = re.fullmatch(r"(\d)\.(\d)_(?:alpha|beta)\d+(?:-r\d+)?", pv)
        if line:
            return "oommf", "".join(line.groups())
    if conf["source"] == "cpan":
        return "cpan", conf["cpan"]
    kind = conf["source"]
    if kind == "pypi":
        return "pypi", conf["pypi"]
    if kind in ("github", "gitlab", "gitea") and conf.get("use_max_tag"):
        host = conf.get("host", "github.com")
        return "git", f"https://{host}/{conf[kind]}.git"
    if kind == "github" and conf.get("use_latest_release"):
        return "releases", conf["github"]
    if kind == "regex":
        return "regex", (conf["url"], conf["regex"])
    return None


def history(key, retained=()):
    """Return all published versions and the subset withdrawn by PyPI."""
    kind, name = key
    if kind == "cpan":
        return cpan_history.versions(name, get), set()
    if kind == "oommf":
        page = get(f"https://math.nist.gov/oommf/software-{name}.html").decode()
        versions = set()
        for stage, number in re.findall(rf"oommf{name}([ab])(\d+)_\d{{8}}\.tar\.gz", page):
            suffix = "alpha" if stage == "a" else "beta"
            versions.add(f"{name[0]}.{name[1]}_{suffix}{number}")
        return versions, set()
    if kind == "pypi":
        releases = json.loads(get(f"https://pypi.org/pypi/{name}/json"))["releases"]
        if not isinstance(releases, dict):
            raise ValueError("invalid PyPI release list")
        available = {v for v, files in releases.items() if files}
        withdrawn = {v for v in available if all(f["yanked"] for f in releases[v])}
        return available, withdrawn
    if kind == "regex":
        url, pattern = name
        if re.compile(pattern).groups != 1:
            raise ValueError("expected one version capture")
        return set(re.findall(pattern, get(url).decode())), set()
    if kind == "releases":
        # These projects require published assets. A bare tag is insufficient.
        # Pages are newest first. Stop once we reach the shipped releases on
        # all tracked lines, even for projects with thousands of old previews.
        tags = set()
        pending = []
        for atom, conf, pvs in retained:
            wanted = set(branches(pvs, atom).values())
            pending.append((conf, wanted or {pv.split("-r")[0] for pv in pvs}))
        for page in range(1, 31):
            url = f"https://api.github.com/repos/{name}/releases?per_page=100&page={page}"
            entries = json.loads(get(url))
            batch = {r["tag_name"] for r in entries if not r["draft"] and not r["prerelease"]}
            tags.update(batch)
            for conf, wanted in pending:
                for tag in batch:
                    if matches(tag, conf):
                        text = transform(tag, conf)
                        wanted.discard(text)
                        wanted.discard(stable(text))
            if len(entries) < 100 or (pending and not any(wanted for _, wanted in pending)):
                return tags, set()
        raise ValueError("incomplete GitHub release history")
    # Public git protocol v0 ref advertisement, including older tags beyond
    # the first page of the REST API. Ignore peeled annotated tag objects.
    data = get(name + "/info/refs?service=git-upload-pack")
    tags = {tag.decode(errors="replace") for tag in re.findall(rb" refs/tags/([^\0\r\n ]+)", data)
            if not tag.endswith(b"^{}")}
    return tags, set()


# Restrict historical aliases to the release lines whose recipes use
# them. Never compare across families, even when the major is the same.
ROCM_REPOS = {"ROCm/rocm-systems", "ROCm/rocm-libraries", "ROCm/llvm-project",
              "ROCm/rocm-cmake", "ROCm/HIPIFY"}
LEGACY = {
    "dev-util/xrt": ((2, 21), r"(2\.21\.\d+)"),
    "dev-tex/latex2pydata": ((0, 4), r"python/v(0\.4\.\d+)"),
    # 4.2.16 shipped the second cut. The base tag alone is insufficient.
    "sci-libs/hdf": ((4, 2), r"hdf-(4_2_16)-2|hdf-(4_2_(?!16$)\d+)"),
}


def historical(atom, conf):
    if conf.get("github") in ROCM_REPOS:
        return (7, 2), r"rocm-(7\.2\.\d+)"
    return LEGACY.get(atom, (None, None))


def exact(pv, name, tags, detail):
    if name is None:
        return "unsupported", pv, "", detail
    return ("verified" if name in tags else "unverified"), pv, "", f"{detail} {name}"


def audit(atom, conf, pvs, gentoo, latest, consumers, tags, withdrawn):
    """Yield (status, shipped, target, detail) records for one package."""
    # A yanked release can be behind a newer patch or outside the tag
    # filter. Check every retained revision before selecting maxima.
    yanked = {version(transform(t, conf)): t for t in sorted(withdrawn)}
    yanked.pop(None, None)
    local = branches(pvs, atom)
    by_line = defaultdict(set)
    names = set()
    ignored = conf.get("ignored", "").split()
    legacy, pattern = historical(atom, conf)
    for tag in tags - withdrawn:
        if tag in ignored:
            continue
        if pattern and legacy in local and (match := re.fullmatch(pattern, tag)):
            value = match[match.lastindex].replace("_", ".")
            by_line[legacy].add(stable(value))
        if matches(tag, conf):
            name = transform(tag, conf)
            names.add(name)
            v = stable(name)
            if v and v.release[:2] != legacy:
                by_line[v.release[:2]].add(v)

    other = branches(gentoo, atom)
    for pv in sorted(pvs):
        v = version(pv)
        if v in yanked:
            fixes = [x for x in by_line[v.release[:2]] if x > v]
            url = f"https://pypi.org/project/{conf['pypi']}/{yanked[v]}/"
            yield "withdrawn", pv, str(max(fixes)) if fixes else "", url

    # Verify a release exists even when ordering it as a stable X.Y
    # would conflate dates, previews, upstream letter suffixes or IDs.
    if not local:
        for pv in sorted(pvs):
            if version(pv) not in yanked:
                yield exact(pv, pv.split("-r")[0], names, "release")
        return
    highest = max([*local.values(), *other.values()], default=None)
    for line, current in sorted(local.items()):
        pool = by_line[line]
        newer = {v for v in pool if v > current}
        if current in yanked:
            continue
        if not newer:
            yield ("current" if current in pool else "unverified"), str(current), "", ""
            continue
        status, target, note = classify(current, max(local.values()), newer, consumers)
        if current not in pool:
            status = "unverified"
        elif other.get(line, current) >= target:
            status, note = "gentoo", str(other[line])
        elif status == "maintenance" and target == version(latest) and target > highest:
            status = "latest"
        yield status, str(current), str(target), note

    # A patch comparison cannot see 3.8 when we ship 3.7 and 5.x.
    # Keep one separate review hint per older major, without replacing
    # patch results or duplicating nvchecker's newest major.
    heads = {v.major: v for v in sorted(local.values())}
    newest = max(local.values(), default=None)
    for current in heads.values():
        if current == newest or current in yanked or current not in by_line[current.release[:2]]:
            continue
        if current.release[:2] == legacy:
            continue
        choices = {
            v for (major, minor), releases in by_line.items()
            if (major, minor) != legacy and major == current.major and minor > current.minor
            for v in releases
        }
        if not choices:
            continue
        status, target, note = classify(current, newest, choices, consumers)
        if status != "pinned" and other.get(target.release[:2], current) < target:
            yield "minor", str(current), str(target), note


def scan(config, root, gentoo, latest, jobs):
    deps = constraints(root)
    projects = defaultdict(list)
    rows = []
    for atom, conf in config.items():
        if atom.startswith("__") or "/" not in atom or "source" not in conf:
            continue
        pvs = shipped(root, atom)
        if not pvs:
            continue
        if atom == therock.PACKAGE:
            rows.extend(therock.check(root, branches(pvs, atom), get))
            continue
        if snapshot_history.supports(atom):
            # PocketFFT uses the commit date itself as PV. Keep any
            # future ordinary releases on their own tag history.
            pins = {pv for pv in pvs if re.search(
                r"(?:_p[0-9]{8}|^[0-9]{4}\.[0-9]{2}\.[0-9]{2})(?:-r[0-9]+)?$", pv
            )}
            if pins:
                rows.extend(row for row in snapshot_history.check(root, atom, conf, get)
                            if row[2] in pins)
                pvs = [pv for pv in pvs if pv not in pins]
        feeds = defaultdict(list)
        for pv in pvs:
            feeds[source(conf, atom, pv)].append(pv)
        for key, group in feeds.items():
            if key is None:
                rows.append((atom, "unsupported", "", "", conf["source"]))
                continue
            projects[key].append((atom, conf, group))

    def check(key):
        try:
            tags, withdrawn = history(key, projects[key])
            if not tags:
                raise ValueError("empty release list")
        except (OSError, subprocess.SubprocessError, ValueError, KeyError, TypeError) as exc:
            # Do not echo URLs, response text or credentials in cron/CI.
            return [(a, "failed", "", "", type(exc).__name__) for a, _, _ in projects[key]]
        result = []
        for atom, conf, pvs in projects[key]:
            if key[0] == "cpan":
                pkg = atom.split("/")[1]
                for pv, path in _released_ebuilds(root / atom, pkg):
                    name = cpan_history.identity(path, pv)
                    result.append((atom, *exact(pv, name, tags, "CPAN")))
                continue
            other = shipped(gentoo, atom) if gentoo else []
            upstream = latest.get(atom, {}).get("version", "")
            for row in audit(atom, conf, pvs, other, upstream, deps.get(atom, {}), tags, withdrawn):
                result.append((atom, *row))
        return result

    with ThreadPoolExecutor(max_workers=jobs) as pool:
        for batch in pool.map(check, projects):
            rows.extend(batch)
    return [dict(zip(("package", "status", "current", "target", "detail"), row))
            for row in sorted(rows)]


def report(rows, previous, details=False):
    sections = ALERTS.copy()
    if details:
        sections.update(minor="Newer minor releases on retained majors",
                        pinned="Consumer pins or caps", rollback="Other retained lines",
                        unverified="Shipped version absent from the feed",
                        unsupported="No supported release history or numeric line")
    for status, title in sections.items():
        lines = []
        for row in rows:
            if row["status"] != status or row in previous:
                continue
            text = row["package"]
            if row["current"]:
                text += " " + row["current"]
            if row["target"]:
                text += " -> " + row["target"]
            if row["detail"]:
                text += " (" + row["detail"] + ")"
            lines.append(text)
        if lines:
            print(f"== {title} ==")
            print("\n".join(lines))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--gentoo", type=Path, help="Gentoo tree for same-line comparisons")
    parser.add_argument("--newver", type=Path, help="nvchecker output, to avoid duplicate updates")
    parser.add_argument("--only", help="comma-separated category/package names")
    parser.add_argument("--json", type=Path, help="save full results including pins and rollback lines")
    parser.add_argument("--previous", type=Path, help="suppress unchanged local alerts")
    parser.add_argument("--details", action="store_true", help="also show pins, rollback lines and gaps")
    parser.add_argument("--jobs", type=int, default=6)
    args = parser.parse_args()
    if args.jobs < 1:
        parser.error("--jobs must be positive")
    if args.gentoo and not (args.gentoo / "profiles").is_dir():
        parser.error("--gentoo must point at a Gentoo checkout")
    config = tomllib.loads((HERE / "nvchecker.toml").read_text())
    if args.only:
        names = set(args.only.split(","))
        if names - config.keys():
            parser.error("untracked packages: " + ", ".join(sorted(names - config.keys())))
        config = {name: config[name] for name in sorted(names)}
    latest = json.loads(args.newver.read_text())["data"] if args.newver else {}
    previous = []
    if args.previous and args.previous.exists():
        previous = json.loads(args.previous.read_text())
    rows = scan(config, ROOT, args.gentoo, latest, args.jobs)
    if args.json:
        args.json.write_text(json.dumps(rows, indent=2) + "\n")
    report(rows, previous, args.details)


if __name__ == "__main__":
    main()
