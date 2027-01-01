#!/bin/sh
# ==============================================================================
# Helper: Global Settings & Configuration Manager
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

trap 'rm -f /tmp/wgopilot_picked_loc.$$.txt 2>/dev/null' EXIT
trap 'rm -f /tmp/wgopilot_picked_loc.$$.txt 2>/dev/null; exit 130' INT TERM HUP

apply_adv_setting() {
    local k="$1"
    local v="$2"
    local out
    out=$("${HELPERS_DIR}/settings_api.sh" --set "$k" "$v" 2>/dev/null)
    local msg=$(printf '%s\n' "$out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
    if printf '%s\n' "$out" | grep -q '"status":"ok"'; then
        if type wrap_banner_line >/dev/null 2>&1; then
            wrap_banner_line "${msg:-Saved}" 38 "✓ " "  "
        else
            printf '%s\n' "✓ ${msg:-Saved}" | fold -s -w 42
        fi
        return 0
    else
        if type wrap_banner_line >/dev/null 2>&1; then
            wrap_banner_line "${msg:-Invalid input}" 38 "❌ " "   "
        else
            printf '%s\n' "❌ ${msg:-Invalid input}" | fold -s -w 42
        fi
        return 1
    fi
}

advanced_ports_routing_menu() {
    while true; do
        load_config
        clear_screen
        local a_ep=$(get_config_value "WG_ENDPOINT_PORT" "auto")
        local a_lp=$(get_config_value "WG_LISTEN_PORT" "auto")
        local a_fwm=$(get_config_value "WG_FWMARK" "none")
        local a_aips=$(get_config_value "ALLOWED_IPS_OVERRIDE" "0.0.0.0/0")
        local a_raips=$(get_config_value "ROUTE_ALLOWED_IPS" "1")
        local a_psk=$(get_config_value "WG_PRESHARED_KEY" "")
        local a_met=$(get_config_value "WG_METRIC" "auto")
        local a_nhr=$(get_config_value "WG_NOHOSTROUTE" "0")
        local uci_fo=$(uci -q get firewall.@defaults[0].flow_offloading)
        local uci_fo_hw=$(uci -q get firewall.@defaults[0].flow_offloading_hw)
        local a_fo_disp="⚪ Off"
        if [ "$uci_fo" = "1" ]; then
            if [ "$uci_fo_hw" = "1" ]; then a_fo_disp="🟢 HW+SW"; else a_fo_disp="🟢 SW"; fi
        fi
        local uci_ps=$(uci -q get network.globals.packet_steering)
        local a_ps=$(get_config_value "PACKET_STEERING" "0")
        [ "${uci_ps:-0}" -ge 1 ] 2>/dev/null && a_ps="1"

        local t1="[=]"; [ -n "$a_ep" ] && [ "$a_ep" != "auto" ] && t1="[*]"
        local t2="[=]"; [ -n "$a_lp" ] && [ "$a_lp" != "auto" ] && t2="[*]"
        local t3="[=]"; [ -n "$a_fwm" ] && [ "$a_fwm" != "none" ] && t3="[*]"
        local t4="[=]"; [ -n "$a_aips" ] && [ "$a_aips" != "0.0.0.0/0" ] && t4="[*]"
        local t5="[=]"; [ "$a_raips" = "0" ] && t5="[*]"
        local t6="[=]"; [ -n "$a_psk" ] && t6="[*]"
        local t7="[=]"; { { [ -n "$a_met" ] && [ "$a_met" != "auto" ]; } || [ "$a_nhr" = "1" ]; } && t7="[*]"
        local t8="[=]"; [ "$uci_fo" = "1" ] && t8="[*]"
        local t9="[=]"; [ "$a_ps" = "1" ] && t9="[*]"

        hr
        echo "  🔌  PORTS, ROUTING & PEER OVERRIDES 🔌  "
        hr
        echo "📍 Settings > Advanced > Ports & Routing"
        echo " [=] Recommended Default  [*] Custom"
        echo_last_msg
        hd
        echo "  1) ${t1} Remote Port   : ${a_ep:-auto}"
        echo "  2) ${t2} Listen Port   : ${a_lp:-auto}"
        echo "  3) ${t3} Tunnel fwmark : ${a_fwm:-none}"
        echo "  4) ${t4} AllowedIPs    : $(printf '%s' "${a_aips:-0.0.0.0/0}" | cut -c1-17)"
        echo "  5) ${t5} Route Allowed : $([ "$a_raips" = "0" ] && echo "⚪ Off" || echo "🟢 On")"
        echo "  6) ${t6} Quantum PSK   : $([ -n "$a_psk" ] && echo "🟢 Active" || echo "⚪ None")"
        echo "  7) ${t7} Metric/NoRt: ${a_met:-auto}/$([ "$a_nhr" = "1" ] && echo "On" || echo "Off")" | cut -c1-42
        echo "  8) ${t8} Flow Offload  : ${a_fo_disp}"
        echo "  9) ${t9} Packet Steer  : $([ "$a_ps" = "1" ] && echo "🟢 On" || echo "⚪ Off")"
        hd
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-9, 00, ?]: "
        local SUB_OPT="" V="" V2=""
        if ! read_choice SUB_OPT; then return 0; fi
        case "$SUB_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "advanced"
                ;;
            1) printf "Remote UDP Port [1-65535, auto]: "; read_choice V || return 0; apply_adv_setting WG_ENDPOINT_PORT "$V"; pause ;;
            2) printf "Local Listen Port [1024-65535, auto]: "; read_choice V || return 0; apply_adv_setting WG_LISTEN_PORT "$V"; pause ;;
            3) printf "Tunnel fwmark [e.g. 0xca6c, none]: "; read_choice V || return 0; apply_adv_setting WG_FWMARK "$V"; pause ;;
            4) printf "AllowedIPs CIDR [e.g. 0.0.0.0/0, auto]: "; read_choice V || return 0; apply_adv_setting ALLOWED_IPS_OVERRIDE "$V"; pause ;;
            5) if [ "$a_raips" = "0" ]; then apply_adv_setting ROUTE_ALLOWED_IPS 1; else apply_adv_setting ROUTE_ALLOWED_IPS 0; fi; pause ;;
            6) printf "PSK (44-char base64, or 'clear'): "; read_choice V || return 0; apply_adv_setting WG_PRESHARED_KEY "$V"; pause ;;
            7)
                printf "Interface Metric [0-65535, auto]: "; read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting WG_METRIC "$V"
                printf "Suppress /32 host route [0=off, 1=on]: "; read_choice V2 || return 0
                [ -n "$V2" ] && apply_adv_setting WG_NOHOSTROUTE "$V2"
                pause
                ;;
            8)
                if [ -s /etc/wgopilot_domains.conf ] || [ -s /etc/wgopilot_devices.conf ] || [ -s /etc/wgopilot_devices_vpn.conf ]; then
                    echo "⚠️ Note: Flow Offloading can bypass fwmark"
                    echo "   0x100 split-tunnel marking (0=off rec)."
                fi
                printf "Flow Offload [0=off, 1=sw, 2=hw]: "; read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting FLOW_OFFLOADING "$V"
                pause
                ;;
            9)
                if [ "$a_ps" = "1" ]; then apply_adv_setting PACKET_STEERING 0; else apply_adv_setting PACKET_STEERING 1; fi
                pause
                ;;
            00) return 99 ;;
            0|q|Q) return 0 ;;
        esac
    done
}

advanced_dns_firewall_menu() {
    while true; do
        load_config
        clear_screen
        local a_dh=$(get_config_value "DNS_HIJACK" "0")
        local a_dot=$(get_config_value "BLOCK_DOT_DOH" "0")
        local a_quic=$(get_config_value "BLOCK_QUIC" "0")
        local a_mf=$(get_config_value "MTU_FIX" "1")
        local a_ttl=$(get_config_value "TTL_SPOOF" "0")
        local a_ram=$(get_config_value "MAX_RAM_PCT" "80")
        local a_ext=$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "none")

        local t1="[=]"; [ "$a_dh" = "1" ] && t1="[*]"
        local t2="[=]"; [ "$a_dot" = "1" ] && t2="[*]"
        local t3="[=]"; [ "$a_quic" = "1" ] && t3="[*]"
        local t4="[=]"; [ "$a_mf" = "0" ] && t4="[*]"
        local t5="[=]"; [ "${a_ttl:-0}" -gt 0 ] 2>/dev/null && t5="[*]"
        local t6="[=]"; [ "${a_ram:-80}" != "80" ] && t6="[*]"
        local t7="[=]"; [ -n "$a_ext" ] && [ "$a_ext" != "none" ] && t7="[*]"

        hr
        echo "  🛡️  FIREWALL, DNS & ANTI-THROTTLING 🛡️  "
        hr
        echo "📍 Settings > Advanced > Firewall & DNS"
        echo " [=] Recommended Default  [*] Custom"
        echo_last_msg
        hd
        echo "  1) ${t1} Port 53 Hijack: $([ "$a_dh" = "1" ] && echo "🟢 Hijack" || echo "⚪ Off")"
        echo "  2) ${t2} Block DoT/DoH : $([ "$a_dot" = "1" ] && echo "🟢 On (853)" || echo "⚪ Off")"
        echo "  3) ${t3} Block QUIC    : $([ "$a_quic" = "1" ] && echo "🟢 Blocked" || echo "⚪ Off")"
        echo "  4) ${t4} MSS Clamping  : $([ "$a_mf" = "0" ] && echo "⚪ Off" || echo "🟢 On")"
        echo "  5) ${t5} TTL Spoofing  : $([ "${a_ttl:-0}" -gt 0 ] 2>/dev/null && echo "🟢 TTL=${a_ttl}" || echo "⚪ Off")"
        echo "  6) ${t6} Max RAM Cap   : ${a_ram:-80}%"
        echo "  7) ${t7} Transport TUN : ${a_ext:-none}"
        hd
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-7, 00, ?]: "
        local SUB_OPT="" V=""
        if ! read_choice SUB_OPT; then return 0; fi
        case "$SUB_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "advanced"
                ;;
            1) if [ "$a_dh" = "1" ]; then apply_adv_setting DNS_HIJACK 0; else apply_adv_setting DNS_HIJACK 1; fi; pause ;;
            2) if [ "$a_dot" = "1" ]; then apply_adv_setting BLOCK_DOT_DOH 0; else apply_adv_setting BLOCK_DOT_DOH 1; fi; pause ;;
            3) if [ "$a_quic" = "1" ]; then apply_adv_setting BLOCK_QUIC 0; else apply_adv_setting BLOCK_QUIC 1; fi; pause ;;
            4) if [ "$a_mf" = "0" ]; then apply_adv_setting MTU_FIX 1; else apply_adv_setting MTU_FIX 0; fi; pause ;;
            5)
                echo "TTL [0=off/def, 64, 65, 128]"
                printf "Outbound TTL [curr %s]: " "${a_ttl:-0}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting TTL_SPOOF "$V"
                pause
                ;;
            6)
                echo "Max Router RAM Cap [50-90%, def 80%]"
                printf "RAM Cap %% [curr %s%%]: " "${a_ram:-80}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting MAX_RAM_PCT "$V"
                pause
                ;;
            7)
                printf "Transport TUN Dev [none, tun0, tun1]: "
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting EXTERNAL_TRANSPORT_IFACE "$V"
                pause
                ;;
            00) return 99 ;;
            0|q|Q) return 0 ;;
        esac
    done
}

