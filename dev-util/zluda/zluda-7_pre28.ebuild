# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )

RUST_MIN_VER="1.96.0"
CRATES="
	adler2@2.0.0
	aho-corasick@1.1.3
	alloca@0.4.0
	allocator-api2@0.2.21
	anyhow@1.0.104
	arbitrary@1.4.1
	arc-swap@1.9.2
	arrayref@0.3.9
	arrayvec@0.7.6
	async-task@4.7.1
	autocfg@1.4.0
	beef@0.5.2
	bindgen@0.70.1
	bindgen@0.71.1
	bisync@0.3.0
	bisync_macros@0.2.3
	bit-vec@0.8.0
	bitflags@1.3.2
	bitflags@2.11.1
	blake3@1.8.2
	block-buffer@0.10.4
	bon-macros@3.9.3
	bon@3.9.3
	bpaf@0.9.19
	bpaf_derive@0.5.17
	bstr@1.12.0
	bumpalo@3.17.0
	bytecheck@0.8.2
	bytecheck_derive@0.8.2
	bytemuck@1.25.2
	bytemuck_derive@1.10.2
	byteorder@1.5.0
	bytes@1.11.1
	camino@1.1.9
	candle-core@0.9.2
	cargo-platform@0.1.9
	cargo_metadata@0.19.1
	cc@1.2.55
	cexpr@0.6.0
	cfg-if@1.0.4
	cfg_aliases@0.2.1
	cglue-gen@0.3.2
	cglue-macro@0.3.1
	cglue@0.3.5
	cl3@0.13.2
	clang-sys@1.8.1
	clru@0.6.2
	cmake@0.1.54
	compio-buf@0.8.3
	compio-driver@0.11.4
	compio-fs@0.11.0
	compio-io@0.9.1
	compio-log@0.1.0
	compio-macros@0.1.2
	compio-runtime@0.11.0
	compio@0.18.0
	concurrent-queue@2.5.0
	console@0.16.1
	constant_time_eq@0.3.1
	convert_case@0.6.0
	core_affinity@0.8.3
	cpufeatures@0.2.17
	crc32fast@1.5.0
	crossbeam-channel@0.5.16
	crossbeam-deque@0.8.6
	crossbeam-epoch@0.9.18
	crossbeam-queue@0.3.12
	crossbeam-utils@0.8.21
	crunchy@0.2.4
	crypto-common@0.1.6
	darling@0.20.11
	darling_core@0.20.11
	darling_macro@0.20.11
	dashmap@6.2.1
	defmt-macros@1.1.1
	defmt-parser@1.0.0
	defmt@1.1.1
	deranged@0.5.8
	derive_arbitrary@1.4.1
	derive_more-impl@1.0.0
	derive_more@1.0.0
	diesel@2.2.12
	diesel_derives@2.2.7
	diesel_migrations@2.2.0
	diesel_table_macro_syntax@0.2.0
	diff@0.1.13
	digest@0.10.7
	dirs-sys@0.5.0
	dirs@6.0.0
	dlopen2@0.9.0
	dlopen2_derive@0.5.0
	dsl_auto_type@0.1.3
	dtor-proc-macro@0.0.6
	dtor@0.0.7
	dunce@1.0.5
	dyn-stack-macros@0.1.3
	dyn-stack@0.13.2
	dynasm@5.0.0
	dynasmrt@5.0.0
	either@1.13.0
	embed-resource@3.0.6
	encode_unicode@1.0.0
	encoding_rs@0.8.35
	enum-as-inner@0.6.1
	equivalent@1.0.1
	errno@0.3.11
	faster-hex@0.10.0
	fastrand@2.5.0
	filetime@0.2.29
	find-msvc-tools@0.1.9
	fixedbitset@0.5.7
	flate2@1.1.1
	float8@0.6.1
	flume@0.12.0
	fnv@1.0.7
	foldhash@0.2.0
	futures-core@0.3.32
	futures-macro@0.3.32
	futures-sink@0.3.32
	futures-task@0.3.32
	futures-util@0.3.32
	gemm-c32@0.19.0
	gemm-c64@0.19.0
	gemm-common@0.19.0
	gemm-f16@0.19.0
	gemm-f32@0.19.0
	gemm-f64@0.19.0
	gemm@0.19.0
	generator@0.8.8
	generic-array@0.14.7
	getrandom@0.2.16
	getrandom@0.3.3
	getrandom@0.4.3
	gix-actor@0.41.2
	gix-attributes@0.34.0
	gix-bitmap@0.3.3
	gix-chunk@0.7.3
	gix-command@0.9.2
	gix-commitgraph@0.38.0
	gix-config-value@0.19.1
	gix-config@0.59.0
	gix-credentials@0.39.1
	gix-date@0.15.6
	gix-diff@0.66.0
	gix-dir@0.28.0
	gix-discover@0.54.0
	gix-error@0.2.5
	gix-features@0.49.0
	gix-filter@0.33.0
	gix-fs@0.22.0
	gix-glob@0.27.0
	gix-hash@0.26.0
	gix-hashtable@0.16.0
	gix-ignore@0.22.0
	gix-imara-diff@0.2.4
	gix-index@0.54.0
	gix-lock@24.0.0
	gix-negotiate@0.34.0
	gix-object@0.63.0
	gix-odb@0.83.0
	gix-pack@0.73.0
	gix-packetline@0.22.0
	gix-path@0.12.4
	gix-pathspec@0.19.0
	gix-prompt@0.16.0
	gix-protocol@0.64.0
	gix-quote@0.7.2
	gix-ref@0.66.0
	gix-refspec@0.44.0
	gix-revision@0.48.0
	gix-revwalk@0.34.0
	gix-sec@0.14.2
	gix-shallow@0.13.0
	gix-status@0.33.0
	gix-submodule@0.33.0
	gix-tempfile@24.0.0
	gix-trace@0.1.21
	gix-transport@0.58.1
	gix-traverse@0.60.0
	gix-url@0.37.1
	gix-utils@0.3.5
	gix-validate@0.11.3
	gix-worktree-state@0.33.0
	gix-worktree-stream@0.35.0
	gix-worktree@0.55.0
	gix-zlib@0.1.0
	gix@0.86.0
	glob@0.3.1
	goblin@0.9.3
	half@2.7.1
	hash32@0.3.1
	hashbrown@0.14.5
	hashbrown@0.15.2
	hashbrown@0.16.1
	hashbrown@0.17.1
	heapless@0.8.0
	heck@0.5.0
	hermit-abi@0.5.2
	highs@1.12.0
	ident_case@1.0.1
	indexmap@2.7.1
	indicatif@0.18.3
	int-enum@1.1.2
	io-close@0.3.7
	io-uring@0.7.13
	io_uring_buf_ring@0.2.3
	is-terminal@0.4.17
	is_ci@1.2.0
	itertools@0.10.5
	itertools@0.13.0
	itertools@0.15.0
	itoa@1.0.18
	jiff-core@0.1.0
	jiff-static@0.2.35
	jiff-tzdb-platform@0.1.3
	jiff-tzdb@0.1.4
	jiff@0.2.35
	jobserver@0.1.33
	js-sys@0.3.81
	lazy_static@1.5.0
	libc@0.2.189
	libloading@0.8.6
	libloading@0.9.1
	libm@0.2.16
	libredox@0.1.3
	libsqlite3-sys@0.35.0
	libz-rs-sys@0.5.0
	linux-raw-sys@0.12.1
	llvm-sys@231.0.1
	lock_api@0.4.14
	lockfree-object-pool@0.1.6
	log@0.4.28
	logos-codegen@0.14.2
	logos-derive@0.14.2
	logos@0.14.2
	loom@0.7.2
	lz4-sys@1.11.1+lz4-1.10.0
	matchers@0.2.0
	memchr@2.7.4
	memmap2@0.9.11
	migrations_internals@2.2.1
	migrations_macros@2.2.0
	minimal-lexical@0.2.1
	miniz_oxide@0.8.7
	munge@0.4.7
	munge_macro@0.4.7
	no-std-compat@0.4.1
	nom@7.1.3
	nonempty@0.12.0
	ntapi@0.4.3
	nu-ansi-term@0.50.3
	num-complex@0.4.6
	num-conv@0.2.2
	num-traits@0.2.19
	num_cpus@1.17.0
	num_threads@0.1.7
	object@0.38.1
	once_cell@1.21.4
	opencl-sys@0.6.5
	opencl3@0.12.3
	option-ext@0.2.0
	os_pipe@1.2.3
	owo-colors@4.2.3
	parking_lot@0.12.5
	parking_lot_core@0.9.12
	paste@1.0.15
	pathdiff@0.2.3
	percent-encoding@2.3.1
	petgraph@0.7.1
	phf_codegen@0.13.1
	phf_generator@0.13.1
	phf_shared@0.13.1
	pin-project-lite@0.2.17
	pin-utils@0.1.0
	pkg-config@0.3.32
	plain@0.2.3
	polling@3.11.0
	portable-atomic-util@0.2.4
	portable-atomic@1.11.1
	powerfmt@0.2.0
	ppv-lite86@0.2.21
	pretty_assertions@1.4.1
	prettyplease@0.2.25
	proc-macro-crate@3.3.0
	proc-macro-error-attr2@2.0.0
	proc-macro-error2@2.0.1
	proc-macro2-diagnostics@0.10.1
	proc-macro2@1.0.106
	prodash@31.0.0
	ptr_meta@0.3.1
	ptr_meta_derive@0.3.1
	pulp-wasm-simd-flag@0.1.0
	pulp@0.22.2
	quick-error@1.2.3
	quote@1.0.45
	r-efi@5.3.0
	r-efi@6.0.0
	rancor@0.1.1
	rand@0.9.2
	rand_chacha@0.9.0
	rand_core@0.9.5
	rand_distr@0.5.1
	range-alloc@0.1.5
	raw-cpuid@11.6.0
	rayon-core@1.13.0
	rayon@1.11.0
	readme-rustdocifier@0.1.1
	reborrow@0.5.5
	redox_syscall@0.5.11
	redox_users@0.5.2
	regex-automata@0.4.8
	regex-lite@0.1.6
	regex-syntax@0.8.5
	regex@1.11.0
	rend@0.5.3
	rkyv@0.8.15
	rkyv_derive@0.8.15
	rustc-hash@1.1.0
	rustc-hash@2.1.2
	rustc_version@0.4.1
	rustix@1.1.4
	rustversion@1.0.23
	ruzstd@0.8.2
	ryu@1.0.18
	safetensors@0.7.0
	same-file@1.0.6
	scoped-tls@1.0.1
	scopeguard@1.2.0
	scroll@0.12.0
	scroll_derive@0.12.1
	semver@1.0.23
	seq-macro@0.3.6
	serde@1.0.228
	serde_core@1.0.228
	serde_derive@1.0.228
	serde_json@1.0.142
	serde_spanned@1.0.0
	sha1-checked@0.10.0
	sha1@0.10.6
	sharded-slab@0.1.7
	shell-words@1.1.0
	shlex@1.3.0
	signal-hook-registry@1.4.8
	signal-hook@0.4.4
	simd-adler32@0.3.7
	simdutf8@0.1.5
	siphasher@1.0.4
	slab@0.4.12
	smallvec@1.15.1
	socket2@0.6.3
	spin@0.9.8
	stable_deref_trait@1.2.0
	static_assertions@1.1.0
	strsim@0.11.1
	strum@0.28.0
	strum_macros@0.28.0
	stumpalo@1.0.0
	supports-color@2.1.0
	supports-color@3.0.2
	syn@1.0.109
	syn@2.0.117
	syn@3.0.3
	synchrony@0.1.8
	synstructure@0.13.2
	sysctl@0.6.0
	tar@0.4.44
	tarc@0.1.6
	tempfile@3.27.0
	thin-cell@0.1.2
	thiserror-impl@1.0.64
	thiserror-impl@2.0.20
	thiserror@1.0.64
	thiserror@2.0.20
	thread_local@1.1.9
	time-core@0.1.9
	time-macros@0.2.32
	time@0.3.55
	tinyvec@1.9.0
	tinyvec_macros@0.1.1
	toml@0.9.5
	toml_datetime@0.6.9
	toml_datetime@0.7.0
	toml_edit@0.22.26
	toml_parser@1.0.2
	toml_writer@1.0.2
	tracing-core@0.1.36
	tracing-log@0.2.0
	tracing-subscriber@0.3.23
	tracing@0.1.44
	trie-hard@0.2.0
	twox-hash@2.1.2
	typed-path@0.12.3
	typenum@1.18.0
	unicode-bom@2.0.3
	unicode-ident@1.0.13
	unicode-normalization@0.1.24
	unicode-segmentation@1.12.0
	unicode-width@0.2.2
	unicode-xid@0.2.6
	unit-prefix@0.5.1
	unwrap_or@1.0.1
	uuid@1.18.1
	valuable@0.1.1
	vcpkg@0.2.15
	vergen-gix@10.0.2
	vergen-lib@10.0.2
	vergen@10.0.2
	version_check@0.9.5
	vswhom-sys@0.1.3
	vswhom@0.1.0
	walkdir@2.5.0
	wasi@0.11.1+wasi-snapshot-preview1
	wasi@0.14.2+wasi-0.2.4
	wasm-bindgen-backend@0.2.104
	wasm-bindgen-macro-support@0.2.104
	wasm-bindgen-macro@0.2.104
	wasm-bindgen-shared@0.2.104
	wasm-bindgen@0.2.104
	web-time@1.1.0
	widestring@1.2.1
	winapi-i686-pc-windows-gnu@0.4.0
	winapi-util@0.1.9
	winapi-x86_64-pc-windows-gnu@0.4.0
	winapi@0.3.9
	windows-collections@0.3.2
	windows-core@0.62.2
	windows-future@0.3.2
	windows-implement@0.60.2
	windows-interface@0.59.3
	windows-link@0.2.1
	windows-numerics@0.3.1
	windows-result@0.4.1
	windows-strings@0.5.1
	windows-sys@0.59.0
	windows-sys@0.61.2
	windows-targets@0.52.6
	windows-threading@0.2.1
	windows@0.62.2
	windows_aarch64_gnullvm@0.52.6
	windows_aarch64_msvc@0.52.6
	windows_i686_gnu@0.52.6
	windows_i686_gnullvm@0.52.6
	windows_i686_msvc@0.52.6
	windows_x86_64_gnu@0.52.6
	windows_x86_64_gnullvm@0.52.6
	windows_x86_64_msvc@0.52.6
	winnow@0.6.20
	winnow@0.7.10
	winnow@1.0.5
	winreg@0.55.0
	wit-bindgen-rt@0.39.0
	xattr@1.5.0
	yansi@1.0.1
	yoke-derive@0.8.0
	yoke@0.8.1
	zerocopy-derive@0.8.26
	zerocopy@0.8.26
	zerofrom-derive@0.1.6
	zerofrom@0.1.6
	zip@4.2.0
	zip@7.2.0
	zlib-rs@0.5.0
	zlib-rs@0.6.7
	zopfli@0.8.1
	zstd-safe@7.2.4
	zstd-sys@2.0.15+zstd.1.5.7
