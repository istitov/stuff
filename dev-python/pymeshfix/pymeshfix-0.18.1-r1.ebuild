# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python (nanobind) bindings to MeshFix: repair triangular meshes"
HOMEPAGE="
	https://github.com/pyvista/pymeshfix
	https://pypi.org/project/pymeshfix/
"

# The wrapper is permissive but the bundled MeshFix C++ (src/) is GPL-3.
LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	dev-python/numpy[${PYTHON_USEDEP}]
"
# CMake finds system nanobind; MeshFix remains bundled.
BDEPEND="
	>=dev-python/nanobind-1.3.2[${PYTHON_USEDEP}]
	>=dev-python/scikit-build-core-0.4.3[${PYTHON_USEDEP}]
"
