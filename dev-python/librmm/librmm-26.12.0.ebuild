# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

# GitHub and librmm/VERSION use zero-padded 26.12.00; PyPI normalizes to ${PV}.
MY_PV="26.12.00"

# Match the CCCL, NVTX and CPM pins in rapids-cmake. Verified 2026-12-31.
CPM_PV="0.42.0"
CCCL_COMMIT="084c5e6673faff38b8d2785982c01be055025b29"
NVTX3_COMMIT="69c9949150ac1c310758a304082228a36d5e4758"

DESCRIPTION="RAPIDS Memory Manager — C++ library (librmm)"
HOMEPAGE="https://github.com/rapidsai/rmm"
SRC_URI="
	https://github.com/rapidsai/rmm/archive/refs/tags/v${MY_PV}.tar.gz
		-> rmm-${MY_PV}.gh.tar.gz
	https://github.com/rapidsai/rapids-cmake/archive/refs/tags/v${MY_PV}.tar.gz
		-> rapids-cmake-${MY_PV}.gh.tar.gz
	https://github.com/NVIDIA/cccl/archive/${CCCL_COMMIT}.tar.gz
		-> cccl-${CCCL_COMMIT}.gh.tar.gz
	https://github.com/NVIDIA/NVTX/archive/${NVTX3_COMMIT}.tar.gz
		-> NVTX-${NVTX3_COMMIT}.gh.tar.gz
	https://github.com/cpm-cmake/CPM.cmake/releases/download/v${CPM_PV}/CPM.cmake
		-> CPM.cmake-${CPM_PV}
"
# python/librmm's CMake driver builds the repository's cpp/ tree.
S="${WORKDIR}/rmm-${MY_PV}/python/librmm"

# Bundled NVTX and CCCL headers use additional licenses. Verified 2026-12-31.
LICENSE="Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD Boost-1.0"
SLOT="0"
KEYWORDS="~amd64"

RESTRICT="test"

RDEPEND="
	~dev-python/rapids-logger-0.3.0[${PYTHON_USEDEP}]
"
DEPEND="
	${RDEPEND}
	dev-util/nvidia-cuda-toolkit:=
"
BDEPEND="
	>=dev-build/cmake-4
	<dev-build/cmake-4.5
	dev-build/ninja
	~dev-python/rapids-logger-0.3.0[${PYTHON_USEDEP}]
	>=dev-python/scikit-build-core-0.11.0[${PYTHON_USEDEP}]
"

python_prepare_all() {
	# Use the wrapped scikit-build-core backend directly; dependencies are
	# already unsuffixed and static. # verified 2026-06-10
	sed -i \
		-e 's/build-backend = "rapids_build_backend.build"/build-backend = "scikit_build_core.build"/' \
		-e '/"rapids-build-backend>=0.4.0,<0.5.0",/d' \
		pyproject.toml || die

	# RMM includes CCCL's deprecated stream_ref header under -Werror; use its
	# documented compatibility macro. # verified 2026-06-10
	sed -i \
		-e '/^  LANGUAGES CXX)/a add_compile_definitions(CCCL_IGNORE_DEPRECATED_STREAM_REF_HEADER)' \
		../../cpp/CMakeLists.txt || die

	distutils-r1_python_prepare_all
}

python_compile() {
	# Finding an existing rmm makes CMake skip the native install targets.
	# rmm checks rapids-cmake out from its moving release/X.Y branch; pin the
	# matching release tag instead. verified 2026-10-08
	local -x CMAKE_ARGS="${CMAKE_ARGS}
		-DCMAKE_DISABLE_FIND_PACKAGE_rmm=ON
		-DFETCHCONTENT_SOURCE_DIR_RAPIDS-CMAKE=${WORKDIR}/rapids-cmake-${MY_PV}
		-DFETCHCONTENT_SOURCE_DIR_CCCL=${WORKDIR}/cccl-${CCCL_COMMIT}
		-DFETCHCONTENT_SOURCE_DIR_NVTX3=${WORKDIR}/NVTX-${NVTX3_COMMIT}
		-DCPM_DOWNLOAD_LOCATION=${DISTDIR}/CPM.cmake-${CPM_PV}
		-DFETCHCONTENT_FULLY_DISCONNECTED=ON
	"
	distutils-r1_python_compile
}
