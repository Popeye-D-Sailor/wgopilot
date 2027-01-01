#!/bin/sh
# ==============================================================================
# WGOPilot™ Helper: Flight Wizards Hub (10 Guided Multi-Setting Workflows)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
INSTALL_DIR=$(cd "${HELPERS_DIR}/.." && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

QS_RECEIPT_FILE="${QS_RECEIPT_FILE:-/tmp/wgopilot_last_wizard_receipt}"
QS_ADDED_DOMAINS_FILE="${QS_ADDED_DOMAINS_FILE:-/tmp/wgopilot_last_wizard_added_domains}"

trap 'stty echo 2>/dev/null; unset -v QS_OV_PASS QS_OA_TARGET _ff_key 2>/dev/null' EXIT INT TERM HUP

qs_read_secret() {
    case "${1:-}" in
        ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    local _sr_v=""
    stty -echo 2>/dev/null
    if ! IFS= read -r _sr_v; then
        stty echo 2>/dev/null
        echo ""
        return 1
    fi
    stty echo 2>/dev/null
    echo ""
    local _cr="${_CR:-$(printf '\r')}"
    local _ws
    _ws=$(printf ' \t')
    _sr_v="${_sr_v%"$_cr"}"
    _sr_v="${_sr_v#"${_sr_v%%[!$_ws]*}"}"
    _sr_v="${_sr_v%"${_sr_v##*[!$_ws]}"}"
    eval "$1=\$_sr_v"
    return 0
}

qs_apply_setting_quiet() {
    local _k="$1" _v="$2" _out=""
    _out=$(sh "${HELPERS_DIR}/settings_api.sh" --set "$_k" "$_v" 2>/dev/null)
    if printf '%s' "$_out" | grep -q '"status":"ok"'; then
        return 0
    fi
    local _err
    _err=$(printf '%s' "$_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
    [ -n "$_err" ] && echo "❌ ${_k}: ${_err}" >&2
    return 1
}

qs_clean_val() {
    printf '%s' "$1" | tr -d '\r\n' | tr '|' '/'
}

qs_normalize_dh_routing() {
    case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -dc 'a-z_')" in
        full|full_tunnel|vpn) echo "full_tunnel" ;;
        *) echo "lan_only" ;;
    esac
}

qs_dh_routing_for_server() {
    case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -dc 'a-z_')" in
        full|full_tunnel|vpn) echo "full" ;;
        *) echo "lan_only" ;;
    esac
}

qs_normalize_id() {
    case "$1" in
        1|streaming-bypass|qs-streaming-bypass|streaming|banking) echo "qs-streaming-bypass" ;;
        2|self-healing|qs-self-healing|failover|autopilot) echo "qs-self-healing" ;;
        3|family-shield|qs-family-shield|family|adblock) echo "qs-family-shield" ;;
        4|dial-home|qs-dial-home|dialhome|travel-server) echo "qs-dial-home" ;;
        5|outage-alerts|qs-outage-alerts|alerts|ntfy) echo "qs-outage-alerts" ;;
        6|restricted-wifi|qs-restricted-wifi|hotel|campus) echo "qs-restricted-wifi" ;;
        7|ovpn-fallback|qs-ovpn-fallback|tcp443|ovpn) echo "qs-ovpn-fallback" ;;
        8|console-nat|qs-console-nat|gaming|nat|console) echo "qs-console-nat" ;;
        9|datacap-saver|qs-datacap-saver|datacap|metered) echo "qs-datacap-saver" ;;
        *) echo "" ;;
    esac
}

_QS_CACHE_FILE=""
_QS_CACHE_DATA=""
_QS_NCACHE_FILE=""
_QS_NCACHE_DATA=""

_qs_load_conf_cache() {
    local _cf="${1:-${CONF_FILE:-/etc/wgopilot.conf}}"
    local _nl='
' _cr="${_CR:-$(printf '\r')}" _line
    _QS_CACHE_FILE="$_cf"
    _QS_CACHE_DATA="$_nl"
    [ -f "$_cf" ] || return 0
    while IFS= read -r _line || [ -n "$_line" ]; do
        case "$_line" in
            ''|\#*) continue ;;
            *=*)
                _line="${_line%"$_cr"}"
                _QS_CACHE_DATA="${_QS_CACHE_DATA}${_line}${_nl}"
                ;;
        esac
    done < "$_cf"
}

_qs_load_notify_cache() {
    local _ncf="${1:-${PATH_NOTIFY_CONF:-}}"
    local _nl='
' _cr="${_CR:-$(printf '\r')}" _line
    _QS_NCACHE_FILE="$_ncf"
    _QS_NCACHE_DATA="$_nl"
    [ -n "$_ncf" ] && [ -f "$_ncf" ] || return 0
    while IFS= read -r _line || [ -n "$_line" ]; do
        case "$_line" in
            ''|\#*) continue ;;
            *=*)
                _line="${_line%"$_cr"}"
                _QS_NCACHE_DATA="${_QS_NCACHE_DATA}${_line}${_nl}"
                ;;
        esac
    done < "$_ncf"
}

_qs_cfg() {
    local _k="$1" _def="${2:-}" _cf="${3:-${CONF_FILE:-/etc/wgopilot.conf}}"
    local _buf=""
    if [ "$_cf" = "${_QS_CACHE_FILE:-}" ]; then
        _buf="$_QS_CACHE_DATA"
    elif [ -n "${_QS_NCACHE_FILE:-}" ] && [ "$_cf" = "$_QS_NCACHE_FILE" ]; then
        _buf="$_QS_NCACHE_DATA"
    else
        get_config_value "$_k" "$_def" "$_cf"
        return $?
    fi
    local _nl='
' _tail _val=""
    case "$_buf" in
        *"${_nl}${_k}="*)
            _tail="${_buf##*"${_nl}${_k}="}"
            _val="${_tail%%"$_nl"*}"
            ;;
    esac
    if [ -n "$_val" ]; then
        printf '%s\n' "$_val"
    else
        printf '%s\n' "$_def"
    fi
}

qs_check_readiness() {
    local _id="$1"
    load_config 2>/dev/null
    _qs_load_conf_cache
    case "$_id" in
        qs-dial-home)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            [ "$(_qs_cfg "SERVER_ENABLED" "0")" = "1" ] && _c1=1
            local _r_mode
            _r_mode=$(_qs_cfg "SERVER_ROUTING" "full")
            case "$_r_mode" in
                split|lan|lan_only|full|full_tunnel|vpn) _c2=1 ;;
            esac
            [ "$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")" = "1" ] && _c3=1
            if [ -s "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" ]; then
                _c4=1
            fi
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-self-healing)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            is_cron_job_active "autopilot.sh" && _c1=1
            local _rtt _loss
            _rtt=$(_qs_cfg "MAX_RTT_MS" "${DEFAULT_MAX_RTT_MS:-450}" | tr -dc '0-9')
            _loss=$(_qs_cfg "MAX_LOSS_PCT" "${DEFAULT_MAX_LOSS_PCT:-40}" | tr -dc '0-9')
            { [ "${_rtt:-0}" -gt 0 ] && [ "${_rtt:-0}" -le 350 ] && [ "${_loss:-0}" -gt 0 ] && [ "${_loss:-0}" -le 30 ]; } && _c2=1
            if is_provider_automated; then
                local _gs _sb_ip
                _gs=$(_qs_cfg "GATE_SELECT" "pool")
                _sb_ip=$(_qs_cfg "STANDBY_IP" "" "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}")
                { [ "$_gs" = "pool" ] || [ "$_gs" = "server" ] || [ -n "$_sb_ip" ]; } && _c3=1
            else
                local _p_cnt=0 _sb_f
                [ -d "${STANDBY_POOL_DIR:-/etc/wgopilot/wg_config/standby}" ] && \
                    _p_cnt=$(find "${STANDBY_POOL_DIR:-/etc/wgopilot/wg_config/standby}" -maxdepth 1 -type f -name "*.conf" 2>/dev/null | grep -c '\.conf$')
                _sb_f=$(_qs_cfg "STANDBY_BACKUP_CONF" "$(_qs_cfg "STANDBY_CONF_FILE" "")")
                { [ "${_p_cnt:-0}" -gt 0 ] || [ -n "$_sb_f" ]; } && _c3=1
            fi
            [ "$(_qs_cfg "ENDPOINT_WATCHDOG" "1")" = "1" ] && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-streaming-bypass)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
                local _d_cnt
                _d_cnt=$(grep -cvE '^[[:space:]]*(#|$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null | tr -dc '0-9')
                [ "${_d_cnt:-0}" -ge 3 ] && _c1=1
            fi
            [ "$(_qs_cfg "DNS_HIJACK" "0")" = "1" ] && _c2=1
            [ "$(_qs_cfg "BLOCK_DOT_DOH" "0")" = "1" ] && _c3=1
            local _v6
            _v6=$(_qs_cfg "IPV6_MODE" "block")
            { [ "$_v6" = "block" ] || [ "$_v6" = "tunnel" ]; } && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-family-shield)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            local _dsm
            _dsm=$(_qs_cfg "DNS_SHIELD_MODE" "off")
            if [ "$_dsm" = "family" ] || [ "$_dsm" = "ads" ] || [ "$_dsm" = "ads_malware" ]; then
                _c1=1
                _c2=1
            fi
            [ "$(_qs_cfg "DNS_HIJACK" "0")" = "1" ] && _c3=1
            [ "$(_qs_cfg "BLOCK_DOT_DOH" "0")" = "1" ] && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-outage-alerts)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            local _nf_en _nf_svc _nf_thr _nconf="${PATH_NOTIFY_CONF:-}"
            if [ -n "$_nconf" ] && [ -f "$_nconf" ]; then
                _qs_load_notify_cache "$_nconf"
                _nf_en=$(_qs_cfg "NOTIFY_ENABLED" "0" "$_nconf")
                _nf_svc=$(_qs_cfg "NOTIFY_SERVICE" "" "$_nconf")
                _nf_thr=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30" "$_nconf" | tr -dc '0-9')
            else
                _nf_en=$(_qs_cfg "NOTIFY_ENABLED" "0")
                _nf_svc=$(_qs_cfg "NOTIFY_SERVICE" "")
                _nf_thr=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30" | tr -dc '0-9')
            fi
            [ "$_nf_en" = "1" ] && _c1=1
            [ -n "$_nf_svc" ] && _c2=1
            [ "$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")" = "1" ] && _c3=1
            [ "${_nf_thr:-30}" -gt 0 ] && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-restricted-wifi)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            local _ep_p _mtu
            _ep_p=$(_qs_cfg "WG_ENDPOINT_PORT" "")
            { [ "$_ep_p" = "443" ] || [ "$_ep_p" = "53" ]; } && _c1=1
            _mtu=$(_qs_cfg "MTU" "1350" | tr -dc '0-9')
            [ "${_mtu:-1350}" -le 1380 ] && _c2=1
            [ "$(_qs_cfg "MTU_FIX" "1")" = "1" ] && _c3=1
            [ "$(_qs_cfg "DOH_BOOTSTRAP" "0")" = "1" ] && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-console-nat)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            [ "$(_qs_cfg "PORT_FORWARD_ENABLED" "0")" = "1" ] && _c1=1
            [ -n "$(_qs_cfg "PORT_FORWARD_TARGET_IP" "")" ] && _c2=1
            [ -n "$(_qs_cfg "PORT_FORWARD_TARGET_PORT" "")" ] && _c3=1
            { [ "$(_qs_cfg "PACKET_STEERING" "0")" = "1" ] || [ "$(_qs_cfg "WORKLOAD_PROFILE" "")" = "gaming" ]; } && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
        qs-ovpn-fallback)
            local _c1=0 _c2=0 _c3=0 _tot=0
            command -v openvpn >/dev/null 2>&1 && _c1=1
            [ "$(_qs_cfg "OVPN_STEALTH_FALLBACK" "0")" = "1" ] && _c2=1
            local _ov_cnt=0
            [ -d "${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}" ] && \
                _ov_cnt=$(find "${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}" -type f -name "*.ovpn" 2>/dev/null | grep -c '\.ovpn$')
            if [ "${_ov_cnt:-0}" -gt 0 ] || [ -f "/etc/wgopilot/vault/ovpn_${PROVIDER:-nordvpn}.enc" ] || \
               { type vault_has_secret >/dev/null 2>&1 && vault_has_secret "ovpn_${PROVIDER:-nordvpn}_user"; }; then
                _c3=1
            fi
            _tot=$((_c1 + _c2 + _c3))
            echo "${_tot}|3|${_c1}|${_c2}|${_c3}|0"
            ;;
        qs-datacap-saver)
            local _c1=0 _c2=0 _c3=0 _c4=0 _tot=0
            local _cap _day _warn
            _cap=$(_qs_cfg "DATA_CAP_GB" "0" | tr -dc '0-9')
            _day=$(_qs_cfg "BILLING_RESET_DAY" "1" | tr -dc '0-9')
            _warn=$(_qs_cfg "DATA_CAP_WARN_PCT" "80" | tr -dc '0-9')
            [ "${_cap:-0}" -gt 0 ] && _c1=1
            [ "${_day:-1}" -ge 1 ] && [ "${_day:-1}" -le 31 ] && _c2=1
            [ "$(_qs_cfg "METERED_WAN_SAVER" "0")" = "1" ] && _c3=1
            [ "${_warn:-80}" -gt 0 ] && _c4=1
            _tot=$((_c1 + _c2 + _c3 + _c4))
            echo "${_tot}|4|${_c1}|${_c2}|${_c3}|${_c4}"
            ;;
    esac
}

qs_badge_for() {
    local _r _d _t
    _r=$(qs_check_readiness "$1")
    _d="${_r%%|*}"
    _t="${_r#*|}"
    _t="${_t%%|*}"
    if [ "$_d" -eq "$_t" ]; then
        echo "[OK] ${_d}/${_t}"
    elif [ "$_d" -gt 0 ]; then
        echo "[..] ${_d}/${_t}"
    else
        echo "[--] 0/${_t}"
    fi
}

qs_title_for() {
    case "$1" in
        qs-dial-home)        echo "🏠 Connect Back Home" ;;
        qs-self-healing)     echo "✈️  Auto-Fix Drops & Speed" ;;
        qs-streaming-bypass) echo "📺 Streaming TVs & Banking" ;;
        qs-family-shield)    echo "🛡️  Block Ads & Malware" ;;
        qs-outage-alerts)    echo "🔔 Drop & Outage Alerts" ;;
        qs-restricted-wifi)  echo "🏨 Hotel & Public Wi-Fi" ;;
        qs-console-nat)      echo "🎮 Fix Console Strict NAT" ;;
        qs-ovpn-fallback)    echo "🛟 Bypass Blocked Wi-Fi" ;;
        qs-datacap-saver)    echo "📶 Cellular Data-Cap Saver" ;;
        *) echo "$1" ;;
    esac
}

qs_related_key_for() {
    case "$1" in
        qs-dial-home|qs-self-healing|qs-streaming-bypass|qs-family-shield|qs-outage-alerts|qs-restricted-wifi|qs-console-nat|qs-ovpn-fallback|qs-datacap-saver)
            echo "$1"
            ;;
        *) echo "quick-setup" ;;
    esac
}

qs_sb_packs_summary() {
    local _s=""
    [ "${QS_SB_PACK_STREAM:-1}" = "1" ] && _s="Strm"
    [ "${QS_SB_PACK_BANK:-1}" = "1" ] && _s="${_s:+${_s}+}Bank"
    [ "${QS_SB_PACK_CALLS:-1}" = "1" ] && _s="${_s:+${_s}+}Calls"
    echo "${_s:-None}"
}

