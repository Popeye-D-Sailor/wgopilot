#!/bin/sh
# ==============================================================================
# Helper: Autopilot (Tunnel Watchdog Daemon with Smart Traffic Guard)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
case "$1" in
    --silent|--ddns-sync|--ddns-sync-json|--dismiss-advisory|--source-only)
        WGOPILOT_NO_TUI=1
        ;;
esac
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

# If Standby or 3-Press Cover Mode paused autopilot, exit (skip when sourced)
[ "$1" != "--source-only" ] && [ -f /tmp/wgopilot_standby_paused ] && exit 0

_AP_CONF_JUST_LOADED=0
[ "$1" != "--source-only" ] && _AP_CONF_JUST_LOADED=1
PROVIDER_SCRIPT=$(get_provider_script "${PROVIDER:-nordvpn}")
LOAD_THRESHOLD="${LOAD_THRESHOLD:-${DEFAULT_LOAD_THRESHOLD:-80}}"
case "$LOAD_THRESHOLD" in ''|*[!0-9]*) LOAD_THRESHOLD=$(printf '%s' "$LOAD_THRESHOLD" | tr -dc '0-9') ;; esac
LOAD_THRESHOLD=${LOAD_THRESHOLD:-${DEFAULT_LOAD_THRESHOLD:-80}}
OVPN_PING_FAIL_FILE="/tmp/wgopilot_ovpn_ping_fails"

_AP_LOCK_HELD=0
_AP_PREV_TRAPS=""
_ap_cleanup_lock() {
    if [ "${_AP_LOCK_HELD:-0}" = "1" ]; then
        type release_wgopilot_lock >/dev/null 2>&1 && release_wgopilot_lock || rm -rf "${LOCKFILE:-/tmp/wgopilot.lock}.d" "${LOCKFILE:-/tmp/wgopilot.lock}" 2>/dev/null
    fi
    _AP_LOCK_HELD=0
}
_ap_restore_traps() {
    local _saved="${1:-$_AP_PREV_TRAPS}"
    _AP_LOCK_HELD=0
    trap - EXIT INT TERM
    [ -n "$_saved" ] && eval "$_saved"
    _AP_PREV_TRAPS=""
}
_ap_on_signal() {
    local _rc="${1:-130}" _saved="$_AP_PREV_TRAPS"
    _ap_cleanup_lock
    trap - EXIT INT TERM
    [ -n "$_saved" ] && eval "$_saved"
    exit "$_rc"
}
_ap_arm_lock_traps() {
    _AP_PREV_TRAPS=$(trap 2>/dev/null)
    _AP_LOCK_HELD=1
    trap '_ap_cleanup_lock' EXIT
    trap '_ap_on_signal 130' INT
    trap '_ap_on_signal 143' TERM
}
_ap_strip_bedtime_auto() {
    local _bf="$1"
    [ -f "$_bf" ] || return 0
    acquire_file_lock "devices" 5 || return 1
    local _bt_u _tmp_b="${_bf}.tmp.$$"
    _bt_u=$(umask)
    umask 077
    local _grc=0
    grep -v '# BEDTIME_AUTO' "$_bf" > "$_tmp_b" 2>/dev/null || _grc=$?
    if [ "$_grc" -le 1 ]; then
        chmod 600 "$_tmp_b" 2>/dev/null || true
        mv -f "$_tmp_b" "$_bf" 2>/dev/null || rm -f "$_tmp_b" 2>/dev/null
    else
        rm -f "$_tmp_b" 2>/dev/null
        umask "$_bt_u"
        release_file_lock "devices"
        return 1
    fi
    umask "$_bt_u"
    release_file_lock "devices"
}

# Returns 0 if active downloading is detected (> STREAM_GUARD_KBPS), 1 if idle
is_traffic_active() {
    local guard_kbps="${STREAM_GUARD_KBPS:-${DEFAULT_STREAM_GUARD_KBPS:-1500}}"
    case "$guard_kbps" in ''|*[!0-9]*) guard_kbps=$(printf '%s' "$guard_kbps" | tr -dc '0-9') ;; esac
    guard_kbps=${guard_kbps:-${DEFAULT_STREAM_GUARD_KBPS:-1500}}
    [ "$guard_kbps" -le 0 ] && return 1
    local mon_if="${INTERFACE:-$(detect_interface)}"
    if is_ovpn_active; then
        mon_if="${OVPN_IFACE:-tun_ovpn}"
    fi
    local thresh_bytes=$((guard_kbps * 1000))
    local rx1=0 rx2=0
    if [ -f "/sys/class/net/${mon_if}/statistics/rx_bytes" ]; then
        read -r rx1 < "/sys/class/net/${mon_if}/statistics/rx_bytes" 2>/dev/null
    fi
    rx1=${rx1:-0}
    sleep 1
    if [ -f "/sys/class/net/${mon_if}/statistics/rx_bytes" ]; then
        read -r rx2 < "/sys/class/net/${mon_if}/statistics/rx_bytes" 2>/dev/null
    fi
    rx2=${rx2:-0}
    
    local diff=$((rx2 - rx1))
    if [ $diff -gt $thresh_bytes ]; then
        return 0
    fi
    return 1
}

# Discover the active endpoint domain name (even if UCI stores the resolved IPv4)
resolve_active_endpoint_domain() {
    local dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
    if [ -z "$dom" ] || ! echo "$dom" | grep -qE '[a-zA-Z]'; then
        local act_h=$(get_active_session_var "ACTIVE_HOSTNAME")
        if echo "$act_h" | grep -qE '\.[a-zA-Z]{2,}$'; then
            dom="$act_h"
        fi
    fi
    if [ -z "$dom" ] || ! echo "$dom" | grep -qE '[a-zA-Z]'; then
        local uci_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
        if echo "$uci_ep" | grep -qE '[a-zA-Z]'; then
            dom="$uci_ep"
        fi
    fi
    if [ -z "$dom" ] || ! echo "$dom" | grep -qE '[a-zA-Z]'; then
        local act_prof=$(get_active_session_var "ACTIVE_PROFILE")
        if [ -n "$act_prof" ] && [ -d "$CONFIG_DIR" ]; then
            local cf=$(find "$CONFIG_DIR" -type f -name "${act_prof}.conf" 2>/dev/null | head -n1)
            if [ -f "$cf" ]; then
                local raw_ep=$(parse_conf_value "$cf" "Endpoint")
                local ep_h=$(parse_endpoint_host "$raw_ep")
                if echo "$ep_h" | grep -qE '[a-zA-Z]'; then
                    dom="$ep_h"
                fi
            fi
        fi
    fi
    if [ -z "$dom" ] || ! echo "$dom" | grep -qE '[a-zA-Z]'; then
        local last_d=$(get_config_value "LAST_ENDPOINT_DOMAIN" "")
        if echo "$last_d" | grep -qE '[a-zA-Z]'; then
            dom="$last_d"
        fi
    fi
    echo "$dom"
}

# DRY lock cleanup and PSK-safe live wg peer helper for sync_ddns_endpoint
_ddns_unlock() {
    if [ "${_ddns_own_lock:-0}" = "1" ]; then
        if type release_wgopilot_lock >/dev/null 2>&1; then
            release_wgopilot_lock
        else
            rm -rf "${_ddns_lf}.d" "$_ddns_lf" 2>/dev/null
        fi
        _ddns_own_lock=0
        _ap_restore_traps
    fi
}

_ddns_wg_set_peer() {
    local _di="$1" _dpk="$2" _dep="$3" _dka="$4" _daips="$5" _dpsk="${6:-}" _wgb="wg"
    [ -z "$_dpk" ] && return 1
    type _wg_bin >/dev/null 2>&1 && _wgb=$(_wg_bin "$_di")
    if [ -n "$_dpsk" ] && is_wireguard_key_valid "$_dpsk"; then
        local _psk_f="/tmp/wgopilot_ddns_psk.$$.tmp"
        ( umask 077; printf '%s\n' "$_dpsk" > "$_psk_f" ) 2>/dev/null
        "$_wgb" set "$_di" peer "$_dpk" preshared-key "$_psk_f" endpoint "$_dep" persistent-keepalive "$_dka" allowed-ips "$_daips" 2>/dev/null
        local _wrc=$?
        if type shred_file >/dev/null 2>&1; then
            shred_file "$_psk_f" 2>/dev/null || rm -f "$_psk_f" 2>/dev/null
        else
            rm -f "$_psk_f" 2>/dev/null
        fi
        return "$_wrc"
    fi
    "$_wgb" set "$_di" peer "$_dpk" endpoint "$_dep" persistent-keepalive "$_dka" allowed-ips "$_daips" 2>/dev/null
}

# Zero-downtime DDNS / Dynamic Endpoint Re-Resolver
# Note: Tests new IP/key live via wg set FIRST and only commits UCI when handshake succeeds;
# rolls back live WireGuard peer on timeout with zero flash commit so Warm Standby can take over cleanly.
sync_ddns_endpoint() {
    local mode="$1" # --json or --silent or interactive
    local _ddns_lf="${LOCKFILE:-/tmp/wgopilot.lock}"
    local _ddns_lpid=""
    if [ -f "${_ddns_lf}.d/pid" ]; then
        read -r _ddns_lpid < "${_ddns_lf}.d/pid" 2>/dev/null
    elif [ -f "$_ddns_lf" ]; then
        read -r _ddns_lpid < "$_ddns_lf" 2>/dev/null
    fi
    if [ "$_ddns_lpid" != "$$" ] && type is_wgopilot_locked >/dev/null 2>&1 && is_wgopilot_locked; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","synced":false,"changed":false,"message":"Failover or connection switch in progress; skipping DDNS sync."}\n'
        elif [ "$mode" != "--silent" ]; then
            echo "⏩ Failover or connection switch in progress; skipping DDNS sync."
        fi
        return 1
    fi
    local _ddns_own_lock=0
    if [ "$_ddns_lpid" != "$$" ]; then
        local _got_ddns_lock=0
        if type acquire_wgopilot_lock >/dev/null 2>&1; then
            acquire_wgopilot_lock "ddns_sync" && _got_ddns_lock=1
        elif mkdir "${_ddns_lf}.d" 2>/dev/null; then
            printf '%s\n' "$$" > "${_ddns_lf}.d/pid" 2>/dev/null
            printf '%s\n' "$$" > "$_ddns_lf" 2>/dev/null
            _got_ddns_lock=1
        fi
        if [ "$_got_ddns_lock" -eq 1 ]; then
            _ddns_own_lock=1
            _ap_arm_lock_traps
        else
            if [ "$mode" = "--json" ]; then
                printf '{"status":"ok","synced":false,"changed":false,"message":"Failover or connection switch in progress; skipping DDNS sync."}\n'
            elif [ "$mode" != "--silent" ]; then
                echo "⏩ Failover or connection switch in progress; skipping DDNS sync."
            fi
            return 1
        fi
    fi
    if [ "${_AP_CONF_JUST_LOADED:-0}" = "1" ]; then
        _AP_CONF_JUST_LOADED=0
    elif [ -z "$PROVIDER" ]; then
        load_config
    fi
    local iface="${INTERFACE:-$(detect_interface)}"
    local _wgb="wg"
    type _wg_bin >/dev/null 2>&1 && _wgb=$(_wg_bin "$iface")
    local active_pk=$(uci -q get network.${iface}.public_key)
    local sess_pk=$(get_active_session_var "ACTIVE_PUBKEY")
    local cur_ep_ip=$(uci -q get network.${iface}.endpoint_host)
    local cur_ep_port=$(uci -q get network.${iface}.endpoint_port)
    cur_ep_port=${cur_ep_port:-${DEFAULT_WG_PORT:-51820}}
    local check_domain=$(resolve_active_endpoint_domain)

    local _ddns_aips=""
    local _aips_ovr=$(get_config_value "ALLOWED_IPS_OVERRIDE" "")
    local _peer_sec
    _peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _peer_sec="@wireguard_${iface}[0]"
    local _uci_aips=$(get_uci_wg_peer_opt "$iface" "allowed_ips" 2>/dev/null)
    local _cur_psk=$(get_uci_wg_peer_opt "$iface" "preshared_key" 2>/dev/null)
    if [ -n "$_aips_ovr" ] && [ "$_aips_ovr" != "auto" ]; then
        _ddns_aips=$(printf '%s' "$_aips_ovr" | tr -s ', \t' ',' | sed 's/^,//;s/,$//')
    elif [ -n "$_uci_aips" ]; then
        _ddns_aips=$(printf '%s' "$_uci_aips" | tr -s ', \t' ',' | sed 's/^,//;s/,$//')
    elif command -v "$_wgb" >/dev/null 2>&1; then
        local _live_aips=$("$_wgb" show "${iface}" allowed-ips 2>/dev/null | awk -v pk="$active_pk" 'pk=="" || $1==pk {for(i=2;i<=NF;i++) printf "%s%s", (i>2?",":""), $i; exit}')
        [ -n "$_live_aips" ] && [ "$_live_aips" != "(none)" ] && _ddns_aips="$_live_aips"
    fi
    if [ -z "$_ddns_aips" ]; then
        if [ "$(get_config_value "IPV6_MODE" "block")" = "tunnel" ]; then
            _ddns_aips="0.0.0.0/0,::/0"
        else
            _ddns_aips="0.0.0.0/0"
        fi
    fi

    # Self-heal UCI public_key if a prior failed candidate swap left a mismatched peer key
    if [ -n "$sess_pk" ] && is_wireguard_key_valid "$sess_pk" && [ "$sess_pk" != "$active_pk" ]; then
        uci set network.${iface}.public_key="$sess_pk" 2>/dev/null
        uci set "network.${_peer_sec}.public_key=$sess_pk" 2>/dev/null
        uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null
        [ -n "$active_pk" ] && "$_wgb" set "${iface}" peer "$active_pk" remove 2>/dev/null
        active_pk="$sess_pk"
        _ddns_wg_set_peer "${iface}" "$active_pk" "${cur_ep_ip}:${cur_ep_port}" "${KEEPALIVE:-25}" "$_ddns_aips" "$_cur_psk"
        syslog_wgopilot "warn" "KEY_HEAL" "Restored mismatched UCI peer public_key to active session key on ${iface}"
        debug_trace "DDNS_PUBKEY_HEAL: uci_pk=${active_pk} restored_sess_pk=${sess_pk}"
        log_autopilot_event "HEALED" "${check_domain:-$cur_ep_ip}" "Restored mismatched peer public key from active session" "$AUTOPILOT_LOG"
    fi

    if [ -z "$check_domain" ] || ! echo "$check_domain" | grep -qE '[a-zA-Z]'; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","synced":false,"changed":false,"domain":"","current_ip":"%s","message":"Active endpoint is a static IPv4 address (%s); no DDNS hostname to re-resolve."}\n' \
                "${cur_ep_ip:-none}" "${cur_ep_ip:-none}"
        elif [ "$mode" != "--silent" ]; then
            echo "ℹ️ Active endpoint (${cur_ep_ip:-none}) is a static IPv4 address (no DDNS domain configured)."
        fi
        _ddns_unlock
        return 1
    fi

    local fresh_ip=$(resolve_domain_ip "$check_domain")
    if ! is_valid_ipv4 "$fresh_ip"; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","synced":false,"changed":false,"domain":"%s","current_ip":"%s","message":"Could not resolve DNS A record for %s."}\n' \
                "$check_domain" "${cur_ep_ip:-none}" "$check_domain"
        elif [ "$mode" != "--silent" ]; then
            echo "❌ Could not resolve DNS A record for '$check_domain'."
        fi
        _ddns_unlock
        return 1
    fi

    if [ "$fresh_ip" != "$cur_ep_ip" ]; then
        local fresh_pk=""
        if ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
            fresh_pk=$(awk -F'|' -v ip="$fresh_ip" '$3 == ip && $5 != "" {print $5; exit}' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
        fi
        if [ -z "$fresh_pk" ] && [ -f "${STANDBY_CONF:-/tmp/wgopilot_standby.conf}" ]; then
            local sb_ip=$(grep '^STANDBY_IP=' "${STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            if [ "$sb_ip" = "$fresh_ip" ]; then
                fresh_pk=$(grep '^STANDBY_PUBKEY=' "${STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | cut -d'=' -f2-)
            fi
        fi
        # Cold-boot / cache-miss refresh for *.wg.nordhold.net city pool domains
        if [ -z "$fresh_pk" ] && case "$check_domain" in *.wg.nordhold.net) true ;; *) false ;; esac; then
            local _p_city="${check_domain%%.*}" _p_rest="${check_domain#*.}" _p_cc
            _p_cc="${_p_rest%%.*}"
            case "$_p_city" in *[A-Z]*) _p_city=$(printf '%s' "$_p_city" | tr 'A-Z' 'a-z') ;; esac
            case "$_p_cc" in *[A-Z]*) _p_cc=$(printf '%s' "$_p_cc" | tr 'A-Z' 'a-z') ;; esac
            if [ -n "$_p_city" ] && [ -n "$_p_cc" ] && [ -f "${HELPERS_DIR}/providers/nordvpn.sh" ]; then
                sh "${HELPERS_DIR}/providers/nordvpn.sh" get_city_pool "$_p_cc" "$_p_city" "$_p_cc" >/dev/null 2>&1 || true
                if ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                    fresh_pk=$(awk -F'|' -v ip="$fresh_ip" 'NR > 1 && $3 == ip && $5 != "" {print $5; exit}' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
                fi
            fi
        fi
        # Multi-server regional pool domains (*.wg.nordhold.net) assign a unique Curve25519 key to every IP.
        # Never re-bind to a new pool IP without its matching public key; defer to Warm Standby / Failover instead.
        if echo "$check_domain" | grep -q '\.wg\.nordhold\.net$' && [ -z "$fresh_pk" ]; then
            debug_trace "DDNS_POOL_SKIP: domain=${check_domain} fresh_ip=${fresh_ip} has no cached pubkey; deferring to Warm Standby"
            if [ "$mode" = "--json" ]; then
                printf '{"status":"error","synced":false,"changed":false,"domain":"%s","current_ip":"%s","resolved_ip":"%s","message":"Pool endpoint %s rotated to %s, but matching Curve25519 key could not be verified yet."}\n' \
                    "$check_domain" "${cur_ep_ip:-none}" "$fresh_ip" "$check_domain" "$fresh_ip"
            fi
            _ddns_unlock
            return 1
        fi
        # PIA dynamic WireGuard key registration on *.privacy.network rotation
        local _pia_pip="" _pia_dns="" _pia_port="" _pia_addr_swapped=0 _prev_live_v4="" _cur_v4_addrs=""
        if { echo "$check_domain" | grep -q '\.privacy\.network$' || [ "${PROVIDER:-nordvpn}" = "pia" ]; } && [ -f "${HELPERS_DIR}/providers/pia.sh" ]; then
            local _pia_priv=$(uci -q get network.${iface}.private_key)
            local _pia_pub=""
            [ -n "$_pia_priv" ] && command -v wg >/dev/null 2>&1 && _pia_pub=$(printf '%s' "$_pia_priv" | wg pubkey 2>/dev/null)
            unset -v _pia_priv
            if [ -n "$_pia_pub" ]; then
                pin_endpoint_route "$fresh_ip" "$(detect_wan_gw)" "$(detect_wan_dev)"
                local _pia_reg _pia_sk="" _pr_l
                _pia_reg=$(sh "${HELPERS_DIR}/providers/pia.sh" register_server_key "$fresh_ip" "$check_domain" "$_pia_pub" 2>/dev/null)
                while IFS= read -r _pr_l || [ -n "$_pr_l" ]; do
                    case "$_pr_l" in
                        SERVER_KEY=*)  _pia_sk="${_pr_l#*=}" ;;
                        PEER_IP=*)     _pia_pip="${_pr_l#*=}" ;;
                        DNS_SERVERS=*) _pia_dns="${_pr_l#*=}" ;;
                        PORT=*)        _pia_port="${_pr_l#*=}" ;;
                    esac
                done <<EOF
