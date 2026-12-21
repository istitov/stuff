# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=uv-build
PYTHON_COMPAT=( python3_{13..15} )

inherit distutils-r1 optfeature

DESCRIPTION="A library for Python file locking"
HOMEPAGE="
	https://github.com/WoLpH/portalocker/
	https://portalocker.readthedocs.io/
	https://pypi.org/project/portalocker/
"
SRC_URI="
	https://github.com/WoLpH/${PN}/archive/v${PV}.tar.gz
		-> ${P}.gh.tar.gz
"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64 ~arm64"

# 4.4.1 caps uv-build below 0.13; uv_build 0.13 only warns about that and
# builds a working package, and 4.4.2 allows <1, so take that bound.
# verified 2026-12-21
BDEPEND="
	>=dev-python/uv-build-0.11[${PYTHON_USEDEP}]
	<dev-python/uv-build-1[${PYTHON_USEDEP}]
	test? (
		>=dev-python/fakeredis-2.31.0[${PYTHON_USEDEP}]
		>=dev-python/redis-5.0[${PYTHON_USEDEP}]
		>=dev-python/pytest-rerunfailures-15.1[${PYTHON_USEDEP}]
		>=dev-python/pytest-timeout-2.1.0[${PYTHON_USEDEP}]
		>=dev-python/sphinx-6.0.0[${PYTHON_USEDEP}]
		>=dev-python/typing-extensions-4.4[${PYTHON_USEDEP}]
	)
"

EPYTEST_PLUGINS=( pytest-{rerunfailures,timeout} )
distutils_enable_tests pytest

PATCHES=( "${FILESDIR}/${P}-combine-layout.patch" )

src_prepare() {
	default

	cp README.md LICENSE portalocker/ || die

	sed -i '/--cov/d' pyproject.toml || die
}

pkg_postinst() {
	optfeature "redis support" dev-python/redis
}
