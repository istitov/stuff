# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Set of Python modules for atomistic simulations"
HOMEPAGE="https://wiki.fysik.dtu.dk/ase"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="LGPL-2.1+"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
IUSE="doc examples"
PYTHON_REQ_USE="tk"

PATCHES=(
	"${FILESDIR}/ase-3.28.0-numpy-shape.patch"
	"${FILESDIR}/ase-3.28.0-numpy-views.patch"
	"${FILESDIR}/ase-3.28.0-numpy25-arrays.patch"
	"${FILESDIR}/ase-3.28.0-numpy25-pov-stm.patch"
	"${FILESDIR}/ase-3.28.0-upstream-test-compat.patch"
	"${FILESDIR}/ase-3.28.0-pytest-collections.patch"
)

RDEPEND="${PYTHON_DEPS}
	>=dev-python/numpy-1.21.6[${PYTHON_USEDEP}]
	>=dev-python/scipy-1.8.1[${PYTHON_USEDEP}]
	>=dev-python/matplotlib-3.5.2[${PYTHON_USEDEP}]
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