qs_snapshot_before() {
    local _id="$1"
    load_config 2>/dev/null
    _qs_load_conf_cache
    _SNAP_DH_ROUT="" _SNAP_DH_PORT="" _SNAP_DH_EP="" _SNAP_DH_RG="" _SNAP_DH_SRV="" _SNAP_DH_PEER_EX="0"
    _SNAP_SH_GS="" _SNAP_SH_SBC="" _SNAP_SH_RTT="" _SNAP_SH_LOSS="" _SNAP_SH_HS="" _SNAP_SH_EPWD="" _SNAP_SH_CRON="" _SNAP_SH_AP=""
    _SNAP_SB_HJ="" _SNAP_SB_DOT="" _SNAP_SB_V6="" _SNAP_SB_CNT="0" _SNAP_SB_TMP="/tmp/wgopilot_sb_pre.$$"
    _SNAP_FS_MODE="" _SNAP_FS_HJ="" _SNAP_FS_DOT="" _SNAP_FS_SCHED=""
    _SNAP_OA_EN="" _SNAP_OA_SVC="" _SNAP_OA_TGT="" _SNAP_OA_TG_CHAT="" _SNAP_OA_THR="" _SNAP_OA_RG=""
    _SNAP_RW_PORT="" _SNAP_RW_MTU="" _SNAP_RW_MSS="" _SNAP_RW_DOH="" _SNAP_RW_AWG=""
    _SNAP_CN_IP="" _SNAP_CN_PORT="" _SNAP_CN_EN="" _SNAP_CN_PS="" _SNAP_CN_WP=""
    _SNAP_OV_FB="" _SNAP_OV_PROF=""
    _SNAP_DC_CAP="" _SNAP_DC_DAY="" _SNAP_DC_SAV="" _SNAP_DC_WRN=""

    case "$_id" in
        qs-dial-home)
            _SNAP_DH_ROUT=$(qs_normalize_dh_routing "$(_qs_cfg "SERVER_ROUTING" "full")")
            _SNAP_DH_PORT=$(_qs_cfg "SERVER_PORT" "51821")
            _SNAP_DH_EP=$(_qs_cfg "SERVER_ENDPOINT" "")
            [ -z "$_SNAP_DH_EP" ] && _SNAP_DH_EP="auto"
            _SNAP_DH_RG=$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")
            _SNAP_DH_SRV=$(_qs_cfg "SERVER_ENABLED" "0")
            local _cl="${QS_DH_CLIENT:-Phone-Travel}"
            if [ -n "$_cl" ] && grep -qi "^${_cl}|" "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" 2>/dev/null; then
                _SNAP_DH_PEER_EX="1"
            fi
            ;;
        qs-self-healing)
            _SNAP_SH_GS=$(_qs_cfg "GATE_SELECT" "pool")
            _SNAP_SH_SBC=$(_qs_cfg "STANDBY_BACKUP_CONF" "$(_qs_cfg "STANDBY_CONF_FILE" "")")
            [ -z "$_SNAP_SH_SBC" ] && _SNAP_SH_SBC="auto"
            _SNAP_SH_RTT=$(_qs_cfg "MAX_RTT_MS" "${DEFAULT_MAX_RTT_MS:-450}")
            _SNAP_SH_LOSS=$(_qs_cfg "MAX_LOSS_PCT" "${DEFAULT_MAX_LOSS_PCT:-40}")
            _SNAP_SH_HS=$(_qs_cfg "HANDSHAKE_TIMEOUT" "180")
            _SNAP_SH_EPWD=$(_qs_cfg "ENDPOINT_WATCHDOG" "1")
            _SNAP_SH_CRON=$(get_cron_job "autopilot.sh" 2>/dev/null)
            [ -z "$_SNAP_SH_CRON" ] && _SNAP_SH_CRON="off"
            _SNAP_SH_AP=$(_qs_cfg "AUTOPILOT_ENABLED" "0")
            ;;
        qs-streaming-bypass)
            _SNAP_SB_HJ=$(_qs_cfg "DNS_HIJACK" "0")
            _SNAP_SB_DOT=$(_qs_cfg "BLOCK_DOT_DOH" "0")
            _SNAP_SB_V6=$(_qs_cfg "IPV6_MODE" "block")
            : > "$_SNAP_SB_TMP"
            if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
                grep -vE '^[[:space:]]*(#|$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null | \
                    tr '[:upper:]' '[:lower:]' > "$_SNAP_SB_TMP"
                _SNAP_SB_CNT=$(wc -l < "$_SNAP_SB_TMP" 2>/dev/null | tr -dc '0-9')
                _SNAP_SB_CNT="${_SNAP_SB_CNT:-0}"
            fi
            ;;
        qs-family-shield)
            _SNAP_FS_MODE=$(_qs_cfg "DNS_SHIELD_MODE" "off")
            _SNAP_FS_HJ=$(_qs_cfg "DNS_HIJACK" "0")
            _SNAP_FS_DOT=$(_qs_cfg "BLOCK_DOT_DOH" "0")
            _SNAP_FS_SCHED=$(_qs_cfg "FLIGHT_SCHEDULE_MODE" "off")
            ;;
        qs-outage-alerts)
            local _nc="${PATH_NOTIFY_CONF:-}"
            if [ -n "$_nc" ] && [ -f "$_nc" ]; then
                _qs_load_notify_cache "$_nc"
                _SNAP_OA_EN=$(_qs_cfg "NOTIFY_ENABLED" "0" "$_nc")
                _SNAP_OA_SVC=$(_qs_cfg "NOTIFY_SERVICE" "ntfy" "$_nc")
                _SNAP_OA_THR=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30" "$_nc")
                _SNAP_OA_TG_CHAT=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "" "$_nc")
            else
                _SNAP_OA_EN=$(_qs_cfg "NOTIFY_ENABLED" "0")
                _SNAP_OA_SVC=$(_qs_cfg "NOTIFY_SERVICE" "ntfy")
                _SNAP_OA_THR=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30")
                _SNAP_OA_TG_CHAT=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "")
            fi
            case "$_SNAP_OA_SVC" in
                discord) _SNAP_OA_TGT="[vault]" ;;
                telegram) _SNAP_OA_TGT="${_SNAP_OA_TG_CHAT:-unset}" ;;
                generic) _SNAP_OA_TGT=$(_qs_cfg "NOTIFY_GENERIC_URL" "") ;;
                *) _SNAP_OA_TGT=$(_qs_cfg "NOTIFY_NTFY_TOPIC" "") ;;
            esac
            [ -z "$_SNAP_OA_TGT" ] && _SNAP_OA_TGT="unset"
            _SNAP_OA_RG=$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")
            ;;
        qs-restricted-wifi)
            _SNAP_RW_PORT=$(_qs_cfg "WG_ENDPOINT_PORT" "auto")
            [ -z "$_SNAP_RW_PORT" ] && _SNAP_RW_PORT="auto"
            _SNAP_RW_MTU=$(_qs_cfg "MTU" "1350")
            _SNAP_RW_MSS=$(_qs_cfg "MTU_FIX" "1")
            _SNAP_RW_DOH=$(_qs_cfg "DOH_BOOTSTRAP" "0")
            _SNAP_RW_AWG=$(_qs_cfg "AWG_PRESET" "off")
            ;;
        qs-console-nat)
            _SNAP_CN_IP=$(_qs_cfg "PORT_FORWARD_TARGET_IP" "unset")
            [ -z "$_SNAP_CN_IP" ] && _SNAP_CN_IP="unset"
            _SNAP_CN_PORT=$(_qs_cfg "PORT_FORWARD_TARGET_PORT" "unset")
            [ -z "$_SNAP_CN_PORT" ] && _SNAP_CN_PORT="unset"
            _SNAP_CN_EN=$(_qs_cfg "PORT_FORWARD_ENABLED" "0")
            _SNAP_CN_PS=$(_qs_cfg "PACKET_STEERING" "0")
            _SNAP_CN_WP=$(_qs_cfg "WORKLOAD_PROFILE" "standard")
            ;;
        qs-ovpn-fallback)
            _SNAP_OV_FB=$(_qs_cfg "OVPN_STEALTH_FALLBACK" "0")
            _SNAP_OV_PROF=$(_qs_cfg "OVPN_ACTIVE_PROFILE" "none")
            [ -z "$_SNAP_OV_PROF" ] && _SNAP_OV_PROF="none"
            ;;
        qs-datacap-saver)
            _SNAP_DC_CAP=$(_qs_cfg "DATA_CAP_GB" "0")
            _SNAP_DC_DAY=$(_qs_cfg "BILLING_RESET_DAY" "1")
            _SNAP_DC_SAV=$(_qs_cfg "METERED_WAN_SAVER" "0")
            _SNAP_DC_WRN=$(_qs_cfg "DATA_CAP_WARN_PCT" "80")
            ;;
    esac
}

qs_write_receipt_line() {
    local _k="$1" _l="$2" _o="$3" _n="$4"
    printf '%s|%s|%s|%s\n' \
        "$(qs_clean_val "$_k")" \
        "$(qs_clean_val "$_l")" \
        "$(qs_clean_val "$_o")" \
        "$(qs_clean_val "$_n")" >> "$QS_RECEIPT_FILE"
}

qs_write_receipt() {
    local _id="$1"
    load_config 2>/dev/null
    _qs_load_conf_cache
    : > "$QS_RECEIPT_FILE" 2>/dev/null || return 0
    chmod 600 "$QS_RECEIPT_FILE" 2>/dev/null || true

    case "$_id" in
        qs-dial-home)
            local _new_rt _new_pt _new_ep _new_rg _new_srv
            _new_rt=$(qs_normalize_dh_routing "$(_qs_cfg "SERVER_ROUTING" "full")")
            _new_pt=$(_qs_cfg "SERVER_PORT" "51821")
            _new_ep=$(_qs_cfg "SERVER_ENDPOINT" "")
            [ -z "$_new_ep" ] && _new_ep="auto"
            _new_rg=$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")
            _new_srv=$(_qs_cfg "SERVER_ENABLED" "0")
            qs_write_receipt_line "SERVER_ROUTING" "Client Routing" "$_SNAP_DH_ROUT" "$_new_rt"
            qs_write_receipt_line "SERVER_PORT" "Server UDP Port" "$_SNAP_DH_PORT" "$_new_pt"
            qs_write_receipt_line "SERVER_ENDPOINT" "DDNS / Endpoint" "$_SNAP_DH_EP" "$_new_ep"
            qs_write_receipt_line "REMOTE_GUARD_ENABLED" "5m WAN IP Guard" "$_SNAP_DH_RG" "$_new_rg"
            qs_write_receipt_line "SERVER_ENABLED" "Server Daemon" "$_SNAP_DH_SRV" "$_new_srv"
            if [ -n "${QS_DH_CLIENT:-}" ]; then
                local _old_peer="absent" _new_peer="absent"
                [ "$_SNAP_DH_PEER_EX" = "1" ] && _old_peer="present"
                grep -qi "^${QS_DH_CLIENT}|" "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" 2>/dev/null && _new_peer="present"
                qs_write_receipt_line "SERVER_CLIENT:${QS_DH_CLIENT}" "Peer ${QS_DH_CLIENT}" "$_old_peer" "$_new_peer"
            fi
            ;;
        qs-self-healing)
            if is_provider_automated; then
                qs_write_receipt_line "GATE_SELECT" "Gate Select" "$_SNAP_SH_GS" "$(_qs_cfg "GATE_SELECT" "pool")"
            else
                local _new_sbc
                _new_sbc=$(_qs_cfg "STANDBY_BACKUP_CONF" "$(_qs_cfg "STANDBY_CONF_FILE" "")")
                [ -z "$_new_sbc" ] && _new_sbc="auto"
                qs_write_receipt_line "STANDBY_BACKUP_CONF" "Backup .conf" "$_SNAP_SH_SBC" "$_new_sbc"
            fi
            qs_write_receipt_line "MAX_RTT_MS" "Max Ping (ms)" "$_SNAP_SH_RTT" "$(_qs_cfg "MAX_RTT_MS" "${DEFAULT_MAX_RTT_MS:-450}")"
            qs_write_receipt_line "MAX_LOSS_PCT" "Max Loss (%)" "$_SNAP_SH_LOSS" "$(_qs_cfg "MAX_LOSS_PCT" "${DEFAULT_MAX_LOSS_PCT:-40}")"
            qs_write_receipt_line "HANDSHAKE_TIMEOUT" "Handshake Limit" "$_SNAP_SH_HS" "$(_qs_cfg "HANDSHAKE_TIMEOUT" "180")"
            qs_write_receipt_line "ENDPOINT_WATCHDOG" "Endpoint Watchdog" "$_SNAP_SH_EPWD" "$(_qs_cfg "ENDPOINT_WATCHDOG" "1")"
            local _new_cr
            _new_cr=$(get_cron_job "autopilot.sh" 2>/dev/null)
            [ -z "$_new_cr" ] && _new_cr="off"
            qs_write_receipt_line "AUTOPILOT_CRON" "Autopilot Cron" "$_SNAP_SH_CRON" "$_new_cr"
            qs_write_receipt_line "AUTOPILOT_ENABLED" "Autopilot Daemon" "$_SNAP_SH_AP" "$(_qs_cfg "AUTOPILOT_ENABLED" "0")"
            ;;
        qs-streaming-bypass)
            qs_write_receipt_line "DNS_HIJACK" "Port 53 Hijack" "$_SNAP_SB_HJ" "$(_qs_cfg "DNS_HIJACK" "0")"
            qs_write_receipt_line "BLOCK_DOT_DOH" "DoT/DoH Shield" "$_SNAP_SB_DOT" "$(_qs_cfg "BLOCK_DOT_DOH" "0")"
            qs_write_receipt_line "IPV6_MODE" "IPv6 Policy" "$_SNAP_SB_V6" "$(_qs_cfg "IPV6_MODE" "block")"
            local _new_sb_cnt="0"
            : > "$QS_ADDED_DOMAINS_FILE" 2>/dev/null || true
            if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
                local _now_tmp="/tmp/wgopilot_sb_post.$$"
                grep -vE '^[[:space:]]*(#|$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null | \
                    tr '[:upper:]' '[:lower:]' > "$_now_tmp"
                _new_sb_cnt=$(wc -l < "$_now_tmp" 2>/dev/null | tr -dc '0-9')
                _new_sb_cnt="${_new_sb_cnt:-0}"
                if [ -s "$_SNAP_SB_TMP" ]; then
                    grep -Fxvf "$_SNAP_SB_TMP" "$_now_tmp" > "$QS_ADDED_DOMAINS_FILE" 2>/dev/null || true
                else
                    cp "$_now_tmp" "$QS_ADDED_DOMAINS_FILE" 2>/dev/null || true
                fi
                rm -f "$_now_tmp" 2>/dev/null
            fi
            rm -f "$_SNAP_SB_TMP" 2>/dev/null
            qs_write_receipt_line "BYPASS_DOMAINS" "Bypass Domains" "${_SNAP_SB_CNT} domains" "${_new_sb_cnt} domains"
            ;;
        qs-family-shield)
            qs_write_receipt_line "DNS_SHIELD_MODE" "Blocklist Mode" "$_SNAP_FS_MODE" "$(_qs_cfg "DNS_SHIELD_MODE" "off")"
            qs_write_receipt_line "DNS_HIJACK" "Port 53 Lock" "$_SNAP_FS_HJ" "$(_qs_cfg "DNS_HIJACK" "0")"
            qs_write_receipt_line "BLOCK_DOT_DOH" "Block DoT/DoH" "$_SNAP_FS_DOT" "$(_qs_cfg "BLOCK_DOT_DOH" "0")"
            qs_write_receipt_line "FLIGHT_SCHEDULE_MODE" "Daily Schedule" "$_SNAP_FS_SCHED" "$(_qs_cfg "FLIGHT_SCHEDULE_MODE" "off")"
            ;;
        qs-outage-alerts)
            local _nc="${PATH_NOTIFY_CONF:-}" _n_en _n_svc _n_thr _n_chat _n_tgt
            if [ -n "$_nc" ] && [ -f "$_nc" ]; then
                _qs_load_notify_cache "$_nc"
                _n_en=$(_qs_cfg "NOTIFY_ENABLED" "0" "$_nc")
                _n_svc=$(_qs_cfg "NOTIFY_SERVICE" "ntfy" "$_nc")
                _n_thr=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30" "$_nc")
                _n_chat=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "" "$_nc")
            else
                _n_en=$(_qs_cfg "NOTIFY_ENABLED" "0")
                _n_svc=$(_qs_cfg "NOTIFY_SERVICE" "ntfy")
                _n_thr=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "30")
                _n_chat=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "")
            fi
            case "$_n_svc" in
                discord) _n_tgt="[vault]" ;;
                telegram) _n_tgt="${_n_chat:-unset}" ;;
                generic) _n_tgt=$(_qs_cfg "NOTIFY_GENERIC_URL" "") ;;
                *) _n_tgt=$(_qs_cfg "NOTIFY_NTFY_TOPIC" "") ;;
            esac
            [ -z "$_n_tgt" ] && _n_tgt="unset"
            qs_write_receipt_line "NOTIFY_ENABLED" "Alerts Enabled" "$_SNAP_OA_EN" "$_n_en"
            qs_write_receipt_line "NOTIFY_SERVICE" "Push Service" "$_SNAP_OA_SVC" "$_n_svc"
            case "$_n_svc" in
                ntfy)     qs_write_receipt_line "NOTIFY_NTFY_TOPIC" "ntfy Topic" "$_SNAP_OA_TGT" "$_n_tgt" ;;
                generic)  qs_write_receipt_line "NOTIFY_GENERIC_URL" "Webhook URL" "$_SNAP_OA_TGT" "$_n_tgt" ;;
                telegram) qs_write_receipt_line "NOTIFY_TELEGRAM_CHAT_ID" "Telegram Chat" "$_SNAP_OA_TG_CHAT" "$_n_chat" ;;
                discord)  qs_write_receipt_line "NOTIFY_DISCORD_WEBHOOK" "Discord Hook" "$_SNAP_OA_TGT" "$_n_tgt" ;;
            esac
            qs_write_receipt_line "NOTIFY_THROTTLE_MINUTES" "Cooldown (min)" "$_SNAP_OA_THR" "$_n_thr"
            qs_write_receipt_line "REMOTE_GUARD_ENABLED" "5m WAN IP Alert" "$_SNAP_OA_RG" "$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")"
            ;;
        qs-restricted-wifi)
            local _n_ep _n_awg
            _n_ep=$(_qs_cfg "WG_ENDPOINT_PORT" "auto")
            [ -z "$_n_ep" ] && _n_ep="auto"
            _n_awg=$(_qs_cfg "AWG_PRESET" "off")
            qs_write_receipt_line "WG_ENDPOINT_PORT" "Endpoint Port" "$_SNAP_RW_PORT" "$_n_ep"
            qs_write_receipt_line "MTU" "Safe Tunnel MTU" "$_SNAP_RW_MTU" "$(_qs_cfg "MTU" "1350")"
            qs_write_receipt_line "MTU_FIX" "TCP MSS Clamp" "$_SNAP_RW_MSS" "$(_qs_cfg "MTU_FIX" "1")"
            qs_write_receipt_line "DOH_BOOTSTRAP" "DoH Bootstrap" "$_SNAP_RW_DOH" "$(_qs_cfg "DOH_BOOTSTRAP" "0")"
            qs_write_receipt_line "AWG_PRESET" "Anti-DPI AWG" "$_SNAP_RW_AWG" "$_n_awg"
            ;;
        qs-console-nat)
            local _n_ip _n_pt
            _n_ip=$(_qs_cfg "PORT_FORWARD_TARGET_IP" "unset")
            [ -z "$_n_ip" ] && _n_ip="unset"
            _n_pt=$(_qs_cfg "PORT_FORWARD_TARGET_PORT" "unset")
            [ -z "$_n_pt" ] && _n_pt="unset"
            qs_write_receipt_line "PORT_FORWARD_TARGET_IP" "Console LAN IP" "$_SNAP_CN_IP" "$_n_ip"
            qs_write_receipt_line "PORT_FORWARD_TARGET_PORT" "Target Port" "$_SNAP_CN_PORT" "$_n_pt"
            qs_write_receipt_line "PORT_FORWARD_ENABLED" "NAT-PMP Daemon" "$_SNAP_CN_EN" "$(_qs_cfg "PORT_FORWARD_ENABLED" "0")"
            qs_write_receipt_line "PACKET_STEERING" "Packet Steering" "$_SNAP_CN_PS" "$(_qs_cfg "PACKET_STEERING" "0")"
            qs_write_receipt_line "WORKLOAD_PROFILE" "CPU Profile" "$_SNAP_CN_WP" "$(_qs_cfg "WORKLOAD_PROFILE" "standard")"
            ;;
        qs-ovpn-fallback)
            local _n_op
            _n_op=$(_qs_cfg "OVPN_ACTIVE_PROFILE" "none")
            [ -z "$_n_op" ] && _n_op="none"
            qs_write_receipt_line "OVPN_STEALTH_FALLBACK" "TCP :443 Backup" "$_SNAP_OV_FB" "$(_qs_cfg "OVPN_STEALTH_FALLBACK" "0")"
            qs_write_receipt_line "OVPN_ACTIVE_PROFILE" "Active .ovpn" "$_SNAP_OV_PROF" "$_n_op"
            ;;
        qs-datacap-saver)
            qs_write_receipt_line "DATA_CAP_GB" "Monthly Cap GB" "$_SNAP_DC_CAP" "$(_qs_cfg "DATA_CAP_GB" "0")"
            qs_write_receipt_line "BILLING_RESET_DAY" "Reset Day" "$_SNAP_DC_DAY" "$(_qs_cfg "BILLING_RESET_DAY" "1")"
            qs_write_receipt_line "METERED_WAN_SAVER" "Low-Data Probes" "$_SNAP_DC_SAV" "$(_qs_cfg "METERED_WAN_SAVER" "0")"
            qs_write_receipt_line "DATA_CAP_WARN_PCT" "Quota Alert (%)" "$_SNAP_DC_WRN" "$(_qs_cfg "DATA_CAP_WARN_PCT" "80")"
            ;;
    esac
}

