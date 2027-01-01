#!/bin/sh
# ==============================================================================
# Helper: Real-Time ASCII Bandwidth Speedometer & Live Tunnel Telemetry
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

# Clean terminal state on exit
restore_terminal() {
    printf "\033[?25h" # Restore cursor
    echo ""
}
trap 'restore_terminal' EXIT
trap 'restore_terminal; exit 130' INT TERM HUP

calc_telemetry() {
    local rx_r="$1"
    local tx_r="$2"
    local rx_p="$3"
    local tx_p="$4"
    local rx_tot="$5"
    local tx_tot="$6"
    local gw="${7:-12}"

    awk -v rx_r="$rx_r" -v tx_r="$tx_r" \
        -v rx_p="$rx_p" -v tx_p="$tx_p" \
        -v rx_tot="$rx_tot" -v tx_tot="$tx_tot" \
        -v gw="$gw" '
    function fmt_spd(b,  mbps, kbps) {
        mbps = (b * 8) / 1000000;
        if (mbps >= 1.0) return sprintf("%6.2f Mbps", mbps);
        kbps = (b * 8) / 1000;
        return sprintf("%6.1f Kbps", kbps);
    }
    function fmt_bytes(b) {
        if (b >= 1073741824) return sprintf("%.2f GB", b / 1073741824);
        if (b >= 1048576) return sprintf("%.2f MB", b / 1048576);
        if (b >= 1024) return sprintf("%.1f KB", b / 1024);
        return sprintf("%d B", b);
    }
    function make_gauge(val, max_s, w,  ratio, filled, empty, bar, i) {
        if (max_s <= 0) max_s = 1;
        ratio = val / max_s;
        if (ratio > 1.0) ratio = 1.0;
        if (ratio < 0.0) ratio = 0.0;
        filled = int(ratio * w);
        if (val > 0 && filled == 0) filled = 1;
        empty = w - filled;
        bar = "";
        for (i = 0; i < filled; i++) bar = bar "█";
        for (i = 0; i < empty; i++) bar = bar "░";
        return "[" bar "]";
    }
    BEGIN {
        rx_bps = rx_r * 8;
        tx_bps = tx_r * 8;
        max_bps = (rx_bps > tx_bps) ? rx_bps : tx_bps;

        if (max_bps < 1000000) {
            # Kilo Scale (Kbps) - Dynamic starting scale under 1 Mega
            scale_unit = "Kbps";
            if (max_bps <= 100000) scale_max = 100;
            else if (max_bps <= 250000) scale_max = 250;
            else if (max_bps <= 500000) scale_max = 500;
            else scale_max = 1000;

            rx_val = rx_bps / 1000;
            tx_val = tx_bps / 1000;
        } else {
            # Mega Scale (Mbps) - Auto-expands from 5 to 1000+ Mbps
            scale_unit = "Mbps";
            cur_m = max_bps / 1000000;
            if (cur_m <= 5) scale_max = 5;
            else if (cur_m <= 10) scale_max = 10;
            else if (cur_m <= 25) scale_max = 25;
            else if (cur_m <= 50) scale_max = 50;
            else if (cur_m <= 100) scale_max = 100;
            else if (cur_m <= 250) scale_max = 250;
            else if (cur_m <= 500) scale_max = 500;
            else if (cur_m <= 1000) scale_max = 1000;
            else scale_max = 2000;

            rx_val = rx_bps / 1000000;
            tx_val = tx_bps / 1000000;
        }

        scale_lbl = sprintf("0-%d %s", scale_max, scale_unit);

        printf "%s|%s|%s|%s|%s|%s|%s|%s|%s\n", \
            scale_lbl, \
            make_gauge(rx_val, scale_max, gw), \
            make_gauge(tx_val, scale_max, gw), \
            fmt_spd(rx_r), \
            fmt_spd(tx_r), \
            fmt_spd(rx_p), \
            fmt_spd(tx_p), \
            fmt_bytes(rx_tot), \
            fmt_bytes(tx_tot);
    }'
}

