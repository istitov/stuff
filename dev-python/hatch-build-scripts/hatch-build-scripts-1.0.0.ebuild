# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Hatch plugin to run build scripts and bundle their artifacts"
HOMEPAGE="
	https://github.com/rmorshea/hatch-build-scripts
	https://pypi.org/project/hatch-build-scripts/
"

TEST_COMMIT=b45b87c333ac8e8338203d9dc3cc1212314434ea
TEST_URI="https://raw.githubusercontent.com/rmorshea/hatch-build-scripts/${TEST_COMMIT}/tests"
SRC_URI+=" test? (
	${TEST_URI}/test_plugin.py -> ${P}-test_plugin.py
	${TEST_URI}/utils.py -> ${P}-test_utils.py
)"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"

RDEPEND="
	dev-python/hatchling[${PYTHON_USEDEP}]
	dev-python/pathspec[${PYTHON_USEDEP}]
"

BDEPEND="test? ( dev-python/toml[${PYTHON_USEDEP}] )"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	if use test; then
		mkdir -p tests || die
		touch tests/__init__.py || die
		cp "${DISTDIR}/${P}-test_plugin.py" tests/test_plugin.py || die
		cp "${DISTDIR}/${P}-test_utils.py" tests/utils.py || die
		eapply "${FILESDIR}/${P}-offline-build.patch"
	fi
	distutils-r1_src_prepare
}
