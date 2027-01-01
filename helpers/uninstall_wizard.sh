#!/bin/sh
# ==============================================================================
# Helper: Comprehensive Clean Uninstall & Router Restoration Wizard
# ==============================================================================

export WGOPILOT_UNINSTALLING=1
HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

INSTALLED_PKGS_FILE="${PATH_INSTALLED_PKGS:-/etc/wgopilot/installed_packages.list}"

run_uninstall_wizard() {
    export WGOPILOT_UNINSTALLING=1
    command -v load_config >/dev/null 2>&1 && [ -f "${CONF_FILE:-/etc/wgopilot.conf}" ] && load_config || true
    clear_screen
    hr
    echo "    🧹  WGOPILOT COMPLETE UNINSTALL 🧹   "
    hr
    echo "This wizard completely removes wgopilot"
    echo "and restores your router's network."
    echo ""
    echo "Steps performed:"
    echo "  1. Stop VPN interface & routes"
    echo "  2. Restore network config & WAN"
    echo "  3. Re-enable native firewall forward"
    echo "  4. Remove domain bypass & nftables"
    echo "  5. Optionally remove packages"
    echo "  6. Clean cron, boot, & hotplug tasks"
    echo "  7. Securely clear secret vault"
    echo "  8. Optionally remove script files"
    hr
    echo ""

    local auto_yes=0
    for _arg in "$@"; do
        case "$_arg" in
            -y|--yes|--auto)
                auto_yes=1
                export WGOPILOT_NO_PROMPT=1
                ;;
        esac
    done

    if [ "$WGOPILOT_UNINSTALL_CONFIRM" = "1" ] || [ "$auto_yes" = "1" ]; then
        echo "Auto-confirm: proceeding with uninstall."
    elif ! confirm_prompt "Proceed with uninstallation?" "n" "uninstall"; then
        echo "⏩ Uninstallation cancelled."
        pause "Press Enter to return..."
        return 0
    fi

    echo ""
    hr
    echo "  STEP 1: NETWORK & ROUTING TEARDOWN      "
    hr
    echo "Stopping VPN tunnel interface..."
    local _tun_ips=""
    if command -v ip >/dev/null 2>&1; then
        local _ti_dev _ti_ip
        for _ti_dev in "$INTERFACE" tun_ovpn; do
            [ -n "$_ti_dev" ] || continue
            for _ti_ip in $(ip -4 addr show dev "$_ti_dev" 2>/dev/null | awk '/inet /{sub(/\/.*/, "", $2); print $2}'); do
                [ -n "$_ti_ip" ] && _tun_ips="${_tun_ips}${_tun_ips:+ }${_ti_ip}"
            done
        done
    fi
    if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
        sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
    fi
    if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        sh "${HELPERS_DIR}/server_manager.sh" --stop-ovpn-server >/dev/null 2>&1 || true
    fi
    if command -v safe_pkill_f >/dev/null 2>&1; then
        safe_pkill_f openvpn 2>/dev/null || true
    elif command -v pkill >/dev/null 2>&1; then
        pkill -f openvpn 2>/dev/null || true
    else
        killall openvpn 2>/dev/null || true
    fi
    if command -v ifdown >/dev/null 2>&1; then
        ifdown "$INTERFACE" 2>/dev/null
    fi
    if command -v ip >/dev/null 2>&1; then
        ip link set dev "$INTERFACE" down 2>/dev/null
        ip link set dev tun_ovpn down 2>/dev/null || true
        local pbr_tbl="${PBR_TABLE_ID:-100}"
        ip rule del fwmark 0x100 lookup "$pbr_tbl" 2>/dev/null
        ip -6 rule del fwmark 0x100 lookup "$pbr_tbl" 2>/dev/null || true
        ip rule show 2>/dev/null | grep "lookup ${pbr_tbl}" | awk -F: '{print $1}' | while read -r prio; do
            ip rule del priority "$prio" 2>/dev/null
        done
        ip -6 rule show 2>/dev/null | grep "lookup ${pbr_tbl}" | awk -F: '{print $1}' | while read -r prio6; do
            ip -6 rule del priority "$prio6" 2>/dev/null
        done
        while ip rule show 2>/dev/null | grep -q '^999:'; do
            ip rule del pref 999 2>/dev/null || break
        done
        while ip rule show 2>/dev/null | grep -q 'suppress_prefixlength 1'; do
            ip rule del lookup main suppress_prefixlength 1 2>/dev/null || break
        done
        ip route flush table "$pbr_tbl" 2>/dev/null
        ip -6 route flush table "$pbr_tbl" 2>/dev/null || true
    fi
    clean_stale_routes
    rm -f "${PATH_PINNED_ROUTES:-/tmp/wgopilot_pinned_routes}" 2>/dev/null
    enable_ipv6 >/dev/null 2>&1
    command -v enforce_no_isp_peerdns >/dev/null 2>&1 && enforce_no_isp_peerdns 0 >/dev/null 2>&1
    command -v apply_dnsmasq_wan_leak_shield >/dev/null 2>&1 && apply_dnsmasq_wan_leak_shield 0 >/dev/null 2>&1
    echo "✓ VPN tunnel stopped & routes flushed."

    echo ""
    hr
    echo "  STEP 2: ROUTER NETWORK RESTORATION      "
    hr
    local bak_dir="${DIR_BACKUPS:-/etc/wgopilot/backups}"
    local latest_bak=$(ls -1t "${bak_dir}"/network_config_*.bak 2>/dev/null | head -n1)

    # Safe surgical removal: delete only wgopilot interface and peer (preserves all other network changes)
    echo "Cleaning '${INTERFACE}' from network..."
    uci -q delete network.${INTERFACE}
    net_delete_type "wireguard_${INTERFACE}" >/dev/null 2>&1
    net_delete_type "amneziawg_${INTERFACE}" >/dev/null 2>&1
    uci -q delete network.tun_ovpn 2>/dev/null
    uci -q delete network.tun_ovpnsrv 2>/dev/null
    uci -q delete network.tun_ovpnsrv_tcp 2>/dev/null
    if uci -q get network.wgserver >/dev/null 2>&1; then
        ifdown wgserver 2>/dev/null
        uci -q delete network.wgserver
        net_delete_type wireguard_wgserver >/dev/null 2>&1
        net_delete_type amneziawg_wgserver >/dev/null 2>&1
        echo "✓ Removed wgserver from UCI network."
    fi
    uci commit network 2>/dev/null
    echo "✓ Removed ${INTERFACE} from UCI network."

    if [ -n "$latest_bak" ] && [ -f "$latest_bak" ]; then
        echo ""
        echo "Found pre-install network backup:"
        echo "  $(basename "$latest_bak")"
        if confirm_prompt "Restore entire network config from backup? (Warning: Reverts all network changes made since install)" "n" "uninstall"; then
            cp "$latest_bak" /etc/config/network
            chmod 600 /etc/config/network 2>/dev/null
            uci commit network 2>/dev/null
            echo "✓ Restored /etc/config/network backup."
        fi
    fi

    echo ""
    hr
    echo "  STEP 3: FIREWALL & KILL SWITCH RESTORE  "
    hr
    echo "Restoring native LAN -> WAN forwarding..."
    local lan_z=$(detect_lan_firewall_zone)
    local wan_z=$(detect_wan_firewall_zone)
    for fwd in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
        [ "$fwd" = "wgopilot_ipv6_native_fwd" ] && continue
        local src=$(uci -q get firewall.${fwd}.src)
        local dest=$(uci -q get firewall.${fwd}.dest)
        if [ "$src" = "$lan_z" ] && [ "$dest" = "$wan_z" ]; then
            uci set firewall.${fwd}.enabled='1'
        fi
    done

    # Remove only wgopilot-associated zones and forwardings.
    # (Deletes re-query each time: anonymous section indexes shift after a delete.)
    fw_delete_type_where zone name wgopilot >/dev/null
    [ "$INTERFACE" != "wgopilot" ] && fw_delete_type_where zone name "$INTERFACE" >/dev/null
    for z in $(uci -q show firewall | sed -n 's/^firewall\.\([^.=]*\)=zone$/\1/p'); do
        local zname=$(uci -q get firewall.${z}.name)
        local znet=$(uci -q get firewall.${z}.network)
        if [ "$zname" = "vpn" ]; then
            # If named vpn, check if other interfaces share this zone
            if printf ' %s ' "$znet" | grep -qF " ${INTERFACE} "; then
                local remaining_net="" _zn
                for _zn in $znet; do
                    [ "$_zn" = "$INTERFACE" ] && continue
                    remaining_net="${remaining_net:+${remaining_net} }${_zn}"
                done
                if [ -n "$remaining_net" ]; then
                    uci set firewall.${z}.network="$remaining_net"
                else
                    uci -q delete firewall.${z}
                    break
                fi
            fi
        fi
    done
    fw_delete_type_where forwarding dest wgopilot >/dev/null
    [ "$INTERFACE" != "wgopilot" ] && fw_delete_type_where forwarding dest "$INTERFACE" >/dev/null

    uci -q delete firewall.wgopilot_block_ipv6 2>/dev/null
    uci -q delete firewall.wgopilot_block_ipv6_out 2>/dev/null
    uci -q delete firewall.wgopilot_ipv6_native_fwd 2>/dev/null
    uci -q delete firewall.wgopilot_block_dot 2>/dev/null
    uci -q delete firewall.wgopilot_block_dot_wgs 2>/dev/null
    uci -q delete firewall.wgopilot_block_quic 2>/dev/null
    uci -q delete firewall.wgopilot_block_quic_wgs 2>/dev/null
    uci -q delete firewall.wgopilot_fw_hook 2>/dev/null
    uci -q delete firewall.wgopilot_dns_hijack 2>/dev/null
    uci -q delete firewall.wgopilot_domain_bypass_allow 2>/dev/null
    uci -q delete firewall.wgopilot_ovpnsrv_tcp_redir 2>/dev/null
    uci -q delete firewall.wgopilot_rg_redir 2>/dev/null
    rm -f /tmp/wgopilot_bypass_v4.cache /tmp/wgopilot_drift.json 2>/dev/null
    fw_delete_sections '^VPN-Port-Forward$' >/dev/null
    fw_delete_sections '^VPN-Bypass' >/dev/null
    fw_delete_sections '^VPN-Domain-Bypass-Allow$' >/dev/null
    fw_delete_sections '^(Allow-WireGuard-Server|Allow-OpenVPN-Server|Allow-WGOPilot-OVPN-Server-UDP|Allow-WGOPilot-OVPN-Server-TCP|Allow-WGServer-DNS|Reject-WGServer-Router-Admin|Reject-WGServer-LAN-Forward|Reject-WGServer-RFC1918|wgserver)' >/dev/null
    fw_delete_type_where zone name wgserver >/dev/null
    fw_delete_type_where forwarding src wgserver >/dev/null
    fw_delete_type_where forwarding dest wgserver >/dev/null
    fw_delete_type_where zone name ovpnserver >/dev/null
    fw_delete_type_where forwarding src ovpnserver >/dev/null
    fw_delete_type_where forwarding dest ovpnserver >/dev/null
    # Remove DoH/iCloud canary blocks and legacy rebind_whitelist from dnsmasq UCI
    local _dhcp_dirty=0 _canary=""
    for _canary in /use-application-dns.net/ /mask.icloud.com/ /mask-h2.icloud.com/ /mask.apple-dns.net/ /mask-api.fe.apple-dns.net/ /mask-t.apple-dns.net/; do
        if uci -q get dhcp.@dnsmasq[0].address 2>/dev/null | grep -qF "$_canary"; then
            uci -q del_list dhcp.@dnsmasq[0].address="$_canary" 2>/dev/null && _dhcp_dirty=1
        fi
    done
    if uci -q get dhcp.@dnsmasq[0].rebind_whitelist >/dev/null 2>&1; then
        uci -q delete dhcp.@dnsmasq[0].rebind_whitelist 2>/dev/null && _dhcp_dirty=1
    fi
    if [ "$_dhcp_dirty" -eq 1 ]; then
        uci commit dhcp 2>/dev/null || true
    fi
    # Policy-routing leftovers from split tunneling
    local _pbr_t="${PBR_TABLE_ID:-100}"
    while ip rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do
        ip rule del lookup "$_pbr_t" 2>/dev/null || break
    done
    while ip -6 rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do
        ip -6 rule del lookup "$_pbr_t" 2>/dev/null || break
    done
    while ip rule show 2>/dev/null | grep -q '^999:'; do
        ip rule del pref 999 2>/dev/null || break
    done
    while ip rule show 2>/dev/null | grep -q 'suppress_prefixlength 1'; do
        ip rule del lookup main suppress_prefixlength 1 2>/dev/null || break
    done
    ip route flush table "$_pbr_t" 2>/dev/null
    ip -6 route flush table "$_pbr_t" 2>/dev/null || true
    ip route flush cache 2>/dev/null || true
    ip neigh flush all 2>/dev/null || true
    if [ -n "$_tun_ips" ] && command -v conntrack >/dev/null 2>&1; then
        local _tip
        for _tip in $_tun_ips; do
            conntrack -D -q "$_tip" >/dev/null 2>&1 || true
        done
    fi
    rm -f /tmp/wgopilot_port_forward* 2>/dev/null
    if command -v safe_pkill_f >/dev/null 2>&1; then
        safe_pkill_f "port_forward.sh" 2>/dev/null || true
    elif command -v pkill >/dev/null 2>&1; then
        pkill -f "port_forward.sh" 2>/dev/null || true
    else
        local _pf_pid
        for _pf_pid in $(ps w 2>/dev/null | awk '/port_forward\.sh/ && !/awk/ {print $1}'); do
            kill "$_pf_pid" 2>/dev/null || true
        done
    fi
    _safe_del_v6_unreachable_default 1
    _safe_del_v6_unreachable_default 1024
    uci commit firewall 2>/dev/null

    # Remove dnsmasq bypass/shield/domestic rules and reload dnsmasq BEFORE removing the wan_bypass_v4 nftset
    if ls /tmp/dnsmasq.d/wgopilot_*.conf /tmp/dnsmasq.cfg*/wgopilot_*.conf >/dev/null 2>&1; then
        rm -f /tmp/dnsmasq.d/wgopilot_*.conf /tmp/dnsmasq.cfg*/wgopilot_*.conf 2>/dev/null
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || /etc/init.d/dnsmasq restart >/dev/null 2>&1
    elif [ "$_dhcp_dirty" -eq 1 ]; then
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || /etc/init.d/dnsmasq restart >/dev/null 2>&1
    fi

    local nft_bypass="${PATH_NFT_BYPASS:-/etc/nftables.d/90-wgopilot-bypass.nft}"
    if [ -f "$nft_bypass" ]; then
        echo "Removing domain bypass nftables hook..."
        rm -f "$nft_bypass" 2>/dev/null
    fi
    rm -f /etc/nftables.d/*wgopilot* /etc/sysctl.d/99-wgopilot-tuning.conf 2>/dev/null

    /etc/init.d/firewall restart >/dev/null 2>&1 || /etc/init.d/firewall reload >/dev/null 2>&1
    echo "✓ Native firewall restored and reloaded."

    echo ""
    hr
    echo "  STEP 4: PACKAGE REMOVAL WIZARD          "
    hr
    local pkg_mgr=$(detect_pkg_mgr)

    local candidates=""
    if [ -f "$INSTALLED_PKGS_FILE" ]; then
        candidates=$(< "$INSTALLED_PKGS_FILE" tr '\n' ' ' 2>/dev/null)
    fi

    if [ -z "$candidates" ]; then
        echo "No recorded packages to remove."
        echo "⏩ Skipping package removal."
    else
        echo "Packages recorded during wgopilot setup:"
        hd
        for P in $candidates; do
            echo "   • $P"
        done
        hd
        echo ""

        local _rm_pkgs_env=""
        if [ -n "${WGOPILOT_UNINSTALL_REMOVE_PKGS:-}" ]; then
            _rm_pkgs_env=$(printf '%s' "$WGOPILOT_UNINSTALL_REMOVE_PKGS" | tr ',' ' ')
        fi
        if [ -n "$_rm_pkgs_env" ] || confirm_prompt "Review and optionally remove packages?" "n" "uninstall"; then
            for P in $candidates; do
                echo ""
                local _do_rm_pkg=0
                if [ -n "$_rm_pkgs_env" ]; then
                    case " $_rm_pkgs_env " in
                        *" all "*|*" ${P} "*) _do_rm_pkg=1 ;;
                    esac
                elif confirm_prompt "Uninstall package '${P}'?" "n" "uninstall"; then
                    _do_rm_pkg=1
                fi
                if [ "$_do_rm_pkg" -eq 1 ]; then
                    if [ "$P" = "dnsmasq-full" ]; then
                        echo "Reverting to standard dnsmasq..."
                        mkdir -p /tmp 2>/dev/null
                        printf "nameserver 1.1.1.1\nnameserver 9.9.9.9\n" > /tmp/resolv.conf.wgopilot_bootstrap
                        if [ ! -s /tmp/resolv.conf ] || grep -q '127.0.0.1' /tmp/resolv.conf; then
                            cp -f /tmp/resolv.conf.wgopilot_bootstrap /tmp/resolv.conf 2>/dev/null
                        fi
                        if [ "$pkg_mgr" = "opkg" ]; then
                            opkg remove dnsmasq-full --force-depends >/dev/null 2>&1
                        elif [ "$pkg_mgr" = "apk" ]; then
                            apk del dnsmasq-full >/dev/null 2>&1 || pkg_remove dnsmasq-full
                        else
                            pkg_remove dnsmasq-full
                        fi
                        if pkg_install dnsmasq; then
                            rm -f /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
                            /etc/init.d/dnsmasq restart >/dev/null 2>&1
                            echo "✓ Restored standard dnsmasq."
                        else
                            echo "⚠️ Could not install dnsmasq; kept bootstrap DNS."
                        fi
                    else
                        echo "Removing ${P}..."
                        pkg_remove "$P"
                        echo "✓ Removed ${P}."
                    fi
                else
                    echo "⏩ Keeping ${P}."
                fi
            done
        else
            echo "⏩ Keeping all installed packages."
        fi
    fi

    echo ""
    hr
    echo "  STEP 5: AUTOMATION & HOOKS CLEANUP      "
    hr
    echo "Stopping and removing init service..."
    if [ -f "/etc/init.d/wgopilot" ]; then
        /etc/init.d/wgopilot disable >/dev/null 2>&1
        /etc/init.d/wgopilot stop >/dev/null 2>&1
        rm -f /etc/init.d/wgopilot
    fi

    echo "Removing cron jobs..."
    local cron_f="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
    remove_all_wgopilot_cron "$cron_f" 2>/dev/null

    echo "Removing triggers from /etc/rc.local..."
    sed -i '/\/wgopilot\//d' /etc/rc.local 2>/dev/null

    echo "Removing hotplug scripts..."
    rm -f /etc/hotplug.d/iface/99-wgopilot /etc/hotplug.d/firewall/99-wgopilot /etc/profile.d/99-wgopilot-debug.sh 2>/dev/null

    local bak_hotplugs=$(ls /etc/hotplug.d/iface/*.bak 2>/dev/null)
    if [ -n "$bak_hotplugs" ]; then
        echo "Found archived hotplug script(s):"
        for b in $bak_hotplugs; do
            echo "   • $(basename "$b")"
        done
        if confirm_prompt "Restore archived hotplug script(s)?" "y" "uninstall"; then
            for b in $bak_hotplugs; do
                local orig="${b%.bak}"
                mv "$b" "$orig" 2>/dev/null
                echo "  [+] Restored $(basename "$orig")"
            done
        fi
    fi

    echo "Cleaning hooks in /etc/sysupgrade.conf..."
    for _sys_hook in \
        "/usr/bin/wgopilot" \
        "/etc/init.d/wgopilot" \
        "/etc/uci-defaults/99-wgopilot-restore" \
        "/etc/hotplug.d/iface/99-wgopilot" \
        "/etc/hotplug.d/firewall/99-wgopilot" \
        "/etc/profile.d/99-wgopilot-debug.sh" \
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
        "/www/luci-static/resources/view/wgopilot/cockpit.js" \
        "/www/luci-static/resources/preload/wgopilot.js" \
        "/www/luci-static/resources/wgopilot-menu-icon.js" \
        "/www/wgopilot" \
        "/www/sys-diag" \
        "/www/cgi-bin/sys-auth-check" \
        "/etc/nginx/gl-conf.d/wgopilot.conf" \
        "/etc/wgopilot/bedtime_saved_bypass"; do
        sed -i "\#^${_sys_hook}\$#d" /etc/sysupgrade.conf 2>/dev/null
    done
    rm -f /etc/uci-defaults/99-wgopilot-restore 2>/dev/null

    for _pw in /usr/libexec/netifd-health /usr/libexec/ubus-syncd /usr/libexec/procd-led-sync; do
        if [ -f "$_pw" ] && grep -q 'wgopilot' "$_pw" 2>/dev/null; then
            rm -f "$_pw" 2>/dev/null
            sed -i "\#^${_pw}\$#d" /etc/sysupgrade.conf 2>/dev/null
        fi
    done
    for _ph in /etc/hotplug.d/iface/14-eth-coalesce /etc/hotplug.d/iface/22-neigh-gc /etc/hotplug.d/iface/31-bridge-stp /etc/hotplug.d/iface/18-route-mtu; do
        if [ -f "$_ph" ] && grep -qE 'wgopilot|censorship_shield' "$_ph" 2>/dev/null; then
            rm -f "$_ph" 2>/dev/null
            sed -i "\#^${_ph}\$#d" /etc/sysupgrade.conf 2>/dev/null
        fi
    done

    echo "Removing /usr/bin/wgopilot symlink..."
    rm -f /usr/bin/wgopilot 2>/dev/null

    echo "Removing Web Cockpit & Admin UI hooks..."
    rm -rf /www/wgopilot /www/sys-diag /www/cgi-bin/sys-auth-check 2>/dev/null
    rm -f /usr/share/rpcd/ucode/wgopilot 2>/dev/null
    rm -f /usr/libexec/rpcd/wgopilot 2>/dev/null
    rm -f /usr/share/rpcd/acl.d/luci-app-wgopilot.json 2>/dev/null
    rm -f /usr/share/luci/menu.d/luci-app-wgopilot.json 2>/dev/null
    rm -f /usr/share/ucode/luci/controller/admin/wgopilot.uc 2>/dev/null
    rm -f /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null
    rm -f /www/luci-static/resources/view/wgopilot.js /www/luci-static/resources/view/wgopilot.js.gz 2>/dev/null
    rm -rf /www/luci-static/resources/view/wgopilot 2>/dev/null
    rm -f /www/luci-static/resources/preload/wgopilot.js /www/luci-static/resources/preload/wgopilot.js.gz 2>/dev/null
    rm -f /www/luci-static/resources/wgopilot-menu-icon.js /www/luci-static/resources/wgopilot-menu-icon.js.gz 2>/dev/null
    for _ut_hdr in /usr/share/ucode/luci/template/themes/*/header.ut; do
        [ -f "$_ut_hdr" ] && sed -i '/WGOPILOT-LUCI-ICON/d; /wgopilot-menu-icon\.js/d' "$_ut_hdr" 2>/dev/null
    done
    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
    _removed_gl_nginx=0
    if [ -f /etc/nginx/gl-conf.d/wgopilot.conf ]; then
        rm -f /etc/nginx/gl-conf.d/wgopilot.conf 2>/dev/null
        _removed_gl_nginx=1
    fi
    sed -i '/usage_tracker.sh/d' /etc/crontabs/root 2>/dev/null
    rm -rf /tmp/wgopilot_usage 2>/dev/null
    if [ -x /etc/init.d/rpcd ]; then /etc/init.d/rpcd restart >/dev/null 2>&1; fi
    if [ -x /etc/init.d/uhttpd ]; then /etc/init.d/uhttpd restart >/dev/null 2>&1; fi
    if [ -x /etc/init.d/nginx ] && { [ "$_removed_gl_nginx" -eq 1 ] || pidof nginx >/dev/null 2>&1 || /etc/init.d/nginx enabled >/dev/null 2>&1; }; then
        /etc/init.d/nginx reload >/dev/null 2>&1 || /etc/init.d/nginx restart >/dev/null 2>&1
    fi

    echo "Stopping background cache/autopilot..."
    for bg_pid in $(ps w 2>/dev/null | grep -E 'build_cache\.sh|autopilot\.sh|sync_airports\.sh|helpers/providers/' | grep -v grep | awk '{print $1}'); do
        kill -TERM "$bg_pid" 2>/dev/null || kill "$bg_pid" 2>/dev/null
    done
    # Final post-hotplug/post-daemon flush of policy routing table so no late event leaves residue
    while ip rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do
        ip rule del lookup "$_pbr_t" 2>/dev/null || break
    done
    while ip -6 rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do
        ip -6 rule del lookup "$_pbr_t" 2>/dev/null || break
    done
    ip route flush table "$_pbr_t" 2>/dev/null || true
    ip -6 route flush table "$_pbr_t" 2>/dev/null || true
    ip route flush cache 2>/dev/null || true

    echo "Cleaning temporary files & caches..."
    local _had_dm_leftover=0
    ls /tmp/dnsmasq.d/wgopilot_*.conf /tmp/dnsmasq.cfg*/wgopilot_*.conf >/dev/null 2>&1 && _had_dm_leftover=1
    if [ -f /tmp/pia_token ]; then
        if [ -c /dev/urandom ]; then
            dd if=/dev/urandom of=/tmp/pia_token bs=1024 count=1 conv=notrunc >/dev/null 2>&1 || true
            : > /tmp/pia_token 2>/dev/null || true
        fi
        rm -f /tmp/pia_token 2>/dev/null
    fi
    rm -f /tmp/wgopilot* /tmp/.wgop_sec_* /tmp/vpn_* /tmp/picked_location.txt /tmp/picked_location.*.txt /tmp/speedtest_up.tmp /tmp/speedtest_up_* \
          /tmp/pia_token.tmp.* /tmp/pia_server_vip /tmp/airport_sync.log /tmp/airports.txt.bak /tmp/airports_raw.*dat \
          /tmp/static_*_idx.*tmp /tmp/static_pool_*.tmp /tmp/static_sb_pick.tmp \
          /tmp/wgp_conf_pre.* /tmp/wgp_edit* /tmp/wg_adv_psk_* /tmp/wg_vault_confs_* /etc/wgopilot.conf.conflict.* \
          /tmp/active_devices.txt /tmp/dnsmasq.d/wgopilot_*.conf /tmp/dnsmasq.cfg*/wgopilot_*.conf /tmp/wgopilot.lock 2>/dev/null
    rm -rf /tmp/wgopilot_cache /tmp/wgopilot.lock.d /tmp/wgopilot_*.lock.d /tmp/wgopilot_update_stage_* /tmp/wgopilot_restore_stage.* /tmp/wgopilot_ipk_build_* 2>/dev/null
    [ "$_had_dm_leftover" -eq 1 ] && { /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true; }

    local act_led=$(get_config_value "LED_DEVICE")
    if [ -n "$act_led" ] && [ -d "/sys/class/leds/${act_led}" ]; then
        echo "Restoring router LED trigger..."
        local orig_trig=$(get_config_value "LED_ORIG_TRIGGER")
        orig_trig=${orig_trig:-"default-on"}
        echo "$orig_trig" > "/sys/class/leds/${act_led}/trigger" 2>/dev/null
    fi

    echo "✓ System hooks and jobs cleaned."

    echo ""
    hr
    echo "  STEP 6: SAVED CONFIGS (wg_config)       "
    hr
    local vpn_cfg_dir="${DIR_CONFIG:-${CONFIG_DIR:-/etc/wgopilot/wg_config}}"
    local ovpn_cfg_dir="${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}"
    local keep_configs=1
    if [ -d "$vpn_cfg_dir" ] || [ -d "$ovpn_cfg_dir" ]; then
        if [ "$auto_yes" != "1" ] && confirm_prompt "Keep your VPN config files?" "y" "uninstall"; then
            echo "⏩ Preserving VPN config files."
            keep_configs=1
        else
            echo "Deleting VPN config files..."
            for _cd in "$vpn_cfg_dir" "$ovpn_cfg_dir"; do
                if [ -d "$_cd" ]; then
                    find "$_cd" -type f 2>/dev/null | while IFS= read -r _cf; do
                        if [ -c /dev/urandom ]; then
                            dd if=/dev/urandom of="$_cf" bs=1024 count=4 conv=notrunc >/dev/null 2>&1 || true
                            : > "$_cf"
                        fi
                        rm -f "$_cf" 2>/dev/null
                    done
                    rm -rf "$_cd" 2>/dev/null
                fi
            done
            sed -i "\#^${vpn_cfg_dir}\$#d; \#^/etc/wgopilot/ovpn_config\$#d" /etc/sysupgrade.conf 2>/dev/null
            keep_configs=0
            echo "✓ Config files directory removed."
        fi
    fi

    echo ""
    hr
    echo "  STEP 7: SECRETS & CONFIGURATION VAULT   "
    hr
    local _erased_cfg=0
    if [ "$auto_yes" = "1" ] || confirm_prompt "Securely erase configuration and vault?" "n" "uninstall"; then
        _erased_cfg=1
        if [ "$keep_configs" -eq 1 ] && [ -d "$vpn_cfg_dir" ] && [ -f "${HELPERS_DIR}/vault.sh" ]; then
            echo "Exporting VPN keys into preserved configs"
            echo "before wiping vault..."
            find "$vpn_cfg_dir" -type f -name '*.conf' 2>/dev/null | while IFS= read -r _cf; do
                [ -f "$_cf" ] || continue
                if grep -qi 'VAULT_MANAGED' "$_cf" 2>/dev/null; then
                    _exp_tmp="${_cf}.export.$$"
                    if ( umask 077; sh "${HELPERS_DIR}/vault.sh" --export-conf "$_cf" > "$_exp_tmp" 2>/dev/null ) && [ -s "$_exp_tmp" ]; then
                        chmod 600 "$_exp_tmp" 2>/dev/null
                        mv -f "$_exp_tmp" "$_cf" 2>/dev/null
                        chmod 600 "$_cf" 2>/dev/null
                    else
                        rm -f "$_exp_tmp" 2>/dev/null
                    fi
                fi
            done
        fi
        echo "Clearing encryption vault & keys..."
        local vault_d="${DIR_VAULT:-/etc/wgopilot/vault}"
        if [ -d "$vault_d" ]; then
            find "$vault_d" -type f 2>/dev/null | while IFS= read -r f; do
                if [ -c /dev/urandom ]; then
                    dd if=/dev/urandom of="$f" bs=1024 count=4 conv=notrunc >/dev/null 2>&1
                    : > "$f"
                    sync 2>/dev/null || true
                fi
                rm -f "$f" 2>/dev/null
            done
            rm -rf "$vault_d" 2>/dev/null
        fi
        if [ -d /etc/wgopilot/.shadow_good ]; then
            find /etc/wgopilot/.shadow_good -type f 2>/dev/null | while IFS= read -r _sh_f; do
                dd if=/dev/urandom of="$_sh_f" bs=1024 count=4 conv=notrunc >/dev/null 2>&1 || true
                : > "$_sh_f"
                sync 2>/dev/null || true
                rm -f "$_sh_f" 2>/dev/null
            done
        fi
        if [ -f /etc/wgopilot/.tx_journal ]; then
            dd if=/dev/urandom of=/etc/wgopilot/.tx_journal bs=1024 count=4 conv=notrunc >/dev/null 2>&1 || true
            : > /etc/wgopilot/.tx_journal
            sync 2>/dev/null || true
            rm -f /etc/wgopilot/.tx_journal 2>/dev/null
        fi
        rm -rf /etc/wgopilot/.shadow_good /etc/wgopilot/.tx_journal 2>/dev/null
        rm -f /lib/preinit/99_sys_failsafe_guard /overlay/upper/lib/preinit/99_sys_failsafe_guard 2>/dev/null || true

        echo "Removing configuration files..."
        if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
            sh "${HELPERS_DIR}/server_manager.sh" --stop-ovpn-server >/dev/null 2>&1 || true
        fi
        for _sec_d in /etc/wgopilot/server /etc/wgopilot/hooks; do
            if [ -d "$_sec_d" ]; then
                find "$_sec_d" -type f 2>/dev/null | while IFS= read -r _sf; do
                    if [ -c /dev/urandom ]; then
                        dd if=/dev/urandom of="$_sf" bs=1024 count=4 conv=notrunc >/dev/null 2>&1 || true
                        : > "$_sf"
                    fi
                    rm -f "$_sf" 2>/dev/null
                done
                rm -rf "$_sec_d" 2>/dev/null
            fi
        done
        rm -f "${PATH_CONF}" "${PATH_DOMAINS_CONF}" "${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}" "${PATH_LINKS_CONF}" "${PATH_SESSION_FLASH}" "${PATH_STANDBY_CONF}" "${PATH_SESSION_RAM}" 2>/dev/null
        rm -rf /etc/wgopilot_* 2>/dev/null
        rm -f /etc/wgopilot.conf /etc/wgopilot/wgopilot.conf /etc/wgopilot/INSTALL_RECEIPT.txt /etc/wgopilot/usage_daily.db \
              /etc/wgopilot/app_catalog.conf /etc/wgopilot/bypass_presets.conf /etc/wgopilot/bypass_tree.json \
              /etc/wgopilot/custom_providers.conf /etc/wgopilot/device_names.conf /etc/wgopilot/device_names.txt \
              /etc/wgopilot/i18n_active.json /etc/wgopilot/update.conf /etc/wgopilot/.backup_board_name \
              /etc/wgopilot/pia_token /etc/wgopilot/provider_catalog.json /etc/wgopilot/provider_status.conf \
              /etc/wgopilot/aliases.txt /etc/wgopilot/notify.conf /etc/wgopilot/notifications.conf /etc/wgopilot/travel_capsule.tar.gz.enc \
              /etc/wgopilot/bedtime_saved_bypass /tmp/wgopilot_bedtime_saved_bypass \
              /tmp/wgopilot_standby.conf /tmp/wgopilot_session 2>/dev/null
        rm -rf /etc/wgopilot/backups /etc/wgopilot/installed_packages.list /etc/wgopilot/capsule_staged \
               /etc/wgopilot/capsule_uci_snapshot /etc/wgopilot/custom_confs /etc/wgopilot/notes 2>/dev/null
        for _cfg_p in "/etc/wgopilot/vault" "/etc/wgopilot/INSTALL_RECEIPT.txt" "/etc/wgopilot/bedtime_saved_bypass" "/etc/wgopilot/bypass_tree.json" "/etc/wgopilot/i18n_active.json" "/etc/wgopilot.conf" "/etc/wgopilot_aliases.conf" "/etc/wgopilot_domains.conf" "/etc/wgopilot_iface_bypass.conf" "/etc/wgopilot_devices.conf" "/etc/wgopilot_devices_blocked.conf" "/etc/wgopilot_devices_strict.conf" "/etc/wgopilot_devices_vpn.conf" "/etc/wgopilot_dns_resolvers.conf" "/etc/wgopilot_notify.conf" "/etc/wgopilot_presets.conf" "/etc/wgopilot_server_peers.conf" "/etc/wgopilot_links.conf" "/etc/wgopilot_session" "/etc/wgopilot_notes" "/etc/wgopilot_saved_configs" "/etc/wgopilot/app_catalog.conf" "/etc/wgopilot/bypass_presets.conf" "/etc/wgopilot/server" "/etc/wgopilot/hooks"; do
            sed -i "\#^${_cfg_p}\$#d" /etc/sysupgrade.conf 2>/dev/null
        done
        echo "✓ Configs and secret keys cleared."
    else
        echo "⏩ Preserved configuration files in /etc/."
    fi
    if [ "$keep_configs" -eq 0 ] || { [ ! -d "$vpn_cfg_dir" ] && [ ! -d "$ovpn_cfg_dir" ]; }; then
        if [ "$_erased_cfg" -eq 1 ]; then
            rm -rf /etc/wgopilot 2>/dev/null
        else
            rmdir /etc/wgopilot 2>/dev/null
        fi
        [ ! -d /etc/wgopilot ] && sed -i '\#^/etc/wgopilot$#d' /etc/sysupgrade.conf 2>/dev/null
    fi

    echo ""
    hr
    echo "  STEP 8: INSTALLATION FILES CLEANUP      "
    hr
    local wiz_gc_script=""
    if [ "${WGOPILOT_SKIP_FINAL_GC:-0}" != "1" ] && [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
        wiz_gc_script="/tmp/.sys_wiz_gc_$$.sh"
        sh "${HELPERS_DIR}/censorship_shield.sh" --emit-wipe-script "$wiz_gc_script" "wizard" 2>/dev/null || wiz_gc_script=""
    fi

    local final_preserved_loc=""
    if [ "$auto_yes" = "1" ] || confirm_prompt "Delete wgopilot script files?" "n" "uninstall"; then
        if [ $keep_configs -eq 1 ] && { [ -d "$vpn_cfg_dir" ] || [ -d "$ovpn_cfg_dir" ]; }; then
            local bak_dest="/etc/wgopilot_saved_configs"
            echo "Preserving VPN configs to ${bak_dest}..."
            rm -rf "$bak_dest" 2>/dev/null
            mkdir -p "$bak_dest" 2>/dev/null
            chmod 700 "$bak_dest" 2>/dev/null
            if [ -d "$vpn_cfg_dir" ]; then
                mkdir -p "${bak_dest}/wg_config" 2>/dev/null
                cp -r "${vpn_cfg_dir}/." "${bak_dest}/wg_config/" 2>/dev/null
            fi
            if [ -d "$ovpn_cfg_dir" ]; then
                mkdir -p "${bak_dest}/ovpn_config" 2>/dev/null
                cp -r "${ovpn_cfg_dir}/." "${bak_dest}/ovpn_config/" 2>/dev/null
            fi
            if [ -f "${HELPERS_DIR}/vault.sh" ]; then
                find "$bak_dest" -type f -name '*.conf' 2>/dev/null | while IFS= read -r _scf; do
                    [ -f "$_scf" ] || continue
                    if grep -qi 'VAULT_MANAGED' "$_scf" 2>/dev/null; then
                        _sexp_tmp="${_scf}.export.$$"
                        if ( umask 077; sh "${HELPERS_DIR}/vault.sh" --export-conf "$_scf" > "$_sexp_tmp" 2>/dev/null ) && [ -s "$_sexp_tmp" ]; then
                            chmod 600 "$_sexp_tmp" 2>/dev/null
                            mv -f "$_sexp_tmp" "$_scf" 2>/dev/null
                            chmod 600 "$_scf" 2>/dev/null
                        else
                            rm -f "$_sexp_tmp" 2>/dev/null
                        fi
                    fi
                done
            fi
            final_preserved_loc="$bak_dest"
            grep -qxF "$bak_dest" /etc/sysupgrade.conf 2>/dev/null || echo "$bak_dest" >> /etc/sysupgrade.conf
            echo "✓ Config files preserved at $bak_dest."
        fi
        echo "Deleting installation directory..."
        if [ -n "$INSTALL_DIR" ] && [ "$INSTALL_DIR" != "/" ] && [ ! -d "${INSTALL_DIR}/.git" ]; then
            rm -rf "$INSTALL_DIR"
        fi
        sed -i "\#^${INSTALL_DIR}\$#d; \#^/usr/share/wgopilot\$#d" /etc/sysupgrade.conf 2>/dev/null
        echo "✓ Installation files removed."
    else
        [ $keep_configs -eq 1 ] && final_preserved_loc="$vpn_cfg_dir"
        echo "⏩ Installation files kept in:"
        echo "   ${INSTALL_DIR}"
    fi

    rm -rf /tmp/wgopilot_cache 2>/dev/null
    rm -f /tmp/wgopilot_session /tmp/wgopilot_standby.conf /tmp/wgopilot.lock /tmp/wgopilot_ks_guard.sig /tmp/lock/procd_wgopilot.lock /tmp/vpn_* /tmp/wgopilot_deadman_boot* 2>/dev/null

    if [ -n "$wiz_gc_script" ] && [ -f "$wiz_gc_script" ]; then
        sh "$wiz_gc_script" >/dev/null 2>&1 || true
        rm -f "$wiz_gc_script" 2>/dev/null
    fi
    rm -f /tmp/wgopilot_ks_guard.sig /tmp/lock/procd_wgopilot.lock 2>/dev/null
    # Final post-cleanup flush of policy routing table in case an async firewall/hotplug event fired late
    sleep 1
    while ip rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do ip rule del lookup "$_pbr_t" 2>/dev/null || break; done
    while ip -6 rule show 2>/dev/null | grep -q "lookup ${_pbr_t}"; do ip -6 rule del lookup "$_pbr_t" 2>/dev/null || break; done
    ip route flush table "$_pbr_t" 2>/dev/null || true
    ip -6 route flush table "$_pbr_t" 2>/dev/null || true
    ip route flush cache 2>/dev/null || true

    # Final leftover sweep AFTER firewall restart / hotplug flush so 0 files remain in /etc or /tmp
    if [ "$_erased_cfg" -eq 1 ] && [ "$final_preserved_loc" != "$vpn_cfg_dir" ]; then
        rm -rf /etc/wgopilot/.shadow_good /etc/wgopilot 2>/dev/null
        sed -i '\#^/etc/wgopilot$#d' /etc/sysupgrade.conf 2>/dev/null
    fi
    rm -rf /tmp/wgopilot_fwhook.seq /tmp/wgopilot_* /tmp/wgopilot.* /tmp/wgopilot /tmp/.wgop_sec_* /tmp/lock/procd_wgopilot.lock 2>/dev/null

    # Vendor stock VPN recovery (e.g., GL.iNet wgclient/ovpnclient):
    # Firewall restart during uninstall can flush vendor fwmark rules while vendor blackhole kill-switch
    # rules remain active. Clear any WGOPilot-injected peerdns='0' on vendor VPN interfaces and restart
    # enabled vendor VPN clients so LAN clients immediately regain internet without requiring a reboot.
    local _gl_vpn_dirty=0 _gl_sec=""
    for _gl_sec in $(uci -q show network 2>/dev/null | sed -n "s/^network\.\([^.=]*\)\.gl_vpn_instance='1'$/\1/p"); do
        if [ "$(uci -q get "network.${_gl_sec}.peerdns")" = "0" ]; then
            uci -q delete "network.${_gl_sec}.peerdns" 2>/dev/null && _gl_vpn_dirty=1
        fi
    done
    if [ "$(uci -q get network.wan6.peerdns)" = "0" ] && [ "$(uci -q get network.wan6.disabled)" = "1" ]; then
        uci -q delete network.wan6.peerdns 2>/dev/null && _gl_vpn_dirty=1
    fi
    [ "$_gl_vpn_dirty" -eq 1 ] && uci commit network 2>/dev/null
    for _gl_sec in $(uci -q show network 2>/dev/null | sed -n "s/^network\.\([^.=]*\)\.gl_vpn_instance='1'$/\1/p"); do
        if [ "$(uci -q get "network.${_gl_sec}.disabled")" != "1" ]; then
            ifup "$_gl_sec" >/dev/null 2>&1 || true
        fi
    done
    [ -x /etc/init.d/wgclient ] && uci -q show network 2>/dev/null | grep -q "proto='wgclient'" && /etc/init.d/wgclient restart >/dev/null 2>&1 || true
    [ -x /etc/init.d/ovpnclient ] && uci -q show network 2>/dev/null | grep -q "proto='ovpnclient'" && /etc/init.d/ovpnclient restart >/dev/null 2>&1 || true
    [ -x /etc/init.d/vpnpolicy ] && /etc/init.d/vpnpolicy restart >/dev/null 2>&1 || true

    echo ""
    hr
    echo "      🎉 UNINSTALLATION COMPLETE          "
    hr
    echo "Your router has been cleanly restored."
    if [ -n "$final_preserved_loc" ] && [ -d "$final_preserved_loc" ]; then
        hd
        echo "📂 VPN config files kept at:"
        echo "   ${final_preserved_loc}"
    fi
    hr
    exit 0
}

run_uninstall_wizard "$@"

