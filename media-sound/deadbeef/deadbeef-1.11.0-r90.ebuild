# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit flag-o-matic meson plocale toolchain-funcs xdg

DESCRIPTION="DeaDBeeF is a modular audio player similar to foobar2000"
HOMEPAGE="https://deadbeef.sourceforge.io/"
SRC_URI="https://sourceforge.net/projects/deadbeef/files/Builds/${PV}/linux/deadbeef-${PV}.tar.bz2/download
	-> ${P}.tar.bz2"

LICENSE="
	GPL-2
	LGPL-2.1
	MIT
	ZLIB
	deadbeef_plugins_musepack? ( BSD )
	deadbeef_plugins_wavpack? ( BSD )
"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~riscv ~x86"
IUSE="
	deadbeef_plugins_aac deadbeef_plugins_adplug deadbeef_plugins_alac
	deadbeef_plugins_alsa deadbeef_plugins_ape +deadbeef_plugins_artwork
	deadbeef_plugins_cdda deadbeef_plugins_converter +deadbeef_plugins_curl
	deadbeef_plugins_dts deadbeef_plugins_dumb deadbeef_plugins_ffmpeg
	deadbeef_plugins_flac deadbeef_plugins_gme deadbeef_plugins_gtk2
	+deadbeef_plugins_gtk3 +deadbeef_plugins_hotkeys deadbeef_plugins_lastfm
	deadbeef_plugins_libretro deadbeef_plugins_libsamplerate
	+deadbeef_plugins_lyrics +deadbeef_plugins_m3u +deadbeef_plugins_medialib
	deadbeef_plugins_mms deadbeef_plugins_mono2stereo deadbeef_plugins_mp3
	+deadbeef_plugins_mpris deadbeef_plugins_musepack deadbeef_plugins_notify
	+deadbeef_plugins_nullout deadbeef_plugins_opus deadbeef_plugins_oss
	deadbeef_plugins_pipewire +deadbeef_plugins_playlist-browser
	deadbeef_plugins_psf deadbeef_plugins_pulseaudio
	+deadbeef_plugins_replaygain deadbeef_plugins_sc68 deadbeef_plugins_shellexec
	deadbeef_plugins_shorten deadbeef_plugins_sid deadbeef_plugins_sndfile
	deadbeef_plugins_soundtouch +deadbeef_plugins_supereq deadbeef_plugins_tta
	deadbeef_plugins_vorbis deadbeef_plugins_vtx deadbeef_plugins_wavpack
	deadbeef_plugins_wildmidi deadbeef_plugins_wma deadbeef_plugins_zip nls test
"

REQUIRED_USE="
	|| ( deadbeef_plugins_alsa deadbeef_plugins_nullout deadbeef_plugins_oss
		deadbeef_plugins_pipewire deadbeef_plugins_pulseaudio )
	deadbeef_plugins_converter? (
		|| ( deadbeef_plugins_gtk2 deadbeef_plugins_gtk3 )
	)
	deadbeef_plugins_lastfm? ( deadbeef_plugins_curl )
	deadbeef_plugins_lyrics? (
		|| ( deadbeef_plugins_gtk2 deadbeef_plugins_gtk3 )
	)
	deadbeef_plugins_playlist-browser? (
		|| ( deadbeef_plugins_gtk2 deadbeef_plugins_gtk3 )
	)
"

RESTRICT="!test? ( test )"

