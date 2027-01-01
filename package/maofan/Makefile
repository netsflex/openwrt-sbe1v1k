# SPDX-License-Identifier: Apache-2.0
# Adapted from huladabang/luci-theme-maofan packages for the SBE1V1K.

include $(TOPDIR)/rules.mk

PKG_NAME:=maofan
PKG_VERSION:=1.3.6
PKG_RELEASE:=1
PKG_SOURCE_VERSION:=81dc08a8549209b0333bfa420e911fee662fccf5
PKG_BUILD_DIR:=$(BUILD_DIR)/luci-theme-maofan-$(PKG_SOURCE_VERSION)
PKG_SOURCE:=luci-theme-maofan-$(PKG_SOURCE_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/huladabang/luci-theme-maofan/tar.gz
PKG_SOURCE_URL_FILE:=$(PKG_SOURCE_VERSION)
PKG_HASH:=c99f6e4e469412dc01a8c89f25006c3658433e7a6dfaa31fc540d0f6300cf3ed
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE NOTICE

include $(INCLUDE_DIR)/package.mk

MAOFAN_SRC:=$(PKG_BUILD_DIR)/packages

define Package/maofan-common
  SECTION:=luci
  CATEGORY:=LuCI
  URL:=https://github.com/huladabang/luci-theme-maofan
  PKGARCH:=all
endef

define Package/luci-theme-maofan
  $(call Package/maofan-common)
  SUBMENU:=4. Themes
  TITLE:=MaoFan theme for LuCI
  DEPENDS:=+luci-base +luci-app-maofan
endef

define Package/luci-app-maofan
  $(call Package/maofan-common)
  SUBMENU:=3. Applications
  TITLE:=MaoFan home network dashboard
  DEPENDS:=+luci-base +maofan-data
endef

define Package/maofan-data
  $(call Package/maofan-common)
  TITLE:=MaoFan telemetry collector and RPC backend
  DEPENDS:=+ucode +ucode-mod-fs +ucode-mod-ubus +ucode-mod-uci +rpcd +maofan-stun
endef

define Package/maofan-stun
  SECTION:=net
  CATEGORY:=Network
  TITLE:=MaoFan STUN NAT classifier
  VERSION:=1.3.1-r1
endef

define Package/maofan-data/conffiles
/etc/config/maofan
endef

# Keep the standard luci-mod-dashboard route and give MaoFan its own menu entry.
define Build/Prepare
	$(call Build/Prepare/Default)
	$(SED) 's|admin/dashboard|admin/maofan|g' \
		$(MAOFAN_SRC)/luci-app-maofan/root/usr/share/luci/menu.d/zzz-luci-app-maofan.json \
		$(MAOFAN_SRC)/luci-theme-maofan/ucode/template/themes/maofan/header.ut \
		$(MAOFAN_SRC)/luci-theme-maofan/ucode/template/themes/maofan/sysauth.ut \
		$(MAOFAN_SRC)/luci-theme-maofan/htdocs/luci-static/maofan/theme.js
	$(SED) 's/"主页"/"猫点饭"/; s/"order": 1,/"order": 2,/' \
		$(MAOFAN_SRC)/luci-app-maofan/root/usr/share/luci/menu.d/zzz-luci-app-maofan.json
endef

define Build/Configure
endef

define Build/Compile
	$(TARGET_CC) $(TARGET_CFLAGS) $(TARGET_CPPFLAGS) $(TARGET_LDFLAGS) \
		-o $(PKG_BUILD_DIR)/maofan-stun $(MAOFAN_SRC)/maofan-stun/src/maofan-stun.c
endef

define Package/maofan-stun/install
	$(INSTALL_DIR) $(1)/usr/libexec
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/maofan-stun $(1)/usr/libexec/
endef

define Package/maofan-data/install
	$(CP) $(MAOFAN_SRC)/maofan-data/root/. $(1)/
	chmod 0755 $(1)/etc/init.d/maofan-collector $(1)/usr/libexec/maofan-run \
		$(1)/usr/libexec/maofan-upgrade.sh $(1)/usr/libexec/rpcd/maofan
endef

define Package/luci-app-maofan/install
	$(CP) $(MAOFAN_SRC)/luci-app-maofan/root/. $(1)/
	$(INSTALL_DIR) $(1)/www
	$(CP) $(MAOFAN_SRC)/luci-app-maofan/htdocs/. $(1)/www/
endef

define Package/luci-theme-maofan/install
	$(CP) $(MAOFAN_SRC)/luci-theme-maofan/root/. $(1)/
	$(INSTALL_DIR) $(1)/www $(1)/usr/share/ucode/luci
	$(CP) $(MAOFAN_SRC)/luci-theme-maofan/htdocs/. $(1)/www/
	$(CP) $(MAOFAN_SRC)/luci-theme-maofan/ucode/. $(1)/usr/share/ucode/luci/
endef

define Package/maofan-data/postinst
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
rm -f /tmp/luci-indexcache.*
/etc/init.d/rpcd reload >/dev/null 2>&1 || true
/etc/init.d/maofan-collector enable >/dev/null 2>&1 || true
/etc/init.d/maofan-collector restart >/dev/null 2>&1 || true
exit 0
endef

define Package/maofan-data/prerm
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
/etc/init.d/maofan-collector stop >/dev/null 2>&1 || true
/etc/init.d/maofan-collector disable >/dev/null 2>&1 || true
rm -f /tmp/maofan-history.json /tmp/maofan-history.json.new
exit 0
endef

define Package/luci-app-maofan/postinst
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
rm -f /tmp/luci-indexcache.*
/etc/init.d/rpcd reload >/dev/null 2>&1 || true
exit 0
endef

define Package/luci-theme-maofan/postinst
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
/etc/uci-defaults/30-luci-theme-maofan
rm -f /tmp/luci-indexcache.*
/etc/init.d/rpcd reload >/dev/null 2>&1 || true
exit 0
endef

define Package/luci-theme-maofan/postrm
#!/bin/sh
[ -n "$$IPKG_INSTROOT" ] && exit 0
[ "$$1" = upgrade ] && exit 0
uci -q delete luci.themes.Maofan
[ "$$(uci -q get luci.main.mediaurlbase)" != /luci-static/maofan ] || {
	if [ -d /www/luci-static/bootstrap ]; then
		uci set luci.main.mediaurlbase=/luci-static/bootstrap
	elif [ -d /www/luci-static/argon ]; then
		uci set luci.main.mediaurlbase=/luci-static/argon
	fi
}
uci commit luci
exit 0
endef

$(eval $(call BuildPackage,maofan-stun))
$(eval $(call BuildPackage,maofan-data))
$(eval $(call BuildPackage,luci-app-maofan))
$(eval $(call BuildPackage,luci-theme-maofan))
