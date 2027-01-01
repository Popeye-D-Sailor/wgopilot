#!/bin/sh
# ==============================================================================
# WGOPilot™ Helper Sub-Library: System Conflict Detection, Integrity Audit & Log/Report Hygiene (system_audit.sh)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Sourced automatically by helpers/common.sh
# ==============================================================================

# ==============================================================================
# System Interoperability & Conflict Detection Engine
# Detects 3rd-party packages that take over routing, firewall, or DNS
# ==============================================================================

check_system_conflicts() {
    # 1. mwan3 (Multi-WAN policy routing)
    if [ -f /etc/init.d/mwan3 ] && (/etc/init.d/mwan3 enabled 2>/dev/null || safe_pgrep_f mwan3 >/dev/null 2>&1); then
        echo "CRIT|mwan3|mwan3 Multi-WAN active|mwan3 rules override default VPN routing. Exclude VPN interface in /etc/config/mwan3 or stop mwan3."
    fi

    # 2. pbr / vpn-policy-routing (Stangri's Policy-Based Routing)
    if [ -f /etc/init.d/pbr ] && (/etc/init.d/pbr enabled 2>/dev/null || safe_pgrep_f pbr >/dev/null 2>&1); then
        echo "WARN|pbr|pbr Policy Routing active|pbr manages custom routing tables which may conflict with Table 100 bypass rules."
    elif [ -f /etc/init.d/vpn-policy-routing ] && (/etc/init.d/vpn-policy-routing enabled 2>/dev/null || safe_pgrep_f vpn-policy-routing >/dev/null 2>&1); then
        echo "WARN|vpn-policy-routing|vpn-policy-routing active|Legacy routing rules may conflict with Table 100 bypass rules."
    fi

    # 3. AdGuardHome
    if [ -f /etc/init.d/AdGuardHome ] && (/etc/init.d/AdGuardHome enabled 2>/dev/null || pidof AdGuardHome >/dev/null 2>&1); then
        echo "WARN|AdGuardHome|AdGuardHome active on port 53|AdGuardHome intercepts DNS before Dnsmasq. Domain split-tunneling (nftsets) requires Dnsmasq."
    fi

    # 4. DoH/DoT Proxies (https-dns-proxy / stubby / dnscrypt-proxy)
    if [ -f /etc/init.d/https-dns-proxy ] && (/etc/init.d/https-dns-proxy enabled 2>/dev/null || pidof https-dns-proxy >/dev/null 2>&1); then
        echo "WARN|https-dns-proxy|DoH proxy active|DNS is encrypted directly via WAN. May bypass VPN DNS resolvers and leak protections."
    elif [ -f /etc/init.d/stubby ] && (/etc/init.d/stubby enabled 2>/dev/null || pidof stubby >/dev/null 2>&1); then
        echo "WARN|stubby|Stubby DoT proxy active|Encrypted DNS queries bypass VPN tunnel DNS configuration."
    elif pidof dnscrypt-proxy >/dev/null 2>&1 || { [ -f /etc/init.d/dnscrypt-proxy ] && [ -s /etc/config/dnscrypt-proxy ] && /etc/init.d/dnscrypt-proxy enabled 2>/dev/null; }; then
        echo "WARN|dnscrypt-proxy|dnscrypt-proxy active|DNS queries may bypass VPN tunnel DNS."
    fi

    # 5. Tailscale
    if command -v tailscale >/dev/null 2>&1 && (pidof tailscaled >/dev/null 2>&1 || [ -e /var/run/tailscale/tailscaled.sock ]); then
        echo "INFO|tailscale|Mesh active (Tailscale®)|Route rules for Tailscale® coexist via table 52. Ensure exit node does not hijack default route."
    fi

    # 6. ZeroTier
    if command -v zerotier-cli >/dev/null 2>&1 && pidof zerotier-one >/dev/null 2>&1; then
        echo "INFO|zerotier|Mesh active (ZeroTier®)|Ensure managed routes for ZeroTier® do not conflict with default VPN route."
    fi

    # 7. Podkop
    if [ -f /etc/init.d/podkop ] && (/etc/init.d/podkop enabled 2>/dev/null || safe_pgrep_f podkop >/dev/null 2>&1); then
        echo "WARN|podkop|Podkop policy routing active|Podkop routing tables may interfere with WireGuard default gateway."
    fi

    # 8. GL.iNet Stock Firmware & Proprietary VPN Wrapper (gl-sdk4 / gl_vpn) & Hardware Offload
    local _is_gl_fw=0
    if [ -f /etc/glversion ] || [ -d /usr/lib/oui-httpd ]; then
        _is_gl_fw=1
    fi
    local _gl_vpn_on=0
    if { [ -f /etc/init.d/gl_vpn ] && (/etc/init.d/gl_vpn enabled 2>/dev/null || pidof gl_vpn >/dev/null 2>&1 || pidof gl-vpn >/dev/null 2>&1); } \
       || ip link show 2>/dev/null | grep -qE ': (wgclient|ovpnclient)[0-9]*(:|@)'; then
        _gl_vpn_on=1
        echo "CRIT|gl-inet-vpn|GL.iNet stock VPN client active|GL.iNet proprietary VPN daemon conflicts with OpenWrt fw4/fw3 netifd routing. Stop VPN Client in GL.iNet Admin Panel or flash vanilla OpenWrt."
    fi
    local _hw_offload_on=0
    if [ "$(uci -q get glconfig.general.hw_acc 2>/dev/null)" = "1" ] || [ "$(uci -q get firewall.@defaults[0].flow_offloading_hw 2>/dev/null)" = "1" ]; then
        _hw_offload_on=1
        if [ "$_is_gl_fw" -eq 1 ]; then
            echo "WARN|gl-inet-hw-accel|Hardware Network Acceleration active|Hardware offloading (HNAT/NSS) can bypass Split-Tunneling fwmark 0x100 rules. Turn off Network Acceleration in GL.iNet Admin Panel or set flow_offloading_hw='0'."
        else
            echo "WARN|hw-flow-offload|Hardware Flow Offloading active|Hardware offloading (flow_offloading_hw='1') can bypass Split-Tunneling fwmark 0x100 rules. Set firewall.@defaults[0].flow_offloading_hw='0'."
        fi
    fi
    if [ "$_is_gl_fw" -eq 1 ] && [ "$_gl_vpn_on" -eq 0 ] && [ "$_hw_offload_on" -eq 0 ]; then
        echo "INFO|gl-inet-firmware|GL.iNet stock firmware detected|Keep GL.iNet built-in VPN Client and VPN Policy Routing disabled in the GL.iNet Admin Panel, or flash vanilla OpenWrt for native performance."
    fi

    # 9. Travelmate Auto-VPN Hook (trm_vpn=1)
    if [ -f /etc/init.d/travelmate ] && (/etc/init.d/travelmate enabled 2>/dev/null || safe_pgrep_f travelmate >/dev/null 2>&1); then
        if [ "$(uci -q get travelmate.global.trm_vpn 2>/dev/null)" = "1" ]; then
            echo "WARN|travelmate|Travelmate auto-VPN hook enabled|Travelmate (trm_vpn=1) attempts to toggle VPN interfaces directly. Set travelmate.global.trm_vpn=0 so WGOPilot Autopilot manages tunnel state."
        fi
    fi

    # 10. SmartDNS / MosDNS Custom DNS Splitters
    if [ -f /etc/init.d/smartdns ] && (/etc/init.d/smartdns enabled 2>/dev/null || pidof smartdns >/dev/null 2>&1); then
        echo "WARN|smartdns|SmartDNS resolver active|SmartDNS may bypass Dnsmasq nftset domain split-tunneling and VPN DNS leak guard."
    elif [ -f /etc/init.d/mosdns ] && (/etc/init.d/mosdns enabled 2>/dev/null || pidof mosdns >/dev/null 2>&1); then
        echo "WARN|mosdns|MosDNS resolver active|MosDNS may bypass Dnsmasq nftset domain split-tunneling and VPN DNS leak guard."
    fi

    # 11. Transparent Proxy Suites (OpenClash / PassWall / HomeProxy / Nikki)
    for tp_pkg in openclash passwall passwall2 homeproxy nikki; do
        if [ -f "/etc/init.d/${tp_pkg}" ] && ("/etc/init.d/${tp_pkg}" enabled 2>/dev/null || safe_pgrep_f "$tp_pkg" >/dev/null 2>&1); then
            echo "WARN|${tp_pkg}|${tp_pkg} transparent proxy active|TPROXY/REDIRECT nftables chains and fwmarks may collide with WGOPilot tunnel routing and Table 100 split-tunneling."
        fi
    done

    # 12. banIP & adblock-lean (Non-blocking coexistence advisories)
    if [ -f /etc/init.d/banip ] && (/etc/init.d/banip enabled 2>/dev/null || safe_pgrep_f banip >/dev/null 2>&1); then
        echo "INFO|banip|banIP blocklist active (compatible)|Allowlist your VPN endpoint IP/ASN in banIP if strict GeoIP/ASN feeds interrupt tunnel handshakes."
    fi
    if [ -f /etc/init.d/adblock-lean ] && (/etc/init.d/adblock-lean enabled 2>/dev/null || safe_pgrep_f adblock-lean >/dev/null 2>&1); then
        echo "INFO|adblock-lean|adblock-lean active (compatible)|Coexists cleanly with Dnsmasq and WGOPilot DNS leak shield. Allowlist any bypassed domain blocked by adblock-lean."
    fi
}

print_system_conflicts() {
    local mode="${1:-full}"
    local raw_conflicts
    raw_conflicts=$(check_system_conflicts)

    if [ -z "$raw_conflicts" ]; then
        if [ "$mode" != "quiet" ] && [ "$mode" != "compact" ]; then
            echo "✓ No routing or DNS conflicts detected."
        fi
        return 0
    fi

    local count=0
    local oifs="$IFS"
    IFS='
'
    for line in $raw_conflicts; do
        [ -z "$line" ] && continue
        count=$((count + 1))
        local sev=$(echo "$line" | cut -d'|' -f1)
        local pkg=$(echo "$line" | cut -d'|' -f2)
        local issue=$(echo "$line" | cut -d'|' -f3)
        local advice=$(echo "$line" | cut -d'|' -f4)

        local icon="⚠️"
        case "$sev" in
            CRIT) icon="🚨" ;;
            WARN) icon="⚠️" ;;
            INFO) icon="ℹ️" ;;
        esac

        if [ "$mode" = "compact" ]; then
            echo "  ${icon} ${pkg}: ${issue}"
        else
            echo "${icon} [${sev}] ${pkg}"
            IFS="$oifs"
            wrap_banner_line "Issue: ${issue}" 36 "  • " "    "
            wrap_banner_line "Advice: ${advice}" 34 "  💡 " "     "
            IFS='
'
            echo ""
        fi
    done
    IFS="$oifs"
    return "$count"
}

