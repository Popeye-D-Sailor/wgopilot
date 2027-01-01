#!/bin/sh
# ==============================================================================
# Helper: Unified Contextual Help & Personal Notes Engine
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
INSTALL_DIR=$(cd "${HELPERS_DIR}/.." && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

HELP_DIR="${HELPERS_DIR}/help"
NOTES_DIR="${DIR_NOTES:-/etc/wgopilot_notes}"
mkdir -p "$NOTES_DIR" 2>/dev/null

in_line_editor() {
    local prompt="$1"
    local init_val="$2"

    if [ ! -t 0 ] || ! command -v stty >/dev/null 2>&1; then
        printf "%s" "$prompt" >&2
        local out_val=""
        read -r out_val
        printf '%s\n' "${out_val:-$init_val}"
        return 0
    fi

    local old_tty=$(stty -g 2>/dev/null)
    trap 'stty "$old_tty" 2>/dev/null; printf "\n" >&2; exit 130' INT TERM HUP
    stty -echo -icanon min 1 time 0 2>/dev/null

    printf "%s%s" "$prompt" "$init_val" >&2
    local left_buf="$init_val"
    local right_buf=""

    while true; do
        local c=$(dd bs=1 count=1 2>/dev/null)
        if [ -z "$c" ]; then
            continue
        fi

        # Enter key (newline or carriage return)
        if [ "$c" = "$(printf '\n')" ] || [ "$c" = "$(printf '\r')" ]; then
            printf "\n" >&2
            break
        # Backspace key (127 or 8)
        elif [ "$c" = "$(printf '\177')" ] || [ "$c" = "$(printf '\b')" ]; then
            if [ -n "$left_buf" ]; then
                left_buf=$(echo "$left_buf" | sed 's/.$//')
                if [ -z "$right_buf" ]; then
                    printf "\b \b" >&2
                else
                    printf "\b\033[K%s" "$right_buf" >&2
                    local rlen=$(printf '%s' "$right_buf" | wc -c | awk '{print $1}')
                    printf "\033[%dD" "$rlen" >&2
                fi
            fi
        # Escape sequence (Arrows, Home, End, Del)
        elif [ "$c" = "$(printf '\033')" ]; then
            local c2=$(dd bs=1 count=1 2>/dev/null)
            if [ "$c2" = "[" ] || [ "$c2" = "O" ]; then
                local c3=$(dd bs=1 count=1 2>/dev/null)
                case "$c3" in
                    D) # Left Arrow
                        if [ -n "$left_buf" ]; then
                            local last_char=$(echo "$left_buf" | awk '{print substr($0,length,1)}')
                            left_buf=$(echo "$left_buf" | sed 's/.$//')
                            right_buf="${last_char}${right_buf}"
                            printf "\033[D" >&2
                        fi
                        ;;
                    C) # Right Arrow
                        if [ -n "$right_buf" ]; then
                            local first_char=$(echo "$right_buf" | cut -c1)
                            right_buf=$(echo "$right_buf" | cut -c2-)
                            left_buf="${left_buf}${first_char}"
                            printf "\033[C" >&2
                        fi
                        ;;
                    H|1) # Home
                        [ "$c3" = "1" ] && dd bs=1 count=1 >/dev/null 2>&1
                        if [ -n "$left_buf" ]; then
                            local total_left=$(printf '%s' "$left_buf" | wc -c | awk '{print $1}')
                            printf "\033[%dD" "$total_left" >&2
                            right_buf="${left_buf}${right_buf}"
                            left_buf=""
                        fi
                        ;;
                    F|4) # End
                        [ "$c3" = "4" ] && dd bs=1 count=1 >/dev/null 2>&1
                        if [ -n "$right_buf" ]; then
                            local total_right=$(printf '%s' "$right_buf" | wc -c | awk '{print $1}')
                            printf "\033[%dC" "$total_right" >&2
                            left_buf="${left_buf}${right_buf}"
                            right_buf=""
                        fi
                        ;;
                    3) # Delete key
                        dd bs=1 count=1 >/dev/null 2>&1
                        if [ -n "$right_buf" ]; then
                            right_buf=$(echo "$right_buf" | cut -c2-)
                            printf "\033[K%s" "$right_buf" >&2
                            local rlen=$(printf '%s' "$right_buf" | wc -c | awk '{print $1}')
                            [ "$rlen" -gt 0 ] && printf "\033[%dD" "$rlen" >&2
                        fi
                        ;;
                esac
            else
                stty "$old_tty" 2>/dev/null
                trap - INT TERM HUP
                printf "\n" >&2
                printf '__CANCELLED__:%s\n' "${left_buf}${right_buf}"
                return 1
            fi
        # Normal characters
        else
            left_buf="${left_buf}${c}"
            if [ -z "$right_buf" ]; then
                printf "%s" "$c" >&2
            else
                printf "%s%s" "$c" "$right_buf" >&2
                local rlen=$(printf '%s' "$right_buf" | wc -c | awk '{print $1}')
                printf "\033[%dD" "$rlen" >&2
            fi
        fi
    done

    stty "$old_tty" 2>/dev/null
    trap - INT TERM HUP
    printf '%s\n' "${left_buf}${right_buf}"
}

