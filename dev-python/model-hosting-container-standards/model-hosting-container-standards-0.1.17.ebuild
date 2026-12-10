# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=poetry-core
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python toolkit for standardized model hosting container implementations"
HOMEPAGE="
	https://github.com/aws/model-hosting-container-standards
	https://pypi.org/project/model-hosting-container-standards/
"
SRC_URI="
	https://github.com/aws/model-hosting-container-standards/archive/refs/tags/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"
S="${WORKDIR}/${P}/python"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# Since 0.1.17 the supervisord FATAL event listener imports the supervisor
# module and runs under this package's interpreter. verified 2026-12-10
RDEPEND="
	<dev-python/fastapi-0.137.0[${PYTHON_USEDEP}]
	dev-python/httpx[${PYTHON_USEDEP}]
	dev-python/jmespath[${PYTHON_USEDEP}]
	dev-python/pydantic[${PYTHON_USEDEP}]
	dev-python/setuptools[${PYTHON_USEDEP}]
	>=dev-python/starlette-0.49.1[${PYTHON_USEDEP}]
	>=app-admin/supervisor-4.2.0[${PYTHON_USEDEP}]
"

BDEPEND="
	>=dev-python/poetry-core-2[${PYTHON_USEDEP}]
	<dev-python/poetry-core-3[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=( pytest-asyncio )
distutils_enable_tests pytest

python_test() {
	# Integration tests install into venvs or launch Supervisor trees.
	epytest --ignore=tests/integration
}
