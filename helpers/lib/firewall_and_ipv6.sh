#!/bin/sh
# ==============================================================================
# WGOPilot™ Helper Sub-Library: Firewall (fw4/fw3), Kill Switch, DNS Leak Shield & IPv6 Policy (firewall_and_ipv6.sh)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Sourced automatically by helpers/common.sh
# ==============================================================================

# ==============================================================================
# Router-Origin DNS Leak Shield & Conntrack Leak Guard
# Blocks dnsmasq (uid 453) from sending LAN DNS queries out physical WAN while
# allowing root (uid 0) recovery scripts (autopilot/fetch_api) to reach providers.
# ==============================================================================

apply_dnsmasq_wan_leak_shield() {
    local force_mode="$1"
    local wan_zone=$(detect_wan_firewall_zone)
    local wan_dev=$(detect_wan_dev)
    local dnsmasq_uid=$(awk -F: '$1=="dnsmasq"{print $3}' /etc/passwd 2>/dev/null | head -n1)
    [ -z "$dnsmasq_uid" ] && dnsmasq_uid=453

    local should_block=0
    if [ "$force_mode" = "1" ]; then
        should_block=1
    elif [ "$force_mode" = "0" ]; then
        should_block=0
    else
        if [ "$(get_killswitch_status)" = "1" ] || is_tunnel_active; then
            should_block=1
        fi
    fi

    if [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local out_chain="output_${wan_zone}"
        local cur_out=$(nft -a list chain inet fw4 "$out_chain" 2>/dev/null)
        if [ "$should_block" -eq 1 ] && [ "$2" != "--force" ] && echo "$cur_out" | grep -q 'wgopilot_dnsmasq_wan_guard'; then
            return 0
        fi
        # Remove any existing wgopilot_dnsmasq_wan_guard or legacy skuid rules in output_wan
        local handles=$(echo "$cur_out" | awk -v uid="$dnsmasq_uid" '/wgopilot_dnsmasq_wan_guard/ || ($0 ~ ("skuid " uid) && $0 ~ /dport/) {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $handles; do
            [ -n "$h" ] && nft delete rule inet fw4 "$out_chain" handle "$h" 2>/dev/null
        done
        if [ "$should_block" -eq 1 ]; then
            nft insert rule inet fw4 "$out_chain" meta skuid "$dnsmasq_uid" meta l4proto '{ tcp, udp }' th dport '{ 53, 853 }' counter reject comment "\"wgopilot_dnsmasq_wan_guard\"" 2>/dev/null
        fi
    elif command -v iptables >/dev/null 2>&1 && [ -n "$wan_dev" ]; then
        for proto in udp tcp; do
            for dport in 53 853; do
                iptables -D OUTPUT -o "$wan_dev" -p "$proto" --dport "$dport" -m owner --uid-owner "$dnsmasq_uid" -j REJECT 2>/dev/null
                ip6tables -D OUTPUT -o "$wan_dev" -p "$proto" --dport "$dport" -m owner --uid-owner "$dnsmasq_uid" -j REJECT 2>/dev/null
                if [ "$should_block" -eq 1 ]; then
                    iptables -I OUTPUT 1 -o "$wan_dev" -p "$proto" --dport "$dport" -m owner --uid-owner "$dnsmasq_uid" -j REJECT 2>/dev/null
                    ip6tables -I OUTPUT 1 -o "$wan_dev" -p "$proto" --dport "$dport" -m owner --uid-owner "$dnsmasq_uid" -j REJECT 2>/dev/null
                fi
            done
        done
    fi
}

_has_ipv6_transition_wan() {
    uci -q show network 2>/dev/null | awk '
        /^network\.[^.=]+\.proto=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.proto=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            protos[sec] = val
        }
        /^network\.[^.=]+\.disabled=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.disabled=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            dis[sec] = val
        }
        END {
            found = 0
            for (s in protos) {
                if ((protos[s] == "dslite" || protos[s] == "map" || protos[s] == "464xlat" || protos[s] == "lw4o6") && dis[s] != "1") {
                    found = 1
                    break
                }
            }
            exit !found
        }
    '
}

_get_active_vpn_endpoint_ipv6() {
    local iface="${1:-${INTERFACE:-$(detect_interface)}}"
    local cand_list="" ep="" out=""
    if command -v wg >/dev/null 2>&1; then
        for ep in $(wg show "$iface" endpoints 2>/dev/null | awk '{print $2}'); do
            ep=$(parse_endpoint_host "$ep")
            [ -n "$ep" ] && cand_list="${cand_list} ${ep}"
        done
    fi
    ep=$(get_uci_wg_peer_opt "$iface" "endpoint_host" 2>/dev/null)
    [ -n "$ep" ] && cand_list="${cand_list} $(parse_endpoint_host "$ep")"
    ep=$(uci -q get "network.${iface}.endpoint_host" 2>/dev/null)
    [ -n "$ep" ] && cand_list="${cand_list} $(parse_endpoint_host "$ep")"
    local _ovpn_rcf="${OVPN_RUN_CONF:-/tmp/wgopilot_ovpn_run.ovpn}"
    if [ -s "$_ovpn_rcf" ] && { is_ovpn_active || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ]; }; then
        for ep in $(awk '/^[ \t]*remote[ \t]+/ {print $2}' "$_ovpn_rcf" 2>/dev/null); do
            ep=$(parse_endpoint_host "$ep")
            [ -n "$ep" ] && cand_list="${cand_list} ${ep}"
        done
    fi
    ep=$(parse_endpoint_host "$(get_active_session_var "ACTIVE_IP")")
    [ -n "$ep" ] && cand_list="${cand_list} ${ep}"
    for ep in $cand_list; do
        ep="${ep#[}"
        ep="${ep%]}"
        if is_valid_ipv6 "$ep" && ! printf ' %s ' "$out" | grep -qF " ${ep} "; then
            [ -z "$out" ] && out="$ep" || out="${out} ${ep}"
        fi
    done
    [ -n "$out" ] && printf '%s\n' "$out"
}

_get_ipv6_transition_464xlat_prefixes() {
    uci -q show network 2>/dev/null | awk '
        /^network\.[^.=]+\.proto=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.proto=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            protos[sec] = val
        }
        /^network\.[^.=]+\.disabled=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.disabled=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            dis[sec] = val
        }
        /^network\.[^.=]+\.ip6prefix=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.ip6prefix=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            pfx[sec] = val
        }
        /^network\.[^.=]+\.type=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.type=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            types[sec] = val
        }
        /^network\.[^.=]+\.peeraddr=/ {
            sec = $0; sub(/^network\./, "", sec); sub(/\.peeraddr=.*/, "", sec)
            val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
            peer[sec] = val
        }
        END {
            has_464 = 0
            for (s in protos) {
                if (protos[s] == "464xlat" && dis[s] != "1") {
                    has_464 = 1
                    if (pfx[s] != "") print pfx[s]
                }
                if (protos[s] == "map" && types[s] == "map-t" && dis[s] != "1" && peer[s] != "") {
                    print peer[s]
                }
            }
            if (has_464) print "64:ff9b::/96"
        }
    ' | awk 'NF && !seen[$0]++'
}

_fw_ipt_del_all() {
    local _cmd="$1" _tbl="$2" _ch="$3" _n=0
    shift 3
    if [ -z "$_tbl" ] || [ "$_tbl" = "filter" ]; then
        while [ "$_n" -lt 32 ] && "$_cmd" -D "$_ch" "$@" 2>/dev/null; do
            _n=$((_n + 1))
        done
    else
        while [ "$_n" -lt 32 ] && "$_cmd" -t "$_tbl" -D "$_ch" "$@" 2>/dev/null; do
            _n=$((_n + 1))
        done
    fi
}

_ip6t_out_ins() {
    local ch="$1" state_f="$2" args="$3" _old_f=0
    [ -z "$ch" ] || [ -z "$args" ] && return 0
    command -v ip6tables >/dev/null 2>&1 || return 1
    case "$args" in
        *[!a-zA-Z0-9_.:/\ -]*) return 1 ;;
    esac
    case "$-" in *f*) _old_f=1 ;; esac
    set -f
    # Intentional unquoted word-splitting of validated fixed-flag rule args
    _fw_ipt_del_all ip6tables filter "$ch" $args
    if ip6tables -I "$ch" 1 $args 2>/dev/null; then
        [ "$_old_f" -eq 0 ] && set +f
        if [ -n "$state_f" ]; then
            local _old_u=$(umask)
            umask 077
            printf '%s|%s\n' "$ch" "$args" >> "$state_f" 2>/dev/null
            chmod 600 "$state_f" 2>/dev/null
            umask "$_old_u"
        fi
    else
        [ "$_old_f" -eq 0 ] && set +f
    fi
}

_apply_ipv6_out_transition_rules() {
    local v6_mode="${1:-$(get_ipv6_mode)}"
    local wan_zone=$(detect_wan_firewall_zone)
    local want_guard=0
    if _has_ipv6_transition_wan && { [ "$v6_mode" = "block" ] || [ "$v6_mode" = "tunnel" ]; }; then
        want_guard=1
    fi

    if [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local out_chain="output_${wan_zone}"
        nft list chain inet fw4 "$out_chain" >/dev/null 2>&1 || return 0
        local handles h
        handles=$(nft -a list chain inet fw4 "$out_chain" 2>/dev/null | awk '/wgopilot_v6_out_guard/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $handles; do
            [ -n "$h" ] && nft delete rule inet fw4 "$out_chain" handle "$h" 2>/dev/null
        done
        if [ "$want_guard" -eq 1 ]; then
            local ep_v6_list=$(_get_active_vpn_endpoint_ipv6)
            local xlat_pfxs=$(_get_ipv6_transition_464xlat_prefixes)
            local ep_v6 pfx
            # Insert in reverse order so top-to-bottom evaluation is:
            # 1) ICMPv6 PTB/ND/RS/RA (2, 133, 134, 135, 136), 2) DHCPv6 (UDP 547),
            # 3) IPv4-in-IPv6 transition encap / 464XLAT NAT64 / MAP-T BR, 4) active VPN endpoint IPv6,
            # 5) Reject remaining IPv6 egress.
            nft insert rule inet fw4 "$out_chain" meta nfproto ipv6 counter reject comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            for ep_v6 in $ep_v6_list; do
                nft insert rule inet fw4 "$out_chain" ip6 daddr "$ep_v6" counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            done
            for pfx in $xlat_pfxs; do
                if is_valid_ipv6_cidr "$pfx" || is_valid_ipv6 "$pfx"; then
                    nft insert rule inet fw4 "$out_chain" ip6 daddr "$pfx" counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
                fi
            done
            nft insert rule inet fw4 "$out_chain" ip6 nexthdr 4 counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            nft insert rule inet fw4 "$out_chain" udp sport 547 udp dport 546 counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            nft insert rule inet fw4 "$out_chain" udp dport 547 counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            nft insert rule inet fw4 "$out_chain" icmpv6 type '{ 2, 133, 134, 135, 136 }' counter accept comment "\"wgopilot_v6_out_guard\"" 2>/dev/null
            # Keep dnsmasq WAN DNS leak reject above all allow rules
            apply_dnsmasq_wan_leak_shield "" --force >/dev/null 2>&1 || true
        fi
    elif command -v ip6tables >/dev/null 2>&1; then
        local state_f="${WGOPILOT_TMP_DIR:-/tmp}/wgopilot_v6_out_ip6t.state"
        if [ -s "$state_f" ]; then
            local _sch _sargs _old_f=0
            case "$-" in *f*) _old_f=1 ;; esac
            set -f
            while IFS='|' read -r _sch _sargs || [ -n "$_sch" ]; do
                [ -z "$_sch" ] || [ -z "$_sargs" ] && continue
                case "$_sargs" in *[!a-zA-Z0-9_.:/\ -]*) continue ;; esac
                _fw_ipt_del_all ip6tables filter "$_sch" $_sargs
            done < "$state_f"
            [ "$_old_f" -eq 0 ] && set +f
            rm -f "$state_f" 2>/dev/null
        fi
        local v6_chain="zone_${wan_zone}_output"
        local _oif_devs=""
        if ip6tables -S "$v6_chain" >/dev/null 2>&1; then
            _oif_devs="__NO_OIF__"
        else
            v6_chain="OUTPUT"
            local wan_dev=$(detect_wan_dev)
            local wan_iface=$(detect_wan_iface_name)
            local wan6_iface="${wan_iface}6"
            [ ! "$(uci -q get network.${wan6_iface})" ] && [ -n "$(uci -q get network.wan6)" ] && wan6_iface="wan6"
            local wan6_dev=""
            if command -v ubus >/dev/null 2>&1; then
                wan6_dev=$(ubus call "network.interface.${wan6_iface}" status 2>/dev/null | jsonfilter -e '@.l3_device' 2>/dev/null)
                [ -z "$wan6_dev" ] && wan6_dev=$(ubus call "network.interface.${wan6_iface}" status 2>/dev/null | jsonfilter -e '@.device' 2>/dev/null)
            fi
            [ -z "$wan6_dev" ] && wan6_dev=$(uci -q get "network.${wan6_iface}.device" 2>/dev/null)
            [ -z "$wan6_dev" ] && wan6_dev=$(uci -q get "network.${wan6_iface}.ifname" 2>/dev/null)
            local _d
            for _d in "$wan_dev" "$wan6_dev"; do
                [ -n "$_d" ] && ! printf ' %s ' "$_oif_devs" | grep -qF " ${_d} " && _oif_devs="${_oif_devs:+${_oif_devs} }${_d}"
            done
        fi
        if [ "$want_guard" -eq 1 ] && [ -n "$_oif_devs" ]; then
            local ep_v6_list=$(_get_active_vpn_endpoint_ipv6)
            local xlat_pfxs=$(_get_ipv6_transition_464xlat_prefixes)
            local _d _oif_prefix ep_v6 pfx _t _old_u
            _old_u=$(umask)
            umask 077
            : > "$state_f" 2>/dev/null
            chmod 600 "$state_f" 2>/dev/null
            umask "$_old_u"
            for _d in $_oif_devs; do
                if [ "$_d" = "__NO_OIF__" ]; then
                    _oif_prefix=""
                else
                    _oif_prefix="-o $_d"
                fi
                _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-j REJECT"
                for ep_v6 in $ep_v6_list; do
                    _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-d ${ep_v6}/128 -j ACCEPT"
                done
                for pfx in $xlat_pfxs; do
                    if is_valid_ipv6_cidr "$pfx"; then
                        _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-d ${pfx} -j ACCEPT"
                    elif is_valid_ipv6 "$pfx"; then
                        _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-d ${pfx}/128 -j ACCEPT"
                    fi
                done
                _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-p 4 -j ACCEPT"
                _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-p udp --sport 547 --dport 546 -j ACCEPT"
                _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-p udp --dport 547 -j ACCEPT"
                for _t in 136 135 134 133 2; do
                    _ip6t_out_ins "$v6_chain" "$state_f" "${_oif_prefix:+${_oif_prefix} }-p ipv6-icmp --icmpv6-type ${_t} -j ACCEPT"
                done
            done
        fi
    fi
}

