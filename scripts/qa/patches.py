"""Track local patches and test unified diffs against cached source archives.

Run after pmaint regen $PWD from the overlay root. This is a conservative static
check. Replay simple PATCHES lists, but do not execute ebuilds. USE guards,
generated files and changes of directory can affect actual application.
"""

import argparse
import collections
import csv
import fnmatch
import hashlib
import lzma
import re
import stat
import subprocess
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path, PurePosixPath
from typing import NamedTuple

from inventory import inventory, manifest, sources, verify

PATCH = re.compile(r"(?:\.(?:patch|diff)(?:\.xz)?|_patch(?:es)?)$")
HEADER = re.compile(
    rb"^--- ([^\t\n ]+)[^\n]*\n\+\+\+ ([^\t\n ]+)[^\n]*\n", re.MULTILINE
)
FIELDS = (
    "package",
    "version",
    "patch",
    "line",
    "status",
    "archive",
    "detail",
    "declared_upstream",
    "references",
    "same_contents",
)
MIB = 1024 * 1024


def parse_ebuild(text):
    """Parse Bash without sourcing the ebuild. Never trust a recovered parse."""
    import tree_sitter_bash
    from tree_sitter import Language, Parser

    root = Parser(Language(tree_sitter_bash.language())).parse(text.encode()).root_node
    if root.has_error:
        raise ValueError("unrecognized ebuild syntax")
    return root


def references(text, pn, pvr, names):
    """Match simple assignments, braces, globs and literal shell for lists."""
    pv = re.sub(r"-r\d+$", "", pvr)
    env = {"PN": pn, "PV": pv, "PVR": pvr, "P": f"{pn}-{pv}", "PF": f"{pn}-{pvr}"}
    refs = {}
    for number, line in enumerate(text.splitlines(), 1):
        line = (
            re.split(r"(?:^|\s)#", line, maxsplit=1)[0]
            .replace('"', "")
            .replace("'", "")
        )
        # Several packages decompress all patches but only select a subset.
        if "${!PATCHES[@]}" in text and re.match(
            r"\s*for \w+ in \$\{FILESDIR\}/\*\.patch\.xz;", line
        ):
            continue
        loop = re.match(r"\s*for (\w+) in ([-\w. ]+);", line)
        if loop:
            env[loop[1]] = "{" + ",".join(loop[2].split()) + "}"
        line = line.replace("${PN/-python2/}", pn.replace("-python2", "", 1))
        line = line.replace("${PN//-/_}", pn.replace("-", "_"))
        line = re.sub(r"\$\{(\w+)\}", lambda m: env.get(m[1], m[0]), line)
        if "eapply" in line:
            for file in re.findall(r"\$\{T\}/patches/([\w.+-]+\.patch)\b", line):
                if file + ".xz" in names:
                    refs.setdefault(file + ".xz", number)
        assign = re.match(r"^(MY_?P(?:N|V)?)=([-\w+.]+)$", line)
        if assign:
            env[assign[1]] = assign[2]
        for pattern in re.findall(r"\$\{FILESDIR\}/([^\s;)]*)", line):
            # Leave unresolved substitutions for review instead of matching all names.
            if "$" in pattern:
                continue
            brace = re.search(r"\{([^{}]+)\}", pattern)
            patterns = (
                [pattern.replace(brace[0], x) for x in brace[1].split(",")]
                if brace
                else [pattern]
            )
            for name in names:
                if any(fnmatch.fnmatchcase(name, p) for p in patterns):
                    refs.setdefault(name, number)
    return refs


class PatchStep(NamedTuple):
    name: str
    line: int
    normalize: tuple = ()
    ordered: bool = False


PREPARE_HOOKS = {
    b"default",
    b"default_src_prepare",
    b"cmake_src_prepare",
    b"distutils-r1_src_prepare",
}


def _nodes(root):
    yield root
    for node in root.named_children:
        yield from _nodes(node)


