# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# einspect e6080a5 requires Python <3.15. verified 2026-12-22 on CPython 3.14.11
PYTHON_COMPAT=( python3_14 )
# Only unused example, FAL and module test projects ask for CMake <3.5.
# The built projects configure on CMake 4.5.2. verified 2026-12-22
CMAKE_QA_COMPAT_SKIP=1
inherit cmake pypi python-single-r1

# FastFlowLM 1.0.18's flm-dev-kit/FLM_Xclbin/README.md pins the fork commit
# and the Peano wheel; the MLIR wheel is the one the fork's clone-llvm.sh
# names. Upstream warns that other versions can build wrong kernels. After
# a change, rebuild FLM_Xclbin/Dequant_Q4_0_w128x512 and compare it with the
# shipped dequant.xclbin: only the UUID and build stamps may differ.
# verified 2026-12-22
# The README and its pins are unchanged from 1.0.17. verified 2026-12-30
AIE_REV=4143812c93bf205250a9b762fb09147410e87558
MODULES_REV=faf9872aa93a7540becf788d1c06c9aa67972d3c
RT_REV=cc68248ae69087ed032b204fc192df64e371c902
API_REV=2a4080598ff02a374b797bc04c3c9f44c95a2b3e
BOOTGEN_REV=17caad52af4fb191312cbcda51b14e14aede6822
EXTRAS_REV=ba2e6fe4d353e08aa658e52a2594fa2c3aae4b6f
EINSPECT_REV=e6080a566131d5089917e72f3f627c2acc4b794e
WHEEL_SUFFIX=py3-none-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl
MLIR_WHEEL=mlir-22.0.0.2025090500+064f02da-${WHEEL_SUFFIX}
PEANO_WHEEL=llvm_aie-22.0.0.2026090201+a36c62b9-${WHEEL_SUFFIX}

DESCRIPTION="MLIR-AIE and Peano tools for building FastFlowLM XDNA 2 kernels"
HOMEPAGE="
	https://github.com/ROCm/FastFlowLM
	https://github.com/ngdxzy/mlir-aie
	https://github.com/Xilinx/llvm-aie
"
SRC_URI="
	https://github.com/ngdxzy/mlir-aie/archive/${AIE_REV}.tar.gz -> mlir-aie-${AIE_REV}.tar.gz
	https://github.com/Xilinx/cmakeModules/archive/${MODULES_REV}.tar.gz -> cmakeModules-${MODULES_REV}.tar.gz
	https://github.com/stephenneuendorffer/aie-rt/archive/${RT_REV}.tar.gz -> aie-rt-${RT_REV}.tar.gz
	https://github.com/jgmelber/aie_api/archive/${API_REV}.tar.gz -> aie_api-${API_REV}.tar.gz
	https://github.com/Xilinx/bootgen/archive/${BOOTGEN_REV}.tar.gz -> bootgen-${BOOTGEN_REV}.tar.gz
	https://github.com/makslevental/mlir-python-extras/archive/${EXTRAS_REV}.tar.gz
		-> mlir-python-extras-${EXTRAS_REV}.tar.gz
	https://github.com/makslevental/einspect/archive/${EINSPECT_REV}.tar.gz -> einspect-${EINSPECT_REV}.tar.gz
	$(pypi_sdist_url bytecode 0.18.1)
	$(pypi_sdist_url nanobind 2.12.0)
	https://github.com/Xilinx/mlir-aie/releases/download/mlir-distro/${MLIR_WHEEL}
	https://github.com/Xilinx/llvm-aie/releases/download/nightly/${PEANO_WHEEL}
"
S="${WORKDIR}/mlir-aie-${AIE_REV}"

LICENSE="Apache-2.0-with-LLVM-exceptions Apache-2.0 BSD MIT"
SLOT="0"
KEYWORDS="~amd64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
QA_PREBUILT="opt/${PN}/llvm-aie/*"