$_pia_reg
EOF
                if [ -n "$_pia_sk" ] && is_wireguard_key_valid "$_pia_sk"; then
                    fresh_pk="$_pia_sk"
                fi
                if [ -n "$_pia_pip" ]; then
                    case "$_pia_pip" in
                        */*) ;;
                        *) _pia_pip="${_pia_pip}/32" ;;
                    esac
                fi
                [ -n "$_pia_port" ] && cur_ep_port="$_pia_port"
            fi
            if [ -z "$fresh_pk" ]; then
                if [ "$mode" = "--json" ]; then
                    printf '{"status":"error","synced":false,"changed":false,"domain":"%s","current_ip":"%s","resolved_ip":"%s","message":"Could not register WireGuard key with rotated PIA endpoint %s (%s)."}\n' \
                        "$check_domain" "${cur_ep_ip:-none}" "$fresh_ip" "$check_domain" "$fresh_ip"
                fi
                _ddns_unlock
                return 1
            fi
        fi

        local prev_pk="$active_pk"
        local target_pk="${fresh_pk:-$active_pk}"
        local _rebind_ts=$(date +%s 2>/dev/null || echo 0)
        _rebind_ts=$(printf '%s' "$_rebind_ts" | tr -dc '0-9')
        _rebind_ts=${_rebind_ts:-0}
        local _prev_hs_ts=0
        if [ -n "$target_pk" ] && command -v "$_wgb" >/dev/null 2>&1; then
            _prev_hs_ts=$("$_wgb" show "${iface}" latest-handshakes 2>/dev/null | awk -v pk="$target_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
        fi
        _prev_hs_ts=${_prev_hs_ts:-0}
        [ "$mode" != "--silent" ] && [ "$mode" != "--json" ] && echo "🔄 Dynamic Endpoint Watchdog: '${check_domain}' IP changed (${cur_ep_ip} -> ${fresh_ip}). Re-binding peer..."
        if [ "$(get_config_value "WG_NOHOSTROUTE" "0")" != "1" ]; then
            pin_endpoint_route "$fresh_ip" "$(detect_wan_gw)" "$(detect_wan_dev)"
        fi
        if [ -n "$_pia_pip" ]; then
            _cur_v4_addrs=$(normalize_ipv4_cidr_list "$(uci -q get network.${iface}.addresses)")
            _prev_live_v4=$(ip -4 addr show dev "$iface" 2>/dev/null | awk '/inet / {print $2; exit}')
            if [ "$_pia_pip" != "$_cur_v4_addrs" ] || { [ -n "$_prev_live_v4" ] && [ "$_pia_pip" != "$_prev_live_v4" ]; }; then
                ip -4 addr add "$_pia_pip" dev "$iface" 2>/dev/null || true
                if [ -n "$_prev_live_v4" ] && [ "$_prev_live_v4" != "$_pia_pip" ]; then
                    ip -4 addr del "$_prev_live_v4" dev "$iface" 2>/dev/null || true
                fi
                _pia_addr_swapped=1
            fi
        fi
        # Test rotated endpoint/key live FIRST; only commit UCI after handshake succeeds (zero flash writes on failure)
        if [ -n "$fresh_pk" ] && is_wireguard_key_valid "$fresh_pk" && [ "$fresh_pk" != "$active_pk" ]; then
            [ -n "$active_pk" ] && "$_wgb" set "${iface}" peer "$active_pk" remove 2>/dev/null
            active_pk="$fresh_pk"
        fi
        [ -n "$active_pk" ] && _ddns_wg_set_peer "${iface}" "$active_pk" "${fresh_ip}:${cur_ep_port}" "${KEEPALIVE:-25}" "$_ddns_aips" "$_cur_psk"
        ping -c 1 -W 2 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1

        local _hs_ok=0 _hs_w=0
        while [ $_hs_w -lt 5 ]; do
            [ "$_ddns_own_lock" = "1" ] && refresh_wgopilot_lock 2>/dev/null || true
            local _cur_hs_ts=0
            if [ -n "$target_pk" ] && command -v "$_wgb" >/dev/null 2>&1; then
                _cur_hs_ts=$("$_wgb" show "${iface}" latest-handshakes 2>/dev/null | awk -v pk="$target_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
            fi
            _cur_hs_ts=${_cur_hs_ts:-0}
            if [ "$_cur_hs_ts" -gt 0 ] 2>/dev/null && [ "$_cur_hs_ts" -gt "$_prev_hs_ts" ] 2>/dev/null && [ "$_cur_hs_ts" -ge "$_rebind_ts" ] 2>/dev/null; then
                _hs_ok=1
                break
            fi
            sleep 1
            _hs_w=$((_hs_w + 1))
        done

        if [ $_hs_ok -eq 1 ]; then
            uci set network.${iface}.endpoint_host="$fresh_ip" 2>/dev/null
            uci set "network.${_peer_sec}.endpoint_host=$fresh_ip" 2>/dev/null
            if [ -n "$_pia_port" ]; then
                uci set network.${iface}.endpoint_port="$_pia_port" 2>/dev/null
                uci set "network.${_peer_sec}.endpoint_port=$_pia_port" 2>/dev/null
            fi
            if [ -n "$fresh_pk" ] && is_wireguard_key_valid "$fresh_pk" && [ "$fresh_pk" != "$prev_pk" ]; then
                uci set network.${iface}.public_key="$fresh_pk" 2>/dev/null
                uci set "network.${_peer_sec}.public_key=$fresh_pk" 2>/dev/null
            fi
            local _dns_updated=0
            if [ -n "$_pia_pip" ] && [ "$_pia_pip" != "$_cur_v4_addrs" ]; then
                uci set network.${iface}.addresses="$_pia_pip" 2>/dev/null
            fi
            if [ -n "$_pia_dns" ]; then
                local _norm_pdns _cfg_d
                _norm_pdns=$(normalize_dns_list "$_pia_dns")
                _cfg_d=$(normalize_dns_list "$(get_config_value "DNS" "")")
                if [ -n "$_norm_pdns" ] && { [ -z "$_cfg_d" ] || is_known_provider_dns "$_cfg_d"; }; then
                    if [ "$(normalize_dns_list "$(uci -q get network.${iface}.dns)")" != "$_norm_pdns" ]; then
                        uci set network.${iface}.dns="$_norm_pdns" 2>/dev/null
                        _dns_updated=1
                    fi
                    if [ -n "$_cfg_d" ] && is_known_provider_dns "$_cfg_d" && [ "$_cfg_d" != "$_norm_pdns" ]; then
                        if is_known_provider_dns "$_norm_pdns"; then
                            set_config_value "DNS" "$_norm_pdns"
                        else
                            set_config_value "DNS" ""
                        fi
                    fi
                fi
            fi
            uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null
            if [ "$_dns_updated" -eq 1 ]; then
                sync_wgopilot_resolv_file "$iface" >/dev/null 2>&1 || true
                /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
            fi
            clean_stale_routes "$iface" "$(detect_wan_gw)" "$(detect_wan_dev)"
            set_active_session_var "ACTIVE_IP" "$fresh_ip"
            [ -n "$fresh_pk" ] && is_wireguard_key_valid "$fresh_pk" && set_active_session_var "ACTIVE_PUBKEY" "$fresh_pk"
            set_active_session_var "ACTIVE_EXTERNAL_IP" ""
            get_active_geo 1 >/dev/null 2>&1 || true
            persist_active_session
            log_autopilot_event "HEALED" "${check_domain}" "Dynamic DNS Endpoint Re-resolved (${cur_ep_ip} -> ${fresh_ip})" "$AUTOPILOT_LOG"
            if [ "$mode" = "--json" ]; then
                printf '{"status":"ok","synced":true,"changed":true,"domain":"%s","previous_ip":"%s","current_ip":"%s","message":"DDNS endpoint %s updated from %s to %s with zero downtime!"}\n' \
                    "$check_domain" "$cur_ep_ip" "$fresh_ip" "$check_domain" "$cur_ep_ip" "$fresh_ip"
            fi
            _ddns_unlock
            return 0
        else
            # Handshake did not complete on new IP; roll back live peer only (zero flash commit) and let Warm Standby take over
            if [ "$_pia_addr_swapped" -eq 1 ]; then
                [ -n "$_prev_live_v4" ] && ip -4 addr add "$_prev_live_v4" dev "$iface" 2>/dev/null || true
                [ -n "$_pia_pip" ] && [ "$_pia_pip" != "$_prev_live_v4" ] && ip -4 addr del "$_pia_pip" dev "$iface" 2>/dev/null || true
            fi
            if [ -n "$prev_pk" ] && [ "$prev_pk" != "$active_pk" ]; then
                [ -n "$active_pk" ] && "$_wgb" set "${iface}" peer "$active_pk" remove 2>/dev/null
            fi
            [ -n "$prev_pk" ] && [ -n "$cur_ep_ip" ] && _ddns_wg_set_peer "${iface}" "$prev_pk" "${cur_ep_ip}:${cur_ep_port}" "${KEEPALIVE:-25}" "$_ddns_aips" "$_cur_psk"
            if [ -n "$fresh_ip" ] && [ "$fresh_ip" != "$cur_ep_ip" ] && [ "$fresh_ip" != "$(detect_wan_gw)" ]; then
                ip route del "${fresh_ip}/32" 2>/dev/null || true
                local _pf="${PATH_PINNED_ROUTES:-/tmp/wgopilot_pinned_routes}"
                if [ -f "$_pf" ]; then
                    grep -vxF "$fresh_ip" "$_pf" > "${_pf}.tmp.$$" 2>/dev/null && mv "${_pf}.tmp.$$" "$_pf" 2>/dev/null || rm -f "${_pf}.tmp.$$" 2>/dev/null
                fi
            fi
            if [ "$mode" = "--json" ]; then
                printf '{"status":"error","synced":false,"changed":false,"domain":"%s","current_ip":"%s","resolved_ip":"%s","message":"Handshake timed out on rotated IP %s; rolled back to %s."}\n' \
                    "$check_domain" "${cur_ep_ip:-none}" "$fresh_ip" "$fresh_ip" "${cur_ep_ip:-none}"
            fi
            _ddns_unlock
            return 1
        fi
    else
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","synced":true,"changed":false,"domain":"%s","current_ip":"%s","message":"DDNS endpoint %s is already in sync (%s)."}\n' \
                "$check_domain" "$fresh_ip" "$check_domain" "$fresh_ip"
        elif [ "$mode" != "--silent" ]; then
            echo "✓ DDNS endpoint '${check_domain}' is in sync (${fresh_ip})."
        fi
        _ddns_unlock
        return 2
    fi
}

_restore_bedtime_saved_bypasses() {
    local _fg="${1:-}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local blk_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local _bt_saved="${PATH_BEDTIME_SAVED_BYPASS:-/etc/wgopilot/bedtime_saved_bypass}"
    local _bt_legacy="/tmp/wgopilot_bedtime_saved_bypass"
    local _restored=0
    local _sf
    if acquire_file_lock "devices" 5; then
        for _sf in "$_bt_saved" "$_bt_legacy"; do
            [ -s "$_sf" ] || continue
            local _sb_ip=""
            while IFS= read -r _sb_ip || [ -n "$_sb_ip" ]; do
                _sb_ip=$(printf '%s' "$_sb_ip" | tr -d ' \t\r\n')
                [ -z "$_sb_ip" ] && continue
                if [ -f "$blk_conf" ] && grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$blk_conf" 2>/dev/null; then
                    continue
                fi
                if [ -f "$s_conf" ] && grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$s_conf" 2>/dev/null; then
                    continue
                fi
                if [ ! -f "$d_conf" ] || ! grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$d_conf" 2>/dev/null; then
                    mkdir -p "$(dirname "$d_conf")" 2>/dev/null
                    local _dc_tmp="${d_conf}.tmp.$$" _dc_u
                    _dc_u=$(umask)
                    umask 077
                    { [ -f "$d_conf" ] && cat "$d_conf" 2>/dev/null || true; printf '%s\n' "$_sb_ip"; } > "$_dc_tmp" 2>/dev/null && \
                        chmod 600 "$_dc_tmp" 2>/dev/null && mv -f "$_dc_tmp" "$d_conf" 2>/dev/null || rm -f "$_dc_tmp" 2>/dev/null
                    umask "$_dc_u"
                fi
                _restored=1
            done < "$_sf"
        done
        release_file_lock "devices"
    fi
    rm -f "$_bt_saved" "$_bt_legacy" 2>/dev/null
    if [ "$_restored" -eq 1 ] && [ -f "${HELPERS_DIR}/split_tunnel.sh" ]; then
        if [ "$_fg" = "--fg" ]; then
            sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1 || true
        else
            sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1 &
        fi
    elif [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        if [ "$_fg" = "--fg" ]; then
            sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
        else
            sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 &
        fi
    fi
}

_eval_device_bedtime() {
    local _bt_yr="${1:-0}"
    local _bt_hm="${2:-0000}"
    local _clock_valid=1
    case "$_bt_yr" in ''|*[!0-9]*) _bt_yr=0 ;; esac
    if [ "$_bt_yr" -lt 2026 ] 2>/dev/null; then
        _clock_valid=0
    fi
    local bt_sched=$(get_config_value "DEVICE_BEDTIME_SCHEDULE" "off")
    local bt_ips=$(get_config_value "DEVICE_BEDTIME_IPS" "")
    local bed_sched="$bt_sched"
    local in_bed=0
    local blk_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local _bt_saved="${PATH_BEDTIME_SAVED_BYPASS:-/etc/wgopilot/bedtime_saved_bypass}"
    if [ "$bt_sched" != "off" ] && [ -n "$bt_sched" ] && [ -n "$bt_ips" ]; then
        if [ "$_clock_valid" -eq 1 ]; then
            local bt_start="${bt_sched%%-*}" bt_end="${bt_sched#*-}"
            case "$bt_start" in *:*) bt_start="${bt_start%%:*}${bt_start#*:}" ;; esac
            case "$bt_end" in *:*) bt_end="${bt_end%%:*}${bt_end#*:}" ;; esac
            local is_bt=0
            if [ "$bt_start" -le "$bt_end" ]; then
                [ "$_bt_hm" -ge "$bt_start" ] && [ "$_bt_hm" -lt "$bt_end" ] && is_bt=1
            else
                { [ "$_bt_hm" -ge "$bt_start" ] || [ "$_bt_hm" -lt "$bt_end" ]; } && is_bt=1
            fi
            in_bed="$is_bt"
            if [ "$is_bt" -eq 1 ]; then
                local bt_mod=0
                local _bt_oifs="$IFS" b_ip
                IFS=','
                for b_ip in $bt_ips; do
                    IFS="$_bt_oifs"
                    b_ip="${b_ip#"${b_ip%%[! ]*}"}"; b_ip="${b_ip%"${b_ip##*[! ]}"}"
                    [ -z "$b_ip" ] && continue
                    if acquire_file_lock "devices" 5; then
                        if ! grep -qE "^[[:space:]]*${b_ip}([[:space:]]|$)" "$blk_conf" 2>/dev/null; then
                            if [ -f "$d_conf" ] && grep -qE "^[[:space:]]*${b_ip}([[:space:]#]|$)" "$d_conf" 2>/dev/null; then
                                if [ ! -f "$_bt_saved" ] || ! grep -qxF "$b_ip" "$_bt_saved" 2>/dev/null; then
                                    mkdir -p "$(dirname "$_bt_saved")" 2>/dev/null || true
                                    local _bt_u _bt_tmp
                                    _bt_u=$(umask)
                                    umask 077
                                    _bt_tmp="${_bt_saved}.tmp.$$"
                                    { [ -f "$_bt_saved" ] && cat "$_bt_saved" 2>/dev/null; printf '%s\n' "$b_ip"; } > "$_bt_tmp" 2>/dev/null && \
                                        chmod 600 "$_bt_tmp" 2>/dev/null && mv -f "$_bt_tmp" "$_bt_saved" 2>/dev/null || rm -f "$_bt_tmp" 2>/dev/null
                                    umask "$_bt_u"
                                    chmod 600 "$_bt_saved" 2>/dev/null || true
                                fi
                            fi
                            local _blk_tmp="${blk_conf}.tmp.$$" _blk_u
                            _blk_u=$(umask)
                            umask 077
                            { [ -f "$blk_conf" ] && cat "$blk_conf" 2>/dev/null || true; printf '%s\n' "${b_ip} # BEDTIME_AUTO"; } > "$_blk_tmp" 2>/dev/null && \
                                chmod 600 "$_blk_tmp" 2>/dev/null && mv -f "$_blk_tmp" "$blk_conf" 2>/dev/null || rm -f "$_blk_tmp" 2>/dev/null
                            umask "$_blk_u"
                            bt_mod=1
                        fi
                        release_file_lock "devices"
                    fi
                done
                IFS="$_bt_oifs"
                if [ "$bt_mod" -eq 1 ] && [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
                    sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 &
                fi
            else
                if [ -f "$blk_conf" ] && grep -q '# BEDTIME_AUTO' "$blk_conf" 2>/dev/null; then
                    _ap_strip_bedtime_auto "$blk_conf"
                    _restore_bedtime_saved_bypasses
                elif [ -s "$_bt_saved" ] || [ -s /tmp/wgopilot_bedtime_saved_bypass ]; then
                    _restore_bedtime_saved_bypasses
                fi
            fi
            local prev_bed=""
            [ -f /tmp/wgopilot_bedtime.state ] && read -r prev_bed < /tmp/wgopilot_bedtime.state 2>/dev/null
            if [ -n "$prev_bed" ] && [ "$prev_bed" != "$in_bed" ]; then
                log_autopilot_event "DEVICE_BEDTIME" "${bed_sched}" "Device Bedtime schedule $( [ $in_bed -eq 1 ] && echo 'engaged (devices paused)' || echo 'ended (devices restored)' )"
            elif [ -z "$prev_bed" ] && [ "$in_bed" -eq 1 ]; then
                log_autopilot_event "DEVICE_BEDTIME" "${bed_sched}" "Device Bedtime schedule $( [ $in_bed -eq 1 ] && echo 'engaged (devices paused)' || echo 'ended (devices restored)' )"
            fi
            echo "$in_bed" > /tmp/wgopilot_bedtime.state 2>/dev/null
        fi
    else
        if [ -f "$blk_conf" ] && grep -q '# BEDTIME_AUTO' "$blk_conf" 2>/dev/null; then
            _ap_strip_bedtime_auto "$blk_conf"
            _restore_bedtime_saved_bypasses
        elif [ -s "$_bt_saved" ] || [ -s /tmp/wgopilot_bedtime_saved_bypass ]; then
            _restore_bedtime_saved_bypasses
        fi
        if [ -f /tmp/wgopilot_bedtime.state ]; then
            local prev_bed=""
            read -r prev_bed < /tmp/wgopilot_bedtime.state 2>/dev/null
            if [ "$prev_bed" = "1" ]; then
                log_autopilot_event "DEVICE_BEDTIME" "${bed_sched}" "Device Bedtime schedule $( [ $in_bed -eq 1 ] && echo 'engaged (devices paused)' || echo 'ended (devices restored)' )"
            fi
            rm -f /tmp/wgopilot_bedtime.state 2>/dev/null
        fi
    fi
}

_reconcile_flight_schedule() {
    local _fs_ymd="${1:-}"
    local _fs_hr="${2:-0}"
    local _fs_mode
    _fs_mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
    local _fs_marker="/tmp/wgopilot_flight_sched.last"
    if [ "$_fs_mode" != "pause_window" ] && [ "$_fs_mode" != "connect_window" ]; then
        rm -f "$_fs_marker" 2>/dev/null
        return 0
    fi
    [ -z "$_fs_ymd" ] && return 0

    local _fs_start _fs_end
    _fs_start=$(get_config_value "FLIGHT_SCHEDULE_START" "22:00")
    _fs_end=$(get_config_value "FLIGHT_SCHEDULE_END" "06:00")
    _fs_start=$(printf '%s' "${_fs_start%%:*}" | tr -dc '0-9')
    _fs_end=$(printf '%s' "${_fs_end%%:*}" | tr -dc '0-9')
    while [ "${#_fs_start}" -gt 1 ] && [ "${_fs_start#0}" != "$_fs_start" ]; do _fs_start="${_fs_start#0}"; done
    while [ "${#_fs_end}" -gt 1 ] && [ "${_fs_end#0}" != "$_fs_end" ]; do _fs_end="${_fs_end#0}"; done
    _fs_hr=$(printf '%s' "$_fs_hr" | tr -dc '0-9')
    while [ "${#_fs_hr}" -gt 1 ] && [ "${_fs_hr#0}" != "$_fs_hr" ]; do _fs_hr="${_fs_hr#0}"; done
    _fs_start="${_fs_start:-22}"; _fs_end="${_fs_end:-6}"; _fs_hr="${_fs_hr:-0}"
    [ "$_fs_start" -lt 0 ] || [ "$_fs_start" -gt 23 ] || [ "$_fs_end" -lt 0 ] || [ "$_fs_end" -gt 23 ] && return 0
    [ "$_fs_start" -eq "$_fs_end" ] && return 0

    local _in_win=0
    if [ "$_fs_start" -lt "$_fs_end" ]; then
        [ "$_fs_hr" -ge "$_fs_start" ] && [ "$_fs_hr" -lt "$_fs_end" ] && _in_win=1
    else
        { [ "$_fs_hr" -ge "$_fs_start" ] || [ "$_fs_hr" -lt "$_fs_end" ]; } && _in_win=1
    fi
    local _phase="end"
    [ "$_in_win" -eq 1 ] && _phase="start"
    local _edge_key="${_fs_ymd}_${_phase}"
    local _last_fs=""
    [ -f "$_fs_marker" ] && read -r _last_fs < "$_fs_marker" 2>/dev/null
    [ "$_last_fs" = "$_edge_key" ] && return 0

    # Preserve manual overrides across midnight inside the same continuous span
    if { [ "$_fs_start" -gt "$_fs_end" ] && [ "$_phase" = "start" ] && [ "$_fs_hr" -lt "$_fs_end" ]; } || \
       { [ "$_fs_start" -lt "$_fs_end" ] && [ "$_phase" = "end" ] && [ "$_fs_hr" -lt "$_fs_start" ]; }; then
        local _prev_ymd
        _prev_ymd=$(awk -v ymd="$_fs_ymd" 'BEGIN {
            y = int(substr(ymd, 1, 4)); m = int(substr(ymd, 5, 2)); d = int(substr(ymd, 7, 2))
            if (d > 1) { d-- }
            else {
                m--; if (m < 1) { m = 12; y-- }
                if (m==1||m==3||m==5||m==7||m==8||m==10||m==12) d=31
                else if (m==4||m==6||m==9||m==11) d=30
                else if ((y%4==0 && y%100!=0) || y%400==0) d=29
                else d=28
            }
            printf "%04d%02d%02d", y, m, d
        }' 2>/dev/null)
        if [ -n "$_prev_ymd" ] && [ "$_last_fs" = "${_prev_ymd}_${_phase}" ]; then
            return 0
        fi
    fi

    if type is_wgopilot_locked >/dev/null 2>&1 && is_wgopilot_locked; then
        return 0
    fi

    local _want_up=0
    case "${_fs_mode}:${_phase}" in
        pause_window:end|connect_window:start) _want_up=1 ;;
    esac
    local _cur_up=0
    if type is_tunnel_active >/dev/null 2>&1 && is_tunnel_active; then
        _cur_up=1
    fi

    printf '%s\n' "$_edge_key" > "$_fs_marker" 2>/dev/null
    if [ "$_want_up" -eq 1 ] && [ "$_cur_up" -eq 0 ]; then
        if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
            sh "${HELPERS_DIR}/censorship_shield.sh" --run-scheduled-action "$_phase" >/dev/null 2>&1 || true
            load_config 2>/dev/null || true
        fi
    elif [ "$_want_up" -eq 0 ] && { [ "$_cur_up" -eq 1 ] || [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ]; }; then
        if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
            sh "${HELPERS_DIR}/censorship_shield.sh" --run-scheduled-action "$_phase" >/dev/null 2>&1 || true
            load_config 2>/dev/null || true
        fi
    fi
}

check_and_failover() {
    [ -f /tmp/wgopilot_standby_paused ] && return 0
    local silent="$1"
    if [ "${_AP_CONF_JUST_LOADED:-0}" = "1" ]; then
        _AP_CONF_JUST_LOADED=0
    else
        load_config
    fi
    local _dt_str=$(date '+%s|%Y|%Y%m%d|%H|%M' 2>/dev/null || echo "0|1970|19700101|00|00")
    local now_epoch="${_dt_str%%|*}" _dt_rest="${_dt_str#*|}"
    local _cur_yr="${_dt_rest%%|*}"; _dt_rest="${_dt_rest#*|}"
    local cur_ymd="${_dt_rest%%|*}"; _dt_rest="${_dt_rest#*|}"
    local cur_hour="${_dt_rest%%|*}"
    local cur_min="${_dt_rest#*|}"
    local cur_hm="${cur_hour}${cur_min}"
    now_epoch=${now_epoch:-0}

    if [ -f /tmp/wgopilot_captive.state ]; then
        local _cp_exp
        _cp_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        if [ -n "$_cp_exp" ] && [ "$_cp_exp" -gt "$now_epoch" ]; then
            _eval_device_bedtime "$_cur_yr" "$cur_hm"
            [ "$silent" != "--silent" ] && echo "⏸️ Captive Portal Assist is active. Skipping Autopilot check."
            return 0
        elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
            _eval_device_bedtime "$_cur_yr" "$cur_hm"
            sh "${HELPERS_DIR}/censorship_shield.sh" --captive-portal stop >/dev/null 2>&1
            return 0
        fi
    fi
    if [ -f /tmp/wgopilot_pause_until ]; then
        local _pu_exp
        _pu_exp=$(< /tmp/wgopilot_pause_until tr -dc '0-9' 2>/dev/null)
        if [ -n "$_pu_exp" ] && [ "$_pu_exp" -gt "$now_epoch" ]; then
            _eval_device_bedtime "$_cur_yr" "$cur_hm"
            [ "$silent" != "--silent" ] && echo "⏸️ VPN is temporarily paused. Skipping Autopilot check."
            return 0
        else
            _eval_device_bedtime "$_cur_yr" "$cur_hm"
            resume_vpn_tunnel >/dev/null 2>&1
            return 0
        fi
    fi
    if [ "$silent" = "--silent" ]; then
        if type is_wgopilot_locked >/dev/null 2>&1; then
            is_wgopilot_locked && return 0
        elif [ -f "$LOCKFILE" ]; then
            return 0
        fi
    fi

    # Backstop: keep PBR table 100 populated whenever Travel Server or split-tunnel bypasses are active
    if [ -d /sys/class/net/wgserver ] || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ] || \
       [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || [ -s "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" ] || \
       [ -s /etc/wgopilot_iface_bypass.conf ] || ip rule show 2>/dev/null | grep -q "lookup ${PBR_TABLE_ID:-100}" || \
       { type is_server_active >/dev/null 2>&1 && is_server_active; } || \
       { type is_ovpn_server_active >/dev/null 2>&1 && is_ovpn_server_active; }; then
        ip route show table "${PBR_TABLE_ID:-100}" default 2>/dev/null | grep -q . || ensure_pbr_table_100 2>/dev/null || true
    fi

    # Auto-close Support Flight Recorder if left active > 30 minutes (1800s)
    if [ -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" ]; then
        local dbg_st=$(grep '^START_EPOCH=' "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        if [ -n "$dbg_st" ] && [ "$dbg_st" -gt 0 ] && [ $((now_epoch - dbg_st)) -gt 1800 ]; then
            sh "${HELPERS_DIR}/diagnostics.sh" --debug-stop AUTO_TIMEOUT_30M >/dev/null 2>&1
        fi
    fi

    # Self-heal missing /usr/bin/wgopilot symlink, LuCI menu hook (skipped in Discreet Mode), or /tmp/resolv.conf.d/resolv.conf.wgopilot after OpenWrt sysupgrade / apk upgrade
    local _ap_disc_mode
    _ap_disc_mode=$(get_config_value "DISCREET_MODE" "0" 2>/dev/null)
    if [ ! -L /usr/bin/wgopilot ] || { [ "$_ap_disc_mode" != "1" ] && [ ! -f /usr/share/luci/menu.d/luci-app-wgopilot.json ]; } || \
       { [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] && [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; }; then
        if [ -f "${HELPERS_DIR}/uci_defaults_restore.sh" ]; then
            sh "${HELPERS_DIR}/uci_defaults_restore.sh" --quiet >/dev/null 2>&1
        fi
    fi

    # Self-heal ujail-sandboxed dnsmasq permission on /tmp/resolv.conf.d/resolv.conf.wgopilot if ever created with 0600 or 0640
    if [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        local _res_perm=$(ls -l /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | awk '{print $1}')
        case "$_res_perm" in
            ???????r??) ;;
            *)
                chmod 755 /tmp/resolv.conf.d 2>/dev/null
                chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot /tmp/resolv.conf 2>/dev/null
                /etc/init.d/dnsmasq restart >/dev/null 2>&1
                ;;
        esac
    fi

    # Runtime Clock-Drift Guard: check and auto-heal system clock skew (Year < 2026 or >60s drift)
    local clk_mode=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
    if [ "$clk_mode" = "auto_https" ]; then
        local _last_clk=0
        [ -f /tmp/wgopilot_clock_sync.ts ] && read -r _last_clk < /tmp/wgopilot_clock_sync.ts 2>/dev/null
        case "$_last_clk" in ''|*[!0-9]*) _last_clk=$(printf '%s' "$_last_clk" | tr -dc '0-9') ;; esac
        _last_clk=${_last_clk:-0}
        if [ "${_cur_yr:-1970}" -lt 2026 ] 2>/dev/null || [ $((now_epoch - _last_clk)) -ge 1800 ]; then
            rm -f /tmp/wgopilot_clock_sync.ts 2>/dev/null
            ensure_clock_synced_for_handshake >/dev/null 2>&1 || true
        fi
    elif [ "$clk_mode" = "ntp_only" ]; then
        if [ "${_cur_yr:-1970}" -lt 2026 ] 2>/dev/null; then
            /etc/init.d/sysntpd restart >/dev/null 2>&1 &
        fi
    fi

    # Enforce expired Inbound WG Server guest peers (only fork if expiring peers exist) & Remote Guard
    if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        if [ -s "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" ] && awk -F'|' '$6 == 1 && $7 > 0 {found=1; exit} END {exit !found}' "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" 2>/dev/null; then
            ("${HELPERS_DIR}/server_manager.sh" --check-expired &) >/dev/null 2>&1
        fi
        if [ "${REMOTE_GUARD_ENABLED:-0}" = "1" ]; then
            ("${HELPERS_DIR}/server_manager.sh" --check-remote-guard &) >/dev/null 2>&1
        fi
    fi

    # Inbound Server Peer Connection Detector (WireGuard wgserver + OpenVPN tun_ovpnsrv*)
    if [ -d /sys/class/net/wgserver ] || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
        local _peer_state_f="/tmp/wgopilot_active_peers.state"
        local _curr_peers=""
        local _srv_db="${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}"
        if [ -d /sys/class/net/wgserver ] && command -v wg >/dev/null 2>&1; then
            local _wg_hs=$(wg show wgserver latest-handshakes 2>/dev/null)
            if [ -n "$_wg_hs" ]; then
                while read -r _p_pk _p_ts; do
                    [ -z "$_p_pk" ] || [ -z "$_p_ts" ] && continue
                    case "$_p_ts" in ''|*[!0-9]*) _p_ts=$(printf '%s' "$_p_ts" | tr -dc '0-9') ;; esac
                    [ -z "$_p_ts" ] || [ "$_p_ts" -le 0 ] 2>/dev/null && continue
                    local _hs_age=$((now_epoch - _p_ts))
                    if [ "$_hs_age" -le 180 ] 2>/dev/null; then
                        local _p_name=""
                        if [ -f "$_srv_db" ]; then
                            _p_name=$(awk -F'|' -v pk="$_p_pk" '$3 == pk {print $1; exit}' "$_srv_db" 2>/dev/null)
                        fi
                        if [ -z "$_p_name" ]; then
                            local _pk_short="$_p_pk"
                            while [ ${#_pk_short} -gt 6 ]; do _pk_short="${_pk_short%?}"; done
                            _p_name="Peer-${_pk_short}"
                        fi
                        _curr_peers="${_curr_peers}${_p_name}
"
                    fi
                done <<EOF
$_wg_hs
EOF
            fi
        fi
        for _ov_st in /tmp/wgopilot_ovpnsrv_*.status; do
            [ -f "$_ov_st" ] || continue
            local _ov_cn=$(awk -F',' '/^Common Name,Real Address/{in_c=1;next} /^ROUTING TABLE/{in_c=0} (in_c && NF>=2 && $1!="UNDEF" && $1!=""){print $1} $1=="CLIENT_LIST" && $2!="UNDEF" && $2!=""{print $2}' "$_ov_st" 2>/dev/null)
            if [ -n "$_ov_cn" ]; then
                _curr_peers="${_curr_peers}${_ov_cn}
"
            fi
        done
        _curr_peers=$(printf '%s' "$_curr_peers" | sed '/^$/d' | sort -u)
        if [ -n "$_curr_peers" ]; then
            if [ -f "$_peer_state_f" ]; then
                while IFS= read -r p_name; do
                    [ -z "$p_name" ] && continue
                    if ! grep -qxF "$p_name" "$_peer_state_f" 2>/dev/null; then
                        log_autopilot_event "PEER_CONNECTED" "$p_name" "Inbound VPN peer connected"
                    fi
                done <<EOF
$_curr_peers
EOF
            fi
            printf '%s\n' "$_curr_peers" > "$_peer_state_f" 2>/dev/null
        else
            rm -f "$_peer_state_f" 2>/dev/null
        fi
    fi

    # Throttle log pruning to once per hour on silent ticks to avoid repeated find/wc forks
    if type prune_wgopilot_logs >/dev/null 2>&1; then
        local last_prune=0
        [ -f "${PATH_PRUNE_TS:-/tmp/wgopilot_prune.ts}" ] && read -r last_prune < "${PATH_PRUNE_TS:-/tmp/wgopilot_prune.ts}" 2>/dev/null
        case "$last_prune" in ''|*[!0-9]*) last_prune=$(printf '%s' "$last_prune" | tr -dc '0-9') ;; esac
        last_prune=${last_prune:-0}
        if [ "$silent" != "--silent" ] || [ $((now_epoch - last_prune)) -ge 3600 ]; then
            echo "$now_epoch" > "${PATH_PRUNE_TS:-/tmp/wgopilot_prune.ts}" 2>/dev/null
            prune_wgopilot_logs "" >/dev/null 2>&1
        fi
    fi

    # FEAT-08: Scheduled Webhook / Syslog Health Heartbeat Digest
    local hb_mode=$(get_config_value "NOTIFY_HEARTBEAT" "0")
    if [ "$hb_mode" = "daily" ] || [ "$hb_mode" = "weekly" ]; then
        local hb_interval=86400
        [ "$hb_mode" = "weekly" ] && hb_interval=604800
        local last_hb=0
        [ -f /tmp/wgopilot_heartbeat.ts ] && read -r last_hb < /tmp/wgopilot_heartbeat.ts 2>/dev/null
        case "$last_hb" in ''|*[!0-9]*) last_hb=$(printf '%s' "$last_hb" | tr -dc '0-9') ;; esac
        last_hb=${last_hb:-0}
        if [ $((now_epoch - last_hb)) -ge "$hb_interval" ]; then
            echo "$now_epoch" > /tmp/wgopilot_heartbeat.ts 2>/dev/null
            if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                local act_loc=$(get_active_session_var "ACTIVE_LOCATION" "Active Tunnel")
                local _hb_tun="DOWN"
                is_tunnel_active && _hb_tun="UP"
                local _hb_proto="WireGuard"
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
                    _hb_proto="OpenVPN"
                fi
                local _hb_ks="PERMISSIVE"
                [ "$(get_killswitch_status)" = "1" ] && _hb_ks="STRICT"
                local _hb_ip=$(get_active_session_var "ACTIVE_EXTERNAL_IP" "$(get_active_session_var "ACTIVE_IP" "N/A")")
                [ -z "$_hb_ip" ] && _hb_ip="N/A"
                "${HELPERS_DIR}/notification_manager.sh" --event "HEARTBEAT" "${act_loc:-Active Tunnel}" "Scheduled ${hb_mode} router VPN health digest (Tunnel ${_hb_tun}, Proto ${_hb_proto}, Exit IP ${_hb_ip}, Kill Switch ${_hb_ks})" >/dev/null 2>&1 &
            fi
        fi
    fi

    # Refresh clock fields if HTTPS/NTP clock sync above just corrected a pre-2026 clock
    if [ "${_cur_yr:-1970}" -lt 2026 ] 2>/dev/null; then
        _dt_str=$(date '+%s|%Y|%Y%m%d|%H|%M' 2>/dev/null || echo "0|1970|19700101|00|00")
        now_epoch="${_dt_str%%|*}"; _dt_rest="${_dt_str#*|}"
        _cur_yr="${_dt_rest%%|*}"; _dt_rest="${_dt_rest#*|}"
        cur_ymd="${_dt_rest%%|*}"; _dt_rest="${_dt_rest#*|}"
        cur_hour="${_dt_rest%%|*}"
        cur_min="${_dt_rest#*|}"
        cur_hm="${cur_hour}${cur_min}"
        now_epoch=${now_epoch:-0}
    fi
    local _clock_valid=1
    local _chk_yr="${_cur_yr:-0}"
    case "$_chk_yr" in ''|*[!0-9]*) _chk_yr=0 ;; esac
    if [ "$_chk_yr" -lt 2026 ] 2>/dev/null; then
        _clock_valid=0
        debug_trace "AUTOPILOT_CLOCK_UNSYNCED: year=${_chk_yr} (<2026); skipping Bedtime and ToD schedule triggers"
    fi

    # FEAT-09: Per-Device Bedtime / Scheduled Pause
    _eval_device_bedtime "$_cur_yr" "$cur_hm"

    # Reconcile Daily Flight Schedule (catches missed 02:00 DST or reboot transitions within 5m)
    if [ "$_clock_valid" -eq 1 ]; then
        _reconcile_flight_schedule "$cur_ymd" "$cur_hour"
    fi

    # FEAT-10: Time-of-Day Server / Profile Rotation Schedule
    local tod_sched=$(get_config_value "TOD_ROTATION_SCHEDULE" "off")
    if [ "$tod_sched" = "off" ] || [ -z "$tod_sched" ]; then
        rm -f /tmp/wgopilot_tod.last /tmp/wgopilot_tod.fired 2>/dev/null
    elif [ "$_clock_valid" -eq 1 ] && \
         [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ] && \
         [ "$(get_active_session_var "ACTIVE_LOCATION" "")" != "Disconnected" ] && \
         [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" != "ovpn" ] && \
         [ ! -d /sys/class/net/tun_ovpn ]; then
        local _cur_h_n="${cur_hour#0}" _cur_m_n="${cur_min#0}"
        case "$_cur_h_n" in ''|*[!0-9]*) _cur_h_n=0 ;; esac
        case "$_cur_m_n" in ''|*[!0-9]*) _cur_m_n=0 ;; esac
        local cur_hm_int=$(( _cur_h_n * 100 + _cur_m_n ))
        local best_hm=-1 best_hh="" best_mm="" best_tgt=""
        local old_ifs="$IFS"
        IFS=','
        for entry in $tod_sched; do
            IFS="$old_ifs"
            case "$entry" in *=*) ;; *) continue ;; esac
            local s_time="${entry%%=*}"
            local s_tgt="${entry#*=}"
            s_time="${s_time#"${s_time%%[! ]*}"}"; s_time="${s_time%"${s_time##*[! ]}"}"
            s_tgt="${s_tgt#"${s_tgt%%[! ]*}"}"; s_tgt="${s_tgt%"${s_tgt##*[! ]}"}"
            [ -z "$s_time" ] || [ -z "$s_tgt" ] && continue
            local s_hour="${s_time%%:*}"
            local s_min="00"
            case "$s_time" in
                *:*) s_min="${s_time#*:}" ;;
            esac
            s_hour=$(printf '%s' "$s_hour" | tr -dc '0-9')
            s_min=$(printf '%s' "$s_min" | tr -dc '0-9')
            while [ "${#s_hour}" -gt 1 ] && [ "${s_hour#0}" != "$s_hour" ]; do s_hour="${s_hour#0}"; done
            while [ "${#s_min}" -gt 1 ] && [ "${s_min#0}" != "$s_min" ]; do s_min="${s_min#0}"; done
            s_hour="${s_hour:-0}"
            s_min="${s_min:-0}"
            [ "$s_hour" -lt 0 ] || [ "$s_hour" -gt 23 ] || [ "$s_min" -lt 0 ] || [ "$s_min" -gt 59 ] && continue
            local s_hm_int=$(( s_hour * 100 + s_min ))
            if [ "$s_hm_int" -le "$cur_hm_int" ] && [ "$s_hm_int" -ge "$best_hm" ]; then
                best_hm="$s_hm_int"
                best_hh=$(printf '%02d' "$s_hour")
                best_mm=$(printf '%02d' "$s_min")
                best_tgt="$s_tgt"
            fi
        done
        IFS="$old_ifs"
        if [ "$best_hm" -ge 0 ] && [ -n "$best_tgt" ]; then
            local tod_fired_f="/tmp/wgopilot_tod.fired"
            local tod_last_f="/tmp/wgopilot_tod.last"
            local tod_slot="${cur_ymd}|${best_hh}:${best_mm}|${best_tgt}"
            local last_ymd="" last_hm=-1 last_tgt=""
            if [ -f "$tod_last_f" ]; then
                local _tl_raw=""
                read -r _tl_raw < "$tod_last_f" 2>/dev/null
                case "$_tl_raw" in
                    *"|"*"|"*)
                        last_ymd="${_tl_raw%%|*}"
                        local _tl_r="${_tl_raw#*|}"
                        last_hm="${_tl_r%%|*}"
                        last_tgt="${_tl_r#*|}"
                        case "$last_hm" in ''|*[!0-9]*) last_hm=-1 ;; esac
                        ;;
                esac
            fi
            local _already_fired=0
            if [ "$last_ymd" = "$cur_ymd" ]; then
                [ "$best_hm" -lt "$last_hm" ] && _already_fired=1
                [ "$best_hm" -eq "$last_hm" ] && [ "$best_tgt" = "$last_tgt" ] && _already_fired=1
                if [ -f "$tod_fired_f" ] && grep -qxF "$tod_slot" "$tod_fired_f" 2>/dev/null; then
                    _already_fired=1
                fi
            else
                : > "$tod_fired_f" 2>/dev/null
            fi
            if [ "$_already_fired" -eq 0 ] && ! is_wgopilot_locked; then
                local _tod_skip=0
                local _tod_prov="${PROVIDER:-nordvpn}"
                local _tod_prov_lc
                _tod_prov_lc=$(printf '%s' "$_tod_prov" | tr 'A-Z' 'a-z' | tr -d '\r ')
                local _tod_tgt_lc
                _tod_tgt_lc=$(printf '%s' "$best_tgt" | tr 'A-Z' 'a-z' | tr -d '\r ')
                if is_provider_automated "$_tod_prov_lc"; then
                    case "$_tod_tgt_lc" in
                        ""|off|pool|recommended|best|auto|fastest|nearest|random|pause|disconnect|stop|*.conf|*.ovpn|*/*)
                            ;;
                        *)
                            local _tod_cd="${DIR_CACHE:-${CACHE_DIR:-/tmp/wgopilot_cache}}"
                            local _tod_cf="${_tod_cd}/cities_by_cc.txt"
                            local _tod_cnf="${_tod_cd}/countries_sorted.txt"
                            local _tod_cpf="${_tod_cd}/cache_provider.txt"
                            local _tod_cache_ok=0
                            if [ -s "$_tod_cf" ] || [ -s "$_tod_cnf" ]; then
                                local _tod_cpv=""
                                [ -s "$_tod_cpf" ] && _tod_cpv=$(tr -d '\r\n ' < "$_tod_cpf" 2>/dev/null | tr 'A-Z' 'a-z')
                                if [ -z "$_tod_cpv" ] || [ "$_tod_cpv" = "$_tod_prov_lc" ]; then
                                    _tod_cache_ok=1
                                fi
                            fi
                            if [ "$_tod_cache_ok" -eq 1 ]; then
                                local _tod_city="" _tod_cc="" _tod_check_city=0 _tod_found=0
                                case "$_tod_tgt_lc" in
                                    *.wg.nordhold.net)
                                        if [ "$_tod_prov_lc" != "nordvpn" ]; then
                                            _tod_skip=1
                                        else
                                            _tod_city="${_tod_tgt_lc%%.*}"
                                            _tod_cc=$(printf '%s' "$_tod_tgt_lc" | cut -d'.' -f2 | tr 'a-z' 'A-Z')
                                            _tod_check_city=1
                                        fi
                                        ;;
                                    *.nordvpn.com|*.relays.mullvad.net|*.protonvpn.net|*.prod.surfshark.com|*.privacy.network)
                                        ;;
                                    *:*)
                                        _tod_city="${_tod_tgt_lc%%:*}"
                                        _tod_cc=$(printf '%s' "${_tod_tgt_lc#*:}" | tr 'a-z' 'A-Z')
                                        _tod_check_city=1
                                        ;;
                                    *)
                                        if printf '%s' "$_tod_tgt_lc" | grep -qE '^[a-z]{2}[0-9]+$' || printf '%s' "$_tod_tgt_lc" | grep -qE '^[a-z]{2}-[a-z0-9-]+$'; then
                                            :
                                        elif [ "${#_tod_tgt_lc}" -eq 2 ]; then
                                            local _tod_c2
                                            _tod_c2=$(printf '%s' "$_tod_tgt_lc" | tr 'a-z' 'A-Z')
                                            [ "$_tod_c2" = "UK" ] && _tod_c2="GB"
                                            if [ -s "$_tod_cnf" ] && grep -qi "\[${_tod_c2}\]" "$_tod_cnf" 2>/dev/null; then
                                                _tod_found=1
                                            elif [ -s "$_tod_cf" ] && grep -qi "^${_tod_c2}|" "$_tod_cf" 2>/dev/null; then
                                                _tod_found=1
                                            fi
                                            [ "$_tod_found" -eq 0 ] && _tod_skip=1
                                        else
                                            local _tod_al_hit="" _tod_ap_f="${AIRPORTS_FILE:-${HELPERS_DIR}/airports.txt}" _tod_ap_hit=""
                                            if [ -f "$ALIAS_FILE" ]; then
                                                _tod_al_hit=$(grep -i "^${_tod_tgt_lc}=" "$ALIAS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\r ')
                                                if [ -n "$_tod_al_hit" ]; then
                                                    _tod_city=$(printf '%s' "${_tod_al_hit%%:*}" | tr 'A-Z' 'a-z')
                                                    case "$_tod_al_hit" in *:*) _tod_cc=$(printf '%s' "${_tod_al_hit#*:}" | tr 'a-z' 'A-Z') ;; esac
                                                fi
                                            fi
                                            if [ -z "$_tod_city" ] && [ -f "$_tod_ap_f" ]; then
                                                _tod_ap_hit=$(grep -i "=${_tod_tgt_lc}$" "$_tod_ap_f" 2>/dev/null | head -n1 | cut -d'=' -f1)
                                                if [ -n "$_tod_ap_hit" ]; then
                                                    _tod_city=$(printf '%s' "${_tod_ap_hit%%:*}" | tr 'A-Z' 'a-z')
                                                    _tod_cc=$(printf '%s' "${_tod_ap_hit#*:}" | tr 'a-z' 'A-Z')
                                                fi
                                            fi
                                            [ -z "$_tod_city" ] && _tod_city="$_tod_tgt_lc"
                                            _tod_check_city=1
                                        fi
                                        ;;
                                esac
                                if [ "$_tod_check_city" -eq 1 ] && [ -s "$_tod_cf" ]; then
                                    [ "$_tod_cc" = "UK" ] && _tod_cc="GB"
                                    [ "$_tod_cc" = "USA" ] && _tod_cc="US"
                                    local _tc_p="" _tl_p=""
                                    while IFS='|' read -r _tc_p _tl_p || [ -n "$_tc_p" ]; do
                                        [ -z "$_tl_p" ] && continue
                                        _tc_p=$(printf '%s' "$_tc_p" | tr 'a-z' 'A-Z')
                                        if [ -z "$_tod_cc" ] || [ "$_tc_p" = "$_tod_cc" ]; then
                                            _tl_p=$(printf '%s' "$_tl_p" | tr 'A-Z' 'a-z')
                                            case " ${_tl_p} " in
                                                *" ${_tod_city} "*) _tod_found=1; break ;;
                                            esac
                                        fi
                                    done < "$_tod_cf"
                                    [ "$_tod_found" -eq 0 ] && _tod_skip=1
                                fi
                            fi
                            ;;
                    esac
                fi
                printf '%s|%s|%s\n' "$cur_ymd" "$best_hm" "$best_tgt" > "$tod_last_f" 2>/dev/null
                printf '%s\n' "$tod_slot" >> "$tod_fired_f" 2>/dev/null
                if [ "$_tod_skip" -eq 1 ]; then
                    local _tod_warn="ToD target '${best_tgt}' is not available on provider '${PROVIDER}' — skipping rotation"
                    log_autopilot_event "TOD_ROTATION_SKIP" "$best_tgt" "$_tod_warn"
                    [ "$silent" != "--silent" ] && echo "⚠️ ${_tod_warn}"
                else
                    log_autopilot_event "TOD_ROTATION" "$best_tgt" "Scheduled Time-of-Day rotation (${best_hh}:${best_mm})"
                    connect_vpn "$best_tgt" >/dev/null 2>&1 || true
                    load_config 2>/dev/null || true
                fi
            fi
        fi
    fi

    local active_pk=$(uci -q get network.${INTERFACE}.public_key)
    local hs_timeout="${HANDSHAKE_TIMEOUT:-${DEFAULT_HANDSHAKE_TIMEOUT:-180}}"
    case "$hs_timeout" in ''|*[!0-9]*) hs_timeout=$(printf '%s' "$hs_timeout" | tr -dc '0-9') ;; esac
    hs_timeout=${hs_timeout:-${DEFAULT_HANDSHAKE_TIMEOUT:-180}}
    [ "$hs_timeout" -lt 60 ] && hs_timeout=60
    local skip_wg_health_checks=0
    local _ovpn_fell_through=0

    # Check if OpenVPN tunnel is active or configured protocol is OpenVPN:
    local active_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "")
    if [ "$active_proto" = "ovpn" ] || [ -d "/sys/class/net/tun_ovpn" ]; then
        if [ "$(get_config_value "VPN_INTENTIONALLY_DOWN")" = "1" ] || \
           [ "$(uci -q get network.tun_ovpn.disabled)" = "1" ] || \
           [ "$(get_active_session_var "ACTIVE_LOCATION")" = "Disconnected" ]; then
            [ "$silent" != "--silent" ] && echo "ℹ️ Tunnel for OpenVPN® is intentionally disabled."
            return 0
        fi

        local ovpn_online=0
        local ovpn_hiccup_hold=0
        if [ -d "/sys/class/net/tun_ovpn" ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            local _ovpn_try=0
            while [ $_ovpn_try -lt 2 ]; do
                if ping -c 1 -W 3 -I tun_ovpn 1.1.1.1 >/dev/null 2>&1 || ping -c 1 -W 3 -I tun_ovpn 8.8.8.8 >/dev/null 2>&1; then
                    ovpn_online=1
                    rm -f "$OVPN_PING_FAIL_FILE" 2>/dev/null
                    break
                fi
                _ovpn_try=$((_ovpn_try + 1))
                [ $_ovpn_try -lt 2 ] && sleep 1
            done
            if [ "$ovpn_online" -eq 0 ]; then
                local _ovpn_fails=0
                [ -f "$OVPN_PING_FAIL_FILE" ] && read -r _ovpn_fails < "$OVPN_PING_FAIL_FILE" 2>/dev/null
                case "$_ovpn_fails" in ''|*[!0-9]*) _ovpn_fails=$(printf '%s' "$_ovpn_fails" | tr -dc '0-9') ;; esac
                _ovpn_fails=$(( ${_ovpn_fails:-0} + 1 ))
                echo "$_ovpn_fails" > "$OVPN_PING_FAIL_FILE" 2>/dev/null
                if [ "$_ovpn_fails" -lt 2 ]; then
                    ovpn_hiccup_hold=1
                    skip_wg_health_checks=1
                    [ "$silent" != "--silent" ] && echo "⏳ Tunnel for OpenVPN® ping hiccup (${_ovpn_fails}/2); holding tunnel before recovery."
                fi
            fi
        else
            rm -f "$OVPN_PING_FAIL_FILE" 2>/dev/null
        fi

        if [ "$ovpn_online" -eq 1 ]; then
            if [ -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ]; then
                local _ov_down_start _ov_down_min _ov_wan_thresh _ov_wan_if_disp _ov_rec_prof
                _ov_down_start=$(head -n1 "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" 2>/dev/null | tr -dc '0-9')
                rm -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" 2>/dev/null
                if [ -n "$_ov_down_start" ] && [ "$_ov_down_start" -gt 0 ] 2>/dev/null; then
                    _ov_down_min=$(( (now_epoch - _ov_down_start) / 60 ))
                    _ov_wan_thresh=$(echo "${NOTIFY_WAN_DOWN_THRESHOLD_MIN:-10}" | tr -dc '0-9')
                    _ov_wan_thresh=${_ov_wan_thresh:-10}
                    [ "$_ov_wan_thresh" -le 0 ] && _ov_wan_thresh=10
                    if [ "$_ov_down_min" -ge "$_ov_wan_thresh" ]; then
                        _ov_wan_if_disp=$(detect_wan_iface_name 2>/dev/null | tr 'a-z' 'A-Z')
                        [ -z "$_ov_wan_if_disp" ] && _ov_wan_if_disp="WAN"
                        log_autopilot_event "WAN_OUTAGE" "${_ov_wan_if_disp} Gateway" "Internet connection restored after ${_ov_down_min}m outage" "$AUTOPILOT_LOG"
                    fi
                fi
                _ov_rec_prof=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "tun_ovpn")")
                log_autopilot_event "HEALED" "${_ov_rec_prof:-tun_ovpn}" "Physical WAN Restored — Tunnel for OpenVPN® Resumed" "$AUTOPILOT_LOG"
            fi
            [ "$silent" != "--silent" ] && echo "✓ Tunnel for OpenVPN® (tun_ovpn) is active and online."
            skip_wg_health_checks=1
            # Two-Way Stealth TCP :443 Failback: probe primary WireGuard UDP every 30m when acting as Stealth Fallback
            local _stealth_fb_act=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
            if [ "$_stealth_fb_act" = "1" ]; then
                local _last_sp=0
                [ -f /tmp/wgopilot_stealth_probe.ts ] && read -r _last_sp < /tmp/wgopilot_stealth_probe.ts 2>/dev/null
                _last_sp=$(printf '%s' "$_last_sp" | tr -dc '0-9')
                _last_sp=${_last_sp:-0}
                if [ $((now_epoch - _last_sp)) -ge 1800 ]; then
                    local _wg_ep=$(uci -q get network.${INTERFACE}.endpoint_host 2>/dev/null)
                    [ -z "$_wg_ep" ] && _wg_ep=$(get_uci_wg_peer_opt "$INTERFACE" "endpoint_host" 2>/dev/null)
                    if [ -n "$_wg_ep" ] && is_wireguard_key_valid "$active_pk" && ! is_wgopilot_locked; then
                        local _fb_own_lock=0
                        if acquire_wgopilot_lock "stealth_failback"; then
                            _fb_own_lock=1
                            _ap_arm_lock_traps
                            echo "$now_epoch" > /tmp/wgopilot_stealth_probe.ts 2>/dev/null
                            local _fb_probe_ts=$(date +%s 2>/dev/null || echo "$now_epoch")
                            _fb_probe_ts=$(printf '%s' "$_fb_probe_ts" | tr -dc '0-9')
                            _fb_probe_ts=${_fb_probe_ts:-$now_epoch}
                            local _fb_prev_hs=0 _fb_wgb="wg"
                            type _wg_bin >/dev/null 2>&1 && _fb_wgb=$(_wg_bin "$INTERFACE")
                            if command -v "$_fb_wgb" >/dev/null 2>&1; then
                                _fb_prev_hs=$("$_fb_wgb" show "${INTERFACE}" latest-handshakes 2>/dev/null | awk -v pk="$active_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
                            fi
                            _fb_prev_hs=${_fb_prev_hs:-0}
                            if [ "$(get_config_value "WG_NOHOSTROUTE" "0")" != "1" ]; then
                                pin_endpoint_route "$_wg_ep" "$(detect_wan_gw)" "$(detect_wan_dev)" >/dev/null 2>&1 || true
                            fi
                            uci -q delete network.${INTERFACE}.disabled 2>/dev/null || true
                            uci_commit_if_changed network >/dev/null 2>&1 || true
                            ifup "$INTERFACE" >/dev/null 2>&1 || true
                            local _fb_ok=0 _fb_w=0
                            while [ $_fb_w -lt 5 ]; do
                                refresh_wgopilot_lock 2>/dev/null || true
                                local _fb_cur_hs=0
                                if command -v "$_fb_wgb" >/dev/null 2>&1; then
                                    _fb_cur_hs=$("$_fb_wgb" show "${INTERFACE}" latest-handshakes 2>/dev/null | awk -v pk="$active_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
                                fi
                                _fb_cur_hs=${_fb_cur_hs:-0}
                                if [ "$_fb_cur_hs" -gt 0 ] 2>/dev/null && [ "$_fb_cur_hs" -gt "$_fb_prev_hs" ] 2>/dev/null && [ "$_fb_cur_hs" -ge "$_fb_probe_ts" ] 2>/dev/null; then
                                    _fb_ok=1
                                    break
                                fi
                                sleep 1
                                _fb_w=$((_fb_w + 1))
                            done
                            if [ "$_fb_ok" -eq 1 ]; then
                                sh "${HELPERS_DIR}/openvpn_engine.sh" --down "pre_up" >/dev/null 2>&1 || true
                                set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
                                set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
                                set_config_value "TUNNEL_PROTOCOL" "wireguard"
                                set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
                                set_active_session_var "ACTIVE_TUNNEL_PROTO" "wg"
                                set_active_session_var "ACTIVE_IP" "$_wg_ep"
                                set_active_session_var "ACTIVE_ENDPOINT" "$_wg_ep"
                                _fb_met=$(uci -q get "network.${INTERFACE}.metric" 2>/dev/null | tr -dc '0-9')
                                _fb_met=${_fb_met:-5}
                                ip route replace 0.0.0.0/1 dev "$INTERFACE" metric "$_fb_met" 2>/dev/null || true
                                ip route replace 128.0.0.0/1 dev "$INTERFACE" metric "$_fb_met" 2>/dev/null || true
                                command -v sync_wgopilot_resolv_file >/dev/null 2>&1 && sync_wgopilot_resolv_file "$INTERFACE" >/dev/null 2>&1 || true
                                /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
                                command -v flush_wan_conntrack >/dev/null 2>&1 && flush_wan_conntrack >/dev/null 2>&1 || true
                                persist_active_session
                                log_autopilot_event "HEALED" "${_wg_ep}" "Stealth TCP :443 Failback — UDP reachable again; restored primary tunnel (WireGuard®)" "$AUTOPILOT_LOG"
                                [ "$silent" != "--silent" ] && echo "🟢 Stealth TCP :443 Failback: Primary WireGuard® UDP restored (${_wg_ep})."
                            else
                                ifdown "$INTERFACE" >/dev/null 2>&1 || true
                                ip link set "$INTERFACE" down >/dev/null 2>&1 || true
                                if [ -n "$(uci -q get "network.${INTERFACE}" 2>/dev/null)" ]; then
                                    uci -q set "network.${INTERFACE}.disabled=1" 2>/dev/null || true
                                    uci_commit_if_changed network >/dev/null 2>&1 || true
                                fi
                            fi
                            if [ "$_fb_own_lock" = "1" ]; then
                                release_wgopilot_lock
                                _fb_own_lock=0
                                _ap_restore_traps
                            fi
                        fi
                    fi
                fi
            fi
        elif [ "$ovpn_hiccup_hold" -eq 1 ]; then
            skip_wg_health_checks=1
        else
            # OpenVPN tunnel is down or ping unreachable (confirmed past 2-strike hysteresis): attempt healing
            if is_physical_wan_online; then
                if is_wgopilot_locked; then
                    [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Skipping OpenVPN healing."
                    return 0
                fi
                local _ovpn_own_lock=0
                if acquire_wgopilot_lock "autopilot_ovpn"; then
                    _ovpn_own_lock=1
                    _ap_arm_lock_traps
                else
                    [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Skipping OpenVPN healing."
                    return 0
                fi

                local active_ovpn_prof=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
                local _stealth_fb_keep=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
                [ "$silent" != "--silent" ] && echo "⚠️ Tunnel for OpenVPN® is unresponsive. Attempting healing..."
                refresh_wgopilot_lock 2>/dev/null || true
                if [ -d "/sys/class/net/tun_ovpn" ]; then
                    WGOPILOT_STEALTH_FALLBACK="$_stealth_fb_keep" sh "${HELPERS_DIR}/openvpn_engine.sh" --restart "$active_ovpn_prof" >/dev/null 2>&1 || true
                    log_autopilot_event "OVPN_RESTARTED" "${active_ovpn_prof:-tun_ovpn}" "OpenVPN Ping Unreachable; Tunnel Restarted" "$AUTOPILOT_LOG"
                else
                    WGOPILOT_STEALTH_FALLBACK="$_stealth_fb_keep" sh "${HELPERS_DIR}/openvpn_engine.sh" --connect "$active_ovpn_prof" >/dev/null 2>&1 || true
                    log_autopilot_event "OVPN_RESTARTED" "${active_ovpn_prof:-tun_ovpn}" "Active OpenVPN Protocol Down; Restarted" "$AUTOPILOT_LOG"
                fi

                sleep 2
                if [ -d "/sys/class/net/tun_ovpn" ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
                    if ping -c 1 -W 3 -I tun_ovpn 1.1.1.1 >/dev/null 2>&1 || ping -c 1 -W 3 -I tun_ovpn 8.8.8.8 >/dev/null 2>&1; then
                        rm -f "$OVPN_PING_FAIL_FILE" 2>/dev/null
                        [ "$silent" != "--silent" ] && echo "✓ Tunnel for OpenVPN® healed successfully."
                        skip_wg_health_checks=1
                    fi
                fi

                # Active profile restart/connect failed to restore connectivity:
                # Try alternate available .ovpn profile failover (at most 3 retries; active provider folder first)
                if [ "$skip_wg_health_checks" -eq 0 ]; then
                    local ovpn_dir="${OVPN_CONFIG_DIR:-${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}}"
                    local _ovpn_prov=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                    local _tried_ovpn=""
                    local _ovpn_alt_tries=0
                    local _act_ovpn_base=""
                    [ -n "$active_ovpn_prof" ] && _act_ovpn_base=$(basename "$active_ovpn_prof")
                    local _act_ovpn_dir=""
                    if [ -n "$_act_ovpn_base" ] && [ -d "$ovpn_dir" ]; then
                        local _act_ovpn_path=$(find "$ovpn_dir" -type f -name "$_act_ovpn_base" 2>/dev/null | head -n1)
                        [ -n "$_act_ovpn_path" ] && _act_ovpn_dir=$(dirname "$_act_ovpn_path")
                    fi
                    local _ovpn_search_dir=""
                    if [ -n "$_act_ovpn_dir" ] && [ -d "$_act_ovpn_dir" ]; then
                        for _chk_f in "$_act_ovpn_dir"/*.ovpn; do
                            [ -f "$_chk_f" ] || continue
                            [ "$(basename "$_chk_f")" = "$_act_ovpn_base" ] && continue
                            _ovpn_search_dir="$_act_ovpn_dir"
                            break
                        done
                    fi
                    if [ -z "$_ovpn_search_dir" ] && [ -d "${ovpn_dir}/${_ovpn_prov}" ]; then
                        for _chk_f in "${ovpn_dir}/${_ovpn_prov}"/*.ovpn; do
                            [ -f "$_chk_f" ] || continue
                            [ "$(basename "$_chk_f")" = "$_act_ovpn_base" ] && continue
                            _ovpn_search_dir="${ovpn_dir}/${_ovpn_prov}"
                            break
                        done
                    fi
                    _ap_try_ovpn_alt_prof() {
                        local _alt_prof="$1"
                        [ -f "$_alt_prof" ] || return 1
                        case "$_tried_ovpn" in *"|${_alt_prof}|"*) return 1 ;; esac
                        _tried_ovpn="${_tried_ovpn}|${_alt_prof}|"
                        local _prof_base=$(basename "$_alt_prof")
                        [ "$_prof_base" = "$_act_ovpn_base" ] && return 1
                        [ "$_ovpn_alt_tries" -ge 3 ] && return 2
                        _ovpn_alt_tries=$((_ovpn_alt_tries + 1))
                        refresh_wgopilot_lock 2>/dev/null || true
                        [ "$silent" != "--silent" ] && echo "🔄 Failing over to alternate OpenVPN profile: $_prof_base..."
                        WGOPILOT_STEALTH_FALLBACK="${_stealth_fb_keep:-0}" sh "${HELPERS_DIR}/openvpn_engine.sh" --connect "$_prof_base" >/dev/null 2>&1 || return 1
                        sleep 2
                        if [ -d "/sys/class/net/tun_ovpn" ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
                            if ping -c 1 -W 3 -I tun_ovpn 1.1.1.1 >/dev/null 2>&1 || ping -c 1 -W 3 -I tun_ovpn 8.8.8.8 >/dev/null 2>&1; then
                                rm -f "$OVPN_PING_FAIL_FILE" 2>/dev/null
                                log_autopilot_event "OVPN_FAILOVER" "$_prof_base" "OpenVPN healed via alternate profile failover" "$AUTOPILOT_LOG"
                                [ "$silent" != "--silent" ] && echo "✓ OpenVPN restored via alternate profile: $_prof_base"
                                skip_wg_health_checks=1
                                return 0
                            fi
                        fi
                        return 1
                    }
                    if [ -n "$_ovpn_search_dir" ]; then
                        for _alt_prof in "$_ovpn_search_dir"/*.ovpn; do
                            _ap_try_ovpn_alt_prof "$_alt_prof"
                            case "$?" in 0|2) break ;; esac
                        done
                    elif [ -d "$ovpn_dir" ]; then
                        for _alt_prof in "$ovpn_dir"/*.ovpn "$ovpn_dir"/*/*.ovpn; do
                            _ap_try_ovpn_alt_prof "$_alt_prof"
                            case "$?" in 0|2) break ;; esac
                        done
                    fi
                fi

                # If all OpenVPN profiles failed to connect, allow Autopilot to fall through to WireGuard recovery
                if [ "$skip_wg_health_checks" -eq 0 ]; then
                    rm -f "$OVPN_PING_FAIL_FILE" 2>/dev/null
                    log_autopilot_event "OVPN_EXHAUSTED" "${active_ovpn_prof:-tun_ovpn}" "OpenVPN recovery failed; falling through to WireGuard backup" "$AUTOPILOT_LOG"
                    [ "$silent" != "--silent" ] && echo "⚠️ Server for OpenVPN® unresponsive and all OpenVPN® attempts failed; falling through to WireGuard® backup..."
                    _ovpn_fell_through=1
                fi
                if [ "$_ovpn_own_lock" = "1" ]; then
                    release_wgopilot_lock
                    _ovpn_own_lock=0
                    _ap_restore_traps
                fi
            else
                [ ! -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ] && echo "$now_epoch" > "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}"
                [ "$silent" != "--silent" ] && echo "⚠️ Physical WAN is down; skipping OpenVPN healing."
                return 0
            fi
        fi
    fi

    if [ "$skip_wg_health_checks" -eq 0 ] && [ "$silent" = "--silent" ]; then
        # Fast-path intentional disconnect check without spawning ICMP ping probes
        local _wg_disabled_skip=0
        if [ "$(uci -q get network.${INTERFACE}.disabled)" = "1" ]; then
            if [ "$_ovpn_fell_through" -eq 1 ] && { [ "$(get_config_value "OVPN_STEALTH_FALLBACK" "0")" = "1" ] || [ "$(get_config_value "STEALTH_FALLBACK_ACTIVE" "0")" = "1" ]; }; then
                _wg_disabled_skip=0
            else
                _wg_disabled_skip=1
            fi
        fi
        if [ "$_wg_disabled_skip" -eq 1 ] || \
           [ "$(get_active_session_var "ACTIVE_LOCATION")" = "Disconnected" ]; then
            return 0
        fi
        local cfg_priv=$(uci -q get network.${INTERFACE}.private_key)
        local _priv_ok=0
        is_wireguard_key_valid "$cfg_priv" && _priv_ok=1
        unset -v cfg_priv
        if [ "$_priv_ok" -ne 1 ]; then
            return 0
        fi
    fi

    [ "$skip_wg_health_checks" -eq 0 ] && [ "$silent" != "--silent" ] && echo "🔍 Auditing active VPN tunnel handshake & server load..."

    # Kernel Handshake Fast-Path: Read handshake age (<2ms netlink read) before spawning WAN ICMP pings
    local diff=0
    local needs_recovery=0
    local reason=""

    if [ "$skip_wg_health_checks" -eq 0 ]; then
        diff=$(get_handshake_age "$active_pk" "${INTERFACE}")
        if [ "$diff" -lt 0 ]; then
            needs_recovery=1
            reason="Dead Handshake"
        elif [ "$diff" -gt "$hs_timeout" ]; then
            needs_recovery=1
            reason="Handshake Timeout (${diff}s > ${hs_timeout}s)"
        fi
    fi

    # WAN Connectivity Pre-Check: Only run external ICMP ping probes if handshake is stale/dead,
    # if recovering from a logged WAN outage, or if running interactively
    if [ $needs_recovery -eq 1 ] || [ -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ] || [ "$silent" != "--silent" ]; then
        if [ "$silent" = "--silent" ] && [ $needs_recovery -eq 1 ] && [ "$(diagnose_tunnel_health)" = "INTENTIONALLY_OFF" ]; then
            return 0
        fi
        if ! is_physical_wan_online; then
            [ ! -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ] && echo "$now_epoch" > "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}"
            [ "$silent" != "--silent" ] && echo "⛈️ Upstream WAN is offline. Delaying Autopilot failover..."
            return 0
        else
            command -v ensure_clock_synced_for_handshake >/dev/null 2>&1 && ensure_clock_synced_for_handshake >/dev/null 2>&1 || true
            if [ -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ]; then
                local down_start=$(head -n1 "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" 2>/dev/null | tr -dc '0-9')
                rm -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" 2>/dev/null
                local fresh_gw=$(detect_wan_gw --refresh 2>/dev/null)
                local fresh_dev=$(detect_wan_dev --refresh 2>/dev/null)
                ensure_pbr_table_100 "$fresh_gw" "$fresh_dev" >/dev/null 2>&1 || true
                local cur_ep=$(uci -q get network.${INTERFACE}.endpoint_host 2>/dev/null)
                [ -z "$cur_ep" ] && cur_ep=$(get_uci_wg_peer_opt "$INTERFACE" "endpoint_host" 2>/dev/null)
                [ -n "$cur_ep" ] && pin_endpoint_route "$cur_ep" "$fresh_gw" "$fresh_dev" >/dev/null 2>&1 || true
                if [ -n "$down_start" ] && [ "$down_start" -gt 0 ]; then
                    local down_sec=$(( now_epoch - down_start ))
                    local down_min=$(( down_sec / 60 ))
                    local wan_thresh=$(echo "${NOTIFY_WAN_DOWN_THRESHOLD_MIN:-10}" | tr -dc '0-9')
                    wan_thresh=${wan_thresh:-10}
                    [ "$wan_thresh" -le 0 ] && wan_thresh=10
                    if [ "$down_min" -ge "$wan_thresh" ]; then
                        local wan_if_disp=$(detect_wan_iface_name 2>/dev/null | tr 'a-z' 'A-Z')
                        [ -z "$wan_if_disp" ] && wan_if_disp="WAN"
                        log_autopilot_event "WAN_OUTAGE" "${wan_if_disp} Gateway" "Internet connection restored after ${down_min}m outage" "$AUTOPILOT_LOG"
                    fi
                fi
                if [ $needs_recovery -eq 1 ]; then
                    local _tunnel_ok=0
                    if ping -c 2 -W 2 -I "$INTERFACE" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 || ping -c 2 -W 2 "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1; then
                        _tunnel_ok=1
                    else
                        local hs_age=$(get_latest_handshake_age "$active_pk" "${INTERFACE}")
                        if [ "$hs_age" -ge 0 ] && [ "$hs_age" -le "$(get_handshake_timeout)" ]; then
                            _tunnel_ok=1
                        fi
                    fi
                    if [ $_tunnel_ok -eq 1 ]; then
                        needs_recovery=0
                        reason=""
                        fail_reason=""
                        local cur_h=$(get_active_session_var "ACTIVE_HOSTNAME")
                        [ -z "$cur_h" ] && cur_h=$(uci -q get network.${INTERFACE}.endpoint_host)
                        log_autopilot_event "HEALED" "${cur_h:-Primary Tunnel}" "Physical WAN Restored — Primary Tunnel Handshake Resumed" "$AUTOPILOT_LOG"
                    fi
                fi
            fi
        fi
    fi

    # 1b. Dynamic Endpoint DNS Watchdog (re-resolve stale DDNS / hostname endpoints before full failover)
    if [ $needs_recovery -eq 1 ] && [ "${ENDPOINT_WATCHDOG:-1}" = "1" ]; then
        if type is_wgopilot_locked >/dev/null 2>&1 && is_wgopilot_locked; then
            [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Deferring DDNS recovery."
            return 0
        fi
        local _ddns_cb_lock=0
        if type acquire_wgopilot_lock >/dev/null 2>&1; then
            if acquire_wgopilot_lock "ddns_watchdog"; then
                _ddns_cb_lock=1
                _ap_arm_lock_traps
            else
                [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Deferring DDNS recovery."
                return 0
            fi
        fi
        if sync_ddns_endpoint "$([ "$silent" = "--silent" ] && echo "--silent" || echo "")"; then
            active_pk=$(uci -q get network.${INTERFACE}.public_key)
            local _ddns_wait=0
            while [ $_ddns_wait -lt 5 ]; do
                if is_wireguard_connected "$active_pk" 30 "$INTERFACE"; then
                    needs_recovery=0
                    reason=""
                    break
                fi
                sleep 1
                _ddns_wait=$((_ddns_wait + 1))
            done
        fi
        if [ "$_ddns_cb_lock" = "1" ]; then
            release_wgopilot_lock
            _ddns_cb_lock=0
            _ap_restore_traps
        fi
    fi

    # Determine whether external API load polling is due (every 30m on silent ticks; always on interactive)
    local metered_saver=$(get_config_value "METERED_WAN_SAVER" "0" 2>/dev/null)
    local load_check_due=1
    if [ "$silent" = "--silent" ] && [ $needs_recovery -eq 0 ]; then
        if [ "$metered_saver" = "1" ]; then
            load_check_due=0
        else
            local last_ld_ts=0
            [ -f "${PATH_LOAD_CHECK_TS:-/tmp/wgopilot_load_check.ts}" ] && read -r last_ld_ts < "${PATH_LOAD_CHECK_TS:-/tmp/wgopilot_load_check.ts}" 2>/dev/null
            case "$last_ld_ts" in ''|*[!0-9]*) last_ld_ts=$(printf '%s' "$last_ld_ts" | tr -dc '0-9') ;; esac
            last_ld_ts=${last_ld_ts:-0}
            if [ $((now_epoch - last_ld_ts)) -lt 1800 ]; then
                load_check_due=0
            else
                echo "$now_epoch" > "${PATH_LOAD_CHECK_TS:-/tmp/wgopilot_load_check.ts}" 2>/dev/null
            fi
        fi
    fi

    # 2. Server Load Check (with Active Stream Guard)
    if [ "$skip_wg_health_checks" -eq 0 ] && is_provider_automated && [ $needs_recovery -eq 0 ] && [ "$LOAD_THRESHOLD" -gt 0 ] && [ $load_check_due -eq 1 ]; then
        local curr_host=$(uci -q get network.${INTERFACE}.endpoint_host)
        if [ -n "$curr_host" ]; then
            local curr_load=$("$PROVIDER_SCRIPT" get_server_load "$curr_host" 2>/dev/null)
            case "$curr_load" in ''|*[!0-9]*) curr_load="" ;; esac
            if [ -z "$curr_load" ]; then
                local act_h_name=$(get_active_session_var "ACTIVE_HOSTNAME")
                [ -n "$act_h_name" ] && curr_load=$("$PROVIDER_SCRIPT" get_server_load "$act_h_name" 2>/dev/null)
                case "$curr_load" in ''|*[!0-9]*) curr_load="" ;; esac
            fi

            if [ -n "$curr_load" ] && [ "$curr_load" -ge "$LOAD_THRESHOLD" ]; then
                # Check if user is actively streaming before kicking off a load-failover
                if is_traffic_active; then
                    [ "$silent" != "--silent" ] && echo "⚠️ High server load (${curr_load}%), but active stream/download detected. Delaying failover..."
                    return 0
                else
                    needs_recovery=1
                    reason="High Server Load (${curr_load}% >= ${LOAD_THRESHOLD}%)"
                fi
            else
                [ "$silent" != "--silent" ] && echo "✓ Server load healthy (${curr_load:-N/A}%)."
            fi
        fi
    fi

    # 3. Smart Packet-Loss & Throttling Failover (MAX_LOSS_PCT & MAX_RTT_MS)
    if [ "$skip_wg_health_checks" -eq 0 ] && [ $needs_recovery -eq 0 ] && { [ "$metered_saver" != "1" ] || [ "$silent" != "--silent" ]; }; then
        local max_loss=$(printf '%s' "${MAX_LOSS_PCT:-${DEFAULT_MAX_LOSS_PCT:-40}}" | tr -dc '0-9')
        max_loss=${max_loss:-${DEFAULT_MAX_LOSS_PCT:-40}}
        local max_rtt=$(printf '%s' "${MAX_RTT_MS:-${DEFAULT_MAX_RTT_MS:-450}}" | tr -dc '0-9')
        max_rtt=${max_rtt:-${DEFAULT_MAX_RTT_MS:-450}}

        if [ "$max_loss" -gt 0 ] || [ "$max_rtt" -gt 0 ]; then
            local ping_probe_target="${PING_PROBE_TARGET:-1.1.1.1}"
            local alt_probe="8.8.8.8"
            [ "$ping_probe_target" = "8.8.8.8" ] && alt_probe="9.9.9.9"
            local ping_out
            local ping_rc=0
            ping_out=$(ping -c 3 -W 2 -I "$INTERFACE" "$ping_probe_target" 2>&1) || ping_rc=$?
            local loss_pct
            loss_pct=$(printf '%s' "$ping_out" | sed -En 's/.* ([0-9]+)% packet loss.*/\1/p' | tr -dc '0-9')
            if [ -z "$loss_pct" ]; then
                if [ "$ping_rc" -ne 0 ] || ! printf '%s' "$ping_out" | grep -q 'bytes from'; then
                    loss_pct=100
                else
                    loss_pct=0
                fi
            fi
            local avg_rtt
            avg_rtt=$(printf '%s' "$ping_out" | sed -En 's/.*= [^/]*\/([0-9]+)\..*/\1/p' | tr -dc '0-9')
            if [ -z "$avg_rtt" ]; then
                avg_rtt=$(printf '%s' "$ping_out" | sed -En 's/.*= [^/]*\/([0-9]+)\/.*/\1/p' | tr -dc '0-9')
            fi
            avg_rtt=${avg_rtt:-0}

            # Secondary target check on an independent network/ASN before declaring loss or RTT failure
            # (prevents false failover if Cloudflare drops/rate-limits ICMP on a provider exit node)
            if { [ "$max_loss" -gt 0 ] && [ "$loss_pct" -ge "$max_loss" ]; } || \
               { [ "$max_rtt" -gt 0 ] && [ "$avg_rtt" -ge "$max_rtt" ]; }; then
                local alt_out alt_rc=0 alt_loss alt_rtt
                alt_out=$(ping -c 3 -W 2 -I "$INTERFACE" "$alt_probe" 2>&1) || alt_rc=$?
                alt_loss=$(printf '%s' "$alt_out" | sed -En 's/.* ([0-9]+)% packet loss.*/\1/p' | tr -dc '0-9')
                if [ -z "$alt_loss" ]; then
                    if [ "$alt_rc" -ne 0 ] || ! printf '%s' "$alt_out" | grep -q 'bytes from'; then
                        alt_loss=100
                    else
                        alt_loss=0
                    fi
                fi
                alt_rtt=$(printf '%s' "$alt_out" | sed -En 's/.*= [^/]*\/([0-9]+)\..*/\1/p' | tr -dc '0-9')
                [ -z "$alt_rtt" ] && alt_rtt=$(printf '%s' "$alt_out" | sed -En 's/.*= [^/]*\/([0-9]+)\/.*/\1/p' | tr -dc '0-9')
                if [ "$alt_loss" -lt "$loss_pct" ]; then
                    loss_pct="$alt_loss"
                    [ -n "$alt_rtt" ] && avg_rtt="$alt_rtt"
                elif [ "$alt_loss" -eq "$loss_pct" ] && [ "$alt_loss" -lt 100 ] && [ -n "$alt_rtt" ] && [ "$alt_rtt" -lt "$avg_rtt" ] 2>/dev/null; then
                    avg_rtt="$alt_rtt"
                fi
            fi

            # 2-strike confirmation (5s later) so transient 2-4s ICMP blips never trigger unnecessary city swaps
            if { [ "$max_loss" -gt 0 ] && [ "$loss_pct" -ge "$max_loss" ]; } || \
               { [ "$max_rtt" -gt 0 ] && [ "$avg_rtt" -ge "$max_rtt" ]; }; then
                sleep 5
                local c_out c_rc=0 c_loss c_rtt
                c_out=$(ping -c 3 -W 2 -I "$INTERFACE" "$alt_probe" 2>&1) || c_rc=$?
                c_loss=$(printf '%s' "$c_out" | sed -En 's/.* ([0-9]+)% packet loss.*/\1/p' | tr -dc '0-9')
                if [ -z "$c_loss" ]; then
                    if [ "$c_rc" -ne 0 ] || ! printf '%s' "$c_out" | grep -q 'bytes from'; then
                        c_loss=100
                    else
                        c_loss=0
                    fi
                fi
                c_rtt=$(printf '%s' "$c_out" | sed -En 's/.*= [^/]*\/([0-9]+)\..*/\1/p' | tr -dc '0-9')
                [ -z "$c_rtt" ] && c_rtt=$(printf '%s' "$c_out" | sed -En 's/.*= [^/]*\/([0-9]+)\/.*/\1/p' | tr -dc '0-9')
                if [ "$c_loss" -lt "$loss_pct" ]; then
                    loss_pct="$c_loss"
                    [ -n "$c_rtt" ] && avg_rtt="$c_rtt"
                elif [ "$c_loss" -eq "$loss_pct" ] && [ "$c_loss" -lt 100 ] && [ -n "$c_rtt" ] && [ "$c_rtt" -lt "$avg_rtt" ] 2>/dev/null; then
                    avg_rtt="$c_rtt"
                fi
            fi

            if { [ "$max_loss" -gt 0 ] && [ "$loss_pct" -ge "$max_loss" ]; } || \
               { [ "$max_rtt" -gt 0 ] && [ "$avg_rtt" -ge "$max_rtt" ]; }; then
                if is_traffic_active; then
                    if [ "$max_loss" -gt 0 ] && [ "$loss_pct" -ge "$max_loss" ]; then
                        [ "$silent" != "--silent" ] && echo "⚠️ High packet loss (${loss_pct}% >= ${max_loss}%), but active stream detected. Delaying failover..."
                    else
                        [ "$silent" != "--silent" ] && echo "⚠️ High latency / ISP throttling (${avg_rtt}ms >= ${max_rtt}ms), but active stream detected. Delaying failover..."
                    fi
                else
                    if ! is_physical_wan_online; then
                        [ ! -f "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}" ] && echo "$now_epoch" > "${PATH_WAN_DOWN_EPOCH:-/tmp/wgopilot_wan_down.epoch}"
                        [ "$silent" != "--silent" ] && echo "⛈️ Upstream WAN is offline. Delaying Autopilot failover..."
                        return 0
                    fi
                    if [ "$max_loss" -gt 0 ] && [ "$loss_pct" -ge "$max_loss" ]; then
                        needs_recovery=1
                        reason="Severe Packet Loss (${loss_pct}% >= ${max_loss}%)"
                        [ "$silent" != "--silent" ] && echo "🚨 High packet loss detected: ${loss_pct}% >= ${max_loss}%. Triggering smart failover..."
                    else
                        needs_recovery=1
                        reason="Throttling / High Latency (${avg_rtt}ms >= ${max_rtt}ms)"
                        [ "$silent" != "--silent" ] && echo "🚨 Severe ISP throttling detected: ${avg_rtt}ms >= ${max_rtt}ms. Triggering smart failover..."
                    fi
                fi
            fi
        fi
    fi

    # 4. Scheduled Privacy IP Rotation (daily / weekly — respects Active Stream Guard)
    if [ "$skip_wg_health_checks" -eq 0 ] && [ $needs_recovery -eq 0 ]; then
        local rot_sched="${ROTATE_SCHEDULE:-off}"
        local rot_sec=0
        case "$rot_sched" in
            daily)  rot_sec=86400 ;;
            weekly) rot_sec=604800 ;;
        esac
        if [ "$rot_sec" -gt 0 ]; then
            local conn_at=$(get_active_session_var "CONNECTED_AT" "0" | tr -dc '0-9')
            conn_at=${conn_at:-0}
            if [ "$conn_at" -gt 0 ] && [ $((now_epoch - conn_at)) -ge "$rot_sec" ]; then
                if is_traffic_active; then
                    [ "$silent" != "--silent" ] && echo "⏳ Scheduled IP rotation (${rot_sched}) due, but active stream detected. Delaying..."
                else
                    local _rot_handled=0
                    if [ "$(get_gate_select_mode 2>/dev/null)" = "pool" ] && provider_supports_pools "${PROVIDER:-nordvpn}" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
                        if sync_ddns_endpoint "$([ "$silent" = "--silent" ] && echo "--silent" || echo "")"; then
                            set_active_session_var "CONNECTED_AT" "$now_epoch"
                            persist_active_session
                            log_autopilot_event "ROTATION" "$(resolve_active_endpoint_domain)" "Scheduled City Pool IP rotation (${rot_sched})" "$AUTOPILOT_LOG"
                            _rot_handled=1
                        elif [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
                            local _rot_city=$(get_active_session_var "ACTIVE_CITY")
                            [ -z "$_rot_city" ] && _rot_city=$(resolve_active_endpoint_domain)
                            if [ -n "$_rot_city" ]; then
                                local _rot_out _rot_t="" _r_ep="" _r_pk="" _r_host="" _r_c="" _rl
                                _rot_out=$(WGOPILOT_FORCE_POOL=1 sh "${HELPERS_DIR}/lookup_city.sh" "$_rot_city" 2>/dev/null)
                                while IFS= read -r _rl || [ -n "$_rl" ]; do
                                    case "$_rl" in
                                        TYPE=*)     _rot_t="${_rl#*=}" ;;
                                        ENDPOINT=*) _r_ep="${_rl#*=}" ;;
                                        PUBKEY=*)   _r_pk="${_rl#*=}" ;;
                                        HOSTNAME=*) _r_host="${_rl#*=}" ;;
                                        CITY=*)     _r_c="${_rl#*=}" ;;
                                    esac
                                done <<EOF
