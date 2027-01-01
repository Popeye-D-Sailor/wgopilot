#!/bin/sh
# ==============================================================================
# Helper: OpenWrt Firmware & Package Upgrade Self-Healing Restoration Engine
# (Executed by setup.sh, update_manager.sh, /etc/init.d/wgopilot, and
#  /etc/uci-defaults/99-wgopilot-restore after sysupgrade / owut / apk / opkg)
# ==============================================================================

resolve_wgopilot_install_dir() {
    if [ -f /etc/wgopilot.conf ]; then
        local idir=$(grep '^INSTALL_DIR=' /etc/wgopilot.conf 2>/dev/null | cut -d'=' -f2- | tr -d '\r"'"'")
        [ -n "$idir" ] && [ -d "$idir" ] && echo "$idir" && return 0
    fi
    echo "/usr/share/wgopilot"
}

INSTALL_DIR=$(resolve_wgopilot_install_dir)
[ -d "$INSTALL_DIR" ] || exit 0
[ -f "${INSTALL_DIR}/helpers/common.sh" ] && . "${INSTALL_DIR}/helpers/common.sh"

QUIET=0
FORCE=0
FILES_ONLY=0
for arg in "$@"; do
    case "$arg" in
        --quiet|-q) QUIET=1 ;;
        --force|-f) FORCE=1 ;;
        --files-only) FILES_ONLY=1 ;;
    esac
done

BOOT_MARKER="/tmp/wgopilot_uci_restored.boot"
DONE_MARKER="/tmp/wgopilot_uci_restored.done"
if [ "$FILES_ONLY" -ne 1 ]; then
    if [ "$FORCE" -ne 1 ] && [ -f "$BOOT_MARKER" ]; then
        exit 0
    fi
    rm -f "$DONE_MARKER" 2>/dev/null
    touch "$BOOT_MARKER" 2>/dev/null
fi

log_restore() {
    [ "$QUIET" -eq 0 ] && echo "  [+] $*"
    command -v logger >/dev/null 2>&1 && logger -t wgopilot-restore "$*" 2>/dev/null
}

# 1. Re-ensure executable permissions & global /usr/bin/wgopilot symlink
chmod +x "${INSTALL_DIR}/wgopilot" "${INSTALL_DIR}/setup.sh" "${INSTALL_DIR}/uninstall.sh" \
         "${INSTALL_DIR}/helpers/"*.sh "${INSTALL_DIR}/helpers/lib/"*.sh "${INSTALL_DIR}/helpers/providers/"*.sh 2>/dev/null
if [ ! -L /usr/bin/wgopilot ] && [ ! -x /usr/bin/wgopilot ]; then
    ln -sf "${INSTALL_DIR}/wgopilot" /usr/bin/wgopilot 2>/dev/null
    log_restore "Restored /usr/bin/wgopilot symlink"
else
    ln -sf "${INSTALL_DIR}/wgopilot" /usr/bin/wgopilot 2>/dev/null
fi

# 2. Re-install & enable /etc/init.d/wgopilot procd service if missing or not enabled
if [ -f "${INSTALL_DIR}/helpers/init_wgopilot.sh" ]; then
    if [ ! -x /etc/init.d/wgopilot ] || ! cmp -s "${INSTALL_DIR}/helpers/init_wgopilot.sh" /etc/init.d/wgopilot 2>/dev/null; then
        cp "${INSTALL_DIR}/helpers/init_wgopilot.sh" /etc/init.d/wgopilot 2>/dev/null
        chmod +x /etc/init.d/wgopilot 2>/dev/null
        log_restore "Restored /etc/init.d/wgopilot procd service"
    fi
    if ! ls /etc/rc.d/S*wgopilot* >/dev/null 2>&1; then
        /etc/init.d/wgopilot enable >/dev/null 2>&1
        log_restore "Enabled /etc/init.d/wgopilot boot symlink"
    fi
fi

# 3. Re-install hotplug & fw4 reload hook if missing
if [ -f "${INSTALL_DIR}/helpers/hotplug_wgopilot.sh" ]; then
    mkdir -p /etc/hotplug.d/iface 2>/dev/null
    if [ ! -x /etc/hotplug.d/iface/99-wgopilot ] || ! cmp -s "${INSTALL_DIR}/helpers/hotplug_wgopilot.sh" /etc/hotplug.d/iface/99-wgopilot 2>/dev/null; then
        cp "${INSTALL_DIR}/helpers/hotplug_wgopilot.sh" /etc/hotplug.d/iface/99-wgopilot 2>/dev/null
        chmod +x /etc/hotplug.d/iface/99-wgopilot 2>/dev/null
        log_restore "Restored /etc/hotplug.d/iface/99-wgopilot"
    fi
