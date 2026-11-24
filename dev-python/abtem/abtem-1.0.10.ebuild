# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi virtualx

DESCRIPTION="ab initio transmission electron microscopy"
HOMEPAGE="
	https://github.com/abTEM/abTEM/
	https://pypi.org/project/abTEM/
"

ABTEM_COMMIT="164e644ff411167db23ec4ef26aeb4fe8f384b26"
SRC_URI="
	$(pypi_sdist_url)
	test? (
		https://github.com/abTEM/abTEM/archive/${ABTEM_COMMIT}.tar.gz
			-> ${P}-tests-${ABTEM_COMMIT}.gh.tar.gz
	)
"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="test"
RESTRICT="!test? ( test )"

# Incompatible Dask 2025.12/2026.1 releases are absent from available repos.
RDEPEND="
	dev-python/ase[${PYTHON_USEDEP}]
	>=dev-python/dask-2022.12.1[${PYTHON_USEDEP}]
	dev-python/distributed[${PYTHON_USEDEP}]
	dev-python/ipympl[${PYTHON_USEDEP}]
	dev-python/ipywidgets[${PYTHON_USEDEP}]
	>=dev-python/matplotlib-3.6[${PYTHON_USEDEP}]
	dev-python/numba[${PYTHON_USEDEP}]
	>=dev-python/numpy-2.0.0[${PYTHON_USEDEP}]
	dev-python/pandas[${PYTHON_USEDEP}]
	dev-python/pyfftw[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	dev-python/tabulate[${PYTHON_USEDEP}]
	dev-python/threadpoolctl[${PYTHON_USEDEP}]
	dev-python/tqdm[${PYTHON_USEDEP}]
	>=dev-python/zarr-3.1[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-61.2[${PYTHON_USEDEP}]
	test? (
		>=dev-python/deepdiff-8.6.1[${PYTHON_USEDEP}]
		>=dev-python/hypothesis-6.151.5[${PYTHON_USEDEP}]
		>=dev-python/imageio-2.37.2[${PYTHON_USEDEP}]
		>=dev-python/jupyter-client-8.8.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-cov-7.0.0[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-cov )
distutils_enable_tests pytest

python_prepare_all() {
	# The sdist omits test fixtures and helper modules present in the release.
	if use test; then
		cp -a "${WORKDIR}/abTEM-${ABTEM_COMMIT}/test/." test/ || die
		eapply "${FILESDIR}/abtem-1.0.10-numba-cuda-test-warning.patch"
		eapply "${FILESDIR}/${P}-numpy25-tests.patch"
	fi
	distutils-r1_python_prepare_all
}

python_test() {
	# Helpers and serialized test functions must be importable by workers.
	local -x PYTHONPATH="${S}:${S}/test${PYTHONPATH:+:${PYTHONPATH}}"
	virtx epytest
}
