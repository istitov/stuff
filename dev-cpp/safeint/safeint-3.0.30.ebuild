# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake

DESCRIPTION="A class library for C++ that manages integer overflows"
HOMEPAGE="https://github.com/dcleblanc/SafeInt"
SRC_URI="https://github.com/dcleblanc/SafeInt/archive/refs/tags/${PV}.tar.gz -> ${P}.tar.gz"

S="${WORKDIR}/SafeInt-${PV}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
IUSE="test"
RESTRICT="!test? ( test )"

# 3.0.29 installs the headers, makes the tests optional, probes for usable
# C++98 headers before adding the C++98 targets, and fixes the C++17 move
# regression, so only the -O3 patch remains from 3.0.28a. Its C++98 probe
# breaks the Ninja test build, which the probe-path patch fixes.
# verified 2026-12-19
# Each test directory switches to its own compiler but keeps the user's
# flags, so only the suite matching the configured C and C++ compilers is
# built, and with those compilers; Clang's C targets then need no C++-only
# warning filtering (#322). verified 2026-12-20
PATCHES=(
	"${FILESDIR}/${PN}-3.0.28a-strip-O3.patch"
	"${FILESDIR}/${PN}-3.0.29-probe-path.patch"
	"${FILESDIR}/${PN}-3.0.29-test-active-compiler.patch"
	"${FILESDIR}/${PN}-3.0.28a-test-configured-compiler.patch"
)

src_configure() {
	local mycmakeargs=(
		-DSAFEINT_BUILD_TESTING=$(usex test)
	)

	cmake_src_configure
}

src_install() {
	cmake_src_install

	# LICENSE already records it.
	rm -r "${ED}"/usr/share/SafeInt || die
}