qs_rollback_row() {
    local _k="$1" _old="$2"
    case "$_k" in
        SERVER_ROUTING)
            set_config_value "SERVER_ROUTING" "$(qs_dh_routing_for_server "$_old")"
            ;;
        SERVER_PORT)
            set_config_value "SERVER_PORT" "$_old"
            ;;
        SERVER_ENDPOINT)
            [ "$_old" = "auto" ] && _old=""
            set_config_value "SERVER_ENDPOINT" "$_old"
            ;;
        REMOTE_GUARD_ENABLED)
            local _sp
            _sp=$(get_config_value "SERVER_PORT" "51821")
            sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --save-remote-guard "$_old" "443" "1" "auto" "$_sp" >/dev/null 2>&1
            ;;
        SERVER_ENABLED)
            if [ "$_old" = "0" ]; then
                sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --stop >/dev/null 2>&1
            else
                sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --start >/dev/null 2>&1
            fi
            ;;
        SERVER_CLIENT:*)
            local _cname="${_k#SERVER_CLIENT:}"
            if [ "$_old" = "absent" ] && [ -n "$_cname" ]; then
                sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --remove "$_cname" >/dev/null 2>&1
            fi
            ;;
        STANDBY_BACKUP_CONF)
            [ "$_old" = "auto" ] && _old=""
            set_config_value "STANDBY_BACKUP_CONF" "$_old"
            qs_apply_setting_quiet "STANDBY_CONF_FILE" "$_old"
            ;;
        AUTOPILOT_CRON)
            if [ "$_old" = "off" ] || [ -z "$_old" ]; then
                remove_cron_job "autopilot.sh"
            else
                set_cron_job "autopilot.sh" "$_old"
            fi
            ;;
        AUTOPILOT_ENABLED)
            sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot "$([ "$_old" = "1" ] && echo "on" || echo "off")" >/dev/null 2>&1
            ;;
        BYPASS_DOMAINS)
            if [ -s "$QS_ADDED_DOMAINS_FILE" ] && [ -f "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
                local _d_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
                { grep -Fxvf "$QS_ADDED_DOMAINS_FILE" "$_d_conf" 2>/dev/null || true; } > "${_d_conf}.tmp.$$" && mv -f "${_d_conf}.tmp.$$" "$_d_conf"
                sh "${DOMAIN_HELPER:-${HELPERS_DIR}/domain_bypass.sh}" --apply >/dev/null 2>&1
            fi
            ;;
        DNS_SHIELD_MODE)
            sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --dns-shield "$_old" >/dev/null 2>&1
            ;;
        FLIGHT_SCHEDULE_MODE)
            sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --schedule "$_old" 22 6 >/dev/null 2>&1
            ;;
        NOTIFY_ENABLED|NOTIFY_SERVICE|NOTIFY_THROTTLE_MINUTES|NOTIFY_NTFY_TOPIC|NOTIFY_GENERIC_URL|NOTIFY_TELEGRAM_CHAT_ID)
            [ "$_old" = "unset" ] && _old=""
            sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save "$_k" "$_old" >/dev/null 2>&1
            ;;
        NOTIFY_DISCORD_WEBHOOK)
            ;;
        PORT_FORWARD_TARGET_IP|PORT_FORWARD_TARGET_PORT)
            [ "$_old" = "unset" ] && _old=""
            set_config_value "$_k" "$_old"
            if [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ]; then
                sh "${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}" --refresh >/dev/null 2>&1
            fi
            ;;
        PORT_FORWARD_ENABLED)
            if [ "$_old" = "1" ]; then
                sh "${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}" --start >/dev/null 2>&1
            else
                sh "${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}" --stop >/dev/null 2>&1
            fi
            ;;
        WORKLOAD_PROFILE)
            if [ "$_old" = "standard" ] || [ -z "$_old" ]; then
                sh "${OPTIMIZER_HELPER:-${HELPERS_DIR}/optimizer.sh}" --reset >/dev/null 2>&1 || {
                    set_config_value "WORKLOAD_PROFILE" "standard"
                    set_config_value "FLIGHT_PRESET" "standard"
                    qs_apply_setting_quiet "MTU" "1350"
                }
            else
                sh "${OPTIMIZER_HELPER:-${HELPERS_DIR}/optimizer.sh}" --apply "$_old" >/dev/null 2>&1
            fi
            ;;
        OVPN_ACTIVE_PROFILE)
            [ "$_old" = "none" ] && _old=""
            set_config_value "OVPN_ACTIVE_PROFILE" "$_old"
            ;;
        *)
            qs_apply_setting_quiet "$_k" "$_old"
            ;;
    esac
}

qs_show_receipt_and_rollback() {
    if [ ! -s "$QS_RECEIPT_FILE" ]; then
        echo ""
        echo "ℹ️  No wizard receipt available yet."
        pause "Press Enter to return..."
        return 0
    fi

    while true; do
        clear_screen
        hr
        echo "      📋  CHANGE SUMMARY RECEIPT 📋       "
        hr
        local _cidx=0 _lno=0 _rk _rl _ro _rn
        local _oifs="$IFS"
        while IFS='|' read -r _rk _rl _ro _rn || [ -n "$_rk" ]; do
            [ -z "$_rk" ] && continue
            _lno=$((_lno + 1))
            if [ "$_ro" != "$_rn" ]; then
                _cidx=$((_cidx + 1))
                printf " [%d] %s\n" "$_cidx" "$(printf '%s' "$_rl" | cut -c1-35)"
                printf "     %s -> %s\n" "$(printf '%s' "$_ro" | cut -c1-14)" "$(printf '%s' "$_rn" | cut -c1-14)"
            else
                printf " [=] %-19s %s\n" "$(printf '%s' "$_rl" | cut -c1-19)" "$(printf '%s' "$_rn" | cut -c1-16)"
            fi
        done < "$QS_RECEIPT_FILE"
        IFS="$_oifs"

        hd
        if [ "$_cidx" -eq 0 ]; then
            echo " No settings changed (already configured)."
            hr
            pause "Press Enter to return..."
            return 0
        fi
        echo " Enter) Keep all changes & return"
        echo " A) ↩️  Rollback ALL changed settings"
        echo " 1,3) ↩️  Rollback selected row(s)"
        hr
        printf "Choice [Enter keep, A all, 1-%d]: " "$_cidx"
        local _ans=""
        if ! read_choice _ans; then return 0; fi
        case "$_ans" in
            ""|0|[qQ]|[kK])
                return 0
                ;;
            [aA]|all|ALL)
                local _sel_list="" _n=1
                while [ "$_n" -le "$_cidx" ]; do
                    _sel_list="${_sel_list} ${_n}"
                    _n=$((_n + 1))
                done
                _ans="$_sel_list"
                ;;
        esac

        local _tokens _tok _valid=0 _srv_sync=0 _reverted=0
        _tokens=$(printf '%s' "$_ans" | tr ',' ' ')
        for _tok in $_tokens; do
            case "$_tok" in
                *[!0-9]*|"") continue ;;
            esac
            if [ "$_tok" -ge 1 ] && [ "$_tok" -le "$_cidx" ]; then
                _valid=1
            fi
        done
        if [ "$_valid" -eq 0 ]; then
            echo "⚠️  Enter Enter, A, or row # (1-${_cidx})."
            sleep 1
            continue
        fi

        local _tmp_rec="/tmp/wgopilot_rec_upd.$$"
        : > "$_tmp_rec"
        local _cur_c=0
        while IFS='|' read -r _rk _rl _ro _rn || [ -n "$_rk" ]; do
            [ -z "$_rk" ] && continue
            local _do_rb=0
            if [ "$_ro" != "$_rn" ]; then
                _cur_c=$((_cur_c + 1))
                for _tok in $_tokens; do
                    if [ "$_tok" = "$_cur_c" ] 2>/dev/null; then
                        _do_rb=1
                        break
                    fi
                done
            fi
            if [ "$_do_rb" -eq 1 ]; then
                qs_rollback_row "$_rk" "$_ro"
                case "$_rk" in
                    SERVER_ROUTING|SERVER_PORT|SERVER_ENDPOINT) _srv_sync=1 ;;
                esac
                _reverted=$((_reverted + 1))
                printf '%s|%s|%s|%s\n' "$_rk" "$_rl" "$_ro" "$_ro" >> "$_tmp_rec"
            else
                printf '%s|%s|%s|%s\n' "$_rk" "$_rl" "$_ro" "$_rn" >> "$_tmp_rec"
            fi
        done < "$QS_RECEIPT_FILE"

        if [ "$_srv_sync" -eq 1 ]; then
            load_config 2>/dev/null
            local _sr _sd _se _sp
            _sr=$(qs_dh_routing_for_server "$(get_config_value "SERVER_ROUTING" "full")")
            _sd=$(get_dynamic_server_client_dns)
            _se=$(get_config_value "SERVER_ENDPOINT" "")
            _sp=$(get_config_value "SERVER_PORT" "51821")
            sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --set-config "$_sr" "$_sd" "25" "$_se" "$_sp" >/dev/null 2>&1
        fi

        local _rem_changed=0
        while IFS='|' read -r _rk _rl _ro _rn || [ -n "$_rk" ]; do
            [ -z "$_rk" ] && continue
            [ "$_ro" != "$_rn" ] && _rem_changed=$((_rem_changed + 1))
        done < "$_tmp_rec"

        if [ "$_rem_changed" -eq 0 ]; then
            rm -f "$_tmp_rec" "$QS_RECEIPT_FILE" "$QS_ADDED_DOMAINS_FILE" 2>/dev/null
            echo ""
            echo "✓ Rolled back ${_reverted} setting(s)."
            pause "Press Enter to return..."
            return 0
        else
            mv "$_tmp_rec" "$QS_RECEIPT_FILE" 2>/dev/null
            chmod 600 "$QS_RECEIPT_FILE" 2>/dev/null || true
            echo ""
            echo "✓ Rolled back ${_reverted} setting(s)."
            sleep 1
        fi
    done
}

