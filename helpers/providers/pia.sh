#!/bin/sh
# ==============================================================================
# Provider Module: Private Internet Access (PIA) API Adapter
# Fully compliant with wgopilot Provider Adapter Specification
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/vault.sh" ] && . "${HELPERS_DIR}/vault.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

API_BASE="https://serverlist.piaservers.net/vpninfo/servers/v6"
API_AUTH="https://www.privateinternetaccess.com/api/client/v2/token"
CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"
CACHE_TTL=86400

ensure_relays_cache() {
    provider_ensure_json_cache "${CACHE_DIR}/pia_relays.json" "$API_BASE" "$CACHE_TTL" "$1" '"regions"' "head1"
}

api_get_supported_groups() {
    echo "standard|Standard"
    echo "port_forward|Port Forwarding"
}

# 1. Fetch raw country/region list formatted for wgopilot cache builder
api_get_countries_json() {
    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    awk '
    BEGIN {
        CNAMES["US"] = "United States"; CNAMES["CA"] = "Canada"; CNAMES["GB"] = "United Kingdom"; CNAMES["UK"] = "United Kingdom"
        CNAMES["DE"] = "Germany"; CNAMES["FR"] = "France"; CNAMES["NL"] = "Netherlands"; CNAMES["AU"] = "Australia"
        CNAMES["JP"] = "Japan"; CNAMES["CH"] = "Switzerland"; CNAMES["IT"] = "Italy"; CNAMES["ES"] = "Spain"
        CNAMES["SE"] = "Sweden"; CNAMES["NO"] = "Norway"; CNAMES["DK"] = "Denmark"; CNAMES["FI"] = "Finland"
        CNAMES["PL"] = "Poland"; CNAMES["AT"] = "Austria"; CNAMES["BE"] = "Belgium"; CNAMES["SG"] = "Singapore"
        CNAMES["IE"] = "Ireland"; CNAMES["NZ"] = "New Zealand"; CNAMES["BR"] = "Brazil"; CNAMES["MX"] = "Mexico"
        CNAMES["AR"] = "Argentina"; CNAMES["CL"] = "Chile"; CNAMES["CO"] = "Colombia"; CNAMES["CR"] = "Costa Rica"
        CNAMES["PA"] = "Panama"; CNAMES["PE"] = "Peru"; CNAMES["UY"] = "Uruguay"; CNAMES["VE"] = "Venezuela"
        CNAMES["BS"] = "Bahamas"; CNAMES["PT"] = "Portugal"; CNAMES["GR"] = "Greece"; CNAMES["CZ"] = "Czechia"
        CNAMES["HU"] = "Hungary"; CNAMES["RO"] = "Romania"; CNAMES["BG"] = "Bulgaria"; CNAMES["SK"] = "Slovakia"
        CNAMES["SI"] = "Slovenia"; CNAMES["HR"] = "Croatia"; CNAMES["RS"] = "Serbia"; CNAMES["BA"] = "Bosnia and Herzegovina"
        CNAMES["ME"] = "Montenegro"; CNAMES["MK"] = "North Macedonia"; CNAMES["AL"] = "Albania"; CNAMES["UA"] = "Ukraine"
        CNAMES["MD"] = "Moldova"; CNAMES["EE"] = "Estonia"; CNAMES["LV"] = "Latvia"; CNAMES["LT"] = "Lithuania"
        CNAMES["IS"] = "Iceland"; CNAMES["LU"] = "Luxembourg"; CNAMES["MT"] = "Malta"; CNAMES["CY"] = "Cyprus"
        CNAMES["TR"] = "Turkey"; CNAMES["GE"] = "Georgia"; CNAMES["AM"] = "Armenia"; CNAMES["KZ"] = "Kazakhstan"
        CNAMES["IL"] = "Israel"; CNAMES["AE"] = "United Arab Emirates"; CNAMES["SA"] = "Saudi Arabia"; CNAMES["QA"] = "Qatar"
        CNAMES["EG"] = "Egypt"; CNAMES["MA"] = "Morocco"; CNAMES["DZ"] = "Algeria"; CNAMES["NG"] = "Nigeria"
        CNAMES["ZA"] = "South Africa"; CNAMES["IN"] = "India"; CNAMES["PK"] = "Pakistan"; CNAMES["BD"] = "Bangladesh"
        CNAMES["LK"] = "Sri Lanka"; CNAMES["NP"] = "Nepal"; CNAMES["TH"] = "Thailand"; CNAMES["VN"] = "Vietnam"
        CNAMES["MY"] = "Malaysia"; CNAMES["ID"] = "Indonesia"; CNAMES["PH"] = "Philippines"; CNAMES["KH"] = "Cambodia"
        CNAMES["HK"] = "Hong Kong"; CNAMES["TW"] = "Taiwan"; CNAMES["KR"] = "South Korea"; CNAMES["MN"] = "Mongolia"
        CNAMES["CN"] = "China"; CNAMES["MO"] = "Macau"; CNAMES["LI"] = "Liechtenstein"; CNAMES["MC"] = "Monaco"
        CNAMES["AD"] = "Andorra"; CNAMES["IM"] = "Isle of Man"; CNAMES["GL"] = "Greenland"
        c_cnt = 0
    }
    {
        n = split($0, regions, "\"id\":")
        for (r = 2; r <= n; r++) {
            chunk = regions[r]
            if (chunk !~ /"wg":/) continue

            id = ""; name = ""; cc = ""; dns = ""

            if (match(chunk, /^"[^"]+"/)) {
                id = substr(chunk, 2, RLENGTH - 2)
            }
            if (match(chunk, /"name":"[^"]+"/)) {
                name = substr(chunk, RSTART + 8, RLENGTH - 9)
            }
            if (match(chunk, /"country":"[^"]+"/)) {
                cc = substr(chunk, RSTART + 11, RLENGTH - 12)
            }
            if (match(chunk, /"dns":"[^"]+"/)) {
                dns = substr(chunk, RSTART + 7, RLENGTH - 8)
            }

            if (id != "" && cc != "" && dns != "") {
                sc = 0
                if (match(chunk, /"wg":\[[^]]+\]/)) {
                    wg_s = substr(chunk, RSTART, RLENGTH)
                    sc = split(wg_s, wg_a, "\"ip\":") - 1
                    if (sc < 1) sc = 1
                }
                cname_clean = name
                sub(/^[A-Z][A-Z] +/, "", cname_clean)
                slug = tolower(cname_clean)
                gsub(/[^a-z0-9]+/, "-", slug)
                sub(/-+$/, "", slug)
                sub(/^-+/, "", slug)
                if (slug == "") slug = tolower(id)
                if (!seen_c[cc]++) c_list[++c_cnt] = cc
                entry = "{\"id\":\"" id "\",\"name\":\"" (name != "" ? name : id) "\",\"dns_name\":\"" slug "\",\"serverCount\":" sc "}"
                if (cities[cc] != "") cities[cc] = cities[cc] ","
                cities[cc] = cities[cc] entry
            }
        }
    }
    END {
        if (c_cnt == 0) exit 1
        printf "["
        for (c = 1; c <= c_cnt; c++) {
            cc = c_list[c]
            cname = (cc in CNAMES) ? CNAMES[cc] : cc
            printf "%s{\"id\":%d,\"name\":\"%s\",\"code\":\"%s\",\"cities\":[%s]}", (c > 1 ? "," : ""), c, cname, cc, cities[cc]
        }
        printf "]\n"
    }' "$c_file"
}

