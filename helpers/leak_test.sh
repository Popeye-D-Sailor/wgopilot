#!/bin/sh
# ==============================================================================
# Helper: Automated VPN Leak Test Audit (DNS & IPv6 Leak Detection)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"


detect_leak_wan_ctx() {
    LT_WAN_GW=$(detect_wan_gw 2>/dev/null)
    local wan_if=$(detect_wan_iface_name 2>/dev/null)
    [ -z "$wan_if" ] && wan_if="wan"
    LT_WAN_PUB_IP=$(uci -q get "network.${wan_if}.ipaddr" 2>/dev/null)
    if [ -z "$LT_WAN_PUB_IP" ] && command -v ubus >/dev/null 2>&1; then
        LT_WAN_PUB_IP=$(ubus call "network.interface.${wan_if}" status 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
    fi
    if [ -z "$LT_WAN_PUB_IP" ]; then
        local _act_ext=$(get_active_session_var "ACTIVE_EXTERNAL_IP" 2>/dev/null)
        if [ -n "$_act_ext" ] && ! is_tunnel_active; then
            LT_WAN_PUB_IP="$_act_ext"
        fi
    fi
    LT_WAN_PUB_IP="${LT_WAN_PUB_IP%%/*}"
}

check_leak_fw_rules() {
    FW_CT_GUARD=0
    FW_WAN_DNS_BLK=0
    local _dh_cfg=$(get_config_value "DNS_HIJACK" "0")
    local _dot_cfg=$(get_config_value "BLOCK_DOT_DOH" "0")
    local _quic_cfg=$(get_config_value "BLOCK_QUIC" "0")
    FW_DNS_HIJACK=0
    FW_DOT_BLOCK=0
    FW_QUIC_BLOCK=0

    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local _nft_tbl
        _nft_tbl=$(nft list table inet fw4 2>/dev/null)
        printf '%s\n' "$_nft_tbl" | grep -qE 'wgopilot_ks_conntrack_reject|wgopilot_ks_conntrack_guard' && FW_CT_GUARD=1
        printf '%s\n' "$_nft_tbl" | grep -q 'wgopilot_dnsmasq_wan_guard' && FW_WAN_DNS_BLK=1
        [ "$_dh_cfg" = "1" ] && printf '%s\n' "$_nft_tbl" | grep -qE 'WGOPilot-Force-VPN-DNS|wgopilot_dns_hijack' && FW_DNS_HIJACK=1
        [ "$_dot_cfg" = "1" ] && printf '%s\n' "$_nft_tbl" | grep -qE 'WGOPilot-Block-DoT-853|wgopilot_dot_guard' && FW_DOT_BLOCK=1
        [ "$_quic_cfg" = "1" ] && printf '%s\n' "$_nft_tbl" | grep -qE 'WGOPilot-Block-QUIC-443|wgopilot_quic_guard' && FW_QUIC_BLOCK=1
    elif command -v iptables >/dev/null 2>&1; then
        local _ipt_f _ipt_o _ipt_n
        _ipt_f=$(iptables -S 2>/dev/null)
        _ipt_o=$(iptables -S OUTPUT 2>/dev/null)
        _ipt_n=$(iptables -t nat -S 2>/dev/null)
        printf '%s\n' "$_ipt_f" | grep -qE '(--mark 0x100.*-j REJECT|wgopilot_ks_conntrack_guard)' && FW_CT_GUARD=1
        printf '%s\n' "$_ipt_o" | grep -qE '(--dport 53.*--uid-owner|--uid-owner.*--dport 53|wgopilot_dnsmasq_wan_guard)' && FW_WAN_DNS_BLK=1
        [ "$_dh_cfg" = "1" ] && printf '%s\n' "$_ipt_n" | grep -qE 'WGOPilot-Force-VPN-DNS|wgopilot_dns_hijack' && FW_DNS_HIJACK=1
        [ "$_dot_cfg" = "1" ] && printf '%s\n' "$_ipt_f" | grep -qE 'WGOPilot-Block-DoT-853|wgopilot_dot_guard' && FW_DOT_BLOCK=1
        [ "$_quic_cfg" = "1" ] && printf '%s\n' "$_ipt_f" | grep -qE 'WGOPilot-Block-QUIC-443|wgopilot_quic_guard' && FW_QUIC_BLOCK=1
    else
        [ "$_dh_cfg" = "1" ] && FW_DNS_HIJACK=1
        [ "$_dot_cfg" = "1" ] && FW_DOT_BLOCK=1
        [ "$_quic_cfg" = "1" ] && FW_QUIC_BLOCK=1
    fi
}

evaluate_dns_trust() {
    local _ak_ip="$1"
    local _dns_isp="$2"
    local _geo_org="$3"
    local _cfg_iface_dns="$4"
    local _wan_pub_ip="$5"
    local _wan_gw="$6"
    local _is_prov_dns="$7"
    local _fw_wan_dns_blk="$8"
    local _cfg_dns="$9"

    LT_DNS_TRUSTED="false"
    LT_DNS_STATUS="secure"
    LT_DNS_LEAK="false"
    LT_DNS_MATCH_TYPE=""

    if { [ -n "$_wan_pub_ip" ] && [ "$_ak_ip" = "$_wan_pub_ip" ]; } || { [ -n "$_wan_gw" ] && [ "$_ak_ip" = "$_wan_gw" ]; }; then
        LT_DNS_TRUSTED="false"
        LT_DNS_STATUS="leak"
        LT_DNS_LEAK="true"
        LT_DNS_MATCH_TYPE="leak"
        return 0
    fi

    local _tunnel_dns_ips=" $(printf '%s %s' "$_cfg_iface_dns" "$_cfg_dns" | tr ',' ' ') "
    local _effective_dns="${_cfg_iface_dns:-$_cfg_dns}"
    local _eff_dns_ips=" $(printf '%s' "$_effective_dns" | tr ',' ' ') "
    local _eff_dns_lc
    _eff_dns_lc=$(printf '%s' "$_effective_dns" | tr 'A-Z' 'a-z')

    local _dns_mode="custom"
    case "$_eff_dns_lc" in
        ""|"provider") _dns_mode="provider" ;;
        cloudflare) _dns_mode="cloudflare" ;;
        quad9) _dns_mode="quad9" ;;
        google) _dns_mode="google" ;;
        *)
            if printf '%s' "$_eff_dns_ips" | grep -qE ' (1\.1\.1\.[123]|1\.0\.0\.[123]) '; then
                _dns_mode="cloudflare"
            elif printf '%s' "$_eff_dns_ips" | grep -qE ' (9\.9\.9\.(9|10|11)|149\.112\.112\.(112|10|11)) '; then
                _dns_mode="quad9"
            elif printf '%s' "$_eff_dns_ips" | grep -qE ' (8\.8\.8\.8|8\.8\.4\.4) '; then
                _dns_mode="google"
            elif command -v is_known_provider_dns >/dev/null 2>&1 && is_known_provider_dns "$_effective_dns"; then
                _dns_mode="provider"
            fi
            ;;
    esac

    if [ "$_is_prov_dns" = "true" ]; then
        LT_DNS_TRUSTED="true"
        LT_DNS_MATCH_TYPE="provider"
    elif [ -n "$_geo_org" ] && [ "$_dns_isp" = "$_geo_org" ]; then
        LT_DNS_TRUSTED="true"
        LT_DNS_MATCH_TYPE="provider"
    elif [ -n "$_ak_ip" ] && printf '%s' "$_tunnel_dns_ips" | grep -qF " ${_ak_ip} "; then
        LT_DNS_TRUSTED="true"
        LT_DNS_MATCH_TYPE="config"
    elif [ -n "$_dns_isp" ]; then
        local _is_cgnat_wan=0
        case "$_wan_pub_ip" in
            ""|192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*|127.*)
                _is_cgnat_wan=1
                ;;
        esac
        if echo "$_dns_isp" | grep -qiE "Cloudflare|Quad9|WoodyNet|Google"; then
            local _mode_matches=0
            if echo "$_dns_isp" | grep -qi "Cloudflare" && { [ "$_dns_mode" = "cloudflare" ] || printf '%s' "$_eff_dns_ips" | grep -qE ' (1\.1\.1\.[123]|1\.0\.0\.[123]) '; }; then
                _mode_matches=1
            elif echo "$_dns_isp" | grep -qiE "Quad9|WoodyNet" && { [ "$_dns_mode" = "quad9" ] || printf '%s' "$_eff_dns_ips" | grep -qE ' (9\.9\.9\.(9|10|11)|149\.112\.112\.(112|10|11)) '; }; then
                _mode_matches=1
            elif echo "$_dns_isp" | grep -qi "Google" && { [ "$_dns_mode" = "google" ] || printf '%s' "$_eff_dns_ips" | grep -qE ' (8\.8\.8\.8|8\.8\.4\.4) '; }; then
                _mode_matches=1
            fi
            if [ "$_mode_matches" = "1" ] || [ "${_fw_wan_dns_blk:-0}" = "1" ] || [ "$_is_cgnat_wan" = "0" ]; then
                LT_DNS_TRUSTED="true"
                LT_DNS_MATCH_TYPE="trusted_resolver"
            else
                LT_DNS_TRUSTED="false"
                LT_DNS_STATUS="unverified_cgnat"
                LT_DNS_LEAK="true"
                LT_DNS_MATCH_TYPE="unverified_cgnat"
                return 0
            fi
        else
            local _trusted_isp_re="OpenDNS|Cisco|NordVPN|Tefincom|PacketHub|M247|Tzulo|Clouvider|Mullvad|Datacamp|Proton|Surfshark|Private Internet Access|Control D|NextDNS|AdGuard"
            local _prov_isp_pat
            _prov_isp_pat=$(provider_cap "${PROVIDER:-nordvpn}" get_isp_dns_pattern "" | tr -d '\r\n' | sed 's/||*/|/g; s/^[| ]*//; s/[| ]*$//')
            [ -n "$_prov_isp_pat" ] && _trusted_isp_re="${_trusted_isp_re}|${_prov_isp_pat}"
            if echo "$_dns_isp" | grep -qiE "$_trusted_isp_re"; then
                LT_DNS_TRUSTED="true"
                LT_DNS_MATCH_TYPE="trusted_resolver"
            fi
        fi
    fi

    if [ "$LT_DNS_TRUSTED" != "true" ]; then
        LT_DNS_STATUS="leak"
        LT_DNS_LEAK="true"
        LT_DNS_MATCH_TYPE="leak"
    fi
}

