# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DIST_AUTHOR=ETJ
DIST_VERSION=${PV}
inherit perl-module

DESCRIPTION="Linear filtering and linear prediction routines for PDL"

SLOT="0"
KEYWORDS="~amd64"

# PDL 2.096 split PDL::Filter out into this distribution. 2.098 needs PDL
# 2.105, which ::gentoo lacks. Upstream ships no tests: PDL::Filter::Linear
# works, while LinPred's constructor is broken in 2.097 and 2.098 (it drops
# its arguments and calls a removed debug method). verified 2026-11-27
RDEPEND="
	>=dev-perl/PDL-2.96.0
"
BDEPEND="${RDEPEND}
	virtual/perl-ExtUtils-MakeMaker
"
