#!/bin/sh
# ==============================================================================
# Provider Module: Surfshark API Adapter
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

API_BASE="https://api.surfshark.com/v4/server/clusters"
CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"
CACHE_TTL=60

# Shared awk pre-sanitizer & JSON field extractor for Surfshark cluster records
AWK_SURFSHARK_PARSE='
    gsub(/"transitCluster":\{[^}]*\}/, "")
    gsub(/\{"country":/, "\n{\"country\":")
    n = split($0, lines, "\n")
    for (i = 1; i <= n; i++) {
        line = lines[i]
        if (line !~ /"connectionName":/) continue
        cname = ""; ccode = ""; loc = ""; conn = ""; pk = ""; ld = "0"; lat = "0"; lon = "0"
        if (match(line, /"country":"[^"]*"/)) cname = substr(line, RSTART + 11, RLENGTH - 12)
        if (match(line, /"countryCode":"[^"]*"/)) ccode = substr(line, RSTART + 15, RLENGTH - 16)
        if (match(line, /"location":"[^"]*"/)) loc = substr(line, RSTART + 12, RLENGTH - 13)
        if (match(line, /"connectionName":"[^"]*"/)) conn = substr(line, RSTART + 18, RLENGTH - 19)
        if (match(line, /"pubKey":"[^"]*"/)) pk = substr(line, RSTART + 10, RLENGTH - 11)
        if (match(line, /"load":[0-9]+/)) ld = substr(line, RSTART + 7, RLENGTH - 7)
        if (match(line, /"latitude":[-0-9.]+/)) lat = substr(line, RSTART + 11, RLENGTH - 11)
        if (match(line, /"longitude":[-0-9.]+/)) lon = substr(line, RSTART + 12, RLENGTH - 12)
        conn_l = tolower(conn)
        cc_l = tolower(ccode)
        loc_l = tolower(loc)
        loc_dns = loc_l; gsub(/[^a-z0-9]+/, "-", loc_dns); sub(/-$/, "", loc_dns)
'

_surfshark_file_age() {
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

_surfshark_try_refresh_lock() {
    local _lk="$1" _lpid="" _lage=0
    mkdir -p "$(dirname "$_lk")" 2>/dev/null
    if mkdir "$_lk" 2>/dev/null; then
        return 0
    fi
    [ -f "${_lk}/pid" ] && read -r _lpid < "${_lk}/pid" 2>/dev/null
    _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
    _lage=$(_surfshark_file_age "$_lk" 0)
    if { [ -n "$_lpid" ] && ! kill -0 "$_lpid" 2>/dev/null; } || [ "${_lage:-0}" -gt 120 ] 2>/dev/null; then
        rm -rf "$_lk" 2>/dev/null
        mkdir "$_lk" 2>/dev/null && return 0
    fi
    return 1
}

# Fetch and cache Surfshark cluster list (returns cached file path on stdout to avoid loading ~300KB JSON into ash shell RAM)
ensure_clusters_cache() {
    local grp="$1"
    local force="${2:-0}"
    [ "${WGOPILOT_FORCE_REFRESH:-0}" = "1" ] && force="1"
    local norm_grp="generic"
    local endpoint="${API_BASE}/generic"
    case "$grp" in
        double|multihop|double_vpn) norm_grp="double"; endpoint="${API_BASE}/double" ;;
        static) norm_grp="static"; endpoint="${API_BASE}/static" ;;
        obfuscated) norm_grp="obfuscated"; endpoint="${API_BASE}/obfuscated" ;;
    esac

    local c_file="${CACHE_DIR}/surfshark_${norm_grp}.json"
    mkdir -p "$CACHE_DIR" 2>/dev/null

    if [ "$force" != "1" ] && [ -s "$c_file" ]; then
        local _age
        _age=$(_surfshark_file_age "$c_file" 999999)
        if [ "${_age:-0}" -ge "$CACHE_TTL" ] 2>/dev/null; then
            local _lock="${CACHE_DIR}/.refresh_surfshark.lock"
            if _surfshark_try_refresh_lock "$_lock"; then
                (
                    (
                        trap 'rm -rf "$_lock" 2>/dev/null' EXIT INT TERM HUP
                        sh -c 'echo $PPID' > "${_lock}/pid" 2>/dev/null
                        provider_ensure_json_cache "$c_file" "$endpoint" "$CACHE_TTL" 1 '"connectionName"' >/dev/null 2>&1
                    ) </dev/null >/dev/null 2>&1 &
                )
            fi
        fi
        # Evict inactive Surfshark group caches so only the active group stays in /tmp RAM
        for _sf in "${CACHE_DIR}"/surfshark_*.json; do
            [ -f "$_sf" ] && [ "$_sf" != "$c_file" ] && rm -f "$_sf" 2>/dev/null
        done
        echo "$c_file"
        return 0
    fi

    c_file=$(provider_ensure_json_cache "$c_file" "$endpoint" "$CACHE_TTL" "$force" '"connectionName"') || return 1
    # Evict inactive Surfshark group caches so only the active group stays in /tmp RAM
    for _sf in "${CACHE_DIR}"/surfshark_*.json; do
        [ -f "$_sf" ] && [ "$_sf" != "$c_file" ] && rm -f "$_sf" 2>/dev/null
    done
    echo "$c_file"
}

# 1. Fetch raw country list formatted for wgopilot cache builder
api_get_countries_json() {
    local c_file
    c_file=$(ensure_clusters_cache "generic" 0) || return 1

    awk "
    {
        ${AWK_SURFSHARK_PARSE}
            if (ccode != \"\" && loc != \"\" && conn != \"\") {
                cid = conn; sub(/\\..*/, \"\", cid)
                countries[ccode] = cname
                cities[ccode, cid] = loc
                city_lat[ccode, cid] = (lat != \"\" ? lat + 0 : 0)
                city_lon[ccode, cid] = (lon != \"\" ? lon + 0 : 0)
                city_sc[ccode, cid]++
            }
        }
    }
    END {
        first_c = 1
        idx = 1
        for (c in countries) {
            if (first_c) printf \"[\"
            else printf \",\"
            first_c = 0
            printf \"{\\\"id\\\":%d,\\\"name\\\":\\\"%s\\\",\\\"code\\\":\\\"%s\\\",\\\"cities\\\":[\", idx++, countries[c], toupper(c)
            first_ct = 1
            for (comb in cities) {
                split(comb, arr, SUBSEP)
                if (arr[1] == c) {
                    if (!first_ct) printf \",\"
                    first_ct = 0
                    loc_name = cities[comb]
                    dns = tolower(loc_name)
                    gsub(/[^a-z0-9]+/, \"-\", dns)
                    sub(/-\$/, \"\", dns)
                    printf \"{\\\"id\\\":\\\"%s\\\",\\\"name\\\":\\\"%s\\\",\\\"dns_name\\\":\\\"%s\\\",\\\"latitude\\\":%s,\\\"longitude\\\":%s,\\\"serverCount\\\":%d}\", arr[2], loc_name, dns, city_lat[comb], city_lon[comb], city_sc[comb]
                }
            }
            printf \"]}\"
        }
        if (first_c == 1) exit 1
        printf \"]\\n\"
    }" "$c_file"
}

# 2. Get recommendations by filter (country_id, city_id, or hostname)
# Usage: api_get_recommended [filter_key] [filter_val] [limit] [group] [country_code]
api_get_recommended() {
    local f_key="$1"
    local f_val="$2"
    local limit="${3:-1}"
    local grp_in="${4:-${SERVER_GROUP:-standard}}"
    local cc_filter="$5"

    local c_file
    c_file=$(ensure_clusters_cache "$grp_in" 0) || return 1

    local f_val_clean=$(echo "$f_val" | tr -d '\r ' | tr 'A-Z' 'a-z')
    local cc_f_clean=$(echo "$cc_filter" | tr -d '\r ' | tr 'A-Z' 'a-z')

    awk -v fkey="$f_key" -v fval="$f_val_clean" -v cc_f="$cc_f_clean" "
    {
        ${AWK_SURFSHARK_PARSE}
            matched = 0
            if (fkey == \"\" || fval == \"\") {
                matched = 1
            } else if (fkey == \"hostname\") {
                if (conn_l == fval || index(conn_l, fval \".\") == 1) matched = 1
            } else if (fkey == \"country_id\" || fkey == \"country_code\") {
                if (cc_l == fval) matched = 1
            } else if (fkey == \"city_id\") {
                if ((loc_dns == fval || index(loc_dns, fval \"-\") == 1 || index(conn_l, fval) == 1) && (cc_f == \"\" || cc_l == cc_f)) matched = 1
            } else {
                matched = 1
            }

            if (matched && conn != \"\" && pk != \"\") {
                printf \"%03d|%s|%s|%s|%s\\n\", ld + 0, conn, pk, loc, toupper(ccode)
            }
        }
    }" "$c_file" | sort -t'|' -k1,1n | head -n "$limit" | awk -F'|' '{
        ld_num = $1 + 0
        print "HOSTNAME=" $2
        print "IP=" $2
        print "PORT=51820"
        print "PUBKEY=" $3
        print "LOAD=" ld_num
        print "CITY=" $4
        print "COUNTRY_CODE=" $5
        print "---"
    }'
}

# 3. Get all servers in a city with current load % and WireGuard public key
# Usage: api_get_servers_by_city <country_id> <city_dns_name> [group]
api_get_servers_by_city() {
    local country_id="$1"
    local city_dns="$2"
    local grp_in="${3:-${SERVER_GROUP:-standard}}"

    local c_file
    c_file=$(ensure_clusters_cache "$grp_in" 0) || return 1

    local city_clean=$(echo "$city_dns" | tr -d '\r ' | tr 'A-Z' 'a-z')
    local cc_clean=$(echo "$country_id" | tr -d '\r ' | tr 'A-Z' 'a-z')
    case "$cc_clean" in
        *[!0-9]*) ;;
        *) cc_clean="" ;;
    esac

    awk -v c="$city_clean" -v cc_f="$cc_clean" "
    {
        ${AWK_SURFSHARK_PARSE}
            if ((cc_f == \"\" || cc_l == cc_f || tolower(cname) == cc_f) && (loc_dns == c || index(loc_dns, c \"-\") == 1 || loc_l == c || index(conn_l, c \"-\") == 1 || index(conn_l, c \".\") == 1)) {
                if (conn != \"\" && pk != \"\") {
                    printf \"%03d|%s|%s|%d|%s\\n\", ld + 0, conn, conn, ld + 0, pk
                }
            }
        }
    }" "$c_file" | sort -t'|' -k1,1n | cut -d'|' -f2-
}

# 4. Lookup a specific server ID (e.g. us-hou, us-hou.prod.surfshark.com)
api_get_server_by_id() {
    local s_id="$1"
    [ -z "$s_id" ] && return 1
    local c_file
    c_file=$(ensure_clusters_cache "${SERVER_GROUP:-generic}" 0)
    [ -z "$c_file" ] && c_file=$(ensure_clusters_cache "generic" 0)
    [ -z "$c_file" ] && return 1

    local s_clean=$(echo "$s_id" | tr -d '\r ' | tr 'A-Z' 'a-z')

    awk -v s="$s_clean" "
    {
        ${AWK_SURFSHARK_PARSE}
            if ((conn_l == s || index(conn_l, s \".\") == 1 || loc_dns == s) && conn != \"\" && pk != \"\") {
                print \"HOSTNAME=\" conn
                print \"IP=\" conn
                print \"PORT=51820\"
                print \"PUBKEY=\" pk
                print \"LOAD=\" (ld + 0)
                print \"CITY=\" loc
                print \"COUNTRY_CODE=\" toupper(ccode)
                print \"---\"
                exit
            }
        }
    }" "$c_file"
}

# 5. Query server load for an active endpoint (supports IP or hostname)
# Streams directly from cluster cache into awk without loading multi-hundred-KB JSON into shell RAM
api_get_server_load() {
    local target="$1"
    [ -z "$target" ] && { echo "0"; return 1; }
    local t_clean=$(echo "$target" | tr -d '\r ' | tr 'A-Z' 'a-z' | cut -d':' -f1)
    if echo "$t_clean" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
        local sess_h=""
        local _sf="${SESSION_FILE:-/tmp/wgopilot_session}"
        [ -f "$_sf" ] && sess_h=$(grep -E '^(ACTIVE_HOSTNAME|ACTIVE_ENDPOINT_DOMAIN)=' "$_sf" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r"'\'' ')
        [ -z "$sess_h" ] && [ -f "/etc/wgopilot.conf" ] && sess_h=$(grep '^LAST_ENDPOINT_DOMAIN=' /etc/wgopilot.conf 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r"'\'' ')
        [ -n "$sess_h" ] && t_clean=$(echo "$sess_h" | tr 'A-Z' 'a-z' | cut -d':' -f1)
    fi
    local c_file
    c_file=$(ensure_clusters_cache "${SERVER_GROUP:-generic}" 0) || { echo "0"; return 1; }

    local curr_load=$(awk -v t="$t_clean" "
    {
        ${AWK_SURFSHARK_PARSE}
            if (conn_l == t || index(conn_l, t \".\") == 1 || loc_dns == t) {
                print ld + 0
                exit
            }
        }
    }" "$c_file" | tr -dc '0-9')

    echo "${curr_load:-0}"
}

# 6. Fetch WireGuard credentials notice
api_fetch_credentials() {
    {
        echo ""
        echo "ℹ️ Surfshark WireGuard keys are generated via your web portal:"
        echo "   1. Log into https://my.surfshark.com"
        echo "   2. Go to VPN -> Manual setup -> Router -> WireGuard"
        echo "   3. Generate key pair and enter Private Key via Option 6 -> 2."
    } >&2
    return 1
}

# 7. Get Boot Time-Sync string from Date header
api_get_time_sync() {
    if command -v curl >/dev/null 2>&1; then
        curl -s -k -I --connect-timeout 4 -m 6 "https://api.surfshark.com/v4/server/clusters/generic" 2>&1 | grep -i '^date:' | cut -d' ' -f2-
    else
        uclient-fetch --no-check-certificate --timeout=4 -s "https://api.surfshark.com/v4/server/clusters/generic" 2>&1 | grep -i '^Date:' | cut -d' ' -f3-
    fi
}

# 8. Provider Defaults
api_get_city_pool() {
    local country_id="$1"
    local city_dns="$2"
    local country_code="$3"
    local grp_in="${4:-${SERVER_GROUP:-standard}}"
    local eff_cc="$country_code"
    if [ -z "$eff_cc" ] && echo "$country_id" | grep -qE '[^0-9]'; then
        eff_cc="$country_id"
    fi
    api_get_recommended "city_id" "$city_dns" 1 "$grp_in" "$eff_cc"
}

api_get_default_dns() {
    echo "162.252.172.57 149.154.159.92"
}

api_get_default_port() {
    echo "51820"
}

api_get_default_client_ip() {
    echo "10.14.0.2/16"
}

api_get_default_client_ipv6() {
    echo ""
}

api_get_supported_groups() {
    echo "standard|Standard"
    echo "double_vpn|MultiHop (Double VPN)"
    echo "static|Static IP"
}

api_get_group_label() {
    local _g
    _g=$(printf '%s' "${1:-standard}" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_g" in
        double|double_vpn|multihop) printf '%s\n' "MultiHop" ;;
    esac
}

PROVIDER_DISPLAY_NAME="Surfshark"
PROVIDER_SUPPORTS_TOKENS=0
PROVIDER_SUPPORTS_POOLS=1
PROVIDER_POOL_ONLY_STANDARD=1
PROVIDER_SUPPORTS_PF=0
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_NEEDS_KEY_REG=0
PROVIDER_DOMAIN_PATTERN="*.prod.surfshark.com"
PROVIDER_POOL_DOMAIN_PATTERN="*.prod.surfshark.com"
PROVIDER_PROBE_HOST="us-nyc.prod.surfshark.com"
PROVIDER_COUNTRY_ARG_TYPE="iso"
PROVIDER_CACHE_PREFIX="surfshark_"
PROVIDER_DEAL_SLUG="surf"
case "$1" in
    pool_only_standard) printf '%s\n' "${PROVIDER_POOL_ONLY_STANDARD:-0}" ;;
    *)                  provider_dispatch "$@" ;;
esac

