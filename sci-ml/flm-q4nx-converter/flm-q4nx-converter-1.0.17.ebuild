# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )

inherit optfeature python-single-r1

# Since its flm-dev-kit/ opened, FastFlowLM carries the converter in its own
# tree, ahead of the separate FLM_Q4NX_Converter repository; versions follow
# the FastFlowLM release whose models it converts. verified 2026-12-14
DESCRIPTION="Convert GGUF fine-tunes to FastFlowLM's Q4NX format for the Ryzen AI NPU"
HOMEPAGE="https://github.com/ROCm/FastFlowLM"
SRC_URI="
	https://github.com/ROCm/FastFlowLM/archive/refs/tags/v${PV}.tar.gz
		-> fastflowlm-${PV}.tar.gz
"
S="${WORKDIR}/FastFlowLM-${PV}/flm-dev-kit/FLM_Q4NX_Converter"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# Taken from the imports of convert.py, q4nx and the vision verifiers.
# Upstream's requirements.txt also pins transformers and huggingface-hub,
# which only the check scripts use. verified 2026-12-14
RDEPEND="
	${PYTHON_DEPS}
	sci-ml/pytorch[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		dev-python/einops[${PYTHON_USEDEP}]
		dev-python/gguf[${PYTHON_USEDEP}]
		dev-python/mpmath[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		sci-ml/safetensors[${PYTHON_USEDEP}]
	')
"
# python_optimize runs the interpreter at build time.
BDEPEND="${PYTHON_DEPS}"

PATCHES=(
	# Find the layout configs from any working directory.
	"${FILESDIR}/${PN}-1.0.16-configs-path.patch"
	# Dense Qwen3.5 output lacks tensors FastFlowLM requires (issue #22).
	# https://github.com/ROCm/FLM_Q4NX_Converter/pull/23, open 2026-12-21
	"${FILESDIR}/${PN}-1.0.16-qwen35-prefill-copies.patch"
	# tokenizer.json got GGUF part indices instead of SentencePiece scores.
	# Not upstream. verified 2026-12-21
	"${FILESDIR}/${PN}-1.0.16-tokenizer-scores.patch"
)

src_install() {
	# No pyproject.toml upstream, and convert.py is a top-level script that
	# q4nx imports back, so the tree is kept together outside site-packages.
	# --verify-hf runs the vision verifiers from beside convert.py.
	local dest="/usr/share/${PN}"
	insinto "${dest}"
	doins -r convert.py q4nx configs \
		verify_inkling2_vision_q4nx.py verify_minicpm_v_vision_q4nx.py \
		verify_minicpm_v_q4nx.py
	python_optimize "${ED}${dest}"

	newbin - flm-q4nx-convert <<-EOF
	#!/bin/sh
	exec "${PYTHON}" "${EPREFIX}${dest}/convert.py" "\$@"
	EOF

	# Header comparison against the base model's official weights.
	python_doscript "${FILESDIR}/flm-q4nx-check"

	dodoc README.md quant.md
}

pkg_postinst() {
	# The Inkling 2 and DFlash 2 converters quantise to Q4_K through
	# ggml_quantize_chunk(), loaded with ctypes. verified 2026-12-14
	optfeature "Inkling 2 and DFlash 2 conversion (libggml-base.so)" sci-ml/ggml

	elog "flm-q4nx-convert repacks the weights of a GGUF file. It cannot build NPU"
	elog "kernels, so the source must be a fine-tune of a model FastFlowLM ships."
	elog "Compare the result with the base model's official file using"
	elog "flm-q4nx-check, then register it with flm-custom-sync from"
	elog "sci-ml/fastflowlm."
}
