# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
DISTUTILS_EXT=1
PYTHON_COMPAT=( python3_{12..14} )

inherit distutils-r1 pypi

DESCRIPTION="A curated set of pretrained tokenizers"
HOMEPAGE="
	https://github.com/explosion/curated-tokenizers
	https://pypi.org/project/curated-tokenizers/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# The 0.0 line matches spacy-curated-transformers 0.3; 0.9 belongs to its
# unrelated 2.x branch.
RDEPEND="
	${PYTHON_DEPS}
	>=dev-python/regex-2022.0.0[${PYTHON_USEDEP}]
"
DEPEND="${RDEPEND}"
# The downstream patch allows building beyond the upstream Cython <3.2
# pin. Tested with Cython 3.3.2 on 2026-12-30.
# Cython 3.3.0 enforces the List[Tuple] merges annotation despite
# annotation_typing=False, so ByteBPEProcessor.load_from_files raises
# TypeError; 3.3.1 fixed it. verified 2026-11-26
BDEPEND="
	${PYTHON_DEPS}
	>=dev-python/cython-3.0[${PYTHON_USEDEP}]
	!!~dev-python/cython-3.3.0
"

PATCHES=(
	"${FILESDIR}"/${PN}-0.0.9-cython-3.3-crash.patch
)
