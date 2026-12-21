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

# Match the upstream NumPy and CUDA-pathfinder runtime bounds. CUDA is not
# optional: the build includes cublas_v2.h and the other CUDA headers, and the
# HIP backend is not wired up. verified 2026-11-28
DEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	<dev-python/numpy-2.6[${PYTHON_USEDEP}]
	>=dev-util/nvidia-cuda-toolkit-12.0[profiler]
	>=dev-python/cuda-pathfinder-1.3.4[${PYTHON_USEDEP}]
	<dev-python/cuda-pathfinder-2[${PYTHON_USEDEP}]
"
RDEPEND="${DEPEND}"
# Upstream pins Cython below 3.3 without a stated reason. Built with
# Cython 3.3.2, the core, creation, math, manipulation, linalg, random
# and fft tests pass on a CUDA GPU apart from two TakeTypeMismatch cases
# (failing the same way on a Cython 3.2 build), test expectations that
# NumPy 2.5 and pytest outdated, and the fft callback tests, which fail
# because this release looks for libcufft_static.a only under lib64/
# (fixed in 14.2.0), so the cap is dropped. verified 2026-12-21
BDEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
	>=dev-python/cython-3.2[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

PATCHES=(
	# CUDA 13.3 defines SpGEAM as an enum; guard it by CUSPARSE_VERSION.
	# verified 2026-06-02
	"${FILESDIR}"/cupy-14.1.1-cusparse-spgeam-cuda133.patch.xz
)

src_prepare() {
	# eapply cannot decompress xz patches.
	local p b
	mkdir -p "${T}"/patches || die
	for p in "${FILESDIR}"/*.patch.xz; do
		b=${p##*/}
		xz -dc "${p}" > "${T}/patches/${b%.xz}" || die
	done
	local i
	for i in "${!PATCHES[@]}"; do
		b=${PATCHES[i]##*/}
		PATCHES[i]="${T}/patches/${b%.xz}"
	done

	default
	eapply "${FILESDIR}/cupy-14-numpy25-cross-reference.patch"
	# cuSPARSELt 0.7 removed cusparseLtMatmulAlgSelectionDestroy, and 0.7.1's
	# library lacks two functions its header declares. verified 2026-11-28
	eapply "${FILESDIR}/cupy-14-cusparselt-0.7.patch"
	# irfftn with a length-1 real output axis takes the n-D plan and drops
	# NumPy's projection of non-Hermitian input. verified 2026-12-03
	eapply "${FILESDIR}/cupy-14-singleton-irfftn.patch"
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
