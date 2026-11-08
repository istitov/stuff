# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Functional deep-learning library — NN layer underneath ExplosionAI spaCy"
HOMEPAGE="
	https://github.com/explosion/thinc
	https://thinc.ai
	https://pypi.org/project/thinc/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# spaCy 3.8 requires Thinc >=8.3.12,<8.4; Thinc 9 is incompatible.
RDEPEND="
	${PYTHON_DEPS}
	>=dev-python/blis-1.3.0[${PYTHON_USEDEP}]
	<dev-python/blis-1.4[${PYTHON_USEDEP}]
	>=dev-python/cymem-2.0.2[${PYTHON_USEDEP}]
	<dev-python/cymem-2.1[${PYTHON_USEDEP}]
	>=dev-python/murmurhash-1.0.2[${PYTHON_USEDEP}]
	<dev-python/murmurhash-1.1[${PYTHON_USEDEP}]
	>=dev-python/preshed-3.0.2[${PYTHON_USEDEP}]
	<dev-python/preshed-3.1[${PYTHON_USEDEP}]
	>=dev-python/wasabi-0.8.1[${PYTHON_USEDEP}]
	<dev-python/wasabi-1.2[${PYTHON_USEDEP}]
	>=dev-python/srsly-2.4.0[${PYTHON_USEDEP}]
	<dev-python/srsly-3.1[${PYTHON_USEDEP}]
	>=dev-python/catalogue-2.0.4[${PYTHON_USEDEP}]
	<dev-python/catalogue-2.1[${PYTHON_USEDEP}]
	>=dev-python/confection-1.1.0[${PYTHON_USEDEP}]
	<dev-python/confection-2[${PYTHON_USEDEP}]
	dev-python/setuptools[${PYTHON_USEDEP}]
	>=dev-python/numpy-1.21.0[${PYTHON_USEDEP}]
	<dev-python/numpy-3[${PYTHON_USEDEP}]
	>=dev-python/pydantic-2.0.0[${PYTHON_USEDEP}]
	<dev-python/pydantic-3[${PYTHON_USEDEP}]
	>=dev-python/packaging-20.0[${PYTHON_USEDEP}]
"
# Build against NumPy 2 headers while retaining upstream's NumPy 1 runtime floor.
# The build requirements agree in pyproject.toml and setup.cfg.
# verified 2026-10-27
DEPEND="
	${RDEPEND}
	>=dev-python/numpy-2[${PYTHON_USEDEP}]
"
BDEPEND="
	${PYTHON_DEPS}
	>=dev-python/cython-3[${PYTHON_USEDEP}]
	<dev-python/cython-4[${PYTHON_USEDEP}]
"

PATCHES=(
	"${FILESDIR}/${PN}-8.3.13-numpy-scalar-tests.patch"
)