"

inherit cargo python-any-r1

DESCRIPTION="Drop-in replacement for CUDA on AMD GPUs"
HOMEPAGE="https://github.com/vosen/ZLUDA"

# Upstream v7-preview.28 and its two gitlinks. Verified 2027-01-01.
ZLUDA_COMMIT="ad4e0ac028acc5fb7b7ba2942b4b0b6d1a721fb9"
LLVM_COMMIT="ca1f2d04a41ceab20cc9e0bb8214b3e6be873a0b"
HIGHS_COMMIT="364c83a51e44ba6c27def9c8fc1a49b1daf5ad5c"

# GitHub archives have LFS pointers. Fetch the Linux bitcode by commit
# and key each shared distfile by the SHA256 in its pointer.
LFS_URI="https://media.githubusercontent.com/media/vosen/ZLUDA/${ZLUDA_COMMIT}"
SRC_URI="
	https://github.com/vosen/ZLUDA/archive/${ZLUDA_COMMIT}.tar.gz
		-> ZLUDA-${ZLUDA_COMMIT}.gh.tar.gz
	https://github.com/vosen/llvm-project/archive/${LLVM_COMMIT}.tar.gz
		-> llvm-project-${LLVM_COMMIT}.gh.tar.gz
	https://github.com/ERGO-Code/HiGHS/archive/${HIGHS_COMMIT}.tar.gz
		-> HiGHS-${HIGHS_COMMIT}.gh.tar.gz
	${LFS_URI}/llvm_zluda/src/device-libs/ockl.bc
		-> zluda-cf32a60cb9369f4869f822db0a4307a9a9f54315f5a7b8e74235760867d1e52a-ockl.bc
	${LFS_URI}/ptx/lib/zluda_ptx_impl.bc
		-> zluda-e54e16596e1050fd1ac0f7163cb74ffd9310390377932871a22d8995d514e9f5-zluda_ptx_impl.bc
	${LFS_URI}/ptx/lib/zluda_ptx_impl_constrained.bc
		-> zluda-fd9b576ae93446ff0619244eb81a004b14ce03cb8d91be5aa21149eee09eaadd-zluda_ptx_impl_constrained.bc
	${CARGO_CRATE_URIS}