def _prepare_steps(text, pn, pvr, names, *, security=False):
    """Recognize unconditional local patches and preceding CRLF conversions."""
    root = parse_ebuild(text)
    names = tuple(names)
    arrays, phases = [], []
    inherited, reversed_patches = [], set()
    custom_distutils = False
    for node in _nodes(root):
        if node.type == "variable_assignment":
            variable = node.child_by_field_name("name").text.split(b"[", 1)[0]
            if variable == b"PATCHES":
                arrays.append(node)
            if variable == b"DISTUTILS_OPTIONAL":
                custom_distutils = True
        elif security and node.type == "command":
            command = node.child_by_field_name("name").text
            if command == b"inherit":
                inherited.extend(
                    arg.text for arg in node.children_by_field_name("argument")
                )
            elif command in (b"eapply", b"patch") and any(
                re.fullmatch(
                    rb"--reverse|-[a-zA-Z0-9]*R[a-zA-Z0-9]*", arg.text.strip(b"'\"")
                )
                for arg in node.children_by_field_name("argument")
            ):
                scope = (
                    node.parent if node.parent.type == "redirected_statement" else node
                )
                targets = references(scope.text.decode(), pn, pvr, names)
                if not targets:
                    # An indirect reversal could undo any of the credited fixes.
                    return
                reversed_patches.update(targets)
        elif node.type == "unset_command" and b"PATCHES" in node.text:
            return
        elif node.type == "function_definition":
            name = node.child_by_field_name("name").text
            if name == b"src_prepare":
                phases.append(node)
            elif name in (b"python_prepare_all", b"distutils-r1_python_prepare_all"):
                custom_distutils = True
            elif name == b"eapply" or name in PREPARE_HOOKS:
                return
    if len(phases) > 1 or (phases and phases[0].parent != root):
        return

    # Only the security attribution needs proof that the inherited phase
    # applies PATCHES. Gentoo cmake runs default_src_prepare. distutils-r1
    # reaches default via its unmodified python_prepare_all (2026-12-31).
    supported = (
        not inherited
        or inherited == [b"cmake"]
        or (inherited == [b"distutils-r1"] and not custom_distutils)
    )
    if security and not phases and not supported:
        return

    def literals(args):
        # Resolve one token at a time so order and repeated patches survive.
        for arg in args:
            word = arg.text.decode().replace('"', "")
            if re.fullmatch(r"\$\{FILESDIR\}/[\w.+/${}-]+", word):
                for name in references(word, pn, pvr, names):
                    if name not in reversed_patches:
                        yield name, arg.start_point.row + 1

    patches = []
    ordered = False
    if len(arrays) == 1 and arrays[0].parent == root:
        array = arrays[0].child_by_field_name("value")
        if array and array.type == "array":
            args = [arg for arg in array.named_children if arg.type != "comment"]
            patches = list(literals(args))
            # A mixed array (e.g. Debian patches in WORKDIR) still applies
            # the named local patches but cannot be replayed as a full stack.
            ordered = len(patches) == len(args)
    if not phases:
        for name, line in patches:
            yield PatchStep(name, line, ordered=ordered)
        return

    normalized = set()
    for stmt in phases[0].child_by_field_name("body").named_children:
        # A possible early return makes later commands conditional.
        if any(
            n.type == "command_name" and n.text in (b"return", b"exit")
            for n in _nodes(stmt)
        ):
            break
        if (
            stmt.type == "list"
            and stmt.children[1].type == "||"
            and stmt.children[-1].text == b"die"
        ):
            stmt = stmt.children[0]
        if stmt.type != "command":
            continue
        if stmt.text in PREPARE_HOOKS:
            for name, line in patches:
                yield PatchStep(name, line, tuple(sorted(normalized)), ordered)
        elif stmt.child_by_field_name("name").text == b"eapply":
            args = stmt.children_by_field_name("argument")
            if args and re.fullmatch(rb"-p[0-9]+", args[0].text):
                args = args[1:]
            if any(arg.text.startswith(b"-") for arg in args):
                continue
            for name, line in literals(args):
                yield PatchStep(name, line, tuple(sorted(normalized)))
        elif match := re.fullmatch(
            r"""sed -i 's/\\r\$//'((?: [\w.+/-]+)+)""", stmt.text.decode()
        ):
            normalized.update(match[1].split())


def unconditional_patches(text, pn, pvr, names):
    """Return local filenames in application order for conservative security checks."""
    return tuple(
        step.name for step in _prepare_steps(text, pn, pvr, names, security=True)
    )


