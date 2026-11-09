# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="The bidirectional mapping library for Python"
HOMEPAGE="
	https://github.com/jab/bidict
	https://pypi.org/project/bidict/
"

TEST_COMMIT="636f5a610f0e0b9a1e056fc72b688720c114403b"
SRC_URI+=" test? (
	https://github.com/jab/${PN}/archive/${TEST_COMMIT}.tar.gz -> ${P}-tests.gh.tar.gz
)"

LICENSE="MPL-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

BDEPEND="
	test? (
		dev-python/sortedcollections[${PYTHON_USEDEP}]
		dev-python/sortedcontainers[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.2[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( hypothesis pytest-benchmark pytest-sphinx )
EPYTEST_XDIST=1
distutils_enable_tests pytest

python_prepare_all() {
	if use test; then
		# The sdist omits the release's tests and doctest configuration.
		cp -a "${WORKDIR}/${PN}-${TEST_COMMIT}"/{tests,docs,pytest.ini} . || die
	fi
	distutils-r1_python_prepare_all
}
