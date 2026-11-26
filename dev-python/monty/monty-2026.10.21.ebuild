# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Stdlib supplement and helpers used across the pymatgen family"
HOMEPAGE="
	https://github.com/materialyzeai/monty/
	https://pypi.org/project/monty/
"
# The sdist ships no tests; take them from the tagged commit.
MY_TEST_COMMIT=ff306fbe3ace85f892a5a9a428eb432d9a17fac4
SRC_URI+="
	test? (
		https://github.com/materialyzeai/monty/archive/${MY_TEST_COMMIT}.tar.gz
			-> ${P}-tests.gh.tar.gz
	)
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

RDEPEND="
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/ruamel-yaml[${PYTHON_USEDEP}]
"

BDEPEND="
	dev-python/setuptools-scm[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

# Needs pytest-benchmark, which only times the helpers.
EPYTEST_IGNORE=( tests/test_benchmarks.py )

src_prepare() {
	distutils-r1_src_prepare
	if use test; then
		cp -r "${WORKDIR}/${PN}-${MY_TEST_COMMIT}/tests" . || die
	fi
}