speedometer_loop() {
    load_config
    INTERFACE="${INTERFACE:-$(detect_interface)}"
    [ -z "$INTERFACE" ] && INTERFACE="wgopilot"
    if { [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || is_ovpn_active 2>/dev/null; } && [ -r "/sys/class/net/tun_ovpn/statistics/rx_bytes" ]; then
        INTERFACE="tun_ovpn"
    elif [ ! -r "/sys/class/net/${INTERFACE}/statistics/rx_bytes" ] && [ -r "/sys/class/net/tun_ovpn/statistics/rx_bytes" ]; then
        INTERFACE="tun_ovpn"
    fi
    local rx_path="/sys/class/net/${INTERFACE}/statistics/rx_bytes"
    local tx_path="/sys/class/net/${INTERFACE}/statistics/tx_bytes"

    if [ ! -r "$rx_path" ] || [ ! -r "$tx_path" ]; then
        clear_screen
        display_error_banner "Interface Statistics Unavailable" \
            "Interface '${INTERFACE}' does not exist or has not been brought up." \
            "Connect to a VPN location first using Option 1 or Option 2 from wgopilot." \
            "Verify interface state with 'ifstatus ${INTERFACE}' or check Option 7 -> 5."
        pause "Press Enter to return..."
        return 1
    fi

    local ep_host="" ep_port="" is_ovpn_if=0
    if [ "$INTERFACE" = "tun_ovpn" ]; then
        is_ovpn_if=1
        local _ov_prof
        _ov_prof=$(get_active_session_var "ACTIVE_OVPN_PROFILE" "")
        [ -z "$_ov_prof" ] && _ov_prof=$(get_config_value "ACTIVE_OVPN_PROFILE" "")
        ep_host=$(get_active_session_var "ACTIVE_ENDPOINT" "")
        [ -z "$ep_host" ] && [ -n "$_ov_prof" ] && ep_host=$(basename "$_ov_prof")
        [ -z "$ep_host" ] && ep_host="OpenVPN® (tun_ovpn)"
        ep_port=$(get_active_session_var "ACTIVE_PORT" "")
    else
        ep_host=$(uci -q get network.${INTERFACE}.endpoint_host)
        [ -z "$ep_host" ] && ep_host=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_host)
        ep_port=$(uci -q get network.${INTERFACE}.endpoint_port)
        [ -z "$ep_port" ] && ep_port=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_port)
    fi

    # Initial baseline
    local prev_rx=$(< "$rx_path" tr -dc '0-9' 2>/dev/null)
    prev_rx=${prev_rx:-0}
    local prev_tx=$(< "$tx_path" tr -dc '0-9' 2>/dev/null)
    prev_tx=${prev_tx:-0}
    local prev_time=$(date +%s)

    local peak_rx_bps=0
    local peak_tx_bps=0
    local session_rx_total=0
    local session_tx_total=0
    local smooth_rx=0
    local smooth_tx=0
    local can_read_nt=0
    (printf 'x' | read -n 1 -t 1 _k) >/dev/null 2>&1 && can_read_nt=1

    printf "\033[?25l" # Hide cursor

    while true; do
        local curr_rx=$(< "$rx_path" tr -dc '0-9' 2>/dev/null)
        curr_rx=${curr_rx:-0}
        local curr_tx=$(< "$tx_path" tr -dc '0-9' 2>/dev/null)
        curr_tx=${curr_tx:-0}
        local curr_time=$(date +%s)

        local elapsed=$((curr_time - prev_time))
        [ $elapsed -le 0 ] && elapsed=1

        # 32-bit counter wraparound detection (4 GB rollover) & 64-bit totals via awk
        local stats
        stats=$(awk -v c_rx="$curr_rx" -v p_rx="$prev_rx" \
                    -v c_tx="$curr_tx" -v p_tx="$prev_tx" \
                    -v s_rx="$session_rx_total" -v s_tx="$session_tx_total" \
                    -v el="$elapsed" 'BEGIN {
            d_rx = c_rx - p_rx;
            if (d_rx < 0) {
                if (c_rx + 4294967296 - p_rx <= 250000000) {
                    d_rx = c_rx + 4294967296 - p_rx;
                } else {
                    d_rx = 0;
                }
            }
            d_tx = c_tx - p_tx;
            if (d_tx < 0) {
                if (c_tx + 4294967296 - p_tx <= 250000000) {
                    d_tx = c_tx + 4294967296 - p_tx;
                } else {
                    d_tx = 0;
                }
            }
            tot_rx = s_rx + d_rx;
            tot_tx = s_tx + d_tx;
            r_rx = (el > 0) ? int(d_rx / el) : d_rx;
            r_tx = (el > 0) ? int(d_tx / el) : d_tx;
            printf "%.0f|%.0f|%.0f|%.0f|%.0f|%.0f\n", d_rx, d_tx, r_rx, r_tx, tot_rx, tot_tx;
        }')

        local rx_diff=$(echo "$stats" | cut -d'|' -f1)
        local tx_diff=$(echo "$stats" | cut -d'|' -f2)
        local rx_rate=$(echo "$stats" | cut -d'|' -f3)
        local tx_rate=$(echo "$stats" | cut -d'|' -f4)
        session_rx_total=$(echo "$stats" | cut -d'|' -f5)
        session_tx_total=$(echo "$stats" | cut -d'|' -f6)

        rx_diff=${rx_diff:-0}
        tx_diff=${tx_diff:-0}
        rx_rate=${rx_rate:-0}
        tx_rate=${tx_rate:-0}
        session_rx_total=${session_rx_total:-0}
        session_tx_total=${session_tx_total:-0}

        # Exponential moving average smoothing (alpha = 0.7) for jitter-free display
        if [ "$smooth_rx" -eq 0 ]; then
            smooth_rx=$rx_rate
        else
            smooth_rx=$(( (rx_rate * 7 + smooth_rx * 3) / 10 ))
        fi
        if [ "$smooth_tx" -eq 0 ]; then
            smooth_tx=$tx_rate
        else
            smooth_tx=$(( (tx_rate * 7 + smooth_tx * 3) / 10 ))
        fi

        [ $rx_rate -gt $peak_rx_bps ] && peak_rx_bps=$rx_rate
        [ $tx_rate -gt $peak_tx_bps ] && peak_tx_bps=$tx_rate

        local term_w=$(get_term_width)
        local gauge_w=12
        [ "$term_w" -ge 65 ] && gauge_w=20

        # Calculations, scaling, gauges, and formatting via calc_telemetry
        local telemetry=$(calc_telemetry "$smooth_rx" "$smooth_tx" "$peak_rx_bps" "$peak_tx_bps" "$session_rx_total" "$session_tx_total" "$gauge_w")

        local old_ifs="$IFS"
        IFS='|'
        set -- $telemetry
        IFS="$old_ifs"

        local scale_lbl="$1"
        local rx_gauge="$2"
        local tx_gauge="$3"
        local rx_speed_str="$4"
        local tx_speed_str="$5"
        local rx_peak_str="$6"
        local tx_peak_str="$7"
        local rx_sess_str="$8"
        local tx_sess_str="$9"

        # Handshake / tunnel state
        local hs_str="Active"
        if [ "$is_ovpn_if" -eq 1 ]; then
            if is_ovpn_active 2>/dev/null; then
                hs_str="OpenVPN Up"
            else
                hs_str="OpenVPN Down"
            fi
        else
            local hs_diff=$(get_handshake_age "" "${INTERFACE}")
            if [ "$hs_diff" -ge 0 ]; then
                hs_str="${hs_diff}s ago"
            fi
        fi

        clear_screen
        hr
        echo "    🚀  LIVE BANDWIDTH SPEEDOMETER 🚀    "
        hr
        printf "Interface : %s\n" "${INTERFACE}"
        if [ "$is_ovpn_if" -eq 1 ]; then
            if [ -n "$ep_port" ]; then
                printf "Endpoint  : %s:%s\n" "$ep_host" "$ep_port"
            else
                printf "Endpoint  : %s\n" "$ep_host"
            fi
            printf "Status    : %s | %s\n" "$hs_str" "$scale_lbl"
        else
            printf "Endpoint  : %s\n" "${ep_host:-N/A}:${ep_port:-${DEFAULT_WG_PORT:-51820}}"
            printf "Handshake : %s | %s\n" "$hs_str" "$scale_lbl"
        fi
        hd
        echo ""
        echo "📥 DOWNLOAD (RX):"
        printf "  %s %s\n" "$rx_gauge" "$rx_speed_str"
        printf "  Peak: %-10s | Total: %s\n" "$rx_peak_str" "$rx_sess_str"
        echo ""
        echo "📤 UPLOAD (TX):"
        printf "  %s %s\n" "$tx_gauge" "$tx_speed_str"
        printf "  Peak: %-10s | Total: %s\n" "$tx_peak_str" "$tx_sess_str"
        echo ""
        hd
        echo "Keys: [0/q] [00] [r]Reset [j]Tools [?]Help"
        hr

        prev_rx=$curr_rx
        prev_tx=$curr_tx
        prev_time=$curr_time

        is_interactive_tty || { restore_terminal; return 0; }

        # Instant single-key read with 1-second interval timeout (fallback to sleep 1 on strict POSIX sh)
        local key=""
        if [ "$can_read_nt" = "1" ]; then
            if read -n 1 -t 1 key 2>/dev/null; then
                case "$key" in
                    0)
                        local k2=""
                        if { read -n 1 -t 1 k2 2>/dev/null || true; } && [ "$k2" = "0" ]; then
                            restore_terminal
                            exit 99
                        fi
                        break
                        ;;
                    [qQxX])
                        break
                        ;;
                    [rR])
                        peak_rx_bps=0
                        peak_tx_bps=0
                        session_rx_total=0
                        session_tx_total=0
                        ;;
                    [jJ])
                        restore_terminal
                        related_tools_menu speed "Speedometer"
                        [ $? -eq 99 ] && exit 99
                        printf "\033[?25l"
                        ;;
                    \?|[hH])
                        local doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "speedometer"
                        ;;
                esac
            fi
        else
            sleep 1
        fi
    done

    restore_terminal
}

case "$1" in
    --source-only)
        return 0 2>/dev/null || exit 0
        ;;
    --calc)
        calc_telemetry "$2" "$3" "$4" "$5" "$6" "$7" "$8"
        exit 0
        ;;
    *)
        speedometer_loop
        exit $?
        ;;
esac
