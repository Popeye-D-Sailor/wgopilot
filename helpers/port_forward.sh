#!/bin/sh
# ==============================================================================
# Helper: Port Forwarding Automation Engine (NAT-PMP & Dynamic DNAT)
# Manages dynamic VPN port forwarding, lease renewal keep-alive,
# and OpenWrt firewall redirection (DNAT) to LAN client devices.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

PF_STATE_FILE="/tmp/wgopilot_port_forward"
PF_LOG_FILE="/tmp/wgopilot_port_forward.log"
PF_LOCK_FILE="/tmp/wgopilot_port_forward.lock"

_PF_REFRESH_LOCK_HELD=0
_PF_PREV_TRAPS=""
_pf_release_refresh_lock() {
    if [ "${_PF_REFRESH_LOCK_HELD:-0}" = "1" ]; then
        type release_file_lock >/dev/null 2>&1 && release_file_lock "pf_refresh"
        _PF_REFRESH_LOCK_HELD=0
    fi
}
_pf_on_refresh_signal() {
    local _rc="${1:-143}" _saved="$_PF_PREV_TRAPS"
    _pf_release_refresh_lock
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    exit "$_rc"
}
_pf_arm_refresh_trap() {
    _PF_PREV_TRAPS=$(trap 2>/dev/null)
    _PF_REFRESH_LOCK_HELD=1
    trap '_pf_release_refresh_lock' EXIT
    trap '_pf_on_refresh_signal 130' INT
    trap '_pf_on_refresh_signal 143' TERM
    trap '_pf_on_refresh_signal 129' HUP
}
_pf_restore_refresh_trap() {
    local _saved="$_PF_PREV_TRAPS"
    _pf_release_refresh_lock
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    _PF_PREV_TRAPS=""
}

# Log event with timestamp
log_pf_event() {
    local msg="$1"
    local now
    now=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    mkdir -p /tmp 2>/dev/null
    echo "[${now}] ${msg}" >> "$PF_LOG_FILE" 2>/dev/null
    trim_log_file "$PF_LOG_FILE" 120 100
}

_pf_normalize_prov() {
    local _p
    _p=$(printf '%s' "${1:-nordvpn}" | tr 'A-Z' 'a-z')
    case "$_p" in
        manual|static) echo "custom" ;;
        *) echo "$_p" ;;
    esac
}

detect_vpn_gateway() {
    local iface="${INTERFACE:-wgopilot}"
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
    fi
    local gw=""

    # 1. Config override
    gw=$(get_config_value "PORT_FORWARD_GATEWAY")
    [ -n "$gw" ] && echo "$gw" && return 0

    # 2. Provider specific defaults
    local prov
    prov=$(_pf_normalize_prov "${PROVIDER:-nordvpn}")
    if [ "$(provider_cap "$prov" needs_key_registration "0")" = "1" ]; then
        if [ -s /tmp/pia_server_vip ]; then
            local _svip
            _svip=$(head -n1 /tmp/pia_server_vip 2>/dev/null | tr -d '\r\n ')
            if echo "$_svip" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
                echo "$_svip"
                return 0
            fi
        fi
        local _if_ip_kr
        _if_ip_kr=$(ip -4 addr show dev "$iface" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1)
        if [ -n "$_if_ip_kr" ]; then
            echo "$_if_ip_kr" | awk -F'.' 'NF==4 {print $1"."$2".0.1"}'
            return 0
        fi
    fi
    if [ "$prov" != "custom" ] && [ "$(provider_cap "$prov" supports_port_forwarding "0")" = "1" ] && [ "$(provider_cap "$prov" needs_key_registration "0")" != "1" ]; then
        local if_ip
        if_ip=$(ip -4 addr show dev "$iface" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1)
        if [ -n "$if_ip" ]; then
            local base_ip
            base_ip=$(echo "$if_ip" | awk -F'.' '{print $1"."$2"."$3".1"}')
            echo "${base_ip:-10.2.0.1}"
            return 0
        fi
        local def_cip def_gw=""
        def_cip=$(provider_cap "$prov" get_default_client_ip "")
        if [ -n "$def_cip" ]; then
            def_gw=$(echo "${def_cip%%/*}" | awk -F'.' 'NF==4 {print $1"."$2"."$3".1"}')
        fi
        echo "${def_gw:-10.2.0.1}"
        return 0
    fi

    # 3. Dynamic kernel route lookup for the WireGuard interface
    gw=$(ip route show dev "$iface" 2>/dev/null | grep 'via' | awk '{print $3}' | head -n1)
    if [ -n "$gw" ]; then
        echo "$gw"
        return 0
    fi

    # 4. Fallback from interface IPv4 address
    local if_ip
    if_ip=$(ip -4 addr show dev "$iface" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1)
    if [ -n "$if_ip" ]; then
        echo "$if_ip" | awk -F'.' '{print $1"."$2"."$3".1"}'
        return 0
    fi

    echo "10.2.0.1"
}