COMMON_DEPEND="
	dev-libs/glib:2
	dev-libs/jansson:=
	dev-libs/libdispatch
	virtual/zlib:=
	deadbeef_plugins_aac? ( media-libs/faad2 )
	deadbeef_plugins_alsa? ( media-libs/alsa-lib )
	deadbeef_plugins_cdda? (
		dev-libs/libcdio:=
		media-libs/libcddb
		media-sound/cdparanoia
	)
	deadbeef_plugins_ffmpeg? ( media-video/ffmpeg:= )
	deadbeef_plugins_flac? (
		media-libs/flac:=
		media-libs/libogg
	)
	deadbeef_plugins_curl? ( net-misc/curl )
	deadbeef_plugins_gtk2? ( x11-libs/gtk+:2 )
	deadbeef_plugins_gtk3? (
		>=app-accessibility/at-spi2-core-2.46.0
		media-libs/harfbuzz:=
		x11-libs/cairo
		x11-libs/gdk-pixbuf:2
		x11-libs/gtk+:3
		x11-libs/pango
	)
	deadbeef_plugins_libsamplerate? ( media-libs/libsamplerate )
	deadbeef_plugins_mp3? ( media-sound/mpg123-base )
	deadbeef_plugins_notify? (
		sys-apps/dbus
		x11-libs/gdk-pixbuf:2
	)
	deadbeef_plugins_opus? (
		media-libs/libogg
		media-libs/opusfile
	)
	deadbeef_plugins_oss? ( virtual/os-headers )
	deadbeef_plugins_pipewire? ( media-video/pipewire:= )
	deadbeef_plugins_pulseaudio? ( media-libs/libpulse )
	deadbeef_plugins_sndfile? ( media-libs/libsndfile )
	deadbeef_plugins_vorbis? (
		media-libs/libogg
		media-libs/libvorbis
	)
	deadbeef_plugins_wavpack? ( media-sound/wavpack )
	deadbeef_plugins_zip? ( >=dev-libs/libzip-1.5.2:= )
"

DEPEND="
	${COMMON_DEPEND}
	deadbeef_plugins_gtk2? ( x11-libs/libX11 )
	deadbeef_plugins_gtk3? ( x11-libs/libX11 )
	test? (
		>=dev-libs/libzip-1.5.2
		media-libs/libmad
		media-sound/mpg123-base
		net-misc/curl
	)
"
RDEPEND="
	${COMMON_DEPEND}
	deadbeef_plugins_wildmidi? ( media-sound/timidity-freepats )
"
BDEPEND="
	llvm-core/clang
	llvm-core/llvm
	virtual/pkgconfig
	deadbeef_plugins_ape? (
		amd64? ( dev-lang/nasm )
		x86? ( dev-lang/nasm )
	)
	nls? ( sys-devel/gettext )
"

src_prepare() {
	default

	# Keep the compiled-in help path in sync with the installed documents.
	sed -i "/^ddb_docdir =/s/'deadbeef'/'${PF}'/" meson.build || die
	# GTK hardcodes -Werror even with Meson's werror option disabled.
	sed -i "s/'-Werror', //" plugins/gtkui/meson.build || die

	if use nls; then
		local PLOCALES
		PLOCALES=$(<po/LINGUAS) || die
		plocale_get_locales > po/LINGUAS || die
		# libtinytext is in the system library directory.
		sed -i "s/install_rpath: tinytext_[a-z]*_rpath/install_rpath: ''/" \
			src/meson.build plugins/{converter,gtkui,lyrics,notify,pltbrowser,shellexecui,wildmidi}/meson.build || die
	fi
}

