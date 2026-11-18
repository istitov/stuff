# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python bindings for xatlas mesh parameterization / UV unwrapping"
HOMEPAGE="
	https://github.com/mworchel/xatlas-python
	https://pypi.org/project/xatlas/
"

LICENSE="BSD MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# The native API takes and returns NumPy arrays via the bundled pybind11.
RDEPEND="dev-python/numpy[${PYTHON_USEDEP}]"
