# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_SINGLE_IMPL=1
DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=meson-python
inherit distutils-r1 pypi

DESCRIPTION="Calculates phonon bandstructures and inelastic neutron scattering intensities"
HOMEPAGE="https://github.com/pace-neutrons/Euphonic"

LICENSE="GPL-3"
SLOT="0"
# Keep the 1.x series: sci-physics/mantid requires euphonic <2, and Abins
# fails to load euphonic files under 2.x. verified 2026-12-01
# ~arm64 keeps mantid installable there; it follows 2.1.1, which has the
# same dependencies, without an arm64 run of 1.6.2. 2026-12-01
KEYWORDS="~amd64 ~arm64"
IUSE="matplotlib phonopy-reader"

RDEPEND="
	>=dev-python/seekpath-2.2.1[${PYTHON_SINGLE_USEDEP}]
	<dev-python/seekpath-3[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		>=sci-libs/spglib-2.1.0[python,${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
		>=dev-python/numpy-1.24.0[${PYTHON_USEDEP}]
		>=dev-python/scipy-1.10[${PYTHON_USEDEP}]
		>=dev-python/pint-0.22[${PYTHON_USEDEP}]
		>=dev-python/threadpoolctl-3.0.0[${PYTHON_USEDEP}]
		>=dev-python/toolz-0.12.1[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.0[${PYTHON_USEDEP}]
		<dev-python/typing-extensions-5[${PYTHON_USEDEP}]
		matplotlib? ( >=dev-python/matplotlib-3.8.0[${PYTHON_USEDEP}] )
		phonopy-reader? (
			>=dev-python/h5py-3.6.0[${PYTHON_USEDEP}]
			>=dev-python/pyyaml-6.0[${PYTHON_USEDEP}]
		)
	')
"
DEPEND="${RDEPEND}"

# Meson executes the build interpreter to locate NumPy headers.
# pyproject.toml also requires packaging at build time. verified 2026-10-27
BDEPEND="
	>=dev-build/meson-1.6.0
	$(python_gen_cond_dep '
		>=dev-python/numpy-1.24.0[${PYTHON_USEDEP}]
		dev-python/packaging[${PYTHON_USEDEP}]
	')
"