run_leak_audit() {
    hr
    echo "    🛡️  AUTOMATED VPN & LEAK AUDIT 🛡️     "
    hr
    echo "Auditing VPN tunnel (${INTERFACE})..."
    echo ""

    local leaks_found=0
    detect_leak_wan_ctx
    check_leak_fw_rules
    local wan_gw="$LT_WAN_GW"
    local wan_pub_ip="$LT_WAN_PUB_IP"

    # 1. VPN Tunnel & Public IPv4
    echo "--- [1] VPN EXIT IP vs. ISP / WAN IP ---"
    local pub_ip=$(get_public_ip)
    local vpn_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        local _ovpn_ep=$(get_active_session_var "ACTIVE_IP" 2>/dev/null)
        [ -z "$_ovpn_ep" ] && _ovpn_ep=$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)
        [ -n "$_ovpn_ep" ] && vpn_ep="$_ovpn_ep"
    fi

    if [ -n "$pub_ip" ]; then
        local geo_org=$(get_ip_field "$pub_ip" "org")
        local geo_loc=$(get_ip_geolocation "$pub_ip")
        local _lt_tun_up=0
        is_tunnel_active && _lt_tun_up=1

        if [ "$_lt_tun_up" -eq 1 ] && { [ -z "$wan_pub_ip" ] || [ "$pub_ip" != "$wan_pub_ip" ]; }; then
            echo "  VPN Exit IP: ${pub_ip}"
        else
            echo "  ISP/WAN IP : ${pub_ip}"
        fi
        wrap_banner_line "${geo_org:-Unknown}" 27 "  ISP / Org  : " "               "
        wrap_banner_line "${geo_loc:-Unknown}" 27 "  Location   : " "               "
        if [ "${#vpn_ep}" -gt 27 ]; then
            echo "  Endpoint   :"
            printf '    %s\n' "$(printf '%s' "$vpn_ep" | cut -c1-38)"
        else
            echo "  Endpoint   : ${vpn_ep:-None}"
        fi
        if [ "$_lt_tun_up" -eq 0 ] || { [ -n "$wan_pub_ip" ] && [ "$pub_ip" = "$wan_pub_ip" ]; }; then
            echo "  [🚨 LEAK] ISP/WAN IPv4 exposed"
            echo "            (not routed via VPN)!"
            leaks_found=$((leaks_found + 1))
        else
            echo "  [✓ PASS] VPN Exit IP active."
        fi
    else
        if ! is_tunnel_active; then
            echo "  [⚠️ WARN] Tunnel DOWN; ISP/WAN IP"
            echo "            sealed or unavailable."
        else
            echo "  ⚠️ Cannot reach VPN Exit IP check."
        fi
    fi
    echo ""

    # 2. DNS Leak Audit
    echo "--- [2] DNS RESOLVER LEAK AUDIT ---"
    local dns_resolvers=""
    
    # Query recursive resolver IP via Akamai whoami
    local akamai_out=$(run_with_timeout 3 nslookup whoami.akamai.net 2>/dev/null)
    local akamai_ip=$(echo "$akamai_out" | awk '/Address[ 0-9]*: / {print $NF}' | tail -n1)

    # Query Provider IP API for DNS verification if supported
    local is_provider_dns=""
    if [ "${PROVIDER:-nordvpn}" = "nordvpn" ]; then
        local nord_helper=$(http_get "https://api.nordvpn.com/v1/helpers/ips" 4)
        is_provider_dns=$(echo "$nord_helper" | grep -o '"nordvpn_dns":true')
    fi

    local configured_dns=$(uci -q get network.${INTERFACE}.dns)
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        if [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
            local _ovpn_dns=$(awk '/^nameserver[[:space:]]+/ {print $2}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')
            [ -n "$_ovpn_dns" ] && configured_dns="$_ovpn_dns"
        fi
    fi
    local disp_t_dns=$(format_dns_for_conf "${configured_dns:-$DNS}")
    wrap_banner_line "${disp_t_dns:-Default}" 28 "  Tunnel DNS: " "              "

    if [ -n "$akamai_ip" ]; then
        echo "  Resolver  : ${akamai_ip}"
        local dns_isp=$(get_ip_field "$akamai_ip" "org")
        wrap_banner_line "${dns_isp:-Unknown}" 28 "  Provider  : " "              "

        local _prov_dns_bool="false"
        [ -n "$is_provider_dns" ] && _prov_dns_bool="true"
        evaluate_dns_trust "$akamai_ip" "$dns_isp" "$geo_org" "$configured_dns" "$wan_pub_ip" "$wan_gw" "$_prov_dns_bool" "$FW_WAN_DNS_BLK" "$DNS"

        if [ "$LT_DNS_TRUSTED" = "true" ]; then
            case "$LT_DNS_MATCH_TYPE" in
                provider)         wrap_banner_line "[✓ PASS] $(title_case "${PROVIDER:-NordVPN}") Private DNS active." 38 "  " "    " ;;
                config)           echo "  [✓ PASS] DNS matches VPN tunnel config." ;;
                trusted_resolver) wrap_banner_line "[✓ PASS] Trusted DNS (${dns_isp})." 38 "  " "    " ;;
            esac
            wrap_banner_line "Resolver: ${dns_isp:-$akamai_ip}" 33 "  [ℹ️] " "       "
        elif [ "$LT_DNS_STATUS" = "unverified_cgnat" ]; then
            wrap_banner_line "Public resolver (${dns_isp:-$akamai_ip}) on Double-NAT/CGNAT without matching tunnel DNS or WAN DNS Guard!" 30 "  [🚨 LEAK] " "     "
            echo "  👉 Fix: Option 4 (DNS) or 5 (Shield)"
            leaks_found=$((leaks_found + 1))
        else
            wrap_banner_line "DNS resolves via untrusted or local WAN resolver (${dns_isp:-$akamai_ip})!" 30 "  [🚨 LEAK] " "     "
            echo "  👉 Fix: Option 4 (DNS) or 5 (Shield)"
            leaks_found=$((leaks_found + 1))
        fi
    else
        echo "  ⚠️ Akamai timeout. Checking resolv..."
        if [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ] && grep -q '^nameserver' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null; then
            local _res_ips
            _res_ips=$(awk '/^nameserver[[:space:]]+/ {print $2}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')
            wrap_banner_line "${_res_ips:-None}" 28 "  Resolvers : " "              "
        elif [ -f /tmp/resolv.conf.auto ]; then
            local _fwd_ips
            _fwd_ips=$(grep '^nameserver' /tmp/resolv.conf.auto 2>/dev/null | awk '{print $2}' | tr '\n' ' ' | sed 's/[[:space:]]*$//')
            wrap_banner_line "${_fwd_ips:-None}" 28 "  Forwarders: " "              "
        fi
        if is_tunnel_active && grep -q '^nameserver' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null; then
            echo "  [✓ PASS] Tunnel DNS active."
        else
            echo "  [⚠️ WARN] DNS unverified / tunnel down."
        fi
    fi
    echo ""

    # 3. IPv6 Leak Audit
    echo "--- [3] IPv6 LEAK AUDIT ---"
    local ipv6_leaking=0
    local ipv6_pub=""
    local ipv6_mode=$(get_ipv6_mode)
    local ipv6_mode_disp=$(get_ipv6_mode_display "$ipv6_mode")
    wrap_banner_line "${ipv6_mode_disp}" 28 "  Policy    : " "              "

    local has_ipv6_route=$(ip -6 route show default 2>/dev/null | grep -v 'unreachable' | head -n1)
    local ipv6_vpn_route=$(ip -6 route show default dev "${INTERFACE}" 2>/dev/null | head -n1)
    [ -z "$ipv6_vpn_route" ] && ipv6_vpn_route=$(ip -6 route show default dev tun_ovpn 2>/dev/null | head -n1)

    if [ -n "$has_ipv6_route" ]; then
        ipv6_pub=$(http_get "https://api6.ipify.org" 3)
        if [ -z "$ipv6_pub" ]; then
            if ping -6 -c 1 -W 2 2606:4700:4700::1111 >/dev/null 2>&1 || { command -v ping6 >/dev/null 2>&1 && ping6 -c 1 -W 2 2606:4700:4700::1111 >/dev/null 2>&1; }; then
                ipv6_pub="Active IPv6 Connection"
            fi
        fi
    fi

    if [ "$ipv6_mode" = "tunnel" ] && [ -n "$ipv6_vpn_route" ]; then
        if [ -n "$ipv6_pub" ]; then
            if [ "${#ipv6_pub}" -gt 28 ]; then
                echo "  IPv6 Addr :"
                printf '    %s\n' "$(printf '%s' "$ipv6_pub" | cut -c1-38)"
            else
                echo "  IPv6 Addr : ${ipv6_pub}"
            fi
            echo "  [✓ PASS] IPv6 encrypted via VPN tunnel."
        else
            echo "  [✓ PASS] IPv6 sealed to VPN tunnel."
        fi
    elif [ -n "$ipv6_pub" ]; then
        echo "  [🚨 CRITICAL LEAK] IPv6 is leaking!"
        if [ "${#ipv6_pub}" -gt 28 ]; then
            echo "  IPv6 Addr :"
            printf '    %s\n' "$(printf '%s' "$ipv6_pub" | cut -c1-38)"
        else
            echo "  IPv6 Addr : ${ipv6_pub}"
        fi
        echo "  Cause: Native IPv6 bypasses VPN!"
        echo "  👉 Fix: Run 'IPv6 Policy' (Opt 1)."
        leaks_found=$((leaks_found + 1))
        ipv6_leaking=1
    else
        echo "  [✓ PASS] IPv6 is Leak-Proof."
    fi
    echo ""

    # 4. Kill Switch Integrity Audit
    echo "--- [4] KILL SWITCH AUDIT ---"
    local ks_status=$(get_killswitch_status)
    local ct_guard="$FW_CT_GUARD"
    if [ "$ks_status" = "1" ]; then
        echo "  Status : 🟢 STRICT ENFORCEMENT"
        echo "  [✓ PASS] LAN-to-WAN blocked if down."
        if [ "$ct_guard" = "1" ]; then
            echo "  [✓ PASS] Conntrack flow guard active."
        else
            echo "  [⚠️ WARN] Conntrack flow guard rule"
            echo "            missing in firewall."
        fi
    else
        echo "  Status : 🔴 PERMISSIVE / OFF"
        echo "  [⚠️ WARN] LAN leaks to WAN if down."
        echo "  👉 Fix: Enable Kill Switch (Opt 3)."
    fi
    echo ""

    # 5. UPnP Port Exposure & Encrypted DNS Hardening Audit
    echo "--- [5] UPnP & DNS SHIELD AUDIT ---"
    local upnp_act=0
    if pidof miniupnpd >/dev/null 2>&1 || [ "$(uci -q get upnpd.config.enabled 2>/dev/null)" = "1" ]; then
        upnp_act=1
    fi
    local dh_st="$FW_DNS_HIJACK"
    local dot_st="$FW_DOT_BLOCK"
    local quic_st="$FW_QUIC_BLOCK"
    local wan_dns_blk="$FW_WAN_DNS_BLK"

    if [ "$upnp_act" = "1" ]; then
        echo "  UPnP/NAT-PMP : ⚠️ ACTIVE (WAN pinholes)"
    else
        echo "  UPnP/NAT-PMP : 🟢 DISABLED (Zero leaks)"
    fi
    echo "  WAN DNS Guard: $([ "$wan_dns_blk" = "1" ] && echo "🟢 SEALED (WAN blocked)" || echo "⚪ Off")"
    echo "  DNS Hijack   : $([ "$dh_st" = "1" ] && echo "🟢 ENFORCED (Port 53)" || echo "⚪ Standard DHCP")"
    echo "  DoT/DoH Block: $([ "$dot_st" = "1" ] && echo "🟢 SHIELDED (Port 853)" || echo "⚪ Off")"
    echo "  QUIC Block   : $([ "$quic_st" = "1" ] && echo "🟢 BLOCKED (UDP 443)" || echo "⚪ Off")"
    hr

    if [ $leaks_found -eq 0 ]; then
        echo "🎉 PASS: NO CRITICAL LEAKS DETECTED!"
    else
        echo "🚨 WARNING: $leaks_found LEAK(S) DETECTED!"
    fi
    hr
}

