# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
inherit shell-completion cmake python-any-r1

DESCRIPTION="Runtime for AIE and FPGA based platforms"
HOMEPAGE="https://github.com/Xilinx/XRT"

# Date-prefixed tags come from the 2026.2 release branch; plain point tags
# are a separate NPU-aligned stream.
MY_TAG="202620.${PV}"

if [[ ${PV} == 999999 ]] ; then
	EGIT_REPO_URI="https://github.com/Xilinx/XRT.git"
	EGIT_SUBMODULES=(
		src/runtime_src/core/common/aiebu
		src/runtime_src/core/common/elf
		src/runtime_src/xdp
		src/runtime_src/core/common/aiebu/src/cpp/ELFIO
		src/runtime_src/core/common/aiebu/src/cpp/zstd
	)
	inherit git-r3
else
	declare -Ag submodules
	submodules["src/runtime_src/core/common/aiebu"]=https://github.com/Xilinx/aiebu.git@520b4bd9fc4ee1944981cd79d8560aea0f4c278b
	submodules["src/runtime_src/core/common/elf"]=https://github.com/serge1/ELFIO.git@f849001fc229c2598f8557e0df22866af194ef98
	# aiebu globs its bundled zstd sources into libaiebu.a, which keeps the
	# archive fastflowlm links free of a zstd dependency. verified 2026-12-13
	submodules["src/runtime_src/core/common/aiebu/src/cpp/zstd"]=https://github.com/facebook/zstd.git@f8745da6ff1ad1e7bab384bd1f9d742439278e99

	MGS_HASH=554d75e924ed621f23d077b0495c247c329bc770
	MGS=markdown_graphviz_svg
	MGS_PY=${MGS}-${MGS_HASH:0:8}.py

	SRC_URI="
		https://github.com/Xilinx/XRT/archive/refs/tags/${MY_TAG}.tar.gz -> ${P}.tar.gz
		https://raw.githubusercontent.com/Tanami/markdown-graphviz-svg/${MGS_HASH}/src/${MGS}/${MGS}.py -> ${MGS_PY}
	"
	for k in "${!submodules[@]}"; do
		git_url="${submodules[$k]%@*}"
		commit_hash="${submodules[$k]#*@}"
		url_prefix="${git_url%.git}"
		SRC_URI+=" ${url_prefix}/archive/${commit_hash}.tar.gz -> ${url_prefix##*/}-${commit_hash:0:8}.tar.gz";
	done

	KEYWORDS="~amd64"
	S="${WORKDIR}/XRT-${MY_TAG}"
fi

LICENSE="Apache-2.0"
SLOT="0"

IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="
	dev-debug/systemtap
	dev-libs/boost:=
	dev-libs/openssl:=
	sys-apps/util-linux
	dev-cpp/abseil-cpp:=
	dev-libs/protobuf:=
"

DEPEND="
	${RDEPEND}
	dev-libs/cxxopts
	dev-libs/opencl-icd-loader
	dev-libs/rapidjson
	dev-util/opencl-headers
	x11-libs/libdrm
	dev-cpp/ms-gsl
"

