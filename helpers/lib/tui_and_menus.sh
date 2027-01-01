#!/bin/sh
# ==============================================================================
# WGOPilot™ Helper Sub-Library: Interactive CLI Menus, Navigation & Interface Search (tui_and_menus.sh)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Sourced automatically by helpers/common.sh
# ==============================================================================

# CLI Usability Plumbing (shared by every interactive menu)
# ==============================================================================

# Is a human at the keyboard? (0 = yes). Scripts/cron/RPC always return 1.
is_interactive_tty() {
    [ "$WGOPILOT_NON_INTERACTIVE" = "1" ] && return 1
    [ "$WGOPILOT_NO_PROMPT" = "1" ] && return 1
    [ -t 0 ] || return 1
    return 0
}

# read_choice VAR
# Reads one line from stdin, strips CR and leading/trailing whitespace.
# Returns 1 on EOF / closed stdin (SSH drop, piped run) so menu loops can exit
# instead of spinning:   if ! read_choice OPT; then return 0; fi
read_choice() {
    is_interactive_tty || return 1
    local _rc_v="" _rc_esc=""
    IFS= read -r _rc_v || return 1
    case "$_rc_v" in
        "")
            eval "$1=''"
            return 0
            ;;
        [0-9a-zA-Z]|[0-9a-zA-Z][0-9a-zA-Z])
            eval "$1=\$_rc_v"
            return 0
            ;;
    esac
    _rc_esc=$(printf '\033')
    _rc_v=$(printf '%s' "$_rc_v" | tr -d '\r' | sed -E \
        -e "s/${_rc_esc}\\[[0-9;?]*[A-Za-z~]//g" \
        -e "s/${_rc_esc}O[A-Za-z]//g" \
        -e "s/${_rc_esc}//g" \
        -e 's/^[[:space:]]*//' \
        -e 's/[[:space:]]*$//')
    eval "$1=\$_rc_v"
    return 0
}

# Persistent "last action" feedback line (replaces 1-second flash messages).
set_last_msg() { WGOPILOT_LAST_MSG="$1"; }
echo_last_msg() {
    if [ -n "$WGOPILOT_LAST_MSG" ]; then
        printf ' ✓ %s\n' "$(printf '%s' "$WGOPILOT_LAST_MSG" | cut -c1-38)"
        hd
        WGOPILOT_LAST_MSG=""
    fi
}

# print_change <label> <old> <new>  -> "✓ MTU: 1420 → 1380"
print_change() {
    local _lbl="$1" _old="${2:-unset}" _new="${3:-unset}"
    if [ "$_old" = "$_new" ]; then
        echo "✓ ${_lbl}: ${_new} (unchanged)"
    else
        echo "✓ ${_lbl}: ${_old} → ${_new}"
    fi
}

# confirm_killswitch_off -> 0 only if the user explicitly confirms disabling the
# Cabin Seal. Non-interactive callers get 1 (never silently disable).
confirm_killswitch_off() {
    is_interactive_tty || return 1
    echo ""
    echo "⚠️  Turning OFF Cabin Seal lets LAN"
    echo "   traffic leak via WAN if VPN drops."
    confirm_prompt "Disable Cabin Seal now?" "n" "firewall"
}

# is_away_mode_active -> 0 when Remote Management Guard (Away Mode) is enabled
is_away_mode_active() {
    local rg=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
    [ "$rg" = "1" ] || [ "$rg" = "true" ]
}

# confirm_away_mode_change <action_label> -> 0 when not in Away Mode, non-interactive, or user confirms 'y'
confirm_away_mode_change() {
    local _act="${1:-VPN / Network change}"
    is_interactive_tty || return 0
    is_away_mode_active || return 0
    echo ""
    hr
    echo " ✈️  AWAY MODE ACTIVE (REMOTE GUARD ON)   "
    hr
    wrap_banner_line "Action: ${_act}" 38 "  " "  "
    hd
    echo "  Making this change while remote may"
    echo "  briefly interrupt or drop your active"
    echo "  VPN or remote management session."
    hr
    confirm_prompt "Proceed with change?" "n" "server"
}

# confirm_disconnect_with_ks -> prompts when Away Mode is active OR when Cabin Seal (Kill Switch) is STRICT
confirm_disconnect_with_ks() {
    is_interactive_tty || return 0
    if is_away_mode_active; then
        confirm_away_mode_change "Disconnect Outbound VPN Tunnel"
        return $?
    fi
    local _ks=$(get_killswitch_status 2>/dev/null)
    if [ "$_ks" = "1" ] || [ "${KILL_SWITCH:-1}" = "1" ]; then
        echo ""
        echo "🔒 Cabin Seal (Kill Switch) is STRICT."
        echo "   Normal LAN internet stays blocked while"
        echo "   the VPN is down unless Cabin Seal is"
        echo "   switched to OPEN (Option A)."
        echo "   Tip: Need temporary WAN? Use 'J' or"
        echo "   'wgopilot pause 15' (auto-reseals)."
        confirm_prompt "Disconnect VPN tunnel now?" "n" "firewall"
        return $?
    fi
    return 0
}

# next_actions "KEY|Label" ["KEY|Label" ...]
# Renders a "Next:" footer on result screens and reads one choice into
# NEXT_ACT (lower-cased; "" = Enter/back, "00" = Main Cockpit). Empty items are
# skipped so callers can include actions conditionally. Non-interactive runs
# return immediately with NEXT_ACT="".
next_actions() {
    NEXT_ACT=""
    is_interactive_tty || return 0
    hd
    echo " Next:"
    local _na_p
    for _na_p in "$@"; do
        [ -z "$_na_p" ] && continue
        printf "  %s) %s\n" "${_na_p%%|*}" "${_na_p#*|}"
    done
    echo "  0) ⬅️ Previous Menu (or Enter/q)"
    printf "Next [Enter/0/q %s]: " "$(echo "${NEXT_BACK_LABEL:-Back}" | tr 'A-Z' 'a-z')"
    read_choice NEXT_ACT || NEXT_ACT=""
    NEXT_ACT=$(printf '%s' "$NEXT_ACT" | tr 'A-Z' 'a-z')
    return 0
}

