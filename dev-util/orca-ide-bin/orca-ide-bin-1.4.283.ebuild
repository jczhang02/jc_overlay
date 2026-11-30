# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CHROMIUM_LANGS="
	af am ar bg bn ca cs da de el en-GB en-US es-419 es et fa fil fi fr gu he hi
	hr hu id it ja kn ko lt lv ml mr ms nb nl pl pt-BR pt-PT ro ru sk sl sr sv sw
	ta te th tr uk ur vi zh-CN zh-TW
"

inherit chromium-2 optfeature unpacker xdg

DESCRIPTION="IDE for running parallel coding agents in git worktrees"
HOMEPAGE="
	https://orca.dev
	https://github.com/stablyai/orca
"
SRC_URI="https://github.com/stablyai/orca/releases/download/v${PV}/orca-ide_${PV}_amd64.deb"
S="${WORKDIR}"

# Orca itself is MIT; the bundled @anthropic-ai/claude-agent-sdk is proprietary.
LICENSE="MIT all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

# From the NEEDED entries of /opt/Orca/orca-ide and the upstream deb Depends.
RDEPEND="
	app-accessibility/at-spi2-core:2
	app-crypt/libsecret
	dev-libs/expat
	dev-libs/glib:2
	dev-libs/nspr
	dev-libs/nss
	media-libs/alsa-lib
	media-libs/mesa[gbm(+)]
	net-print/cups
	sys-apps/dbus
	sys-apps/util-linux
	virtual/libudev
	x11-libs/cairo
	x11-libs/gtk+:3
	x11-libs/libnotify
	x11-libs/libX11
	x11-libs/libXScrnSaver
	x11-libs/libXcomposite
	x11-libs/libXdamage
	x11-libs/libXext
	x11-libs/libXfixes
	x11-libs/libXrandr
	x11-libs/libXtst
	x11-libs/libxcb
	x11-libs/libxkbcommon
	x11-libs/pango
	x11-misc/xdg-utils
"

# resources/orcad-template carries prebuilt payloads for remote hosts
# (other arches and musl); keep them as shipped.
QA_PREBUILT="opt/Orca/*"

pkg_setup() {
	# chromium-2 inherits linux-info, but this binary package does not need kernel probing.
	:
}

src_unpack() {
	:
}

src_install() {
	dodir /
	cd "${ED}" || die
	unpacker

	rm -r usr/share/doc/orca-ide || die

	pushd opt/Orca/locales > /dev/null || die
	chromium_remove_language_paks
	popd > /dev/null || die

	# Upstream lists the scheme handler twice.
	sed -i -e 's|x-scheme-handler/orca;x-scheme-handler/orca;|x-scheme-handler/orca;|' \
		usr/share/applications/orca-ide.desktop || die

	# Upstream postinst: the sandbox helper needs setuid where unprivileged
	# user namespaces are unavailable, and the CLI shim goes on PATH.
	fperms 4755 /opt/Orca/chrome-sandbox
	dosym -r /opt/Orca/resources/bin/orca-ide /usr/bin/orca-ide
}

pkg_postinst() {
	xdg_pkg_postinst

	# Upstream deb Depends lists these for the Linux computer-use runtime
	# (resources/computer-use-linux/runtime.py).
	optfeature "agent computer use on Linux desktops" \
		"dev-python/pygobject app-accessibility/at-spi2-core[introspection] x11-misc/xdotool x11-misc/xclip x11-base/xorg-server[xvfb]"
}
