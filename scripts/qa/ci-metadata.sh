#!/bin/bash
# Export the Gentoo inputs used by retention.py, use_matrix.py and ml_stack.py from
# the pkgcheck container to the runner that has Portage installed.
set -euo pipefail

dest=${1:?supply an empty destination directory}
mkdir "${dest}"
dest=$(realpath "${dest}")
gentoo=$(python3 -c 'from pkgcore.config import load_config; print(load_config().objects.repo["gentoo"].location)')
pmaint regen "${PWD}"
if [[ ! -d ${gentoo}/metadata/md5-cache/dev-python ]]; then
    pmaint regen gentoo
fi

if [[ ${2:-} == --full ]]; then
    # The independent Portage run also needs eclasses and complete profiles.
    pkgcheck scan --keywords UncheckableDep --reporter JsonStream > notices.jsonl
    tar -C "${gentoo}" --exclude=.git -cf - . | tar -xf - -C "${dest}"
    exit 0
fi

cd "${gentoo}"
# Keep only the ebuilds, matching metadata and repository masks.
find . -mindepth 3 -maxdepth 3 -type f -name '*.ebuild' -print0 |
    tar --null -T - -cf - profiles/package.mask metadata/md5-cache |
    tar -xf - -C "${dest}"