def read_patch(path):
    opener = lzma.open if path.name.endswith(".xz") else open
    with opener(path, "rb") as f:
        data = f.read(4 * MIB + 1)
    if len(data) > 4 * MIB:
        raise ValueError(f"Oversize patch {path}")
    return data


def provenance(data):
    header = re.split(rb"^(?:diff --git |--- )", data, maxsplit=1, flags=re.MULTILINE)[
        0
    ].decode(errors="replace")
    state = re.search(
        r"(?im)^#?\s*(?:upstream(?:[- ]status)?|status):[ \t]*(.+)$", header
    )
    refs = re.findall(
        r"https?://[^\s<>]+|(?<=From )[0-9a-f]{40}\b|CVE-\d{4}-\d+", header
    )
    return state[1].strip() if state else "", " ".join(dict.fromkeys(refs))


def sections(data):
    """Only hand bounded unified hunks to patch. Discard paths and git directives."""
    headers = list(HEADER.finditer(data))
    result = []
    for i, header in enumerate(headers):
        a, b = header.groups()
        create = a == b"/dev/null"
        name = (b if create else a).decode(errors="replace")
        paths = (b,) if create else (a, b)
        if any(s.startswith(b"/") or b".." in s.split(b"/") for s in paths):
            return []
        # Git uses a/, other diffs can use old source directory names or -p0.
        targets = [name]
        if "/" in name:
            targets.append(name.split("/", 1)[1])
        # Some unified diffs name the backup on the old side. Only
        # try the live path if the new side confirms the same filename.
        if a.lower().endswith(b".orig"):
            if a[:-5] == b:
                targets.extend(path[:-5] for path in targets.copy())
            elif a.startswith(b"a/") and b == b"b/" + a[2:-5]:
                targets.append(targets[-1][:-5])
        block = data[
            header.end() : headers[i + 1].start() if i + 1 < len(headers) else len(data)
        ]
        hunks = []
        old = new = 0
        for line in block.splitlines(keepends=True):
            if old == new == 0:
                m = re.match(rb"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", line)
                if m:
                    old, new = int(m[2] or 1), int(m[4] or 1)
                elif not line.startswith(b"\\ No newline") or not hunks:
                    break
            else:
                if line[:1] not in (b" ", b"-", b"+", b"\\", b"\n"):
                    return []
                old -= line[:1] not in (b"+", b"\\")
                new -= line[:1] not in (b"-", b"\\")
            hunks.append(line)
        if not hunks or old or new:
            return []
        # GNU diff -N also represents an absent file with two ordinary
        # filenames, an empty old range and a pure addition.
        implicit = (
            a.startswith(b"a/")
            and b == b"b/" + a[2:]
            and hunks[0].startswith(b"@@ -0,0 +1")
            and all(line.startswith(b"+") for line in hunks[1:])
        )
        if create or implicit:
            # Represent a single pure addition in memory. Never pass its path
            # or a /dev/null directive to patch.
            if not re.fullmatch(rb"@@ -0,0 \+1(?:,\d+)? @@[^\n]*\n", hunks[0]):
                return []
            if not all(line.startswith(b"+") for line in hunks[1:]):
                return []
            result.append(
                (
                    targets,
                    b"".join(line[1:] for line in hunks[1:]),
                    "add" if create else "prepend",
                )
            )
        else:
            result.append(
                (targets, b"--- target\n+++ target\n" + b"".join(hunks), False)
            )
    return result


def probe(content, hunks, replay=False):
    with tempfile.TemporaryDirectory() as tmp:
        (Path(tmp) / "target").write_bytes(content)
        output = Path(tmp) / "patched"
        for args, status in [
            (("-F0",), "clean"),
            (("-R", "-F0"), "reverse-clean"),
            (("-F2",), "fuzz"),
        ]:
            retain = replay and status != "reverse-clean"
            mode = ["-o", "patched"] if retain else ["--dry-run"]
            try:
                p = subprocess.run(
                    ["patch", *mode, "--force", "--posix", *args, "target"],
                    input=hunks,
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    cwd=tmp,
                    check=False,
                    env={"PATH": "/usr/bin:/bin", "LC_ALL": "C"},
                    timeout=8,
                )
            except subprocess.TimeoutExpired:
                return "timeout", "", None
            if p.returncode == 0:
                detail = ", ".join(
                    re.findall(
                        r"(?:offset -?\d+ lines?|fuzz \d+)",
                        p.stdout.decode(errors="replace"),
                    )
                )
                if retain and output.stat().st_size > 8 * MIB:
                    return "size-limit", "", None
                return (
                    ("offset" if status == "clean" and detail else status),
                    detail,
                    output.read_bytes() if retain else None,
                )
            if p.returncode > 1:
                return "unsupported", "", None
    return "no-match", "", None


