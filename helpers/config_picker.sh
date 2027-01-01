#!/bin/sh
# ==============================================================================
# Helper: WGOPilot Tunnel Profile (.conf) & Server Manager (wg_config)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

INDEX_FILE="/tmp/vpn_config_index.$$.txt"
DIRS_IDX_TMP="/tmp/vpn_dirs_idx.$$.txt"
PROVS_IDX_TMP="/tmp/vpn_provs_idx.$$.txt"
STATIC_CONFS_IDX_TMP="/tmp/static_confs_idx.$$.tmp"
STATIC_STANDBY_IDX_TMP="/tmp/static_standby_idx.$$.tmp"
PICKED_LOC_TMP="/tmp/picked_location.$$.txt"
cleanup_config_tmp() {
    rm -f "$INDEX_FILE" "$DIRS_IDX_TMP" "$PROVS_IDX_TMP" \
          /tmp/static_sb_pick.tmp /tmp/static_pool_add.tmp /tmp/static_pool_del.tmp \
          "$STATIC_CONFS_IDX_TMP" "$STATIC_STANDBY_IDX_TMP" "$PICKED_LOC_TMP" \
          "/tmp/wgp_cand.$$.conf" \
          "/tmp/wgp_conf_pre.$$.bak" "/tmp/wgp_edit.$$.tmp" "/tmp/wgp_edit_orig.$$.tmp" 2>/dev/null
}
trap cleanup_config_tmp EXIT INT TERM HUP

PROVIDER_SCRIPT=$(get_provider_script)

# Ensure wg_config directory exists
mkdir -p "$CONFIG_DIR"

# UTF-8-safe visible-column truncation (emojis=2 cols, ZWJ/VS16=0, BMP/ASCII=1).
# Never slices inside a multi-byte UTF-8 sequence.
_cp_trunc_vis() {
    local _txt="$1"
    local _max="${2:-42}"
    printf '%s' "$_txt" | LC_ALL=C awk -v max_w="$_max" '
    BEGIN {
        for (i = 0; i < 256; i++) ord[sprintf("%c", i)] = i
    }
    {
        s = $0
        n = length(s)
        pos = 1
        cnt = 0
        total_w = 0
        while (pos <= n) {
            b1 = ord[substr(s, pos, 1)]
            clen = 1
            cw = 1
            if (b1 >= 240 && b1 <= 247 && pos + 3 <= n) {
                clen = 4
                cw = 2
            } else if (b1 >= 224 && b1 <= 239 && pos + 2 <= n) {
                clen = 3
                b2 = ord[substr(s, pos + 1, 1)]
                b3 = ord[substr(s, pos + 2, 1)]
                if ((b1 == 239 && b2 == 184 && b3 == 143) || (b1 == 226 && b2 == 128 && b3 == 141)) {
                    cw = 0
                } else if (b1 == 226 && b2 == 154 && (b3 == 160 || b3 == 161)) {
                    cw = 2
                } else {
                    cw = 1
                }
            } else if (b1 >= 192 && b1 <= 223 && pos + 1 <= n) {
                clen = 2
                cw = 1
            } else if (b1 < 32) {
                cw = 0
            }
            cnt++
            tok[cnt] = substr(s, pos, clen)
            tw[cnt] = cw
            total_w += cw
            pos += clen
        }
        if (total_w <= max_w) {
            print s
            next
        }
        limit = max_w - 1
        if (limit < 0) limit = 0
        out_w = 0
        k = 0
        while (k < cnt && out_w + tw[k + 1] <= limit) {
            k++
            out_w += tw[k]
        }
        while (k > 1 && tok[k] ~ /^[ (\/-]$/) {
            k--
        }
        out = ""
        for (j = 1; j <= k; j++) out = out tok[j]
        print out "\342\200\246"
    }'
}

resolve_folder_label() {
    local folder="$1"
    case "$folder" in
        pools|pool) echo "City Pools" ; return ;;
        custom|custom/outbound_vpn|outbound_vpn) echo "Custom Servers" ; return ;;
        standby) echo "Failover Pool" ; return ;;
    esac

    # Canonical <cc>_<city>_<airport> folders (e.g. au_melbourne_mel) -> format as "Melbourne (AU • MEL)"
    local leaf_f=$(basename "$folder")
    if echo "$leaf_f" | grep -qE '^[a-z]{2}_[a-z0-9_]+_[a-z0-9]{3}$'; then
        local f_cc=$(echo "$leaf_f" | cut -d'_' -f1 | tr 'a-z' 'A-Z')
        local f_iata=$(echo "$leaf_f" | awk -F'_' '{print $NF}' | tr 'a-z' 'A-Z')
        local f_city_raw=$(echo "$leaf_f" | sed 's/^[a-z]\{2\}_//; s/_[a-z0-9]\{3\}$//' | tr '_' ' ')
        local f_city=$(title_case "$f_city_raw")
        echo "${f_city} (${f_cc} • ${f_iata})"
        return
    fi

    # Check aliases.txt
    if [ -f "$ALIAS_FILE" ]; then
        local a_city=$(grep -i "^${folder}=" "$ALIAS_FILE" 2>/dev/null | cut -d'=' -f2 | cut -d':' -f1 | head -n1)
        if [ -n "$a_city" ]; then
            title_case "$a_city"
            return
        fi
    fi

    # Check airports.txt
    if [ -f "$AIRPORTS_FILE" ]; then
        local ap_city=$(grep -i "=${folder}$" "$AIRPORTS_FILE" 2>/dev/null | cut -d':' -f1 | head -n1)
        if [ -z "$ap_city" ]; then
            ap_city=$(grep -i "^${folder}:" "$AIRPORTS_FILE" 2>/dev/null | cut -d':' -f1 | head -n1)
        fi
        if [ -n "$ap_city" ]; then
            title_case "$ap_city"
            return
        fi
    fi

    echo ""
}

# Resolve automated provider ID from a config directory segment (handles legacy alias and excludes custom/static)
_resolve_provider_from_seg() {
    local seg
    seg=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
    [ "$seg" = "proton" ] && [ ! -f "${PROVIDERS_DIR}/proton.sh" ] && [ -f "${PROVIDERS_DIR}/protonvpn.sh" ] && seg="protonvpn"
    case "$seg" in
        ""|custom|manual|static) return 1 ;;
    esac
    if [ -f "${PROVIDERS_DIR}/${seg}.sh" ]; then
        echo "$seg"
        return 0
    fi
    return 1
}

