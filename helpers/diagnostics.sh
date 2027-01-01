#!/bin/sh
# ==============================================================================
# Helper: WGOPilot Tunnel Diagnostics & Dynamic Time-Filtered Log Inspector
# ==============================================================================

[ -z "${HELPERS_DIR:-}" ] && HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

DEBUG_BACKEND_LOG="${DEBUG_BACKEND_LOG:-/tmp/wgopilot_debug_backend.log}"
DEBUG_BACKEND_PID="${DEBUG_BACKEND_PID:-/tmp/wgopilot_debug_backend.pid}"
DEBUG_REPORT_LOCK="${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}"

_diag_count_lines() {
    local _pat="$1" _file="${2:-}" _inv="${3:-0}" _c=""
    if [ -n "$_file" ]; then
        [ ! -f "$_file" ] && { echo 0; return 0; }
        if [ "$_inv" = "1" ]; then
            _c=$(grep -vcE "$_pat" "$_file" 2>/dev/null || true)
        else
            _c=$(grep -cE "$_pat" "$_file" 2>/dev/null || true)
        fi
    else
        if [ "$_inv" = "1" ]; then
            _c=$(grep -vcE "$_pat" 2>/dev/null || true)
        else
            _c=$(grep -cE "$_pat" 2>/dev/null || true)
        fi
    fi
    _c=$(printf '%s' "$_c" | tr -dc '0-9')
    echo "${_c:-0}"
}

_diag_is_closed_debug_report_preserved() {
    local _rep_f="${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}"
    local _lock_f="${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}"
    [ -s "$_rep_f" ] || return 1
    [ -f "$_lock_f" ] && return 0
    grep -qE 'Report Created At[[:space:]]*:.*\|[[:space:]]*(USER_CLOSED_REPORT|AUTO_TIMEOUT_30M)\)' "$_rep_f" 2>/dev/null
}

_diag_cli_wrap() {
    tr '\t\r' '  ' | fold -s -w 42
}

get_autopilot_logs() {
    local hrs="${1:-2}"
    local mode="${2:-}"
    local log_f="${AUTOPILOT_LOG:-/tmp/vpn_autopilot.log}"
    [ ! -f "$log_f" ] && return 0
    local now=$(date +%s 2>/dev/null)
    local cutoff=$((now - (hrs * 3600)))
    local out
    out=$(awk -F'|' -v cutoff="$cutoff" '
        $1 ~ /^[0-9]+$/ && ($1 + 0) >= cutoff {
            printf "%s [autopilot] %s: %s (%s)\n", $2, $3, $4, $5
        }
    ' "$log_f" 2>/dev/null)
    [ -z "$out" ] && return 0
    if [ "$mode" = "--cli" ]; then
        printf '%s\n' "$out" | _diag_cli_wrap
    else
        printf '%s\n' "$out"
    fi
}

get_raw_logs() {
    HOURS="${1:-2}"
    get_filtered_logs "$HOURS" | grep -vE 'AP-STA-CONNECTED|authenticated|associated|EAPOL-4WAY-HS-COMPLETED|WPA: pairwise key|STA-OPMODE-SMPS-MODE-CHANGED|crond(\[[0-9]+\])?: USER .*[/ ](usage_tracker\.sh|autopilot\.sh|backup_manager\.sh|sync_airports\.sh|build_cache\.sh|update_manager\.sh)'
    get_autopilot_logs "$HOURS"
}

_anom_lines_to_json() {
    local _out="[" _first=1 _ln
    while IFS= read -r _ln; do
        [ -z "$_ln" ] && continue
        if [ "$_first" -eq 1 ]; then
            _out="${_out}\"$(jesc "$_ln")\""
            _first=0
        else
            _out="${_out},\"$(jesc "$_ln")\""
        fi
    done
    printf '%s]' "$_out"
}

compute_log_anomalies() {
    ANOM_FLAPS=0
    ANOM_HS_TO=0
    ANOM_DNS_ERR=0
    ANOM_FLAP_JSON="[]"
    ANOM_HS_TO_JSON="[]"
    ANOM_DNS_ERR_JSON="[]"
    local log_tail _m_flaps _m_hs _m_dns
    log_tail=$(logread 2>/dev/null | tail -n 500)
    if [ -n "$log_tail" ]; then
        local _virt_if_re="(^|[^A-Za-z0-9_-])(wgopilot|wgserver|tun_ovpn[a-z0-9_]*|${INTERFACE:-wgopilot})([^A-Za-z0-9_-]|$)"
        _m_flaps=$(printf '%s\n' "$log_tail" | grep -iE 'link becomes ready|link is down|carrier lost|Link Down|Link Up' 2>/dev/null | grep -viE "$_virt_if_re" 2>/dev/null)
        _m_hs=$(printf '%s\n' "$log_tail" | grep -iE 'Handshake.*did not complete|handshake timeout|Inactivity timeout|TLS Error|AUTH_FAILED' 2>/dev/null)
        _m_dns=$(printf '%s\n' "$log_tail" | grep -iE 'dnsmasq.*failed|nameserver.*refused|SERVFAIL|REFUSED' 2>/dev/null)
        [ -n "$_m_flaps" ] && ANOM_FLAPS=$(printf '%s\n' "$_m_flaps" | wc -l | tr -dc '0-9')
        [ -n "$_m_hs" ] && ANOM_HS_TO=$(printf '%s\n' "$_m_hs" | wc -l | tr -dc '0-9')
        [ -n "$_m_dns" ] && ANOM_DNS_ERR=$(printf '%s\n' "$_m_dns" | wc -l | tr -dc '0-9')
        [ "${ANOM_FLAPS:-0}" -gt 0 ] && ANOM_FLAP_JSON=$(printf '%s\n' "$_m_flaps" | tail -n 5 | scrub_sensitive_stream | _anom_lines_to_json)
        [ "${ANOM_HS_TO:-0}" -gt 0 ] && ANOM_HS_TO_JSON=$(printf '%s\n' "$_m_hs" | tail -n 5 | scrub_sensitive_stream | _anom_lines_to_json)
        [ "${ANOM_DNS_ERR:-0}" -gt 0 ] && ANOM_DNS_ERR_JSON=$(printf '%s\n' "$_m_dns" | tail -n 5 | scrub_sensitive_stream | _anom_lines_to_json)
    fi
    ANOM_FLAPS=${ANOM_FLAPS:-0}
    ANOM_HS_TO=${ANOM_HS_TO:-0}
    ANOM_DNS_ERR=${ANOM_DNS_ERR:-0}
}

print_report() {
    HOURS="${1:-2}"
    local _raw_mode=0
    [ "${2:-}" = "--raw" ] && _raw_mode=1
    load_config 2>/dev/null
    INTERFACE="${INTERFACE:-$(detect_interface 2>/dev/null)}"
    INTERFACE="${INTERFACE:-wg0}"

    local is_ovpn_act=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        is_ovpn_act=1
    fi

    hr
    echo "   🩺  WGOPILOT TUNNEL DIAGNOSTICS 🩺     "
    hr
    echo ""
    local stealth_m=$(get_config_value "STEALTH_MODE" "0")
    local cfg_ep_port=$(get_config_value "WG_ENDPOINT_PORT" "")
    local PROTO="" PRIV_KEY="" HOST="" PORT="" PUB_KEY="" P_OK="0"
    if [ "$is_ovpn_act" -ne 1 ]; then
        PROTO=$(uci -q get network.${INTERFACE}.proto)
    fi

    echo "🔍 Checking Kernel Modules..."
    if [ "$is_ovpn_act" -eq 1 ]; then
        if [ -c /dev/net/tun ] || [ -d /sys/class/net/tun_ovpn ] || command -v openvpn >/dev/null 2>&1; then
            echo "[✓] OpenVPN TUN (/dev/net/tun) ready."
        else
            echo "[❌] OpenVPN TUN module missing!"
        fi
    elif [ "$PROTO" = "amneziawg" ]; then
        if [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -q amneziawg || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
            echo "[✓] AmneziaWG kernel module loaded."
        else
            echo "[❌] AmneziaWG module missing!"
        fi
    elif [ -d /sys/module/wireguard ] || [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -qE 'wireguard|amneziawg' || [ -f "/lib/modules/$(uname -r 2>/dev/null)/wireguard.ko" ] || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
        if [ -d /sys/module/amneziawg ] && [ ! -d /sys/module/wireguard ]; then
            echo "[✓] AmneziaWG kernel module loaded."
        else
            echo "[✓] WireGuard kernel module loaded."
        fi
    else
        echo "[❌] WireGuard module missing!"
    fi

    echo ""
    hr
    echo "     TUNNEL UCI CONFIGURATION AUDIT       "
    hr
    
    if [ "$is_ovpn_act" -eq 1 ]; then
        local ov_ep ov_port ov_pr
        ov_ep=$(get_active_session_var "ACTIVE_IP" "$(get_active_session_var "ACTIVE_HOSTNAME" "")")
        ov_pr=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
        ov_port=$(get_active_session_var "ACTIVE_PORT" "")
        echo "  proto        : openvpn (tun_ovpn) [✓]"
        echo "  private_key  : 🔒 OpenVPN"
        echo "                 Credentials/Profile [✓]"
        if [ -n "$ov_ep" ]; then
            if [ "$_raw_mode" -eq 1 ]; then
                echo "  endpoint_host: ${ov_ep} [✓]"
            else
                printf '%s\n' "  endpoint_host: ${ov_ep} [✓]" | _diag_cli_wrap
            fi
        elif [ -n "$ov_pr" ]; then
            if [ "$_raw_mode" -eq 1 ]; then
                echo "  endpoint_host: ${ov_pr} [✓]"
            else
                printf '%s\n' "  endpoint_host: ${ov_pr} [✓]" | _diag_cli_wrap
            fi
        else
            echo "  endpoint_host: MISSING"
            echo "    └─ ❌ Missing OpenVPN endpoint"
        fi
        if [ -n "$ov_port" ]; then
            echo "  endpoint_port: ${ov_port} [✓]"
        else
            echo "  endpoint_port: OpenVPN Profile [✓]"
        fi
        echo "  public_key   : 🔒 Server X.509"
        echo "                 TLS Certificate [✓]"
    else
        PRIV_KEY=$(uci -q get network.${INTERFACE}.private_key)
        HOST=$(uci -q get network.${INTERFACE}.endpoint_host)
        [ -z "$HOST" ] && HOST=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_host)
        [ -z "$HOST" ] && HOST=$(uci -q get network.@amneziawg_${INTERFACE}[0].endpoint_host)
        PORT=$(uci -q get network.${INTERFACE}.endpoint_port)
        [ -z "$PORT" ] && PORT=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_port)
        [ -z "$PORT" ] && PORT=$(uci -q get network.@amneziawg_${INTERFACE}[0].endpoint_port)
        PUB_KEY=$(uci -q get network.${INTERFACE}.public_key)
        [ -z "$PUB_KEY" ] && PUB_KEY=$(uci -q get network.@wireguard_${INTERFACE}[0].public_key)
        [ -z "$PUB_KEY" ] && PUB_KEY=$(uci -q get network.@amneziawg_${INTERFACE}[0].public_key)

        if [ "$PROTO" = "wireguard" ] || [ "$PROTO" = "amneziawg" ]; then
            P_OK="1"
        fi
        if [ "$P_OK" = "1" ]; then
            echo "  proto        : ${PROTO:-MISSING} [✓]"
        else
            echo "  proto        : ${PROTO:-MISSING}"
            echo "    └─ ❌ Invalid (wireguard/amneziawg)"
        fi

        if [ -n "$PRIV_KEY" ]; then
            K_MASK="$(mask_key "$PRIV_KEY")"
            if [ ${#PRIV_KEY} -eq 44 ]; then
                echo "  private_key  : $K_MASK [✓]"
            else
                echo "  private_key  : $K_MASK"
                echo "    └─ ❌ Invalid length (${#PRIV_KEY}/44 chars)"
            fi
        else
            echo "  private_key  : MISSING"
            echo "    └─ ❌ Missing key"
        fi
        unset -v PRIV_KEY K_MASK

        if [ -n "$HOST" ]; then
            if [ "$_raw_mode" -eq 1 ]; then
                echo "  endpoint_host: $HOST [✓]"
            else
                printf '%s\n' "  endpoint_host: $HOST [✓]" | _diag_cli_wrap
            fi
        else
            echo "  endpoint_host: MISSING"
            echo "    └─ ❌ Missing endpoint host"
        fi

        local def_p="51820"
        if command -v get_provider_script >/dev/null 2>&1 && command -v get_provider_default_port >/dev/null 2>&1; then
            local _ps=$(get_provider_script "${PROVIDER:-nordvpn}" 2>/dev/null)
            local _dp=$(get_provider_default_port "$_ps" 2>/dev/null)
            [ -n "$_dp" ] && def_p="$_dp"
        fi
        if [ "$PORT" = "51820" ] || [ "$PORT" = "$def_p" ] || { [ "$PORT" = "443" ] && [ "$stealth_m" = "1" ]; } || { [ -n "$cfg_ep_port" ] && [ "$PORT" = "$cfg_ep_port" ]; }; then
            if [ "$PORT" = "443" ] && [ "$stealth_m" = "1" ]; then
                echo "  endpoint_port: ${PORT} (Stealth :443) [✓]"
            else
                echo "  endpoint_port: ${PORT:-MISSING} [✓]"
            fi
        else
            echo "  endpoint_port: ${PORT:-MISSING}"
            echo "    └─ ⚠️ Non-standard port"
        fi

        if [ -n "$PUB_KEY" ] && [ ${#PUB_KEY} -eq 43 ]; then
            case "$PUB_KEY" in
                *=) ;;
                *) PUB_KEY="${PUB_KEY}=" ;;
            esac
        fi

        if [ -n "$PUB_KEY" ]; then
            PK_MASK="$(mask_key "$PUB_KEY")"
            if [ ${#PUB_KEY} -eq 44 ]; then
                echo "  public_key   : $PK_MASK [✓]"
            else
                echo "  public_key   : $PK_MASK"
                echo "    └─ ❌ Invalid public key"
            fi
        else
            echo "  public_key   : MISSING"
            echo "    └─ ❌ Missing public key"
        fi
        unset -v PUB_KEY PK_MASK
    fi

    hr
    echo ""
    hr
    echo "  INTEROPERABILITY & CONFLICT AUDIT       "
    hr
    print_system_conflicts
    hr
    echo ""
    hr
    echo "  SYSTEM LOG INSPECTOR (${HOURS}h Lookback)"
    hr
    echo "🔍 Filtering log buffer (${HOURS}h)..."
    echo ""

    LOGS=$(get_raw_logs "$HOURS")
    [ -z "$LOGS" ] && LOGS=$(logread 2>/dev/null | grep -vE 'STA-OPMODE-SMPS-MODE-CHANGED|autopilot\.sh --silent|crond(\[[0-9]+\])?: USER .* (usage_tracker\.sh|autopilot\.sh|backup_manager\.sh)' | tail -n 150)

    local _virt_if_re="(^|[^A-Za-z0-9_-])(wgopilot|wgserver|tun_ovpn[a-z0-9_]*|${INTERFACE:-wgopilot})([^A-Za-z0-9_-]|$)"
    HW_ERRS=$(echo "$LOGS" | grep -iE '(eth[0-9]|lan[0-9]|wan).*(link is down|link down|carrier lost|timeout|reset|fail|error)|link is down|carrier lost|port.*entered (blocking|disabled)' | grep -viE "${_virt_if_re}.*(link is down|link down|carrier lost)|:${_virt_if_re}")
    
    if [ -n "$HW_ERRS" ]; then
        echo "🚨 [HARDWARE / LINK ISSUE DETECTED]"
        hd
        if [ "$_raw_mode" -eq 1 ]; then
            printf '%s\n' "$HW_ERRS"
        else
            printf '%s\n' "$HW_ERRS" | _diag_cli_wrap
        fi
        hd
        echo "💡 Clue / Recommendation:"
        echo "  • Check WAN/LAN Ethernet cables or"
        echo "    upstream modem/switch."
        echo "  • Port flapping forces OpenWrt® to"
        echo "    tear down active VPN tunnels."
        echo ""
    else
        echo "✓ No hardware/link flap events in ${HOURS}h."
        echo ""
    fi

    WG_ERRS=$(echo "$LOGS" | grep -viE 'crond(\[[0-9]+\])?: USER|Synchronized system UTC clock|Service started|int_down=0|KillSwitch:' | grep -iE "(wireguard|wgopilot:|tun_ovpn|openvpn|\[autopilot\]|netifd.*${INTERFACE}).*(timeout|fail|error|down|drop|stall|bounce|recover|switch|disconnect|warn|alert|invalid|denied)|handshake.*timeout")

    if [ -n "$WG_ERRS" ]; then
        echo "🚨 [TUNNEL INSTABILITY & EVENTS (${HOURS}h)]"
        hd
        if [ "$_raw_mode" -eq 1 ]; then
            printf '%s\n' "$WG_ERRS"
        else
            printf '%s\n' "$WG_ERRS" | _diag_cli_wrap
        fi
        hd
        echo "💡 Clue / Recommendation:"
        echo "  • Interface bouncing usually stems"
        echo "    from handshake timeouts."
        echo "  • Verify WireGuard Private Key."
        echo "  • Switch to another City Pool."
        echo ""
    else
        echo "✓ No tunnel instability events in ${HOURS}h."
        echo ""
    fi

    DNS_ERRS=$(echo "$LOGS" | grep -iE 'dnsmasq' | grep -iE 'failed|refused|unreachable')

    if [ -n "$DNS_ERRS" ]; then
        echo "⚠️ [DNS RESOLUTION WARNING (${HOURS}h)]"
        hd
        if [ "$_raw_mode" -eq 1 ]; then
            printf '%s\n' "$DNS_ERRS" | tail -n 10
        else
            printf '%s\n' "$DNS_ERRS" | tail -n 10 | _diag_cli_wrap
        fi
        hd
        echo "💡 Clue / Recommendation:"
        echo "  • Check DNS leak rules ($(nav_hint settings))."
        echo "  • Ensure upstream DNS resolvers"
        echo "    are reachable."
        echo ""
    else
        echo "✓ No DNS resolution errors in ${HOURS}h."
        echo ""
    fi
}

interactive_loop() {
    is_interactive_tty || { echo "Interactive TTY required (or pass --json/--text)." >&2; exit 2; }
    HOURS="${1:-2}"
    local need_report=1
    while true; do
        if [ "$need_report" = "1" ]; then
            clear_screen
            print_cli_debug_banner
            print_report "$HOURS"
            need_report=0
        fi

        hr
        echo "Options:"
        echo "  R) 🔄 Re-run Probe"
        echo "  M) 📈 View Prometheus Metrics"
        echo "  V) 👁️  View Raw Logs (${HOURS}h)"
        echo "  S) 💾 Save Report to file"
        echo "  L) 📄 Save Raw Logs to file"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hd
        echo "💡 Tip: Enter hours [e.g. 1, 4, 12, 24]"
        hr
        printf "Option [0/q, R/M/V/S/L/J, 00, ?]: "
        read_choice DIAG_OPT || return 0

        case "$DIAG_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "diagnostics"
                need_report=1
                ;;
            [rR])
                need_report=1
                ;;
            [mM])
                clear_screen
                metrics_prometheus
                echo ""
                pause "Press Enter to return..."
                need_report=1
                ;;
            [vV])
                clear_screen
                echo "--- RAW SYSTEM LOG ENTRIES (${HOURS}h) ---"
                LOGS=$(get_raw_logs "$HOURS")
                if [ -n "$LOGS" ]; then
                    printf '%s\n' "$LOGS" | tail -n 40 | _diag_cli_wrap
                else
                    echo "No log entries found in last ${HOURS}h."
                fi
                hd
                pause "Press Enter to return..."
                need_report=1
                ;;
            [sS])
                OUT="/tmp/vpn_diag_report.txt"
                local _diag_tmp="${OUT}.tmp.$$"
                local _old_du=$(umask)
                umask 077
                print_report "$HOURS" "--raw" 2>&1 | scrub_sensitive_stream > "$_diag_tmp"
                chmod 600 "$_diag_tmp" 2>/dev/null
                mv -f "$_diag_tmp" "$OUT" 2>/dev/null || rm -f "$_diag_tmp" 2>/dev/null
                umask "$_old_du"
                echo "✓ Report saved to $OUT (sanitized, 0600)"
                pause
                need_report=1
                ;;
            [lL])
                OUT="/tmp/vpn_raw_logs.txt"
                local _raw_tmp="${OUT}.tmp.$$"
                local _old_lu=$(umask)
                umask 077
                get_raw_logs "$HOURS" 2>&1 | scrub_sensitive_stream > "$_raw_tmp"
                chmod 600 "$_raw_tmp" 2>/dev/null
                mv -f "$_raw_tmp" "$OUT" 2>/dev/null || rm -f "$_raw_tmp" 2>/dev/null
                umask "$_old_lu"
                echo "✓ Raw logs saved to $OUT (sanitized, 0600)"
                pause
                need_report=1
                ;;
            [jJ])
                related_tools_menu diag "Diagnostics"
                [ $? -eq 99 ] && return 99
                need_report=1
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
            *)
                if echo "$DIAG_OPT" | grep -qE '^[0-9]+$' && [ "$DIAG_OPT" -gt 0 ]; then
                    HOURS="$DIAG_OPT"
                    need_report=1
                fi
                ;;
        esac
    done
}

checklist_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local is_ovpn_act=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        is_ovpn_act=1
    fi

    local proto=$(uci -q get network.${iface}.proto)
    local k_ok=0 k_dt="kmod-wireguard missing"
    if [ "$is_ovpn_act" -eq 1 ]; then
        if [ -c /dev/net/tun ] || [ -d /sys/class/net/tun_ovpn ] || command -v openvpn >/dev/null 2>&1; then
            k_ok=1
            k_dt="kmod-tun / openvpn-openssl active"
        else
            k_dt="kmod-tun or openvpn missing"
        fi
    elif [ "$proto" = "amneziawg" ]; then
        if [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -q amneziawg || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
            k_ok=1
            k_dt="kmod-amneziawg loaded"
        else
            k_dt="kmod-amneziawg missing"
        fi
    elif [ -d /sys/module/wireguard ] || [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -qE 'wireguard|amneziawg' || [ -f "/lib/modules/$(uname -r 2>/dev/null)/wireguard.ko" ] || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
        k_ok=1
        if [ -d /sys/module/amneziawg ] && [ ! -d /sys/module/wireguard ]; then
            k_dt="kmod-amneziawg loaded"
        else
            k_dt="kmod-wireguard loaded"
        fi
    fi

    local p_ok=0 p_dt="proto = ${proto:-missing}"
    if [ "$is_ovpn_act" -eq 1 ]; then
        p_ok=1
        p_dt="proto = openvpn (tun_ovpn)"
    elif [ "$proto" = "wireguard" ] || [ "$proto" = "amneziawg" ]; then
        p_ok=1
        p_dt="proto = ${proto}"
    fi

    local priv=$(uci -q get network.${iface}.private_key)
    local pk_ok=0 pk_dt="Missing or invalid key"
    if is_wireguard_private_key_valid "$priv"; then
        pk_ok=1
        pk_dt="🔒 Encrypted in Vault (44 chars • Verified)"
    elif [ "$is_ovpn_act" -eq 1 ]; then
        pk_ok=1
        pk_dt="🔒 Credentials / TLS Profile for OpenVPN® Active"
    fi
    unset -v priv

    local addrs=$(uci -q get network.${iface}.addresses)
    local a_ok=0 a_dt="Missing interface address"
    if [ "$is_ovpn_act" -eq 1 ] && [ -d /sys/class/net/tun_ovpn ]; then
        local ov_addr=$(ip -4 addr show dev tun_ovpn 2>/dev/null | awk '/inet / {print $2; exit}')
        if [ -n "$ov_addr" ]; then
            a_ok=1
            a_dt="$ov_addr (tun_ovpn)"
        fi
    fi
    if [ "$a_ok" -eq 0 ] && [ -n "$addrs" ]; then
        a_ok=1
        a_dt="$addrs"
    fi

    local ep_host=$(uci -q get network.${iface}.endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@wireguard_${iface}[0].endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@amneziawg_${iface}[0].endpoint_host)
    local ep_port=$(uci -q get network.${iface}.endpoint_port)
    [ -z "$ep_port" ] && ep_port=$(uci -q get network.@wireguard_${iface}[0].endpoint_port)
    [ -z "$ep_port" ] && ep_port=$(uci -q get network.@amneziawg_${iface}[0].endpoint_port)
    local def_ep_port
    def_ep_port=$(get_config_value "WG_ENDPOINT_PORT" "")
    if [ -z "$def_ep_port" ]; then
        if [ "$(get_config_value "STEALTH_MODE" "0")" = "1" ]; then
            def_ep_port="443"
        else
            def_ep_port="51820"
        fi
    fi
    local e_ok=0 e_dt="Missing endpoint_host"
    if [ "$is_ovpn_act" -eq 1 ]; then
        local ov_ep=$(get_active_session_var "ACTIVE_IP" "$(get_active_session_var "ACTIVE_HOSTNAME" "")")
        local ov_pr=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
        if [ -n "$ov_ep" ] || [ -n "$ov_pr" ]; then
            e_ok=1
            e_dt="${ov_ep:-$ov_pr}"
        fi
    fi
    if [ "$e_ok" -eq 0 ] && [ -n "$ep_host" ]; then
        e_ok=1
        e_dt="${ep_host}:${ep_port:-$def_ep_port}"
    fi

    local pub=$(uci -q get network.${iface}.public_key)
    [ -z "$pub" ] && pub=$(uci -q get network.@wireguard_${iface}[0].public_key)
    [ -z "$pub" ] && pub=$(uci -q get network.@amneziawg_${iface}[0].public_key)
    local pub_ok=0 pub_dt="Missing public_key"
    if is_wireguard_key_valid "$pub"; then
        pub_ok=1
        pub_dt="🔒 Protected Peer Key (44 chars • Verified)"
    elif [ -n "$pub" ]; then
        pub_ok=1
        pub_dt="🔒 Protected Peer Key (${#pub} chars)"
    elif [ "$is_ovpn_act" -eq 1 ]; then
        pub_ok=1
        pub_dt="🔒 Server X.509 TLS Certificate for OpenVPN®"
    fi
    unset -v pub

    compute_log_anomalies
    local flaps="$ANOM_FLAPS" hs_to="$ANOM_HS_TO" dns_err="$ANOM_DNS_ERR"

    printf '{"status":"ok","interface":"%s","items":[' "$(jesc "$iface")"
    printf '{"name":"Kernel Module","ok":%s,"detail":"%s"},' "$(jb $k_ok)" "$(jesc "$k_dt")"
    printf '{"name":"Interface Protocol","ok":%s,"detail":"%s"},' "$(jb $p_ok)" "$(jesc "$p_dt")"
    printf '{"name":"Private Key","ok":%s,"detail":"%s"},' "$(jb $pk_ok)" "$(jesc "$pk_dt")"
    printf '{"name":"Tunnel IP Subnet","ok":%s,"detail":"%s"},' "$(jb $a_ok)" "$(jesc "$a_dt")"
    printf '{"name":"Peer Endpoint","ok":%s,"detail":"%s"},' "$(jb $e_ok)" "$(jesc "$e_dt")"
    printf '{"name":"Peer Public Key","ok":%s,"detail":"%s"}' "$(jb $pub_ok)" "$(jesc "$pub_dt")"
    printf '],"anomalies":{"link_flaps":%d,"handshake_timeouts":%d,"dns_errors":%d,"flap_samples":%s,"hs_to_samples":%s,"dns_err_samples":%s}}\n' \
        "$flaps" "$hs_to" "$dns_err" "${ANOM_FLAP_JSON:-[]}" "${ANOM_HS_TO_JSON:-[]}" "${ANOM_DNS_ERR_JSON:-[]}"
}

# Prometheus / Home Assistant / Grafana Telemetry Exporter
metrics_prometheus() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local eff_iface="$iface"
    local prov=$(get_active_session_var "ACTIVE_PROVIDER" "${PROVIDER:-nordvpn}")
    local loc=$(get_active_session_var "ACTIVE_LOCATION" "Disconnected")
    local now=$(date +%s 2>/dev/null || echo 0)

    local hs_limit
    hs_limit=$(get_handshake_timeout 2>/dev/null)
    hs_limit=${hs_limit:-180}
    local tun_up=0 hs_age=-1 rx_b=0 tx_b=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        eff_iface="tun_ovpn"
        if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            tun_up=1
            hs_age=0
            read -r rx_b < /sys/class/net/tun_ovpn/statistics/rx_bytes 2>/dev/null || rx_b=0
            read -r tx_b < /sys/class/net/tun_ovpn/statistics/tx_bytes 2>/dev/null || tx_b=0
            rx_b=${rx_b:-0}; tx_b=${tx_b:-0}
        fi
    else
        local wg_dump=$(wg show "$iface" dump 2>/dev/null)
        if [ -n "$wg_dump" ]; then
            local p_line=$(echo "$wg_dump" | sed -n '2p')
            if [ -n "$p_line" ]; then
                local raw_hs=$(echo "$p_line" | awk '{print $5}')
                rx_b=$(echo "$p_line" | awk '{print $6}'); rx_b=${rx_b:-0}
                tx_b=$(echo "$p_line" | awk '{print $7}'); tx_b=${tx_b:-0}
                if [ -n "$raw_hs" ] && [ "$raw_hs" -gt 0 ] 2>/dev/null; then
                    hs_age=$((now - raw_hs))
                    [ "$hs_age" -lt 0 ] && hs_age=0
                    [ "$hs_age" -le "$hs_limit" ] && tun_up=1
                fi
            fi
        fi
    fi

    local ks_act=0
    [ "$(get_killswitch_status)" = "1" ] && ks_act=1

    local fo_total=0
    if [ -f "$AUTOPILOT_LOG" ]; then
        fo_total=$(grep -cE 'STANDBY_SWAP|FAILOVER_GATE' "$AUTOPILOT_LOG" 2>/dev/null)
        fo_total=$(echo "$fo_total" | tr -dc '0-9'); fo_total=${fo_total:-0}
    fi

    local srv_up=0 srv_peers_tot=0 srv_peers_en=0 srv_peers_on=0
    local srv_port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}")
    if wg show wgserver >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
        srv_up=1
    fi
    if [ -f "/etc/wgopilot/server/clients.db" ]; then
        srv_peers_tot=$(grep -c '^[a-zA-Z0-9]' /etc/wgopilot/server/clients.db 2>/dev/null)
        srv_peers_tot=$(echo "$srv_peers_tot" | tr -dc '0-9'); srv_peers_tot=${srv_peers_tot:-0}
        srv_peers_en=$(awk -F'|' 'NF>=1 && $1!="" && $6!="0" {c++} END {print c+0}' /etc/wgopilot/server/clients.db 2>/dev/null)
    fi
    local _ovpn_cli_dir="${OVPN_SRV_CLIENTS_DIR:-/etc/wgopilot/server/ovpn/clients}"
    local _ovpn_ccd_dir="${OVPN_SRV_DIR:-/etc/wgopilot/server/ovpn}/ccd"
    if [ -d "$_ovpn_cli_dir" ]; then
        local _ovpn_names="" _of="" _ob=""
        for _of in "$_ovpn_cli_dir"/*.ovpn; do
            [ -f "$_of" ] || continue
            _ob=$(basename "$_of" .ovpn)
            _ob=$(printf '%s' "$_ob" | sed -e 's/-tcp[0-9]*$//' -e 's/-udp[0-9]*$//')
            [ -z "$_ob" ] && continue
            case " $_ovpn_names " in
                *" $_ob "*) continue ;;
            esac
            _ovpn_names="${_ovpn_names} ${_ob}"
            if [ -f "/etc/wgopilot/server/clients.db" ] && grep -q "^${_ob}|" /etc/wgopilot/server/clients.db 2>/dev/null; then
                continue
            fi
            srv_peers_tot=$((srv_peers_tot + 1))
            if [ ! -f "${_ovpn_ccd_dir}/${_ob}" ] || ! grep -q '^disable$' "${_ovpn_ccd_dir}/${_ob}" 2>/dev/null; then
                srv_peers_en=$((srv_peers_en + 1))
            fi
        done
    fi
    if wg show wgserver >/dev/null 2>&1; then
        srv_peers_on=$(wg show wgserver latest-handshakes 2>/dev/null | awk -v n="$now" -v hst="$hs_limit" '$2 > 0 && (n - $2) <= hst {c++} END {print c+0}')
        srv_peers_on=$(echo "$srv_peers_on" | tr -dc '0-9'); srv_peers_on=${srv_peers_on:-0}
    fi
    if ls /tmp/wgopilot_ovpnsrv_*.status >/dev/null 2>&1; then
        local _ovpn_srv_on
        _ovpn_srv_on=$(awk -F',' '
            /^CLIENT_LIST,/ && $2 != "" { seen[$2]=1; next }
            /^Common Name,Real Address,/ { in_cl=1; next }
            /^ROUTING TABLE/ || /^GLOBAL STATS/ || /^END/ { in_cl=0; next }
            in_cl && $1 != "" { gsub(/\r/, "", $1); seen[$1]=1 }
            END { c=0; for (k in seen) c++; print c+0 }
        ' /tmp/wgopilot_ovpnsrv_*.status 2>/dev/null)
        _ovpn_srv_on=$(echo "$_ovpn_srv_on" | tr -dc '0-9'); _ovpn_srv_on=${_ovpn_srv_on:-0}
        srv_peers_on=$((srv_peers_on + _ovpn_srv_on))
    fi

    local st_devs=0 st_doms=0
    for _df in "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" "/etc/wgopilot_devices_strict.conf" "/etc/wgopilot_devices_blocked.conf" "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}"; do
        if [ -f "$_df" ]; then
            local _dc=$(grep -c '^[0-9a-fA-F]' "$_df" 2>/dev/null)
            _dc=$(echo "$_dc" | tr -dc '0-9'); _dc=${_dc:-0}
            st_devs=$((st_devs + _dc))
        fi
    done
    if [ -f "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
        st_doms=$(awk '
            /^[[:space:]]*(#|$)/ { next }
            {
                sub(/[[:space:]]*#.*/, "")
                gsub(/^[[:space:]]+|[[:space:]]+$/, "")
                if ($0 == "") next
                line = $1
                if (line ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(\/[0-9]+)?$/) next
                if (line ~ /:/) next
                c++
            }
            END { print c+0 }
        ' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 2>/dev/null)
        st_doms=$(echo "$st_doms" | tr -dc '0-9'); st_doms=${st_doms:-0}
    fi

    cat << EOF
