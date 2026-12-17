# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python library for type checking / type conversion"
HOMEPAGE="
	https://github.com/thombashi/typepy
	https://pypi.org/project/typepy/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

# Make the widely used datetime extra unconditional. Version 2 drops pytz for
# zoneinfo; upstream's tzdata dependency is Windows-only. verified 2026-07-27
# Upstream caps python-dateutil below 3.0.0; the full test suite passes
# against 3.0.0 and 4.0.0, so the cap is dropped. verified 2026-12-17
RDEPEND="
	>=dev-python/mbstrdecoder-1.0.0[${PYTHON_USEDEP}]
	<dev-python/mbstrdecoder-2[${PYTHON_USEDEP}]
	>=dev-python/python-dateutil-2.8.0[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-64[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
"

export SETUPTOOLS_SCM_PRETEND_VERSION="${PV}"
