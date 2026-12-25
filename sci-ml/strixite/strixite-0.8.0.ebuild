# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake flag-o-matic systemd

DESCRIPTION="LLM inference server written from scratch in HIP for AMD Strix Halo"
HOMEPAGE="https://github.com/shawnshekari/strixite"
SRC_URI="https://github.com/shawnshekari/strixite/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

# AGPL-3: strixite. Bundled: cpp-httplib (MIT), stb_image (public domain or
# MIT), Unicode data tables (Unicode-3.0).
LICENSE="AGPL-3 MIT Unicode-3.0 || ( public-domain MIT )"
SLOT="0"
KEYWORDS="~amd64"

# One device target per build (STRIX_GPU_ARCH). gfx1151 is the shipped target;
# upstream keeps gfx1100 as a development build, and gfx1150 shares the RDNA 3.5
# ISA with gfx1151 but has a smaller register file (1024 VGPRs per SIMD instead
# of 1536), so it runs at lower occupancy. verified 2026-12-25
STRIXITE_TARGETS=( gfx1100 gfx1150 gfx1151 )
IUSE="amdgpu_targets_gfx1100 amdgpu_targets_gfx1150 +amdgpu_targets_gfx1151"
REQUIRED_USE="^^ ( ${STRIXITE_TARGETS[*]/#/amdgpu_targets_} )"

# Upstream builds against a TheRock tarball (10.1.0), whose clang compiles host
# and device code alike. A system ROCm offers the same pieces: HIP, the device
# libraries and AMD's clang in rocm-llvm. verified 2026-12-25
RDEPEND="
	>=dev-util/hip-10.2:=
	media-libs/libwebp:=
"
DEPEND="${RDEPEND}
	>=dev-libs/rocm-device-libs-10.2
"
BDEPEND="
	>=llvm-core/rocm-llvm-10.2
	virtual/pkgconfig
"

PATCHES=(
	"${FILESDIR}"/${P}-system-rocm.patch
	"${FILESDIR}"/${P}-system-libwebp.patch
)

src_prepare() {
	# The tutorials are separate example programs, not part of the server.
	rm tutorial/CMakeLists.txt || die
	rm -r third_party/libwebp || die

	# Release flags pin -march=znver5, upstream's own CPU; use CFLAGS instead.
	sed -i -e 's/ -march=\${STRIX_HOST_ARCH}//' CMakeLists.txt || die
	grep -q 'march=\${STRIX_HOST_ARCH}' CMakeLists.txt && die "-march not removed"

	cmake_src_prepare
}

src_configure() {
	local llvm gcc_dir arch t

	llvm=$(hipconfig --hipclangpath) || die "hipconfig --hipclangpath failed"

	# AMD's clang ships no host C++ library and uses GCC's; upstream's
	# configure check accepts GCC 13 to 16.
	gcc_dir=$(dirname "$("${CHOST}-gcc" -print-libgcc-file-name)") || die

	for t in "${STRIXITE_TARGETS[@]}"; do
		use "amdgpu_targets_${t}" && arch=${t}
	done

	# One clang builds host and device code; upstream's CMakeLists asserts
	# that it lives under STRIX_ROCM_ROOT, as rocm-llvm does under /usr.
	export CC="${llvm}/${CHOST}-clang" CXX="${llvm}/${CHOST}-clang++"
	export AR="${llvm}/llvm-ar" RANLIB="${llvm}/llvm-ranlib"
	strip-unsupported-flags

	# Upstream picks its compiler before project() reads the toolchain file,
	# unless the cache names one.
	local mycmakeargs=(
		-DCMAKE_C_COMPILER="${CC}"
		-DCMAKE_CXX_COMPILER="${CXX}"
		-DSTRIX_ROCM_ROOT="${EPREFIX}/usr"
		-DSTRIX_GCC_INSTALL_DIR="${gcc_dir}"
		-DSTRIX_GPU_ARCH="${arch}"
		-DSTRIX_ROCTX=OFF
	)
	CMAKE_BUILD_TYPE=Release cmake_src_configure
}

src_install() {
	dobin "${BUILD_DIR}"/strix_server

	# Weight converters and checkers, for making strixw files oneself.
	exeinto /usr/libexec/strixite
	doexe "${BUILD_DIR}"/{check_stream_calls,convert_ngram_table,convert_qwen4exp,inspect_strixw,transcode_ngram_table}

	insinto /etc/strixite
	doins deploy/strix-server.conf deploy/strix-server-flash-next.conf

	# Upstream's user unit runs the server from a source checkout; its header
	# comments are checkout install steps.
	sed -e '1,/^\[Unit\]/{/^#/d}' \
		-e 's|^WorkingDirectory=%h/src/strix-infer$|WorkingDirectory=%h|' \
		-e 's|%h/src/strix-infer/deploy/|/etc/strixite/|' \
		-e 's|%h/src/strix-infer/build/strix/strix_server|/usr/bin/strix_server|' \
		deploy/strix-server.service > "${T}"/strix-server.service || die
	grep -q 'src/strix-infer' "${T}"/strix-server.service && die "unit still names the checkout"
	systemd_douserunit "${T}"/strix-server.service

	dodoc README.md THIRD_PARTY.md docs/*.md
}

pkg_postinst() {
	elog "The server needs converted weights, by default under ~/models/strix-infer"
	elog "(STRIX_MODELS_DIR overrides it), for example:"
	elog "  hf download wemoh/Qwen4-35B-A3B-strixw --local-dir ~/models/strix-infer"
	elog "That is about 47 GiB. Upstream runs it on a 128 GB machine and raises the"
	elog "GPU memory limits with kernel parameters; see 'A 96 GB machine' in"
	elog "${EPREFIX}/usr/share/doc/${PF}/memory.md* and the README."
	elog
	elog "The settings live in ${EPREFIX}/etc/strixite/strix-server.conf. A systemd user"
	elog "unit is provided: systemctl --user enable --now strix-server.service"
}
