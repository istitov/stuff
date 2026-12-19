# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1

DESCRIPTION="Modern pure-Python C++ header parser"
HOMEPAGE="
	https://github.com/robotpy/cxxheaderparser
	https://pypi.org/project/cxxheaderparser/
"
# The PyPI sdist omits tests/, so use the tag tarball.
SRC_URI="https://github.com/robotpy/${PN}/archive/refs/tags/${PV}.tar.gz
	-> ${P}.gh.tar.gz"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

BDEPEND="dev-python/hatch-vcs[${PYTHON_USEDEP}]"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

export SETUPTOOLS_SCM_PRETEND_VERSION=${PV}

src_prepare() {
	distutils-r1_src_prepare
	# Upstream writes version.py only in its sdist build hook, so a
	# wheel built from the tag reports __version__ "master" without it.
	# hatchling skips gitignored files, so unlist it there too.
	echo "__version__ = version = '${PV}'" > ${PN}/version.py || die
	sed -i "\#^/${PN}/version.py\$#d" .gitignore || die
}
