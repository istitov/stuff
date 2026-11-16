# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit dune toolchain-funcs

DESCRIPTION="OCaml binding for fuse"
HOMEPAGE="
	https://sourceforge.net/projects/ocamlfuse/
	https://github.com/astrada/ocamlfuse
	https://opam.ocaml.org/packages/ocamlfuse/
"
SRC_URI="https://github.com/astrada/${PN}/archive/v${PV}.tar.gz -> ${P}.tar.gz"

LICENSE="GPL-2"
SLOT="0/${PV}"
# No ~arm64: ::gentoo's dev-ml/camlidl lacks arm64. verified 2026-10-03
KEYWORDS="~amd64"
IUSE="ocamlopt"

RDEPEND="
	!dev-ml/fuse3
	dev-ml/camlidl:=
	sys-fs/fuse:0
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-ml/camlidl
	>=dev-ml/dune-3.7
	dev-ml/dune-configurator
"

PATCHES=( "${FILESDIR}/${P}-no-opam-probe.patch" )

src_compile() {
	tc-export CPP
	dune_src_compile
}
