#!/bin/sh
# ==============================================================================
# Helper: Country, City Pool, Direct Server & Smart Provider Resolver
# ==============================================================================

RAW_INPUT="$1"
INPUT=$(printf '%s' "$RAW_INPUT" | tr -d '\r\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e 's/[[:space:]][[:space:]]*/-/g')

if [ -z "$INPUT" ]; then
    echo "ERROR: No location or server target provided." >&2
    exit 1
fi

REQ_PROV="${PROVIDER:-}"
HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config
[ -n "$REQ_PROV" ] && PROVIDER="$REQ_PROV"

BUILD_CACHE="${HELPER_BUILD_CACHE:-${HELPERS_DIR}/build_cache.sh}"
PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")

TARGET=$(echo "$INPUT" | tr 'A-Z' 'a-z')
TARGET_UPPER=$(echo "$INPUT" | tr 'a-z' 'A-Z')

CACHE_DIR="${DIR_CACHE:-${CACHE_DIR:-/tmp/wgopilot_cache}}"
CACHE_FILE="$CACHE_DIR/countries.json"
CACHE_COUNTRIES="$CACHE_DIR/countries_sorted.txt"

# ==============================================================================
# 0. Saved WireGuard Config Files Target (wg_config)
#    Checked BEFORE provider cache build so static .conf files resolve offline!
# ==============================================================================
if [ "$RAW_INPUT" != "--list-countries" ]; then
    MATCH_CONF=""
    _allow_conf_lookup=0
    case "$TARGET" in
        *.conf|*/*) _allow_conf_lookup=1 ;;
    esac
    if ! is_provider_automated "${PROVIDER:-nordvpn}" || [ "${GATE_SELECT:-}" = "custom" ]; then
        _allow_conf_lookup=1
    fi
    if [ "$_allow_conf_lookup" = "1" ]; then
        t_base=$(basename "$TARGET")
        for _cand in \
            "${CONFIG_DIR}/custom/outbound_vpn/${t_base}.conf" \
            "${CONFIG_DIR}/custom/outbound_vpn/${t_base}" \
            "${CONFIG_DIR}/custom/${t_base}.conf" \
            "${CONFIG_DIR}/custom/${t_base}" \
            "${CONFIG_DIR}/custom/${TARGET}.conf" \
            "${CONFIG_DIR}/custom/${TARGET}" \
            "${CONFIG_DIR}/${TARGET}.conf" \
            "${CONFIG_DIR}/${TARGET}"; do
            if [ -f "$_cand" ]; then
                MATCH_CONF="$_cand"
                break
            fi
        done
        if [ -z "$MATCH_CONF" ] && [ -f "$RAW_INPUT" ]; then
            MATCH_CONF="$RAW_INPUT"
        fi
        if [ -z "$MATCH_CONF" ]; then
            MATCH_CONF=$(find "${CONFIG_DIR}/custom" -type f ! -path "*/inbound_server/*" ! -path "*/standby/*" \( -iname "${t_base}.conf" -o -iname "${t_base}" \) 2>/dev/null | head -n1)
        fi
        if [ -z "$MATCH_CONF" ]; then
            MATCH_CONF=$(find "$CONFIG_DIR" -type f ! -path "*/inbound_server/*" ! -path "*/standby/*" \( -iname "${t_base}.conf" -o -iname "${t_base}" \) 2>/dev/null | head -n1)
        fi
    fi
    if [ -n "$MATCH_CONF" ] && [ -f "$MATCH_CONF" ]; then
        RAW_EP=$(parse_conf_value "$MATCH_CONF" "Endpoint")
        PUB_KEY=$(parse_conf_value "$MATCH_CONF" "PublicKey")
        if [ -n "$RAW_EP" ] && [ -n "$PUB_KEY" ]; then
            HOST=$(parse_endpoint_host "$RAW_EP")
            PORT=$(parse_endpoint_port "$RAW_EP")
            [ -z "$PORT" ] && PORT="51820"
            echo "TYPE=RESOLVED"
            echo "ENDPOINT=$(format_endpoint_host_port "$HOST" "$PORT")"
            echo "PUBKEY=${PUB_KEY}"
            echo "HOSTNAME=${TARGET}"
            exit 0
        fi
    fi
fi

if [ ! -s "$CACHE_COUNTRIES" ] || [ ! -s "$CACHE_FILE" ]; then
    if is_provider_automated "${PROVIDER:-nordvpn}"; then
        sh "$BUILD_CACHE" "${PROVIDER:-nordvpn}" >&2
    fi
fi

# ==============================================================================
# 1. Direct Server Target (e.g. us10452, us10452.nordvpn.com, us-atl.prod.surfshark.com)
# ==============================================================================
SRV_TARGET="${TARGET%%.*}"
IS_PROVIDER_FQDN=0
case "$TARGET" in
    *.nordvpn.com|*.relays.mullvad.net|*.protonvpn.net|*.prod.surfshark.com|*.privacy.network)
        IS_PROVIDER_FQDN=1
        ;;
esac
_is_direct_srv=0
if [ "$IS_PROVIDER_FQDN" = "1" ]; then
    _is_direct_srv=1
else
    case "$SRV_TARGET" in
        [a-z][a-z][0-9]*|[a-z][a-z]-[a-z0-9]*)
            if echo "$SRV_TARGET" | grep -qE '^([a-z]{2}[0-9]+|[a-z]{2}-[a-z0-9-]+)$'; then
                _is_direct_srv=1
            fi
            ;;
    esac
fi
if [ "$_is_direct_srv" = "1" ]; then
    REC_OUT=$(sh "$PROVIDER_SCRIPT" get_server_by_id "$SRV_TARGET")
    PUB_KEY=""
    SERVER_IP=""
    HOST_NAME=""
    SRV_LOAD=""
    while IFS= read -r _rl || [ -n "$_rl" ]; do
        case "$_rl" in
            PUBKEY=*)   PUB_KEY="${_rl#*=}" ;;
            IP=*)       SERVER_IP="${_rl#*=}" ;;
            HOSTNAME=*) HOST_NAME="${_rl#*=}" ;;
            LOAD=*)     SRV_LOAD="${_rl#*=}" ;;
        esac
    done <<EOF
$REC_OUT
EOF

    FINAL_TARGET="${SERVER_IP:-${HOST_NAME}}"

    if [ -n "$PUB_KEY" ] && [ -n "$FINAL_TARGET" ]; then
        DEF_PORT=$(get_provider_default_port "$PROVIDER_SCRIPT")
        [ -z "$DEF_PORT" ] && DEF_PORT="51820"
        echo "TYPE=RESOLVED"
        echo "ENDPOINT=${FINAL_TARGET}:${DEF_PORT}"
        echo "PUBKEY=${PUB_KEY}"
        [ -n "$SERVER_IP" ] && echo "IP=${SERVER_IP}"
        [ -n "$HOST_NAME" ] && echo "HOSTNAME=${HOST_NAME}"
        echo "LOAD=${SRV_LOAD:-0}"
        exit 0
    elif echo "$SRV_TARGET" | grep -qE '^[a-z]{2}[0-9]+$'; then
        echo "ERROR: Specific server '${TARGET}' not found." >&2
        exit 1
    fi
fi

# ==============================================================================
# 2. Country Menu Listing
# ==============================================================================
if [ "$RAW_INPUT" = "--list-countries" ]; then
    if ! is_provider_automated "${PROVIDER:-nordvpn}"; then
        echo "ERROR: Provider '${PROVIDER:-custom}' has no automated country catalog (Static Config mode)." >&2
        exit 1
    fi
    if [ -s "$CACHE_COUNTRIES" ]; then
        cat "$CACHE_COUNTRIES"
        exit 0
    fi
    echo "ERROR: Automated country catalog unavailable for '${PROVIDER:-nordvpn}'." >&2
    exit 1
fi

# ==============================================================================
# 3. Specific Country -> City Pools
# ==============================================================================
if [ ${#TARGET} -eq 2 ]; then
    PACKED_CITIES_FILE="$CACHE_DIR/cities_by_cc.txt"
    if [ -s "$PACKED_CITIES_FILE" ]; then
        PACKED_LINE=$(grep -i "^${TARGET_UPPER}|" "$PACKED_CITIES_FILE" 2>/dev/null | head -n1 | cut -d'|' -f2-)
        if [ -n "$PACKED_LINE" ]; then
            PACKED_LINE=$(printf '%s\n' "$PACKED_LINE" | tr ' ' '\n' | awk 'NF' | sort -f -u | tr '\n' ' ' | sed 's/ *$//')
            echo "TYPE=COUNTRY_MENU"
            echo "COUNTRY=$TARGET_UPPER"
            echo "CITIES=$PACKED_LINE"
            exit 0
        fi
    fi
    CACHE_CITY_LIST="$CACHE_DIR/cities_${TARGET_UPPER}.txt"
    if [ -s "$CACHE_CITY_LIST" ]; then
        cat "$CACHE_CITY_LIST"
        exit 0
    fi

    COUNTRY_CITIES=$(awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$CACHE_FILE" | awk -v cc="\"code\":\"$TARGET_UPPER\"" '
    $0 ~ cc { flag=1 }
    flag && $0 ~ /"code":"/ && $0 !~ cc { exit }
    flag && /"dns_name":"/ {
        match($0, /"dns_name":"[^"]*"/)
        if(RSTART) {
            s = substr($0, RSTART, RLENGTH)
            split(s, a, "\"")
            print a[4]
        }
    }')

    if [ -n "$COUNTRY_CITIES" ]; then
        FLAT_CITIES=$(printf '%s\n' "$COUNTRY_CITIES" | tr ' ' '\n' | awk 'NF' | sort -f -u | tr '\n' ' ' | sed 's/ *$//')
        {
            echo "TYPE=COUNTRY_MENU"
            echo "COUNTRY=$TARGET_UPPER"
            echo "CITIES=$FLAT_CITIES"
        } > "${CACHE_CITY_LIST}.tmp.$$" && mv -f "${CACHE_CITY_LIST}.tmp.$$" "$CACHE_CITY_LIST"
        cat "$CACHE_CITY_LIST"
        exit 0
    fi
fi

# ==============================================================================
# 4. Check Custom Aliases (Airport Codes) & Built-in Airport Database
# ==============================================================================
CITY_SEARCH="$TARGET"
COUNTRY_CODE_HINT=""
FORCE_POOL_MODE=0
case "$TARGET" in
    *.[a-z][a-z].wg.nordhold.net)
        CITY_SEARCH="${TARGET%%.*}"
        _nh_rest="${TARGET#*.}"
        COUNTRY_CODE_HINT=$(printf '%s' "${_nh_rest%%.*}" | tr 'a-z' 'A-Z')
        [ "$2" != "--standalone" ] && [ "$2" != "--list-servers" ] && [ "${WGOPILOT_FORCE_SERVER:-0}" != "1" ] && FORCE_POOL_MODE=1
        ;;
    *:*)
        CITY_SEARCH="${TARGET%%:*}"
        _cc_raw="${TARGET#*:}"
        _cc_raw="${_cc_raw%%:*}"
        COUNTRY_CODE_HINT=$(printf '%s' "$_cc_raw" | tr 'a-z' 'A-Z')
        ;;
esac
if [ -f "$ALIAS_FILE" ]; then
    ALIAS_MATCH=$(grep -i "^${TARGET}=" "$ALIAS_FILE" | cut -d"=" -f2- | tr -d '\r ' | head -n1)
    if [ -n "$ALIAS_MATCH" ]; then
        CITY_SEARCH=$(echo "$ALIAS_MATCH" | cut -d':' -f1)
        COUNTRY_CODE_HINT=$(echo "$ALIAS_MATCH" | cut -d':' -f2 | tr 'a-z' 'A-Z')
    fi
fi

AIRPORTS_FILE="${INSTALL_DIR}/helpers/airports.txt"
if [ -z "$COUNTRY_CODE_HINT" ] && [ -f "$AIRPORTS_FILE" ]; then
    TARGET_LOWER=$(echo "$TARGET" | tr -d '\r ' | tr 'A-Z' 'a-z')
    AIRPORT_MATCH=$(grep -i "=${TARGET_LOWER}$" "$AIRPORTS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f1)
    if [ -n "$AIRPORT_MATCH" ]; then
        CITY_SEARCH=$(echo "$AIRPORT_MATCH" | cut -d':' -f1)
        COUNTRY_CODE_HINT=$(echo "$AIRPORT_MATCH" | cut -d':' -f2 | tr 'a-z' 'A-Z')
    else
        CITY_MATCH=$(grep -i "^${TARGET_LOWER}:" "$AIRPORTS_FILE" 2>/dev/null | head -n1)
        if [ -n "$CITY_MATCH" ]; then
            CITY_SEARCH=$(echo "$CITY_MATCH" | cut -d':' -f1)
            COUNTRY_CODE_HINT=$(echo "$CITY_MATCH" | cut -d':' -f2 | cut -d'=' -f1 | tr 'a-z' 'A-Z')
        fi
    fi
fi

# ==============================================================================
# 5. Extract Country ID & Country Code from Cache (Single-Pass across all 5 Providers)
# ==============================================================================
COUNTRY_ID=""
if [ -s "$CACHE_FILE" ]; then
    CACHE_MATCH=$(awk '{gsub(/\{"id":/, "\n{\"id\":"); print}' "$CACHE_FILE" | awk -v cc_hint="$COUNTRY_CODE_HINT" -v city="\"dns_name\":\"$CITY_SEARCH\"" '
    /"cities":\[/ {
        curr_cid = ""; curr_cc = ""
        if (match($0, /^\{"id":[^,]+/)) {
            curr_cid = substr($0, 7, RLENGTH - 6)
            gsub(/"/, "", curr_cid)
        }
        if (match($0, /"code":"[A-Z]+"/)) {
            curr_cc = substr($0, RSTART + 8, RLENGTH - 9)
        }
        if (cc_hint != "" && curr_cc == cc_hint && fallback_cid == "") {
            fallback_cid = curr_cid
        }
    }
    $0 ~ city {
        if (cc_hint == "" || curr_cc == cc_hint) {
            printf "%s|%s\n", curr_cid, curr_cc
            found = 1
            exit
        }
        if (any_cid == "") {
            any_cid = curr_cid; any_cc = curr_cc
        }
    }
    END {
        if (!found) {
            if (fallback_cid != "") printf "%s|%s\n", fallback_cid, cc_hint
            else if (any_cid != "") printf "%s|%s\n", any_cid, any_cc
        }
    }')
    if [ -n "$CACHE_MATCH" ]; then
        COUNTRY_ID=$(echo "$CACHE_MATCH" | cut -d'|' -f1)
        [ -z "$COUNTRY_CODE_HINT" ] && COUNTRY_CODE_HINT=$(echo "$CACHE_MATCH" | cut -d'|' -f2)
    fi
fi

if [ -z "$COUNTRY_ID" ]; then
    echo "ERROR: Destination '$CITY_SEARCH' not found in provider database." >&2
    exit 1
fi

# ==============================================================================
# 6. Gate Select Mode Handling (Pool Gateway vs Fastest Server vs Manual)
# ==============================================================================
FORCE_LIST="$2"
TERM_MODE=$(get_gate_select_mode)
{ [ "$FORCE_POOL_MODE" = "1" ] || [ "${WGOPILOT_FORCE_POOL:-0}" = "1" ]; } && TERM_MODE="pool"
[ "${WGOPILOT_FORCE_SERVER:-0}" = "1" ] && TERM_MODE="server"

if [ "$FORCE_LIST" = "--standalone" ] || [ "$FORCE_LIST" = "--list-servers" ]; then
    TERM_MODE="manual"
fi

CURR_PROV="${PROVIDER:-nordvpn}"

# Mode 1: Auto (Pool Gateway) - Direct Fast-Path to Regional Pool Gateway
if [ "$TERM_MODE" = "pool" ] && provider_supports_pools "$CURR_PROV" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
    POOL_OUT=$(sh "$PROVIDER_SCRIPT" get_city_pool "$COUNTRY_ID" "$CITY_SEARCH" "$COUNTRY_CODE_HINT" 2>/dev/null)
    POOL_HOST=""; POOL_IP=""; POOL_PK=""; POOL_LOAD=""
    while IFS= read -r _pl || [ -n "$_pl" ]; do
        case "$_pl" in
            HOSTNAME=*) POOL_HOST="${_pl#*=}" ;;
            IP=*)       POOL_IP="${_pl#*=}" ;;
            PUBKEY=*)   POOL_PK="${_pl#*=}" ;;
            LOAD=*)     POOL_LOAD="${_pl#*=}" ;;
        esac
    done <<EOF
$POOL_OUT
EOF
    POOL_PK=$(printf '%s' "$POOL_PK" | tr -d '\r\n ')
    POOL_LOAD=$(printf '%s' "$POOL_LOAD" | tr -dc '0-9')
    if [ -n "$POOL_HOST" ] && is_wireguard_key_valid "$POOL_PK"; then
        DEF_PORT=$(get_provider_default_port "$PROVIDER_SCRIPT")
        echo "TYPE=RESOLVED"
        echo "ENDPOINT=${POOL_IP:-$POOL_HOST}:${DEF_PORT:-51820}"
        echo "IP=${POOL_IP:-$POOL_HOST}"
        echo "PUBKEY=${POOL_PK}"
        echo "HOSTNAME=${POOL_HOST}"
        [ -n "$CITY_SEARCH" ] && echo "CITY=${CITY_SEARCH}${COUNTRY_CODE_HINT:+:${COUNTRY_CODE_HINT}}"
        echo "LOAD=${POOL_LOAD:-0}"
        exit 0
    fi
fi

# ==============================================================================
# 7. Fetch Server Pool for City (Sorted by Load)
# ==============================================================================
SRV_COUNTRY_ARG="$COUNTRY_ID"
if [ "$(provider_cap "$CURR_PROV" get_country_arg_type "iso")" = "iso" ]; then
    SRV_COUNTRY_ARG="${COUNTRY_CODE_HINT:-$COUNTRY_ID}"
fi
CITY_SERVERS=$(sh "$PROVIDER_SCRIPT" get_servers "$SRV_COUNTRY_ARG" "$CITY_SEARCH" "$SERVER_GROUP")

if [ -z "$CITY_SERVERS" ]; then
    # If discrete servers failed to fetch but pool is available, fallback to pool only for standard group
    if provider_supports_pools "$CURR_PROV" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
        POOL_OUT=$(sh "$PROVIDER_SCRIPT" get_city_pool "$COUNTRY_ID" "$CITY_SEARCH" "$COUNTRY_CODE_HINT" 2>/dev/null)
        POOL_HOST=""; POOL_IP=""; POOL_PK=""
        while IFS= read -r _pl || [ -n "$_pl" ]; do
            case "$_pl" in
                HOSTNAME=*) POOL_HOST="${_pl#*=}" ;;
                IP=*)       POOL_IP="${_pl#*=}" ;;
                PUBKEY=*)   POOL_PK="${_pl#*=}" ;;
            esac
        done <<EOF
$POOL_OUT
EOF
        POOL_PK=$(printf '%s' "$POOL_PK" | tr -d '\r\n ')
        if [ -n "$POOL_HOST" ] && is_wireguard_key_valid "$POOL_PK"; then
            DEF_PORT=$(get_provider_default_port "$PROVIDER_SCRIPT")
            echo "TYPE=RESOLVED"
            echo "ENDPOINT=${POOL_IP:-$POOL_HOST}:${DEF_PORT:-51820}"
            echo "IP=${POOL_IP:-$POOL_HOST}"
            echo "PUBKEY=${POOL_PK}"
            echo "HOSTNAME=${POOL_HOST}"
            [ -n "$CITY_SEARCH" ] && echo "CITY=${CITY_SEARCH}${COUNTRY_CODE_HINT:+:${COUNTRY_CODE_HINT}}"
            echo "LOAD=0"
            exit 0
        fi
    fi
    grp_hint=""
    [ -n "$SERVER_GROUP" ] && [ "$SERVER_GROUP" != "standard" ] && grp_hint=" in group '$SERVER_GROUP'"
    echo "ERROR: No active VPN servers found for '$CITY_SEARCH'${grp_hint}." >&2
    exit 1
fi

# Mode 2: Manual (Select) - Output Full List for Interactive Picker
if [ "$TERM_MODE" = "manual" ]; then
    echo "TYPE=SERVER_LIST"
    echo "CITY=$CITY_SEARCH"
    [ -n "$COUNTRY_CODE_HINT" ] && echo "COUNTRY_CODE=$COUNTRY_CODE_HINT"
    if provider_supports_pools "$CURR_PROV" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
        POOL_OUT=$(sh "$PROVIDER_SCRIPT" get_city_pool "$COUNTRY_ID" "$CITY_SEARCH" "$COUNTRY_CODE_HINT" 2>/dev/null)
        POOL_HOST=""
        while IFS= read -r _pl || [ -n "$_pl" ]; do
            case "$_pl" in
                HOSTNAME=*) POOL_HOST="${_pl#*=}" ;;
            esac
        done <<EOF
$POOL_OUT
EOF
        [ -n "$POOL_HOST" ] && echo "POOL_HOST=$POOL_HOST"
    fi
    echo "SERVERS_BEGIN"
    echo "$CITY_SERVERS"
    echo "SERVERS_END"
    exit 0
fi

# Mode 3: Fastest Server (or fallback from Pool Gateway) - Connect to Lowest Load Server
_excl_host=$(printf '%s' "${WGOPILOT_EXCLUDE_HOST:-}" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
_excl_ip=$(printf '%s' "${WGOPILOT_EXCLUDE_IP:-}" | tr -d '\r\n ')
TOP_SERVER=""
if [ -n "$_excl_host" ] || [ -n "$_excl_ip" ]; then
    TOP_SERVER=$(printf '%s\n' "$CITY_SERVERS" | awk -F'|' -v eh="$_excl_host" -v ei="$_excl_ip" '
        {
            h = tolower($1); gsub(/[ \r\n]/, "", h)
            ip = $2; gsub(/[ \r\n]/, "", ip)
            if ((eh != "" && h == eh) || (ei != "" && ip == ei)) next
            print $0
            exit
        }
    ')
fi
[ -z "$TOP_SERVER" ] && TOP_SERVER=$(printf '%s\n' "$CITY_SERVERS" | head -n 1)

SERVER_HOST=""
SERVER_IP=""
SERVER_LOAD=""
SERVER_PUBKEY=""
_srv_rest=""
IFS='|' read -r SERVER_HOST SERVER_IP SERVER_LOAD SERVER_PUBKEY _srv_rest <<EOF
$TOP_SERVER
EOF
SERVER_HOST=$(printf '%s' "$SERVER_HOST" | tr -d '\r\n ')
SERVER_IP=$(printf '%s' "$SERVER_IP" | tr -d '\r\n ')
SERVER_LOAD=$(printf '%s' "$SERVER_LOAD" | tr -dc '0-9')
[ -z "$SERVER_LOAD" ] && SERVER_LOAD="0"
SERVER_PUBKEY=$(printf '%s' "$SERVER_PUBKEY" | tr -d '\r\n ')

FINAL_TARGET="${SERVER_IP:-$SERVER_HOST}"

if [ -n "$FINAL_TARGET" ] && is_wireguard_key_valid "$SERVER_PUBKEY"; then
    DEF_PORT=$(get_provider_default_port "$PROVIDER_SCRIPT")
    [ -z "$DEF_PORT" ] && DEF_PORT="51820"
    echo "TYPE=RESOLVED"
    echo "ENDPOINT=${FINAL_TARGET}:${DEF_PORT}"
    echo "PUBKEY=${SERVER_PUBKEY}"
    echo "IP=${SERVER_IP}"
    echo "HOSTNAME=${SERVER_HOST}"
    [ -n "$CITY_SEARCH" ] && echo "CITY=${CITY_SEARCH}${COUNTRY_CODE_HINT:+:${COUNTRY_CODE_HINT}}"
    echo "LOAD=${SERVER_LOAD}"
    exit 0
fi

echo "ERROR: Failed to resolve recommended server for '$CITY_SEARCH'." >&2
exit 1
