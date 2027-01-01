#!/bin/sh
# ==============================================================================
# Setup: Pre-Flight Dependency, Express/Custom Provisioning & Install Receipt
# ==============================================================================

TARGET_FILE="$0"
while [ -L "$TARGET_FILE" ]; do
    LINK_TARGET=$(readlink "$TARGET_FILE")
    case "$LINK_TARGET" in
        /*) TARGET_FILE="$LINK_TARGET" ;;
        *)  TARGET_FILE="$(dirname "$TARGET_FILE")/$LINK_TARGET" ;;
    esac
done
SOURCE_DIR=$(cd "$(dirname "$TARGET_FILE")" && pwd)
if [ ! -d "${SOURCE_DIR}/helpers" ] && [ -d "${SOURCE_DIR}/../helpers" ]; then
    SOURCE_DIR=$(cd "${SOURCE_DIR}/.." && pwd)
fi
SYS_ROOT="${WGOPILOT_TEST_ROOT:-}"
TARGET_INSTALL_DIR="${SYS_ROOT}/usr/share/wgopilot"

# Defer all flash writes & sysctl tuning until after storage pre-flight and Cancel check
WAS_PREINSTALLED=0
[ -d "${TARGET_INSTALL_DIR}/helpers" ] && WAS_PREINSTALLED=1
INSTALL_DIR="$SOURCE_DIR"

if [ -n "$SYS_ROOT" ]; then
    CONF_FILE="${SYS_ROOT}/etc/wgopilot.conf"
    PATH_CONF="$CONF_FILE"
    DIR_NOTES="${SYS_ROOT}/etc/wgopilot_notes"
    DIR_BACKUPS="${SYS_ROOT}/etc/wgopilot/backups"
    DIR_VAULT="${SYS_ROOT}/etc/wgopilot/vault"
    DIR_CONFIG="${SYS_ROOT}/etc/wgopilot/wg_config"
    CONFIG_DIR="$DIR_CONFIG"
    CRON_FILE="${SYS_ROOT}/etc/crontabs/root"
    PATH_SYSTEM_CRON="$CRON_FILE"
    PATH_INIT_SERVICE="${SYS_ROOT}/etc/init.d/wgopilot"
    LOCKFILE="${SYS_ROOT}/tmp/wgopilot.lock"
    export CONF_FILE PATH_CONF DIR_NOTES DIR_BACKUPS DIR_VAULT DIR_CONFIG CONFIG_DIR CRON_FILE PATH_SYSTEM_CRON PATH_INIT_SERVICE LOCKFILE
fi

SETUP_EXPLICIT_PROVIDER=""
if [ -n "${PROVIDER:-}" ]; then
    SETUP_EXPLICIT_PROVIDER="$PROVIDER"
elif [ -s "${CONF_FILE:-/etc/wgopilot.conf}" ]; then
    SETUP_EXPLICIT_PROVIDER=$(grep '^PROVIDER=' "${CONF_FILE:-/etc/wgopilot.conf}" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r" '"'")
fi

# Source common utilities
if [ -f "${INSTALL_DIR}/helpers/common.sh" ]; then
    . "${INSTALL_DIR}/helpers/common.sh"
fi
if [ -n "$SYS_ROOT" ]; then
    CONF_FILE="${SYS_ROOT}/etc/wgopilot.conf"
    PATH_CONF="$CONF_FILE"
    DIR_NOTES="${SYS_ROOT}/etc/wgopilot_notes"
    DIR_BACKUPS="${SYS_ROOT}/etc/wgopilot/backups"
    DIR_VAULT="${SYS_ROOT}/etc/wgopilot/vault"
    DIR_CONFIG="${SYS_ROOT}/etc/wgopilot/wg_config"
    CONFIG_DIR="$DIR_CONFIG"
    CRON_FILE="${SYS_ROOT}/etc/crontabs/root"
    PATH_SYSTEM_CRON="$CRON_FILE"
    PATH_INIT_SERVICE="${SYS_ROOT}/etc/init.d/wgopilot"
    LOCKFILE="${SYS_ROOT}/tmp/wgopilot.lock"
    export CONF_FILE PATH_CONF DIR_NOTES DIR_BACKUPS DIR_VAULT DIR_CONFIG CONFIG_DIR CRON_FILE PATH_SYSTEM_CRON PATH_INIT_SERVICE LOCKFILE
fi
load_config
if command -v acquire_wgopilot_lock >/dev/null 2>&1; then
    if acquire_wgopilot_lock "setup" 2; then
        trap 'release_wgopilot_lock' EXIT INT TERM
    fi
fi

AUTO_YES=0
SETUP_MODE="prompt"
GZIP_ONLY=0
for a in "$@"; do
    case "$a" in
        -y|--yes|-f|--force|--unattended|--batch)
            AUTO_YES=1
            SETUP_MODE="express"
            ;;
        --express|-e)
            SETUP_MODE="express"
            ;;
        --custom|-c)
            SETUP_MODE="custom"
            ;;
        --gzip-only)
            GZIP_ONLY=1
            ;;
    esac
done

if [ "$AUTO_YES" = "1" ] || [ "${WGOPILOT_NON_INTERACTIVE:-0}" = "1" ] || [ ! -t 0 ]; then
    AUTO_YES=1
    SETUP_MODE="express"
fi

if [ -n "$SETUP_EXPLICIT_PROVIDER" ]; then
    PROVIDER="$SETUP_EXPLICIT_PROVIDER"
elif [ "$AUTO_YES" = "1" ]; then
    PROVIDER="${PROVIDER:-nordvpn}"
else
    PROVIDER=""
fi

get_available_flash_kb() {
    if [ -n "${WGOPILOT_MOCK_FREE_KB:-}" ]; then
        echo "$WGOPILOT_MOCK_FREE_KB"
        return 0
    fi
    local target="${SYS_ROOT:-/}"
    if [ -z "$SYS_ROOT" ] && [ -d "/overlay" ] && df /overlay >/dev/null 2>&1; then
        target="/overlay"
    fi
    df -k "$target" 2>/dev/null | tail -n 1 | awk '{print $(NF-2)}' | tr -dc '0-9'
}

# ==============================================================================
# 1. Pre-Flight Hardware, Storage & Dependency Check
# ==============================================================================
clear_screen
echo "=========================================="
echo "    wgopilot SYSTEM SETUP & PROVISIONING  "
echo "=========================================="

ROUTER_MODEL=""
[ -f "${SYS_ROOT}/tmp/sysinfo/model" ] && ROUTER_MODEL=$(head -n1 "${SYS_ROOT}/tmp/sysinfo/model" 2>/dev/null | tr -d '\r')
[ -z "$ROUTER_MODEL" ] && [ -f "${SYS_ROOT}/tmp/sysinfo/board_name" ] && ROUTER_MODEL=$(head -n1 "${SYS_ROOT}/tmp/sysinfo/board_name" 2>/dev/null | tr -d '\r')
[ -z "$ROUTER_MODEL" ] && ROUTER_MODEL=$(uname -m 2>/dev/null || echo "OpenWrt Router")

OWRT_REL=""
if [ -f "${SYS_ROOT}/etc/openwrt_release" ]; then
    OWRT_REL=$(grep '^DISTRIB_DESCRIPTION=' "${SYS_ROOT}/etc/openwrt_release" 2>/dev/null | cut -d'=' -f2- | tr -d '\r"'"'")
fi
[ -z "$OWRT_REL" ] && OWRT_REL="OpenWrt"

PKG_MGR=$(detect_pkg_mgr 2>/dev/null)
if [ -z "$PKG_MGR" ]; then
    if command -v apk >/dev/null 2>&1; then
        PKG_MGR="apk"
    elif command -v opkg >/dev/null 2>&1; then
        PKG_MGR="opkg"
    else
        PKG_MGR="none"
    fi
fi

FREE_KB=$(get_available_flash_kb)
FREE_KB=${FREE_KB:-0}
FREE_MB=$(( FREE_KB / 1024 ))

echo "Router Hardware : ${ROUTER_MODEL}"
echo "Firmware OS     : ${OWRT_REL}"
echo "Package Manager : ${PKG_MGR}"
echo "Flash Storage   : ${FREE_MB} MB available"
echo "------------------------------------------"

MISSING_PKGS=""
add_missing_pkg() {
    case " $MISSING_PKGS " in
        *" $1 "*) ;;
        *) MISSING_PKGS="${MISSING_PKGS} $1" ;;
    esac
}

# Approx. installed size (KiB) incl. deps not in a stock image
pkg_size_kb() {
    case "$1" in
        wireguard-tools) echo 60 ;;
        kmod-wireguard)  echo 170 ;;
        curl)            echo 710 ;;
        dnsmasq-full)    echo 1060 ;;
        coreutils-stty)  echo 60 ;;
        ip-tiny)         echo 300 ;;
        natpmpc)         echo 20 ;;
        qrencode)        echo 40 ;;
        nano)            echo 75 ;;
        openssl-util)    echo 4570 ;;
        ca-bundle)       echo 150 ;;
        rpcd-mod-ucode)  echo 30 ;;
        ucode)           echo 140 ;;
        ucode-mod-fs)    echo 20 ;;
        ucode-mod-uci)   echo 20 ;;
        ucode-mod-math)  echo 15 ;;
        ipset)           echo 120 ;;
        iptables)        echo 150 ;;
        *)               echo 256 ;;
    esac
}

# Stock OpenWrt base tools (normally pre-installed in ROM)
is_pkg_tool_present() {
    local tool="$1"
    local pkg_name="${2:-$1}"
    if [ -n "$SYS_ROOT" ] && [ "${WGOPILOT_SIMULATE_STOCK:-0}" = "1" ]; then
        [ -f "${SYS_ROOT}/mock_installed_pkgs/${pkg_name}" ] && return 0
        return 1
    fi
    command -v "$tool" >/dev/null 2>&1
}

for CMD in uclient-fetch jsonfilter uci; do
    if ! command -v "$CMD" >/dev/null 2>&1; then
        add_missing_pkg "$CMD"
    fi
done

# Firewall engine check: fw4 (OpenWrt 22.03+) vs legacy fw3 (OpenWrt 21.02)
if command -v fw4 >/dev/null 2>&1 || [ -d "${SYS_ROOT}/etc/nftables.d" ]; then
    command -v nft >/dev/null 2>&1 || add_missing_pkg "nftables"
else
    command -v ipset >/dev/null 2>&1 || add_missing_pkg "ipset"
    command -v iptables >/dev/null 2>&1 || add_missing_pkg "iptables"
fi

if [ ! -f "${SYS_ROOT}/etc/ssl/certs/ca-certificates.crt" ] && [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
    add_missing_pkg "ca-bundle"
fi

# WireGuard userspace + netifd protocol handler
if ! is_pkg_tool_present wg wireguard-tools || { [ ! -f "${SYS_ROOT}/lib/netifd/proto/wireguard.sh" ] && [ ! -f /lib/netifd/proto/wireguard.sh ]; }; then
    add_missing_pkg "wireguard-tools"
fi
# WireGuard kernel module
if { [ -n "$SYS_ROOT" ] && [ "${WGOPILOT_SIMULATE_STOCK:-0}" = "1" ] && [ ! -f "${SYS_ROOT}/mock_installed_pkgs/kmod-wireguard" ]; } || \
   { [ ! -d "${SYS_ROOT}/sys/module/wireguard" ] && [ ! -d /sys/module/wireguard ] && ! ls "${SYS_ROOT}/lib/modules/"*/wireguard.ko /lib/modules/*/wireguard.ko >/dev/null 2>&1; }; then
    add_missing_pkg "kmod-wireguard"
fi

# curl: only client able to bind to the physical WAN (--interface)
# when the tunnel is stalled (fetch_api, notifications, NordVPN auth)
is_pkg_tool_present curl curl || add_missing_pkg "curl"

# Policy routing (split tunnel / domain bypass / IPv6 policy); BusyBox ip falls back gracefully if suppress_prefixlength is absent
if ! ip rule show >/dev/null 2>&1; then
    add_missing_pkg "ip-tiny"
fi

# stty: masked key/token input & help pager (BusyBox has no stty)
is_pkg_tool_present stty coreutils-stty || add_missing_pkg "coreutils-stty"

provider_needs_natpmpc() {
    local _p="${1:-}"
    [ -n "$_p" ] || return 1
    is_provider_automated "$_p" || return 1
    [ "$(provider_cap "$_p" supports_port_forwarding "0")" = "1" ] || return 1
    [ "$(provider_cap "$_p" needs_key_registration "0")" != "1" ]
}

# NAT-PMP port forwarding client (automated port-forwarding providers without key-registration API)
if provider_needs_natpmpc "$PROVIDER" || [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ]; then
    is_pkg_tool_present natpmpc natpmpc || add_missing_pkg "natpmpc"
fi

# QR Code generator for WireGuard Server mode (mobile phone import)
is_pkg_tool_present qrencode qrencode || add_missing_pkg "qrencode"

# ucode interpreter & rpcd plugin engine (Web Cockpit backend)
if command -v ucode >/dev/null 2>&1; then
    ucode -e 'require("fs")' >/dev/null 2>&1 || add_missing_pkg "ucode-mod-fs"
    ucode -e 'require("uci")' >/dev/null 2>&1 || add_missing_pkg "ucode-mod-uci"
    ucode -e 'require("math")' >/dev/null 2>&1 || add_missing_pkg "ucode-mod-math"
else
    if [ "$PKG_MGR" = "apk" ] || [ -d "${SYS_ROOT}/etc/nftables.d" ] || command -v fw4 >/dev/null 2>&1; then
        add_missing_pkg "ucode"
        add_missing_pkg "ucode-mod-fs"
        add_missing_pkg "ucode-mod-uci"
        add_missing_pkg "ucode-mod-math"
    fi
fi
if [ ! -f "${SYS_ROOT}/usr/lib/rpcd/ucode.so" ] && { [ -n "$SYS_ROOT" ] || [ ! -f /usr/lib/rpcd/ucode.so ]; } && { [ "$PKG_MGR" = "apk" ] || [ -d "${SYS_ROOT}/etc/nftables.d" ] || command -v fw4 >/dev/null 2>&1 || command -v ucode >/dev/null 2>&1; }; then
    add_missing_pkg "rpcd-mod-ucode"
fi

# Check dnsmasq-full (nftset/ipset required for domain split-tunneling)
if { [ -n "$SYS_ROOT" ] && [ "${WGOPILOT_SIMULATE_STOCK:-0}" = "1" ] && [ ! -f "${SYS_ROOT}/mock_installed_pkgs/dnsmasq-full" ]; } || \
   ! dnsmasq -v 2>/dev/null | grep -Eq '(^|[[:space:]])(nftset|ipset)([[:space:]]|$)'; then
    add_missing_pkg "dnsmasq-full"
fi

CORE_REQ_KB=0
for p in $MISSING_PKGS; do CORE_REQ_KB=$(( CORE_REQ_KB + $(pkg_size_kb "$p") )); done
WGOPILOT_PAYLOAD_KB=0
if [ "$WAS_PREINSTALLED" -eq 0 ] || [ ! -d "${SYS_ROOT}/www/wgopilot" ]; then
    _gz_expected=0
    if [ -z "$SYS_ROOT" ] && [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1; then
        _gz_expected=1
    elif [ "${FREE_KB:-0}" -ge 12288 ] && command -v gzip >/dev/null 2>&1; then
        _gz_expected=1
    fi
    if command -v du >/dev/null 2>&1 && [ -d "${SOURCE_DIR}/helpers" ] && [ -d "${SOURCE_DIR}/web" ]; then
        _du_kb=0
        for _d in bin helpers luci rpcd web; do
            if [ -d "${SOURCE_DIR}/${_d}" ]; then
                _dk=$(du -sk "${SOURCE_DIR}/${_d}" 2>/dev/null | awk '{print $1}' | tr -dc '0-9')
                _du_kb=$(( _du_kb + ${_dk:-0} ))
            fi
        done
        if [ -f "${SOURCE_DIR}/rpcd/wgopilot.sh" ] && { [ -f "${SYS_ROOT}/usr/lib/rpcd/ucode.so" ] || { [ -z "$SYS_ROOT" ] && [ -f /usr/lib/rpcd/ucode.so ]; }; }; then
            _du_kb=$(( _du_kb > 210 ? _du_kb - 210 : _du_kb ))
        fi
        [ "$_gz_expected" -eq 1 ] && _du_kb=$(( _du_kb + 650 ))
        WGOPILOT_PAYLOAD_KB="$_du_kb"
    fi
    if [ "${WGOPILOT_PAYLOAD_KB:-0}" -lt 6200 ]; then
        if [ "$_gz_expected" -eq 1 ]; then
            WGOPILOT_PAYLOAD_KB=6800
        else
            WGOPILOT_PAYLOAD_KB=6200
        fi
    fi
fi
CORE_REQ_KB=$(( CORE_REQ_KB + WGOPILOT_PAYLOAD_KB ))
SAFETY_BUFFER_KB=2048
TOTAL_CORE_NEEDED_KB=$(( CORE_REQ_KB + SAFETY_BUFFER_KB ))
CORE_REQ_MB=$(( (CORE_REQ_KB + 1023) / 1024 ))
TOTAL_CORE_NEEDED_MB=$(( (TOTAL_CORE_NEEDED_KB + 1023) / 1024 ))

HAS_OPENSSL=0
is_pkg_tool_present openssl openssl-util && HAS_OPENSSL=1
HAS_NANO=0
is_pkg_tool_present nano nano && HAS_NANO=1
HAS_OPENVPN=0
is_pkg_tool_present openvpn openvpn-openssl && HAS_OPENVPN=1
EXISTING_OVPN_FILES=$(find "${SYS_ROOT}/etc/wgopilot/ovpn_config" -type f -name "*.ovpn" 2>/dev/null | head -n 1)

echo "Pre-Flight Storage & Dependency Summary:"
if [ "$WGOPILOT_PAYLOAD_KB" -gt 0 ]; then
    _payload_mb=$(( (WGOPILOT_PAYLOAD_KB + 512) / 1024 ))
    echo "  • App Payload   : ~${_payload_mb} MB (${WGOPILOT_PAYLOAD_KB} KB, helpers + Web Cockpit)"
fi
if [ -n "$MISSING_PKGS" ]; then
    echo "  • Core Missing  :${MISSING_PKGS}"
    echo "  • Total Required: ~${CORE_REQ_MB} MB (+ 2 MB safety buffer)"
else
    echo "  • Core Packages : 🟢 All core dependencies installed"
    if [ "$WGOPILOT_PAYLOAD_KB" -gt 0 ]; then
        echo "  • Total Required: ~${CORE_REQ_MB} MB (+ 2 MB safety buffer)"
    fi
fi
if [ "$HAS_OPENSSL" -eq 1 ]; then
    echo "  • AES-256 Vault : 🟢 openssl-util installed"
elif [ $(( FREE_KB - CORE_REQ_KB )) -ge 10240 ]; then
    echo "  • AES-256 Vault : ➕ openssl-util (~4.5 MB, recommended)"
else
    echo "  • AES-256 Vault : ⚪ root-only chmod 600 mode (low flash)"
fi
if [ "$HAS_OPENVPN" -eq 1 ]; then
    echo "  • OpenVPN Engine: 🟢 openvpn-openssl installed"
else
    echo "  • OpenVPN Engine: ➕ openvpn-openssl (~450 KB optional, 1-click in Web/CLI)"
fi
if [ "$HAS_NANO" -eq 1 ]; then
    echo "  • CLI Editor    : 🟢 nano & vi available"
else
    echo "  • CLI Editor    : ➕ nano (~75 KB optional) + built-in vi"
fi

if [ "$FREE_KB" -lt "$TOTAL_CORE_NEEDED_KB" ]; then
    echo "  • Flash Status  : 🔴 Insufficient space (${FREE_MB} MB free)"
    echo ""
    display_error_banner "Insufficient Flash Space" \
        "Your router only has ${FREE_MB} MB free flash space." \
        "Installing requires ~${TOTAL_CORE_NEEDED_MB} MB (including a 2 MB safety buffer to protect router firmware)." \
        "Please remove unused packages or free space before proceeding."
    exit 1
else
    echo "  • Flash Status  : 🟢 Sufficient space (${FREE_MB} MB free)"
fi
echo "------------------------------------------"

# Interactive Mode Selection: [1] Express Install (Default) vs [2] Custom Interactive vs [0] Cancel
if [ "$SETUP_MODE" = "prompt" ]; then
    echo "Choose installation mode:"
    echo "  1) ⚡ Express Install (Recommended - Default)"
    echo "     • Automatic pre-install backup snapshot"
    echo "     • Installs dependencies & system hooks"
    echo "     • Configure Provider & Keys in Web/CLI"
    echo "  2) ⚙️  Custom Interactive Install"
    echo "     • Choose Provider, Editor, Auto-Connect,"
    echo "       .conf import & Update mode now"
    echo "  0) ✕  Cancel Installation"
    echo "------------------------------------------"
    printf "Select mode [1=Express (Default), 2=Custom, 0=Cancel]: "
    read MODE_SEL
    MODE_SEL=$(echo "$MODE_SEL" | tr -d '\r ' | awk '{print $1}')
    case "$MODE_SEL" in
        0|[qQ]|cancel|Cancel)
            echo "⏩ Installation cancelled. No changes were made."
            exit 0
            ;;
        2|[cC]|custom|Custom)
            SETUP_MODE="custom"
            echo "✓ Custom Interactive Install selected."
            ;;
        1|""|*)
            SETUP_MODE="express"
            echo "✓ Express Install selected."
            ;;
    esac
    echo ""
fi

# Commit stage: flash check passed and user did not cancel. Deploy payload and tune sysctl.
if [ "$SOURCE_DIR" != "$TARGET_INSTALL_DIR" ]; then
    echo "Installing wgopilot to ${TARGET_INSTALL_DIR}..."
    mkdir -p "$TARGET_INSTALL_DIR" || {
        echo "❌ Failed to create ${TARGET_INSTALL_DIR}."
        exit 1
    }
    _cp_ok=1
    for item in VERSION helpers luci rpcd; do
        if [ -e "${SOURCE_DIR}/${item}" ]; then
            cp -r "${SOURCE_DIR}/${item}" "$TARGET_INSTALL_DIR/" || { _cp_ok=0; break; }
        fi
    done
    if [ "$_cp_ok" -eq 1 ]; then
        for b in wgopilot setup.sh uninstall.sh; do
            if [ -f "${SOURCE_DIR}/bin/${b}" ]; then
                cp "${SOURCE_DIR}/bin/${b}" "${TARGET_INSTALL_DIR}/${b}" || { _cp_ok=0; break; }
            elif [ -f "${SOURCE_DIR}/${b}" ]; then
                cp "${SOURCE_DIR}/${b}" "${TARGET_INSTALL_DIR}/${b}" || { _cp_ok=0; break; }
            fi
        done
    fi
    if [ "$_cp_ok" -eq 0 ]; then
        echo "❌ Failed to copy WGOPilot files to ${TARGET_INSTALL_DIR} (storage error or full flash)."
        [ "$WAS_PREINSTALLED" -eq 0 ] && rm -rf "$TARGET_INSTALL_DIR" 2>/dev/null
        exit 1
    fi
    INSTALL_DIR="$TARGET_INSTALL_DIR"
else
    INSTALL_DIR="$SOURCE_DIR"
fi
PROVIDERS_DIR="${INSTALL_DIR}/helpers/providers"

mkdir -p "${TARGET_INSTALL_DIR}/bin" 2>/dev/null
for b in wgopilot setup.sh uninstall.sh; do
    ln -sf "${TARGET_INSTALL_DIR}/${b}" "${TARGET_INSTALL_DIR}/bin/${b}" 2>/dev/null
done

# Prune dead build, docs, and installer files from router flash (not needed at runtime)
rm -f "${INSTALL_DIR}/README.md" \
      "${INSTALL_DIR}/bootstrap.sh" \
      "${INSTALL_DIR}/install.sh" \
      "${INSTALL_DIR}/luci/Makefile" \
      "${INSTALL_DIR}/luci/luci-menu-icon.js" \
      "${INSTALL_DIR}/helpers/package_ipk.sh" \
      "${INSTALL_DIR}/USER_GUIDE.md" \
      "${INSTALL_DIR}/ADMIN_GUIDE.md" \
      "${INSTALL_DIR}/QUICK_REFERENCE.md" \
      "${INSTALL_DIR}/ARCHITECTURE.md" 2>/dev/null
rm -rf "${INSTALL_DIR}/docs" 2>/dev/null

# Ensure /etc/wgopilot/wg_config hierarchy and convenience symlink
mkdir -p "${SYS_ROOT}/etc/wgopilot/wg_config/custom/outbound_vpn" \
         "${SYS_ROOT}/etc/wgopilot/wg_config/custom/inbound_server" \
         "${SYS_ROOT}/etc/wgopilot/wg_config/standby" \
         "${SYS_ROOT}/etc/wgopilot/ovpn_config/custom" \
         "${SYS_ROOT}/etc/wgopilot/server" \
         "${SYS_ROOT}/etc/wgopilot/server/clients"
for _p in $(list_available_providers) custom; do
    mkdir -p "${SYS_ROOT}/etc/wgopilot/wg_config/${_p}" \
             "${SYS_ROOT}/etc/wgopilot/ovpn_config/${_p}"
done
chmod 700 "${SYS_ROOT}/etc/wgopilot/wg_config/custom" \
          "${SYS_ROOT}/etc/wgopilot/wg_config/custom/outbound_vpn" \
          "${SYS_ROOT}/etc/wgopilot/wg_config/custom/inbound_server" \
          "${SYS_ROOT}/etc/wgopilot/server" \
          "${SYS_ROOT}/etc/wgopilot/server/clients" 2>/dev/null
if [ -d "${INSTALL_DIR}/wg_config" ] && [ ! -L "${INSTALL_DIR}/wg_config" ]; then
    cp -rn "${INSTALL_DIR}/wg_config/"* "${SYS_ROOT}/etc/wgopilot/wg_config/" 2>/dev/null
    rm -rf "${INSTALL_DIR}/wg_config" 2>/dev/null
    ln -sf "${SYS_ROOT}/etc/wgopilot/wg_config" "${INSTALL_DIR}/wg_config"
elif [ -d "${SOURCE_DIR}/wg_config" ] && [ ! -L "${INSTALL_DIR}/wg_config" ]; then
    cp -rn "${SOURCE_DIR}/wg_config/"* "${SYS_ROOT}/etc/wgopilot/wg_config/" 2>/dev/null
    ln -sf "${SYS_ROOT}/etc/wgopilot/wg_config" "${INSTALL_DIR}/wg_config"
fi

[ -z "$SYS_ROOT" ] && command -v tune_kernel_buffers >/dev/null 2>&1 && tune_kernel_buffers

# Decide optional packages (openssl-util & nano) so all package installs run in 1 single pass
WANT_NANO=0
if [ "$SETUP_MODE" = "custom" ]; then
    if [ "$HAS_OPENSSL" -eq 0 ]; then
        echo "Optional: openssl-util (~4.5 MB flash)"
        echo "  Encrypts stored private keys at rest."
        echo "  Without it keys are kept root-only (chmod 600)."
        if [ $(( FREE_KB - CORE_REQ_KB )) -ge 10240 ]; then
            OSSL_DEF="y"
        else
            OSSL_DEF="n"
            echo "  ⚠️ Low flash: skipping recommended."
        fi
        if confirm_prompt "Install openssl-util?" "$OSSL_DEF" "setup"; then
            add_missing_pkg "openssl-util"
        fi
        echo ""
    fi
    if [ "$HAS_OPENVPN" -eq 0 ] && [ $(( FREE_KB - CORE_REQ_KB )) -ge 3072 ]; then
        echo "Optional: OpenVPN® Engine (~450 KB flash)"
        echo "  Adds openvpn-openssl + kmod-tun for .ovpn config files"
        echo "  and Stealth TCP :443 fallback on restrictive Wi-Fi."
        OVPN_DEF="n"
        [ -n "$EXISTING_OVPN_FILES" ] && OVPN_DEF="y"
        if confirm_prompt "Install OpenVPN® Engine (~450 KB) now?" "$OVPN_DEF" "setup"; then
            add_missing_pkg "kmod-tun"
            add_missing_pkg "openvpn-openssl"
            HAS_OPENVPN=1
        fi
        echo ""
    fi
    if [ "$HAS_NANO" -eq 0 ]; then
        echo "Optional: nano CLI text editor (~75 KB)"
        echo "  Easy-to-use editor for Logbook notes & .conf files"
        echo "  (in addition to standard OpenWrt 'vi')."
        if confirm_prompt "Install nano as your preferred CLI editor?" "n" "setup"; then
            add_missing_pkg "nano"
            WANT_NANO=1
        fi
        echo ""
    else
        if confirm_prompt "Use nano as your preferred CLI editor (instead of vi)?" "y" "setup"; then
            WANT_NANO=1
        fi
        echo ""
    fi
else
    # Express mode: include openssl-util if >= 10 MB free after core deps
    if [ "$HAS_OPENSSL" -eq 0 ] && [ $(( FREE_KB - CORE_REQ_KB )) -ge 10240 ]; then
        add_missing_pkg "openssl-util"
    fi
    # Express mode: auto-install OpenVPN engine if existing .ovpn profiles are present
    if [ "$HAS_OPENVPN" -eq 0 ] && [ -n "$EXISTING_OVPN_FILES" ] && [ $(( FREE_KB - CORE_REQ_KB )) -ge 3072 ]; then
        add_missing_pkg "kmod-tun"
        add_missing_pkg "openvpn-openssl"
        HAS_OPENVPN=1
    fi
    if [ "$HAS_NANO" -eq 1 ]; then
        WANT_NANO=1
    fi
fi

# Custom mode provider selection before package install so NAT-PMP providers can include natpmpc in the same pass
if [ "$SETUP_MODE" = "custom" ] && [ -z "$PROVIDER" ]; then
    _prov_list=""
    _p_idx=0
    for _p in $(list_available_providers) custom; do
        _p_idx=$((_p_idx + 1))
        if [ "$_p" = "custom" ]; then
            _p_name="Static Config Mode (.conf / .ovpn)"
            _p_slug=""
        else
            _p_name=$(provider_cap "$_p" get_provider_name "" | tr -d '|')
            [ -z "$_p_name" ] && _p_name=$(title_case "$_p" | tr -d '|')
            _p_slug=$(provider_cap "$_p" get_deal_slug "" | tr -d '|')
        fi
        _prov_list="${_prov_list}${_p_idx}|${_p}|${_p_name}|${_p_slug}
"
    done

    while true; do
        echo "=========================================="
        echo "         SELECT YOUR VPN PROVIDER         "
        echo "=========================================="
        echo "Choose which provider to configure:"
        printf '%s' "$_prov_list" | while IFS='|' read -r _mi _mp _mn _ms; do
            [ -n "$_mi" ] || continue
            printf '  %s) %s\n' "$_mi" "$(printf '%s' "$_mn" | cut -c1-37)"
        done
        echo "  D) 🎁 Need a VPN account? View Deals"
        echo "------------------------------------------"
        printf "Select provider [1-%d, D, default 1]: " "$_p_idx"
        if ! read p_sel; then
            p_sel="1"
        fi
        p_sel=$(printf '%s' "$p_sel" | tr -d '\r ')
        case "$p_sel" in
            [dD]|deals)
                echo ""
                if [ -f "${INSTALL_DIR}/helpers/referral_menu.sh" ]; then
                    sh "${INSTALL_DIR}/helpers/referral_menu.sh" --list-links
                elif [ -f "${SOURCE_DIR}/helpers/referral_menu.sh" ]; then
                    sh "${SOURCE_DIR}/helpers/referral_menu.sh" --list-links
                else
                    printf '%s' "$_prov_list" | while IFS='|' read -r _mi _mp _mn _ms; do
                        [ -n "$_ms" ] || continue
                        case "$_ms" in
                            http://*|https://*) _mu="$_ms" ;;
                            *) _mu="https://popeye-d-sailor.github.io/go/${_ms}" ;;
                        esac
                        printf '%s) %-10s: %s\n' "$_mi" "$_mn" "$_mu"
                    done
                fi
                echo ""
                continue
                ;;
            "")
                p_sel="1"
                ;;
        esac
        _p_sel_lc=$(printf '%s' "$p_sel" | tr 'A-Z' 'a-z')
        _matched_row=$(printf '%s' "$_prov_list" | awk -F'|' -v sel="$p_sel" -v sellc="$_p_sel_lc" '$1 == sel || $2 == sellc { print $0; exit }')
        if [ -n "$_matched_row" ]; then
            PROVIDER=$(printf '%s' "$_matched_row" | cut -d'|' -f2)
            _matched_slug=$(printf '%s' "$_matched_row" | cut -d'|' -f4)
            case "$_matched_slug" in
                http://*|https://*) PROV_DEAL_URL="$_matched_slug" ;;
                ?*) PROV_DEAL_URL="https://popeye-d-sailor.github.io/go/${_matched_slug}" ;;
                *) PROV_DEAL_URL="" ;;
            esac
            break
        fi
        echo "❌ Invalid selection '${p_sel}'. Enter 1-${_p_idx}, D, or Enter for default."
    done
    echo "✓ Selected provider: $PROVIDER"
    _USER_SELECTED_PROVIDER=1
    PROVIDER_CONFIGURED="1"
    if [ -n "$PROV_DEAL_URL" ]; then
        echo "💡 Need a $PROVIDER account? Official deal:"
        echo "$PROV_DEAL_URL"
    fi
    echo ""
fi

_setup_has_provider_creds_or_profiles() {
    local _sp_lc _v_dir _wg_hit _ov_hit
    _sp_lc=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    _v_dir="${DIR_VAULT:-${SYS_ROOT}/etc/wgopilot/vault}"
    if [ -n "$_sp_lc" ] && { [ -f "${_v_dir}/${_sp_lc}.enc" ] || [ -f "${_v_dir}/${_sp_lc}.key" ] || [ -f "${_v_dir}/${_sp_lc}_token.enc" ] || [ -f "${_v_dir}/ovpn_${_sp_lc}_user.enc" ]; }; then
        return 0
    fi
    _wg_hit=$(find "${SYS_ROOT}/etc/wgopilot/wg_config" -path "*/standby" -prune -o -path "*/inbound_server" -prune -o -type f -name '*.conf' -print 2>/dev/null | head -n1)
    [ -n "$_wg_hit" ] && return 0
    _ov_hit=$(find "${SYS_ROOT}/etc/wgopilot/ovpn_config" -type f -name '*.ovpn' -print 2>/dev/null | head -n1)
    [ -n "$_ov_hit" ] && return 0
    return 1
}

