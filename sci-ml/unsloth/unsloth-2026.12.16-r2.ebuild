# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Fine-tune and run large language models efficiently"
HOMEPAGE="
	https://github.com/unslothai/unsloth
	https://pypi.org/project/unsloth/
"
# PyPI withdrew recent sdists; use the monorepo desktop tag whose _version.py
# matches ${PV}. GitHub archives are mutable, so review any Manifest rehash.
# Verified 2026-12-25.
MY_TAG="v0.1.942-beta"
# The wheel's prebuilt Studio UI matches an npm build of the tag byte for byte.
# Repeat that comparison on bumps. Verified 2027-01-02.
SRC_URI="
	https://github.com/unslothai/unsloth/archive/refs/tags/${MY_TAG}.tar.gz -> unsloth-monorepo-${MY_TAG#v}.gh.tar.gz
	studio? ( $(pypi_wheel_url) )
"
S="${WORKDIR}/${PN}-${MY_TAG#v}"

# The wheel always includes the Apache-2.0 core and AGPL-3 CLI/backend.
# The PDF backend ships Fira Code even without USE=studio.
LICENSE="Apache-2.0 AGPL-3 OFL-1.1"
# Runtime packages in studio/frontend/package-lock.json. Verified 2027-01-02.
LICENSE+=" studio? ( 0BSD BSD-2 BSD ISC MIT MPL-2.0 PYTHON Unlicense ZLIB )"
SLOT="0"
KEYWORDS="~amd64"
# Studio runs its FastAPI backend in the system interpreter instead of a
# downloaded venv and serves the prebuilt React UI.
IUSE="studio"

# Both archives include Hellix without clear redistribution terms.
# Tests need model downloads and accelerator hardware.
RESTRICT="mirror test"

# Studio pins older dependencies. Overlay pymupdf4llm/PyMuPDF 1.28.2 and 2.0
# preserve its to_markdown API but add pymupdf-layout/onnxruntime; accept that
# in-tree dep. ddgs 9.16 retains the used DDGS, engine and exception APIs.
# Verified 2026-10-24.

# The tag's pyproject lists no torch requirement; the torch bound is the one
# the published 2026.11.12 wheel declares. The datasets (4.4.*, 4.5.0) and
# transformers releases upstream excludes are in neither ::gentoo nor this
# overlay. The trl ceiling follows the tag's pyproject and Studio's
# requirements (<=1.20.0). Verified 2026-12-10. 2026.12.10 raised the
# transformers ceiling from 5.18.0 to 5.27.1 and the datasets one from <5.0.0
# to <=5.2.0. verified 2026-12-17
# Studio's huggingface_hub<2 cap forbids transformers >=5.25.0 (which
# requires huggingface_hub >=2.4.0), so the studio branch additionally caps
# transformers below 5.25. verified 2026-12-24
# usearch (HNSW search over large RAG scopes) left the studio extra; Studio
# now pip-installs it on demand, which the system-hnsw patch turns off.
# core/rag/vec_ann.py falls back to exact search, and usearch is not
# packaged. verified 2026-11-20
# Upstream's typer<0.29 (#17319) only lets the Windows installer replace a
# loaded pydantic_core during `unsloth studio setup`; the PR says Linux is
# unaffected. Under typer 0.29.0 every CLI --help works, and the only CLI
# test typer breaks is the import-cost check, because typer 0.29 imports
# pydantic while parsing options, so the cap is left out. verified 2026-11-12

# certifi is not listed: only Studio imports it, inside a try, to hand managed
# engines a CA bundle, and Studio's httpx dependency pulls it in. Gentoo's
# certifi serves the system store, so upstream's >=2026.10.19 floor, meant to
# drop revoked roots, does not apply. verified 2026-11-27

