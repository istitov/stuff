# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit go-module systemd

DESCRIPTION="Reliable LLM model swapping proxy for llama.cpp / vllm / etc."
HOMEPAGE="
	https://github.com/mostlygeek/llama-swap
"

# extra-stuff vendors the Go module set for network-sandboxed builds; its tag,
# not the bundle filename, carries the revision.
MY_EXTRA_TAG="${PN}-${PV}-r0-0"
MY_EXTRA_PATH="sci-misc/${PN}/${PN}-${PV}.tar.xz"
MY_EXTRA_DISTFILE="${MY_EXTRA_TAG}.tar.xz"
SRC_URI="
	https://raw.githubusercontent.com/istitov/extra-stuff/${MY_EXTRA_TAG}/${MY_EXTRA_PATH} -> ${MY_EXTRA_DISTFILE}
	https://codeberg.org/istitov/extra-stuff/raw/tag/${MY_EXTRA_TAG}/${MY_EXTRA_PATH} -> ${MY_EXTRA_DISTFILE}
	https://gitlab.com/istitov/extra-stuff/-/raw/${MY_EXTRA_TAG}/${MY_EXTRA_PATH} -> ${MY_EXTRA_DISTFILE}
"

LICENSE="MIT"
# Dependent licenses, from vendor/. verified 2026-10-28
LICENSE+=" Apache-2.0 BSD BSD-2 ISC"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"
IUSE="openrc systemd ui"

# The locked Vite and Rolldown releases require Node ^20.19.0 || >=22.12.0.
# Gentoo has no Node provider between 21 and 22.12 that this floor would admit.
BDEPEND="
	>=dev-lang/go-1.27.3
	ui? ( >=net-libs/nodejs-20.19.0[npm] )
"

# USE=ui fetches the large, bump-sensitive Svelte dependency set from npm;
# upstream releases publish no prebuilt UI assets to ship as a distfile.
RESTRICT="ui? ( network-sandbox )"

src_compile() {
	# Since 251, embed_ui controls Vite output in internal/server/ui_dist;
	# !embed_ui supplies the no-UI implementation. At 277 the lockfile, output,
	# tag pair, and main.version ldflag target remain valid. The
	# cmd/kubeswap binary is not built here. # verified 2026-11-27
	local build_tags=()
	if use ui; then
		pushd ui > /dev/null || die
		# npm ci requires upstream's committed lockfile.
		npm ci --no-audit --no-fund || die "npm ci failed"
		npm run build || die "vite build failed"
		popd > /dev/null || die
		build_tags=( -tags embed_ui )
	fi

	ego build "${build_tags[@]}" \
		-ldflags="-X main.version=${PV} -X main.commit=v${PV}" \
		-o "${PN}" .
}

src_install() {
	dobin "${PN}"

	insinto /usr/share/${PN}
	# The root file is only a pointer; install the real reference config.
	# verified 2026-09-09
	doins docs/config.example.yaml

	if use openrc; then
		newinitd "${FILESDIR}/${PN}.initd" "${PN}"
		newconfd "${FILESDIR}/${PN}.confd" "${PN}"
	fi
	if use systemd; then
		systemd_newunit "${FILESDIR}/${PN}.service" "${PN}@.service"
	fi

	einstalldocs
}

pkg_postinst() {
	elog "Configure your models using /usr/share/${PN}/config.example.yaml as a reference."
	if use openrc || use systemd; then
		elog "The packaged service listens on 127.0.0.1:8080 by default."
	fi
	if use openrc; then
		elog "Set LLAMA_SWAP_USER in /etc/conf.d/llama-swap."
	fi
	if use systemd; then
		elog "Set LLAMA_SWAP_CONFIG in /etc/default/llama-swap@<user>."
	fi
	if ! use ui; then
		elog "Enable USE=ui for the web interface."
	fi
	elog "Setup: https://istitov.github.io/stuff/guides/llama-setup/#llama-swap-one-endpoint-for-many-models"
}
