# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Toolkit to optimize ONNX models"
HOMEPAGE="
	https://github.com/inisis/OnnxSlim
	https://pypi.org/project/onnxslim/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	dev-python/colorama[${PYTHON_USEDEP}]
	dev-python/ml-dtypes[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	>=dev-python/sympy-1.13.3[${PYTHON_USEDEP}]
	sci-ml/onnx[${PYTHON_USEDEP}]
"

# conftest.py imports onnxruntime at session end, and upstream's addopts
# pass -n auto. verified 2026-12-27
BDEPEND="
	test? (
		sci-libs/onnxruntime[python,${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=()
EPYTEST_XDIST=1
distutils_enable_tests pytest

python_test() {
	# The other test files export models with torch and timm, run them with
	# onnxruntime, download models, or take a model directory on the
	# command line. Under onnx 1.24 two ModelProto == checks fail although
	# the serialized models are identical; upstream tests below onnx 1.23.
	# verified 2026-12-26
	local EPYTEST_DESELECT=(
		"tests/test_embedded_weights.py::test_in_place_and_returned_model"
		"tests/test_embedded_weights.py::test_constant_weight_round_trip[False]"
	)
	epytest \
		tests/test_embedded_weights.py \
		tests/test_external_weights.py \
		tests/test_graph_validity_regressions.py \
		tests/test_initializer_reuse.py \
		tests/test_shape_folding.py \
		tests/test_streaming.py \
		tests/test_symbolic_shape_handlers.py
}