if [ "$SETUP_MODE" = "custom" ]; then
    PROVIDER="${PROVIDER:-nordvpn}"
    if [ "${_USER_SELECTED_PROVIDER:-0}" = "1" ] || _setup_has_provider_creds_or_profiles "$PROVIDER"; then
        PROVIDER_CONFIGURED="1"
    else
        PROVIDER_CONFIGURED="${PROVIDER_CONFIGURED:-0}"
    fi
elif [ -z "${PROVIDER:-}" ]; then
    PROVIDER=""
    PROVIDER_CONFIGURED="${PROVIDER_CONFIGURED:-0}"
elif _setup_has_provider_creds_or_profiles "$PROVIDER"; then
    PROVIDER_CONFIGURED="1"
else
    PROVIDER_CONFIGURED="0"
fi
if provider_needs_natpmpc "$PROVIDER" && ! is_pkg_tool_present natpmpc natpmpc; then
    add_missing_pkg "natpmpc"
fi

INSTALLED_PKGS_FILE="${SYS_ROOT}/etc/wgopilot/installed_packages.list"
NEWLY_INSTALLED_PKGS=""
record_installed_package() {
    local pkg="$1"
    [ -z "$pkg" ] && return 0
    mkdir -p "${SYS_ROOT}/etc/wgopilot" 2>/dev/null
    chmod 700 "${SYS_ROOT}/etc/wgopilot" 2>/dev/null
    touch "$INSTALLED_PKGS_FILE" 2>/dev/null
    chmod 600 "$INSTALLED_PKGS_FILE" 2>/dev/null
    if ! grep -q "^${pkg}$" "$INSTALLED_PKGS_FILE" 2>/dev/null; then
        echo "$pkg" >> "$INSTALLED_PKGS_FILE"
    fi
    NEWLY_INSTALLED_PKGS="${NEWLY_INSTALLED_PKGS} ${pkg}"
}

