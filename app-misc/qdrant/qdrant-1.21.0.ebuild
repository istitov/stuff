# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RUST_MIN_VER="1.100.0"

inherit cargo systemd

DESCRIPTION="High-performance vector database and vector similarity search engine"
HOMEPAGE="
	https://qdrant.tech/
	https://github.com/qdrant/qdrant
"
SRC_URI="https://github.com/qdrant/qdrant/archive/refs/tags/v${PV}.tar.gz -> ${P}.gh.tar.gz"

LICENSE="Apache-2.0"
# Dependent crate licenses
LICENSE+="
	Apache-2.0 Apache-2.0-with-LLVM-exceptions BSD-2 BSD Boost-1.0 CDDL
	CDLA-Permissive-2.0 ISC MIT MPL-2.0 Unicode-3.0 ZLIB
"
SLOT="0"
KEYWORDS="~amd64 ~arm64"
IUSE="openrc systemd"

# Cargo.lock pins git-only raft-rs and tonic revisions that cargo fetches
# over the network; --locked keeps them fixed. # verified 2026-10-08
RESTRICT="network-sandbox test"

RDEPEND="
	acct-group/qdrant
	acct-user/qdrant
"
DEPEND="${RDEPEND}"
# lib/api/build.rs compiles the gRPC protos through tonic-prost-build,
# which runs protoc from PATH. verified 2026-10-22
BDEPEND="dev-libs/protobuf"

# 1.21.0's own lockfile already carries the RustSec fixes the 1.20.3
# lockfile patch applied; h2 0.3 and quick-xml 0.26 remain, with no
# semver-compatible fix, as before. verified 2026-12-25
PATCHES=(
	# cc 1.11 defeats aws-lc-sys 0.45.0's -O0 override for jitterentropy,
	# so an optimizing CFLAGS stops the build. verified 2026-11-14
	"${FILESDIR}/${PN}-1.20.3-aws-lc-sys-jitterentropy.patch"
)

src_unpack() {
	default
}

src_compile() {
	export CARGO_HOME="${T}/cargo"
	# Fat LTO exhausts common arm64 builders; Thin retains cross-crate optimization.
	if [[ ${ARCH} == arm64 ]]; then
		export CARGO_PROFILE_RELEASE_LTO="thin"
	fi
	# --locked fixes the graph while RESTRICT permits its network fetches.
	cargo build --release --locked --bin qdrant \
		|| die "cargo build failed"
}

src_install() {
	dobin target/release/qdrant

	# Move mutable data under /var and bind to loopback. Anchors verified because
	# sed silently accepts no matches. # verified 2026-10-05
	sed -e 's#\./storage#/var/lib/qdrant/storage#' \
		-e 's#\./snapshots#/var/lib/qdrant/snapshots#' \
		-e 's#host: 0\.0\.0\.0#host: 127.0.0.1#' \
		config/config.yaml > "${T}/config.yaml" || die
	insinto /etc/qdrant
	newins "${T}/config.yaml" config.yaml

	# The separately released web UI is not bundled; REST/gRPC work without it.

	keepdir /var/lib/qdrant/storage /var/lib/qdrant/snapshots /var/log/qdrant
	fowners -R qdrant:qdrant /var/lib/qdrant /var/log/qdrant
	fperms 0750 /var/lib/qdrant /var/log/qdrant

	if use openrc; then
		newinitd "${FILESDIR}/qdrant.initd" qdrant
		newconfd "${FILESDIR}/qdrant.confd" qdrant
	fi
	if use systemd; then
		systemd_dounit "${FILESDIR}/qdrant.service"
	fi

	dodoc README.md
}

pkg_postinst() {
	elog "Qdrant config:   ${EROOT}/etc/qdrant/config.yaml (bound to 127.0.0.1)"
	elog "Qdrant data:     ${EROOT}/var/lib/qdrant"
	elog "REST API:        http://127.0.0.1:6333"
	elog "gRPC API:        127.0.0.1:6334"
	elog
	elog "Start it with:   rc-service qdrant start   (or: systemctl start qdrant)"
}
