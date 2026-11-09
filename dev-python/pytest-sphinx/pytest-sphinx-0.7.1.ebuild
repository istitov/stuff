# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Run Sphinx-style doctests with pytest"
HOMEPAGE="https://pypi.org/project/pytest-sphinx/"

TEST_COMMIT="f470f83ebd9d94ed0213f8744e9ac23b57a1eadb"
SRC_URI+=" test? (
	https://github.com/twmr/${PN}/archive/${TEST_COMMIT}.tar.gz
		-> ${P}-tests.gh.tar.gz
)"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND=">=dev-python/pytest-8.1.1[${PYTHON_USEDEP}]"
BDEPEND="test? ( >=dev-python/sphinx-8.1.3[${PYTHON_USEDEP}] )"

EPYTEST_PLUGINS=( pytest-sphinx )
EPYTEST_PLUGIN_LOAD_VIA_ENV=1
distutils_enable_tests pytest

python_prepare_all() {
	if use test; then
		# PyPI omits the upstream parser fixture used by test_cartopy.
		cp -a "${WORKDIR}/${PN}-${TEST_COMMIT}/tests/testdata" tests/ || die
	fi
	distutils-r1_python_prepare_all
}

python_test() {
	epytest -p pytester
}