advanced_watchdog_logs_menu() {
    while true; do
        load_config
        clear_screen
        local a_hs=$(get_config_value "HANDSHAKE_TIMEOUT" "180")
        local a_wd=$(get_config_value "ENDPOINT_WATCHDOG" "1")
        local a_rot=$(get_config_value "ROTATE_SCHEDULE" "off")
        local a_sg=$(get_config_value "STREAM_GUARD_KBPS" "1500")
        local a_h1=$(get_config_value "HOOK_POST_UP" "")
        local a_h2=$(get_config_value "HOOK_POST_DOWN" "")
        local a_h3=$(get_config_value "HOOK_PORT_CHANGE" "")
        local a_idle=$(get_config_value "IDLE_LOCK_MINUTES" "15")
        local a_logret=$(get_config_value "LOG_RETENTION" "7d")
        local a_sysm=$(get_config_value "SYSLOG_MIRROR" "1")

        local t1="[=]"; [ "${a_hs:-180}" != "180" ] && t1="[*]"
        local t2="[=]"; [ "$a_wd" = "0" ] && t2="[*]"
        local t3="[=]"; [ "${a_rot:-off}" != "off" ] && t3="[*]"
        local t4="[=]"; [ "${a_sg:-1500}" != "1500" ] && t4="[*]"
        local t5="[=]"; { [ -n "$a_h1" ] || [ -n "$a_h2" ] || [ -n "$a_h3" ]; } && t5="[*]"
        local t6="[=]"; [ "${a_idle:-15}" != "15" ] && t6="[*]"
        local t7="[=]"; { [ "${a_logret:-7d}" != "7d" ] || [ "${a_sysm:-1}" != "1" ]; } && t7="[*]"

        hr
        echo " ✈️  WATCHDOG, ROTATION, LOGS & HOOKS ✈️ "
        hr
        echo "📍 Settings > Advanced > Watchdog & Logs"
        echo " [=] Recommended Default  [*] Custom"
        echo_last_msg
        hd
        echo "  1) ${t1} Handshake T/O : ${a_hs:-180}s"
        echo "  2) ${t2} DDNS Watchdog : $([ "$a_wd" = "0" ] && echo "⚪ Off" || echo "🟢 Enabled")"
        echo "  3) ${t3} IP Rotation   : ${a_rot:-off}"
        echo "  4) ${t4} Stream Guard  : ${a_sg:-1500} KB/s"
        echo "  5) ${t5} Event Hooks   : $([ "$t5" = "[*]" ] && echo "🟢 Custom" || echo "⚪ None")"
        echo "  6) ${t6} Idle Auto-Lock: ${a_idle:-15}m"
        echo "  7) ${t7} Logs & Syslog : ${a_logret:-7d}/$([ "$a_sysm" = "0" ] && echo "Off" || echo "On")"
        hd
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-7, 00, ?]: "
        local SUB_OPT="" V="" V2="" H1="" H2="" H3=""
        if ! read_choice SUB_OPT; then return 0; fi
        case "$SUB_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "advanced"
                ;;
            1)
                echo "Handshake Timeout [60-600s, def 180s]"
                printf "Timeout s [curr %ss]: " "${a_hs:-180}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting HANDSHAKE_TIMEOUT "$V"
                pause
                ;;
            2) if [ "$a_wd" = "0" ]; then apply_adv_setting ENDPOINT_WATCHDOG 1; else apply_adv_setting ENDPOINT_WATCHDOG 0; fi; pause ;;
            3)
                echo "IP Rotation [off(def), daily, weekly]"
                printf "Schedule [curr %s]: " "${a_rot:-off}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting ROTATE_SCHEDULE "$V"
                pause
                ;;
            4)
                echo "Stream Guard [0=off,100-100000,def 1500]"
                printf "KB/s [curr %s]: " "${a_sg:-1500}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting STREAM_GUARD_KBPS "$V"
                pause
                ;;
            5)
                echo "Allowed hook directories:"
                echo " /etc/wgopilot/ or /usr/share/wgopilot/"
                printf "Post-Up Hook [Enter skip, - clear]: "; read_choice H1 || return 0
                [ -n "$H1" ] && apply_adv_setting HOOK_POST_UP "$H1"
                printf "Post-Down Hook [Enter skip, - clear]: "; read_choice H2 || return 0
                [ -n "$H2" ] && apply_adv_setting HOOK_POST_DOWN "$H2"
                printf "Port Hook [Enter skip, - clear]: "; read_choice H3 || return 0
                [ -n "$H3" ] && apply_adv_setting HOOK_PORT_CHANGE "$H3"
                pause
                ;;
            6)
                echo "Idle Lock min [0=off,5,15(def),30,60]"
                printf "Minutes [curr %sm]: " "${a_idle:-15}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting IDLE_LOCK_MINUTES "$V"
                pause
                ;;
            7)
                echo "Log Retention: 24h, 7d, 30d, 365d, reboot"
                printf "Retention [Enter keep %s]: " "${a_logret:-7d}"
                read_choice V || return 0
                [ -n "$V" ] && apply_adv_setting LOG_RETENTION "$V"
                printf "Syslog Mirror [1=on, 0=off, Enter keep]: "
                read_choice V2 || return 0
                [ -n "$V2" ] && apply_adv_setting SYSLOG_MIRROR "$V2"
                pause
                ;;
            00) return 99 ;;
            0|q|Q) return 0 ;;
        esac
    done
}

advanced_menu() {
    while true; do
        load_config
        clear_screen
        local c1="[=]" c2="[=]" c3="[=]"
        local uci_fo=$(uci -q get firewall.@defaults[0].flow_offloading)
        local uci_ps=$(uci -q get network.globals.packet_steering)
        local a_ps=$(get_config_value "PACKET_STEERING" "0")
        [ "${uci_ps:-0}" -ge 1 ] 2>/dev/null && a_ps="1"
        if [ -n "$(get_config_value "WG_ENDPOINT_PORT" "")" ] || \
           [ -n "$(get_config_value "WG_LISTEN_PORT" "")" ] || \
           [ -n "$(get_config_value "WG_FWMARK" "")" ] || \
           [ -n "$(get_config_value "ALLOWED_IPS_OVERRIDE" "")" ] || \
           [ "$(get_config_value "ROUTE_ALLOWED_IPS" "1")" = "0" ] || \
           [ -n "$(get_config_value "WG_PRESHARED_KEY" "")" ] || \
           [ -n "$(get_config_value "WG_METRIC" "")" ] || \
           [ "$(get_config_value "WG_NOHOSTROUTE" "0")" = "1" ] || \
           [ "$uci_fo" = "1" ] || [ "$a_ps" = "1" ]; then
            c1="[*]"
        fi
        if [ "$(get_config_value "DNS_HIJACK" "0")" = "1" ] || \
           [ "$(get_config_value "BLOCK_DOT_DOH" "0")" = "1" ] || \
           [ "$(get_config_value "BLOCK_QUIC" "0")" = "1" ] || \
           [ "$(get_config_value "MTU_FIX" "1")" = "0" ] || \
           [ "$(get_config_value "TTL_SPOOF" "0")" -gt 0 ] 2>/dev/null || \
           [ "$(get_config_value "MAX_RAM_PCT" "80")" != "80" ] || \
           [ -n "$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "")" ]; then
            c2="[*]"
        fi
        if [ "$(get_config_value "HANDSHAKE_TIMEOUT" "180")" != "180" ] || \
           [ "$(get_config_value "ENDPOINT_WATCHDOG" "1")" = "0" ] || \
           [ "$(get_config_value "ROTATE_SCHEDULE" "off")" != "off" ] || \
           [ "$(get_config_value "STREAM_GUARD_KBPS" "1500")" != "1500" ] || \
           [ -n "$(get_config_value "HOOK_POST_UP" "")" ] || \
           [ -n "$(get_config_value "HOOK_POST_DOWN" "")" ] || \
           [ -n "$(get_config_value "HOOK_PORT_CHANGE" "")" ] || \
           [ "$(get_config_value "IDLE_LOCK_MINUTES" "15")" != "15" ] || \
           [ "$(get_config_value "LOG_RETENTION" "7d")" != "7d" ] || \
           [ "$(get_config_value "SYSLOG_MIRROR" "1")" = "0" ]; then
            c3="[*]"
        fi
        hr
        echo "   🔬  ADVANCED AVIONICS & TUNING 🔬      "
        hr
        echo "📍 Cockpit > Settings > Advanced Avionics"
        echo " [=] Recommended Default  [*] Custom"
        echo_last_msg
        hd
        echo "  1) ${c2} 🛡️  Firewall, DNS & Shield ▸"
        echo "     (p53 Hijack, DoT/QUIC, MSS, TTL, RAM)"
        echo "  2) ${c3} ✈️  Watchdog, Rotation & Logs ▸"
        echo "     (Timeouts, Rotate, Hooks, Logs)"
        echo "  3) ${c1} 🔌 Ports, Routing & Peer ▸"
        echo "     (Ports, fwmark, AllowedIPs, PSK, RPS)"
        hd
        echo "  R) 🔄 Reset All Advanced to Defaults"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, R/J, 00, ?]: "
        if ! read_choice ADV_OPT; then return 0; fi
        case "$ADV_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "advanced"
                ;;
            [jJ])
                related_tools_menu advanced "Advanced"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                advanced_dns_firewall_menu
                [ $? -eq 99 ] && return 99
                ;;
            2)
                advanced_watchdog_logs_menu
                [ $? -eq 99 ] && return 99
                ;;
            3)
                advanced_ports_routing_menu
                [ $? -eq 99 ] && return 99
                ;;
            [rR])
                if confirm_prompt "Reset all Advanced settings to defaults?" "n"; then
                    apply_adv_setting RESET_ADVANCED 1
                else
                    echo "⏩ Reset cancelled."
                fi
                pause
                ;;
            00) return 99 ;;
            0|q|Q) return 0 ;;
        esac
    done
}

