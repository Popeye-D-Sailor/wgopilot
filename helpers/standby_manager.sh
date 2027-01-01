#!/bin/sh
# ==============================================================================
# Helper: Warm Standby & Instant Peer Failover (< 1 Second Recovery)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

PROVIDER_SCRIPT=$(get_provider_script)
STANDBY_CONF="${STANDBY_CONF:-${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}}"
STANDBY_CANDS_CACHE="/tmp/wgopilot_standby_cands.cache"
_SB_ADD_TMP="/tmp/wgopilot_static_pool_add.$$.tmp"
_SB_DEL_TMP="/tmp/wgopilot_static_pool_del.$$.tmp"
_SB_PIN_TMP="/tmp/wgopilot_standby_pin_idx.$$.tmp"
trap 'rm -f "$_SB_ADD_TMP" "$_SB_DEL_TMP" "$_SB_PIN_TMP" "${STANDBY_CONF}.tmp.$$" 2>/dev/null' EXIT INT TERM HUP

_SB_REFRESH_LOCK_HELD=0
_SB_PREV_TRAPS=""
_sb_release_refresh_lock() {
    if [ "${_SB_REFRESH_LOCK_HELD:-0}" = "1" ]; then
        type release_file_lock >/dev/null 2>&1 && release_file_lock "standby_refresh"
        _SB_REFRESH_LOCK_HELD=0
    fi
}
_sb_on_refresh_signal() {
    local _rc="${1:-143}" _saved="$_SB_PREV_TRAPS"
    _sb_release_refresh_lock
    rm -f "$_SB_ADD_TMP" "$_SB_DEL_TMP" "$_SB_PIN_TMP" "${STANDBY_CONF}.tmp.$$" 2>/dev/null
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    exit "$_rc"
}
_sb_arm_refresh_trap() {
    _SB_PREV_TRAPS=$(trap 2>/dev/null)
    _SB_REFRESH_LOCK_HELD=1
    trap '_sb_release_refresh_lock; rm -f "$_SB_ADD_TMP" "$_SB_DEL_TMP" "$_SB_PIN_TMP" "${STANDBY_CONF}.tmp.$$" 2>/dev/null' EXIT
    trap '_sb_on_refresh_signal 130' INT
    trap '_sb_on_refresh_signal 143' TERM
    trap '_sb_on_refresh_signal 129' HUP
}
_sb_restore_refresh_trap() {
    local _saved="$_SB_PREV_TRAPS"
    _sb_release_refresh_lock
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    _SB_PREV_TRAPS=""
}

_sb_active_wg_profile() {
    local _ap _tp
    _ap=$(get_active_session_var "ACTIVE_PROTOCOL" "")
    _tp=$(get_config_value "ACTIVE_TUNNEL_PROTO" "")
    case "$_ap" in openvpn*) return 0 ;; esac
    [ "$_tp" = "ovpn" ] && return 0
    get_active_session_var "ACTIVE_PROFILE" ""
}

get_standby_info() {
    STANDBY_HOST=$(get_config_value "STANDBY_HOST" "" "$STANDBY_CONF")
    STANDBY_IP=$(get_config_value "STANDBY_IP" "" "$STANDBY_CONF")
    STANDBY_PORT=$(get_config_value "STANDBY_PORT" "51820" "$STANDBY_CONF")
    STANDBY_PUBKEY=$(get_config_value "STANDBY_PUBKEY" "" "$STANDBY_CONF")
    STANDBY_LOAD=$(get_config_value "STANDBY_LOAD" "0" "$STANDBY_CONF" | tr -dc '0-9')
    STANDBY_LOAD="${STANDBY_LOAD:-0}"
    STANDBY_MODE=$(get_config_value "STANDBY_MODE" "" "$STANDBY_CONF")
    STANDBY_CITY=$(get_config_value "STANDBY_CITY" "" "$STANDBY_CONF")
    STANDBY_PROVIDER=$(get_config_value "STANDBY_PROVIDER" "" "$STANDBY_CONF")
    STANDBY_PINNED=$(get_config_value "STANDBY_PINNED" "0")
    STANDBY_PIN_TARGET=$(get_config_value "STANDBY_PIN_TARGET" "")
    STANDBY_COLLISION_OVERRIDE=$(get_config_value "STANDBY_COLLISION_OVERRIDE" "0" "$STANDBY_CONF")
    STANDBY_COLLISION_PIN=$(get_config_value "STANDBY_COLLISION_PIN" "" "$STANDBY_CONF")
}