edit_in_line() {
    local topic="$1"
    local note_file="${NOTES_DIR}/${topic}.txt"
    local current_note=""
    [ -f "$note_file" ] && current_note=$(cat "$note_file" 2>/dev/null)

    echo ""
    hd
    echo " ✏️  EDIT NOTE (Arrows/Bksp • Enter)"
    hd
    local new_note=$(in_line_editor " > " "$current_note")

    case "$new_note" in
        __CANCELLED__:*)
            local draft="${new_note#__CANCELLED__:}"
            if [ "$draft" != "$current_note" ]; then
                echo ""
                printf "⚠️  You have unsaved note edits! Save before leaving? [Y/n]: "
                local save_ans=""
                read_choice save_ans || save_ans="n"
                case "$save_ans" in
                    ""|[yY]*)
                        new_note="$draft"
                        ;;
                    *)
                        echo "⏩ Discarded unsaved note edits."
                        sleep 1
                        return 0
                        ;;
                esac
            else
                echo "⏩ Cancelled. Existing note kept."
                sleep 1
                return 0
            fi
            ;;
        __CANCELLED__)
            echo "⏩ Cancelled. Existing note kept."
            sleep 1
            return 0
            ;;
    esac

    # Trim leading/trailing whitespace
    local trimmed=$(printf '%s\n' "$new_note" | sed 's/^[ \t]*//;s/[ \t]*$//')
    local byte_len=$(printf "%s" "$trimmed" | wc -c | awk '{print $1}')
    if [ "${byte_len:-0}" -gt 65536 ]; then
        echo "❌ Page size limit exceeded (${byte_len} / 65,536 bytes max). Cannot save as-is."
        sleep 2
        return 1
    fi
    if [ -n "$trimmed" ]; then
        printf '%s\n' "$trimmed" > "${note_file}.tmp.$$" && \
            chmod 600 "${note_file}.tmp.$$" 2>/dev/null && \
            mv -f "${note_file}.tmp.$$" "$note_file"
        echo "✓ Personal note saved successfully!"
    else
        : > "$note_file" 2>/dev/null
        chmod 600 "$note_file" 2>/dev/null
        echo "✓ Note text cleared (page kept)."
    fi
    sleep 1
}

launch_vi_editor() {
    local topic="$1"
    local ed="${2:-$(get_preferred_cli_editor)}"
    local note_file="${NOTES_DIR}/${topic}.txt"

    if [ "$ed" = "nano" ] && ! command -v nano >/dev/null 2>&1; then
        echo "nano is not installed yet."
        if confirm_prompt "Install nano now?" "y"; then
            install_nano_editor || ed="vi"
        else
            ed="vi"
        fi
    fi

    clear_screen
    hr
    echo "     📝  OPENING NOTE IN CLI EDITOR 📝    "
    hr
    echo "Edit personal note using router '${ed}':"
    echo ""
    if [ "$ed" = "nano" ]; then
        echo "💡 Opening in nano"
        echo "   (Ctrl+O save, Enter, Ctrl+X exit)"
    else
        echo "💡 Opening in vi"
        echo "   (i edit, Esc ':wq' save, ':q!' exit)"
    fi
    echo ""
    hr
    printf "Enter to open %s (0/c/q to cancel): " "$ed"
    local vi_choice=""
    if ! read_choice vi_choice; then return 0; fi
    case "$vi_choice" in
        0|[cC]|[qQ])
            echo "⏩ Cancelled. Returning..."
            sleep 1
            return 0
            ;;
    esac

    mkdir -p "$NOTES_DIR"
    local _ed_rc=0
    wgp_edit_file_safely "$ed" "$note_file" "644" "note_${topic}"
    _ed_rc=$?

    # Clean up file if empty only when changes were saved (rc=0)
    if [ "$_ed_rc" -eq 0 ]; then
        if [ -f "$note_file" ] && [ ! -s "$note_file" ]; then
            rm -f "$note_file" 2>/dev/null
        elif [ -f "$note_file" ]; then
            local content
            content=$(tr -d ' \t\r\n' < "$note_file" 2>/dev/null)
            [ -z "$content" ] && rm -f "$note_file" 2>/dev/null
        fi
    elif [ "$_ed_rc" -eq 3 ]; then
        pause "Press Enter to return..."
    elif [ "$_ed_rc" -eq 2 ]; then
        sleep 1
    fi
}

