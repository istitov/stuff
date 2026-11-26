# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cuda cmake

DESCRIPTION="Prismatic Software for STEM Simulation"
HOMEPAGE="https://prism-em.com"
SRC_URI="https://github.com/prism-em/prismatic/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="double-precision gpu gui qt5 +qt6"

REQUIRED_USE="gui? ( ^^ ( qt5 qt6 ) )"

RDEPEND="
	dev-libs/boost:=
	sci-libs/fftw:3.0=[threads]
	sci-libs/hdf5:=[cxx]
	qt5? (
		dev-qt/qtcore:5
		dev-qt/qtgui:5
		dev-qt/qtwidgets:5
	)
	qt6? ( dev-qt/qtbase:6[gui,widgets] )
	gpu? ( dev-util/nvidia-cuda-toolkit )
"
DEPEND="${RDEPEND}"
# CUDA supplies nvcc at build time and DT_NEEDED libcudart/libcufft at runtime;
# therefore it belongs on both dependency axes. # verified 2026-07-27
BDEPEND="
	gpu? ( dev-util/nvidia-cuda-toolkit )
"

PATCHES=(
	"${FILESDIR}/${P}-cxx17-standard.patch"
	"${FILESDIR}/${P}-boost-bessel-qualify.patch"
	"${FILESDIR}/${P}-complex-literal.patch"
)

src_prepare() {
	cmake_src_prepare
	use qt6 && eapply "${FILESDIR}/${P}-qt6-port.patch"

	# Build SASS for CUDAARCHS (e.g. CUDAARCHS=86) when set: with a toolkit
	# newer than the driver, PTX-only sm_75 code cannot be JIT-compiled and
	# the GPU path returns zeros (cudaErrorUnsupportedPtxVersion). Otherwise
	# keep sm_75, as CUDA 13 dropped upstream's sm_60. verified 2026-11-27
	if use gpu; then
		local cuda_ver=$(awk '/^#define CUDA_VERSION/ {print $3; exit}' \
			"${ESYSROOT}"/opt/cuda/include/cuda.h 2>/dev/null)
		local a archflags=
		if [[ -n ${CUDAARCHS} ]]; then
			for a in ${CUDAARCHS//[;,]/ }; do
				a=${a#sm_}
				archflags+="-gencode=arch=compute_${a//./},code=sm_${a//./} "
			done
		elif [[ -n ${cuda_ver} && ${cuda_ver} -ge 13000 ]]; then
			archflags="-arch=sm_75 "
		fi
		if [[ -n ${archflags} ]]; then
			grep -q -- '-arch=sm_60 ' CMakeLists.txt || die "CUDA arch anchor moved"
			sed -i -e "s|-arch=sm_60 |${archflags}|" CMakeLists.txt || die
		fi
	fi

	# nvcc promotes GCC 15 diagnostics from Qt6's QHash headers to errors; pass
	# their suppressions through to the host compiler.
	if use gpu && use gui; then
		sed -i \
			-e 's/-Xcompiler -fPIC"/-Xcompiler -fPIC -Xcompiler=-Wno-template-body -Xcompiler=-Wno-changes-meaning"/' \
			CMakeLists.txt || die
	fi
}

src_configure() {
	local mycmakeargs=(
		-DPRISMATIC_ENABLE_CLI=1
		-DPRISMATIC_ENABLE_GUI=$(usex gui 1 0)
		-DPRISMATIC_ENABLE_GPU=$(usex gpu 1 0)
		-DPRISMATIC_ENABLE_DOUBLE_PRECISION=$(usex double-precision 1 0)
	)

	# nvcc rejects a gcc newer than its toolkit supports; cuda_gccdir picks the
	# newest installed one it accepts. It returns nothing under a non-GNU
	# toolchain, and a path that does not exist where CHOST is not
	# *-pc-linux-gnu; FindCUDA then keeps its default. verified 2026-10-08
	if use gpu; then
		local cuda_gcc_bindir
		if cuda_gcc_bindir="$(cuda_gccdir)" && [[ -x ${cuda_gcc_bindir}/g++ ]]; then
			mycmakeargs+=( -DCUDA_HOST_COMPILER="${cuda_gcc_bindir}/g++" )
		fi
	fi

	cmake_src_configure
}

pkg_postinst() {
	if use gpu; then
		einfo "Without CUDAARCHS, USE=gpu builds code for one old architecture, and"
		einfo "newer cards run it through the driver's PTX JIT. A driver older than"
		einfo "the CUDA toolkit cannot JIT that PTX, and GPU simulations then return"
		einfo "all-zero output. Set CUDAARCHS to the card's compute capability, e.g."
		einfo "CUDAARCHS=86, and rebuild."
	fi
}
