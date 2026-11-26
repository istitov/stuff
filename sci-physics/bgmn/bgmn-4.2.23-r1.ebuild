# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

DESCRIPTION="Open source XRD and Rietveld refinement engine"
# The upstream homepage fails TLS negotiation. verified 2026-11-17
HOMEPAGE="https://www.profex-xrd.org http://www.bgmn.de/"
SRC_URI="https://www.profex-xrd.org/wp-content/uploads/2022/10/${P}-x86_64.tar.gz"
S="${WORKDIR}/${PN}-${PV}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64"

# Prebuilt binaries; ldd shows only glibc libraries. Do not strip.
RESTRICT="strip mirror"

RDEPEND="sys-libs/glibc"

QA_PREBUILT="opt/bgmn/*"

src_install() {
	# Binaries require EFLECH to locate their data; install under /opt and wrap.
	insinto /opt/${PN}
	doins *.dat *.lam *.mdr *.ano *.cfg err.msg weight.mol

	exeinto /opt/${PN}
	local bins=( bgmn makegeq geomet teil eflech )
	doexe "${bins[@]}"
	# ELF helpers; their names are too generic to wrap in /usr/bin.
	doexe spacegrp index output plot1 gertest lamtest verzerr

	local b
	for b in "${bins[@]}"; do
		cat > "${T}/${b}" <<-EOF || die
			#!/bin/sh
			export EFLECH="\${EFLECH:-/opt/${PN}}"
			exec /opt/${PN}/${b} "\$@"
		EOF
		dobin "${T}/${b}"
	done
}