_get_local_lan_cidrs() {
    local vpn_iface="${1:-wgopilot}"
    local wan_iface=""
    command -v detect_wan_iface_name >/dev/null 2>&1 && wan_iface=$(detect_wan_iface_name 2>/dev/null)
    local lan_cidr=""
    command -v get_lan_cidr >/dev/null 2>&1 && lan_cidr=$(get_lan_cidr 2>/dev/null)
    local uci_cidrs
    uci_cidrs=$(uci -q show network 2>/dev/null | awk -v wan="${wan_iface:-wan}" -v vpn="$vpn_iface" '
        function nm2pfx(nm,    o, i, v, b, bit, sz, pfx) {
            if (split(nm, o, ".") != 4) return 24
            pfx = 0; sz = 0
            for (i = 1; i <= 4; i++) {
                if (o[i] !~ /^[0-9]+$/ || o[i] < 0 || o[i] > 255) return 24
                v = int(o[i])
                for (b = 7; b >= 0; b--) {
                    bit = int(v / (2 ^ b)) % 2
                    if (bit == 1) { if (sz) return 24; pfx++ } else { sz = 1 }
                }
            }
            return pfx
        }
        function mask_cidr(ip, pfx,    o, i, val, bits, step, k, res) {
            if (split(ip, o, ".") != 4) return ""
            for (i = 1; i <= 4; i++) {
                if (o[i] !~ /^[0-9]+$/ || o[i] < 0 || o[i] > 255) return ""
                val = int(o[i])
                bits = pfx - (i - 1) * 8
                if (bits >= 8) res[i] = val
                else if (bits <= 0) res[i] = 0
                else {
                    step = 1
                    for (k = 0; k < (8 - bits); k++) step *= 2
                    res[i] = int(val / step) * step
                }
            }
            return sprintf("%d.%d.%d.%d/%d", res[1], res[2], res[3], res[4], pfx)
        }
        /^network\.[^.]+\.(ipaddr|netmask)=/ {
            eq = index($0, "=")
            lhs = substr($0, 1, eq - 1)
            val = substr($0, eq + 1)
            gsub(/^["'\'']|["'\'']$/, "", val)
            split(lhs, p, ".")
            sec = p[2]; key = p[3]
            if (sec ~ /^@/ || sec == wan || sec == (wan "6") || sec == vpn || sec == "wgopilot" || sec == "wgserver" || sec == "tun_ovpn" || sec == "loopback") next
            secs[sec] = 1
            if (key == "ipaddr") ips[sec] = val
            else if (key == "netmask") nms[sec] = val
        }
        END {
            for (s in secs) {
                raw = ips[s]
                if (raw == "") continue
                split(raw, toks, /[ \t]+/)
                for (t in toks) {
                    tok = toks[t]
                    if (tok ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(\/[0-9]+)?$/) {
                        if (index(tok, "/") > 0) {
                            split(tok, a, "/")
                            c = mask_cidr(a[1], int(a[2]))
                        } else {
                            pfx = (nms[s] != "") ? nm2pfx(nms[s]) : 24
                            c = mask_cidr(tok, pfx)
                        }
                        if (c != "" && !seen[c]++) out = (out == "" ? c : out " " c)
                    }
                }
            }
            if (out != "") print out
        }
    ')
    local out="" c
    for c in $lan_cidr $uci_cidrs; do
        [ -z "$c" ] && continue
        case " $out " in
            *" $c "*) ;;
            *) out="${out:+${out} }${c}" ;;
        esac
    done
    echo "${out:-192.168.1.0/24}"
}

_is_ip_in_cidrs() {
    local ip="$1"
    local cidrs="$2"
    [ -z "$ip" ] || [ -z "$cidrs" ] && return 1
    awk -v ip="$ip" -v cidrs="$cidrs" '
    function ip2int(s,    p, n, i) {
        n = split(s, p, ".")
        if (n != 4) return -1
        for (i = 1; i <= 4; i++) {
            if (p[i] !~ /^[0-9]+$/ || p[i] < 0 || p[i] > 255) return -1
        }
        return ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4]
    }
    BEGIN {
        iv = ip2int(ip)
        if (iv < 0) exit 1
        m = split(cidrs, arr, /[ \t]+/)
        for (i = 1; i <= m; i++) {
            if (arr[i] == "") continue
            split(arr[i], parts, "/")
            nv = ip2int(parts[1])
            pfx = (parts[2] ~ /^[0-9]+$/) ? int(parts[2]) : 32
            if (nv < 0 || pfx < 0 || pfx > 32) continue
            sz = 1
            for (k = 0; k < (32 - pfx); k++) sz *= 2
            st = nv - (nv % sz)
            if (iv >= st && iv < (st + sz)) exit 0
        }
        exit 1
    }'
}

_remap_ip_to_lan_cidr() {
    local old_ip="$1"
    local lan_cidr="${2:-192.168.1.0/24}"
    local lan_ip="${3:-192.168.1.1}"
    lan_ip="${lan_ip%%/*}"
    awk -v oip="$old_ip" -v lcidr="$lan_cidr" -v lip="$lan_ip" '
    BEGIN {
        if (split(oip, oa, ".") != 4) { print oip; exit }
        split(lcidr, cp, "/")
        pfx = (cp[2] ~ /^[0-9]+$/) ? int(cp[2]) : 24
        if (split(cp[1], na, ".") != 4) { print oip; exit }
        if (split(lip, la, ".") != 4) { la[1]=na[1]; la[2]=na[2]; la[3]=na[3]; la[4]=int(na[4])+1 }
        if (pfx <= 24) {
            printf "%d.%d.%d.%d\n", la[1], la[2], la[3], oa[4]
        } else if (pfx <= 30) {
            sz = 1
            for (k = 0; k < (32 - pfx); k++) sz *= 2
            net_last = int(na[4] / sz) * sz
            hoff = int(oa[4]) % sz
            if (sz >= 4) {
                if (hoff == 0) hoff = 1
                else if (hoff == sz - 1) hoff = sz - 2
            }
            printf "%d.%d.%d.%d\n", na[1], na[2], na[3], net_last + hoff
        } else {
            printf "%d.%d.%d.%d\n", na[1], na[2], na[3], na[4]
        }
    }'
}

# ==============================================================================
# Pre-Load System State Drift & LuCI/CLI Integrity Validator
# Compares /etc/wgopilot.conf against live UCI firewall, kernel routes, ip rules,
# nftables sets, and 3rd-party services to detect out-of-band changes in LuCI/CLI.
# ==============================================================================

# Shared IPv6 policy & leak-guard verification used by both doctor/audit_system_integrity
# (IPV6_POLICY_DRIFT) and diagnostics.sh Control 4 (--compliance-json) so fw3 & fw4 never contradict.
_audit_ipv6_policy_state() {
    local iface="${1:-${INTERFACE:-$(detect_interface)}}"
    local is_intentional_off="${2:-0}"
    local cfg_v6
    cfg_v6=$(get_ipv6_mode)
    _V6_AUDIT_MODE="$cfg_v6"
    _V6_AUDIT_OK=0
    _V6_AUDIT_COMP_DT=""
    _V6_AUDIT_DRIFT_TITLE=""
    _V6_AUDIT_DRIFT_BODY=""

    if [ "$cfg_v6" = "native" ]; then
        _V6_AUDIT_OK=1
        _V6_AUDIT_COMP_DT="IPv6 set to native WAN (potential IPv6 leak vector)"
        return 0
    fi
    if [ "$cfg_v6" != "block" ] && [ "$cfg_v6" != "tunnel" ]; then
        _V6_AUDIT_OK=1
        _V6_AUDIT_COMP_DT="IPv6 policy verified (${cfg_v6})"
        return 0
    fi

    local v6_uci_ok=0 r
    for r in $(fw_list_sections '^wgopilot-block-ipv6$'); do
        if [ "$(uci -q get "firewall.${r}.enabled" 2>/dev/null)" != "0" ]; then
            v6_uci_ok=1
            break
        fi
    done

    local is_v6_trans=0
    type _has_ipv6_transition_wan >/dev/null 2>&1 && _has_ipv6_transition_wan 2>/dev/null && is_v6_trans=1
    local _wan_z _lan_z
    _wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    [ -z "$_wan_z" ] && _wan_z="wan"
    _lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    [ -z "$_lan_z" ] && _lan_z="lan"

    local v6_live_fw_ok=1
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        nft list table inet fw4 2>/dev/null | grep -q 'wgopilot-block-ipv6' || v6_live_fw_ok=0
        if [ "$v6_live_fw_ok" -eq 1 ] && [ "$is_v6_trans" -eq 1 ]; then
            nft list chain inet fw4 "output_${_wan_z}" 2>/dev/null | grep -q 'wgopilot_v6_out_guard' || v6_live_fw_ok=0
        fi
    elif command -v ip6tables >/dev/null 2>&1; then
        if ! ip6tables -S 2>/dev/null | grep -q 'wgopilot'; then
            if ! ip6tables -S "zone_${_lan_z}_forward" 2>/dev/null | grep -qE "zone_${_wan_z}_dest_(REJECT|DROP)|-j (REJECT|DROP)"; then
                v6_live_fw_ok=0
            fi
        fi
        if [ "$v6_live_fw_ok" -eq 1 ] && [ "$is_v6_trans" -eq 1 ]; then
            if ! { ip6tables -S "zone_${_wan_z}_output" 2>/dev/null | grep -qE 'wgopilot_v6_out_guard|wgopilot|REJECT|DROP' || { [ -s /tmp/wgopilot_v6_out_ip6t.state ] && ip6tables -S OUTPUT 2>/dev/null | grep -qE 'wgopilot_v6_out_guard|REJECT|DROP'; }; }; then
                v6_live_fw_ok=0
            fi
        fi
    fi

    local v6_rt_ok=1
    if [ "$is_v6_trans" -eq 0 ]; then
        local _v6_routes _v6_dis=0
        _v6_routes=$(ip -6 route show default 2>/dev/null; ip -6 route show 2>/dev/null)
        if [ -r /proc/sys/net/ipv6/conf/all/disable_ipv6 ] && [ "$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null)" = "1" ]; then
            _v6_dis=1
        fi
        if [ "$cfg_v6" = "block" ]; then
            if printf '%s\n' "$_v6_routes" | grep -v 'unreachable' | grep -qE '^default '; then
                v6_rt_ok=0
            elif [ "$_v6_dis" -eq 0 ] && ! printf '%s\n' "$_v6_routes" | grep -q 'unreachable'; then
                v6_rt_ok=0
            fi
        elif [ "$cfg_v6" = "tunnel" ]; then
            if printf '%s\n' "$_v6_routes" | grep -E '^default ' | grep -vE "dev (${iface}|tun_ovpn)([[:space:]]|\$)" | grep -q .; then
                v6_rt_ok=0
            elif [ "$is_intentional_off" -ne 1 ] && [ "$_v6_dis" -eq 0 ] && ! printf '%s\n' "$_v6_routes" | grep -Eq "(^default .*dev (${iface}|tun_ovpn)|unreachable)"; then
                v6_rt_ok=0
            fi
        fi
    fi

    if [ "$v6_uci_ok" -eq 1 ] && [ "$v6_live_fw_ok" -eq 1 ] && [ "$v6_rt_ok" -eq 1 ]; then
        _V6_AUDIT_OK=1
        if [ "$cfg_v6" = "block" ]; then
            if [ "$is_v6_trans" -eq 1 ]; then
                _V6_AUDIT_COMP_DT="IPv6 WAN forwarding & output blocked via wgopilot_v6_out_guard (Transition WAN)"
            else
                _V6_AUDIT_COMP_DT="IPv6 WAN forwarding & output strictly blocked (Zero-Leak policy)"
            fi
        else
            if [ "$is_v6_trans" -eq 1 ]; then
                _V6_AUDIT_COMP_DT="IPv6 dual-stack tunneled + wgopilot_v6_out_guard active (Transition WAN)"
            else
                _V6_AUDIT_COMP_DT="IPv6 dual-stack routed inside encrypted tunnel"
            fi
        fi
        return 0
    fi

    _V6_AUDIT_OK=0
    if [ "$is_v6_trans" -eq 1 ]; then
        if [ "$cfg_v6" = "block" ]; then
            _V6_AUDIT_COMP_DT="IPv6 policy is block, but live Transition-WAN IPv6 leak guard is missing"
            _V6_AUDIT_DRIFT_TITLE="IPv6 Leak Protection Turned Off"
            _V6_AUDIT_DRIFT_BODY="IPv6 is set to Block in WGOPilot™, but the router's IPv6 transition-WAN leak guard was removed or changed. Websites could see your real IPv6 address."
        else
            _V6_AUDIT_COMP_DT="IPv6 Transition WAN detected, but wgopilot_v6_out_guard is missing"
            _V6_AUDIT_DRIFT_TITLE="IPv6 VPN Leak Protection Changed"
            _V6_AUDIT_DRIFT_BODY="IPv6 is set to Tunnel Through VPN (with Leak Protection) in WGOPilot™, but the router's WAN IPv6 transition leak guard was removed or changed. Websites could see your real ISP IPv6 address."
        fi
    elif [ "$cfg_v6" = "block" ]; then
        if [ "$v6_uci_ok" -eq 0 ] || [ "$v6_live_fw_ok" -eq 0 ]; then
            _V6_AUDIT_COMP_DT="IPv6 policy is block, but live firewall IPv6 drop rule is missing"
        else
            _V6_AUDIT_COMP_DT="IPv6 policy is block, but kernel IPv6 unreachable route is missing or bypassed"
        fi
        _V6_AUDIT_DRIFT_TITLE="IPv6 Leak Protection Turned Off"
        _V6_AUDIT_DRIFT_BODY="IPv6 is set to Block in WGOPilot™, but the router's IPv6 block rule was removed or changed. Websites could see your real IPv6 address."
    else
        if [ "$v6_uci_ok" -eq 0 ] || [ "$v6_live_fw_ok" -eq 0 ]; then
            _V6_AUDIT_COMP_DT="IPv6 policy is tunnel, but WAN IPv6 leak block rule is missing"
        else
            _V6_AUDIT_COMP_DT="IPv6 policy is tunnel, but a non-VPN default IPv6 route is present"
        fi
        _V6_AUDIT_DRIFT_TITLE="IPv6 VPN Leak Protection Changed"
        _V6_AUDIT_DRIFT_BODY="IPv6 is set to Tunnel Through VPN (with Leak Protection) in WGOPilot™, but the router's WAN IPv6 leak block or VPN IPv6 route was removed or changed. Websites could see your real ISP IPv6 address."
    fi
    return 1
}