# Single consolidated package installation pass
if [ -n "$MISSING_PKGS" ]; then
    DO_PKG_INSTALL=1
    if [ "$SETUP_MODE" = "custom" ]; then
        echo "📦 Packages to install on router:"
        for P in $MISSING_PKGS; do
            echo "   • $P (~$(pkg_size_kb "$P") KB)"
        done
        echo ""
        if ! confirm_prompt "Update packages and install dependencies?" "y" "setup"; then
            DO_PKG_INSTALL=0
            echo "⏩ Skipping package installation."
        fi
    fi

    if [ "$DO_PKG_INSTALL" -eq 1 ]; then
        if [ -f /var/lock/opkg.lock ] && ! pidof opkg >/dev/null 2>&1; then
            rm -f /var/lock/opkg.lock 2>/dev/null
        fi
        if [ -f /lib/apk/db/lock ] && ! pidof apk >/dev/null 2>&1; then
            rm -f /lib/apk/db/lock 2>/dev/null
        fi

        is_emu_or_mock_setup() {
            [ -n "${SYS_ROOT:-}" ] || [ -n "${WGOPILOT_TEST_ROOT:-}" ] || [ -n "${WGOPILOT_EMU_ROOT:-}" ] || [ -n "${MOCK_ROOT:-}" ]
        }

        verify_kmod_wireguard_or_abort() {
            is_emu_or_mock_setup && return 0
            modprobe wireguard >/dev/null 2>&1 || true
            if ! lsmod 2>/dev/null | grep -q wireguard && [ ! -d /sys/module/wireguard ]; then
                display_error_banner "Missing kmod-wireguard Kernel Module" \
                    "Failed to install 'kmod-wireguard' and the 'wireguard' kernel module is not available." \
                    "On OpenWrt® Snapshot builds (or after a kernel upgrade), upstream kmod packages often fail due to a kernel vermagic mismatch." \
                    "Flash a matching OpenWrt® release/snapshot image with kmod-wireguard built in, or update feeds to match your running kernel before re-running setup."
                exit 1
            fi
        }

        run_pkg_install_pass() {
            local mgr="$1"
            if [ "$mgr" = "apk" ]; then
                echo "🔄 Updating apk package indexes..."
                apk update
            else
                echo "🔄 Updating opkg package lists..."
                opkg update
            fi
            for P in $MISSING_PKGS; do
                if [ "$P" = "dnsmasq-full" ] && [ -z "$SYS_ROOT" ]; then
                    echo "📦 Upgrading to dnsmasq-full via ${mgr}..."
                    if upgrade_to_dnsmasq_full; then
                        record_installed_package "dnsmasq-full"
                    else
                        echo "⚠️ dnsmasq-full install failed! Re-installed standard dnsmasq to prevent DNS outage."
                    fi
                else
                    echo "📦 Installing $P via ${mgr}..."
                    local _pkg_ok=0
                    if [ "$mgr" = "apk" ]; then
                        apk add "$P" && _pkg_ok=1
                    else
                        opkg install "$P" && _pkg_ok=1
                    fi
                    if [ "$_pkg_ok" -eq 1 ]; then
                        record_installed_package "$P"
                        if [ "$P" = "kmod-wireguard" ] && [ -z "$SYS_ROOT" ]; then
                            modprobe wireguard >/dev/null 2>&1 || true
                        elif [ "$P" = "wireguard-tools" ] && [ -z "$SYS_ROOT" ]; then
                            if command -v ubus >/dev/null 2>&1 && ! ubus call network get_proto_handlers 2>/dev/null | grep -q '"wireguard"'; then
                                /etc/init.d/network restart >/dev/null 2>&1 || true
                            fi
                        fi
                    elif [ "$P" = "kmod-wireguard" ]; then
                        verify_kmod_wireguard_or_abort
                    fi
                fi
            done
        }

        if [ "$PKG_MGR" = "apk" ] || [ "$PKG_MGR" = "opkg" ]; then
            run_pkg_install_pass "$PKG_MGR"
        fi
    fi
else
    echo "✓ All core dependencies & dnsmasq-full installed."
fi

if [ "$WANT_NANO" -eq 1 ] && command -v nano >/dev/null 2>&1; then
    set_config_value "PREFERRED_EDITOR" "nano"
else
    set_config_value "PREFERRED_EDITOR" "${PREFERRED_EDITOR:-vi}"
fi

# ==============================================================================
# 1B. Pre-Install Multi-Config Snapshot Backup
# ==============================================================================
INSTALL_STAMP=$(date +%Y%m%d_%H%M%S 2>/dev/null || echo "initial")
BACKUP_ROOT="${SYS_ROOT}/etc/wgopilot/backups"
PRE_INSTALL_BAK_DIR="${BACKUP_ROOT}/pre_install_${INSTALL_STAMP}"
mkdir -p "$PRE_INSTALL_BAK_DIR" 2>/dev/null
chmod 700 "$BACKUP_ROOT" "$PRE_INSTALL_BAK_DIR" 2>/dev/null

BACKED_UP_FILES=""
for _bf in "${SYS_ROOT}/etc/config/network" "${SYS_ROOT}/etc/config/firewall" "${SYS_ROOT}/etc/config/dhcp" "${SYS_ROOT}/etc/crontabs/root" "${SYS_ROOT}/etc/sysupgrade.conf"; do
    if [ -f "$_bf" ]; then
        _bname=$(basename "$_bf")
        cp -a "$_bf" "${PRE_INSTALL_BAK_DIR}/${_bname}.bak" 2>/dev/null
        chmod 600 "${PRE_INSTALL_BAK_DIR}/${_bname}.bak" 2>/dev/null
        BACKED_UP_FILES="${BACKED_UP_FILES} ${_bname}.bak"
    fi
done
# Maintain standard network_config_<stamp>.bak in /etc/wgopilot/backups for uninstall_wizard.sh
if [ -z "$SYS_ROOT" ]; then
    [ -f "${INSTALL_DIR}/helpers/backup_manager.sh" ] && sh "${INSTALL_DIR}/helpers/backup_manager.sh" --auto-backup >/dev/null 2>&1
elif [ -f "${SYS_ROOT}/etc/config/network" ]; then
    cp -a "${SYS_ROOT}/etc/config/network" "${BACKUP_ROOT}/network_config_${INSTALL_STAMP}.bak" 2>/dev/null
fi

# ==============================================================================
# 1C. Interoperability & Conflicting Hook Resolution
# ==============================================================================
DISABLED_CONFLICT_SERVICES=""
SYS_CONFLICTS=$(check_system_conflicts 2>/dev/null)
if [ -n "$SYS_CONFLICTS" ]; then
    echo "------------------------------------------"
    echo "  ⚠️  SYSTEM INTEROPERABILITY & CONFLICTS "
    echo "------------------------------------------"
    print_system_conflicts full
    if echo "$SYS_CONFLICTS" | grep -Eq '\|(pbr|vpn-policy-routing|gl-inet-vpn|travelmate)\|'; then
        _1c_has_non_gl=0
        echo "$SYS_CONFLICTS" | grep -Eq '\|(pbr|vpn-policy-routing|travelmate)\|' && _1c_has_non_gl=1
        _1c_defer_gl_vpn=0
        if [ "$AUTO_YES" != "1" ] && [ "${WGOPILOT_NON_INTERACTIVE:-0}" != "1" ] && is_interactive_tty; then
            _1c_defer_gl_vpn=1
        fi
        if [ "$_1c_defer_gl_vpn" -eq 0 ] || [ "$_1c_has_non_gl" -eq 1 ]; then
            DO_DISABLE_CONFLICTS=1
            if [ "$SETUP_MODE" = "custom" ]; then
                if [ "$_1c_defer_gl_vpn" -eq 1 ]; then
                    if ! confirm_prompt "Safely disable conflicting routing hooks (pbr / travelmate VPN hook) so WGOPilot™ manages routing cleanly?" "y" "setup"; then
                        DO_DISABLE_CONFLICTS=0
                    fi
                else
                    if ! confirm_prompt "Safely disable conflicting routing hooks (pbr / gl_vpn / travelmate VPN hook) so WGOPilot™ manages routing cleanly?" "y" "setup"; then
                        DO_DISABLE_CONFLICTS=0
                    fi
                fi
            fi
            if [ "$DO_DISABLE_CONFLICTS" -eq 1 ]; then
                _1c_svc_list="pbr vpn-policy-routing gl_vpn"
                [ "$_1c_defer_gl_vpn" -eq 1 ] && _1c_svc_list="pbr vpn-policy-routing"
                for c_svc in $_1c_svc_list; do
                    if [ -f "/etc/init.d/${c_svc}" ]; then
                        "/etc/init.d/${c_svc}" stop >/dev/null 2>&1
                        "/etc/init.d/${c_svc}" disable >/dev/null 2>&1
                        echo "  ✓ Stopped & disabled ${c_svc}"
                        DISABLED_CONFLICT_SERVICES="${DISABLED_CONFLICT_SERVICES} ${c_svc}"
                    fi
                done
                if [ "$(uci -q get travelmate.global.trm_vpn 2>/dev/null)" = "1" ]; then
                    uci set travelmate.global.trm_vpn='0' 2>/dev/null
                    uci commit travelmate 2>/dev/null
                    /etc/init.d/travelmate reload >/dev/null 2>&1
                    echo "  ✓ Disabled travelmate auto-VPN hook (trm_vpn=0)"
                    DISABLED_CONFLICT_SERVICES="${DISABLED_CONFLICT_SERVICES} travelmate(trm_vpn=0)"
                fi
                if [ -n "$DISABLED_CONFLICT_SERVICES" ]; then
                    echo "  ⚠️  Notice: Disabled competing routing service(s):${DISABLED_CONFLICT_SERVICES} (saved to Install Receipt)."
                fi
            fi
        fi
    fi
fi

# Initialize default configuration if not already present
[ -z "${PROVIDER_CONFIGURED:-}" ] && PROVIDER_CONFIGURED=$(get_config_value "PROVIDER_CONFIGURED" "")
[ -z "${AUTO_CONNECT:-}" ] && AUTO_CONNECT=$(get_config_value "AUTO_CONNECT" "")
AUTO_CONNECT="${AUTO_CONNECT:-1}"
[ -z "${CLOCK_SYNC_MODE:-}" ] && CLOCK_SYNC_MODE=$(get_config_value "CLOCK_SYNC_MODE" "")
set_config_value "PROVIDER" "$PROVIDER"
set_config_value "PROVIDER_CONFIGURED" "${PROVIDER_CONFIGURED:-0}"
set_config_value "AUTO_CONNECT" "${AUTO_CONNECT:-1}"
set_config_value "CLOCK_SYNC_MODE" "${CLOCK_SYNC_MODE:-auto_https}"
set_config_value "USE_RECOMMENDED" "${USE_RECOMMENDED:-1}"
set_config_value "MTU" "${MTU:-1350}"

# Query provider default DNS
DEF_DNS="1.1.1.1 1.0.0.1"
p_script="${INSTALL_DIR}/helpers/providers/${PROVIDER:-nordvpn}.sh"
if [ -n "$PROVIDER" ] && [ -f "$p_script" ]; then
    prov_dns=$(sh "$p_script" get_default_dns 2>/dev/null)
    [ -n "$prov_dns" ] && DEF_DNS="$prov_dns"
fi
set_config_value "DNS" "${DNS:-$DEF_DNS}"
set_config_value "KILL_SWITCH" "${KILL_SWITCH:-1}"
set_config_value "AUTO_UPDATE" "${AUTO_UPDATE:-0}"

# ==============================================================================
# 2. Tunnel Interface Setup & Migration Wizard (for WireGuard®)
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  TUNNEL INTERFACE CONFIGURATION          "
echo "------------------------------------------"

INTERFACE_ACTION_TAKEN=""

