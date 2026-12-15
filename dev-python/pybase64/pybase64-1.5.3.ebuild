# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=scikit-build-core
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Fast base64 encoding/decoding for Python (libbase64 wrapper)"
HOMEPAGE="
	https://github.com/mayeut/pybase64
	https://pybase64.readthedocs.io/
	https://pypi.org/project/pybase64/
"

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# Build the bundled libbase64 with CMake; no system library is used.
BDEPEND="
	>=dev-build/cmake-3.15
"

python_install() {
	# Upstream's pyproject retries a failed CMake build without CMake
	# (if.failed -> wheel.cmake = false), which yields a wheel with no
	# extension and only the slow pure-Python fallback. verified 2026-12-15
	local ext=( "${BUILD_DIR}"/install$(python_get_sitedir)/pybase64/_pybase64*.so )
	[[ -f ${ext[0]} ]] || die "the _pybase64 extension was not built"
	distutils-r1_python_install
}
