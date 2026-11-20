# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=no
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )
inherit distutils-r1

DESCRIPTION="Optimized compute kernels for ComfyUI"
HOMEPAGE="https://github.com/Comfy-Org/comfy-kitchen"
# No sdist. cuda selects the host architecture's abi3 CUDA/Triton wheel;
# otherwise install the portable eager/Triton wheel. Per-arch URLs protect
# arm64 imports. verified 2026-09-30
SRC_URI="
	cuda? (
		amd64? ( https://files.pythonhosted.org/packages/11/8b/672ecbe36e5e59c559fb8f7ffcce935e283184b08a88313da99d3d3cc0d9/comfy_kitchen-${PV}-cp312-abi3-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl )
		arm64? ( https://files.pythonhosted.org/packages/49/e3/f6738af148e634075e41c6b96b007aa2d6bd670d3d484a157f14526f8bb5/comfy_kitchen-${PV}-cp312-abi3-manylinux_2_26_aarch64.manylinux_2_28_aarch64.whl )
	)
	!cuda? ( https://files.pythonhosted.org/packages/98/50/25c120039731b874daeec5aa771e0787a8acd074aeb2a3354e005a91f067/comfy_kitchen-${PV}-py3-none-any.whl )
"
S="${WORKDIR}"

# Wheel LICENSE and classifier specify Apache-2.0. verified 2026-09-30
LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="-* ~amd64 ~arm64"
IUSE="cuda"
RESTRICT="bindist mirror strip"

RDEPEND="sci-ml/pytorch[${PYTHON_SINGLE_USEDEP},cuda(-)?]"

BDEPEND="$(python_gen_cond_dep '
	dev-python/installer[${PYTHON_USEDEP}]
	cuda? ( dev-python/wheel[${PYTHON_USEDEP}] )
')
	cuda? ( dev-util/patchelf )
"

QA_PREBUILT="usr/lib/python3.*/site-packages/comfy_kitchen/*"

# ComfyUI unconditionally uses apply_rope; the package also supplies FP8/FP4.

src_unpack() {
	cp "${DISTDIR}/${A}" "${WORKDIR}/" || die
}

src_compile() { :; }

python_install() {
	local wheel="${WORKDIR}/${A}"
	if use cuda; then
		local unpacked="${T}/wheel/comfy_kitchen-${PV}"
		"${EPYTHON}" -m wheel unpack -d "${T}/wheel" "${wheel}" || die
		# Only the amd64 wheel also ships a HIP backend.
		if use amd64; then
			rm "${unpacked}/comfy_kitchen/backends/hip/_C.abi3.so" || die
		fi
		patchelf --remove-rpath "${unpacked}/comfy_kitchen/backends/cuda/_C.abi3.so" || die
		# Regenerate RECORD after changing the native payload.
		"${EPYTHON}" -m wheel pack -d "${T}/wheel" "${unpacked}" || die
		local wheels=( "${T}"/wheel/*.whl )
		[[ ${#wheels[@]} == 1 && -f ${wheels[0]} ]] || die "Expected one repacked wheel"
		wheel=${wheels[0]}
	fi
	"${EPYTHON}" -m installer --destdir="${D}" "${wheel}" || die
	python_optimize
}
