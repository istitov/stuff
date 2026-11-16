# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Decompile Python functions, from bytecode to source code"
HOMEPAGE="
	https://github.com/thuml/depyf
	https://pypi.org/project/depyf/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

RDEPEND="
	dev-python/astor[${PYTHON_USEDEP}]
	dev-python/dill[${PYTHON_USEDEP}]
"

PATCHES=(
	"${FILESDIR}/${P}-python-bytecode.patch"
	"${FILESDIR}/${P}-python-regressions.patch"
	"${FILESDIR}/${P}-torch-debug-context.patch"
)

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_test() {
	# PyTorch integration scripts use a separate interactive debugger harness.
	epytest tests/test.py tests/test_advanced.py tests/test_code_owner.py tests/test_ensure.py
	"${EPYTHON}" tests/compat_semantics.py || die "Semantic round-trip regressions failed"
	"${EPYTHON}" tests/compat_tuple_branches.py || die "Tuple branch regressions failed"
	"${EPYTHON}" tests/compat_builtins.py || die "Builtin shadowing regressions failed"
}
