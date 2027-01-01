"""Resolve the ROCm dependencies skipped by pkgcheck on a trusted checkout."""

import argparse
import csv
import grp
import json
import os
import pwd
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from inventory import inventory
from portage.dep import Atom, match_from_list, use_reduce
from portage.exception import PortageException
from portage.versions import _pkg_str

VLLM = "dev-python/vllm"
BLAS = {"sci-libs/hipBLAS", "sci-libs/rocBLAS"}
PROVIDERS = {
    "sci-misc/llama-cpp": BLAS,
    "sci-misc/stable-diffusion-cpp": BLAS,
    VLLM: {"sci-ml/caffe2"},
}
GPU_PREFIX = "amdgpu_targets_"
PROFILE = "profiles/default/linux/amd64/23.0"


def large_atoms(expr, flags=None):
    """Match pkgcheck VisibilityCheck's >16 conditional flag limit (2027-01-01)."""
    if expr.count("?") <= 16:
        return set()
    # Resolve outer conditionals first. Passing token_class=Atom here would
    # expand the inner USE deps and discard the forwarding being checked.
    tokens = use_reduce(expr, uselist=flags or (), matchall=flags is None, flat=True)
    return {Atom(token) for token in tokens if token.count("?") > 16}


def targets(records, lines):
    """Check the entire JsonStream against the independent metadata inventory."""
    reported = set()
    for line in lines:
        item = json.loads(line)
        if item["__class__"] != "UncheckableDep":
            raise ValueError(f"unexpected pkgcheck result {item}")
        key = (
            f"{item['category']}/{item['package']}-{item['version']}",
            item["attr"].upper(),
        )
        if key in reported:
            raise ValueError(f"duplicate notice {key}")
        reported.add(key)
    expected = set()
    cases = []
    for cpv, _, meta in records:
        fields = {}
        for field in ("BDEPEND", "DEPEND", "RDEPEND", "PDEPEND", "IDEPEND"):
            atoms = large_atoms(meta.get(field, ""))
            if not atoms:
                continue
            if field not in ("DEPEND", "RDEPEND") or {
                a.cp for a in atoms
            } != PROVIDERS.get(cpv.cp):
                raise ValueError(f"review new dependencies for {cpv} {field}: {atoms}")
            declared = {
                flag.lstrip("+-")
                for flag in meta["IUSE"].split()
                if flag.lstrip("+-").startswith(GPU_PREFIX)
            }
            for atom in atoms:
                if (
                    atom.blocker
                    or not declared
                    or declared != atom.use.conditional.enabled
                ):
                    raise ValueError(f"{cpv} {field}: review GPU flags on {atom.cp}")
            fields[field] = atoms
            expected.add((str(cpv), field))
        if not fields:
            continue
        required = {"RDEPEND"} if cpv.cp == VLLM else {"DEPEND", "RDEPEND"}
        if set(fields) != required:
            raise ValueError(
                f"review changed dependency fields for {cpv}: {set(fields)}"
            )
        for mode in ("default", "cuda", "rocm", "gfx1100"):
            cases.append((cpv, meta, fields, mode))
        if cpv.cp == VLLM:
            cases.append((cpv, meta, fields, "cpu"))
    if not expected or expected != reported:
        raise ValueError(
            f"pkgcheck inventory mismatch: missing={expected - reported}, "
            f"unexpected={reported - expected}, total={len(reported)}"
        )
    return cases


def configuration(cp, mode):
    backend = "rocm" if mode == "gfx1100" else mode
    flags = [] if mode == "default" else [f"{cp} {backend}"]
    if backend in ("rocm", "cuda"):
        flags.append("media-libs/libglvnd X")
    if backend == "rocm":
        flags.append("sci-libs/hipBLAS rocsolver")
    if backend == "cuda":
        flags += [
            "x11-drivers/nvidia-drivers -tools",
            "dev-util/nvidia-cuda-toolkit profiler",
        ]
    if cp == VLLM:
        flags += [
            "sci-ml/caffe2 distributed gloo",
            "dev-python/mistral-common image",
            "media-libs/opencv python",
        ]
        if backend == "cpu":
            flags.append("virtual/triton cpu")
        if backend in ("cuda", "rocm"):
            flags += [
                f"{atom} {backend}"
                for atom in ("sci-ml/caffe2", "sci-ml/gloo", "sci-ml/torchvision")
            ]
            flags.append("sci-mathematics/z3 python")
        if backend == "cuda":
            flags += [
                "dev-python/triton cuda",
                "sci-ml/tensorpipe cuda",
                "sci-ml/torchcodec cuda",
                "dev-python/xgrammar cuda",
                "dev-libs/cutlass tools",
            ]
        if backend == "rocm":
            flags.append("dev-python/tilelang -cuda rocm")
    return flags


