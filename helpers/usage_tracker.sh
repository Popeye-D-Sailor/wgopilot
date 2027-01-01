#!/bin/sh
# ==============================================================================
# Helper: RAM-only Bandwidth Accounting & Latency Trend
# - Accumulates VPN tunnel RX/TX deltas per day in /tmp (zero flash wear).
# - Handles tunnel restarts / counter resets safely.
# - Latency trend is read (read-only) from the net-catch heartbeat log.
# NOTE: Data lives in RAM, so totals reset on router reboot by design.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

USAGE_DIR="${USAGE_DIR:-/tmp/wgopilot_usage}"
DAILY_DB="${USAGE_DIR}/daily.db"          # YYYY-MM-DD|rx_bytes|tx_bytes
FLASH_DAILY_DB="/etc/wgopilot/usage_daily.db"
FLASH_SYNC_TS="${USAGE_DIR}/last_flash_sync.ts"
LAST_FILE="${USAGE_DIR}/last_counters"    # active_if rx tx (last raw counters seen)
NETCATCH_LOG="${NETCATCH_LOG:-/tmp/net_catch.log}"
if [ -z "$WGOPILOT_IFACE" ]; then
    WGOPILOT_IFACE="${INTERFACE:-$CFG_INTERFACE}"
    if [ -z "$WGOPILOT_IFACE" ] && [ -f "/etc/wgopilot.conf" ]; then
        WGOPILOT_IFACE=$(sed -n 's/^INTERFACE="\?\([^"]*\)"\?/\1/p' /etc/wgopilot.conf 2>/dev/null | head -n 1)
        [ -z "$WGOPILOT_IFACE" ] && WGOPILOT_IFACE=$(sed -n 's/^WG_IFACE="\?\([^"]*\)"\?/\1/p' /etc/wgopilot.conf 2>/dev/null | head -n 1)
    fi
fi
IFACE="${WGOPILOT_IFACE:-wgopilot}"
KEEP_DAYS=62

mkdir -p "$USAGE_DIR" 2>/dev/null

restore_flash_usage() {
    mkdir -p "$USAGE_DIR" 2>/dev/null
    if [ ! -s "$DAILY_DB" ] && [ -s "$FLASH_DAILY_DB" ]; then
        cp -f "$FLASH_DAILY_DB" "$DAILY_DB" 2>/dev/null
        date +%s > "$FLASH_SYNC_TS" 2>/dev/null
    fi
}

flush_flash_usage() {
    local force="${1:-0}"
    [ ! -s "$DAILY_DB" ] && return 0
    local cap_gb
    cap_gb=$(get_config_value "DATA_CAP_GB" "0" 2>/dev/null | tr -dc '0-9'); cap_gb=${cap_gb:-0}
    if [ "$force" != "1" ] && [ "$cap_gb" -le 0 ] 2>/dev/null; then
        return 0
    fi
    local now_ep last_ep=0
    now_ep=$(date +%s 2>/dev/null || echo 0)
    [ -f "$FLASH_SYNC_TS" ] && read -r last_ep < "$FLASH_SYNC_TS" 2>/dev/null
    last_ep=$(printf '%s' "$last_ep" | tr -dc '0-9'); last_ep=${last_ep:-0}
    if [ "$force" = "1" ] || [ $((now_ep - last_ep)) -ge 86400 ]; then
        mkdir -p "/etc/wgopilot" 2>/dev/null
        if ! cmp -s "$DAILY_DB" "$FLASH_DAILY_DB" 2>/dev/null; then
            cp -f "$DAILY_DB" "${FLASH_DAILY_DB}.tmp.$$" 2>/dev/null && \
                chmod 600 "${FLASH_DAILY_DB}.tmp.$$" 2>/dev/null && \
                mv -f "${FLASH_DAILY_DB}.tmp.$$" "$FLASH_DAILY_DB" 2>/dev/null
        fi
        echo "$now_ep" > "$FLASH_SYNC_TS" 2>/dev/null
    fi
}

restore_flash_usage