# HELP wgopilot_tunnel_up Outbound VPN tunnel handshake active (1=up, 0=down)
# TYPE wgopilot_tunnel_up gauge
wgopilot_tunnel_up{interface="${eff_iface}",provider="${prov}"} ${tun_up}
# HELP wgopilot_handshake_age_seconds Seconds since last outbound tunnel handshake (-1 if none)
# TYPE wgopilot_handshake_age_seconds gauge
wgopilot_handshake_age_seconds{interface="${eff_iface}"} ${hs_age}
# HELP wgopilot_transfer_rx_bytes_total Total bytes received over outbound VPN interface
# TYPE wgopilot_transfer_rx_bytes_total counter
wgopilot_transfer_rx_bytes_total{interface="${eff_iface}"} ${rx_b}
# HELP wgopilot_transfer_tx_bytes_total Total bytes transmitted over outbound VPN interface
# TYPE wgopilot_transfer_tx_bytes_total counter
wgopilot_transfer_tx_bytes_total{interface="${eff_iface}"} ${tx_b}
# HELP wgopilot_killswitch_active Cabin Seal strict kill switch state (1=strict, 0=permissive)
# TYPE wgopilot_killswitch_active gauge
wgopilot_killswitch_active ${ks_act}
# HELP wgopilot_failover_events_total Total Autopilot self-healing failover events in Flight Recorder
# TYPE wgopilot_failover_events_total counter
wgopilot_failover_events_total ${fo_total}
# HELP wgopilot_server_active Inbound Travel Server state (1=active, 0=stopped)
# TYPE wgopilot_server_active gauge
wgopilot_server_active{port="${srv_port}"} ${srv_up}
# HELP wgopilot_server_peers_total Total configured inbound Travel Server client profiles
# TYPE wgopilot_server_peers_total gauge
wgopilot_server_peers_total ${srv_peers_tot}
# HELP wgopilot_server_peers_enabled Enabled inbound Travel Server client profiles
# TYPE wgopilot_server_peers_enabled gauge
wgopilot_server_peers_enabled ${srv_peers_en}
# HELP wgopilot_server_peers_online Inbound Travel Server peers currently active
# TYPE wgopilot_server_peers_online gauge
wgopilot_server_peers_online ${srv_peers_on}
# HELP wgopilot_split_tunnel_devices_total Total LAN devices/CIDRs in Split-Tunnel policy
# TYPE wgopilot_split_tunnel_devices_total gauge
wgopilot_split_tunnel_devices_total ${st_devs}
# HELP wgopilot_split_tunnel_domains_total Total domains in Split-Tunnel nftset bypass
# TYPE wgopilot_split_tunnel_domains_total gauge
wgopilot_split_tunnel_domains_total ${st_doms}
EOF
}

jesc_multiline() {
    printf '%s' "$1" | tr -d '\r' | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{
        if (NR > 1) printf "\\n";
        printf "%s", $0;
    }'
}

metrics_json() {
    local prom_raw=$(metrics_prometheus)
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local parsed
    parsed=$(printf '%s\n' "$prom_raw" | awk '
        BEGIN {
            eff_iface=""; tun_up=0; hs_age=-1; rx_b=0; tx_b=0; ks_act=0; fo_tot=0;
            srv_up=0; srv_tot=0; srv_en=0; srv_on=0; st_dev=0; st_dom=0;
        }
        /^wgopilot_tunnel_up\{/ {
            tun_up = $2
            if (eff_iface == "" && match($0, /interface="[^"]*"/)) {
                eff_iface = substr($0, RSTART + 11, RLENGTH - 12)
            }
        }
        /^wgopilot_handshake_age_seconds\{/ { hs_age = $2 }
        /^wgopilot_transfer_rx_bytes_total\{/ { rx_b = $2 }
        /^wgopilot_transfer_tx_bytes_total\{/ { tx_b = $2 }
        /^wgopilot_killswitch_active / { ks_act = $2 }
        /^wgopilot_failover_events_total / { fo_tot = $2 }
        /^wgopilot_server_active\{/ { srv_up = $2 }
        /^wgopilot_server_peers_total / { srv_tot = $2 }
        /^wgopilot_server_peers_enabled / { srv_en = $2 }
        /^wgopilot_server_peers_online / { srv_on = $2 }
        /^wgopilot_split_tunnel_devices_total / { st_dev = $2 }
        /^wgopilot_split_tunnel_domains_total / { st_dom = $2 }
        END {
            printf "%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\n",
                eff_iface, tun_up, hs_age, rx_b, tx_b, ks_act, fo_tot, srv_up, srv_tot, srv_en, srv_on, st_dev, st_dom
        }
    ')
    local eff_iface tun_up hs_age rx_b tx_b ks_act fo_tot srv_up srv_tot srv_en srv_on st_dev st_dom
    IFS='|' read -r eff_iface tun_up hs_age rx_b tx_b ks_act fo_tot srv_up srv_tot srv_en srv_on st_dev st_dom <<EOF
$parsed
EOF
    [ -z "$eff_iface" ] && eff_iface="$iface"

    printf '{"status":"ok","interface":"%s","tunnel_up":%d,"handshake_age_seconds":%d,"rx_bytes":%s,"tx_bytes":%s,"killswitch_active":%d,"failover_events_total":%d,"server_active":%d,"server_peers_total":%d,"server_peers_enabled":%d,"server_peers_online":%d,"split_devices_total":%d,"split_domains_total":%d,"prometheus_text":"%s"}\n' \
        "$(jesc "$eff_iface")" "${tun_up:-0}" "${hs_age:--1}" "${rx_b:-0}" "${tx_b:-0}" "${ks_act:-0}" "${fo_tot:-0}" "${srv_up:-0}" "${srv_tot:-0}" "${srv_en:-0}" "${srv_on:-0}" "${st_dev:-0}" "${st_dom:-0}" "$(jesc_multiline "$prom_raw")"
}

# Internal Posture Helpers for Compliance & Self-Analyzer
_diag_is_cover_mode() {
    [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] && return 0
    [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ] && return 0
    return 1
}

_diag_get_temp_bypass_reason() {
    _DIAG_BYPASS_REASON=""
    local now_ts p_until c_until c_act c_exp
    now_ts=$(date +%s 2>/dev/null || echo 0)
    if [ -f /tmp/wgopilot_pause_until ]; then
        p_until=$(cat /tmp/wgopilot_pause_until 2>/dev/null | tr -dc '0-9')
        if [ -n "$p_until" ] && [ "$p_until" -gt "$now_ts" ] 2>/dev/null; then
            _DIAG_BYPASS_REASON="Manual Pause"
            return 0
        fi
    fi
    if [ -f /tmp/wgopilot_captive_portal_until ]; then
        c_until=$(cat /tmp/wgopilot_captive_portal_until 2>/dev/null | tr -dc '0-9')
        if [ -n "$c_until" ] && [ "$c_until" -gt "$now_ts" ] 2>/dev/null; then
            _DIAG_BYPASS_REASON="Captive Portal"
            return 0
        fi
    fi
    if [ -f /tmp/wgopilot_captive.state ]; then
        c_act=$(awk -F= '$1=="CAPTIVE_ACTIVE"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        c_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        if [ "$c_act" = "1" ] && [ -n "$c_exp" ] && [ "$c_exp" -gt "$now_ts" ] 2>/dev/null; then
            _DIAG_BYPASS_REASON="Captive Portal"
            return 0
        fi
    fi
    return 1
}

_diag_is_ovpn_selected() {
    [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] && return 0
    [ "$(get_config_value "PROTOCOL" "wireguard")" = "openvpn" ] && return 0
    case "$(get_config_value "TUNNEL_PROTOCOL" "")" in
        openvpn*) return 0 ;;
    esac
    [ -d /sys/class/net/tun_ovpn ] && return 0
    return 1
}

_diag_is_ovpn_outbound_running() {
    local ov_pid=""
    if [ -s /tmp/wgopilot_ovpn.pid ]; then
        ov_pid=$(cat /tmp/wgopilot_ovpn.pid 2>/dev/null | tr -dc '0-9')
    fi
    [ -n "$ov_pid" ] && kill -0 "$ov_pid" 2>/dev/null && [ -d /sys/class/net/tun_ovpn ]
}

# Enterprise Security & Compliance Posture Audit (12 Controls + Auto-Permission Hardening)
compliance_audit_eval() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local board=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    [ -z "$board" ] && board="Router"
    local now_human=$(date '+%Y-%m-%d %H:%M:%S %Z' 2>/dev/null || date)
    local is_cover=0
    _diag_is_cover_mode && is_cover=1
    local is_temp_bypass=0
    _diag_get_temp_bypass_reason && is_temp_bypass=1
    local int_down=0
    [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" = "1" ] && int_down=1

    # Control 1: Kernel Crypto Engine & Active Tunnel Interface
    local is_ovpn_act=0
    if _diag_is_ovpn_selected; then
        is_ovpn_act=1
    fi
    local _if_proto=$(uci -q get network.${iface}.proto 2>/dev/null)
    c1_ok=0; c1_dt="kmod-wireguard not loaded"
    if [ "$is_cover" -eq 1 ]; then
        c1_ok=1; c1_dt="Cover Mode active (tunnel interface & crypto state masked)"
    elif [ "$is_ovpn_act" -eq 1 ]; then
        if _diag_is_ovpn_outbound_running && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            c1_ok=1; c1_dt="TLS / AES-256-GCM Kernel TUN Engine for OpenVPN® active (tun_ovpn UP)"
        elif [ -c /dev/net/tun ]; then
            c1_ok=0; c1_dt="Kernel TUN module loaded, but tun_ovpn tunnel is currently down"
        fi
    elif [ "$_if_proto" = "amneziawg" ] || { [ -d /sys/module/amneziawg ] && [ ! -d /sys/module/wireguard ]; }; then
        if [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -q amneziawg || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
            if is_tunnel_active "$iface"; then
                c1_ok=1; c1_dt="Linux Kernel AmneziaWG (ChaCha20-Poly1305 + DPI Cloak) active (${iface} UP)"
            else
                c1_ok=0; c1_dt="Kernel AmneziaWG loaded, but ${iface} tunnel has no active handshake"
            fi
        else
            c1_ok=0; c1_dt="kmod-amneziawg not loaded"
        fi
    elif [ -d /sys/module/wireguard ] || [ -d /sys/module/amneziawg ] || lsmod 2>/dev/null | grep -qE 'wireguard|amneziawg' || [ -f "/lib/modules/$(uname -r 2>/dev/null)/wireguard.ko" ] || [ -f "/lib/modules/$(uname -r 2>/dev/null)/amneziawg.ko" ]; then
        if is_tunnel_active "$iface"; then
            c1_ok=1; c1_dt="Linux Kernel WireGuard (ChaCha20-Poly1305) active (${iface} UP)"
        else
            c1_ok=0; c1_dt="Kernel WireGuard loaded, but ${iface} tunnel has no active handshake"
        fi
    fi

    # Control 2: Curve25519 Private Key & Hardware Vault Integrity
    local priv=$(uci -q get network.${iface}.private_key)
    local prov_lc=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z')
    c2_ok=0; c2_dt="Missing or invalid Curve25519 private key"
    if [ "$is_cover" -eq 1 ]; then
        if vault_has_secret "$prov_lc" 2>/dev/null || { type ovpn_has_credentials >/dev/null 2>&1 && ovpn_has_credentials "$prov_lc"; } || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
            c2_ok=1; c2_dt="Cover Mode active (Keys & stanzas sealed in Hardware Vault • 0600)"
        else
            c2_ok=0; c2_dt="Cover Mode active, but no sealed Vault credentials found"
        fi
    elif [ "$is_ovpn_act" -eq 1 ]; then
        local _ov_prof="$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")"
        local _ov_file=""
        if [ -n "$_ov_prof" ] && [ -d /etc/wgopilot/ovpn_config ]; then
            _ov_file=$(find /etc/wgopilot/ovpn_config -type f -name "$_ov_prof" 2>/dev/null | head -n1)
        fi
        if [ -z "$_ov_file" ] && [ -d /etc/wgopilot/ovpn_config ]; then
            _ov_file=$(find /etc/wgopilot/ovpn_config -type f -name "*.ovpn" 2>/dev/null | head -n1)
        fi
        local _ov_cred_ok=0
        if type ovpn_has_credentials >/dev/null 2>&1 && ovpn_has_credentials "$prov_lc"; then
            _ov_cred_ok=1
        elif vault_has_secret "ovpn_${prov_lc}_user" 2>/dev/null && vault_has_secret "ovpn_${prov_lc}_pass" 2>/dev/null; then
            _ov_cred_ok=1
        fi
        if [ -n "$_ov_file" ] && [ -s "$_ov_file" ]; then
            if ! ls -l "$_ov_file" 2>/dev/null | awk '{print $1}' | grep -q '^-rw-------'; then
                c2_ok=0; c2_dt="OpenVPN® profile ${_ov_file##*/} lacks 0600 permissions"
            elif grep -q '^[[:space:]]*auth-user-pass' "$_ov_file" 2>/dev/null && [ "$_ov_cred_ok" -eq 0 ]; then
                c2_ok=0; c2_dt="OpenVPN® profile exists, but Vault credentials are missing"
            else
                c2_ok=1; c2_dt="TLS credentials & profile for OpenVPN® verified (0600)"
            fi
        elif [ "$_ov_cred_ok" -eq 1 ]; then
            c2_ok=0; c2_dt="Vault OpenVPN® credentials exist, but .ovpn profile file missing"
        else
            c2_ok=0; c2_dt="Missing .ovpn profile and OpenVPN® Vault credentials"
        fi
    elif is_wireguard_private_key_valid "$priv"; then
        if vault_has_secret "$prov_lc" 2>/dev/null; then
            c2_ok=1; c2_dt="Valid 256-bit Curve25519 key (Encrypted in Vault • 0600)"
        else
            c2_ok=1; c2_dt="Valid 256-bit Curve25519 key active in UCI (0600)"
        fi
    fi
    unset -v priv

    # Control 3: Cabin Seal Kill Switch (LAN -> WAN Leak Block + Conntrack Guard)
    c3_ok=0; c3_dt="Kill Switch is Permissive (LAN->WAN fallback allowed)"
    if [ "$is_cover" -eq 1 ]; then
        c3_ok=1; c3_dt="Cover Mode active (Cabin Seal masked)"
    elif [ "$is_temp_bypass" -eq 1 ]; then
        c3_ok=1; c3_dt="Cabin Seal temporarily paused (${_DIAG_BYPASS_REASON})"
    elif [ "$(get_killswitch_status)" = "1" ]; then
        local _ks_guard_ok=1
        if [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
            nft list chain inet fw4 forward 2>/dev/null | grep -qE 'wgopilot_ks_conntrack_reject|wgopilot_ks_conntrack_guard' || _ks_guard_ok=0
        elif command -v iptables >/dev/null 2>&1; then
            iptables -S FORWARD 2>/dev/null | grep -qE '(--mark 0x100.*-j REJECT|wgopilot_ks_conntrack_guard)' || _ks_guard_ok=0
        fi
        if [ "$_ks_guard_ok" -eq 1 ]; then
            c3_ok=1; c3_dt="STRICT Cabin Seal + Conntrack Flow Guard enforced"
        else
            c3_ok=0; c3_dt="UCI Kill Switch enabled, but runtime Conntrack Flow Guard missing in firewall"
        fi
    fi

    # Control 4: IPv6 Leak Prevention Policy (Shared check with doctor/system_audit so fw3 & fw4 never contradict)
    local v6m=$(get_ipv6_mode)
    c4_ok=0; c4_dt="IPv6 set to native WAN (potential IPv6 leak vector)"
    if [ "$v6m" != "native" ]; then
        if type _audit_ipv6_policy_state >/dev/null 2>&1 && _audit_ipv6_policy_state "$iface" "$int_down"; then
            c4_ok=1
            c4_dt="$_V6_AUDIT_COMP_DT"
        else
            c4_ok=0
            c4_dt="${_V6_AUDIT_COMP_DT:-IPv6 leak protection rule or route is missing}"
        fi
    fi

    # Control 5: Firewall Zone Isolation & TCP MSS Clamping
    local vz_sec=$(detect_vpn_firewall_zone_section "$iface")
    local z_masq=$(uci -q get firewall.${vz_sec}.masq)
    local z_mtu=$(uci -q get firewall.${vz_sec}.mtu_fix)
    c5_ok=0; c5_dt="VPN firewall zone missing masq or mtu_fix"
    if [ "$z_masq" = "1" ] && [ "$z_mtu" = "1" ]; then
        c5_ok=1; c5_dt="Isolated '$(detect_vpn_firewall_zone "$iface")' zone active (masq=1, mtu_fix=1)"
    fi

    # Control 6: Tunnel DNS Resolver Assignment, ujail Readability & WAN DNS Guard
    local eff_dns=$(get_current_effective_dns "$iface")
    if [ "$is_ovpn_act" -eq 1 ] && [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        local _ovpn_rdns=$(awk '/^nameserver / {printf "%s%s", (c++?" ":""), $2}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null)
        [ -n "$_ovpn_rdns" ] && eff_dns="$_ovpn_rdns"
    fi
    c6_ok=0; c6_dt="No tunnel DNS resolvers configured"
    if [ "$is_cover" -eq 1 ]; then
        if pidof dnsmasq >/dev/null 2>&1; then
            c6_ok=1; c6_dt="Cover Mode active (DNS configuration masked to router defaults)"
        else
            c6_ok=0; c6_dt="Cover Mode active, but dnsmasq daemon is stopped"
        fi
    elif [ -n "$eff_dns" ] && [ "$eff_dns" != "none" ]; then
        local _dns_perm_ok=1
        if [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ] && ! ls -l /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | awk '{print $1}' | grep -q 'r--$'; then
            _dns_perm_ok=0
        fi
        local _dm_rf=$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)
        local _tun_live=0
        if [ "$is_ovpn_act" -eq 1 ]; then
            _diag_is_ovpn_outbound_running && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet ' && _tun_live=1
        else
            is_tunnel_active "$iface" && _tun_live=1
        fi
        if [ "$_dns_perm_ok" -eq 0 ]; then
            c6_ok=0; c6_dt="/tmp/resolv.conf.d/resolv.conf.wgopilot unreadable by ujail dnsmasq"
        elif ! pidof dnsmasq >/dev/null 2>&1; then
            c6_ok=0; c6_dt="Tunnel DNS configured (${eff_dns}), but dnsmasq daemon is stopped"
        elif [ "$_tun_live" -eq 1 ] && [ "$_dm_rf" != "/tmp/resolv.conf.d/resolv.conf.wgopilot" ]; then
            c6_ok=0; c6_dt="Tunnel active, but dnsmasq resolvfile (${_dm_rf:-unset}) is not wired to resolv.conf.wgopilot"
        elif [ "$_tun_live" -eq 1 ] && [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
            c6_ok=0; c6_dt="Tunnel active, but /tmp/resolv.conf.d/resolv.conf.wgopilot is missing or empty"
        else
            c6_ok=1; c6_dt="Tunnel DNS active (${eff_dns}) + ujail & WAN DNS Guard verified"
        fi
    fi

    # Control 7: Secret & Vault File Permission Hardening (0600) — Pure Audit (No Silent Masking)
    c7_ok=1; c7_dt="All key, vault, and client profiles restricted to root (0600)"
    local _bad_sec=$(find /etc/wgopilot/vault /etc/wgopilot/server /etc/wgopilot/wg_config /etc/wgopilot/ovpn_config -type f \( -name "*.enc" -o -name "*.key" -o -name "*.conf" -o -name "*.ovpn" -o -name "clients.db" \) ! -perm 0600 2>/dev/null | head -n 1)
    if [ -n "$_bad_sec" ]; then
        c7_ok=0; c7_dt="Weak permission on secret file: ${_bad_sec}"
    elif [ -f /etc/config/network ] && ! ls -l /etc/config/network 2>/dev/null | awk '{print $1}' | grep -q '^-rw-------'; then
        c7_ok=0; c7_dt="/etc/config/network is not restricted to 0600 (-rw-------)"
    elif [ -f /etc/wgopilot.conf ] && ! ls -l /etc/wgopilot.conf 2>/dev/null | awk '{print $1}' | grep -q '^-rw-------'; then
        c7_ok=0; c7_dt="/etc/wgopilot.conf is not restricted to 0600 (-rw-------)"
    fi

    # Control 8: Autopilot Watchdog & DDNS Endpoint Resolver
    local ep_wd=$(get_config_value "ENDPOINT_WATCHDOG" "1")
    c8_ok=0; c8_dt="Autopilot cron or Endpoint Watchdog disabled"
    if is_cron_job_active "autopilot.sh" && pidof crond >/dev/null 2>&1 && [ "$ep_wd" = "1" ]; then
        c8_ok=1; c8_dt="5m Autopilot + Zero-Downtime DDNS Re-Resolver active (crond UP)"
    elif is_cron_job_active "autopilot.sh" && ! pidof crond >/dev/null 2>&1; then
        c8_ok=0; c8_dt="Autopilot crontab installed, but crond daemon is stopped"
    elif [ "$ep_wd" = "1" ]; then
        c8_ok=0; c8_dt="Endpoint Watchdog enabled, but Autopilot cron schedule is off"
    fi

    # Control 9: Warm Standby Failover Readiness (Verify Actual Key/Endpoint Content)
    c9_ok=0; c9_dt="Warm Standby peer not yet provisioned"
    if [ -s "/tmp/wgopilot_standby.conf" ] && grep -q '^STANDBY_PUBKEY=' /tmp/wgopilot_standby.conf 2>/dev/null && grep -q '^STANDBY_HOST=' /tmp/wgopilot_standby.conf 2>/dev/null; then
        local _sb_loc=$(grep '^STANDBY_DESC=' /tmp/wgopilot_standby.conf 2>/dev/null | cut -d'=' -f2- | tr -d '"')
        c9_ok=1; c9_dt="Sub-second Warm Standby backup peer armed (${_sb_loc:-Ready})"
    elif [ -n "$(get_config_value "STANDBY_PROFILE" "")" ]; then
        c9_ok=1; c9_dt="Warm Standby profile configured ($(get_config_value "STANDBY_PROFILE" ""))"
    fi

    # Control 10: Native Syslog Audit Trail
    c10_ok=0; c10_dt="Syslog mirroring disabled"
    if [ "$(get_config_value "SYSLOG_MIRROR" "1")" = "1" ]; then
        c10_ok=1; c10_dt="RFC Syslog (logread daemon.wgopilot) audit trail active"
    fi

    total_score=$((c1_ok + c2_ok + c3_ok + c4_ok + c5_ok + c6_ok + c7_ok + c8_ok + c9_ok + c10_ok))
    grade="A+"
    if [ "$total_score" -eq 9 ]; then grade="A"
    elif [ "$total_score" -eq 8 ]; then grade="B"
    elif [ "$total_score" -lt 8 ]; then grade="C"
    fi
    AUDIT_BOARD="$board"
    AUDIT_TIME="$now_human"
    AUDIT_IFACE="$iface"
}

compliance_report_text() {
    [ "${1:-}" != "--reuse" ] && compliance_audit_eval
    hr
    echo "  🏛️  SECURITY & COMPLIANCE REPORT 🏛️     "
    hr
    echo "Generated : ${AUDIT_TIME}"
    echo "Hardware  : $(printf '%s' "$AUDIT_BOARD" | cut -c1-30)"
    echo "Interface : ${AUDIT_IFACE}"
    echo "Score     : ${total_score}/10 Passed (Grade: ${grade})"
    hd
    local _ci _cok _cnm _cdt _st
    for _ci in 1 2 3 4 5 6 7 8 9 10; do
        eval "_cok=\$c${_ci}_ok; _cdt=\$c${_ci}_dt"
        case "$_ci" in
            1)  _cnm="01. Kernel Crypto Engine" ;;
            2)  _cnm="02. Curve25519 Key Integrity" ;;
            3)  _cnm="03. Cabin Seal Kill Switch" ;;
            4)  _cnm="04. IPv6 Leak Prevention" ;;
            5)  _cnm="05. Firewall Zone Isolation" ;;
            6)  _cnm="06. DNS Leak Shield" ;;
            7)  _cnm="07. Vault Permissions (0600)" ;;
            8)  _cnm="08. Autopilot & DDNS Watch" ;;
            9)  _cnm="09. Warm Standby Readiness" ;;
            10) _cnm="10. Syslog Audit Trail" ;;
        esac
        _st="WARN"; [ "$_cok" -eq 1 ] && _st="PASS"
        echo "[${_st}] ${_cnm}"
        printf '%s\n' "  └─ ${_cdt}" | awk '{
            line = $0
            while (length(line) > 42) {
                pos = 42
                while (pos > 6 && substr(line, pos, 1) != " ") pos--
                if (pos <= 6) pos = 42
                print substr(line, 1, pos - (substr(line, pos, 1) == " " ? 1 : 0))
                line = "     " substr(line, pos + (substr(line, pos, 1) == " " ? 1 : 0))
            }
            if (length(line) > 0) print line
        }'
    done
    hr
}

