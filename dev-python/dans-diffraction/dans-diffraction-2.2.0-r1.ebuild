# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYPI_PN=Dans_Diffraction
PYPI_NO_NORMALIZE=1
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="Generate diffracted intensities from crystals"
HOMEPAGE="https://danporter.github.io/Dans_Diffraction/"
LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/numpy-1.10[${PYTHON_USEDEP}]
	>=dev-python/scipy-0.15[${PYTHON_USEDEP}]
	dev-python/matplotlib[${PYTHON_USEDEP}]
"

PATCHES=( "${FILESDIR}/${PN}-2.2.0-print-intensity.patch" )

src_prepare() {
	# NumPy 1.24 removed these aliases for the Python builtin types.
	sed -i -E 's/\bnp\.(float|int|complex)\b/\1/g' \
		Dans_Diffraction/{classes_{crystal,orientation,scattering},functions_{crystallography,general,plotting,scattering},tensor_scattering}.py || die
	distutils-r1_src_prepare
}
