# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Open files transparently, delegating to gzip/bz2/etc. as appropriate"
HOMEPAGE="
	https://github.com/luismsgomes/openfile
	https://pypi.org/project/openfile/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

PATCHES=( "${FILESDIR}/${P}-empty-parent.patch" )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	epytest "${FILESDIR}/test_openfile.py"
}
