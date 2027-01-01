# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1

DESCRIPTION="Modules to convert numbers to words in many languages"
HOMEPAGE="
	https://github.com/savoirfairelinux/num2words
	https://pypi.org/project/num2words/
"
SRC_URI="https://github.com/savoirfairelinux/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.gh.tar.gz"

LICENSE="LGPL-2.1+"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	${PYTHON_DEPS}
	>=dev-python/docopt-0.6.2[${PYTHON_USEDEP}]
"
DEPEND="${RDEPEND}"
BDEPEND="${PYTHON_DEPS}"

python_prepare_all() {
	# The release tag is 0.5.14, but setup.py reads the old CLI version.
	# Verified against the release archive on 2027-01-01.
	sed -i -e "s/^__version__ = \"0\.5\.13\"$/__version__ = \"${PV}\"/" bin/num2words || die
	grep -Fxq "__version__ = \"${PV}\"" bin/num2words || die "Unexpected CLI version"
	distutils-r1_python_prepare_all
}