src_configure() {
	if ! tc-is-clang; then
		AR=llvm-ar
		CC=${CHOST}-clang
		CXX=${CHOST}-clang++
		NM=llvm-nm
		RANLIB=llvm-ranlib

		strip-unsupported-flags
	fi

	tc-export CC CXX LD AR NM OBJDUMP RANLIB PKG_CONFIG

	local artwork_network=disabled
	use deadbeef_plugins_artwork && use deadbeef_plugins_curl && artwork_network=enabled

	local shellexecui=disabled
	if use deadbeef_plugins_shellexec && { use deadbeef_plugins_gtk2 || use deadbeef_plugins_gtk3; }; then
		shellexecui=enabled
	fi

	local emesonargs=(
		-Dauto_features=disabled
		-Dartwork_network="${artwork_network}"
		$(meson_use nls)
		$(meson_feature test tests)
		$(meson_feature deadbeef_plugins_aac aac)
		$(meson_feature deadbeef_plugins_adplug adplug)
		$(meson_feature deadbeef_plugins_alac alac)
		$(meson_feature deadbeef_plugins_alsa alsa)
		$(meson_feature deadbeef_plugins_ape ffap)
		$(meson_feature deadbeef_plugins_artwork artwork)
		$(meson_feature deadbeef_plugins_cdda cdda)
		$(meson_feature deadbeef_plugins_cdda cdda_paranoia)
		$(meson_feature deadbeef_plugins_converter converter)
		$(meson_feature deadbeef_plugins_curl vfs_curl)
		$(meson_feature deadbeef_plugins_dts dca)
		$(meson_feature deadbeef_plugins_dumb dumb)
		$(meson_feature deadbeef_plugins_ffmpeg ffmpeg)
		$(meson_feature deadbeef_plugins_flac flac)
		$(meson_feature deadbeef_plugins_gme gme)
		$(meson_feature deadbeef_plugins_gtk2 gtk2)
		$(meson_feature deadbeef_plugins_gtk3 gtk3)
		$(meson_feature deadbeef_plugins_hotkeys hotkeys)
		$(meson_feature deadbeef_plugins_lastfm lfm)
		$(meson_feature deadbeef_plugins_libretro libretro)
		$(meson_feature deadbeef_plugins_libsamplerate src)
		$(meson_feature deadbeef_plugins_lyrics lyrics)
		$(meson_feature deadbeef_plugins_m3u m3u)
		$(meson_feature deadbeef_plugins_medialib medialib)
		$(meson_feature deadbeef_plugins_mms mms)
		$(meson_feature deadbeef_plugins_mono2stereo mono2stereo)
		$(meson_feature deadbeef_plugins_mp3 mp3)
		$(meson_feature deadbeef_plugins_mp3 libmpg123)
		$(meson_feature deadbeef_plugins_mpris mpris)
		$(meson_feature deadbeef_plugins_musepack musepack)
		$(meson_feature deadbeef_plugins_notify notify)
		$(meson_feature deadbeef_plugins_nullout nullout)
		$(meson_feature deadbeef_plugins_opus opus)
		$(meson_feature deadbeef_plugins_oss oss)
		$(meson_feature deadbeef_plugins_pipewire pipewire)
		$(meson_feature deadbeef_plugins_playlist-browser pltbrowser)
		$(meson_feature deadbeef_plugins_psf psf)
		$(meson_feature deadbeef_plugins_pulseaudio pulse)
		$(meson_feature deadbeef_plugins_replaygain rgscanner)
		$(meson_feature deadbeef_plugins_sc68 sc68)
		$(meson_feature deadbeef_plugins_shellexec shellexec)
		-Dshellexecui="${shellexecui}"
		$(meson_feature deadbeef_plugins_shorten shn)
		$(meson_feature deadbeef_plugins_sid sid)
		$(meson_feature deadbeef_plugins_sndfile sndfile)
		$(meson_feature deadbeef_plugins_soundtouch soundtouch)
		$(meson_feature deadbeef_plugins_supereq supereq)
		$(meson_feature deadbeef_plugins_tta tta)
		$(meson_feature deadbeef_plugins_vorbis vorbis)
		$(meson_feature deadbeef_plugins_vtx vtx)
		$(meson_feature deadbeef_plugins_wavpack wavpack)
		$(meson_feature deadbeef_plugins_wildmidi wildmidi)
		$(meson_feature deadbeef_plugins_wma wma)
		$(meson_feature deadbeef_plugins_zip vfs_zip)
	)
	meson_src_configure
}

src_install() {
	meson_install

	# The player cannot read compressed help files.
	docompress -x /usr/share/doc/${PF}
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "Select plugins globally in make.conf with a line like this"
	elog '  DEADBEEF_PLUGINS="alsa artwork curl gtk3 mpris nullout opus"'
	elog "Setting this variable replaces the default plugin selection."
	elog "For per-package selection, use deadbeef_plugins_* flags in package.use."
}