cli_editor_menu() {
    while true; do
        clear_screen
        local curr_ed=$(get_preferred_cli_editor)
        local nano_inst=0
        command -v nano >/dev/null 2>&1 && nano_inst=1
        hr
        echo "        📝  CLI TEXT EDITOR SETUP 📝      "
        hr
        echo " Current Preferred Editor : ${curr_ed}"
        echo " nano Binary Installed    : $([ $nano_inst -eq 1 ] && echo 'Yes' || echo 'No')"
        hd
        echo " Options:"
        echo "  1) 🟢 Use 'nano' (Easy-to-use)"
        echo "     (Ctrl+O save, Ctrl+X exit)"
        echo "  2) 🛡️  Use 'vi' (Standard OpenWrt®)"
        echo "     ('i' insert, ':wq' save)"
        if [ $nano_inst -eq 0 ]; then
            echo "  3) ➕ Install 'nano' (~75 KB)"
        else
            echo "  3) 🗑️  Uninstall 'nano' (use vi)"
        fi
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Selection [0/q back, 1-3, 00]: "
        local ed_ch=""
        if ! read_choice ed_ch; then return 0; fi
        case "$ed_ch" in
            00)
                return 99
                ;;
            1)
                if [ $nano_inst -eq 1 ]; then
                    set_config_value "PREFERRED_EDITOR" "nano"
                    echo "✓ Preferred editor set to 'nano'."
                else
                    echo "nano is not installed yet."
                    if confirm_prompt "Install nano now?" "y"; then
                        if install_nano_editor; then
                            echo "✓ nano installed & set as default."
                        else
                            echo "⚠️ Failed to install nano."
                        fi
                    fi
                fi
                pause
                ;;
            2)
                set_config_value "PREFERRED_EDITOR" "vi"
                echo "✓ Preferred editor set to 'vi'."
                pause
                ;;
            3)
                if [ $nano_inst -eq 0 ]; then
                    echo "Installing nano package..."
                    if install_nano_editor; then
                        echo "✓ nano installed & set as default."
                    else
                        echo "⚠️ Failed to install nano."
                    fi
                else
                    if confirm_prompt "Uninstall nano package?" "n"; then
                        uninstall_nano_editor
                        echo "✓ nano uninstalled; reverted to 'vi'."
                    fi
                fi
                pause
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

