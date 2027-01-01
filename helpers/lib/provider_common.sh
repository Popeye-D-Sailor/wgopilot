#!/bin/sh
# ==============================================================================
# Provider Common Library: Shared Relay/Cluster JSON Cache & Transport Engine
# Sourced by helpers/providers/*.sh (built-in and third-party adapters)
# ==============================================================================

CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"

_provider_fetch_stream() {
    local url="$1"
    local max_t="${2:-15}"
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        logger -t wgopilot "Provider HTTPS fetch aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
        echo "ERROR: Missing TLS CA bundle (/etc/ssl/certs/ca-certificates.crt). Install ca-bundle (apk add ca-bundle or opkg install ca-bundle)." >&2
        return 1
    fi
    if [ -n "$FETCH_HELPER" ] && [ -x "$FETCH_HELPER" ]; then
        "$FETCH_HELPER" "$url" 2>/dev/null
    elif command -v curl >/dev/null 2>&1; then
        curl -fs -A "Mozilla/5.0" --connect-timeout 5 -m "$max_t" "$url" 2>/dev/null
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch --timeout=10 -q -O - -U "Mozilla/5.0" "$url" 2>/dev/null
    else
        return 1
    fi
}

# Fetch HTTP Date header for boot clock sync (prefers curl HEAD, falls back to uclient-fetch)
provider_get_time_sync() {
    local url="$1"
    [ -n "$url" ] || return 1
    if command -v curl >/dev/null 2>&1; then
        curl -s -k -I --connect-timeout 4 -m 6 "$url" 2>&1 | grep -i '^date:' | head -n1 | cut -d' ' -f2-
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch --no-check-certificate --timeout=4 -s "$url" 2>&1 | grep -i '^Date:' | head -n1 | cut -d' ' -f3-
    else
        return 1
    fi
}

_provider_is_valid_json_file() {
    local j_file="$1"
    local j_mode="${2:-raw}"
    [ -s "$j_file" ] || return 1
    grep -qiE '<(html|!doctype|head|script)' "$j_file" 2>/dev/null && return 1
    if [ "$j_mode" = "proton_wg" ]; then
        awk '
            /^[[:space:]]*\{/ { in_b = 1; has_pk = 0; next }
            in_b && /"wgpubkey":[[:space:]]*"[^"]+"/ { has_pk = 1 }
            in_b && /\}/ { if (has_pk) ok = 1; in_b = 0 }
            END { exit((ok && !in_b) ? 0 : 1) }
        ' "$j_file" 2>/dev/null || return 1
        return 0
    fi
    awk '
        BEGIN { first = ""; last = ""; nonws = 0 }
        {
            s = $0
            gsub(/[ \t\r\n]+/, "", s)
            if (length(s) > 0) {
                if (first == "") first = substr(s, 1, 1)
                last = substr(s, length(s), 1)
                nonws += length(s)
            }
        }
        END {
            if (nonws <= 2) exit 1
            if (first == "[" && last == "]") exit 0
            if (first == "{" && last == "}") exit 0
            exit 1
        }
    ' "$j_file" 2>/dev/null || return 1
    if command -v jq >/dev/null 2>&1; then
        jq -e 'length > 0' "$j_file" >/dev/null 2>&1 || return 1
    elif command -v jsonfilter >/dev/null 2>&1; then
        jsonfilter -i "$j_file" -e '@' >/dev/null 2>&1 || return 1
    fi
    return 0
}

