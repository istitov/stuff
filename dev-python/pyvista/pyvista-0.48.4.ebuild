# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1

inherit distutils-r1 pypi

DESCRIPTION="3D plotting and mesh analysis through a streamlined Pythonic interface to VTK"
HOMEPAGE="
	https://github.com/pyvista/pyvista
	https://pypi.org/project/pyvista/
	https://docs.pyvista.org/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Match VTK >=9.2.2,<9.7; excluded 9.4.0/9.4.1 are absent from ::gentoo.
RDEPEND="
	>=sci-libs/vtk-9.2.2[python,${PYTHON_SINGLE_USEDEP}]
	<sci-libs/vtk-9.7.0[python,${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/cyclopts-4.0.0[${PYTHON_USEDEP}]
		>=dev-python/matplotlib-3.0.1[${PYTHON_USEDEP}]
		>=dev-python/numpy-1.21.0[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/pooch[${PYTHON_USEDEP}]
		>=dev-python/scooby-0.5.1[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.10[${PYTHON_USEDEP}]
	')
"

BDEPEND="
	$(python_gen_cond_dep '
		>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
	')
"

EPYTEST_PLUGINS=()

distutils_enable_tests pytest

# The sdist lacks the tests' helper modules, and the suite needs the
# unpackaged pytest-cases and pytest-pyvista plugins, so collection
# aborts. verified 2026-11-26
RESTRICT="test"
