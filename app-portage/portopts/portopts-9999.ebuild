# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

inherit git-r3

DESCRIPTION="quick set opts per package"
HOMEPAGE="https://github.com/megabaks/portopts"
EGIT_REPO_URI="https://github.com/megabaks/${PN}.git"

LICENSE="GPL-3"
SLOT="0"

RDEPEND="
	app-shells/bash:=
	sys-apps/gawk
	sys-apps/gentoo-functions
	sys-apps/portage
"
DEPEND="${RDEPEND}"

src_prepare() {
	default

	local script from='^source /usr/lib\*/portage/bin/isolated-functions\.sh$'
	for script in key use; do
		# Only eend is used; standalone tools need no private ebuild helpers.
		grep -q "${from}" "${script}" || die
		sed -i -e "s@${from}@source \"${EPREFIX}/lib/gentoo/functions.sh\" || exit 1@" "${script}" || die
	done
}

src_install() {
	dosbin *
}