$_rot_out
EOF
                                if [ "$_rot_t" = "RESOLVED" ]; then
                                    local _r_ip=$(parse_endpoint_host "$_r_ep")
                                    local _r_port=$(parse_endpoint_port "$_r_ep")
                                    local _cur_rot_ip=$(uci -q get network.${INTERFACE}.endpoint_host 2>/dev/null)
                                    if [ -n "$_r_ip" ] && [ "$_r_ip" != "$_cur_rot_ip" ] && [ -n "$_r_pk" ]; then
                                        if apply_endpoint_config "$_r_ip" "${_r_port:-51820}" "$_r_pk" "${_r_host:-$_r_ip}" "" "" "" "" "" "${_r_host:-$_r_ip}" "${_r_c:-$_rot_city}" "${PROVIDER:-nordvpn}"; then
                                            log_autopilot_event "ROTATION" "${_r_host:-$_r_ip}" "Scheduled City Pool IP rotation (${rot_sched})" "$AUTOPILOT_LOG"
                                            _rot_handled=1
                                        fi
                                    fi
                                fi
                            fi
                        fi
                    fi
                    if [ "$_rot_handled" -eq 0 ]; then
                        needs_recovery=1
                        reason="Scheduled Privacy IP Rotation (${rot_sched})"
                    fi
                fi
            fi
        fi
    fi

    local had_prior_fail=0
    if [ -f "${AUTOPILOT_ADVISORY_LAST:-/tmp/autopilot_advisory.last}" ]; then
        local _prev_c=$(cut -d'|' -f2 "${AUTOPILOT_ADVISORY_LAST:-/tmp/autopilot_advisory.last}" 2>/dev/null)
        case "$_prev_c" in
            FAILOVER_FAIL|DRILL_FAIL|OVPN_EXHAUSTED|CONF_DUAL_DOWN|ROLLBACK|WARN)
                had_prior_fail=1
                ;;
        esac
    fi

    if [ $needs_recovery -eq 0 ]; then
        if [ "$had_prior_fail" -eq 1 ]; then
            if ! is_provider_automated; then
                local act_prof_raw=$(get_active_session_var "ACTIVE_PROFILE")
                local act_prof_bname=$(basename "${act_prof_raw:-Primary}" .conf)
                log_autopilot_event "HEALED" "${act_prof_bname}.conf" "Primary profile (${act_prof_bname}.conf) restored and connected after outage (Handshake ${diff:-0}s ago)" "$AUTOPILOT_LOG"
            else
                local cur_h=$(get_active_session_var "ACTIVE_HOSTNAME")
                [ -z "$cur_h" ] && cur_h=$(uci -q get network.${INTERFACE}.endpoint_host)
                log_autopilot_event "HEALED" "${cur_h:-Tunnel}" "Primary tunnel (${cur_h:-Tunnel}) restored and connected after outage (Handshake ${diff:-0}s ago)" "$AUTOPILOT_LOG"
            fi
        fi
        [ "$silent" != "--silent" ] && echo "✓ VPN tunnel healthy (Handshake ${diff:-0}s ago)."
        if [ -n "$LED_DEVICE" ] && [ -f "$LED_HELPER" ]; then
            local cur_led=""
            [ -f "${PATH_LED_STATE:-/tmp/wgopilot_led.state}" ] && read -r cur_led < "${PATH_LED_STATE:-/tmp/wgopilot_led.state}" 2>/dev/null
            [ "$cur_led" != "connected" ] && "$LED_HELPER" --set connected >/dev/null 2>&1
        fi

        local n_h="${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}"
        if [ -f "$n_h" ]; then
            if [ "${NOTIFY_DEADMAN_ENABLED:-0}" = "1" ] && [ -n "$NOTIFY_DEADMAN_URL" ]; then
                ("$n_h" --deadman-ping &) >/dev/null 2>&1
            fi
            local k_age_days=$(echo "${NOTIFY_KEY_AGE_DAYS:-60}" | tr -dc '0-9')
            if [ "${k_age_days:-60}" -gt 0 ]; then
                local last_ka_ts=0
                [ -f "${PATH_KEY_AGE_TS:-/tmp/wgopilot_key_age.ts}" ] && read -r last_ka_ts < "${PATH_KEY_AGE_TS:-/tmp/wgopilot_key_age.ts}" 2>/dev/null
                last_ka_ts=$(echo "$last_ka_ts" | tr -dc '0-9')
                last_ka_ts=${last_ka_ts:-0}
                if [ $((now_epoch - last_ka_ts)) -ge 86400 ]; then
                    echo "$now_epoch" > "${PATH_KEY_AGE_TS:-/tmp/wgopilot_key_age.ts}" 2>/dev/null
                    ("$n_h" --check-key-age &) >/dev/null 2>&1
                fi
            fi
        fi

        local pf_h="${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}"
        if [ -f "$pf_h" ] && [ "${PORT_FORWARD_ENABLED:-0}" = "1" ]; then
            ("$pf_h" --keepalive &) >/dev/null 2>&1
        fi

        # Persist dynamic domain bypass IP set cache before unexpected fw4/fw3 reloads (inlined to avoid spawning domain_bypass.sh)
        if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && { { [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; } || command -v ipset >/dev/null 2>&1; }; then
            local _bp_ips=""
            if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
                _bp_ips=$(nft list set inet fw4 wan_bypass_v4 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | grep -v '^192\.0\.0\.' | sort -u)
            elif command -v ipset >/dev/null 2>&1; then
                _bp_ips=$(ipset list wan_bypass_v4 2>/dev/null | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/ {print $1}' | grep -v '^192\.0\.0\.' | sort -u)
            fi
            if [ -n "$_bp_ips" ]; then
                printf '%s\n' "$_bp_ips" > /tmp/wgopilot_bypass_v4.cache 2>/dev/null
            else
                rm -f /tmp/wgopilot_bypass_v4.cache 2>/dev/null
            fi
        fi

        # Periodic weekly (7-day) clock drift verification & auto-sync (WireGuard TAI64N replay guard)
        if command -v get_clock_skew_seconds >/dev/null 2>&1; then
            local last_clk_ts=0
            [ -f "${PATH_CLOCK_SYNC_TS:-/tmp/wgopilot_clock_sync.ts}" ] && read -r last_clk_ts < "${PATH_CLOCK_SYNC_TS:-/tmp/wgopilot_clock_sync.ts}" 2>/dev/null
            case "$last_clk_ts" in ''|*[!0-9]*) last_clk_ts=$(printf '%s' "$last_clk_ts" | tr -dc '0-9') ;; esac
            last_clk_ts=${last_clk_ts:-0}
            if [ $((now_epoch - last_clk_ts)) -ge 604800 ]; then
                local clk_skew=$(get_clock_skew_seconds)
                if [ "$clk_skew" -ge 60 ] 2>/dev/null; then
                    sync_router_clock >/dev/null 2>&1
                    log_autopilot_event "CLOCK_SYNC" "NTP/HTTP" "Auto-corrected ${clk_skew}s router clock drift" "$AUTOPILOT_LOG"
                else
                    echo "$now_epoch" > "${PATH_CLOCK_SYNC_TS:-/tmp/wgopilot_clock_sync.ts}" 2>/dev/null
                fi
            fi
        fi

        # 3b. Periodic 15-minute Router System Health Watchdog (daemons + /overlay & /tmp disk)
        local last_sh_ts=0
        [ -f "/tmp/wgopilot_syshealth_check.ts" ] && read -r last_sh_ts < "/tmp/wgopilot_syshealth_check.ts" 2>/dev/null
        case "$last_sh_ts" in ''|*[!0-9]*) last_sh_ts=$(printf '%s' "$last_sh_ts" | tr -dc '0-9') ;; esac
        last_sh_ts=${last_sh_ts:-0}
        if [ $((now_epoch - last_sh_ts)) -ge 900 ]; then
            echo "$now_epoch" > "/tmp/wgopilot_syshealth_check.ts" 2>/dev/null
            local _sh_svc _sh_ts _sh_pct _sh_mnt
            for _sh_svc in rpcd uhttpd nginx dnsmasq; do
                if [ -x "/etc/init.d/${_sh_svc}" ] && /etc/init.d/"$_sh_svc" enabled >/dev/null 2>&1 && ! pidof "$_sh_svc" >/dev/null 2>&1; then
                    /etc/init.d/"$_sh_svc" restart >/dev/null 2>&1
                    _sh_ts=0
                    [ -f "/tmp/wgopilot_syshealth_alert_${_sh_svc}.ts" ] && read -r _sh_ts < "/tmp/wgopilot_syshealth_alert_${_sh_svc}.ts" 2>/dev/null
                    _sh_ts=$(echo "$_sh_ts" | tr -dc '0-9')
                    if [ $((now_epoch - ${_sh_ts:-0})) -ge 21600 ]; then
                        echo "$now_epoch" > "/tmp/wgopilot_syshealth_alert_${_sh_svc}.ts" 2>/dev/null
                        log_autopilot_event "SYSTEM_HEALTH" "Daemon Auto-Restarted: ${_sh_svc}" "Autopilot detected ${_sh_svc} was not running and automatically restarted it." "$AUTOPILOT_LOG"
                    fi
                fi
            done
            for _sh_mnt in /overlay /tmp; do
                if [ -d "$_sh_mnt" ]; then
                    _sh_pct=$(df -P "$_sh_mnt" 2>/dev/null | awk 'NR==2 {gsub(/%/,"",$5); print $5}' | tr -dc '0-9')
                    if [ -n "$_sh_pct" ] && [ "$_sh_pct" -ge 90 ] 2>/dev/null; then
                        local _sh_key=$(echo "$_sh_mnt" | tr -dc 'a-z')
                        _sh_ts=0
                        [ -f "/tmp/wgopilot_syshealth_alert_disk_${_sh_key}.ts" ] && read -r _sh_ts < "/tmp/wgopilot_syshealth_alert_disk_${_sh_key}.ts" 2>/dev/null
                        _sh_ts=$(echo "$_sh_ts" | tr -dc '0-9')
                        if [ $((now_epoch - ${_sh_ts:-0})) -ge 21600 ]; then
                            echo "$now_epoch" > "/tmp/wgopilot_syshealth_alert_disk_${_sh_key}.ts" 2>/dev/null
                            log_autopilot_event "SYSTEM_HEALTH" "Storage Warning: ${_sh_mnt} (${_sh_pct}%)" "Router mount ${_sh_mnt} is ${_sh_pct}% full. Clear old logs or backups to prevent write failures." "$AUTOPILOT_LOG"
                        fi
                    fi
                fi
            done
        fi

        # 4. Scheduled Automated Key Rotation (weekly / monthly — respects Active Stream Guard)
        local key_rot_sched="${KEY_ROTATE_SCHEDULE:-off}"
        local key_rot_sec=0
        case "$key_rot_sched" in
            weekly)  key_rot_sec=604800 ;;
            monthly) key_rot_sec=2592000 ;;
        esac
        if [ "$key_rot_sec" -gt 0 ] && [ -f "${HELPERS_DIR}/key_manager.sh" ]; then
            local key_at="${KEY_CREATED_AT:-0}"
            case "$key_at" in ''|*[!0-9]*) key_at=$(printf '%s' "$key_at" | tr -dc '0-9') ;; esac
            key_at=${key_at:-0}
            local key_staged_at="${KEY_STAGED_AT:-0}"
            case "$key_staged_at" in ''|*[!0-9]*) key_staged_at=$(printf '%s' "$key_staged_at" | tr -dc '0-9') ;; esac
            key_staged_at=${key_staged_at:-0}
            if [ "$key_at" -eq 0 ]; then
                set_config_value "KEY_CREATED_AT" "$now_epoch"
            elif [ $((now_epoch - key_at)) -ge "$key_rot_sec" ] && [ "$key_staged_at" -lt "$key_at" ]; then
                if ! is_traffic_active; then
                    ("${HELPERS_DIR}/key_manager.sh" --auto-rotate --silent &) >/dev/null 2>&1
                fi
            fi
        fi

        # Check Warm Standby health & server load (skip non-essential background refresh when OpenVPN is active or METERED_WAN_SAVER=1)
        if [ "$skip_wg_health_checks" -eq 0 ] && [ -f "$STANDBY_HELPER" ] && [ "$metered_saver" != "1" ]; then
            local sb_conf="/tmp/wgopilot_standby.conf"
            local sb_host=""
            local sb_prov=""
            if [ -f "$sb_conf" ]; then
                sb_host=$(grep '^STANDBY_HOST=' "$sb_conf" 2>/dev/null | cut -d'=' -f2-)
                sb_prov=$(grep '^STANDBY_PROVIDER=' "$sb_conf" 2>/dev/null | cut -d'=' -f2-)
            fi
            local curr_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
            local is_pinned="${STANDBY_PINNED:-0}"

            if [ "$is_pinned" = "1" ]; then
                [ -z "$sb_host" ] && ("$STANDBY_HELPER" --refresh &) >/dev/null 2>&1
                [ "$silent" != "--silent" ] && echo "📌 Pinned Warm Standby ready: ${sb_host:-Pinned}"
            elif [ -z "$sb_host" ] || [ "$sb_host" = "$curr_ep" ] || { [ -n "$sb_prov" ] && [ "$sb_prov" != "${PROVIDER:-nordvpn}" ]; }; then
                if [ -n "$sb_prov" ] && [ "$sb_prov" != "${PROVIDER:-nordvpn}" ]; then
                    syslog_wgopilot "warn" "STANDBY_PURGE" "Purging cross-provider standby peer (${sb_host} from ${sb_prov}; active=${PROVIDER:-nordvpn})"
                    debug_trace "STANDBY_CROSS_PROVIDER_PURGE: sb_host=${sb_host} sb_prov=${sb_prov} active_prov=${PROVIDER:-nordvpn}"
                fi
                [ "$silent" != "--silent" ] && echo "🔄 Warm Standby unprovisioned or stale. Provisioning new standby peer..."
                ("$STANDBY_HELPER" --refresh &) >/dev/null 2>&1
            elif [ $load_check_due -eq 1 ]; then
                local threshold="${LOAD_THRESHOLD:-80}"
                case "$threshold" in ''|*[!0-9]*) threshold=80 ;; esac
                if [ "$threshold" -le 0 ]; then
                    [ "$silent" != "--silent" ] && echo "✓ Warm Standby peer ready: ${sb_host} (Load check disabled)."
                else
                    local sb_load=$("$PROVIDER_SCRIPT" get_server_load "$sb_host" 2>/dev/null)
                    if [ -n "$sb_load" ] && echo "$sb_load" | grep -qE '^[0-9]+$' && [ "$sb_load" -ge "$threshold" ]; then
                        [ "$silent" != "--silent" ] && echo "⚠️ Warm Standby server load is high (${sb_load}% >= ${threshold}%). Refreshing standby peer..."
                        ("$STANDBY_HELPER" --refresh &) >/dev/null 2>&1
                    else
                        [ "$silent" != "--silent" ] && echo "✓ Warm Standby peer ready: ${sb_host} (Load: ${sb_load:-0}%)."
                    fi
                fi
            fi
        fi

        return 0
    fi

    # Acquire operation lock before failover so CLI/Web/Hotplug cannot collide
    local _ap_own_lock=0
    if is_wgopilot_locked; then
        [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Deferring failover."
        return 0
    fi
    if acquire_wgopilot_lock; then
        _ap_own_lock=1
        _ap_arm_lock_traps
    else
        [ "$silent" != "--silent" ] && echo "⏩ Another WGOPilot™ operation is in progress. Deferring failover."
        return 0
    fi
    local _failover_start=$(date +%s 2>/dev/null || echo 0)
    local _failover_timed_out=0

    [ "$silent" != "--silent" ] && echo "🚨 Triggering Failover: ${reason}... Initiating recovery..."
    [ -f "$LED_HELPER" ] && "$LED_HELPER" --set failover >/dev/null 2>&1

    "$BACKUP_HELPER" --auto-backup 2>/dev/null

    # 0. Same-City Provider Pool Refresh (Option B): when on a Provider Pool, try 1 fresh backend IP
    # in the user's chosen city (~2-3s) before jumping to a different Warm Standby city.
    if is_provider_automated && [ "$(get_gate_select_mode)" = "pool" ] && [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
        local _sp_city
        _sp_city=$(get_active_session_var "ACTIVE_CITY" "")
        [ -z "$_sp_city" ] && _sp_city=$(get_active_session_var "ACTIVE_TARGET" "")
        if [ -n "$_sp_city" ]; then
            refresh_wgopilot_lock 2>/dev/null || true
            local _sp_out _sp_t="" _sp_ep="" _sp_pk="" _sp_host="" _sp_c=""
            _sp_out=$(WGOPILOT_TUNNEL_STALLED=1 WGOPILOT_FORCE_POOL=1 PROVIDER="${PROVIDER:-nordvpn}" run_with_timeout 8 sh "${HELPERS_DIR}/lookup_city.sh" "$_sp_city" 2>/dev/null)
            while IFS= read -r _spl || [ -n "$_spl" ]; do
                case "$_spl" in
                    TYPE=*)     _sp_t="${_spl#*=}" ;;
                    ENDPOINT=*) _sp_ep="${_spl#*=}" ;;
                    PUBKEY=*)   _sp_pk="${_spl#*=}" ;;
                    HOSTNAME=*) _sp_host="${_spl#*=}" ;;
                    CITY=*)     _sp_c="${_spl#*=}" ;;
                esac
            done <<EOF
