# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 optfeature pypi

DESCRIPTION="Statistical and interactive HTML plots for Python"
HOMEPAGE="https://bokeh.org/"

# The sdist ships BokehJS but omits the unit suite and its fixtures.
TEST_COMMIT="1605765de30309a46a17ea1874abb437a695f65f"
SRC_URI+=" test? (
	https://github.com/bokeh/bokeh/archive/${TEST_COMMIT}.tar.gz -> ${P}-tests.gh.tar.gz
)"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/jinja2-2.9[${PYTHON_USEDEP}]
	>=dev-python/contourpy-1.2[${PYTHON_USEDEP}]
	>=dev-python/narwhals-1.13[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.16[${PYTHON_USEDEP}]
	>=dev-python/packaging-16.8[${PYTHON_USEDEP}]
	>=dev-python/pillow-7.1.0[${PYTHON_USEDEP}]
	>=dev-python/pyyaml-3.10[${PYTHON_USEDEP}]
	>=dev-python/tornado-6.2[${PYTHON_USEDEP}]
	>=dev-python/xyzservices-2021.09.1[${PYTHON_USEDEP}]
"
BDEPEND="
	test? (
		dev-python/beautifulsoup4[${PYTHON_USEDEP}]
		dev-python/ipython-genutils[${PYTHON_USEDEP}]
		dev-python/mock[${PYTHON_USEDEP}]
		dev-python/networkx[${PYTHON_USEDEP}]
		dev-python/nbconvert[${PYTHON_USEDEP}]
		dev-python/nbformat[${PYTHON_USEDEP}]
		>=dev-python/pandas-2[${PYTHON_USEDEP}]
		dev-python/pydot[${PYTHON_USEDEP}]
		dev-python/pygraphviz[${PYTHON_USEDEP}]
		dev-python/pytz[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
		dev-python/selenium[${PYTHON_USEDEP}]
		dev-python/sphinx[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-asyncio )
distutils_enable_tests pytest

src_prepare() {
	if use test; then
		pushd "${WORKDIR}/${PN}-${TEST_COMMIT}" >/dev/null || die
		eapply "${FILESDIR}/${P}-tornado-test-path.patch"
		# NumPy 2.6 serializes NaT arrays as binary timestamps. Verified 2027-01-01.
		eapply "${FILESDIR}/${PN}-3.9.2-numpy-2.6-nat.patch"
		eapply "${FILESDIR}/${PN}-3.9.2-sigterm-readiness.patch"
		popd >/dev/null || die
	fi

	# Pin the version in the VCS-less sdist.
	grep -qF 'dynamic = ' pyproject.toml || die "dynamic anchor moved"
	grep -qF '[project]' pyproject.toml || die "project anchor moved"
	grep -qF '[tool.setuptools-git-versioning]' pyproject.toml ||
		die "setuptools-git-versioning anchor moved"
	sed -i -e "/^dynamic = /d" \
		-e "/^\[project\]$/a version = \"${PV}\"" \
		-e "/^\[tool\.setuptools-git-versioning\]/,/^\[/{/^\[tool\.setuptools-git-versioning\]/d; /^\[/!d}" \
		pyproject.toml || die
	distutils-r1_src_prepare
}

python_test() {
	cd "${WORKDIR}/${PN}-${TEST_COMMIT}" || die
	# Skip network-dependent tests.
	local SKIP_TESTS=" \
		not (test___init__ and TestWarnings and test_filters) and \
		not (test_json__subcommands and test_no_script) and \
		not (test_standalone and Test_autoload_static) and \
		not test_nodejs_compile_javascript and \
		not test_nodejs_compile_less and \
		not test_inline_extension and \
		not (test_model and test_select) and \
		not test_tornado__server and \
		not test_client_server and \
		not test_webdriver and \
		not test_export and \
		not test_server and \
		not test_bundle and \
		not test_ext and \
		not test_detect_current_filename \
	"
	# epytest clears upstream's warning policy; this test expects a raised warning.
	epytest -W "error:Duplicate qualified model definition" \
		-m "not sampledata" tests/unit -k "${SKIP_TESTS}"
}

pkg_postinst() {
	optfeature "pypi integration to publish packages" dev-python/twine
	optfeature "js library usage" net-libs/nodejs
}
