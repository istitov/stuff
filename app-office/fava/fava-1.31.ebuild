# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Web interface for the Beancount plain-text accounting system"
HOMEPAGE="
	https://beancount.github.io/fava/
	https://github.com/beancount/fava
	https://pypi.org/project/fava/
"

# The prebuilt frontend contains ISC-licensed D3 code and OFL fonts.
LICENSE="ISC MIT OFL-1.1"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=app-office/beancount-3.2.0[${PYTHON_USEDEP}]
	<app-office/beancount-4[${PYTHON_USEDEP}]
	>=dev-python/babel-2.11[${PYTHON_USEDEP}]
	<dev-python/babel-3[${PYTHON_USEDEP}]
	>=dev-python/beangulp-0.2[${PYTHON_USEDEP}]
	>=dev-python/beanquery-0.1[${PYTHON_USEDEP}]
	<dev-python/beanquery-0.3[${PYTHON_USEDEP}]
	>=dev-python/cheroot-8[${PYTHON_USEDEP}]
	<dev-python/cheroot-12[${PYTHON_USEDEP}]
	>=dev-python/click-7[${PYTHON_USEDEP}]
	<dev-python/click-9[${PYTHON_USEDEP}]
	>=dev-python/flask-3.1[${PYTHON_USEDEP}]
	<dev-python/flask-4[${PYTHON_USEDEP}]
	>=dev-python/flask-babel-4[${PYTHON_USEDEP}]
	<dev-python/flask-babel-5[${PYTHON_USEDEP}]
	>=dev-python/jinja2-3[${PYTHON_USEDEP}]
	<dev-python/jinja2-4[${PYTHON_USEDEP}]
	>=dev-python/markdown-it-py-3[${PYTHON_USEDEP}]
	<dev-python/markdown-it-py-5[${PYTHON_USEDEP}]
	>=dev-python/msgspec-0.19[${PYTHON_USEDEP}]
	<dev-python/msgspec-1[${PYTHON_USEDEP}]
	>=dev-python/watchfiles-0.20.0[${PYTHON_USEDEP}]
	>=dev-python/werkzeug-3.1[${PYTHON_USEDEP}]
	<dev-python/werkzeug-4[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/babel-2.7[${PYTHON_USEDEP}]
	<dev-python/babel-3[${PYTHON_USEDEP}]
	>=dev-python/hatch-vcs-0.4[${PYTHON_USEDEP}]
	>=dev-python/hatchling-1.28[${PYTHON_USEDEP}]
	|| (
		<dev-python/hatchling-1.32.3[${PYTHON_USEDEP}]
		>=dev-python/hatchling-1.32.3_p0[${PYTHON_USEDEP}]
	)
	test? ( >=dev-python/pytest-8[${PYTHON_USEDEP}] )
"

export SETUPTOOLS_SCM_PRETEND_VERSION="${PV}"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	# The sdist already contains the frontend. Leave translation compilation on.
	[[ -s src/fava/static/app.js && -s src/fava/static/app.css ]] ||
		die "missing prebuilt frontend"
	grep -qx '        _compile_frontend(root)' hatch_build.py ||
		die "frontend hook changed"
	sed -i '/^        _compile_frontend(root)$/d' hatch_build.py || die
	distutils-r1_python_prepare_all
}
