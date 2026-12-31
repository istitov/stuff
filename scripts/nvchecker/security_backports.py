"""Credit fixes only for the reviewed source and the actual mitigation."""

import hashlib
import re
import sys
from pathlib import Path

from security_pins import revisionless, verified_source

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "qa"))
try:
    from patches import parse_ebuild, unconditional_patches
finally:
    sys.path.pop(0)


def digest(value, length):
    return (
        isinstance(value, str)
        and len(value) == length
        and bool(re.fullmatch("[0-9a-f]+", value))
    )


def version_sources(versions):
    if not isinstance(versions, dict) or not versions:
        return False
    for pv, source in versions.items():
        if not isinstance(pv, str) or not pv or revisionless(pv) != pv:
            return False
        if not isinstance(source, dict) or set(source) != {
            "distfile",
            "size",
            "blake2b",
            "sha512",
        }:
            return False
        if (
            not isinstance(source["distfile"], str)
            or not source["distfile"]
            or Path(source["distfile"]).name != source["distfile"]
            or type(source["size"]) is not int
            or source["size"] <= 0
            or not digest(source["blake2b"], 128)
            or not digest(source["sha512"], 128)
        ):
            return False
    return True


def validate_fixes(fixes):
    """Report malformed records without stopping the remaining OSV queries."""
    if not isinstance(fixes, list) or not fixes:
        return [], ["security_backports.json: expected a nonempty array"]
    valid, errors = [], []
    for index, fix in enumerate(fixes):
        label = f"security_backports.json[{index}]"
        if not isinstance(fix, dict):
            errors.append(f"{label}: expected a record")
            continue
        label += f" {fix.get('package')} {fix.get('ids', fix.get('id'))}"
        ids = fix.get("ids", [fix.get("id")])
        versions = fix.get("versions")
        patch = fix.get("patch")
        allowed = {
            "package",
            "versions",
            "commit",
            "ids",
            "id",
            "patch",
            "sha256",
            "disabled",
        }
        if (
            fix.keys() - allowed
            or not isinstance(fix.get("package"), str)
            or not re.fullmatch(r"[\w+-]+/[\w+][\w.+-]*", fix["package"])
            or ("id" in fix) == ("ids" in fix)
            or not isinstance(ids, list)
            or not ids
            or not all(isinstance(item, str) and item for item in ids)
            or not version_sources(versions)
            or ("commit" in fix and not digest(fix["commit"], 40))
        ):
            errors.append(f"{label}: invalid package, IDs, commit or versioned sources")
        elif "disabled" in fix:
            if (
                "patch" in fix
                or "sha256" in fix
                or "commit" not in fix
                or not re.fullmatch(r"-D\w+=OFF", str(fix["disabled"]))
            ):
                errors.append(f"{label}: invalid or ambiguous mitigation")
            else:
                valid.append(fix)
        elif (
            not isinstance(patch, str)
            or Path(patch).name != patch
            or not patch
            or not digest(fix.get("sha256"), 64)
        ):
            errors.append(f"{label}: invalid patch or digest")
        else:
            valid.append(fix)
    return valid, errors


def _is_cmake_override(node):
    return (
        node.type == "variable_assignment"
        and node.child_by_field_name("name").text.partition(b"[")[0] == b"MYCMAKEARGS"
    )


def _global_cmake_args(root):
    """Include global writes, even in conditionals or export declarations."""
    for node in root.named_children:
        if node.type == "function_definition":
            continue
        if _is_cmake_override(node):
            yield node
        else:
            yield from _global_cmake_args(node)