fi
if [ -f "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ]; then
    chmod +x "${INSTALL_DIR}/helpers/fw_reload_hook.sh" 2>/dev/null
    if [ "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" != "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.reload 2>/dev/null)" != "1" ]; then
        uci set firewall.wgopilot_fw_hook="include" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.type="script" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.path="${INSTALL_DIR}/helpers/fw_reload_hook.sh" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.fw4_compatible="1" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.reload="1" 2>/dev/null
        uci commit firewall 2>/dev/null
    fi
fi
mkdir -p /etc/hotplug.d/firewall 2>/dev/null
_fwh_tmp="/tmp/99-wgopilot-fw.$$"
cat << 'EOF' > "$_fwh_tmp"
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
if [ ! -x /etc/hotplug.d/firewall/99-wgopilot ] || ! cmp -s "$_fwh_tmp" /etc/hotplug.d/firewall/99-wgopilot 2>/dev/null; then
    mv -f "$_fwh_tmp" /etc/hotplug.d/firewall/99-wgopilot 2>/dev/null
    chmod +x /etc/hotplug.d/firewall/99-wgopilot 2>/dev/null
    log_restore "Restored /etc/hotplug.d/firewall/99-wgopilot"
else
    rm -f "$_fwh_tmp" 2>/dev/null
fi

# 4. Re-install Web Cockpit (/www/wgopilot) if wiped by sysupgrade
if [ -d "${INSTALL_DIR}/web" ] && [ ! -L "${INSTALL_DIR}/web" ] && [ ! -f /www/wgopilot/js/app.js ]; then
    mkdir -p /www/wgopilot 2>/dev/null
    cp -r "${INSTALL_DIR}/web/"* /www/wgopilot/ 2>/dev/null
    rm -f /www/wgopilot/img/wgopilot-crest.png 2>/dev/null
    rm -rf /www/wgopilot/img/icons 2>/dev/null
    _wgo_ver=$(tr -d '\r\n ' < "${INSTALL_DIR}/VERSION" 2>/dev/null)
    _wgo_ver=$(printf '%s' "$_wgo_ver" | tr -cd '0-9A-Za-z._-')
    [ -z "$_wgo_ver" ] && _wgo_ver="1.0.0"
    if command -v stamp_web_assets >/dev/null 2>&1; then
        stamp_web_assets "/www/wgopilot" "$_wgo_ver"
    elif [ -f /www/wgopilot/index.html ]; then
        sed -i "s|css/cockpit\.css?v=[^\"']*|css/cockpit.css?v=${_wgo_ver}|g; s|js/app\.js?v=[^\"']*|js/app.js?v=${_wgo_ver}|g" /www/wgopilot/index.html 2>/dev/null || true
        if [ -d /www/wgopilot/js ]; then
            for _jsf in /www/wgopilot/js/*.js; do
                [ -f "$_jsf" ] || continue
                [ "$(basename "$_jsf")" = "docs.js" ] && continue
                sed -i -E "s|(from[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import\(['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"]\))|\1?v=${_wgo_ver}\3|g" "$_jsf" 2>/dev/null || true
            done
        fi
    fi
    if type precompress_web_assets >/dev/null 2>&1; then
        precompress_web_assets
    elif [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1 && command -v gzip >/dev/null 2>&1; then
        for asset in /www/wgopilot/js/*.js /www/wgopilot/css/*.css; do
            [ -f "$asset" ] && gzip -9 -k -f "$asset" 2>/dev/null
        done
    elif [ "$FILES_ONLY" -ne 1 ]; then
        rm -f /www/wgopilot/index.html.gz /www/wgopilot/js/*.gz /www/wgopilot/css/*.gz 2>/dev/null
    fi
    log_restore "Restored Web Cockpit assets in /www/wgopilot"
fi

# 5. Re-install rpcd ucode plugin, POSIX fallback, and ACL permissions if missing
NEED_RPCD_RESTART=0
if [ -f "${INSTALL_DIR}/rpcd/ucode/wgopilot" ]; then
    mkdir -p /usr/share/rpcd/ucode 2>/dev/null
    if [ ! -f /usr/share/rpcd/ucode/wgopilot ] || ! cmp -s "${INSTALL_DIR}/rpcd/ucode/wgopilot" /usr/share/rpcd/ucode/wgopilot 2>/dev/null; then
        cp "${INSTALL_DIR}/rpcd/ucode/wgopilot" /usr/share/rpcd/ucode/wgopilot 2>/dev/null
        NEED_RPCD_RESTART=1
        log_restore "Restored /usr/share/rpcd/ucode/wgopilot"
    fi
fi
if { [ ! -f /usr/lib/rpcd/ucode.so ] || ! command -v ucode >/dev/null 2>&1; } && [ -f "${INSTALL_DIR}/rpcd/wgopilot.sh" ]; then
    mkdir -p /usr/libexec/rpcd 2>/dev/null
    if [ ! -x /usr/libexec/rpcd/wgopilot ] || ! cmp -s "${INSTALL_DIR}/rpcd/wgopilot.sh" /usr/libexec/rpcd/wgopilot 2>/dev/null; then
        cp "${INSTALL_DIR}/rpcd/wgopilot.sh" /usr/libexec/rpcd/wgopilot 2>/dev/null
        chmod +x /usr/libexec/rpcd/wgopilot 2>/dev/null
        NEED_RPCD_RESTART=1
        log_restore "Restored /usr/libexec/rpcd/wgopilot shell rpcd bridge"
    fi
elif [ -f /usr/lib/rpcd/ucode.so ] && command -v ucode >/dev/null 2>&1 && [ -f /usr/share/rpcd/ucode/wgopilot ] && [ -e /usr/libexec/rpcd/wgopilot ]; then
    rm -f /usr/libexec/rpcd/wgopilot 2>/dev/null
    NEED_RPCD_RESTART=1
    log_restore "Removed obsolete shell rpcd bridge in favor of active ucode plugin"
fi
if [ -f "${INSTALL_DIR}/rpcd/luci-app-wgopilot.json" ]; then
    mkdir -p /usr/share/rpcd/acl.d 2>/dev/null
    if [ ! -f /usr/share/rpcd/acl.d/luci-app-wgopilot.json ] || ! cmp -s "${INSTALL_DIR}/rpcd/luci-app-wgopilot.json" /usr/share/rpcd/acl.d/luci-app-wgopilot.json 2>/dev/null; then
        cp "${INSTALL_DIR}/rpcd/luci-app-wgopilot.json" /usr/share/rpcd/acl.d/luci-app-wgopilot.json 2>/dev/null
        NEED_RPCD_RESTART=1
        log_restore "Restored /usr/share/rpcd/acl.d/luci-app-wgopilot.json"
    fi
fi

# 6. Re-install LuCI Top Navigation Menu Hook, Direct Controller & Preload View
NEED_LUCI_CACHE_CLEAR=0
if grep -q '^DISCREET_MODE=.*1' /etc/wgopilot.conf 2>/dev/null; then
    log_restore "Discreet Mode active: skipping Admin Web UI menu, controller, and preload restoration"
else
mkdir -p /usr/share/luci/menu.d 2>/dev/null
if [ -d /usr/share/ucode/luci ]; then
    if [ -f "${INSTALL_DIR}/luci/luci-app-wgopilot.json" ]; then
        if [ ! -f /usr/share/luci/menu.d/luci-app-wgopilot.json ] || ! cmp -s "${INSTALL_DIR}/luci/luci-app-wgopilot.json" /usr/share/luci/menu.d/luci-app-wgopilot.json 2>/dev/null; then
            cp "${INSTALL_DIR}/luci/luci-app-wgopilot.json" /usr/share/luci/menu.d/luci-app-wgopilot.json 2>/dev/null
            NEED_LUCI_CACHE_CLEAR=1
            NEED_RPCD_RESTART=1
            log_restore "Restored Admin Web UI top navigation menu hook"
        fi
    fi
    if [ -f "${INSTALL_DIR}/luci/controller/admin/wgopilot.uc" ]; then
        mkdir -p /usr/share/ucode/luci/controller/admin 2>/dev/null
        if [ ! -f /usr/share/ucode/luci/controller/admin/wgopilot.uc ] || ! cmp -s "${INSTALL_DIR}/luci/controller/admin/wgopilot.uc" /usr/share/ucode/luci/controller/admin/wgopilot.uc 2>/dev/null; then
            cp "${INSTALL_DIR}/luci/controller/admin/wgopilot.uc" /usr/share/ucode/luci/controller/admin/wgopilot.uc 2>/dev/null
            NEED_LUCI_CACHE_CLEAR=1
            log_restore "Restored Admin Web UI direct controller"
        fi
    fi
else
    if [ ! -f /usr/share/luci/menu.d/luci-app-wgopilot.json ]; then
        cat << 'LUCI_VIEW_EOF' > /usr/share/luci/menu.d/luci-app-wgopilot.json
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
        NEED_LUCI_CACHE_CLEAR=1
        NEED_RPCD_RESTART=1
    fi
fi

if [ -d /usr/lib/lua/luci/controller ] && [ -f "${INSTALL_DIR}/luci/controller/wgopilot.lua" ]; then
    if [ ! -f /usr/lib/lua/luci/controller/wgopilot.lua ] || ! cmp -s "${INSTALL_DIR}/luci/controller/wgopilot.lua" /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null; then
        cp "${INSTALL_DIR}/luci/controller/wgopilot.lua" /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null
        chmod 644 /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null
        NEED_LUCI_CACHE_CLEAR=1
        log_restore "Restored Legacy Lua LuCI SSO return controller"
    fi
fi

if [ -f "${INSTALL_DIR}/luci/wgopilot.js" ]; then
    mkdir -p /www/luci-static/resources/view 2>/dev/null
    if [ ! -f /www/luci-static/resources/view/wgopilot.js ] || ! cmp -s "${INSTALL_DIR}/luci/wgopilot.js" /www/luci-static/resources/view/wgopilot.js 2>/dev/null; then
        cp "${INSTALL_DIR}/luci/wgopilot.js" /www/luci-static/resources/view/wgopilot.js 2>/dev/null
        NEED_LUCI_CACHE_CLEAR=1
    fi
fi
if [ -f "${INSTALL_DIR}/luci/preload/wgopilot.js" ]; then
    mkdir -p /www/luci-static/resources/preload 2>/dev/null
    rm -f /www/luci-static/resources/preload/wgopilot.js.gz 2>/dev/null
    if [ ! -f /www/luci-static/resources/preload/wgopilot.js ] || ! cmp -s "${INSTALL_DIR}/luci/preload/wgopilot.js" /www/luci-static/resources/preload/wgopilot.js 2>/dev/null; then
        cp "${INSTALL_DIR}/luci/preload/wgopilot.js" /www/luci-static/resources/preload/wgopilot.js 2>/dev/null
        NEED_LUCI_CACHE_CLEAR=1
    fi
fi
if [ -f /www/luci-static/resources/wgopilot-menu-icon.js ]; then
    rm -f /www/luci-static/resources/wgopilot-menu-icon.js 2>/dev/null
    NEED_LUCI_CACHE_CLEAR=1
fi

for _ut_hdr in /usr/share/ucode/luci/template/themes/*/header.ut; do
    if [ -f "$_ut_hdr" ] && grep -qE "WGOPILOT-LUCI-ICON|wgopilot-menu-icon\.js" "$_ut_hdr" 2>/dev/null; then
        sed -i '/WGOPILOT-LUCI-ICON/d; /wgopilot-menu-icon\.js/d' "$_ut_hdr" 2>/dev/null
        NEED_LUCI_CACHE_CLEAR=1
        log_restore "Removed legacy WGOPilot icon tag from $(basename "$(dirname "$_ut_hdr")")/header.ut"
    fi
done
fi

# 6B. Self-heal armed emergency triggers, polymorphic wrapper, button hooks, duress login & cover surfaces
if [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ] && [ -f /etc/wgopilot.conf ]; then
    _uh_btn=$(get_config_value "DURESS_BTN_MODE" "off" 2>/dev/null || echo "off")
    _uh_dur=$(get_config_value "DURESS_ENABLED" "0" 2>/dev/null || echo "0")
    _uh_dur_ssh=$(get_config_value "DURESS_SSH_ENABLED" "0" 2>/dev/null || echo "0")
    _uh_disc=$(get_config_value "DISCREET_MODE" "0" 2>/dev/null || echo "0")
    _uh_cal=$(get_config_value "COVER_AUDIT_LOG" "0" 2>/dev/null || echo "0")
    _uh_cbg=$(get_config_value "COLD_BOOT_GUARD" "off" 2>/dev/null || echo "off")
    _uh_need_cbg=0
    case "$_uh_cbg" in
        discreet_standby|smart_standby|deadman_10m) _uh_need_cbg=1 ;;
    esac
    if { [ -n "$_uh_btn" ] && [ "$_uh_btn" != "off" ]; } || \
       [ "$_uh_dur" = "1" ] || \
       [ "$_uh_disc" = "1" ] || \
       [ "$_uh_cal" = "1" ] || \
       [ "$_uh_need_cbg" -eq 1 ]; then
        (
            set -- --source-only
            . "${INSTALL_DIR}/helpers/censorship_shield.sh" >/dev/null 2>&1 || exit 0
            command -v ensure_polymorphic_names >/dev/null 2>&1 && ensure_polymorphic_names >/dev/null 2>&1 || true
            if [ -n "$_uh_btn" ] && [ "$_uh_btn" != "off" ] && command -v install_button_trigger_hooks >/dev/null 2>&1; then
                _uh_btn_ok=1
                for _uh_bf in /etc/rc.button/wps /etc/rc.button/BTN_0 /etc/rc.button/BTN_1 /etc/rc.button/switch; do
                    if [ ! -x "$_uh_bf" ] || ! grep -q '# SYS-BTN-HOOK-START' "$_uh_bf" 2>/dev/null || ! grep -q '/proc/uptime' "$_uh_bf" 2>/dev/null || { [ -n "${POLY_WRAPPER:-}" ] && ! grep -qF "$POLY_WRAPPER" "$_uh_bf" 2>/dev/null; }; then
                        _uh_btn_ok=0
                        break
                    fi
                done
                [ "$_uh_btn_ok" -eq 0 ] && install_button_trigger_hooks "$_uh_btn" >/dev/null 2>&1 || true
            fi
            if [ "$_uh_dur" = "1" ] && command -v install_duress_login_hooks >/dev/null 2>&1; then
                _uh_dur_ok=1
                [ ! -x /www/cgi-bin/sys-auth-check ] && _uh_dur_ok=0
                if [ "$_uh_dur_ssh" = "1" ] && { [ ! -f /etc/profile.d/99-sys-net-env.sh ] || { [ -n "${POLY_WRAPPER:-}" ] && ! grep -qF "$POLY_WRAPPER" /etc/profile.d/99-sys-net-env.sh 2>/dev/null; }; }; then
                    _uh_dur_ok=0
                fi
                if [ "$_uh_disc" = "1" ] && { [ -z "${POLY_PRELOAD:-}" ] || [ ! -f "/www/luci-static/resources/preload/${POLY_PRELOAD}" ]; }; then
                    _uh_dur_ok=0
                fi
                if [ "$_uh_dur_ok" -eq 0 ]; then
                    install_duress_login_hooks "${_uh_dur_ssh:-0}" >/dev/null 2>&1 || true
                    [ "$_uh_disc" = "1" ] && rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
                fi
            fi
            if [ "$_uh_disc" = "1" ]; then
                [ ! -x /www/cgi-bin/sys-auth-check ] && command -v ensure_cache_clear_cgi >/dev/null 2>&1 && ensure_cache_clear_cgi >/dev/null 2>&1 || true
                if [ "$_uh_dur" = "1" ] && command -v _install_cover_duress_preload >/dev/null 2>&1 && { [ -z "${POLY_PRELOAD:-}" ] || [ ! -f "/www/luci-static/resources/preload/${POLY_PRELOAD}" ]; }; then
                    _install_cover_duress_preload >/dev/null 2>&1 || true
                    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
                fi
                [ -d /www/wgopilot ] && [ ! -L /www/sys-diag ] && ln -sfn /www/wgopilot /www/sys-diag 2>/dev/null || true
            fi
            if [ "$_uh_cal" = "1" ]; then
                [ ! -x /www/cgi-bin/sys-auth-check ] && command -v ensure_cache_clear_cgi >/dev/null 2>&1 && ensure_cache_clear_cgi >/dev/null 2>&1 || true
                if [ ! -f /etc/profile.d/10-sys-term.sh ] || { [ -n "${POLY_WRAPPER:-}" ] && ! grep -qF "$POLY_WRAPPER" /etc/profile.d/10-sys-term.sh 2>/dev/null; }; then
                    command -v install_cover_audit_term_hook >/dev/null 2>&1 && install_cover_audit_term_hook 1 >/dev/null 2>&1 || true
                fi
            fi
            if [ "$_uh_need_cbg" -eq 1 ] || [ "$_uh_dur" = "1" ]; then
                if [ ! -x /lib/preinit/99_sys_failsafe_guard ] && command -v sync_failsafe_boot_guard >/dev/null 2>&1; then
                    sync_failsafe_boot_guard >/dev/null 2>&1 || true
                fi
            fi
        )
        log_restore "Verified armed emergency triggers & cover surfaces"
    fi
