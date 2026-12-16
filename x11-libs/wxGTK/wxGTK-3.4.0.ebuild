# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# media-gfx/orcaslicer requires wxWidgets >=3.3; ::gentoo ships only 3.2
# (checked 2026-12-13). 3.4 is the stable successor of the 3.3 development
# series. Slot-keyed eselect files permit parallel 3.2/3.3/3.4 installs; the
# overlay wxwidgets.eclass supports 3.4-gtk3. Resync once Gentoo ships 3.4.

inherit edo multilib-minimal flag-o-matic toolchain-funcs

WXRELEASE="$(ver_cut 1-2)-gtk3"

DESCRIPTION="GTK version of wxWidgets, a cross-platform C++ GUI toolkit"
HOMEPAGE="https://wxwidgets.org/"
SRC_URI="
	https://github.com/wxWidgets/wxWidgets/releases/download/v${PV}/wxWidgets-${PV}.tar.bz2
	doc? ( https://github.com/wxWidgets/wxWidgets/releases/download/v${PV}/wxWidgets-${PV}-docs-html.tar.bz2 )"
S="${WORKDIR}/wxWidgets-${PV}"

LICENSE="wxWinLL-3 GPL-2 doc? ( wxWinFDL-3 )"
# 3.4 is a stable branch: WX_CURRENT/WX_AGE in build/bakefiles/version.bkl
# keep the soname at .so.0 across 3.4.x, as ::gentoo's 3.2 uses /3.2.
# verified 2026-12-13
SLOT="${WXRELEASE}/$(ver_cut 1-2)"
KEYWORDS="~amd64 ~arm ~arm64"
IUSE="+X appindicator curl doc debug keyring gstreamer libnotify +lzma opengl pch sdl +spell test tiff wayland webkit webp"
REQUIRED_USE="test? ( tiff ) tiff? ( X ) webp? ( X ) spell? ( X ) keyring? ( X )"
RESTRICT="!test? ( test )"

RDEPEND="
	>=app-eselect/eselect-wxwidgets-20131230
	virtual/zlib:=[${MULTILIB_USEDEP}]
	dev-libs/expat[${MULTILIB_USEDEP}]
	dev-libs/libpcre2[pcre16,pcre32,unicode]
	sdl? ( media-libs/libsdl3[${MULTILIB_USEDEP}] )
	curl? ( net-misc/curl )
	lzma? ( app-arch/xz-utils )
	X? (
		>=app-accessibility/at-spi2-core-2.46.0:2[${MULTILIB_USEDEP}]
		>=dev-libs/glib-2.22:2[${MULTILIB_USEDEP}]
		media-libs/libjpeg-turbo:=[${MULTILIB_USEDEP}]
		media-libs/libpng:0=[${MULTILIB_USEDEP}]
		x11-libs/cairo[${MULTILIB_USEDEP}]
		>=x11-libs/gtk+-3.24.41-r1:3[wayland?,X?,${MULTILIB_USEDEP}]
		x11-libs/gdk-pixbuf:2[${MULTILIB_USEDEP}]
		x11-libs/libSM[${MULTILIB_USEDEP}]
		x11-libs/libX11[${MULTILIB_USEDEP}]
		x11-libs/libXtst
		x11-libs/libXxf86vm[${MULTILIB_USEDEP}]
		x11-libs/libxkbcommon[${MULTILIB_USEDEP}]
		media-libs/fontconfig
		x11-libs/pango[${MULTILIB_USEDEP}]
		appindicator? ( dev-libs/libayatana-appindicator )
		keyring? ( app-crypt/libsecret )
		gstreamer? (
			media-libs/gstreamer:1.0[${MULTILIB_USEDEP}]
			media-libs/gst-plugins-base:1.0[${MULTILIB_USEDEP}]
			media-libs/gst-plugins-bad:1.0[${MULTILIB_USEDEP}]
		)
		libnotify? ( x11-libs/libnotify[${MULTILIB_USEDEP}] )
		opengl? (
			media-libs/libglvnd[${MULTILIB_USEDEP}]
			virtual/opengl[${MULTILIB_USEDEP}]
			wayland? ( dev-libs/wayland )
		)
		spell? ( app-text/gspell:= )
		tiff? ( media-libs/tiff:=[${MULTILIB_USEDEP}] )
		webp? ( media-libs/libwebp:=[${MULTILIB_USEDEP}] )
		webkit? ( net-libs/webkit-gtk:4.1= )
		wayland? ( dev-libs/wayland[${MULTILIB_USEDEP}] )
	)"
DEPEND="${RDEPEND}
	opengl? ( virtual/glu[${MULTILIB_USEDEP}] )
	X? (
		x11-base/xorg-proto
		wayland? ( dev-libs/wayland-protocols )
	)"
BDEPEND="
	>=app-eselect/eselect-wxwidgets-20131230
	virtual/pkgconfig
	X? ( wayland? ( dev-util/wayland-scanner ) )"

# Configure probes gst-plugins-base without linking it; retain the dependency.
# Wayland is an automagic GLCanvas header dep and does not replace X for GUI builds.
# The GTK accessibility code calls ATK itself since 3.3.4; at-spi2-core ships it.
# libxkbcommon translates key codes and is linked whenever configure finds it,
# with no switch; gtk+:3 pulls it in only with USE=wayland. verified 2026-12-13
# --with-wayland generates protocol code with wayland-scanner from
# wayland-protocols (xdg-shell, viewporter, session management, toplevel
# drag) and silently drops those features if either is missing.
# verified 2026-12-13

# wxWidgets 3.4 has native test and Wayland configure switches, superseding
# Gentoo's 3.2 patches, and searches /lib64 before /lib in the
# DynamicLibrary test. The retained patches apply with fuzz=0.
# verified 2026-12-13
PATCHES=(
	"${FILESDIR}/${PN}-3.2.5-dont-break-flags.patch"
	"${FILESDIR}/${PN}-3.3.3-lzma-eof.patch"
)

multilib_src_configure() {
	# LTO conflicts with -fno-semantic-interposition (bug #952961).
	tc-is-lto && filter-flags -fno-semantic-interposition

	# Permit version scripts to reference absent symbols (bug #915154).
	append-ldflags $(test-flags-CCLD -Wl,--undefined-version)

	local myeconfargs=(
		--with-zlib=sys
		--with-expat=sys
		--enable-compat30
		--enable-xrc
		# Configure takes SDL 3 when it is installed and falls back to SDL 2
		# otherwise; the dependency makes that SDL 3 everywhere.
		$(use_with sdl)
		# Configure would otherwise use media-libs/nanosvg when installed.
		# The bundled copy is wxWidgets' own fork, which adds CSS classes and
		# paint order to the SVG parser. verified 2026-12-13
		--with-nanosvg=builtin
		$(use_with lzma liblzma)
		# Pin the current curl default.
		$(use_enable curl webrequest)

		# PCH is unstable and disabled where possible. bug #504204
		$(use_enable pch precomp-headers)

		# Avoid a hard-coded wx-config libdir prefix.
		--libdir='${prefix}'/$(get_libdir)

		# The libraries would otherwise get a RUNPATH into the build tree,
		# left for Portage to strip from the image. src_test names the path.
		--disable-rpath
	)

	# Build the EGL backend next to GLX, as upstream does: wxGLCanvas needs it
	# under Wayland and prefers it under X11 too, unless the application
	# calls wxGLCanvas::PreferGLX() or wx_opengl_egl=0 is set. The EGL 1.4
	# support of wxWidgets#22325 is in 3.4.0. verified 2026-12-13
	myeconfargs+=( $(use_enable opengl glcanvasegl) )

	# debug=max enables costly level-2 assertions; no separate debug libs exist.
	use debug && myeconfargs+=( --enable-debug=max )

	# graphics_ctx is required by webkit/editra; disable gnomevfs per bug #203389.
	use X && myeconfargs+=(
		--enable-graphics_ctx
		--with-gtkprint
		--enable-gui
		--with-gtk=3
		--with-libpng=sys
		--with-libjpeg=sys

		# PCRE2 is an unconditional dependency.
		--with-regex=sys
		--without-gnomevfs
		$(use_enable gstreamer mediactrl)
		$(multilib_native_use_enable webkit webview)
		$(use_with libnotify)
		# wxTaskBarIcon needs it under Wayland; it has no multilib build.
		$(multilib_native_use_with appindicator)
		$(use_with opengl)
		$(use_with tiff libtiff sys)
		# Avoid WebP autodetection and bundled fallback; USE guarantees the sys lib.
		$(use_with webp libwebp sys)
		$(use_enable keyring secretstore)
		$(use_enable spell spellcheck)
		$(use_enable test tests)

		# Native since 3.3; replaces the old cppflag and control patch.
		$(use_with wayland)
	)

	! use X && myeconfargs+=( --disable-gui )

	# Keep build-host paths out of installed config across merged/split usr. bug #927920
	export ac_cv_path_SED="sed"
	export ac_cv_path_EGREP="grep -E"
	export ac_cv_path_EGREP_TRADITIONAL="grep -E"
	export ac_cv_path_FGREP="grep -F"
	export ac_cv_path_GREP="grep"
	export ac_cv_path_lt_DD="dd"

	ECONF_SOURCE="${S}" econf "${myeconfargs[@]}"

	# Configure drops to GLX alone when it cannot find egl.pc; fail instead.
	if use opengl && use X; then
		grep -q '^#define wxHAS_EGL 1' lib/wx/include/*/wx/setup.h ||
			die "configure did not enable the EGL backend"
	fi
}

multilib_src_test() {
	pushd tests >/dev/null || die

	emake
	# Run the reliable non-network subset; GUI tests still need Xvfb.
	local -x LD_LIBRARY_PATH="${BUILD_DIR}/lib${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}"
	edo ./test '~[.]~[net]'

	popd >/dev/null || die
}

multilib_src_install_all() {
	cd docs || die
	dodoc changes.txt readme.txt
	newdoc base/readme.txt base_readme.txt
	newdoc gtk/readme.txt gtk_readme.txt

	use doc && HTML_DOCS=( "${WORKDIR}"/wxWidgets-${PV}-docs-html/. )
	einstalldocs

	# Eselect owns the unversioned links.
	rm "${ED}"/usr/bin/wx-config || die
	rm "${ED}"/usr/bin/wxrc || die
	# Slot-key the aclocal macro and bakefile presets so they do not collide
	# with eselect's 3.2 file or the 3.3 slot's copies.
	local key=$(ver_cut 1)$(ver_cut 2)
	mv "${ED}"/usr/share/aclocal/wxwin.m4 \
		"${ED}"/usr/share/aclocal/wxwin${key}-gtk3.m4 || die

	pushd "${ED}"/usr/share/bakefile/presets >/dev/null || die
	local f
	for f in wx*; do
		mv "${f}" "${f/wx/wx${key}gtk3}" || die
	done
	popd >/dev/null || die
}

pkg_postinst() {
	has_version -b app-eselect/eselect-wxwidgets \
		&& eselect wxwidgets update
}

pkg_postrm() {
	has_version -b app-eselect/eselect-wxwidgets \
		&& eselect wxwidgets update
}
