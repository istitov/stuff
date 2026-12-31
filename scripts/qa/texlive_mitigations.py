"""Bind binextra's reviewed Java library replacements to both recipes and exact inputs."""

import hashlib

from inventory import sources, verify
from patches import parse_ebuild, unconditional_patches


def java_replacements(text):
    """Check the removal commands and class paths without executing the helper."""
    script = parse_ebuild(text)
    commands = set()
    required = {
        "arara/arara.jar": {
            "org/apache/logging/*",
            "META-INF/versions/*/org/apache/logging/*",
        },
        "latex2nemeth/latex2nemeth.jar": {"org/apache/commons/io/*"},
        "tlcockpit/tlcockpit.jar": {
            "com/fasterxml/*",
            "ch/qos/logback/*",
            "org/slf4j/*",
        },
    }
    for node in script.named_children:
        if (
            node.type == "function_definition"
            and node.child_by_field_name("name").text == b"binextra_classpath"
        ):
            body = node.child_by_field_name("body")
            if any(
                line.text.startswith(
                    b'( cd "${T}" && zip -qX "${jar}" META-INF/MANIFEST.MF ) || die'
                )
                for line in body.named_children
            ):
                commands.add("manifest")
        if node.type == "for_statement" and node.text.startswith(
            b'for lib in "${libs[@]}";'
        ):
            for line in node.child_by_field_name("body").named_children:
                for app in ("arara", "tlcockpit"):
                    if (
                        line.text
                        == b'cp "${DISTDIR}/${lib}" ' + app.encode() + b"/ || die"
                    ):
                        commands.add("copy:" + app)
        if node.type == "for_statement" and node.text.startswith(
            b"for app in latex2nemeth texplate;"
        ):
            body = node.child_by_field_name("body")
            if any(
                line.text.startswith(b'zip -qd "${app}/${app}.jar" ')
                and b"org/apache/commons/lang3/*" in line.text
                for line in body.named_children
            ):
                commands.add("commons-lang")
        if (
            node.type == "list"
            and node.children[1].type == "||"
            and node.children[-1].text == b"die"
        ):
            node = node.children[0]
        if node.type != "command":
            continue
        args = [
            arg.text.decode().strip("'")
            for arg in node.children_by_field_name("argument")
        ]
        command = node.child_by_field_name("name").text
        if command in (b"return", b"exit"):
            return False
        if (
            command == b"zip"
            and len(args) > 2
            and args[0] == "-qd"
            and args[1] in required
            and required[args[1]].issubset(args[2:])
        ):
            commands.add(args[1])
        if command == b"rm" and args == ["tlcockpit/tlcockpit-jdk8.jar"]:
            commands.add("jdk8")
        if command == b"binextra_classpath" and len(args) >= 2:
            commands.add("classpath:" + args[0])
    paths = {*required, "texplate/texplate.jar"}
    return {
        *required,
        "jdk8",
        "commons-lang",
        "manifest",
        "copy:arara",
        "copy:tlcockpit",
        *("classpath:" + app for app in paths),
    } <= commands


def applied(recipe, pins):
    """Require the reviewed PEF patch and an unconditional helper call in src_prepare."""
    files = recipe.parent / "files"
    name = pins["patch"]
    text = recipe.read_text()
    pn = recipe.parent.name
    pvr = recipe.stem.removeprefix(pn + "-")
    if name not in unconditional_patches(text, pn, pvr, [name]):
        return False
    if hashlib.sha256((files / name).read_bytes()).hexdigest() != pins["sha256"]:
        return False
    helper = pins["helper"]
    commands = [
        line.text.decode().replace("${PN}", pn)
        for node in parse_ebuild(text).named_children
        if node.type == "function_definition"
        and node.child_by_field_name("name").text == b"src_prepare"
        for line in node.child_by_field_name("body").named_children
        if line.type == "list"
    ]
    return (
        'source "${FILESDIR}/' + helper + '" || die' in commands
        and java_replacements((files / helper).read_text())
    )


def audit(offers, queries, pins, replay=None, pending=False, active=None):
    """Add reviewed replacement coordinates. On drift leave all source hits open."""
    errors, verified, kinds = [], set(), {}
    if not offers:
        errors.append("missing binextra release")
    for cpv, (path, meta, expected) in offers.items():
        try:
            if not applied(path, pins):
                errors.append(f"{cpv}: unverified Java replacements")
        except (ValueError, OSError) as exc:
            errors.append(f"{cpv}: {exc}")
        if not {"app-arch/zip", "app-arch/unzip"}.issubset(
            meta.get("BDEPEND", "").split()
        ):
            errors.append(f"{cpv}: missing ZIP tools")
        actual = [(n, u) for n, u in sources(meta) if n.endswith(".jar")]
        required = []
        for name, pin in pins["jars"].items():
            group, artifact = name.split(":")
            version = pin["version"]
            jar = f"{artifact}-{version}.jar"
            url = f"{pins['central']}/{group.replace('.', '/')}/{artifact}/{version}/{jar}"
            required.append((jar, url))
            if (
                (jar, url) not in actual
                or jar not in expected
                or expected[jar][0] != pin["size"]
                or expected[jar][1].get("BLAKE2B") != pin["blake2b"]
                or expected[jar][1].get("SHA512") != pin["sha512"]
                or (replay and verify(replay / jar, expected[jar]) != "verified")
            ):
                errors.append(f"{cpv}: unverified {jar}")
            key = ("Maven", name, version)
            kinds[key] = "replacement"
            queries[key].add((cpv, jar, "SRC_URI"))
        if sorted(actual) != sorted(required):
            errors.append(f"{cpv}: unexpected JAR sources")
        for name, version in pins["minimum"].items():
            package = name.split(":")[1].removesuffix("3")
            atom = f">=dev-java/{package}-{version}:0"
            if atom not in meta.get("RDEPEND", "").split():
                errors.append(f"{cpv}: missing {atom}")
            key = ("Maven", name, version)
            kinds[key] = "minimum"
            queries[key].add((cpv, atom, "RDEPEND"))
    for coordinate, path in pins["remove"].items():
        key = ("Maven", *coordinate.split("/"))
        coverage = {(cpv, raw) for cpv, _, raw in queries.get(key, ())}
        required = {(cpv, path) for cpv in offers if active is None or cpv in active}
        if pending and any(cpv == "last-reviewed" for cpv, _ in coverage):
            required.add(("last-reviewed", path))
        if not coverage or coverage != required:
            errors.append(f"Unexpected source coverage for {coordinate}")
        else:
            verified.add(key)
    return (set() if errors or pending else verified), kinds, sorted(set(errors))