fi

if [ "$NEED_LUCI_CACHE_CLEAR" -eq 1 ]; then
    [ -f /lib/apk/db/installed ] && touch /lib/apk/db/installed 2>/dev/null
    [ -f /usr/lib/opkg/status ] && touch /usr/lib/opkg/status 2>/dev/null
    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
fi
if [ "$FILES_ONLY" -ne 1 ] && [ "$NEED_RPCD_RESTART" -eq 1 ] && [ -x /etc/init.d/rpcd ]; then
    /etc/init.d/rpcd restart >/dev/null 2>&1
fi

if [ "$FILES_ONLY" -ne 1 ]; then
# Prepare Vault directory & interface context before DNS/firewall recovery
[ -f "${INSTALL_DIR}/helpers/vault.sh" ] && . "${INSTALL_DIR}/helpers/vault.sh" 2>/dev/null
if command -v ensure_vault_dir >/dev/null 2>&1; then
    ensure_vault_dir
fi
IFACE_RESTORE="${INTERFACE:-$(detect_interface 2>/dev/null || echo wgopilot)}"
PROV_RESTORE="${PROVIDER:-$(get_config_value PROVIDER nordvpn 2>/dev/null || echo nordvpn)}"

# 8. Post-Upgrade DNS & Internet Fail-Safe Recovery (runs BEFORE online openssl-util recovery)
# Ensure /tmp/resolv.conf.d/resolv.conf.wgopilot is always restored in volatile /tmp
if [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
    if command -v sync_wgopilot_resolv_file >/dev/null 2>&1; then
        sync_wgopilot_resolv_file >/dev/null 2>&1
        log_restore "Re-populated /tmp/resolv.conf.d/resolv.conf.wgopilot"
    else
        mkdir -p /tmp/resolv.conf.d 2>/dev/null
        _rest_dns=$(uci -q get "network.${IFACE_RESTORE:-wgopilot}.dns" 2>/dev/null)
        if [ -z "$_rest_dns" ] && command -v get_provider_default_dns >/dev/null 2>&1; then
            _rest_dns=$(get_provider_default_dns "${PROV_RESTORE:-nordvpn}" 2>/dev/null)
        fi
        _rest_dns="${_rest_dns:-1.1.1.1 9.9.9.9}"
        : > /tmp/resolv.conf.d/resolv.conf.wgopilot
        for _rd in $_rest_dns; do
            printf 'nameserver %s\n' "$_rd" >> /tmp/resolv.conf.d/resolv.conf.wgopilot
        done
        chmod 755 /tmp/resolv.conf.d 2>/dev/null
        chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
        log_restore "Created fallback /tmp/resolv.conf.d/resolv.conf.wgopilot"
    fi
fi
chmod 755 /tmp/resolv.conf.d 2>/dev/null
[ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ] && chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
if [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ]; then
    /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
    if [ -L /tmp/resolv.conf ] || ! grep -q '^nameserver 127\.0\.0\.1' /tmp/resolv.conf 2>/dev/null; then
        rm -f /tmp/resolv.conf 2>/dev/null
        printf "search lan\nnameserver 127.0.0.1\nnameserver ::1\n" > /tmp/resolv.conf 2>/dev/null
        ln -sf /tmp/resolv.conf /etc/resolv.conf 2>/dev/null
    fi
fi

# If dnsmasq failed to start after upgrade (e.g. raw sysupgrade replaced dnsmasq-full with basic dnsmasq
# while /tmp/dnsmasq.d/wgopilot_bypass.conf has nftset= rules), self-heal so LAN DHCP/DNS never dies:
if ! pidof dnsmasq >/dev/null 2>&1; then
    if [ -f /tmp/dnsmasq.d/wgopilot_bypass.conf ] && ! dnsmasq --version 2>/dev/null | grep -qw "nftset"; then
        rm -f /tmp/dnsmasq.d/wgopilot_bypass.conf 2>/dev/null
        log_restore "Removed incompatible nftset config after basic dnsmasq downgrade to keep LAN DNS/DHCP alive"
    fi
    /etc/init.d/dnsmasq restart >/dev/null 2>&1
fi

# Restore Domain & Device Split-Tunneling rules if /etc/wgopilot_domains.conf has entries (skip during Cover Standby)
if [ ! -f /tmp/wgopilot_standby_paused ]; then
    if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && [ -f "${INSTALL_DIR}/helpers/domain_bypass.sh" ]; then
        if ! ls /tmp/dnsmasq*.d/wgopilot_bypass.conf >/dev/null 2>&1; then
            sh "${INSTALL_DIR}/helpers/domain_bypass.sh" --apply >/dev/null 2>&1 || true
            log_restore "Re-applied Domain Split-Tunneling rules from ${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
        fi
    fi
    if [ -f "${INSTALL_DIR}/helpers/split_tunnel.sh" ]; then
        sh "${INSTALL_DIR}/helpers/split_tunnel.sh" --sync >/dev/null 2>&1
    fi
    if [ "$(get_config_value "KILL_SWITCH" "1" 2>/dev/null)" != "0" ]; then
        if [ "$(detect_fw_engine 2>/dev/null)" != "fw4" ] || nft list table inet fw4 >/dev/null 2>&1; then
            command -v apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard --force >/dev/null 2>&1 || true
        fi
    fi
    if [ "$(get_config_value "SERVER_ENABLED" "0" 2>/dev/null)" = "1" ] && [ -f "${INSTALL_DIR}/helpers/server_manager.sh" ]; then
        sh "${INSTALL_DIR}/helpers/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
    fi
fi

# 7. Self-Heal Vault Private Key from UCI Network & Rebind Vault Shadow Backups After Upgrade
_restore_vault_keys_and_rebind() {
    if command -v vault_rebind_all_secrets >/dev/null 2>&1; then
        vault_rebind_all_secrets >/dev/null 2>&1 || true
    fi
    if command -v vault_store_secret >/dev/null 2>&1; then
        _uci_pk=$(uci -q get "network.${IFACE_RESTORE}.private_key" 2>/dev/null)
        if [ -n "$_uci_pk" ]; then
            if ! command -v vault_has_secret >/dev/null 2>&1 || ! vault_has_secret "$PROV_RESTORE" 2>/dev/null; then
                if command -v is_wireguard_key_valid >/dev/null 2>&1 && is_wireguard_key_valid "$_uci_pk"; then
                    vault_store_secret "$PROV_RESTORE" "$_uci_pk" >/dev/null 2>&1
                    log_restore "Self-healed encrypted Vault private key for ${PROV_RESTORE} from UCI network.${IFACE_RESTORE}"
                fi
            fi
        fi
        unset -v _uci_pk
    fi
}

_recover_openssl_and_vault() {
    if [ -n "$(ip -4 route show default 2>/dev/null)" ] && command -v is_physical_wan_online >/dev/null 2>&1 && is_physical_wan_online >/dev/null 2>&1; then
        log_restore "WAN online: attempting to restore openssl-util for Hardware Vault decryption..."
        command -v pkg_update >/dev/null 2>&1 && pkg_update >/dev/null 2>&1 || true
        if command -v pkg_install >/dev/null 2>&1 && pkg_install openssl-util >/dev/null 2>&1 && command -v openssl >/dev/null 2>&1; then
            log_restore "Restored openssl-util successfully; Hardware Vault .enc decryption is active"
        else
            log_restore "WARNING: Auto-install of openssl-util did not complete — run wgopilot repair or ${_pkg_mgr_hint}"
        fi
    fi
    _restore_vault_keys_and_rebind
}

_vault_dir="${DIR_VAULT:-/etc/wgopilot/vault}"
_has_enc_vault=0
for _vf in "${_vault_dir}/"*.enc "${_vault_dir}/.backup/"*.enc; do
    if [ -s "$_vf" ]; then
        _has_enc_vault=1
        break
    fi
done
if [ "$_has_enc_vault" -eq 1 ] && ! command -v openssl >/dev/null 2>&1; then
    _pkg_mgr_hint="opkg install openssl-util"
    command -v detect_pkg_mgr >/dev/null 2>&1 && [ "$(detect_pkg_mgr)" = "apk" ] && _pkg_mgr_hint="apk add openssl-util"
    log_restore "WARNING: openssl-util missing after sysupgrade — run wgopilot repair or opkg/apk install openssl-util (${_pkg_mgr_hint})"
    if [ "$FORCE" -eq 1 ]; then
        _recover_openssl_and_vault
    else
        ( _recover_openssl_and_vault ) </dev/null >/dev/null 2>&1 &
    fi
else
    _restore_vault_keys_and_rebind
fi
fi

# 9. Ensure /etc/uci-defaults/99-wgopilot-restore and /etc/sysupgrade.conf are registered
mkdir -p /etc/uci-defaults 2>/dev/null
TMP_RESTORE="/tmp/99-wgopilot-restore.$$"
cat << 'UCI_DEF_EOF' > "$TMP_RESTORE"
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
chmod +x "$TMP_RESTORE" 2>/dev/null
RESTORE_SCRIPT="/etc/uci-defaults/99-wgopilot-restore"
if [ ! -f "$RESTORE_SCRIPT" ] || ! cmp -s "$TMP_RESTORE" "$RESTORE_SCRIPT" 2>/dev/null; then
    mv -f "$TMP_RESTORE" "$RESTORE_SCRIPT" 2>/dev/null
    chmod +x "$RESTORE_SCRIPT" 2>/dev/null
else
    rm -f "$TMP_RESTORE" 2>/dev/null
fi

[ -f /etc/sysupgrade.conf ] || touch /etc/sysupgrade.conf 2>/dev/null
if grep -qE '^(/tmp/wgopilot_standby\.conf|/www/luci-static/resources/wgopilot-menu-icon\.js)$' /etc/sysupgrade.conf 2>/dev/null; then
    sed -i '\#^/tmp/wgopilot_standby\.conf$#d; \|^/www/luci-static/resources/wgopilot-menu-icon\.js$|d' /etc/sysupgrade.conf 2>/dev/null
fi
for ENTRY in \
    "$INSTALL_DIR" \
    "/usr/bin/wgopilot" \
    "/etc/rc.local" \
    "/etc/init.d/wgopilot" \
    "/etc/uci-defaults/99-wgopilot-restore" \
    "/etc/crontabs/root" \
    "/etc/profile.d/99-wgopilot-debug.sh" \
    "/etc/wgopilot" \
    "/etc/wgopilot/INSTALL_RECEIPT.txt" \
    "/etc/wgopilot/bedtime_saved_bypass" \
    "/etc/wgopilot.conf" \
    "/etc/wgopilot_session" \
    "/etc/wgopilot/vault" \
    "/etc/wgopilot/wg_config" \
    "/etc/wgopilot/ovpn_config" \
    "/etc/wgopilot/server" \
    "/etc/wgopilot/hooks" \
    "/etc/wgopilot/app_catalog.conf" \
    "/etc/wgopilot/bypass_presets.conf" \
    "/etc/wgopilot/i18n_active.json" \
    "/etc/wgopilot_dns_resolvers.conf" \
    "/etc/wgopilot_domains.conf" \
    "/etc/wgopilot_iface_bypass.conf" \
    "/etc/wgopilot_devices.conf" \
    "/etc/wgopilot_devices_blocked.conf" \
    "/etc/wgopilot_devices_strict.conf" \
    "/etc/wgopilot_devices_vpn.conf" \
    "/etc/wgopilot_links.conf" \
    "/etc/wgopilot_notes" \
    "/etc/wgopilot_notify.conf" \
    "/etc/hotplug.d/iface/99-wgopilot" \
    "/etc/hotplug.d/firewall/99-wgopilot" \
    "/etc/sysctl.d/99-wgopilot-tuning.conf" \
    "/etc/nftables.d/90-wgopilot-bypass.nft" \
    "/etc/nftables.d/91-wgopilot-ttl.nft" \
    "/usr/share/rpcd/ucode/wgopilot" \
    "/usr/libexec/rpcd/wgopilot" \
    "/usr/share/rpcd/acl.d/luci-app-wgopilot.json" \
    "/usr/share/luci/menu.d/luci-app-wgopilot.json" \
    "/usr/share/ucode/luci/controller/admin/wgopilot.uc" \
    "/usr/lib/lua/luci/controller/wgopilot.lua" \
    "/www/luci-static/resources/view/wgopilot.js" \
    "/www/luci-static/resources/preload/wgopilot.js" \
    "/www/wgopilot"; do
    if ! grep -qxF "$ENTRY" /etc/sysupgrade.conf 2>/dev/null; then
        echo "$ENTRY" >> /etc/sysupgrade.conf
    fi
done

if [ "$FILES_ONLY" -ne 1 ]; then
    touch "$DONE_MARKER" 2>/dev/null
fi

exit 0

