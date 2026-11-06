# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Matplotlib Jupyter Extension"
HOMEPAGE="https://matplotlib.org/"
SRC_URI="$(pypi_sdist_url "${PN^}" "${PV}")"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	<dev-python/ipython-10[${PYTHON_USEDEP}]
	>=dev-python/ipywidgets-7.6.0[${PYTHON_USEDEP}]
	<dev-python/ipywidgets-9[${PYTHON_USEDEP}]
	>=dev-python/matplotlib-3.5.0[${PYTHON_USEDEP}]
	<dev-python/matplotlib-4[${PYTHON_USEDEP}]
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/pillow[${PYTHON_USEDEP}]
	<dev-python/traitlets-6[${PYTHON_USEDEP}]
"
BDEPEND="
	test? (
		dev-python/importlib-metadata[${PYTHON_USEDEP}]
		>=dev-python/nbval-0.11.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-9.0.2[${PYTHON_USEDEP}]
	)
"
EPYTEST_PLUGINS=( nbval )
distutils_enable_tests pytest

src_prepare() {
	# The source archive includes built frontend assets; avoid rebuilding with npm.
	grep -qF '[tool.hatch.build.hooks.jupyter-builder]' pyproject.toml ||
		die "jupyter-builder anchor moved"
	sed -i '/^\[tool\.hatch\.build\.hooks\.jupyter-builder/,/^\[/{/^\[tool\.hatch\.build\.hooks\.jupyter-builder/d;/^\[/!d}' \
		pyproject.toml || die
	distutils-r1_src_prepare
}

python_install_all() {
	distutils-r1_python_install_all

	# Wheel data paths are prefix-relative; system configuration belongs in /etc.
	local config_dir=jupyter/nbconfig/notebook.d
	dodir "/etc/${config_dir}"
	mv "${ED}/usr/etc/${config_dir}/jupyter-matplotlib.json" \
		"${ED}/etc/${config_dir}/" || die
	rmdir "${ED}/usr/etc/${config_dir}" "${ED}/usr/etc/jupyter/nbconfig" \
		"${ED}/usr/etc/jupyter" "${ED}/usr/etc" || die
}
