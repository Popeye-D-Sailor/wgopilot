#!/bin/sh
# ==============================================================================
# Helper: Maintenance Hangar & Automated Self-Healing Repair Wizard
# Restores firewall rules, validates vault keys, recalibrates DNS/subnets,
# queries recommended servers, and recovers WireGuard tunnel connectivity.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

_repair_fail_actions() {
    is_interactive_tty || return 1
    next_actions \
        "K|🔑 Key & Token Manager" \
        "A|🩺 Self-Analyzer (Auto-Fix)" \
        "B|💾 Restore Backup" \
        "R|🔄 Retry Repair"
    case "$NEXT_ACT" in
        k) launch_tool settings-vault; return $? ;;
        a) launch_tool diag-analyzer; return $? ;;
        b) launch_tool backup-main; return $? ;;
        r) repair_vpn_wizard; return $? ;;
        00) return 99 ;;
    esac
    return 0
}

repair_vpn_wizard() {
    clear_screen
    hr
    echo "   🛠️  MAINTENANCE HANGAR (REPAIR) 🛠️   "
    hr
    echo "Calibrating tunnel & restoring flight..."
    echo ""

    if ! acquire_wgopilot_lock "repair" 5; then
        echo "⚠️ Repair locked: operation in progress."
        return 1
    fi
    trap 'release_wgopilot_lock; exit 130' INT TERM
    trap 'release_wgopilot_lock' EXIT

    if command -v recover_system_state >/dev/null 2>&1; then
        recover_system_state --full >/dev/null 2>&1
    fi
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov="${PROVIDER:-nordvpn}"

    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        echo "🕶️  Cover Mode active — VPN stanzas,"
        echo "    firewall & Vault keys are masked."
        echo "    Exit Cover Mode before Repair."
        release_wgopilot_lock
        is_interactive_tty && pause "Press Enter to return..."
        return 0
    fi

    local _act_tp=$(get_config_value "ACTIVE_TUNNEL_PROTO" "")
    local _tun_tp=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
    local _is_ovpn_mode=0
    if [ "$_act_tp" = "ovpn" ] || is_ovpn_active; then
        _is_ovpn_mode=1
    else
        case "$_tun_tp" in
            openvpn*) _is_ovpn_mode=1 ;;
        esac
    fi

    if [ "$_is_ovpn_mode" -eq 1 ]; then
        echo "🔧 OpenVPN®: Repairing tun_ovpn..."
        echo "1. Checking OpenVPN® & kernel TUN..."
        if ! command -v openvpn >/dev/null 2>&1; then
            echo "❌ OpenVPN binary is not installed."
            echo "   Install via Option 4 -> Protocol."
            release_wgopilot_lock
            _repair_fail_actions
            return $?
        fi
        if [ ! -c /dev/net/tun ] && ! lsmod 2>/dev/null | grep -q '^tun '; then
            echo "❌ /dev/net/tun missing (kmod-tun)."
            release_wgopilot_lock
            _repair_fail_actions
            return $?
        fi

        echo "2. Checking .ovpn & Vault credentials..."
        local _ov_base="${OVPN_CONFIG_DIR:-/etc/wgopilot/ovpn_config}"
        local _ov_req=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
        local _ov_path=""
        if [ -n "$_ov_req" ]; then
            _ov_path=$(find "$_ov_base" -type f -name "$(basename "$_ov_req")" 2>/dev/null | head -n1)
        fi
        [ -z "$_ov_path" ] && _ov_path=$(find "$_ov_base" -type f -name "*.ovpn" 2>/dev/null | head -n1)
        if [ -z "$_ov_path" ] || [ ! -f "$_ov_path" ]; then
            echo "❌ No .ovpn profile found in ${_ov_base}."
            release_wgopilot_lock
            _repair_fail_actions
            return $?
        fi
        if grep -q '^[[:space:]]*auth-user-pass' "$_ov_path" 2>/dev/null; then
            local _ov_prof_prov=$(basename "$(dirname "$_ov_path")")
            local _has_ov_cred=0
            if vault_has_secret "ovpn_${_ov_prof_prov}_user" && vault_has_secret "ovpn_${_ov_prof_prov}_pass"; then
                _has_ov_cred=1
            elif vault_has_secret "ovpn_${prov}_user" && vault_has_secret "ovpn_${prov}_pass"; then
                _has_ov_cred=1
            fi
            if [ "$_has_ov_cred" -eq 0 ]; then
                echo "❌ Missing OpenVPN® creds in Vault"
                printf '%s\n' "   for '${prov}'." | fold -s -w 42
                echo "   Configure credentials via $(nav_hint keys)."
                release_wgopilot_lock
                _repair_fail_actions
                return $?
            fi
        fi

        echo "3. Restoring VPN zone & tun_ovpn..."
        ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
        ensure_wan_dns_route
        if command -v ensure_ovpn_firewall_binding >/dev/null 2>&1; then
            ensure_ovpn_firewall_binding
        else
            local _vz_sec=$(detect_vpn_firewall_zone_section 2>/dev/null)
            _vz_sec="${_vz_sec:-wgopilot}"
            if [ "$(uci -q get network.tun_ovpn 2>/dev/null)" != "interface" ]; then
                uci set network.tun_ovpn=interface 2>/dev/null
                uci set network.tun_ovpn.proto='none' 2>/dev/null
                uci set network.tun_ovpn.device='tun_ovpn' 2>/dev/null
                uci_commit_if_changed network
            fi
            local _ov_fw_chg=0
            local _ov_devs=$(uci -q get "firewall.${_vz_sec}.device" 2>/dev/null)
            local _ov_nets=$(uci -q get "firewall.${_vz_sec}.network" 2>/dev/null)
            if ! echo " $_ov_devs " | grep -q " tun_ovpn "; then
                uci -q add_list "firewall.${_vz_sec}.device=tun_ovpn" 2>/dev/null
                _ov_fw_chg=1
            fi
            if ! echo " $_ov_nets " | grep -q " tun_ovpn "; then
                uci -q add_list "firewall.${_vz_sec}.network=tun_ovpn" 2>/dev/null
                _ov_fw_chg=1
            fi
            [ "$_ov_fw_chg" -eq 1 ] && commit_firewall >/dev/null 2>&1
        fi
        local sys_conflicts
        sys_conflicts=$(check_system_conflicts)
        if [ -n "$sys_conflicts" ]; then
            echo "   ⚠️ Interoperability notice:"
            print_system_conflicts compact
        fi

        echo "4. Restarting OpenVPN® (tun_ovpn)..."
        local _stealth_fb=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
        local backup_h="${HELPERS_DIR}/backup_manager.sh"
        [ -f "$backup_h" ] && "$backup_h" --auto-backup 2>/dev/null
        release_wgopilot_lock
        local _ov_prof_name=$(basename "$_ov_path")
        local _ov_rst_rc=1
        if [ "$_stealth_fb" = "1" ]; then
            WGOPILOT_STEALTH_FALLBACK=1 sh "${HELPERS_DIR}/openvpn_engine.sh" --restart "$_ov_prof_name" >/dev/null 2>&1
            _ov_rst_rc=$?
        else
            sh "${HELPERS_DIR}/openvpn_engine.sh" --restart "$_ov_prof_name" >/dev/null 2>&1
            _ov_rst_rc=$?
        fi

        if [ "$_ov_rst_rc" -eq 0 ] && is_ovpn_active; then
            echo ""
            hr
            echo "  🎉 CLEARED FOR TAKEOFF! FLIGHT NOMINAL  "
            hr
            echo " Profile     : ${_ov_prof_name}"
            echo " Runway (VPN): 🟢 Clear (tun_ovpn active)"
            local exit_ip=$(get_public_ip 4)
            [ -n "$exit_ip" ] && echo " VPN Exit IP : $exit_ip"
            if [ "${KILL_SWITCH:-0}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
                set_killswitch_state 1
                echo " Cabin Seal (KS): 🟢 Sealed (Strict)"
            fi
            hr
            if is_interactive_tty; then
                next_actions "V|🛡️  Verify (Leak test)"
                case "$NEXT_ACT" in
                    v) launch_tool leak-test; return $? ;;
                    00) return 99 ;;
                esac
            fi
            return 0
        else
            echo ""
            hr
            echo "   ⚠️ REPAIR INCOMPLETE: RUNWAY CLOSED    "
            hr
            echo " OpenVPN® (tun_ovpn) could not establish"
            echo " a connection. Please verify:"
            echo "   • VPN subscription & .ovpn profile"
            echo "   • OpenVPN credentials ($(nav_hint keys))"
            hr
            _repair_fail_actions
            return $?
        fi
    fi

    if ! is_provider_automated "$prov"; then
        echo "🔧 Static Mode: Recovering .conf..."
        local act_prof=$(get_active_session_var "ACTIVE_PROFILE")
        if [ -n "$act_prof" ]; then
            local match_conf=$(find "$CONFIG_DIR" -type f ! -path '*/inbound_server/*' ! -path '*/standby/*' \( -iname "${act_prof}.conf" -o -iname "${act_prof}" \) 2>/dev/null | head -n1)
            if [ -n "$match_conf" ] && [ -f "$match_conf" ]; then
                echo "1. Clearing tarmac (LAN firewall)..."
                ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                ensure_wan_dns_route

                echo "2. Re-applying static profile: $(basename "$match_conf")..."
                release_wgopilot_lock
                "${HELPERS_DIR}/config_picker.sh" --connect "$match_conf"
                pause "Press Enter to return..."
                return $?
            fi
        fi
        echo "⚠️ No active static .conf profile found."
        echo "Select & activate a config in Option 3."
        release_wgopilot_lock
        pause "Press Enter to return..."
        return 0
    fi

    # Step 1: Clearing tarmac (unblocking LAN firewall)
    echo "1. Clearing tarmac (LAN firewall)..."
    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
    ensure_wan_dns_route
    local sys_conflicts
    sys_conflicts=$(check_system_conflicts)
    if [ -n "$sys_conflicts" ]; then
        echo "   ⚠️ Interoperability notice:"
        print_system_conflicts compact
    fi

    # Step 2: Calibrating flight key (vault)
    echo "2. Calibrating flight key (vault)..."
    local priv_key=""
    if vault_has_secret "$prov"; then
        priv_key=$(vault_get_secret "$prov")
    fi

    if ! is_wireguard_private_key_valid "$priv_key"; then
        # Check fallback provider
        local alt_prov="nordvpn"
        [ "$prov" = "nordvpn" ] && alt_prov="surfshark"
        if vault_has_secret "$alt_prov"; then
            local alt_key=$(vault_get_secret "$alt_prov")
            if is_wireguard_private_key_valid "$alt_key"; then
                local do_switch=0
                if is_interactive_tty; then
                    if confirm_prompt "Current provider ($prov) key missing. Switch to $alt_prov?" "y"; then
                        do_switch=1
                    fi
                fi
                if [ $do_switch -eq 1 ]; then
                    echo "   Switching to available flight: $alt_prov"
                    prov="$alt_prov"
                    priv_key="$alt_key"
                    set_config_value "PROVIDER" "$alt_prov"
                    set_active_session_var "ACTIVE_PROVIDER" "$alt_prov"
                    persist_active_session >/dev/null 2>&1 || true
                    rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_settings.cache 2>/dev/null
                    if [ "$(get_config_value "GATE_SELECT" "pool")" = "pool" ] && ! provider_supports_pools "$alt_prov"; then
                        set_config_value "GATE_SELECT" "server"
                    fi
                else
                    echo "   Skipping fallback switch to $alt_prov in non-interactive/unconfirmed mode."
                fi
            fi
            unset -v alt_key
        fi
    fi

    if ! is_wireguard_private_key_valid "$priv_key"; then
        echo "❌ No valid private key in vault for '$prov'."
        echo "   Configure key via $(nav_hint keys)."
        unset -v priv_key
        release_wgopilot_lock
        _repair_fail_actions
        return $?
    fi

    # Step 3: Tuning navigation (DNS & subnets)
    echo "3. Tuning navigation (DNS & subnets)..."
    local prov_script="${HELPERS_DIR}/providers/${prov}.sh"
    [ ! -f "$prov_script" ] && prov_script=$(get_provider_script)

    local p_ip=$(sh "$prov_script" get_default_client_ip 2>/dev/null)
    if [ "$(get_ipv6_mode)" = "tunnel" ]; then
        local p_ip6=$(sh "$prov_script" get_default_client_ipv6 2>/dev/null)
        [ -n "$p_ip6" ] && p_ip="${p_ip} ${p_ip6}"
    fi
    local cfg_ip=$(get_config_value "INTERNAL_IP" "")
    [ -n "$cfg_ip" ] && p_ip="$cfg_ip"
    local p_port=$(sh "$prov_script" get_default_port 2>/dev/null)
    p_port=${p_port:-51820}

    if [ "$(uci -q get network.${iface} 2>/dev/null)" != "interface" ]; then
        uci set network.${iface}=interface
    fi
    if [ "$(uci -q get network.${iface}.proto 2>/dev/null)" != "wireguard" ] && [ "$(uci -q get network.${iface}.proto 2>/dev/null)" != "amneziawg" ]; then
        uci set network.${iface}.proto='wireguard'
    fi
    [ -z "$(uci -q get network.${iface}.mtu 2>/dev/null)" ] && uci set network.${iface}.mtu="$(get_config_value "MTU" "${DEFAULT_WG_MTU:-1350}")"
    uci set network.${iface}.private_key="$priv_key"
    local client_pubkey=""
    command -v wg >/dev/null 2>&1 && client_pubkey=$(printf '%s' "$priv_key" | wg pubkey 2>/dev/null)
    unset -v priv_key
    uci -q delete network.${iface}.addresses
    if [ -n "$p_ip" ]; then
        for _a in $p_ip; do
            uci add_list network.${iface}.addresses="$_a"
        done
    fi
    apply_dns_settings "$prov" "" 0 >/dev/null 2>&1
    uci -q delete network.${iface}.disabled
    uci commit network

    # Step 4: Plotting optimal flight path
    echo "4. Plotting optimal flight path..."
    local rec_out=$(sh "$prov_script" get_recommended 2>/dev/null)
    local r_host=$(echo "$rec_out" | grep '^HOSTNAME=' | head -n1 | cut -d'=' -f2-)
    local r_ip=$(echo "$rec_out" | grep '^IP=' | head -n1 | cut -d'=' -f2-)
    local r_port=$(echo "$rec_out" | grep '^PORT=' | head -n1 | cut -d'=' -f2-)
    local r_pk=$(echo "$rec_out" | grep '^PUBKEY=' | head -n1 | cut -d'=' -f2-)
    local r_city=$(echo "$rec_out" | grep '^CITY=' | head -n1 | cut -d'=' -f2-)

    local target_host="${r_host:-$r_ip}"
    local target_port="${r_port:-$p_port}"

    if [ "$(provider_cap "$prov" needs_key_registration "0")" = "1" ] && [ -n "${r_ip:-$target_host}" ] && { [ -z "$r_pk" ] || [ "$r_pk" = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; }; then
        if [ -n "$client_pubkey" ]; then
            local _reg_script="${PROVIDERS_DIR}/${prov}.sh"
            [ -f "$_reg_script" ] || _reg_script="$prov_script"
            local _reg_out _reg_sk _reg_pip _reg_sip _reg_prt
            _reg_out=$(sh "$_reg_script" register_server_key "${r_ip:-$target_host}" "" "$client_pubkey" 2>/dev/null)
            _reg_sk=$(echo "$_reg_out" | grep '^SERVER_KEY=' | head -n1 | cut -d'=' -f2-)
            _reg_pip=$(echo "$_reg_out" | grep '^PEER_IP=' | head -n1 | cut -d'=' -f2-)
            _reg_sip=$(echo "$_reg_out" | grep '^SERVER_IP=' | head -n1 | cut -d'=' -f2-)
            _reg_prt=$(echo "$_reg_out" | grep '^PORT=' | head -n1 | cut -d'=' -f2-)
            if [ -n "$_reg_sk" ]; then
                r_pk="$_reg_sk"
                [ -n "$_reg_sip" ] && target_host="$_reg_sip"
                [ -n "$_reg_prt" ] && target_port="$_reg_prt"
                if [ -n "$_reg_pip" ]; then
                    case "$_reg_pip" in
                        */*) uci set network.${iface}.addresses="$_reg_pip" ;;
                        *)   uci set network.${iface}.addresses="${_reg_pip}/32" ;;
                    esac
                    uci commit network
                fi
            fi
        fi
    fi

    if [ -z "$target_host" ] || [ -z "$r_pk" ] || [ "$r_pk" = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
        # 1. Check Warm Standby peer if it belongs to the active provider
        if [ -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" ]; then
            local sb_p=$(grep '^STANDBY_PROVIDER=' "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            local sb_h=$(grep '^STANDBY_HOST=' "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            local sb_ip=$(grep '^STANDBY_IP=' "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            local sb_pk=$(grep '^STANDBY_PUBKEY=' "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            local sb_pt=$(grep '^STANDBY_PORT=' "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            if { [ -z "$sb_p" ] || [ "$sb_p" = "$prov" ]; } && [ -n "${sb_ip:-$sb_h}" ] && [ -n "$sb_pk" ] && [ "$sb_pk" != "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
                echo "⚠️ API offline. Using Warm Standby..."
                target_host="${sb_ip:-$sb_h}"
                r_pk="$sb_pk"
                [ -n "$sb_pt" ] && target_port="$sb_pt"
            fi
        fi
        # 2. Check saved .conf files for the active provider
        if [ -z "$target_host" ] || [ -z "$r_pk" ] || [ "$r_pk" = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
            local saved_cf=$(find "${CONFIG_DIR:-/etc/wgopilot/wg_config}/${prov}" -type f -name "*.conf" 2>/dev/null | head -n1)
            if [ -n "$saved_cf" ] && [ -f "$saved_cf" ]; then
                local cf_ep=$(grep -i '^[[:space:]]*Endpoint' "$saved_cf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d ' \t\r')
                local cf_pk=$(grep -i '^[[:space:]]*PublicKey' "$saved_cf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d ' \t\r')
                local cf_h=$(parse_endpoint_host "$cf_ep")
                local cf_pt=$(parse_endpoint_port "$cf_ep")
                if [ -n "$cf_h" ] && [ -n "$cf_pk" ] && [ "$cf_pk" != "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
                    echo "⚠️ Provider API offline. Recovering via saved profile ($(basename "$saved_cf"))..."
                    target_host="$cf_h"
                    r_pk="$cf_pk"
                    [ -n "$cf_pt" ] && target_port="$cf_pt"
                fi
            fi
        fi
        # 3. Check current UCI peer configuration on network.${iface} / @wireguard_${iface}[0] / @amneziawg_${iface}[0]
        if [ -z "$target_host" ] || [ -z "$r_pk" ] || [ "$r_pk" = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
            local prev_ep=$(get_uci_wg_peer_opt "$iface" "endpoint_host")
            local prev_pk=$(get_uci_wg_peer_opt "$iface" "public_key")
            if [ -n "$prev_ep" ] && [ -n "$prev_pk" ] && [ "$prev_pk" != "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]; then
                echo "⚠️ Provider API offline. Retaining existing UCI peer ($prev_ep)..."
                target_host="$prev_ep"
                r_pk="$prev_pk"
                local prev_pt=$(get_uci_wg_peer_opt "$iface" "endpoint_port")
                [ -n "$prev_pt" ] && target_port="$prev_pt"
            else
                echo "❌ API unreachable & no cached peer"
                echo "   key available for '$prov'."
                release_wgopilot_lock
                _repair_fail_actions
                return $?
            fi
        fi
    fi

    # Step 5: Igniting tunnel engines
    echo "5. Igniting tunnel engines (ifup)..."
    local backup_h="${HELPERS_DIR}/backup_manager.sh"
    [ -f "$backup_h" ] && "$backup_h" --auto-backup 2>/dev/null
    release_wgopilot_lock
    apply_endpoint_config "$target_host" "$target_port" "$r_pk" "${r_city:-$target_host}"

    # Step 6: Requesting runway clearance
    echo "6. Requesting runway clearance..."
    sleep 3
    local pk_check=$(get_uci_wg_peer_opt "$iface" "public_key")
    local hs=$(get_handshake_age "$pk_check" "$iface")

    if [ "$hs" -ge 0 ] && [ "$hs" -le 60 ]; then
        echo ""
        hr
        echo "  🎉 CLEARED FOR TAKEOFF! FLIGHT NOMINAL  "
        hr
        echo " Destination : ${r_city:-$target_host}"
        echo " Runway (VPN): 🟢 Clear (Handshake ${hs}s)"

        local exit_ip=$(get_public_ip 4)
        [ -n "$exit_ip" ] && echo " VPN Exit IP : $exit_ip"

        # Re-engage kill switch if configured
        if [ "${KILL_SWITCH:-0}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
            set_killswitch_state 1
            echo " Cabin Seal (KS): 🟢 Sealed (Strict)"
        fi
        hr
        if is_interactive_tty; then
            next_actions "V|🛡️  Verify (Leak test)"
            case "$NEXT_ACT" in
                v) launch_tool leak-test; return $? ;;
                00) return 99 ;;
            esac
        fi
        return 0
    else
        echo ""
        hr
        echo "   ⚠️ REPAIR INCOMPLETE: RUNWAY CLOSED    "
        hr
        if [ "$(get_killswitch_status 2>/dev/null)" = "1" ]; then
            echo " Kill Switch is ACTIVE (LAN->WAN sealed"
            echo " to prevent leaks). Please verify:"
        else
            echo " Network left in PERMISSIVE mode (Kill"
            echo " Switch OFF). Please verify:"
        fi
        echo "   • VPN subscription status"
        echo "   • Private key ($(nav_hint keys))"
        hr
        _repair_fail_actions
        return $?
    fi
}

case "$(basename "$0")" in
    repair_wizard.sh|*repair_wizard*)
        case "$1" in
            --recover-state|--auto-heal)
                recover_system_state "${2:---full}"
                exit $?
                ;;
            --recover-json)
                recover_system_state --json
                exit $?
                ;;
        esac
        repair_vpn_wizard "$@"
        exit $?
        ;;
esac

