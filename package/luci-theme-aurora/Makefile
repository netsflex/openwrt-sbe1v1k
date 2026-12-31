# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-theme-aurora
PKG_VERSION:=1.4.7
PKG_RELEASE:=20270101
PKG_SOURCE_VERSION:=6b5d411e44a6c75a98d4d6ce88e7ed5e9c04ba9e
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_SOURCE_VERSION)
PKG_SOURCE:=$(PKG_NAME)-$(PKG_SOURCE_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/eamonxg/luci-theme-aurora/tar.gz
PKG_SOURCE_URL_FILE:=$(PKG_SOURCE_VERSION)
PKG_HASH:=c1e0d003577117fa2d920698cf6565de07699fb24e42a4f4101c29a0bd208b94
PKG_LICENSE:=Apache-2.0
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk

define Package/luci-theme-aurora
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=4. Themes
  TITLE:=Aurora theme for LuCI
  URL:=https://github.com/eamonxg/luci-theme-aurora
  DEPENDS:=+luci-base
  PKGARCH:=all
endef

# Upstream ships built assets and ucode templates in the source archive.
define Build/Configure
endef

define Build/Compile
endef

define Package/luci-theme-aurora/install
	$(INSTALL_DIR) $(1)/www $(1)/usr/share/ucode/luci $(1)/etc/uci-defaults
	$(CP) $(PKG_BUILD_DIR)/htdocs/. $(1)/www/
	$(CP) $(PKG_BUILD_DIR)/ucode/. $(1)/usr/share/ucode/luci/
	$(INSTALL_DATA) ./files/30_luci-theme-aurora $(1)/etc/uci-defaults/
endef

$(eval $(call BuildPackage,luci-theme-aurora))
