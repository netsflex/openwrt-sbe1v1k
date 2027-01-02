# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk

PKG_NAME:=cpc-daemon-v6
PKG_VERSION:=4.7.1
PKG_RELEASE:=3
PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/SiliconLabs/cpc-daemon/tar.gz/refs/tags
PKG_SOURCE_URL_FILE:=v$(PKG_VERSION)
PKG_HASH:=4842529d6a6d423ef8aecdc68411ecc26e7ac1bef55d3f3ebf650de7507c78b5
PKG_BUILD_DIR:=$(BUILD_DIR)/cpc-daemon-$(PKG_VERSION)
PKG_LICENSE:=LicenseRef-Silabs-MSLA
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/cpc-daemon-v6
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=SBE1V1K private CPC protocol 6 runtime and RCP maintenance
  DEPENDS:=+cpc-daemon +libmbedtls
endef

# Keep both build and runtime paths separate from the factory CPC ABI.
CMAKE_BINARY_SUBDIR:=build
CMAKE_OPTIONS += -DENABLE_ENCRYPTION=ON -DCPC_SOCKET_DIR=/var/run \
	-DLinux_INCLUDE_DIR=$(TOOLCHAIN_DIR)/include \
	-DCMAKE_DISABLE_FIND_PACKAGE_Backtrace=TRUE

define Build/Compile
	$(call Build/Compile/Default)
	$(TARGET_CC) $(TARGET_CPPFLAGS) $(TARGET_CFLAGS) ./src/guard.c \
		$(TARGET_LDFLAGS) -o $(CMAKE_BINARY_DIR)/efr32-guard
endef

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include/efr32-v6 $(1)/usr/lib/efr32-v6
	$(CP) $(PKG_INSTALL_DIR)/usr/include/sl_cpc.h $(1)/usr/include/efr32-v6/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libcpc.so* $(1)/usr/lib/efr32-v6/
endef

define Package/cpc-daemon-v6/install
	$(INSTALL_DIR) $(1)/usr/lib/efr32-v6 $(1)/usr/sbin $(1)/lib/upgrade/keep.d
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/cpcd $(CMAKE_BINARY_DIR)/efr32-guard $(1)/usr/lib/efr32-v6/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libcpc.so.* $(1)/usr/lib/efr32-v6/
	sed -e 's|^uart_device_file:.*|uart_device_file: /dev/ttyMSM2|' \
		-e 's/^uart_device_baud:.*/uart_device_baud: 921600/' \
		-e 's/^uart_hardflow:.*/uart_hardflow: true/' \
		-e 's/^rlimit_nofile:.*/rlimit_nofile: 1024/' \
		-e 's/^disable_encryption:.*/disable_encryption: false/' \
		-e 's|^binding_key_file:.*|binding_key_file: /etc/cpcd/binding.key|' \
		$(PKG_BUILD_DIR)/cpcd.conf > $(1)/usr/lib/efr32-v6/cpcd.conf
	$(INSTALL_BIN) ./files/efr32-maint $(1)/usr/sbin/
	echo /etc/cpcd/rcp-profile > $(1)/lib/upgrade/keep.d/efr32-profile
endef

$(eval $(call BuildPackage,cpc-daemon-v6))
