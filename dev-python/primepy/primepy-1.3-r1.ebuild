# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
PYPI_PN="primePy"
PYPI_NO_NORMALIZE=1

inherit distutils-r1 edos2unix pypi

DESCRIPTION="Functions for working with prime numbers (factorization, totient, etc.)"
HOMEPAGE="
	https://github.com/janaindrajit/primePy
	https://pypi.org/project/primePy/
"
# The legacy sdist preserves PyPI's camel-case name.
SRC_URI="$(pypi_sdist_url --no-normalize)"
S="${WORKDIR}/${PYPI_PN}-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

PATCHES=( "${FILESDIR}/${P}-boundaries.patch" )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	edos2unix primePy/primes.py
	distutils-r1_python_prepare_all
}
