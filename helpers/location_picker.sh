#!/bin/sh
# ==============================================================================
# Helper: Reusable Country & City Location Picker
# ==============================================================================

if [ -z "$HELPERS_DIR" ] || [ ! -f "${HELPERS_DIR}/common.sh" ]; then
    if [ -f "$(dirname "$0")/helpers/common.sh" ]; then
        HELPERS_DIR=$(cd "$(dirname "$0")/helpers" && pwd)
    else
        HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
    fi
fi
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
_LP_REQ_PROV=""
case "$(basename "$0")" in
    location_picker.sh|*location_picker*) _LP_REQ_PROV="${PROVIDER:-}" ;;
esac
load_config
[ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
LOOKUP_HELPER="${HELPERS_DIR}/lookup_city.sh"

LOC_COUNTRIES_TMP="/tmp/vpn_countries_indexed.$$.txt"
LOC_CITIES_TMP="/tmp/vpn_cities_indexed.$$.txt"
LOC_CITIES_RAW_TMP="/tmp/vpn_cities_raw.$$.txt"

cleanup_loc_tmp() {
    rm -f "$LOC_COUNTRIES_TMP" "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP" \
          /tmp/vpn_countries_indexed.txt /tmp/vpn_cities_indexed.txt /tmp/vpn_cities_raw.txt 2>/dev/null
}
trap cleanup_loc_tmp EXIT INT TERM HUP

_loc_resolve_active() {
    _act_city=$(get_active_session_var "ACTIVE_CITY" "")
    _act_cc=$(get_active_session_var "ACTIVE_COUNTRY_CODE" "")
    local _act_host=$(get_active_session_var "ACTIVE_HOSTNAME" "")
    local _act_tgt=$(get_active_session_var "ACTIVE_TARGET" "")
    [ -z "$_act_city" ] && [ -n "$_act_tgt" ] && _act_city="$_act_tgt"
    case "$_act_city" in
        *:*)
            [ -z "$_act_cc" ] && _act_cc="${_act_city#*:}"
            _act_city="${_act_city%%:*}"
            ;;
    esac
    if [ -n "$_act_city" ] && [ ${#_act_city} -eq 3 ] && [ -f "$AIRPORTS_FILE" ]; then
        local _ap_lc=$(printf '%s' "$_act_city" | tr 'A-Z' 'a-z')
        local _ap_hit=$(grep -i "=${_ap_lc}$" "$AIRPORTS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f1)
        if [ -n "$_ap_hit" ]; then
            _act_city="${_ap_hit%%:*}"
            [ -z "$_act_cc" ] && _act_cc="${_ap_hit#*:}"
        fi
    fi
    if [ -z "$_act_cc" ] && [ -n "$_act_host" ]; then
        case "$_act_host" in
            *.wg.nordhold.net)
                [ -z "$_act_city" ] && _act_city=$(printf '%s' "$_act_host" | cut -d'.' -f1)
                _act_cc=$(printf '%s' "$_act_host" | cut -d'.' -f2)
                ;;
            [a-zA-Z][a-zA-Z][0-9]*.*|[a-zA-Z][a-zA-Z]-*)
                _act_cc=$(printf '%s' "$_act_host" | cut -c1-2)
                ;;
        esac
    fi
    _act_city=$(printf '%s' "$_act_city" | tr 'A-Z' 'a-z' | tr -d '\r ')
    _act_cc=$(printf '%s' "$_act_cc" | tr 'a-z' 'A-Z' | tr -d '\r ')
}

pick_location() {
    load_config
    [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
    if ! is_provider_automated; then
        show_static_mode_advisory "Destination Location Picker"
        return 1
    fi
    local mode="$1"
    local pre_cc="$2"
    local prev_depth="${WGOPILOT_DEPTH:-0}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))
    SELECTED_CITY=""
    SELECTED_COUNTRY_CODE=""
    SELECTED_COUNTRY_NAME=""
    local _act_city="" _act_cc=""
    local _c_page=1
    local _c_per_page=15
    local _c_need_reload=1

    while true; do
        _loc_resolve_active
        local selected_code=""
        local selected_name=""
        if [ -n "$pre_cc" ]; then
            selected_code="$pre_cc"
            selected_name="$pre_cc"
            pre_cc=""
        else
            clear_screen
            load_config
            [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
            local grp_lbl=$(get_server_group_label "$SERVER_GROUP" "$PROVIDER")
            local lp_prov=$(title_case "${PROVIDER:-nordvpn}" | cut -c1-28)

            if [ "$_c_need_reload" -eq 1 ] || [ ! -s "$LOC_COUNTRIES_TMP" ]; then
                local country_list
                country_list=$(PROVIDER="$PROVIDER" sh "$LOOKUP_HELPER" --list-countries 2>/dev/null)
                if [ -z "$country_list" ]; then
                    local build_cache_bin="${HELPERS_DIR}/build_cache.sh"
                    if [ -f "$build_cache_bin" ]; then
                        run_with_spinner "Building location cache..." sh "$build_cache_bin" "$PROVIDER"
                    fi
                    country_list=$(PROVIDER="$PROVIDER" sh "$LOOKUP_HELPER" --list-countries 2>/dev/null)
                fi

                if [ -z "$country_list" ]; then
                    diagnose_network_health
                    display_error_banner "Location Cache Unavailable" \
                        "Failed to retrieve or build the country list from provider API." \
                        "Ensure router WAN connection and DNS resolution are working." \
                        "Try reconnecting to a known server/alias first." \
                        "Rebuild cache via $(nav_hint cache)."
                    if confirm_prompt "Rebuild location cache now?" "y"; then
                        [ -f "${HELPERS_DIR}/build_cache.sh" ] && sh "${HELPERS_DIR}/build_cache.sh" "$PROVIDER"
                        country_list=$(PROVIDER="$PROVIDER" sh "$LOOKUP_HELPER" --list-countries 2>/dev/null)
                    fi
                    if [ -z "$country_list" ]; then
                        pause
                        export WGOPILOT_DEPTH="$prev_depth"
                        return 1
                    fi
                fi

                printf '%s\n' "$country_list" > "$LOC_COUNTRIES_TMP"
                _c_need_reload=0
            fi

            local _total_c
            _total_c=$(wc -l < "$LOC_COUNTRIES_TMP" 2>/dev/null | tr -dc '0-9')
            _total_c="${_total_c:-0}"
            local _total_pages=$(( (_total_c + _c_per_page - 1) / _c_per_page ))
            [ "$_total_pages" -lt 1 ] && _total_pages=1
            [ "$_c_page" -lt 1 ] && _c_page=1
            [ "$_c_page" -gt "$_total_pages" ] && _c_page="$_total_pages"
            local _p_start=$(( (_c_page - 1) * _c_per_page + 1 ))
            local _p_end=$(( _p_start + _c_per_page - 1 ))

            hr
            printf "     🌍  COUNTRIES (Page %d/%d)  🌍\n" "$_c_page" "$_total_pages"
            echo " Provider  : ${lp_prov}"
            echo " Group Type: ${grp_lbl}"
            hr

            local tw=$(get_term_width)
            if [ "$mode" = "--connect" ]; then
                echo "  @) ⚡ Quick Alias (or type @clt)"
                hd
            fi
            if [ "$tw" -lt 55 ]; then
                awk -v act="$_act_cc" -v s="$_p_start" -v e="$_p_end" '
                NR >= s && NR <= e {
                    gut = (act != "" && index($0, "[" act "]") > 0) ? "⭐" : "  "
                    pref_len = (NR >= 100) ? 7 : 6
                    max_w = 42 - pref_len
                    disp = $0
                    if (length(disp) > max_w) {
                        if (match(disp, / \[[A-Za-z0-9]+\]$/)) {
                            suf = substr(disp, RSTART)
                            nm = substr(disp, 1, RSTART - 1)
                            nm_max = max_w - length(suf) - 1
                            if (nm_max < 1) nm_max = 1
                            nm_cut = substr(nm, 1, nm_max)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…" suf
                        } else {
                            nm_cut = substr(disp, 1, max_w - 1)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…"
                        }
                    }
                    printf "%s%2d) %s\n", gut, NR, disp
                }' "$LOC_COUNTRIES_TMP"
            else
                local _cw=$(( (tw - 14) / 2 ))
                [ "$_cw" -lt 22 ] && _cw=22
                [ "$_cw" -gt 36 ] && _cw=36
                awk -v act="$_act_cc" -v cw="$_cw" -v s="$_p_start" -v e="$_p_end" '
                NR >= s && NR <= e {
                    shown++
                    gut = (act != "" && index($0, "[" act "]") > 0) ? "⭐" : "  "
                    max_w = cw
                    disp = $0
                    if (length(disp) > max_w) {
                        if (match(disp, / \[[A-Za-z0-9]+\]$/)) {
                            suf = substr(disp, RSTART)
                            nm = substr(disp, 1, RSTART - 1)
                            nm_max = max_w - length(suf) - 1
                            if (nm_max < 1) nm_max = 1
                            nm_cut = substr(nm, 1, nm_max)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…" suf
                        } else {
                            nm_cut = substr(disp, 1, max_w - 1)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…"
                        }
                    }
                    pad = cw - length(disp)
                    if (pad < 0) pad = 0
                    sp = ""
                    for (pi = 0; pi < pad; pi++) sp = sp " "
                    printf "%s%2d) %s%s %s", gut, NR, disp, sp, (shown%2==0?ORS:"")
                } END { if (shown%2!=0) print "" }' "$LOC_COUNTRIES_TMP"
            fi
            if [ -n "$_act_cc" ] || [ -n "$_act_city" ]; then
                local act_disp=""
                if [ -n "$_act_city" ] && [ "$(printf '%s' "$_act_city" | tr 'a-z' 'A-Z')" != "$_act_cc" ]; then
                    local _ac_title
                    _ac_title=$(printf '%s' "$_act_city" | tr '_-' '  ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2)); print}')
                    if [ -n "$_act_cc" ]; then
                        local _cc_suf=" [${_act_cc}]"
                        local _ac_max=$(( 28 - ${#_cc_suf} ))
                        if [ "${#_ac_title}" -gt "$_ac_max" ]; then
                            _ac_title="$(printf '%s' "$_ac_title" | cut -c1-$((_ac_max - 1)) | sed 's/ *$//')…"
                        fi
                        act_disp="${_ac_title}${_cc_suf}"
                    else
                        act_disp=$(printf '%s' "$_ac_title" | cut -c1-28)
                    fi
                elif [ -n "$_act_cc" ]; then
                    local _cn_line=""
                    [ -s "$LOC_COUNTRIES_TMP" ] && _cn_line=$(awk -v tag="[${_act_cc}]" 'index($0, tag) > 0 { print $0; exit }' "$LOC_COUNTRIES_TMP" 2>/dev/null)
                    if [ -n "$_cn_line" ]; then
                        local _cc_suf=" [${_act_cc}]"
                        local _cn_only="${_cn_line%"$_cc_suf"}"
                        local _cn_max=$(( 28 - ${#_cc_suf} ))
                        if [ "${#_cn_only}" -gt "$_cn_max" ]; then
                            _cn_only="$(printf '%s' "$_cn_only" | cut -c1-$((_cn_max - 1)) | sed 's/ *$//')…"
                        fi
                        act_disp="${_cn_only}${_cc_suf}"
                    else
                        act_disp="[${_act_cc}]"
                    fi
                fi
                [ -n "$act_disp" ] && echo "  ⭐ Active: ${act_disp}"
            fi
            local gs_disp=$(get_gate_select_display | cut -d'|' -f1)
            hr
            echo "  [#] Pick  [n/p] Page  [a-z or /a] Jump"
            echo "  G) 🔄 Server Group (${grp_lbl})"
            echo "  B) 🎯 Gate Mode (${gs_disp})"
            echo_related_hint
            echo "  0) $(get_menu_exit_label)"
            echo_cockpit_exit
            hr
            if [ "${WGOPILOT_DEPTH:-0}" -ge 2 ]; then
                if [ "$mode" = "--connect" ]; then
                    printf "Opt [1-N,n/p,/a,@,G/B,0/00,?]: "
                else
                    printf "Opt [1-N,n/p,/a,G/B,0/00,?]: "
                fi
            else
                if [ "$mode" = "--connect" ]; then
                    printf "Opt [1-N,n/p,/a,@,G/B,0/q,?]: "
                else
                    printf "Opt [1-N,n/p,/a,G/B,0/q,?]: "
                fi
            fi
            if ! read_choice C_CHOICE; then
                rm -f "$LOC_COUNTRIES_TMP"
                export WGOPILOT_DEPTH="$prev_depth"
                return 1
            fi

            [ -z "$C_CHOICE" ] && continue
            if [ "$mode" = "--connect" ]; then
                case "$C_CHOICE" in
                    @|alias)
                        rm -f "$LOC_COUNTRIES_TMP"
                        if command -v connect_by_alias >/dev/null 2>&1; then
                            connect_by_alias
                            local _cba_rc=$?
                            export WGOPILOT_DEPTH="$prev_depth"
                            [ "$_cba_rc" -eq 99 ] && return 99
                            return 1
                        fi
                        continue
                        ;;
                    @*)
                        rm -f "$LOC_COUNTRIES_TMP"
                        local _at_al="${C_CHOICE#@}"
                        if [ -n "$_at_al" ] && command -v run_connection >/dev/null 2>&1; then
                            TARGET="$_at_al"
                            run_connection
                            local _rc_at=$?
                            if [ "$_rc_at" -eq 0 ]; then
                                export WGOPILOT_DEPTH="$prev_depth"
                                return 0
                            elif [ "$_rc_at" -eq 99 ]; then
                                export WGOPILOT_DEPTH="$prev_depth"
                                return 99
                            fi
                            TARGET=""
                        fi
                        _c_need_reload=1
                        continue
                        ;;
                esac
            fi
            case "$C_CHOICE" in
                n|N|">"|"+")
                    [ "$_c_page" -lt "$_total_pages" ] && _c_page=$((_c_page + 1))
                    continue
                    ;;
                p|P|"<"|"-")
                    [ "$_c_page" -gt 1 ] && _c_page=$((_c_page - 1))
                    continue
                    ;;
                \?|help|h|[hH])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "locations"
                    continue
                    ;;
                [jJ])
                    related_tools_menu servers "Destination Gates"
                    [ $? -eq 99 ] && { rm -f "$LOC_COUNTRIES_TMP"; export WGOPILOT_DEPTH="$prev_depth"; return 99; }
                    _c_need_reload=1
                    continue
                    ;;
                /[a-zA-Z])
                    local _jmp_ch
                    _jmp_ch=$(printf '%s' "${C_CHOICE#/}" | tr 'A-Z' 'a-z')
                    local _jmp_ln
                    _jmp_ln=$(awk -v ch="$_jmp_ch" 'tolower(substr($0, 1, 1)) == ch { print NR; exit }' "$LOC_COUNTRIES_TMP" 2>/dev/null)
                    if [ -n "$_jmp_ln" ]; then
                        _c_page=$(( (_jmp_ln - 1) / _c_per_page + 1 ))
                    else
                        echo "ℹ️ No country starts with '$(printf '%s' "$_jmp_ch" | tr 'a-z' 'A-Z')'."
                        sleep 1
                    fi
                    continue
                    ;;
            esac
            if [ "$C_CHOICE" = "g" ] || [ "$C_CHOICE" = "G" ]; then
                rm -f "$LOC_COUNTRIES_TMP"
                select_server_group
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                load_config
                [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
                _c_need_reload=1
                _c_page=1
                continue
            fi
            if [ "$C_CHOICE" = "b" ] || [ "$C_CHOICE" = "B" ]; then
                rm -f "$LOC_COUNTRIES_TMP"
                select_gate_select_mode
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                load_config
                [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
                _c_need_reload=1
                continue
            fi
            if [ "$C_CHOICE" = "00" ]; then
                rm -f "$LOC_COUNTRIES_TMP"
                export WGOPILOT_DEPTH="$prev_depth"
                return 99
            fi
            if [ "$C_CHOICE" = "0" ] || [ "$C_CHOICE" = "q" ] || [ "$C_CHOICE" = "Q" ]; then
                rm -f "$LOC_COUNTRIES_TMP"
                export WGOPILOT_DEPTH="$prev_depth"
                return 1
            fi
            case "$C_CHOICE" in
                [a-zA-Z])
                    local _jmp_ch2
                    _jmp_ch2=$(printf '%s' "$C_CHOICE" | tr 'A-Z' 'a-z')
                    local _jmp_ln2
                    _jmp_ln2=$(awk -v ch="$_jmp_ch2" 'tolower(substr($0, 1, 1)) == ch { print NR; exit }' "$LOC_COUNTRIES_TMP" 2>/dev/null)
                    if [ -n "$_jmp_ln2" ]; then
                        _c_page=$(( (_jmp_ln2 - 1) / _c_per_page + 1 ))
                    else
                        echo "ℹ️ No country starts with '$(printf '%s' "$_jmp_ch2" | tr 'a-z' 'A-Z')'."
                        sleep 1
                    fi
                    continue
                    ;;
            esac

            if echo "$C_CHOICE" | grep -qE '^[0-9]+$'; then
                local line_match=$(sed -n "${C_CHOICE}p" "$LOC_COUNTRIES_TMP")
                selected_code=$(echo "$line_match" | sed -n 's/.*\[\(.*\)\].*/\1/p')
                selected_name=$(echo "$line_match" | sed -n 's/\(.*\) \[.*/\1/p')
                if [ -z "$selected_code" ]; then
                    echo "❌ Invalid choice."
                    sleep 1
                    continue
                fi
            else
                if [ -s "$LOC_COUNTRIES_TMP" ]; then
                    local _c_hit=""
                    _c_hit=$(awk -v q="$C_CHOICE" 'BEGIN { ql=tolower(q); if (ql=="uk") ql="gb"; if (ql=="usa") ql="us" }
                        {
                            l=tolower($0)
                            if (index(l, "[" ql "]") > 0 || index(l, ql) == 1) { print $0; exit }
                        }' "$LOC_COUNTRIES_TMP" 2>/dev/null)
                    if [ -n "$_c_hit" ]; then
                        selected_code=$(printf '%s\n' "$_c_hit" | sed -n 's/.*\[\(.*\)\].*/\1/p')
                        selected_name=$(printf '%s\n' "$_c_hit" | sed -n 's/\(.*\) \[.*/\1/p')
                    else
                        echo "❌ Unknown country: $(printf '%s' "$C_CHOICE" | cut -c1-16)"
                        sleep 1
                        continue
                    fi
                else
                    selected_code="$C_CHOICE"
                    selected_name="$C_CHOICE"
                fi
            fi

            rm -f "$LOC_COUNTRIES_TMP"
            _c_need_reload=1
        fi

        [ -z "$selected_code" ] && continue

        # --- City Menu Loop for Chosen Country ---
        local _city_page=1
        local _city_per_page=15
        local _city_need_reload=1
        local country_tag=""
        local _has_act_city=0
        while true; do
            _loc_resolve_active
            if [ "$_city_need_reload" -eq 1 ] || [ ! -s "$LOC_CITIES_TMP" ] || [ ! -s "$LOC_CITIES_RAW_TMP" ]; then
                clear_screen
                local resolve_out
                resolve_out=$(PROVIDER="$PROVIDER" sh "$LOOKUP_HELPER" "$selected_code" 2>&1)
                if [ -z "$resolve_out" ] || ! echo "$resolve_out" | grep -q '^COUNTRY='; then
                    local err_line=$(echo "$resolve_out" | grep -iE '^ERROR:' | head -n1)
                    display_error_banner "City Resolution Failed" \
                        "${err_line:-Failed to resolve cities for '$selected_code'}" \
                        "Verify the country code '$selected_code' is valid." \
                        "Rebuild cache via $(nav_hint cache) to refresh provider data."
                    if confirm_prompt "Rebuild location cache now?" "y"; then
                        [ -f "${HELPERS_DIR}/build_cache.sh" ] && sh "${HELPERS_DIR}/build_cache.sh" "$PROVIDER"
                        continue
                    fi
                    pause
                    break
                fi

                country_tag=$(echo "$resolve_out" | grep '^COUNTRY=' | head -n1 | cut -d'=' -f2-)
                local cities=$(echo "$resolve_out" | grep '^CITIES=' | head -n1 | cut -d'=' -f2-)

                if [ -z "$cities" ]; then
                    echo ""
                    echo "⚠️ No cities found for ${selected_name:-$selected_code}"
                    echo "   in the current server group."
                    echo "   Change group or rebuild cache."
                    pause
                    break
                fi

                # Single-pass BusyBox awk: loads airports.txt once, sorts A-Z, formats US/CA states (~50x faster than 450 shell forks)
                : > "$LOC_CITIES_TMP"
                : > "$LOC_CITIES_RAW_TMP"
                _has_act_city=0
                local _ct_lc _ct_up
                _ct_lc=$(printf '%s' "$country_tag" | tr 'A-Z' 'a-z')
                _ct_up=$(printf '%s' "$country_tag" | tr 'a-z' 'A-Z')
                printf '%s\n' "$cities" | tr ' ' '\n' | awk 'NF' | sort -f -u | awk \
                    -v ap_f="${AIRPORTS_FILE:-}" \
                    -v cc_lc="$_ct_lc" \
                    -v cc_up="$_ct_up" \
                    -v act_c="$_act_city" \
                    -v act_cc="$_act_cc" \
                    -v raw_out="$LOC_CITIES_RAW_TMP" \
                    -v disp_out="$LOC_CITIES_TMP" '
                BEGIN {
                    if (ap_f != "") {
                        while ((getline ln < ap_f) > 0) {
                            gsub(/\r/, "", ln)
                            sep = index(ln, "=")
                            if (sep > 1) {
                                k = tolower(substr(ln, 1, sep - 1))
                                v = tolower(substr(ln, sep + 1))
                                gsub(/[ \t]/, "", v)
                                if (ap[k] == "" && v != "") ap[k] = v
                            }
                        }
                        close(ap_f)
                    }
                    if (cc_lc == "us") {
                        st["charlotte"]="NC"; st["raleigh"]="NC"; st["atlanta"]="GA"
                        st["miami"]="FL"; st["tampa"]="FL"; st["orlando"]="FL"; st["jacksonville"]="FL"
                        st["dallas"]="TX"; st["houston"]="TX"; st["austin"]="TX"; st["sanantonio"]="TX"; st["fortworth"]="TX"
                        st["ashburn"]="VA"; st["manassas"]="VA"; st["richmond"]="VA"; st["chicago"]="IL"
                        st["newyork"]="NY"; st["nyc"]="NY"; st["buffalo"]="NY"
                        st["losangeles"]="CA"; st["sanfrancisco"]="CA"; st["sanjose"]="CA"; st["sandiego"]="CA"; st["sacramento"]="CA"
                        st["seattle"]="WA"; st["spokane"]="WA"; st["denver"]="CO"; st["phoenix"]="AZ"
                        st["saltlakecity"]="UT"; st["lasvegas"]="NV"; st["reno"]="NV"
                        st["kansascity"]="MO"; st["stlouis"]="MO"; st["saintlouis"]="MO"; st["minneapolis"]="MN"
                        st["detroit"]="MI"; st["boston"]="MA"; st["philadelphia"]="PA"; st["pittsburgh"]="PA"
                        st["washington"]="DC"; st["dc"]="DC"; st["albuquerque"]="NM"; st["anchorage"]="AK"
                        st["honolulu"]="HI"; st["cheyenne"]="WY"; st["billings"]="MT"; st["boise"]="ID"
                        st["portland"]="OR"; st["neworleans"]="LA"; st["nashville"]="TN"; st["memphis"]="TN"
                        st["indianapolis"]="IN"; st["columbus"]="OH"; st["cleveland"]="OH"; st["cincinnati"]="OH"
                        st["louisville"]="KY"; st["omaha"]="NE"; st["desmoines"]="IA"; st["milwaukee"]="WI"
                        st["baltimore"]="MD"; st["newark"]="NJ"; st["secaucus"]="NJ"
                    } else if (cc_lc == "ca") {
                        st["toronto"]="ON"; st["ottawa"]="ON"; st["montreal"]="QC"; st["quebec"]="QC"
                        st["vancouver"]="BC"; st["calgary"]="AB"; st["edmonton"]="AB"
                    }
                }
                {
                    c = $1
                    if (c == "") next
                    print c > raw_out
                    c_lc = tolower(c)
                    code = ap[c_lc ":" cc_lc]
                    friendly = c
                    gsub(/-/, " ", friendly)
                    nw = split(friendly, w, " ")
                    out_s = ""
                    for (i = 1; i <= nw; i++) {
                        wt = toupper(substr(w[i], 1, 1)) tolower(substr(w[i], 2))
                        out_s = (i == 1) ? wt : (out_s " " wt)
                    }
                    cnorm = c_lc
                    gsub(/[ \-_]/, "", cnorm)
                    if (st[cnorm] != "") out_s = out_s ", " st[cnorm]
                    if (code != "") out_s = out_s " (" code ")"
                    if (act_c != "" && c_lc == act_c && (act_cc == "" || act_cc == cc_up)) {
                        out_s = out_s " ⭐"
                    }
                    print out_s > disp_out
                }
                END { close(raw_out); close(disp_out) }'
                grep -q ' ⭐$' "$LOC_CITIES_TMP" 2>/dev/null && _has_act_city=1
                _city_need_reload=0
            fi

            local _total_ct
            _total_ct=$(wc -l < "$LOC_CITIES_TMP" 2>/dev/null | tr -dc '0-9')
            _total_ct="${_total_ct:-0}"
            local _ct_pages=$(( (_total_ct + _city_per_page - 1) / _city_per_page ))
            [ "$_ct_pages" -lt 1 ] && _ct_pages=1
            [ "$_city_page" -lt 1 ] && _city_page=1
            [ "$_city_page" -gt "$_ct_pages" ] && _city_page="$_ct_pages"
            local _ct_start=$(( (_city_page - 1) * _city_per_page + 1 ))
            local _ct_end=$(( _ct_start + _city_per_page - 1 ))

            clear_screen
            local city_grp_lbl=$(get_server_group_label "$SERVER_GROUP" "$PROVIDER")
            local city_gs_disp=$(get_gate_select_display | cut -d'|' -f1)
            local _c_hdr="CITIES: ${selected_name:-$selected_code} [${country_tag:-$selected_code}]"
            if [ "$_ct_pages" -gt 1 ]; then
                _c_hdr="${_c_hdr} (${_city_page}/${_ct_pages})"
            fi
            hr
            printf "   🌍 %s\n" "$(printf '%s' "$_c_hdr" | cut -c1-35)"
            echo " Provider  : $(title_case "${PROVIDER:-nordvpn}" | cut -c1-28)"
            echo " Group Type: ${city_grp_lbl}"
            hr

            local tw=$(get_term_width)
            if [ "$tw" -lt 55 ]; then
                awk -v s="$_ct_start" -v e="$_ct_end" '
                NR >= s && NR <= e {
                    disp = $0
                    gut = "  "
                    if (substr(disp, length(disp) - 1) == " ⭐" || index(disp, " ⭐") > 0) {
                        sub(/ ⭐$/, "", disp)
                        gut = "⭐"
                    }
                    pref_len = (NR >= 100) ? 7 : 6
                    max_w = 42 - pref_len
                    if (length(disp) > max_w) {
                        if (match(disp, / \([a-z0-9]+\)$/)) {
                            suf = substr(disp, RSTART)
                            nm = substr(disp, 1, RSTART - 1)
                            nm_max = max_w - length(suf) - 1
                            if (nm_max < 1) nm_max = 1
                            nm_cut = substr(nm, 1, nm_max)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…" suf
                        } else {
                            nm_cut = substr(disp, 1, max_w - 1)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…"
                        }
                    }
                    printf "%s%2d) %s\n", gut, NR, disp
                }' "$LOC_CITIES_TMP"
            else
                local _ccw=$(( (tw - 14) / 2 ))
                [ "$_ccw" -lt 24 ] && _ccw=24
                [ "$_ccw" -gt 36 ] && _ccw=36
                awk -v cw="$_ccw" -v s="$_ct_start" -v e="$_ct_end" '
                NR >= s && NR <= e {
                    shown++
                    disp = $0
                    gut = "  "
                    if (index(disp, " ⭐") > 0) {
                        sub(/ ⭐$/, "", disp)
                        gut = "⭐"
                    }
                    max_w = cw
                    if (length(disp) > max_w) {
                        if (match(disp, / \([a-z0-9]+\)$/)) {
                            suf = substr(disp, RSTART)
                            nm = substr(disp, 1, RSTART - 1)
                            nm_max = max_w - length(suf) - 1
                            if (nm_max < 1) nm_max = 1
                            nm_cut = substr(nm, 1, nm_max)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…" suf
                        } else {
                            nm_cut = substr(disp, 1, max_w - 1)
                            sub(/ +$/, "", nm_cut)
                            disp = nm_cut "…"
                        }
                    }
                    pad = cw - length(disp)
                    if (pad < 0) pad = 0
                    sp = ""
                    for (pi = 0; pi < pad; pi++) sp = sp " "
                    printf "%s%2d) %s%s %s", gut, NR, disp, sp, (shown%2==0?ORS:"")
                } END { if (shown%2!=0) print "" }' "$LOC_CITIES_TMP"
            fi
            [ "$_has_act_city" -eq 1 ] && echo "  ⭐ = Active"
            hr
            if [ "$_ct_pages" -gt 1 ]; then
                echo "  [#] Pick  [n/p] Page  [/a] Jump"
            fi
            echo "  Tip: Type 3-letter airport (e.g. clt)"
            echo "  G) 🔄 Server Group (${city_grp_lbl})"
            echo "  B) 🎯 Gate Mode (${city_gs_disp})"
            echo_related_hint
            echo "  0) $(get_menu_exit_label)"
            echo " 00) 🚪 Main Cockpit"
            hr
            if [ "$_ct_pages" -gt 1 ]; then
                printf "Opt [1-N,n/p,/a,clt,G/B,0/00,?]: "
            else
                printf "Opt [0/q, 1-N/clt, G/B, J, 00, ?]: "
            fi
            if ! read_choice CITY_CHOICE; then
                rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
                export WGOPILOT_DEPTH="$prev_depth"
                return 1
            fi

            [ -z "$CITY_CHOICE" ] && continue
            case "$CITY_CHOICE" in
                n|N|">"|"+")
                    [ "$_city_page" -lt "$_ct_pages" ] && _city_page=$((_city_page + 1))
                    continue
                    ;;
                p|P|"<"|"-")
                    [ "$_city_page" -gt 1 ] && _city_page=$((_city_page - 1))
                    continue
                    ;;
                /[a-zA-Z])
                    local _ct_jmp_ch
                    _ct_jmp_ch=$(printf '%s' "${CITY_CHOICE#/}" | tr 'A-Z' 'a-z')
                    local _ct_jmp_ln
                    _ct_jmp_ln=$(awk -v ch="$_ct_jmp_ch" 'tolower(substr($0, 1, 1)) == ch { print NR; exit }' "$LOC_CITIES_TMP" 2>/dev/null)
                    if [ -n "$_ct_jmp_ln" ]; then
                        _city_page=$(( (_ct_jmp_ln - 1) / _city_per_page + 1 ))
                    else
                        echo "ℹ️ No city starts with '$(printf '%s' "$_ct_jmp_ch" | tr 'a-z' 'A-Z')'."
                        sleep 1
                    fi
                    continue
                    ;;
                \?|help|h|[hH])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "locations"
                    continue
                    ;;
                [jJ])
                    related_tools_menu servers "Destination Gates"
                    [ $? -eq 99 ] && { rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"; export WGOPILOT_DEPTH="$prev_depth"; return 99; }
                    _city_need_reload=1
                    continue
                    ;;
            esac
            if [ "$CITY_CHOICE" = "g" ] || [ "$CITY_CHOICE" = "G" ]; then
                select_server_group
                if [ $? -eq 99 ]; then
                    rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
                    export WGOPILOT_DEPTH="$prev_depth"
                    return 99
                fi
                load_config
                [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
                _city_need_reload=1
                _city_page=1
                continue
            fi
            if [ "$CITY_CHOICE" = "b" ] || [ "$CITY_CHOICE" = "B" ]; then
                select_gate_select_mode
                if [ $? -eq 99 ]; then
                    rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
                    export WGOPILOT_DEPTH="$prev_depth"
                    return 99
                fi
                load_config
                [ -n "$_LP_REQ_PROV" ] && PROVIDER="$_LP_REQ_PROV"
                continue
            fi
            if [ "$CITY_CHOICE" = "00" ]; then
                rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
                export WGOPILOT_DEPTH="$prev_depth"
                return 99
            fi
            if [ "$CITY_CHOICE" = "0" ] || [ "$CITY_CHOICE" = "q" ] || [ "$CITY_CHOICE" = "Q" ]; then
                rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
                break  # Return to country loop
            fi

            local chosen_city=""
            if echo "$CITY_CHOICE" | grep -qE '^[0-9]+$'; then
                chosen_city=$(sed -n "${CITY_CHOICE}p" "$LOC_CITIES_RAW_TMP")
                if [ -z "$chosen_city" ]; then
                    echo "❌ Invalid choice."
                    sleep 1
                    continue
                fi
            else
                local code_lower=$(echo "$CITY_CHOICE" | tr -d '\r ' | tr 'A-Z' 'a-z')
                local matched_from_code=""
                if [ -f "$AIRPORTS_FILE" ]; then
                    matched_from_code=$(grep -i ":${country_tag}=${code_lower}$" "$AIRPORTS_FILE" 2>/dev/null | cut -d':' -f1 | head -n1)
                fi
                if [ -n "$matched_from_code" ]; then
                    chosen_city="$matched_from_code"
                else
                    local matched_name=$(grep -i "^${code_lower}$" "$LOC_CITIES_RAW_TMP" 2>/dev/null | head -n1)
                    if [ -n "$matched_name" ]; then
                        chosen_city="$matched_name"
                    elif [ -s "$LOC_CITIES_RAW_TMP" ]; then
                        echo "❌ Unknown city/code: $(printf '%s' "$CITY_CHOICE" | cut -c1-16)"
                        sleep 1
                        continue
                    else
                        chosen_city="$CITY_CHOICE"
                    fi
                fi
            fi

            rm -f "$LOC_CITIES_TMP" "$LOC_CITIES_RAW_TMP"
            _city_need_reload=1

            if [ -n "$chosen_city" ]; then
                SELECTED_CITY="$chosen_city"
                SELECTED_COUNTRY_CODE="${country_tag:-$selected_code}"
                SELECTED_COUNTRY_NAME="${selected_name:-$selected_code}"

                if [ "$mode" = "--connect" ] && command -v run_connection >/dev/null 2>&1; then
                    TARGET="${chosen_city}:${country_tag:-$selected_code}"
                    run_connection
                    local rc_status=$?
                    if [ $rc_status -eq 0 ]; then
                        export WGOPILOT_DEPTH="$prev_depth"
                        return 0
                    elif [ $rc_status -eq 99 ]; then
                        export WGOPILOT_DEPTH="$prev_depth"
                        return 99
                    else
                        TARGET=""
                        continue
                    fi
                fi
                export WGOPILOT_DEPTH="$prev_depth"
                return 0
            fi
        done
    done
}

case "$(basename "$0")" in
    location_picker.sh|*location_picker*)
        case "$1" in
            --connect)
                pick_location --connect "$2"
                exit $?
                ;;
            --pick)
                OUT_TARGET="${2:-/tmp/picked_location.$$.txt}"
                rm -f "$OUT_TARGET"
                pick_location --pick "$3"
                pk_stat=$?
                if [ $pk_stat -eq 0 ] && [ -n "$SELECTED_CITY" ]; then
                    echo "CITY=${SELECTED_CITY}" > "$OUT_TARGET"
                    echo "COUNTRY_CODE=${SELECTED_COUNTRY_CODE}" >> "$OUT_TARGET"
                    echo "COUNTRY_NAME=${SELECTED_COUNTRY_NAME}" >> "$OUT_TARGET"
                    exit 0
                elif [ $pk_stat -eq 99 ]; then
                    exit 99
                else
                    exit 1
                fi
                ;;
        esac
        ;;
esac
