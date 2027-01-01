include $(TOPDIR)/rules.mk

PKG_NAME:=luci-app-wgopilot
PKG_VERSION:=$(strip $(shell cat $(CURDIR)/../VERSION 2>/dev/null || echo 1.0.0))
PKG_RELEASE:=1

PKG_LICENSE:=WGOPilot-NonCommercial-1.0
PKG_LICENSE_FILES:=../LICENSE
PKG_MAINTAINER:=Popeye-D-Sailor

include $(INCLUDE_DIR)/package.mk

define Package/luci-app-wgopilot
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt®
  URL:=https://github.com/Popeye-D-Sailor/wgopilot
  DEPENDS:=+wireguard-tools +ucode +kmod-wireguard +rpcd-mod-ucode +ucode-mod-fs +ucode-mod-uci +ucode-mod-ubus +ucode-mod-math +qrencode
  PKGARCH:=all
endef

define Package/luci-app-wgopilot/description
  WGOPilot™ tunnel & inbound server management suite for WireGuard® on OpenWrt®
  with warm-standby autopilot failover, kill switch leak protection, domain/device
  split-tunneling, Cloudflare edge benchmarker, and real-time Web Cockpit.
endef

define Package/luci-app-wgopilot/conffiles
/etc/wgopilot.conf
/etc/wgopilot/
endef

define Build/Configure
endef

define Build/Compile
endef

define Package/luci-app-wgopilot/install
	# CLI Helpers & Core Engine
	$(INSTALL_DIR) $(1)/usr/share/wgopilot/bin
	$(INSTALL_DIR) $(1)/usr/share/wgopilot/helpers
	$(INSTALL_DATA) ../VERSION $(1)/usr/share/wgopilot/VERSION
	$(INSTALL_BIN) ../bin/wgopilot $(1)/usr/share/wgopilot/wgopilot
	$(INSTALL_BIN) ../bin/setup.sh $(1)/usr/share/wgopilot/setup.sh
	$(INSTALL_BIN) ../bin/uninstall.sh $(1)/usr/share/wgopilot/uninstall.sh
	$(LN) /usr/share/wgopilot/wgopilot $(1)/usr/share/wgopilot/bin/wgopilot
	$(LN) /usr/share/wgopilot/setup.sh $(1)/usr/share/wgopilot/bin/setup.sh
	$(LN) /usr/share/wgopilot/uninstall.sh $(1)/usr/share/wgopilot/bin/uninstall.sh
	$(CP) ../helpers/* $(1)/usr/share/wgopilot/helpers/
	rm -f $(1)/usr/share/wgopilot/helpers/package_ipk.sh
	chmod +x $(1)/usr/share/wgopilot/helpers/*.sh $(1)/usr/share/wgopilot/helpers/lib/*.sh $(1)/usr/share/wgopilot/helpers/providers/*.sh 2>/dev/null || true
	$(INSTALL_DIR) $(1)/usr/bin
	$(LN) /usr/share/wgopilot/wgopilot $(1)/usr/bin/wgopilot

	# Web Cockpit Single Page Application
	$(INSTALL_DIR) $(1)/www/wgopilot
	$(CP) ../web/* $(1)/www/wgopilot/
	rm -f $(1)/www/wgopilot/img/wgopilot-crest.png

	# rpcd ucode Backend Plugin, OpenWrt 21.02 POSIX Fallback Bridge & ACLs
	$(INSTALL_DIR) $(1)/usr/share/wgopilot/rpcd/ucode
	$(INSTALL_BIN) ../rpcd/ucode/wgopilot $(1)/usr/share/wgopilot/rpcd/ucode/wgopilot
	$(INSTALL_BIN) ../rpcd/wgopilot.sh $(1)/usr/share/wgopilot/rpcd/wgopilot.sh
	$(INSTALL_DATA) ../rpcd/luci-app-wgopilot.json $(1)/usr/share/wgopilot/rpcd/luci-app-wgopilot.json
	$(INSTALL_DIR) $(1)/usr/share/rpcd/ucode
	$(INSTALL_BIN) ../rpcd/ucode/wgopilot $(1)/usr/share/rpcd/ucode/wgopilot
	$(INSTALL_DIR) $(1)/usr/share/rpcd/acl.d
	$(INSTALL_DATA) ../rpcd/luci-app-wgopilot.json $(1)/usr/share/rpcd/acl.d/luci-app-wgopilot.json

	# LuCI Top Navigation Menu Hook & Direct Controller
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./luci-app-wgopilot.json $(1)/usr/share/luci/menu.d/luci-app-wgopilot.json
	$(INSTALL_DIR) $(1)/usr/share/ucode/luci/controller/admin
	$(INSTALL_DATA) ./controller/admin/wgopilot.uc $(1)/usr/share/ucode/luci/controller/admin/wgopilot.uc

	# LuCI Preload Safety Guard & View Dispatcher
	$(INSTALL_DIR) $(1)/www/luci-static/resources/preload
	$(INSTALL_DATA) ./preload/wgopilot.js $(1)/www/luci-static/resources/preload/wgopilot.js
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view
	$(INSTALL_DATA) ./wgopilot.js $(1)/www/luci-static/resources/view/wgopilot.js

	# Initial Config Structure
	$(INSTALL_DIR) $(1)/etc/wgopilot/wg_config/custom/outbound_vpn
	$(INSTALL_DIR) $(1)/etc/wgopilot/wg_config/custom/inbound_server
	$(INSTALL_DIR) $(1)/etc/wgopilot/wg_config/standby
	$(INSTALL_DIR) $(1)/etc/wgopilot/ovpn_config/custom
	$(INSTALL_DIR) $(1)/etc/wgopilot/server/clients
	for p in ../helpers/providers/*.sh; do \
		[ -f "$$p" ] || continue; \
		pname=$${p##*/}; pname=$${pname%.sh}; \
		$(INSTALL_DIR) "$(1)/etc/wgopilot/wg_config/$$pname" || exit 1; \
		$(INSTALL_DIR) "$(1)/etc/wgopilot/ovpn_config/$$pname" || exit 1; \
	done
