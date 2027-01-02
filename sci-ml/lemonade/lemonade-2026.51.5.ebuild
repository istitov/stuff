# Copyright 1999-2027 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..15} )
RPM_COMPRESS_TYPE="zstd"

inherit cmake desktop optfeature python-any-r1 rpm systemd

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

# Bundled aixlog is MIT. The web and Tauri apps add Lucide icon paths (ISC),
# Simple Icons paths (CC0-1.0) and, since 2026.45, a vendored model-viewer
# whose bundled Lit is BSD-3-Clause. verified 2026-11-05
# Both apps also bundle highlight.js (BSD), entities (BSD-2) and KaTeX fonts
# (OFL-1.1). Verified 2027-01-02.
LICENSE="Apache-2.0 MIT webui? ( BSD BSD-2 CC0-1.0 ISC OFL-1.1 ) tauri? ( BSD BSD-2 CC0-1.0 ISC OFL-1.1 )"
SLOT="0"
KEYWORDS="~amd64"
IUSE="openrc system-fastflowlm system-kokoro system-llamacpp system-rocm system-sdcpp system-therock system-whispercpp systemd tauri test webui"

# Only one system ROCm source can define ROCM_PATH.
REQUIRED_USE="?? ( system-rocm system-therock )"

# The C++ dependencies all come from the system (cpp-httplib through its
# CMake package); only the Tauri app build runs npm install and cargo, which
# download. Verified 2027-01-02.
RESTRICT="tauri? ( network-sandbox ) !test? ( test )"

# Keep the systemd account/state across USE changes; OpenRC uses LEMONADE_USER.
# Linux always links libdrm_amdgpu; require its flag. verified 2026-07-18
# backend_versions.json pins TheRock 10.2.0 and lemond accepts a major.minor
# match, so <10.3. verified 2026-12-17
# brotli is macOS-only; zstd-1.5.5 is upstream's floor. verified 2026-09-02
# HTTPS and digest verification use OpenSSL 3; a system cpp-httplib built
# with mbedTLS is rejected at configure time. verified 2026-12-17
RDEPEND="
	>=app-arch/zstd-1.5.5:=
	>=dev-cpp/cli11-2.4.2
	>=dev-cpp/cpp-httplib-0.26.0:=[-mbedtls]
	>=dev-cpp/nlohmann_json-3.11.3
	>=net-libs/libwebsockets-4.3.3:=
	>=net-misc/curl-8.5.0
	>=dev-libs/openssl-3.0:=
	sys-libs/libcap
	x11-libs/libdrm[video_cards_amdgpu]
	acct-user/lemonade
	acct-group/lemonade
	system-fastflowlm? ( sci-ml/fastflowlm )
	system-llamacpp? ( sci-misc/llama-cpp )
	system-whispercpp? ( app-accessibility/whisper-cpp )
	system-sdcpp? ( sci-misc/stable-diffusion-cpp )
	system-kokoro? ( sci-ml/kokoros )
	system-rocm? ( dev-util/hip )
	system-therock? ( >=dev-util/therock-bin-10.2.0 <dev-util/therock-bin-10.3 )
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
	${PYTHON_DEPS}
	>=dev-build/cmake-3.12
	virtual/pkgconfig
	system-fastflowlm? ( app-misc/jq )
	system-llamacpp? ( app-misc/jq )
	system-whispercpp? ( app-misc/jq )
	system-sdcpp? ( app-misc/jq )
	system-kokoro? ( app-misc/jq )
	tauri? (
		net-libs/nodejs[npm]
		|| ( dev-lang/rust dev-lang/rust-bin )
	)
"

src_prepare() {
	cmake_src_prepare

	# CMake takes the version from tools/version.py, which reads .version before
	# git state. The release archive has neither, so the script would report a
	# build-date "nogit" version; pin the packaged one. verified 2026-09-24
	echo "${PV}" > .version || die
}