qs_provider_first_flight_wizard() {
    load_config 2>/dev/null
    local _raw_p="${PROVIDER:-}"
    local _p_cfg=$(get_config_value "PROVIDER_CONFIGURED" "0")
    local _cur_p="$_raw_p"
    if [ "$_p_cfg" != "1" ] && [ -n "$_raw_p" ]; then
        if ! { type vault_has_secret >/dev/null 2>&1 && { vault_has_secret "$_raw_p" || vault_has_secret "${_raw_p}_token"; }; }; then
            _cur_p=""
        fi
    fi
    local _r_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
    local _cockpit_url=""
    if command -v format_web_cockpit_url >/dev/null 2>&1; then
        _cockpit_url=$(format_web_cockpit_url "$_r_ip" 2>/dev/null)
    fi
    if [ -z "$_cockpit_url" ]; then
        local _fb_h="${_r_ip#[}"; _fb_h="${_fb_h%]}"
        case "$_fb_h" in *:*) _fb_h="[${_fb_h}]" ;; esac
        _cockpit_url="http://${_fb_h}/wgopilot/"
    fi
    _cockpit_url="${_cockpit_url%/}/"
    local _prov="$_cur_p"

    # Step 1: Choose VPN Provider
    local _provs_list _p_idx _custom_idx _prov_cnt _pi _p_name _sup_tok _sup_ovpn _p_meta _p_line
    while true; do
        clear_screen
        hr
        echo "  🧭  3-STEP FIRST-FLIGHT WIZARD 🧭       "
        hr
        echo " Step 1/3: Choose VPN Provider"
        echo " Current : ${_cur_p:-None (Not Selected)}"
        hd
        _provs_list=""
        _p_idx=0
        for _pi in $(list_available_providers); do
            _p_idx=$((_p_idx + 1))
            _p_name=$(provider_cap "$_pi" get_provider_name "$(title_case "$_pi")")
            _sup_tok=$(provider_cap "$_pi" supports_tokens "0")
            _sup_ovpn=$(provider_cap "$_pi" supports_openvpn "1")
            if [ "$_sup_tok" = "1" ]; then
                _p_meta="Token/Key"
            else
                _p_meta="44-c Key"
            fi
            if [ "$_sup_ovpn" = "1" ]; then
                _p_meta="${_p_meta} • WG+OVPN"
            else
                _p_meta="${_p_meta} • WG Only"
            fi
            _p_line="  ${_p_idx}) ${_p_name} (${_p_meta})"
            if [ "${#_p_line}" -le 42 ]; then
                echo "$_p_line"
            else
                echo "  ${_p_idx}) ${_p_name}"
                echo "     (${_p_meta})"
            fi
            _provs_list="${_provs_list}${_p_idx}:${_pi} "
        done
        _prov_cnt="$_p_idx"
        _custom_idx=$((_p_idx + 1))
        echo "  ${_custom_idx}) Custom/Work (.conf / .ovpn File)"
        _provs_list="${_provs_list}${_custom_idx}:custom "
        hd
        echo "  D) 📊 Compare ${_prov_cnt} Providers & Web Link"
        [ -n "$_cur_p" ] && echo "  Enter) Keep current (${_cur_p})"
        echo "  0) Cancel"
        hd
        echo "🌐 Web Comparison Table on Your Router:"
        echo "${_cockpit_url}#/setup?compare=1"
        hr
        if [ -n "$_cur_p" ]; then
            printf "Provider [Enter keep, 1-%d, D, 0]: " "$_custom_idx"
        else
            printf "Select Provider [1-%d, D compare, 0]: " "$_custom_idx"
        fi
        local _p_ch=""
        if ! read_choice _p_ch; then return 0; fi
        case "$_p_ch" in
            0|[qQ]) return 0 ;;
            [dD]|compare)
                sh "${HELPERS_DIR}/referral_menu.sh" --compare
                continue
                ;;
            "")
                if [ -n "$_cur_p" ]; then
                    _prov="$_cur_p"
                    break
                else
                    echo "🧭 Please choose a provider (1-${_custom_idx}) first."
                    sleep 1
                    continue
                fi
                ;;
            *)
                local _p_ch_lc _pair _matched=""
                _p_ch_lc=$(printf '%s' "$_p_ch" | tr 'A-Z' 'a-z')
                case "$_p_ch_lc" in
                    nord) _p_ch_lc="nordvpn" ;;
                    proton) _p_ch_lc="protonvpn" ;;
                    static|manual) _p_ch_lc="custom" ;;
                esac
                for _pair in $_provs_list; do
                    if [ "${_pair%%:*}" = "$_p_ch" ] || [ "${_pair#*:}" = "$_p_ch_lc" ]; then
                        _matched="${_pair#*:}"
                        break
                    fi
                done
                if [ -n "$_matched" ]; then
                    _prov="$_matched"
                    break
                fi
                echo "⚠️  Invalid choice; select 1-${_custom_idx} or D."
                sleep 1
                ;;
        esac
    done

    echo "⏳ Saving provider '${_prov}'..."
    qs_apply_setting_quiet "PROVIDER" "$_prov"
    set_config_value "PROVIDER_CONFIGURED" "1"
    load_config 2>/dev/null

    # Step 2: Key, Credentials & Optional OpenVPN Engine
    while true; do
        clear_screen
        hr
        echo "  🧭  3-STEP FIRST-FLIGHT WIZARD 🧭       "
        hr
        echo " Step 2/3: Key & Credentials (${_prov})"
        hd
        local _has_k=0 _has_t=0 _has_creds=0 _k_badge="[No Key Stored]"
        local _p_disp="" _sup_ovpn="1" _sup_tok="0"
        local _ov_inst="Not Installed (~450 KB)"
        command -v openvpn >/dev/null 2>&1 && _ov_inst="🟢 Installed (Ready)"
        if [ "$_prov" = "custom" ]; then
            local _cc=0 _oc=0
            [ -d "$CONFIG_DIR" ] && _cc=$(find "$CONFIG_DIR" -type f -name "[!.]*.conf" ! -path "*/inbound_server/*" 2>/dev/null | grep -c '\.conf$')
            [ -d "${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}" ] && _oc=$(find "${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}" -type f -name "[!.]*.ovpn" 2>/dev/null | grep -c '\.ovpn$')
            if [ "${_cc:-0}" -gt 0 ] || [ "${_oc:-0}" -gt 0 ]; then
                _k_badge="[${_cc} .conf / ${_oc} .ovpn]"
                _has_creds=1
            else
                _k_badge="[No .conf / .ovpn Imported]"
            fi
        else
            _p_disp=$(provider_cap "$_prov" get_provider_name "$(title_case "$_prov")")
            _sup_ovpn=$(provider_cap "$_prov" supports_openvpn "1")
            _sup_tok=$(provider_cap "$_prov" supports_tokens "0")
            if type vault_has_secret >/dev/null 2>&1; then
                vault_has_secret "$_prov" && _has_k=1
                vault_has_secret "${_prov}_token" && _has_t=1
            fi
            if [ "$_has_k" -eq 1 ] && [ "$_has_t" -eq 1 ]; then
                _k_badge="[🔒 Key + Token in Vault]"
                _has_creds=1
            elif [ "$_has_k" -eq 1 ]; then
                _k_badge="[🔒 Key Stored in Vault]"
                _has_creds=1
            elif [ "$_has_t" -eq 1 ]; then
                _k_badge="[🔑 Token Stored in Vault]"
                _has_creds=1
            fi
        fi
        echo " Vault   : ${_k_badge}"
        [ "$_sup_ovpn" = "1" ] && echo " OpenVPN®: ${_ov_inst}"
        if [ "$_prov" != "custom" ]; then
            if [ "$_sup_ovpn" != "1" ]; then
                if [ "${#_p_disp}" -le 13 ]; then
                    echo " Note    : ${_p_disp} is WireGuard® Only"
                else
                    echo " Note    : ${_p_disp} (WG Only)"
                fi
            fi
            if [ "$_sup_tok" = "1" ]; then
                echo " Supports: Auto Token Fetch OR 44-c Key"
            else
                echo " Supports: 44-char WireGuard® Private Key"
            fi
        fi
        hd
        if [ "$_prov" != "custom" ] && [ "$_has_creds" -eq 0 ]; then
            if [ "$_sup_tok" = "1" ]; then
                local _qs_tok_lbl
                _qs_tok_lbl=$(get_provider_token_label "$_prov" "short")
                echo "  K) 🔑 Enter Key / ${_qs_tok_lbl} [Enter]" | cut -c1-42
            else
                echo "  K) 🔑 Enter Key/Token [Default: Enter]"
            fi
            [ "$_sup_ovpn" = "1" ] && echo "  O) 📦 Install / Manage OpenVPN® Engine"
            echo "  S) ⏭️  Skip to Step 3 (Add Key Later)"
        else
            echo "  Enter) Continue to Step 3 (Gate/Prefs)"
            if [ "$_sup_tok" = "1" ]; then
                local _qs_tok_lbl
                _qs_tok_lbl=$(get_provider_token_label "$_prov" "short")
                echo "  K) 🔑 Key / ${_qs_tok_lbl}"
            else
                echo "  K) 🔑 Enter / Update Private Key"
            fi
            [ "$_prov" = "custom" ] && echo "  I) 📥 Import / Pick .conf or .ovpn"
            [ "$_sup_ovpn" = "1" ] && echo "  O) 📦 Install / Manage OpenVPN® Engine"
        fi
        echo "  0) Cancel"
        hr
        if [ "$_prov" = "custom" ]; then
            printf "Choice [Enter next, K/I/O, 0 cancel]: "
        elif [ "$_has_creds" -eq 0 ]; then
            if [ "$_sup_ovpn" = "1" ]; then
                printf "Choice [Enter/K key, O, S skip, 0]: "
            else
                printf "Choice [Enter/K key, S skip, 0]: "
            fi
        elif [ "$_sup_ovpn" = "1" ]; then
            printf "Choice [Enter next, K/O, 0 cancel]: "
        else
            printf "Choice [Enter next, K, 0 cancel]: "
        fi
        local _k_ch=""
        if ! read_choice _k_ch; then return 0; fi
        case "$_k_ch" in
            0|[qQ]) return 0 ;;
            [sS]) break ;;
            "")
                if [ "$_prov" != "custom" ] && [ "$_has_creds" -eq 0 ]; then
                    run_helper "${KEY_HELPER:-${HELPERS_DIR}/key_manager.sh}" "Key & Token Manager"
                    [ $? -eq 99 ] && return 99
                else
                    break
                fi
                ;;
            [kK])
                run_helper "${KEY_HELPER:-${HELPERS_DIR}/key_manager.sh}" "Key & Token Manager"
                [ $? -eq 99 ] && return 99
                ;;
            [oO])
                if [ "$_sup_ovpn" != "1" ]; then
                    echo "ℹ️  ${_p_disp:-Provider} is WireGuard® only."
                    sleep 1
                    continue
                fi
                if ! command -v openvpn >/dev/null 2>&1; then
                    if confirm_prompt "Install OpenVPN® Engine (~450 KB) now?" "y"; then
                        sh "${HELPERS_DIR}/openvpn_engine.sh" --install
                        pause "Press Enter to continue..."
                    fi
                else
                    run_helper "${HELPERS_DIR}/openvpn_engine.sh" "OpenVPN Engine" --menu
                    [ $? -eq 99 ] && return 99
                fi
                ;;
            [iI])
                if [ "$_prov" = "custom" ]; then
                    echo ""
                    echo "  1) Pick / Import .conf (config_picker)"
                    echo "  2) Import .conf wizard"
                    echo "  3) Manage / Import .ovpn profile"
                    printf "Choice [1-3, 0 cancel]: "
                    local _ic=""
                    read_choice _ic || continue
                    case "$_ic" in
                        1) run_helper "${CONFIG_HELPER:-${HELPERS_DIR}/config_picker.sh}" "Tunnel Configs" ;;
                        2) run_helper "${IMPORT_HELPER:-${HELPERS_DIR}/import_wizard.sh}" "Import .conf" ;;
                        3) run_helper "${HELPERS_DIR}/openvpn_engine.sh" "OpenVPN Engine" --menu ;;
                    esac
                    [ $? -eq 99 ] && return 99
                fi
                ;;
        esac
    done

    # Step 3: Destination Gate & Core Security / Boot / Clock Defaults
    load_config 2>/dev/null
    local _city _gate _ks_st _srv_grp _ap_st _ac_st _clk_st _v6_st
    _city=$(get_active_session_var "ACTIVE_CITY")
    [ -z "$_city" ] && _city=$(get_active_session_var "LAST_CITY")
    [ -z "$_city" ] && _city=$(get_active_session_var "ACTIVE_TARGET")
    [ -z "$_city" ] && _city=$(get_config_value "LAST_TARGET_${_prov}" "")
    [ -z "$_city" ] && _city=$(get_config_value "CITY" "")
    _srv_grp=$(get_config_value "SERVER_GROUP" "standard")
    _gate=$(get_config_value "GATE_SELECT" "pool")
    if [ "$_srv_grp" = "dedicated" ]; then
        _gate="dedicated"
    elif [ "$_gate" = "pool" ] && { ! provider_supports_pools "$_prov" || [ "$_srv_grp" != "standard" ]; }; then
        _gate="server"
    fi
    _ks_st=$(get_config_value "KILL_SWITCH" "1")
    _ap_st="1"
    is_cron_job_active "autopilot.sh" || _ap_st="0"
    _ac_st=$(get_config_value "AUTO_CONNECT" "1")
    _clk_st=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
    _v6_st=$(get_config_value "IPV6_MODE" "block")

    while true; do
        clear_screen
        hr
        echo "  🧭  3-STEP FIRST-FLIGHT WIZARD 🧭       "
        hr
        echo " Step 3/3: Gate & Core Security Defaults"
        hd
        if [ "$_prov" != "custom" ]; then
            echo "  1) 🌐 Destination : $(printf '%s' "${_city:-Auto (Fastest)}" | cut -c1-21)"
            echo "  2) ⚡ Gate Mode   : ${_gate}"
            echo "  3) 🛡️  Server Group: ${_srv_grp}"
        else
            echo "  1) 📁 Profile Mode: Static .conf / .ovpn"
            echo "  2) 🔒 Gate/Group  : Locked (Static File)"
        fi
        echo "  4) 🔒 Cabin Seal (KS): $([ "$_ks_st" = "1" ] && echo "ON (Strict)" || echo "OFF")"
        echo "  5) ✈️  Autopilot   : $([ "$_ap_st" = "1" ] && echo "🟢 ON (Every 5m)" || echo "⚪ OFF")"
        echo "  6) 🔄 Boot Connect: $([ "$_ac_st" = "1" ] && echo "🟢 Auto on Boot" || echo "⚪ Manual")"
        echo "  7) 🕒 Clock Sync  : ${_clk_st}"
        echo "  8) 🛡️  IPv6 Policy : ${_v6_st}"
        hd
        echo "  Enter) 🚀 Finish & Connect Tunnel Now"
        echo "  S) ✓ Save Staged (Do Not Connect Yet)"
        echo "  0) Cancel"
        hr
        printf "Option [Enter connect, 1-8 edit, S, 0]: "
        local _s3_ch=""
        if ! read_choice _s3_ch; then return 0; fi
        case "$_s3_ch" in
            0|[qQ]) return 0 ;;
            1)
                if [ "$_prov" != "custom" ]; then
                    echo "  Current: ${_city:-Auto (Fastest)}" | cut -c1-42
                    printf "City/IATA, P=pick, A=auto: "
                    local _in_c=""
                    read_choice _in_c || continue
                    if [ "$_in_c" = "p" ] || [ "$_in_c" = "P" ]; then
                        local _pick_f="/tmp/wgopilot_ff_pick.$$"
                        rm -f "$_pick_f" 2>/dev/null
                        sh "${LOCATION_HELPER:-${HELPERS_DIR}/location_picker.sh}" --pick "$_pick_f"
                        if [ -s "$_pick_f" ]; then
                            local _p_ct=$(grep '^CITY=' "$_pick_f" 2>/dev/null | cut -d'=' -f2-)
                            local _p_cc=$(grep '^COUNTRY_CODE=' "$_pick_f" 2>/dev/null | cut -d'=' -f2-)
                            [ -n "$_p_ct" ] && _city="${_p_ct}${_p_cc:+:${_p_cc}}"
                        fi
                        rm -f "$_pick_f" 2>/dev/null
                    elif [ "$_in_c" = "a" ] || [ "$_in_c" = "A" ] || [ "$_in_c" = "auto" ] || [ "$_in_c" = "AUTO" ]; then
                        _city=""
                    elif [ -n "$_in_c" ]; then
                        _city="$_in_c"
                    fi
                else
                    run_helper "${CONFIG_HELPER:-${HELPERS_DIR}/config_picker.sh}" "Tunnel Configs"
                fi
                ;;
            2)
                if [ "$_prov" != "custom" ]; then
                    if provider_supports_pools "$_prov" && [ "$_srv_grp" = "standard" ]; then
                        printf "Gate [pool/server/manual] (%s): " "$_gate"
                    else
                        printf "Gate [server/manual] (%s): " "$_gate"
                    fi
                    local _in_g=""
                    read_choice _in_g || continue
                    case "$_in_g" in
                        pool)
                            if provider_supports_pools "$_prov" && [ "$_srv_grp" = "standard" ]; then
                                _gate="pool"
                            else
                                echo "❌ Pool mode unsupported here."
                                sleep 1
                            fi
                            ;;
                        server|manual|dedicated) _gate="$_in_g" ;;
                    esac
                fi
                ;;
            3)
                if [ "$_prov" != "custom" ]; then
                    local _sg_ps="" _sg_supp="" _sg_list="standard p2p double_vpn"
                    _sg_ps=$(get_provider_script "$_prov" 2>/dev/null)
                    if [ -f "$_sg_ps" ]; then
                        _sg_supp=$(sh "$_sg_ps" get_supported_groups 2>/dev/null | cut -d'|' -f1 | tr '\n' ' ' | sed 's/[[:space:]]*$//')
                        [ -n "$_sg_supp" ] && _sg_list="$_sg_supp"
                    fi
                    wrap_banner_line "${_sg_list}" 31 "Supported: " "           "
                    printf "Group (%s): " "$_srv_grp"
                    local _in_sg=""
                    read_choice _in_sg || continue
                    if [ -n "$_in_sg" ]; then
                        if printf ' %s ' "$_sg_list" | grep -qF " ${_in_sg} "; then
                            _srv_grp="$_in_sg"
                        else
                            echo "❌ Unsupported group '${_in_sg}'."
                            sleep 1
                        fi
                    fi
                fi
                ;;
            4) [ "$_ks_st" = "1" ] && _ks_st="0" || _ks_st="1" ;;
            5) [ "$_ap_st" = "1" ] && _ap_st="0" || _ap_st="1" ;;
            6) [ "$_ac_st" = "1" ] && _ac_st="0" || _ac_st="1" ;;
            7)
                case "$_clk_st" in
                    auto_https) _clk_st="ntp_only" ;;
                    ntp_only) _clk_st="off" ;;
                    *) _clk_st="auto_https" ;;
                esac
                ;;
            8)
                case "$_v6_st" in
                    block) _v6_st="tunnel" ;;
                    tunnel) _v6_st="native" ;;
                    *) _v6_st="block" ;;
                esac
                ;;
            [sS]|"" )
                echo "⏳ Applying First-Flight settings..."
                if [ "$_prov" != "custom" ]; then
                    qs_apply_setting_quiet "SERVER_GROUP" "$_srv_grp" || true
                    qs_apply_setting_quiet "GATE_SELECT" "$_gate" || true
                    [ -n "$_city" ] && set_config_value "CITY" "$_city"
                fi
                qs_apply_setting_quiet "KILL_SWITCH" "$_ks_st" || true
                qs_apply_setting_quiet "AUTO_CONNECT" "$_ac_st" || true
                qs_apply_setting_quiet "CLOCK_SYNC_MODE" "$_clk_st" || true
                qs_apply_setting_quiet "IPV6_MODE" "$_v6_st" || true
                if [ "$_ap_st" = "1" ]; then
                    sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot on >/dev/null 2>&1 || true
                else
                    sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot off >/dev/null 2>&1 || true
                fi
                set_config_value "FIRST_FLIGHT_READY" "1"
                if [ -z "$_s3_ch" ]; then
                    local _wg_bin="/usr/bin/wgopilot"
                    [ ! -x "$_wg_bin" ] && [ -x "${INSTALL_DIR}/wgopilot" ] && _wg_bin="${INSTALL_DIR}/wgopilot"
                    [ ! -x "$_wg_bin" ] && [ -x "${INSTALL_DIR}/bin/wgopilot" ] && _wg_bin="${INSTALL_DIR}/bin/wgopilot"
                    if [ "$_prov" != "custom" ] && [ -n "$_city" ]; then
                        sh "$_wg_bin" "$_city"
                    else
                        sh "$_wg_bin" up
                    fi
                else
                    echo "✓ First-Flight settings saved & staged!"
                fi
                break
                ;;
        esac
    done

    # Post-Flight Next-Steps Launchpad (CLI Parity with Web Cockpit)
    if is_interactive_tty; then
        echo ""
        hr
        echo "   🎉  FIRST-FLIGHT TUNNEL CONFIGURED!    "
        hr
        echo " Optional 1-Click Feature Wizards:"
        echo "  1) 📺 Streaming TVs & Banking"
        echo "  2) 🔔 Drop & Outage Alerts"
        echo "  3) 🏠 Connect Back Home"
        echo "  A) 🚀 View All 9 Feature Wizards"
        echo "  Enter) ✅ Done — Return to Cockpit"
        hr
        printf "Next Step [Enter done, 1-3, A]: "
        local _ns_ch=""
        if read_choice _ns_ch; then
            case "$_ns_ch" in
                1) qs_card_menu "qs-streaming-bypass" ;;
                2) qs_card_menu "qs-outage-alerts" ;;
                3) qs_card_menu "qs-dial-home" ;;
                [aA]) return 0 ;;
            esac
        fi
    fi
    return 0
}

