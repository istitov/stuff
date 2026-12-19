# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Python bindings to the heatshrink LZSS compression library"
HOMEPAGE="
	https://github.com/eerimoq/pyheatshrink
	https://pypi.org/project/heatshrink2/
"

LICENSE="ISC"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

DEPEND="dev-libs/heatshrink"
RDEPEND="${DEPEND}"
BDEPEND="dev-python/cython[${PYTHON_USEDEP}]"

PATCHES=( "${FILESDIR}"/${P}-system-heatshrink.patch )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	distutils-r1_src_prepare
	# Unbundle heatshrink, and drop the pregenerated Cython output so
	# setup.py regenerates it against the system headers.
	rm -r ${PN}/_heatshrink ${PN}/core.c || die
}

python_test() {
	# Keep the source tree, which lacks the built extension, off sys.path.
	cd "${T}" || die
	cp -rT "${S}"/tests "${T}"/tests || die
	epytest tests
}
