# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Author ONNX functions and models using a subset of Python"
HOMEPAGE="
	https://microsoft.github.io/onnxscript/
	https://github.com/microsoft/onnxscript
	https://pypi.org/project/onnxscript/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
# The sdist ships no tests. verified 2026-12-26

RDEPEND="
	dev-python/ml-dtypes[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	>=dev-python/onnx-ir-0.1.16[${PYTHON_USEDEP}]
	<dev-python/onnx-ir-2[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	>=dev-python/typing-extensions-4.10[${PYTHON_USEDEP}]
	>=sci-ml/onnx-1.17[${PYTHON_USEDEP}]
"

python_compile() {
	# Without it setup.py appends .dev<today> to the version and asks git
	# for a commit. verified 2026-12-26
	local -x ONNX_SCRIPT_RELEASE=1
	distutils-r1_python_compile
}
