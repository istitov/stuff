# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 flag-o-matic pypi

DESCRIPTION="Compression and transformation codecs for data storage and communication"
HOMEPAGE="https://github.com/zarr-developers/numcodecs"

LICENSE="MIT BSD BSD-2 ZLIB"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

PATCHES=( "${FILESDIR}/${P}-empty-frames.patch" )

RDEPEND="
	dev-python/deprecated[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.24[${PYTHON_USEDEP}]
"

BDEPEND="
	dev-python/cython[${PYTHON_USEDEP}]
	dev-python/py-cpuinfo[${PYTHON_USEDEP}]
	>=dev-python/setuptools-64[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-6.2[${PYTHON_USEDEP}]
	>=dev-python/numpy-2.0.1[${PYTHON_USEDEP}]
"

src_prepare() {
	# Vendored c-blosc 1.x conflicts with C23's bool keyword; use GNU17.
	# Verified 2026-12-26.
	append-cflags -std=gnu17
	distutils-r1_src_prepare
}
