# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Python logging handler using the native journald socket protocol"
HOMEPAGE="
	https://github.com/mosquito/logging-journald
	https://pypi.org/project/logging-journald/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

# The source distribution does not include upstream tests.
RESTRICT="test"
