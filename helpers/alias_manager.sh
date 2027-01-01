#!/bin/sh
# ==============================================================================
# Helper: City Alias & Shortcut Manager (With Country Support)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
LOCATION_PICKER="${HELPERS_DIR}/location_picker.sh"
[ -f "$LOCATION_PICKER" ] && . "$LOCATION_PICKER"

# Ensure the file exists
[ ! -f "$ALIAS_FILE" ] && touch "$ALIAS_FILE"

add_new_alias() {
    local preset="$1"
    pick_location
    local pl_ret=$?
    [ $pl_ret -eq 99 ] && return 99
    if [ $pl_ret -eq 0 ]; then
        local sel_city="$SELECTED_CITY"
        local sel_code="$SELECTED_COUNTRY_CODE"
        local sel_cname="$SELECTED_COUNTRY_NAME"

        local sug_code=$(lookup_airport "$sel_city" "$sel_code")
        local iata_upper=$(echo "${sug_code:-n/a}" | tr 'a-z' 'A-Z')

            clear_screen
            hr
            echo "      🏷️  CREATE CUSTOM ALIAS 🏷️      "
            hr
            echo "Target City    : ${sel_city}"
            echo "Target Country : ${sel_cname} [${sel_code}]"
            echo "Airport Code   : ${iata_upper} (Always built-in)"

            local NEW_ALIAS=""
            if [ -n "$preset" ]; then
                preset=$(echo "$preset" | tr -d '\r ' | tr 'A-Z' 'a-z')
                echo "Shortcut Name  : ${preset}"
                hr
                printf "Save as '%s'? [Y/n, 0 cancel]: " "$preset"
                if ! read_choice CONF_NAME; then return 1; fi
                CONF_NAME=$(echo "$CONF_NAME" | tr -d '\r ')
                case "$CONF_NAME" in
                    0) return 1 ;;
                    [yY]|"") NEW_ALIAS="$preset" ;;
                    [nN])
                        printf "Enter name [0 cancel]: "
                        if ! read_choice NEW_ALIAS; then return 1; fi
                        NEW_ALIAS=$(echo "$NEW_ALIAS" | tr -d '\r ' | tr 'A-Z' 'a-z')
                        ;;
                    *)
                        NEW_ALIAS=$(echo "$CONF_NAME" | tr 'A-Z' 'a-z')
                        ;;
                esac
            else
                hd
                echo "  Examples: home, work, cabin, hq, client"
                echo_req_legend
                hr
                printf "Alias name%b (e.g. 'home') [0 cancel]: " "$(get_req_star)"
                if ! read_choice NEW_ALIAS; then return 1; fi
                NEW_ALIAS=$(echo "$NEW_ALIAS" | tr -d '\r ' | tr 'A-Z' 'a-z')
            fi

            NEW_ALIAS=$(echo "$NEW_ALIAS" | tr 'A-Z' 'a-z' | tr -d '\r ')
            if [ -n "$NEW_ALIAS" ] && [ "$NEW_ALIAS" != "0" ] && [ "$NEW_ALIAS" != "q" ]; then
                is_valid_alias_name "$NEW_ALIAS"
                local al_rc=$?
                if [ $al_rc -eq 2 ]; then
                    echo ""
                    echo "❌ '${NEW_ALIAS}' is a built-in airport."
                    echo "   Use custom names (e.g. home, work, hq)."
                    pause
                    return 1
                elif [ $al_rc -ne 0 ]; then
                    echo ""
                    echo "❌ Invalid alias (2-16: a-z,0-9,-,_)."
                    pause
                    return 1
                fi
                if ! acquire_file_lock "aliases" 5; then
                    echo ""
                    echo "❌ Aliases busy. Try again shortly."
                    pause
                    return 1
                fi
                trap 'release_file_lock "aliases"; exit 130' INT TERM
                trap 'release_file_lock "aliases"' EXIT
                set_config_value "$NEW_ALIAS" "${sel_city}:${sel_code}" "$ALIAS_FILE"
                local _al_tmp="${ALIAS_FILE}.tmp.$$" _al_u
                _al_u=$(umask)
                umask 077
                sort "$ALIAS_FILE" > "$_al_tmp" 2>/dev/null && [ -s "$_al_tmp" ] && chmod 600 "$_al_tmp" 2>/dev/null && mv -f "$_al_tmp" "$ALIAS_FILE" 2>/dev/null || rm -f "$_al_tmp" 2>/dev/null
                umask "$_al_u"
                release_file_lock "aliases"
                trap - EXIT INT TERM
                echo ""
                echo "✓ Shortcut saved: ${NEW_ALIAS} -> ${sel_city}"
                sleep 1
                return 0
            else
                echo "⏩ Operation cancelled."
                sleep 1
            fi
        fi
    rm -f /tmp/picked_location.txt
    return 1
}