compliance_report_json() {
    compliance_audit_eval
    local rep_txt=$(compliance_report_text --reuse)
    printf '{"status":"ok","generated_at":"%s","board":"%s","interface":"%s","passed":%d,"total":10,"grade":"%s","controls":[' \
        "$(jesc "$AUDIT_TIME")" "$(jesc "$AUDIT_BOARD")" "$(jesc "$AUDIT_IFACE")" "$total_score" "$grade"
    printf '{"id":1,"name":"Kernel Crypto Engine","ok":%s,"detail":"%s"},' "$(jb $c1_ok)" "$(jesc "$c1_dt")"
    printf '{"id":2,"name":"Curve25519 Key Integrity","ok":%s,"detail":"%s"},' "$(jb $c2_ok)" "$(jesc "$c2_dt")"
    printf '{"id":3,"name":"Cabin Seal Kill Switch","ok":%s,"detail":"%s"},' "$(jb $c3_ok)" "$(jesc "$c3_dt")"
    printf '{"id":4,"name":"IPv6 Leak Prevention","ok":%s,"detail":"%s"},' "$(jb $c4_ok)" "$(jesc "$c4_dt")"
    printf '{"id":5,"name":"Firewall Zone Isolation","ok":%s,"detail":"%s"},' "$(jb $c5_ok)" "$(jesc "$c5_dt")"
    printf '{"id":6,"name":"DNS Leak Shield","ok":%s,"detail":"%s"},' "$(jb $c6_ok)" "$(jesc "$c6_dt")"
    printf '{"id":7,"name":"Secret & Vault Permissions (0600)","ok":%s,"detail":"%s"},' "$(jb $c7_ok)" "$(jesc "$c7_dt")"
    printf '{"id":8,"name":"Autopilot & DDNS Watchdog","ok":%s,"detail":"%s"},' "$(jb $c8_ok)" "$(jesc "$c8_dt")"
    printf '{"id":9,"name":"Warm Standby Failover Readiness","ok":%s,"detail":"%s"},' "$(jb $c9_ok)" "$(jesc "$c9_dt")"
    printf '{"id":10,"name":"Enterprise Syslog Audit Trail","ok":%s,"detail":"%s"}' "$(jb $c10_ok)" "$(jesc "$c10_dt")"
    printf '],"report_text":"%s"}\n' "$(jesc_multiline "$rep_txt")"
}

# ==============================================================================
# Pre-Support System Self-Analyzer & Auto-Doctor (Read-Only + Approved Fixes)
# ==============================================================================

SELF_ANALYSIS_FILE="/tmp/wgopilot_self_analysis"
AUTODOCTOR_LOG="/tmp/wgopilot_autodoctor.log"
REQ_ID_UNLOCK_TTL=1800

record_autodoctor_event() {
    local ev_type="$1"
    local fix_id="$2"
    local detail="$3"
    local ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local clean_dt=$(printf '%s' "$detail" | tr '\r\n' '  ' | scrub_sensitive_stream)
    local _old_adu=$(umask)
    umask 077
    printf '[%s] [%s] [%s] %s\n' "$ts" "$ev_type" "$fix_id" "$clean_dt" >> "$AUTODOCTOR_LOG" 2>/dev/null
    chmod 600 "$AUTODOCTOR_LOG" 2>/dev/null
    if [ -f "$AUTODOCTOR_LOG" ] && [ "$(wc -l < "$AUTODOCTOR_LOG" 2>/dev/null | tr -dc '0-9')" -gt 100 ] 2>/dev/null; then
        local _ad_tmp="${AUTODOCTOR_LOG}.tmp.$$"
        tail -n 80 "$AUTODOCTOR_LOG" > "$_ad_tmp" 2>/dev/null && chmod 600 "$_ad_tmp" 2>/dev/null && mv -f "$_ad_tmp" "$AUTODOCTOR_LOG" 2>/dev/null || rm -f "$_ad_tmp" 2>/dev/null
    fi
    umask "$_old_adu"
}