$_sp_out
EOF
            if [ "$_sp_t" = "RESOLVED" ] && [ -n "$_sp_ep" ] && [ -n "$_sp_pk" ]; then
                local _sp_ip _sp_port _cur_sp_ip
                _sp_ip=$(parse_endpoint_host "$_sp_ep")
                _sp_port=$(parse_endpoint_port "$_sp_ep")
                _cur_sp_ip=$(uci -q get "network.${INTERFACE}.endpoint_host" 2>/dev/null)
                if [ -n "$_sp_ip" ] && [ "$_sp_ip" != "$_cur_sp_ip" ]; then
                    if apply_endpoint_config "$_sp_ip" "${_sp_port:-51820}" "$_sp_pk" "${_sp_host:-$_sp_ip}" "" "" "" "" "" "${_sp_host:-$_sp_ip}" "${_sp_c:-$_sp_city}" "${PROVIDER:-nordvpn}" >/dev/null 2>&1; then
                        log_autopilot_event "POOL_REFRESH" "${_sp_host:-$_sp_ip}" "Same-city pool refreshed to fresh IP (${_sp_ip}) after: ${reason}" "$AUTOPILOT_LOG"
                        [ "$silent" != "--silent" ] && echo "🔄 Stayed in ${_sp_city} via fresh pool IP: ${_sp_ip}"
                        [ -f "$LED_HELPER" ] && "$LED_HELPER" --set connected >/dev/null 2>&1
                        if [ "$_ap_own_lock" = "1" ]; then
                            release_wgopilot_lock
                            _ap_own_lock=0
                            _ap_restore_traps
                        fi
                        return 0
                    fi
                fi
            fi
        fi
    fi

    # 1. First Attempt: Instant Warm Standby Peer Swap (< 1s recovery)
    if [ -f "$STANDBY_HELPER" ]; then
        refresh_wgopilot_lock 2>/dev/null || true
        if WGOPILOT_SWAP_CALLER=autopilot "$STANDBY_HELPER" --swap --from-autopilot >/dev/null 2>&1; then
            local sb_target=""
            if ! is_provider_automated; then
                sb_target=$(get_active_session_var "ACTIVE_PROFILE")
                sb_target=$(basename "${sb_target:-Standby}" .conf)
            else
                sb_target=$(get_active_session_var "ACTIVE_HOSTNAME")
                [ -z "$sb_target" ] && sb_target=$(uci -q get network.${INTERFACE}.endpoint_host)
            fi
            log_autopilot_event "STANDBY_SWAP" "$sb_target" "$reason" "$AUTOPILOT_LOG"
            if [ "$had_prior_fail" -eq 1 ]; then
                log_autopilot_event "HEALED" "$sb_target" "Standby (${sb_target}) connected and restored VPN tunnel after outage" "$AUTOPILOT_LOG"
            fi
            type run_wgopilot_hook >/dev/null 2>&1 && run_wgopilot_hook "failover" "$INTERFACE" "$sb_target" "$reason"
            [ "$silent" != "--silent" ] && echo "⚡ SUCCESS! Instant failover completed in < 1s via Warm Standby: $sb_target"
            local pf_h="${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}"
            if [ -f "$pf_h" ] && [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ]; then
                ("$pf_h" --refresh &) >/dev/null 2>&1
            fi
            [ -f "$LED_HELPER" ] && "$LED_HELPER" --set connected >/dev/null 2>&1
            if [ "$_ap_own_lock" = "1" ]; then
                release_wgopilot_lock
                _ap_own_lock=0
                _ap_restore_traps
            fi
            return 0
        fi
    fi

    if ! is_provider_automated; then
        case "$reason" in
            "Scheduled Privacy IP Rotation"*|"High Server Load"*) ;;
            *)
                if [ "$(get_config_value "OVPN_STEALTH_FALLBACK" "0")" = "1" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                    refresh_wgopilot_lock 2>/dev/null || true
                    if WGOPILOT_STEALTH_FALLBACK=1 sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "openvpn_tcp" >/dev/null 2>&1; then
                        log_autopilot_event "STEALTH_FALLBACK" "OpenVPN-TCP-443" "WireGuard unreachable (${reason}); switched to Stealth OpenVPN TCP :443" "$AUTOPILOT_LOG"
                        if [ "$had_prior_fail" -eq 1 ]; then
                            log_autopilot_event "HEALED" "OpenVPN-TCP-443" "Stealth TCP :443 Fallback restored VPN tunnel after outage" "$AUTOPILOT_LOG"
                        fi
                        if [ "$_ap_own_lock" = "1" ]; then
                            release_wgopilot_lock
                            _ap_own_lock=0
                            _ap_restore_traps
                        fi
                        return 0
                    fi
                fi
                ;;
        esac
        local prim_raw=$(get_active_session_var "ACTIVE_PROFILE")
        local prim_disp=$(basename "${prim_raw:-Primary}" .conf)
        [ -n "$prim_disp" ] && prim_disp="${prim_disp}.conf"
        local sb_prof_raw=$(get_config_value "STANDBY_PROFILE" "")
        local sb_file_raw=$(get_config_value "STANDBY_CONF_FILE" "")
        local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
        local pool_cnt=0
        [ -d "$pool_dir" ] && pool_cnt=$(find "$pool_dir" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | wc -l | tr -d ' ')
        local sb_disp=""
        if [ -n "$sb_prof_raw" ] && [ -n "$sb_file_raw" ] && [ -f "$sb_file_raw" ]; then
            sb_disp="${sb_prof_raw%.conf}.conf"
            [ "${pool_cnt:-0}" -gt 0 ] && sb_disp="${sb_disp} + Pool(${pool_cnt})"
        elif [ "${pool_cnt:-0}" -gt 0 ]; then
            sb_disp="Standby Pool (${pool_cnt} configs)"
        fi
        if [ -n "$sb_disp" ]; then
            log_autopilot_event "FAILOVER_FAIL" "${prim_disp} + ${sb_disp}" "Both Primary (${prim_disp}) and Standby (${sb_disp}) profiles are unreachable — Primary restored; Autopilot will continue retrying automatically every cycle" "$AUTOPILOT_LOG"
            [ "$silent" != "--silent" ] && echo "⚠️ Both Primary (${prim_disp}) and Standby (${sb_disp}) .conf profiles are unreachable. Primary restored; Autopilot will continue retrying automatically."
        else
            log_autopilot_event "FAILOVER_FAIL" "${prim_disp}" "Primary profile (${prim_disp}) is unreachable and no Standby .conf is armed — Autopilot will continue retrying Primary automatically every cycle" "$AUTOPILOT_LOG"
            [ "$silent" != "--silent" ] && echo "⚠️ Primary (${prim_disp}) is unreachable and no Standby .conf is configured. Autopilot will continue retrying automatically."
        fi
        if [ "$_ap_own_lock" = "1" ]; then
            release_wgopilot_lock
            _ap_own_lock=0
            _ap_restore_traps
        fi
        return 1
    fi

    # 2. Safety Net Fallback: If user-pinned standby (or auto standby) was unreachable, query live provider API
    if [ "${STANDBY_PINNED:-0}" = "1" ]; then
        local _pin_lbl="${STANDBY_PIN_TARGET:-Pinned Standby}"
        log_autopilot_event "INFO" "$_pin_lbl" "Pinned standby (${_pin_lbl}) was unreachable; engaging live provider safety-net fallback" "$AUTOPILOT_LOG"
        [ "$silent" != "--silent" ] && echo "⚠️ Pinned standby (${_pin_lbl}) unreachable. Engaging live provider safety-net fallback..."
    fi
    local curr_ep=$(uci -q get network.${INTERFACE}.endpoint_host 2>/dev/null)
    local curr_act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local _act_dom=$(resolve_active_endpoint_domain)
    local eff_city=$(get_active_session_var "ACTIVE_CITY")
    [ -z "$eff_city" ] && eff_city="${CITY:-}"
    local eff_cc=$(get_active_session_var "ACTIVE_COUNTRY_CODE")
    [ -z "$eff_cc" ] && eff_cc="${COUNTRY_CODE:-}"
    if [ -z "$eff_cc" ] && [ -n "$_act_dom" ]; then
        eff_cc=$(printf '%s' "$_act_dom" | awk -F'.' '{if (NF >= 4) print $(NF-3); else if (NF >= 3) print $(NF-2)}')
    fi
    if [ -z "$eff_city" ] && case "$_act_dom" in *.[a-z][a-z].wg.nordhold.net) true ;; *) false ;; esac; then
        eff_city="${_act_dom%%.*}"
    fi
    case "$eff_city" in
        *:*)
            [ -z "$eff_cc" ] && eff_cc="${eff_city#*:}"
            eff_city="${eff_city%%:*}"
            ;;
    esac
    case "$eff_city" in *[A-Z]*|*[!a-z0-9_-]*) eff_city=$(printf '%s' "$eff_city" | tr 'A-Z' 'a-z' | tr -dc 'a-z0-9_-') ;; esac
    case "$eff_cc" in *[A-Z]*|*[!a-z]*) eff_cc=$(printf '%s' "$eff_cc" | tr 'A-Z' 'a-z' | tr -dc 'a-z') ;; esac

    local failover_ok=0
    local attempted_targets=""
    local def_port=$(get_provider_default_port "$PROVIDER_SCRIPT")
    local _gs_mode=$(get_gate_select_mode 2>/dev/null)
    local _pool_cap=0
    if [ "$_gs_mode" = "pool" ] && provider_supports_pools "${PROVIDER:-nordvpn}" && { [ -z "$SERVER_GROUP" ] || [ "$SERVER_GROUP" = "standard" ]; }; then
        _pool_cap=1
    fi

    _ap_try_cand_blocks() {
        local _blocks="$1"
        [ -z "$_blocks" ] && return 1
        local _old_ifs="$IFS"
        IFS='
'
        for cb in $_blocks; do
            [ -z "$cb" ] && continue
            refresh_wgopilot_lock 2>/dev/null || true
            if [ "${_failover_start:-0}" -gt 0 ] 2>/dev/null && [ $(( $(date +%s 2>/dev/null || echo 0) - _failover_start )) -ge 150 ] 2>/dev/null; then
                _failover_timed_out=1
                IFS="$_old_ifs"
                return 1
            fi
            local new_host new_ip new_pubkey new_port cb_city cb_cc _cb_rest
            IFS='|' read -r new_host new_ip new_pubkey new_port cb_city cb_cc _cb_rest <<EOF
$cb
EOF
            [ -z "$new_port" ] && new_port="${def_port:-51820}"
            local final_target="${new_ip:-$new_host}"
            case "$new_host" in
                *.wg.nordhold.net|*.prod.surfshark.com|*.privacy.network)
                    final_target="$new_host"
                    ;;
            esac

            [ -z "$final_target" ] || [ -z "$new_pubkey" ] && continue
            [ -n "$curr_ep" ] && { [ "$new_ip" = "$curr_ep" ] || [ "$final_target" = "$curr_ep" ] || [ "$new_host" = "$curr_ep" ]; } && continue
            [ -n "$curr_act_host" ] && [ "$new_host" = "$curr_act_host" ] && continue
            case "$attempted_targets" in *"|${final_target}|"*) continue ;; esac
            attempted_targets="${attempted_targets}|${final_target}|"

            local _eff_cb_city="$cb_city"
            if [ -n "$_eff_cb_city" ] && [ -n "$cb_cc" ] && ! echo "$_eff_cb_city" | grep -q ':'; then
                _eff_cb_city="${_eff_cb_city}:${cb_cc}"
            fi
            [ -z "$_eff_cb_city" ] && [ -n "$eff_city" ] && _eff_cb_city="${eff_city}${eff_cc:+:${eff_cc}}"

            [ "$silent" != "--silent" ] && echo "⏳ Attempting failover to ${new_host:-$final_target} (${new_ip:-$final_target})..."
            if apply_endpoint_config "$final_target" "$new_port" "$new_pubkey" "${new_host:-$final_target}" "" "" "" "" "" "${new_host:-$final_target}" "${_eff_cb_city}" "${PROVIDER:-nordvpn}"; then
                failover_ok=1
                log_autopilot_event "FAILOVER_GATE" "${new_host:-$final_target}" "$reason" "$AUTOPILOT_LOG"
                if [ "$had_prior_fail" -eq 1 ]; then
                    log_autopilot_event "HEALED" "${new_host:-$final_target}" "Backup server (${new_host:-$final_target}) connected and restored VPN tunnel after outage" "$AUTOPILOT_LOG"
                fi
                type run_wgopilot_hook >/dev/null 2>&1 && run_wgopilot_hook "failover" "$INTERFACE" "${new_host:-$final_target}" "$reason"
                [ "$silent" != "--silent" ] && echo "🎉 SUCCESS! Re-routed to healthy server: ${new_host:-$final_target} (${new_ip:-$final_target})"
                local pf_h="${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}"
                if [ -f "$pf_h" ] && [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ]; then
                    ("$pf_h" --refresh &) >/dev/null 2>&1
                fi
                IFS="$_old_ifs"
                return 0
            else
                had_prior_fail=1
                log_autopilot_event "FAILOVER_FAIL" "${new_host:-$final_target}" "Handshake Timeout — Primary restored; Autopilot will continue retrying automatically every cycle" "$AUTOPILOT_LOG"
            fi
        done
        IFS="$_old_ifs"
        return 1
    }

    # Extract key=value pairs from lookup_city/provider output in 1 POSIX pass (0 forks)
    _ap_extract_pool_block() {
        local _p_out="$1" _fb_city="$2" _fb_cc="$3"
        [ -z "$_p_out" ] && return 1
        local _ph="" _pi="" _pp="" _pk="" _pc="" _pcc="" _pep="" _pl
        while IFS= read -r _pl || [ -n "$_pl" ]; do
            case "$_pl" in
                HOSTNAME=*)     [ -z "$_ph" ] && _ph="${_pl#*=}" ;;
                IP=*)           [ -z "$_pi" ] && _pi="${_pl#*=}" ;;
                PORT=*)         [ -z "$_pp" ] && _pp="${_pl#*=}" ;;
                PUBKEY=*)       [ -z "$_pk" ] && _pk="${_pl#*=}" ;;
                CITY=*)         [ -z "$_pc" ] && _pc="${_pl#*=}" ;;
                COUNTRY_CODE=*) [ -z "$_pcc" ] && _pcc="${_pl#*=}" ;;
                ENDPOINT=*)     [ -z "$_pep" ] && _pep="${_pl#*=}" ;;
            esac
        done <<EOF
