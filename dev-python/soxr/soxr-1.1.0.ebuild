# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..14} )

inherit cmake distutils-r1 pypi

DESCRIPTION="High-quality audio resampling with the SoX Resampler library"
HOMEPAGE="https://github.com/dofuuz/python-soxr https://python-soxr.readthedocs.io/"

LICENSE="LGPL-2.1+"
SLOT="0"
KEYWORDS="~amd64"

DEPEND="media-libs/soxr:="
RDEPEND="
	${DEPEND}
	dev-python/numpy[${PYTHON_USEDEP}]
"
# 1.1.0 caps nanobind below 3; it builds against 3.1.0 unchanged and its
# tests pass, and 1.2.0 allows <4, so take that bound. verified 2026-12-21
BDEPEND="
	>=dev-python/scikit-build-core-0.11[${PYTHON_USEDEP}]
	>=dev-python/nanobind-2[${PYTHON_USEDEP}]
	<dev-python/nanobind-4[${PYTHON_USEDEP}]
	>=dev-python/setuptools-45[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-6.2[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	cmake_src_prepare
	distutils-r1_src_prepare
	rm -r libsoxr || die
}

python_configure_all() {
	DISTUTILS_ARGS=(
		-DUSE_SYSTEM_LIBSOXR=ON
		-DNB_USE_SUBMODULE_DEPS=OFF
	)
}
