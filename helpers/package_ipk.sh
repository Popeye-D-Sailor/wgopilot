#!/bin/sh
# ==============================================================================
# Helper: Standalone .ipk Package Builder for OpenWrt 23.05+
# (Requires ucode/rpcd-mod-ucode; use bin/setup.sh for OpenWrt 21.02–25.12)
# Assembles debian-binary, control.tar.gz, and data.tar.gz into luci-app-wgopilot.ipk
# ==============================================================================

SRC_DIR=$(cd "$(dirname "$0")/.." && pwd)
OUTPUT_DIR="${1:-/tmp}"
PKG_NAME="luci-app-wgopilot"
APP_VER="1.0.0"
if [ -f "${SRC_DIR}/VERSION" ]; then
    APP_VER=$(tr -d '\r\n ' < "${SRC_DIR}/VERSION" 2>/dev/null)
fi
[ -z "$APP_VER" ] && APP_VER="1.0.0"
PKG_VERSION="$(printf '%s' "$APP_VER" | sed 's/-/~/')-1"
IPK_FILE="${OUTPUT_DIR}/${PKG_NAME}_${PKG_VERSION}_all.ipk"

TMP_BUILD="/tmp/wgopilot_ipk_build_$$"
trap 'rm -rf "${TMP_BUILD}"' EXIT INT TERM
mkdir -p "${TMP_BUILD}/data" "${TMP_BUILD}/control"

echo "Building ${PKG_NAME} ${PKG_VERSION} .ipk package..."

# 1. debian-binary
echo "2.0" > "${TMP_BUILD}/debian-binary"

# 2. Control, conffiles, postinst & prerm
cat << EOF > "${TMP_BUILD}/control/control"
Package: ${PKG_NAME}
Version: ${PKG_VERSION}
Depends: wireguard-tools, ucode, kmod-wireguard, rpcd-mod-ucode, ucode-mod-fs, ucode-mod-uci, ucode-mod-ubus, ucode-mod-math, qrencode
Section: luci
Category: LuCI
Architecture: all
Maintainer: Popeye-D-Sailor
Description: WGOPilot™ — Flight Control & Web Cockpit for WireGuard® on OpenWrt®
EOF

cat << 'EOF' > "${TMP_BUILD}/control/conffiles"
/etc/wgopilot.conf
EOF

cat << 'EOF' > "${TMP_BUILD}/control/postinst"
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] && exit 0
ln -sf /usr/share/wgopilot/wgopilot /usr/bin/wgopilot 2>/dev/null
[ -x /usr/share/wgopilot/helpers/uci_defaults_restore.sh ] && sh /usr/share/wgopilot/helpers/uci_defaults_restore.sh --quiet >/dev/null 2>&1 || true
/etc/init.d/rpcd restart >/dev/null 2>&1 || true
/etc/init.d/uhttpd restart >/dev/null 2>&1 || true
[ -x /etc/init.d/nginx ] && /etc/init.d/nginx reload >/dev/null 2>&1 || true
exit 0
EOF
chmod +x "${TMP_BUILD}/control/postinst"

cat << 'EOF' > "${TMP_BUILD}/control/prerm"
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] && exit 0
if [ "${1:-remove}" != "upgrade" ]; then
    [ -x /etc/init.d/wgopilot ] && /etc/init.d/wgopilot stop >/dev/null 2>&1 || true
    [ -x /etc/init.d/wgopilot ] && /etc/init.d/wgopilot disable >/dev/null 2>&1 || true
    rm -f /etc/hotplug.d/iface/99-wgopilot /etc/hotplug.d/firewall/99-wgopilot /etc/uci-defaults/99-wgopilot-restore 2>/dev/null || true
    if [ -f /etc/crontabs/root ]; then
        sed -i '/wgopilot/d' /etc/crontabs/root 2>/dev/null || true
        [ -x /etc/init.d/cron ] && /etc/init.d/cron reload >/dev/null 2>&1 || true
    fi
fi
exit 0
EOF
chmod +x "${TMP_BUILD}/control/prerm"

