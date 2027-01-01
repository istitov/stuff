# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

inherit meson linux-info python-r1

DESCRIPTION="C library and tools for interacting with the linux GPIO character device"
HOMEPAGE="https://git.kernel.org/pub/scm/libs/libgpiod/libgpiod.git/"
SRC_URI="https://mirrors.edge.kernel.org/pub/software/libs/libgpiod/${P}.tar.xz"

LICENSE="LGPL-2.1+ GPL-2+ CC-BY-SA-4.0"
# Reflects the ABI of libgpiod.so
SLOT="0/3"
KEYWORDS="~amd64 ~arm ~arm64 ~riscv ~x86"
IUSE="cxx dbus introspection +glib python static-libs +tools test"
REQUIRED_USE="introspection? ( glib ) python? ( ${PYTHON_REQUIRED_USE} )"
RESTRICT="!test? ( test )"

COMMON_DEPEND="
	python? ( ${PYTHON_DEPS} )
	dbus? (
		>=dev-libs/glib-2.80
		dev-libs/libgudev
	)
	glib? (
		>=dev-libs/glib-2.80
	)
	tools? (
		dev-libs/libedit
	)
"
RDEPEND="
	${COMMON_DEPEND}
	dbus? (
		sys-apps/dbus
	)
"
DEPEND="
	${COMMON_DEPEND}
	introspection? (
		dev-libs/gobject-introspection
	)
	test? (
		>=dev-libs/glib-2.80
		>=sys-apps/kmod-18
		>=sys-apps/util-linux-2.33.1
		>=virtual/libudev-215
		cxx? (
			>=dev-cpp/catch-3.0:0
		)
	)
"
BDEPEND="
	python? (
		${PYTHON_DEPS}
		$(python_gen_any_dep '
			>=dev-python/setuptools-77[${PYTHON_USEDEP}]
			dev-python/packaging[${PYTHON_USEDEP}]
		')
	)
	sys-apps/help2man
	dbus? (
		>=dev-util/glib-utils-2.80
		>=dev-util/gdbus-codegen-2.80
	)
	glib? (
		>=dev-util/glib-utils-2.80
	)
	introspection? (
		dev-libs/gobject-introspection
	)
"

PATCHES=( "${FILESDIR}/${P}-python-interpreters.patch" )

python_check_deps() {
	python_has_version -b ">=dev-python/setuptools-77[${PYTHON_USEDEP}]" &&
		python_has_version -b "dev-python/packaging[${PYTHON_USEDEP}]"
}

pkg_setup() {
	CONFIG_CHECK="~GPIO_CDEV_V1"
	linux-info_pkg_setup
}

src_configure() {
	local emesonargs=(
		$(meson_feature test tests)
		$(meson_feature tools)
		$(meson_feature tools gpioset-interactive)
		$(meson_feature cxx bindings-cxx)
		$(meson_feature python bindings-python)
		$(meson_feature dbus)
		$(meson_feature glib bindings-glib)
		$(meson_feature introspection)
		-Dexamples=enabled
		-Dbindings-rust=disabled
		-Dprofiling=false
	)

	if use python; then
		local interpreters=""
		collect_interpreter() { interpreters+="${interpreters:+,}${PYTHON}"; }
		python_foreach_impl collect_interpreter
		emesonargs+=( "-Dpython-interpreters=${interpreters}" )
	fi
	meson_src_configure
}

src_compile() {
	meson_src_compile
	if use python; then
		python_setup
		cd "${S}/bindings/python" || die
		mkdir -p "${T}/python-metadata" || die
		env -u LIBGPIOD_VERSION LINK_SYSTEM_LIBGPIOD=1 "${PYTHON}" -c '
import sys
from setuptools.build_meta import prepare_metadata_for_build_wheel
prepare_metadata_for_build_wheel(sys.argv[1])
' "${T}/python-metadata" || die
	fi
}

install_binding_metadata() {
	local sitedir
	sitedir=$(python_get_sitedir) || die
	insinto "${sitedir#"${EPREFIX}"}"
	doins -r "${1}"
}

src_install() {
	meson_src_install
	if use python; then
		local metadata=( "${T}"/python-metadata/*.dist-info )
		[[ ${#metadata[@]} == 1 && -f ${metadata[0]}/METADATA ]] || die "Missing binding metadata"
		python_foreach_impl install_binding_metadata "${metadata[0]}"
	fi

	# -Ddefault_library=shared is ignored
	if ! use static-libs; then
		find "${ED}" -name '*.a' -delete || die
	fi
}
