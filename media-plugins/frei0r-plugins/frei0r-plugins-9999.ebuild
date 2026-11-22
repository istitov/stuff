# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI="8"

inherit cmake git-r3

DESCRIPTION="A minimalistic plugin API for video effects"
HOMEPAGE="https://dyne.org/software/frei0r/"
EGIT_REPO_URI="https://github.com/dyne/frei0r.git"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS=""
IUSE="doc"

RDEPEND="x11-libs/cairo
	kernel_linux? ( media-libs/libglvnd )
	>=media-libs/gavl-1.2.0"
DEPEND="${RDEPEND}"
BDEPEND="virtual/pkgconfig
	doc? ( app-text/doxygen[dot] )"

DOCS=( AUTHORS.md ChangeLog README.md )

src_prepare() {
	default
	local f=CMakeLists.txt

	sed -i \
		-e '/set(CMAKE_C_FLAGS/d' \
		-e "/LIBDIR.*frei0r-1/s:lib:$(get_libdir):" \
		${f} || die

	# Preserve user CFLAGS (bug #418243).
	sed -i \
		-e '/set.*CMAKE_C_FLAGS/s:"): ${CMAKE_C_FLAGS}&:' \
		src/filter/*/${f} || die
	cmake_src_prepare
}

src_configure() {
	 local mycmakeargs=(
		-DWITHOUT_GAVL=OFF
		-DWITHOUT_OPENCV=ON
	 )
	cmake_src_configure
}

src_compile() {
	cmake_src_compile

	if use doc; then
		doxygen docs/Doxyfile || die
	fi
}

src_install() {
	cmake_src_install

	if use doc; then
		docinto html
		dodoc -r docs/public/codedoc/html/.
	fi
}
