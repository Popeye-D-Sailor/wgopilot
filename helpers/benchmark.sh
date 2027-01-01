#!/bin/sh
# ==============================================================================
# Helper: Speed Benchmarker, Throughput Speed Test & Scheduler
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config
INTERFACE="${INTERFACE:-$(detect_interface)}"

BENCH_PID_FILE="/tmp/wgopilot_sp_pids_$$.tmp"

_bench_record_pid() {
    [ -n "${1:-}" ] && printf '%s\n' "$1" >> "$BENCH_PID_FILE" 2>/dev/null
}

_bench_kill_children() {
    if [ -s "$BENCH_PID_FILE" ]; then
        local _bp
        while IFS= read -r _bp || [ -n "$_bp" ]; do
            case "$_bp" in ''|*[!0-9]*) continue ;; esac
            if command -v _kill_pid_tree >/dev/null 2>&1; then
                _kill_pid_tree "$_bp" >/dev/null 2>&1 || true
            else
                kill -TERM "$_bp" >/dev/null 2>&1 || true
            fi
        done < "$BENCH_PID_FILE"
        : > "$BENCH_PID_FILE" 2>/dev/null
    fi
}

_bench_cleanup() {
    _bench_kill_children
    rm -f "$BENCH_PID_FILE" "/tmp/speedtest_up_$$.tmp" "/tmp/wgopilot_bench_eps_$$.tmp" /tmp/wgopilot_sp_*_$$_*.tmp 2>/dev/null
}

trap '_bench_cleanup' EXIT
trap '_bench_cleanup; exit 130' INT TERM HUP

get_uptime_ms() {
    local _ms
    _ms=$(awk '{print int($1 * 1000)}' /proc/uptime 2>/dev/null | tr -dc '0-9')
    echo "${_ms:-0}"
}

# Multi-stream parallel router throughput engine (4 streams across CPU cores)
# Uses HTTP over the encrypted VPN tunnel first to avoid redundant user-space TLS
# CPU bottlenecking on embedded ARM/MIPS routers, with automatic HTTPS fallback.
measure_multistream_dl_mbps() {
    local streams="${1:-4}"
    local bytes_per_stream="${2:-20000000}"
    local max_budget="${3:-0}"
    local dl_deadline=0
    if [ "${max_budget:-0}" -gt 0 ] 2>/dev/null; then
        dl_deadline=$(( $(date +%s 2>/dev/null || echo 0) + max_budget ))
    fi
    local t_start t_end elapsed_ms total_bytes i proto dl_to rem_s
    local fallback_used=0

    # 1. Primary endpoint: Cloudflare speed test
    local cf_dl_base="${SPEEDTEST_CF_DOWN_URL:-https://speed.cloudflare.com/__down}"
    cf_dl_base="${cf_dl_base#https://}"
    cf_dl_base="${cf_dl_base#http://}"
    for proto in http https; do
        dl_to=12
        if [ "$dl_deadline" -gt 0 ]; then
            rem_s=$(( dl_deadline - $(date +%s 2>/dev/null || echo 0) ))
            [ "$rem_s" -lt 3 ] && break
            dl_to=6
            [ "$rem_s" -lt "$dl_to" ] && dl_to="$rem_s"
        fi
        rm -f /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_start=$(get_uptime_ms | tr -dc '0-9')
        i=1
        while [ "$i" -le "$streams" ]; do
            if command -v curl >/dev/null 2>&1; then
                curl -w '%{size_download}\n' -s -L -o /dev/null --connect-timeout 3 -m "$dl_to" "${proto}://${cf_dl_base}?bytes=${bytes_per_stream}" > "/tmp/wgopilot_sp_dl_$$_${i}.tmp" 2>/dev/null &
            else
                (
                    http_download "${proto}://${cf_dl_base}?bytes=${bytes_per_stream}" "/dev/null" "$dl_to" && echo "$bytes_per_stream" > "/tmp/wgopilot_sp_dl_$$_${i}.tmp"
                ) &
            fi
            _bench_record_pid "$!"
            i=$((i + 1))
        done
        wait
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_end=$(get_uptime_ms | tr -dc '0-9')
        total_bytes=$(cat /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null | awk '{s += $1} END {print int(s)}' | tr -dc '0-9')
        total_bytes=${total_bytes:-0}
        rm -f /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null
        elapsed_ms=0
        if [ -n "$t_start" ] && [ -n "$t_end" ]; then
            elapsed_ms=$((t_end - t_start))
        fi
        if [ "${total_bytes:-0}" -gt 1000000 ] && [ "${elapsed_ms:-0}" -gt 0 ]; then
            awk -v b="$total_bytes" -v ms="$elapsed_ms" -v fb="$fallback_used" 'BEGIN { printf "%.2f|%d|%d", (b * 8 / 1000000) / (ms / 1000), ms, fb }'
            return 0
        fi
    done

    # 2. Secondary fallback global CDN endpoint if Cloudflare is blocked or throttled
    fallback_used=1
    local fb_url="https://proof.ovh.net/files/10Mb.dat"
    local fb_bytes=10485760
    for proto in https http; do
        [ "$proto" = "http" ] && fb_url="http://proof.ovh.net/files/10Mb.dat"
        dl_to=12
        if [ "$dl_deadline" -gt 0 ]; then
            rem_s=$(( dl_deadline - $(date +%s 2>/dev/null || echo 0) ))
            [ "$rem_s" -lt 3 ] && break
            dl_to=6
            [ "$rem_s" -lt "$dl_to" ] && dl_to="$rem_s"
        fi
        rm -f /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_start=$(get_uptime_ms | tr -dc '0-9')
        i=1
        while [ "$i" -le "$streams" ]; do
            if command -v curl >/dev/null 2>&1; then
                curl -w '%{size_download}\n' -s -L -o /dev/null --connect-timeout 3 -m "$dl_to" "$fb_url" > "/tmp/wgopilot_sp_dl_$$_${i}.tmp" 2>/dev/null &
            else
                (
                    http_download "$fb_url" "/dev/null" "$dl_to" && echo "$fb_bytes" > "/tmp/wgopilot_sp_dl_$$_${i}.tmp"
                ) &
            fi
            _bench_record_pid "$!"
            i=$((i + 1))
        done
        wait
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_end=$(get_uptime_ms | tr -dc '0-9')
        total_bytes=$(cat /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null | awk '{s += $1} END {print int(s)}' | tr -dc '0-9')
        total_bytes=${total_bytes:-0}
        rm -f /tmp/wgopilot_sp_dl_$$_*.tmp 2>/dev/null
        elapsed_ms=0
        if [ -n "$t_start" ] && [ -n "$t_end" ]; then
            elapsed_ms=$((t_end - t_start))
        fi
        if [ "${total_bytes:-0}" -gt 500000 ] && [ "${elapsed_ms:-0}" -gt 0 ]; then
            awk -v b="$total_bytes" -v ms="$elapsed_ms" -v fb="$fallback_used" 'BEGIN { printf "%.2f|%d|%d", (b * 8 / 1000000) / (ms / 1000), ms, fb }'
            return 0
        fi
    done

    echo "0.00|0|0"
    return 1
}