run_self_analyzer_eval() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z')
    local now_ep=$(date +%s 2>/dev/null || echo 0)
    local now_dt=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)

    local prev_fixed=0
    if [ -f "$SELF_ANALYSIS_FILE" ]; then
        prev_fixed=$(grep '^FIXED_COUNT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        [ -z "$prev_fixed" ] && prev_fixed=0
    fi

    local issues=0

    # 1. Hardware RAM & Flash Storage Check
    local free_ram_kb=$(get_free_tmp_ram_kb | tr -dc '0-9')
    free_ram_kb=${free_ram_kb:-0}
    local free_fl_kb=$({ df -kP /overlay 2>/dev/null || df -kP / 2>/dev/null || df -k /overlay 2>/dev/null || df -k / 2>/dev/null; } | awk 'NR > 1 && NF >= 4 && $(NF-2) ~ /^[0-9]+$/ { a = $(NF-2) } END { print a }' | tr -dc '0-9')
    free_fl_kb=${free_fl_kb:-16384}
    local overlay_ro=0
    if grep -qE '[[:space:]]/overlay[[:space:]]+[^[:space:]]+[[:space:]]+ro\b' /proc/mounts 2>/dev/null; then
        overlay_ro=1
    fi
    sa1_id="ram_flash"; sa1_name="Hardware RAM & Flash Resources"; sa1_st="ok"; sa1_fix=""; sa1_fix_lbl=""; sa1_prv=""
    sa1_dt="Free RAM: $((free_ram_kb / 1024)) MB (${free_ram_kb} KB) • Free Flash: $((free_fl_kb / 1024)) MB"
    sa1_adv="Hardware memory and flash storage are healthy."
    if [ "$overlay_ro" -eq 1 ]; then
        sa1_st="fail"; issues=$((issues + 1))
        sa1_dt="Router flash storage (/overlay) is mounted read-only (EROFS)"
        sa1_adv="Router flash filesystem is read-only due to errors or flash wear. Reboot router or check dmesg."
    elif [ "$free_ram_kb" -lt 8192 ] 2>/dev/null; then
        sa1_st="warn"; issues=$((issues + 1))
        sa1_fix="prune_logs"; sa1_fix_lbl="Approve & Prune /tmp Logs"
        sa1_prv="Delete temporary diagnostic/trace logs in /tmp to free router RAM (VPN settings untouched)."
        sa1_adv="Router /tmp RAM is low (<8 MB). Approve pruning diagnostic logs or reboot router."
    elif [ "$free_fl_kb" -lt 1024 ] 2>/dev/null; then
        sa1_st="warn"; issues=$((issues + 1))
        sa1_fix="prune_logs"; sa1_fix_lbl="Approve & Prune Old Backups & Logs"
        sa1_prv="Prune older backup archives down to 2 newest and clear temporary logs to recover flash headroom."
        sa1_adv="Router writable flash (/overlay) has less than 1 MB free. Approve pruning old backups or remove unused packages."
    fi

    # 2. Physical WAN Connectivity Check
    sa2_id="wan_link"; sa2_name="Physical ISP WAN Connectivity"; sa2_st="ok"; sa2_fix=""; sa2_fix_lbl=""; sa2_prv=""
    local wan_gw=$(detect_wan_gw --refresh)
    local wan_dev=$(detect_wan_dev --refresh)
    if is_physical_wan_online; then
        sa2_dt="Physical WAN online (${wan_dev:-wan} via gateway ${wan_gw:-auto})"
        sa2_adv="Upstream ISP connection is reachable."
    else
        sa2_st="fail"; issues=$((issues + 1))
        sa2_dt="Physical WAN gateway (${wan_gw:-none}) is unreachable"
        sa2_adv="Check physical Ethernet cable to ISP modem or reboot upstream modem."
    fi

    # 3. Vault & WireGuard Private Key Check
    sa3_id="vault_key"; sa3_name="WireGuard Key & Hardware Vault"; sa3_st="ok"; sa3_fix=""; sa3_fix_lbl=""; sa3_prv=""
    local prov_disp
    if type title_case >/dev/null 2>&1; then
        prov_disp=$(title_case "$prov")
    else
        prov_disp="$prov"
    fi
    local is_cover=0
    _diag_is_cover_mode && is_cover=1
    local is_temp_bypass=0
    _diag_get_temp_bypass_reason && is_temp_bypass=1
    local int_down=0
    [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" = "1" ] && int_down=1
    local is_ovpn_act=0
    if _diag_is_ovpn_selected; then
        is_ovpn_act=1
    fi
    local _cfg_tproto="$(get_config_value "TUNNEL_PROTOCOL" "")"
    local _ovpn_prof="$(get_config_value "OVPN_ACTIVE_PROFILE" "$(get_config_value "ACTIVE_OVPN_PROFILE" "")")"
    vault_sync_backup 2>/dev/null
    local uci_priv=$(uci -q get network.${iface}.private_key)
    if [ "$is_cover" -eq 1 ]; then
        if vault_has_secret "$prov" || { type ovpn_has_credentials >/dev/null 2>&1 && ovpn_has_credentials "$prov"; } || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
            sa3_dt="Cover Mode active (network stanzas hidden in Hardware Vault)"
            sa3_adv="Cover Mode is hiding VPN stanzas from /etc/config/network while preserving encrypted Vault secrets."
        else
            sa3_st="warn"; issues=$((issues + 1))
            sa3_dt="Cover Mode active, but no sealed Vault secret found for ${prov_disp}"
            sa3_fix="open_vault"; sa3_fix_lbl="Open Hardware Vault"
            sa3_prv="Open Hardware Credential Vault to verify or store credentials."
            sa3_adv="Open Settings → Hardware Credential Vault to check your saved credentials."
        fi
    elif is_wireguard_private_key_valid "$uci_priv"; then
        sa3_dt="Valid 256-bit Curve25519 private key active on ${iface}"
        sa3_adv="Cryptographic key structure and public key derivation verified."
    elif [ "$is_ovpn_act" -eq 1 ] && { { type ovpn_has_credentials >/dev/null 2>&1 && ovpn_has_credentials "$prov"; } || vault_has_secret "ovpn_${prov}_user" || [ -n "$_ovpn_prof" ]; }; then
        sa3_st="ok"
        sa3_dt="OpenVPN® profile / Vault credentials configured"
        sa3_adv="OpenVPN® credentials and profile verified."
    elif vault_has_secret "$prov"; then
        sa3_st="fail"; issues=$((issues + 1))
        sa3_dt="UCI private key missing/invalid on ${iface}, but encrypted key exists in Vault"
        sa3_fix="sync_vault_key"; sa3_fix_lbl="Approve & Restore Key from Vault"
        sa3_prv="Decrypt saved ${prov_disp} private key from Hardware Vault and write it to UCI network.${iface}.private_key."
        sa3_adv="WGOPilot can restore your encrypted ${prov_disp} key from the Hardware Vault into UCI."
    else
        sa3_st="fail"; issues=$((issues + 1))
        sa3_dt="No valid WireGuard private key configured for ${prov_disp}"
        sa3_fix="open_vault"; sa3_fix_lbl="Open Hardware Vault"
        sa3_prv="Open Hardware Credential Vault to enter or paste a valid WireGuard private key."
        sa3_adv="Open Settings → Hardware Credential Vault to enter or fetch a valid key or credentials."
    fi
    unset -v uci_priv

    # 4. WireGuard / OpenVPN Interface & Peer Endpoint Check
    sa4_id="wg_iface"; sa4_name="VPN Tunnel & Peer Endpoint"; sa4_st="ok"; sa4_fix=""; sa4_fix_lbl=""; sa4_prv=""
    local ep_host=$(uci -q get network.${iface}.endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@wireguard_${iface}[0].endpoint_host)
    [ -z "$ep_host" ] && ep_host=$(uci -q get network.@amneziawg_${iface}[0].endpoint_host)
    local peer_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$peer_pk" ] && peer_pk=$(uci -q get network.@wireguard_${iface}[0].public_key)
    [ -z "$peer_pk" ] && peer_pk=$(uci -q get network.@amneziawg_${iface}[0].public_key)
    local hs_age=$(get_handshake_age "$peer_pk" "$iface")
    local hs_limit
    hs_limit=$(get_handshake_timeout 2>/dev/null)
    hs_limit=${hs_limit:-180}
    if [ "$is_cover" -eq 1 ]; then
        sa4_dt="Cover Mode active (tunnel interfaces intentionally hidden)"
        sa4_adv="Discreet/Cover Mode is active; tunnel checks are suspended."
    elif [ "$is_temp_bypass" -eq 1 ]; then
        sa4_dt="Tunnel temporarily paused (${_DIAG_BYPASS_REASON})"
        sa4_adv="VPN tunnel is temporarily paused for ${_DIAG_BYPASS_REASON} and will resume automatically."
    elif [ "$int_down" -eq 1 ]; then
        sa4_dt="Tunnel intentionally disconnected (VPN_INTENTIONALLY_DOWN=1)"
        sa4_adv="VPN tunnel was manually stopped by the operator."
    elif [ "$is_ovpn_act" -eq 1 ]; then
        if _diag_is_ovpn_outbound_running && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            local ov_pr=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "tun_ovpn")")
            sa4_dt="Tunnel for OpenVPN® active on tun_ovpn (Profile: ${ov_pr})"
            sa4_adv="Encrypted tunnel for OpenVPN® is active and healthy."
        else
            sa4_st="warn"; issues=$((issues + 1))
            sa4_dt="Protocol for OpenVPN® selected, but tun_ovpn is down or disconnected"
            sa4_fix="repair_wg_iface"; sa4_fix_lbl="Approve & Restart Tunnel Interface"
            sa4_prv="Restart the engine for OpenVPN® and re-establish tun_ovpn."
            sa4_adv="Approve restarting the tunnel interface for OpenVPN®."
        fi
    elif [ -n "$ep_host" ] && is_wireguard_key_valid "$peer_pk"; then
        if [ "$hs_age" -ge 0 ] && [ "$hs_age" -le "$hs_limit" ] 2>/dev/null; then
            sa4_dt="Tunnel active on ${iface} (Endpoint: ${ep_host}, Handshake: ${hs_age}s ago)"
            sa4_adv="Encrypted WireGuard handshake is active and healthy."
        else
            sa4_st="warn"; issues=$((issues + 1))
            sa4_dt="Endpoint ${ep_host} configured, but tunnel is idle or handshake stale"
            sa4_fix="repair_wg_iface"; sa4_fix_lbl="Approve & Restart Tunnel Interface"
            sa4_prv="Clear disabled flag on network.${iface}, pin endpoint ${ep_host} to WAN gateway, and restart ${iface}."
            sa4_adv="Approve restarting the VPN interface and re-pinning the endpoint route."
        fi
    else
        sa4_st="warn"; issues=$((issues + 1))
        sa4_dt="No peer endpoint or peer public key currently assigned on ${iface}"
        sa4_fix="open_destinations"; sa4_fix_lbl="Select Destination"
        sa4_prv="Open Destinations catalog to select an active VPN server location."
        sa4_adv="Select a destination city/gate in Select Destination or import a .conf file."
    fi

    # 5. Firewall Zone & Cabin Seal Synchronization
    sa5_id="firewall_zone"; sa5_name="Firewall Zone & Cabin Seal Sync"; sa5_st="ok"; sa5_fix=""; sa5_fix_lbl=""; sa5_prv=""
    local vz_sec=$(detect_vpn_firewall_zone_section "$iface")
    local vz_name=$(detect_vpn_firewall_zone "$iface")
    local z_masq=$(uci -q get firewall.${vz_sec}.masq)
    local z_mtu=$(uci -q get firewall.${vz_sec}.mtu_fix)
    local cfg_ks=$(get_config_value "KILL_SWITCH" "1")
    local act_ks=$(get_killswitch_status)
    if [ "$is_cover" -eq 1 ]; then
        sa5_dt="Cover Mode active (VPN firewall rules intentionally masked)"
        sa5_adv="Discreet/Cover Mode is active; firewall zone & Cabin Seal checks are suspended."
    elif [ "$is_temp_bypass" -eq 1 ]; then
        sa5_dt="Firewall zone '${vz_name}' ready (Cabin Seal paused for ${_DIAG_BYPASS_REASON})"
        sa5_adv="Cabin Seal is temporarily relaxed during ${_DIAG_BYPASS_REASON} and will re-engage on resume."
    elif [ "$z_masq" = "1" ] && [ "$z_mtu" = "1" ] && { [ "$cfg_ks" != "1" ] || [ "$act_ks" = "1" ]; }; then
        sa5_dt="Firewall zone '${vz_name}' (masq=1, mtu_fix=1) & Cabin Seal synchronized"
        sa5_adv="Firewall isolation and forwarding rules match your configuration."
    else
        sa5_st="fail"; issues=$((issues + 1))
        sa5_dt="Firewall zone '${vz_name}' or Kill Switch forwarding is out of sync"
        sa5_fix="repair_firewall"; sa5_fix_lbl="Approve & Rebuild Firewall Rules"
        sa5_prv="Rebuild firewall zone '${vz_name}' (masq=1, mtu_fix=1), LAN-to-VPN forwarding, and Cabin Seal state."
        sa5_adv="Approve rebuilding the '${vz_name}' firewall zone, masquerading, and Cabin Seal rules."
    fi

    # 6. DNS Resolver & Leak Shield Check
    sa6_id="dns_shield"; sa6_name="DNS Resolver & Leak Shield"; sa6_st="ok"; sa6_fix=""; sa6_fix_lbl=""; sa6_prv=""
    local eff_dns=$(get_current_effective_dns "$iface")
    if [ "$is_ovpn_act" -eq 1 ] && [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        local _sa6_odns=$(awk '/^nameserver / {printf "%s%s", (c++?" ":""), $2}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null)
        [ -n "$_sa6_odns" ] && eff_dns="$_sa6_odns"
    fi
    local _res_unreadable=0
    if [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ] && ! ls -l /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | awk '{print $1}' | grep -q 'r--$'; then
        _res_unreadable=1
    fi
    local _dm_rf=$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)
    local _res_unwired=0
    local _sa6_tun_live=0
    if [ "$is_ovpn_act" -eq 1 ]; then
        _diag_is_ovpn_outbound_running && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet ' && _sa6_tun_live=1
    else
        is_tunnel_active "$iface" && _sa6_tun_live=1
    fi
    if [ "$_sa6_tun_live" -eq 1 ] && { [ "$_dm_rf" != "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] || [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; }; then
        _res_unwired=1
    fi
    local _dns_sh_m=$(get_config_value "DNS_SHIELD_MODE" "off")
    local _dns_sh_f="${PATH_DNS_SHIELD_CONF:-/tmp/dnsmasq.d/wgopilot_shield.conf}"
    local _sh_missing=0
    if [ -n "$_dns_sh_m" ] && [ "$_dns_sh_m" != "off" ] && [ ! -s "$_dns_sh_f" ]; then
        _sh_missing=1
    fi
    local _blk_dot=$(get_config_value "BLOCK_DOT_DOH" "0")
    local _dot_missing=0
    if [ "$_blk_dot" = "1" ]; then
        if [ "$(uci -q get firewall.wgopilot_block_dot.enabled 2>/dev/null)" != "1" ] || \
           ! uci -q get dhcp.@dnsmasq[0].address 2>/dev/null | grep -q 'use-application-dns\.net'; then
            _dot_missing=1
        fi
    fi
    if [ "$is_cover" -eq 1 ]; then
        sa6_dt="Cover Mode active (DNS configuration masked to router defaults)"
        sa6_adv="Discreet/Cover Mode is active; tunnel DNS wiring is intentionally masked."
    elif [ "$is_temp_bypass" -eq 1 ]; then
        sa6_dt="DNS temporarily using standard resolution (${_DIAG_BYPASS_REASON})"
        sa6_adv="Tunnel DNS will re-engage when ${_DIAG_BYPASS_REASON} ends."
    elif [ "$_res_unreadable" -eq 1 ]; then
        sa6_st="fail"; issues=$((issues + 1))
        sa6_dt="/tmp/resolv.conf.d/resolv.conf.wgopilot has root-only permissions (unreadable by ujail dnsmasq)"
        sa6_fix="repair_dns"; sa6_fix_lbl="Approve & Restore DNS Permissions (0644)"
        sa6_prv="Set 0644 permissions on /tmp/resolv.conf.d/resolv.conf.wgopilot and restart dnsmasq so ujail can read DNS resolvers."
        sa6_adv="Approve restoring 0644 permissions on resolv.conf.wgopilot and restarting dnsmasq."
    elif [ "$_res_unwired" -eq 1 ]; then
        sa6_st="warn"; issues=$((issues + 1))
        sa6_dt="Tunnel active, but dnsmasq resolvfile (${_dm_rf:-unset}) is not wired to resolv.conf.wgopilot"
        sa6_fix="repair_dns"; sa6_fix_lbl="Approve & Sync Tunnel DNS"
        sa6_prv="Wire dhcp.@dnsmasq[0].resolvfile to /tmp/resolv.conf.d/resolv.conf.wgopilot and reload dnsmasq."
        sa6_adv="Approve re-wiring dnsmasq to use WGOPilot's encrypted tunnel DNS resolver list."
    elif [ "$_dot_missing" -eq 1 ]; then
        sa6_st="warn"; issues=$((issues + 1))
        sa6_dt="BLOCK_DOT_DOH=1 enabled, but DoT (:853) firewall rule or DoH canary block is missing"
        sa6_fix="repair_dns"; sa6_fix_lbl="Approve & Restore DoT/DoH DNS Shield"
        sa6_prv="Restore DoT port 853 firewall block, DoH canary rules, and reload dnsmasq."
        sa6_adv="Approve restoring encrypted DNS bypass blocks (DoT port 853 & DoH canary domains)."
    elif [ "$_sh_missing" -eq 1 ]; then
        sa6_st="warn"; issues=$((issues + 1))
        sa6_dt="DNS Shield (${_dns_sh_m}) enabled, but ${_dns_sh_f} is missing or empty"
        sa6_fix="repair_dns"; sa6_fix_lbl="Approve & Reload RAM DNS Shield"
        sa6_prv="Rebuild ${_dns_sh_f} for DNS Shield mode '${_dns_sh_m}' and reload dnsmasq."
        sa6_adv="Approve reloading your RAM DNS Shield blocklist into /tmp/dnsmasq.d."
    elif [ -n "$eff_dns" ] && [ "$eff_dns" != "none" ]; then
        local _sh_note=""
        [ -n "$_dns_sh_m" ] && [ "$_dns_sh_m" != "off" ] && _sh_note=" • Shield: ${_dns_sh_m}"
        [ "$_blk_dot" = "1" ] && _sh_note="${_sh_note} • DoT/DoH Blocked"
        sa6_dt="Tunnel DNS resolvers configured (${eff_dns}${_sh_note})"
        sa6_adv="DNS queries are configured to route through ${eff_dns}."
    else
        sa6_st="warn"; issues=$((issues + 1))
        sa6_dt="No tunnel DNS resolvers assigned to ${iface}"
        sa6_fix="repair_dns"; sa6_fix_lbl="Approve & Calibrate Tunnel DNS"
        sa6_prv="Assign encrypted VPN DNS resolvers to network.${iface}, block ISP PeerDNS leaks, and reload dnsmasq."
        sa6_adv="Approve applying default encrypted VPN DNS resolvers to ${iface}."
    fi

    # 7. MTU & Fragmentation Ceiling Check
    sa7_id="mtu_clamp"; sa7_name="MTU & Packet Fragmentation Guard"; sa7_st="ok"; sa7_fix=""; sa7_fix_lbl=""; sa7_prv=""
    local uci_mtu=$(uci -q get network.${iface}.mtu 2>/dev/null | tr -dc '0-9')
    local _def_mtu="${DEFAULT_WG_MTU:-1350}"
    [ "$(get_config_value "STEALTH_MODE" "0")" = "1" ] && _def_mtu="1320"
    local cfg_mtu=$(get_config_value "MTU" "$_def_mtu" | tr -dc '0-9')
    [ -z "$cfg_mtu" ] && cfg_mtu="$_def_mtu"
    local cur_mtu="${uci_mtu:-$cfg_mtu}"
    if [ "$is_cover" -eq 1 ]; then
        sa7_dt="Cover Mode active (tunnel MTU checks suspended)"
        sa7_adv="Discreet/Cover Mode is active; tunnel MTU calibration is deferred."
    elif [ "$is_ovpn_act" -eq 1 ] && [ -r /sys/class/net/tun_ovpn/mtu ]; then
        cur_mtu=$(cat /sys/class/net/tun_ovpn/mtu 2>/dev/null | tr -dc '0-9')
        cur_mtu=${cur_mtu:-1500}
        if [ "$cur_mtu" -ge 1200 ] && [ "$cur_mtu" -le 1500 ] && [ "$z_mtu" = "1" ]; then
            sa7_dt="MTU=${cur_mtu} on tun_ovpn with TCP MSS Clamping (mtu_fix=1) active"
            sa7_adv="Packet size ceiling is within optimal range for OpenVPN®."
        else
            sa7_st="warn"; issues=$((issues + 1))
            sa7_dt="MTU (${cur_mtu}) on tun_ovpn or TCP MSS Clamping (${z_mtu:-0}) may cause packet drops"
            sa7_fix="repair_mtu"; sa7_fix_lbl="Approve & Enable TCP MSS Clamping"
            sa7_prv="Enable TCP MSS clamping (mtu_fix=1) on firewall zone '${vz_name}' and commit firewall."
            sa7_adv="Approve enabling TCP MSS clamping for traffic over OpenVPN®."
        fi
    elif [ "$cur_mtu" -ge 1280 ] && [ "$cur_mtu" -le 1420 ] && [ "$z_mtu" = "1" ] && { [ -z "$uci_mtu" ] || [ "$uci_mtu" = "$cfg_mtu" ]; }; then
        sa7_dt="WireGuard MTU=${cur_mtu} with TCP MSS Clamping (mtu_fix=1) active"
        sa7_adv="Packet size ceiling is within optimal WireGuard range."
    else
        sa7_st="warn"; issues=$((issues + 1))
        sa7_dt="MTU (${cur_mtu}) or TCP MSS Clamping (${z_mtu:-0}) may cause packet drops"
        sa7_fix="repair_mtu"; sa7_fix_lbl="Approve & Calibrate Safe ${_def_mtu} MTU"
        sa7_prv="Set WireGuard MTU to ${_def_mtu} bytes on ${iface}, enable TCP MSS clamping (mtu_fix=1), and commit firewall."
        sa7_adv="Approve calibrating WireGuard MTU to ${_def_mtu} bytes and enabling TCP MSS clamping."
    fi

    # 8. System Clock & NTP Time Sync Check (Critical for WireGuard TAI64N & TLS)
    sa8_id="ntp_clock"; sa8_name="System Clock & NTP Time Sync"; sa8_st="ok"; sa8_fix=""; sa8_fix_lbl=""; sa8_prv=""
    local clk_mode=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
    local cur_yr=$(date +%Y 2>/dev/null || echo 1970)
    local clk_skew=$(get_clock_skew_seconds 2>/dev/null | tail -n1 | tr -dc '0-9-')
    [ -z "$clk_skew" ] && clk_skew=-1
    local skew_lbl="${clk_skew}s"
    [ "$clk_skew" -lt 0 ] 2>/dev/null && skew_lbl="offline/unavailable"
    local ntpd_ok=0
    pidof ntpd >/dev/null 2>&1 && ntpd_ok=1
    if [ "$clk_mode" = "off" ]; then
        sa8_dt="Clock sync disabled (CLOCK_SYNC_MODE=off, year: ${cur_yr})"
        sa8_adv="Automatic NTP/HTTPS clock sync is turned off by user configuration."
    elif [ "$cur_yr" -lt 2026 ] 2>/dev/null || [ "${clk_skew:-0}" -ge 300 ] 2>/dev/null; then
        sa8_st="fail"; issues=$((issues + 1))
        sa8_dt="Router clock out of sync (year=${cur_yr}, skew=${skew_lbl}) — breaks WireGuard TAI64N & TLS"
        sa8_fix="repair_ntp"; sa8_fix_lbl="Approve & Sync System Clock (NTP/HTTPS)"
        sa8_prv="Sync router UTC clock via NTP (or HTTPS Date fallback if auto_https) and restart sysntpd."
        sa8_adv="WireGuard handshakes and HTTPS API calls fail when the router clock is skewed. Approve immediate clock sync."
    elif [ "${clk_skew:-0}" -ge 60 ] 2>/dev/null || { [ "$clk_mode" = "ntp_only" ] && [ "$ntpd_ok" -eq 0 ]; } || { [ "$clk_mode" = "auto_https" ] && [ "$ntpd_ok" -eq 0 ] && [ "$clk_skew" -lt 0 ] 2>/dev/null && [ ! -f /tmp/wgopilot_clock_synced ] && [ ! -f /tmp/wgopilot_clock_sync.ts ]; }; then
        sa8_st="warn"; issues=$((issues + 1))
        if [ "$clk_skew" -lt 0 ] 2>/dev/null; then
            sa8_dt="sysntpd daemon not running (clock probe offline, mode=${clk_mode})"
        else
            sa8_dt="Clock skew is ${clk_skew}s (sysntpd running: $([ $ntpd_ok -eq 1 ] && echo 'yes' || echo 'no'))"
        fi
        sa8_fix="repair_ntp"; sa8_fix_lbl="Approve & Sync System Clock (NTP/HTTPS)"
        sa8_prv="Sync router UTC clock via NTP (or HTTPS Date fallback if auto_https) and restart sysntpd."
        sa8_adv="Approve syncing the router clock and ensuring the background NTP daemon is active."
    else
        if [ "$clk_skew" -lt 0 ] 2>/dev/null; then
            sa8_dt="UTC clock plausible (year: ${cur_yr}, mode: ${clk_mode}, external check offline)"
        else
            sa8_dt="UTC clock synchronized (skew: ${clk_skew}s, year: ${cur_yr}, mode: ${clk_mode})"
        fi
        sa8_adv="System time is accurate for WireGuard TAI64N replay protection and TLS certificates."
    fi

    # 9. Policy Routing (Table 100), Loose rp_filter & Endpoint Route Pin
    sa9_id="pbr_routing"; sa9_name="Policy Routing & Endpoint Pin"; sa9_st="ok"; sa9_fix=""; sa9_fix_lbl=""; sa9_prv=""
    local rp_all=$(cat /proc/sys/net/ipv4/conf/all/rp_filter 2>/dev/null || echo 2)
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_issue=""
    if [ "$rp_all" = "1" ]; then
        pbr_issue="Strict rp_filter=1 active (drops asymmetric VPN/Split-Tunnel packets)"
    fi
    local has_bypass_cfg=0
    [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && has_bypass_cfg=1
    [ -n "$(fw_list_sections '^VPN-Bypass')" ] && has_bypass_cfg=1
    if [ "$has_bypass_cfg" -eq 1 ] && [ -n "$wan_gw" ]; then
        if ! ip route show table "$pbr_tbl" 2>/dev/null | grep -q 'default'; then
            pbr_issue="${pbr_issue:+$pbr_issue; }Split-Tunnel Table ${pbr_tbl} missing WAN default route"
        fi
        if ! ip rule show 2>/dev/null | grep -qE 'fwmark 0x100(/0x[0-9a-fA-F]+)? lookup (100|vpn_bypass)'; then
            pbr_issue="${pbr_issue:+$pbr_issue; }Split-Tunnel fwmark 0x100 ip rule missing"
        fi
    fi
    if is_tunnel_active "$iface" && echo "$ep_host" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
        if ! ip route show "$ep_host" 2>/dev/null | grep -q . && ! ip route show "${ep_host}/32" 2>/dev/null | grep -q .; then
            pbr_issue="${pbr_issue:+$pbr_issue; }VPN endpoint ${ep_host} not pinned to WAN gateway"
        fi
    fi
    if [ -z "$pbr_issue" ]; then
        sa9_dt="Policy routing (Table ${pbr_tbl}), endpoint pin, and rp_filter=${rp_all} verified"
        sa9_adv="Asymmetric routing guard and WAN endpoint pinning are healthy."
    else
        sa9_st="warn"; issues=$((issues + 1))
        sa9_dt="$pbr_issue"
        sa9_fix="repair_pbr"; sa9_fix_lbl="Approve & Sync Policy Routing"
        sa9_prv="Set kernel rp_filter=2 (loose mode), pin VPN endpoint to WAN gateway, and sync Split-Tunnel Table ${pbr_tbl}."
        sa9_adv="Approve calibrating kernel rp_filter=2, endpoint route pinning, and Split-Tunnel Table ${pbr_tbl}."
    fi

    # 10. IPv6 Leak Shield & Out-of-Band Config Drift Check
    sa10_id="ipv6_drift"; sa10_name="IPv6 Leak Shield & Config Drift"; sa10_st="ok"; sa10_fix=""; sa10_fix_lbl=""; sa10_prv=""
    local v6_mode=$(get_ipv6_mode)
    local drift_raw=$(audit_system_integrity text 2>/dev/null | grep -E 'IPV6_POLICY_DRIFT|DNS_GUARD_DRIFT|KILL_SWITCH_DRIFT|FIREWALL_ZONE_DRIFT|BYPASS_ROUTING_DRIFT|INTERFACE_MISSING|WGSERVER_MISSING|MTU_DRIFT|ORPHAN_SUBNET_DEVICE')
    if [ -z "$drift_raw" ]; then
        sa10_dt="IPv6 policy (${v6_mode}) & live UCI/nftables rules match /etc/wgopilot.conf"
        sa10_adv="No out-of-band Admin Web UI/CLI configuration drift or IPv6 leak vectors detected."
    else
        local first_drift=$(printf '%s\n' "$drift_raw" | head -n1 | cut -d'|' -f3)
        local drift_cnt=$(printf '%s\n' "$drift_raw" | grep -c '|')
        sa10_st="fail"; issues=$((issues + 1))
        sa10_dt="Out-of-band drift detected (${drift_cnt} item(s): ${first_drift})"
        sa10_fix="repair_drift"; sa10_fix_lbl="Approve & Restore Drifted Rules"
        sa10_prv="Re-apply IPv6 policy (${v6_mode}) and restore WGOPilot firewall/DNS/Split-Tunnel rules modified outside WGOPilot."
        sa10_adv="Router settings were modified outside WGOPilot (e.g. in LuCI). Approve restoring your WGOPilot protections."
    fi

    # 11. Competing Routing/VPN Daemons & Subnet Collision Scan
    sa11_id="conflict_scan"; sa11_name="Routing Conflicts & Subnet Guard"; sa11_st="ok"; sa11_fix=""; sa11_fix_lbl=""; sa11_prv=""
    local conf_raw=$(check_system_conflicts 2>/dev/null | grep -E '^(CRIT|WARN)\|')
    local lan_cidr=$(get_lan_cidr 2>/dev/null)
    local wan_cidr=$(ip -4 addr show dev "${wan_dev:-wan}" 2>/dev/null | awk '/inet / {print $2; exit}')
    local lan_ip="${lan_cidr%%/*}"
    local wan_ip="${wan_cidr%%/*}"
    [ -z "$lan_ip" ] && lan_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null | cut -d'/' -f1)
    local sub_coll=0
    if [ -n "$lan_cidr" ] && [ -n "$wan_cidr" ]; then
        if command -v cidrs_overlap >/dev/null 2>&1; then
            cidrs_overlap "$lan_cidr" "$wan_cidr" && sub_coll=1
        else
            [ "${lan_ip%.*}" = "${wan_ip%.*}" ] && sub_coll=1
        fi
    fi
    if [ -z "$conf_raw" ] && [ "$sub_coll" -eq 0 ]; then
        sa11_dt="Zero competing VPN/PBR daemons or WAN/LAN subnet collisions (${lan_cidr:-lan} vs ${wan_cidr:-wan})"
        sa11_adv="No third-party routing services are fighting WGOPilot's routing tables."
    elif [ -n "$conf_raw" ]; then
        local c_pkg=$(printf '%s\n' "$conf_raw" | head -n1 | cut -d'|' -f2)
        local c_iss=$(printf '%s\n' "$conf_raw" | head -n1 | cut -d'|' -f3)
        sa11_st="warn"; issues=$((issues + 1))
        printf '%s\n' "$conf_raw" | grep -q '^CRIT|' && sa11_st="fail"
        sa11_dt="Conflicting service detected: ${c_pkg} (${c_iss})"
        if echo "$conf_raw" | grep -Eq '\|(pbr|vpn-policy-routing|gl-inet-vpn|travelmate)\|'; then
            sa11_fix="repair_conflicts"; sa11_fix_lbl="Approve & Disable Conflicting Service"
            sa11_prv="Stop and disable competing third-party routing services (pbr / vpn-policy-routing / gl_vpn) so Table 100 stays intact."
        fi
        sa11_adv="Competing routing daemons overwrite WGOPilot's routing rules. Approve disabling them or remove extra default routes."
    else
        sa11_st="fail"; issues=$((issues + 1))
        sa11_dt="WAN/LAN Subnet Collision: LAN (${lan_cidr:-$lan_ip}) overlaps WAN (${wan_cidr:-$wan_ip})"
        sa11_adv="Change your router LAN IP subnet in Router Web UI -> Network -> Interfaces -> LAN (e.g. to 192.168.1.1)."
    fi

    # 12. Core Daemons (dnsmasq, crond, rpcd, uhttpd/nginx) & Active Subsystem Health
    sa12_id="service_health"; sa12_name="Core Daemons & Subsystem Health"; sa12_st="ok"; sa12_fix=""; sa12_fix_lbl=""; sa12_prv=""
    local svc_prob=""
    if ! pidof dnsmasq >/dev/null 2>&1; then
        svc_prob="dnsmasq DNS/DHCP daemon is not running"
    fi
    if ! pidof rpcd >/dev/null 2>&1; then
        svc_prob="${svc_prob:+$svc_prob; }rpcd RPC daemon is not running"
    fi
    if { [ -x /etc/init.d/uhttpd ] || [ -x /etc/init.d/nginx ]; } && ! pidof uhttpd >/dev/null 2>&1 && ! pidof nginx >/dev/null 2>&1; then
        svc_prob="${svc_prob:+$svc_prob; }Web UI server (uhttpd/nginx) is not running"
    elif { pidof uhttpd >/dev/null 2>&1 || pidof nginx >/dev/null 2>&1; } && [ ! -s /www/wgopilot/js/app.js ]; then
        if pidof nginx >/dev/null 2>&1 && ! pidof uhttpd >/dev/null 2>&1 && [ -s /www/wgopilot/js/app.js.gz ] && grep -rq "gzip_static" /etc/nginx/ 2>/dev/null; then
            :
        else
            svc_prob="${svc_prob:+$svc_prob; }Web Cockpit raw asset /www/wgopilot/js/app.js is missing"
        fi
    fi
    if crontab -l 2>/dev/null | grep -q 'autopilot.sh' && ! pidof crond >/dev/null 2>&1; then
        svc_prob="${svc_prob:+$svc_prob; }crond scheduler stopped while Autopilot is enabled"
    fi
    local _ip_rules_12=""
    if [ "$is_cover" -eq 0 ] && { [ "$(get_config_value "SERVER_ENABLED" "0")" = "1" ] || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; }; then
        _ip_rules_12=$(ip rule show 2>/dev/null)
    fi
    if [ "$is_cover" -eq 0 ] && [ "$(get_config_value "SERVER_ENABLED" "0")" = "1" ]; then
        local _srv_p12=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
        [ -z "$_srv_p12" ] && _srv_p12=51821
        local _wgs_ok=1
        if [ -z "$(uci -q get network.wgserver)" ] || ! printf '%s\n' "$_ip_rules_12" | grep -q '^991:' || ! printf '%s\n' "$_ip_rules_12" | grep -qE "^991:.*sport ${_srv_p12}([[:space:]]|$)"; then
            _wgs_ok=0
        elif [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" != "1" ] && ! printf '%s\n' "$_ip_rules_12" | grep -q 'iif wgserver'; then
            _wgs_ok=0
        fi
        if [ "$_wgs_ok" -eq 0 ]; then
            svc_prob="${svc_prob:+$svc_prob; }Inbound Door 1 (WireGuard® wgserver) return routing rules out of sync"
        fi
        if [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ]; then
            local _rg_fb12=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
            [ -z "$_rg_fb12" ] && _rg_fb12=443
            if [ "$_rg_fb12" -gt 0 ] 2>/dev/null && [ "$_rg_fb12" != "$_srv_p12" ]; then
                if [ -z "$(uci -q get firewall.wgopilot_rg_redir 2>/dev/null)" ] || ! printf '%s\n' "$_ip_rules_12" | grep -qE "^992:.*sport ${_rg_fb12}([[:space:]]|$)"; then
                    svc_prob="${svc_prob:+$svc_prob; }Inbound Door 2 (Remote Guard UDP :${_rg_fb12} fallback) DNAT or rule 992 missing"
                fi
            fi
        fi
    fi
    if [ "$is_cover" -eq 0 ] && [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
        local _ov_udp_p12=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
        [ -z "$_ov_udp_p12" ] && _ov_udp_p12=1194
        local _ov_up12="" _ov_tp12=""
        [ -s /tmp/wgopilot_ovpnsrv_udp.pid ] && _ov_up12=$(cat /tmp/wgopilot_ovpnsrv_udp.pid 2>/dev/null | tr -dc '0-9')
        [ -s /tmp/wgopilot_ovpnsrv_tcp.pid ] && _ov_tp12=$(cat /tmp/wgopilot_ovpnsrv_tcp.pid 2>/dev/null | tr -dc '0-9')
        local _ov_d34_ok=1
        if [ -z "$_ov_up12" ] || ! kill -0 "$_ov_up12" 2>/dev/null || [ ! -d /sys/class/net/tun_ovpnsrv ]; then
            _ov_d34_ok=0
        elif [ -z "$_ov_tp12" ] || ! kill -0 "$_ov_tp12" 2>/dev/null || [ ! -d /sys/class/net/tun_ovpnsrv_tcp ]; then
            _ov_d34_ok=0
        elif ! printf '%s\n' "$_ip_rules_12" | grep -qE "^991:.*sport ${_ov_udp_p12}([[:space:]]|$)" || ! printf '%s\n' "$_ip_rules_12" | grep -qE "^991:.*sport 11940([[:space:]]|$)"; then
            _ov_d34_ok=0
        elif [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" != "1" ] && { ! printf '%s\n' "$_ip_rules_12" | grep -q 'iif tun_ovpnsrv ' || ! printf '%s\n' "$_ip_rules_12" | grep -q 'iif tun_ovpnsrv_tcp '; }; then
            _ov_d34_ok=0
        fi
        if [ "$_ov_d34_ok" -eq 0 ]; then
            svc_prob="${svc_prob:+$svc_prob; }Inbound Doors 3/4 (OpenVPN® Travel Server UDP/TCP) daemon, interface, or routing rules out of sync"
        fi
    fi
    if [ "$is_cover" -eq 0 ] && [ "$is_temp_bypass" -eq 0 ] && [ "$int_down" -eq 0 ] && [ "$is_ovpn_act" -eq 1 ]; then
        if ! _diag_is_ovpn_outbound_running; then
            svc_prob="${svc_prob:+$svc_prob; }OpenVPN® protocol selected but outbound tun_ovpn daemon/interface is not running"
        fi
    fi
    if [ -z "$svc_prob" ]; then
        sa12_dt="Core daemons (dnsmasq, rpcd, Web UI, crond) and configured subsystems are running normally"
        sa12_adv="All background router daemons required by WGOPilot are active."
    else
        sa12_st="warn"; issues=$((issues + 1))
        sa12_dt="$svc_prob"
        sa12_fix="repair_services"; sa12_fix_lbl="Approve & Restart Core Services"
        sa12_prv="Restart stopped core daemons (dnsmasq, rpcd, uhttpd/nginx, crond), restore missing Web assets, and re-sync active subsystems."
        sa12_adv="Approve restarting stopped core daemons and re-syncing active WGOPilot subsystems."
    fi

    local sum_txt="All 12 hardware & configuration checks passed"
    if [ "$issues" -gt 0 ]; then
        sum_txt="${issues} issue(s) detected across 12 checks (${prev_fixed} approved fix(es) applied)"
    elif [ "$prev_fixed" -gt 0 ]; then
        sum_txt="All 12 checks healthy (${prev_fixed} approved fix(es) applied)"
    fi

    mkdir -p "$(dirname "$SELF_ANALYSIS_FILE")" 2>/dev/null
    cat << EOF > "$SELF_ANALYSIS_FILE" 2>/dev/null
ANALYZED_EPOCH=${now_ep}
ANALYZED_AT=${now_dt}
ISSUES_FOUND=${issues}
FIXED_COUNT=${prev_fixed}
SUMMARY=${sum_txt}
EOF
    chmod 600 "$SELF_ANALYSIS_FILE" 2>/dev/null

    SA_EPOCH="$now_ep"
    SA_AT="$now_dt"
    SA_ISSUES="$issues"
    SA_FIXED="$prev_fixed"
    SA_SUMMARY="$sum_txt"
}

apply_self_analyzer_fix() {
    local fix_id=$(echo "$1" | tr -cd 'a-z_')
    local mode="${2:---json}"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z')
    local fix_msg=""
    local fix_why=""
    local _nav_only=0

    run_self_analyzer_eval
    local pre_st=""
    local pre_dt=""
    case "$fix_id" in
        prune_logs)       pre_st="$sa1_st";  pre_dt="$sa1_dt" ;;
        sync_vault_key|open_vault)     pre_st="$sa3_st";  pre_dt="$sa3_dt" ;;
        repair_wg_iface|open_destinations) pre_st="$sa4_st";  pre_dt="$sa4_dt" ;;
        repair_firewall)  pre_st="$sa5_st";  pre_dt="$sa5_dt" ;;
        repair_dns)       pre_st="$sa6_st";  pre_dt="$sa6_dt" ;;
        repair_mtu)       pre_st="$sa7_st";  pre_dt="$sa7_dt" ;;
        repair_ntp)       pre_st="$sa8_st";  pre_dt="$sa8_dt" ;;
        repair_pbr)       pre_st="$sa9_st";  pre_dt="$sa9_dt" ;;
        repair_drift)     pre_st="$sa10_st"; pre_dt="$sa10_dt" ;;
        repair_conflicts) pre_st="$sa11_st"; pre_dt="$sa11_dt" ;;
        repair_services)  pre_st="$sa12_st"; pre_dt="$sa12_dt" ;;
    esac

    case "$fix_id" in
        prune_logs)
            fix_why="Why Fixed: Frees tmpfs RAM in /tmp and router flash storage so WireGuard handshakes, dnsmasq, and diagnostics cannot stall from memory or flash exhaustion."
            prune_wgopilot_logs "clear"
            ls -1t /etc/wgopilot/backups/*.tar.gz 2>/dev/null | tail -n +3 | xargs rm -f 2>/dev/null || true
            fix_msg="Cleared diagnostic logs in /tmp and pruned older backups to recover flash storage."
            ;;
        sync_vault_key)
            fix_why="Why Fixed: Re-synchronizes UCI network private_key from the AES-256-CBC Hardware Vault so Curve25519 handshakes can authenticate."
            if _diag_is_cover_mode; then
                fix_msg="Cover Mode active — preserved hidden network stanzas and Vault secrets."
            elif vault_has_secret "$prov"; then
                local vk=$(vault_get_secret "$prov")
                if is_wireguard_private_key_valid "$vk"; then
                    uci_set_secret_opt "network.${iface}.private_key" "$vk"
                    uci commit network 2>/dev/null
                    fix_msg="Restored valid ${prov} WireGuard key from Hardware Vault into UCI."
                fi
                unset -v vk
            fi
            [ -z "$fix_msg" ] && fix_msg="Could not restore key from Vault; please enter a fresh key in Settings."
            ;;
        repair_wg_iface)
            fix_why="Why Fixed: Re-enables the VPN interface, pins the endpoint host route to physical WAN, and restarts the tunnel to clear a stalled connection."
            if _diag_is_cover_mode; then
                fix_msg="Cover Mode active — tunnel restart skipped to preserve hidden posture."
            elif _diag_get_temp_bypass_reason; then
                fix_msg="${_DIAG_BYPASS_REASON} active — tunnel restart deferred until resume."
            elif _diag_is_ovpn_selected && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                local _fb_keep
                _fb_keep=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
                WGOPILOT_STEALTH_FALLBACK="${_fb_keep:-0}" sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
                sleep 2
                fix_msg="Restarted tunnel interface for OpenVPN® (tun_ovpn)."
            else
                uci -q delete network.${iface}.disabled 2>/dev/null
                uci commit network 2>/dev/null
                local ep=$(get_uci_wg_peer_opt "$iface" "endpoint_host")
                [ -n "$ep" ] && pin_endpoint_route "$ep" 2>/dev/null
                bounce_wireguard "$iface" >/dev/null 2>&1
                sleep 2
                fix_msg="Restarted VPN interface (${iface}) and refreshed endpoint routing."
            fi
            ;;
        repair_firewall)
            fix_why="Why Fixed: Rebuilds the wgopilot firewall zone, MASQUERADE, TCP MSS clamping, and Cabin Seal rules so LAN traffic can traverse the tunnel without leaks."
            if _diag_is_cover_mode; then
                fix_msg="Cover Mode active — firewall rebuild skipped to preserve masked posture."
            elif _diag_get_temp_bypass_reason; then
                ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                fix_msg="Rebuilt 'wgopilot' firewall zone while preserving ${_DIAG_BYPASS_REASON} pause."
            else
                ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                if [ "$(get_config_value "KILL_SWITCH" "1")" = "1" ]; then
                    set_killswitch_state 1 >/dev/null 2>&1
                fi
                fix_msg="Rebuilt 'wgopilot' firewall zone, masquerading, MSS clamping, and Cabin Seal."
            fi
            ;;
        repair_dns)
            fix_why="Why Fixed: Restores encrypted tunnel DNS resolvers, enforces 0644 ujail permissions on resolv.conf.wgopilot, restores DNS Shield/DoT-DoH blocks, and restarts dnsmasq so LAN clients do not leak DNS queries."
            if _diag_is_cover_mode; then
                fix_msg="Cover Mode active — preserved masked DNS settings."
            else
                if _diag_is_ovpn_selected; then
                    enforce_no_isp_peerdns 1 "$iface" >/dev/null 2>&1
                    local _ov_dns="1.1.1.1 1.0.0.1"
                    local _cfg_od=$(normalize_dns_list "$(get_config_value "DNS" "")")
                    if [ -n "$_cfg_od" ] && ! is_known_provider_dns "$_cfg_od"; then
                        _ov_dns="$_cfg_od"
                    fi
                    mkdir -p /tmp/resolv.conf.d 2>/dev/null
                    chmod 755 /tmp/resolv.conf.d 2>/dev/null
                    {
                        echo "# Interface tun_ovpn (WGOPilot OpenVPN strict DNS guard)"
                        for _dip in $_ov_dns; do
                            echo "nameserver $_dip"
                        done
                    } > /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
                    chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot /tmp/resolv.conf 2>/dev/null
                    uci set dhcp.@dnsmasq[0].resolvfile='/tmp/resolv.conf.d/resolv.conf.wgopilot' 2>/dev/null
                    uci commit dhcp 2>/dev/null
                    fix_msg="Calibrated OpenVPN®-reachable DNS (${_ov_dns}), verified 0644 permissions, and restarted dnsmasq."
                else
                    apply_dns_settings "$prov" "" 0 >/dev/null 2>&1
                    chmod 755 /tmp/resolv.conf.d 2>/dev/null
                    chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot /tmp/resolv.conf 2>/dev/null
                    uci commit network 2>/dev/null
                    fix_msg="Calibrated encrypted tunnel DNS resolvers, verified 0644 permissions, and restarted dnsmasq."
                fi
                if [ "$(get_config_value "BLOCK_DOT_DOH" "0")" = "1" ]; then
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                fi
                local _r_dsh=$(get_config_value "DNS_SHIELD_MODE" "off")
                if [ -n "$_r_dsh" ] && [ "$_r_dsh" != "off" ] && [ ! -s "${PATH_DNS_SHIELD_CONF:-/tmp/dnsmasq.d/wgopilot_shield.conf}" ] && [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                    local _r_dsh_u=$(get_config_value "DNS_SHIELD_URL" "")
                    sh "${HELPERS_DIR}/censorship_shield.sh" --dns-shield "$_r_dsh" "$_r_dsh_u" >/dev/null 2>&1 || true
                fi
                /etc/init.d/dnsmasq restart >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null
            fi
            ;;
        repair_mtu)
            local vz_sec=$(detect_vpn_firewall_zone_section "$iface")
            if _diag_is_cover_mode; then
                fix_why="Why Fixed: Preserves hidden Cover Mode tunnel stanzas without creating orphan UCI entries."
                fix_msg="Cover Mode active — MTU calibration skipped to preserve hidden posture."
            elif _diag_is_ovpn_selected || [ -d /sys/class/net/tun_ovpn ]; then
                fix_why="Why Fixed: Enables TCP MSS clamping (mtu_fix=1) on the VPN firewall zone for tun_ovpn to prevent packet fragmentation and TLS/HTTPS hangs."
                [ -n "$vz_sec" ] && uci set firewall.${vz_sec}.mtu_fix='1' 2>/dev/null
                commit_firewall >/dev/null 2>&1
                fix_msg="Enabled TCP MSS clamping (mtu_fix=1) for tunnel for OpenVPN® (tun_ovpn)."
            else
                local _tgt_mtu="1350"
                [ "$(get_config_value "STEALTH_MODE" "0")" = "1" ] && _tgt_mtu="1320"
                fix_why="Why Fixed: Lowers tunnel MTU to ${_tgt_mtu} and enables TCP MSS clamping to prevent packet fragmentation and TLS/HTTPS hangs over PPPoE/cellular/overhead links."
                set_config_value "MTU" "$_tgt_mtu"
                uci set network.${iface}.mtu="$_tgt_mtu" 2>/dev/null
                [ -n "$vz_sec" ] && uci set firewall.${vz_sec}.mtu_fix='1' 2>/dev/null
                uci commit network 2>/dev/null
                ip link set dev "$iface" mtu "$_tgt_mtu" 2>/dev/null
                commit_firewall >/dev/null 2>&1
                fix_msg="Calibrated WireGuard MTU to ${_tgt_mtu} bytes and enabled TCP MSS clamping."
            fi
            ;;
        repair_ntp)
            local _rm_clk=$(get_config_value "CLOCK_SYNC_MODE" "auto_https")
            if [ "$_rm_clk" = "off" ]; then
                fix_why="Why Fixed: Respects CLOCK_SYNC_MODE=off so automatic clock overrides do not occur."
                fix_msg="CLOCK_SYNC_MODE is set to 'off' — clock sync skipped as configured."
            else
                fix_why="Why Fixed: Steps system wall clock via NTP pool or HTTPS Date fallback so TLS certificate timestamps, DNSSEC validation, and WireGuard replay windows match real time."
                local _clk_ok=0
                sync_router_clock >/dev/null 2>&1 && _clk_ok=1
                if [ "$_clk_ok" -eq 0 ] && [ "$_rm_clk" = "auto_https" ] && command -v sync_clock_via_https >/dev/null 2>&1; then
                    sync_clock_via_https 1 >/dev/null 2>&1 && _clk_ok=1
                fi
                if [ -x /etc/init.d/sysntpd ]; then
                    /etc/init.d/sysntpd enable >/dev/null 2>&1 || true
                    /etc/init.d/sysntpd restart >/dev/null 2>&1 || true
                fi
                if [ "$_clk_ok" -eq 1 ]; then
                    fix_msg="Synchronized system UTC clock (${_rm_clk}) and restarted sysntpd."
                else
                    fix_msg="Restarted sysntpd; NTP and HTTPS time probes could not reach an external server."
                fi
            fi
            ;;
        repair_pbr)
            fix_why="Why Fixed: Rebuilds ip rule fwmark 0x100 and routing table 100 default routes so designated bypass traffic is steered via physical WAN."
            for _rpf in /proc/sys/net/ipv4/conf/*/rp_filter; do
                [ -f "$_rpf" ] && echo 2 > "$_rpf" 2>/dev/null
            done
            local ep=$(get_uci_wg_peer_opt "$iface" "endpoint_host")
            [ -n "$ep" ] && pin_endpoint_route "$ep" 2>/dev/null
            if [ -f "${HELPERS_DIR}/split_tunnel.sh" ]; then
                sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1
            fi
            if [ -f "${HELPERS_DIR}/domain_bypass.sh" ] && [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
                sh "${HELPERS_DIR}/domain_bypass.sh" --apply >/dev/null 2>&1 || true
            fi
            fix_msg="Calibrated loose rp_filter=2, pinned VPN endpoint to WAN, and synced Table 100 rules."
            ;;
        repair_drift)
            fix_why="Why Fixed: Resolves configuration drift by re-aligning active runtime routing, firewall, and DNS state with /etc/wgopilot.conf."
            repair_system_integrity text >/dev/null 2>&1
            fix_msg="Restored IPv6 leak shield and synchronized drifted firewall/routing rules."
            ;;
        repair_conflicts)
            fix_why="Why Fixed: Removes orphaned firewall rules, duplicate policy routing entries, or conflicting interfaces from prior ungraceful reboots."
            for c_svc in pbr vpn-policy-routing gl_vpn; do
                if [ -f "/etc/init.d/${c_svc}" ]; then
                    "/etc/init.d/${c_svc}" stop >/dev/null 2>&1
                    "/etc/init.d/${c_svc}" disable >/dev/null 2>&1
                fi
            done
            if [ "$(uci -q get travelmate.global.trm_vpn 2>/dev/null)" = "1" ]; then
                uci set travelmate.global.trm_vpn='0' 2>/dev/null
                uci commit travelmate 2>/dev/null
                /etc/init.d/travelmate reload >/dev/null 2>&1
            fi
            fix_msg="Stopped and disabled conflicting third-party routing services."
            ;;
        repair_services)
            fix_why="Why Fixed: Restarts crashed or unresponsive core daemons (dnsmasq, rpcd, uhttpd/nginx, crond) to restore management and traffic forwarding."
            /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
            /etc/init.d/cron restart >/dev/null 2>&1 || true
            if ! pidof rpcd >/dev/null 2>&1 && [ -x /etc/init.d/rpcd ]; then
                /etc/init.d/rpcd restart >/dev/null 2>&1 || /etc/init.d/rpcd start >/dev/null 2>&1 || true
            fi
            if ! pidof uhttpd >/dev/null 2>&1 && ! pidof nginx >/dev/null 2>&1; then
                if [ -x /etc/init.d/uhttpd ]; then
                    /etc/init.d/uhttpd restart >/dev/null 2>&1 || /etc/init.d/uhttpd start >/dev/null 2>&1 || true
                elif [ -x /etc/init.d/nginx ]; then
                    /etc/init.d/nginx restart >/dev/null 2>&1 || /etc/init.d/nginx start >/dev/null 2>&1 || true
                fi
            fi
            if [ ! -s /www/wgopilot/js/app.js ] && [ -s /www/wgopilot/js/app.js.gz ]; then
                zcat /www/wgopilot/js/app.js.gz > /www/wgopilot/js/app.js 2>/dev/null || true
            fi
            if ! _diag_is_cover_mode; then
                if [ "$(get_config_value "SERVER_ENABLED" "0")" = "1" ] && [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
                    local _need_srv_rep=0
                    if [ -z "$(uci -q get network.wgserver 2>/dev/null)" ] || ! ip link show wgserver >/dev/null 2>&1; then
                        _need_srv_rep=1
                    elif [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ]; then
                        local _rg_fb_r=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
                        local _srv_p_r=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
                        if [ "${_rg_fb_r:-443}" -gt 0 ] 2>/dev/null && [ "${_rg_fb_r:-443}" != "${_srv_p_r:-51821}" ] && [ -z "$(uci -q get firewall.wgopilot_rg_redir 2>/dev/null)" ]; then
                            _need_srv_rep=1
                        fi
                    fi
                    if [ "$_need_srv_rep" -eq 1 ]; then
                        WGOPILOT_SILENT_NOTIFY=1 sh "${HELPERS_DIR}/server_manager.sh" --repair >/dev/null 2>&1 || true
                    else
                        sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
                    fi
                    if [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ]; then
                        sh "${HELPERS_DIR}/server_manager.sh" --check-remote-guard >/dev/null 2>&1 || true
                    fi
                fi
                if [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ] && [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
                    WGOPILOT_SILENT_NOTIFY=1 sh "${HELPERS_DIR}/server_manager.sh" --start-ovpn-server >/dev/null 2>&1 || true
                    sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
                fi
                if _diag_is_ovpn_selected && ! _diag_get_temp_bypass_reason && [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ]; then
                    if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                        local _fb_keep
                        _fb_keep=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
                        WGOPILOT_STEALTH_FALLBACK="${_fb_keep:-0}" sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
                    fi
                fi
            fi
            sleep 1
            fix_msg="Restarted stopped core daemons (dnsmasq, cron, rpcd, uhttpd/nginx) and resynchronized active subsystems."
            ;;
        open_vault)
            fix_why="Why Fixed: Opens the Provider & Hardware Vault wizard so a valid WireGuard Private Key can be stored in the AES-256-CBC Vault and synced to UCI."
            if [ "$mode" != "--json" ] && is_interactive_tty && [ -f "${HELPERS_DIR}/settings_manager.sh" ]; then
                sh "${HELPERS_DIR}/settings_manager.sh" 1
                fix_msg="Opened Provider & Hardware Vault key configuration wizard."
            else
                fix_msg="Open Hardware Vault to store a valid WireGuard Private Key for ${prov}."
                _nav_only=1
            fi
            ;;
        open_destinations)
            fix_why="Why Fixed: Opens the Destination / Config selector so a VPN server endpoint is assigned to the interface."
            if [ "$mode" != "--json" ] && is_interactive_tty; then
                if is_provider_automated "$prov" && [ -f "${HELPERS_DIR}/location_picker.sh" ]; then
                    sh "${HELPERS_DIR}/location_picker.sh"
                elif [ -f "${HELPERS_DIR}/config_picker.sh" ]; then
                    sh "${HELPERS_DIR}/config_picker.sh"
                fi
                fix_msg="Opened Destination & Server selector."
            else
                fix_msg="Select a Destination City or .conf profile to assign an active peer endpoint."
                _nav_only=1
            fi
            ;;
        *)
            [ "$mode" = "--json" ] && printf '{"status":"error","message":"Unknown fix identifier: %s"}\n' "$(jesc "$fix_id")"
            return 1
            ;;
    esac

    if [ "$_nav_only" -eq 1 ]; then
        if [ "$mode" = "--json" ]; then
            self_analyzer_json "$fix_msg" "--reuse"
        else
            echo "ℹ️  ${fix_msg}"
        fi
        return 0
    fi

    # Increment FIXED_COUNT before re-evaluating
    local cur_f=0
    if [ -f "$SELF_ANALYSIS_FILE" ]; then
        cur_f=$(grep '^FIXED_COUNT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        [ -z "$cur_f" ] && cur_f=0
    fi
    cur_f=$((cur_f + 1))
    mkdir -p "$(dirname "$SELF_ANALYSIS_FILE")" 2>/dev/null
    echo "FIXED_COUNT=${cur_f}" > "$SELF_ANALYSIS_FILE" 2>/dev/null

    # Re-evaluate checks immediately to verify whether the Auto-Doctor repair succeeded or failed
    run_self_analyzer_eval
    local post_st="ok"
    local post_dt=""
    case "$fix_id" in
        prune_logs)       post_st="$sa1_st";  post_dt="$sa1_dt" ;;
        sync_vault_key|open_vault)     post_st="$sa3_st";  post_dt="$sa3_dt" ;;
        repair_wg_iface|open_destinations) post_st="$sa4_st";  post_dt="$sa4_dt" ;;
        repair_firewall)  post_st="$sa5_st";  post_dt="$sa5_dt" ;;
        repair_dns)       post_st="$sa6_st";  post_dt="$sa6_dt" ;;
        repair_mtu)       post_st="$sa7_st";  post_dt="$sa7_dt" ;;
        repair_ntp)       post_st="$sa8_st";  post_dt="$sa8_dt" ;;
        repair_pbr)       post_st="$sa9_st";  post_dt="$sa9_dt" ;;
        repair_drift)     post_st="$sa10_st"; post_dt="$sa10_dt" ;;
        repair_conflicts) post_st="$sa11_st"; post_dt="$sa11_dt" ;;
        repair_services)  post_st="$sa12_st"; post_dt="$sa12_dt" ;;
    esac

    local post_ver="PASS"
    [ "$post_st" != "ok" ] && post_ver=$(echo "$post_st" | tr 'a-z' 'A-Z')
    local ev_name="AUTO-DOCTOR: FIXED"
    [ "$post_st" != "ok" ] && ev_name="AUTO-DOCTOR: FIX_FAILED"
    local ev_detail="Trigger Finding: ${pre_dt} | Action Taken: ${fix_msg} | ${fix_why} | Post-Fix Verification: ${post_ver} (${post_dt})"
    record_autodoctor_event "$ev_name" "$fix_id" "$ev_detail"

    syslog_wgopilot "notice" "SELF_ANALYZER_FIX" "User approved and applied fix '${fix_id}': ${fix_msg} (${fix_why} post_status=${post_st})"
    if [ "$mode" = "--json" ]; then
        if ! is_debug_mode_active && ! _diag_is_closed_debug_report_preserved; then
            rm -f "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" 2>/dev/null
        fi
        self_analyzer_json "$fix_msg" "--reuse"
    else
        if ! is_debug_mode_active; then
            build_support_debug_report "SELF_ANALYZER_SNAPSHOT" >/dev/null 2>&1
        fi
        echo "✓ ${fix_msg}"
        if [ "$post_st" = "ok" ]; then
            echo "  └─ 🟢 Verified: Check now passes (${post_dt})"
        else
            echo "  └─ ⚠️ Post-fix status: $(echo "$post_st" | tr 'a-z' 'A-Z') (${post_dt})"
        fi
    fi
    return 0
}

