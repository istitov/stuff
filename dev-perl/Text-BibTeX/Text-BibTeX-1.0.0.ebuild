# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DIST_AUTHOR=AMBS
DIST_VERSION=1.00
# scripts/ also holds gen_unidata.pl, a build-time table generator.
DIST_EXAMPLES=( "examples/*" "scripts/bt*" )

inherit perl-module

DESCRIPTION="A Perl library for reading, parsing, and processing BibTeX files"

SLOT="0"
KEYWORDS="~amd64 ~arm64"

# 1.00 rewrote btparse and compiles it straight into the XS module, so
# neither libbtparse nor its headers are installed any more; consumers
# such as tellico fall back to their own copy. verified 2026-12-04
RDEPEND="
	>=virtual/perl-Scalar-List-Utils-1.420.0
	virtual/perl-Encode
"
BDEPEND="
	>=dev-perl/Module-Build-0.400.400
	virtual/perl-ExtUtils-CBuilder
	test? (
		>=dev-perl/Capture-Tiny-0.60.0
		>=virtual/perl-Test-Simple-0.880.0
	)
"
