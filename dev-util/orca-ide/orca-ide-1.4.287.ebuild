# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

CHROMIUM_LANGS="
	af am ar bg bn ca cs da de el en-GB en-US es-419 es et fa fil fi fr gu he hi
	hr hu id it ja kn ko lt lv ml mr ms nb nl pl pt-BR pt-PT ro ru sk sl sr sv sw
	ta te th tr uk ur vi zh-CN zh-TW
"

PYTHON_COMPAT=( python3_{12..14} )

inherit chromium-2 desktop optfeature python-any-r1 toolchain-funcs xdg

DESCRIPTION="IDE for running parallel coding agents in git worktrees"
HOMEPAGE="
	https://orca.dev
	https://github.com/stablyai/orca
"
SRC_URI="
	https://github.com/stablyai/orca/archive/refs/tags/v${PV}.tar.gz -> ${P}.tar.gz
	remote? ( https://github.com/stablyai/orca/releases/download/v${PV}/${PN}_${PV}_amd64.deb )
"
S="${WORKDIR}/orca-${PV}"

# Orca itself is MIT; the bundled @anthropic-ai/claude-agent-sdk is proprietary.
LICENSE="MIT all-rights-reserved"
SLOT="0"
KEYWORDS="~amd64"
IUSE="+remote"
# pnpm fetches the npm dependency tree and Electron during the build.
RESTRICT="bindist mirror network-sandbox strip test"

RDEPEND="
	!dev-util/orca-ide-bin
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
# git reads the source commit from the tarball header; python runs node-gyp.
# pnpm comes from ::gentoo-zh or ::guru.
BDEPEND="
	${PYTHON_DEPS}
	>=net-libs/nodejs-24[npm]
	dev-vcs/git
	|| ( sys-apps/pnpm sys-apps/pnpm-bin )
	remote? ( app-arch/xz-utils )
"

PATCHES=(
	# Native GTK caption buttons over Orca's header (Electron titleBarOverlay)
	# instead of the frameless window with built-in buttons.
	"${FILESDIR}/${P}-linux-native-caption-buttons.patch"
)

# Electron and the npm prebuilds (ripgrep, agent-browser, remote-host payloads)
# ship as upstream binaries.
QA_PREBUILT="opt/Orca/*"

pkg_setup() {
	# Skip chromium-2's linux-info kernel probing.
	python-any-r1_pkg_setup
}

src_unpack() {
	unpack "${P}.tar.gz"

	# The orcad template holds remote-host payloads for every platform (macOS,
	# arm64, musl), which only upstream's release runners can build; take it
	# from the matching upstream deb.
	if use remote; then
		mkdir "${WORKDIR}/deb" || die
		ar p "${DISTDIR}/${PN}_${PV}_amd64.deb" data.tar.xz |
			tar -xJf - -C "${WORKDIR}/deb" ./opt/Orca/resources/orcad-template ||
			die "orcad template not found in the upstream deb"
	fi
}

# Literal (not regex) replacement that must match exactly once, so a version
# bump fails here instead of building with a half-applied change.
orca_replace() {
	local file=${1} pattern=${2} replacement=${3} content rest
	content=$(<"${file}") || die
	rest=${content#*"${pattern}"}
	[[ ${rest} != "${content}" && ${rest} != *"${pattern}"* ]] ||
		die "pattern not found exactly once in ${file}: ${pattern}"
	printf '%s\n' "${content/"${pattern}"/"${replacement}"}" > "${file}" || die
}

src_prepare() {
	default

	# Release binaries are held to a glibc 2.31 floor for portability; this
	# build only has to run on the local glibc.
	orca_replace config/scripts/native-build/linux/verify-linux-glibc-floor.cjs \
		'function verifyLinuxGlibcFloor(rootDir, options = {}) {' \
		'function verifyLinuxGlibcFloor(rootDir, options = {}) { if (process.env.ORCA_SKIP_GLIBC_FLOOR === "1") return;'

	# Upstream compiles the Linux helpers inside docker against that floor;
	# use the system compiler instead.
	orca_replace config/provider-exec-resources.cjs \
		"'--target',"$'\n'"      target"$'\n' \
		"'--target',"$'\n'"      target,"$'\n'"      '--host-compiler'"$'\n'

	orca_replace config/electron-builder.config.cjs \
		"glibcFloor: context.electronPlatformName === 'linux' ? 'desktop' : false" \
		"glibcFloor: false"

	# Skip the optional Rust helpers whether or not cargo is installed;
	# Orca falls back to its Node implementations without them.
	local helper
	for helper in build-orca-sidecar build-orca-terminal-host; do
		orca_replace config/scripts/native-build/${helper}.mjs \
			"const cargoCheck = spawnSync('cargo', ['--version'], { stdio: 'ignore' })" \
			"const cargoCheck = { status: 1 }"
	done

	# Official skills pin to the source commit; the tarball has no .git.
	orca_replace config/scripts/build-identity/build-source-commit.mjs \
		"commit = execFileSync('git', ['rev-parse', 'HEAD']" \
		"commit = process.env.ORCA_SOURCE_COMMIT || execFileSync('git', ['rev-parse', 'HEAD']"

	# build:cli symlinks a dev CLI into /usr/local/bin.
	echo 'process.exit(0)' > config/scripts/development/setup/install-dev-cli.mjs || die
}

src_compile() {
	xdg_environment_reset
	export CI=1 ORCA_SKIP_GLIBC_FLOOR=1
	export npm_config_store_dir="${T}/pnpm-store"
	ORCA_SOURCE_COMMIT=$(gzip -dc "${DISTDIR}/${P}.tar.gz" | git get-tar-commit-id) || die
	[[ ${ORCA_SOURCE_COMMIT} =~ ^[0-9a-f]{40}$ ]] || die "no commit id in ${P}.tar.gz"
	export ORCA_SOURCE_COMMIT

	pnpm install --frozen-lockfile || die
	pnpm -C mobile install --frozen-lockfile || die

	# The Wayland clipboard helper, built like build-wayland-clipboard.mjs
	# minus docker; the stamp makes electron-builder reuse it.
	local out=native/wayland-clipboard/.build/x64
	mkdir -p "${out}" || die
	$(tc-getCC) ${CFLAGS} ${CPPFLAGS} -fPIE ${LDFLAGS} -pie \
		native/wayland-clipboard/wayland-clipboard.c \
		native/wayland-clipboard/x11-clipboard-publisher.c \
		-ldl -o "${out}/orca-wayland-clipboard" || die
	node --input-type=module -e "
		import { waylandClipboardFingerprint } from './config/scripts/native-build/linux/build-wayland-clipboard.mjs'
		process.stdout.write(waylandClipboardFingerprint(process.cwd(), 'x64'))
	" > "${out}/orca-wayland-clipboard.sha256" || die

	# build:release without build:native (docker) and its macOS-only verifier.
	local script
	for script in build:wsl-guest build:cli build:electron-vite verify:built-skills-cli \
		build:web-from-renderer:manifest build:mobile-web; do
		pnpm run "${script}" || die "pnpm run ${script} failed"
	done

	if use remote; then
		mv "${WORKDIR}/deb/opt/Orca/resources/orcad-template" out/orcad-template || die
		# Fail packaging instead of shipping without it.
		export ORCA_REQUIRE_ORCAD_TEMPLATE=1
	fi

	node config/scripts/native-build/node-addons/ensure-native-runtime.mjs --runtime=electron || die
	pnpm exec electron-builder --config config/electron-builder.config.cjs \
		--linux dir --x64 --publish never || die
}

src_install() {
	dodir /opt
	cp -a dist/linux-unpacked "${ED}/opt/Orca" || die

	pushd "${ED}/opt/Orca/locales" > /dev/null || die
	chromium_remove_language_paks
	popd > /dev/null || die

	# Same as the upstream deb postinst: the sandbox helper needs setuid where
	# unprivileged user namespaces are unavailable, and the CLI shim goes on PATH.
	fperms 4755 /opt/Orca/chrome-sandbox
	dosym -r /opt/Orca/resources/bin/orca-ide /usr/bin/orca-ide

	newicon -s 512 resources/build/icon.png orca-ide.png
	domenu "${FILESDIR}/orca-ide.desktop"
}

pkg_postinst() {
	xdg_pkg_postinst

	elog "Linux windows draw the desktop's native caption buttons over Orca's header."
	elog "Settings > Appearance > Tiling window manager mode switches to a frameless"
	elog "window with only a close button; it applies after a restart."

	# Upstream deb Depends lists these for the Linux computer-use runtime
	# (resources/computer-use-linux/runtime.py).
	optfeature "agent computer use on Linux desktops" \
		"dev-python/pygobject app-accessibility/at-spi2-core[introspection] x11-misc/xdotool x11-misc/xclip x11-base/xorg-server[xvfb]"
}
