# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )

inherit cuda cmake edo flag-o-matic multiprocessing python-r1

ORT_COMMIT="fab30a46491a40f5e4c968b80e8a59acbbb91b53"
EIGEN_VERSION="5.0.1"
CUTLASS_VERSION="4.7.0"
CUDNN_FRONTEND_VERSION="1.27.0"
DEEP_GEMM_COMMIT="559d79fb6994a58b8a15b4b93bf13ccc16edf247"
GTEST_VERSION="1.17.0"

DESCRIPTION="Cross-platform, high performance ML inferencing and training accelerator"
HOMEPAGE="
	https://onnxruntime.ai
	https://github.com/microsoft/onnxruntime
"
SRC_URI="
	https://codeload.github.com/ROCm/onnxruntime/tar.gz/${ORT_COMMIT} -> ${P}-${ORT_COMMIT}.tar.gz
	https://gitlab.com/libeigen/eigen/-/archive/${EIGEN_VERSION}/eigen-${EIGEN_VERSION}.tar.bz2
	cuda? (
		https://github.com/NVIDIA/cutlass/archive/refs/tags/v${CUTLASS_VERSION}.tar.gz ->
			cutlass-${CUTLASS_VERSION}.tar.gz
		https://github.com/NVIDIA/cudnn-frontend/archive/refs/tags/v${CUDNN_FRONTEND_VERSION}.tar.gz ->
			cudnn-frontend-${CUDNN_FRONTEND_VERSION}.tar.gz
		https://github.com/deepseek-ai/DeepGEMM/archive/${DEEP_GEMM_COMMIT}.tar.gz ->
			DeepGEMM-${DEEP_GEMM_COMMIT}.tar.gz
	)
	test? (
		https://github.com/google/googletest/archive/refs/tags/v${GTEST_VERSION}.tar.gz ->
			googletest-${GTEST_VERSION}.tar.gz
	)
"
S="${WORKDIR}/${PN}-${ORT_COMMIT}"

LICENSE="Apache-2.0 BSD MIT"
# tools/ci_build/gen_def.py exports every symbol under a single
# VERS_${PV} node and keeps no older ones, so even a patch release breaks
# binaries linked against the previous one; the SONAME stays .so.1.
# verified 2026-10-28
SLOT="0/${PV}"
KEYWORDS="~amd64 ~arm64"
IUSE="cuda python test"
# CMake builds the Python extension once, for the interpreter python_setup
# picks, and it imports only there: under any other target it fails with
# "Python version mismatch". verified 2026-11-29
REQUIRED_USE="
	${PYTHON_REQUIRED_USE}
	python? ( ^^ ( $(python_gen_useflags '*') ) )
"
RESTRICT="!test? ( test )"

