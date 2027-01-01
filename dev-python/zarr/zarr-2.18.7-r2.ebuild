# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="An implementation of chunked, compressed, N-dimensional arrays for Python"
HOMEPAGE="https://github.com/zarr-developers/zarr-python"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

# Upstream accepts numcodecs >=0.10.0; 0.15.2 is the first release below
# 0.16 that refuses to decode pickled data by default (GHSA-jqc8-qjfv-5m6r),
# which zarr-python's GHSA-6vgp-j5w5-j5cw names as the fix for zarr 2.
# The floor also covers upstream's 0.14.0/0.14.1 exclusions.
# verified 2026-12-26
RDEPEND="
	dev-python/asciitree[${PYTHON_USEDEP}]
	dev-python/fasteners[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.24[${PYTHON_USEDEP}]
	>=dev-python/numcodecs-0.15.2[${PYTHON_USEDEP}]
	<dev-python/numcodecs-0.16[${PYTHON_USEDEP}]
"
# The version comes from setuptools-scm.
BDEPEND="
	>=dev-python/setuptools-64[${PYTHON_USEDEP}]
	>dev-python/setuptools-scm-8-r0[${PYTHON_USEDEP}]
"
