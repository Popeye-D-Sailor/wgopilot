#!/bin/sh
# ==============================================================================
# Provider Module: Custom / Static Configuration Adapter (No Automation)
# Fully compliant with wgopilot Provider Adapter Specification
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")/.." && pwd)
[ -f "${HELPERS_DIR}/lib/provider_common.sh" ] && . "${HELPERS_DIR}/lib/provider_common.sh"

CONF_DIR="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom"

api_get_countries_json() {
    # Generate catalog representing imported custom configurations
    local found=0
    local c_json="["
    if [ -d "$CONF_DIR" ]; then
        local conf_list=$(find "$CONF_DIR" -maxdepth 2 -type f -name "*.conf" 2>/dev/null | grep -v "/inbound_server" | sort)
        if [ -n "$conf_list" ]; then
            while IFS= read -r f; do
                [ -f "$f" ] || continue
                local bname=$(basename "$f" .conf)
                local bname_esc=$(printf '%s' "$bname" | tr -d '\r\n' | sed 's/\\/\\\\/g; s/"/\\"/g')
                [ $found -gt 0 ] && c_json="${c_json},"
                c_json="${c_json}{\"id\":$((found + 1)),\"name\":\"${bname_esc}\",\"code\":\"CU\",\"cities\":[{\"id\":\"${bname_esc}\",\"name\":\"${bname_esc}\",\"dns_name\":\"${bname_esc}\"}]}"
                found=$((found + 1))
            done << EOF
$conf_list
EOF
        fi
    fi
    if [ $found -eq 0 ]; then
        c_json="[{\"id\":1,\"name\":\"Custom Configurations\",\"code\":\"CU\",\"cities\":[{\"id\":\"static\",\"name\":\"Static Config\",\"dns_name\":\"static\"}]}]"
    else
        c_json="${c_json}]"
    fi
    echo "$c_json"
}

api_get_recommended() {
    local f_key="$1"
    local f_val="$2"
    local limit="${3:-1}"

    # If an imported conf exists, parse its endpoint and pubkey
    local target_conf=""
    if [ -n "$f_val" ]; then
        if [ -f "${CONF_DIR}/outbound_vpn/${f_val}.conf" ]; then
            target_conf="${CONF_DIR}/outbound_vpn/${f_val}.conf"
        elif [ -f "${CONF_DIR}/${f_val}.conf" ]; then
            target_conf="${CONF_DIR}/${f_val}.conf"
        else
            target_conf=$(find "$CONF_DIR" -maxdepth 2 -type f \( -name "${f_val}.conf" -o -name "${f_val}" \) 2>/dev/null | grep -v "/inbound_server" | head -n1)
        fi
    elif [ -d "$CONF_DIR" ]; then
        target_conf=$(find "$CONF_DIR" -maxdepth 2 -type f -name "*.conf" 2>/dev/null | grep -v "/inbound_server" | head -n1)
    fi

    local host="custom.wireguard.local"
    local ip="10.0.0.1"
    local port="51820"
    local pubkey="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    local city="Static Config Mode"

    if [ -n "$target_conf" ] && [ -f "$target_conf" ]; then
        local ep=$(grep -i '^[[:space:]]*Endpoint' "$target_conf" | head -n1 | cut -d'=' -f2- | tr -d '\r ')
        local pk=$(grep -i '^[[:space:]]*PublicKey' "$target_conf" | head -n1 | cut -d'=' -f2- | tr -d '\r ')
        if [ -n "$ep" ]; then
            case "$ep" in
                \[*\]:*)
                    host=$(echo "$ep" | sed -E 's/^\[([^]]+)\]:.*$/\1/')
                    port=$(echo "$ep" | sed -E 's/^\[[^]]+\]:(.*)$/\1/')
                    ;;
                \[*\])
                    host=$(echo "$ep" | tr -d '[]')
                    port="51820"
                    ;;
                *)
                    host=$(echo "$ep" | cut -d':' -f1)
                    port=$(echo "$ep" | cut -s -d':' -f2)
                    ;;
            esac
            ip="$host"
        fi
        [ -n "$pk" ] && pubkey="$pk"
        city=$(basename "$target_conf" .conf)
    fi

    echo "HOSTNAME=${host}"
    echo "IP=${ip}"
    echo "PORT=${port:-51820}"
    echo "PUBKEY=${pubkey}"
    echo "LOAD=0"
    echo "CITY=${city}"
    echo "COUNTRY_CODE=CU"
    echo "---"
}

api_get_servers_by_city() {
    local target_conf=""
    if [ -d "$CONF_DIR" ]; then
        local conf_list=$(find "$CONF_DIR" -maxdepth 2 -type f -name "*.conf" 2>/dev/null | grep -v "/inbound_server" | sort)
        [ -n "$conf_list" ] || return 0
        while IFS= read -r f; do
            [ -f "$f" ] || continue
            local bname=$(basename "$f" .conf)
            local ep=$(grep -i '^[[:space:]]*Endpoint' "$f" | head -n1 | cut -d'=' -f2- | tr -d '\r ')
            local pk=$(grep -i '^[[:space:]]*PublicKey' "$f" | head -n1 | cut -d'=' -f2- | tr -d '\r ')
            local host=""
            case "$ep" in
                \[*\]:*) host=$(echo "$ep" | sed -E 's/^\[([^]]+)\]:.*$/\1/') ;;
                \[*\])   host=$(echo "$ep" | tr -d '[]') ;;
                *)       host=$(echo "$ep" | cut -d':' -f1) ;;
            esac
            [ -z "$host" ] && host="${bname}.local"
            [ -z "$pk" ] && pk="AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
            printf "%s|%s|0|%s\n" "$bname" "$host" "$pk"
        done << EOF
$conf_list
EOF
    fi
}

api_get_server_by_id() {
    api_get_recommended "hostname" "$1" 1
}

api_get_server_load() {
    echo "0"
}

api_get_city_pool() {
    api_get_recommended "" "" 1
}

api_fetch_credentials() {
    {
        echo "=========================================="
        echo "      📁 STATIC CONFIG MODE KEYS        "
        echo "=========================================="
        echo "In Static Config Mode, Private Keys are"
        echo "defined inside each .conf file:"
        echo ""
        echo "  [Interface]"
        echo "  PrivateKey = <44-char-base64-key>"
        echo ""
        echo "Manage your .conf files using Option 3"
        echo "from the main Cockpit dashboard."
        echo "=========================================="
    } >&2
    return 1
}

api_get_time_sync() {
    date
}

api_get_default_dns() {
    echo "1.1.1.1 1.0.0.1"
}

api_get_default_port() {
    echo "51820"
}

api_get_default_client_ip() {
    echo "10.0.0.2/24"
}

api_get_default_client_ipv6() {
    echo ""
}

api_get_supported_groups() {
    echo "standard|Standard (.conf)"
}

PROVIDER_DISPLAY_NAME="Static Config Mode"
PROVIDER_SUPPORTS_TOKENS=0
PROVIDER_SUPPORTS_POOLS=0
PROVIDER_SUPPORTS_PF=1
PROVIDER_SUPPORTS_OPENVPN=1
PROVIDER_NEEDS_KEY_REG=0
PROVIDER_CACHE_PREFIX="custom_"
PROVIDER_DEAL_SLUG=""
provider_dispatch "$@"

