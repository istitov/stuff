# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )
PYPI_VERIFY_REPO=https://github.com/pydantic/pydantic-extra-types
inherit distutils-r1 optfeature pypi

DESCRIPTION="Extra Pydantic types"
HOMEPAGE="
	https://github.com/pydantic/pydantic-extra-types/
	https://pypi.org/project/pydantic-extra-types/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	>=dev-python/pydantic-2.5.2[${PYTHON_USEDEP}]
	dev-python/typing-extensions[${PYTHON_USEDEP}]
"

BDEPEND="
	test? (
		dev-python/dirty-equals[${PYTHON_USEDEP}]
		dev-python/phonenumbers[${PYTHON_USEDEP}]
		dev-python/pycountry[${PYTHON_USEDEP}]
		dev-python/pymongo[${PYTHON_USEDEP}]
		dev-python/pytz[${PYTHON_USEDEP}]
		dev-python/semver[${PYTHON_USEDEP}]
	)
"

PATCHES=(
	"${FILESDIR}"/${P}-pydantic-2.13-tests.patch
	"${FILESDIR}"/${P}-parametrize-collections.patch
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# cron-converter, pendulum and python-ulid are not packaged; test_json_schema
	# imports all three. verified 2026-11-27
	local EPYTEST_IGNORE=(
		tests/test_cron.py
		tests/test_json_schema.py
		tests/test_pendulum_dt.py
		tests/test_ulid.py
	)
	# Before Python 3.14, uuid7 comes from uuid-utils, packaged only in ::guru.
	if [[ ${EPYTHON} == python3.1[23] ]]; then
		EPYTEST_IGNORE+=( tests/test_uuid_types.py )
	fi
	epytest
}

pkg_postinst() {
	optfeature_header "Optional type support"
	optfeature "PhoneNumber" dev-python/phonenumbers
	optfeature "language_code" dev-python/pycountry
	optfeature "semantic_version" dev-python/semver
	optfeature "mongo_object_id" dev-python/pymongo
}
