# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

COMMIT=152868224df441cf7250c63b6e0545bb99f16c5d
DESCRIPTION="CUDA target for Numba using NVIDIA's CUDA Python bindings"
HOMEPAGE="https://nvidia.github.io/numba-cuda/ https://github.com/NVIDIA/numba-cuda"
SRC_URI="https://github.com/NVIDIA/numba-cuda/archive/${COMMIT}.tar.gz -> ${P}-${COMMIT:0:12}.gh.tar.gz"
S="${WORKDIR}/${PN}-${COMMIT}"

LICENSE="Apache-2.0 BSD BSD-2 MIT PSF-2"
SLOT="0"
KEYWORDS="~amd64"
# The upstream suite requires a CUDA-capable device and compiled GPU fixtures.
RESTRICT="test"

RDEPEND="
	>=dev-python/numba-0.60.0[${PYTHON_USEDEP}]
	>=dev-python/cuda-bindings-12.9.1[${PYTHON_USEDEP}]
	<dev-python/cuda-bindings-14[${PYTHON_USEDEP}]
	>=dev-python/cuda-core-0.5.1[${PYTHON_USEDEP}]
	<dev-python/cuda-core-2[${PYTHON_USEDEP}]
	>=dev-python/cuda-pathfinder-1.4.0[${PYTHON_USEDEP}]
	<dev-python/cuda-pathfinder-2[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	>=dev-util/nvidia-cuda-toolkit-12
	<dev-util/nvidia-cuda-toolkit-14
"
DEPEND="dev-python/numpy[${PYTHON_USEDEP}]"
BDEPEND="
	${DEPEND}
	dev-python/wheel[${PYTHON_USEDEP}]
"

PATCHES=(
	"${FILESDIR}/${P}-numpy-row-stack.patch"
	"${FILESDIR}/${P}-numpy-nat-unit.patch"
	"${FILESDIR}/${P}-opaque-ipc-handle.patch"
	"${FILESDIR}/${P}-cpu-cache-stamps.patch"
	"${FILESDIR}/${P}-numpy-test-fixtures.patch"
	"${FILESDIR}/${P}-system-ctk-from-nvrtc.patch"
)

pkg_postinst() {
	elog "This package supplies numba.cuda through an upstream Python import redirector."
	elog "It replaces Numba's built-in CUDA target for enabled Python implementations."
}