$_p_out
EOF
        if [ -z "$_pi" ] && [ -n "$_pep" ]; then
            _pi=$(parse_endpoint_host "$_pep")
            [ -z "$_pp" ] && _pp=$(parse_endpoint_port "$_pep")
        fi
        [ -n "$_ph" ] && [ -n "$_pk" ] && printf '%s|%s|%s|%s|%s|%s\n' "$_ph" "${_pi:-$_ph}" "$_pk" "${_pp:-${def_port:-51820}}" "${_pc:-$_fb_city}" "${_pcc:-$_fb_cc}"
    }

    # Failover Order: (1) City Pool in active city -> (2) Regional City Pools -> (3) Global City Pools,
    # then if still unresolved, individual server stages 1-3 (city -> country -> global), then OVPN :443.
    # Pool-mode priority stages 1-3: try City Pools before ever falling back to individual servers
    if [ "$_pool_cap" -eq 1 ]; then
        local _p_stage=1
        while [ $_p_stage -le 3 ] && [ $failover_ok -eq 0 ] && [ "${_failover_timed_out:-0}" -eq 0 ]; do
            if [ "${_failover_start:-0}" -gt 0 ] 2>/dev/null && [ $(( $(date +%s 2>/dev/null || echo 0) - _failover_start )) -ge 150 ] 2>/dev/null; then
                _failover_timed_out=1
                break
            fi
            local _pool_blocks=""
            if [ $_p_stage -eq 1 ] && [ -n "$eff_city" ] && [ "$eff_city" != "custom" ] && [ "$eff_city" != "saved" ]; then
                [ "$silent" != "--silent" ] && echo "⏳ Querying City Pool gateway for ${eff_city}..."
                local _s1_out="" _s1_t="" _rl
                if [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
                    _s1_out=$(WGOPILOT_FORCE_POOL=1 sh "${HELPERS_DIR}/lookup_city.sh" "${eff_city}${eff_cc:+:${eff_cc}}" 2>/dev/null)
                    while IFS= read -r _rl || [ -n "$_rl" ]; do
                        case "$_rl" in TYPE=*) _s1_t="${_rl#*=}"; break ;; esac
                    done <<EOF
