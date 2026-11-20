# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Module for fast computation of 2D and 3D radial distribution functions"
HOMEPAGE="https://github.com/by256/rdfpy"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
# Since 2.0.0, matplotlib is examples-only; core needs SciPy >=1.9 for workers.
# Verified 2026-08-05.
RDEPEND="
	>=dev-python/scipy-1.9[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-61[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

distutils_enable_tests unittest

python_prepare_all() {
	# Keep the generic tests package out of setuptools' package discovery.
	mkdir -p "${T}/rdfpy-suite" || die
	mv tests "${T}/rdfpy-suite/" || die
	distutils-r1_python_prepare_all
}

python_test() {
	cd "${T}/rdfpy-suite" || die
	eunittest
}
