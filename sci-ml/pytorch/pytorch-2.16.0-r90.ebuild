# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# PyTorch 2.14 moved to scikit-build-core. wheel.cmake=false preserves the split:
# this package installs upstream's Python trees without invoking CMake, while
# sci-ml/caffe2 owns libtorch, torch/_C, and generated torch/version.py.
DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_EXT=1
inherit distutils-r1

DESCRIPTION="Tensors and Dynamic neural networks in Python"
HOMEPAGE="https://pytorch.org/"
SRC_URI="https://github.com/pytorch/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Mirror ::gentoo's monolithic IUSE, minus opencl (2.16's build never reads
# USE_OPENCL) and nnpack (2.16 dropped NNPACK), by forwarding each flag to
# split caffe2. Separate atoms avoid pkgcheck's UncheckableDep on many
# conditional USE deps. verified 2026-12-18
IUSE="cuda cusparselt distributed fbgemm flash gloo kineto memefficient
	mimalloc mkl mpi nccl +numpy onednn openblas openmp qnnpack rocm
	xnnpack"
RESTRICT="test"
REQUIRED_USE="
	${PYTHON_REQUIRED_USE}
	mpi? ( distributed )
	gloo? ( distributed )
	?? ( cuda rocm )
	rocm? ( memefficient? ( flash ) )
	cusparselt? ( || ( cuda rocm ) )
	flash? ( || ( cuda rocm ) )
	memefficient? ( || ( cuda rocm ) )
	nccl? ( rocm distributed )
