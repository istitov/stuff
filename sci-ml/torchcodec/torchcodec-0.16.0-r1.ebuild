# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# 0.16.0 replaced its removed setuptools path with scikit-build-core.
DISTUTILS_USE_PEP517=scikit-build-core
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_EXT=1
PYTHON_COMPAT=( python3_{12..14} )

inherit cuda distutils-r1

DESCRIPTION="Decode/encode video and audio into PyTorch tensors via FFmpeg"
HOMEPAGE="
	https://github.com/meta-pytorch/torchcodec
	https://pypi.org/project/torchcodec/
"
SRC_URI="
	https://github.com/meta-pytorch/torchcodec/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="cuda"

# Upstream supports FFmpeg 4..9; this build links system FFmpeg.
RDEPEND="
	sci-ml/pytorch[${PYTHON_SINGLE_USEDEP}]
	media-video/ffmpeg:=
	cuda? (
		dev-util/nvidia-cuda-toolkit:=
		sci-ml/caffe2[cuda,-rocm]
	)
"
DEPEND="${RDEPEND}"
BDEPEND="
	$(python_gen_cond_dep '
		dev-python/pybind11[${PYTHON_USEDEP}]
	')
	dev-build/cmake
	virtual/pkgconfig
"

# Tests pull a video corpus from S3.
RESTRICT="test"

PATCHES=( "${FILESDIR}/${P}-avif-stub-signature.patch" )

python_compile() {
	# scikit-build-core maps these variables to CMake; its version provider
	# still honors BUILD_VERSION.
	export CMAKE_BUILD_TYPE=Release
	export BUILD_VERSION="${PV}"

	# Image decoders became mandatory-by-default in 0.16. Disable them to retain
	# video-only scope; their operations then fail at runtime. # verified 2026-08-14
	export TORCHCODEC_BUILD_IMAGE=0

	# Acknowledge upstream's licensing guard while linking system FFmpeg instead
	# of redistributing its S3-vendored binary.
	export I_CONFIRM_THIS_IS_NOT_A_LICENSE_VIOLATION=1

	# Torch's CMake enables CUDA whenever the toolkit is installed, even for CPU
	# builds, and nvcc rejects a gcc newer than its toolkit supports. Let
	# cuda_gccdir pick the newest installed gcc it accepts. verified 2026-10-08
	if use cuda || has_version -b dev-util/nvidia-cuda-toolkit; then
		# It returns nothing under a non-GNU toolchain, and a path that does
		# not exist where CHOST is not *-pc-linux-gnu; nvcc then keeps its
		# default host compiler.
		local cuda_gcc_bindir
		if cuda_gcc_bindir="$(cuda_gccdir)" && [[ -x ${cuda_gcc_bindir}/g++ ]]; then
			export CUDAHOSTCXX="${cuda_gcc_bindir}/g++"
		fi
	fi

	if use cuda; then
		export ENABLE_CUDA=1

		# With no list, Torch's CMake emits gencode flags for every architecture
		# it knows, down to compute_50, which CUDA 13 dropped. Carry PTX with the
		# fallback: a cubin alone would not load on a GPU newer than the default.
		# verified 2026-09-16
		if [[ -z ${TORCH_CUDA_ARCH_LIST} ]]; then
			ewarn "WARNING: torchcodec is being built for CUDA compute capability 7.5,"
			ewarn "plus PTX so the driver can JIT for a newer GPU. This default may"
			ewarn "not be optimal for your GPU."
			ewarn ""
			ewarn "To target your GPU, set TORCH_CUDA_ARCH_LIST through Portage's package.env"
			ewarn "mechanism and re-emerge torchcodec."
			ewarn ""
			ewarn "You can look up your GPU's CUDA compute capability at https://developer.nvidia.com/cuda-gpus"
			ewarn "or by running /opt/cuda/extras/demo_suite/deviceQuery | grep 'CUDA Capability'"
		fi
		export TORCH_CUDA_ARCH_LIST="${TORCH_CUDA_ARCH_LIST:-7.5+PTX}"
	else
		export ENABLE_CUDA=
	fi

	distutils-r1_python_compile
}
