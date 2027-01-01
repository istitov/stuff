# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="A custom YAML tag for referencing environment variables in YAML files"
HOMEPAGE="
	https://github.com/waylan/pyyaml-env-tag
	https://pypi.org/project/pyyaml-env-tag/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="dev-python/pyyaml[${PYTHON_USEDEP}]"
BDEPEND=">=dev-python/setuptools-77[${PYTHON_USEDEP}]"

distutils_enable_tests unittest

python_test() {
	eunittest -s tests
}
