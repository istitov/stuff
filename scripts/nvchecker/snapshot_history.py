"""Verify retained GitHub archive pins separately from upstream release tags."""

import json
import re
import subprocess

import tree_sitter_bash
from tree_sitter import Language, Parser

from tree_baseline import _released_ebuilds

PINS = {
    "dev-lang/tcc": "MY_COMMIT",
    "media-libs/jxrlib": "MY_COMMIT",
    "sci-libs/nexus": "COMMIT",
    "sci-ml/kineto": "CommitId",
    "dev-libs/pocketfft": "CommitId",
}
SHA = re.compile(r"[0-9a-f]{40}")


def supports(atom):
    return atom in PINS


def _release_nodes(node, pv, var):
    """Select the non-live arm, including TinyCC's explicit snapshot branch."""
    for child in node.named_children:
        if child.type in ("function_definition", "comment"):
            continue
        if child.type == "variable_assignment":
            yield child
        elif child.type == "if_statement" and b"SRC_URI" in child.text:
            condition = child.child_by_field_name("condition")
            if not condition or not re.fullmatch(rb"\[\[ \$\{PV\} ==? \*9999\* \]\]", condition.text):
                raise ValueError
            for arm in child.named_children:
                if arm.type == "elif_clause":
                    if arm.named_children[0].text != b"[[ ${PV} == *_p* ]]":
                        raise ValueError
                    if "_p" not in pv:
                        continue
                elif arm.type != "else_clause":
                    continue
                yield from _release_nodes(arm, pv, var)
                break
        elif re.search(rf"\b(?:unset\s+)?(?:SRC_URI|{var})\b", child.text.decode()):
            # A conditional override, export or unset needs manual review.
            raise ValueError


def _pin(recipe, pv, var, repo):
    """Only accept one literal commit used by the configured source archive."""
    tree = Parser(Language(tree_sitter_bash.language())).parse(recipe.read_bytes())
    if tree.root_node.has_error:
        raise ValueError
    values = {}
    for node in _release_nodes(tree.root_node, pv, var):
        name = node.child_by_field_name("name").text.decode()
        if name not in (var, "SRC_URI"):
            continue
        value = node.child_by_field_name("value")
        if not value or name in values or node.children[1].type != "=":
            raise ValueError
        text = value.text.decode()
        if value.type in ("string", "raw_string"):
            text = text[1:-1]
        if name == "SRC_URI":
            if var not in values or value.type == "raw_string" or "$(" in text or "`" in text:
                raise ValueError
            text = text.replace("${PN}", recipe.parent.name)
            expected = f"https://github.com/{repo}/archive/${{{var}}}.tar.gz"
            if text.split()[:1] != [expected] or text.count("https://github.com/") != 1:
                raise ValueError
        values[name] = text
    if "SRC_URI" not in values or not SHA.fullmatch(values[var]):
        raise ValueError
    return values[var]


def check(root, atom, conf, get):
    if not supports(atom):
        return []
    repo = conf.get("github")
    rows = []
    for pv, recipe in sorted(_released_ebuilds(root / atom, atom.split("/")[1])):
        try:
            if (
                conf.get("source") != "github"
                or conf.get("host", "github.com") != "github.com"
                or not isinstance(repo, str)
                or not re.fullmatch(r"[a-zA-Z0-9-]+/[a-zA-Z0-9_][a-zA-Z0-9_.-]*", repo)
            ):
                raise ValueError
            pin = _pin(recipe, pv, PINS[atom], repo)
        except ValueError:
            rows.append((atom, "unverified", pv, "", "no unique GitHub archive pin"))
            continue
        except OSError as exc:
            rows.append((atom, "failed", pv, "", type(exc).__name__))
            continue
        try:
            result = json.loads(get(f"https://api.github.com/repos/{repo}/commits/{pin}"))
            sha = result["sha"]
            if not isinstance(sha, str) or not SHA.fullmatch(sha):
                raise ValueError
        except (OSError, subprocess.SubprocessError, KeyError, ValueError, TypeError) as exc:
            rows.append((atom, "failed", pv, "", type(exc).__name__))
            continue
        if sha == pin:
            rows.append((atom, "verified", pv, "", f"GitHub snapshot {pin}"))
        else:
            rows.append((atom, "unverified", pv, "", "GitHub commit mismatch"))
    return rows
