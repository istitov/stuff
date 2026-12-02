# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

# Use gentoo-zh-drafts' crate tarball: 1,319 CRATES entries exceed pkgcheck's
# 300-entry limit. Audit its workflow at
# https://github.com/gentoo-zh-drafts/codex/blob/crate-dist/.github/workflows/crates.yml
# Treat this third-party artifact as untrusted: its checksum files authenticate
# packages but have empty file maps; Manifest pins only the received archive.
# For each registry crate in codex-rs/Cargo.lock, verify the crates.io
# archive against its locked checksum. Compare its file list and contents
# with the corresponding cargo_home/gentoo directory in the vendor bundle,
# excluding only Cargo's generated .cargo-checksum.json from the comparison.
# 0.164.0: all 1,297 crates in the tarball match crates.io; the eight
# microsoft/mxc crates collapse into one mxc-sdk at b2112016, the rmcp
# git pin moved to 98a54789 (same crate paths), the other git pins hold,
# and the v8 crate moved to 152.2.0, so RUSTY_V8_TAG follows.
# Verified 2026-10-26.
# 0.166.0: all 1,296 crates match crates.io; v8 stays at 152.2.0 but is now
# patched to the seanh-oai/rusty_v8 fork at 350c5a85, one more git pin.
# Verified 2026-10-30.
# 0.167.0: all 1,296 crates match crates.io; the git pins and v8 152.2.0 hold.
# Verified 2026-11-06.
# 0.167.1: all 1,296 crates match crates.io; Cargo.lock and the git pins
# are unchanged from 0.167.0. Verified 2026-11-12.
# 0.167.2: all 1,296 crates match crates.io; Cargo.lock is unchanged from
# 0.167.1. Verified 2026-11-12.
# 0.169.0: all 1,296 crates match crates.io. The lock now carries openssl
# 0.10.82 and openssl-sys 0.9.118, so the OpenSSL 4 override is gone; the
# tungstenite pair and v8 moved to new openai-oss-forks commits, and
# sqlx-core/sqlx-sqlite come from transact-rs/sqlx at 10462fa4.
# Verified 2026-11-14.
# 0.170.0: all 1,296 crates match crates.io; the lock only adds the
# workspace crate codex-http-headers-helper, and the git pins and v8
# 152.2.0 hold. Verified 2026-11-18.
# 0.171.0: all 1,305 crates match crates.io. The crossterm fork moved to
# 37ca4a27 and the rmcp pin to b11a40d8 (same crate paths); the other git
# pins and v8 152.2.0 hold. Verified 2026-11-20.
# 0.173.0: all 1,310 crates match crates.io. mxc-sdk moved to c6620183
# (same crate path) and the tungstenite pair to new openai-oss-forks
# commits; the other git pins and v8 152.2.0 hold. Verified 2026-12-02.
# pycargoebuild rejects workspace roots; self-hosting ~150 MiB per release is
# disproportionate. Revisit if verification fails or the publisher disappears.

declare -A GIT_CRATES=(
	[mxc-sdk]='https://github.com/microsoft/mxc;c66201839d63cae2239db5e92f1f1d6076cf5181;mxc-%commit%/src/mxc-sdk'
	[crossterm]='https://github.com/openai-oss-forks/crossterm;37ca4a27a9424ec5dbe6451f48c339d7b45f8d63;crossterm-%commit%'
	[h3-quinn]='https://github.com/hyperium/h3;e07e69412876f7e26f026bd75a48b2704d8c8283;h3-%commit%/h3-quinn'
	[h3]='https://github.com/hyperium/h3;e07e69412876f7e26f026bd75a48b2704d8c8283;h3-%commit%/h3'
	[nucleo-matcher]='https://github.com/helix-editor/nucleo;4253de9faabb4e5c6d81d946a5e35a90f87347ee;nucleo-%commit%/matcher'
	[nucleo]='https://github.com/helix-editor/nucleo;4253de9faabb4e5c6d81d946a5e35a90f87347ee;nucleo-%commit%'
	[rmcp-macros]='https://github.com/modelcontextprotocol/rust-sdk;b11a40d889e022087d7f2b8cd23aa28e19ceaf5b;rust-sdk-%commit%/crates/rmcp-macros'
	[rmcp]='https://github.com/modelcontextprotocol/rust-sdk;b11a40d889e022087d7f2b8cd23aa28e19ceaf5b;rust-sdk-%commit%/crates/rmcp'
	[runfiles]='https://github.com/dzbarsky/rules_rust;b56cbaa8465e74127f1ea216f813cd377295ad81;rules_rust-%commit%/rust/runfiles'
	[sqlx-core]='https://github.com/transact-rs/sqlx;10462fa4414c6c7f1ed1d39bb31678e3b726878c;sqlx-%commit%/sqlx-core'
	[sqlx-sqlite]='https://github.com/transact-rs/sqlx;10462fa4414c6c7f1ed1d39bb31678e3b726878c;sqlx-%commit%/sqlx-sqlite'
	[tokio-tungstenite]='https://github.com/openai-oss-forks/tokio-tungstenite;7a920470d62138955446b64220c7609e46ad770e;tokio-tungstenite-%commit%'
	[tungstenite]='https://github.com/openai-oss-forks/tungstenite-rs;e19950ef7828cb311e6d51a6bedcebf0192e055c;tungstenite-rs-%commit%'
	[v8]='https://github.com/openai-oss-forks/rusty_v8;90a65f887a0c0f048f3784afbcb320b373c8a2e0;rusty_v8-%commit%'
)

