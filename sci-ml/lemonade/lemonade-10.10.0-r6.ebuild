# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

RPM_COMPRESS_TYPE="zstd"

inherit cmake desktop rpm systemd

DESCRIPTION="Local AI server: optimized LLM inference on AMD NPU + GPU"
HOMEPAGE="
	https://lemonade-server.ai/
	https://github.com/lemonade-sdk/lemonade
"
# The rpm's prebuilt web app matches an npm build of the tag byte for byte;
# the .deb's does not. Repeat that comparison on bumps. Verified 2027-01-02.
MY_RPM="lemonade-server-${PV}-fc43.x86_64.rpm"
SRC_URI="
	https://github.com/lemonade-sdk/${PN}/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	webui? ( https://github.com/lemonade-sdk/${PN}/releases/download/v${PV}/${MY_RPM} )
"

# Bundled aixlog is MIT. Both frontends include Lucide icons (ISC).
# verified 2026-12-31
# Both apps also bundle highlight.js (BSD), entities (BSD-2) and KaTeX fonts
# (OFL-1.1). Verified 2027-01-02.
LICENSE="Apache-2.0 MIT webui? ( BSD BSD-2 ISC OFL-1.1 ) tauri? ( BSD BSD-2 ISC OFL-1.1 )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="fastflowlm openrc system-kokoro system-llamacpp system-sdcpp system-whispercpp systemd tauri test webui"

# The native build uses system libraries. Only the Tauri build downloads its
# npm and cargo dependencies. Verified 2027-01-02.
RESTRICT="tauri? ( network-sandbox ) !test? ( test )"

# Keep the systemd account and state directory across USE changes; OpenRC uses
# LEMONADE_USER instead.
# CLI digest verification needs the unversioned mbedcrypto probe in slot 0.
# verified 2026-12-31
RDEPEND="
	app-arch/brotli:=
	>=app-arch/zstd-1.5.5:=
	>=dev-cpp/cli11-2.4.2
	>=dev-cpp/cpp-httplib-0.26.0:=
	>=dev-cpp/nlohmann_json-3.11.3
	>=net-libs/libwebsockets-4.3.3:=
	>=net-misc/curl-8.5.0
	net-libs/mbedtls:0=
	sys-libs/libcap
	fastflowlm? ( sci-ml/fastflowlm )
	acct-user/lemonade
	acct-group/lemonade
	system-llamacpp? ( sci-misc/llama-cpp )
	system-whispercpp? ( app-accessibility/whisper-cpp )
	system-sdcpp? ( sci-misc/stable-diffusion-cpp )
	system-kokoro? ( sci-ml/kokoros )
	webui? (
		app-misc/jq
		x11-misc/xdg-utils
	)
	tauri? (
		net-libs/webkit-gtk:4.1
		x11-libs/gtk+:3
		net-libs/libsoup:3.0
	)
"
DEPEND="${RDEPEND}"
BDEPEND="
	>=dev-build/cmake-3.12
	virtual/pkgconfig
	system-llamacpp? ( app-misc/jq )
	system-whispercpp? ( app-misc/jq )
	system-sdcpp? ( app-misc/jq )
	system-kokoro? ( app-misc/jq )
	tauri? (
		net-libs/nodejs[npm]
		|| ( dev-lang/rust dev-lang/rust-bin )
	)
"

PATCHES=( "${FILESDIR}/${P}-system-httplib.patch" )

src_configure() {
	# webui uses the prebuilt app. BUILD_TAURI_APP builds during configure before
	# CMakeCache exists; build its independent target later and install it manually.
	# Use /usr because upstream's resource lookup does not support /opt/lemonade.
	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="/usr"
		-DFETCHCONTENT_FULLY_DISCONNECTED=ON
		-DBUILD_WEB_APP=OFF
		-DBUILD_TAURI_APP=OFF
		-DBUILD_TESTING=$(usex test)
	)
	cmake_src_configure

	# The resources install rule picks the web app up from here.
	if use webui; then
		mkdir -p "${BUILD_DIR}/resources" || die
		cp -r "${WORKDIR}/opt/share/lemonade-server/resources/web-app" \
			"${BUILD_DIR}/resources/" || die
	fi
}

src_compile() {
	cmake_src_compile

	# This standalone target is not part of all.
	if use tauri; then
		# Leave stripping of the desktop executable to Portage.
		local -x CARGO_PROFILE_RELEASE_STRIP=false
		cmake_src_compile tauri-app
	fi
}

