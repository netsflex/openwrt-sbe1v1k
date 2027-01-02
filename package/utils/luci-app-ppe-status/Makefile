# SPDX-License-Identifier: GPL-2.0-or-later

include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-ppe-status
PKG_VERSION:=1.0
PKG_RELEASE:=2
PKG_LICENSE:=GPL-2.0-or-later
PKG_MAINTAINER:=Łukasz Szczur <lukasz2317@gmail.com>
PKG_BUILD_DEPENDS:=luci-base/host

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-ppe-status
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=Qualcomm PPE usage on the status page
  DEPENDS:=@TARGET_qualcommbe +luci-mod-status +rpcd-mod-ucode +ucode-mod-fs
  PKGARCH:=all
endef

define Package/luci-app-ppe-status/description
  Shows on the LuCI overview page how many flows the packet engine (PPE)
  forwards in hardware, and how full its flow table is.
endef

define Package/luci-i18n-ppe-status-zh-cn
  SECTION:=luci
  CATEGORY:=LuCI
  TITLE:=Simplified Chinese translation for LuCI PPE status
  HIDDEN:=1
  DEFAULT:=LUCI_LANG_zh_Hans
  DEPENDS:=luci-app-ppe-status
  PKGARCH:=all
endef

define Build/Compile
	po2lmo ./po/zh_Hans/ppe-status.po $(PKG_BUILD_DIR)/ppe-status.zh-cn.lmo
endef

define Package/luci-app-ppe-status/install
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/status/include
	$(INSTALL_DATA) ./files/15_ppe.js \
		$(1)/www/luci-static/resources/view/status/include/
	$(INSTALL_DIR) $(1)/usr/share/rpcd/ucode
	$(INSTALL_DATA) ./files/ppe-status.uc $(1)/usr/share/rpcd/ucode/
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ./files/luci-app-ppe-status.json \
		$(1)/usr/share/rpcd/acl.d/
endef

define Package/luci-app-ppe-status/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache.*
	rm -rf /tmp/luci-modulecache/
	/etc/init.d/rpcd reload 2>/dev/null
}
exit 0
endef

define Package/luci-i18n-ppe-status-zh-cn/install
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/i18n
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/ppe-status.zh-cn.lmo $(1)/usr/lib/lua/luci/i18n/
endef

$(eval $(call BuildPackage,luci-app-ppe-status))
$(eval $(call BuildPackage,luci-i18n-ppe-status-zh-cn))
