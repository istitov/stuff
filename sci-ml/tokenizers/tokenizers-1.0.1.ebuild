# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

# CRATES is bindings/python/Cargo.lock, which also builds the core crate.
# The prebundled ::gentoo archives this used before left the mirrors (core
# 0.23.3 bundle 404 since ::gentoo moved to 0.23.2's). verified 2026-12-07

EAPI=8

DISTUTILS_USE_PEP517=maturin
PYTHON_COMPAT=( python3_{12..14} )
DISTUTILS_EXT=1
DISTUTILS_SINGLE_IMPL=1
RUST_MIN_VER="1.89.0"

CRATES="
	ahash@0.8.14
	aho-corasick@1.1.5
	allocator-api2@0.2.22
	anes@0.1.6
	anstyle@1.0.14
	arbitrary-chunks@0.4.1
	autocfg@1.5.1
	base64@0.13.1
	base64@0.22.1
	bit-set@0.8.0
	bit-vec@0.8.0
	bitflags@2.13.2
	bitvec@1.1.1
	block-pseudorand@0.1.2
	bumpalo@3.20.4
	bytemuck@1.25.2
	byteorder@1.5.0
	cast@0.3.0
	cc@1.11.3
	cfg-if@1.0.5
	chacha20@0.10.2
	chiapos-chacha8@0.1.0
	ciborium-io@0.2.2
	ciborium-ll@0.2.2
	ciborium@0.2.2
	clap@4.6.10
	clap_builder@4.6.10
	clap_lex@1.1.2
	colored@3.1.1
	cpufeatures@0.3.1
	criterion-plot@0.5.0
	criterion@0.5.1
	crossbeam-deque@0.8.8
	crossbeam-epoch@0.9.21
	crossbeam-utils@0.8.23
	crunchy@0.2.4
	dary_heap@0.3.9
	displaydoc@0.2.7
	dlpark@0.9.0
	either@1.19.0
	equivalent@1.0.3
	errno@0.3.15
	fancy-regex@0.19.2
	fastrand@2.5.0
	find-msvc-tools@0.1.15
	foldhash@0.2.0
	funty@2.0.0
	futures-core@0.3.34
	futures-task@0.3.34
	futures-util@0.3.34
	fxhash@0.2.1
	getrandom@0.4.4
	half@2.7.1
	hashbrown@0.16.1
	heck@0.5.0
	hermit-abi@0.5.3
	hifijson@0.5.1
	icu_collections@2.3.0
	icu_locale_core@2.3.0
	icu_normalizer@2.3.0
	icu_normalizer_data@2.3.0
	icu_properties@2.3.0
	icu_properties_data@2.3.0
	icu_provider@2.3.0
	is-terminal@0.4.17
	itertools@0.10.5
	itertools@0.15.0
	itoa@1.0.19
	js-sys@0.3.107
	libc@0.2.191
	linux-raw-sys@0.12.1
	litemap@0.8.3
	log@0.4.35
	mem_dbg-derive@0.3.4
	mem_dbg@0.4.4
	memchr@2.8.3
	minimal-lexical@0.2.1
	nanorand@0.6.1
	nom@7.1.3
	num-traits@0.2.19
	once_cell@1.21.4
	oorandom@11.1.5
	partition@0.1.2
	pastey@0.2.3
	pin-project-lite@0.2.19
	plotters-backend@0.3.7
	plotters-svg@0.3.7
	plotters@0.3.7
	portable-atomic@1.15.0
	potential_utf@0.1.6
	ppv-lite86@0.2.21
	prefetch-index@0.2.1
	proc-macro2@1.0.107
	ptr_hash@2.1.5
	pyo3-build-config@0.29.3
	pyo3-ffi@0.29.3
	pyo3-macros-backend@0.29.3
	pyo3-macros@0.29.3
	pyo3@0.29.3
	quote@1.0.47
	r-efi@7.2.0
	radium@0.7.0
	rand@0.10.4
	rand_chacha@0.10.0
	rand_core@0.10.1
	rayon-core@1.13.0
	rayon@1.12.0
	rdst@0.20.14
	regex-automata@0.4.19
	regex-syntax@0.8.12
	regex@1.13.2
	rustix@1.1.6
	rustversion@1.0.23
	safe_arch@1.2.0
	same-file@1.0.6
	serde@1.0.230
	serde_core@1.0.230
	serde_derive@1.0.230
	serde_json@1.0.157
	shlex@2.0.1
	slab@0.4.12
	smallvec@1.16.6
	snafu-derive@0.9.2
	snafu@0.9.2
	spm_precompiled@0.1.4
	stable_deref_trait@1.2.1
	syn@2.0.119
	syn@3.0.10
	synstructure@0.14.0
	tap@1.0.1
	target-lexicon@0.13.6
	tempfile@3.27.0
	thiserror-impl@2.0.21
	thiserror@2.0.21
	tikv-jemalloc-sys@0.5.4+5.3.0-patched
	tikv-jemallocator@0.5.4
	tinystr@0.8.5
	tinytemplate@1.2.1
	unicode-ident@1.0.27
	unicode-segmentation@1.13.3
	unicode_categories@0.1.1
	utf8_iter@1.1.0
	utf_types@1.0.0
	version_check@0.9.5
	voracious_radix_sort@1.2.2
	walkdir@2.5.1
	wasm-bindgen-macro-support@0.2.130
	wasm-bindgen-macro@0.2.130
	wasm-bindgen-shared@0.2.130
	wasm-bindgen@0.2.130
	web-sys@0.3.107
	wide@1.7.1
	winapi-util@0.1.11
	windows-link@0.2.1
	windows-sys@0.61.2
	writeable@0.6.4
	wyz@0.5.1
	xxhash-rust@0.8.21
	yada@0.7.0
	yoke-derive@0.8.4
	yoke@0.8.4
	zerocopy-derive@0.8.66
	zerocopy@0.8.66
	zerofrom-derive@0.1.8
	zerofrom@0.1.8
	zerotrie@0.2.5
	zerovec-derive@0.11.7
	zerovec@0.11.9
	zmij@1.0.23
