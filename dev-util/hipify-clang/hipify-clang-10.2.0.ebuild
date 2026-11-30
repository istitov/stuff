# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

LLVM_COMPAT=( 23 )

inherit cmake flag-o-matic llvm-r2

DESCRIPTION="A set of tools to translate CUDA source code into portable HIP C++"
HOMEPAGE="https://github.com/ROCm/HIPIFY"
SRC_URI="https://github.com/ROCm/HIPIFY/archive/therock-${PV%.0}.tar.gz -> HIPIFY-${PV}.tar.gz"
S="${WORKDIR}/HIPIFY-therock-${PV%.0}"

LICENSE="MIT"
SLOT="0/$(ver_cut 1-2)"
KEYWORDS="~amd64"
IUSE="test"
RESTRICT="!test? ( test )"

DEPEND="
	$(llvm_gen_dep "
		llvm-core/clang:\${LLVM_SLOT}=
		llvm-core/llvm:\${LLVM_SLOT}=
	")
"
RDEPEND="${DEPEND}"
# The lit suite translates CUDA sources, so it needs the toolkit's headers.
BDEPEND="
	test? (
		dev-python/lit
		dev-util/nvidia-cuda-toolkit
	)
"

PATCHES=(
	"${FILESDIR}/${PN}-7.0.1-fix-clang-libs.patch"
)

src_prepare() {
	cmake_src_prepare

	# Set clang resource prefix to /usr/lib/clang/...
	sed -i 's:/lib/llvm/lib/clang/:/lib/clang/:' src/main.cpp || die
	# The lit tests pass --clang-resource-directory from the same assumption.
	sed -i 's:set (HIPIFY_CLANG_RES "${LLVM_LIBRARY_DIRS}/clang/:set (HIPIFY_CLANG_RES "'"${EPREFIX}"'/usr/lib/clang/:' \
		CMakeLists.txt || die

	# do not dereference an empty OptionalFileEntryRef for headers that are not found
	sed -e 's/auto f = &file->getFileEntry();/auto f = file ? \&file->getFileEntry() : nullptr;/' \
		-i src/HipifyAction.cpp || die

	# libc++ does not include <vector> transitively
	sed -e "/#include <list>/a #include <vector>" -i src/Statistics.h || die
}

src_configure() {
	# 928906: CMakeLists.txt ignores CC/CXX, switches compiler to clang
	# and fails if non-compatible CFLAGS/CXXFLAGS are used
	strip-unsupported-flags

	local mycmakeargs=(
		-DCMAKE_PREFIX_PATH="$(get_llvm_prefix)/$(get_libdir)/cmake/llvm"
		-DHIPIFY_CLANG_TESTS=$(usex test)
	)
	# AddLLVM's default lit command is llvm-lit beside a tools dir this
	# standalone build leaves empty, so point it at the installed lit.
	use test && mycmakeargs+=(
		-DCUDAToolkit_ROOT="${EPREFIX}/opt/cuda"
		-DLLVM_EXTERNAL_LIT="$(type -P lit)"
	)

	cmake_src_configure
}

src_test() {
	# tests/lit.cfg leaves out the CUB, cuDNN, cuTensor, cuFile and cuSPARSELt
	# tests unless their root paths are given, and the CUB tests on CUDA 13.
	# The synthetic driver/runtime API tests fail with CUDA 13.5, newer than
	# the 13.2 clang 23 supports. verified 2026-11-30
	local -x LIT_FILTER_OUT='synthetic/(driver_functions|runtime_defines|runtime_functions)\.cu'
	cmake_build test-hipify
}
