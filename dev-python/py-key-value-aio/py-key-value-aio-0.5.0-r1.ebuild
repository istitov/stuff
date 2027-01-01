# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=uv-build
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Async key-value storage with pluggable backends"
HOMEPAGE="https://pypi.org/project/py-key-value-aio/"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/beartype-0.20.0[${PYTHON_USEDEP}]
	$(python_gen_cond_dep '>=dev-python/beartype-0.23.0[${PYTHON_USEDEP}]' python3_15)
	>=dev-python/typing-extensions-4.15.0[${PYTHON_USEDEP}]
	>=dev-python/cachetools-5.0.0[${PYTHON_USEDEP}]
	>=dev-python/aiofile-3.12.3[${PYTHON_USEDEP}]
	>=dev-python/anyio-4.4.0[${PYTHON_USEDEP}]
	>=dev-python/keyring-25.6.0[${PYTHON_USEDEP}]
"
# Upstream caps uv_build <0.12; distutils-r1 calls the backend directly and
# does not enforce it, and ::gentoo caps no uv-build consumer. Builds with
# uv-build 0.13.4. verified 2026-10-22
BDEPEND="
	>=dev-python/uv-build-0.11.4[${PYTHON_USEDEP}]
"

# Tests require optional backends and development dependencies.
RESTRICT="test"