audit_system_integrity() {
    local mode="${1:-text}"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local act_loc=$(get_active_session_var "ACTIVE_LOCATION")
    local uci_dis=$(uci -q get network.${iface}.disabled 2>/dev/null)
    local is_intentional_off=0
    if [ "$act_loc" = "Disconnected" ] || [ "$uci_dis" = "1" ]; then
        is_intentional_off=1
    fi

    local drift_lines=""
    add_drift() {
        local d_sev="$1" d_code="$2" d_title="$3" d_detail="$4"
        if [ -n "$drift_lines" ]; then
            drift_lines="${drift_lines}
${d_sev}|${d_code}|${d_title}|${d_detail}"
        else
            drift_lines="${d_sev}|${d_code}|${d_title}|${d_detail}"
        fi
    }

    # 0. Missing Managed Interface Checks (H-03, Cover Mode & OpenVPN® tun_ovpn aware)
    local is_cover_mode=0
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        is_cover_mode=1
    fi
    local has_prov=$(get_config_value "PROVIDER" "")
    local has_end=$(get_config_value "ENDPOINT" "")
    local act_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
    local tun_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
    local is_ovpn_mode=0
    if [ "$act_proto" = "ovpn" ] || is_ovpn_active || ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        is_ovpn_mode=1
    else
        case "$tun_proto" in
            openvpn*) is_ovpn_mode=1 ;;
        esac
    fi
    local has_wg_setup=0
    if [ -n "$has_end" ] || [ -n "$(get_active_session_var "ACTIVE_PUBKEY")" ] || [ -n "$(get_active_session_var "LAST_PUBKEY")" ]; then
        has_wg_setup=1
    elif [ -n "$has_prov" ] && type vault_has_secret >/dev/null 2>&1 && vault_has_secret "$has_prov"; then
        has_wg_setup=1
    elif [ -d "${CONFIG_DIR:-/etc/wgopilot/wg_config}" ] && [ -n "$(find "${CONFIG_DIR:-/etc/wgopilot/wg_config}" -maxdepth 3 -type f -name '*.conf' ! -path '*/inbound_server/*' 2>/dev/null | head -n1)" ]; then
        has_wg_setup=1
    fi
    if [ "$is_cover_mode" -eq 0 ]; then
        if [ "$is_ovpn_mode" -eq 1 ]; then
            if is_ovpn_active && ! uci -q get "network.tun_ovpn" >/dev/null 2>&1; then
                add_drift "CRIT" "INTERFACE_MISSING" "VPN Interface Missing in Network" \
                    "Interface 'tun_ovpn' was deleted in Router Admin UI (Network -> Interfaces)."
            fi
        elif [ "$has_wg_setup" -eq 1 ]; then
            if ! uci -q get "network.${iface}" >/dev/null 2>&1; then
                add_drift "CRIT" "INTERFACE_MISSING" "VPN Interface Missing in Network" \
                    "Interface '${iface}' was deleted in Router Admin UI (Network -> Interfaces)."
            fi
        fi

        if [ "$(get_config_value "SERVER_ENABLED" "0")" = "1" ]; then
            if ! uci -q get network.wgserver >/dev/null 2>&1; then
                add_drift "CRIT" "WGSERVER_MISSING" "Inbound Server Interface Missing" \
                    "Interface 'wgserver' was deleted in Router Admin UI while Inbound Server is enabled."
            fi
        fi
    fi

    # 1. Kill Switch (Cabin Seal) Check: Config has KILL_SWITCH=1, but LAN->WAN forwarding was re-enabled outside WGOPilot
    local cfg_ks="${KILL_SWITCH:-1}"
    local now_ts=$(date +%s 2>/dev/null || echo 0)
    local temp_ks_bypass_active=0
    if [ -f /tmp/wgopilot_pause_until ]; then
        local p_until=$(cat /tmp/wgopilot_pause_until 2>/dev/null | tr -dc '0-9')
        [ -n "$p_until" ] && [ "$p_until" -gt "$now_ts" ] 2>/dev/null && temp_ks_bypass_active=1
    fi
    if [ "$temp_ks_bypass_active" -eq 0 ] && [ -f /tmp/wgopilot_captive.state ]; then
        local c_act=$(awk -F= '$1=="CAPTIVE_ACTIVE"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        local c_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        if [ "$c_act" = "1" ] && [ -n "$c_exp" ] && [ "$c_exp" -gt "$now_ts" ] 2>/dev/null; then
            temp_ks_bypass_active=1
        fi
    fi
    if [ "$cfg_ks" = "1" ] && [ "$temp_ks_bypass_active" -eq 0 ] && uci -q get "network.${iface}" >/dev/null 2>&1; then
        local live_ks=$(get_killswitch_status)
        if [ "$live_ks" != "1" ]; then
            add_drift "CRIT" "KILL_SWITCH_DRIFT" "Kill Switch (Cabin Seal) Turned Off" \
                "Your Kill Switch is set to ON in WGOPilot™, but the router firewall is currently allowing direct internet traffic. If your VPN drops, your real IP address could leak."
        fi
    fi

    # 2. IPv6 Policy / Leak Guard Check: Single shared check used by both doctor (IPV6_POLICY_DRIFT) and compliance Control 4
    if ! _audit_ipv6_policy_state "$iface" "$is_intentional_off"; then
        add_drift "CRIT" "IPV6_POLICY_DRIFT" "$_V6_AUDIT_DRIFT_TITLE" "$_V6_AUDIT_DRIFT_BODY"
    fi

    # 3. VPN Firewall Zone Check: Managed interface exists in network UCI, but is missing from VPN firewall zone
    if [ "$is_cover_mode" -eq 0 ]; then
        local _chk_fw_if=""
        if [ "$is_ovpn_mode" -eq 1 ] && { is_ovpn_active || uci -q get "network.tun_ovpn" >/dev/null 2>&1; }; then
            _chk_fw_if="tun_ovpn"
        elif uci -q get "network.${iface}" >/dev/null 2>&1; then
            _chk_fw_if="$iface"
        fi
        if [ -n "$_chk_fw_if" ]; then
            local vpn_z_found=0
            local vpn_z_name=""
            for z in $(uci -q show firewall 2>/dev/null | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
                local zn=$(uci -q get "firewall.${z}.name")
                local znet=$(uci -q get "firewall.${z}.network")
                local zdev=$(uci -q get "firewall.${z}.device")
                if echo " $znet $zdev " | grep -q " ${_chk_fw_if} "; then
                    vpn_z_found=1
                    vpn_z_name="$zn"
                    break
                fi
            done
            if [ "$vpn_z_found" -eq 0 ]; then
                local site_lbl=$(get_config_value "SITE_LABEL" "")
                local net_desc="Your local network"
                [ -n "$site_lbl" ] && net_desc="Your ${site_lbl} local network"
                add_drift "CRIT" "FIREWALL_ZONE_DRIFT" "VPN Firewall Rules Removed/Disabled" \
                    "${net_desc} is no longer linked to the VPN firewall zone (${_chk_fw_if}), which can block internet access while the VPN is connected."
            fi
        fi
    fi

    # 4. Split-Tunnel / Domain & Device Bypass Check
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_prio="${PBR_PRIORITY:-1000}"
    local dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
    local bypass_drift=0
    local bypass_reason=""
    local _ip_rules_cache
    _ip_rules_cache=$(ip rule show 2>/dev/null)
    if [ -s "$dom_conf" ]; then
        local _has_nft=0 _nft_mangle_pre=""
        if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
            _has_nft=1
            _nft_mangle_pre=$(nft list chain inet fw4 mangle_prerouting 2>/dev/null)
        fi
        if ! printf '%s\n' "$_ip_rules_cache" | grep -q "fwmark 0x100 lookup ${pbr_tbl}"; then
            bypass_drift=1
            bypass_reason="Domain Split-Tunneling routing rules were reset and need to be refreshed so bypassed websites and apps bypass the VPN"
        elif [ "$_has_nft" -eq 1 ] && ! printf '%s\n' "$_nft_mangle_pre" | grep -q 'wan_bypass_v4'; then
            bypass_drift=1
            bypass_reason="Domain Split-Tunneling firewall rules were cleared by a router firewall reload"
        elif [ "$_has_nft" -eq 1 ] && ! printf '%s\n' "$_nft_mangle_pre" | grep -q 'wan_bypass_v4.*ct mark set'; then
            bypass_drift=1
            bypass_reason="Domain Split-Tunneling connection protection needs to be refreshed so bypassed websites and active streams stay stable"
        else
            local dom_cnt=$(grep -vE '^[[:space:]]*(#|$|[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?[[:space:]]*$|([0-9a-fA-F]{0,4}:){2,}[0-9a-fA-F]{0,4}(/[0-9]+)?[[:space:]]*$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null | wc -l | tr -d ' ')
            local dnsm_cnt=$(grep -cE '^(nftset|ipset)=' /tmp/dnsmasq.d/wgopilot_bypass.conf 2>/dev/null | tr -d ' ')
            if [ "${dom_cnt:-0}" -gt 0 ] && [ "${dnsm_cnt:-0}" -lt "${dom_cnt:-0}" ]; then
                bypass_drift=1
                bypass_reason="Your saved Domain Split-Tunneling list (${dom_cnt} domains) needs to be synced with the router's DNS service (${dnsm_cnt:-0} active) so bypassed websites work properly"
            fi
        fi
    fi
    # Check enabled vs disabled VPN-Bypass-* rules in UCI firewall vs live routing rules
    local enabled_ips=" "
    local enabled_devs=" "
    for r in $(fw_list_sections '^VPN-Bypass'); do
        local r_en=$(uci -q get "firewall.${r}.enabled")
        [ "$r_en" = "0" ] && continue
        local r_ip=$(uci -q get "firewall.${r}.src_ip")
        r_ip="${r_ip%/32}"
        if [ -n "$r_ip" ]; then
            enabled_ips="${enabled_ips}${r_ip} "
            if ! printf '%s\n' "$_ip_rules_cache" | grep -q "from ${r_ip} lookup ${pbr_tbl}"; then
                bypass_drift=1
                bypass_reason="A bypassed device (${r_ip}) is missing its direct internet route and may still be routing through the VPN"
            fi
        fi
        local r_dev=$(uci -q get "firewall.${r}.src_dev")
        [ -z "$r_dev" ] && r_dev=$(uci -q get "firewall.${r}.device")
        if [ -z "$r_dev" ]; then
            local _rname=$(uci -q get "firewall.${r}.name")
            case "$_rname" in
                VPN-Bypass-Net-*) r_dev="${_rname#VPN-Bypass-Net-}" ;;
            esac
        fi
        if [ -n "$r_dev" ]; then
            enabled_devs="${enabled_devs}${r_dev} "
            if ! printf '%s\n' "$_ip_rules_cache" | grep -qE "iif ${r_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                bypass_drift=1
                bypass_reason="A bypassed interface/VLAN (${r_dev}) is missing its direct internet route and may still be routing through the VPN"
            fi
        fi
    done
    local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    if [ -s "$_ib_conf" ]; then
        while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
            [ -z "$_ib_dev" ] && continue
            case "$_ib_if" in \#*) continue ;; esac
            enabled_devs="${enabled_devs}${_ib_dev} "
            if ! printf '%s\n' "$_ip_rules_cache" | grep -qE "iif ${_ib_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                bypass_drift=1
                bypass_reason="A bypassed interface/VLAN (${_ib_dev}) is missing its direct internet route and may still be routing through the VPN"
            fi
        done < "$_ib_conf"
    fi
    local orphan_rules=$(printf '%s\n' "$_ip_rules_cache" | awk -v tbl="$pbr_tbl" -v prio="${pbr_prio}:" '
        $1 == prio && $0 ~ ("lookup " tbl "$") && $0 !~ /fwmark/ {
            for (i = 2; i < NF; i++) {
                if ($i == "from" && $(i+1) != "all") print "IP|" $(i+1)
                if ($i == "iif") print "DEV|" $(i+1)
            }
        }
    ')
    for orule in $orphan_rules; do
        local rtype="${orule%%|*}"
        local rval="${orule#*|}"
        [ -z "$rval" ] && continue
        if [ "$rtype" = "IP" ]; then
            case "$enabled_ips" in
                *" ${rval} "*|*" ${rval}/32 "*) ;;
                *)
                    bypass_drift=1
                    bypass_reason="A device bypass (${rval}) was turned off outside WGOPilot™, but its old routing rule is still active and could block that device's internet"
                    ;;
            esac
        elif [ "$rtype" = "DEV" ]; then
            case "$enabled_devs" in
                *" ${rval} "*) ;;
                *)
                    bypass_drift=1
                    bypass_reason="An interface/VLAN bypass (${rval}) was turned off outside WGOPilot™, but its old routing rule is still active"
                    ;;
            esac
        fi
    done
    if [ "$bypass_drift" -eq 1 ]; then
        add_drift "WARN" "BYPASS_ROUTING_DRIFT" "Split-Tunnel Rules Need Refresh" \
            "${bypass_reason}."
    fi

    # 5. Strict DNS Leak Guard Check
    local cfg_dns_hijack=$(get_config_value "DNS_HIJACK" "$(get_config_value "STRICT_DNS_LEAK" "0")")
    if [ "$cfg_dns_hijack" = "1" ]; then
        if [ "$(uci -q get firewall.wgopilot_dns_hijack.enabled 2>/dev/null)" = "0" ] || \
           ! uci -q get firewall.wgopilot_dns_hijack >/dev/null 2>&1; then
            add_drift "WARN" "DNS_GUARD_DRIFT" "Strict DNS Leak Guard Turned Off" \
                "Strict DNS Leak Guard is ON in WGOPilot™, but the router firewall rule that prevents DNS leaks was turned off or removed."
        fi
    fi

    # 5b. Tunnel Interface MTU Drift Check (skip WireGuard UCI MTU check when OpenVPN is active)
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" != "ovpn" ] && [ ! -d /sys/class/net/tun_ovpn ]; then
        local cfg_mtu=$(get_config_value "MTU" "")
        local uci_mtu=$(uci -q get network.${iface}.mtu 2>/dev/null)
        local prof_mtu=""
        local act_prof=$(get_active_session_var "ACTIVE_PROFILE")
        if [ -n "$act_prof" ]; then
            local p_file=""
            if [ -f "${CONFIG_DIR}/${act_prof}.conf" ]; then
                p_file="${CONFIG_DIR}/${act_prof}.conf"
            elif [ -f "${CONFIG_DIR}/${act_prof}" ]; then
                p_file="${CONFIG_DIR}/${act_prof}"
            elif [ -f "$act_prof" ]; then
                p_file="$act_prof"
            else
                p_file=$(find "$CONFIG_DIR" -maxdepth 3 -type f -iname "$(basename "$act_prof" .conf).conf" 2>/dev/null | head -n 1)
            fi
            [ -n "$p_file" ] && [ -f "$p_file" ] && prof_mtu=$(parse_conf_value "$p_file" "MTU" 2>/dev/null)
        fi
        if [ -n "$cfg_mtu" ] && [ -n "$uci_mtu" ] && [ "$cfg_mtu" != "$uci_mtu" ] && { [ -z "$prof_mtu" ] || [ "$prof_mtu" != "$uci_mtu" ]; }; then
            add_drift "WARN" "MTU_DRIFT" "Tunnel MTU Changed (${uci_mtu} vs ${cfg_mtu})" \
                "The router interface network.${iface}.mtu was set to ${uci_mtu} outside WGOPilot™ (WGOPilot™ is configured for ${cfg_mtu})."
        fi
    fi

    # 5c. LAN Subnet Change / Orphaned Device & Port-Forward IPs (W-01 Option A)
    local lan_cidr=$(get_lan_cidr 2>/dev/null)
    [ -z "$lan_cidr" ] && lan_cidr="192.168.1.0/24"
    local local_cidrs=$(_get_local_lan_cidrs "$iface")
    local wan_dev_chk=$(detect_wan_dev 2>/dev/null)
    _is_ip_on_local_lan() {
        local _chk_ip="$1"
        if _is_ip_in_cidrs "$_chk_ip" "$local_cidrs"; then
            return 0
        fi
        local _rt_out=$(ip -4 route get "$_chk_ip" 2>/dev/null | head -n1)
        if [ -n "$_rt_out" ] && ! echo "$_rt_out" | grep -q ' via '; then
            if [ -z "$wan_dev_chk" ] || ! echo "$_rt_out" | grep -q " dev ${wan_dev_chk} "; then
                if ! echo "$_rt_out" | grep -Eq " dev (${iface}|tun_ovpn) "; then
                    return 0
                fi
            fi
        fi
        return 1
    }
    local bad_dev_ips=""
    local _sa_glob_restore=0
    case $- in *f*) ;; *) set -f; _sa_glob_restore=1 ;; esac
    for d_file in /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf; do
        [ -f "$d_file" ] || continue
        for dip in $(grep -vE '^[[:space:]]*(#|$)' "$d_file" 2>/dev/null); do
            case "$dip" in
                */*) ;;
                [0-9]*.[0-9]*.[0-9]*.[0-9]*)
                    if ! _is_ip_on_local_lan "$dip"; then
                        case " $bad_dev_ips " in
                            *" $dip "*) ;;
                            *) bad_dev_ips="${bad_dev_ips}${dip} " ;;
                        esac
                    fi
                    ;;
            esac
        done
    done
    [ "$_sa_glob_restore" -eq 1 ] && set +f
    local pf_target=$(get_config_value "PORT_FORWARD_TARGET_IP" "")
    if [ -n "$pf_target" ]; then
        case "$pf_target" in
            */*) ;;
            [0-9]*.[0-9]*.[0-9]*.[0-9]*)
                if ! _is_ip_in_cidrs "$pf_target" "$local_cidrs"; then
                    if ! _is_ip_on_local_lan "$pf_target"; then
                        case " $bad_dev_ips " in
                            *" $pf_target "*) ;;
                            *) bad_dev_ips="${bad_dev_ips}${pf_target} " ;;
                        esac
                    fi
                fi
                ;;
        esac
    fi
    if [ -n "$bad_dev_ips" ]; then
        bad_dev_ips=$(echo "$bad_dev_ips" | sed 's/[[:space:]]*$//')
        add_drift "WARN" "ORPHAN_SUBNET_DEVICE" "Bypass/PF IP on Old LAN Subnet" \
            "Saved device IP (${bad_dev_ips}) does not match current LAN subnet (${lan_cidr})."
    fi

    # 6. Competing 3rd-Party Routing / VPN Services (CRIT / WARN only)
    local sys_c=$(check_system_conflicts 2>/dev/null)
    if [ -n "$sys_c" ]; then
        local oifs="$IFS"
        IFS='
