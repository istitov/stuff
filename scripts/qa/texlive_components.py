"""Inventory dev-texlive payloads using release-specific, pinned TLPDBs."""

import argparse
import csv
import gzip
import io
import json
import lzma
import re
import subprocess
import sys
import tempfile
from collections import Counter, defaultdict
from contextlib import ExitStack
from pathlib import Path

from inventory import inventory, manifest, sources, verify
from texlive import containers, packages
from texlive_identities import advisory_matches, git_members, launcher_scope, registry
from texlive_mitigations import audit
from texlive_snapshots import Snapshots, bind_indexes

HERE = Path(__file__).resolve().parent


def suffixes(words):
    return frozenset(words.split())


SCRIPT = suffixes(
    "awk bash bat cmd csh fish groovy js ksh lisp lmt lua luc mjs perl php pl ps1 py pyw pyz r rb sed sh sno tcl texlua tk tlu vbs wish zsh"
)
LIBRARY = suffixes("a class dll dylib jar jmod lib luac pm pyc pyo so wasm")
TEX = suffixes(
    "bbx bst cbx cfg cld clo cls dbx def dtx etx fd fmt fontspec ini ins lbx ldf ltx mf mkii mkiv mkli mklx mkvi mkxi mkxl mp mpiv mps mpxl pgf ptx sty tex tikz"
)
FONT = suffixes("afm ofm otf ovf pfa pfb pfm sfd t3 tfm ttc ttf vf woff woff2")
NATIVE = suffixes("com elf exe")
SOURCE = suffixes("c cc cpp cxx f f90 go h hpp hxx java pas rs w web")


def classify(path):
    """Report likely code by path, without claiming Unix mode or actual use."""
    name = path.rsplit("/", 1)[-1].lower()
    ext = name.rsplit(".", 1)[-1] if "." in name else ""
    if ext in FONT or ("/fonts/" in path and ext in ("enc", "map", "fea", "bin", "pl")):
        return "font-data"
    if ext == "lib" and "/tex/" in path:
        return "tex-input"
    if ext in NATIVE or path.startswith("bin/"):
        return "binary"
    if ext in LIBRARY or re.search(r"[.]so([.]\d+)+$", name):
        return "library"
    if ext in SCRIPT:
        return "script"
    if ext in TEX:
        return "tex-input"
    if ext in ("ps", "pro", "eps"):
        return "postscript"
    if ext in SOURCE:
        return "source-code"
    if (
        ("/scripts/" in path or "/bin/" in path)
        and not ext
        and name != "licence"
        and not name.startswith(("readme", "license", "copying"))
    ):
        return "script-candidate"
    return "data-or-other"


def literal(text, variable):
    if not re.search(rf"^{variable}\b", text, re.MULTILINE):
        return []
    value = re.findall(rf'^{variable}="([^"$`]+)"', text, re.MULTILINE)
    if len(value) != 1:
        raise ValueError(f"{variable} needs review")
    return value[0].split()


def launchers(text):
    """Follow dobin_texmf_scripts and BINLINKS without evaluating shell code."""
    preserve = literal(text, "TEXLIVE_SCRIPTS_W_FILE_EXT")
    result = {}
    for path in literal(text, "TEXLIVE_MODULE_BINSCRIPTS"):
        name = path.rsplit("/", 1)[-1].lower()
        command = name if name in preserve else name.rsplit(".", 1)[0]
        result[path] = [command]
    for pair in literal(text, "TEXLIVE_MODULE_BINLINKS"):
        target, link = pair.split(":")
        found = [names for names in result.values() if target in names]
        if len(found) != 1:
            raise ValueError(f"Unresolved bin link {pair}")
        found[0].append(link)
    return result


