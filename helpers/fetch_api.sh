#!/bin/sh
# ==============================================================================
# Helper: Resilient API Fetcher with Isolated WAN Fallback & Direct DNS
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

URL="$1"
HEADER="$2" # Optional header (e.g. "Authorization: Bearer <token>")

if [ -z "$URL" ]; then
    echo "ERROR: No URL provided to fetch_api.sh" >&2
    exit 1
fi

_fa_curl_esc() {
    printf '%s' "$1" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

_fa_require_ca() {
    case "$1" in
        https://*)
            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                echo "ERROR: CA certificate bundle (/etc/ssl/certs/ca-certificates.crt) is missing; refusing insecure TLS request." >&2
                exit 1
            fi
            ;;
    esac
}

_is_valid_api_resp() {
    local _body="$1" _code="${2:-}"
    [ -z "$_body" ] && return 1
    case "$_code" in
        ''|*[!0-9]*) ;;
        *)
            if [ "$_code" -eq 0 ] 2>/dev/null || [ "$_code" -ge 400 ] 2>/dev/null; then
                return 1
            fi
            ;;
    esac
    if printf '%s' "$_body" | sed '/^[[:space:]]*$/d' | head -n 5 | grep -qiE '^[[:space:]]*(<!DOCTYPE|<html)'; then
        return 1
    fi
    return 0
}

# ------------------------------------------------------------------------------
# Attempt 1: Standard Route (Fast path when VPN tunnel is healthy)
# ------------------------------------------------------------------------------
if [ "${WGOPILOT_TUNNEL_STALLED:-0}" != "1" ] && is_tunnel_active; then
    if command -v curl >/dev/null 2>&1; then
        _fa_require_ca "$URL"
        if [ -n "$HEADER" ]; then
            _RAW_RESP=$(printf 'header = "%s"\n' "$(_fa_curl_esc "$HEADER")" | curl -s -m 10 -w '\n%{http_code}' -K - "$URL" 2>/dev/null)
        else
            _RAW_RESP=$(curl -s -m 10 -w '\n%{http_code}' "$URL" 2>/dev/null)
        fi
        HTTP_CODE=$(printf '%s' "$_RAW_RESP" | tail -n 1 | tr -dc '0-9')
        RESP=$(printf '%s' "$_RAW_RESP" | sed '$d')
        if _is_valid_api_resp "$RESP" "$HTTP_CODE"; then
            printf '%s\n' "$RESP"
            exit 0
        fi
    else
        RESP=$(http_get "$URL" 10 "$HEADER")
        if _is_valid_api_resp "$RESP" ""; then
            printf '%s\n' "$RESP"
            exit 0
        fi
    fi
fi

# ------------------------------------------------------------------------------
# Attempt 2: Tunnel Stalled/Down -> Script-Only WAN Fallback
# Bypasses the tunnel by directly binding to WAN or pinning ephemeral /32 routes.
# Does NOT modify global default routes, does NOT drop the Kill Switch, and
# immediately removes any temporary /32 route on exit via trap!
# ------------------------------------------------------------------------------
WAN_DEV=$(detect_wan_dev)
WAN_GW=$(detect_wan_gw)
TMP_API_ROUTE=""

cleanup_fetch_routes() {
    if [ -n "$TMP_API_ROUTE" ]; then
        ip route del "$TMP_API_ROUTE" via "$WAN_GW" dev "$WAN_DEV" 2>/dev/null
        ip route del "$TMP_API_ROUTE" dev "$WAN_DEV" 2>/dev/null
    fi
    if ! is_user_static_route "1.0.0.1"; then
        ip route del 1.0.0.1/32 via "$WAN_GW" dev "$WAN_DEV" 2>/dev/null
        ip route del 1.0.0.1/32 dev "$WAN_DEV" 2>/dev/null
    fi
    if ! is_user_static_route "1.1.1.1"; then
        ip route del 1.1.1.1/32 via "$WAN_GW" dev "$WAN_DEV" 2>/dev/null
        ip route del 1.1.1.1/32 dev "$WAN_DEV" 2>/dev/null
    fi
}
trap 'cleanup_fetch_routes' EXIT INT TERM HUP

