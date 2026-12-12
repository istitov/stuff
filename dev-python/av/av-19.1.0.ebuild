# Copyright 1999-2026 Gentoo Authors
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

# Test configuration exits during collection.
RESTRICT="test"

RDEPEND="media-video/ffmpeg:="
DEPEND="${RDEPEND}"
BDEPEND="
	>=dev-python/cython-3.3.0[${PYTHON_USEDEP}]
	<dev-python/cython-4[${PYTHON_USEDEP}]
	>=dev-python/setuptools-78[${PYTHON_USEDEP}]
	virtual/pkgconfig
"

src_prepare() {
	default

	# Cython takes a directory as a package only when it holds an
	# __init__.pxd, and the sdist ships those under av/ but not under
	# generated/. distutils-r1 sets CYTHON_FORCE_REGEN, so the cimports
	# in generated/ then fall through to another av on the path, such as
	# an installed 19.0.2, and miss the new names. verified 2026-12-12
	pushd av >/dev/null || die
	find . -name __init__.pxd -exec cp --parents {} ../generated/av/ \; || die
	popd >/dev/null || die

	# A non-debug build adds -Wl,--strip-all and -flto (and -Os when CFLAGS
	# has no -O). Leave flags and stripping to the toolchain settings.
	# verified 2026-12-12
	sed -i 's/^        if self\.debug:$/        if True:/' setup.py || die
	grep -q '^        if True:$' setup.py || die "size_flags guard not found"
}