# Verify and auto-pull updated server PublicKey if rotated in provider catalog
check_and_update_conf_pubkey() {
    local conf_file="$1"
    [ -f "$conf_file" ] || return 1

    local ep=$(parse_conf_value "$conf_file" "Endpoint")
    local cur_pk=$(parse_conf_value "$conf_file" "PublicKey")
    [ -z "$ep" ] || [ -z "$cur_pk" ] && return 0

    local srv_host=$(parse_endpoint_host "$ep")
    [ -z "$srv_host" ] && return 0

    # Determine provider from path
    local _rel_cf="$conf_file"
    case "$_rel_cf" in
        "${CONFIG_DIR}/"*) _rel_cf="${_rel_cf#${CONFIG_DIR}/}" ;;
        */wg_config/*)     _rel_cf="${_rel_cf#*/wg_config/}" ;;
        wg_config/*)       _rel_cf="${_rel_cf#wg_config/}" ;;
        *)                 _rel_cf="" ;;
    esac
    local _seg=""
    case "$_rel_cf" in
        */*) _seg="${_rel_cf%%/*}" ;;
    esac
    local prov=""
    prov=$(_resolve_provider_from_seg "$_seg") || return 0 # Custom / static profiles without API catalogs

    local p_script=$(get_provider_script "$prov")
    [ -f "$p_script" ] || return 0

    local fresh_pk=""
    if [ "$prov" = "nordvpn" ]; then
        case "$srv_host" in
            *.wg.nordhold.net)
                local _cp_city _cp_cc _pool_out
                _cp_city=$(printf '%s' "$srv_host" | cut -d'.' -f1 | tr 'A-Z' 'a-z')
                _cp_cc=$(printf '%s' "$srv_host" | cut -d'.' -f2 | tr 'A-Z' 'a-z')
                _pool_out=$(sh "$p_script" get_city_pool "$_cp_cc" "$_cp_city" "$_cp_cc" 2>/dev/null)
                fresh_pk=$(printf '%s\n' "$_pool_out" | grep '^PUBKEY=' | head -n1 | cut -d'=' -f2-)
                ;;
            *)
                if ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                    fresh_pk=$(awk -F'|' -v h="$srv_host" 'NR > 1 && ($2 == h || $3 == h) && $5 != "" {print $5; exit}' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
                fi
                if [ -z "$fresh_pk" ]; then
                    local _srv_out
                    _srv_out=$(sh "$p_script" get_server_by_id "$srv_host" 2>/dev/null)
                    fresh_pk=$(printf '%s\n' "$_srv_out" | grep '^PUBKEY=' | head -n1 | cut -d'=' -f2-)
                fi
                ;;
        esac
    else
        local res_out
        res_out=$(sh "$p_script" get_server_by_id "$srv_host" 2>/dev/null)
        fresh_pk=$(printf '%s\n' "$res_out" | grep '^PUBKEY=' | head -n1 | cut -d'=' -f2-)
        [ "$fresh_pk" = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ] && fresh_pk=""
    fi

    [ -z "$fresh_pk" ] || [ ${#fresh_pk} -lt 43 ] && return 0

    local b_name=$(basename "$conf_file" .conf)
    if [ "$fresh_pk" != "$cur_pk" ]; then
        # Key has rotated! Auto-heal by updating configuration
        if update_conf_directive "$conf_file" "PublicKey" "$fresh_pk"; then
            local iface="${INTERFACE:-wgopilot}"
            local act_ep=$(uci -q get network.${iface}.endpoint_host)
            local act_pk=$(uci -q get network.${iface}.public_key)
            if [ "$act_ep" = "$srv_host" ] || [ "$act_pk" = "$cur_pk" ]; then
                uci set network.${iface}.public_key="$fresh_pk"
                uci_commit_if_changed network
                if command -v wg >/dev/null 2>&1 && is_tunnel_active; then
                    wg set "$iface" peer "$cur_pk" remove 2>/dev/null
                    local act_port=$(uci -q get network.${iface}.endpoint_port)
                    if [ -z "$act_port" ]; then
                        act_port=$(sh "$p_script" get_default_port 2>/dev/null)
                    fi
                    [ -z "$act_port" ] && act_port="${DEFAULT_WG_PORT:-51820}"
                    local fresh_ep=$(format_endpoint_host_port "$srv_host" "$act_port")
                    local _heal_aips=""
                    local _aips_ovr=$(get_config_value "ALLOWED_IPS_OVERRIDE" "")
                    local _uci_aips=$(uci -q get "network.@wireguard_${iface}[0].allowed_ips" 2>/dev/null)
                    if [ -n "$_aips_ovr" ] && [ "$_aips_ovr" != "auto" ]; then
                        _heal_aips=$(printf '%s' "$_aips_ovr" | tr -s ', \t' ',' | sed 's/^,//;s/,$//')
                    elif [ -n "$_uci_aips" ]; then
                        _heal_aips=$(printf '%s' "$_uci_aips" | tr -s ', \t' ',' | sed 's/^,//;s/,$//')
                    elif [ "$(get_config_value "IPV6_MODE" "${IPV6_MODE:-block}")" = "tunnel" ]; then
                        _heal_aips="0.0.0.0/0,::/0"
                    else
                        _heal_aips="0.0.0.0/0"
                    fi
                    wg set "$iface" peer "$fresh_pk" endpoint "$fresh_ep" allowed-ips "$_heal_aips" 2>/dev/null
                fi
            fi
            local details="WGOPilot detected a rotated server PublicKey for ${b_name}, automatically pulled and applied the new PublicKey, and verified configuration. No action is required from you."
            send_event_notification "PUBKEY_STALE" "$b_name" "$details"
            echo "✓ Auto-healed: Updated rotated PublicKey for ${b_name}.conf"
            return 0
        else
            local details="Server PublicKey for ${b_name} changed, and WGOPilot was unable to automatically pull/update the new key. Please refresh servers or re-select destination."
            send_event_notification "PUBKEY_STALE" "$b_name" "$details"
            echo "⚠️ Failed to auto-update rotated PublicKey for ${b_name}.conf"
            return 1
        fi
    fi
    return 0
}

# Scan and auto-pull rotated public keys across saved provider configs
check_saved_configs_pubkeys() {
    local target_dir="${1:-$CONFIG_DIR}"
    [ -d "$target_dir" ] || return 0
    find "$target_dir" -type f -name "[!.]*.conf" 2>/dev/null | grep -v "/custom/" | grep -v "/standby/" | while IFS= read -r cf; do
        [ -n "$cf" ] && check_and_update_conf_pubkey "$cf"
    done
}

load_and_connect_conf() {
    local conf="$1"
    local silent_flag="$2"
    if [ ! -f "$conf" ] && [ -n "$conf" ]; then
        if [ -f "${CONFIG_DIR}/${conf}" ]; then
            conf="${CONFIG_DIR}/${conf}"
        elif [ -f "${CONFIG_DIR}/${conf}.conf" ]; then
            conf="${CONFIG_DIR}/${conf}.conf"
        else
            local _found_cf
            _found_cf=$(find "$CONFIG_DIR" -maxdepth 3 -type f -iname "$(basename "$conf" .conf).conf" 2>/dev/null | head -n 1)
            [ -n "$_found_cf" ] && [ -f "$_found_cf" ] && conf="$_found_cf"
        fi
    fi
    [ ! -f "$conf" ] && return 1

    check_and_update_conf_pubkey "$conf"

    local is_silent=0
    if [ "$silent_flag" = "--silent" ] || [ ! -t 0 ]; then
        is_silent=1
    fi

    local profile_name=$(basename "$conf" .conf)
    local dir_name=$(dirname "$conf" | sed "s|^${CONFIG_DIR}/||; s|^${CONFIG_DIR}||")
    [ -z "$dir_name" ] && dir_name="root"

    [ $is_silent -eq 0 ] && clear_screen
    hr
    echo "   ⚡  LOADING TUNNEL CONFIG (.conf) ⚡   "
    hr
    echo "Config: ${dir_name}/${profile_name}.conf"
    echo "File  : ${conf}"
    hd

    local raw_ep=$(parse_conf_value "$conf" "Endpoint")
    local pubkey=$(parse_conf_value "$conf" "PublicKey")
    local privkey=$(parse_conf_value "$conf" "PrivateKey")
    local addr=$(parse_conf_value "$conf" "Address")
    local conf_dns=$(parse_conf_value "$conf" "DNS")
    local conf_mtu=$(parse_conf_value "$conf" "MTU")
    local conf_psk=$(parse_conf_value "$conf" "PresharedKey")
    local conf_ka=$(parse_conf_value "$conf" "PersistentKeepalive")
    local conf_aips=$(parse_conf_value "$conf" "AllowedIPs")

    if [ -z "$raw_ep" ] || [ -z "$pubkey" ]; then
        display_error_banner \
            "Invalid WireGuard Config: ${profile_name}.conf" \
            "Configuration file is missing required 'Endpoint' or 'PublicKey' directive in $conf" \
            "Open $conf and ensure Endpoint (host:port) and PublicKey are set." \
            "Refer to valid configs in ${CONFIG_DIR}/."
        [ $is_silent -eq 0 ] && pause "Press Enter to return..."
        return 1
    fi

    if ! validate_vpn_profile_file "$conf" 0; then
        display_error_banner \
            "Invalid WireGuard Config: ${profile_name}.conf" \
            "${VPN_PROFILE_ERR:-Profile failed IP/CIDR/Key validation}" \
            "Open $conf and fix the invalid IP, CIDR, port, or cryptographic key." \
            "Refer to valid configs in ${CONFIG_DIR}/."
        [ $is_silent -eq 0 ] && pause "Press Enter to return..."
        return 1
    fi

    local host=$(parse_endpoint_host "$raw_ep")
    local port=$(parse_endpoint_port "$raw_ep")

    local iface=$(detect_interface)
    local curr_ep=$(uci -q get network.${iface}.endpoint_host)
    local curr_pk=$(uci -q get network.${iface}.public_key)
    local curr_prof=$(get_active_session_var "ACTIVE_PROFILE")
    local diff=$(get_handshake_age "$curr_pk" "$iface")

    local is_currently_active=0
    if [ -n "$curr_prof" ] && [ "$curr_prof" = "${dir_name}/${profile_name}" ]; then
        is_currently_active=1
    elif [ -n "$curr_pk" ] && [ "$pubkey" = "$curr_pk" ]; then
        is_currently_active=1
    fi

    local hs_limit
    hs_limit=$(get_handshake_timeout 2>/dev/null)
    hs_limit=${hs_limit:-180}
    local is_healthy=0
    if [ -n "$diff" ] && [ "$diff" -ge 0 ] && [ "$diff" -le "$hs_limit" ]; then
        is_healthy=1
    fi

    if [ $is_currently_active -eq 1 ] && [ $is_healthy -eq 1 ] && [ $is_silent -eq 0 ]; then
        echo ""
        hr
        echo "   ℹ️   CONFIG FILE ALREADY ACTIVE ℹ️    "
        hr
        echo " You are already running config file:"
        echo "   ${dir_name}/${profile_name}.conf"
        echo " Handshake active (${diff}s ago)."
        hr
        if ! confirm_prompt "Force a fresh reconnect anyway?" "n"; then
            echo "⏩ Reconnect skipped. Returning..."
            sleep 1
            return 0
        fi
    fi

    local first_seg=$(echo "$dir_name" | cut -d'/' -f1 | tr 'A-Z' 'a-z')
    local leaf_dir=$(basename "$dir_name")
    local conf_prov="custom"
    local _seg_prov=""
    if _seg_prov=$(_resolve_provider_from_seg "$first_seg"); then
        if ! is_wireguard_key_valid "$privkey" && type vault_has_secret >/dev/null 2>&1 && vault_has_secret "$_seg_prov"; then
            privkey=$(vault_get_secret "$_seg_prov")
        fi
        conf_prov="$_seg_prov"
    elif [ "$first_seg" != "custom" ] && [ "$first_seg" != "manual" ] && [ "$first_seg" != "static" ] && \
         echo "$leaf_dir" | grep -qE '^[a-z]{2}_[a-z0-9_]+_[a-z0-9]{3}$' && is_provider_automated "${PROVIDER:-}"; then
        conf_prov="${PROVIDER}"
    fi
    local clean_city="$dir_name"
    if echo "$leaf_dir" | grep -qE '^[a-z]{2}_[a-z0-9_]+_[a-z0-9]{3}$'; then
        local c_cc=$(echo "$leaf_dir" | cut -d'_' -f1 | tr 'a-z' 'A-Z')
        local c_slug=$(echo "$leaf_dir" | sed 's/^[a-z]\{2\}_//; s/_[a-z0-9]\{3\}$//' | tr '_' '-')
        clean_city="${c_slug}:${c_cc}"
        TARGET="$clean_city"
    elif [ "$leaf_dir" = "outbound_vpn" ] || [ "$leaf_dir" = "root" ] || [ "$leaf_dir" = "custom" ]; then
        clean_city="$profile_name"
        TARGET="$profile_name"
    fi
    local saved_srv_host=$(sed -n 's/^# WGOPilot Saved Server Profile (\([^)]*\)).*/\1/p' "$conf" 2>/dev/null | head -n1)
    local srv_id_arg="${saved_srv_host:-$profile_name}"
    local selected_name="$profile_name"
    if [ -z "$port" ]; then
        local _cp_s=$(get_provider_script "$conf_prov")
        [ -f "$_cp_s" ] && port=$(sh "$_cp_s" get_default_port 2>/dev/null)
        port="${port:-51820}"
    fi

    # Pre-Switch Credential Gate: Ensure a valid client PrivateKey exists before modifying live UCI
    local eff_priv="$privkey"
    if ! is_wireguard_private_key_valid "$eff_priv"; then
        if [ "$conf_prov" != "custom" ] && type vault_has_secret >/dev/null 2>&1 && vault_has_secret "$conf_prov"; then
            eff_priv=$(vault_get_secret "$conf_prov")
        fi
    fi
    if ! is_wireguard_private_key_valid "$eff_priv"; then
        local uci_priv=$(uci -q get network.${iface}.private_key 2>/dev/null)
        if [ "$conf_prov" = "${PROVIDER:-nordvpn}" ] && is_wireguard_private_key_valid "$uci_priv"; then
            eff_priv="$uci_priv"
        fi
        unset -v uci_priv
    fi
    if ! is_wireguard_private_key_valid "$eff_priv"; then
        if [ "$is_silent" -eq 0 ] && is_interactive_tty; then
            echo ""
            hr
            echo "  🔑  PRIVATE KEY REQUIRED FOR PROFILE 🔑 "
            hr
            echo " Profile '${profile_name}.conf' has no"
            echo " valid PrivateKey in file or Vault."
            hr
            printf "44-char Key [0/Enter cancel]: "
            local _in_k=""
            if read_choice _in_k; then
                _in_k=$(printf '%s' "$_in_k" | tr -d '\r ')
                if is_wireguard_private_key_valid "$_in_k"; then
                    eff_priv="$_in_k"
                    privkey="$_in_k"
                    if [ "$conf_prov" != "custom" ]; then
                        vault_store_secret "$conf_prov" "$_in_k"
                    fi
                fi
            fi
            unset -v _in_k
        fi
        if ! is_wireguard_private_key_valid "$eff_priv"; then
            echo "❌ Missing/invalid PrivateKey for" >&2
            echo "   ${profile_name}.conf. Tunnel unchanged." >&2
            unset -v eff_priv
            [ "$is_silent" -eq 0 ] && pause "Press Enter to return..."
            return 1
        fi
    fi
    unset -v eff_priv

    apply_endpoint_config "$host" "$port" "$pubkey" "${saved_srv_host:-${dir_name}/${profile_name}}" "$privkey" "$addr" "$conf_dns" "$conf_mtu" "${dir_name}/${profile_name}" "$srv_id_arg" "$clean_city" "$conf_prov" "$conf_psk" "$conf_ka" "$conf_aips"
    local res=$?
    unset -v privkey conf_psk
    if [ $is_silent -eq 0 ]; then
        if [ "$res" -eq 0 ] && is_interactive_tty; then
            post_connect_actions "$selected_name"
            [ $? -eq 99 ] && return 99
        else
            pause "Press Enter to return..."
        fi
    fi
    return $res

}

save_from_alias() {
    local target="$1"
    local cc_hint="$2"
    local lookup_arg="$target"
    [ -n "$cc_hint" ] && lookup_arg="${target}:${cc_hint}"

    load_config
    local use_rec="${USE_RECOMMENDED:-1}"
    local list_flag=""
    [ "$use_rec" != "1" ] && [ "$use_rec" != "true" ] && list_flag="--list-servers"

    echo ""
    echo "🔍 Resolving destination for '$target'..."
    local resolve_out
    resolve_out=$("${HELPERS_DIR}/lookup_city.sh" "$lookup_arg" $list_flag 2>&1)

    local resp_type=$(echo "$resolve_out" | grep '^TYPE=' | cut -d'=' -f2-)

    if [ "$resp_type" = "SERVER_LIST" ] && echo "$resolve_out" | grep -q 'SERVERS_BEGIN'; then
        server_selection_picker "$resolve_out" "--save-first"
        return $?
    elif [ "$resp_type" = "RESOLVED" ]; then
        local host=$(echo "$resolve_out" | grep '^HOSTNAME=' | cut -d'=' -f2-)
        local ep=$(echo "$resolve_out" | grep '^ENDPOINT=' | cut -d'=' -f2-)
        local s_ip=$(echo "$resolve_out" | grep '^IP=' | cut -d'=' -f2-)
        local pubkey=$(echo "$resolve_out" | grep '^PUBKEY=' | cut -d'=' -f2-)
        local s_load=$(echo "$resolve_out" | grep '^LOAD=' | cut -d'=' -f2-)
        s_load=${s_load:-"Optimal"}
        local raw_host=$(parse_endpoint_host "$ep")
        [ -z "$host" ] && host="$raw_host"
        [ -z "$s_ip" ] && s_ip="$raw_host"

        local city=$(echo "$resolve_out" | grep '^CITY=' | cut -d'=' -f2-)
        local cc=$(echo "$resolve_out" | grep '^COUNTRY_CODE=' | cut -d'=' -f2-)
        [ -z "$city" ] && city="$target"
        [ -z "$cc" ] && cc="${cc_hint:-US}"

        local def_ap=$(lookup_airport "$city" "$cc")
        [ -z "$def_ap" ] && def_ap=$(lookup_airport "$target" "$cc")
        [ -z "$def_ap" ] && def_ap=$(echo "$host" | cut -d'-' -f2 | cut -d'.' -f1)
        [ -z "$def_ap" ] && def_ap="custom"
        local def_folder=$(format_city_conf_folder "$city" "$cc" "$def_ap")

        local curr_prov="${PROVIDER:-nordvpn}"
        local prov_label=$(title_case "$curr_prov")
        local cap_city=$(title_case "$city")

        clear_screen
        hr
        echo "    🌐  TUNNEL GATEWAY DETAILS 🌐     "
        hr
        echo " Destination : ${cap_city}, ${cc} (${def_ap})"
        echo " Server      : ${host}"
        [ "$s_load" != "Optimal" ] && s_load="${s_load}%"
        echo " Load        : ${s_load}"
        echo " Provider    : ${prov_label} (Active)"
        hd
        echo " Target Dir  : wg_config/${curr_prov}/${def_folder}/"
        hr
        if confirm_prompt "Save this config file?" "y"; then
            local saved_file=$(save_wireguard_profile "$host" "$s_ip" "$pubkey" "$city" "$cc" "$def_folder" "$curr_prov")
            local rel_file=$(echo "$saved_file" | sed "s|.*wg_config/|wg_config/|; s|.*/wg_config/|wg_config/|; s|.*/vpn_config/|wg_config/|")
            echo ""
            show_saved_config_banner "$rel_file"
            if confirm_prompt "Connect to this server now?" "y"; then
                local ep_port=$(parse_endpoint_port "$ep")
                if [ -z "$ep_port" ]; then
                    local _ps=$(get_provider_script "$curr_prov")
                    [ -f "$_ps" ] && ep_port=$(sh "$_ps" get_default_port 2>/dev/null)
                fi
                ep_port="${ep_port:-51820}"
                apply_endpoint_config "${s_ip:-$host}" "$ep_port" "$pubkey" "$city" "" "" "" "" "${def_folder}/${host}" "$host" "${city}:${cc}" "$curr_prov"
                pause "Press Enter to return..."
                return 0
            else
                echo "⏩ Saved for later. Returning..."
                sleep 1
                return 0
            fi
        else
            echo "⏩ Save cancelled."
            sleep 1
            return 0
        fi
    else
        local err_msg=$(echo "$resolve_out" | grep -iE '^ERROR:' | head -n1)
        echo "${err_msg:-❌ No servers found for '$target'.}"
        sleep 2
        return 1
    fi
}

save_active_tunnel_config() {
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        echo "⚠️ Active tunnel uses OpenVPN®;"
        echo "   .conf save is not applicable."
        sleep 2
        return 1
    fi
    local act_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
    local act_pk=$(uci -q get network.${INTERFACE}.public_key)
    [ -z "$act_pk" ] && act_pk=$(wg show ${INTERFACE} peers 2>/dev/null | head -n1)
    local act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local act_loc=$(get_active_session_var "ACTIVE_LOCATION")
    local act_city=$(get_active_session_var "ACTIVE_CITY")
    [ -z "$act_city" ] && act_city=$(echo "$act_loc" | cut -d',' -f1)
    local act_cc=$(get_active_session_var "ACTIVE_COUNTRY_CODE")
    [ -z "$act_cc" ] && act_cc="US"
    local curr_prov="${PROVIDER:-nordvpn}"

    if [ -z "$act_pk" ]; then
        echo "❌ Active peer public key missing."
        sleep 2
        return 1
    fi

    local def_ap=$(lookup_airport "$act_city" "$act_cc")
    [ -z "$def_ap" ] && def_ap=$(echo "${act_host:-$act_ep}" | cut -d'-' -f2 | cut -d'.' -f1)
    [ -z "$def_ap" ] && def_ap="custom"
    local saved_f=$(save_wireguard_profile "${act_host:-$act_ep}" "$act_ep" "$act_pk" "$act_city" "$act_cc" "$def_ap" "$curr_prov")
    local rel_f=$(echo "$saved_f" | sed "s|.*${CONFIG_DIR}/|wg_config/|; s|.*/wg_config/|wg_config/|; s|.*/vpn_config/|wg_config/|")
    echo ""
    show_saved_config_banner "$rel_f" "Option 3 (Tunnel Config Files)"
    pause "Press Enter to return..."
}

save_new_config_wizard() {
    local prev_depth="${WGOPILOT_DEPTH:-1}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))
    while true; do
        load_config
        local is_up=0
        if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" != "ovpn" ] && [ ! -d /sys/class/net/tun_ovpn ]; then
            is_tunnel_active && is_up=1
        fi
        local act_loc=$(get_active_session_var "ACTIVE_LOCATION")
        [ -z "$act_loc" ] && act_loc=$(get_active_session_var "ACTIVE_CITY")
        [ -z "$act_loc" ] && act_loc=$(get_active_session_var "LAST_TARGET")
        local act_disp=$(printf '%s' "$act_loc" | cut -d',' -f1 | sed -E 's/[[:space:]]*\([A-Z]{2}\)$//; s/:[A-Za-z]{2}$//' | cut -c1-13 | sed 's/[[:space:]]*$//')
        [ -z "$act_disp" ] && act_disp=$(get_active_session_var "ACTIVE_HOSTNAME" | cut -d'.' -f1 | cut -c1-12)

        local disp_info=$(get_gate_select_display)
        local picker_mode=$(echo "$disp_info" | cut -d'|' -f1)
        local picker_tag=$(echo "$disp_info" | cut -d'|' -f2)

        clear_screen
        hr
        echo "    💾  ADD / SAVE TUNNEL CONFIG 💾      "
        hr
        if is_provider_automated; then
            echo " [B] Gate Select    : ${picker_mode}"
            echo " [G] Group Type     : $(get_server_group_label)"
        else
            printf " \033[90m[B] Gate Select    : N/A (API Only)\033[0m\n"
            printf " \033[90m[G] Group Type     : N/A (API Only)\033[0m\n"
        fi
        hd
        if [ $is_up -eq 1 ] && [ -n "$act_disp" ]; then
            echo "  A) ⭐ Save Active Tunnel (${act_disp})"
        fi
        if is_provider_automated; then
            echo "  1) 🌐 Select Destination (${picker_tag})"
            echo "  2) ⚡ Quick Alias (${picker_tag})"
        else
            printf "  1) \033[90m🔒 Select Destination (API Only)\033[0m\n"
            printf "  2) \033[90m🔒 Quick Alias (API Only)\033[0m\n"
        fi
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ $is_up -eq 1 ]; then
            printf "Option [0/q back, 1-2, A/B/G, 00, ?]: "
        else
            printf "Option [0/q back, 1-2, B/G, 00, ?]: "
        fi
        local s_mode
        if ! read_choice s_mode; then
            export WGOPILOT_DEPTH="$prev_depth"
            return 0
        fi
        s_mode=$(echo "$s_mode" | awk '{print $1}')
        [ -z "$s_mode" ] && { export WGOPILOT_DEPTH="$prev_depth"; return 0; }

        case "$s_mode" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "configs"
                ;;
            00)
                export WGOPILOT_DEPTH="$prev_depth"
                return 99
                ;;
            0|[qQ])
                export WGOPILOT_DEPTH="$prev_depth"
                return 0
                ;;
            [bB])
                if ! is_provider_automated; then
                    show_static_mode_advisory "Gate Select (Clustering)"
                    continue
                fi
                select_gate_select_mode
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                continue
                ;;
            [gG])
                if ! is_provider_automated; then
                    show_static_mode_advisory "Server Group Selection"
                    continue
                fi
                select_server_group
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                continue
                ;;
            [aA])
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" != "ovpn" ] && [ ! -d /sys/class/net/tun_ovpn ] && is_tunnel_active; then
                    save_active_tunnel_config
                else
                    echo "⚠️ No active tunnel (WireGuard®)."
                    sleep 2
                fi
                ;;
            1)
                if ! is_provider_automated; then
                    show_static_mode_advisory "Destination Location Picker"
                    continue
                fi
                rm -f "$PICKED_LOC_TMP"
                "${HELPERS_DIR}/location_picker.sh" --pick "$PICKED_LOC_TMP"
                local loc_stat=$?
                if [ $loc_stat -eq 99 ]; then
                    export WGOPILOT_DEPTH="$prev_depth"
                    return 99
                elif [ $loc_stat -eq 0 ]; then
                    if [ -f "$PICKED_LOC_TMP" ]; then
                        local p_city=$(grep '^CITY=' "$PICKED_LOC_TMP" | cut -d'=' -f2-)
                        local p_cc=$(grep '^COUNTRY_CODE=' "$PICKED_LOC_TMP" | cut -d'=' -f2-)
                        if [ -n "$p_city" ]; then
                            save_from_alias "$p_city" "$p_cc"
                            if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                        fi
                    fi
                fi
                ;;
            2)
                if ! is_provider_automated; then
                    show_static_mode_advisory "Destination Airport Aliases"
                    continue
                fi
                echo ""
                printf "Alias (e.g. clt) [0/q cancel, 00]: "
                local a_in
                if ! read_choice a_in; then export WGOPILOT_DEPTH="$prev_depth"; return 0; fi
                a_in=$(echo "$a_in" | awk '{print $1}' | tr 'A-Z' 'a-z')
                [ "$a_in" = "00" ] && { export WGOPILOT_DEPTH="$prev_depth"; return 99; }
                { [ -z "$a_in" ] || [ "$a_in" = "0" ] || [ "$a_in" = "q" ]; } && continue

                # Validate alias exists in aliases.txt or airports.txt
                local is_known=0
                if [ -f "$ALIAS_FILE" ] && grep -qi "^${a_in}=" "$ALIAS_FILE" 2>/dev/null; then
                    is_known=1
                elif [ -f "$AIRPORTS_FILE" ] && grep -qi "=${a_in}$" "$AIRPORTS_FILE" 2>/dev/null; then
                    is_known=1
                fi

                if [ $is_known -eq 0 ]; then
                    echo "⚠️ Alias '${a_in}' not recognized."
                    echo "   Use 3-letter code or $(nav_hint aliases)."
                    sleep 2
                    continue
                fi
                save_from_alias "$a_in"
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            *)
                echo "❌ Invalid choice: '${s_mode}'"
                sleep 1
                ;;
        esac
    done
    export WGOPILOT_DEPTH="$prev_depth"
}