# Request port mapping via NAT-PMP (RFC 6886)
request_port_natpmp() {
    local gw="$1"
    [ -z "$gw" ] && gw=$(detect_vpn_gateway)

    if ! command -v natpmpc >/dev/null 2>&1; then
        echo "ERR_NO_NATPMPC|natpmpc package is not installed."
        return 1
    fi

    # Request UDP mapping for 60 seconds (bounded timeout to prevent daemon hangs)
    local udp_out
    udp_out=$(run_with_timeout 10 natpmpc -a 1 0 udp 60 -g "$gw" 2>&1)

    local mapped_port
    mapped_port=$(echo "$udp_out" | awk '/Mapped public port/ {print $4}' | head -n1 | tr -dc '0-9')

    if [ -z "$mapped_port" ] || [ "$mapped_port" -le 0 ] 2>/dev/null; then
        local err_msg
        err_msg=$(echo "$udp_out" | grep -iE 'error|refused|cannot|failed|timeout' | head -n1)
        echo "FAIL|${err_msg:-Failed to map port on gateway $gw}"
        return 2
    fi

    # Request TCP mapping for 60 seconds matching the mapped UDP public port
    run_with_timeout 10 natpmpc -a 1 "$mapped_port" tcp 60 -g "$gw" >/dev/null 2>&1 || run_with_timeout 10 natpmpc -a 1 0 tcp 60 -g "$gw" >/dev/null 2>&1

    echo "SUCCESS|${mapped_port}|${gw}"
    return 0
}

_pf_urlencode() {
    printf '%s' "$1" | tr -d '\r\n' | awk '
    BEGIN {
        for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i
    }
    {
        out = ""
        n = length($0)
        for (i = 1; i <= n; i++) {
            c = substr($0, i, 1)
            if (c ~ /^[A-Za-z0-9_.~-]$/) out = out c
            else out = out sprintf("%%%02X", ord[c])
        }
        print out
    }'
}

# Request port mapping via PIA HTTP REST API (port 19999)
request_port_pia() {
    local gw="$1"
    [ -z "$gw" ] && gw=$(detect_vpn_gateway)
    if ! command -v curl >/dev/null 2>&1; then
        echo "ERR_NO_CURL|curl package is required for PIA port forwarding (HTTPS API on port 19999). Install curl and retry."
        return 1
    fi
    local pia_cache="/tmp/pia_pf_sig.cache"

    local _pf_curl_url
    # Fast path: reuse cached payload & signature for the same gateway IP when renewing lease
    if [ -f "$pia_cache" ]; then
        local c_gw c_port c_pay c_sig
        c_gw=$(grep '^PIA_GW=' "$pia_cache" 2>/dev/null | cut -d'=' -f2-)
        c_port=$(grep '^PIA_PORT=' "$pia_cache" 2>/dev/null | cut -d'=' -f2-)
        c_pay=$(grep '^PIA_PAYLOAD=' "$pia_cache" 2>/dev/null | cut -d'=' -f2-)
        c_sig=$(grep '^PIA_SIGNATURE=' "$pia_cache" 2>/dev/null | cut -d'=' -f2-)
        if [ "$c_gw" = "$gw" ] && [ -n "$c_port" ] && [ -n "$c_pay" ] && [ -n "$c_sig" ]; then
            local enc_pay enc_s bind_r
            enc_pay=$(printf '%s' "$c_pay" | sed 's/+/%2B/g; s/\//%2F/g; s/=/%3D/g')
            enc_s=$(printf '%s' "$c_sig" | sed 's/+/%2B/g; s/\//%2F/g; s/=/%3D/g')
            _pf_curl_url=$(printf 'https://%s:19999/bindPort?payload=%s&signature=%s' "$gw" "$enc_pay" "$enc_s" | tr -d '"\\\r\n')
            bind_r=$(printf 'url = "%s"\n' "$_pf_curl_url" | curl -s -k --connect-timeout 5 -m 10 -K - 2>/dev/null)
            unset -v _pf_curl_url c_pay c_sig enc_pay enc_s
            if [ -n "$bind_r" ] && echo "$bind_r" | grep -qE '"status"[[:space:]]*:[[:space:]]*"OK"'; then
                echo "SUCCESS|${c_port}|${gw}"
                unset -v bind_r c_gw c_port
                return 0
            fi
            unset -v bind_r
        fi
        unset -v c_gw c_port c_pay c_sig
    fi

    local token=""
    [ -f /tmp/pia_token ] && token=$(cat /tmp/pia_token 2>/dev/null)
    [ -z "$token" ] && [ -f /etc/wgopilot/pia_token ] && token=$(cat /etc/wgopilot/pia_token 2>/dev/null)
    if [ -z "$token" ] && type vault_get_secret >/dev/null 2>&1; then
        token=$(vault_get_secret "pia_token" 2>/dev/null)
        case "$token" in
            *:*)
                if [ -f "${PROVIDERS_DIR}/pia.sh" ]; then
                    token=$(WGOPILOT_SECRET_PAYLOAD="$token" sh "${PROVIDERS_DIR}/pia.sh" fetch_auth_token "@env" 2>/dev/null | tail -n1)
                fi
                ;;
        esac
    fi
    if [ -z "$token" ]; then
        unset -v token
        echo "ERR_NO_TOKEN|PIA token missing. Please re-authenticate."
        return 1
    fi

    # Step 1: getSignature (with automatic Vault token refresh if cached token expired)
    local sig_resp enc_tok
    enc_tok=$(_pf_urlencode "$token")
    _pf_curl_url=$(printf 'https://%s:19999/getSignature?token=%s' "$gw" "$enc_tok" | tr -d '"\\\r\n')
    sig_resp=$(printf 'url = "%s"\n' "$_pf_curl_url" | curl -s -k --connect-timeout 5 -m 10 -K - 2>/dev/null)
    unset -v _pf_curl_url
    if [ -z "$sig_resp" ] || ! echo "$sig_resp" | grep -qE '"status"[[:space:]]*:[[:space:]]*"OK"'; then
        if type vault_get_secret >/dev/null 2>&1; then
            local v_sec
            v_sec=$(vault_get_secret "pia_token" 2>/dev/null)
            case "$v_sec" in
                *:*)
                    if [ -f "${PROVIDERS_DIR}/pia.sh" ]; then
                        local fresh_tok
                        fresh_tok=$(WGOPILOT_SECRET_PAYLOAD="$v_sec" sh "${PROVIDERS_DIR}/pia.sh" fetch_auth_token "@env" 2>/dev/null | tail -n1)
                        if [ -n "$fresh_tok" ]; then
                            token="$fresh_tok"
                            local _pt_tmp="/tmp/pia_token.tmp.$$"
                            ( umask 077; printf '%s\n' "$token" > "$_pt_tmp" ) 2>/dev/null
                            if [ -s "$_pt_tmp" ]; then
                                chmod 600 "$_pt_tmp" 2>/dev/null
                                mv -f "$_pt_tmp" /tmp/pia_token 2>/dev/null || rm -f "$_pt_tmp" 2>/dev/null
                                chmod 600 /tmp/pia_token 2>/dev/null
                            else
                                rm -f "$_pt_tmp" 2>/dev/null
                            fi
                            enc_tok=$(_pf_urlencode "$token")
                            _pf_curl_url=$(printf 'https://%s:19999/getSignature?token=%s' "$gw" "$enc_tok" | tr -d '"\\\r\n')
                            sig_resp=$(printf 'url = "%s"\n' "$_pf_curl_url" | curl -s -k --connect-timeout 5 -m 10 -K - 2>/dev/null)
                            unset -v _pf_curl_url
                        fi
                        unset -v fresh_tok
                    fi
                    ;;
            esac
            unset -v v_sec
        fi
    fi
    unset -v token enc_tok
    if [ -z "$sig_resp" ] || ! echo "$sig_resp" | grep -qE '"status"[[:space:]]*:[[:space:]]*"OK"'; then
        unset -v sig_resp
        echo "FAIL|PIA getSignature failed on ${gw}:19999"
        return 2
    fi

    local payload signature
    payload=$(echo "$sig_resp" | jsonfilter -e '$.payload' 2>/dev/null)
    signature=$(echo "$sig_resp" | jsonfilter -e '$.signature' 2>/dev/null)
    unset -v sig_resp
    if [ -z "$payload" ] || [ -z "$signature" ]; then
        unset -v payload signature
        echo "FAIL|Invalid signature payload from PIA gateway"
        return 2
    fi

    # Extract port from payload (payload is base64 encoded JSON {"port":...})
    local decoded_payload=""
    if command -v b64_decode >/dev/null 2>&1; then
        decoded_payload=$(printf '%s' "$payload" | b64_decode 2>/dev/null)
    elif command -v openssl >/dev/null 2>&1; then
        decoded_payload=$(printf '%s\n' "$payload" | openssl base64 -d -A 2>/dev/null)
    elif command -v ucode >/dev/null 2>&1; then
        decoded_payload=$(ucode -e 'print(b64dec(ARGV[0]) || "")' "$payload" 2>/dev/null)
    fi
    local mapped_port
    mapped_port=$(echo "$decoded_payload" | jsonfilter -e '$.port' 2>/dev/null)
    [ -z "$mapped_port" ] && mapped_port=$(echo "$decoded_payload" | grep -o '"port":[0-9]*' | cut -d':' -f2)

    # Step 2: bindPort
    local enc_payload enc_sig
    enc_payload=$(printf '%s' "$payload" | sed 's/+/%2B/g; s/\//%2F/g; s/=/%3D/g')
    enc_sig=$(printf '%s' "$signature" | sed 's/+/%2B/g; s/\//%2F/g; s/=/%3D/g')
    local bind_resp
    _pf_curl_url=$(printf 'https://%s:19999/bindPort?payload=%s&signature=%s' "$gw" "$enc_payload" "$enc_sig" | tr -d '"\\\r\n')
    bind_resp=$(printf 'url = "%s"\n' "$_pf_curl_url" | curl -s -k --connect-timeout 5 -m 10 -K - 2>/dev/null)
    unset -v _pf_curl_url enc_payload enc_sig decoded_payload
    if [ -z "$bind_resp" ] || ! echo "$bind_resp" | grep -qE '"status"[[:space:]]*:[[:space:]]*"OK"'; then
        unset -v bind_resp payload signature
        echo "FAIL|PIA bindPort failed on ${gw}:19999"
        return 2
    fi
    unset -v bind_resp

    local _old_u=$(umask)
    umask 077
    local _pc_tmp="${pia_cache}.tmp.$$"
    cat << EOF > "$_pc_tmp"
