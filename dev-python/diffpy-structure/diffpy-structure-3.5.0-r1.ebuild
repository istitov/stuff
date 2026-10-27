# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYPI_PN="${PN/-/.}"
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="Crystal structure container and parsers for structure formats"
HOMEPAGE="https://github.com/diffpy/diffpy.structure"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	>=dev-python/numpy-1.5.1[${PYTHON_USEDEP}]
	dev-python/diffpy-utils[${PYTHON_USEDEP}]
	sci-libs/pycifrw[${PYTHON_USEDEP}]
"
BDEPEND=">=dev-python/setuptools-62.0[${PYTHON_USEDEP}]"

src_prepare() {
	# Pin the version in the VCS-less sdist without dropping dependency metadata.
	grep -qE '^dynamic[[:space:]]*=' pyproject.toml || die "dynamic anchor moved"
	grep -qF '[project]' pyproject.toml || die "project anchor moved"
	sed -i -e '/^dynamic[[:space:]]*=/c\dynamic = ["dependencies"]' \
		-e "/^\[project\]$/a version = \"${PV}\"" \
		pyproject.toml || die
	distutils-r1_src_prepare
}

python_install_all() {
	distutils-r1_python_install_all
	# Share the PEP 420 namespace across diffpy distributions.
	find "${ED}" -path '*/site-packages/diffpy/__init__.py' -delete || die
	find "${ED}" -path '*/site-packages/diffpy/__pycache__/__init__.*' -delete || die
}