"

inherit cargo distutils-r1

DESCRIPTION="Implementation of today's most used tokenizers"
HOMEPAGE="https://github.com/huggingface/tokenizers"
# The Python Makefile fetches these fixtures from a moving dataset branch.
TEST_REV=d6602dc1b50ec5ebf37c4ba0787d5e166c538222
TEST_FILES=( tokenizer-wiki gpt2 bert-wiki llama-3-tokenizer albert-base-v1-tokenizer )
SRC_URI="
	https://github.com/huggingface/${PN}/archive/refs/tags/v${PV}.tar.gz
	-> ${P}.gh.tar.gz
	${CARGO_CRATE_URIS}
"

for fixture in "${TEST_FILES[@]}"; do
	SRC_URI+=" test? (
		https://huggingface.co/datasets/hf-internal-testing/tokenizers-test-data/resolve/${TEST_REV}/${fixture}.json
			-> ${PN}-${TEST_REV}-${fixture}.json
	)"
done
unset fixture

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD-2 Boost-1.0 MIT MPL-2.0 Unicode-3.0 ZLIB
"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
# The dataset card does not specify a redistribution license.
RESTRICT="test? ( mirror )"

RDEPEND="
	>=sci-ml/huggingface_hub-0.16.4[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/huggingface_hub-3[${PYTHON_SINGLE_USEDEP}]
"
BDEPEND="
	test? ( ${RDEPEND} )
	$(python_gen_cond_dep '
		>=dev-util/maturin-1.9.2[${PYTHON_USEDEP}]
		<dev-util/maturin-2[${PYTHON_USEDEP}]
	')
"

EPYTEST_PLUGINS=( )
distutils_enable_tests pytest

QA_FLAGS_IGNORED=".*/site-packages/tokenizers/.*so"

src_unpack() {
	cargo_src_unpack
}

pkg_setup() {
	python-single-r1_pkg_setup
	rust_pkg_setup
}

src_prepare() {
	cd bindings/python || die
	if use test; then
		local fixture
		mkdir -p data || die
		for fixture in "${TEST_FILES[@]}"; do
			cp "${DISTDIR}/${PN}-${TEST_REV}-${fixture}.json" "data/${fixture}.json" || die
		done
	fi
	distutils-r1_src_prepare
}

src_configure() {
	cd bindings/python || die
	distutils-r1_src_configure
}

src_compile() {
	cd bindings/python || die
	distutils-r1_src_compile
}

src_test() {
	cd bindings/python || die
	distutils-r1_src_test
}

python_test() {
	local -x HF_HUB_OFFLINE=1
	epytest -m "not network"
}

src_install() {
	cd bindings/python || die
	distutils-r1_src_install
}
