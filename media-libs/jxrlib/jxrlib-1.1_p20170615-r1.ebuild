# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

DESCRIPTION="JPEG XR reference codec library and command-line tools"
HOMEPAGE="https://github.com/4creators/jxrlib"
MY_COMMIT=f7521879862b9085318e814c6157490dd9dbbdb4
MY_DEBIAN_VERSION="1.2~git20170615.f752187-5.3"
SRC_URI="
	https://github.com/4creators/jxrlib/archive/${MY_COMMIT}.tar.gz -> ${P}-${MY_COMMIT}.gh.tar.gz
	https://deb.debian.org/debian/pool/main/j/jxrlib/jxrlib_${MY_DEBIAN_VERSION}.debian.tar.xz
"
S="${WORKDIR}/jxrlib-${MY_COMMIT}"

LICENSE="BSD-2"
SLOT="0/0"
KEYWORDS="~amd64"

# Reuse the maintained build integration without relabeling the upstream SDK.
PATCHES=(
	"${WORKDIR}/debian/patches/usecmake.patch"
	"${WORKDIR}/debian/patches/bug803743.patch"
	"${WORKDIR}/debian/patches/pkg-config.patch"
	"${WORKDIR}/debian/patches/pie.patch"
	"${WORKDIR}/debian/patches/ab9c6b78b7ad3205bdb91ef725b09ddbe3c8945d.patch"
	"${WORKDIR}/debian/patches/0013-jxrlib-ftbfs-with-GCC-14.patch"
	"${WORKDIR}/debian/patches/0014-FTBFS-fix-for-pointer-type-mismatch.patch"
	"${WORKDIR}/debian/patches/0015-FTBFS-fix-for-function-prototype-error.patch"
	"${FILESDIR}/${PN}-1.1-build-integration.patch"
	"${FILESDIR}/${PN}-1.1-CVE-2024-58407.patch"
	"${FILESDIR}/${PN}-1.1-CVE-2024-58408.patch"
	"${FILESDIR}/${PN}-1.1-CVE-2026-129857.patch"
	"${FILESDIR}/${PN}-1.1-CVE-2026-129858.patch"
	"${FILESDIR}/${PN}-1.1-CVE-2026-129859.patch"
)

src_prepare() {
	cmake_src_prepare
	# Normalize CRLF after Debian's patches to JXRGlueJxr.c.
	sed -i 's/\r$//' jxrencoderdecoder/JxrEncApp.c jxrgluelib/JXRGlueJxr.c || die
	eapply "${FILESDIR}/${PN}-1.1-CVE-2026-129860.patch"
	eapply "${FILESDIR}/${PN}-1.1-encoder-factory.patch"
}

src_configure() {
	local mycmakeargs=(
		-DJXRLIB_INSTALL_LIB_DIR="$(get_libdir)"
	)
	cmake_src_configure
}
