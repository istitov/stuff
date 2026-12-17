# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# meson takes the first Lua it finds, 5.4 before 5.3, whatever
# LUA_SINGLE_TARGET says, so only 5.4 is offered.
LUA_COMPAT=( lua5-4 )

inherit lua-single meson optfeature

DESCRIPTION="Terminal IDE grown out of mcedit: LSP, build, debugger, Git, SQL queries"
HOMEPAGE="
	https://blue-panels.github.io/bluerig/
	https://github.com/blue-panels/bluerig
"
SRC_URI="https://github.com/blue-panels/bluerig/releases/download/${P}/${P}.tar.gz"

LICENSE="GPL-3+"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
IUSE="+dap gpm lua nls +slang spell test X"
REQUIRED_USE="lua? ( ${LUA_REQUIRED_USE} )"
RESTRICT="!test? ( test )"

# libX11, libpq, libhunspell and libaspell are opened at run time, so X11 needs
# only its headers to build and the others none. verified 2026-12-17
DEPEND="
	>=dev-libs/glib-2.58:2
	dap? ( >=dev-libs/json-glib-1.4 )
	gpm? ( sys-libs/gpm )
	lua? ( ${LUA_DEPS} )
	slang? ( >=sys-libs/slang-2 )
	!slang? ( sys-libs/ncurses:= )
	X? ( x11-libs/libX11 )
"
RDEPEND="
	${DEPEND}
	spell? ( || ( app-text/hunspell app-text/aspell ) )
"
BDEPEND="
	virtual/pkgconfig
	nls? ( sys-devel/gettext )
	test? ( dev-libs/check )
"

pkg_setup() {
	use lua && lua-single_pkg_setup
}

src_prepare() {
	default
	# docdir is fixed to share/doc/bluerig; nothing reads it at run time
	sed -i "s|^docdir = datadir / 'doc' / package$|docdir = datadir / 'doc' / '${PF}'|" \
		meson.build || die
	grep -q "'${PF}'" meson.build || die "docdir not rewritten"
}

src_configure() {
	local emesonargs=(
		-Dscreen=$(usex slang slang ncurses)
		-Dterminal=enabled
		$(meson_feature dap)
		$(meson_feature gpm)
		$(meson_feature lua)
		$(meson_feature nls)
		$(meson_feature spell)
		$(meson_feature test tests)
		$(meson_feature X x11)
	)
	meson_src_configure
}

pkg_postinst() {
	optfeature "the debugger" dev-debug/gdb
	optfeature "Git integration" dev-vcs/git
	optfeature "ctags navigation" dev-util/ctags
	use dap && optfeature "PostgreSQL queries" dev-db/postgresql
	use dap && optfeature "MongoDB queries" app-admin/mongosh-bin
}
