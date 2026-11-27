# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

DESCRIPTION="Binary I/O stream class library"
HOMEPAGE="https://github.com/adplug/libbinio"
SRC_URI="https://github.com/adplug/${PN}/releases/download/${P}/${P}.tar.bz2"

LICENSE="LGPL-2.1"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
IUSE="static-libs"

BDEPEND="sys-apps/texinfo"

PATCHES=(
	"${FILESDIR}"/${P}-cstdio.patch
	# IEEE float writes read through a pointer to out-of-scope locals.
	"${FILESDIR}"/${P}-writefloat-lifetime.patch
	# Clearing one stream flag clears all of them.
	"${FILESDIR}"/${P}-setflag-clear.patch
)

src_configure() {
	econf $(use_enable static-libs static)
}

src_install() {
	default
	find "${ED}" -name '*.la' -delete || die
}
