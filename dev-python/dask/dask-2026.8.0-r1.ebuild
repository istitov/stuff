# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )
# Supply the version because GitHub archives lack SCM metadata.
export SETUPTOOLS_SCM_PRETEND_VERSION_FOR_DASK=${PV}

inherit distutils-r1

DESCRIPTION="Task scheduling and blocked algorithms for parallel processing"
HOMEPAGE="
	https://dask.org/
	https://github.com/dask/dask/
	https://pypi.org/project/dask/
"
SRC_URI="
	https://github.com/dask/dask/archive/${PV}.tar.gz -> ${P}.gh.tar.gz
"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

IUSE="dataframe"

RDEPEND="
	>=dev-python/click-8.1[${PYTHON_USEDEP}]
	>=dev-python/cloudpickle-3.0.0[${PYTHON_USEDEP}]
	>=dev-python/fsspec-2021.09.0[${PYTHON_USEDEP}]
	>=dev-python/packaging-20.0[${PYTHON_USEDEP}]
	>=dev-python/partd-1.4.0[${PYTHON_USEDEP}]
	>=dev-python/pyyaml-5.4.1[${PYTHON_USEDEP}]
	>=dev-python/toolz-0.12.0[${PYTHON_USEDEP}]
	dataframe? (
		>=dev-python/numpy-1.24[${PYTHON_USEDEP}]
		>=dev-python/pandas-2.0[${PYTHON_USEDEP}]
		>=dev-python/pyarrow-16.0[${PYTHON_USEDEP}]
	)
"
# The full dataframe suite imports PyArrow even with USE=-dataframe.
# Gentoo lacks pandas and PyArrow on 32-bit ARM. Verified 2027-01-01.
BDEPEND="
	>=dev-python/setuptools-80[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-9.0[${PYTHON_USEDEP}]
	test? (
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/pytest-rerunfailures[${PYTHON_USEDEP}]
		dev-python/scipy[${PYTHON_USEDEP}]
		!arm? (
			>=dev-python/pandas-2.0[${PYTHON_USEDEP}]
			>=dev-python/pyarrow-16.0[${PYTHON_USEDEP}]
		)
	)
"

PATCHES=( "${FILESDIR}/dask-2026.7.1-numpy-array-wrap.patch" )

EPYTEST_PLUGINS=( pytest-mock pytest-rerunfailures )
distutils_enable_tests pytest

EPYTEST_IGNORE=(
	# Queries the CUDA device at import, which aborts collection without one.
	dask/array/tests/test_cupy_core.py
)

python_test() {
	local EPYTEST_DESELECT=(
		# CuPy cases without the gpu marker; they need a visible CUDA device.
		"dask/array/tests/test_array_core.py::test_scipy_sparse_indexing[cupyx"
		dask/array/tests/test_array_function.py::test_array_function_cupy_svd
		"dask/array/tests/test_array_utils.py::test_meta_from_array[asarray1]"
		dask/array/tests/test_random.py::test_randomstate_kwargs
		# Strict xfails that pass with pandas 3.1.
		"dask/dataframe/tests/test_arithmetics_reduction.py::test_reductions_with_pandas_and_arrow_ea[kurtosis-int64[pyarrow]]"
		"dask/dataframe/tests/test_arithmetics_reduction.py::test_reductions_with_pandas_and_arrow_ea[kurtosis-float64[pyarrow]]"
		"dask/dataframe/tests/test_groupby.py::test_groupby_aggregate_categorical_observed[disk-cov-observed-groupby1-"
		"dask/dataframe/tests/test_groupby.py::test_groupby_aggregate_categorical_observed[disk-corr-observed-groupby1-"
		"dask/dataframe/tests/test_groupby.py::test_groupby_aggregate_categorical_observed[tasks-cov-observed-groupby1-"
		"dask/dataframe/tests/test_groupby.py::test_groupby_aggregate_categorical_observed[tasks-corr-observed-groupby1-"
		# Expected warnings that are not raised: the zarr shard
		# PerformanceWarning with zarr 3.4, and NumPy's all-NaN RuntimeWarning,
		# which dask's nanquantile does not pass on.
		dask/array/tests/test_array_core.py::test_zarr_risky_shards_warns
		dask/array/tests/test_reductions.py::test_nanquantile_all_nan
	)
	if use arm && ! use dataframe; then
		local EPYTEST_IGNORE=( "${EPYTEST_IGNORE[@]}" dask/dataframe )
		# This case explicitly constructs pandas strings backed by PyArrow.
		EPYTEST_DESELECT+=( dask/tests/test_tokenize.py::test_tokenize_pandas_arrow_strings )
	fi
	# rapids-dask-dependency's .pth import hook loads dask modules through a
	# loader that importlib.reload() does not re-execute, so the CLI tests
	# that reload dask.config with DASK_CONFIG write to the real home instead.
	if has_version -b dev-python/rapids-dask-dependency; then
		EPYTEST_DESELECT+=(
			"dask/tests/test_cli.py::test_config_set_value[True-None-"
			"dask/tests/test_cli.py::test_config_set_value[False-None-"
			dask/tests/test_cli.py::test_config_find
		)
	fi

	# addopts passes --cov-config, which needs pytest-cov loaded. The gpu
	# marker selects the CuPy tests, which need a visible CUDA device.
	# verified 2026-11-27
	epytest -o addopts= -p no:flaky -m "not network and not gpu"
}
