# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
# Upstream's 1.1 classifiers stop at 3.12 and it dropped 3.13 from CI just
# before the release (bottle and cgi); there is no requires-python cap. 3.13
# and 3.14 rely on the system bottle and the patches below. verified 2026-11-29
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

PATCHES=(
	"${FILESDIR}"/${PN}-1.1-asizeof-lazy-attributes.patch
	"${FILESDIR}"/${PN}-1.1-web-frame-locals.patch
	"${FILESDIR}"/${PN}-1.1-pie-chart-without-total.patch
)
