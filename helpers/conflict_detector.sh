#!/bin/sh
# ==============================================================================
# Helper: Third-Party Package & Routing Conflict Detector
# Identifies packages that fight over routing, DNS port 53, or firewall marks.
# ==============================================================================

if ! command -v detect_interface >/dev/null 2>&1; then
    _CD_DIR=$(cd "$(dirname "$0")" && pwd)
    [ -f "${_CD_DIR}/common.sh" ] && . "${_CD_DIR}/common.sh"
fi

detect_conflicts_json() {
    local conflicts="[]"
    local has_conflict=false
    local items=""

    add_conflict() {
        local name="$1"
        local sev="$2"
        local running="$3"
        local msg="$4"
        local remedy="$5"

        [ "$running" = "true" ] || running="false"
        if [ "$name" != "gl-inet-firmware" ] && [ "$name" != "banip" ] && [ "$name" != "adblock-lean" ] && \
           [ "$name" != "gl-inet-encrypted-dns" ] && [ "$name" != "gl-inet-tor" ] && [ "$name" != "gl-inet-ipv6" ]; then
            has_conflict=true
        fi
        local entry
        entry=$(printf '{"name":"%s","severity":"%s","running":%s,"message":"%s","remedy":"%s"}' \
            "$(jesc "$name")" "$(jesc "$sev")" "$running" "$(jesc "$msg")" "$(jesc "$remedy")")
        if [ -n "$items" ]; then
            items="${items},${entry}"
        else
            items="$entry"
        fi
    }

    # 1. mwan3 (Multi-WAN Manager)
    if [ -x /usr/sbin/mwan3 ] || [ -f /etc/config/mwan3 ]; then
        local is_run=false
        safe_pgrep_f "mwan3" >/dev/null 2>&1 && is_run=true
        add_conflict "mwan3" "high" "$is_run" \
            "mwan3 actively manages routing tables and marks, which overrides WireGuard default routes and kill-switch." \
            "Disable mwan3 via: /etc/init.d/mwan3 stop && /etc/init.d/mwan3 disable"
    fi

    # 2. pbr / vpn-policy-routing (Policy-Based Routing)
    if [ -x /etc/init.d/pbr ] || [ -f /etc/config/pbr ]; then
        local is_run=false
        safe_pgrep_f "pbr" >/dev/null 2>&1 && is_run=true
        add_conflict "pbr" "high" "$is_run" \
            "The external 'pbr' package manages routing tables and marks that conflict directly with WGOPilot's Table 100 bypass engine." \
            "Disable external pbr via: /etc/init.d/pbr stop && /etc/init.d/pbr disable"
    elif [ -x /etc/init.d/vpn-policy-routing ] || [ -f /etc/config/vpn-policy-routing ]; then
        local is_run=false
        safe_pgrep_f "vpn-policy-routing" >/dev/null 2>&1 && is_run=true
        add_conflict "vpn-policy-routing" "high" "$is_run" \
            "Legacy 'vpn-policy-routing' rules conflict with WGOPilot's Table 100 split-tunneling engine." \
            "Disable via: /etc/init.d/vpn-policy-routing stop && /etc/init.d/vpn-policy-routing disable"
    fi

    # 3. GL.iNet Stock Firmware, Proprietary VPN Wrapper & Hardware Acceleration (Beryl 7 / Slate 7 / Flint 2 & 3)
    local _is_gl_fw=0
    if [ -f /etc/glversion ] || [ -d /usr/lib/oui-httpd ] || [ -d /etc/nginx/gl-conf.d ]; then
        _is_gl_fw=1
    fi
    local _gl_vpn_on=0
    if { [ -f /etc/init.d/gl_vpn ] && (/etc/init.d/gl_vpn enabled 2>/dev/null || pidof gl_vpn >/dev/null 2>&1 || pidof gl-vpn >/dev/null 2>&1); } || \
       ip link show 2>/dev/null | grep -qE ': (wgclient|ovpnclient)[0-9]*(:|@)'; then
        _gl_vpn_on=1
        add_conflict "gl-inet-vpn" "high" "true" \
            "GL.iNet's stock VPN client wrapper is active and conflicts with standard OpenWrt fw4/fw3 netifd VPN routing." \
            "Disable the built-in VPN Client in the GL.iNet Admin Panel so WGOPilot manages the tunnel cleanly."
    fi
    local _hw_offload_on=0
    if [ "$(uci -q get glconfig.general.hw_acc 2>/dev/null)" = "1" ] || [ "$(uci -q get firewall.@defaults[0].flow_offloading_hw 2>/dev/null)" = "1" ]; then
        _hw_offload_on=1
        if [ "$_is_gl_fw" -eq 1 ]; then
            add_conflict "gl-inet-hw-accel" "medium" "true" \
                "Hardware Network Acceleration (HNAT/NSS) is enabled and can bypass Split-Tunneling fwmark 0x100 rules on Wi-Fi 7/6 routers." \
                "Turn off Network Acceleration in GL.iNet Admin Panel (Network -> Network Acceleration) or UCI flow_offloading_hw='0'."
        else
            add_conflict "hw-flow-offload" "medium" "true" \
                "Hardware Flow Offloading (flow_offloading_hw='1') is enabled and can bypass Split-Tunneling fwmark 0x100 rules." \
                "Run: wgopilot set FLOW_OFFLOADING 0 (or set flow_offloading_hw='0' in UCI firewall)."
        fi
    fi

    # 3B. GL.iNet® Non-Blocking Advisories (Encrypted DNS, Tor, and IPv6 vs IPV6_MODE=block)
    local _gl_edns_on=0
    if [ "$_is_gl_fw" -eq 1 ]; then
        local _gl_edns_run=false
        local _gl_dns_en
        _gl_dns_en=$(uci -q get gl_dns.global.enable 2>/dev/null)
        [ -z "$_gl_dns_en" ] && _gl_dns_en=$(uci -q get gl_dns.@dns[0].enable 2>/dev/null)
        [ -z "$_gl_dns_en" ] && _gl_dns_en=$(uci -q get glconfig.dns.enable 2>/dev/null)
        local _gl_dns_mode
        _gl_dns_mode=$(uci -q get gl_dns.@dns[0].mode 2>/dev/null)
        if pidof gl_dns >/dev/null 2>&1 || pidof dnscrypt-proxy >/dev/null 2>&1 || pidof stubby-vpn >/dev/null 2>&1 || pidof stubby >/dev/null 2>&1; then
            _gl_edns_on=1
            _gl_edns_run=true
        elif [ "$_gl_dns_en" = "1" ]; then
            _gl_edns_on=1
        else
            case "$_gl_dns_mode" in
                dot|doh|dnscrypt|stubby|encrypted|custom)
                    _gl_edns_on=1
                    ;;
            esac
        fi
        if [ "$_gl_edns_on" -eq 0 ]; then
            if { [ -f /etc/init.d/stubby-vpn ] && /etc/init.d/stubby-vpn enabled 2>/dev/null; } || \
               { [ -f /etc/init.d/dnscrypt-proxy ] && [ -s /etc/config/dnscrypt-proxy ] && /etc/init.d/dnscrypt-proxy enabled 2>/dev/null; } || \
               { [ "$_gl_dns_en" != "0" ] && [ "$_gl_dns_mode" != "auto" ] && [ -f /etc/init.d/gl_dns ] && /etc/init.d/gl_dns enabled 2>/dev/null; }; then
                _gl_edns_on=1
            fi
        fi
        if [ "$_gl_edns_on" -eq 1 ]; then
            add_conflict "gl-inet-encrypted-dns" "medium" "$_gl_edns_run" \
                "GL.iNet® Encrypted DNS (gl_dns / dnscrypt-proxy / stubby-vpn) competes with WGOPilot™ VPN DNS Leak Shield on port 53." \
                "Disable Encrypted DNS in GL.iNet® Admin Panel (Network -> DNS) or keep Dnsmasq on port 53."
        fi

        local _gl_tor_on=0 _gl_tor_run=false
        local _gl_tor_en
        _gl_tor_en=$(uci -q get tor.global.enable 2>/dev/null)
        [ -z "$_gl_tor_en" ] && _gl_tor_en=$(uci -q get gl_tor.global.enable 2>/dev/null)
        [ -z "$_gl_tor_en" ] && _gl_tor_en=$(uci -q get glconfig.tor.enable 2>/dev/null)
        if pidof tor >/dev/null 2>&1; then
            _gl_tor_on=1
            _gl_tor_run=true
        elif [ "$_gl_tor_en" = "1" ]; then
            _gl_tor_on=1
        elif [ "$_gl_tor_en" != "0" ] && { { [ -f /etc/init.d/tor ] && /etc/init.d/tor enabled 2>/dev/null; } || { [ -f /etc/init.d/gl_tor ] && /etc/init.d/gl_tor enabled 2>/dev/null; }; }; then
            _gl_tor_on=1
        fi
        if [ "$_gl_tor_on" -eq 1 ]; then
            add_conflict "gl-inet-tor" "medium" "$_gl_tor_run" \
                "GL.iNet® Tor service is active alongside VPN routing and may intercept TCP or DNS port 53 traffic." \
                "Disable Tor in GL.iNet® Admin Panel (Applications -> Tor) while routing via WGOPilot™."
        fi

        local _wgo_v6_mode
        _wgo_v6_mode=$(get_config_value "IPV6_MODE" "block" 2>/dev/null)
        [ -z "$_wgo_v6_mode" ] && _wgo_v6_mode="block"
        if [ "$_wgo_v6_mode" = "block" ]; then
            local _gl_v6_on=0 _gl_v6_run=false
            local _gl_v6_en
            _gl_v6_en=$(uci -q get gl_ipv6.globals.enabled 2>/dev/null)
            [ -z "$_gl_v6_en" ] && _gl_v6_en=$(uci -q get gl_ipv6.global.enabled 2>/dev/null)
            [ -z "$_gl_v6_en" ] && _gl_v6_en=$(uci -q get gl_ipv6.globals.enable 2>/dev/null)
            [ -z "$_gl_v6_en" ] && _gl_v6_en=$(uci -q get gl_ipv6.global.enable 2>/dev/null)
            [ -z "$_gl_v6_en" ] && _gl_v6_en=$(uci -q get glconfig.ipv6.enable 2>/dev/null)
            if [ "$_gl_v6_en" = "1" ]; then
                _gl_v6_on=1
                _gl_v6_run=true
            elif [ "$_gl_v6_en" != "0" ]; then
                if pidof gl_ipv6 >/dev/null 2>&1; then
                    _gl_v6_on=1
                    _gl_v6_run=true
                elif [ -f /etc/init.d/gl_ipv6 ] && /etc/init.d/gl_ipv6 enabled 2>/dev/null; then
                    _gl_v6_on=1
                fi
            fi
            if [ "$_gl_v6_on" -eq 1 ]; then
                add_conflict "gl-inet-ipv6" "medium" "$_gl_v6_run" \
                    "GL.iNet® IPv6 (gl_ipv6) is enabled while WGOPilot™ IPV6_MODE=block drops IPv6 to prevent leaks." \
                    "Disable IPv6 in GL.iNet® Admin Panel (Network -> IPv6) or set IPV6_MODE to tunnel/native."
            fi
        fi
    fi

    if [ "$_is_gl_fw" -eq 1 ] && [ "$_gl_vpn_on" -eq 0 ] && [ "$_hw_offload_on" -eq 0 ]; then
        add_conflict "gl-inet-firmware" "low" "true" \
            "GL.iNet stock firmware detected. WGOPilot runs via Web Cockpit and LuCI alongside GL.iNet OS when stock VPN is off." \
            "Keep GL.iNet's built-in VPN Client, Policy Routing & Network Acceleration disabled in the GL.iNet Admin Panel."
    fi

    # 4. AdGuardHome (Port 53 DNS Interceptor)
    if [ -f /etc/init.d/AdGuardHome ] && (/etc/init.d/AdGuardHome enabled 2>/dev/null || pidof AdGuardHome >/dev/null 2>&1); then
        local is_run=false
        pidof AdGuardHome >/dev/null 2>&1 && is_run=true
        add_conflict "AdGuardHome" "medium" "$is_run" \
            "AdGuardHome intercepts DNS before Dnsmasq. Domain-based split-tunneling (nftsets) requires Dnsmasq in the resolution chain." \
            "Set Dnsmasq as upstream/downstream for AdGuardHome if using Domain Split-Tunneling."
    fi

    # 5. https-dns-proxy / stubby / dnscrypt-proxy (DoH/DoT Interceptors)
    if [ -x /usr/sbin/https-dns-proxy ] || pidof https-dns-proxy >/dev/null 2>&1; then
        local is_run=false
        pidof https-dns-proxy >/dev/null 2>&1 && is_run=true
        add_conflict "https-dns-proxy" "medium" "$is_run" \
            "https-dns-proxy routes DNS directly through DoH forwarders, potentially bypassing VPN encrypted DNS resolvers." \
            "If DNS leaks occur, stop https-dns-proxy or configure it to resolve through the VPN interface."
    elif [ "$_gl_edns_on" -eq 0 ] && [ -f /etc/init.d/stubby ] && (/etc/init.d/stubby enabled 2>/dev/null || pidof stubby >/dev/null 2>&1); then
        local is_run=false
        pidof stubby >/dev/null 2>&1 && is_run=true
        add_conflict "stubby" "medium" "$is_run" \
            "Stubby DoT proxy encrypts DNS directly and may bypass VPN tunnel DNS configuration." \
            "Stop stubby via: /etc/init.d/stubby stop if using strict VPN DNS."
    elif [ "$_gl_edns_on" -eq 0 ] && { pidof dnscrypt-proxy >/dev/null 2>&1 || { [ -f /etc/init.d/dnscrypt-proxy ] && [ -s /etc/config/dnscrypt-proxy ] && /etc/init.d/dnscrypt-proxy enabled 2>/dev/null; }; }; then
        local is_run=false
        pidof dnscrypt-proxy >/dev/null 2>&1 && is_run=true
        add_conflict "dnscrypt-proxy" "medium" "$is_run" \
            "dnscrypt-proxy may bypass VPN tunnel DNS resolvers." \
            "Stop dnscrypt-proxy if using strict VPN DNS."
    fi

    # 6. SmartDNS / MosDNS Custom DNS Splitters
    for dns_pkg in smartdns mosdns; do
        if [ -f "/etc/init.d/${dns_pkg}" ] && ("/etc/init.d/${dns_pkg}" enabled 2>/dev/null || pidof "$dns_pkg" >/dev/null 2>&1); then
            local is_run=false
            pidof "$dns_pkg" >/dev/null 2>&1 && is_run=true
            add_conflict "$dns_pkg" "medium" "$is_run" \
                "${dns_pkg} custom DNS splitter is active and may bypass Dnsmasq nftset domain split-tunneling and VPN DNS leak guard." \
                "Disable ${dns_pkg} or route its upstream queries through Dnsmasq."
        fi
    done

    # 7. Travelmate Auto-VPN Hook (trm_vpn=1)
    if [ -f /etc/init.d/travelmate ] && [ "$(uci -q get travelmate.global.trm_vpn 2>/dev/null)" = "1" ]; then
        local is_run=false
        safe_pgrep_f "travelmate" >/dev/null 2>&1 && is_run=true
        add_conflict "travelmate" "medium" "$is_run" \
            "Travelmate's built-in auto-VPN hook (trm_vpn=1) is enabled and may toggle VPN interfaces independently of WGOPilot Autopilot." \
            "Run: uci set travelmate.global.trm_vpn='0' && uci commit travelmate"
    fi

    # 8. Podkop & Transparent Proxy Suites (OpenClash / PassWall / HomeProxy / Nikki / sing-box / xray / dae)
    for tp_pkg in podkop openclash clash passwall passwall2 ssr-plus v2ray homeproxy nikki sing-box xray dae; do
        local _tp_running=0
        case "$tp_pkg" in
            clash|v2ray|sing-box|xray|dae)
                pidof "$tp_pkg" >/dev/null 2>&1 && _tp_running=1
                ;;
            *)
                safe_pgrep_f "$tp_pkg" >/dev/null 2>&1 && _tp_running=1
                ;;
        esac
        if [ -f "/etc/init.d/${tp_pkg}" ] && ("/etc/init.d/${tp_pkg}" enabled 2>/dev/null || [ "$_tp_running" -eq 1 ]); then
            local is_run=false
            [ "$_tp_running" -eq 1 ] && is_run=true
            add_conflict "$tp_pkg" "high" "$is_run" \
                "${tp_pkg} manages custom routing tables/TPROXY chains and fwmarks that can collide with WGOPilot tunnel routing." \
                "Disable ${tp_pkg} via: /etc/init.d/${tp_pkg} stop && /etc/init.d/${tp_pkg} disable"
        fi
    done

    # 9. Tailscale & ZeroTier Mesh Networks (Mesh-Aware)
    if [ "$(get_config_value "REMOTE_GUARD_MESH" "")" != "tailscale" ]; then
        if command -v tailscale >/dev/null 2>&1 || pidof tailscaled >/dev/null 2>&1; then
            local is_run=false
            pidof tailscaled >/dev/null 2>&1 && is_run=true
            add_conflict "tailscale" "low" "$is_run" \
                "Tailscale creates custom routing table 52. Ensure Tailscale exit nodes/subnet routes do not override default VPN routing." \
                "Check 'ip rule show' to verify Tailscale priority rules."
        fi
    fi
    if [ "$(get_config_value "REMOTE_GUARD_MESH" "")" != "zerotier" ] && [ -z "$(get_config_value "ZEROTIER_NETWORK_ID" "")" ]; then
        if command -v zerotier-cli >/dev/null 2>&1 && pidof zerotier-one >/dev/null 2>&1; then
            add_conflict "zerotier" "low" "true" \
                "Mesh daemon (ZeroTier®) is active. Ensure managed default routes for ZeroTier® do not override default VPN routing." \
                "Uncheck 'Allow Default Route' in ZeroTier Central if using WGOPilot for outbound internet."
        fi
    fi

    # 10. SQM Traffic Shaping interface binding check
    local iface="${INTERFACE:-$(detect_interface 2>/dev/null)}"
    [ -z "$iface" ] && iface="wgopilot"
    if [ -f /etc/init.d/sqm ] && [ "$(uci -q get sqm.@queue[0].enabled 2>/dev/null)" = "1" ]; then
        local sqm_if=$(uci -q get sqm.@queue[0].interface 2>/dev/null)
        if [ "$sqm_if" = "$iface" ] || [ "$sqm_if" = "wgopilot" ] || [ "$sqm_if" = "tun_ovpn" ]; then
            local is_run=false
            safe_pgrep_f "sqm" >/dev/null 2>&1 && is_run=true
            add_conflict "sqm-scripts" "medium" "$is_run" \
                "SQM queue is bound directly to VPN interface '${sqm_if}' rather than physical WAN, which can cause excessive encapsulation overhead and packet drops." \
                "Set SQM interface to your physical WAN interface via: uci set sqm.@queue[0].interface='$(detect_wan_dev 2>/dev/null || echo wan)' && uci commit sqm"
        fi
    fi

    # 11. banIP & adblock-lean (Non-blocking coexistence advisories)
    if [ -f /etc/init.d/banip ] && (/etc/init.d/banip enabled 2>/dev/null || safe_pgrep_f "banip" >/dev/null 2>&1); then
        local is_run=false
        safe_pgrep_f "banip" >/dev/null 2>&1 && is_run=true
        add_conflict "banip" "low" "$is_run" \
            "banIP is installed (compatible). Its nftables blocklists run alongside WGOPilot, though aggressive GeoIP/ASN feeds may block VPN server endpoints." \
            "If VPN handshakes stall, allowlist your VPN server endpoint IP or provider ASN in banIP."
    fi
    if [ -f /etc/init.d/adblock-lean ] && (/etc/init.d/adblock-lean enabled 2>/dev/null || safe_pgrep_f "adblock-lean" >/dev/null 2>&1); then
        local is_run=false
        safe_pgrep_f "adblock-lean" >/dev/null 2>&1 && is_run=true
        add_conflict "adblock-lean" "low" "$is_run" \
            "adblock-lean is installed (compatible). Its dnsmasq blocklists coexist cleanly with WGOPilot DNS leak protection." \
            "If a bypassed domain fails to resolve, allowlist it in adblock-lean."
    fi

    printf '{"status":"ok","has_conflicts":%s,"conflicts":[%s]}\n' "$has_conflict" "$items"
}