delete_note() {
    local topic="$1"
    local note_file="${NOTES_DIR}/${topic}.txt"
    if [ -f "$note_file" ]; then
        echo ""
        echo "  [C] Clear note text (keep page)"
        echo "  [D] Delete page file completely"
        echo "  [0] Cancel"
        printf "Choice [c/d/0]: "
        local del_choice=""
        if ! read_choice del_choice; then return 0; fi
        case "$del_choice" in
            c|C)
                : > "$note_file" 2>/dev/null
                echo "✓ Note text cleared (page kept)."
                sleep 1
                ;;
            d|D)
                rm -f "$note_file" 2>/dev/null
                echo "✓ Logbook page deleted."
                sleep 1
                ;;
            *)
                echo "⏩ Cancelled."
                sleep 1
                ;;
        esac
    fi
}

print_discreet_gateway_cover() {
    hr
    echo " 🖥️ SYSTEM GATEWAY — ADMIN REFERENCE     "
    hr
    echo "Standard router network interface,"
    echo "routing policy, and diagnostics console."
    echo ""
    echo "• Interface Status : Active WAN / L3 Link"
    echo "• Policy Routing   : LAN subnet & device"
    echo "• Diagnostics      : ICMP RTT & throughput"
    echo "• Configuration    : /etc/config/network"
    hr
    [ -t 0 ] && pause "Press Enter to return..."
    return 0
}

view_topic() {
    local topic="$1"
    case "$topic" in
        censorship|capsule|duress) topic="stealth" ;;
        quick-setup|qs) topic="quick_setup" ;;
    esac
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ]; then
        print_discreet_gateway_cover
        return 0
    fi
    local help_file="${HELP_DIR}/${topic}.txt"
    local note_file="${NOTES_DIR}/${topic}.txt"

    if [ ! -f "$help_file" ]; then
        echo "⚠️  Help sheet for '${topic}' was not found."
        pause "Press Enter to return..."
        return 1
    fi

    if [ ! -t 1 ] || [ ! -t 0 ]; then
        render_cli_text "$help_file"
        if [ -s "$note_file" ]; then
            echo ""
            echo "--- YOUR PERSONAL NOTES ---"
            cat "$note_file"
        fi
        return 0
    fi

    while true; do
        clear_screen
        render_cli_text "$help_file"

        # Check for personal note
        local has_nano=0
        command -v nano >/dev/null 2>&1 && has_nano=1
        if [ -s "$note_file" ]; then
            echo ""
            hr
            echo " 📝 YOUR PERSONAL NOTES:" | render_cli_text
            sed 's/^/   /' "$note_file"
            hr
            if [ $has_nano -eq 1 ]; then
                echo " [E]Edit [V]vi [N]nano [D]Del [0]Back" | render_cli_text
            else
                echo " [E] Edit  [V] vi  [D] Del  [0] Close" | render_cli_text
            fi
            hr
        else
            echo ""
            hr
            echo " 📝 YOUR PERSONAL NOTES: (None yet)" | render_cli_text
            hr
            if [ $has_nano -eq 1 ]; then
                echo " [A]Add Note [V]vi [N]nano [0]Back" | render_cli_text
            else
                echo " [A] Add Note    [V] vi    [0] Close" | render_cli_text
            fi
            hd
            printf '%s\n%s\n%s\n' \
                "WireGuard® is a reg. TM of J.A. Donenfeld" \
                "OpenVPN® is a reg. TM of OpenVPN Inc." \
                "OpenWrt® is a reg. TM of SPI, Inc." | render_cli_text
            hr
        fi

        printf "Select an option [0/Enter close, 00]: "
        local action=""
        if ! read_choice action; then return 0; fi

        case "$action" in
            00)
                return 99
                ;;
            [eE]|[aA])
                edit_in_line "$topic"
                ;;
            [vV])
                launch_vi_editor "$topic" "vi"
                ;;
            [nN])
                if [ $has_nano -eq 1 ]; then
                    launch_vi_editor "$topic" "nano"
                else
                    if confirm_prompt "Install nano now?" "y"; then
                        install_nano_editor && launch_vi_editor "$topic" "nano" || launch_vi_editor "$topic" "vi"
                    fi
                fi
                ;;
            [dD])
                delete_note "$topic"
                ;;
            0|[qQ]|"")
                return 0
                ;;
            *)
                ;;
        esac
    done
}

