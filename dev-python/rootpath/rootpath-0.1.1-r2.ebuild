# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Detect/retrieve the root path of the current project"
HOMEPAGE="
	https://github.com/grimen/python-rootpath
	https://pypi.org/project/rootpath/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# Runtime only needs six. Upstream install_requires also lists coloredlogs,
# termcolor, colour-runner, deepdiff, pygments, tox, coverage and codecov;
# only the bundled tests and upstream's tooling use them. verified 2026-11-27
RDEPEND="dev-python/six[${PYTHON_USEDEP}]"

PATCHES=(
	"${FILESDIR}/${P}-detect-empty-directory.patch"
	"${FILESDIR}/${P}-append-without-root.patch"
)

python_prepare_all() {
	# setup.py installs its test projects under /usr/rootpath via data_files.
	# Keep them out of both data_files and package discovery. Verified 2027-01-01.
	rm -r rootpath/tests || die
	distutils-r1_python_prepare_all
}