# Compute Top 5 geographically closest regional city pools in the active country
get_top_regional_city_pools() {
    local act_city="$1"
    local act_ep_dom="$2"
    local act_city_slug=$(printf '%s' "$act_city" | cut -d':' -f1 | tr 'A-Z' 'a-z' | tr ' _' '--' | tr -dc 'a-z0-9-')
    local act_cc=$(printf '%s' "$act_city" | awk -F':' 'NF>=2{print tolower($2)}')
    if [ -z "$act_cc" ] && echo "$act_ep_dom" | grep -qE '\.[a-z]{2}\.wg\.nordhold\.net$'; then
        act_cc=$(printf '%s' "$act_ep_dom" | awk -F'.' '{print tolower($(NF-3))}')
    fi
    if [ -z "$act_city_slug" ] && echo "$act_ep_dom" | grep -qE '\.[a-z]{2}\.wg\.nordhold\.net$'; then
        act_city_slug=$(printf '%s' "$act_ep_dom" | cut -d'.' -f1 | tr 'A-Z' 'a-z')
    fi
    [ -z "$act_cc" ] && act_cc="us"
    local act_cc_up=$(printf '%s' "$act_cc" | tr 'a-z' 'A-Z')
    local cache_file="${DIR_CACHE:-/tmp/wgopilot_cache}/countries.json"
    local out=""
    if [ -s "$cache_file" ]; then
        out=$(awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$cache_file" | awk -v cc="\"code\":\"${act_cc_up}\"" -v acity="$act_city_slug" -v acc="$act_cc" '
        $0 ~ cc { flag=1 }
        flag && $0 ~ /"code":"/ && $0 !~ cc { exit }
        flag && /"dns_name":"/ {
            name=""; dns=""; lat=0; lon=0; sc=0;
            if (match($0, /"name":"[^"]*"/)) { name=substr($0, RSTART+8, RLENGTH-9) }
            if (match($0, /"dns_name":"[^"]*"/)) { dns=substr($0, RSTART+12, RLENGTH-13) }
            if (match($0, /"latitude":[-0-9.]+/)) { lat=substr($0, RSTART+11, RLENGTH-11)+0 }
            if (match($0, /"longitude":[-0-9.]+/)) { lon=substr($0, RSTART+12, RLENGTH-12)+0 }
            if (match($0, /"serverCount":[0-9]+/)) { sc=substr($0, RSTART+14, RLENGTH-14)+0 }
            if (dns != "") {
                n++
                c_name[n]=(name != "" ? name : dns); c_dns[n]=dns; c_lat[n]=lat; c_lon[n]=lon; c_sc[n]=sc;
                if (dns == acity) { ref_lat=lat; ref_lon=lon; has_ref=1 }
            }
        }
        END {
            if (n == 0) exit
            if (!has_ref) { ref_lat=c_lat[1]; ref_lon=c_lon[1] }
            big_cnt=0; med_cnt=0; sm_cnt=0
            for (i=1; i<=n; i++) {
                if (c_dns[i] == acity) continue
                if (c_sc[i] >= 25) big_cnt++
                if (c_sc[i] >= 10) med_cnt++
                if (c_sc[i] >= 3) sm_cnt++
            }
            min_sc = (big_cnt >= 5 ? 25 : (med_cnt >= 5 ? 10 : (sm_cnt >= 5 ? 3 : 0)))
            m=0
            for (i=1; i<=n; i++) {
                if (c_dns[i] == acity) continue
                if (min_sc > 0 && c_sc[i] < min_sc) continue
                dlat = c_lat[i] - ref_lat
                dlon = (c_lon[i] - ref_lon) * 0.8
                dist = (dlat * dlat) + (dlon * dlon)
                m++
                m_idx[m] = i
                m_dist[m] = dist
            }
            for (i=1; i<=m; i++) {
                for (j=i+1; j<=m; j++) {
                    if (m_dist[j] < m_dist[i]) {
                        t=m_dist[i]; m_dist[i]=m_dist[j]; m_dist[j]=t;
                        ti=m_idx[i]; m_idx[i]=m_idx[j]; m_idx[j]=ti;
                    }
                }
            }
            limit = (m < 5 ? m : 5)
            for (i=1; i<=limit; i++) {
                idx = m_idx[i]
                printf "%s|%s|%d|%s\n", c_dns[idx], c_name[idx], c_sc[idx], acc
            }
        }')
    fi
    if [ -z "$out" ] && [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
        local c_list_out=$(sh "${HELPERS_DIR}/lookup_city.sh" "$act_cc" 2>/dev/null)
        local all_cities=$(echo "$c_list_out" | sed -n 's/^CITIES=//p' | tr ',' ' ')
        local cnt=0 _cand_c _nice_n
        for _cand_c in atlanta ashburn miami new-york chicago dallas london frankfurt amsterdam tokyo $all_cities; do
            [ -z "$_cand_c" ] && continue
            [ "$_cand_c" = "$act_city_slug" ] && continue
            if [ -n "$all_cities" ] && ! echo " $all_cities " | grep -q " ${_cand_c} "; then
                continue
            fi
            if echo "$out" | grep -q "^${_cand_c}|"; then
                continue
            fi
            _nice_n=$(echo "$_cand_c" | tr '-' ' ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2))}1')
            if [ -z "$out" ]; then
                out="${_cand_c}|${_nice_n}|10|${act_cc}"
            else
                out=$(printf '%s\n%s|%s|10|%s' "$out" "$_cand_c" "$_nice_n" "$act_cc")
            fi
            cnt=$((cnt + 1))
            [ "$cnt" -ge 5 ] && break
        done
    fi
    [ -n "$out" ] && printf '%s\n' "$out"
}

# Build Mode-Aware Standby Candidates JSON (pool = Top 5 Regional City Pools, server = Active City Standalone Servers, conf = Saved .conf Profiles)
get_standby_candidates_json() {
    local fast_mode="$1"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local curr_ep=$(uci -q get network.${iface}.endpoint_host)
    local act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local act_prof=$(_sb_active_wg_profile)
    local act_city=$(get_active_session_var "ACTIVE_CITY")
    [ -z "$act_city" ] && act_city=$(get_active_session_var "ACTIVE_TARGET")
    [ -z "$act_city" ] && act_city=$(get_active_session_var "LAST_CITY")
    local act_ep_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
    local gate_mode=$(get_gate_select_mode)

    SB_MODE_TYPE="server"
    SB_CANDIDATES_JSON="[]"

    # Mode 1: Config File Mode (.conf profiles)
    if ! is_provider_automated || [ "$gate_mode" = "custom" ]; then
        SB_MODE_TYPE="conf"
        local active_bname="${act_prof##*/}"
        active_bname="${active_bname%.conf}"
        local items="" cnt=0 cf c_bname c_ep c_lbl
        local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
        if [ -d "$pool_dir" ]; then
            while IFS= read -r cf; do
                [ -f "$cf" ] || continue
                c_bname=$(basename "$cf" .conf)
                [ "$c_bname" = "$active_bname" ] && continue
                c_ep=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
                c_lbl="📁 ${c_bname}.conf (Standby Pool${c_ep:+ • $c_ep})"
                items="${items}${items:+,}{\"target\":\"$(jesc "${c_bname}.conf")\",\"label\":\"$(jesc "$c_lbl")\",\"ip\":\"$(jesc "$c_ep")\",\"type\":\"conf\"}"
                cnt=$((cnt + 1))
                [ "$cnt" -ge 15 ] && break
            done <<EOF
$(find "$pool_dir" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | sort)
EOF
        fi
        if [ "$cnt" -lt 15 ] && [ -d "$CONFIG_DIR" ]; then
            while IFS= read -r cf; do
                [ -f "$cf" ] || continue
                c_bname=$(basename "$cf" .conf)
                [ "$c_bname" = "$active_bname" ] && continue
                echo "$items" | grep -q "\"target\":\"${c_bname}\.conf\"" && continue
                c_ep=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
                c_lbl="📁 ${c_bname}.conf${c_ep:+ ($c_ep)}"
                items="${items}${items:+,}{\"target\":\"$(jesc "${c_bname}.conf")\",\"label\":\"$(jesc "$c_lbl")\",\"ip\":\"$(jesc "$c_ep")\",\"type\":\"conf\"}"
                cnt=$((cnt + 1))
                [ "$cnt" -ge 15 ] && break
            done <<EOF
$(find "$CONFIG_DIR" -path "${CONFIG_DIR}/standby" -prune -o -path "*/inbound_server*" -prune -o -type f -name "*.conf" -print 2>/dev/null | sort)
EOF
        fi
        SB_CANDIDATES_JSON="[${items}]"
        return 0
    fi

    # Mode 2: Provider Pool Mode (Top 5 Closest Regional City Pools)
    if [ "$gate_mode" = "pool" ] && provider_supports_pools "${PROVIDER:-nordvpn}"; then
        SB_MODE_TYPE="pool"
        local pool_lines=$(get_top_regional_city_pools "$act_city" "$act_ep_dom")
        local items=""
        if [ -n "$pool_lines" ]; then
            local old_ifs="$IFS"
            IFS='
'
            for pl in $pool_lines; do
                [ -z "$pl" ] && continue
                local c_dns=$(echo "$pl" | cut -d'|' -f1)
                local c_name=$(echo "$pl" | cut -d'|' -f2)
                local c_cc=$(echo "$pl" | cut -d'|' -f4)
                local c_cc_up=$(printf '%s' "$c_cc" | tr 'a-z' 'A-Z')
                local t_val="" l_val=""
                if [ "${PROVIDER:-nordvpn}" = "nordvpn" ]; then
                    t_val="${c_dns}.${c_cc}.wg.nordhold.net"
                    l_val="🌐 ${c_name} Pool (${t_val})"
                else
                    t_val="${c_dns}:${c_cc_up}"
                    l_val="🌐 ${c_name} Pool (${c_dns}, ${c_cc_up})"
                fi
                items="${items}${items:+,}{\"target\":\"$(jesc "$t_val")\",\"label\":\"$(jesc "$l_val")\",\"city\":\"$(jesc "${c_dns}:${c_cc_up}")\",\"type\":\"pool\"}"
            done
            IFS="$old_ifs"
        fi
        SB_CANDIDATES_JSON="[${items}]"
        return 0
    fi

    # Mode 3: Standalone Server Mode (Lowest-load standalone servers in active city)
    SB_MODE_TYPE="server"
    local cache_key="${PROVIDER:-nordvpn}|${act_city}"
    local srv_lines=""
    if [ -f "$STANDBY_CANDS_CACHE" ]; then
        local hdr=$(head -n1 "$STANDBY_CANDS_CACHE" 2>/dev/null)
        local c_ts=$(echo "$hdr" | cut -d'|' -f1)
        local c_key=$(echo "$hdr" | cut -d'|' -f2-)
        local now_ts=$(date +%s 2>/dev/null || echo 0)
        if [ "$c_key" = "$cache_key" ] && [ $((now_ts - ${c_ts:-0})) -le 300 ] 2>/dev/null; then
            srv_lines=$(tail -n +2 "$STANDBY_CANDS_CACHE" 2>/dev/null)
        fi
    fi

    if [ -z "$srv_lines" ] && [ "$fast_mode" != "--fast" ]; then
        if [ -n "$act_city" ] && [ "$act_city" != "custom" ] && [ "$act_city" != "saved" ] && [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
            local city_out=$(sh "${HELPERS_DIR}/lookup_city.sh" "$act_city" --list-servers 2>/dev/null)
            if [ -n "$city_out" ]; then
                srv_lines=$(echo "$city_out" | awk -F'|' '
                    /^SERVERS_BEGIN$/ { in_s=1; next }
                    /^SERVERS_END$/ { in_s=0; exit }
                    in_s && NF >= 4 && c < 10 { print $1 "|" $2 "|" $3 "|" $4; c++ }
                ')
            fi
        fi
        if [ -z "$srv_lines" ]; then
            PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")
            local rec_out=$("$PROVIDER_SCRIPT" get_recommended "" "" 10 2>/dev/null)
            srv_lines=$(echo "$rec_out" | awk '
                /^HOSTNAME=/ { h=substr($0, 10) }
                /^IP=/ { ip=substr($0, 4) }
                /^LOAD=/ { ld=substr($0, 6); gsub(/[^0-9]/, "", ld) }
                /^PUBKEY=/ { pk=substr($0, 8) }
                /^---$/ {
                    if (h != "" && pk != "" && c < 10) {
                        printf "%s|%s|%s|%s\n", h, (ip != "" ? ip : h), (ld != "" ? ld : "0"), pk
                        c++
                    }
                    h=""; ip=""; ld="0"; pk=""
                }
            ')
        fi
        if [ -n "$srv_lines" ]; then
            {
                printf '%s|%s\n' "$(date +%s 2>/dev/null || echo 0)" "$cache_key"
                printf '%s\n' "$srv_lines"
            } > "${STANDBY_CANDS_CACHE}.tmp.$$" && mv -f "${STANDBY_CANDS_CACHE}.tmp.$$" "$STANDBY_CANDS_CACHE" 2>/dev/null
        fi
    elif [ -z "$srv_lines" ] && [ "$fast_mode" = "--fast" ]; then
        (sh "${HELPERS_DIR}/standby_manager.sh" --candidates-json >/dev/null 2>&1 &)
    fi

    local items="" cnt=0
    if [ -n "$srv_lines" ]; then
        local old_ifs="$IFS"
        IFS='
'
        for sl in $srv_lines; do
            [ -z "$sl" ] && continue
            local s_h=$(echo "$sl" | cut -d'|' -f1)
            local s_ip=$(echo "$sl" | cut -d'|' -f2)
            local s_ld=$(printf '%s' "$sl" | cut -d'|' -f3 | tr -dc '0-9')
            s_ld="${s_ld:-0}"
            local s_pk=$(echo "$sl" | cut -d'|' -f4)
            [ -z "$s_h" ] && continue
            [ "$s_h" = "$act_host" ] || [ "$s_h" = "$curr_ep" ] || [ "$s_ip" = "$curr_ep" ] && continue
            local s_lbl="⚡ ${s_h} (${s_ld:-0}% load${s_ip:+ • $s_ip})"
            items="${items}${items:+,}{\"target\":\"$(jesc "$s_h")\",\"label\":\"$(jesc "$s_lbl")\",\"ip\":\"$(jesc "$s_ip")\",\"load\":\"$(jesc "${s_ld:-0}")\",\"pubkey\":\"$(jesc "$s_pk")\",\"type\":\"server\"}"
            cnt=$((cnt + 1))
            [ "$cnt" -ge 8 ] && break
        done
        IFS="$old_ifs"
    fi
    if [ -z "$items" ]; then
        get_standby_info
        if [ -n "$STANDBY_HOST" ] && [ "$STANDBY_HOST" != "$act_host" ] && [ "$STANDBY_HOST" != "$curr_ep" ]; then
            local fb_lbl="⚡ ${STANDBY_HOST} (${STANDBY_LOAD:-0}% load${STANDBY_IP:+ • $STANDBY_IP})"
            items="{\"target\":\"$(jesc "$STANDBY_HOST")\",\"label\":\"$(jesc "$fb_lbl")\",\"ip\":\"$(jesc "$STANDBY_IP")\",\"load\":\"$(jesc "${STANDBY_LOAD:-0}")\",\"pubkey\":\"$(jesc "$STANDBY_PUBKEY")\",\"type\":\"server\"}"
        fi
    fi
    SB_CANDIDATES_JSON="[${items}]"
    return 0
}

# Pin a specific server, city, Dedicated IP, or .conf profile as the Warm Standby
pin_standby_peer() {
    load_config
    local raw_target=$(printf '%s' "$1" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local arg_ip=$(printf '%s' "$2" | tr -d '\r\n ')
    local arg_pk=$(printf '%s' "$3" | tr -d '\r\n ')
    local arg_port=$(printf '%s' "$4" | tr -dc '0-9')
    local json_mode="$5"

    if [ -z "$raw_target" ]; then
        [ "$json_mode" = "--json" ] && printf '{"status":"error","message":"Please specify a server hostname, city, or .conf profile to pin as standby."}\n'
        return 1
    fi

    # 1. Check if raw_target matches a saved .conf file (or if in Static Mode)
    local match_cf=""
    if echo "$raw_target" | grep -qi '\.conf$' || ! is_provider_automated; then
        local clean_fn="${raw_target%.conf}.conf"
        if [ -f "${CONFIG_DIR}/${clean_fn}" ]; then
            match_cf="${CONFIG_DIR}/${clean_fn}"
        elif [ -f "${CONFIG_DIR}/${raw_target}" ]; then
            match_cf="${CONFIG_DIR}/${raw_target}"
        else
            local base_fn=$(basename "$clean_fn")
            local base_raw=$(basename "$raw_target")
            match_cf=$(find "$CONFIG_DIR" -type f \( -iname "$base_fn" -o -iname "$base_raw" \) 2>/dev/null | head -n1)
        fi
        if [ -n "$match_cf" ] && [ -f "$match_cf" ]; then
            local bname=$(basename "$match_cf" .conf)
            local raw_ep=$(parse_conf_value "$match_cf" "Endpoint")
            local s_host=$(parse_endpoint_host "$raw_ep")
            local s_port=$(parse_endpoint_port "$raw_ep")
            local s_pk=$(parse_conf_value "$match_cf" "PublicKey")
            set_config_values \
                "STANDBY_CONF_FILE=${match_cf}" \
                "STANDBY_PROFILE=${bname}" \
                "STANDBY_PINNED=1" \
                "STANDBY_PIN_TARGET=${bname}.conf" \
                "STANDBY_PIN_HOST=${bname}.conf" \
                "STANDBY_PIN_IP=${s_host}" \
                "STANDBY_PIN_PORT=${s_port:-51820}" \
                "STANDBY_PIN_PUBKEY=${s_pk}"
            local _sb_tmp="${STANDBY_CONF}.tmp.$$"
            cat << EOF > "$_sb_tmp"
STANDBY_HOST=${bname}.conf
STANDBY_IP=${s_host}
STANDBY_PORT=${s_port:-51820}
STANDBY_PUBKEY=${s_pk}
STANDBY_LOAD=0
STANDBY_MODE=pinned_conf
STANDBY_PINNED=1
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
            mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null
            if [ "$json_mode" = "--json" ]; then
                printf '{"status":"ok","pinned":true,"host":"%s.conf","ip":"%s","message":"Pinned %s.conf as Warm Standby."}\n' \
                    "$(jesc "$bname")" "$(jesc "$s_host")" "$(jesc "$bname")"
            else
                echo "📌 Pinned ${bname}.conf (${s_host}) as Warm Standby!"
            fi
            return 0
        fi
        if ! is_provider_automated; then
            [ "$json_mode" = "--json" ] && printf '{"status":"error","message":"Config profile %s not found in /etc/wgopilot/wg_config."}\n' "$(jesc "$raw_target")"
            return 1
        fi
    fi

    # 2. Automated Provider Mode: Direct server details supplied or lookup via lookup_city.sh
    PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")
    local def_port=$(sh "$PROVIDER_SCRIPT" get_default_port 2>/dev/null)
    [ -z "$def_port" ] && def_port="51820"
    local custom_port=$(get_config_value "WG_ENDPOINT_PORT" "")
    [ -n "$custom_port" ] && [ "$custom_port" != "0" ] && [ "$custom_port" != "auto" ] && def_port="$custom_port"

    local p_host=""
    local p_ip=""
    local p_port="${arg_port:-$def_port}"
    local p_pk=""
    local p_load="0"

    if [ -n "$arg_ip" ] && [ -n "$arg_pk" ]; then
        p_host="$raw_target"
        p_ip=$(resolve_domain_ip "$arg_ip")
        p_pk="$arg_pk"
        p_load=$("$PROVIDER_SCRIPT" get_server_load "$p_host" 2>/dev/null | tr -dc '0-9')
        [ -z "$p_load" ] && p_load="0"
    else
        # Resolve city, alias, Dedicated IP hostname, or individual server via lookup_city.sh
        local res_out=$(sh "${HELPERS_DIR}/lookup_city.sh" "$raw_target" 2>/dev/null)
        if [ -n "$res_out" ]; then
            local r_type=$(echo "$res_out" | grep '^TYPE=' | cut -d'=' -f2-)
            if [ "$r_type" = "SERVER_LIST" ]; then
                local iface="${INTERFACE:-$(detect_interface)}"
                local curr_ep=$(uci -q get network.${iface}.endpoint_host)
                local act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
                local first_line=$(echo "$res_out" | awk -F'|' -v curr="$curr_ep" -v ahost="$act_host" '
                    /^SERVERS_BEGIN$/ { in_s=1; next }
                    /^SERVERS_END$/ { in_s=0; exit }
                    in_s && NF >= 4 {
                        h=$1; ip=$2; ld=$3; pk=$4
                        if (h != "" && pk != "" && ip != curr && h != curr && h != ahost) {
                            printf "%s|%s|%s|%s\n", h, (ip != "" ? ip : h), (ld != "" ? ld : "0"), pk
                            exit
                        }
                    }
                ')
                if [ -n "$first_line" ]; then
                    p_host=$(echo "$first_line" | cut -d'|' -f1)
                    p_ip=$(echo "$first_line" | cut -d'|' -f2)
                    p_load=$(printf '%s' "$first_line" | cut -d'|' -f3 | tr -dc '0-9')
                    [ -z "$p_load" ] && p_load="0"
                    p_pk=$(echo "$first_line" | cut -d'|' -f4)
                fi
            else
                local ep=$(echo "$res_out" | grep '^ENDPOINT=' | cut -d'=' -f2-)
                p_pk=$(echo "$res_out" | grep '^PUBKEY=' | cut -d'=' -f2-)
                p_ip=$(echo "$res_out" | grep '^IP=' | cut -d'=' -f2-)
                p_host=$(echo "$res_out" | grep '^HOSTNAME=' | cut -d'=' -f2-)
                p_load=$(echo "$res_out" | grep '^LOAD=' | cut -d'=' -f2- | tr -dc '0-9')
                local ep_h=$(parse_endpoint_host "$ep")
                local ep_p=$(parse_endpoint_port "$ep")
                [ -z "$p_host" ] && p_host="${ep_h:-$raw_target}"
                [ -z "$p_ip" ] && p_ip=$(resolve_domain_ip "${ep_h:-$p_host}")
                [ -n "$ep_p" ] && p_port="$ep_p"
                if [ -z "$p_load" ] || [ "$p_load" = "0" ]; then
                    p_load=$("$PROVIDER_SCRIPT" get_server_load "$p_host" 2>/dev/null | tr -dc '0-9')
                fi
                [ -z "$p_load" ] && p_load="0"
            fi
        fi
    fi

    if [ -z "$p_host" ] || [ -z "$p_pk" ]; then
        if [ "$json_mode" = "--json" ]; then
            printf '{"status":"error","message":"Could not resolve server or public key for '\''%s'\''. Try a valid server hostname (e.g. us12802.nordvpn.com), city, or alias."}\n' "$(jesc "$raw_target")"
        else
            echo "❌ Could not resolve server or public key for '$raw_target'."
        fi
        return 1
    fi

    [ -z "$p_ip" ] && p_ip=$(resolve_domain_ip "$p_host")
    set_config_values \
        "STANDBY_PINNED=1" \
        "STANDBY_PIN_TARGET=${raw_target}" \
        "STANDBY_PIN_HOST=${p_host}" \
        "STANDBY_PIN_IP=${p_ip}" \
        "STANDBY_PIN_PORT=${p_port:-51820}" \
        "STANDBY_PIN_PUBKEY=${p_pk}"

    local _sb_tmp="${STANDBY_CONF}.tmp.$$"
    cat << EOF > "$_sb_tmp"
STANDBY_HOST=${p_host}
STANDBY_IP=${p_ip}
STANDBY_PORT=${p_port:-51820}
STANDBY_PUBKEY=${p_pk}
STANDBY_LOAD=${p_load:-0}
STANDBY_MODE=pinned
STANDBY_PINNED=1
STANDBY_PROVIDER=${PROVIDER:-nordvpn}
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
    mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null

    if [ "$json_mode" = "--json" ]; then
        printf '{"status":"ok","pinned":true,"pin_target":"%s","host":"%s","ip":"%s","load":"%s","message":"Pinned %s (%s) as Warm Standby."}\n' \
            "$(jesc "$raw_target")" "$(jesc "$p_host")" "$(jesc "$p_ip")" "$(jesc "${p_load:-0}")" "$(jesc "$p_host")" "$(jesc "$p_ip")"
    else
        echo "📌 Pinned ${p_host} (${p_ip}) as Warm Standby!"
    fi
    return 0
}

unpin_standby_peer() {
    local json_mode="$1"
    load_config
    set_config_values \
        "STANDBY_PINNED=0" \
        "STANDBY_PIN_TARGET=" \
        "STANDBY_PIN_HOST=" \
        "STANDBY_PIN_IP=" \
        "STANDBY_PIN_PORT=" \
        "STANDBY_PIN_PUBKEY="
    refresh_standby_peer "" "--force" >/dev/null 2>&1
    get_standby_info
    if [ "$json_mode" = "--json" ]; then
        printf '{"status":"ok","pinned":false,"host":"%s","ip":"%s","load":"%s","message":"Warm Standby returned to Auto-Follow mode (%s)."}\n' \
            "$(jesc "${STANDBY_HOST:-auto}")" "$(jesc "$STANDBY_IP")" "$(jesc "${STANDBY_LOAD:-0}")" "$(jesc "${STANDBY_HOST:-auto}")"
    else
        echo "🔄 Warm Standby unpinned and returned to Auto-Follow mode (${STANDBY_HOST:-auto})."
    fi
    return 0
}

# Replenish/Update the Warm Standby Peer in background (Gate-Mode, Custom-Config & Pin-Aware)
refresh_standby_peer() {
    local _force_flag="$2"
    local _lock_wait=0
    [ "$_force_flag" = "--force" ] && _lock_wait=10
    if type acquire_file_lock >/dev/null 2>&1; then
        if ! acquire_file_lock "standby_refresh" "$_lock_wait"; then
            [ "$_force_flag" = "--force" ] && return 1
            return 0
        fi
        _sb_arm_refresh_trap
    fi
    local _sb_rc=0
    _refresh_standby_peer_impl "$@" || _sb_rc=$?
    [ "${_SB_REFRESH_LOCK_HELD:-0}" = "1" ] && _sb_restore_refresh_trap
    return "$_sb_rc"
}

_refresh_standby_peer_impl() {
    load_config
    local _start_prov="${PROVIDER:-nordvpn}"
    local target_city="$1"
    local force_flag="$2"
    local iface="${INTERFACE:-$(detect_interface)}"
    local curr_ep=$(uci -q get network.${iface}.endpoint_host)
    local act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local act_prof=$(_sb_active_wg_profile)
    local act_city="${target_city:-$(get_active_session_var "ACTIVE_CITY")}"
    [ -z "$act_city" ] && act_city=$(get_active_session_var "ACTIVE_TARGET")
    [ -z "$act_city" ] && act_city=$(get_active_session_var "LAST_CITY")

    local is_pinned=$(get_config_value "STANDBY_PINNED" "0")
    local collision_override=0
    local collision_pin=""

    # 0. If user has Pinned a Standby Server/Config (e.g. Dedicated IP or preferred backup) and not forcing unpin:
    if [ "$is_pinned" = "1" ] && [ "$force_flag" != "--force" ]; then
        local pin_t=$(get_config_value "STANDBY_PIN_TARGET" "")
        local sb_cf=$(get_config_value "STANDBY_CONF_FILE" "")
        local pin_h=$(get_config_value "STANDBY_PIN_HOST" "")
        local is_col=0

        if ! is_provider_automated || [ "$(get_gate_select_mode)" = "custom" ] || [ -n "$act_prof" ] || { [ -n "$sb_cf" ] && [ -f "$sb_cf" ] && echo "$pin_t" | grep -qi '\.conf$'; }; then
            local active_bname="${act_prof##*/}"
            active_bname="${active_bname%.conf}"
            local pin_conf_bname=""
            if [ -n "$pin_t" ]; then
                pin_conf_bname="${pin_t#conf:}"
                pin_conf_bname=$(basename "$pin_conf_bname" .conf)
            elif [ -n "$sb_cf" ]; then
                pin_conf_bname=$(basename "$sb_cf" .conf)
            fi
            if [ -n "$pin_conf_bname" ] && [ "$pin_conf_bname" = "$active_bname" ]; then
                is_col=1
            elif [ -n "$sb_cf" ] && [ -f "$sb_cf" ] && [ -n "$curr_ep" ]; then
                local s_ep_h=$(parse_endpoint_host "$(parse_conf_value "$sb_cf" "Endpoint")")
                [ "$s_ep_h" = "$curr_ep" ] && is_col=1
            fi
            if [ $is_col -eq 1 ]; then
                collision_override=1
                collision_pin="${pin_t:-conf:${pin_conf_bname}.conf}"
            fi
        else
            local curr_host="${act_host:-$curr_ep}"
            local curr_city_norm=$(echo "${act_city}" | tr 'A-Z' 'a-z' | cut -d':' -f1 | cut -d'.' -f1 | sed 's/[^a-z0-9]//g')
            local pin_city_norm=$(echo "${pin_t:-$pin_h}" | tr 'A-Z' 'a-z' | cut -d':' -f1 | cut -d'.' -f1 | sed 's/[^a-z0-9]//g')
            if [ -n "$pin_h" ] && [ -n "$curr_host" ] && [ "$pin_h" = "$curr_host" ]; then
                is_col=1
            elif [ -n "$pin_h" ] && [ -n "$curr_ep" ] && [ "$pin_h" = "$curr_ep" ]; then
                is_col=1
            elif [ -n "$curr_city_norm" ] && [ -n "$pin_city_norm" ] && [ "$curr_city_norm" = "$pin_city_norm" ]; then
                is_col=1
            fi
            if [ $is_col -eq 1 ]; then
                collision_override=1
                collision_pin="${pin_t:-$pin_h}"
            fi
        fi

        if [ $is_col -eq 0 ]; then
            if ! is_provider_automated || [ "$(get_gate_select_mode)" = "custom" ] || [ -n "$act_prof" ] || { [ -n "$sb_cf" ] && [ -f "$sb_cf" ] && echo "$pin_t" | grep -qi '\.conf$'; }; then
                if [ -n "$sb_cf" ] && [ -f "$sb_cf" ]; then
                    local raw_ep=$(parse_conf_value "$sb_cf" "Endpoint")
                    local s_host=$(parse_endpoint_host "$raw_ep")
                    local s_port=$(parse_endpoint_port "$raw_ep")
                    local s_pk=$(parse_conf_value "$sb_cf" "PublicKey")
                    local s_name=$(basename "$sb_cf" .conf)
                    local _sb_tmp="${STANDBY_CONF}.tmp.$$"
                    cat << EOF > "$_sb_tmp"
STANDBY_HOST=${s_name}.conf
STANDBY_IP=${s_host}
STANDBY_PORT=${s_port:-51820}
STANDBY_PUBKEY=${s_pk}
STANDBY_LOAD=0
STANDBY_MODE=pinned_conf
STANDBY_PINNED=1
STANDBY_COLLISION_OVERRIDE=0
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
                    mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null
                    return 0
                fi
            else
                local pin_ip=$(get_config_value "STANDBY_PIN_IP" "")
                local pin_port=$(get_config_value "STANDBY_PIN_PORT" "51820")
                local pin_pk=$(get_config_value "STANDBY_PIN_PUBKEY" "")
                if [ -n "$pin_h" ] && [ -n "$pin_pk" ]; then
                    PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")
                    local pin_ld=$("$PROVIDER_SCRIPT" get_server_load "$pin_h" 2>/dev/null | tr -dc '0-9')
                    [ -z "$pin_ld" ] && pin_ld="0"
                    [ -z "$pin_ip" ] && pin_ip=$(resolve_domain_ip "$pin_h")
                    local _sb_tmp="${STANDBY_CONF}.tmp.$$"
                    cat << EOF > "$_sb_tmp"
STANDBY_HOST=${pin_h}
STANDBY_IP=${pin_ip}
STANDBY_PORT=${pin_port:-51820}
STANDBY_PUBKEY=${pin_pk}
STANDBY_LOAD=${pin_ld}
STANDBY_MODE=pinned
STANDBY_PINNED=1
STANDBY_COLLISION_OVERRIDE=0
STANDBY_PROVIDER=${PROVIDER:-nordvpn}
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
                    mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null
                    return 0
                elif [ -n "$pin_t" ]; then
                    pin_standby_peer "$pin_t" >/dev/null 2>&1 && return 0
                fi
            fi
        fi
    fi

    # 1. Custom / Static .conf Mode: Ensure STANDBY_CONF_FILE points to a distinct .conf profile
    if ! is_provider_automated || [ "$(get_gate_select_mode)" = "custom" ] || [ -n "$act_prof" ]; then
        local sb_cf=$(get_config_value "STANDBY_CONF_FILE" "")
        local active_bname="${act_prof##*/}"
        active_bname="${active_bname%.conf}"
        local need_pick=0
        if [ -z "$sb_cf" ] || [ ! -f "$sb_cf" ]; then
            need_pick=1
        else
            local sb_bname=$(basename "$sb_cf" .conf)
            local sb_ep_raw=$(parse_conf_value "$sb_cf" "Endpoint")
            local sb_ep_host=$(parse_endpoint_host "$sb_ep_raw")
            if [ "$sb_bname" = "$active_bname" ] || { [ -n "$curr_ep" ] && [ "$sb_ep_host" = "$curr_ep" ]; }; then
                need_pick=1
            fi
        fi

        if [ "$need_pick" -eq 1 ]; then
            local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
            local picked="" cf c_bname c_ep
            if [ -d "$pool_dir" ]; then
                while IFS= read -r cf; do
                    [ -f "$cf" ] || continue
                    c_bname=$(basename "$cf" .conf)
                    c_ep=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
                    [ "$c_bname" = "$active_bname" ] && continue
                    [ -n "$curr_ep" ] && [ "$c_ep" = "$curr_ep" ] && continue
                    picked="$cf"
                    break
                done <<EOF
$(find "$pool_dir" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | sort)
EOF
            fi
            if [ -z "$picked" ] && [ -d "$CONFIG_DIR" ]; then
                while IFS= read -r cf; do
                    [ -f "$cf" ] || continue
                    c_bname=$(basename "$cf" .conf)
                    c_ep=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
                    [ "$c_bname" = "$active_bname" ] && continue
                    [ -n "$curr_ep" ] && [ "$c_ep" = "$curr_ep" ] && continue
                    picked="$cf"
                    break
                done <<EOF
$(find "$CONFIG_DIR" -path "${CONFIG_DIR}/standby" -prune -o -path "*/inbound_server*" -prune -o -type f -name "*.conf" -print 2>/dev/null | sort)
EOF
            fi
            if [ -n "$picked" ]; then
                sb_cf="$picked"
                set_config_values "STANDBY_CONF_FILE=${sb_cf}" "STANDBY_PROFILE=$(basename "$sb_cf" .conf)"
            else
                sb_cf=""
            fi
        fi

        if [ -n "$sb_cf" ] && [ -f "$sb_cf" ]; then
            local raw_ep=$(parse_conf_value "$sb_cf" "Endpoint")
            local s_host=$(parse_endpoint_host "$raw_ep")
            local s_port=$(parse_endpoint_port "$raw_ep")
            local s_pk=$(parse_conf_value "$sb_cf" "PublicKey")
            local s_name=$(basename "$sb_cf" .conf)
            local _sb_tmp="${STANDBY_CONF}.tmp.$$"
            cat << EOF > "$_sb_tmp"
STANDBY_HOST=${s_name}.conf
STANDBY_IP=${s_host}
STANDBY_PORT=${s_port:-51820}
STANDBY_PUBKEY=${s_pk}
STANDBY_LOAD=0
STANDBY_MODE=custom
STANDBY_PINNED=${is_pinned:-0}
STANDBY_COLLISION_OVERRIDE=${collision_override:-0}
STANDBY_COLLISION_PIN=${collision_pin:-}
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
            mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null
            return 0
        fi
        rm -f "$STANDBY_CONF" 2>/dev/null
        return 0
    fi

    # 2. Automated Provider Mode: Adapt Standby Candidate to Gate Mode & Active City
    PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")
    local gate_mode=$(get_gate_select_mode)
    local def_port=$(sh "$PROVIDER_SCRIPT" get_default_port 2>/dev/null)
    [ -z "$def_port" ] && def_port="51820"
    local custom_port=$(get_config_value "WG_ENDPOINT_PORT" "")
    [ -n "$custom_port" ] && [ "$custom_port" != "0" ] && [ "$custom_port" != "auto" ] && def_port="$custom_port"

    local candidate_host=""
    local candidate_ip=""
    local candidate_port="$def_port"
    local candidate_pk=""
    local candidate_load="0"
    local candidate_city="$act_city"
    local parsed=""
    local act_ep_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
    local act_city_slug=$(printf '%s' "$act_city" | cut -d':' -f1 | tr 'A-Z' 'a-z' | tr ' _' '--' | tr -dc 'a-z0-9-')

    # Mode-Aware Step A1: In Provider Pool mode, select the geographically closest Regional City Pool (!= active city pool)
    if [ "$gate_mode" = "pool" ] && provider_supports_pools "${PROVIDER:-nordvpn}"; then
        if [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
            local top_pools=$(get_top_regional_city_pools "$act_city" "$act_ep_dom")
            local _pl_line
            for _pl_line in $(echo "$top_pools" | head -n 3 | tr ' ' '_'); do
                local alt_c=$(echo "$_pl_line" | cut -d'|' -f1)
                local act_cc=$(echo "$_pl_line" | cut -d'|' -f4)
                [ -z "$act_cc" ] && act_cc="us"
                [ -z "$alt_c" ] && continue
                local alt_cc_up=$(printf '%s' "$act_cc" | tr 'a-z' 'A-Z')
                local alt_res=$(GATE_SELECT="pool" sh "${HELPERS_DIR}/lookup_city.sh" "${alt_c}:${alt_cc_up}" 2>/dev/null)
                local alt_ep=$(echo "$alt_res" | sed -n 's/^ENDPOINT=//p')
                local alt_pk=$(echo "$alt_res" | sed -n 's/^PUBKEY=//p')
                local alt_hn=$(echo "$alt_res" | sed -n 's/^HOSTNAME=//p')
                local alt_ip=$(parse_endpoint_host "$alt_ep")
                local alt_ld=$(printf '%s\n' "$alt_res" | sed -n 's/^LOAD=//p' | head -n 1 | tr -dc '0-9')
                [ -z "$alt_ld" ] && alt_ld="0"
                if [ -n "$alt_hn" ] && [ -n "$alt_pk" ] && [ -n "$alt_ip" ]; then
                    parsed="${alt_hn}|${alt_ip}|${def_port}|${alt_pk}|${alt_ld:-0}|${alt_c}:${alt_cc_up}"
                    break
                fi
            done
        fi
        if [ -z "$parsed" ]; then
            local rec_pool_out=$("$PROVIDER_SCRIPT" get_recommended "" "" 20 2>/dev/null)
            if [ -n "$rec_pool_out" ]; then
                local cand_cities=$(echo "$rec_pool_out" | awk -v acity="$act_city_slug" '
                /^CITY=/ { city=substr($0, 6) }
                /^COUNTRY_CODE=/ { cc=tolower(substr($0, 14)) }
                /^---$/ {
                    cslug=tolower(city)
                    gsub(/[^a-z0-9]+/, "-", cslug)
                    gsub(/^-+|-+$/, "", cslug)
                    if (cslug != "" && cc != "" && cslug != acity && !seen[cslug ":" cc]++) {
                        printf "%s:%s\n", cslug, toupper(cc)
                    }
                    city=""; cc=""
                }')
                local _cc_pair
                for _cc_pair in $cand_cities; do
                    [ -z "$_cc_pair" ] && continue
                    local _c_slug="${_cc_pair%%:*}"
                    local _c_cc="${_cc_pair#*:}"
                    local alt_res=""
                    if [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
                        alt_res=$(GATE_SELECT="pool" sh "${HELPERS_DIR}/lookup_city.sh" "${_c_slug}:${_c_cc}" 2>/dev/null)
                    else
                        alt_res=$(sh "$PROVIDER_SCRIPT" get_city_pool "" "$_c_slug" "$_c_cc" 2>/dev/null)
                    fi
                    local alt_ep=$(echo "$alt_res" | sed -n 's/^ENDPOINT=//p' | head -n 1)
                    [ -z "$alt_ep" ] && alt_ep=$(echo "$alt_res" | sed -n 's/^IP=//p' | head -n 1)
                    local alt_pk=$(echo "$alt_res" | sed -n 's/^PUBKEY=//p' | head -n 1)
                    local alt_hn=$(echo "$alt_res" | sed -n 's/^HOSTNAME=//p' | head -n 1)
                    local alt_ip=$(parse_endpoint_host "$alt_ep")
                    local alt_ld=$(printf '%s\n' "$alt_res" | sed -n 's/^LOAD=//p' | head -n 1 | tr -dc '0-9')
                    [ -z "$alt_ld" ] && alt_ld="0"
                    if [ -n "$alt_hn" ] && [ -n "$alt_pk" ] && [ -n "$alt_ip" ] && [ "$alt_hn" != "$act_ep_dom" ] && [ "$alt_hn" != "$act_host" ] && [ "$alt_ip" != "$curr_ep" ]; then
                        parsed="${alt_hn}|${alt_ip}|${def_port}|${alt_pk}|${alt_ld:-0}|${_c_slug}:${_c_cc}"
                        break
                    fi
                done
            fi
        fi
    fi

    # Step A2 (Individual Server Mode or Pool Fallback): Query same-city server list for next lowest-load standalone server
    if [ -z "$parsed" ] && [ -n "$act_city" ] && [ "$act_city" != "custom" ] && [ "$act_city" != "saved" ] && [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
        local city_out=$(sh "${HELPERS_DIR}/lookup_city.sh" "$act_city" --list-servers 2>/dev/null)
        if [ -n "$city_out" ]; then
            local top_s_cache=$(echo "$city_out" | awk -F'|' '
                /^SERVERS_BEGIN$/ { in_s=1; next }
                /^SERVERS_END$/ { in_s=0; exit }
                in_s && NF >= 4 && c < 10 { print $1 "|" $2 "|" $3 "|" $4; c++ }
            ')
            if [ -n "$top_s_cache" ]; then
                {
                    printf '%s|%s|%s\n' "$(date +%s 2>/dev/null || echo 0)" "${PROVIDER:-nordvpn}" "$act_city"
                    printf '%s\n' "$top_s_cache"
                } > "${STANDBY_CANDS_CACHE}.tmp.$$" && mv -f "${STANDBY_CANDS_CACHE}.tmp.$$" "$STANDBY_CANDS_CACHE" 2>/dev/null
            fi
            parsed=$(echo "$city_out" | awk -F'|' -v curr="$curr_ep" -v ahost="$act_host" -v dport="$def_port" -v acity="$act_city" '
                /^SERVERS_BEGIN$/ { in_s=1; next }
                /^SERVERS_END$/ { in_s=0; exit }
                in_s && NF >= 4 {
                    h=$1; ip=$2; ld=$3; pk=$4
                    gsub(/[^0-9]/, "", ld)
                    if (h != "" && pk != "" && ip != curr && h != curr && h != ahost) {
                        printf "%s|%s|%s|%s|%s|%s\n", h, (ip != "" ? ip : h), dport, pk, (ld != "" ? ld : "0"), acity
                        exit
                    }
                }
            ')
        fi
    fi

    # Step B: Fallback to provider top recommended servers if city had no alternate gate
    if [ -z "$parsed" ]; then
        local rec_out=$("$PROVIDER_SCRIPT" get_recommended "" "" 10 2>/dev/null)
        parsed=$(echo "$rec_out" | awk -v curr="$curr_ep" -v ahost="$act_host" -v dport="$def_port" '
        /^HOSTNAME=/ { host=substr($0, 10); }
        /^IP=/ { ip=substr($0, 4); }
        /^PORT=/ { port=substr($0, 6); }
        /^PUBKEY=/ { pk=substr($0, 8); }
        /^LOAD=/ { load=substr($0, 6); gsub(/[^0-9]/, "", load); }
        /^CITY=/ { city=substr($0, 6); }
        /^COUNTRY_CODE=/ { cc=toupper(substr($0, 14)); }
        /^---$/ {
            if (host != "" && pk != "" && ip != curr && host != curr && host != ahost) {
                cslug=tolower(city); gsub(/[^a-z0-9]+/, "-", cslug); gsub(/^-+|-+$/, "", cslug);
                ctag=(cslug != "" && cc != "" ? cslug ":" cc : cslug);
                printf "%s|%s|%s|%s|%s|%s\n", host, (ip != "" ? ip : host), (dport != "" ? dport : (port ? port : "51820")), pk, (load ? load : "0"), ctag;
                exit;
            }
            host=""; ip=""; port=dport; pk=""; load="0"; city=""; cc="";
        }')
    fi

    if [ -n "$parsed" ]; then
        local _curr_prov=$(get_config_value "PROVIDER" "nordvpn" "$CONF_FILE")
        if [ "$_curr_prov" != "$_start_prov" ]; then
            syslog_wgopilot "warn" "STANDBY_ABORT" "Aborted standby write because PROVIDER changed in-flight (${_start_prov} -> ${_curr_prov})"
            debug_trace "STANDBY_REFRESH_ABORTED: start_prov=${_start_prov} curr_prov=${_curr_prov}"
            return 1
        fi
        candidate_host=$(echo "$parsed" | cut -d'|' -f1)
        candidate_ip=$(echo "$parsed" | cut -d'|' -f2)
        candidate_port=$(echo "$parsed" | cut -d'|' -f3)
        candidate_pk=$(echo "$parsed" | cut -d'|' -f4)
        candidate_load=$(printf '%s' "$parsed" | cut -d'|' -f5 | tr -dc '0-9')
        [ -z "$candidate_load" ] && candidate_load="0"
        local parsed_city=$(echo "$parsed" | cut -d'|' -f6)
        [ -n "$parsed_city" ] && candidate_city="$parsed_city"

        local _sb_tmp="${STANDBY_CONF}.tmp.$$"
        cat << EOF > "$_sb_tmp"
STANDBY_HOST=${candidate_host}
STANDBY_IP=${candidate_ip}
STANDBY_PORT=${candidate_port}
STANDBY_PUBKEY=${candidate_pk}
STANDBY_LOAD=${candidate_load}
STANDBY_MODE=${gate_mode}
STANDBY_CITY=${candidate_city}
STANDBY_PROVIDER=${PROVIDER:-nordvpn}
STANDBY_PINNED=${is_pinned:-0}
STANDBY_COLLISION_OVERRIDE=${collision_override:-0}
STANDBY_COLLISION_PIN=${collision_pin:-}
UPDATED_AT=$(date '+%Y-%m-%d %H:%M:%S')
EOF
        mv -f "$_sb_tmp" "$STANDBY_CONF" 2>/dev/null || rm -f "$_sb_tmp" 2>/dev/null
        return 0
    fi
    return 1
}

# Instant failover: swap to standby endpoint in < 1 second
instant_failover_swap() {
    local _from_ap=0
    [ "$1" = "--from-autopilot" ] || [ "${WGOPILOT_SWAP_CALLER:-}" = "autopilot" ] && _from_ap=1
    load_config
    local is_pinned=$(get_config_value "STANDBY_PINNED" "0")
    local pin_t=$(get_config_value "STANDBY_PIN_TARGET" "")
    local sb_cf=$(get_config_value "STANDBY_CONF_FILE" "")

    if [ "$is_pinned" = "1" ] && [ -n "$sb_cf" ] && [ -f "$sb_cf" ] && echo "$pin_t" | grep -qi '\.conf$'; then
        local sb_bname=$(basename "$sb_cf" .conf)
        if "${HELPERS_DIR}/config_picker.sh" --connect "$sb_cf" --silent; then
            [ "$_from_ap" -eq 0 ] && log_autopilot_event "STANDBY_SWAP" "$sb_bname" "Pinned Profile Failover" "/tmp/vpn_autopilot.log"
            return 0
        fi
    fi

    local curr_prof=$(_sb_active_wg_profile)
    if ! is_provider_automated || [ "$(get_gate_select_mode)" = "custom" ] || [ -n "$curr_prof" ]; then
        local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
        local candidates=""

        # Priority 1: Check Standby Pool directory for failover configs
        if [ -d "$pool_dir" ]; then
            candidates=$(find "$pool_dir" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | sort)
        fi

        if [ -n "$candidates" ]; then
            for cand_f in $candidates; do
                local cand_name=$(basename "$cand_f" .conf)
                # Skip currently active profile to avoid re-connecting to failed tunnel
                if [ "$cand_name" = "${curr_prof##*/}" ] || [ "$cand_name" = "$curr_prof" ]; then
                    continue
                fi

                if "${HELPERS_DIR}/config_picker.sh" --connect "$cand_f" --silent; then
                    [ "$_from_ap" -eq 0 ] && log_autopilot_event "STANDBY_SWAP" "$cand_name" "Standby Pool Failover" "/tmp/vpn_autopilot.log"
                    return 0
                fi
            done
        fi

        # Priority 2: Designated Standby config file
        local sb_file=$(get_config_value "STANDBY_CONF_FILE")
        local sb_name=$(get_config_value "STANDBY_PROFILE")
        if [ -n "$sb_file" ] && [ -f "$sb_file" ]; then
            local curr_file=""
            if [ -f "${CONFIG_DIR}/${curr_prof}.conf" ]; then
                curr_file="${CONFIG_DIR}/${curr_prof}.conf"
            elif [ -f "${CONFIG_DIR}/${curr_prof}" ]; then
                curr_file="${CONFIG_DIR}/${curr_prof}"
            else
                local c_base=$(basename "$curr_prof")
                curr_file=$(find "$CONFIG_DIR" -type f \( -iname "${c_base}.conf" -o -iname "${c_base}" \) 2>/dev/null | head -n1)
            fi
            if "${HELPERS_DIR}/config_picker.sh" --connect "$sb_file" --silent; then
                [ "$_from_ap" -eq 0 ] && log_autopilot_event "STANDBY_SWAP" "${sb_name:-$(basename "$sb_file" .conf)}" "Static Standby Swap" "/tmp/vpn_autopilot.log"
                if [ "$is_pinned" != "1" ] && [ -n "$curr_file" ] && [ -f "$curr_file" ]; then
                    set_config_values "STANDBY_CONF_FILE=${curr_file}" "STANDBY_PROFILE=${curr_prof}"
                fi
                return 0
            fi
        fi
        return 1
    fi

    get_standby_info

    if [ "$STANDBY_MODE" = "pinned_conf" ] && [ -n "$sb_cf" ] && [ -f "$sb_cf" ]; then
        if "${HELPERS_DIR}/config_picker.sh" --connect "$sb_cf" --silent; then
            [ "$_from_ap" -eq 0 ] && log_autopilot_event "STANDBY_SWAP" "$(basename "$sb_cf" .conf)" "Pinned Profile Swap" "/tmp/vpn_autopilot.log"
            return 0
        fi
    fi

    if [ -z "$STANDBY_IP" ] || [ -z "$STANDBY_PUBKEY" ]; then
        return 1
    fi

    # Guard against cross-provider standby contamination (e.g., Surfshark peer while PROVIDER=nordvpn)
    local act_prov="${PROVIDER:-nordvpn}"
    local _sb_mismatch=0
    if [ -n "$STANDBY_PROVIDER" ] && [ "$STANDBY_PROVIDER" != "$act_prov" ]; then
        _sb_mismatch=1
    else
        local _p _dom_pats _rest _dp
        for _p in $(list_available_providers); do
            [ "$_p" = "$act_prov" ] && continue
            _dom_pats=$(provider_cap "$_p" get_domain_pattern "")
            [ -z "$_dom_pats" ] && continue
            _rest=$(printf '%s' "$_dom_pats" | tr '|,\t' '   ')
            while [ -n "$_rest" ]; do
                _rest="${_rest#"${_rest%%[! ]*}"}"
                [ -z "$_rest" ] && break
                case "$_rest" in
                    *" "*) _dp="${_rest%% *}"; _rest="${_rest#* }" ;;
                    *)     _dp="$_rest"; _rest="" ;;
                esac
                [ -z "$_dp" ] || [ "$_dp" = "*" ] && continue
                case "$_dp" in
                    \**) ;;
                    .*) _dp="*${_dp}" ;;
                    *)  _dp="*.${_dp}" ;;
                esac
                # shellcheck disable=SC2254
                case "$STANDBY_HOST" in
                    $_dp)
                        _sb_mismatch=1
                        break 2
                        ;;
                esac
            done
        done
    fi
    if [ "$_sb_mismatch" = "1" ]; then
        syslog_wgopilot "warn" "STANDBY_BLOCKED" "Blocked cross-provider standby swap to ${STANDBY_HOST} (standby=${STANDBY_PROVIDER:-mismatch}, active=${act_prov})"
        debug_trace "STANDBY_SWAP_BLOCKED: host=${STANDBY_HOST} sb_prov=${STANDBY_PROVIDER:-mismatch} active_prov=${act_prov}"
        log_autopilot_event "FAILOVER_FAIL" "${STANDBY_HOST:-Standby}" "Blocked cross-provider standby (${STANDBY_PROVIDER:-mismatch} != ${act_prov})" "${PATH_AUTOPILOT_LOG:-/tmp/vpn_autopilot.log}"
        rm -f "$STANDBY_CONF" 2>/dev/null
        [ "${WGOPILOT_QA_SANDBOX:-0}" != "1" ] && (refresh_standby_peer >/dev/null 2>&1 &)
        return 1
    fi

    local target_host="${STANDBY_IP:-$STANDBY_HOST}"
    if [ "$STANDBY_MODE" = "pool" ]; then
        case "$STANDBY_HOST" in
            *.wg.nordhold.net|*.prod.surfshark.com|*.privacy.network)
                target_host="$STANDBY_HOST"
                ;;
        esac
    fi
    local swap_city="${STANDBY_CITY:-$(get_active_session_var "ACTIVE_CITY")}"

    if apply_endpoint_config "$target_host" "${STANDBY_PORT:-51820}" "$STANDBY_PUBKEY" "$STANDBY_HOST" "" "" "" "" "" "$STANDBY_HOST" "$swap_city" "${PROVIDER:-nordvpn}"; then
        case "$STANDBY_HOST" in
            *.wg.nordhold.net|*.prod.surfshark.com|*.privacy.network)
                set_config_value "LAST_ENDPOINT_DOMAIN" "$STANDBY_HOST"
                set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" "$STANDBY_HOST"
                persist_active_session
                ;;
        esac
        [ "$_from_ap" -eq 0 ] && log_autopilot_event "STANDBY_SWAP" "$STANDBY_HOST" "Instant Standby Swap (${STANDBY_MODE:-auto})" "/tmp/vpn_autopilot.log"
        (refresh_standby_peer "$swap_city" >/dev/null 2>&1 &)
        return 0
    fi

    return 1
}

standby_menu() {
    if ! is_provider_automated; then
        while true; do
            clear_screen
            local curr_prof=$(get_active_session_var "ACTIVE_PROFILE")
            local sb_prof=$(get_config_value "STANDBY_PROFILE")
            local sb_file=$(get_config_value "STANDBY_CONF_FILE")

            local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
            [ ! -d "$pool_dir" ] && mkdir -p "$pool_dir" 2>/dev/null
            local pool_confs=$(find "$pool_dir" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | sort)
            local pool_count=0
            [ -n "$pool_confs" ] && pool_count=$(echo "$pool_confs" | grep -c '\.conf$')

            hr
            echo "      ⚡  STANDBY & FAILOVER POOL ⚡      "
            hr
            echo " Mode    : 📁 Static .conf Failover"
            echo " Active  : ${curr_prof:-None} ⭐"
            if [ "$pool_count" -gt 0 ]; then
                echo " Standby : ⚡ Multi-Pool (${pool_count} confs)" | cut -c1-42
                echo " Status  : 🟢 ARMED (Sequence failover)"
            elif [ -n "$sb_prof" ] && [ -n "$sb_file" ] && [ -f "$sb_file" ]; then
                echo " Standby : ${sb_prof}.conf ⚡"
                echo " Status  : 🟢 ARMED (Auto-swap on stall)"
            else
                echo " Standby : ⚠️ NOT CONFIGURED"
                echo " Status  : 🔴 INACTIVE"
            fi
            if is_cron_job_active "autopilot.sh"; then
                echo " Autopilot: 🟢 ON"
            else
                echo " Autopilot: ⚪ OFF (Press W)"
            fi
            hr
            echo "Actions:"
            echo "  1) ⚡ Swap to Standby Now (Live)"
            echo "  2) 📁 Select Primary Standby Config"
            echo "  3) ➕ Add Config to Standby Pool"
            echo "  4) 📋 View / Manage Standby Pool"
            echo "  5) 🗑️  Clear Standby Config & Pool"
            echo "  W) ✈️  Autopilot Watchdog"
            echo "  N) 🔔 Notifications"
            echo_related_hint
            echo "  0) $(get_menu_exit_label)"
            echo_cockpit_exit
            hr
            printf "Option [0/q back, 1-5, W/N/J, 00, ?]: "
            local sb_opt=""
            if ! read_choice sb_opt; then return 0; fi
            case "$sb_opt" in
                \?|help|h|[hH])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "standby"
                    ;;
                1)
                    if confirm_prompt "Switch live tunnel to standby now?" "n"; then
                        if instant_failover_swap; then
                            echo "🎉 SUCCESS! Swapped to Standby config."
                        else
                            echo "❌ Swap failed. Check standby config."
                        fi
                    else
                        echo "⏩ Live swap cancelled."
                    fi
                    pause
                    ;;
                2)
                    sh "${CONFIG_HELPER:-${HELPERS_DIR}/config_picker.sh}" --assign-standby
                    ;;
                [wW])
                    launch_tool maint-autopilot
                    [ $? -eq 99 ] && return 99
                    ;;
                [nN])
                    launch_tool notif-engine
                    [ $? -eq 99 ] && return 99
                    ;;
                [jJ])
                    related_tools_menu standby "Warm Standby"
                    [ $? -eq 99 ] && return 99
                    ;;
                3)
                    clear_screen
                    hr
                    echo "   ➕  ADD CONFIGS TO STANDBY POOL ➕    "
                    hr
                    local idx=1
                    rm -f "$_SB_ADD_TMP"
                    local all_confs=$(find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null | sort)
                    while IFS= read -r cf; do
                        [ -z "$cf" ] && continue
                        echo "$cf" | grep -q "/standby/" && continue
                        local bname=$(basename "$cf" .conf)
                        local rel_dir=$(dirname "$cf" | sed "s|^${CONFIG_DIR}/||")
                        echo "${idx}|${cf}|${bname}" >> "$_SB_ADD_TMP"
                        printf "  %2d) %s (%s)\n" "$idx" "$bname" "$rel_dir"
                        idx=$((idx + 1))
                    done <<EOF
$all_confs
EOF
                    local tot=$((idx - 1))
                    if [ $tot -lt 1 ]; then
                        echo "⚠️ No configs found to add to standby pool."
                        pause
                        rm -f "$_SB_ADD_TMP"
                        continue
                    fi
                    hd
                    echo "Select config(s) to add:"
                    echo "  • Single : 1"
                    echo "  • Multi  : 1,3,4"
                    echo "  • Range  : 1-3"
                    echo "  • All    : all"
                    hr
                    printf "Selection [1-%d, multi, all, 0 cancel]: " "$tot"
                    local sel_in=""
                    if ! read_choice sel_in; then rm -f "$_SB_ADD_TMP"; return 0; fi
                    sel_in=$(echo "$sel_in" | tr -d ' ' | tr 'A-Z' 'a-z')

                    if [ -z "$sel_in" ] || [ "$sel_in" = "0" ] || [ "$sel_in" = "q" ]; then
                        echo "⏩ Operation cancelled."
                        rm -f "$_SB_ADD_TMP"
                        pause
                        continue
                    fi

                    # Ask Copy vs Move
                    echo ""
                    printf "Action [C) Copy (recommended) / M) Move]: "
                    local act_choice=""
                    if ! read_choice act_choice; then rm -f "$_SB_ADD_TMP"; return 0; fi
                    act_choice=$(echo "$act_choice" | tr 'A-Z' 'a-z')
                    local is_move=0
                    [ "$act_choice" = "m" ] || [ "$act_choice" = "move" ] && is_move=1

                    # Expand selections into a unique list of numbers
                    local chosen_numbers=""
                    if [ "$sel_in" = "all" ] || [ "$sel_in" = "*" ]; then
                        local n=1
                        while [ $n -le $tot ]; do
                            chosen_numbers="${chosen_numbers} $n"
                            n=$((n + 1))
                        done
                    else
                        local old_ifs="$IFS"
                        IFS=','
                        for part in $sel_in; do
                            if echo "$part" | grep -qE '^[0-9]+-[0-9]+$'; then
                                local r_start=$(echo "$part" | cut -d'-' -f1)
                                local r_end=$(echo "$part" | cut -d'-' -f2)
                                if [ "$r_start" -le "$r_end" ]; then
                                    local r=$r_start
                                    while [ $r -le $r_end ] && [ $r -le $tot ]; do
                                        chosen_numbers="${chosen_numbers} $r"
                                        r=$((r + 1))
                                    done
                                fi
                            elif echo "$part" | grep -qE '^[0-9]+$'; then
                                if [ "$part" -ge 1 ] && [ "$part" -le "$tot" ]; then
                                    chosen_numbers="${chosen_numbers} $part"
                                fi
                            fi
                        done
                        IFS="$old_ifs"
                    fi

                    local added_cnt=0
                    for num in $(echo "$chosen_numbers" | tr ' ' '\n' | sort -n -u); do
                        local add_f=$(grep "^${num}|" "$_SB_ADD_TMP" 2>/dev/null | cut -d'|' -f2)
                        local add_b=$(grep "^${num}|" "$_SB_ADD_TMP" 2>/dev/null | cut -d'|' -f3)
                        if [ -f "$add_f" ]; then
                            if [ $is_move -eq 1 ]; then
                                mv "$add_f" "${pool_dir}/${add_b}.conf"
                            else
                                cp "$add_f" "${pool_dir}/${add_b}.conf"
                            fi
                            chmod 600 "${pool_dir}/${add_b}.conf" 2>/dev/null || true
                            added_cnt=$((added_cnt + 1))
                        fi
                    done

                    if [ "$added_cnt" -gt 0 ]; then
                        if ! is_cron_job_active "autopilot.sh"; then
                            set_cron_job "autopilot.sh" "*/5 * * * * ${INSTALL_DIR}/helpers/autopilot.sh --silent"
                        fi
                        if [ $is_move -eq 1 ]; then
                            echo "✓ Moved ${added_cnt} config(s) to Standby Pool."
                        else
                            echo "✓ Copied ${added_cnt} config(s) to Standby Pool."
                        fi
                        echo "✓ Autopilot armed to sequence through pool."
                    else
                        echo "⚠️ No valid configs were selected."
                    fi
                    rm -f "$_SB_ADD_TMP"
                    pause
                    ;;
                4)
                    clear_screen
                    hr
                    echo "    📋  VIEW / MANAGE STANDBY POOL 📋    "
                    hr
                    echo "Standby Pool Configurations (standby/):"
                    if [ "$pool_count" -eq 0 ]; then
                        echo "  (No configs currently in Standby Pool)"
                        pause
                        continue
                    fi
                    local p_idx=1
                    rm -f "$_SB_DEL_TMP"
                    for cf in $pool_confs; do
                        local bname=$(basename "$cf" .conf)
                        echo "${p_idx}|${cf}|${bname}" >> "$_SB_DEL_TMP"
                        printf "  %2d) %s.conf ⚡\n" "$p_idx" "$bname"
                        p_idx=$((p_idx + 1))
                    done
                    local p_tot=$((p_idx - 1))
                    hr
                    printf "Enter # to remove [0/q back, 1-%d]: " "$p_tot"
                    local rm_idx=""
                    if ! read_choice rm_idx; then rm -f "$_SB_DEL_TMP"; return 0; fi
                    rm_idx=$(echo "$rm_idx" | tr -dc '0-9')
                    if [ -n "$rm_idx" ] && [ "$rm_idx" -gt 0 ] && [ "$rm_idx" -le "$p_tot" ]; then
                        local del_f=$(grep "^${rm_idx}|" "$_SB_DEL_TMP" 2>/dev/null | cut -d'|' -f2)
                        local del_b=$(grep "^${rm_idx}|" "$_SB_DEL_TMP" 2>/dev/null | cut -d'|' -f3)
                        if [ -n "$del_f" ] && { ! is_interactive_tty || confirm_prompt "Delete '${del_b}.conf' from Standby Pool?" "n"; }; then
                            rm -f "$del_f"
                            echo "✓ Removed ${del_b}.conf from Standby Pool."
                        else
                            echo "⏩ Cancelled."
                        fi
                    fi
                    rm -f "$_SB_DEL_TMP"
                    pause
                    ;;
                5)
                    if is_interactive_tty && ! confirm_prompt "Clear ALL standby pool profiles and disable failover?" "n"; then
                        echo "⏩ Cancelled."
                        pause
                        continue
                    fi
                    set_config_values "STANDBY_CONF_FILE=" "STANDBY_PROFILE="
                    if [ "$pool_count" -gt 0 ]; then
                        rm -f "${pool_dir}"/*.conf 2>/dev/null
                        echo "✓ Standby Pool cleared."
                    fi
                    echo "✓ Standby failover disabled."
                    pause
                    ;;
                00) return 99 ;;
                0|[qQ]) return 0 ;;
                *) ;;
            esac
        done
        return 0
    fi
    while true; do
        clear_screen
        get_standby_info
        local curr_host=$(uci -q get network.${INTERFACE}.endpoint_host)

        local sb_prov_lbl=$(title_case "$(get_config_value "PROVIDER" "${PROVIDER:-nordvpn}")" | cut -c1-29)
        hr
        echo "      ⚡  WARM STANDBY & FAILOVER ⚡      "
        hr
        echo "Provider : ${sb_prov_lbl}"
        echo "Active   : ${curr_host:-None}"
        if [ "$STANDBY_PINNED" = "1" ]; then
            echo "Mode     : 📌 PINNED ($(printf '%s' "${STANDBY_PIN_TARGET:-$STANDBY_HOST}" | cut -c1-19))"
        else
            echo "Mode     : 🔄 AUTO-FOLLOW (Active Gate)"
        fi
        if [ "$STANDBY_COLLISION_OVERRIDE" = "1" ]; then
            echo "Override : ⚠️ Primary active; temp alt"
        fi

        if [ -n "$STANDBY_HOST" ]; then
            echo "Standby  : ${STANDBY_HOST}" | cut -c1-42
            echo "Metrics  : ${STANDBY_IP} (Load: ${STANDBY_LOAD:-N/A}%)" | cut -c1-42
            echo "Status   : 🟢 READY (<1s swap)"
        else
            echo "Standby  : ⚠️ NOT PROVISIONED"
            echo "Status   : 🔴 INACTIVE"
        fi
        if is_cron_job_active "autopilot.sh"; then
            echo "Autopilot: 🟢 ON"
        else
            echo "Autopilot: ⚪ OFF (Press W)"
        fi
        hr
        echo "Actions:"
        echo "  1) ⚡ Swap to Standby Now (Live)"
        echo "  2) 🔄 Refresh Standby Peer"
        echo "  3) 📌 Pin Standby Server / City / IP"
        echo "  4) 🔓 Unpin Standby (Auto-Follow)"
        echo "  W) ✈️  Autopilot Watchdog"
        echo "  N) 🔔 Notifications"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-4, W/N/J, 00, ?]: "
        if ! read_choice S_OPT; then return 0; fi

        case "$S_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "standby"
                ;;
            1)
                if confirm_prompt "Switch live tunnel to standby now?" "n"; then
                    if instant_failover_swap; then
                        echo "🎉 SUCCESS! Instant swap done (< 1s)."
                    else
                        display_error_banner "Instant Failover Swap Failed" \
                            "No standby peer provisioned or handshake failed." \
                            "Select Option 2 to refresh standby candidate." \
                            "Verify private key in Key Manager ($(nav_hint keys))."
                    fi
                else
                    echo "⏩ Live swap cancelled."
                fi
                pause
                ;;
            2)
                echo "Querying provider for standby candidate..."
                if refresh_standby_peer; then
                    echo "✓ Standby peer updated successfully!"
                else
                    diagnose_network_health
                    display_error_banner "Standby Provisioning Failed" \
                        "Unable to retrieve candidates from provider API." \
                        "Check your router WAN internet connection." \
                        "Verify DNS resolution in Diagnostics ($(nav_hint diag))."
                fi
                pause
                ;;
            3)
                local pin_prov=$(get_config_value "PROVIDER" "${PROVIDER:-nordvpn}")
                local pin_prov_lbl=$(title_case "$pin_prov" | cut -c1-29)
                clear_screen
                hr
                echo "     📌  SELECT WARM STANDBY TARGET 📌    "
                hr
                echo "Provider : ${pin_prov_lbl}"
                local g_mode=$(get_gate_select_mode)
                local act_c=$(get_active_session_var "ACTIVE_CITY")
                [ -z "$act_c" ] && act_c=$(get_active_session_var "ACTIVE_TARGET")
                local act_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
                rm -f "$_SB_PIN_TMP"
                local p_idx=0
                echo "  A) 🔄 Auto-Follow (Recommended)"
                if [ "$g_mode" = "pool" ] && provider_supports_pools "${PROVIDER:-nordvpn}"; then
                    hd
                    echo "Top 5 Closest Regional City Pools:"
                    local p_lines=$(get_top_regional_city_pools "$act_c" "$act_dom")
                    local old_ifs="$IFS"
                    IFS='
'
                    for pl in $p_lines; do
                        [ -z "$pl" ] && continue
                        p_idx=$((p_idx + 1))
                        local c_dns=$(echo "$pl" | cut -d'|' -f1)
                        local c_name=$(echo "$pl" | cut -d'|' -f2)
                        local c_cc=$(echo "$pl" | cut -d'|' -f4)
                        local c_cc_up=$(printf '%s' "$c_cc" | tr 'a-z' 'A-Z')
                        local t_val="${c_dns}:${c_cc_up}"
                        [ "${PROVIDER:-nordvpn}" = "nordvpn" ] && t_val="${c_dns}.${c_cc}.wg.nordhold.net"
                        echo "${p_idx}|${t_val}" >> "$_SB_PIN_TMP"
                        printf "  %d) 🌐 %s Pool (%s)\n" "$p_idx" "$c_name" "$c_cc_up" | cut -c1-42
                    done
                    IFS="$old_ifs"
                else
                    hd
                    echo "Top Standalone Servers (Active City):"
                    get_standby_candidates_json >/dev/null 2>&1
                    if [ -f "$STANDBY_CANDS_CACHE" ]; then
                        local curr_e=$(uci -q get network.${INTERFACE}.endpoint_host)
                        local act_h=$(get_active_session_var "ACTIVE_HOSTNAME")
                        local old_ifs="$IFS"
                        IFS='
'
                        for sl in $(tail -n +2 "$STANDBY_CANDS_CACHE" 2>/dev/null); do
                            [ -z "$sl" ] && continue
                            local s_h=$(echo "$sl" | cut -d'|' -f1)
                            local s_ip=$(echo "$sl" | cut -d'|' -f2)
                            local s_ld=$(printf '%s' "$sl" | cut -d'|' -f3 | tr -dc '0-9')
                            s_ld="${s_ld:-0}"
                            [ -z "$s_h" ] && continue
                            [ "$s_h" = "$act_h" ] || [ "$s_h" = "$curr_e" ] || [ "$s_ip" = "$curr_e" ] && continue
                            p_idx=$((p_idx + 1))
                            echo "${p_idx}|${s_h}" >> "$_SB_PIN_TMP"
                            printf "  %d) ⚡ %s (%s%%)\n" "$p_idx" "$s_h" "${s_ld:-0}" | cut -c1-42
                            [ "$p_idx" -ge 5 ] && break
                        done
                        IFS="$old_ifs"
                    fi
                fi
                hd
                echo "  C) ✏️  Custom Host / Static/Dedicated IP"
                hr
                printf "Choice [1-%d, A/C, 0/q cancel]: " "$p_idx"
                if ! read_choice PIN_SEL; then rm -f "$_SB_PIN_TMP"; return 0; fi
                PIN_SEL=$(echo "$PIN_SEL" | awk '{print $1}')
                case "$PIN_SEL" in
                    0|[qQ]|"")
                        echo "⏩ Selection cancelled."
                        ;;
                    [aA])
                        unpin_standby_peer
                        ;;
                    [cC])
                        echo ""
                        echo "Enter server hostname, Static/Dedicated"
                        echo "IP, city (e.g. atlanta), or alias (mia):"
                        printf "Standby Target [0/q cancel]: "
                        if ! read_choice PIN_IN; then rm -f "$_SB_PIN_TMP"; return 0; fi
                        PIN_IN=$(echo "$PIN_IN" | awk '{print $1}')
                        if [ -n "$PIN_IN" ] && [ "$PIN_IN" != "0" ] && [ "$PIN_IN" != "q" ]; then
                            pin_standby_peer "$PIN_IN"
                        else
                            echo "⏩ Pinning cancelled."
                        fi
                        ;;
                    *)
                        if echo "$PIN_SEL" | grep -qE '^[0-9]+$' && [ "$PIN_SEL" -ge 1 ] && [ "$PIN_SEL" -le "$p_idx" ]; then
                            local chosen_t=$(grep "^${PIN_SEL}|" "$_SB_PIN_TMP" 2>/dev/null | cut -d'|' -f2)
                            [ -n "$chosen_t" ] && pin_standby_peer "$chosen_t"
                        else
                            pin_standby_peer "$PIN_SEL"
                        fi
                        ;;
                esac
                rm -f "$_SB_PIN_TMP"
                pause
                ;;
            4)
                unpin_standby_peer
                pause
                ;;
            [wW])
                launch_tool maint-autopilot
                [ $? -eq 99 ] && return 99
                ;;
            [nN])
                launch_tool notif-engine
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu standby "Warm Standby"
                [ $? -eq 99 ] && return 99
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
    --swap|swap)
        instant_failover_swap "$2"
        exit $?
        ;;
    --refresh|refresh)
        refresh_standby_peer "$2" "$3"
        exit $?
        ;;
    --candidates-json|--candidates|candidates)
        _fast=""
        shift
        while [ $# -gt 0 ]; do
            [ "$1" = "--fast" ] && _fast="--fast"
            shift
        done
        get_standby_candidates_json "$_fast"
        printf '{"mode_type":"%s","candidates":%s}\n' "$(jesc "$SB_MODE_TYPE")" "${SB_CANDIDATES_JSON:-[]}"
        exit 0
        ;;
    --pin|pin)
        _t=""
        _ip=""
        _pk=""
        _port=""
        _json=""
        shift
        while [ $# -gt 0 ]; do
            case "$1" in
                --json) _json="--json" ;;
                *)
                    if [ -z "$_t" ]; then _t="$1"
                    elif [ -z "$_ip" ]; then _ip="$1"
                    elif [ -z "$_pk" ]; then _pk="$1"
                    elif [ -z "$_port" ]; then _port="$1"
                    fi
                    ;;
            esac
            shift
        done
        pin_standby_peer "$_t" "$_ip" "$_pk" "$_port" "$_json"
        exit $?
        ;;
    --pin-json)
        pin_standby_peer "$2" "$3" "$4" "$5" "--json"
        exit $?
        ;;
    --unpin|unpin)
        _json=""
        shift
        while [ $# -gt 0 ]; do
            [ "$1" = "--json" ] && _json="--json"
            shift
        done
        unpin_standby_peer "$_json"
        exit $?
        ;;
    --unpin-json)
        unpin_standby_peer "--json"
        exit $?
        ;;
    *)
        standby_menu
        exit $?
        ;;
esac

