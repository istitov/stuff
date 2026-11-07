# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{13..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

MYPN="${PN/hyperspy-gui-traitsui/hyperspy_gui_traitsui}"
MYP="${MYPN}-${PV}"

DESCRIPTION="Provides traitsui graphic user interface (GUI) elements for hyperspy"
HOMEPAGE="https://hyperspy.org/"
SRC_URI="$(pypi_sdist_url "${MYPN^}" "${PV}")"

S="${WORKDIR}/${MYP}"

LICENSE="GPL-3 BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="+pyqt6 pyside wx"
REQUIRED_USE="^^ ( pyqt6 pyside wx )"

PATCHES=(
	"${FILESDIR}/${P}-editors.patch"
	"${FILESDIR}/${P}-qt6-enums.patch"
	"${FILESDIR}/${P}-format-str.patch"
	"${FILESDIR}/${P}-compat-metadata.patch"
)

BDEPEND="
	>=dev-python/setuptools-64[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

RDEPEND="
	>=dev-python/hyperspy-2.1[${PYTHON_USEDEP}]
	dev-python/link-traits[${PYTHON_USEDEP}]
	>=dev-python/traits-5.0[${PYTHON_USEDEP}]
	>=dev-python/traitsui-7.3[${PYTHON_USEDEP},pyqt6=,pyside=,wx=]
"

python_install_all() {
	distutils-r1_python_install_all
	newdoc hyperspy_gui_traitsui/_external/LICENSE.txt LICENSE.editors
}