'
        for cline in $sys_c; do
            [ -z "$cline" ] && continue
            local c_sev=$(echo "$cline" | cut -d'|' -f1)
            local c_pkg=$(echo "$cline" | cut -d'|' -f2)
            local c_iss=$(echo "$cline" | cut -d'|' -f3)
            local c_adv=$(echo "$cline" | cut -d'|' -f4)
            if [ "$c_sev" = "CRIT" ] || [ "$c_sev" = "WARN" ]; then
                add_drift "$c_sev" "CONFLICT_${c_pkg}" "Conflicting App (${c_pkg})" "${c_iss}. ${c_adv}"
            fi
        done
        IFS="$oifs"
    fi

    local sig_file="/tmp/wgopilot_drift.last_sig"
    if [ -n "$drift_lines" ]; then
        local cur_sig=$(printf '%s\n' "$drift_lines" | awk -F'|' '{print $2}' | tr '\n' ',' | sed 's/,$//')
        local prev_sig=""
        [ -f "$sig_file" ] && prev_sig=$(cat "$sig_file" 2>/dev/null)
        if [ -n "$cur_sig" ] && [ "$cur_sig" != "$prev_sig" ]; then
            printf '%s\n' "$cur_sig" > "$sig_file" 2>/dev/null
            log_autopilot_event "DRIFT_DETECTED" "$iface" "External router setting change detected (${cur_sig})" "/tmp/vpn_autopilot.log"
        fi
    else
        rm -f "$sig_file" 2>/dev/null
    fi

    if [ "$mode" = "--json" ]; then
        local json_items=""
        local has_d="false"
        if [ -n "$drift_lines" ]; then
            has_d="true"
            local oifs="$IFS"
            IFS='
