# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python library to write tables in various text/binary formats"
HOMEPAGE="
	https://github.com/thombashi/pytablewriter
	https://pypi.org/project/pytablewriter/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

# Omit typepy <2: datetime rendering works with 2.0.0 and sibling packages
# allow it. Omit runtime setuptools: the installed tree never imports it.
# verified 2026-07-27
RDEPEND="
	>=dev-python/dataproperty-1.1.0[${PYTHON_USEDEP}]
	<dev-python/dataproperty-2[${PYTHON_USEDEP}]
	>=dev-python/mbstrdecoder-1.0.0[${PYTHON_USEDEP}]
	<dev-python/mbstrdecoder-2[${PYTHON_USEDEP}]
	>=dev-python/pathvalidate-2.3.0[${PYTHON_USEDEP}]
	<dev-python/pathvalidate-4[${PYTHON_USEDEP}]
	>=dev-python/tabledata-1.3.1[${PYTHON_USEDEP}]
	<dev-python/tabledata-2[${PYTHON_USEDEP}]
	>=dev-python/tcolorpy-0.0.5[${PYTHON_USEDEP}]
	<dev-python/tcolorpy-1[${PYTHON_USEDEP}]
	>=dev-python/typepy-1.3.2[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-64[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
"

export SETUPTOOLS_SCM_PRETEND_VERSION="${PV}"
