# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1

inherit distutils-r1 pypi

DESCRIPTION="CIF + crystal-structure helpers used by xraylarch"
HOMEPAGE="
	https://github.com/xraypy/larixite/
	https://pypi.org/project/larixite/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# Tests require live AMCSD and Materials Project API access.
RESTRICT="test"

# py3Dmol and IPython are guarded imports for notebook display only.
# verified 2026-12-30
RDEPEND="
	>=dev-python/pymatgen-2025.6.14[${PYTHON_SINGLE_USEDEP}]
	>=dev-python/mp-api-0.45.8[${PYTHON_SINGLE_USEDEP}]
	>=dev-python/emmet-core-0.84.9[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
		dev-python/xraydb[${PYTHON_USEDEP}]
		>=dev-python/sqlalchemy-2[${PYTHON_USEDEP}]
		dev-python/requests[${PYTHON_USEDEP}]
		>=dev-python/pydantic-2[${PYTHON_USEDEP}]
		>=sci-libs/spglib-2.5[python,${PYTHON_USEDEP}]
	')
"

BDEPEND="
	$(python_gen_cond_dep '>=dev-python/setuptools-scm-6.2[${PYTHON_USEDEP}]')
"

PATCHES=( "${FILESDIR}/${PN}-2026.2.0-bundled-db-read-only.patch" )