$_s1_out
EOF
                fi
                if [ "$_s1_t" != "RESOLVED" ]; then
                    _s1_out=$("$PROVIDER_SCRIPT" get_city_pool "$eff_cc" "$eff_city" "$eff_cc" 2>/dev/null)
                fi
                _pool_blocks=$(_ap_extract_pool_block "$_s1_out" "$eff_city" "$eff_cc")
            elif [ $_p_stage -eq 2 ] && [ -n "$eff_cc" ] && [ -f "${HELPERS_DIR}/lookup_city.sh" ]; then
                [ "$silent" != "--silent" ] && echo "⏳ Querying regional City Pool gateways (${eff_cc})..."
                local _cc_cities=$(sh "${HELPERS_DIR}/lookup_city.sh" "$eff_cc" 2>/dev/null | sed -n 's/^CITIES=//p')
                local _rc_cnt=0 _rc
                for _rc in $_cc_cities; do
                    [ -z "$_rc" ] || [ "$_rc" = "$eff_city" ] && continue
                    local _r_out _r_t="" _rl
                    _r_out=$(WGOPILOT_FORCE_POOL=1 sh "${HELPERS_DIR}/lookup_city.sh" "${_rc}:${eff_cc}" 2>/dev/null)
                    while IFS= read -r _rl || [ -n "$_rl" ]; do
                        case "$_rl" in TYPE=*) _r_t="${_rl#*=}"; break ;; esac
                    done <<EOF
