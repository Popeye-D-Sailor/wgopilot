#!/bin/sh
# ==============================================================================
# Provider Module: Mullvad VPN API Adapter
# Fully compliant with wgopilot Provider Adapter Specification
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

API_BASE="https://api.mullvad.net/www/relays/all"
CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"
CACHE_TTL=300

_mullvad_file_age() {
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

_mullvad_try_refresh_lock() {
    local _lk="$1" _lpid="" _lage=0
    mkdir -p "$(dirname "$_lk")" 2>/dev/null
    if mkdir "$_lk" 2>/dev/null; then
        return 0
    fi
    [ -f "${_lk}/pid" ] && read -r _lpid < "${_lk}/pid" 2>/dev/null
    _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
    _lage=$(_mullvad_file_age "$_lk" 0)
    if { [ -n "$_lpid" ] && ! kill -0 "$_lpid" 2>/dev/null; } || [ "${_lage:-0}" -gt 120 ] 2>/dev/null; then
        rm -rf "$_lk" 2>/dev/null
        mkdir "$_lk" 2>/dev/null && return 0
    fi
    return 1
}

# Fetch and cache Mullvad relay list (streamed to disk to protect router RAM)
ensure_relays_cache() {
    local force="${1:-0}"
    [ "${WGOPILOT_FORCE_REFRESH:-0}" = "1" ] && force="1"
    local c_file="${CACHE_DIR}/mullvad_relays.json"
    mkdir -p "$CACHE_DIR" 2>/dev/null

    if [ "$force" != "1" ] && [ -s "$c_file" ]; then
        local _age
        _age=$(_mullvad_file_age "$c_file" 999999)
        if [ "${_age:-0}" -ge "$CACHE_TTL" ] 2>/dev/null; then
            local _lock="${CACHE_DIR}/.refresh_mullvad.lock"
            if _mullvad_try_refresh_lock "$_lock"; then
                (
                    (
                        trap 'rm -rf "$_lock" 2>/dev/null' EXIT INT TERM HUP
                        sh -c 'echo $PPID' > "${_lock}/pid" 2>/dev/null
                        provider_ensure_json_cache "$c_file" "$API_BASE" "$CACHE_TTL" 1 '"hostname"' >/dev/null 2>&1
                    ) </dev/null >/dev/null 2>&1 &
                )
            fi
        fi
        echo "$c_file"
        return 0
    fi

    provider_ensure_json_cache "$c_file" "$API_BASE" "$CACHE_TTL" "$force" '"hostname"'
}

# 1. Fetch raw country list formatted for wgopilot cache builder
api_get_countries_json() {
    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    if command -v jq >/dev/null 2>&1; then
        local out=$(jq -c '
            [
                [.[] | select(.type == "wireguard" and .active == true)]
                | group_by(.country_code)
                | to_entries[]
                | {
                    id: (.key + 1),
                    name: .value[0].country_name,
                    code: (.value[0].country_code | ascii_upcase),
                    cities: [
                        .value | group_by(.city_code)[]
                        | {
                            id: .[0].city_code,
                            name: (.[0].city_name | split(",")[0]),
                            dns_name: (.[0].city_name | split(",")[0] | ascii_downcase | gsub("[^a-z0-9]+"; "-") | sub("-$"; "")),
                            latitude: (.[0].latitude // 0),
                            longitude: (.[0].longitude // 0),
                            serverCount: length
                        }
                    ]
                }
            ]' "$c_file" 2>/dev/null)
        if [ -n "$out" ] && [ "$out" != "[]" ]; then
            echo "$out"
            return 0
        fi
    fi

    # POSIX awk fallback if jq is unavailable
    awk '
    BEGIN {
        RS = "}"
        FS = ","
    }
    /"type":"wireguard"/ && /"active":true/ {
        cc = ""; cname = ""; citycode = ""; cityname = ""; lat = "0"; lon = "0"
        for (i = 1; i <= NF; i++) {
            if ($i ~ /"country_code":/) {
                cc = $i; sub(/.*"country_code":"/, "", cc); sub(/".*/, "", cc)
            }
            if ($i ~ /"country_name":/) {
                cname = $i; sub(/.*"country_name":"/, "", cname); sub(/".*/, "", cname)
            }
            if ($i ~ /"city_code":/) {
                citycode = $i; sub(/.*"city_code":"/, "", citycode); sub(/".*/, "", citycode)
            }
            if ($i ~ /"city_name":/) {
                cityname = $i; sub(/.*"city_name":"/, "", cityname); sub(/".*/, "", cityname)
                sub(/, [A-Z]{2}$/, "", cityname)
            }
            if ($i ~ /"latitude":/) {
                lat = $i; sub(/.*"latitude":/, "", lat); sub(/[^0-9.-].*/, "", lat)
            }
            if ($i ~ /"longitude":/) {
                lon = $i; sub(/.*"longitude":/, "", lon); sub(/[^0-9.-].*/, "", lon)
            }
        }
        if (cc != "" && citycode != "") {
            countries[cc] = cname
            cities[cc, citycode] = cityname
            city_lat[cc, citycode] = (lat != "" ? lat + 0 : 0)
            city_lon[cc, citycode] = (lon != "" ? lon + 0 : 0)
            city_sc[cc, citycode]++
        }
    }
    END {
        first_c = 1
        c_idx = 1
        for (c in countries) {
            if (first_c) printf "["
            else printf ","
            first_c = 0
            printf "{\"id\":%d,\"name\":\"%s\",\"code\":\"%s\",\"cities\":[", c_idx++, countries[c], toupper(c)
            first_ct = 1
            for (comb in cities) {
                split(comb, arr, SUBSEP)
                if (arr[1] == c) {
                    if (!first_ct) printf ","
                    first_ct = 0
                    cname_clean = cities[comb]
                    dns = tolower(cname_clean)
                    gsub(/[^a-z0-9]+/, "-", dns)
                    sub(/-$/, "", dns)
                    printf "{\"id\":\"%s\",\"name\":\"%s\",\"dns_name\":\"%s\",\"latitude\":%s,\"longitude\":%s,\"serverCount\":%d}", arr[2], cname_clean, dns, city_lat[comb], city_lon[comb], city_sc[comb]
                }
            }
            printf "]}"
        }
        if (first_c == 1) exit 1
        printf "]\n"
    }' "$c_file"
}

# 2. Get recommendations by filter (country_id, city_id, or hostname)
# Usage: api_get_recommended [filter_key] [filter_val] [limit] [group] [country_code]
api_get_recommended() {
    local f_key="$1"
    local f_val="$2"
    local limit="${3:-1}"
    local cc_filter="$5"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local f_val_clean=$(echo "$f_val" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local cc_f_clean=$(echo "$cc_filter" | tr 'A-Z' 'a-z' | tr -d '\r ')

    # Filter relays in awk for sub-second execution
    awk -v key="$f_key" -v val="$f_val_clean" -v lim="$limit" -v cc_f="$cc_f_clean" '
    BEGIN {
        RS = "}"
        FS = ","
        count = 0
    }
    count >= lim { exit }
    /"type":"wireguard"/ && /"active":true/ {
        host = ""; ip = ""; pubkey = ""; city = ""; cc = ""; citycode = ""; fqdn = ""
        for (i = 1; i <= NF; i++) {
            if ($i ~ /"hostname":/) {
                host = $i; sub(/.*"hostname":"/, "", host); sub(/".*/, "", host)
            }
            if ($i ~ /"fqdn":/) {
                fqdn = $i; sub(/.*"fqdn":"/, "", fqdn); sub(/".*/, "", fqdn)
            }
            if ($i ~ /"ipv4_addr_in":/) {
                ip = $i; sub(/.*"ipv4_addr_in":"/, "", ip); sub(/".*/, "", ip)
            }
            if ($i ~ /"pubkey":/) {
                pubkey = $i; sub(/.*"pubkey":"/, "", pubkey); sub(/".*/, "", pubkey)
            }
            if ($i ~ /"city_name":/) {
                city = $i; sub(/.*"city_name":"/, "", city); sub(/".*/, "", city)
                sub(/, [A-Z]{2}$/, "", city)
            }
            if ($i ~ /"city_code":/) {
                citycode = $i; sub(/.*"city_code":"/, "", citycode); sub(/".*/, "", citycode)
            }
            if ($i ~ /"country_code":/) {
                cc = $i; sub(/.*"country_code":"/, "", cc); sub(/".*/, "", cc)
            }
        }
        if (fqdn == "" && host != "") fqdn = host ".relays.mullvad.net"

        # Apply match filters
        match_found = 0
        if (key == "" || val == "") {
            match_found = 1
        } else if (key == "country_id") {
            if (tolower(cc) == val) match_found = 1
        } else if (key == "city_id") {
            c_dns = tolower(city); gsub(/[^a-z0-9]+/, "-", c_dns); sub(/-$/, "", c_dns)
            if ((c_dns == val || tolower(citycode) == val || tolower(city) == val) && (cc_f == "" || tolower(cc) == cc_f)) match_found = 1
        } else if (key == "hostname") {
            val_base = val; sub(/\..*/, "", val_base)
            if (tolower(host) == tolower(val_base) || tolower(fqdn) == tolower(val)) match_found = 1
        }

        if (match_found && ip != "" && pubkey != "") {
            print "HOSTNAME=" fqdn
            print "IP=" ip
            print "PORT=51820"
            print "PUBKEY=" pubkey
            print "LOAD=0"
            print "CITY=" city
            print "COUNTRY_CODE=" toupper(cc)
            print "---"
            count++
        }
    }' "$c_file"
}

# 3. Get all servers in a city with current load % and WireGuard public key
# Usage: api_get_servers <country_id> <city_dns_or_id>
api_get_servers_by_city() {
    local country_id="$1"
    local city_id="$2"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local c_id_clean=$(echo "$country_id" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local ct_id_clean=$(echo "$city_id" | tr 'A-Z' 'a-z' | tr -d '\r ')

    awk -v cc_in="$c_id_clean" -v ct_in="$ct_id_clean" '
    BEGIN {
        RS = "}"
        FS = ","
    }
    /"type":"wireguard"/ && /"active":true/ {
        host = ""; ip = ""; pubkey = ""; city = ""; cc = ""; citycode = ""; fqdn = ""
        for (i = 1; i <= NF; i++) {
            if ($i ~ /"hostname":/) {
                host = $i; sub(/.*"hostname":"/, "", host); sub(/".*/, "", host)
            }
            if ($i ~ /"fqdn":/) {
                fqdn = $i; sub(/.*"fqdn":"/, "", fqdn); sub(/".*/, "", fqdn)
            }
            if ($i ~ /"ipv4_addr_in":/) {
                ip = $i; sub(/.*"ipv4_addr_in":"/, "", ip); sub(/".*/, "", ip)
            }
            if ($i ~ /"pubkey":/) {
                pubkey = $i; sub(/.*"pubkey":"/, "", pubkey); sub(/".*/, "", pubkey)
            }
            if ($i ~ /"city_name":/) {
                city = $i; sub(/.*"city_name":"/, "", city); sub(/".*/, "", city)
                sub(/, [A-Z]{2}$/, "", city)
            }
            if ($i ~ /"city_code":/) {
                citycode = $i; sub(/.*"city_code":"/, "", citycode); sub(/".*/, "", citycode)
            }
            if ($i ~ /"country_code":/) {
                cc = $i; sub(/.*"country_code":"/, "", cc); sub(/".*/, "", cc)
            }
        }
        if (fqdn == "" && host != "") fqdn = host ".relays.mullvad.net"

        c_dns = tolower(city); gsub(/[^a-z0-9]+/, "-", c_dns); sub(/-$/, "", c_dns)
        if ((cc_in == "" || (ct_in != "" && cc_in ~ /^[0-9]+$/) || tolower(cc) == cc_in) && (ct_in == "" || c_dns == ct_in || tolower(citycode) == ct_in || tolower(city) == ct_in)) {
            if (fqdn != "" && ip != "" && pubkey != "") {
                printf "%s|%s|0|%s\n", fqdn, ip, pubkey
            }
        }
    }' "$c_file" | sort -t'|' -k1,1
}

# 4. Lookup a specific server ID (e.g. us-mia-wg-001)
api_get_server_by_id() {
    local s_id="$1"
    [ -z "$s_id" ] && return 1
    api_get_recommended "hostname" "$s_id" 1
}

# 5. Query server load for an active endpoint
api_get_server_load() {
    # Mullvad maintains 10Gbps+ links and does not report per-server CPU %
    echo "0"
}

# 5b. Get regional city pool gateway
api_get_city_pool() {
    local country_id="$1"
    local city_dns="$2"
    local country_code="$3"

    [ -z "$city_dns" ] && return 1
    local eff_cc="$country_code"
    if [ -z "$eff_cc" ] && echo "$country_id" | grep -qE '[^0-9]'; then
        eff_cc="$country_id"
    fi
    api_get_recommended "city_id" "$city_dns" 1 "" "$eff_cc"
}

_mullvad_split_http_resp() {
    local _raw="$1"
    _MV_HTTP=$(printf '%s\n' "$_raw" | tr -d '\r' | sed -n 's/^__WGP_HTTP__:\([0-9][0-9][0-9]\)$/\1/p' | tail -n1)
    _MV_BODY=$(printf '%s\n' "$_raw" | tr -d '\r' | sed '/^__WGP_HTTP__:[0-9][0-9][0-9]$/d')
}

# 6. Fetch WireGuard credentials (supports 16-digit Mullvad Account Number / Token registration)
api_fetch_credentials() {
    local acct="${WGOPILOT_SECRET_PAYLOAD:-$1}"
    [ "$acct" = "@env" ] && acct=""
    unset -v WGOPILOT_SECRET_PAYLOAD
    acct=$(printf '%s' "$acct" | tr -dc '0-9A-Za-z' | tr -d ' \r\n')
    [ -z "$acct" ] && return 1

    local priv_key="" pub_key=""
    if command -v wg >/dev/null 2>&1; then
        priv_key=$(wg genkey 2>/dev/null)
        [ -n "$priv_key" ] && pub_key=$(printf '%s' "$priv_key" | wg pubkey 2>/dev/null)
    fi
    if [ -z "$priv_key" ] || [ -z "$pub_key" ]; then
        unset -v acct priv_key pub_key
        return 1
    fi

    if command -v curl >/dev/null 2>&1; then
        if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
            logger -t wgopilot "Mullvad auth aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
            echo "ERROR: Missing TLS CA bundle (/etc/ssl/certs/ca-certificates.crt). Install ca-bundle (apk add ca-bundle or opkg install ca-bundle)." >&2
            unset -v acct priv_key pub_key
            return 1
        fi
        local _mv_url="https://api.mullvad.net/wg/"
        local _mv_host="api.mullvad.net"
        local _mv_raw="" _MV_HTTP="" _MV_BODY="" _mv_http="" resp=""
        _mv_raw=$(printf 'data-urlencode = "account=%s"\ndata-urlencode = "pubkey=%s"\n' "$acct" "$pub_key" | \
            curl -s --connect-timeout 5 -m 10 -w '\n__WGP_HTTP__:%{http_code}' -K - "$_mv_url" 2>/dev/null)
        _mullvad_split_http_resp "$_mv_raw"
        _mv_http="$_MV_HTTP"
        resp="$_MV_BODY"

        # If tunnel is stalled/down (no HTTP response), retry directly over physical WAN via curl -K - stdin (never leak account on argv)
        if [ -z "$resp" ] && { [ -z "$_mv_http" ] || [ "$_mv_http" = "000" ]; }; then
            if ! type detect_wan_dev >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/common.sh" ]; then
                . "${HELPERS_DIR}/common.sh" >/dev/null 2>&1 || true
            fi
            local _mv_wdev="" _mv_wgw="" _mv_rip="" _mv_rt="" _mv_added_rt=0 _mv_res_opt=""
            type detect_wan_dev >/dev/null 2>&1 && _mv_wdev=$(detect_wan_dev 2>/dev/null)
            type detect_wan_gw >/dev/null 2>&1 && _mv_wgw=$(detect_wan_gw 2>/dev/null)
            if type resolve_domain_ip >/dev/null 2>&1; then
                _mv_rip=$(WGOPILOT_TUNNEL_STALLED=1 resolve_domain_ip "$_mv_host" 2>/dev/null)
            fi
            if [ -n "$_mv_rip" ] && [ "$_mv_rip" != "$_mv_host" ] && printf '%s' "$_mv_rip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
                _mv_res_opt="${_mv_host}:443:${_mv_rip}"
                if [ -n "$_mv_wdev" ] && ! ip route show "${_mv_rip}/32" 2>/dev/null | grep -q -F "$_mv_rip" && { ! type is_user_static_route >/dev/null 2>&1 || ! is_user_static_route "$_mv_rip"; }; then
                    _mv_rt="${_mv_rip}/32"
                    if [ -n "$_mv_wgw" ]; then
                        ip route replace "$_mv_rt" via "$_mv_wgw" dev "$_mv_wdev" 2>/dev/null && _mv_added_rt=1
                    else
                        ip route replace "$_mv_rt" dev "$_mv_wdev" 2>/dev/null && _mv_added_rt=1
                    fi
                fi
            fi
            if [ -n "$_mv_wdev" ] && [ -n "$_mv_res_opt" ]; then
                _mv_raw=$(printf 'data-urlencode = "account=%s"\ndata-urlencode = "pubkey=%s"\n' "$acct" "$pub_key" | \
                    curl -s --connect-timeout 5 -m 10 -w '\n__WGP_HTTP__:%{http_code}' --interface "$_mv_wdev" --resolve "$_mv_res_opt" -K - "$_mv_url" 2>/dev/null)
            elif [ -n "$_mv_wdev" ]; then
                _mv_raw=$(printf 'data-urlencode = "account=%s"\ndata-urlencode = "pubkey=%s"\n' "$acct" "$pub_key" | \
                    curl -s --connect-timeout 5 -m 10 -w '\n__WGP_HTTP__:%{http_code}' --interface "$_mv_wdev" -K - "$_mv_url" 2>/dev/null)
            fi
            _mullvad_split_http_resp "$_mv_raw"
            _mv_http="$_MV_HTTP"
            resp="$_MV_BODY"
            if [ -z "$resp" ] && { [ -z "$_mv_http" ] || [ "$_mv_http" = "000" ]; } && [ -n "$_mv_res_opt" ]; then
                _mv_raw=$(printf 'data-urlencode = "account=%s"\ndata-urlencode = "pubkey=%s"\n' "$acct" "$pub_key" | \
                    curl -s --connect-timeout 5 -m 10 -w '\n__WGP_HTTP__:%{http_code}' --resolve "$_mv_res_opt" -K - "$_mv_url" 2>/dev/null)
                _mullvad_split_http_resp "$_mv_raw"
                _mv_http="$_MV_HTTP"
                resp="$_MV_BODY"
            fi
            if [ "$_mv_added_rt" = "1" ] && [ -n "$_mv_rt" ]; then
                if [ -n "$_mv_wgw" ] && [ -n "$_mv_wdev" ]; then
                    ip route del "$_mv_rt" via "$_mv_wgw" dev "$_mv_wdev" 2>/dev/null || ip route del "$_mv_rt" 2>/dev/null || true
                elif [ -n "$_mv_wdev" ]; then
                    ip route del "$_mv_rt" dev "$_mv_wdev" 2>/dev/null || ip route del "$_mv_rt" 2>/dev/null || true
                else
                    ip route del "$_mv_rt" 2>/dev/null || true
                fi
            fi
            unset -v _mv_wdev _mv_wgw _mv_rip _mv_rt _mv_added_rt _mv_res_opt
        fi
        unset -v acct pub_key _mv_url _mv_host
        # Mullvad /wg/ endpoint returns assigned IPv4/IPv6 CIDR (e.g., 10.x.x.x/32,fc00:.../128) on success
        if echo "$resp" | grep -qE '10\.[0-9]+\.[0-9]+\.[0-9]+'; then
            local _m_clean=$(printf '%s' "$resp" | tr -d ' \r\n"')
            local _m_ip4=$(printf '%s' "$_m_clean" | cut -d',' -f1)
            local _m_ip6=$(printf '%s' "$_m_clean" | cut -s -d',' -f2)
            local _cfg_f="${CONF_FILE:-/etc/wgopilot.conf}"
            if command -v set_config_value >/dev/null 2>&1; then
                [ -n "$_m_ip4" ] && set_config_value "MULLVAD_CLIENT_IP" "$_m_ip4"
                [ -n "$_m_ip6" ] && set_config_value "MULLVAD_CLIENT_IPV6" "$_m_ip6"
            elif [ -f "$_cfg_f" ]; then
                local _mv_locked=0
                if command -v acquire_file_lock >/dev/null 2>&1; then
                    acquire_file_lock "conf" 5 && _mv_locked=1
                fi
                local _old_um=$(umask)
                umask 077
                if { grep -vE '^(MULLVAD_CLIENT_IP|MULLVAD_CLIENT_IPV6)=' "$_cfg_f" 2>/dev/null || :; } > "${_cfg_f}.tmp.$$"; then
                    [ -n "$_m_ip4" ] && printf 'MULLVAD_CLIENT_IP=%s\n' "$_m_ip4" >> "${_cfg_f}.tmp.$$"
                    [ -n "$_m_ip6" ] && printf 'MULLVAD_CLIENT_IPV6=%s\n' "$_m_ip6" >> "${_cfg_f}.tmp.$$"
                    chmod 600 "${_cfg_f}.tmp.$$" 2>/dev/null
                    mv -f "${_cfg_f}.tmp.$$" "$_cfg_f" 2>/dev/null || rm -f "${_cfg_f}.tmp.$$" 2>/dev/null
                else
                    rm -f "${_cfg_f}.tmp.$$" 2>/dev/null
                fi
                umask "$_old_um"
                [ "$_mv_locked" = "1" ] && command -v release_file_lock >/dev/null 2>&1 && release_file_lock "conf"
            fi
            unset -v resp _mv_raw _MV_HTTP _MV_BODY _mv_http _m_clean _m_ip4 _m_ip6
            echo "$priv_key"
            unset -v priv_key
            return 0
        fi
        if [ "$_mv_http" = "400" ] || printf '%s' "$resp" | grep -qiE 'TOO_MANY_PUBKEYS|maximum|limit|(^|[^0-9])5([^0-9]|$)'; then
            echo "ERROR: Mullvad® device limit (5/5) reached — remove an unused device at mullvad.net/account/devices and retry." >&2
            logger -t wgopilot "Mullvad® auth failed: device limit (5/5) reached (http=${_mv_http:-unknown})" 2>/dev/null
            unset -v resp _mv_raw _MV_HTTP _MV_BODY _mv_http priv_key
            return 1
        fi
        unset -v resp _mv_raw _MV_HTTP _MV_BODY _mv_http
    fi
    unset -v acct priv_key pub_key
    return 1
}

# 7. Get Boot Time-Sync string from Date header
api_get_time_sync() {
    provider_get_time_sync "$API_BASE"
}

api_get_default_dns() {
    echo "10.64.0.1"
}

api_get_default_port() {
    echo "51820"
}

api_get_default_client_ip() {
    local _cfg_f="${CONF_FILE:-/etc/wgopilot.conf}"
    local _saved_ip=""
    [ -f "$_cfg_f" ] && _saved_ip=$(grep '^MULLVAD_CLIENT_IP=' "$_cfg_f" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r"'\'' ')
    echo "${_saved_ip:-10.64.0.2/10}"
}

api_get_default_client_ipv6() {
    local _cfg_f="${CONF_FILE:-/etc/wgopilot.conf}"
    local _saved_ip6=""
    [ -f "$_cfg_f" ] && _saved_ip6=$(grep '^MULLVAD_CLIENT_IPV6=' "$_cfg_f" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r"'\'' ')
    echo "${_saved_ip6:-fc00:bbbb:bbbb:bb01::2/128}"
}

api_get_supported_groups() {
    echo "standard|Standard"
    echo "double_vpn|MultiHop (Bridge)"
}

api_get_group_label() {
    local _g
    _g=$(printf '%s' "${1:-standard}" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_g" in
        double|double_vpn|multihop) printf '%s\n' "MultiHop" ;;
    esac
}

PROVIDER_DISPLAY_NAME="Mullvad"
PROVIDER_SUPPORTS_TOKENS=1
PROVIDER_SUPPORTS_POOLS=0
PROVIDER_SUPPORTS_PF=0
PROVIDER_SUPPORTS_OPENVPN=0
PROVIDER_NEEDS_KEY_REG=0
PROVIDER_DOMAIN_PATTERN="*.relays.mullvad.net|*.mullvad.net"
PROVIDER_PROBE_HOST="us-nyc-wg-301.relays.mullvad.net"
PROVIDER_COUNTRY_ARG_TYPE="iso"
PROVIDER_EXTRA_KNOWN_DNS="100.64.0.1 194.242.2.3"
PROVIDER_CACHE_PREFIX="mullvad_"
PROVIDER_DEAL_SLUG="mull"
case "$1" in
    get_recommended) api_get_recommended "$2" "$3" "$4" "$5" "$6" ;;
    get_servers)     api_get_servers_by_city "$2" "$3" "$4" ;;
    *)               provider_dispatch "$@" ;;
esac

