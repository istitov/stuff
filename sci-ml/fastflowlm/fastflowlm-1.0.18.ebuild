# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

# Keep in sync with files/tokenizers-cpp-acbdc5a-Cargo.lock.
# unicode-segmentation 1.13.3 requires Rust 1.85. verified 2026-12-31
RUST_MIN_VER="1.85.0"
CRATES="
	ahash@0.8.12
	aho-corasick@1.1.5
	base64@0.13.1
	bitflags@2.13.2
	castaway@0.2.4
	cc@1.6.0
	cfg-if@1.0.5
	compact_str@0.9.1
	crossbeam-deque@0.8.8
	crossbeam-epoch@0.9.21
	crossbeam-utils@0.8.23
	darling@0.20.11
	darling_core@0.20.11
	darling_macro@0.20.11
	dary_heap@0.3.9
	derive_builder@0.20.2
	derive_builder_core@0.20.2
	derive_builder_macro@0.20.2
	either@1.19.0
	esaxx-rs@0.1.10
	find-msvc-tools@0.1.14
	fnv@1.0.7
	getrandom@0.3.4
	ident_case@1.0.1
	itertools@0.14.0
	itoa@1.0.18
	libc@0.2.190
	log@0.4.34
	macro_rules_attribute@0.2.3
	macro_rules_attribute-proc_macro@0.2.3
	memchr@2.8.3
	minimal-lexical@0.2.1
	monostate@0.1.18
	monostate-impl@0.1.18
	nom@7.1.3
	once_cell@1.21.4
	onig@6.5.3
	onig_sys@69.9.3
	paste@1.0.15
	pastey@0.2.3
	pkg-config@0.3.34
	ppv-lite86@0.2.21
	proc-macro2@1.0.107
	quote@1.0.47
	r-efi@5.3.0
	rand@0.9.5
	rand_chacha@0.9.0
	rand_core@0.9.5
	rayon@1.12.0
	rayon-cond@0.4.0
	rayon-core@1.13.0
	regex@1.13.1
	regex-automata@0.4.18
	regex-syntax@0.8.11
	rustversion@1.0.23
	ryu@1.0.23
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.151
	shlex@2.0.1
	smallvec@1.16.2
	spm_precompiled@0.1.4
	static_assertions@1.1.0
	strsim@0.11.1
	syn@2.0.119
	syn@3.0.6
	thiserror@2.0.21
	thiserror-impl@2.0.21
	tokenizers@0.21.4
	unicode-ident@1.0.26
	unicode-normalization-alignments@0.1.12
	unicode-segmentation@1.13.3
	unicode_categories@0.1.1
	version_check@0.9.5
	wasip2@1.0.4+wasi-0.2.12
	wit-bindgen@0.57.1
	zerocopy@0.8.61
	zerocopy-derive@0.8.61
	zmij@1.0.23
"

inherit cargo cmake optfeature python-single-r1 systemd toolchain-funcs

DESCRIPTION="NPU-first LLM runtime for AMD Ryzen AI (XDNA2) processors"
HOMEPAGE="
	https://fastflowlm.com/
	https://github.com/ROCm/FastFlowLM
"

# Pinned tokenizers-cpp tree and its nested submodules; recheck on bumps.
TOKENIZERS_CPP_COMMIT="acbdc5a27ae01ba74cda756f94da698d40f11dfe"
SENTENCEPIECE_COMMIT="11051e3b73b3a6222a52acd720e39805dc7545ab"
MSGPACK_COMMIT="092bc69b6e815980bce7808595c914dd3a29f905"
# 1.0.10 adds xgrammar for constrained decoding; it needs dlpack's headers
# from its own submodule. verified 2026-10-25
XGRAMMAR_COMMIT="97787376faee5ed8466cfad57c99855e4ce2f6aa"
DLPACK_COMMIT="bbd2f4d32427e548797929af08cfe2a9cbb3cf12"

