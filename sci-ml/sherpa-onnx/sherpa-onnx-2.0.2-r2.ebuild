# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )

inherit cmake python-single-r1

# Upstream fixes for CVE-2025-34297 and CVE-2026-41445. Use the same
# sources for each kaldi-native-fbank version. Verified 2026-12-31.
KISSFFT_COMMIT="8a8e66e33d692bad1376fe7904d87d767730537f"

DESCRIPTION="Speech-to-text, TTS, speaker diarization etc. using onnxruntime"
HOMEPAGE="
	https://k2-fsa.github.io/sherpa/onnx/
	https://github.com/k2-fsa/sherpa-onnx
"

# FetchContent searches CMAKE_SOURCE_DIR for exact archive names, including
# transitive kaldifst. Point it at the unpacked KissFFT tree separately.
# 2.0.0 drops espeak-ng, piper-phonemize and cargs and adds utf8proc for
# Unicode handling; TTS no longer needs extra archives. Verified 2026-10-24.
# 2.0.2 adds kaldi_native_io and kaldi-hmm-gmm, both included unconditionally.
# Verified 2026-11-19.
SRC_URI="
	https://github.com/k2-fsa/sherpa-onnx/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
	https://gitlab.com/libeigen/eigen/-/archive/5.0.1/eigen-5.0.1.tar.bz2
	https://github.com/csukuangfj/hclust-cpp/archive/refs/tags/2026-02-25.tar.gz
		-> hclust-cpp-2026-02-25.tar.gz
	https://github.com/nlohmann/json/archive/refs/tags/v3.12.0.tar.gz
		-> json-3.12.0.tar.gz
	https://github.com/k2-fsa/kaldi-decoder/archive/refs/tags/v0.4.0.tar.gz
		-> kaldi-decoder-0.4.0.tar.gz
	https://github.com/csukuangfj/kaldi-native-fbank/archive/refs/tags/v1.23.1.tar.gz
		-> kaldi-native-fbank-1.23.1.tar.gz
	https://github.com/csukuangfj/kaldi_native_io/archive/refs/tags/v1.23.2.tar.gz
		-> kaldi_native_io-1.23.2.tar.gz
	https://github.com/csukuangfj/kaldi-hmm-gmm/archive/refs/tags/v1.2.1.tar.gz
		-> kaldi-hmm-gmm-1.2.1.tar.gz
	https://github.com/csukuangfj/openfst/archive/refs/tags/v1.8.5-2026-07-09.tar.gz
		-> openfst-1.8.5-2026-07-09.tar.gz
	https://github.com/pkufool/simple-sentencepiece/archive/refs/tags/v0.7.tar.gz
		-> simple-sentencepiece-0.7.tar.gz
	https://github.com/mborgerding/kissfft/archive/${KISSFFT_COMMIT}.tar.gz
		-> kissfft-${KISSFFT_COMMIT}.tar.gz
	https://github.com/k2-fsa/kaldifst/archive/refs/tags/v1.9.0.tar.gz
		-> kaldifst-1.9.0.tar.gz
	https://github.com/JuliaStrings/utf8proc/archive/refs/tags/v2.12.0.tar.gz
		-> utf8proc-2.12.0.tar.gz
	portaudio? (
		https://files.portaudio.com/archives/pa_stable_v190700_20210406.tgz
	)
	python? (
		https://github.com/pybind/pybind11/archive/refs/tags/v3.0.0.tar.gz
			-> pybind11-3.0.0.tar.gz
	)
	websocket? (
		https://github.com/chriskohlhoff/asio/archive/refs/tags/asio-1-24-0.tar.gz
			-> asio-asio-1-24-0.tar.gz
		https://github.com/zaphoyd/websocketpp/archive/b9aeec6eaf3d5610503439b4fae3581d9aff08e8.tar.gz
			-> websocketpp-b9aeec6eaf3d5610503439b4fae3581d9aff08e8.tar.gz
	)
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="cuda +portaudio +python +tts +websocket"
REQUIRED_USE="python? ( ${PYTHON_REQUIRED_USE} )"

# portaudio is vendored and static; its flag only controls microphone demo CLIs.
# ALSA demos always link libasound. Block -bin because both install sherpa_onnx.
DEPEND="
	!sci-ml/sherpa-onnx-bin
	sci-libs/onnxruntime:=[cuda?]
	media-libs/alsa-lib
	cuda? ( dev-util/nvidia-cuda-toolkit:= )
	python? (
		${PYTHON_DEPS}
	)