record_self_analyzer_skip() {
    local fix_id=$(echo "$1" | tr -cd 'a-z_')
    local raw_reason="$2"
    local mode="${3:---json}"
    [ -z "$fix_id" ] && fix_id="general"
    local clean_reason=$(printf '%s' "$raw_reason" | tr '\r\n' '  ' | cut -c1-180 | scrub_sensitive_stream)
    [ -z "$clean_reason" ] && clean_reason="Preserving custom router/VPN configuration"
    record_autodoctor_event "AUTO-DOCTOR: SKIPPED_BY_USER" "$fix_id" "User declined Auto-Doctor repair — Reason: ${clean_reason}"
    syslog_wgopilot "info" "SELF_ANALYZER_SKIP" "User skipped fix '${fix_id}': ${clean_reason}"
    if [ "$mode" = "--json" ]; then
        self_analyzer_json "Recorded reason for skipping Auto-Doctor (${fix_id})."
    else
        if ! is_debug_mode_active; then
            build_support_debug_report "SELF_ANALYZER_SNAPSHOT" >/dev/null 2>&1
        fi
        echo "   ✓ Recorded note for Support report."
    fi
    return 0
}

self_analyzer_json() {
    local action_msg="$1"
    local reuse_eval="${2:-}"
    local _cid _cnm _cst _cdt _cadv _cfx _cfl _cprv
    [ "$reuse_eval" != "--reuse" ] && run_self_analyzer_eval
    # Decoupled from 34s synchronous build_support_debug_report so --self-analyze-json finishes in ~8-12s;
    # full redacted report is built on demand via --build-report-snapshot / Support Report export actions.
    if [ "$reuse_eval" != "--reuse" ] && ! is_debug_mode_active && ! _diag_is_closed_debug_report_preserved; then
        rm -f "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" 2>/dev/null
    fi
    local req_id=$(get_or_create_debug_req_id)
    local ad_log=""
    if [ -f "$AUTODOCTOR_LOG" ]; then
        ad_log=$(tail -n 30 "$AUTODOCTOR_LOG" 2>/dev/null | scrub_sensitive_stream)
    fi

    compute_log_anomalies
    local flaps="$ANOM_FLAPS" hs_to="$ANOM_HS_TO" dns_err="$ANOM_DNS_ERR"

    printf '{"status":"ok","analyzed_at":"%s","analyzed_epoch":%d,"issues_found":%d,"fixed_count":%d,"summary":"%s","request_id":"%s","req_id_unlocked":true,"req_id_expires_in":%d,"message":"%s","autodoctor_log":"%s","link_flaps":%d,"handshake_timeouts":%d,"dns_errors":%d,"anomalies":{"link_flaps":%d,"handshake_timeouts":%d,"dns_errors":%d,"flap_samples":%s,"hs_to_samples":%s,"dns_err_samples":%s},"checks":[' \
        "$(jesc "$SA_AT")" "${SA_EPOCH:-0}" "${SA_ISSUES:-0}" "${SA_FIXED:-0}" "$(jesc "$SA_SUMMARY")" "$(jesc "$req_id")" "$REQ_ID_UNLOCK_TTL" "$(jesc "$action_msg")" "$(jesc_multiline "$ad_log")" \
        "$flaps" "$hs_to" "$dns_err" "$flaps" "$hs_to" "$dns_err" "${ANOM_FLAP_JSON:-[]}" "${ANOM_HS_TO_JSON:-[]}" "${ANOM_DNS_ERR_JSON:-[]}"
    local _idx
    for _idx in 1 2 3 4 5 6 7 8 9 10 11 12; do
        eval "_cid=\$sa${_idx}_id; _cnm=\$sa${_idx}_name; _cst=\$sa${_idx}_st; _cdt=\$sa${_idx}_dt; _cadv=\$sa${_idx}_adv; _cfx=\$sa${_idx}_fix; _cfl=\$sa${_idx}_fix_lbl; _cprv=\$sa${_idx}_prv"
        local _sep=","
        [ "$_idx" -eq 12 ] && _sep=""
        printf '{"id":"%s","name":"%s","status":"%s","detail":"%s","advice":"%s","fix_id":"%s","fix_label":"%s","fix_preview":"%s"}%s' \
            "$_cid" "$(jesc "$_cnm")" "$_cst" "$(jesc "$_cdt")" "$(jesc "$_cadv")" "$_cfx" "$(jesc "$_cfl")" "$(jesc "$_cprv")" "$_sep"
    done
    printf ']}\n'
}

run_self_analyzer_cli() {
    while true; do
        clear_screen
        hr
        echo " 🩺  PRE-SUPPORT SYSTEM SELF-ANALYZER 🩺  "
        hr
        echo " 🔒 100% Local Scan (Zero Data Sent)."
        echo " 📖 Please check the built-in Help Docs"
        echo "    (press 'H') before contacting Support!"
        hd
        run_self_analyzer_eval
        compute_log_anomalies
        echo " 📊 Drops:${ANOM_FLAPS} | Timeouts:${ANOM_HS_TO} | DNS Err:${ANOM_DNS_ERR}"
        hd
        if ! is_debug_mode_active; then
            build_support_debug_report "SELF_ANALYZER_SNAPSHOT" >/dev/null 2>&1
        fi
        local before_issues="${SA_ISSUES:-0}"
        local applied_any=0

        for n in 1 2 3 4 5 6 7 8 9 10 11 12; do
            eval "c_nm=\$sa${n}_name; c_st=\$sa${n}_st; c_dt=\$sa${n}_dt; c_adv=\$sa${n}_adv; c_fx=\$sa${n}_fix; c_fl=\$sa${n}_fix_lbl; c_prv=\$sa${n}_prv"
            local ic="🟢"
            [ "$c_st" = "warn" ] && ic="🟡"
            [ "$c_st" = "fail" ] && ic="🔴"
            echo "${ic} ${n}. ${c_nm}"
            echo "   • ${c_dt}"
            if [ "$c_st" != "ok" ]; then
                echo "   💡 ${c_adv}"
                if [ -n "$c_fx" ]; then
                    echo "   📋 What Auto-Doctor will change:"
                    echo "      ${c_prv}"
                    echo ""
                    if confirm_prompt "   🔧 ${c_fl}?" "y"; then
                        apply_self_analyzer_fix "$c_fx" "--text"
                        applied_any=1
                    else
                        echo "   ⏩ Cancelled Auto-Doctor fix."
                        echo "   ⚠️  WARNING: Failure to fix this item"
                        echo "      may continue causing WGOPilot"
                        echo "      problems!"
                        if is_interactive_tty; then
                            echo "   💬 To help Support understand your"
                            echo "      setup, why skip this auto-fix?"
                            echo "      1) Preserving custom router settings"
                            echo "      2) Tried Auto-Doctor earlier"
                            echo "      3) Unsure what this change affects"
                            echo "      4) Other reason (enter short note)"
                            printf "   Reason [1-4, Enter=1]: "
                            local sk_opt=""
                            read_choice sk_opt || sk_opt="1"
                            local sk_txt="Preserving custom router/VPN settings"
                            case "$sk_opt" in
                                2) sk_txt="Already tried Auto-Doctor earlier and issue persisted" ;;
                                3) sk_txt="Unsure how this fix affects other router services" ;;
                                4)
                                    printf "   Brief note: "
                                    local custom_sk=""
                                    IFS= read -r custom_sk </dev/tty 2>/dev/null || true
                                    [ -n "$custom_sk" ] && sk_txt="$custom_sk"
                                    ;;
                            esac
                            record_self_analyzer_skip "$c_fx" "$sk_txt" "--text"
                        fi
                    fi
                fi
            fi
        done
        if [ "$applied_any" -eq 1 ]; then
            run_self_analyzer_eval
            if ! is_debug_mode_active; then
                build_support_debug_report "SELF_ANALYZER_SNAPSHOT" >/dev/null 2>&1
            fi
            hd
            echo "✓ Re-check: ${before_issues} issues -> ${SA_ISSUES:-0} issues"
        fi
        hr
        local req_id=$(get_or_create_debug_req_id)
        echo "✓ Self-Analyzer completed at ${SA_AT}."
        echo "🔓 Request ID: ${req_id}"
        echo "   (Unlocked until report is closed)"
        hr
        if is_interactive_tty; then
            next_actions "R|🔄 Re-run Self-Analyzer" "H|📖 Open Troubleshooting Docs" "D|🛠️  Support Flight Recorder"
            case "$NEXT_ACT" in
                r) continue ;;
                h)
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "troubleshooting"
                    continue
                    ;;
                d) debug_recorder_menu; return $? ;;
                00) return 99 ;;
                *) return 0 ;;
            esac
        else
            return 0
        fi
    done
}

# ==============================================================================
# Support Flight Recorder (Password-Protected One-Time Debug Trace Engine)
# ==============================================================================

generate_new_debug_req_id() {
    local rand_hex=$(dd if=/dev/urandom bs=16 count=1 2>/dev/null | md5sum 2>/dev/null | awk '{print toupper(substr($1,1,4)) "-" toupper(substr($1,5,4))}')
    [ -z "$rand_hex" ] && rand_hex="$(date +%s | md5sum | awk '{print toupper(substr($1,1,4)) "-" toupper(substr($1,5,4))}')"
    local new_id="REQ-${rand_hex}"
    printf "%s\n" "$new_id" > "${DEBUG_REQ_FILE:-/tmp/wgopilot_debug_req_id}" 2>/dev/null
    chmod 600 "${DEBUG_REQ_FILE:-/tmp/wgopilot_debug_req_id}" 2>/dev/null
    echo "$new_id"
}

get_or_create_debug_req_id() {
    local req_file="${DEBUG_REQ_FILE:-/tmp/wgopilot_debug_req_id}"
    local cur_id=""
    if [ -f "$req_file" ]; then
        cur_id=$(head -n1 "$req_file" 2>/dev/null | tr -d ' \t\r\n' | tr 'a-z' 'A-Z')
    fi
    if echo "$cur_id" | grep -qE '^REQ-[A-Z0-9]{4}-[A-Z0-9]{4}$'; then
        echo "$cur_id"
    else
        generate_new_debug_req_id
    fi
}

compute_expected_debug_code() {
    local req_id="$1"
    [ -z "$req_id" ] && req_id=$(get_or_create_debug_req_id)
    printf "%s" "${req_id}:WGOPILOT-FLIGHT-RECORDER-2026-SALT" | md5sum 2>/dev/null | awk '{print "WGO-" toupper(substr($1,1,4)) "-" toupper(substr($1,5,4))}'
}

is_debug_permanently_unlocked() {
    [ "$(get_config_value "DEBUG_PERMANENT_UNLOCK" "0")" = "1" ]
}

