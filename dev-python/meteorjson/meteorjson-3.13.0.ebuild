# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=maturin
PYPI_VERIFY_REPO=https://github.com/trailofbits/meteorjson
PYTHON_COMPAT=( python3_{12..15} )

# The sdist vendors its crates under include/cargo.
CRATES="
"
RUST_MIN_VER="1.95.0"

inherit cargo distutils-r1 pypi

DESCRIPTION="Trail of Bits' fork of orjson with the 2026 memory-safety fixes"
HOMEPAGE="
	https://github.com/trailofbits/meteorjson/
	https://pypi.org/project/meteorjson/
"

# Upstream calls this a temporary fork for the move away from orjson
# (Gentoo bug 988247) and maintains it until 2027-05-31.
# verified 2026-12-12
LICENSE="MPL-2.0 || ( Apache-2.0 MIT )"
# Dependent crate licenses
LICENSE+=" Apache-2.0-with-LLVM-exceptions BSD Boost-1.0 MIT Unicode-3.0"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

BDEPEND="
	>=dev-util/maturin-1.7.8[${PYTHON_USEDEP}]
	test? (
		dev-python/arrow[${PYTHON_USEDEP}]
		dev-python/faker[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		dev-python/python-dateutil[${PYTHON_USEDEP}]
		dev-python/pytz[${PYTHON_USEDEP}]
	)
"

QA_FLAGS_IGNORED=".*"

EPYTEST_PLUGINS=()
EPYTEST_DESELECT=(
	# Runs Python under "ulimit -s 96"; there even "import json" from
	# the standard library overflows the stack before meteorjson runs.
	# verified 2026-12-12
	test/test_issue19.py::test_deep_loads_with_small_stack
)
distutils_enable_tests pytest

src_unpack() {
	pypi_src_unpack
	# Point cargo at the vendored crates, as for dev-python/orjson.
	cargo_gen_config
}
