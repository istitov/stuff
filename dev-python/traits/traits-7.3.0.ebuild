# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{13..14} )
DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="Enthought Tool Suite: Explicitly typed attributes for Python"
HOMEPAGE="
	https://github.com/enthought/traits
	https://docs.enthought.com/traits/
	https://pypi.org/project/traits/
"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
IUSE="doc test"
RESTRICT="!test? ( test )"

BDEPEND="
	dev-python/wheel[${PYTHON_USEDEP}]
	doc? ( dev-python/sphinx[${PYTHON_USEDEP}] )
	test? (
		dev-python/defusedxml[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/setuptools[${PYTHON_USEDEP}]
		>=dev-python/sphinx-2.1.0[${PYTHON_USEDEP}]
	)
"

python_test() {
	# Toolkit-selection tests must start without a forced toolkit.
	local -x ETS_TOOLKIT=""
	local -x MPLBACKEND=Agg
	local site="${BUILD_DIR}/install$(python_get_sitedir)"
	cd "${site}" || die
	eunittest -s "${site}/traits" -t "${site}"
}