def parse_plan(text):
    selected = {}
    for spec, attrs in re.findall(
        r"^\[ebuild[^\]]*\]\s+(\S+)(.*)$", text, re.MULTILINE
    ):
        full, repo = spec.split("::")
        name, _, slot = full.partition(":")
        cpv = _pkg_str(name, slot=slot or "0", repo=repo)
        flags = set()
        for key, values in re.findall(r'\b([A-Z_0-9]+)="([^"]*)"', attrs):
            prefix = "" if key == "USE" else key.lower() + "_"
            for word in values.split():
                value = word.strip("(){}*%")
                if value and not value.startswith("-"):
                    flags.add(prefix + value)
        selected[cpv] = flags
    total = re.search(r"^Total: (\d+) packages?\b", text, re.MULTILINE)
    if not total or not selected or len(selected) != int(total[1]):
        raise ValueError("incomplete or unsupported emerge plan")
    return selected


def verify(case, text):
    cpv, meta, fields, mode = case
    selected = parse_plan(text)
    if not any(pkg == cpv and pkg.repo == "stuff" for pkg in selected):
        raise ValueError(f"{cpv}::stuff missing from plan")
    flags = selected[cpv]
    backend = "rocm" if mode == "gfx1100" else mode
    expected = set() if mode == "default" else {backend}
    if flags & {"rocm", "cpu", "cuda"} != expected:
        raise ValueError(f"unexpected backend flags {flags}")
    providers = set()
    gpus = set()
    if backend == "rocm":
        gpus = {f for f in flags if f.startswith(GPU_PREFIX)}
        if not gpus or (mode == "gfx1100" and gpus != {GPU_PREFIX + mode}):
            raise ValueError(f"unexpected AMDGPU_TARGETS {gpus}")
        for field, atoms in fields.items():
            if large_atoms(meta[field], flags) != atoms:
                raise ValueError(f"{field} contains untested conditions")
            for atom in atoms:
                if not gpus <= atom.use.conditional.enabled:
                    raise ValueError(
                        f"{field} does not forward all GPU targets to {atom.cp}"
                    )
                matches = match_from_list(atom.without_use, list(selected))
                if len(matches) != 1 or not gpus <= selected[matches[0]]:
                    raise ValueError(
                        f"{field} missing matching provider or GPU targets for {atom.cp}"
                    )
                providers.add(str(matches[0]))
    return len(selected), " ".join(sorted(gpus)), " ".join(sorted(providers))


def environment(work, root, gentoo):
    etc = work / "etc/portage"
    etc.mkdir(parents=True)
    (etc / "make.profile").symlink_to(gentoo / PROFILE)
    repos = (
        f"[DEFAULT]\nmain-repo = gentoo\n[gentoo]\nlocation = {gentoo}\n"
        f"[stuff]\nlocation = {root}\nmasters = gentoo\n"
    )
    (etc / "repos.conf").write_text(repos)
    env = {
        "PORTAGE_CONFIGROOT": str(work) + "/",
        "PORTAGE_REPOSITORIES": repos,
        "PORTAGE_USERNAME": pwd.getpwuid(os.getuid()).pw_name,
        "PORTAGE_GRPNAME": grp.getgrgid(os.getgid()).gr_name,
        "PORTAGE_INST_UID": str(os.getuid()),
        "PORTAGE_INST_GID": str(os.getgid()),
        "FEATURES": "-news",
        "PYTHONDONTWRITEBYTECODE": "1",
        "LANG": "C.UTF-8",
        "PATH": f"{sys.prefix}/bin:/usr/bin:/bin:/usr/sbin:/sbin",
    }
    for key in (
        "HOME",
        "XDG_CACHE_HOME",
        "TMPDIR",
        "PORTAGE_DEPCACHEDIR",
        "DISTDIR",
        "PORTAGE_TMPDIR",
    ):
        (work / key).mkdir()
        env[key] = str(work / key)
    return env


def log_text(*parts):
    # TimeoutExpired can carry undecoded bytes even under text=True.
    text = "\n".join(
        part.decode(errors="replace") if isinstance(part, bytes) else part
        for part in parts
        if part
    )
    return re.sub(r"(?:https?|git|ftp)://\S+", "[remote]", text)