def release(cpv, text):
    snapshot = re.search(r"^TEXLIVE_TLNET_SNAPSHOT=([0-9-]+)$", text, re.MULTILINE)
    year = cpv.version.partition("_")[0]
    if snapshot and snapshot[1].startswith(year + "-"):
        return snapshot[1]
    if re.fullmatch(r"20\d\d", year) and not re.search(
        r"^TEXLIVE_TLNET_SNAPSHOT\b", text, re.MULTILINE
    ):
        return f"{year}-final"
    raise ValueError(f"{cpv}: review release index")


def inputs(root, offers, snapshots=None):
    references = defaultdict(lambda: defaultdict(set))
    commands = {}
    for cpv, path, meta in inventory(root):
        if not str(cpv).startswith("dev-texlive/"):
            continue
        text = path.read_text()
        date = release(cpv, text)
        commands[str(cpv)] = launchers(text)
        refs = {name for name, uri in sources(meta)}
        if not refs:
            raise ValueError(f"{cpv}: no sources")
        rows = list(manifest(path.parent / "Manifest"))
        expected = dict(rows)
        if len(expected) != len(rows):
            raise ValueError(f"{cpv}: duplicate DIST entry")
        if cpv.cp == "dev-texlive/texlive-binextra":
            offers[str(cpv)] = path, meta, expected
            refs = {n for n in refs if not n.endswith(".jar")}
        if snapshots is not None:
            snapshots.add(date, cpv, refs, expected)
        for archive in refs:
            size, hashes = expected[archive]
            references[date][archive, size, hashes["SHA512"]].add(str(cpv))
    if not commands:
        raise ValueError("No dev-texlive collections")
    return references, commands


def load_index(label, indexes, cache, fetch):
    if label not in indexes:
        raise ValueError(f"Unreviewed TLPDB snapshot {label}")
    pin = indexes[label]
    path = cache / f"{label}.tlpdb.xz"
    if not path.exists() and fetch:
        cache.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=cache) as tmp:
            local = Path(tmp) / path.name
            cmd = [
                "curl",
                "-q",
                "--proto",
                "=https",
                "-fsSL",
                "--retry",
                "2",
                "--max-time",
                "120",
                "-o",
                str(local),
                pin["url"],
            ]
            if subprocess.run(cmd, capture_output=True, check=False).returncode:
                raise ValueError(f"Unable to fetch {path.name}")
            if verify(local, pin["tlpdb"]) != "verified":
                raise ValueError(f"Changed TLPDB {label}")
            local.replace(path)
    if verify(path, pin["tlpdb"]) != "verified":
        raise ValueError(f"Missing or changed TLPDB {label}")
    return path


def matched(stream, refs):
    seen = set()
    for rec in packages(stream):
        for key in containers(rec):
            if key not in refs:
                continue
            if key in seen:
                raise ValueError(f"Duplicate TLPDB record {key[0]}")
            seen.add(key)
            stem = key[0].removeprefix(rec["name"])
            if stem.startswith(".doc."):
                part, paths = "doc", rec.get("docfiles", [])
            elif stem.startswith(".source."):
                part, paths = "source", rec.get("srcfiles", [])
            else:
                part = "run"
                paths = rec.get("runfiles", []) + rec.get("binfiles", [])
            for cpv in sorted(refs[key]):
                yield cpv, key, rec, part, paths
    missing = refs.keys() - seen
    if missing:
        raise ValueError(
            f"{len(missing)} unmatched containers including {min(missing)[0]}"
        )


def tsv(stack, dest, name, columns):
    path = dest / ("texlive-" + name + ".tsv")
    stream = stack.enter_context(path.open("w", encoding="utf-8", newline=""))
    writer = csv.writer(stream, delimiter="\t", lineterminator="\n")
    writer.writerow(columns.split())
    return writer.writerow


def check_coverage(refs, commands, indexes):
    for date, pin in indexes.items():
        by_archive = refs.get(date, {})
        cpvs = {cpv for entries in by_archive.values() for cpv in entries}
        observed = {
            "collections": len(cpvs),
            "references": sum(len(entries) for entries in by_archive.values()),
            "bin_targets": sum(len(commands[cpv]) for cpv in cpvs),
        }
        for kind, n in observed.items():
            if n < pin[kind]:
                raise ValueError(
                    f"{date}: {kind} coverage fell from {pin[kind]} to {n}"
                )


