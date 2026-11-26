# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

DESCRIPTION="DKMS analog for gentoo"
HOMEPAGE="https://github.com/megabaks/dkms-gentoo"
SRC_URI="https://github.com/megabaks/${PN}/archive/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	app-shells/bash
	sys-apps/gawk
	sys-apps/openrc
	sys-apps/portage
"
DEPEND="${RDEPEND}"

src_prepare() {
	default
	sed -i '1s|#!/sbin/runscript|#!/sbin/openrc-run|' dkms-gentoo/dkms || die
}

src_install() {
	dosbin dkms-gentoo/dkms-gentoo
	newinitd dkms-gentoo/dkms dkms

	dodir /var/lib/portage
	DKMS_DB="${D}/var/lib/portage/dkms_db" "${D}"/usr/sbin/dkms-gentoo --db || die
	# The script ends its database run with an unchecked touch and eend 0.
	[[ -f ${D}/var/lib/portage/dkms_db ]] || die "dkms-gentoo --db did not create the database"
}

pkg_preinst() {
	# Keep the existing database across reinstalls.
	if [[ -f "${EROOT}/var/lib/portage/dkms_db" ]]; then
		cp "${EROOT}/var/lib/portage/dkms_db" \
			"${D}/var/lib/portage/dkms_db" || die
	fi
}

pkg_postinst() {
	[[ ! -f /etc/runlevels/*/dkms ]] && elog "Now you need run 'rc-update add dkms boot'"
}
