# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

inherit toolchain-funcs

MY_PV=${PV//./-}
VGMSTREAM_COMMIT="301d49bdd492aaa326e6411710ba7270c36795a9"

DESCRIPTION="A DeaDBeeF plugin for playing streaming video game music using vgmstream"
HOMEPAGE="https://github.com/jchv/deadbeef-vgmstream"
SRC_URI="
	https://github.com/jchv/deadbeef-vgmstream/archive/refs/tags/${MY_PV}.tar.gz
		-> ${P}.tar.gz
	https://github.com/vgmstream/vgmstream/archive/${VGMSTREAM_COMMIT}.tar.gz
		-> ${P}-vgmstream.tar.gz
"
S="${WORKDIR}/deadbeef-vgmstream-${MY_PV}"

LICENSE="ISC"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

DEPEND_COMMON="
	media-sound/deadbeef
	media-libs/libvorbis
	media-sound/mpg123
	media-video/ffmpeg:=
"

RDEPEND="${DEPEND_COMMON}"
DEPEND="${DEPEND_COMMON}"
BDEPEND="virtual/pkgconfig"

PATCHES=(
	"${FILESDIR}/${PN}-2026.06.22-free-stream-name.patch"
	"${FILESDIR}/${PN}-2026.06.22-CVE-2026-92881.patch"
	"${FILESDIR}/${PN}-2026.06.22-CVE-2026-154419.patch"
	"${FILESDIR}/${PN}-2026.06.22-CVE-2026-110660.patch"
	"${FILESDIR}/${PN}-2026.06.22-CVE-2026-162199.patch"
)

src_unpack() {
	default
	rm -rf "${S}/vgmstream" || die
	mv "${WORKDIR}/vgmstream-${VGMSTREAM_COMMIT}" "${S}/vgmstream" || die
}

src_prepare() {
	sed \
		-e "s|-I\$(DEADBEEF_ROOT)/include|-I/usr/include/deadbeef|" \
		-e "s|-I\$(DEADBEEF_ROOT)/lib|-I/usr/$(get_libdir)/deadbeef|" \
		-i Makefile || die "sed fail"
	default
}

src_compile() {
	local pc_deps=( libmpg123 vorbis vorbisfile libavcodec libavformat libavutil )
	local pc_cflags pc_libs
	pc_cflags=$("$(tc-getPKG_CONFIG)" --cflags "${pc_deps[@]}") || die
	pc_libs=$("$(tc-getPKG_CONFIG)" --libs "${pc_deps[@]}") || die
	tc-export CC
	# Upstream's ?= defaults do not append codec flags to Portage's flags.
	# Bundled sources require -fPIC for the shared-object link. Verified 2026-07-06.
	emake CC="${CC}" CFLAGS="${CFLAGS} -fPIC ${pc_cflags}" \
		LDFLAGS="${LDFLAGS} ${pc_libs} -lm"
}

src_install() {
	exeinto /usr/$(get_libdir)/deadbeef
	doexe vgm.so
}
