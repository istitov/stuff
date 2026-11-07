# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Mypy static type checker plugin for pytest"
HOMEPAGE="https://github.com/realpython/pytest-mypy"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/filelock-3.0[${PYTHON_USEDEP}]
	>=dev-python/mypy-1.0[${PYTHON_USEDEP}]
	>=dev-python/pytest-7.0[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-61.0[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-7.1[${PYTHON_USEDEP}]
	test? (
		dev-python/packaging[${PYTHON_USEDEP}]
		dev-python/pexpect[${PYTHON_USEDEP}]
		dev-python/pytest-xdist[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${FILESDIR}/${P}-encoding-warning-sources.patch"
	"${FILESDIR}/${P}-isolated-subprocess-plugins.patch"
	"${FILESDIR}/${P}-looponfail-literal-output.patch"
)

EPYTEST_PLUGINS=()

distutils_enable_tests pytest

python_test() {
	# The test fixture loads required plugins after pytester's environment reset.
	epytest -p no:mypy
}
