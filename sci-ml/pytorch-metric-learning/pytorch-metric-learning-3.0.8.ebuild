# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Loss functions, samplers, and trainers for metric learning in PyTorch"
HOMEPAGE="
	https://github.com/KevinMusgrave/pytorch-metric-learning
	https://pypi.org/project/pytorch-metric-learning/
"

LICENSE="MIT Apache-2.0 BSD-2 BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=sci-ml/pytorch-2.14.0[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/numpy-2.5.3[${PYTHON_USEDEP}]
	')
"

# Upstream pins the build backend to setuptools 84.1.0, absent from
# ::gentoo. Wheels built with 84.1.0 and 84.2.1 differ only in the
# generator stamp and RECORD. Verified 2027-01-01.
BDEPEND="
	$(python_gen_cond_dep '
		>=dev-python/setuptools-84[${PYTHON_USEDEP}]
	')
"

# The PyPI sdist omits the upstream test suite. Verified 2027-01-01.
RESTRICT="test"

pkg_postinst() {
	optfeature "clustering metrics" ">=dev-python/scikit-learn-1.9.1"
	optfeature "faiss-backed nearest neighbour search" ">=sci-libs/faiss-1.15.1[python]"
}