# 3. Assemble Data Tree
mkdir -p "${TMP_BUILD}/data/usr/share/wgopilot"
mkdir -p "${TMP_BUILD}/data/usr/bin"
mkdir -p "${TMP_BUILD}/data/www/wgopilot"
mkdir -p "${TMP_BUILD}/data/usr/share/rpcd/ucode"
mkdir -p "${TMP_BUILD}/data/usr/share/rpcd/acl.d"
mkdir -p "${TMP_BUILD}/data/usr/share/luci/menu.d"
mkdir -p "${TMP_BUILD}/data/www/luci-static/resources/view"
mkdir -p "${TMP_BUILD}/data/www/luci-static/resources/preload"
mkdir -p "${TMP_BUILD}/data/etc/wgopilot/wg_config/custom/outbound_vpn"
mkdir -p "${TMP_BUILD}/data/etc/wgopilot/wg_config/custom/inbound_server"
mkdir -p "${TMP_BUILD}/data/etc/wgopilot/wg_config/standby"
mkdir -p "${TMP_BUILD}/data/etc/wgopilot/ovpn_config/custom"
mkdir -p "${TMP_BUILD}/data/etc/wgopilot/server/clients"
for _p in "${SRC_DIR}/helpers/providers/"*.sh; do
    [ -f "$_p" ] || continue
    _pname=$(basename "$_p" .sh)
    mkdir -p "${TMP_BUILD}/data/etc/wgopilot/wg_config/${_pname}"
    mkdir -p "${TMP_BUILD}/data/etc/wgopilot/ovpn_config/${_pname}"
done
chmod 700 "${TMP_BUILD}/data/etc/wgopilot/wg_config/custom" \
          "${TMP_BUILD}/data/etc/wgopilot/wg_config/custom/outbound_vpn" \
          "${TMP_BUILD}/data/etc/wgopilot/wg_config/custom/inbound_server" \
          "${TMP_BUILD}/data/etc/wgopilot/server/clients" 2>/dev/null

[ -f "${SRC_DIR}/VERSION" ] && cp "${SRC_DIR}/VERSION" "${TMP_BUILD}/data/usr/share/wgopilot/VERSION" 2>/dev/null
cp -r "${SRC_DIR}/helpers" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
rm -f "${TMP_BUILD}/data/usr/share/wgopilot/helpers/package_ipk.sh" "${TMP_BUILD}/data/usr/share/wgopilot/helpers/providers/README.md" 2>/dev/null
cp -r "${SRC_DIR}/web/"* "${TMP_BUILD}/data/www/wgopilot/" 2>/dev/null
rm -f "${TMP_BUILD}/data/www/wgopilot/img/wgopilot-crest.png" 2>/dev/null
_wgo_ver=$(printf '%s' "$APP_VER" | tr -cd '0-9A-Za-z._-')
[ -z "$_wgo_ver" ] && _wgo_ver="1.0.0"
if command -v stamp_web_assets >/dev/null 2>&1; then
    stamp_web_assets "${TMP_BUILD}/data/www/wgopilot" "$_wgo_ver"
elif [ -f "${TMP_BUILD}/data/www/wgopilot/index.html" ]; then
    sed -i "s|css/cockpit\.css?v=[^\"']*|css/cockpit.css?v=${_wgo_ver}|g; s|js/app\.js?v=[^\"']*|js/app.js?v=${_wgo_ver}|g" "${TMP_BUILD}/data/www/wgopilot/index.html" 2>/dev/null || true
    if [ -d "${TMP_BUILD}/data/www/wgopilot/js" ]; then
        for _jsf in "${TMP_BUILD}/data/www/wgopilot/js/"*.js; do
            [ -f "$_jsf" ] || continue
            [ "$(basename "$_jsf")" = "docs.js" ] && continue
            sed -i -E "s|(from[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import\(['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"]\))|\1?v=${_wgo_ver}\3|g" "$_jsf" 2>/dev/null || true
        done
    fi
fi
if [ -f "${SRC_DIR}/bin/wgopilot" ]; then
    cp "${SRC_DIR}/bin/wgopilot" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
else
    cp "${SRC_DIR}/wgopilot" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
fi
if [ -f "${SRC_DIR}/bin/setup.sh" ]; then
    cp "${SRC_DIR}/bin/setup.sh" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
else
    cp "${SRC_DIR}/setup.sh" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
fi
if [ -f "${SRC_DIR}/bin/uninstall.sh" ]; then
    cp "${SRC_DIR}/bin/uninstall.sh" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
else
    cp "${SRC_DIR}/uninstall.sh" "${TMP_BUILD}/data/usr/share/wgopilot/" 2>/dev/null
fi
mkdir -p "${TMP_BUILD}/data/usr/share/wgopilot/bin" 2>/dev/null
for b in wgopilot setup.sh uninstall.sh; do
    ln -sf "/usr/share/wgopilot/${b}" "${TMP_BUILD}/data/usr/share/wgopilot/bin/${b}" 2>/dev/null
