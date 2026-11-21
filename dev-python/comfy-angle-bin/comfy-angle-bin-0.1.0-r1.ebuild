# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=no
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1

MY_WHEEL="comfy_angle-${PV}-py3-none-manylinux_2_28_x86_64.whl"

DESCRIPTION="Redistributable ANGLE libraries for ComfyUI"
HOMEPAGE="
	https://github.com/Comfy-Org/comfy-angle
	https://pypi.org/project/comfy-angle/
"
SRC_URI="https://files.pythonhosted.org/packages/94/79/09033953c3f2ef3d31e7cd626e01db9cdd2760a50bb22b83fa6aef32561e/${MY_WHEEL}"
S=${WORKDIR}

LICENSE="BSD MIT"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="strip"

RDEPEND="
	media-libs/vulkan-loader
	x11-libs/libX11
	x11-libs/libXext
	x11-libs/libxcb
"

# installer is multi-impl despite this ebuild's single implementation.
BDEPEND="$(python_gen_cond_dep '
	dev-python/installer[${PYTHON_USEDEP}]
')"

QA_PREBUILT="usr/lib/python3.*/site-packages/comfy_angle/libs/*"

src_unpack() {
	:
}

src_install() {
	${EPYTHON} -m installer --destdir="${D}" "${DISTDIR}/${MY_WHEEL}" || die
	# The Electron ANGLE binary looks beside itself for the Vulkan loader.
	local sitedir=$(python_get_sitedir)
	dosym -r "/usr/$(get_libdir)/libvulkan.so.1" "${sitedir#${EPREFIX}}/comfy_angle/libs/libvulkan.so.1"
	python_optimize
}
