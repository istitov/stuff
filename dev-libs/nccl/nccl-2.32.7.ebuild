# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit cuda cmake python-any-r1

# Upstream tags carry a packaging revision (v2.32.7-1).
MY_PV="${PV}-1"

DESCRIPTION="NVIDIA Collective Communications Library for multi-GPU communication"
HOMEPAGE="https://developer.nvidia.com/nccl https://github.com/NVIDIA/nccl"
SRC_URI="https://github.com/NVIDIA/nccl/archive/refs/tags/v${MY_PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/${PN}-${MY_PV}"

LICENSE="Apache-2.0 BSD"
SLOT="0"
KEYWORDS="~amd64"
IUSE="static-libs"

RDEPEND=">=dev-util/nvidia-cuda-toolkit-13.4:="
DEPEND="${RDEPEND}"
# cuda_gccdir needs a gcc that nvcc accepts; 13.4's crt/host_config.h
# accepts up to gcc 16. verified 2026-12-28
BDEPEND="
	${PYTHON_DEPS}
	<sys-devel/gcc-17_pre[cxx]
"

PATCHES=(
	"${FILESDIR}"/${P}-pkgconfig.patch
	"${FILESDIR}"/${P}-optional-static.patch
)

src_prepare() {
	cuda_src_prepare
	cmake_src_prepare
}

src_configure() {
	local cuda_gcc_bindir
	cuda_gcc_bindir="$(cuda_gccdir)" || die
	local -x CC="${cuda_gcc_bindir}/gcc"
	local -x CXX="${cuda_gcc_bindir}/g++"
	local -x CUDAHOSTCXX="${CXX}"
	cuda_add_sandbox -w

	local mycmakeargs=(
		-DCMAKE_CUDA_COMPILER="${CUDA_PATH:-${ESYSROOT}/opt/cuda}/bin/nvcc"
		-DCMAKE_CUDA_HOST_COMPILER="${CUDAHOSTCXX}"
		-DPython3_EXECUTABLE="${PYTHON}"
		-DNCCL_GIT_BRANCH=v${MY_PV}
		-DNCCL_INSTALL_STATIC=$(usex static-libs)
	)
	# Without CUDAARCHS, NCCL builds every architecture the toolkit knows.
	[[ -n ${CUDAARCHS} ]] \
		&& mycmakeargs+=( -DCMAKE_CUDA_ARCHITECTURES="${CUDAARCHS}" )

	cmake_src_configure
}

src_install() {
	cmake_src_install
	dodoc README.md
}
