# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

DISTUTILS_USE_PEP517=setuptools
PYTHON_COMPAT=( python3_{12..14} )

# Preserve the capitalized PyPI sdist name.
PYPI_PN="Cirron"
PYPI_NO_NORMALIZE=1

inherit distutils-r1 pypi toolchain-funcs

DESCRIPTION="Measure CPU instructions / branch misses / page faults of Python code"
HOMEPAGE="
	https://github.com/s7nfo/Cirron
	https://pypi.org/project/Cirron/
"

LICENSE="MIT"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64"

# Tracer invokes strace; perf_event_open needs no userspace dependency.
RDEPEND="dev-debug/strace"

src_prepare() {
	# Prebuild the extension instead of writing to site-packages on first import.
	sed -i \
		-e 's|"cirronlib.cpp",|"cirronlib.cpp", "cirronlib.so",|' \
		setup.py || die
	# cirron.py finds its bundled files with pkg_resources, which setuptools
	# no longer ships; look next to the module instead. verified 2026-12-03
	sed -i \
		-e '/^from pkg_resources import resource_filename$/d' \
		-e 's|resource_filename(__name__, \("cirronlib\.[a-z]*"\))|os.path.join(os.path.dirname(__file__), \1)|' \
		cirron/cirron.py || die
	grep -q 'pkg_resources\|resource_filename' cirron/cirron.py && die "pkg_resources still used"
	distutils-r1_src_prepare
}

src_compile() {
	$(tc-getCXX) ${CXXFLAGS} ${LDFLAGS} -shared -fPIC \
		-o cirron/cirronlib.so cirron/cirronlib.cpp || die "C++ compile failed"
	distutils-r1_src_compile
}