# get_vpn_pause_status_label -> prints short <= 28-col label; returns 0 when paused, 1 otherwise
get_vpn_pause_status_label() {
    if [ -f /tmp/wgopilot_pause_until ]; then
        local _pu _now _pid _rem_m
        _pu=$(tr -dc '0-9' < /tmp/wgopilot_pause_until 2>/dev/null)
        _now=$(date +%s 2>/dev/null || echo 0)
        _pid=""
        [ -f /tmp/wgopilot_pause.pid ] && _pid=$(tr -dc '0-9' < /tmp/wgopilot_pause.pid 2>/dev/null)
        if [ -n "$_pu" ] && [ "$_pu" -gt "$_now" ] 2>/dev/null; then
            _rem_m=$(( (_pu - _now + 59) / 60 ))
            echo "⏸️ Paused (${_rem_m}m left)"
            return 0
        elif [ -n "$_pid" ] && kill -0 "$_pid" 2>/dev/null; then
            echo "⏸️ Paused (<1m left)"
            return 0
        fi
    fi
    if is_tunnel_active 2>/dev/null; then
        echo "🟢 Tunnel Active"
    else
        echo "⚪ Tunnel Offline"
    fi
    return 1
}

# interactive_pause_vpn_menu -> 42-col interactive Pause / Resume VPN menu
# Propagates 99 for Main Cockpit; 0 otherwise.
interactive_pause_vpn_menu() {
    while true; do
        load_config
        clear_screen
        local _p_lbl="" _is_paused=0
        if _p_lbl=$(get_vpn_pause_status_label); then
            _is_paused=1
        fi
        hr
        echo "     ⏸️  PAUSE / RESUME VPN TUNNEL        "
        hr
        printf " Status : %s\n" "$_p_lbl"
        hd
        echo " Temporarily routes LAN over direct ISP"
        echo " WAN and auto-reconnects + re-seals when"
        echo " the timer expires (1-120 minutes)."
        hd
        echo "  1) ⏸️  Pause for 5 minutes"
        echo "  2) ⏸️  Pause for 15 minutes (Default)"
        echo "  3) ⏸️  Pause for 30 minutes"
        echo "  4) ⏸️  Pause for 60 minutes"
        echo "  5) ⏱️  Custom duration (1-120 mins)"
        if [ "$_is_paused" -eq 1 ]; then
            echo "  R) ▶️  Resume VPN & Re-Seal Now"
        else
            echo "  R) ▶️  Reconnect / Resume VPN Now"
        fi
        hd
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-5, R, 00]: "
        local _p_opt="" _mins=""
        if ! read_choice _p_opt; then return 0; fi
        case "$_p_opt" in
            00) return 99 ;;
            0|[qQ]|"") return 0 ;;
            1) _mins=5 ;;
            2) _mins=15 ;;
            3) _mins=30 ;;
            4) _mins=60 ;;
            5)
                printf "Pause minutes [1-120, 0 cancel]: "
                if ! read_choice _mins; then return 0; fi
                if [ -z "$_mins" ] || [ "$_mins" = "0" ]; then
                    echo "⏩ Pause cancelled."
                    sleep 1
                    continue
                fi
                if ! printf '%s' "$_mins" | grep -qE '^[0-9]+$' || [ "$_mins" -lt 1 ] || [ "$_mins" -gt 120 ]; then
                    echo "❌ Enter 1 to 120 minutes."
                    sleep 1
                    continue
                fi
                ;;
            [rR]|resume)
                echo ""
                echo "▶️ Resuming VPN tunnel..."
                resume_vpn_tunnel
                pause
                return 0
                ;;
            *)
                echo "⏩ Invalid choice."
                sleep 1
                continue
                ;;
        esac
        if [ -n "$_mins" ]; then
            if ! confirm_away_mode_change "Pause Outbound VPN (${_mins}m)"; then
                echo "⏩ Pause cancelled."
                sleep 1
                continue
            fi
            echo ""
            pause_vpn_tunnel "$_mins"
            pause
            return 0
        fi
    done
}

# ------------------------------------------------------------------------------
# Related Tools (CLI mirror of the Web Cockpit RELATED_CARD_MENUS)
# ------------------------------------------------------------------------------

# tool_label <tool_id> -> 42-col safe menu label
tool_label() {
    case "$1" in
        vpn-pause)            echo "⏸️  Pause / Resume VPN" ;;
        settings-group)       echo "🛡️  Server Group (8 Types)" ;;
        settings-core)        echo "⚙️  Tunnel & Network Preferences" ;;
        settings-dns)         echo "🛡️  DNS Profile" ;;
        settings-mtu)         echo "📏 MTU Size" ;;
        settings-ipv6)        echo "🌐 IPv6 Routing Policy" ;;
        settings-ks)          echo "🔒 Cabin Seal (Kill Switch)" ;;
        settings-advanced)    echo "🔬 Advanced (Hijack/DoT/QUIC)" ;;
        settings-aliases)     echo "🏷️  Destination Aliases" ;;
        settings-vault)       echo "🔑 Key & Token Manager" ;;
        settings-workload)    echo "🎯 Workload Optimizer" ;;
        settings-portforward) echo "⚡ VPN Port Forwarding" ;;
        settings-mtu-probe)   echo "📐 Auto-MTU Path Probe" ;;
        settings-dns-race)    echo "⚡ DNS Resolver Speed Race" ;;
        diag-bottleneck)      echo "🏎️  ISP vs VPN Bottleneck" ;;
        diag-analyzer)        echo "🩺 Self-Analyzer (Auto-Fix)" ;;
        diag-logs)            echo "📋 Flight Recorder Log" ;;
        diag-probe)           echo "🔧 System Diagnostics Probe" ;;
        leak-test)            echo "🛡️  Leak Test Audit" ;;
        speedtest)            echo "🚀 Speed Test (Throughput)" ;;
        software-updates)     echo "⬆️  Software Updates" ;;
        maint-autopilot)      echo "✈️  Autopilot Watchdog" ;;
        maint-standby)        echo "⚡ Warm Standby Failover" ;;
        maint-cron)           echo "⏰ Scheduled Tasks (Cron)" ;;
        maint-firewall)       echo "🧱 Firewall Rules Inspector" ;;
        maint-repair)         echo "🛠️  Maintenance Hangar" ;;
        backup-main)          echo "💾 Backup & Restore" ;;
        notif-engine)         echo "🔔 Push Notifications" ;;
        server-main)          echo "🛩️  Inbound VPN Server" ;;
        server-remote-guard)  echo "🛫 Remote Guard (Away Mode)" ;;
        ovpn-engine)          echo "🛡️  Stealth TCP 443 (for OpenVPN®)" ;;
        configs-list)         echo "📁 Tunnel Configs (.conf)" ;;
        split-devices)        echo "📱 Device Bypass (LAN -> WAN)" ;;
        split-presets)        echo "⚡ 1-Click App & Domain Presets" ;;
        split-network)        echo "🔌 Interface/Subnet Bypass" ;;
        split-domains)        echo "🔀 Domain Bypass Rules" ;;
        split-inspect)        echo "🔎 Live Device Inspector" ;;
        quick-setup)          echo "🚀 Flight Wizards (All 10)" ;;
        qs-dial-home)         echo "🏠 Flight Wizard: Dial-Home Server" ;;
        qs-self-healing)      echo "✈️  Flight Wizard: Self-Heal Failover" ;;
        qs-streaming-bypass)  echo "📺 Flight Wizard: Stream/Bank Bypass" ;;
        qs-family-shield)     echo "👨‍👩‍👧‍👦 Flight Wizard: Family Shield" ;;
        qs-outage-alerts)     echo "🔔 Flight Wizard: Outage Alerts" ;;
        qs-restricted-wifi)   echo "🏨 Flight Wizard: Hotel/Campus Wi-Fi" ;;
        qs-console-nat)       echo "🎮 Flight Wizard: Console Open-NAT" ;;
        qs-ovpn-fallback)     echo "🛡️  Flight Wizard: TCP :443 Backup" ;;
        qs-datacap-saver)     echo "📡 Flight Wizard: 5G/Hotspot Saver" ;;
        *)                    echo "$1" ;;
    esac
}

