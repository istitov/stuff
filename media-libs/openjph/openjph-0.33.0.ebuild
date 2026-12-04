# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

DESCRIPTION="High-throughput JPEG 2000 image codec"
HOMEPAGE="https://github.com/aous72/OpenJPH"
MY_COMMIT=345a8bcd1c7a3908e3870797057277660a412073
SRC_URI="https://github.com/aous72/OpenJPH/archive/${MY_COMMIT}.tar.gz -> ${P}-${MY_COMMIT}.gh.tar.gz"
S="${WORKDIR}/OpenJPH-${MY_COMMIT}"

LICENSE="BSD-2"
SLOT="0/$(ver_cut 1-2)"
KEYWORDS="~amd64"
IUSE="+tiff"

RDEPEND="tiff? ( media-libs/tiff:= )"
DEPEND="${RDEPEND}"

# Upstream tests download unpinned external codestream fixtures (2026-11-01).
RESTRICT="test"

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
