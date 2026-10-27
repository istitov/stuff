# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Human-friendly HSL: the HSLuv/HPLuv perceptually-uniform color spaces"
HOMEPAGE="https://www.hsluv.org https://github.com/hsluv/hsluv-python"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

BDEPEND=" >=dev-python/setuptools-38.6.0[${PYTHON_USEDEP}] "

distutils_enable_tests unittest