# launch_tool <tool_id>  -> opens the tool and returns to the caller.
# Propagates 99 (jump to Main Cockpit).
launch_tool() {
    local _t="$1" _rc=0
    local _adv="${ADVISOR_HELPER:-${HELPERS_DIR}/network_advisor.sh}"
    case "$_t" in
        vpn-pause)            interactive_pause_vpn_menu ;;
        settings-group)       select_server_group ;;
        settings-core)        run_helper "$SETTINGS_HELPER" "Tunnel & Network Preferences" ;;
        settings-dns)         run_helper "$SETTINGS_HELPER" "DNS Profile" --dns ;;
        settings-mtu)         run_helper "$SETTINGS_HELPER" "MTU Size" --mtu ;;
        settings-ipv6)        run_helper "$SETTINGS_HELPER" "IPv6 Policy" --ipv6 ;;
        settings-ks)          run_helper "$SETTINGS_HELPER" "Cabin Seal" --ks ;;
        settings-advanced)    run_helper "$SETTINGS_HELPER" "Advanced Settings" --advanced ;;
        settings-aliases)     run_helper "$ALIAS_HELPER" "Destination Alias Manager" ;;
        settings-vault)       run_helper "$KEY_HELPER" "Key & Token Manager" ;;
        settings-workload)    run_helper "${OPTIMIZER_HELPER:-${HELPERS_DIR}/optimizer.sh}" "Workload Optimizer" ;;
        settings-portforward) run_helper "$PORT_FORWARD_HELPER" "VPN Port Forwarding" ;;
        settings-mtu-probe)   clear_screen; run_helper "$_adv" "Auto-MTU Probe" --mtu-probe ;;
        settings-dns-race)    clear_screen; run_helper "$_adv" "DNS Speed Race" --dns-race ;;
        diag-bottleneck)      clear_screen; run_helper "$_adv" "Bottleneck Analyzer" --bottleneck ;;
        split-inspect)        clear_screen; run_helper "$_adv" "Live Device Inspector" --inspect-device ;;
        diag-analyzer)        clear_screen; run_helper "$DIAG_HELPER" "Self-Analyzer" --self-analyze ;;
        diag-logs)            run_helper "$AUTOPILOT_HELPER" "Flight Recorder" --view-log ;;
        diag-probe)           run_helper "$DIAG_HELPER" "System Diagnostics" ;;
        leak|leak-test)       run_helper "$LEAK_HELPER" "Leak Test Audit" ;;
        speed|speedtest)      clear_screen; run_helper "$BENCH_HELPER" "Speed Test" --throughput ;;
        software-updates)     run_helper "$UPDATE_HELPER" "Software Updates" --menu ;;
        maint-autopilot)      run_helper "$AUTOPILOT_HELPER" "Autopilot Watchdog" --cron ;;
        maint-standby)        run_helper "$STANDBY_HELPER" "Warm Standby" ;;
        maint-cron)           run_helper "$CRON_HELPER" "Scheduled Tasks" ;;
        maint-firewall)       run_helper "$FW_HELPER" "Firewall Rules Inspector" ;;
        maint-repair)         run_helper "$REPAIR_HELPER" "Maintenance Hangar" ;;
        backup-main)          run_helper "$BACKUP_HELPER" "Backup & Restore" ;;
        notif-engine)         run_helper "$NOTIFY_HELPER" "Push Notifications" ;;
        server-main)          run_helper "$SERVER_HELPER" "Inbound VPN Server" ;;
        server-remote-guard)  run_helper "$SERVER_HELPER" "Remote Guard" --remote-guard ;;
        ovpn-engine)          run_helper "${HELPERS_DIR}/openvpn_engine.sh" "OpenVPN Engine" --menu ;;
        configs-list)         run_helper "$CONFIG_HELPER" "Tunnel Configs" ;;
        split-devices)        run_helper "$SPLIT_HELPER" "Device Bypass" --devices-menu ;;
        split-presets)        run_helper "$SPLIT_HELPER" "Domain Presets" --presets-menu ;;
        split-network)        run_helper "$SPLIT_HELPER" "Interface Bypass" --network-menu ;;
        split-domains)        run_helper "$DOMAIN_HELPER" "Domain Bypass" ;;
        quick-setup)          run_helper "${QUICK_SETUP_HELPER:-${HELPERS_DIR}/quick_setup.sh}" "Flight Wizards" --menu ;;
        qs-*)                 run_helper "${QUICK_SETUP_HELPER:-${HELPERS_DIR}/quick_setup.sh}" "Flight Wizards" "$_t" ;;
        *) return 0 ;;
    esac
    _rc=$?
    [ "$_rc" -eq 99 ] && return 99
    return 0
}

