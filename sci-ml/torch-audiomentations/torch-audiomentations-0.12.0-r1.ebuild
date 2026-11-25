# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

PATCHES=( "${FILESDIR}/${P}-audio-metadata.patch" )

DESCRIPTION="Fast, differentiable, GPU-friendly audio augmentations for PyTorch"
HOMEPAGE="
	https://github.com/iver56/torch-audiomentations
	https://pypi.org/project/torch-audiomentations/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# PyYAML supports the optional config loader and is absent from core imports.
RDEPEND="
	>=sci-ml/pytorch-1.7.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/torchaudio-0.9.0[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/julius-0.3[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/julius-0.2.3[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/torch-pitch-shift-1.2.2[${PYTHON_SINGLE_USEDEP}]
"
BDEPEND="
	$(python_gen_cond_dep '
		dev-python/wheel[${PYTHON_USEDEP}]
	')
"

RESTRICT="test"

python_prepare_all() {
	# The release archive uses CRLF in this file; the upstream tag uses LF.
	local src=torch_audiomentations/utils/io.py
	sed 's/\r$//' "${src}" > "${T}/io.py" || die
	cat "${T}/io.py" > "${src}" || die
	distutils-r1_python_prepare_all
}
