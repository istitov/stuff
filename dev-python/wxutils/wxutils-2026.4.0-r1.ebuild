# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi virtualx

DESCRIPTION="A library of convenience functions for wxPython"
HOMEPAGE="https://github.com/seescience/wxutils"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

RDEPEND="
	>=dev-python/wxpython-4.2.4:*[${PYTHON_USEDEP}]
	>=dev-python/pyshortcuts-1.9.12[${PYTHON_USEDEP}]
	dev-python/darkdetect[${PYTHON_USEDEP}]
	dev-python/jeepney[${PYTHON_USEDEP}]
	>=dev-python/packaging-26.2[${PYTHON_USEDEP}]
"

BDEPEND="
	>=dev-python/setuptools-45[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-6.2[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

# Lose-focus actions ran while the frame was being destroyed and could segfault.
PATCHES=( "${FILESDIR}"/${PN}-0.3.6-teardown-actions.patch )

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# The demo test closes itself after 30 idle seconds.
	virtx epytest
}
