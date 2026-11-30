# Copyright 1999-2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit gnome2-utils meson vala virtualx xdg

# subprojects/chrono is a git submodule; upstream pins it at tag 1.0.0
CHRONO_COMMIT="7e0eb0a157654dd6eb4d9f11983554b05775e32f"

DESCRIPTION="Task manager with Todoist, Nextcloud and CalDAV support"
HOMEPAGE="https://github.com/alainm23/planify"
SRC_URI="
	https://github.com/alainm23/planify/archive/v${PV}.tar.gz -> ${P}.tar.gz
	https://github.com/alainm23/chrono/archive/${CHRONO_COMMIT}.tar.gz
		-> chrono-${CHRONO_COMMIT}.tar.gz
"

LICENSE="GPL-3+"
SLOT="0"
KEYWORDS="~amd64"
IUSE="eds gnome-online-accounts portal spell test"
RESTRICT="!test? ( test )"

RDEPEND="
	>=dev-libs/glib-2.70:2
	dev-db/sqlite:3
	dev-libs/icu:=
	dev-libs/json-glib
	dev-libs/libgee:0.8=
	dev-libs/libical:=[glib]
	app-crypt/libsecret
	gui-libs/gtk:4
	>=gui-libs/libadwaita-1.7.0:1
	gui-libs/gtksourceview:5
	net-libs/libsoup:3.0
	x11-libs/pango
	eds? ( >=gnome-extra/evolution-data-server-3.45.1:= )
	gnome-online-accounts? ( net-libs/gnome-online-accounts:= )
	portal? ( dev-libs/libportal:=[gtk] )
	spell? ( app-text/libspelling:1 )
"
DEPEND="${RDEPEND}"
BDEPEND="
	dev-libs/glib:2
	sys-devel/gettext
	virtual/pkgconfig
	$(vala_depend)
	app-crypt/libsecret[vala]
	dev-libs/libical[vala]
	gui-libs/gtksourceview:5[vala]
	gui-libs/libadwaita:1[vala]
	eds? ( gnome-extra/evolution-data-server[vala] )
	gnome-online-accounts? ( net-libs/gnome-online-accounts[vala] )
	portal? ( dev-libs/libportal[vala] )
	spell? ( app-text/libspelling:1[vala] )
"

src_prepare() {
	rmdir subprojects/chrono || die
	mv "${WORKDIR}/chrono-${CHRONO_COMMIT}" subprojects/chrono || die

	default
	vala_setup
	xdg_environment_reset
}

src_configure() {
	local emesonargs=(
		# chrono installs chrono.pc; without this, a reinstall picks up the
		# installed copy and the new image ships no libchrono.so
		--force-fallback-for=chrono
		-Dprofile=default
		-Dtracing=false
		-Dmanpage=true
		$(meson_use eds evolution)
		$(meson_use gnome-online-accounts goa)
		$(meson_use portal)
		$(meson_feature spell spelling)
	)
	meson_src_configure
}

src_test() {
	# ui-memory and calendar-memory need a display;
	# caldav-integration skips itself without CALDAV_* variables
	virtx meson_src_test
}

pkg_postinst() {
	xdg_pkg_postinst
	gnome2_schemas_update
}

pkg_postrm() {
	xdg_pkg_postrm
	gnome2_schemas_update
}
