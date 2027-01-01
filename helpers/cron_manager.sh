#!/bin/sh
# ==============================================================================
# Helper: Scheduled Tasks & Cron Job Manager
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config

CRON_FILE="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
SYNC_SCRIPT="${HELPER_SYNC_AIRPORTS:-${HELPERS_DIR}/sync_airports.sh}"
CACHE_SCRIPT="${HELPER_BUILD_CACHE:-${HELPERS_DIR}/build_cache.sh}"
WATCH_SCRIPT="${HELPER_AUTOPILOT:-${HELPERS_DIR}/autopilot.sh}"

format_cron_line_short() {
    local _line="$1" _tag="$2" _sched="" _out=""
    [ -n "$_line" ] || return 0
    _sched=$(printf '%s' "$_line" | awk '{print $1, $2, $3, $4, $5}')
    if [ -n "$_tag" ]; then
        _out="Cron   : ${_sched} (${_tag})"
    else
        _out="Cron   : ${_sched}"
    fi
    printf '%s\n' "$_out" | cut -c1-42
}

format_cron_hm() {
    local _hr="$1" _min="$2" _hm=""
    if echo "$_hr" | grep -qE '^[0-9]+$' && echo "$_min" | grep -qE '^[0-9]+$'; then
        _hm=$(awk -v h="$_hr" -v m="$_min" 'BEGIN { printf "%02d:%02d", h + 0, m + 0 }')
    else
        _hm=$(printf '%s:%s' "${_hr:-00}" "${_min:-00}")
    fi
    format_cli_time "$_hm"
}

prompt_cron_hour() {
    echo "" >&2
    echo "Recommended: 2 (2 AM), 3 (3 AM), 4 (4 AM)" >&2
    printf "Enter hour to run [0-23, Enter cancel]: " >&2
    local raw_hr=""
    if ! read_choice raw_hr; then return 1; fi
    raw_hr=$(echo "$raw_hr" | tr -d '\r ')
    if [ -z "$raw_hr" ]; then
        return 1
    fi
    if echo "$raw_hr" | grep -qE '^[0-9]+$' && [ "$raw_hr" -ge 0 ] && [ "$raw_hr" -le 23 ]; then
        echo "$raw_hr"
        return 0
    fi
    echo "⚠️ Invalid hour (must be 0-23)." >&2
    return 1
}

parse_airport_schedule() {
    local line=$(get_cron_job "sync_airports.sh")
    if [ -z "$line" ]; then
        echo "⚪ Disabled"
        return
    fi
    local min hr _dom mon _dow _rest
    IFS=' ' read -r min hr _dom mon _dow _rest <<EOF
$line
EOF

    local freq="Monthly"
    case "$mon" in
        "*/2") freq="Every 2mo" ;;
        "*/3") freq="Every 3mo" ;;
        "*/6") freq="Every 6mo" ;;
        "1")   freq="Yearly Jan 1" ;;
        "*")   freq="Monthly Day 1" ;;
        *)     freq="Custom ($mon)" ;;
    esac

    local time_str
    time_str=$(format_cron_hm "$hr" "$min")
    echo "🟢 Active (${freq} ${time_str})"
}

parse_cache_schedule() {
    local line=$(get_cron_job "build_cache.sh")
    if [ -z "$line" ]; then
        echo "⚪ Disabled"
        return
    fi
    local min hr _rest
    IFS=' ' read -r min hr _rest <<EOF
$line
EOF
    local time_str
    time_str=$(format_cron_hm "$hr" "$min")
    echo "🟢 Active (Daily at ${time_str})"
}

parse_autopilot_schedule() {
    local line=$(get_cron_job "autopilot.sh")
    if [ -z "$line" ]; then
        echo "⚪ Disabled"
        return
    fi
    local min _rest
    IFS=' ' read -r min _rest <<EOF
$line
EOF
    case "$min" in
        "*/2") echo "🟢 Active (Every 2m)" ;;
        "*/5") echo "🟢 Active (Every 5m)" ;;
        "*/10") echo "🟢 Active (Every 10m)" ;;
        "*/15") echo "🟢 Active (Every 15m)" ;;
        "*/30") echo "🟢 Active (Every 30m)" ;;
        *) echo "🟢 Active (${min})" ;;
    esac
}

