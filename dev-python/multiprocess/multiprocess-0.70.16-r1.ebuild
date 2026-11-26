# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
# The sdist ships source trees up to py3.13; on 3.14 setup.py falls back to
# the 3.13 tree, whose spawn code fails (subprocess._USE_VFORK). 0.70.19
# covers 3.14. verified 2026-11-26
PYTHON_COMPAT=( python3_{12..13} )

inherit distutils-r1 pypi

DESCRIPTION="Better multiprocessing and multithreading in Python"
HOMEPAGE="
	https://github.com/uqfoundation/multiprocess/
	https://pypi.org/project/multiprocess/
"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="test"
RESTRICT="!test? ( test )"

RDEPEND=">=dev-python/dill-0.3.8[${PYTHON_USEDEP}]"
BDEPEND="test? ( dev-python/test[${PYTHON_USEDEP}] )"

distutils_enable_tests unittest

# The pure wheel is tagged py3, so distutils-r1 reused the first
# implementation's wheel (and its py3.X source tree) for the others.
# https://github.com/uqfoundation/multiprocess/pull/197
PATCHES=( "${FILESDIR}/${PN}-0.70.17-wheel-tag.patch" )

python_test() {
	# The tests live inside the installed multiprocess package.
	cd "${BUILD_DIR}/install$(python_get_sitedir)" || die
	eunittest
}