migrate_to_wgopilot() {
    local old_iface="$1"
    echo "🔄 Migrating '${old_iface}' to standardized 'wgopilot' interface..."

    [ -f "${INSTALL_DIR}/helpers/backup_manager.sh" ] && sh "${INSTALL_DIR}/helpers/backup_manager.sh" --auto-backup

    local pk=$(uci -q get network.${old_iface}.private_key)
    local addr=$(uci -q get network.${old_iface}.addresses)
    local norm_addr=$(normalize_ipv4_cidr_list "$addr")
    [ -z "$norm_addr" ] && norm_addr="10.5.0.2/16"
    local mtu=$(uci -q get network.${old_iface}.mtu)
    local metric=$(uci -q get network.${old_iface}.metric)
    local ep_host=$(uci -q get network.${old_iface}.endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@wireguard_${old_iface}[0].endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@amneziawg_${old_iface}[0].endpoint_host)
    local ep_port=$(uci -q get network.${old_iface}.endpoint_port)
    [ -z "$ep_port" ] && ep_port=$(uci -q get network.@wireguard_${old_iface}[0].endpoint_port)
    [ -z "$ep_port" ] && ep_port=$(uci -q get network.@amneziawg_${old_iface}[0].endpoint_port)
    local pubkey=$(uci -q get network.${old_iface}.public_key)
    [ -z "$pubkey" ] && pubkey=$(uci -q get network.@wireguard_${old_iface}[0].public_key)
    [ -z "$pubkey" ] && pubkey=$(uci -q get network.@amneziawg_${old_iface}[0].public_key)
    local dns=$(normalize_dns_list "$(uci -q get network.${old_iface}.dns)")
    local psk=$(uci -q get network.@wireguard_${old_iface}[0].preshared_key)
    [ -z "$psk" ] && psk=$(uci -q get network.@amneziawg_${old_iface}[0].preshared_key)

    uci -q delete network.wgopilot
    uci set network.wgopilot=interface
    uci set network.wgopilot.proto='wireguard'
    if [ -n "$pk" ]; then
        uci set network.wgopilot.private_key="$pk"
        vault_store_secret "${PROVIDER:-nordvpn}" "$pk"
        unset -v pk
    fi
    uci set network.wgopilot.addresses="${norm_addr}"
    uci set network.wgopilot.mtu="${mtu:-1350}"
    uci set network.wgopilot.metric="${metric:-5}"
    uci set network.wgopilot.ipv6='0'
    [ -n "$ep_host" ] && uci set network.wgopilot.endpoint_host="$ep_host"
    [ -n "$ep_port" ] && uci set network.wgopilot.endpoint_port="$ep_port"
    [ -n "$pubkey" ] && uci set network.wgopilot.public_key="$pubkey"
    [ -n "$dns" ] && uci set network.wgopilot.dns="$dns"

    uci -q delete network.@wireguard_wgopilot[0]
    local p_id=$(uci add network wireguard_wgopilot)
    [ -n "$pubkey" ] && uci set network.${p_id}.public_key="$pubkey"
    if [ -n "$psk" ]; then
        uci set network.${p_id}.preshared_key="$psk"
        unset -v psk
    fi
    [ -n "$ep_host" ] && uci set network.${p_id}.endpoint_host="$ep_host"
    uci set network.${p_id}.endpoint_port="${ep_port:-51820}"
    uci set network.${p_id}.allowed_ips='0.0.0.0/1 128.0.0.0/1'
    uci set network.${p_id}.route_allowed_ips='1'
    uci set network.${p_id}.persistent_keepalive='25'

    if [ "$old_iface" != "wgopilot" ]; then
        uci -q delete network.${old_iface}
        uci -q delete network.@wireguard_${old_iface}[0]
        uci -q delete network.@amneziawg_${old_iface}[0]
    fi
    uci commit network

    ensure_vpn_firewall_zone "wgopilot"

    set_config_value "INTERFACE" "wgopilot"
    INTERFACE_ACTION_TAKEN="Migrated '${old_iface}' to 'wgopilot'"
    echo "✓ Interface migrated to 'wgopilot' and firewall updated."
}

reset_fresh_slate() {
    echo "🧹 Initializing clean 'wgopilot' interface..."
    [ -f "${INSTALL_DIR}/helpers/backup_manager.sh" ] && sh "${INSTALL_DIR}/helpers/backup_manager.sh" --auto-backup

    # Clean only wgopilot interface and its peer (zero-clobber of any user wireguard tunnels)
    uci -q delete network.wgopilot
    uci -q delete network.@wireguard_wgopilot[0]
    uci -q delete network.@amneziawg_wgopilot[0]

    # Create fresh wgopilot interface (initially disabled until user connects)
    uci set network.wgopilot=interface
    uci set network.wgopilot.proto='wireguard'
    uci set network.wgopilot.addresses='10.5.0.2/16'
    uci set network.wgopilot.mtu='1350'
    uci set network.wgopilot.metric='5'
    uci set network.wgopilot.ipv6='0'
    uci set network.wgopilot.disabled='1'
    local p_id=$(uci add network wireguard_wgopilot)
    uci set network.${p_id}.allowed_ips='0.0.0.0/1 128.0.0.0/1'
    uci set network.${p_id}.route_allowed_ips='1'
    uci set network.${p_id}.persistent_keepalive='25'
    uci commit network

    # Rebuild clean VPN zone and forwarding (leave lan->wan open until first VPN connection so fresh install never blocks internet)
    ensure_vpn_firewall_zone "wgopilot"
    if [ "$(get_killswitch_status 2>/dev/null)" = "1" ]; then
        set_killswitch_state 0 1 >/dev/null 2>&1 || true
    fi

    set_config_value "INTERFACE" "wgopilot"
    INTERFACE_ACTION_TAKEN="Created clean 'wgopilot' interface & firewall zone"
    echo "✓ Clean slate 'wgopilot' interface & firewall zone created."
}

DETECTED_IFACE=""
if [ -n "${CFG_INTERFACE:-}" ] && uci -q get "network.${CFG_INTERFACE}" >/dev/null 2>&1; then
    DETECTED_IFACE="$CFG_INTERFACE"
elif uci -q get network.wgopilot >/dev/null 2>&1; then
    DETECTED_IFACE="wgopilot"
else
    DETECTED_IFACE=$(uci show network 2>/dev/null | grep -E "\.proto='(wireguard|amneziawg)'" | cut -d'.' -f2 | grep -v '^wgserver$' | head -n1)
fi

if [ -n "$DETECTED_IFACE" ]; then
    echo "Detected Existing Interface: ${DETECTED_IFACE}"
    if [ "$SETUP_MODE" = "express" ]; then
        if [ "$DETECTED_IFACE" = "wgopilot" ] || { [ -n "${CFG_INTERFACE:-}" ] && [ "$DETECTED_IFACE" = "$CFG_INTERFACE" ]; }; then
            ensure_vpn_firewall_zone "$DETECTED_IFACE"
            set_config_value "INTERFACE" "$DETECTED_IFACE"
            INTERFACE_ACTION_TAKEN="Preserved existing '${DETECTED_IFACE}' interface"
            echo "✓ Preserving and managing existing '${DETECTED_IFACE}' interface."
        else
            echo "ℹ️ Preserving third-party interface '${DETECTED_IFACE}' untouched."
            reset_fresh_slate
            INTERFACE_ACTION_TAKEN="Created dedicated 'wgopilot' (preserved '${DETECTED_IFACE}')"
        fi
    else
        while true; do
            if [ "$DETECTED_IFACE" = "wgopilot" ] || { [ -n "${CFG_INTERFACE:-}" ] && [ "$DETECTED_IFACE" = "$CFG_INTERFACE" ]; }; then
                echo "Configure VPN interface (WireGuard®):"
                echo "  1) 🛡️ Keep & Manage '${DETECTED_IFACE}' (Default)"
                echo "  2) 🔄 Reset / Fresh Clean Slate"
                echo "------------------------------------------"
                printf "Selection [1-2, ?, def: 1]: "
                read WIZ_CHOICE
                WIZ_CHOICE=$(echo "$WIZ_CHOICE" | tr -d '\r ' | awk '{print $1}')
                case "$WIZ_CHOICE" in
                    \?|help|h)
                        doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "setup"
                        continue
                        ;;
                    2)
                        reset_fresh_slate
                        break
                        ;;
                    1|""|*)
                        ensure_vpn_firewall_zone "$DETECTED_IFACE"
                        set_config_value "INTERFACE" "$DETECTED_IFACE"
                        INTERFACE_ACTION_TAKEN="Preserved existing '${DETECTED_IFACE}' interface"
                        echo "✓ Managing existing '${DETECTED_IFACE}'."
                        break
                        ;;
                esac
            else
                echo "Third-party WireGuard® interface detected (${DETECTED_IFACE})."
                echo "Configure VPN interface:"
                echo "  1) 🛡️ Create dedicated 'wgopilot' interface"
                echo "     (Recommended - keeps '${DETECTED_IFACE}' safe)"
                echo "  2) 🧹 Standardize '${DETECTED_IFACE}' to 'wgopilot'"
                echo "     (Migrate existing settings)"
                echo "  3) ⚙️  Manage '${DETECTED_IFACE}' directly"
                echo "------------------------------------------"
                printf "Selection [1-3, ?, def: 1]: "
                read WIZ_CHOICE
                WIZ_CHOICE=$(echo "$WIZ_CHOICE" | tr -d '\r ' | awk '{print $1}')
                case "$WIZ_CHOICE" in
                    \?|help|h)
                        doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "setup"
                        continue
                        ;;
                    2)
                        migrate_to_wgopilot "$DETECTED_IFACE"
                        break
                        ;;
                    3)
                        set_config_value "INTERFACE" "$DETECTED_IFACE"
                        INTERFACE_ACTION_TAKEN="Managing existing '${DETECTED_IFACE}' directly"
                        echo "✓ Managing existing '${DETECTED_IFACE}'."
                        break
                        ;;
                    1|""|*)
                        reset_fresh_slate
                        INTERFACE_ACTION_TAKEN="Created dedicated 'wgopilot' (preserved '${DETECTED_IFACE}')"
                        break
                        ;;
                esac
            fi
        done
    fi
else
    echo "Creating standardized 'wgopilot' interface & firewall zone..."
    reset_fresh_slate
fi

# Custom mode optional: Import existing .conf files
if [ "$SETUP_MODE" = "custom" ] && [ -f "${INSTALL_DIR}/helpers/import_wizard.sh" ]; then
    echo ""
    if confirm_prompt "Import external .conf files now?" "n" "setup"; then
        sh "${INSTALL_DIR}/helpers/import_wizard.sh"
        if [ -f "${INSTALL_DIR}/helpers/config_picker.sh" ]; then
            sh "${INSTALL_DIR}/helpers/config_picker.sh" --provision
        fi
    fi
fi

# ==============================================================================
# 3. Configure procd System Service (/etc/init.d/wgopilot)
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  SYSTEM SERVICE & BOOT CONFIGURATION     "
echo "------------------------------------------"

install_init_service() {
    local src="${HELPER_INIT:-${INSTALL_DIR}/helpers/init_wgopilot.sh}"
    local dest="${PATH_INIT_SERVICE:-${SYS_ROOT}/etc/init.d/wgopilot}"
    if [ -f "$src" ]; then
        mkdir -p "$(dirname "$dest")" 2>/dev/null
        cp "$src" "$dest"
        chmod 755 "$dest"
        [ -z "$SYS_ROOT" ] && "$dest" enable >/dev/null 2>&1
        echo "  [+] Installed & enabled ${dest} service."
        sed -i '/\/wgopilot\//d' "${SYS_ROOT}/etc/rc.local" 2>/dev/null
    fi
}

# Always install and enable procd service automatically
install_init_service

if [ "$SETUP_MODE" = "custom" ]; then
    if confirm_prompt "Auto-connect VPN on router boot?" "n" "setup"; then
        AUTO_CONNECT="1"
        set_config_value "AUTO_CONNECT" "1"
        echo "  ✓ Tunnel will auto-connect on boot."
    else
        AUTO_CONNECT="0"
        set_config_value "AUTO_CONNECT" "0"
        echo "  ✓ Auto-connect disabled (manual control)."
    fi
else
    AUTO_CONNECT="${AUTO_CONNECT:-1}"
    set_config_value "AUTO_CONNECT" "${AUTO_CONNECT:-1}"
    echo "  [+] Boot Auto-Connect: ${AUTO_CONNECT:-1} (configurable in Web Cockpit / CLI)"
fi

# ==============================================================================
# 4. Configure Autopilot (Watchdog) & Cron Jobs (All Providers Including Custom)
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  AUTOPILOT WATCHDOG & UPDATE SCHEDULES   "
echo "------------------------------------------"

EXISTING_WATCHDOGS=""
if [ -f "${SYS_ROOT}/etc/crontabs/root" ]; then
    EXISTING_WATCHDOGS=$(grep -E "(watchdog|keepalive|ping_check|check_conn)" "${SYS_ROOT}/etc/crontabs/root" 2>/dev/null | grep -v "wgopilot" | grep -v '^[[:space:]]*#')
fi
if [ -n "$EXISTING_WATCHDOGS" ]; then
    echo "ℹ️ Existing user watchdog in crontab preserved untouched:"
    echo "$EXISTING_WATCHDOGS" | while read -r line; do
        echo "   • $(echo "$line" | awk '{print $NF}')"
    done
fi

ENABLE_AUTOPILOT=1
if [ "$SETUP_MODE" = "custom" ]; then
    if ! confirm_prompt "Enable Autopilot self-healing watchdog in crontab (every 5m)?" "y" "setup"; then
        ENABLE_AUTOPILOT=0
    fi
fi

if [ "$ENABLE_AUTOPILOT" -eq 1 ]; then
    remove_cron_job "wgopilot.*watchdog.sh"
    set_cron_job "autopilot.sh" "*/5 * * * * ${INSTALL_DIR}/helpers/autopilot.sh --silent"
    echo "  [+] Autopilot watchdog enabled in crontab (every 5m, supports Provider API & Custom .conf/.ovpn)."
    if [ "$SETUP_MODE" = "custom" ] && is_provider_automated "$PROVIDER"; then
        if confirm_prompt "Enable 80% load-based server failover?" "y" "setup"; then
            set_config_value "LOAD_THRESHOLD" "80"
        else
            set_config_value "LOAD_THRESHOLD" "0"
        fi
    else
        set_config_value "LOAD_THRESHOLD" "${LOAD_THRESHOLD:-80}"
    fi
else
    echo "  ⏩ Autopilot cron job skipped."
fi

if [ "$SETUP_MODE" = "custom" ]; then
    if confirm_prompt "Enable automatic background software updates?" "n" "setup"; then
        set_config_value "AUTO_UPDATE" "1"
        [ -f "${INSTALL_DIR}/helpers/update_manager.sh" ] && sh "${INSTALL_DIR}/helpers/update_manager.sh" --set-mode auto >/dev/null 2>&1
        echo "  ✓ Automatic software updates enabled (daily at 04:15 AM)."
    else
        set_config_value "AUTO_UPDATE" "0"
        [ -f "${INSTALL_DIR}/helpers/update_manager.sh" ] && sh "${INSTALL_DIR}/helpers/update_manager.sh" --set-mode manual >/dev/null 2>&1
        echo "  ✓ Manual update mode selected (notify & 1-click install)."
    fi
else
    if [ "${AUTO_UPDATE:-0}" = "1" ]; then
        set_config_value "AUTO_UPDATE" "1"
        [ -f "${INSTALL_DIR}/helpers/update_manager.sh" ] && sh "${INSTALL_DIR}/helpers/update_manager.sh" --set-mode auto >/dev/null 2>&1
        echo "  [+] Software Updates: Automatic background updates enabled (daily at 04:15 AM)"
    else
        set_config_value "AUTO_UPDATE" "0"
        [ -f "${INSTALL_DIR}/helpers/update_manager.sh" ] && sh "${INSTALL_DIR}/helpers/update_manager.sh" --set-mode manual >/dev/null 2>&1
        echo "  [+] Software Updates: Manual notify & 1-click install (default)"
    fi
fi

# ==============================================================================
# 5. Hotplug Routing & Firewall Reload Hook Setup (Always Installed)
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  HOTPLUG ROUTING & FIREWALL HOOKS        "
echo "------------------------------------------"
HOTPLUG_DEST="${SYS_ROOT}/etc/hotplug.d/iface/99-wgopilot"
HOTPLUG_SRC="${INSTALL_DIR}/helpers/hotplug_wgopilot.sh"