_fw_is_valid_ipv4() {
    if command -v is_valid_ipv4 >/dev/null 2>&1; then
        is_valid_ipv4 "$1"
        return $?
    fi
    case "$1" in
        ''|*[!0-9.]*|.*|*.|*..*) return 1 ;;
    esac
    printf '%s\n' "$1" | awk -F. 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i < 0 || $i > 255) exit 1 }'
}

_fw_is_valid_ipv4_or_cidr() {
    if command -v is_valid_ipv4_or_cidr >/dev/null 2>&1; then
        is_valid_ipv4_or_cidr "$1"
        return $?
    fi
    case "$1" in
        ''|*[!0-9./]*|*/*/*) return 1 ;;
        */*)
            local _ip="${1%/*}" _mask="${1#*/}"
            [ -n "$_mask" ] || return 1
            case "$_mask" in *[!0-9]*) return 1 ;; esac
            [ "$_mask" -ge 0 ] && [ "$_mask" -le 32 ] 2>/dev/null || return 1
            _fw_is_valid_ipv4 "$_ip"
            ;;
        *) _fw_is_valid_ipv4 "$1" ;;
    esac
}

_ks_ipt_cleanup_state() {
    local _st_f="$1" _cmd="$2"
    [ -s "$_st_f" ] || return 0
    command -v "$_cmd" >/dev/null 2>&1 || { rm -f "$_st_f" 2>/dev/null; return 0; }
    local _tbl _ch _args _old_f=0
    case "$-" in *f*) _old_f=1 ;; esac
    set -f
    while IFS='|' read -r _tbl _ch _args || [ -n "$_tbl" ]; do
        [ -z "$_tbl" ] || [ -z "$_ch" ] || [ -z "$_args" ] && continue
        case "$_args" in *[!a-zA-Z0-9_.:/\ !-]*) continue ;; esac
        _fw_ipt_del_all "$_cmd" "$_tbl" "$_ch" $_args
    done < "$_st_f"
    [ "$_old_f" -eq 0 ] && set +f
    rm -f "$_st_f" 2>/dev/null
}

_ks_ipt_ins() {
    local _cmd="$1" _st_f="$2" _tbl="$3" _ch="$4" _args="$5" _old_f=0 _rc=1
    [ -z "$_cmd" ] || [ -z "$_tbl" ] || [ -z "$_ch" ] || [ -z "$_args" ] && return 1
    command -v "$_cmd" >/dev/null 2>&1 || return 1
    case "$_args" in *[!a-zA-Z0-9_.:/\ !-]*) return 1 ;; esac
    case "$-" in *f*) _old_f=1 ;; esac
    set -f
    if [ "$_tbl" = "filter" ]; then
        _fw_ipt_del_all "$_cmd" filter "$_ch" $_args
        "$_cmd" -I "$_ch" 1 $_args 2>/dev/null && _rc=0
    else
        _fw_ipt_del_all "$_cmd" "$_tbl" "$_ch" $_args
        "$_cmd" -t "$_tbl" -I "$_ch" 1 $_args 2>/dev/null && _rc=0
    fi
    [ "$_old_f" -eq 0 ] && set +f
    if [ "$_rc" -eq 0 ] && [ -n "$_st_f" ]; then
        local _old_u
        _old_u=$(umask)
        umask 077
        printf '%s|%s|%s\n' "$_tbl" "$_ch" "$_args" >> "$_st_f" 2>/dev/null
        chmod 600 "$_st_f" 2>/dev/null
        umask "$_old_u"
    fi
    return $_rc
}