'
            for dline in $drift_lines; do
                [ -z "$dline" ] && continue
                local ds=$(jesc "$(echo "$dline" | cut -d'|' -f1)")
                local dc=$(jesc "$(echo "$dline" | cut -d'|' -f2)")
                local dt=$(jesc "$(echo "$dline" | cut -d'|' -f3)")
                local dd=$(jesc "$(echo "$dline" | cut -d'|' -f4)")
                local item=$(printf '{"severity":"%s","code":"%s","title":"%s","detail":"%s"}' "$ds" "$dc" "$dt" "$dd")
                if [ -n "$json_items" ]; then
                    json_items="${json_items},${item}"
                else
                    json_items="$item"
                fi
            done
            IFS="$oifs"
        fi
        printf '{"status":"ok","has_drift":%s,"items":[%s]}\n' "$has_d" "$json_items"
        return 0
    fi

    if [ -n "$drift_lines" ]; then
        echo "$drift_lines"
        return 1
    fi
    return 0
}

repair_system_integrity() {
    local mode="${1:-text}"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local fixed_list=""
    add_fixed() {
        if [ -n "$fixed_list" ]; then
            fixed_list="${fixed_list}; $1"
        else
            fixed_list="$1"
        fi
    }

    local drift_out=$(audit_system_integrity text)
    if [ -z "$drift_out" ]; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","repaired":false,"message":"All WGOPilot™ firewall, routing, IPv6, and split-tunnel protections are already in sync."}\n'
        else
            echo "✓ All system protections are already in sync."
        fi
        return 0
    fi

    # 0. Repair Missing Network Interfaces if needed (H-03, OpenVPN® tun_ovpn aware)
    local _rep_ovpn=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || is_ovpn_active; then
        _rep_ovpn=1
    else
        case "$(get_config_value "TUNNEL_PROTOCOL" "wireguard")" in
            openvpn*) _rep_ovpn=1 ;;
        esac
    fi
    if echo "$drift_out" | grep -q 'INTERFACE_MISSING'; then
        if [ "$_rep_ovpn" -eq 1 ] && is_ovpn_active; then
            uci set "network.tun_ovpn=interface"
            uci set "network.tun_ovpn.proto=none"
            uci set "network.tun_ovpn.device=tun_ovpn"
            uci commit network 2>/dev/null
            add_fixed "Recreated missing interface 'tun_ovpn' for OpenVPN® in router network config"
        else
            uci set "network.${iface}=interface"
            uci set "network.${iface}.proto=wireguard"
            local cfg_mtu=$(get_config_value "MTU" "1350")
            uci set "network.${iface}.mtu=${cfg_mtu}"
            local cur_prov=$(get_config_value "PROVIDER" "nordvpn")
            if type vault_get_secret >/dev/null 2>&1; then
                local pk=$(vault_get_secret "$cur_prov" 2>/dev/null)
                [ -z "$pk" ] && pk=$(vault_get_secret "custom" 2>/dev/null)
                [ -n "$pk" ] && is_wireguard_private_key_valid "$pk" && uci set "network.${iface}.private_key=${pk}"
                unset -v pk
            fi
            uci commit network 2>/dev/null
            add_fixed "Recreated missing VPN interface '${iface}' in router network config"
        fi
    fi

    if echo "$drift_out" | grep -q 'WGSERVER_MISSING'; then
        if [ -f "/usr/share/wgopilot/helpers/server_manager.sh" ]; then
            sh "/usr/share/wgopilot/helpers/server_manager.sh" --repair >/dev/null 2>&1
        fi
        add_fixed "Repaired missing Inbound Server network interface"
    fi

    # 1. Repair Firewall Zone Drift if needed
    if echo "$drift_out" | grep -q 'FIREWALL_ZONE_DRIFT'; then
        local lan_z=$(detect_lan_firewall_zone)
        local vpn_z=""
        if ! vpn_z=$(detect_vpn_firewall_zone "$iface") || [ -z "$vpn_z" ]; then
            vpn_z="wgopilot"
        fi
        local vz_sec=""
        for z in $(uci -q show firewall 2>/dev/null | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
            if [ "$(uci -q get firewall.${z}.name)" = "$vpn_z" ]; then
                vz_sec="$z"
                break
            fi
        done
        if [ -z "$vz_sec" ]; then
            vz_sec=$(uci add firewall zone)
            uci set firewall.${vz_sec}.name="$vpn_z"
            uci set firewall.${vz_sec}.input='REJECT'
            uci set firewall.${vz_sec}.output='ACCEPT'
            uci set firewall.${vz_sec}.forward='REJECT'
        fi
        uci set firewall.${vz_sec}.masq='1'
        uci set firewall.${vz_sec}.mtu_fix='1'
        local cur_znet=$(uci -q get firewall.${vz_sec}.network)
        local cur_zdev=$(uci -q get firewall.${vz_sec}.device)
        if ! echo " $cur_znet " | grep -q " ${iface} "; then
            uci add_list firewall.${vz_sec}.network="$iface" 2>/dev/null || uci set firewall.${vz_sec}.network="$iface"
        fi
        if [ "$_rep_ovpn" -eq 1 ]; then
            if ! echo " $cur_znet " | grep -q " tun_ovpn "; then
                uci add_list firewall.${vz_sec}.network="tun_ovpn" 2>/dev/null
            fi
            if ! echo " $cur_zdev " | grep -q " tun_ovpn "; then
                uci add_list firewall.${vz_sec}.device="tun_ovpn" 2>/dev/null
            fi
        fi
        local has_lan_vpn=0
        for f in $(uci -q show firewall 2>/dev/null | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
            if [ "$(uci -q get firewall.${f}.src)" = "$lan_z" ] && [ "$(uci -q get firewall.${f}.dest)" = "$vpn_z" ]; then
                uci -q delete firewall.${f}.enabled
                has_lan_vpn=1
            fi
        done
        if [ "$has_lan_vpn" -eq 0 ]; then
            local nf=$(uci add firewall forwarding)
            uci set firewall.${nf}.src="$lan_z"
            uci set firewall.${nf}.dest="$vpn_z"
            uci set firewall.${nf}.enabled='1'
        fi
        commit_firewall
        add_fixed "Restored VPN firewall zone and local network connection"
    fi

    # 2. Repair Kill Switch if needed
    if echo "$drift_out" | grep -q 'KILL_SWITCH_DRIFT'; then
        set_killswitch_state 1
        add_fixed "Turned Kill Switch (Cabin Seal) back ON in the router firewall"
    fi

    # 3. Repair IPv6 Policy if needed
    if echo "$drift_out" | grep -q 'IPV6_POLICY_DRIFT'; then
        set_ipv6_mode "$(get_ipv6_mode)" >/dev/null 2>&1
        add_fixed "Restored IPv6 leak protection ($(get_ipv6_mode))"
    fi

    # 4. Repair DNS Leak Guard if needed
    if echo "$drift_out" | grep -q 'DNS_GUARD_DRIFT'; then
        set_dns_leak_guard 1 >/dev/null 2>&1
        add_fixed "Turned Strict DNS Leak Guard back ON"
    fi

    # 4b. Repair Tunnel MTU Drift if needed
    if echo "$drift_out" | grep -q 'MTU_DRIFT'; then
        local cfg_m=$(get_config_value "MTU" "${DEFAULT_WG_MTU:-1350}")
        uci set network.${iface}.mtu="${cfg_m}" 2>/dev/null
        uci_commit_if_changed network
        ip link set dev "$iface" mtu "$cfg_m" 2>/dev/null || true
        add_fixed "Restored tunnel MTU (${cfg_m}) on network.${iface}"
    fi

    # 5. Repair Split-Tunnel / Domain & Device Bypass
    if echo "$drift_out" | grep -q 'BYPASS_ROUTING_DRIFT'; then
        if [ -f "${DOMAIN_HELPER:-/usr/share/wgopilot/helpers/domain_bypass.sh}" ] && [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
            sh "${DOMAIN_HELPER:-/usr/share/wgopilot/helpers/domain_bypass.sh}" --apply >/dev/null 2>&1 || true
        fi
        if [ -f "${SPLIT_HELPER:-/usr/share/wgopilot/helpers/split_tunnel.sh}" ]; then
            sh "${SPLIT_HELPER:-/usr/share/wgopilot/helpers/split_tunnel.sh}" --sync >/dev/null 2>&1
        fi
        add_fixed "Refreshed Split-Tunneling device and domain bypass rules"
    fi

    # 5c. Repair Orphaned LAN Subnet Device & Port-Forward IPs (W-01 Option A)
    if echo "$drift_out" | grep -q 'ORPHAN_SUBNET_DEVICE'; then
        local lan_cidr=$(get_lan_cidr 2>/dev/null)
        [ -z "$lan_cidr" ] && lan_cidr="192.168.1.0/24"
        local lan_ip=$(detect_lan_ip 2>/dev/null)
        [ -z "$lan_ip" ] && lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}' | cut -d'/' -f1)
        [ -z "$lan_ip" ] && lan_ip="192.168.1.1"
        local local_cidrs=$(_get_local_lan_cidrs "$iface")
        local wan_dev_rep=$(detect_wan_dev 2>/dev/null)
        _is_rep_ip_local() {
            local _rip="$1"
            _is_ip_in_cidrs "$_rip" "$local_cidrs" && return 0
            local _rt_out=$(ip -4 route get "$_rip" 2>/dev/null | head -n1)
            if [ -n "$_rt_out" ] && ! echo "$_rt_out" | grep -q ' via '; then
                if [ -z "$wan_dev_rep" ] || ! echo "$_rt_out" | grep -q " dev ${wan_dev_rep} "; then
                    if ! echo "$_rt_out" | grep -Eq " dev (${iface}|tun_ovpn) "; then
                        return 0
                    fi
                fi
            fi
            return 1
        }
        for d_file in /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf; do
            [ -f "$d_file" ] || continue
            local tmp_df="${d_file}.tmp.$$"
            : > "$tmp_df" 2>/dev/null || continue
            local _df_line _df_tok _new_ip
            while IFS= read -r _df_line || [ -n "$_df_line" ]; do
                case "$_df_line" in
                    ""|\#*|[[:space:]]*\#*)
                        printf '%s\n' "$_df_line" >> "$tmp_df"
                        ;;
                    */*)
                        printf '%s\n' "$_df_line" >> "$tmp_df"
                        ;;
                    *)
                        _df_tok=$(printf '%s' "$_df_line" | tr -d ' \t\r')
                        case "$_df_tok" in
                            [0-9]*.[0-9]*.[0-9]*.[0-9]*)
                                if is_valid_ipv4 "$_df_tok" && ! _is_rep_ip_local "$_df_tok"; then
                                    _new_ip=$(_remap_ip_to_lan_cidr "$_df_tok" "$lan_cidr" "$lan_ip")
                                    printf '%s\n' "${_new_ip:-$_df_tok}" >> "$tmp_df"
                                else
                                    printf '%s\n' "$_df_line" >> "$tmp_df"
                                fi
                                ;;
                            *)
                                printf '%s\n' "$_df_line" >> "$tmp_df"
                                ;;
                        esac
                        ;;
                esac
            done < "$d_file"
            if [ -s "$tmp_df" ]; then
                if mv -f "$tmp_df" "$d_file" 2>/dev/null; then
                    chmod 600 "$d_file" 2>/dev/null
                else
                    rm -f "$tmp_df" 2>/dev/null
                fi
            else
                rm -f "$tmp_df" 2>/dev/null
            fi
        done

        local pf_target=$(get_config_value "PORT_FORWARD_TARGET_IP" "")
        if [ -n "$pf_target" ]; then
            case "$pf_target" in
                */*) ;;
                [0-9]*.[0-9]*.[0-9]*.[0-9]*)
                    if is_valid_ipv4 "$pf_target" && ! _is_rep_ip_local "$pf_target"; then
                        local new_pf=$(_remap_ip_to_lan_cidr "$pf_target" "$lan_cidr" "$lan_ip")
                        [ -n "$new_pf" ] && set_config_value "PORT_FORWARD_TARGET_IP" "$new_pf"
                    fi
                    ;;
            esac
        fi

        if [ -f "/usr/share/wgopilot/helpers/split_tunnel.sh" ]; then
            sh "/usr/share/wgopilot/helpers/split_tunnel.sh" --sync >/dev/null 2>&1
        fi
        if [ -f "/usr/share/wgopilot/helpers/port_forward.sh" ]; then
            sh "/usr/share/wgopilot/helpers/port_forward.sh" --apply >/dev/null 2>&1
        fi
        add_fixed "Updated orphaned device and port-forward IPs to current LAN subnet (${lan_cidr})"
    fi

    # 6. Remediate auto-fixable conflicting services (pbr, vpn-policy-routing, gl_vpn, travelmate hook)
    if echo "$drift_out" | grep -Eq 'CONFLICT_(pbr|vpn-policy-routing|gl-inet-vpn|travelmate)'; then
        for c_svc in pbr vpn-policy-routing gl_vpn; do
            local _c_run=0
            if [ "$c_svc" = "gl_vpn" ]; then
                (pidof gl_vpn >/dev/null 2>&1 || pidof gl-vpn >/dev/null 2>&1) && _c_run=1
            else
                safe_pgrep_f "$c_svc" >/dev/null 2>&1 && _c_run=1
            fi
            if [ -f "/etc/init.d/${c_svc}" ] && ("/etc/init.d/${c_svc}" enabled 2>/dev/null || [ "$_c_run" -eq 1 ]); then
                "/etc/init.d/${c_svc}" stop >/dev/null 2>&1
                "/etc/init.d/${c_svc}" disable >/dev/null 2>&1
                add_fixed "Stopped & disabled conflicting service '${c_svc}'"
            fi
        done
        if [ "$(uci -q get travelmate.global.trm_vpn 2>/dev/null)" = "1" ]; then
            uci set travelmate.global.trm_vpn='0' 2>/dev/null
            uci commit travelmate 2>/dev/null
            /etc/init.d/travelmate reload >/dev/null 2>&1
            add_fixed "Disabled Travelmate auto-VPN hook (trm_vpn=0)"
        fi
    fi

    rm -f /tmp/wgopilot_drift.last_sig 2>/dev/null
    [ -z "$fixed_list" ] && fixed_list="Re-verified and synchronized system firewall & routing tables"
    log_autopilot_event "DRIFT_REPAIRED" "$iface" "$fixed_list" "/tmp/vpn_autopilot.log"
    if [ "$mode" = "--json" ]; then
        local safe_msg=$(jesc "$fixed_list")
        printf '{"status":"ok","repaired":true,"message":"%s"}\n' "$safe_msg"
    else
        echo "✓ Repaired: ${fixed_list}"
    fi
    return 0
}

