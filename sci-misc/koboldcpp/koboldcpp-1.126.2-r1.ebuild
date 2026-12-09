# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit cuda python-single-r1 toolchain-funcs wrapper

DESCRIPTION="All-in-one local AI server (LLM, image, speech, TTS) on ggml/llama.cpp"
HOMEPAGE="https://github.com/LostRuins/koboldcpp"
SRC_URI="https://github.com/LostRuins/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/${PN}-${PV}"

# Koboldcpp and its UI are AGPL-3+; bundled inference libraries are MIT. The
# audiocpp backend adds sentencepiece and absl (Apache-2.0), protobuf-lite
# (BSD) and darts-clone (BSD-2).
LICENSE="AGPL-3+ Apache-2.0 BSD BSD-2 MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Vulkan and CUDA are the wired GPU backends; the unofficial ROCm path remains
# unwired, with ROCm GPU_TARGETS still unresolved. CUDA verified 2026-12-09 on
# sm_86 with CUDA 13.5, with CUDAARCHS set to 86 or native and unset.
IUSE="cuda test +vulkan"
# The tests need PyTorch and Transformers, which have no python3_15 target.
# verified 2026-12-04
REQUIRED_USE="
	${PYTHON_REQUIRED_USE}
	test? ( !python_single_target_python3_15 )
"
RESTRICT="!test? ( test )"

# The launcher dlopens C++ backends but uses Jinja2 for chat templates. psutil is
# optional; customtkinter is unpackaged, so this remains CLI-only. Repo-wide
# requirements for conversion scripts are not launcher dependencies.
# verified against 1.125.1 on 2026-11-23
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep '
		dev-python/jinja2[${PYTHON_USEDEP}]
	')
	cuda? ( dev-util/nvidia-cuda-toolkit:= )
	vulkan? ( media-libs/vulkan-loader )
"
DEPEND="
	${RDEPEND}
	vulkan? ( dev-util/vulkan-headers )
"
BDEPEND="
	${PYTHON_DEPS}
	test? (
		$(python_gen_cond_dep '
			dev-python/numpy[${PYTHON_USEDEP}]
			dev-python/pyyaml[${PYTHON_USEDEP}]
		')
		$(python_gen_cond_dep '
			sci-ml/pytorch[${PYTHON_SINGLE_USEDEP}]
			sci-ml/transformers[${PYTHON_SINGLE_USEDEP}]
		' python3_{12..14})
	)
	cuda? (
		dev-util/nvidia-cuda-toolkit
		<sys-devel/gcc-17_pre[cxx]
	)
	vulkan? ( media-libs/shaderc )
"

PATCHES=(
	# Exiting after Vulkan use segfaulted on the NVIDIA driver.
	"${FILESDIR}"/${PN}-1.124.1-vk-instance-exit.patch
)

pkg_setup() {
	python-single-r1_pkg_setup
}

src_prepare() {
	default
	# Leave stripping to Portage for splitdebug/nostrip; retain -DNDEBUG.
	sed -i -e 's/-DNDEBUG -s/-DNDEBUG/g' Makefile || die

	# Drop bundled shader compilers and select system glslc below. 1.123 moved
	# them under kcpp_src/bin. verified 2026-10-14
	rm -f kcpp_src/bin/glslc-linux kcpp_src/bin/glslc.exe || die

	if use cuda; then
		# Without an LLAMA_ARCHES_* set, nvcc builds for the GPU it finds.
		# Take the architectures from CUDAARCHS instead (see src_compile).
		sed -i -e 's/^NVCCFLAGS += -arch=native$/NVCCFLAGS += $(KCPP_NVCC_ARCH)/' \
			Makefile || die
		grep -q '^NVCCFLAGS += $(KCPP_NVCC_ARCH)$' Makefile \
			|| die "nvcc architecture line not found in Makefile"
	fi
}

src_compile() {
	tc-export CC CXX

	local targets=( koboldcpp_default )
	local makeargs=(
		# Must be empty, not 0: the Makefile tests string length.
		LLAMA_USE_BUNDLED_GLSLC=
	)

	if use cuda; then
		targets+=( koboldcpp_cublas )
		makeargs+=(
			LLAMA_CUBLAS=1
			# Unset, the include and stub library paths lose their root.
			CUDA_PATH="${ESYSROOT}/opt/cuda"
		)

		local cuda_gcc_bindir
		if cuda_gcc_bindir="$(cuda_gccdir)" && [[ -x ${cuda_gcc_bindir}/g++ ]]; then
			makeargs+=( LLAMA_CUDA_CCBIN="${cuda_gcc_bindir}/g++" )
		fi

		if [[ -n ${CUDAARCHS} ]]; then
			# CMake-style list, e.g. "86" or "75-virtual;89-real".
			local arch nvcc_arch=()
			for arch in ${CUDAARCHS//;/ }; do
				case ${arch} in
					native|all|all-major)
						nvcc_arch+=( -arch=${arch} )
						continue
						;;
				esac
				[[ ${arch} =~ ^([0-9]+[a-z]?)(-real|-virtual)?$ ]] \
					|| die "Unsupported CUDAARCHS entry: ${arch}"
				arch=${BASH_REMATCH[1]}
				if [[ ${BASH_REMATCH[2]} != -virtual ]]; then
					nvcc_arch+=( -gencode arch=compute_${arch},code=sm_${arch} )
				fi
				if [[ ${BASH_REMATCH[2]} != -real ]]; then
					nvcc_arch+=( -gencode arch=compute_${arch},code=compute_${arch} )
				fi
			done
			makeargs+=( KCPP_NVCC_ARCH="${nvcc_arch[*]}" )
			if [[ ${CUDAARCHS} == *native* ]]; then
				# nvcc opens the GPU read-write to probe it. With the device
				# nodes only predicted, it warns and falls back to its default
				# architecture. verified 2026-12-09
				cuda_add_sandbox -w
				addpredict /dev/char/
			fi
		else
			# Upstream's release set for this toolkit: PTX for a range of
			# architectures, JIT-compiled by the driver on first use.
			case $(cuda_toolkit_version) in
				11.*) makeargs+=( LLAMA_ARCHES_CU11=1 ) ;;
				12.*) makeargs+=( LLAMA_ARCHES_CU12=1 ) ;;
				*) makeargs+=( LLAMA_ARCHES_CU13=1 ) ;;
			esac
		fi
	fi

	if use vulkan; then
		targets+=( koboldcpp_vulkan )
		makeargs+=( LLAMA_VULKAN=1 )
	fi

	emake "${makeargs[@]}" "${targets[@]}"
}

