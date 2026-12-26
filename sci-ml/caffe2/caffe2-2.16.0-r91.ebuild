# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
# Select ROCm 10 target flags; dependency atoms below constrain the stack.
# verified 2026-08-30
ROCM_VERSION=10.0
# Build as Release so upstream defines NDEBUG. cmake.eclass blanks the
# build type's own flag set, and cmake/Dependencies.cmake strips -DNDEBUG
# from CXXFLAGS unless the type is exactly Release, so a RelWithDebInfo
# build keeps every debug-only assert live: torch then aborts on checks
# upstream compiles out, such as storage().use_count() == 1 in the
# generated autograd code. verified 2026-09-16
CMAKE_BUILD_TYPE=Release
inherit python-single-r1 cmake cuda flag-o-matic prefix rocm toolchain-funcs

MYPN=pytorch
MYP=${MYPN}-${PV}

# Build against upstream's pinned composable-kernel revision.
CK_COMMIT=c57609f165e9cbe2ba25685fbad5a6122c08eb7b
CK_P=composable_kernel-${CK_COMMIT:0:8}

FLASH_PV=2.7.4
FLASH_PN=flash-attention
FLASH_P=${FLASH_PN}-${FLASH_PV}
FLASH_ATT_URI="https://github.com/Dao-AILab/${FLASH_PN}/archive/refs/tags/v${FLASH_PV}.tar.gz -> ${FLASH_P}.gh.tar.gz"

DESCRIPTION="A deep learning framework"
HOMEPAGE="https://pytorch.org/"
SRC_URI="
	https://github.com/pytorch/${MYPN}/archive/refs/tags/v${PV}.tar.gz -> ${MYP}.tar.gz
	rocm? (
		https://github.com/ROCm/composable_kernel/archive/${CK_COMMIT}.tar.gz
		-> ${CK_P}.tar.gz
	)
	cuda? (
		flash? ( ${FLASH_ATT_URI} )
		memefficient? ( ${FLASH_ATT_URI} )
	)
"

S="${WORKDIR}"/${MYP}

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="cuda cusparselt distributed fbgemm flash gloo kineto memefficient
	mimalloc mkl mpi nccl +numpy onednn openblas openmp qnnpack rocm
	xnnpack"
RESTRICT="test"
REQUIRED_USE="
	${PYTHON_REQUIRED_USE}
	mpi? ( distributed )
	gloo? ( distributed )
	?? ( cuda rocm )
	rocm? (
		|| ( ${ROCM_REQUIRED_USE} )
		memefficient? ( flash )
	)
	cusparselt? ( || ( cuda rocm ) )
	flash? ( || ( cuda rocm ) )
	memefficient? ( || ( cuda rocm ) )
	nccl? ( rocm distributed )
"