PIA_GW=${gw}
PIA_PORT=${mapped_port}
PIA_PAYLOAD=${payload}
PIA_SIGNATURE=${signature}
EOF
    chmod 600 "$_pc_tmp" 2>/dev/null
    mv -f "$_pc_tmp" "$pia_cache" 2>/dev/null || rm -f "$_pc_tmp" 2>/dev/null
    chmod 600 "$pia_cache" 2>/dev/null
    umask "$_old_u"
    unset -v payload signature

    echo "SUCCESS|${mapped_port}|${gw}"
    return 0
}

# Apply firewall rule (DNAT to LAN client or ACCEPT on router)
apply_firewall_forward_rule() {
    local port="$1"
    local target_ip="$2"
    local target_port="$3"
    local proto="${4:-tcp udp}"

    [ -z "$port" ] && return 1

    # Remove existing VPN-Port-Forward rules (anonymous-section safe; see common.sh)
    fw_delete_sections '^VPN-Port-Forward$' >/dev/null

    local vpn_zone
    vpn_zone=$(detect_vpn_firewall_zone 2>/dev/null)
    vpn_zone="${vpn_zone:-wgopilot}"

    if [ -n "$target_ip" ]; then
        local lan_zone=$(detect_lan_firewall_zone 2>/dev/null)
        lan_zone="${lan_zone:-lan}"
        local rule_id
        rule_id=$(uci add firewall redirect)
        uci set firewall.${rule_id}.name="VPN-Port-Forward"
        uci set firewall.${rule_id}.src="$vpn_zone"
        uci set firewall.${rule_id}.proto="$proto"
        uci set firewall.${rule_id}.src_dport="$port"
        uci set firewall.${rule_id}.dest="$lan_zone"
        uci set firewall.${rule_id}.dest_ip="$target_ip"
        uci set firewall.${rule_id}.dest_port="${target_port:-$port}"
        uci set firewall.${rule_id}.target='DNAT'
        log_pf_event "Firewall DNAT applied: ${port} -> ${target_ip}:${target_port:-$port} (${proto})"
    else
        local rule_id
        rule_id=$(uci add firewall rule)
        uci set firewall.${rule_id}.name="VPN-Port-Forward"
        uci set firewall.${rule_id}.src="$vpn_zone"
        uci set firewall.${rule_id}.proto="$proto"
        uci set firewall.${rule_id}.dest_port="$port"
        uci set firewall.${rule_id}.target='ACCEPT'
        log_pf_event "Firewall ACCEPT applied: ${port} (Router local, ${proto})"
    fi

    commit_firewall
    return 0
}

