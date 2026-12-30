# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake-multilib git-r3

DESCRIPTION="A minimalistic plugin API for video effects"
HOMEPAGE="https://dyne.org/software/frei0r/"
EGIT_REPO_URI="https://github.com/dyne/frei0r.git"

LICENSE="GPL-2"
SLOT="0"
IUSE="doc facedetect +scale0tilt test"
RESTRICT="!test? ( test )"

RDEPEND="
	x11-libs/cairo[${MULTILIB_USEDEP}]
	kernel_linux? ( media-libs/libglvnd[${MULTILIB_USEDEP}] )
	facedetect? (
		>=media-libs/opencv-4:=[contrib,contribdnn,features(+),features2d(+),ffmpeg,${MULTILIB_USEDEP}]
	)
	scale0tilt? ( >=media-libs/gavl-1.2.0[${MULTILIB_USEDEP}] )
"
DEPEND="${RDEPEND}"
BDEPEND="
	virtual/pkgconfig
	doc? ( app-text/doxygen[dot] )
"

DOCS=( AUTHORS.md ChangeLog README.md )

src_prepare() {
	cmake_src_prepare

	if use facedetect; then
		# Gentoo installs the Haar cascades under a versioned directory.
		local major=4
		has_version -d '>=media-libs/opencv-5' && major=5
		sed -i "s|/usr/share/opencv/|${EPREFIX}/usr/share/opencv${major}/|g" \
			src/filter/{facebl0r/facebl0r,facedetect/facedetect}.cpp || die
	fi
}

src_configure() {
	local mycmakeargs=(
		-DBUILD_TESTING=$(usex test)
		-DWITHOUT_GAVL=$(usex !scale0tilt)
		-DWITHOUT_OPENCV=$(usex !facedetect)
	)
	cmake-multilib_src_configure
}

src_compile() {
	cmake-multilib_src_compile

	if use doc; then
		doxygen docs/Doxyfile || die
	fi
}

multilib_src_install_all() {
	einstalldocs
	if use doc; then
		docinto html
		dodoc -r docs/public/codedoc/html/.
	fi
}
