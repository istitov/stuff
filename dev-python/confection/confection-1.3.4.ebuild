# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="The sweetest config system for Python"
HOMEPAGE="
	https://github.com/explosion/confection
	https://pypi.org/project/confection/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# This release implements validation and serialization internally. Its only
# conditional dependency is typing-extensions on Python <3.11, outside our
# targets. pydantic is imported only if present, to recognise BaseModel
# schemas, and srsly is not imported at all. verified 2026-10-27

BDEPEND="
	test? (
		dev-python/catalogue[${PYTHON_USEDEP}]
		dev-python/hypothesis[${PYTHON_USEDEP}]
		dev-python/pydantic[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	local test_dir="${T}/tests-${EPYTHON}"
	mkdir -p "${test_dir}" || die
	cp -r "${S}/tests" "${test_dir}/" || die
	# Both source distributions omit this identical upstream helper.
	cp "${FILESDIR}/confection-1.3-test-strategies.py" \
		"${test_dir}/tests/strategies.py" || die
	cd "${BUILD_DIR}" || die
	local -x PYTHONPATH="${test_dir}${PYTHONPATH:+:${PYTHONPATH}}"
	epytest --import-mode=importlib "${test_dir}/tests"
}
