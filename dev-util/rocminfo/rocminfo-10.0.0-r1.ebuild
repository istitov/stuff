# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
inherit cmake python-r1

if [[ ${PV} == *9999 ]] ; then
	EGIT_REPO_URI="https://github.com/ROCm/rocminfo/"
	inherit git-r3
else
	# Component assets moved from rocm-* to therock-X.Y after 7.2.4.
	SRC_URI="https://github.com/ROCm/rocm-systems/releases/download/therock-$(ver_cut 1-2)/${PN}.tar.gz -> ${P}.tar.gz"
	KEYWORDS="~amd64"
	S="${WORKDIR}/rocminfo"
fi

DESCRIPTION="ROCm Application for Reporting System Info"
HOMEPAGE="https://github.com/ROCm/rocm-systems/tree/develop/projects/rocminfo"
LICENSE="UoI-NCSA"
SLOT="0/$(ver_cut 1-2)"

RDEPEND="dev-libs/rocr-runtime:${SLOT}
	${PYTHON_DEPS}"
DEPEND="${RDEPEND}"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

src_prepare() {
	# Guard both rewrites because sed succeeds on stale anchors.
	# verified 2026-08-29
	grep -q 'CPACK_RESOURCE_FILE_LICENSE' CMakeLists.txt ||
		die "CPACK_RESOURCE_FILE_LICENSE anchor moved"
	sed -e "/CPACK_RESOURCE_FILE_LICENSE/d" -i CMakeLists.txt || die

	grep -q 'num_change_since_prev_pkg(' cmake_modules/utils.cmake ||
		die "num_change_since_prev_pkg anchor moved"
	sed -e "/num_change_since_prev_pkg(/cset(NUM_COMMITS 0)" \
		-i cmake_modules/utils.cmake || die # Avoid git lookup
	# rocm_agent_enumerator runs rocminfo from its own directory, but it is
	# installed under python-exec, which has none, so "-name" printed nothing
	# and FlyDSL fell back to compiling for gfx942. verified 2026-11-29
	sed -e "s:os.path.join(CWD, \"rocminfo\"):\"${EPREFIX}/usr/bin/rocminfo\":" \
		-i rocm_agent_enumerator || die
	grep -q "\"${EPREFIX}/usr/bin/rocminfo\"" rocm_agent_enumerator || die
	cmake_src_prepare
}

src_configure() {
	local mycmakeargs=( -DROCRTST_BLD_TYPE=Release )
	cmake_src_configure
}

src_install() {
	cmake_src_install
	rm "${ED}/usr/bin/rocm_agent_enumerator" || die
	python_foreach_impl python_doexe rocm_agent_enumerator "${BUILD_DIR}"/rocm_agent_enumerator
}