topic_title_for() {
    case "$1" in
        main)          echo "🧭 Main Control Panel" ;;
        locations)     echo "🌐 Locations & Cities" ;;
        aliases)       echo "⚡ Quick Connect by Alias" ;;
        configs)       echo "📁 Tunnel Configs (.conf)" ;;
        split_tunnel)  echo "🔀 Device Split-Tunneling" ;;
        domain_bypass) echo "🌐 Domain Bypass" ;;
        presets)       echo "⚡ 1-Click Domain Presets" ;;
        diagnostics)   echo "🩺 Diagnostics & Analyzer" ;;
        speedometer)   echo "🚀 Bandwidth Speedometer" ;;
        benchmark)     echo "⚡ Speed Benchmarker" ;;
        leak_test)     echo "🛡️  Leak Test Audit" ;;
        firewall)      echo "🧱 Firewall & Kill Switch" ;;
        settings)      echo "⚙️  Tunnel Preferences" ;;
        advanced)      echo "🔬 Advanced Avionics" ;;
        optimizer)     echo "🎯 Workload Optimizer" ;;
        openvpn)       echo "🛡️  Stealth 443 (for OpenVPN®)" ;;
        stealth|censorship|capsule|duress) echo "🛡️  Privacy & System Capsule" ;;
        quick_setup)   echo "🚀 Flight Wizards (10 Guided)" ;;
        autopilot)     echo "✈️  Autopilot Watchdog" ;;
        standby)       echo "⚡ Warm Standby Failover" ;;
        server)        echo "🛩️  Inbound VPN Server" ;;
        remote_guard)  echo "🛫 Remote Guard" ;;
        port_forward)  echo "⚡ VPN Port Forwarding" ;;
        notifications) echo "🔔 Push Notifications" ;;
        keys)          echo "🔑 Keys & Vault" ;;
        backup)        echo "💾 Backup & Cross-Device Restore" ;;
        maintenance)   echo "🛠️  Maintenance Hangar" ;;
        cli)           echo "💻 CLI Shortcuts" ;;
        automation)    echo "⏰ Cron Automation" ;;
        groups)        echo "🏷️  Server Groups" ;;
        setup)         echo "🛠️  Setup & Provisioning" ;;
        uninstall)     echo "🗑️  Clean Uninstall" ;;
        providers)     echo "🌐 Multi-Provider Guide" ;;
        repair)        echo "🛠️  Maintenance & Repair" ;;
        vault)         echo "🔐 Hardware Credential Vault" ;;
        notes|logbook) echo "📝 Pilot's Logbook & Notes" ;;
        glossary)      echo "📖 A-Z VPN & Network Glossary" ;;
        troubleshooting) echo "🔧 Troubleshooting Playbook" ;;
        *)             echo "$1" ;;
    esac
}

