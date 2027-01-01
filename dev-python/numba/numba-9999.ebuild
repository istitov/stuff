# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 git-r3 optfeature

DESCRIPTION="NumPy-aware dynamic Python compiler using LLVM"
HOMEPAGE="https://numba.pydata.org/
	https://github.com/numba/numba"
EGIT_REPO_URI="https://github.com/numba/numba.git"

LICENSE="0BSD BSD BSD-2 HPND MIT NVIDIA-CUDA PSF-2 PYTHON"
SLOT="0"
IUSE+=" openmp threads"
RESTRICT="bindist"

DEPEND+="
	>=dev-python/numpy-1.11[${PYTHON_USEDEP}]
	threads? ( >=dev-cpp/tbb-2021.6:= )
"
RDEPEND+="
	~dev-python/llvmlite-9999[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.22.3[${PYTHON_USEDEP}]
	threads? ( >=dev-cpp/tbb-2021.6:= )
"
BDEPEND+="
	>=dev-python/numpy-1.11[${PYTHON_USEDEP}]
"

# Preserve explicit CUDA locations before falling back to Gentoo's toolkit.
PATCHES=( "${FILESDIR}/${PN}-0.68.0-gentoo-cuda-path.patch" )

distutils_enable_tests unittest

pkg_setup() {
	# Shown before the build too, so it is in the build log of users whose
	# test phase or first import fails on a stale llvmlite-9999; numba
	# checks the llvmlite version at import, not while compiling.
	# verified 2026-12-28
	ewarn "numba-9999 builds upstream main and needs an equally current"
	ewarn "dev-python/llvmlite-9999; with an older one numba fails at import"
	ewarn "or in its tests. Update both together:"
	ewarn "  emerge --oneshot dev-python/llvmlite dev-python/numba"

	if ! use openmp; then
		export NUMBA_DISABLE_OPENMP=1
	else
		unset NUMBA_DISABLE_OPENMP
	fi
	if ! use threads; then
		export NUMBA_DISABLE_TBB=1
	else
		unset NUMBA_DISABLE_TBB
		export TBBROOT="${EPREFIX}/usr"
	fi
}

python_test() {
	cd "${BUILD_DIR}/install$(python_get_sitedir)" || die
	"${EPYTHON}" -m numba.runtests -v \
		numba.tests.test_import \
		numba.tests.test_llvm_version_check \
		numba.tests.test_usecases || die "tests failed for ${EPYTHON}"
}

pkg_postinst() {
	optfeature "compile CUDA code" dev-util/nvidia-cuda-toolkit

	elog "numba-9999 builds upstream main and expects an equally current"
	elog "dev-python/llvmlite-9999. Portage does not rebuild llvmlite when"
	elog "numba is updated, so update both together, for example:"
	elog "  emerge --oneshot dev-python/llvmlite dev-python/numba"
	elog "app-portage/smart-live-rebuild (emerge @smart-live-rebuild) rebuilds"
	elog "every live package whose upstream has moved."
}
