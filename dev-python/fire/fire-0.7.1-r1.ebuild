# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Auto-generate command-line interfaces from any Python object"
HOMEPAGE="
	https://github.com/google/python-fire
	https://pypi.org/project/fire/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

BDEPEND="
	>=dev-python/setuptools-61[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

RDEPEND="
	dev-python/termcolor[${PYTHON_USEDEP}]
"

# Python 3.14 no longer implicitly creates the event loop for async commands.
PATCHES=(
	"${FILESDIR}/${P}-python314-async.patch"
	"${FILESDIR}/${P}-coroutine-detection.patch"
	"${FILESDIR}/${P}-fuzz-ellipsis.patch"
)
