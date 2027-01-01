"""Validate gpgv status and signed release dates for ci-portage.sh."""

import re
import sys
import time
from datetime import UTC, datetime
from pathlib import Path

# Automated Weekly Release Key in openpgp-keys-gentoo-release-20260125.
# Both fingerprints verified against the signed index and stage on 2027-01-01.
PRIMARY = "13EBBDBEDE7A12775DFDB1BABB572E0E2D182910"
SIGNER = "534E4209AB49EEE1C19D96162C44695DB9F6043D"
DAY = 86400


def fresh(timestamp, now, days):
    if not now - days * DAY <= timestamp <= now + 300:
        raise ValueError(f"stale or future Gentoo release timestamp {timestamp}")


def check_status(status, now, *, index):
    # gpgv must already have exited successfully. Enforce one valid, current
    # signature by the weekly key, excluding other keys in the pinned bundle.
    records = [
        line.split()[1:] for line in status.splitlines() if line.startswith("[GNUPG:] ")
    ]
    names = [entry[0] for entry in records]
    if (
        names.count("GOODSIG") != 1
        or names.count("VALIDSIG") != 1
        or {
            "EXPKEYSIG",
            "REVKEYSIG",
            "EXPSIG",
            "KEYEXPIRED",
            "SIGEXPIRED",
            "KEYREVOKED",
            "ERRSIG",
            "BADSIG",
            "NO_PUBKEY",
            "FAILURE",
        }.intersection(names)
    ):
        raise ValueError("expected one valid Gentoo release signature")
    fields = records[names.index("VALIDSIG")]
    if len(fields) != 11 or fields[1] != SIGNER or fields[10] != PRIMARY:
        raise ValueError("unexpected Gentoo release signer")
    fresh(int(fields[3]), now, 3 if index else 14)


def stage_info(text, now):
    timestamps = re.findall(r"^# ts=([0-9]+)$", text, re.MULTILINE)
    if len(timestamps) != 1:
        raise ValueError("missing or duplicate Gentoo index timestamp")
    fresh(int(timestamps[0]), now, 3)
    lines = [line for line in text.splitlines() if not line.startswith("#")]
    match = re.fullmatch(
        r"([0-9]{8}T[0-9]{6}Z)/stage3-amd64-openrc-\1\.tar\.xz ([0-9]+)",
        "\n".join(lines),
    )
    if not match or not 0 < int(match[2]) <= 536870912:
        raise ValueError("unexpected signed Gentoo stage index")
    date = datetime.strptime(match[1], "%Y%m%dT%H%M%SZ").replace(tzinfo=UTC)
    fresh(date.timestamp(), now, 14)
    return match[1], int(match[2])


if __name__ == "__main__":
    try:
        index = sys.argv[1] == "index"
        now = time.time()
        check_status(Path(sys.argv[1] + ".status").read_text(), now, index=index)
        if index:
            print(*stage_info(Path("latest").read_text(), now))
    except ValueError as exc:
        sys.exit(str(exc))
