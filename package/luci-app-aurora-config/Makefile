# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-aurora-config
PKG_VERSION:=1.2.6
PKG_RELEASE:=20270101
PKG_SOURCE_VERSION:=78b33322a5f85a0b27fb4a2fa3443c03552e2244
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_SOURCE_VERSION)
PKG_SOURCE:=$(PKG_NAME)-$(PKG_SOURCE_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/eamonxg/luci-app-aurora-config/tar.gz
PKG_SOURCE_URL_FILE:=$(PKG_SOURCE_VERSION)
PKG_HASH:=3e34f47c25c1d3709132a7a98dce66b0b1e6775e1d0b8bc0ad4b93d7df18d2b4
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE
PKG_BUILD_DEPENDS:=luci-base/host

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-aurora-config
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Aurora theme settings for LuCI
  URL:=https://github.com/eamonxg/luci-app-aurora-config
  DEPENDS:=+luci-base
  PKGARCH:=all
endef

define Package/luci-i18n-aurora-config-zh-cn
  SECTION:=luci
  CATEGORY:=LuCI
  TITLE:=Simplified Chinese translation for Aurora settings
  HIDDEN:=1
  DEFAULT:=LUCI_LANG_zh_Hans
  DEPENDS:=luci-app-aurora-config
  PKGARCH:=all
endef

define Build/Configure
endef

# Preserve upstream JavaScript as shipped. The legacy LuCI minifier breaks it.
define Build/Compile
	po2lmo $(PKG_BUILD_DIR)/po/zh_Hans/aurora-config.po $(PKG_BUILD_DIR)/aurora-config.zh-cn.lmo
endef

define Package/luci-app-aurora-config/install
	$(INSTALL_DIR) $(1)/www
	$(CP) $(PKG_BUILD_DIR)/htdocs/. $(1)/www/
	$(CP) $(PKG_BUILD_DIR)/root/. $(1)/
endef

define Package/luci-app-aurora-config/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload
}
exit 0
endef

define Package/luci-i18n-aurora-config-zh-cn/install
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/i18n
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/aurora-config.zh-cn.lmo $(1)/usr/lib/lua/luci/i18n/
endef

$(eval $(call BuildPackage,luci-app-aurora-config))
$(eval $(call BuildPackage,luci-i18n-aurora-config-zh-cn))