adopt_system_drift() {
    local mode="${1:-text}"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local adopted_list=""
    add_adopted() {
        if [ -n "$adopted_list" ]; then
            adopted_list="${adopted_list}; $1"
        else
            adopted_list="$1"
        fi
    }

    local drift_out=$(audit_system_integrity text)
    if [ -z "$drift_out" ]; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","adopted":false,"message":"All WGOPilot™ settings already match live router settings."}\n'
        else
            echo "✓ All WGOPilot™ settings already match live router settings."
        fi
        return 0
    fi

    if echo "$drift_out" | grep -q 'KILL_SWITCH_DRIFT'; then
        set_config_value "KILL_SWITCH" "0"
        KILL_SWITCH="0"
        add_adopted "Synced Kill Switch = OFF to match router firewall"
    fi

    if echo "$drift_out" | grep -q 'IPV6_POLICY_DRIFT'; then
        local live_if_v6=$(uci -q get network.${iface}.ipv6 2>/dev/null)
        local live_v6="native"
        if [ "$live_if_v6" = "1" ]; then
            live_v6="tunnel"
        elif uci -q show firewall 2>/dev/null | grep -q "name='wgopilot-block-ipv6'" || [ "$(uci -q get network.wan6.disabled 2>/dev/null)" = "1" ]; then
            live_v6="block"
        fi
        if [ "$live_v6" = "tunnel" ]; then
            set_config_value "IPV6_MODE" "tunnel"
            set_config_value "BLOCK_IPV6" "0"
            add_adopted "Synced IPv6 Policy = Tunnel (Dual-Stack) to match router settings"
        elif [ "$live_v6" = "block" ]; then
            set_config_value "IPV6_MODE" "block"
            set_config_value "BLOCK_IPV6" "1"
            add_adopted "Synced IPv6 Policy = Block (IPv4 Only) to match router settings"
        else
            set_config_value "IPV6_MODE" "native"
            set_config_value "BLOCK_IPV6" "0"
            add_adopted "Synced IPv6 Policy = Native ISP to match router settings"
        fi
    fi

    if echo "$drift_out" | grep -q 'DNS_GUARD_DRIFT'; then
        set_config_value "DNS_HIJACK" "0"
        set_config_value "STRICT_DNS_LEAK" "0"
        add_adopted "Synced Strict DNS Leak Guard = OFF to match router firewall"
    fi

    if echo "$drift_out" | grep -q 'MTU_DRIFT'; then
        local live_mtu=$(uci -q get network.${iface}.mtu 2>/dev/null)
        if [ -n "$live_mtu" ] && is_uint "$live_mtu"; then
            set_config_value "MTU" "$live_mtu"
            add_adopted "Synced Tunnel MTU = ${live_mtu} to match network.${iface}"
        fi
    fi

    if echo "$drift_out" | grep -q 'BYPASS_ROUTING_DRIFT'; then
        if [ -f "/usr/share/wgopilot/helpers/split_tunnel.sh" ]; then
            sh "/usr/share/wgopilot/helpers/split_tunnel.sh" --sync >/dev/null 2>&1
        fi
        add_adopted "Synced Split-Tunnel routing table to match router firewall rules"
    fi

    rm -f /tmp/wgopilot_drift.last_sig 2>/dev/null
    [ -z "$adopted_list" ] && adopted_list="Kept current router settings and updated WGOPilot™ preferences"
    log_autopilot_event "DRIFT_ADOPTED" "$iface" "$adopted_list" "/tmp/vpn_autopilot.log"
    if [ "$mode" = "--json" ]; then
        local safe_msg=$(jesc "$adopted_list")
        printf '{"status":"ok","adopted":true,"message":"%s"}\n' "$safe_msg"
    else
        echo "✓ Synced WGOPilot™ to router changes: ${adopted_list}"
    fi
    return 0
}

# ==============================================================================

# ==============================================================================
# Logging & Memory Management Utilities
# ==============================================================================

append_capped_log() {
    local log_file="$1"
    local msg="$2"
    local max_lines="${3:-100}"
    [ -z "$log_file" ] || [ -z "$msg" ] && return 0
    echo "$msg" >> "$log_file"
    if [ -f "$log_file" ]; then
        prune_wgopilot_logs "" "$log_file" "$max_lines"
    fi
}

prune_wgopilot_logs() {
    local mode="${1:-$(get_config_value "LOG_RETENTION" "7d")}"
    local log_file="${2:-/tmp/vpn_autopilot.log}"
    local max_lines="${3:-150}"

    if [ "$mode" = "clear" ]; then
        : > /tmp/vpn_autopilot.log 2>/dev/null
        : > /tmp/net_catch.log 2>/dev/null
        rm -f /tmp/autopilot_advisory.last /tmp/autopilot_advisory.dismissed 2>/dev/null
        return 0
    fi

    if [ -f "$log_file" ]; then
        local max_age=0
        case "$mode" in
            24h|1d)  max_age=86400 ;;
            7d|week) max_age=604800 ;;
            30d|1m)  max_age=2592000 ;;
            365d|1y) max_age=31536000 ;;
            reboot|off|*) max_age=0 ;;
        esac

        local now_ep=$(date +%s 2>/dev/null || echo 0)
        if [ "$max_age" -gt 0 ] && [ "$now_ep" -gt 1000000 ]; then
            local cutoff=$((now_ep - max_age))
            if awk -F'|' -v cut="$cutoff" '
                $1 ~ /^[0-9]+$/ { if ($1 >= cut) print $0; next }
                { print $0 }
            ' "$log_file" 2>/dev/null | tail -n "$max_lines" > "${log_file}.tmp.$$" 2>/dev/null && [ -s "${log_file}.tmp.$$" ]; then
                mv -f "${log_file}.tmp.$$" "$log_file" 2>/dev/null
            else
                rm -f "${log_file}.tmp.$$" 2>/dev/null
            fi
        else
            local count=$(wc -l < "$log_file" 2>/dev/null || echo 0)
            if [ "${count:-0}" -gt "$max_lines" ]; then
                tail -n "$max_lines" "$log_file" > "${log_file}.tmp.$$" 2>/dev/null && mv -f "${log_file}.tmp.$$" "$log_file" 2>/dev/null
            fi
        fi
    fi

    # Also enforce administrator-configured stale diagnostic report, provider cache & temp file cleanup
    if [ "$log_file" = "/tmp/vpn_autopilot.log" ]; then
        cleanup_wgopilot_reports_and_temp "--auto" >/dev/null 2>&1
    fi
    return 0
}

