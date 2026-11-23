# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=poetry
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Pydantic models for OpenAPI schemas"
HOMEPAGE="https://pypi.org/project/openapi-pydantic/"

# The release sdist omits the upstream tests and their JSON fixtures.
TEST_COMMIT=82fd769f2820f6ff2acf650f551a97a7b8fbe189
SRC_URI+="
	test? (
		https://github.com/mike-oakley/${PN}/archive/${TEST_COMMIT}.tar.gz
			-> ${P}-tests-${TEST_COMMIT}.gh.tar.gz
	)
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/pydantic-1.8[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/poetry-core-1.0.0[${PYTHON_USEDEP}]
	test? (
		>=dev-python/openapi-spec-validator-0.7.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-8.2.2[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	if use test; then
		cp -r "${WORKDIR}/${PN}-${TEST_COMMIT}/tests" "${S}/" || die
	fi
	distutils-r1_python_prepare_all
}
