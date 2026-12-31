"""Compare verified Python archive metadata with expanded Gentoo dependencies.

Run after regenerating metadata. No build hooks run. Only the first archive
is inspected. A missing name or bound requires review of patches, aliases,
USE branches and transitive constraints before changing an ebuild.
"""

import argparse
import configparser
import csv
import re
import sys
import tarfile
import tomllib
import zipfile
from collections import Counter, defaultdict
from email.parser import BytesHeaderParser
from pathlib import Path, PurePosixPath

from inventory import inventory, manifest, sources, verify
from packaging.requirements import Requirement
from packaging.specifiers import SpecifierSet
from packaging.utils import canonicalize_name, parse_wheel_filename
from packaging.version import InvalidVersion, Version
from portage.dep import Atom, use_reduce

SUFFIXES = (".tar.gz", ".tgz", ".tar.xz", ".tar.bz2", ".zip", ".whl")
ALIASES = {
    "torch": "pytorch",
    "gpiod": "libgpiod",
}
FIELDS = (
    "cpv",
    "archive",
    "status",
    "name",
    "version",
    "requires_python",
    "classifiers",
    "targets",
    "pkgcheck",
    "python3_14",
    "python3_15",
    "runtime_count",
    "build_count",
    "runtime_review",
    "build_review",
    "bound_review",
    "target_conflict",
    "notes",
)


def member(name, *, spacy=False):
    parts = PurePosixPath(name).parts
    if not parts or ".." in parts or parts[0] == "/":
        return None
    if spacy and parts[1:] in (("setup.cfg",), ("spacy", "about.py")):
        return "/".join(parts[1:])
    if len(parts) > 2:
        return None
    if parts[-1] in ("pyproject.toml", "PKG-INFO"):
        return parts[-1]
    if len(parts) == 2 and parts[0].endswith(".dist-info") and parts[1] == "METADATA":
        return "PKG-INFO"
    return None


def metadata_files(path, *, spacy=False):
    """Read bounded regular members directly. Never unpack the source tree."""
    data = {}

    def add(key, size, stream):
        if key in data or size > 2**20:
            raise ValueError(f"duplicate or oversized {key}")
        data[key] = stream.read(2**20 + 1)
        if len(data[key]) != size:
            raise ValueError(f"unexpected length for {key}")

    if path.suffix in (".whl", ".zip"):
        with zipfile.ZipFile(path) as zf:
            for info in zf.infolist():
                if key := member(info.filename):
                    with zf.open(info) as stream:
                        add(key, info.file_size, stream)
    else:
        with tarfile.open(path, "r:*") as tf:
            for i, info in enumerate(tf):
                if i >= 100000 or info.offset_data + info.size > 512 * 2**20:
                    raise ValueError("archive scan limit")
                if info.isfile() and (key := member(info.name, spacy=spacy)):
                    with tf.extractfile(info) as stream:
                        add(key, info.size, stream)
    return data


def spacy_project(data):
    """spaCy release tags split static metadata between about.py and setup.cfg."""
    about = data["spacy/about.py"].decode()

    def literal(key):
        values = re.findall(rf'^__{key}__ = "([\w.]+)"$', about, re.MULTILINE)
        if len(values) != 1:
            raise ValueError(f"expected a single literal spaCy {key}")
        return values[0]

    config = configparser.ConfigParser(interpolation=None)
    config.read_string(data.get("setup.cfg", b"").decode())
    return {
        "name": literal("title"),
        "version": literal("version"),
        "requires-python": config.get("options", "python_requires"),
        "dependencies": config.get("options", "install_requires").strip().splitlines(),
        "classifiers": config.get("metadata", "classifiers", fallback="").splitlines(),
    }


def metadata(data):
    doc = tomllib.loads(data.get("pyproject.toml", b"").decode())
    project = doc.get("project", {})
    if not project and "PKG-INFO" not in data and "spacy/about.py" in data:
        project = spacy_project(data)
    headers = BytesHeaderParser().parsebytes(data.get("PKG-INFO", b""))
    # Prefer built core metadata for dynamic declarations. A legacy sdist
    # without Requires-Dist is ambiguous and must not imply zero deps.
    runtime = headers.get_all("Requires-Dist", project.get("dependencies"))
    build = doc.get("build-system", {}).get("requires")
    classifiers = headers.get_all("Classifier", project.get("classifiers", []))
    return (
        headers.get("Name") or project.get("name", ""),
        headers.get("Version") or project.get("version", ""),
        headers.get("Requires-Python") or project.get("requires-python", ""),
        sorted(
            {
                s.rsplit(" ", 1)[-1]
                for s in classifiers
                if re.fullmatch(r"Programming Language :: Python :: 3\.\d+", s)
            },
            key=Version,
        ),
        runtime,
        build,
    )


