# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit autotools xdg

DESCRIPTION="Framework for Scanning Mode Microscopy data analysis"
HOMEPAGE="https://gwyddion.net/"
SRC_URI="https://gwyddion.net/download/${PV}/${P}.tar.xz"

LICENSE="GPL-2"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
IUSE="bzip2 doc fits jansson hdf5 nls openexr openmp perl python ruby sourceview unique xml X zlib"

# pygwy is Python 2-only and its bundled pygtk-embed lacks runtime bindings;
# require system pygtk:2. Its GTK 2 console cannot use GtkSourceView 3.
# configure links libwebp and libzstd whenever it finds them, with no switch to turn
# them off. verified 2026-11-27
RDEPEND="
	app-arch/zstd:=
	>=dev-libs/glib-2.32
	dev-libs/libzip
	media-libs/libpng:0=
	media-libs/libwebp:=
	>=sci-libs/fftw-3.1:3.0=[openmp?]
	virtual/libiconv
	virtual/libintl
	x11-libs/cairo
	>=x11-libs/gtk+-2.24:2
	x11-libs/libXmu
	x11-libs/pango
	bzip2? ( app-arch/bzip2 )
	fits? ( sci-libs/cfitsio[bzip2?] )
	jansson? ( dev-libs/jansson )
	hdf5? ( sci-libs/hdf5:=[hl,zlib?] )
	openexr? ( media-libs/openexr:= )
	perl? ( dev-lang/perl:= )
	python? (
		dev-lang/python:2.7
		dev-python/pygtk:2
		dev-python/pygobject:2
		dev-python/pycairo-python2
		sourceview? ( x11-libs/gtksourceview:2.0 )
	)
	ruby? ( dev-ruby/narray )
	unique? ( dev-libs/libunique:1 )
	xml? ( dev-libs/libxml2:2= )
	zlib? ( virtual/zlib:= )
"
DEPEND="${RDEPEND}"
BDEPEND="
	virtual/pkgconfig
	doc? ( dev-util/gtk-doc )
"

PATCHES=(
	"${FILESDIR}/${PN}-hdf5-extra-libraries.patch"
	"${FILESDIR}/${PN}-2.70-automagic.patch"
)

src_prepare() {
	default
	eautoreconf
}

# Disable 3D rendering; its GTK 2 gtkglext dependency is gone from ::gentoo.
src_configure() {
	# Locate gtk-doc data (Gentoo bug 741840).
	use doc && export GTK_DOC_PATH=/usr/share/gtk-doc

	econf \
		--disable-rpath \
		--without-kde4-thumbnailer \
		$(use_enable doc gtk-doc) \
		$(use_enable openmp) \
		$(use_enable nls) \
		$(use_enable python pygwy) \
		$(use_with python) \
		$(use_with bzip2) \
		$(use_with fits cfitsio) \
		$(use_with hdf5) \
		$(use_with jansson) \
		$(use_with perl) \
		$(use_with ruby) \
		$(use_with openexr exr) \
		--without-gl \
		$(use_with sourceview gtksourceview) \
		$(use_with unique) \
		$(use_with xml libxml2) \
		$(use_with X x) \
		$(use_with zlib) \
		--with-zip=libzip
}

src_install() {
	default
	use python && dodoc modules/pygwy/README.pygwy
	find "${ED}" -type f -name "*.la" -delete || die
}
