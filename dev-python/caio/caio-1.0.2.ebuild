# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_EXT=1
DISTUTILS_USE_PEP517=maturin
PYTHON_COMPAT=( python3_{12..15} )

CRATES="
	bitflags@2.13.2
	cfg-if@1.0.5
	crossbeam-channel@0.5.17
	crossbeam-utils@0.8.23
	heck@0.5.0
	inventory@0.3.25
	io-uring@0.7.17
	libc@0.2.191
	once_cell@1.21.4
	portable-atomic@1.15.0
	proc-macro2@1.0.107
	pyo3-build-config@0.30.1
	pyo3-ffi@0.30.1
	pyo3-macros-backend@0.30.1
	pyo3-macros@0.30.1
	pyo3@0.30.1
	quote@1.0.47
	rustversion@1.0.23
	syn@3.0.10
	target-lexicon@0.13.6
	unicode-ident@1.0.27
	windows-link@0.2.1
	windows-sys@0.61.2
"

RUST_MIN_VER="1.85.0"

inherit cargo distutils-r1 pypi

DESCRIPTION="Asynchronous file IO for Linux and macOS"
HOMEPAGE="https://pypi.org/project/caio/"
SRC_URI+="
	${CARGO_CRATE_URIS}
"

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+=" Apache-2.0-with-LLVM-exceptions MIT Unicode-3.0"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

BDEPEND="<dev-util/maturin-2[${PYTHON_USEDEP}]"

QA_FLAGS_IGNORED="usr/lib.*/py.*/site-packages/caio/_native.*\.so"

EPYTEST_PLUGINS=( pytest-rerunfailures )
distutils_enable_tests pytest

src_test() {
	# The source tree's caio/ lacks the built _native module and shadows
	# the installed package, so every native backend would be skipped.
	rm -r caio || die
	distutils-r1_src_test
}

python_test() {
	# These import aiomisc, whose ebuilds depend on caio.
	local EPYTEST_IGNORE=(
		tests/test_asyncio_adapter.py
		tests/test_asyncio_files.py
		tests/test_linux_uring_filesystem.py
	)
	epytest tests
}