def python_evidence(target, requires, classifiers, wheels):
    if requires and not SpecifierSet(requires).contains(target):
        return "excluded"
    if wheels:
        minor = int(target.split(".")[1])
        for filename in wheels:
            for tag in parse_wheel_filename(filename)[3]:
                if tag.interpreter in ("py3", f"py3{minor}", f"cp3{minor}") or (
                    tag.abi == "abi3"
                    and re.fullmatch(r"cp3\d+", tag.interpreter)
                    and int(tag.interpreter[3:]) <= minor
                ):
                    return "wheel-tag"
        return "no-wheel-tag"
    if target in classifiers:
        return "classified"
    return "allowed" if requires else "unknown"


def requirements(items, targets):
    """Filter out extra-only and non-Linux-amd64 dependencies."""
    for text in items or []:
        req = Requirement(text)
        if not req.marker or any(
            req.marker.evaluate(
                {
                    "extra": "",
                    "python_version": v,
                    "python_full_version": v + ".0",
                    "implementation_version": v + ".0",
                    "platform_machine": "x86_64",
                    "implementation_name": "cpython",
                    "platform_python_implementation": "CPython",
                    "sys_platform": "linux",
                    "os_name": "posix",
                    "platform_system": "Linux",
                }
            )
            for v in targets
        ):
            yield req


def compare(items, targets, meta, fields):
    names = defaultdict(set)
    for field in fields:
        for atom in use_reduce(
            meta.get(field, ""),
            matchall=True,
            flat=True,
            token_class=Atom,
            eapi=meta["EAPI"],
        ):
            if isinstance(atom, Atom) and not atom.blocker:
                pn = canonicalize_name(atom.cp.split("/")[1])
                names[pn].add(atom.operator)
                names[pn.removesuffix("-bin")].add(atom.operator)
    missing = set()
    bounds = set()
    active = list(requirements(items, targets))
    for req in active:
        name = canonicalize_name(req.name)
        # PMS disallows a package name ending in a hyphen and version.
        alias = re.sub(
            r"^(comfyui-workflow-templates-media-assets)-(\d+)$", r"\1\2", name
        )
        ops = names.get(ALIASES.get(name, alias), set()) | names.get(name, set())
        if not ops:
            missing.add(str(req))
        elif any(
            s.operator in ("<", "<=", "==", "~=") for s in req.specifier
        ) and not ops & {"<", "<=", "=", "~", "=*"}:
            bounds.add(str(req))
    return len(active), sorted(missing), sorted(bounds)


def lint_targets(path):
    result = {}
    cp = None
    if path:
        for line in path.read_text().splitlines():
            if line and not line.startswith(" "):
                cp = line.strip()
            elif match := re.match(
                r"  PythonCompatUpdate: version (\S+): .*available: (.*)", line
            ):
                if not cp:
                    raise ValueError("Missing package name in pkgcheck output")
                result[f"{cp}-{match[1]}"] = match[2]
    return result