clear_firewall_forward_rule() {
    local removed
    removed=$(fw_delete_sections '^VPN-Port-Forward$')
    if [ "${removed:-0}" -gt 0 ]; then
        commit_firewall
    fi
    rm -f "$PF_STATE_FILE" /tmp/pia_pf_sig.cache 2>/dev/null
    log_pf_event "Firewall port forward rules removed"
}

# Request and bind port
refresh_port_forward() {
    local silent="$1"
    if type acquire_file_lock >/dev/null 2>&1; then
        if ! acquire_file_lock "pf_refresh" 5; then
            [ "$silent" != "--silent" ] && echo "⏩ Port forward refresh already in progress."
            return 1
        fi
        _pf_arm_refresh_trap
    fi
    local _pf_rc=0
    _refresh_port_forward_impl "$@" || _pf_rc=$?
    [ "${_PF_REFRESH_LOCK_HELD:-0}" = "1" ] && _pf_restore_refresh_trap
    return "$_pf_rc"
}

_refresh_port_forward_impl() {
    local silent="$1"
    local iface="${INTERFACE:-wgopilot}"
    local is_ovpn=0
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
        is_ovpn=1
    fi

    # Verify tunnel is up
    if [ "$is_ovpn" != "1" ]; then
        local active_pk
        active_pk=$(uci -q get network.${iface}.public_key)
        [ -z "$active_pk" ] && active_pk=$(wg show ${iface} peers 2>/dev/null | head -n1)
        local diff
        diff=$(get_handshake_age "$active_pk" "$iface")
        local hs_limit
        hs_limit=$(get_handshake_timeout 2>/dev/null)
        hs_limit=${hs_limit:-180}

        if [ -z "$diff" ] || [ "$diff" -lt 0 ] || [ "$diff" -gt "$hs_limit" ]; then
            local retry_ok=0
            for _r in 1 2 3; do
                sleep 1
                [ -z "$active_pk" ] && active_pk=$(wg show ${iface} peers 2>/dev/null | head -n1)
                diff=$(get_handshake_age "$active_pk" "$iface")
                if [ -n "$diff" ] && [ "$diff" -ge 0 ] && [ "$diff" -le "$hs_limit" ]; then
                    retry_ok=1
                    break
                fi
            done
            if [ "$retry_ok" != "1" ]; then
                [ -f "$PF_STATE_FILE" ] && clear_firewall_forward_rule >/dev/null 2>&1
                [ "$silent" != "--silent" ] && echo "⚠️ Tunnel is down or stale (${diff:-0}s). Cannot request port forward."
                log_pf_event "Refresh skipped: tunnel down or stale (${diff:-0}s)"
                return 1
            fi
        fi
    fi

    local gw
    gw=$(detect_vpn_gateway)

    local prov
    prov=$(_pf_normalize_prov "${PROVIDER:-$(get_config_value "PROVIDER" "nordvpn")}")
    if [ "$(provider_cap "$prov" supports_port_forwarding "0")" != "1" ]; then
        [ -f "$PF_STATE_FILE" ] && clear_firewall_forward_rule >/dev/null 2>&1
        local _pf_disp
        _pf_disp=$(provider_cap "$prov" get_provider_name "$prov")
        [ "$silent" != "--silent" ] && echo "❌ ${_pf_disp} does not support dynamic port forwarding."
        log_pf_event "Port request rejected: provider ${prov} does not support port forwarding"
        return 3
    fi
    local res=""
    local proto_name="natpmp"
    if [ "$(provider_cap "$prov" needs_key_registration "0")" = "1" ]; then
        res=$(request_port_pia "$gw")
        proto_name="pia"
    else
        res=$(request_port_natpmp "$gw")
    fi
    local status="${res%%|*}"
    local _rest="${res#*|}"

    if [ "$status" = "SUCCESS" ]; then
        local new_port="${_rest%%|*}"
        local mapped_gw="${_rest#*|}"

        local prev_port=""
        [ -f "$PF_STATE_FILE" ] && prev_port=$(grep '^PORT=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2-)

        local target_ip="${PORT_FORWARD_TARGET_IP:-}"
        local target_port="${PORT_FORWARD_TARGET_PORT:-}"
        local proto="${PORT_FORWARD_PROTO:-tcp udp}"

        local now
        now=$(date +%s 2>/dev/null || echo 0)
        local expires=$((now + 60))

        # Write state file atomically
        local tmp_pf="${PF_STATE_FILE}.tmp.$$"
        cat << EOF > "$tmp_pf"
PORT=${new_port}
STATUS=active
GATEWAY=${mapped_gw}
PROTOCOL=${proto_name}
TARGET_IP=${target_ip}
TARGET_PORT=${target_port:-$new_port}
PROTO=${proto}
UPDATED=${now}
EXPIRES=${expires}
EOF
        chmod 600 "$tmp_pf" 2>/dev/null
        mv -f "$tmp_pf" "$PF_STATE_FILE" 2>/dev/null

        # Update firewall rule if port changed or initial run
        if [ "$new_port" != "$prev_port" ]; then
            apply_firewall_forward_rule "$new_port" "$target_ip" "$target_port" "$proto"
            log_pf_event "Port forward established: ${new_port} via ${mapped_gw}"
            type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "PORT_FORWARD" "Port forward active on ${new_port} (prev: ${prev_port:-none}) via ${mapped_gw}"
            type run_wgopilot_hook >/dev/null 2>&1 && run_wgopilot_hook "port-change" "$new_port" "${prev_port:-0}" "$target_ip"
            local n_h="${HELPERS_DIR}/notification_manager.sh"
            if [ -f "$n_h" ] && [ -n "$prev_port" ]; then
                ("$n_h" --dispatch "PORT_FORWARD" "${new_port}" "VPN public port changed from ${prev_port} to ${new_port}" &) >/dev/null 2>&1
            fi
        fi

        [ "$silent" != "--silent" ] && echo "✓ Port forward active: ${new_port} (Gateway: ${mapped_gw})"
        return 0
    else
        if [ -f "$PF_STATE_FILE" ]; then
            local prev_exp now_s prev_port
            prev_port=$(grep '^PORT=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2- | tr -dc '0-9')
            prev_exp=$(grep '^EXPIRES=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2)
            now_s=$(date +%s 2>/dev/null || echo 0)
            if [ -n "$prev_exp" ] && [ "$now_s" -ge "$prev_exp" ] 2>/dev/null; then
                clear_firewall_forward_rule >/dev/null 2>&1
                if [ -n "$prev_port" ] && [ "$prev_port" -gt 0 ] 2>/dev/null; then
                    type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "PORT_FORWARD" "Port ${prev_port}" "Inbound forwarded port ${prev_port} lease expired or failed renewal"
                fi
            fi
        fi
        local err_detail
        err_detail=$(echo "$res" | cut -d'|' -f2-)
        [ "$silent" != "--silent" ] && echo "❌ Port forward request failed: ${err_detail}"
        log_pf_event "Port request failed: ${err_detail}"
        return 2
    fi
}

# Daemon keep-alive loop (refreshes lease every 45s)
run_port_forward_daemon() {
    local _d_pid="${1:-$$}"
    if ! acquire_file_lock "pf_init" 15; then
        log_pf_event "Port forward daemon startup deferred: init lock timed out"
        return 1
    fi
    # Ensure single instance while holding atomic init lock
    if [ -f "$PF_LOCK_FILE" ]; then
        local old_pid
        old_pid=$(cat "$PF_LOCK_FILE" 2>/dev/null | tr -dc '0-9')
        if [ -n "$old_pid" ] && [ "$old_pid" != "$_d_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
            release_file_lock "pf_init"
            return 0
        fi
    fi
    local _pf_tmp="${PF_LOCK_FILE}.tmp.$$"
    ( umask 077; printf '%s\n' "$_d_pid" > "$_pf_tmp" ) 2>/dev/null
    mv -f "$_pf_tmp" "$PF_LOCK_FILE" 2>/dev/null || rm -f "$_pf_tmp" 2>/dev/null
    release_file_lock "pf_init"
    trap '[ "$(cat "$PF_LOCK_FILE" 2>/dev/null)" = "'"$_d_pid"'" ] && rm -f "$PF_LOCK_FILE" 2>/dev/null; exit 0' EXIT INT TERM HUP

    log_pf_event "Port forward daemon started (PID ${_d_pid})"

    while true; do
        load_config
        local enabled
        enabled=$(get_config_value "PORT_FORWARD_ENABLED" "0")
        if [ "$enabled" != "1" ]; then
            log_pf_event "Port forward daemon stopping: disabled in config"
            clear_firewall_forward_rule
            rm -f "$PF_LOCK_FILE" 2>/dev/null
            exit 0
        fi

        refresh_port_forward --silent
        sleep 45
    done
}

stop_port_forward_daemon() {
    if [ -f "$PF_LOCK_FILE" ]; then
        local pid
        pid=$(cat "$PF_LOCK_FILE" 2>/dev/null)
        if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
            kill "$pid" 2>/dev/null
        fi
        rm -f "$PF_LOCK_FILE" 2>/dev/null
    fi
    # Also kill any stray background loops
    local pids
    pids=$(safe_pgrep_f "port_forward.sh.*--daemon" 2>/dev/null)
    for p in $pids; do
        [ "$p" != "$$" ] && kill "$p" 2>/dev/null
    done
}

prompt_install_natpmpc() {
    if command -v natpmpc >/dev/null 2>&1; then
        return 0
    fi

    echo ""
    echo "⚠️ 'natpmpc' is required for NAT-PMP port forwarding."
    echo "  Package size is ~20 KB."
    if confirm_prompt "Install natpmpc now?" "y" "settings"; then
        pkg_update && pkg_install natpmpc
        if command -v natpmpc >/dev/null 2>&1; then
            echo "✓ natpmpc successfully installed."
            # Record in installed packages list
            local pkg_list="/etc/wgopilot/installed_packages.list"
            if [ -f "$pkg_list" ] && ! grep -q '^natpmpc$' "$pkg_list" 2>/dev/null; then
                echo "natpmpc" >> "$pkg_list"
            fi
            pause
            return 0
        else
            echo "❌ Failed to install natpmpc."
            pause
            return 1
        fi
    else
        return 1
    fi
}

prompt_install_pf_deps() {
    local _dep_prov="$1"
    if [ "$(provider_cap "$_dep_prov" needs_key_registration "0")" = "1" ]; then
        if command -v curl >/dev/null 2>&1; then
            return 0
        fi
        echo ""
        echo "⚠️ 'curl' is required for HTTPS API"
        echo "   port forwarding on this provider."
        if confirm_prompt "Install curl now?" "y" "settings"; then
            pkg_update && pkg_install curl
            if command -v curl >/dev/null 2>&1; then
                echo "✓ curl successfully installed."
                local pkg_list="/etc/wgopilot/installed_packages.list"
                if [ -f "$pkg_list" ] && ! grep -q '^curl$' "$pkg_list" 2>/dev/null; then
                    echo "curl" >> "$pkg_list"
                fi
                pause
                return 0
            else
                echo "❌ Failed to install curl."
                pause
                return 1
            fi
        fi
        return 1
    fi
    prompt_install_natpmpc
}

port_forward_menu() {
    local prev_depth="${WGOPILOT_DEPTH:-1}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))

    while true; do
        clear_screen
        load_config
        local enabled
        enabled=$(get_config_value "PORT_FORWARD_ENABLED" "0")
        local target_ip
        target_ip=$(get_config_value "PORT_FORWARD_TARGET_IP")
        local target_port
        target_port=$(get_config_value "PORT_FORWARD_TARGET_PORT")
        local proto
        proto=$(get_config_value "PORT_FORWARD_PROTO" "tcp udp")

        local cur_port="None"
        local cur_status="⚪ Disabled"
        local cur_gw=""
        local cur_updated=""

        if [ "$enabled" = "1" ]; then
            if [ -f "$PF_STATE_FILE" ]; then
                cur_port=$(grep '^PORT=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2-)
                cur_gw=$(grep '^GATEWAY=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2-)
                cur_updated=$(grep '^UPDATED=' "$PF_STATE_FILE" 2>/dev/null | cut -d'=' -f2-)
                if [ -n "$cur_port" ]; then
                    cur_status="🟢 Active (Port ${cur_port})"
                else
                    cur_status="🟡 Negotiating..."
                fi
            else
                cur_status="🟡 Enabled (Pending Refresh)"
            fi
        fi

        local target_disp="Local Router"
        if [ -n "$target_ip" ]; then
            target_disp="${target_ip}:${target_port:-$cur_port}"
        fi

        hr
        echo "     🔌  PORT FORWARDING MANAGER 🔌       "
        hr
        local _pf_prov
        _pf_prov=$(_pf_normalize_prov "${PROVIDER:-$(get_config_value "PROVIDER" "nordvpn")}")
        if [ "$(provider_cap "$_pf_prov" needs_key_registration "0")" = "1" ]; then
            echo "Dynamic port mapping (HTTPS API / PIA)"
        else
            echo "Dynamic port mapping (NAT-PMP Gateway)"
        fi
        if [ "$(provider_cap "$_pf_prov" supports_port_forwarding "0")" != "1" ]; then
            local _pf_pdisp
            _pf_pdisp=$(provider_cap "$_pf_prov" get_provider_name "$(title_case "$_pf_prov")")
            echo "⚠️ ${_pf_pdisp} does not support"
            echo "   dynamic port forwarding."
        fi
        hd
        echo "Current Forwarding State:"
        echo "  • Status   : ${cur_status}"
        if [ -n "$cur_gw" ]; then
            echo "  • Gateway  : ${cur_gw}"
        fi
        echo "  • Target   : ${target_disp}"
        echo "  • Protocol : ${proto}"
        hr
        echo "Actions:"
        local max_pf_opt=3
        if [ "$enabled" = "1" ]; then
            max_pf_opt=4
            echo "  1) 🔴 Disable Port Forwarding"
            echo "  2) 🔄 Refresh / Request Port Now"
            echo "  3) 🎯 Set Target LAN Device (DNAT)"
            echo "  4) 📋 View Port Forwarding Log"
        else
            echo "  1) 🟢 Enable Port Forwarding"
            echo "  2) 🎯 Set Target LAN Device (DNAT)"
            echo "  3) 📋 View Port Forwarding Log"
        fi
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-%d, J, 00, ?]: " "$max_pf_opt"
        local pf_sel=""
        if ! read_choice pf_sel; then export WGOPILOT_DEPTH="$prev_depth"; return 0; fi

        case "$pf_sel" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "port_forward"
                ;;
            [jJ])
                related_tools_menu portfwd "Port Forwarding"
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            1)
                if [ "$enabled" = "1" ]; then
                    set_config_value "PORT_FORWARD_ENABLED" "0"
                    stop_port_forward_daemon
                    clear_firewall_forward_rule
                    echo "✓ Port forwarding disabled and firewall rules removed."
                    pause
                else
                    if prompt_install_pf_deps "$_pf_prov"; then
                        set_config_value "PORT_FORWARD_ENABLED" "1"
                        echo "🔄 Requesting port mapping from VPN gateway..."
                        refresh_port_forward
                        # Start background daemon cleanly without parent/child lock race
                        sh "$0" --daemon </dev/null >/dev/null 2>&1 &
                        pause
                    fi
                fi
                ;;
            2)
                if [ "$enabled" = "1" ]; then
                    prompt_install_pf_deps "$_pf_prov" && refresh_port_forward
                    pause
                else
                    # Set target LAN device (option 2 when disabled)
                    set_target_device_menu
                    if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                fi
                ;;
            3)
                if [ "$enabled" = "1" ]; then
                    set_target_device_menu
                    if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                else
                    # View log (option 3 when disabled)
                    view_pf_log
                fi
                ;;
            4)
                if [ "$enabled" = "1" ]; then
                    view_pf_log
                fi
                ;;
            00) export WGOPILOT_DEPTH="$prev_depth"; return 99 ;;
            0|[qQ]) export WGOPILOT_DEPTH="$prev_depth"; return 0 ;;
            *) ;;
        esac
    done
    export WGOPILOT_DEPTH="$prev_depth"
}