def run(case, root, gentoo, output):
    cpv, meta, fields, mode = case
    label = f"{cpv.replace('/', '_')}.{mode}"
    log = output / (label + ".log")
    row = [str(cpv), mode, ",".join(fields)]
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        env = environment(work, root, gentoo)
        etc = work / "etc/portage"
        opts = (
            'CHOST="x86_64-pc-linux-gnu"\nACCEPT_KEYWORDS="~amd64"\n'
            'ACCEPT_LICENSE="*"\nFEATURES="-news"\n'
        )
        if mode == "gfx1100":
            opts += 'AMDGPU_TARGETS="gfx1100"\n'
        (etc / "make.conf").write_text(opts)
        flags = configuration(cpv.cp, mode)
        (etc / "package.use").write_text("\n".join(flags) + "\n")
        target = f"={cpv}::stuff"
        if not meta.get("KEYWORDS") and (cpv.version == "9999" or "_p" in cpv.version):
            (etc / "package.accept_keywords").write_text(target + " **\n")
        cmd = [
            f"{sys.prefix}/bin/emerge",
            "--pretend",
            "--deep",
            "--with-bdeps=y",
            "--verbose",
            "--ignore-default-opts",
            "--package-moves=n",
            "--color=n",
            "--nospinner",
            "--getbinpkg=n",
            "--usepkg=n",
            "--autounmask=n",
            "--backtrack=8",
            target,
        ]
        try:
            result = subprocess.run(
                cmd,
                check=False,
                env=env,
                cwd=work,
                capture_output=True,
                text=True,
                timeout=180,
            )
            log.write_text(log_text(opts, *flags, result.stdout, result.stderr))
            if result.returncode:
                raise ValueError(f"emerge exited {result.returncode}")
            return row + ["ok", *verify(case, result.stdout), ""]
        except (ValueError, PortageException, subprocess.TimeoutExpired) as exc:
            if isinstance(exc, subprocess.TimeoutExpired):
                reason = "emerge timed out"
                log.write_text(log_text(opts, *flags, exc.stdout, exc.stderr, reason))
            else:
                reason = log_text(str(exc))
            print(f"{label}: {reason}", file=sys.stderr, flush=True)
            return row + ["failed", "", "", "", reason]


def check_prefix(root, gentoo):
    prefix = Path(sys.prefix)
    if sys.prefix == sys.base_prefix or not (gentoo / PROFILE / "parent").is_file():
        raise ValueError("use a dedicated Portage venv and full Gentoo tree")
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        result = subprocess.run(
            [
                sys.executable,
                "-c",
                (
                    'import portage as p; s=p.settings; print(s["EPREFIX"],s["EROOT"],'
                    'len(p.db[s["EROOT"]]["vartree"].dbapi.cpv_all()))'
                ),
            ],
            env=environment(work, root, gentoo),
            cwd=work,
            text=True,
            capture_output=True,
            timeout=60,
            check=True,
        )
        count = len(list(prefix.glob("var/db/pkg/*/*/SLOT")))
        if count < 100 or result.stdout.strip() != f"{prefix} {prefix}/ {count}":
            raise ValueError(
                f"expected private stage3 in {prefix}, got {result.stdout.strip()}"
            )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, default=Path.cwd())
    parser.add_argument("--gentoo", type=Path, required=True)
    parser.add_argument("--notices", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--jobs", type=int, default=2, choices=range(1, 9))
    args = parser.parse_args()
    root, gentoo = args.root.resolve(), args.gentoo.resolve()
    check_prefix(root, gentoo)
    cases = targets(inventory(root), args.notices.read_text().splitlines())
    args.output.mkdir()
    failures = 0
    with (
        (args.output / "results.tsv").open("w") as report,
        ThreadPoolExecutor(args.jobs) as pool,
    ):
        writer = csv.writer(report, delimiter="\t", lineterminator="\n")
        writer.writerow(
            [
                "package",
                "mode",
                "fields",
                "status",
                "packages",
                "gpu_targets",
                "providers",
                "error",
            ]
        )
        for row in pool.map(lambda case: run(case, root, gentoo, args.output), cases):
            writer.writerow(row)
            report.flush()
            failures += row[3] != "ok"
    print(f"{len(cases)} Portage plans, {failures} failures")
    return int(bool(failures))


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (
        ValueError,
        KeyError,
        PortageException,
        OSError,
        subprocess.SubprocessError,
    ) as error:
        print(f"Portage QA error: {error}", file=sys.stderr)
        sys.exit(2)
