# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DIST_AUTHOR=GRANTM
DIST_VERSION=${PV}
inherit perl-module

DESCRIPTION="XS implementation layer for Encoding::FixLatin"
LICENSE="|| ( Artistic GPL-2 )"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
BDEPEND="
	virtual/perl-ExtUtils-MakeMaker
	test? ( >=dev-perl/Encoding-FixLatin-1.03 )
"
