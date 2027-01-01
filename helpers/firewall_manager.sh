#!/bin/sh
# ==============================================================================
# Helper: Firewall, Kill-Switch & Per-Device Policy Manager (Universal Edition)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Supports fw4 (nftables / OpenWrt 22+) and fw3 (iptables / OpenWrt 21)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

_FM_DEV_LOCK_HELD=0
_fm_cleanup_traps() {
    rm -f "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}.tmp.$$" "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}.tmp.$$" 2>/dev/null
    [ "${_FM_DEV_LOCK_HELD:-0}" -eq 1 ] && { release_file_lock "devices" 2>/dev/null || true; _FM_DEV_LOCK_HELD=0; }
}
trap '_fm_cleanup_traps' EXIT
trap '_fm_cleanup_traps; trap - EXIT; exit 130' INT
trap '_fm_cleanup_traps; trap - EXIT; exit 143' TERM
trap '_fm_cleanup_traps; trap - EXIT; exit 129' HUP

_resolve_client_mac() {
    local dev_ip="${1%/32}"
    local mac=""
    case "$dev_ip" in
        ""|*/*|*:*) return 1 ;;
    esac
    if [ -s /tmp/dhcp.leases ]; then
        mac=$(awk -v ip="$dev_ip" '$3 == ip { print tolower($2); exit }' /tmp/dhcp.leases 2>/dev/null)
    fi
    if [ -z "$mac" ] && command -v ip >/dev/null 2>&1; then
        mac=$(ip neigh show "$dev_ip" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="lladdr") { print tolower($(i+1)); exit }}')
    fi
    case "$mac" in
        00:00:00:00:00:00|ff:ff:ff:ff:ff:ff) return 1 ;;
        [0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f])
            printf '%s\n' "$mac"
            return 0
            ;;
    esac
    return 1
}

_ipt_dev_drop_add() {
    local out_dev="$1" src_ip="$2" state_f="/tmp/wgopilot_dev_ipt.state"
    [ -z "$out_dev" ] || [ -z "$src_ip" ] && return 0
    command -v iptables >/dev/null 2>&1 || return 0
    _fw_ipt_del_all iptables filter FORWARD -o "$out_dev" -s "$src_ip" -j DROP
    if iptables -I FORWARD 1 -o "$out_dev" -s "$src_ip" -j DROP 2>/dev/null; then
        local _old_u=$(umask)
        umask 077
        printf '%s|%s\n' "$out_dev" "$src_ip" >> "$state_f" 2>/dev/null
        chmod 600 "$state_f" 2>/dev/null
        umask "$_old_u"
    fi
}

_ip6t_dev_drop_add() {
    local out_dev="$1" mac="$2" state_f="/tmp/wgopilot_dev_ip6t.state"
    [ -z "$out_dev" ] || [ -z "$mac" ] && return 0
    command -v ip6tables >/dev/null 2>&1 || return 0
    _fw_ipt_del_all ip6tables filter FORWARD -o "$out_dev" -m mac --mac-source "$mac" -j DROP
    if ip6tables -I FORWARD 1 -o "$out_dev" -m mac --mac-source "$mac" -j DROP 2>/dev/null; then
        local _old_u=$(umask)
        umask 077
        printf '%s|%s\n' "$out_dev" "$mac" >> "$state_f" 2>/dev/null
        chmod 600 "$state_f" 2>/dev/null
        umask "$_old_u"
    fi
}

apply_device_policy_firewall() {
    local b_conf s_conf v_conf lan_dev wan_dev vpn_iface vpn_dev fw_eng
    b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    v_conf="${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local _dev_lock_ok=0 _d_changed=0
    local _fm_prev_traps=""
    _fm_prev_traps=$(trap 2>/dev/null)
    if acquire_file_lock "devices" 5; then
        _dev_lock_ok=1
        _FM_DEV_LOCK_HELD=1
        trap 'rm -f "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}.tmp.$$" "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}.tmp.$$" 2>/dev/null; [ "${_FM_DEV_LOCK_HELD:-0}" -eq 1 ] && { release_file_lock "devices" 2>/dev/null || true; _FM_DEV_LOCK_HELD=0; }; trap - INT TERM; [ -n "${_fm_prev_traps:-}" ] && eval "$_fm_prev_traps"; exit 130' INT
        trap 'rm -f "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}.tmp.$$" "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}.tmp.$$" 2>/dev/null; [ "${_FM_DEV_LOCK_HELD:-0}" -eq 1 ] && { release_file_lock "devices" 2>/dev/null || true; _FM_DEV_LOCK_HELD=0; }; trap - INT TERM; [ -n "${_fm_prev_traps:-}" ] && eval "$_fm_prev_traps"; exit 143' TERM
    fi
    if [ "$_dev_lock_ok" -eq 1 ] && [ -e "$v_conf" ]; then
        if [ -s "$v_conf" ]; then
            mkdir -p "$(dirname "$s_conf")" 2>/dev/null
            local tmp_s="${s_conf}.tmp.$$"
            local _old_vs_u=$(umask)
            umask 077
            local _first_file="/dev/null"
            [ -f "$s_conf" ] && _first_file="$s_conf"
            if awk -v s_path="$s_conf" '
                function norm_key(line,    k) {
                    k = line; sub(/#.*/, "", k); gsub(/[ \t\r\n]+/, "", k); return k
                }
                {
                    gsub(/\r$/, "", $0)
                    if (FNR == NR && FILENAME == s_path) {
                        print $0; nk = norm_key($0); if (nk != "") seen[nk] = 1; next
                    }
                    nk = norm_key($0)
                    if (nk == "" || nk ~ /^#/) next
                    if (!(nk in seen)) { seen[nk] = 1; print $0 }
                }
            ' "$_first_file" "$v_conf" > "$tmp_s" 2>/dev/null; then
                chmod 600 "$tmp_s" 2>/dev/null
                mv -f "$tmp_s" "$s_conf" 2>/dev/null || rm -f "$tmp_s" 2>/dev/null
                umask "$_old_vs_u"
                command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$s_conf" >/dev/null 2>&1 || true
            else
                umask "$_old_vs_u"
                rm -f "$tmp_s" 2>/dev/null
            fi
        fi
        rm -f "$v_conf" 2>/dev/null || : > "$v_conf" 2>/dev/null
    fi
    lan_dev=$(detect_lan_dev)
    wan_dev=$(detect_wan_dev)
    vpn_iface="${INTERFACE:-$(detect_interface)}"
    vpn_dev="$vpn_iface"
    fw_eng=$(detect_fw_engine)

    # NET-07: Mutual exclusion between Strict/Blocked and WAN-Bypass
    local conflict_ip pol_f
    for pol_f in "$s_conf" "$b_conf"; do
        if [ -s "$pol_f" ]; then
            while read -r conflict_ip || [ -n "$conflict_ip" ]; do
                conflict_ip=$(printf '%s' "$conflict_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$conflict_ip" ] && continue
                if [ "$_dev_lock_ok" -eq 1 ] && [ -f "$d_conf" ] && awk -v ip="$conflict_ip" '{ k=$1; sub(/#.*/, "", k); if (k == ip) { f=1; exit } } END { exit !f }' "$d_conf" 2>/dev/null; then
                    local tmp_d="${d_conf}.tmp.$$" _old_u=$(umask)
                    umask 077
                    if awk -v ip="$conflict_ip" '{ k=$1; sub(/#.*/, "", k); if (k != ip) print }' "$d_conf" > "$tmp_d" 2>/dev/null; then
                        chmod 600 "$tmp_d" 2>/dev/null
                        if mv -f "$tmp_d" "$d_conf" 2>/dev/null; then
                            _d_changed=1
                        else
                            rm -f "$tmp_d" 2>/dev/null
                        fi
                    else
                        rm -f "$tmp_d" 2>/dev/null
                    fi
                    umask "$_old_u"
                fi
                while ip rule show 2>/dev/null | grep -q "from $conflict_ip lookup $pbr_tbl"; do
                    ip rule del from "$conflict_ip" lookup "$pbr_tbl" 2>/dev/null || break
                done
            done < "$pol_f"
        fi
    done
    if [ "$_dev_lock_ok" -eq 1 ] && [ "$_d_changed" -eq 1 ]; then
        command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$d_conf" >/dev/null 2>&1 || true
    fi

    # Resolve MACs of explicit WAN-bypassed IPs so shared-MAC hosts (e.g., dual-IP clients/netns)
    # do not get their WAN IPv6 blocked by a sibling vpn_only IP's MAC rule.
    local _wan_bypass_macs=" " _wb_ip _wb_mac _wb_r
    if [ -s "$d_conf" ]; then
        while read -r _wb_ip || [ -n "$_wb_ip" ]; do
            _wb_ip=$(printf '%s' "$_wb_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
            [ -z "$_wb_ip" ] && continue
            _wb_mac=$(_resolve_client_mac "$_wb_ip" 2>/dev/null || true)
            [ -n "$_wb_mac" ] && _wan_bypass_macs="${_wan_bypass_macs}${_wb_mac} "
        done < "$d_conf"
    fi
    for _wb_r in $(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net'); do
        [ "$(uci -q get "firewall.${_wb_r}.enabled")" = "0" ] && continue
        _wb_ip=$(uci -q get "firewall.${_wb_r}.src_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
        [ -z "$_wb_ip" ] && continue
        _wb_mac=$(_resolve_client_mac "$_wb_ip" 2>/dev/null || true)
        [ -n "$_wb_mac" ] && _wan_bypass_macs="${_wan_bypass_macs}${_wb_mac} "
    done

    if [ "$fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        # Device-policy drop rules are inserted into inet fw4 forward AFTER Kill Switch / domain-bypass rules
        # so explicit vpn_only (no WAN) and blocked (no WAN/VPN) rules always take precedence at the top.
        local handles h
        handles=$(nft -a list chain inet fw4 forward 2>/dev/null | awk '/wgopilot_dev_strict|wgopilot_dev_blocked/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}')
        for h in $handles; do
            [ -n "$h" ] && nft delete rule inet fw4 forward handle "$h" 2>/dev/null
        done

        # 1. Enforce vpn_only devices (drop forwarding to wan unconditionally across LAN and wgserver)
        if [ -s "$s_conf" ] && [ -n "$wan_dev" ]; then
            local sip smac
            while read -r sip || [ -n "$sip" ]; do
                sip=$(printf '%s' "$sip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$sip" ] && continue
                _fw_is_valid_ipv4_or_cidr "$sip" || continue
                nft insert rule inet fw4 forward oifname "$wan_dev" ip saddr "$sip" drop comment "\"wgopilot_dev_strict\"" 2>/dev/null
                smac=$(_resolve_client_mac "$sip" 2>/dev/null || true)
                if [ -n "$smac" ]; then
                    case "$_wan_bypass_macs" in
                        *" ${smac} "*) ;;
                        *) nft insert rule inet fw4 forward oifname "$wan_dev" meta nfproto ipv6 ether saddr "$smac" drop comment "\"wgopilot_dev_strict\"" 2>/dev/null ;;
                    esac
                fi
            done < "$s_conf"
        fi

        # 2. Enforce blocked devices (drop forwarding to wan AND vpn/tun_ovpn, keep LAN-LAN open)
        if [ -s "$b_conf" ]; then
            local bip bmac
            while read -r bip || [ -n "$bip" ]; do
                bip=$(printf '%s' "$bip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$bip" ] && continue
                _fw_is_valid_ipv4_or_cidr "$bip" || continue
                bmac=$(_resolve_client_mac "$bip" 2>/dev/null || true)
                if [ -n "$wan_dev" ]; then
                    nft insert rule inet fw4 forward oifname "$wan_dev" ip saddr "$bip" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    if [ -n "$bmac" ]; then
                        nft insert rule inet fw4 forward oifname "$wan_dev" meta nfproto ipv6 ether saddr "$bmac" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    fi
                fi
                if [ -n "$vpn_dev" ]; then
                    nft insert rule inet fw4 forward oifname "$vpn_dev" ip saddr "$bip" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    if [ -n "$bmac" ]; then
                        nft insert rule inet fw4 forward oifname "$vpn_dev" meta nfproto ipv6 ether saddr "$bmac" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    fi
                fi
                if [ "$vpn_dev" != "tun_ovpn" ]; then
                    nft insert rule inet fw4 forward oifname "tun_ovpn" ip saddr "$bip" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    if [ -n "$bmac" ]; then
                        nft insert rule inet fw4 forward oifname "tun_ovpn" meta nfproto ipv6 ether saddr "$bmac" drop comment "\"wgopilot_dev_blocked\"" 2>/dev/null
                    fi
                fi
            done < "$b_conf"
        fi

    elif command -v iptables >/dev/null 2>&1; then
        # fw3 iptables + ip6tables fallback
        local _ipt_state="/tmp/wgopilot_dev_ipt.state"
        if [ -s "$_ipt_state" ]; then
            local _iv_d _iv_s
            while IFS='|' read -r _iv_d _iv_s || [ -n "$_iv_d" ]; do
                [ -z "$_iv_d" ] || [ -z "$_iv_s" ] && continue
                [ -n "$lan_dev" ] && _fw_ipt_del_all iptables filter FORWARD -i "$lan_dev" -o "$_iv_d" -s "$_iv_s" -j DROP
                _fw_ipt_del_all iptables filter FORWARD -o "$_iv_d" -s "$_iv_s" -j DROP
            done < "$_ipt_state"
            rm -f "$_ipt_state" 2>/dev/null
        fi
        local _ip6t_state="/tmp/wgopilot_dev_ip6t.state"
        if command -v ip6tables >/dev/null 2>&1 && [ -s "$_ip6t_state" ]; then
            local _sd _sm
            while IFS='|' read -r _sd _sm || [ -n "$_sd" ]; do
                [ -z "$_sd" ] || [ -z "$_sm" ] && continue
                _fw_ipt_del_all ip6tables filter FORWARD -o "$_sd" -m mac --mac-source "$_sm" -j DROP
            done < "$_ip6t_state"
            rm -f "$_ip6t_state" 2>/dev/null
        fi
        if [ -s "$s_conf" ] && [ -n "$wan_dev" ]; then
            local sip smac
            while read -r sip || [ -n "$sip" ]; do
                sip=$(printf '%s' "$sip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$sip" ] && continue
                _fw_is_valid_ipv4_or_cidr "$sip" || continue
                [ -n "$lan_dev" ] && _fw_ipt_del_all iptables filter FORWARD -i "$lan_dev" -o "$wan_dev" -s "$sip" -j DROP
                _ipt_dev_drop_add "$wan_dev" "$sip"
                smac=$(_resolve_client_mac "$sip" 2>/dev/null || true)
                if [ -n "$smac" ]; then
                    case "$_wan_bypass_macs" in
                        *" ${smac} "*) ;;
                        *) _ip6t_dev_drop_add "$wan_dev" "$smac" ;;
                    esac
                fi
            done < "$s_conf"
        fi

        if [ -s "$b_conf" ]; then
            local bip bmac
            while read -r bip || [ -n "$bip" ]; do
                bip=$(printf '%s' "$bip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$bip" ] && continue
                _fw_is_valid_ipv4_or_cidr "$bip" || continue
                bmac=$(_resolve_client_mac "$bip" 2>/dev/null || true)
                if [ -n "$wan_dev" ]; then
                    [ -n "$lan_dev" ] && _fw_ipt_del_all iptables filter FORWARD -i "$lan_dev" -o "$wan_dev" -s "$bip" -j DROP
                    _ipt_dev_drop_add "$wan_dev" "$bip"
                    [ -n "$bmac" ] && _ip6t_dev_drop_add "$wan_dev" "$bmac"
                fi
                if [ -n "$vpn_dev" ]; then
                    [ -n "$lan_dev" ] && _fw_ipt_del_all iptables filter FORWARD -i "$lan_dev" -o "$vpn_dev" -s "$bip" -j DROP
                    _ipt_dev_drop_add "$vpn_dev" "$bip"
                    [ -n "$bmac" ] && _ip6t_dev_drop_add "$vpn_dev" "$bmac"
                fi
                if [ "$vpn_dev" != "tun_ovpn" ]; then
                    _ipt_dev_drop_add "tun_ovpn" "$bip"
                    [ -n "$bmac" ] && _ip6t_dev_drop_add "tun_ovpn" "$bmac"
                fi
            done < "$b_conf"
        fi
    fi
    if [ "$_dev_lock_ok" -eq 1 ]; then
        release_file_lock "devices" 2>/dev/null || true
        _FM_DEV_LOCK_HELD=0
        trap - INT TERM
        [ -n "${_fm_prev_traps:-}" ] && eval "$_fm_prev_traps"
    fi
    return 0
}