# related_tool_ids <menu_key> -> space-separated tool ids (mirrors app.js
# RELATED_CARD_MENUS so Web and CLI offer the same "next" tools).
related_tool_ids() {
    case "$1" in
        cockpit)       echo "vpn-pause ovpn-engine settings-group settings-aliases settings-core software-updates settings-workload maint-autopilot server-remote-guard split-domains" ;;
        servers)       echo "settings-group settings-aliases settings-core maint-autopilot maint-standby settings-vault" ;;
        configs)       echo "ovpn-engine settings-core maint-autopilot maint-standby settings-vault" ;;
        ovpn)          echo "vpn-pause configs-list settings-core maint-autopilot settings-vault" ;;
        split)         echo "split-devices split-domains split-presets split-inspect settings-advanced" ;;
        split-devices) echo "split-domains split-presets split-inspect settings-advanced settings-core" ;;
        split-presets) echo "split-domains split-devices settings-workload" ;;
        split-domains) echo "split-presets split-devices settings-dns-race settings-dns" ;;
        split-network) echo "split-devices split-domains settings-advanced" ;;
        leak)          echo "settings-dns settings-ipv6 settings-advanced settings-dns-race" ;;
        server)        echo "server-remote-guard notif-engine settings-core" ;;
        remote-guard)  echo "server-main notif-engine settings-core" ;;
        stealth)       echo "ovpn-engine settings-mtu settings-dns settings-advanced backup-main" ;;
        settings)      echo "vpn-pause settings-group software-updates settings-advanced settings-aliases settings-vault maint-autopilot server-remote-guard" ;;
        advanced)      echo "settings-core settings-workload split-devices leak-test server-remote-guard" ;;
        updates)       echo "settings-core maint-autopilot maint-cron backup-main" ;;
        workload)      echo "settings-mtu-probe settings-dns-race settings-advanced split-domains speedtest" ;;
        portfwd)       echo "settings-vault settings-workload settings-advanced" ;;
        aliases)       echo "settings-core maint-autopilot settings-vault" ;;
        vault)         echo "settings-core settings-advanced maint-autopilot" ;;
        speed)         echo "settings-workload settings-mtu-probe settings-dns-race diag-bottleneck settings-core" ;;
        diag)          echo "diag-analyzer settings-vault settings-mtu-probe maint-autopilot leak-test" ;;
        logs)          echo "maint-autopilot maint-standby notif-engine settings-core" ;;
        autopilot)     echo "maint-standby software-updates notif-engine maint-cron server-remote-guard" ;;
        standby)       echo "maint-autopilot configs-list settings-aliases notif-engine" ;;
        firewall)      echo "settings-ks settings-advanced split-devices leak-test" ;;
        cron)          echo "software-updates maint-autopilot settings-core notif-engine" ;;
        repair)        echo "software-updates settings-core settings-vault backup-main" ;;
        notify)        echo "server-remote-guard maint-autopilot settings-advanced" ;;
        backup)        echo "software-updates settings-core settings-aliases split-domains settings-vault" ;;
        quick-setup|qs|flight-wizards) echo "qs-streaming-bypass qs-self-healing qs-family-shield qs-dial-home qs-outage-alerts qs-restricted-wifi qs-ovpn-fallback qs-console-nat qs-datacap-saver settings-core" ;;
        qs-dial-home)        echo "server-main server-remote-guard notif-engine settings-core" ;;
        qs-self-healing)     echo "maint-autopilot maint-standby notif-engine maint-cron settings-core" ;;
        qs-streaming-bypass) echo "split-presets split-domains split-devices settings-dns settings-ipv6" ;;
        qs-family-shield)    echo "leak-test settings-dns settings-advanced maint-cron" ;;
        qs-outage-alerts)    echo "notif-engine server-remote-guard maint-autopilot settings-advanced" ;;
        qs-restricted-wifi)  echo "settings-advanced settings-mtu ovpn-engine leak-test" ;;
        qs-console-nat)      echo "settings-portforward settings-workload split-devices settings-advanced" ;;
        qs-ovpn-fallback)    echo "ovpn-engine configs-list maint-autopilot settings-vault" ;;
        qs-datacap-saver)    echo "settings-core maint-autopilot split-devices speedtest" ;;
        *)             echo "settings-core leak-test" ;;
    esac
}

# echo_related_hint -> standard one-line footer entry for sub-menus
echo_related_hint() {
    echo "  J) 🔗 Related tools"
}

# related_tools_menu <menu_key> [title]
# In-place pop-up listing related tools; returns to the calling menu.
# Returns 99 if the user (or a launched tool) jumps to Main Cockpit.
related_tools_menu() {
    local _key="$1" _title="${2:-$1}"
    local _ids _id _i _sel _choice _rc
    _ids=$(related_tool_ids "$_key")
    while true; do
        clear_screen
        hr
        printf '   🔗  RELATED: %s\n' "$(printf '%s' "$_title" | tr 'a-z' 'A-Z' | cut -c1-24)"
        hr
        _i=0
        for _id in $_ids; do
            _i=$((_i + 1))
            printf "  %d) %s\n" "$_i" "$(tool_label "$_id")"
        done
        hd
        echo "  0) 🔙 Back (or 'q')"
        [ "$WGOPILOT_CONTEXT" = "menu" ] && echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-%d, 00]: " "$_i"
        if ! read_choice _choice; then return 0; fi
        case "$_choice" in
            00) return 99 ;;
            0|q|Q|"") return 0 ;;
        esac
        case "$_choice" in
            *[!0-9]*) continue ;;
        esac
        _sel=""
        _i=0
        for _id in $_ids; do
            _i=$((_i + 1))
            [ "$_i" -eq "$_choice" ] 2>/dev/null && _sel="$_id"
        done
        [ -z "$_sel" ] && continue
        launch_tool "$_sel"
        _rc=$?
        [ "$_rc" -eq 99 ] && return 99
    done
}

# cli_interface_search [query]
# Searches WGOPilot CLI interface menus/tools by keyword.
# If 1 match is found, immediately launches that tool.
# If multiple matches are found, displays a numbered list to let the user choose.
cli_interface_search() {
    local _q="$1" _rc=0
    if [ -z "$_q" ]; then
        clear_screen
        hr
        echo "   🔍  SEARCH INTERFACE & SETTINGS 🔍     "
        hr
        echo " Type a setting or tool keyword:"
        echo " (e.g. pause, group, mtu, dns, kill, qr,"
        echo "  travel, standby, snapshot, framing)"
        hd
        printf "Search [0/q cancel]: "
        if ! read_choice _q; then return 0; fi
    fi
    _q=$(printf '%s' "$_q" | sed 's/^[\/[:space:]]*//;s/[[:space:]]*$//' | tr 'A-Z' 'a-z')
    case "$_q" in
        ""|0|q) return 0 ;;
        00) return 99 ;;
    esac

    local _catalog="