# Sweep stale one-shot scratch files and expired provider relay caches in /tmp RAM
sweep_stale_tmp_ram_caches() {
    local now_ep=$(date +%s 2>/dev/null || echo 0)
    local cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
    local act_prov=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null | tr 'A-Z' 'a-z')
    local act_grp=$(get_config_value "SERVER_GROUP" "standard" 2>/dev/null | tr 'A-Z' 'a-z')

    # 1. Remove zero-byte or one-shot CLI / diagnostic / curl scratch files left in /tmp
    rm -f /tmp/wgopilot_curl_err.txt /tmp/wgopilot_pkg.err /tmp/vpn_diag_report.txt /tmp/vpn_raw_logs.txt \
          /tmp/vpn_cities_indexed.txt /tmp/vpn_cities_raw.txt /tmp/vpn_countries_indexed.txt \
          /tmp/vpn_servers_indexed.txt /tmp/active_devices.txt /tmp/active_ifaces.txt \
          /tmp/vpn_config_index.txt /tmp/vpn_dirs_idx.txt /tmp/vpn_provs_idx.txt \
          /tmp/static_sb_pick.tmp /tmp/static_pool_add.tmp /tmp/static_pool_del.tmp \
          /tmp/static_confs_idx.tmp /tmp/static_standby_idx.tmp /tmp/standby_pin_idx.tmp \
          /tmp/picked_location.txt /tmp/speedtest_up.tmp 2>/dev/null

    # 2. Sweep interrupted speedtest / backup / upload scratch files older than 1 hour
    if [ "$now_ep" -gt 1000000 ]; then
        local _tf _tep
        for _tf in /tmp/wgopilot_sp_* /tmp/speedtest_* /tmp/wgopilot_bench_eps_* /tmp/wgopilot_dl_* /tmp/wgopilot_up_* /tmp/wgopilot_i18n_upload_* /tmp/wgopilot_client_awg_* /tmp/wgopilot_*.tmp*; do
            [ -f "$_tf" ] || continue
            _tep=$(wgp_file_mtime "$_tf")
            if [ -n "$_tep" ] && [ $((now_ep - _tep)) -gt 3600 ] 2>/dev/null; then
                rm -f "$_tf" 2>/dev/null
            fi
        done
    fi

    # 3. Prune inactive-provider or expired per-country/per-group relay caches in /tmp/wgopilot_cache
    if [ -d "$cache_dir" ]; then
        local _is_auto=0
        is_provider_automated "$act_prov" && _is_auto=1
        if [ "$_is_auto" -eq 0 ]; then
            rm -f "$cache_dir"/countries.json "$cache_dir"/countries_sorted.txt "$cache_dir"/cities_by_cc.txt 2>/dev/null
        fi
        local _p _pfx
        for _p in $(list_available_providers); do
            if [ "$_is_auto" -eq 0 ] || [ "$_p" != "$act_prov" ]; then
                _pfx=$(provider_cap "$_p" get_cache_prefix "${_p}_" | tr -cd 'a-zA-Z0-9_-')
                [ -n "$_pfx" ] && rm -f "${cache_dir}/${_pfx}"* 2>/dev/null
                # Guard legacy nord_ caches if nordvpn adapter does not emit nord_ prefix yet
                [ "$_p" = "nordvpn" ] && [ "$_pfx" != "nord_" ] && rm -f "${cache_dir}/nord_"* 2>/dev/null
            fi
        done
        if [ "$act_prov" = "nordvpn" ]; then
            local leg_grp="legacy_standard"
            case "$act_grp" in
                p2p) leg_grp="legacy_p2p" ;;
                double_vpn|double|multihop) leg_grp="legacy_double_vpn" ;;
                onion|tor) leg_grp="legacy_onion_over_vpn" ;;
                dedicated) leg_grp="legacy_dedicated_ip" ;;
            esac
            local _nf _nts
            for _nf in "$cache_dir"/nord_servers_*.txt; do
                [ -f "$_nf" ] || continue
                case "$_nf" in
                    *"_${leg_grp}.txt")
                        _nts=$(head -n 1 "$_nf" 2>/dev/null | sed -n 's/^#TS=//p' | tr -dc '0-9')
                        if [ -n "$_nts" ] && [ "$now_ep" -gt 1000000 ] && [ $((now_ep - _nts)) -gt 86400 ] 2>/dev/null; then
                            rm -f "$_nf" 2>/dev/null
                        fi
                        ;;
                    *)
                        # Inactive server group cache — evict immediately to free RAM
                        rm -f "$_nf" 2>/dev/null
                        ;;
                esac
            done
        fi
    fi
}

# Return "count|bytes|kb" of diagnostic report, trace & temporary cache files in /tmp RAM
get_report_temp_files_stats() {
    local cnt=0
    local bytes=0
    local f sz
    for f in \
        "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" \
        "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" \
        "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" \
        "${PATH_SELF_ANALYSIS:-/tmp/wgopilot_self_analysis}" \
        "${PATH_AUTODOCTOR_LOG:-/tmp/wgopilot_autodoctor.log}" \
        "${PATH_DRIFT_CACHE:-/tmp/wgopilot_drift.json}" \
        "${PATH_BYPASS_V4_CACHE:-/tmp/wgopilot_bypass_v4.cache}" \
        /tmp/autopilot_advisory.last \
        /tmp/autopilot_advisory.dismissed \
        /tmp/net_catch.log \
        /tmp/wgopilot_*.tmp* \
        /tmp/wgopilot_email_* \
        /tmp/wgopilot_sa_fix_*; do
        [ -f "$f" ] || continue
        sz=$(wc -c < "$f" 2>/dev/null | tr -dc '0-9')
        sz=${sz:-0}
        cnt=$((cnt + 1))
        bytes=$((bytes + sz))
    done
    local kb=0
    if [ "$bytes" -gt 0 ]; then
        kb=$(( (bytes + 1023) / 1024 ))
    fi
    printf '%d|%d|%d\n' "$cnt" "$bytes" "$kb"
}

# Clean up diagnostic support reports, trace logs & temporary files in /tmp RAM
# Modes: --auto [schedule] | --now | --json | --text
cleanup_wgopilot_reports_and_temp() {
    local action="${1:---auto}"
    local sched="${2:-$(get_config_value "REPORT_CLEANUP_DAYS" "7d")}"
    [ -z "$sched" ] && sched="7d"

    # Never delete files while a live Support Flight Recorder session is actively recording
    local dbg_active=0
    [ -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" ] && dbg_active=1

    # Always sweep one-shot CLI scratch files & expired/inactive provider relay caches in /tmp RAM
    sweep_stale_tmp_ram_caches 2>/dev/null || true

    if [ "$action" = "--auto" ]; then
        [ "$dbg_active" -eq 1 ] && return 0
        local max_age=0
        local mtime_days=0
        case "$sched" in
            1d|24h)  max_age=86400;   mtime_days=0 ;;
            3d)      max_age=259200;  mtime_days=2 ;;
            7d|week) max_age=604800;  mtime_days=6 ;;
            14d|2w)  max_age=1209600; mtime_days=13 ;;
            30d|1m)  max_age=2592000; mtime_days=29 ;;
            60d|2m)  max_age=5184000; mtime_days=59 ;;
            90d|3m)  max_age=7776000; mtime_days=89 ;;
            manual|off|reboot|*) return 0 ;;
        esac

        local now_ep=$(date +%s 2>/dev/null || echo 0)
        [ "$now_ep" -lt 1000000 ] && return 0
        local f f_ep age_ok
        for f in \
            "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" \
            "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" \
            "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" \
            "${PATH_SELF_ANALYSIS:-/tmp/wgopilot_self_analysis}" \
            "${PATH_AUTODOCTOR_LOG:-/tmp/wgopilot_autodoctor.log}" \
            "${PATH_DRIFT_CACHE:-/tmp/wgopilot_drift.json}" \
            /tmp/vpn_autopilot.log.tmp* \
            /tmp/wgopilot_*.tmp* \
            /tmp/wgopilot_email_* \
            /tmp/wgopilot_sa_fix_*; do
            [ -f "$f" ] || continue
            f_ep=$(wgp_file_mtime "$f")
            if [ -z "$f_ep" ] && [ "$f" = "${PATH_SELF_ANALYSIS:-/tmp/wgopilot_self_analysis}" ]; then
                f_ep=$(grep '^ANALYZED_EPOCH=' "$f" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
            fi
            if [ -n "$f_ep" ] && [ "$f_ep" -gt 0 ]; then
                if [ $((now_ep - f_ep)) -ge "$max_age" ]; then
                    rm -f "$f" 2>/dev/null
                fi
            else
                age_ok=$(find /tmp -maxdepth 1 -name "$(basename "$f")" -mtime +"$mtime_days" 2>/dev/null)
                [ -n "$age_ok" ] && rm -f "$f" 2>/dev/null
            fi
        done
        return 0
    fi

    # On-demand manual cleanup (--now / --json / --text)
    local removed=0
    local bytes_freed=0
    local f sz
    for f in \
        "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" \
        "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" \
        "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" \
        "${PATH_SELF_ANALYSIS:-/tmp/wgopilot_self_analysis}" \
        "${PATH_AUTODOCTOR_LOG:-/tmp/wgopilot_autodoctor.log}" \
        "${PATH_DRIFT_CACHE:-/tmp/wgopilot_drift.json}" \
        "${PATH_BYPASS_V4_CACHE:-/tmp/wgopilot_bypass_v4.cache}" \
        /tmp/autopilot_advisory.last \
        /tmp/autopilot_advisory.dismissed \
        /tmp/net_catch.log \
        /tmp/wgopilot_*.tmp* \
        /tmp/wgopilot_email_* \
        /tmp/wgopilot_sa_fix_*; do
        [ -f "$f" ] || continue
        if [ "$dbg_active" -eq 1 ] && [ "$f" = "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" ]; then
            continue
        fi
        sz=$(wc -c < "$f" 2>/dev/null | tr -dc '0-9')
        sz=${sz:-0}
        if rm -f "$f" 2>/dev/null; then
            removed=$((removed + 1))
            bytes_freed=$((bytes_freed + sz))
        fi
    done

    local kb_freed=0
    if [ "$bytes_freed" -gt 0 ]; then
        kb_freed=$(( (bytes_freed + 1023) / 1024 ))
    fi
    local free_kb=$(df -k /tmp 2>/dev/null | awk 'NR==2 {print $4}' | tr -dc '0-9')
    free_kb=${free_kb:-16384}

    if [ "$action" = "--json" ]; then
        local msg="Cleaned up ${removed} diagnostic report & temporary file(s) in /tmp RAM (${kb_freed} KB freed)."
        if [ "$removed" -eq 0 ]; then
            msg="No stale diagnostic reports or temporary files found in /tmp RAM (already clean)."
        fi
        printf '{"status":"ok","files_removed":%d,"bytes_freed":%d,"kb_freed":%d,"free_ram_kb":%d,"report_cleanup_days":"%s","message":"%s"}\n' \
            "$removed" "$bytes_freed" "$kb_freed" "$free_kb" "$(jesc "$sched")" "$(jesc "$msg")"
    elif [ "$action" != "--silent" ]; then
        if [ "$removed" -gt 0 ]; then
            echo "🧹 Cleaned up ${removed} report & temporary file(s) in /tmp RAM (${kb_freed} KB freed)."
        else
            echo "✨ No diagnostic reports or temporary files found in /tmp RAM (already clean)."
        fi
    fi
    return 0
}

# Enterprise Syslog Mirroring (OpenWrt logread / remote syslog)
syslog_wgopilot() {
    local prio="${1:-info}"
    local tag="${2:-EVENT}"
    shift 2 2>/dev/null
    local msg="$*"
    [ -z "$msg" ] && return 0
    if [ "$(get_config_value "SYSLOG_MIRROR" "1")" = "1" ]; then
        if command -v logger >/dev/null 2>&1; then
            logger -t "wgopilot" -p "daemon.${prio}" "[${tag}] ${msg}" 2>/dev/null
        fi
    fi
}

