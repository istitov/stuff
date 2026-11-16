# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

DESCRIPTION="h5py-compatible client for the HDF REST API (HSDS)"
HOMEPAGE="
	https://github.com/HDFGroup/h5pyd
	https://pypi.org/project/h5pyd/
"
SRC_URI="https://github.com/HDFGroup/h5pyd/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
PATCHES=( "${FILESDIR}/${P}-offline-datatypes.patch" )

BDEPEND=">=dev-python/setuptools-61[${PYTHON_USEDEP}]"

RDEPEND="
	>=dev-python/numpy-2.0.0[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	dev-python/pytz[${PYTHON_USEDEP}]
	dev-python/requests-unixsocket[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# Datatype tests are offline; server integration requires a live HSDS instance.
	cp "${S}/h5pyd/_hl/h5type_test.py" "${T}/test_h5type.py" || die
	cd "${T}" || die
	epytest test_h5type.py
}