get_billing_cycle_start() {
    local r_day
    r_day=$(get_config_value "BILLING_RESET_DAY" "1" 2>/dev/null | tr -dc '0-9')
    r_day=${r_day:-1}
    [ "$r_day" -lt 1 ] 2>/dev/null && r_day=1
    [ "$r_day" -gt 31 ] 2>/dev/null && r_day=31
    local t_ymd
    t_ymd=$(date +%Y-%m-%d)
    awk -v ymd="$t_ymd" -v rd="$r_day" '
    function max_days(yr, mo) {
        if (mo == 2) {
            if ((yr % 4 == 0 && yr % 100 != 0) || (yr % 400 == 0)) return 29
            return 28
        }
        if (mo == 4 || mo == 6 || mo == 9 || mo == 11) return 30
        return 31
    }
    BEGIN {
        split(ymd, p, "-")
        y = p[1] + 0; m = p[2] + 0; d = p[3] + 0
        eff_cur_rd = rd
        md_cur = max_days(y, m)
        if (eff_cur_rd > md_cur) eff_cur_rd = md_cur
        if (d < eff_cur_rd) {
            m = m - 1
            if (m < 1) { m = 12; y = y - 1 }
        }
        md_tgt = max_days(y, m)
        if (rd > md_tgt) rd = md_tgt
        printf "%04d-%02d-%02d", y, m, rd
    }'
}