# Custom User Event Hook Runner (post-up, post-down, port-change, failover)
run_wgopilot_hook() {
    local ev="$1"
    shift 2>/dev/null
    [ -z "$ev" ] && return 0
    local hook_dir="/etc/wgopilot/hooks"
    local script_path="${hook_dir}/${ev}.sh"
    local cfg_cmd=""
    case "$ev" in
        post-up)     cfg_cmd=$(get_config_value "HOOK_POST_UP" "") ;;
        post-down)   cfg_cmd=$(get_config_value "HOOK_POST_DOWN" "") ;;
        port-change) cfg_cmd=$(get_config_value "HOOK_PORT_CHANGE" "") ;;
        failover)    cfg_cmd=$(get_config_value "HOOK_FAILOVER" "") ;;
    esac

    local iface="${INTERFACE:-$(detect_interface)}"
    if [ -x "$script_path" ] || [ -s "$script_path" ]; then
        syslog_wgopilot "notice" "HOOK" "Executing hook script: ${script_path} ($*)"
        ( WGOPILOT_EVENT="$ev" WGOPILOT_INTERFACE="$iface" WGOPILOT_ARG1="$1" WGOPILOT_ARG2="$2" WGOPILOT_ARG3="$3" sh "$script_path" "$@" >/dev/null 2>&1 & )
    fi
    if [ -n "$cfg_cmd" ]; then
        if is_valid_hook_path "$cfg_cmd" && [ -f "$cfg_cmd" ]; then
            syslog_wgopilot "notice" "HOOK" "Executing custom ${ev} hook script: ${cfg_cmd}"
            ( WGOPILOT_EVENT="$ev" WGOPILOT_INTERFACE="$iface" WGOPILOT_ARG1="$1" WGOPILOT_ARG2="$2" WGOPILOT_ARG3="$3" sh "$cfg_cmd" "$@" >/dev/null 2>&1 & )
        else
            syslog_wgopilot "warning" "HOOK" "Rejected invalid custom ${ev} hook path"
        fi
    fi
    return 0
}

log_autopilot_event() {
    local event_code="$1"
    local target="$2"
    shift 2 2>/dev/null
    local log_file="/tmp/vpn_autopilot.log"
    local reason="$*"
    # Check if the last word is an explicit log path
    local last_word=$(echo "$reason" | awk '{print $NF}')
    if echo "$last_word" | grep -qE '^/.*\.log$'; then
        log_file="$last_word"
        reason=$(echo "$reason" | sed -e "s| ${last_word}\$||")
    fi
    [ -z "$reason" ] && reason="Automatic Recovery"

    local now_epoch=$(date +%s 2>/dev/null || echo 0)
    local now_human=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local entry="${now_epoch}|${now_human}|${event_code}|${target}|${reason}"

    # Check previous advisory for de-duplication & throttle
    local prev_epoch=0
    local prev_code=""
    local prev_target=""
    local prev_reason=""
    local prev_count=1
    if [ -f "/tmp/autopilot_advisory.last" ]; then
        local prev_line=$(head -n1 /tmp/autopilot_advisory.last 2>/dev/null)
        prev_epoch=$(echo "$prev_line" | cut -d'|' -f1 | tr -dc '0-9')
        prev_epoch=${prev_epoch:-0}
        prev_code=$(echo "$prev_line" | cut -d'|' -f2)
        prev_target=$(echo "$prev_line" | cut -d'|' -f3)
        prev_reason=$(echo "$prev_line" | cut -d'|' -f4)
        prev_count=$(echo "$prev_line" | cut -d'|' -f5)
        [ -z "$prev_count" ] || ! echo "$prev_count" | grep -qE '^[0-9]+$' && prev_count=1
    fi

    local is_same_failure=0
    if [ "$event_code" = "$prev_code" ] && [ "$target" = "$prev_target" ]; then
        is_same_failure=1
    fi

    local fail_count=1
    if [ $is_same_failure -eq 1 ]; then
        fail_count=$(( prev_count + 1 ))
    fi

    # Suppress duplicate failure log entries within NOTIFY_THROTTLE_MINUTES (default 30 minutes)
    local thr_min=""
    if [ -f /etc/wgopilot/notify.conf ]; then
        thr_min=$(sed -n 's/^NOTIFY_THROTTLE_MINUTES=//p' /etc/wgopilot/notify.conf 2>/dev/null | tr -dc '0-9' | head -n 1)
    fi
    [ -z "$thr_min" ] && thr_min=$(get_config_value "NOTIFY_THROTTLE_MINUTES" "30" | tr -dc '0-9')
    thr_min=${thr_min:-30}
    local thr_sec=$(( thr_min * 60 ))
    local elapsed=$(( now_epoch - prev_epoch ))
    local suppress_log=0
    if [ $is_same_failure -eq 1 ] && [ "$event_code" != "HEALED" ] && [ "$event_code" != "INFO" ]; then
        if [ "$thr_sec" -gt 0 ] && [ "$elapsed" -lt "$thr_sec" ] && [ "$elapsed" -ge 0 ]; then
            suppress_log=1
        fi
    elif [ $is_same_failure -eq 0 ] && [ -f "$log_file" ] && [ "$event_code" != "HEALED" ] && [ "$event_code" != "INFO" ] && [ "$thr_sec" -gt 0 ]; then
        local _last_ev_ts
        _last_ev_ts=$(awk -F'|' -v ec="$event_code" -v tg="$target" '$3 == ec && $4 == tg {ts = $1} END {print ts+0}' "$log_file" 2>/dev/null)
        if [ -n "$_last_ev_ts" ] && [ "$_last_ev_ts" -gt 0 ] 2>/dev/null; then
            local _ev_elapsed=$(( now_epoch - _last_ev_ts ))
            if [ "$_ev_elapsed" -lt "$thr_sec" ] && [ "$_ev_elapsed" -ge 0 ]; then
                suppress_log=1
            fi
        fi
    fi

    if [ $suppress_log -eq 0 ]; then
        append_capped_log "$log_file" "$entry" 100
        local sl_prio="notice"
        case "$event_code" in
            FAILOVER_FAIL|DRILL_FAIL|WAN_OUTAGE) sl_prio="err" ;;
            STANDBY_SWAP|FAILOVER_GATE)          sl_prio="warning" ;;
            HEALED|DRILL_PASS)                   sl_prio="info" ;;
        esac
        syslog_wgopilot "$sl_prio" "$event_code" "${target}: ${reason}"
        local notify_h="${HELPER_NOTIFY:-${HELPERS_DIR}/notification_manager.sh}"
        if [ -f "$notify_h" ]; then
            local _do_dispatch=1
            case "$event_code" in
                INFO|TOD_ROTATION|FLIGHT_SCHEDULE|DEVICE_BEDTIME|CLOCK_SYNC|DRIFT_REPAIRED|DRIFT_ADOPTED|PROTOCOL_SWITCH)
                    _do_dispatch=0
                    ;;
                PEER_CONNECTED)
                    [ "$(get_config_value "NOTIFY_PEER_CONNECT" "0")" != "1" ] && _do_dispatch=0
                    ;;
            esac
            if [ "$_do_dispatch" -eq 1 ]; then
                ("$notify_h" --dispatch "$event_code" "$target" "$reason" &) >/dev/null 2>&1
            fi
        fi
    fi
    case "$event_code" in
        HEALED|CONF_RESTORED|WAN_OUTAGE)
            echo "${now_epoch}|${event_code}|${target}|${reason}|0" > "${AUTOPILOT_RECOVERED_LAST:-/tmp/autopilot_recovered.last}"
            rm -f /tmp/autopilot_recovered.dismissed "${AUTOPILOT_ADVISORY_LAST:-/tmp/autopilot_advisory.last}" /tmp/autopilot_advisory.dismissed 2>/dev/null
            ;;
        STANDBY_SWAP|FAILOVER_GATE|STEALTH_FALLBACK|OVPN_FAILOVER|OVPN_RESTARTED|FAILOVER_FAIL|DRILL_FAIL|OVPN_EXHAUSTED|CONF_DUAL_DOWN|ROLLBACK|WARN)
            echo "${now_epoch}|${event_code}|${target}|${reason}|${fail_count}" > "${AUTOPILOT_ADVISORY_LAST:-/tmp/autopilot_advisory.last}"
            rm -f "${AUTOPILOT_RECOVERED_LAST:-/tmp/autopilot_recovered.last}" /tmp/autopilot_recovered.dismissed 2>/dev/null
            # Only clear dismissal if this is a NEW or DIFFERENT incident
            if [ $is_same_failure -eq 0 ]; then
                rm -f /tmp/autopilot_advisory.dismissed 2>/dev/null
            fi
            ;;
        INFO|TOD_ROTATION|FLIGHT_SCHEDULE|DEVICE_BEDTIME|CLOCK_SYNC|DRIFT_DETECTED|DRIFT_REPAIRED|DRIFT_ADOPTED|PEER_CONNECTED|PROTOCOL_SWITCH|KEY_ROTATED|PORT_FORWARD|DATA_CAP|BOOT_GUARD)
            # Routine/operational events: logged to Flight Recorder timeline (/tmp/vpn_autopilot.log) without overwriting /tmp/autopilot_advisory.last
            ;;
        *)
            echo "${now_epoch}|${event_code}|${target}|${reason}|${fail_count}" > "${AUTOPILOT_ADVISORY_LAST:-/tmp/autopilot_advisory.last}"
            rm -f "${AUTOPILOT_RECOVERED_LAST:-/tmp/autopilot_recovered.last}" /tmp/autopilot_recovered.dismissed 2>/dev/null
            if [ $is_same_failure -eq 0 ]; then
                rm -f /tmp/autopilot_advisory.dismissed 2>/dev/null
            fi
            ;;
    esac
}

get_autopilot_advisory() {
    local max_age="${1:-1800}"
    local marker_file="/tmp/autopilot_advisory.last"
    if [ ! -f "$marker_file" ] || [ -f "/tmp/autopilot_advisory.dismissed" ]; then
        if [ -f "/tmp/autopilot_recovered.last" ] && [ ! -f "/tmp/autopilot_recovered.dismissed" ]; then
            marker_file="/tmp/autopilot_recovered.last"
        else
            return 1
        fi
    fi

    local line=$(head -n1 "$marker_file" 2>/dev/null)
    [ -z "$line" ] && return 1

    local ev_epoch=$(echo "$line" | cut -d'|' -f1 | tr -dc '0-9')
    [ -z "$ev_epoch" ] && return 1
    local ev_code=$(echo "$line" | cut -d'|' -f2)
    local ev_target=$(echo "$line" | cut -d'|' -f3)
    local ev_reason=$(echo "$line" | cut -d'|' -f4)
    local ev_count=$(echo "$line" | cut -d'|' -f5)

    local now_epoch=$(date +%s 2>/dev/null | tr -dc '0-9')
    [ -z "$now_epoch" ] && now_epoch=0
    local age=$(( now_epoch - ev_epoch ))
    [ "$age" -lt 0 ] && age=0
    [ "$age" -gt "$max_age" ] && return 1

    local age_str="${age}s ago"
    if [ "$age" -ge 60 ]; then
        local m=$(( age / 60 ))
        age_str="${m}m ago"
    fi

    # Append recurrence counter if > 1
    if [ -n "$ev_count" ] && echo "$ev_count" | grep -qE '^[0-9]+$' && [ "$ev_count" -gt 1 ]; then
        age_str="${age_str} • ${ev_count}x"
    fi

    echo "${ev_code}|${ev_target}|${age_str}|${ev_reason}"
    return 0
}

dismiss_autopilot_advisory() {
    touch /tmp/autopilot_advisory.dismissed /tmp/autopilot_recovered.dismissed 2>/dev/null
}