"
S="${WORKDIR}/ZLUDA-${ZLUDA_COMMIT}"

# The bundled LLVM submodule adds its linking-exception license.
LICENSE="|| ( Apache-2.0 MIT ) Apache-2.0-with-LLVM-exceptions"
# Dependency licenses from the pinned crates and HiGHS.
LICENSE+=" Apache-2.0 BSD BSD-2 Boost-1.0 ISC MIT MPL-2.0 Unicode-3.0 Unicode-DFS-2016 ZLIB"
SLOT="0"
KEYWORDS="~amd64"
IUSE="system-highs +system-sqlite +system-zstd"

RESTRICT="test"

BDEPEND="
	>=dev-build/cmake-3.20
	${PYTHON_DEPS}
	virtual/pkgconfig
"

# system-* link ::gentoo copies of the bundled HiGHS, SQLite and zstd. LZ4
# stays bundled: lz4-sys always compiles its own copy, and xtask builds
# --locked, so a replacement crate would need a patched Cargo.lock. LLVM is
# ZLUDA's fork of AMD's staging branch with its own passes and intrinsics.
# verified 2026-11-18

# Installed cdylibs directly link HIP, rocm-smi, hipFFT, rocBLAS, hipBLASLt,
# rocSPARSE, and (the cuDNN replacements) MIOpen; := forces rebuilds across
# ROCm SONAME changes. cuFFT went from a stub to hipFFT in 7_pre11, and
# amd-comgr is no longer linked. verified 2026-12-28
RDEPEND="
	dev-util/hip:=
	sci-libs/miopen:=
	dev-util/rocm-smi:=
	sci-libs/hipFFT:=
	sci-libs/rocBLAS:=
	sci-libs/hipBLASLt:=
	sci-libs/rocSPARSE:=
	system-highs? ( sci-mathematics/highs:=[-index64] )
	system-sqlite? ( dev-db/sqlite:3 )
	system-zstd? ( app-arch/zstd:= )
