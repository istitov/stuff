# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="Pythonic bindings for FFmpeg's libraries"
HOMEPAGE="https://github.com/PyAV-Org/PyAV https://pypi.org/project/av/"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

RDEPEND="media-video/ffmpeg:="
DEPEND="${RDEPEND}"
# Keep a release compatible with Cython 3.2 for CUDA consumers.
# FFmpeg 9 needs the CUDA type declarations backported from PyAV 19.
BDEPEND="
	>=dev-python/cython-3.1.0[${PYTHON_USEDEP}]
	<dev-python/cython-4[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77[${PYTHON_USEDEP}]
	virtual/pkgconfig
	test? (
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${FILESDIR}"/${PN}-18.1.0-ffmpeg9-cuda-types.patch
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# Keep frame and format tests local. These cases download FFmpeg FATE
	# samples at runtime. Verified 2027-01-01.
	local EPYTEST_DESELECT=(
		tests/test_audiofifo.py::TestAudioFifo::test_data
		tests/test_videoframe.py::test_frame_duration_matches_packet
		tests/test_videoframe.py::test_interpolation
	)

	# Avoid importing the unbuilt av/ package in the source directory.
	cp -r tests "${BUILD_DIR}/" || die
	cd "${BUILD_DIR}" || die
	epytest tests/test_audio{fifo,format,frame,layout,resampler}.py \
		tests/test_video{format,frame}.py
}
