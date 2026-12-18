# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Jupyter notebooks as Markdown documents, Julia, Python or R scripts"
HOMEPAGE="
	https://jupytext.org/
	https://github.com/jupytext/jupytext
	https://pypi.org/project/jupytext/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/markdown-it-py-1.0[${PYTHON_USEDEP}]
	dev-python/mdit-py-plugins[${PYTHON_USEDEP}]
	dev-python/nbformat[${PYTHON_USEDEP}]
	dev-python/packaging[${PYTHON_USEDEP}]
	dev-python/pyyaml[${PYTHON_USEDEP}]
"
# hatch-jupyter-builder and jupyter-builder are upstream's
# build-system.requires. The npm hook they provide is off by default, so the
# JupyterLab extension is installed prebuilt from the sdist. The test
# modules import the Jupyter server-side packages directly.
BDEPEND="
	>=dev-python/hatch-jupyter-builder-0.5[${PYTHON_USEDEP}]
	>=dev-python/jupyter-builder-1.0.0[${PYTHON_USEDEP}]
	test? (
		dev-python/jupyter-client[${PYTHON_USEDEP}]
		dev-python/jupyter-server[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-asyncio )
EPYTEST_XDIST=1
# tests/external is upstream's test-external group: it needs black, isort,
# flake8, autopep8, gitpython, pre-commit and marimo. The rest passes.
# verified 2026-12-18
EPYTEST_IGNORE=( tests/external )
distutils_enable_tests pytest

src_install() {
	distutils-r1_src_install
	# hatch shared-data puts the server-extension config under /usr/etc.
	mv "${ED}"/usr/etc "${ED}"/etc || die
}

pkg_postinst() {
	optfeature "paired notebooks in Jupyter (contents manager)" dev-python/jupyter-server
	optfeature "Pandoc Markdown notebooks" app-text/pandoc-cli
}
