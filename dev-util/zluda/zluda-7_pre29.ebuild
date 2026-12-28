# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

# Device-library binaries use Git LFS; tag archives contain stubs that break
# llvm_zluda, so even releases require git-r3 with LFS.
EGIT_LFS=yes

inherit git-r3 python-any-r1

DESCRIPTION="Drop-in replacement for CUDA on AMD GPUs"
HOMEPAGE="https://github.com/vosen/ZLUDA"

EGIT_REPO_URI="https://github.com/vosen/ZLUDA.git"
# Map 7_preN to upstream v7-preview.N.
EGIT_COMMIT="v${PV/_pre/-preview.}"
EGIT_SUBMODULES=( '*' )

# The bundled LLVM submodule adds its linking-exception license.
LICENSE="|| ( Apache-2.0 MIT ) Apache-2.0-with-LLVM-exceptions"
SLOT="0"
KEYWORDS="~amd64"
IUSE="system-highs +system-sqlite +system-zstd"

# git-r3 fetches the submodules and LFS objects and marks the ebuild live even
# with EGIT_COMMIT on a tag; cargo fetches the crates Cargo.lock lists at build
# time. # verified 2026-10-08
RESTRICT="network-sandbox test"

# No CRATES list; follow upstream's online edition-2024 xtask build. LLVM needs
# CMake, Python, and C++.
BDEPEND="
	|| ( >=dev-lang/rust-1.96.0 >=dev-lang/rust-bin-1.96.0 )
	>=dev-build/cmake-3.20
	${PYTHON_DEPS}
	virtual/pkgconfig
"

# system-* link ::gentoo copies of the bundled HiGHS, SQLite and zstd. LZ4
# stays bundled: lz4-sys always compiles its own copy, and xtask builds
# --locked, so a replacement crate would need a patched Cargo.lock. LLVM is
# ZLUDA's fork of AMD's staging branch with its own passes and intrinsics.
# verified 2026-11-18

# Installed cdylibs directly link HIP, rocm-smi, hipFFT, rocBLAS, hipBLASLt,
# rocSPARSE, and (the cuDNN replacements) MIOpen; := forces rebuilds across
# ROCm SONAME changes. cuFFT went from a stub to hipFFT in 7_pre11, and
# amd-comgr is no longer linked. verified 2026-12-28
RDEPEND="
	dev-util/hip:=
	sci-libs/miopen:=
	dev-util/rocm-smi:=
	sci-libs/hipFFT:=
	sci-libs/rocBLAS:=
	sci-libs/hipBLASLt:=
	sci-libs/rocSPARSE:=
	system-highs? ( sci-mathematics/highs:=[-index64] )
	system-sqlite? ( dev-db/sqlite:3 )
	system-zstd? ( app-arch/zstd:= )
"
DEPEND="${RDEPEND}"

src_prepare() {
	use system-highs && eapply "${FILESDIR}/${PN}-6-system-highs.patch"
	default
}

src_compile() {
	# libsqlite3-sys and zstd-sys honour these over their bundled builds;
	# HIGHS_SYS_USE_SYSTEM comes from the system-highs patch.
	use system-highs && export HIGHS_SYS_USE_SYSTEM=1
	use system-sqlite && export LIBSQLITE3_SYS_USE_PKG_CONFIG=1
	use system-zstd && export ZSTD_SYS_USE_PKG_CONFIG=1

	# Build default members and their declared Linux CUDA symlinks.
	cargo xtask --release || die "cargo xtask --release failed"

	# xtask builds every package that carries ZLUDA metadata, the math and
	# cuDNN replacements included. No cuRAND replacement exists, so those
	# applications still fall through or fail. verified 2026-12-28
}

src_install() {
	# Keep the upstream flat /opt layout opt-in; a default libcuda would shadow
	# nvidia-drivers on mixed systems.
	local zdir="/opt/zluda"

	insinto "${zdir}"
	# Core Linux cdylibs; omit Windows-only and debug-only outputs.
	doins target/release/libnvcuda.so
	doins target/release/libnvml.so
	doins target/release/libzluda_ld.so

	# Upstream-declared Linux aliases.
	dosym libnvcuda.so "${zdir}/libcuda.so"
	dosym libnvcuda.so "${zdir}/libcuda.so.1"
	dosym libnvml.so "${zdir}/libnvidia-ml.so"
	dosym libnvml.so "${zdir}/libnvidia-ml.so.1"
	# LD_AUDIT entry point (extension-less filename per quick_start.md).
	dosym libzluda_ld.so "${zdir}/zluda_ld"

	# Math cdylibs and upstream-declared SONAME aliases.
	doins target/release/libcufft.so
	dosym libcufft.so "${zdir}/libcufft.so.10"
	dosym libcufft.so "${zdir}/libcufft.so.11"
	dosym libcufft.so "${zdir}/libcufft.so.12"

	doins target/release/libcublas.so
	dosym libcublas.so "${zdir}/libcublas.so.11"
	dosym libcublas.so "${zdir}/libcublas.so.12"
	dosym libcublas.so "${zdir}/libcublas.so.13"

	# Rust emits lowercase libcublaslt; aliases match NVIDIA's capital-L spelling.
	doins target/release/libcublaslt.so
	dosym libcublaslt.so "${zdir}/libcublasLt.so"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.11"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.12"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.13"

	doins target/release/libcusparse.so
	dosym libcusparse.so "${zdir}/libcusparse.so.10"
	dosym libcusparse.so "${zdir}/libcusparse.so.11"
	dosym libcusparse.so "${zdir}/libcusparse.so.12"

	# 7_pre28 added cuSOLVER as a stub that answers every call with
	# NOT_SUPPORTED; ship it with its aliases, as the upstream release does.
	# verified 2026-12-27
	doins target/release/libcusolver.so
	dosym libcusolver.so "${zdir}/libcusolver.so.10"
	dosym libcusolver.so "${zdir}/libcusolver.so.11"
	dosym libcusolver.so "${zdir}/libcusolver.so.12"

	# cuDNN 8 and 9 replacements with the aliases upstream's release ships;
	# zluda_ld redirects these names. verified 2026-12-28
	doins target/release/libcudnn64_8.so
	dosym libcudnn64_8.so "${zdir}/libcudnn.so.8"
	doins target/release/libcudnn64_9.so
	dosym libcudnn64_9.so "${zdir}/libcudnn.so"
	dosym libcudnn64_9.so "${zdir}/libcudnn.so.9"

	dodoc README.md
}

pkg_postinst() {
	elog ""
	elog "ZLUDA ${PV} (upstream tag v${PV/_pre/-preview.}) installed under /opt/zluda/."
	elog ""
	elog "Run a CUDA application against ZLUDA:"
	elog "  LD_LIBRARY_PATH=/opt/zluda:\${LD_LIBRARY_PATH} <APP>"
	elog ""
	elog "or via the LD_AUDIT entry point:"
	elog "  LD_AUDIT=/opt/zluda/zluda_ld <APP>"
	elog ""
	elog "ZLUDA targets AMD GPUs only — requires a working ROCm/HIP runtime"
	elog "(dev-util/hip) and a supported AMD GPU. Upstream warns the project"
	elog "is under heavy development and may not yet work for your CUDA app;"
	elog "preview-tagged builds are upstream's recommended consumer artifact."
	elog ""
	elog "For the rolling tip, use =dev-util/zluda-9999 instead."
}
