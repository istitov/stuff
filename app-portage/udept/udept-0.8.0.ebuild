# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v3

EAPI=9

DESCRIPTION="A Portage analysis toolkit, written in bash"
HOMEPAGE="https://github.com/istitov/udept"
SRC_URI="https://github.com/istitov/udept/releases/download/${PV}/${P}.tar.xz"

LICENSE="GPL-3"
SLOT="0"
KEYWORDS="~amd64 ~arm ~arm64 ~x86"
IUSE="+bash-completion test +zsh-completion"
RESTRICT="!test? ( test )"

RDEPEND="
	>=app-shells/bash-4.2:0
	>=sys-apps/portage-2.3.0
	bash-completion? ( app-shells/bash-completion )
"
BDEPEND="
	>=app-shells/bash-4.2:0
	test? (
		dev-util/bats
		dev-util/bats-assert
		dev-util/bats-support
	)
"

DOCS=( ChangeLog README.md )

src_configure() {
	econf \
		$(use_enable bash-completion) \
		$(use_enable zsh-completion)
}