# Scan for competing VPN hotplug scripts in /etc/hotplug.d/iface/ and archive safely
ARCHIVED_HOTPLUGS=""
if [ -d "${SYS_ROOT}/etc/hotplug.d/iface" ]; then
    for f in "${SYS_ROOT}/etc/hotplug.d/iface/"*; do
        [ -f "$f" ] || continue
        [ "$f" = "$HOTPLUG_DEST" ] && continue
        case "$f" in
            *.bak) continue ;;
        esac
        if grep -qE "(wireguard|proto='wireguard'|default.*metric|nordvpn|surfshark|mullvad)" "$f" 2>/dev/null; then
            h_base=$(basename "$f")
            mv "$f" "${f}.bak" 2>/dev/null
            ARCHIVED_HOTPLUGS="${ARCHIVED_HOTPLUGS} ${h_base}"
            echo "  [!] Archived competing hotplug script: ${SYS_ROOT}/etc/hotplug.d/iface/${h_base} -> ${h_base}.bak (auto-restored on uninstall)"
        fi
    done
fi

install_hotplug() {
    mkdir -p "${SYS_ROOT}/etc/hotplug.d/iface"
    cp "$HOTPLUG_SRC" "$HOTPLUG_DEST"
    chmod 755 "$HOTPLUG_DEST"
    chmod 755 "${INSTALL_DIR}/helpers/fw_reload_hook.sh" 2>/dev/null
    uci set firewall.wgopilot_fw_hook="include" 2>/dev/null
    uci set firewall.wgopilot_fw_hook.type="script" 2>/dev/null
    uci set firewall.wgopilot_fw_hook.path="${INSTALL_DIR}/helpers/fw_reload_hook.sh" 2>/dev/null
    uci set firewall.wgopilot_fw_hook.fw4_compatible="1" 2>/dev/null
    uci commit firewall 2>/dev/null
    mkdir -p "${SYS_ROOT}/etc/hotplug.d/firewall"
    cat << 'EOF' > "${SYS_ROOT}/etc/hotplug.d/firewall/99-wgopilot"
#!/bin/sh
case "${ACTION:-reload}" in
    start|reload|restart) ;;
    *) exit 0 ;;
esac
[ "$(uci -q get firewall.wgopilot_fw_hook.fw4_compatible 2>/dev/null)" = "1" ] && { command -v fw4 >/dev/null 2>&1 || [ -x /sbin/fw4 ]; } && exit 0
INSTALL_DIR="/usr/share/wgopilot"
if [ -f /etc/wgopilot.conf ]; then
    _cr=$(printf '\r')
    while IFS= read -r _line || [ -n "$_line" ]; do
        case "$_line" in
            INSTALL_DIR=*)
                _v="${_line#*=}"
                _v="${_v%"$_cr"}"
                _v="${_v#\"}"; _v="${_v%\"}"
                _v="${_v#\'}"; _v="${_v%\'}"
                [ -n "$_v" ] && [ -d "$_v" ] && INSTALL_DIR="$_v"
                ;;
        esac
    done < /etc/wgopilot.conf
fi
[ -x "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ] && sh "${INSTALL_DIR}/helpers/fw_reload_hook.sh" >/dev/null 2>&1 &
EOF
    chmod 755 "${SYS_ROOT}/etc/hotplug.d/firewall/99-wgopilot" 2>/dev/null
    echo "  [+] Installed interface hotplug ($HOTPLUG_DEST) & firewall reload hook (${SYS_ROOT}/etc/hotplug.d/firewall/99-wgopilot)"
}

install_hotplug

# ==============================================================================
# 6. Background Cache & Final Persistence
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  FINALIZING SYSTEM PROVISIONING...       "
echo "------------------------------------------"

if is_provider_automated "$PROVIDER"; then
    set_cron_job "build_cache.sh" "0 3 * * * ${INSTALL_DIR}/helpers/build_cache.sh >/dev/null 2>&1"
    echo "  [+] Added daily server cache refresh at 03:00 AM."
    set_cron_job "sync_airports.sh" "0 4 1 * * ${INSTALL_DIR}/helpers/sync_airports.sh >/dev/null 2>&1"
    echo "  [+] Added monthly airport code sync at 04:00 AM (1st of month)."
else
    echo "  ℹ️ Custom profile mode active: Skipping provider API cache cron schedule."
fi

ALIAS_FILE="${INSTALL_DIR}/helpers/aliases.txt"
[ ! -f "$ALIAS_FILE" ] && [ -f "${INSTALL_DIR}/aliases.txt" ] && ALIAS_FILE="${INSTALL_DIR}/aliases.txt"
[ ! -f "$ALIAS_FILE" ] && [ -f "/etc/wgopilot/aliases.txt" ] && ALIAS_FILE="/etc/wgopilot/aliases.txt"
if [ ! -f "$ALIAS_FILE" ]; then
    ALIAS_FILE="${INSTALL_DIR}/helpers/aliases.txt"
    cat << 'ALIAS_EOF' > "$ALIAS_FILE"
clt=charlotte:US
mia=miami:US
atl=atlanta:US
lax=los-angeles:US
sfo=san-francisco:US
ord=chicago:US
dfw=dallas:US
nyc=new-york:US
sea=seattle:US
phx=phoenix:US
den=denver:US
bos=boston:US
lhr=london:GB
cdg=paris:FR
yyz=toronto:CA
taipei=taipei:TW
ALIAS_EOF
    echo "  [+] Default airport aliases created at $ALIAS_FILE"
fi

chmod 755 "${INSTALL_DIR}/wgopilot" "${INSTALL_DIR}/setup.sh" "${INSTALL_DIR}/uninstall.sh" "${INSTALL_DIR}/bin/"* "${INSTALL_DIR}/helpers/"*.sh "${INSTALL_DIR}/helpers/lib/"*.sh "${INSTALL_DIR}/helpers/providers/"*.sh 2>/dev/null
chmod 644 "${INSTALL_DIR}/helpers/help/"*.txt "${INSTALL_DIR}/helpers/aliases.txt" "${INSTALL_DIR}/VERSION" 2>/dev/null
mkdir -p "${SYS_ROOT}/usr/bin" 2>/dev/null
ln -sf "${INSTALL_DIR}/wgopilot" "${SYS_ROOT}/usr/bin/wgopilot"
echo "  [+] Created global CLI symlink: ${SYS_ROOT}/usr/bin/wgopilot"

# ==============================================================================
# 7. Web Cockpit & LuCI RPC Integration
# ==============================================================================
echo ""
echo "------------------------------------------"
echo "  INSTALLING WEB COCKPIT & LUCI HOOKS     "
echo "------------------------------------------"

# 1. Install Web Cockpit static assets to /www/wgopilot/
if [ -d "${SOURCE_DIR}/web" ]; then
    mkdir -p "${SYS_ROOT}/www/wgopilot"
    cp -r "${SOURCE_DIR}/web/"* "${SYS_ROOT}/www/wgopilot/"
    echo "  [+] Web Cockpit installed to ${SYS_ROOT}/www/wgopilot"
elif [ -d "${INSTALL_DIR}/web" ] && [ ! -L "${INSTALL_DIR}/web" ]; then
    mkdir -p "${SYS_ROOT}/www/wgopilot"
    cp -r "${INSTALL_DIR}/web/"* "${SYS_ROOT}/www/wgopilot/"
    echo "  [+] Web Cockpit installed to ${SYS_ROOT}/www/wgopilot"
fi
if [ "$INSTALL_DIR" = "${SYS_ROOT}/usr/share/wgopilot" ] && [ -d "${SYS_ROOT}/www/wgopilot" ]; then
    rm -rf "${INSTALL_DIR}/web" 2>/dev/null
    ln -sf "${SYS_ROOT}/www/wgopilot" "${INSTALL_DIR}/web" 2>/dev/null
fi

setup_compress_web_assets() {
    local wdir="${1:-${SYS_ROOT}/www/wgopilot}"
    [ -d "$wdir" ] || return 0
    rm -f "${wdir}/img/wgopilot-crest.png" 2>/dev/null
    local _wgo_ver
    _wgo_ver=$(tr -d '\r\n ' < "${INSTALL_DIR}/VERSION" 2>/dev/null)
    [ -z "$_wgo_ver" ] && _wgo_ver=$(tr -d '\r\n ' < "${SOURCE_DIR}/VERSION" 2>/dev/null)
    _wgo_ver=$(printf '%s' "$_wgo_ver" | tr -cd '0-9A-Za-z._-')
    [ -z "$_wgo_ver" ] && _wgo_ver="1.0.0"
    if command -v stamp_web_assets >/dev/null 2>&1; then
        stamp_web_assets "$wdir" "$_wgo_ver"
    elif [ -f "${wdir}/index.html" ]; then
        sed -i "s|css/cockpit\.css?v=[^\"']*|css/cockpit.css?v=${_wgo_ver}|g; s|js/app\.js?v=[^\"']*|js/app.js?v=${_wgo_ver}|g" "${wdir}/index.html" 2>/dev/null || true
        if [ -d "${wdir}/js" ]; then
            for _jsf in "${wdir}/js/"*.js; do
                [ -f "$_jsf" ] || continue
                [ "$(basename "$_jsf")" = "docs.js" ] && continue
                sed -i -E "s|(from[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import\(['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"]\))|\1?v=${_wgo_ver}\3|g" "$_jsf" 2>/dev/null || true
            done
        fi
    fi
    chmod 755 "$wdir" "${wdir}/js" "${wdir}/css" "${wdir}/img" 2>/dev/null
    chmod 644 "${wdir}/index.html" "${wdir}/js/"* "${wdir}/css/"* "${wdir}/img/"* 2>/dev/null
    local _is_nginx=0
    [ -z "$SYS_ROOT" ] && [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1 && _is_nginx=1
    if [ "$_is_nginx" -eq 1 ] && command -v gzip >/dev/null 2>&1; then
        local _wf _ok_all=1 _has_src=0
        for _wf in "${wdir}/js/"*.js "${wdir}/css/"*.css; do
            [ -f "$_wf" ] || continue
            _has_src=1
            if gzip -9 -k -f "$_wf" 2>/dev/null && [ -s "${_wf}.gz" ]; then
                chmod 644 "${_wf}.gz" 2>/dev/null
            else
                _ok_all=0
            fi
        done
        if [ -f "${wdir}/index.html" ]; then
            gzip -9 -k -f "${wdir}/index.html" 2>/dev/null && chmod 644 "${wdir}/index.html.gz" 2>/dev/null
        fi
        # Only delete raw files if nginx with gzip_static is explicitly detected AND --gzip-only is passed.
        if [ "$_has_src" -eq 1 ] && [ "$_ok_all" -eq 1 ] && [ "${GZIP_ONLY:-0}" = "1" ] && grep -rq "gzip_static" /etc/nginx/ 2>/dev/null; then
            for _wf in "${wdir}/js/"*.js "${wdir}/css/"*.css; do
                [ -f "$_wf" ] && [ -s "${_wf}.gz" ] && rm -f "$_wf" 2>/dev/null
            done
            echo "  [+] nginx gzip_static + --gzip-only: kept .gz web assets (~1.9 MB saved)"
        fi
    else
        # uhttpd serves raw .js/.css natively; remove stale .gz siblings to recover ~607.6 KB of overlay flash.
        rm -f "${wdir}/index.html.gz" "${wdir}/js/"*.gz "${wdir}/css/"*.gz 2>/dev/null
    fi
}

# 2. Install rpcd ucode backend (and legacy POSIX shell fallback if ucode.so is absent)
RPCD_BACKEND_USED="${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot"
if [ -f "${SOURCE_DIR}/rpcd/ucode/wgopilot" ]; then
    mkdir -p "${SYS_ROOT}/usr/share/rpcd/ucode"
    cp "${SOURCE_DIR}/rpcd/ucode/wgopilot" "${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot"
    chmod 644 "${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot" 2>/dev/null
    echo "  [+] rpcd ucode plugin installed to ${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot"
elif [ -f "${INSTALL_DIR}/rpcd/ucode/wgopilot" ]; then
    mkdir -p "${SYS_ROOT}/usr/share/rpcd/ucode"
    cp "${INSTALL_DIR}/rpcd/ucode/wgopilot" "${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot"
    chmod 644 "${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot" 2>/dev/null
    echo "  [+] rpcd ucode plugin installed to ${SYS_ROOT}/usr/share/rpcd/ucode/wgopilot"
fi

if [ ! -f "${SYS_ROOT}/usr/lib/rpcd/ucode.so" ] && { [ -n "$SYS_ROOT" ] || [ ! -f /usr/lib/rpcd/ucode.so ]; }; then
    if [ -f "${SOURCE_DIR}/rpcd/wgopilot.sh" ]; then
        mkdir -p "${SYS_ROOT}/usr/libexec/rpcd"
        cp "${SOURCE_DIR}/rpcd/wgopilot.sh" "${SYS_ROOT}/usr/libexec/rpcd/wgopilot"
        chmod 755 "${SYS_ROOT}/usr/libexec/rpcd/wgopilot"
        RPCD_BACKEND_USED="${SYS_ROOT}/usr/libexec/rpcd/wgopilot (POSIX shell bridge)"
        echo "  [+] Installed POSIX shell rpcd fallback to ${SYS_ROOT}/usr/libexec/rpcd/wgopilot (OpenWrt 21.02 mode)"
    elif [ -f "${INSTALL_DIR}/rpcd/wgopilot.sh" ]; then
        mkdir -p "${SYS_ROOT}/usr/libexec/rpcd"
        cp "${INSTALL_DIR}/rpcd/wgopilot.sh" "${SYS_ROOT}/usr/libexec/rpcd/wgopilot"
        chmod 755 "${SYS_ROOT}/usr/libexec/rpcd/wgopilot"
        RPCD_BACKEND_USED="${SYS_ROOT}/usr/libexec/rpcd/wgopilot (POSIX shell bridge)"
        echo "  [+] Installed POSIX shell rpcd fallback to ${SYS_ROOT}/usr/libexec/rpcd/wgopilot (OpenWrt 21.02 mode)"
    fi
else
    rm -f "${SYS_ROOT}/usr/libexec/rpcd/wgopilot" 2>/dev/null
    rm -f "${INSTALL_DIR}/rpcd/wgopilot.sh" 2>/dev/null
fi

# 3. Install rpcd ACL permissions
if [ -f "${SOURCE_DIR}/rpcd/luci-app-wgopilot.json" ]; then
    mkdir -p "${SYS_ROOT}/usr/share/rpcd/acl.d"
    cp "${SOURCE_DIR}/rpcd/luci-app-wgopilot.json" "${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json"
    chmod 644 "${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json" 2>/dev/null
    echo "  [+] rpcd ACL permissions installed to ${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json"
elif [ -f "${INSTALL_DIR}/rpcd/luci-app-wgopilot.json" ]; then
    mkdir -p "${SYS_ROOT}/usr/share/rpcd/acl.d"
    cp "${INSTALL_DIR}/rpcd/luci-app-wgopilot.json" "${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json"
    chmod 644 "${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json" 2>/dev/null
    echo "  [+] rpcd ACL permissions installed to ${SYS_ROOT}/usr/share/rpcd/acl.d/luci-app-wgopilot.json"
fi

# 4. Install LuCI Top Navigation Menu Hook & Direct Controller / View
mkdir -p "${SYS_ROOT}/usr/share/luci/menu.d"
if [ -d "${SYS_ROOT}/usr/share/ucode/luci" ] || { [ -z "$SYS_ROOT" ] && [ -d /usr/share/ucode/luci ]; }; then
    if [ -f "${SOURCE_DIR}/luci/luci-app-wgopilot.json" ]; then
        cp "${SOURCE_DIR}/luci/luci-app-wgopilot.json" "${SYS_ROOT}/usr/share/luci/menu.d/luci-app-wgopilot.json"
        echo "  [+] LuCI top navigation menu hook installed"
    elif [ -f "${INSTALL_DIR}/luci/luci-app-wgopilot.json" ]; then
        cp "${INSTALL_DIR}/luci/luci-app-wgopilot.json" "${SYS_ROOT}/usr/share/luci/menu.d/luci-app-wgopilot.json"
        echo "  [+] LuCI top navigation menu hook installed"
    fi
    if [ -f "${SOURCE_DIR}/luci/controller/admin/wgopilot.uc" ]; then
        mkdir -p "${SYS_ROOT}/usr/share/ucode/luci/controller/admin"
        cp "${SOURCE_DIR}/luci/controller/admin/wgopilot.uc" "${SYS_ROOT}/usr/share/ucode/luci/controller/admin/wgopilot.uc"
        echo "  [+] LuCI direct controller installed"
    elif [ -f "${INSTALL_DIR}/luci/controller/admin/wgopilot.uc" ]; then
        mkdir -p "${SYS_ROOT}/usr/share/ucode/luci/controller/admin"
        cp "${INSTALL_DIR}/luci/controller/admin/wgopilot.uc" "${SYS_ROOT}/usr/share/ucode/luci/controller/admin/wgopilot.uc"
        echo "  [+] LuCI direct controller installed"
    fi