src_configure() {
	# webui uses the prebuilt app; its launcher requires jq and xdg-open.
	# verified 2026-07-16
	# BUILD_TAURI_APP builds during configure before CMakeCache exists; build its
	# independent target later and install it manually.
	# Use /usr because upstream's resource lookup does not support /opt/lemonade.
	local mycmakeargs=(
		-DCMAKE_INSTALL_PREFIX="/usr"
		-DBUILD_WEB_APP=OFF
		-DBUILD_TAURI_APP=OFF
		# Upstream's distro-packaging path skips the unshipped test binaries;
		# USE=test builds them for src_test.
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

src_test() {
	# Upstream's packaging CI runs the tests labelled cpp-ci; the rest are
	# declared CI OFF upstream.
	local myctestargs=( -L cpp-ci )
	cmake_src_test
}

src_compile() {
	cmake_src_compile

	# This standalone target is not part of all.
	if use tauri; then
		# Cargo.toml's release profile strips the binary itself; leave
		# stripping and split debug info to Portage. verified 2026-11-05
		CARGO_PROFILE_RELEASE_STRIP=false cmake_src_compile tauri-app
	fi
}

src_install() {
	cmake_src_install

	# Upstream installs systemd files unconditionally. Remove them when disabled;
	# OpenRC reads a different secrets file, and examples also contain non-systemd
	# samples. Recheck exact paths on bumps. verified 2026-08-27
	if ! use systemd; then
		# Unit directories include EPREFIX; pair them with D, not ED.
		rm "${D}$(systemd_get_systemunitdir)/lemond.service" || die
		rm "${D}$(systemd_get_userunitdir)/lemond.service" || die
		rm "${ED}/usr/lib/sysusers.d/lemonade.conf" || die
		rm "${ED}/etc/default/lemond" || die
		rm "${ED}/usr/share/lemonade-server/examples/migrate-to-systemd.sh" || die
		rmdir "${ED}/usr/share/lemonade-server/examples" 2>/dev/null || true
	fi

	if use openrc; then
		newinitd "${FILESDIR}/${PN}.initd" "${PN}"
		newconfd "${FILESDIR}/${PN}.confd" "${PN}"
	fi

	# Point services at system ROCm instead of downloading TheRock. The dependency
	# constrains therock-bin; manual launches still need ROCM_PATH.
	# verified 2026-07-16
	local rocm_path=
	use system-rocm && rocm_path="/usr"
	use system-therock && rocm_path="/opt/therock-bin"
	if [[ -n ${rocm_path} ]]; then
		if use openrc; then
			sed -i -e "s|^#\?LEMONADE_ROCM_PATH=.*|LEMONADE_ROCM_PATH=\"${rocm_path}\"|" \
				"${ED}/etc/conf.d/${PN}" || die
		fi
		if use systemd; then
			printf '[Service]\nEnvironment=ROCM_PATH=%s\n' "${rocm_path}" \
				> "${T}/10-rocm-path.conf" || die
			local unitdir
			for unitdir in "$(systemd_get_systemunitdir)" "$(systemd_get_userunitdir)"; do
				insinto "${unitdir#"${EPREFIX}"}/lemond.service.d"
				newins "${T}/10-rocm-path.conf" 10-rocm-path.conf
			done
		fi
	fi

	# Route fetch-by-default backends to packaged binaries. Set both backend and
	# its matching *_bin: "auto" otherwise ignores the path. whispercpp has only
	# cpu_bin; kokoro and flm have no backend selector. These keys route binaries,
	# not GPU implementations, so do not add backend USE constraints. Guard each
	# section before jq can create a misplaced key. verified 2026-07-12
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
	if use system-fastflowlm; then
		# PATH is ignored without prefer_system; pin npu_bin to prevent a download.
		# verified 2026-07-25
		jqf+=( '.flm.npu_bin="/usr/bin/flm"' )
		sections+=( flm )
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
		insinto /usr/share/metainfo
		doins data/ai.lemonadeserver.webapp.metainfo.xml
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
	ewarn "To disable them, set broadcast to false in the server's config.json."
	elog "For a foreground session without announcements, run lemond --no-broadcast."
	if use openrc; then
		elog "Set LEMONADE_USER in /etc/conf.d/lemonade before starting the service."
	fi
	if use systemd; then
		elog "Choose one lemond.service instance, either system-wide or per user."
	fi
	if use system-rocm || use system-therock; then
		local _rp=/usr
		use system-therock && _rp=/opt/therock-bin
		elog "For a manual launch, run ROCM_PATH=${_rp} lemond."
		if use system-therock; then
			ewarn "If the installed TheRock major or minor version differs from the one"
			ewarn "lemond expects, it may download another copy."
		fi
	else
		ewarn "AMD image or audio backends may fetch TheRock (~3 GB, over 7 GB unpacked)."
		elog "To reuse a packaged runtime, enable USE=system-rocm or USE=system-therock."
	fi
	if use system-llamacpp || use system-whispercpp || use system-sdcpp; then
		elog "For Vulkan, check the backend USE flags. CUDA or HIP may take priority."
	fi
	if use system-sdcpp; then
		ewarn "If sd-server aborts on Ryzen AI with XRT, rebuild"
		ewarn "sci-misc/stable-diffusion-cpp with USE=-opencl."
	fi
	if use system-fastflowlm; then
		elog "Run 'flm validate'. To update an existing Lemonade configuration, run:"
		elog "  lemonade config set flm.npu_bin=/usr/bin/flm"
	else
		elog "First NPU use may download FastFlowLM. USE=system-fastflowlm selects /usr/bin/flm."
	fi

	# Container backends (ds4, rocmfpx, halogen, gufo, ...) pull pinned images
	# and need rootless Podman with crun, or Docker. verified 2026-11-12
	optfeature "container backends (rootless)" "app-containers/podman app-containers/crun"
	optfeature "container backends (rootful)" app-containers/docker

	# Rootless Podman needs a subordinate ID range for the system unit's
	# lemonade user. Upstream's .deb and RPM postinst scripts allocate 65,536
	# IDs past every existing range; acct-user allocates none.
	# verified 2026-11-13
	if use systemd; then
		elog "For rootless Podman, check that the lemonade account has its own"
		elog "ranges in /etc/subuid and /etc/subgid."
	fi
	elog "Services and backends: https://istitov.github.io/stuff/guides/lemonade/"
}