apply_ks_conntrack_guard() {
    local force_rebuild="$1"
    local _guard_rc=0
    local lan_dev=$(detect_lan_dev)
    local wan_dev=$(detect_wan_dev)
    local ks_on=""
    if ! ks_on=$(get_killswitch_status); then
        [ "$(get_config_value "KILL_SWITCH" "1")" = "1" ] && ks_on="1" || ks_on="0"
    fi
    local lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null | cut -d'/' -f1)
    _fw_is_valid_ipv4 "$lan_ip" || lan_ip=""
    local bypass_ips=""
    local bypass_devs=""
    local r sip sdev bip _bip
    local lan_zone=$(detect_lan_firewall_zone)
    local dnat_chain="dstnat_${lan_zone:-lan}"
    for r in $(fw_list_sections '^VPN-Bypass'); do
        if [ "$(uci -q get "firewall.${r}.enabled")" != "0" ]; then
            sip=$(uci -q get "firewall.${r}.src_ip" | tr '\t\r\n,' '    ')
            for bip in $(printf '%s\n' $sip | awk 'NF && !seen[$0]++'); do
                _fw_is_valid_ipv4_or_cidr "$bip" || continue
                if ! printf ', %s, ' "$bypass_ips" | grep -qF ", ${bip}, "; then
                    [ -z "$bypass_ips" ] && bypass_ips="$bip" || bypass_ips="${bypass_ips}, ${bip}"
                fi
            done
        fi
    done
    for r in $(fw_list_sections '^VPN-Bypass-Net'); do
        if [ "$(uci -q get "firewall.${r}.enabled")" != "0" ]; then
            sdev=$(uci -q get "firewall.${r}.src_dev")
            [ -z "$sdev" ] && sdev=$(uci -q get "firewall.${r}.device")
            if [ -n "$sdev" ] && ! printf ' %s ' "$bypass_devs" | grep -qF " ${sdev} "; then
                [ -z "$bypass_devs" ] && bypass_devs="$sdev" || bypass_devs="${bypass_devs} ${sdev}"
            fi
        fi
    done
    local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    if [ -s "$_ib_conf" ]; then
        while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
            [ -z "$_ib_dev" ] && continue
            case "$_ib_if" in \#*) continue ;; esac
            if ! printf ' %s ' "$bypass_devs" | grep -qF " ${_ib_dev} "; then
                [ -z "$bypass_devs" ] && bypass_devs="$_ib_dev" || bypass_devs="${bypass_devs} ${_ib_dev}"
            fi
        done < "$_ib_conf"
    fi

    local _v6_m=$(get_ipv6_mode)
    local _v6_tr=0
    _has_ipv6_transition_wan && _v6_tr=1
    local _v6_eps=""
    [ "$_v6_tr" -eq 1 ] && _v6_eps=$(_get_active_vpn_endpoint_ipv6)
    local _dom_c="" _has_dom_byp=0
    _dom_c=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off" 2>/dev/null)
    case "$_dom_c" in
        ""|off|0|false|none) ;;
        *) _has_dom_byp=1 ;;
    esac
    [ -s /tmp/dnsmasq.d/wgopilot_domestic.conf ] && _has_dom_byp=1
    local _ks_sig="${ks_on}|${lan_dev}|${wan_dev}|${lan_ip}|${bypass_ips}|${bypass_devs}|$(get_config_value "SERVER_DOUBLE_HOP" "0")|$(get_config_value "DNS_HIJACK" "0")|${_has_dom_byp}|$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")|$(get_config_value "KILL_SWITCH" "1")|${_v6_tr}|${_v6_m}|${_v6_eps}|$( [ -s "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && echo 1 || echo 0 )|$( uci -q get network.wgserver >/dev/null 2>&1 && echo 1 || echo 0 )|$( [ -d /sys/class/net/tun_ovpnsrv ] && echo 1 || echo 0 )|$( [ -d /sys/class/net/tun_ovpnsrv_tcp ] && echo 1 || echo 0 )|$(cat /tmp/wgopilot_pause_until /tmp/wgopilot_captive.state 2>/dev/null | tr '\n' ',')"
    if [ "$force_rebuild" != "--force" ] && [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local _prev_sig=""
        [ -f /tmp/wgopilot_ks_guard.sig ] && _prev_sig=$(cat /tmp/wgopilot_ks_guard.sig 2>/dev/null)
        local _cur_fwd=$(nft list chain inet fw4 forward 2>/dev/null)
        local _rules_ok=1
        if [ "$ks_on" = "1" ] && { [ -n "$lan_dev" ] || [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; } && [ -n "$wan_dev" ]; then
            local _ks_rej_lines _ks_acc_lines
            _ks_rej_lines=$(printf '%s\n' "$_cur_fwd" | grep 'wgopilot_ks_conntrack_reject')
            _ks_acc_lines=$(printf '%s\n' "$_cur_fwd" | grep 'wgopilot_ks_conntrack_accept' | grep 'mark 0x00000100')
            if [ -z "$_ks_rej_lines" ]; then
                _rules_ok=0
            elif [ "$_v6_m" = "native" ] && ! printf '%s\n' "$_ks_rej_lines" | grep -q 'meta nfproto ipv4'; then
                _rules_ok=0
            elif [ "$_v6_m" != "native" ] && printf '%s\n' "$_ks_rej_lines" | grep -q 'meta nfproto ipv4'; then
                _rules_ok=0
            elif [ "$_v6_m" != "native" ] && [ -n "$_ks_acc_lines" ] && printf '%s\n' "$_ks_acc_lines" | grep -vq 'meta nfproto ipv4'; then
                _rules_ok=0
            fi
        elif [ "$ks_on" != "1" ] && [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ] && [ -n "$wan_dev" ]; then
            if printf '%s\n' "$_cur_fwd" | grep -q 'wgopilot_ks_conntrack_reject'; then
                _rules_ok=0
            elif ! printf '%s\n' "$_cur_fwd" | grep -q 'iifname "wgserver".*wgopilot_ks_conntrack_accept'; then
                _rules_ok=0
            fi
        fi
        if [ "$_rules_ok" = "1" ] && [ -n "$bypass_ips" ]; then
            nft list chain inet fw4 "$dnat_chain" 2>/dev/null | grep -q 'wgopilot_bypass_dns_dnat' || _rules_ok=0
        fi
        if [ "$_rules_ok" = "1" ] && { uci -q get network.wgserver >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; } && { [ -s "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || [ "$_has_dom_byp" = "1" ] || [ "$(get_config_value "DNS_HIJACK" "0")" = "1" ]; }; then
            nft list chain inet fw4 dstnat 2>/dev/null | grep -q 'wgopilot_wgserver_dns_dnat' || _rules_ok=0
        fi
        if [ "$_rules_ok" = "1" ] && [ "$_v6_tr" -eq 1 ] && { [ "$_v6_m" = "block" ] || [ "$_v6_m" = "tunnel" ]; }; then
            nft list chain inet fw4 "output_$(detect_wan_firewall_zone)" 2>/dev/null | grep -q 'wgopilot_v6_out_guard' || _rules_ok=0
        fi
        if [ "$_ks_sig" = "$_prev_sig" ] && [ "$_rules_ok" = "1" ]; then
            if { [ -s "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" ] || [ -s "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" ] || [ -s "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ]; } && [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
                sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
            fi
            return 0
        fi
    fi

    if [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local _nft_ok=1
        local handles=$(nft -a list chain inet fw4 forward 2>/dev/null | awk '/wgopilot_ks_conntrack_guard|wgopilot_ks_conntrack_reject|wgopilot_ks_conntrack_accept/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $handles; do
            [ -n "$h" ] && nft delete rule inet fw4 forward handle "$h" 2>/dev/null
        done
        local dnat_handles=$(nft -a list chain inet fw4 "$dnat_chain" 2>/dev/null | awk '/wgopilot_bypass_dns_dnat/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $dnat_handles; do
            [ -n "$h" ] && nft delete rule inet fw4 "$dnat_chain" handle "$h" 2>/dev/null
        done
        local wgs_dnat_handles=$(nft -a list chain inet fw4 dstnat 2>/dev/null | awk '/wgopilot_wgserver_dns_dnat/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $wgs_dnat_handles; do
            [ -n "$h" ] && nft delete rule inet fw4 dstnat handle "$h" 2>/dev/null
        done
        if [ -n "$bypass_ips" ]; then
            # Ensure bypassed LAN devices can always resolve DNS via WAN (Table 100) even when VPN is down or DNS_HIJACK is ON, without hijacking local .lan queries to the router's own LAN IP
            for _bip in $(printf '%s' "$bypass_ips" | tr ',' ' '); do
                _fw_is_valid_ipv4_or_cidr "$_bip" || continue
                nft insert rule inet fw4 "$dnat_chain" ip saddr "$_bip" ${lan_ip:+ip daddr != $lan_ip} meta l4proto '{ tcp, udp }' th dport 53 counter dnat ip to 1.1.1.1:53 comment "\"wgopilot_bypass_dns_dnat\"" 2>/dev/null || _nft_ok=0
            done
        fi
        if { uci -q get network.wgserver >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; } && { [ -s "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || [ "$_has_dom_byp" = "1" ] || [ "$(get_config_value "DNS_HIJACK" "0")" = "1" ]; }; then
            # Ensure inbound wgserver and OpenVPN travel server peers querying external DNS (1.1.1.1/8.8.8.8) hit local dnsmasq so Domain Bypass nftsets populate
            for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
                nft insert rule inet fw4 dstnat iifname "$_in_if" meta l4proto '{ tcp, udp }' th dport 53 counter redirect to :53 comment "\"wgopilot_wgserver_dns_dnat\"" 2>/dev/null || _nft_ok=0
            done
        fi
        local _ks_nfproto="" _ks_acc_nfproto=""
        [ "$_v6_m" = "native" ] && _ks_nfproto="meta nfproto ipv4 "
        [ "$_v6_m" != "native" ] && _ks_acc_nfproto="meta nfproto ipv4 "
        if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ] && [ -n "$wan_dev" ]; then
            for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
                if [ "$ks_on" = "1" ]; then
                    nft insert rule inet fw4 forward iifname "$_in_if" oifname "$wan_dev" ${_ks_nfproto}meta mark != 0x00000100 ct mark != 0x00000100 counter reject comment "\"wgopilot_ks_conntrack_reject\"" 2>/dev/null || _nft_ok=0
                    nft insert rule inet fw4 forward ${_ks_acc_nfproto}iifname "$_in_if" oifname "$wan_dev" meta mark 0x00000100 accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                    nft insert rule inet fw4 forward ${_ks_acc_nfproto}iifname "$_in_if" oifname "$wan_dev" ct mark 0x00000100 accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                    if [ -n "$bypass_ips" ]; then
                        for _bip in $(printf '%s' "$bypass_ips" | tr ',' ' '); do
                            _fw_is_valid_ipv4_or_cidr "$_bip" || continue
                            nft insert rule inet fw4 forward iifname "$_in_if" oifname "$wan_dev" ip saddr "$_bip" accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                        done
                    fi
                else
                    nft insert rule inet fw4 forward ${_ks_acc_nfproto}iifname "$_in_if" oifname "$wan_dev" accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                fi
            done
        fi
        if [ "$ks_on" = "1" ] && [ -n "$lan_dev" ] && [ -n "$wan_dev" ]; then
            # Strict Kill Switch conntrack guard: reject established or un-marked LAN->WAN flows unless ct/meta mark 0x100 (domain bypass) is set;
            # insert order pushes reject below the bypass/0x100 accept rules added immediately afterward.
            nft insert rule inet fw4 forward iifname "$lan_dev" oifname "$wan_dev" ${_ks_nfproto}meta mark != 0x00000100 ct mark != 0x00000100 counter reject comment "\"wgopilot_ks_conntrack_reject\"" 2>/dev/null || _nft_ok=0
            nft insert rule inet fw4 forward ${_ks_acc_nfproto}iifname "$lan_dev" oifname "$wan_dev" meta mark 0x00000100 accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
            nft insert rule inet fw4 forward ${_ks_acc_nfproto}iifname "$lan_dev" oifname "$wan_dev" ct mark 0x00000100 accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
            if [ -n "$bypass_ips" ]; then
                for _bip in $(printf '%s' "$bypass_ips" | tr ',' ' '); do
                    _fw_is_valid_ipv4_or_cidr "$_bip" || continue
                    nft insert rule inet fw4 forward iifname "$lan_dev" oifname "$wan_dev" ip saddr "$_bip" accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                done
            fi
            if [ -n "$bypass_devs" ]; then
                for bd in $bypass_devs; do
                    case "$bd" in ''|*[!a-zA-Z0-9_.:-]*) continue ;; esac
                    nft insert rule inet fw4 forward iifname "$bd" oifname "$wan_dev" accept comment "\"wgopilot_ks_conntrack_accept\"" 2>/dev/null || _nft_ok=0
                done
            fi
        fi
        if [ "$_nft_ok" -eq 1 ]; then
            printf '%s\n' "$_ks_sig" > /tmp/wgopilot_ks_guard.sig 2>/dev/null
        else
            rm -f /tmp/wgopilot_ks_guard.sig 2>/dev/null
            _guard_rc=1
        fi
    elif command -v iptables >/dev/null 2>&1 && [ -n "$lan_dev" ] && [ -n "$wan_dev" ]; then
        local _ks_ipt_state="${WGOPILOT_TMP_DIR:-/tmp}/wgopilot_ks_ipt.state"
        local _ks_ip6t_state="${WGOPILOT_TMP_DIR:-/tmp}/wgopilot_ks_ip6t.state"
        _ks_ipt_cleanup_state "$_ks_ipt_state" "iptables"
        _ks_ipt_cleanup_state "$_ks_ip6t_state" "ip6tables"
        iptables -D FORWARD -i "$lan_dev" -o "$wan_dev" -m mark ! --mark 0x100 -j REJECT 2>/dev/null
        iptables -D FORWARD -i "$lan_dev" -o "$wan_dev" -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT 2>/dev/null
        ip6tables -D FORWARD -i "$lan_dev" -o "$wan_dev" -m mark ! --mark 0x100 -j REJECT 2>/dev/null
        ip6tables -D FORWARD -i "$lan_dev" -o "$wan_dev" -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT 2>/dev/null
        for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
            iptables -D FORWARD -i "$_in_if" -o "$wan_dev" -j ACCEPT 2>/dev/null
            iptables -D FORWARD -i "$_in_if" -o "$wan_dev" -j REJECT 2>/dev/null
            iptables -D FORWARD -i "$_in_if" -o "$wan_dev" -m mark ! --mark 0x100 -j REJECT 2>/dev/null
            iptables -D FORWARD -i "$_in_if" -o "$wan_dev" -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT 2>/dev/null
            ip6tables -D FORWARD -i "$_in_if" -o "$wan_dev" -j ACCEPT 2>/dev/null
            ip6tables -D FORWARD -i "$_in_if" -o "$wan_dev" -j REJECT 2>/dev/null
            ip6tables -D FORWARD -i "$_in_if" -o "$wan_dev" -m mark ! --mark 0x100 -j REJECT 2>/dev/null
            ip6tables -D FORWARD -i "$_in_if" -o "$wan_dev" -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT 2>/dev/null
            iptables -t nat -D PREROUTING -i "$_in_if" -p udp --dport 53 -j REDIRECT --to-ports 53 2>/dev/null
            iptables -t nat -D PREROUTING -i "$_in_if" -p tcp --dport 53 -j REDIRECT --to-ports 53 2>/dev/null
        done
        for r in $(fw_list_sections '^VPN-Bypass-Net'); do
            sdev=$(uci -q get "firewall.${r}.src_dev")
            [ -z "$sdev" ] && sdev=$(uci -q get "firewall.${r}.device")
            if [ -n "$sdev" ]; then
                _fw_ipt_del_all iptables filter FORWARD -i "$sdev" -o "$wan_dev" -j ACCEPT
            fi
        done
        if [ -n "$bypass_devs" ]; then
            for bd in $bypass_devs; do
                case "$bd" in ''|*[!a-zA-Z0-9_.:-]*) continue ;; esac
                _fw_ipt_del_all iptables filter FORWARD -i "$bd" -o "$wan_dev" -j ACCEPT
            done
        fi
        if { uci -q get network.wgserver >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; } && { [ -s "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || [ "$_has_dom_byp" = "1" ] || [ "$(get_config_value "DNS_HIJACK" "0")" = "1" ]; }; then
            for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
                _ks_ipt_ins "iptables" "$_ks_ipt_state" "nat" "PREROUTING" "-i $_in_if -p udp --dport 53 -j REDIRECT --to-ports 53"
                _ks_ipt_ins "iptables" "$_ks_ipt_state" "nat" "PREROUTING" "-i $_in_if -p tcp --dport 53 -j REDIRECT --to-ports 53"
            done
        fi
        for r in $(fw_list_sections '^VPN-Bypass'); do
            sip=$(uci -q get "firewall.${r}.src_ip")
            for bip in $(printf '%s' "$sip" | tr ', ' '\n\n' | awk 'NF && !seen[$0]++'); do
                _fw_ipt_del_all iptables filter FORWARD -i "$lan_dev" -o "$wan_dev" -s "$bip" -j ACCEPT
                for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
                    _fw_ipt_del_all iptables filter FORWARD -i "$_in_if" -o "$wan_dev" -s "$bip" -j ACCEPT
                done
                iptables -t nat -D PREROUTING -i "$lan_dev" -s "$bip" -p udp --dport 53 -j DNAT --to-destination 1.1.1.1:53 2>/dev/null
                iptables -t nat -D PREROUTING -i "$lan_dev" -s "$bip" -p tcp --dport 53 -j DNAT --to-destination 1.1.1.1:53 2>/dev/null
                [ -n "$lan_ip" ] && iptables -t nat -D PREROUTING -i "$lan_dev" -s "$bip" ! -d "$lan_ip" -p udp --dport 53 -j DNAT --to-destination 1.1.1.1:53 2>/dev/null
                [ -n "$lan_ip" ] && iptables -t nat -D PREROUTING -i "$lan_dev" -s "$bip" ! -d "$lan_ip" -p tcp --dport 53 -j DNAT --to-destination 1.1.1.1:53 2>/dev/null
                if [ "$(uci -q get "firewall.${r}.enabled")" != "0" ]; then
                    _ks_ipt_ins "iptables" "$_ks_ipt_state" "nat" "PREROUTING" "-i $lan_dev -s $bip ${lan_ip:+! -d $lan_ip }-p udp --dport 53 -j DNAT --to-destination 1.1.1.1:53"
                    _ks_ipt_ins "iptables" "$_ks_ipt_state" "nat" "PREROUTING" "-i $lan_dev -s $bip ${lan_ip:+! -d $lan_ip }-p tcp --dport 53 -j DNAT --to-destination 1.1.1.1:53"
                fi
            done
        done
        if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; then
            for _in_if in wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
                if [ "$ks_on" = "1" ]; then
                    _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $_in_if -o $wan_dev -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT"
                    [ "$_v6_m" != "native" ] && _ks_ipt_ins "ip6tables" "$_ks_ip6t_state" "filter" "FORWARD" "-i $_in_if -o $wan_dev -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT"
                    for bip in $(printf '%s' "$bypass_ips" | tr ', ' '\n\n' | awk 'NF && !seen[$0]++'); do
                        _fw_is_valid_ipv4_or_cidr "$bip" || continue
                        _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $_in_if -o $wan_dev -s $bip -j ACCEPT"
                    done
                else
                    _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $_in_if -o $wan_dev -j ACCEPT"
                    [ "$_v6_m" = "native" ] && _ks_ipt_ins "ip6tables" "$_ks_ip6t_state" "filter" "FORWARD" "-i $_in_if -o $wan_dev -j ACCEPT"
                fi
            done
        fi
        if [ "$ks_on" = "1" ]; then
            _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $lan_dev -o $wan_dev -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT"
            [ "$_v6_m" != "native" ] && _ks_ipt_ins "ip6tables" "$_ks_ip6t_state" "filter" "FORWARD" "-i $lan_dev -o $wan_dev -m mark ! --mark 0x100 -m connmark ! --mark 0x100 -j REJECT"
            for bip in $(printf '%s' "$bypass_ips" | tr ', ' '\n\n' | awk 'NF && !seen[$0]++'); do
                _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $lan_dev -o $wan_dev -s $bip -j ACCEPT"
            done
            if [ -n "$bypass_devs" ]; then
                for bd in $bypass_devs; do
                    _ks_ipt_ins "iptables" "$_ks_ipt_state" "filter" "FORWARD" "-i $bd -o $wan_dev -j ACCEPT"
                done
            fi
        fi
    fi
    _apply_ipv6_out_transition_rules "$_v6_m" >/dev/null 2>&1 || true
    # Ensure per-device block/vpn_only drop rules always sit above 0x100 accept rules in forward chain (fw4 & fw3)
    if { [ -s "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" ] || [ -s "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" ] || [ -s "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ]; } && [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
    fi
    return "$_guard_rc"
}

flush_wan_conntrack() {
    apply_ks_conntrack_guard >/dev/null 2>&1
    if command -v conntrack >/dev/null 2>&1; then
        local w_iface=$(detect_wan_iface_name)
        local wan_ip=$(uci -q get "network.${w_iface}.ipaddr" 2>/dev/null)
        [ -z "$wan_ip" ] && command -v ubus >/dev/null 2>&1 && wan_ip=$(ubus call "network.interface.${w_iface}" status 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
        wan_ip="${wan_ip%%/*}"
        if [ -n "$wan_ip" ]; then
            # Flush only masqueraded (SNAT'd) outbound WAN flows (--reply-dst wan_ip) so local
            # Web Cockpit HTTP keep-alive sockets (br-lan / wgserver) and inbound wgserver sessions never stall.
            conntrack -D -q "$wan_ip" >/dev/null 2>&1 || true
        fi
    fi
    ip route flush cache 2>/dev/null || true
    ip -6 route flush cache 2>/dev/null || true
}

# ==============================================================================
# Kill Switch Management (Default: STRICT / ON)
# ==============================================================================

get_killswitch_status() {
    local lan_zone=$(detect_lan_firewall_zone)
    local wan_zone=$(detect_wan_firewall_zone)
    local fw_show=""
    if ! fw_show=$(uci -q show firewall 2>/dev/null) || [ -z "$fw_show" ]; then
        echo "0"
        return 1
    fi
    local lan_wan_enabled
    # Evaluate ONLY 'forwarding' sections. Each section header resets the parser
    # state; otherwise src/dest of later 'rule' sections (e.g. VPN-Bypass-* or
    # wgopilot-block-ipv6, both lan->wan) leak into the last forwarding and the
    # kill switch is falsely reported as OFF.
    lan_wan_enabled=$(printf '%s\n' "$fw_show" | awk -v lz="$lan_zone" -v wz="$wan_zone" '
        function flush() {
            if (type == "forwarding" && src == lz && dest == wz && fam != "ipv6" && sec != "wgopilot_ipv6_native_fwd" && en != "0") found = 1
        }
        /^firewall\.[^.=]+=[A-Za-z_]+$/ {
            flush()
            seen_sec = 1
            sec = $0; sub(/^firewall\./, "", sec); sub(/=.*$/, "", sec)
            type = $0; sub(/^[^=]+=/, "", type)
            src = ""; dest = ""; fam = ""; en = "1"
            next
        }
        /^firewall\.[^.=]+\.src=/ {
            v=$0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, "", v); src=v
        }
        /^firewall\.[^.=]+\.dest=/ {
            v=$0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, "", v); dest=v
        }
        /^firewall\.[^.=]+\.family=/ {
            v=$0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, "", v); fam=v
        }
        /^firewall\.[^.=]+\.enabled=/ {
            v=$0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, "", v); en=v
        }
        END {
            flush()
            if (!seen_sec) { print "ERR"; exit }
            print (found ? 1 : 0)
        }
    ')
    if [ "$lan_wan_enabled" = "ERR" ]; then
        echo "0"
        return 1
    fi

    # 1 = STRICT (Blocked), 0 = OFF (Permissive fallback to WAN)
    if [ "$lan_wan_enabled" = "1" ]; then
        echo "0"
    else
        echo "1"
    fi
}

commit_firewall() {
    local _hook_ran_during_reload=0
    if [ -f "/usr/share/wgopilot/helpers/fw_reload_hook.sh" ] && { [ "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" != "/usr/share/wgopilot/helpers/fw_reload_hook.sh" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.fw4_compatible 2>/dev/null)" != "1" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.reload 2>/dev/null)" != "1" ]; }; then
        uci set firewall.wgopilot_fw_hook="include"
        uci set firewall.wgopilot_fw_hook.type="script"
        uci set firewall.wgopilot_fw_hook.path="/usr/share/wgopilot/helpers/fw_reload_hook.sh"
        uci set firewall.wgopilot_fw_hook.fw4_compatible="1"
        uci set firewall.wgopilot_fw_hook.reload="1"
    fi
    if [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
        sh "${HELPERS_DIR}/domain_bypass.sh" --save-cache >/dev/null 2>&1 || true
    fi
    if [ -n "$(uci -q changes firewall 2>/dev/null)" ]; then
        local _pre_fwh_seq="" _post_fwh_seq=""
        _pre_fwh_seq=$(cat /tmp/wgopilot_fwhook.seq 2>/dev/null | tr -dc '0-9')
        if ! uci commit firewall; then
            return 1
        fi
        /etc/init.d/firewall reload >/dev/null 2>&1 || /etc/init.d/firewall restart >/dev/null 2>&1
        _post_fwh_seq=$(cat /tmp/wgopilot_fwhook.seq 2>/dev/null | tr -dc '0-9')
        [ -n "$_post_fwh_seq" ] && [ "$_post_fwh_seq" != "$_pre_fwh_seq" ] && _hook_ran_during_reload=1
    fi
    if [ "$_hook_ran_during_reload" -eq 0 ]; then
        apply_dnsmasq_wan_leak_shield "" --force >/dev/null 2>&1
        apply_ks_conntrack_guard --force >/dev/null 2>&1
        if [ -f "/usr/share/wgopilot/helpers/fw_reload_hook.sh" ]; then
            sh "/usr/share/wgopilot/helpers/fw_reload_hook.sh" >/dev/null 2>&1
        fi
    fi
    return 0
}

# ------------------------------------------------------------------------------
# UCI firewall section helpers (anonymous-section safe)
#
# `uci show` prints   firewall.@rule[5].name='VPN-Bypass-X'
# It does NOT print "option name ..." (that is `uci export` syntax), so greps for
# 'option name' against `uci show` never match. Also, anonymous section indexes
# (@rule[5], @rule[6]) shift after every delete, so deleting a pre-computed list
# in a loop removes the wrong rules. These helpers fix both problems.
# ------------------------------------------------------------------------------

# Print section ids whose 'name' matches ERE $1 (and does not match ERE $2, if given)
fw_list_sections() {
    uci -q show firewall 2>/dev/null \
        | sed -n "s/^firewall\.\([^.=]*\)\.name='\(.*\)'\$/\1|\2/p" \
        | awk -F'|' -v inc="$1" -v exc="$2" '$2 ~ inc && (exc == "" || $2 !~ exc) { print $1 }'
}

# Delete every matching section, re-querying after each delete. Prints the count.
fw_delete_sections() {
    local n=0 s
    while :; do
        s=$(fw_list_sections "$1" "$2" | head -n1)
        [ -z "$s" ] && break
        uci -q delete "firewall.$s" || break
        n=$((n + 1))
        [ "$n" -ge 500 ] && break
    done
    echo "$n"
}

# Delete firewall sections of type $1 (zone, forwarding, rule, redirect...) whose
# option $2 equals $3. Re-queries after every delete. Prints the count removed.
fw_delete_type_where() {
    local type="$1" opt="$2" val="$3" n=0 s hit
    while :; do
        hit=""
        for s in $(uci -q show firewall 2>/dev/null | sed -n "s/^firewall\.\([^.=]*\)=${type}\$/\1/p"); do
            if [ "$(uci -q get "firewall.$s.$opt")" = "$val" ]; then
                hit="$s"
                break
            fi
        done
        [ -z "$hit" ] && break
        uci -q delete "firewall.$hit" || break
        n=$((n + 1))
        [ "$n" -ge 200 ] && break
    done
    echo "$n"
}

# Delete every anonymous/named network section of type $1 (e.g. wireguard_wgserver).
net_delete_type() {
    local type="$1" n=0 s
    while :; do
        s=$(uci -q show network 2>/dev/null | sed -n "s/^network\.\([^.=]*\)=${type}\$/\1/p" | head -n1)
        [ -z "$s" ] && break
        uci -q delete "network.$s" || break
        n=$((n + 1))
        [ "$n" -ge 200 ] && break
    done
    echo "$n"
}

# Delete matching sections whose option $1 equals $2. Name filter: ERE $3 / exclude $4.
fw_delete_where() {
    local opt="$1" val="$2" inc="${3:-.}" exc="$4" n=0 s hit
    while :; do
        hit=""
        for s in $(fw_list_sections "$inc" "$exc"); do
            if [ "$(uci -q get "firewall.$s.$opt")" = "$val" ]; then
                hit="$s"
                break
            fi
        done
        [ -z "$hit" ] && break
        uci -q delete "firewall.$hit" || break
        n=$((n + 1))
        [ "$n" -ge 200 ] && break
    done
    echo "$n"
}

set_killswitch_state() {
    local target_state="$1" # 1 = ON/Strict, 0 = OFF/Permissive
    local skip_conf="$2"    # 1 = Temporary (don't overwrite /etc/wgopilot.conf)
    case "$target_state" in
        0|off|false) target_state="0" ;;
        *) target_state="1" ;;
    esac

    # Smart Flash Guard: Skip UCI commit & firewall reload if already in target state
    local curr_state=""
    if curr_state=$(get_killswitch_status) && [ "$curr_state" = "$target_state" ]; then
        if [ "$skip_conf" != "1" ]; then
            set_config_value "KILL_SWITCH" "$target_state"
        fi
        if [ "$target_state" = "1" ]; then
            enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
        elif ! is_tunnel_active; then
            enforce_no_isp_peerdns 0 >/dev/null 2>&1 || true
        fi
        apply_dnsmasq_wan_leak_shield >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
        return 0
    fi

    local fw_show=""
    if ! fw_show=$(uci -q show firewall 2>/dev/null) || [ -z "$fw_show" ]; then
        return 1
    fi

    local lan_zone=$(detect_lan_firewall_zone)
    local wan_zone=$(detect_wan_firewall_zone)
    local found_lan_wan=0
    local src dest fam fwd
    for fwd in $(printf '%s\n' "$fw_show" | sed -n 's/^firewall\.\([^.=]*\)=forwarding$/\1/p'); do
        [ "$fwd" = "wgopilot_ipv6_native_fwd" ] && continue
        src=$(uci -q get firewall.${fwd}.src)
        dest=$(uci -q get firewall.${fwd}.dest)
        fam=$(uci -q get firewall.${fwd}.family)
        [ "$fam" = "ipv6" ] && continue
        if [ "$src" = "$lan_zone" ] && [ "$dest" = "$wan_zone" ]; then
            found_lan_wan=1
            if [ "$target_state" = "1" ]; then
                uci set firewall.${fwd}.enabled='0'
            else
                uci set firewall.${fwd}.enabled='1'
            fi
        fi
    done

    if [ $found_lan_wan -eq 0 ]; then
        local fwd_ks=""
        fwd_ks=$(uci add firewall forwarding 2>/dev/null) || return 1
        [ -z "$fwd_ks" ] && return 1
        uci set firewall.${fwd_ks}.src="$lan_zone"
        uci set firewall.${fwd_ks}.dest="$wan_zone"
        if [ "$target_state" = "1" ]; then
            uci set firewall.${fwd_ks}.enabled='0'
        else
            uci set firewall.${fwd_ks}.enabled='1'
        fi
    fi

    if ! commit_firewall; then
        return 1
    fi
    if [ "$target_state" = "1" ]; then
        enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
        flush_wan_conntrack >/dev/null 2>&1
    elif ! is_tunnel_active; then
        enforce_no_isp_peerdns 0 >/dev/null 2>&1 || true
    fi
    if [ "$skip_conf" != "1" ]; then
        set_config_value "KILL_SWITCH" "$target_state"
    fi
}

detect_vpn_firewall_zone() {
    local iface="${1:-$(detect_interface)}"
    # 1. Search for dedicated wgopilot zone
    for z in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        local zname=$(uci -q get firewall.${z}.name)
        if [ "$zname" = "wgopilot" ]; then
            echo "$zname"
            return 0
        fi
    done
    # 2. Search for zone containing our interface
    for z in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        local zname=$(uci -q get firewall.${z}.name)
        local znet=$(uci -q get firewall.${z}.network)
        if echo " $znet " | grep -q " ${iface} "; then
            echo "${zname:-$z}"
            return 0
        fi
    done
    # 3. Fallback to generic vpn zone if present
    for z in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        local zname=$(uci -q get firewall.${z}.name)
        if [ "$zname" = "vpn" ]; then
            echo "vpn"
            return 0
        fi
    done
    echo "wgopilot"
    return 1
}

detect_vpn_firewall_zone_section() {
    local iface="${1:-${INTERFACE:-$(detect_interface)}}"
    local zname=$(detect_vpn_firewall_zone "$iface")
    local z
    for z in $(uci -q show firewall 2>/dev/null | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        if [ "$(uci -q get firewall.${z}.name)" = "$zname" ]; then
            echo "$z"
            return 0
        fi
    done
    for z in $(uci -q show firewall 2>/dev/null | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        if echo " $(uci -q get firewall.${z}.network) " | grep -q " ${iface} "; then
            echo "$z"
            return 0
        fi
    done
    echo "wgopilot"
    return 1
}

apply_ttl_spoof_rule() {
    local ttl_val=$(get_config_value "TTL_SPOOF" "0" | tr -dc '0-9')
    ttl_val=${ttl_val:-0}
    local iface="${INTERFACE:-$(detect_interface)}"
    local wan_dev=$(detect_wan_dev 2>/dev/null)
    local dev_set="" _td="" _seen_devs=" "
    for _td in "$wan_dev" "$iface" "tun_ovpn"; do
        [ -z "$_td" ] && continue
        case "$_seen_devs" in
            *" ${_td} "*) continue ;;
        esac
        _seen_devs="${_seen_devs}${_td} "
        [ -n "$dev_set" ] && dev_set="${dev_set}, \"${_td}\"" || dev_set="\"${_td}\""
    done

    local nft_file="${PATH_NFT_TTL:-/etc/nftables.d/91-wgopilot-ttl.nft}"
    local ram_nft="/tmp/91-wgopilot-ttl.nft.ram.$$"
    if [ "$(detect_fw_engine)" = "fw4" ] || { [ -d /etc/nftables.d ] && ! command -v iptables >/dev/null 2>&1; }; then
        if [ "$ttl_val" -gt 0 ] && [ "$ttl_val" -le 255 ]; then
            if [ -z "$dev_set" ]; then
                rm -f "$ram_nft" 2>/dev/null
                return 0
            fi
            mkdir -p /etc/nftables.d 2>/dev/null
            # Normalize egress TTL/hop-limit across WAN and tunnel interfaces in postrouting mangle
            cat << EOF > "$ram_nft"
chain wgopilot_ttl_spoof {
    type filter hook postrouting priority mangle; policy accept;
    meta nfproto ipv4 oifname { ${dev_set} } ip ttl set ${ttl_val}
    meta nfproto ipv6 oifname { ${dev_set} } ip6 hoplimit set ${ttl_val}
}
EOF
            if [ ! -f "$nft_file" ] || ! cmp -s "$ram_nft" "$nft_file" 2>/dev/null; then
                local tmp_nft="$(dirname "$nft_file")/.91-wgopilot-ttl.nft.tmp.$$"
                if cp -f "$ram_nft" "$tmp_nft" 2>/dev/null && mv -f "$tmp_nft" "$nft_file" 2>/dev/null; then
                    [ "${WGOPILOT_IN_FWHOOK:-0}" != "1" ] && commit_firewall >/dev/null 2>&1 || true
                else
                    rm -f "$tmp_nft" 2>/dev/null
                fi
            fi
            if command -v nft >/dev/null 2>&1 && nft list table inet fw4 >/dev/null 2>&1; then
                if nft list chain inet fw4 wgopilot_ttl_spoof >/dev/null 2>&1; then
                    nft flush chain inet fw4 wgopilot_ttl_spoof 2>/dev/null || true
                    nft delete chain inet fw4 wgopilot_ttl_spoof 2>/dev/null || true
                fi
                nft add chain inet fw4 wgopilot_ttl_spoof '{ type filter hook postrouting priority mangle; policy accept; }' 2>/dev/null || true
                nft add rule inet fw4 wgopilot_ttl_spoof meta nfproto ipv4 oifname "{ ${dev_set} }" ip ttl set "$ttl_val" 2>/dev/null || true
                nft add rule inet fw4 wgopilot_ttl_spoof meta nfproto ipv6 oifname "{ ${dev_set} }" ip6 hoplimit set "$ttl_val" 2>/dev/null || true
            fi
            rm -f "$ram_nft" 2>/dev/null
        elif [ -f "$nft_file" ]; then
            rm -f "$nft_file" 2>/dev/null
            if command -v nft >/dev/null 2>&1 && nft list chain inet fw4 wgopilot_ttl_spoof >/dev/null 2>&1; then
                nft flush chain inet fw4 wgopilot_ttl_spoof 2>/dev/null || true
                nft delete chain inet fw4 wgopilot_ttl_spoof 2>/dev/null || true
            fi
            [ "${WGOPILOT_IN_FWHOOK:-0}" != "1" ] && commit_firewall >/dev/null 2>&1 || true
        fi
    elif command -v iptables >/dev/null 2>&1; then
        rm -f "$nft_file" 2>/dev/null
        # Delete existing TTL mangle rules safely without eval by parsing -o / --ttl-set fields
        local _ttl_row _ttl_o _ttl_v _ttl_ln _ttl_guard=0
        iptables -t mangle -S POSTROUTING 2>/dev/null | awk '
            / -j TTL --ttl-set / {
                o=""; t=""
                for (i=1; i<NF; i++) {
                    if ($i == "-o") o = $(i+1)
                    if ($i == "--ttl-set") t = $(i+1)
                }
                if (t ~ /^[0-9]+$/ && (o == "" || o ~ /^[a-zA-Z0-9_.:-]+$/)) {
                    print (o != "" ? o : "__NONE__") "|" t
                }
            }
        ' | while IFS='|' read -r _ttl_o _ttl_v || [ -n "$_ttl_o" ]; do
            [ -z "$_ttl_v" ] && continue
            if [ "$_ttl_o" = "__NONE__" ]; then
                iptables -t mangle -D POSTROUTING -j TTL --ttl-set "$_ttl_v" 2>/dev/null || true
            else
                iptables -t mangle -D POSTROUTING -o "$_ttl_o" -j TTL --ttl-set "$_ttl_v" 2>/dev/null || true
            fi
        done
        # Fallback cleanup by line number for any custom-flagged TTL rules without eval
        while [ "$_ttl_guard" -lt 16 ]; do
            _ttl_ln=$(iptables -t mangle -L POSTROUTING --line-numbers -n 2>/dev/null | awk '$2 == "TTL" && /TTL set to / && $1 ~ /^[0-9]+$/ { print $1; exit }')
            [ -z "$_ttl_ln" ] && break
            iptables -t mangle -D POSTROUTING "$_ttl_ln" 2>/dev/null || break
            _ttl_guard=$((_ttl_guard + 1))
        done
        if [ "$ttl_val" -gt 0 ] && [ "$ttl_val" -le 255 ]; then
            iptables -t mangle -A POSTROUTING -o "$iface" -j TTL --ttl-set "$ttl_val" 2>/dev/null
            if [ -n "$wan_dev" ] && [ "$wan_dev" != "$iface" ]; then
                iptables -t mangle -A POSTROUTING -o "$wan_dev" -j TTL --ttl-set "$ttl_val" 2>/dev/null
            fi
            iptables -t mangle -A POSTROUTING -o tun_ovpn -j TTL --ttl-set "$ttl_val" 2>/dev/null
        fi
    fi
}

ensure_vpn_firewall_zone() {
    local iface="${1:-$(detect_interface)}"
    local target_zone="${FW_ZONE_VPN:-wgopilot}"

    # Search for an existing dedicated zone section in UCI
    local zone_section=""
    for z in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        local zname=$(uci -q get firewall.${z}.name)
        if [ "$zname" = "$target_zone" ]; then
            zone_section="$z"
            break
        fi
    done

    if [ -z "$zone_section" ]; then
        zone_section="$target_zone"
        uci set firewall.${zone_section}=zone
        uci set firewall.${zone_section}.name="$target_zone"
    fi

    uci set firewall.${zone_section}.input='REJECT'
    uci set firewall.${zone_section}.output='ACCEPT'
    uci set firewall.${zone_section}.forward='REJECT'
    uci set firewall.${zone_section}.masq='1'
    if [ "$(get_ipv6_mode)" = "tunnel" ]; then
        uci set firewall.${zone_section}.masq6='1'
    else
        uci -q delete firewall.${zone_section}.masq6 2>/dev/null
    fi
    local mtu_fix_val=$(get_config_value "MTU_FIX" "1")
    [ "$mtu_fix_val" != "0" ] && mtu_fix_val="1"
    uci set firewall.${zone_section}.mtu_fix="$mtu_fix_val"
    local znet=$(uci -q get firewall.${zone_section}.network)
    if ! echo " $znet " | grep -q " ${iface} "; then
        uci add_list firewall.${zone_section}.network="$iface"
    fi

    local lan_zone=$(detect_lan_firewall_zone)
    local lan_fwd=0
    for f in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
        local src=$(uci -q get firewall.${f}.src)
        local dest=$(uci -q get firewall.${f}.dest)
        if [ "$src" = "$lan_zone" ] && { [ "$dest" = "$target_zone" ] || [ "$dest" = "$iface" ] || [ "$dest" = "vpn" ]; }; then
            lan_fwd=1
            uci set firewall.${f}.dest="$target_zone"
            uci -q delete firewall.${f}.enabled 2>/dev/null
            break
        fi
    done

    if [ $lan_fwd -eq 0 ]; then
        local nf=$(uci add firewall forwarding)
        uci set firewall.${nf}.src="$lan_zone"
        uci set firewall.${nf}.dest="$target_zone"
        uci set firewall.${nf}.enabled='1'
    fi

    # Advanced Shield: Force Router DNS (Intercept Port 53 from LAN devices hardcoding 8.8.8.8)
    local dns_hijack=$(get_config_value "DNS_HIJACK" "0")
    if [ "$dns_hijack" = "1" ]; then
        uci set firewall.wgopilot_dns_hijack=redirect
        uci set firewall.wgopilot_dns_hijack.name='WGOPilot-Force-VPN-DNS'
        uci set firewall.wgopilot_dns_hijack.src="$lan_zone"
        uci set firewall.wgopilot_dns_hijack.proto='tcp udp'
        uci set firewall.wgopilot_dns_hijack.src_dport='53'
        uci set firewall.wgopilot_dns_hijack.dest_port='53'
        uci set firewall.wgopilot_dns_hijack.target='DNAT'
        uci set firewall.wgopilot_dns_hijack.enabled='1'
    else
        uci -q delete firewall.wgopilot_dns_hijack 2>/dev/null
    fi

    # Advanced Shield: Encrypted DNS & Browser Bypass Shield (Block Port 853 DoT + Canary Domains)
    local block_dot_doh=$(get_config_value "BLOCK_DOT_DOH" "0")
    if [ "$block_dot_doh" = "1" ]; then
        uci set firewall.wgopilot_block_dot=rule
        uci set firewall.wgopilot_block_dot.name='WGOPilot-Block-DoT-853'
        uci set firewall.wgopilot_block_dot.src="$lan_zone"
        uci set firewall.wgopilot_block_dot.dest='*'
        uci set firewall.wgopilot_block_dot.proto='tcp udp'
        uci set firewall.wgopilot_block_dot.dest_port='853'
        uci set firewall.wgopilot_block_dot.target='REJECT'
        uci set firewall.wgopilot_block_dot.enabled='1'
        if uci -q show firewall 2>/dev/null | grep -q "name='wgserver'"; then
            uci set firewall.wgopilot_block_dot_wgs=rule
            uci set firewall.wgopilot_block_dot_wgs.name='WGOPilot-Block-DoT-853-WGServer'
            uci set firewall.wgopilot_block_dot_wgs.src='wgserver'
            uci set firewall.wgopilot_block_dot_wgs.dest='*'
            uci set firewall.wgopilot_block_dot_wgs.proto='tcp udp'
            uci set firewall.wgopilot_block_dot_wgs.dest_port='853'
            uci set firewall.wgopilot_block_dot_wgs.target='REJECT'
            uci set firewall.wgopilot_block_dot_wgs.enabled='1'
        fi
    else
        uci -q delete firewall.wgopilot_block_dot 2>/dev/null
        uci -q delete firewall.wgopilot_block_dot_wgs 2>/dev/null
    fi
    apply_doh_canary_rules

    # Advanced Shield: Block Outbound QUIC / HTTP/3 (UDP Port 443 -> forces TCP/TLS 443)
    local block_quic=$(get_config_value "BLOCK_QUIC" "0")
    if [ "$block_quic" = "1" ]; then
        uci set firewall.wgopilot_block_quic=rule
        uci set firewall.wgopilot_block_quic.name='WGOPilot-Block-QUIC-443'
        uci set firewall.wgopilot_block_quic.src="$lan_zone"
        uci set firewall.wgopilot_block_quic.dest='*'
        uci set firewall.wgopilot_block_quic.proto='udp'
        uci set firewall.wgopilot_block_quic.dest_port='443'
        uci set firewall.wgopilot_block_quic.target='REJECT'
        uci set firewall.wgopilot_block_quic.enabled='1'
        if uci -q show firewall 2>/dev/null | grep -q "name='wgserver'"; then
            uci set firewall.wgopilot_block_quic_wgs=rule
            uci set firewall.wgopilot_block_quic_wgs.name='WGOPilot-Block-QUIC-443-WGServer'
            uci set firewall.wgopilot_block_quic_wgs.src='wgserver'
            uci set firewall.wgopilot_block_quic_wgs.dest='*'
            uci set firewall.wgopilot_block_quic_wgs.proto='udp'
            uci set firewall.wgopilot_block_quic_wgs.dest_port='443'
            uci set firewall.wgopilot_block_quic_wgs.target='REJECT'
            uci set firewall.wgopilot_block_quic_wgs.enabled='1'
        fi
    else
        uci -q delete firewall.wgopilot_block_quic 2>/dev/null
        uci -q delete firewall.wgopilot_block_quic_wgs 2>/dev/null
    fi

    # Advanced Shield: TTL / Hop-Limit Spoofing (Cellular ISP Anti-Throttle)
    apply_ttl_spoof_rule

    commit_firewall
}

apply_doh_canary_rules() {
    local block_dot_doh=$(get_config_value "BLOCK_DOT_DOH" "0")
    local canaries="/use-application-dns.net/ /mask.icloud.com/ /mask-h2.icloud.com/ /mask.apple-dns.net/ /mask-api.fe.apple-dns.net/ /mask-t.apple-dns.net/"
    local c changed=0
    local cur_addrs=$(uci -q get dhcp.@dnsmasq[0].address 2>/dev/null)
    for c in $canaries; do
        if echo " $cur_addrs " | grep -qF " $c "; then
            if [ "$block_dot_doh" != "1" ]; then
                uci -q del_list dhcp.@dnsmasq[0].address="$c" 2>/dev/null
                changed=1
            fi
        else
            if [ "$block_dot_doh" = "1" ]; then
                uci -q add_list dhcp.@dnsmasq[0].address="$c" 2>/dev/null
                changed=1
            fi
        fi
    done
    if [ "$changed" = "1" ]; then
        uci commit dhcp 2>/dev/null
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || /etc/init.d/dnsmasq restart >/dev/null 2>&1
    fi
}

# ==============================================================================
# Port Forwarding State & Integration Helpers
# ==============================================================================

get_active_port_forward_port() {
    local pf_file="/tmp/wgopilot_port_forward"
    if [ -s "$pf_file" ]; then
        local p
        p=$(grep '^PORT=' "$pf_file" 2>/dev/null | cut -d'=' -f2- | tr -dc '0-9')
        if [ -n "$p" ] && [ "$p" -gt 0 ] 2>/dev/null; then
            echo "$p"
            return 0
        fi
    fi
    return 1
}

# ==============================================================================
# 3-Mode IPv6 Routing & Leak Policy Management (block | tunnel | native)
# ==============================================================================

get_ipv6_mode() {
    local cfg_mode=$(get_config_value "IPV6_MODE" "")
    case "$cfg_mode" in
        block|tunnel|native)
            echo "$cfg_mode"
            return 0
            ;;
    esac
    local cfg_blk=$(get_config_value "BLOCK_IPV6" "")
    if [ "$cfg_blk" = "0" ] || [ "$cfg_blk" = "false" ]; then
        echo "native"
        return 0
    fi
    if [ "$cfg_blk" = "1" ] || [ "$cfg_blk" = "true" ]; then
        echo "block"
        return 0
    fi
    if [ "$(uci -q get firewall.wgopilot_block_ipv6.target)" = "REJECT" ] || \
       ip -6 route show default 2>/dev/null | grep -q 'unreachable'; then
        echo "block"
        return 0
    fi
    echo "block"
}

get_ipv6_mode_display() {
    local m="${1:-$(get_ipv6_mode)}"
    case "$m" in
        tunnel) echo "🌐 Tunnel IPv6 (Dual-Stack)" ;;
        native) echo "🔴 Native WAN (Bypass VPN)" ;;
        block|*) echo "🟢 Blocked (IPv4 Only)" ;;
    esac
}

resolve_tunnel_ipv6_cidr() {
    local target_prov="${1:-${PROVIDER:-nordvpn}}"
    local explicit_prof_arg=0
    [ $# -ge 2 ] && explicit_prof_arg=1
    local act_prof="$2"
    local no_uci_fallback="${3:-0}"
    local iface="${INTERFACE:-$(detect_interface)}"

    # When provider is automated and no explicit .conf profile was passed, query provider default IPv6 directly (never fall back to stale UCI addresses)
    if is_provider_automated "$target_prov" && [ -z "$act_prof" ]; then
        local p_script=$(get_provider_script "$target_prov")
        if [ -f "$p_script" ]; then
            local p_v6=$(extract_ipv6_cidr_list "$(sh "$p_script" get_default_client_ipv6 2>/dev/null)")
            if [ -n "$p_v6" ]; then
                echo "$p_v6"
                return 0
            fi
        fi
        return 1
    fi

    if [ "$explicit_prof_arg" -eq 0 ] && [ -z "$act_prof" ] && ! is_provider_automated "$target_prov"; then
        act_prof=$(get_active_session_var "ACTIVE_PROFILE")
    fi

    # 1. Check active .conf file if present
    local found_prof_file=0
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
        if [ -n "$p_file" ] && [ -f "$p_file" ]; then
            found_prof_file=1
            local cf_v6=$(extract_ipv6_cidr_list "$(parse_conf_value "$p_file" "Address")")
            if [ -n "$cf_v6" ]; then
                echo "$cf_v6"
                return 0
            fi
        fi
    fi

    # Do NOT fall back to existing UCI interface addresses when an explicit profile/IPv4-only Address was specified or provider is automated
    if [ "$no_uci_fallback" = "1" ] || [ "$found_prof_file" -eq 1 ] || [ -n "$act_prof" ] || is_provider_automated "$target_prov"; then
        if is_provider_automated "$target_prov" && [ -z "$act_prof" ]; then
            local p_script=$(get_provider_script "$target_prov")
            if [ -f "$p_script" ]; then
                local p_v6=$(extract_ipv6_cidr_list "$(sh "$p_script" get_default_client_ipv6 2>/dev/null)")
                if [ -n "$p_v6" ]; then
                    echo "$p_v6"
                    return 0
                fi
            fi
        fi
        return 1
    fi

    # 2. Custom manual UCI mode (no .conf profile and no explicit IPv4-only $addr): check existing UCI interface addresses
    local uci_v6=$(extract_ipv6_cidr_list "$(uci -q get network.${iface}.addresses)")
    if [ -n "$uci_v6" ]; then
        echo "$uci_v6"
        return 0
    fi

    return 1
}

set_ipv6_mode() {
    local mode="$1"
    case "$mode" in
        block|tunnel|native) ;;
        *) mode="block" ;;
    esac

    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local wan_iface=$(detect_wan_iface_name)
    local wan6_iface="${wan_iface}6"
    [ ! "$(uci -q get network.${wan6_iface})" ] && [ -n "$(uci -q get network.wan6)" ] && wan6_iface="wan6"
    local lan_zone=$(detect_lan_firewall_zone)
    local wan_zone=$(detect_wan_firewall_zone)
    local vpn_zone="${FW_ZONE_VPN:-wgopilot}"

    # Find VPN firewall zone section
    local zone_sec=""
    for z in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
        local zname=$(uci -q get firewall.${z}.name)
        if [ "$zname" = "$vpn_zone" ]; then
            zone_sec="$z"
            break
        fi
    done

    local _wg_peer_sec
    _wg_peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _wg_peer_sec="@wireguard_${iface}[0]"
    local prev_uci_ipv6=$(uci -q get network.${iface}.ipv6)
    local prev_uci_addrs=$(uci -q get network.${iface}.addresses)
    local prev_uci_aips=$(uci -q get "network.${_wg_peer_sec}.allowed_ips")

    local cur_v4_addrs=$(normalize_ipv4_cidr_list "$prev_uci_addrs")
    if [ -z "$cur_v4_addrs" ]; then
        cur_v4_addrs=$(sh "$(get_provider_script)" get_default_client_ip 2>/dev/null)
    fi
    local cur_v4_aips=$(normalize_ipv4_cidr_list "$prev_uci_aips")
    [ -z "$cur_v4_aips" ] && cur_v4_aips="0.0.0.0/1 128.0.0.0/1"
    if [ "$(get_config_value "ROUTE_ALLOWED_IPS" "1")" != "0" ] && command -v _expand_wg_default_allowed_ips >/dev/null 2>&1; then
        cur_v4_aips=$(_expand_wg_default_allowed_ips "$cur_v4_aips")
    fi
    local is_transition_wan=0
    _has_ipv6_transition_wan && is_transition_wan=1

    if [ "$mode" = "block" ]; then
        echo "🛡️ Applying IPv6 Policy: Block IPv6 (Leak-Proof IPv4 Only)..."
        local _v6_batch_args=""
        if [ "$is_transition_wan" -eq 0 ] && [ -z "$(get_config_value "IPV6_WAN6_PREV_DIS" "")" ]; then
            local prev_dis=$(uci -q get network.${wan6_iface}.disabled)
            _v6_batch_args="IPV6_WAN6_PREV_DIS=${prev_dis:-0}"
        fi
        if [ -z "$(get_config_value "IPV6_PREV_FILTER_AAAA" "")" ]; then
            local prev_aaaa=$(uci -q get dhcp.@dnsmasq[0].filter_aaaa)
            set -- "IPV6_PREV_FILTER_AAAA=${prev_aaaa:-0}"
            [ -n "$_v6_batch_args" ] && set -- "$_v6_batch_args" "$@"
            set_config_values "$@"
        elif [ -n "$_v6_batch_args" ]; then
            set_config_value "IPV6_WAN6_PREV_DIS" "${_v6_batch_args#*=}"
        fi

        # 1. UCI Network & DHCP: Disable WAN6 interface (skip for DS-Lite/MAP-E/464XLAT/lw4o6 transition WAN) and filter AAAA records
        if [ "$is_transition_wan" -eq 0 ] && uci -q get network.${wan6_iface} >/dev/null 2>&1; then
            uci set network.${wan6_iface}.disabled='1' 2>/dev/null
            ifdown "$wan6_iface" >/dev/null 2>&1 || true
        fi
        if uci -q get network.${iface} >/dev/null 2>&1; then
            uci set network.${iface}.ipv6='0'
            [ -n "$cur_v4_addrs" ] && uci set network.${iface}.addresses="$cur_v4_addrs"
            if uci -q get "network.${_wg_peer_sec}" >/dev/null 2>&1; then
                uci set "network.${_wg_peer_sec}.allowed_ips=$cur_v4_aips"
            fi
        fi
        uci_commit_if_changed network
        local _prev_ra_set="" _prev_d6_set=""
        if [ -z "$(get_config_value "IPV6_PREV_LAN_RA" "")" ]; then
            local prev_ra=$(uci -q get dhcp.lan.ra)
            _prev_ra_set="${prev_ra:-server}"
        fi
        if [ -z "$(get_config_value "IPV6_PREV_LAN_DHCPV6" "")" ]; then
            local prev_dhcpv6=$(uci -q get dhcp.lan.dhcpv6)
            _prev_d6_set="${prev_dhcpv6:-server}"
        fi
        if [ -n "$_prev_ra_set" ] && [ -n "$_prev_d6_set" ]; then
            set_config_values "IPV6_PREV_LAN_RA=${_prev_ra_set}" "IPV6_PREV_LAN_DHCPV6=${_prev_d6_set}"
        elif [ -n "$_prev_ra_set" ]; then
            set_config_value "IPV6_PREV_LAN_RA" "$_prev_ra_set"
        elif [ -n "$_prev_d6_set" ]; then
            set_config_value "IPV6_PREV_LAN_DHCPV6" "$_prev_d6_set"
        fi
        local dhcp_block_changed=0 _dnsmasq_blk_reload=0 _odhcpd_blk_reload=0
        if [ "$(uci -q get dhcp.@dnsmasq[0].filter_aaaa 2>/dev/null)" != "1" ]; then
            uci set dhcp.@dnsmasq[0].filter_aaaa='1' 2>/dev/null
            dhcp_block_changed=1
            _dnsmasq_blk_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.ra)" != "disabled" ]; then
            uci set dhcp.lan.ra='disabled' 2>/dev/null
            dhcp_block_changed=1
            _odhcpd_blk_reload=1
            _dnsmasq_blk_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.dhcpv6)" != "disabled" ]; then
            uci set dhcp.lan.dhcpv6='disabled' 2>/dev/null
            dhcp_block_changed=1
            _odhcpd_blk_reload=1
            _dnsmasq_blk_reload=1
        fi
        if [ "$dhcp_block_changed" -eq 1 ]; then
            uci commit dhcp 2>/dev/null
            [ "$_odhcpd_blk_reload" -eq 1 ] && /etc/init.d/odhcpd reload >/dev/null 2>&1 || true
            [ "$_dnsmasq_blk_reload" -eq 1 ] && { /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true; }
        fi

        # 2. UCI Firewall: Disable masq6 on VPN zone, block LAN->WAN IPv6 forwarding, enforce REJECT rules (LAN->WAN & Router->WAN)
        [ -n "$zone_sec" ] && uci -q delete firewall.${zone_sec}.masq6 2>/dev/null
        uci -q delete firewall.wgopilot_ipv6_native_fwd 2>/dev/null
        for fwd in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
            local src=$(uci -q get firewall.${fwd}.src)
            local dest=$(uci -q get firewall.${fwd}.dest)
            local fam=$(uci -q get firewall.${fwd}.family)
            if [ "$fam" = "ipv6" ]; then
                if [ "$src" = "$lan_zone" ] && [ "$dest" = "$wan_zone" ]; then
                    uci set firewall.${fwd}.enabled='0'
                fi
            fi
        done
        uci set firewall.wgopilot_block_ipv6=rule
        uci set firewall.wgopilot_block_ipv6.name='wgopilot-block-ipv6'
        uci set firewall.wgopilot_block_ipv6.src="$lan_zone"
        uci set firewall.wgopilot_block_ipv6.dest="$wan_zone"
        uci set firewall.wgopilot_block_ipv6.family='ipv6'
        uci set firewall.wgopilot_block_ipv6.proto='all'
        uci set firewall.wgopilot_block_ipv6.target='REJECT'
        uci set firewall.wgopilot_block_ipv6.enabled='1'
        if [ "$is_transition_wan" -eq 1 ]; then
            uci -q delete firewall.wgopilot_block_ipv6_out 2>/dev/null
        else
            uci set firewall.wgopilot_block_ipv6_out=rule
            uci set firewall.wgopilot_block_ipv6_out.name='wgopilot-block-ipv6-out'
            uci set firewall.wgopilot_block_ipv6_out.dest="$wan_zone"
            uci set firewall.wgopilot_block_ipv6_out.family='ipv6'
            uci set firewall.wgopilot_block_ipv6_out.proto='all'
            uci set firewall.wgopilot_block_ipv6_out.target='REJECT'
            uci set firewall.wgopilot_block_ipv6_out.enabled='1'
        fi
        set_config_values "IPV6_MODE=block" "BLOCK_IPV6=1"
        IPV6_MODE="block"
        BLOCK_IPV6="1"
        commit_firewall

        # 3. Kernel IPv6 Routing: Remove tunnel default route and apply metric-1 blackhole unreachable route (unless IPv6-transition WAN needs wan6)
        ip -6 route del default dev "$iface" 2>/dev/null
        _safe_del_v6_unreachable_default 1024
        if [ "$is_transition_wan" -eq 0 ]; then
            ip -6 route replace unreachable default metric 1 2>/dev/null
        else
            _safe_del_v6_unreachable_default 1
        fi

        echo "✓ IPv6 internet leaks blocked (IPv4 Only)."

    elif [ "$mode" = "tunnel" ]; then
        echo "🌐 Applying IPv6 Policy: Tunnel IPv6 (Dual-Stack VPN + NAT66)..."
        local v6_cidr=$(resolve_tunnel_ipv6_cidr "${PROVIDER:-nordvpn}")

        # 1. UCI Firewall: Enable masq6 (NAT66) on VPN zone; keep WAN IPv6 reject rules as IPv6 Kill Switch
        [ -n "$zone_sec" ] && uci set firewall.${zone_sec}.masq6='1'
        uci -q delete firewall.wgopilot_ipv6_native_fwd 2>/dev/null
        for fwd in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
            local src=$(uci -q get firewall.${fwd}.src)
            local dest=$(uci -q get firewall.${fwd}.dest)
            local fam=$(uci -q get firewall.${fwd}.family)
            if [ "$fam" = "ipv6" ] && [ "$src" = "$lan_zone" ] && [ "$dest" = "$wan_zone" ]; then
                uci set firewall.${fwd}.enabled='0'
            fi
        done
        uci set firewall.wgopilot_block_ipv6=rule
        uci set firewall.wgopilot_block_ipv6.name='wgopilot-block-ipv6'
        uci set firewall.wgopilot_block_ipv6.src="$lan_zone"
        uci set firewall.wgopilot_block_ipv6.dest="$wan_zone"
        uci set firewall.wgopilot_block_ipv6.family='ipv6'
        uci set firewall.wgopilot_block_ipv6.proto='all'
        uci set firewall.wgopilot_block_ipv6.target='REJECT'
        uci set firewall.wgopilot_block_ipv6.enabled='1'
        if [ "$is_transition_wan" -eq 1 ]; then
            uci -q delete firewall.wgopilot_block_ipv6_out 2>/dev/null
        else
            uci set firewall.wgopilot_block_ipv6_out=rule
            uci set firewall.wgopilot_block_ipv6_out.name='wgopilot-block-ipv6-out'
            uci set firewall.wgopilot_block_ipv6_out.dest="$wan_zone"
            uci set firewall.wgopilot_block_ipv6_out.family='ipv6'
            uci set firewall.wgopilot_block_ipv6_out.proto='all'
            uci set firewall.wgopilot_block_ipv6_out.target='REJECT'
            uci set firewall.wgopilot_block_ipv6_out.enabled='1'
        fi
        set_config_values "IPV6_MODE=tunnel" "BLOCK_IPV6=0"
        IPV6_MODE="tunnel"
        BLOCK_IPV6="0"
        commit_firewall

        # Restore AAAA resolution and LAN RA/DHCPv6 in a single DHCP commit & reload
        local orig_aaaa=$(get_config_value "IPV6_PREV_FILTER_AAAA" "0")
        local prev_ra=$(get_config_value "IPV6_PREV_LAN_RA" "server")
        local prev_dhcpv6=$(get_config_value "IPV6_PREV_LAN_DHCPV6" "server")
        [ -z "$prev_ra" ] && prev_ra="server"
        [ -z "$prev_dhcpv6" ] && prev_dhcpv6="server"
        local dhcp_tun_changed=0 _odhcpd_tun_reload=0 _dnsmasq_tun_reload=0
        if [ "$orig_aaaa" != "1" ] && [ "$(uci -q get dhcp.@dnsmasq[0].filter_aaaa 2>/dev/null)" = "1" ]; then
            uci -q delete dhcp.@dnsmasq[0].filter_aaaa 2>/dev/null
            dhcp_tun_changed=1
            _dnsmasq_tun_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.ra)" != "$prev_ra" ]; then
            uci set dhcp.lan.ra="$prev_ra" 2>/dev/null
            dhcp_tun_changed=1
            _odhcpd_tun_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.dhcpv6)" != "$prev_dhcpv6" ]; then
            uci set dhcp.lan.dhcpv6="$prev_dhcpv6" 2>/dev/null
            dhcp_tun_changed=1
            _odhcpd_tun_reload=1
        fi
        if [ "$dhcp_tun_changed" -eq 1 ]; then
            uci commit dhcp 2>/dev/null
            [ "$_odhcpd_tun_reload" -eq 1 ] && /etc/init.d/odhcpd reload >/dev/null 2>&1 || true
            [ "$_dnsmasq_tun_reload" -eq 1 ] && /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
        fi

        # Prevent WAN6 from delegating ISP GUA prefixes to LAN while using VPN NAT66
        if uci -q get network.${wan6_iface} >/dev/null 2>&1; then
            uci set network.${wan6_iface}.delegate='0' 2>/dev/null
        fi

        local is_ovpn_mode=0
        if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
            is_ovpn_mode=1
        fi

        # 2. UCI Network & Kernel Routing
        local _aips_ovr=$(get_config_value "ALLOWED_IPS_OVERRIDE" "${ALLOWED_IPS_OVERRIDE:-}")
        local _ovr_uci_aips=""
        if [ -n "$_aips_ovr" ] && [ "$_aips_ovr" != "auto" ]; then
            _ovr_uci_aips=$(normalize_cidr_list "$_aips_ovr" 2>/dev/null)
            [ -z "$_ovr_uci_aips" ] && _ovr_uci_aips=$(printf '%s' "$_aips_ovr" | tr ',' ' ' | tr -s ' \t' ' ' | sed 's/^ //;s/ $//')
        fi
        if [ -n "$v6_cidr" ]; then
            local dual_addrs="${cur_v4_addrs:+${cur_v4_addrs} }${v6_cidr}"
            local dual_aips="${_ovr_uci_aips:-${cur_v4_aips} ::/0}"
            if [ "$(get_config_value "ROUTE_ALLOWED_IPS" "1")" != "0" ] && command -v _expand_wg_default_allowed_ips >/dev/null 2>&1; then
                dual_aips=$(_expand_wg_default_allowed_ips "$dual_aips")
            fi
            if uci -q get network.${iface} >/dev/null 2>&1; then
                uci set network.${iface}.ipv6='1'
                uci set network.${iface}.addresses="$dual_addrs"
                if uci -q get "network.${_wg_peer_sec}" >/dev/null 2>&1; then
                    uci set "network.${_wg_peer_sec}.allowed_ips=$dual_aips"
                fi
            fi
            uci_commit_if_changed network
            _safe_del_v6_unreachable_default 1
            _safe_del_v6_unreachable_default 1024
            if [ "$is_ovpn_mode" -eq 0 ] && is_tunnel_active "$iface"; then
                _wait_iface_up "$iface" 5 1 >/dev/null 2>&1 || true
                ip -6 route replace default dev "$iface" metric 5 2>/dev/null || true
            fi
            echo "✓ Dual-Stack IPv6 Tunneling & NAT66 enabled (${v6_cidr})."
        else
            if uci -q get network.${iface} >/dev/null 2>&1; then
                uci set network.${iface}.ipv6='0'
                [ -n "$cur_v4_addrs" ] && uci set network.${iface}.addresses="$cur_v4_addrs"
                if uci -q get "network.${_wg_peer_sec}" >/dev/null 2>&1; then
                    uci set "network.${_wg_peer_sec}.allowed_ips=${_ovr_uci_aips:-$cur_v4_aips}"
                fi
            fi
            uci_commit_if_changed network
            _safe_del_v6_unreachable_default 1024
            if [ "$is_transition_wan" -eq 0 ]; then
                ip -6 route replace unreachable default metric 1 2>/dev/null
            else
                _safe_del_v6_unreachable_default 1
            fi
            echo "✓ Policy set to Tunnel IPv6 (Dual-Stack)."
            echo "ℹ️ Current provider (${PROVIDER:-nordvpn}) is IPv4-only."
            echo "   WAN IPv6 remains safely blocked against leaks;"
            echo "   Dual-Stack NAT66 will activate automatically when"
            echo "   using an IPv6-capable provider (e.g. Mullvad) or .conf."
        fi

    elif [ "$mode" = "native" ]; then
        echo "⚠️ Applying IPv6 Policy: Native WAN IPv6 (Bypass VPN)..."

        # 1. UCI Network: Restore WAN6 and strip IPv6 from WireGuard interface so it doesn't hijack native WAN6
        if uci -q get network.${wan6_iface} >/dev/null 2>&1; then
            local orig_dis=$(get_config_value "IPV6_WAN6_PREV_DIS" "0")
            if [ "$orig_dis" = "1" ]; then
                uci set network.${wan6_iface}.disabled='1' 2>/dev/null
            else
                uci -q delete network.${wan6_iface}.disabled 2>/dev/null
                uci -q delete network.${wan6_iface}.delegate 2>/dev/null
            fi
        fi
        if uci -q get network.${iface} >/dev/null 2>&1; then
            uci set network.${iface}.ipv6='0'
            [ -n "$cur_v4_addrs" ] && uci set network.${iface}.addresses="$cur_v4_addrs"
            if uci -q get "network.${_wg_peer_sec}" >/dev/null 2>&1; then
                uci set "network.${_wg_peer_sec}.allowed_ips=$cur_v4_aips"
            fi
        fi
        uci_commit_if_changed network
        if uci -q get network.${wan6_iface} >/dev/null 2>&1 && [ "$(uci -q get network.${wan6_iface}.disabled)" != "1" ]; then
            ifup "$wan6_iface" >/dev/null 2>&1 || true
            local _w6_i=0
            while [ "$_w6_i" -lt 6 ]; do
                if ip -6 route show default 2>/dev/null | grep -v 'unreachable' | grep -qvE "dev[[:space:]]+${iface}([[:space:]]|$)"; then
                    break
                fi
                sleep 1
                _w6_i=$((_w6_i + 1))
            done
        fi
        local orig_aaaa=$(get_config_value "IPV6_PREV_FILTER_AAAA" "0")
        local prev_ra_nat=$(get_config_value "IPV6_PREV_LAN_RA" "server")
        local prev_dhcpv6_nat=$(get_config_value "IPV6_PREV_LAN_DHCPV6" "server")
        [ -z "$prev_ra_nat" ] && prev_ra_nat="server"
        [ -z "$prev_dhcpv6_nat" ] && prev_dhcpv6_nat="server"
        local dhcp_nat_changed=0 _odhcpd_nat_reload=0 _dnsmasq_nat_reload=0
        if [ "$orig_aaaa" != "1" ] && [ "$(uci -q get dhcp.@dnsmasq[0].filter_aaaa 2>/dev/null)" = "1" ]; then
            uci -q delete dhcp.@dnsmasq[0].filter_aaaa 2>/dev/null
            dhcp_nat_changed=1
            _dnsmasq_nat_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.ra)" != "$prev_ra_nat" ]; then
            uci set dhcp.lan.ra="$prev_ra_nat" 2>/dev/null
            dhcp_nat_changed=1
            _odhcpd_nat_reload=1
        fi
        if [ "$(uci -q get dhcp.lan.dhcpv6)" != "$prev_dhcpv6_nat" ]; then
            uci set dhcp.lan.dhcpv6="$prev_dhcpv6_nat" 2>/dev/null
            dhcp_nat_changed=1
            _odhcpd_nat_reload=1
        fi
        if [ "$dhcp_nat_changed" -eq 1 ]; then
            uci commit dhcp 2>/dev/null
            [ "$_odhcpd_nat_reload" -eq 1 ] && /etc/init.d/odhcpd reload >/dev/null 2>&1 || true
            [ "$_dnsmasq_nat_reload" -eq 1 ] && /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
        fi

        # 2. UCI Firewall: Remove masq6 and WAN IPv6 block rules; restore IPv6-only LAN->WAN forwarding (so Kill Switch IPv4 blocks don't drop native IPv6)
        [ -n "$zone_sec" ] && uci -q delete firewall.${zone_sec}.masq6 2>/dev/null
        uci -q delete firewall.wgopilot_block_ipv6 2>/dev/null
        uci -q delete firewall.wgopilot_block_ipv6_out 2>/dev/null
        uci set firewall.wgopilot_ipv6_native_fwd=forwarding
        uci set firewall.wgopilot_ipv6_native_fwd.src="$lan_zone"
        uci set firewall.wgopilot_ipv6_native_fwd.dest="$wan_zone"
        uci set firewall.wgopilot_ipv6_native_fwd.family='ipv6'
        uci set firewall.wgopilot_ipv6_native_fwd.enabled='1'
        for fwd in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
            local src=$(uci -q get firewall.${fwd}.src)
            local dest=$(uci -q get firewall.${fwd}.dest)
            local fam=$(uci -q get firewall.${fwd}.family)
            if [ "$fam" = "ipv6" ]; then
                if [ "$src" = "$lan_zone" ] && [ "$dest" = "$wan_zone" ]; then
                    uci set firewall.${fwd}.enabled='1'
                fi
            fi
        done
        set_config_values "IPV6_MODE=native" "BLOCK_IPV6=0"
        IPV6_MODE="native"
        BLOCK_IPV6="0"
        commit_firewall

        # 3. Kernel IPv6 Routing: Remove tunnel IPv6 default route & blackhole route (preserve wan6 real default route!)
        ip -6 route del default dev "$iface" 2>/dev/null
        _safe_del_v6_unreachable_default 1
        _safe_del_v6_unreachable_default 1024

        echo "✓ Native WAN IPv6 restored (bypasses VPN tunnel)."
    fi

    # If tunnel is currently active and WireGuard UCI network config changed, bounce interface to apply live
    local new_uci_ipv6=$(uci -q get network.${iface}.ipv6)
    local new_uci_addrs=$(uci -q get network.${iface}.addresses)
    local new_uci_aips=$(uci -q get "network.${_wg_peer_sec}.allowed_ips")
    if [ "$prev_uci_ipv6" != "$new_uci_ipv6" ] || \
       [ "$prev_uci_addrs" != "$new_uci_addrs" ] || \
       [ "$prev_uci_aips" != "$new_uci_aips" ]; then
        if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" != "ovpn" ] && [ ! -d /sys/class/net/tun_ovpn ] && is_tunnel_active "$iface"; then
            echo "🔄 Updating active VPN interface (${iface})..."
            bounce_wireguard "$iface"
            if [ "$mode" = "tunnel" ] && [ "$new_uci_ipv6" = "1" ]; then
                _safe_del_v6_unreachable_default 1
                _safe_del_v6_unreachable_default 1024
                _wait_iface_up "$iface" 5 1 >/dev/null 2>&1 || true
                ip -6 route replace default dev "$iface" metric 5 2>/dev/null || true
                if ! ip -6 route show default dev "$iface" 2>/dev/null | grep -q 'default'; then
                    sleep 1
                    ip -6 route replace default dev "$iface" metric 5 2>/dev/null || true
                fi
            elif [ "$mode" = "block" ]; then
                _safe_del_v6_unreachable_default 1024
                if [ "$is_transition_wan" -eq 0 ]; then
                    ip -6 route replace unreachable default metric 1 2>/dev/null
                else
                    _safe_del_v6_unreachable_default 1
                fi
            fi
        fi
    fi
    return 0
}

fix_ipv6_leaks() {
    set_ipv6_mode "block"
}

enable_ipv6() {
    set_ipv6_mode "native"
}

select_ipv6_policy() {
    while true; do
        clear_screen
        local curr_m=$(get_ipv6_mode)
        local s1="  " s2="  " s3="  "
        case "$curr_m" in
            tunnel) s2="⭐" ;;
            native) s3="⭐" ;;
            block|*) s1="⭐" ;;
        esac

        hr
        echo "    🌐  SELECT IPv6 ROUTING POLICY 🌐     "
        hr
        echo " Choose how router handles IPv6 traffic:"
        echo ""
        echo "${s1} 1) 🛡️ Block IPv6 (Default - No Leaks)"
        echo "      Blocks IPv6; encrypts all via IPv4."
        echo "${s2} 2) 🌐 Tunnel IPv6 (Dual-Stack + NAT66)"
        echo "      Routes IPv6 inside VPN (if supported)"
        echo "      with WAN6 Kill Switch protection."
        echo "${s3} 3) ⚠️ Native WAN IPv6 (Bypass VPN)"
        echo "      Allows ISP IPv6 directly (unmasked)."
        hd
        echo "  ⭐ = Currently Active Policy"
        hr
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, 00]: "
        local v6_opt=""
        if ! read v6_opt; then return 0; fi
        v6_opt=$(echo "$v6_opt" | tr -d '\r ')
        case "$v6_opt" in
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            1)
                echo ""
                set_ipv6_mode "block"
                pause
                return 0
                ;;
            2)
                echo ""
                set_ipv6_mode "tunnel"
                pause
                return 0
                ;;
            3)
                echo ""
                if confirm_prompt "Allow Native WAN IPv6? (Caution: Native IPv6 bypasses VPN tunnel)" "n"; then
                    set_ipv6_mode "native"
                    pause
                    return 0
                else
                    echo "⏩ Cancelled. Policy unchanged."
                    sleep 1
                fi
                ;;
            *)
                echo "⏩ Invalid choice. Try again."
                sleep 1
                ;;
        esac
    done
}