_alias_city_in_cache() {
    local _cf="$1" _cc="$2" _ct="$3"
    [ -s "$_cf" ] || return 0
    awk -F'|' -v cc="$_cc" -v ct="$_ct" '
        BEGIN {
            gsub(/[\r ]/, "", cc); cc = toupper(cc)
            if (cc == "UK") cc = "GB"
            if (cc == "USA") cc = "US"
            gsub(/[\r ]/, "", ct); ct = tolower(ct)
            if (ct == "") { found = 1; exit 0 }
            needle = " " ct " "
        }
        NF >= 2 && $2 != "" {
            c = toupper($1); gsub(/[\r ]/, "", c)
            if (cc == "" || c == cc) {
                lst = " " tolower($2) " "
                gsub(/\r/, " ", lst)
                if (index(lst, needle) > 0) {
                    found = 1
                    exit 0
                }
            }
        }
        END { exit (found ? 0 : 1) }
    ' "$_cf"
}

show_aliases() {
    if ! is_provider_automated; then
        show_static_mode_advisory "Destination Airport Aliases"
        return 0
    fi
    while true; do
        clear_screen
        load_config
        local _al_prov_raw="${PROVIDER:-nordvpn}"
        local _al_prov_lc
        _al_prov_lc=$(printf '%s' "$_al_prov_raw" | tr 'A-Z' 'a-z' | tr -d '\r ')
        local _al_prov_lbl
        _al_prov_lbl=$(title_case "$_al_prov_raw" | cut -c1-29)
        local _al_cache_d="${DIR_CACHE:-${CACHE_DIR:-/tmp/wgopilot_cache}}"
        local _al_cities_f="${_al_cache_d}/cities_by_cc.txt"
        local _al_check_cache=0
        if [ -s "$_al_cities_f" ]; then
            local _al_cp_val=""
            [ -s "${_al_cache_d}/cache_provider.txt" ] && _al_cp_val=$(tr -d '\r\n ' < "${_al_cache_d}/cache_provider.txt" 2>/dev/null | tr 'A-Z' 'a-z')
            if [ -z "$_al_cp_val" ] || [ "$_al_cp_val" = "$_al_prov_lc" ]; then
                _al_check_cache=1
            fi
        fi
        hr
        echo "   🏷️  CUSTOM DESTINATION ALIASES 🏷️   "
        hr
        echo "Provider : ${_al_prov_lbl}"
        echo " (All 225+ airport codes work built-in!)"
        hd
        if [ ! -s "$ALIAS_FILE" ]; then
            echo "  No custom aliases (e.g. home, work, hq)."
        else
            local _al_short_p _al_tag _al_body _al_body_max
            _al_short_p=$(printf '%s' "$_al_prov_lc" | cut -c1-9)
            _al_tag=" [N/A on ${_al_short_p}]"
            _al_body_max=$((38 - ${#_al_tag}))
            while IFS= read -r LINE; do
                [ -z "$LINE" ] && continue
                case "$LINE" in
                    \#*|[[:space:]]*\#*) continue ;;
                esac
                ALIAS=$(echo "$LINE" | cut -d'=' -f1)
                VAL=$(echo "$LINE" | cut -d'=' -f2-)
                CITY=$(echo "$VAL" | cut -d':' -f1)
                case "$VAL" in
                    *:*) CODE=$(echo "$VAL" | cut -d':' -f2) ;;
                    *) CODE="" ;;
                esac

                if [ "$_al_check_cache" -eq 1 ] && ! _alias_city_in_cache "$_al_cities_f" "$CODE" "$CITY"; then
                    if [ -n "$CODE" ]; then
                        _al_body=$(printf "%s -> %s [%s]" "$ALIAS" "$CITY" "$CODE")
                        if [ "${#_al_body}" -gt "$_al_body_max" ]; then
                            _al_body=$(printf "%s->%s[%s]" "$ALIAS" "$CITY" "$CODE")
                        fi
                    else
                        _al_body=$(printf "%s -> %s" "$ALIAS" "$CITY")
                        if [ "${#_al_body}" -gt "$_al_body_max" ]; then
                            _al_body=$(printf "%s->%s" "$ALIAS" "$CITY")
                        fi
                    fi
                    if [ "${#_al_body}" -gt "$_al_body_max" ]; then
                        _al_body=$(printf '%s' "$_al_body" | cut -c1-"$_al_body_max")
                    fi
                    printf "  • %s%s\n" "$_al_body" "$_al_tag"
                elif [ -n "$CODE" ]; then
                    _al_body=$(printf "%-6s -> %-14s [%s]" "$ALIAS" "$CITY" "$CODE")
                    [ "${#_al_body}" -gt 38 ] && _al_body=$(printf '%s' "$_al_body" | cut -c1-38)
                    printf "  • %s\n" "$_al_body"
                else
                    _al_body=$(printf "%-6s -> %s" "$ALIAS" "$CITY")
                    [ "${#_al_body}" -gt 38 ] && _al_body=$(printf '%s' "$_al_body" | cut -c1-38)
                    printf "  • %s\n" "$_al_body"
                fi
            done < "$ALIAS_FILE"
        fi
        hr
        echo "Actions:"
        echo "  1) ➕ Add / Edit Alias (Browse)"
        echo "  2) 🗑️  Delete an Alias"
        echo "  3) ✈️  Airport Code Dictionary"
        echo "  4) ⏰ Airport Sync Schedule (Cron)"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-4, J, 00, ?]: "
        if ! read_choice A_CHOICE; then return 0; fi

        case "$A_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "aliases"
                ;;
            [jJ])
                related_tools_menu aliases "Destination Aliases"
                [ $? -eq 99 ] && return 99
                ;;
            4)
                run_helper "${INSTALL_DIR}/helpers/cron_manager.sh" "Airport Sync Cron Schedule" --airports
                [ $? -eq 99 ] && return 99
                ;;
            1)
                add_new_alias
                [ $? -eq 99 ] && return 99
                ;;
            2)
                echo ""
                printf "Alias name to delete [0 cancel]: "
                if ! read_choice DEL_CHOICE; then return 0; fi
                DEL_CHOICE=$(echo "$DEL_CHOICE" | tr -d '\r ')

                if [ -n "$DEL_CHOICE" ] && [ "$DEL_CHOICE" != "0" ]; then
                    local target_alias=""
                    if echo "$DEL_CHOICE" | grep -qE '^[0-9]+$'; then
                        target_alias=$(grep -v '^[[:space:]]*#' "$ALIAS_FILE" 2>/dev/null | grep -v '^[[:space:]]*$' | sed -n "${DEL_CHOICE}p" | cut -d'=' -f1)
                    else
                        target_alias=$(echo "$DEL_CHOICE" | tr 'A-Z' 'a-z')
                    fi

                    if [ -n "$target_alias" ] && grep -qi "^${target_alias}=" "$ALIAS_FILE" 2>/dev/null; then
                        if is_interactive_tty && ! confirm_prompt "Delete custom alias '${target_alias}'?" "n"; then
                            echo "⏩ Cancelled."
                            pause
                            continue
                        fi
                        local _exact_key
                        _exact_key=$(grep -i "^${target_alias}=" "$ALIAS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f1)
                        if ! acquire_file_lock "aliases" 5; then
                            echo "❌ Aliases busy. Try again shortly."
                            pause
                            continue
                        fi
                        trap 'release_file_lock "aliases"; exit 130' INT TERM
                        trap 'release_file_lock "aliases"' EXIT
                        if remove_config_value "${_exact_key:-$target_alias}" "$ALIAS_FILE"; then
                            echo "✓ Deleted alias '${target_alias}'."
                        else
                            echo "❌ Failed to delete '${target_alias}'."
                        fi
                        release_file_lock "aliases"
                        trap - EXIT INT TERM
                    else
                        echo "❌ Alias '${DEL_CHOICE}' not found."
                    fi
                    pause
                fi
                ;;
            3)
                pick_location
                local pl_ret=$?
                [ $pl_ret -eq 99 ] && return 99
                if [ $pl_ret -eq 0 ]; then
                    local sel_city="$SELECTED_CITY"
                    local sel_code="$SELECTED_COUNTRY_CODE"
                    local sel_cname="$SELECTED_COUNTRY_NAME"

                    local cur_code=$(lookup_airport "$sel_city" "$sel_code")
                    cur_code=${cur_code:-"None"}

                    clear_screen
                    hr
                    echo "    ✈️  AIRPORT CODE DICTIONARY ✈️     "
                    hr
                    echo "Target City    : ${sel_city}"
                    echo "Target Country : ${sel_cname} [${sel_code}]"
                    echo "Current Code   : ${cur_code}"
                    hd
                    echo_req_legend
                    hr
                    printf "Enter 3-letter code%b [0 cancel]: " "$(get_req_star)"
                    if ! read_choice EDIT_CODE; then return 0; fi
                    EDIT_CODE=$(echo "$EDIT_CODE" | tr -d '\r ' | tr 'A-Z' 'a-z')

                    if [ -n "$EDIT_CODE" ] && [ "$EDIT_CODE" != "0" ] && [ "$EDIT_CODE" != "q" ]; then
                        if ! echo "$EDIT_CODE" | grep -qE '^[a-z]{3}$'; then
                            echo ""
                            echo "❌ Code must be 3 letters (e.g. clt)."
                            pause
                            continue
                        fi
                        local norm_city=$(echo "$sel_city" | tr 'A-Z' 'a-z')
                        local norm_cc=$(echo "$sel_code" | tr 'A-Z' 'a-z')
                        if ! acquire_file_lock "airports" 5; then
                            echo ""
                            echo "❌ Airports DB busy. Try again."
                            pause
                            continue
                        fi
                        trap 'release_file_lock "airports"; exit 130' INT TERM
                        trap 'release_file_lock "airports"' EXIT
                        remove_config_value "${norm_city}:${norm_cc}" "$AIRPORTS_FILE"
                        set_config_value "${norm_city}:${norm_cc}" "$EDIT_CODE" "$AIRPORTS_FILE"
                        local _ap_tmp="${AIRPORTS_FILE}.tmp.$$"
                        sort "$AIRPORTS_FILE" > "$_ap_tmp" 2>/dev/null && [ -s "$_ap_tmp" ] && chmod 644 "$_ap_tmp" 2>/dev/null && mv -f "$_ap_tmp" "$AIRPORTS_FILE" 2>/dev/null || rm -f "$_ap_tmp" 2>/dev/null
                        release_file_lock "airports"
                        trap - EXIT INT TERM
                        echo ""
                        echo "✓ Code updated: ${sel_city} -> ${EDIT_CODE}"
                        pause
                    fi
                fi
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
            *)
                ;;
        esac
    done
}

