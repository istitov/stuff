#!/bin/bash
# Prepare an isolated resolver. Only the signed stage's installed package
# database is needed. No chroot, root permissions or system emerge.
set -euo pipefail

checker=$(realpath -- "$(dirname -- "$0")/stage_signatures.py")
mkdir -- "${1:?supply a new scratch directory}"
cd -- "$1"
export GNUPGHOME="$PWD/gnupg"
mkdir -m 700 "$GNUPGHOME"

fetch() {
    curl -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' \
        --retry 2 --max-time 300 --max-filesize "$3" --output "$2" "$1"
}

# sec-keys/openpgp-keys-gentoo-release-20260125, checked against Gentoo's
# Manifest. Refresh this pin from a verified tree when keys rotate.
fetch https://dev.gentoo.org/~sam/dist/sec-keys/openpgp-keys-gentoo-release/gentoo-release.asc.20260125.gz \
    keys.gz 65536
echo '0ed77de43c77fa7d77a1a3c947dd5b61a31ae764bb5c171a8519e601e2e3ba84  keys.gz' | sha256sum -c -
gzip -dc keys.gz | gpg --batch --dearmor > keys.gpg
mirror=https://distfiles.gentoo.org/releases/amd64/autobuilds
fetch "$mirror/latest-stage3-amd64-openrc.txt" latest.asc 65536
gpgv --keyring "$PWD/keys.gpg" --status-fd 1 --output latest latest.asc > index.status
info=$(python3 "$checker" index)
read -r stamp size <<< "$info"
stage=stage3-amd64-openrc-$stamp.tar.xz
fetch "$mirror/$stamp/$stage.asc" stage.asc 65536
fetch "$mirror/$stamp/$stage" stage.tar.xz "$size"
[[ $(stat -c %s stage.tar.xz) == "$size" ]]
gpgv --keyring "$PWD/keys.gpg" --status-fd 1 stage.asc stage.tar.xz > stage.status
python3 "$checker" stage
echo "Using $stage"
sha256sum stage.tar.xz

python3 -m venv venv
# Same Portage version as scripts/nvchecker/requirements.txt.
venv/bin/python -m pip --isolated install --only-binary=:all: --require-hashes -r /dev/stdin <<'REQ'
portage==3.0.84 --hash=sha256:380f081fc1018eee9760929535f5f0cf8b5d76c257081c2d3b0773c41f95c8d5
REQ
tar -xJf stage.tar.xz --no-same-owner --no-same-permissions -C venv ./var/db/pkg
