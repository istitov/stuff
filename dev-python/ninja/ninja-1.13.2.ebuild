# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=standalone
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python interface and build-file writer for Ninja"
HOMEPAGE="https://github.com/scikit-build/ninja-python-distributions"
SRC_URI="$(pypi_sdist_url) -> ${P}-python.tar.gz"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="dev-build/ninja"
BDEPEND="
	>=dev-build/cmake-3.15
	dev-build/ninja
	>=dev-python/scikit-build-core-0.10[${PYTHON_USEDEP}]
	dev-python/setuptools-scm[${PYTHON_USEDEP}]
	dev-python/hatch-fancy-pypi-readme[${PYTHON_USEDEP}]
	test? ( >=dev-python/importlib-metadata-2[${PYTHON_USEDEP}] )
"

PATCHES=( "${FILESDIR}/${P}-system-executable.patch" )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	local wheels=( "${BUILD_DIR}"/wheel/*.whl )
	[[ ${#wheels[@]} -eq 1 ]] || die "Expected one built wheel"
	local -x NINJA_TEST_WHEEL=${wheels[0]}
	epytest
}
