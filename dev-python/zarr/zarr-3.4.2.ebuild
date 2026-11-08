# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=hatchling

inherit distutils-r1 pypi

DESCRIPTION="An implementation of chunked, compressed, N-dimensional arrays for Python"
HOMEPAGE="https://github.com/zarr-developers/zarr-python"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="MIT"
SLOT="0"
# msgspec, a hard dependency of zarr 3.4, carries no x86 keyword.
# verified 2026-11-09
KEYWORDS="~amd64 ~arm64"

# Upstream wants numcodecs >=0.16.6,!=0.17.0 (GHSA-jqc8-qjfv-5m6r); no 0.16.6
# exists, so 0.17.1 is the first fixed release.
RDEPEND="
	>=dev-python/donfig-0.8[${PYTHON_USEDEP}]
	>=dev-python/google-crc32c-1.5[${PYTHON_USEDEP}]
	>=dev-python/msgspec-0.19[${PYTHON_USEDEP}]
	>=dev-python/numcodecs-0.17.1[${PYTHON_USEDEP}]
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	>=dev-python/packaging-22.0[${PYTHON_USEDEP}]
	>=dev-python/typing-extensions-4.14[${PYTHON_USEDEP}]
"
DEPEND="${RDEPEND}"
# The version comes from hatch's "vcs" source, a hatch-vcs plugin.
BDEPEND="
	dev-python/hatch-vcs[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-9[${PYTHON_USEDEP}]
	>=dev-python/hatchling-1.29.0[${PYTHON_USEDEP}]
"
