# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=9

MY_PN=${PN%*-bin}
MY_P=${MY_PN}-${PV}

DESCRIPTION="Ahead of Time (AOT) Triton Math Library (binary package)"
HOMEPAGE="https://github.com/ROCm/aotriton"

URI_PREFIX="https://github.com/ROCm/${MY_PN}/releases/download/${PV}"
SHIM_URI_PREFIX="${URI_PREFIX}/${MY_P}-manylinux_2_28_x86_64"
IMAGES_URI_PREFIX="${URI_PREFIX}/${MY_P}-images-amd"

# Fetch all small ROCm shims but unpack only the installed version. ROCm 10.0
# and 10.1 report HIP 7.15 and 7.16, so rename those shims to rocm10.0 and
# rocm10.1 for selection. gfx1250 has its own image. verified 2026-10-26
SRC_URI="
	${SHIM_URI_PREFIX}-rocm6.4-shared.tar.gz
	${SHIM_URI_PREFIX}-rocm7.0-shared.tar.gz
	${SHIM_URI_PREFIX}-rocm7.1-shared.tar.gz
	${SHIM_URI_PREFIX}-rocm7.2-shared.tar.gz
	${SHIM_URI_PREFIX}-rocm7.15-shared.tar.gz
		-> ${MY_P}-manylinux_2_28_x86_64-rocm10.0-shared.tar.gz
	${SHIM_URI_PREFIX}-rocm7.16-shared.tar.gz
		-> ${MY_P}-manylinux_2_28_x86_64-rocm10.1-shared.tar.gz

	amdgpu_targets_gfx90a? ( ${IMAGES_URI_PREFIX}-gfx90a.tar.gz )
	amdgpu_targets_gfx942? ( ${IMAGES_URI_PREFIX}-gfx942.tar.gz )
	amdgpu_targets_gfx950? ( ${IMAGES_URI_PREFIX}-gfx950.tar.gz )

	amdgpu_targets_gfx1100? ( ${IMAGES_URI_PREFIX}-gfx110x.tar.gz )
	amdgpu_targets_gfx1101? ( ${IMAGES_URI_PREFIX}-gfx110x.tar.gz )
	amdgpu_targets_gfx1102? ( ${IMAGES_URI_PREFIX}-gfx110x.tar.gz )
	amdgpu_targets_gfx1103? ( ${IMAGES_URI_PREFIX}-gfx110x.tar.gz )
	amdgpu_targets_gfx1150? ( ${IMAGES_URI_PREFIX}-gfx115x.tar.gz )
	amdgpu_targets_gfx1151? ( ${IMAGES_URI_PREFIX}-gfx115x.tar.gz )

	amdgpu_targets_gfx1200? ( ${IMAGES_URI_PREFIX}-gfx120x.tar.gz )
	amdgpu_targets_gfx1201? ( ${IMAGES_URI_PREFIX}-gfx120x.tar.gz )
	amdgpu_targets_gfx1250? ( ${IMAGES_URI_PREFIX}-gfx1250.tar.gz )
"
S="${WORKDIR}/${MY_PN}"

LICENSE="MIT"
SLOT="0/${PV%b}"

KEYWORDS="-* ~amd64"

IUSE_TARGETS=(
	gfx90a
	gfx942
	gfx950
	gfx1100
	gfx1101
	gfx1102
	gfx1103
	gfx1150
	gfx1151
	gfx1200
	gfx1201
	gfx1250
)
IUSE_TARGETS=( "${IUSE_TARGETS[@]/#/amdgpu_targets_}" )
IUSE="${IUSE_TARGETS[*]/#/+}"

RESTRICT="strip"
QA_PREBUILT="usr/lib*/libaotriton_v2.so.*"

# manylinux links glibc/gcc; xz decompresses kernels at runtime. HIP's subslot
# forces reinstall, while src_unpack checks this broad range against the sparse
# upstream shim set.
RDEPEND="
	!!sci-libs/aotriton
	sys-libs/glibc
	sys-devel/gcc
	app-arch/xz-utils
	>=dev-util/hip-6.4:=
	<dev-util/hip-11:=
"
# src_unpack picks the shim matching the HIP this builds against.
DEPEND="
	>=dev-util/hip-6.4:=
	<dev-util/hip-11:=
"

src_unpack() {
	# Identically structured shim archives overwrite each other; unpack one.
	local hippkg=$(best_version -d dev-util/hip)
	[[ -n ${hippkg} ]] ||
		die "HIP build dependency is missing; cannot select an AOTriton shim"
	local rocmver="$(ver_cut 1-2 "${hippkg#*hip-}")"
	# Upstream stopped this release's shims at rocm7.16 (ROCm 10.1); 0.15b
	# adds 7.17, but caffe2 2.15 pins <0.15. The shim only links
	# libamdhip64.so.7, which ROCm 10.2 keeps, so reuse the 10.1 shim there.
	# verified 2026-11-19
	if [[ ${rocmver} == 10.2 ]]; then
		ewarn "Using the ROCm 10.1 aotriton shim with ROCm 10.2 (no upstream 10.2 shim for ${PV})"
		rocmver=10.1
	fi
	local file shim_found=
	for file in ${A}; do
		if [[ ${file} == *-rocm${rocmver}-*.tar.gz ]]; then
			shim_found=1
			unpack "${file}"
		elif [[ ${file} == *-gfx*.tar.gz ]]; then
			unpack "${file}"
		fi
	done

	# Reject HIP versions omitted from upstream's sparse shim set.
	[[ -n ${shim_found} ]] ||
		die "no aotriton shim for dev-util/hip-${rocmver}; SRC_URI lists rocm6.4/7.0/7.1/7.2, rocm7.15 (as rocm10.0) and rocm7.16 (as rocm10.1)"
}

src_prepare() {
	default

	# The shims' CMake targets hold absolute paths into upstream's build tree;
	# point them at the installed files. verified 2027-01-02
	local prefix="/scratch/install/aotriton"
	local libdir="${EPREFIX}/usr/$(get_libdir)"
	local targets="${S}/lib/cmake/aotriton/aotriton-targets"
	sed -i \
		-e "s|${prefix}/lib/|${libdir}/|g" \
		-e "s|${prefix}|${EPREFIX}/usr|g" \
		"${targets}.cmake" "${targets}-release.cmake" || die
	grep -qF "\"${libdir}/libaotriton_v2.so" "${targets}-release.cmake" &&
		grep -qF "_IMPORT_PREFIX \"${EPREFIX}/usr\"" "${targets}.cmake" ||
		die "CMake target paths changed"
}

src_install() {
	doheader -r include/*

	insinto /usr/$(get_libdir)
	doins -r lib/*
}
