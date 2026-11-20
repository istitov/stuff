# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
# Not python3_12: upstream wants numpy below 2.4 there, and ::gentoo has
# carried none since 2026-10-11. verified 2026-10-11
PYTHON_COMPAT=( python3_{13..14} )
PYPI_NO_NORMALIZE=1
PYPI_PN=mistral_common

inherit distutils-r1 pypi

# Three unit modules are present in the release commit but not its sdist.
TEST_URI="https://raw.githubusercontent.com/mistralai/mistral-common/6b5ca46f7324be39d0c1e9c011d641e39bc187fc/tests/unit"
SRC_URI+=" test? (
	${TEST_URI}/test_base.py -> ${P}-test_base.py
	${TEST_URI}/test_deprecation.py -> ${P}-test_deprecation.py
	${TEST_URI}/test_imports.py -> ${P}-test_imports.py
)"

DESCRIPTION="Mistral-common: library of common utilities for Mistral AI"
HOMEPAGE="
	https://github.com/mistralai/mistral-common
	https://pypi.org/project/mistral_common/
"

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="image"

# image replaces opencv-python-headless with media-libs/opencv[python]; the
# installed CLI also imports its server dependencies.
RDEPEND="
	>=dev-python/pydantic-2.12[${PYTHON_USEDEP}]
	<dev-python/pydantic-3[${PYTHON_USEDEP}]
	$(python_gen_cond_dep '
		>=dev-python/tiktoken-0.7.0[${PYTHON_USEDEP}]
	' python3_13)
	$(python_gen_cond_dep '
		>=dev-python/tiktoken-0.12.0[${PYTHON_USEDEP}]
	' python3_14)
	>=dev-python/numpy-1.25[${PYTHON_USEDEP}]
	>=dev-python/jsonschema-4.21.1[${PYTHON_USEDEP}]
	>=dev-python/pillow-10.3.0[${PYTHON_USEDEP}]
	>=dev-python/requests-2.0.0[${PYTHON_USEDEP}]
	>=dev-python/pydantic-extra-types-2.10.5[${PYTHON_USEDEP}]
	>=dev-python/pycountry-23[${PYTHON_USEDEP}]
	>=dev-python/fastapi-0.118.3[${PYTHON_USEDEP}]
	>=dev-python/pydantic-settings-2.9.1[${PYTHON_USEDEP}]
	>=dev-python/click-8.1.0[${PYTHON_USEDEP}]
	dev-python/uvicorn[${PYTHON_USEDEP}]
	image? ( >=media-libs/opencv-4.0.0[python,${PYTHON_USEDEP}] )
"

BDEPEND="
	dev-python/build[${PYTHON_USEDEP}]
	>=dev-python/setuptools-42[${PYTHON_USEDEP}]
	dev-python/wheel[${PYTHON_USEDEP}]
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_unpack() {
	unpack "${PYPI_PN}-${PV}.tar.gz"
	if use test; then
		local name
		mkdir -p "${S}"/tests/unit || die
		for name in base deprecation imports; do
			cp "${DISTDIR}/${P}-test_${name}.py" "${S}/tests/unit/test_${name}.py" || die
		done
	fi
}

python_test() {
	# Other tests require optional extras or omitted fixtures.
	epytest \
		tests/unit/test_base.py \
		tests/unit/test_deprecation.py \
		tests/test_image.py \
		tests/unit/test_imports.py \
		tests/test_model_settings.py
	"${EPYTHON}" -c \
		"from mistral_common.experimental.app.main import cli; assert cli.name == 'cli'" || die
}