case "$1" in
    --help|-h|help)
        echo "Usage: conflict_detector.sh [options]"
        echo "  --text           Human-readable scan"
        echo "  --json           Machine-readable JSON"
        echo "  --help           Show this help"
        exit 0
        ;;
    --json)
        detect_conflicts_json
        ;;
    --text|"")
        out=$(detect_conflicts_json)
        hr
        echo "   🔍  ROUTING & DNS CONFLICT SCAN 🔍     "
        hr
        if echo "$out" | grep -q '"conflicts":\[\]'; then
            echo " ✅ No routing/DNS conflicts found"
            echo "    (mwan3, pbr, https-dns-proxy,"
            echo "     tailscale)."
        else
            if echo "$out" | grep -q '"has_conflicts":false'; then
                echo " ✅ No blocking routing/DNS conflicts."
                hd
            fi
            echo "$out" | sed 's/},{/}\n{/g' | grep '"name"' | while IFS= read -r line; do
                n=$(echo "$line" | sed -n 's/.*"name":"\([^"]*\)".*/\1/p')
                s=$(echo "$line" | sed -n 's/.*"severity":"\([^"]*\)".*/\1/p')
                m=$(echo "$line" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                r=$(echo "$line" | sed -n 's/.*"remedy":"\([^"]*\)".*/\1/p')
                if [ "$s" = "low" ]; then
                    wrap_banner_line "${n} [info]" 37 " ℹ️  " "     "
                else
                    wrap_banner_line "${n} [${s}]" 37 " ⚠️  " "     "
                fi
                wrap_banner_line "$m" 38 "    " "    "
                wrap_banner_line "$r" 35 "    💡 " "       "
                hd
            done
        fi
        hr
        ;;
    --*|-*)
        echo "❌ Unknown option: $1 (see --help)" >&2
        exit 2
        ;;
    *)
        echo "❌ Unknown argument: $1 (see --help)" >&2
        exit 2
        ;;
esac
exit 0

