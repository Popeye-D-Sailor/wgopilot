#!/bin/sh /etc/rc.common
# ==============================================================================
# procd Init Service (for OpenWrt®): WGOPilot™ Multi-Provider Tunnel Orchestrator
# ==============================================================================

USE_PROCD=1
START=95
STOP=10

# Detect wgopilot installation directory
resolve_install_dir() {
    if [ -f /etc/wgopilot.conf ]; then
        local idir=$(grep '^INSTALL_DIR=' /etc/wgopilot.conf 2>/dev/null | cut -d'=' -f2-)
        [ -n "$idir" ] && [ -d "$idir" ] && echo "$idir" && return 0
    fi
    if [ -d /usr/share/wgopilot ]; then
        echo "/usr/share/wgopilot"
    elif [ -d /root/tbox/wgopilot ]; then
        echo "/root/tbox/wgopilot"
    else
        echo "/usr/share/wgopilot"
    fi
}

INSTALL_DIR=$(resolve_install_dir)
COMMON_SCRIPT="${INSTALL_DIR}/helpers/common.sh"

sync_http_time() {
    # Routers without battery-backed RTCs often boot with stale clocks (either <2026 or hours/days behind
    # via OpenWrt sysfixtime), which breaks WireGuard TAI64N replay checks and TLS certificates.
    [ -f "$COMMON_SCRIPT" ] && . "$COMMON_SCRIPT"
    local c_mode=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
    if [ "$c_mode" = "off" ]; then
        return 0
    fi
    if [ "$c_mode" = "ntp_only" ]; then
        /etc/init.d/sysntpd restart >/dev/null 2>&1 &
        return 0
    fi
    if command -v get_clock_skew_seconds >/dev/null 2>&1; then
        local skew=$(get_clock_skew_seconds 2>/dev/null | head -n1 | tr -d '\r\n ')
        [ -z "$skew" ] && skew="-1"
        local cur_yr=$(date +%Y 2>/dev/null || echo 1970)
        if [ "$cur_yr" -lt 2026 ] 2>/dev/null || { [ "$skew" -ge 60 ] 2>/dev/null; }; then
            logger -t wgopilot "Boot clock skew detected (${skew}s, year=${cur_yr}). Synchronizing router clock..."
            sync_router_clock >/dev/null 2>&1
            logger -t wgopilot "System clock synchronized to: $(date)"
        else
            date +%s > /tmp/wgopilot_clock_sync.ts 2>/dev/null
        fi
    fi
}

ensure_fw_hook_uci() {
    local hook_path="${INSTALL_DIR}/helpers/fw_reload_hook.sh"
    if [ "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" != "$hook_path" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.reload 2>/dev/null)" != "1" ]; then
        uci set firewall.wgopilot_fw_hook="include" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.type="script" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.path="$hook_path" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.fw4_compatible="1" 2>/dev/null
        uci set firewall.wgopilot_fw_hook.reload="1" 2>/dev/null
        uci commit firewall 2>/dev/null
    fi
}