else
    cat << 'LUCI_VIEW_EOF' > "${SYS_ROOT}/usr/share/luci/menu.d/luci-app-wgopilot.json"
{
	"admin/wgopilot": {
		"title": "WGOPilot",
		"order": 45,
		"action": {
			"type": "view",
			"path": "wgopilot"
		},
		"depends": {
			"acl": [ "luci-app-wgopilot" ]
		}
	}
}
LUCI_VIEW_EOF
    echo "  [+] LuCI menu hook installed in legacy JS view mode (OpenWrt 21.02/22.03)"
    if [ -d "${SYS_ROOT}/usr/lib/lua/luci/controller" ]; then
        if [ -f "${SOURCE_DIR}/luci/controller/wgopilot.lua" ]; then
            cp "${SOURCE_DIR}/luci/controller/wgopilot.lua" "${SYS_ROOT}/usr/lib/lua/luci/controller/wgopilot.lua"
            chmod 644 "${SYS_ROOT}/usr/lib/lua/luci/controller/wgopilot.lua" 2>/dev/null
            echo "  [+] Legacy Lua LuCI SSO return controller installed (OpenWrt 21.02/22.03)"
        elif [ -f "${INSTALL_DIR}/luci/controller/wgopilot.lua" ]; then
            cp "${INSTALL_DIR}/luci/controller/wgopilot.lua" "${SYS_ROOT}/usr/lib/lua/luci/controller/wgopilot.lua"
            chmod 644 "${SYS_ROOT}/usr/lib/lua/luci/controller/wgopilot.lua" 2>/dev/null
            echo "  [+] Legacy Lua LuCI SSO return controller installed (OpenWrt 21.02/22.03)"
        fi
    fi
fi

if [ -f "${SOURCE_DIR}/luci/wgopilot.js" ]; then
    mkdir -p "${SYS_ROOT}/www/luci-static/resources/view"
    rm -f "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js.gz" 2>/dev/null
    cp "${SOURCE_DIR}/luci/wgopilot.js" "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js"
    echo "  [+] LuCI view redirector installed"
elif [ -f "${INSTALL_DIR}/luci/wgopilot.js" ]; then
    mkdir -p "${SYS_ROOT}/www/luci-static/resources/view"
    rm -f "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js.gz" 2>/dev/null
    cp "${INSTALL_DIR}/luci/wgopilot.js" "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js"
    echo "  [+] LuCI view redirector installed"
fi

if [ -f "${SOURCE_DIR}/luci/preload/wgopilot.js" ]; then
    mkdir -p "${SYS_ROOT}/www/luci-static/resources/preload"
    rm -f "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js.gz" 2>/dev/null
    cp "${SOURCE_DIR}/luci/preload/wgopilot.js" "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js"
    echo "  [+] LuCI SVG airplane menu icon preload installed"
elif [ -f "${INSTALL_DIR}/luci/preload/wgopilot.js" ]; then
    mkdir -p "${SYS_ROOT}/www/luci-static/resources/preload"
    rm -f "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js.gz" 2>/dev/null
    cp "${INSTALL_DIR}/luci/preload/wgopilot.js" "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js"
    echo "  [+] LuCI SVG airplane menu icon preload installed"
fi

rm -f "${SYS_ROOT}/www/luci-static/resources/wgopilot-menu-icon.js" 2>/dev/null
if [ -z "$SYS_ROOT" ]; then
    for _ut_hdr in /usr/share/ucode/luci/template/themes/*/header.ut; do
        if [ -f "$_ut_hdr" ] && grep -qE "WGOPILOT-LUCI-ICON|wgopilot-menu-icon\.js" "$_ut_hdr" 2>/dev/null; then
            sed -i '/WGOPILOT-LUCI-ICON/d; /wgopilot-menu-icon\.js/d' "$_ut_hdr" 2>/dev/null
        fi
    done
    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
fi

# Install static Flight Recorder shell hook once (no-op unless /tmp/wgopilot_debug.active exists)
mkdir -p "${SYS_ROOT}/etc/profile.d" 2>/dev/null
cat << 'DBG_HOOK_EOF' > "${SYS_ROOT}/etc/profile.d/99-wgopilot-debug.sh"
if [ -f "/tmp/wgopilot_debug.active" ] && [ -t 1 ]; then
    echo "=========================================="
    echo " 🛠️  WGOPILOT SUPPORT DEBUG TRACE: ACTIVE"
    echo " All wgopilot commands are being traced."
    echo " Run 'wgopilot debug stop' when finished."
    echo "=========================================="
    case "$PS1" in
        *WGO-DEBUG*) ;;
        *) export PS1="[WGO-DEBUG] ${PS1:-\u@\h:\w\$ }" ;;
    esac
fi
DBG_HOOK_EOF
chmod 644 "${SYS_ROOT}/etc/profile.d/99-wgopilot-debug.sh" 2>/dev/null

# 5. Prune duplicate web/tests staging copies inside /usr/share/wgopilot when running on router
if [ "$SOURCE_DIR" = "$INSTALL_DIR" ] && { [ -f "${SYS_ROOT}/www/wgopilot/js/app.js" ] || [ -f "${SYS_ROOT}/www/wgopilot/js/app.js.gz" ]; }; then
    rm -rf "${INSTALL_DIR}/web" "${INSTALL_DIR}/tests" 2>/dev/null
fi

# 6. RAM-only bandwidth sampler (single idempotent crontab line, no recurring flash writes)
mkdir -p "${SYS_ROOT}/etc/crontabs"
touch "${SYS_ROOT}/etc/crontabs/root"
if ! is_cron_job_active 'usage_tracker.sh'; then
    set_cron_job 'usage_tracker.sh' "*/5 * * * * ${INSTALL_DIR}/helpers/usage_tracker.sh --sample >/dev/null 2>&1"
    echo "  [+] Registered bandwidth sampler (every 5 min, RAM-only)"
fi

mkdir -p "${SYS_ROOT}/etc"
touch "${SYS_ROOT}/etc/sysupgrade.conf"
# Purge only volatile /tmp standby cache path and legacy menu icon entry if present
sed -i '\#^/tmp/wgopilot_standby\.conf$#d; \|^/www/luci-static/resources/wgopilot-menu-icon\.js$|d' "${SYS_ROOT}/etc/sysupgrade.conf" 2>/dev/null

for ENTRY in "$INSTALL_DIR" "/usr/bin/wgopilot" "/etc/rc.local" "/etc/init.d/wgopilot" "/etc/uci-defaults/99-wgopilot-restore" "/etc/crontabs/root" "/etc/profile.d/99-wgopilot-debug.sh" "/etc/wgopilot" "/etc/wgopilot/INSTALL_RECEIPT.txt" "/etc/wgopilot/bedtime_saved_bypass" "/etc/wgopilot.conf" "/etc/wgopilot_session" "/etc/wgopilot/vault" "/etc/wgopilot/wg_config" "/etc/wgopilot/ovpn_config" "/etc/wgopilot/server" "/etc/wgopilot/hooks" "/etc/wgopilot/app_catalog.conf" "/etc/wgopilot/bypass_presets.conf" "/etc/wgopilot/i18n_active.json" "/etc/wgopilot_dns_resolvers.conf" "/etc/wgopilot_domains.conf" "/etc/wgopilot_iface_bypass.conf" "/etc/wgopilot_devices.conf" "/etc/wgopilot_devices_blocked.conf" "/etc/wgopilot_devices_strict.conf" "/etc/wgopilot_devices_vpn.conf" "/etc/wgopilot_links.conf" "/etc/wgopilot_notes" "/etc/wgopilot_notify.conf" "/etc/hotplug.d/iface/99-wgopilot" "/etc/hotplug.d/firewall/99-wgopilot" "/etc/sysctl.d/99-wgopilot-tuning.conf" "/etc/nftables.d/90-wgopilot-bypass.nft" "/etc/nftables.d/91-wgopilot-ttl.nft" "/usr/share/rpcd/ucode/wgopilot" "/usr/libexec/rpcd/wgopilot" "/usr/share/rpcd/acl.d/luci-app-wgopilot.json" "/usr/share/luci/menu.d/luci-app-wgopilot.json" "/usr/share/ucode/luci/controller/admin/wgopilot.uc" "/usr/lib/lua/luci/controller/wgopilot.lua" "/www/luci-static/resources/view/wgopilot.js" "/www/luci-static/resources/preload/wgopilot.js" "/www/wgopilot"; do
    if ! grep -qxF "$ENTRY" "${SYS_ROOT}/etc/sysupgrade.conf" 2>/dev/null; then
        echo "$ENTRY" >> "${SYS_ROOT}/etc/sysupgrade.conf"
    fi
done
echo "  [+] Registered persistence paths in ${SYS_ROOT}/etc/sysupgrade.conf"

if [ -z "$SYS_ROOT" ] && [ -f "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" ]; then
    chmod 755 "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" 2>/dev/null
    sh "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" --quiet 2>/dev/null
    echo "  [+] Installed post-upgrade self-healing hook (/etc/uci-defaults/99-wgopilot-restore)"
elif [ -n "$SYS_ROOT" ] && [ -f "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" ]; then
    mkdir -p "${SYS_ROOT}/etc/uci-defaults" 2>/dev/null
    cat << 'UCI_DEF_EOF' > "${SYS_ROOT}/etc/uci-defaults/99-wgopilot-restore"
#!/bin/sh
BOOT_MARKER="/tmp/wgopilot_uci_restored.boot"
if [ -f "$BOOT_MARKER" ]; then
    exit 1
fi
if [ -x /usr/share/wgopilot/helpers/uci_defaults_restore.sh ]; then
    /usr/share/wgopilot/helpers/uci_defaults_restore.sh --files-only --quiet
fi
# Do not touch BOOT_MARKER here so S95wgopilot runs full live net/fw/dnsmasq restoration
# Return 1 so OpenWrt keeps this script in /etc/uci-defaults or re-created by uci_defaults_restore.sh
exit 1
UCI_DEF_EOF
    chmod 755 "${SYS_ROOT}/etc/uci-defaults/99-wgopilot-restore" 2>/dev/null
fi

# 7. Compress Web Cockpit assets (after uci_defaults_restore so .gz files are preserved) & normalize LuCI permissions
setup_compress_web_assets "${SYS_ROOT}/www/wgopilot"
chmod 644 "${SYS_ROOT}/usr/share/luci/menu.d/luci-app-wgopilot.json" \
          "${SYS_ROOT}/usr/share/ucode/luci/controller/admin/wgopilot.uc" \
          "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js" \
          "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js" 2>/dev/null

# Re-apply Cover / Discreet Mode if DISCREET_MODE=1 was already active before setup
if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ]; then
    if [ -z "$SYS_ROOT" ]; then
        if command -v apply_discreet_mode >/dev/null 2>&1; then
            apply_discreet_mode 1 >/dev/null 2>&1 || true
        elif [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
            sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
        fi
    else
        rm -f "${SYS_ROOT}/usr/share/luci/menu.d/luci-app-wgopilot.json" \
              "${SYS_ROOT}/www/luci-static/resources/preload/wgopilot.js" \
              "${SYS_ROOT}/www/luci-static/resources/view/wgopilot.js" \
              "${SYS_ROOT}/usr/share/ucode/luci/controller/admin/wgopilot.uc" \
              "${SYS_ROOT}/usr/lib/lua/luci/controller/wgopilot.lua" 2>/dev/null || true
        if [ -f "${SYS_ROOT}/www/wgopilot/index.html" ]; then
            sed -i 's|<title>[^<]*</title>|<title>System Administration Gateway</title>|' "${SYS_ROOT}/www/wgopilot/index.html" 2>/dev/null || true
        fi
    fi
fi

# 7B. GL.iNet® Port-80 Nginx Drop-In Proxy (/wgopilot/ and /ubus -> 127.0.0.1:8080)
_GL_NGINX_PROXY_ACTIVE=0
if [ -d "${SYS_ROOT}/etc/nginx/gl-conf.d" ]; then
    _uhttpd_8080=0
    if [ -z "$SYS_ROOT" ] && command -v uci >/dev/null 2>&1 && uci -q get uhttpd.main.listen_http 2>/dev/null | grep -qE '(^|[[:space:]:])8080([[:space:]]|$)'; then
        _uhttpd_8080=1
    elif [ -f "${SYS_ROOT}/etc/config/uhttpd" ] && grep -E 'listen_http' "${SYS_ROOT}/etc/config/uhttpd" 2>/dev/null | grep -qE '(^|[[:space:]:'\''"])8080([[:space:]'\''"]|$)'; then
        _uhttpd_8080=1
    elif [ -z "$SYS_ROOT" ] && { command -v ss >/dev/null 2>&1 && ss -lnt 2>/dev/null | grep -qE ':8080([^0-9]|$)'; }; then
        _uhttpd_8080=1
    elif [ -z "$SYS_ROOT" ] && { command -v netstat >/dev/null 2>&1 && netstat -lnt 2>/dev/null | grep -qE ':8080([^0-9]|$)'; }; then
        _uhttpd_8080=1
    fi

    if [ "$_uhttpd_8080" -eq 1 ]; then
        _gl_dropin="${SYS_ROOT}/etc/nginx/gl-conf.d/wgopilot.conf"
        _has_other_ubus_loc=0
        for _ng_f in "${SYS_ROOT}/etc/nginx/nginx.conf" "${SYS_ROOT}/etc/nginx/conf.d/"*.conf "${SYS_ROOT}/etc/nginx/gl-conf.d/"*.conf; do
            [ -f "$_ng_f" ] || continue
            [ "$_ng_f" = "$_gl_dropin" ] && continue
            if grep -qE '^[[:space:]]*location[[:space:]]+(=[[:space:]]*|\^~[[:space:]]*)?/ubus([[:space:]/{]|$)' "$_ng_f" 2>/dev/null; then
                _has_other_ubus_loc=1
                break
            fi
        done

        cat << 'GL_NGINX_EOF' > "$_gl_dropin"
# WGOPilot™ Port-80 Reverse Proxy Drop-In for GL.iNet® Routers
location = /wgopilot {
    return 301 /wgopilot/;
}

location ^~ /wgopilot/ {
    proxy_pass http://127.0.0.1:8080/wgopilot/;
    proxy_http_version 1.1;
    proxy_set_header Host $http_host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_buffering off;
}
GL_NGINX_EOF
        if [ "$_has_other_ubus_loc" -eq 0 ]; then
            cat << 'GL_UBUS_EOF' >> "$_gl_dropin"

location = /ubus {
    proxy_pass http://127.0.0.1:8080/ubus;
    proxy_http_version 1.1;
    proxy_set_header Host $http_host;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    proxy_read_timeout 180s;
    proxy_send_timeout 180s;
    client_max_body_size 16m;
}
GL_UBUS_EOF
        fi
        chmod 644 "$_gl_dropin" 2>/dev/null

        if [ -z "$SYS_ROOT" ]; then
            if command -v nginx >/dev/null 2>&1 && nginx -t >/dev/null 2>&1; then
                _GL_NGINX_PROXY_ACTIVE=1
                if ! grep -qxF "/etc/nginx/gl-conf.d/wgopilot.conf" "${SYS_ROOT}/etc/sysupgrade.conf" 2>/dev/null; then
                    echo "/etc/nginx/gl-conf.d/wgopilot.conf" >> "${SYS_ROOT}/etc/sysupgrade.conf"
                fi
                nginx -s reload >/dev/null 2>&1 || /etc/init.d/nginx reload >/dev/null 2>&1 || true
                echo "  [+] Installed GL.iNet® port-80 Nginx reverse-proxy drop-in (/etc/nginx/gl-conf.d/wgopilot.conf)"
            else
                rm -f "$_gl_dropin" 2>/dev/null
                echo "  [!] Skipped GL.iNet® Nginx drop-in (nginx -t check did not pass; stock UI preserved untouched)"
            fi
        else
            _ng_bin=$(command -v nginx 2>/dev/null || true)
            case "$_ng_bin" in
                "${SYS_ROOT}"*|/tmp/*|*/mock*)
                    if nginx -t >/dev/null 2>&1; then
                        _GL_NGINX_PROXY_ACTIVE=1
                        if ! grep -qxF "/etc/nginx/gl-conf.d/wgopilot.conf" "${SYS_ROOT}/etc/sysupgrade.conf" 2>/dev/null; then
                            echo "/etc/nginx/gl-conf.d/wgopilot.conf" >> "${SYS_ROOT}/etc/sysupgrade.conf"
                        fi
                    else
                        rm -f "$_gl_dropin" 2>/dev/null
                    fi
                    ;;
                *)
                    _GL_NGINX_PROXY_ACTIVE=1
                    if ! grep -qxF "/etc/nginx/gl-conf.d/wgopilot.conf" "${SYS_ROOT}/etc/sysupgrade.conf" 2>/dev/null; then
                        echo "/etc/nginx/gl-conf.d/wgopilot.conf" >> "${SYS_ROOT}/etc/sysupgrade.conf"
                    fi
                    ;;
            esac
        fi
    fi