SRC_URI="
	${CARGO_CRATE_URIS}
	https://github.com/ROCm/FastFlowLM/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.tar.gz
	https://github.com/mlc-ai/tokenizers-cpp/archive/${TOKENIZERS_CPP_COMMIT}.tar.gz
		-> tokenizers-cpp-${TOKENIZERS_CPP_COMMIT}.tar.gz
	https://github.com/google/sentencepiece/archive/${SENTENCEPIECE_COMMIT}.tar.gz
		-> sentencepiece-${SENTENCEPIECE_COMMIT}.tar.gz
	https://github.com/msgpack/msgpack-c/archive/${MSGPACK_COMMIT}.tar.gz
		-> msgpack-c-${MSGPACK_COMMIT}.tar.gz
	https://github.com/mlc-ai/xgrammar/archive/${XGRAMMAR_COMMIT}.tar.gz
		-> xgrammar-${XGRAMMAR_COMMIT}.tar.gz
	https://github.com/dmlc/dlpack/archive/${DLPACK_COMMIT}.tar.gz
		-> xgrammar-dlpack-${DLPACK_COMMIT}.tar.gz
"
S="${WORKDIR}/FastFlowLM-${PV}"

# From 1.0.17 all of FastFlowLM is MIT, the bundled NPU kernels and engine
# libraries included; LICENSE_BINARY.txt is gone. verified 2026-12-21
LICENSE="MIT"
# Vendored code compiled into flm: xgrammar and dlpack (Apache-2.0), picojson
# (BSD-2), pocketfft (BSD), lodepng (ZLIB), dr_libs (public domain or MIT-0).
# verified 2026-10-25
LICENSE+=" Apache-2.0 BSD BSD-2 Unicode-3.0 ZLIB || ( public-domain MIT-0 )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+audio engines-source hrx openrc systemd"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

BDEPEND="
	>=dev-build/cmake-3.22
	dev-build/ninja
	virtual/pkgconfig
	hrx? ( dev-util/patchelf )
"
# Python is for flm-custom-sync only.
# USE=hrx swaps XRT for the HRX runtime, at the exact release this version
# names in hrx-integration/hrx-release.env. verified 2026-11-14
RDEPEND="
	${PYTHON_DEPS}
	dev-libs/xdna-driver
	hrx? ( ~dev-libs/hrx-amdxdna-bin-0.1.0_p20261110 )
	!hrx? (
		dev-util/xrt
		dev-libs/xrt-xdna
	)
	dev-libs/boost:=
	dev-libs/libedit
	media-libs/libjpeg-turbo:=
	media-libs/libwebp:=
	net-misc/curl:=
	audio? (
		media-libs/libogg
		media-libs/libvorbis
		media-libs/opus
	)
"
# xrt-2.21.75-r1 is the first to install aiebu's headers; -r2 keeps the
# libaiebu.a that USE=engines-source links off stdout.
DEPEND="
	${RDEPEND}
	!hrx? (
		>=dev-util/xrt-2.21.75-r1
		engines-source? ( >=dev-util/xrt-2.21.75-r2 )
	)
"

CMAKE_USE_DIR="${S}/src"

# Upstream fetches and statically builds libjpeg-turbo, libwebp (since
# 1.0.11), opus, ogg and vorbis at build time; use the system libraries
# instead. verified 2026-11-14
PATCHES=(
	"${FILESDIR}/${PN}-1.0.11-system-image-codecs.patch"
	"${FILESDIR}/${PN}-1.0.13-system-audio-codecs.patch"
)

# The source-built engines need OpenMP.
pkg_pretend() {
	if [[ ${MERGE_TYPE} != binary ]] && use engines-source; then
		tc-check-openmp
	fi
}

pkg_setup() {
	if [[ ${MERGE_TYPE} != binary ]] && use engines-source; then
		tc-check-openmp
	fi
	rust_pkg_setup
	python-single-r1_pkg_setup
}