# Studio's microsoft-copilot-sdk (new in 2026.11.13) is not packaged. Only
# the GitHub Copilot provider imports it, lazily and inside a try that
# reports the missing SDK; the rest of Studio runs without it.
# verified 2026-12-02
RDEPEND="
	>=dev-python/unsloth-zoo-2026.12.13[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/accelerate-0.34.1[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/bitsandbytes-0.45.5[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/datasets-3.4.1[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/datasets-5.2.1[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/diffusers-0.39.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/huggingface_hub-0.34[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/peft-0.18[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/pytorch-2.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/pytorch-2.15[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/transformers-4.52.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/transformers-5.27.2[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/trl-0.18.2[${PYTHON_SINGLE_USEDEP}]
	|| (
		<sci-ml/trl-1.20.0[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/trl-1.20.0[${PYTHON_SINGLE_USEDEP}]
	)
	sci-ml/sentence-transformers[${PYTHON_SINGLE_USEDEP}]
	sci-ml/torchvision[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/xformers-0.0.27_p2[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/certifi-2026.10.19[${PYTHON_USEDEP}]
		>=dev-python/click-8.0[${PYTHON_USEDEP}]
		dev-python/hf-transfer[${PYTHON_USEDEP}]
		>=dev-python/json5-0.9.25[${PYTHON_USEDEP}]
		dev-python/nest-asyncio[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/protobuf[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pydantic[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/rich[${PYTHON_USEDEP}]
		>=dev-python/structlog-24.1[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
		>=virtual/triton-3[${PYTHON_USEDEP}]
		>=dev-python/typer-0.19[${PYTHON_USEDEP}]
		>=dev-python/wheel-0.42[${PYTHON_USEDEP}]
		>=sci-ml/sentencepiece-0.2[${PYTHON_USEDEP}]
	')
	studio? (
		>=sci-ml/huggingface_hub-1.32[${PYTHON_SINGLE_USEDEP}]
		<sci-ml/huggingface_hub-2[${PYTHON_SINGLE_USEDEP}]
		<sci-ml/transformers-5.25[${PYTHON_SINGLE_USEDEP}]
		dev-python/spandrel[${PYTHON_SINGLE_USEDEP}]
		$(python_gen_cond_dep '
			dev-python/fastapi[${PYTHON_USEDEP}]
			dev-python/uvicorn[${PYTHON_USEDEP}]
			dev-python/matplotlib[${PYTHON_USEDEP}]
			dev-python/pandas[${PYTHON_USEDEP}]
			>=dev-python/pyjwt-2.15.1[${PYTHON_USEDEP}]
			>=dev-python/urllib3-2.8.0[${PYTHON_USEDEP}]
			>=dev-python/cryptography-42.0.0[${PYTHON_USEDEP}]
			>=dev-python/httpx-0.27.0[${PYTHON_USEDEP}]
			>=dev-python/jeepney-0.8[${PYTHON_USEDEP}]
			>=dev-python/jinja2-3.1.0[${PYTHON_USEDEP}]
			>=dev-python/av-12.3[${PYTHON_USEDEP}]
			>=dev-python/websockets-15.0.1[${PYTHON_USEDEP}]
			dev-python/gguf[${PYTHON_USEDEP}]
			>=sci-ml/hf_xet-1.5.2[${PYTHON_USEDEP}]
			<sci-ml/hf_xet-2[${PYTHON_USEDEP}]
			>=dev-python/markdown-it-py-3.0[${PYTHON_USEDEP}]
			dev-python/python-docx[${PYTHON_USEDEP}]
			dev-python/diceware[${PYTHON_USEDEP}]
			dev-python/ddgs[${PYTHON_USEDEP}]
			>=dev-python/fastmcp-4.1.5[${PYTHON_USEDEP}]
			>=dev-python/fonttools-4.22[${PYTHON_USEDEP}]
			<dev-python/fastmcp-5[${PYTHON_USEDEP}]
			dev-python/pymupdf4llm[${PYTHON_USEDEP}]
			dev-python/pymupdf[${PYTHON_USEDEP}]
			dev-python/sqlite-vec-bin[${PYTHON_USEDEP}]
		')
		$(python_gen_cond_dep '
			>=dev-python/backports-zstd-1.0.0[${PYTHON_USEDEP}]
		' python3_12 python3_13)
	)
"
BDEPEND="
	$(python_gen_cond_dep '
		>=dev-python/setuptools-scm-9.2.2[${PYTHON_USEDEP}]
	')
	studio? ( app-arch/unzip )
"

src_unpack() {
	default
	if use studio; then
		unzip -q "${DISTDIR}/$(pypi_wheel_name)" 'studio/frontend/dist/*' -d "${S}" || die
	fi
}

src_prepare() {
	# Both builds ship the PDF backend, which reads its fonts unconditionally.
	# Use sans-serif headings and drop the corresponding web font requests.
	# Verified 2026-12-31.
	PATCHES+=( "${FILESDIR}/${PN}-2026.12.16-system-fonts.patch" )
	rm studio/backend/assets/pdf/Hellix-{Regular,SemiBold}.ttf \
		studio/frontend/public/fonts/Hellix-{Regular.woff,Medium.woff,SemiBold.woff,SemiBold.woff2} || die

	if use studio; then
		# Drop Hellix, which has no clear redistribution terms, and its @font-face
		# rules. Headings fall back to Space Grotesk. Verified 2027-01-02.
		rm studio/frontend/dist/fonts/Hellix-{Regular.woff,Medium.woff,SemiBold.woff,SemiBold.woff2} || die
		sed -i -E 's/@font-face\{font-family:Hellix;[^}]*\}//g' \
			studio/frontend/dist/assets/*.css || die
		! grep -rqE 'fonts/Hellix' studio/frontend/dist || die "Hellix is still referenced"
	fi

	# Add the system-interpreter path selected by UNSLOTH_STUDIO_SYSTEM.
	# Version-named since 2026.9.8: upstream reflowed the comments around both
	# call sites there, so the copy older versions carry no longer applies.
	# 2026.10.1 reworked studio.py, but both hunks still land after the
	# in_studio_venv assignment. Verified 2026-10-09.
	use studio && PATCHES+=( "${FILESDIR}/${PN}-2026.9.12-system-studio.patch" )
	# In the same mode, keep workers off the ~/.unsloth/studio transformers
	# sidecars, whose --no-deps pins reject the system tokenizers. Rebased for
	# 2026.12.3, which put a GGUF-training sidecar branch ahead of the tier
	# check; the early return now precedes it. Refreshed for 2026.12.6, whose
	# changed import line left the old copy applying only with fuzz.
	# Verified 2026-12-10.
	use studio && PATCHES+=( "${FILESDIR}/${PN}-2026.12.6-system-transformers.patch" )
	# Nor pip-install usearch into the system prefix on demand.
	# Verified 2026-11-20.
	use studio && PATCHES+=( "${FILESDIR}/${PN}-2026.11.7-system-hnsw.patch" )
	# Enable NPU: run the packaged lemond and flm, not the FastFlowLM Studio
	# fetches (directly since 2026.11.8, or through Lemonade's Ubuntu build).
	# 2026.11.12 added UNSLOTH_FLM_NPU_BIN for a local FastFlowLM, so the
	# patch now only defaults that to sci-ml/fastflowlm and keeps the
	# packaged lemond. With lemonade 2026.47.1 and fastflowlm 1.0.13 on an
	# XDNA 2 NPU, Studio enabled the NPU, pulled qwen3:0.6b, loaded it and
	# answered a chat through /usr/bin/lemond and /opt/fastflowlm/bin/flm,
	# fetching no runtime of its own. Verified 2026-11-26.
	use studio && PATCHES+=( "${FILESDIR}/${PN}-2026.11.12-system-npu.patch" )

	# find_packages includes 88 KiB of MoE tests absent from upstream's wheel.
	# Verified 2026-09-10.
	rm -r unsloth/kernels/moe/tests || die

	distutils-r1_src_prepare
}

python_install() {
	distutils-r1_python_install

	if use studio; then
		# Package data also captures frontend sources/tests; runtime needs only dist.
		local fe="${D}$(python_get_sitedir)/studio/frontend"
		if [[ -d ${fe} ]]; then
			find "${fe}" -mindepth 1 -maxdepth 1 ! -name dist \
				-exec rm -rf {} + || die
		fi
	fi
}

python_install_all() {
	distutils-r1_python_install_all

	if use studio; then
		# System-interpreter launcher for the installed Studio UI/API.
		newbin - unsloth-studio <<-'EOF'
			#!/bin/sh
			export UNSLOTH_STUDIO_SYSTEM=1
			exec unsloth studio "$@"
		EOF
	fi
}

pkg_postinst() {
	if use studio; then
		elog "USE=studio: run the Unsloth Studio web app on the system stack with:"
		elog "  unsloth-studio            # serves the full web UI on http://127.0.0.1:PORT"
		elog "  unsloth-studio --api-only # API only (no web UI)"
		elog "It runs in-process against the system interpreter -- no ~/.unsloth/studio"
		elog "venv and no runtime download."
		optfeature "S3 dataset loading in Studio" dev-python/boto3
		optfeature "AMD Ryzen AI (XDNA 2) NPU inference in Studio" \
			"sci-ml/lemonade sci-ml/fastflowlm"
	fi
}
