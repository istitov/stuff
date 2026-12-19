# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=standalone
# Since 1.8.0 upstream provides wheels through cp315 and requires
# Python <3.16. verified 2026-11-05
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1

MY_PN=${PN%-bin}
MY_PV=${PV}
MY_BASE="https://files.pythonhosted.org/packages"

DESCRIPTION="NVIDIA CUDA Tile Compiler (binary wheels)"
HOMEPAGE="
	https://pypi.org/project/cuda-tile/
"
SRC_URI="
	python_targets_python3_12? ( ${MY_BASE}/43/12/2585bb6bd91a7613a780aa2581d82a0c7728bda647a6593ebbf1e5de5b81/${MY_PN//-/_}-${MY_PV}-cp312-cp312-manylinux2014_x86_64.whl )
	python_targets_python3_13? ( ${MY_BASE}/c6/33/d226b85f9d0b42c3e659e55af6e996faa50c50108088ff0393595683e68a/${MY_PN//-/_}-${MY_PV}-cp313-cp313-manylinux2014_x86_64.whl )
	python_targets_python3_14? ( ${MY_BASE}/0b/07/7d7f4bced28539c17de931ac4c7166b872cade2b7850ed1049b57558786b/${MY_PN//-/_}-${MY_PV}-cp314-cp314-manylinux2014_x86_64.whl )
	python_targets_python3_15? ( ${MY_BASE}/cd/0f/f563bee9d711d55cec3ff9e1792e06ef7a5ab3bd833a2b2f0ee867d90325/${MY_PN//-/_}-${MY_PV}-cp315-cp315-manylinux2014_x86_64.whl )
"
S="${WORKDIR}"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="-* ~amd64"

# Upstream publishes only wheels; required through flashinfer-python.
RDEPEND="
	dev-python/typing-extensions[${PYTHON_USEDEP}]
	>=dev-util/nvidia-cuda-toolkit-13.2
	<dev-util/nvidia-cuda-toolkit-13.6
"

QA_PREBUILT="usr/lib/python3.*/site-packages/cuda/tile/*.so"

src_unpack() {
	# The wheels are installed as they are in python_compile.
	:
}

python_compile() {
	# The wheel carries the cutile-cache console script. Installing each
	# implementation straight into ${D} collides on /usr/bin; staging them
	# with distutils_wheel_install lets the eclass wrap the script with
	# python-exec. verified 2026-11-05
	local pyver=${EPYTHON#python}
	local cptag=cp${pyver//./}
	local whl="${MY_PN//-/_}-${MY_PV}-${cptag}-${cptag}-manylinux2014_x86_64.whl"
	[[ -f ${DISTDIR}/${whl} ]] || die "expected wheel ${whl} not found"
	distutils_wheel_install "${BUILD_DIR}/install" "${DISTDIR}/${whl}"
}
