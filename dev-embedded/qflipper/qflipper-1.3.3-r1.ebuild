# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit qmake-utils udev xdg

MY_PN="qFlipper"
# Tag commit and its committer date, which upstream reads from git.
MY_COMMIT="bfce851d"
MY_TIMESTAMP="1699609231"
# The nanopb submodule pin; the shipped messages/*.pb.c were generated
# for this runtime (PB_PROTO_HEADER_VERSION 40).
NANOPB_COMMIT="13666952914f3cf43a70c6b9738a7dc0dd06a6dc"

DESCRIPTION="Desktop application for updating Flipper Zero firmware"
HOMEPAGE="https://github.com/flipperdevices/qFlipper"
SRC_URI="
	https://github.com/flipperdevices/${MY_PN}/archive/refs/tags/${PV}.tar.gz
		-> ${P}.tar.gz
	https://github.com/nanopb/nanopb/archive/${NANOPB_COMMIT}.tar.gz
		-> nanopb-${NANOPB_COMMIT}.tar.gz
"
S="${WORKDIR}/${MY_PN}-${PV}"

# GPL-3: qFlipper; BSD: bundled qtsingleapplication; ZLIB: nanopb;
# compiled-in fonts: OFL-1.1 Share Tech, CC-BY-SA-3.0 HaxrCorp 4089,
# MIT ProggySquare.
LICENSE="GPL-3 BSD CC-BY-SA-3.0 MIT OFL-1.1 ZLIB"
SLOT="0"
KEYWORDS="~amd64"
IUSE="qt5 +qt6"
REQUIRED_USE="^^ ( qt5 qt6 )"

DEPEND="
	dev-libs/libusb:1
	virtual/zlib:=
	qt5? (
		dev-qt/qtcore:5
		dev-qt/qtdeclarative:5
		dev-qt/qtgui:5
		dev-qt/qtnetwork:5
		dev-qt/qtquickcontrols2:5
		dev-qt/qtserialport:5
		dev-qt/qtsvg:5
		dev-qt/qtwidgets:5
	)
	qt6? (
		dev-qt/qt5compat:6
		dev-qt/qtbase:6[gui,network,widgets]
		dev-qt/qtdeclarative:6
		dev-qt/qtserialport:6
		dev-qt/qtsvg:6
	)
"
RDEPEND="${DEPEND}"
BDEPEND="virtual/pkgconfig"

PATCHES=(
	"${FILESDIR}/${P}-qt6-operator-eq.patch"
	"${FILESDIR}/${P}-nanopb-CVE-2024-53984.patch"
)

src_prepare() {
	rmdir 3rdparty/nanopb || die
	mv "${WORKDIR}/nanopb-${NANOPB_COMMIT}" 3rdparty/nanopb || die
	default

	# The version, commit and timestamp come from git, absent in a tarball.
	sed -i \
		-e "s|^GIT_VERSION = .*|GIT_VERSION = ${PV}\nHAS_VERSION = 0|" \
		-e "s|^GIT_COMMIT = .*|GIT_COMMIT = ${MY_COMMIT}\nHAS_COMMIT = 0|" \
		-e "s|^GIT_TIMESTAMP = .*|GIT_TIMESTAMP = ${MY_TIMESTAMP}\nHAS_TIMESTAMP = 0|" \
		qflipper_common.pri || die
	grep -q "^GIT_VERSION = ${PV}$" qflipper_common.pri || die "version sed failed"

	# Plugins go to, and are looked up in, the multilib libdir.
	sed -i "s|\$\$PREFIX/lib/\$\$NAME/plugins|\$\$PREFIX/$(get_libdir)/\$\$NAME/plugins|" \
		plugins/flipperproto0/flipperproto0.pro || die
	sed -i "s|%1/../lib/%2/plugins|%1/../$(get_libdir)/%2/plugins|" \
		backend/applicationbackend.cpp || die
	grep -q "/$(get_libdir)/\$\$NAME/plugins" plugins/flipperproto0/flipperproto0.pro \
		|| die "plugin path sed failed"
	grep -q "%1/../$(get_libdir)/%2/plugins" backend/applicationbackend.cpp \
		|| die "plugin lookup sed failed"

	# Born2bSportyV2 names only its author and no license, and listings
	# of a similarly named font cite a non-commercial one, so its
	# headings use the bundled HaxrCorp 4089 pixel font instead
	# (verified 2026-12-21).
	rm application/assets/fonts/Born2bSportyV2.ttf || die
	sed -i '/Born2bSportyV2\.ttf/d' application/qml.qrc application/application.cpp || die
	sed -i 's/font.family: "Born2bSportyV2"/font.family: "HaxrCorp 4089"/' \
		application/components/*.qml || die
	if grep -rq Born2bSportyV2 application; then
		die "font swap incomplete"
	fi

	# udev_dorules installs the rules into the system's udev directory.
	sed -i "s|INSTALLS += target desktopfiles iconfiles udevfiles|INSTALLS += target desktopfiles iconfiles|" \
		application/application.pro || die
	grep -q "INSTALLS += target desktopfiles iconfiles$" application/application.pro \
		|| die "udev install sed failed"
}

src_configure() {
	# Updates come from the package manager, not the built-in updater.
	local myqmakeargs=(
		PREFIX="${EPREFIX}/usr"
		DEFINES+=DISABLE_APPLICATION_UPDATES
		"${MY_PN}.pro"
	)
	if use qt6; then
		eqmake6 "${myqmakeargs[@]}"
	else
		eqmake5 "${myqmakeargs[@]}"
	fi
	emake qmake_all
}

src_install() {
	emake INSTALL_ROOT="${D}" install
	udev_dorules installer-assets/udev/42-flipperzero.rules
	einstalldocs
}

pkg_postinst() {
	xdg_pkg_postinst
	udev_reload
}

pkg_postrm() {
	xdg_pkg_postrm
	udev_reload
}
