# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1

inherit distutils-r1 pypi

MY_PN="pymatgen_core"
DESCRIPTION="Core pieces of the Python Materials Genomics library (pymatgen)"
HOMEPAGE="
	https://github.com/materialsproject/pymatgen/
	https://pypi.org/project/pymatgen-core/
"
SRC_URI="$(pypi_sdist_url --no-normalize "${MY_PN}" "${PV}")"
S="${WORKDIR}/${MY_PN}-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# Tests require upstream's separate data repository.
RESTRICT="test"

RDEPEND="
	$(python_gen_cond_dep '
		>=sci-libs/spglib-2.5[python,${PYTHON_USEDEP}]
		>=dev-python/matplotlib-3.8[${PYTHON_USEDEP}]
		>=dev-python/monty-2026.7.16[${PYTHON_USEDEP}]
		>=dev-python/networkx-2.7[${PYTHON_USEDEP}]
		>=dev-python/meteorjson-3.13.0[${PYTHON_USEDEP}]
		<dev-python/meteorjson-4[${PYTHON_USEDEP}]
		>=dev-python/palettable-3.3.3[${PYTHON_USEDEP}]
		>=dev-python/pandas-2[${PYTHON_USEDEP}]
		>=dev-python/scipy-1.13[${PYTHON_USEDEP}]
		>=dev-python/sympy-1.3[${PYTHON_USEDEP}]
		>=dev-python/uncertainties-3.1[${PYTHON_USEDEP}]
		>=dev-python/plotly-6.0[${PYTHON_USEDEP}]
		>=dev-python/joblib-1.3.2[${PYTHON_USEDEP}]
		>=dev-python/lxml-6.1.0[${PYTHON_USEDEP}]
		>=dev-python/bibtexparser-2[${PYTHON_USEDEP}]
		>=dev-python/tabulate-0.9.0[${PYTHON_USEDEP}]
		>=dev-python/tqdm-4.67.3[${PYTHON_USEDEP}]
		>=dev-python/requests-2.32.5[${PYTHON_USEDEP}]
	')
	$(python_gen_cond_dep '
		<dev-python/numpy-3[${PYTHON_USEDEP}]
		>=dev-python/numpy-1.25[${PYTHON_USEDEP}]
	' python3_12)
	$(python_gen_cond_dep '
		<dev-python/numpy-3[${PYTHON_USEDEP}]
		>=dev-python/numpy-2.1[${PYTHON_USEDEP}]
	' python3_{13..14})
"
BDEPEND="
	$(python_gen_cond_dep '
		>=dev-python/cython-3[${PYTHON_USEDEP}]
		>=dev-python/numpy-2.1[${PYTHON_USEDEP}]
		>=dev-python/setuptools-77[${PYTHON_USEDEP}]
		>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
	')
"

PATCHES=(
	# orjson is masked in ::gentoo (bug 988247); use its fork meteorjson,
	# as vllm upstream did. verified 2026-12-12
	"${FILESDIR}/${PN}-2026.12.3-meteorjson.patch"
)