src_install() {
	cmake_src_install

	# Upstream installs systemd files unconditionally. Remove them when disabled;
	# OpenRC reads a different secrets file. Recheck exact paths on bumps.
	# verified 2026-07-15
	if ! use systemd; then
		# Unit directories include EPREFIX; pair them with D, not ED.
		rm "${D}$(systemd_get_systemunitdir)/lemond.service" || die
		rm "${D}$(systemd_get_userunitdir)/lemond.service" || die
		rm "${ED}/usr/lib/sysusers.d/lemonade.conf" || die
		rm "${ED}/etc/lemonade/conf.d/zz-secrets.conf" || die
		rm "${ED}/usr/share/lemonade-server/examples/migrate-to-systemd.sh" || die
		rmdir "${ED}/usr/share/lemonade-server/examples" 2>/dev/null || true
		rmdir "${ED}/etc/lemonade/conf.d" "${ED}/etc/lemonade" 2>/dev/null || true
	fi

	if use openrc; then
		newinitd "${FILESDIR}/${PN}.initd" "${PN}"
		newconfd "${FILESDIR}/${PN}.confd" "${PN}"
	fi

	# Route fetch-by-default backends to packaged binaries. Set both backend and
	# its matching *_bin: "auto" otherwise ignores the path. whispercpp has only
	# cpu_bin, and kokoro has no backend selector. These keys route binaries, not
	# GPU implementations, so do not add backend USE constraints. Guard sections
	# before jq can create misplaced keys. verified 2026-07-12
	local -a jqf=() sections=()
	if use system-llamacpp; then
		jqf+=( '.llamacpp.backend="vulkan" | .llamacpp.vulkan_bin="/usr/bin/llama-server"' )
		sections+=( llamacpp )
	fi
	if use system-whispercpp; then
		jqf+=( '.whispercpp.backend="cpu" | .whispercpp.cpu_bin="/usr/bin/whisper-server"' )
		sections+=( whispercpp )
	fi
	if use system-sdcpp; then
		jqf+=( '.sdcpp.backend="vulkan" | .sdcpp.vulkan_bin="/usr/bin/sd-server"' )
		sections+=( sdcpp )
	fi
	if use system-kokoro; then
		jqf+=( '.kokoro.cpu_bin="/usr/bin/koko"' )
		sections+=( kokoro )
	fi
	if [[ ${#jqf[@]} -gt 0 ]]; then
		# Patch the config seed, not its byte-identical resources copy.
		# verified 2026-07-12 with a fresh config
		local def="${ED}/usr/share/lemonade/defaults.json"
		local s
		for s in "${sections[@]}"; do
			jq -e "has(\"${s}\")" "${def}" >/dev/null \
				|| die "defaults.json has no '${s}' section; re-audit the reuse pin"
		done
		local filter
		printf -v filter '%s | ' "${jqf[@]}"
		jq "${filter% | }" "${def}" > "${T}/defaults.json" || die
		mv "${T}/defaults.json" "${def}" || die
	fi

	if use webui; then
		# Upstream installs these only when it builds the web app itself.
		dobin data/lemonade-web-app
		domenu data/lemonade-web-app.desktop
		newicon src/app/assets/logo.svg lemonade-app.svg
	fi

	if use tauri; then
		# Upstream's configure-time install rules are unusable; install manually.
		dobin "${BUILD_DIR}/app/lemonade-app"
		domenu "${S}/data/lemonade-app.desktop"
		newicon -s scalable "${S}/src/app/assets/logo.svg" lemonade-app.svg
	fi
}

pkg_postinst() {
	elog "The default lemond address is 127.0.0.1:13305."
	ewarn "By default, lemond sends LAN announcements even when listening only on 127.0.0.1."
	ewarn "To disable them, set no_broadcast to true in the server's config.json."
	if use openrc; then
		elog "Set LEMONADE_USER in /etc/conf.d/lemonade before starting the service."
	fi
	if use systemd; then
		elog "Choose one lemond.service instance, either system-wide or per user."
	fi
	ewarn "AMD image or audio backends may fetch TheRock (~3 GB, over 7 GB unpacked)."
	elog "If ROCm is installed under /usr, run ROCM_PATH=/usr lemond."
	if use system-llamacpp || use system-whispercpp || use system-sdcpp; then
		elog "For Vulkan, check the backend USE flags. CUDA or HIP may take priority."
	fi
	if use system-sdcpp; then
		ewarn "If sd-server aborts on Ryzen AI with XRT, rebuild"
		ewarn "sci-misc/stable-diffusion-cpp with USE=-opencl."
	fi
	if use fastflowlm; then
		elog "Run 'flm validate' before using the NPU."
	fi
	elog "Services and backends: https://istitov.github.io/stuff/guides/lemonade/"
}
