# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Maintained fork of the pure-Python CPU information library"
HOMEPAGE="
	https://github.com/akx/py-cpuinfo2
	https://pypi.org/project/py-cpuinfo2/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

# Both distributions install the cpuinfo module.
RDEPEND="!dev-python/py-cpuinfo"
BDEPEND="test? ( >=dev-python/pytest-8.4.2[${PYTHON_USEDEP}] )"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest
