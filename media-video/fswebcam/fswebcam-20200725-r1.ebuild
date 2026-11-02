# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

DESCRIPTION="Neat and simple webcam grabbing app"
HOMEPAGE="https://www.sanslogic.co.uk/fswebcam/
	https://codeberg.org/fsphil/fswebcam"
# GitHub no longer serves the release tag. Pin its canonical Codeberg commit.
SRC_URI="
	https://codeberg.org/fsphil/${PN}/archive/db35d4bbd336885a44f017ff142bc9523dbdce3c.tar.gz
		-> ${P}.codeberg.tar.gz
"
S="${WORKDIR}/${PN}"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

DEPEND="media-libs/gd[truetype,png,jpeg]"
RDEPEND="${DEPEND}"

PATCHES=(
	# Upstream 90a2922a (2023): the V4L1 source closed itself on a failed
	# buffer allocation, then its caller closed it again.
	"${FILESDIR}"/${P}-v4l1-double-free.patch
)

src_install() {
	# The Makefile installs a man page it gzipped itself; let portage
	# compress docs instead.
	dobin fswebcam
	doman fswebcam.1
	einstalldocs
}
