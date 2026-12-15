# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

WX_GTK_VER="3.2-gtk3"
MY_PN="OrcaSlicer"

inherit check-reqs cmake multiprocessing wxwidgets xdg

# Ignore old CMake declarations in the unused deps superbuild; the configured
# top-level project requires 3.13 and sets its own CMake 4 policy floor.
CMAKE_QA_COMPAT_SKIP=1

DESCRIPTION="Open-source 3D printer slicer (PrusaSlicer/Bambu Studio fork)"
HOMEPAGE="https://www.orcaslicer.com/
	https://github.com/OrcaSlicer/OrcaSlicer"
SRC_URI="https://github.com/OrcaSlicer/OrcaSlicer/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz"

S="${WORKDIR}/${MY_PN}-${PV}"

LICENSE="AGPL-3 Apache-2.0 Boost-1.0 GPL-2 LGPL-2.1+ LGPL-3 MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="test"

RESTRICT="!test? ( test )"

PATCHES=(
	"${FILESDIR}/${P}-boost-1.90.patch"
	"${FILESDIR}/${P}-boost-process-v1.patch"
	"${FILESDIR}/${P}-boost-asio-fs.patch"
	"${FILESDIR}/${P}-cgal-6.patch"
	# CGAL 6.2 no longer includes border.h transitively.
	"${FILESDIR}/${PN}-2.3.2-cgal-6.2-border.patch"
	"${FILESDIR}/${P}-link-webkit2gtk.patch"
	"${FILESDIR}/${P}-occt-7.8-tkdestep.patch"
	"${FILESDIR}/${P}-opencv-no-world.patch"
	"${FILESDIR}/${P}-wx-set-values-ambig.patch"
	# System wxGTK enables assertions unlike upstream's bundled build; suppress
	# the modal assertion dialog that otherwise wedges startup.
	"${FILESDIR}/${P}-wx-noop-assert-handler.patch"
	# wx 3.2's GstPlayer lacks audio-sink; guard it to avoid a GLib critical.
	"${FILESDIR}/${P}-mediactrl-audio-sink-guard.patch"
	# Don't link the Wayland libraries; nothing in OrcaSlicer uses them.
	"${FILESDIR}/${PN}-2.4.1-no-wayland-link.patch"
	"${FILESDIR}/${PN}-2.4.0-clipper2-static.patch"
	# Without libspnav[static-libs], 3D-mouse support was silently left out.
	"${FILESDIR}/${PN}-2.4.2-spnav-shared.patch"
)

# 3D-mouse support links libspnav, the shared library unless
# libspnav[static-libs] is set. verified 2026-11-28
# CGAL patches need >=6.0 for the AABB_traits_3 rename. verified 2026-09-17
# 2.4.2 needed a patch for headers and typedefs OCCT 8 removed; this
# version is assumed to share that code; it was not built against 8.
# 2026-11-07
RDEPEND="
	app-crypt/libsecret
	dev-cpp/eigen:3
	dev-cpp/nlohmann_json:=
	dev-cpp/tbb:=
	>=dev-libs/boost-1.83.0:=[nls]
	dev-libs/cereal
	dev-libs/expat
	dev-libs/glib:2
	dev-libs/gmp:=
	dev-libs/libmspack
	dev-libs/libspnav
	dev-libs/mpfr:=
	dev-libs/openssl:=
	media-gfx/libbgcode
	media-gfx/openvdb:=
	media-libs/draco:=
	media-libs/fontconfig
	media-libs/freetype:2
	media-libs/glew:0=
	media-libs/glfw
	media-libs/gst-plugins-base:1.0
	media-libs/gstreamer:1.0
	media-libs/libjpeg-turbo:=
	media-libs/libnoise
	media-libs/libpng:0=
	media-libs/nanosvg:=
	media-libs/qhull:=
	media-libs/opencv:=
	net-libs/webkit-gtk:4.1
	net-misc/curl[adns]
	sci-libs/libigl
	sci-libs/nlopt
	<sci-libs/opencascade-8:=
	>=sci-mathematics/cgal-6.0:=
	sys-apps/dbus
	virtual/opengl
	virtual/zlib:=
	x11-libs/gtk+:3
	x11-libs/wxGTK:${WX_GTK_VER}=[X,curl,gstreamer,keyring,opengl,webkit]
"
DEPEND="${RDEPEND}
	media-libs/qhull[static-libs]
"
BDEPEND="
	sys-devel/gettext
	virtual/pkgconfig
"

pkg_pretend() {
	if [[ ${MERGE_TYPE} != binary ]]; then
		# CGAL/Eigen translation units use 4-5 GiB each; scale with MAKEOPTS to
		# reject likely OOM builds before compilation.
		local jobs
		jobs=$(makeopts_jobs)
		local CHECKREQS_DISK_BUILD="12G"
		local CHECKREQS_MEMORY="$((jobs * 4 + 2))G"
		check-reqs_pkg_pretend
		if (( jobs > 4 )); then
			ewarn "MAKEOPTS=\"-j${jobs}\" will instantiate many heavy CGAL/Eigen"
			ewarn "translation units in parallel. If cc1plus gets OOM-killed,"
			ewarn "drop to -j4 via /etc/portage/env/${CATEGORY}/${PN}."
		fi
	fi
}

pkg_setup() {
	if [[ ${MERGE_TYPE} != binary ]]; then
		local jobs
		jobs=$(makeopts_jobs)
		local CHECKREQS_DISK_BUILD="12G"
		local CHECKREQS_MEMORY="$((jobs * 4 + 2))G"
		check-reqs_pkg_setup
	fi
}

src_prepare() {
	# Replace the build-script date placeholder with a stable overlay tag.
	sed -i -e "s/+UNKNOWN/_Gentoo/" version.inc || die

	cmake_src_prepare
}

src_configure() {
	CMAKE_BUILD_TYPE="Release"

	setup-wxwidgets

	local mycmakeargs=(
		-DBUILD_TESTS=$(usex test)
		-DORCA_TOOLS=ON
		-DSLIC3R_FHS=ON
		-DSLIC3R_GTK=3
		-DSLIC3R_GUI=ON
		-DSLIC3R_PCH=OFF
		-DSLIC3R_STATIC=OFF
		-DOPENVDB_FIND_MODULE_PATH="/usr/$(get_libdir)/cmake/OpenVDB"
		-Wno-dev
	)

	cmake_src_configure
}

src_install() {
	cmake_src_install

	# Relocate upstream's FHS-violating /usr/LICENSE.txt.
	if [[ -f ${ED}/usr/LICENSE.txt ]]; then
		dodir /usr/share/doc/${PF}
		mv "${ED}/usr/LICENSE.txt" "${ED}/usr/share/doc/${PF}/LICENSE.txt" || die
	fi
}
