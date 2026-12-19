# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="OS-independent wrapper for shlex and mslex"
HOMEPAGE="
	https://github.com/petamas/oslex
	https://pypi.org/project/oslex/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	<dev-python/mslex-2[${PYTHON_USEDEP}]
	>=dev-python/mslex-1.3.0[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest
