#!/bin/sh
# ==============================================================================
# Provider Module: Proton VPN API & Infrastructure Adapter
# Fully compliant with wgopilot Provider Adapter Specification
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

API_BASE="https://raw.githubusercontent.com/qdm12/gluetun-servers/master/pkg/servers/protonvpn.json"
CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"
CACHE_TTL=86400

# Fetch and cache Proton VPN WireGuard relay database (stream-filtered to <250KB to protect router RAM)
ensure_relays_cache() {
    provider_ensure_json_cache "${CACHE_DIR}/protonvpn_relays.json" "$API_BASE" "$CACHE_TTL" "$1" '"hostname"' "proton_wg"
}

# 1. Fetch raw country list formatted for wgopilot cache builder
api_get_countries_json() {
    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    awk '
    BEGIN {
        in_wg = 0
        cname = ""; city = ""; sname = ""; sc = 0
    }
    /"vpn": "wireguard"/ { in_wg = 1 }
    in_wg && /"country":/ {
        cname = $0; sub(/.*"country": "/, "", cname); sub(/".*/, "", cname)
    }
    in_wg && /"city":/ {
        city = $0; sub(/.*"city": "/, "", city); sub(/".*/, "", city)
    }
    in_wg && /"server_name":/ {
        sname = $0; sub(/.*"server_name": "/, "", sname); sub(/".*/, "", sname)
    }
    in_wg && /"secure_core":[[:space:]]*true/ { sc = 1 }
    in_wg && /}/ {
        if (cname != "" && city != "" && sname != "") {
            is_sc = (sc == 1 || sname ~ /-SC/)
            cc = (is_sc && sname ~ /^[A-Z][A-Z]-[A-Z][A-Z]#/) ? toupper(substr(sname, 4, 2)) : toupper(substr(sname, 1, 2))
            countries[cc] = cname
            cities[cc, city] = city
            city_sc[cc, city]++
        }
        in_wg = 0
        cname = ""; city = ""; sname = ""; sc = 0
    }
    END {
        first_c = 1
        c_idx = 1
        for (c in countries) {
            if (first_c) printf "["
            else printf ","
            first_c = 0
            printf "{\"id\":%d,\"name\":\"%s\",\"code\":\"%s\",\"cities\":[", c_idx++, countries[c], c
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
                    printf "{\"id\":\"%s\",\"name\":\"%s\",\"dns_name\":\"%s\",\"serverCount\":%d}", dns, cname_clean, dns, city_sc[comb]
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
    local grp_in="${4:-${SERVER_GROUP:-standard}}"
    local cc_filter="$5"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local f_val_clean=$(echo "$f_val" | tr 'A-Z' 'a-z' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local grp_clean=$(echo "$grp_in" | tr 'A-Z' 'a-z' | tr -d '\r ')
    local cc_f_clean=$(echo "$cc_filter" | tr 'A-Z' 'a-z' | tr -d '\r ')

    awk -v key="$f_key" -v val="$f_val_clean" -v lim="$limit" -v grp="$grp_clean" -v cc_f="$cc_f_clean" '
    BEGIN {
        count = 0
        in_wg = 0
        host = ""; ip = ""; pubkey = ""; city = ""; cname = ""; sname = ""; sc = 0; p2p = 0; tor = 0
    }
    /"vpn": "wireguard"/ { in_wg = 1 }
    in_wg && /"hostname":/ {
        host = $0; sub(/.*"hostname": "/, "", host); sub(/".*/, "", host)
    }
    in_wg && /"server_name":/ {
        sname = $0; sub(/.*"server_name": "/, "", sname); sub(/".*/, "", sname)
    }
    in_wg && /"country":/ {
        cname = $0; sub(/.*"country": "/, "", cname); sub(/".*/, "", cname)
    }
    in_wg && /"city":/ {
        city = $0; sub(/.*"city": "/, "", city); sub(/".*/, "", city)
    }
    in_wg && /"wgpubkey":/ {
        pubkey = $0; sub(/.*"wgpubkey": "/, "", pubkey); sub(/".*/, "", pubkey)
    }
    in_wg && /"secure_core":[[:space:]]*true/ { sc = 1 }
    in_wg && /"p2p":[[:space:]]*true/ { p2p = 1 }
    in_wg && /"tor":[[:space:]]*true/ { tor = 1 }
    in_wg && /"ips":/ {
        if (match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
            ip = substr($0, RSTART, RLENGTH)
        } else {
            getline
            if (match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) ip = substr($0, RSTART, RLENGTH)
        }
    }
    in_wg && /}/ {
        if (host != "" && pubkey != "") {
            is_sc = (sc == 1 || sname ~ /-SC/)
            cc = (is_sc && sname ~ /^[A-Z][A-Z]-[A-Z][A-Z]#/) ? toupper(substr(sname, 4, 2)) : toupper(substr(sname, 1, 2))
            c_dns = tolower(city); gsub(/[^a-z0-9]+/, "-", c_dns); sub(/-$/, "", c_dns)

            match_grp = 1
            if (key != "hostname") {
                if ((grp == "" || grp == "standard") && (is_sc || tor == 1 || sname ~ /-TOR/)) match_grp = 0
                if (grp == "p2p" && p2p != 1 && sname !~ /-P2P/ && sname !~ /P2P/) match_grp = 0
                if ((grp == "double_vpn" || grp == "double" || grp == "multihop") && !is_sc) match_grp = 0
                if ((grp == "onion" || grp == "tor") && tor != 1 && sname !~ /-TOR/) match_grp = 0
            }

            match_found = 0
            if (key == "" || val == "") {
                match_found = 1
            } else if (key == "country_id") {
                if (tolower(cc) == val || tolower(cname) == val) match_found = 1
            } else if (key == "city_id") {
                if ((c_dns == val || tolower(city) == val) && (cc_f == "" || tolower(cc) == cc_f || tolower(cname) == cc_f)) match_found = 1
            } else if (key == "hostname") {
                val_base = val; sub(/\..*/, "", val_base)
                if (tolower(host) == tolower(val) || index(tolower(host), tolower(val_base)) > 0 || tolower(sname) == tolower(val)) match_found = 1
            }

            if (match_grp && match_found && count < lim) {
                print "HOSTNAME=" host
                print "IP=" (ip != "" ? ip : host)
                print "PORT=51820"
                print "PUBKEY=" pubkey
                print "LOAD=0"
                print "CITY=" city
                print "COUNTRY_CODE=" cc
                print "---"
                count++
                if (count >= lim) exit
            }
        }
        in_wg = 0
        host = ""; ip = ""; pubkey = ""; city = ""; cname = ""; sname = ""; sc = 0; p2p = 0; tor = 0
    }' "$c_file"
}

# 3. Get all servers in a city with current load % and WireGuard public key
# Usage: api_get_servers <country_id> <city_dns_or_id> [group]
api_get_servers_by_city() {
    local country_id="$1"
    local city_id="$2"
    local grp_in="${3:-${SERVER_GROUP:-standard}}"

    local c_file
    c_file=$(ensure_relays_cache 0) || return 1

    local c_id_clean=$(echo "$country_id" | tr 'A-Z' 'a-z' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local ct_id_clean=$(echo "$city_id" | tr 'A-Z' 'a-z' | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local grp_clean=$(echo "$grp_in" | tr 'A-Z' 'a-z' | tr -d '\r ')

    awk -v cc_in="$c_id_clean" -v ct_in="$ct_id_clean" -v grp="$grp_clean" '
    BEGIN {
        in_wg = 0
        host = ""; ip = ""; pubkey = ""; city = ""; cname = ""; sname = ""; sc = 0; p2p = 0; tor = 0
    }
    /"vpn": "wireguard"/ { in_wg = 1 }
    in_wg && /"hostname":/ {
        host = $0; sub(/.*"hostname": "/, "", host); sub(/".*/, "", host)
    }
    in_wg && /"server_name":/ {
        sname = $0; sub(/.*"server_name": "/, "", sname); sub(/".*/, "", sname)
    }
    in_wg && /"country":/ {
        cname = $0; sub(/.*"country": "/, "", cname); sub(/".*/, "", cname)
    }
    in_wg && /"city":/ {
        city = $0; sub(/.*"city": "/, "", city); sub(/".*/, "", city)
    }
    in_wg && /"wgpubkey":/ {
        pubkey = $0; sub(/.*"wgpubkey": "/, "", pubkey); sub(/".*/, "", pubkey)
    }
    in_wg && /"secure_core":[[:space:]]*true/ { sc = 1 }
    in_wg && /"p2p":[[:space:]]*true/ { p2p = 1 }
    in_wg && /"tor":[[:space:]]*true/ { tor = 1 }
    in_wg && /"ips":/ {
        if (match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) {
            ip = substr($0, RSTART, RLENGTH)
        } else {
            getline
            if (match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/)) ip = substr($0, RSTART, RLENGTH)
        }
    }
    in_wg && /}/ {
        if (host != "" && pubkey != "") {
            is_sc = (sc == 1 || sname ~ /-SC/)
            cc = (is_sc && sname ~ /^[A-Z][A-Z]-[A-Z][A-Z]#/) ? tolower(substr(sname, 4, 2)) : tolower(substr(sname, 1, 2))
            c_dns = tolower(city); gsub(/[^a-z0-9]+/, "-", c_dns); sub(/-$/, "", c_dns)

            match_grp = 1
            if ((grp == "" || grp == "standard") && (is_sc || tor == 1 || sname ~ /-TOR/)) match_grp = 0
            if (grp == "p2p" && p2p != 1 && sname !~ /-P2P/ && sname !~ /P2P/) match_grp = 0
            if ((grp == "double_vpn" || grp == "double" || grp == "multihop") && !is_sc) match_grp = 0
            if ((grp == "onion" || grp == "tor") && tor != 1 && sname !~ /-TOR/) match_grp = 0

            if (match_grp && (cc_in == "" || (ct_in != "" && cc_in ~ /^[0-9]+$/) || cc == cc_in || tolower(cname) == cc_in) && (ct_in == "" || c_dns == ct_in || tolower(city) == ct_in)) {
                printf "%s|%s|0|%s\n", host, (ip != "" ? ip : host), pubkey
            }
        }
        in_wg = 0
        host = ""; ip = ""; pubkey = ""; city = ""; cname = ""; sname = ""; sc = 0; p2p = 0; tor = 0
    }' "$c_file" | sort -t'|' -k1,1
}

# 4. Lookup a specific server ID
api_get_server_by_id() {
    local s_id="$1"
    [ -z "$s_id" ] && return 1
    api_get_recommended "hostname" "$s_id" 1
}

# 5. Query server load for an active endpoint
api_get_server_load() {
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
    api_get_recommended "city_id" "$city_dns" 1 "${SERVER_GROUP:-standard}" "$eff_cc"
}

# 6. Fetch WireGuard credentials
api_fetch_credentials() {
    {
        echo ""
        echo "ℹ️ Proton VPN WireGuard keys are generated via your web portal:"
        echo "   1. Log into https://account.protonvpn.com"
        echo "   2. Go to Downloads -> WireGuard configuration"
        echo "   3. Create a Router key pair and enter the Private Key in WGOPilot."
    } >&2
    return 1
}

# 7. Get Boot Time-Sync string from Date header
api_get_time_sync() {
    provider_get_time_sync "https://api.github.com"
}

api_get_default_dns() {
    echo "10.2.0.1"
}

api_get_default_port() {
    echo "51820"
}

api_get_default_client_ip() {
    echo "10.2.0.2/32"
}

api_get_default_client_ipv6() {
    echo ""
}

api_get_supported_groups() {
    echo "standard|Standard"
    echo "p2p|P2P Optimized"
    echo "double_vpn|Secure Core (Double)"
    echo "onion|Tor Over VPN"
}

api_get_group_label() {
    local _g
    _g=$(printf '%s' "${1:-standard}" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_g" in
        double|double_vpn|multihop|secure_core) printf '%s\n' "Secure Core" ;;
    esac
}

PROVIDER_DISPLAY_NAME="Proton VPN"
PROVIDER_SUPPORTS_TOKENS=0
PROVIDER_SUPPORTS_POOLS=0
PROVIDER_SUPPORTS_PF=1
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_NEEDS_KEY_REG=0
PROVIDER_DOMAIN_PATTERN="*.protonvpn.net"
PROVIDER_PROBE_HOST="us-free-01.protonvpn.net"
PROVIDER_COUNTRY_ARG_TYPE="iso"
PROVIDER_CACHE_PREFIX="protonvpn_"
PROVIDER_ISP_DNS_PATTERN="Proton|ProtonVPN"
PROVIDER_DEAL_SLUG="prtn"
provider_dispatch "$@"

