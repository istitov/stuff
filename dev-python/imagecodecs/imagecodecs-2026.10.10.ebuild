# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Image compression and decompression codecs"
HOMEPAGE="https://github.com/cgohlke/imagecodecs https://pypi.org/project/imagecodecs/"

LICENSE="0BSD BSD BSD-2 MIT libtiff"
SLOT="0"
KEYWORDS="~amd64"

# Follow upstream's default core codec set, including HTJ2K and JPEG XR.
RDEPEND="
	>=dev-python/numpy-2.1[${PYTHON_USEDEP}]
	app-arch/libdeflate:=
	app-arch/lz4:=
	app-arch/xz-utils:=
	app-arch/zstd:=
	media-libs/jxrlib:=
	media-libs/lcms:2
	media-libs/lerc:=
	>=media-libs/libjpeg-turbo-3:=
	media-libs/libpng:0=
	media-libs/libwebp:=
	>=media-libs/openjpeg-2.5:2=
	media-libs/openjph:=
	>=media-libs/tiff-4.7.2-r1:=[jpeg,lerc,lzma,webp,zlib,zstd]
	virtual/zlib:=
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-python/cython[${PYTHON_USEDEP}]
	!!~dev-python/cython-3.3.0
	test? ( dev-python/tifffile[${PYTHON_USEDEP}] )
"

EPYTEST_PLUGINS=()

PATCHES=( "${FILESDIR}/${P}-optional-lzf-test.patch" )

distutils_enable_tests pytest

src_prepare() {
	# The release archive uses CRLF for its Python test sources.
	sed -e 's/\r$//' "${S}/tests/test_imagecodecs.py" > "${T}/test_imagecodecs.py" || die
	cp "${T}/test_imagecodecs.py" "${S}/tests/test_imagecodecs.py" || die
	distutils-r1_src_prepare
}

python_compile() {
	# The default upstream build otherwise selects the legacy JPEG API.
	local -x IMAGECODECS_JPEG8_LEGACY=
	distutils-r1_python_compile
}

python_test() {
	# Test the built extensions, not the source-only package in the working tree.
	unset VSCODE_CWD
	cd "${T}" || die
	epytest "${S}/tests"
}
