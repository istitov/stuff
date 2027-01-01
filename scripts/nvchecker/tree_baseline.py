#!/usr/bin/env python3
"""Emit an nvchecker-format old_ver.json baseline from current ebuild PVs.

For each package listed in scripts/nvchecker/nvchecker.toml that has a
``source`` set (i.e. is being tracked), find the newest non-live ebuild
in the package directory and record its PV as the baseline "current"
version. Output is JSON to stdout, suitable for direct use as
nvchecker's ``oldver`` path via the ``[__config__]`` section.

This differs from the local-cron model in scripts/nvchecker/run.sh: that
one persists last week's upstream snapshot as the baseline and reports
"what changed upstream since." This one reports "what we ship vs. what
upstream has now," which is the right framing for CI-driven bump
detection (drift relative to the tree, not relative to time).

With ``--gentoo DIR`` (a ::gentoo checkout), the released ebuilds ::gentoo
carries for the same package count as well, so the baseline is the newest
version a user of this overlay can already install. A package the overlay
follows from ::gentoo (ROCm 10.1 since 2026-10-22) then reports drift only
once upstream is ahead of both.

Versioned sort order: packaging.version.Version is used after normalising
Portage-specific suffixes (_pN, _rcN, _alphaN, _betaN, _preN, -rN, and a
trailing letter such as 0.3.25a) to their PEP 440 equivalents.  Versions
that still can't be parsed fall back to a tuple-of-int-parts key so
multi-digit segments (e.g. 0.100.0 vs 0.86.0) always rank correctly.

The emitted version is the raw PV minus its revision and snapshot
suffixes, plus a few per-entry rewrites in main(). Post-release and
numbered pre-release suffixes take their PEP 440 spelling (0.6.18_p1 ->
0.6.18.post1, 0.7.0_rc3 -> 0.7.0rc3), so an ebuild at parity with
upstream compares equal.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
import tomllib
from pathlib import Path

try:
    from packaging.version import Version, InvalidVersion
    _HAVE_PACKAGING = True
except ImportError:
    _HAVE_PACKAGING = False


_PORTAGE_TO_PEP440 = [
    (re.compile(r'-r\d+$'),       r''),
    (re.compile(r'_p(\d+)$'),     r'.post\1'),
    (re.compile(r'_rc(\d+)$'),    r'rc\1'),
    (re.compile(r'_alpha(\d+)$'), r'a\1'),
    (re.compile(r'_beta(\d+)$'),  r'b\1'),
    # Keep the _pre number: mapping every _preN to a bare .dev0 collapses all
    # prereleases of a package to one Version, so the sort falls through to the
    # raw-PV tiebreaker and ranks lexically (7_pre9 > 7_pre10). Portage places
    # _pre after _beta but before _rc, so use a development release of rc0,
    # not of the final release (which PEP 440 places before alpha).
    # Bare _pre is equivalent to _pre0. verified 2026-11-01
    (re.compile(r'_pre(\d+)$'),   r'rc0.dev\1'),
    (re.compile(r'_pre$'),        r'rc0.dev0'),
    # A trailing letter right after a digit is Portage's letter suffix, which
    # ranks above the bare version: 0.3.25 < 0.3.25a < 0.3.26. PEP 440 reads
    # "0.3.25a" as the pre-release 0.3.25a0 and ranks it below 0.3.25, so with
    # both ebuilds in the tree the baseline picked 0.3.25. As a local version
    # label, 0.3.25+a sorts between 0.3.25 and 0.3.26. Only the sort key sees
    # it; the emitted baseline stays the raw PV. verified 2026-09-10
    (re.compile(r'(\d)([a-z])$'), r'\1+\2'),
]


def _pv_sort_key(pv: str) -> tuple:
    """Return a sort key for a Portage PV that handles multi-digit segments.

    Normalises Portage suffixes to PEP 440 and uses packaging.version if
    available; falls back to a tuple-of-(int-or-str) parts otherwise.
    """
    base, _, revision = pv.partition("-r")
    # Revisions do not change the upstream version, but the winning recipe
    # supplies any per-recipe metadata. Compare -r10 above -r9.
    tie = (base, int(revision or "0"), pv)
    normalized = pv
    for pat, repl in _PORTAGE_TO_PEP440:
        normalized = pat.sub(repl, normalized)
    if _HAVE_PACKAGING:
        try:
            return (0, Version(normalized), *tie)
        except InvalidVersion:
            pass
    # Fallback: split on separators and compare numerically where possible.
    parts = re.split(r'[.\-_]', normalized)
    int_parts: list[tuple[int, int | str]] = []
    for p in parts:
        try:
            int_parts.append((0, int(p)))
        except ValueError:
            int_parts.append((1, p))
    return (1, tuple(int_parts), *tie)


def _released_ebuilds(pkgdir: Path, pkg: str) -> list[tuple[str, Path]]:
    """Non-live ebuilds in *pkgdir* as (PV, path) pairs."""
    released = []
    for eb in pkgdir.glob(f"{pkg}-*.ebuild"):
        pv = eb.stem[len(pkg) + 1:]
        base_pv = pv.split("-r")[0]
        # Live ebuilds use an all-9s PV of live magnitude once the revision
        # is stripped and dots ignored: 9999, 9999-rN, 999999, 9.9999.
        # Require >=4 nines so bare real releases like "9" (e.g.
        # dev-python/pipcl-9), "99", or "999" are not mistaken for live.
        digits = base_pv.replace(".", "")
        if len(digits) >= 4 and set(digits) == {"9"}:
            continue
        # Branch-specific live recipes such as PySide 6.9999 otherwise
        # outrank every 6.x release. Require VCS evidence before excluding
        # a non-all-nines PV from release and advisory checks.
        if base_pv.endswith(".9999") and re.search(
            r"^[ \t]*inherit[ \t]+(?:[^#\n]*[ \t])?git-r3(?:\s|$)",
            eb.read_text(errors="replace"), re.MULTILINE,
        ):
            continue
        released.append((pv, eb))
    return released


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument(
        "--gentoo", metavar="DIR", type=Path,
        help="::gentoo checkout whose released ebuilds also count")
    args = parser.parse_args()
    if args.gentoo is not None and not (args.gentoo / "profiles").is_dir():
        print(f"error: {args.gentoo} is not a repository checkout",
              file=sys.stderr)
        return 2

    here = Path(__file__).resolve().parent
    overlay_root = here.parent.parent
    config_path = here / "nvchecker.toml"

    if not config_path.is_file():
        print(f"error: {config_path} not found", file=sys.stderr)
        return 2

    config = tomllib.loads(config_path.read_text())

    data: dict[str, dict[str, str]] = {}
    for entry, conf in config.items():
        if entry.startswith("__"):
            continue
        if not isinstance(conf, dict) or "source" not in conf:
            continue
        if "/" not in entry:
            continue
        cat, pkg = entry.split("/", 1)
        pkgdir = overlay_root / cat / pkg
        if not pkgdir.is_dir():
            continue
        released = _released_ebuilds(pkgdir, pkg)
        if args.gentoo is not None and (args.gentoo / cat / pkg).is_dir():
            released += _released_ebuilds(args.gentoo / cat / pkg, pkg)
        # The GTK2 feed tracks 2.24 only. GTK3 shares the package name in Gentoo.
        if entry == "x11-libs/gtk+":
            released = [pair for pair in released if pair[0].startswith("2.24.")]
        if not released:
            continue
        released.sort(key=lambda pair: _pv_sort_key(pair[0]))
        newest_pv, newest_eb = released[-1]
        # For perl-module ebuilds, read DIST_VERSION directly from the ebuild
        # rather than parsing the filename's PV.  Gentoo's perl eclass munges
        # upstream CPAN versions (e.g. "v0.0.3" → "0.0.3", "2.35" → "2.350.0")
        # to fit Portage version semantics; the CPAN source returns the raw
        # upstream string, so using the munged PV produces permanent
        # false-positive drift.  DIST_VERSION holds the original CPAN value.
        #
        # Many perl ebuilds set DIST_VERSION=${PV} (bash expansion to PV), which
        # would be no-op anyway — skip those, since their captured value would
        # be the literal string "${PV}".  Only use DIST_VERSION when it carries
        # a real version literal that differs from PV.
        if conf.get("source") == "cpan":
            try:
                ebuild_text = newest_eb.read_text(errors="replace")
                m = re.search(r'^\s*DIST_VERSION=(?:"([^"]+)"|\'([^\']+)\'|(\S+))',
                              ebuild_text, re.MULTILINE)
                if m:
                    dv = next(g for g in m.groups() if g is not None)
                    if "$" not in dv:
                        newest_pv = dv
            except OSError:
                pass
        # Strip Portage revision suffix (-rN) — nvchecker tracks upstream
        # version numbers, not our in-overlay revision bumps.
        newest_pv = re.sub(r'-r\d+$', '', newest_pv)
        # Strip date-based snapshot suffixes. tokenspeed-triton is the
        # exception: its PyPI .postYYYYMMDD is the release version itself.
        if entry != "dev-python/tokenspeed-triton-bin":
            newest_pv = re.sub(r'_p\d{5,}$', '', newest_pv)
        # Normalize Portage post-release suffix (_pN with 1-4 digits) to PEP
        # 440 form (.postN) so pypi-sourced entries compare without spurious
        # drift.  Applied after the long-suffix strip above.
        newest_pv = re.sub(r'_p(\d{1,4})$', r'.post\1', newest_pv)
        # Same for numbered pre-releases: Portage spells them _rcN/_alphaN/
        # _betaN, upstream tags and PyPI rcN/aN/bN. nvcmp string-compares
        # first and sends two spellings that sort equal down its "newer"
        # branch, so an ebuild at parity reported "0.7.0_rc3 -> 0.7.0rc3"
        # every week. No entry renders the Portage spelling upstream-side:
        # mantid's filter admits _rcN but its tags use rcN, and
        # unsloth-desktop's _beta carries no number. verified 2026-09-21
        newest_pv = re.sub(r'_rc(\d+)$', r'rc\1', newest_pv)
        newest_pv = re.sub(r'_alpha(\d+)$', r'a\1', newest_pv)
        newest_pv = re.sub(r'_beta(\d+)$', r'b\1', newest_pv)
        # The cuDNN feed is intentionally three-part; the fourth PV component
        # identifies the artifact selected from that release manifest.
        if entry == "dev-libs/cudnn":
            newest_pv = re.sub(r'^(\d+\.\d+\.\d+)\.\d+$', r'\1', newest_pv)
        # The JPEG XR SDK is packaged as 1.1; its source commit is also
        # tagged v2019.10.9. Compare in tag space only for that exact pin.
        if entry == "media-libs/jxrlib" and newest_pv == "1.1":
            if re.search(r'^MY_COMMIT="?f7521879862b9085318e814c6157490dd9dbbdb4"?$',
                         newest_eb.read_text(), re.MULTILINE):
                newest_pv = "2019.10.9"
        data[entry] = {"version": newest_pv}

    out = {"version": 2, "data": data}
    json.dump(out, sys.stdout, indent=2, sort_keys=True)
    sys.stdout.write("\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