qs_apply_workflow() {
    local _id
    _id=$(qs_normalize_id "$1")
    if [ -z "$_id" ]; then
        echo "❌ Unknown Flight Wizard ID '$1'."
        return 1
    fi
    load_config 2>/dev/null
    qs_snapshot_before "$_id"

    case "$_id" in
        qs-dial-home)
            local _rt_disp _rt _pt _ep _rg _cl _dns
            _rt_disp=$(qs_normalize_dh_routing "${QS_DH_ROUTING:-lan_only}")
            _rt=$(qs_dh_routing_for_server "$_rt_disp")
            _pt="${QS_DH_PORT:-51821}"
            _ep="${QS_DH_ENDPOINT:-}"
            _rg="${QS_DH_GUARD:-1}"
            _cl="${QS_DH_CLIENT:-Phone-Travel}"
            _dns=$(get_dynamic_server_client_dns)
            echo "⏳ [1/4] Configuring Inbound WG Server..."
            sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --set-config "$_rt" "$_dns" "25" "$_ep" "$_pt" >/dev/null 2>&1
            echo "⏳ [2/4] Arming 5-Min WAN IP Guard..."
            sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --save-remote-guard "$_rg" "443" "1" "auto" "$_pt" >/dev/null 2>&1
            if [ "$(get_config_value "SERVER_ENABLED" "0")" != "1" ]; then
                echo "⏳ [3/4] Starting wgserver interface..."
                sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --start >/dev/null 2>&1
            fi
            if [ -n "$_cl" ]; then
                if ! grep -qi "^${_cl}|" "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" 2>/dev/null; then
                    echo "⏳ [4/4] Creating peer '${_cl}'..."
                    sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --add "$_cl" >/dev/null 2>&1
                fi
            fi
            echo "✓ Dial-Home Travel VPN Server configured!"
            if is_interactive_tty && [ -n "$_cl" ]; then
                if confirm_prompt "Display QR code for '${_cl}' now?" "y"; then
                    sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --qr "$_cl"
                    pause
                fi
            fi
            ;;
        qs-self-healing)
            local _rtt="${QS_SH_RTT:-250}"
            local _loss="${QS_SH_LOSS:-15}"
            local _hs="${QS_SH_HS:-180}"
            local _epwd="${QS_SH_EPWD:-1}"
            local _cron="${QS_SH_CRON:-*/2 * * * *}"
            local _gm="${QS_SH_GATEMODE:-}"
            local _bkp="${QS_SH_BACKUP_CONF:-}"
            local _sh_can_pool=0
            if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "${SERVER_GROUP:-standard}" = "standard" ]; then
                _sh_can_pool=1
            fi
            [ -z "$_gm" ] && _gm=$([ "$_sh_can_pool" = "1" ] && echo "pool" || echo "server")
            [ "$_gm" = "pool" ] && [ "$_sh_can_pool" != "1" ] && _gm="server"
            if is_provider_automated; then
                echo "⏳ [1/4] Arming Failover Standby..."
                qs_apply_setting_quiet "GATE_SELECT" "$_gm" || return 1
                sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --refresh >/dev/null 2>&1
            else
                local _cfg_cnt=0
                [ -d "$CONFIG_DIR" ] && _cfg_cnt=$(find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null | grep -c '\.conf$')
                if [ "${_cfg_cnt:-0}" -lt 2 ]; then
                    echo "⚠️ Manual .conf mode needs >= 2 .conf"
                    echo "   files in ${CONFIG_DIR} for failover."
                    echo "   Import a 2nd .conf in Cockpit Opt 3."
                    return 1
                fi
                echo "⏳ [1/4] Arming Standby .conf pool..."
                if [ -n "$_bkp" ]; then
                    set_config_value "STANDBY_BACKUP_CONF" "$_bkp"
                    qs_apply_setting_quiet "STANDBY_CONF_FILE" "$_bkp" || return 1
                    sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --pin "$_bkp" >/dev/null 2>&1 || true
                fi
                sh "${STANDBY_HELPER:-${HELPERS_DIR}/standby_manager.sh}" --refresh >/dev/null 2>&1
            fi
            echo "⏳ [2/4] Setting RTT/Loss thresholds..."
            qs_apply_setting_quiet "MAX_RTT_MS" "$_rtt" || return 1
            qs_apply_setting_quiet "MAX_LOSS_PCT" "$_loss" || return 1
            qs_apply_setting_quiet "HANDSHAKE_TIMEOUT" "$_hs" || return 1
            qs_apply_setting_quiet "ENDPOINT_WATCHDOG" "$_epwd" || return 1
            echo "⏳ [3/4] Setting Autopilot cron..."
            set_cron_job "autopilot.sh" "${_cron} ${AUTOPILOT_HELPER:-${HELPERS_DIR}/autopilot.sh} --silent >/dev/null 2>&1"
            echo "⏳ [4/4] Enabling Autopilot Daemon..."
            set_config_value "AUTOPILOT_ENABLED" "1"
            echo "✓ Self-Healing Failover Tunnel armed!"
            ;;
        qs-streaming-bypass)
            local _hj="${QS_SB_HIJACK:-1}"
            local _dot="${QS_SB_DOT:-1}"
            local _v6="${QS_SB_IPV6:-block}"
            local _p_strm="${QS_SB_PACK_STREAM:-1}"
            local _p_bank="${QS_SB_PACK_BANK:-1}"
            local _p_call="${QS_SB_PACK_CALLS:-1}"
            local _doms=""
            [ "$_p_strm" = "1" ] && _doms="${_doms} netflix.com nflxvideo.net nflxso.net disneyplus.com bamgrid.com primevideo.com aiv-cdn.net hulu.com max.com"
            [ "$_p_bank" = "1" ] && _doms="${_doms} chase.com bankofamerica.com wellsfargo.com citi.com capitalone.com paypal.com venmo.com"
            [ "$_p_call" = "1" ] && _doms="${_doms} zoom.us teams.microsoft.com webex.com"
            [ -n "${QS_SB_CUSTOM:-}" ] && _doms="${_doms} ${QS_SB_CUSTOM}"
            echo "⏳ [1/4] Enabling Port 53 & DoH Guard..."
            qs_apply_setting_quiet "DNS_HIJACK" "$_hj" || return 1
            qs_apply_setting_quiet "BLOCK_DOT_DOH" "$_dot" || return 1
            echo "⏳ [2/4] Setting IPv6 Leak Policy..."
            qs_apply_setting_quiet "IPV6_MODE" "$_v6" || return 1
            echo "⏳ [3/4] Adding Bypass domains..."
            local _d_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
            touch "$_d_conf" 2>/dev/null
            local _d_item="" _clean_d=""
            for _d_item in $(printf '%s' "$_doms" | tr ',' ' '); do
                _clean_d=$(printf '%s' "$_d_item" | tr -d '\r ' | tr '[:upper:]' '[:lower:]' | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
                [ -z "$_clean_d" ] && continue
                if printf '%s' "$_clean_d" | grep -qE '^([a-z0-9]+(-[a-z0-9]+)*\.)+[a-z]{2,}$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]+)?$'; then
                    if ! grep -Fxq "$_clean_d" "$_d_conf" 2>/dev/null; then
                        echo "$_clean_d" >> "$_d_conf"
                    fi
                fi
            done
            echo "⏳ [4/4] Syncing nftables/dnsmasq sets..."
            sh "${DOMAIN_HELPER:-${HELPERS_DIR}/domain_bypass.sh}" --apply >/dev/null 2>&1
            echo "✓ Streaming & Banking Bypass configured!"
            ;;
        qs-family-shield)
            local _mode="${QS_FS_MODE:-family}"
            local _hj="${QS_FS_HIJACK:-1}"
            local _dot="${QS_FS_DOT:-1}"
            local _sch="${QS_FS_SCHED:-off}"
            echo "⏳ [1/3] Starting DNS Shield (${_mode})..."
            sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --dns-shield "$_mode" >/dev/null 2>&1
            echo "⏳ [2/3] Locking LAN DNS & DoT/DoH..."
            qs_apply_setting_quiet "DNS_HIJACK" "$_hj" || return 1
            qs_apply_setting_quiet "BLOCK_DOT_DOH" "$_dot" || return 1
            echo "⏳ [3/3] Updating protection schedule..."
            sh "${CENSORSHIP_HELPER:-${HELPERS_DIR}/censorship_shield.sh}" --schedule "$_sch" 22 6 >/dev/null 2>&1
            echo "✓ Tamper-Proof Family Shield enabled!"
            ;;
        qs-outage-alerts)
            local _svc="${QS_OA_SERVICE:-ntfy}"
            local _rnd
            _rnd=$(awk 'BEGIN{srand(); printf "%04d", int(1000+rand()*9000)}' 2>/dev/null || echo "4821")
            local _hslug
            _hslug=$(get_router_short_name | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9' | cut -c1-10)
            [ -z "$_hslug" ] && _hslug="home"
            local _def_t _nconf_oa="${PATH_NOTIFY_CONF:-}"
            if [ -n "$_nconf_oa" ] && [ -f "$_nconf_oa" ]; then
                _def_t=$(get_config_value "NOTIFY_NTFY_TOPIC" "" "$_nconf_oa")
                [ -z "$_def_t" ] && _def_t=$(get_config_value "NTFY_TOPIC" "" "$_nconf_oa")
            else
                _def_t=$(get_config_value "NOTIFY_NTFY_TOPIC" "")
            fi
            [ -z "$_def_t" ] && _def_t="wgopilot-${_hslug}-${_rnd}"
            local _tgt="${QS_OA_TARGET:-}"
            [ "$_svc" = "ntfy" ] && [ -z "$_tgt" ] && _tgt="$_def_t"
            local _tg_chat="${QS_OA_TG_CHAT:-}"
            local _thr="${QS_OA_THROTTLE:-30}"
            local _wan="${QS_OA_WANIP:-1}"
            local _send_t="${QS_OA_TEST:-1}"
            echo "⏳ [1/3] Saving push alert channel..."
            sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_ENABLED 1 NOTIFY_SERVICE "$_svc" NOTIFY_THROTTLE_MINUTES "$_thr" NOTIFY_WAN_DOWN_THRESHOLD_MIN 10 >/dev/null 2>&1
            case "$_svc" in
                ntfy)    sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_NTFY_TOPIC "$_tgt" >/dev/null 2>&1 ;;
                discord) [ -n "$_tgt" ] && WGOPILOT_SECRET_PAYLOAD="$_tgt" sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_DISCORD_WEBHOOK "@env" >/dev/null 2>&1 ;;
                telegram)
                    [ -n "$_tgt" ] && WGOPILOT_SECRET_PAYLOAD="$_tgt" sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_TELEGRAM_BOT_TOKEN "@env" >/dev/null 2>&1
                    [ -n "$_tg_chat" ] && sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_TELEGRAM_CHAT_ID "$_tg_chat" >/dev/null 2>&1
                    ;;
                generic) sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --save NOTIFY_GENERIC_URL "$_tgt" >/dev/null 2>&1 ;;
            esac
            echo "⏳ [2/3] Arming 5-Min WAN IP Watchdog..."
            local _srv_p
            _srv_p=$(get_config_value "SERVER_PORT" "51821")
            sh "${SERVER_HELPER:-${HELPERS_DIR}/server_manager.sh}" --save-remote-guard "$_wan" "443" "1" "auto" "$_srv_p" >/dev/null 2>&1
            if [ "$_send_t" = "1" ]; then
                echo "⏳ [3/3] Sending live test alert..."
                sh "${NOTIFY_HELPER:-${HELPERS_DIR}/notification_manager.sh}" --test >/dev/null 2>&1 || true
            fi
            echo "✓ Outage & WAN IP Push Alerts armed!"
            if [ "$_svc" = "ntfy" ]; then
                local _ntfy_srv=""
                if [ -n "$_nconf_oa" ] && [ -f "$_nconf_oa" ]; then
                    _ntfy_srv=$(get_config_value "NOTIFY_NTFY_SERVER" "" "$_nconf_oa")
                fi
                [ -z "$_ntfy_srv" ] && _ntfy_srv=$(get_config_value "NOTIFY_NTFY_SERVER" "${NOTIFY_NTFY_SERVER:-https://ntfy.sh}")
                _ntfy_srv=$(printf '%s' "${_ntfy_srv:-https://ntfy.sh}" | sed 's|/*$||')
                echo "  Topic: ${_ntfy_srv}/${_tgt}"
            fi
            ;;
        qs-restricted-wifi)
            local _pt="${QS_RW_PORT:-443}"
            local _mtu="${QS_RW_MTU:-1350}"
            local _mss="${QS_RW_MSS:-1}"
            local _doh="${QS_RW_DOH:-1}"
            local _awg="${QS_RW_AWG:-off}"
            echo "⏳ [1/4] Set UDP :${_pt}, MTU ${_mtu}..."
            qs_apply_setting_quiet "WG_ENDPOINT_PORT" "$_pt" || return 1
            qs_apply_setting_quiet "MTU" "$_mtu" || return 1
            echo "⏳ [2/4] Enabling TCP MSS Clamping..."
            qs_apply_setting_quiet "MTU_FIX" "$_mss" || return 1
            echo "⏳ [3/4] Enabling DoH HTTPS Bootstrap..."
            qs_apply_setting_quiet "DOH_BOOTSTRAP" "$_doh" || return 1
            echo "⏳ [4/4] Applying AWG (${_awg})..."
            if [ "$_awg" != "off" ] && ! is_amneziawg_installed 2>/dev/null; then
                echo "⚠️ AmneziaWG kmod not installed (skipped)."
            else
                qs_apply_setting_quiet "AWG_PRESET" "$_awg" || true
            fi
            echo "✓ Restricted Wi-Fi & Hotel Mode active!"
            ;;
        qs-console-nat)
            local _lip
            _lip=$(get_dynamic_lan_ip)
            local _pfx="${_lip%.*}"
            [ -z "$_pfx" ] && _pfx="192.168.1"
            local _def_ip
            _def_ip=$(get_config_value "PORT_FORWARD_TARGET_IP" "${_pfx}.100")
            local _ip="${QS_CN_IP:-$_def_ip}"
            local _pt="${QS_CN_PORT:-3074}"
            local _st="${QS_CN_STEERING:-gaming}"
            echo "⏳ [1/3] Binding Port Fwd ${_ip}:${_pt}..."
            set_config_value "PORT_FORWARD_TARGET_IP" "$_ip"
            set_config_value "PORT_FORWARD_TARGET_PORT" "$_pt"
            echo "⏳ [2/3] Starting NAT-PMP daemon..."
            sh "${PORT_FORWARD_HELPER:-${HELPERS_DIR}/port_forward.sh}" --start >/dev/null 2>&1 || set_config_value "PORT_FORWARD_ENABLED" "1"
            echo "⏳ [3/3] Enabling Packet Steering..."
            qs_apply_setting_quiet "PACKET_STEERING" "1" || return 1
            case "$_st" in
                streaming|gaming|p2p|privacy|wholehome)
                    sh "${OPTIMIZER_HELPER:-${HELPERS_DIR}/optimizer.sh}" --apply "$_st" >/dev/null 2>&1 || true
                    ;;
                *)
                    sh "${OPTIMIZER_HELPER:-${HELPERS_DIR}/optimizer.sh}" --apply gaming >/dev/null 2>&1 || true
                    ;;
            esac
            echo "✓ Console Open-NAT & Port Fwd active!"
            ;;
        qs-ovpn-fallback)
            local _fb="${QS_OV_FALLBACK:-1}"
            local _ov_p="${QS_OV_PROFILE:-}"
            local _ov_u="${QS_OV_USER:-}"
            local _ov_pw="${QS_OV_PASS:-}"
            if ! command -v openvpn >/dev/null 2>&1; then
                echo "⏳ [1/3] Installing openvpn-openssl..."
                sh "${HELPERS_DIR}/openvpn_engine.sh" --install >/dev/null 2>&1 || true
            fi
            if [ -n "$_ov_u" ] && [ -n "$_ov_pw" ]; then
                echo "⏳ [2/3] Saving OVPN creds in Vault..."
                WGOPILOT_SECRET_PAYLOAD="$_ov_pw" sh "${HELPERS_DIR}/openvpn_engine.sh" --save-creds "${PROVIDER:-nordvpn}" "$_ov_u" "@env" >/dev/null 2>&1 || true
                unset -v QS_OV_PASS _ov_pw
            fi
            if [ -n "$_ov_p" ]; then
                set_config_value "OVPN_ACTIVE_PROFILE" "$_ov_p"
            fi
            echo "⏳ [3/3] Arming TCP :443 Fallback..."
            qs_apply_setting_quiet "OVPN_STEALTH_FALLBACK" "$_fb" || return 1
            echo "✓ UDP-Blocked TCP :443 Backup armed!"
            ;;
        qs-datacap-saver)
            local _cap="${QS_DC_CAP:-1000}"
            local _day="${QS_DC_DAY:-1}"
            local _sav="${QS_DC_SAVER:-1}"
            local _wrn="${QS_DC_WARN:-80}"
            echo "⏳ [1/3] Cap: ${_cap}GB, Reset Day ${_day}..."
            qs_apply_setting_quiet "DATA_CAP_GB" "$_cap" || return 1
            qs_apply_setting_quiet "BILLING_RESET_DAY" "$_day" || return 1
            echo "⏳ [2/3] Enabling Low-Data WAN Probes..."
            qs_apply_setting_quiet "METERED_WAN_SAVER" "$_sav" || return 1
            echo "⏳ [3/3] Setting ${_wrn}% Quota Alert..."
            qs_apply_setting_quiet "DATA_CAP_WARN_PCT" "$_wrn" || return 1
            echo "✓ Satellite, 5G & Hotspot Saver active!"
            ;;
    esac

    qs_write_receipt "$_id"
    return 0
}

qs_edit_streaming_packs() {
    while true; do
        clear_screen
        hr
        echo "      📺  SELECT DOMAIN PACKS 📺          "
        hr
        echo "  1) Streaming (Netflix/Hulu) : $([ "$QS_SB_PACK_STREAM" = "1" ] && echo "ON" || echo "OFF")"
        echo "  2) Banking (Chase/BofA/PayPal): $([ "$QS_SB_PACK_BANK" = "1" ] && echo "ON" || echo "OFF")"
        echo "  3) Video Calls (Zoom/Teams)   : $([ "$QS_SB_PACK_CALLS" = "1" ] && echo "ON" || echo "OFF")"
        hd
        echo "  0) Done"
        hr
        printf "Toggle [1-3, 0/Enter done]: "
        local _pk=""
        if ! read_choice _pk; then return 0; fi
        case "$_pk" in
            1) [ "$QS_SB_PACK_STREAM" = "1" ] && QS_SB_PACK_STREAM="0" || QS_SB_PACK_STREAM="1" ;;
            2) [ "$QS_SB_PACK_BANK" = "1" ] && QS_SB_PACK_BANK="0" || QS_SB_PACK_BANK="1" ;;
            3) [ "$QS_SB_PACK_CALLS" = "1" ] && QS_SB_PACK_CALLS="0" || QS_SB_PACK_CALLS="1" ;;
            0|""|[qQ]) return 0 ;;
        esac
    done
}

qs_pick_backup_conf() {
    local _list_f="/tmp/wgopilot_qs_confs.$$"
    : > "$_list_f"
    if [ -d "$CONFIG_DIR" ]; then
        find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null | sort > "$_list_f"
    fi
    if [ ! -s "$_list_f" ]; then
        rm -f "$_list_f" 2>/dev/null
        echo "⚠️  No .conf files found in ${CONFIG_DIR}."
        sleep 1
        return 0
    fi
    clear_screen
    hr
    echo "     📁  SELECT BACKUP .CONF PROFILE      "
    hr
    local _i=0 _cf
    while IFS= read -r _cf || [ -n "$_cf" ]; do
        [ -z "$_cf" ] && continue
        _i=$((_i + 1))
        printf "  %d) %s\n" "$_i" "$(basename "$_cf" | cut -c1-35)"
    done < "$_list_f"
    hd
    printf "Pick [1-%d] or filename [0 cancel]: " "$_i"
    local _pc=""
    if ! read_choice _pc; then rm -f "$_list_f" 2>/dev/null; return 0; fi
    case "$_pc" in
        0|""|[qQ]) rm -f "$_list_f" 2>/dev/null; return 0 ;;
    esac
    if printf '%s' "$_pc" | grep -qE '^[0-9]+$' && [ "$_pc" -ge 1 ] && [ "$_pc" -le "$_i" ]; then
        local _picked
        _picked=$(sed -n "${_pc}p" "$_list_f")
        [ -n "$_picked" ] && QS_SH_BACKUP_CONF="$_picked"
    else
        QS_SH_BACKUP_CONF="$_pc"
    fi
    rm -f "$_list_f" 2>/dev/null
}

