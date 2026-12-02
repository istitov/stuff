# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1
inherit distutils-r1

DESCRIPTION="State-of-the-art Machine Learning for JAX, PyTorch and TensorFlow"
HOMEPAGE="
	https://pypi.org/project/transformers/
	https://huggingface.co/
"
SRC_URI="https://github.com/huggingface/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.gh.tar.gz"

# Kept for sci-ml/unsloth and dev-python/unsloth-zoo, which cap transformers
# at <=5.18.0. ::gentoo's 5.18.0-r1 is multi-impl and needs ::gentoo's
# tokenizers, which conflicts with this overlay's single-impl tokenizers;
# -r90 outranks it and builds against the overlay's. 5.18.0's setup.py
# differs from 5.19.0's only in a dev-extra pandas pin. verified 2026-11-26
LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="test torch"

# HTTP errors come from huggingface_hub.utils.httpx, which is httpx on 1.31+
# and httpx2 on 2.x, so upstream's <3 bound holds. verified 2026-10-01
RDEPEND="
	>=sci-ml/huggingface_hub-1.31.0[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/huggingface_hub-3
	>=sci-ml/tokenizers-0.23.1[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/tokenizers-0.24
	$(python_gen_cond_dep '
		dev-python/filelock[${PYTHON_USEDEP}]
		>=dev-python/numpy-1.17[${PYTHON_USEDEP}]
		>=dev-python/packaging-20[${PYTHON_USEDEP}]
		>=dev-python/pyyaml-5.1[${PYTHON_USEDEP}]
		>=dev-python/regex-2025.10.22[${PYTHON_USEDEP}]
		>=dev-python/tqdm-4.60[${PYTHON_USEDEP}]
		dev-python/typer[${PYTHON_USEDEP}]
		>=sci-ml/safetensors-0.8.0[${PYTHON_USEDEP}]
	')
	torch? (
		>=sci-ml/accelerate-1.1.0[${PYTHON_SINGLE_USEDEP}]
		sci-ml/caffe2[${PYTHON_SINGLE_USEDEP}]
		>=sci-ml/pytorch-2.5[${PYTHON_SINGLE_USEDEP}]
	)
"
# The model tests load with device_map, which needs accelerate even when
# USE=torch is off. verified 2026-09-16
# caffe2 before 2.13.0-r92 was built RelWithDebInfo, which strips
# -DNDEBUG and leaves torch's debug asserts live; the model tests then
# abort in libtorch_python. # verified 2026-09-20
BDEPEND="test? (
	$(python_gen_cond_dep '
		>=dev-python/parameterized-0.9[${PYTHON_USEDEP}]
	')
	>=sci-ml/accelerate-1.1.0[${PYTHON_SINGLE_USEDEP}]
	sci-ml/datasets[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/caffe2-2.13.0-r92[distributed]
)"

EPYTEST_PLUGINS=( pytest-xdist )
distutils_enable_tests pytest

python_test() {
	local EPYTEST_DESELECT=(
		# Optional dev-python/blobfile is not packaged.
		tests/models/gpt2/test_tokenization_gpt2.py::GPT2TokenizationTest::test_tokenization_tiktoken
	)
	local EPYTEST_IGNORE=()
	# Each tokenization module downloads its reference tokenizer from
	# huggingface.co during class setup, so none of its tests can run
	# behind the network sandbox. With it off they pass, so drop them
	# only when it is on. verified 2026-09-16
	if has network-sandbox ${FEATURES}; then
		EPYTEST_IGNORE+=(
			tests/models/bert/test_tokenization_bert.py
			tests/models/distilbert/test_tokenization_distilbert.py
			tests/models/gpt2/test_tokenization_gpt2.py
			tests/models/roberta/test_tokenization_roberta.py
		)
	fi
	# The padding-free comparisons (eager and sdpa variants) are not
	# deterministic on CPU: identical runs pass or fail, and bert and roberta
	# have each failed. verified 2026-11-26
	epytest -n auto --maxprocesses=8 --dist loadfile \
		-k 'not padding_matches_padding_free_with_position_ids' \
		tests/models/bert \
		tests/models/gpt2 \
		tests/models/roberta \
		tests/models/distilbert
}