configure_airport_sync() {
    while true; do
        clear_screen
        local line=$(get_cron_job "sync_airports.sh")
        local is_active=0
        [ -n "$line" ] && is_active=1

        local cur_min="" cur_hr="" _dom="" cur_mon="" _dow="" _rest=""
        if [ -n "$line" ]; then
            IFS=' ' read -r cur_min cur_hr _dom cur_mon _dow _rest <<EOF
$line
EOF
        fi
        cur_min=${cur_min:-"0"}
        cur_hr=${cur_hr:-"4"}
        cur_mon=${cur_mon:-"*"}

        hr
        echo "   ✈️  AIRPORT DICTIONARY CRON SYNC ✈️    "
        hr
        echo "📍 Cockpit > Cron > Airport Sync"
        echo_last_msg
        printf '%s\n' "Status : $(parse_airport_schedule)" | fold -s -w 42
        [ -n "$line" ] && format_cron_line_short "$line" "airports"
        hd
        echo "Options:"
        echo "  1) 📅 Set Sync Frequency"
        echo "  2) 🕒 Set Execution Time ($(format_cron_hm "$cur_hr" 0))"
        echo "  3) 🔘 Toggle Enable / Disable"
        echo "  4) ⚡ Run Sync Immediately Now"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-4, 00, ?]: "
        if ! read_choice S_OPT; then return 0; fi

        case "$S_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "automation"
                ;;
            1)
                clear_screen
                hr
                echo "       ⏰  CHOOSE SYNC FREQUENCY ⏰       "
                hr
                echo "  1) Monthly (1st of month)"
                echo "  2) Every 2 Months (Jan, Mar...)"
                echo "  3) Every 3 Months (Quarterly)"
                echo "  4) Every 6 Months (Jan 1, Jul 1)"
                echo "  5) Yearly (Once a year, Jan 1)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Frequency [0/q back, 1-5, 00]: "
                if ! read_choice F_SEL; then return 0; fi
                local new_mon="*"
                case "$F_SEL" in
                    00) return 99 ;;
                    1) new_mon="*" ;;
                    2) new_mon="*/2" ;;
                    3) new_mon="*/3" ;;
                    4) new_mon="*/6" ;;
                    5) new_mon="1" ;;
                    0|[qQ]) continue ;;
                    *) continue ;;
                esac

                set_cron_job "sync_airports.sh" "0 ${cur_hr} 1 ${new_mon} * ${SYNC_SCRIPT} >/dev/null 2>&1"
                set_last_msg "Airport sync schedule updated!"
                ;;
            2)
                local new_hr=$(prompt_cron_hour)
                if [ -n "$new_hr" ]; then
                    set_cron_job "sync_airports.sh" "0 ${new_hr} 1 ${cur_mon} * ${SYNC_SCRIPT} >/dev/null 2>&1"
                    set_last_msg "Run time set to $(format_cron_hm "$new_hr" 0)."
                fi
                ;;
            3)
                if [ "$is_active" = "1" ]; then
                    remove_cron_job "sync_airports.sh"
                    set_last_msg "Airport Code Sync disabled."
                else
                    set_cron_job "sync_airports.sh" "0 ${cur_hr} 1 ${cur_mon} * ${SYNC_SCRIPT} >/dev/null 2>&1"
                    set_last_msg "Airport Code Sync enabled."
                fi
                ;;
            4)
                echo ""
                echo "🔄 Triggering Airport Sync immediately..."
                "$SYNC_SCRIPT"
                pause
                ;;

            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

configure_cache_builder() {
    while true; do
        clear_screen
        local line=$(get_cron_job "build_cache.sh")
        local is_active=0
        [ -n "$line" ] && is_active=1

        local _min="" cur_hr="" _rest=""
        if [ -n "$line" ]; then
            IFS=' ' read -r _min cur_hr _rest <<EOF
$line
EOF
        fi
        cur_hr=${cur_hr:-"3"}

        hr
        echo "    🔄  SERVER CACHE CRON REFRESH 🔄      "
        hr
        echo "📍 Cockpit > Cron > Server Cache"
        echo_last_msg
        echo "Status : $(parse_cache_schedule)"
        [ -n "$line" ] && format_cron_line_short "$line" "cache"
        hd
        echo "Options:"
        echo "  1) 🕒 Set Execution Time ($(format_cron_hm "$cur_hr" 0))"
        echo "  2) 🔘 Toggle Enable / Disable"
        echo "  3) ⚡ Refresh Cache Immediately Now"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-3, 00, ?]: "
        if ! read_choice C_OPT; then return 0; fi

        case "$C_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "automation"
                ;;
            1)
                local new_hr=$(prompt_cron_hour)
                if [ -n "$new_hr" ]; then
                    set_cron_job "build_cache.sh" "0 ${new_hr} * * * ${CACHE_SCRIPT} >/dev/null 2>&1"
                    set_last_msg "Cache refresh time set to $(format_cron_hm "$new_hr" 0)."
                fi
                ;;
            2)
                if [ "$is_active" = "1" ]; then
                    remove_cron_job "build_cache.sh"
                    set_last_msg "Cache builder disabled."
                else
                    set_cron_job "build_cache.sh" "0 ${cur_hr} * * * ${CACHE_SCRIPT} >/dev/null 2>&1"
                    set_last_msg "Cache builder enabled."
                fi
                ;;
            3)
                echo ""
                echo "🔄 Refreshing provider cache now..."
                "$CACHE_SCRIPT"
                pause
                ;;

            00)
                return 99
                ;;
            0|[qQ]|[cC])
                return 0
                ;;
        esac
    done
}

