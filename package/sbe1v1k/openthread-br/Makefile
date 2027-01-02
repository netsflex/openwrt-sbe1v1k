# SPDX-FileCopyrightText: 2022-2023 Stijn Tintel <stijn@linux-ipv6.be>
# SPDX-License-Identifier: GPL-2.0-only

include $(TOPDIR)/rules.mk

PKG_NAME:=openthread-br
PKG_VERSION:=2026.12.0
PKG_SOURCE_VERSION:=v$(PKG_VERSION)
PKG_RELEASE:=10

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL=https://github.com/openthread/ot-br-posix.git
PKG_MIRROR_HASH:=80d96f403f96171ede4ad1eec3a8c3698d37a4cf16380acc8d6b57455175c921

# Based on OpenWrt packages 6b20d83272c0, net/openthread-br.
PKG_LICENSE:=BSD-3-Clause AND Zlib
PKG_LICENSE_FILES:=LICENSE

include $(INCLUDE_DIR)/package.mk
include $(INCLUDE_DIR)/cmake.mk

define Package/openthread-br
  CATEGORY:=Network
  SECTION:=net
  TITLE:=OpenThread Border Router
  DEPENDS:= \
	+cpc-daemon +cpc-daemon-v6 \
	+kmod-nft-core \
	+kmod-tun \
	+libblobmsg-json \
	+libjson-c \
	+cJSON \
	+libmnl \
	+libncurses \
	+libnetfilter-queue \
	+libnftnl \
	+libreadline \
	+libstdcpp \
	+libubox \
	+libubus
endef

define Package/openthread-br/description
  A Thread border router for POSIX-based platforms.
endef

define Package/openthread-br/conffiles
/etc/config/efr32
/etc/otbr
endef

SDK_REV:=b41bec3ff2485199c1a5a9995b3e649e118c1b8d
SDK_URL:=https://raw.githubusercontent.com/SiliconLabs/simplicity_sdk/$(SDK_REV)/protocol/openthread/platform-abstraction/posix

define Download/cpc_cpp
  FILE:=cpc-$(SDK_REV).cpp
  URL:=$(SDK_URL)
  URL_FILE:=cpc_interface.cpp
  HASH:=cafc7983f9cdaad43ecb2d43cd07665af128d9f6e1240ecbd5a04c7de7ef23ff
endef
$(eval $(call Download,cpc_cpp))

define Download/cpc_hpp
  FILE:=cpc-$(SDK_REV).hpp
  URL:=$(SDK_URL)
  URL_FILE:=cpc_interface.hpp
  HASH:=617aebadf3d6223b69d9b40041226de2673f119faf9f1a6549d149f493fcbe82
endef
$(eval $(call Download,cpc_hpp))

# Stage the separately downloaded SDK sources before applying package patches.
define Build/Patch
	$(CP) $(DL_DIR)/cpc-$(SDK_REV).cpp $(PKG_BUILD_DIR)/cpc_interface.cpp
	$(CP) $(DL_DIR)/cpc-$(SDK_REV).hpp $(PKG_BUILD_DIR)/cpc_interface.hpp
	$(CP) ./files/cpc.cmake $(PKG_BUILD_DIR)/
	$(call Build/Patch/Default)
endef

CMAKE_OPTIONS += \
	-DOT_MULTIPAN_RCP=ON \
	-DOT_POSIX_RCP_VENDOR_BUS=ON \
	-DOT_POSIX_CONFIG_RCP_VENDOR_INTERFACE=$(PKG_BUILD_DIR)/cpc_interface.cpp \
	-DOT_POSIX_CONFIG_RCP_VENDOR_DEPS_PACKAGE=$(PKG_BUILD_DIR)/cpc.cmake \
	-DOT_BORDER_ROUTER=ON \
	-DOT_CHANNEL_MANAGER=ON \
	-DOT_CHANNEL_MONITOR=ON \
	-DOT_FIREWALL=OFF \
	-DOT_NAT64_BORDER_ROUTING=OFF \
	-DOT_PLATFORM_BOOTLOADER_MODE=OFF \
	-DOT_TARGET_OPENWRT=ON \
	-DOTBR_BACKBONE_ROUTER=ON \
	-DOTBR_BORDER_ROUTING=ON \
	-DOTBR_MDNS=openthread \
	-DOTBR_NAT64=OFF \
	-DOTBR_NFTABLES=ON \
	-DOTBR_OPENWRT=ON \
	-DOTBR_PRODUCT_NAME=BorderRouter \
	-DOTBR_REST=OFF \
	-DOTBR_SRP_SERVER_AUTO_ENABLE=ON \
	-DOTBR_TREL=ON \
	-DOTBR_VENDOR_NAME=OpenThread \
	-DOTBR_VERSION=$(PKG_VERSION)

TARGET_CFLAGS += -DOPENTHREAD_POSIX_CONFIG_DAEMON_SOCKET_BASENAME=\\\"/var/run/openthread-%s\\\"

define Package/openthread-br/install
	$(INSTALL_DIR) \
		$(1)/etc/init.d \
		$(1)/etc/config $(1)/usr/libexec \
		$(1)/usr/sbin \
		$(1)/usr/share/otbr
	$(INSTALL_BIN) ./files/efr32.init $(1)/etc/init.d/efr32
	$(INSTALL_BIN) ./files/efr32-client $(1)/usr/libexec/
	$(INSTALL_CONF) ./files/efr32.config $(1)/etc/config/efr32
	$(INSTALL_BIN) $(PKG_INSTALL_DIR)/usr/sbin/* $(1)/usr/sbin
	$(INSTALL_DATA) $(PKG_INSTALL_DIR)/usr/share/otbr/nftables-backend \
		$(1)/usr/share/otbr
endef


$(eval $(call BuildPackage,openthread-br))