# Usage: provider_ensure_json_cache <cache_file> <url> <ttl_sec> <force> <grep_guard> [filter_mode]
# Prints <cache_file> on stdout and returns 0 when valid (fresh or stale fallback); returns 1 on failure.
provider_ensure_json_cache() {
    local c_file="$1"
    local url="$2"
    local ttl="${3:-300}"
    local force="${4:-0}"
    local guard="$5"
    local f_mode="${6:-raw}"

    mkdir -p "$CACHE_DIR" 2>/dev/null
    if [ "$force" != "1" ] && [ -s "$c_file" ]; then
        if type is_cache_fresh >/dev/null 2>&1; then
            if is_cache_fresh "$c_file" "$ttl" 100; then
                echo "$c_file"
                return 0
            fi
        else
            local now=$(date +%s 2>/dev/null)
            local mtime=""
            if command -v wgp_file_mtime >/dev/null 2>&1; then
                mtime=$(wgp_file_mtime "$c_file")
            else
                mtime=$(date -r "$c_file" +%s 2>/dev/null | tr -dc '0-9')
            fi
            if [ -n "$now" ] && [ -n "$mtime" ] && [ $((now - mtime)) -lt "$ttl" ]; then
                echo "$c_file"
                return 0
            fi
        fi
    fi

    local raw_f="${c_file}.raw.$$"
    local tmp_f="${c_file}.tmp.$$"
    local fetch_t=12
    case "$f_mode" in
        head1|proton_wg) fetch_t=15 ;;
    esac
    local fetch_rc=0
    rm -f "$raw_f" "$tmp_f" 2>/dev/null
    (
        umask 077
        _provider_fetch_stream "$url" "$fetch_t" > "$raw_f" 2>/dev/null
    ) || fetch_rc=$?

    if [ "$fetch_rc" -eq 0 ] && [ -s "$raw_f" ] && ! grep -qiE '<(html|!doctype|head|script)' "$raw_f" 2>/dev/null; then
        (
            umask 077
            case "$f_mode" in
                head1)
                    head -n 1 "$raw_f" > "$tmp_f" 2>/dev/null
                    ;;
                proton_wg)
                    awk '
                        /"vpn": "wireguard"/ { in_wg = 1; buf = "{\n  \"vpn\": \"wireguard\",\n"; next }
                        in_wg {
                            buf = buf $0 "\n"
                            if ($0 ~ /\}/) {
                                printf "%s", buf
                                in_wg = 0
                                buf = ""
                            }
                        }
                    ' "$raw_f" > "$tmp_f" 2>/dev/null
                    ;;
                *)
                    mv -f "$raw_f" "$tmp_f" 2>/dev/null
                    ;;
            esac
        )
    fi
    rm -f "$raw_f" 2>/dev/null

    if [ -s "$tmp_f" ] && { [ -z "$guard" ] || grep -q "$guard" "$tmp_f" 2>/dev/null; } && _provider_is_valid_json_file "$tmp_f" "$f_mode"; then
        mv -f "$tmp_f" "$c_file" 2>/dev/null
        chmod 600 "$c_file" 2>/dev/null
        echo "$c_file"
        return 0
    fi
    rm -f "$tmp_f" 2>/dev/null
    if [ -s "$c_file" ]; then
        echo "$c_file"
        return 0
    fi
    return 1
}

# Resolve lowercase provider ID from explicit PROVIDER_ID or script filename
_provider_id() {
    if [ -n "${PROVIDER_ID:-}" ]; then
        printf '%s\n' "$PROVIDER_ID" | tr 'A-Z' 'a-z'
    else
        basename "$0" .sh | tr 'A-Z' 'a-z'
    fi
}

_provider_deal_slug() {
    if [ -n "${PROVIDER_DEAL_SLUG+x}" ]; then
        printf '%s\n' "$PROVIDER_DEAL_SLUG"
    else
        _provider_id
    fi
}

_provider_cache_prefix() {
    if [ -n "${PROVIDER_CACHE_PREFIX:-}" ]; then
        printf '%s\n' "$PROVIDER_CACHE_PREFIX"
    else
        printf '%s_\n' "$(_provider_id)"
    fi
}

_provider_default_group_label() {
    local _g
    _g=$(printf '%s' "${1:-standard}" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_g" in
        double|double_vpn|multihop|secure_core) printf '%s\n' "Double VPN" ;;
        p2p) printf '%s\n' "P2P" ;;
        onion|onion_over_vpn|tor) printf '%s\n' "Onion Over VPN" ;;
        dedicated|dedicated_ip) printf '%s\n' "Dedicated IP" ;;
        static|static_ip) printf '%s\n' "Static IP" ;;
        streaming) printf '%s\n' "Streaming" ;;
        port_forward|port_forwarding) printf '%s\n' "Port Forwarding" ;;
        *) printf '%s\n' "Standard" ;;
    esac
}