audit_and_fix_vi_config() {
    local target="$1"
    local b_name=$(basename "$target" .conf)

    while true; do
        local test_ep=$(parse_conf_value "$target" "Endpoint")
        local test_pk=$(parse_conf_value "$target" "PublicKey")
        local test_priv=$(parse_conf_value "$target" "PrivateKey")
        local test_addr=$(parse_conf_value "$target" "Address")

        local req_star="*"
        [ -t 1 ] && req_star="\033[1;31m*\033[0m"
        local err_list=""
        [ -z "$test_ep" ] && err_list="${err_list}  • Missing directive: Endpoint (${req_star})\n"
        [ -z "$test_pk" ] && err_list="${err_list}  • Missing directive: PublicKey (${req_star})\n"
        [ -z "$test_priv" ] && err_list="${err_list}  • Missing directive: PrivateKey (${req_star})\n"
        [ -z "$test_addr" ] && err_list="${err_list}  • Missing directive: Address (${req_star})\n"

        if [ -n "$test_pk" ] && [ ${#test_pk} -lt 43 ]; then
            err_list="${err_list}  • Invalid PublicKey length (${#test_pk}/44 chars)\n"
        fi
        if [ -n "$test_priv" ] && [ ${#test_priv} -ne 44 ]; then
            err_list="${err_list}  • Invalid PrivateKey length (${#test_priv}/44 chars)\n"
        fi
        if [ -z "$err_list" ] && ! validate_vpn_profile_file "$target" 0; then
            err_list="${err_list}  • ${VPN_PROFILE_ERR:-Invalid WireGuard config}\n"
        fi

        if [ -z "$err_list" ]; then
            vault_scrub_conf_file "$target"
            echo "✓ Config syntax verified (all valid)."
            pause
            return 0
        fi

        clear_screen
        hr
        echo "    ⚠️  CONFIG VALIDATION WARNING ⚠️      "
        hr
        echo " The edited config has syntax issues:"
        printf "%b" "$err_list"
        hd
        local curr_ed=$(get_preferred_cli_editor)
        local has_nano=0
        command -v nano >/dev/null 2>&1 && has_nano=1
        echo " Options:"
        if [ $has_nano -eq 1 ]; then
            echo "  1) ✏️  Re-open in '${curr_ed}' to fix"
            echo "  V) 📖 Re-open in 'vi'"
            echo "  N) 📝 Re-open in 'nano'"
        else
            echo "  1) ✏️  Re-open in 'vi' to fix error"
        fi
        echo "  2) ⏪ Restore original from backup"
        echo "  3) ⚠️  Keep changes anyway (Ignore)"
        echo "  0) 🔙 Cancel (Keep as-is)"
        hr
        if [ $has_nano -eq 1 ]; then
            printf "Select option [0/q, 1-3, V/N]: "
        else
            printf "Select option [0/q, 1-3]: "
        fi
        local v_fix=""
        if ! read_choice v_fix; then return 0; fi

        local _fix_rc=0
        case "$v_fix" in
            0|00|[qQ])
                return 0
                ;;
            1)
                wgp_edit_file_safely "$curr_ed" "$target" "600" "conf_edit"
                _fix_rc=$?
                [ "$_fix_rc" -eq 3 ] && pause
                continue
                ;;
            [vV])
                wgp_edit_file_safely "vi" "$target" "600" "conf_edit"
                _fix_rc=$?
                [ "$_fix_rc" -eq 3 ] && pause
                continue
                ;;
            [nN])
                if [ $has_nano -eq 1 ]; then
                    wgp_edit_file_safely "nano" "$target" "600" "conf_edit"
                    _fix_rc=$?
                else
                    if confirm_prompt "Install nano now?" "y"; then
                        if install_nano_editor; then
                            wgp_edit_file_safely "nano" "$target" "600" "conf_edit"
                        else
                            wgp_edit_file_safely "vi" "$target" "600" "conf_edit"
                        fi
                        _fix_rc=$?
                    fi
                fi
                [ "$_fix_rc" -eq 3 ] && pause
                continue
                ;;
            2)
                if [ -f "${target}.bak" ]; then
                    cp "${target}.bak" "$target"
                    chmod 600 "$target" 2>/dev/null
                    echo "✓ Original config restored from backup."
                else
                    echo "⚠️ No backup found."
                fi
                pause
                return 0
                ;;
            3)
                vault_scrub_conf_file "$target"
                echo "⚠️ Changes kept with syntax warnings."
                pause
                return 0
                ;;
            *)
                ;;
        esac
    done
}

_config_picker_edit_raw() {
    local ed="$1"
    local target="$2"
    clear_screen
    if [ "$ed" = "nano" ] && ! command -v nano >/dev/null 2>&1; then
        echo "nano is not installed yet."
        if confirm_prompt "Install nano now?" "y"; then
            install_nano_editor || return 2
        else
            return 2
        fi
    fi

    hr
    if [ "$ed" = "nano" ]; then
        echo "    📝  OPEN CONFIG IN NANO EDITOR 📝     "
        hr
        echo "Edit raw config using router 'nano':"
        echo ""
        echo "💡 Press Ctrl+O, Enter to save,"
        echo "   and Ctrl+X to exit."
    else
        echo "     📖  OPEN CONFIG IN VI EDITOR 📖      "
        hr
        echo "Edit raw config using router 'vi':"
        echo ""
        echo "💡 Press 'i' to edit, Esc then ':wq'"
        echo "   to save, or ':q!' to cancel."
    fi
    echo ""
    hr
    printf "Enter to open %s (0/c/q to cancel): " "$ed"
    local ed_ans=""
    read_choice ed_ans || return 1
    case "$ed_ans" in
        0|[cC]|[qQ]) return 2 ;;
    esac

    local _pre_bak="/tmp/wgp_conf_pre.$$.bak"
    local _pre_mt
    _pre_mt=$(wgp_file_mtime "$target" 0)
    local _old_u
    _old_u=$(umask)
    umask 077
    cp -f "$target" "$_pre_bak" 2>/dev/null || true
    chmod 600 "$_pre_bak" 2>/dev/null || true
    umask "$_old_u"

    local _ed_rc=0
    wgp_edit_file_safely "$ed" "$target" "600" "conf_edit"
    _ed_rc=$?
    if [ "$_ed_rc" -eq 0 ]; then
        if [ -f "$_pre_bak" ]; then
            cp -f "$_pre_bak" "${target}.bak" 2>/dev/null || true
            chmod 600 "${target}.bak" 2>/dev/null || true
        fi
        rm -f "$_pre_bak" 2>/dev/null
        audit_and_fix_vi_config "$target"
        return 0
    fi
    rm -f "$_pre_bak" 2>/dev/null

    if [ "$_ed_rc" -eq 3 ]; then
        pause
        return 0
    fi
    if [ "$_ed_rc" -eq 2 ]; then
        local _post_mt
        _post_mt=$(wgp_file_mtime "$target" 0)
        if [ "$_post_mt" != "$_pre_mt" ]; then
            sleep 1
            return 0
        fi
        return 2
    fi
    pause
    return 2
}

