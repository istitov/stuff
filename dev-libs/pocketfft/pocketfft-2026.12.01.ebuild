# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit meson toolchain-funcs

DESCRIPTION="PocketFFT for C++"
HOMEPAGE="https://github.com/mreineck/pocketfft https://gitlab.mpcdf.mpg.de/mtr/pocketfft"

if [[ ${PV} = *9999* ]] ; then
	inherit git-r3
	EGIT_REPO_URI="https://github.com/mreineck/pocketfft.git"
else
	CommitId="2b80f5e8f323e5c5f5aa8f4f579265d9c364728d"
	SRC_URI="
		https://github.com/mreineck/${PN}/archive/${CommitId}.tar.gz -> ${P}.tar.gz
	"
	S="${WORKDIR}/${PN}-${CommitId}"
	# ::gentoo's latest is 2026.04.10 and lacks ~arm, which ausaxs needs.
	# verified 2027-01-02
	KEYWORDS="~amd64 ~arm ~arm64 ~x86"
fi

LICENSE="BSD"
SLOT="0"

IUSE="test"
RESTRICT="!test? ( test )"

src_compile() {
	meson_src_compile

	if use test; then
		"$(tc-getCXX)" pocketfft_demo.cc -o pocketfft_demo || die
	fi
}

src_test() {
	einfo "running pocketfft_demo"
	./pocketfft_demo > "${T}/pocketfft_demo.log" || die "test failed. Check ${T}/pocketfft_demo.log"
}

src_install() {
	meson_src_install

	doheader pocketfft_hdronly.h
}