_provider_jesc() {
    printf '%s' "$1" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

_provider_jbool() {
    [ "$1" = "1" ] && printf 'true' || printf 'false'
}

_provider_metadata_json() {
    local _id _name _tok _pool _pf _ovpn _kreg _port _dns _slug _cpref _carg _groups
    _id=$(_provider_id)
    _name="${PROVIDER_DISPLAY_NAME:-Provider}"
    _tok="${PROVIDER_SUPPORTS_TOKENS:-0}"
    _pool="${PROVIDER_SUPPORTS_POOLS:-0}"
    _pf="${PROVIDER_SUPPORTS_PF:-0}"
    _ovpn="${PROVIDER_SUPPORTS_OPENVPN:-1}"
    _kreg="${PROVIDER_NEEDS_KEY_REG:-0}"
    if type api_get_default_port >/dev/null 2>&1; then
        _port=$(api_get_default_port 2>/dev/null | tr -dc '0-9' | sed 's/^0*//')
    else
        _port="${PROVIDER_DEFAULT_PORT:-51820}"
    fi
    [ -z "$_port" ] && _port=51820
    if type api_get_default_dns >/dev/null 2>&1; then
        _dns=$(api_get_default_dns 2>/dev/null | tr -d '\r\n')
    else
        _dns="${PROVIDER_DEFAULT_DNS:-}"
    fi
    _slug=$(_provider_deal_slug)
    _cpref=$(_provider_cache_prefix)
    _carg="${PROVIDER_COUNTRY_ARG_TYPE:-iso}"
    if type api_get_supported_groups >/dev/null 2>&1; then
        _groups="[$(api_get_supported_groups 2>/dev/null | awk -F'|' '
            $1 != "" {
                k = $1; l = ($2 != "" ? $2 : $1)
                gsub(/\r/, "", k); gsub(/\\/, "\\\\", k); gsub(/"/, "\\\"", k)
                gsub(/\r/, "", l); gsub(/\\/, "\\\\", l); gsub(/"/, "\\\"", l)
                if (cnt++) printf ","
                printf "{\"key\":\"%s\",\"label\":\"%s\"}", k, l
            }
        ')]"
    else
        _groups='[{"key":"standard","label":"Standard"}]'
    fi

    printf '{"id":"%s","display_name":"%s","supports_tokens":%s,"supports_pools":%s,"supports_port_forwarding":%s,"supports_openvpn":%s,"needs_key_registration":%s,"default_port":%d,"default_dns":"%s","deal_slug":"%s","cache_prefix":"%s","country_arg_type":"%s","supported_groups":%s}\n' \
        "$(_provider_jesc "$_id")" \
        "$(_provider_jesc "$_name")" \
        "$(_provider_jbool "$_tok")" \
        "$(_provider_jbool "$_pool")" \
        "$(_provider_jbool "$_pf")" \
        "$(_provider_jbool "$_ovpn")" \
        "$(_provider_jbool "$_kreg")" \
        "$_port" \
        "$(_provider_jesc "$_dns")" \
        "$(_provider_jesc "$_slug")" \
        "$(_provider_jesc "$_cpref")" \
        "$(_provider_jesc "$_carg")" \
        "$_groups"
}

# Shared provider CLI dispatcher (eliminates repeated case blocks across provider adapters)
provider_dispatch() {
    case "$1" in
        get_provider_name)
            printf '%s\n' "${PROVIDER_DISPLAY_NAME:-Provider}"
            ;;
        get_supported_groups)
            if type api_get_supported_groups >/dev/null 2>&1; then
                api_get_supported_groups
            else
                printf '%s\n' "standard|Standard"
            fi
            ;;
        get_countries)
            api_get_countries_json
            ;;
        get_recommended)
            api_get_recommended "$2" "$3" "$4" "$5" "$6"
            ;;
        get_servers)
            api_get_servers_by_city "$2" "$3" "$4"
            ;;
        get_server_by_id)
            api_get_server_by_id "$2"
            ;;
        get_server_load)
            if type api_get_server_load >/dev/null 2>&1; then
                api_get_server_load "$2"
            else
                printf '%s\n' "0"
            fi
            ;;
        get_city_pool)
            if type api_get_city_pool >/dev/null 2>&1; then
                api_get_city_pool "$2" "$3" "$4"
            elif type api_get_recommended >/dev/null 2>&1; then
                api_get_recommended "city_id" "$3" 1 "${SERVER_GROUP:-standard}" "$4"
            fi
            ;;
        fetch_private_key|fetch_credentials)
            if type api_fetch_credentials >/dev/null 2>&1; then
                if [ -n "$3" ]; then
                    local _creds="${2}:${3}"
                    api_fetch_credentials "$_creds"
                    unset -v _creds
                else
                    api_fetch_credentials "$2"
                fi
            fi
            ;;
        fetch_auth_token)
            if type api_fetch_auth_token >/dev/null 2>&1; then
                if [ -n "$3" ]; then
                    local _creds="${2}:${3}"
                    api_fetch_auth_token "$_creds"
                    unset -v _creds
                else
                    api_fetch_auth_token "$2"
                fi
            fi
            ;;
        register_server_key)
            type api_register_server_key >/dev/null 2>&1 && api_register_server_key "$2" "$3" "$4"
            ;;
        get_time_sync)
            if type api_get_time_sync >/dev/null 2>&1; then
                api_get_time_sync
            else
                date
            fi
            ;;
        get_default_dns)
            if type api_get_default_dns >/dev/null 2>&1; then
                api_get_default_dns
            else
                printf '%s\n' "${PROVIDER_DEFAULT_DNS:-}"
            fi
            ;;
        get_default_port)
            if type api_get_default_port >/dev/null 2>&1; then
                api_get_default_port
            else
                printf '%s\n' "${PROVIDER_DEFAULT_PORT:-51820}"
            fi
            ;;
        get_default_client_ip)
            if type api_get_default_client_ip >/dev/null 2>&1; then
                api_get_default_client_ip
            else
                printf '%s\n' "${PROVIDER_DEFAULT_CLIENT_IP:-}"
            fi
            ;;
        get_default_client_ipv6)
            if type api_get_default_client_ipv6 >/dev/null 2>&1; then
                api_get_default_client_ipv6
            else
                printf '%s\n' "${PROVIDER_DEFAULT_CLIENT_IPV6:-}"
            fi
            ;;
        supports_tokens)
            printf '%s\n' "${PROVIDER_SUPPORTS_TOKENS:-0}"
            ;;
        supports_pools)
            printf '%s\n' "${PROVIDER_SUPPORTS_POOLS:-0}"
            ;;
        supports_port_forwarding)
            printf '%s\n' "${PROVIDER_SUPPORTS_PF:-0}"
            ;;
        get_domain_pattern)
            printf '%s\n' "${PROVIDER_DOMAIN_PATTERN:-}"
            ;;
        get_pool_domain_pattern)
            printf '%s\n' "${PROVIDER_POOL_DOMAIN_PATTERN:-}"
            ;;
        get_probe_host)
            printf '%s\n' "${PROVIDER_PROBE_HOST:-}"
            ;;
        supports_openvpn)
            printf '%s\n' "${PROVIDER_SUPPORTS_OPENVPN:-1}"
            ;;
        get_country_arg_type)
            printf '%s\n' "${PROVIDER_COUNTRY_ARG_TYPE:-iso}"
            ;;
        get_extra_known_dns)
            printf '%s\n' "${PROVIDER_EXTRA_KNOWN_DNS:-}"
            ;;
        get_group_label)
            local _lbl=""
            if type api_get_group_label >/dev/null 2>&1; then
                _lbl=$(api_get_group_label "$2")
            fi
            if [ -n "$_lbl" ]; then
                printf '%s\n' "$_lbl"
            else
                _provider_default_group_label "$2"
            fi
            ;;
        get_deal_slug)
            _provider_deal_slug
            ;;
        get_isp_dns_pattern)
            printf '%s\n' "${PROVIDER_ISP_DNS_PATTERN:-${PROVIDER_DISPLAY_NAME:-Provider}}"
            ;;
        get_cache_prefix)
            _provider_cache_prefix
            ;;
        needs_key_registration)
            printf '%s\n' "${PROVIDER_NEEDS_KEY_REG:-0}"
            ;;
        get_metadata_json)
            _provider_metadata_json
            ;;
        *)
            printf '%s\n' "${PROVIDER_DISPLAY_NAME:-Provider} Provider API Adapter"
            printf '%s\n' "Usage: $0 [get_provider_name|get_supported_groups|get_group_label|get_countries|get_recommended|get_servers|get_city_pool|get_server_by_id|get_server_load|fetch_credentials|fetch_auth_token|register_server_key|get_time_sync|get_default_dns|get_default_port|get_default_client_ip|get_default_client_ipv6|supports_tokens|supports_pools|supports_port_forwarding|supports_openvpn|needs_key_registration|get_domain_pattern|get_pool_domain_pattern|get_probe_host|get_country_arg_type|get_extra_known_dns|get_deal_slug|get_isp_dns_pattern|get_cache_prefix|get_metadata_json]"
            ;;
    esac
}