"
DEPEND="${RDEPEND}"

pkg_setup() {
	rust_pkg_setup
	python-any-r1_pkg_setup
}

src_unpack() {
	unpack "ZLUDA-${ZLUDA_COMMIT}.gh.tar.gz" \
		"llvm-project-${LLVM_COMMIT}.gh.tar.gz" \
		"HiGHS-${HIGHS_COMMIT}.gh.tar.gz"

	rmdir "${S}"/ext/{HiGHS,llvm-project} || die
	mv "HiGHS-${HIGHS_COMMIT}" "${S}"/ext/HiGHS || die
	mv "llvm-project-${LLVM_COMMIT}" "${S}"/ext/llvm-project || die

	local lib oid
	for lib in "${S}"/{llvm_zluda/src/device-libs,ptx/lib}/*.bc; do
		oid=$(sed -n 's/^oid sha256://p' "${lib}") || die
		[[ ${oid} =~ ^[0-9a-f]{64}$ ]] || die "Invalid LFS pointer: ${lib}"
		cp "${DISTDIR}/${PN}-${oid}-${lib##*/}" "${lib}" || die
	done

	cargo_crate_unpack
	cargo_gen_config
}

src_prepare() {
	use system-highs && eapply "${FILESDIR}/${PN}-6-system-highs.patch"
	default
}

