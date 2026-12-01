# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

ROCM_VERSION=${PV}

inherit cmake edo fortran-2 rocm

DESCRIPTION="CU / ROCM agnostic marshalling library for LAPACK routines on the GPU"
HOMEPAGE="https://github.com/ROCm/rocm-libraries/tree/develop/projects/hipsolver"
# Post-7.2.4 component assets use therock-* tags.
SRC_URI="https://github.com/ROCm/rocm-libraries/releases/download/therock-$(ver_cut 1-2)/hipsolver.tar.gz -> hipsolver-${PV}.tar.gz"
S="${WORKDIR}/hipsolver"

REQUIRED_USE="${ROCM_REQUIRED_USE}"

LICENSE="MIT"
SLOT="0/$(ver_cut 1-2)"
KEYWORDS="~amd64"
IUSE="sparse test"

RESTRICT="!test? ( test )"

RDEPEND="
	dev-util/hip:${SLOT}
	sci-libs/rocSOLVER:${SLOT}
	sci-libs/rocBLAS:${SLOT}
	sci-libs/flexiblas
	sparse? (
		sci-libs/suitesparseconfig
		sci-libs/rocSPARSE:${SLOT}
		sci-libs/cholmod:=
	)
"
DEPEND="
	${RDEPEND}
	test? (
		dev-cpp/gtest
	)
"
BDEPEND="
	dev-build/rocm-cmake
	sparse? ( virtual/pkgconfig )
"

PATCHES=(
	"${FILESDIR}"/${PN}-7.0.1-find-cholmod.patch
)

src_configure() {
	rocm_use_clang

	local mycmakeargs=(
		-DGPU_TARGETS="$(get_amdgpu_flags)"
		-DBUILD_FILE_REORG_BACKWARD_COMPATIBILITY=OFF
		-DROCM_SYMLINK_LIBS=OFF
		-DBUILD_WITH_SPARSE=$(usex sparse ON OFF)
		# Upstream builds the Fortran bindings by default on UNIX and installs
		# libhipsolver_fortran.so; fortran-2 provides the compiler and runtime.
		# verified 2026-11-28
		-DBUILD_FORTRAN_BINDINGS=ON
		-DBUILD_CLIENTS_TESTS=$(usex test ON OFF)
		# The extra compatibility tests need installed hipBLAS/hipSPARSE.
		-DBUILD_HIPBLAS_TESTS=OFF
		-DBUILD_HIPSPARSE_TESTS=OFF
		# Avoid the default static OpenBLAS network build; system LAPACK supplies
		# the required geev symbols. # verified 2026-08-30
		-DHIPSOLVER_INTERNAL_LAPACK_BUILD=OFF
		# Providers lack LAPACKConfig.cmake; use CMake's FindLAPACK module.
		-DHIPSOLVER_FIND_PACKAGE_LAPACK_CONFIG=OFF
		# Prevent automagic host MKL selection. FlexiBLAS matches rocBLAS and
		# retains runtime provider choice. # verified 2026-08-30
		-DBLA_PREFER_PKGCONFIG=ON
		-DBLA_PKGCONFIG_BLAS=flexiblas
		-DBLA_PKGCONFIG_LAPACK=flexiblas
		-DBLA_VENDOR=FlexiBLAS
	)

	cmake_src_configure
}

src_test() {
	check_amdgpu
	# hipsolver-test registers no ctest tests; run the checkin subset the
	# way rocSOLVER does, against reference LAPACK. verified 2026-11-30
	local lib
	lib=$(find "${BUILD_DIR}" -name "libhipsolver.so*" -type f -print -quit)
	[[ -n ${lib} ]] || die "libhipsolver.so not found in the build tree"
	cd "${BUILD_DIR}"/clients/staging || die
	FLEXIBLAS=NETLIB LD_LIBRARY_PATH="${lib%/*}" \
		edob ./hipsolver-test --gtest_filter="checkin*"
}