def collect(
    root,
    dest,
    cache,
    fetch,
    identities,
    indexes,
    offers=None,
    groups=(),
    replay=None,
    prepared=None,
):
    refs, commands = prepared or inputs(root, {} if offers is None else offers)
    check_coverage(refs, commands, indexes)
    pending = {(cpv, path) for cpv, paths in commands.items() for path in paths}
    unmatched = set(identities)
    by_container = defaultdict(list)
    for group in groups:
        by_container[group["archive"], group["sha512"]].append(group)
    verified = {}
    stats = defaultdict(Counter)
    totals = Counter()
    unique = set()
    members = set()
    unresolved_members = set()
    unresolved_bin_targets = 0
    queries = defaultdict(set)
    with ExitStack() as stack:
        components = tsv(
            stack,
            dest,
            "components",
            "cpv index archive size sha512 module revision part ctan catalogue_version files classes identities",
        )
        queue = []
        executables = tsv(
            stack,
            dest,
            "executables",
            "priority cpv archive part path class bin_names identities module revision ctan catalogue_version",
        )
        fields = (
            "containers files bin_targets runtime_candidates unresolved_runtime_candidates "
            "libraries tex_inputs font_data mapped_files unlisted_containers"
        )
        collections = tsv(stack, dest, "collections", "cpv " + fields)
        target = dest / "texlive-files.tsv.gz"
        files = csv.writer(
            stack.enter_context(
                io.TextIOWrapper(
                    gzip.GzipFile(target, "wb", mtime=0), encoding="utf-8", newline=""
                )
            ),
            delimiter="\t",
            lineterminator="\n",
        )
        files.writerow(["cpv", "archive", "part", "path", "class"])
        for label in sorted(refs):
            path = load_index(label, indexes, cache, fetch)
            with lzma.open(path, "rt", encoding="utf8") as stream:
                for cpv, key, rec, part, paths in matched(stream, refs[label]):
                    arc, _, sha = key
                    if (arc, sha) in by_container:
                        verified[arc, sha] = git_members(
                            by_container.pop((arc, sha)), paths, replay
                        )
                    git = verified.get((arc, sha), {})
                    unique.add(key)
                    members.add((rec["name"], rec["revision"]))
                    counts = stats[cpv]
                    if not paths:
                        counts["unlisted_containers"] += 1
                    counts["containers"] += 1
                    counts["files"] += len(paths)
                    kinds = Counter()
                    covered = set()
                    for raw in paths:
                        kind = classify(raw)
                        kinds[kind] += 1
                        files.writerow((cpv, arc, part, raw, kind))
                        normalized = re.sub("^RELOC/", "texmf-dist/", raw)
                        names = (
                            commands[cpv].get(normalized, []) if part == "run" else []
                        )
                        if names:
                            pending.remove((cpv, normalized))
                            counts["bin_targets"] += 1
                        pin = (arc, sha, raw)
                        linked = identities.get(pin, []) + git.get(raw, [])
                        unmatched.discard(pin)
                        labels = []
                        for coord in linked:
                            queries[coord].add((cpv, arc, raw))
                            labels.append("/".join(coord))
                        if linked:
                            counts["mapped_files"] += 1
                            covered.update(labels)
                        if kind == "tex-input":
                            counts["tex_inputs"] += 1
                        if kind == "font-data":
                            counts["font_data"] += 1
                        if kind == "library":
                            counts["libraries"] += 1
                        if not names and kind not in (
                            "binary",
                            "library",
                            "script",
                            "script-candidate",
                        ):
                            continue
                        priority = 1 if names or kind in ("binary", "library") else 2
                        if part != "run":
                            priority = 3
                        else:
                            counts["runtime_candidates"] += 1
                            if not linked:
                                counts["unresolved_runtime_candidates"] += 1
                                unresolved_members.add(pin)
                                if names:
                                    unresolved_bin_targets += 1
                        queue.append(
                            (
                                priority,
                                cpv,
                                arc,
                                part,
                                raw,
                                kind,
                                ",".join(names),
                                ",".join(labels) or "unresolved",
                                rec["name"],
                                rec["revision"],
                                rec.get("catalogue-ctan", ""),
                                rec.get("catalogue-version", ""),
                            )
                        )
                    classes = ",".join(f"{k}={n}" for k, n in sorted(kinds.items()))
                    components(
                        (
                            cpv,
                            label,
                            *key,
                            rec["name"],
                            rec["revision"],
                            part,
                            rec.get("catalogue-ctan", ""),
                            rec.get("catalogue-version", ""),
                            len(paths),
                            classes,
                            ",".join(sorted(covered)),
                        )
                    )
        # Put the unresolved command and library files at the front of the queue.
        for row in sorted(
            queue, key=lambda x: (x[0], x[7] != "unresolved", x[2], x[4], x[1])
        ):
            executables(row)
        for cpv, counts in sorted(stats.items()):
            totals.update(counts)
            collections((cpv, *(counts[k] for k in fields.split())))
    if pending:
        raise ValueError(f"Unmatched BINSCRIPTS entries: {sorted(pending)[:3]}")
    if unmatched:
        raise ValueError(f"Stale reviewed identity for {min(unmatched)[0]}")
    if by_container:
        raise ValueError(f"Stale Git sources for {min(by_container)[0]}")
    return queries, dict(
        collections=len(stats),
        distinct_archives=len(unique),
        module_revisions=len(members),
        distinct_unresolved_runtime_members=len(unresolved_members),
        unresolved_bin_targets=unresolved_bin_targets,
        **totals,
    )


