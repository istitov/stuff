# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=flit
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

DESCRIPTION="Responsive design components for Sphinx documentation"
HOMEPAGE="https://sphinx-design.readthedocs.io/ https://github.com/executablebooks/sphinx-design/"
# The PyPI sdist omits the unit tests and CSS generation tools.
SRC_URI="https://github.com/executablebooks/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="Apache-2.0 MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/sphinx-7.2[${PYTHON_USEDEP}]
	<dev-python/sphinx-10[${PYTHON_USEDEP}]
"
# ::gentoo's myst-parser, needed by the tests, has no python3_12 target.
# verified 2026-12-04
REQUIRED_USE+=" test? ( !python_targets_python3_12 )"
BDEPEND="
	test? (
		dev-python/defusedxml[${PYTHON_USEDEP}]
		$(python_gen_cond_dep '
			>=dev-python/myst-parser-4[${PYTHON_USEDEP}]
			<dev-python/myst-parser-6[${PYTHON_USEDEP}]
		' python3_{13..14})
		dev-python/rcssmin[${PYTHON_USEDEP}]
		dev-python/tinycss2[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-datadir pytest-regressions )
distutils_enable_tests pytest