vpn-pause|pause resume snooze unpause temporary wan captive portal timer
settings-group|server group groups standard p2p double vpn multihop secure core onion tor dedicated static port forward streaming
notif-engine|ntfy ntfy.sh discord telegram webhook push notification alert deadman gotify slack
settings-core|provider nordvpn mullvad surfshark protonvpn pia interface core preference site label
settings-dns|dns resolver adguard nextdns cloudflare quad9 peerdns
settings-dns-race|dns race fastest dns benchmark resolver speed
settings-mtu|mtu mss clamping packet size fragmentation 1350 1420 mtu_fix
settings-mtu-probe|mtu probe path mtu pmtu auto-mtu binary search
settings-ipv6|ipv6 nat66 ula dual stack v6
settings-ks|kill switch killswitch cabin seal block leak
settings-advanced|advanced hijack dot doh port 853 port 53 keepalive listen port endpoint port preshared psk table metric ddns led ttl spoof quic
settings-aliases|alias aliases airport iata shortcut city code
settings-vault|vault private key token secret credential encrypt
settings-workload|workload optimizer cpu sqm bufferbloat gaming streaming irq
settings-portforward|port forward forwarding nat-pmp pmp torrent p2p inbound port
server-main|inbound server wgserver home vpn road warrior qr code client peer double hop
server-remote-guard|remote guard away mode vacation auto enable mesh tailscale zerotier
ovpn-engine|openvpn ovpn stealth tcp 443 bridge
configs-list|config configs .conf import upload profile static
split-devices|split tunnel device bypass lan client dhcp smart tv mac ip
split-domains|domain bypass website url dnsmasq nftset
split-presets|preset presets netflix prime disney banking ai chatgpt gemini
split-network|interface bypass subnet vlan guest wifi lan iot br-guest
split-inspect|inspect device live connection conntrack
diag-bottleneck|bottleneck isp vs vpn cpu saturation
diag-analyzer|self-analyzer analyzer doctor check-up auto-fix health check diagnose
diag-probe|system diagnostics probe hardware memory flash network report
diag-logs|flight recorder log logs autopilot log history events trace
leak-test|leak test audit dns leak ipv6 leak webrtc verify security
speedtest|speed test speedometer throughput download upload mbps ping latency
maint-autopilot|autopilot watchdog self heal load threshold
maint-standby|warm standby failover instant swap backup server pin
maint-cron|cron schedule timer cache rebuild airport db
maint-firewall|firewall zone rebuild patch rules masq
maint-repair|repair wizard maintenance hangar fix
software-updates|update updates upgrade version rollback auto-update
backup-main|backup restore snapshot archive tar.gz
travel-stealth|travel anti-dpi link framing preset obfuscation cloak stealth
travel-cover|cover mode neutral gateway presentation disguise discreet
travel-capsule|encrypted snapshot travel capsule archive backup recovery
travel-bootguard|power-loss standby guard cold boot standby protection
travel-briefing|safety guide briefing travel instructions unlock acknowledge
quick-setup|flight wizards flight wizard quick setup wizard guided workflow preset 1-click
qs-dial-home|dial-home dial home travel server road warrior phone laptop qr
qs-self-healing|self-healing failover tunnel watchdog automatic swap
qs-streaming-bypass|streaming banking bypass smart tv netflix hulu prime
qs-family-shield|family shield kids parental adblock safesearch adult block
qs-outage-alerts|outage alert wan ip change push ntfy notification
qs-restricted-wifi|restricted wifi hotel campus dorm hospital port 443
qs-console-nat|console open nat gaming xbox playstation switch port forward
qs-ovpn-fallback|tcp 443 fallback udp blocked openvpn backup
qs-datacap-saver|datacap data cap saver satellite 5g hotspot metered billing
"
    load_config 2>/dev/null
    local _s_ack
    _s_ack=$(get_config_value "STEALTH_ACK" "0")

    _format_search_label() {
        local _tid="$1"
        case "$_tid" in
            travel-stealth)
                if [ "$_s_ack" != "1" ]; then
                    echo "🥷 Anti-DPI Framing (Locked)"
                else
                    echo "🥷 Anti-DPI Link Framing Preset"
                fi
                ;;
            travel-cover)
                if [ "$_s_ack" != "1" ]; then
                    echo "🎭 Cover Mode (Locked)"
                else
                    echo "🎭 Cover Mode (Neutral Gateway)"
                fi
                ;;
            travel-capsule)
                if [ "$_s_ack" != "1" ]; then
                    echo "🧳 Travel Snapshot (Locked)"
                else
                    echo "🧳 Encrypted Travel Snapshot"
                fi
                ;;
            travel-bootguard)
                if [ "$_s_ack" != "1" ]; then
                    echo "🛡️ Power-Loss Guard (Locked)"
                else
                    echo "🛡️ Power-Loss Standby Guard"
                fi
                ;;
            travel-briefing)
                echo "📘 Travel & Privacy Safety Guide"
                ;;
            *)
                tool_label "$_tid"
                ;;
        esac
    }

    _launch_search_tool() {
        local _tid="$1"
        case "$_tid" in
            travel-stealth|travel-cover|travel-capsule|travel-bootguard)
                if [ "$_s_ack" != "1" ]; then
                    echo ""
                    echo "🔒 Read & acknowledge the Safety Guide"
                    echo "   first to unlock these controls."
                    pause "Press Enter to view Safety Guide..."
                    sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --safety-briefing
                    return $?
                fi
                case "$_tid" in
                    travel-stealth)
                        sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --stealth-preset on
                        ;;
                    travel-cover)
                        sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --recover-cover
                        ;;
                    travel-capsule)
                        sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --create-capsule
                        ;;
                    travel-bootguard)
                        sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --cold-boot-guard status
                        ;;
                esac
                ;;
            travel-briefing)
                sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --safety-briefing
                ;;
            *)
                launch_tool "$_tid"
                ;;
        esac
    }

    local _matches="" _cnt=0 _line _tid _kws
    local _oifs="$IFS"
    IFS='
