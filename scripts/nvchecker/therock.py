"""Check AMD's published binary artifacts for maintained TheRock lines."""

import json
import re
import subprocess
from collections import defaultdict

from packaging.version import Version

PACKAGE = "dev-util/therock-bin"
INSTALLERS = "https://repo.radeon.com/rocm/installer/rocm-runfile-installer/"
SDKS = "https://stable.repo.amd.com/rocm/core/tarball/"
RUN = re.compile(r"rocm-installer-(\d+\.\d+\.\d+)-(\d+)\.run")
SDK = re.compile(
    r"therock-dist-linux-(gfx[0-9a-zA-Z]+(?:-all|-dgpu|-dcgpu)?)-(\d+\.\d+\.\d+)\.tar\.gz"
)


def runfiles(get, line):
    """Read only retained X.Y and X.Y.Z directories. Use the actual filename."""
    prefix = ".".join(map(str, line))
    directories = set(
        re.findall(
            rf"""href=["'](rocm-rel-{re.escape(prefix)}(?:\.\d+)?/)["']""",
            get(INSTALLERS).decode(),
        )
    )
    if not directories:
        raise ValueError("no runfile directory")
    builds = defaultdict(set)
    for folder in sorted(directories):
        page = get(INSTALLERS + folder).decode()
        files = re.findall(r"""href=["']([^"']+)["']""", page)
        matching = [
            m
            for name in files
            if (m := RUN.fullmatch(name)) and Version(m[1]).release[:2] == line
        ]
        if not matching:
            raise ValueError("empty runfile directory")
        for match in matching:
            builds[Version(match[1])].add(int(match[2]))
    return builds


def sdks(get):
    """The SDK page builds its listing in JavaScript. Parse only the JSON array."""
    page = get(SDKS).decode()
    start = re.search(r"\bconst\s+files\s*=\s*", page)
    if not start:
        raise ValueError("missing SDK list")
    files, _ = json.JSONDecoder().raw_decode(page, start.end())
    if not isinstance(files, list):
        raise TypeError("invalid SDK list")
    families = defaultdict(set)
    for entry in files:
        if match := SDK.fullmatch(entry["name"]):
            families[Version(match[2])].add(match[1])
    if not families:
        raise ValueError("empty SDK index")
    return families


def check(root, branches, get):
    """Emit independent results so a directory failure never hides other lines."""
    try:
        rows = (root / PACKAGE / "Manifest").read_text().splitlines()
    except OSError as exc:
        yield PACKAGE, "failed", "", "", "Manifest " + type(exc).__name__
        return
    names = [
        fields[1]
        for row in rows
        if len(fields := row.split()) > 1 and fields[0] == "DIST"
    ]
    cached = {}

    def fetch(url):
        if url not in cached:
            cached[url] = get(url)
        return cached[url]

    for line, current in sorted(branches.items()):
        runs = {
            int(m[2])
            for name in names
            if (m := RUN.fullmatch(name)) and Version(m[1]) == current
        }
        families = {
            m[1]
            for name in names
            if (m := SDK.fullmatch(name)) and Version(m[2]) == current
        }
        base = (PACKAGE, "artifact", str(current))
        try:
            if bool(runs) == bool(families):
                raise ValueError("ambiguous artifact type")
            published = runfiles(fetch, line) if runs else sdks(fetch)
        except (
            OSError,
            subprocess.SubprocessError,
            ValueError,
            KeyError,
            TypeError,
        ) as exc:
            yield PACKAGE, "failed", str(current), "", "AMD " + type(exc).__name__
            continue
        issues = []
        if not (runs or families) <= published.get(current, set()):
            issues.append((*base, "", "shipped AMD artifact missing from index"))
        if runs and published.get(current) and max(published[current]) > max(runs):
            issues.append(
                (*base, "", f"installer build {max(runs)} -> {max(published[current])}")
            )
        newer = sorted(v for v in published if v.release[:2] == line and v > current)
        if newer:
            target = newer[-1]
            if runs:
                detail = f"installer build {max(published[target])}"
            elif missing := families - published[target]:
                detail = "missing SDK families " + ", ".join(sorted(missing))
            else:
                detail = "SDK tarballs"
            issues.append((*base, str(target), detail))
        yield from issues or [(PACKAGE, "current", str(current), "", "")]
