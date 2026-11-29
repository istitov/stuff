# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{10..15} )
ROCM_VERSION=${PV}

inherit cmake edo flag-o-matic python-any-r1 toolchain-funcs rocm

DESCRIPTION="Basic Linear Algebra Subroutines for sparse computation"
HOMEPAGE="https://github.com/ROCm/rocm-libraries/tree/develop/projects/rocsparse"

SRC_URI="
	https://github.com/ROCm/rocm-libraries/releases/download/therock-${PV%.0}/rocsparse.tar.gz
		-> rocsparse-${PV}.tar.gz
test? (
https://distfiles.gentoo.org/distfiles/be/rocSPARSE_amazon0312.tar.gz
https://distfiles.gentoo.org/distfiles/ad/rocSPARSE_Chebyshev4.tar.gz
https://distfiles.gentoo.org/distfiles/47/rocSPARSE_sme3Dc.tar.gz
https://distfiles.gentoo.org/distfiles/1b/rocSPARSE_webbase-1M.tar.gz
https://distfiles.gentoo.org/distfiles/cb/rocSPARSE_rma10.tar.gz
https://distfiles.gentoo.org/distfiles/df/rocSPARSE_bibd_22_8.tar.gz
https://distfiles.gentoo.org/distfiles/63/rocSPARSE_mac_econ_fwd500.tar.gz
https://distfiles.gentoo.org/distfiles/24/rocSPARSE_mc2depi.tar.gz
https://distfiles.gentoo.org/distfiles/72/rocSPARSE_scircuit.tar.gz
https://distfiles.gentoo.org/distfiles/1d/rocSPARSE_ASIC_320k.tar.gz
https://distfiles.gentoo.org/distfiles/11/rocSPARSE_bmwcra_1.tar.gz
https://distfiles.gentoo.org/distfiles/15/rocSPARSE_nos1.tar.gz
https://distfiles.gentoo.org/distfiles/ee/rocSPARSE_nos2.tar.gz
https://distfiles.gentoo.org/distfiles/c4/rocSPARSE_nos3.tar.gz
https://distfiles.gentoo.org/distfiles/8d/rocSPARSE_nos4.tar.gz
https://distfiles.gentoo.org/distfiles/46/rocSPARSE_nos5.tar.gz
https://distfiles.gentoo.org/distfiles/c0/rocSPARSE_nos6.tar.gz
https://distfiles.gentoo.org/distfiles/bc/rocSPARSE_nos7.tar.gz
https://distfiles.gentoo.org/distfiles/5c/rocSPARSE_shipsec1.tar.gz
https://distfiles.gentoo.org/distfiles/dc/rocSPARSE_mplate.tar.gz
https://distfiles.gentoo.org/distfiles/d2/rocSPARSE_qc2534.tar.gz
https://distfiles.gentoo.org/distfiles/f1/rocSPARSE_Chevron2.tar.gz
https://distfiles.gentoo.org/distfiles/d9/rocSPARSE_Chevron3.tar.gz
https://distfiles.gentoo.org/distfiles/29/rocSPARSE_Chevron4.tar.gz
)"

S="${WORKDIR}/rocsparse"

LICENSE="MIT"
SLOT="0/$(ver_cut 1-2)"
KEYWORDS="~amd64"
IUSE="benchmark test"
REQUIRED_USE="${ROCM_REQUIRED_USE}"

RDEPEND="
	dev-util/hip:${SLOT}
	sci-libs/rocPRIM:${SLOT}
	sci-libs/rocBLAS:${SLOT}
	dev-util/roctracer:${SLOT}
"
# Overlay -r90: the tests link gtest, so it is a DEPEND, not a BDEPEND.
DEPEND="
	${RDEPEND}
	test? ( dev-cpp/gtest )
"
BDEPEND="
	dev-build/rocm-cmake
	test? (
		>=dev-build/cmake-3.22
		$(python_gen_any_dep "dev-python/pyyaml[\${PYTHON_USEDEP}]")
	)
"

RESTRICT="!test? ( test )"

python_check_deps() {
	if use test; then
		python_has_version "dev-python/pyyaml[${PYTHON_USEDEP}]"
	fi
}

src_prepare() {
	# libc++ does not include <exception> transitively
	sed -e "/#include <iostream>/i #include <exception>" \
		-i library/src/include/rocsparse_control.hpp || die

	cmake_src_prepare

	# Test need download data from https://sparse-files.engr.tamu.edu (or other mirror site), check MD5,
	# unpack and convert them into csr format
	# This process is handled default by ${S}/cmake/ClientMatrices.cmake, but should be the responsibility of portage.
	if use test; then
		mkdir -p "${BUILD_DIR}"/clients/matrices || die
		# compile and use the mtx2csr converter. Do not use any optimization flags, because it causes error!
		edo $(tc-getCXX) deps/convert.cpp -o deps/convert
		# Overlay -r90: a failed conversion dies instead of silently dropping
		# that matrix's tests. Enumerate first so a failed find also reaches
		# the parent shell instead of dying in a subshell. verified 2026-10-27
		find "${WORKDIR}" -maxdepth 2 -regextype egrep \
			-regex ".*/(.*)/\1\\.mtx" -print0 > "${T}/matrices.list" || die
		local mtxfile destination
		while IFS= read -r -d '' mtxfile; do
			destination=${BUILD_DIR}/clients/matrices/$(basename -s '.mtx' "${mtxfile}").csr
			ebegin "Converting ${mtxfile} to ${destination}"
			deps/convert "${mtxfile}" "${destination}"
			eend $? || die "converting ${mtxfile} failed"
		done < "${T}/matrices.list"
	fi
}

src_configure() {
	rocm_use_clang

	# tons of warnings in tests
	append-cxxflags -Wno-explicit-specialization-storage-class

	local mycmakeargs=(
		-DCMAKE_SKIP_RPATH=ON
		-DGPU_TARGETS="$(get_amdgpu_flags)"
		-DBUILD_CLIENTS_SAMPLES=OFF
		# Only the samples use the Fortran API; the tests would still enable
		# Fortran and compile the module. verified 2026-11-28
		-DBUILD_FORTRAN_CLIENTS=OFF
		-DBUILD_CLIENTS_TESTS=$(usex test ON OFF)
		-DBUILD_CLIENTS_BENCHMARKS=$(usex benchmark ON OFF)
		-DBUILD_WITH_ROCBLAS=ON
	)

	use test && mycmakeargs+=( -DPython3_EXECUTABLE=${PYTHON} )

	cmake_src_configure
}

src_test() {
	check_amdgpu
	# no RPATH: use the library from the build tree, not an installed one
	local -x LD_LIBRARY_PATH="${BUILD_DIR}/library"
	# host-side unit tests
	cmake_src_test

	# upstream "standard" category; nightly and stress tests run for hours
	# csritilu0 diverges on gfx1100 depending on the preceding tests (f32 sync_split),
	# and async_split with Chevron2 fails intermittently
	cd "${BUILD_DIR}/clients/staging" || die
	edob ./rocsparse-test --gtest_filter="quick/*:pre_checkin/*-*known_bug*:*csritilu0*precond*"
}

src_install() {
	cmake_src_install

	if use benchmark; then
		cd "${BUILD_DIR}" || die
		dobin clients/staging/rocsparse-bench
	fi
}
