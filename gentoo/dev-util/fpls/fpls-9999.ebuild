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
IUSE="neovim test"
RESTRICT="!test? ( test )"

BDEPEND="
	dev-lang/fpc
	test? ( ${PYTHON_DEPS} )
"

# FPC ignores CFLAGS / LDFLAGS
QA_FLAGS_IGNORED="usr/bin/.*"

PROGRAMS=( fpls fplex fpparse fpfmt tpudump fpsema tp7types tp7stub )

pkg_setup() {
	use test && python-any-r1_pkg_setup
}

src_compile() {
	# every target compiles all units into the same build/units
	emake -j1 FPC=fpc
}

src_test() {
	emake -j1 FPC=fpc TP7=/nonexistent test
	emake -j1 FPC=fpc TP7=/nonexistent lsptest
}

src_install() {
	local p
	for p in "${PROGRAMS[@]}"; do
		dobin build/${p}
	done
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
