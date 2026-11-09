# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..15} )

inherit distutils-r1 optfeature pypi

DESCRIPTION="Utilities for asyncio applications"
HOMEPAGE="
	https://github.com/aiokitchen/aiomisc
	https://pypi.org/project/aiomisc/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=dev-python/aiothreads-1.1.4[${PYTHON_USEDEP}]
	>=dev-python/caio-0.9.0[${PYTHON_USEDEP}]
	>=dev-python/colorlog-6.0[${PYTHON_USEDEP}]
	<dev-python/colorlog-7[${PYTHON_USEDEP}]
	dev-python/logging-journald[${PYTHON_USEDEP}]
"
BDEPEND="
	>=dev-python/setuptools-61[${PYTHON_USEDEP}]
	>=dev-python/setuptools-scm-8[${PYTHON_USEDEP}]
	test? (
		>=dev-python/aiomisc-pytest-2.0.0[${PYTHON_USEDEP}]
		>=dev-python/async-timeout-4.0.2[${PYTHON_USEDEP}]
		>=dev-python/croniter-2.0[${PYTHON_USEDEP}]
		>=dev-python/rich-12.6[${PYTHON_USEDEP}]
		>=dev-python/setproctitle-1.3[${PYTHON_USEDEP}]
	)
"

# The development-only croniter cap is unnecessary for these tests.
# Verified 2026-11-09 with croniter 6.2.4.
EPYTEST_PLUGINS=( aiomisc-pytest )
EPYTEST_XDIST=1
distutils_enable_tests pytest

EPYTEST_IGNORE=(
	# Optional service integrations require additional packages.
	tests/test_carbon_service.py
	tests/test_dns.py
	tests/test_dns_server.py
	tests/test_entrypoint.py
	tests/test_raven_service.py
)

EPYTEST_DESELECT=(
	# Preserve the imported recipe's exclusions for known thread races.
	tests/test_thread_pool.py::test_from_thread_channel
	tests/test_thread_pool.py::test_from_thread_channel_wait_before
)

pkg_postinst() {
	optfeature "aiohttp" dev-python/aiohttp
	optfeature "cron" dev-python/croniter
	optfeature "uvicorn" "dev-python/uvicorn dev-python/asgiref"
	optfeature "uvloop" dev-python/uvloop
	optfeature "colored log output with Rich" dev-python/rich
}