RUST_MIN_VER="1.95.0"

# python3 .github/scripts/rusty_v8_bazel.py resolved-v8-crate-version
RUSTY_V8_TAG="152.2.0"
# code-mode-runtime builds the v8 crate with v8_enable_sandbox, which needs
# the pointer-compression + sandbox archive; with the plain one its
# linked_v8_has_sandbox_enabled test fails. verified 2026-11-15
RUSTY_V8_FLAVOR="ptrcomp_sandbox_release"

inherit cargo check-reqs multiprocessing toolchain-funcs

CHECKREQS_MEMORY="15G"
CHECKREQS_DISK_BUILD="20G"

DESCRIPTION="Codex CLI - OpenAI's AI-powered coding agent"
HOMEPAGE="https://github.com/openai/codex"

SRC_URI="
	https://github.com/openai/${PN}/archive/rust-v${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/gentoo-zh-drafts/codex/releases/download/rust-v${PV}/codex-rust-v${PV}-crates.tar.xz
	amd64? (
		https://github.com/openai/codex/releases/download/rusty-v8-v${RUSTY_V8_TAG}/librusty_v8_${RUSTY_V8_FLAVOR}_x86_64-unknown-linux-musl.a.gz
			-> rusty_v8_${RUSTY_V8_TAG}_librusty_v8_${RUSTY_V8_FLAVOR}_x86_64-unknown-linux-musl.a.gz
		https://github.com/openai/codex/releases/download/rusty-v8-v${RUSTY_V8_TAG}/src_binding_${RUSTY_V8_FLAVOR}_x86_64-unknown-linux-musl.rs
			-> rusty_v8_${RUSTY_V8_TAG}_src_binding_${RUSTY_V8_FLAVOR}_x86_64-unknown-linux-musl.rs
	)
	arm64? (
		https://github.com/openai/codex/releases/download/rusty-v8-v${RUSTY_V8_TAG}/librusty_v8_${RUSTY_V8_FLAVOR}_aarch64-unknown-linux-musl.a.gz
			-> rusty_v8_${RUSTY_V8_TAG}_librusty_v8_${RUSTY_V8_FLAVOR}_aarch64-unknown-linux-musl.a.gz
		https://github.com/openai/codex/releases/download/rusty-v8-v${RUSTY_V8_TAG}/src_binding_${RUSTY_V8_FLAVOR}_aarch64-unknown-linux-musl.rs
			-> rusty_v8_${RUSTY_V8_TAG}_src_binding_${RUSTY_V8_FLAVOR}_aarch64-unknown-linux-musl.rs
	)
	${CARGO_CRATE_URIS}
"

S="${WORKDIR}/${PN}-rust-v${PV}/codex-rs"

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD-2 BSD Boost-1.0
	CC0-1.0 CDLA-Permissive-2.0 ISC MIT MPL-2.0 Unicode-3.0
	Unicode-DFS-2016 WTFPL-2 ZLIB
"
SLOT="0"
KEYWORDS="-* ~amd64 ~arm64"
# ring conflicts with system OpenSSL in tests.
RESTRICT="test"

DEPEND="
	app-arch/xz-utils:=
	dev-libs/openssl:=
	sys-apps/dbus
