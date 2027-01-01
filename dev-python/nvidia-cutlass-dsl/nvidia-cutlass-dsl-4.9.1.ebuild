# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=no
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1

MY_WHEEL="${PN//-/_}-${PV}-py3-none-any.whl"

DESCRIPTION="NVIDIA CUTLASS Python DSL — metapackage for libs-base + libs-cu13"
HOMEPAGE="
	https://github.com/NVIDIA/cutlass
	https://docs.nvidia.com/cutlass/
	https://pypi.org/project/nvidia-cutlass-dsl/
"
SRC_URI="
	https://files.pythonhosted.org/packages/bb/bd/c1702e2fa7fd6be10f147880ee848e47ae81447ff3d13fbb524151feb9d6/${MY_WHEEL}
"
S="${WORKDIR}"

LICENSE="NVIDIA-CUTLASS"
SLOT="0"
KEYWORDS="~amd64"
RESTRICT="bindist mirror"

# Select the packaged cu13 backend in place of upstream's default cu12 backend,
# nvidia-cutlass-dsl-libs-cu12, which is not packaged. verified 2026-12-03
RDEPEND="
	~dev-python/nvidia-cutlass-dsl-libs-base-${PV}[${PYTHON_USEDEP}]
	~dev-python/nvidia-cutlass-dsl-libs-cu13-${PV}[${PYTHON_USEDEP}]
"
BDEPEND="$(python_gen_cond_dep '
	dev-python/installer[${PYTHON_USEDEP}]
')"

src_unpack() {
	mkdir -p "${S}/wheel" || die
	cp "${DISTDIR}/${MY_WHEEL}" "${S}/wheel/" || die
}

python_install() {
	${EPYTHON} -m installer --destdir="${D}" "${S}/wheel/${MY_WHEEL}" || die

	# Match the metadata to the packaged backend: require libs-cu13, not the
	# unpackaged libs-cu12, so that pip check is clean. RECORD may leave the
	# hash of the edited file empty. verified 2026-12-28
	local di="${D}$(python_get_sitedir)/${PN//-/_}-${PV}.dist-info"
	sed -i \
		-e "s/^Requires-Dist: nvidia-cutlass-dsl-libs-cu12==${PV};.*/Requires-Dist: nvidia-cutlass-dsl-libs-cu13==${PV}/" \
		-e '/^Requires-Dist: nvidia-cutlass-dsl-libs-cu13==.*extra == "cu13"/d' \
		"${di}/METADATA" || die
	sed -i -e "s|^\(${PN//-/_}-${PV}\.dist-info/METADATA\),.*|\1,,|" \
		"${di}/RECORD" || die
	if grep -q "^Requires-Dist: nvidia-cutlass-dsl-libs-cu12" "${di}/METADATA"; then
		die "libs-cu12 still required"
	fi
}
