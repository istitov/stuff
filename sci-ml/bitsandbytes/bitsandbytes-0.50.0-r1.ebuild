# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
# Upstream uses scikit_build_core.setuptools.build_meta, not its native backend.
DISTUTILS_USE_PEP517=standalone
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )
ROCM_VERSION=6.3

inherit cuda distutils-r1 rocm

DESCRIPTION="k-bit quantization (QLoRA) and 8-bit optimizers for PyTorch"
HOMEPAGE="https://github.com/bitsandbytes-foundation/bitsandbytes"
SRC_URI="
	https://github.com/bitsandbytes-foundation/${PN}/archive/refs/tags/${PV}.tar.gz
		-> ${P}.gh.tar.gz
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Default backend is CPU; CUDA and ROCm backends are mutually exclusive.
IUSE="cuda rocm"
REQUIRED_USE="?? ( cuda rocm )"

# The HIP extension links and uses these ROCm libraries at runtime. Upstream
# requires hipBLAS, hipRAND, and hipBLASLt; rocBLAS links transitively on Linux
# but remains a direct header/ABI dependency, so retain :=. # verified 2026-08-30
RDEPEND="
	>=sci-ml/pytorch-2.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/pytorch-3[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/numpy-1.17[${PYTHON_USEDEP}]
		>=dev-python/packaging-20.9[${PYTHON_USEDEP}]
	')
	cuda? (
		>=dev-util/nvidia-cuda-toolkit-11.8:=
		<dev-util/nvidia-cuda-toolkit-14
		sci-ml/caffe2[cuda,-rocm]
	)
	rocm? (
		dev-util/hip:=
		sci-libs/hipBLAS:=
		sci-libs/hipBLASLt:=
		sci-libs/hipRAND:=
		sci-libs/rocBLAS:=
	)
"
DEPEND="${RDEPEND}"
BDEPEND="
	>=dev-build/cmake-3.22.1
	dev-build/ninja
	$(python_gen_cond_dep '
		dev-python/scikit-build-core[${PYTHON_USEDEP}]
		>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
		>=dev-python/trove-classifiers-2025.8.6.13[${PYTHON_USEDEP}]
	')
"

PATCHES=(
	# clang 23 (ROCm 10.1) rejects bf16x2 operands to
	# __builtin_amdgcn_fdot2_f32_bf16. # verified 2026-10-28
	"${FILESDIR}"/${PN}-0.50.0-bf16-dot2-operands.patch
)

src_prepare() {
	distutils-r1_src_prepare
	use cuda && cuda_src_prepare
}

src_compile() {
	# CMAKE_ARGS selects the backend and forwards its architecture targets.
	local cmake_args=()
	if use cuda; then
		local gccdir target capability
		local cuda_targets=()
		gccdir=$(cuda_gccdir) || die
		export CC="${gccdir}/gcc" CXX="${gccdir}/g++"
		cmake_args+=(
			-DCOMPUTE_BACKEND=cuda
			"-DCMAKE_CUDA_HOST_COMPILER=${gccdir}/g++"
		)

		if [[ -n ${NVPTX_TARGETS} ]]; then
			for target in ${NVPTX_TARGETS}; do
				cuda_targets+=( "${target#sm_}" )
			done
		elif [[ -n ${CUDAARCHS} ]]; then
			for target in ${CUDAARCHS//[;,]/ }; do
				target=${target#sm_}
				cuda_targets+=( "${target//./}" )
			done
		fi

		if [[ ${#cuda_targets[@]} -gt 0 ]]; then
			capability=$(IFS=';'; printf '%s' "${cuda_targets[*]}")
			cmake_args+=( "-DCOMPUTE_CAPABILITY=${capability}" )
		fi
	elif use rocm; then
		cmake_args+=(
			-DCOMPUTE_BACKEND=hip
			"-DAMDGPU_TARGETS=$(get_amdgpu_flags)"
		)
	fi
	export CMAKE_ARGS="${CMAKE_ARGS} ${cmake_args[*]}"

	distutils-r1_src_compile
}

PATCHES+=( "${FILESDIR}/${PN}-0.50.1-respect-avx512-target.patch" )
