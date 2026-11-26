# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake-multilib git-r3 java-pkg-opt-2 toolchain-funcs

DESCRIPTION="MMX, SSE, and SSE2 SIMD accelerated JPEG library"
HOMEPAGE="https://libjpeg-turbo.org/ https://github.com/libjpeg-turbo/libjpeg-turbo"
EGIT_REPO_URI="https://github.com/libjpeg-turbo/${PN}.git"
SRC_URI="https://snapshot.debian.org/archive/debian/20131204T043919Z/pool/main/libj/libjpeg8/libjpeg8_8d-2.debian.tar.gz"

LICENSE="BSD IJG ZLIB java? ( GPL-2-with-classpath-exception )"
SLOT="0/0.2"
IUSE="cpu_flags_arm_neon java static-libs test"
RESTRICT="!test? ( test )"

ASM_DEPEND="|| ( dev-lang/nasm dev-lang/yasm )"
DEPEND="java? ( >=virtual/jdk-1.8:*[-headless-awt] )"
RDEPEND="java? ( >=virtual/jre-1.8:* )"
BDEPEND="
	amd64? ( ${ASM_DEPEND} )
	x86? ( ${ASM_DEPEND} )
	x64-macos? ( ${ASM_DEPEND} )
"

MULTILIB_WRAPPED_HEADERS=( /usr/include/jconfig.h )

src_unpack() {
	git-r3_src_unpack
	unpack "${A}"
}

src_prepare() {
	local FILE
	ln -snf ../debian/extra/*.c . || die

	for FILE in ../debian/extra/*.c; do
		FILE=${FILE##*/}
		cat >> CMakeLists.txt <<-EOF || die
		add_executable(${FILE%.c} ${FILE})
		install(TARGETS ${FILE%.c})
		EOF
	done

	cmake_src_prepare
	java-pkg-opt-2_src_prepare
}

multilib_src_configure() {
	if multilib_is_native_abi && use java ; then
		export JAVAFLAGS="$(java-pkg_javac-args)"
		export JAVACFLAGS="$(java-pkg_javac-args)"
		export JNI_CFLAGS="$(java-pkg_get-jni-cflags)"
	fi

	local mycmakeargs=(
		-DCMAKE_INSTALL_DEFAULT_DOCDIR="${EPREFIX}/usr/share/doc/${PF}"
		-DENABLE_STATIC="$(usex static-libs)"
		-DWITH_JAVA="$(multilib_native_usex java)"
		-DWITH_TESTS="$(usex test)"
	)

	# Disable SIMD without NEON to avoid ARM ABI failures (bug 792810).
	if use arm || use arm64; then
		mycmakeargs+=(
			-DWITH_SIMD=$(usex cpu_flags_arm_neon)
			-DNEON_INTRINSICS=$(usex cpu_flags_arm_neon)
		)
	fi

	# Select the expected floating-point mode (upstream issue 597).
	if use loong; then
		mycmakeargs+=(
			-DFLOATTEST=fp-contract
		)
	fi
	# The x86_64 default expects no FMA for the 12-bit C float path, but
	# CFLAGS such as -march=alderlake let the compiler contract into FMA.
	# verified 2026-11-27
	if [[ ${ABI} == amd64 && " ${CFLAGS} " != *" -ffp-contract=off "* ]] &&
		$(tc-getCC) ${CFLAGS} -E -dM - </dev/null | grep -q '__FMA__'; then
		mycmakeargs+=(
			-DFLOATTEST12=fp-contract
		)
	fi

	# Prefer installed yasm over a host nasm, especially on Prefix.
	if has_version -b dev-lang/yasm && ! has_version -b dev-lang/nasm; then
		mycmakeargs+=(
			-DCMAKE_ASM_NASM_COMPILER=$(type -P yasm)
		)
	fi

	cmake_src_configure
}

multilib_src_install() {
	cmake_src_install

	if multilib_is_native_abi && use java ; then
		rm -rf "${ED}"/usr/classes || die
		java-pkg_dojar java/turbojpeg.jar
	fi
}

multilib_src_install_all() {
	find "${ED}" -type f -name '*.la' -delete || die

	local -a DOCS=( README.md ChangeLog.md )
	einstalldocs

	newdoc "${WORKDIR}"/debian/changelog changelog.debian
	dobin "${WORKDIR}"/debian/extra/exifautotran
	doman "${WORKDIR}"/debian/extra/*.[0-9]*

	if use java; then
		newdoc java/README.md README-java.md

		docinto html/java
		dodoc -r java/doc/.
	fi
}