$_r_out
EOF
                    if [ "$_r_t" = "RESOLVED" ]; then
                        local _rb=$(_ap_extract_pool_block "$_r_out" "$_rc" "$eff_cc")
                        [ -n "$_rb" ] && _pool_blocks="${_pool_blocks}${_pool_blocks:+
}${_rb}"
                        _rc_cnt=$((_rc_cnt + 1))
                        [ "$_rc_cnt" -ge 3 ] && break
                    fi
                done
            elif [ $_p_stage -eq 3 ]; then
                [ "$silent" != "--silent" ] && echo "⏳ Querying global City Pool gateways..."
                local _g_rec=$("$PROVIDER_SCRIPT" get_recommended "" "" 3 2>/dev/null)
                local _g_pairs=$(printf '%s\n' "$_g_rec" | awk '
                    /^CITY=/ { c=substr($0, 6) }
                    /^COUNTRY_CODE=/ { cc=substr($0, 14) }
                    /^---$/ { if (c != "" && cc != "") printf "%s|%s\n", c, cc; c=""; cc="" }
                ')
                local _gp
                for _gp in $_g_pairs; do
                    local _gc=$(printf '%s' "$_gp" | cut -d'|' -f1 | tr 'A-Z' 'a-z' | tr ' ' '-')
                    local _gcc=$(printf '%s' "$_gp" | cut -d'|' -f2 | tr 'A-Z' 'a-z')
                    local _g_out=$("$PROVIDER_SCRIPT" get_city_pool "$_gcc" "$_gc" "$_gcc" 2>/dev/null)
                    local _gb=$(_ap_extract_pool_block "$_g_out" "$_gc" "$_gcc")
                    [ -n "$_gb" ] && _pool_blocks="${_pool_blocks}${_pool_blocks:+
}${_gb}"
                done
            fi
            [ -n "$_pool_blocks" ] && _ap_try_cand_blocks "$_pool_blocks" && break
            _p_stage=$((_p_stage + 1))
        done
    fi

    local stage=1
    local rec_out=""

    while [ $stage -le 3 ] && [ $failover_ok -eq 0 ] && [ "${_failover_timed_out:-0}" -eq 0 ]; do
        if [ "${_failover_start:-0}" -gt 0 ] 2>/dev/null && [ $(( $(date +%s 2>/dev/null || echo 0) - _failover_start )) -ge 150 ] 2>/dev/null; then
            _failover_timed_out=1
            break
        fi
        rec_out=""
        if [ $stage -eq 1 ]; then
            if [ -n "$eff_city" ] && [ "$eff_city" != "custom" ] && [ "$eff_city" != "saved" ]; then
                [ "$silent" != "--silent" ] && echo "⏳ Querying provider API for same-city backup server (${eff_city})..."
                rec_out=$("$PROVIDER_SCRIPT" get_recommended "city_id" "$eff_city" 3 2>/dev/null)
                [ -z "$rec_out" ] && rec_out=$("$PROVIDER_SCRIPT" get_recommended "$eff_city" "" 3 2>/dev/null)
            fi
        elif [ $stage -eq 2 ]; then
            if [ -n "$eff_cc" ]; then
                [ "$silent" != "--silent" ] && echo "⏳ Querying provider API for same-country backup server (${eff_cc})..."
                rec_out=$("$PROVIDER_SCRIPT" get_recommended "country_id" "$eff_cc" 3 2>/dev/null)
                [ -z "$rec_out" ] && rec_out=$("$PROVIDER_SCRIPT" get_recommended "$eff_cc" "" 3 2>/dev/null)
            fi
        elif [ $stage -eq 3 ]; then
            [ "$silent" != "--silent" ] && echo "⏳ Querying provider API for global recommended backup server..."
            rec_out=$("$PROVIDER_SCRIPT" get_recommended "" "" 1 2>/dev/null)
        fi

        if [ -n "$rec_out" ]; then
            local cand_blocks=$(echo "$rec_out" | awk '
                /^HOSTNAME=/ { h=substr($0, 10) }
                /^IP=/ { ip=substr($0, 4) }
                /^PORT=/ { p=substr($0, 6) }
                /^PUBKEY=/ { pk=substr($0, 8) }
                /^CITY=/ { c=substr($0, 6) }
                /^COUNTRY_CODE=/ { cc=substr($0, 14) }
                /^---$/ || END {
                    if (h != "" || ip != "") {
                        printf "%s|%s|%s|%s|%s|%s\n", h, ip, pk, p, c, cc
                    }
                    h=""; ip=""; pk=""; p=""; c=""; cc=""
                }
            ')
            [ -n "$cand_blocks" ] && _ap_try_cand_blocks "$cand_blocks" && break
        fi
        stage=$((stage + 1))
    done

    if [ $failover_ok -eq 0 ]; then
        case "$reason" in
            "Scheduled Privacy IP Rotation"*|"High Server Load"*) ;;
            *)
                if [ "$(get_config_value "OVPN_STEALTH_FALLBACK" "0")" = "1" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                    refresh_wgopilot_lock 2>/dev/null || true
                    if WGOPILOT_STEALTH_FALLBACK=1 sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "openvpn_tcp" >/dev/null 2>&1; then
                        log_autopilot_event "STEALTH_FALLBACK" "OpenVPN-TCP-443" "WireGuard unreachable (${reason}); switched to Stealth OpenVPN TCP :443" "$AUTOPILOT_LOG"
                        if [ "$had_prior_fail" -eq 1 ]; then
                            log_autopilot_event "HEALED" "OpenVPN-TCP-443" "Stealth TCP :443 Fallback restored VPN tunnel after outage" "$AUTOPILOT_LOG"
                        fi
                        if [ "$_ap_own_lock" = "1" ]; then
                            release_wgopilot_lock
                            _ap_own_lock=0
                            _ap_restore_traps
                        fi
                        return 0
                    fi
                fi
                ;;
        esac
        if [ -n "$attempted_targets" ]; then
            if [ "$silent" != "--silent" ]; then
                diagnose_network_health
                local _ap_ep_port="${WG_ENDPOINT_PORT:-$(uci -q get "network.${INTERFACE:-wgopilot}.endpoint_port" 2>/dev/null)}"
                [ -z "$_ap_ep_port" ] && _ap_ep_port=$(get_config_value "WG_ENDPOINT_PORT" "" 2>/dev/null)
                [ -z "$_ap_ep_port" ] && _ap_ep_port="${def_port:-51820}"
                display_error_banner "Failover Failed: Handshake Timeout" \
                    "Backup server candidates did not complete a WireGuard handshake." \
                    "Verify your WireGuard private key is active using $(nav_hint keys) (Key Manager)." \
                    "Check if UDP port ${_ap_ep_port} is being throttled or blocked by your upstream ISP."
            fi
        else
            log_autopilot_event "FAILOVER_FAIL" "API" "Provider API Unreachable — Primary restored; Autopilot will continue retrying automatically every cycle" "$AUTOPILOT_LOG"
            if [ "$silent" != "--silent" ]; then
                local prov_disp=$(get_provider_display_name "$PROVIDER")
                diagnose_network_health
                display_error_banner "Failover Failed: Provider API Unreachable" \
                    "Autopilot could not query recommended backup servers from the ${prov_disp} API." \
                    "Check router WAN internet connectivity." \
                    "Verify DNS resolution using $(nav_hint diag) (Diagnostics)."
            fi
            [ -f "$LED_HELPER" ] && "$LED_HELPER" --set failover >/dev/null 2>&1
        fi
    fi
    if [ "$_ap_own_lock" = "1" ]; then
        release_wgopilot_lock
        _ap_own_lock=0
        _ap_restore_traps
    fi
}