qs_pick_console_ip() {
    local _lease_f="/tmp/dhcp.leases"
    local _dev_f="/tmp/wgopilot_qs_leases.$$"
    : > "$_dev_f"
    if [ -s "$_lease_f" ]; then
        awk 'NF>=4 && $3 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ {
            h = ($4 == "*" || $4 == "") ? "LAN-Device" : $4;
            print $3 "|" h;
        }' "$_lease_f" 2>/dev/null | head -n 12 > "$_dev_f"
    fi
    if [ -s "$_dev_f" ]; then
        clear_screen
        hr
        echo "     🎮  DISCOVERED LAN DEVICES 🎮        "
        hr
        local _i=0 _line _ip _hn
        while IFS='|' read -r _ip _hn || [ -n "$_ip" ]; do
            [ -z "$_ip" ] && continue
            _i=$((_i + 1))
            printf "  %d) %-18s %s\n" "$_i" "$(printf '%s' "$_hn" | cut -c1-18)" "$_ip"
        done < "$_dev_f"
        hd
        printf "Pick [1-%d] or type LAN IP [0 cancel]: " "$_i"
        local _dc=""
        if ! read_choice _dc; then rm -f "$_dev_f" 2>/dev/null; return 0; fi
        case "$_dc" in
            0|""|[qQ]) rm -f "$_dev_f" 2>/dev/null; return 0 ;;
        esac
        if printf '%s' "$_dc" | grep -qE '^[0-9]+$' && [ "$_dc" -ge 1 ] && [ "$_dc" -le "$_i" ]; then
            local _sel_ip
            _sel_ip=$(sed -n "${_dc}p" "$_dev_f" | cut -d'|' -f1)
            [ -n "$_sel_ip" ] && QS_CN_IP="$_sel_ip"
        else
            QS_CN_IP="$_dc"
        fi
        rm -f "$_dev_f" 2>/dev/null
    else
        rm -f "$_dev_f" 2>/dev/null
        printf "Enter Console/PC LAN IP [%s]: " "$QS_CN_IP"
        local _nv=""
        read_choice _nv || return 0
        [ -n "$_nv" ] && QS_CN_IP="$_nv"
    fi
}

qs_pick_ovpn_profile() {
    local _ov_dir="${DIR_OVPN_CONFIG:-/etc/wgopilot/ovpn_config}"
    local _ov_f="/tmp/wgopilot_qs_ovpn.$$"
    : > "$_ov_f"
    if [ -d "$_ov_dir" ]; then
        find "$_ov_dir" -type f -name "*.ovpn" 2>/dev/null | sort > "$_ov_f"
    fi
    clear_screen
    hr
    echo "     🛡️  SELECT OR IMPORT .OVPN           "
    hr
    local _i=0 _pf
    if [ -s "$_ov_f" ]; then
        while IFS= read -r _pf || [ -n "$_pf" ]; do
            [ -z "$_pf" ] && continue
            _i=$((_i + 1))
            printf "  %d) %s\n" "$_i" "$(basename "$_pf" | cut -c1-35)"
        done < "$_ov_f"
    else
        echo "  (No .ovpn files imported yet)"
    fi
    hd
    echo "  I) 📥 Import .ovpn file from path"
    echo "  0) Cancel"
    hr
    printf "Pick [1-%d, I import, 0 cancel]: " "$_i"
    local _oc=""
    if ! read_choice _oc; then rm -f "$_ov_f" 2>/dev/null; return 0; fi
    case "$_oc" in
        0|""|[qQ]) rm -f "$_ov_f" 2>/dev/null; return 0 ;;
        [iI]|import)
            rm -f "$_ov_f" 2>/dev/null
            printf "Path to .ovpn file: "
            local _fp=""
            read_choice _fp || return 0
            if [ -f "$_fp" ]; then
                local _imp_res
                _imp_res=$(sh "${HELPERS_DIR}/openvpn_engine.sh" --import "$(basename "$_fp")" "${PROVIDER:-custom}" "$_fp" 2>/dev/null)
                if printf '%s' "$_imp_res" | grep -q '"status":"ok"'; then
                    local _bn
                    _bn=$(basename "$_fp" | tr -cd 'a-zA-Z0-9._-')
                    _bn="${_bn%.conf}"
                    case "$_bn" in *.ovpn) ;; *) _bn="${_bn}.ovpn" ;; esac
                    QS_OV_PROFILE="$_bn"
                    echo "✓ Imported ${_bn}"
                else
                    cli_print_json_result "$_imp_res" "Imported." "Import failed."
                fi
            else
                echo "❌ File not found: $_fp"
            fi
            sleep 1
            return 0
            ;;
    esac
    if printf '%s' "$_oc" | grep -qE '^[0-9]+$' && [ "$_oc" -ge 1 ] && [ "$_oc" -le "$_i" ]; then
        local _picked
        _picked=$(sed -n "${_oc}p" "$_ov_f")
        [ -n "$_picked" ] && QS_OV_PROFILE=$(basename "$_picked")
    fi
    rm -f "$_ov_f" 2>/dev/null
}

qs_field_mark() {
    local _fn="$1" _cur="$2" _live="$3"
    case "${_QS_MODIFIED:-}" in
        *":${_fn}:"*) echo "[!]"; return 0 ;;
    esac
    if [ -n "$_live" ] && [ "$_cur" = "$_live" ]; then
        echo "[=]"
    else
        echo "[*]"
    fi
}

qs_norm_bool() {
    case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
        1|on|yes|true) echo "1"; return 0 ;;
        0|off|no|false) echo "0"; return 0 ;;
        *) return 1 ;;
    esac
}