read_counters() {
    # Prints "<active_if> <rx> <tx>" for the active OpenVPN® or WireGuard® tunnel, or nothing if absent
    local out=""
    if [ -d "/sys/class/net/tun_ovpn" ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        out=$(awk '{sub(/^[[:space:]]+/, ""); split($0, a, /[: ]+/); if (a[1] == "tun_ovpn") {printf "tun_ovpn %.0f %.0f\n", a[2], a[10]; exit}}' /proc/net/dev 2>/dev/null)
        if [ -z "$out" ] && [ -r "/sys/class/net/tun_ovpn/statistics/rx_bytes" ]; then
            local ov_rx ov_tx
            read -r ov_rx < /sys/class/net/tun_ovpn/statistics/rx_bytes 2>/dev/null
            read -r ov_tx < /sys/class/net/tun_ovpn/statistics/tx_bytes 2>/dev/null
            [ -n "$ov_rx" ] && out="tun_ovpn ${ov_rx:-0} ${ov_tx:-0}"
        fi
    else
        local _wg_cli="wg"
        command -v _wg_bin >/dev/null 2>&1 && _wg_cli=$(_wg_bin "$IFACE")
        out=$("$_wg_cli" show "$IFACE" transfer 2>/dev/null | awk -v ifn="$IFACE" '{rx+=$2; tx+=$3} END{ if (NR>0) printf "%s %.0f %.0f\n", ifn, rx, tx }')
        if [ -z "$out" ] && [ -d "/sys/class/net/${IFACE}" ]; then
            out=$(awk -v ifn="$IFACE" '{sub(/^[[:space:]]+/, ""); split($0, a, /[: ]+/); if (a[1] == ifn) {printf "%s %.0f %.0f\n", ifn, a[2], a[10]; exit}}' /proc/net/dev 2>/dev/null)
        fi
    fi
    [ -n "$out" ] && printf '%s\n' "$out"
}

# Optional Monthly Data-Cap Threshold Alert (Starlink / 5G Hotspot Saver)
check_data_cap_alert() {
    local cap_gb warn_pct
    cap_gb=$(get_config_value "DATA_CAP_GB" "0" 2>/dev/null | tr -dc '0-9'); cap_gb=${cap_gb:-0}
    warn_pct=$(get_config_value "DATA_CAP_WARN_PCT" "80" 2>/dev/null | tr -dc '0-9'); warn_pct=${warn_pct:-80}
    local cap_alert_file="${USAGE_DIR}/data_cap_alert.state"
    if [ "$cap_gb" -gt 0 ] 2>/dev/null && [ -s "$DAILY_DB" ]; then
        local cycle_start cap_eval cap_state used_gb_str used_pct
        cycle_start=$(get_billing_cycle_start)
        cap_eval=$(awk -F'|' -v cs="$cycle_start" -v cgb="$cap_gb" -v wp="$warn_pct" '
            $1 >= cs { s += ($2 + $3) }
            END {
                used_gb = s / 1073741824.0
                if (cgb > 0) pct = s * 100.0 / (cgb * 1073741824.0)
                else pct = 0
                st = "ok"
                if (pct >= 100.0) st = "100"
                else if (wp > 0 && pct >= wp) st = "warn"
                printf "%s %.2f %d", st, used_gb, int(pct + 0.5)
            }
        ' "$DAILY_DB" 2>/dev/null)
        set -- $cap_eval
        cap_state="${1:-ok}"
        used_gb_str="${2:-0.00}"
        used_pct="${3:-0}"
        local alert_stamp="${USAGE_DIR}/cap_alert_${cycle_start}"
        if [ "$cap_state" = "100" ] || [ "$cap_state" = "warn" ]; then
            printf '%s|%s|%s\n' "$used_pct" "$used_gb_str" "$cap_gb" > "$cap_alert_file" 2>/dev/null
            if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                if [ "$cap_state" = "100" ] && [ "$(cat "$alert_stamp" 2>/dev/null)" != "100" ]; then
                    echo "100" > "$alert_stamp"
                    sh "${HELPERS_DIR}/notification_manager.sh" --send "DATA_CAP" "${used_gb_str} GB / ${cap_gb} GB (${used_pct}%)" "Monthly VPN data usage reached ${used_gb_str} GB of ${cap_gb} GB cap (${used_pct}%)" >/dev/null 2>&1 &
                elif [ "$cap_state" = "warn" ] && [ ! -f "$alert_stamp" ]; then
                    echo "warn" > "$alert_stamp"
                    sh "${HELPERS_DIR}/notification_manager.sh" --send "DATA_CAP" "${used_gb_str} GB / ${cap_gb} GB (${used_pct}%)" "Monthly VPN data usage reached ${used_gb_str} GB of ${cap_gb} GB cap (${used_pct}%)" >/dev/null 2>&1 &
                fi
            fi
        else
            rm -f "$cap_alert_file" "$alert_stamp" 2>/dev/null
        fi
    else
        rm -f "$cap_alert_file" 2>/dev/null
    fi
}

_ut_unlock() {
    local _prev="${1:-}"
    rm -f "${DAILY_DB}.tmp.$$" 2>/dev/null || true
    release_file_lock "usage" 2>/dev/null || true
    trap - INT TERM
    [ -n "$_prev" ] && eval "$_prev"
}

sample_usage() {
    acquire_file_lock "usage" 0 || return 0
    local _ut_prev_traps
    _ut_prev_traps=$(trap 2>/dev/null)
    trap 'rm -f "${DAILY_DB}.tmp.$$" 2>/dev/null || true; release_file_lock "usage" 2>/dev/null || true; trap - INT TERM; [ -n "${_ut_prev_traps:-}" ] && eval "$_ut_prev_traps"; exit 130' INT
    trap 'rm -f "${DAILY_DB}.tmp.$$" 2>/dev/null || true; release_file_lock "usage" 2>/dev/null || true; trap - INT TERM; [ -n "${_ut_prev_traps:-}" ] && eval "$_ut_prev_traps"; exit 143' TERM
    restore_flash_usage
    local cur active_if rx tx last_if="" last_rx=0 last_tx=0 f1="" f2="" f3="" d_rx d_tx today
    cur=$(read_counters)
    if [ -z "$cur" ]; then
        check_data_cap_alert
        _ut_unlock "$_ut_prev_traps"
        return 0
    fi
    set -- $cur
    active_if="$1"; rx="${2:-0}"; tx="${3:-0}"

    if [ -f "$LAST_FILE" ]; then
        read -r f1 f2 f3 < "$LAST_FILE" 2>/dev/null
        if [ -n "$f3" ]; then
            last_if="$f1"; last_rx="${f2:-0}"; last_tx="${f3:-0}"
        else
            last_if="$active_if"; last_rx="${f1:-0}"; last_tx="${f2:-0}"
        fi
        if [ "$last_if" != "$active_if" ]; then
            echo "$active_if $rx $tx" > "$LAST_FILE"
            check_data_cap_alert
            _ut_unlock "$_ut_prev_traps"
            return 0
        fi
    else
        # First sample: record a baseline only. The raw counter covers the whole
        # tunnel lifetime, so attributing it to "today" would over-report.
        echo "$active_if $rx $tx" > "$LAST_FILE"
        check_data_cap_alert
        _ut_unlock "$_ut_prev_traps"
        return 0
    fi

    # Compute 64-bit safe deltas inside awk (protects against 32-bit ash integer overflow at 2.14GB)
    local deltas
    deltas=$(awk -v rx="$rx" -v tx="$tx" -v lrx="$last_rx" -v ltx="$last_tx" 'BEGIN {
        drx = (rx + 0 >= lrx + 0) ? (rx - lrx) : rx;
        dtx = (tx + 0 >= ltx + 0) ? (tx - ltx) : tx;
        printf "%.0f %.0f\n", drx, dtx;
    }')
    d_rx=${deltas% *}; d_tx=${deltas#* }
    d_rx=${d_rx:-0}; d_tx=${d_tx:-0}
    if [ "$(date +%Y 2>/dev/null || echo 1970)" -lt 2026 ] 2>/dev/null; then
        _ut_unlock "$_ut_prev_traps"
        return 0
    fi
    echo "$active_if $rx $tx" > "$LAST_FILE"

    today=$(date +%Y-%m-%d)
    touch "$DAILY_DB"
    if grep -q "^${today}|" "$DAILY_DB" 2>/dev/null; then
        local tmp_db="${DAILY_DB}.tmp.$$";
        if awk -F'|' -v d="$today" -v a="$d_rx" -v b="$d_tx" 'BEGIN{OFS="|"}
            $1==d {
                s2 = ($2 + a); s3 = ($3 + b);
                printf "%s|%.0f|%.0f\n", $1, s2, s3;
                next
            }
            {print}' "$DAILY_DB" > "$tmp_db"; then
            mv -f "$tmp_db" "$DAILY_DB"
        else
            rm -f "$tmp_db" 2>/dev/null
        fi
    else
        echo "${today}|${d_rx}|${d_tx}" >> "$DAILY_DB"
    fi

    # Prune old days
    trim_log_file "$DAILY_DB" "$KEEP_DAYS" "$KEEP_DAYS"
    flush_flash_usage 0
    check_data_cap_alert

    # Native lightweight VPN latency heartbeat (if external net_catch daemon is not active and Metered Saver is off)
    if [ "$(get_config_value "METERED_WAN_SAVER" "0" 2>/dev/null)" != "1" ]; then
        if [ ! -f "/tmp/net_catch.pid" ] || ! kill -0 "$(cat /tmp/net_catch.pid 2>/dev/null)" 2>/dev/null; then
            local hb_connected=0 hs_raw=""
            if [ "$active_if" = "tun_ovpn" ]; then
                hb_connected=1
            else
                local _wg_cli_hb="wg"
                command -v _wg_bin >/dev/null 2>&1 && _wg_cli_hb=$(_wg_bin "$IFACE")
                hs_raw=$("$_wg_cli_hb" show "$IFACE" latest-handshakes 2>/dev/null | awk 'NR==1 {print $2}')
                [ -n "$hs_raw" ] && [ "$hs_raw" -gt 0 ] 2>/dev/null && hb_connected=1
            fi
            if [ "$hb_connected" -eq 1 ]; then
                local vpn_rtt hs_sec=0
                vpn_rtt=$(ping -c 1 -W 1 -I "$active_if" 1.1.1.1 2>/dev/null | awk -F'/' '/rtt|round-trip/ {print $5}')
                if [ -n "$vpn_rtt" ]; then
                    if [ "$active_if" != "tun_ovpn" ] && [ -n "$hs_raw" ] && [ "$hs_raw" -gt 0 ] 2>/dev/null; then
                        hs_sec=$(( $(date +%s) - hs_raw ))
                    fi
                    printf '[%s] HEARTBEAT: VPN:%sms (HS:%ss)\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$vpn_rtt" "$hs_sec" >> "$NETCATCH_LOG"
                    trim_log_file "$NETCATCH_LOG" 200 150
                fi
            fi
        fi
    fi
    _ut_unlock "$_ut_prev_traps"
}

emit_json() {
    sample_usage
    local today month cycle_start rx_t=0 tx_t=0 rx_m=0 tx_m=0 days_json="" first=1
    today=$(date +%Y-%m-%d)
    month=$(date +%Y-%m)
    cycle_start=$(get_billing_cycle_start)

    local d_cap d_rst d_wrn d_sav
    d_cap=$(get_config_value "DATA_CAP_GB" "0" 2>/dev/null | tr -dc '0-9'); d_cap=${d_cap:-0}
    d_rst=$(get_config_value "BILLING_RESET_DAY" "1" 2>/dev/null | tr -dc '0-9'); d_rst=${d_rst:-1}
    d_wrn=$(get_config_value "DATA_CAP_WARN_PCT" "80" 2>/dev/null | tr -dc '0-9'); d_wrn=${d_wrn:-80}
    d_sav=$(get_config_value "METERED_WAN_SAVER" "0" 2>/dev/null)

    if [ -f "$DAILY_DB" ]; then
        local db_stats
        db_stats=$(awk -F'|' -v d="$today" -v cs="$cycle_start" '
            $1==d { rxt=$2+0; txt=$3+0 }
            $1>=cs { rxm+=$2; txm+=$3 }
            END { printf "%.0f %.0f %.0f %.0f", rxt+0, txt+0, rxm+0, txm+0 }
        ' "$DAILY_DB")
        set -- $db_stats
        rx_t=${1:-0}; tx_t=${2:-0}; rx_m=${3:-0}; tx_m=${4:-0}
        days_json=$(tail -n 31 "$DAILY_DB" | awk -F'|' '{if (n++ > 0) printf ","; printf "{\"date\":\"%s\",\"rx\":%.0f,\"tx\":%.0f}", $1, $2+0, $3+0}')
    fi

    # Latency stats (single pass over net_catch.log)
    local lat_json="[]" l_avg=0 l_min=0 l_max=0 l_cnt=0
    if [ -f "$NETCATCH_LOG" ]; then
        local lat_all
        lat_all=$(grep 'HEARTBEAT' "$NETCATCH_LOG" 2>/dev/null | tail -n 40 | awk '
            BEGIN { pts = "[" }
            {
                ts = substr($1,2) " " substr($2,1,8)
                v_str = "null"
                if (match($0, /VPN:[0-9.]+ms/)) {
                    v_str = substr($0, RSTART+4, RLENGTH-6)
                    v = v_str + 0
                    s += v; cnt++
                    if (min == "" || v < min) min = v
                    if (v > max) max = v
                }
                if (n++ > 0) pts = pts ","
                pts = pts "{\"t\":\"" ts "\",\"ms\":" v_str "}"
            }
            END {
                pts = pts "]"
                if (cnt > 0) printf "%.1f|%.1f|%.1f|%d|%s\n", s/cnt, min, max, cnt, pts
                else printf "0|0|0|0|%s\n", pts
            }
        ')
        IFS='|' read -r l_avg l_min l_max l_cnt lat_json <<EOF
$lat_all
EOF
        l_avg=${l_avg:-0}; l_min=${l_min:-0}; l_max=${l_max:-0}; l_cnt=${l_cnt:-0}; lat_json=${lat_json:-[]}
    fi

    local ram_only="true"
    if [ "${d_cap:-0}" -gt 0 ] 2>/dev/null || [ -s "$FLASH_DAILY_DB" ]; then
        ram_only="false"
    fi

    printf '{"status":"ok","today":{"date":"%s","rx":%s,"tx":%s},"month":{"label":"%s","cycle_start":"%s","rx":%s,"tx":%s},"days":[%s],"latency":{"avg":%s,"min":%s,"max":%s,"samples":%s,"points":%s},"data_cap_gb":%d,"billing_reset_day":%d,"data_cap_warn_pct":%d,"metered_wan_saver":%s,"ram_only":%s}\n' \
        "$today" "$rx_t" "$tx_t" "$month" "$cycle_start" "$rx_m" "$tx_m" "$days_json" "$l_avg" "$l_min" "$l_max" "$l_cnt" "$lat_json" "$d_cap" "$d_rst" "$d_wrn" "$(jbool "$d_sav")" "$ram_only"
}

emit_text() {
    sample_usage
    local today month cycle_start rxt_h="0 B" txt_h="0 B" rxm_h="0 B" txm_h="0 B" recent_rows=""
    today=$(date +%Y-%m-%d); month=$(date +%Y-%m)
    cycle_start=$(get_billing_cycle_start)
    if [ -s "$DAILY_DB" ]; then
        local db_parsed first_row
        db_parsed=$(awk -F'|' -v d="$today" -v cs="$cycle_start" '
            function hbytes(b,   u, i) {
                split("B KB MB GB TB", u, " "); i = 1; b = b + 0
                while (b >= 1024 && i < 5) { b /= 1024; i++ }
                if (i == 1) return sprintf("%d %s", b, u[i])
                return sprintf("%.2f %s", b, u[i])
            }
            $1 == d { rxt = $2 + 0; txt = $3 + 0 }
            $1 >= cs { rxm += $2; txm += $3 }
            {
                row[NR] = sprintf("   %s   ↓ %-10s ↑ %s", $1, hbytes($2), hbytes($3))
            }
            END {
                printf "%s|%s|%s|%s\n", hbytes(rxt), hbytes(txt), hbytes(rxm), hbytes(txm)
                start = (NR > 7) ? NR - 6 : 1
                for (i = start; i <= NR; i++) print row[i]
            }
        ' "$DAILY_DB")
        first_row="${db_parsed%%
*}"
        IFS='|' read -r rxt_h txt_h rxm_h txm_h <<EOF
$first_row
EOF
        rxt_h=${rxt_h:-0 B}; txt_h=${txt_h:-0 B}; rxm_h=${rxm_h:-0 B}; txm_h=${txm_h:-0 B}
        case "$db_parsed" in
            *"
"*) recent_rows="${db_parsed#*
}" ;;
        esac
    fi
    local d_cap d_rst d_wrn d_sav
    d_cap=$(get_config_value "DATA_CAP_GB" "0" | tr -dc '0-9'); d_cap=${d_cap:-0}
    d_rst=$(get_config_value "BILLING_RESET_DAY" "1" | tr -dc '0-9'); d_rst=${d_rst:-1}
    d_wrn=$(get_config_value "DATA_CAP_WARN_PCT" "80" | tr -dc '0-9'); d_wrn=${d_wrn:-80}
    d_sav=$(get_config_value "METERED_WAN_SAVER" "0")
    hr
    echo "   📈  BANDWIDTH & LATENCY TRENDS 📈      "
    hr
    if [ -s "$FLASH_DAILY_DB" ] || [ "${d_cap:-0}" -gt 0 ] 2>/dev/null; then
        echo " (Flash-backed daily DB active)"
    else
        echo " (RAM only - resets on reboot)"
    fi
    hd
    printf " Today      : ↓ %s   ↑ %s\n" "$rxt_h" "$txt_h"
    printf " This cycle : ↓ %s   ↑ %s\n" "$rxm_h" "$txm_h"
    local stats
    stats=$(grep 'HEARTBEAT' "$NETCATCH_LOG" 2>/dev/null | tail -n 40 | awk '
        match($0, /VPN:[0-9.]+ms/) { v = substr($0, RSTART+4, RLENGTH-6)+0; s+=v; n++; if (min==""||v<min) min=v; if (v>max) max=v }
        END { if (n>0) printf "%.1f %.1f %.1f %d", s/n, min, max, n; else printf "0 0 0 0" }')
    set -- $stats
    printf ' VPN ping: %sms avg (%s-%sms, n=%s)\n' "$1" "$2" "$3" "$4" | fold -s -w 42
    hd
    if [ "$d_cap" -gt 0 ] 2>/dev/null; then
        printf " Data Cap   : %s GB (Warn %s%%, Day %s)\n" "$d_cap" "$d_wrn" "$d_rst"
    else
        echo " Data Cap   : Off (Unlimited)"
    fi
    printf " Metered Sav: %s\n" "$([ "$d_sav" = "1" ] && echo "🟢 ON" || echo "⚪ OFF")"
    hd
    echo " Recent days:"
    if [ -n "$recent_rows" ]; then
        printf '%s\n' "$recent_rows"
    else
        echo "   (collecting data — check back soon)"
    fi
    hr
}

apply_usage_setting() {
    local k="$1" v="$2" out msg
    out=$("${HELPERS_DIR}/settings_api.sh" --set "$k" "$v" 2>/dev/null)
    msg=$(printf '%s\n' "$out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
    if printf '%s\n' "$out" | grep -q '"status":"ok"'; then
        set_last_msg "${msg:-Saved}"
        return 0
    else
        set_last_msg "${msg:-Invalid value}"
        return 1
    fi
}

data_cap_menu() {
    while true; do
        load_config
        clear_screen
        local d_cap d_rst d_wrn d_sav
        d_cap=$(get_config_value "DATA_CAP_GB" "0" | tr -dc '0-9'); d_cap=${d_cap:-0}
        d_rst=$(get_config_value "BILLING_RESET_DAY" "1" | tr -dc '0-9'); d_rst=${d_rst:-1}
        d_wrn=$(get_config_value "DATA_CAP_WARN_PCT" "80" | tr -dc '0-9'); d_wrn=${d_wrn:-80}
        d_sav=$(get_config_value "METERED_WAN_SAVER" "0")
        local cap_disp="⚪ Off (Unlimited)"
        [ "$d_cap" -gt 0 ] 2>/dev/null && cap_disp="🟢 ${d_cap} GB / month"
        local sav_disp="⚪ OFF"
        [ "$d_sav" = "1" ] && sav_disp="🟢 ON (Low-Data)"

        hr
        echo "   📊  DATA-CAP & METERED WAN SAVER 📊    "
        hr
        echo "📍 Cockpit > Diag > Usage > Data-Cap"
        echo_last_msg
        echo "  1) 📶 Data Cap : ${cap_disp}"
        echo "  2) 📅 Billing Reset Day: Day ${d_rst}"
        echo "  3) ⚠️  Warn Threshold  : ${d_wrn}%"
        echo "  4) 🛰️  Metered Saver   : ${sav_disp}"
        hd
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-4, 00]: "
        local dc_opt=""
        if ! read_choice dc_opt; then return 0; fi
        case "$dc_opt" in
            1)
                printf "Monthly Cap GB [0=off, 1-50000]: "
                local v_cap=""
                read_choice v_cap || return 0
                v_cap=$(printf '%s' "$v_cap" | tr -dc '0-9')
                if [ -n "$v_cap" ]; then
                    apply_usage_setting DATA_CAP_GB "$v_cap"
                fi
                ;;
            2)
                printf "Billing Reset Day [1-31]: "
                local v_day=""
                read_choice v_day || return 0
                if echo "$v_day" | grep -qE '^[0-9]+$' && [ "$v_day" -ge 1 ] && [ "$v_day" -le 31 ]; then
                    apply_usage_setting BILLING_RESET_DAY "$v_day"
                else
                    set_last_msg "Reset day must be between 1 and 31."
                fi
                ;;
            3)
                printf "Warning Threshold %% [10-100]: "
                local v_wrn=""
                read_choice v_wrn || return 0
                if echo "$v_wrn" | grep -qE '^[0-9]+$' && [ "$v_wrn" -ge 10 ] && [ "$v_wrn" -le 100 ]; then
                    apply_usage_setting DATA_CAP_WARN_PCT "$v_wrn"
                else
                    set_last_msg "Warning threshold must be 10-100%."
                fi
                ;;
            4)
                if [ "$d_sav" = "1" ]; then
                    apply_usage_setting METERED_WAN_SAVER 0
                else
                    apply_usage_setting METERED_WAN_SAVER 1
                fi
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
        esac
    done
}

usage_menu() {
    while true; do
        clear_screen
        emit_text
        echo_last_msg
        echo "Actions:"
        echo "  C) 📊 Data-Cap & Metered Saver"
        echo "  R) 🔄 Refresh / Sample Counters"
        echo "  X) 🗑️  Reset Usage Counters"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, C/R/X, 00]: "
        local u_opt=""
        if ! read_choice u_opt; then return 0; fi
        case "$u_opt" in
            [cC])
                data_cap_menu
                [ $? -eq 99 ] && return 99
                ;;
            [rR])
                sample_usage
                set_last_msg "Bandwidth counters sampled."
                ;;
            [xX])
                if is_interactive_tty && ! confirm_prompt "Reset all bandwidth and latency counters?" "n"; then
                    set_last_msg "Reset cancelled."
                else
                    rm -rf "$USAGE_DIR" "$FLASH_DAILY_DB" 2>/dev/null
                    mkdir -p "$USAGE_DIR" 2>/dev/null
                    set_last_msg "Usage counters reset."
                fi
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
        esac
    done
}

case "$1" in
    --sample)        sample_usage ;;
    --flush-flash)   flush_flash_usage 1 ;;
    --restore-flash) restore_flash_usage ;;
    --reset)         rm -rf "$USAGE_DIR" "$FLASH_DAILY_DB" 2>/dev/null; echo '{"status":"ok","reset":true}' ;;
    --text)          emit_text ;;
    --menu)          usage_menu; exit $? ;;
    --data-cap)      data_cap_menu; exit $? ;;
    --json|"")       emit_json ;;
    *) echo "Usage: $0 [--json|--text|--menu|--data-cap|--sample|--flush-flash|--restore-flash|--reset]"; exit 1 ;;
esac
exit 0
