# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

inherit toolchain-funcs

DESCRIPTION="Atomistic simulation of magnetic nanomaterials"
HOMEPAGE="https://www-users.york.ac.uk/~rfle500/research/vampire/"
SRC_URI="https://github.com/richard-evans/${PN}/archive/refs/tags/${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

PATCHES=(
	"${FILESDIR}"/${PN}-7.0.0-cstdint.patch
)

src_compile() {
	local cxxflags="-I./hdr -I./src/qvoronoi -std=c++11 -Wsign-compare"
	emake serial \
		"GCC=$(tc-getCXX) -DCOMP='\"GNU C++ Compiler\"'" \
		"GCC_CFLAGS=${cxxflags} ${CPPFLAGS} ${CXXFLAGS}" \
		"GCC_LDFLAGS=${CXXFLAGS} ${LDFLAGS}"
}

src_install() {
	dobin vampire-serial
	dodoc readme.md
}