configure_autopilot() {
    while true; do
        clear_screen
        local line=$(get_cron_job "autopilot.sh")
        local is_active=0
        [ -n "$line" ] && is_active=1

        hr
        echo "    🤖  AUTOPILOT FAILOVER CRON 🤖        "
        hr
        echo "📍 Cockpit > Settings > Cron > Autopilot"
        echo_last_msg
        echo "Status : $(parse_autopilot_schedule)"
        [ -n "$line" ] && format_cron_line_short "$line" "autopilot"
        hd
        echo "Options:"
        echo "  1) ⏱️  Set Interval (2, 5, 10, 15, 30m)"
        echo "  2) 🔘 Toggle Enable / Disable"
        echo "  3) ⚡ Run Autopilot Ping Check Now"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-3, 00, ?]: "
        if ! read_choice W_OPT; then return 0; fi

        case "$W_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "automation"
                ;;
            1)
                clear_screen
                hr
                echo "      ⏱️  AUTOPILOT CRON INTERVAL ⏱️     "
                hr
                echo "  1) Every 2 minutes (Aggressive)"
                echo "  2) Every 5 minutes (Recommended)"
                echo "  3) Every 10 minutes"
                echo "  4) Every 15 minutes"
                echo "  5) Every 30 minutes"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Interval [0/q back, 1-5, 00]: "
                if ! read_choice I_SEL; then return 0; fi
                local new_int="*/5"
                case "$I_SEL" in
                    00) return 99 ;;
                    1) new_int="*/2" ;;
                    2) new_int="*/5" ;;
                    3) new_int="*/10" ;;
                    4) new_int="*/15" ;;
                    5) new_int="*/30" ;;
                    0|[qQ]) continue ;;
                    *) continue ;;
                esac

                set_cron_job "autopilot.sh" "${new_int} * * * * ${WATCH_SCRIPT} --silent >/dev/null 2>&1"
                set_last_msg "Autopilot interval updated!"
                ;;
            2)
                if [ "$is_active" = "1" ]; then
                    remove_cron_job "autopilot.sh"
                    set_last_msg "Autopilot disabled."
                else
                    set_cron_job "autopilot.sh" "*/5 * * * * ${WATCH_SCRIPT} --silent >/dev/null 2>&1"
                    set_last_msg "Autopilot enabled (every 5m)."
                fi
                ;;
            3)
                echo ""
                echo "✈️ Running Autopilot check now..."
                "$WATCH_SCRIPT"
                pause
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

view_raw_crontab() {
    clear_screen
    hr
    echo "   📋  ROUTER CRONTAB: ROOT CRON 📋       "
    hr
    if [ ! -s "$CRON_FILE" ]; then
        echo "  (Crontab is empty)"
    else
        tr '\t\r' '  ' < "$CRON_FILE" | fold -s -w 42
    fi
    pause
}