def cmake_disables(text, switch):
    """Require one literal unconditional option in the array consumed by CMake."""
    if not re.fullmatch(r"-D\w+=OFF", switch):
        return False
    root = parse_ebuild(text)
    functions = {}
    for node in root.named_children:
        if node.type == "function_definition":
            name = node.child_by_field_name("name").text
            if name in functions or name == b"cmake_src_configure":
                return False
            functions[name] = node.child_by_field_name("body")
    body = functions.pop(b"src_configure", None)
    if body is None:
        return False
    statements = [n for n in body.named_children if n.type != "comment"]
    if not statements or statements[-1].text != b"cmake_src_configure":
        return False
    literal = switch.encode()
    # CMake accepts both -DNAME=value and -D NAME=value.
    name = literal[2:].partition(b"=")[0]
    option = re.compile(rb"(?<!\w)(?:-D)?" + re.escape(name) + rb"\b")
    # cmake.eclass appends MYCMAKEARGS after the local mycmakeargs array.
    stack = [body, *_global_cmake_args(root)]
    occurrences = assignments = 0
    while stack:
        node = stack.pop()
        if node.type == "comment":
            continue
        if node.type == "unset_command" and b"mycmakeargs" in node.text:
            return False
        if node.type == "command_name":
            if node.text in (b"return", b"exit", b"src_configure"):
                return False
            # Bash helpers can change the caller's local mycmakeargs.
            if node.text in functions:
                stack.append(functions.pop(node.text))
        if node.type == "variable_assignment":
            if _is_cmake_override(node):
                # The eclass evaluates this value again. Dynamic arguments
                # could replace the switch without spelling its name here.
                value = node.child_by_field_name("value")
                if value and (
                    value.type == "concatenation" or re.search(rb"[$`\\]", value.text)
                ):
                    return False
            if node.text.startswith(b"mycmakeargs["):
                return False
            if node.text.startswith(b"mycmakeargs="):
                assignments += 1
        if node.named_child_count:
            stack.extend(node.named_children)
        else:
            occurrences += len(option.findall(node.text))
    if assignments != 1 or occurrences != 1:
        return False
    for statement in statements:
        if (
            statement.type != "declaration_command"
            or statement.children[0].text != b"local"
        ):
            continue
        for assignment in statement.named_children:
            if (
                assignment.type != "variable_assignment"
                or not assignment.text.startswith(b"mycmakeargs=")
            ):
                continue
            value = assignment.child_by_field_name("value")
            return (
                value is not None
                and value.type == "array"
                and any(
                    n.type == "word" and n.text == literal for n in value.named_children
                )
            )
    return False


def verify_fix(recipe, pvr, fix):
    """Return a diagnostic or None. Never evaluate shell code from the overlay."""
    try:
        if not verified_source(recipe, fix["versions"][revisionless(pvr)]):
            return "source no longer matches SRC_URI and Manifest"
        text = recipe.read_text()
        if "disabled" in fix:
            switch = fix["disabled"]
            if not cmake_disables(text, switch):
                return f"unverified CMake switch {switch}"
        else:
            directory = recipe.parent / "files"
            name = fix["patch"]
            patch = directory / name
            if patch.parent != directory or not patch.is_file():
                return f"missing patch {name}"
            if hashlib.sha256(patch.read_bytes()).hexdigest() != fix["sha256"]:
                return f"changed patch {name}"
            names = sorted(
                str(f.relative_to(directory))
                for f in directory.rglob("*")
                if f.is_file()
            )
            if name not in unconditional_patches(text, recipe.parent.name, pvr, names):
                return f"patch not unconditionally applied: {name}"
    except (OSError, ValueError, KeyError) as error:
        return str(error) or "unable to verify fix"
    return None


def identifiers(fix):
    return fix.get("ids") or [fix["id"]]


def backport_errors(root, packages, fixes):
    """Check all records even when an advisory is absent from the current feed."""
    fixes, errors = validate_fixes(fixes)
    for fix in fixes:
        package = fix["package"]
        label = f"{package} {','.join(identifiers(fix))}"
        for pv in fix["versions"]:
            matched = False
            for pvr, recipe in packages.get(package, ()):
                if revisionless(pvr) != pv:
                    continue
                matched = True
                if problem := verify_fix(recipe, pvr, fix):
                    errors.append(f"{label} {pvr}: {problem}")
            if not matched:
                errors.append(f"{label} {pv}: no matching ebuild")
    return errors


def reviewed_recipe(root, row, fix):
    if (
        row["package"] != fix["package"]
        or row["id"] not in identifiers(fix)
        or row.get("commit") != fix.get("commit")
        or revisionless(row["version"]) not in fix["versions"]
    ):
        return None
    folder = root / row["package"]
    recipe = folder / f"{folder.name}-{row['version']}.ebuild"
    if verify_fix(recipe, row["version"], fix) is None:
        return recipe
    return None


def backport(root, row, fixes):
    for fix in fixes:
        if "patch" in fix and reviewed_recipe(root, row, fix):
            return str(Path(row["package"]) / "files" / fix["patch"])
    return None


def disabled_feature(root, row, fixes):
    for fix in fixes:
        if "disabled" in fix and row.get("commit") and reviewed_recipe(root, row, fix):
            return fix["disabled"]
    return None
