# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=no
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )
inherit distutils-r1 optfeature

DESCRIPTION="Optimized compute kernels for ComfyUI"
HOMEPAGE="https://github.com/Comfy-Org/comfy-kitchen"
# No sdist. cuda selects the host architecture's abi3 CUDA/Triton wheel;
# otherwise install the portable eager/Triton wheel. Per-arch URLs protect
# arm64 imports. verified 2026-09-30
SRC_URI="
	cuda? (
		amd64? ( https://files.pythonhosted.org/packages/b2/da/8a9948ca4fe3f9307e8cd3bd71f8aec6a85ac301d49f3aae3af5e7dbfc4b/comfy_kitchen-${PV}-cp312-abi3-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl )
		arm64? ( https://files.pythonhosted.org/packages/0c/ec/1c624b4c90db4920cefec15fe9c06ba55093012d23b6455013f3f74f29ec/comfy_kitchen-${PV}-cp312-abi3-manylinux_2_26_aarch64.manylinux_2_28_aarch64.whl )
	)
	!cuda? ( https://files.pythonhosted.org/packages/a1/75/85c7892fc46df861413b2abee709a58b3df9be2a7acf56ce588c0d619c4c/comfy_kitchen-${PV}-py3-none-any.whl )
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

pkg_postinst() {
	# 0.2.43 adds a TileLang backend for LoRA/LoHa/LoKr/OFT adapter
	# kernels; it registers only with tilelang and an NVIDIA GPU, and the
	# other backends serve those ops otherwise. verified 2026-12-10
	optfeature "TileLang adapter kernels on NVIDIA GPUs" ">=dev-python/tilelang-0.1.15"
}
