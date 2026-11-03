# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi toolchain-funcs

DESCRIPTION="Bitshuffle compression filters for NumPy and HDF5"
HOMEPAGE="
	https://github.com/kiyo-masui/bitshuffle/
	https://pypi.org/project/bitshuffle/
"

# The sdist omits the compatibility fixtures present in the release commit.
MY_COMMIT="52aec3b80d05606c090956aecfe868489d96b95c"
SRC_URI+="
	test? (
		https://raw.githubusercontent.com/kiyo-masui/bitshuffle/${MY_COMMIT}/tests/data/regression_0.1.3.h5
		-> ${P}-regression_0.1.3.h5
		https://raw.githubusercontent.com/kiyo-masui/bitshuffle/${MY_COMMIT}/tests/data/regression_0.4.0.h5
		-> ${P}-regression_0.4.0.h5
	)
"

# The HDF5 LZF wrapper and bundled LZF codec carry separate BSD licenses.
LICENSE="MIT BSD BSD-2"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+openmp zstd"
RESTRICT="!test? ( test )"

DEPEND="
	app-arch/lz4:=
	>=sci-libs/hdf5-1.8.11:=
	zstd? ( app-arch/zstd:= )
"
RDEPEND="
	${DEPEND}
	>=dev-python/cython-0.19[${PYTHON_USEDEP}]
	>=dev-python/h5py-2.4.0[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.24[${PYTHON_USEDEP}]
	>=dev-python/setuptools-0.7[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/cython-0.19[${PYTHON_USEDEP}]
	>=dev-python/h5py-2.4.0[${PYTHON_USEDEP}]
	>=dev-python/numpy-2.0.0_rc1[${PYTHON_USEDEP}]
	virtual/pkgconfig
	test? ( dev-python/packaging[${PYTHON_USEDEP}] )
"

PATCHES=(
	"${FILESDIR}/${P}-system-codecs-flags.patch"
	"${FILESDIR}/${P}-system-hdf5.patch"
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_unpack() {
	unpack "${P}.tar.gz"
}

python_prepare_all() {
	distutils-r1_python_prepare_all

	# Regenerate the release's Cython output for the selected Python version.
	rm -f bitshuffle/{ext,h5}.c || die
	rm -rf lz4 zstd || die
	cat > setup.cfg <<-EOF || die
		[build_ext]
		omp = $(usex openmp 1 0)
	EOF

	if use test; then
		mkdir -p tests/data || die
		local version
		for version in 0.1.3 0.4.0; do
			cp "${DISTDIR}/${P}-regression_${version}.h5" \
				"tests/data/regression_${version}.h5" || die
		done
	fi
}

src_configure() {
	if use openmp; then
		tc-check-openmp
	fi
	distutils-r1_src_configure
}

python_compile() {
	local -x ENABLE_ZSTD
	if use zstd; then
		ENABLE_ZSTD=1
	else
		unset ENABLE_ZSTD
	fi
	distutils-r1_python_compile
}

python_test() {
	cd "${T}" || die
	epytest "${S}/tests"
}
