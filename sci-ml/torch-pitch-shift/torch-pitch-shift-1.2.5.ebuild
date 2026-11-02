# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="GPU-friendly pitch-shifting for PyTorch tensors"
HOMEPAGE="
	https://github.com/KentoNishi/torch-pitch-shift
	https://pypi.org/project/torch-pitch-shift/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=sci-ml/pytorch-1.7.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/torchaudio-0.7.0[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/primepy-1.3[${PYTHON_USEDEP}]
		>=dev-python/packaging-21.3[${PYTHON_USEDEP}]
	')
"

RESTRICT="test"