'
    for _line in $_catalog; do
        [ -z "$_line" ] && continue
        _tid="${_line%%|*}"
        _kws="${_line#*|}"
        case " $_kws " in
            *"$_q"*)
                _matches="${_matches} ${_tid}"
                _cnt=$((_cnt + 1))
                ;;
        esac
    done
    IFS="$_oifs"

    if [ "$_cnt" -eq 0 ]; then
        echo ""
        printf "⚠️  No interface item matched '%s'.\n" "$(printf '%s' "$_q" | cut -c1-16)"
        echo "   Tip: Use 'wgopilot --doc' to search"
        echo "   the Knowledge Base."
        sleep 2
        return 0
    elif [ "$_cnt" -eq 1 ]; then
        local _only=""
        for _only in $_matches; do :; done
        echo ""
        printf "🔍 Match: %s\n" "$(_format_search_label "$_only")"
        sleep 1
        _launch_search_tool "$_only"
        return $?
    fi

    while true; do
        clear_screen
        hr
        printf " 🔍  %d MATCHES FOR '%s'\n" "$_cnt" "$(printf '%s' "$_q" | cut -c1-16)"
        hr
        local _i=0 _id
        for _id in $_matches; do
            _i=$((_i + 1))
            printf "  %d) %s\n" "$_i" "$(_format_search_label "$_id")"
        done
        hd
        echo "  /) 🔍 New Search"
        echo "  0) 🔙 Back (or 'q')"
        [ "$WGOPILOT_CONTEXT" = "menu" ] && echo " 00) 🚪 Main Cockpit"
        hr
        printf "Select [0/q back, 1-%d, /]: " "$_i"
        local _ch=""
        if ! read_choice _ch; then return 0; fi
        case "$_ch" in
            00) return 99 ;;
            0|q|Q|"") return 0 ;;
            /*)
                cli_interface_search "${_ch#/}"
                return $?
                ;;
            *[!0-9]*) continue ;;
        esac
        local _sel="" _k=0
        for _id in $_matches; do
            _k=$((_k + 1))
            [ "$_k" -eq "$_ch" ] 2>/dev/null && _sel="$_id"
        done
        [ -z "$_sel" ] && continue
        _launch_search_tool "$_sel"
        _rc=$?
        [ "$_rc" -eq 99 ] && return 99
    done
}

# post_connect_actions <label>
# Shown after a successful connect: verify / speed test / arm standby.
# Returns 99 for Main Cockpit; 0 otherwise. No-op when non-interactive.
post_connect_actions() {
    local _lbl="${1:-VPN tunnel}" _rc
    is_interactive_tty || return 0
    while true; do
        echo ""
        hr
        printf ' 🎉 Connected: %s\n' "$(printf '%s' "$_lbl" | cut -c1-26)"
        NEXT_BACK_LABEL="Cockpit"
        next_actions \
            "V|🛡️  Verify (Leak test)" \
            "R|🚀 Speed test" \
            "W|⚡ Arm Warm Standby"
        NEXT_BACK_LABEL=""
        case "$NEXT_ACT" in
            v) launch_tool leak-test; _rc=$? ;;
            r) launch_tool speedtest; _rc=$? ;;
            w) launch_tool maint-standby; _rc=$? ;;
            00) return 99 ;;
            *) return 0 ;;
        esac
        [ "${_rc:-0}" -eq 99 ] && return 99
        clear_screen
    done
}

run_with_spinner() {
    local _sp_label="$1"
    shift
    if [ ! -t 1 ] || [ "${WGOPILOT_NO_TUI:-0}" = "1" ]; then
        "$@"
        return $?
    fi
    local _sp_trunc
    _sp_trunc=$(printf '%s' "$_sp_label" | cut -c1-32)
    local _sp_rc_file="/tmp/wgopilot_spin_rc.$$"
    rm -f "$_sp_rc_file"
    (
        "$@"
        printf '%s\n' "$?" > "$_sp_rc_file"
    ) &
    local _sp_pid=$!
    local _sp_sec=0
    local _sp_idx=0
    local _sp_ch='|'
    trap 'kill "$_sp_pid" 2>/dev/null; rm -f "$_sp_rc_file"; printf "\r%-42s\r" ""; return 130' INT TERM
    while kill -0 "$_sp_pid" 2>/dev/null; do
        case $((_sp_idx % 4)) in
            0) _sp_ch='|' ;;
            1) _sp_ch='/' ;;
            2) _sp_ch='-' ;;
            3) _sp_ch='\' ;;
        esac
        if [ "$_sp_sec" -gt 0 ]; then
            printf "\r %s %s (%ds) " "$_sp_ch" "$_sp_trunc" "$_sp_sec"
        else
            printf "\r %s %s " "$_sp_ch" "$_sp_trunc"
        fi
        sleep 1
        _sp_sec=$((_sp_sec + 1))
        _sp_idx=$((_sp_idx + 1))
    done
    wait "$_sp_pid" 2>/dev/null
    local _sp_rc=0
    if [ -s "$_sp_rc_file" ]; then
        read -r _sp_rc < "$_sp_rc_file" 2>/dev/null
    fi
    rm -f "$_sp_rc_file"
    trap - INT TERM
    printf "\r%-42s\r" ""
    return "${_sp_rc:-0}"
}

select_server_group() {
    load_config
    local prov="${1:-${PROVIDER:-nordvpn}}"
    if ! is_provider_automated "$prov"; then
        show_static_mode_advisory "Server Group Selection"
        return 0
    fi

    local all_8_groups="standard|Standard
p2p|P2P Optimized
double_vpn|Double VPN / MultiHop
onion|Onion Over VPN
dedicated|Dedicated IP
static|Static IP
port_forward|Port Forwarding
streaming|Streaming Optimized"

    local p_script
    p_script=$(get_provider_script "$prov")
    local supported_groups=""
    if [ -f "$p_script" ]; then
        supported_groups=$(sh "$p_script" get_supported_groups 2>/dev/null)
    fi
    [ -z "$supported_groups" ] && supported_groups="$all_8_groups"

    local prov_title
    prov_title=$(provider_cap "$prov" get_provider_name "")
    [ -z "$prov_title" ] && prov_title=$(title_case "$prov")
    local idx_tmp="/tmp/wgopilot_sg_picker_idx.$$.tmp"
    trap 'rm -f "$idx_tmp"; exit 130' INT TERM

    while true; do
        load_config
        clear_screen
        hr
        echo "       🛡️  SELECT SERVER GROUP 🛡️         "
        hr
        printf " Provider: %s\n" "$(printf '%s' "$prov_title" | cut -c1-30)"
        hd

        local idx=1
        local curr_sg
        curr_sg=$(normalize_server_group_key "${SERVER_GROUP:-standard}")
        local supp_codes=" "
        rm -f "$idx_tmp"

        while IFS='|' read -r g_code g_name; do
            [ -z "$g_code" ] && continue
            g_code=$(normalize_server_group_key "$g_code")
            supp_codes="${supp_codes}${g_code} "
            local star="  "
            if [ "$g_code" = "$curr_sg" ]; then
                star="⭐"
            fi
            local icon="🟢"
            case "$g_code" in
                p2p) icon="🔄" ;;
                double_vpn) icon="🛡️" ;;
                onion) icon="🧅" ;;
                dedicated|static) icon="🏷️" ;;
                port_forward) icon="🔌" ;;
                streaming) icon="🎬" ;;
                standard|*) icon="🟢" ;;
            esac
            printf "%s %d) %s %s\n" "$star" "$idx" "$icon" "$(printf '%s' "$g_name" | cut -c1-27)"
            printf '%s|%s|%s\n' "$idx" "$g_code" "$g_name" >> "$idx_tmp"
            idx=$((idx + 1))
        done <<EOF
$supported_groups
EOF
        local total_groups=$((idx - 1))

        # Show any of the 8 WGOPilot groups exclusive to other providers as dimmed context
        local other_hdr_shown=0
        while IFS='|' read -r a_code a_name; do
            [ -z "$a_code" ] && continue
            case "$supp_codes" in
                *" ${a_code} "*) continue ;;
            esac
            if [ "$other_hdr_shown" -eq 0 ]; then
                hd
                echo " Other WGOPilot Groups (Provider-Specific)"
                other_hdr_shown=1
            fi
            local p_hint=""
            case "$a_code" in
                p2p|onion) p_hint="Nord/Proton" ;;
                double_vpn) p_hint="MultiHop" ;;
                dedicated) p_hint="NordVPN" ;;
                static) p_hint="Surfshark" ;;
                port_forward|streaming) p_hint="PIA" ;;
            esac
            printf "   \033[90m• 🔒 %s (%s)\033[0m\n" "$a_name" "$p_hint"
        done <<EOF
$all_8_groups
EOF

        hd
        echo "  ⭐ = Currently Active"
        hr
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-%d, ?]: " "$total_groups"
        local g_sel=""
        if ! read_choice g_sel; then rm -f "$idx_tmp"; trap - INT TERM; return 0; fi

        case "$g_sel" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "groups"
                ;;
            00)
                rm -f "$idx_tmp"
                trap - INT TERM
                return 99
                ;;
            0|[qQ])
                rm -f "$idx_tmp"
                trap - INT TERM
                return 0
                ;;
            *)
                local chosen_code=""
                local chosen_name=""
                if printf '%s' "$g_sel" | grep -qE '^[0-9]+$' && [ "$g_sel" -ge 1 ] && [ "$g_sel" -le "$total_groups" ]; then
                    chosen_code=$(grep "^${g_sel}|" "$idx_tmp" 2>/dev/null | cut -d'|' -f2)
                    chosen_name=$(grep "^${g_sel}|" "$idx_tmp" 2>/dev/null | cut -d'|' -f3)
                else
                    local norm_in
                    norm_in=$(normalize_server_group_key "$g_sel")
                    case "$norm_in" in
                        standard|p2p|double_vpn|onion|dedicated|static|port_forward|streaming)
                            chosen_code="$norm_in"
                            chosen_name=$(grep "|${norm_in}|" "$idx_tmp" 2>/dev/null | head -n1 | cut -d'|' -f3)
                            [ -z "$chosen_name" ] && chosen_name="$norm_in"
                            ;;
                    esac
                fi
                if [ -n "$chosen_code" ]; then
                    if [ "$chosen_code" = "$curr_sg" ]; then
                        set_last_msg "✓ Server Group unchanged (${chosen_name})."
                        rm -f "$idx_tmp"
                        trap - INT TERM
                        return 0
                    fi
                    if [ -f "${HELPERS_DIR}/settings_api.sh" ]; then
                        local api_out api_msg
                        local _sg_out_tmp="/tmp/wgopilot_sg_out.$$.tmp"
                        run_with_spinner "Applying Group: ${chosen_name}..." sh -c 'sh "$1" --set SERVER_GROUP "$2" > "$3" 2>/dev/null' _ "${HELPERS_DIR}/settings_api.sh" "$chosen_code" "$_sg_out_tmp"
                        api_out=$(cat "$_sg_out_tmp" 2>/dev/null)
                        rm -f "$_sg_out_tmp"
                        api_msg=$(printf '%s\n' "$api_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                        if printf '%s\n' "$api_out" | grep -q '"status":"ok"'; then
                            load_config
                            set_last_msg "✓ Server Group: ${chosen_name}."
                            rm -f "$idx_tmp"
                            trap - INT TERM
                            return 0
                        else
                            wrap_banner_line "❌ ${api_msg:-Unsupported group for ${prov_title}.}" 40 " " "   "
                            sleep 2
                            continue
                        fi
                    else
                        set_config_value "SERVER_GROUP" "$chosen_code"
                        SERVER_GROUP="$chosen_code"
                        echo "✓ Server Group: ${chosen_name}."
                        local curr_gs
                        curr_gs=$(get_config_value "GATE_SELECT" "pool")
                        if [ "$chosen_code" = "dedicated" ] && [ "$curr_gs" != "dedicated" ]; then
                            set_config_value "GATE_SELECT" "dedicated"
                            GATE_SELECT="dedicated"
                            curr_gs="dedicated"
                            echo "ℹ️ Gate Select set to Dedicated IP."
                        elif [ "$chosen_code" != "dedicated" ] && [ "$curr_gs" = "dedicated" ]; then
                            local next_gs="server"
                            if [ "$chosen_code" = "standard" ] && provider_supports_pools "$prov"; then
                                next_gs="pool"
                            fi
                            set_config_value "GATE_SELECT" "$next_gs"
                            GATE_SELECT="$next_gs"
                            curr_gs="$next_gs"
                            echo "ℹ️ Gate Select switched to ${next_gs}."
                        elif [ "$chosen_code" != "standard" ] && [ "$curr_gs" = "pool" ]; then
                            set_config_value "GATE_SELECT" "server"
                            GATE_SELECT="server"
                            curr_gs="server"
                            echo "ℹ️ Pool Gateways only support Standard."
                            echo "✓ Gate Select set to Fastest Server."
                        fi
                        if [ "$curr_gs" = "pool" ] || [ "$curr_gs" = "server" ]; then
                            sync_active_tunnel_to_gate_mode "$curr_gs"
                        fi
                        rm -f "$idx_tmp"
                        trap - INT TERM
                        sleep 1
                        return 0
                    fi
                fi
                echo "⏩ Invalid choice. Try again."
                sleep 1
                ;;
        esac
    done
}

select_gate_select_mode() {
    load_config
    local prov="${1:-${PROVIDER:-nordvpn}}"
    if ! is_provider_automated "$prov"; then
        show_static_mode_advisory "Gate Select Mode"
        return 0
    fi

    local prov_lc
    prov_lc=$(printf '%s' "$prov" | tr 'A-Z' 'a-z')
    local prov_title
    prov_title=$(provider_cap "$prov" get_provider_name "")
    [ -z "$prov_title" ] && prov_title=$(title_case "$prov")
    local idx_tmp="/tmp/wgopilot_gs_picker_idx.$$.tmp"
    trap 'rm -f "$idx_tmp"; exit 130' INT TERM

    while true; do
        load_config
        local curr_sg
        curr_sg=$(normalize_server_group_key "${SERVER_GROUP:-standard}")
        local curr_gs
        curr_gs=$(get_gate_select_mode)
        local grp_lbl
        grp_lbl=$(get_server_group_label "$curr_sg" "$prov")

        clear_screen
        hr
        echo "       🎯  SELECT GATE MODE  🎯         "
        hr
        printf " Provider  : %s\n" "$(printf '%s' "$prov_title" | cut -c1-28)"
        printf " Group Type: %s\n" "$grp_lbl"
        hd

        local idx=1
        rm -f "$idx_tmp"
        if [ "$curr_sg" = "dedicated" ]; then
            echo "⭐ 1) 🏷️ Dedicated IP"
            echo "1|dedicated|Dedicated IP" >> "$idx_tmp"
            idx=2
            hd
            echo "  ℹ️ Dedicated IP group uses your"
            echo "     assigned dedicated server."
        elif [ "$prov_lc" = "surfshark" ] && [ "$curr_sg" = "standard" ]; then
            echo "⭐ 1) 🌐 Pool Gateway (Auto)"
            echo "1|pool|Pool Gateway" >> "$idx_tmp"
            idx=2
            hd
            echo "  ℹ️ Surfshark Standard uses Pool"
            echo "     Gateways. Switch to Static IP"
            echo "     or MultiHop for Manual Pick."
        else
            if provider_supports_pools "$prov" && [ "$curr_sg" = "standard" ]; then
                local _st_p="  "
                [ "$curr_gs" = "pool" ] && _st_p="⭐"
                echo "${_st_p} ${idx}) 🌐 Pool Gateway (Auto)"
                printf '%s|pool|Pool Gateway\n' "$idx" >> "$idx_tmp"
                idx=$((idx + 1))
            fi
            local _st_s="  "
            [ "$curr_gs" = "server" ] && _st_s="⭐"
            echo "${_st_s} ${idx}) ⚡ Fastest Server"
            printf '%s|server|Fastest Server\n' "$idx" >> "$idx_tmp"
            idx=$((idx + 1))

            local _st_m="  "
            [ "$curr_gs" = "manual" ] && _st_m="⭐"
            echo "${_st_m} ${idx}) 🎯 Manual Pick"
            printf '%s|manual|Manual Pick\n' "$idx" >> "$idx_tmp"
            idx=$((idx + 1))
        fi

        local total_modes=$((idx - 1))
        hd
        echo "  ⭐ = Currently Active"
        hr
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-%d, ?]: " "$total_modes"
        local gs_sel=""
        if ! read_choice gs_sel; then rm -f "$idx_tmp"; trap - INT TERM; return 0; fi

        case "$gs_sel" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "locations"
                ;;
            00)
                rm -f "$idx_tmp"
                trap - INT TERM
                return 99
                ;;
            0|[qQ])
                rm -f "$idx_tmp"
                trap - INT TERM
                return 0
                ;;
            *)
                local chosen_mode=""
                local chosen_lbl=""
                if printf '%s' "$gs_sel" | grep -qE '^[0-9]+$' && [ "$gs_sel" -ge 1 ] && [ "$gs_sel" -le "$total_modes" ]; then
                    chosen_mode=$(grep "^${gs_sel}|" "$idx_tmp" 2>/dev/null | cut -d'|' -f2)
                    chosen_lbl=$(grep "^${gs_sel}|" "$idx_tmp" 2>/dev/null | cut -d'|' -f3)
                else
                    local norm_gs
                    norm_gs=$(printf '%s' "$gs_sel" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                    case "$norm_gs" in
                        pool|server|manual|dedicated)
                            if grep -q "|${norm_gs}|" "$idx_tmp" 2>/dev/null; then
                                chosen_mode="$norm_gs"
                                chosen_lbl=$(grep "|${norm_gs}|" "$idx_tmp" 2>/dev/null | head -n1 | cut -d'|' -f3)
                            fi
                            ;;
                    esac
                fi

                if [ -z "$chosen_mode" ]; then
                    echo "❌ Invalid selection."
                    sleep 1
                    continue
                fi

                if [ "$chosen_mode" = "$curr_gs" ]; then
                    set_last_msg "✓ Gate Mode unchanged (${chosen_lbl})."
                    rm -f "$idx_tmp"
                    trap - INT TERM
                    return 0
                fi

                if [ -f "${HELPERS_DIR}/settings_api.sh" ]; then
                    local api_out api_msg
                    local _gs_out_tmp="/tmp/wgopilot_gs_out.$$.tmp"
                    run_with_spinner "Applying Gate: ${chosen_lbl}..." sh -c 'sh "$1" --set GATE_SELECT "$2" > "$3" 2>/dev/null' _ "${HELPERS_DIR}/settings_api.sh" "$chosen_mode" "$_gs_out_tmp"
                    api_out=$(cat "$_gs_out_tmp" 2>/dev/null)
                    rm -f "$_gs_out_tmp"
                    api_msg=$(printf '%s\n' "$api_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                    if printf '%s\n' "$api_out" | grep -q '"status":"ok"'; then
                        load_config
                        set_last_msg "✓ Gate Mode: ${chosen_lbl}."
                        rm -f "$idx_tmp"
                        trap - INT TERM
                        return 0
                    else
                        wrap_banner_line "❌ ${api_msg:-Unable to apply Gate Mode.}" 40 " " "   "
                        sleep 2
                        continue
                    fi
                else
                    GATE_SELECT="$chosen_mode"
                    set_config_value "GATE_SELECT" "$chosen_mode"
                    if [ "$chosen_mode" = "manual" ]; then
                        USE_RECOMMENDED=0
                        set_config_value "USE_RECOMMENDED" "0"
                    else
                        USE_RECOMMENDED=1
                        set_config_value "USE_RECOMMENDED" "1"
                    fi
                    run_with_spinner "Syncing tunnel (${chosen_lbl})..." sync_active_tunnel_to_gate_mode "$chosen_mode"
                    set_last_msg "✓ Gate Mode: ${chosen_lbl}."
                    rm -f "$idx_tmp"
                    trap - INT TERM
                    return 0
                fi
                ;;
        esac
    done
}

show_static_mode_advisory() {
    local feature="${1:-This feature}"
    clear_screen
    hr
    echo "   🔒  AUTOMATED API FEATURE ONLY 🔒   "
    hr
    echo "${feature}"
    echo "requires an automated API provider:"
    local _sp
    for _sp in $(list_available_providers); do
        printf '  • %s\n' "$(provider_cap "$_sp" get_provider_name "$(title_case "$_sp")")"
    done
    echo ""
    echo "In Static Config Mode, tunnels use"
    echo "your imported .conf / .ovpn files."
    echo ""
    echo "💡 Gentle Reminder:"
    echo "Partner deals: Cockpit ? -> 4."
    echo "Change provider: Cockpit 9 -> 1 -> 1."
    hr
    pause "Press Enter to return..."
}