start_service() {
    rm -f /tmp/wgopilot_init_ready 2>/dev/null
    # Physical-seizure & cold-boot guard check FIRST before starting any tunnel, server, or split-tunnel rules
    if [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
        sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --on-boot-guard >/dev/null 2>&1 || true
    fi

    ensure_fw_hook_uci
    if [ -x "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" ]; then
        sh "${INSTALL_DIR}/helpers/uci_defaults_restore.sh" --quiet >/dev/null 2>&1
    fi
    [ -f "$COMMON_SCRIPT" ] && . "$COMMON_SCRIPT"
    command -v load_config >/dev/null 2>&1 && load_config
    if [ -f "${INSTALL_DIR}/helpers/usage_tracker.sh" ]; then
        sh "${INSTALL_DIR}/helpers/usage_tracker.sh" --restore-flash >/dev/null 2>&1 || true
    fi

    # Always restore Domain Bypass, Domestic Bypass, DNS Shield & Split-Tunneling PBR rules on cold boot
    # (unless Cold-Boot Guard engaged protective Cover Standby).
    if [ ! -f /tmp/wgopilot_standby_paused ]; then
        if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && [ -f "${INSTALL_DIR}/helpers/domain_bypass.sh" ]; then
            if ! ls /tmp/dnsmasq*.d/wgopilot_bypass.conf >/dev/null 2>&1; then
                sh "${INSTALL_DIR}/helpers/domain_bypass.sh" --apply >/dev/null 2>&1 || true
            fi
        fi
        local _dom_byp_cc=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off")
        if [ -n "$_dom_byp_cc" ] && [ "$_dom_byp_cc" != "off" ] && [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
            if ! ls /tmp/dnsmasq*.d/wgopilot_domestic.conf >/dev/null 2>&1; then
                sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --domestic-bypass "$_dom_byp_cc" >/dev/null 2>&1 || true
            fi
        fi
        local _dns_sh_mode=$(get_config_value "DNS_SHIELD_MODE" "off")
        if [ -n "$_dns_sh_mode" ] && [ "$_dns_sh_mode" != "off" ] && [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
            if ! ls /tmp/dnsmasq*.d/wgopilot_shield.conf >/dev/null 2>&1; then
                local _dns_sh_url=$(get_config_value "DNS_SHIELD_URL" "")
                (
                    for _sw in 1 2 3 4 5 6; do
                        command -v is_physical_wan_online >/dev/null 2>&1 && is_physical_wan_online >/dev/null 2>&1 && break
                        sleep 5
                    done
                    [ -f /tmp/wgopilot_standby_paused ] && exit 0
                    sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --dns-shield "$_dns_sh_mode" "$_dns_sh_url" >/dev/null 2>&1 || true
                ) </dev/null >/dev/null 2>&1 &
            fi
        fi
        if [ -f "${INSTALL_DIR}/helpers/split_tunnel.sh" ]; then
            if [ -s "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" ] || \
               [ -s "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" ] || \
               [ -s "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" ] || \
               [ -e "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ] || \
               [ -s "${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}" ] || \
               [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || \
               uci -q show firewall 2>/dev/null | grep -q 'VPN-Bypass'; then
                sh "${INSTALL_DIR}/helpers/split_tunnel.sh" --sync >/dev/null 2>&1 || true
            fi
        fi
    fi

    local auto_conn=$(get_config_value "AUTO_CONNECT" "1")
    local cbg_mode=$(get_config_value "COLD_BOOT_GUARD" "off")
    local int_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
    local act_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
    if [ "$cbg_mode" = "discreet_standby" ] || [ "$cbg_mode" = "deadman_10m" ] || [ "$cbg_mode" = "smart_standby" ]; then
        auto_conn=0
    fi

    local iface="${INTERFACE:-$(detect_interface)}"
    local ks_boot=$(get_config_value "KILL_SWITCH" "1")

    logger -t wgopilot "Service started. Interface: ${iface}, AutoConnect: ${auto_conn}, KillSwitch: ${ks_boot}"

    # Always ensure /tmp/resolv.conf.d/resolv.conf.wgopilot exists at boot if dhcp.@dnsmasq[0].resolvfile points to it
    if [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] && [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        command -v sync_wgopilot_resolv_file >/dev/null 2>&1 && sync_wgopilot_resolv_file "$iface" >/dev/null 2>&1
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
    fi

    # Seal Kill Switch, DNS leak guard, and conntrack guard BEFORE sync_http_time
    # so slow/offline WAN clocks never delay Kill Switch sealing at boot.
    if [ "$ks_boot" != "0" ] && [ ! -f /tmp/wgopilot_standby_paused ]; then
        command -v set_killswitch_state >/dev/null 2>&1 && set_killswitch_state 1 1 >/dev/null 2>&1
        command -v enforce_no_isp_peerdns >/dev/null 2>&1 && enforce_no_isp_peerdns 1 "$iface" >/dev/null 2>&1
        command -v apply_dnsmasq_wan_leak_shield >/dev/null 2>&1 && apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        command -v apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard --force >/dev/null 2>&1
    fi

    touch /tmp/wgopilot_init_ready 2>/dev/null || true

    if [ ! -f /tmp/wgopilot_standby_paused ]; then
        sync_http_time
    fi

    command -v recover_system_state >/dev/null 2>&1 && recover_system_state --boot >/dev/null 2>&1
    if [ "$(get_config_value "OPTIMIZER_PROFILE" "optimized")" != "default" ]; then
        command -v tune_kernel_buffers >/dev/null 2>&1 && tune_kernel_buffers
    elif [ "$(get_config_value "PACKET_STEERING" "")" = "1" ]; then
        command -v apply_multicore_packet_steering >/dev/null 2>&1 && apply_multicore_packet_steering 1
    elif [ "$(get_config_value "PACKET_STEERING" "")" = "0" ]; then
        command -v apply_multicore_packet_steering >/dev/null 2>&1 && apply_multicore_packet_steering 0
    fi
    command -v apply_ttl_spoof_rule >/dev/null 2>&1 && apply_ttl_spoof_rule >/dev/null 2>&1
    command -v apply_doh_canary_rules >/dev/null 2>&1 && apply_doh_canary_rules >/dev/null 2>&1

    # Consolidated boot clock-sync + auto-connect block (prevents duplicate boot auto-connect race when ! is_clock_sane)
    int_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
    act_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
    if [ "$auto_conn" = "1" ] && [ "$int_down" != "1" ] && [ "$cbg_mode" != "discreet_standby" ] && [ "$cbg_mode" != "deadman_10m" ] && [ "$cbg_mode" != "smart_standby" ] && [ ! -f /tmp/wgopilot_standby_paused ]; then
        logger -t wgopilot "Restoring VPN tunnel on boot (${iface}, proto=${act_proto}, auto_conn=${auto_conn}, int_down=${int_down})..."
        (
            if ! is_clock_sane; then
                for _i in 1 2 3 4 5 6; do
                    sleep 5
                    if is_physical_wan_online && sync_http_time && is_clock_sane; then
                        break
                    fi
                done
            fi
            [ -f /tmp/wgopilot_standby_paused ] && exit 0
            _stealth_fb_boot=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "0")
            _ovpn_boot_ok=0
            if [ "$act_proto" = "ovpn" ] && [ -f "${INSTALL_DIR}/helpers/openvpn_engine.sh" ]; then
                if [ "$_stealth_fb_boot" = "1" ]; then
                    if WGOPILOT_STEALTH_FALLBACK=1 sh "${INSTALL_DIR}/helpers/openvpn_engine.sh" --up >/dev/null 2>&1; then
                        _ovpn_boot_ok=1
                    fi
                else
                    if sh "${INSTALL_DIR}/helpers/openvpn_engine.sh" --up >/dev/null 2>&1; then
                        _ovpn_boot_ok=1
                    fi
                fi
            fi
            if [ "$act_proto" = "ovpn" ]; then
                if [ "$_ovpn_boot_ok" -eq 0 ]; then
                    logger -t wgopilot -p user.warn "Boot OpenVPN restore failed (proto=ovpn); refusing plaintext WireGuard UDP fallback."
                fi
            elif [ "$_ovpn_boot_ok" -eq 0 ] && [ -f "$COMMON_SCRIPT" ]; then
                [ -f /tmp/wgopilot_standby_paused ] && exit 0
                connect_vpn >/dev/null 2>&1
                if [ -f "${INSTALL_DIR}/helpers/standby_manager.sh" ]; then
                    sh "${INSTALL_DIR}/helpers/standby_manager.sh" --refresh >/dev/null 2>&1
                fi
            fi
        ) </dev/null >/dev/null 2>&1 &
    elif ! is_clock_sane && [ ! -f /tmp/wgopilot_standby_paused ]; then
        (
            for _i in 1 2 3 4 5 6; do
                sleep 5
                if is_physical_wan_online && sync_http_time && is_clock_sane; then
                    break
                fi
            done
        ) </dev/null >/dev/null 2>&1 &
    fi

    # Trigger background cache builder, inbound servers, and port forwarding only when not in Cover Standby
    if [ ! -f /tmp/wgopilot_standby_paused ]; then
        local cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
        local boot_prof=$(get_active_session_var "ACTIVE_PROFILE")
        [ -z "$boot_prof" ] && boot_prof=$(get_active_session_var "LAST_PROFILE")
        if [ ! -s "${cache_dir}/countries_sorted.txt" ] && [ -f "${INSTALL_DIR}/helpers/build_cache.sh" ]; then
            if [ "$(get_gate_select_mode)" != "custom" ] && [ -z "$boot_prof" ]; then
                if ! command -v is_provider_automated >/dev/null 2>&1 || is_provider_automated "${PROVIDER:-nordvpn}"; then
                    logger -t wgopilot "Initiating background server cache build..."
                    sh "${INSTALL_DIR}/helpers/build_cache.sh" >/dev/null 2>&1 &
                fi
            fi
        fi

        # Start WireGuard & OpenVPN Inbound Servers sequentially inside one background subshell
        local srv_en=$(get_config_value "SERVER_ENABLED" "0")
        local srv_ovpn_en=$(get_config_value "SERVER_OVPN_ENABLED" "0")
        if [ "$srv_en" = "1" ] || [ "$srv_ovpn_en" = "1" ]; then
            local srv_h="${INSTALL_DIR}/helpers/server_manager.sh"
            if [ -f "$srv_h" ]; then
                (
                    if [ "$srv_en" = "1" ]; then
                        logger -t wgopilot "Starting Inbound Server (wgserver)..."
                        sh "$srv_h" --start >/dev/null 2>&1 || true
                    fi
                    if [ "$srv_ovpn_en" = "1" ]; then
                        logger -t wgopilot "Starting Inbound Travel Server for OpenVPN®..."
                        sh "$srv_h" --start-ovpn-server >/dev/null 2>&1 || true
                    fi
                ) </dev/null >/dev/null 2>&1 &
            fi
        fi

        # Start Port Forwarding daemon if enabled
        local pf_en=$(get_config_value "PORT_FORWARD_ENABLED" "0")
        if [ "$pf_en" = "1" ] && [ -f "${INSTALL_DIR}/helpers/port_forward.sh" ]; then
            logger -t wgopilot "Starting Port Forwarding daemon..."
            ( sh "${INSTALL_DIR}/helpers/port_forward.sh" --daemon >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
        fi
    fi
}

stop_service() {
    [ -f "$COMMON_SCRIPT" ] && . "$COMMON_SCRIPT"
    command -v load_config >/dev/null 2>&1 && load_config
    if [ -f "${INSTALL_DIR}/helpers/usage_tracker.sh" ]; then
        sh "${INSTALL_DIR}/helpers/usage_tracker.sh" --flush-flash >/dev/null 2>&1 || true
    fi
    local srv_en=$(get_config_value "SERVER_ENABLED" "0")
    if [ "$srv_en" = "1" ]; then
        logger -t wgopilot "Stopping Inbound Server (wgserver)..."
        if command -v ifdown >/dev/null 2>&1; then
            ifdown wgserver >/dev/null 2>&1 || true
        fi
    fi
    local pf_h="${INSTALL_DIR}/helpers/port_forward.sh"
    [ -f "$pf_h" ] && sh "$pf_h" --clear >/dev/null 2>&1 || true
    local iface="${INTERFACE:-$(detect_interface)}"
    logger -t wgopilot "Service stopping. Bringing down runtime interface ${iface} (preserving boot state)..."
    local _op_f _op_pid
    for _op_f in /tmp/wgopilot_ovpn.pid /tmp/wgopilot_ovpnsrv_udp.pid /tmp/wgopilot_ovpnsrv_tcp.pid; do
        if [ -f "$_op_f" ]; then
            _op_pid=$(cat "$_op_f" 2>/dev/null | tr -dc '0-9')
            [ -n "$_op_pid" ] && kill "$_op_pid" >/dev/null 2>&1 || true
            rm -f "$_op_f" 2>/dev/null
        fi
    done
    if command -v ifdown >/dev/null 2>&1; then
        ifdown "$iface" >/dev/null 2>&1
    fi
}

reload_service() {
    [ -f "$COMMON_SCRIPT" ] && . "$COMMON_SCRIPT"
    command -v load_config >/dev/null 2>&1 && load_config
    command -v tune_kernel_buffers >/dev/null 2>&1 && tune_kernel_buffers
    local iface="${INTERFACE:-$(detect_interface)}"
    logger -t wgopilot "Reloading firewall and routing rules for ${iface}..."
    ensure_fw_hook_uci
    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
    clean_stale_routes "$iface" >/dev/null 2>&1
    command -v apply_dnsmasq_wan_leak_shield >/dev/null 2>&1 && apply_dnsmasq_wan_leak_shield >/dev/null 2>&1
    command -v apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
    [ -x "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ] && sh "${INSTALL_DIR}/helpers/fw_reload_hook.sh" >/dev/null 2>&1 || true
}

status() {
    [ -f "$COMMON_SCRIPT" ] && . "$COMMON_SCRIPT"
    command -v load_config >/dev/null 2>&1 && load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if command -v wg >/dev/null 2>&1 && wg show "$iface" >/dev/null 2>&1; then
        echo "wgopilot (${iface}) is active"
        return 0
    elif ip link show tun_ovpn 2>/dev/null | grep -q "UP" && pidof openvpn >/dev/null 2>&1; then
        echo "wgopilot (tun_ovpn) is active"
        return 0
    else
        echo "wgopilot (${iface}) is inactive"
        return 3
    fi
}

