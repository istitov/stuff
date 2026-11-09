# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Benchmark fixture and reporting tools for pytest"
HOMEPAGE="
	https://github.com/ionelmc/pytest-benchmark
	https://pypi.org/project/pytest-benchmark/
"

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/py-cpuinfo2-10.1[${PYTHON_USEDEP}]
	>=dev-python/pytest-8.1[${PYTHON_USEDEP}]
"
BDEPEND=">=dev-python/setuptools-80[${PYTHON_USEDEP}]"

# The complete suite includes notebook and external-service integrations.
RESTRICT="test"