fi

# 7C. Interactive GL.iNet® Conflict Advisories & Safe Key Importer (Skipped in unattended/non-TTY runs)
_setup_read_secret_quiet() {
    case "${1:-}" in
        ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    local _srs_v=""
    trap 'stty echo 2>/dev/null || true; release_wgopilot_lock' EXIT INT TERM
    stty -echo 2>/dev/null || true
    if ! IFS= read -r _srs_v; then
        stty echo 2>/dev/null || true
        trap 'release_wgopilot_lock' EXIT INT TERM
        echo ""
        return 1
    fi
    stty echo 2>/dev/null || true
    trap 'release_wgopilot_lock' EXIT INT TERM
    echo ""
    _srs_v=$(printf '%s' "$_srs_v" | tr -d '\r' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
    eval "$1=\$_srs_v"
    unset -v _srs_v
    return 0
}

_setup_ask_yn_exact() {
    local _q="$1" _def="${2:-n}" _ans=""
    while true; do
        printf '%s: ' "$_q"
        read -r _ans || { [ "$_def" = "y" ] && return 0 || return 1; }
        _ans=$(printf '%s' "$_ans" | tr -d '\r ')
        case "$_ans" in
            \?|help|h)
                echo ""
                wrap_banner_line "Y = proceed, N = skip (default: ${_def})." 40 "  " "  "
                echo ""
                continue
                ;;
            [yY]|[yY][eE][sS]) return 0 ;;
            [nN]|[nN][oO]) return 1 ;;
            "") [ "$_def" = "y" ] && return 0 || return 1 ;;
            *) wrap_banner_line "Please answer y or n." 40 "  " "  " ;;
        esac
    done
}

_setup_parse_glinet_wg() {
    local _wg_file="$1" _want="$2"
    [ -s "$_wg_file" ] || return 1
    awk -v want="$_want" '
        function trim(s) {
            sub(/^[ \t\r\n]+/, "", s)
            sub(/[ \t\r\n]+$/, "", s)
            return s
        }
        function unquote(s) {
            s = trim(s)
            if ((substr(s, 1, 1) == "\047" && substr(s, length(s), 1) == "\047") ||
                (substr(s, 1, 1) == "\"" && substr(s, length(s), 1) == "\"")) {
                if (length(s) >= 2) s = substr(s, 2, length(s) - 2)
            }
            return trim(s)
        }
        function clean_pipe(s) {
            gsub(/[|\r\n]/, " ", s)
            return trim(s)
        }
        /^[ \t]*#/ || /^[ \t]*$/ { next }
        /^[ \t]*config[ \t]+/ {
            line = $0
            sub(/^[ \t]*config[ \t]+/, "", line)
            sp = index(line, " ")
            tb = index(line, "\t")
            cut = 0
            if (sp > 0 && tb > 0) cut = (sp < tb ? sp : tb)
            else cut = (sp > 0 ? sp : tb)
            if (cut > 0) {
                cur_type = tolower(trim(substr(line, 1, cut - 1)))
                cur_name = unquote(substr(line, cut + 1))
            } else {
                cur_type = tolower(trim(line))
                cur_name = ""
            }
            sec_idx++
            if (cur_name == "") cur_name = "__anon_" sec_idx
            sec_type[sec_idx] = cur_type
            sec_name[sec_idx] = cur_name
            next
        }
        /^[ \t]*(option|list)[ \t]+/ {
            if (sec_idx == 0) next
            line = $0
            sub(/^[ \t]*(option|list)[ \t]+/, "", line)
            sp = index(line, " ")
            tb = index(line, "\t")
            cut = 0
            if (sp > 0 && tb > 0) cut = (sp < tb ? sp : tb)
            else cut = (sp > 0 ? sp : tb)
            if (cut <= 0) next
            k = tolower(trim(substr(line, 1, cut - 1)))
            v = unquote(substr(line, cut + 1))
            if (k == "private_key") has_pk[sec_idx] = v
            else if (k == "preshared_key") psk[sec_idx] = v
            else if (k == "main_server") main_srv = v
            else if (k == "peer_id") {
                peer_id[sec_idx] = v
                if ((cur_type == "proxy" || cur_name == "global") && main_srv == "") main_srv = v
            }
            else if (k == "enable") opt_en[sec_idx] = v
            else if (k == "active") opt_act[sec_idx] = v
            else if (k == "group_id") opt_gid[sec_idx] = v
            else if (k == "provider") opt_prov[sec_idx] = v
            else if (k == "name" || k == "title") {
                if (opt_name[sec_idx] == "") opt_name[sec_idx] = v
            }
            else if (k == "end_point" || k == "endpoint" || k == "endpoint_host") {
                if (opt_ep[sec_idx] == "") opt_ep[sec_idx] = v
            }
            else if (k == "public_key") opt_pub[sec_idx] = v
            else if (k == "address_v4" || k == "addresses" || k == "address") {
                if (opt_addr[sec_idx] == "") opt_addr[sec_idx] = v
            }
            else if (k == "dns") {
                if (opt_dns[sec_idx] == "") opt_dns[sec_idx] = v
                else opt_dns[sec_idx] = opt_dns[sec_idx] "," v
            }
        }
        END {
            for (i = 1; i <= sec_idx; i++) {
                t = sec_type[i]
                n = sec_name[i]
                if (t == "providers" || t == "provider" || t == "groups" || t == "group" || index(n, "group_") == 1) {
                    gn = opt_name[i]
                    if (gn == "") gn = opt_prov[i]
                    if (gn != "") {
                        if (n != "") grp_map[n] = gn
                        if (index(n, "group_") == 1) grp_map[substr(n, 7)] = gn
                        if (opt_gid[i] != "") grp_map[opt_gid[i]] = gn
                    }
                }
            }
            chosen = 0
            if (main_srv != "") {
                for (i = 1; i <= sec_idx; i++) {
                    if (has_pk[i] != "" && (sec_name[i] == main_srv || sec_name[i] == "peer_" main_srv || peer_id[i] == main_srv)) {
                        chosen = i; break
                    }
                }
            }
            if (chosen == 0) {
                for (i = 1; i <= sec_idx; i++) {
                    if (has_pk[i] != "" && (opt_en[i] == "1" || opt_act[i] == "1")) {
                        chosen = i; break
                    }
                }
            }
            if (chosen == 0) {
                for (i = 1; i <= sec_idx; i++) {
                    if (has_pk[i] != "") { chosen = i; break }
                }
            }
            if (chosen == 0) exit 1
            if (want == "pk") {
                printf "%s", has_pk[chosen]
            } else if (want == "psk") {
                printf "%s", psk[chosen]
            } else {
                gid = opt_gid[chosen]
                glabel = grp_map[gid]
                if (glabel == "") glabel = grp_map["group_" gid]
                if (glabel == "") glabel = opt_prov[chosen]
                pname = opt_name[chosen]
                if (pname == "") pname = sec_name[chosen]
                printf "%s|%s|%s|%s|%s|%s|%s", \
                    clean_pipe(sec_name[chosen]), clean_pipe(glabel), clean_pipe(pname), \
                    clean_pipe(opt_ep[chosen]), clean_pipe(opt_pub[chosen]), \
                    clean_pipe(opt_addr[chosen]), clean_pipe(opt_dns[chosen])
            }
        }
    ' "$_wg_file" 2>/dev/null
}

_setup_import_glinet_vpn() {
    local _wg_uci="${SYS_ROOT}/etc/config/wireguard"
    local _meta="" _gl_pk="" _gl_psk=""
    local _sname="" _glabel="" _pname="" _ep="" _pub="" _addr="" _dns=""

    if ! command -v vault_store_secret >/dev/null 2>&1 && [ -f "${INSTALL_DIR}/helpers/vault.sh" ]; then
        . "${INSTALL_DIR}/helpers/vault.sh"
    fi
    if ! command -v vault_store_secret >/dev/null 2>&1; then
        wrap_banner_line "Vault helper unavailable; skipped key import." 40 "❌ " "   "
        return 1
    fi

    if [ -s "$_wg_uci" ]; then
        _meta=$(_setup_parse_glinet_wg "$_wg_uci" "meta" 2>/dev/null)
        if [ -n "$_meta" ]; then
            _sname=$(printf '%s' "$_meta" | cut -d'|' -f1)
            _glabel=$(printf '%s' "$_meta" | cut -d'|' -f2)
            _pname=$(printf '%s' "$_meta" | cut -d'|' -f3)
            _ep=$(printf '%s' "$_meta" | cut -d'|' -f4)
            _pub=$(printf '%s' "$_meta" | cut -d'|' -f5)
            _addr=$(printf '%s' "$_meta" | cut -d'|' -f6)
            _dns=$(printf '%s' "$_meta" | cut -d'|' -f7)
            _gl_pk=$(_setup_parse_glinet_wg "$_wg_uci" "pk" 2>/dev/null)
            _gl_psk=$(_setup_parse_glinet_wg "$_wg_uci" "psk" 2>/dev/null)
        fi
    fi

    if [ -z "$_gl_pk" ]; then
        local _net_if
        for _net_if in wgclient1 wgclient vpn_client; do
            _gl_pk=$(uci -q get "network.${_net_if}.private_key" 2>/dev/null | tr -d '\r \t')
            if [ -n "$_gl_pk" ] && is_wireguard_private_key_valid "$_gl_pk"; then
                _pname=$(uci -q get "network.${_net_if}.config" 2>/dev/null)
                [ -z "$_pname" ] && _pname="$_net_if"
                _dns=$(uci -q get "network.${_net_if}.dns" 2>/dev/null)
                break
            fi
            _gl_pk=""
        done
    fi

    if [ -z "$_gl_pk" ] || ! is_wireguard_private_key_valid "$_gl_pk"; then
        unset -v _gl_pk _gl_psk
        wrap_banner_line "No valid WireGuard® private key found in GL.iNet® config." 40 "⚠️ " "   "
        return 1
    fi

    local _hint_lc _imp_prov="custom" _imp_label="Static Config Mode"
    _hint_lc=$(printf '%s %s %s %s' "$_glabel" "$_pname" "$_ep" "$_dns" | tr 'A-Z' 'a-z')
    if echo "$_hint_lc" | grep -qE 'nordvpn|(^|[^a-z])nord([^a-z]|$)|103\.86\.96\.100'; then
        _imp_prov="nordvpn"
        _imp_label="NordVPN"
    elif echo "$_hint_lc" | grep -qE 'surfshark|162\.252\.172\.57'; then
        _imp_prov="surfshark"
        _imp_label="Surfshark"
    elif echo "$_hint_lc" | grep -qE 'mullvad|10\.64\.0\.1'; then
        _imp_prov="mullvad"
        _imp_label="Mullvad"
    elif echo "$_hint_lc" | grep -qE 'private[[:space:]]*internet[[:space:]]*access|privateinternetaccess|(^|[^a-z])pia([^a-z]|$)'; then
        _imp_prov="pia"
        _imp_label="PIA"
    else
        local _ap _ap_lc
        for _ap in $(list_available_providers 2>/dev/null); do
            _ap_lc=$(printf '%s' "$_ap" | tr 'A-Z' 'a-z')
            if [ "${#_ap_lc}" -ge 3 ] && [ "$_ap_lc" != "custom" ] && echo "$_hint_lc" | grep -Fq "$_ap_lc"; then
                _imp_prov="$_ap_lc"
                _imp_label=$(provider_cap "$_ap_lc" get_provider_name "" 2>/dev/null)
                [ -z "$_imp_label" ] && _imp_label=$(title_case "$_ap_lc" 2>/dev/null)
                break
            fi
        done
    fi

    if ! vault_store_secret "$_imp_prov" "$_gl_pk" --force; then
        unset -v _gl_pk _gl_psk
        wrap_banner_line "Failed to seal WireGuard® key into Hardware Vault." 40 "❌ " "   "
        return 1
    fi

    local _gl_if
    _gl_if=$(get_config_value "INTERFACE" "wgopilot" 2>/dev/null)
    [ -z "$_gl_if" ] && _gl_if="wgopilot"
    if uci -q get "network.${_gl_if}" >/dev/null 2>&1; then
        printf 'set network.%s.private_key=%s\ncommit network\n' "$_gl_if" "$_gl_pk" | uci -q batch 2>/dev/null || true
    fi

    if [ "$_imp_prov" = "custom" ] && [ -n "$_pub" ] && [ -n "$_ep" ]; then
        local _gl_cdir="${SYS_ROOT}/etc/wgopilot/wg_config/custom"
        local _gl_cf="${_gl_cdir}/glinet_imported.conf"
        mkdir -p "$_gl_cdir" 2>/dev/null && chmod 700 "$_gl_cdir" 2>/dev/null
        [ -z "$_addr" ] && _addr="10.5.0.2/32"
        (
            umask 077
            {
                printf '[Interface]\nPrivateKey = %s\nAddress = %s\n' "$_gl_pk" "$_addr"
                [ -n "$_dns" ] && printf 'DNS = %s\n' "$_dns"
                printf '\n[Peer]\nPublicKey = %s\n' "$_pub"
                [ -n "$_gl_psk" ] && printf 'PresharedKey = %s\n' "$_gl_psk"
                printf 'Endpoint = %s\nAllowedIPs = 0.0.0.0/0\nPersistentKeepalive = 25\n' "$_ep"
            } > "$_gl_cf" && chmod 600 "$_gl_cf"
        ) 2>/dev/null
        vault_scrub_conf_file "$_gl_cf" >/dev/null 2>&1 || true
    fi

    unset -v _gl_pk _gl_psk
    PROVIDER="$_imp_prov"
    set_config_value "PROVIDER" "$_imp_prov"
    set_config_value "PROVIDER_CONFIGURED" "1"
    if is_provider_automated "$_imp_prov"; then
        local _imp_ps="${INSTALL_DIR}/helpers/providers/${_imp_prov}.sh"
        local _cur_dns
        _cur_dns=$(get_config_value "DNS" "" 2>/dev/null)
        if [ -f "$_imp_ps" ] && { [ -z "$_cur_dns" ] || [ "$_cur_dns" = "1.1.1.1 1.0.0.1" ]; }; then
            local _p_dns
            _p_dns=$(sh "$_imp_ps" get_default_dns 2>/dev/null)
            [ -n "$_p_dns" ] && set_config_value "DNS" "$_p_dns"
        fi
        set_cron_job "build_cache.sh" "0 3 * * * ${INSTALL_DIR}/helpers/build_cache.sh >/dev/null 2>&1"
        set_cron_job "sync_airports.sh" "0 4 1 * * ${INSTALL_DIR}/helpers/sync_airports.sh >/dev/null 2>&1"
    fi

    _GL_IMPORTED_PROV="$_imp_prov"
    _GL_IMPORTED_LABEL="$_imp_label"
    wrap_banner_line "Imported ${_imp_label} WireGuard® key into Vault (🔒 Protected)." 39 "✓ " "  "
    return 0
}