# Resolve hostname explicitly as root (uid 0) using ephemeral 1.0.0.1/32 WAN route
HOST_NAME=$(printf '%s' "$URL" | awk '{
    u = $0
    sub(/^[A-Za-z][A-Za-z0-9+.-]*:\/\//, "", u)
    sub(/[\/?#].*$/, "", u)
    sub(/^.*@/, "", u)
    if (substr(u, 1, 1) == "[") {
        sub(/^\[/, "", u)
        sub(/\].*$/, "", u)
    } else {
        sub(/:[0-9]+$/, "", u)
    }
    print u
}')
RESOLVED_IP=""
RESOLVE_OPT=""
if [ -n "$HOST_NAME" ]; then
    RESOLVED_IP=$(resolve_domain_ip "$HOST_NAME")
    if [ -n "$RESOLVED_IP" ] && [ "$RESOLVED_IP" != "$HOST_NAME" ]; then
        _res_host="$HOST_NAME"
        case "$_res_host" in *:*) _res_host="[${_res_host}]" ;; esac
        RESOLVE_OPT="--resolve ${_res_host}:443:${RESOLVED_IP} --resolve ${_res_host}:80:${RESOLVED_IP}"
        TMP_API_ROUTE="${RESOLVED_IP}/32"
        if [ -n "$WAN_GW" ]; then
            ip route replace "$TMP_API_ROUTE" via "$WAN_GW" dev "$WAN_DEV" 2>/dev/null
        else
            ip route replace "$TMP_API_ROUTE" dev "$WAN_DEV" 2>/dev/null
        fi
    fi
fi

# Attempt fetch directly bound to WAN device with strict TLS certificate verification
HTTP_CODE=""
if command -v curl >/dev/null 2>&1; then
    _fa_require_ca "$URL"
    if [ -n "$HEADER" ]; then
        _FA_ESC_HDR=$(_fa_curl_esc "$HEADER")
        _RAW_RESP=$(printf 'header = "%s"\n' "$_FA_ESC_HDR" | curl -s -m 10 -w '\n%{http_code}' --interface "$WAN_DEV" $RESOLVE_OPT -K - "$URL" 2>/dev/null)
        HTTP_CODE=$(printf '%s' "$_RAW_RESP" | tail -n 1 | tr -dc '0-9')
        RESP=$(printf '%s' "$_RAW_RESP" | sed '$d')
        if { [ -z "$RESP" ] || [ -z "$HTTP_CODE" ] || [ "$HTTP_CODE" = "000" ]; } && [ -n "$RESOLVE_OPT" ]; then
            _RAW_RESP=$(printf 'header = "%s"\n' "$_FA_ESC_HDR" | curl -s -m 10 -w '\n%{http_code}' $RESOLVE_OPT -K - "$URL" 2>/dev/null)
            HTTP_CODE=$(printf '%s' "$_RAW_RESP" | tail -n 1 | tr -dc '0-9')
            RESP=$(printf '%s' "$_RAW_RESP" | sed '$d')
        fi
    else
        _RAW_RESP=$(curl -s -m 10 -w '\n%{http_code}' --interface "$WAN_DEV" $RESOLVE_OPT "$URL" 2>/dev/null)
        HTTP_CODE=$(printf '%s' "$_RAW_RESP" | tail -n 1 | tr -dc '0-9')
        RESP=$(printf '%s' "$_RAW_RESP" | sed '$d')
        if { [ -z "$RESP" ] || [ -z "$HTTP_CODE" ] || [ "$HTTP_CODE" = "000" ]; } && [ -n "$RESOLVE_OPT" ]; then
            _RAW_RESP=$(curl -s -m 10 -w '\n%{http_code}' $RESOLVE_OPT "$URL" 2>/dev/null)
            HTTP_CODE=$(printf '%s' "$_RAW_RESP" | tail -n 1 | tr -dc '0-9')
            RESP=$(printf '%s' "$_RAW_RESP" | sed '$d')
        fi
    fi
    if _is_valid_api_resp "$RESP" "$HTTP_CODE"; then
        printf '%s\n' "$RESP"
        exit 0
    fi
fi

# Fallback to standard http_get guided out WAN via the temporary /32 host route
if [ -n "$TMP_API_ROUTE" ] && { [ -z "$HTTP_CODE" ] || [ "$HTTP_CODE" = "000" ]; }; then
    RESP=$(http_get "$URL" 10 "$HEADER")
    if _is_valid_api_resp "$RESP" ""; then
        printf '%s\n' "$RESP"
        exit 0
    fi
fi

echo "ERROR: Failed to fetch API response from $URL via tunnel and WAN fallback." >&2
exit 1
