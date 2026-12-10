# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_OPTIONAL=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit cmake cuda distutils-r1 optfeature

DESCRIPTION="GPU-accelerated magnetic small-angle neutron scattering simulator"
HOMEPAGE="https://github.com/AdamsMP92/NuMagSANS"
SRC_URI="https://github.com/AdamsMP92/NuMagSANS/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/NuMagSANS-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="+cuda hdf5 python test"
# The CPU executable is generated from the CUDA sources by a Python script,
# so an interpreter is needed even without USE=python.
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
RESTRICT="!test? ( test )"

DEPEND="
	cuda? ( dev-util/nvidia-cuda-toolkit:= )
	hdf5? ( sci-libs/hdf5:= )
	python? ( ${PYTHON_DEPS} )
"
RDEPEND="
	cuda? ( dev-util/nvidia-cuda-toolkit:= )
	hdf5? ( sci-libs/hdf5:= )
	python? (
		${PYTHON_DEPS}
		dev-python/h5py[${PYTHON_USEDEP}]
		dev-python/matplotlib[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
		dev-python/sympy[${PYTHON_USEDEP}]
	)
"
BDEPEND="
	${PYTHON_DEPS}
	cuda? ( dev-util/nvidia-cuda-toolkit )
	python? (
		${DISTUTILS_DEPS}
		test? (
			dev-python/h5py[${PYTHON_USEDEP}]
			dev-python/matplotlib[${PYTHON_USEDEP}]
			dev-python/numpy[${PYTHON_USEDEP}]
			dev-python/pytest[${PYTHON_USEDEP}]
			dev-python/scipy[${PYTHON_USEDEP}]
			dev-python/sympy[${PYTHON_USEDEP}]
		)
	)
"

PATCHES=(
	"${FILESDIR}/${P}-check-arguments.patch"
	"${FILESDIR}/${P}-cmake-backends.patch"
	"${FILESDIR}/${P}-spectral-device-copy.patch"
	"${FILESDIR}/${P}-installed-executables.patch"
	"${FILESDIR}/${P}-package-discovery.patch"
)

src_prepare() {
	use cuda && cuda_src_prepare
	cmake_src_prepare
	use python && distutils-r1_src_prepare
}

src_configure() {
	python_setup

	local mycmakeargs=(
		-DBUILD_TESTING=$(usex test)
		-DNUMAGSANS_ENABLE_CPU=ON
		-DNUMAGSANS_ENABLE_CUDA=$(usex cuda)
		-DNUMAGSANS_ENABLE_HDF5=$(usex hdf5)
		-DPython3_EXECUTABLE="${PYTHON}"
	)

	if use cuda; then
		mycmakeargs+=( -DCMAKE_CUDA_FLAGS="${NVCCFLAGS}" )
		if [[ -n ${CUDAARCHS} ]]; then
			mycmakeargs+=( -DCMAKE_CUDA_ARCHITECTURES="${CUDAARCHS}" )
		fi
		cuda_add_sandbox
		addpredict /dev/char/
	fi

	cmake_src_configure
	use python && distutils-r1_src_configure
}

src_compile() {
	cmake_src_compile
	use python && distutils-r1_src_compile
}

src_test() {
	cmake_src_test

	if use cuda; then
		local output
		output=$("${BUILD_DIR}/NuMagSANS" 2>&1) &&
			die "NuMagSANS accepted a missing input file"
		[[ ${output} == "Usage: NuMagSANS <input-file>" ]] ||
			die "unexpected usage output: ${output}"
	fi

	use python && distutils-r1_src_test
}

python_test() {
	epytest tests/python
}

src_install() {
	use cuda && dobin "${BUILD_DIR}/NuMagSANS"
	dobin "${BUILD_DIR}/cpu/NuMagSANS_CPU"
	# distutils-r1_src_install installs the documentation itself.
	if use python; then
		distutils-r1_src_install
	else
		einstalldocs
	fi

	docompress -x /usr/share/doc/${PF}/examples
	docinto examples
	dodoc src/NuMagSANSInputTemplate.conf
	dodoc -r examples/.
}

pkg_postinst() {
	use python && optfeature "3D plots of magnetization and crystal models" dev-python/pyvista
}
