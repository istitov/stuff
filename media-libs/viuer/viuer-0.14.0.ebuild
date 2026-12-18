# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CRATES="
	adler2@2.0.1
	ansi_colours@1.2.3
	autocfg@1.5.2
	base64@0.23.1
	bit_field@0.10.4
	bitflags@2.13.2
	bitvec@1.1.1
	by_address@1.2.1
	bytemuck@1.25.2
	bytemuck_derive@1.12.1
	byteorder-lite@0.1.0
	cfg-if@1.0.5
	color_quant@1.1.0
	console@0.16.8
	crc32fast@1.5.6
	crossterm@0.29.0
	crossterm_winapi@0.9.1
	crunchy@0.2.4
	document-features@0.2.12
	encode_unicode@1.0.0
	errno@0.3.15
	exr@1.74.3
	fastrand@2.5.0
	fax@0.2.7
	fdeflate@0.3.7
	flate2@1.1.11
	funty@2.0.0
	getrandom@0.4.4
	gif@0.14.2
	half@2.7.1
	icy_sixel@0.7.0
	image-webp@0.2.5
	image@0.25.10
	lebe@0.5.3
	libc@0.2.191
	libm@0.2.16
	linux-raw-sys@0.12.1
	litrs@1.1.0
	lock_api@0.4.14
	miniz_oxide@0.8.9
	miniz_oxide@0.9.1
	moxcms@0.8.2
	multiversion-macros@0.8.1
	multiversion@0.8.1
	num-traits@0.2.19
	once_cell@1.21.4
	ordered-float@5.5.1
	palette@0.7.7
	palette_derive@0.7.7
	palette_math@0.7.7
	parking_lot@0.12.5
	parking_lot_core@0.9.12
	png@0.18.1
	proc-macro2@1.0.107
	pxfm@0.2.2
	qoi@0.4.1
	quantette@0.6.0
	quick-error@2.0.1
	quote@1.0.47
	r-efi@7.2.0
	radium@0.7.0
	rand@0.10.5
	rand_core@0.10.1
	rand_xoshiro@0.8.2
	redox_syscall@0.5.18
	ref-cast-impl@1.0.27
	ref-cast@1.0.27
	rgb@0.8.53
	rustix@1.1.6
	scopeguard@1.2.0
	simd-adler32@0.3.10
	smallvec@1.16.6
	syn@2.0.119
	syn@3.0.10
	tap@1.0.1
	target-features@0.1.6
	tempfile@3.27.0
	termcolor@1.4.1
	thiserror-impl@2.0.21
	thiserror@2.0.21
	tiff@0.11.3
	unicode-ident@1.0.27
	weezl@0.1.12
	wide@1.8.0
	winapi-i686-pc-windows-gnu@0.4.0
	winapi-util@0.1.11
	winapi-x86_64-pc-windows-gnu@0.4.0
	winapi@0.3.9
	windows-link@0.101.0
	windows-link@0.2.1
	windows-sys@0.61.2
	wyz@0.5.1
	zerocopy-derive@0.8.66
	zerocopy@0.8.66
	zlib-rs@0.6.10
	zune-core@0.5.5
	zune-inflate@0.2.55
	zune-jpeg@0.5.17
"

RUST_MIN_VER="1.88.0"
inherit cargo

DESCRIPTION="Rust library for displaying images in the terminal"
HOMEPAGE="https://github.com/atanunq/viuer"
SRC_URI="
	https://github.com/atanunq/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	${CARGO_CRATE_URIS}
"

LICENSE="MIT"
# Dependent crate licenses
LICENSE+=" BSD LGPL-3+ MIT Unicode-3.0 ZLIB"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

src_install() {
	einstalldocs
}
