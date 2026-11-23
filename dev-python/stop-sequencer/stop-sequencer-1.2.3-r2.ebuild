# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1

# Preserve the dashed PyPI sdist name.
PYPI_NO_NORMALIZE=1

inherit distutils-r1 pypi

DESCRIPTION="Stop-sequence support for Hugging Face Transformers generation"
HOMEPAGE="
	https://github.com/hyunwoongko/stop-sequencer
	https://pypi.org/project/stop-sequencer/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Both modules import torch directly, while transformers does not enable its
# torch dependency by default. verified 2026-07-27
RDEPEND="
	sci-ml/pytorch[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/transformers-4.3.0[${PYTHON_SINGLE_USEDEP}]
"

PATCHES=( "${FILESDIR}/stop-sequencer-1.2.3-model-type.patch" )

src_prepare() {
	# Exclude tests/ from package discovery.
	sed -i 's|find_packages()|find_packages(exclude=["tests*"])|' setup.py || die
	distutils-r1_src_prepare
}