endef

define Package/luci-app-wgopilot/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
ln -sf /usr/share/wgopilot/wgopilot /usr/bin/wgopilot 2>/dev/null || true
if { [ ! -f /usr/lib/rpcd/ucode.so ] || ! command -v ucode >/dev/null 2>&1; } && [ -f /usr/share/wgopilot/rpcd/wgopilot.sh ]; then
	mkdir -p /usr/libexec/rpcd 2>/dev/null || true
	cp /usr/share/wgopilot/rpcd/wgopilot.sh /usr/libexec/rpcd/wgopilot 2>/dev/null || true
	chmod +x /usr/libexec/rpcd/wgopilot 2>/dev/null || true
elif [ -f /usr/lib/rpcd/ucode.so ] && command -v ucode >/dev/null 2>&1 && [ -f /usr/share/rpcd/ucode/wgopilot ]; then
	rm -f /usr/libexec/rpcd/wgopilot 2>/dev/null || true
fi
[ -x /usr/share/wgopilot/helpers/uci_defaults_restore.sh ] && sh /usr/share/wgopilot/helpers/uci_defaults_restore.sh --quiet >/dev/null 2>&1 || true
/etc/init.d/rpcd restart >/dev/null 2>&1 || true
/etc/init.d/uhttpd restart >/dev/null 2>&1 || true
[ -x /etc/init.d/nginx ] && /etc/init.d/nginx reload >/dev/null 2>&1 || true
exit 0
endef

define Package/luci-app-wgopilot/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] && exit 0
[ -x /etc/init.d/wgopilot ] && /etc/init.d/wgopilot stop >/dev/null 2>&1 || true
[ -x /etc/init.d/wgopilot ] && /etc/init.d/wgopilot disable >/dev/null 2>&1 || true
rm -f /etc/hotplug.d/iface/99-wgopilot /etc/hotplug.d/firewall/99-wgopilot /etc/uci-defaults/99-wgopilot-restore /usr/libexec/rpcd/wgopilot 2>/dev/null || true
if [ -f /etc/crontabs/root ]; then
	sed -i '/wgopilot/d' /etc/crontabs/root 2>/dev/null || true
	[ -x /etc/init.d/cron ] && /etc/init.d/cron reload >/dev/null 2>&1 || true
fi
exit 0
endef

$(eval $(call BuildPackage,luci-app-wgopilot))
