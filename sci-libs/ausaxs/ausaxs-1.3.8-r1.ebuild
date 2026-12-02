# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

PATCHES=( "${FILESDIR}/${PN}-1.3.1-tests-ctest.patch" )

DESCRIPTION="Efficient small-angle X-ray scattering (SAXS) fitting and analysis"
HOMEPAGE="https://github.com/AUSAXS/AUSAXS"
SRC_URI="https://github.com/AUSAXS/AUSAXS/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/AUSAXS-${PV}"

LICENSE="LGPL-3+"
# libausaxs carries no SONAME and its installed headers change between
# micro releases (1.3.2 reworks Atom, Body and the histogram managers).
# verified 2026-11-02
SLOT="0/${PV}"
KEYWORDS="~amd64 ~arm ~arm64"
IUSE="doc executables test"

# Installed headers include gcem.hpp (math/ConstexprMath.h) and CLI/CLI.hpp
# (api/cli/detail/CLICommon.h). 1.3.8 moved BS_thread_pool.hpp out of the
# headers into MultiThreading.cpp, so the pool is needed only to build.
# verified 2026-12-02
RDEPEND="
	dev-cpp/cli11
	dev-cpp/gcem
	net-misc/curl:=
"
DEPEND="
	${RDEPEND}
	dev-cpp/bshoshany-thread-pool
	dev-libs/pocketfft
	test? ( >=dev-cpp/catch-3:0 )
"
BDEPEND="
	doc? ( app-text/doxygen )
"
RESTRICT="!test? ( test )"

src_prepare() {
	# Use the user's flags. 1.3.8 no longer links libgcc/libstdc++ statically.
	# verified 2026-11-25
	sed -i \
		-e '/^[[:space:]]*-O3$/d' \
		-e '/^[[:space:]]*-ffast-math$/d' \
		-e '/^[[:space:]]*-pipe$/d' \
		-e '/list(APPEND CompilerFlags ${MARCH_FLAG})/d' \
		cmake/setup_compile_commands.cmake || die
	sed -i -e '/^set(CMAKE_CXX_FLAGS "")/d' tests/CMakeLists.txt || die
	# Exercises the GPU backend installer, disabled in src_configure, and
	# includes miniz.h whether or not the downloader is built.
	rm tests/feature/gpu/gpu_installer.cpp || die

	# dobin takes the executable from the build tree, so keep the build-tree
	# RUNPATH out of it; it links the ausaxs libraries statically.
	printf '\n%s\n' \
		'set_target_properties(ausaxs PROPERTIES BUILD_WITH_INSTALL_RPATH ON)' \
		>> executable/CMakeLists.txt || die

	cmake_src_prepare
}

src_configure() {
	local mycmakeargs=(
		-DCMAKE_BUILD_TYPE=Release
		-DPOCKETFFT=ON
		-DUSE_SYSTEM_POCKETFFT=ON
		# The SYCL GPU backend needs AdaptiveCpp, which is not packaged.
		-DCMAKE_DISABLE_FIND_PACKAGE_AdaptiveCpp=ON
		# "ausaxs gpu install" downloads prebuilt GPU backends from GitHub
		# and unpacks them into the user's home with a FetchContent miniz;
		# without it the command reports that this build cannot install
		# them. verified 2026-11-07
		-DGPU_DOWNLOADER=OFF
		-DBUILD_TESTS=$(usex test)
		-DBUILD_EXECUTABLES=$(usex executables)
		-DSTATIC_CURL=OFF
		-DARCH=auto
		# The per-architecture -march flag is dropped in src_prepare, so the
		# upstream allow-list only serves to reject other architectures.
		-DALLOW_UNKNOWN_ARCHITECTURE=ON
		-DUSE_SYSTEM_GCEM=ON
		-DUSE_SYSTEM_CLI11=ON
		-DUSE_SYSTEM_THREADPOOL=ON
		-DUSE_SYSTEM_CATCH=ON
		-DFETCHCONTENT_FULLY_DISCONNECTED=ON
	)
	cmake_src_configure
}

src_compile() {
	local targets=( libausaxs )
	use executables && targets+=( ausaxs )
	use test && targets+=( tests )
	cmake_src_compile "${targets[@]}"

	use doc && cmake_src_compile doc
}

src_test() {
	# These download residue definitions from files.rcsb.org and pass with
	# the network sandbox off. verified 2026-10-17
	# The CCD definitions test, new in 1.3.7, downloads its ligand files the
	# same way. verified 2026-12-02
	# cmake.eclass word-splits the patterns, so "." stands in for spaces.
	local CMAKE_SKIP_TESTS=()
	if has network-sandbox ${FEATURES}; then
		CMAKE_SKIP_TESTS+=(
			"^ResidueParser:.CCD.definitions$"
			"^CIFReader:.file.residues.agrees.with.PDB$"
			"^ResidueParser:.cif_reader_all$"
			"^ResidueParser:.cif_reader_single$"
			"^ResidueParser:.parse_all$"
			"^Curl::download$"
		)
	fi
	cmake_src_test -j 8
}

src_install() {
	cmake_src_install

	use executables && dobin "${BUILD_DIR}/bin/ausaxs"

	# Upstream's install target omits its public headers.
	insinto /usr/include/ausaxs
	doins -r include/api/.
	doins -r include/core/.
	doins -r include/em/.
	doins -r include/gpu/.
	doins -r include/math/.
	doins -r include/rigidbody/.

	if use doc; then
		HTML_DOCS=( "${BUILD_DIR}/docs/html/." )
	fi
	einstalldocs
}
