# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

PATCHES=(
	"${FILESDIR}/${P}-scipy-lbfgs-verbosity.patch"
	"${FILESDIR}/${P}-empty-array-backend.patch"
)

DESCRIPTION="Generalized linear models with Dask"
HOMEPAGE="
	https://github.com/dask/dask-glm
	https://pypi.org/project/dask-glm/
"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	>=dev-python/cloudpickle-1.0[${PYTHON_USEDEP}]
	>=dev-python/dask-2022.1.0[${PYTHON_USEDEP}]
	>=dev-python/distributed-2022.1.0[${PYTHON_USEDEP}]
	>=dev-python/multipledispatch-0.6.0[${PYTHON_USEDEP}]
	>=dev-python/numba-0.59[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.21[${PYTHON_USEDEP}]
	>=dev-python/scipy-1.7[${PYTHON_USEDEP}]
	>=dev-python/scikit-learn-1.0[${PYTHON_USEDEP}]
	>=dev-python/sparse-0.15[${PYTHON_USEDEP}]
"
# SPDX project.license expressions require setuptools 77 or newer.
BDEPEND="
	>=dev-python/setuptools-77[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
"

# Pin the version in the VCS-less sdist.
export SETUPTOOLS_SCM_PRETEND_VERSION="${PV}"

# Tests require a Dask cluster and the full ML stack.
RESTRICT="test"