get_bench_mem_avail_kb() {
    local _kb
    _kb=$(awk '/^MemAvailable:/ {print $2; found=1; exit} END {if (!found) print 65536}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    echo "${_kb:-65536}"
}

measure_multistream_ul_mbps() {
    local streams="${1:-4}"
    local mb_per_stream="${2:-3}"
    local max_budget="${3:-0}"
    local ul_deadline=0
    if [ "${max_budget:-0}" -gt 0 ] 2>/dev/null; then
        ul_deadline=$(( $(date +%s 2>/dev/null || echo 0) + max_budget ))
    fi
    local mem_avail_kb=$(get_bench_mem_avail_kb)
    if [ "${mem_avail_kb:-65536}" -lt 32768 ]; then
        [ "$streams" -gt 2 ] && streams=2
        [ "$mb_per_stream" -gt 1 ] && mb_per_stream=1
    fi
    local up_file="/tmp/speedtest_up_$$.tmp"
    local bytes_per_stream=$((mb_per_stream * 1000000))
    dd if=/dev/zero of="$up_file" bs=1M count="$mb_per_stream" >/dev/null 2>&1

    local tls_c="-k" tls_u="--no-check-certificate"
    [ -f /etc/ssl/certs/ca-certificates.crt ] && tls_c="" && tls_u=""

    local cf_ul_base="${SPEEDTEST_CF_UP_URL:-https://speed.cloudflare.com/__up}"
    cf_ul_base="${cf_ul_base#https://}"
    cf_ul_base="${cf_ul_base#http://}"

    local t_start t_end elapsed_ms total_bytes i proto ul_to rem_s
    for proto in https http; do
        ul_to=10
        if [ "$ul_deadline" -gt 0 ]; then
            rem_s=$(( ul_deadline - $(date +%s 2>/dev/null || echo 0) ))
            [ "$rem_s" -lt 3 ] && break
            [ "$rem_s" -lt "$ul_to" ] && ul_to="$rem_s"
        fi
        rm -f /tmp/wgopilot_sp_ul_$$_*.tmp 2>/dev/null
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_start=$(get_uptime_ms | tr -dc '0-9')
        i=1
        while [ "$i" -le "$streams" ]; do
            if command -v curl >/dev/null 2>&1; then
                curl -w '%{size_upload}\n' -s $tls_c --connect-timeout 3 -m "$ul_to" -X POST -T "$up_file" "${proto}://${cf_ul_base}" -o /dev/null > "/tmp/wgopilot_sp_ul_$$_${i}.tmp" 2>/dev/null &
            else
                (
                    if [ "$ul_to" -lt 10 ]; then
                        run_with_timeout "$ul_to" uclient-fetch -q $tls_u -T 10 --post-file="$up_file" -O /dev/null "${proto}://${cf_ul_base}" 2>/dev/null && echo "$bytes_per_stream" > "/tmp/wgopilot_sp_ul_$$_${i}.tmp"
                    else
                        uclient-fetch -q $tls_u -T 10 --post-file="$up_file" -O /dev/null "${proto}://${cf_ul_base}" 2>/dev/null && echo "$bytes_per_stream" > "/tmp/wgopilot_sp_ul_$$_${i}.tmp"
                    fi
                ) &
            fi
            _bench_record_pid "$!"
            i=$((i + 1))
        done
        wait
        : > "$BENCH_PID_FILE" 2>/dev/null
        t_end=$(get_uptime_ms | tr -dc '0-9')
        total_bytes=$(cat /tmp/wgopilot_sp_ul_$$_*.tmp 2>/dev/null | awk '{s += $1} END {print int(s)}' | tr -dc '0-9')
        total_bytes=${total_bytes:-0}
        rm -f /tmp/wgopilot_sp_ul_$$_*.tmp 2>/dev/null
        elapsed_ms=0
        if [ -n "$t_start" ] && [ -n "$t_end" ]; then
            elapsed_ms=$((t_end - t_start))
        fi
        if [ "${total_bytes:-0}" -gt 500000 ] && [ "${elapsed_ms:-0}" -gt 0 ]; then
            rm -f "$up_file" 2>/dev/null
            awk -v b="$total_bytes" -v ms="$elapsed_ms" 'BEGIN { printf "%.2f|%d", (b * 8 / 1000000) / (ms / 1000), ms }'
            return 0
        fi
    done
    rm -f "$up_file" 2>/dev/null
    echo "0.00|0"
    return 1
}

run_throughput_test() {
    while true; do
        clear_screen
        load_config
        INTERFACE="${INTERFACE:-$(detect_interface)}"
        hr
        echo "   🚀  LIVE VPN THROUGHPUT TEST 🚀        "
        hr

        PUB_IP=$(get_public_ip)
        HOST=$(uci -q get network.${INTERFACE}.endpoint_host)
        local cores=$(get_cpu_core_count 2>/dev/null || echo 2)
        local streams=$((cores * 2))
        [ "$streams" -lt 4 ] && streams=4
        [ "$streams" -gt 8 ] && streams=8

        echo "Interface  : ${INTERFACE}"
        echo "Endpoint   : ${HOST:-Unknown}"
        if is_tunnel_active; then
            echo "VPN Exit IP: ${PUB_IP:-Unavailable}"
        else
            echo "ISP/WAN IP : ${PUB_IP:-Unavailable}"
        fi
        echo "Mode       : ${streams}-Stream (${cores} CPU Cores)"
        hr
        echo ""

        # 1. DOWNLOAD SPEED TEST (Multi-Stream scaled to CPU cores)
        echo "⬇️  Testing DL (${streams}x20 MB Multi-Stream)..."
        DL_RES=$(measure_multistream_dl_mbps "$streams" 20000000)
        DL_SPEED=$(echo "$DL_RES" | cut -d'|' -f1)
        DL_TIME_MS=$(echo "$DL_RES" | cut -d'|' -f2)
        DL_FB=$(echo "$DL_RES" | cut -d'|' -f3)

        if [ -n "$DL_SPEED" ] && [ "$DL_SPEED" != "0.00" ]; then
            if [ "$DL_FB" = "1" ]; then
                echo "   • Download: ${DL_SPEED} Mbps (${DL_TIME_MS}ms) [Fallback CDN]"
            else
                echo "   • Download: ${DL_SPEED} Mbps (${DL_TIME_MS}ms)"
            fi
        else
            echo "   ❌ Download failed (unreachable)."
        fi

        echo ""

        # 2. UPLOAD SPEED TEST (Multi-Stream scaled to CPU cores & available RAM)
        local ul_streams="$streams" ul_mb=3
        local ul_mem_kb=$(get_bench_mem_avail_kb | tr -dc '0-9')
        if [ "${ul_mem_kb:-65536}" -lt 32768 ]; then
            [ "$ul_streams" -gt 2 ] && ul_streams=2
            ul_mb=1
        fi
        echo "⬆️  Testing UL (${ul_streams}x${ul_mb} MB Multi-Stream)..."
        UL_RES=$(measure_multistream_ul_mbps "$ul_streams" "$ul_mb")
        UL_SPEED=$(echo "$UL_RES" | cut -d'|' -f1)
        UL_TIME_MS=$(echo "$UL_RES" | cut -d'|' -f2)

        if [ -n "$UL_SPEED" ] && [ "$UL_SPEED" != "0.00" ]; then
            echo "   • Upload  : ${UL_SPEED} Mbps (${UL_TIME_MS}ms)"
        else
            echo "   ❌ Upload failed (POST limitation)."
        fi

        echo ""
        hr
        if is_interactive_tty; then
            next_actions "R|🔄 Re-run" "M|📏 MTU Probe" "O|🎯 Optimizer" "B|🏎️  Bottleneck"
            case "$NEXT_ACT" in
                r) continue ;;
                m) launch_tool settings-mtu-probe; return $? ;;
                o) launch_tool settings-workload; return $? ;;
                b) launch_tool diag-bottleneck; return $? ;;
                00) return 99 ;;
                *) return 0 ;;
            esac
        else
            return 0
        fi
    done
}

run_latency_benchmark() {
    while true; do
        clear_screen
        load_config
        INTERFACE="${INTERFACE:-$(detect_interface)}"
        hr
        echo "    ⚡  WGOPILOT LATENCY BENCHMARK ⚡     "
        hr
        echo "Testing latency across regional servers..."
        echo ""

        local active_host=$(get_active_session_var "ACTIVE_HOSTNAME")
        local curr_ep=$(uci -q get network.${INTERFACE}.endpoint_host)
        [ -z "$active_host" ] && active_host="$curr_ep"

        local endpoints=""
        local tmp_eps="/tmp/wgopilot_bench_eps_$$.tmp"
        : > "$tmp_eps"

        # 1. Currently active tunnel
        if [ -n "$active_host" ]; then
            endpoints="${active_host} "
            echo "${active_host}|Active VPN|⚡" >> "$tmp_eps"
        fi

        # 2. Warm Standby peer
        local sb_conf="${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}"
        if [ -f "$sb_conf" ]; then
            local sb_h=$(grep '^STANDBY_HOST=' "$sb_conf" 2>/dev/null | cut -d'=' -f2-)
            if [ -n "$sb_h" ] && [ "$sb_h" != "$active_host" ] && [ "$sb_h" != "$curr_ep" ]; then
                case " $endpoints " in
                    *" $sb_h "*) ;;
                    *)
                        endpoints="${endpoints}${sb_h} "
                        echo "${sb_h}|Standby Pool|🛡️" >> "$tmp_eps"
                        ;;
                esac
            fi
        fi

        # 3. Saved configs in wg_config for ACTIVE provider only
        local active_prov="${PROVIDER:-nordvpn}"
        local vpn_cfg_dir="${DIR_CONFIG:-${CONFIG_DIR:-/etc/wgopilot/wg_config}}"
        local prov_cfg_dir="${vpn_cfg_dir}/${active_prov}"
        if [ -d "$prov_cfg_dir" ]; then
            for c in "$prov_cfg_dir"/*/*/*.conf "$prov_cfg_dir"/*/*.conf "$prov_cfg_dir"/*.conf; do
                if [ -f "$c" ]; then
                    local raw_ep=$(grep -i '^Endpoint' "$c" 2>/dev/null | head -n1 | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r')
                    local s_ep=$(parse_endpoint_host "$raw_ep")
                    if [ -n "$s_ep" ] && [ "$s_ep" != "$active_host" ] && [ "$s_ep" != "$curr_ep" ]; then
                        case " $endpoints " in
                            *" $s_ep "*) ;;
                            *)
                                endpoints="${endpoints}${s_ep} "
                                echo "${s_ep}|Saved Config|📁" >> "$tmp_eps"
                                ;;
                        esac
                    fi
                    local e_count=$(echo "$endpoints" | wc -w)
                    [ "$e_count" -ge 5 ] && break
                fi
            done
        fi

        # 4. Provider recommendations if fewer than 5 endpoints gathered
        local e_count=$(echo "$endpoints" | wc -w)
        if [ "$e_count" -lt 5 ]; then
            local p_script=$(get_provider_script "$active_prov")
            [ ! -f "$p_script" ] && p_script=$(get_provider_script)
            if [ -f "$p_script" ]; then
                local rec=$("$p_script" get_recommended "" "" 4 2>/dev/null | grep '^HOSTNAME=' | cut -d'=' -f2-)
                for r in $rec; do
                    if [ -n "$r" ] && [ "$r" != "$active_host" ] && [ "$r" != "$curr_ep" ]; then
                        case " $endpoints " in
                            *" $r "*) ;;
                            *)
                                endpoints="${endpoints}${r} "
                                echo "${r}|Live API|🌐" >> "$tmp_eps"
                                ;;
                        esac
                    fi
                    local e_count=$(echo "$endpoints" | wc -w)
                    [ "$e_count" -ge 5 ] && break
                done
            fi
        fi

        # 5. Fallback if still empty (scoped to active provider)
        if [ ! -s "$tmp_eps" ]; then
            local _probe_hosts _ph
            _probe_hosts=$(provider_cap "$active_prov" get_probe_host "")
            for _ph in $(printf '%s' "$_probe_hosts" | tr '|,' '  '); do
                [ -n "$_ph" ] && echo "${_ph}|Live API|🌐" >> "$tmp_eps"
            done
        fi

        hd
        printf "%-24s %16s\n" "Server Endpoint" "Avg Ping"
        hd

        BEST_ENDPOINT=""
        BEST_PING=9999

        local p_idx=0
        rm -f /tmp/wgopilot_sp_ping_$$_*.tmp 2>/dev/null
        : > "$BENCH_PID_FILE" 2>/dev/null
        while IFS='|' read -r EP SRC ICON; do
            [ -z "$EP" ] && continue
            p_idx=$((p_idx + 1))
            (
                local p_res=$(ping -c 3 -W 2 "$EP" 2>/dev/null | awk -F'/' '/rtt|round-trip/ {print $5}')
                printf '%s|%s|%s|%s\n' "$EP" "$SRC" "$ICON" "$p_res" > "/tmp/wgopilot_sp_ping_$$_${p_idx}.tmp"
            ) &
            _bench_record_pid "$!"
        done < "$tmp_eps"
        wait
        : > "$BENCH_PID_FILE" 2>/dev/null

        local k=1
        while [ "$k" -le "$p_idx" ]; do
            if [ -f "/tmp/wgopilot_sp_ping_$$_${k}.tmp" ]; then
                IFS='|' read -r EP SRC ICON PING_RES < "/tmp/wgopilot_sp_ping_$$_${k}.tmp"
                local badge="[${SRC}]"
                echo "${ICON} ${EP}"
                if [ -n "$PING_RES" ]; then
                    printf "   %-16s %15s ms\n" "$badge" "$PING_RES"
                    local PING_INT=$(echo "$PING_RES" | cut -d'.' -f1)
                    if [ "$PING_INT" -lt "$BEST_PING" ] 2>/dev/null; then
                        BEST_PING=$PING_INT
                        BEST_ENDPOINT=$EP
                    fi
                else
                    printf "   %-16s %18s\n" "$badge" "Timeout"
                fi
                echo ""
            fi
            k=$((k + 1))
        done
        rm -f "$tmp_eps" /tmp/wgopilot_sp_ping_$$_*.tmp 2>/dev/null

        hr
        if [ -n "$BEST_ENDPOINT" ]; then
            echo "🏆 Fastest: ${BEST_PING} ms"
            echo "   ${BEST_ENDPOINT}"
        fi
        hr
        if is_interactive_tty; then
            local best_target="${BEST_ENDPOINT:-}"
            if [ -z "$best_target" ] && [ -n "${RESULTS_FILE:-}" ] && [ -f "$RESULTS_FILE" ]; then
                best_target=$(head -n1 "$RESULTS_FILE" 2>/dev/null | cut -d'|' -f1)
            fi
            next_actions "R|🔄 Re-run" "C|⚡ Connect to fastest" "M|📏 MTU Probe" "O|🎯 Optimizer"
            case "$NEXT_ACT" in
                r) continue ;;
                c)
                    if [ -z "$best_target" ]; then
                        /usr/bin/wgopilot connect
                        return $?
                    fi
                    if printf '%s' "$best_target" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$|^[0-9a-fA-F:]+:[0-9a-fA-F:]*$'; then
                        local _bt_cfg_dir="${DIR_CONFIG:-${CONFIG_DIR:-/etc/wgopilot/wg_config}}"
                        local _bt_match="" _bt_act_h=""
                        if [ -d "$_bt_cfg_dir" ]; then
                            _bt_match=$(find "$_bt_cfg_dir" -type f -name "*.conf" ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null | sort | while IFS= read -r _bt_cf; do
                                _bt_raw=$(grep -i '^[[:space:]]*Endpoint[[:space:]]*=' "$_bt_cf" 2>/dev/null | head -n1 | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r')
                                _bt_host=$(parse_endpoint_host "$_bt_raw")
                                if [ "$_bt_host" = "$best_target" ]; then
                                    printf '%s\n' "$_bt_cf"
                                    break
                                fi
                            done)
                        fi
                        _bt_act_h=$(get_active_session_var "ACTIVE_HOSTNAME")
                        if [ -n "$_bt_match" ]; then
                            best_target=$(basename "$_bt_match")
                        elif [ "$best_target" = "$curr_ep" ] && [ -n "$_bt_act_h" ] && ! printf '%s' "$_bt_act_h" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$|^[0-9a-fA-F:]+:[0-9a-fA-F:]*$'; then
                            best_target="$_bt_act_h"
                        else
                            echo ""
                            echo "ℹ️  Fastest IP (${best_target}) has no"
                            echo "    matching .conf profile to connect."
                            echo "    Save a .conf or pick a city/server."
                            pause "Press Enter to return..."
                            return 0
                        fi
                    fi
                    /usr/bin/wgopilot "$best_target"
                    return $?
                    ;;
                m) launch_tool settings-mtu-probe; return $? ;;
                o) launch_tool settings-workload; return $? ;;
                00) return 99 ;;
                *) return 0 ;;
            esac
        else
            return 0
        fi
    done
}

show_bench_menu() {
    local speedo_helper="${INSTALL_DIR}/helpers/speedometer.sh"
    while true; do
        clear_screen
        hr
        echo "   🚀  SPEED BENCHMARK & PERFORMANCE 🚀   "
        hr
        echo "  1) 🚀 Live Speed Test (DL/UL Mbps)"
        echo "  2) ⚡ Latency Benchmark (Ping)"
        echo "  3) 📊 Bandwidth Speedometer"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, J, 00, ?]: "
        read_choice B_CHOICE || return 0

        case "$B_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "benchmark"
                ;;
            1)
                run_throughput_test
                [ $? -eq 99 ] && return 99
                ;;
            2)
                run_latency_benchmark
                [ $? -eq 99 ] && return 99
                ;;
            3)
                run_helper "$speedo_helper" "Real-Time Bandwidth Speedometer"
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu speed "Speed Benchmark"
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

run_speedtest_json() {
    local _j_start _j_deadline _j_rem _dl_budget _ul_budget
    _j_start=$(date +%s 2>/dev/null || echo 0)
    _j_deadline=$((_j_start + 32))
    load_config 2>/dev/null
    local iface="${INTERFACE:-$(detect_interface 2>/dev/null)}"
    [ -z "$iface" ] && iface="wgopilot"
    local host=""
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
        host=$(get_active_session_var "ACTIVE_IP" "$(get_active_session_var "ACTIVE_HOSTNAME" "OpenVPN")")
        [ -z "$host" ] && host="OpenVPN"
    else
        host=$(uci -q get network.${iface}.endpoint_host)
        [ -z "$host" ] && host=$(uci -q get network.@wireguard_${iface}[0].endpoint_host)
    fi
    local pub_ip=$(get_public_ip 2>/dev/null)

    # 1. Ping & Jitter to probe target (supports both iputils rtt min/avg/max/mdev and BusyBox round-trip min/avg/max)
    local ping_out=$(ping -c 4 -W 1 "${PING_PROBE_TARGET:-1.1.1.1}" 2>/dev/null | grep -E "round-trip|rtt" | head -n1)
    local stats_part=$(echo "$ping_out" | awk -F'=' '{print $2}' | awk '{print $1}')
    local rtt_min=$(echo "$stats_part" | cut -d'/' -f1)
    local rtt_avg=$(echo "$stats_part" | cut -d'/' -f2)
    local rtt_max=$(echo "$stats_part" | cut -d'/' -f3)
    local rtt_jitter=$(echo "$stats_part" | cut -d'/' -f4)
    if [ -z "$rtt_jitter" ] && [ -n "$rtt_min" ] && [ -n "$rtt_max" ]; then
        rtt_jitter=$(awk -v mn="$rtt_min" -v mx="$rtt_max" 'BEGIN { d = (mx - mn) / 2.0; if (d < 0) d = 0; printf "%.2f", d }' 2>/dev/null)
    fi
    [ -z "$rtt_avg" ] && rtt_avg="0.0"
    [ -z "$rtt_jitter" ] && rtt_jitter="0.0"

    local cores=$(get_cpu_core_count 2>/dev/null || echo 2)
    local streams=$((cores * 2))
    [ "$streams" -lt 4 ] && streams=4
    [ "$streams" -gt 8 ] && streams=8

    # 2. Multi-Stream Download Speed Test (bounded so total --json runtime stays <= ~35s)
    _j_rem=$(( _j_deadline - $(date +%s 2>/dev/null || echo 0) ))
    _dl_budget=14
    if [ "$_j_start" -gt 0 ] && [ $((_j_rem - 10)) -lt "$_dl_budget" ]; then
        _dl_budget=$((_j_rem - 10))
    fi
    local dl_mbps="0.00" fallback_used=false
    if [ "$_dl_budget" -ge 3 ]; then
        local dl_res=$(measure_multistream_dl_mbps "$streams" 20000000 "$_dl_budget")
        dl_mbps=$(echo "$dl_res" | cut -d'|' -f1)
        local dl_fb=$(echo "$dl_res" | cut -d'|' -f3)
        [ "$dl_fb" = "1" ] && fallback_used=true
        [ -z "$dl_mbps" ] && dl_mbps="0.00"
    fi

    # 3. Multi-Stream Upload Speed Test (bounded by remaining runtime budget)
    _j_rem=$(( _j_deadline - $(date +%s 2>/dev/null || echo 0) ))
    _ul_budget=12
    [ "$_j_start" -gt 0 ] && [ "$_j_rem" -lt "$_ul_budget" ] && _ul_budget="$_j_rem"
    local ul_mbps="0.00"
    if [ "$_ul_budget" -ge 3 ]; then
        local ul_res=$(measure_multistream_ul_mbps "$streams" 3 "$_ul_budget")
        ul_mbps=$(echo "$ul_res" | cut -d'|' -f1)
        [ -z "$ul_mbps" ] && ul_mbps="0.00"
    fi

    printf '{"status":"ok","ping":%s,"jitter":%s,"download":%s,"upload":%s,"endpoint":"%s","pub_ip":"%s","interface":"%s","streams":%s,"cpu_cores":%s,"mode":"router","fallback_used":%s}\n' \
        "$rtt_avg" \
        "$rtt_jitter" \
        "${dl_mbps:-0.00}" \
        "${ul_mbps:-0.00}" \
        "$(jesc "${host:-WAN}")" \
        "$(jesc "${pub_ip:-Unavailable}")" \
        "$(jesc "$iface")" \
        "$streams" \
        "$cores" \
        "$fallback_used"
}

run_latency_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local is_ovpn=0
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
        is_ovpn=1
    fi
    local seen_hosts=" "
    local first=1

    printf '{"status":"ok","results":['

    local p_idx=0
    rm -f /tmp/wgopilot_sp_ljson_$$_*.tmp 2>/dev/null
    : > "$BENCH_PID_FILE" 2>/dev/null

    emit_target_ping() {
        local t_name="$1"
        local t_type="$2"
        local t_host="$3"
        [ -z "$t_host" ] && return 0
        case "$seen_hosts" in
            *" ${t_host} "*) return 0 ;;
        esac
        seen_hosts="${seen_hosts}${t_host} "
        p_idx=$((p_idx + 1))
        local my_idx="$p_idx"
        (
            # Probe via Direct WAN mark 256 if available so endpoint RTT is true underlay latency
            local p_out=$(ping -m 256 -c 2 -W 1 "$t_host" 2>/dev/null)
            [ -z "$p_out" ] && p_out=$(ping -c 2 -W 1 "$t_host" 2>/dev/null)
            local ms=$(printf '%s\n' "$p_out" | awk -F'/' '/rtt|round-trip/ {print $5}' | head -n1)
            [ -z "$ms" ] && ms=$(printf '%s\n' "$p_out" | sed -n 's/.*time=\([0-9.]*\).*/\1/p' | head -n1)

            local reach="false"
            local lat_ms="0"
            if [ -n "$ms" ]; then
                reach="true"
                lat_ms=$(printf '%s' "$ms" | awk '{printf "%.1f", $1 + 0}' 2>/dev/null)
                [ -z "$lat_ms" ] && lat_ms="1.0"
            fi

            printf '{"name":"%s","role":"%s","type":"%s","endpoint":"%s","host":"%s","reachable":%s,"latency_ms":%s}' \
                "$(jesc "$t_name")" "$(jesc "$t_type")" "$(jesc "$t_type")" "$(jesc "$t_host")" "$(jesc "$t_host")" "$reach" "$lat_ms" > "/tmp/wgopilot_sp_ljson_$$_${my_idx}.tmp"
        ) &
        _bench_record_pid "$!"
    }

    # 1. Active VPN Endpoint
    local active_ep=""
    if [ "$is_ovpn" -eq 1 ]; then
        active_ep=$(get_active_session_var "ACTIVE_IP" "$(get_active_session_var "ACTIVE_HOSTNAME" "")")
        [ -z "$active_ep" ] && active_ep=$(get_active_session_var "ACTIVE_HOSTNAME" "")
    else
        active_ep=$(uci -q get network.${iface}.endpoint_host)
        [ -z "$active_ep" ] && active_ep=$(uci -q get network.@wireguard_${iface}[0].endpoint_host)
    fi
    if [ -n "$active_ep" ]; then
        local act_name=$(get_active_session_var "ACTIVE_HOSTNAME")
        [ -z "$act_name" ] && act_name=$(get_active_session_var "ACTIVE_PROFILE")
        [ -z "$act_name" ] && act_name="$active_ep"
        emit_target_ping "$act_name" "🟢 Active VPN" "$active_ep"
    fi

    # 2. Armed Warm Standby
    local sb_conf="${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}"
    local sb_ip="" sb_host="" sb_target="" sb_name=""
    if [ -f "$sb_conf" ]; then
        sb_ip=$(get_config_value "STANDBY_IP" "" "$sb_conf")
        sb_host=$(get_config_value "STANDBY_HOST" "" "$sb_conf")
        sb_target="${sb_ip:-$sb_host}"
        sb_name="${sb_host:-$sb_ip}"
    fi
    if [ -z "$sb_target" ]; then
        local sb_cf=$(get_config_value "STANDBY_CONF_FILE" "")
        if [ -z "$sb_cf" ] || [ ! -f "$sb_cf" ]; then
            sb_cf=$(find "${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}" -maxdepth 1 -type f -name '*.conf' 2>/dev/null | sort | head -n1)
        fi
        if [ -n "$sb_cf" ] && [ -f "$sb_cf" ]; then
            sb_target=$(parse_endpoint_host "$(parse_conf_value "$sb_cf" "Endpoint")")
            sb_name=$(basename "$sb_cf" .conf)
        fi
    fi
    if [ -n "$sb_target" ]; then
        emit_target_ping "${sb_name:-Warm Standby}" "⚡ Warm Standby" "$sb_target"
    fi

    # 3. Up to 5 .conf files from wg_config/${active_prov} (plus custom/outbound_vpn when active_prov = custom)
    local cfg_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}"
    local active_prov
    active_prov=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    [ -z "$active_prov" ] && active_prov="nordvpn"
    local prov_scan_dir="${cfg_dir}/${active_prov}"
    if [ -d "$prov_scan_dir" ] || { [ "$active_prov" = "custom" ] && [ -d "${cfg_dir}/custom/outbound_vpn" ]; }; then
        local cfg_cnt=0 cf c_host c_name _bm_find_out=""
        if [ "$active_prov" = "custom" ]; then
            _bm_find_out=$({
                [ -d "${cfg_dir}/custom/outbound_vpn" ] && find "${cfg_dir}/custom/outbound_vpn" -type f -name '*.conf' 2>/dev/null
                [ -d "$prov_scan_dir" ] && find "$prov_scan_dir" -type f -name '*.conf' ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null
            } | sort -u)
        else
            _bm_find_out=$(find "$prov_scan_dir" -type f -name '*.conf' ! -path "*/inbound_server/*" ! -path "*/standby/*" 2>/dev/null | sort)
        fi
        while IFS= read -r cf; do
            [ -f "$cf" ] || continue
            c_host=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
            [ -z "$c_host" ] && continue
            case "$seen_hosts" in
                *" ${c_host} "*) continue ;;
            esac
            c_name=$(basename "$cf" .conf)
            emit_target_ping "${c_name}.conf" "📁 Saved .conf" "$c_host"
            cfg_cnt=$((cfg_cnt + 1))
            [ "$cfg_cnt" -ge 5 ] && break
        done <<EOF
$_bm_find_out
EOF
    fi

    # 4. Regional / Recommended Provider Gateways (if automated provider)
    if is_provider_automated "${PROVIDER:-nordvpn}"; then
        local _bm_added=0
        local _bm_prov="${PROVIDER:-nordvpn}"
        if provider_supports_pools "$_bm_prov" && command -v get_top_regional_city_pools >/dev/null 2>&1; then
            local _act_c=$(get_active_session_var "ACTIVE_CITY" "$(get_config_value "LAST_TARGET_${_bm_prov}" "")")
            local _reg_pools=$(get_top_regional_city_pools "$_act_c" "$_bm_prov" 2>/dev/null | head -n 3)
            local _rp_line=""
            for _rp_line in $_reg_pools; do
                local _rp_city=$(echo "$_rp_line" | cut -d'|' -f1)
                local _rp_cc=$(echo "$_rp_line" | cut -d'|' -f2 | tr 'A-Z' 'a-z')
                if [ -n "$_rp_city" ] && [ -n "$_rp_cc" ] && [ "$_bm_prov" = "nordvpn" ]; then
                    local _rp_dom="${_rp_city}.${_rp_cc}.wg.nordhold.net"
                    emit_target_ping "$_rp_dom" "🌐 Regional Pool ($(title_case "$_rp_city"))" "$_rp_dom"
                    _bm_added=$((_bm_added + 1))
                fi
            done
        fi
        if [ "$_bm_added" -lt 2 ]; then
            local _bm_ps=$(get_provider_script "$_bm_prov" 2>/dev/null)
            if [ -f "$_bm_ps" ]; then
                local _rec_hosts=$(sh "$_bm_ps" get_recommended "" "" 3 2>/dev/null | grep '^HOSTNAME=' | cut -d'=' -f2-)
                local _rh=""
                for _rh in $_rec_hosts; do
                    [ -z "$_rh" ] && continue
                    emit_target_ping "$_rh" "🌐 Recommended Gate" "$_rh"
                    _bm_added=$((_bm_added + 1))
                    [ "$_bm_added" -ge 3 ] && break
                done
            fi
        fi
        if [ "$_bm_added" -eq 0 ]; then
            local _bm_probes _bp
            _bm_probes=$(provider_cap "$_bm_prov" get_probe_host "")
            for _bp in $(printf '%s' "$_bm_probes" | tr '|,' '  '); do
                [ -n "$_bp" ] && emit_target_ping "$_bp" "🌐 Regional Gate" "$_bp"
            done
        fi
    fi

    wait
    : > "$BENCH_PID_FILE" 2>/dev/null
    local k=1
    while [ "$k" -le "$p_idx" ]; do
        if [ -s "/tmp/wgopilot_sp_ljson_$$_${k}.tmp" ]; then
            [ $first -eq 0 ] && printf ','
            first=0
            cat "/tmp/wgopilot_sp_ljson_$$_${k}.tmp"
        fi
        k=$((k + 1))
    done
    rm -f /tmp/wgopilot_sp_ljson_$$_*.tmp 2>/dev/null

    printf ']}\n'
}

case "$1" in
    --latency-json)
        run_latency_json
        exit 0
        ;;
    --json)
        run_speedtest_json
        exit 0
        ;;
    --throughput|-tp)
        run_throughput_test
        exit $?
        ;;
    --latency|-l)
        run_latency_benchmark
        exit $?
        ;;
    *)
        show_bench_menu
        exit $?
        ;;
esac
