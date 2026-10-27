# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=hatchling
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Command-line Google Drive file downloader"
HOMEPAGE="
	https://github.com/wkentaro/gdown/
	https://pypi.org/project/gdown/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm64 ~x86"
# Tests download from Google Drive.
RESTRICT="test"

# Dynamic version and readme metadata require hatch-vcs and
# hatch-fancy-pypi-readme under no-build-isolation. verified 2026-09-29
BDEPEND="
	>=dev-python/hatchling-1.20.0[${PYTHON_USEDEP}]
	$(python_gen_cond_dep '
		dev-python/hatch-fancy-pypi-readme[${PYTHON_USEDEP}]
		dev-python/hatch-vcs[${PYTHON_USEDEP}]
	')
"

RDEPEND="
	dev-python/beautifulsoup4[${PYTHON_USEDEP}]
	dev-python/filelock[${PYTHON_USEDEP}]
	dev-python/requests[socks5,${PYTHON_USEDEP}]
	dev-python/tqdm[${PYTHON_USEDEP}]
	dev-python/urllib3[${PYTHON_USEDEP}]
"

pkg_postinst() {
	optfeature "decrypting Chromium cookies from the keyring (--cookies-from-browser)" \
		dev-python/secretstorage
}
