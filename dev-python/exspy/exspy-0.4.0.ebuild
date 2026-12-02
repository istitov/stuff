# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{13..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 virtualx pypi

DESCRIPTION="EELS and EDS analysis with the HyperSpy framework"
HOMEPAGE="https://github.com/hyperspy/exspy"
SRC_URI="
	$(pypi_sdist_url "${PN}" "${PV}")
	test? (
		https://zenodo.org/records/6599071/files/Segger_Guzzinati_Kohl_1.0.0.gos
		https://zenodo.org/records/7645765/files/Segger_Guzzinati_Kohl_1.5.0.gosh
		https://zenodo.org/records/12800856/files/Dirac_GOS_compact.gosh
	)
"

LICENSE="GPL-3+ test? ( CC-BY-4.0 )"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="doc test"

RDEPEND="
	>=dev-python/hyperspy-2.6.0[${PYTHON_USEDEP}]
	dev-python/dask[${PYTHON_USEDEP}]
	dev-python/lazy-loader[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	dev-python/matplotlib[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pint[${PYTHON_USEDEP}]
	dev-python/pooch[${PYTHON_USEDEP}]
	dev-python/prettytable[${PYTHON_USEDEP}]
	dev-python/requests[${PYTHON_USEDEP}]
	>=dev-python/rosettasciio-0.16.0[${PYTHON_USEDEP}]
	dev-python/traits[${PYTHON_USEDEP}]
"

BDEPEND="
	>=dev-python/setuptools-77[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
	test? (
		${RDEPEND}
		>=dev-python/pytest-5[${PYTHON_USEDEP}]
		dev-python/pytest-mpl[${PYTHON_USEDEP}]
		dev-python/pytest-xdist[${PYTHON_USEDEP},-test]
		dev-python/pytest-rerunfailures[${PYTHON_USEDEP}]
		dev-python/pytest-timeout[${PYTHON_USEDEP},-test]
	)
"

src_unpack() {
	unpack "${P}.tar.gz"
}

python_test() {
	local -x XDG_CACHE_HOME="${T}/cache-${EPYTHON}"
	local entry cache_name
	local -a gos_files=(
		6599071/Segger_Guzzinati_Kohl_1.0.0.gos
		7645765/Segger_Guzzinati_Kohl_1.5.0.gosh
		12800856/Dirac_GOS_compact.gosh
	)
	mkdir -p "${XDG_CACHE_HOME}/pooch" || die
	for entry in "${gos_files[@]}"; do
		cache_name=$( "${EPYTHON}" -c \
			'import pooch, sys; print(pooch.utils.unique_file_name(sys.argv[1]))' \
			"https://zenodo.org/records/${entry%/*}/files/${entry#*/}" ) || die
		cp "${DISTDIR}/${entry#*/}" "${XDG_CACHE_HOME}/pooch/${cache_name}" || die
	done
	virtx epytest
}