qs_card_menu() {
    local _id
    _id=$(qs_normalize_id "$1")
    [ -z "$_id" ] && return 0

    # Initialize editable pre-filled defaults from current live router config
    load_config 2>/dev/null
    _qs_load_conf_cache
    local _lip
    _lip=$(get_dynamic_lan_ip)
    local _pfx="${_lip%.*}"
    [ -z "$_pfx" ] && _pfx="192.168.1"
    local _QS_MODIFIED=""

    local _srv_en
    _srv_en=$(_qs_cfg "SERVER_ENABLED" "0")
    local _LIVE_DH_ROUTING="" _LIVE_DH_PORT="" _LIVE_DH_ENDPOINT="" _LIVE_DH_GUARD="" _LIVE_DH_CLIENT=""
    local _raw_dh_rt
    _raw_dh_rt=$(_qs_cfg "SERVER_ROUTING" "")
    [ -n "$_raw_dh_rt" ] && _LIVE_DH_ROUTING=$(qs_normalize_dh_routing "$_raw_dh_rt")
    _LIVE_DH_PORT=$(_qs_cfg "SERVER_PORT" "")
    _LIVE_DH_ENDPOINT=$(_qs_cfg "SERVER_ENDPOINT" "")
    _LIVE_DH_GUARD=$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")
    if [ -s "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" ]; then
        _LIVE_DH_CLIENT=$(awk -F'|' 'NF>=2 && $1 !~ /^[[:space:]]*#/ {print $1; exit}' "${PATH_SERVER_DB:-/etc/wgopilot/server/clients.db}" 2>/dev/null)
    fi
    QS_DH_ROUTING="${_LIVE_DH_ROUTING:-lan_only}"
    QS_DH_PORT="${_LIVE_DH_PORT:-51821}"
    QS_DH_ENDPOINT="$_LIVE_DH_ENDPOINT"
    [ "$_srv_en" = "1" ] && [ -z "$_LIVE_DH_ENDPOINT" ] && _LIVE_DH_ENDPOINT="__auto__"
    QS_DH_GUARD=$([ "$_LIVE_DH_GUARD" = "1" ] && echo "1" || echo "1")
    QS_DH_CLIENT="${_LIVE_DH_CLIENT:-Phone-Travel}"

    local _LIVE_SH_CRON="" _LIVE_SH_RTT="" _LIVE_SH_LOSS="" _LIVE_SH_HS="" _LIVE_SH_EPWD="" _LIVE_SH_GATEMODE="" _LIVE_SH_BACKUP_CONF=""
    _LIVE_SH_CRON=$(awk '/autopilot\.sh/ && $0 !~ /^[[:space:]]*#/ {print $1" "$2" "$3" "$4" "$5; exit}' "${CRON_FILE:-/etc/crontabs/root}" 2>/dev/null)
    _LIVE_SH_RTT=$(_qs_cfg "MAX_RTT_MS" "")
    _LIVE_SH_LOSS=$(_qs_cfg "MAX_LOSS_PCT" "")
    _LIVE_SH_HS=$(_qs_cfg "HANDSHAKE_TIMEOUT" "")
    _LIVE_SH_EPWD=$(_qs_cfg "ENDPOINT_WATCHDOG" "")
    _LIVE_SH_GATEMODE=$(_qs_cfg "GATE_SELECT" "")
    _LIVE_SH_BACKUP_CONF=$(_qs_cfg "STANDBY_BACKUP_CONF" "$(_qs_cfg "STANDBY_CONF_FILE" "")")
    QS_SH_CRON="${_LIVE_SH_CRON:-*/2 * * * *}"
    QS_SH_RTT="$_LIVE_SH_RTT"
    [ "${QS_SH_RTT:-0}" -le 0 ] 2>/dev/null && QS_SH_RTT="250"
    QS_SH_LOSS="$_LIVE_SH_LOSS"
    [ "${QS_SH_LOSS:-0}" -le 0 ] 2>/dev/null && QS_SH_LOSS="15"
    QS_SH_HS="${_LIVE_SH_HS:-180}"
    QS_SH_EPWD="${_LIVE_SH_EPWD:-1}"
    [ "$QS_SH_EPWD" = "0" ] && QS_SH_EPWD="1"
    local _sh_def_gm="server"
    if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "${SERVER_GROUP:-standard}" = "standard" ]; then
        _sh_def_gm="pool"
    fi
    QS_SH_GATEMODE="${_LIVE_SH_GATEMODE:-$_sh_def_gm}"
    [ "$QS_SH_GATEMODE" = "manual" ] && QS_SH_GATEMODE="$_sh_def_gm"
    [ "$QS_SH_GATEMODE" = "pool" ] && [ "$_sh_def_gm" != "pool" ] && QS_SH_GATEMODE="server"
    QS_SH_BACKUP_CONF="$_LIVE_SH_BACKUP_CONF"

    local _LIVE_SB_HIJACK="" _LIVE_SB_DOT="" _LIVE_SB_IPV6="" _LIVE_SB_PACKS=""
    _LIVE_SB_HIJACK=$(_qs_cfg "DNS_HIJACK" "0")
    _LIVE_SB_DOT=$(_qs_cfg "BLOCK_DOT_DOH" "0")
    _LIVE_SB_IPV6=$(_qs_cfg "IPV6_MODE" "")
    if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
        local _ls_s=""
        grep -qiE "netflix\.com|nflxvideo\.net|disneyplus\.com|bamgrid\.com|primevideo\.com|hulu\.com|max\.com|peacocktv\.com|tubitv\.com|pluto\.tv|espn\.com" "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null && _ls_s="Strm"
        grep -qiE "chase\.com|bankofamerica\.com|wellsfargo\.com|citi\.com|capitalone\.com|americanexpress\.com|paypal\.com|venmo\.com|fidelity\.com|schwab\.com" "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null && _ls_s="${_ls_s:+${_ls_s}+}Bank"
        grep -qiE "zoom\.us|teams\.microsoft\.com|webex\.com" "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null && _ls_s="${_ls_s:+${_ls_s}+}Calls"
        if [ -z "$_ls_s" ]; then
            local _act_dcnt=$(grep -cvE '^[[:space:]]*(#|$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null | tr -dc '0-9')
            [ "${_act_dcnt:-0}" -gt 0 ] && _ls_s="Custom (${_act_dcnt})"
        fi
        _LIVE_SB_PACKS="$_ls_s"
    fi
    QS_SB_HIJACK="1"
    QS_SB_DOT="1"
    QS_SB_IPV6="${_LIVE_SB_IPV6:-block}"
    [ "$QS_SB_IPV6" = "native" ] && QS_SB_IPV6="block"
    QS_SB_PACK_STREAM="1"
    QS_SB_PACK_BANK="1"
    QS_SB_PACK_CALLS="1"
    QS_SB_CUSTOM=""

    local _LIVE_FS_MODE="" _LIVE_FS_HIJACK="" _LIVE_FS_DOT="" _LIVE_FS_SCHED=""
    _LIVE_FS_MODE=$(_qs_cfg "DNS_SHIELD_MODE" "off")
    _LIVE_FS_HIJACK=$(_qs_cfg "DNS_HIJACK" "0")
    _LIVE_FS_DOT=$(_qs_cfg "BLOCK_DOT_DOH" "0")
    _LIVE_FS_SCHED=$(_qs_cfg "FLIGHT_SCHEDULE_MODE" "")
    case "$_LIVE_FS_MODE" in
        family|ads|ads_malware) QS_FS_MODE="$_LIVE_FS_MODE" ;;
        *) QS_FS_MODE="family" ;;
    esac
    QS_FS_HIJACK="1"
    QS_FS_DOT="1"
    QS_FS_SCHED="${_LIVE_FS_SCHED:-off}"

    local _nconf_cm="${PATH_NOTIFY_CONF:-}"
    local _LIVE_OA_SERVICE="" _LIVE_OA_TARGET="" _LIVE_OA_THROTTLE="" _LIVE_OA_WANIP="" _LIVE_OA_TG_CHAT=""
    if [ -n "$_nconf_cm" ] && [ -f "$_nconf_cm" ]; then
        _qs_load_notify_cache "$_nconf_cm"
        _LIVE_OA_SERVICE=$(_qs_cfg "NOTIFY_SERVICE" "" "$_nconf_cm")
        _LIVE_OA_THROTTLE=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "" "$_nconf_cm")
        _LIVE_OA_TG_CHAT=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "" "$_nconf_cm")
    else
        _LIVE_OA_SERVICE=$(_qs_cfg "NOTIFY_SERVICE" "")
        _LIVE_OA_THROTTLE=$(_qs_cfg "NOTIFY_THROTTLE_MINUTES" "")
        _LIVE_OA_TG_CHAT=$(_qs_cfg "NOTIFY_TELEGRAM_CHAT_ID" "")
    fi
    _LIVE_OA_WANIP=$(_qs_cfg "REMOTE_GUARD_ENABLED" "0")
    QS_OA_SERVICE="${_LIVE_OA_SERVICE:-ntfy}"
    local _rnd
    _rnd=$(awk 'BEGIN{srand(); printf "%04d", int(1000+rand()*9000)}' 2>/dev/null || echo "4821")
    local _hslug
    _hslug=$(get_router_short_name | tr '[:upper:]' '[:lower:]' | tr -cd 'a-z0-9' | cut -c1-10)
    [ -z "$_hslug" ] && _hslug="home"
    case "$QS_OA_SERVICE" in
        discord)
            QS_OA_TARGET=""
            type vault_has_secret >/dev/null 2>&1 && vault_has_secret "notify_discord_webhook" && _LIVE_OA_TARGET="[vault]"
            ;;
        telegram)
            QS_OA_TARGET=""
            type vault_has_secret >/dev/null 2>&1 && vault_has_secret "notify_telegram_bot_token" && [ -n "$_LIVE_OA_TG_CHAT" ] && _LIVE_OA_TARGET="Vault:${_LIVE_OA_TG_CHAT}"
            ;;
        generic)
            _LIVE_OA_TARGET=$(_qs_cfg "NOTIFY_GENERIC_URL" "" "$_nconf_cm")
            QS_OA_TARGET="$_LIVE_OA_TARGET"
            ;;
        *)
            _LIVE_OA_TARGET=$(_qs_cfg "NOTIFY_NTFY_TOPIC" "" "$_nconf_cm")
            QS_OA_TARGET="${_LIVE_OA_TARGET:-wgopilot-${_hslug}-${_rnd}}"
            ;;
    esac
    QS_OA_TG_CHAT="$_LIVE_OA_TG_CHAT"
    QS_OA_THROTTLE="${_LIVE_OA_THROTTLE:-30}"
    QS_OA_WANIP="1"
    QS_OA_TEST="1"

    local _LIVE_RW_PORT="" _LIVE_RW_MTU="" _LIVE_RW_MSS="" _LIVE_RW_DOH="" _LIVE_RW_AWG=""
    _LIVE_RW_PORT=$(_qs_cfg "WG_ENDPOINT_PORT" "")
    _LIVE_RW_MTU=$(_qs_cfg "MTU" "" | tr -dc '0-9')
    _LIVE_RW_MSS=$(_qs_cfg "MTU_FIX" "")
    _LIVE_RW_DOH=$(_qs_cfg "DOH_BOOTSTRAP" "0")
    _LIVE_RW_AWG=$(_qs_cfg "AWG_PRESET" "")
    QS_RW_PORT="${_LIVE_RW_PORT:-443}"
    [ "$QS_RW_PORT" != "443" ] && [ "$QS_RW_PORT" != "53" ] && QS_RW_PORT="443"
    QS_RW_MTU="${_LIVE_RW_MTU:-1350}"
    [ "${QS_RW_MTU:-1350}" -gt 1380 ] && QS_RW_MTU="1350"
    QS_RW_MSS="1"
    QS_RW_DOH="1"
    QS_RW_AWG="${_LIVE_RW_AWG:-off}"

    local _LIVE_CN_IP="" _LIVE_CN_PORT="" _LIVE_CN_STEERING=""
    _LIVE_CN_IP=$(_qs_cfg "PORT_FORWARD_TARGET_IP" "")
    _LIVE_CN_PORT=$(_qs_cfg "PORT_FORWARD_TARGET_PORT" "")
    _LIVE_CN_STEERING=$(_qs_cfg "WORKLOAD_PROFILE" "")
    QS_CN_IP="${_LIVE_CN_IP:-${_pfx}.100}"
    QS_CN_PORT="${_LIVE_CN_PORT:-3074}"
    QS_CN_STEERING="gaming"

    local _LIVE_OV_FALLBACK="" _LIVE_OV_PROFILE="" _LIVE_OV_CREDS="0"
    _LIVE_OV_FALLBACK=$(_qs_cfg "OVPN_STEALTH_FALLBACK" "0")
    _LIVE_OV_PROFILE=$(_qs_cfg "OVPN_ACTIVE_PROFILE" "")
    if type vault_has_secret >/dev/null 2>&1 && vault_has_secret "ovpn_${PROVIDER:-nordvpn}_user"; then
        _LIVE_OV_CREDS="1"
    fi
    QS_OV_FALLBACK="1"
    QS_OV_PROFILE="$_LIVE_OV_PROFILE"
    QS_OV_USER=""
    QS_OV_PASS=""

    local _LIVE_DC_CAP="" _LIVE_DC_DAY="" _LIVE_DC_SAVER="" _LIVE_DC_WARN=""
    _LIVE_DC_CAP=$(_qs_cfg "DATA_CAP_GB" "")
    _LIVE_DC_DAY=$(_qs_cfg "BILLING_RESET_DAY" "")
    _LIVE_DC_SAVER=$(_qs_cfg "METERED_WAN_SAVER" "0")
    _LIVE_DC_WARN=$(_qs_cfg "DATA_CAP_WARN_PCT" "")
    QS_DC_CAP="$_LIVE_DC_CAP"
    [ "${QS_DC_CAP:-0}" -le 0 ] 2>/dev/null && QS_DC_CAP="1000"
    QS_DC_DAY="${_LIVE_DC_DAY:-1}"
    QS_DC_SAVER="1"
    QS_DC_WARN="$_LIVE_DC_WARN"
    [ "${QS_DC_WARN:-0}" -le 0 ] 2>/dev/null && QS_DC_WARN="80"

    while true; do
        clear_screen
        local _title _badge
        _title=$(qs_title_for "$_id")
        _badge=$(qs_badge_for "$_id")
        hr
        printf " %-30s %s\n" "$_title" "$_badge"
        hr
        echo " [=] Active on Router  [*] Recommended"
        echo " [!] Modified (Pending S to Apply)"
        hd

        case "$_id" in
            qs-dial-home)
                local _dh_ep_cur="${QS_DH_ENDPOINT:-__auto__}"
                printf " %s 1) Client Traffic : %s\n" "$(qs_field_mark 1 "$QS_DH_ROUTING" "$_LIVE_DH_ROUTING")" "$QS_DH_ROUTING"
                printf " %s 2) Server Port    : %s\n" "$(qs_field_mark 2 "$QS_DH_PORT" "$_LIVE_DH_PORT")" "$QS_DH_PORT"
                printf " %s 3) DDNS/Endpoint  : %s\n" "$(qs_field_mark 3 "$_dh_ep_cur" "$_LIVE_DH_ENDPOINT")" "$(printf '%.17s' "${QS_DH_ENDPOINT:-Auto WAN IP}")"
                printf " %s 4) 5m WAN Guard   : %s\n" "$(qs_field_mark 4 "$QS_DH_GUARD" "$_LIVE_DH_GUARD")" "$([ "$QS_DH_GUARD" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 5) First Peer     : %s\n" "$(qs_field_mark 5 "$QS_DH_CLIENT" "$_LIVE_DH_CLIENT")" "$(printf '%.17s' "$QS_DH_CLIENT")"
                ;;
            qs-self-healing)
                printf " %s 1) Check Interval : %s\n" "$(qs_field_mark 1 "$QS_SH_CRON" "$_LIVE_SH_CRON")" "$(printf '%.17s' "$QS_SH_CRON")"
                printf " %s 2) Max Ping (ms)  : %s ms\n" "$(qs_field_mark 2 "$QS_SH_RTT" "$_LIVE_SH_RTT")" "$QS_SH_RTT"
                printf " %s 3) Max Loss (%%)   : %s%%\n" "$(qs_field_mark 3 "$QS_SH_LOSS" "$_LIVE_SH_LOSS")" "$QS_SH_LOSS"
                printf " %s 4) Handshake Lim  : %ss\n" "$(qs_field_mark 4 "$QS_SH_HS" "$_LIVE_SH_HS")" "$QS_SH_HS"
                printf " %s 5) Endpoint Watch : %s\n" "$(qs_field_mark 5 "$QS_SH_EPWD" "$_LIVE_SH_EPWD")" "$([ "$QS_SH_EPWD" = "1" ] && echo "ON" || echo "OFF")"
                if is_provider_automated; then
                    printf " %s 6) Failover Mode  : %s\n" "$(qs_field_mark 6 "$QS_SH_GATEMODE" "$_LIVE_SH_GATEMODE")" "$QS_SH_GATEMODE"
                else
                    printf " %s 6) Backup .conf   : %s\n" "$(qs_field_mark 6 "$QS_SH_BACKUP_CONF" "$_LIVE_SH_BACKUP_CONF")" "$(basename "${QS_SH_BACKUP_CONF:-Auto}" | cut -c1-17)"
                fi
                ;;
            qs-streaming-bypass)
                local _sb_p_cur
                _sb_p_cur=$(qs_sb_packs_summary)
                printf " %s 1) Port 53 Hijack : %s\n" "$(qs_field_mark 1 "$QS_SB_HIJACK" "$_LIVE_SB_HIJACK")" "$([ "$QS_SB_HIJACK" = "1" ] && echo "ON (Smart-TV)" || echo "OFF")"
                printf " %s 2) DoT/DoH Shield : %s\n" "$(qs_field_mark 2 "$QS_SB_DOT" "$_LIVE_SB_DOT")" "$([ "$QS_SB_DOT" = "1" ] && echo "ON (:853/DoH)" || echo "OFF")"
                printf " %s 3) IPv6 Policy    : %s\n" "$(qs_field_mark 3 "$QS_SB_IPV6" "$_LIVE_SB_IPV6")" "$QS_SB_IPV6"
                printf " %s 4) Domain Packs   : %s\n" "$(qs_field_mark 4 "$_sb_p_cur" "$_LIVE_SB_PACKS")" "$_sb_p_cur"
                printf " %s 5) Custom Domains : %s\n" "$(qs_field_mark 5 "${QS_SB_CUSTOM:-None}" "")" "$(printf '%.17s' "${QS_SB_CUSTOM:-None}")"
                ;;
            qs-family-shield)
                printf " %s 1) Blocklist Mode : %s\n" "$(qs_field_mark 1 "$QS_FS_MODE" "$_LIVE_FS_MODE")" "$QS_FS_MODE"
                printf " %s 2) Port 53 Lock   : %s\n" "$(qs_field_mark 2 "$QS_FS_HIJACK" "$_LIVE_FS_HIJACK")" "$([ "$QS_FS_HIJACK" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 3) Block DoT/DoH  : %s\n" "$(qs_field_mark 3 "$QS_FS_DOT" "$_LIVE_FS_DOT")" "$([ "$QS_FS_DOT" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 4) Daily Schedule : %s\n" "$(qs_field_mark 4 "$QS_FS_SCHED" "$_LIVE_FS_SCHED")" "$QS_FS_SCHED"
                ;;
            qs-outage-alerts)
                printf " %s 1) Push Service   : %s\n" "$(qs_field_mark 1 "$QS_OA_SERVICE" "$_LIVE_OA_SERVICE")" "$QS_OA_SERVICE"
                if [ "$QS_OA_SERVICE" = "telegram" ]; then
                    local _tg_st="None" _tg_cur_sig=""
                    if [ -n "$QS_OA_TARGET" ]; then
                        _tg_st="Pending"
                        _tg_cur_sig="Pending:${QS_OA_TG_CHAT}"
                    elif type vault_has_secret >/dev/null 2>&1 && vault_has_secret "notify_telegram_bot_token"; then
                        _tg_st="Vault"
                        _tg_cur_sig="Vault:${QS_OA_TG_CHAT}"
                    fi
                    printf " %s 2) Bot/Chat ID    : %s/%s\n" "$(qs_field_mark 2 "$_tg_cur_sig" "$_LIVE_OA_TARGET")" "$_tg_st" "$(printf '%.9s' "${QS_OA_TG_CHAT:-Unset}")"
                else
                    local _oa_t_cur="${QS_OA_TARGET:-[vault]}"
                    printf " %s 2) Topic / Target : %s\n" "$(qs_field_mark 2 "$_oa_t_cur" "$_LIVE_OA_TARGET")" "$(printf '%.17s' "${QS_OA_TARGET:-Vault/Unset}")"
                fi
                printf " %s 3) Cooldown (Min) : %s min\n" "$(qs_field_mark 3 "$QS_OA_THROTTLE" "$_LIVE_OA_THROTTLE")" "$QS_OA_THROTTLE"
                printf " %s 4) 5m WAN Alert   : %s\n" "$(qs_field_mark 4 "$QS_OA_WANIP" "$_LIVE_OA_WANIP")" "$([ "$QS_OA_WANIP" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 5) Test Alert     : %s\n" "$(qs_field_mark 5 "$QS_OA_TEST" "")" "$([ "$QS_OA_TEST" = "1" ] && echo "Send" || echo "Skip")"
                ;;
            qs-restricted-wifi)
                printf " %s 1) Endpoint Port  : UDP :%s\n" "$(qs_field_mark 1 "$QS_RW_PORT" "$_LIVE_RW_PORT")" "$QS_RW_PORT"
                printf " %s 2) Safe MTU       : %s bytes\n" "$(qs_field_mark 2 "$QS_RW_MTU" "$_LIVE_RW_MTU")" "$QS_RW_MTU"
                printf " %s 3) TCP MSS Clamp  : %s\n" "$(qs_field_mark 3 "$QS_RW_MSS" "$_LIVE_RW_MSS")" "$([ "$QS_RW_MSS" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 4) DoH Bootstrap  : %s\n" "$(qs_field_mark 4 "$QS_RW_DOH" "$_LIVE_RW_DOH")" "$([ "$QS_RW_DOH" = "1" ] && echo "ON (:443)" || echo "OFF")"
                printf " %s 5) Anti-DPI AWG   : %s\n" "$(qs_field_mark 5 "$QS_RW_AWG" "$_LIVE_RW_AWG")" "$QS_RW_AWG"
                ;;
            qs-console-nat)
                printf " %s 1) Console/PC IP  : %s\n" "$(qs_field_mark 1 "$QS_CN_IP" "$_LIVE_CN_IP")" "$QS_CN_IP"
                printf " %s 2) Target Port    : %s\n" "$(qs_field_mark 2 "$QS_CN_PORT" "$_LIVE_CN_PORT")" "$QS_CN_PORT"
                printf " %s 3) CPU Profile    : %s\n" "$(qs_field_mark 3 "$QS_CN_STEERING" "$_LIVE_CN_STEERING")" "$QS_CN_STEERING"
                ;;
            qs-ovpn-fallback)
                local _ov_st="Not Installed"
                command -v openvpn >/dev/null 2>&1 && _ov_st="Installed (Ready)"
                local _ov_c="Not Set" _ov_c_sig="0"
                if [ -n "$QS_OV_USER" ]; then
                    _ov_c="Pending Save"
                    _ov_c_sig="pending"
                elif [ "$_LIVE_OV_CREDS" = "1" ]; then
                    _ov_c="Stored in Vault"
                    _ov_c_sig="1"
                fi
                echo "  • OpenVPN Engine     : ${_ov_st}"
                printf " %s 1) TCP 443 Backup : %s\n" "$(qs_field_mark 1 "$QS_OV_FALLBACK" "$_LIVE_OV_FALLBACK")" "$([ "$QS_OV_FALLBACK" = "1" ] && echo "ON (Auto)" || echo "OFF")"
                printf " %s 2) .ovpn Profile  : %s\n" "$(qs_field_mark 2 "${QS_OV_PROFILE:-__none__}" "$_LIVE_OV_PROFILE")" "$(printf '%.17s' "${QS_OV_PROFILE:-Auto / None}")"
                printf " %s 3) Vault Creds    : %s\n" "$(qs_field_mark 3 "$_ov_c_sig" "$_LIVE_OV_CREDS")" "$_ov_c"
                ;;
            qs-datacap-saver)
                printf " %s 1) Monthly Cap    : %s GB\n" "$(qs_field_mark 1 "$QS_DC_CAP" "$_LIVE_DC_CAP")" "$QS_DC_CAP"
                printf " %s 2) Reset Day      : Day %s\n" "$(qs_field_mark 2 "$QS_DC_DAY" "$_LIVE_DC_DAY")" "$QS_DC_DAY"
                printf " %s 3) Low-Data Probe : %s\n" "$(qs_field_mark 3 "$QS_DC_SAVER" "$_LIVE_DC_SAVER")" "$([ "$QS_DC_SAVER" = "1" ] && echo "ON" || echo "OFF")"
                printf " %s 4) Quota Alert    : %s%%\n" "$(qs_field_mark 4 "$QS_DC_WARN" "$_LIVE_DC_WARN")" "$QS_DC_WARN"
                ;;
        esac

        hr
        echo "  S) 🚀 Apply Flight Wizard Settings"
        echo "  R) ↺  Reset Fields to Defaults"
        echo "  ?) ℹ️  Card Help   J) 🔗 Related Tools"
        echo "  0) ✕  Cancel / Close (No Changes)"
        [ "$WGOPILOT_CONTEXT" = "menu" ] && echo " 00) 🚪 Main Cockpit"
        hr
        local _max_f=6
        case "$_id" in
            qs-console-nat|qs-ovpn-fallback) _max_f=3 ;;
            qs-family-shield|qs-datacap-saver) _max_f=4 ;;
            qs-dial-home|qs-streaming-bypass|qs-outage-alerts|qs-restricted-wifi) _max_f=5 ;;
            qs-self-healing) _max_f=6 ;;
        esac
        printf "Option [S apply, 1-%s edit, R/?/J, 0/q]: " "$_max_f"
        local _ch=""
        if ! read_choice _ch; then return 0; fi
        case "$_ch" in
            00)
                if [ -n "$_QS_MODIFIED" ]; then
                    confirm_prompt "Discard unsaved wizard edits?" "n" || continue
                fi
                return 99
                ;;
            0|[qQ]|[cC]|cancel)
                if [ -n "$_QS_MODIFIED" ]; then
                    confirm_prompt "Discard unsaved wizard edits?" "n" || continue
                fi
                return 0
                ;;
            [sS]|setup|apply)
                echo ""
                if qs_apply_workflow "$_id"; then
                    qs_show_receipt_and_rollback
                else
                    pause "Press Enter to return..."
                fi
                return 0
                ;;
            [rR]|reset)
                _QS_MODIFIED=""
                QS_DH_ROUTING="lan_only"; QS_DH_PORT="51821"; QS_DH_ENDPOINT=""; QS_DH_GUARD="1"; QS_DH_CLIENT="Phone-Travel"
                local _rst_gm="server"
                if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "${SERVER_GROUP:-standard}" = "standard" ]; then
                    _rst_gm="pool"
                fi
                QS_SH_CRON="*/2 * * * *"; QS_SH_RTT="250"; QS_SH_LOSS="15"; QS_SH_HS="180"; QS_SH_EPWD="1"; QS_SH_GATEMODE="$_rst_gm"; QS_SH_BACKUP_CONF=""
                QS_SB_HIJACK="1"; QS_SB_DOT="1"; QS_SB_IPV6="block"; QS_SB_PACK_STREAM="1"; QS_SB_PACK_BANK="1"; QS_SB_PACK_CALLS="1"; QS_SB_CUSTOM=""
                QS_FS_MODE="family"; QS_FS_HIJACK="1"; QS_FS_DOT="1"; QS_FS_SCHED="off"
                QS_OA_SERVICE="ntfy"; QS_OA_TARGET="wgopilot-${_hslug}-${_rnd}"; QS_OA_TG_CHAT=""; QS_OA_THROTTLE="30"; QS_OA_WANIP="1"; QS_OA_TEST="1"
                QS_RW_PORT="443"; QS_RW_MTU="1350"; QS_RW_MSS="1"; QS_RW_DOH="1"; QS_RW_AWG="off"
                QS_CN_IP="${_pfx}.100"; QS_CN_PORT="3074"; QS_CN_STEERING="gaming"
                QS_OV_FALLBACK="1"; QS_OV_PROFILE="$_LIVE_OV_PROFILE"; QS_OV_USER=""; QS_OV_PASS=""
                QS_DC_CAP="1000"; QS_DC_DAY="1"; QS_DC_SAVER="1"; QS_DC_WARN="80"
                echo "✓ Fields reset to recommended defaults."
                sleep 1
                ;;
            \?|help|[hH])
                run_helper "$DOC_HELPER" "Flight Wizards Help" "quick_setup"
                ;;
            [jJ])
                related_tools_menu "$(qs_related_key_for "$_id")" "$_title"
                [ $? -eq 99 ] && return 99
                ;;
            1|2|3|4|5|6)
                if [ "$_ch" -gt "$_max_f" ] 2>/dev/null; then
                    echo "❌ Invalid field #${_ch} (valid: 1-${_max_f})."
                    sleep 1
                    continue
                fi
                case "${_id}:${_ch}" in
                    qs-dial-home:1)
                        echo "  1) lan_only (LAN + Split)"
                        echo "  2) full_tunnel (All Traffic)"
                        printf "Select [1-2 or mode]: "
                        local _nv=""
                        read_choice _nv || continue
                        case "$_nv" in
                            1|split|lan|lan_only) QS_DH_ROUTING="lan_only"; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            2|full|full_tunnel|vpn) QS_DH_ROUTING="full_tunnel"; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            *) echo "❌ Invalid routing mode (use 1 or 2)."; sleep 1 ;;
                        esac
                        ;;
                    qs-self-healing:5)
                        [ "$QS_SH_EPWD" = "1" ] && QS_SH_EPWD="0" || QS_SH_EPWD="1"
                        _QS_MODIFIED="${_QS_MODIFIED}:5:"
                        ;;
                    qs-self-healing:6)
                        if is_provider_automated; then
                            if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "${SERVER_GROUP:-standard}" = "standard" ]; then
                                printf "Failover mode [pool/server]: "
                                local _nv=""
                                read_choice _nv || continue
                                case "$_nv" in
                                    pool|server) QS_SH_GATEMODE="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:6:" ;;
                                    *) echo "❌ Enter pool or server."; sleep 1 ;;
                                esac
                            else
                                echo "ℹ️ Non-pool uses Standalone Server."
                                QS_SH_GATEMODE="server"
                                sleep 1
                            fi
                        else
                            local _prev_sb="$QS_SH_BACKUP_CONF"
                            qs_pick_backup_conf
                            [ "$QS_SH_BACKUP_CONF" != "$_prev_sb" ] && _QS_MODIFIED="${_QS_MODIFIED}:6:"
                        fi
                        ;;
                    qs-streaming-bypass:4)
                        local _prev_packs="${QS_SB_PACK_STREAM}|${QS_SB_PACK_BANK}|${QS_SB_PACK_CALLS}"
                        qs_edit_streaming_packs
                        [ "${QS_SB_PACK_STREAM}|${QS_SB_PACK_BANK}|${QS_SB_PACK_CALLS}" != "$_prev_packs" ] && _QS_MODIFIED="${_QS_MODIFIED}:4:"
                        ;;
                    qs-streaming-bypass:5)
                        printf "Custom domains (space/comma): "
                        local _nv=""
                        read_choice _nv || continue
                        QS_SB_CUSTOM="$_nv"
                        _QS_MODIFIED="${_QS_MODIFIED}:5:"
                        ;;
                    qs-outage-alerts:1)
                        echo "  1) ntfy   2) discord"
                        echo "  3) telegram  4) generic"
                        printf "Channel [1-4 or name]: "
                        local _nv=""
                        read_choice _nv || continue
                        case "$_nv" in
                            1|ntfy)     QS_OA_SERVICE="ntfy"; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            2|discord)  QS_OA_SERVICE="discord"; QS_OA_TARGET=""; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            3|telegram) QS_OA_SERVICE="telegram"; QS_OA_TARGET=""; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            4|generic)  QS_OA_SERVICE="generic"; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                            *) echo "❌ Choose 1-4 (ntfy/discord/telegram/generic)."; sleep 1 ;;
                        esac
                        ;;
                    qs-outage-alerts:2)
                        if [ "$QS_OA_SERVICE" = "telegram" ]; then
                            printf "Telegram Bot Token (Enter keep): "
                            local _t1="" _t2=""
                            qs_read_secret _t1 || continue
                            [ -n "$_t1" ] && QS_OA_TARGET="$_t1"
                            printf "Telegram Chat ID [%s]: " "${QS_OA_TG_CHAT:-none}"
                            read_choice _t2 || continue
                            [ -n "$_t2" ] && QS_OA_TG_CHAT="$_t2"
                            _QS_MODIFIED="${_QS_MODIFIED}:2:"
                        elif [ "$QS_OA_SERVICE" = "discord" ]; then
                            printf "Discord Webhook URL: "
                            local _dw=""
                            qs_read_secret _dw || continue
                            if [ -n "$_dw" ]; then
                                QS_OA_TARGET="$_dw"
                                _QS_MODIFIED="${_QS_MODIFIED}:2:"
                            fi
                        else
                            printf "Enter Topic / Webhook URL: "
                            local _nv=""
                            read_choice _nv || continue
                            if [ -n "$_nv" ]; then
                                QS_OA_TARGET="$_nv"
                                _QS_MODIFIED="${_QS_MODIFIED}:2:"
                            fi
                        fi
                        ;;
                    qs-outage-alerts:5)
                        [ "$QS_OA_TEST" = "1" ] && QS_OA_TEST="0" || QS_OA_TEST="1"
                        _QS_MODIFIED="${_QS_MODIFIED}:5:"
                        ;;
                    qs-restricted-wifi:5)
                        echo "  1) off    2) light (mobile_light)"
                        echo "  3) stealth (stealth_max)"
                        printf "AWG Preset [1-3 or name]: "
                        local _nv=""
                        read_choice _nv || continue
                        case "$_nv" in
                            1|off) QS_RW_AWG="off"; _QS_MODIFIED="${_QS_MODIFIED}:5:" ;;
                            2|light|mobile_light) QS_RW_AWG="light"; _QS_MODIFIED="${_QS_MODIFIED}:5:" ;;
                            3|stealth|stealth_max) QS_RW_AWG="stealth"; _QS_MODIFIED="${_QS_MODIFIED}:5:" ;;
                            dpi_balanced|balanced|moderate) QS_RW_AWG="dpi_balanced"; _QS_MODIFIED="${_QS_MODIFIED}:5:" ;;
                            *) echo "❌ Choose 1 (off), 2 (light), or 3 (stealth)."; sleep 1 ;;
                        esac
                        ;;
                    qs-console-nat:1)
                        local _prev_ip="$QS_CN_IP"
                        qs_pick_console_ip
                        if ! printf '%s' "$QS_CN_IP" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
                            echo "❌ Invalid IPv4 address."
                            QS_CN_IP="$_prev_ip"
                            sleep 1
                        else
                            _QS_MODIFIED="${_QS_MODIFIED}:1:"
                        fi
                        ;;
                    qs-ovpn-fallback:2)
                        local _prev_ovp="$QS_OV_PROFILE"
                        qs_pick_ovpn_profile
                        [ "$QS_OV_PROFILE" != "$_prev_ovp" ] && _QS_MODIFIED="${_QS_MODIFIED}:2:"
                        ;;
                    qs-ovpn-fallback:3)
                        printf "OpenVPN Username (0=skip): "
                        local _ou="" _op=""
                        read_choice _ou || continue
                        if [ -n "$_ou" ] && [ "$_ou" != "0" ]; then
                            printf "OpenVPN Password: "
                            qs_read_secret _op || continue
                            if [ -n "$_op" ]; then
                                QS_OV_USER="$_ou"
                                QS_OV_PASS="$_op"
                                _QS_MODIFIED="${_QS_MODIFIED}:3:"
                            fi
                        fi
                        ;;
                    qs-family-shield:4)
                        echo "  Modes: off / always / bedtime"
                        echo "         ($(format_cli_time "22:00-06:00"))"
                        printf "Schedule [%s]: " "$QS_FS_SCHED"
                        local _nv=""
                        read_choice _nv || continue
                        case "$_nv" in
                            off|bedtime|night|school|work|always)
                                QS_FS_SCHED="$_nv"
                                _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                ;;
                            *)
                                echo "❌ Enter off, bedtime, or always."
                                sleep 1
                                ;;
                        esac
                        ;;
                    qs-console-nat:3)
                        echo "  Presets: streaming, gaming, p2p,"
                        echo "           privacy, wholehome"
                        printf "Preset [%s]: " "$QS_CN_STEERING"
                        local _nv=""
                        read_choice _nv || continue
                        case "$_nv" in
                            streaming|gaming|p2p|privacy|wholehome)
                                QS_CN_STEERING="$_nv"
                                _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                ;;
                            *)
                                echo "❌ Use: streaming, gaming, p2p,"
                                echo "   privacy, or wholehome."
                                sleep 1
                                ;;
                        esac
                        ;;
                    *)
                        printf "Enter new value for field #%s: " "$_ch"
                        local _nv="" _bv=""
                        read_choice _nv || continue
                        [ -z "$_nv" ] && continue
                        case "${_id}:${_ch}" in
                            qs-dial-home:2)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 65535 ]; then
                                    QS_DH_PORT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Invalid UDP port (1-65535)."; sleep 1
                                fi
                                ;;
                            qs-dial-home:3)
                                QS_DH_ENDPOINT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                ;;
                            qs-dial-home:4)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_DH_GUARD="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-dial-home:5)
                                if printf '%s' "$_nv" | grep -qE '^[A-Za-z0-9._-]+$'; then
                                    QS_DH_CLIENT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:5:"
                                else
                                    echo "❌ Peer name: letters, numbers, - or _. "; sleep 1
                                fi
                                ;;
                            qs-self-healing:1)
                                if [ "$(printf '%s' "$_nv" | awk '{print NF}')" -eq 5 ]; then
                                    QS_SH_CRON="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:1:"
                                else
                                    echo "❌ Invalid 5-field cron expression."; sleep 1
                                fi
                                ;;
                            qs-self-healing:2)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 50 ] && [ "$_nv" -le 5000 ]; then
                                    QS_SH_RTT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Max Ping must be 50-5000 ms."; sleep 1
                                fi
                                ;;
                            qs-self-healing:3)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 100 ]; then
                                    QS_SH_LOSS="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                else
                                    echo "❌ Max Loss must be 1-100%."; sleep 1
                                fi
                                ;;
                            qs-self-healing:4)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 60 ] && [ "$_nv" -le 3600 ]; then
                                    QS_SH_HS="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                else
                                    echo "❌ Handshake limit must be 60-3600s."; sleep 1
                                fi
                                ;;
                            qs-streaming-bypass:1)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_SB_HIJACK="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:1:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-streaming-bypass:2)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_SB_DOT="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-streaming-bypass:3)
                                case "$_nv" in
                                    block|tunnel|native) QS_SB_IPV6="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:3:" ;;
                                    *) echo "❌ Enter block, tunnel, or native."; sleep 1 ;;
                                esac
                                ;;
                            qs-family-shield:1)
                                case "$_nv" in
                                    family|ads|ads_malware|off) QS_FS_MODE="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:1:" ;;
                                    *) echo "❌ Enter family, ads, or off."; sleep 1 ;;
                                esac
                                ;;
                            qs-family-shield:2)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_FS_HIJACK="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-family-shield:3)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_FS_DOT="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-outage-alerts:3)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 1440 ]; then
                                    QS_OA_THROTTLE="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                else
                                    echo "❌ Cooldown must be 1-1440 minutes."; sleep 1
                                fi
                                ;;
                            qs-outage-alerts:4)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_OA_WANIP="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-restricted-wifi:1)
                                if [ "$_nv" = "auto" ] || { printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 65535 ]; }; then
                                    QS_RW_PORT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:1:"
                                else
                                    echo "❌ Enter UDP port (1-65535) or auto."; sleep 1
                                fi
                                ;;
                            qs-restricted-wifi:2)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1200 ] && [ "$_nv" -le 1500 ]; then
                                    QS_RW_MTU="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ MTU must be 1200-1500 bytes."; sleep 1
                                fi
                                ;;
                            qs-restricted-wifi:3)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_RW_MSS="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-restricted-wifi:4)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_RW_DOH="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-console-nat:2)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 65535 ]; then
                                    QS_CN_PORT="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Invalid port (1-65535)."; sleep 1
                                fi
                                ;;
                            qs-console-nat:3)
                                case "$_nv" in
                                    streaming|gaming|p2p|privacy|wholehome) QS_CN_STEERING="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:3:" ;;
                                    *) echo "❌ Use: streaming, gaming, p2p,"
                                       echo "   privacy, or wholehome."; sleep 1 ;;
                                esac
                                ;;
                            qs-ovpn-fallback:1)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_OV_FALLBACK="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:1:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-datacap-saver:1)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 100000 ]; then
                                    QS_DC_CAP="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:1:"
                                else
                                    echo "❌ Monthly cap must be 1-100000 GB."; sleep 1
                                fi
                                ;;
                            qs-datacap-saver:2)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 31 ]; then
                                    QS_DC_DAY="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:2:"
                                else
                                    echo "❌ Reset day must be 1-31."; sleep 1
                                fi
                                ;;
                            qs-datacap-saver:3)
                                if _bv=$(qs_norm_bool "$_nv"); then
                                    QS_DC_SAVER="$_bv"; _QS_MODIFIED="${_QS_MODIFIED}:3:"
                                else
                                    echo "❌ Enter 1 (ON) or 0 (OFF)."; sleep 1
                                fi
                                ;;
                            qs-datacap-saver:4)
                                if printf '%s' "$_nv" | grep -qE '^[0-9]+$' && [ "$_nv" -ge 1 ] && [ "$_nv" -le 100 ]; then
                                    QS_DC_WARN="$_nv"; _QS_MODIFIED="${_QS_MODIFIED}:4:"
                                else
                                    echo "❌ Quota alert must be 1-100%."; sleep 1
                                fi
                                ;;
                        esac
                        ;;
                esac
                ;;
            "") continue ;;
            [0-9]*)
                echo "❌ Invalid field #${_ch} (valid: 1-${_max_f})."
                sleep 1
                ;;
        esac
    done
}