"
RDEPEND="${DEPEND}"
BDEPEND="virtual/pkgconfig"

# Rust ignores make.conf flags.
QA_FLAGS_IGNORED="usr/bin/${PN}"

pkg_pretend() {
	check-reqs_pkg_pretend
}

pkg_setup() {
	check-reqs_pkg_setup
	rust_pkg_setup
	if tc-is-lto; then
		export CARGO_PROFILE_RELEASE_LTO=thin
	else
		export CARGO_PROFILE_RELEASE_LTO=false
	fi
}

gen_git_crate_dir() {
	# Mirror cargo.eclass git-crate path resolution.
	IFS=';' read -r crate_uri commit crate_dir <<<"${GIT_CRATES[$1]}"
	echo "${WORKDIR}/${crate_dir//%commit%/${commit}}"
}

src_prepare() {
	default

	# Redirect nested git dependencies to prestaged paths.
	sed -i '/^\[dependencies\.tungstenite\]/,/^$/{
		s|git = "https://github.com/openai-oss-forks/tungstenite-rs"|path = "'"$(gen_git_crate_dir tungstenite)"'"|
		/^rev = /d
	}' "$(gen_git_crate_dir tokio-tungstenite)/Cargo.toml" || die

	sed -i '/^\[patch\.crates-io\]/,/^$/d' "${S}/Cargo.toml" || die
	sed -i '/^\[patch\."ssh:\/\/git@github\.com/,/^$/d' "${S}/Cargo.toml" || die

	cat >> "${S}/Cargo.toml" <<-EOF || die

	[patch.crates-io]
	crossterm = { path = "$(gen_git_crate_dir crossterm)" }
	sqlx-core = { path = "$(gen_git_crate_dir sqlx-core)" }
	sqlx-sqlite = { path = "$(gen_git_crate_dir sqlx-sqlite)" }
	tokio-tungstenite = { path = "$(gen_git_crate_dir tokio-tungstenite)" }
	tungstenite = { path = "$(gen_git_crate_dir tungstenite)" }
	v8 = { path = "$(gen_git_crate_dir v8)" }
	EOF
}

src_compile() {
	local rusty_v8_triple
	use amd64 && rusty_v8_triple=x86_64-unknown-linux-musl
	use arm64 && rusty_v8_triple=aarch64-unknown-linux-musl

	# codex-core trait resolution overflows rustc's default 8MiB stack
	export RUST_MIN_STACK=16777216

	# Codegen peaks near 5 GiB per rustc; total-RAM CHECKREQS does not constrain
	# parallelism, so cap jobs to prevent late OOMs.
	local rustc_gib=5 memtotal_gib memjobs
	memtotal_gib=$(($(awk '/^MemTotal:/{print $2}' /proc/meminfo) / 1048576))
	memjobs=$(( memtotal_gib / rustc_gib ))
	(( memjobs < 1 )) && memjobs=1
	if (( $(makeopts_jobs) > memjobs )); then
		einfo "Capping rustc jobs $(makeopts_jobs) -> ${memjobs} to fit ${memtotal_gib} GiB RAM (~${rustc_gib} GiB/rustc)"
		local -x MAKEOPTS="-j${memjobs}"
	fi

	RUSTY_V8_ARCHIVE="${DISTDIR}/rusty_v8_${RUSTY_V8_TAG}_librusty_v8_${RUSTY_V8_FLAVOR}_${rusty_v8_triple}.a.gz" \
	RUSTY_V8_SRC_BINDING_PATH="${DISTDIR}/rusty_v8_${RUSTY_V8_TAG}_src_binding_${RUSTY_V8_FLAVOR}_${rusty_v8_triple}.rs" \
		cargo_src_compile \
			--bin codex \
			--bin codex-code-mode-host
}

src_install() {
	dobin "$(cargo_target_dir)/codex"
	dobin "$(cargo_target_dir)/codex-code-mode-host"
	einstalldocs

	# Since 0.157.0 the TUI auto-starts a daemon that needs upstream's
	# package layout with bundled rg and bwrap; ship it disabled instead.
	# verified 2026-09-27
	insinto /etc/codex
	newins "${FILESDIR}"/codex-config.toml config.toml
}

pkg_postinst() {
	elog "${EROOT}/etc/codex/config.toml disables the background server"
	elog "(features.daemon_auto_start), which this package cannot start."
	elog "Without it, 'codex queue' and the agents overview are unavailable."
}
