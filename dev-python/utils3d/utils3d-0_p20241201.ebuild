# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

# TRELLIS requires unreleased API from commit 9a4eb15e (2024-12-01).
COMMIT="9a4eb15e4021b67b12c460c7057d642626897ec8"

DESCRIPTION="Easy 3D geometry processing utilities for numpy and pytorch"
HOMEPAGE="https://github.com/EasternJournalist/utils3d"
SRC_URI="https://github.com/EasternJournalist/utils3d/archive/${COMMIT}.tar.gz -> ${P}.gh.tar.gz"
S="${WORKDIR}/${PN}-${COMMIT}"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

BDEPEND="
	>=dev-python/setuptools-61[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"
# moderngl is left out: only utils3d.numpy.rasterization imports it, and that
# module loads lazily on first use. verified 2026-11-27
RDEPEND="
	dev-python/numpy[${PYTHON_USEDEP}]
	dev-python/plyfile[${PYTHON_USEDEP}]
	dev-python/scipy[${PYTHON_USEDEP}]
"