configure_auto_update() {
    while true; do
        clear_screen
        local line=$(get_cron_job "update_manager.sh")
        local au_en=$(get_config_value "AUTO_UPDATE" "${DEFAULT_AUTO_UPDATE:-0}")
        local cur_min="15" cur_hr="4"
        if [ -n "$line" ]; then
            cur_min=$(echo "$line" | awk '{print $1}' | tr -dc '0-9')
            cur_hr=$(echo "$line" | awk '{print $2}' | tr -dc '0-9')
            [ -z "$cur_min" ] && cur_min="15"
            [ -z "$cur_hr" ] && cur_hr="4"
        fi
        local st_str="⚪ Off (Manual)"
        [ "$au_en" = "1" ] && [ -n "$line" ] && st_str="🟢 On ($(format_cron_hm "$cur_hr" "$cur_min"))"
        [ "$au_en" = "1" ] && [ -z "$line" ] && st_str="🟡 On (no cron)"

        hr
        echo "   ⬆️  AUTO-UPDATE CRON SCHEDULE ⬆️     "
        hr
        echo "📍 Cockpit > Settings > Cron > Updates"
        echo "Status : $st_str"
        [ -n "$line" ] && format_cron_line_short "$line" "update"
        hd
        echo "Options:"
        echo "  1) 🕒 Set Daily Hour ($(format_cron_hm "$cur_hr" "$cur_min"))"
        if [ "$au_en" = "1" ]; then
            echo "  2) ⚪ Disable Auto-Update (Manual)"
        else
            echo "  2) 🟢 Enable Auto-Update (Daily)"
        fi
        echo "  3) ↗️  Jump to Software Updates"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-3, 00, ?]: "
        if ! read_choice AU_OPT; then return 0; fi

        case "$AU_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "automation"
                ;;
            1)
                local new_hr=$(prompt_cron_hour)
                if [ -n "$new_hr" ]; then
                    local _au_cmd="${HELPERS_DIR}/update_manager.sh --cron >/dev/null 2>&1"
                    set_cron_job "update_manager.sh" "${cur_min} ${new_hr} * * * ${_au_cmd}"
                    set_config_value "AUTO_UPDATE" "1"
                    set_last_msg "Auto-update set to $(format_cron_hm "$new_hr" "$cur_min")."
                fi
                ;;
            2)
                local _au_out="" _au_msg=""
                if [ "$au_en" = "1" ]; then
                    _au_out=$(sh "${HELPERS_DIR}/update_manager.sh" --set-mode manual 2>/dev/null)
                else
                    _au_out=$(sh "${HELPERS_DIR}/update_manager.sh" --set-mode auto 2>/dev/null)
                    if [ "$cur_hr" != "4" ] || [ "$cur_min" != "15" ]; then
                        set_cron_job "update_manager.sh" "${cur_min} ${cur_hr} * * * ${HELPERS_DIR}/update_manager.sh --cron >/dev/null 2>&1"
                    fi
                fi
                _au_msg=$(printf '%s' "$_au_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p' | head -n1)
                set_last_msg "${_au_msg:-Auto-update mode updated.}"
                ;;
            3)
                run_helper "${HELPERS_DIR}/update_manager.sh" "Software Updates" --menu
                [ $? -eq 99 ] && return 99
                ;;
            00) return 99 ;;
            0|[qQ]|[cC]) return 0 ;;
        esac
    done
}

