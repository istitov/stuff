# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
DISTUTILS_SINGLE_IMPL=1
# kornia-rs-bin limits supported implementations.
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Differentiable computer vision library for PyTorch"
HOMEPAGE="
	https://github.com/kornia/kornia
	https://pypi.org/project/kornia/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=sci-ml/pytorch-2.5.1[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/kornia-rs-bin-0.2.0[${PYTHON_USEDEP}]
	')
"

pkg_postinst() {
	# 0.10.0 made NumPy an optional, lazily imported "io" extra.
	# verified 2026-12-28
	optfeature "image file I/O and NumPy conversions" \
		"dev-python/numpy sci-ml/pytorch[numpy]"
	optfeature "ONNX model support" \
		"sci-ml/onnx sci-libs/onnxruntime[python] dev-python/onnxscript"
}
