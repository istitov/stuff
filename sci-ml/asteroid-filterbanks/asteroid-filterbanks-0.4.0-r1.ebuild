# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_SINGLE_IMPL=1
PYTHON_COMPAT=( python3_{12..14} )
PYPI_NO_NORMALIZE=1

inherit distutils-r1 pypi

DESCRIPTION="Asteroid's filterbanks for PyTorch (STFT, DCT, learnable, ...)"
HOMEPAGE="
	https://github.com/asteroid-team/asteroid-filterbanks
	https://pypi.org/project/asteroid-filterbanks/
"
# The PyPI sdist has no tests; take them from the v0.4.0 tag's commit.
MY_COMMIT="8a3d13fb0e495772bc9d1deac3327affe2833e10"
SRC_URI+="
	test? (
		https://github.com/asteroid-team/asteroid-filterbanks/archive/${MY_COMMIT}.tar.gz
			-> ${PN}-${MY_COMMIT}.gh.tar.gz
	)
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

PATCHES=(
	"${FILESDIR}/${P}-numpy-aliases.patch"
	"${FILESDIR}/${P}-decoder-length.patch"
)

RDEPEND="
	>=sci-ml/pytorch-1.8.0[${PYTHON_SINGLE_USEDEP}]
	$(python_gen_cond_dep '
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/typing-extensions[${PYTHON_USEDEP}]
	')
"
BDEPEND="
	test? (
		$(python_gen_cond_dep '
			dev-python/librosa[${PYTHON_USEDEP}]
			dev-python/scipy[${PYTHON_USEDEP}]
		')
	)
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

src_prepare() {
	if use test; then
		cp -r "${WORKDIR}/${PN}-${MY_COMMIT}/tests" "${S}/" || die
		# The tests' STFT helpers predate torch's mandatory complex output.
		PATCHES+=( "${FILESDIR}/${P}-torch-complex-tests.patch" )
	fi
	distutils-r1_src_prepare
}