leak_test_menu() {
    local need_audit=1
    local cache_file="/tmp/wgopilot_leak_audit.$$"
    trap 'rm -f "'"$cache_file"'" 2>/dev/null' EXIT INT TERM HUP
    while true; do
        clear_screen
        if [ "$need_audit" = "1" ] || [ ! -s "$cache_file" ]; then
            run_leak_audit | tee "$cache_file"
            need_audit=0
        else
            cat "$cache_file"
        fi
        echo ""
        echo "Actions:"
        echo "  1) 🌐 Change IPv6 Routing Policy"
        echo "  2) 🔄 Re-run Leak Test Audit"
        echo "  3) 🔒 Toggle Kill Switch Protection"
        echo "  4) 🛡️  DNS Profile"
        echo "  5) 🧱 Toggle DNS Hijack / DoT Shield"
        echo "  6) 🚫 Toggle QUIC Block"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-6, J, 00, ?]: "
        read_choice L_OPT || { rm -f "$cache_file" 2>/dev/null; return 0; }

        case "$L_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "leak_test"
                ;;
            1)
                select_ipv6_policy
                [ $? -eq 99 ] && return 99
                confirm_prompt "Re-run leak audit now?" "y" && need_audit=1
                ;;
            2)
                need_audit=1
                ;;
            3)
                echo ""
                local curr_ks=$(get_killswitch_status)
                local ks_changed=0
                if [ "$curr_ks" = "1" ]; then
                    if confirm_killswitch_off; then
                        set_killswitch_state 0
                        echo "✓ Kill Switch disabled."
                        ks_changed=1
                    else
                        echo "⏩ Cancelled."
                    fi
                else
                    set_killswitch_state 1
                    echo "✓ Kill Switch strictly enabled."
                    ks_changed=1
                fi
                if [ "$ks_changed" = "1" ]; then
                    confirm_prompt "Re-run leak audit now?" "y" && need_audit=1
                fi
                ;;
            4)
                launch_tool settings-dns
                [ $? -eq 99 ] && return 99
                confirm_prompt "Re-run leak audit now?" "y" && need_audit=1
                ;;
            5)
                echo ""
                local cur_dh=$(get_config_value "DNS_HIJACK" "0")
                local cur_dot=$(get_config_value "BLOCK_DOT_DOH" "0")
                local new_sh="1"
                [ "$cur_dh" = "1" ] && [ "$cur_dot" = "1" ] && new_sh="0"
                local _old_sh="OFF"
                if [ "$cur_dh" = "1" ] && [ "$cur_dot" = "1" ]; then
                    _old_sh="ON"
                elif [ "$cur_dh" = "1" ] || [ "$cur_dot" = "1" ]; then
                    _old_sh="PARTIAL"
                fi
                local _dh_out="" _dot_out="" _sh_ok=1
                _dh_out=$(sh "${HELPERS_DIR}/settings_api.sh" --set DNS_HIJACK "$new_sh" 2>/dev/null) || _sh_ok=0
                printf '%s\n' "$_dh_out" | grep -q '"status":"ok"' || _sh_ok=0
                _dot_out=$(sh "${HELPERS_DIR}/settings_api.sh" --set BLOCK_DOT_DOH "$new_sh" 2>/dev/null) || _sh_ok=0
                printf '%s\n' "$_dot_out" | grep -q '"status":"ok"' || _sh_ok=0
                if [ "$_sh_ok" -eq 1 ]; then
                    print_change "DNS Hijack & DoT Shield" "$_old_sh" "$([ "$new_sh" = "1" ] && echo "ON" || echo "OFF")"
                    confirm_prompt "Re-run leak audit now?" "y" && need_audit=1
                else
                    echo "❌ Failed to update DNS/DoT Shield."
                    pause
                fi
                ;;
            6)
                echo ""
                local cur_q=$(get_config_value "BLOCK_QUIC" "0")
                local new_q="1"
                [ "$cur_q" = "1" ] && new_q="0"
                local _q_out="" _q_msg=""
                if _q_out=$(sh "${HELPERS_DIR}/settings_api.sh" --set BLOCK_QUIC "$new_q" 2>/dev/null) && printf '%s\n' "$_q_out" | grep -q '"status":"ok"'; then
                    print_change "QUIC Block (UDP 443)" "$([ "$cur_q" = "1" ] && echo "ON" || echo "OFF")" "$([ "$new_q" = "1" ] && echo "ON" || echo "OFF")"
                    confirm_prompt "Re-run leak audit now?" "y" && need_audit=1
                else
                    _q_msg=$(printf '%s\n' "$_q_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                    printf '%s\n' "❌ ${_q_msg:-Failed to update QUIC Block.}" | fold -s -w 42
                    pause
                fi
                ;;
            [jJ])
                related_tools_menu leak "Leak Test"
                [ $? -eq 99 ] && return 99
                ;;
            00)
                rm -f "$cache_file" 2>/dev/null
                return 99
                ;;
            0|[qQ])
                rm -f "$cache_file" 2>/dev/null
                return 0
                ;;
            *)
                ;;
        esac
    done
}