src_unpack() {
	cargo_src_unpack

	rmdir "${S}/third_party/tokenizers-cpp" || die
	mv "${WORKDIR}/tokenizers-cpp-${TOKENIZERS_CPP_COMMIT}" \
		"${S}/third_party/tokenizers-cpp" || die

	rmdir "${S}/third_party/tokenizers-cpp/sentencepiece" || die
	mv "${WORKDIR}/sentencepiece-${SENTENCEPIECE_COMMIT}" \
		"${S}/third_party/tokenizers-cpp/sentencepiece" || die

	rmdir "${S}/third_party/tokenizers-cpp/msgpack" || die
	mv "${WORKDIR}/msgpack-c-${MSGPACK_COMMIT}" \
		"${S}/third_party/tokenizers-cpp/msgpack" || die

	rmdir "${S}/third_party/xgrammar" || die
	mv "${WORKDIR}/xgrammar-${XGRAMMAR_COMMIT}" \
		"${S}/third_party/xgrammar" || die

	rmdir "${S}/third_party/xgrammar/3rdparty/dlpack" || die
	mv "${WORKDIR}/dlpack-${DLPACK_COMMIT}" \
		"${S}/third_party/xgrammar/3rdparty/dlpack" || die
}

src_prepare() {
	# tokenizers-cpp ships no Cargo.lock, so cargo would resolve its semver ranges
	# afresh on every build. Pin the crates and make cargo enforce the pin.
	# Lockfile generated 2026-10-08 for this tokenizers-cpp commit.
	local tok="${S}/third_party/tokenizers-cpp"
	cp "${FILESDIR}/tokenizers-cpp-${TOKENIZERS_CPP_COMMIT:0:7}-Cargo.lock" \
		"${tok}/rust/Cargo.lock" || die
	sed -i '/^set(TOKENIZERS_CPP_CARGO_FLAGS "")$/a list(APPEND TOKENIZERS_CPP_CARGO_FLAGS --frozen)' \
		"${tok}/CMakeLists.txt" || die
	grep -q -- "TOKENIZERS_CPP_CARGO_FLAGS --frozen" "${tok}/CMakeLists.txt" || die

	# Link XRT's aiebu, not the prebuilt copy upstream ships. flm calls only
	# aiebu_assembler_get_elf(), declared identically by the aiebu of every
	# packaged XRT. verified 2026-10-05
	rm "${S}"/src/lib/xrt/{libaiebu.a,aiebu_static.lib} || die
	rm -r "${S}"/src/include/aiebu || die

	# npu_cmd.hpp uses UCHAR_MAX without <climits>. flm gets it through
	# other headers; the source-built Gemma 4 engine includes this header
	# first and fails with GCC 16. The file has CRLF line endings, hence
	# sed rather than a patch. Still needed at 1.0.17. verified 2026-12-21
	local npu_cmd="${S}/src/include/npu_utils/instr_utils/npu_cmd.hpp"
	sed -i 's/^#include <cstdint>/#include <climits>\n&/' "${npu_cmd}" || die
	grep -q '^#include <climits>' "${npu_cmd}" || die "climits include not added"

	if use engines-source; then
		local devkit="${S}/flm-dev-kit/FLM_DLL"
		# Each engine Makefile links the prebuilt libaiebu.a by path. Use
		# XRT's instead (see DEPEND), and its headers rather than the
		# bundled copy. The engines call only aiebu_assembler_get_elf()
		# with the blob-transaction type, declared the same way in both.
		# verified 2026-12-14
		local mk
		for mk in "${devkit}"/detail/*/Makefile; do
			sed -i "s|\.\./\.\./\.\./\.\./src/lib/xrt/libaiebu\.a|${ESYSROOT}/usr/$(get_libdir)/libaiebu.a|" \
				"${mk}" || die
		done
		grep -l 'src/lib/xrt/libaiebu\.a' "${devkit}"/detail/*/Makefile &&
			die "an engine Makefile still links the prebuilt aiebu"
		rm -r "${devkit}"/include/aiebu || die

		# The engines replace every prebuilt engine library of the
		# runtime in use; src_configure checks each one came back.
		local rt=$(usex hrx hrx xrt)
		find "${S}/src/lib/${rt}" -maxdepth 1 -name 'lib*.so' -printf '%f\n' \
			| sort > "${T}/prebuilt-engines" || die
		[[ -s ${T}/prebuilt-engines ]] || die "no prebuilt engines found"
		xargs -I{} rm "${S}/src/lib/${rt}/{}" < "${T}/prebuilt-engines" || die
	fi

	cmake_src_prepare
}