"
# Mirror unconditional Requires-Dist floors from wheel metadata
# (tools/metadata/dependencies.py). Most imports are lazy (FX, Inductor,
# remote I/O, cpp_extension) but are not optional. PyYAML is extra: the
# standalone torchgen installed here imports it. verified 2026-12-18
RDEPEND="
	${PYTHON_DEPS}
	~sci-ml/caffe2-${PV}[${PYTHON_SINGLE_USEDEP}]
	cuda? ( ~sci-ml/caffe2-${PV}[cuda] )
	cusparselt? ( ~sci-ml/caffe2-${PV}[cusparselt] )
	distributed? ( ~sci-ml/caffe2-${PV}[distributed] )
	fbgemm? ( ~sci-ml/caffe2-${PV}[fbgemm] )
	flash? ( ~sci-ml/caffe2-${PV}[flash] )
	gloo? ( ~sci-ml/caffe2-${PV}[gloo] )
	kineto? ( ~sci-ml/caffe2-${PV}[kineto] )
	memefficient? ( ~sci-ml/caffe2-${PV}[memefficient] )
	mimalloc? ( ~sci-ml/caffe2-${PV}[mimalloc] )
	mkl? ( ~sci-ml/caffe2-${PV}[mkl] )
	mpi? ( ~sci-ml/caffe2-${PV}[mpi] )
	nccl? ( ~sci-ml/caffe2-${PV}[nccl] )
	numpy? ( ~sci-ml/caffe2-${PV}[numpy] )
	onednn? ( ~sci-ml/caffe2-${PV}[onednn] )
	openblas? ( ~sci-ml/caffe2-${PV}[openblas] )
	openmp? ( ~sci-ml/caffe2-${PV}[openmp] )
	qnnpack? ( ~sci-ml/caffe2-${PV}[qnnpack] )
	rocm? ( ~sci-ml/caffe2-${PV}[rocm] )
	xnnpack? ( ~sci-ml/caffe2-${PV}[xnnpack] )
	$(python_gen_cond_dep '
		dev-python/filelock[${PYTHON_USEDEP}]
		>=dev-python/fsspec-0.8.5[${PYTHON_USEDEP}]
		dev-python/jinja2[${PYTHON_USEDEP}]
		>=dev-python/networkx-2.5.1[${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
		>=dev-python/sympy-1.13.3[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.15.0[${PYTHON_USEDEP}]
	')
	numpy? ( $(python_gen_cond_dep '
		dev-python/numpy[${PYTHON_USEDEP}]
	') )
"
DEPEND="${RDEPEND}"
# Mirror build-system requirements except CMake/Ninja, which are gated off with
# wheel.cmake=false. 2.16 drops six with NNPACK. verified 2026-12-18
BDEPEND="
	$(python_gen_cond_dep '
		dev-python/pyyaml[${PYTHON_USEDEP}]
		>=dev-python/scikit-build-core-1.1.1[${PYTHON_USEDEP}]
		>=dev-python/packaging-24.2[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.15.0[${PYTHON_USEDEP}]
	')
"

PATCHES=(
	"${FILESDIR}"/${PN}-2.14.0-cpp-extension-multilib.patch
	# The installed cpp_extension.py comes from here, not from caffe2.
	# verified 2026-12-18
	"${FILESDIR}"/${PN}-2.13.0-cuda-extension-arch.patch
)

src_prepare() {
	# Skip the C++ rebuild and package only Python trees. Keep platlib so they
	# share caffe2's location with torch/_C and torch/version.py.
	sed -e '/^\[tool\.scikit-build\.wheel\]/a cmake = false\nplatlib = true' \
		-i pyproject.toml || die
	grep -q '^cmake = false' pyproject.toml \
		|| die "wheel.cmake=false was not inserted -- upstream moved the table"

	# license-files names third_party license files, most of which GitHub
	# archives omit with the submodules, and PEP 639 rejects a missing one.
	# None of that code is installed from here; keep only LICENSE.
	# verified 2026-10-29
	sed -i -e '/^license-files = \[/,/^\]/{/"third_party\//d}' pyproject.toml || die
	sed -n '/^license-files = \[/,/^\]/p' pyproject.toml | grep -q third_party \
		&& die "third_party entries survived in license-files"
	grep -q '"LICENSE",' pyproject.toml \
		|| die "top-level LICENSE entry disappeared from license-files"

	distutils-r1_src_prepare

	# PATCHES introduces this placeholder, so substitute only after src_prepare.
	sed -e "s|%LIB_DIR%|$(get_libdir)|g" \
		-i torch/utils/cpp_extension.py || die
	if grep -q '%LIB_DIR%' torch/utils/cpp_extension.py; then
		die "%LIB_DIR% placeholder survived substitution"
	fi
}

python_compile() {
	# Feed upstream's dynamic version provider without Git metadata.
	PYTORCH_BUILD_VERSION=${PV} \
	PYTORCH_BUILD_NUMBER=0 \
	distutils-r1_python_compile
}

python_install() {
	distutils-r1_python_install

	# Upstream copies these into the package trees from CMake
	# (cmake/FileMirroring.cmake), which wheel.cmake=false skips. Without them
	# torchgen cannot run outside a source checkout and torch.utils.benchmark
	# cannot build its callgrind bindings. Install them here rather than
	# through the wheel: upstream's .gitignore lists them and the package walk
	# honours it. The CuTeDSL kernel on the same list comes from the cutlass
	# submodule, which the tarball omits. verified 2026-10-08
	[[ $(grep -c 'SKBUILD_PLATLIB_DIR}/' cmake/FileMirroring.cmake) -eq 6 ]] \
		|| die "cmake/FileMirroring.cmake changed -- re-derive the mirrored files"
	local sitedir=$(python_get_sitedir)
	insinto "${sitedir}"/torchgen/packaged/ATen/native
	doins aten/src/ATen/native/{native_functions,tags}.yaml
	insinto "${sitedir}"/torchgen/packaged/ATen
	doins -r aten/src/ATen/templates
	insinto "${sitedir}"/torchgen/packaged
	doins -r tools/autograd
	# Upstream's install rule skips the Bazel files; its wheel drops *.md.
	find "${D}${sitedir}"/torchgen/packaged/autograd \
		\( -name BUILD.bazel -o -name '*.bzl' -o -name '*.md' \) -delete || die
	insinto "${sitedir}"/torch/utils/benchmark/utils/valgrind_wrapper
	doins third_party/valgrind-headers/{callgrind,valgrind}.h
	python_optimize "${D}${sitedir}"/torchgen/packaged
}
