# Copyright 2026 Gentoo Authors
# Distributed under the terms of the GNU General Public License v2

EAPI=8

inherit cmake flag-o-matic

LIBRIME_OCTAGRAM_COMMIT="57d18b9f58e5284bd891d559f6bdd16cf60341e9"

DESCRIPTION="Octagram (N-gram grammar) plugin for RIME"
HOMEPAGE="https://github.com/lotem/librime-octagram"
SRC_URI="https://github.com/lotem/librime-octagram/archive/${LIBRIME_OCTAGRAM_COMMIT}.tar.gz -> ${P}.tar.gz"
S="${WORKDIR}/${PN}-${LIBRIME_OCTAGRAM_COMMIT}"

LICENSE="BSD"
SLOT="0"
KEYWORDS="~amd64"

RDEPEND="
	>=app-i18n/librime-1.18:0=
"
DEPEND="
	${RDEPEND}
	dev-libs/boost:0
	dev-libs/darts
	dev-libs/utfcpp
"

src_prepare() {
	sed \
		-e "s/ PARENT_SCOPE//" \
		-e "\$a\\\n" \
		-e "\$aadd_library(\${plugin_modules} MODULE \${plugin_objs})" \
		-e "\$aset_target_properties(\${plugin_modules} PROPERTIES PREFIX \"\")" \
		-e "\$atarget_link_libraries(\${plugin_modules} rime)" \
		-e "\$ainstall(TARGETS \${plugin_modules} DESTINATION $(get_libdir)/rime-plugins)" \
		-i CMakeLists.txt || die

	cmake_src_prepare
}

src_configure() {
	filter-lto
	append-cppflags -I"${ESYSROOT}/usr/include/utf8cpp"

	local mycmakeargs=(
		-DBUILD_SHARED_LIBS=ON
		-DBUILD_TOOLS=OFF
		-DCMAKE_CXX_STANDARD=17
		-DCMAKE_CXX_STANDARD_REQUIRED=ON
	)

	cmake_src_configure
}