def targets_from(archive, wanted):
    """Read regular files only, never extract paths, links, or executable code."""
    found = {}
    used = 0

    def collect(name, size, read):
        nonlocal used
        path = PurePosixPath(name)
        if (
            path.is_absolute()
            or ".." in path.parts
            or path.name not in wanted
            or size > 8 * MIB
        ):
            return
        if not any(
            path.as_posix() == n or path.as_posix().endswith("/" + n)
            for n in wanted[path.name]
        ):
            return
        used += size
        if used > 64 * MIB:
            raise ValueError("target limit")
        if path.as_posix() in found:
            raise ValueError("duplicate target")
        found[path.as_posix()] = read()

    if archive.suffix.lower() in {".zip", ".whl"}:
        with zipfile.ZipFile(archive) as z:
            size = 0
            for item in z.infolist():
                size += item.file_size
                if size > 2 * 1024 * MIB:
                    raise ValueError("archive limit")
                kind = stat.S_IFMT(item.external_attr >> 16)
                if item.is_dir() or kind not in {0, stat.S_IFREG}:
                    continue
                collect(item.filename, item.file_size, lambda entry=item: z.read(entry))
    else:
        options = {"stream": True} if sys.version_info >= (3, 13) else {}
        with tarfile.open(archive, mode="r:*", **options) as tar:
            for item in tar:
                if tar.offset > 2 * 1024 * MIB:
                    raise ValueError("archive limit")
                if item.isreg():
                    collect(
                        item.name,
                        item.size,
                        lambda entry=item: tar.extractfile(entry).read(),
                    )
    return found


def source_subdir(text):
    """Recognize S=${WORKDIR}/<archive-root>/literal/subdir as a path hint."""
    values = re.findall(r"^S=([^\s]+)", text.replace('"', ""), re.MULTILINE)
    if len(values) != 1:
        return None
    match = re.fullmatch(r"\$\{WORKDIR\}/[\w.+${}-]+/([\w.+/-]+)", values[0])
    if not match or any(p in {"", ".", ".."} for p in match[1].split("/")):
        return None
    return match[1]


def classify(parts, files, *, replay=False, subdir=None, normalize=(), roots=None):
    if not parts:
        return "unsupported", "deletion or nonstandard diff"
    results = []
    details = []
    working = files.copy()
    for names, hunks, create in parts:
        for name in names:
            paths = [
                path for path in working if path == name or path.endswith("/" + name)
            ]
            if paths:
                # A root-relative path outranks a vendored copy in a subdirectory.
                direct = [p for p in paths if p == name or p.partition("/")[2] == name]
                scoped = [
                    p
                    for p in paths
                    if subdir and p.partition("/")[2] == f"{subdir}/{name}"
                ]
                paths = scoped or direct or paths
                break
        if create:
            if not paths:
                working[names[-1]] = hunks
            elif create == "prepend" and len(paths) == 1:
                working[paths[0]] = hunks + working[paths[0]]
            else:
                return "ambiguous", f"{name} already exists"
            results.append("clean")
            continue
        if len(paths) != 1:
            return ("ambiguous" if paths else "target-unavailable"), names[0]
        if roots is not None:
            roots.add(paths[0].removesuffix(name))
        content = working[paths[0]]
        relative = f"{subdir}/{name}" if subdir else name
        if name in normalize and relative in (paths[0], paths[0].partition("/")[2]):
            content = re.sub(rb"\r(?=\n|\Z)", b"", content)
            details.append(f"{name} CRLF normalized")
        status, note, updated = probe(content, hunks, replay)
        if updated is not None:
            working[paths[0]] = updated
        results.append(status)
        if status != "clean":
            details.append(f"{name} {note or status}")
    if set(results) <= {"offset", "clean", "fuzz"}:
        # Never pass a partially applied patch on to a subsequent one.
        if replay:
            if sum(map(len, working.values())) > 64 * MIB:
                return "size-limit", "stack output limit"
            files.update(working)
        verdict = (
            "fuzz"
            if "fuzz" in results
            else "offset"
            if "offset" in results
            else "clean"
        )
    elif len(set(results)) == 1:
        verdict = results[0]
    else:
        verdict = "mixed"
    return verdict, ", ".join(details)