if [ "$AUTO_YES" != "1" ] && [ "${WGOPILOT_NON_INTERACTIVE:-0}" != "1" ] && is_interactive_tty; then
    _gl_wg_detected=0
    _gl_wg_file="${SYS_ROOT}/etc/config/wireguard"
    if [ -s "$_gl_wg_file" ] && grep -qE '^[[:space:]]*(config[[:space:]]+peers?|option[[:space:]]+private_key)' "$_gl_wg_file" 2>/dev/null; then
        _gl_wg_detected=1
    elif [ -z "$SYS_ROOT" ] && ip link show 2>/dev/null | grep -qE ': (wgclient[0-9]*|vpn-client)(:|@)'; then
        _gl_wg_detected=1
    elif uci -q get network.wgclient1 >/dev/null 2>&1 || uci -q get network.wgclient >/dev/null 2>&1 || uci -q get network.vpn_client >/dev/null 2>&1; then
        _gl_wg_detected=1
    else
        for _gl_nd in "${SYS_ROOT}/sys/class/net/wgclient"* "${SYS_ROOT}/sys/class/net/vpn-client"*; do
            if [ -e "$_gl_nd" ]; then
                _gl_wg_detected=1
                break
            fi
        done
    fi

    if [ "$_gl_wg_detected" -eq 1 ]; then
        _gl_c_vpn=1
        _gl_c_dns=0
        _gl_c_tor=0

        _gl_dns_en=$(uci -q get gl_dns.global.enable 2>/dev/null)
        [ -z "$_gl_dns_en" ] && _gl_dns_en=$(uci -q get gl_dns.@dns[0].enable 2>/dev/null)
        [ -z "$_gl_dns_en" ] && _gl_dns_en=$(uci -q get glconfig.dns.enable 2>/dev/null)
        _gl_dns_mode=$(uci -q get gl_dns.@dns[0].mode 2>/dev/null)
        if pidof gl_dns >/dev/null 2>&1 || pidof dnscrypt-proxy >/dev/null 2>&1 || pidof stubby-vpn >/dev/null 2>&1 || pidof stubby >/dev/null 2>&1 || [ "$_gl_dns_en" = "1" ]; then
            _gl_c_dns=1
        else
            case "$_gl_dns_mode" in
                dot|doh|dnscrypt|stubby|encrypted|custom) _gl_c_dns=1 ;;
            esac
        fi
        if [ "$_gl_c_dns" -eq 0 ]; then
            if { [ -f /etc/init.d/stubby-vpn ] && /etc/init.d/stubby-vpn enabled 2>/dev/null; } || \
               { [ -f /etc/init.d/dnscrypt-proxy ] && [ -s /etc/config/dnscrypt-proxy ] && /etc/init.d/dnscrypt-proxy enabled 2>/dev/null; } || \
               { [ "$_gl_dns_en" != "0" ] && [ "$_gl_dns_mode" != "auto" ] && [ -f /etc/init.d/gl_dns ] && /etc/init.d/gl_dns enabled 2>/dev/null; }; then
                _gl_c_dns=1
            fi
        fi

        _gl_tor_en=$(uci -q get tor.global.enable 2>/dev/null)
        [ -z "$_gl_tor_en" ] && _gl_tor_en=$(uci -q get gl_tor.global.enable 2>/dev/null)
        [ -z "$_gl_tor_en" ] && _gl_tor_en=$(uci -q get glconfig.tor.enable 2>/dev/null)
        if pidof tor >/dev/null 2>&1 || [ "$_gl_tor_en" = "1" ] || \
           { [ "$_gl_tor_en" != "0" ] && { { [ -f /etc/init.d/tor ] && /etc/init.d/tor enabled 2>/dev/null; } || { [ -f /etc/init.d/gl_tor ] && /etc/init.d/gl_tor enabled 2>/dev/null; }; }; }; then
            _gl_c_tor=1
        fi

        echo ""
        echo "=========================================="
        echo "   GL.iNET® STOCK VPN & CONFLICT NOTICE   "
        echo "=========================================="
        wrap_banner_line "Active GL.iNet® conflicts detected:" 40 " " " "
        [ "$_gl_c_vpn" -eq 1 ] && echo "  • Stock VPN Client"
        [ "$_gl_c_dns" -eq 1 ] && echo "  • Encrypted DNS (port 53)"
        [ "$_gl_c_tor" -eq 1 ] && echo "  • Tor (active alongside VPN)"
        echo "------------------------------------------"

        _GL_IMPORTED_PROV=""
        _GL_IMPORTED_LABEL=""
        if _setup_ask_yn_exact "Import your existing GL.iNet® WireGuard® key into WGOPilot Vault now? [Y/n]" "y"; then
            if _setup_import_glinet_vpn; then
                case "$_GL_IMPORTED_PROV" in
                    nordvpn|mullvad|pia)
                        printf 'Enter optional %s Token/Account # now (or Enter to skip): ' "$_GL_IMPORTED_LABEL"
                        _gl_tok=""
                        if _setup_read_secret_quiet _gl_tok && [ -n "$_gl_tok" ]; then
                            if vault_store_secret "${_GL_IMPORTED_PROV}_token" "$_gl_tok" --force; then
                                wrap_banner_line "Saved ${_GL_IMPORTED_LABEL} Token/Account # into Vault (🔒 Protected)." 39 "✓ " "  "
                            else
                                wrap_banner_line "Could not save ${_GL_IMPORTED_LABEL} Token/Account #." 39 "⚠️ " "   "
                            fi
                        fi
                        unset -v _gl_tok
                        ;;
                esac
            fi
        fi

        echo ""
        if _setup_ask_yn_exact "Disable GL.iNet® stock VPN client now so WGOPilot can take over cleanly? [y/N]" "n"; then
            if [ -f "$_gl_wg_file" ]; then
                uci -q set wireguard.global.enable='0' 2>/dev/null || true
                uci -q set wireguard.@proxy[0].enable='0' 2>/dev/null || true
                uci -q commit wireguard 2>/dev/null || true
            fi
            if [ -z "$SYS_ROOT" ]; then
                [ -x /etc/init.d/wireguard ] && { /etc/init.d/wireguard stop >/dev/null 2>&1; /etc/init.d/wireguard disable >/dev/null 2>&1; } || true
                [ -x /etc/init.d/gl_vpn ] && { /etc/init.d/gl_vpn stop >/dev/null 2>&1; /etc/init.d/gl_vpn disable >/dev/null 2>&1; } || true
                for _gli in wgclient1 wgclient vpn-client; do
                    command -v ifdown >/dev/null 2>&1 && ifdown "$_gli" >/dev/null 2>&1 || true
                    command -v ip >/dev/null 2>&1 && ip link set dev "$_gli" down >/dev/null 2>&1 || true
                done
            fi
            case " $DISABLED_CONFLICT_SERVICES " in
                *" gl_vpn "*) ;;
                *) DISABLED_CONFLICT_SERVICES="${DISABLED_CONFLICT_SERVICES} gl_vpn" ;;
            esac
            wrap_banner_line "GL.iNet® stock VPN client disabled." 39 "✓ " "  "
        else
            wrap_banner_line "Left GL.iNet® stock VPN enabled." 39 "ℹ️ " "   "
            wrap_banner_line "Stop it in GL.iNet® Admin Panel: VPN → VPN Dashboard → Stop" 39 "   " "   "
        fi
    fi
fi

# 8. Restart rpcd & web server daemons (uhttpd / nginx)
if [ -z "$SYS_ROOT" ]; then
    if [ -x /etc/init.d/rpcd ]; then
        /etc/init.d/rpcd restart >/dev/null 2>&1
        echo "  [+] Restarted rpcd daemon"
    fi
    if [ -x /etc/init.d/uhttpd ]; then
        /etc/init.d/uhttpd restart >/dev/null 2>&1
        echo "  [+] Restarted uhttpd web server"
    fi
    if [ -x /etc/init.d/nginx ] && { pidof nginx >/dev/null 2>&1 || /etc/init.d/nginx enabled >/dev/null 2>&1; }; then
        if [ "$_GL_NGINX_PROXY_ACTIVE" -eq 1 ]; then
            /etc/init.d/nginx reload >/dev/null 2>&1 || /etc/init.d/nginx restart >/dev/null 2>&1
            echo "  [+] Reloaded nginx web server"
        else
            /etc/init.d/nginx restart >/dev/null 2>&1
            echo "  [+] Restarted nginx web server"
        fi
    fi
fi

if [ -z "$SYS_ROOT" ]; then
    echo "🧹 Sweeping existing stale routing tables..."
    clean_stale_routes

    if is_provider_automated "$PROVIDER"; then
        echo "Building initial server cache (this may take a few seconds)..."
        "${INSTALL_DIR}/helpers/build_cache.sh"
    fi
fi

lan_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr || echo "192.168.1.1")
cockpit_url=""
if [ "$_GL_NGINX_PROXY_ACTIVE" -eq 1 ]; then
    _gl_host="${lan_ip#[}"; _gl_host="${_gl_host%]}"
    case "$_gl_host" in *:*) _gl_host="[${_gl_host}]" ;; esac
    cockpit_url="http://${_gl_host}/wgopilot/"
elif command -v format_web_cockpit_url >/dev/null 2>&1; then
    cockpit_url=$(format_web_cockpit_url "$lan_ip" 2>/dev/null)
fi
if [ -z "$cockpit_url" ]; then
    _fb_host="${lan_ip#[}"; _fb_host="${_fb_host%]}"
    case "$_fb_host" in *:*) _fb_host="[${_fb_host}]" ;; esac
    cockpit_url="http://${_fb_host}/wgopilot/"
fi
cockpit_url="${cockpit_url%/}/"
WGO_VER=$(cat "${INSTALL_DIR}/VERSION" 2>/dev/null | tr -d '\r\n ' || echo "1.0.0")
INSTALL_DATE_HUMAN=$(date '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || echo "$INSTALL_STAMP")

# ==============================================================================
# 8. Generate Permanent Installation Receipt (File + Pilot's Logbook + Console)
# ==============================================================================
RECEIPT_FILE="${SYS_ROOT}/etc/wgopilot/INSTALL_RECEIPT.txt"
LOGBOOK_DIR="${DIR_NOTES:-${SYS_ROOT}/etc/wgopilot_notes}"
LOGBOOK_RECEIPT="${LOGBOOK_DIR}/install-receipt.txt"
mkdir -p "${SYS_ROOT}/etc/wgopilot" "$LOGBOOK_DIR" 2>/dev/null
chmod 700 "${SYS_ROOT}/etc/wgopilot" "$LOGBOOK_DIR" 2>/dev/null

PKGS_SUMMARY="${NEWLY_INSTALLED_PKGS# }"
[ -z "$PKGS_SUMMARY" ] && PKGS_SUMMARY="None (all required packages were already installed)"
ARCHIVED_SUMMARY="${ARCHIVED_HOTPLUGS# }"
[ -z "$ARCHIVED_SUMMARY" ] && ARCHIVED_SUMMARY="None"
CONFLICTS_SUMMARY="${DISABLED_CONFLICT_SERVICES# }"
[ -z "$CONFLICTS_SUMMARY" ] && CONFLICTS_SUMMARY="None"
BAK_FILES_SUMMARY="${BACKED_UP_FILES# }"
[ -z "$BAK_FILES_SUMMARY" ] && BAK_FILES_SUMMARY="network_config.bak"

_POST_FLASH_KB=$(get_available_flash_kb 2>/dev/null | tr -dc '0-9')
[ -z "$_POST_FLASH_KB" ] && _POST_FLASH_KB=0

cat << RECEIPT_EOF > "$RECEIPT_FILE"
======================================================================
WGOPilot™ Installation & System Modification Receipt
======================================================================
Install Timestamp   : ${INSTALL_DATE_HUMAN}
WGOPilot Version    : v${WGO_VER}
Install Mode        : ${SETUP_MODE}
Router Hardware     : ${ROUTER_MODEL}
OpenWrt Release     : ${OWRT_REL}
Package Manager     : ${PKG_MGR}
Free Flash Post-Run : $((_POST_FLASH_KB / 1024)) MB

1. PRE-INSTALL CONFIGURATION BACKUPS (FOR ROLLBACK / REFERENCE)
   • Snapshot Folder : ${PRE_INSTALL_BAK_DIR}/
   • Backed Up Files : ${BAK_FILES_SUMMARY}
   • Rolling Network : /etc/wgopilot/backups/network_config_*.bak

2. PACKAGES INSTALLED DURING SETUP
   • Newly Installed : ${PKGS_SUMMARY}
   • Uninstall Track : ${INSTALLED_PKGS_FILE} (used by uninstall to only offer removing packages added by WGOPilot™)

3. THIRD-PARTY SCRIPTS ARCHIVED OR CONFLICTS RESOLVED
   • Archived Hotplug: ${ARCHIVED_SUMMARY} (in /etc/hotplug.d/iface/*.bak)
   • Disabled Daemons: ${CONFLICTS_SUMMARY}

4. SYSTEM FILES, UCI INTERFACES & HOOKS CREATED / MODIFIED
   • Core Binaries   : /usr/share/wgopilot/ (symlink: /usr/bin/wgopilot)
   • Primary Config  : /etc/wgopilot.conf (Provider: ${PROVIDER}, MTU: ${MTU:-1350})
   • Hardware Vault  : /etc/wgopilot/vault/ (Shadow backup: /etc/wgopilot/vault/.backup/)
   • VPN Profiles    : /etc/wgopilot/wg_config/ & /etc/wgopilot/ovpn_config/
   • UCI Network/FW  : ${INTERFACE_ACTION_TAKEN}
   • Boot Service    : /etc/init.d/wgopilot (procd enabled, AUTO_CONNECT=${AUTO_CONNECT:-0})
   • Hotplug Hooks   : /etc/hotplug.d/iface/99-wgopilot & /etc/hotplug.d/firewall/99-wgopilot
   • Scheduled Cron  : /etc/crontabs/root (autopilot.sh every 5m, usage_tracker.sh every 5m)
   • Web Cockpit     : /www/wgopilot/ (${cockpit_url})
   • RPCD Backend    : ${RPCD_BACKEND_USED}
   • LuCI Menu Hook  : /usr/share/luci/menu.d/luci-app-wgopilot.json
   • Sysupgrade Hook : /etc/uci-defaults/99-wgopilot-restore & /etc/sysupgrade.conf

5. QUICK ACCESS & CLEAN UNINSTALL COMMANDS
   • Web Cockpit URL : ${cockpit_url}
   • LuCI Menu Path  : LuCI Top Bar -> WGOPilot ✈️
   • SSH CLI Cockpit : wgopilot
   • View This Note  : wgopilot notes (Topic: install-receipt) or cat ${RECEIPT_FILE}
   • Clean Uninstall : wgopilot --uninstall (or sh /usr/share/wgopilot/uninstall.sh)
======================================================================
RECEIPT_EOF

chmod 600 "$RECEIPT_FILE" 2>/dev/null
cp -f "$RECEIPT_FILE" "$LOGBOOK_RECEIPT" 2>/dev/null
chmod 600 "$LOGBOOK_RECEIPT" 2>/dev/null
if [ -d "/etc/wgopilot/notes" ]; then
    cp -f "$RECEIPT_FILE" "/etc/wgopilot/notes/install-receipt.txt" 2>/dev/null
fi

echo ""
echo "=========================================="
echo "    🎉 WGOPILOT INSTALLATION COMPLETE!    "
echo "=========================================="
echo " 📋 INSTALLATION RECEIPT & AUDIT SUMMARY:"
echo "  • Install Mode    : ${SETUP_MODE} (v${WGO_VER})"
echo "  • Pre-Install Bak : ${PRE_INSTALL_BAK_DIR}/"
echo "  • Packages Added  : ${PKGS_SUMMARY}"
echo "  • Tunnel & Zone   : ${INTERFACE_ACTION_TAKEN}"
echo "  • Archived Hotplug: ${ARCHIVED_SUMMARY}"
if [ -n "${DISABLED_CONFLICT_SERVICES# }" ]; then
    echo "  • Disabled Svcs   : ${CONFLICTS_SUMMARY}"
fi
echo "  • Saved Receipt   : ${RECEIPT_FILE}"
echo "  • Pilot's Logbook : Topic 'install-receipt' (#/notes)"
echo "------------------------------------------"
echo " 🚀 NEXT STEPS (CONFIGURE & FLY):"
echo "  • Web Cockpit     : ${cockpit_url}"
echo "  • LuCI Top Menu   : Click 'WGOPilot ✈️' in LuCI"
echo "  • SSH CLI Cockpit : Type 'wgopilot' in terminal"
echo "  • Clean Uninstall : Type 'wgopilot --uninstall'"
echo "=========================================="
echo ""
