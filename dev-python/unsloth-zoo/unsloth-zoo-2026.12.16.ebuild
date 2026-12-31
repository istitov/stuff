# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )
PYPI_PN="unsloth_zoo"
PYPI_NO_NORMALIZE=1

inherit distutils-r1 pypi

DESCRIPTION="Utilities for Unsloth model training"
HOMEPAGE="
	https://github.com/unslothai/unsloth-zoo
	https://pypi.org/project/unsloth-zoo/
"

# LICENSE and COPYING cover different modules. pad_token.py is AGPL-3-only.
# _vendored/NOTICE lists FLA, vLLM and attention-gym. Verified 2026-12-31.
LICENSE="AGPL-3 AGPL-3+ Apache-2.0 BSD LGPL-3+ MIT"
SLOT="0"
KEYWORDS="~amd64"

# Tests require model downloads and supported accelerator hardware.
RESTRICT="test"

# Upstream also excludes datasets 4.0.*, 4.1.0, 4.4.* and 4.5.0; none of
# those is in ::gentoo or this overlay. verified 2026-10-13
# 2026.11.12 raised the datasets ceiling from <5.0.0 to <=5.2.0.
# verified 2026-11-25
# 2026.12.5 raised the trl ceiling from <=1.19.0 to <=1.20.0.
# verified 2026-12-10
# 2026.12.8 raised the transformers ceiling from <=5.18.0 to <=5.27.1; the
# releases it still excludes are not packaged. verified 2026-12-17
# 2026.12.13 raised the torch ceiling from <2.16.0 to <2.17.0.
# verified 2026-12-25
# 2026.12.14 dropped hf_transfer, which it only enables with
# huggingface_hub 0.x, and msgspec, which only its vLLM path imports and
# vLLM itself requires. verified 2026-12-28
RDEPEND="
	>=dev-python/cut-cross-entropy-25.1.1[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/accelerate-0.34.1[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/datasets-3.4.1[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/datasets-5.2.1[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/huggingface_hub-0.34[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/peft-0.18[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/pytorch-2.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/pytorch-2.17[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/torchao-0.13[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/transformers-4.52.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/transformers-5.27.2[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/trl-0.18.2[${PYTHON_SINGLE_USEDEP}]
	|| (
		<sci-ml/trl-1.20.0[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/trl-1.20.0[${PYTHON_SINGLE_USEDEP}]
	)
	$(python_gen_cond_dep '
		>=dev-python/certifi-2026.10.19[${PYTHON_USEDEP}]
		dev-python/einops[${PYTHON_USEDEP}]
		dev-python/filelock[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		>=dev-python/packaging-24.1[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/protobuf[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/regex[${PYTHON_USEDEP}]
		>=dev-python/requests-2.32.4[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
		>=virtual/triton-3[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
		>=dev-python/wheel-0.42[${PYTHON_USEDEP}]
		>=sci-ml/sentencepiece-0.2[${PYTHON_USEDEP}]
	')
"
BDEPEND="
	$(python_gen_cond_dep '
		~dev-python/setuptools-84.2.1[${PYTHON_USEDEP}]
		~dev-python/setuptools-scm-10.3.4[${PYTHON_USEDEP}]
	')
"
