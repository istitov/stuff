# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="In-situ nanoindentation data analysis"
HOMEPAGE="https://github.com/LebedevV/pynida"

LICENSE="GPL-3"
SLOT="0"
# pandas, a hard dependency, carries no x86 keyword. verified 2026-11-09
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	dev-python/matplotlib[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pyside:6[${PYTHON_USEDEP}]
	media-libs/opencv[python,${PYTHON_USEDEP}]
	dev-python/pandas[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	>=dev-python/scikit-image-0.18[${PYTHON_USEDEP}]
"

PATCHES=(
	"${FILESDIR}"/pynida-0.1.16-pyside6.patch
)

src_prepare() {
	# setup.py reads this file when generating the installed metadata.
	sed -i -e 's/^PyQt5$/PySide6/' requirements.txt || die
	distutils-r1_src_prepare
}
