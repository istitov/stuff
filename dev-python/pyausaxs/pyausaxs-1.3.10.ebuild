# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Python wrapper around the AUSAXS C++ SAXS library"
HOMEPAGE="
	https://github.com/AUSAXS/pyAUSAXS
	https://pypi.org/project/pyausaxs/
"

LICENSE="LGPL-3+"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

RDEPEND="
	~sci-libs/ausaxs-${PV}
	>=dev-python/numpy-1.20.0[${PYTHON_USEDEP}]
"
# Since 1.3.4 tests/test_gui_core.py imports pyausaxs.gui.core.structure,
# whose plotting module imports matplotlib at load time. verified 2026-11-05
BDEPEND="
	test? ( >=dev-python/matplotlib-3.7[${PYTHON_USEDEP}] )
"

src_prepare() {
	distutils-r1_src_prepare

	# Source releases have no bundled backend; use Gentoo's multilib path.
	sed -i -e \
		"s|Path(sys.prefix) / \"lib\" / (\"libausaxs\" + ext)|Path(\"${EPREFIX}/usr/$(get_libdir)/libausaxs\" + ext)|" \
		pyausaxs/loader.py || die "libdir sed failed"
}

EPYTEST_PLUGINS=()
EPYTEST_IGNORE=(
	# The sdist omits tests/helpers.py and tests/files/.
	tests/test_fit.py
	tests/test_histogram_debye.py
	tests/test_io.py
	tests/test_misc.py
	tests/test_molecule.py
)
EPYTEST_DESELECT=(
	# Reads tests/files/2epe.pdb, which the sdist omits. verified 2026-11-07
	tests/test_shape.py::test_shape_debye_default_q
	# These read the same file. verified 2026-12-11
	tests/test_amplitude.py::test_amplitude_default_axis
	tests/test_amplitude.py::test_amplitude_userq
)
distutils_enable_tests pytest

pkg_postinst() {
	optfeature "plotting fit results" ">=dev-python/matplotlib-3.7"
	optfeature "curve-fit helpers in the plotting module" ">=dev-python/scipy-1.10"
}
