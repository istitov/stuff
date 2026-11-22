# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

inherit git-r3 toolchain-funcs

DESCRIPTION="Simple, high-reliability, source control management, and more"
HOMEPAGE="https://www.fossil-scm.org/home"

EGIT_REPO_URI="https://github.com/drhsqlite/fossil-mirror.git"

LICENSE="BSD-2"
SLOT="0"
IUSE="debug fusefs json system-sqlite +ssl static tcl tcl-stubs
	  tcl-private-stubs test th1-docs th1-hooks"

RESTRICT="test"

# Recheck each release with ./configure --print-minimum-sqlite-version.
# Trunk has required 3.54.0 since 2026-07-01 (new date/time modifiers),
# which only sqlite-9999 provides so far. Verified 2026-10-04.
RDEPEND="
	fusefs? ( !static? ( sys-fs/fuse:0 ) )
	virtual/zlib:=
	|| (
		sys-libs/readline:0
		dev-libs/libedit
	)
	system-sqlite? ( >=dev-db/sqlite-3.54.0:3 )
	ssl? ( dev-libs/openssl:0= )
	tcl? ( dev-lang/tcl:0= )
"

# Building requires Tcl or Jim Tcl (bug 675778).
DEPEND="${RDEPEND}
	static? (
		virtual/zlib[static-libs]
		ssl? ( dev-libs/openssl[static-libs] )
		system-sqlite? ( dev-db/sqlite[static-libs] )
	)
	!tcl? (
		|| (
			dev-lang/tcl:*
			dev-lang/jimtcl:*
		)
	)
"

BDEPEND="
	test? (
		dev-lang/tcl
		tcl? ( dev-db/sqlite[tcl] )
		!riscv? ( json? ( dev-tcltk/tcllib ) )
	)
"

PATCHES=(
	# Search lib64 for Tcl (bug #690828).
	"${FILESDIR}"/fossil-2.10-check-lib64-for-tcl.patch
)

src_configure() {
	# This is not Autotools; omit --without-tcl because it fails.
	local myconf
	myconf=(--with-openssl="$(usex ssl auto none)")
	use debug         && myconf+=(--fossil-debug)
	use json          && myconf+=(--json)
	use system-sqlite && myconf+=(--disable-internal-sqlite)
	use static        && myconf+=(--static)
	use tcl           && myconf+=(--with-tcl=1)
	use fusefs        || myconf+=(--disable-fusefs)

	local u useflags
	useflags=( tcl-stubs tcl-private-stubs th1-docs th1-hooks )
	for u in "${useflags[@]}" ; do
		use "${u}" &&  myconf+=(--with-"${u}")
	done

	tc-export CC CXX
	CC_FOR_BUILD=${CC} ./configure "${myconf[@]}" || die
}

src_install() {
	dobin fossil
	doman fossil.1
}
