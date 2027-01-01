#!/bin/sh
# ==============================================================================
# Provider Module: NordVPN API Adapter
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

API_BASE="https://api.nordvpn.com/v1"
CACHE_TTL=300

# 1. Fetch raw country list
api_get_countries_json() {
    "$FETCH_HELPER" "${API_BASE}/servers/countries"
}

# Helper: Map generic wgopilot server group to NordVPN legacy identifier
map_server_group() {
    local g=$(echo "$1" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$g" in
        p2p) echo "legacy_p2p" ;;
        double_vpn|double|multihop) echo "legacy_double_vpn" ;;
        onion|tor) echo "legacy_onion_over_vpn" ;;
        dedicated) echo "legacy_dedicated_ip" ;;
        standard|*) echo "legacy_standard" ;;
    esac
}

# 2. Get recommendations by filter (country_id, city_id, or hostname)
# Usage: api_get_recommended [filter_key] [filter_val] [limit] [group]
api_get_recommended() {
    local f_key="$1"
    local f_val="$2"
    local limit="${3:-1}"
    local grp_in="${4:-${SERVER_GROUP:-standard}}"
    local leg_grp=$(map_server_group "$grp_in")
    local cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
    local c_json="${cache_dir}/countries.json"

    # Support shorthand 1-arg call: api_get_recommended <city_or_cc> "" <limit>
    if [ -n "$f_key" ] && [ -z "$f_val" ] && [ "$f_key" != "country_id" ] && [ "$f_key" != "city_id" ] && [ "$f_key" != "hostname" ]; then
        if echo "$f_key" | grep -qE '^[a-zA-Z]{2}$'; then
            f_val="$f_key"
            f_key="country_id"
        else
            f_val="$f_key"
            f_key="city_id"
        fi
    fi

    # Resolve string city name (e.g. charlotte, atlanta) via city server list & RAM cache
    if [ "$f_key" = "city_id" ] && [ -n "$f_val" ] && ! echo "$f_val" | grep -qE '^[0-9]+$'; then
        local city_lc=$(echo "$f_val" | tr 'A-Z' 'a-z' | tr -dc 'a-z0-9_-')
        local cid="" cc_code=""
        if [ -s "$c_json" ]; then
            local cm=$(awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$c_json" | awk -v city="\"dns_name\":\"$city_lc\"" '
                /"cities":\[/ {
                    curr_cid = ""; curr_cc = ""
                    if (match($0, /^\{"id":[^,]+/)) { curr_cid = substr($0, 7, RLENGTH - 6); gsub(/"/, "", curr_cid) }
                    if (match($0, /"code":"[A-Z]+"/)) { curr_cc = substr($0, RSTART + 8, RLENGTH - 9) }
                }
                $0 ~ city && curr_cid != "" { printf "%s|%s\n", curr_cid, tolower(curr_cc); exit }
            ')
            cid=$(echo "$cm" | cut -d'|' -f1)
            cc_code=$(echo "$cm" | cut -d'|' -f2)
        fi
        local city_rows=""
        if [ -n "$cid" ]; then
            city_rows=$(api_get_servers_by_city "$cid" "$city_lc" "$grp_in" 2>/dev/null)
        fi
        if [ -z "$city_rows" ] && ls "${cache_dir}"/nord_servers_*_"${leg_grp}".txt >/dev/null 2>&1; then
            city_rows=$(awk -F'|' -v c="$city_lc" '$1 == c { printf "%s|%s|%s|%s\n", $2, $3, $4, $5 }' "${cache_dir}"/nord_servers_*_"${leg_grp}".txt 2>/dev/null | sort -t'|' -k3,3n)
        fi
        if [ -n "$city_rows" ]; then
            printf '%s\n' "$city_rows" | awk -F'|' -v lim="$limit" -v city="$city_lc" -v cc="${cc_code:-us}" '
                NF >= 4 && $1 != "" && $4 != "" {
                    printf "HOSTNAME=%s\nIP=%s\nPORT=51820\nPUBKEY=%s\nLOAD=%s\nCITY=%s\nCOUNTRY_CODE=%s\n---\n", $1, ($2 != "" ? $2 : $1), $4, ($3 != "" ? $3 : 0), city, cc
                    count++
                    if (count >= lim) exit
                }
            '
            return 0
        fi
    fi

    # Resolve 2-letter ISO country code (e.g. us -> 228) for NordVPN numeric country_id filter
    local req_cid=""
    if [ "$f_key" = "country_id" ] && [ -n "$f_val" ]; then
        if echo "$f_val" | grep -qE '^[0-9]+$'; then
            req_cid="$f_val"
        elif [ -s "$c_json" ]; then
            local cc_up=$(echo "$f_val" | tr 'a-z' 'A-Z' | tr -dc 'A-Z')
            req_cid=$(awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$c_json" | awk -v cc="\"code\":\"$cc_up\"" '
                /"cities":\[/ && $0 ~ cc {
                    if (match($0, /^\{"id":[^,]+/)) {
                        cid = substr($0, 7, RLENGTH - 6); gsub(/"/, "", cid); print cid; exit
                    }
                }
            ')
            [ -n "$req_cid" ] && f_val="$req_cid"
        fi
    fi

    local query="filters[servers_technologies][identifier]=wireguard_udp&limit=${limit}"

    if [ "$f_key" != "hostname" ]; then
        [ -n "$leg_grp" ] && query="${query}&filters[servers_groups][identifier]=${leg_grp}"
    fi

    if [ -n "$f_key" ] && [ -n "$f_val" ]; then
        case "$f_key" in
            country_id) echo "$f_val" | grep -qE '^[0-9]+$' && query="${query}&filters[country_id]=${f_val}" ;;
            city_id)    echo "$f_val" | grep -qE '^[0-9]+$' && query="${query}&filters[city_id]=${f_val}" ;;
            hostname)   query="${query}&filters[hostname]=${f_val}" ;;
        esac
    fi

    local rec_json=$("$FETCH_HELPER" "${API_BASE}/servers/recommendations?${query}" 2>/dev/null)
    local parsed_out=""
    if [ -n "$rec_json" ]; then
        parsed_out=$(printf '%s\n' "$rec_json" | sed 's/,"station":/\n"station":/g' | awk -v lim="$limit" '
        /"station":"/ && /"hostname":"/ {
            station = $0; sub(/.*"station":"/, "", station); sub(/".*/, "", station);
            host = $0; sub(/.*"hostname":"/, "", host); sub(/".*/, "", host);
            load = $0; sub(/.*"load":/, "", load); sub(/[,}].*/, "", load);
            if (load !~ /^[0-9]+$/) load = "0";
            pubkey = "";
            if (match($0, /"public_key"[^}]*"value":"[^"]*"/)) {
                pk_str = substr($0, RSTART, RLENGTH);
                sub(/.*"value":"/, "", pk_str);
                sub(/".*/, "", pk_str);
                pubkey = pk_str;
            }
            s_cc = "";
            if (match($0, /"country":\{"id":[0-9]+,"name":"[^"]*","code":"[^"]*"/)) {
                cc_str = substr($0, RSTART, RLENGTH);
                sub(/.*"code":"/, "", cc_str);
                sub(/".*/, "", cc_str);
                s_cc = cc_str;
            }
            s_city = "";
            if (match($0, /"city":\{[^}]*"name":"[^"]*"/)) {
                ct_str = substr($0, RSTART, RLENGTH);
                sub(/.*"name":"/, "", ct_str);
                sub(/".*/, "", ct_str);
                s_city = ct_str;
            }
            if (host != "" && pubkey != "") {
                printf "HOSTNAME=%s\nIP=%s\nPORT=51820\nPUBKEY=%s\nLOAD=%s\nCITY=%s\nCOUNTRY_CODE=%s\n---\n", host, (station != "" ? station : host), pubkey, load, s_city, s_cc;
                count++;
                if (count >= lim) exit;
            }
        }')
    fi

    if [ -n "$parsed_out" ]; then
        printf '%s\n' "$parsed_out"
        return 0
    fi

    # Offline / API-unreachable fallback: select lowest-load servers from local RAM cache
    local cache_glob="${cache_dir}/nord_servers_${req_cid:-*}_${leg_grp}.txt"
    if ls $cache_glob >/dev/null 2>&1; then
        local cached_rows=$(awk -F'|' 'NR > 1 && $2 != "" && $5 != "" { printf "%s|%s|%s|%s|%s\n", $1, $2, $3, ($4 != "" ? $4 : 50), $5 }' $cache_glob 2>/dev/null | sort -t'|' -k4,4n)
        if [ -n "$cached_rows" ]; then
            printf '%s\n' "$cached_rows" | awk -F'|' -v lim="$limit" '
                NF >= 5 {
                    cc = substr($2, 1, 2)
                    printf "HOSTNAME=%s\nIP=%s\nPORT=51820\nPUBKEY=%s\nLOAD=%s\nCITY=%s\nCOUNTRY_CODE=%s\n---\n", $2, ($3 != "" ? $3 : $2), $5, $4, $1, cc
                    count++
                    if (count >= lim) exit
                }
            '
            return 0
        fi
    fi
    return 1
}

# Helper: resolve 2-letter ISO country code to numeric NordVPN country_id
_nord_resolve_numeric_cid() {
    local cc_in="$1"
    if echo "$cc_in" | grep -qE '^[0-9]+$'; then
        echo "$cc_in"
        return 0
    fi
    local cc_up=$(printf '%s' "$cc_in" | tr -d '\r ' | tr 'a-z' 'A-Z')
    [ -z "$cc_up" ] && return 1
    local cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
    local c_json="${cache_dir}/countries.json"
    [ ! -s "$c_json" ] && c_json="${cache_dir}/countries_nordvpn.json"
    if [ ! -s "$c_json" ] && [ -n "$FETCH_HELPER" ] && [ -x "$FETCH_HELPER" ]; then
        mkdir -p "$cache_dir" 2>/dev/null
        local tmp_c="${cache_dir}/countries_nordvpn.json.tmp.$$"
        if api_get_countries_json > "$tmp_c" 2>/dev/null && \
           _provider_is_valid_json_file "$tmp_c" "raw" && \
           grep -q '"code":"' "$tmp_c" 2>/dev/null; then
            mv -f "$tmp_c" "${cache_dir}/countries_nordvpn.json" 2>/dev/null
        else
            rm -f "$tmp_c" 2>/dev/null
        fi
        c_json="${cache_dir}/countries_nordvpn.json"
    fi
    if [ -s "$c_json" ]; then
        awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$c_json" | awk -v cc="\"code\":\"${cc_up}\"" '$0 ~ cc && match($0, /^\{"id":[0-9]+/) { print substr($0, 7, RLENGTH - 6); exit }'
    fi
}

_nord_file_age() {
    local _cf="$1" _def="${2:-999999}" _now="" _mt=""
    _now=$(date +%s 2>/dev/null | tr -dc '0-9')
    if command -v wgp_file_mtime >/dev/null 2>&1; then
        _mt=$(wgp_file_mtime "$_cf" 2>/dev/null | tr -dc '0-9')
    else
        _mt=$(date -r "$_cf" +%s 2>/dev/null | tr -dc '0-9')
        if [ -z "$_mt" ] && command -v stat >/dev/null 2>&1; then
            _mt=$(stat -c %Y "$_cf" 2>/dev/null | tr -dc '0-9')
        fi
    fi
    if [ -n "$_now" ] && [ -n "$_mt" ] && [ "$_now" -ge "$_mt" ] 2>/dev/null; then
        echo $((_now - _mt))
        return 0
    fi
    echo "$_def"
    return 1
}

_nord_try_refresh_lock() {
    local _lk="$1" _lpid="" _lage=0
    mkdir -p "$(dirname "$_lk")" 2>/dev/null
    if mkdir "$_lk" 2>/dev/null; then
        return 0
    fi
    [ -f "${_lk}/pid" ] && read -r _lpid < "${_lk}/pid" 2>/dev/null
    _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
    _lage=$(_nord_file_age "$_lk" 0)
    if { [ -n "$_lpid" ] && ! kill -0 "$_lpid" 2>/dev/null; } || [ "${_lage:-0}" -gt 120 ] 2>/dev/null; then
        rm -rf "$_lk" 2>/dev/null
        mkdir "$_lk" 2>/dev/null && return 0
    fi
    return 1
}

_nord_refresh_servers_cache() {
    local srv_cache="$1"
    local country_id="$2"
    local leg_grp="$3"
    local cache_dir="$4"
    local now_ts="${5:-$(date +%s 2>/dev/null || echo 0)}"
    local url="${API_BASE}/servers?filters[servers_technologies][identifier]=wireguard_udp&filters[servers_groups][identifier]=${leg_grp}&filters[country_id]=${country_id}&limit=5000"
    local tmp_cache="${srv_cache}.tmp.$$"
    {
        printf '#TS=%s\n' "$now_ts"
        "$FETCH_HELPER" "$url" 2>/dev/null | sed 's/,"station":/\n"station":/g' | awk '
        /"station":"/ && /"hostname":"/ {
            station = $0; sub(/.*"station":"/, "", station); sub(/".*/, "", station);
            host = $0; sub(/.*"hostname":"/, "", host); sub(/".*/, "", host);
            load = $0; sub(/.*"load":/, "", load); sub(/[,}].*/, "", load);
            if (load !~ /^[0-9]+$/) load = "0";
            city = "";
            if (match($0, /"dns_name":"[^"]*"/)) {
                c_str = substr($0, RSTART, RLENGTH);
                sub(/.*"dns_name":"/, "", c_str);
                sub(/".*/, "", c_str);
                city = c_str;
            }
            pubkey = "";
            if (match($0, /"public_key"[^}]*"value":"[^"]*"/)) {
                pk_str = substr($0, RSTART, RLENGTH);
                sub(/.*"value":"/, "", pk_str);
                sub(/".*/, "", pk_str);
                pubkey = pk_str;
            }
            if (city != "" && host != "" && station != "" && pubkey != "") {
                printf "%s|%s|%s|%s|%s\n", city, host, station, load, pubkey
            }
        }'
    } > "$tmp_cache"
    if [ "$(wc -l < "$tmp_cache" 2>/dev/null | tr -dc '0-9')" -gt 1 ] 2>/dev/null; then
        mv -f "$tmp_cache" "$srv_cache" 2>/dev/null
        # Evict stale NordVPN country/group caches (> 24h old) so /tmp RAM never accumulates old countries/groups
        for _old_c in "${cache_dir}"/nord_servers_*.txt; do
            [ -f "$_old_c" ] || continue
            [ "$_old_c" = "$srv_cache" ] && continue
            _old_ts=$(head -n 1 "$_old_c" 2>/dev/null | sed -n 's/^#TS=//p' | tr -dc '0-9')
            if [ -n "$_old_ts" ] && [ "$now_ts" -gt 1000000 ] && [ $((now_ts - _old_ts)) -gt 86400 ] 2>/dev/null; then
                rm -f "$_old_c" 2>/dev/null
            fi
        done
    else
        rm -f "$tmp_cache" 2>/dev/null
    fi
}

# 3. Get all servers in a city with current load % and WireGuard public key
# Usage: api_get_servers_by_city <country_id> <city_dns_name> [group]
api_get_servers_by_city() {
    local country_id="$1"
    local city_dns="$2"
    local grp_in="${3:-${SERVER_GROUP:-standard}}"
    local leg_grp=$(map_server_group "$grp_in")

    [ -z "$country_id" ] && return 1
    if ! echo "$country_id" | grep -qE '^[0-9]+$'; then
        local _num_cid=$(_nord_resolve_numeric_cid "$country_id")
        [ -n "$_num_cid" ] && country_id="$_num_cid"
    fi
    echo "$country_id" | grep -qE '^[0-9]+$' || return 1
    local cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
    mkdir -p "$cache_dir" 2>/dev/null
    local srv_cache="${cache_dir}/nord_servers_${country_id}_${leg_grp}.txt"
    local now_ts=$(date +%s 2>/dev/null || echo 0)

    if [ "${WGOPILOT_FORCE_REFRESH:-0}" != "1" ] && [ -s "$srv_cache" ] && awk 'NR==2{ok=1;exit} END{exit !ok}' "$srv_cache" 2>/dev/null; then
        local file_ts="" _srv_age=999999
        file_ts=$(head -n 1 "$srv_cache" 2>/dev/null | sed -n 's/^#TS=//p' | tr -dc '0-9')
        if [ -n "$file_ts" ] && [ "$now_ts" -ge "$file_ts" ] 2>/dev/null; then
            _srv_age=$((now_ts - file_ts))
        else
            _srv_age=$(_nord_file_age "$srv_cache" 999999)
        fi
        if [ "${_srv_age:-0}" -ge "$CACHE_TTL" ] 2>/dev/null; then
            local _lock="${cache_dir}/.refresh_nordvpn.lock"
            if _nord_try_refresh_lock "$_lock"; then
                (
                    (
                        trap 'rm -rf "$_lock" 2>/dev/null' EXIT INT TERM HUP
                        sh -c 'echo $PPID' > "${_lock}/pid" 2>/dev/null
                        _nord_refresh_servers_cache "$srv_cache" "$country_id" "$leg_grp" "$cache_dir" "$now_ts" >/dev/null 2>&1
                    ) </dev/null >/dev/null 2>&1 &
                )
            fi
        fi
    else
        _nord_refresh_servers_cache "$srv_cache" "$country_id" "$leg_grp" "$cache_dir" "$now_ts"
    fi

    [ -s "$srv_cache" ] || return 1
    awk -F'|' -v c="$city_dns" '$1 == c { printf "%s|%s|%s|%s\n", $2, $3, $4, $5 }' "$srv_cache" | sort -t'|' -k3,3n
}

# 4. Lookup a specific server ID (e.g. us10452)
api_get_server_by_id() {
    local s_id="$1"
    case "$s_id" in
        *.nordvpn.com) local full_host="$s_id" ;;
        *) local full_host="${s_id}.nordvpn.com" ;;
    esac
    api_get_recommended "hostname" "$full_host" 1
}

# 5. Query server load for an active endpoint (supports IP or hostname)
# Streams lightweight recommendation payload (<4 KB) instead of buffering 386 KB in shell RAM
api_get_server_load() {
    local target="$1"
    local q_host=$(echo "$target" | tr -d '\r ' | tr 'A-Z' 'a-z' | cut -d':' -f1)
    local sb_conf="/tmp/wgopilot_standby.conf"
    if [ -n "$q_host" ] && [ -f "$sb_conf" ]; then
        local sb_h=$(grep -E '^(STANDBY_HOST|HOST)=' "$sb_conf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r ' | tr 'A-Z' 'a-z')
        local sb_ip=$(grep -E '^(STANDBY_IP|IP)=' "$sb_conf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r ')
        if [ "$q_host" = "$sb_h" ] || [ "$q_host" = "$sb_ip" ]; then
            local sb_ld=$(grep -E '^(STANDBY_LOAD|LOAD)=' "$sb_conf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -dc '0-9')
            if [ -n "$sb_ld" ] && [ "$sb_ld" -gt 0 ] 2>/dev/null; then
                echo "$sb_ld"
                return 0
            fi
        fi
    fi

    # Resolve IPv4, pool domain, or empty target to backend server hostname via RAM cache / active session
    case "$q_host" in
        ""|*.wg.nordhold.net|[0-9]*.[0-9]*.[0-9]*.[0-9])
            local lookup_ip="" sess_h="" sf=""
            if echo "$q_host" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
                lookup_ip="$q_host"
            else
                for sf in /tmp/wgopilot_session /etc/wgopilot_session; do
                    [ -f "$sf" ] || continue
                    lookup_ip=$(grep '^ACTIVE_IP=' "$sf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '"\r ')
                    [ -n "$lookup_ip" ] && break
                done
                [ -z "$lookup_ip" ] && lookup_ip=$(uci -q get network.${INTERFACE:-wgopilot}.endpoint_host 2>/dev/null)
            fi
            if [ -n "$lookup_ip" ] && ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                sess_h=$(awk -F'|' -v ip="$lookup_ip" 'NR > 1 && $3 == ip && $2 != "" { print $2; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null | tr 'A-Z' 'a-z')
            fi
            if [ -z "$sess_h" ]; then
                for sf in /tmp/wgopilot_session /etc/wgopilot_session; do
                    [ -f "$sf" ] || continue
                    sess_h=$(grep '^ACTIVE_HOSTNAME=' "$sf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '"\r ' | tr 'A-Z' 'a-z')
                    [ -n "$sess_h" ] && break
                done
            fi
            if [ -n "$sess_h" ] && [ "${sess_h#*.wg.nordhold.net}" = "$sess_h" ]; then
                q_host="$sess_h"
            fi
            ;;
    esac

    case "$q_host" in
        ""|*[!a-z0-9.-]*|[0-9]*.[0-9]*.[0-9]*.[0-9]|*.wg.nordhold.net)
            q_host=""
            ;;
        *.*)
            ;;
        *)
            q_host="${q_host}.nordvpn.com"
            ;;
    esac

    local curr_load=""
    if [ -n "$q_host" ]; then
        curr_load=$("$FETCH_HELPER" "${API_BASE}/servers?filters[hostname]=${q_host}&limit=1" 2>/dev/null | sed -n 's/.*"load":\([0-9]*\).*/\1/p' | head -n1 | tr -dc '0-9')
        if [ -z "$curr_load" ]; then
            curr_load=$("$FETCH_HELPER" "${API_BASE}/servers/recommendations?filters[servers_technologies][identifier]=wireguard_udp&filters[hostname]=${q_host}&limit=1" 2>/dev/null | sed -n 's/.*"load":\([0-9]*\).*/\1/p' | head -n1 | tr -dc '0-9')
        fi
    else
        curr_load=$("$FETCH_HELPER" "${API_BASE}/servers/recommendations?filters[servers_technologies][identifier]=wireguard_udp&limit=1" 2>/dev/null | sed -n 's/.*"load":\([0-9]*\).*/\1/p' | head -n1 | tr -dc '0-9')
    fi
    echo "${curr_load:-0}"
}

# 5b. Get regional city pool gateway domain and cluster public key
api_get_city_pool() {
    local country_id="$1"
    local city_dns="$2"
    local country_code="$3"
    [ -z "$country_id" ] || [ -z "$city_dns" ] && return 1

    local cc_lower=$(echo "${country_code:-us}" | tr -d '\r ' | tr 'A-Z' 'a-z')
    local city_lower=$(echo "$city_dns" | tr -d '\r ' | tr 'A-Z' 'a-z')
    local pool_domain="${city_lower}.${cc_lower}.wg.nordhold.net"

    # If country_id was passed as a 2-letter code (e.g. "US" from server_picker), resolve numeric country_id
    if ! echo "$country_id" | grep -qE '^[0-9]+$'; then
        local num_cid=$(_nord_resolve_numeric_cid "${country_code:-$country_id}")
        [ -n "$num_cid" ] && country_id="$num_cid"
    fi

    if ! command -v resolve_domain_ip >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/common.sh" ]; then
        WGOPILOT_NO_TUI=1 . "${HELPERS_DIR}/common.sh" >/dev/null 2>&1 || true
    fi
    local srv_all=$(api_get_servers_by_city "$country_id" "$city_dns" "${SERVER_GROUP:-standard}")
    local pool_ip=""
    if command -v resolve_domain_ip >/dev/null 2>&1; then
        pool_ip=$(resolve_domain_ip "$pool_domain" 2>/dev/null)
    elif command -v nslookup >/dev/null 2>&1; then
        pool_ip=$(nslookup "$pool_domain" 2>/dev/null | awk '
            BEGIN { in_ans = 0 }
            /^[ \t]*Server:/ { in_ans = 0; next }
            /^[ \t]*Name:/ { in_ans = 1; next }
            in_ans && /^[ \t]*Address([ \t]*:|[ \t]+[0-9]+:)/ {
                sub(/^[^:]*:[ \t]*/, "")
                split($0, tok, /[ \t]+/)
                if (tok[1] ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && tok[1] != "127.0.0.1") { print tok[1]; exit }
            }
        ')
    fi
    if ! echo "$pool_ip" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$' && command -v resolve_via_doh >/dev/null 2>&1; then
        pool_ip=$(resolve_via_doh "$pool_domain" 2>/dev/null | head -n1)
    fi

    local matched_srv=""
    local out_host="$pool_domain"
    if [ -n "$pool_ip" ] && echo "$pool_ip" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
        if [ -n "$srv_all" ]; then
            matched_srv=$(printf '%s\n' "$srv_all" | awk -F'|' -v ip="$pool_ip" '$2 == ip && $4 != "" { print $0; exit }')
        fi
        if [ -z "$matched_srv" ] && ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
            matched_srv=$(awk -F'|' -v ip="$pool_ip" 'NR > 1 && $3 == ip && $5 != "" { printf "%s|%s|%s|%s\n", $2, $3, $4, $5; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
        fi
        # Cache miss on live pool IP: force-refresh NordVPN city server cache once before falling back
        if [ -z "$matched_srv" ]; then
            srv_all=$(WGOPILOT_FORCE_REFRESH=1 api_get_servers_by_city "$country_id" "$city_dns" "${SERVER_GROUP:-standard}")
            if [ -n "$srv_all" ]; then
                matched_srv=$(printf '%s\n' "$srv_all" | awk -F'|' -v ip="$pool_ip" '$2 == ip && $4 != "" { print $0; exit }')
            fi
            if [ -z "$matched_srv" ] && ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                matched_srv=$(awk -F'|' -v ip="$pool_ip" 'NR > 1 && $3 == ip && $5 != "" { printf "%s|%s|%s|%s\n", $2, $3, $4, $5; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
            fi
        fi
    fi

    if [ -z "$matched_srv" ]; then
        matched_srv=$(printf '%s\n' "$srv_all" | head -n1)
        local _node_host=$(printf '%s' "$matched_srv" | cut -d'|' -f1)
        [ -z "$_node_host" ] && return 1
        out_host="$_node_host"
    fi

    local best_ip=$(printf '%s' "$matched_srv" | cut -d'|' -f2)
    local best_load=$(printf '%s' "$matched_srv" | cut -d'|' -f3)
    local cluster_pk=$(printf '%s' "$matched_srv" | cut -d'|' -f4)
    [ -z "$cluster_pk" ] && return 1

    echo "HOSTNAME=${out_host}"
    echo "IP=${best_ip:-$out_host}"
    echo "PORT=51820"
    echo "PUBKEY=${cluster_pk}"
    echo "LOAD=${best_load:-0}"
    echo "CITY=${city_dns}"
    echo "COUNTRY_CODE=${country_code}"
    echo "---"
    return 0
}

# 6. Fetch WireGuard private key from Access Token
api_fetch_credentials() {
    local token="${WGOPILOT_SECRET_PAYLOAD:-$1}"
    [ "$token" = "@env" ] && token=""
    unset -v WGOPILOT_SECRET_PAYLOAD
    [ -z "$token" ] && return 1

    local cred_json=""
    if command -v curl >/dev/null 2>&1; then
        if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
            logger -t wgopilot "NordVPN auth aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
            echo "ERROR: Missing TLS CA bundle (/etc/ssl/certs/ca-certificates.crt). Install ca-bundle (apk add ca-bundle or opkg install ca-bundle)." >&2
            unset -v token
            return 1
        fi
        token=$(printf '%s' "$token" | tr -d '"\\\r\n')
        if [ -z "$token" ]; then
            unset -v token
            return 1
        fi
        cred_json=$(printf 'user = "token:%s"\n' "$token" | curl -s --connect-timeout 5 -m 10 -K - "${API_BASE}/users/services/credentials" 2>/dev/null)

        # If tunnel is stalled/down, retry directly over physical WAN via curl -K - stdin (never leak token on argv)
        if [ -z "$cred_json" ]; then
            if ! type detect_wan_dev >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/common.sh" ]; then
                . "${HELPERS_DIR}/common.sh" >/dev/null 2>&1 || true
            fi
            local _nv_wdev="" _nv_wgw="" _nv_rip="" _nv_rt="" _nv_res_opt=""
            type detect_wan_dev >/dev/null 2>&1 && _nv_wdev=$(detect_wan_dev 2>/dev/null)
            type detect_wan_gw >/dev/null 2>&1 && _nv_wgw=$(detect_wan_gw 2>/dev/null)
            if type resolve_domain_ip >/dev/null 2>&1; then
                _nv_rip=$(resolve_domain_ip "api.nordvpn.com" 2>/dev/null)
            fi
            if [ -n "$_nv_rip" ] && [ "$_nv_rip" != "api.nordvpn.com" ]; then
                _nv_res_opt="--resolve api.nordvpn.com:443:${_nv_rip}"
                if [ -n "$_nv_wdev" ]; then
                    _nv_rt="${_nv_rip}/32"
                    if [ -n "$_nv_wgw" ]; then
                        ip route replace "$_nv_rt" via "$_nv_wgw" dev "$_nv_wdev" 2>/dev/null || true
                    else
                        ip route replace "$_nv_rt" dev "$_nv_wdev" 2>/dev/null || true
                    fi
                fi
            fi
            if [ -n "$_nv_wdev" ]; then
                cred_json=$(printf 'user = "token:%s"\n' "$token" | curl -s --connect-timeout 5 -m 10 --interface "$_nv_wdev" $_nv_res_opt -K - "${API_BASE}/users/services/credentials" 2>/dev/null)
            fi
            if [ -z "$cred_json" ] && [ -n "$_nv_res_opt" ]; then
                cred_json=$(printf 'user = "token:%s"\n' "$token" | curl -s --connect-timeout 5 -m 10 $_nv_res_opt -K - "${API_BASE}/users/services/credentials" 2>/dev/null)
            fi
            if [ -n "$_nv_rt" ] && [ -n "$_nv_wdev" ]; then
                ip route del "$_nv_rt" via "$_nv_wgw" dev "$_nv_wdev" 2>/dev/null || true
                ip route del "$_nv_rt" dev "$_nv_wdev" 2>/dev/null || true
            fi
            if type is_user_static_route >/dev/null 2>&1; then
                for _dns_rt in 1.0.0.1 1.1.1.1; do
                    if ! is_user_static_route "$_dns_rt"; then
                        ip route del "${_dns_rt}/32" via "$_nv_wgw" dev "$_nv_wdev" 2>/dev/null || true
                        ip route del "${_dns_rt}/32" dev "$_nv_wdev" 2>/dev/null || true
                    fi
                done
            fi
        fi
    else
        logger -t wgopilot "NordVPN token auth requires curl (avoids exposing credentials on CLI argv)" 2>/dev/null
    fi
    unset -v token
    local priv_key="" ovpn_user="" ovpn_pass=""
    if [ -n "$cred_json" ] && command -v jsonfilter >/dev/null 2>&1; then
        priv_key=$(printf '%s' "$cred_json" | jsonfilter -e '$.nordlynx_private_key' 2>/dev/null | tr -d '\r\n ')
        [ -z "$priv_key" ] && priv_key=$(printf '%s' "$cred_json" | jsonfilter -e '$.private_key' 2>/dev/null | tr -d '\r\n ')
        ovpn_user=$(printf '%s' "$cred_json" | jsonfilter -e '$.username' 2>/dev/null | tr -d '\r\n')
        ovpn_pass=$(printf '%s' "$cred_json" | jsonfilter -e '$.password' 2>/dev/null | tr -d '\r\n')
    fi
    unset -v cred_json
    if [ -n "$ovpn_user" ] && [ -n "$ovpn_pass" ]; then
        if ! type vault_store_secret >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/vault.sh" ]; then
            . "${HELPERS_DIR}/vault.sh" >/dev/null 2>&1 || true
        fi
        if type vault_store_secret >/dev/null 2>&1; then
            vault_store_secret "ovpn_nordvpn_user" "$ovpn_user" >/dev/null 2>&1 || true
            vault_store_secret "ovpn_nordvpn_pass" "$ovpn_pass" >/dev/null 2>&1 || true
        fi
    fi
    unset -v ovpn_user ovpn_pass
    echo "$priv_key"
    unset -v priv_key
}

# 7. Get Boot Time-Sync string from Date header
api_get_time_sync() {
    provider_get_time_sync "${API_BASE}/servers/countries"
}

api_get_default_dns() {
    echo "103.86.96.100 103.86.99.100"
}

api_get_default_port() {
    echo "51820"
}

api_get_default_client_ip() {
    echo "10.5.0.2/16"
}

api_get_default_client_ipv6() {
    echo ""
}

api_get_supported_groups() {
    echo "standard|Standard"
    echo "p2p|P2P Optimized"
    echo "double_vpn|Double VPN"
    echo "onion|Onion Over VPN"
    echo "dedicated|Dedicated IP"
}

PROVIDER_DISPLAY_NAME="NordVPN"
PROVIDER_SUPPORTS_TOKENS=1
PROVIDER_SUPPORTS_POOLS=1
PROVIDER_SUPPORTS_PF=0
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_NEEDS_KEY_REG=0
PROVIDER_DOMAIN_PATTERN="*.nordvpn.com|*.wg.nordhold.net"
PROVIDER_POOL_DOMAIN_PATTERN="*.wg.nordhold.net"
PROVIDER_PROBE_HOST="us10503.nordvpn.com"
PROVIDER_COUNTRY_ARG_TYPE="id"
PROVIDER_CACHE_PREFIX="nord_"
PROVIDER_DEAL_SLUG="nord"
PROVIDER_ISP_DNS_PATTERN="NordVPN|Nord Security|Nord"
provider_dispatch "$@"

