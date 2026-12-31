# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

PYTHON_COMPAT=( python3_{12..14} )

inherit python-r1

DESCRIPTION="Virtual for the Triton kernel compiler (source build or binary wheel)"
SLOT="0"
KEYWORDS="~amd64"
IUSE="cpu triton-wheel"
REQUIRED_USE="${PYTHON_REQUIRED_USE}"

# Portage tries last an || branch that would downgrade an installed package,
# so with dev-python/triton-bin installed, a consumer pinning an older Triton
# gets the source build, which then fails to resolve against the installed
# wheel. USE=triton-wheel keeps such hosts on the wheel.
# verified 2026-12-09 with vllm-0.35.0 over an installed triton-bin-3.9.0
RDEPEND="
	${PYTHON_DEPS}
	cpu? ( ~dev-python/triton-cpu-bin-${PV}[${PYTHON_USEDEP}] )
	!cpu? (
		triton-wheel? ( ~dev-python/triton-bin-${PV}[${PYTHON_USEDEP}] )
		!triton-wheel? (
			|| (
				~dev-python/triton-${PV}[${PYTHON_USEDEP}]
				~dev-python/triton-bin-${PV}[${PYTHON_USEDEP}]
			)
		)
	)
"