set_target_device_menu() {
    clear_screen
    hr
    echo "   🎯 SET TARGET FORWARDING DEVICE 🎯   "
    hr
    echo "Route incoming VPN port traffic to:"
    echo "  1) 🏠 Local Router (Run app on router)"
    echo "  2) 📱 LAN Client Device (DNAT to PC/NAS)"
    echo "  0) $(get_menu_exit_label)"
    echo_cockpit_exit
    hr
    printf "Option [0/q back, 1-2, 00]: "
    local dev_mode=""
    if ! read_choice dev_mode; then return 0; fi

    case "$dev_mode" in
        00)
            return 99
            ;;
        1)
            set_config_value "PORT_FORWARD_TARGET_IP" ""
            set_config_value "PORT_FORWARD_TARGET_PORT" ""
            echo "✓ Target set to Local Router."
            # Reapply if currently active
            local cur_p
            cur_p=$(get_active_port_forward_port 2>/dev/null)
            [ -n "$cur_p" ] && apply_firewall_forward_rule "$cur_p" "" ""
            pause
            ;;
        2)
            local lease_file="/tmp/dhcp.leases"
            if [ -s "$lease_file" ]; then
                echo ""
                echo "Active DHCP Clients:"
                awk '{printf "  • %-15s [%s]\n", $3, substr(($4=="*"?"Device":$4),1,18)}' "$lease_file"
                hd
            fi
            printf "Enter target LAN IP address: "
            local t_ip=""
            if ! read_choice t_ip; then return 0; fi
            t_ip=$(echo "$t_ip" | tr -d '\r ')
            if [ -z "$t_ip" ] || ! is_valid_ipv4 "$t_ip"; then
                echo "❌ Invalid IPv4 address. Enter a valid local LAN IP (e.g. 192.168.1.100)."
                pause
                return 1
            fi
            printf "Target LAN Port [Enter same port]: "
            local t_port=""
            if ! read_choice t_port; then return 0; fi
            t_port=$(echo "$t_port" | tr -d '\r ')
            if [ -n "$t_port" ] && [ "$t_port" != "0" ]; then
                if ! is_valid_port "$t_port"; then
                    echo "❌ Invalid LAN Port (must be 1-65535)."
                    pause
                    return 1
                fi
            else
                t_port=""
            fi

            set_config_value "PORT_FORWARD_TARGET_IP" "$t_ip"
            set_config_value "PORT_FORWARD_TARGET_PORT" "$t_port"
            echo "✓ Target device set to ${t_ip}${t_port:+:}${t_port}."

            local cur_p
            cur_p=$(get_active_port_forward_port 2>/dev/null)
            [ -n "$cur_p" ] && apply_firewall_forward_rule "$cur_p" "$t_ip" "$t_port"
            pause
            ;;
        *)
            return 0
            ;;
    esac
}

