# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{13..14} )

inherit distutils-r1 pypi

DESCRIPTION="Python library for multi-dimensional diffraction microscopy"
HOMEPAGE="
	https://github.com/pyxem/pyxem
	https://pypi.org/project/pyxem/
"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
# zarr is only imported by the pyxem.data example loaders, which open
# .zspy archives. Upstream lists it unconditionally; it is a flag here
# because zarr 2 holds numcodecs below 0.16, short of the 0.18.0
# decoder fixes. verified 2026-12-26
IUSE="zspy"

RDEPEND="
	dev-python/dask[${PYTHON_USEDEP}]
	>=dev-python/diffsims-0.7.0[${PYTHON_USEDEP}]
	dev-python/h5py[${PYTHON_USEDEP}]
	>=dev-python/hyperspy-2.0[${PYTHON_USEDEP}]
	>=dev-python/lmfit-0.9.12[${PYTHON_USEDEP}]
	>=dev-python/matplotlib-3.7.5[${PYTHON_USEDEP}]
	dev-python/numba[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	>=dev-python/orix-0.12.1[${PYTHON_USEDEP}]
	dev-python/pooch[${PYTHON_USEDEP}]
	dev-python/psutil[${PYTHON_USEDEP}]
	dev-python/pyfai[${PYTHON_USEDEP}]
	>=dev-python/scikit-image-0.19.0[${PYTHON_USEDEP}]
	>=dev-python/scikit-learn-1.0[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
	>dev-python/shapely-2.0.0-r0[${PYTHON_USEDEP}]
	dev-python/transforms3d[${PYTHON_USEDEP}]
	dev-python/tqdm[${PYTHON_USEDEP}]
	dev-python/traits[${PYTHON_USEDEP}]
	dev-python/ipywidgets[${PYTHON_USEDEP}]
	zspy? (
		dev-python/rosettasciio[zspy,${PYTHON_USEDEP}]
		<dev-python/zarr-3[${PYTHON_USEDEP}]
	)
"
