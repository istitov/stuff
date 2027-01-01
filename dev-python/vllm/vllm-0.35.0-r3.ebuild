# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1
# Not python3_12: dev-python/mistral-common cannot be installed for it.
# verified 2026-10-11
PYTHON_COMPAT=( python3_{13..14} )
DISTUTILS_SINGLE_IMPL=1
ROCM_VERSION=7.2

RUST_MIN_VER="1.89.0"

# vllm-rs is optional at runtime. Vendor its Cargo.lock dependencies for an
# offline USE=rust build; the Python API server remains the default.
CRATES="
	adler2@2.0.1
	ahash@0.8.12
	aho-corasick@1.1.4
	alloc-no-stdlib@2.0.4
	alloc-stdlib@0.2.4
	android_system_properties@0.1.5
	anes@0.1.6
	anstream@0.6.21
	anstream@1.0.0
	anstyle@1.0.13
	anstyle-parse@0.2.7
	anstyle-parse@1.0.0
	anstyle-query@1.1.5
	anstyle-wincon@3.0.11
	anyhow@1.0.105
	arc-swap@1.9.0
	arrayref@0.3.9
	arrayvec@0.7.6
	async-io@2.6.0
	async-openai@0.33.1
	async-openai-macros@0.1.1
	async-trait@0.1.89
	asynchronous-codec@0.7.0
	asynk-strim@0.1.5
	asynk-strim-attr@0.1.0
	asynk-strim-attr-macro@0.1.0
	atomic-waker@1.1.2
	auto_enums@0.8.9
	auto_impl@1.3.0
	autocfg@1.5.0
	axum@0.8.8
	axum-core@0.5.6
	backoff@0.4.0
	base64@0.13.1
	base64@0.22.1
	base64@0.23.1
	beef@0.5.2
	bit-set@0.5.3
	bit-set@0.8.0
	bit-vec@0.6.3
	bit-vec@0.8.0
	bitflags@2.11.0
	blake3@1.8.5
	block-buffer@0.10.4
	brotli@8.0.4
	brotli-decompressor@5.0.3
	bs58@0.5.1
	bstr@1.12.1
	bumpalo@3.20.2
	bytemuck@1.25.0
	bytemuck_derive@1.10.2
	byteorder@1.5.0
	byteorder-lite@0.1.0
	bytes@1.12.0
	cast@0.3.0
	castaway@0.2.4
	cc@1.2.56
	cfg-if@1.0.4
	chacha20@0.10.2
	chrono@0.4.44
	ciborium@0.2.2
	ciborium-io@0.2.2
	ciborium-ll@0.2.2
	clap@4.5.60
	clap_builder@4.5.60
	clap_derive@4.5.55
	clap_lex@1.0.0
	color_quant@1.1.0
	colorchoice@1.0.4
	compact_str@0.9.0
	concurrent-queue@2.5.0
	console@0.16.2
	const-random@0.1.18
	const-random-macro@0.1.16
	constant_time_eq@0.4.2
	core-foundation@0.10.1
	core-foundation@0.9.4
	core-foundation-sys@0.8.7
	cpufeatures@0.2.17
	cpufeatures@0.3.0
	crc32fast@1.5.0
	criterion@0.5.1
	criterion-plot@0.5.0
	crossbeam-deque@0.8.6
	crossbeam-epoch@0.9.21
	crossbeam-queue@0.3.12
	crossbeam-utils@0.8.21
	crunchy@0.2.4
	crypto-common@0.1.7
	daachorse@1.0.0
	darling@0.20.11
	darling@0.23.0
	darling_core@0.20.11
	darling_core@0.23.0
	darling_macro@0.20.11
	darling_macro@0.23.0
	dary_heap@0.3.8
	deranged@0.5.8
	derive_builder@0.20.2
	derive_builder_core@0.20.2
	derive_builder_macro@0.20.2
	derive_more@1.0.0
	derive_more-impl@1.0.0
	derive_utils@0.15.1
	digest@0.10.7
	dirs@6.0.0
	dirs-sys@0.5.0
	displaydoc@0.2.5
	dissimilar@1.0.11
	document-features@0.2.12
	dtoa@1.0.11
	dyn-clone@1.0.20
	easy-ext@1.0.3
	educe@0.6.0
	either@1.15.0
	encode_unicode@1.0.0
	encoding_rs@0.8.35
	enum-as-inner@0.7.0
	enum-ordinalize@4.3.2
	enum-ordinalize-derive@4.3.2
	env_filter@1.0.1
	env_logger@0.11.10
	equivalent@1.0.2
	errno@0.3.14
	esaxx-rs@0.1.10
	eventsource-stream@0.2.3
	expect-test@1.5.1
	extended@0.1.0
	fancy-regex@0.13.0
	fancy-regex@0.17.0
	fast_image_resize@6.0.0
	fastokens@0.3.6
	fastrand@2.3.0
	fax@0.2.6
	fax_derive@0.2.0
	fdeflate@0.3.7
	find-msvc-tools@0.1.9
	fixedbitset@0.5.7
	flate2@1.1.9
	fnv@1.0.7
	foldhash@0.1.5
	foldhash@0.2.0
	foreign-types@0.3.2
	foreign-types-shared@0.1.1
	form_urlencoded@1.2.3
	fslock@0.2.1
	futures@0.3.32
	futures-channel@0.3.32
	futures-core@0.3.32
	futures-executor@0.3.32
	futures-io@0.3.32
	futures-lite@2.6.1
	futures-macro@0.3.32
	futures-sink@0.3.32
	futures-task@0.3.32
	futures-timer@3.0.3
	futures-util@0.3.32
	generic-array@0.14.7
	getopts@0.2.24
	getrandom@0.2.17
	getrandom@0.3.4
	getrandom@0.4.2
	gif@0.14.2
	h2@0.4.21
	half@2.7.1
	hashbrown@0.12.3
	hashbrown@0.14.5
	hashbrown@0.15.5
	hashbrown@0.16.1
	hashbrown@0.17.1
	heck@0.5.0
	hermit-abi@0.5.2
	hex@0.4.3
	hf-hub@0.5.0
	hmac@0.12.1
	http@1.4.0
	http-body@1.0.1
	http-body-util@0.1.3
	httparse@1.10.1
	httpdate@1.0.3
	hyper@1.10.1
	hyper-rustls@0.27.7
	hyper-timeout@0.5.2
	hyper-tls@0.6.0
	hyper-util@0.1.20
	iana-time-zone@0.1.65
	iana-time-zone-haiku@0.1.2
	icu_collections@2.1.1
	icu_locale_core@2.1.1
	icu_normalizer@2.1.1
	icu_normalizer_data@2.1.1
	icu_properties@2.1.2
	icu_properties_data@2.1.2
	icu_provider@2.1.1
	id-arena@2.3.0
	ident_case@1.0.1
	idna@1.1.0
	idna_adapter@1.2.1
	image@0.25.10
	image-webp@0.2.4
	indexmap@1.9.3
	indexmap@2.13.0
	indicatif@0.18.4
	instant@0.1.13
	ipnet@2.12.0
	iri-string@0.7.10
	is-macro@0.3.7
	is-terminal@0.4.17
	is_terminal_polyfill@1.70.2
	itertools@0.10.5
	itertools@0.11.0
	itertools@0.14.0
	itoa@1.0.17
	jiff@0.2.23
	jiff-static@0.2.23
	jiff-tzdb@0.1.8
	jiff-tzdb-platform@0.1.3
	jobserver@0.1.34
	js-sys@0.3.91
	json5@1.3.8
	lalrpop-util@0.20.2
	lazy_static@1.5.0
	leb128fmt@0.1.0
	libc@0.2.183
	libloading@0.8.9
	libm@0.2.16
	libmimalloc-sys@0.1.49
	libredox@0.1.14
	linux-raw-sys@0.12.1
	litemap@0.8.1
	litrs@1.0.0
	lock_api@0.4.14
	log@0.4.29
	logos@0.15.1
	logos@0.16.1
	logos-codegen@0.15.1
	logos-codegen@0.16.1
	logos-derive@0.15.1
	logos-derive@0.16.1
	lz4_flex@0.14.0
	macro_rules_attribute@0.2.2
	macro_rules_attribute-proc_macro@0.2.2
	malachite@0.4.22
	malachite-base@0.4.22
	malachite-bigint@0.2.3
	malachite-nz@0.4.22
	malachite-q@0.4.22
	matchers@0.2.0
	matchit@0.8.4
	matrixmultiply@0.3.10
	memchr@2.8.0
	memmap2@0.9.12
	memo-map@0.3.3
	miette@7.6.0
	miette-derive@7.6.0
	mimalloc@0.1.52
	mime@0.3.17
	mime_guess@2.0.5
	minijinja@2.24.0
	minijinja-contrib@2.24.0
	minimal-lexical@0.2.1
	miniz_oxide@0.8.9
	mio@1.2.1
	monostate@0.1.18
	monostate-impl@0.1.18
	moxcms@0.8.1
	multimap@0.10.1
	multiversion@0.9.2
	multiversion-macros@0.9.2
	native-tls@0.2.18
	ndarray@0.17.2
	nom@7.1.3
	nu-ansi-term@0.50.3
	num-bigint@0.5.1
	num-complex@0.4.6
	num-conv@0.2.0
	num-integer@0.1.46
	num-traits@0.2.19
	num_cpus@1.17.0
	num_threads@0.1.7
	once_cell@1.21.4
	once_cell_polyfill@1.70.2
	onig@6.5.1
	onig_sys@69.9.1
	oorandom@11.1.5
	openai-protocol@1.6.0
	openssl@0.10.81
	openssl-macros@0.1.1
	openssl-probe@0.2.1
	openssl-src@300.5.5+3.5.5
	openssl-sys@0.9.117
	option-ext@0.2.0
	parking@2.2.1
	parking_lot@0.12.5
	parking_lot_core@0.9.12
	parquet@59.3.3
	paste@1.0.15
	percent-encoding@2.3.2
	petgraph@0.8.3
	phf@0.11.3
	phf_codegen@0.11.3
	phf_generator@0.11.3
	phf_shared@0.11.3
	pin-project@1.1.11
	pin-project-internal@1.1.11
	pin-project-lite@0.2.17
	pkg-config@0.3.32
	plotters@0.3.7
	plotters-backend@0.3.7
	plotters-svg@0.3.7
	png@0.18.1
	polling@3.11.0
	portable-atomic@1.13.1
	portable-atomic-util@0.2.6
	potential_utf@0.1.4
	powerfmt@0.2.0
	ppv-lite86@0.2.21
	prettyplease@0.2.37
	primal-check@0.3.4
	proc-macro-crate@3.5.0
	proc-macro-error-attr2@2.0.0
	proc-macro-error2@2.0.1
	proc-macro2@1.0.106
	prometheus-client@0.24.0
	prometheus-client-derive-encode@0.5.0
	prost@0.14.3
	prost-build@0.14.3
	prost-derive@0.14.3
	prost-reflect@0.16.5
	prost-types@0.14.3
	protox@0.9.1
	protox-parse@0.9.0
	pulldown-cmark@0.13.6
	pulldown-cmark-to-cmark@22.0.0
	pxfm@0.1.29
	quick-error@2.0.1
	quote@1.0.45
	r-efi@5.3.0
	r-efi@6.0.0
	rand@0.10.3
	rand@0.8.6
	rand@0.9.5
	rand_chacha@0.3.1
	rand_chacha@0.9.0
	rand_core@0.10.1
	rand_core@0.6.4
	rand_core@0.9.5
	rand_distr@0.5.1
	rawpointer@0.2.1
	rayon@1.12.0
	rayon-cond@0.4.0
	rayon-core@1.13.0
	redox_syscall@0.5.18
	redox_users@0.5.2
	ref-cast@1.0.25
	ref-cast-impl@1.0.25
	regex@1.12.3
	regex-automata@0.4.14
	regex-lite@0.1.9
	regex-syntax@0.8.10
	reqwest@0.12.28
	reqwest@0.13.4
	reqwest-eventsource@0.6.0
	ring@0.17.14
	riptoken@0.3.0
	rlimit@0.11.0
	rmp@0.8.15
	rmp-serde@1.3.1
	rmpv@1.3.1
	rustc-hash@1.1.0
	rustc-hash@2.1.1
	rustc_version@0.4.1
	rustfft@6.4.1
	rustix@1.1.6
	rustls@0.23.45
	rustls-pki-types@1.14.1
	rustls-webpki@0.103.15
	rustpython-ast@0.4.0
	rustpython-parser@0.4.0
	rustpython-parser-core@0.4.0
	rustpython-parser-vendored@0.4.0
	rustversion@1.0.22
	ryu@1.0.23
	saa@5.6.2
	same-file@1.0.6
	scc@2.4.0
	scc@3.8.8
	schannel@0.1.29
	schemars@0.8.22
	schemars@0.9.0
	schemars@1.2.1
	schemars_derive@0.8.22
	scopeguard@1.2.0
	sdd@3.0.10
	sdd@4.8.11
	secrecy@0.10.3
	security-framework@3.7.0
	security-framework-sys@2.17.0
	semver@1.0.27
	seq-macro@0.3.6
	serde@1.0.228
	serde-json-fmt@0.1.0
	serde_bytes@0.11.19
	serde_core@1.0.228
	serde_default@0.2.0
	serde_derive@1.0.228
	serde_derive_internals@0.29.1
	serde_json@1.0.157
	serde_path_to_error@0.1.20
	serde_repr@0.1.20
	serde_tuple@1.1.3
	serde_tuple_macros@1.1.3
	serde_urlencoded@0.7.1
	serde_with@3.22.0
	serde_with_macros@3.22.0
	serial_test@3.4.0
	serial_test_derive@3.4.0
	sha2@0.10.9
	sharded-slab@0.1.7
	shlex@1.3.0
	signal-hook-registry@1.4.8
	simd-adler32@0.3.8
	siphasher@1.0.2
	slab@0.4.12
	smallvec@1.15.1
	smartstring@1.0.1
	snap@1.1.2
	socket2@0.6.3
	spm_precompiled@0.1.4
	stable_deref_trait@1.2.1
	static_assertions@1.1.0
	strength_reduce@0.2.4
	strsim@0.11.1
	strum@0.27.2
	strum_macros@0.27.2
	subenum@1.1.3
	subtle@2.6.1
	symphonia@0.6.0
	symphonia-bundle-flac@0.6.0
	symphonia-bundle-mp3@0.6.0
	symphonia-codec-adpcm@0.6.0
	symphonia-codec-alac@0.6.0
	symphonia-codec-pcm@0.6.0
	symphonia-codec-vorbis@0.6.0
	symphonia-common@0.6.0
	symphonia-core@0.6.0
	symphonia-format-caf@0.6.0
	symphonia-format-isomp4@0.6.0
	symphonia-format-mkv@0.6.0
	symphonia-format-ogg@0.6.0
	symphonia-format-riff@0.6.0
	symphonia-metadata@0.6.0
	syn@1.0.109
	syn@2.0.117
	syn@3.0.10
	sync_wrapper@1.0.2
	synstructure@0.13.2
	system-configuration@0.7.0
	system-configuration-sys@0.6.0
	task-local@0.1.1
	tekken@0.2.0
	tempfile@3.27.0
	thiserror@1.0.69
	thiserror@2.0.18
	thiserror-ext@0.3.0
	thiserror-ext-derive@0.3.0
	thiserror-impl@1.0.69
	thiserror-impl@2.0.18
	thread_local@1.1.9
	tiff@0.11.3
	tiktoken-rs@0.9.1
	time@0.3.47
	time-core@0.1.8
	time-macros@0.2.27
	tiny-keccak@2.0.2
	tinystr@0.8.2
	tinytemplate@1.2.1
	tinyvec@1.13.3
	tls-listener@0.11.2
	tokenizers@0.22.2
	tokio@1.54.1
	tokio-macros@2.7.0
	tokio-native-tls@0.3.1
	tokio-openssl@0.6.5
	tokio-rustls@0.26.4
	tokio-stream@0.1.18
	tokio-tungstenite@0.28.0
	tokio-util@0.7.18
	toml_datetime@1.1.1+spec-1.1.0
	toml_edit@0.25.11+spec-1.1.0
	toml_parser@1.1.2+spec-1.1.0
	tonic@0.14.6
	tonic-build@0.14.6
	tonic-health@0.14.6
	tonic-prost@0.14.6
	tonic-prost-build@0.14.6
	tool-parser@1.2.0
	tower@0.5.3
	tower-http@0.6.8
	tower-layer@0.3.3
	tower-service@0.3.3
	tracing@0.1.44
	tracing-attributes@0.1.31
	tracing-core@0.1.36
	tracing-futures@0.2.5
	tracing-log@0.2.0
	tracing-subscriber@0.3.22
	trait-set@0.3.0
	transpose@0.2.3
	try-lock@0.2.5
	tungstenite@0.28.0
	twox-hash@2.1.3
	typenum@1.19.0
	ucd-trie@0.1.8
	unic-char-property@0.9.0
	unic-char-range@0.9.0
	unic-common@0.9.0
	unic-emoji-char@0.9.0
	unic-ucd-ident@0.9.0
	unic-ucd-version@0.9.0
	unicase@2.9.0
	unicode-ident@1.0.24
	unicode-normalization-alignments@0.1.12
	unicode-segmentation@1.13.1
	unicode-width@0.1.14
	unicode-width@0.2.2
	unicode-xid@0.2.6
	unicode_categories@0.1.1
	unicode_names2@1.3.0
	unicode_names2_generator@1.3.0
	unit-prefix@0.5.2
	untrusted@0.9.0
	url@2.5.9
	utf-8@0.7.6
	utf16_iter@1.0.5
	utf8_iter@1.0.4
	utf8parse@0.2.2
	uuid@1.22.0
	validator@0.20.0
	validator_derive@0.20.0
	valuable@0.1.1
	vcpkg@0.2.15
	version_check@0.9.5
	walkdir@2.5.0
	want@0.3.1
	wasi@0.11.1+wasi-snapshot-preview1
	wasip2@1.0.2+wasi-0.2.9
	wasip3@0.4.0+wasi-0.3.0-rc-2026-01-06
	wasm-bindgen@0.2.114
	wasm-bindgen-futures@0.4.64
	wasm-bindgen-macro@0.2.114
	wasm-bindgen-macro-support@0.2.114
	wasm-bindgen-shared@0.2.114
	wasm-encoder@0.244.0
	wasm-metadata@0.244.0
	wasm-streams@0.4.2
	wasm-streams@0.5.0
	wasmparser@0.244.0
	web-sys@0.3.91
	web-time@1.1.0
	weezl@0.1.12
	win_uds@0.2.2
	winapi@0.3.9
	winapi-i686-pc-windows-gnu@0.4.0
	winapi-util@0.1.11
	winapi-x86_64-pc-windows-gnu@0.4.0
	windows-core@0.62.2
	windows-implement@0.60.2
	windows-interface@0.59.3
	windows-link@0.2.1
	windows-registry@0.6.1
	windows-result@0.4.1
	windows-strings@0.5.1
	windows-sys@0.52.0
	windows-sys@0.61.2
	windows-targets@0.52.6
	windows_aarch64_gnullvm@0.52.6
	windows_aarch64_msvc@0.52.6
	windows_i686_gnu@0.52.6
	windows_i686_gnullvm@0.52.6
	windows_i686_msvc@0.52.6
	windows_x86_64_gnu@0.52.6
	windows_x86_64_gnullvm@0.52.6
	windows_x86_64_msvc@0.52.6
	winnow@1.0.2
	wit-bindgen@0.51.0
	wit-bindgen-core@0.51.0
	wit-bindgen-rust@0.51.0
	wit-bindgen-rust-macro@0.51.0
	wit-component@0.244.0
	wit-parser@0.244.0
	write16@1.0.0
	writeable@0.6.2
	xgrammar-structural-tag@0.5.0+xgrammar.0.2.9.8f9a127
	yoke@0.8.1
	yoke-derive@0.8.1
	zerocopy@0.8.42
	zerocopy-derive@0.8.42
	zerofrom@0.1.6
	zerofrom-derive@0.1.6
	zeroize@1.8.2
	zerotrie@0.2.3
	zerovec@0.11.5
	zerovec-derive@0.11.2
	zmij@1.0.21
	zstd@0.13.6
	zstd-safe@7.4.2
	zstd-sys@2.2.0+zstd.1.6.0
	zune-core@0.5.3
	zune-jpeg@0.5.15
