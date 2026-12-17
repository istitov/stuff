# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 multiprocessing

DESCRIPTION="NVIDIA Math Python libraries"
HOMEPAGE="
	https://github.com/NVIDIA/nvmath-python
	https://docs.nvidia.com/cuda/nvmath-python/
	https://pypi.org/project/nvmath-python/
"
# PyPI ships wheels only; the release has no uploaded assets.
# verified 2026-12-17
SRC_URI="
	https://github.com/NVIDIA/${PN}/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64"

# Tests need an NVIDIA GPU.
RESTRICT="test"

PATCHES=(
	"${FILESDIR}/${P}-no-forced-strip.patch"
)

# The math libraries (cuBLAS, cuFFT, cuSOLVER, cuSPARSE, cuRAND) are
# dlopen()ed at run time through cuda-pathfinder, so they never show up as
# NEEDED; the toolkit provides them. The build reads only cuda.h and
# crt/host_defines.h. verified 2026-12-17
RDEPEND="
	dev-python/cuda-bindings[${PYTHON_USEDEP}]
	>=dev-python/cuda-core-0.5.0[${PYTHON_USEDEP}]
	<dev-python/cuda-core-2[${PYTHON_USEDEP}]
	>=dev-python/cuda-pathfinder-1.8.4[${PYTHON_USEDEP}]
	<dev-python/cuda-pathfinder-2[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.25[${PYTHON_USEDEP}]
	<dev-python/numpy-3[${PYTHON_USEDEP}]
	dev-util/nvidia-cuda-toolkit
"
DEPEND="dev-util/nvidia-cuda-toolkit"
# Upstream wants Cython >=3.3.0 for cython#7701 (negative cpdef enum values
# read back as 0), which only affects Python 3.15. Below that, 3.2 suffices
# (3.2 has the cython#7122 fix) and keeps this solvable next to cupy and
# cuda-core, which cap Cython below 3.3. Built and run against 3.2.9.
# Restore the 3.3.0 floor when python3_15 joins PYTHON_COMPAT.
# verified 2026-12-17
BDEPEND="
	>=dev-python/cython-3.2[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
"

python_compile() {
	# builder/utils.py looks for cuda.h under CUDA_PATH and sizes its
	# cythonize and build_ext pools from BUILD_NPROC (else every CPU).
	local -x CUDA_PATH="${BROOT}/opt/cuda"
	local -x BUILD_NPROC="$(makeopts_jobs)"
	distutils-r1_python_compile
}
