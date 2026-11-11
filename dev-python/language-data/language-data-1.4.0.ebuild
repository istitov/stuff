# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Supplementary language names and population data for langcodes"
HOMEPAGE="https://github.com/georgkrause/language_data https://pypi.org/project/language-data/"
SRC_URI+="
	https://raw.githubusercontent.com/unicode-org/cldr/release-40/unicode-license.txt -> ${P}-unicode-dfs-2016.txt
	https://raw.githubusercontent.com/unicode-org/cldr/release-47/LICENSE -> ${P}-unicode-3.txt
"

LICENSE="MIT Unicode-DFS-2016 Unicode-3.0"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND=">=dev-python/marisa-trie-1.1.0[${PYTHON_USEDEP}]"
BDEPEND="
	>=dev-python/setuptools-60[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8.0[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# The upstream resource-path check expects the package parent as cwd.
	cd "${BUILD_DIR}/install$(python_get_sitedir)" || die
	epytest "${S}/test"
}

python_install_all() {
	distutils-r1_python_install_all
	dodoc "${DISTDIR}/${P}-unicode-dfs-2016.txt" "${DISTDIR}/${P}-unicode-3.txt"
}
