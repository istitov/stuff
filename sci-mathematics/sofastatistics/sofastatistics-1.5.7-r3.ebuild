# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )
PYTHON_REQ_USE="sqlite"

inherit desktop python-single-r1

DESCRIPTION="SOFA is a statistics, analysis, and reporting program"
HOMEPAGE="https://www.sofastatistics.com/ https://sourceforge.net/projects/sofastatistics/"
SRC_URI="https://sourceforge.net/projects/sofastatistics/files/${PN}/${PV}/sofastats-${PV}.tar.gz/download -> ${P}.tar.gz"
S="${WORKDIR}/sofastats-${PV}"

LICENSE="AGPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"

LANGS="br ca de en es fr gl hr it mn pt ru sl tr"
for lang in ${LANGS}; do
	IUSE+=" l10n_${lang}"
done

REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# The PostgreSQL backend uses only DB-API calls supported by Psycopg 3;
# src_prepare updates its import name.
RDEPEND="
	${PYTHON_DEPS}
	$(python_gen_cond_dep '
		dev-python/matplotlib[wxwidgets,${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/openpyxl[${PYTHON_USEDEP}]
		dev-python/pillow[${PYTHON_USEDEP}]
		dev-python/pymysql[${PYTHON_USEDEP}]
		dev-python/pypdf[${PYTHON_USEDEP}]
		dev-python/psycopg:0[${PYTHON_USEDEP}]
		dev-python/pyxdg[${PYTHON_USEDEP}]
		dev-python/wxpython[${PYTHON_USEDEP}]
	')
	app-text/ghostscript-gpl
"
DEPEND="${RDEPEND}"

pkg_setup() {
	python-single-r1_pkg_setup
}

src_prepare() {
	default
	# Use the packaged pypdf fork; this code needs only compatible PdfReader.
	sed -i -e 's/import PyPDF2 as pypdf/import pypdf/' \
		sofa_main/exporting/export_output_pdfs.py || die
	# Update the Psycopg 3 import name.
	sed -i -e 's/import psycopg2 as pg/import psycopg as pg/' \
		sofa_main/dbe_plugins/dbe_postgresql.py || die
}

src_install() {
	local lang
	for lang in ${LANGS}; do
		use "l10n_${lang}" || rm -rf "sofa_main/locale/${lang}"
	done
	insinto /usr/share/sofastats
	doins -r sofa_main/*
	exeinto /usr/share/sofastats
	doexe sofa_main/*.py*
	doexe sofa_main/*/*.py*
	# Upstream starts the module from its package parent, not as a script.
	newbin - sofastats <<-EOF
		#!/bin/sh
		cd "${EPREFIX}/usr/share" || exit 1
		exec "${PYTHON}" -m sofastats.start "\$@"
	EOF
	make_desktop_entry sofastats ${PN} /usr/share/sofastats/images/sofa_32x32.ico "Science;"
}

pkg_postinst() {
	elog
	elog "PDF export requires the external wkhtmltopdf executable."
	elog "Image export from PDF also uses ImageMagick's convert."
	elog
}
