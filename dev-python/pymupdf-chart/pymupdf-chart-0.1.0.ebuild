# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Chart detection and chart-to-table extraction for use with PyMuPDF"
HOMEPAGE="
	https://github.com/pymupdf/pymupdf-chart
	https://pypi.org/project/pymupdf-chart/
"

# The bundled chart_finder.onnx detector is Apache-2.0.
LICENSE="AGPL-3 Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	sci-libs/onnxruntime[python,${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	local EPYTEST_DESELECT=()
	if [[ ${EPYTHON} == python3.14 ]]; then
		EPYTEST_DESELECT+=(
			# The test calls image.copy() without arguments; Python 3.14's
			# Path.copy() requires a target. verified 2026-12-18
			"tests/test_detector.py::test_input_types[pathlike]"
		)
	fi
	# The gpu tests download the chart model from Hugging Face.
	epytest -m "not gpu"
}

pkg_postinst() {
	optfeature_header \
		"chart_to_table needs a CUDA (or ROCm) GPU and downloads its model from Hugging Face on first use:"
	optfeature "chart-to-table extraction (pymupdf4llm use_chart=True)" \
		"sci-ml/pytorch sci-ml/torchvision >=sci-ml/transformers-5.13 sci-ml/huggingface_hub"
}
