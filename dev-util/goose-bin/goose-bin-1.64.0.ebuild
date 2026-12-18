# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DESCRIPTION="Extensible open-source AI agent for the terminal (prebuilt CLI)"
HOMEPAGE="https://goose-docs.ai https://github.com/aaif-goose/goose"

# A source build would need 1,102 locked crates (1.5 GiB vendored), above
# pkgcheck's CRATES limit and too large to self-host, so this installs
# upstream's release binary. verified 2026-12-16
MY_URI="https://github.com/aaif-goose/goose/releases/download/v${PV}"
SRC_URI="
	vulkan? ( ${MY_URI}/goose-x86_64-unknown-linux-gnu-vulkan.tar.bz2 -> ${P}-amd64-vulkan.tar.bz2 )
	!vulkan? ( ${MY_URI}/goose-x86_64-unknown-linux-gnu.tar.bz2 -> ${P}-amd64.tar.bz2 )
"
S="${WORKDIR}"

# goose is Apache-2.0. The rest covers the statically linked crates of
# goose-cli's default features (cargo metadata, x86_64 Linux) and the C
# code they vendor: OpenSSL 3, aws-lc, libdbus, SQLite, llama.cpp,
# oniguruma and zstd. verified 2026-12-16
LICENSE="Apache-2.0
	|| ( AFL-2.1 GPL-2+ ) BSD BSD-2 BZIP2 CDLA-Permissive-2.0 ISC LGPL-3+
	MIT MIT-0 MPL-2.0 Unicode-3.0 ZLIB public-domain
"
SLOT="0"
KEYWORDS="-* ~amd64"
IUSE="vulkan"

# Both builds need only the toolchain libraries; the Vulkan build adds
# libvulkan and glibc 2.39 symbols. verified 2026-12-16
RDEPEND="
	vulkan? (
		media-libs/vulkan-loader
		>=sys-libs/glibc-2.39
	)
"

QA_PREBUILT="opt/bin/goose"
RESTRICT="mirror strip"

src_install() {
	exeinto /opt/bin
	doexe goose
}

pkg_postinst() {
	elog "goose sends no telemetry unless you opt in; GOOSE_TELEMETRY_OFF=1"
	elog "keeps it off regardless of the saved configuration."
	elog "Upgrade through portage. 'goose update' replaces /opt/bin/goose in"
	elog "place: as a user it fails, as root it bypasses the package manager."
}
