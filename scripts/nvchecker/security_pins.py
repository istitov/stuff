"""Verify reviewed upstream distfiles without executing the ebuild."""

import re
import sys
from pathlib import Path

from portage.dep import use_reduce
from portage.exception import InvalidDependString


def revisionless(version):
    return re.sub(r"-r[0-9]+$", "", version)


def source_record(recipe, distfile):
    """Read one unambiguous DIST entry. Both overlay digests are mandatory."""
    if not distfile or Path(distfile).name != distfile or distfile in (".", ".."):
        raise ValueError(f"Invalid DIST filename {distfile!r}")
    lines = recipe.with_name("Manifest").read_text().splitlines()
    matches = [
        fields for line in lines if (fields := line.split())[:2] == ["DIST", distfile]
    ]
    if len(matches) != 1 or len(matches[0]) < 7:
        raise ValueError(f"Expected one DIST entry for {distfile}")
    _, _, size, *pairs = matches[0]
    hashes = dict(zip(pairs[::2], pairs[1::2], strict=True))
    if (
        not re.fullmatch(r"[1-9][0-9]*", size)
        or len(hashes) != len(pairs) // 2
        or not all(
            re.fullmatch("[0-9a-f]{128}", hashes.get(k, ""))
            for k in ("BLAKE2B", "SHA512")
        )
    ):
        raise ValueError(f"Invalid DIST metadata for {distfile}")
    return {
        "distfile": distfile,
        "size": int(size),
        "blake2b": hashes["BLAKE2B"],
        "sha512": hashes["SHA512"],
    }


def _assignments(tree):
    """Select global assignments and the explicit non-live else branch."""
    for node in tree.named_children:
        if node.type == "variable_assignment":
            yield node
        elif (
            node.type == "if_statement"
            and (condition := node.child_by_field_name("condition"))
            and condition.text.split() == b"[[ ${PV} == *9999* ]]".split()
        ):
            for clause in node.named_children:
                if clause.type == "else_clause":
                    yield from _assignments(clause)
        elif node.type not in ("function_definition", "comment") and re.search(
            rb"\b(?:unset\s+SRC_URI\b|SRC_URI\+?=)", node.text
        ):
            raise ValueError("unsupported conditional SRC_URI assignment")


def _expand(text, env):
    """Only expand the operators needed by the reviewed source declarations."""
    if text.startswith("'"):
        return text[1:-1]
    text = text.strip('"').replace("\\\n", "")
    text = text.replace(
        "$(ver_cut 1)$(ver_cut 2)$(ver_cut 3)",
        env["PV"].partition("_")[0].replace(".", ""),
    )
    text = re.sub(
        r'\$\(pypi_sdist_url "(\$\{MY_?PN\})" "\$\{PV\}" \.zip\)',
        r"pypi://sdist/\1-${PV}.zip",
        text,
    )
    # A documentation URL can contain a ver_cut not used for a DIST name.
    text = re.sub(r"\$\(ver_cut [0-9-]+(?: \$\{DOC_PV\})?\)", "unknown", text)

    def substitute(match):
        key = match[1]
        if part := re.fullmatch(r"MY_DATE:(\d+):(\d+)", key):
            start, length = map(int, part.groups())
            return env.get("MY_DATE", "")[start : start + length]
        return env.get(key, match[0])

    return re.sub(r"\$\{([^{}]+)\}", substitute, text)


def _distfiles(recipe):
    """Read unconditional SRC_URI targets without requiring the md5-cache."""
    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "qa"))
    try:
        from patches import parse_ebuild
    finally:
        sys.path.pop(0)
    pn = recipe.parent.name
    pvr = recipe.stem.removeprefix(pn + "-")
    pv = revisionless(pvr)
    env = {
        "PN": pn,
        "PV": pv,
        "P": f"{pn}-{pv}",
        "PVR": pvr,
        "PF": recipe.stem,
        "PV#*_p": pv.partition("_p")[2],
        "PV%_p*": pv.rpartition("_p")[0],
        "PV/_p/.post": pv.replace("_p", ".post", 1),
        "PN/-python2/": pn.replace("-python2", "", 1),
    }
    for node in _assignments(parse_ebuild(recipe.read_text())):
        name = node.child_by_field_name("name").text.decode()
        value = node.child_by_field_name("value")
        text = _expand(value.text.decode(), env) if value else ""
        if node.children[1].type == "+=":
            text = env.get(name, "") + text
        env[name] = text
    # TeX's eclass fills an otherwise empty optional documentation group.
    uri = re.sub(r"\bdoc\?\s+\(\s+\)", "", env.get("SRC_URI", ""))
    if "$(" in uri or "`" in uri:
        raise ValueError("dynamic source declaration")
    words = use_reduce(uri, matchnone=True, flat=True, is_src_uri=True, eapi="8")
    for pos, word in enumerate(words):
        if "://" in word:
            if words[pos + 1 : pos + 2] == ["->"]:
                yield words[pos + 2]
            else:
                yield word.rsplit("/", 1)[-1]


def verified_source(recipe, record):
    try:
        name = record["distfile"]
        expected = source_record(recipe, name)
        return (
            type(record.get("size")) is int
            and all(record.get(k) == v for k, v in expected.items())
            and name in _distfiles(recipe)
        )
    except (OSError, KeyError, TypeError, ValueError, InvalidDependString):
        return False
