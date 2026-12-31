"""Read expanded package metadata from a fresh pmaint regen snapshot."""

import hashlib
from pathlib import Path

from portage.dep import use_reduce
from portage.versions import _pkg_str


def inventory(root):
    paths = sorted(root.glob("*/*/*.ebuild"))
    if not paths:
        raise SystemExit(f"No ebuilds under {root}")
    for path in paths:
        cat, pn, _ = path.relative_to(root).parts
        name = f"{cat}/{path.stem}"
        cache = root / "metadata/md5-cache" / name
        if not cache.is_file():
            raise SystemExit(f"Missing {cache}, run pmaint regen $PWD")
        meta = dict(
            line.split("=", 1) for line in cache.read_text().splitlines() if "=" in line
        )
        if meta.get("_md5_") != hashlib.md5(path.read_bytes()).hexdigest():
            raise SystemExit(f"Stale {cache}, run pmaint regen $PWD")
        cpv = _pkg_str(
            name, slot=meta["SLOT"], repo="stuff", eapi=meta.get("EAPI", "0")
        )
        if cpv.cp != f"{cat}/{pn}":
            raise ValueError(name)
        yield cpv, path, meta


def sources(meta):
    words = iter(
        use_reduce(
            meta.get("SRC_URI", ""),
            matchall=True,
            flat=True,
            is_src_uri=True,
            eapi=meta.get("EAPI", "0"),
        )
    )
    pending = None
    for word in words:
        if word == "->":
            yield next(words), pending
            pending = None
        elif "://" in word:
            if pending:
                yield pending.rsplit("/", 1)[1], pending
            pending = word.removeprefix("mirror+").removeprefix("fetch+")
    if pending:
        yield pending.rsplit("/", 1)[1], pending


def manifest(path):
    if path.exists():
        for line in path.read_text().splitlines():
            if line.startswith("DIST "):
                _, name, size, *pairs = line.split()
                if Path(name).name != name or name in (".", ".."):
                    raise ValueError(name)
                yield name, (int(size), dict(zip(pairs[::2], pairs[1::2], strict=True)))


def verify(path, expected):
    size, digests = expected
    if not path.is_file():
        return "uncached"
    if path.stat().st_size != size:
        return "size-mismatch"
    hashes = {k: hashlib.new(k.lower()) for k in digests}
    with path.open("rb") as f:
        while chunk := f.read(1024 * 1024):
            for h in hashes.values():
                h.update(chunk)
    return (
        "verified"
        if hashes and all(h.hexdigest() == digests[k] for k, h in hashes.items())
        else "hash-mismatch"
    )