# The one-argument Quantize API works with FBGEMM 1.4 and 1.7, but 1.7's
# new rounding path is untested; retain the build-verified 1.4 cap.
# verified 2026-09-02
# 2.16 pins aotriton 0.15b and includes it on ROCm for flash as well as
# memefficient. verified 2026-12-18
# LoadHIP requires amd_smi for every ROCm >= 7.14 build since 2.15; it is
# linked only into the distributed build. verified 2026-10-29
# 2.16 moves Kineto into torch/csrc/profiler/kineto and extends its API
# past the archived pytorch/kineto that sci-ml/kineto packages, so the
# in-tree copy is built. Its headers, static library and CMake config
# install to the same paths as sci-ml/kineto's. Its ROCm backend needs
# the unpackaged rocprofiler-sdk, so ROCm builds get CPU-only profiling.
# 2.16 also drops NNPACK, and TCPStore now links libuv. verified 2026-12-18
# torch._C lives here; block older pytorch copies before merge.
RDEPEND="
	${PYTHON_DEPS}
	!!<sci-ml/pytorch-2.13.0
	dev-cpp/abseil-cpp:=
	dev-cpp/gflags:=
	>=dev-cpp/glog-0.5.0:=
	>=dev-libs/cpuinfo-2025.11.14
	dev-libs/libfmt:=
	dev-libs/protobuf:=
	dev-libs/sleef
	sci-ml/onnx
	virtual/lapack
	cuda? (
		dev-libs/cudnn
		>=sci-ml/cudnn-frontend-1.12.0:=
		>=dev-util/nvidia-cuda-toolkit-12.9:=[profiler]
		cusparselt? ( dev-libs/cusparselt )
	)
	fbgemm? ( >=sci-ml/FBGEMM-1.4 <sci-ml/FBGEMM-1.5 )
	gloo? ( >=sci-ml/gloo-2025.06.04[cuda?,rocm?] )
	kineto? ( !sci-ml/kineto )
	mimalloc? ( dev-libs/mimalloc )
	mpi? ( virtual/mpi )
	numpy? ( $(python_gen_cond_dep '
		dev-python/numpy[${PYTHON_USEDEP}]
	') )
	onednn? ( sci-ml/oneDNN )
	qnnpack? (
		sci-ml/gemmlowp
		dev-libs/pthreadpool
	)
	rocm? (
		nccl? ( >=dev-libs/rccl-6.3:= <dev-libs/rccl-11:= )
		>=dev-util/hip-6.3:=       <dev-util/hip-11:=
		>=dev-util/roctracer-6.3:= <dev-util/roctracer-11:=
		>=sci-libs/hipBLAS-6.3:=   <sci-libs/hipBLAS-11:=[rocsolver(+)]
		>=sci-libs/hipBLASLt-6.3:= <sci-libs/hipBLASLt-11:=
		>=sci-libs/hipFFT-6.3:=    <sci-libs/hipFFT-11:=
		>=sci-libs/hipRAND-6.3:=   <sci-libs/hipRAND-11:=
		>=sci-libs/hipSOLVER-6.3:= <sci-libs/hipSOLVER-11:=
		>=sci-libs/hipSPARSE-6.3:= <sci-libs/hipSPARSE-11:=
		>=sci-libs/miopen-6.3:=    <sci-libs/miopen-11:=
		>=sci-libs/rocBLAS-6.3:=   <sci-libs/rocBLAS-11:=
		>=sci-libs/rocRAND-6.3:=   <sci-libs/rocRAND-11:=
		>=sci-libs/rocSOLVER-6.3:= <sci-libs/rocSOLVER-11:=
		flash? ( >=sci-libs/aotriton-bin-0.15b:= <sci-libs/aotriton-bin-0.16:= )
		>=dev-util/amdsmi-6.3:= <dev-util/amdsmi-11:=
		cusparselt? ( >=sci-libs/hipsparselt-6.3:= <sci-libs/hipsparselt-11:= )
	)
	distributed? (
		!rocm? ( sci-ml/tensorpipe[cuda?] )
		dev-cpp/cpp-httplib:=
		dev-libs/libuv:=
	)
	xnnpack? (
		>=sci-ml/XNNPACK-2024.11
		dev-libs/pthreadpool
	)
	mkl? ( sci-libs/mkl )
	openblas? ( sci-libs/openblas )
"

# AsyncMM.cu instantiates a cooperative SM90 GEMM whose tile-scheduler call
# matches cutlass 4.6 and later; 4.4.2 rejects it as too few arguments. 4.6.1
# and 4.7.0 both compile it, so the cap stops at the first untested minor
# release rather than pinning: that call has already changed once across
# cutlass releases. verified 2026-09-16
# 2.15 moves its gitlink to cutlass 4.8.0, which nothing packages yet; the
# CUDA build of 2.15 has not been run against the bounds above.
# verified 2026-10-29
DEPEND="
	${RDEPEND}
	dev-cpp/eigen:3
	dev-cpp/nlohmann_json
	dev-libs/flatbuffers
	dev-libs/FXdiv
	dev-libs/pocketfft
	dev-libs/psimd
	sci-ml/FP16
	$(python_gen_cond_dep '
		dev-python/pybind11[${PYTHON_USEDEP}]
	')
	cuda? ( >=dev-libs/cutlass-4.6.1[tools(+)] <dev-libs/cutlass-4.8[tools(+)] )
	onednn? ( sci-ml/ideep )
	rocm? (
		>=sci-libs/hipCUB-6.3:=    <sci-libs/hipCUB-11:=
		>=sci-libs/rocPRIM-6.3:=   <sci-libs/rocPRIM-11:=
		>=sci-libs/rocThrust-6.3:= <sci-libs/rocThrust-11:=
	)
	qnnpack? ( dev-libs/clog )
"
# torchgen runs at build time and needs typing-extensions 4.15 (pyproject's
# build-system floor); flatc generates the mobile bytecode headers. On
# CUDA, configure generates the CUPTI stub module for torch.profiler._cuspy
# with the clang Python bindings, and skips it with only a warning when
# they are missing. verified 2026-12-18
BDEPEND="
	${PYTHON_DEPS}
	dev-libs/flatbuffers
	virtual/pkgconfig
	$(python_gen_cond_dep '
		>=dev-python/packaging-24.2[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.15.0[${PYTHON_USEDEP}]
	')
	cuda? ( $(python_gen_cond_dep '
		dev-python/clang[${PYTHON_USEDEP}]
	') )
"

# Rebase against the post-sed source tree and keep shared patch names while
# their context remains exact. All patches apply without fuzz. verified 2026-12-18
PATCHES=(
	"${FILESDIR}"/${PN}-2.14.0-unbundle_fmt.patch.xz
	# Rebased for the Torch_SOURCE_DIR rename.
	"${FILESDIR}"/${PN}-2.14.0-unbundle_pocketfft.patch.xz
	"${FILESDIR}"/${PN}-2.5.1-cudnn_include_fix.patch.xz
	"${FILESDIR}"/${PN}-2.14.0-cpp-httplib.patch.xz
	# cpp-httplib 0.56 made Params an insertion-ordered map, which no longer
	# converts to the multimap reference the interface returns.
	# verified 2026-09-16
	"${FILESDIR}"/${PN}-2.15.0-cpp-httplib-params.patch.xz
	"${FILESDIR}"/${PN}-2.5.1-glog-0.6.0.patch.xz
	"${FILESDIR}"/${PN}-2.7.0-glog-0.7.1.patch.xz
	# Use glog's public initialization API; the internal symbol does not link.
	# verified 2026-09-02
	"${FILESDIR}"/${PN}-2.13.0-glog-exception-init.patch.xz
	# Applies after the libaotriton-path rewrite below.
	"${FILESDIR}"/${PN}-2.12.0-aotriton-fixes.patch.xz
	"${FILESDIR}"/${PN}-2.8.0-rocm-minus-flash.patch.xz
	# LoadHIP still requires hipFile although src_configure turns off the
	# only feature that uses it. verified 2026-10-29
	"${FILESDIR}"/${PN}-2.15.0-rocm-hipfile-optional.patch.xz
	"${FILESDIR}"/${PN}-2.16.0-gentoo.patch.xz
	# 2.16 takes TCPStore's libuv from the TensorPipe submodule, which
	# release tarballs and system TensorPipe do not provide.
	# verified 2026-12-18
	"${FILESDIR}"/${PN}-2.16.0-system-libuv.patch.xz
	# Forward the system cpp-httplib target to every library that uses it, so
	# torch_python compiles WorkerServer.hpp with the same CPPHTTPLIB_*
	# definitions as torch_cpu. verified 2026-12-18
	"${FILESDIR}"/${PN}-2.16.0-system-httplib.patch.xz
	"${FILESDIR}"/${PN}-2.15.0-mimalloc.patch.xz
	# Guard Kineto includes and code so USE=-kineto builds and installs
	# headers that compile without Kineto.
	"${FILESDIR}"/${PN}-2.16.0-removekineto-pr178960.patch.xz
	# FlashAttention 2.7.4 stores a typed Philox state, not an opaque buffer.
	"${FILESDIR}"/${PN}-2.14.1-flash-philox-state.patch.xz

	# Skip the submodule check for tarballs with system/prestaged deps.
	# verified 2026-07-18
	"${FILESDIR}"/${PN}-2.13.0-prebuildsteps-tarball-guard.patch.xz

	# Route install-time header wrapping through DESTDIR. verified 2026-07-18
	"${FILESDIR}"/${PN}-2.13.0-wrap-headers-destdir.patch.xz

	# Remove MKL cluster libs from the public link interface and force GNU OpenMP
	# so downstreams need neither Cluster Edition nor libiomp5. verified 2026-05-08
	"${FILESDIR}"/${PN}-2.12.0-mkl-public-scrub.patch.xz

	# 2.15 installs torch._C only for scikit-build-core; give the plain CMake
	# build the 2.14 destination that src_install picks it up from.
	# verified 2026-10-29
	"${FILESDIR}"/${PN}-2.15.0-install-torch-C.patch.xz

	# The in-tree Kineto takes fmt from the empty third_party/fmt submodule,
	# and its ROCm backend needs the unpackaged rocprofiler-sdk.
	# verified 2026-12-18
	"${FILESDIR}"/${PN}-2.16.0-kineto-system-fmt.patch.xz
	"${FILESDIR}"/${PN}-2.16.0-kineto-rocm-cpu.patch.xz
)

src_prepare() {
	# Decompress patches into T because eapply cannot read xz payloads.
	local p b i
	mkdir -p "${T}"/patches || die
	for p in "${FILESDIR}"/*.patch.xz; do
		b=${p##*/}
		xz -dc "${p}" > "${T}/patches/${b%.xz}" || die
	done
	for i in "${!PATCHES[@]}"; do
		b=${PATCHES[i]##*/}
		PATCHES[i]="${T}/patches/${b%.xz}"
	done

	if use cuda && ( use flash || use memefficient ); then
		mv "${WORKDIR}"/${FLASH_P}/* third_party/${FLASH_PN}/ || die
	fi
	filter-lto #bug 862672

	sed -i \
		-e 's|::fmt-header-only||' \
		c10/CMakeLists.txt \
		cmake/Dependencies.cmake \
		torch/CMakeLists.txt \
		|| die

	# tensorpipe is in system, not a build target of caffe2
	sed -e '/target_compile_options_if_supported(tensorpipe/d' -i cmake/Dependencies.cmake || die

	sed -i \
		-e '/add_subdirectory.*third_party/d' \
		CMakeLists.txt \
		cmake/Dependencies.cmake \
		cmake/ProtoBuf.cmake \
		aten/src/ATen/CMakeLists.txt \
		|| die

	# The bundled fmt targets do not exist with system libfmt.
	# verified 2026-07-18
	sed -i \
		-e '/target_compile_definitions(fmt.*FMT_NO_UNIQUE_ADDRESS/d' \
		cmake/Dependencies.cmake \
		|| die
	sed -i \
		-e "/EXPORT/s|DESTINATION lib)|DESTINATION $(get_libdir))|" \
		c10/cuda/CMakeLists.txt \
		c10/CMakeLists.txt \
		c10/hip/CMakeLists.txt \
		|| die

	sed -i \
		-e "s|}/lib|}/\${CMAKE_INSTALL_LIBDIR}|g" \
		-e "/set(__AOTRITON_LIB/s|lib/|\${CMAKE_INSTALL_LIBDIR}/|g" \
		cmake/External/aotriton.cmake \
		|| die

	# Logging.h is incompatible with -Wextra-semi.
	sed -i 's/-Wextra-semi//' cmake/public/utils.cmake || die

	cmake_src_prepare
	# In-tree Kineto adds -Werror to its own flags. verified 2026-12-18
	sed -i 's/ -Werror")/")/' \
		torch/csrc/profiler/kineto/libkineto/CMakeLists.txt || die
	pushd torch/csrc/jit/serialization > /dev/null || die
	flatc --cpp --gen-mutable --scoped-enums mobile_bytecode.fbs || die
	popd > /dev/null || die

	# Prefix hardcoded paths after applying patches.
	hprefixify \
		aten/CMakeLists.txt \
		caffe2/CMakeLists.txt \
		cmake/Metal.cmake \
		cmake/Modules/*.cmake \
		cmake/Modules_CUDA_fix/FindCUDNN.cmake \
		cmake/Modules_CUDA_fix/upstream/FindCUDA/make2cmake.cmake \
		cmake/public/LoadHIP.cmake \
		cmake/public/cuda.cmake \
		cmake/Dependencies.cmake \
		torch/CMakeLists.txt \
		CMakeLists.txt

	if use rocm; then
		sed -e "s:/opt/rocm:/usr:" \
			-e "s:lib/cmake:$(get_libdir)/cmake:g" \
			-i cmake/public/LoadHIP.cmake || die

		# Every find_package(Torch) consumer reads the installed LoadHIP,
		# which otherwise falls back to an unslotted LLVM path when the
		# consumer has no HIP_CLANG_PATH; default it to HIP's clang.
		# verified 2026-10-01
		sed -e "s:\${ROCM_PATH}/lib/llvm/bin:$(hipconfig -l):" \
			-i cmake/public/LoadHIP.cmake || die
		grep -qF "set(_hip_clang_dir \"$(hipconfig -l)\")" \
			cmake/public/LoadHIP.cmake || die "LoadHIP clang default not rewritten"

		# Drop when composable-kernel becomes a system dependency.
		sed -e "s:third_party/composable_kernel:../composable_kernel-${CK_COMMIT}:g" \
			-i aten/src/ATen/CMakeLists.txt || die

		# Keep the remaining gfx101x ISA guard missing upstream. bug #959808;
		# verified 2026-09-02
		# 2.16 builds CK GEMM only for TORCH_CK_GEMM_ARCH_LIST (gfx90a, gfx942,
		# gfx950), so the guard matters only if a user extends that list.
		# verified 2026-12-18
		pushd "${WORKDIR}/composable_kernel-${CK_COMMIT}" > /dev/null || die
		# c57609f1 already carries the ROCm 10.1 ext_vector adaptation.
		# verified 2026-12-18
		eapply "${T}"/patches/composable-kernel-5a74dec0-expand-isa.patch
		popd > /dev/null || die

		# Work around LLVM issue https://github.com/llvm/llvm-project/issues/100802.
		sed -e 's/std::memcpy/memcpy/g' -i torch/headeronly/util/Half.h || die

		ebegin "HIPifying cuda sources"
		FBCODE_BUILD_TOOL="buck" ${EPYTHON} tools/amd_build/build_amd.py || die
		eend $?
	fi
}

src_configure() {
	if use cuda && [[ -z ${TORCH_CUDA_ARCH_LIST} ]]; then
		ewarn "WARNING: caffe2 is being built for CUDA compute capability 7.5."
		ewarn "This default may not be optimal for your GPU."
		ewarn ""
		ewarn "To target your GPU, set TORCH_CUDA_ARCH_LIST through Portage's package.env"
		ewarn "mechanism and re-emerge caffe2."
		ewarn ""
		ewarn "You can look up your GPU's CUDA compute capability at https://developer.nvidia.com/cuda-gpus"
		ewarn "or by running /opt/cuda/extras/demo_suite/deviceQuery | grep 'CUDA Capability'"
	fi

	local mycmakeargs=(
		-DBUILD_CUSTOM_PROTOBUF=OFF
		-DBUILD_TEST=OFF
		-DLIBSHM_INSTALL_LIB_SUBDIR="${EPREFIX}"/usr/$(get_libdir)
		-DPython_EXECUTABLE="${PYTHON}"
		-DTORCH_INSTALL_LIB_DIR="${EPREFIX}"/usr/$(get_libdir)
		-DUSE_CCACHE=OFF
		-DUSE_CUDA=$(usex cuda)
		# cuDSS and MSLK are not packaged, and sys-cluster/rocSHMEM is not a
		# declared dependency; each defaults on for some GPU builds.
		# verified 2026-10-30
		-DUSE_CUDSS=OFF
		-DUSE_MSLK=OFF
		-DUSE_NVSHMEM=OFF
		-DUSE_DISTRIBUTED=$(usex distributed)
		-DUSE_FBGEMM=$(usex fbgemm)
		-DUSE_FLASH_ATTENTION=$(usex flash)
		-DUSE_GFLAGS=ON
		-DUSE_GLOG=ON
		-DUSE_GLOO=$(usex gloo)
		-DUSE_ITT=OFF
		-DUSE_KINETO=$(usex kineto)
		# KleidiAI and MAGMA are not packaged.
		-DUSE_KLEIDIAI=OFF
		-DUSE_MAGMA=OFF
		-DUSE_MEM_EFF_ATTENTION=$(usex memefficient)
		-DUSE_MIMALLOC=$(usex mimalloc)
		-DUSE_MKLDNN=$(usex onednn)
		-DUSE_MPI=$(usex mpi)
		-DUSE_NCCL=OFF
		-DUSE_NUMA=OFF
		-DUSE_NUMPY=$(usex numpy)
		-DUSE_OPENMP=$(usex openmp)
		-DUSE_PYTORCH_QNNPACK=$(usex qnnpack)
		-DUSE_ROCM=$(usex rocm)
		-DUSE_SYSTEM_CPUINFO=ON
		-DUSE_SYSTEM_EIGEN_INSTALL=ON
		-DUSE_SYSTEM_FP16=ON
		-DUSE_SYSTEM_FXDIV=ON
		-DUSE_SYSTEM_GLOO=ON
		-DUSE_SYSTEM_NVTX=ON
		-DUSE_SYSTEM_ONNX=ON
		-DUSE_SYSTEM_PSIMD=ON
		-DUSE_SYSTEM_PTHREADPOOL=ON
		-DUSE_SYSTEM_PYBIND11=ON
		-DUSE_SYSTEM_SLEEF=ON
		-DUSE_SYSTEM_XNNPACK=$(usex xnnpack)
		-DUSE_TENSORPIPE=$(usex distributed $(usex !rocm))
		-DUSE_UCC=OFF
		-DUSE_VALGRIND=OFF
		-DUSE_XNNPACK=$(usex xnnpack)
		-DUSE_XPU=OFF
		-Wno-dev
	)

	# FindOpenMP searches omp before gomp, so GCC builds linked LLVM libomp
	# next to libgomp and GNU-threaded MKL. verified 2026-12-18
	if use openmp && tc-is-gcc; then
		mycmakeargs+=(
			-DOpenMP_libomp_LIBRARY="$($(tc-getCC) -print-file-name=libgomp.so)"
		)
	fi

	if use mkl; then
		mycmakeargs+=(-DBLAS=MKL)
	elif use openblas; then
		mycmakeargs+=(-DBLAS=OpenBLAS)
	else
		mycmakeargs+=(-DBLAS=Generic -DBLAS_LIBRARIES=)
	fi

	if use cuda; then
		# Permit CUDA device probing in the sandbox (bugs #867706, #926116).
		cuda_add_sandbox
		addpredict "/dev/char/"

		mycmakeargs+=(
			-DUSE_CUDNN=ON
			-DTORCH_CUDA_ARCH_LIST="${TORCH_CUDA_ARCH_LIST:-7.5}"
			-DUSE_NCCL=OFF # CUDA NCCL is not packaged; nccl controls RCCL.
			-DCMAKE_CUDA_FLAGS="$(cuda_gccdir -f | tr -d \")"
			-DUSE_CUSPARSELT=$(usex cusparselt)
		)

		[[ -v CUDACXX ]] && export PYTORCH_NVCC="${CUDACXX}"

		# The CUPTI stub codegen searches CUDA_HOME or /usr/local/cuda only.
		# verified 2026-12-18
		export CUPTI_INCLUDE_DIR="${ESYSROOT}"/opt/cuda/extras/CUPTI/include

		if use flash; then
			export FLASH_ATTENTION_FORCE_BUILD="TRUE"
			export FLASH_ATTN_CUDA_ARCHS="${CUDAARCHS:-${TORCH_CUDA_ARCH_LIST:-7.5}}"
		fi

	elif use rocm; then
		export PYTORCH_ROCM_ARCH="$(get_amdgpu_flags)"

		# LoadHIP assumes an unslotted LLVM path; use Gentoo's HIP clang.
		# verified 2026-07-18
		export HIP_CLANG_PATH="$(hipconfig -l)"

		if use flash; then
			export AOTRITON_INSTALLED_PREFIX="${ESYSROOT}/usr"
		fi

		mycmakeargs+=(
			# 2.15 enables cuFile on ROCm through hipFile, which would be
			# linked automagically when sys-libs/hipFile is installed.
			# verified 2026-10-29
			-DUSE_CUFILE=OFF
			-DUSE_NCCL=$(usex nccl)
			-DUSE_SYSTEM_NCCL=ON
			-DCMAKE_DISABLE_FIND_PACKAGE_hipsparselt=$(usex !cusparselt) # disable automagic
			# CK SDPA needs flash + aiter and targets gfx942/gfx950, optionally
			# gfx1200/gfx1201 and, since 2.16, gfx11. verified 2026-12-18
			-DUSE_ROCM_CK_SDPA=OFF
		)

		append-cxxflags -Wno-deprecated-declarations -Wno-unused-result -Wno-unused-value
	fi

	if use onednn; then
		mycmakeargs+=(
			-DMKLDNN_FOUND=ON
			-DMKLDNN_LIBRARIES=dnnl
			-DMKLDNN_INCLUDE_DIR="${ESYSROOT}/usr/include/oneapi/dnnl"
		)
	fi

	PYTORCH_BUILD_VERSION=${PV} \
	PYTORCH_BUILD_NUMBER=0 \
	cmake_src_configure
}

src_compile() {
	PYTORCH_BUILD_VERSION=${PV} \
	PYTORCH_BUILD_NUMBER=0 \
	cmake_src_compile
}

python_install() {
	python_domodule python/torch
	mkdir "${D}"$(python_get_sitedir)/torch/bin || die
	mkdir "${D}"$(python_get_sitedir)/torch/lib || die
	mkdir "${D}"$(python_get_sitedir)/torch/include || die
	ln -s ../../../../../include/torch \
		"${D}$(python_get_sitedir)"/torch/include/torch || die # bug 923269
	ln -s ../../../../../bin/torch_shm_manager \
		"${D}"/$(python_get_sitedir)/torch/bin/torch_shm_manager || die
	ln -s ../../../../../$(get_libdir)/libtorch_global_deps.so \
		"${D}"/$(python_get_sitedir)/torch/lib/libtorch_global_deps.so || die
	# No torch/share/cmake link to /usr/share/cmake: Caffe2Targets.cmake
	# derives its prefix from the path it was loaded through, so through
	# the link it looks for libraries in torch/lib64. Without it,
	# find_package(Torch) falls back to /usr/share/cmake. verified 2026-12-26
}

src_install() {
	PYTORCH_BUILD_VERSION=${PV} \
	PYTORCH_BUILD_NUMBER=0 \
	cmake_src_install

	# Drop the bundled /usr/lib aotriton copy; use the system libdir copy.
	# verified 2026-07-18
	if use rocm && use flash; then
		rm -rf "${ED}"/usr/lib/libaotriton_v2* "${ED}"/usr/lib/aotriton.images || die
	fi

	# CMake leaks wheel-layout files into /usr; move the generated pieces
	# (torch._C, CUPTI stubs) to site-packages and drop the rest, because
	# pytorch supplies the pure-Python package.
	# verified 2026-12-18
	# Require the extension glob to match: silently deleting torch._C would pass
	# install yet break imports. Its destination has changed across releases.
	local _c_ext=( "${ED}"/usr/_C.cpython-*.so )
	[[ -f ${_c_ext[0]} ]] || die "torch._C not found at ${ED}/usr/ -- upstream moved its install destination"
	local _torchdir="${D}$(python_get_sitedir)/torch"
	mkdir -p "${_torchdir}" || die
	cp -p "${_c_ext[0]}" "${_torchdir}/" || die
	# The generated CUPTI stub module lands in /usr/profiler/_cuspy too;
	# pytorch's sources lack it because it is generated. The codegen needs
	# CUPTI 13.5 and skips itself on older toolkits. verified 2026-12-18
	local _stubs="${ED}"/usr/profiler/_cuspy/_cupti_stubs.py
	if use cuda && has_version -d ">=dev-util/nvidia-cuda-toolkit-13.5"; then
		[[ -f ${_stubs} ]] || die "CUPTI stub codegen did not run; see the configure log"
	fi
	if [[ -f ${_stubs} ]]; then
		mkdir -p "${_torchdir}"/profiler/_cuspy || die
		cp -p "${_stubs}" "${_torchdir}"/profiler/_cuspy/ || die
	fi
	local d
	for d in "${ED}"/usr/*; do
		case ${d##*/} in
			bin|include|lib|lib64|share) ;;
			*) rm -rf "${d}" || die ;;
		esac
	done
	# On lib64 profiles remove leaked /usr/lib symlinks; never do this when
	# lib is the real payload directory.
	if [[ $(get_libdir) != lib && -d ${ED}/usr/lib ]]; then
		find "${ED}"/usr/lib -mindepth 1 -maxdepth 1 ! -name 'python*' \
			-exec rm -rf {} + || die
	fi

	# Kept for inspection; pytorch stopped reading it in 2.14.
	insinto "/var/lib/${PN}"
	doins "${BUILD_DIR}"/CMakeCache.txt

	rm -rf python || die
	mkdir -p python/torch || die
	cp torch/version.py python/torch/ || die
	# The build generates these type stubs into the source tree; pytorch's
	# sources lack them. verified 2026-12-18
	local f
	for f in _C/__init__.pyi _C/_VariableFunctions.pyi nn/functional.pyi \
		utils/data/datapipes/datapipe.pyi; do
		mkdir -p python/torch/${f%/*} || die
		cp torch/${f} python/torch/${f} || die
	done
	python_install
}