"
declare -A GIT_CRATES=(
	[llm-multimodal]='https://github.com/smg-project/smg;f23bf087be275375580718c57067d5ad5e66fc49;smg-%commit%/crates/multimodal'
	[pcre2]='https://github.com/vllm-project/rust-pcre2;bb2f377c9f919c881860c210fad8375945c90d43;rust-pcre2-%commit%'
	[oss-harmony]='https://github.com/oss-harmony/harmony;76e849426cc092f84509e31a17027755f67d662a;harmony-%commit%'
	[zeromq]='https://github.com/zeromq/zmq.rs;67dcba97559ebe8e8206dab753710d8b9cb07591;zmq.rs-%commit%'
)

# Avoid cargo.eclass's unconditional deps and phases; USE=rust wires them below.
CARGO_OPTIONAL=1

inherit cargo cuda distutils-r1 flag-o-matic pypi rocm toolchain-funcs

# Match upstream's CMake revisions and pre-stage every dependency for offline builds.
VLLM_CUTLASS_TAG="4.7.1"
VLLM_DEEPGEMM_COMMIT="44cba7d28066182852005c59052f035ebc18e211"
VLLM_DEEPGEMM_CUTLASS_COMMIT="f3fde58372d33e9a5650ba7b80fc48b3b49d40c8"
VLLM_DEEPGEMM_DEEPJIT_COMMIT="3732a3b9a0a2e5126396908a362ba5abdf043b2f"
VLLM_DEEPSELECT_COMMIT="d96d33afe1fab0d6066da49cdc91e64c2bee65ea"
VLLM_DEEPSELECT_CUTLASS_COMMIT="ae6bccf341fb4410241f696ba06873023d5ce4ed"
VLLM_FA_COMMIT="1b32c5caf71f5183248bdeda0855d4669b1d8744"
VLLM_FA_CUTLASS_COMMIT="62750a2b75c802660e4894434dc55e839f322277"
VLLM_FLASHMLA_COMMIT="b18ed7442d7da2fdc38eac11436e28acc04cb1e6"
VLLM_FLASHMLA_CUTLASS_COMMIT="4faf1a1568cf1e4ad8ff71846a13e16f2a6a6f6b"
VLLM_FMHA_SM100_COMMIT="14437868b453b3efc858878e24754cb5523e7d69"
VLLM_FMHA_SM100_CUTLASS_COMMIT="098de2a652cf8f00fd70b2df54051c7eccbb855a"
VLLM_ONEDNN_TAG="3.13"
VLLM_FLASHKDA_COMMIT="a32181e2efebb75d500912a53a98b8b2a6866e03"
VLLM_FLASHKDA_CUTLASS_COMMIT="5c149f52a436782210263fb2f19b354443a61c6a"
VLLM_TML_FA4_COMMIT="2133206ae50288d266dd2b82edfc7cf0cca01006"
VLLM_TRITON_KERNELS_TAG="3.5.1"
VLLM_ROCM_TRITON_COMMIT="3ef5021860f07f76820cce2e4c8e92d5e834bf39"