# 2. Get recommended server matching filter (country_id, city_id, or hostname)
api_get_recommended() {
    local f_key="$1"
    local f_val="$2"
    local limit="${3:-1}"
    local grp_in="${4:-${SERVER_GROUP:-standard}}"
    local cc_filter="$5"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local f_key_clean=$(echo "$f_key" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local f_val_clean=$(echo "$f_val" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local grp_clean=$(echo "$grp_in" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local cc_f_clean=$(echo "$cc_filter" | tr 'A-Z' 'a-z' | tr -d '\r ')

    awk -v key="$f_key_clean" -v val="$f_val_clean" -v lim="$limit" -v grp="$grp_clean" -v cc_f="$cc_f_clean" '
    BEGIN {
        count = 0
    }
    {
        n = split($0, regions, "\"id\":")
        for (r = 2; r <= n; r++) {
            chunk = regions[r]
            if (chunk !~ /"wg":/) continue
            if (chunk ~ /"offline":true/) continue
            if (grp == "port_forward" && chunk !~ /"port_forward":true/) continue
            # Note: 'streaming' is currently an alias of 'standard' until PIA v6 JSON exposes a streaming flag.
            if (grp == "streaming" && chunk ~ /"offline":true/) continue

            id = ""; name = ""; cc = ""; dns = ""
            if (match(chunk, /^"[^"]+"/)) id = substr(chunk, 2, RLENGTH - 2)
            if (match(chunk, /"name":"[^"]+"/)) name = substr(chunk, RSTART + 8, RLENGTH - 9)
            if (match(chunk, /"country":"[^"]+"/)) cc = substr(chunk, RSTART + 11, RLENGTH - 12)
            if (match(chunk, /"dns":"[^"]+"/)) dns = substr(chunk, RSTART + 7, RLENGTH - 8)

            cname_clean = name
            sub(/^[A-Z][A-Z] +/, "", cname_clean)
            slug = tolower(cname_clean)
            gsub(/[^a-z0-9]+/, "-", slug)
            sub(/-+$/, "", slug)
            sub(/^-+/, "", slug)
            id_slug = tolower(id)
            sub(/^[a-z][a-z]_/, "", id_slug)
            id_dash = id_slug
            gsub(/_/, "-", id_dash)

            match_found = 0
            if (key == "" || val == "") {
                match_found = 1
            } else if (key == "country_id") {
                if (tolower(cc) == val || tolower(id) == val || tolower(name) == val) match_found = 1
            } else if (key == "city_id") {
                if ((tolower(id) == val || tolower(dns) == val || tolower(name) == val || slug == val || id_slug == val || id_dash == val) && (cc_f == "" || tolower(cc) == cc_f || tolower(name) == cc_f)) match_found = 1
            } else if (key == "hostname") {
                if (tolower(dns) == val || tolower(id) == val || slug == val || id_slug == val || id_dash == val) match_found = 1
            }

            if (match_found) {
                # Extract wireguard servers in this region
                if (match(chunk, /"wg":\[[^]]+\]/)) {
                    wg_str = substr(chunk, RSTART, RLENGTH)
                    w_cnt = split(wg_str, wg_arr, "\"ip\":")
                    for (w = 2; w <= w_cnt; w++) {
                        s_chunk = wg_arr[w]
                        ip = ""; cn = ""
                        if (match(s_chunk, /^"[^"]+"/)) ip = substr(s_chunk, 2, RLENGTH - 2)
                        if (match(s_chunk, /"cn":"[^"]+"/)) cn = substr(s_chunk, RSTART + 6, RLENGTH - 7)

                        if (ip != "") {
                            host = (dns != "" ? dns : (cn != "" ? cn ".privacy.network" : ip))
                            print "HOSTNAME=" host
                            print "IP=" ip
                            print "PORT=1337"
                            print "PUBKEY=AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
                            print "LOAD=0"
                            print "CITY=" (name != "" ? name : id)
                            print "COUNTRY_CODE=" cc
                            print "---"
                            count++
                            if (count >= lim) exit
                        }
                    }
                }
            }
            if (count >= lim) exit
        }
    }' "$c_file"
}

# 3. Get all servers in a region/city
api_get_servers_by_city() {
    local country_id="$1"
    local city_id="$2"
    local grp_in="${3:-${SERVER_GROUP:-standard}}"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local c_id_clean=$(echo "$country_id" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local ct_id_clean=$(echo "$city_id" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local grp_clean=$(echo "$grp_in" | tr 'A-Z' 'a-z' | tr -d '\r ')

    awk -v cc_in="$c_id_clean" -v ct_in="$ct_id_clean" -v grp="$grp_clean" '
    {
        n = split($0, regions, "\"id\":")
        for (r = 2; r <= n; r++) {
            chunk = regions[r]
            if (chunk !~ /"wg":/) continue
            if (chunk ~ /"offline":true/) continue
            if (grp == "port_forward" && chunk !~ /"port_forward":true/) continue
            # Note: 'streaming' is currently an alias of 'standard' until PIA v6 JSON exposes a streaming flag.
            if (grp == "streaming" && chunk ~ /"offline":true/) continue

            id = ""; name = ""; cc = ""; dns = ""
            if (match(chunk, /^"[^"]+"/)) id = substr(chunk, 2, RLENGTH - 2)
            if (match(chunk, /"name":"[^"]+"/)) name = substr(chunk, RSTART + 8, RLENGTH - 9)
            if (match(chunk, /"country":"[^"]+"/)) cc = substr(chunk, RSTART + 11, RLENGTH - 12)
            if (match(chunk, /"dns":"[^"]+"/)) dns = substr(chunk, RSTART + 7, RLENGTH - 8)

            cname_clean = name
            sub(/^[A-Z][A-Z] +/, "", cname_clean)
            slug = tolower(cname_clean)
            gsub(/[^a-z0-9]+/, "-", slug)
            sub(/-+$/, "", slug)
            sub(/^-+/, "", slug)
            id_slug = tolower(id)
            sub(/^[a-z][a-z]_/, "", id_slug)
            id_dash = id_slug
            gsub(/_/, "-", id_dash)

            match_reg = 0
            if (cc_in == "" && ct_in == "") {
                match_reg = 1
            } else if (ct_in != "" && (cc_in == "" || cc_in ~ /^[0-9]+$/ || tolower(cc) == cc_in || tolower(name) == cc_in) && (tolower(id) == ct_in || tolower(dns) == ct_in || tolower(name) == ct_in || slug == ct_in || id_slug == ct_in || id_dash == ct_in)) {
                match_reg = 1
            } else if (ct_in == "" && cc_in != "" && (tolower(cc) == cc_in || tolower(name) == cc_in)) {
                match_reg = 1
            }

            if (match_reg) {
                if (match(chunk, /"wg":\[[^]]+\]/)) {
                    wg_str = substr(chunk, RSTART, RLENGTH)
                    w_cnt = split(wg_str, wg_arr, "\"ip\":")
                    for (w = 2; w <= w_cnt; w++) {
                        s_chunk = wg_arr[w]
                        ip = ""; cn = ""
                        if (match(s_chunk, /^"[^"]+"/)) ip = substr(s_chunk, 2, RLENGTH - 2)
                        if (match(s_chunk, /"cn":"[^"]+"/)) cn = substr(s_chunk, RSTART + 6, RLENGTH - 7)

                        if (ip != "") {
                            s_name = (cn != "" ? cn : ip)
                            printf "%s|%s|0|AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=\n", s_name, ip
                        }
                    }
                }
            }
        }
    }' "$c_file" | sort -t'|' -k1,1
}

# 4. Lookup a specific server ID
api_get_server_by_id() {
    local s_id="$1"
    [ -z "$s_id" ] && return 1
    api_get_recommended "hostname" "$s_id" 1
}

# 5. Query server load for an active endpoint (PIA returns 0)
api_get_server_load() {
    echo "0"
}

# 5b. Get regional city pool gateway
api_get_city_pool() {
    local country_id="$1"
    local city_dns="$2"
    local country_code="$3"

    [ -z "$city_dns" ] && city_dns="$country_id"
    local eff_cc="$country_code"
    if [ -z "$eff_cc" ] && echo "$country_id" | grep -qE '[^0-9]'; then
        eff_cc="$country_id"
    fi
    api_get_recommended "city_id" "$city_dns" 1 "${SERVER_GROUP:-standard}" "$eff_cc"
}

_pia_auth_token_from_userpass() {
    local _u="$1"
    local _p="$2"
    if ! command -v curl >/dev/null 2>&1; then
        logger -t wgopilot "PIA token auth requires curl (run: apk add curl or opkg update && opkg install curl)" 2>/dev/null
        unset -v _u _p
        return 1
    fi
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        logger -t wgopilot "PIA auth aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
        echo "ERROR: Missing TLS CA bundle (/etc/ssl/certs/ca-certificates.crt). Install ca-bundle (apk add ca-bundle or opkg install ca-bundle)." >&2
        unset -v _u _p
        return 1
    fi
    local _eu _ep _resp _tok
    _eu=$(printf '%s' "$_u" | tr -d '\r\n' | sed 's/\\/\\\\/g; s/"/\\"/g')
    _ep=$(printf '%s' "$_p" | tr -d '\r\n' | sed 's/\\/\\\\/g; s/"/\\"/g')
    _resp=$(printf 'url = "%s"\nform-string = "username=%s"\nform-string = "password=%s"\n' "$API_AUTH" "$_eu" "$_ep" | \
        curl -s --connect-timeout 5 -m 10 --location --request POST -K - 2>/dev/null)
    # If tunnel is stalled/down, retry directly over physical WAN via curl -K - stdin (never leak credentials on argv)
    if [ -z "$_resp" ]; then
        if ! type detect_wan_dev >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/common.sh" ]; then
            . "${HELPERS_DIR}/common.sh" >/dev/null 2>&1 || true
        fi
        local _p_host _p_wdev="" _p_wgw="" _p_rip="" _p_rt="" _p_added_rt=0 _p_res_opt=""
        _p_host=$(printf '%s' "$API_AUTH" | sed 's|^https\{0,1\}://||; s|/.*$||; s|:.*$||')
        type detect_wan_dev >/dev/null 2>&1 && _p_wdev=$(detect_wan_dev 2>/dev/null)
        type detect_wan_gw >/dev/null 2>&1 && _p_wgw=$(detect_wan_gw 2>/dev/null)
        if [ -n "$_p_host" ] && type resolve_domain_ip >/dev/null 2>&1; then
            _p_rip=$(WGOPILOT_TUNNEL_STALLED=1 resolve_domain_ip "$_p_host" 2>/dev/null)
        fi
        if [ -n "$_p_rip" ] && [ "$_p_rip" != "$_p_host" ] && printf '%s' "$_p_rip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
            _p_res_opt="${_p_host}:443:${_p_rip}"
            if [ -n "$_p_wdev" ] && ! ip route show "${_p_rip}/32" 2>/dev/null | grep -q -F "$_p_rip" && { ! type is_user_static_route >/dev/null 2>&1 || ! is_user_static_route "$_p_rip"; }; then
                _p_rt="${_p_rip}/32"
                if [ -n "$_p_wgw" ]; then
                    ip route replace "$_p_rt" via "$_p_wgw" dev "$_p_wdev" 2>/dev/null && _p_added_rt=1
                else
                    ip route replace "$_p_rt" dev "$_p_wdev" 2>/dev/null && _p_added_rt=1
                fi
            fi
        fi
        if [ -n "$_p_wdev" ] && [ -n "$_p_res_opt" ]; then
            _resp=$(printf 'url = "%s"\nform-string = "username=%s"\nform-string = "password=%s"\n' "$API_AUTH" "$_eu" "$_ep" | \
                curl -s --connect-timeout 5 -m 10 --interface "$_p_wdev" --resolve "$_p_res_opt" --location --request POST -K - 2>/dev/null)
        elif [ -n "$_p_wdev" ]; then
            _resp=$(printf 'url = "%s"\nform-string = "username=%s"\nform-string = "password=%s"\n' "$API_AUTH" "$_eu" "$_ep" | \
                curl -s --connect-timeout 5 -m 10 --interface "$_p_wdev" --location --request POST -K - 2>/dev/null)
        fi
        if [ -z "$_resp" ] && [ -n "$_p_res_opt" ]; then
            _resp=$(printf 'url = "%s"\nform-string = "username=%s"\nform-string = "password=%s"\n' "$API_AUTH" "$_eu" "$_ep" | \
                curl -s --connect-timeout 5 -m 10 --resolve "$_p_res_opt" --location --request POST -K - 2>/dev/null)
        fi
        if [ "$_p_added_rt" = "1" ] && [ -n "$_p_rt" ]; then
            if [ -n "$_p_wgw" ] && [ -n "$_p_wdev" ]; then
                ip route del "$_p_rt" via "$_p_wgw" dev "$_p_wdev" 2>/dev/null || ip route del "$_p_rt" 2>/dev/null || true
            elif [ -n "$_p_wdev" ]; then
                ip route del "$_p_rt" dev "$_p_wdev" 2>/dev/null || ip route del "$_p_rt" 2>/dev/null || true
            else
                ip route del "$_p_rt" 2>/dev/null || true
            fi
        fi
        unset -v _p_host _p_wdev _p_wgw _p_rip _p_rt _p_added_rt _p_res_opt
    fi
    _tok=$(printf '%s' "$_resp" | jsonfilter -e '$.token' 2>/dev/null)
    unset -v _u _p _eu _ep _resp
    [ -n "$_tok" ] && printf '%s\n' "$_tok"
    unset -v _tok
    return 0
}

_pia_write_token_tmp() {
    local _tok="$1"
    [ -z "$_tok" ] && return 1
    local _t_tmp="/tmp/pia_token.tmp.$$"
    ( umask 077; printf '%s\n' "$_tok" > "$_t_tmp" ) 2>/dev/null
    if [ -s "$_t_tmp" ]; then
        chmod 600 "$_t_tmp" 2>/dev/null
        mv -f "$_t_tmp" /tmp/pia_token 2>/dev/null || { rm -f "$_t_tmp" 2>/dev/null; unset -v _tok; return 1; }
        chmod 600 /tmp/pia_token 2>/dev/null
    else
        rm -f "$_t_tmp" 2>/dev/null
    fi
    unset -v _tok
    return 0
}

# 6. Fetch WireGuard credentials / generate token
api_fetch_credentials() {
    local creds="${WGOPILOT_SECRET_PAYLOAD:-$1}"
    [ "$creds" = "@env" ] && creds=""
    unset -v WGOPILOT_SECRET_PAYLOAD
    [ -n "$2" ] && [ "$2" != "@env" ] && creds="${1}:${2}"
    [ -z "$creds" ] && return 1

    local token=""
    # Check if passed username:password or raw token
    if echo "$creds" | grep -q ':'; then
        local user=$(echo "$creds" | cut -d':' -f1)
        local pass=$(echo "$creds" | cut -d':' -f2-)
        token=$(_pia_auth_token_from_userpass "$user" "$pass")
        unset -v user pass
    else
        token="$creds"
    fi
    unset -v creds

    # If valid token, generate and return local WireGuard private key
    if [ -n "$token" ]; then
        # Cache token for addKey registration in RAM with strict 0600 permissions from birth
        _pia_write_token_tmp "$token"
        rm -f /etc/wgopilot/pia_token 2>/dev/null
        unset -v token

        local priv_key=""
        if command -v wg >/dev/null 2>&1; then
            priv_key=$(wg genkey 2>/dev/null)
        fi
        if [ -z "$priv_key" ] && command -v generate_wireguard_key >/dev/null 2>&1; then
            priv_key=$(generate_wireguard_key 2>/dev/null)
        fi
        echo "$priv_key"
        unset -v priv_key
        return 0
    fi
    unset -v token
    return 1
}

# 6b. Fetch raw authentication token for port-forwarding renewals
api_fetch_auth_token() {
    local creds="${WGOPILOT_SECRET_PAYLOAD:-$1}"
    [ "$creds" = "@env" ] && creds=""
    unset -v WGOPILOT_SECRET_PAYLOAD
    [ -n "$2" ] && [ "$2" != "@env" ] && creds="${1}:${2}"
    [ -z "$creds" ] && return 1

    local token=""
    if echo "$creds" | grep -q ':'; then
        local user=$(echo "$creds" | cut -d':' -f1)
        local pass=$(echo "$creds" | cut -d':' -f2-)
        token=$(_pia_auth_token_from_userpass "$user" "$pass")
        unset -v user pass
    else
        token="$creds"
    fi
    unset -v creds

    if [ -n "$token" ]; then
        _pia_write_token_tmp "$token"
        echo "$token"
        unset -v token
        return 0
    fi
    unset -v token
    return 1
}

_pia_curl_addkey() {
    local _srv_ip="$1" _url="$2" _out=""
    _out=$(printf 'url = "%s"\n' "$_url" | curl -s -k --connect-timeout 5 -m 10 -K - 2>/dev/null)
    if [ -z "$_out" ]; then
        if ! type detect_wan_dev >/dev/null 2>&1 && [ -f "${HELPERS_DIR}/common.sh" ]; then
            . "${HELPERS_DIR}/common.sh" >/dev/null 2>&1 || true
        fi
        local _p_wdev="" _p_wgw="" _p_rt="${_srv_ip}/32" _p_added=0
        type detect_wan_dev >/dev/null 2>&1 && _p_wdev=$(detect_wan_dev 2>/dev/null)
        type detect_wan_gw >/dev/null 2>&1 && _p_wgw=$(detect_wan_gw 2>/dev/null)
        if [ -n "$_p_wdev" ]; then
            if ! ip route show "$_p_rt" 2>/dev/null | grep -q -F "$_srv_ip" && { ! type is_user_static_route >/dev/null 2>&1 || ! is_user_static_route "$_srv_ip"; }; then
                if [ -n "$_p_wgw" ]; then
                    ip route replace "$_p_rt" via "$_p_wgw" dev "$_p_wdev" 2>/dev/null && _p_added=1
                else
                    ip route replace "$_p_rt" dev "$_p_wdev" 2>/dev/null && _p_added=1
                fi
            fi
            _out=$(printf 'url = "%s"\n' "$_url" | curl -s -k --connect-timeout 5 -m 10 --interface "$_p_wdev" -K - 2>/dev/null)
            if [ "$_p_added" = "1" ]; then
                if [ -n "$_p_wgw" ]; then
                    ip route del "$_p_rt" via "$_p_wgw" dev "$_p_wdev" 2>/dev/null || ip route del "$_p_rt" 2>/dev/null || true
                else
                    ip route del "$_p_rt" dev "$_p_wdev" 2>/dev/null || ip route del "$_p_rt" 2>/dev/null || true
                fi
            fi
        fi
        unset -v _p_wdev _p_wgw _p_rt _p_added
    fi
    unset -v _srv_ip _url
    [ -n "$_out" ] && printf '%s\n' "$_out"
    unset -v _out
}

# Register key with PIA server via addKey API
api_register_server_key() {
    local server_ip="$1"
    local token="${2:-}"
    local pubkey="$3"
    if [ -z "$token" ] || [ "$token" = "@env" ]; then
        token="${WGOPILOT_SECRET_PAYLOAD:-}"
    fi
    unset -v WGOPILOT_SECRET_PAYLOAD

    # If $2 looks like a hostname rather than a token, clear it so we resolve the token from RAM/Vault
    case "$token" in
        *.*) token="" ;;
    esac

    # SYS-02: Check if /tmp/pia_token is older than 18 hours (64800s)
    if [ -f /tmp/pia_token ]; then
        if type is_cache_fresh >/dev/null 2>&1; then
            if ! is_cache_fresh "/tmp/pia_token" 64800 5; then
                rm -f /tmp/pia_token 2>/dev/null
                token=""
            fi
        else
            local _now=$(date +%s 2>/dev/null || echo 0)
            local _mtime=$(wgp_file_mtime /tmp/pia_token 0)
            if [ "$_now" -gt 0 ] && [ "$_mtime" -gt 0 ] && [ "$((_now - _mtime))" -gt 64800 ]; then
                rm -f /tmp/pia_token 2>/dev/null
                token=""
            fi
        fi
    fi

    [ -z "$token" ] && [ -f /tmp/pia_token ] && token=$(cat /tmp/pia_token 2>/dev/null)
    [ -z "$token" ] && [ -f /etc/wgopilot/pia_token ] && token=$(cat /etc/wgopilot/pia_token 2>/dev/null)
    if [ -z "$token" ] && type vault_get_secret >/dev/null 2>&1; then
        local v_sec=$(vault_get_secret "pia_user" 2>/dev/null)
        [ -z "$v_sec" ] && v_sec=$(vault_get_secret "pia" 2>/dev/null)
        [ -z "$v_sec" ] && v_sec=$(vault_get_secret "pia_token" 2>/dev/null)
        if [ -n "$v_sec" ]; then
            if echo "$v_sec" | grep -q ':'; then
                local u_part=$(echo "$v_sec" | cut -d':' -f1)
                local p_part=$(echo "$v_sec" | cut -d':' -f2-)
                token=$(_pia_auth_token_from_userpass "$u_part" "$p_part")
                unset -v u_part p_part
            else
                token="$v_sec"
            fi
            unset -v v_sec
            [ -n "$token" ] && _pia_write_token_tmp "$token"
        fi
    fi
    [ -z "$server_ip" ] || [ -z "$token" ] || [ -z "$pubkey" ] && { unset -v token; return 1; }
    if ! printf '%s' "$server_ip" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$'; then
        logger -t wgopilot "PIA key registration aborted: invalid server IP" 2>/dev/null
        unset -v token
        return 1
    fi
    if ! printf '%s' "$server_ip" | awk -F. '{ for (i=1; i<=4; i++) if ($i+0 > 255) exit 1 }'; then
        logger -t wgopilot "PIA key registration aborted: server IP octet out of range" 2>/dev/null
        unset -v token
        return 1
    fi

    local url_pubkey
    url_pubkey=$(printf '%s' "$pubkey" | sed 's/+/%2B/g; s/\//%2F/g; s/=/%3D/g')

    local clean_tok
    clean_tok=$(printf '%s' "$token" | tr -d '"\\\r\n')
    local add_url="https://${server_ip}:1337/addKey?pt=${clean_tok}&pubkey=${url_pubkey}"
    local resp=""
    if command -v curl >/dev/null 2>&1; then
        resp=$(_pia_curl_addkey "$server_ip" "$add_url")
    else
        logger -t wgopilot "PIA key registration requires curl (avoids exposing token on CLI argv)" 2>/dev/null
    fi
    unset -v add_url clean_tok

    # SYS-02: If addKey fails or does not return "status":"OK", clear token and re-authenticate via Vault credentials
    if [ -z "$resp" ] || ! echo "$resp" | grep -q '"status":"OK"'; then
        rm -f /tmp/pia_token 2>/dev/null
        token=""
        if type vault_get_secret >/dev/null 2>&1; then
            local retry_creds=$(vault_get_secret "pia_user" 2>/dev/null)
            [ -z "$retry_creds" ] && retry_creds=$(vault_get_secret "pia" 2>/dev/null)
            [ -z "$retry_creds" ] && retry_creds=$(vault_get_secret "pia_token" 2>/dev/null)
            if [ -n "$retry_creds" ]; then
                WGOPILOT_SECRET_PAYLOAD="$retry_creds" api_fetch_credentials "@env" >/dev/null 2>&1
                unset -v retry_creds
                [ -f /tmp/pia_token ] && token=$(cat /tmp/pia_token 2>/dev/null)
            fi
        fi
        if [ -n "$token" ]; then
            clean_tok=$(printf '%s' "$token" | tr -d '"\\\r\n')
            add_url="https://${server_ip}:1337/addKey?pt=${clean_tok}&pubkey=${url_pubkey}"
            if command -v curl >/dev/null 2>&1; then
                resp=$(_pia_curl_addkey "$server_ip" "$add_url")
            fi
            unset -v add_url clean_tok
        fi
    fi
    unset -v token

    if [ -n "$resp" ] && echo "$resp" | grep -q '"status":"OK"'; then
        local s_key=$(echo "$resp" | jsonfilter -e '$.server_key' 2>/dev/null)
        local peer_ip=$(echo "$resp" | jsonfilter -e '$.peer_ip' 2>/dev/null)
        local s_ip=$(echo "$resp" | jsonfilter -e '$.server_ip' 2>/dev/null)
        local s_vip=$(echo "$resp" | jsonfilter -e '$.server_vip' 2>/dev/null)
        local s_port=$(echo "$resp" | jsonfilter -e '$.server_port' 2>/dev/null)
        local s_dns=$(echo "$resp" | jsonfilter -e '$.dns_servers[*]' 2>/dev/null | tr '\n' ' ' | sed 's/  */ /g;s/^ //;s/ $//')
        unset -v resp
        if [ -n "$s_key" ] && [ -n "$peer_ip" ]; then
            if [ -n "$s_vip" ]; then
                printf '%s\n' "$s_vip" > /tmp/pia_server_vip 2>/dev/null
            fi
            [ -z "$s_dns" ] && [ -n "$s_vip" ] && s_dns="$s_vip"
            echo "SERVER_KEY=${s_key}"
            echo "PEER_IP=${peer_ip}"
            echo "SERVER_IP=${s_ip:-$server_ip}"
            [ -n "$s_vip" ] && echo "SERVER_VIP=${s_vip}"
            [ -n "$s_dns" ] && echo "DNS_SERVERS=${s_dns}"
            echo "PORT=${s_port:-1337}"
            return 0
        fi
    fi
    unset -v resp
    return 2
}

# 7. Get Boot Time-Sync string from Date header
api_get_time_sync() {
    provider_get_time_sync "$API_BASE"
}

api_get_default_dns() {
    echo "10.0.0.243 10.0.0.242"
}

api_get_default_port() {
    echo "1337"
}

api_get_default_client_ip() {
    echo "10.0.0.2/32"
}

api_get_default_client_ipv6() {
    echo ""
}

PROVIDER_DISPLAY_NAME="Private Internet Access"
PROVIDER_SUPPORTS_TOKENS=1
PROVIDER_SUPPORTS_POOLS=0
PROVIDER_SUPPORTS_PF=1
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_NEEDS_KEY_REG=1
PROVIDER_DOMAIN_PATTERN="*.privacy.network"
PROVIDER_PROBE_HOST="us-east.privacy.network"
PROVIDER_COUNTRY_ARG_TYPE="iso"
PROVIDER_CACHE_PREFIX="pia_"
PROVIDER_ISP_DNS_PATTERN="Private Internet Access|PIA"
PROVIDER_DEAL_SLUG="pia"
provider_dispatch "$@"
exit $?
