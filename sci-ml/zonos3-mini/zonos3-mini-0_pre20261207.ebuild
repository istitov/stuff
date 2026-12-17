# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES="
	aho-corasick@1.1.5
	bit-set@0.8.0
	bit-vec@0.8.0
	fancy-regex@0.20.2
	heck@0.5.0
	itoa@1.0.19
	libc@0.2.191
	memchr@2.8.3
	once_cell@1.21.4
	portable-atomic@1.15.0
	proc-macro2@1.0.107
	pyo3-build-config@0.30.1
	pyo3-ffi@0.30.1
	pyo3-macros-backend@0.30.1
	pyo3-macros@0.30.1
	pyo3@0.30.1
	quote@1.0.47
	regex-automata@0.4.18
	regex-syntax@0.8.11
	regex@1.13.1
	ruzstd@0.9.1
	serde@1.0.229
	serde_core@1.0.229
	serde_derive@1.0.229
	serde_json@1.0.154
	syn@3.0.10
	target-lexicon@0.13.5
	twox-hash@2.1.5
	unicode-ident@1.0.27
	zmij@1.0.23
"

RUST_MIN_VER="1.88.0"

inherit cargo cmake optfeature

# Upstream has no tags or releases; snapshot of the 2026-12-07 commit.
MY_COMMIT="77a3bafdeb2eb2b99d1c15d2bf3339b6062bfc74"
# Gitlink third_party/zyphra-textnorm at MY_COMMIT.
TEXTNORM_COMMIT="bc3157c0e213bed7ee608c36c4e102f76994383b"

DESCRIPTION="ZONOS3-Mini text-to-speech: native ggml server and CLI"
HOMEPAGE="https://github.com/Zyphra/ZONOS3-Mini"
SRC_URI="
	https://github.com/Zyphra/ZONOS3-Mini/archive/${MY_COMMIT}.tar.gz
		-> ${P}.gh.tar.gz
	https://github.com/Zyphra/zyphra-textnorm/archive/${TEXTNORM_COMMIT}.tar.gz
		-> zyphra-textnorm-${TEXTNORM_COMMIT:0:12}.gh.tar.gz
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/ZONOS3-Mini-${MY_COMMIT}"
CMAKE_USE_DIR="${S}/servers/ggml"

# ZONOS3-Mini is MIT; zyphra-textnorm is MIT AND Apache-2.0 AND
# Unicode-3.0; the vendored LMDB is OPENLDAP and pocketfft BSD; the
# prebuilt studio web UI ships the Inter and JetBrains Mono fonts
# (OFL-1.1).
LICENSE="MIT Apache-2.0 BSD OFL-1.1 OPENLDAP Unicode-3.0"
# Dependent crate licenses
LICENSE+=" Apache-2.0-with-LLVM-exceptions MIT Unicode-3.0"
SLOT="0"
KEYWORDS="~amd64"
IUSE="openrc"

# Built against sci-ml/ggml 1.2.0, and checked there on CPU, ROCm and
# Vulkan by transcribing the output. verified 2026-12-16
DEPEND=">=sci-ml/ggml-1.2.0:="
# speakers.cpp decodes every audio voice and upload through ffmpeg.
RDEPEND="
	${DEPEND}
	media-video/ffmpeg
"

PATCHES=(
	"${FILESDIR}"/${PN}-0_pre20261207-system-ggml.patch
	"${FILESDIR}"/${PN}-0_pre20261207-prec-set-acc.patch
	"${FILESDIR}"/${PN}-0_pre20261207-conv1d-implicit.patch
	"${FILESDIR}"/${PN}-0_pre20261207-installed-studio.patch
)

src_prepare() {
	# The archive leaves both gitlinks empty; the server builds against
	# the system ggml, so that one stays empty and is removed.
	rmdir third_party/zyphra-textnorm servers/ggml/ggml || die
	mv "${WORKDIR}/zyphra-textnorm-${TEXTNORM_COMMIT}" \
		third_party/zyphra-textnorm || die

	cmake_src_prepare
}

src_configure() {
	local mycmakeargs=(
		-DBUILD_TESTING=OFF
		-DZONOS3_APP=OFF
	)
	cmake_src_configure
}

src_compile() {
	# CMake runs cargo for the text normaliser; cargo_env passes the
	# eclass's offline config and flags through to it.
	cargo_env cmake_src_compile zonos3-server zonos3-cli
}

src_install() {
	dobin "${BUILD_DIR}"/zonos3-{server,cli}

	# installed-studio.patch makes the server look here.
	insinto /usr/share/${PN}/studio
	doins -r studio/dist/.
	# LACI alignment heads, loaded with --laci-heads LANG=PATH.
	insinto /usr/share/${PN}/laci_heads
	doins assets/laci_heads/*.json

	dodoc README.md NOTICE
	# Notices the bundled and vendored code asks binaries to carry.
	newdoc servers/ggml/vendor/lmdb/LICENSE LICENSE.lmdb
	sed -n '1,/\*\//p' servers/ggml/vendor/pocketfft_hdronly.hpp \
		> "${T}"/LICENSE.pocketfft || die
	dodoc "${T}"/LICENSE.pocketfft
	newdoc third_party/zyphra-textnorm/NOTICE NOTICE.zyphra-textnorm
	docinto zyphra-textnorm
	dodoc third_party/zyphra-textnorm/licenses/*

	if use openrc; then
		newinitd "${FILESDIR}"/${PN}.initd ${PN}
		newconfd "${FILESDIR}"/${PN}.confd ${PN}
	fi
}

pkg_postinst() {
	elog "The weights are not packaged. Download from Hugging Face"
	elog "Zyphra/ZONOS3-Mini, folder gguf/: backbone-ptq.gguf and zac-keep2.gguf,"
	elog "optionally steer.gguf and the voices you want (with their .codes.npy"
	elog "and .embedding.npy files). Cloning from your own clips needs"
	elog "zac-encoder.gguf and ssl-teacher.gguf (reference mode) or"
	elog "spk-encoder.gguf (embedding mode)."
	if use openrc; then
		elog "Point ZONOS3_MODEL_DIR in /etc/conf.d/${PN} at that directory."
	fi
	elog
	elog "Russian and Ukrainian need LACI to finish sentences reliably: load"
	elog "their heads with --laci-heads ru=/usr/share/${PN}/laci_heads/zonos3_mini_heads_ru.json"
	elog "(the OpenRC conf.d does); LACI then runs on every request in those"
	elog "languages. The default voices include no Russian one, and an English"
	elog "voice garbles Russian text: send Russian without a voice or with a"
	elog "Russian reference clip. Ukrainian without a voice often stops after"
	elog "about a second, so give it a voice."
	# zonos3 dlopens espeak-ng only when ZONOS3_ESPEAK_NG_LIBRARY names it.
	optfeature "guessed pronunciations (ZONOS3_ESPEAK_NG_LIBRARY=libespeak-ng.so.1)" \
		app-accessibility/espeak-ng
}
