# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2
EAPI=9

DESCRIPTION="Pandoc filter for cross-references"
HOMEPAGE="https://github.com/lierdakil/pandoc-crossref"
SRC_URI="
	amd64? (
		https://github.com/lierdakil/pandoc-crossref/releases/download/v${PV}/pandoc-crossref-Linux-X64.tar.xz
			-> ${P}-amd64.tar.xz
	)
	arm64? (
		https://github.com/lierdakil/pandoc-crossref/releases/download/v${PV}/pandoc-crossref-Linux-ARM64.tar.xz
			-> ${P}-arm64.tar.xz
	)
"

S="${WORKDIR}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="-* ~amd64 ~arm64"

# 0.3.27 is built against pandoc 3.15 and pandoc-types 1.24. A filter
# refuses JSON from a pandoc with another pandoc-api-version ("Incompatible
# API versions"), and every source pandoc in ::gentoo is still on API 1.23,
# so it needs pandoc-bin 3.15 or later. verified 2026-12-20
RDEPEND="
	>=app-text/pandoc-bin-3.15
"

src_install() {
	exeinto /usr/bin
	newexe pandoc-crossref pandoc-crossref
	newman pandoc-crossref.1 pandoc-crossref.1
}
