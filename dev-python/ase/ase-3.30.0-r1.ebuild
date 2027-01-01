# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Set of Python modules for atomistic simulations"
HOMEPAGE="https://wiki.fysik.dtu.dk/ase"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="LGPL-2.1+"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
IUSE="doc examples"
PYTHON_REQ_USE="tk"

RDEPEND="${PYTHON_DEPS}
	>=dev-python/numpy-1.24[${PYTHON_USEDEP}]
	>=dev-python/scipy-1.10[${PYTHON_USEDEP}]
	>=dev-python/matplotlib-3.7[${PYTHON_USEDEP}]
	dev-python/psycopg[${PYTHON_USEDEP}]
	"
BDEPEND="
	>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
	test? (
		>=dev-python/pytest-7.4.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-xdist-3.2.0[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-xdist )
distutils_enable_tests pytest

python_test() {
	# SciPy 1.18.1 uses numpy.isfortran in norm(). Keep NumPy 2.6's
	# warning visible without failing cell optimization. Verified 2026-12-31.
	epytest -W 'default:numpy.isfortran is deprecated:DeprecationWarning:scipy.linalg._misc'
}
