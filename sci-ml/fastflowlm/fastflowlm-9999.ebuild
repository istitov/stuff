# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit cmake git-r3 optfeature python-single-r1 systemd toolchain-funcs

DESCRIPTION="NPU-first LLM runtime for AMD Ryzen AI (XDNA2) processors"
HOMEPAGE="
	https://fastflowlm.com/
	https://github.com/ROCm/FastFlowLM
"

EGIT_REPO_URI="https://github.com/ROCm/FastFlowLM.git"
EGIT_SUBMODULES=( '*' )
# Tags give the release version src_configure compiles in.
EGIT_MIN_CLONE_TYPE="single+tags"

# From 1.0.17 all of FastFlowLM is MIT, the bundled NPU kernels and engine
# libraries included; LICENSE_BINARY.txt is gone. verified 2026-12-21
LICENSE="MIT"
# Vendored code compiled into flm: xgrammar and dlpack (Apache-2.0), picojson
# (BSD-2), pocketfft (BSD), lodepng (ZLIB), dr_libs (public domain or MIT-0).
# verified 2026-10-25
LICENSE+=" Apache-2.0 BSD BSD-2 ZLIB || ( public-domain MIT-0 )"
SLOT="0"
IUSE="+audio engines-source hrx openrc systemd"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# Cargo (inside tokenizers-cpp/rust) fetches the Rust crates at build time,
# unpinned in this live build.
RESTRICT="network-sandbox"

BDEPEND="
	>=dev-build/cmake-3.22
	dev-build/ninja
	|| ( dev-lang/rust dev-lang/rust-bin )
	virtual/pkgconfig
	hrx? ( dev-util/patchelf )
"
# Python is for flm-custom-sync only.
# USE=hrx swaps XRT for the HRX runtime. main names one exact HRX release
# in hrx-integration/hrx-release.env; re-read it when a sync fails here.
# verified 2026-12-21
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
	python-single-r1_pkg_setup
}

src_prepare() {
	# Link XRT's aiebu, not the prebuilt copy upstream ships. flm calls only
	# aiebu_assembler_get_elf(), declared identically by the aiebu of every
	# packaged XRT. verified 2026-10-05
	rm "${S}"/src/lib/xrt/{libaiebu.a,aiebu_static.lib} || die
	rm -r "${S}"/src/include/aiebu || die

	# npu_cmd.hpp uses UCHAR_MAX without <climits>. flm gets it through
	# other headers; the source-built Gemma 4 engine includes this header
	# first and fails with GCC 16. The file has CRLF line endings, hence
	# sed rather than a patch; skipped once upstream adds the include.
	# verified 2026-12-21 against main
	local npu_cmd="${S}/src/include/npu_utils/instr_utils/npu_cmd.hpp"
	if ! grep -q '^#include <climits>' "${npu_cmd}"; then
		sed -i 's/^#include <cstdint>/#include <climits>\n&/' "${npu_cmd}" || die
		grep -q '^#include <climits>' "${npu_cmd}" || die "climits include not added"
	fi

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
	# flm compares models against its own version as x.y.z, and a version
	# it cannot parse marks every model incompatible, so "9999" will not do.
	# Take the newest release tag, as upstream's release builds take theirs.
	# verified 2026-12-21
	local flm_ver
	flm_ver=$(git -C "${S}" describe --tags --abbrev=0 --match 'v[0-9]*' 2>/dev/null)
	flm_ver=${flm_ver#v}
	[[ ${flm_ver} =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] ||
		die "no release tag to derive FLM_VERSION from (got '${flm_ver}')"
	einfo "FLM_VERSION ${flm_ver} (newest release tag)"

	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="/opt/fastflowlm"
		-DCMAKE_XCLBIN_PREFIX="/opt/fastflowlm/share/flm"
		-DFLM_VERSION="${flm_ver}"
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
	use audio && optfeature "video input to the d3 decision models" media-video/ffmpeg

	elog ""
	elog "FastFlowLM ${PV} (live) installed to /opt/fastflowlm."
	elog ""
	if use hrx; then
		elog "Built on the HRX NPU runtime instead of XRT. Upstream calls its"
		elog "HRX builds a preview; rebuild with USE=-hrx to return to XRT."
		elog ""
	fi
	elog "Quick start (manual):"
	elog "  flm validate          # verify NPU stack"
	elog "  flm pull llama3.2:3b  # download a model"
	elog "  flm run llama3.2:3b   # chat with it"
	elog ""
	if use openrc; then
		elog "OpenRC service (supervise-daemon; rlimit_memlock=unlimited set):"
		elog "  edit /etc/conf.d/fastflowlm and set FLM_USER (required)"
		elog "  other tunables (model, sidecars, port) have safe defaults"
		elog "  rc-service fastflowlm start"
		elog "  rc-update add fastflowlm default     # auto-start at boot"
		elog ""
	fi
	if use systemd; then
		elog "systemd template service (one instance per user, mlock unlimited):"
		elog "  optionally create /etc/default/fastflowlm@<user> to override"
		elog "    FLM_MODEL / FLM_HOST / FLM_PORT / FLM_PMODE / FLM_ASR /"
		elog "    FLM_EMBED / FLM_EXTRA_OPTS"
		elog "  systemctl enable --now fastflowlm@<user>.service"
		elog ""
	fi
	elog "Models stored in ~/.config/flm/ (override: FLM_MODEL_PATH)."
	elog ""
	elog "Converted fine-tunes are registered per user with flm-custom-sync"
	elog "(see flm-custom-sync --help). FastFlowLM uses that registry when"
	elog "FLM_CONFIG_PATH and FLM_XCLBIN_PATH name it."
	if use openrc; then
		elog "The OpenRC service takes both from /etc/conf.d/fastflowlm."
	fi
	if use systemd; then
		elog "The systemd service takes both from /etc/default/fastflowlm@<user>."
	fi
	elog "Run flm-custom-sync again after every upgrade and restart the"
	elog "service: its model list is a copy of the packaged one."
	elog ""
	elog "Ensure memlock is unlimited for INTERACTIVE 'flm run' use too."
	if use openrc || use systemd; then
		elog "(The installed service unit already sets memlock to unlimited.)"
	fi
	elog "If 'ulimit -l' is not 'unlimited' in your shell, add to"
	elog "/etc/security/limits.d/99-amdxdna.conf:"
	elog "  *  soft  memlock  unlimited"
	elog "  *  hard  memlock  unlimited"
	elog ""
	ewarn ""
	ewarn "1.0.3 requantised the Qwen3.5 family and Qwen3.6-MoE from Q4_1 to"
	ewarn "Q4_K. Weights pulled by an earlier FastFlowLM are NOT compatible."
	ewarn "Re-pull any of these you have cached:"
	ewarn "    flm pull qwen3.5:0.8b   qwen3.5:2b   qwen3.5:4b"
	ewarn "    flm pull qwen3.5:9b     qwen3.6-moe:35b-a3b"
	ewarn ""
	elog "Run 'env-update && source /etc/profile' to pick up paths."
	elog ""
	elog "This is a live ebuild tracking upstream main. Rebuild with:"
	elog "  emerge --oneshot =sci-ml/fastflowlm-9999"
}
