"""Read exact release spellings from MetaCPAN and perl-module recipes."""

import json
import re
from pathlib import Path

VERSION = re.compile(r"v?[0-9]+(?:\.[0-9]+)*")


def versions(name, get):
    """Include BackPAN history. A partial response cannot establish absence."""
    if not re.fullmatch(r"[A-Za-z0-9_]+(?:-[A-Za-z0-9_]+)*", name):
        raise ValueError("invalid CPAN distribution")
    url = (
        "https://fastapi.metacpan.org/v1/release/_search"
        f"?q=distribution:{name}&size=500"
        "&_source=version,maturity,distribution,status,authorized,version_numified"
    )
    data = json.loads(get(url))
    if not isinstance(data, dict) or "error" in data or data.get("timed_out", False) is not False:
        raise ValueError("invalid or timed-out MetaCPAN response")
    shards = data.get("_shards", {})
    hits = data.get("hits")
    if not isinstance(hits, dict) or not isinstance(shards, dict) or shards.get("failed", 0) != 0:
        raise ValueError("incomplete MetaCPAN search")
    rows, total = hits.get("hits"), hits.get("total")
    if isinstance(total, dict):
        total = total.get("value") if total.get("relation") == "eq" else None
    if type(total) is not int or not isinstance(rows, list) or not 0 < total == len(rows) <= 500:
        raise ValueError("empty or incomplete MetaCPAN history")
    result = set()
    for row in rows:
        entry = row.get("_source") if isinstance(row, dict) else None
        if not isinstance(entry, dict) or entry.get("distribution") != name:
            raise ValueError("unexpected MetaCPAN distribution")
        version = entry.get("version")
        if (
            type(entry.get("authorized")) is not bool
            or entry.get("maturity") not in ("released", "developer")
            or not isinstance(version, str) or not version.strip()
        ):
            raise ValueError("malformed MetaCPAN release")
        if not entry["authorized"] or entry["maturity"] == "developer" or "_" in version:
            continue
        if not VERSION.fullmatch(version):
            raise ValueError("unsupported stable CPAN version")
        result.add(version)
    if not result:
        raise ValueError("no authorized stable CPAN releases")
    return result


def identity(path, pv):
    """Accept one unconditional DIST_VERSION assignment without running Bash."""
    import tree_sitter_bash
    from tree_sitter import Language, Parser, Query, QueryCursor

    bash = Language(tree_sitter_bash.language())
    try:
        root = Parser(bash).parse(Path(path).read_bytes()).root_node
    except OSError:
        return None
    query = Query(bash, '(variable_assignment name: (variable_name) @n (#eq? @n "DIST_VERSION")) @v')
    matches = QueryCursor(query).captures(root).get("v", [])
    if root.has_error or len(matches) != 1 or matches[0].parent != root:
        return None
    value = matches[0].text.decode(errors="replace").removeprefix("DIST_VERSION=")
    if value in ('${PV}', '"${PV}"'):
        value = re.sub(r"-r[0-9]+$", "", pv)
    elif len(value) >= 2 and value[0] == value[-1] and value[0] in "'\"":
        value = value[1:-1]
    return value if VERSION.fullmatch(value) else None