case "$1" in
    --list-json)
        printf '{"status":"ok","aliases":['
        first=1
        while IFS='=' read -r a v || [ -n "$a" ]; do
            [ -z "$a" ] && continue
            case "$a" in \#*) continue ;; esac
            [ $first -eq 0 ] && printf ','
            first=0
            printf '{"alias":"%s","city":"%s","country":"%s"}' "$(jesc "$a")" "$(jesc "${v%%:*}")" "$(jesc "${v#*:}")"
        done < "$ALIAS_FILE"
        printf ']}\n'
        exit 0
        ;;
    --set)
        # Non-interactive: --set <alias> <city> <country-code>
        a=$(echo "$2" | tr 'A-Z' 'a-z' | tr -d '\r ')
        c=$(echo "$3" | tr 'A-Z' 'a-z' | tr -d '\r ')
        cc=$(echo "$4" | tr 'a-z' 'A-Z' | tr -d '\r ')
        is_valid_alias_name "$a"
        al_rc=$?
        if [ $al_rc -eq 2 ]; then
            printf '{"status":"error","message":"'\''%s'\'' is a reserved 3-letter airport code (already built-in). Choose a custom alias name like home, work, or hq."}\n' "$(jesc "$a")"
            exit 1
        elif [ $al_rc -ne 0 ]; then
            echo '{"status":"error","message":"Alias must be 2-16 lowercase letters, numbers, dashes, or underscores (e.g. home, work, branch-1)."}'; exit 1
        fi
        if ! echo "$c" | grep -qE '^[a-z0-9_-]{2,40}$'; then
            echo '{"status":"error","message":"City slug must be 2-40 letters, numbers, or dashes (e.g. charlotte, new-york)."}'; exit 1
        fi
        if ! is_valid_country_code "$cc"; then
            echo '{"status":"error","message":"Country must be a 2-letter ISO code (e.g. US, UK, DE)."}'; exit 1
        fi
        if ! acquire_file_lock "aliases" 5; then
            echo '{"status":"error","message":"Another process is updating aliases. Please retry."}'
            exit 1
        fi
        trap 'release_file_lock "aliases"; exit 130' INT TERM
        trap 'release_file_lock "aliases"' EXIT
        set_config_value "$a" "${c}:${cc}" "$ALIAS_FILE"
        _al_tmp="${ALIAS_FILE}.tmp.$$"
        _al_u=$(umask)
        umask 077
        sort "$ALIAS_FILE" > "$_al_tmp" 2>/dev/null && [ -s "$_al_tmp" ] && chmod 600 "$_al_tmp" 2>/dev/null && mv -f "$_al_tmp" "$ALIAS_FILE" 2>/dev/null || rm -f "$_al_tmp" 2>/dev/null
        umask "$_al_u"
        release_file_lock "aliases"
        trap - EXIT INT TERM
        printf '{"status":"ok","message":"Alias %s now points to %s (%s)."}\n' "$(jesc "$a")" "$(jesc "$c")" "$cc"
        exit 0
        ;;
    --remove)
        a=$(echo "$2" | tr 'A-Z' 'a-z' | tr -d '\r ')
        if ! echo "$a" | grep -qE '^[a-z0-9_-]{1,32}$'; then
            echo '{"status":"error","message":"Invalid alias name."}'
            exit 1
        fi
        if ! acquire_file_lock "aliases" 5; then
            echo '{"status":"error","message":"Another process is updating aliases. Please retry."}'
            exit 1
        fi
        trap 'release_file_lock "aliases"; exit 130' INT TERM
        trap 'release_file_lock "aliases"' EXIT
        if grep -qi "^${a}=" "$ALIAS_FILE" 2>/dev/null; then
            _exact_key=$(grep -i "^${a}=" "$ALIAS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f1)
            if remove_config_value "${_exact_key:-$a}" "$ALIAS_FILE" && ! grep -qi "^${a}=" "$ALIAS_FILE" 2>/dev/null; then
                release_file_lock "aliases"
                trap - EXIT INT TERM
                printf '{"status":"ok","message":"Alias %s removed."}\n' "$(jesc "$a")"
                exit 0
            fi
            release_file_lock "aliases"
            trap - EXIT INT TERM
            echo '{"status":"error","message":"Could not update aliases file."}'
            exit 1
        fi
        release_file_lock "aliases"
        trap - EXIT INT TERM
        echo '{"status":"error","message":"No such alias."}'
        exit 1
        ;;
    --add)
        add_new_alias "$2"
        exit $?
        ;;
    *)
        show_aliases
        exit $?
        ;;
esac