view_pf_log() {
    clear_screen
    hr
    echo "     📋  PORT FORWARDING LOG 📋           "
    hr
    if [ -f "$PF_LOG_FILE" ] && [ -s "$PF_LOG_FILE" ]; then
        tail -n 25 "$PF_LOG_FILE"
    else
        echo "No port forwarding log entries recorded yet."
    fi
    hr
    pause "Press Enter to return..."
}

# Subcommand dispatch
case "$1" in
    --daemon)
        run_port_forward_daemon
        ;;
    --stop-daemon)
        stop_port_forward_daemon
        ;;
    --refresh|--request)
        refresh_port_forward
        ;;
    --keepalive)
        if [ -f "$PF_LOCK_FILE" ]; then
            _ka_pid=$(cat "$PF_LOCK_FILE" 2>/dev/null | tr -dc '0-9')
            if [ -n "$_ka_pid" ] && kill -0 "$_ka_pid" 2>/dev/null; then
                exit 0
            fi
        fi
        if [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ]; then
            sh "$0" --daemon </dev/null >/dev/null 2>&1 &
        fi
        exit 0
        ;;
    --clear-state)
        clear_firewall_forward_rule
        ;;
    --clear)
        clear_firewall_forward_rule
        stop_port_forward_daemon
        ;;
    --status)
        if [ -f "$PF_STATE_FILE" ]; then
            cat "$PF_STATE_FILE"
        else
            echo "PORT_FORWARD=inactive"
        fi
        ;;
    --status-json)
        enabled=$(get_config_value "PORT_FORWARD_ENABLED" "0")
        target_ip=$(get_config_value "PORT_FORWARD_TARGET_IP" "")
        target_port=$(get_config_value "PORT_FORWARD_TARGET_PORT" "")
        if [ -f "$PF_STATE_FILE" ]; then
            p_port=$(grep '^PORT=' "$PF_STATE_FILE" | cut -d'=' -f2 | tr -dc '0-9')
            p_status=$(grep '^STATUS=' "$PF_STATE_FILE" | cut -d'=' -f2)
            p_gw=$(grep '^GATEWAY=' "$PF_STATE_FILE" | cut -d'=' -f2)
            p_proto=$(grep '^PROTOCOL=' "$PF_STATE_FILE" | cut -d'=' -f2)
            p_tip=$(grep '^TARGET_IP=' "$PF_STATE_FILE" | cut -d'=' -f2)
            p_tport=$(grep '^TARGET_PORT=' "$PF_STATE_FILE" | cut -d'=' -f2)
            p_exp=$(grep '^EXPIRES=' "$PF_STATE_FILE" | cut -d'=' -f2 | tr -dc '0-9')
            p_exp="${p_exp:-0}"
            now=$(date +%s 2>/dev/null | tr -dc '0-9')
            now="${now:-0}"
            rem=$((p_exp - now))
            [ "$rem" -lt 0 ] && rem=0
            is_act="true"
            if [ "$rem" -le 0 ] || [ "$p_status" != "active" ]; then
                is_act="false"
            fi
            printf '{"enabled":%s,"active":%s,"port":%d,"gateway":"%s","protocol":"%s","target_ip":"%s","target_port":"%s","expires_in":%d}\n' \
                "$([ "$enabled" = "1" ] && echo true || echo false)" "$is_act" "${p_port:-0}" "${p_gw:-}" "${p_proto:-}" "${p_tip:-$target_ip}" "${p_tport:-$target_port}" "$rem"
        else
            printf '{"enabled":%s,"active":false,"port":0,"gateway":"","protocol":"","target_ip":"%s","target_port":"%s","expires_in":0}\n' \
                "$([ "$enabled" = "1" ] && echo true || echo false)" "$target_ip" "$target_port"
        fi
        exit 0
        ;;
    --start)
        load_config
        pf_prov=$(_pf_normalize_prov "${PROVIDER:-$(get_config_value "PROVIDER" "nordvpn")}")
        if [ "$(provider_cap "$pf_prov" supports_port_forwarding "0")" != "1" ]; then
            pf_name=$(provider_cap "$pf_prov" get_provider_name "$pf_prov" | tr -d '"\\\r\n')
            set_config_value "PORT_FORWARD_ENABLED" "0"
            printf '{"status":"error","enabled":false,"message":"Provider %s does not support dynamic port forwarding."}\n' "$pf_name"
            exit 1
        fi
        pf_needs_reg=$(provider_cap "$pf_prov" needs_key_registration "0")
        if [ "$pf_needs_reg" = "1" ] && ! command -v curl >/dev/null 2>&1; then
            pf_name=$(provider_cap "$pf_prov" get_provider_name "$pf_prov" | tr -d '"\\\r\n')
            set_config_value "PORT_FORWARD_ENABLED" "0"
            printf '{"status":"error","enabled":false,"message":"curl package is required for %s port forwarding. Please install curl first."}\n' "$pf_name"
            exit 1
        fi
        if [ "$pf_needs_reg" != "1" ] && ! command -v natpmpc >/dev/null 2>&1; then
            set_config_value "PORT_FORWARD_ENABLED" "0"
            printf '{"status":"error","enabled":false,"message":"natpmpc package is not installed. Please install natpmpc first."}\n'
            exit 1
        fi
        set_config_value "PORT_FORWARD_ENABLED" "1"
        if ! refresh_port_forward --silent; then
            sh "$0" --daemon </dev/null >/dev/null 2>&1 &
            printf '{"status":"ok","enabled":true,"active":false,"message":"Port forwarding enabled; waiting for active tunnel / gateway renewal."}\n'
            exit 0
        fi
        sh "$0" --daemon </dev/null >/dev/null 2>&1 &
        exit 0
        ;;
    --stop)
        set_config_value "PORT_FORWARD_ENABLED" "0"
        clear_firewall_forward_rule
        stop_port_forward_daemon
        rm -f "$PF_STATE_FILE" 2>/dev/null
        exit 0
        ;;
    --set-target)
        t_ip=$(printf '%s' "$2" | tr -d '\r\n ')
        t_port=$(printf '%s' "$3" | tr -d '\r\n ')
        if [ -n "$t_ip" ] && ! is_valid_ipv4 "$t_ip"; then
            printf '{"status":"error","message":"Target LAN Device IP must be a valid IPv4 address (e.g. 192.168.1.50) or blank for Local Router."}\n'
            exit 1
        fi
        if [ -n "$t_port" ] && ! is_valid_port "$t_port"; then
            printf '{"status":"error","message":"LAN Port must be a valid TCP/UDP port between 1 and 65535 (or blank for same port)."}\n'
            exit 1
        fi
        [ -z "$t_ip" ] && t_port=""
        set_config_value "PORT_FORWARD_TARGET_IP" "$t_ip"
        set_config_value "PORT_FORWARD_TARGET_PORT" "$t_port"
        if [ -f "$PF_STATE_FILE" ]; then
            cur_p=$(grep '^PORT=' "$PF_STATE_FILE" | cut -d'=' -f2)
            [ -n "$cur_p" ] && apply_firewall_forward_rule "$cur_p" "$t_ip" "$t_port"
        fi
        exit 0
        ;;
    --apply)
        load_config
        t_ip=$(get_config_value "PORT_FORWARD_TARGET_IP" "")
        t_port=$(get_config_value "PORT_FORWARD_TARGET_PORT" "")
        if [ -f "$PF_STATE_FILE" ]; then
            cur_p=$(grep '^PORT=' "$PF_STATE_FILE" | cut -d'=' -f2)
            [ -n "$cur_p" ] && apply_firewall_forward_rule "$cur_p" "$t_ip" "$t_port"
        fi
        exit 0
        ;;
    *)
        port_forward_menu
        ;;
esac
exit $?