settings_menu() {
    local direct_flag="$1"
    local auto_exit=0
    while true; do
        load_config
        if [ -n "$direct_flag" ]; then
            case "$direct_flag" in
                --provider|-p|provider|1) SET_OPT="1"; auto_exit=1 ;;
                --ks|ks)                SET_OPT="2"; auto_exit=1 ;;
                --dns|dns)              SET_OPT="3"; auto_exit=1 ;;
                --group|-g|group)       SET_OPT="5"; auto_exit=1 ;;
                --mtu|mtu)              SET_OPT="7"; auto_exit=1 ;;
                --ipv6|ipv6)            SET_OPT="8"; auto_exit=1 ;;
                --keepalive|keepalive)  SET_OPT="9"; auto_exit=1 ;;
                --advanced|advanced)    SET_OPT="13"; auto_exit=1 ;;
                --auto-connect|auto-connect|autoconnect) SET_OPT="17"; auto_exit=1 ;;
                --clock-sync|clock-sync|clocksync) SET_OPT="18"; auto_exit=1 ;;
                --pause|pause)          SET_OPT="P"; auto_exit=1 ;;
                *) SET_OPT="" ;;
            esac
            direct_flag=""
        else
            clear_screen
        hr
        echo "   ⚙️  TUNNEL & NETWORK PREFERENCES ⚙️    "
        hr
        echo "📍 Cockpit > Settings > Preferences"
        echo "Config: $CONF_FILE"
        echo " [=] Recommended Default  [*] Custom"
        hd

        local disp_info=$(get_gate_select_display)
        REC_STR=$(echo "$disp_info" | cut -d'|' -f1)

        local ks_stat=$(get_killswitch_status)
        if [ "$ks_stat" = "1" ]; then
            KS_STR="🟢 Strict (No Leaks)"
        else
            KS_STR="🔴 OFF (Permissive)"
        fi

        local led_dev=$(get_config_value "LED_DEVICE")
        local led_mode=$(get_config_value "LED_MODE" "pulse")
        if [ -n "$led_dev" ]; then
            LED_STR="$(format_led_display_name "$led_dev" "$led_mode")"
        else
            LED_STR="⚪ Disabled"
        fi

        local ka_val=$(get_config_value "KEEPALIVE" "25")
        ka_val=$(echo "$ka_val" | tr -dc '0-9')
        ka_val=${ka_val:-25}
        local ka_str="${ka_val}s"
        if [ "$ka_val" = "0" ]; then
            ka_str="⚪ Off (0)"
        elif [ "$ka_val" = "25" ]; then
            ka_str="25s (Default)"
        fi

        local ipv6_str=$(get_ipv6_mode_display)
        local sg_lbl=$(get_server_group_label)

        local eff_dns=$(get_current_effective_dns "${INTERFACE}")
        local p_def_dns=$(get_provider_default_dns "${PROVIDER}")
        local curr_dns_icon=""
        local curr_dns_txt=""
        local prov_dns_txt=""

        if is_provider_automated "$PROVIDER"; then
            local prov_name
            prov_name=$(provider_cap "${PROVIDER}" get_provider_name "$(title_case "${PROVIDER}")")
            set -- $p_def_dns
            local short_p_dns="${1:-}"
            local p_cnt=$#
            prov_dns_txt="${short_p_dns}"
            [ "$p_cnt" -gt 1 ] && prov_dns_txt="${short_p_dns} +$((p_cnt - 1))"
            if [ -n "$prov_name" ] && [ $(( ${#prov_dns_txt} + ${#prov_name} + 3 )) -le 20 ]; then
                prov_dns_txt="${prov_dns_txt} (${prov_name})"
            fi

            set -- $eff_dns
            local e_cnt=$#
            local short_e_dns="${1:-}"
            local e_suffix=""
            [ "$e_cnt" -gt 1 ] && e_suffix=" +$((e_cnt - 1))"
            curr_dns_txt="${short_e_dns:-Auto}${e_suffix}"

            if [ -z "$DNS" ] || [ "$DNS" = "$p_def_dns" ] || is_known_provider_dns "$DNS"; then
                curr_dns_icon="🛡️ "
            else
                curr_dns_icon="⚡ "
            fi
        else
            prov_dns_txt="N/A (Static Mode)"
            if [ -n "$DNS" ]; then
                local norm_d=$(normalize_dns_list "$DNS")
                set -- $norm_d
                local d_cnt=$#
                local short_dns="${1:-}"
                local d_suffix=""
                [ "$d_cnt" -gt 1 ] && d_suffix=" +$((d_cnt - 1))"
                curr_dns_icon="⚡ "
                curr_dns_txt="${short_dns}${d_suffix}"
            else
                curr_dns_icon="📁 "
                curr_dns_txt="Active .conf"
            fi
        fi
        # ASCII-safe truncation AFTER emoji prefix (BusyBox cut -c counts UTF-8 bytes)
        [ "${#curr_dns_txt}" -gt 17 ] && curr_dns_txt="$(printf '%s' "$curr_dns_txt" | cut -c1-16)…"
        [ "${#prov_dns_txt}" -gt 20 ] && prov_dns_txt="$(printf '%s' "$prov_dns_txt" | cut -c1-19)…"

        local m_prov="[=]"; [ "${PROVIDER:-nordvpn}" = "custom" ] && m_prov="[*]"
        local m_grp="[=]"; [ "${SERVER_GROUP:-standard}" != "standard" ] && m_grp="[*]"
        local gs_mode=$(get_gate_select_mode)
        local m_gate="[=]"; [ "$gs_mode" != "pool" ] && [ "$gs_mode" != "server" ] && m_gate="[*]"
        local ap_on_str="🔴 Off"
        is_cron_job_active "autopilot.sh" && ap_on_str="🟢 On"
        local max_loss_v=$(get_config_value "MAX_LOSS_PCT" "40")
        local m_ap="[=]"; { [ "$ap_on_str" != "🟢 On" ] || { [ "${LOAD_THRESHOLD:-80}" != "80" ] && [ "${LOAD_THRESHOLD:-80}" != "50" ]; } || { [ "${max_loss_v:-40}" != "40" ] && [ "${max_loss_v:-40}" != "15" ]; }; } && m_ap="[*]"
        local m_if="[=]"; [ -n "$CFG_INTERFACE" ] && m_if="[*]"
        local m_gw="[=]"; [ -n "$CFG_WAN_GW" ] && m_gw="[*]"
        local m_ka="[=]"; [ "$ka_val" != "25" ] && [ "$ka_val" != "15" ] && m_ka="[*]"
        local eff_mtu_v=$(get_effective_mtu "$INTERFACE")
        local m_mtu="[=]"; [ "${eff_mtu_v:-1350}" != "1350" ] && m_mtu="[*]"
        local m_dns="[=]"; [ -n "$DNS" ] && [ "$DNS" != "$p_def_dns" ] && ! is_known_provider_dns "$DNS" && m_dns="[*]"
        local m_ks="[=]"; [ "$ks_stat" != "1" ] && m_ks="[*]"
        local m_v6="[=]"; [ "$(get_ipv6_mode)" != "block" ] && m_v6="[*]"
        local m_led="[=]"; [ -n "$led_dev" ] && m_led="[*]"
        local site_lbl=$(get_config_value "SITE_LABEL" "")
        local sl_disp=""
        if [ -n "$site_lbl" ]; then
            sl_disp="$site_lbl"
            [ "${#sl_disp}" -gt 18 ] && sl_disp="$(printf '%s' "$sl_disp" | cut -c1-17)…"
        else
            local _sys_host=""
            _sys_host=$(uci -q get system.@system[0].hostname 2>/dev/null | tr -d '\r\n')
            [ -z "$_sys_host" ] && [ -r /proc/sys/kernel/hostname ] && _sys_host=$(tr -d '\r\n' < /proc/sys/kernel/hostname 2>/dev/null)
            _sys_host="${_sys_host:-OpenWrt}"
            [ "${#_sys_host}" -gt 12 ] && _sys_host="$(printf '%s' "$_sys_host" | cut -c1-11)…"
            sl_disp="Auto (${_sys_host})"
        fi
        local m_lbl="[=]"; [ -n "$site_lbl" ] && m_lbl="[*]"
        local fp_val=$(get_config_value "FLIGHT_PRESET" "wholehome")
        [ "$fp_val" = "standard" ] || [ -z "$fp_val" ] && fp_val="wholehome"
        local m_fp="[=]"
        case "${fp_val:-wholehome}" in
            streaming|gaming|p2p|privacy|wholehome|standard) m_fp="[=]" ;;
            *) m_fp="[*]" ;;
        esac
        local tf_val=$(get_config_value "TIME_FORMAT" "24h")
        local tf_disp="24h (22:00)"
        [ "$tf_val" = "12h" ] && tf_disp="12h (10:00 PM)"
        local m_tf="[=]"; [ "${tf_val:-24h}" != "24h" ] && m_tf="[*]"
        local ac_val=$(get_config_value "AUTO_CONNECT" "1")
        local ac_str="🟢 On (Boot)"
        local m_ac="[=]"
        case "$(printf '%s' "$ac_val" | tr 'A-Z' 'a-z')" in
            0|off|false|no) ac_str="⚪ Off (Manual)"; m_ac="[*]" ;;
        esac
        local clk_val=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
        local clk_str="🟢 Auto HTTPS/NTP"
        local m_clk="[=]"
        case "$(printf '%s' "$clk_val" | tr 'A-Z' 'a-z')" in
            ntp_only|ntp) clk_str="🟡 NTP Only"; m_clk="[*]" ;;
            off|0|manual) clk_str="⚪ Off (Manual)"; m_clk="[*]" ;;
        esac

        echo "  --- [CORE TUNNEL & SECURITY] ---"
        echo "  1) ${m_prov} Provider   : $(title_case "${PROVIDER:-nordvpn}" | cut -c1-20)"
        local _sm_act_p _sm_ap_lc _sm_cp_lc
        _sm_act_p=$(get_active_session_var "ACTIVE_PROVIDER" "")
        _sm_ap_lc=$(printf '%s' "$_sm_act_p" | tr 'A-Z' 'a-z')
        _sm_cp_lc=$(printf '%s' "${PROVIDER:-}" | tr 'A-Z' 'a-z')
        if [ -n "$_sm_ap_lc" ] && [ -n "$_sm_cp_lc" ] && [ "$_sm_ap_lc" != "$_sm_cp_lc" ] && is_tunnel_active; then
            echo " Live: $(title_case "$_sm_act_p" | cut -c1-12) -> Next: $(title_case "${PROVIDER}" | cut -c1-12)"
        fi
        echo "  2) ${m_ks} Kill Switch: ${KS_STR}"
        echo "  3) ${m_dns} Current DNS: ${curr_dns_icon}${curr_dns_txt}"
        echo "         Prov. DNS  : ${prov_dns_txt}"
        if is_provider_automated "$PROVIDER"; then
            echo "  4) ${m_gate} Gate Select: ${REC_STR}"
            echo "  5) ${m_grp} Group      : ${sg_lbl}"
            echo "  6) ${m_ap} Autopilot  : ${ap_on_str} (Load:${LOAD_THRESHOLD:-80}%)"
        else
            printf "  4) \033[90m🔒 Gate Select : N/A (API Only)\033[0m\n"
            printf "  5) \033[90m🔒 Server Group: N/A (API Only)\033[0m\n"
            echo "  6) ${m_ap} Autopilot  : ${ap_on_str} (Loss:${max_loss_v:-40}%)"
        fi
        echo "  7) ${m_mtu} MTU        : ${eff_mtu_v}"
        echo "  8) ${m_v6} IPv6 Policy: $(printf '%s' "$ipv6_str" | sed 's/ Only//')"
        echo "  9) ${m_ka} Keepalive  : ${ka_str}"
        echo ""
        echo "  --- [INTERFACE, SYSTEM & TOOLS] ---"
        echo " 10) ${m_fp} 🎛️ Preset  : $(printf '%s' "$fp_val" | cut -c1-16)"
        echo " 11) ${m_if} Interface  : $(printf '%s' "${CFG_INTERFACE:-Auto (${INTERFACE})}" | cut -c1-19)"
        echo " 12) ${m_gw} WAN GW     : $(printf '%s' "${CFG_WAN_GW:-Auto}" | cut -c1-18)"
        echo " 13) 🔬 Advanced Tuning (3 Submenus) ▸"
        echo " 14) ${m_lbl} 🏷️ Label   : ${sl_disp}"
        echo " 15) ${m_tf} 🕒 Time Fmt: ${tf_disp}"
        echo " 16) ${m_led} Status LED : ${LED_STR}"
        echo " 17) ${m_ac} Boot Conn  : ${ac_str}"
        echo " 18) ${m_clk} Clock Sync : ${clk_str}"
        local curr_ed=$(get_preferred_cli_editor)
        local ed_str="vi (Standard)"
        if [ "$curr_ed" = "nano" ]; then
            ed_str="🟢 nano (Easy)"
        elif command -v nano >/dev/null 2>&1; then
            ed_str="vi (nano available)"
        fi
        local pause_disp="🟢 Tunnel Ready"
        if type get_vpn_pause_status_label >/dev/null 2>&1; then
            pause_disp=$(get_vpn_pause_status_label | sed 's/ left//')
        fi
        echo "  P) ⏸️ VPN Pause   : ${pause_disp}"
        echo "  E) 📝 CLI Editor  : ${ed_str}"
        local cur_l=$(get_config_value "UI_LANG" "en")
        echo "  L) 🌐 Language    : ${cur_l}"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        while true; do
            printf "Option [0/q back, 1-18, P/E/L/J, 00, ?]: "
            if ! read_choice SET_OPT; then return 0; fi
            [ -n "$SET_OPT" ] && break
        done
        fi

        case "$SET_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "settings"
                ;;
            [jJ])
                related_tools_menu settings "Settings"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                clear_screen
                hr
                echo "        🌐  SELECT VPN PROVIDER 🌐        "
                hr
                echo "Available Providers:"
                local _provs_list="" _p_idx=0 _p_item _p_disp
                for _p_item in $(list_available_providers); do
                    _p_idx=$((_p_idx + 1))
                    _p_disp=$(provider_cap "$_p_item" get_provider_name "$(title_case "$_p_item")")
                    echo "  ${_p_idx}) ${_p_disp}"
                    _provs_list="${_provs_list}${_p_idx}:${_p_item} "
                done
                _p_idx=$((_p_idx + 1))
                echo "  ${_p_idx}) Static Config Mode (.conf/.ovpn)"
                _provs_list="${_provs_list}${_p_idx}:custom "
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-%d, 00]: " "$_p_idx"
                if ! read_choice P_SEL; then return 0; fi
                local TARGET_P=""
                case "$P_SEL" in
                    00)
                        return 99
                        ;;
                    ""|0|[qQ])
                        echo "⏩ Provider unchanged."
                        ;;
                    *)
                        local _p_sel_lc _pair
                        _p_sel_lc=$(printf '%s' "$P_SEL" | tr 'A-Z' 'a-z')
                        for _pair in $_provs_list; do
                            if [ "${_pair%%:*}" = "$P_SEL" ] || [ "${_pair#*:}" = "$_p_sel_lc" ]; then
                                TARGET_P="${_pair#*:}"
                                break
                            fi
                        done
                        if [ -z "$TARGET_P" ]; then
                            case "$_p_sel_lc" in
                                custom|manual|static) TARGET_P="custom" ;;
                                *) echo "⏩ Provider unchanged." ;;
                            esac
                        fi
                        ;;
                esac

                if [ -n "$TARGET_P" ]; then
                    local old_p="${PROVIDER:-nordvpn}"
                    if [ "$TARGET_P" = "$old_p" ]; then
                        echo "⏩ Provider is already set to $TARGET_P."
                        pause
                        [ "$auto_exit" -eq 1 ] && return 0
                        continue
                    fi

                    if [ "$TARGET_P" = "custom" ]; then
                        clear_screen
                        hr
                        echo "  📁  SWITCHING TO STATIC CONFIG MODE 📁  "
                        hr
                        echo " In Static Config Mode, automation uses"
                        echo " your personal .conf / .ovpn files."
                        echo ""
                        local existing_confs=$(find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null)
                        local existing_ovpns=$(find "/etc/wgopilot/ovpn_config" -type f -name "*.ovpn" 2>/dev/null)
                        if [ -z "$existing_confs" ] && [ -z "$existing_ovpns" ]; then
                            echo "ℹ️ No .conf or .ovpn files found yet."
                            echo "   Import a profile before switching:"
                            echo ""
                            echo "  1) 📋 Paste .conf text directly"
                            echo "  2) 🔍 Scan router storage (/tmp, /root)"
                            echo "  3) 💡 PC Upload Guide (PowerShell/CMD)"
                            echo "  0) 🔙 Cancel (Keep $old_p)"
                            hr
                            printf "Choice [0-3]: "
                            local add_c=""
                            if ! read_choice add_c; then return 0; fi
                            add_c=$(echo "$add_c" | tr -d '\r ')
                            case "$add_c" in
                                1) "${HELPERS_DIR}/import_wizard.sh" --paste ;;
                                2) "${HELPERS_DIR}/import_wizard.sh" --scan ;;
                                3) "${HELPERS_DIR}/import_wizard.sh" --guide ;;
                                *)
                                    echo "⏩ Switch cancelled. Remaining on $old_p."
                                    pause
                                    [ "$auto_exit" -eq 1 ] && return 0
                                    continue
                                    ;;
                            esac
                            existing_confs=$(find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null)
                            existing_ovpns=$(find "/etc/wgopilot/ovpn_config" -type f -name "*.ovpn" 2>/dev/null)
                            if [ -z "$existing_confs" ] && [ -z "$existing_ovpns" ]; then
                                echo "⏩ No profile imported yet."
                                echo "   Staying on ${old_p}."
                                pause
                                [ "$auto_exit" -eq 1 ] && return 0
                                continue
                            fi
                        fi
                        local _sm_tun_act=0
                        is_tunnel_active "${INTERFACE:-}" && _sm_tun_act=1
                        "${HELPERS_DIR}/settings_api.sh" --set PROVIDER custom >/dev/null 2>&1 || { set_config_value "PROVIDER" "custom"; [ "$_sm_tun_act" -eq 0 ] && set_active_session_var "ACTIVE_PROVIDER" "custom"; persist_active_session >/dev/null 2>&1 || true; rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_settings.cache 2>/dev/null; }
                        load_config
                        local curr_dns=$(get_config_value "DNS")
                        if is_known_provider_dns "$curr_dns"; then
                            set_config_value "DNS" ""
                            if [ "$_sm_tun_act" -eq 0 ]; then
                                uci -q delete "network.${INTERFACE}.dns"
                                uci commit network 2>/dev/null
                            fi
                        fi
                        remove_cron_job "build_cache.sh"
                        remove_cron_job "sync_airports.sh"
                        if [ "$_sm_tun_act" -eq 1 ]; then
                            echo "✓ Default mode set to Static Config"
                            echo "  (live tunnel still active until you"
                            echo "  launch a .conf/.ovpn profile)."
                            echo "✓ Provider DNS cleared for next profile."
                        else
                            echo "✓ Switched to Static Config Mode."
                            echo "✓ Provider DNS reset to auto-detect."
                        fi
                        echo ""
                        "${HELPERS_DIR}/config_picker.sh" --provision
                        pause
                        [ "$auto_exit" -eq 1 ] && return 0
                        continue
                    fi

                    local was_active=0
                    is_tunnel_active && was_active=1
                    local p_script=$(get_provider_script "$TARGET_P")

                    # Step 1: Check and verify hardware vault key for target provider
                    local prov_key=""
                    local has_saved=0
                    if vault_has_secret "$TARGET_P"; then
                        prov_key=$(vault_get_secret "$TARGET_P")
                        has_saved=1
                    fi

                    local is_good=0
                    if [ $has_saved -eq 1 ] && is_wireguard_private_key_valid "$prov_key"; then
                        is_good=1
                    fi

                    local supports_tokens=0
                    provider_supports_tokens "$TARGET_P" && supports_tokens=1
                    local tok_lbl=$(get_provider_token_label "$TARGET_P" "short")

                    if [ $is_good -eq 1 ]; then
                        local masked=$(mask_key "$prov_key")
                        clear_screen
                        hr
                        printf '  🔑 VAULT KEY: %-20s\n' "$(printf '%s' "$TARGET_P" | cut -c1-20)"
                        hr
                        echo " Key: $masked [VERIFIED]"
                        echo ""
                        echo "  1) ⚡ Use verified key from vault"
                        echo "  2) ✏️  Enter new Private Key manually"
                        if [ $supports_tokens -eq 1 ]; then
                            echo "  3) 🔑 Auto-fetch (${tok_lbl})"
                        fi
                        echo "  0) 🔙 Cancel (Keep $old_p)"
                        hr
                        if [ $supports_tokens -eq 1 ]; then
                            printf "Option [0/q back, 1-3]: "
                        else
                            printf "Option [0/q back, 1-2]: "
                        fi
                        if ! read_choice K_CHOICE; then return 0; fi
                        case "$K_CHOICE" in
                            1)
                                echo "✓ Using verified vault key."
                                ;;
                            2)
                                printf "Enter 44-char Private Key: "
                                if ! read_choice M_KEY; then return 0; fi
                                M_KEY=$(echo "$M_KEY" | tr -d '\r ')
                                if is_wireguard_private_key_valid "$M_KEY"; then
                                    prov_key="$M_KEY"
                                    vault_store_secret "$TARGET_P" "$M_KEY"
                                    echo "✓ Key updated & saved to vault."
                                else
                                    echo "❌ Invalid WireGuard® key format."
                                    echo "   Must be 44-char Base64 ending in '='."
                                    echo "   Aborting switch. Tunnel preserved."
                                    pause
                                    [ "$auto_exit" -eq 1 ] && return 0
                                    continue
                                fi
                                ;;
                            3)
                                if [ $supports_tokens -eq 1 ]; then
                                    [ "$TARGET_P" = "pia" ] && echo "Format: username:password or token"
                                    if ! M_TOK=$(read_masked_input "Enter ${tok_lbl}: "); then return 0; fi
                                    if [ "$TARGET_P" = "pia" ]; then
                                        M_TOK=$(printf '%s' "$M_TOK" | tr -d '\r\n')
                                    else
                                        M_TOK=$(echo "$M_TOK" | tr -d '\r ')
                                    fi
                                    if [ -n "$M_TOK" ] && [ "$M_TOK" != "0" ]; then
                                        echo "Querying ${TARGET_P} API..."
                                        local fetched=$(WGOPILOT_SECRET_PAYLOAD="$M_TOK" sh "$p_script" fetch_credentials "@env" 2>/dev/null)
                                        local f_key=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
                                        [ -z "$f_key" ] && f_key=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
                                        unset -v fetched
                                        if is_wireguard_private_key_valid "$f_key"; then
                                            prov_key="$f_key"
                                            vault_store_secret "${TARGET_P}_token" "$M_TOK"
                                            vault_store_secret "$TARGET_P" "$f_key"
                                            unset -v M_TOK
                                            echo "✓ Key retrieved & saved to vault."
                                        else
                                            unset -v M_TOK
                                            echo "❌ Failed to fetch key (${tok_lbl})."
                                            echo "   Aborting switch. Tunnel preserved."
                                            pause
                                            [ "$auto_exit" -eq 1 ] && return 0
                                            continue
                                        fi
                                    else
                                        echo "⏩ ${tok_lbl} entry cancelled."
                                        pause
                                        [ "$auto_exit" -eq 1 ] && return 0
                                        continue
                                    fi
                                else
                                    echo "⏩ Invalid option. Aborting switch."
                                    pause
                                    [ "$auto_exit" -eq 1 ] && return 0
                                    continue
                                fi
                                ;;
                            *)
                                echo "⏩ Provider switch cancelled."
                                echo "   Remaining on $old_p."
                                pause
                                [ "$auto_exit" -eq 1 ] && return 0
                                continue
                                ;;
                        esac
                    else
                        clear_screen
                        hr
                        echo "  🔑  PRIVATE KEY REQUIRED: $TARGET_P 🔑"
                        hr
                        if [ $has_saved -eq 1 ]; then
                            echo "⚠️ Saved key in vault was corrupted."
                            echo "   Please enter a fresh key."
                        else
                            echo "No saved key found in vault for $TARGET_P."
                            local _deal_slug
                            _deal_slug=$(provider_cap "$TARGET_P" get_deal_slug "")
                            if [ -n "$_deal_slug" ]; then
                                case "$_deal_slug" in
                                    http*|/*) echo "🎁 Deal: ${_deal_slug}" ;;
                                    *)        echo "🎁 Deal: popeye-d-sailor.github.io/go/${_deal_slug}" ;;
                                esac
                            fi
                        fi
                        if [ $was_active -eq 1 ]; then
                            echo "🛡️ Current tunnel ($old_p) is active."
                            echo "   API queries run securely over tunnel."
                        fi
                        echo ""
                        echo "  1) Enter WireGuard Key manually"
                        if [ $supports_tokens -eq 1 ]; then
                            echo "  2) Auto-fetch (${tok_lbl})"
                            echo "  0) 🔙 Cancel (Keep $old_p)"
                            hr
                            printf "Option [0/q back, 1-2]: "
                        else
                            echo "  2) 🌐 View Key Guide (Web Portal)"
                            echo "  0) 🔙 Cancel (Keep $old_p)"
                            hr
                            printf "Option [0/q back, 1-2]: "
                        fi
                        if ! read_choice K_OPT; then return 0; fi
                        case "$K_OPT" in
                            1)
                                printf "Enter 44-char Private Key: "
                                if ! read_choice M_KEY; then return 0; fi
                                M_KEY=$(echo "$M_KEY" | tr -d '\r ')
                                if is_wireguard_private_key_valid "$M_KEY"; then
                                    prov_key="$M_KEY"
                                    vault_store_secret "$TARGET_P" "$M_KEY"
                                    echo "✓ Key verified and saved to vault."
                                else
                                    echo "❌ Invalid WireGuard® key format."
                                    echo "   Must be 44-char Base64 ending in '='."
                                    echo "   Aborting switch. Tunnel preserved."
                                    pause
                                    [ "$auto_exit" -eq 1 ] && return 0
                                    continue
                                fi
                                ;;
                            2)
                                if [ $supports_tokens -eq 1 ]; then
                                    [ "$TARGET_P" = "pia" ] && echo "Format: username:password or token"
                                    if ! M_TOK=$(read_masked_input "Enter ${tok_lbl}: "); then return 0; fi
                                    if [ "$TARGET_P" = "pia" ]; then
                                        M_TOK=$(printf '%s' "$M_TOK" | tr -d '\r\n')
                                    else
                                        M_TOK=$(echo "$M_TOK" | tr -d '\r ')
                                    fi
                                    if [ -n "$M_TOK" ] && [ "$M_TOK" != "0" ]; then
                                        echo "Querying ${TARGET_P} API..."
                                        local fetched=$(WGOPILOT_SECRET_PAYLOAD="$M_TOK" sh "$p_script" fetch_credentials "@env" 2>/dev/null)
                                        local f_key=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
                                        [ -z "$f_key" ] && f_key=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
                                        unset -v fetched
                                        if is_wireguard_private_key_valid "$f_key"; then
                                            prov_key="$f_key"
                                            vault_store_secret "${TARGET_P}_token" "$M_TOK"
                                            vault_store_secret "$TARGET_P" "$f_key"
                                            unset -v M_TOK
                                            echo "✓ Key retrieved & saved to vault."
                                        else
                                            unset -v M_TOK
                                            echo "❌ Failed to fetch key (${tok_lbl})."
                                            echo "   Aborting switch. Tunnel preserved."
                                            pause
                                            [ "$auto_exit" -eq 1 ] && return 0
                                            continue
                                        fi
                                    else
                                        echo "⏩ Key entry cancelled."
                                        echo "   Aborting switch. Tunnel preserved."
                                        pause
                                        [ "$auto_exit" -eq 1 ] && return 0
                                        continue
                                    fi
                                else
                                    sh "$p_script" fetch_credentials 2>/dev/null
                                    echo ""
                                    printf "44-char Private Key [0 cancel]: "
                                    if ! read_choice M_KEY; then return 0; fi
                                    M_KEY=$(echo "$M_KEY" | tr -d '\r ')
                                    if [ -z "$M_KEY" ] || [ "$M_KEY" = "0" ]; then
                                        echo "⏩ Aborting switch. Tunnel preserved."
                                        pause
                                        [ "$auto_exit" -eq 1 ] && return 0
                                        continue
                                    elif is_wireguard_private_key_valid "$M_KEY"; then
                                        prov_key="$M_KEY"
                                        vault_store_secret "$TARGET_P" "$M_KEY"
                                        echo "✓ Key verified and saved to vault."
                                    else
                                        echo "❌ Invalid WireGuard® key format."
                                        echo "   Must be 44-char Base64 ending in '='."
                                        echo "   Aborting switch. Tunnel preserved."
                                        pause
                                        [ "$auto_exit" -eq 1 ] && return 0
                                        continue
                                    fi
                                fi
                                ;;
                            *)
                                echo "⏩ Provider switch cancelled."
                                echo "   Remaining on $old_p."
                                pause
                                [ "$auto_exit" -eq 1 ] && return 0
                                continue
                                ;;
                        esac
                    fi


                    # Step 2: Build / refresh server cache for TARGET_P
                    # (Runs over existing tunnel if active, or router-only WAN if inactive)
                    local cache_d="${DIR_CACHE:-${CACHE_DIR:-/tmp/wgopilot_cache}}"
                    rm -f "${cache_d}/countries.json" "${cache_d}/countries_sorted.txt" "${cache_d}/cities_by_cc.txt" "${cache_d}"/cities_*.txt "${cache_d}/cache_provider.txt" 2>/dev/null
                    if run_with_spinner "Preparing ${TARGET_P} cache..." sh "${HELPER_BUILD_CACHE:-${HELPERS_DIR}/build_cache.sh}" "$TARGET_P" >/dev/null 2>&1 && [ -s "${cache_d}/countries_sorted.txt" ]; then
                        mkdir -p "$cache_d" 2>/dev/null
                        printf '%s\n' "$TARGET_P" > "${cache_d}/cache_provider.txt" 2>/dev/null
                    fi

                    # Step 3: Review Group/Gate Mode & Select Destination for TARGET_P
                    local prev_target=$(get_config_value "LAST_TARGET_${TARGET_P}" "")
                    if [ -z "$prev_target" ]; then
                        local s_conf=$(find "${CONFIG_DIR}/${TARGET_P}" -type f -name "*.conf" 2>/dev/null | head -n1)
                        [ -n "$s_conf" ] && prev_target=$(basename "$s_conf" .conf)
                    fi

                    local CHOSEN_TARGET=""
                    local _sw_aborted=0
                    while true; do
                        load_config
                        local _sw_grp_lbl _sw_gs_disp
                        _sw_grp_lbl=$(get_server_group_label "$SERVER_GROUP" "$TARGET_P")
                        _sw_gs_disp=$(PROVIDER="$TARGET_P" get_gate_select_display | cut -d'|' -f1)
                        clear_screen
                        hr
                        echo "  ✈️  SELECT SERVER FOR $TARGET_P ✈️"
                        hr
                        echo " Group Type: ${_sw_grp_lbl}"
                        echo " Gate Mode : ${_sw_gs_disp}"
                        hd
                        if [ -n "$prev_target" ]; then
                            echo "  Previous server found: ${prev_target}"
                            echo ""
                            echo "  1) ⚡ Reconnect to (${prev_target})"
                            echo "  2) 🌐 Select Destination (Country/City)"
                            echo "  3) ⚡ Quick Destination (Airport Alias)"
                        else
                            echo "  Select a destination for $TARGET_P:"
                            echo ""
                            echo "  1) 🌐 Select Destination (Country/City)"
                            echo "  2) ⚡ Quick Destination (Airport Alias)"
                        fi
                        hd
                        echo "  G) 🔄 Change Server Group"
                        echo "  B) 🎯 Change Gate Mode"
                        if [ $was_active -eq 1 ]; then
                            echo "  0) 🔙 Cancel (Remain on $old_p)"
                        else
                            echo "  0) ⚪ Set Provider but Stay Offline"
                        fi
                        hr
                        if [ -n "$prev_target" ]; then
                            printf "Option [0/q, 1-3, G/B]: "
                        else
                            printf "Option [0/q, 1-2, G/B]: "
                        fi
                        if ! read_choice S_SRV_OPT; then return 0; fi
                        case "$S_SRV_OPT" in
                            [gG])
                                select_server_group "$TARGET_P"
                                continue
                                ;;
                            [bB])
                                select_gate_select_mode "$TARGET_P"
                                continue
                                ;;
                        esac
                        if [ -n "$prev_target" ]; then
                            case "$S_SRV_OPT" in
                                1)
                                    CHOSEN_TARGET="$prev_target"
                                    break
                                    ;;
                                2)
                                    S_SRV_OPT="_PICK_"
                                    ;;
                                3)
                                    S_SRV_OPT="_ALIAS_"
                                    ;;
                                *)
                                    if [ $was_active -eq 1 ]; then
                                        echo "⏩ Switch cancelled (on $old_p)."
                                        pause
                                        _sw_aborted=1
                                        break
                                    fi
                                    CHOSEN_TARGET=""
                                    break
                                    ;;
                            esac
                        else
                            case "$S_SRV_OPT" in
                                1) S_SRV_OPT="_PICK_" ;;
                                2) S_SRV_OPT="_ALIAS_" ;;
                                *)
                                    if [ $was_active -eq 1 ]; then
                                        echo "⏩ Switch cancelled (on $old_p)."
                                        pause
                                        _sw_aborted=1
                                        break
                                    fi
                                    CHOSEN_TARGET=""
                                    break
                                    ;;
                            esac
                        fi
                        if [ "$S_SRV_OPT" = "_PICK_" ]; then
                            local pick_tmp="/tmp/wgopilot_picked_loc.$$.txt"
                            rm -f "$pick_tmp"
                            local _cp_now=""
                            [ -s "${cache_d}/cache_provider.txt" ] && _cp_now=$(tr -d '\r\n ' < "${cache_d}/cache_provider.txt" 2>/dev/null)
                            if [ "$_cp_now" != "$TARGET_P" ] || [ ! -s "${cache_d}/countries_sorted.txt" ]; then
                                if run_with_spinner "Refreshing ${TARGET_P} cache..." sh "${HELPER_BUILD_CACHE:-${HELPERS_DIR}/build_cache.sh}" "$TARGET_P" >/dev/null 2>&1 && [ -s "${cache_d}/countries_sorted.txt" ]; then
                                    mkdir -p "$cache_d" 2>/dev/null
                                    printf '%s\n' "$TARGET_P" > "${cache_d}/cache_provider.txt" 2>/dev/null
                                fi
                            fi
                            if PROVIDER="$TARGET_P" sh "${HELPERS_DIR}/location_picker.sh" --pick "$pick_tmp"; then
                                local p_city=$(grep '^CITY=' "$pick_tmp" 2>/dev/null | cut -d'=' -f2-)
                                local p_cc=$(grep '^COUNTRY_CODE=' "$pick_tmp" 2>/dev/null | cut -d'=' -f2-)
                                if [ -n "$p_city" ]; then
                                    if [ -n "$p_cc" ]; then
                                        CHOSEN_TARGET="${p_city}:${p_cc}"
                                    else
                                        CHOSEN_TARGET="${p_city}"
                                    fi
                                fi
                            fi
                            rm -f "$pick_tmp"
                            if [ -z "$CHOSEN_TARGET" ]; then
                                echo "⏩ Selection cancelled. Switch aborted."
                                pause
                                _sw_aborted=1
                            fi
                            break
                        elif [ "$S_SRV_OPT" = "_ALIAS_" ]; then
                            printf "Enter airport code / alias [0 cancel]: "
                            if ! read_choice S_ALIAS; then return 0; fi
                            S_ALIAS=$(echo "$S_ALIAS" | tr -d '\r ' | awk '{print $1}')
                            if [ -z "$S_ALIAS" ] || [ "$S_ALIAS" = "0" ]; then
                                echo "⏩ Alias cancelled. Switch aborted."
                                pause
                                _sw_aborted=1
                                break
                            fi
                            CHOSEN_TARGET="$S_ALIAS"
                            break
                        fi
                    done
                    if [ "$_sw_aborted" -eq 1 ]; then
                        [ "$auto_exit" -eq 1 ] && return 0
                        continue
                    fi

                    # Step 4: Atomic Zero-Leak Handover (delegated to settings_api.sh)
                    echo "🔄 Handover: ${old_p} ➡️ ${TARGET_P}..."
                    vault_store_secret "$TARGET_P" "$prov_key"
                    unset -v prov_key M_KEY f_key
                    "${HELPERS_DIR}/settings_api.sh" --set provider "$TARGET_P" >/dev/null
                    load_config

                    if [ -n "$CHOSEN_TARGET" ]; then
                        echo "Connecting: ${CHOSEN_TARGET} (${TARGET_P})"
                        export PROVIDER="$TARGET_P"
                        TARGET="$CHOSEN_TARGET"
                        connect_vpn "$CHOSEN_TARGET"
                    else
                        echo "✓ Provider set to ${TARGET_P}."
                        echo "  Tunnel remains offline."
                        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
                            echo "🛡️ Kill Switch remains STRICT (Sealed)."
                            echo "  Unprotected traffic stays blocked."
                        fi
                    fi
                fi

                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            5|[gG])
                if ! is_provider_automated "$PROVIDER"; then
                    show_static_mode_advisory "Server Group Selection"
                    [ "$auto_exit" -eq 1 ] && return 0
                    continue
                fi
                select_server_group
                [ $? -eq 99 ] && return 99
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            4)
                clear_screen
                hr
                echo "        🎯  SELECT GATE MODE 🎯           "
                hr
                local target_gm=""
                local norm_sg
                norm_sg=$(normalize_server_group_key "${SERVER_GROUP:-standard}")
                local _gm_prov_lc _gm_pool_only=0
                _gm_prov_lc=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                if [ "$norm_sg" = "standard" ]; then
                    if [ "$_gm_prov_lc" = "surfshark" ]; then
                        _gm_pool_only=1
                    elif [ -n "$_gm_prov_lc" ] && [ -f "${PROVIDERS_DIR:-${HELPERS_DIR}/providers}/${_gm_prov_lc}.sh" ] && grep -qE '^PROVIDER_POOL_ONLY_STANDARD=["'\'']?(1|true)["'\'']?[[:space:]]*$' "${PROVIDERS_DIR:-${HELPERS_DIR}/providers}/${_gm_prov_lc}.sh" 2>/dev/null; then
                        _gm_pool_only=1
                    fi
                fi
                if [ "$norm_sg" = "dedicated" ]; then
                    echo "  1) 🔒 Dedicated Gate (Reserved IP)"
                    echo "  2) 📁 Static Config Mode (.conf/.ovpn)"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-2, 00]: "
                    if ! read_choice GM_SEL; then return 0; fi
                    case "$GM_SEL" in
                        00) return 99 ;;
                        1) target_gm="dedicated" ;;
                        2) target_gm="custom" ;;
                        *) echo "⏩ Gate mode unchanged." ;;
                    esac
                elif [ "$_gm_pool_only" -eq 1 ]; then
                    echo "  1) 🌐 Provider Pool (Auto)"
                    echo "  2) 📁 Static Config Mode (.conf/.ovpn)"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-2, 00]: "
                    if ! read_choice GM_SEL; then return 0; fi
                    case "$GM_SEL" in
                        00) return 99 ;;
                        1) target_gm="pool" ;;
                        2) target_gm="custom" ;;
                        *) echo "⏩ Gate mode unchanged." ;;
                    esac
                elif provider_supports_pools "${PROVIDER:-nordvpn}" && [ "$norm_sg" = "standard" ]; then
                    echo "  1) 🌐 Provider Pool (City Cluster)"
                    echo "  2) ⚡ Fastest Server (Lowest Load)"
                    echo "  3) 🎯 Manual Gate (Server Picker)"
                    echo "  4) 📁 Static Config Mode (.conf/.ovpn)"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-4, 00]: "
                    if ! read_choice GM_SEL; then return 0; fi
                    case "$GM_SEL" in
                        00) return 99 ;;
                        1) target_gm="pool" ;;
                        2) target_gm="server" ;;
                        3) target_gm="manual" ;;
                        4) target_gm="custom" ;;
                        *) echo "⏩ Gate mode unchanged." ;;
                    esac
                else
                    echo "  1) ⚡ Fastest Server (Lowest Load)"
                    echo "  2) 🎯 Manual Gate (Server Picker)"
                    echo "  3) 📁 Static Config Mode (.conf/.ovpn)"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-3, 00]: "
                    if ! read_choice GM_SEL; then return 0; fi
                    case "$GM_SEL" in
                        00) return 99 ;;
                        1) target_gm="server" ;;
                        2) target_gm="manual" ;;
                        3) target_gm="custom" ;;
                        *) echo "⏩ Gate mode unchanged." ;;
                    esac
                fi
                if [ -n "$target_gm" ]; then
                    if apply_adv_setting GATE_SELECT "$target_gm" >/dev/null 2>&1; then
                        load_config
                        case "$target_gm" in
                            dedicated) echo "✓ Gate Select: 🔒 Dedicated Gate." ;;
                            pool)      echo "✓ Gate Select: 🌐 Pool Gateway." ;;
                            server)    echo "✓ Gate Select: ⚡ Fastest Server." ;;
                            manual)    echo "✓ Gate Select: 🎯 Manual Gate." ;;
                            custom)    echo "✓ Gate Select: 📁 Static .conf Mode." ;;
                        esac
                    else
                        apply_adv_setting GATE_SELECT "$target_gm"
                    fi
                fi
                pause
                ;;
            7)
                echo ""
                local old_mtu="$(get_effective_mtu "$INTERFACE")"
                printf "MTU [%s-%s, curr %s, 0 back]: " "${DEFAULT_MTU_MIN:-1200}" "${DEFAULT_MTU_MAX:-1500}" "$old_mtu"
                if ! read_choice NEW_MTU; then return 0; fi
                NEW_MTU=$(echo "$NEW_MTU" | tr -d '\r ' | awk '{print $1}')
                if [ -z "$NEW_MTU" ] || [ "$NEW_MTU" = "0" ]; then
                    echo "⏩ MTU unchanged."
                elif echo "$NEW_MTU" | grep -qE '^[0-9]+$' && [ "$NEW_MTU" -ge "${DEFAULT_MTU_MIN:-1200}" ] && [ "$NEW_MTU" -le "${DEFAULT_MTU_MAX:-1500}" ]; then
                    local _mtu_out="" _mtu_msg=""
                    if _mtu_out=$("${HELPERS_DIR}/settings_api.sh" --set mtu "$NEW_MTU" 2>/dev/null) && printf '%s\n' "$_mtu_out" | grep -q '"status":"ok"'; then
                        print_change "MTU" "$old_mtu" "$NEW_MTU"
                    else
                        _mtu_msg=$(printf '%s\n' "$_mtu_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                        printf '%s\n' "❌ ${_mtu_msg:-Failed to update MTU.}" | fold -s -w 42
                    fi
                else
                    echo "❌ Invalid MTU (must be ${DEFAULT_MTU_MIN:-1200}-${DEFAULT_MTU_MAX:-1500})."
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            3)
                clear_screen
                hr
                echo "         🛡️  SELECT DNS PROFILE 🛡️        "
                hr
                local act_eff_dns=$(get_current_effective_dns "${INTERFACE}")
                local old_dns_disp=$(format_dns_for_conf "${act_eff_dns:-auto}")
                [ -z "$old_dns_disp" ] && old_dns_disp="System / Auto"
                local dns_1=$(echo "$act_eff_dns" | awk '{print $1}')
                local dns_2=$(echo "$act_eff_dns" | awk '{print $2}')
                local dns_extra=$(echo "$act_eff_dns" | awk '{for(i=3;i<=NF;i++) printf "%s%s", $i, (i==NF?"":", ")}')
                echo " Primary DNS  : ${dns_1:-System / Auto}"
                if [ -n "$dns_2" ]; then
                    echo " Alternate DNS: ${dns_2}"
                else
                    echo " Alternate DNS: None (Single Resolver)"
                fi
                [ -n "$dns_extra" ] && echo " Extra DNS    : ${dns_extra}"
                hd
                local chosen_dns=""
                if is_provider_automated "$PROVIDER"; then
                    local p_title
                    p_title=$(provider_cap "${PROVIDER:-nordvpn}" get_provider_name "$(title_case "${PROVIDER:-nordvpn}")")
                    local def_p_dns=$(get_provider_default_dns "$PROVIDER")
                    local def_p_disp=$(format_dns_for_conf "$def_p_dns")
                    echo "Common DNS Profiles:"
                    [ "$PROVIDER" = "pia" ] && p_title="PIA"
                    local _dns1_line="  1) 🛡️  ${p_title} (${def_p_disp})"
                    if [ ${#_dns1_line} -le 40 ]; then
                        echo "$_dns1_line"
                    else
                        echo "  1) 🛡️  ${p_title}"
                        printf '%s\n' "     (${def_p_disp})" | fold -s -w 42
                    fi
                    echo "  2) Cloudflare (1.1.1.1, 1.0.0.1)"
                    echo "  3) Quad9 (9.9.9.9, 149.112.112.112)"
                    echo "  4) Custom DNS (1 or more IPs)"
                    echo "  5) Other Provider Presets"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-5, 00]: "
                    if ! read_choice DNS_OPT; then return 0; fi
                    case "$DNS_OPT" in
                        00) return 99 ;;
                        1) chosen_dns="$def_p_dns"; echo "✓ ${p_title} Private DNS selected." ;;
                        2) chosen_dns="1.1.1.1 1.0.0.1"; echo "✓ Cloudflare DNS selected." ;;
                        3) chosen_dns="9.9.9.9 149.112.112.112"; echo "✓ Quad9 DNS selected." ;;
                        4)
                            echo ""
                            echo "Enter 1 or more DNS IPs (comma or space"
                            echo "separated, e.g. 1.1.1.1, 1.0.0.1):"
                            printf "DNS IPs [0/q cancel]: "
                            if ! read_choice CUSTOM_DNS; then return 0; fi
                            CUSTOM_DNS=$(echo "$CUSTOM_DNS" | tr -d '\r')
                            if [ -n "$CUSTOM_DNS" ] && [ "$CUSTOM_DNS" != "0" ] && [ "$CUSTOM_DNS" != "q" ] && [ "$CUSTOM_DNS" != "Q" ]; then
                                local valid_c_dns=$(validate_dns_list "$CUSTOM_DNS")
                                if [ -n "$valid_c_dns" ]; then
                                    chosen_dns="$valid_c_dns"
                                    echo "✓ Custom DNS: $(format_dns_for_conf "$chosen_dns")"
                                else
                                    echo "❌ Invalid DNS IP address(es)."
                                    echo "   Enter 1-4 IPv4 IPs (e.g. 1.1.1.1)."
                                fi
                            else
                                echo "⏩ DNS unchanged."
                            fi
                            ;;
                        5)
                            clear_screen
                            hr
                            echo "       🛡️  PROVIDER DNS PRESETS 🛡️        "
                            hr
                            echo "Available Provider Presets:"
                            echo "  1) NordVPN (103.86.96.100, 99.100)"
                            echo "  2) Surfshark (162.252.172.57, +1)"
                            echo "  3) Mullvad Standard (10.64.0.1)"
                            echo "  4) Mullvad Ad-Block (100.64.0.1)"
                            echo "  5) Proton VPN (10.2.0.1)"
                            echo "  6) PIA (10.0.0.243, 10.0.0.242)"
                            echo "  0) 🔙 Cancel"
                            hr
                            printf "Option [0/q back, 1-6]: "
                            if ! read_choice P_PRESET; then return 0; fi
                            case "$P_PRESET" in
                                1) chosen_dns="103.86.96.100 103.86.99.100"; echo "✓ NordVPN DNS selected." ;;
                                2) chosen_dns="162.252.172.57 149.154.159.92"; echo "✓ Surfshark DNS selected." ;;
                                3) chosen_dns="10.64.0.1"; echo "✓ Mullvad DNS selected." ;;
                                4) chosen_dns="100.64.0.1"; echo "✓ Mullvad Ad-Block DNS selected." ;;
                                5) chosen_dns="10.2.0.1"; echo "✓ Proton VPN DNS selected." ;;
                                6) chosen_dns="10.0.0.243 10.0.0.242"; echo "✓ PIA DNS selected." ;;
                                *) echo "⏩ DNS unchanged." ;;
                            esac
                            ;;
                        *) echo "⏩ DNS unchanged." ;;
                    esac
                else
                    echo "DNS Profiles (Static Config Mode):"
                    echo "  1) 📁 Auto-detect from .conf (Default)"
                    echo "  2) Cloudflare (1.1.1.1, 1.0.0.1)"
                    echo "  3) Quad9 (9.9.9.9, 149.112.112.112)"
                    echo "  4) Custom DNS (1 or more IPs)"
                    echo "  5) Known Provider Presets"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-5, 00]: "
                    if ! read_choice DNS_OPT; then return 0; fi
                    case "$DNS_OPT" in
                        00) return 99 ;;
                        1)
                            set_config_value "DNS" ""
                            uci -q delete "network.${INTERFACE}.dns"
                            uci commit network 2>/dev/null
                            ubus call network reload >/dev/null 2>&1
                            /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null
                            print_change "DNS" "$old_dns_disp" "Auto (.conf)"
                            if confirm_prompt "Run leak test to verify?" "y"; then
                                launch_tool leak-test
                                [ $? -eq 99 ] && return 99
                            else
                                pause
                            fi
                            [ "$auto_exit" -eq 1 ] && return 0
                            continue
                            ;;
                        2) chosen_dns="1.1.1.1 1.0.0.1"; echo "✓ Cloudflare DNS selected." ;;
                        3) chosen_dns="9.9.9.9 149.112.112.112"; echo "✓ Quad9 DNS selected." ;;
                        4)
                            echo ""
                            echo "Enter 1 or more DNS IPs (comma or space"
                            echo "separated, e.g. 1.1.1.1, 1.0.0.1):"
                            printf "DNS IPs [0/q cancel]: "
                            if ! read_choice CUSTOM_DNS; then return 0; fi
                            CUSTOM_DNS=$(echo "$CUSTOM_DNS" | tr -d '\r')
                            if [ -n "$CUSTOM_DNS" ] && [ "$CUSTOM_DNS" != "0" ] && [ "$CUSTOM_DNS" != "q" ] && [ "$CUSTOM_DNS" != "Q" ]; then
                                local valid_c_dns=$(validate_dns_list "$CUSTOM_DNS")
                                if [ -n "$valid_c_dns" ]; then
                                    chosen_dns="$valid_c_dns"
                                    echo "✓ Custom DNS: $(format_dns_for_conf "$chosen_dns")"
                                else
                                    echo "❌ Invalid DNS IP address(es)."
                                    echo "   Enter 1-4 IPv4 IPs (e.g. 1.1.1.1)."
                                fi
                            else
                                echo "⏩ DNS unchanged."
                            fi
                            ;;
                        5)
                            clear_screen
                            hr
                            echo "       🛡️  PROVIDER DNS PRESETS 🛡️        "
                            hr
                            echo "Available Provider Presets:"
                            echo "  1) NordVPN (103.86.96.100, 99.100)"
                            echo "  2) Surfshark (162.252.172.57, +1)"
                            echo "  3) Mullvad Standard (10.64.0.1)"
                            echo "  4) Mullvad Ad-Block (100.64.0.1)"
                            echo "  5) Proton VPN (10.2.0.1)"
                            echo "  6) PIA (10.0.0.243, 10.0.0.242)"
                            echo "  0) 🔙 Cancel"
                            hr
                            printf "Option [0/q back, 1-6]: "
                            if ! read_choice P_PRESET; then return 0; fi
                            case "$P_PRESET" in
                                1) chosen_dns="103.86.96.100 103.86.99.100"; echo "✓ NordVPN DNS selected." ;;
                                2) chosen_dns="162.252.172.57 149.154.159.92"; echo "✓ Surfshark DNS selected." ;;
                                3) chosen_dns="10.64.0.1"; echo "✓ Mullvad DNS selected." ;;
                                4) chosen_dns="100.64.0.1"; echo "✓ Mullvad Ad-Block DNS selected." ;;
                                5) chosen_dns="10.2.0.1"; echo "✓ Proton VPN DNS selected." ;;
                                6) chosen_dns="10.0.0.243 10.0.0.242"; echo "✓ PIA DNS selected." ;;
                                *) echo "⏩ DNS unchanged." ;;
                            esac
                            ;;
                        *) echo "⏩ DNS unchanged." ;;
                    esac
                fi
                if [ -n "$chosen_dns" ]; then
                    local _dns_out="" _dns_msg=""
                    if _dns_out=$("${HELPERS_DIR}/settings_api.sh" --set dns "$chosen_dns" 2>/dev/null) && printf '%s\n' "$_dns_out" | grep -q '"status":"ok"'; then
                        print_change "DNS" "$old_dns_disp" "$(format_dns_for_conf "$chosen_dns")"
                        if confirm_prompt "Run leak test to verify?" "y"; then
                            launch_tool leak-test
                            [ $? -eq 99 ] && return 99
                        else
                            pause
                        fi
                    else
                        _dns_msg=$(printf '%s\n' "$_dns_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                        printf '%s\n' "❌ ${_dns_msg:-Failed to update DNS.}" | fold -s -w 42
                        pause
                    fi
                else
                    pause
                fi
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            6)
                launch_tool maint-autopilot
                [ $? -eq 99 ] && return 99
                load_config
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            11)
                echo ""
                echo "Current VPN Interface: ${CFG_INTERFACE:-auto (${INTERFACE})}"
                printf "VPN interface ['auto' clear, 0 back]: "
                local _new_if=""
                if ! read_choice _new_if; then return 0; fi
                _new_if=$(printf '%s' "$_new_if" | tr -d '\r ')
                if [ -n "$_new_if" ] && [ "$_new_if" != "0" ] && [ "$_new_if" != "q" ] && [ "$_new_if" != "Q" ]; then
                    apply_adv_setting INTERFACE "$_new_if"
                    load_config
                else
                    echo "⏩ VPN interface unchanged."
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            12)
                echo ""
                echo "Current WAN Gateway: ${CFG_WAN_GW:-auto}"
                printf "WAN gateway IP ['auto' clear, 0 back]: "
                local _new_gw=""
                if ! read_choice _new_gw; then return 0; fi
                _new_gw=$(printf '%s' "$_new_gw" | tr -d '\r ')
                if [ -n "$_new_gw" ] && [ "$_new_gw" != "0" ] && [ "$_new_gw" != "q" ] && [ "$_new_gw" != "Q" ]; then
                    apply_adv_setting WAN_GW "$_new_gw"
                    load_config
                else
                    echo "⏩ WAN gateway unchanged."
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            2)
                local curr_ks=$(get_killswitch_status)
                if [ "$curr_ks" = "1" ]; then
                    if confirm_killswitch_off; then
                        set_killswitch_state 0
                        print_change "Kill Switch" "ON (Strict)" "OFF (Permissive)"
                    else
                        echo "⏩ Kill Switch remains ON (Strict)."
                    fi
                else
                    set_killswitch_state 1
                    print_change "Kill Switch" "OFF (Permissive)" "ON (Strict)"
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;

            16)
                LED_HELPER="${INSTALL_DIR}/helpers/led_manager.sh"
                run_helper "$LED_HELPER" "Hardware LED Manager"
                [ $? -eq 99 ] && return 99
                ;;
            9)
                echo ""
                local curr_ka=$(get_config_value "KEEPALIVE" "25")
                curr_ka=$(echo "$curr_ka" | tr -dc '0-9')
                curr_ka=${curr_ka:-25}
                local old_ka_lbl="${curr_ka}s"
                [ "$curr_ka" = "0" ] && old_ka_lbl="0 (off)"
                printf "Keepalive [0 off, 5-120, now %s]: " "$curr_ka"
                if ! read_choice NEW_KA; then return 0; fi
                NEW_KA=$(echo "$NEW_KA" | tr -d '\r ' | awk '{print $1}')
                if [ -n "$NEW_KA" ]; then
                    local _ka_out="" _ka_msg=""
                    if [ "$NEW_KA" = "0" ]; then
                        if _ka_out=$("${HELPERS_DIR}/settings_api.sh" --set keepalive 0 2>/dev/null) && printf '%s\n' "$_ka_out" | grep -q '"status":"ok"'; then
                            print_change "Keepalive" "$old_ka_lbl" "0 (off)"
                        else
                            _ka_msg=$(printf '%s\n' "$_ka_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                            printf '%s\n' "❌ ${_ka_msg:-Failed to update Keepalive.}" | fold -s -w 42
                        fi
                    elif echo "$NEW_KA" | grep -qE '^[0-9]+$' && [ "$NEW_KA" -ge 5 ] && [ "$NEW_KA" -le 120 ]; then
                        if _ka_out=$("${HELPERS_DIR}/settings_api.sh" --set keepalive "$NEW_KA" 2>/dev/null) && printf '%s\n' "$_ka_out" | grep -q '"status":"ok"'; then
                            print_change "Keepalive" "$old_ka_lbl" "${NEW_KA}s"
                        else
                            _ka_msg=$(printf '%s\n' "$_ka_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                            printf '%s\n' "❌ ${_ka_msg:-Failed to update Keepalive.}" | fold -s -w 42
                        fi
                    else
                        echo "❌ Invalid keepalive (0=off, 5-120s)."
                    fi
                else
                    echo "⏩ Keepalive unchanged."
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            8)
                select_ipv6_policy
                [ $? -eq 99 ] && return 99
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            13)
                advanced_menu
                [ $? -eq 99 ] && return 99
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            14)
                echo ""
                echo "Current Label: ${site_lbl:-unset (hostname)}"
                printf "New Site Label ['clear', 0 back]: "
                local new_lbl=""
                if ! read_choice new_lbl; then return 0; fi
                if [ -n "$new_lbl" ] && [ "$new_lbl" != "0" ] && [ "$new_lbl" != "q" ] && [ "$new_lbl" != "Q" ]; then
                    apply_adv_setting SITE_LABEL "$new_lbl"
                else
                    echo "⏩ Site label unchanged."
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            10)
                clear_screen
                hr
                echo "       🎛️  FLIGHT PRESET MODE 🎛️        "
                hr
                echo " Current: ${fp_val:-wholehome}"
                hd
                echo "  1) 📺 Streaming (Pool HA, 4MB Buf)"
                echo "  2) 🎮 Gaming (KA 15s, 50% Cap, RPS)"
                echo "  3) 🧲 P2P / Seed (32K CT, Strict KS)"
                echo "  4) 🔒 Privacy (Strict KS, Block IPv6)"
                echo "  5) 🏠 Whole-Home (Pool HA, Strict KS)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-5, 00]: "
                local fp_sel="" fp_target=""
                if ! read_choice fp_sel; then return 0; fi
                case "$fp_sel" in
                    00) return 99 ;;
                    1) fp_target="streaming" ;;
                    2) fp_target="gaming" ;;
                    3) fp_target="p2p" ;;
                    4) fp_target="privacy" ;;
                    5) fp_target="wholehome" ;;
                    *) echo "⏩ Preset unchanged." ;;
                esac
                if [ -n "$fp_target" ]; then
                    apply_adv_setting FLIGHT_PRESET "$fp_target"
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            15)
                clear_screen
                local cur_tf=$(get_config_value "TIME_FORMAT" "24h")
                hr
                echo "       🕒  TIME DISPLAY FORMAT 🕒         "
                hr
                echo " Current: ${cur_tf:-24h}"
                hd
                echo "  1) 🕒 24h (Military 22:00) [Default]"
                echo "  2) 🕰️  12h (AM/PM 10:00 PM)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-2, 00]: "
                local tf_sel="" tf_target=""
                if ! read_choice tf_sel; then return 0; fi
                case "$tf_sel" in
                    00) return 99 ;;
                    1) tf_target="24h" ;;
                    2) tf_target="12h" ;;
                    *) echo "⏩ Time format unchanged." ;;
                esac
                if [ -n "$tf_target" ]; then
                    apply_adv_setting TIME_FORMAT "$tf_target"
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            17)
                if [ "$m_ac" = "[*]" ]; then
                    apply_adv_setting AUTO_CONNECT 1
                else
                    apply_adv_setting AUTO_CONNECT 0
                fi
                load_config
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            18)
                clear_screen
                local cur_clk=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
                hr
                echo "     🕒  BOOT & CLOCK DRIFT SYNC 🕒      "
                hr
                echo " Current: ${cur_clk:-auto_https}"
                hd
                echo "  1) 🟢 Auto HTTPS/NTP [Default]"
                echo "  2) 🟡 Standard NTP Only (sysntpd)"
                echo "  3) ⚪ Off (Manual Clock)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-3, 00]: "
                local clk_sel="" clk_target=""
                if ! read_choice clk_sel; then return 0; fi
                case "$clk_sel" in
                    00) return 99 ;;
                    1) clk_target="auto_https" ;;
                    2) clk_target="ntp_only" ;;
                    3) clk_target="off" ;;
                    *) echo "⏩ Clock sync mode unchanged." ;;
                esac
                if [ -n "$clk_target" ]; then
                    apply_adv_setting CLOCK_SYNC_MODE "$clk_target"
                    load_config
                fi
                pause
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            [pP]|pause)
                interactive_pause_vpn_menu
                [ $? -eq 99 ] && return 99
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            [eE]|editor)
                cli_editor_menu
                [ $? -eq 99 ] && return 99
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
            [lL])
                echo "Language Packs (0 KB flash overhead):"
                echo " en fa zh ru ar uk tr vi my th"
                echo " id es pt fr de pl hi ja ko"
                printf "Select language code: "
                local l_c=""
                if ! read_choice l_c; then return 0; fi
                [ -n "$l_c" ] && sh "${HELPERS_DIR}/i18n_manager.sh" --set "$l_c"
                pause
                ;;
            00)
                return 99
                ;;
            0|[qQ]|[bB]|back|Back)
                return 0
                ;;
            *)
                [ "$auto_exit" -eq 1 ] && return 0
                ;;
        esac
    done
}

settings_menu "$@"
exit $?
