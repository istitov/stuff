# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Memory measurement and analysis tools for Python"
HOMEPAGE="
	https://github.com/pympler/pympler
	https://pypi.org/project/Pympler/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

# pympler.web prefers a system bottle; the bundled copy imports cgi,
# which Python 3.13 removed.
RDEPEND="dev-python/bottle[${PYTHON_USEDEP}]"
