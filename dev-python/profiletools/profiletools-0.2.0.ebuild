# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

DESCRIPTION="Decorator-based timing and profiling utilities"
HOMEPAGE="
	https://github.com/pbrod/profiletools
	https://pypi.org/project/profiletools/
"
# The PyPI sdist omits tests/helpers.py and the test package initializer.
SRC_URI="https://github.com/pbrod/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.gh.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
IUSE="line-profiler"

RDEPEND="
	line-profiler? ( >=dev-python/line-profiler-4[${PYTHON_USEDEP}] )
"
BDEPEND="
	>=dev-python/setuptools-61.0[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
	test? ( >=dev-python/line-profiler-4[${PYTHON_USEDEP}] )
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest
