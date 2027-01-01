#!/bin/sh
# ==============================================================================
# Helper: Live Server Selection Picker & Relay Browser Engine
# Displays real-time server load, city pool auto-failover gateway, multi-page
# pagination, and interactive server / relay connection & profile save flow.
# ==============================================================================

if [ -z "$HELPERS_DIR" ] || [ ! -f "${HELPERS_DIR}/common.sh" ]; then
    if [ -f "$(dirname "$0")/helpers/common.sh" ]; then
        HELPERS_DIR=$(cd "$(dirname "$0")/helpers" && pwd)
    else
        HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
    fi
fi
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

SERVERS_IDX_TMP="/tmp/vpn_servers_indexed.$$.txt"
SAVED_CONFS_TMP=""
trap 'rm -f "$SERVERS_IDX_TMP" "$SAVED_CONFS_TMP" 2>/dev/null' EXIT INT TERM HUP
server_selection_picker() {
    if ! is_provider_automated; then
        show_static_mode_advisory "Manual Server Selection"
        return 0
    fi
    local resolve_payload="$1"
    local picker_mode="$2" # optional: "--save-first"
    local city_name=$(echo "$resolve_payload" | grep '^CITY=' | cut -d'=' -f2-)
    local country_code=$(echo "$resolve_payload" | grep '^COUNTRY_CODE=' | cut -d'=' -f2-)
    local curr_prov="${PROVIDER:-$(get_config_value "PROVIDER" "nordvpn")}"
    [ -z "$curr_prov" ] && curr_prov="nordvpn"
    local prov_s_init=$(get_provider_script "$curr_prov")
    local def_port=""
    [ -f "$prov_s_init" ] && def_port=$(sh "$prov_s_init" get_default_port 2>/dev/null)
    def_port="${def_port:-51820}"
    local city_cc_arg="${city_name}${country_code:+:${country_code}}"

    local srv_data=$(echo "$resolve_payload" | sed -n '/SERVERS_BEGIN/,/SERVERS_END/p' | grep -v 'SERVERS_BEGIN' | grep -v 'SERVERS_END')
    if [ -z "$srv_data" ]; then
        echo "❌ No servers available for $city_name."
        pause
        return 1
    fi

    echo "$srv_data" > "$SERVERS_IDX_TMP"

    local total_servers=$(wc -l < "$SERVERS_IDX_TMP" | tr -d ' ')
    total_servers=${total_servers:-0}

    local prov_conf_dir="${CONFIG_DIR}/${curr_prov}"
    local saved_confs_idx="/tmp/vpn_saved_confs_${curr_prov}.$$.tmp"
    SAVED_CONFS_TMP="$saved_confs_idx"
    rm -f "$saved_confs_idx" 2>/dev/null
    if [ -d "$prov_conf_dir" ]; then
        find "$prov_conf_dir" -type f -name "*.conf" 2>/dev/null | while IFS= read -r scf; do
            [ -f "$scf" ] || continue
            local scf_b=$(basename "$scf" .conf)
            local scf_ep=$(parse_endpoint_host "$(parse_conf_value "$scf" "Endpoint")")
            echo "${scf_b}|${scf_ep}" >> "$saved_confs_idx"
        done
    fi

    is_saved_conf() {
        local check_h="$1"
        [ ! -s "$saved_confs_idx" ] && return 1
        [ -z "$check_h" ] && return 1
        local check_short=$(echo "$check_h" | cut -d'.' -f1)
        if grep -qiF "|${check_h}" "$saved_confs_idx" 2>/dev/null; then
            return 0
        elif grep -qi "^${check_short}|" "$saved_confs_idx" 2>/dev/null; then
            return 0
        elif [ -n "$city_name" ] && grep -qi "^${city_name}_pool|" "$saved_confs_idx" 2>/dev/null; then
            return 0
        fi
        return 1
    }

    # Clean single-server presentation (e.g. Surfshark or small pools)
    if [ "$total_servers" -eq 1 ]; then
        local single_line=$(head -n1 "$SERVERS_IDX_TMP")
        local s_host=$(echo "$single_line" | cut -d'|' -f1)
        local s_ip=$(echo "$single_line" | cut -d'|' -f2)
        local s_load=$(echo "$single_line" | cut -d'|' -f3)
        local s_pk=$(echo "$single_line" | cut -d'|' -f4)
        local s_ap=$(lookup_airport "$city_name" "$country_code")
        [ -z "$s_ap" ] && s_ap="custom"
        local s_folder=$(format_city_conf_folder "$city_name" "$country_code" "$s_ap")
        local curr_prov="${PROVIDER:-nordvpn}"
        local prov_label=$(title_case "$curr_prov")
        local cap_city=$(title_case "$city_name")

        while true; do
            clear_screen
            hr
            echo "    🌐  TUNNEL GATEWAY DETAILS 🌐     "
            if [ "$picker_mode" = "--save-first" ]; then
                echo "   💾 Select Server to Save .conf 💾 "
            else
                echo "   ⚡ Real-Time Live Server Discovery ⚡  "
            fi
            hr
            echo " Destination : ${cap_city}, ${country_code} (${s_ap})"
            echo " Server      : ${s_host}"
            echo " Load        : ${s_load}% (Optimal)"
            echo " Provider    : ${prov_label} (Active)"

            if [ "$picker_mode" = "--save-first" ]; then
                hd
                echo " Target Dir  : wg_config/${curr_prov}/${s_folder}/"
                hr
                if confirm_prompt "Save this config file?" "y"; then
                    local saved_file=$(save_wireguard_profile "$s_host" "$s_ip" "$s_pk" "$city_name" "$country_code" "$s_folder")
                    local rel_file=$(echo "$saved_file" | sed "s|.*wg_config/|wg_config/|; s|.*vpn_config/|wg_config/|")
                    echo ""
                    show_saved_config_banner "$rel_file"
                    if confirm_prompt "Connect to this server now?" "y"; then
                        rm -f "$SERVERS_IDX_TMP"
                        apply_endpoint_config "$s_host" "$def_port" "$s_pk" "$s_host" "" "" "" "" "${s_folder}/${s_host}" "$s_host" "${city_cc_arg:-$s_ap}" "$curr_prov"
                        return 0
                    else
                        echo "⏩ Saved for later. Returning..."
                        sleep 1
                        rm -f "$SERVERS_IDX_TMP"
                        return 0
                    fi
                else
                    echo "⏩ Save cancelled."
                    sleep 1
                    rm -f "$SERVERS_IDX_TMP"
                    return 0
                fi
            else
                hr
                echo "  1) ⚡ Connect Now (Live)"
                echo "  2) 💾 Save Config File (.conf)"
                echo "  W) 📌 Pin as Warm Standby"
                echo_related_hint
                echo "  0) $(get_menu_exit_label)"
                echo " 00) 🚪 Main Cockpit"
                hr
                printf "Option [0/q back, 1-2, W, J, 00, ?]: "
                local s1_choice=""
                if ! read_choice s1_choice; then
                    rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                    return 0
                fi
                s1_choice=$(echo "$s1_choice" | tr 'A-Z' 'a-z')
                case "$s1_choice" in
                    \?|help|h)
                        local doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "locations"
                        continue
                        ;;
                    [jJ])
                        related_tools_menu servers "Destination Gates"
                        [ $? -eq 99 ] && { rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"; return 99; }
                        continue
                        ;;
                    ""|1|c|connect|y)
                        rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                        apply_endpoint_config "$s_host" "$def_port" "$s_pk" "$s_host" "" "" "" "" "" "$s_host" "${city_cc_arg:-$s_ap}" "$curr_prov"
                        return 0
                        ;;
                    2|s|s1|save|a|add)
                        local saved_file=$(save_wireguard_profile "$s_host" "$s_ip" "$s_pk" "$city_name" "$country_code" "$s_folder")
                        local rel_file=$(echo "$saved_file" | sed "s|.*wg_config/|wg_config/|; s|.*vpn_config/|wg_config/|")
                        echo ""
                        show_saved_config_banner "$rel_file"
                        if confirm_prompt "Connect to this server now?" "y"; then
                            rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                            apply_endpoint_config "$s_host" "$def_port" "$s_pk" "$s_host" "" "" "" "" "${s_folder}/${s_host}" "$s_host" "${city_cc_arg:-$s_ap}" "$curr_prov"
                            return 0
                        fi
                        rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                        return 0
                        ;;
                    w|w1|pin|standby)
                        local picked_host="$s_host"
                        sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --pin "$picked_host" "$s_ip" "$s_pk"
                        pause "Press Enter to continue..."
                        continue
                        ;;
                    00)
                        rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                        return 99
                        ;;
                    0|q|back)
                        rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                        return 0
                        ;;
                    *)
                        echo "❌ Invalid choice: '${s1_choice}'"
                        sleep 1
                        continue
                        ;;
                esac
            fi
        done
    fi

    local page_size=25
    local total_pages=$(( (total_servers + page_size - 1) / page_size ))
    [ $total_pages -lt 1 ] && total_pages=1
    local current_page=1

    while true; do
        clear_screen
        local hdr_city=$(title_case "$city_name")
        local raw_title=""
        if [ "$total_pages" -le 1 ]; then
            raw_title="${hdr_city} Servers (${total_servers})"
        else
            raw_title="${hdr_city} (P${current_page}/${total_pages} • ${total_servers})"
        fi
        [ ${#raw_title} -gt 30 ] && raw_title=$(echo "$raw_title" | cut -c1-30)
        local pad=$(( (42 - 7 - ${#raw_title}) / 2 ))
        [ $pad -lt 0 ] && pad=0

        hr
        printf "%*s🌐  %s 🌐\n" $pad "" "$raw_title"
        load_config
        local srv_prov_lbl=$(title_case "$curr_prov" | cut -c1-27)
        local srv_grp_lbl=$(get_server_group_label "$SERVER_GROUP" "$curr_prov")
        echo " Provider    : ${srv_prov_lbl}"
        echo " Group Type  : ${srv_grp_lbl}"
        if [ "$picker_mode" = "--save-first" ]; then
            echo "   💾 Select Server to Save .conf 💾 "
        else
            echo "   ⚡ Real-Time Live Server Discovery ⚡  "
        fi
        hr

        local curr_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
        local curr_act_host=$(get_active_session_var "ACTIVE_HOSTNAME")

        local pool_host=""
        local pool_ip=""
        local pool_pk=""
        if provider_supports_pools "$curr_prov" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
            local prov_s=$(get_provider_script "$curr_prov")
            local p_out=$(sh "$prov_s" get_city_pool "$country_code" "$city_name" "$country_code" 2>/dev/null)
            pool_host=$(echo "$p_out" | grep '^HOSTNAME=' | cut -d'=' -f2-)
            pool_ip=$(echo "$p_out" | grep '^IP=' | cut -d'=' -f2-)
            pool_pk=$(echo "$p_out" | grep '^PUBKEY=' | cut -d'=' -f2-)
            if [ -z "$pool_host" ] && [ "$curr_prov" = "nordvpn" ]; then
                local cc_lower=$(echo "${country_code:-us}" | tr -d '\r ' | tr 'A-Z' 'a-z')
                local city_lower=$(echo "$city_name" | tr -d '\r ' | tr 'A-Z' 'a-z')
                pool_host="${city_lower}.${cc_lower}.wg.nordhold.net"
            fi
            if [ -z "$pool_pk" ]; then
                local first_line=$(head -n1 "$SERVERS_IDX_TMP")
                pool_ip=$(echo "$first_line" | cut -d'|' -f2)
                pool_pk=$(echo "$first_line" | cut -d'|' -f4)
            fi

            local pool_act_tag="  "
            if [ -n "$curr_act_host" ] && [ "$pool_host" = "$curr_act_host" ]; then
                pool_act_tag="⭐"
            elif [ -n "$curr_ep" ] && [ "$pool_host" = "$curr_ep" ]; then
                pool_act_tag="⭐"
            fi
            local pool_save_tag=""
            if is_saved_conf "$pool_host"; then
                pool_save_tag=" 💾"
            fi
            echo "${pool_act_tag}01) 🌐 Pool Gateway${pool_save_tag} (Auto)"
            hd
        fi

        local start_idx=$(( (current_page - 1) * page_size + 1 ))
        local end_idx=$(( current_page * page_size ))
        [ $end_idx -gt $total_servers ] && end_idx=$total_servers

        local idx=1
        while IFS='|' read -r s_host s_ip s_load s_pk; do
            [ -z "$s_host" ] && continue
            if [ $idx -ge $start_idx ] && [ $idx -le $end_idx ]; then
                local act_tag="  "
                if [ -n "$curr_ep" ] && [ "$s_ip" = "$curr_ep" ]; then
                    act_tag="⭐"
                elif [ -n "$curr_act_host" ] && [ "$s_host" = "$curr_act_host" ]; then
                    act_tag="⭐"
                fi
                local s_save_tag=""
                if is_saved_conf "$s_host"; then
                    s_save_tag=" 💾"
                fi
                local disp_host="$s_host"
                [ ${#disp_host} -gt 20 ] && disp_host=$(echo "$disp_host" | cut -c1-20)
                printf "%s%2d) %-20s [%2d%%]%s\n" "$act_tag" "$idx" "$disp_host" "$s_load" "$s_save_tag"
            fi
            idx=$((idx + 1))
            [ $idx -gt $end_idx ] && break
        done < "$SERVERS_IDX_TMP"

        if [ "$total_servers" -gt 5 ]; then
            hd
            echo "  🏆 TOP 5 RECOMMENDED (Lowest Load)"
            hd

            local rec_letters="A B C D E"
            local r_idx=1
            for letter in $rec_letters; do
                local rec_line=$(sed -n "${r_idx}p" "$SERVERS_IDX_TMP")
                if [ -n "$rec_line" ]; then
                    local r_host=$(echo "$rec_line" | cut -d'|' -f1)
                    local r_load=$(echo "$rec_line" | cut -d'|' -f3)
                    local r_ip=$(echo "$rec_line" | cut -d'|' -f2)
                    local r_act_tag="  "
                    if [ -n "$curr_ep" ] && [ "$r_ip" = "$curr_ep" ]; then
                        r_act_tag="⭐"
                    elif [ -n "$curr_act_host" ] && [ "$r_host" = "$curr_act_host" ]; then
                        r_act_tag="⭐"
                    fi
                    local r_save_tag=""
                    if is_saved_conf "$r_host"; then
                        r_save_tag=" 💾"
                    fi
                    local r_disp="$r_host"
                    [ ${#r_disp} -gt 20 ] && r_disp=$(echo "$r_disp" | cut -c1-20)
                    printf "%s %s) %-20s [%2d%%]%s\n" "$r_act_tag" "$letter" "$r_disp" "$r_load" "$r_save_tag"
                fi
                r_idx=$((r_idx + 1))
            done
        fi

        hd
        echo "  💾 = Saved .conf   ⭐ = Active"

        hr
        if [ "$total_pages" -gt 1 ]; then
            if [ $current_page -eq 1 ]; then
                echo "  N) ⏩ Next Page (Page 2/${total_pages})"
            elif [ $current_page -eq $total_pages ]; then
                echo "  N) ⏩ Next (Page 1)    P) ⏪ Prev Page"
            else
                echo "  N) ⏩ Next Page        P) ⏪ Prev Page"
            fi
        fi
        echo "  S<n>) 💾 Save Server <n> as .conf"
        echo "  W<n>) 📌 Pin as Warm Standby"
        echo "  G) 🔄 Server Group (${srv_grp_lbl})"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr

        if [ "$total_pages" -gt 1 ]; then
            if [ "$picker_mode" = "--save-first" ]; then
                printf 'Opt [0/q, 01/A-E/%s-%s, J, 00, ?]: ' "$start_idx" "$end_idx"
            else
                printf 'Opt [0/q, 01/A-E/%s-%s, N/P, J,00,?]: ' "$start_idx" "$end_idx"
            fi
        elif [ "$total_servers" -gt 5 ]; then
            printf 'Opt [0/q, 01/A-E/1-%s, J, 00, ?]: ' "$total_servers"
        else
            if [ "$picker_mode" = "--save-first" ]; then
                printf 'Opt [0/q, 01/1-%s, J, 00, ?]: ' "$total_servers"
            else
                printf 'Opt [0/q, 01/1-%s, J, 00, ?]: ' "$total_servers"
            fi
        fi

        if ! read_choice SRV_CHOICE; then
            rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
            return 1
        fi

        [ -z "$SRV_CHOICE" ] && continue

        case "$SRV_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "locations"
                continue
                ;;
            [jJ])
                related_tools_menu servers "Destination Gates"
                [ $? -eq 99 ] && { rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"; return 99; }
                continue
                ;;
        esac

        if [ "$SRV_CHOICE" = "00" ]; then
            rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
            return 99
        fi

        if [ "$SRV_CHOICE" = "0" ] || [ "$SRV_CHOICE" = "q" ] || [ "$SRV_CHOICE" = "Q" ]; then
            rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
            return 1
        fi

        if [ "$SRV_CHOICE" = "g" ] || [ "$SRV_CHOICE" = "G" ]; then
            select_server_group
            if [ $? -eq 99 ]; then
                rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                return 99
            fi
            load_config
            local prov_s=$(get_provider_script "$curr_prov")
            local new_city_srvs=$(sh "$prov_s" get_servers "$country_code" "$city_name" "$SERVER_GROUP" 2>/dev/null)
            if [ -n "$new_city_srvs" ]; then
                echo "$new_city_srvs" > "$SERVERS_IDX_TMP"
                total_servers=$(wc -l < "$SERVERS_IDX_TMP" | tr -d ' ')
                total_pages=$(( (total_servers + page_size - 1) / page_size ))
                [ $total_pages -lt 1 ] && total_pages=1
                current_page=1
            else
                echo "⚠️ No servers found for '${city_name}'"
                echo "   in group '$SERVER_GROUP'."
                sleep 2
            fi
            continue
        fi

        # Pagination controls
        if [ "$total_pages" -gt 1 ]; then
            case "$SRV_CHOICE" in
                [nN])
                    if [ $current_page -lt $total_pages ]; then
                        current_page=$((current_page + 1))
                    else
                        current_page=1
                    fi
                    continue
                    ;;
                [pP])
                    if [ $current_page -gt 1 ]; then
                        current_page=$((current_page - 1))
                    else
                        current_page=$total_pages
                    fi
                    continue
                    ;;
            esac
        fi

        local do_save=0
        local do_pin=0
        if [ "$picker_mode" = "--save-first" ]; then
            do_save=1
        fi

        case "$SRV_CHOICE" in
            [wW]|[wW]\ *|[wW][0-9]|[wW][0-9][0-9]|[wW][0-9][0-9][0-9]|[wW][a-eA-E])
                do_pin=1
                SRV_CHOICE=$(printf '%s' "$SRV_CHOICE" | sed 's/^[wW][ ]*//')
                ;;
            [sS]|[sS]\ *|[sS][0-9]|[sS][0-9][0-9]|[sS][0-9][0-9][0-9]|[sS][a-eA-E])
                do_save=1
                SRV_CHOICE=$(printf '%s' "$SRV_CHOICE" | sed 's/^[sS][ ]*//')
                ;;
            add|ADD|add\ *|ADD\ *)
                do_save=1
                SRV_CHOICE=$(printf '%s' "$SRV_CHOICE" | sed 's/^[aA][dD][dD][ ]*//')
                ;;
            *)
                if echo "$SRV_CHOICE" | grep -qE '^[aA][ ]+[0-9a-eA-E]+$'; then
                    do_save=1
                    SRV_CHOICE=$(printf '%s' "$SRV_CHOICE" | sed 's/^[aA][ ]*//')
                fi
                ;;
        esac

        if [ "$do_pin" -eq 1 ] && [ -z "$SRV_CHOICE" ]; then
            printf "Server # or A-E to pin as Standby: "
            if ! read_choice SRV_CHOICE; then
                rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                return 1
            fi
            [ -z "$SRV_CHOICE" ] && continue
        fi
        if [ "$do_save" -eq 1 ] && [ -z "$SRV_CHOICE" ] && [ "$picker_mode" != "--save-first" ]; then
            printf "Server # or A-E to save as .conf: "
            if ! read_choice SRV_CHOICE; then
                rm -f "$SERVERS_IDX_TMP" "$saved_confs_idx"
                return 1
            fi
            [ -z "$SRV_CHOICE" ] && continue
        fi

        # Pool Gateway Selection (01, pool, or Enter when pool is available)
        if [ -n "$pool_host" ] && { [ -z "$SRV_CHOICE" ] || [ "$SRV_CHOICE" = "01" ] || [ "$SRV_CHOICE" = "pool" ]; }; then
            if [ "$do_pin" -eq 1 ]; then
                local picked_host="$pool_host"
                sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --pin "$picked_host" "${pool_ip:-$pool_host}" "$pool_pk"
                pause "Press Enter to continue..."
                continue
            fi
            rm -f "$SERVERS_IDX_TMP"
            if [ "$do_save" -eq 1 ]; then
                local def_ap=$(lookup_airport "$city_name" "$country_code")
                local def_folder=$(format_city_conf_folder "$city_name" "$country_code" "$def_ap")
                local target_folder=$(prompt_save_folder "$def_folder")
                local saved_file=$(save_wireguard_profile "$pool_host" "${pool_ip:-$pool_host}" "$pool_pk" "$city_name" "$country_code" "$target_folder")
                local rel_file=$(echo "$saved_file" | sed "s|.*wg_config/|wg_config/|; s|.*vpn_config/|wg_config/|")
                echo ""
                show_saved_config_banner "$rel_file"
                if ! confirm_prompt "Connect to this pool now?" "y"; then
                    echo "⏩ Saved for later. Returning..."
                    sleep 1
                    return 0
                fi
            fi

            local is_currently_active=0
            if [ -n "$curr_act_host" ] && [ "$pool_host" = "$curr_act_host" ]; then
                is_currently_active=1
            elif [ -n "$curr_ep" ] && [ "$pool_host" = "$curr_ep" ]; then
                is_currently_active=1
            fi

            if [ "$is_currently_active" -eq 1 ]; then
                echo ""
                echo "ℹ️  Already connected to this pool:"
                echo "   ${pool_host}"
                if ! confirm_prompt "Re-handshake / bounce this pool?" "n"; then
                    echo "⏩ Keeping current connection..."
                    sleep 1
                    return 0
                fi
            fi

            local s_ap=$(lookup_airport "$city_name" "$country_code")
            [ -z "$s_ap" ] && s_ap="custom"
            local s_folder=$(format_city_conf_folder "$city_name" "$country_code" "$s_ap")
            local conf_prof=""
            [ "$do_save" -eq 1 ] && conf_prof="${target_folder:-$s_folder}/${city_name}_pool"
            apply_endpoint_config "${pool_ip:-$pool_host}" "$def_port" "$pool_pk" "${city_name} Pool" "" "" "" "" "$conf_prof" "$pool_host" "${city_cc_arg:-$s_ap}" "$curr_prov"
            return 0
        fi

        local chosen_line=""
        case "$SRV_CHOICE" in
            [aA]) chosen_line=$(sed -n "1p" "$SERVERS_IDX_TMP") ;;
            [bB]) chosen_line=$(sed -n "2p" "$SERVERS_IDX_TMP") ;;
            [cC]) chosen_line=$(sed -n "3p" "$SERVERS_IDX_TMP") ;;
            [dD]) chosen_line=$(sed -n "4p" "$SERVERS_IDX_TMP") ;;
            [eE]) chosen_line=$(sed -n "5p" "$SERVERS_IDX_TMP") ;;
            *)
                if echo "$SRV_CHOICE" | grep -qE '^[0-9]+$'; then
                    chosen_line=$(sed -n "${SRV_CHOICE}p" "$SERVERS_IDX_TMP")
                else
                    chosen_line=$(grep -i "^${SRV_CHOICE}|" "$SERVERS_IDX_TMP" | head -n1)
                fi
                ;;
        esac

        if [ -n "$chosen_line" ]; then
            local c_host=$(echo "$chosen_line" | cut -d'|' -f1)
            local c_ip=$(echo "$chosen_line" | cut -d'|' -f2)
            local c_pk=$(echo "$chosen_line" | cut -d'|' -f4)
            local final_t="${c_ip:-$c_host}"
            local picked_host="$c_host"

            if [ "$do_pin" -eq 1 ]; then
                sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --pin "$picked_host" "$c_ip" "$c_pk"
                pause "Press Enter to continue..."
                continue
            fi
            rm -f "$SERVERS_IDX_TMP"

            if [ "$do_save" -eq 1 ]; then
                local def_ap=$(lookup_airport "$city_name" "$country_code")
                local def_folder=$(format_city_conf_folder "$city_name" "$country_code" "$def_ap")
                local target_folder=$(prompt_save_folder "$def_folder")
                local saved_file=$(save_wireguard_profile "$c_host" "$c_ip" "$c_pk" "$city_name" "$country_code" "$target_folder")
                local rel_file=$(echo "$saved_file" | sed "s|.*wg_config/|wg_config/|; s|.*vpn_config/|wg_config/|")
                echo ""
                show_saved_config_banner "$rel_file"
                if ! confirm_prompt "Connect to this server now?" "y"; then
                    echo "⏩ Saved for later. Returning..."
                    sleep 1
                    return 0
                fi
            fi

            local is_currently_active=0
            if [ -n "$curr_ep" ] && [ "$c_ip" = "$curr_ep" ]; then
                is_currently_active=1
            elif [ -n "$curr_act_host" ] && [ "$c_host" = "$curr_act_host" ]; then
                is_currently_active=1
            fi

            local active_pk=$(uci -q get network.${INTERFACE}.public_key)
            local diff=$(get_handshake_age "$active_pk" "${INTERFACE}")
            local hs_limit
            hs_limit=$(get_handshake_timeout 2>/dev/null)
            hs_limit=${hs_limit:-180}
            local is_healthy=0
            if [ -n "$diff" ] && [ "$diff" -ge 0 ] && [ "$diff" -le "$hs_limit" ]; then
                is_healthy=1
            fi

            if [ $is_currently_active -eq 1 ] && [ $is_healthy -eq 1 ]; then
                echo ""
                hr
                echo "        ℹ️  SERVER ALREADY ACTIVE         "
                hr
                echo " You are already connected to:"
                echo "   ${c_host:-$c_ip}"
                echo " Handshake active (${diff}s ago)."
                hr
                if ! confirm_prompt "Force a fresh reconnect anyway?" "n"; then
                    echo "⏩ Reconnect skipped. Returning..."
                    sleep 1
                    return 0
                fi
            fi

            local s_ap=$(lookup_airport "$city_name" "$country_code")
            [ -z "$s_ap" ] && s_ap="custom"
            local s_folder=$(format_city_conf_folder "$city_name" "$country_code" "$s_ap")
            local conf_prof=""
            [ "$do_save" -eq 1 ] && conf_prof="${target_folder:-$s_folder}/${c_host}"
            apply_endpoint_config "$final_t" "${c_port:-$def_port}" "$c_pk" "${c_host:-$final_t}" "" "" "" "" "$conf_prof" "${c_host:-$final_t}" "${city_cc_arg:-$s_ap}" "$curr_prov"
            return 0
        fi

        local _rng="${start_idx}-${end_idx}"
        echo "❌ Invalid ($_rng, A-E, 0/q)."
        sleep 1
    done
}
case "$(basename "$0")" in
    server_picker.sh|*server_picker*)
        server_selection_picker "$@"
        exit $?
        ;;
esac