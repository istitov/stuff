"""Reviewed per-file TeX Live mappings and Maven class verification."""

import hashlib
import io
import re
import tarfile
import zipfile
from collections import defaultdict
from pathlib import Path


def checked(data, digest, algorithm="sha256"):
    if hashlib.new(algorithm, data).hexdigest() != digest:
        raise ValueError(f"{algorithm} mismatch")
    return data


def payloads(directory, archive, digest, names):
    """Verify one container and read only regular files in its reviewed set."""
    data = checked((directory / archive).read_bytes(), digest, "sha512")
    wanted = {name.removeprefix("RELOC/"): name for name in names}
    if not wanted or len(wanted) != len(names):
        raise ValueError(f"{archive}: empty or ambiguous member set")
    seen = set()
    with tarfile.open(fileobj=io.BytesIO(data), mode="r|xz") as tar:
        for member in tar:
            if member.name not in wanted:
                continue
            if not member.isfile() or member.name in seen:
                raise ValueError(f"{archive}: expected one regular file {member.name}")
            seen.add(member.name)
            yield wanted[member.name], tar.extractfile(member).read()
    if seen != wanted.keys():
        raise ValueError(f"{archive}: missing reviewed files")


def payload(directory, archive, digest, name, sha256):
    ((_, data),) = payloads(directory, archive, digest, [name])
    return checked(data, sha256)


def fingerprint(lines):
    return hashlib.sha256("\n".join(sorted(lines)).encode()).hexdigest()


def git_paths(pin, paths):
    """Select the same reviewed TLPDB paths during generation and replay."""
    archive = pin["archive"]
    if not pin["evidence"].strip() or not re.fullmatch("[a-f0-9]{40}", pin["commit"]):
        raise ValueError(f"{archive}: incomplete Git evidence")
    if "suffixes" in pin:
        names = [
            p
            for p in paths
            if p.endswith(tuple(pin["suffixes"])) and p not in pin["exclude"]
        ]
    else:
        names = pin["paths"]
    if not names or len(set(names)) != len(names) or not set(names).issubset(paths):
        raise ValueError(f"{archive}: reviewed Git members changed")
    return names


def git_contents(directory, pin, names):
    members = payloads(directory, pin["archive"], pin["sha512"], names)
    return fingerprint(
        f"{hashlib.sha256(data).hexdigest()}  {name}" for name, data in members
    )


def git_members(pins, paths, directory=None):
    """Match only the reviewed paths, even when a container has multiple origins."""
    result = defaultdict(list)
    for pin in pins:
        archive = pin["archive"]
        names = git_paths(pin, paths)
        if fingerprint(names) != pin["paths_sha256"] or not re.fullmatch(
            "[a-f0-9]{64}", pin["contents_sha256"]
        ):
            raise ValueError(f"{archive}: reviewed Git members changed")
        if directory and git_contents(directory, pin, names) != pin["contents_sha256"]:
            raise ValueError(f"{archive}: Git member digest mismatch")
        for name in names:
            result[name].append(("GIT", pin["repository"], pin["commit"]))
    return result


def compare_classes(bundle, upstream, name, version, expected, namespace=None):
    """Match the base classes, excluding multi-release variants and descriptors."""
    group, artifact = name.split(":")
    prop = f"META-INF/maven/{group}/{artifact}/pom.properties"
    if namespace is None or prop in bundle.namelist():
        props = dict(
            line.split("=", 1)
            for line in bundle.read(prop).decode("latin1").splitlines()
            if "=" in line and not line.startswith("#")
        )
        if [props.get(k) for k in ("groupId", "artifactId", "version")] != [
            group,
            artifact,
            version,
        ]:
            raise ValueError(f"{name}: inconsistent pom.properties")
    classes = [
        f
        for f in upstream.namelist()
        if f.endswith(".class")
        and not f.startswith("META-INF/")
        and f != "module-info.class"
    ]
    if not classes or len(classes) != expected or len(set(classes)) != expected:
        raise ValueError(f"{name}: wrong base class count")
    if namespace is not None:
        # Older JARs can predate Maven metadata. Require the complete namespace
        # and a byte match for every class in the pinned upstream artifact.
        embedded = [
            p
            for p in bundle.namelist()
            if p.startswith(namespace) and p.endswith(".class")
        ]
        if not namespace.endswith("/") or sorted(embedded) != sorted(classes):
            raise ValueError(f"{name}: inconsistent class namespace")
    for path in classes:
        if bundle.read(path) != upstream.read(path):
            raise ValueError(f"{name}: class mismatch for {path}")


def replay_jar(data, deps, directory):
    with zipfile.ZipFile(io.BytesIO(data)) as jar:
        for name, dep in deps.items():
            artifact = name.split(":")[1]
            filename = f"{artifact}-{dep['version']}.jar"
            raw = checked((directory / filename).read_bytes(), dep["sha256"])
            with zipfile.ZipFile(io.BytesIO(raw)) as upstream:
                compare_classes(
                    jar,
                    upstream,
                    name,
                    dep["version"],
                    dep["classes"],
                    dep.get("namespace"),
                )


def registry(scripts, jars, directory=None):
    """Bind every reviewed coordinate to the exact container and TLPDB path."""
    result = defaultdict(list)
    for entry in scripts:
        if entry["ecosystem"] not in ("PyPI", "GIT") or not entry["evidence"].strip():
            raise ValueError("Missing reviewed script evidence")
        if entry["ecosystem"] == "GIT" and not re.fullmatch(
            "[a-f0-9]{40}", entry["version"]
        ):
            raise ValueError("A Git identity needs a full commit")
        archive, digest, path = entry["archive"], entry["sha512"], entry["path"]
        if not re.fullmatch("[0-9a-f]{64}", entry["sha256"]):
            raise ValueError(f"Bad script digest for {archive}")
        if directory:
            payload(directory, archive, digest, path, entry["sha256"])
        result[archive, digest, path].append(
            (entry["ecosystem"], entry["name"], entry["version"])
        )
    for jar in jars:
        deps = jar["dependencies"]
        if (
            not deps
            or not jar["archives"]
            or not re.fullmatch("[0-9a-f]{64}", jar["sha256"])
        ):
            raise ValueError("Missing Maven mapping evidence")
        for archive, digest in jar["archives"].items():
            for name, dep in deps.items():
                if dep["classes"] <= 0 or not re.fullmatch(
                    "[0-9a-f]{64}", dep["sha256"]
                ):
                    raise ValueError(f"Bad Maven evidence for {name}")
                result[archive, digest, jar["path"]].append(
                    ("Maven", name, dep["version"])
                )
            if directory:
                data = payload(directory, archive, digest, jar["path"], jar["sha256"])
                replay_jar(data, deps, directory)
    if not result:
        raise ValueError("Missing reviewed identities")
    return result


def query_batch(queries):
    # Use the same anonymous, batched public OSV client as the ebuild auditor.
    import sys

    sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "nvchecker"))
    from security_audit import query_batch as lookup

    return lookup(queries)


def advisory_matches(queries, lookup=query_batch):
    keys = sorted(queries)
    for i in range(0, len(keys), 100):
        batch = keys[i : i + 100]
        request = [
            {"commit": v}
            if eco == "GIT"
            else {"package": {"ecosystem": eco, "name": name}, "version": v}
            for eco, name, v in batch
        ]
        results = lookup(request)
        for key, result in zip(batch, results, strict=True):
            if "error" in result or result.get("next_page_token"):
                raise ValueError(f"Incomplete OSV response for {key}")
            yield key, sorted({hit["id"] for hit in result.get("vulns", [])})
