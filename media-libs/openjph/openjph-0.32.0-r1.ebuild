# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

DESCRIPTION="High-throughput JPEG 2000 image codec"
HOMEPAGE="https://github.com/aous72/OpenJPH"
MY_COMMIT=23c422895ce6c3a156935222e4715ee0b7be952c
SRC_URI="https://github.com/aous72/OpenJPH/archive/${MY_COMMIT}.tar.gz -> ${P}-${MY_COMMIT}.gh.tar.gz"
S="${WORKDIR}/OpenJPH-${MY_COMMIT}"

LICENSE="BSD-2"
SLOT="0/0.32"
KEYWORDS="~amd64"
IUSE="+tiff"

RDEPEND="tiff? ( media-libs/tiff:= )"
DEPEND="${RDEPEND}"

# Upstream tests download unpinned external codestream fixtures (2026-11-01).
RESTRICT="test"

PATCHES=( "${FILESDIR}/${PN}-0.32.0-CVE-2026-111151.patch" )

src_configure() {
	local mycmakeargs=(
		-DBUILD_SHARED_LIBS=ON
		-DOJPH_BUILD_EXECUTABLES=ON
		-DOJPH_BUILD_STREAM_EXPAND=OFF
		-DOJPH_BUILD_FUZZER=OFF
		-DOJPH_BUILD_TESTS=OFF
		-DOJPH_ENABLE_TIFF_SUPPORT=$(usex tiff)
	)
	cmake_src_configure
}