DESCRIPTION="High-throughput, memory-efficient inference and serving engine for LLMs"
HOMEPAGE="
	https://github.com/vllm-project/vllm
	https://docs.vllm.ai/
	https://pypi.org/project/vllm/
"
SRC_URI+="
	rust? ( ${CARGO_CRATE_URIS} )
	cpu? (
		https://github.com/uxlfoundation/oneDNN/archive/refs/tags/v${VLLM_ONEDNN_TAG}.tar.gz
			-> vllm-oneDNN-${VLLM_ONEDNN_TAG}.gh.tar.gz
	)
	cuda? (
		https://github.com/NVIDIA/cutlass/archive/refs/tags/v${VLLM_CUTLASS_TAG}.tar.gz
			-> vllm-cutlass-${VLLM_CUTLASS_TAG}.gh.tar.gz
		https://github.com/vllm-project/DeepGEMM/archive/${VLLM_DEEPGEMM_COMMIT}.tar.gz
			-> vllm-DeepGEMM-${VLLM_DEEPGEMM_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_DEEPGEMM_CUTLASS_COMMIT}.tar.gz
			-> vllm-DeepGEMM-cutlass-${VLLM_DEEPGEMM_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/deepseek-ai/DeepJIT/archive/${VLLM_DEEPGEMM_DEEPJIT_COMMIT}.tar.gz
			-> vllm-DeepGEMM-DeepJIT-${VLLM_DEEPGEMM_DEEPJIT_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/DeepSelect/archive/${VLLM_DEEPSELECT_COMMIT}.tar.gz
			-> vllm-DeepSelect-${VLLM_DEEPSELECT_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_DEEPSELECT_CUTLASS_COMMIT}.tar.gz
			-> vllm-DeepSelect-cutlass-${VLLM_DEEPSELECT_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/flash-attention/archive/${VLLM_FA_COMMIT}.tar.gz
			-> vllm-flash-attn-${VLLM_FA_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_FA_CUTLASS_COMMIT}.tar.gz
			-> vllm-flash-attn-cutlass-${VLLM_FA_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/FlashMLA/archive/${VLLM_FLASHMLA_COMMIT}.tar.gz
			-> vllm-FlashMLA-${VLLM_FLASHMLA_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_FLASHMLA_CUTLASS_COMMIT}.tar.gz
			-> vllm-FlashMLA-cutlass-${VLLM_FLASHMLA_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/MSA/archive/${VLLM_FMHA_SM100_COMMIT}.tar.gz
			-> vllm-MSA-${VLLM_FMHA_SM100_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_FMHA_SM100_CUTLASS_COMMIT}.tar.gz
			-> vllm-MSA-cutlass-${VLLM_FMHA_SM100_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/tml-fa4/archive/${VLLM_TML_FA4_COMMIT}.tar.gz
			-> vllm-tml-fa4-${VLLM_TML_FA4_COMMIT:0:7}.gh.tar.gz
		https://github.com/vllm-project/FlashKDA/archive/${VLLM_FLASHKDA_COMMIT}.tar.gz
			-> vllm-FlashKDA-${VLLM_FLASHKDA_COMMIT:0:7}.gh.tar.gz
		https://github.com/NVIDIA/cutlass/archive/${VLLM_FLASHKDA_CUTLASS_COMMIT}.tar.gz
			-> vllm-FlashKDA-cutlass-${VLLM_FLASHKDA_CUTLASS_COMMIT:0:7}.gh.tar.gz
		https://github.com/triton-lang/triton/archive/refs/tags/v${VLLM_TRITON_KERNELS_TAG}.tar.gz
			-> vllm-triton-kernels-${VLLM_TRITON_KERNELS_TAG}.gh.tar.gz
	)
	rocm? (
		https://github.com/ROCm/triton/archive/${VLLM_ROCM_TRITON_COMMIT}.tar.gz
			-> vllm-ROCm-triton-${VLLM_ROCM_TRITON_COMMIT:0:7}.gh.tar.gz
	)
"

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 BSD-2 BSD CC0-1.0 ISC LGPL-3 MIT MPL-2.0 Unicode-3.0
	Unicode-DFS-2016 Unlicense ZLIB
"
SLOT="0"
KEYWORDS="~amd64"
IUSE="cpu cuda humming rocm rust"
# VLLM_TARGET_DEVICE is single-valued; USE=rust is independent of the backend.
REQUIRED_USE="
	?? ( cpu cuda rocm )
	rocm? ( || ( ${ROCM_REQUIRED_USE} ) )
	humming? ( cuda )
"

# Use system OpenMP instead of cpu.txt's proprietary intel-openmp. Require
# caffe2-r90+ to avoid its former public MKL/MPI link pollution. The CPU
# extensions link libnuma. Building needs caffe2 2.14.0-r96 or later:
# earlier revisions carry a torch/share/cmake link through which CMake
# looks for libc10 in site-packages/torch/lib64. verified 2026-12-27
# ROCm's requirements pin amd-quark==0.12.post1, used only for Quark
# quantization. It caps Python below 3.14, so it stays out of RDEPEND; on
# Python 3.13, install =dev-python/amd-quark-bin-0.12_p1* separately.
# Verified 2026-12-16.
# CUDA pins quack-kernels-0.6.5 and cutlass-dsl-4.8.0 as an ABI-matched pair;
# cutlass-dsl supplies cu13 libraries transitively.
# humming is optional and lazy; verified without humming-kernels 2026-07-05.
# Single-GPU mode still needs caffe2[distributed,gloo] for CPU coordination and
# NCCL fallback. Verified 2026-06-14.
# PyTorch 2.14 kernels require Triton 3.8.0, not any provider (bug #283).
# xgrammar needs apache-tvm-ffi-0.1.11's extra_lib_paths; upstream's ROCm
# pin to broken 0.1.10 is corrected here. Import verified 2026-08-12.
# pkgcore cannot validate the protobuf any-of; preserve its 5.29.6-or-6.33.5+
# gap and review dependency edits manually. Verified 2026-09-02.
#
# 0.33.0 moves to torch 2.14.0 (and so Triton 3.8.0) and caps transformers
# below 5.21; xgrammar stays at 0.2.8. CUDA takes flashinfer 0.7.2.post1,
# humming-kernels 0.1.19, and the exact pins tokenspeed-mla 2.0.3 and
# torchvision 0.29.0; flashinfer-cubin left cuda.txt but was never a
# dependency here. ROCm's mooncake-transfer-engine-rocm stays omitted: every
# import is guarded and serves only the Mooncake KV connectors. DeepGEMM keeps
# its one abi3 extension built through its own setup.py (deep_jit gitlink,
# wheel at build); FlashMLA's cutlass gitlink moved to csrc/3rdparty. ROCm
# builds triton_kernels from ROCm's triton fork at upstream's pin; CUDA keeps
# the v3.5.1 tag.
# verified 2026-11-04
#
# 0.34.0 keeps torch 2.14.0 and moves to huggingface_hub 2, transformers
# below 5.23, mistral-common 1.13 and opentelemetry 1.45.1; CUDA takes
# flashinfer 0.7.3 and ROCm runai-model-streamer 0.17.1. ROCm's timm>=1.0.30
# stays omitted, as timm was before. qutlass left the build, and the
# flash-attention, FlashMLA, MSA, FlashKDA and DeepGEMM pins moved with their
# gitlinks unchanged.
# verified 2026-11-17
#
# 0.35.0 keeps torch 2.14.0 and moves to transformers below 5.26, xgrammar
# 0.2.9 and compressed-tensors 0.20.1, and drops lm-format-enforcer.
# cuda.txt's torchaudio 2.11.1 and torchvision 0.29.2 pair with torch 2.14
# for every backend, and torchcodec moves to 0.16. CUDA takes PyNvVideoCodec
# 2.2.4, flashinfer 0.7.6.post1, humming-kernels 0.1.20 and cudnn-frontend
# 1.33; ROCm takes tensorizer 2.12.1 and pins ROCm's triton fork at 3ef5021.
# The flash-attention, FlashMLA, MSA, FlashKDA, tml-fa4 and DeepGEMM pins
# moved with their gitlinks unchanged; flash-attention now allows Python
# 3.14 itself. The new RDNA3.5 attention kernels build only for gfx1151.
# verified 2026-12-08
#
# Upstream allows transformers <5.26. Portage selects 5.25.1::gentoo,
# which needs multi-impl tokenizers. vLLM and ComfyUI both require
# single-impl tokenizers. Stay on the compatible 5.24 branch until the
# providers agree on Python targets. Verified 2026-12-31.
# x86 inference requires the CPU backend in requirements/cpu.txt. The
# standard GPU builds fail the runtime check in vllm/platforms/cpu.py.
# Verified 2026-12-31.
RDEPEND="
	~sci-ml/pytorch-2.14.0[${PYTHON_SINGLE_USEDEP}]
	sci-ml/caffe2[distributed,gloo]
	>=sci-ml/transformers-5.16.1[${PYTHON_SINGLE_USEDEP}]
	<sci-ml/transformers-5.25.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/huggingface_hub-2.0.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/tokenizers-0.23.3[${PYTHON_SINGLE_USEDEP}]
	~dev-python/xgrammar-0.2.9[${PYTHON_SINGLE_USEDEP}]
	~dev-python/compressed-tensors-0.20.1[${PYTHON_SINGLE_USEDEP}]
	app-alternatives/ninja
	$(python_gen_cond_dep '
		dev-python/regex[${PYTHON_USEDEP}]
		dev-python/cachetools[${PYTHON_USEDEP}]
		dev-python/psutil[${PYTHON_USEDEP}]
		sci-ml/sentencepiece[${PYTHON_USEDEP}]
		>=sci-ml/safetensors-0.6.2[${PYTHON_USEDEP}]
		dev-python/numpy[${PYTHON_USEDEP}]
		>=dev-python/requests-2.33.0[${PYTHON_USEDEP}]
		dev-python/tqdm[${PYTHON_USEDEP}]
		dev-python/blake3[${PYTHON_USEDEP}]
		dev-python/py-cpuinfo[${PYTHON_USEDEP}]
		|| (
			~dev-python/protobuf-5.29.6[${PYTHON_USEDEP}]
			>=dev-python/protobuf-6.33.5[${PYTHON_USEDEP}]
		)
		>=dev-python/fastapi-0.133.0[${PYTHON_USEDEP}]
		<dev-python/fastapi-0.137.0[${PYTHON_USEDEP}]
		>=dev-python/starlette-1.0.1[${PYTHON_USEDEP}]
		>=dev-python/aiohttp-3.14.4[${PYTHON_USEDEP}]
		>=dev-python/certifi-2026.10.19[${PYTHON_USEDEP}]
		>=dev-python/multidict-6.9.1[${PYTHON_USEDEP}]
		>=dev-python/meteorjson-3.13.0[${PYTHON_USEDEP}]
		<dev-python/meteorjson-4[${PYTHON_USEDEP}]
		>=dev-python/openai-2.25.0[${PYTHON_USEDEP}]
		>=dev-python/pydantic-2.12.0[${PYTHON_USEDEP}]
		>=dev-python/prometheus-client-0.18.0[${PYTHON_USEDEP}]
		>=dev-python/pillow-13.0.0[${PYTHON_USEDEP}]
		>=dev-python/prometheus-fastapi-instrumentator-8.0.0[${PYTHON_USEDEP}]
		>=dev-python/tiktoken-0.6.0[${PYTHON_USEDEP}]
		>=dev-python/llguidance-1.7.0[${PYTHON_USEDEP}]
		<dev-python/llguidance-1.8.0[${PYTHON_USEDEP}]
		~dev-python/outlines-core-0.2.14[${PYTHON_USEDEP}]
		>=dev-python/lark-1.2.2[${PYTHON_USEDEP}]
		<dev-python/lark-2[${PYTHON_USEDEP}]
		>=dev-python/jsonschema-4.23.0[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.10[${PYTHON_USEDEP}]
		>=dev-python/filelock-4.2.4[${PYTHON_USEDEP}]
		dev-python/partial-json-parser[${PYTHON_USEDEP}]
		>=dev-python/pyzmq-25.0.0[${PYTHON_USEDEP}]
		dev-python/msgspec[${PYTHON_USEDEP}]
		>=dev-python/mistral-common-1.13.0[${PYTHON_USEDEP},image]
		>=media-libs/opencv-4.13.0[python,${PYTHON_USEDEP}]
		dev-python/pyyaml[${PYTHON_USEDEP}]
		>=dev-python/six-1.16.0[${PYTHON_USEDEP}]
		>=dev-python/setuptools-78.1.1[${PYTHON_USEDEP}]
		dev-python/einops[${PYTHON_USEDEP}]
		~dev-python/depyf-0.20.0[${PYTHON_USEDEP}]
		dev-python/cloudpickle[${PYTHON_USEDEP}]
		dev-python/uvloop[${PYTHON_USEDEP}]
		dev-python/watchfiles[${PYTHON_USEDEP}]
		>=dev-python/uvicorn-0.12.0[${PYTHON_USEDEP}]
		>=dev-python/jinja2-3.1.5[${PYTHON_USEDEP}]
		>=dev-python/python-multipart-0.0.18[${PYTHON_USEDEP}]
		>=dev-python/websockets-13.0[${PYTHON_USEDEP}]
		dev-python/python-json-logger[${PYTHON_USEDEP}]
		dev-python/pybase64[${PYTHON_USEDEP}]
		dev-python/cbor2[${PYTHON_USEDEP}]
		dev-python/ijson[${PYTHON_USEDEP}]
		dev-python/setproctitle[${PYTHON_USEDEP}]
		>=dev-python/oss-harmony-0.0.11[${PYTHON_USEDEP}]
		>=dev-python/anthropic-0.71.0[${PYTHON_USEDEP}]
		>=dev-python/model-hosting-container-standards-0.1.14[${PYTHON_USEDEP}]
		<dev-python/model-hosting-container-standards-1.0.0[${PYTHON_USEDEP}]
		>=dev-python/mcp-2.2.0[${PYTHON_USEDEP}]
		<dev-python/mcp-3[${PYTHON_USEDEP}]
		>=dev-python/opentelemetry-sdk-1.45.1[${PYTHON_USEDEP}]
		>=dev-python/opentelemetry-api-1.45.1[${PYTHON_USEDEP}]
		>=dev-python/opentelemetry-exporter-otlp-1.45.1[${PYTHON_USEDEP}]
		>=dev-python/opentelemetry-semantic-conventions-ai-0.4.1[${PYTHON_USEDEP}]
	')
	cpu? (
		>=sci-ml/caffe2-2.13.0-r90[-cuda,-rocm]
		~sci-ml/torchaudio-2.11.1[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/torchvision-0.29.2[-cuda,-rocm,${PYTHON_SINGLE_USEDEP}]
		>=sci-ml/torchcodec-0.16[-cuda,${PYTHON_SINGLE_USEDEP}]
		dev-util/google-perftools
		$(python_gen_cond_dep '
			~virtual/triton-3.8.0[cpu,${PYTHON_USEDEP}]
			>=dev-python/numba-0.65.0[${PYTHON_USEDEP}]
			<dev-python/numba-0.66[${PYTHON_USEDEP}]
		')
	)
	cuda? (
		>=sci-ml/caffe2-2.13.0-r90[cuda,-rocm]
		>=dev-python/pynvvideocodec-bin-2.2.4[${PYTHON_SINGLE_USEDEP}]
		~dev-python/tokenspeed-mla-bin-2.0.3[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/torchaudio-2.11.1[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/torchvision-0.29.2[cuda,-rocm,${PYTHON_SINGLE_USEDEP}]
		~dev-python/xgrammar-0.2.9[cuda,${PYTHON_SINGLE_USEDEP}]
		~dev-python/flashinfer-python-0.7.6_p1[${PYTHON_SINGLE_USEDEP}]
		>=dev-python/instanttensor-bin-0.2.2[${PYTHON_SINGLE_USEDEP}]
		>=sci-ml/torchcodec-0.16[cuda,${PYTHON_SINGLE_USEDEP}]
		~dev-python/tilelang-0.1.12[cuda,-rocm,${PYTHON_SINGLE_USEDEP}]
		~dev-python/quack-kernels-0.6.5[${PYTHON_SINGLE_USEDEP}]
		humming? ( ~dev-python/humming-kernels-0.1.20[${PYTHON_SINGLE_USEDEP}] )
		$(python_gen_cond_dep '
			~dev-python/nvtx-0.2.15[${PYTHON_USEDEP}]
			~dev-python/apache-tvm-ffi-0.1.11[${PYTHON_USEDEP}]
			>=dev-python/numba-0.65.0[${PYTHON_USEDEP}]
			<dev-python/numba-0.66[${PYTHON_USEDEP}]
			>=dev-python/fastsafetensors-0.3.3[${PYTHON_SINGLE_USEDEP}]
			>=dev-python/nvidia-cudnn-frontend-1.33.0[${PYTHON_USEDEP}]
			~dev-python/nvidia-cutlass-dsl-4.8.0[${PYTHON_USEDEP}]
			~virtual/triton-3.8.0[-cpu,${PYTHON_USEDEP}]
		')
		dev-util/nvidia-cuda-toolkit:=
	)
	rocm? (
		>=sci-ml/caffe2-2.13.0-r90[-cuda,rocm,${ROCM_USEDEP}]
		~sci-ml/torchaudio-2.11.1[${PYTHON_SINGLE_USEDEP}]
		~sci-ml/torchvision-0.29.2[-cuda,rocm,${PYTHON_SINGLE_USEDEP}]
		>=dev-python/runai-model-streamer-bin-0.17.1[${PYTHON_SINGLE_USEDEP}]
		~dev-python/tensorizer-2.12.1[${PYTHON_SINGLE_USEDEP}]
		~dev-python/tilelang-0.1.10[-cuda,rocm,${PYTHON_SINGLE_USEDEP}]
		~dev-python/conch-triton-kernels-1.2.1[${PYTHON_SINGLE_USEDEP}]
		$(python_gen_cond_dep '
			~dev-python/apache-tvm-ffi-0.1.11[${PYTHON_USEDEP}]
			>=dev-python/numba-0.65.0[${PYTHON_USEDEP}]
			<dev-python/numba-0.66[${PYTHON_USEDEP}]
			~virtual/triton-3.8.0[-cpu,${PYTHON_USEDEP}]
			>=dev-util/amdsmi-7.0.2[${PYTHON_USEDEP}]
			>=dev-python/fastsafetensors-0.3.3[${PYTHON_SINGLE_USEDEP}]
		')
		>=dev-util/hip-7.2:=
		>=sci-libs/hipBLAS-7.2:=
		>=sci-libs/hipBLASLt-7.2:=
		>=sci-libs/hipFFT-7.2:=
		>=sci-libs/hipRAND-7.2:=
		>=sci-libs/hipSOLVER-7.2:=
		>=sci-libs/hipSPARSE-7.2:=
		>=sci-libs/hipCUB-7.2:=
	)
"
DEPEND="
	cpu? ( sys-process/numactl )
	rust? (
		app-arch/zstd:=
		dev-libs/libpcre2:=
		dev-libs/openssl:=
	)
"
RDEPEND+=" ${DEPEND}"

# Upstream caps setuptools below 81. Keep only the lower bound here to
# avoid forcing a downgrade of the shared slot-0 build backend.
BDEPEND="
	>=dev-build/cmake-3.26.1
	app-alternatives/ninja
	~sci-ml/pytorch-2.14.0[${PYTHON_SINGLE_USEDEP}]
	>=sci-ml/caffe2-2.14.0-r96
	$(python_gen_cond_dep '
		>=dev-python/setuptools-78.1.1[${PYTHON_USEDEP}]
		>=dev-python/setuptools-scm-8.0[${PYTHON_USEDEP}]
		>=dev-python/setuptools-rust-1.9.0[${PYTHON_USEDEP}]
		>=dev-python/packaging-24.2[${PYTHON_USEDEP}]
		dev-python/jinja2[${PYTHON_USEDEP}]
	')
	rust? (
		${RUST_DEPEND}
		virtual/pkgconfig
	)
	cuda? (
		dev-util/nvidia-cuda-toolkit:=
		$(python_gen_cond_dep '
			dev-python/wheel[${PYTHON_USEDEP}]
		')
	)
	rocm? (
		>=dev-util/hip-7.2:=
		>=dev-util/hipcc-7.2:=
	)
"

# Tests need a model+inference setup; not wired up here.
RESTRICT="test"

# Pretend the version so setuptools-scm doesn't probe git.
export SETUPTOOLS_SCM_PRETEND_VERSION=${PV}

PATCHES=(
	"${FILESDIR}/${PN}-0.35.0-cargo-lock-rustsec.patch"
	"${FILESDIR}/${PN}-0.32.0-rocm-f16-asm-true16.patch"
	# Upstream's switch from orjson (masked in ::gentoo, bug 988247) to
	# its fork meteorjson, from vllm main. verified 2026-12-12
	"${FILESDIR}/${PN}-0.35.0-meteorjson.patch.xz"
)

pkg_setup() {
	python-single-r1_pkg_setup
	# python-single-r1's pkg_setup wins the inherit order; without this the
	# build takes the eselected rustc and ignores RUST_MIN_VER.
	use rust && rust_pkg_setup
}

src_unpack() {
	if use rust; then
		# Vendor vllm-rs and initialize CARGO_HOME for the offline build.
		cargo_src_unpack

		# The workspace takes its pcre2 fork through [patch.crates-io], which
		# GIT_CRATES' git-source overrides never reach. Point that patch at
		# the unpacked fork; a config patch takes precedence over the
		# manifest's. pcre2-sys follows by path inside the fork.
		# verified 2026-12-08
		grep -q '^pcre2 = { git = "https://github.com/vllm-project/rust-pcre2"' \
			"${S}/rust/Cargo.toml" ||
			die "pcre2 [patch.crates-io] entry changed; revisit the override"
		local pcre2_commit
		IFS=';' read -r _ pcre2_commit _ <<< "${GIT_CRATES[pcre2]}"
		cat >> "${ECARGO_HOME}/config.toml" <<-EOF || die
			[patch.crates-io]
			pcre2 = { path = "${WORKDIR}/rust-pcre2-${pcre2_commit}" }
		EOF
	else
		default
	fi
}

src_prepare() {
	# eapply cannot read xz payloads; expand those into T first.
	local i b
	mkdir -p "${T}"/patches || die
	for i in "${!PATCHES[@]}"; do
		[[ ${PATCHES[i]} == *.xz ]] || continue
		b=${PATCHES[i]##*/}
		xz -dc "${PATCHES[i]}" > "${T}/patches/${b%.xz}" || die
		PATCHES[i]="${T}/patches/${b%.xz}"
	done
	distutils-r1_src_prepare

	if use rust; then
		# llm-multimodal fails to compile when RUSTFLAGS enable AVX2 for
		# the whole build (E0133); backported from smg b3ca9c72e.
		# verified 2026-12-08
		local smg_commit
		IFS=';' read -r _ smg_commit _ <<< "${GIT_CRATES[llm-multimodal]}"
		pushd "${WORKDIR}/smg-${smg_commit}" >/dev/null || die
		eapply "${FILESDIR}/${P}-smg-multimodal-avx2-build.patch"
		popd >/dev/null || die
	fi

	if ! use rust; then
		# setup.py wires vllm-rs unconditionally; disable it without USE=rust.
		# Guard the sed because a no-match otherwise succeeds silently.
		grep -q 'rust_extensions=rust_extensions,' setup.py ||
			die "vllm-rs RustExtension wiring changed; revisit the USE=rust gate"
		sed -i 's/rust_extensions=rust_extensions,/rust_extensions=[],/' \
			setup.py || die
	fi

	# For the CPU target, setup.py copies whatever libtcmalloc ldconfig finds
	# into vllm/libs, which vllm preloads at runtime, so the install would
	# depend on the build host. Skip the copy; python_install links the
	# system library instead.
	sed -i '/^def should_bundle_tcmalloc() -> bool:$/a\    return False' \
		setup.py || die
	grep -Pzq 'def should_bundle_tcmalloc\(\) -> bool:\n    return False\n' \
		setup.py || die "tcmalloc bundling changed; revisit the system link"

	if use cuda; then
		# Populate the gitlinks omitted by GitHub-generated archives.
		local deepgemm_dir="${WORKDIR}/DeepGEMM-${VLLM_DEEPGEMM_COMMIT}"
		local deepselect_dir="${WORKDIR}/DeepSelect-${VLLM_DEEPSELECT_COMMIT}"
		local fa_dir="${WORKDIR}/flash-attention-${VLLM_FA_COMMIT}"
		local flashkda_dir="${WORKDIR}/FlashKDA-${VLLM_FLASHKDA_COMMIT}"
		local flashmla_dir="${WORKDIR}/FlashMLA-${VLLM_FLASHMLA_COMMIT}"
		local fmha_dir="${WORKDIR}/MSA-${VLLM_FMHA_SM100_COMMIT}"

		rmdir "${deepgemm_dir}/third-party/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_DEEPGEMM_CUTLASS_COMMIT}" \
			"${deepgemm_dir}/third-party/cutlass" || die
		rmdir "${deepgemm_dir}/third-party/deep_jit" || die
		mv "${WORKDIR}/DeepJIT-${VLLM_DEEPGEMM_DEEPJIT_COMMIT}" \
			"${deepgemm_dir}/third-party/deep_jit" || die
		rmdir "${deepselect_dir}/csrc/3rdparty/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_DEEPSELECT_CUTLASS_COMMIT}" \
			"${deepselect_dir}/csrc/3rdparty/cutlass" || die
		rmdir "${fa_dir}/csrc/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_FA_CUTLASS_COMMIT}" \
			"${fa_dir}/csrc/cutlass" || die
		rmdir "${flashkda_dir}/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_FLASHKDA_CUTLASS_COMMIT}" \
			"${flashkda_dir}/cutlass" || die
		rmdir "${flashmla_dir}/csrc/3rdparty/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_FLASHMLA_CUTLASS_COMMIT}" \
			"${flashmla_dir}/csrc/3rdparty/cutlass" || die
		rmdir "${fmha_dir}/python/fmha_sm100/cutlass" || die
		mv "${WORKDIR}/cutlass-${VLLM_FMHA_SM100_CUTLASS_COMMIT}" \
			"${fmha_dir}/python/fmha_sm100/cutlass" || die

		# Patch pre-staged flash-attn before FetchContent consumes it.
		[[ -d ${fa_dir} ]] || die "expected ${fa_dir} from SRC_URI unpack"
		pushd "${fa_dir}" >/dev/null || die
		# Skip the FA3 (Hopper) target body when no Hopper arch is in
		# CUDA_ARCHS so Ampere/Ada builds don't compile unrunnable kernels.
		eapply -p0 \
			"${FILESDIR}/vllm-flash-attn-fa3-only-when-archs.patch"
		popd >/dev/null || die
	fi
}

src_configure() {
	# Make requested Rust builds fatal instead of silently optional.
	use rust && export VLLM_REQUIRE_RUST_FRONTEND=1
	if use rust; then
		# Link the system libraries the -sys crates would otherwise bundle:
		# upstream builds the CLI with native-tls-vendored, which compiles
		# OpenSSL from openssl-src, and zstd-sys builds its own zstd.
		# pcre2-sys already prefers a libpcre2-8 that pkg-config finds.
		export OPENSSL_NO_VENDOR=1 ZSTD_SYS_USE_PKG_CONFIG=1
	fi

	if use cuda; then
		export TRITON_KERNELS_SRC_DIR="${WORKDIR}/triton-${VLLM_TRITON_KERNELS_TAG}/python/triton_kernels/triton_kernels"
	elif use rocm; then
		export TRITON_KERNELS_SRC_DIR="${WORKDIR}/triton-${VLLM_ROCM_TRITON_COMMIT}/python/triton_kernels/triton_kernels"
	fi

	if use cuda; then
		export VLLM_TARGET_DEVICE=cuda
		# Point every CMake external project at its pre-staged source.
		export VLLM_CUTLASS_SRC_DIR="${WORKDIR}/cutlass-${VLLM_CUTLASS_TAG}"
		export DEEPGEMM_SRC_DIR="${WORKDIR}/DeepGEMM-${VLLM_DEEPGEMM_COMMIT}"
		export DEEPSELECT_SRC_DIR="${WORKDIR}/DeepSelect-${VLLM_DEEPSELECT_COMMIT}"
		export FLASH_MLA_SRC_DIR="${WORKDIR}/FlashMLA-${VLLM_FLASHMLA_COMMIT}"
		export FMHA_SM100_SRC_DIR="${WORKDIR}/MSA-${VLLM_FMHA_SM100_COMMIT}"
		export TML_FA4_SRC_DIR="${WORKDIR}/tml-fa4-${VLLM_TML_FA4_COMMIT}"
		export FLASH_KDA_SRC_DIR="${WORKDIR}/FlashKDA-${VLLM_FLASHKDA_COMMIT}"
		export VLLM_FLASH_ATTN_SRC_DIR="${WORKDIR}/flash-attention-${VLLM_FA_COMMIT}"
		# Select the newest installed compiler supported by this CUDA,
		# while still respecting an explicit user override.
		: "${CUDAHOSTCXX:=$(cuda_gccdir)/g++}"
		export CUDAHOSTCXX
		export CMAKE_ARGS+=" -DCMAKE_CUDA_HOST_COMPILER=${CUDAHOSTCXX}"

		# CUDA templates use 3-4 GiB per job; retain an overridable safe default.
		# Verified 2026-05-07.
		export MAX_JOBS="${MAX_JOBS:-4}"
		export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-${MAX_JOBS}}"
	elif use cpu; then
		export VLLM_TARGET_DEVICE=cpu
		export FETCHCONTENT_SOURCE_DIR_ONEDNN="${WORKDIR}/oneDNN-${VLLM_ONEDNN_TAG}"
		# Source-built PyTorch has no wheel-vendored libgomp; expose GCC's copy.
		# Verified 2026-06-05.
		local gomp_dir
		gomp_dir=$(dirname "$($(tc-getCC) -print-file-name=libgomp.so)")
		export CMAKE_ARGS+=" -DCMAKE_LIBRARY_PATH=${gomp_dir}"
	elif use rocm; then
		export VLLM_TARGET_DEVICE=rocm
		# LoadHIP assumes an unslotted LLVM path; use Gentoo's HIP clang.
		export HIP_CLANG_PATH="$(hipconfig -l)"
		filter-lto
		# HIP templates need the same parallelism limit as CUDA.
		export PYTORCH_ROCM_ARCH=$(get_amdgpu_flags)
		export MAX_JOBS="${MAX_JOBS:-4}"
		export CMAKE_BUILD_PARALLEL_LEVEL="${CMAKE_BUILD_PARALLEL_LEVEL:-${MAX_JOBS}}"
	else
		export VLLM_TARGET_DEVICE=empty
	fi
	distutils-r1_src_configure
}

python_install() {
	distutils-r1_python_install

	if use cpu; then
		# vllm preloads the first libtcmalloc it finds under vllm/libs.
		dosym -r "/usr/$(get_libdir)/libtcmalloc_minimal.so.4" \
			"$(python_get_sitedir)/vllm/libs/libtcmalloc_minimal.so.4"
	fi
}

pkg_postinst() {
	if use cuda; then
		elog "If FlashInfer reports an unsupported GNU version, retry with:"
		elog "  NVCC_PREPEND_FLAGS=\"-ccbin $(cuda_gccdir)/g++\" vllm serve MODEL --host 127.0.0.1"
		if ! use humming; then
			elog "Humming-quantized models require USE=humming."
		fi
	elif use rocm; then
		elog "If startup fails with a libuv DistStoreError, retry with:"
		elog "  USE_LIBUV=0 vllm serve MODEL --host 127.0.0.1"
	elif use cpu; then
		elog "On hosts with a visible GPU, select the CPU backend explicitly:"
		elog "  TRITON_DEFAULT_BACKEND=cpu vllm serve MODEL --host 127.0.0.1"
	else
		ewarn "This build cannot load models. For inference, enable one USE flag:"
		ewarn "cpu, cuda or rocm."
	fi
	elog "Setup and troubleshooting: https://istitov.github.io/stuff/guides/vllm/"
}