def review(
    queries, dest, baseline, online, mitigated=(), kinds=None, pending=(), outside=()
):
    """Emit every identity and finding, including the open review queue."""
    kinds = kinds or {}
    known = set(baseline)
    missing = known - {"/".join(key) for key in queries}
    if missing:
        raise ValueError(f"Lost OSV coverage for {min(missing)}")
    seen, new = set(), set()
    resolved = missing_hits = pending_hits = out_of_scope = 0
    with ExitStack() as stack:
        emit = tsv(
            stack,
            dest,
            "advisories",
            "ecosystem name version status advisory collections archives paths origin",
        )
        results = (
            advisory_matches(queries) if online else ((q, []) for q in sorted(queries))
        )
        for key, hits in results:
            sources_for_key = queries[key]
            related = [
                ",".join(sorted({entry[i] for entry in sources_for_key}))
                for i in range(3)
            ]
            related.append(kinds.get(key, "source"))
            known_hits = set(baseline.get("/".join(key), []))
            if not hits:
                emit((*key, "no-match" if online else "not-queried", "", *related))
            for identifier in hits:
                seen.add((key, identifier))
                status = "open"
                if identifier not in known_hits:
                    status = "new"
                    new.add((key, identifier))
                elif (key, identifier) in outside:
                    status = "outside-component"
                    out_of_scope += 1
                elif key in mitigated:
                    status = "mitigated"
                    resolved += 1
                elif key in pending:
                    status = "pending-snapshot"
                    pending_hits += 1
                emit((*key, status, identifier, *related))
            if online:
                for identifier in sorted(known_hits - set(hits)):
                    missing_hits += 1
                    emit((*key, "no-longer-returned", identifier, *related))
    return {
        "queried": online,
        "identities": len(queries),
        "advisory_pairs": len(seen),
        "distinct_advisories": len({i for k, i in seen}),
        "source_pairs": sum(key not in kinds for key, _ in seen),
        "mitigated_pairs": resolved,
        "outside_component_pairs": out_of_scope,
        "open_pairs": len(seen) - resolved - out_of_scope,
        "pending_pairs": pending_hits,
        "missing_pairs": missing_hits,
        "new_pairs": len(new),
    }


