# SPDX-License-Identifier: GPL-2.0-only
include $(TOPDIR)/rules.mk

PKG_NAME:=zigbeed
PKG_VERSION:=8.2.2
PKG_RELEASE:=1

SISDK_VERSION:=2025.6.3
PKG_SOURCE:=simplicity-sdk-$(SISDK_VERSION).zip
PKG_SOURCE_URL:=https://github.com/SiliconLabs/simplicity_sdk/releases/download/v$(SISDK_VERSION)
PKG_SOURCE_URL_FILE:=simplicity-sdk.zip
PKG_HASH:=c7cf5c002e26f6561fbbd392b9c6e159c607f77d92cbb55abad0ff7b0ff4cbf8
PKG_LICENSE:=LicenseRef-Silabs-MSLA AND Zlib AND BSD-3-Clause
PKG_LICENSE_FILES:=sdk/License.txt
PKG_BUILD_PARALLEL:=1
# The vendor's AArch64 musl stack archives contain absolute relocations.
PKG_ASLR_PIE:=0
PKG_BUILD_FLAGS:=no-lto

include $(INCLUDE_DIR)/package.mk

define Package/zigbeed
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=Silicon Labs Zigbee host for the SBE1V1K Multi-PAN RCP
  DEPENDS:=@TARGET_qualcommbe_ipq95xx @USE_MUSL +openthread-br +cpc-daemon-v6 +libstdcpp
endef

define Package/zigbeed/description
  Zigbee stack on the host with a local ASH/EZSP terminal. Managed by
  efr32 alongside Bluetooth and Thread on CPC v6. Building requires an
  x86_64 Linux host with Java 21 and unzip.
endef

define Package/zigbeed/conffiles
/etc/zigbeed
endef

SILABS_SITE:=https://updates.silabs.com/studio/v6/updates/update_site/archives
SLC_ZIP:=slc-cli.linux.gtk.x86_64.zip
PY_ZIP:=python.3.10.3.gtk.linux.x86_64.zip
define Download/zigbeed_slc
  FILE:=slc-6.0.22-$(SLC_ZIP)
  URL:=$(SILABS_SITE)/slc-cli/6.0.22
  URL_FILE:=$(SLC_ZIP)
  HASH:=f05e078b369d7e7dbfa31bdd2ad8edf61f04a9291393deab4702137639ba7d19
endef
$(eval $(call Download,zigbeed_slc))

define Download/zigbeed_python
  FILE:=$(PY_ZIP)
  URL:=$(SILABS_SITE)/python/3.10.3
  HASH:=26f56b1cfa05b2b3b7dafb2c2a5e3c19498389c34dfe68be800f71f476c86363
endef
$(eval $(call Download,zigbeed_python))

# In OpenWrt's C locale, unzip decodes the SDK's UTF-8 filenames differently
# in the local and central ZIP headers and returns a warning as a failure.
define Build/Prepare
	LC_ALL=C.UTF-8 unzip -qo $(DL_DIR)/$(PKG_SOURCE) -d $(PKG_BUILD_DIR)/sdk
	unzip -qo $(DL_DIR)/slc-6.0.22-$(SLC_ZIP) -d $(PKG_BUILD_DIR)/slc
	unzip -qo $(DL_DIR)/$(PY_ZIP) -d $(PKG_BUILD_DIR)/py
	cd $(PKG_BUILD_DIR) && bash $(CURDIR)/files/generate.sh
	$(Build/Patch)
	$(CP) ./files/zigbeed-pty.h $(PKG_BUILD_DIR)/build/config/
endef

define Build/Configure
endef

define Build/Compile
	+$(MAKE) $(PKG_JOBS) -C $(PKG_BUILD_DIR)/build -f zigbeed.Makefile \
		-f $(CURDIR)/files/cross.mk release PKG_TOOL= \
		CC="$(TARGET_CC)" CXX="$(TARGET_CXX)" LD="$(TARGET_CXX)" \
		ZB_CPPFLAGS="-I$(STAGING_DIR)/usr/include/efr32-v6 $(TARGET_CPPFLAGS)" \
		ZB_CFLAGS="$(TARGET_CFLAGS)" ZB_CXXFLAGS="$(TARGET_CXXFLAGS)" \
		ZB_LDFLAGS="-L$(STAGING_DIR)/usr/lib/efr32-v6 $(TARGET_LDFLAGS)"
endef

define Package/zigbeed/install
	$(INSTALL_DIR) $(1)/usr/sbin $(1)/lib/upgrade/keep.d
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/build/build/release/zigbeed $(1)/usr/sbin/
	echo /etc/zigbeed/ > $(1)/lib/upgrade/keep.d/zigbeed
endef

$(eval $(call BuildPackage,zigbeed))