_tod_target_in_cache() {
    local _tgt="$1" _prov="$2"
    local _cache_d="${DIR_CACHE:-${CACHE_DIR:-/tmp/wgopilot_cache}}"
    local _cities_f="${_cache_d}/cities_by_cc.txt"
    local _countries_f="${_cache_d}/countries_sorted.txt"
    local _cp_f="${_cache_d}/cache_provider.txt"
    local _prov_lc _tgt_lc _city="" _cc="" _line="" _c_part="" _l_part="" _ap_hit="" _al_hit=""
    _prov_lc=$(printf '%s' "$_prov" | tr 'A-Z' 'a-z' | tr -d '\r ')
    is_provider_automated "$_prov_lc" || return 0
    if [ ! -s "$_cities_f" ] && [ ! -s "$_countries_f" ]; then
        return 0
    fi
    if [ -s "$_cp_f" ]; then
        local _cp_val
        _cp_val=$(tr -d '\r\n ' < "$_cp_f" 2>/dev/null | tr 'A-Z' 'a-z')
        [ -n "$_cp_val" ] && [ "$_cp_val" != "$_prov_lc" ] && return 0
    fi
    _tgt_lc=$(printf '%s' "$_tgt" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_tgt_lc" in
        ""|off|pool|recommended|best|auto|fastest|nearest|random|pause|disconnect|stop|*.conf|*.ovpn|*/*)
            return 0
            ;;
        *.wg.nordhold.net)
            [ "$_prov_lc" != "nordvpn" ] && return 1
            _city="${_tgt_lc%%.*}"
            _cc=$(printf '%s' "$_tgt_lc" | cut -d'.' -f2 | tr 'a-z' 'A-Z')
            ;;
        *.nordvpn.com|*.relays.mullvad.net|*.protonvpn.net|*.prod.surfshark.com|*.privacy.network)
            return 0
            ;;
        *:*)
            _city="${_tgt_lc%%:*}"
            _cc=$(printf '%s' "${_tgt_lc#*:}" | tr 'a-z' 'A-Z')
            ;;
        *)
            if printf '%s' "$_tgt_lc" | grep -qE '^[a-z]{2}[0-9]+$' || printf '%s' "$_tgt_lc" | grep -qE '^[a-z]{2}-[a-z0-9-]+$'; then
                return 0
            fi
            if [ -f "$ALIAS_FILE" ]; then
                _al_hit=$(grep -i "^${_tgt_lc}=" "$ALIAS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r ')
                if [ -n "$_al_hit" ]; then
                    _city=$(printf '%s' "${_al_hit%%:*}" | tr 'A-Z' 'a-z')
                    case "$_al_hit" in *:*) _cc=$(printf '%s' "${_al_hit#*:}" | tr 'a-z' 'A-Z') ;; esac
                fi
            fi
            if [ -z "$_city" ] && [ ${#_tgt_lc} -eq 2 ]; then
                local _cc_up
                _cc_up=$(printf '%s' "$_tgt_lc" | tr 'a-z' 'A-Z')
                [ "$_cc_up" = "UK" ] && _cc_up="GB"
                if [ -s "$_countries_f" ] && grep -qi "\[${_cc_up}\]" "$_countries_f" 2>/dev/null; then
                    return 0
                fi
                if [ -s "$_cities_f" ] && grep -qi "^${_cc_up}|" "$_cities_f" 2>/dev/null; then
                    return 0
                fi
                return 1
            fi
            if [ -z "$_city" ] && [ -f "${AIRPORTS_FILE:-${HELPERS_DIR}/airports.txt}" ]; then
                _ap_hit=$(grep -i "=${_tgt_lc}$" "${AIRPORTS_FILE:-${HELPERS_DIR}/airports.txt}" 2>/dev/null | head -n1 | cut -d'=' -f1)
                if [ -n "$_ap_hit" ]; then
                    _city=$(printf '%s' "${_ap_hit%%:*}" | tr 'A-Z' 'a-z')
                    _cc=$(printf '%s' "${_ap_hit#*:}" | tr 'a-z' 'A-Z')
                fi
            fi
            [ -z "$_city" ] && _city="$_tgt_lc"
            ;;
    esac
    [ "$_cc" = "UK" ] && _cc="GB"
    [ "$_cc" = "USA" ] && _cc="US"
    [ -s "$_cities_f" ] || return 0
    while IFS='|' read -r _c_part _l_part || [ -n "$_c_part" ]; do
        [ -z "$_l_part" ] && continue
        _c_part=$(printf '%s' "$_c_part" | tr 'a-z' 'A-Z')
        if [ -z "$_cc" ] || [ "$_c_part" = "$_cc" ]; then
            _l_part=$(printf '%s' "$_l_part" | tr 'A-Z' 'a-z')
            case " ${_l_part} " in
                *" ${_city} "*) return 0 ;;
            esac
        fi
    done < "$_cities_f"
    return 1
}

_print_tod_cache_warnings() {
    local _sched="$1" _prov="$2"
    [ -z "$_sched" ] || [ "$_sched" = "off" ] && return 0
    is_provider_automated "$_prov" || return 0
    local _pl _oifs="$IFS" _e _tgt _tn_t _tn_p
    _pl=$(printf '%s' "$_prov" | tr 'A-Z' 'a-z' | cut -c1-9)
    IFS=','
    for _e in $_sched; do
        IFS="$_oifs"
        case "$_e" in *=*) ;; *) continue ;; esac
        _tgt="${_e#*=}"
        _tgt=$(printf '%s' "$_tgt" | tr -d '\r ')
        [ -z "$_tgt" ] && continue
        if ! _tod_target_in_cache "$_tgt" "$_prov"; then
            _tn_t=$(printf '%s' "$_tgt" | cut -c1-16)
            _tn_p="$_pl"
            printf "Note: %s not on %s\n" "$_tn_t" "$_tn_p" | cut -c1-42
        fi
    done
    IFS="$_oifs"
}

cron_menu() {
    while true; do
        clear_screen
        load_config
        hr
        echo "  ⏰  SCHEDULED TASKS & CRON MANAGER ⏰  "
        hr
        echo "📍 Cockpit > Maintenance > Cron Tasks"
        echo "Provider : $(title_case "${PROVIDER:-nordvpn}" | cut -c1-29)"
        echo_last_msg
        local _ap_s _air_s _cac_s
        _ap_s=$(parse_autopilot_schedule | sed 's/🟢 Active (\([^)]*\))/ON \1/; s/⚪ Disabled/OFF/')
        if is_provider_automated; then
            _air_s=$(parse_airport_schedule | sed 's/Monthly Day 1 /1st@/; s/Yearly Jan 1 /Jan1@/; s/Every \([0-9]*\)mo /\1mo@/; s/🟢 Active (\(.*\))/ON \1/; s/⚪ Disabled/OFF/')
            _cac_s=$(parse_cache_schedule | sed 's/Daily at /@/; s/🟢 Active (\(.*\))/ON \1/; s/⚪ Disabled/OFF/')
            printf "  1) ✈️  Airports : %s\n" "$_air_s"
            printf "  2) 🔄 Cache    : %s\n" "$_cac_s"
        else
            printf "  1) \033[90m🔒 Airports : N/A (Static Mode)\033[0m\n"
            printf "  2) \033[90m🔒 Cache    : N/A (Static Mode)\033[0m\n"
        fi
        printf "  3) ✈️  Autopilot: %s\n" "$_ap_s"
        echo "  4) 📋 View Raw Router Crontab"
        local sch_mode sch_start sch_end sch_start_f sch_end_f
        sch_mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
        sch_start=$(get_config_value "FLIGHT_SCHEDULE_START" "22:00")
        sch_end=$(get_config_value "FLIGHT_SCHEDULE_END" "06:00")
        sch_start_f=$(format_cli_time "$sch_start")
        sch_end_f=$(format_cli_time "$sch_end")
        local sch_disp="OFF"
        [ "$sch_mode" = "pause_window" ] && sch_disp="Pause ${sch_start_f}-${sch_end_f}"
        [ "$sch_mode" = "connect_window" ] && sch_disp="Conn ${sch_start_f}-${sch_end_f}"
        printf "  5) 🛫 Flight   : %s\n" "$sch_disp"
        local au_tag="OFF"
        [ "$(get_config_value "AUTO_UPDATE" "${DEFAULT_AUTO_UPDATE:-0}")" = "1" ] && au_tag="ON"
        echo "  6) ⬆️  Auto-Upd : [${au_tag}]"
        local dur_en
        dur_en=$(get_config_value "DURESS_ENABLED" "0")
        if [ "$dur_en" = "1" ]; then
            local cap_s
            cap_s=$(get_config_value "DURESS_SYNC_SCHEDULE" "off")
            printf "  7) 🧳 Capsule  : [%s]\n" "$cap_s"
        fi
        local bt_sched bt_ips tod_sched bt_disp tod_disp
        bt_sched=$(get_config_value "DEVICE_BEDTIME_SCHEDULE" "off")
        bt_ips=$(get_config_value "DEVICE_BEDTIME_IPS" "")
        tod_sched=$(get_config_value "TOD_ROTATION_SCHEDULE" "off")
        bt_disp="OFF"
        [ "$bt_sched" != "off" ] && [ -n "$bt_sched" ] && bt_disp="$(format_cli_time "$bt_sched")"
        tod_disp="OFF"
        [ "$tod_sched" != "off" ] && [ -n "$tod_sched" ] && tod_disp="$(printf '%s' "$(format_cli_time "$tod_sched")" | cut -c1-19)"
        printf "  B) 🌙 Bedtime  : %s\n" "$bt_disp"
        printf "  R) 🔄 ToD Rot  : %s\n" "$tod_disp"
        _print_tod_cache_warnings "${tod_sched:-off}" "${PROVIDER:-nordvpn}"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ "$dur_en" = "1" ]; then
            printf "Option [0/q back, 1-7, B/R/J, 00, ?]: "
        else
            printf "Option [0/q back, 1-6, B/R/J, 00, ?]: "
        fi
        if ! read_choice M_CHOICE; then return 0; fi

        case "$M_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "automation"
                ;;
            [jJ])
                related_tools_menu cron "Scheduled Tasks"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                if ! is_provider_automated; then
                    show_static_mode_advisory "Airport Sync Schedule"
                    continue
                fi
                configure_airport_sync
                [ $? -eq 99 ] && return 99
                ;;
            2)
                if ! is_provider_automated; then
                    show_static_mode_advisory "Provider Cache Refresh"
                    continue
                fi
                configure_cache_builder
                [ $? -eq 99 ] && return 99
                ;;
            3)
                configure_autopilot
                [ $? -eq 99 ] && return 99
                ;;
            4) view_raw_crontab ;;
            5)
                echo "Daily VPN Flight Schedule:"
                echo "  1) Off (24x7 VPN)"
                echo "  2) Pause VPN during window"
                echo "  3) Connect VPN only in window"
                printf "Choice [1-3]: "
                local fsc_ch=""
                read_choice fsc_ch || continue
                local _cs_out _cs_msg
                _cs_out=""
                case "$fsc_ch" in
                    1) _cs_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --schedule off 2>/dev/null) ;;
                    2|3)
                        local f_m="pause_window"
                        [ "$fsc_ch" = "3" ] && f_m="connect_window"
                        printf "Start time [HH:00, e.g. 22]: "
                        local s_h="" e_h=""
                        read_choice s_h || continue
                        printf "End time   [HH:00, e.g. 06]: "
                        read_choice e_h || continue
                        _cs_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --schedule "$f_m" "$s_h" "$e_h" 2>/dev/null)
                        ;;
                    *) ;;
                esac
                if [ -n "$_cs_out" ]; then
                    _cs_msg=$(printf '%s' "$_cs_out" | jsonfilter -e '@.message' 2>/dev/null)
                    [ -z "$_cs_msg" ] && _cs_msg=$(printf '%s' "$_cs_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p' | head -n1)
                    if printf '%s' "$_cs_out" | grep -q '"status":"ok"'; then
                        echo "✓ ${_cs_msg:-Schedule updated.}"
                    else
                        echo "❌ ${_cs_msg:-Failed to update schedule.}"
                    fi
                fi
                pause
                ;;
            6)
                configure_auto_update
                [ $? -eq 99 ] && return 99
                ;;
            7)
                if [ "$dur_en" != "1" ]; then
                    echo "❌ Option 7 unavailable (Duress off)."
                    sleep 1
                    continue
                fi
                echo "Periodic Capsule Auto-Sync Schedule:"
                echo "  1) Off (Manual only)"
                echo "  2) Every 6 Hours"
                echo "  3) Every 12 Hours"
                echo "  4) Daily (03:30)"
                echo "  5) Weekly (Sunday 03:30)"
                echo "  6) ⚡ Trigger Auto-Sync Right Now"
                printf "Choice [1-6]: "
                local cap_ch="" _cap_out="" _cap_msg=""
                read_choice cap_ch || continue
                case "$cap_ch" in
                    1) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-sync-schedule off 2>/dev/null) ;;
                    2) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-sync-schedule 6h 2>/dev/null) ;;
                    3) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-sync-schedule 12h 2>/dev/null) ;;
                    4) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-sync-schedule daily 2>/dev/null) ;;
                    5) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-sync-schedule weekly 2>/dev/null) ;;
                    6) _cap_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --auto-sync-capsule --force 2>/dev/null) ;;
                    *) ;;
                esac
                if [ -n "$_cap_out" ]; then
                    _cap_msg=$(printf '%s' "$_cap_out" | jsonfilter -e '@.message' 2>/dev/null)
                    [ -z "$_cap_msg" ] && _cap_msg=$(printf '%s' "$_cap_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p' | head -n1)
                    if printf '%s' "$_cap_out" | grep -q '"status":"ok"'; then
                        echo "✓ ${_cap_msg:-Capsule sync schedule updated.}"
                    else
                        echo "❌ ${_cap_msg:-Capsule sync action failed.}"
                    fi
                fi
                pause
                ;;
            [bB])
                clear_screen
                hr
                echo "   🌙  DEVICE BEDTIME SCHEDULE 🌙         "
                hr
                echo "Window : $(format_cli_time "${bt_sched:-off}")"
                echo "LAN IPs: ${bt_ips:-none}"
                hd
                echo "  1) 🕒 Set Bedtime Window (HH:MM-HH:MM)"
                echo "  2) 💻 Set Target LAN IPs (comma-sep)"
                echo "  3) ⚪ Disable Bedtime (off)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-3, 00]: "
                local bt_opt="" bt_out="" bt_msg=""
                read_choice bt_opt || continue
                case "$bt_opt" in
                    00) return 99 ;;
                    0|[qQ]) ;;
                    1)
                        printf "Window [HH:MM-HH:MM or off]: "
                        local bt_win=""
                        read_choice bt_win || continue
                        if [ -n "$bt_win" ]; then
                            bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_SCHEDULE "$bt_win" 2>/dev/null)
                            bt_msg=$(printf '%s\n' "$bt_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                            if printf '%s\n' "$bt_out" | grep -q '"status":"ok"'; then
                                set_last_msg "${bt_msg:-Bedtime schedule updated.}"
                            else
                                echo "❌ ${bt_msg:-Invalid bedtime window.}"
                                pause
                            fi
                        fi
                        ;;
                    2)
                        echo "Comma-sep LAN IPs ('clear' to empty):"
                        printf "Device IPs [Enter skip]: "
                        local bt_in=""
                        read_choice bt_in || continue
                        if [ -n "$bt_in" ]; then
                            [ "$bt_in" = "clear" ] || [ "$bt_in" = "-" ] && bt_in=""
                            if bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_IPS "$bt_in" 2>/dev/null) && printf '%s\n' "$bt_out" | grep -q '"status":"ok"'; then
                                bt_msg=$(printf '%s\n' "$bt_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                                set_last_msg "${bt_msg:-Bedtime IPs updated.}"
                            else
                                bt_msg=$(printf '%s\n' "$bt_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                                echo "❌ ${bt_msg:-Failed to save device IPs.}"
                                pause
                            fi
                        fi
                        ;;
                    3)
                        if bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_SCHEDULE "off" 2>/dev/null) && printf '%s\n' "$bt_out" | grep -q '"status":"ok"'; then
                            set_last_msg "Device bedtime schedule disabled."
                        else
                            bt_msg=$(printf '%s\n' "$bt_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                            printf '%s\n' "❌ ${bt_msg:-Failed to disable bedtime.}" | fold -s -w 42
                            pause
                        fi
                        ;;
                esac
                ;;
            [rR])
                clear_screen
                hr
                echo "   🔄  TIME-OF-DAY GATE ROTATION 🔄       "
                hr
                echo "Provider : $(title_case "${PROVIDER:-nordvpn}" | cut -c1-29)"
                echo "Current: $(format_cli_time "${tod_sched:-off}")"
                echo "Format : HH:MM=target (e.g. 03:00=pool)"
                _print_tod_cache_warnings "${tod_sched:-off}" "${PROVIDER:-nordvpn}"
                hd
                echo "  1) ✏️  Set Rotation Schedule"
                echo "  2) ⚪ Disable Rotation (off)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-2, 00]: "
                local tod_opt="" tod_out="" tod_msg=""
                read_choice tod_opt || continue
                case "$tod_opt" in
                    00) return 99 ;;
                    0|[qQ]) ;;
                    1)
                        printf "Schedule [HH:MM=target or off]: "
                        local tod_in=""
                        read_choice tod_in || continue
                        if [ -n "$tod_in" ]; then
                            if [ "$tod_in" != "off" ] && ! printf '%s' "$tod_in" | grep -q '='; then
                                printf "Target [pool/city/airport, e.g. pool]: "
                                local tod_tgt=""
                                read_choice tod_tgt || continue
                                [ -n "$tod_tgt" ] && tod_in="${tod_in}=${tod_tgt}"
                            fi
                            if tod_out=$("${HELPERS_DIR}/settings_api.sh" --set TOD_ROTATION_SCHEDULE "$tod_in" 2>/dev/null) && printf '%s\n' "$tod_out" | grep -q '"status":"ok"'; then
                                tod_msg=$(printf '%s\n' "$tod_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                                set_last_msg "${tod_msg:-ToD rotation updated.}"
                            else
                                tod_msg=$(printf '%s\n' "$tod_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                                echo "❌ ${tod_msg:-Invalid ToD schedule.}"
                                pause
                            fi
                        fi
                        ;;
                    2)
                        if tod_out=$("${HELPERS_DIR}/settings_api.sh" --set TOD_ROTATION_SCHEDULE "off" 2>/dev/null) && printf '%s\n' "$tod_out" | grep -q '"status":"ok"'; then
                            set_last_msg "Time-of-day rotation disabled."
                        else
                            tod_msg=$(printf '%s\n' "$tod_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                            printf '%s\n' "❌ ${tod_msg:-Failed to disable rotation.}" | fold -s -w 42
                            pause
                        fi
                        ;;
                esac
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) echo "❌ Invalid option."; sleep 1 ;;
        esac
    done
}

case "$1" in
    --airports) configure_airport_sync ;;
    --cache) configure_cache_builder ;;
    --autopilot|--watchdog) configure_autopilot ;;
    --updates) sh "${HELPERS_DIR}/update_manager.sh" --menu ;;
    --auto-update) configure_auto_update ;;
    *) cron_menu; exit $? ;;
esac

