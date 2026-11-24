# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1

inherit distutils-r1 pypi

DESCRIPTION="Crystal structure and materials analysis tools for Python"
HOMEPAGE="
	https://github.com/materialsproject/pymatgen/
	https://pypi.org/project/pymatgen/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/pymatgen-core-2026.9.23[${PYTHON_SINGLE_USEDEP}]
"
BDEPEND="$(python_gen_cond_dep '
	>=dev-python/cython-0.29.23[${PYTHON_USEDEP}]
	>=dev-python/numpy-2.1.0[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77.0.0[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
')"

src_prepare() {
	# Both distributions declare pmg. Install the command from pymatgen-core only.
	grep -qF 'pmg = "pymatgen.cli.pmg:main"' pyproject.toml ||
		die "pmg script anchor moved"
	sed -i -e '/^pmg = "pymatgen\.cli\.pmg:main"$/d' pyproject.toml || die
	distutils-r1_src_prepare
}
