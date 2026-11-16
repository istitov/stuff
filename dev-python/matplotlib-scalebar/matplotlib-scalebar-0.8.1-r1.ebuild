# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

MYPN="${PN/_/-}"
MYP="${MYPN}-${PV}"

DESCRIPTION="Artist for matplotlib to display a scale bar"
HOMEPAGE="https://github.com/ppinard/matplotlib-scalebar"
SRC_URI="$(pypi_sdist_url --no-normalize "${MYPN}" "${PV}")"
S=${WORKDIR}/${MYP}

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	dev-python/matplotlib[${PYTHON_USEDEP}]
"

BDEPEND="
	test? ( dev-python/pytest[${PYTHON_USEDEP}]
		dev-python/pytest-cov[${PYTHON_USEDEP}]
		dev-util/ruff
	)
"

PATCHES=( "${FILESDIR}/${P}-test-apis.patch" )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	local testdir="${T}/tests-${EPYTHON}"
	mkdir -p "${testdir}" || die
	cp "${S}"/matplotlib_scalebar/test_*.py "${testdir}/" || die
	cd "${testdir}" || die
	MPLBACKEND=Agg epytest
}

src_prepare() {
	# Update versioneer's ConfigParser APIs for Python 3.12.
	grep -qF 'SafeConfigParser' versioneer.py || die "SafeConfigParser anchor moved"
	grep -qF '.readfp(' versioneer.py || die "readfp anchor moved"
	sed -i -e 's/SafeConfigParser/ConfigParser/g' \
		-e 's/\.readfp(/.read_file(/g' versioneer.py || die
	distutils-r1_src_prepare
}
