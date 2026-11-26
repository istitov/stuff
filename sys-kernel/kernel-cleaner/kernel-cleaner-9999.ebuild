# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

inherit git-r3

DESCRIPTION="Identify and remove obsolete kernel images, modules, and source trees"
HOMEPAGE="https://github.com/megabaks/kernel-cleaner"
EGIT_REPO_URI="https://github.com/megabaks/${PN}.git"

LICENSE="GPL-3"
SLOT="0"
IUSE="+parallel"

KCDEPEND="
	app-shells/bash:=
	sys-apps/gawk
	sys-apps/portage
"
DEPEND="
	${KCDEPEND}
	virtual/linux-sources
"
RDEPEND="
	${KCDEPEND}
	sys-apps/gentoo-functions
	parallel? ( sys-process/parallel )
"

# Without it, EFI stub kernels below /boot go unseen and --run removes the
# running kernel's modules. verified 2026-11-26
PATCHES=( "${FILESDIR}/${PN}-2.6.4-efi-stub-kernels.patch" )

src_prepare() {
	default
	use parallel || eapply "${S}/no_parallel.patch"
	grep -qxF 'source /usr/lib*/portage/bin/isolated-functions.sh' kernel-cleaner ||
		die "Recheck the upstream shell helper"
	sed -i 's|^source /usr/lib\*/portage/bin/isolated-functions\.sh$|. /lib/gentoo/functions.sh|' \
		kernel-cleaner || die
}

src_install() {
	dosbin kernel-cleaner
	insinto /etc
	doins kernel-cleaner.conf
}