src_test() {
	# koboldcpp's own offline unit tests. test_autoguess downloads tokenizers for
	# dozens of Hugging Face models, some gated, and stays out; the C++ files
	# in tests/ belong to llama.cpp's CMake build, not this Makefile.
	# verified 2026-11-30
	cd tests || die
	local -x PYTHONPATH="${S}:${S}/gguf-py"
	"${EPYTHON}" -m unittest -v test_numeric_parsing test_anthropic_tool_choice \
		test_kv_cache_scales || die "Tests failed with ${EPYTHON}"
}

src_install() {
	local dest="/usr/share/${PN}"

	insinto "${dest}"
	# --agent loads the stdlib-only kcpp_agent.py from beside the launcher.
	doins koboldcpp.py kcpp_agent.py
	# The launcher finds backends beside its own file.
	doins koboldcpp_*.so
	# Runtime UI, model resources, and chat adapters.
	doins -r embd_res kcpp_adapters
	# JSON-schema grammars import kcpp_src.json_to_gbnf (stdlib-only).
	insinto "${dest}/kcpp_src"
	doins kcpp_src/json_to_gbnf.py

	python_fix_shebang "${ED}${dest}"/{koboldcpp,kcpp_agent}.py

	make_wrapper "${PN}" "${EPYTHON} ${EPREFIX}${dest}/koboldcpp.py"
	# 1.126's own install rule ships the agent as a command as well.
	# verified 2026-12-05
	make_wrapper kcpp_agent "${EPYTHON} ${EPREFIX}${dest}/kcpp_agent.py"

	dodoc README.md
}

pkg_postinst() {
	elog "koboldcpp installed to ${EROOT}/usr/share/${PN}; run it with:"
	elog "    koboldcpp --model /path/to/model.gguf"
	elog
	elog "This package is CLI-only. Run with no --model and upstream tries to"
	elog "open its customtkinter launcher GUI, which is not packaged for Gentoo;"
	elog "koboldcpp catches that, prints \"customtkinter python module required\""
	elog "and exits 2. Always pass --model (or --config)."
	elog
	if use vulkan; then
		elog "Vulkan (the official AMD/NVIDIA GPU path) is available; add"
		elog "    --usevulkan"
		elog "to offload to the GPU."
	fi
	if use cuda; then
		elog "CUDA is available; add"
		elog "    --usecuda"
		elog "to offload to an NVIDIA GPU. The kernels target CUDAARCHS as set at"
		elog "build time; without it they are PTX that the driver compiles on"
		elog "first use, which makes the first start slow."
	fi
	elog "Models are NOT bundled; download a .gguf yourself."
	elog
	elog "kcpp_agent is a small stdlib-only agent for an OpenAI-compatible"
	elog "endpoint such as a running koboldcpp; see kcpp_agent --help."
}
