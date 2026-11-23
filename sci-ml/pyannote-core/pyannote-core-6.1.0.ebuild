# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )
PYPI_PN="pyannote.core"

inherit distutils-r1 pypi

DESCRIPTION="Data structures for temporal segments with attached labels"
HOMEPAGE="
	https://pyannote.github.io/pyannote-core/
	https://github.com/pyannote/pyannote-core
	https://pypi.org/project/pyannote-core/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

BDEPEND="
	>=dev-python/hatchling-1.32.0[${PYTHON_USEDEP}]
	dev-python/hatch-vcs[${PYTHON_USEDEP}]
	test? (
		>=dev-python/matplotlib-3.10.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-8.3.4[${PYTHON_USEDEP}]
		>=dev-python/scipy-1.15.1[${PYTHON_USEDEP}]
	)
"

# Upstream lists SciPy only in its test extra, but the installed clustering
# and distance utilities import it at module load.
RDEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	>=dev-python/pandas-2.2.3[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	>=dev-python/sortedcontainers-2.4.0[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

PATCHES=( "${FILESDIR}/${P}-hatchling-floor.patch" )

python_test() {
	local -x MPLBACKEND=Agg
	epytest
}
