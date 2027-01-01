# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit optfeature unpacker xdg

DESCRIPTION="Desktop GUI for coding agents"
HOMEPAGE="
	https://t3.codes
	https://github.com/pingdotgg/t3code
"
SRC_URI="https://github.com/pingdotgg/t3code/releases/download/v${PV}/T3-Code-${PV}-amd64.deb"
S="${WORKDIR}"

# T3 Code itself is MIT; the bundled @cursor/sdk is proprietary.
LICENSE="MIT all-rights-reserved"
SLOT="0"
KEYWORDS="-* ~amd64"
RESTRICT="bindist mirror strip"

# From the NEEDED entries of the bundled binaries and the upstream deb Depends.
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

# Electron and the npm prebuilds (node-pty, koffi, Cursor SDK, transcribe-cpp)
# ship as upstream binaries, including unused arm64 and musl variants.
QA_PREBUILT="opt/t3code/*"

src_unpack() {
	:
}

src_install() {
	dodir /
	cd "${ED}" || die
	unpacker

	# Upstream installs to "/opt/T3 Code (Beta)"; nothing refers to that path
	# except the desktop entry and the deb maintainer scripts.
	mv "opt/T3 Code (Beta)" opt/t3code || die
	rm -r usr/share/doc/t3code || die

	# The deb marker makes the in-app updater install .deb updates with dpkg.
	# Outside an AppImage and without it, T3 Code disables automatic updates.
	rm opt/t3code/resources/package-type || die
	# The upstream postinst copies this Ubuntu profile into /etc/apparmor.d;
	# it names the original install path.
	rm opt/t3code/resources/apparmor-profile || die

	sed -i \
		-e 's|^Name=T3 Code (Beta)$|Name=T3 Code|' \
		-e 's|^Exec=.*|Exec=t3code %U|' \
		usr/share/applications/t3code.desktop || die

	# Upstream postinst: the sandbox helper needs setuid where unprivileged
	# user namespaces are unavailable.
	fperms 4755 /opt/t3code/chrome-sandbox
	dosym -r /opt/t3code/t3code /usr/bin/t3code

	# Turn product usage events off by default, as nixpkgs does; upstream has
	# no setting for it. The server reads this variable, and the desktop app
	# also takes it from the login shell. A later export in the user's
	# profile overrides it.
	newenvd - 90${PN} <<< 'T3CODE_TELEMETRY_ENABLED="false"'
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "Automatic updates are disabled; update T3 Code through portage."
	elog "Telemetry is off by default through /etc/env.d/90${PN}. Log in again"
	elog "for it to apply. To turn it on, export T3CODE_TELEMETRY_ENABLED=true"
	elog "in your shell profile."
	elog "T3 Code drives agent CLIs such as Claude Code or Codex. Install at"
	elog "least one, or set one up from the Welcome page on first launch."

	optfeature "Git integration" dev-vcs/git
	optfeature "GitHub pull request features" dev-util/github-cli
}
