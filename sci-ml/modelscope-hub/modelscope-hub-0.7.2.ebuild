# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="Model and dataset hub client core for ModelScope"
HOMEPAGE="
	https://github.com/modelscope/modelscope_hub
	https://pypi.org/project/modelscope-hub/
"

TEST_COMMIT="a7a7652142665e3d49037b3b1df343139a8c1c3f"
SRC_URI+=" test? (
	https://github.com/modelscope/modelscope_hub/archive/${TEST_COMMIT}.tar.gz -> ${P}-tests.gh.tar.gz
) "

LICENSE="Apache-2.0"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# cryptography is unconditional: agent_idp imports its serialization and
# Ed25519 APIs at module scope, and the package root imports agent_idp.
RDEPEND="
	>=dev-python/cryptography-41[${PYTHON_USEDEP}]
	>=dev-python/filelock-3.9[${PYTHON_USEDEP}]
	>=dev-python/requests-2.28[${PYTHON_USEDEP}]
	>=dev-python/tqdm-4.64.0[${PYTHON_USEDEP}]
	>=dev-python/urllib3-1.26[${PYTHON_USEDEP}]
"

# The suite uses responses as a library, not a pytest plugin, and does not use
# the pytest-mock fixture listed in upstream's dev extra.
BDEPEND="
	>=dev-python/setuptools-68[${PYTHON_USEDEP}]
	test? (
		>=dev-python/responses-0.20[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=()
distutils_enable_tests pytest

python_prepare_all() {
	if use test; then
		local fixtures="${WORKDIR}/modelscope_hub-${TEST_COMMIT}/tests"
		mkdir -p tests/data || die
		cp "${fixtures}/data/openapi.json" tests/data/ || die
		cp "${fixtures}"/{__init__,download_corruption_harness}.py tests/ || die
	fi
	distutils-r1_python_prepare_all
}

python_test() {
	# The optional kernel integration installs dependencies with pip on demand.
	local EPYTEST_IGNORE=( tests/test_kernels.py )
	# Remote tests require ModelScope credentials.
	epytest -m "not remote"
}