edit_config_wizard() {
    local target="$1"
    if [ -z "$target" ]; then
        echo ""
        hr
        echo "       ✏️  SELECT CONFIG TO EDIT ✏️       "
        hr
        printf "Enter config number or name [0 cancel]: "
        local c_sel=""
        if ! read_choice c_sel; then return 0; fi
        c_sel=$(echo "$c_sel" | tr 'A-Z' 'a-z')
        [ -z "$c_sel" ] || [ "$c_sel" = "0" ] || [ "$c_sel" = "q" ] && return 0

        if echo "$c_sel" | grep -qE '^[0-9]+$'; then
            target=$(grep "^${c_sel}|" "$INDEX_FILE" 2>/dev/null | cut -d'|' -f4)
        fi
        if [ -z "$target" ] && [ -s "$INDEX_FILE" ]; then
            target=$(grep -i "|${c_sel}|" "$INDEX_FILE" 2>/dev/null | head -n1 | cut -d'|' -f4)
        fi
        if [ -z "$target" ]; then
            target=$(find "$CONFIG_DIR" -type f \( -name "${c_sel}.conf" -o -name "${c_sel}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
        fi
    fi

    if [ -z "$target" ] || [ ! -f "$target" ]; then
        echo "⚠️ Config file not found."
        sleep 1
        return 1
    fi

    local b_name=$(basename "$target" .conf)
    local r_dir=$(dirname "$target" | sed "s|^${CONFIG_DIR}/||")
    local _need_reload=1
    local addr="" privkey="" dns="" mtu="" ep="" host="" port="" pubkey="" allowed_ips="" pka="" psk="" orig_sig=""

    local req_mark="*"
    if [ -t 1 ]; then
        req_mark="\033[1;31m*\033[0m"
    fi

    while true; do
        if [ "$_need_reload" -eq 1 ]; then
            addr=$(parse_conf_value "$target" "Address")
            privkey=$(parse_conf_value "$target" "PrivateKey")
            dns=$(parse_conf_value "$target" "DNS")
            mtu=$(parse_conf_value "$target" "MTU")
            ep=$(parse_conf_value "$target" "Endpoint")
            host=$(parse_endpoint_host "$ep")
            port=$(parse_endpoint_port "$ep")
            if [ -z "$port" ]; then
                local _ed_prov=$(echo "$r_dir" | cut -d'/' -f1 | tr 'A-Z' 'a-z')
                local _ed_ps=$(get_provider_script "${_ed_prov:-$PROVIDER}")
                [ -f "$_ed_ps" ] && port=$(sh "$_ed_ps" get_default_port 2>/dev/null)
                port="${port:-51820}"
            fi
            pubkey=$(parse_conf_value "$target" "PublicKey")
            allowed_ips=$(parse_conf_value "$target" "AllowedIPs")
            [ -z "$allowed_ips" ] && allowed_ips="0.0.0.0/0, ::/0"
            pka=$(parse_conf_value "$target" "PersistentKeepalive")
            psk=$(parse_conf_value "$target" "PresharedKey")
            orig_sig="${addr}|${privkey}|${dns}|${mtu}|${host}|${port}|${pubkey}|${allowed_ips}|${pka}|${psk}"
            _need_reload=0
        fi
        local cur_sig="${addr}|${privkey}|${dns}|${mtu}|${host}|${port}|${pubkey}|${allowed_ips}|${pka}|${psk}"
        local is_dirty=0
        [ "$cur_sig" != "$orig_sig" ] && is_dirty=1
        clear_screen
        hr
        echo "    ✏️  STRUCTURED CONFIG EDITOR ✏️      "
        hr
        printf '%s\n' " Config : ${r_dir}/${b_name}.conf" | fold -s -w 42
        [ $is_dirty -eq 1 ] && echo " Status : ⚠️  UNSAVED CHANGES PENDING"
        hd
        echo " [Interface] Directives:"
        local addr_disp="MISSING"
        [ -n "$addr" ] && addr_disp="$(format_cidr_for_conf "$addr")"
        printf '%s\n' "  1) Address (IP)${req_mark}    : ${addr_disp}" | awk -v tw="${_tw:-42}" '{if(tw<55 && length($0)>42){sub(/: /,":\n     ",$0)} print}'
        local priv_disp="(None)"
        [ -n "$privkey" ] && priv_disp="$(mask_key "$privkey")"
        printf "  2) Private Key%b     : %s\n" "$req_mark" "${priv_disp}"
        local dns_disp="Provider Default"
        [ -n "$dns" ] && dns_disp="$(format_dns_for_conf "$dns")"
        printf "  3) DNS Resolvers    :\n     %s\n" "$(printf '%s' "${dns_disp}" | fold -s -w 37 | sed '2,$s/^/     /')"
        printf "  4) MTU Size         : %s\n" "${mtu:-1350 (Default)}"
        if [ -n "$mtu" ] && [ "$mtu" -lt 1280 ] 2>/dev/null && [ "$(get_ipv6_mode)" != "block" ]; then
            echo "     ⚠️ IPv6 needs MTU>=1280 or Block"
        fi
        echo ""
        echo " [Peer] Directives:"
        if [ ${#host} -gt 20 ]; then
            printf "  5) Endpoint Host%b   :\n     %s\n" "$req_mark" "$(printf '%s' "${host}" | fold -s -w 37 | sed '2,$s/^/     /')"
        else
            printf "  5) Endpoint Host%b   : %s\n" "$req_mark" "${host:-MISSING}"
        fi
        printf "  6) Endpoint Port%b   : %s\n" "$req_mark" "${port:-51820}"
        local pub_disp="(None)"
        [ -n "$pubkey" ] && pub_disp="$(mask_key "$pubkey")"
        printf "  7) Public Key%b      : %s\n" "$req_mark" "${pub_disp}"
        local aips_disp="$(format_cidr_for_conf "$allowed_ips")"
        if [ ${#aips_disp} -gt 20 ]; then
            printf "  8) AllowedIPs%b      :\n     %s\n" "$req_mark" "$(printf '%s' "${aips_disp}" | fold -s -w 37 | sed '2,$s/^/     /')"
        else
            printf "  8) AllowedIPs%b      : %s\n" "$req_mark" "${aips_disp}"
        fi
        local pka_disp="Disabled"
        [ -n "$pka" ] && pka_disp="${pka}s"
        printf "  9) PersistentKeep   : %s\n" "${pka_disp}"
        local psk_disp="(None)"
        [ -n "$psk" ] && psk_disp="$(mask_key "$psk")"
        printf " 10) PresharedKey     : %s\n" "${psk_disp}"
        hd
        printf "  %b = Required Directive\n" "$req_mark"
        hr
        local has_nano=0
        command -v nano >/dev/null 2>&1 && has_nano=1
        if [ $has_nano -eq 1 ]; then
            echo "  V) 📖 Edit Full File in 'vi'"
            echo "  N) 📝 Edit Full File in 'nano' (Easy)"
        else
            echo "  V) 📖 Advanced Edit in 'vi' (Full File)"
        fi
        echo "  S) 💾 Save Changes to Disk"
        echo "  0) 🔙 Cancel (Discard Edits)"
        echo " 00) 🚪 Main Cockpit"
        hr
        if [ $has_nano -eq 1 ]; then
            printf "Option [0/q back, 1-10, V/N/S, 00]: "
        else
            printf "Option [0/q back, 1-10, V/S, 00]: "
        fi
        local e_opt=""
        if ! read_choice e_opt; then return 0; fi
        e_opt=$(echo "$e_opt" | tr 'A-Z' 'a-z')

        case "$e_opt" in
            00|0|[qQ])
                if [ $is_dirty -eq 1 ]; then
                    echo ""
                    printf "⚠️  Unsaved changes! Save now? [Y/n]: "
                    local sv_ans=""
                    read_choice sv_ans || sv_ans="n"
                    case "$sv_ans" in
                        ""|[yY]*)
                            if [ -z "$addr" ] || [ -z "$privkey" ] || [ -z "$host" ] || [ -z "$pubkey" ]; then
                                echo "⚠️ Missing: Address, Key, Host, PublicKey."
                                sleep 2
                                continue
                            fi
                            local _cand="/tmp/wgp_cand.$$.conf"
                            local _cu
                            _cu=$(umask)
                            umask 077
                            cp "$target" "$_cand" 2>/dev/null
                            chmod 600 "$_cand" 2>/dev/null
                            umask "$_cu"
                            update_conf_directive "$_cand" "Address" "$(format_cidr_for_conf "$addr")"
                            update_conf_directive "$_cand" "PrivateKey" "$privkey"
                            update_conf_directive "$_cand" "DNS" "$(format_dns_for_conf "$dns")"
                            update_conf_directive "$_cand" "MTU" "$mtu"
                            update_conf_directive "$_cand" "Endpoint" "$(format_endpoint_host_port "$host" "$port")"
                            update_conf_directive "$_cand" "PublicKey" "$pubkey"
                            update_conf_directive "$_cand" "AllowedIPs" "$(format_cidr_for_conf "$allowed_ips")"
                            update_conf_directive "$_cand" "PersistentKeepalive" "$pka"
                            update_conf_directive "$_cand" "PresharedKey" "$psk"
                            if ! validate_vpn_profile_file "$_cand" 0; then
                                rm -f "$_cand" 2>/dev/null
                                echo "❌ Invalid config: ${VPN_PROFILE_ERR:-Check directives}"
                                sleep 2
                                continue
                            fi
                            vault_scrub_conf_file "$_cand"
                            (
                                _bu=$(umask)
                                umask 077
                                cp "$target" "${target}.bak" 2>/dev/null
                                chmod 600 "${target}.bak" 2>/dev/null
                                umask "$_bu"
                            )
                            mv -f "$_cand" "$target"
                            chmod 600 "$target" 2>/dev/null
                            echo "✓ Configuration saved to ${b_name}.conf!"
                            sleep 1
                            ;;
                        *)
                            echo "⏩ Discarded unsaved changes."
                            sleep 1
                            ;;
                    esac
                fi
                [ "$e_opt" = "00" ] && return 99
                return 0
                ;;
            1)
                printf "Client IP CIDR%b [%s]: " "$req_mark" "${addr:-10.5.0.2/16}"
                local new_addr=""
                read_choice new_addr || return 0
                [ -n "$new_addr" ] && addr="$new_addr"
                ;;
            2)
                printf "Private Key%b (44 chars) [%s]: " "$req_mark" "${priv_disp}"
                local new_priv=""
                read_choice new_priv || return 0
                if [ -n "$new_priv" ]; then
                    if [ ${#new_priv} -eq 44 ]; then
                        privkey="$new_priv"
                    else
                        echo "⚠️ Private key must be 44 base64 chars."
                        sleep 1
                    fi
                fi
                ;;
            3)
                local disp_cur_dns=$(format_dns_for_conf "$dns")
                echo ""
                echo "Enter DNS IPs (comma/space separated,"
                echo "e.g. 1.1.1.1, 1.0.0.1) or 'none':"
                printf "DNS Resolver(s) [%s]: " "${disp_cur_dns:-Default}"
                local new_dns=""
                read_choice new_dns || return 0
                if [ -n "$new_dns" ]; then
                    if [ "$new_dns" = "none" ] || [ "$new_dns" = "clear" ] || [ "$new_dns" = "0" ]; then
                        dns=""
                    elif validate_dns_list "$new_dns" >/dev/null 2>&1; then
                        dns=$(normalize_dns_list "$new_dns")
                    else
                        echo "⚠️ Invalid DNS IP address(es)."
                        sleep 1
                    fi
                fi
                ;;
            4)
                printf "MTU (%s-%s or 'none') [%s]: " "${DEFAULT_MTU_MIN:-1200}" "${DEFAULT_MTU_MAX:-1500}" "${mtu:-1350}"
                local new_mtu=""
                read_choice new_mtu || return 0
                if [ -n "$new_mtu" ]; then
                    if [ "$new_mtu" = "none" ] || [ "$new_mtu" = "clear" ]; then
                        mtu=""
                    elif echo "$new_mtu" | grep -qE '^[0-9]+$' && [ "$new_mtu" -ge "${DEFAULT_MTU_MIN:-1200}" ] && [ "$new_mtu" -le "${DEFAULT_MTU_MAX:-1500}" ]; then
                        mtu="$new_mtu"
                        if [ "$new_mtu" -lt 1280 ] && [ "$(get_ipv6_mode)" != "block" ]; then
                            echo "⚠️ Note: IPv6 requires MTU >= 1280"
                            echo "   (RFC 8200). Consider 1280+ or"
                            echo "   setting IPv6 Policy to Block."
                            sleep 2
                        fi
                    else
                        echo "⚠️ Invalid MTU (${DEFAULT_MTU_MIN:-1200}-${DEFAULT_MTU_MAX:-1500})."
                        sleep 1
                    fi
                fi
                ;;
            5)
                printf "Endpoint Host%b [%s]: " "$req_mark" "$host"
                local new_host=""
                read_choice new_host || return 0
                [ -n "$new_host" ] && host="$new_host"
                ;;
            6)
                printf "Endpoint Port (1-65535)%b [%s]: " "$req_mark" "$port"
                local new_port=""
                read_choice new_port || return 0
                if [ -n "$new_port" ]; then
                    if echo "$new_port" | grep -qE '^[0-9]+$' && [ "$new_port" -ge 1 ] && [ "$new_port" -le 65535 ]; then
                        port="$new_port"
                    else
                        echo "⚠️ Invalid port number (1-65535)."
                        sleep 1
                    fi
                fi
                ;;
            7)
                printf "Server Public Key%b [%s]: " "$req_mark" "${pub_disp}"
                local new_pk=""
                read_choice new_pk || return 0
                if [ -n "$new_pk" ]; then
                    if [ ${#new_pk} -ge 43 ]; then
                        pubkey="$new_pk"
                    else
                        echo "⚠️ Public key must be 43-44 base64 chars."
                        sleep 1
                    fi
                fi
                ;;
            8)
                printf "AllowedIPs routes%b [%s]: " "$req_mark" "$allowed_ips"
                local new_aips=""
                read_choice new_aips || return 0
                [ -n "$new_aips" ] && allowed_ips="$new_aips"
                ;;
            9)
                printf "Keepalive (secs or 'none') [%s]: " "${pka:-25}"
                local new_pka=""
                read_choice new_pka || return 0
                if [ -n "$new_pka" ]; then
                    if [ "$new_pka" = "none" ] || [ "$new_pka" = "clear" ] || [ "$new_pka" = "0" ]; then
                        pka=""
                    elif echo "$new_pka" | grep -qE '^[0-9]+$' && [ "$new_pka" -ge 1 ] && [ "$new_pka" -le 3600 ]; then
                        pka="$new_pka"
                    else
                        echo "⚠️ Invalid Keepalive (1-3600 or none)."
                        sleep 1
                    fi
                fi
                ;;
            10)
                printf "PresharedKey (or 'none') [%s]: " "${psk_disp}"
                local new_psk=""
                read_choice new_psk || return 0
                if [ -n "$new_psk" ]; then
                    if [ "$new_psk" = "none" ] || [ "$new_psk" = "clear" ]; then
                        psk=""
                    elif [ ${#new_psk} -eq 44 ]; then
                        psk="$new_psk"
                    else
                        echo "⚠️ PresharedKey must be 44 base64 chars."
                        sleep 1
                    fi
                fi
                ;;
            s)
                if [ -z "$addr" ] || [ -z "$privkey" ] || [ -z "$host" ] || [ -z "$pubkey" ]; then
                    echo "⚠️ Missing required directives (*):"
                    echo "   Address, PrivateKey, Host, PublicKey."
                    sleep 2
                    continue
                fi
                local _cand="${target}.cand.$$"
                cp "$target" "$_cand"
                update_conf_directive "$_cand" "Address" "$(format_cidr_for_conf "$addr")"
                update_conf_directive "$_cand" "PrivateKey" "$privkey"
                update_conf_directive "$_cand" "DNS" "$(format_dns_for_conf "$dns")"
                update_conf_directive "$_cand" "MTU" "$mtu"
                update_conf_directive "$_cand" "Endpoint" "$(format_endpoint_host_port "$host" "$port")"
                update_conf_directive "$_cand" "PublicKey" "$pubkey"
                update_conf_directive "$_cand" "AllowedIPs" "$(format_cidr_for_conf "$allowed_ips")"
                update_conf_directive "$_cand" "PersistentKeepalive" "$pka"
                update_conf_directive "$_cand" "PresharedKey" "$psk"
                if ! validate_vpn_profile_file "$_cand" 0; then
                    rm -f "$_cand" 2>/dev/null
                    echo "❌ Invalid config: ${VPN_PROFILE_ERR:-Check directives}"
                    sleep 2
                    continue
                fi
                cp "$target" "${target}.bak"
                mv -f "$_cand" "$target"
                chmod 600 "$target" 2>/dev/null
                vault_scrub_conf_file "$target"
                echo "✓ Configuration saved to ${b_name}.conf!"
                echo "  (Backup preserved: ${b_name}.conf.bak)"
                pause
                return 0
                ;;
            v)
                if [ $is_dirty -eq 1 ]; then
                    if ! confirm_prompt "Discard unsaved edits & open vi?" "n"; then
                        continue
                    fi
                fi
                _config_picker_edit_raw "vi" "$target"
                local _vrc=$?
                [ "$_vrc" -eq 1 ] && return 0
                _need_reload=1
                continue
                ;;
            n)
                if [ $is_dirty -eq 1 ]; then
                    if ! confirm_prompt "Discard unsaved edits & open nano?" "n"; then
                        continue
                    fi
                fi
                _config_picker_edit_raw "nano" "$target"
                local _nrc=$?
                [ "$_nrc" -eq 1 ] && return 0
                _need_reload=1
                continue
                ;;
            *)
                ;;
        esac
    done
}

