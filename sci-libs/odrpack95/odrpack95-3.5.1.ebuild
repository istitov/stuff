# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit fortran-2 meson python-any-r1

DESCRIPTION="Weighted orthogonal distance regression (ODR) library in modern Fortran"
HOMEPAGE="https://github.com/HugoMVale/odrpack95"
SRC_URI="
	https://github.com/HugoMVale/odrpack95/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"

LICENSE="MIT"
# The shared library carries no versioned SONAME, so key the subslot to
# the release.
SLOT="0/${PV}"
KEYWORDS="~amd64"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND="virtual/blas"
DEPEND="${RDEPEND}"
# Upstream copies the Fortran modules with a Python install script and
# skips them, with only a warning, when no Python is found.
BDEPEND="
	${PYTHON_DEPS}
	virtual/pkgconfig
"

PATCHES=(
	# Upstream installs no pkg-config file; add one for consumers such
	# as dev-python/odrpack.
	"${FILESDIR}"/${P}-pkgconfig.patch
)

pkg_setup() {
	fortran-2_pkg_setup
	python-any-r1_pkg_setup
}

src_configure() {
	# auto picks the system BLAS through pkg-config; it only falls back to
	# the bundled reference BLAS when none is found.
	local emesonargs=(
		-Dblas_option=auto
		-Dbuild_shared=true
		$(meson_use test build_tests)
	)
	meson_src_configure
}

src_install() {
	meson_src_install
	# Gentoo records licenses through LICENSE; upstream also copies its
	# own into /usr/share/licenses since 3.4.0.
	rm -r "${ED}"/usr/share/licenses || die
}
