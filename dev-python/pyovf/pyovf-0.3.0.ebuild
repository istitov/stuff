# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 flag-o-matic multiprocessing pypi

DESCRIPTION="Read and write OVF (OOMMF Vector Field) files"
HOMEPAGE="
	https://gitlab.flavio.be/flavio/pyovf
	https://pypi.org/project/pyovf/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/numpy-2.0.2[${PYTHON_USEDEP}]
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-build/cmake
	>=dev-python/pybind11-3.0.1[${PYTHON_USEDEP}]
	dev-python/setuptools-scm[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	distutils-r1_src_prepare

	# Drop the hard-coded -O3 so CXXFLAGS apply.
	sed -i -e 's/ -O3)/)/' CMakeLists.txt || die
}

python_configure_all() {
	export SETUPTOOLS_SCM_PRETEND_VERSION=${PV}
	# setup.py would otherwise run cmake --build with -j$(nproc).
	export CMAKE_BUILD_PARALLEL_LEVEL=$(makeopts_jobs)
	# setup.py hard-codes the Release build type, under which pybind11
	# strips the module. None adds no flags; keep upstream's NDEBUG.
	export PYOVF_CMAKE_ARGS="-DCMAKE_BUILD_TYPE=None"
	append-cppflags -DNDEBUG
}

python_compile() {
	distutils-r1_python_compile

	# setup.py catches any CMake failure and installs the pure-Python
	# fallback instead, so a broken build would pass unnoticed.
	local ext=( "${BUILD_DIR}"/install$(python_get_sitedir)/pyovf/_ovf_core*.so )
	[[ -f ${ext[0]} ]] || die "C++ extension _ovf_core was not built"
}

python_test() {
	epytest -o addopts=
}
