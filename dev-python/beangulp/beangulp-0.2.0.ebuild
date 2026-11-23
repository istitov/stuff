# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Importers framework for Beancount"
HOMEPAGE="
	https://github.com/beancount/beangulp
	https://pypi.org/project/beangulp/
"

TEST_COMMIT=c312969913e1db16498725f84e3fe4ae71a35a21
TEST_URI="https://raw.githubusercontent.com/beancount/beangulp/${TEST_COMMIT}/beangulp/file_type_testdata"
SRC_URI+=" test? (
	${TEST_URI}/example.gz -> ${P}-example.gz
	${TEST_URI}/example.bz2 -> ${P}-example.bz2
)"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=app-office/beancount-2.3.5[${PYTHON_USEDEP}]
	dev-python/beautifulsoup4[${PYTHON_USEDEP}]
	dev-python/chardet[${PYTHON_USEDEP}]
	>=dev-python/click-8.1[${PYTHON_USEDEP}]
	dev-python/lxml[${PYTHON_USEDEP}]
	>=dev-python/python-magic-0.4.12[${PYTHON_USEDEP}]
"

BDEPEND="test? ( dev-python/petl[${PYTHON_USEDEP}] )"

EPYTEST_PLUGINS=()

distutils_enable_tests pytest

python_prepare_all() {
	# Bare find={} also installs examples and tools; limit discovery to beangulp.
	grep -q '^find = {}$' pyproject.toml || die "package-discovery stanza moved"
	sed -i \
		-e 's/^\[tool\.setuptools\.packages\]$/[tool.setuptools.packages.find]/' \
		-e 's/^find = {}$/include = ["beangulp*"]/' \
		pyproject.toml || die
	distutils-r1_python_prepare_all
}

src_unpack() {
	# Preserve the compressed bytes for MIME detection.
	unpack "${P}.tar.gz"
}

python_test() {
	local ext
	for ext in gz bz2; do
		cp "${DISTDIR}/${P}-example.${ext}" "beangulp/file_type_testdata/example.${ext}" || die
	done
	epytest
	rm beangulp/file_type_testdata/example.{gz,bz2} || die
}
