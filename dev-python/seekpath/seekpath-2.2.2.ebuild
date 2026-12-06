# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_USE_PEP517=flit
inherit distutils-r1 pypi

TEST_COMMIT=972a411a88ff931e6ac1c8d77b69f378a1b09dc6
SRC_URI+="
	test? ( https://github.com/materialscloud-org/seekpath/archive/${TEST_COMMIT}.tar.gz -> ${P}-tests.gh.tar.gz )
"

DESCRIPTION="Obtain and visualize k-vector coefficients and obtain band paths"
HOMEPAGE="https://seekpath.readthedocs.io/en/latest/"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
RESTRICT="mirror"

RDEPEND="
	$(python_gen_cond_dep '
		>=sci-libs/spglib-1.14.1[python,${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
	')
"
# Upstream's flit_core <4 build cap is flit's boilerplate: the wheel
# builds the same on flit_core 4.2.0, apart from dist-info metadata,
# so the cap is not carried. verified 2026-12-05
BDEPEND="${RDEPEND}
	$(python_gen_cond_dep '
		>=dev-python/flit-core-3.4[${PYTHON_USEDEP}]
	')
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	cd "${T}" || die
	epytest --import-mode=importlib "${WORKDIR}/seekpath-${TEST_COMMIT}/tests"
}
