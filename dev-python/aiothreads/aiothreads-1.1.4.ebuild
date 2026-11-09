# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Glue between asynchronous and threaded Python code"
HOMEPAGE="
	https://github.com/mosquito/aiothreads
	https://pypi.org/project/aiothreads/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

BDEPEND="
	test? (
		>=dev-python/async-timeout-5.0.1[${PYTHON_USEDEP}]
		>=dev-python/pytest-8.4.1[${PYTHON_USEDEP}]
		>=dev-python/pytest-asyncio-1.1.0[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-asyncio )
distutils_enable_tests pytest

python_test() {
	# Coverage reporting is not needed to execute the upstream tests.
	epytest -o addopts=
}