run_leak_audit_json() {
    local pub_ip=$(get_public_ip 2>/dev/null)
    local vpn_ep=""
    if is_tunnel_active; then
        vpn_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
        if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            local _ovpn_ep=$(get_active_session_var "ACTIVE_IP" 2>/dev/null)
            [ -z "$_ovpn_ep" ] && _ovpn_ep=$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)
            [ -n "$_ovpn_ep" ] && vpn_ep="$_ovpn_ep"
        fi
        if [ -z "$vpn_ep" ] && ip link show tun_ovpn >/dev/null 2>&1; then
            vpn_ep=$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)
            [ -z "$vpn_ep" ] && vpn_ep=$(get_active_session_var "ACTIVE_IP" 2>/dev/null)
            [ -z "$vpn_ep" ] && vpn_ep="tun_ovpn"
        fi
    fi
    local geo_org=$(get_ip_field "$pub_ip" "org" 2>/dev/null)
    local geo_loc=$(get_ip_geolocation "$pub_ip" 2>/dev/null)

    # DNS check
    local akamai_out=$(run_with_timeout 3 nslookup whoami.akamai.net 2>/dev/null)
    local akamai_ip=$(echo "$akamai_out" | awk '/Address[ 0-9]*: / {print $NF}' | tail -n1)
    if [ -z "$akamai_ip" ]; then
        local fb_out=$(run_with_timeout 3 nslookup -type=txt o-o.myaddr.l.google.com ns1.google.com 2>/dev/null)
        akamai_ip=$(echo "$fb_out" | awk -F'"' '/text =/ {print $2}' | tr -d ' ' | tail -n1)
        [ -z "$akamai_ip" ] && akamai_ip=$(echo "$fb_out" | awk '/Address[ 0-9]*: / {print $NF}' | tail -n1)
    fi

    local dns_status="secure"
    local dns_leak=false
    detect_leak_wan_ctx
    local wan_gw="$LT_WAN_GW"
    local wan_pub_ip="$LT_WAN_PUB_IP"

    check_leak_fw_rules
    local dnsmasq_wan_shield=false
    [ "$FW_WAN_DNS_BLK" = "1" ] && dnsmasq_wan_shield=true
    local conntrack_ks_guard=false
    [ "$FW_CT_GUARD" = "1" ] && conntrack_ks_guard=true

    local dns_isp=""
    local is_provider_dns=false
    if [ -z "$akamai_ip" ]; then
        akamai_ip="Unreachable"
        if is_tunnel_active && [ "$dnsmasq_wan_shield" = "true" ] && [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ] && grep -q '^nameserver' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null; then
            dns_status="timeout_shielded"
            dns_leak=false
            dns_isp="DNS Query Timed Out (WAN Guard Sealed)"
        elif ! is_tunnel_active && [ "$(get_killswitch_status 2>/dev/null)" = "1" ]; then
            dns_status="ks_sealed"
            dns_leak=false
            dns_isp="Blocked by Kill Switch (Sealed)"
        else
            dns_status="unreachable"
            dns_leak=false
            dns_isp="DNS Query Timed Out"
        fi
    else
        dns_isp=$(get_ip_field "$akamai_ip" "org" 2>/dev/null)
        local configured_dns=$(uci -q get network.${INTERFACE}.dns)
        if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            if [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
                local _ovpn_dns=$(awk '/^nameserver[[:space:]]+/ {print $2}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | tr '\n' ' ' | sed 's/[[:space:]]*$//')
                [ -n "$_ovpn_dns" ] && configured_dns="$_ovpn_dns"
            fi
        fi
        if [ "${PROVIDER:-nordvpn}" = "nordvpn" ]; then
            local nord_helper=$(http_get "https://api.nordvpn.com/v1/helpers/ips" 4 2>/dev/null)
            if echo "$nord_helper" | grep -q '"nordvpn_dns":true'; then
                is_provider_dns=true
            fi
        fi
        if [ -n "$geo_org" ] && [ "$dns_isp" = "$geo_org" ]; then
            is_provider_dns=true
        fi

        evaluate_dns_trust "$akamai_ip" "$dns_isp" "$geo_org" "$configured_dns" "$wan_pub_ip" "$wan_gw" "$is_provider_dns" "$FW_WAN_DNS_BLK" "$DNS"
        dns_status="$LT_DNS_STATUS"
        dns_leak="$LT_DNS_LEAK"
    fi

    # IPv6 check
    local ipv6_mode=$(get_ipv6_mode 2>/dev/null)
    local ipv6_leaking=false
    local has_ipv6_route=$(ip -6 route show default 2>/dev/null | grep -v 'unreachable' | head -n1)
    if [ -n "$has_ipv6_route" ]; then
        local ipv6_pub=$(http_get "https://api6.ipify.org" 3 2>/dev/null)
        if [ -z "$ipv6_pub" ]; then
            if ping -6 -c 1 -W 2 2606:4700:4700::1111 >/dev/null 2>&1 || { command -v ping6 >/dev/null 2>&1 && ping6 -c 1 -W 2 2606:4700:4700::1111 >/dev/null 2>&1; }; then
                ipv6_pub="active_unnamed_ipv6"
            fi
        fi
        local ipv6_vpn_route=$(ip -6 route show default dev "${INTERFACE}" 2>/dev/null | head -n1)
        [ -z "$ipv6_vpn_route" ] && ip link show tun_ovpn >/dev/null 2>&1 && ipv6_vpn_route=$(ip -6 route show default dev tun_ovpn 2>/dev/null | head -n1)
        if [ -n "$ipv6_pub" ] && [ -z "$ipv6_vpn_route" ]; then
            ipv6_leaking=true
        fi
    fi

    # Kill switch
    local ks_status=$(get_killswitch_status 2>/dev/null)
    local ks_strict=false
    [ "$ks_status" = "1" ] && ks_strict=true

    # UPnP & Encrypted DNS Hardening
    local upnp_active=false
    if pidof miniupnpd >/dev/null 2>&1 || [ "$(uci -q get upnpd.config.enabled 2>/dev/null)" = "1" ]; then
        upnp_active=true
    fi
    local dns_hijack=false
    [ "$FW_DNS_HIJACK" = "1" ] && dns_hijack=true
    local block_dot_doh=false
    [ "$FW_DOT_BLOCK" = "1" ] && block_dot_doh=true
    local block_quic=false
    [ "$FW_QUIC_BLOCK" = "1" ] && block_quic=true

    printf '{"status":"ok","public_ip":"%s","isp":"%s","location":"%s","endpoint":"%s","dns_resolver":"%s","dns_provider":"%s","dns_status":"%s","is_provider_dns":%s,"dns_leak":%s,"ipv6_mode":"%s","ipv6_leak":%s,"kill_switch_strict":%s,"conntrack_ks_guard":%s,"dnsmasq_wan_shield":%s,"upnp_active":%s,"dns_hijack":%s,"block_dot_doh":%s,"block_quic":%s}\n' \
        "$(jesc "${pub_ip:-Unknown}")" \
        "$(jesc "${geo_org:-Unknown}")" \
        "$(jesc "${geo_loc:-Unknown}")" \
        "$(jesc "${vpn_ep:-None}")" \
        "$(jesc "${akamai_ip:-None}")" \
        "$(jesc "${dns_isp:-Unknown}")" \
        "$(jesc "${dns_status:-secure}")" \
        "$is_provider_dns" \
        "$dns_leak" \
        "$(jesc "${ipv6_mode:-block}")" \
        "$ipv6_leaking" \
        "$ks_strict" \
        "$conntrack_ks_guard" \
        "$dnsmasq_wan_shield" \
        "$upnp_active" \
        "$dns_hijack" \
        "$block_dot_doh" \
        "$block_quic"
}

case "$1" in
    --json)
        run_leak_audit_json
        exit 0
        ;;
    --audit|--check)
        run_leak_audit
        exit 0
        ;;
    --fix-ipv6)
        fix_ipv6_leaks
        exit 0
        ;;
    *)
        leak_test_menu
        exit $?
        ;;
esac

