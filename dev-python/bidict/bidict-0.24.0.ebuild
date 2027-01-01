# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=uv-build
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="The bidirectional mapping library for Python"
HOMEPAGE="
	https://github.com/jab/bidict
	https://pypi.org/project/bidict/
"

TEST_COMMIT="a4b3e2da0fb97677b46e9df0c3d7b31fcaa98af6"
SRC_URI+=" test? (
	https://github.com/jab/${PN}/archive/${TEST_COMMIT}.tar.gz -> ${P}-tests.gh.tar.gz
)"

LICENSE="MPL-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

BDEPEND="
	test? (
		>=dev-python/pytest-9[${PYTHON_USEDEP}]
		dev-python/sortedcollections[${PYTHON_USEDEP}]
		dev-python/sortedcontainers[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.10[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( hypothesis pytest-sphinx )
EPYTEST_XDIST=1
distutils_enable_tests pytest

python_prepare_all() {
	if use test; then
		# Retain the sdist's build metadata and restore release test inputs.
		cp -a "${WORKDIR}/${PN}-${TEST_COMMIT}"/{tests,docs} . || die
		eapply "${FILESDIR}/${P}-python315-popitem.patch"
	fi
	distutils-r1_python_prepare_all
}
