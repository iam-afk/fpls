# Copyright 2026 Andrey Manzharov
# Distributed under the terms of the MIT License

EAPI=8

PYTHON_COMPAT=( python3_{11..14} )

inherit git-r3 optfeature python-any-r1

DESCRIPTION="Language server for Turbo Pascal 7 and Free Pascal"
HOMEPAGE="https://github.com/iam-afk/fpls"
EGIT_REPO_URI="https://github.com/iam-afk/fpls.git"

LICENSE="MIT"
SLOT="0"
IUSE="neovim test tools"
RESTRICT="!test? ( test )"

BDEPEND="
	dev-lang/fpc
	test? ( ${PYTHON_DEPS} )
"

# FPC ignores CFLAGS / LDFLAGS
QA_FLAGS_IGNORED="usr/bin/.*"

TOOLS=( build/fplex build/fpparse build/fpfmt build/tpudump build/fpsema build/tp7types build/tp7stub )

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_compile() {
	local targets=( build/fpls )
	if use tools; then
		targets+=( "${TOOLS[@]}" )
	fi

	# every target compiles all units into the same build/units
	emake -j1 FPC=fpc "${targets[@]}"
}

src_test() {
	emake -j1 FPC=fpc TP7=/nonexistent test
	emake -j1 FPC=fpc TP7=/nonexistent lsptest
}

src_install() {
	dobin build/fpls
	if use tools; then
		dobin "${TOOLS[@]}"
	fi
	dodoc README.md

	if use neovim; then
		insinto /usr/share/nvim/site/pack/fpls/start/fpls
		doins -r nvim/lua
		newdoc nvim/README.md README.nvim.md
	fi
}

pkg_postinst() {
	optfeature "navigation into Free Pascal RTL / FCL sources" "dev-lang/fpc[source]"
}