def audit(cpv, path, meta, dirs, lint, size):
    targets = sorted(
        set(
            re.findall(
                r"python_(?:targets|single_target)_python(3_\d+)", meta.get("IUSE", "")
            )
        )
    )
    targets = [v.replace("_", ".") for v in targets]
    row = {
        "cpv": str(cpv),
        "targets": ",".join(targets),
        "pkgcheck": lint.get(str(cpv), ""),
    }
    files = list(dict.fromkeys(n for n, _ in sources(meta) if n.endswith(SUFFIXES)))
    if not files:
        return dict(row, status="no-archive")
    name = files[0]
    row["archive"] = name
    wheels = [n for n in files if n.endswith(".whl")] if name.endswith(".whl") else []
    for target in ("3.14", "3.15"):
        row["python" + target.replace(".", "_")] = python_evidence(
            target, "", [], wheels
        )
    record = dict(manifest(path.parent / "Manifest")).get(name)
    if not record:
        return dict(row, status="no-manifest")
    if record[0] > size:
        return dict(row, status="over-limit")
    archive = next((d / name for d in dirs if (d / name).is_file()), None)
    if not archive:
        return dict(row, status="uncached")
    try:
        state = verify(archive, record)
    except PermissionError:
        return dict(row, status="unreadable")
    if state != "verified":
        return dict(row, status=state)
    data = metadata_files(archive, spacy=cpv.cp == "dev-python/spacy")
    if not data:
        return dict(row, status="no-metadata")
    project, version, requires, classifiers, runtime, build = metadata(data)
    row.update(
        name=project,
        version=version,
        requires_python=requires,
        classifiers=",".join(classifiers),
    )
    names = {path.parent.name, path.parent.name.removesuffix("-bin")}
    names.update(
        re.findall(r"https://pypi.org/project/([\w.-]+)", meta.get("HOMEPAGE", ""))
    )
    if not project or canonicalize_name(project) not in {
        canonicalize_name(n) for n in names
    }:
        return dict(row, status="check-project")
    pv = re.sub(r"-r\d+$", "", cpv.version)
    pv = re.sub(r"_p(\d+)$", r".post\1", pv)
    try:
        mismatch = version and Version(Version(version).public) != Version(pv)
    except InvalidVersion:
        mismatch = True
    if mismatch:
        return dict(row, status="check-version")
    notes = []
    if not version:
        notes.append("dynamic version")
    if runtime is None:
        notes.append("runtime unknown")
    if build is None:
        notes.append("build unknown")
    for target in ("3.14", "3.15"):
        row["python" + target.replace(".", "_")] = python_evidence(
            target, requires, classifiers, wheels
        )
    row["target_conflict"] = ",".join(
        t for t in targets if requires and not SpecifierSet(requires).contains(t)
    )
    if not targets:
        return dict(row, status="no-targets")
    bounds = []
    for kind, items, fields in (
        ("runtime", runtime, ("RDEPEND", "PDEPEND")),
        ("build", build, ("BDEPEND", "DEPEND")),
    ):
        if items is None:
            continue
        count, missing, unbounded = compare(items, targets, meta, fields)
        row[kind + "_count"] = count
        row[kind + "_review"] = " | ".join(missing)
        bounds.extend(kind + " " + n for n in unbounded)
    row["bound_review"] = " | ".join(bounds)
    row["notes"] = " | ".join(notes)
    row["status"] = "parsed"
    return row


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument(
        "--distdir",
        action="append",
        type=Path,
        help="Repeatable archive directory, default /var/cache/distfiles",
    )
    parser.add_argument("--lint", type=Path, help="Plain text pkgcheck scan report")
    parser.add_argument("--max-mib", type=int, default=128)
    parser.add_argument("packages", nargs="*")
    args = parser.parse_args()
    lint = lint_targets(args.lint)
    counts = Counter()
    writer = csv.DictWriter(sys.stdout, FIELDS, delimiter="\t", lineterminator="\n")
    writer.writeheader()
    seen = set()
    for cpv, path, meta in inventory(args.root):
        if args.packages:
            if cpv.cp not in args.packages:
                continue
        elif not (
            cpv.cp.startswith("dev-python/")
            or re.search("python_(targets|single_target)_", meta.get("IUSE", ""))
            or "distutils-r1" in meta.get("INHERIT", "")
            or str(cpv) in lint
        ):
            continue
        seen.add(cpv.cp)
        try:
            row = audit(
                cpv,
                path,
                meta,
                args.distdir or [Path("/var/cache/distfiles")],
                lint,
                args.max_mib * 2**20,
            )
        except (
            configparser.Error,
            ValueError,
            OSError,
            tarfile.TarError,
            zipfile.BadZipFile,
            EOFError,
        ) as exc:
            row = {
                "cpv": str(cpv),
                "pkgcheck": lint.get(str(cpv), ""),
                "status": "error",
                "notes": str(exc),
            }
        counts[row["status"]] += 1
        writer.writerow(row)
    if set(args.packages) - seen:
        parser.error(f"unknown packages {sorted(set(args.packages) - seen)}")
    print(dict(counts), file=sys.stderr)
    return int(
        any(
            counts[k]
            for k in ("error", "hash-mismatch", "size-mismatch", "no-manifest")
        )
    )


if __name__ == "__main__":
    sys.exit(main())