search_help_topics() {
    local _q="$1"
    if [ -z "$_q" ]; then
        clear_screen
        hr
        echo "   🔍  SEARCH KNOWLEDGE BASE DOCS 🔍      "
        hr
        echo " Enter a keyword to search all help docs"
        echo " (e.g. ntfy, mtu, dns, kill, table 100):"
        hd
        printf "Search docs [0/q cancel]: "
        if ! read_choice _q; then return 0; fi
    fi
    _q=$(printf '%s' "$_q" | sed 's/^[\/[:space:]]*//;s/[[:space:]]*$//')
    case "$_q" in
        ""|0|q|Q) return 0 ;;
        00) return 99 ;;
    esac

    local _all_topics="main quick_setup glossary troubleshooting locations aliases configs split_tunnel domain_bypass presets diagnostics speedometer benchmark leak_test firewall settings advanced optimizer openvpn autopilot standby server remote_guard port_forward notifications keys backup maintenance cli automation groups setup uninstall providers repair stealth vault notes"
    local _matched="" _total=0 _t _f
    for _t in $_all_topics; do
        _f="${HELP_DIR}/${_t}.txt"
        if [ -f "$_f" ] && grep -qiF "$_q" "$_f" 2>/dev/null; then
            _matched="${_matched} ${_t}"
            _total=$((_total + 1))
        fi
    done

    if [ "$_total" -eq 0 ]; then
        echo ""
        printf "⚠️  No help topic matched '%s'.\n" "$(printf '%s' "$_q" | cut -c1-18)"
        sleep 2
        return 0
    fi

    local _idx=1 _wrap_note=""
    while true; do
        local _cur_topic="" _k=0
        for _t in $_matched; do
            _k=$((_k + 1))
            [ "$_k" -eq "$_idx" ] && _cur_topic="$_t"
        done
        _f="${HELP_DIR}/${_cur_topic}.txt"
        local _hit_cnt=$(grep -ciF "$_q" "$_f" 2>/dev/null || echo 1)

        clear_screen
        hr
        printf " 🔍 KB SEARCH: '%s' (%d/%d)\n" "$(printf '%s' "$_q" | cut -c1-14)" "$_idx" "$_total"
        printf " 📖 %s (%s hits)\n" "$(topic_title_for "$_cur_topic")" "$_hit_cnt"
        if [ -n "$_wrap_note" ]; then
            echo " ↩ ${_wrap_note}"
            _wrap_note=""
        fi
        hr
        grep -niC 2 -F "$_q" "$_f" 2>/dev/null | head -n 22 | sed 's/^\([0-9]*:\)/» \1/' | render_cli_text
        hr
        printf '%s\n%s\n%s\n' \
            " [N] Next Topic  [P] Prev Topic (Wraps)" \
            " [L] List Topics [F] Full Topic [/] Search" \
            " [0] Back to Help Index" | render_cli_text
        hr
        printf "Action [N/P/L/F, /, 0 back] (Enter=N): "
        local _act=""
        if ! read_choice _act; then return 0; fi
        case "$_act" in
            ""|[nN])
                if [ "$_idx" -ge "$_total" ]; then
                    _idx=1
                    _wrap_note="Wrapped around to first match (1/${_total})"
                else
                    _idx=$((_idx + 1))
                fi
                ;;
            [pP])
                if [ "$_idx" -le 1 ]; then
                    _idx="$_total"
                    _wrap_note="Wrapped in reverse to last match (${_total}/${_total})"
                else
                    _idx=$((_idx - 1))
                fi
                ;;
            [fF]|[vV])
                view_topic "$_cur_topic"
                [ $? -eq 99 ] && return 99
                ;;
            [lL])
                clear_screen
                hr
                printf " 📑  MATCHING TOPICS FOR '%s' (%d)\n" "$(printf '%s' "$_q" | cut -c1-12)" "$_total"
                hr
                local _li=0
                for _t in $_matched; do
                    _li=$((_li + 1))
                    local _hc=$(grep -ciF "$_q" "${HELP_DIR}/${_t}.txt" 2>/dev/null || echo 1)
                    local _mk=" "
                    [ "$_li" -eq "$_idx" ] && _mk="»"
                    printf " %s%2d) %s (%s)\n" "$_mk" "$_li" "$(topic_title_for "$_t")" "$_hc"
                done
                hr
                printf "Jump to topic [1-%d, Enter back, 00]: " "$_total"
                local _jmp=""
                if ! read_choice _jmp; then return 0; fi
                case "$_jmp" in
                    00) return 99 ;;
                    ""|0|q|Q) ;;
                    *[!0-9]*) ;;
                    *)
                        if [ "$_jmp" -ge 1 ] && [ "$_jmp" -le "$_total" ] 2>/dev/null; then
                            _idx="$_jmp"
                        fi
                        ;;
                esac
                ;;
            /*)
                search_help_topics "${_act#/}"
                return $?
                ;;
            0|[qQ])
                return 0
                ;;
            00)
                return 99
                ;;
        esac
    done
}

browse_all_topics() {
    while true; do
        clear_screen
        hr
        echo "  📚  INTERACTIVE FEATURES & HELP GUIDE 📚"
        hr
        local _ui_l=$(get_config_value "UI_LANG" "en" 2>/dev/null)
        if [ -n "$_ui_l" ] && [ "$_ui_l" != "en" ]; then
            echo " 🌐 Web Docs (${_ui_l}): /wgopilot/#/help"
            hd
        fi
        echo "  1) 🧭 Main Control Panel & Dashboard"
        echo "  2) 🌐 Locations, Countries & Cities"
        echo "  3) ⚡ Quick Connect by Alias"
        echo "  4) 📁 Tunnel Config Files (.conf)"
        echo "  5) 🔀 Device Split-Tunneling (PBR)"
        echo "  6) 🌐 Domain Bypass via Dnsmasq"
        echo "  7) 🩺 Diagnostics & Health Console"
        echo "  8) 🚀 Bandwidth Speedometer"
        echo "  9) ⚡ Speed Benchmarker (Ping)"
        echo " 10) 🛡️  Automated Leak Test Audit"
        echo " 11) 🧱 Firewall & Kill Switch"
        echo " 12) ⚙️  Tunnel & Network Preferences"
        echo " 13) ✈️  Autopilot (Tunnel Watchdog)"
        echo " 14) ⚡ Warm Standby (< 1s Failover)"
        echo " 15) 🔑 Keys & Canary Handshake Test"
        echo " 16) 💾 Backup & Config Restore"
        echo " 17) 💻 CLI Command Shortcuts"
        echo " 18) ⏰ Background Automation (Cron)"
        echo " 19) 🏷️  Server Groups (P2P/Double/Tor)"
        echo " 20) 🛠️ Setup & Provisioning"
        echo " 21) 🗑️ Clean Uninstallation"
        echo " 22) 🌐 Multi-Provider Architecture"
        echo " 23) 🛠️  Maintenance Hangar & Repair"
        echo " 24) 🔔 Push Notifications & Alerts"
        echo " 25) 🛡️  Stealth TCP 443 (for OpenVPN®)"
        echo " 26) 🎯 Workload Optimizer Profiles"
        echo " 27) 🛫 Remote Guard (Away Mode)"
        echo " 28) 🔬 Advanced Avionics & Tuning"
        echo " 29) ⚡ 1-Click Domain Presets"
        echo " 30) 🛩️  Inbound Home VPN Server"
        echo " 31) ⚡ VPN Port Forwarding (NAT-PMP)"
        echo " 32) 🛡️  Privacy & System Capsule"
        echo " 33) 🔐 Hardware Credential Vault"
        echo " 34) 🚀 Flight Wizards (10 Guided)"
        echo " 35) 🛠️  Maintenance Hangar"
        echo " 36) 📝 Pilot's Logbook & Notes"
        echo "  G) 📖 Glossary of VPN & Net Terms"
        echo "  T) 🔧 Troubleshooting (Symptom->Fix)"
        echo "  /) 🔍 Search Knowledge Base (Next/Prev)"
        echo "  A) 📜 View Full Manual (All Topics)"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hd
        echo "WireGuard® is a reg. TM of J.A. Donenfeld"
        echo "OpenVPN® is a reg. TM of OpenVPN Inc."
        echo "OpenWrt® is a reg. TM of SPI, Inc."
        hr
        printf "Option [0/q back, 1-36, G/T, /, A, 00]: "
        local t_choice=""
        if ! read_choice t_choice; then return 0; fi

        case "$t_choice" in
            /*)
                search_help_topics "${t_choice#/}"
                [ $? -eq 99 ] && return 99
                ;;
            1) view_topic "main" ;;
            2) view_topic "locations" ;;
            3) view_topic "aliases" ;;
            4) view_topic "configs" ;;
            5) view_topic "split_tunnel" ;;
            6) view_topic "domain_bypass" ;;
            7) view_topic "diagnostics" ;;
            8) view_topic "speedometer" ;;
            9) view_topic "benchmark" ;;
            10) view_topic "leak_test" ;;
            11) view_topic "firewall" ;;
            12) view_topic "settings" ;;
            13) view_topic "autopilot" ;;
            14) view_topic "standby" ;;
            15) view_topic "keys" ;;
            16|backup) view_topic "backup" ;;
            17) view_topic "cli" ;;
            18) view_topic "automation" ;;
            19) view_topic "groups" ;;
            20|setup) view_topic "setup" ;;
            21|uninstall) view_topic "uninstall" ;;
            22|provider|providers) view_topic "providers" ;;
            23|repair) view_topic "repair" ;;
            24|notifications|notify) view_topic "notifications" ;;
            25|openvpn|ovpn) view_topic "openvpn" ;;
            26|optimizer) view_topic "optimizer" ;;
            27|remote_guard) view_topic "remote_guard" ;;
            28|advanced) view_topic "advanced" ;;
            29|presets) view_topic "presets" ;;
            30|server) view_topic "server" ;;
            31|pf|port_forward) view_topic "port_forward" ;;
            32|stealth|censorship|capsule|duress) view_topic "stealth" ;;
            33|vault) view_topic "vault" ;;
            34|quick_setup|quick-setup|qs) view_topic "quick_setup" ;;
            35|maintenance) view_topic "maintenance" ;;
            36|notes|logbook) view_topic "notes" ;;
            [gG]|glossary) view_topic "glossary" ;;
            [tT]|troubleshooting|troubleshoot) view_topic "troubleshooting" ;;
            [aA])
                clear_screen
                for topic_name in main quick_setup glossary troubleshooting locations aliases configs split_tunnel domain_bypass presets diagnostics speedometer benchmark leak_test firewall settings advanced optimizer openvpn autopilot standby server remote_guard port_forward notifications keys backup maintenance cli automation groups setup uninstall providers repair stealth vault notes; do
                    local f="${HELP_DIR}/${topic_name}.txt"
                    [ -f "$f" ] && cat "$f" && echo ""
                done | ${PAGER:-cat}
                echo ""
                pause "Press Enter to return to documentation index..."
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
            *)
                echo "Invalid option."
                sleep 1
                ;;
        esac
        [ $? -eq 99 ] && return 99
    done
}

browse_logbook() {
    mkdir -p "$NOTES_DIR" 2>/dev/null
    while true; do
        clear_screen
        hr
        echo "      📝  PILOT'S LOGBOOK & NOTES 📝      "
        hr
        echo "  1) 📋 General Flight Notes"
        echo "  2) 📱 Connected Devices & IPs"
        echo "  3) ⚡ Port Forwarding & Servers"
        echo "  4) 🌐 ISP & Connection Quirks"
        echo "  5) 🔀 Split-Tunneling Notes"
        echo "  6) ✈️  Flight Deck & Gateway Notes"
        echo "  7) 📜 Browse All Saved Notes"
        echo "  8) ➕ Add Custom Note Topic"
        echo "  9) 📋 Installation Receipt & Backups"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-9, 00]: "
        local l_choice=""
        if ! read_choice l_choice; then return 0; fi

        case "$l_choice" in
            1) view_or_edit_note "general" "General Notes" ;;
            2) view_or_edit_note "devices" "Devices & IPs" ;;
            3) view_or_edit_note "port_forward" "Port Forwarding" ;;
            4) view_or_edit_note "isp_quirks" "ISP & Quirks" ;;
            5) view_or_edit_note "split_tunnel" "Split-Tunnel" ;;
            6) view_or_edit_note "cockpit" "Flight Deck" ;;
            9) view_or_edit_note "install-receipt" "Install Receipt" ;;
            7)
                clear_screen
                hr
                echo "       📜  ALL SAVED PILOT NOTES 📜       "
                hr
                local found=0
                for nf in "${NOTES_DIR}"/*.txt; do
                    if [ -s "$nf" ]; then
                        found=1
                        local bname=$(basename "$nf" .txt)
                        hd
                        echo " 🔖 TOPIC: $bname"
                        hd
                        fold -s -w 42 < "$nf"
                        echo ""
                    fi
                done
                if [ $found -eq 0 ]; then
                    echo "No personal notes found in ${NOTES_DIR}."
                    echo "Create notes from Option 1-6 or 8."
                    echo ""
                fi
                hr
                pause "Press Enter to return to Logbook..."
                ;;
            8)
                echo ""
                printf "Enter new topic name (letters/numbers): "
                local new_top=""
                if ! read_choice new_top; then return 0; fi
                new_top=$(echo "$new_top" | tr -cd 'a-zA-Z0-9_-' | tr '[:upper:]' '[:lower:]')
                if [ -n "$new_top" ]; then
                    view_or_edit_note "$new_top" "$new_top"
                fi
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
        [ $? -eq 99 ] && return 99
    done
}

view_or_edit_note() {
    local topic="$1"
    local title="$2"
    local note_file="${NOTES_DIR}/${topic}.txt"
    mkdir -p "$NOTES_DIR" 2>/dev/null

    while true; do
        clear_screen
        hr
        echo " 📝  LOGBOOK: ${title}"
        hr
        if [ -s "$note_file" ]; then
            fold -s -w 42 < "$note_file"
        else
            echo "(No notes recorded for this topic yet.)"
        fi
        echo ""
        hr
        local has_nano=0
        command -v nano >/dev/null 2>&1 && has_nano=1
        local curr_ed=$(get_preferred_cli_editor)
        echo "  1) ✏️  Edit Note (In-Line Editor)"
        if [ $has_nano -eq 1 ]; then
            echo "  2) 📝 Edit in '${curr_ed}' Editor"
            echo "  V) 📖 Edit in 'vi' Editor"
            echo "  N) 📝 Edit in 'nano' Editor"
        else
            echo "  2) 📝 Edit in 'vi' Editor"
        fi
        echo "  3) 🗑️  Clear / Delete Note (or D)"
        echo "  4) ✏️  Rename Note Topic (or R)"
        echo "  0) ⬅️  Return to Logbook Menu"
        echo_cockpit_exit
        hr
        if [ $has_nano -eq 1 ]; then
            printf "Option [0/q back, 1-4, D/R, V/N, 00]: "
        else
            printf "Option [0/q back, 1-4, D/R, 00]: "
        fi
        local n_choice=""
        if ! read_choice n_choice; then return 0; fi
        case "$n_choice" in
            1) edit_in_line "$topic" ;;
            2) launch_vi_editor "$topic" "$curr_ed" ;;
            [vV]) launch_vi_editor "$topic" "vi" ;;
            [nN])
                if [ $has_nano -eq 1 ]; then
                    launch_vi_editor "$topic" "nano"
                else
                    if confirm_prompt "Install nano now?" "y"; then
                        install_nano_editor && launch_vi_editor "$topic" "nano" || launch_vi_editor "$topic" "vi"
                    fi
                fi
                ;;
            3|[dD]) delete_note "$topic" ;;
            4|[rR])
                printf "\nNew topic name for [%s]: " "$topic"
                local new_topic=""
                read_choice new_topic || continue
                case "$new_topic" in
                    ""|0|00|[qQ]) continue ;;
                esac
                new_topic=$(printf "%s" "$new_topic" | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9_-')
                if [ -n "$new_topic" ] && [ "$new_topic" != "$topic" ]; then
                    if [ -f "${NOTES_DIR}/${new_topic}.txt" ]; then
                        echo "⚠️  Topic '$new_topic' already exists."
                        sleep 1
                    else
                        [ -f "$note_file" ] && mv -f "$note_file" "${NOTES_DIR}/${new_topic}.txt"
                        topic="$new_topic"
                        title="$new_topic"
                        note_file="${NOTES_DIR}/${topic}.txt"
                        echo "✓ Renamed topic to '$topic'!"
                        sleep 1
                    fi
                fi
                ;;
            00) return 99 ;;
            0|[qQ]|"") return 0 ;;
            *) ;;
        esac
    done
}

show_subtopic() {
    local topic="$1"
    local sub="$2"
    local help_file="${HELP_DIR}/${topic}.txt"
    if [ ! -f "$help_file" ]; then
        echo "⚠️  Help sheet for '${topic}' was not found."
        return 1
    fi
    hr
    printf " 📖 %-36s\n" "${topic} › ${sub}"
    hr
    local matches
    matches=$(grep -i -C 2 -- "$sub" "$help_file" 2>/dev/null)
    if [ -n "$matches" ]; then
        printf "%s\n" "$matches" | render_cli_text
    else
        render_cli_text "$help_file"
    fi
    hr
    return 0
}

# Main Execution Routing
if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ]; then
    print_discreet_gateway_cover
    exit 0
fi

case "$1" in
    --search|search|-s)
        shift
        search_help_topics "$*"
        exit $?
        ;;
    --logbook|--notes|logbook|notes)
        if [ "$1" = "notes" ] && [ -n "$2" ]; then
            show_subtopic "notes" "$2"
            exit $?
        fi
        browse_logbook
        exit $?
        ;;
    --browser|--all|"")
        browse_all_topics
        exit $?
        ;;
    *)
        if [ -n "$2" ]; then
            show_subtopic "$1" "$2"
            exit $?
        fi
        view_topic "$1"
        exit $?
        ;;
esac

