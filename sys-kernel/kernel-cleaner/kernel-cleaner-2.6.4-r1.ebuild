# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

DESCRIPTION="Identify and remove obsolete kernel images, modules, and source trees"
HOMEPAGE="https://github.com/megabaks/kernel-cleaner"
SRC_URI="https://github.com/megabaks/${PN}/archive/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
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
	parallel? ( sys-process/parallel )
"

# Without it, EFI stub kernels below /boot go unseen and --run removes the
# running kernel's modules. verified 2026-11-26
PATCHES=( "${FILESDIR}/${PN}-2.6.4-efi-stub-kernels.patch" )

src_prepare() {
	default
	use parallel || eapply "${S}/no_parallel.patch"
}

src_install() {
	dosbin kernel-cleaner
	insinto /etc
	doins kernel-cleaner.conf
}