view_flight_recorder_log() {
    dismiss_autopilot_advisory
    while true; do
        clear_screen
        hr
        echo " 📋  FLIGHT RECORDER (AUTOPILOT LOG) 📋  "
        hr
        if [ -f "$AUTOPILOT_LOG" ] && [ -s "$AUTOPILOT_LOG" ]; then
            tail -n 10 "$AUTOPILOT_LOG" | while IFS='|' read -r ep_t hum_t ev_c ev_t ev_r; do
                if [ -n "$ev_c" ] && [ -n "$ev_t" ]; then
                    local time_part="${hum_t#* }"
                    time_part="${time_part%% *}"
                    [ "$time_part" = "$hum_t" ] || [ -z "$time_part" ] && time_part="$hum_t"
                    local tag_icon="⚡"
                    case "$ev_c" in
                        STANDBY_SWAP) tag_icon="⚡ [STANDBY]" ;;
                        FAILOVER_GATE) tag_icon="🔄 [GATE]" ;;
                        FAILOVER_FAIL) tag_icon="🔴 [FAILED]" ;;
                        HEALED)        tag_icon="🟢 [HEALED]" ;;
                        *)             tag_icon="⚠️ [$ev_c]" ;;
                    esac
                    local t_disp="$ev_t"
                    while [ ${#t_disp} -gt 30 ]; do t_disp="${t_disp%?}"; done
                    echo " ${time_part} ${tag_icon}"
                    echo "   Target: ${t_disp}"
                    if [ -n "$ev_r" ]; then
                        wrap_banner_line "Reason: ${ev_r}" 37 "   " "     " | cut -c1-42
                    fi
                    hd
                else
                    local ep_disp="$ep_t"
                    while [ ${#ep_disp} -gt 42 ]; do ep_disp="${ep_disp%?}"; done
                    echo "$ep_disp"
                fi
            done
        else
            echo "✨ [CLEAN FLIGHT LOG]"
            echo "   No failover incidents recorded."
            echo "   Autopilot is standing by and healthy."
            hr
        fi
        echo "Options:"
        echo "  C) 🗑️  Clear Log Buffer"
        echo "  S) 💾 Save Log to File"
        echo "  R) 🔄 Refresh"
        echo "  W) ⚡ Warm Standby"
        echo "  H) 🛠️  Maintenance Hangar"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, C/S/R/W/H/J, 00, ?]: "
        local fr_choice=""
        if ! read_choice fr_choice; then return 0; fi
        fr_choice=$(echo "$fr_choice" | tr 'A-Z' 'a-z')
        case "$fr_choice" in
            \?|help)
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "autopilot"
                ;;
            w)
                launch_tool maint-standby
                [ $? -eq 99 ] && return 99
                ;;
            h)
                launch_tool maint-repair
                [ $? -eq 99 ] && return 99
                ;;
            j)
                related_tools_menu logs "Flight Recorder Log"
                [ $? -eq 99 ] && return 99
                ;;
            c)
                if is_interactive_tty && ! confirm_prompt "Clear Autopilot Flight Recorder log?" "n"; then
                    echo "⏩ Cancelled."
                    sleep 1
                else
                    > "$AUTOPILOT_LOG"
                    rm -f /tmp/autopilot_advisory.last 2>/dev/null
                    dismiss_autopilot_advisory
                    echo "✓ Flight recorder log cleared."
                    sleep 1
                fi
                ;;
            s)
                local out_path="/tmp/flight_recorder_$(date +%Y%m%d_%H%M%S).log"
                if [ -f "$AUTOPILOT_LOG" ]; then
                    local _out_tmp="${out_path}.tmp.$$"
                    if (
                        _old_u=$(umask)
                        umask 077
                        if [ -f "${HELPERS_DIR}/diagnostics.sh" ] && sh "${HELPERS_DIR}/diagnostics.sh" --redact-stdin < "$AUTOPILOT_LOG" > "$_out_tmp" 2>/dev/null && [ -s "$_out_tmp" ]; then
                            _rc=0
                        else
                            sed -e 's/[A-Za-z0-9+\/]\{42,43\}==\?/[REDACTED-WG-KEY]/g' \
                                -e 's/\(TOKEN\|PASS\|PASSWORD\|KEY\|SECRET\|WEBHOOK\)=.*/\1=[REDACTED]/g' \
                                "$AUTOPILOT_LOG" > "$_out_tmp"
                            _rc=$?
                        fi
                        umask "$_old_u"
                        exit "$_rc"
                    ) && [ -f "$_out_tmp" ]; then
                        chmod 600 "$_out_tmp" 2>/dev/null || true
                        mv -f "$_out_tmp" "$out_path"
                        chmod 600 "$out_path" 2>/dev/null || true
                        ls -1t /tmp/flight_recorder_*.log 2>/dev/null | tail -n +4 | xargs rm -f 2>/dev/null
                        echo "✓ Flight recorder saved (0600, redacted):"
                        printf '%s\n' "  ${out_path}" | fold -s -w 42
                    else
                        rm -f "$_out_tmp" 2>/dev/null
                        echo "❌ Failed to export flight recorder."
                    fi
                else
                    echo "No log records found to save."
                fi
                pause
                ;;
            r|"")
                continue
                ;;
            00)
                return 99
                ;;
            0|q)
                return 0
                ;;
            *)
                ;;
        esac
    done
}

toggle_autopilot_cron() {
    local _last_ap_sched=""
    while true; do
        clear_screen
        hr
        echo "    🤖  AUTOPILOT & FAILOVER SETUP 🤖     "
        hr

        local is_cron_active=0
        is_cron_job_active "autopilot.sh" && is_cron_active=1

        local cron_file="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
        local cron_line=""
        [ -f "$cron_file" ] && cron_line=$(grep "autopilot\.sh" "$cron_file" 2>/dev/null | grep -v '^#' | head -n1)
        local cron_sched=""
        if [ -n "$cron_line" ]; then
            local _c1 _c2 _c3 _c4 _c5 _c6
            IFS=' ' read -r _c1 _c2 _c3 _c4 _c5 _c6 <<EOF
$cron_line
EOF
            [ -n "$_c5" ] && cron_sched="${_c1} ${_c2} ${_c3} ${_c4} ${_c5}"
        fi
        [ -n "$cron_sched" ] && _last_ap_sched="$cron_sched"
        local eff_sched="${cron_sched:-${_last_ap_sched:-*/5 * * * *}}"
        local sched_lbl="Every 5m"
        case "$eff_sched" in
            "* * * * *") sched_lbl="Every 1m" ;;
            "*/"*|"0 * * * *")
                local _m="${eff_sched%% *}"
                if [ "$_m" = "0" ]; then
                    sched_lbl="Hourly"
                else
                    sched_lbl="Every ${_m#*/}m"
                fi
                ;;
            *) sched_lbl="$eff_sched" ;;
        esac

        if [ $is_cron_active -eq 1 ]; then
            echo "Cron Status : 🟢 ENABLED (${sched_lbl})"
        else
            echo "Cron Status : 🔴 DISABLED"
        fi

        local cur_loss=$(get_config_value "MAX_LOSS_PCT" "40" | tr -dc '0-9')
        local cur_rtt=$(get_config_value "MAX_RTT_MS" "450" | tr -dc '0-9')
        cur_loss=${cur_loss:-40}
        cur_rtt=${cur_rtt:-450}

        if is_provider_automated; then
            echo "Max Load %  : ${LOAD_THRESHOLD}% (0=Off)"
            echo "Loss / RTT  : ${cur_loss}% / ${cur_rtt}ms (0=Off)"
            local sb_host=""
            [ -f "/tmp/wgopilot_standby.conf" ] && sb_host=$(grep '^STANDBY_HOST=' /tmp/wgopilot_standby.conf 2>/dev/null | cut -d'=' -f2-)
            if [ -n "$sb_host" ]; then
                echo "Warm Standby: ⚡ ${sb_host}" | cut -c1-42
            else
                echo "Warm Standby: ⚪ Unprovisioned (Press S)"
            fi
        else
            local sb_p=$(get_config_value "STANDBY_PROFILE")
            if [ -n "$sb_p" ]; then
                echo "Standby Conf: ${sb_p}.conf ⚡ (Armed)"
            else
                echo "Standby Conf: ⚠️ None (Press S)"
            fi
            echo "Loss / RTT  : ${cur_loss}% / ${cur_rtt}ms (0=Off)"
            printf "Max Load %%  : \033[90mN/A (Static Config Mode)\033[0m\n"
        fi
        hr
        echo "  1) 🟢 Enable Autopilot Cron (${sched_lbl})"
        if is_provider_automated; then
            echo "  2) ⚙️  Configure Max Load Threshold"
        else
            printf "  2) \033[90m🔒 Configure Max Load (API Only)\033[0m\n"
        fi
        echo "  T) 📉 Loss% & Latency RTT Thresholds"
        echo "  3) 🔴 Disable Autopilot Cron"
        echo "  4) 📋 View Flight Recorder Log"
        echo "  5) 🔔 Notification Preferences"
        echo "  S) ⚡ Warm Standby"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-5, T/S/J, 00, ?]: "
        if ! read_choice W_CHOICE; then return 0; fi

        case "$W_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "autopilot"
                ;;
            1)
                set_cron_job "autopilot.sh" "${eff_sched} ${INSTALL_DIR}/helpers/autopilot.sh --silent"
                echo "🎉 Autopilot cron enabled (${sched_lbl})."
                pause
                ;;
            2)
                if ! is_provider_automated; then
                    show_static_mode_advisory "Live Server Load Threshold"
                    continue
                fi
                echo "Max Load % [0=off, 1-100, def 80]"
                printf "Max load %% [0-100, q/Enter cancel]: "
                if ! read_choice NEW_LOAD; then return 0; fi
                NEW_LOAD=$(echo "$NEW_LOAD" | awk '{print $1}')
                if [ -n "$NEW_LOAD" ] && [ "$NEW_LOAD" != "q" ] && [ "$NEW_LOAD" != "Q" ]; then
                    if echo "$NEW_LOAD" | grep -qE '^[0-9]+$' && [ "$NEW_LOAD" -ge 0 ] && [ "$NEW_LOAD" -le 100 ]; then
                        set_config_value "LOAD_THRESHOLD" "$NEW_LOAD"
                        LOAD_THRESHOLD="$NEW_LOAD"
                        if [ "$NEW_LOAD" = "0" ]; then
                            echo "✓ Load threshold disabled (0=off)."
                        else
                            echo "✓ Load threshold set to ${NEW_LOAD}%."
                        fi
                    else
                        display_error_banner "Invalid Load Percentage" \
                            "'$NEW_LOAD' is not a valid percentage between 0 and 100." \
                            "Enter an integer from 1 to 100 (e.g. 80 for 80%), or 0 to disable."
                    fi
                else
                    echo "⏩ Load threshold unchanged."
                fi
                pause
                ;;
            [tT])
                echo ""
                echo "Max Loss % [0=off, 10-90, def 40]"
                printf "Max Loss %% [curr %s, q cancel]: " "$cur_loss"
                if ! read_choice NEW_LOSS; then return 0; fi
                NEW_LOSS=$(echo "$NEW_LOSS" | awk '{print $1}')
                if [ -n "$NEW_LOSS" ] && [ "$NEW_LOSS" != "q" ] && [ "$NEW_LOSS" != "Q" ]; then
                    local l_out l_msg
                    l_out=$("${HELPERS_DIR}/settings_api.sh" --set MAX_LOSS_PCT "$NEW_LOSS" 2>/dev/null)
                    l_msg=$(printf '%s\n' "$l_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                    if printf '%s\n' "$l_out" | grep -q '"status":"ok"'; then
                        printf '%s\n' "✓ ${l_msg:-Max packet loss set to ${NEW_LOSS}%.}" | fold -s -w 42
                    else
                        printf '%s\n' "❌ ${l_msg:-Invalid percentage (0=off or 10-90).}" | fold -s -w 42
                    fi
                fi
                echo "Max RTT ms [0=off, 100-2000, def 450]"
                printf "Max RTT ms [curr %s, q cancel]: " "$cur_rtt"
                if ! read_choice NEW_RTT; then return 0; fi
                NEW_RTT=$(echo "$NEW_RTT" | awk '{print $1}')
                if [ -n "$NEW_RTT" ] && [ "$NEW_RTT" != "q" ] && [ "$NEW_RTT" != "Q" ]; then
                    local r_out r_msg
                    r_out=$("${HELPERS_DIR}/settings_api.sh" --set MAX_RTT_MS "$NEW_RTT" 2>/dev/null)
                    r_msg=$(printf '%s\n' "$r_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                    if printf '%s\n' "$r_out" | grep -q '"status":"ok"'; then
                        printf '%s\n' "✓ ${r_msg:-Max latency RTT set to ${NEW_RTT}ms.}" | fold -s -w 42
                    else
                        printf '%s\n' "❌ ${r_msg:-Invalid RTT ms (0=off or 100-2000).}" | fold -s -w 42
                    fi
                fi
                pause
                ;;
            3)
                remove_cron_job "autopilot.sh"
                local blk_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
                if [ -f "$blk_conf" ] && grep -q '# BEDTIME_AUTO' "$blk_conf" 2>/dev/null; then
                    _ap_strip_bedtime_auto "$blk_conf"
                    _restore_bedtime_saved_bypasses --fg
                elif [ -s "${PATH_BEDTIME_SAVED_BYPASS:-/etc/wgopilot/bedtime_saved_bypass}" ] || [ -s /tmp/wgopilot_bedtime_saved_bypass ]; then
                    _restore_bedtime_saved_bypasses --fg
                fi
                rm -f /tmp/wgopilot_bedtime.state 2>/dev/null
                echo "✓ Autopilot cron disabled."
                pause
                ;;
            4)
                view_flight_recorder_log
                [ $? -eq 99 ] && return 99
                ;;
            5)
                run_helper "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" "Notification Preferences"
                [ $? -eq 99 ] && return 99
                ;;
            [sS])
                launch_tool maint-standby
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu autopilot "Autopilot Watchdog"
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
    --view-log|view-log|--log|log)
        view_flight_recorder_log
        exit $?
        ;;
    --source-only)
        return 0 2>/dev/null || exit 0
        ;;
    --ddns-sync|ddns-sync)
        sync_ddns_endpoint ""
        exit $?
        ;;
    --ddns-sync-json)
        sync_ddns_endpoint "--json"
        exit $?
        ;;
    --dismiss-advisory)
        dismiss_autopilot_advisory
        printf '{"status":"ok","dismissed":true}\n'
        exit 0
        ;;
    --silent)
        check_and_failover "--silent"
        exit $?
        ;;
    --check|--probe)
        check_and_failover
        _ap_chk_rc=$?
        pause "Press Enter to return..."
        exit "$_ap_chk_rc"
        ;;
    *)
        toggle_autopilot_cron
        exit $?
        ;;
esac