patch_firewall_rules() {
    echo "🛠️ Patching Firewall & VPN rules..."
    ensure_vpn_firewall_zone "$INTERFACE"
    apply_device_policy_firewall >/dev/null 2>&1
    echo "✓ Firewall rules patched and reloaded."
    pause "Press Enter to return..."
}

rebuild_killswitch_firewall() {
    if is_interactive_tty; then
        if ! confirm_prompt "Rebuild strict firewall zone & kill switch?" "n"; then
            echo "⏩ Cancelled."
            pause "Press Enter to return..."
            return 0
        fi
    fi
    echo "🧹 Rebuilding Strict Kill Switch..."
    ensure_vpn_firewall_zone "$INTERFACE"
    set_killswitch_state 1
    apply_device_policy_firewall >/dev/null 2>&1
    echo "🎉 SUCCESS! Strict Kill Switch rebuilt."
    pause "Press Enter to return..."
}

audit_firewall() {
    while true; do
        clear_screen
        hr
        echo "    🧱  FIREWALL & KILL-SWITCH AUDIT 🧱   "
        hr

        VPN_ZONE_FOUND=0
        LAN_TO_VPN=0
        LAN_WAN_RULE_EXISTS=0
        LAN_WAN_ENABLED=1

        local lan_z wan_z vpn_z="" vpn_z_ok=0
        lan_z=$(detect_lan_firewall_zone)
        wan_z=$(detect_wan_firewall_zone)
        vpn_z=$(detect_vpn_firewall_zone "$INTERFACE") && vpn_z_ok=1
        if [ "$vpn_z_ok" -eq 1 ]; then
            VPN_ZONE_FOUND=1
        fi

        # Scan all forwarding rules
        local FWD SRC DEST FAM EN
        for FWD in $(uci -q show firewall | grep '=forwarding' | cut -d'.' -f2 | cut -d'=' -f1); do
            SRC=$(uci -q get firewall.${FWD}.src)
            DEST=$(uci -q get firewall.${FWD}.dest)
            FAM=$(uci -q get firewall.${FWD}.family)
            EN=$(uci -q get firewall.${FWD}.enabled)

            if [ "$SRC" = "$lan_z" ] && [ "$EN" != "0" ] && { [ "$DEST" = "$vpn_z" ] || [ "$DEST" = "wgopilot" ] || [ "$DEST" = "vpn" ] || [ "$DEST" = "$INTERFACE" ]; }; then
                LAN_TO_VPN=1
            fi

            if [ "$FWD" != "wgopilot_ipv6_native_fwd" ] && [ "$FAM" != "ipv6" ] && [ "$SRC" = "$lan_z" ] && [ "$DEST" = "$wan_z" ]; then
                LAN_WAN_RULE_EXISTS=1
                [ "$EN" = "0" ] && LAN_WAN_ENABLED=0
            fi
        done

        # Kill switch is STRICT if 'lan -> wan' rule is disabled OR deleted entirely
        KILL_SWITCH_STRICT=0
        if [ $LAN_WAN_RULE_EXISTS -eq 0 ] || [ $LAN_WAN_ENABLED -eq 0 ]; then
            KILL_SWITCH_STRICT=1
        fi

        local _cp_active=0 _v6m="block" _v6_disp="Blocked (IPv4)"
        [ -f /tmp/wgopilot_captive.state ] && _cp_active=1
        if type get_ipv6_mode >/dev/null 2>&1; then
            _v6m=$(get_ipv6_mode)
        else
            _v6m=$(get_config_value "IPV6_MODE" "block")
        fi
        case "$_v6m" in
            tunnel) _v6_disp="Tunnel (Dual)" ;;
            native) _v6_disp="Native WAN" ;;
        esac

        [ $VPN_ZONE_FOUND -eq 1 ] && echo "  [✓] VPN Firewall Zone : Configured" || echo "  [❌] VPN Firewall Zone : MISSING"
        [ $LAN_TO_VPN -eq 1 ]     && echo "  [✓] LAN -> VPN Forward: Active"     || echo "  [❌] LAN -> VPN Forward: MISSING"
        if [ $_cp_active -eq 1 ] && [ $KILL_SWITCH_STRICT -eq 0 ]; then
            echo "  [🏨] Kill Switch      : Paused (Captive)"
            echo "       Captive Portal Window Active"
        elif [ $KILL_SWITCH_STRICT -eq 1 ]; then
            echo "  [🔒] Kill Switch      : STRICT (Blocked)"
        else
            echo "  [⚠️] Kill Switch      : OFF (Permissive)"
        fi
        [ $_cp_active -eq 1 ] && [ $KILL_SWITCH_STRICT -eq 1 ] && echo "  [🏨] Captive Portal Window Active"
        echo "  [🌐] IPv6 Mode        : ${_v6_disp}"

        local KS_TOGGLE_TXT
        if [ $KILL_SWITCH_STRICT -eq 1 ]; then
            KS_TOGGLE_TXT="🔓 Disable Kill Switch (Allow WAN)"
        else
            KS_TOGGLE_TXT="🔒 Enable Strict Kill Switch"
        fi

        hr
        echo "Actions:"
        echo "  1) 🛠️ Patch Missing Rules Only"
        echo "  2) 🧹 Rebuild Strict Firewall Zone"
        echo "  3) ${KS_TOGGLE_TXT}"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, J, 00, ?]: "
        local FW_CHOICE
        read_choice FW_CHOICE || return 0

        case "$FW_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "firewall"
                ;;
            1) patch_firewall_rules ;;
            2) rebuild_killswitch_firewall ;;
            3)
                if [ $KILL_SWITCH_STRICT -eq 1 ]; then
                    if confirm_killswitch_off; then
                        set_killswitch_state 0
                        echo "✓ Kill Switch disabled (permissive mode)."
                    else
                        echo "⏩ Cancelled."
                    fi
                else
                    set_killswitch_state 1
                    echo "✓ Kill Switch enabled (strict mode)."
                fi

                pause "Press Enter to return..."
                ;;
            [jJ])
                related_tools_menu firewall "Firewall Audit"
                [ $? -eq 99 ] && return 99
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
    done
}

case "$1" in
    --apply-device-policies|--sync-device-policies)
        apply_device_policy_firewall
        echo '{"status":"ok","message":"Applied per-device firewall policies (strict and blocked)."}'
        exit 0
        ;;
    --patch)
        patch_firewall_rules
        exit $?
        ;;
    --rebuild)
        rebuild_killswitch_firewall
        exit $?
        ;;
    --audit|"")
        audit_firewall
        exit $?
        ;;
    *)
        audit_firewall
        exit $?
        ;;
esac
