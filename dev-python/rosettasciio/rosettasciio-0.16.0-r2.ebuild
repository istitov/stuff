# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_USE_PEP517=setuptools
inherit distutils-r1 pypi

DESCRIPTION="Reading and writing scientific file formats"
HOMEPAGE="https://hyperspy.org/rosettasciio/"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# zspy needs zarr 2, which caps numcodecs below 0.16 and so misses the
# decoder fixes only 0.18.0 has. Off by default until upstream supports
# zarr 3 (hyperspy/rosettasciio PR 539). verified 2026-12-26
IUSE="+hdf5 +image +speed +tiff zspy"

# Preserve upstream's python-box and tifffile exclusions even when those
# releases are absent from repository history.
# Upstream caps python-box below 8 over its API change; the test suite
# fails the same tests under 8.1.0 as under 7.4.1 (none of them Box
# related), so the cap is dropped. verified 2026-12-21
RDEPEND="
	>=dev-python/dask-2024.12.0[${PYTHON_USEDEP}]
	dev-python/python-dateutil[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.25.0[${PYTHON_USEDEP}]
	>=dev-python/pint-0.8[${PYTHON_USEDEP}]
	>=dev-python/python-box-6[${PYTHON_USEDEP}]
	!~dev-python/python-box-7.3.1
	dev-python/pyyaml[${PYTHON_USEDEP}]
	hdf5? ( >=dev-python/h5py-3.8.0[${PYTHON_USEDEP}] )
	image? (
		>=dev-python/imageio-2.27[${PYTHON_USEDEP}]
		>=dev-python/pillow-13.0.0[${PYTHON_USEDEP}]
	)
	speed? ( >=dev-python/numba-0.58.0[${PYTHON_USEDEP}] )
	tiff? (
		>=dev-python/tifffile-2022.8.12[${PYTHON_USEDEP}]
		!~dev-python/tifffile-2026.2.24
		dev-python/imagecodecs[${PYTHON_USEDEP}]
	)
	zspy? (
		>=dev-python/zarr-2[${PYTHON_USEDEP}]
		<dev-python/zarr-3[${PYTHON_USEDEP}]
		dev-python/msgpack[${PYTHON_USEDEP}]
		>=dev-python/numcodecs-0.15.2[${PYTHON_USEDEP}]
	)
"
DEPEND="${RDEPEND}"
BDEPEND="
	>=dev-python/cython-3.1[${PYTHON_USEDEP}]
	>=dev-python/setuptools-77.0.3[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"
