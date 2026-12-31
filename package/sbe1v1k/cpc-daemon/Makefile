# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk

PKG_NAME:=cpc-daemon
PKG_VERSION:=4.2.2
PKG_RELEASE:=1
PKG_SOURCE:=$(PKG_NAME)-$(PKG_VERSION).tar.gz
PKG_SOURCE_URL:=https://codeload.github.com/SiliconLabs/cpc-daemon/tar.gz/refs/tags
PKG_SOURCE_URL_FILE:=v$(PKG_VERSION)
PKG_HASH:=8a02fc027e514f56a41f5bb68c647594277d5b6d55d92d8dcab0d815f2ba183e
PKG_LICENSE:=LicenseRef-Silabs-MSLA
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/cpc-daemon
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Silicon Labs CPC daemon and Linux H4 bridge
  DEPENDS:=+kmod-hci-uart +bluez-daemon
endef

CMAKE_BINARY_SUBDIR:=build
CMAKE_OPTIONS += \
	-DENABLE_ENCRYPTION=OFF \
	-DCPC_SOCKET_DIR=/var/run \
	-DLinux_INCLUDE_DIR=$(TOOLCHAIN_DIR)/include \
	-DCMAKE_DISABLE_FIND_PACKAGE_Backtrace=TRUE

define Build/Compile
	$(call Build/Compile/Default)
	$(TARGET_CC) $(TARGET_CPPFLAGS) $(TARGET_CFLAGS) -I$(PKG_BUILD_DIR)/lib \
		./src/cpc-hci-bridge.c $(TARGET_LDFLAGS) -L$(CMAKE_BINARY_DIR) -lcpc \
		-o $(CMAKE_BINARY_DIR)/cpc-hci-bridge
endef

define Build/InstallDev
	$(INSTALL_DIR) $(1)/usr/include $(1)/usr/lib
	$(CP) $(PKG_INSTALL_DIR)/usr/include/sl_cpc.h $(1)/usr/include/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libcpc.so* $(1)/usr/lib/
endef

define Package/cpc-daemon/install
	$(INSTALL_DIR) $(1)/usr/bin $(1)/usr/lib $(1)/etc
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/bin/cpcd $(CMAKE_BINARY_DIR)/cpc-hci-bridge $(1)/usr/bin/
	$(CP) $(PKG_INSTALL_DIR)/usr/lib/libcpc.so.* $(1)/usr/lib/
	sed -e 's|^uart_device_file:.*|uart_device_file: /dev/ttyMSM2|' \
		-e 's/^uart_device_baud:.*/uart_device_baud: 921600/' \
		-e 's/^rlimit_nofile:.*/rlimit_nofile: 1024/' \
		-e 's/^disable_encryption:.*/disable_encryption: true/' \
		$(PKG_BUILD_DIR)/cpcd.conf > $(1)/etc/cpcd.conf
endef

$(eval $(call BuildPackage,cpc-daemon))
