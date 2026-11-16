# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=hatchling
inherit distutils-r1 pypi

DESCRIPTION="Artist for matplotlib to display a scale bar"
HOMEPAGE="https://github.com/ppinard/matplotlib-scalebar"

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	dev-python/matplotlib[${PYTHON_USEDEP}]
"

BDEPEND="
	test? ( dev-python/pytest[${PYTHON_USEDEP}]
		dev-python/pytest-cov[${PYTHON_USEDEP}]
		dev-util/ruff
	)
	dev-python/hatch-vcs[${PYTHON_USEDEP}]
"

PATCHES=( "${FILESDIR}/${P}-renderer-metrics.patch" )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	local testdir="${T}/tests-${EPYTHON}"
	mkdir -p "${testdir}" || die
	cp "${S}"/tests/test_*.py "${testdir}/" || die
	cd "${testdir}" || die
	MPLBACKEND=Agg epytest
}
