# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit cuda distutils-r1 multiprocessing optfeature

DESCRIPTION="GPU-accelerated micromagnetic simulator with a Python interface"
HOMEPAGE="
	https://mumax.github.io/plus/
	https://github.com/mumax/plus
	https://pypi.org/project/mumaxplus/
"
# The PyPI sdist omits the reference .npy files test_demag.py loads.
SRC_URI="
	https://github.com/mumax/plus/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"
S="${WORKDIR}/plus-${PV}"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64"
# The test suite runs simulations and needs an NVIDIA GPU.
IUSE="test"
RESTRICT="!test? ( test )"

DEPEND="dev-util/nvidia-cuda-toolkit:="
RDEPEND="
	${DEPEND}
	>=dev-python/numpy-2[${PYTHON_USEDEP}]
	dev-python/matplotlib[${PYTHON_USEDEP}]
	>=dev-python/pyovf-0.2.15[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	dev-python/tqdm[${PYTHON_USEDEP}]
"
# nvcc's host compiler comes from cuda_gccdir; GCC_MAX_VER of the
# toolkit is 16 as of 13.4.
BDEPEND="
	>=dev-build/cmake-3.24
	dev-python/pybind11[${PYTHON_USEDEP}]
	<sys-devel/gcc-17_pre[cxx]
"

PATCHES=(
	"${FILESDIR}"/${P}-cuda-architectures.patch
	"${FILESDIR}"/${P}-system-pybind11.patch
	"${FILESDIR}"/${P}-setup-build.patch
)

EPYTEST_PLUGINS=()
# test/mumax3 compares against an external mumax3 binary.
EPYTEST_IGNORE=( test/mumax3 )
distutils_enable_tests pytest

src_prepare() {
	# The empty pybind11 submodule dir; the system copy is used.
	rm -r src/bindings/pybind11 || die
	cuda_src_prepare
	distutils-r1_src_prepare
}

python_configure_all() {
	export CMAKE_BUILD_PARALLEL_LEVEL=$(makeopts_jobs)
	# None adds no flags of its own and keeps pybind11 from stripping.
	export MUMAXPLUS_BUILD_TYPE=None
	export CUDAFLAGS="${NVCCFLAGS}"
	if [[ -z ${CUDAARCHS} ]]; then
		einfo "CUDAARCHS is unset: building for the GPUs in this machine."
		einfo "Set it (e.g. CUDAARCHS=86) to build for other cards."
	fi
}

python_compile() {
	# Native architecture detection opens the GPU read-write; denied,
	# nvcc silently falls back to its default arch. verified 2026-12-20
	cuda_add_sandbox -w
	addwrite /dev/char/
	distutils-r1_python_compile
}

python_test() {
	cuda_add_sandbox -w
	addwrite /dev/char/
	epytest test
}

pkg_postinst() {
	# Upstream's 3D extra; mumaxplus imports these only when used.
	optfeature "3D plots of magnets and shapes" dev-python/pyvista
	optfeature "loading mesh files as shapes" \
		"dev-python/pyvista dev-python/trimesh dev-python/networkx dev-python/rtree"
}
