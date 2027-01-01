# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=pdm-backend
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 pypi

DESCRIPTION="Solves automatic numerical differentiation problems in one or more variables"
HOMEPAGE="
	https://github.com/pbrod/numdifftools/
	https://pypi.org/project/numdifftools/
"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

RDEPEND="
	>=dev-python/numpy-2.0[${PYTHON_USEDEP}]
	>=dev-python/scipy-1.7.3[${PYTHON_USEDEP}]
"

BDEPEND="
	test? (
		>=dev-python/matplotlib-3.8.0[${PYTHON_USEDEP}]
		!arm? ( !x86? ( >=dev-python/statsmodels-0.6[${PYTHON_USEDEP}] ) )
	)
"

# Five test modules import hypothesis; load its pytest plugin explicitly.
# verified 2026-09-04
EPYTEST_PLUGINS=( hypothesis )
distutils_enable_tests pytest

python_test() {
	local -x MPLBACKEND=Agg
	local EPYTEST_DESELECT=()
	# This benchmark unconditionally calls Statsmodels, which has no arm
	# or x86 keywords in Gentoo. Verified 2027-01-01.
	if use arm || use x86; then
		EPYTEST_DESELECT+=(
			src/numdifftools/tests/test_scripts.py::test_run_gradient_and_hessian_benchmarks
		)
	fi
	epytest
}