qs_print_status() {
    hr
    echo "    🚀 FLIGHT WIZARDS STATUS (ALL 9) 🚀   "
    hr
    local _idx=0 _id
    for _id in qs-streaming-bypass qs-self-healing qs-family-shield qs-dial-home qs-outage-alerts qs-restricted-wifi qs-ovpn-fallback qs-console-nat qs-datacap-saver; do
        _idx=$((_idx + 1))
        printf " %d) %-28s %s\n" "$_idx" "$(qs_title_for "$_id")" "$(qs_badge_for "$_id")"
    done
    hd
    echo " Apply: wgopilot -fw apply <1-10>"
    echo " Menu : wgopilot -fw (or Cockpit Opt 4)"
    hr
}

qs_main_menu() {
    export WGOPILOT_DEPTH=1
    while true; do
        clear_screen
        local _disc
        _disc=$(get_config_value "DISCREET_MODE" "0")
        hr
        if [ "$_disc" = "1" ]; then
            echo "   🚀  GATEWAY FLIGHT WIZARDS (10) 🚀     "
        else
            echo "   🚀  FLIGHT WIZARDS (10 GUIDED) 🚀      "
        fi
        hr
        echo "📍 Cockpit > Flight Wizards"
        hd
        echo "  P) 🧭 3-Step First-Flight Wizard ▸"
        hd
        echo "  1) 📺 Streaming TVs & Banking $(qs_badge_for qs-streaming-bypass)"
        echo "  2) ✈️  Auto-Fix Drops & Speed  $(qs_badge_for qs-self-healing)"
        echo "  3) 🛡️  Block Ads & Malware     $(qs_badge_for qs-family-shield)"
        echo "  4) 🏠 Connect Back Home       $(qs_badge_for qs-dial-home)"
        echo "  5) 🔔 Drop & Outage Alerts    $(qs_badge_for qs-outage-alerts)"
        echo "  6) 🏨 Hotel & Public Wi-Fi    $(qs_badge_for qs-restricted-wifi)"
        echo "  7) 🛟 Bypass Blocked Wi-Fi    $(qs_badge_for qs-ovpn-fallback)"
        echo "  8) 🎮 Fix Console Strict NAT  $(qs_badge_for qs-console-nat)"
        echo "  9) 📶 Cellular Data-Cap Saver $(qs_badge_for qs-datacap-saver)"
        if [ -s "$QS_RECEIPT_FILE" ]; then
            hd
            echo "  R) ↩️  Last Wizard Receipt / Rollback"
        fi
        hd
        echo "  ?) ℹ️  Help & Guide  J) 🔗 Related Tools"
        echo "  0) $(get_menu_exit_label)"
        hr
        if [ -s "$QS_RECEIPT_FILE" ]; then
            printf "Select [0/q back, P, 1-9, R, ?, J]: "
        else
            printf "Select [0/q back, P, 1-9, ?, J]: "
        fi
        local _opt=""
        if ! read_choice _opt; then export WGOPILOT_DEPTH=0; return 0; fi
        case "$_opt" in
            [pP]|provider|wizard|first-flight)
                qs_provider_first_flight_wizard
                [ $? -eq 99 ] && { export WGOPILOT_DEPTH=0; return 99; }
                ;;
            [rR]|receipt|rollback)
                qs_show_receipt_and_rollback
                ;;
            1|2|3|4|5|6|7|8|9)
                qs_card_menu "$_opt"
                [ $? -eq 99 ] && { export WGOPILOT_DEPTH=0; return 99; }
                ;;
            \?|help|[hH])
                run_helper "$DOC_HELPER" "Flight Wizards Help" "quick_setup"
                ;;
            [jJ])
                related_tools_menu "quick-setup" "Flight Wizards"
                [ $? -eq 99 ] && { export WGOPILOT_DEPTH=0; return 99; }
                ;;
            00) export WGOPILOT_DEPTH=0; return 99 ;;
            0|[qQ]|[bB]|back) export WGOPILOT_DEPTH=0; return 0 ;;
            *) ;;
        esac
    done
}

case "$1" in
    --status|status)
        qs_print_status
        exit 0
        ;;
    --apply|apply)
        shift
        if [ -z "$1" ]; then
            echo "Usage: wgopilot -fw apply <1-9|slug>"
            echo "Slugs: streaming-bypass, self-healing,"
            echo "  family-shield, dial-home,"
            echo "  outage-alerts, restricted-wifi,"
            echo "  ovpn-fallback, console-nat,"
            echo "  datacap-saver"
            exit 1
        fi
        qs_apply_workflow "$1"
        exit $?
        ;;
    --receipt|receipt|--rollback|rollback)
        if is_interactive_tty; then
            qs_show_receipt_and_rollback
            exit $?
        elif [ -s "$QS_RECEIPT_FILE" ]; then
            cat "$QS_RECEIPT_FILE"
            exit 0
        else
            echo "No wizard receipt found."
            exit 1
        fi
        ;;
    --menu|menu|"")
        if is_interactive_tty; then
            qs_main_menu
            exit $?
        else
            qs_print_status
            exit 0
        fi
        ;;
    *)
        _norm=$(qs_normalize_id "$1")
        if [ -n "$_norm" ]; then
            if [ "$2" = "--apply" ] || [ "$2" = "apply" ] || ! is_interactive_tty; then
                qs_apply_workflow "$_norm"
                exit $?
            else
                qs_card_menu "$_norm"
                exit $?
            fi
        fi
        echo "Usage: wgopilot -fw [status|apply <1-9|slug>]"
        exit 1
        ;;
esac
