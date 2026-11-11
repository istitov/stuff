# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

# Supply the version because GitHub archives lack SCM metadata.
export SETUPTOOLS_SCM_PRETEND_VERSION_FOR_LANGCODES="${PV}"

BDEPEND="
	>=dev-python/setuptools-60[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8.0[${PYTHON_USEDEP}]
	test? ( >=dev-python/language-data-1.2[${PYTHON_USEDEP}] )
"

DESCRIPTION="Tools for language codes (BCP 47, IETF / RFC 5646)"
HOMEPAGE="
	https://github.com/georgkrause/langcodes
	https://pypi.org/project/langcodes/
"
SRC_URI="https://github.com/georgkrause/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.gh.tar.gz"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	# Population doctests describe a fixed dataset, not changing CLDR estimates.
	[[ ! -e conftest.py ]] || die "Unexpected upstream conftest.py"
	cp "${FILESDIR}/${P}-population-conftest.py" conftest.py || die
	distutils-r1_python_prepare_all
}
