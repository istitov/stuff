# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=flit-core
PYTHON_COMPAT=( python3_{12..15} )
PYTHON_REQ_USE="threads(+)"

inherit distutils-r1 pypi

DESCRIPTION="Python documentation generator"
HOMEPAGE="
	https://www.sphinx-doc.org/
	https://github.com/sphinx-doc/sphinx/
	https://pypi.org/project/Sphinx/
"

LICENSE="BSD-2"
SLOT="0"
KEYWORDS="~amd64"
IUSE="doc latex"

# Retain the Python 3.12 provider; Sphinx 9 requires Python 3.13.
# The compatibility patches cover Docutils 0.23 (verified 2026-11-15).
RDEPEND="
	>=dev-python/alabaster-0.7.14[${PYTHON_USEDEP}]
	>=dev-python/babel-2.13[${PYTHON_USEDEP}]
	>=dev-python/docutils-0.20[${PYTHON_USEDEP}]
	<dev-python/docutils-0.24[${PYTHON_USEDEP}]
	>=dev-python/imagesize-1.3[${PYTHON_USEDEP}]
	>=dev-python/jinja2-3.1[${PYTHON_USEDEP}]
	>=dev-python/packaging-23.0[${PYTHON_USEDEP}]
	>=dev-python/pygments-2.17[${PYTHON_USEDEP}]
	>=dev-python/requests-2.30[${PYTHON_USEDEP}]
	>=dev-python/roman-numerals-4.0[${PYTHON_USEDEP}]
	>=dev-python/snowballstemmer-2.2[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-applehelp-1.0.7[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-devhelp-1.0.6[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-htmlhelp-2.0.6[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-jsmath-1.0.1[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-qthelp-1.0.6[${PYTHON_USEDEP}]
	>=dev-python/sphinxcontrib-serializinghtml-1.1.9[${PYTHON_USEDEP}]
	latex? (
		dev-texlive/texlive-latexextra
		dev-texlive/texlive-luatex
		app-text/dvipng
	)
"
BDEPEND="
	doc? (
		dev-python/sphinxcontrib-websupport[${PYTHON_USEDEP}]
		media-gfx/graphviz
	)
	test? (
		app-text/dvipng
		>=dev-python/cython-3.0[${PYTHON_USEDEP}]
		>=dev-python/defusedxml-0.7.1[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		>=dev-python/pytest-xdist-3.4[${PYTHON_USEDEP}]
		>=dev-python/setuptools-70.0[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.9[${PYTHON_USEDEP}]
		dev-texlive/texlive-fontsextra
		dev-texlive/texlive-latexextra
		dev-texlive/texlive-luatex
		virtual/imagemagick-tools[jpeg,png,svg]
	)
"

PATCHES=(
	"${FILESDIR}/sphinx-3.2.1-doc-link.patch"
	"${FILESDIR}/sphinx-8.2.3-coverage-format.patch"
	"${FILESDIR}/sphinx-8.2.3-latex-2026.patch"
	"${FILESDIR}/sphinx-8.2.3-docutils-tests.patch"
	"${FILESDIR}/sphinx-8.2.3-pygments-tests.patch"
	"${FILESDIR}/sphinx-8.2.3-interpreter-tests.patch"
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	distutils-r1_python_prepare_all

	# Do not resolve external inventories while building documentation.
	sed -i -e 's:^intersphinx_mapping:disabled_&:' doc/conf.py || die
	# Preserve the tested cap and follow the distribution's upstream rename.
	sed -i \
		-e 's/docutils>=0.20,<0.22/docutils>=0.20,<0.24/' \
		-e 's/roman-numerals-py/roman-numerals/g' \
		pyproject.toml || die
}

python_compile_all() {
	# distutils_enable_sphinx would introduce a dependency on this package.
	use doc && build_sphinx doc
}

python_test() {
	mkdir -p "${BUILD_DIR}/sphinx_tempdir" || die
	local -x SPHINX_TEST_TEMPDIR="${BUILD_DIR}/sphinx_tempdir"
	epytest
}
