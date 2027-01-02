# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
# The configure step imports sqlite3 to assemble the tuning database.
PYTHON_REQ_USE="sqlite"

inherit cmake python-any-r1 toolchain-funcs

DESCRIPTION="Ahead of Time (AOT) Triton Math Library"
HOMEPAGE="https://github.com/ROCm/aotriton"
# Tag commit and tree IDs embedded in the generated image signatures.
export AOTRITON_CI_SUPPLIED_SHA1="6e00ef3e335b45dfb49065259533b59c68995bfe"
export AOTRITON_GIT_TREESHA1="0a9c220761603465c794bc6522564452d43ebc23"

# third_party/triton gitlink and its cmake/llvm-hash.txt.
TRITON_COMMIT="db82b800cd4b73e3fa586e1819b314f53bfbad4c"
TRITON_LLVM="llvm-7f77ca0d-ubuntu-x64"
# Triton's pyproject.toml specifies cmake>=3.20,<4.0. Only its wheel build
# uses the private amd64 CMake executable. Verified 2027-01-01.
TRITON_CMAKE="3.31.10"
AITER_PV="0.1.11"
SRC_URI="
	https://github.com/ROCm/aotriton/archive/refs/tags/${PV}.tar.gz -> ${P}.gh.tar.gz
	https://github.com/ROCm/triton/archive/${TRITON_COMMIT}.tar.gz
		-> triton-${TRITON_COMMIT}.gh.tar.gz
	https://oaitriton.blob.core.windows.net/public/llvm-builds/${TRITON_LLVM}.tar.gz
	https://files.pythonhosted.org/packages/cc/0a/2f17b5cc0d3ac1ce2324364c044d170d06167f8d6b7464ee76857114d95e/cmake-${TRITON_CMAKE}-py3-none-manylinux_2_12_x86_64.manylinux2010_x86_64.whl
		-> ${PN}-cmake-${TRITON_CMAKE}-x86_64.zip
	https://github.com/ROCm/aiter/archive/refs/tags/v${AITER_PV}.tar.gz
		-> aiter-${AITER_PV}.gh.tar.gz
"

LICENSE="Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD MIT UoI-NCSA"
SLOT="0/${PV%b}"
KEYWORDS="-* ~amd64"

IUSE_TARGETS=(
	gfx90a
	gfx942
	gfx950
	gfx1100
	gfx1101
	gfx1102
	gfx1103
	gfx1150
	gfx1151
	gfx1200
	gfx1201
	gfx1250
)
IUSE_TARGETS=( "${IUSE_TARGETS[@]/#/amdgpu_targets_}" )
IUSE="${IUSE_TARGETS[*]/#/+}"

REQUIRED_USE="|| ( ${IUSE_TARGETS[*]} )"

# The integration tests require an AMD GPU.
RESTRICT="test"

# Source builds have no binary shim constraint; upstream only requires HIP.
# Match aotriton-bin's 6.4 floor and next-major cap. verified 2026-08-30
RDEPEND="
	!!sci-libs/aotriton-bin
	sys-libs/glibc
	sys-devel/gcc
	app-arch/xz-utils
	>=dev-util/hip-6.4:=
	<dev-util/hip-11:=