# CUDA 13.4's nvcc accepts the installed Abseil headers. 13.3 did not, so CUDA
# translation units shadowed them with a patched copy of one exact release and
# the dependency was pinned to it; the toolkit floor is what keeps both gone.
# verified 2026-09-26
# The system-libraries patch makes ONNX a required find_package with no
# version check, so the bounds live here. Upstream pins ONNX 1.23.2 (opset
# 28). Against ONNX 1.24 (opset 29), seven tests fail: opset-29 models lose
# the transpose optimizer and attention fusion, and ONNX's own checks pre-empt
# several of ORT's. Models using ops new in opset 29 also fail to load. The
# floor is 1.23.2-r2 for its LayerNorm axis fix. verified 2026-12-23
RDEPEND="
	dev-cpp/abseil-cpp:=
	dev-libs/cpuinfo
	dev-libs/protobuf:=
	dev-libs/re2:=
	>=sci-ml/onnx-1.23.2-r2[disableStaticReg]
	<sci-ml/onnx-1.24
	cuda? (
		dev-libs/cudnn:=
		>=dev-util/nvidia-cuda-toolkit-13.4:=
	)

	python? (
		${PYTHON_DEPS}
		>=sci-ml/onnx-1.23.2-r2[${PYTHON_USEDEP}]
		<sci-ml/onnx-1.24
		dev-python/flatbuffers[${PYTHON_USEDEP}]
		>=dev-python/numpy-1.21.6[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		>=dev-python/protobuf-4.25.8[${PYTHON_USEDEP}]
		dev-python/sympy[${PYTHON_USEDEP}]
	)
"
DEPEND="
	${RDEPEND}
	>=dev-cpp/ms-gsl-4.0
	>=dev-cpp/nlohmann_json-3.10
	dev-cpp/safeint
	dev-libs/boost
	>=dev-libs/date-3
	<dev-libs/date-4
	>=dev-libs/flatbuffers-23.5.9

	python? (
		>=dev-python/pybind11-3.0[${PYTHON_USEDEP}]
		sci-libs/dlpack
	)
"
# cuda_gccdir needs a gcc that nvcc accepts. The toolkit floor above is 13.4,
# whose crt/host_config.h accepts up to gcc 16, so this mirrors the toolkit's
# own gcc bound; the toolkit's dependency can also be met by clang alone,
# which cuda_gccdir cannot use. verified 2026-10-08
BDEPEND="
	${PYTHON_DEPS}
	cuda? ( <sys-devel/gcc-17_pre[cxx] )
	python? (
		>=dev-python/gpep517-16[${PYTHON_USEDEP}]
		>=dev-python/setuptools-70.1[${PYTHON_USEDEP}]
		dev-python/wheel[${PYTHON_USEDEP}]
	)

	test? (
		python? ( dev-python/pytest[${PYTHON_USEDEP}] )
	)
"

PATCHES=(
	"${FILESDIR}/${PN}-1.22.2-relax-the-dependency-on-flatbuffers.patch"
	"${FILESDIR}/${PN}-1.24.4-no-werror.patch"
	"${FILESDIR}/${PN}-1.31.0-use-system-libraries.patch"
	"${FILESDIR}/${PN}-1.32.0-fix-cuda-test-linking.patch"
	"${FILESDIR}/${PN}-1.31.0-cuda-dynamic-sparse-attention-cstdint.patch"
	"${FILESDIR}/${PN}-1.31.1-nhwc-binary-fixture.patch"
	"${FILESDIR}/${PN}-1.31.1-qdq-binary-fixture.patch"
	"${FILESDIR}/${PN}-1.31.1-libstdcxx16-sampling-test.patch"
	"${FILESDIR}/${PN}-1.31.1-libstdcxx16-multinomial-test.patch"
	"${FILESDIR}/${PN}-1.32.0-runtime-gidx-test-bookkeeping.patch"
	"${FILESDIR}/${PN}-1.31.0-setuptools-bdist-wheel.patch"
)

CMAKE_USE_DIR="${S}/cmake"

# CUDA compilation uses >3 GiB per nvcc job; cap it at four without raising a
# lower user limit. Installation does not need throttling.
onnxruntime_cmake_phase() {
	local jobs=$(makeopts_jobs)
	if use cuda && (( jobs > 4 )); then
		local -x MAKEOPTS="${MAKEOPTS} -j4"
	fi
	"$@"
}

src_prepare() {
	cmake_src_prepare

	# The prestaged Eigen also skips its FetchContent patch step. Of the two
	# patches there, the s390x one does not concern the keyworded arches;
	# the other fixes the SSE2 int64 compare that Clip and Sign use on x86
	# without SSE4.2. verified 2026-11-14
	pushd "${WORKDIR}/eigen-${EIGEN_VERSION}" >/dev/null || die
	eapply --ignore-whitespace \
		"${S}/cmake/patches/eigen/sse2-pcmp-lt-int64-sign.patch"
	popd >/dev/null || die

	if use cuda; then
		# Prestaging CUTLASS bypasses the patch step of upstream's FetchContent
		# declaration, so apply that patch here, with the option upstream
		# passes. The patches upstream applies to cudnn-frontend the same way
		# only concern Windows. verified 2026-10-09
		pushd "${WORKDIR}/cutlass-${CUTLASS_VERSION}" >/dev/null || die
		eapply --ignore-whitespace \
			"${S}/cmake/patches/cutlass/cutlass_${CUTLASS_VERSION}.patch"
		popd >/dev/null || die
	fi
}

src_configure() {
	# Python is an unconditional build tool.
	python_setup

	local mycmakeargs=(
		-Donnxruntime_BUILD_SHARED_LIB=on

		-Donnxruntime_BUILD_UNIT_TESTS=$(usex test)
		-Donnxruntime_ENABLE_PYTHON=$(usex python)
		-Donnxruntime_USE_CUDA=$(usex cuda)

		# Upstream pins the Eigen 5.0.1 release and patches it; build that
		# rather than whichever Eigen the system has. verified 2026-11-14
		-DFETCHCONTENT_SOURCE_DIR_EIGEN3="${WORKDIR}/eigen-${EIGEN_VERSION}"

		# Expose installed onnx-ml.proto to find_path.
		-DCMAKE_INCLUDE_PATH="$(python_get_sitedir)"

		-Wno-dev
	)

	if use cuda; then
		# nvcc rejects a gcc newer than its toolkit supports. Use cuda_gccdir
		# for C++, nvcc hosting, and linking so all stages share one libstdc++
		# ABI; BDEPEND guarantees a gcc it can pick.
		local cuda_gcc_bindir
		cuda_gcc_bindir="$(cuda_gccdir)" || die
		local -x CC="${cuda_gcc_bindir}/gcc"
		local -x CXX="${cuda_gcc_bindir}/g++"
		local -x CUDAHOSTCXX="${CXX}"
		cuda_add_sandbox -w
		mycmakeargs+=(
			-DCMAKE_CUDA_COMPILER="/opt/cuda/bin/nvcc"
			-DCMAKE_CUDA_HOST_COMPILER="${CUDAHOSTCXX}"
			-DFETCHCONTENT_SOURCE_DIR_CUDNN_FRONTEND="${WORKDIR}/cudnn-frontend-${CUDNN_FRONTEND_VERSION}"
			-DFETCHCONTENT_SOURCE_DIR_CUTLASS="${WORKDIR}/cutlass-${CUTLASS_VERSION}"
			# Header-only; upstream includes it for SM90 and newer targets.
			-DFETCHCONTENT_SOURCE_DIR_DEEP_GEMM="${WORKDIR}/DeepGEMM-${DEEP_GEMM_COMMIT}"
			-Donnxruntime_CUDA_HOME="/opt/cuda"
			-Donnxruntime_CUDNN_HOME="/opt/cuda"
		)
		# Without CUDAARCHS, upstream builds for the architectures it has
		# tuned. Its "all-major" keyword names the same set but resolves only
		# for a normal variable: passed with -D it stays in the cache, survives
		# the macro's unset() and aborts configure. verified 2026-10-09
		[[ -n ${CUDAARCHS} ]] \
			&& mycmakeargs+=( -DCMAKE_CUDA_ARCHITECTURES="${CUDAARCHS}" )
	fi
	use test && mycmakeargs+=(
		-DFETCHCONTENT_SOURCE_DIR_GOOGLETEST="${WORKDIR}/googletest-${GTEST_VERSION}"
	)

	# Telemetry's 1DS/curl/mbedTLS FetchContent deps remain inactive while its
	# default-off option is unwired. Revisit if enabling it. # verified 2026-08-12
	append-ldflags -Wl,-z,noexecstack
	cmake_src_configure
}

src_compile() {
	onnxruntime_cmake_phase cmake_src_compile
}

# Adapted from `run_onnxruntime_tests` in `tools/ci_build/build.py`
python_test() {
	cd "${S}/cmake_build" || die
	epytest --pyargs "${ort_pytest_args[@]}" \
		onnxruntime_test_python.py \
		onnxruntime_test_python_backend.py \
		onnxruntime_test_python_mlops.py \
		onnxruntime_test_python_sparse_matmul.py
}

src_test() {
	local -x GTEST_FILTER="*:-ActivationOpNoInfTest.Softsign"
	local ort_pytest_args=()

	if use cuda && SANDBOX_WRITE=/dev/nvidiactl test -w /dev/nvidiactl; then
		# src_configure's cuda_add_sandbox opens only the /dev/nvidia* nodes
		# present then. nvidia-uvm and nvidia-caps can appear later, on first
		# CUDA use; where a sandbox.d file lists them for prediction, writes
		# to them are then refused without a violation report, a likely cause
		# of "no CUDA-capable device" in the tests. Write entries override
		# prediction and may name nodes that do not exist yet; each path is
		# matched separately. verified 2026-12-25
		cuda_add_sandbox -w
		addwrite /dev/nvidia-caps
		addwrite /dev/nvidia-uvm
		addwrite /dev/nvidia-uvm-tools
	elif use cuda; then
		ewarn "User $(id -nu) can't open the GPU (/dev/nvidiactl is missing or"
		ewarn "not writable), so the tests that need it are skipped. To run them,"
		ewarn "add the build user to group video: set"
		ewarn "  ACCT_USER_PORTAGE_GROUPS_ADD=\"video\""
		ewarn "in make.conf and re-emerge acct-user/portage. See"
		ewarn "https://bugs.gentoo.org/955859."
		# Hide the GPU so that partial access fails the same way as none.
		# These programs and Python tests fail without a device; the first
		# dies on its first CUDA op test (SIGTRAP), and the shared-library
		# test aborts. The rest pass. verified 2026-12-28 on 1.32.0 with
		# CUDA_VISIBLE_DEVICES set empty.
		local -x CUDA_VISIBLE_DEVICES=
		local CMAKE_SKIP_TESTS=(
			'^onnxruntime_provider_test$'
			'^onnxruntime_shared_lib_test$'
			'^onnxruntime_test_all$'
			'^onnxruntime_global_thread_pools_test$'
			'^onnxruntime_autoep_test$'
		)
		# pytest's rootdir is ${S}, and --deselect compares node IDs from there.
		local t=cmake_build/onnxruntime_test_python.py::TestInferenceSession
		local EPYTEST_DESELECT=(
			"${t}"::test_get_and_set_tuning_results
			"${t}"::test_memory_arena_shrinkage
			"${t}"::test_ort_value_gh_issue9799
			"${t}"::test_set_providers
			"${t}"::test_set_providers_with_options
			"${t}"::test_sparse_tensor_coo_format
			"${t}"::test_sparse_tensor_csr_format
		)
		# --deselect matches by prefix and would also drop the passing
		# test_ort_value_* tests, so exclude test_ort_value alone here.
		ort_pytest_args=( -k "not (test_ort_value and not test_ort_value_)" )
		cuda_add_sandbox
		addpredict /dev/nvidia-caps
		addpredict /dev/nvidia-uvm
		addpredict /dev/nvidia-uvm-tools
	fi

	cmake_src_test

	if use python ; then
		python_foreach_impl python_test
	fi
}

python_install() {
	cd "${S}/cmake_build" || die
	# Install a wheel, as distutils-r1 does, so onnxruntime has a dist-info.
	# setup.py install writes a deprecated egg-info instead, and without any
	# metadata importlib.metadata finds no onnxruntime: the onnxruntime_test
	# script fails and diffusers treats it as missing. verified 2026-11-29
	local wheel_dir="${T}/wheel-${EPYTHON}"
	edo "${EPYTHON}" ../setup.py bdist_wheel --dist-dir="${wheel_dir}"
	edo "${EPYTHON}" -m gpep517 install-wheel \
		--destdir="${D}" \
		--interpreter="${PYTHON}" \
		--prefix="${EPREFIX}/usr" \
		--optimize=all \
		"${wheel_dir}"/*.whl

	local libs=(
		"libonnxruntime.so.${PV}"
		"libonnxruntime_providers_shared.so"
	)
	use cuda && libs+=( "libonnxruntime_providers_cuda.so" )
	for lib in "${libs[@]}"; do
		ln -fsr "${ED}/usr/$(get_libdir)/${lib}" "${D}/$(python_get_sitedir)/onnxruntime/capi/${lib}" || die
	done
}

src_install() {
	cmake_src_install

	if use python ; then
		python_foreach_impl python_install
	fi

	dodoc "${S}/"{README.md,LICENSE}
}
