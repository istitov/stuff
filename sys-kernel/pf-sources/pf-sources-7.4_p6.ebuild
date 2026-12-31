# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

ETYPE="sources"

# pf already includes experimental genpatches.
K_EXP_GENPATCHES_NOUSE="1"

# pf already includes vanilla updates; non-1 bumps add only important fixes.
K_GENPATCHES_VER="2"

# -pf patch set already sets EXTRAVERSION to kernel Makefile.
K_NOSETEXTRAVERSION="1"

# pf-sources is not officially supported/covered by the Gentoo security team.
K_SECURITY_UNSUPPORTED="1"

# Use only base and extras; pf includes experimental.
K_WANT_GENPATCHES="base extras"

SHPV="${PV/_p*/}"

PFPV="${PV/_p/-pf}"

inherit kernel-2 optfeature
detect_version

DESCRIPTION="Linux kernel fork that includes the pf-kernel patchset and Gentoo's genpatches"
HOMEPAGE="https://pfkernel.natalenko.name/
	https://dev.gentoo.org/~alicef/genpatches/"
SRC_URI="https://codeberg.org/pf-kernel/linux/archive/v${PFPV}.tar.gz -> linux-${PFPV}.tar.gz
	https://distfiles.gentoo.org/pub/proj/kernel/genpatches/genpatches-${SHPV}-${K_GENPATCHES_VER}.base.tar.xz
	https://distfiles.gentoo.org/pub/proj/kernel/genpatches/genpatches-${SHPV}-${K_GENPATCHES_VER}.extras.tar.xz"

S="${WORKDIR}/linux-${PFPV}"

KEYWORDS="~amd64 ~arm64 ~ppc ~ppc64 ~x86"

K_EXTRAEINFO="For more info on pf-sources and details on how to report problems,
	see: ${HOMEPAGE}."

pkg_setup() {
	ewarn ""
	ewarn "${PN} is *not* supported by the Gentoo Kernel Project in any way."
	ewarn "If you need support, please contact the pf developers directly."
	ewarn "Do *not* open bugs in Gentoo's bugzilla unless you have issues with"
	ewarn "the ebuilds. Thank you."
	ewarn ""

	kernel-2_pkg_setup
}

src_unpack() {
	# The Codeberg archive contains full sources; bypass kernel-2 unpack logic.
	unpack ${A}

	mv linux linux-${PFPV} || die "Failed to move source directory"
}

src_prepare() {
	# Drop vanilla updates already present in pf before applying remaining patches.
	if [[ ${K_GENPATCHES_VER} -ne 1 ]]; then
		find "${WORKDIR}"/ -type f -name '10*linux*patch' -delete ||
			die "Failed to delete vanilla linux patches in src_prepare."
	fi

	# 7.4-pf6 already checks the MT7921 CLC index in mt7921_load_clc().
	# Skip the duplicate check from genpatches. Verified 2026-12-31.
	rm "${WORKDIR}/2400_mt7921_fix-arr-indx-oob-in-mt7921-load-clc.patch" || die

	# Match only genpatches context to pf's sysctl, AMD, prctl
	# and libbpf changes. Keep the patch payloads intact. Verified 2026-12-31.
	sed -i 's/^ static struct ctl_table namei_sysctls/ static const struct ctl_table namei_sysctls/' \
		"${WORKDIR}"/1510_*.patch || die
	# 7.4 checks HYPERVISOR here. Patch 1715 checks a separate Xen PV flag.
	sed -i 's/^ \tif (!cpu_feature_enabled(X86_FEATURE_ZEN))$/ \t    cpu_feature_enabled(X86_FEATURE_HYPERVISOR))/' \
		"${WORKDIR}"/1715_*.patch || die
	sed -i \
		-e 's/^ \tcase PR_SET_VMA:/ \tcase PR_PPC_GET_DEXCR:/' \
		-e 's/^ \t\terror = prctl_set_vma(arg2, arg3, arg4, arg5);/ \t\tif (arg3 || arg4 || arg5)/' \
		"${WORKDIR}"/1730_*.patch || die
	sed -i \
		-e 's/^   CFLAGS := -g -O2/ LIB_FILE\t= libbpf.a libbpf.so*/' \
		-e 's/^ endif$/ PC_FILE\t\t= libbpf.pc/' \
		"${WORKDIR}"/2991_*.patch || die

	# kernel-2_src_prepare does not apply PATCHES.
	eapply -F0 "${WORKDIR}"/*.patch
	default
}

pkg_postinst() {
	# Override the misdetected directory name (Gentoo bug 862534).
	local KV_FULL="${PFPV}"
	kernel-2_pkg_postinst

	optfeature "userspace KSM helper" sys-process/uksmd
}

pkg_postrm() {
	# Likewise for removal (Gentoo bug 862534).
	local KV_FULL="${PFPV}"
	kernel-2_pkg_postrm
}