BDEPEND="
	${PYTHON_DEPS}
	virtual/pkgconfig
	$(python_gen_any_dep "
		dev-python/jinja2[\${PYTHON_USEDEP}]
		dev-python/markdown[\${PYTHON_USEDEP}]
		dev-python/pybind11[\${PYTHON_USEDEP}]
		dev-python/pyyaml[\${PYTHON_USEDEP}]
	")
"

python_check_deps() {
	python_has_version -b "dev-python/jinja2[${PYTHON_USEDEP}]" && \
	python_has_version -b "dev-python/markdown[${PYTHON_USEDEP}]" && \
	python_has_version -b "dev-python/pybind11[${PYTHON_USEDEP}]" && \
	python_has_version -b "dev-python/pyyaml[${PYTHON_USEDEP}]"
}

src_prepare() {
	if [[ ${PV} != 999999 ]] ; then
		for k in $(printf '%s\n' "${!submodules[@]}" | sort); do
			git_url="${submodules[$k]%@*}"
			commit_hash="${submodules[$k]#*@}"
			url_prefix="${git_url%.git}"
			rm -r "${k}" || die
			ln -s "${WORKDIR}/${url_prefix##*/}-${commit_hash}" "${k}" || die
		done
	fi

	pushd "src/runtime_src/core/common/aiebu" || die
	eapply "${FILESDIR}"/aiebu-no-downloads.patch
	popd || die

	sed -e 's/-Werror//' -i src/runtime_src/core/common/aiebu/cmake/linux.cmake || die

	# Use the system OpenCL ICD header.
	sed -e "/OPENCL_ICD_LOADER/c #if 1" \
		-i src/runtime_src/xocl/api/icd/ocl_icd_bindings.h \
		-i src/runtime_src/xocl/api/icd/ocl_icd_bindings.cpp || die

	# Keep the shipped isa.h; its Git template is damaged (aiebu issue 144).
	sed -e '/BYPRODUCTS .*isa\.h/d' \
		-i src/runtime_src/core/common/aiebu/specification/aie2ps/CMakeLists.txt || die

	sed -e "s/set (XRT_UPSTREAM 0)/set (XRT_UPSTREAM 1)/" \
		-i src/CMake/settings.cmake || die

	sed -e "s|\${XRT_INSTALL_DIR}/share/doc|\${CMAKE_INSTALL_DOCDIR}|" \
		-i src/CMake/changelog.cmake || die

	sed -e "s/CONFIGURATIONS Debug Release/CONFIGURATIONS Debug Release RelWithDebInfo/" \
		-i src/runtime_src/core/common/aiebu/src/cpp/utils/asm/CMakeLists.txt || die

	# XRT ties aiebu's install to XRT_INSTALL_STATIC_LIBRARY, but fastflowlm
	# links libaiebu.a and includes aiebu.h, and there is no shared aiebu.
	sed -e 's/set(AIEBU_INSTALL_STATIC_LIBRARY ${XRT_INSTALL_STATIC_LIBRARY})/set(AIEBU_INSTALL_STATIC_LIBRARY ON)/' \
		-i src/runtime_src/core/common/CMakeLists.txt || die
	grep -q 'set(AIEBU_INSTALL_STATIC_LIBRARY ON)' src/runtime_src/core/common/CMakeLists.txt ||
		die "aiebu install switch moved; recheck"

	cmake_src_prepare
}

src_configure() {
	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="${EPREFIX}"/usr
		-DPython3_EXECUTABLE="${PYTHON}"
		-DSPEC_TOOL_DEPS_DOWNLOADED=ON
		-DXRT_ENABLE_WERROR=OFF
		-DXRT_NPU=ON
		# Exclude unvendored XDP through XRT's subset-build mechanism.
		# verified 2026-06-21
		-DXRT_EXCLUDE_SUB_DIRECTORY=src/runtime_src/xdp
		# Upstream 811d73a: keep the static twins of the shared libraries out
		# of the install and the xrt-targets export. verified 2026-10-05
		-DXRT_INSTALL_STATIC_LIBRARY=OFF
		-Wno-dev
	)
	[[ ${PV} != 999999 ]] && mycmakeargs+=( -DCMAKE_DISABLE_FIND_PACKAGE_Git=ON )

	cmake_src_configure

	ln -s "${DISTDIR}/${MGS_PY}" \
		"${BUILD_DIR}/src/runtime_src/core/common/aiebu/specification/${MGS}.py" || die
}

src_test() {
	DESTDIR=. cmake_build install
	# The xrt-smi test runs the build-tree binary, which dlopens the shim as
	# ${XILINX_XRT:-/usr}/lib64/libxrt_core.so.2; point both that and the linked
	# libraries at the temporary install, or it loads the host's XRT and fails
	# on any other installed version. verified 2026-11-29
	local -x XILINX_XRT="${BUILD_DIR}${EPREFIX}/usr"
	LD_LIBRARY_PATH="${BUILD_DIR}${EPREFIX}/usr/$(get_libdir)${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}" cmake_src_test
}

src_install() {
	cmake_src_install

	rm -r "${ED}"/usr/{license,version.json} || die
	rm -r "${ED}"/usr/share/completions || die

	newbashcomp "${S}/src/runtime_src/core/tools/xbutil2/xbutil-bash-completion" xrt-smi
}
