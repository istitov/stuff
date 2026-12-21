# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools

inherit distutils-r1 prefix pypi cuda

DESCRIPTION="CuPy: A NumPy-compatible array library accelerated by CUDA"
HOMEPAGE="https://cupy.dev/"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

PATCHES=(
	"${FILESDIR}/cupy-14-numpy25-cross-reference.patch"
	# cuSPARSELt 0.7 removed cusparseLtMatmulAlgSelectionDestroy, and 0.7.1's
	# library lacks two functions its header declares. Ported to the 14.3.0
	# header, which dropped its stub branch. verified 2026-12-17
	"${FILESDIR}/${P}-cusparselt-0.7.patch"
	# irfftn with a length-1 real output axis takes the n-D plan and drops
	# NumPy's projection of non-Hermitian input. verified 2026-12-03
	"${FILESDIR}/cupy-14-singleton-irfftn.patch"
)

# Match the upstream NumPy and CUDA-pathfinder runtime bounds. CUDA is not
# optional: the build includes cuda.h and the cuFFT and cuRAND headers, and
# the HIP backend is not wired up.
# From 14.3.0, CUDA builds default to CUDA Python: cuBLAS, cuSPARSE, cuRAND
# and cuSOLVER come through nvmath-python at run time, and the build imports
# and cimports nvmath-python and cuda-bindings. Their bounds are setup.py's
# install_requires; cuda-core is required alongside them. The CUDA 13
# bindings make this a CUDA 13 build. verified 2026-12-17
DEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	<dev-python/numpy-2.7[${PYTHON_USEDEP}]
	>=dev-util/nvidia-cuda-toolkit-13.0[profiler]
	>=dev-python/cuda-pathfinder-1.3.4[${PYTHON_USEDEP}]
	<dev-python/cuda-pathfinder-2[${PYTHON_USEDEP}]
	>=dev-python/cuda-bindings-13.0.1[${PYTHON_USEDEP}]
	<dev-python/cuda-bindings-14[${PYTHON_USEDEP}]
	>=dev-python/nvmath-python-1.1.0[${PYTHON_USEDEP}]
	<dev-python/nvmath-python-2[${PYTHON_USEDEP}]
"
RDEPEND="
	${DEPEND}
	dev-python/cuda-core[${PYTHON_USEDEP}]
"
# Upstream pins Cython below 3.3 without a stated reason. Built with
# Cython 3.3.2, the core, creation, math, manipulation, linalg, random
# and fft tests pass on a CUDA GPU apart from two TakeTypeMismatch cases
# that fail the same way on a Cython 3.2 build, so the cap is dropped.
# verified 2026-12-21
BDEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
	>=dev-python/cython-3.2[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	default
	eprefixify cupy/cuda/compiler.py
	cuda_src_prepare
}

src_compile() {
	local targets=() a
	if [[ -n ${NVPTX_TARGETS} ]]; then
		targets=( ${NVPTX_TARGETS} )
	elif [[ -n ${CUDAARCHS} ]]; then
		for a in ${CUDAARCHS//[;,]/ }; do
			targets+=( "sm_${a}" )
		done
	fi

	if [[ ${#targets[@]} -gt 0 ]]; then
		local supported=() codegen=()
		local s target ok

		while IFS= read -r s; do
			supported+=( "${s}" )
		done < <(nvcc --list-gpu-code) || die

		for target in "${targets[@]}"; do
			ok=
			for s in "${supported[@]}"; do
				[[ ${s} == "${target}" ]] && ok=1 && break
			done

			if [[ -n ${ok} ]]; then
				codegen+=( "arch=${target/sm_/compute_},code=${target}" )
			else
				ewarn "Skipping unsupported CUDA target ${target} for toolkit $(cuda_toolkit_version)"
			fi
		done

		[[ ${#codegen[@]} -gt 0 ]] \
			|| die "No supported CUDA targets (from NVPTX_TARGETS/CUDAARCHS)"

		local IFS=';'
		export CUPY_NVCC_GENERATE_CODE="${codegen[*]}"
	fi

	export NVCC="nvcc ${NVCCFLAGS}"
	distutils-r1_src_compile
}
