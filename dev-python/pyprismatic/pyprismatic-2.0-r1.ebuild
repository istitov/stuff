# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1

inherit distutils-r1

MYPN="prismatic"
MYP="${MYPN}-${PV}"

DESCRIPTION="Python bindings for the Prismatic STEM simulation framework"
HOMEPAGE="https://prism-em.com"
SRC_URI="https://github.com/prism-em/${MYPN}/archive/refs/tags/v${PV}.tar.gz -> ${MYP}.tar.gz"
S="${WORKDIR}/${MYP}"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="gpu"

RDEPEND="
	dev-libs/boost:=
	sci-libs/fftw:3.0=[threads]
	sci-libs/hdf5:=[cxx]
	gpu? ( dev-util/nvidia-cuda-toolkit:= )
	$(python_gen_cond_dep '
		>=dev-python/numpy-1.13.0[${PYTHON_USEDEP}]
		dev-python/h5py[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
	')
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-build/cmake
	gpu? ( dev-util/nvidia-cuda-toolkit )
"

PATCHES=(
	"${FILESDIR}/${P}-cxx17-standard.patch"
	"${FILESDIR}/${P}-boost-bessel-qualify.patch"
	"${FILESDIR}/${P}-complex-literal.patch"
	"${FILESDIR}/${P}-package-version.patch"
)

src_prepare() {
	default

	# Build SASS for CUDAARCHS (e.g. CUDAARCHS=86) when set: with a toolkit
	# newer than the driver, PTX-only sm_75 code cannot be JIT-compiled and
	# the GPU path returns zeros (cudaErrorUnsupportedPtxVersion). Otherwise
	# keep sm_75, as CUDA 13 dropped upstream's sm_60. verified 2026-11-27
	if use gpu; then
		local cuda_ver=$(awk '/^#define CUDA_VERSION/ {print $3; exit}' \
			"${ESYSROOT}"/opt/cuda/include/cuda.h 2>/dev/null)
		local a archflags=
		if [[ -n ${CUDAARCHS} ]]; then
			for a in ${CUDAARCHS//[;,]/ }; do
				a=${a#sm_}
				archflags+="-gencode=arch=compute_${a//./},code=sm_${a//./} "
			done
		elif [[ -n ${cuda_ver} && ${cuda_ver} -ge 13000 ]]; then
			archflags="-arch=sm_75 "
		fi
		if [[ -n ${archflags} ]]; then
			grep -q -- '-arch=sm_60 ' CMakeLists.txt || die "CUDA arch anchor moved"
			sed -i -e "s|-arch=sm_60 |${archflags}|" CMakeLists.txt || die
		fi
	fi
}

python_configure_all() {
	use gpu && DISTUTILS_ARGS=( --enable-gpu )
}

pkg_postinst() {
	if use gpu; then
		einfo "Without CUDAARCHS, USE=gpu builds code for one old architecture, and"
		einfo "newer cards run it through the driver's PTX JIT. A driver older than"
		einfo "the CUDA toolkit cannot JIT that PTX, and GPU simulations then return"
		einfo "all-zero output. Set CUDAARCHS to the card's compute capability, e.g."
		einfo "CUDAARCHS=86, and rebuild."
	fi
}