"
DEPEND="${RDEPEND}"
BDEPEND="
	app-arch/unzip
	>=dev-build/cmake-3.26
	>=dev-build/ninja-1.11.1
	dev-cpp/nlohmann_json
	${PYTHON_DEPS}
	virtual/zlib
	virtual/pkgconfig
	$(python_gen_any_dep '
		dev-python/filelock[${PYTHON_USEDEP}]
		dev-python/iniconfig[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/pandas[${PYTHON_USEDEP}]
		dev-python/pip[${PYTHON_USEDEP}]
		dev-python/pluggy[${PYTHON_USEDEP}]
		>=dev-python/pybind11-2.13.1[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		>=dev-python/setuptools-64[${PYTHON_USEDEP}]
		dev-python/wheel[${PYTHON_USEDEP}]
	')
"

PATCHES=(
	"${FILESDIR}/${PN}-0.13b-offline.patch"
	"${FILESDIR}/${P}-include-iostream.patch"
)

python_check_deps() {
	python_has_version "dev-python/filelock[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/iniconfig[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/numpy[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/packaging[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/pandas[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/pip[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/pluggy[${PYTHON_USEDEP}]" &&
		python_has_version ">=dev-python/pybind11-2.13.1[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/pyyaml[${PYTHON_USEDEP}]" &&
		python_has_version ">=dev-python/setuptools-64[${PYTHON_USEDEP}]" &&
		python_has_version "dev-python/wheel[${PYTHON_USEDEP}]"
}

src_unpack() {
	default
	rmdir "${S}/third_party/triton" || die
	mv "triton-${TRITON_COMMIT}" "${S}/third_party/triton" || die
	[[ $(< "${S}/third_party/aiter.txt") == "v${AITER_PV}" ]] || die "AITER tag mismatch"
	mv "aiter-${AITER_PV}" "${S}/third_party/aiter" || die
}

src_prepare() {
	cmake_src_prepare

	# This Triton revision builds NVIDIA's optional GSan runtime with CUDA
	# headers unavailable offline. Only NVIDIA instrumentation loads gsan.ll.
	# Keep both backend plugins for Triton's imports. Verified 2027-01-01.
	local nvidia=third_party/triton/third_party/nvidia/CMakeLists.txt
	grep -qF 'add_custom_target(TritonNVIDIAGSanRuntime ALL' "${nvidia}" &&
		grep -qF 'add_dependencies(TritonNVIDIA TritonNVIDIAGSanRuntime)' "${nvidia}" ||
		die "Triton GSan targets changed"
	sed -i \
		-e 's/add_custom_target(TritonNVIDIAGSanRuntime ALL/add_custom_target(TritonNVIDIAGSanRuntime/' \
		-e '/add_dependencies(TritonNVIDIA TritonNVIDIAGSanRuntime)/d' \
		"${nvidia}" || die
}

src_configure() {
	python_setup
	tc-export CC CXX
	local CMAKE_BUILD_TYPE=Release

	local wheel_dir="${T}/triton-wheel"
	mkdir -p "${wheel_dir}" "${T}/home" || die

	# Cap LLVM/MLIR wheel compilation to avoid exhausting RAM.
	local -x MAX_JOBS=4
	local -x HOME="${T}/home"
	local -x PIP_CACHE_DIR="${T}/pip-cache"
	local -x PIP_NO_INDEX=1
	local -x TRITON_BUILD_PROTON=OFF
	local -x TRITON_OFFLINE_BUILD=1
	local -x LLVM_SYSPATH="${WORKDIR}/${TRITON_LLVM}"
	local -x JSON_SYSPATH="${BROOT}/usr"
	local -x TRITON_WHEEL_VERSION_SUFFIX="+git${TRITON_COMMIT:0:8}"
	local -x TRITON_HOME="${T}/triton-cache"
	[[ -x ${WORKDIR}/cmake/data/bin/cmake ]] || die "Missing private CMake executable"
	PATH="${WORKDIR}/cmake/data/bin:${PATH}" \
		"${EPYTHON}" -m pip wheel --no-build-isolation --no-deps \
		--wheel-dir "${wheel_dir}" "${S}/third_party/triton" ||
		die "failed to build the vendored Triton wheel"

	local triton_wheels=( "${wheel_dir}"/triton-*.whl )
	[[ ${#triton_wheels[@]} -eq 1 && -f ${triton_wheels[0]} ]] ||
		die "expected exactly one Triton wheel"

	local targets=() target
	for target in "${IUSE_TARGETS[@]}"; do
		use "${target}" && targets+=( "${target#amdgpu_targets_}" )
	done
	local target_arch
	printf -v target_arch '%s;' "${targets[@]}"
	target_arch=${target_arch%;}

	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="${BUILD_DIR}/install_dir"
		-DAOTRITON_GPU_BUILD_TIMEOUT=0
		-DAOTRITON_NO_PYTHON=ON
		-DAOTRITON_TARGET_ARCH="${target_arch}"
		-DAOTRITON_USE_LOCAL_TRITON_WHEEL="${triton_wheels[0]}"
		-DAOTRITON_USE_TORCH=OFF
		-DPython3_EXECUTABLE="${PYTHON}"
	)
	cmake_src_configure
}

src_compile() {
	# The install target owns the generated-kernel build graph.
	:
}

src_install() {
	local -x PIP_NO_INDEX=1 PIP_NO_DEPS=1 PIP_FORCE_REINSTALL=1
	cmake_build install

	local install_dir="${BUILD_DIR}/install_dir"
	# Upstream prepends CMAKE_INSTALL_PREFIX to its install destinations, so
	# the exported CMake targets hold absolute paths into the staging tree.
	local libdir="${EPREFIX}/usr/$(get_libdir)"
	local targets="${install_dir}/lib/cmake/aotriton/aotriton-targets"
	sed -i \
		-e "s|${install_dir}/lib/|${libdir}/|g" \
		-e "s|${install_dir}|${EPREFIX}/usr|g" \
		"${targets}.cmake" "${targets}-release.cmake" || die
	grep -qF "\"${libdir}/libaotriton_v2.so" "${targets}-release.cmake" &&
		grep -qF "_IMPORT_PREFIX \"${EPREFIX}/usr\"" "${targets}.cmake" ||
		die "CMake target paths changed"

	doheader -r "${install_dir}"/include/*
	insinto /usr/$(get_libdir)
	doins -r "${install_dir}"/lib/*
}