RDEPEND="
	${PYTHON_DEPS}
	>=dev-util/xrt-2.21.75-r2
	dev-libs/openssl:=
	sys-apps/util-linux
	virtual/zlib
	$(python_gen_cond_dep '
		dev-python/aiofiles[${PYTHON_USEDEP}]
		dev-python/cloudpickle[${PYTHON_USEDEP}]
		dev-python/ml-dtypes[${PYTHON_USEDEP}]
		>=dev-python/numpy-2.3.3[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		dev-python/rich[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
	')
"
DEPEND="${RDEPEND}"
BDEPEND="
	app-arch/unzip
	llvm-core/clang:22
	llvm-core/lld
	dev-python/lit
	$(python_gen_cond_dep 'dev-python/pybind11[${PYTHON_USEDEP}]')
"

src_unpack() {
	local file
	for file in ${A}; do
		case ${file} in
			*.whl) unzip -q "${DISTDIR}/${file}" || die ;;
			*) unpack "${file}" ;;
		esac
	done
}

src_prepare() {
	cd "${WORKDIR}" || die
	mv cmakeModules-${MODULES_REV}/* "${S}/cmake/modulesXilinx/" || die
	mv aie-rt-${RT_REV}/* "${S}/third_party/aie-rt/" || die
	mv aie_api-${API_REV}/* "${S}/third_party/aie_api/" || die
	mv bootgen-${BOOTGEN_REV}/* "${S}/third_party/bootgen/" || die
	cd "${S}" || die
	sed -i -e "/^execute_process(COMMAND git rev-parse HEAD/cset(AIE_GIT_COMMIT \"${AIE_REV}\")" CMakeLists.txt || die
	# Upstream also installs a second copy of the headers under DESTDIR + BUILD_DIR.
	sed -i '/^  install(.*DESTINATION ${BUILDPATH}/d' runtime_lib/aie_api/aieapi.cmake || die
	eapply "${FILESDIR}/${PN}-1.0.17-python314.patch"
	eapply "${FILESDIR}/${PN}-1.0.17-aie-rt-unused-result.patch"
	# Apply the equivalent change to the standalone extras tree.
	( cd "${WORKDIR}/mlir-python-extras-${EXTRAS_REV}" &&
		eapply "${FILESDIR}/${PN}-1.0.17-extras-python314.patch" ) || die
	cmake_src_prepare
}

src_configure() {
	local -x CC="${ESYSROOT}/usr/lib/llvm/22/bin/clang"
	local -x CXX="${CC}++"
	# Generate nanobind's version file with its own CMake project. This
	# revision uses nanobind 2, while Gentoo ships 3. verified 2026-12-22
	cmake -S "${WORKDIR}/nanobind-2.12.0" -B "${T}/nanobind" \
		-DNB_TEST=OFF -DCMAKE_INSTALL_PREFIX="${T}/nb" || die
	cmake --install "${T}/nanobind" || die

	local mycmakeargs=(
		# The internal AIERT target needs the upstream static linkage.
		-DBUILD_SHARED_LIBS=OFF
		-DCMAKE_PREFIX_PATH="${WORKDIR}/mlir"
		-DCMAKE_MODULE_PATH="${S}/cmake/modulesXilinx"
		-DCMAKE_INSTALL_PREFIX="${EPREFIX}/opt/${PN}/install"
		-DLLVM_EXTERNAL_LIT="${ESYSROOT}/usr/bin/lit"
		-DLLVM_ENABLE_ASSERTIONS=ON
		-DLLVM_ENABLE_RTTI=OFF
		-DLLVM_USE_LINKER=lld
		-DAIE_ENABLE_BINDINGS_PYTHON=ON
		"-DAIE_VITIS_COMPONENTS=AIE2;AIE2P"
		-DAIE_RUNTIME_TARGETS=x86_64
		-DAIE_RUNTIME_TEST_TARGET=x86_64
		-DXRT_INCLUDE_DIR="${ESYSROOT}/usr/include"
		-DXRT_LIB_DIR="${ESYSROOT}/usr/$(get_libdir)"
		-DPEANO_INSTALL_DIR="${WORKDIR}/llvm-aie"
		-DPython3_EXECUTABLE="${PYTHON}"
		-DPython_EXECUTABLE="${PYTHON}"
		-Dnanobind_DIR="${T}/nb/nanobind/cmake"
	)
	cmake_src_configure
}

src_install() {
	cmake_src_install
	local dest="/opt/${PN}" python_dir="/opt/${PN}/install/python"
	# Only the kernel compiler is in scope. Use the system XRT shared library.
	rm -r "${ED}${dest}/install/"{src,lib} || die
	if [[ -d ${ED}${dest}/install/lib64 ]]; then
		rm -r "${ED}${dest}/install/lib64" || die
	fi
	rm "${ED}${dest}/install/bin/"{aie-lsp-server,aie-reset,aie-visualize,xchesscc_wrapper} || die
	rm "${ED}${python_dir}/aie/_mlir_libs/libxrt_coreutil.so.2" || die
	sed -i -e "s|${WORKDIR}/llvm-aie|${EPREFIX}${dest}/llvm-aie|g" \
		"${ED}${python_dir}/aie/compiler/aiecc/configure.py" || die
	cp -R "${WORKDIR}/llvm-aie" "${ED}${dest}/" || die
	# Host strip rewrites Peano's target archives even when it rejects their
	# object format. Preserve the AIE runtimes verbatim. verified 2026-12-22
	dostrip -x "${dest}/llvm-aie/lib/"{,clang/22/lib/}{aie2,aie2p,aie2ps}-none-unknown-elf
	cp -R "${WORKDIR}/mlir-python-extras-${EXTRAS_REV}/mlir/extras" "${ED}${python_dir}/aie/" || die
	cp -R "${WORKDIR}/einspect-${EINSPECT_REV}/src/einspect" "${ED}${python_dir}/" || die
	cp -R "${WORKDIR}/bytecode-0.18.1/src/bytecode" "${ED}${python_dir}/" || die
	python_optimize "${ED}${python_dir}"
	dosym -r "/usr/bin/${EPYTHON}" "${dest}/install/bin/python3"
	python_fix_shebang "${ED}${dest}/install/bin/"{aiecc,txn2mlir}.py
	newbin "${FILESDIR}/flm-aie" flm-aie
}