def read(name):
    data = json.loads((HERE / f"texlive_{name}.json").read_text())
    return bind_indexes(data) if name == "indexes" else data


def previous_queries(identities, groups, deferred):
    """Track the last known identities for deferred releases without crediting new files."""
    queries = defaultdict(set)
    for (archive, _, path), keys in identities.items():
        if archive not in deferred:
            continue
        for key in keys:
            queries[key].add(("last-reviewed", archive, path))
    for group in groups:
        if group["archive"] not in deferred:
            continue
        key = ("GIT", group["repository"], group["commit"])
        queries[key].add(("last-reviewed", group["archive"], ""))
    return queries


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path("."))
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument(
        "--index-dir", type=Path, help="directory containing LABEL.tlpdb.xz"
    )
    parser.add_argument(
        "--fetch", action="store_true", help="download missing pinned indexes"
    )
    parser.add_argument(
        "--replay",
        type=Path,
        help="recheck local TeX archive members and Maven artifacts",
    )
    parser.add_argument(
        "--advisories", action="store_true", help="check the public OSV service"
    )
    parser.add_argument(
        "--snapshot-issue",
        action="store_true",
        help="report new snapshots in texlive-summary.json without failing on drift alone",
    )
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    identities = registry(read("sources"), read("maven"), args.replay)
    cache = args.index_dir or args.output / "texlive-indexes"
    offers = {}
    snapshots = Snapshots()
    indexes = read("indexes")
    groups = read("git")
    prepared = inputs(args.root, offers, snapshots)
    drift = snapshots.review(indexes)
    if drift:
        # The issue step must still see drift if an independent check fails.
        (args.output / "texlive-summary.json").write_text(
            json.dumps({"snapshot_drift": drift, "inventory": "incomplete"}) + "\n"
        )
    current, limits, live, deferred = snapshots.partition(indexes, prepared)
    # A shared archive must still match each active release that carries it.
    skip = deferred - live
    queries, summary = collect(
        args.root,
        args.output,
        cache,
        args.fetch,
        {k: v for k, v in identities.items() if k[0] not in skip},
        limits,
        groups=[g for g in groups if g["archive"] not in skip],
        replay=args.replay,
        prepared=current,
    )
    if drift:
        for key, entries in previous_queries(identities, groups, deferred).items():
            queries[key].update(entries)
        summary["inventory"] = "partial" if limits else "last-reviewed"
    else:
        summary["inventory"] = "current"
    summary["snapshot_drift"] = drift
    pins = read("mitigations")
    mitigated, kinds, failures = audit(
        offers,
        queries,
        pins,
        args.replay,
        pending=bool(drift),
        active=current[1].keys(),
    )
    pending = (
        {("Maven", *item.split("/")) for item in pins["remove"]} if drift else set()
    )
    # Deferred archives only supply the last reviewed identities. Keep
    # their known matches pending until the new members are verified.
    pending.update(
        key for key, entries in queries.items()
        if any(cpv == "last-reviewed" for cpv, _, _ in entries)
        and key[:2] == ("GIT", "TeX-Live/texlive-source")
    )
    summary.update(
        review(
            queries,
            args.output,
            read("review"),
            args.advisories,
            mitigated,
            kinds,
            pending,
            outside=launcher_scope(groups, queries),
        )
    )
    summary["unverified_mitigations"] = failures
    summary["replayed"] = bool(args.replay and not drift)
    (args.output / "texlive-summary.json").write_text(
        json.dumps(summary, indent=2) + "\n"
    )
    print(json.dumps(summary))
    return int(
        bool(
            (drift and not args.snapshot_issue)
            or failures
            or summary["open_pairs"] > summary["pending_pairs"]
            or summary["new_pairs"]
            or summary["missing_pairs"]
        )
    )


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, KeyError, subprocess.SubprocessError) as error:
        print(f"TeX Live inventory failed: {error}", file=sys.stderr)
        sys.exit(1)
