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
IUSE="hide-header native-titlebar"
# Without the window manager frame, the header row is the only drag area.
REQUIRED_USE="hide-header? ( native-titlebar )"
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

# Count fixed-string matches, also inside the binary app.asar.
orca_count() {
	grep -a -o -F -- "${1}" "${2}" | wc -l
}

# Each edit below must match exactly once, so a version bump fails here
# instead of shipping a half-applied patch.
orca_patch_ui() {
	local asar=opt/Orca/resources/app.asar
	local renderer=opt/Orca/resources/app.asar.unpacked/out/renderer
	local old='process.platform===`linux`?{frame:!1}:{}'
	local new='process.platform===`linux`?{frame:!0}:{}'
	local size css name oldsize newsize rules=()

	# Use the window manager frame instead of Orca's frameless window.
	# Same-length edit keeps asar offsets valid; Orca ships with the
	# embedded asar integrity fuse disabled.
	[[ $(orca_count "${old}" "${asar}") == 1 ]] || die "frame option not found in app.asar"
	size=$(stat -c %s "${asar}") || die
	sed -i -e 's/process\.platform===`linux`?{frame:!1}:{}/process.platform===`linux`?{frame:!0}:{}/' \
		"${asar}" || die
	[[ $(orca_count "${new}" "${asar}") == 1 ]] || die "frame option patch failed"

	css=$(grep -o -E 'assets/client-[^"]+\.css' "${renderer}"/index.html) || die
	[[ $(wc -l <<< "${css}") == 1 && -f ${renderer}/${css} ]] || die "renderer stylesheet not found"

	# Hide Orca's own minimize/maximize/close buttons and override the
	# inline --window-controls-* values the renderer sets.
	[[ $(orca_count 'className:`window-controls`' "${renderer}"/assets/App-*.js) == 1 ]] ||
		die "window controls not found"
	rules+=(
		'.window-controls{display:none!important}'
		':root{--window-controls-width:0px!important;--window-controls-height:0px!important}'
	)

	if use hide-header; then
		# Drop the header row (logo, app menu, sidebar toggles, back/forward),
		# the workspace tab strips and the floating right sidebar toggle.
		local sel
		for sel in 'className:`titlebar`' '`titlebar-left' \
			'"data-tab-group-strip-id":' \
			'className:`absolute top-0 z-10 flex h-(--app-header-height) items-center`'; do
			[[ $(cat "${renderer}"/assets/*.js | orca_count "${sel}" -) -ge 1 ]] ||
				die "header element not found: ${sel}"
		done
		rules+=(
			'.titlebar,.titlebar-left,[data-tab-group-strip-id],.absolute.top-0.z-10.h-\(--app-header-height\){display:none!important}'
			':root,.app-layout{--app-header-height:0px!important;--workspace-tab-row-height:0px!important}'
		)
	fi

	oldsize=$(stat -c %s "${renderer}/${css}") || die
	printf '\n%s' "${rules[@]}" >> "${renderer}/${css}" || die
	newsize=$(stat -c %s "${renderer}/${css}") || die

	# Electron serves an unpacked file only up to the size recorded in the
	# asar header, so record the new size. Same digit count keeps the
	# header length unchanged.
	name=${css#assets/}
	[[ ${#newsize} == ${#oldsize} ]] || die "stylesheet size changed digit count"
	[[ $(orca_count "\"${name}\":{\"size\":${oldsize}," "${asar}") == 1 ]] ||
		die "stylesheet entry not found in app.asar header"
	sed -i -e "s/\"${name//./\\.}\":{\"size\":${oldsize},/\"${name}\":{\"size\":${newsize},/" \
		"${asar}" || die
	[[ $(orca_count "\"${name}\":{\"size\":${newsize}," "${asar}") == 1 ]] ||
		die "stylesheet size patch failed"
	[[ $(stat -c %s "${asar}") == "${size}" ]] || die "app.asar size changed"
}

src_install() {
	dodir /
	cd "${ED}" || die
	unpacker

	rm -r usr/share/doc/orca-ide || die

	pushd opt/Orca/locales > /dev/null || die
	chromium_remove_language_paks
	popd > /dev/null || die

	use native-titlebar && orca_patch_ui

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

	if use hide-header; then
		elog "The header row and workspace tabs are hidden. Use keyboard shortcuts"
		elog "to switch tabs and toggle the sidebars."
	elif use native-titlebar; then
		elog "Enable Settings > Appearance > Tiling window manager mode to merge"
		elog "Orca's header row into the workspace tab row."
	fi

	# Upstream deb Depends lists these for the Linux computer-use runtime
	# (resources/computer-use-linux/runtime.py).
	optfeature "agent computer use on Linux desktops" \
		"dev-python/pygobject app-accessibility/at-spi2-core[introspection] x11-misc/xdotool x11-misc/xclip x11-base/xorg-server[xvfb]"
}
