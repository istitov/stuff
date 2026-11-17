# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DIST_AUTHOR=MEHNER
DIST_VERSION=${PV}
inherit perl-module

DESCRIPTION="A dynamic Perl interface to gnuplot"

SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
RDEPEND="sci-visualization/gnuplot"
BDEPEND="
	dev-perl/Module-Build
	test? ( sci-visualization/gnuplot )
"