def resolve_stack(rows):
    """Prefer a complete replay under the default S over unrelated basenames."""
    if not any(row["status"] == "ambiguous" for row in rows):
        return
    winners = []
    for row in rows:
        hits = row["_hits"]
        if len(hits) != 1 or hits[0] is None:
            return
        winners.append(hits[0])
    if len({archive for archive, _, _ in winners}) == 1:
        for row, (archive, status, note) in zip(rows, winners):
            row.update(archive=archive, status=status, detail=note)


def audit(root, distdirs, packages=()):
    records = []
    copies = collections.defaultdict(set)
    package_files = collections.defaultdict(list)
    patches = {}
    seen = set()
    subdirs = {}
    default_roots = {}
    stacks = collections.defaultdict(list)
    # Group requests by archive digest to scan shared tarballs once.
    jobs = collections.defaultdict(list)
    for cpv, path, meta in inventory(root):
        if packages and cpv.cp not in packages:
            continue
        folder = path.parent / "files"
        if cpv.cp not in seen:
            seen.add(cpv.cp)
            for f in sorted(folder.rglob("*")):
                if f.is_file() and not f.is_symlink() and PATCH.search(f.name):
                    package_files[cpv.cp].append(str(f.relative_to(folder)))
                    data = read_patch(f)
                    digest = hashlib.sha256(data).hexdigest()
                    copies[digest].add(str(f.relative_to(root)))
                    patches[f] = (sections(data), provenance(data), digest)
        names = package_files[cpv.cp]
        if not names:
            continue
        text = path.read_text()
        refs = references(text, path.parent.name, cpv.version, names)
        subdirs[cpv.cp, cpv.version] = source_subdir(text)
        try:
            steps = list(_prepare_steps(text, path.parent.name, cpv.version, names))
        except ValueError:
            # Leave unsupported shell syntax to independent probes.
            steps = []
        selected = {step.name for step in steps}
        steps.extend(
            PatchStep(name, line) for name, line in refs.items() if name not in selected
        )
        available = dict(manifest(path.parent / "Manifest"))
        archives = sorted(
            {
                n
                for n, _ in sources(meta)
                if re.search(r"\.(?:tar(?:\.(?:gz|xz|bz2|zst))?|tgz|tbz2|zip|whl)$", n)
            }
        )
        # A Git checkout may have supplementary tarballs.
        # Their generic paths such as CMakeLists.txt do not represent the checkout.
        live = "live" in meta.get("PROPERTIES", "").split()
        if live:
            archives = []
        key = cpv.cp, cpv.version
        if len(archives) > 1 and not re.search(r"\bS\+?=", text):
            default_roots[key] = re.sub(r"-r\d+$", "", path.stem) + "/"
        for step in steps:
            f = folder / step.name
            row = {
                "package": cpv.cp,
                "version": cpv.version,
                "patch": f,
                "_step": step,
                "line": step.line,
                "status": "vcs" if live else "uncached" if archives else "no-tarball",
            }
            records.append(row)
            if step.ordered and key in default_roots:
                row["_hits"] = []
                stacks[key].append(row)
            for n in archives:
                if n not in available:
                    raise ValueError(f"Missing Manifest entry for {n}")
                jobs[n, available[n][0], tuple(sorted(available[n][1].items()))].append(
                    row
                )
    if set(packages) - seen:
        raise ValueError(f"Unknown packages {set(packages) - seen}")
    for (name, size, digests), rows in jobs.items():
        archive = next((d / name for d in distdirs if (d / name).is_file()), None)
        if not archive:
            continue
        wanted = collections.defaultdict(set)
        for row in rows:
            for names, _, _ in patches[row["patch"]][0]:
                for n in names:
                    wanted[PurePosixPath(n).name].add(n)
        if size > 256 * MIB:
            print(f"Skipping large archive {name}", file=sys.stderr)
            for row in rows:
                if row["status"] == "uncached":
                    row.update(status="size-limit", archive=name)
            continue
        try:
            result = verify(archive, (size, dict(digests)))
        except OSError as exc:
            print(f"Skipping {archive} {exc}", file=sys.stderr)
            for row in rows:
                if row["status"] in {"uncached", "target-unavailable"}:
                    row.update(status="unreadable", archive=name, detail=str(exc))
            continue
        if result != "verified":
            raise ValueError(f"{archive} {result}")
        try:
            files = targets_from(archive, wanted) if wanted else {}
        except (
            tarfile.TarError,
            zipfile.BadZipFile,
            RuntimeError,
            OSError,
            ValueError,
            EOFError,
        ) as e:
            print(f"Skipping {archive} {e}", file=sys.stderr)
            for row in rows:
                if row["status"] == "uncached":
                    row.update(status="archive-error", archive=name)
            continue
        # Jobs preserve ebuild and reference order. Isolate each version even
        # when several packages share an archive or apply identical patches.
        previous = None
        for row in rows:
            key = row["package"], row["version"]
            if key != previous:
                previous = key
                stack = files.copy()
                blocked = False
                expected = default_roots.get(key)
                has_root = expected and any(path.startswith(expected) for path in files)
            parts = patches[row["patch"]][0]
            selected = row["_step"].ordered
            replay = selected and not blocked
            roots = set()
            status, note = classify(
                parts,
                stack if replay else files,
                replay=replay,
                subdir=subdirs[key],
                normalize=row["_step"].normalize,
                roots=roots,
            )
            # A competing match, reverse application or fuzz in another
            # tree blocks a decision even if the default tree looks good.
            if (
                "_hits" in row
                and status not in {"target-unavailable", "unsupported"}
                and (has_root or status not in {"ambiguous", "no-match"})
            ):
                primary = (
                    replay and roots == {expected} and status in {"clean", "offset"}
                )
                row["_hits"].append((name, status, note) if primary else None)
            if selected:
                if blocked:
                    note = f"pristine after unresolved predecessor. {note}".strip()
                elif status not in {"clean", "offset", "fuzz"}:
                    blocked = True
            if row["status"] == "unreadable" and status in {
                "target-unavailable",
                "unsupported",
            }:
                continue
            if row["status"] in (
                "uncached",
                "unreadable",
                "target-unavailable",
                "archive-error",
                "size-limit",
            ):
                row.update(status=status, archive=name, detail=note)
            elif status not in ("target-unavailable", "unsupported"):
                row.update(
                    status="ambiguous",
                    archive=row["archive"] + ", " + name,
                    detail="multiple matching sources",
                )
    for rows in stacks.values():
        resolve_stack(rows)
    unreferenced = patches.keys() - {r["patch"] for r in records}
    for f in unreferenced:
        relative = f.relative_to(root)
        records.append(
            {
                "package": "/".join(relative.parts[:2]),
                "version": "",
                "patch": f,
                "status": "unresolved-reference",
            }
        )
    for row in records:
        f = row["patch"]
        row.pop("_step", None)
        row.pop("_hits", None)
        _, (state, links), digest = patches[f]
        relative = str(f.relative_to(root))
        row.update(
            patch=relative,
            declared_upstream=state,
            references=links,
            same_contents=" ".join(sorted(copies[digest] - {relative})),
        )
    return sorted(records, key=lambda r: (r["patch"], r["version"]))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument(
        "--distdir",
        type=Path,
        action="append",
        help="Repeat for additional local caches",
    )
    parser.add_argument("--fail-on-review", action="store_true")
    parser.add_argument("packages", nargs="*")
    args = parser.parse_args()
    rows = audit(
        args.root, args.distdir or [Path("/var/cache/distfiles")], args.packages
    )
    writer = csv.DictWriter(
        sys.stdout, fieldnames=FIELDS, delimiter="\t", lineterminator="\n"
    )
    writer.writeheader()
    writer.writerows(rows)
    counts = collections.Counter(r["status"] for r in rows)
    print(dict(counts), file=sys.stderr)
    return int(
        args.fail_on_review
        and bool(
            set(counts)
            & {
                "fuzz",
                "reverse-clean",
                "mixed",
                "no-match",
                "unreadable",
                "unresolved-reference",
            }
        )
    )


if __name__ == "__main__":
    sys.exit(main())