# Build the flm-dev-kit engine libraries (USE=engines-source). Each engine
# Makefile compiles its library in one compiler call, so a generated
# top-level Makefile runs them in parallel; the shared units go first, as
# upstream's build.sh does.
flm_build_engines() {
	local devkit="${S}/flm-dev-kit/FLM_DLL" shared=( q4nx mha gemm dequant lm_head )
	local d n engines=()
	for d in "${devkit}"/detail/*/; do
		n=$(basename "${d}")
		[[ -f ${d}Makefile ]] || continue
		has "${n}" "${shared[@]}" || engines+=( "${n}" )
	done

	{
		echo ".PHONY: all ${shared[*]} ${engines[*]}"
		echo "all: ${engines[*]}"
		echo "${engines[*]}: ${shared[*]}"
		echo "${shared[*]} ${engines[*]}:"
		printf '\t$(MAKE) -C detail/$@\n'
	} > "${devkit}/gentoo.mk" || die

	# Upstream's CXX_FLAGS (-O3 -ffast-math, the AVX-512 set in FLM_MARCH,
	# per-engine BF16/VNNI) stay; CXX carries the user's CXXFLAGS ahead of
	# them, and LDFLAGS from the environment is appended to by each
	# Makefile.
	local -x LDFLAGS="${LDFLAGS}"
	local makeargs=( CXX="$(tc-getCXX) ${CXXFLAGS}" )
	if use hrx; then
		makeargs+=( FLM_USE_HRX=1 HRX_HOME="${ESYSROOT}/opt/hrx-amdxdna" )
	else
		makeargs+=( XRT_ROOT="${ESYSROOT}/usr" )
	fi
	emake -C "${devkit}" -f gentoo.mk "${makeargs[@]}"

	local rt=$(usex hrx hrx xrt) lib
	while read -r lib; do
		[[ -f ${devkit}/build/lib/${lib} ]] ||
			die "engine ${lib} was not built from source"
		cp "${devkit}/build/lib/${lib}" "${S}/src/lib/${rt}/" || die
	done < "${T}/prebuilt-engines"
	[[ $(find "${devkit}/build/lib" -maxdepth 1 -name 'lib*.so' | wc -l) == \
		$(wc -l < "${T}/prebuilt-engines") ]] ||
		die "engine set differs from the prebuilt one"
}

src_configure() {
	# Set preset-only values explicitly. CMAKE_XCLBIN_PREFIX must match the install
	# path or runtime searches beside the executable (#269); NPU_VERSION only
	# satisfies a Linux guard. USE=hrx picks the NPU runtime.
	# 1.0.8 adds a ryzenai-corelib backend (FLM_ENABLE_CORE, named
	# FLM_ENABLE_RAI before 1.0.10), kept off: the library is not
	# public, and a build that links it targets an unreleased NPU generation
	# and offers none of the current models. It also adds the source of the
	# Gemma 4 E2B/E4B engine (FLM_BUILD_GEMMA4E), superseded here by
	# USE=engines-source, which builds every engine from flm-dev-kit.
	# Verified 2026-12-14.
	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="/opt/fastflowlm"
		-DCMAKE_XCLBIN_PREFIX="/opt/fastflowlm/share/flm"
		-DFLM_VERSION="${PV}"
		# Keep the optional Boost X3 parser disabled (CVE-2026-135168, CVE-2026-135169).
		-DMSGPACK_USE_X3_PARSE=OFF
		-DNPU_VERSION="32.0.203.304"
		-DFLM_USE_HRX=$(usex hrx)
		-DFLM_ENABLE_CORE=OFF
		-DFLM_BUILD_GEMMA4E=OFF
		# 1.0.16: OFF builds text and image input only, without the audio
		# decoders, Whisper and the ASR engines, and also without run-time
		# FFmpeg loading for video. verified 2026-12-12
		-DFLM_ENABLE_AUDIO=$(usex audio)
		-DFLM_ENGINE_NATIVE_ARCH=OFF
	)
	use hrx && mycmakeargs+=(
		-Dhrx_DIR="${ESYSROOT}/opt/hrx-amdxdna/lib/cmake/hrx"
	)
	# flm links the engine libraries, and CMake collects them from
	# src/lib/<runtime> at configure time, so they must exist first.
	use engines-source && flm_build_engines

	cmake_src_configure
}

src_compile() {
	# CMake runs Cargo for tokenizers-cpp. Pass on Gentoo's linker flags.
	cargo_env cmake_src_compile
}

src_install() {
	cmake_src_install

	local flm_libdir="/opt/fastflowlm/$(get_libdir)"
	local flm_ldpath="${flm_libdir}:/opt/xilinx/xrt/lib" flm_envd_ldpath="${flm_libdir}"

	if use hrx; then
		# Upstream's HRX install puts the engines in <libdir>/flm and copies
		# flm's whole shared-library closure, system libraries included,
		# into <libdir>. Drop the copies and link the packaged libhrx where
		# the RUNPATHs of flm and the engines look for it.
		# verified 2026-10-13
		[[ -d ${ED}${flm_libdir}/flm ]] || die "HRX engine directory missing"
		find "${ED}${flm_libdir}" -mindepth 1 -maxdepth 1 ! -type d -delete || die
		dosym -r /opt/hrx-amdxdna/lib/libhrx.so.0 "${flm_libdir}/libhrx.so.0"
		flm_ldpath="${flm_libdir}/flm:${flm_libdir}"
		flm_envd_ldpath="${flm_libdir}/flm"
	fi

	# Expose the NPU runtime and bundled libraries at runtime
	# (lemonade-sdk/lemonade#1315).
	newbin - flm <<-EOF
	#!/usr/bin/env bash
	set -euo pipefail
	export LD_LIBRARY_PATH="${flm_ldpath}\${LD_LIBRARY_PATH:+:\${LD_LIBRARY_PATH}}"
	export FLM_CONFIG_PATH="\${FLM_CONFIG_PATH:-/opt/fastflowlm/share/flm/model_list.json}"
	exec /opt/fastflowlm/bin/flm "\$@"
	EOF

	newenvd - 99fastflowlm <<-EOF
	LDPATH="${flm_envd_ldpath}"
	PATH="/opt/fastflowlm/bin"
	FLM_CONFIG_PATH="/opt/fastflowlm/share/flm/model_list.json"
	EOF

	# Registry helper for converted fine-tunes; see its docstring.
	python_doscript "${FILESDIR}/flm-custom-sync"

	if use openrc; then
		# These hand FLM_CONFIG_PATH and FLM_XCLBIN_PATH to the daemon for
		# flm-custom-sync. Versions without the helper use the plain names.
		newinitd "${FILESDIR}/${PN}-1.0.7.initd" "${PN}"
		newconfd "${FILESDIR}/${PN}-1.0.7.confd" "${PN}"
	fi
	if use systemd; then
		systemd_newunit "${FILESDIR}/${PN}.service" "${PN}@.service"
	fi

	# A USE=-audio flm serve exits on --asr, and both services start the
	# Whisper sidecar by default, so default it off there.
	# verified 2026-12-12
	if ! use audio; then
		local f
		if use openrc; then
			f="${ED}/etc/init.d/${PN}"
			sed -i 's/^: \${FLM_ASR:=1}$/: ${FLM_ASR:=0}/' "${f}" || die
			grep -qx ': ${FLM_ASR:=0}' "${f}" || die "FLM_ASR default not found in ${f}"
			sed -i 's/^#FLM_ASR="1"$/#FLM_ASR="0"/' "${ED}/etc/conf.d/${PN}" || die
		fi
		if use systemd; then
			f="${D}$(systemd_get_systemunitdir)/${PN}@.service"
			sed -i 's/^Environment="FLM_ASR=1"$/Environment="FLM_ASR=0"/' "${f}" || die
			grep -qx 'Environment="FLM_ASR=0"' "${f}" || die "FLM_ASR default not found in ${f}"
		fi
	fi
}

pkg_postinst() {
	# FFmpeg 6, 7 or 8 is opened with dlopen() when a request carries a
	# video. verified 2026-11-05
	# A USE=-audio build leaves the FFmpeg loader out as well.
	# verified 2026-12-12
	use audio && optfeature "video decoding for supported models" media-video/ffmpeg

	# From the 1.0.16 through 1.0.18 release notes, "Before You Upgrade". The
	# 1.0.17 note on the oga-hipep GPU preview is left out: that backend is
	# not built. verified 2026-12-21
	local v oldest=
	for v in ${REPLACING_VERSIONS}; do
		if [[ -z ${oldest} ]] || ver_test "${v}" -lt "${oldest}"; then
			oldest=${v}
		fi
	done
	if [[ -n ${oldest} ]] && ver_test "${oldest}" -lt 1.0.18; then
		elog "flm serve now protects long conversations from model switches."
		elog "Use --hot-context-protect-tokens 0 to restore automatic switching."
		elog "Omit --ctx-len if it exceeds the model limit. Check Ollama API"
		elog "clients for HTTP errors, including 400 for oversized requests."
	fi
	if [[ -n ${oldest} ]] && ver_test "${oldest}" -lt 1.0.17; then
		elog "Upgrading from ${oldest}:"
		elog "Send chat to /v1/chat/completions. /v1/completions now takes raw prompts."
		elog "Use qwen3vl-it:4b for forced tool calls and Muse Glimmer for video_url."
	fi
	if [[ -n ${oldest} ]] && ver_test "${oldest}" -lt 1.0.16; then
		elog "Refresh cached Gemma 4 models with 'flm pull MODEL'."
		elog "For gemma4-it tool calls, JSON-encode the arguments object only once."
	fi

	elog "In a new login shell, check that 'ulimit -l' reports 'unlimited'."
	elog "Then run 'flm validate' to check the NPU."
	if use hrx; then
		# libqwen4_moe_npu.so uses AVX-512 in its initializer, before main.
		# Verified on the 1.0.18 HRX build, 2026-12-30.
		if [[ -r /proc/cpuinfo ]] && ! grep -qw avx512f /proc/cpuinfo; then
			ewarn "The HRX engines need AVX-512 even to start flm."
			ewarn "This CPU does not expose AVX-512. Run flm on the Ryzen AI host."
		fi
		elog "HRX is a preview. Rebuild with USE=-hrx to return to XRT."
	fi
	if use openrc; then
		elog "Set FLM_USER in /etc/conf.d/fastflowlm before starting the service."
	fi
	if use systemd; then
		elog "Start fastflowlm@<user>.service with the account that owns the models."
	fi
	elog "If you use converted models, rerun flm-custom-sync and restart the service."
	elog "For Qwen3.5 or Qwen3.6-MoE weights from before 1.0.3, run 'flm pull MODEL'."
	elog "NPU and service setup: https://istitov.github.io/stuff/guides/ryzen-ai-npu/"
}
