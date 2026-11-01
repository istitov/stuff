# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

EPYTEST_PLUGINS=()

DESCRIPTION="Draws ASCII trees"
HOMEPAGE="https://github.com/mbr/asciitree"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

BDEPEND="
	>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
"

distutils_enable_tests pytest
