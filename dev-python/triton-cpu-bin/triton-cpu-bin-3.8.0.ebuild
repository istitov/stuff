# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# vLLM's x86_64 CPU requirements select cp312-abi3 for Python >=3.12.
# The wheel's Requires-Python excludes Python 3.15.
PYTHON_COMPAT=( python3_{12..14} )

inherit python-r1

MY_WHEEL="triton-${PV}+cpu-cp312-abi3-manylinux_2_27_x86_64.manylinux_2_28_x86_64.whl"

DESCRIPTION="Triton compiler with the CPU backend for vLLM (binary wheel)"
HOMEPAGE="https://github.com/triton-lang/triton-cpu"
SRC_URI="https://github.com/triton-lang/triton-cpu/releases/download/v${PV}/${MY_WHEEL}"
S=${WORKDIR}

# The CPU fork still ships LLVM/MLIR, SLEEF and the GPU backends, including
# NVIDIA cuobjdump, nvdisasm, ptxas and CUPTI. Verified 2026-12-31.
LICENSE="MIT Apache-2.0-with-LLVM-exceptions UoI-NCSA Boost-1.0 NVIDIA-CUDA"
SLOT="0"
KEYWORDS="-* ~amd64"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"
RESTRICT="bindist mirror strip"

# All three providers install the same Python package and console scripts.
RDEPEND="
	${PYTHON_DEPS}
	virtual/zlib:=
	!dev-python/triton
	!dev-python/triton-bin
"
BDEPEND="
	dev-util/patchelf
	${PYTHON_DEPS}
	dev-python/installer[${PYTHON_USEDEP}]
"

QA_PREBUILT="usr/lib/python3.*/site-packages/triton/*"

src_unpack() {
	# installer consumes the original wheel.
	:
}

src_install() {
	python_foreach_impl install_wheel
}

install_wheel() {
	${EPYTHON} -m installer --no-compile-bytecode --destdir="${D}" "${DISTDIR}/${MY_WHEEL}" || die
	# Match triton-bin: retain the profiler modules without unversioned scripts.
	rm -f "${ED}"/usr/bin/proton "${ED}"/usr/bin/proton-viewer || die
	# The wheel's plugin RUNPATH ends in an empty entry and points to
	# upstream build directories. Use the adjacent installed library.
	local plugin
	for plugin in "${D}$(python_get_sitedir)"/triton/plugins/libMLIRDialectPlugin.so*; do
		patchelf --set-rpath '$ORIGIN/../_C' "${plugin}" || die
	done
	python_optimize || die
}