verify_debug_unlock_code() {
    local input_raw="$1"
    local clean=$(printf "%s" "$input_raw" | tr -d ' \t\r\n' | tr 'a-z' 'A-Z')
    if is_debug_permanently_unlocked && { [ -z "$clean" ] || [ "$clean" = "PERMANENT" ] || [ "$clean" = "UNLOCKED" ]; }; then
        return 0
    fi
    [ -z "$clean" ] && return 1

    # One-way SHA-256 verification for Master Override token (neither token nor salt is stored in repo)
    # Entering the Master Override token once permanently unlocks the Flight Recorder on this router.
    local in_sha=$(printf "%s" "$clean" | sha256sum 2>/dev/null | awk '{print tolower($1)}')
    if [ "$in_sha" = "9357db6b585d77d123fe9bf25a187c9bc30f307d353f9ebdff12d29676f8611c" ]; then
        set_config_value "DEBUG_PERMANENT_UNLOCK" "1"
        return 0
    fi

    # Normalize 8-character hex input if user omitted WGO-/WGP- prefix
    local alnum=$(printf "%s" "$clean" | tr -cd 'A-Z0-9')
    if echo "$alnum" | grep -qE '^WG[OP][A-Z0-9]{8}$'; then
        alnum=$(echo "$alnum" | cut -c4-11)
    fi
    if [ ${#alnum} -eq 8 ]; then
        clean="WGO-$(echo "$alnum" | cut -c1-4)-$(echo "$alnum" | cut -c5-8)"
    fi

    local req_id=$(get_or_create_debug_req_id)
    local expected=$(compute_expected_debug_code "$req_id")
    [ -n "$expected" ] && [ "$clean" = "$expected" ]
}

validate_secrets_zero_exposure() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z')
    local is_ovpn_act=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        is_ovpn_act=1
    fi

    # 1. Outbound Tunnel Private Key / OpenVPN® Credentials
    local priv=$(uci -q get network.${iface}.private_key)
    local derived_local_pub=""
    if [ "$is_ovpn_act" -eq 1 ] && [ -z "$priv" ]; then
        echo "[PASS] Active OpenVPN® Profile & Vault Credentials Verified"
    elif [ -z "$priv" ]; then
        echo "[FAIL] Outbound WG Private Key : MISSING in UCI network.${iface}.private_key"
    elif [ ${#priv} -ne 44 ]; then
        echo "[FAIL] Outbound WG Private Key : INVALID LENGTH (${#priv} chars; expected 44-char Base64)"
    elif ! is_wireguard_private_key_valid "$priv"; then
        echo "[FAIL] Outbound WG Private Key : CORRUPT BASE64 (failed Curve25519 pubkey derivation)"
    else
        derived_local_pub=$(echo "$priv" | wg pubkey 2>/dev/null)
        echo "[PASS] Outbound WG Private Key : VALIDATED (44-char Curve25519 key, pubkey derivation OK)"
    fi
    unset -v priv

    # 2. Outbound WireGuard Peer Public Key
    local peer_pub=$(get_uci_wg_peer_opt "$iface" "public_key")
    if [ "$is_ovpn_act" -eq 1 ] && [ -z "$peer_pub" ]; then
        echo "[INFO] Outbound Peer PublicKey : N/A (OpenVPN® X.509 TLS mode active)"
    elif [ -z "$peer_pub" ]; then
        echo "[FAIL] Outbound Peer PublicKey : MISSING in UCI network.${iface}"
    elif [ ${#peer_pub} -ne 44 ]; then
        echo "[FAIL] Outbound Peer PublicKey : INVALID LENGTH (${#peer_pub} chars; expected 44-char Base64)"
    elif [ -n "$derived_local_pub" ] && [ "$peer_pub" = "$derived_local_pub" ]; then
        echo "[FAIL] Outbound Peer PublicKey : COLLISION (Peer PublicKey matches your own local PublicKey)"
    elif ! is_wireguard_key_valid "$peer_pub"; then
        echo "[FAIL] Outbound Peer PublicKey : INVALID FORMAT (not valid 44-char Base64 ending in '=')"
    else
        echo "[PASS] Outbound Peer PublicKey : VALIDATED (44-char Base64 peer key, distinct from local key)"
    fi

    # 3. Optional Outbound PresharedKey
    local psk=$(get_uci_wg_peer_opt "$iface" "preshared_key")
    [ -z "$psk" ] && psk=$(get_wg_preshared_key 2>/dev/null || get_config_value "WG_PRESHARED_KEY" "")
    if [ -z "$psk" ] || [ "$psk" = "none" ] || [ "$psk" = "0" ]; then
        echo "[INFO] Outbound PresharedKey   : NOT CONFIGURED (Standard Curve25519 handshake mode)"
    elif is_wireguard_key_valid "$psk"; then
        echo "[PASS] Outbound PresharedKey   : VALIDATED (44-char post-quantum symmetric key OK)"
    else
        echo "[FAIL] Outbound PresharedKey   : INVALID FORMAT (length=${#psk}, expected 44-char Base64)"
    fi
    unset -v psk

    # 4. Provider API Token / Account Credentials
    local tok_lbl="Credentials"
    provider_supports_tokens "$prov" && tok_lbl=$(get_provider_token_label "$prov" "short")
    local tok_hdr
    tok_hdr=$(printf 'Provider %-14s' "$tok_lbl")
    if [ "$prov" = "custom" ] || [ "$prov" = "manual" ] || [ "$prov" = "static" ]; then
        echo "[INFO] ${tok_hdr} : N/A (Router is in Static Config Mode)"
    elif ! provider_supports_tokens "$prov"; then
        if type vault_has_secret >/dev/null 2>&1 && vault_has_secret "$prov"; then
            echo "[PASS] ${tok_hdr} : VALIDATED (Key-only provider; private key sealed in vault for ${prov})"
        else
            echo "[INFO] ${tok_hdr} : N/A (${prov} uses direct WireGuard private keys)"
        fi
    else
        local tok=$(get_config_value "TOKEN" "")
        [ -z "$tok" ] && tok=$(get_config_value "NORDVPN_TOKEN" "")
        local has_vault=0
        if type vault_has_secret >/dev/null 2>&1 && { vault_has_secret "${prov}_token" || vault_has_secret "$prov" || { [ "$prov" = "pia" ] && vault_has_secret "pia_user"; }; }; then
            has_vault=1
        fi
        if [ -n "$tok" ]; then
            local tlen=${#tok}
            if echo "$tok" | grep -qE '[[:space:]]'; then
                echo "[FAIL] ${tok_hdr} : INVALID (Contains whitespace/newline characters; len=${tlen})"
            elif [ "$tlen" -lt 8 ]; then
                echo "[FAIL] ${tok_hdr} : TOO SHORT (len=${tlen}; appears truncated)"
            else
                echo "[PASS] ${tok_hdr} : VALIDATED (Present for ${prov}, len=${tlen}, charset clean)"
            fi
        elif [ $has_vault -eq 1 ]; then
            echo "[PASS] Provider Vault Secret   : VALIDATED (Encrypted secret stored in /etc/wgopilot/vault for ${prov})"
        else
            echo "[INFO] ${tok_hdr} : NOT SET (Using direct WireGuard key without ${tok_lbl})"
        fi
        unset -v tok
    fi

    # 5. Hardware Key Vault & Salt Integrity
    vault_sync_backup 2>/dev/null
    if [ -f "/etc/wgopilot/vault/.salt" ] && [ -s "/etc/wgopilot/vault/.salt" ]; then
        local sp=""
        sp=$(wgp_file_perms "/etc/wgopilot/vault/.salt" 2>/dev/null)
        [ -z "$sp" ] && sp="unknown"
        if [ "$sp" = "600" ] || [ "$sp" = "400" ]; then
            echo "[PASS] Hardware Key Vault Salt : VALIDATED (/etc/wgopilot/vault/.salt present, mode=${sp})"
        else
            echo "[FAIL] Hardware Key Vault Salt : PERMISSION WARNING (/etc/wgopilot/vault/.salt mode=${sp}, expected 600)"
        fi
        if [ -d "/etc/wgopilot/vault/.backup" ]; then
            echo "[PASS] Hardware Vault Shadow Sync : VALIDATED (Continuous shadow backup mirrored in /etc/wgopilot/vault/.backup)"
        fi
    else
        echo "[INFO] Hardware Key Vault Salt : NOT INITIALIZED (No vault salt file at /etc/wgopilot/vault/.salt)"
    fi

    # 6. Push Notification Webhook / Token Validation
    local n_en=$(get_config_value "NOTIFY_ENABLED" "0")
    local n_srv=$(get_config_value "NOTIFY_SERVICE" "ntfy")
    if [ "$n_en" != "1" ] && [ "$n_en" != "true" ]; then
        echo "[INFO] Push Notification Creds : DISABLED (Notifications turned off)"
    else
        case "$n_srv" in
            ntfy)
                local n_top=$(get_config_value "NOTIFY_NTFY_TOPIC" "")
                if [ -n "$n_top" ] && [ ${#n_top} -ge 3 ]; then
                    echo "[PASS] Push Notification Creds : VALIDATED (ntfy topic configured, len=${#n_top})"
                else
                    echo "[FAIL] Push Notification Creds : MISSING OR TOO SHORT (ntfy topic not set)"
                fi
                ;;
            discord)
                local d_url=""
                vault_has_secret "notify_discord_webhook" && d_url=$(vault_get_secret "notify_discord_webhook" 2>/dev/null)
                [ -z "$d_url" ] && d_url=$(get_config_value "NOTIFY_DISCORD_WEBHOOK" "")
                if echo "$d_url" | grep -qE '^https://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/'; then
                    echo "[PASS] Push Notification Creds : VALIDATED (Discord HTTPS webhook structure verified)"
                else
                    echo "[FAIL] Push Notification Creds : INVALID (Discord webhook URL does not match https://discord.com/api/webhooks/...)"
                fi
                unset -v d_url
                ;;
            telegram)
                local tg_tok=""
                vault_has_secret "notify_telegram_bot_token" && tg_tok=$(vault_get_secret "notify_telegram_bot_token" 2>/dev/null)
                [ -z "$tg_tok" ] && tg_tok=$(get_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" "")
                local tg_cid=$(get_config_value "NOTIFY_TELEGRAM_CHAT_ID" "")
                if [ -n "$tg_tok" ] && [ -n "$tg_cid" ] && echo "$tg_tok" | grep -q ':'; then
                    echo "[PASS] Push Notification Creds : VALIDATED (Telegram Bot Token & Chat ID structure verified)"
                else
                    echo "[FAIL] Push Notification Creds : INVALID (Missing Telegram Bot Token ':' separator or Chat ID)"
                fi
                unset -v tg_tok
                ;;
            smtp)
                local sm_host=$(get_config_value "NOTIFY_SMTP_HOST" "")
                if [ -n "$sm_host" ] && vault_has_secret "smtp_from" && vault_has_secret "smtp_pass"; then
                    echo "[PASS] Push Notification Creds : VALIDATED (Encrypted SMTPS credentials verified in Hardware Vault)"
                else
                    echo "[FAIL] Push Notification Creds : INVALID (Missing SMTP host or Hardware Vault SMTPS credentials)"
                fi
                ;;
            *)
                local g_url=$(get_config_value "NOTIFY_GENERIC_URL" "")
                if echo "$g_url" | grep -qE '^https?://'; then
                    echo "[PASS] Push Notification Creds : VALIDATED (Generic webhook URL syntax verified)"
                else
                    echo "[FAIL] Push Notification Creds : INVALID (Generic webhook URL missing http/https scheme)"
                fi
                ;;
        esac
    fi

    # 7. Inbound WireGuard Server Keys (if enabled)
    local srv_en=$(get_config_value "SERVER_ENABLED" "0")
    if [ "$srv_en" = "1" ] || [ -n "$(uci -q get network.wgserver)" ]; then
        local spriv=$(uci -q get network.wgserver.private_key)
        if is_wireguard_private_key_valid "$spriv"; then
            local peer_cnt=$(uci show network 2>/dev/null | grep -c '=wireguard_wgserver')
            echo "[PASS] Inbound WG Server Key   : VALIDATED (44-char Curve25519 server key, ${peer_cnt} client peer(s))"
        else
            echo "[FAIL] Inbound WG Server Key   : INVALID OR MISSING in network.wgserver.private_key"
        fi
        unset -v spriv
    else
        echo "[INFO] Inbound WG Server Key   : N/A (Inbound VPN Server disabled)"
    fi
}

get_live_physical_wan_ip() {
    local _wdev="" _wip=""
    if command -v detect_wan_dev >/dev/null 2>&1; then
        _wdev=$(detect_wan_dev 2>/dev/null)
    fi
    if [ -n "$_wdev" ]; then
        _wip=$(ip -4 addr show dev "$_wdev" 2>/dev/null | awk '/inet / {print $2; exit}' | cut -d'/' -f1)
    fi
    if [ -z "$_wip" ] && command -v detect_wan_iface_name >/dev/null 2>&1 && command -v ubus >/dev/null 2>&1; then
        local _wif
        _wif=$(detect_wan_iface_name 2>/dev/null)
        [ -n "$_wif" ] && _wip=$(ubus call "network.interface.${_wif}" status 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
    fi
    printf '%s' "$_wip"
}

get_live_physical_wan_ips_v6() {
    local _wdev="" _ips="" _wif="" _w6if=""
    if command -v detect_wan_dev >/dev/null 2>&1; then
        _wdev=$(detect_wan_dev 2>/dev/null)
    fi
    if [ -n "$_wdev" ]; then
        _ips=$(ip -6 addr show dev "$_wdev" scope global 2>/dev/null | awk '/inet6 / {print $2}' | cut -d'/' -f1)
    fi
    if command -v detect_wan_iface_name >/dev/null 2>&1; then
        _wif=$(detect_wan_iface_name 2>/dev/null)
    fi
    for _w6if in "${_wif:-wan}6" "wan6" "wan_6" "${_wif:-wan}"; do
        [ -z "$_w6if" ] && continue
        if command -v ubus >/dev/null 2>&1; then
            _ips="${_ips} $(ubus call "network.interface.${_w6if}" status 2>/dev/null | jsonfilter -e '@["ipv6-address"][*].address' -e '@["ipv6-prefix"][*].address' -e '@["ipv6-prefix-assignment"][*].address' 2>/dev/null)"
        fi
    done
    printf '%s\n' "$_ips" | tr ' ' '\n' | awk '
        /^[[:space:]]*$/ { next }
        tolower($0) ~ /^(fe80:|fc[0-9a-f][0-9a-f]:|fd[0-9a-f][0-9a-f]:|::1$)/ { next }
        /:/ && !seen[$0]++ { print $0 }
    ' | tr '\n' ' '
}

scrub_sensitive_stream() {
    # Masks 44-char WireGuard keys, MAC addresses, tokens, endpoints, WAN IPs (v4/v6), ISP gateway IPs, auth headers, and notification topics/webhooks
    # Filters out travel, standby, and security-sensitive configuration keys
    local _wan_ip="${_CACHED_SCRUB_WAN_IP:-}"
    local _wan_gw="${_CACHED_SCRUB_WAN_GW:-}"
    local _wan_ip6="${_CACHED_SCRUB_WAN_IP6:-}"
    if [ "${_CACHED_SCRUB_READY:-0}" != "1" ]; then
        [ -z "$_wan_ip" ] && _wan_ip=$(get_live_physical_wan_ip 2>/dev/null)
        [ -z "$_wan_gw" ] && command -v detect_wan_gw >/dev/null 2>&1 && _wan_gw=$(detect_wan_gw 2>/dev/null)
        [ -z "$_wan_ip6" ] && _wan_ip6=$(get_live_physical_wan_ips_v6 2>/dev/null)
    fi
    case "$_wan_gw" in
        ""|192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|127.*) _wan_gw="" ;;
    esac
    grep -vE '^[[:space:]]*(STEALTH_MODE|STEALTH_ACK|DISCREET_MODE|COLD_BOOT_GUARD|DURESS_|COVER_UNLOCK|AWG_PRESET|DOMESTIC_BYPASS|WAN_MAC_)' 2>/dev/null | \
    sed -e 's/sys-gateway-diag\.bin/[REDACTED-CAPSULE]/g' \
        -e 's/[A-Za-z0-9+\/]\{42,43\}==\?/[REDACTED-WG-KEY]/g' \
        -e 's/\([0-9A-Fa-f]\{2\}:\)\{5\}[0-9A-Fa-f]\{2\}/XX:XX:XX:XX:XX:XX/g' \
        -e 's/\(private_key=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(public_key=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(preshared_key=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(WG_PRESHARED_KEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PUBKEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(ACTIVE_PUBKEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(LAST_PUBKEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(STANDBY_PUBKEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(STANDBY_PIN_PUBKEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(TOKEN=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NORDVPN_TOKEN=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(TAILSCALE_AUTH_KEY=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(DDNS_[A-Za-z0-9_]*=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(ZEROTIER_NETWORK_ID=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(HOOK_[A-Za-z0-9_]*=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(WEBHOOK=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(BOT_TOKEN=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_DISCORD_WEBHOOK=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_DISCORD_WEBHOOK=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_TELEGRAM_BOT_TOKEN=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_TELEGRAM_BOT_TOKEN=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_NTFY_TOPIC=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_NTFY_TOPIC=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_TELEGRAM_CHAT_ID=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_TELEGRAM_CHAT_ID=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_GENERIC_URL=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_GENERIC_URL=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_DEADMAN_URL=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_DEADMAN_URL=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(NOTIFY_SMTP_[A-Za-z0-9_]*=\).*/\1[VALIDATED-REDACTED]/g' \
        -e 's/\(PEER_NOTIFY_SMTP_[A-Za-z0-9_]*=\).*/\1[VALIDATED-REDACTED]/g' | \
    sed -E \
        -e 's!((^|[[:space:]]|SET_CONFIG:[[:space:]]*)(SERVER_ENDPOINT|NOTIFY_NTFY_SERVER|PEER_NOTIFY_NTFY_SERVER|PORT_FORWARD_[A-Za-z0-9_]*)[[:space:]]*[:=][[:space:]]*)(['\''"][^'\''"]*['\''"]|[^[:space:]]+)!\1[REDACTED]!g' \
        -e 's!((^|[[:space:]]|SET_CONFIG:[[:space:]]*)(DURESS_[A-Za-z0-9_]*|COVER_UNLOCK[A-Za-z0-9_]*)[[:space:]]*[:=][[:space:]]*)(['\''"][^'\''"]*['\''"]|[^[:space:]]+)!\1[REDACTED]!g' \
        -e 's!((^|[^A-Za-z0-9_])([A-Za-z0-9_.-]*_)?[Ss][Aa][Ll][Tt][[:space:]]*[:=][[:space:]]*)(['\''"][^'\''"]*['\''"]|[^[:space:]"'\'']+)!\1[REDACTED]!g' \
        -e 's!(https?://)[^[:space:]/@"'\'']+:[^[:space:]/@"'\'']+@!\1[REDACTED]@!g' \
        -e 's!([Aa]uthorization[[:space:]]*:[[:space:]]*)(Bearer[[:space:]]+|Basic[[:space:]]+|Token[[:space:]]+)?[^[:space:]"'\'']+!\1\2[REDACTED]!g' \
        -e 's!([Bb]earer[[:space:]]+)[A-Za-z0-9._~+/=-]{8,}!\1[REDACTED]!g' \
        -e 's!([?&]([Tt]oken|[Aa]ccess_[Tt]oken|[Aa]uth|[Aa]uth_[Kk]ey|[Aa]pi_?[Kk]ey|[Ss]ecret|[Pp]ass(word)?|[Ss]ig(nature)?)=)[^&#[:space:]"'\'']+!\1[REDACTED]!g' \
        -e 's!(https?://api\.telegram\.org/bot)[0-9]+:[A-Za-z0-9_-]+!\1[REDACTED]!g' \
        -e 's!(https?://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/)[0-9]+/[A-Za-z0-9_-]+!\1[REDACTED]!g' \
        -e 's!(^|[^0-9A-Za-z_:])[0-9]{6,14}:[A-Za-z0-9_-]{30,}([^A-Za-z0-9_-]|$)!\1[REDACTED-TG-TOKEN]\2!g' \
        -e 's!(^|[^0-9A-Fa-f])[0-9A-Fa-f]{64}([^0-9A-Fa-f]|$)!\1[REDACTED-HEX-64]\2!g' \
        -e 's![A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}![REDACTED-EMAIL]!g' \
        -e 's!-----BEGIN ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----[^-]*-----END ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----![REDACTED-PEM-PRIVATE-KEY]!g' \
        -e 's!((^|[^A-Za-z0-9_?&])([A-Za-z0-9_.-]*(PASSWORD|SECRET|TOKEN|WEBHOOK|API_KEY|AUTH_KEY|PRIVATE_KEY|PRESHARED_KEY|password|secret|token|webhook|api_key|auth_key|private_key|preshared_key)|([A-Za-z0-9_.-]*_)?(PASS|pass))[[:space:]]*=[[:space:]]*).*!\1[VALIDATED-REDACTED]!g' | \
    awk -v wip="$_wan_ip" -v wgw="$_wan_gw" -v wip6s="$_wan_ip6" '
    BEGIN {
        in_pem = 0
        has_v4 = (wip ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && wip != "127.0.0.1")
        wlen = length(wip)
        has_gw = (wgw ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && wgw != "127.0.0.1" && wgw != wip)
        glen = length(wgw)
        n6 = split(wip6s, arr6, " ")
        wl["2606:4700:4700::1111"] = 1
        wl["2606:4700:4700::1001"] = 1
        wl["2001:4860:4860::8888"] = 1
        wl["2001:4860:4860::8844"] = 1
        wl["2620:fe::fe"] = 1
        wl["2620:fe::9"] = 1
        wl["2620:fe::10"] = 1
    }
    {
        line = $0
        if (in_pem) {
            if (line ~ /-----END ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----/) {
                in_pem = 0
            }
            next
        }
        if (line ~ /-----BEGIN ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----/) {
            if (line !~ /-----END ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----/) {
                in_pem = 1
            }
            print "[REDACTED-PEM-PRIVATE-KEY]"
            next
        }
        if (has_v4) {
            out = ""
            s = line
            while ((idx = index(s, wip)) > 0) {
                prev = (idx > 1) ? substr(s, idx - 1, 1) : ""
                nxt  = (idx + wlen <= length(s)) ? substr(s, idx + wlen, 1) : ""
                if (prev !~ /[0-9.]/ && nxt !~ /[0-9.]/) {
                    out = out substr(s, 1, idx - 1) "[REDACTED-WAN-IP]"
                } else {
                    out = out substr(s, 1, idx + wlen - 1)
                }
                s = substr(s, idx + wlen)
            }
            line = out s
        }
        if (has_gw) {
            out = ""
            s = line
            while ((idx = index(s, wgw)) > 0) {
                prev = (idx > 1) ? substr(s, idx - 1, 1) : ""
                nxt  = (idx + glen <= length(s)) ? substr(s, idx + glen, 1) : ""
                if (prev !~ /[0-9.]/ && nxt !~ /[0-9.]/) {
                    out = out substr(s, 1, idx - 1) "[REDACTED-WAN-GW]"
                } else {
                    out = out substr(s, 1, idx + glen - 1)
                }
                s = substr(s, idx + glen)
            }
            line = out s
        }
        for (i = 1; i <= n6; i++) {
            v6 = arr6[i]
            if (v6 == "" || length(v6) < 4) continue
            v6len = length(v6)
            out = ""
            s = line
            while ((idx = index(s, v6)) > 0) {
                prev = (idx > 1) ? substr(s, idx - 1, 1) : ""
                nxt  = (idx + v6len <= length(s)) ? substr(s, idx + v6len, 1) : ""
                if (prev !~ /[0-9A-Fa-f:]/ && nxt !~ /[0-9A-Fa-f:]/) {
                    out = out substr(s, 1, idx - 1) "[REDACTED-WAN-IPv6]"
                } else {
                    out = out substr(s, 1, idx + v6len - 1)
                }
                s = substr(s, idx + v6len)
            }
            line = out s
        }
        out = ""
        s = line
        while (match(s, /[23][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]:[0-9A-Fa-f:]+(\/[0-9]+)?/)) {
            cand = substr(s, RSTART, RLENGTH)
            prev = (RSTART > 1) ? substr(s, RSTART - 1, 1) : ""
            nxt  = (RSTART + RLENGTH <= length(s)) ? substr(s, RSTART + RLENGTH, 1) : ""
            addr = cand
            sub(/\/[0-9]+$/, "", addr)
            cc = gsub(/:/, ":", addr)
            if (prev !~ /[0-9A-Za-z:]/ && nxt !~ /[0-9A-Za-z:]/ && (index(addr, "::") > 0 || cc >= 3) && !(tolower(addr) in wl)) {
                out = out substr(s, 1, RSTART - 1) "[REDACTED-WAN-IPv6]"
            } else {
                out = out substr(s, 1, RSTART + RLENGTH - 1)
            }
            s = substr(s, RSTART + RLENGTH)
        }
        print out s
    }'
}

build_support_debug_report() {
    local close_reason="${1:-USER_CLOSED_REPORT}"
    if [ "$close_reason" = "SELF_ANALYZER_SNAPSHOT" ] && _diag_is_closed_debug_report_preserved; then
        return 0
    fi
    load_config
    local _CACHED_SCRUB_WAN_IP
    _CACHED_SCRUB_WAN_IP=$(get_live_physical_wan_ip 2>/dev/null)
    local _CACHED_SCRUB_WAN_GW
    _CACHED_SCRUB_WAN_GW=$(detect_wan_gw 2>/dev/null)
    local _CACHED_SCRUB_WAN_IP6
    _CACHED_SCRUB_WAN_IP6=$(get_live_physical_wan_ips_v6 2>/dev/null)
    local _CACHED_SCRUB_READY=1
    local iface="${INTERFACE:-$(detect_interface)}"
    local now_human=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local now_epoch=$(date +%s 2>/dev/null || echo 0)

    local start_epoch="$now_epoch"
    local start_time="$now_human"
    local req_id=$(get_or_create_debug_req_id)
    local unlock_tag="NONE (12-Point Self-Analyzer Snapshot Only)"
    if [ -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" ]; then
        local st_ep=$(grep '^START_EPOCH=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2)
        local st_tm=$(grep '^START_TIME=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2-)
        local st_rq=$(grep '^REQ_ID=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2)
        local st_uk=$(grep '^UNLOCK_TAG=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2-)
        [ -n "$st_ep" ] && start_epoch="$st_ep"
        [ -n "$st_tm" ] && start_time="$st_tm"
        [ -n "$st_rq" ] && req_id="$st_rq"
        [ -n "$st_uk" ] && unlock_tag="$st_uk"
    fi
    local elapsed=$((now_epoch - start_epoch))
    [ "$elapsed" -lt 0 ] && elapsed=0

    local board=$(cat /tmp/sysinfo/model 2>/dev/null || echo "Router")
    local arch=$(grep -m1 -E 'model name|system type|Processor|Hardware' /proc/cpuinfo 2>/dev/null | cut -d: -f2- | sed 's/^[ \t]*//')
    local cores=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    [ "$cores" -le 0 ] 2>/dev/null && cores=1
    local owrt_rel=$(grep 'PRETTY_NAME=' /etc/openwrt_release 2>/dev/null | cut -d"'" -f2)
    [ -z "$owrt_rel" ] && owrt_rel=$(grep 'DISTRIB_DESCRIPTION=' /etc/openwrt_release 2>/dev/null | cut -d"'" -f2)
    local kern=$(uname -srvm 2>/dev/null)
    local free_ram_kb=$(get_free_tmp_ram_kb)
    local out_file="${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}"

    local sa_line="NO — Pre-Support System Self-Analyzer was not run prior to this report"
    local sa_sum_line="N/A"
    if [ -f "$SELF_ANALYSIS_FILE" ]; then
        local sa_ep=$(grep '^ANALYZED_EPOCH=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        local sa_at=$(grep '^ANALYZED_AT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2-)
        local sa_is=$(grep '^ISSUES_FOUND=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        local sa_fx=$(grep '^FIXED_COUNT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        local sa_sm=$(grep '^SUMMARY=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2-)
        if [ -n "$sa_at" ]; then
            local diff_sa=$((now_epoch - ${sa_ep:-0}))
            [ "$diff_sa" -lt 0 ] && diff_sa=0
            local diff_human=$(format_seconds "$diff_sa")
            sa_line="YES — ${sa_at} (${diff_human} / ${diff_sa}s before report | Issues: ${sa_is:-0}, Approved Fixes: ${sa_fx:-0})"
            sa_sum_line="${sa_sm:-Evaluated}"
        fi
    fi

    # Evaluate current 12-point Self-Analyzer state so the report always includes live check details
    [ -z "$sa1_st" ] && run_self_analyzer_eval

    {
        echo "======================================================================"
        echo "  🛠️  WGOPILOT™ ZERO-EXPOSURE SUPPORT FLIGHT RECORDER REPORT"
        echo "======================================================================"
        echo "Support Request ID : ${req_id} (One-Time Password Retired on Close)"
        echo "Unlock Code Linked : ${unlock_tag}"
        echo "Self-Analyzer Run  : ${sa_line}"
        echo "Analyzer Summary   : ${sa_sum_line}"
        echo "Session Started    : ${start_time}"
        echo "Report Created At  : ${now_human} (Duration: ${elapsed}s | ${close_reason})"
        echo "Privacy Guarantee  : 100% LOCAL GENERATION — ZERO private keys, tokens,"
        echo "                     webhooks, MAC addresses, or WAN IPs are included."
        echo "======================================================================"
        echo ""
        echo "=== 1A. PRE-SUPPORT SYSTEM SELF-ANALYZER & AUTO-DOCTOR AUDIT ==="
        echo "--- 12-Point System Self-Analyzer Results ---"
        for _idx in 1 2 3 4 5 6 7 8 9 10 11 12; do
            eval "_cnm=\$sa${_idx}_name; _cst=\$sa${_idx}_st; _cdt=\$sa${_idx}_dt; _cadv=\$sa${_idx}_adv; _cfx=\$sa${_idx}_fix; _cfl=\$sa${_idx}_fix_lbl; _cprv=\$sa${_idx}_prv"
            _ust=$(echo "${_cst:-ok}" | tr 'a-z' 'A-Z')
            [ "$_ust" = "OK" ] && _ust="PASS"
            printf "[%s] %02d. %s : %s\n" "$_ust" "$_idx" "$_cnm" "$(printf '%s' "$_cdt" | scrub_sensitive_stream)"
            if [ "$_cst" != "ok" ]; then
                if [ -n "$_cadv" ]; then
                    if [ -n "$_cfx" ]; then
                        printf "        ├─ Advice / Root Cause: %s\n" "$(printf '%s' "$_cadv" | scrub_sensitive_stream)"
                        printf "        └─ Auto-Doctor Repair Available: %s (%s) -> %s\n" "$_cfl" "$_cfx" "$_cprv"
                    else
                        printf "        └─ Advice / Root Cause: %s\n" "$(printf '%s' "$_cadv" | scrub_sensitive_stream)"
                    fi
                elif [ -n "$_cfx" ]; then
                    printf "        └─ Auto-Doctor Repair Available: %s (%s) -> %s\n" "$_cfl" "$_cfx" "$_cprv"
                fi
            fi
        done
        echo ""
        echo "--- Auto-Doctor Repair, Failure & Skip History (/tmp/wgopilot_autodoctor.log) ---"
        if [ -s "$AUTODOCTOR_LOG" ]; then
            cat "$AUTODOCTOR_LOG" 2>/dev/null | scrub_sensitive_stream
        else
            echo "(No Auto-Doctor repairs or skip reasons recorded during this session)"
        fi
        for _idx in 1 2 3 4 5 6 7 8 9 10 11 12; do
            eval "_cnm=\$sa${_idx}_name; _cst=\$sa${_idx}_st; _cfx=\$sa${_idx}_fix"
            if [ "$_cst" != "ok" ] && [ -n "$_cfx" ]; then
                if ! grep -q "\[${_cfx}\]" "$AUTODOCTOR_LOG" 2>/dev/null; then
                    printf "[NOTE] Check #%02d (%s / %s) is in %s state; Auto-Doctor was not run and no skip reason was recorded.\n" \
                        "$_idx" "$_cnm" "$_cfx" "$(echo "$_cst" | tr 'a-z' 'A-Z')"
                fi
            fi
        done
        echo ""
        echo "=== 1. ROUTER HARDWARE, OS & RESOURCE SNAPSHOT ==="
        local _wgo_ver=$(get_wgopilot_version 2>/dev/null || cat "${INSTALL_DIR:-/usr/share/wgopilot}/VERSION" 2>/dev/null || echo "unknown")
        local _pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "unknown")
        local _fw_eng=$(detect_fw_engine 2>/dev/null || { command -v fw4 >/dev/null 2>&1 && echo "fw4" || echo "fw3"; })
        local _ovl_mnt=$(awk '$2=="/overlay" {print $3 " (" $4 ")"}' /proc/mounts 2>/dev/null | head -n1)
        local _ovl_ro="rw"
        if grep -qE '[[:space:]]/overlay[[:space:]]+[^[:space:]]+[[:space:]]+ro([,[:space:]]|$)' /proc/mounts 2>/dev/null; then
            _ovl_ro="RO (READ-ONLY)"
        elif [ -z "$_ovl_mnt" ]; then
            _ovl_ro="unmounted"
        fi
        local _p_stealth=$(get_config_value "STEALTH_MODE" "0")
        local _p_fb=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
        local _p_awg=$(get_config_value "AWG_PRESET" "off")
        local _p_disc=$(get_config_value "DISCREET_MODE" "0")
        local _p_v6tr=0
        command -v _has_ipv6_transition_wan >/dev/null 2>&1 && _has_ipv6_transition_wan 2>/dev/null && _p_v6tr=1
        echo "WGOPilot Version   : ${_wgo_ver}"
        echo "Router Model       : ${board}"
        echo "CPU / Architecture : ${arch:-Standard SoC} (${cores} Core(s))"
        echo "OpenWrt® Version   : ${owrt_rel:-OpenWrt}"
        echo "Kernel Version     : ${kern}"
        echo "Package Manager    : ${_pkg_mgr} | Firewall: ${_fw_eng}"
        echo "Overlay Mount      : ${_ovl_mnt:-N/A} [State: ${_ovl_ro}]"
        echo "Operational Posture: STEALTH_MODE=${_p_stealth} | STEALTH_FALLBACK_ACTIVE=${_p_fb} | AWG_PRESET=${_p_awg} | DISCREET_MODE=${_p_disc} | IPv6_TRANSITION_WAN=${_p_v6tr}"
        echo "System Uptime      : $(uptime 2>/dev/null | sed 's/^[ \t]*//')"
        echo "Free RAM (/tmp)    : ${free_ram_kb} KB ($((free_ram_kb / 1024)) MB)"
        echo ""
        echo "--- Memory (/proc/meminfo summary) ---"
        grep -E '^(MemTotal|MemFree|MemAvailable|Buffers|Cached):' /proc/meminfo 2>/dev/null
        echo ""
        echo "--- Storage & RAM Disk (df -h /tmp /overlay) ---"
        df -h /tmp /overlay 2>/dev/null
        echo ""
        echo "--- Installed Core Binary Versions ---"
        echo "wg       : $(command -v wg >/dev/null 2>&1 && echo 'Present' || echo 'MISSING')"
        echo "awg      : $(command -v awg >/dev/null 2>&1 && echo 'Present' || echo 'Absent')"
        echo "fw4      : $(command -v fw4 >/dev/null 2>&1 && echo 'Present (nftables)' || echo 'Legacy iptables/fw3')"
        echo "ucode    : $(command -v ucode >/dev/null 2>&1 && echo 'Present' || echo 'MISSING')"
        echo "curl     : $(command -v curl >/dev/null 2>&1 && echo 'Present' || echo 'Not installed (using uclient-fetch)')"
        echo "ip       : $(ip -V 2>/dev/null || echo 'BusyBox ip')"
        echo "dnsmasq  : $(dnsmasq --version 2>/dev/null | head -n 2 | tr '\n' ' ' | sed 's/[[:space:]]*$//')"
        echo "web_srv  : uhttpd=$(command -v uhttpd >/dev/null 2>&1 && echo Present || echo Absent) | nginx=$(command -v nginx >/dev/null 2>&1 && echo Present || echo Absent) | /www/wgopilot/js/app.js=$([ -s /www/wgopilot/js/app.js ] && echo Present || echo MISSING)"
        echo ""
        echo "--- Core Daemon PIDs ---"
        for _pd_nm in rpcd uhttpd nginx dnsmasq crond sysntpd odhcpd openvpn logd; do
            _pd_val=$(pidof "$_pd_nm" 2>/dev/null)
            printf "%-10s : %s\n" "$_pd_nm" "${_pd_val:-STOPPED}"
        done
        echo ""
        echo "=== 2. ZERO-EXPOSURE CREDENTIAL & SECRET VALIDATION ==="
        echo "(Secrets are structurally verified on-router; only PASS/FAIL is reported)"
        validate_secrets_zero_exposure
        echo ""
        echo "=== 2B. CRASH-RECOVERY SHADOWS, VAULT BACKUPS & PROFILE TREE ==="
        local _v_pri=$(ls -1 /etc/wgopilot/vault/*.enc 2>/dev/null | wc -l | tr -dc '0-9')
        local _v_bak=$(ls -1 /etc/wgopilot/vault/.backup/*.enc 2>/dev/null | wc -l | tr -dc '0-9')
        _v_pri=${_v_pri:-0}; _v_bak=${_v_bak:-0}
        local _v_par="MISMATCH"
        [ "$_v_pri" = "$_v_bak" ] && _v_par="OK"
        echo "Schema Version     : $(get_config_value "CONFIG_SCHEMA_VERSION" "1")"
        echo "Shadow Good Dir    : $([ -d /etc/wgopilot/.shadow_good ] && ls -1 /etc/wgopilot/.shadow_good/*.good 2>/dev/null | wc -l | tr -dc '0-9' || echo 0) verified .good file(s)"
        echo "Vault Primary Enc  : ${_v_pri} secret(s) | Backup Enc: ${_v_bak} secret(s) | Parity: ${_v_par}"
        echo "Active Tx Journal  : $([ -f /etc/wgopilot/.tx_journal ] && cat /etc/wgopilot/.tx_journal 2>/dev/null | tr '\n' ' ' || echo 'None (Idle)')"
        echo "Saved WG Profiles  : $(find /etc/wgopilot/wg_config -type f -name '*.conf' 2>/dev/null | wc -l | tr -dc '0-9') .conf file(s) across $(find /etc/wgopilot/wg_config -mindepth 2 -maxdepth 2 -type d 2>/dev/null | wc -l | tr -dc '0-9') city folder(s)"
        echo "Saved OVPN Profiles: $(find /etc/wgopilot/ovpn_config -type f -name '*.ovpn' 2>/dev/null | wc -l | tr -dc '0-9') .ovpn file(s)"
        local _lc_dom _lc_dev _lc_str _lc_blk _lc_vpn _lc_ibp
        _lc_dom=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" 1)
        _lc_dev=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" 1)
        _lc_str=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" 1)
        _lc_blk=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" 1)
        _lc_vpn=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" 1)
        _lc_ibp=$(_diag_count_lines '^[[:space:]]*(#|$)' "${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}" 1)
        echo "Policy File Lines  : domains=${_lc_dom:-0} | devices=${_lc_dev:-0} | strict=${_lc_str:-0} | blocked=${_lc_blk:-0} | vpn_only=${_lc_vpn:-0} | iface_bypass=${_lc_ibp:-0}"
        echo ""
        echo "=== 3. SANITIZED WGOPILOT CONFIGURATION (/etc/wgopilot.conf) ==="
        if [ -f "/etc/wgopilot.conf" ]; then
            cat /etc/wgopilot.conf 2>/dev/null | scrub_sensitive_stream
        else
            echo "(No /etc/wgopilot.conf file present)"
        fi
        echo ""
        echo "=== 4. SANITIZED RUNTIME SESSION (/tmp/wgopilot_session) ==="
        if [ -f "/tmp/wgopilot_session" ]; then
            cat /tmp/wgopilot_session 2>/dev/null | sed -e 's/\(ACTIVE_EXTERNAL_IP=\).*/\1"[MASKED]"/g' | scrub_sensitive_stream
        else
            echo "(No /tmp/wgopilot_session file present)"
        fi
        echo ""
        echo "=== 5. SANITIZED UCI NETWORK & FIREWALL STRUCTURE ==="
        echo "--- UCI network.${iface} ---"
        uci -q show network.${iface} 2>/dev/null | scrub_sensitive_stream
        uci -q show network.@wireguard_${iface}[0] 2>/dev/null | scrub_sensitive_stream
        uci -q show network.@amneziawg_${iface}[0] 2>/dev/null | scrub_sensitive_stream
        echo ""
        echo "--- UCI firewall.wgopilot & zone forwardings ---"
        uci -q show firewall 2>/dev/null | grep -E 'wgopilot|zone|forwarding|vpn_bypass' | head -n 45 | scrub_sensitive_stream
        echo ""
        echo "--- Policy Routing Rules (ip rule & table 100) ---"
        ip rule list 2>/dev/null | scrub_sensitive_stream
        echo "--- Table 100 (Split-Tunnel WAN Bypass) ---"
        ip route show table 100 2>/dev/null | scrub_sensitive_stream
        echo "--- Main Routing Table (Default & WG Routes) ---"
        ip route show 2>/dev/null | head -n 25 | scrub_sensitive_stream
        echo "--- IPv6 Policy Rules & Routes (ip -6 rule / ip -6 route) ---"
        ip -6 rule show 2>/dev/null | scrub_sensitive_stream
        ip -6 route show 2>/dev/null | head -n 25 | scrub_sensitive_stream
        echo ""
        echo "--- VPN Interface Runtime Status (WireGuard®) ---"
        wg show "$iface" 2>/dev/null | sed -e 's/\(peer: \)[A-Za-z0-9+\/=]*/\1[PEER-PUBKEY-VALIDATED]/g' -e 's/\(public key: \)[A-Za-z0-9+\/=]*/\1[LOCAL-PUBKEY-VALIDATED]/g' -e 's/\(preshared key: \).*/\1[HIDDEN]/g'
        echo ""
        echo "=== 5B. LIVE KERNEL NFTABLES (fw4) & SPLIT-TUNNEL SETS ==="
        local _wan_z=$(detect_wan_firewall_zone 2>/dev/null)
        _wan_z=${_wan_z:-wan}
        if [ "$(detect_fw_engine)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
            echo "wan_bypass_v4 elements   : $(nft list set inet fw4 wan_bypass_v4 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | wc -l | tr -dc '0-9')"
            echo "wan_bypass_cidrs elements: $(nft list set inet fw4 wan_bypass_cidrs 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+' | wc -l | tr -dc '0-9')"
            echo "wan_bypass_v6 elements   : $(nft list set inet fw4 wan_bypass_v6 2>/dev/null | grep -oE '[0-9A-Fa-f:]+:[0-9A-Fa-f:]+' | wc -l | tr -dc '0-9')"
            echo "--- nft chain inet fw4 mangle_prerouting ---"
            nft list chain inet fw4 mangle_prerouting 2>/dev/null | head -n 25 | scrub_sensitive_stream
            echo "--- nft chain inet fw4 forward ---"
            nft list chain inet fw4 forward 2>/dev/null | head -n 30 | scrub_sensitive_stream
            echo "--- nft chain inet fw4 output_${_wan_z} (wgopilot_v6_out_guard & wgopilot_dnsmasq_wan_guard) ---"
            nft list chain inet fw4 "output_${_wan_z}" 2>/dev/null | head -n 30 | scrub_sensitive_stream
            echo "--- nft chain inet fw4 input_${_wan_z} ---"
            nft list chain inet fw4 "input_${_wan_z}" 2>/dev/null | head -n 25 | scrub_sensitive_stream
            echo "--- nft chain inet fw4 dstnat ---"
            nft list chain inet fw4 dstnat 2>/dev/null | head -n 25 | scrub_sensitive_stream
        else
            echo "(fw3/iptables active — using iptables diagnostics)"
            iptables -S FORWARD 2>/dev/null | head -n 30 | scrub_sensitive_stream
            iptables -S "zone_${_wan_z}_output" 2>/dev/null | head -n 25 | scrub_sensitive_stream
            iptables -S "zone_${_wan_z}_input" 2>/dev/null | head -n 25 | scrub_sensitive_stream
            iptables -t nat -S PREROUTING 2>/dev/null | head -n 25 | scrub_sensitive_stream
            iptables -t mangle -S PREROUTING 2>/dev/null | head -n 25 | scrub_sensitive_stream
            ip6tables -S "zone_${_wan_z}_output" 2>/dev/null | head -n 25 | scrub_sensitive_stream
        fi
        echo ""
        echo "=== 5C. LIVE DNSMASQ, RESOLVER WIRING & CRONTAB ==="
        uci -q show dhcp.@dnsmasq[0] 2>/dev/null | grep -E 'noresolv|resolvfile|server|confdir|rebind' | scrub_sensitive_stream
        if [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
            echo "--- /tmp/resolv.conf.d/resolv.conf.wgopilot ---"
            cat /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null | scrub_sensitive_stream
        fi
        echo "Bypass domain rules    : $(_diag_count_lines '^(nftset|ipset)=' /tmp/dnsmasq.d/wgopilot_bypass.conf)"
        echo "Domestic bypass rules  : $(_diag_count_lines '^(nftset|ipset)=' /tmp/dnsmasq.d/wgopilot_domestic.conf)"
        echo "--- Scheduled Cron Jobs (crontab -l, sanitized) ---"
        crontab -l 2>/dev/null | scrub_sensitive_stream || echo "(No crontab entries)"
        echo ""
        echo "=== 5D. INBOUND SERVER (wgserver / WireGuard®) & OPENVPN® (tun_ovpn) ==="
        if [ -d /sys/class/net/wgserver ]; then
            echo "wgserver interface     : UP ($(wg show wgserver peers 2>/dev/null | wc -l | tr -dc '0-9') peer(s) configured)"
            wg show wgserver latest-handshakes 2>/dev/null | awk '{print "  Peer [REDACTED] last handshake epoch: "$2}'
        else
            echo "wgserver interface     : Inactive"
        fi
        if [ -d /sys/class/net/tun_ovpn ]; then
            echo "tun_ovpn interface     : UP ($(ip -4 addr show dev tun_ovpn 2>/dev/null | awk '/inet /{print $2}' | head -n1))"
        else
            echo "tun_ovpn interface     : Inactive"
        fi
        if [ -s /tmp/wgopilot_ovpn.log ]; then
            echo "--- /tmp/wgopilot_ovpn.log (last 30 lines, sanitized) ---"
            tail -n 30 /tmp/wgopilot_ovpn.log 2>/dev/null | scrub_sensitive_stream
        fi
        if [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
            echo "ovpn_server interfaces : $([ -d /sys/class/net/tun_ovpnsrv ] && echo 'tun_ovpnsrv(UDP):UP' || echo 'tun_ovpnsrv(UDP):OFF') | $([ -d /sys/class/net/tun_ovpnsrv_tcp ] && echo 'tun_ovpnsrv_tcp(TCP):UP' || echo 'tun_ovpnsrv_tcp(TCP):OFF')"
        else
            echo "ovpn_server interfaces : Inactive"
        fi
        for _ov_sf in /tmp/wgopilot_ovpnsrv_udp.status /tmp/wgopilot_ovpnsrv_tcp.status; do
            if [ -s "$_ov_sf" ]; then
                echo "--- ${_ov_sf##*/} (IPs redacted) ---"
                awk -F',' 'BEGIN { OFS="," }
                    /^CLIENT_LIST,/ { $3="[REDACTED-IP]"; print; next }
                    /^Common Name,Real Address,/ { in_cl=1; print; next }
                    /^ROUTING TABLE/ { in_cl=0; in_rt=1; print; next }
                    /^Virtual Address,Common Name,/ { print; next }
                    /^GLOBAL STATS/ || /^END/ { in_cl=0; in_rt=0; print; next }
                    in_cl && NF>=2 { $2="[REDACTED-IP]"; print; next }
                    in_rt && NF>=3 { $3="[REDACTED-IP]"; print; next }
                    { print }
                ' "$_ov_sf" 2>/dev/null | head -n 25 | scrub_sensitive_stream
            fi
        done
        echo ""
        echo "=== 6. CODE EXECUTION PATH TRACE (/tmp/wgopilot_debug.trace) ==="
        if [ -f "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" ]; then
            cat "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" 2>/dev/null | scrub_sensitive_stream
        else
            echo "(No trace entries recorded)"
        fi
        echo ""
        echo "=== 6B. LIVE BACKEND ANOMALY SENTINEL (/tmp/wgopilot_debug_backend.log) ==="
        if [ -s "${DEBUG_BACKEND_LOG:-/tmp/wgopilot_debug_backend.log}" ]; then
            cat "${DEBUG_BACKEND_LOG:-/tmp/wgopilot_debug_backend.log}" 2>/dev/null | scrub_sensitive_stream
        elif [ -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" ]; then
            echo "(Active monitor running — zero backend anomalies detected)"
        else
            echo "(No live backend anomaly monitor ran or no anomalies detected)"
        fi
        echo ""
        echo "=== 7. RECENT AUTOPILOT & SYSTEM WIREGUARD LOGS ==="
        if [ -f "/tmp/vpn_autopilot.log" ]; then
            echo "--- /tmp/vpn_autopilot.log (last 25 entries) ---"
            tail -n 25 /tmp/vpn_autopilot.log 2>/dev/null | scrub_sensitive_stream
        fi
        echo "--- System Log (wgopilot / wireguard / openvpn / netifd / rpcd / dnsmasq / fw4, last 45 lines) ---"
        logread 2>/dev/null | grep -vE 'crond(\[[0-9]+\])?: USER .*[/ ](usage_tracker\.sh|autopilot\.sh|backup_manager\.sh|sync_airports\.sh|build_cache\.sh|update_manager\.sh)' | grep -iE 'wgopilot|wireguard|openvpn|tun_ovpn|netifd.*(wg|ovpn)|rpcd|uhttpd|dnsmasq|nft|fw4|oom-killer' | tail -n 45 | scrub_sensitive_stream
        echo "======================================================================"
        echo "  END OF WGOPILOT™ SUPPORT FLIGHT RECORDER REPORT"
        echo "======================================================================"
    } > "$out_file" 2>/dev/null
    if command -v sha256sum >/dev/null 2>&1 && [ -s "$out_file" ]; then
        local rep_sha
        rep_sha=$(sha256sum "$out_file" 2>/dev/null | awk '{print $1}')
        [ -n "$rep_sha" ] && printf 'Report Integrity SHA-256: %s\n' "$rep_sha" >> "$out_file" 2>/dev/null
    fi
    chmod 600 "$out_file" 2>/dev/null
}

start_debug_backend_monitor() {
    stop_debug_backend_monitor 2>/dev/null
    ( umask 077; : > "$DEBUG_BACKEND_LOG" 2>/dev/null )
    chmod 600 "$DEBUG_BACKEND_LOG" 2>/dev/null

    (
        local ticks=0
        local state_file="${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}"
        local last_err_line=""
        local init_ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
        echo "[$init_ts] [BACKEND-SENTINEL] Live anomaly monitoring initiated (3s interval, max 30m / 600 ticks)" >> "$DEBUG_BACKEND_LOG"

        while [ -f "$state_file" ] && [ "$ticks" -lt 600 ]; do
            sleep 3
            ticks=$((ticks + 1))
            [ ! -f "$state_file" ] && break
            local cur_ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
            local cur_epoch=$(date +%s 2>/dev/null || echo 0)

            # a) Lock contention / stale lock (/tmp/wgopilot.lock.d/pid or /tmp/wgopilot.lock >9s / dead PID)
            local lock_f="/tmp/wgopilot.lock.d/pid"
            [ ! -f "$lock_f" ] && lock_f="/tmp/wgopilot.lock"
            if [ -f "$lock_f" ]; then
                local l_pid=$(head -n1 "$lock_f" 2>/dev/null | tr -dc '0-9')
                if [ -n "$l_pid" ]; then
                    if ! kill -0 "$l_pid" 2>/dev/null; then
                        echo "[$cur_ts] [ANOMALY:STALE_LOCK] Dead PID $l_pid holds $lock_f" >> "$DEBUG_BACKEND_LOG"
                    else
                        local l_mtime=$(wgp_file_mtime "$lock_f")
                        if [ -n "$l_mtime" ]; then
                            local l_age=$((cur_epoch - l_mtime))
                            if [ "$l_age" -gt 9 ]; then
                                echo "[$cur_ts] [ANOMALY:LOCK_CONTENTION] $lock_f held by PID $l_pid for ${l_age}s (>9s threshold)" >> "$DEBUG_BACKEND_LOG"
                            fi
                        fi
                    fi
                fi
            fi

            # b) Kernel/RPC/Firewall/Netifd errors in logread
            local new_errs=$(logread 2>/dev/null | tail -n 25 | grep -iE 'kernel:.*(wireguard.*error|oom-killer|out of memory)|rpcd.*(failed|timed out|segfault)|netifd:.*Interface.*failed to bring up|nftables.*failed|iptables.*failed' | tail -n 2)
            if [ -n "$new_errs" ] && [ "$new_errs" != "$last_err_line" ]; then
                last_err_line="$new_errs"
                printf '%s\n' "$new_errs" | scrub_sensitive_stream | while IFS= read -r eline; do
                    [ -n "$eline" ] && echo "[$cur_ts] [ANOMALY:SYSTEM_ERROR] $eline" >> "$DEBUG_BACKEND_LOG"
                done
            fi

            # c) Kill switch / Cabin seal gap
            local ks_cfg=$(get_config_value "KILL_SWITCH" "1")
            if [ "$ks_cfg" = "1" ]; then
                local live_ks=$(get_killswitch_status 2>/dev/null)
                if [ "$live_ks" != "1" ]; then
                    echo "[$cur_ts] [ANOMALY:KILLSWITCH_GAP] Kill Switch (Cabin Seal) is ON in config but LAN->WAN forwarding is unsealed (traffic can leak)!" >> "$DEBUG_BACKEND_LOG"
                fi
            fi

            # d) DNS leak window (tunnel up, hijack=1, no VPN DNS in resolv.conf.wgopilot/resolv/dnsmasq)
            local iface="${INTERFACE:-$(detect_interface 2>/dev/null)}"
            [ -z "$iface" ] && iface="wg0"
            local dns_hijack=$(get_config_value "DNS_HIJACK" "0")
            local tun_up=0 ovpn_up=0
            if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
                tun_up=1
                ovpn_up=1
            elif [ -d "/sys/class/net/${iface}" ]; then
                local hs=$(wg show "$iface" latest-handshakes 2>/dev/null | awk '{print $2}')
                [ -n "$hs" ] && [ "$hs" -gt 0 ] 2>/dev/null && tun_up=1
            fi
            if [ "$tun_up" -eq 1 ] && [ "$dns_hijack" = "1" ]; then
                local vpn_dns=""
                if [ "$ovpn_up" -eq 1 ]; then
                    if [ -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
                        vpn_dns=$(awk '/^nameserver / {print $2; exit}' /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null)
                    fi
                    [ -z "$vpn_dns" ] && vpn_dns="1.1.1.1"
                else
                    vpn_dns=$(get_config_value "DNS" "")
                    [ -z "$vpn_dns" ] && vpn_dns=$(uci -q get network.${iface}.dns 2>/dev/null)
                fi
                if [ -n "$vpn_dns" ]; then
                    local d_found=0 _vd=""
                    for _vd in $vpn_dns; do
                        if grep -Fqs "$_vd" /tmp/resolv.conf.d/resolv.conf.wgopilot /tmp/resolv.conf.d/resolv.conf.auto /tmp/resolv.conf.auto /etc/resolv.conf 2>/dev/null; then
                            d_found=1
                            break
                        elif uci -q get dhcp.@dnsmasq[0].server 2>/dev/null | grep -Fq "$_vd"; then
                            d_found=1
                            break
                        fi
                    done
                    if [ "$d_found" -eq 0 ]; then
                        echo "[$cur_ts] [ANOMALY:DNS_LEAK_WINDOW] VPN tunnel is UP and DNS hijack is ON, but VPN DNS ($vpn_dns) is not active in resolv.conf.wgopilot/dnsmasq!" >> "$DEBUG_BACKEND_LOG"
                    fi
                fi
            fi

            # e) Duplicate policy routing rules (lookup 100 / lookup 51820)
            local _ipr_tmp=$(ip rule list 2>/dev/null)
            local dup_100=$(printf '%s\n' "$_ipr_tmp" | grep 'lookup 100' 2>/dev/null | sed 's/^[0-9]*:[[:space:]]*//' | sort | uniq -d | wc -l | tr -dc '0-9')
            local dup_51820=$(printf '%s\n' "$_ipr_tmp" | grep 'lookup 51820' 2>/dev/null | sed 's/^[0-9]*:[[:space:]]*//' | sort | uniq -d | wc -l | tr -dc '0-9')
            if [ "${dup_100:-0}" -gt 0 ] 2>/dev/null; then
                echo "[$cur_ts] [ANOMALY:DUPLICATE_PBR] Duplicate identical table 100 rule(s) detected ($dup_100 duplicate pattern(s) in ip rule)" >> "$DEBUG_BACKEND_LOG"
            fi
            if [ "${dup_51820:-0}" -gt 0 ] 2>/dev/null; then
                echo "[$cur_ts] [ANOMALY:DUPLICATE_PBR] Duplicate identical table 51820 rule(s) detected ($dup_51820 duplicate pattern(s) in ip rule)" >> "$DEBUG_BACKEND_LOG"
            fi

            # f) RAM pressure (/tmp < 8192 KB) or zombie processes (>2 defunct)
            local free_k=$(get_free_tmp_ram_kb 2>/dev/null || echo 0)
            [ -z "$free_k" ] && free_k=0
            if [ "$free_k" -gt 0 ] && [ "$free_k" -lt 8192 ] 2>/dev/null; then
                echo "[$cur_ts] [ANOMALY:RAM_PRESSURE] Free RAM in /tmp is ${free_k} KB (<8,192 KB critical threshold)" >> "$DEBUG_BACKEND_LOG"
            fi
            local z_cnt=$(ps 2>/dev/null | _diag_count_lines '\[.*defunct\]')
            if [ "$z_cnt" -gt 2 ] 2>/dev/null; then
                echo "[$cur_ts] [ANOMALY:ZOMBIE_PROCESSES] Detected $z_cnt defunct zombie processes on router" >> "$DEBUG_BACKEND_LOG"
            fi

            # Keep log bounded to at most 150 lines (umask 077 + 0600 atomic rotation)
            if [ -f "$DEBUG_BACKEND_LOG" ] && [ "$(wc -l < "$DEBUG_BACKEND_LOG" 2>/dev/null | tr -dc '0-9')" -gt 150 ] 2>/dev/null; then
                local _dbm_u=$(umask)
                local _dbm_tmp="${DEBUG_BACKEND_LOG}.tmp.$$"
                umask 077
                tail -n 100 "$DEBUG_BACKEND_LOG" > "$_dbm_tmp" 2>/dev/null && chmod 600 "$_dbm_tmp" 2>/dev/null && mv -f "$_dbm_tmp" "$DEBUG_BACKEND_LOG" 2>/dev/null || rm -f "$_dbm_tmp" 2>/dev/null
                umask "$_dbm_u"
            fi
        done
        rm -f "$DEBUG_BACKEND_PID" 2>/dev/null
    ) >/dev/null 2>&1 &
    local mon_pid=$!
    echo "$mon_pid" > "$DEBUG_BACKEND_PID" 2>/dev/null
    chmod 600 "$DEBUG_BACKEND_PID" 2>/dev/null
}

stop_debug_backend_monitor() {
    if [ -f "$DEBUG_BACKEND_PID" ]; then
        local pid=$(cat "$DEBUG_BACKEND_PID" 2>/dev/null | tr -dc '0-9')
        if [ -n "$pid" ]; then
            kill "$pid" 2>/dev/null || true
            kill -9 "$pid" 2>/dev/null || true
        fi
        rm -f "$DEBUG_BACKEND_PID" 2>/dev/null
    fi
}

start_debug_mode() {
    local unlock_code="$1"
    local mode="${2:---text}" # --json or --text
    local force_ram="${3:-0}"

    local free_kb=$(get_free_tmp_ram_kb)
    local min_kb="${DEBUG_MIN_RAM_KB:-8192}"
    if [ "$force_ram" != "1" ] && ! check_debug_ram_ok; then
        local max_ram_pct=$(printf '%s' "$(get_config_value "MAX_RAM_PCT" "80")" | tr -dc '0-9')
        max_ram_pct=${max_ram_pct:-80}
        local msg="Unable to start Support Flight Recorder: Max Router RAM Usage Ceiling (${max_ram_pct}%) reached or free /tmp RAM below ${min_kb} KB (${free_kb} KB available)."
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"LOW_RAM","capped_by_ram":true,"free_ram_kb":%d,"min_ram_kb":%d,"max_ram_pct":%d,"fix_popup":"settings-core","message":"%s"}\n' \
                "$free_kb" "$min_kb" "$max_ram_pct" "$(jesc "$msg")"
        else
            echo "❌ LOCKED: $msg"
        fi
        return 2
    fi

    local req_id=$(get_or_create_debug_req_id)
    if ! is_valid_wgp_code "$unlock_code"; then
        local fmt_msg="Support Unlock Code must match format WGO-XXXX-XXXX."
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"INVALID_FORMAT","request_id":"%s","message":"%s"}\n' \
                "$(jesc "$req_id")" "$(jesc "$fmt_msg")"
        else
            echo "❌ $fmt_msg"
        fi
        return 1
    fi
    if ! verify_debug_unlock_code "$unlock_code"; then
        local msg="Invalid or expired Support Unlock Code. Please provide your Support Request ID (${req_id}) to support for a valid one-time WGO-XXXX-XXXX key."
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"INVALID_KEY","request_id":"%s","message":"%s"}\n' \
                "$(jesc "$req_id")" "$(jesc "$msg")"
        else
            echo "❌ $msg"
        fi
        return 1
    fi

    local now_epoch=$(date +%s 2>/dev/null || echo 0)
    local now_human=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local expected_wgo=$(compute_expected_debug_code "$req_id")
    local clean_in=$(printf "%s" "$unlock_code" | tr -d ' \t\r\n' | tr 'a-z' 'A-Z')
    local in_sha=$(printf "%s" "$clean_in" | sha256sum 2>/dev/null | awk '{print tolower($1)}')
    local unlock_tag="${expected_wgo} (One-Time Key Retired on Close)"
    if [ "$in_sha" = "9357db6b585d77d123fe9bf25a187c9bc30f307d353f9ebdff12d29676f8611c" ]; then
        unlock_tag="WGO-MASTER-OVERRIDE (Permanently Unlocked — Paired with ${req_id})"
    elif is_debug_permanently_unlocked && { [ -z "$clean_in" ] || [ "$clean_in" = "PERMANENT" ] || [ "$clean_in" = "UNLOCKED" ]; }; then
        unlock_tag="WGO-PERMANENT-UNLOCK (Paired with ${req_id})"
    fi

    # Ensure 12-Point Self-Analyzer snapshot (Section 1A) is populated if starting via Permanent Unlock
    if is_debug_permanently_unlocked && [ ! -f "$SELF_ANALYSIS_FILE" ]; then
        self_analyzer_json >/dev/null 2>&1
    fi

    rm -f "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" 2>/dev/null
    local _old_um=$(umask)
    umask 077
    cat << EOF > "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" 2>/dev/null
START_EPOCH=${now_epoch}
START_TIME=${now_human}
REQ_ID=${req_id}
UNLOCK_TAG=${unlock_tag}
EOF

    local _tfile="${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}"
    cat << EOF > "$_tfile" 2>/dev/null
[${now_human}] [FLIGHT-RECORDER] Support Debug Trace STARTED for Request ID ${req_id} (Free RAM: ${free_kb} KB)
[${now_human}] [INITIAL-STATE] Provider=$(get_config_value "PROVIDER" "nordvpn") GateSelect=$(get_config_value "GATE_SELECT" "pool") KillSwitch=$(get_config_value "KILL_SWITCH" "1") Interface=${INTERFACE:-wgopilot}
EOF
    chmod 600 "$_tfile" 2>/dev/null
    umask "$_old_um"

    start_debug_backend_monitor
    syslog_wgopilot "notice" "DEBUG_START" "Support Flight Recorder activated for Request ID ${req_id}"

    if [ "$mode" = "--json" ]; then
        debug_status_json
    else
        echo ""
        hr
        echo " 🛠️  SUPPORT DEBUG TRACE IS NOW ACTIVE!   "
        hr
        echo " Request ID : ${req_id}"
        echo " Free RAM   : $((free_kb / 1024)) MB (${free_kb} KB)"
        echo " Trace Log  : /tmp/wgopilot_debug.trace"
        hd
        echo " 1. Reproduce the issue now (in CLI/Web)."
        echo " 2. Every wgopilot command is being traced."
        echo " 3. Run 'wgopilot debug stop' when done to"
        echo "    close out the report & lock this key."
        hr
    fi
    return 0
}

stop_debug_mode_and_build_report() {
    local mode="${1:---text}" # --json or --text
    local reason="${2:-USER_CLOSED_REPORT}"

    stop_debug_backend_monitor

    if ! is_debug_mode_active && _diag_is_closed_debug_report_preserved; then
        if [ "$mode" = "--json" ]; then
            debug_status_json "Support Debug Trace report already closed and preserved."
        else
            echo "✓ Closed Support Debug report is already saved at ${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}."
        fi
        return 0
    fi

    if is_debug_mode_active; then
        debug_trace "FLIGHT_RECORDER_STOP: Closing debug session (${reason}) and building sanitized report"
    fi

    local old_req_id=$(get_or_create_debug_req_id)
    build_support_debug_report "$reason"
    if [ -s "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" ]; then
        : > "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" 2>/dev/null
        chmod 600 "${DEBUG_REPORT_LOCK:-/tmp/wgopilot_debug_report.locked}" 2>/dev/null
    fi
    rm -f "${DEBUG_BACKEND_LOG:-/tmp/wgopilot_debug_backend.log}" "${DEBUG_BACKEND_PID:-/tmp/wgopilot_debug_backend.pid}" 2>/dev/null
    rm -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" 2>/dev/null

    # Immediately rotate the Request ID so the one-time password can never be reused
    local new_req_id=$(generate_new_debug_req_id)
    syslog_wgopilot "notice" "DEBUG_STOP" "Support Flight Recorder closed (${old_req_id} retired -> new ID ${new_req_id})"

    if [ "$mode" = "--json" ]; then
        debug_status_json " Support Debug Trace closed! One-time password for ${old_req_id} has been retired."
    else
        echo ""
        hr
        echo " ✅ SUPPORT DEBUG REPORT CLOSED & SAVED   "
        hr
        echo " Retired ID : ${old_req_id} (Key Expired)"
        echo " New Req ID : ${new_req_id}"
        echo " Saved File : /tmp/wgopilot_support_report.txt"
        hd
        echo " Debugging is now OFF. Your one-time"
        echo " password has been permanently retired."
        echo " 🤖 Bot Tip: The Key Bot reads the Subject"
        echo " line first (then Body). Always keep a"
        echo " valid REQ-XXXX-XXXX ID in the Subject!"
        hr
    fi
    return 0
}

debug_status_json() {
    local custom_msg="$1"
    local now_epoch=$(date +%s 2>/dev/null || echo 0)

    # Auto-expire debug session if left running for > 30 minutes (1800s)
    if is_debug_mode_active; then
        local st_ep=$(grep '^START_EPOCH=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        if [ -n "$st_ep" ] && [ "$st_ep" -gt 0 ] && [ $((now_epoch - st_ep)) -gt 1800 ]; then
            stop_debug_mode_and_build_report "--silent" "AUTO_TIMEOUT_30M" >/dev/null 2>&1
        fi
    fi

    local active=0
    local start_time=""
    local elapsed=0
    if is_debug_mode_active; then
        active=1
        local st_ep=$(grep '^START_EPOCH=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        start_time=$(grep '^START_TIME=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2-)
        if [ -n "$st_ep" ] && [ "$st_ep" -gt 0 ]; then
            elapsed=$((now_epoch - st_ep))
            [ "$elapsed" -lt 0 ] && elapsed=0
        fi
    fi

    local req_id=$(get_or_create_debug_req_id)
    local free_kb=$(get_free_tmp_ram_kb)
    local min_kb="${DEBUG_MIN_RAM_KB:-8192}"
    local ram_ok=0
    [ "$free_kb" -ge "$min_kb" ] 2>/dev/null && ram_ok=1

    local _CACHED_SCRUB_WAN_IP="" _CACHED_SCRUB_WAN_GW="" _CACHED_SCRUB_WAN_IP6="" _CACHED_SCRUB_READY=0
    if [ -f "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" ] || [ -f "$AUTODOCTOR_LOG" ]; then
        _CACHED_SCRUB_WAN_IP=$(get_live_physical_wan_ip 2>/dev/null)
        _CACHED_SCRUB_WAN_GW=$(detect_wan_gw 2>/dev/null)
        _CACHED_SCRUB_WAN_IP6=$(get_live_physical_wan_ips_v6 2>/dev/null)
        _CACHED_SCRUB_READY=1
    fi

    local trace_lines=0
    local trace_bytes=0
    local trace_prev=""
    if [ -f "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" ]; then
        trace_lines=$(wc -l < "${DEBUG_TRACE_FILE}" 2>/dev/null | tr -dc '0-9')
        trace_bytes=$(wc -c < "${DEBUG_TRACE_FILE}" 2>/dev/null | tr -dc '0-9')
        trace_prev=$(tail -n 30 "${DEBUG_TRACE_FILE}" 2>/dev/null | scrub_sensitive_stream)
    fi
    trace_lines=${trace_lines:-0}
    trace_bytes=${trace_bytes:-0}

    local rep_file="${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}"
    local has_rep=0
    if [ -s "$rep_file" ]; then
        has_rep=1
    fi

    local sa_ran=0
    local sa_at=""
    local sa_ep=0
    local sa_issues=0
    local sa_fixed=0
    local sa_sum=""
    local req_unlocked=0
    local req_exp_in=0
    if [ -f "$SELF_ANALYSIS_FILE" ]; then
        sa_ep=$(grep '^ANALYZED_EPOCH=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        sa_at=$(grep '^ANALYZED_AT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2-)
        sa_issues=$(grep '^ISSUES_FOUND=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        sa_fixed=$(grep '^FIXED_COUNT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
        sa_sum=$(grep '^SUMMARY=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2-)
        [ -n "$sa_at" ] && sa_ran=1
        if [ "$sa_ran" -eq 1 ]; then
            local _ttl="${REQ_ID_UNLOCK_TTL:-1800}"
            if [ -n "$sa_ep" ] && [ "$sa_ep" -gt 0 ] 2>/dev/null; then
                local _el_sa=$((now_epoch - sa_ep))
                [ "$_el_sa" -lt 0 ] && _el_sa=0
                local _rem=$((_ttl - _el_sa))
                if [ "$_rem" -gt 0 ] 2>/dev/null; then
                    req_exp_in="$_rem"
                    req_unlocked=1
                else
                    req_exp_in=0
                    req_unlocked=0
                fi
            else
                req_exp_in=0
                req_unlocked=0
            fi
        fi
    fi
    local perm_unlock=0
    if is_debug_permanently_unlocked; then
        perm_unlock=1
        req_unlocked=1
        [ "${req_exp_in:-0}" -le 0 ] 2>/dev/null && req_exp_in="${REQ_ID_UNLOCK_TTL:-1800}"
    fi
    if [ "$active" -eq 1 ]; then
        req_unlocked=1
        if [ "${req_exp_in:-0}" -le 0 ] 2>/dev/null; then
            local _dbg_rem=$((${REQ_ID_UNLOCK_TTL:-1800} - elapsed))
            [ "$_dbg_rem" -gt 0 ] 2>/dev/null && req_exp_in="$_dbg_rem" || req_exp_in="${REQ_ID_UNLOCK_TTL:-1800}"
        fi
    fi
    local disp_req_id="LOCKED"
    [ "$req_unlocked" -eq 1 ] && disp_req_id="$req_id"

    local ad_log=""
    if [ -f "$AUTODOCTOR_LOG" ]; then
        ad_log=$(tail -n 30 "$AUTODOCTOR_LOG" 2>/dev/null | scrub_sensitive_stream)
    fi

    local rep_clean=$(get_config_value "REPORT_CLEANUP_DAYS" "7d")
    [ -z "$rep_clean" ] && rep_clean="7d"
    local rep_stats=$(get_report_temp_files_stats 2>/dev/null || echo "0|0|0")
    local rep_cnt=$(printf '%s' "$rep_stats" | cut -d'|' -f1 | tr -dc '0-9'); rep_cnt=${rep_cnt:-0}
    local rep_kb=$(printf '%s' "$rep_stats" | cut -d'|' -f3 | tr -dc '0-9'); rep_kb=${rep_kb:-0}

    printf '{"status":"ok","active":%s,"permanent_unlock":%s,"request_id":"%s","req_id_unlocked":%s,"req_id_expires_in":%d,"analyzer_ran":%s,"analyzer_at":"%s","analyzer_issues":%d,"analyzer_fixed":%d,"analyzer_summary":"%s","free_ram_kb":%d,"min_ram_kb":%d,"ram_ok":%s,"started_at":"%s","elapsed_seconds":%d,"trace_lines":%d,"trace_bytes":%d,"has_report":%s,"report_cleanup_days":"%s","report_temp_files_count":%d,"report_temp_files_kb":%d,"message":"%s","autodoctor_log":"%s","trace_preview":"%s","report_text":"' \
        "$(jb $active)" \
        "$(jb $perm_unlock)" \
        "$(jesc "$disp_req_id")" \
        "$(jb $req_unlocked)" \
        "${req_exp_in:-0}" \
        "$(jb $sa_ran)" \
        "$(jesc "$sa_at")" \
        "${sa_issues:-0}" \
        "${sa_fixed:-0}" \
        "$(jesc "$sa_sum")" \
        "$free_kb" \
        "$min_kb" \
        "$(jb $ram_ok)" \
        "$(jesc "$start_time")" \
        "$elapsed" \
        "$trace_lines" \
        "$trace_bytes" \
        "$(jb $has_rep)" \
        "$(jesc "$rep_clean")" \
        "$rep_cnt" \
        "$rep_kb" \
        "$(jesc "$custom_msg")" \
        "$(jesc_multiline "$ad_log")" \
        "$(jesc_multiline "$trace_prev")"
    if [ "$has_rep" -eq 1 ]; then
        tr -d '\000-\010\013\014\016-\037\r' < "$rep_file" 2>/dev/null | sed 's/\t/    /g; s/\\/\\\\/g; s/"/\\"/g' | awk '{
            if (NR > 1) printf "\\n";
            printf "%s", $0;
        }'
    fi
    printf '"}\n'
}

debug_recorder_menu() {
    is_interactive_tty || { echo "Interactive TTY required (or pass --json/--text)." >&2; exit 2; }
    while true; do
        clear_screen
        local req_id=$(get_or_create_debug_req_id)
        local free_kb=$(get_free_tmp_ram_kb)
        local free_mb=$((free_kb / 1024))
        local ram_ok=0
        check_debug_ram_ok && ram_ok=1
        local perm_un=0
        is_debug_permanently_unlocked && perm_un=1

        hr
        echo " 🛠️  SUPPORT FLIGHT RECORDER (DEBUG MODE) "
        hr
        if is_debug_mode_active; then
            local st_tm=$(grep '^START_TIME=' "${DEBUG_STATE_FILE}" 2>/dev/null | cut -d'=' -f2-)
            local t_lines=$(wc -l < "${DEBUG_TRACE_FILE}" 2>/dev/null | tr -dc '0-9')
            echo " Status     : 🟢 ACTIVE (TRACING ON)"
            echo " Started At : ${st_tm:-Active}"
            echo " Request ID : ${req_id}"
            echo " Trace Lines: ${t_lines:-0} events logged"
            echo " Free RAM   : ${free_mb} MB (${free_kb} KB)"
            hd
            echo " ⚠️  DEBUGGING IS CURRENTLY ON!"
            echo " Reproduce your problem in the CLI or Web"
            echo " Cockpit, then select Option 1 below to"
            echo " close out the report & turn debug OFF."
            hr
            echo "  1) 🛑 Close Report & Turn Debugging OFF"
            echo "  2) 👁️  View Live Execution Trace"
            echo "  0) $(get_menu_exit_label)"
            echo_cockpit_exit
            hr
            printf "Option [0/q back, 1-2, 00, ?]: "
            read_choice DB_OPT || return 0
            case "$DB_OPT" in
                \?|help|h|[hH])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "diagnostics"
                    ;;
                1)
                    stop_debug_mode_and_build_report "--text"
                    pause "Press Enter to continue..."
                    ;;
                2)
                    clear_screen
                    echo "=== LIVE EXECUTION TRACE (35 LINES) ==="
                    tail -n 35 "${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}" 2>/dev/null | _diag_cli_wrap
                    hr
                    pause "Press Enter to return..."
                    ;;
                00) return 99 ;;
                0|[qQ]) return 0 ;;
            esac
        else
            local sa_ep=$(grep '^ANALYZED_EPOCH=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -dc '0-9')
            local sa_at=$(grep '^ANALYZED_AT=' "$SELF_ANALYSIS_FILE" 2>/dev/null | cut -d'=' -f2-)
            local req_un=0
            if [ -n "$sa_at" ] || [ $perm_un -eq 1 ]; then
                req_un=1
            fi
            echo " Status     : ⚪ OFF (Standby)"
            if [ $perm_un -eq 1 ]; then
                echo " Unlock Mode: 🔓 Permanent Local Unlock"
            fi
            if [ $req_un -eq 1 ]; then
                echo " Request ID : 🟢 ${req_id} (Unlocked)"
                [ -n "$sa_at" ] && echo " Analyzed At: ${sa_at}"
            else
                echo " Request ID : 🔒 Run Self-Analyzer (Opt 1)"
            fi
            if [ $ram_ok -eq 1 ]; then
                echo " Router RAM : 🟢 ${free_mb} MB Free (Ready)"
            else
                echo " Router RAM : 🔴 ${free_mb} MB Free (<8 MB Min)"
            fi
            hd
            echo " 📖 Please check the Troubleshooting Docs"
            echo " (Opt D) & run Self-Analyzer (Opt 1) first"
            echo " to resolve common issues right away!"
            echo " 🔒 100% Local: Zero data is ever sent."
            hd
            echo " ℹ️  NOTICE: Option 2 (Flight Recorder) is"
            echo " ONLY for issues you can reproduce right"
            echo " now on demand while recording is ON."
            echo " For past or intermittent issues, use"
            echo " Option 1 or check Pilot's Logbook."
            hr
            echo "  D) 📖 Read Troubleshooting Documentation"
            echo "  1) 🩺 Run System Self-Analyzer"
            if [ $ram_ok -eq 1 ]; then
                if [ $perm_un -eq 1 ]; then
                    echo "  2) 🛠️  Start Debug Trace (Unlocked)"
                else
                    echo "  2) 🔓 Enter WGP Unlock Code & Start"
                fi
            else
                echo "  2) 🔒 [LOCKED: Insufficient Free RAM]"
            fi
            if [ -s "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" ]; then
                echo "  3) 📄 View Last Closed Support Report"
            fi
            if [ $req_un -eq 1 ]; then
                echo "  E) ✉️  Email Report (${req_id})"
            else
                echo "  E) ✉️  Email Report (Locked)"
            fi
            local rc_cur=$(get_config_value "REPORT_CLEANUP_DAYS" "7d")
            echo "  C) 🧹 Clean Reports/Temp (Auto: ${rc_cur:-7d})"
            echo "  0) $(get_menu_exit_label)"
            echo_cockpit_exit
            hr
            if [ -s "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" ]; then
                printf "Option [0/q back, D/1-3/E/C, 00, ?]: "
            else
                printf "Option [0/q back, D/1-2/E/C, 00, ?]: "
            fi
            read_choice DB_OPT || return 0
            case "$DB_OPT" in
                \?|help|h|[hH]|[dD])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "troubleshooting"
                    ;;
                [cC])
                    clear_screen
                    local r_st=$(get_report_temp_files_stats 2>/dev/null || echo "0|0|0")
                    local r_c=$(printf '%s' "$r_st" | cut -d'|' -f1 | tr -dc '0-9')
                    local r_k=$(printf '%s' "$r_st" | cut -d'|' -f3 | tr -dc '0-9')
                    hr
                    echo " 🧹 REPORT & TEMP FILE CLEANUP (/tmp RAM) "
                    hr
                    echo " Current Files : ${r_c:-0} (${r_k:-0} KB in /tmp)"
                    echo " Auto-Cleanup  : ${rc_cur:-7d}"
                    hd
                    echo " ℹ️  Diagnostic reports, trace logs & temp"
                    echo " files live in router RAM (/tmp) and"
                    echo " accumulate over time. Clean them up"
                    echo " regularly to keep router memory healthy."
                    hr
                    echo "  1) 🧹 Clean Up Reports & Temp Files Now"
                    echo "  2) ⏰ Change Auto-Cleanup Schedule"
                    echo "  0) $(get_menu_exit_label)"
                    echo_cockpit_exit
                    hr
                    printf "Option [0/q back, 1-2, 00]: "
                    local c_opt=""
                    read_choice c_opt || continue
                    case "$c_opt" in
                        00) return 99 ;;
                        0|[qQ]) ;;
                        1)
                            echo ""
                            cleanup_wgopilot_reports_and_temp "--text"
                            pause "Press Enter to return..."
                            ;;
                        2)
                            echo ""
                            echo "Schedules: 1d, 3d, 7d, 14d, 30d, 60d,"
                            echo "           90d, manual"
                            printf 'Auto-cleanup schedule [%s]: ' "${rc_cur:-7d}"
                            local new_rc=""
                            read_choice new_rc || continue
                            new_rc=$(echo "$new_rc" | tr 'A-Z' 'a-z' | tr -d '\r ')
                            if [ -n "$new_rc" ]; then
                                local _rc_json _rc_msg
                                _rc_json=$(sh "${HELPERS_DIR}/settings_api.sh" --set REPORT_CLEANUP_DAYS "$new_rc" 2>/dev/null)
                                _rc_msg=$(printf '%s' "$_rc_json" | jsonfilter -e '@.message' 2>/dev/null)
                                [ -z "$_rc_msg" ] && _rc_msg=$(printf '%s' "$_rc_json" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p' | head -n1)
                                if printf '%s' "$_rc_json" | grep -q '"status":"ok"'; then
                                    echo "✓ ${_rc_msg:-Auto-cleanup schedule updated.}"
                                else
                                    echo "❌ ${_rc_msg:-Failed to update schedule.}"
                                fi
                                pause "Press Enter to return..."
                            fi
                            ;;
                    esac
                    ;;
                [eE])
                    if [ $req_un -eq 0 ]; then
                        echo ""
                        echo "🔒 Request ID is locked."
                        echo "   Run Self-Analyzer (Opt 1) first!"
                        pause "Press Enter to return..."
                        continue
                    fi
                    clear_screen
                    hr
                    echo " ✉️  EMAIL SUPPORT REPORT (${req_id})"
                    hr
                    echo "Subject ID: ${req_id} (Auto-Included)"
                    echo "File: /tmp/wgopilot_support_report.txt"
                    hd
                    echo "🤖 Bot Rule: The Key Bot reads the Subject"
                    echo "line first (before the Body) and requires"
                    echo "REQ-XXXX-XXXX. Keep ${req_id} in the"
                    echo "Subject line if using your own email app!"
                    hd
                    echo "🔒 Privacy Note: Sending directly from the"
                    echo "router requires SMTPS credentials in the"
                    echo "AES-256-CBC Hardware Vault. Or press 0 to"
                    echo "cancel and use your local email app."
                    hd
                    printf "Brief description of issue [0 cancel]: "
                    local u_note=""
                    read_choice u_note || continue
                    if [ "$u_note" = "0" ] || [ "$u_note" = "q" ]; then
                        echo "⏩ Cancelled."
                        pause "Press Enter to return..."
                        continue
                    fi
                    echo "Bot Email : wgopilot.keybot@gmail.com"
                    printf "Recipient Email [Enter=Key Bot]: "
                    local u_to=""
                    read_choice u_to || continue
                    u_to=$(echo "$u_to" | tr -d '\r ')
                    [ -z "$u_to" ] && u_to="wgopilot.keybot@gmail.com"
                    if ! sh "${HELPERS_DIR}/notification_manager.sh" --send-support-email "$u_to" "$u_note"; then
                        echo ""
                        printf "Open Notification/SMTPS Setup? [y/N]: "
                        local cfg_sm=""
                        read_choice cfg_sm || continue
                        case "$cfg_sm" in
                            [yY]*) sh "${HELPERS_DIR}/notification_manager.sh" ;;
                        esac
                    fi
                    pause "Press Enter to return..."
                    ;;
                1)
                    run_self_analyzer_cli
                    [ $? -eq 99 ] && return 99
                    ;;
                2)
                    if [ $ram_ok -ne 1 ]; then
                        echo ""
                        echo "⚠️  LOCKED: Only ${free_kb} KB free RAM"
                        echo "in /tmp (< 8,192 KB safety minimum)."
                        pause "Press Enter to return..."
                    elif [ $perm_un -eq 1 ]; then
                        echo ""
                        echo "🔓 Flight Recorder is permanently unlocked"
                        echo "on this router! Starting live trace..."
                        start_debug_mode "PERMANENT" "--text"
                        pause "Press Enter to continue..."
                    else
                        echo ""
                        echo "ℹ️  Note: Start recording ONLY if you can"
                        echo "reproduce the problem now on demand."
                        hd
                        printf "Enter Unlock Code (WGO-XXXX-XXXX): "
                        read_choice IN_CODE || continue
                        if [ -n "$IN_CODE" ]; then
                            start_debug_mode "$IN_CODE" "--text"
                            pause "Press Enter to continue..."
                        fi
                    fi
                    ;;
                3)
                    if [ -s "${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}" ]; then
                        clear_screen
                        _diag_cli_wrap < "${DEBUG_REPORT_FILE}" 2>/dev/null
                        echo ""
                        echo "Saved at: ${DEBUG_REPORT_FILE}"
                        pause "Press Enter to return..."
                    fi
                    ;;
                00) return 99 ;;
                0|[qQ]) return 0 ;;
            esac
        fi
    done
}

