# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

# The sdist name uses underscores while the project name uses hyphens.
PYPI_PN="latex2sympy2_extended"
PYPI_NO_NORMALIZE=1

inherit distutils-r1 pypi

GRAMMAR_COMMIT=eb64266a18b25c8afa01622239ac87a012a9cb04
GRAMMAR_BASE="https://raw.githubusercontent.com/huggingface/latex2sympy2_extended"
SRC_URI+="
	${GRAMMAR_BASE}/${GRAMMAR_COMMIT}/src/latex2sympy2_extended/PS.g4 -> ${P}-PS.g4
	https://www.antlr.org/download/antlr-4.9.3-complete.jar
	https://www.antlr.org/download/antlr-4.11.0-complete.jar
"

DESCRIPTION="Convert LaTeX math to SymPy expressions"
# Ignore the deleted legacy Project-URL; use the live fork and PyPI.
HOMEPAGE="
	https://github.com/huggingface/latex2sympy2_extended
	https://pypi.org/project/latex2sympy2-extended/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

BDEPEND=">=virtual/jre-11"

# The import-time selector can load only these generated parser families.
RDEPEND="
	$(python_gen_cond_dep '
		dev-python/sympy[${PYTHON_USEDEP}]
		|| (
			~dev-python/antlr4-python3-runtime-4.13.2[${PYTHON_USEDEP}]
			=dev-python/antlr4-python3-runtime-4.11*[${PYTHON_USEDEP}]
			~dev-python/antlr4-python3-runtime-4.9.3[${PYTHON_USEDEP}]
		)
	')
"

# The 1.11.0 sdist omits the tests/ directory configured in pyproject.toml.

src_unpack() {
	unpack "${PYPI_PN}-${PV}.tar.gz"
}

src_prepare() {
	# The older generated parsers lack the gamma token accessor used by the
	# converter, so even a percent literal fails before reaching its handler.
	local v generated shipped
	cp "${DISTDIR}/${P}-PS.g4" "${T}/PS.g4" || die
	pushd "${T}" >/dev/null || die
	for v in 4.9.3 4.11.0; do
		generated="antlr${v//./_}"
		shipped="${S}/src/latex2sympy2_extended/gen/${generated}"
		java -jar "${DISTDIR}/antlr-${v}-complete.jar" PS.g4 -o "${generated}" || die
		cmp "${generated}/PSLexer.py" "${shipped}/PSLexer.py" || die
		cmp "${generated}/PSListener.py" "${shipped}/PSListener.py" || die
		cp "${generated}/PSParser.py" "${shipped}/" || die
	done
	popd >/dev/null || die
	distutils-r1_src_prepare
}