done
ln -sf "/usr/share/wgopilot/wgopilot" "${TMP_BUILD}/data/usr/bin/wgopilot" 2>/dev/null
cp "${SRC_DIR}/rpcd/ucode/wgopilot" "${TMP_BUILD}/data/usr/share/rpcd/ucode/wgopilot" 2>/dev/null
cp "${SRC_DIR}/rpcd/luci-app-wgopilot.json" "${TMP_BUILD}/data/usr/share/rpcd/acl.d/luci-app-wgopilot.json" 2>/dev/null
mkdir -p "${TMP_BUILD}/data/usr/share/ucode/luci/controller/admin" 2>/dev/null
cp "${SRC_DIR}/luci/controller/admin/wgopilot.uc" "${TMP_BUILD}/data/usr/share/ucode/luci/controller/admin/wgopilot.uc" 2>/dev/null
cp "${SRC_DIR}/luci/luci-app-wgopilot.json" "${TMP_BUILD}/data/usr/share/luci/menu.d/luci-app-wgopilot.json" 2>/dev/null
[ -f "${SRC_DIR}/luci/wgopilot.js" ] && cp "${SRC_DIR}/luci/wgopilot.js" "${TMP_BUILD}/data/www/luci-static/resources/view/wgopilot.js" 2>/dev/null
[ -f "${SRC_DIR}/luci/preload/wgopilot.js" ] && cp "${SRC_DIR}/luci/preload/wgopilot.js" "${TMP_BUILD}/data/www/luci-static/resources/preload/wgopilot.js" 2>/dev/null
mkdir -p "${TMP_BUILD}/data/etc/init.d" "${TMP_BUILD}/data/etc/hotplug.d/iface" "${TMP_BUILD}/data/etc/uci-defaults" 2>/dev/null
[ -f "${SRC_DIR}/helpers/init_wgopilot.sh" ] && cp "${SRC_DIR}/helpers/init_wgopilot.sh" "${TMP_BUILD}/data/etc/init.d/wgopilot" 2>/dev/null
[ -f "${SRC_DIR}/helpers/hotplug_wgopilot.sh" ] && cp "${SRC_DIR}/helpers/hotplug_wgopilot.sh" "${TMP_BUILD}/data/etc/hotplug.d/iface/99-wgopilot" 2>/dev/null
[ -f "${SRC_DIR}/helpers/uci_defaults_restore.sh" ] && cp "${SRC_DIR}/helpers/uci_defaults_restore.sh" "${TMP_BUILD}/data/etc/uci-defaults/99-wgopilot-restore" 2>/dev/null
chmod 755 "${TMP_BUILD}/data/etc/init.d/wgopilot" \
          "${TMP_BUILD}/data/etc/hotplug.d/iface/99-wgopilot" \
          "${TMP_BUILD}/data/etc/uci-defaults/99-wgopilot-restore" 2>/dev/null

chmod +x "${TMP_BUILD}/data/usr/share/wgopilot/wgopilot" \
         "${TMP_BUILD}/data/usr/share/wgopilot/setup.sh" \
         "${TMP_BUILD}/data/usr/share/wgopilot/uninstall.sh" \
         "${TMP_BUILD}/data/usr/share/wgopilot/helpers/"*.sh \
         "${TMP_BUILD}/data/usr/share/wgopilot/helpers/lib/"*.sh \
         "${TMP_BUILD}/data/usr/share/wgopilot/helpers/providers/"*.sh 2>/dev/null

# 4. Create Tarballs (normalized root:root ownership)
(cd "${TMP_BUILD}/control" && tar --owner=0 --group=0 --numeric-owner -czf "${TMP_BUILD}/control.tar.gz" ./*)
(cd "${TMP_BUILD}/data" && tar --owner=0 --group=0 --numeric-owner -czf "${TMP_BUILD}/data.tar.gz" ./*)

# 5. Pack IPK (standard tar containing debian-binary, control.tar.gz, data.tar.gz)
(cd "${TMP_BUILD}" && tar --owner=0 --group=0 --numeric-owner -czf "${IPK_FILE}" ./debian-binary ./control.tar.gz ./data.tar.gz)

# Cleanup
rm -rf "${TMP_BUILD}"

if [ -f "${IPK_FILE}" ]; then
    echo "✓ Successfully built IPK package: ${IPK_FILE}"
    ls -lh "${IPK_FILE}"
    exit 0
else
    echo "❌ Failed to generate .ipk package."
    exit 1
fi
