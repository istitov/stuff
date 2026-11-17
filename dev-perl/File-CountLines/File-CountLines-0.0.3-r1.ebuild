# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DIST_AUTHOR=MORITZ
DIST_VERSION=v0.0.3
inherit perl-module

DESCRIPTION="efficiently count the number of line breaks in a file"
LICENSE="|| ( Artistic GPL-2 )"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
BDEPEND=">=dev-perl/Module-Build-0.360.0"