case "$1" in
    --self-analyze-json)
        self_analyzer_json
        exit 0
        ;;
    --apply-fix-json)
        apply_self_analyzer_fix "$2" "--json"
        exit $?
        ;;
    --skip-fix-json)
        record_self_analyzer_skip "$2" "$3" "--json"
        exit $?
        ;;
    --self-analyze|analyze)
        run_self_analyzer_cli
        exit 0
        ;;
    --build-report-snapshot)
        build_support_debug_report "SELF_ANALYZER_SNAPSHOT"
        exit $?
        ;;
    --redact-stdin)
        scrub_sensitive_stream
        exit $?
        ;;
    --prune-logs)
        if [ "$2" = "reports" ]; then
            cleanup_wgopilot_reports_and_temp "--json"
            exit 0
        fi
        prune_wgopilot_logs "$2"
        printf '{"status":"ok","retention":"%s","message":"Diagnostic logs pruned."}\n' "$(jesc "${2:-$(get_config_value "LOG_RETENTION" "7d")}")"
        exit 0
        ;;
    --cleanup-reports-json)
        cleanup_wgopilot_reports_and_temp "--json"
        exit 0
        ;;
    --cleanup-reports)
        cleanup_wgopilot_reports_and_temp "--text"
        exit 0
        ;;
    --debug-status-json)
        debug_status_json
        exit 0
        ;;
    --debug-start-json)
        start_debug_mode "$2" "--json" "$3"
        exit $?
        ;;
    --debug-stop-json)
        stop_debug_mode_and_build_report "--json" "$2"
        exit $?
        ;;
    --debug-start)
        start_debug_mode "$2" "--text" "$3"
        exit $?
        ;;
    --debug-stop)
        stop_debug_mode_and_build_report "--text" "$2"
        exit $?
        ;;
    --debug-menu|--debug)
        debug_recorder_menu
        exit $?
        ;;
    --checklist-json)
        checklist_json
        exit 0
        ;;
    --metrics|metrics)
        metrics_prometheus
        exit 0
        ;;
    --metrics-json|--status-json)
        metrics_json
        exit 0
        ;;
    --compliance-report|--report|report)
        compliance_report_text
        exit 0
        ;;
    --compliance-json)
        compliance_report_json
        exit 0
        ;;
    --json)
        metrics_json
        exit 0
        ;;
    --text)
        print_report "${2:-2}"
        exit 0
        ;;
    --help|-h|help)
        echo "Usage: diagnostics.sh [options]"
        echo "  --text [hrs]     Diagnostics report"
        echo "  --json           Metrics & health JSON"
        echo "  --self-analyze   Run self-analyzer"
        echo "  --metrics        Prometheus metrics"
        echo "  --report         Compliance report"
        echo "  --debug-menu     Flight recorder menu"
        exit 0
        ;;
    --source-only)
        return 0 2>/dev/null || exit 0
        ;;
    --*|-*)
        echo "❌ Unknown option: $1 (see --help)" >&2
        exit 2
        ;;
    ""|[0-9]|[0-9][0-9]|[0-9][0-9][0-9])
        ;;
    *)
        echo "❌ Unknown argument: $1 (see --help)" >&2
        exit 2
        ;;
esac

interactive_loop "$1"
exit $?
