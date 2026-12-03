# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Metric learning losses, miners, distances, samplers and retrieval metrics"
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
# Upstream's build-system pins setuptools==84.0.0, which ::gentoo no longer
# carries. The pin only selects the build backend; 84.2.1 builds the same
# package. verified 2026-12-03
BDEPEND="
	$(python_gen_cond_dep '
		>=dev-python/setuptools-84[${PYTHON_USEDEP}]
	')
"

# Tests require faiss and tensorboard fixtures.
RESTRICT="test"

pkg_postinst() {
	optfeature "clustering metrics" dev-python/scikit-learn
	optfeature "faiss-backed nearest neighbour search" sci-libs/faiss
}