"
RDEPEND="${DEPEND}
	python? (
		$(python_gen_cond_dep '
			dev-python/click[${PYTHON_USEDEP}]
		')
	)
"
BDEPEND="
	app-arch/unzip
	python? (
		${PYTHON_DEPS}
		$(python_gen_cond_dep '
			dev-python/pybind11[${PYTHON_USEDEP}]
		')
	)
"

# Private vendored libraries under /opt are outside the system ABI.
QA_PREBUILT="opt/sherpa-onnx/lib/*"

src_unpack() {
	# Leave dependency archives intact for FetchContent's source-directory lookup.
	unpack "${P}.gh.tar.gz" "kissfft-${KISSFFT_COMMIT}.tar.gz"

	# A is a space-separated string of distfile names (not an array).
	local f
	for f in ${A}; do
		[[ ${f} == "${P}.gh.tar.gz" || ${f} == "kissfft-${KISSFFT_COMMIT}.tar.gz" ]] && continue
		cp -- "${DISTDIR}/${f}" "${S}/" || die
	done
}

PATCHES=(
	"${FILESDIR}/${PN}-2.0.2-compressed-tarballs.patch"
)

src_configure() {
	use python && python_setup

	local mycmakeargs=(
		-DFETCHCONTENT_SOURCE_DIR_KISSFFT="${WORKDIR}/kissfft-${KISSFFT_COMMIT}"
		# Isolate the many CLI tools and vendored libraries under /opt.
		-DCMAKE_INSTALL_PREFIX="${EPREFIX}/opt/sherpa-onnx"
		-DBUILD_SHARED_LIBS=ON
		-DSHERPA_ONNX_USE_PRE_INSTALLED_ONNXRUNTIME_IF_AVAILABLE=ON
		-DSHERPA_ONNX_ENABLE_C_API=ON
		-DSHERPA_ONNX_ENABLE_BINARY=ON
		-DSHERPA_ONNX_ENABLE_SPEAKER_DIARIZATION=ON
		-DSHERPA_ONNX_LINK_LIBSTDCPP_STATICALLY=OFF
		-DSHERPA_ONNX_ENABLE_TESTS=OFF
		-DSHERPA_ONNX_ENABLE_PYTHON=$(usex python)
		-DSHERPA_ONNX_ENABLE_PORTAUDIO=$(usex portaudio)
		-DSHERPA_ONNX_ENABLE_WEBSOCKET=$(usex websocket)
		-DSHERPA_ONNX_ENABLE_TTS=$(usex tts)
		-DSHERPA_ONNX_ENABLE_GPU=$(usex cuda)
		-DSHERPA_ONNX_ENABLE_JNI=OFF
		-DSHERPA_ONNX_ENABLE_WASM=OFF
	)

	cmake_src_configure
}

src_install() {
	cmake_src_install

	# Expose the isolated commands and private libraries system-wide.
	newenvd - 99sherpa-onnx <<-EOF
		PATH="${EPREFIX}/opt/sherpa-onnx/bin"
		LDPATH="${EPREFIX}/opt/sherpa-onnx/lib"
	EOF

	if use python; then
		# Put bindings in site-packages; their private libraries resolve via LDPATH.
		local opt_pylib="${ED}/opt/sherpa-onnx/lib"
		local pylib_dst_rel="$(python_get_sitedir)/sherpa_onnx/lib"
		# dodir and ED add EPREFIX; python_get_sitedir already includes it.
		pylib_dst_rel=${pylib_dst_rel#"${EPREFIX}"}

		dodir "${pylib_dst_rel}"
		local so
		for so in "${opt_pylib}"/_sherpa_onnx*.so; do
			[[ -e ${so} ]] || continue
			mv "${so}" "${ED}/${pylib_dst_rel}/" || die
		done

		python_moduleinto sherpa_onnx
		python_domodule "${S}/sherpa-onnx/python/sherpa_onnx"/*.py

		python_setup
		printf '#!%s\nfrom sherpa_onnx.cli import cli\ncli()\n' "${PYTHON}" > "${T}/sherpa-onnx-cli" || die
		dobin "${T}/sherpa-onnx-cli"
	fi
}

pkg_postinst() {
	elog ""
	elog "sherpa-onnx ${PV} installed to /opt/sherpa-onnx."
	elog "After re-sourcing /etc/profile (new shell or 'source /etc/profile')"
	elog "the binaries on PATH:"
	elog "  sherpa-onnx --help                    # generic ASR/runtime entry"
	elog "  sherpa-onnx-offline-speaker-diarization --help"
	elog "  sherpa-onnx-vad --help                # voice activity detection"
	elog "  ... (~23 task-specific tools under /opt/sherpa-onnx/bin/)"
	elog ""
	elog "Model files are not bundled — see"
	elog "  https://k2-fsa.github.io/sherpa/onnx/pretrained_models/"
	elog "For speaker diarization specifically, the ONNX-converted pyannote"
	elog "models + 3D-Speaker embeddings live at"
	elog "  https://huggingface.co/csukuangfj/sherpa-onnx-pyannote-segmentation-3-0"
	elog "(ungated, no HuggingFace token required, unlike sci-ml/pyannote-audio)."
	elog ""
}
