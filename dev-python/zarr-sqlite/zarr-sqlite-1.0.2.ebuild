# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=uv-build
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Single-file Zarr v3 dataset store using SQLite"
HOMEPAGE="
	https://github.com/auxym/zarr-sqlite-python
	https://pypi.org/project/zarr-sqlite/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/zarr-3.2.1[${PYTHON_USEDEP}]
"
