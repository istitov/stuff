# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Module for fast computation of 2D and 3D radial distribution functions"
HOMEPAGE="https://github.com/by256/rdfpy"
TEST_DATA_URI="https://raw.githubusercontent.com/by256/rdfpy/789518affc4a9ed1c0cb224670209f075395cd31/tests/data"
SRC_URI+=" test? (
	${TEST_DATA_URI}/2dcoords.npy -> ${P}-2dcoords.npy
	${TEST_DATA_URI}/3dcoords.npy -> ${P}-3dcoords.npy
) "

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
RDEPEND="
	dev-python/matplotlib[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
"

distutils_enable_tests unittest

python_prepare_all() {
	# Keep the generic tests package out of setuptools' package discovery.
	mkdir -p "${T}/rdfpy-suite" || die
	mv tests "${T}/rdfpy-suite/" || die
	if use test; then
		local fixture
		mkdir -p "${T}/rdfpy-suite/tests/data" || die
		for fixture in 2dcoords.npy 3dcoords.npy; do
			cp "${DISTDIR}/${P}-${fixture}" "${T}/rdfpy-suite/tests/data/${fixture}" || die
		done
	fi
	distutils-r1_python_prepare_all
}

python_test() {
	cd "${T}/rdfpy-suite" || die
	eunittest
}
