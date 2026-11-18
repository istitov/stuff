# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=pdm-backend
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="NumPy-based PLY (Polygon File Format) reader/writer"
HOMEPAGE="
	https://github.com/dranjan/python-plyfile
	https://pypi.org/project/plyfile/
"

LICENSE="GPL-3+"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND=">=dev-python/numpy-2.0[${PYTHON_USEDEP}]"