verify_config_wizard() {
    local target="$1"
    if [ -z "$target" ]; then
        if [ ! -s "$INDEX_FILE" ]; then
            echo "ℹ️  No .conf files found to verify."
            pause
            return 0
        fi
        echo ""
        hr
        echo "    ✓  VERIFY CONFIG (PRE-FLIGHT) ✓     "
        hr
        printf "Verify # or name [0/q cancel]: "
        local v_sel=""
        if ! read_choice v_sel; then return 0; fi
        v_sel=$(printf '%s' "$v_sel" | tr 'A-Z' 'a-z')
        [ -z "$v_sel" ] || [ "$v_sel" = "0" ] || [ "$v_sel" = "q" ] && return 0

        if echo "$v_sel" | grep -qE '^[0-9]+$'; then
            target=$(grep "^${v_sel}|" "$INDEX_FILE" 2>/dev/null | cut -d'|' -f4)
        fi
        if [ -z "$target" ] && [ -s "$INDEX_FILE" ]; then
            target=$(grep -i "|${v_sel}|" "$INDEX_FILE" 2>/dev/null | head -n1 | cut -d'|' -f4)
        fi
        if [ -z "$target" ]; then
            target=$(find "$CONFIG_DIR" -type f \( -name "${v_sel}.conf" -o -name "${v_sel}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
        fi
    fi

    if [ -z "$target" ] || [ ! -f "$target" ]; then
        echo "⚠️ Config file not found."
        pause
        return 1
    fi

    local _wg_bin="" _v_out="" _v_rc=0
    _wg_bin=$(command -v wgopilot 2>/dev/null)
    [ -z "$_wg_bin" ] && [ -x "${INSTALL_DIR:-/usr/share/wgopilot}/bin/wgopilot" ] && _wg_bin="${INSTALL_DIR:-/usr/share/wgopilot}/bin/wgopilot"
    [ -z "$_wg_bin" ] && [ -x "${HELPERS_DIR}/../bin/wgopilot" ] && _wg_bin="${HELPERS_DIR}/../bin/wgopilot"

    clear_screen
    hr
    echo "    ✓  PRE-FLIGHT CONFIG VERIFY ✓       "
    hr
    printf '%s\n' " File: $(basename "$target")" | fold -s -w 42
    hd
    echo "⏳ Running pre-flight check..."
    if [ -n "$_wg_bin" ]; then
        _v_out=$("$_wg_bin" validate "$target" 2>&1) || _v_rc=$?
    elif [ -f "${HELPERS_DIR}/../bin/wgopilot" ]; then
        _v_out=$(sh "${HELPERS_DIR}/../bin/wgopilot" validate "$target" 2>&1) || _v_rc=$?
    elif command -v validate_vpn_profile_file >/dev/null 2>&1; then
        if validate_vpn_profile_file "$target" 0 1; then
            _v_out="✓ Profile '$target' is valid."
            if [ -n "$VPN_PREFLIGHT_HOST" ]; then
                _v_out="${_v_out}
  Host: ${VPN_PREFLIGHT_HOST}
  Reachable: ${VPN_PREFLIGHT_REACHABLE}"
            fi
        else
            _v_out="❌ Validation failed: ${VPN_PROFILE_ERR:-Invalid profile}"
            _v_rc=1
        fi
    else
        _v_out="❌ wgopilot validator not found."
        _v_rc=1
    fi
    [ -n "$_v_out" ] && printf '%s\n' "$_v_out" | fold -s -w 42
    hr
    pause
    return $_v_rc
}

export_config_wizard() {
    local target="$1"
    if [ -z "$target" ]; then
        echo ""
        hr
        echo "      📥  EXPORT CONFIG (RESTORE KEYS) 📥 "
        hr
        printf "Enter config number or name [0 cancel]: "
        local c_sel=""
        if ! read_choice c_sel; then return 0; fi
        c_sel=$(echo "$c_sel" | tr 'A-Z' 'a-z')
        [ -z "$c_sel" ] || [ "$c_sel" = "0" ] || [ "$c_sel" = "q" ] && return 0

        if echo "$c_sel" | grep -qE '^[0-9]+$'; then
            target=$(grep "^${c_sel}|" "$INDEX_FILE" 2>/dev/null | cut -d'|' -f4)
        fi
        if [ -z "$target" ] && [ -s "$INDEX_FILE" ]; then
            target=$(grep -i "|${c_sel}|" "$INDEX_FILE" 2>/dev/null | head -n1 | cut -d'|' -f4)
        fi
        if [ -z "$target" ]; then
            target=$(find "$CONFIG_DIR" -type f \( -name "${c_sel}.conf" -o -name "${c_sel}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
        fi
    fi

    if [ -z "$target" ] || [ ! -f "$target" ]; then
        echo "⚠️ Config file not found."
        sleep 1
        return 1
    fi

    local b_name=$(basename "$target" .conf)
    local out_file="/tmp/${b_name}.conf"

    clear_screen
    hr
    echo "      📥  EXPORT CONFIG (RESTORE KEYS) 📥 "
    hr
    echo " Source : $target"
    echo " Output : $out_file"
    echo ""
    echo " ⚠️  SECURITY WARNING:"
    echo " Exporting reconstructs your PrivateKey"
    echo " and/or PresharedKey from the Vault and"
    echo " writes UNENCRYPTED plaintext keys to:"
    echo "   ${out_file}"
    echo ""
    echo " Anyone with access to /tmp can read them."
    echo " Transfer or delete this file when done!"
    hr
    printf "Are you sure you want to export? [y/N]: "
    local confirm=""
    if ! read_choice confirm; then return 0; fi
    case "$confirm" in
        [yY]|[yY][eE][sS])
            ;;
        *)
            echo "Export cancelled."
            sleep 1
            return 0
            ;;
    esac

    echo ""
    echo "Exporting decrypted configuration..."
    (
        _ou=$(umask)
        umask 077
        vault_export_conf_with_keys "$target" > "$out_file"
        _erc=$?
        chmod 600 "$out_file" 2>/dev/null || true
        umask "$_ou"
        exit "$_erc"
    )

    if [ -s "$out_file" ]; then
        echo "✓ Export successful!"
        echo "  File written to: ${out_file} (chmod 600)"
        echo "  Plaintext keys restored for backup."
    else
        echo "⚠️ Export failed (empty output file)."
    fi
    pause
    return 0
}

sync_deleted_standby_conf() {
    local target_path="$1"
    local sb_cf=$(get_config_value "STANDBY_CONF_FILE" "")
    local sb_pr=$(get_config_value "STANDBY_PROFILE" "")
    local sb_pin=$(get_config_value "STANDBY_PIN_TARGET" "")
    local need_sync=0
    local target_base=$(basename "$target_path")
    local target_nobase="${target_base%.conf}"

    if [ -n "$sb_cf" ]; then
        if [ "$sb_cf" = "$target_path" ] || echo "$sb_cf" | grep -q "^${target_path}/" || [ "$(basename "$sb_cf")" = "$target_base" ]; then
            need_sync=1
        fi
    fi
    if [ -n "$sb_pr" ]; then
        if [ "$sb_pr" = "$target_nobase" ] || [ "$sb_pr" = "$target_base" ] || [ "$sb_pr" = "$target_path" ]; then
            need_sync=1
        fi
    fi
    if [ -n "$sb_pin" ]; then
        if [ "$sb_pin" = "conf:${target_base}" ] || [ "$sb_pin" = "conf:${target_nobase}.conf" ] || [ "$sb_pin" = "conf:${target_nobase}" ]; then
            need_sync=1
        fi
    fi

    if [ "$need_sync" -eq 1 ]; then
        rm -f "${CONFIG_DIR}/standby/${target_base}" "${CONFIG_DIR}/standby/${target_nobase}.conf" 2>/dev/null
        local next_sb=$(find "${CONFIG_DIR}/standby" -maxdepth 1 -type f -name '[!.]*.conf' 2>/dev/null | sort | head -n1)
        if [ -n "$next_sb" ]; then
            local next_fn=$(basename "$next_sb")
            local next_base="${next_fn%.conf}"
            local next_src=$(find "$CONFIG_DIR" -path "${CONFIG_DIR}/standby" -prune -o -path "${CONFIG_DIR}/custom/inbound_server" -prune -o -type f -name "$next_fn" -print 2>/dev/null | head -n1)
            [ -z "$next_src" ] && next_src="$next_sb"
            set_config_value "STANDBY_CONF_FILE" "$next_src"
            set_config_value "STANDBY_PROFILE" "$next_base"
            set_config_value "STANDBY_PINNED" "1"
            set_config_value "STANDBY_PIN_TARGET" "conf:${next_fn}"
            ( sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
        else
            set_config_value "STANDBY_CONF_FILE" ""
            set_config_value "STANDBY_PROFILE" ""
            set_config_value "STANDBY_PINNED" "0"
            set_config_value "STANDBY_PIN_TARGET" ""
            rm -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null
        fi
    fi
}

delete_configs_wizard() {
    while true; do
        clear_screen
        hr
        echo "      🗑️  DELETE / PRUNE WIZARD 🗑️       "
        hr
        echo "  1) 📄 Delete a single .conf file"
        echo "  2) 📁 Delete an entire city / directory"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-2, 00]: "
        local d_opt=""
        if ! read_choice d_opt; then return 0; fi

        case "$d_opt" in
            00) return 99 ;;
            1)
                echo ""
                printf "Config # or name to delete [0 cancel]: "
                local f_sel=""
                read_choice f_sel || return 0
                f_sel=$(echo "$f_sel" | tr 'A-Z' 'a-z')
                [ -z "$f_sel" ] || [ "$f_sel" = "0" ] && continue

                local del_target=""
                if echo "$f_sel" | grep -qE '^[0-9]+$'; then
                    del_target=$(grep "^${f_sel}|" "$INDEX_FILE" 2>/dev/null | cut -d'|' -f4)
                fi
                if [ -z "$del_target" ] && [ -s "$INDEX_FILE" ]; then
                    del_target=$(grep -i "|${f_sel}|" "$INDEX_FILE" 2>/dev/null | head -n1 | cut -d'|' -f4)
                fi
                if [ -z "$del_target" ]; then
                    del_target=$(find "$CONFIG_DIR" -type f \( -name "${f_sel}.conf" -o -name "${f_sel}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
                fi

                if [ -n "$del_target" ] && [ -f "$del_target" ]; then
                    local f_base=$(basename "$del_target")
                    if confirm_prompt "Permanently delete '${f_base}'?" "n"; then
                        type vault_delete_conf_secrets >/dev/null 2>&1 && vault_delete_conf_secrets "$del_target" >/dev/null 2>&1 || true
                        rm -f "$del_target" "${del_target}.bak" 2>/dev/null
                        sync_deleted_standby_conf "$del_target"
                        local _dt_rel="${del_target#${CONFIG_DIR}/}"
                        local _dt_nobase="${f_base%.conf}"
                        local curr_prof=$(get_active_session_var "ACTIVE_PROFILE")
                        if [ -n "$curr_prof" ] && printf '%s\n%s\n%s\n%s\n%s\n' "$del_target" "$_dt_rel" "${_dt_rel%.conf}" "$f_base" "$_dt_nobase" | grep -qxF "$curr_prof"; then
                            set_active_session_var "ACTIVE_PROFILE" ""
                            persist_active_session
                        fi
                        local last_prof=$(get_config_value "LAST_PROFILE" "")
                        if [ -n "$last_prof" ] && printf '%s\n%s\n%s\n%s\n%s\n' "$del_target" "$_dt_rel" "${_dt_rel%.conf}" "$f_base" "$_dt_nobase" | grep -qxF "$last_prof"; then
                            remove_config_value "LAST_PROFILE"
                        fi
                        echo "✓ Deleted ${f_base}."
                    else
                        echo "⏩ Deletion cancelled."
                    fi
                else
                    echo "⚠️ Config file not found."
                fi
                pause
                return 0
                ;;
            2)
                clear_screen
                hr
                echo "   📁  DELETE DIRECTORY / CITY FOLDER 📁  "
                hr
                echo "Available directories under ${CONFIG_DIR}:"
                local dirs=$(find "$CONFIG_DIR" -mindepth 1 -maxdepth 2 -type d 2>/dev/null | grep -v "inbound_server" | sed "s|^${CONFIG_DIR}/||" | sort)
                if [ -z "$dirs" ]; then
                    echo "  No directories found."
                    pause
                    continue
                fi
                local d_idx=1
                rm -f "$DIRS_IDX_TMP"
                for d in $dirs; do
                    echo "${d_idx}|${d}" >> "$DIRS_IDX_TMP"
                    printf "  %2d) %s\n" "$d_idx" "$d"
                    d_idx=$((d_idx + 1))
                done
                hr
                printf "Select directory # or name [0/q cancel]: "
                local d_choice=""
                read_choice d_choice || { rm -f "$DIRS_IDX_TMP"; return 0; }
                [ -z "$d_choice" ] || [ "$d_choice" = "0" ] || [ "$d_choice" = "q" ] || [ "$d_choice" = "Q" ] && { rm -f "$DIRS_IDX_TMP"; continue; }

                local chosen_dir=""
                case "$d_choice" in
                    *..*|/*|*\\*)
                        rm -f "$DIRS_IDX_TMP"
                        echo "❌ Unsafe path rejected."
                        pause
                        continue
                        ;;
                esac
                if echo "$d_choice" | grep -qE '^[0-9]+$'; then
                    chosen_dir=$(grep "^${d_choice}|" "$DIRS_IDX_TMP" 2>/dev/null | cut -d'|' -f2)
                else
                    chosen_dir=$(awk -F'|' -v q="$d_choice" '$2 == q {print $2; exit}' "$DIRS_IDX_TMP" 2>/dev/null)
                fi
                rm -f "$DIRS_IDX_TMP"
                if [ -z "$chosen_dir" ]; then
                    echo "❌ Select a listed directory # or name."
                    pause
                    continue
                fi

                local full_dir="${CONFIG_DIR}/${chosen_dir}"
                local _cfg_real="" _tgt_real=""
                _cfg_real=$(cd -P "$CONFIG_DIR" 2>/dev/null && pwd -P)
                _tgt_real=$(cd -P "$full_dir" 2>/dev/null && pwd -P)
                case "$_tgt_real" in
                    "${_cfg_real}/"*) ;;
                    *)
                        echo "❌ Unsafe directory path blocked."
                        pause
                        continue
                        ;;
                esac
                if [ -d "$full_dir" ]; then
                    local count=$(find "$full_dir" -type f -name "[!.]*.conf" 2>/dev/null | wc -l | tr -d ' ')
                    echo "⚠️ Directory has ${count} config file(s)."
                    if confirm_prompt "Delete '${chosen_dir}' and ALL files?" "n"; then
                        if type vault_delete_conf_secrets >/dev/null 2>&1; then
                            local _cf
                            while IFS= read -r _cf; do
                                [ -n "$_cf" ] || continue
                                vault_delete_conf_secrets "$_cf" </dev/null >/dev/null 2>&1 || true
                            done <<EOF
$(find "$full_dir" -type f -name "[!.]*.conf" 2>/dev/null)
EOF
                        fi
                        rm -rf "$full_dir"
                        sync_deleted_standby_conf "$full_dir"
                        local curr_prof=$(get_active_session_var "ACTIVE_PROFILE")
                        if [ -n "$curr_prof" ] && { echo "$curr_prof" | grep -q "^${chosen_dir}/" || [ "$curr_prof" = "$chosen_dir" ]; }; then
                            set_active_session_var "ACTIVE_PROFILE" ""
                            persist_active_session
                        fi
                        local last_prof=$(get_config_value "LAST_PROFILE" "")
                        if [ -n "$last_prof" ] && { echo "$last_prof" | grep -q "^${chosen_dir}/" || [ "$last_prof" = "$chosen_dir" ]; }; then
                            remove_config_value "LAST_PROFILE"
                        fi
                        echo "✓ Directory '${chosen_dir}' removed."
                    else
                        echo "⏩ Operation cancelled."
                    fi
                else
                    echo "⚠️ Directory not found: ${chosen_dir}"
                fi
                pause
                return 0
                ;;
            0|[qQ])
                return 0
                ;;
            *)
                ;;
        esac
    done
}

set_standby_config_wizard() {
    run_helper "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" "Warm Standby"
    return $?
}

assign_standby_conf_interactive() {
    local excl_file="$1"
    local prim_lbl="$2"
    local available_confs=$(find "$CONFIG_DIR" -type f -name "[!.]*.conf" 2>/dev/null | grep -v "/inbound_server" | sort)
    if [ -z "$prim_lbl" ]; then
        prim_lbl=$(get_active_session_var "ACTIVE_PROFILE")
    fi
    echo ""
    echo "Available Standby Configs:"
    local s_idx=1
    rm -f "$STATIC_STANDBY_IDX_TMP"
    for cf in $available_confs; do
        [ -n "$excl_file" ] && [ "$cf" = "$excl_file" ] && continue
        local bname=$(basename "$cf" .conf)
        local rel_dir=$(dirname "$cf" | sed "s|^${CONFIG_DIR}/||")
        echo "${s_idx}|${cf}|${bname}" >> "$STATIC_STANDBY_IDX_TMP"
        printf "  %2d) %s (%s)\n" "$s_idx" "$bname" "$rel_dir"
        s_idx=$((s_idx + 1))
    done
    local total_standby=$((s_idx - 1))
    if [ "$total_standby" -lt 1 ]; then
        echo "  (No .conf files available)"
        rm -f "$STATIC_STANDBY_IDX_TMP"
        return 1
    fi
    printf "Select Standby config [1-%d, 0 skip]: " "$total_standby"
    local sb_sel=""
    if ! read_choice sb_sel; then
        rm -f "$STATIC_STANDBY_IDX_TMP"
        return 0
    fi
    sb_sel=$(echo "$sb_sel" | tr -dc '0-9')
    if [ -n "$sb_sel" ] && [ "$sb_sel" -gt 0 ] && [ "$sb_sel" -le "$total_standby" ]; then
        local sb_file=$(grep "^${sb_sel}|" "$STATIC_STANDBY_IDX_TMP" 2>/dev/null | cut -d'|' -f2)
        local sb_name=$(grep "^${sb_sel}|" "$STATIC_STANDBY_IDX_TMP" 2>/dev/null | cut -d'|' -f3)
        local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"

        set_config_value "STANDBY_CONF_FILE" "$sb_file"
        set_config_value "STANDBY_PROFILE" "$sb_name"
        mkdir -p "${pool_dir:-${CONFIG_DIR}/standby}"
        cp -f "$sb_file" "${pool_dir:-${CONFIG_DIR}/standby}/${sb_name}.conf" 2>/dev/null
        set_cron_job "autopilot.sh" "*/5 * * * * ${INSTALL_DIR}/helpers/autopilot.sh --silent"
        echo ""
        hr
        echo "🎉 AUTOPILOT FAILOVER ARMED & ACTIVE!"
        hr
        [ -n "$prim_lbl" ] && echo " Primary : ${prim_lbl} ⭐ (Active)"
        echo " Standby : ${sb_name} ⚡ (Armed)"
        echo " Autopilot: 🟢 ENABLED (Every 5m)"
        hr
    else
        echo "⏩ Standby failover skipped."
        if [ -n "$excl_file" ]; then
            set_config_value "STANDBY_CONF_FILE" ""
            set_config_value "STANDBY_PROFILE" ""
        fi
    fi
    rm -f "$STATIC_STANDBY_IDX_TMP"
    return 0
}

static_provisioning_wizard() {
    clear_screen
    hr
    echo "    📁 STATIC CONFIG MODE WIZARD 📁      "
    hr
    echo "Configure VPN tunnel using .conf files"
    echo "with optional Autopilot auto-failover."
    hr
    echo ""

    local available_confs=$(find "$CONFIG_DIR" -type f -name "[!.]*.conf" 2>/dev/null | grep -v "/inbound_server" | sort)
    local conf_count=0
    [ -n "$available_confs" ] && conf_count=$(echo "$available_confs" | wc -l | tr -dc '0-9')

    # Step 1: If no .conf files, prompt to import
    if [ "$conf_count" -eq 0 ]; then
        echo "No VPN .conf files found in storage."
        echo ""
        if confirm_prompt "Import .conf files now?" "y"; then
            local imp_h="${HELPERS_DIR}/import_wizard.sh"
            [ -f "$imp_h" ] && "$imp_h"
            available_confs=$(find "$CONFIG_DIR" -type f -name "[!.]*.conf" 2>/dev/null | grep -v "/inbound_server" | sort)
            [ -n "$available_confs" ] && conf_count=$(echo "$available_confs" | wc -l | tr -dc '0-9')
        fi
    fi

    if [ "$conf_count" -eq 0 ]; then
        echo ""
        echo "⚠️ No .conf files available."
        echo "You can import or add .conf files later"
        echo "via Option 3 in the Cockpit menu."
        pause "Press Enter to return..."
        return 0
    fi

    # Step 2: Select Primary Active Config
    echo ""
    echo "Select PRIMARY VPN config to connect:"
    local idx=1
    rm -f "$STATIC_CONFS_IDX_TMP"
    for cf in $available_confs; do
        local bname=$(basename "$cf" .conf)
        local rel_dir=$(dirname "$cf" | sed "s|^${CONFIG_DIR}/||")
        echo "${idx}|${cf}|${bname}|${rel_dir}" >> "$STATIC_CONFS_IDX_TMP"
        printf "  %2d) %s (%s)\n" "$idx" "$bname" "$rel_dir"
        idx=$((idx + 1))
    done
    local total_confs=$((idx - 1))
    hd
    printf "Select Primary config [1-%d, 0 cancel]: " "$total_confs"
    local p_sel=""
    read_choice p_sel || { rm -f "$STATIC_CONFS_IDX_TMP"; return 0; }
    p_sel=$(echo "$p_sel" | tr -dc '0-9')
    if [ -z "$p_sel" ] || [ "$p_sel" -eq 0 ] || [ "$p_sel" -gt "$total_confs" ]; then
        rm -f "$STATIC_CONFS_IDX_TMP"
        echo "⏩ Configuration cancelled."
        pause
        return 0
    fi

    local prim_file=$(grep "^${p_sel}|" "$STATIC_CONFS_IDX_TMP" 2>/dev/null | cut -d'|' -f2)
    local prim_name=$(grep "^${p_sel}|" "$STATIC_CONFS_IDX_TMP" 2>/dev/null | cut -d'|' -f3)

    echo ""
    echo "⚡ Activating Primary: ${prim_name}..."
    load_and_connect_conf "$prim_file"

    # Step 3: Standby Config Selection (if >= 2 configs available)
    if [ "$total_confs" -ge 2 ]; then
        clear_screen
        hr
        echo "   🛡️  HIGH AVAILABILITY FAILOVER 🛡️    "
        hr
        echo "Assign a Standby .conf for auto-failover."
        echo "If '${prim_name}' drops its handshake,"
        echo "Autopilot automatically switches to your"
        echo "Standby config to keep you online."
        hd
        if confirm_prompt "Assign a Standby .conf for auto-failover?" "y"; then
            assign_standby_conf_interactive "$prim_file" "$prim_name"
        fi
    fi
    rm -f "$STATIC_CONFS_IDX_TMP"
    pause "Press Enter to return..."
    return 0
}

browse_configs() {
    while true; do
        load_config
        local curr_prov="${PROVIDER:-nordvpn}"
        local prov_label=$(title_case "$curr_prov")

        clear_screen
        hr
        echo "   📁  TUNNEL CONFIG FILES (.conf) 📁     "
        echo " Tabs: [● WireGuard .conf] [○ OpenVPN] (T)"
        hr
        echo " Provider : ${prov_label} (Active)"
        echo " Storage  : wg_config/${curr_prov}/"
        hd

        rm -f "$INDEX_FILE"
        local overall_idx=1

        # Check active session and peer key
        local curr_pk=$(uci -q get network.${INTERFACE}.public_key)
        [ -z "$curr_pk" ] && curr_pk=$(wg show ${INTERFACE} peers 2>/dev/null | head -n1)
        local curr_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
        local curr_prof=$(get_active_session_var "ACTIVE_PROFILE")
        local curr_srv_id=$(get_active_session_var "ACTIVE_SERVER_ID")
        local curr_sb_f=$(get_config_value "STANDBY_CONF_FILE")
        local curr_sb_p=$(get_config_value "STANDBY_PROFILE")
        local has_active=0
        local has_standby=0
        local _tw=$(get_term_width)

        render_config_group() {
            local dir_name="$1"
            local conf_files="$2"
            local col=0
            for cf in $conf_files; do
                local base_conf=$(basename "$cf" .conf)
                local cf_ep=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
                local is_act=0
                if [ -n "$curr_prof" ] && [ "$curr_prof" = "${dir_name}/${base_conf}" ]; then
                    is_act=1
                elif [ -n "$curr_srv_id" ] && [ "$curr_srv_id" = "$base_conf" ]; then
                    is_act=1
                elif [ -z "$curr_prof" ] && [ -n "$curr_ep" ] && [ "$cf_ep" = "$curr_ep" ]; then
                    is_act=1
                fi

                local is_sb=0
                if [ -n "$curr_sb_f" ] && [ "$cf" = "$curr_sb_f" ]; then
                    is_sb=1
                elif [ -n "$curr_sb_p" ] && [ "$base_conf" = "$curr_sb_p" ]; then
                    is_sb=1
                elif echo "$cf" | grep -q "/standby/"; then
                    is_sb=1
                fi

                local _tag="  "
                if [ $is_act -eq 1 ]; then
                    _tag="⭐"
                    has_active=1
                elif [ $is_sb -eq 1 ]; then
                    _tag="⚡"
                    has_standby=1
                fi
                echo "${overall_idx}|${dir_name}|${base_conf}|${cf}" >> "$INDEX_FILE"
                if [ "${_tw:-42}" -lt 55 ]; then
                    local _short_base="$base_conf"
                    [ ${#_short_base} -gt 32 ] && _short_base=$(printf '%s' "$_short_base" | cut -c1-32)
                    printf "%s%2d) %s\n" "$_tag" "$overall_idx" "$_short_base"
                else
                    local _short_base="$base_conf"
                    local _cw=$(( (${_tw:-80} - 4) / 2 ))
                    local _nw=$(( _cw - 10 ))
                    [ "$_nw" -lt 12 ] && _nw=12
                    [ "$_nw" -gt 36 ] && _nw=36
                    local _fw=$(( _nw + 3 ))
                    [ ${#_short_base} -gt "$_nw" ] && _short_base=$(printf '%s' "$_short_base" | cut -c1-"$_nw")
                    printf "%s%2d) %-${_fw}s" "$_tag" "$overall_idx" "${_short_base}"
                    col=$((col + 1))
                    if [ $col -ge 2 ]; then
                        echo ""
                        col=0
                    fi
                fi
                overall_idx=$((overall_idx + 1))
            done
            [ $col -ne 0 ] && echo ""
            echo ""
        }

        # Scan active provider directory, custom directory, and standby pool directory
        local prov_dir="${CONFIG_DIR}/${curr_prov}"
        local custom_dir="${CONFIG_DIR}/custom"
        local standby_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
        local search_dirs=""
        [ -d "$prov_dir" ] && search_dirs="$search_dirs $prov_dir"
        [ -d "$custom_dir" ] && search_dirs="$search_dirs $custom_dir"
        [ -d "$standby_dir" ] && search_dirs="$search_dirs $standby_dir"

        local top_confs=""
        [ -d "$CONFIG_DIR" ] && top_confs=$(find "$CONFIG_DIR" -maxdepth 1 -type f -name "[!.]*.conf" 2>/dev/null | sort)
        if [ -n "$top_confs" ]; then
            echo "📁 wg_config/ (Top-Level)"
            render_config_group "wg_config" "$top_confs"
        fi

        local all_conf_dirs=""
        if [ -n "$search_dirs" ]; then
            all_conf_dirs=$(find $search_dirs -type f -name "[!.]*.conf" 2>/dev/null | grep -v "/inbound_server" | sed 's|/[^/]*$||' | sort -u)
        fi

        for dir in $all_conf_dirs; do
            [ "$dir" = "$CONFIG_DIR" ] && continue
            local rel_dir=$(echo "$dir" | sed "s|^${CONFIG_DIR}/||")
            local conf_files=$(find "$dir" -maxdepth 1 -name "[!.]*.conf" | sort)
            [ -z "$conf_files" ] && continue

            local last_part=$(basename "$dir")
            local label=$(resolve_folder_label "$last_part")
            local disp_dir="${rel_dir#${curr_prov}/}"
            [ -z "$disp_dir" ] && disp_dir="$rel_dir"
            local _dir_hdr="📁 ${disp_dir}/"
            [ -n "$label" ] && _dir_hdr="📁 ${disp_dir}/ (${label})"
            _cp_trunc_vis "$_dir_hdr" 42
            render_config_group "$rel_dir" "$conf_files"
        done

        if [ ! -s "$INDEX_FILE" ]; then
            echo "  (No .conf files found for ${prov_label})"
            echo "  Drop .conf files into wg_config/${curr_prov}/"
            echo "  or press 'A' to add / 'S' to save."
            echo ""
        fi

        if [ $has_active -eq 1 ] || [ $has_standby -eq 1 ]; then
            hd
            echo "  ⭐ = Active   ⚡ = Standby Failover"
        fi

        hr
        echo "  A) ➕ Add / Save Config (.conf)"
        echo "  M) ✏️  Edit Config (.conf)"
        echo "  E) 📥 Export .conf (Restore Keys)"
        echo "  V) ✓ Verify Config (Pre-Flight)"
        echo "  D) 🗑️  Delete / Prune Configs"
        echo "  I) 📥 Import Config (.conf)"
        echo "  S) ⚡ Standby Config (Failover)"
        echo "  W) ✈️  Autopilot Watchdog"
        echo "  T) 🔄 Switch Tab -> [OpenVPN® .ovpn]"
        echo "  K) 🔑 Private Key Manager"
        echo "  P) 🌐 Switch VPN Provider"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Opt [0/q,1-N,A/M/E/V/D/I/S/W/T/K/P,00,?]: "
        if ! read_choice P_CHOICE; then
            rm -f "$INDEX_FILE"
            return 0
        fi

        P_CHOICE=$(echo "$P_CHOICE" | tr 'A-Z' 'a-z')
        [ -z "$P_CHOICE" ] && continue

        if [ "$P_CHOICE" = "?" ] || [ "$P_CHOICE" = "help" ] || [ "$P_CHOICE" = "h" ]; then
            local doc_h="${HELPERS_DIR}/help_viewer.sh"
            [ -f "$doc_h" ] && "$doc_h" "configs"
            continue
        fi

        if [ "$P_CHOICE" = "00" ]; then
            rm -f "$INDEX_FILE"
            return 99
        fi

        case "$P_CHOICE" in
            0|[qQ]|[bB]|back|Back)
                rm -f "$INDEX_FILE"
                return 0
                ;;
        esac

        if [ "$P_CHOICE" = "j" ]; then
            related_tools_menu configs "Tunnel Configs"
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "o" ] || [ "$P_CHOICE" = "ovpn" ] || [ "$P_CHOICE" = "t" ] || [ "$P_CHOICE" = "tab" ]; then
            if [ "${WGOPILOT_FROM_OVPN_ENGINE:-0}" = "1" ]; then
                rm -f "$INDEX_FILE"
                return 0
            fi
            local _prev_fc="${WGOPILOT_FROM_CONFIG_PICKER:-0}"
            export WGOPILOT_FROM_CONFIG_PICKER=1
            launch_tool ovpn-engine
            local _oe_rc=$?
            export WGOPILOT_FROM_CONFIG_PICKER="$_prev_fc"
            [ "$_oe_rc" -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "w" ] || [ "$P_CHOICE" = "autopilot" ]; then
            launch_tool maint-autopilot
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "s" ] || [ "$P_CHOICE" = "standby" ]; then
            set_standby_config_wizard
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "k" ] || [ "$P_CHOICE" = "key" ] || [ "$P_CHOICE" = "keys" ]; then
            run_helper "${KEY_HELPER:-${HELPERS_DIR}/key_manager.sh}" "Private Key Manager"
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "a" ] || [ "$P_CHOICE" = "add" ] || [ "$P_CHOICE" = "save" ]; then
            save_new_config_wizard
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "m" ] || [ "$P_CHOICE" = "modify" ] || [ "$P_CHOICE" = "edit" ]; then
            edit_config_wizard
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "e" ] || [ "$P_CHOICE" = "export" ] || [ "$P_CHOICE" = "exp" ] || [ "$P_CHOICE" = "x" ]; then
            export_config_wizard
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "v" ] || [ "$P_CHOICE" = "verify" ]; then
            verify_config_wizard
            continue
        fi

        if [ "$P_CHOICE" = "d" ] || [ "$P_CHOICE" = "del" ] || [ "$P_CHOICE" = "delete" ]; then
            delete_configs_wizard
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "i" ]; then
            run_helper "${IMPORT_HELPER:-${HELPERS_DIR}/import_wizard.sh}" "Import Tunnel Config Files"
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        if [ "$P_CHOICE" = "p" ]; then
            clear_screen
            "${HELPERS_DIR}/settings_manager.sh" --provider
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            PROVIDER_SCRIPT=$(get_provider_script)
            continue
        fi

        local target_file=""

        # Check by numeric index
        if echo "$P_CHOICE" | grep -qE '^[0-9]+$'; then
            target_file=$(grep "^${P_CHOICE}|" "$INDEX_FILE" 2>/dev/null | cut -d'|' -f4)
        fi

        # Check by profile name in index
        if [ -z "$target_file" ] && [ -s "$INDEX_FILE" ]; then
            target_file=$(grep -i "|${P_CHOICE}|" "$INDEX_FILE" 2>/dev/null | head -n1 | cut -d'|' -f4)
        fi

        # Check direct filename in wg_config/<current_prov> or wg_config/custom
        if [ -z "$target_file" ]; then
            target_file=$(find $search_dirs -type f \( -name "${P_CHOICE}.conf" -o -name "${P_CHOICE}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
        fi

        # If found in wg_config, connect!
        if [ -n "$target_file" ] && [ -f "$target_file" ]; then
            load_and_connect_conf "$target_file"
            [ $? -eq 99 ] && { rm -f "$INDEX_FILE"; return 99; }
            continue
        fi

        echo ""
        echo "❌ Invalid choice: '${P_CHOICE}'"
        sleep 1
        continue

    done
}

case "$1" in
    --connect)
        if [ "$3" = "--silent" ] || [ ! -t 0 ]; then
            load_and_connect_conf "$2" "--silent"
        else
            load_and_connect_conf "$2"
        fi
        exit $?
        ;;
    --assign-standby)
        clear_screen
        hr
        echo "   ⚡  ASSIGN PRIMARY STANDBY CONFIG ⚡   "
        hr
        assign_standby_conf_interactive "$2" "$3"
        _as_rc=$?
        pause "Press Enter to return..."
        exit $_as_rc
        ;;
    --provision|--setup-static)
        static_provisioning_wizard
        exit $?
        ;;
    --check-pubkeys)
        check_saved_configs_pubkeys "$2"
        exit $?
        ;;
    *)
        browse_configs
        exit $?
        ;;
esac