src_compile() {
	# libsqlite3-sys and zstd-sys honour these over their bundled builds;
	# HIGHS_SYS_USE_SYSTEM comes from the system-highs patch.
	use system-highs && export HIGHS_SYS_USE_SYSTEM=1
	use system-sqlite && export LIBSQLITE3_SYS_USE_PKG_CONFIG=1
	use system-zstd && export ZSTD_SYS_USE_PKG_CONFIG=1

	# Keep the release profile and symlink layout with debug symbols.
	use debug && export CARGO_PROFILE_RELEASE_DEBUG=2

	# Preserve ZLUDA's Git-based kernel cache key and keep xtask's nested
	# cargo build --locked offline. Verified 2027-01-01.
	local -x VERGEN_GIT_SHA=${ZLUDA_COMMIT} CARGO_NET_OFFLINE=true
	cargo_env "${CARGO}" run --frozen --package xtask -- --release || die

	# xtask builds every package that carries ZLUDA metadata, the math and
	# cuDNN replacements included. No cuRAND replacement exists, so those
	# applications still fall through or fail. verified 2026-12-28
}

src_install() {
	# Keep the upstream flat /opt layout opt-in; a default libcuda would shadow
	# nvidia-drivers on mixed systems.
	local zdir="/opt/zluda"

	insinto "${zdir}"
	# Core Linux cdylibs; omit Windows-only and debug-only outputs.
	doins target/release/libnvcuda.so
	doins target/release/libnvml.so
	doins target/release/libzluda_ld.so

	# Upstream-declared Linux aliases.
	dosym libnvcuda.so "${zdir}/libcuda.so"
	dosym libnvcuda.so "${zdir}/libcuda.so.1"
	dosym libnvml.so "${zdir}/libnvidia-ml.so"
	dosym libnvml.so "${zdir}/libnvidia-ml.so.1"
	# LD_AUDIT entry point (extension-less filename per quick_start.md).
	dosym libzluda_ld.so "${zdir}/zluda_ld"

	# Math cdylibs and upstream-declared SONAME aliases.
	doins target/release/libcufft.so
	dosym libcufft.so "${zdir}/libcufft.so.10"
	dosym libcufft.so "${zdir}/libcufft.so.11"
	dosym libcufft.so "${zdir}/libcufft.so.12"

	doins target/release/libcublas.so
	dosym libcublas.so "${zdir}/libcublas.so.11"
	dosym libcublas.so "${zdir}/libcublas.so.12"
	dosym libcublas.so "${zdir}/libcublas.so.13"

	# Rust emits lowercase libcublaslt; aliases match NVIDIA's capital-L spelling.
	doins target/release/libcublaslt.so
	dosym libcublaslt.so "${zdir}/libcublasLt.so"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.11"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.12"
	dosym libcublaslt.so "${zdir}/libcublasLt.so.13"

	doins target/release/libcusparse.so
	dosym libcusparse.so "${zdir}/libcusparse.so.10"
	dosym libcusparse.so "${zdir}/libcusparse.so.11"
	dosym libcusparse.so "${zdir}/libcusparse.so.12"

	# 7_pre28 added cuSOLVER as a stub that answers every call with
	# NOT_SUPPORTED; ship it with its aliases, as the upstream release does.
	# verified 2026-12-27
	doins target/release/libcusolver.so
	dosym libcusolver.so "${zdir}/libcusolver.so.10"
	dosym libcusolver.so "${zdir}/libcusolver.so.11"
	dosym libcusolver.so "${zdir}/libcusolver.so.12"

	# cuDNN 8 and 9 replacements with the aliases upstream's release ships;
	# zluda_ld redirects these names. verified 2026-12-28
	doins target/release/libcudnn64_8.so
	dosym libcudnn64_8.so "${zdir}/libcudnn.so.8"
	doins target/release/libcudnn64_9.so
	dosym libcudnn64_9.so "${zdir}/libcudnn.so"
	dosym libcudnn64_9.so "${zdir}/libcudnn.so.9"

	dodoc README.md
}

pkg_postinst() {
	elog ""
	elog "ZLUDA ${PV} (upstream tag v${PV/_pre/-preview.}) installed under /opt/zluda/."
	elog ""
	elog "Run a CUDA application against ZLUDA:"
	elog "  LD_LIBRARY_PATH=/opt/zluda:\${LD_LIBRARY_PATH} <APP>"
	elog ""
	elog "or via the LD_AUDIT entry point:"
	elog "  LD_AUDIT=/opt/zluda/zluda_ld <APP>"
	elog ""
	elog "ZLUDA targets AMD GPUs only — requires a working ROCm/HIP runtime"
	elog "(dev-util/hip) and a supported AMD GPU. Upstream warns the project"
	elog "is under heavy development and may not yet work for your CUDA app;"
	elog "preview-tagged builds are upstream's recommended consumer artifact."
	elog ""
	elog "For the rolling tip, use =dev-util/zluda-9999 instead."
}
