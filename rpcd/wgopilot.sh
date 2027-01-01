#!/bin/sh
# ==============================================================================
# WGOPilot™ Legacy POSIX Shell RPC Backend (/usr/libexec/rpcd/wgopilot)
# Full 185-method JSON-RPC 2.0 parity bridge for OpenWrt® 21.02 / GL.iNet® 4.x
# routers without ucode.so. Delegates Web Cockpit ubus calls to WGOPilot CLI
# and helper scripts with zero secret exposure on process command lines.
# ==============================================================================

# If ucode rpcd module, binary, and script are present (OpenWrt 23.05+), defer to ucode backend
# unless WGOPILOT_FORCE_SHELL_RPCD=1 is set during multi-release emulator QA.
if [ "${WGOPILOT_FORCE_SHELL_RPCD:-0}" != "1" ] && command -v ucode >/dev/null 2>&1 && [ -f /usr/lib/rpcd/ucode.so ] && [ -f /usr/share/rpcd/ucode/wgopilot ]; then
    exit 0
fi

WGOPILOT_DIR="${WGOPILOT_DIR:-/usr/share/wgopilot}"
[ ! -d "$WGOPILOT_DIR/helpers" ] && [ -d "/etc/wgopilot/helpers" ] && WGOPILOT_DIR="/etc/wgopilot"
WGOPILOT_BIN="${WGOPILOT_DIR}/wgopilot"
[ ! -x "$WGOPILOT_BIN" ] && [ -x "/etc/wgopilot/wgopilot" ] && WGOPILOT_BIN="/etc/wgopilot/wgopilot"
[ ! -x "$WGOPILOT_BIN" ] && [ -x "/usr/bin/wgopilot" ] && WGOPILOT_BIN="/usr/bin/wgopilot"
HELPERS_DIR="${WGOPILOT_DIR}/helpers"

export WGOPILOT_NO_TUI=1
if [ -f "${HELPERS_DIR}/common.sh" ]; then
    # shellcheck disable=SC1090,SC1091
    . "${HELPERS_DIR}/common.sh"
fi

if ! command -v jesc >/dev/null 2>&1; then
    jesc() {
        printf '%s' "$1" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
    }
fi

_rpc_jesc_ml() {
    printf '%s' "$1" | awk '
        BEGIN {
            first = 1
            for (i = 1; i <= 31; i++) {
                if (i != 9 && i != 10 && i != 13) ctrl[i] = sprintf("%c", i)
            }
        }
        {
            s = $0
            gsub(/\r/, "", s)
            gsub(/\\/, "\\\\", s)
            gsub(/"/, "\\\"", s)
            gsub(/\t/, "\\t", s)
            for (i in ctrl) {
                c = ctrl[i]
                pos = index(s, c)
                if (pos > 0) {
                    rep = (i == 8) ? "\\b" : ((i == 12) ? "\\f" : sprintf("\\u%04x", i))
                    out = ""
                    while (pos > 0) {
                        out = out substr(s, 1, pos - 1) rep
                        s = substr(s, pos + 1)
                        pos = index(s, c)
                    }
                    s = out s
                }
            }
            if (!first) printf "\\n"
            printf "%s", s
            first = 0
        }
    '
}

_rpc_jval() {
    printf '%s' "$input" | jsonfilter -e "@.${1}" 2>/dev/null
}

_rpc_jhas() {
    printf '%s' "$input" | jsonfilter -e "@.${1}" >/dev/null 2>&1
}

_rpc_jbool01() {
    _rb_v=$(_rpc_jval "$1" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
    case "$_rb_v" in
        1|true|on|yes) printf '1' ;;
        *) printf '0' ;;
    esac
}

_rpc_is_locked() {
    _lk_pid=""
    if [ -f "/tmp/wgopilot.lock.d/pid" ]; then
        _lk_pid=$(tr -dc '0-9' < "/tmp/wgopilot.lock.d/pid" 2>/dev/null)
    elif [ -f "/tmp/wgopilot.lock" ]; then
        _lk_pid=$(tr -dc '0-9' < "/tmp/wgopilot.lock" 2>/dev/null)
    fi
    if [ -n "$_lk_pid" ]; then
        if [ -d "/proc/${_lk_pid}" ]; then
            return 0
        fi
        rm -rf /tmp/wgopilot.lock.d /tmp/wgopilot.lock 2>/dev/null
        return 1
    fi
    if [ -f "/tmp/wgopilot.lock.d/rpcd_prelock" ]; then
        _pre_now=$(date +%s 2>/dev/null || echo 0)
        _pre_mt=$(wgp_file_mtime "/tmp/wgopilot.lock.d/rpcd_prelock" 0)
        if [ $((_pre_now - _pre_mt)) -lt 5 ] 2>/dev/null; then
            return 0
        fi
    fi
    return 1
}

_rpc_reserve_lock() {
    mkdir -p /tmp/wgopilot.lock.d 2>/dev/null
    date +%s > /tmp/wgopilot.lock.d/rpcd_prelock 2>/dev/null
}

_rpc_busy_json() {
    printf '{"status":"busy","retry_after":2,"message":"Another operation is in progress"}\n'
}

_RPC_TMP_FILES=""
_rpc_reg_tmp() {
    case " $_RPC_TMP_FILES " in
        *" $1 "*) ;;
        *) _RPC_TMP_FILES="${_RPC_TMP_FILES:+$_RPC_TMP_FILES }$1" ;;
    esac
}
_rpc_cleanup_tmps() {
    for _rtp in $_RPC_TMP_FILES; do
        [ -n "$_rtp" ] && rm -f "$_rtp" 2>/dev/null
    done
}
_rpc_invalidate_caches() {
    rm -f /tmp/wgopilot_drift.json /tmp/wgopilot_settings.cache /tmp/wgopilot_status.cache /tmp/wgopilot_geo.cache 2>/dev/null
}
_rpc_bg_run() {
    _rbg_lbl="$1"
    _rbg_pre="$2"
    shift 2
    [ "$_rbg_pre" != "nocache" ] && _rpc_invalidate_caches
    (
        export WGOPILOT_NO_TUI=1
        if ! "$@" >/dev/null 2>&1; then
            logger -t wgopilot -p user.err "${_rbg_lbl} background task failed" 2>/dev/null || true
        fi
        [ "$_rbg_pre" != "nocache" ] && _rpc_invalidate_caches
        if [ "$_rbg_pre" = "1" ]; then
            rm -f /tmp/wgopilot.lock.d/rpcd_prelock 2>/dev/null
            if [ ! -f /tmp/wgopilot.lock.d/pid ]; then
                rm -f /tmp/wgopilot.lock.d/reason 2>/dev/null
                rmdir /tmp/wgopilot.lock.d 2>/dev/null
            fi
        fi
    ) </dev/null >/dev/null 2>&1 &
}
_rpc_notify_mtime() {
    wgp_file_mtime "/etc/wgopilot_notify.conf" 0
}
_rpc_presets_mtime() {
    _pm_t=$(wgp_file_mtime "/etc/wgopilot/bypass_tree.json" 0)
    _pm_p=$(wgp_file_mtime "${PATH_BYPASS_PRESETS:-/etc/wgopilot/bypass_presets.conf}" 0)
    if [ "${_pm_t:-0}" -gt "${_pm_p:-0}" ] 2>/dev/null; then
        printf '%s' "$_pm_t"
    else
        printf '%s' "${_pm_p:-0}"
    fi
}
_rpc_check_conflict() {
    _cc_base="${1:-0}"
    _cc_cur="${2:-0}"
    case "$_cc_base" in ''|*[!0-9]*) _cc_base=0 ;; esac
    case "$_cc_cur" in ''|*[!0-9]*) _cc_cur=0 ;; esac
    if [ "$_cc_base" -gt 0 ] 2>/dev/null && [ "$_cc_cur" -ne "$_cc_base" ] 2>/dev/null; then
        printf '{"status":"conflict","current_mtime":%s,"message":"Another session modified this item while you were editing. Reload latest values or click Save Again to overwrite."}\n' "$_cc_cur"
        return 0
    fi
    return 1
}
_rpc_free_tmp_ram_kb() {
    if command -v get_free_tmp_ram_kb >/dev/null 2>&1; then
        get_free_tmp_ram_kb
        return
    fi
    _mk=$(awk '/^MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    [ -z "$_mk" ] && _mk=$(awk '/^(MemFree|Buffers|Cached):/ {s+=$2} END {print s+0}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    _tk=$(df -k /tmp 2>/dev/null | awk 'NR==2 {print $4}' | tr -dc '0-9')
    if [ "${_mk:-0}" -gt 0 ] && [ "${_tk:-0}" -gt 0 ]; then
        [ "$_mk" -lt "$_tk" ] && printf '%s' "$_mk" || printf '%s' "$_tk"
    elif [ "${_tk:-0}" -gt 0 ]; then
        printf '%s' "$_tk"
    elif [ "${_mk:-0}" -gt 0 ]; then
        printf '%s' "$_mk"
    else
        printf '16384'
    fi
}
_rpc_ensure_notes_init() {
    [ ! -d "/etc/wgopilot_notes" ] && mkdir -p /etc/wgopilot_notes 2>/dev/null && chmod 700 /etc/wgopilot_notes 2>/dev/null
    if [ ! -f "/etc/wgopilot_notes/.initialized" ]; then
        _eni_u=$(umask)
        umask 077
        printf '1\n' > "/etc/wgopilot_notes/.initialized.tmp.$$" 2>/dev/null && chmod 600 "/etc/wgopilot_notes/.initialized.tmp.$$" 2>/dev/null && mv -f "/etc/wgopilot_notes/.initialized.tmp.$$" /etc/wgopilot_notes/.initialized 2>/dev/null || rm -f "/etc/wgopilot_notes/.initialized.tmp.$$" 2>/dev/null
        for _seed in general devices port_forward isp_quirks cockpit-status split-tunnel-domains diagnostics-stream; do
            if [ "$_seed" != "${1:-}" ] && [ "$_seed" != "${2:-}" ] && [ ! -f "/etc/wgopilot_notes/${_seed}.txt" ]; then
                : > "/etc/wgopilot_notes/${_seed}.txt.tmp.$$" 2>/dev/null && chmod 600 "/etc/wgopilot_notes/${_seed}.txt.tmp.$$" 2>/dev/null && mv -f "/etc/wgopilot_notes/${_seed}.txt.tmp.$$" "/etc/wgopilot_notes/${_seed}.txt" 2>/dev/null || rm -f "/etc/wgopilot_notes/${_seed}.txt.tmp.$$" 2>/dev/null
            fi
        done
        umask "$_eni_u"
    fi
}

_rpc_exec_json() {
    _rj_fb="$1"
    shift
    _rj_out=$("$@" 2>/dev/null)
    if [ -n "$_rj_out" ]; then
        _rj_clean=$(printf '%s\n' "$_rj_out" | awk '
            found { print; next }
            {
                i1 = index($0, "{")
                i2 = index($0, "[")
                idx = (i1 > 0 && i2 > 0) ? (i1 < i2 ? i1 : i2) : (i1 > 0 ? i1 : i2)
                if (idx > 0) {
                    found = 1
                    print substr($0, idx)
                }
            }
        ')
        if [ -n "$_rj_clean" ]; then
            printf '%s\n' "$_rj_clean"
            return 0
        fi
    fi
    case "$_rj_fb" in
        \{*|\[*) printf '%s\n' "$_rj_fb" ;;
        *) printf '{"status":"error","message":"%s"}\n' "$(jesc "$_rj_fb")" ;;
    esac
}

_rpc_async_job_running() {
    _ajr_id="$1"
    [ -z "$_ajr_id" ] && return 1
    _ajr_jf="/tmp/wgopilot_job_${_ajr_id}.json"
    [ -s "$_ajr_jf" ] || return 1
    grep -q '"state"[[:space:]]*:[[:space:]]*"running"' "$_ajr_jf" 2>/dev/null || return 1
    _ajr_pf="/tmp/wgopilot_job_${_ajr_id}.pid"
    if [ -s "$_ajr_pf" ]; then
        _ajr_pid=$(tr -cd '0-9' < "$_ajr_pf" 2>/dev/null)
        if [ -n "$_ajr_pid" ] && { kill -0 "$_ajr_pid" 2>/dev/null || [ -d "/proc/$_ajr_pid" ]; }; then
            return 0
        fi
    fi
    return 1
}

_rpc_prune_async_jobs() {
    _paj_now=$(date +%s 2>/dev/null || echo 0)
    for _paj_f in /tmp/wgopilot_job_*.json /tmp/wgopilot_job_*.tmp* /tmp/wgopilot_job_*.out* /tmp/wgopilot_job_*.pid; do
        [ -e "$_paj_f" ] || continue
        _paj_base="${_paj_f#/tmp/wgopilot_job_}"
        _paj_jid="${_paj_base%%.*}"
        if _rpc_async_job_running "$_paj_jid"; then
            continue
        fi
        _paj_mt=$(wgp_file_mtime "$_paj_f" 0)
        if [ $((_paj_now - _paj_mt)) -gt 300 ] 2>/dev/null; then
            rm -f "$_paj_f" 2>/dev/null
        fi
    done
}

_rpc_launch_async_job() {
    _aj_pfx=$(printf '%s' "${1:-job}" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$_aj_pfx" ] && _aj_pfx="job"
    _aj_fb="$2"
    shift 2
    _rpc_prune_async_jobs
    _aj_now=$(date +%s 2>/dev/null || echo 0)
    _aj_rand=""
    if [ -r /dev/urandom ] && command -v sha256sum >/dev/null 2>&1; then
        _aj_rand=$(head -c 12 /dev/urandom 2>/dev/null | sha256sum 2>/dev/null | cut -c1-16)
    elif [ -r /dev/urandom ] && command -v md5sum >/dev/null 2>&1; then
        _aj_rand=$(head -c 12 /dev/urandom 2>/dev/null | md5sum 2>/dev/null | cut -c1-16)
    fi
    if [ -z "$_aj_rand" ]; then
        printf '{"status":"error","state":"error","message":"CSPRNG unavailable (/dev/urandom read failed)."}\n'
        return 1
    fi
    _aj_id="${_aj_pfx}_${_aj_now}_$$_${_aj_rand}"
    _aj_jf="/tmp/wgopilot_job_${_aj_id}.json"
    _aj_out="/tmp/wgopilot_job_${_aj_id}.out"
    _aj_tmp="/tmp/wgopilot_job_${_aj_id}.json.tmp"
    _aj_pid_file="/tmp/wgopilot_job_${_aj_id}.pid"
    (
        _aj_u=$(umask)
        umask 077
        printf '{"status":"running","state":"running","job_id":"%s","started_at":%s}\n' "$(jesc "$_aj_id")" "$_aj_now" > "$_aj_tmp"
        chmod 600 "$_aj_tmp" 2>/dev/null || true
        mv -f "$_aj_tmp" "$_aj_jf"
        umask "$_aj_u"
    ) || {
        printf '{"status":"error","state":"error","message":"Failed to create async job state file."}\n'
        return 1
    }
    _rpc_invalidate_caches
    (
        umask 077
        export WGOPILOT_NO_TUI=1
        "$@" > "$_aj_out" 2>/dev/null
        _aj_rc=$?
        _aj_fin=$(date +%s 2>/dev/null || echo 0)
        _aj_state="done"
        _aj_st="ok"
        [ "$_aj_rc" -ne 0 ] && { _aj_state="error"; _aj_st="error"; }
        _aj_raw=$(cat "$_aj_out" 2>/dev/null)
        _aj_clean=$(printf '%s\n' "$_aj_raw" | awk '
            found { print; next }
            {
                i1 = index($0, "{")
                if (i1 > 0) { found = 1; print substr($0, i1) }
            }
        ')
        case "$_aj_clean" in
            \{*\})
                case "$_aj_clean" in
                    *'"status":"error"'*|*'"status": "error"'*) _aj_state="error" ;;
                esac
                _aj_body="${_aj_clean%\}}"
                printf '%s,"job_id":"%s","state":"%s","exit_code":%d,"finished_at":%s}\n' \
                    "$_aj_body" "$(jesc "$_aj_id")" "$_aj_state" "$_aj_rc" "$_aj_fin" > "$_aj_tmp"
                ;;
            *)
                _aj_msg="$_aj_raw"
                [ -z "$_aj_msg" ] && _aj_msg="$_aj_fb"
                printf '{"status":"%s","state":"%s","job_id":"%s","exit_code":%d,"finished_at":%s,"message":"%s"}\n' \
                    "$_aj_st" "$_aj_state" "$(jesc "$_aj_id")" "$_aj_rc" "$_aj_fin" "$(jesc "$_aj_msg")" > "$_aj_tmp"
                ;;
        esac
        chmod 600 "$_aj_tmp" 2>/dev/null || true
        mv -f "$_aj_tmp" "$_aj_jf" 2>/dev/null || rm -f "$_aj_tmp" 2>/dev/null
        rm -f "$_aj_out" "$_aj_pid_file" 2>/dev/null
        _rpc_invalidate_caches
    ) </dev/null >/dev/null 2>&1 &
    _aj_bg_pid=$!
    if [ -n "$_aj_bg_pid" ] && kill -0 "$_aj_bg_pid" 2>/dev/null; then
        _aj_pu=$(umask)
        umask 077
        printf '%s\n' "$_aj_bg_pid" > "$_aj_pid_file" 2>/dev/null || true
        umask "$_aj_pu"
    fi
    printf '{"status":"started","state":"running","job_id":"%s"}\n' "$(jesc "$_aj_id")"
}

_rpc_b64enc_file() {
    if command -v b64_encode >/dev/null 2>&1; then
        b64_encode "$1"
    elif command -v openssl >/dev/null 2>&1; then
        if printf '' | openssl base64 -A >/dev/null 2>&1; then
            openssl base64 -A -in "$1" 2>/dev/null | tr -d '\r\n'
        else
            openssl base64 -in "$1" 2>/dev/null | tr -d '\r\n'
        fi
    fi
}

_rpc_attach_capsule_download() {
    _acd_json="$1"
    _acd_bin="$2"
    [ -s "$_acd_bin" ] || { printf '%s\n' "$_acd_json"; return 1; }
    _acd_sz=$(wc -c < "$_acd_bin" 2>/dev/null | tr -dc '0-9')
    [ -n "$_acd_sz" ] && [ "$_acd_sz" -gt 0 ] 2>/dev/null || { printf '%s\n' "$_acd_json"; return 1; }
    _acd_extra=""
    case "$_acd_json" in
        *\"filename\":*) ;;
        *)
            _acd_ts=$(date '+%Y%m%d-%H%M' 2>/dev/null)
            _acd_extra=",\"filename\":\"sys-gateway-diag${_acd_ts:+-$_acd_ts}.bin\""
            ;;
    esac
    _acd_extra="${_acd_extra},\"size_bytes\":${_acd_sz}"
    if [ "$_acd_sz" -le 184320 ] 2>/dev/null; then
        _acd_b64=$(_rpc_b64enc_file "$_acd_bin")
        printf '%s\n' "${_acd_json%\}}${_acd_extra},\"data_b64\":\"${_acd_b64}\"}"
        return 0
    fi
    if [ ! -d /www/wgopilot ]; then
        printf '{"status":"error","failed_step":"Capsule Download Staging","message":"Capsule (%s bytes) exceeds ubus inline limit and /www/wgopilot is not present."}\n' "$_acd_sz"
        return 1
    fi
    _acd_now=$(date +%s 2>/dev/null || echo 0)
    for _acd_old in /www/wgopilot/_dl_*.bin /tmp/_wgop_dl_*.bin; do
        [ -e "$_acd_old" ] || [ -L "$_acd_old" ] || continue
        _acd_mt=$(wgp_file_mtime "$_acd_old" 0)
        if [ ! -e "$_acd_old" ] || [ $((_acd_now - _acd_mt)) -gt 120 ] 2>/dev/null; then
            rm -f "$_acd_old" 2>/dev/null
        fi
    done
    _acd_rand=""
    if [ -r /dev/urandom ] && command -v sha256sum >/dev/null 2>&1; then
        _acd_rand=$(head -c 12 /dev/urandom 2>/dev/null | sha256sum 2>/dev/null | cut -c1-16)
    elif [ -r /dev/urandom ] && command -v md5sum >/dev/null 2>&1; then
        _acd_rand=$(head -c 12 /dev/urandom 2>/dev/null | md5sum 2>/dev/null | cut -c1-16)
    fi
    _acd_tok="${_acd_now}_$$_${_acd_rand:-r}"
    _acd_name="_dl_${_acd_tok}.bin"
    _acd_www="/www/wgopilot/${_acd_name}"
    _acd_tmp="/tmp/_wgop_dl_${_acd_tok}.bin"
    _acd_staged=0
    _acd_nosym=$(uci -q get uhttpd.main.no_symlinks 2>/dev/null | tr -dc '0-9')
    if [ "${_acd_nosym:-0}" != "1" ]; then
        _acd_free=$(_rpc_free_tmp_ram_kb)
        _acd_need=$(( (_acd_sz / 1024) + 512 ))
        if [ "${_acd_free:-0}" -ge "$_acd_need" ] 2>/dev/null; then
            cp -f "$_acd_bin" "$_acd_tmp" 2>/dev/null && chmod 644 "$_acd_tmp" 2>/dev/null && ln -sf "$_acd_tmp" "$_acd_www" 2>/dev/null
        else
            ln -sf "$_acd_bin" "$_acd_www" 2>/dev/null
        fi
        [ -s "$_acd_www" ] && _acd_staged=1
    fi
    if [ "$_acd_staged" -eq 0 ]; then
        rm -f "$_acd_tmp" "$_acd_www" 2>/dev/null
        cp -f "$_acd_bin" "$_acd_www" 2>/dev/null && chmod 644 "$_acd_www" 2>/dev/null
        [ -s "$_acd_www" ] && _acd_staged=1
    fi
    if [ "$_acd_staged" -eq 0 ]; then
        printf '{"status":"error","failed_step":"Capsule Download Staging","message":"Failed to stage encrypted capsule for HTTP download."}\n'
        return 1
    fi
    ( sleep 120; rm -f "$_acd_www" "$_acd_tmp" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
    printf '%s\n' "${_acd_json%\}}${_acd_extra},\"download_url\":\"/wgopilot/${_acd_name}\"}"
    return 0
}

_rpc_b64dec_to_file() {
    if command -v b64_decode >/dev/null 2>&1; then
        printf '%s' "$1" | b64_decode > "$2" 2>/dev/null && return 0
        return 1
    fi
    if command -v openssl >/dev/null 2>&1; then
        printf '%s' "$1" | openssl base64 -d -A > "$2" 2>/dev/null && return 0
        printf '%s\n' "$1" | openssl base64 -d > "$2" 2>/dev/null && return 0
    fi
    return 1
}

_rpc_gate_disp() {
    case "$1" in
        custom|static) printf 'Static Config Mode' ;;
        dedicated)     printf 'Dedicated IP' ;;
        manual)        printf 'Single Server' ;;
        server)        printf 'Fastest Server' ;;
        *)             printf 'Provider Pool' ;;
    esac
}


_rpc_check_types() {
    case "$input" in
        ""|"{}") return 0 ;;
    esac
    _ct_root=$(printf '%s' "$input" | jsonfilter -t '@' 2>/dev/null)
    if [ "$_ct_root" != "object" ]; then
        printf '{"status":"error","message":"Invalid JSON request payload"}\n'
        return 1
    fi
    for _ct_spec in "$@"; do
        _ct_k="${_ct_spec%%:*}"
        _ct_exp="${_ct_spec#*:}"
        _ct_got=$(printf '%s' "$input" | jsonfilter -t "@.${_ct_k}" 2>/dev/null) || continue
        [ -z "$_ct_got" ] && continue
        case "${_ct_exp}:${_ct_got}" in
            string:string|boolean:boolean|int:int|int:double) ;;
            *)
                printf '{"status":"error","message":"Invalid argument type for %s (expected %s, got %s)"}\n' \
                    "$(jesc "$_ct_k")" "$(jesc "$_ct_exp")" "$(jesc "$_ct_got")"
                return 1
                ;;
        esac
    done
    return 0
}

_rpc_validate_args() {
    case "$1" in
        getCityServers) _rpc_check_types city:string || return 1 ;;
        viewConfig) _rpc_check_types filename:string verify:boolean || return 1 ;;
        discoverAppDomains) _rpc_check_types query:string || return 1 ;;
        getDiagnostics) _rpc_check_types type:string lines:int || return 1 ;;
        getHelp|getNotes|deleteNote) _rpc_check_types topic:string || return 1 ;;
        getWorkloadAudit|applyWorkloadProfile) _rpc_check_types profile:string || return 1 ;;
        inspectDeviceConnections|removeDeviceBypass|removeCustomDns) _rpc_check_types ip:string || return 1 ;;
        toggleTunnel|power) _rpc_check_types action:string || return 1 ;;
        manageOvpnPackage) _rpc_check_types action:string async:boolean purge_data:string || return 1 ;;
        installDnsmasqFull|installSmtpEngine|runUpdate|installAmneziaWg|uninstallAmneziaWg) _rpc_check_types async:boolean || return 1 ;;
        getAsyncJobStatus) _rpc_check_types job_id:string || return 1 ;;
        setGateSelect) _rpc_check_types mode:string skip_sync:boolean || return 1 ;;
        switchDestination|switchServer) _rpc_check_types target:string rotate:boolean || return 1 ;;
        sendCoverAuditLog) _rpc_check_types target:string || return 1 ;;
        toggleStandbyConfig) _rpc_check_types filename:string enabled:boolean || return 1 ;;
        importConfig|importOvpnProfile) _rpc_check_types filename:string content:string provider:string || return 1 ;;
        exportConfig|deleteConfig|activateConfig|deleteOvpnProfile|deleteBackup) _rpc_check_types filename:string || return 1 ;;
        saveServerConfig) _rpc_check_types hostname:string ip:string pubkey:string city:string || return 1 ;;
        saveOvpnCredentials) _rpc_check_types provider:string username:string password:string || return 1 ;;
        deleteOvpnCredentials) _rpc_check_types provider:string || return 1 ;;
        activateOvpnProfile) _rpc_check_types filename:string profile:string protocol:string action:string || return 1 ;;
        setTunnelProtocol) _rpc_check_types protocol:string stealth_fallback:string profile:string || return 1 ;;
        addDeviceBypass) _rpc_check_types ip:string name:string || return 1 ;;
        setDeviceName) _rpc_check_types mac:string ip:string target:string name:string || return 1 ;;
        addServicePreset) _rpc_check_types service:string || return 1 ;;
        saveServicePreset) _rpc_check_types key:string icon:string title:string domains:string tree_json:string selected_domains:string unselected_domains:string apply_domains:string base_mtime:int || return 1 ;;
        addDomainBypass|removeDomainBypass|testDomainBypass) _rpc_check_types domain:string || return 1 ;;
        setSetting) _rpc_check_types key:string value:string || return 1 ;;
        setSettings)
            case "$input" in ""|"{}") return 0 ;; esac
            _ct_root=$(printf '%s' "$input" | jsonfilter -t '@' 2>/dev/null)
            if [ "$_ct_root" != "object" ]; then
                printf '{"status":"error","message":"Invalid JSON request payload"}\n'
                return 1
            fi
            _ct_st=$(printf '%s' "$input" | jsonfilter -t '@.settings' 2>/dev/null) || true
            if [ -n "$_ct_st" ] && [ "$_ct_st" != "object" ]; then
                printf '{"status":"error","message":"Invalid argument type for settings (expected object, got %s)"}\n' "$(jesc "$_ct_st")"
                return 1
            fi
            _ct_pr=$(printf '%s' "$input" | jsonfilter -t '@.pairs' 2>/dev/null) || true
            if [ -n "$_ct_pr" ] && [ "$_ct_pr" != "array" ]; then
                printf '{"status":"error","message":"Invalid argument type for pairs (expected array, got %s)"}\n' "$(jesc "$_ct_pr")"
                return 1
            fi
            ;;
        setKillSwitch|setPortForward|setDoubleHop|setAutoUpdate) _rpc_check_types enabled:boolean || return 1 ;;
        downloadBackup|restoreBackup) _rpc_check_types filename:string passphrase:string || return 1 ;;
        uploadBackup) _rpc_check_types filename:string data_b64:string passphrase:string || return 1 ;;
        toggleServer) _rpc_check_types protocol:string || return 1 ;;
        configureServer) _rpc_check_types routing:string client_dns:string keepalive:string custom_endpoint:string port:string ddns_enabled:boolean ddns_provider:string ddns_domain:string ddns_token:string || return 1 ;;
        getClientConf) _rpc_check_types name:string format:string || return 1 ;;
        addServerClient|updateServerClient) _rpc_check_types name:string remote_subnet:string expire_days:string || return 1 ;;
        removeServerClient) _rpc_check_types name:string || return 1 ;;
        renameServerClient) _rpc_check_types old_name:string new_name:string || return 1 ;;
        toggleServerClient) _rpc_check_types name:string mode:string || return 1 ;;
        saveNotifications) _rpc_check_types enabled:boolean service:string ntfy_topic:string ntfy_server:string discord_webhook:string telegram_bot_token:string telegram_chat_id:string generic_url:string smtp_host:string smtp_port:string smtp_security:string smtp_from:string smtp_to:string smtp_user:string smtp_pass:string deadman_enabled:boolean deadman_url:string throttle_minutes:int wan_down_threshold_min:int key_age_days:int notify_peer_connect:string peer_connect:string peer_enabled:boolean peer_service:string peer_ntfy_topic:string peer_ntfy_server:string peer_discord_webhook:string peer_telegram_bot_token:string peer_telegram_chat_id:string peer_generic_url:string peer_smtp_to:string peer_deadman_enabled:boolean peer_deadman_url:string base_mtime:int || return 1 ;;
        shredSmtpCredentials) _rpc_check_types uninstall_pkg:boolean || return 1 ;;
        sendSupportEmail) _rpc_check_types to_email:string user_note:string || return 1 ;;
        setPortForwardTarget) _rpc_check_types target_ip:string target_port:string || return 1 ;;
        addInterfaceBypass) _rpc_check_types interface:string device:string || return 1 ;;
        removeInterfaceBypass) _rpc_check_types device:string || return 1 ;;
        setAutopilot) _rpc_check_types enabled:boolean dismiss_advisory:boolean dismiss_data_cap:boolean || return 1 ;;
        dismissAdvisory) _rpc_check_types id:string || return 1 ;;
        pinStandby) _rpc_check_types target:string ip:string pubkey:string port:string || return 1 ;;
        firewallRepair) _rpc_check_types rebuild:boolean || return 1 ;;
        setCronSchedule) _rpc_check_types job:string schedule:string || return 1 ;;
        setAlias) _rpc_check_types alias:string city:string country:string || return 1 ;;
        removeAlias) _rpc_check_types alias:string || return 1 ;;
        saveNote) _rpc_check_types topic:string note:string base_mtime:int || return 1 ;;
        renameNote) _rpc_check_types old_topic:string new_topic:string || return 1 ;;
        addCustomDns) _rpc_check_types label:string ip:string || return 1 ;;
        startDebugTrace) _rpc_check_types code:string || return 1 ;;
        vaultAction) _rpc_check_types action:string provider:string secret:string value:string sync_configs:string || return 1 ;;
        applySelfAnalyzerFix) _rpc_check_types fix_id:string || return 1 ;;
        skipSelfAnalyzerFix) _rpc_check_types fix_id:string reason:string || return 1 ;;
        pruneLogs) _rpc_check_types retention:string target:string || return 1 ;;
        saveRemoteGuard) _rpc_check_types enabled:string fallback_port:string upnp:string mesh_mode:string mesh_failover:string primary_port:string || return 1 ;;
        manageMeshPackage) _rpc_check_types pkg:string action:string async:boolean || return 1 ;;
        pauseVpn) _rpc_check_types minutes:int || return 1 ;;
        saveEditedConfig) _rpc_check_types filename:string new_filename:string keep_old:boolean content:string base_mtime:int || return 1 ;;
        setLanguage) _rpc_check_types lang:string pack_json:string || return 1 ;;
        acknowledgeStealthBriefing) _rpc_check_types ack:string || return 1 ;;
        setStealthPreset) _rpc_check_types enabled:string || return 1 ;;
        setDnsShield) _rpc_check_types mode:string custom_url:string || return 1 ;;
        setFlightSchedule) _rpc_check_types mode:string start_hour:string end_hour:string || return 1 ;;
        sendWakeOnLan) _rpc_check_types mac:string ip:string || return 1 ;;
        setDevicePolicy) _rpc_check_types ip:string policy:string name:string || return 1 ;;
        emergencyClearCredentials) _rpc_check_types confirm:string || return 1 ;;
        createTravelCapsule) _rpc_check_types passphrase:string || return 1 ;;
        dispatchTravelCapsule) _rpc_check_types channels:string || return 1 ;;
        restoreTravelCapsule) _rpc_check_types data_b64:string passphrase:string || return 1 ;;
        uninstallAfterCapsule) _rpc_check_types confirm:string ack_download:string ack_notify:string || return 1 ;;
        configureDuressPassword) _rpc_check_types enabled:string duress_pass:string admin_pass:string capsule_pass:string channels:string sync_schedule:string sync_only_changed:string ssh_enabled:string ssh_duress_pass:string button_mode:string || return 1 ;;
        testDuressPassword) _rpc_check_types candidate_pass:string || return 1 ;;
        runPeriodicCapsuleSync) _rpc_check_types download_copy:string || return 1 ;;
        setPhysicalButtonTrigger|setWanMacPrivacy) _rpc_check_types mode:string || return 1 ;;
        setGuestLanIsolation) _rpc_check_types enabled:string use_port_443:string || return 1 ;;
        setDomesticBypass) _rpc_check_types country:string || return 1 ;;
        captivePortalAssist) _rpc_check_types action:string minutes:int || return 1 ;;
        setWanUplink) _rpc_check_types interface:string || return 1 ;;
        applyAwgPreset) _rpc_check_types preset:string custom_params:string warp_name:string warp_port:string warp_connect:string || return 1 ;;
        setColdBootGuard) _rpc_check_types mode:string action:string || return 1 ;;
        verifyCoverUnlock|setCoverUnlockKey) _rpc_check_types keyword:string || return 1 ;;
        testLed) _rpc_check_types led:string || return 1 ;;
        *)
            case "$input" in
                ""|"{}") return 0 ;;
            esac
            _ct_root=$(printf '%s' "$input" | jsonfilter -t '@' 2>/dev/null)
            if [ "$_ct_root" != "object" ]; then
                printf '{"status":"error","message":"Invalid JSON request payload"}\n'
                return 1
            fi
            ;;
    esac
    return 0
}

_rpc_is_bool_like() {
    case "$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')" in
        0|1|true|false|on|off|yes|no) return 0 ;;
        *) return 1 ;;
    esac
}

_rpc_discover_providers_json() {
    _dp_dir="${HELPERS_DIR}/providers"
    _dp_cache="/tmp/wgopilot_providers_meta.cache"
    _dp_sig_f="/tmp/wgopilot_providers_meta.sig"
    if [ ! -d "$_dp_dir" ]; then
        printf '[]'
        return 0
    fi
    _dp_sig=$(ls -ln "${_dp_dir}/"*.sh 2>/dev/null | tr '\n' '|')
    if [ -n "$_dp_sig" ] && [ -s "$_dp_cache" ] && [ -f "$_dp_sig_f" ]; then
        _dp_old=$(cat "$_dp_sig_f" 2>/dev/null)
        if [ "$_dp_old" = "$_dp_sig" ]; then
            cat "$_dp_cache"
            return 0
        fi
    fi

    _dp_ordered=""
    _dp_seen=" "
    for _dp_c in nordvpn surfshark protonvpn mullvad pia; do
        if [ -f "${_dp_dir}/${_dp_c}.sh" ]; then
            _dp_ordered="${_dp_ordered} ${_dp_c}"
            _dp_seen="${_dp_seen}${_dp_c} "
        fi
    done
    for _dp_f in $(ls "${_dp_dir}/"*.sh 2>/dev/null | sort); do
        [ -f "$_dp_f" ] || continue
        _dp_pid=$(printf '%s' "${_dp_f##*/}" | sed 's/\.sh$//' | tr 'A-Z' 'a-z')
        case "$_dp_pid" in ""|custom|manual|static) continue ;; esac
        case "$_dp_pid" in *[!a-z0-9_-]*) continue ;; esac
        case "$_dp_seen" in *" ${_dp_pid} "*) continue ;; esac
        _dp_ordered="${_dp_ordered} ${_dp_pid}"
        _dp_seen="${_dp_seen}${_dp_pid} "
    done

    _dp_items=""
    for _dp_pid in $_dp_ordered; do
        _dp_fp="${_dp_dir}/${_dp_pid}.sh"
        [ -f "$_dp_fp" ] || continue
        _dp_parsed=$(awk '
            function trim(s) { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s); return s }
            function unq(s) { s = trim(s); gsub(/^["\047]|["\047]$/, "", s); return trim(s) }
            function bval(s) {
                s = tolower(unq(s))
                if (s == "1" || s == "true") return "true"
                if (s == "0" || s == "false") return "false"
                return ""
            }
            BEGIN {
                dn=""; st=""; sp=""; pos=""; sf=""; so=""; du=""; ic=""; dp=""; in_dp=0; in_gr=0; gr=""
            }
            {
                t = trim($0)
                if (t == "" || substr(t, 1, 1) == "#") next
                if (t ~ /^PROVIDER_DISPLAY_NAME=/) { dn = unq(substr(t, 23)); next }
                if (t ~ /^PROVIDER_SUPPORTS_TOKENS=/) { st = bval(substr(t, 26)); next }
                if (t ~ /^PROVIDER_SUPPORTS_POOLS=/) { sp = bval(substr(t, 25)); next }
                if (t ~ /^PROVIDER_POOL_ONLY_STANDARD=/) { pos = bval(substr(t, 29)); next }
                if (t ~ /^PROVIDER_SUPPORTS_PF=/) { sf = bval(substr(t, 22)); next }
                if (t ~ /^PROVIDER_SUPPORTS_OPENVPN=/) { so = bval(substr(t, 27)); next }
                if (t ~ /^PROVIDER_DEAL_URL=/) { du = unq(substr(t, 19)); next }
                if (t ~ /^PROVIDER_ICON=/) { ic = unq(substr(t, 15)); next }
                if (t ~ /^PROVIDER_DEFAULT_PORT=/) { dp = unq(substr(t, 23)); gsub(/[^0-9]/, "", dp); next }
                if (t ~ /^api_get_default_port[ \t]*\([ \t]*\)/) {
                    if (match(t, /echo[ \t]+["\047]?[0-9]+["\047]?/)) {
                        dp = substr(t, RSTART, RLENGTH); gsub(/[^0-9]/, "", dp)
                    } else if (index(t, "}") == 0) {
                        in_dp = 1
                    }
                    next
                }
                if (in_dp) {
                    if (t == "}") { in_dp = 0; next }
                    if (match(t, /echo[ \t]+["\047]?[0-9]+["\047]?/)) {
                        dp = substr(t, RSTART, RLENGTH); gsub(/[^0-9]/, "", dp); in_dp = 0
                    }
                    next
                }
                if (t ~ /^api_get_supported_groups[ \t]*\([ \t]*\)/) {
                    if (index(t, "}") == 0) in_gr = 1
                    next
                }
                if (in_gr) {
                    if (t == "}") { in_gr = 0; next }
                    if (match(t, /echo[ \t]+["\047][^"\047|]+\|[^"\047]+["\047]/)) {
                        raw = substr(t, RSTART, RLENGTH)
                        sub(/^echo[ \t]+["\047]/, "", raw); sub(/["\047]$/, "", raw)
                        sep = index(raw, "|")
                        if (sep > 1) {
                            gk = trim(substr(raw, 1, sep - 1))
                            gl = trim(substr(raw, sep + 1))
                            gsub(/\\/, "\\\\", gk); gsub(/"/, "\\\"", gk)
                            gsub(/\\/, "\\\\", gl); gsub(/"/, "\\\"", gl)
                            if (gr != "") gr = gr ","
                            gr = gr "[\"" gk "\",\"" gl "\"]"
                        }
                    }
                }
            }
            END {
                printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n", dn, st, sp, sf, so, du, ic, dp, gr, pos
            }
        ' "$_dp_fp" 2>/dev/null)
        _dp_dn=$(printf '%s\n' "$_dp_parsed" | sed -n '1p')
        _dp_st=$(printf '%s\n' "$_dp_parsed" | sed -n '2p')
        _dp_sp=$(printf '%s\n' "$_dp_parsed" | sed -n '3p')
        _dp_sf=$(printf '%s\n' "$_dp_parsed" | sed -n '4p')
        _dp_so=$(printf '%s\n' "$_dp_parsed" | sed -n '5p')
        _dp_du=$(printf '%s\n' "$_dp_parsed" | sed -n '6p')
        _dp_ic=$(printf '%s\n' "$_dp_parsed" | sed -n '7p')
        _dp_dp=$(printf '%s\n' "$_dp_parsed" | sed -n '8p')
        _dp_gr=$(printf '%s\n' "$_dp_parsed" | sed -n '9p')
        _dp_pos=$(printf '%s\n' "$_dp_parsed" | sed -n '10p')

        [ -z "$_dp_dn" ] && _dp_dn=$(sh "$_dp_fp" get_provider_name 2>/dev/null | head -n1 | tr -d '\r\n')
        if [ -z "$_dp_st" ]; then
            _v=$(sh "$_dp_fp" supports_tokens 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
            [ "$_v" = "1" ] || [ "$_v" = "true" ] && _dp_st="true" || _dp_st="false"
        fi
        if [ -z "$_dp_sp" ]; then
            _v=$(sh "$_dp_fp" supports_pools 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
            [ "$_v" = "1" ] || [ "$_v" = "true" ] && _dp_sp="true" || _dp_sp="false"
        fi
        if [ -z "$_dp_sf" ]; then
            _v=$(sh "$_dp_fp" supports_port_forwarding 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
            [ "$_v" = "1" ] || [ "$_v" = "true" ] && _dp_sf="true" || _dp_sf="false"
        fi
        if [ -z "$_dp_dp" ] || [ "$_dp_dp" -le 0 ] 2>/dev/null; then
            _dp_dp=$(sh "$_dp_fp" get_default_port 2>/dev/null | tr -dc '0-9')
        fi

        _dp_lk=""
        case "$_dp_pid" in
            nordvpn)   _dp_dn="NordVPN®";                 _dp_lk="URL_NORDVPN";   [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/nordvpn";   [ -z "$_dp_dp" ] && _dp_dp="51820" ;;
            surfshark) _dp_dn="Surfshark®";               _dp_lk="URL_SURFSHARK"; [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/surfshark"; [ -z "$_dp_dp" ] && _dp_dp="51820"; [ -z "$_dp_pos" ] && _dp_pos="true" ;;
            mullvad)   _dp_dn="Mullvad®";                 _dp_lk="URL_MULLVAD";   [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/mullvad";   [ -z "$_dp_dp" ] && _dp_dp="51820" ;;
            protonvpn) _dp_dn="Proton VPN®";              _dp_lk="URL_PROTON";    [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/protonvpn"; [ -z "$_dp_dp" ] && _dp_dp="51820" ;;
            pia)       _dp_dn="Private Internet Access®"; _dp_lk="URL_PIA";       [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/pia";       [ -z "$_dp_dp" ] && _dp_dp="1337" ;;
        esac
        [ -z "$_dp_dp" ] && _dp_dp="51820"
        [ -z "$_dp_dn" ] && _dp_dn=$(printf '%s' "$_dp_pid" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
        [ -z "$_dp_lk" ] && _dp_lk="URL_$(printf '%s' "$_dp_pid" | tr 'a-z' 'A-Z' | tr -c 'A-Z0-9' '_')"
        [ -z "$_dp_du" ] && _dp_du="https://popeye-d-sailor.github.io/go/${_dp_pid}"

        _dp_obj=$(printf '{"id":"%s","name":"%s","link_key":"%s","deal_url":"%s","supports_tokens":%s,"supports_pools":%s,"supports_pf":%s,"default_port":%s' \
            "$(jesc "$_dp_pid")" "$(jesc "$_dp_dn")" "$(jesc "$_dp_lk")" "$(jesc "$_dp_du")" "$_dp_st" "$_dp_sp" "$_dp_sf" "$_dp_dp")
        [ -n "$_dp_so" ] && _dp_obj="${_dp_obj},\"supports_openvpn\":${_dp_so}"
        [ "$_dp_pos" = "true" ] && _dp_obj="${_dp_obj},\"pool_only_standard\":true"
        if [ "$_dp_pid" = "surfshark" ]; then
            _dp_obj="${_dp_obj},\"pools\":\"🟢 City/Country Cluster Pools (*.prod.surfshark.com)\",\"gate_modes\":[\"pool\",\"custom\"]"
        fi
        [ -n "$_dp_ic" ] && _dp_obj="${_dp_obj},\"icon\":\"$(jesc "$_dp_ic")\""
        [ -n "$_dp_gr" ] && _dp_obj="${_dp_obj},\"groups\":[${_dp_gr}]"
        _dp_obj="${_dp_obj}}"
        if [ -n "$_dp_items" ]; then
            _dp_items="${_dp_items},${_dp_obj}"
        else
            _dp_items="$_dp_obj"
        fi
    done

    _dp_out="[${_dp_items}]"
    _dp_u=$(umask)
    umask 077
    printf '%s' "$_dp_out" > "${_dp_cache}.tmp.$$" 2>/dev/null && mv -f "${_dp_cache}.tmp.$$" "$_dp_cache" 2>/dev/null || rm -f "${_dp_cache}.tmp.$$" 2>/dev/null
    printf '%s' "$_dp_sig" > "${_dp_sig_f}.tmp.$$" 2>/dev/null && mv -f "${_dp_sig_f}.tmp.$$" "$_dp_sig_f" 2>/dev/null || rm -f "${_dp_sig_f}.tmp.$$" 2>/dev/null
    umask "$_dp_u"
    printf '%s' "$_dp_out"
}

_rpc_load_bypass_tree_json() {
    if [ -s "/etc/wgopilot/bypass_tree.json" ]; then
        _bt_raw=$(tr -d '\r\n' < /etc/wgopilot/bypass_tree.json 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        case "$_bt_raw" in
            "[]") ;;
            \[*\]) printf '%s' "$_bt_raw"; return 0 ;;
        esac
    fi
    _bt_custom=""
    if [ -s "/etc/wgopilot/bypass_presets.conf" ]; then
        _bt_custom=$(awk -F'|' '
            function trim(s) { gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", s); return s }
            function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
            BEGIN { out = "" }
            /^[ \t]*#/ || NF < 4 { next }
            {
                pk = tolower(trim($1))
                if (pk == "" || pk == "netflix" || pk == "prime" || pk == "disney" || pk == "fast" || pk == "ai" || pk == "banking" || pk == "paramount") next
                ic = trim($2); if (ic == "") ic = "⚡"
                tl = trim($3); if (tl == "") tl = pk
                n = split(trim($4), arr, /[ \t]+/)
                dj = ""
                for (i = 1; i <= n; i++) {
                    cd = tolower(trim(arr[i]))
                    if (cd != "") {
                        if (dj != "") dj = dj ","
                        dj = dj "\"" j(cd) "\""
                    }
                }
                if (dj != "") {
                    out = out ",{\"id\":\"" j(pk) "\",\"name\":\"" j(tl) "\",\"icon\":\"" j(ic) "\",\"domains\":[" dj "]}"
                }
            }
            END { printf "%s", out }
        ' /etc/wgopilot/bypass_presets.conf 2>/dev/null)
    fi
    printf '[{"id":"streaming","icon":"🎬","name":"Streaming Services","apps":[{"id":"netflix","name":"Netflix","icon":"🎬","domains":["netflix.com","nflxvideo.net","nflximg.net","nflxext.com","netflixdnstest0.com"]},{"id":"prime","name":"Prime Video","icon":"📺","domains":["primevideo.com","amazonvideo.com","aiv-cdn.net","aiv-delivery.net","atv-ps.amazon.com"]},{"id":"disney","name":"Disney+","icon":"🎞️","domains":["disneyplus.com","bamgrid.com","dssott.com","disney-plus.net"]},{"id":"hulu","name":"Hulu","icon":"🟢","domains":["hulu.com","hulustream.com"]},{"id":"paramount","name":"Paramount+","icon":"⛰️","domains":["paramountplus.com","pplusstatic.com","cbsi.com","cbsivideo.com","cbsaavideo.com"]},{"id":"max","name":"Max (HBO)","icon":"🎭","domains":["max.com","hbomax.com","warnermediacdn.com","hbo.com"]},{"id":"peacock","name":"Peacock TV","icon":"🦚","domains":["peacocktv.com","peacock.com","nbcuni.com"]}%s]},{"id":"fast_tv","icon":"📡","name":"Free TV & Live Streaming","apps":[{"id":"tubi","name":"Tubi","icon":"📺","domains":["tubitv.com","tubi.io","tubi.video","adrise.tv"]},{"id":"plutotv","name":"Pluto TV","icon":"🪐","domains":["pluto.tv","plutotv.net"]},{"id":"rokuchannel","name":"The Roku Channel","icon":"🟣","domains":["rokuchannel.roku.com","roku.com","ravm.tv"]},{"id":"plex","name":"Plex TV","icon":"▶️","domains":["plex.tv","plex.direct"]}]},{"id":"banking","icon":"🏦","name":"Banking & Financial","apps":[{"id":"chase","name":"Chase","icon":"🏦","domains":["chase.com","jpmorganchase.com"]},{"id":"bofa","name":"Bank of America","icon":"🏛️","domains":["bankofamerica.com","bofa.com"]},{"id":"wellsfargo","name":"Wells Fargo","icon":"🏦","domains":["wellsfargo.com","wf.com"]},{"id":"capitalone","name":"Capital One","icon":"💳","domains":["capitalone.com"]},{"id":"citi","name":"Citibank","icon":"🏦","domains":["citi.com","citibank.com"]},{"id":"amex","name":"American Express","icon":"💳","domains":["americanexpress.com","aexp-static.com"]}]},{"id":"ai_cloud","icon":"🤖","name":"AI & Cloud Platforms","apps":[{"id":"google_ai","name":"Google & Gemini","icon":"✨","domains":["googleapis.com","daily-cloudcode-pa.googleapis.com","antigravity-unleash.goog","antigravity.google","googleusercontent.com","gstatic.com","accounts.google.com","gemini.google.com","dl.google.com"]},{"id":"openai","name":"OpenAI / ChatGPT","icon":"🤖","domains":["openai.com","chatgpt.com"]},{"id":"anthropic","name":"Anthropic / Claude","icon":"🧠","domains":["claude.ai","anthropic.com"]}]},{"id":"gaming","icon":"🎮","name":"Gaming & Consoles","apps":[{"id":"steam","name":"Steam","icon":"🎮","domains":["steampowered.com","steamcommunity.com","steamcontent.com","steamstatic.com"]},{"id":"playstation","name":"PlayStation Network","icon":"🕹️","domains":["playstation.com","playstation.net","sonyentertainmentnetwork.com"]},{"id":"xbox","name":"Xbox Live","icon":"🟢","domains":["xbox.com","xboxlive.com","live.com"]}]}]' "$_bt_custom"
}

_rpc_attach_bypass_tree() {
    _abt_raw=$(printf '%s' "$1" | tr -d '\r\n' | sed 's/[[:space:]]*$//')
    _abt_tree=$(_rpc_load_bypass_tree_json)
    [ -z "$_abt_tree" ] && _abt_tree="[]"
    case "$_abt_raw" in
        *'"bypass_tree":'*) printf '%s\n' "$_abt_raw" ;;
        *\})
            _abt_head="${_abt_raw%\}}"
            printf '%s,"bypass_tree":%s}\n' "$_abt_head" "$_abt_tree"
            ;;
        *)
            printf '{"status":"ok","presets":[],"bypass_tree":%s}\n' "$_abt_tree"
            ;;
    esac
}

_rpc_is_reserved_verb() {
    _rv_lc=$(printf '%s' "$1" | tr 'A-Z' 'a-z')
    case "$_rv_lc" in
        update|down|up|connect|disconnect|on|off|stop|reconnect|status|settings|pause|resume|doctor|repair|uninstall|help|menu|debug|ovpn|openvpn|recover)
            return 0
            ;;
    esac
    return 1
}

_rpc_mask_conf() {
    _mc_file="$1"
    _mc_ovpn="$2"
    if [ "$_mc_ovpn" = "1" ]; then
        awk '
            BEGIN { tag = "" }
            {
                sub(/\r$/, "")
                t = $0; gsub(/^[ \t]+|[ \t]+$/, "", t)
                tlc = tolower(t)
                if (tag == "") {
                    if (tlc == "<key>" || tlc == "<tls-auth>" || tlc == "<tls-crypt>" || tlc == "<tls-crypt-v2>" || tlc == "<secret>" || tlc == "<pkcs12>" || tlc == "<auth-user-pass>" || tlc == "<http-proxy-user-pass>") {
                        tag = substr(tlc, 2, length(tlc) - 2)
                        print $0
                        print "[PROTECTED_IN_VAULT]"
                        next
                    }
                    line = $0
                    if (tolower(line) ~ /^[ \t]*privatekey[ \t]*=/) line = "PrivateKey = [PROTECTED_IN_VAULT]"
                    else if (tolower(line) ~ /^[ \t]*presharedkey[ \t]*=/) line = "PresharedKey = [PROTECTED_IN_VAULT]"
                    else if (tolower(line) ~ /^[ \t]*publickey[ \t]*=/) line = "PublicKey = [PROTECTED_IN_VAULT]"
                    print line
                } else if (tlc == "</" tag ">") {
                    tag = ""
                    print $0
                }
            }
        ' "$_mc_file" 2>/dev/null
    else
        awk '
            {
                sub(/\r$/, "")
                line = $0
                if (tolower(line) ~ /^[ \t]*privatekey[ \t]*=/) line = "PrivateKey = [PROTECTED_IN_VAULT]"
                else if (tolower(line) ~ /^[ \t]*presharedkey[ \t]*=/) line = "PresharedKey = [PROTECTED_IN_VAULT]"
                else if (tolower(line) ~ /^[ \t]*publickey[ \t]*=/) line = "PublicKey = [PROTECTED_IN_VAULT]"
                print line
            }
        ' "$_mc_file" 2>/dev/null
    fi
}

_rpc_load_kv_state() {
    _cfg_file="${CONF_FILE:-/etc/wgopilot.conf}"
    _ses_ram="${SESSION_FILE:-/tmp/wgopilot_session}"
    _ses_flash="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"
    if [ ! -f "$_ses_ram" ] && [ -f "$_ses_flash" ]; then
        cp "$_ses_flash" "$_ses_ram" 2>/dev/null
    fi
    _c_INTERFACE=""; _c_PROVIDER=""; _c_INTERNAL_IP=""; _c_KILL_SWITCH=""; _c_SERVER_GROUP=""
    _c_GATE_SELECT=""; _c_USE_RECOMMENDED=""; _c_MTU=""; _c_MTU_FIX=""; _c_LOAD_THRESHOLD=""
    _c_MAX_RAM_PCT=""; _c_IDLE_LOCK_MINUTES=""; _c_AUTO_UPDATE=""; _c_ADVISORIES_ENABLED=""; _c_STANDBY_PROFILE=""
    _c_STANDBY_PINNED=""; _c_STANDBY_PIN=""; _c_OVPN_ACTIVE_PROFILE=""; _c_REMOTE_GUARD_ENABLED=""
    _c_DISCREET_MODE=""; _c_STEALTH_ACK=""; _c_STEALTH_MODE=""; _c_DOH_BOOTSTRAP=""
    _c_DURESS_ENABLED=""; _c_DURESS_SSH_ENABLED=""; _c_DURESS_SYNC_ONLY_CHANGED=""
    _c_SERVER_ISOLATE_LAN=""; _c_SITE_LABEL=""; _c_DNS_SHIELD_MODE=""; _c_FLIGHT_SCHEDULE_MODE=""
    _c_DURESS_BTN_MODE=""; _c_DURESS_CHANNELS=""; _c_DURESS_SYNC_SCHEDULE=""; _c_DURESS_LAST_SYNC_TIME=""
    _c_COLD_BOOT_GUARD=""; _c_DOMESTIC_BYPASS_COUNTRY=""; _c_WAN_MAC_MODE=""; _c_WAN_MAC_CURRENT=""
    _c_ORIG_WAN_MAC=""; _c_WAN_INTERFACE=""; _c_AWG_PRESET=""; _c_KEEPALIVE=""; _c_FLIGHT_PRESET=""
    _c_TUNNEL_PROTOCOL=""; _c_OVPN_STEALTH_FALLBACK=""; _c_TIME_FORMAT=""; _c_RECENT_DESTINATIONS=""
    _c_SERVER_ENABLED=""; _c_FIRST_FLIGHT_READY=""; _c_PROVIDER_CONFIGURED=""; _c_AUTO_CONNECT=""
    _c_CLOCK_SYNC_MODE=""; _c_IPV6_MODE=""; _c_DNS=""; _c_CUSTOM_DNS=""; _c_DNS_PROFILE=""; _c_DNS_HIJACK=""; _c_REMOTE_CATALOG_SYNC=""
    _s_ACTIVE_PROVIDER=""; _s_ACTIVE_LOCATION=""; _s_ACTIVE_CITY=""; _s_ACTIVE_HOSTNAME=""
    _s_ACTIVE_PROFILE=""; _s_ACTIVE_EXTERNAL_IP=""; _s_ACTIVE_IP=""; _s_ACTIVE_OVPN_PROFILE=""

    _kv_cr=$(printf '\r')
    if [ -f "$_cfg_file" ]; then
        while IFS= read -r _kv_line || [ -n "$_kv_line" ]; do
            case "$_kv_line" in
                ''|\#*|[!A-Za-z_]*) continue ;;
                *=*)
                    _kv_k="${_kv_line%%=*}"
                    _kv_v="${_kv_line#*=}"
                    _kv_v="${_kv_v%"$_kv_cr"}"
                    _kv_v="${_kv_v#\"}"; _kv_v="${_kv_v%\"}"
                    case "$_kv_k" in
                        INTERFACE)                _c_INTERFACE="$_kv_v" ;;
                        PROVIDER)                 _c_PROVIDER="$_kv_v" ;;
                        INTERNAL_IP)              _c_INTERNAL_IP="$_kv_v" ;;
                        KILL_SWITCH)              _c_KILL_SWITCH="$_kv_v" ;;
                        SERVER_GROUP)             _c_SERVER_GROUP="$_kv_v" ;;
                        GATE_SELECT)              _c_GATE_SELECT="$_kv_v" ;;
                        USE_RECOMMENDED)          _c_USE_RECOMMENDED="$_kv_v" ;;
                        MTU)                      _c_MTU="$_kv_v" ;;
                        MTU_FIX)                  _c_MTU_FIX="$_kv_v" ;;
                        LOAD_THRESHOLD)           _c_LOAD_THRESHOLD="$_kv_v" ;;
                        MAX_RAM_PCT)              _c_MAX_RAM_PCT="$_kv_v" ;;
                        IDLE_LOCK_MINUTES)        _c_IDLE_LOCK_MINUTES="$_kv_v" ;;
                        AUTO_UPDATE)              _c_AUTO_UPDATE="$_kv_v" ;;
                        ADVISORIES_ENABLED)       _c_ADVISORIES_ENABLED="$_kv_v" ;;
                        STANDBY_PROFILE)          _c_STANDBY_PROFILE="$_kv_v" ;;
                        STANDBY_PINNED)           _c_STANDBY_PINNED="$_kv_v" ;;
                        STANDBY_PIN)              _c_STANDBY_PIN="$_kv_v" ;;
                        OVPN_ACTIVE_PROFILE)      _c_OVPN_ACTIVE_PROFILE="$_kv_v" ;;
                        REMOTE_GUARD_ENABLED)     _c_REMOTE_GUARD_ENABLED="$_kv_v" ;;
                        DISCREET_MODE)            _c_DISCREET_MODE="$_kv_v" ;;
                        STEALTH_ACK)              _c_STEALTH_ACK="$_kv_v" ;;
                        STEALTH_MODE)             _c_STEALTH_MODE="$_kv_v" ;;
                        DOH_BOOTSTRAP)            _c_DOH_BOOTSTRAP="$_kv_v" ;;
                        DURESS_ENABLED)           _c_DURESS_ENABLED="$_kv_v" ;;
                        DURESS_SSH_ENABLED)       _c_DURESS_SSH_ENABLED="$_kv_v" ;;
                        DURESS_SYNC_ONLY_CHANGED) _c_DURESS_SYNC_ONLY_CHANGED="$_kv_v" ;;
                        SERVER_ISOLATE_LAN)       _c_SERVER_ISOLATE_LAN="$_kv_v" ;;
                        SITE_LABEL)               _c_SITE_LABEL="$_kv_v" ;;
                        DNS_SHIELD_MODE)          _c_DNS_SHIELD_MODE="$_kv_v" ;;
                        FLIGHT_SCHEDULE_MODE)     _c_FLIGHT_SCHEDULE_MODE="$_kv_v" ;;
                        DURESS_BTN_MODE)          _c_DURESS_BTN_MODE="$_kv_v" ;;
                        DURESS_CHANNELS)          _c_DURESS_CHANNELS="$_kv_v" ;;
                        DURESS_SYNC_SCHEDULE)     _c_DURESS_SYNC_SCHEDULE="$_kv_v" ;;
                        DURESS_LAST_SYNC_TIME)    _c_DURESS_LAST_SYNC_TIME="$_kv_v" ;;
                        COLD_BOOT_GUARD)          _c_COLD_BOOT_GUARD="$_kv_v" ;;
                        DOMESTIC_BYPASS_COUNTRY)  _c_DOMESTIC_BYPASS_COUNTRY="$_kv_v" ;;
                        WAN_MAC_MODE)             _c_WAN_MAC_MODE="$_kv_v" ;;
                        WAN_MAC_CURRENT)          _c_WAN_MAC_CURRENT="$_kv_v" ;;
                        ORIG_WAN_MAC)             _c_ORIG_WAN_MAC="$_kv_v" ;;
                        WAN_INTERFACE)            _c_WAN_INTERFACE="$_kv_v" ;;
                        AWG_PRESET)               _c_AWG_PRESET="$_kv_v" ;;
                        KEEPALIVE)                _c_KEEPALIVE="$_kv_v" ;;
                        FLIGHT_PRESET)            _c_FLIGHT_PRESET="$_kv_v" ;;
                        TUNNEL_PROTOCOL)          _c_TUNNEL_PROTOCOL="$_kv_v" ;;
                        OVPN_STEALTH_FALLBACK)    _c_OVPN_STEALTH_FALLBACK="$_kv_v" ;;
                        TIME_FORMAT)              _c_TIME_FORMAT="$_kv_v" ;;
                        RECENT_DESTINATIONS)      _c_RECENT_DESTINATIONS="$_kv_v" ;;
                        SERVER_ENABLED)           _c_SERVER_ENABLED="$_kv_v" ;;
                        FIRST_FLIGHT_READY)       _c_FIRST_FLIGHT_READY="$_kv_v" ;;
                        PROVIDER_CONFIGURED)      _c_PROVIDER_CONFIGURED="$_kv_v" ;;
                        AUTO_CONNECT)             _c_AUTO_CONNECT="$_kv_v" ;;
                        CLOCK_SYNC_MODE)          _c_CLOCK_SYNC_MODE="$_kv_v" ;;
                        IPV6_MODE)                _c_IPV6_MODE="$_kv_v" ;;
                        DNS)                      _c_DNS="$_kv_v" ;;
                        CUSTOM_DNS)               _c_CUSTOM_DNS="$_kv_v" ;;
                        DNS_PROFILE)              _c_DNS_PROFILE="$_kv_v" ;;
                        DNS_HIJACK)               _c_DNS_HIJACK="$_kv_v" ;;
                        REMOTE_CATALOG_SYNC)      _c_REMOTE_CATALOG_SYNC="$_kv_v" ;;
                    esac
                    ;;
            esac
        done < "$_cfg_file"
    fi

    for _kv_sf in "$_ses_flash" "$_ses_ram"; do
        [ -f "$_kv_sf" ] || continue
        while IFS= read -r _kv_line || [ -n "$_kv_line" ]; do
            case "$_kv_line" in
                ''|\#*|[!A-Za-z_]*) continue ;;
                *=*)
                    _kv_k="${_kv_line%%=*}"
                    _kv_v="${_kv_line#*=}"
                    _kv_v="${_kv_v%"$_kv_cr"}"
                    _kv_v="${_kv_v#\"}"; _kv_v="${_kv_v%\"}"
                    case "$_kv_k" in
                        ACTIVE_PROVIDER)     _s_ACTIVE_PROVIDER="$_kv_v" ;;
                        ACTIVE_LOCATION)     _s_ACTIVE_LOCATION="$_kv_v" ;;
                        ACTIVE_CITY)         _s_ACTIVE_CITY="$_kv_v" ;;
                        ACTIVE_HOSTNAME)     _s_ACTIVE_HOSTNAME="$_kv_v" ;;
                        ACTIVE_PROFILE)      _s_ACTIVE_PROFILE="$_kv_v" ;;
                        ACTIVE_EXTERNAL_IP)  _s_ACTIVE_EXTERNAL_IP="$_kv_v" ;;
                        ACTIVE_IP)           _s_ACTIVE_IP="$_kv_v" ;;
                        ACTIVE_OVPN_PROFILE) _s_ACTIVE_OVPN_PROFILE="$_kv_v" ;;
                    esac
                    ;;
            esac
        done < "$_kv_sf"
    done
}

_rpc_view_config_preflight() {
    _vp_file="$1"
    _vp_ovpn="$2"
    _vp_lan=$(uci -q get network.lan.ipaddr 2>/dev/null | cut -d/ -f1 | head -n1)
    [ -z "$_vp_lan" ] && _vp_lan=$(ip -4 addr show dev br-lan 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1 | head -n1)
    _vp_parsed=$(awk -v is_ovpn="$_vp_ovpn" -v lan_ip="$_vp_lan" '
        BEGIN { has_if=0; has_pr=0; has_rem=0; priv=""; pub=""; addr=""; ep=""; err="" }
        {
            sub(/\r$/, "")
            sub(/[ \t]*[#;].*$/, "")
            gsub(/^[ \t]+|[ \t]+$/, "")
            if ($0 == "") next
            lc = tolower($0)
            if (is_ovpn == "1") {
                if (lc ~ /^remote[ \t]+/) {
                    has_rem = 1
                    if (ep == "") {
                        val = $0; sub(/^[Rr]emote[ \t]+/, "", val)
                        split(val, p, /[ \t]+/)
                        ep = p[1]
                        gsub(/^\[|\]$/, "", ep)
                    }
                } else if (index(lc, "<connection>") > 0) {
                    has_rem = 1
                }
            } else {
                if (lc ~ /^\[[ \t]*interface[ \t]*\]$/) has_if = 1
                else if (lc ~ /^\[[ \t]*peer[ \t]*\]$/) has_pr = 1
                else if (lc ~ /^privatekey[ \t]*=/) { sub(/^[^=]*=[ \t]*/, ""); priv = $0 }
                else if (lc ~ /^publickey[ \t]*=/) { sub(/^[^=]*=[ \t]*/, ""); pub = $0 }
                else if (lc ~ /^address[ \t]*=/) {
                    sub(/^[^=]*=[ \t]*/, "")
                    if (addr == "") { split($0, ap, ","); addr = ap[1]; gsub(/^[ \t]+|[ \t]+$/, "", addr) }
                }
                else if (lc ~ /^endpoint[ \t]*=/) {
                    sub(/^[^=]*=[ \t]*/, "")
                    if (ep == "") {
                        ep = $0
                        sub(/:[^:]*$/, "", ep)
                        gsub(/^\[|\]$/, "", ep)
                        gsub(/^[ \t]+|[ \t]+$/, "", ep)
                    }
                }
            }
        }
        END {
            if (is_ovpn == "1") {
                if (!has_rem) err = "Invalid OpenVPN (.ovpn) profile: missing remote directive."
            } else {
                if (!has_if || !has_pr) err = "Missing [Interface] or [Peer] section header in WireGuard configuration."
                else if (priv == "" || index(priv, "[PROTECTED_IN_VAULT]") > 0) err = "Missing PrivateKey under [Interface]."
                else if (pub == "" || index(pub, "[PROTECTED_IN_VAULT]") > 0) err = "Missing Peer PublicKey under [Peer]."
                else if (addr == "") err = "Missing Address under [Interface]."
            }
            lan_conf = 0
            if (addr != "" && lan_ip != "") {
                ac = addr; sub(/\/.*$/, "", ac)
                na = split(ac, ao, "."); nl = split(lan_ip, lo, ".")
                if (na == 4 && nl == 4 && ao[1] == lo[1] && ao[2] == lo[2] && ao[3] == lo[3]) lan_conf = 1
            }
            printf "%s\n%s\n%s\n%d\n", err, ep, addr, lan_conf
        }
    ' "$_vp_file" 2>/dev/null)
    _vp_err=$(printf '%s\n' "$_vp_parsed" | sed -n '1p')
    _vp_ep=$(printf '%s\n' "$_vp_parsed" | sed -n '2p')
    _vp_addr=$(printf '%s\n' "$_vp_parsed" | sed -n '3p')
    _vp_lconf=$(printf '%s\n' "$_vp_parsed" | sed -n '4p')
    _vp_lconf_b="false"
    [ "$_vp_lconf" = "1" ] && _vp_lconf_b="true"
    _vp_valid="true"
    if [ -n "$_vp_err" ] || [ "$_vp_lconf" = "1" ]; then
        _vp_valid="false"
        [ -z "$_vp_err" ] && [ "$_vp_lconf" = "1" ] && _vp_err="Address ${_vp_addr} conflicts with LAN subnet (${_vp_lan})"
    fi
    _vp_reach="false"
    if [ -n "$_vp_ep" ]; then
        case "$_vp_ep" in
            -*) ;;
            *)
                if is_valid_ipv6 "$_vp_ep"; then
                    if ping -6 -c 1 -W 2 -- "$_vp_ep" >/dev/null 2>&1 || ping6 -c 1 -W 2 -- "$_vp_ep" >/dev/null 2>&1; then
                        _vp_reach="true"
                    fi
                elif is_valid_ipv4 "$_vp_ep" || is_valid_domain "$_vp_ep"; then
                    if ping -c 1 -W 2 -- "$_vp_ep" >/dev/null 2>&1; then
                        _vp_reach="true"
                    fi
                fi
                ;;
        esac
    fi
    printf '{"valid":%s,"error":"%s","endpoint_host":"%s","endpoint_reachable":%s,"address":"%s","lan_conflict":%s}' \
        "$_vp_valid" "$(jesc "$_vp_err")" "$(jesc "$_vp_ep")" "$_vp_reach" "$(jesc "$_vp_addr")" "$_vp_lconf_b"
}

_rpc_emit_status() {
    load_config 2>/dev/null
    _rpc_load_kv_state
    iface=$(printf '%s' "${_c_INTERFACE:-wgopilot}" | tr -cd 'a-zA-Z0-9_.-')
    [ -z "$iface" ] && iface="wgopilot"
    raw_prov="$_c_PROVIDER"
    prov="${raw_prov:-nordvpn}"
    loc="$_s_ACTIVE_LOCATION"
    city="$_s_ACTIVE_CITY"
    host="$_s_ACTIVE_HOSTNAME"
    prof="$_s_ACTIVE_PROFILE"
    ext_ip="$_s_ACTIVE_EXTERNAL_IP"
    act_ep="$_s_ACTIVE_IP"

    now_s=$(date +%s 2>/dev/null | tr -dc '0-9')
    [ -z "$now_s" ] && now_s=0

    is_up="0"
    if [ -d "/sys/class/net/${iface}" ]; then
        _oper=$(cat "/sys/class/net/${iface}/operstate" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
        if [ "$_oper" = "up" ] || [ "$_oper" = "unknown" ]; then
            is_up="1"
        elif ip -br link show "$iface" 2>/dev/null | grep -qE 'UP|UNKNOWN'; then
            is_up="1"
        fi
    fi

    endpoint=""
    hs_age=0
    has_hs="0"
    rx_b=0
    tx_b=0
    if [ "$is_up" = "1" ] && command -v wg >/dev/null 2>&1; then
        _wgd=$(wg show "$iface" dump 2>/dev/null | awk 'NR==2 {print $3 "|" $5 "|" $6 "|" $7}')
        if [ -n "$_wgd" ]; then
            endpoint="${_wgd%%|*}"
            _wgr="${_wgd#*|}"
            _hs="${_wgr%%|*}"
            _wgr="${_wgr#*|}"
            rx_b="${_wgr%%|*}"
            tx_b="${_wgr#*|}"
            case "$_hs" in
                ''|0) ;;
                *)
                    has_hs="1"
                    if [ "$now_s" -gt "$_hs" ] 2>/dev/null; then
                        hs_age=$((now_s - _hs))
                    fi
                    ;;
            esac
        fi
    fi

    ovpn_conn="0"
    ovpn_ip=""
    if [ -d "/sys/class/net/tun_ovpn" ]; then
        ovpn_ip=$(ip -4 addr show dev tun_ovpn 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1 | head -n1)
        if [ -n "$ovpn_ip" ]; then
            ovpn_conn="1"
            if [ "$is_up" != "1" ]; then
                rx_b=$(tr -dc '0-9' < /sys/class/net/tun_ovpn/statistics/rx_bytes 2>/dev/null)
                tx_b=$(tr -dc '0-9' < /sys/class/net/tun_ovpn/statistics/tx_bytes 2>/dev/null)
            fi
        fi
    fi
    ovpn_act_bool="false"
    if [ "$ovpn_conn" = "1" ] || pidof openvpn >/dev/null 2>&1; then
        ovpn_act_bool="true"
    fi

    conn_bool="false"
    eff_iface="$iface"
    if [ "$is_up" = "1" ] && [ "$has_hs" = "1" ]; then
        conn_bool="true"
    elif [ "$ovpn_conn" = "1" ]; then
        conn_bool="true"
        eff_iface="tun_ovpn"
    fi
    _raw_prov_lc=$(printf '%s' "$raw_prov" | tr 'A-Z' 'a-z')
    if [ -n "$raw_prov" ]; then
        if [ "$_raw_prov_lc" = "custom" ] || [ "$_raw_prov_lc" = "manual" ] || [ "$_raw_prov_lc" = "static" ] || [ "$conn_bool" != "true" ] || [ -z "$_s_ACTIVE_PROVIDER" ]; then
            act_prov="$raw_prov"
        else
            act_prov="$_s_ACTIVE_PROVIDER"
        fi
    else
        act_prov="$_s_ACTIVE_PROVIDER"
    fi
    if [ -z "$loc" ]; then
        if [ "$conn_bool" = "true" ]; then loc="Connected"; else loc="Native WAN (Direct)"; fi
    fi
    [ -z "$endpoint" ] && endpoint="$act_ep"

    int_ip=""
    if [ "$conn_bool" = "true" ]; then
        int_ip=$(ip -4 addr show dev "$eff_iface" 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1 | head -n1)
        [ -z "$int_ip" ] && int_ip="${_c_INTERNAL_IP%%/*}"
    fi
    lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null | cut -d/ -f1 | head -n1)
    [ -z "$lan_ip" ] && lan_ip=$(ip -4 addr show dev br-lan 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1 | head -n1)

    ks_live=$(get_killswitch_status 2>/dev/null)
    ks_bool="false"
    [ "$ks_live" = "1" ] && ks_bool="true"
    ks_cfg_bool="true"
    [ "$_c_KILL_SWITCH" = "0" ] && ks_cfg_bool="false"

    grp="${_c_SERVER_GROUP:-standard}"
    prov_lc=$(printf '%s' "$prov" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    sup_pools="false"
    if [ "$grp" = "standard" ] && [ -n "$prov_lc" ] && [ "$prov_lc" != "custom" ] && [ "$prov_lc" != "manual" ] && [ "$prov_lc" != "static" ]; then
        _prov_script="${HELPERS_DIR}/providers/${prov_lc}.sh"
        if [ -f "$_prov_script" ]; then
            _sp_val=$(sh "$_prov_script" supports_pools 2>/dev/null | tr -d ' \t\r\n')
            [ "$_sp_val" = "1" ] && sup_pools="true"
        fi
    fi
    if [ "$prov_lc" = "custom" ] || [ "$prov_lc" = "manual" ] || [ "$prov_lc" = "static" ]; then
        gate="custom"
    elif [ "$grp" = "dedicated" ]; then
        gate="dedicated"
    else
        gate="$_c_GATE_SELECT"
        [ -z "$gate" ] && gate="${GATE_SELECT:-}"
        if [ -z "$gate" ]; then
            if [ "$_c_USE_RECOMMENDED" = "0" ] || [ "$_c_USE_RECOMMENDED" = "false" ]; then
                gate="manual"
            else
                gate="pool"
            fi
        fi
        [ "$gate" = "pool" ] && [ "$sup_pools" = "false" ] && gate="server"
        _grp_lc=$(printf '%s' "$grp" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
        [ -z "$_grp_lc" ] && _grp_lc="standard"
        if [ "$prov_lc" = "surfshark" ] && [ "$_grp_lc" = "standard" ]; then
            case "$gate" in
                server|manual) gate="pool" ;;
            esac
        fi
    fi
    gate_disp=$(_rpc_gate_disp "$gate")

    mtu=$(printf '%s' "$_c_MTU" | tr -dc '0-9')
    [ -n "$mtu" ] && [ "$mtu" -ge 1200 ] 2>/dev/null || mtu=""
    [ -z "$mtu" ] && mtu=$(tr -dc '0-9' < "/sys/class/net/${eff_iface}/mtu" 2>/dev/null)
    [ -n "$mtu" ] && [ "$mtu" -ge 1200 ] 2>/dev/null || mtu=""
    [ -z "$mtu" ] && mtu=1350
    mtu_fix_bool="true"
    [ "$_c_MTU_FIX" = "0" ] && mtu_fix_bool="false"

    lt=$(printf '%s' "${_c_LOAD_THRESHOLD:-80}" | tr -dc '0-9')
    [ -z "$lt" ] && lt=80
    max_ram=$(printf '%s' "${_c_MAX_RAM_PCT:-80}" | tr -dc '0-9')
    [ -z "$max_ram" ] && max_ram=80
    idle_lk=$(printf '%s' "${_c_IDLE_LOCK_MINUTES:-15}" | tr -dc '0-9')
    [ -z "$idle_lk" ] && idle_lk=15

    board=$(tr -d '\r\n' < /tmp/sysinfo/model 2>/dev/null)
    [ -z "$board" ] && board="OpenWrt Router"
    rhost=$(tr -d '\r\n' < /proc/sys/kernel/hostname 2>/dev/null)
    [ -z "$rhost" ] && rhost="OpenWrt"
    owrt_ver=$(awk -F"'" '/DISTRIB_RELEASE/ {print $2}' /etc/openwrt_release 2>/dev/null | tr -d '\r\n ')
    [ -z "$owrt_ver" ] && owrt_ver=$(awk -F= '/^VERSION_ID=/ {gsub(/["\047\r\n ]/,"",$2); print $2; exit}' /etc/os-release 2>/dev/null)
    [ -z "$owrt_ver" ] && owrt_ver="OpenWrt"

    cur_ver="${WGOPILOT_VERSION:-}"
    [ -z "$cur_ver" ] && cur_ver=$(tr -d ' \t\r\n' < "${WGOPILOT_DIR}/VERSION" 2>/dev/null)
    [ -z "$cur_ver" ] && cur_ver="1.0.0"
    lat_ver="$cur_ver"
    upd_avail_bool="false"
    upd_rb_bool="false"
    upd_chk="Never"
    upd_st="ok"
    upd_err=""
    upd_cause=""
    upd_rec=""
    upd_fix=""
    if [ -f "/tmp/wgopilot_update_status" ]; then
        _cr=$(printf '\r')
        while IFS= read -r _uline || [ -n "$_uline" ]; do
            case "$_uline" in
                *=*)
                    _uk="${_uline%%=*}"
                    _uv="${_uline#*=}"
                    _uv="${_uv%"$_cr"}"
                    case "$_uk" in
                        LATEST_VERSION)             [ -n "$_uv" ] && lat_ver="$_uv" ;;
                        UPDATE_AVAILABLE)           [ "$_uv" = "1" ] && upd_avail_bool="true" ;;
                        ROLLED_BACK)                [ "$_uv" = "1" ] && upd_rb_bool="true" ;;
                        LAST_CHECKED)               [ -n "$_uv" ] && upd_chk="$_uv" ;;
                        LAST_UPDATE_STATUS)         [ -n "$_uv" ] && upd_st="$_uv" ;;
                        LAST_UPDATE_ERROR)          upd_err="$_uv" ;;
                        LAST_UPDATE_CAUSE)          upd_cause="$_uv" ;;
                        LAST_UPDATE_RECOMMENDATION) upd_rec="$_uv" ;;
                        LAST_UPDATE_FIX_DESC)       upd_fix="$_uv" ;;
                    esac
                    ;;
            esac
        done < "/tmp/wgopilot_update_status"
        [ "$lat_ver" = "$cur_ver" ] && upd_avail_bool="false"
    fi
    au_bool="false"
    [ "$_c_AUTO_UPDATE" = "1" ] && au_bool="true"
    adv_en_bool="true"
    case "$(printf '%s' "${_c_ADVISORIES_ENABLED:-1}" | tr 'A-Z' 'a-z')" in
        0|false|off|no|disabled) adv_en_bool="false" ;;
    esac
    active_adv_json="[]"
    if [ "$adv_en_bool" = "true" ] && [ "$_c_DISCREET_MODE" != "1" ] && [ -s "${ADVISORIES_CACHE:-/tmp/wgopilot_advisories.json}" ] && [ -f "${HELPERS_DIR}/update_manager.sh" ]; then
        _adv_raw=$(sh "${HELPERS_DIR}/update_manager.sh" --advisories-json 2>/dev/null)
        case "$_adv_raw" in \[*\]) active_adv_json="$_adv_raw" ;; esac
    fi

    # CPU cores & RAM usage
    cpu_cores=$(awk '/^processor/ {c++} END {print (c>0 ? c : 1)}' /proc/cpuinfo 2>/dev/null)
    [ -z "$cpu_cores" ] && cpu_cores=1
    ram_info=$(awk '
        /^MemTotal:/ {t=$2}
        /^MemAvailable:/ {a=$2}
        /^MemFree:/ {f=$2}
        /^Buffers:/ {b=$2}
        /^Cached:/ {c=$2}
        END {
            if (t <= 0) { print "128|0"; exit }
            if (a <= 0) a = f + b + c
            pct = int(((t - a) * 100) / t)
            if (pct < 0) pct = 0
            if (pct > 100) pct = 100
            print int(t / 1024) "|" pct
        }
    ' /proc/meminfo 2>/dev/null)
    ram_tot_mb="${ram_info%%|*}"
    ram_used_pct="${ram_info#*|}"
    [ -z "$ram_tot_mb" ] && ram_tot_mb=128
    [ -z "$ram_used_pct" ] && ram_used_pct=0

    # Flash telemetry (total, free, and flash_used_pct)
    fl_info=$( (df -k /overlay 2>/dev/null || df -k / 2>/dev/null) | awk 'NR==2 {
        tot = $2 + 0; free = $4 + 0
        if (tot > 0) {
            tm = int((tot + 512) / 1024)
            fm = int((free + 512) / 1024)
            up = int(((tot - free) * 100) / tot)
            if (up < 0) up = 0; if (up > 100) up = 100
            print tm "|" fm "|" up
        }
    }')
    if [ -n "$fl_info" ]; then
        fl_tot_mb="${fl_info%%|*}"
        _fl_r="${fl_info#*|}"
        fl_free_mb="${_fl_r%%|*}"
        fl_used_pct="${_fl_r#*|}"
    else
        fl_tot_mb=16
        fl_free_mb=8
        fl_used_pct=50
    fi

    # Pause timer state (paused_until & paused_remaining)
    raw_pu=$(tr -dc '0-9' < /tmp/wgopilot_pause_until 2>/dev/null)
    paused_until=0
    paused_rem=0
    if [ -n "$raw_pu" ] && [ "$raw_pu" -gt "$now_s" ] 2>/dev/null; then
        paused_until="$raw_pu"
        paused_rem=$((raw_pu - now_s))
    fi

    # Captive portal timer state
    cp_act_bool="false"
    cp_rem=0
    cp_exp=0
    if [ -f "/tmp/wgopilot_captive.state" ]; then
        _cp_a=$(awk -F= '/^CAPTIVE_ACTIVE=/ {gsub(/["\r]/,"",$2); print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
        _cp_e=$(awk -F= '/^CAPTIVE_EXPIRES=/ {gsub(/[^0-9]/,"",$2); print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
        if [ "$_cp_a" = "1" ] && [ -n "$_cp_e" ] && [ "$_cp_e" -gt "$now_s" ] 2>/dev/null; then
            cp_act_bool="true"
            cp_exp="$_cp_e"
            cp_rem=$((_cp_e - now_s))
        fi
    fi
    if [ -f "/tmp/wgopilot_captive_portal_until" ]; then
        _cp_u=$(tr -dc '0-9' < /tmp/wgopilot_captive_portal_until 2>/dev/null)
        if [ -n "$_cp_u" ] && [ "$_cp_u" -gt "$now_s" ] 2>/dev/null; then
            cp_act_bool="true"
            cp_exp="$_cp_u"
            cp_rem=$((_cp_u - now_s))
        fi
    fi
    cp_until="$cp_exp"

    # Cached system drift (PID-locked async refresh when missing, atomic $$ temp file)
    drift_json='{"status":"ok","has_drift":false,"items":[],"issues":[]}'
    if [ -s "/tmp/wgopilot_drift.json" ]; then
        drift_json=$(tr -d '\r\n' < /tmp/wgopilot_drift.json 2>/dev/null)
        [ -z "$drift_json" ] && drift_json='{"status":"ok","has_drift":false,"items":[],"issues":[]}'
    else
        _dr_lock="/tmp/wgopilot_drift.refresh.lock.d"
        if [ -d "$_dr_lock" ]; then
            _dr_now=$(date +%s 2>/dev/null || echo 0)
            _dr_mt=$(wgp_file_mtime "$_dr_lock" 0)
            [ "$_dr_now" -gt 0 ] && [ $((_dr_now - _dr_mt)) -gt 60 ] && rm -rf "$_dr_lock" 2>/dev/null
        fi
        if mkdir "$_dr_lock" 2>/dev/null; then
            WGOPILOT_NO_TUI=1 sh -c 'export WGOPILOT_NO_TUI=1; trap "rm -rf \"$1\" /tmp/wgopilot_drift.json.tmp.$$ 2>/dev/null" EXIT INT TERM; if "$2" --check-drift --json > "/tmp/wgopilot_drift.json.tmp.$$" 2>/dev/null && [ -s "/tmp/wgopilot_drift.json.tmp.$$" ]; then mv -f "/tmp/wgopilot_drift.json.tmp.$$" /tmp/wgopilot_drift.json 2>/dev/null; fi' _ "$_dr_lock" "$WGOPILOT_BIN" </dev/null >/dev/null 2>&1 &
        fi
    fi
    if [ "$_c_PROVIDER_CONFIGURED" != "1" ] && [ "$conn_bool" != "true" ] && [ -z "$host" ]; then
        case "$drift_json" in
            *KILL_SWITCH_DRIFT*|*IPV6_POLICY_DRIFT*)
                drift_json=$(printf '%s\n' "$drift_json" | awk '
                    {
                        s = $0
                        idx = index(s, "\"items\":[")
                        if (idx == 0) { print s; next }
                        body = substr(s, idx + 9)
                        sub(/\][ \t]*\}[ \t]*$/, "", body)
                        out = ""
                        while (match(body, /\{[^{}]*\}/)) {
                            obj = substr(body, RSTART, RLENGTH)
                            body = substr(body, RSTART + RLENGTH)
                            if (obj !~ /"code":"(KILL_SWITCH_DRIFT|IPV6_POLICY_DRIFT)"/) {
                                out = (out == "" ? obj : out "," obj)
                            }
                        }
                        hd = (out == "" ? "false" : "true")
                        printf "{\"status\":\"ok\",\"has_drift\":%s,\"items\":[%s],\"issues\":[%s]}\n", hd, out, out
                    }')
                [ -z "$drift_json" ] && drift_json='{"status":"ok","has_drift":false,"items":[],"issues":[]}'
                ;;
        esac
    fi
    if [ ! -s "/tmp/wgopilot_settings.cache" ]; then
        _sc_lock="/tmp/wgopilot_settings.refresh.lock.d"
        if [ -d "$_sc_lock" ]; then
            _sc_now=$(date +%s 2>/dev/null || echo 0)
            _sc_mt=$(wgp_file_mtime "$_sc_lock" 0)
            [ "$_sc_now" -gt 0 ] && [ $((_sc_now - _sc_mt)) -gt 60 ] && rm -rf "$_sc_lock" 2>/dev/null
        fi
        if mkdir "$_sc_lock" 2>/dev/null; then
            _rpc_bg_run "settings_cache_warmup" nocache sh -c 'trap "rm -rf \"$1\" /tmp/wgopilot_settings.cache.tmp.$$ 2>/dev/null" EXIT INT TERM; if sh "$2/settings_api.sh" --get-json > "/tmp/wgopilot_settings.cache.tmp.$$" 2>/dev/null && [ -s "/tmp/wgopilot_settings.cache.tmp.$$" ]; then mv -f "/tmp/wgopilot_settings.cache.tmp.$$" /tmp/wgopilot_settings.cache 2>/dev/null; else exit 1; fi' _ "$_sc_lock" "$HELPERS_DIR"
        fi
    fi

    ap_bool="false"
    if grep -v '^[[:space:]]*#' /etc/crontabs/root 2>/dev/null | grep -q 'autopilot\.sh'; then
        pidof crond >/dev/null 2>&1 && ap_bool="true"
    fi
    sb_host=$(awk -F= '/^STANDBY_HOST=/ {gsub(/["\r]/,"",$2); print $2}' /tmp/wgopilot_standby.conf 2>/dev/null)
    sb_pubkey=$(awk -F= '/^STANDBY_PUBKEY=/ {gsub(/["\r]/,"",$2); print $2}' /tmp/wgopilot_standby.conf 2>/dev/null)
    sb_prof="$_c_STANDBY_PROFILE"
    [ -z "$sb_host" ] && sb_host="$sb_prof"
    sb_ready="false"
    if [ -n "$sb_host" ] && { [ -n "$sb_pubkey" ] || [ -n "$sb_prof" ]; }; then
        sb_ready="true"
    fi
    sb_pin="false"
    if [ "$_c_STANDBY_PINNED" = "1" ] || grep -q '^STANDBY_PINNED=1' /tmp/wgopilot_standby.conf 2>/dev/null || [ -n "$_c_STANDBY_PIN" ]; then
        sb_pin="true"
    fi
    wgsrv_bool="false"
    [ -d "/sys/class/net/wgserver" ] && wgsrv_bool="true"
    ovpnsrv_bool="false"
    { [ -d "/sys/class/net/tun_ovpnsrv" ] || [ -d "/sys/class/net/tun_ovpnsrv_tcp" ]; } && ovpnsrv_bool="true"
    ovpn_inst_bool="false"
    { [ -x "/usr/sbin/openvpn" ] || [ -x "/etc/init.d/openvpn" ]; } && ovpn_inst_bool="true"
    ovpn_act_prof="$_s_ACTIVE_OVPN_PROFILE"
    [ -z "$ovpn_act_prof" ] && ovpn_act_prof="$_c_OVPN_ACTIVE_PROFILE"
    awg_inst_bool="false"
    { [ -x "/usr/bin/awg" ] || [ -d "/sys/module/amneziawg" ]; } && awg_inst_bool="true"
    awg_act_bool="false"
    if [ -n "$prof" ] && [ -f "/etc/wgopilot/wg_config/${prof}.conf" ]; then
        grep -qiE '^[[:space:]]*(Jc|Jmin|Jmax|S1|S2|H1|H2|H3|H4)[[:space:]]*=' "/etc/wgopilot/wg_config/${prof}.conf" 2>/dev/null && awg_act_bool="true"
    fi
    act_proto="wg"
    if [ "$ovpn_act_bool" = "true" ]; then act_proto="ovpn"; elif [ "$awg_act_bool" = "true" ]; then act_proto="awg"; fi

    lk_bool="false"
    _rpc_is_locked && lk_bool="true"
    dbg_bool="false"
    dbg_req_id=""
    if [ -f "/tmp/wgopilot_debug.active" ]; then
        dbg_bool="true"
        dbg_req_id=$(awk -F= '$1=="REQ_ID"{print $2; exit}' /tmp/wgopilot_debug.active 2>/dev/null | tr -cd 'A-Z0-9-')
        [ -z "$dbg_req_id" ] && [ -f "/tmp/wgopilot_debug_req_id" ] && dbg_req_id=$(head -n1 /tmp/wgopilot_debug_req_id 2>/dev/null | tr -cd 'A-Z0-9-')
    fi
    rg_bool="false"
    [ "$_c_REMOTE_GUARD_ENABLED" = "1" ] && rg_bool="true"
    disc_bool="false"
    [ "$_c_DISCREET_MODE" = "1" ] && disc_bool="true"
    stl_ack_bool="false"
    case "$_c_STEALTH_ACK" in
        1|[Tt][Rr][Uu][Ee]|[Oo][Nn]|[Yy][Ee][Ss]) stl_ack_bool="true" ;;
    esac
    stl_bool="false"
    [ "$_c_STEALTH_MODE" = "1" ] && stl_bool="true"
    doh_bool="false"
    [ "$_c_DOH_BOOTSTRAP" = "1" ] && doh_bool="true"
    dur_bool="false"
    [ "$_c_DURESS_ENABLED" = "1" ] && dur_bool="true"
    dur_ssh_bool="false"
    [ "$_c_DURESS_SSH_ENABLED" = "1" ] && dur_ssh_bool="true"
    dur_chg_bool="true"
    [ "$_c_DURESS_SYNC_ONLY_CHANGED" = "0" ] && dur_chg_bool="false"
    isl_bool="false"
    [ "$_c_SERVER_ISOLATE_LAN" = "1" ] && isl_bool="true"

    site_lbl="$_c_SITE_LABEL"
    dns_sh="${_c_DNS_SHIELD_MODE:-off}"
    flt_sc="${_c_FLIGHT_SCHEDULE_MODE:-off}"
    dur_btn="${_c_DURESS_BTN_MODE:-off}"
    dur_ch="$_c_DURESS_CHANNELS"
    dur_sc="${_c_DURESS_SYNC_SCHEDULE:-off}"
    dur_tm="$_c_DURESS_LAST_SYNC_TIME"
    cbg_md="${_c_COLD_BOOT_GUARD:-off}"
    boot_dm_bool="false"
    boot_dm_rem=0
    if [ -f "/tmp/wgopilot_deadman_boot.pid" ] && [ ! -f "/tmp/wgopilot_boot_confirmed" ]; then
        _bd_exp=$(tr -dc '0-9' < /tmp/wgopilot_deadman_boot.expires 2>/dev/null)
        _bd_rem=0
        if [ -n "$_bd_exp" ] && [ "$_bd_exp" -ge 1000000000 ] 2>/dev/null; then
            _bd_rem=$((_bd_exp - now_s))
        else
            _bd_up=$(awk '{print int($1)}' /proc/uptime 2>/dev/null)
            [ -z "$_bd_up" ] && _bd_up=0
            if [ -n "$_bd_exp" ] && [ "$_bd_exp" -gt 0 ] 2>/dev/null; then
                _bd_rem=$((_bd_exp - _bd_up))
            else
                _bd_rem=$((600 - _bd_up))
            fi
        fi
        if [ "$_bd_rem" -gt 0 ] 2>/dev/null; then
            boot_dm_bool="true"
            boot_dm_rem="$_bd_rem"
        fi
    fi
    dca_json="null"
    if [ -s "/tmp/wgopilot_usage/data_cap_alert.state" ]; then
        _dca_ln=$(head -n 1 /tmp/wgopilot_usage/data_cap_alert.state 2>/dev/null | tr -d '\r')
        if [ -n "$_dca_ln" ]; then
            dca_json=$(printf '%s\n' "$_dca_ln" | awk -F'|' '
                function j(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                NF >= 3 {
                    printf "{\"active\":true,\"pct\":%d,\"used_gb\":\"%s\",\"cap_gb\":\"%s\"}\n", ($1 + 0), j($2), j($3)
                }
            ')
            [ -z "$dca_json" ] && dca_json="null"
        fi
    fi
    dom_bp="${_c_DOMESTIC_BYPASS_COUNTRY:-off}"
    wmac_m="${_c_WAN_MAC_MODE:-default}"
    wmac_c="$_c_WAN_MAC_CURRENT"
    wmac_o="$_c_ORIG_WAN_MAC"
    wan_if="${_c_WAN_INTERFACE:-auto}"
    awg_pr="${_c_AWG_PRESET:-off}"
    ka_val=$(printf '%s' "${_c_KEEPALIVE:-25}" | tr -dc '0-9'); [ -z "$ka_val" ] && ka_val=25
    flt_pr="${_c_FLIGHT_PRESET:-standard}"
    tun_proto="$_c_TUNNEL_PROTOCOL"
    if [ -z "$tun_proto" ]; then
        [ "$ovpn_act_bool" = "true" ] && tun_proto="openvpn_udp" || tun_proto="wireguard"
    fi
    ovpn_fb_bool="false"
    [ "$_c_OVPN_STEALTH_FALLBACK" = "1" ] && ovpn_fb_bool="true"
    time_fmt="${_c_TIME_FORMAT:-24h}"

    ap_adv_json='{"active":false}'
    _adv_file=""
    if [ -f "/tmp/autopilot_advisory.last" ] && [ ! -f "/tmp/autopilot_advisory.dismissed" ]; then
        _adv_file="/tmp/autopilot_advisory.last"
    elif [ -f "/tmp/autopilot_recovered.last" ] && [ ! -f "/tmp/autopilot_recovered.dismissed" ]; then
        _adv_file="/tmp/autopilot_recovered.last"
    fi
    if [ -n "$_adv_file" ]; then
        _adv_line=$(head -n 1 "$_adv_file" 2>/dev/null | tr -d '\r')
        if [ -n "$_adv_line" ]; then
            ap_adv_json=$(printf '%s\n' "$_adv_line" | awk -v now="$now_s" '
                function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); return s }
                BEGIN { FS="|" }
                {
                    if (NF < 4) { print "{\"active\":false}"; exit }
                    ep = $1 + 0; code = $2; tgt = $3; rsn = $4; cnt = (NF >= 5 ? $5 + 0 : 1)
                    gsub(/^[ \t]+|[ \t]+$/, "", code); gsub(/^[ \t]+|[ \t]+$/, "", tgt); gsub(/^[ \t]+|[ \t]+$/, "", rsn)
                    if (cnt <= 0) cnt = 1
                    age = (ep > 0 && now >= ep) ? (now - ep) : 0
                    is_rec = (code == "HEALED" || code == "CONF_RESTORED" || code == "WAN_OUTAGE")
                    max_a = is_rec ? 1800 : 3600
                    if (age > max_a) { print "{\"active\":false}"; exit }
                    st = "retrying"
                    if (is_rec) {
                        st = "recovered"
                    } else if (code == "POOL_REFRESH") {
                        st = "info"
                    } else if (code == "STANDBY_SWAP" || code == "FAILOVER_GATE" || code == "STEALTH_FALLBACK" || code == "OVPN_FAILOVER" || code == "OVPN_RESTARTED") {
                        st = "rerouted"
                    }
                    printf "{\"active\":true,\"state\":\"%s\",\"code\":\"%s\",\"target\":\"%s\",\"reason\":\"%s\",\"count\":%d,\"age_seconds\":%d,\"timestamp\":%d}\n", st, j(code), j(tgt), j(rsn), cnt, age, ep
                }
            ')
            [ -z "$ap_adv_json" ] && ap_adv_json='{"active":false}'
        fi
    fi

    last_ap_ev=""
    last_ap_age=-1
    ap_tl_json="[]"
    if [ -s "/tmp/vpn_autopilot.log" ]; then
        _tl_raw=$(tail -n 8 /tmp/vpn_autopilot.log 2>/dev/null | awk -v now="$now_s" '
            function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); gsub(/\t/, "\\t", s); return s }
            {
                sub(/\r$/, "")
                gsub(/^[ \t]+|[ \t]+$/, "")
                if (length($0) > 0) lines[++n] = $0
            }
            END {
                if (n == 0) exit
                out = ""
                first_raw = ""
                first_ts = 0
                for (i = n; i >= 1; i--) {
                    ln = lines[i]
                    nf = split(ln, p, "|")
                    ts = p[1] + 0
                    if (nf >= 5 && p[2] ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]/) {
                        code = p[3]; tgt = p[4]; msg = p[5]
                    } else {
                        code = p[2]; tgt = p[3]; msg = p[4]
                    }
                    if (code == "") code = "INFO"
                    uc = toupper(code)
                    et = "info"
                    if (uc ~ /CONNECT|ONLINE|UP|PEER_CONNECTED/) et = "connected"
                    else if (uc ~ /FAILOVER_FAIL|EXHAUSTED|DRILL_FAIL|ROLLBACK|WARN/) et = "error"
                    else if (uc ~ /FAILOVER|SWAP|DIVERT|STEALTH_FALLBACK/) et = "failover"
                    else if (uc ~ /HEAL|RESTARTED|RESTORED|WAN_OUTAGE|CLOCK_SYNC/) et = "healed"
                    else if (uc ~ /KILL_SWITCH|SEAL|CABIN|BOOT_GUARD/) et = "seal"
                    disp = (length(msg) > 0) ? (length(tgt) > 0 ? tgt ": " msg : msg) : ln
                    if (i == n) { first_raw = ln; first_ts = ts }
                    item = sprintf("{\"raw\":\"%s\",\"ts\":%d,\"type\":\"%s\",\"message\":\"%s\"}", j(ln), ts, et, j(disp))
                    out = (out == "" ? item : out "," item)
                }
                age = -1
                if (first_ts > 0) { age = now - first_ts; if (age < 0) age = 0 }
                printf "%d\n[%s]\n%s\n", age, out, first_raw
            }
        ')
        if [ -n "$_tl_raw" ]; then
            last_ap_age=$(printf '%s\n' "$_tl_raw" | sed -n '1p')
            ap_tl_json=$(printf '%s\n' "$_tl_raw" | sed -n '2p')
            last_ap_ev=$(printf '%s\n' "$_tl_raw" | sed -n '3p')
        fi
    fi

    rec_raw="$_c_RECENT_DESTINATIONS"
    rec_json="[]"
    if [ -n "$rec_raw" ]; then
        rec_json=$(printf '%s' "$rec_raw" | awk -v prov="$prov_lc" '
            BEGIN { RS="[;,]"; out=""; n=0; pfilt=tolower(prov) }
            {
                gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "")
                if (length($0) == 0) next
                nf = split($0, fp, "^")
                eprov = (nf >= 3 ? tolower(fp[3]) : "")
                gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", eprov)
                if (pfilt != "" && eprov != "" && eprov != pfilt) next
                tgt = fp[1]
                gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", tgt)
                if (length(tgt) > 0 && n < 8) {
                    k = tolower(tgt)
                    if (!seen[k]) {
                        seen[k] = 1
                        gsub(/\\/, "\\\\", tgt); gsub(/"/, "\\\"", tgt)
                        if (n > 0) out = out ","
                        out = out "\"" tgt "\""
                        n++
                    }
                }
            }
            END { print "[" out "]" }
        ')
    fi

    has_v_creds="false"
    if [ -n "$prov_lc" ] && { [ -f "/etc/wgopilot/vault/${prov_lc}.enc" ] || [ -f "/etc/wgopilot/vault/${prov_lc}.key" ] || [ -f "/etc/wgopilot/vault/${prov_lc}_token.enc" ] || [ -f "/etc/wgopilot/vault/ovpn_${prov_lc}_user.enc" ]; }; then
        has_v_creds="true"
    fi
    wg_c_cnt=$(find /etc/wgopilot/wg_config -type f -name '*.conf' ! -path '*/standby/*' ! -path '*/inbound_server/*' 2>/dev/null | wc -l | tr -dc '0-9')
    wg_c_cnt=${wg_c_cnt:-0}
    ov_c_cnt=$(find /etc/wgopilot/ovpn_config -type f -name '*.ovpn' 2>/dev/null | wc -l | tr -dc '0-9')
    ov_c_cnt=${ov_c_cnt:-0}
    has_init_gate="false"
    if [ "$conn_bool" = "true" ] || [ "$wgsrv_bool" = "true" ] || [ "$_c_SERVER_ENABLED" = "1" ] || [ -n "$endpoint" ] || [ -n "$host" ] || [ -n "$prof" ] || [ "$_c_FIRST_FLIGHT_READY" = "1" ]; then
        has_init_gate="true"
    fi

    cfg_bool="false"
    if [ "$conn_bool" = "true" ] || [ "$wgsrv_bool" = "true" ] || [ "$_c_SERVER_ENABLED" = "1" ] || [ "$has_v_creds" = "true" ] || [ "$wg_c_cnt" -gt 0 ] || [ "$ov_c_cnt" -gt 0 ]; then
        cfg_bool="true"
    fi
    prov_cfg_bool="false"
    if [ "$_c_PROVIDER_CONFIGURED" = "1" ] || [ "$has_v_creds" = "true" ] || [ "$conn_bool" = "true" ]; then
        prov_cfg_bool="true"
    fi
    out_prov="$raw_prov"
    out_act_prov="$act_prov"
    if [ "$prov_cfg_bool" = "true" ]; then
        [ -z "$out_prov" ] && out_prov="$prov"
        [ -z "$out_act_prov" ] && out_act_prov="$out_prov"
    fi
    auto_conn_bool="true"
    [ "$_c_AUTO_CONNECT" = "0" ] && auto_conn_bool="false"
    clk_sync_md="${_c_CLOCK_SYNC_MODE:-auto_https}"
    ipv6_md="${_c_IPV6_MODE:-block}"
    raw_dns_v="${_c_DNS:-$_c_CUSTOM_DNS}"
    dns_md="provider"
    case "$_c_DNS_PROFILE" in
        [Cc][Uu][Ss][Tt][Oo][Mm]) dns_md="custom" ;;
        *)
            case "$raw_dns_v" in
                1.1.1.1*|1.0.0.1*) dns_md="cloudflare" ;;
                9.9.9.9*|149.112.112.112*) dns_md="quad9" ;;
            esac
            ;;
    esac
    dns_hijack_bool="false"
    case "$_c_DNS_HIJACK" in
        1|[Tt][Rr][Uu][Ee]|[Oo][Nn]|[Yy][Ee][Ss]) dns_hijack_bool="true" ;;
    esac
    wan_online_bool="true"
    if [ "$conn_bool" != "true" ]; then
        _wo_iface=""
        _wo_dev=""
        if [ -n "$wan_if" ] && [ "$wan_if" != "auto" ]; then
            _wo_iface="$wan_if"
            [ -d "/sys/class/net/${wan_if}" ] && _wo_dev="$wan_if"
        else
            _wo_dev=$(ip route show default 2>/dev/null | awk -v ig="${eff_iface}|wgopilot|tun_ovpn|wgserver|lo|br-lan" '
                {
                    d=""
                    for (i=1; i<=NF; i++) if ($i=="dev") { d=$(i+1); break }
                    if (d != "" && d !~ ("^(" ig ")$")) { print d; exit }
                }')
            case "$_wo_dev" in
                pppoe-*) _wo_iface="${_wo_dev#pppoe-}" ;;
            esac
            if [ -z "$_wo_iface" ] && [ -n "$_wo_dev" ]; then
                _wo_iface=$(uci show network 2>/dev/null | awk -v d="$_wo_dev" -F'=' '
                    $1 ~ /\.(device|ifname)$/ {
                        v=$2; gsub(/[\047" \t]/, "", v)
                        if (v == d) { split($1, p, "."); print p[2]; exit }
                    }')
            fi
            if [ -z "$_wo_iface" ]; then
                for _wc in wan wwan wanb modem; do
                    if uci -q get "network.${_wc}" >/dev/null 2>&1; then
                        _wo_iface="$_wc"
                        break
                    fi
                done
            fi
        fi
        [ -z "$_wo_iface" ] && _wo_iface="wan"
        if [ -z "$_wo_dev" ]; then
            _wo_dev=$(uci -q get "network.${_wo_iface}.device" 2>/dev/null || uci -q get "network.${_wo_iface}.ifname" 2>/dev/null)
            _wo_dev="${_wo_dev%% *}"
        fi
        _wo_proto=$(uci -q get "network.${_wo_iface}.proto" 2>/dev/null)
        if [ "$_wo_proto" = "pppoe" ] && [ ! -d "/sys/class/net/pppoe-${_wo_iface}" ]; then
            wan_online_bool="false"
        elif [ -n "$_wo_dev" ] && [ -d "/sys/class/net/${_wo_dev}" ]; then
            read -r _w_car < "/sys/class/net/${_wo_dev}/carrier" 2>/dev/null || _w_car=""
            read -r _w_oper < "/sys/class/net/${_wo_dev}/operstate" 2>/dev/null || _w_oper=""
            case "$_w_oper" in [Dd][Oo][Ww][Nn]) _w_oper="down" ;; esac
            if [ "$_w_car" = "0" ] || [ "$_w_oper" = "down" ]; then
                wan_online_bool="false"
            fi
        fi
    fi
    conf_mtime=0
    if [ -f "$_cfg_file" ]; then
        conf_mtime=$(wgp_file_mtime "$_cfg_file" 0)
        [ -z "$conf_mtime" ] && conf_mtime=0
    fi

    _rc_sync="${_c_REMOTE_CATALOG_SYNC:-manual}"
    _p_meta_json=$(_rpc_discover_providers_json)
    [ -z "$_p_meta_json" ] && _p_meta_json="[]"
    _p_cat_json="null"
    if [ -s "/etc/wgopilot/provider_catalog.json" ]; then
        _p_cat_raw=$(tr -d '\r\n' < /etc/wgopilot/provider_catalog.json 2>/dev/null)
        case "$_p_cat_raw" in \{*\}) _p_cat_json="$_p_cat_raw" ;; esac
    fi

    gl_vpn_bool="false"
    if [ -d "/sys/class/net/wgclient1" ] || [ -d "/sys/class/net/wgclient" ] || ls -d /sys/class/net/wgclient* >/dev/null 2>&1; then
        gl_vpn_bool="true"
    elif [ -f "/etc/config/wireguard" ] && grep -qE '^[[:space:]]*(config[[:space:]]+['\''"]?(peers?|wireguard_peers)['\''"]?|option[[:space:]]+(private_key|public_key|end_point|endpoint)[[:space:]]+['\''"]?[^'\''"[:space:]]+)' /etc/config/wireguard 2>/dev/null; then
        gl_vpn_bool="true"
    fi

    printf '{"status":"ok","version":"%s","openwrt_version":"%s","latest_version":"%s","update_available":%s,"auto_update":%s,"advisories_enabled":%s,"active_advisories":%s,"update_last_checked":"%s","update_rolled_back":%s,"last_update_status":"%s","last_update_error":"%s","last_update_cause":"%s","last_update_recommendation":"%s","last_update_fix_desc":"%s","connected":%s,"interface":"%s","provider":"%s","provider_configured":%s,"active_provider":"%s","auto_connect":%s,"clock_sync_mode":"%s","ipv6_mode":"%s","dns_mode":"%s","dns_hijack":%s,"wan_online":%s,"location":"%s","city":"%s","hostname":"%s","profile":"%s","endpoint":"%s","external_ip":"%s","internal_ip":"%s","lan_ip":"%s","handshake_age_seconds":%s,"transfer_rx_bytes":%s,"transfer_tx_bytes":%s,"kill_switch":%s,"kill_switch_configured":%s,"system_drift":%s,"autopilot_advisory":%s,"last_autopilot_event":"%s","last_autopilot_event_age_s":%s,"autopilot_timeline":%s,"gate_select":"%s","gate_select_display":"%s","supports_pools":%s,"server_group":"%s","autopilot_enabled":%s,"standby_ready":%s,"standby_pinned":%s,"standby_host":"%s","wg_server_active":%s,"ovpn_server_active":%s,"ovpn_installed":%s,"ovpn_active":%s,"ovpn_active_profile":"%s","amnezia_installed":%s,"amnezia_active":%s,"active_protocol":"%s","cpu_load_pct":0,"ram_used_pct":%s,"max_ram_pct":%s,"load_threshold":%s,"latency_ms":0,"locked":%s,"debug_active":%s,"debug_req_id":"%s","board":"%s","router_hostname":"%s","site_label":"%s","discreet_mode":%s,"stealth_ack":%s,"stealth_mode":%s,"doh_bootstrap":%s,"dns_shield_mode":"%s","flight_schedule_mode":"%s","duress_enabled":%s,"duress_ssh_enabled":%s,"duress_button_mode":"%s","duress_channels":"%s","duress_sync_schedule":"%s","duress_sync_only_changed":%s,"duress_last_sync_time":"%s","cold_boot_guard":"%s","boot_deadman_active":%s,"boot_deadman_remaining":%s,"data_cap_alert":%s,"server_isolate_lan":%s,"domestic_bypass":"%s","wan_mac_mode":"%s","wan_mac_current":"%s","wan_mac_orig":"%s","captive_portal_active":%s,"captive_portal_remaining":%s,"captive_portal_expires":%s,"captive_portal_until":%s,"keepalive":%s,"flight_preset":"%s","tunnel_protocol":"%s","ovpn_stealth_fallback":%s,"time_format":"%s","wan_interface":"%s","awg_preset":"%s","idle_lock_minutes":%s,"mtu":%s,"mtu_fix":%s,"remote_guard_enabled":%s,"ram_total_mb":%s,"cpu_cores":%s,"flash_total_mb":%s,"flash_free_mb":%s,"flash_used_pct":%s,"conf_mtime":%s,"recent_destinations":%s,"paused_until":%s,"paused_remaining":%s,"has_vault_creds":%s,"wg_conf_count":%s,"ovpn_conf_count":%s,"has_initial_gate":%s,"remote_catalog_sync":"%s","providers":%s,"provider_catalog":%s,"glinet_vpn_detected":%s,"configured":%s}\n' \
        "$(jesc "$cur_ver")" "$(jesc "$owrt_ver")" "$(jesc "$lat_ver")" "$upd_avail_bool" "$au_bool" "$adv_en_bool" "$active_adv_json" "$(jesc "$upd_chk")" "$upd_rb_bool" "$(jesc "$upd_st")" "$(jesc "$upd_err")" "$(jesc "$upd_cause")" "$(jesc "$upd_rec")" "$(jesc "$upd_fix")" \
        "$conn_bool" "$(jesc "$eff_iface")" "$(jesc "$out_prov")" "$prov_cfg_bool" "$(jesc "$out_act_prov")" "$auto_conn_bool" "$(jesc "$clk_sync_md")" "$(jesc "$ipv6_md")" "$(jesc "$dns_md")" "$dns_hijack_bool" "$wan_online_bool" "$(jesc "$loc")" "$(jesc "$city")" "$(jesc "$host")" "$(jesc "$prof")" "$(jesc "$endpoint")" "$(jesc "$ext_ip")" "$(jesc "$int_ip")" "$(jesc "$lan_ip")" \
        "${hs_age:-0}" "${rx_b:-0}" "${tx_b:-0}" "$ks_bool" "$ks_cfg_bool" "$drift_json" "$ap_adv_json" "$(jesc "$last_ap_ev")" "${last_ap_age:--1}" "$ap_tl_json" "$(jesc "$gate")" "$(jesc "$gate_disp")" "$sup_pools" "$(jesc "$grp")" \
        "$ap_bool" "$sb_ready" "$sb_pin" "$(jesc "$sb_host")" "$wgsrv_bool" "$ovpnsrv_bool" "$ovpn_inst_bool" "$ovpn_act_bool" "$(jesc "$ovpn_act_prof")" "$awg_inst_bool" "$awg_act_bool" "$(jesc "$act_proto")" \
        "${ram_used_pct:-0}" "${max_ram:-80}" "${lt:-80}" "$lk_bool" "$dbg_bool" "$(jesc "$dbg_req_id")" "$(jesc "$board")" "$(jesc "$rhost")" "$(jesc "$site_lbl")" \
        "$disc_bool" "$stl_ack_bool" "$stl_bool" "$doh_bool" "$(jesc "$dns_sh")" "$(jesc "$flt_sc")" "$dur_bool" "$dur_ssh_bool" "$(jesc "$dur_btn")" "$(jesc "$dur_ch")" "$(jesc "$dur_sc")" "$dur_chg_bool" "$(jesc "$dur_tm")" \
        "$(jesc "$cbg_md")" "$boot_dm_bool" "${boot_dm_rem:-0}" "$dca_json" "$isl_bool" "$(jesc "$dom_bp")" "$(jesc "$wmac_m")" "$(jesc "$wmac_c")" "$(jesc "$wmac_o")" "$cp_act_bool" "${cp_rem:-0}" "${cp_exp:-0}" "${cp_until:-0}" "${ka_val:-25}" "$(jesc "$flt_pr")" "$(jesc "$tun_proto")" "$ovpn_fb_bool" "$(jesc "$time_fmt")" "$(jesc "$wan_if")" "$(jesc "$awg_pr")" "${idle_lk:-15}" \
        "${mtu:-1350}" "$mtu_fix_bool" "$rg_bool" "${ram_tot_mb:-128}" "${cpu_cores:-1}" "${fl_tot_mb:-16}" "${fl_free_mb:-8}" "${fl_used_pct:-50}" "$conf_mtime" "$rec_json" "${paused_until:-0}" "${paused_rem:-0}" "$has_v_creds" "$wg_c_cnt" "$ov_c_cnt" "$has_init_gate" "$(jesc "$_rc_sync")" "$_p_meta_json" "$_p_cat_json" "$gl_vpn_bool" "$cfg_bool"
}

case "$1" in
    list)
        cat << 'EOF'
{"ping":{},"getStatus":{},"getDestinations":{"provider":"str"},"getCityServers":{"city":"str"},"getConfigs":{},"viewConfig":{"filename":"str","verify":false},"getSplitTunnel":{},"getServicePresets":{},"discoverAppDomains":{"query":"str"},"getDiagnostics":{"type":"str","lines":32},"getSettings":{},"getBackups":{},"getServerStatus":{},"getNotifications":{},"getPortForward":{},"getNetworkInterfaces":{},"getConflicts":{},"getUsage":{},"getAutopilot":{},"getStandby":{},"getFirewall":{},"getCron":{},"getVaultStatus":{},"getUciChecklist":{},"getAliases":{},"getHelp":{"topic":"str"},"getDeals":{},"getNotes":{"topic":"str"},"listNotes":{},"getWorkloadAudit":{"profile":"str"},"inspectDeviceConnections":{"ip":"str"},"getHealthCard":{},"getMetrics":{},"getComplianceReport":{},"getDebugStatus":{},"getOvpnStatus":{},"getUpdateStatus":{},"getSystemDrift":{},"getDashboardBatch":{},"getMaintenanceStatus":{},"getNotificationSettings":{},"getBackupList":{},"getUsageStats":{},"getLanguagePack":{},"getCensorshipStatus":{},"getCapsuleChannels":{},"getWanUplinks":{},"getCoverAuditLog":{},"getProviderCatalog":{},"syncRemoteCatalogs":{},"toggleTunnel":{"action":"str"},"cycleGateSelect":{},"setGateSelect":{"mode":"str","skip_sync":false},"switchDestination":{"target":"str","rotate":false},"toggleStandbyConfig":{"filename":"str","enabled":true},"importConfig":{"filename":"str","content":"str","provider":"str"},"exportConfig":{"filename":"str"},"deleteConfig":{"filename":"str"},"saveServerConfig":{"hostname":"str","ip":"str","pubkey":"str","city":"str"},"activateConfig":{"filename":"str"},"manageOvpnPackage":{"action":"str","async":false,"purge_data":"str"},"saveOvpnCredentials":{"provider":"str","username":"str","password":"str"},"deleteOvpnCredentials":{"provider":"str"},"importOvpnProfile":{"filename":"str","content":"str","provider":"str"},"deleteOvpnProfile":{"filename":"str"},"activateOvpnProfile":{"filename":"str","profile":"str","protocol":"str","action":"str"},"setTunnelProtocol":{"protocol":"str","stealth_fallback":"str","profile":"str"},"addDeviceBypass":{"ip":"str","name":"str"},"removeDeviceBypass":{"ip":"str"},"setDeviceName":{"mac":"str","ip":"str","target":"str","name":"str"},"addServicePreset":{"service":"str"},"saveServicePreset":{"key":"str","icon":"str","title":"str","domains":"str","tree_json":"str","selected_domains":"str","unselected_domains":"str","apply_domains":"str","base_mtime":32},"resetServicePresets":{},"clearDeviceBypasses":{},"clearNetworkBypasses":{},"resyncBypassRules":{},"addDomainBypass":{"domain":"str"},"removeDomainBypass":{"domain":"str"},"clearDomainBypasses":{},"testDomainBypass":{"domain":"str"},"installDnsmasqFull":{"async":false},"setSetting":{"key":"str","value":"str"},"setSettings":{"settings":{},"pairs":[]},"toggleKillSwitch":{},"setKillSwitch":{"enabled":true},"runSpeedtest":{},"runLeakTest":{},"createBackup":{},"downloadBackup":{"filename":"str","passphrase":"str"},"restoreBackup":{"filename":"str","passphrase":"str"},"uploadBackup":{"filename":"str","data_b64":"str","passphrase":"str"},"deleteBackup":{"filename":"str"},"toggleServer":{"protocol":"str"},"testInboundDoors":{},"configureServer":{"routing":"str","client_dns":"str","keepalive":"str","custom_endpoint":"str","port":"str","ddns_enabled":false,"ddns_provider":"str","ddns_domain":"str","ddns_token":"str"},"getClientConf":{"name":"str","format":"str"},"addServerClient":{"name":"str","remote_subnet":"str","expire_days":"str"},"removeServerClient":{"name":"str"},"renameServerClient":{"old_name":"str","new_name":"str"},"toggleServerClient":{"name":"str","mode":"str"},"updateServerClient":{"name":"str","remote_subnet":"str","expire_days":"str"},"saveNotifications":{"enabled":false,"service":"str","ntfy_topic":"str","ntfy_server":"str","discord_webhook":"str","telegram_bot_token":"str","telegram_chat_id":"str","generic_url":"str","smtp_host":"str","smtp_port":"str","smtp_security":"str","smtp_from":"str","smtp_to":"str","smtp_user":"str","smtp_pass":"str","deadman_enabled":false,"deadman_url":"str","throttle_minutes":32,"wan_down_threshold_min":32,"key_age_days":32,"notify_peer_connect":"str","peer_connect":"str","peer_enabled":false,"peer_service":"str","peer_ntfy_topic":"str","peer_ntfy_server":"str","peer_discord_webhook":"str","peer_telegram_bot_token":"str","peer_telegram_chat_id":"str","peer_generic_url":"str","peer_smtp_to":"str","peer_deadman_enabled":false,"peer_deadman_url":"str","base_mtime":32},"testNotification":{},"testPeerNotifications":{},"installSmtpEngine":{"async":false},"shredSmtpCredentials":{"uninstall_pkg":false},"sendSupportEmail":{"to_email":"str","user_note":"str"},"syncDdnsEndpoint":{},"updateDdns":{},"rotateKeysNow":{},"setPortForward":{"enabled":false},"setPortForwardTarget":{"target_ip":"str","target_port":"str"},"addInterfaceBypass":{"interface":"str","device":"str"},"removeInterfaceBypass":{"device":"str"},"setDoubleHop":{"enabled":true},"resetUsage":{},"setAutopilot":{"enabled":true,"dismiss_advisory":true,"dismiss_data_cap":true},"dismissAdvisory":{"id":"str"},"standbySwap":{},"standbyRefresh":{},"pinStandby":{"target":"str","ip":"str","pubkey":"str","port":"str"},"unpinStandby":{},"firewallRepair":{"rebuild":true},"restartNetwork":{},"rebuildCache":{},"syncAirports":{},"setCronSchedule":{"job":"str","schedule":"str"},"runRepairWizard":{},"runLatencyBenchmark":{},"setAlias":{"alias":"str","city":"str","country":"str"},"removeAlias":{"alias":"str"},"saveNote":{"topic":"str","note":"str","base_mtime":32},"renameNote":{"old_topic":"str","new_topic":"str"},"deleteNote":{"topic":"str"},"applyWorkloadProfile":{"profile":"str"},"resetWorkloadProfile":{},"runBottleneckAnalysis":{},"probePathMtu":{},"runDnsRace":{},"addCustomDns":{"label":"str","ip":"str"},"removeCustomDns":{"ip":"str"},"startDebugTrace":{"code":"str"},"stopDebugTrace":{},"clearRecentDestinations":{},"vaultAction":{"action":"str","provider":"str","secret":"str","value":"str","sync_configs":"str"},"runSelfAnalyzer":{},"applySelfAnalyzerFix":{"fix_id":"str"},"skipSelfAnalyzerFix":{"fix_id":"str","reason":"str"},"pruneLogs":{"retention":"str","target":"str"},"cleanupReports":{},"saveRemoteGuard":{"enabled":"str","fallback_port":"str","upnp":"str","mesh_mode":"str","mesh_failover":"str","primary_port":"str"},"manageMeshPackage":{"pkg":"str","action":"str","async":false},"checkUpdate":{},"runUpdate":{"async":false},"fixAndRetryUpdate":{},"setAutoUpdate":{"enabled":true},"clearUpdateError":{},"repairSystemDrift":{},"adoptSystemDrift":{},"pauseVpn":{"minutes":32},"resumeVpn":{},"saveEditedConfig":{"filename":"str","new_filename":"str","keep_old":true,"content":"str","base_mtime":32},"setLanguage":{"lang":"str","pack_json":"str"},"acknowledgeStealthBriefing":{"ack":"str"},"setStealthPreset":{"enabled":"str"},"syncClockHttps":{},"installAmneziaWg":{"async":false},"uninstallAmneziaWg":{"async":false},"setDnsShield":{"mode":"str","custom_url":"str"},"setFlightSchedule":{"mode":"str","start_hour":"str","end_hour":"str"},"sendWakeOnLan":{"mac":"str","ip":"str"},"setDevicePolicy":{"ip":"str","policy":"str","name":"str"},"emergencyClearCredentials":{"confirm":"str"},"createTravelCapsule":{"passphrase":"str"},"dispatchTravelCapsule":{"channels":"str"},"restoreTravelCapsule":{"data_b64":"str","passphrase":"str"},"uninstallAfterCapsule":{"confirm":"str","ack_download":"str","ack_notify":"str"},"configureDuressPassword":{"enabled":"str","duress_pass":"str","admin_pass":"str","capsule_pass":"str","channels":"str","sync_schedule":"str","sync_only_changed":"str","ssh_enabled":"str","ssh_duress_pass":"str","button_mode":"str"},"testDuressPassword":{"candidate_pass":"str"},"runPeriodicCapsuleSync":{"download_copy":"str"},"setPhysicalButtonTrigger":{"mode":"str"},"setGuestLanIsolation":{"enabled":"str","use_port_443":"str"},"setDomesticBypass":{"country":"str"},"setWanMacPrivacy":{"mode":"str"},"captivePortalAssist":{"action":"str","minutes":32},"setWanUplink":{"interface":"str"},"applyAwgPreset":{"preset":"str","custom_params":"str","warp_name":"str","warp_port":"str","warp_connect":"str"},"setColdBootGuard":{"mode":"str","action":"str"},"verifyCoverUnlock":{"keyword":"str"},"setCoverUnlockKey":{"keyword":"str"},"clearCoverAuditLog":{},"sendCoverAuditLog":{"target":"str"},"lockCoverView":{},"testLed":{"led":"str"},"importGlinetVpn":{},"disableGlinetVpn":{},"getAsyncJobStatus":{"job_id":"str"}}
EOF
        ;;
    call)
        trap '_rpc_cleanup_tmps' EXIT INT TERM HUP
        input="{}"
        if [ ! -t 0 ]; then
            _in_raw=$(cat 2>/dev/null)
            [ -n "$_in_raw" ] && input="$_in_raw"
        fi
        _rpc_validate_args "$2" || exit 0
        case "$2" in
            # ---- Core Telemetry, Drift, Pause/Resume & Compatibility Aliases ----
            ping)
                printf '{"status":"ok","time":"%s"}\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
                ;;
            getStatus|getDashboardBatch)
                _rpc_emit_status
                ;;
            getMaintenanceStatus)
                _ms_ap=$(_rpc_exec_json '{"status":"error"}' sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot-json)
                case "$_ms_ap" in
                    *'"status":"ok"'*)
                        case "$_ms_ap" in
                            *'"tod_rotation_schedule":'*) ;;
                            *)
                                _ms_tod=$(get_config_value "TOD_ROTATION_SCHEDULE" "off" 2>/dev/null)
                                [ -z "$_ms_tod" ] && _ms_tod="off"
                                _ms_ap="${_ms_ap%\}},\"tod_rotation_schedule\":\"$(jesc "$_ms_tod")\"}"
                                ;;
                        esac
                        ;;
                esac
                _ms_sb=$(_rpc_exec_json '{"status":"error"}' sh "${HELPERS_DIR}/maintenance_api.sh" --standby-json)
                _ms_fw=$(_rpc_exec_json '{"status":"error"}' sh "${HELPERS_DIR}/maintenance_api.sh" --firewall-json)
                _ms_cr=$(_rpc_exec_json '{"status":"ok","jobs":[]}' sh "${HELPERS_DIR}/maintenance_api.sh" --cron-json)
                printf '{"status":"ok","autopilot":%s,"standby":%s,"firewall":%s,"cron":%s}\n' "$_ms_ap" "$_ms_sb" "$_ms_fw" "$_ms_cr"
                ;;
            getSystemDrift)
                _dr_out=$(_rpc_exec_json '{"status":"ok","has_drift":false,"items":[],"issues":[]}' "$WGOPILOT_BIN" --check-drift --json)
                printf '%s\n' "$_dr_out" > /tmp/wgopilot_drift.json 2>/dev/null
                _dr_pc=$(get_config_value "PROVIDER_CONFIGURED" "" 2>/dev/null)
                _dr_if=$(get_config_value "INTERFACE" "wgopilot" 2>/dev/null)
                [ -z "$_dr_if" ] && _dr_if="wgopilot"
                _dr_host=$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)
                if [ "$_dr_pc" != "1" ] && [ ! -d "/sys/class/net/${_dr_if}" ] && [ ! -d "/sys/class/net/tun_ovpn" ] && [ -z "$_dr_host" ]; then
                    _dr_out=$(printf '%s\n' "$_dr_out" | awk '
                        {
                            s = $0
                            idx = index(s, "\"items\":[")
                            if (idx == 0) { print s; next }
                            body = substr(s, idx + 9)
                            sub(/\][ \t]*\}[ \t]*$/, "", body)
                            out = ""
                            while (match(body, /\{[^{}]*\}/)) {
                                obj = substr(body, RSTART, RLENGTH)
                                body = substr(body, RSTART + RLENGTH)
                                if (obj !~ /"code":"(KILL_SWITCH_DRIFT|IPV6_POLICY_DRIFT)"/) {
                                    out = (out == "" ? obj : out "," obj)
                                }
                            }
                            hd = (out == "" ? "false" : "true")
                            printf "{\"status\":\"ok\",\"has_drift\":%s,\"items\":[%s],\"issues\":[%s]}\n", hd, out, out
                        }')
                fi
                printf '%s\n' "$_dr_out"
                ;;
            repairSystemDrift)
                _rpc_invalidate_caches
                _dr_rep=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to repair system drift" "$WGOPILOT_BIN" --repair-drift --json)
                _rpc_invalidate_caches
                printf '%s\n' "$_dr_rep"
                ;;
            adoptSystemDrift)
                _rpc_invalidate_caches
                _dr_adp=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to adopt system drift" "$WGOPILOT_BIN" --adopt-drift --json)
                _rpc_invalidate_caches
                printf '%s\n' "$_dr_adp"
                ;;
            pauseVpn)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _pv_mins=$(_rpc_jval minutes | tr -dc '0-9-')
                    [ -z "$_pv_mins" ] && _pv_mins=0
                    if [ "$_pv_mins" -le 0 ] 2>/dev/null; then
                        if [ -f "/tmp/wgopilot_pause.pid" ]; then
                            _pv_pid=$(tr -dc '0-9' < /tmp/wgopilot_pause.pid 2>/dev/null)
                            rm -f /tmp/wgopilot_pause.pid 2>/dev/null
                            [ -n "$_pv_pid" ] && _kill_pid_tree "$_pv_pid"
                        fi
                        _rpc_reserve_lock
                        _rpc_bg_run "pauseVpn resume" 1 "$WGOPILOT_BIN" resume
                        printf '{"status":"ok","paused":false,"paused_until":0,"paused_remaining":0,"message":"Resuming VPN tunnel now..."}\n'
                    else
                        [ "$_pv_mins" -gt 120 ] 2>/dev/null && _pv_mins=120
                        _pv_now=$(date +%s 2>/dev/null | tr -dc '0-9')
                        [ -z "$_pv_now" ] && _pv_now=0
                        _pv_rem=$((_pv_mins * 60))
                        _pv_until=$((_pv_now + _pv_rem))
                        printf '%s\n' "$_pv_until" > /tmp/wgopilot_pause_until 2>/dev/null
                        _rpc_reserve_lock
                        _rpc_bg_run "pauseVpn (${_pv_mins}m)" 1 "$WGOPILOT_BIN" pause "$_pv_mins"
                        printf '{"status":"ok","paused":true,"minutes":%s,"paused_until":%s,"paused_remaining":%s,"message":"VPN paused for %s minutes. Will auto-resume automatically."}\n' "$_pv_mins" "$_pv_until" "$_pv_rem" "$_pv_mins"
                    fi
                fi
                ;;
            resumeVpn)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    if [ -f "/tmp/wgopilot_pause.pid" ]; then
                        _rv_pid=$(tr -dc '0-9' < /tmp/wgopilot_pause.pid 2>/dev/null)
                        rm -f /tmp/wgopilot_pause.pid 2>/dev/null
                        [ -n "$_rv_pid" ] && _kill_pid_tree "$_rv_pid"
                    fi
                    _rpc_reserve_lock
                    _rpc_bg_run "resumeVpn" 1 "$WGOPILOT_BIN" resume
                    printf '{"status":"ok","paused":false,"paused_until":0,"paused_remaining":0,"message":"Resuming VPN tunnel now..."}\n'
                fi
                ;;

            # ---- Tunnel Control, Gate Select & Destinations ----
            power|toggleTunnel)
                _tt_raw=$(_rpc_jval action | tr 'A-Z' 'a-z' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                [ -z "$_tt_raw" ] && _tt_raw=$(_rpc_jval state | tr 'A-Z' 'a-z' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                case "$_tt_raw" in
                    ""|toggle|up|down|connect|disconnect|reconnect)
                        if _rpc_is_locked; then
                            _rpc_busy_json
                        else
                            _tt_down="0"
                            if [ "$_tt_raw" = "down" ] || [ "$_tt_raw" = "disconnect" ]; then
                                _tt_down="1"
                            elif [ "$_tt_raw" = "up" ] || [ "$_tt_raw" = "connect" ] || [ "$_tt_raw" = "reconnect" ]; then
                                _tt_down="0"
                            else
                                load_config 2>/dev/null
                                if ip -br link show "${INTERFACE:-wgopilot}" 2>/dev/null | grep -qE 'UP|UNKNOWN' || [ -d "/sys/class/net/tun_ovpn" ]; then
                                    _tt_down="1"
                                fi
                            fi
                            rm -f /tmp/wgopilot_pause_until 2>/dev/null
                            if [ "$_tt_down" = "1" ]; then
                                _rpc_reserve_lock
                                _rpc_bg_run "toggleTunnel down" 1 "$WGOPILOT_BIN" down
                                printf '{"status":"ok","action":"disconnecting"}\n'
                            else
                                _rpc_reserve_lock
                                _rpc_bg_run "toggleTunnel up" 1 "$WGOPILOT_BIN" up
                                printf '{"status":"ok","action":"connecting"}\n'
                            fi
                        fi
                        ;;
                    *)
                        printf '{"status":"error","message":"Invalid action. Use: toggle, up, down, connect, disconnect, or reconnect."}\n'
                        ;;
                esac
                ;;
            cycleGateSelect)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _cg_raw_p=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                    _cg_last_p=$(get_config_value "LAST_AUTO_PROVIDER" "" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                    _cg_grp=$(get_config_value "SERVER_GROUP" "standard" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                    [ -z "$_cg_grp" ] && _cg_grp="standard"
                    _cg_is_cust=0
                    case "$_cg_raw_p" in custom|manual|static) _cg_is_cust=1; _cg_eff_p="$_cg_last_p" ;; *) _cg_eff_p="$_cg_raw_p" ;; esac
                    if [ "$_cg_eff_p" = "surfshark" ] && [ "$_cg_grp" = "standard" ]; then
                        _cg_msg=""
                        if [ "$_cg_is_cust" -eq 1 ]; then
                            _cg_cur="custom"
                        else
                            _cg_cur=$(get_config_value "GATE_SELECT" "" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                            if [ -z "$_cg_cur" ]; then
                                _cg_ur=$(get_config_value "USE_RECOMMENDED" "1" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                                case "$_cg_ur" in 0|false) _cg_cur="manual" ;; *) _cg_cur="pool" ;; esac
                            fi
                        fi
                        case "$_cg_cur" in
                            pool) _cg_mode="custom" ;;
                            server|manual)
                                _cg_mode="pool"
                                _cg_msg="Surfshark® Standard uses regional cluster pools — Gate Select set to Provider Pool."
                                ;;
                            *) _cg_mode="pool" ;;
                        esac
                        _cg_res=$(WGOPILOT_NO_TUI=1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode() { :; }; . "'"${HELPERS_DIR}"'/settings_api.sh"' "${HELPERS_DIR}/settings_api.sh" --set GATE_SELECT "$_cg_mode" 2>/dev/null)
                        _cg_st=$(printf '%s' "$_cg_res" | jsonfilter -e '@.status' 2>/dev/null)
                        if [ "$_cg_st" != "ok" ]; then
                            [ -n "$_cg_res" ] && printf '%s\n' "$_cg_res" || printf '{"status":"error","message":"Gate Select could not be changed"}\n'
                        else
                            _cg_val=$(printf '%s' "$_cg_res" | jsonfilter -e '@.value' 2>/dev/null)
                            [ -z "$_cg_val" ] && _cg_val="$_cg_mode"
                            _cg_prov=$(printf '%s' "$_cg_res" | jsonfilter -e '@.provider' 2>/dev/null)
                            if [ "$_cg_val" = "pool" ]; then
                                _rpc_reserve_lock
                                _rpc_bg_run "cycleGateSelect (pool)" 1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode "$1"' _ "pool"
                            else
                                _rpc_invalidate_caches
                            fi
                            if [ -n "$_cg_msg" ]; then
                                if [ -n "$_cg_prov" ]; then
                                    printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":"%s","message":"%s"}\n' "$(jesc "$_cg_val")" "$(jesc "$(_rpc_gate_disp "$_cg_val")")" "$(jesc "$_cg_prov")" "$(jesc "$_cg_msg")"
                                else
                                    printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":null,"message":"%s"}\n' "$(jesc "$_cg_val")" "$(jesc "$(_rpc_gate_disp "$_cg_val")")" "$(jesc "$_cg_msg")"
                                fi
                            elif [ -n "$_cg_prov" ]; then
                                printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":"%s"}\n' "$(jesc "$_cg_val")" "$(jesc "$(_rpc_gate_disp "$_cg_val")")" "$(jesc "$_cg_prov")"
                            else
                                printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":null}\n' "$(jesc "$_cg_val")" "$(jesc "$(_rpc_gate_disp "$_cg_val")")"
                            fi
                        fi
                    else
                        _cg_mode=$(WGOPILOT_NO_TUI=1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode() { :; }; cycle_gate_select_mode >/dev/null 2>&1; get_gate_select_mode' 2>/dev/null | tr -d ' \t\r\n')
                        [ -z "$_cg_mode" ] && _cg_mode="pool"
                        if [ "$_cg_mode" = "pool" ] || [ "$_cg_mode" = "server" ]; then
                            _rpc_reserve_lock
                            _rpc_bg_run "cycleGateSelect (${_cg_mode})" 1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode "$1"' _ "$_cg_mode"
                        else
                            _rpc_invalidate_caches
                        fi
                        printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s"}\n' "$(jesc "$_cg_mode")" "$(jesc "$(_rpc_gate_disp "$_cg_mode")")"
                    fi
                fi
                ;;
            setGateSelect)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _sg_m=$(_rpc_jval mode | tr -cd 'a-zA-Z0-9_-')
                    _sg_skip=$(_rpc_jbool01 skip_sync)
                    if [ -z "$_sg_m" ]; then
                        printf '{"status":"error","message":"Missing mode"}\n'
                    else
                        _sg_raw_p=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                        _sg_last_p=$(get_config_value "LAST_AUTO_PROVIDER" "" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                        _sg_grp=$(get_config_value "SERVER_GROUP" "standard" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                        [ -z "$_sg_grp" ] && _sg_grp="standard"
                        case "$_sg_raw_p" in custom|manual|static) _sg_eff_p="$_sg_last_p" ;; *) _sg_eff_p="$_sg_raw_p" ;; esac
                        _sg_m_lc=$(printf '%s' "$_sg_m" | tr 'A-Z' 'a-z')
                        _sg_norm_msg=""
                        if [ "$_sg_eff_p" = "surfshark" ] && [ "$_sg_grp" = "standard" ]; then
                            case "$_sg_m_lc" in
                                server|manual)
                                    _sg_m="pool"
                                    _sg_norm_msg="Surfshark® Standard uses regional cluster pools — Gate Select set to Provider Pool."
                                    ;;
                            esac
                        fi
                        _sg_res=$(WGOPILOT_NO_TUI=1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode() { :; }; . "'"${HELPERS_DIR}"'/settings_api.sh"' "${HELPERS_DIR}/settings_api.sh" --set GATE_SELECT "$_sg_m" 2>/dev/null)
                        _sg_st=$(printf '%s' "$_sg_res" | jsonfilter -e '@.status' 2>/dev/null)
                        if [ "$_sg_st" != "ok" ]; then
                            [ -n "$_sg_res" ] && printf '%s\n' "$_sg_res" || printf '{"status":"error","message":"Gate Select could not be changed"}\n'
                        else
                            _sg_val=$(printf '%s' "$_sg_res" | jsonfilter -e '@.value' 2>/dev/null)
                            [ -z "$_sg_val" ] && _sg_val="$_sg_m"
                            _sg_prov=$(printf '%s' "$_sg_res" | jsonfilter -e '@.provider' 2>/dev/null)
                            _sg_msg="$_sg_norm_msg"
                            [ -z "$_sg_msg" ] && _sg_msg=$(printf '%s' "$_sg_res" | jsonfilter -e '@.message' 2>/dev/null)
                            if [ "$_sg_skip" != "1" ] && { [ "$_sg_val" = "pool" ] || [ "$_sg_val" = "server" ]; }; then
                                _rpc_reserve_lock
                                _rpc_bg_run "setGateSelect (${_sg_val})" 1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode "$1"' _ "$_sg_val"
                            else
                                _rpc_invalidate_caches
                            fi
                            if [ -n "$_sg_msg" ]; then
                                if [ -n "$_sg_prov" ]; then
                                    printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":"%s","message":"%s"}\n' "$(jesc "$_sg_val")" "$(jesc "$(_rpc_gate_disp "$_sg_val")")" "$(jesc "$_sg_prov")" "$(jesc "$_sg_msg")"
                                else
                                    printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":null,"message":"%s"}\n' "$(jesc "$_sg_val")" "$(jesc "$(_rpc_gate_disp "$_sg_val")")" "$(jesc "$_sg_msg")"
                                fi
                            elif [ -n "$_sg_prov" ]; then
                                printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":"%s"}\n' "$(jesc "$_sg_val")" "$(jesc "$(_rpc_gate_disp "$_sg_val")")" "$(jesc "$_sg_prov")"
                            else
                                printf '{"status":"ok","gate_select":"%s","gate_select_display":"%s","provider":null}\n' "$(jesc "$_sg_val")" "$(jesc "$(_rpc_gate_disp "$_sg_val")")"
                            fi
                        fi
                    fi
                fi
                ;;
            getDestinations)
                _gd_cfg_prov=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_gd_cfg_prov" ] && _gd_cfg_prov="nordvpn"
                _gd_req_prov=$(_rpc_jval provider | tr 'A-Z' 'a-z' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                _gd_prov_bad=0
                if [ -n "$_gd_req_prov" ]; then
                    case "$_gd_req_prov" in
                        *[!a-z0-9_-]*)
                            printf '{"status":"error","message":"Invalid provider name."}\n'
                            _gd_prov_bad=1
                            ;;
                        *) _gd_prov="$_gd_req_prov" ;;
                    esac
                else
                    _gd_prov="$_gd_cfg_prov"
                fi
                if [ "$_gd_prov_bad" -eq 0 ]; then
                _gd_auto=0
                case "$_gd_prov" in
                    ""|custom|manual|static) ;;
                    *) [ -f "${HELPERS_DIR}/providers/${_gd_prov}.sh" ] && _gd_auto=1 ;;
                esac
                if [ "$_gd_auto" -eq 1 ]; then
                    _gd_cp=$(tr -d '\r\n ' < /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null | tr 'A-Z' 'a-z')
                    if [ "$_gd_cp" != "$_gd_prov" ] || [ ! -s "/tmp/wgopilot_cache/countries_sorted.txt" ]; then
                        if command -v timeout >/dev/null 2>&1; then
                            timeout 15 sh "${HELPERS_DIR}/build_cache.sh" "$_gd_prov" >/dev/null 2>&1
                        else
                            sh "${HELPERS_DIR}/build_cache.sh" "$_gd_prov" >/dev/null 2>&1
                        fi
                    fi
                fi
                _gd_cp=$(tr -d '\r\n ' < /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null | tr 'A-Z' 'a-z')
                _gd_cache_ok=0
                if [ "$_gd_auto" -eq 1 ]; then
                    if [ "$_gd_cp" = "$_gd_prov" ] || { [ -z "$_gd_cp" ] && [ "$_gd_prov" = "$_gd_cfg_prov" ]; }; then
                        _gd_cache_ok=1
                    fi
                fi
                _gd_dests="[]"
                _gd_ccodes="{}"
                if [ "$_gd_cache_ok" -eq 1 ] && [ -s "/tmp/wgopilot_cache/countries_sorted.txt" ]; then
                    _gd_dests=$(awk '
                        BEGIN {
                            printf "["
                            first_d = 1
                            pfile = "/tmp/wgopilot_cache/cities_by_cc.txt"
                            while ((getline pl < pfile) > 0) {
                                sub(/\r$/, "", pl)
                                sep = index(pl, "|")
                                if (sep > 1) {
                                    pcc = toupper(substr(pl, 1, sep - 1))
                                    packed_cities[pcc] = substr(pl, sep + 1)
                                }
                            }
                            close(pfile)
                        }
                        {
                            gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "")
                            if (length($0) == 0) next
                            lb = index($0, "["); rb = index($0, "]")
                            if (lb > 1 && rb > lb) {
                                cname = substr($0, 1, lb - 1); gsub(/^[ \t]+|[ \t]+$/, "", cname)
                                cc = tolower(substr($0, lb + 1, rb - lb - 1)); gsub(/[^a-z]/, "", cc)
                                uc_cc = toupper(cc)
                                delete clist
                                nc = 0
                                if (uc_cc in packed_cities) {
                                    n = split(packed_cities[uc_cc], arr, " ")
                                    for (i = 1; i <= n; i++) {
                                        if (length(arr[i]) > 0) clist[++nc] = arr[i]
                                    }
                                } else {
                                    cfile = "/tmp/wgopilot_cache/cities_" uc_cc ".txt"
                                    while ((getline cl < cfile) > 0) {
                                        sub(/\r$/, "", cl)
                                        if (index(cl, "CITIES=") == 1) {
                                            raw = substr(cl, 8)
                                            n = split(raw, arr, " ")
                                            for (i = 1; i <= n; i++) {
                                                if (length(arr[i]) > 0) clist[++nc] = arr[i]
                                            }
                                        }
                                    }
                                    close(cfile)
                                }
                                for (i = 2; i <= nc; i++) {
                                    key = clist[i]; j = i - 1
                                    while (j >= 1 && clist[j] > key) { clist[j + 1] = clist[j]; j-- }
                                    clist[j + 1] = key
                                }
                                cities_json = ""
                                for (i = 1; i <= nc; i++) {
                                    if (i > 1) cities_json = cities_json ","
                                    cities_json = cities_json "\"" clist[i] "\""
                                }
                                gsub(/\\/, "\\\\", cname); gsub(/"/, "\\\"", cname)
                                if (!first_d) printf ","
                                printf "{\"code\":\"%s\",\"name\":\"%s\",\"cities\":[%s]}", cc, cname, cities_json
                                first_d = 0
                            }
                        }
                        END {
                            printf "]"
                        }
                    ' /tmp/wgopilot_cache/countries_sorted.txt 2>/dev/null)
                    case "$_gd_dests" in \[*\]) ;; *) _gd_dests="[]" ;; esac
                    if [ -s "/tmp/wgopilot_cache/city_codes.txt" ]; then
                        _gd_ccodes=$(awk -F'|' '
                            function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                            NF >= 3 {
                                cc = toupper($1); gsub(/^[ \t\r]+|[ \t\r]+$/, "", cc)
                                sl = tolower($2); gsub(/^[ \t\r]+|[ \t\r]+$/, "", sl)
                                cd = tolower($3); gsub(/^[ \t\r]+|[ \t\r]+$/, "", cd)
                                if (cc != "" && sl != "" && cd != "") {
                                    mk = cc "|" sl
                                    sk = mk "|" cd
                                    if (!seen_sk[sk]++) {
                                        if (!(mk in order_idx)) { order[++nk] = mk; order_idx[mk] = nk }
                                        vals[mk] = (vals[mk] == "" ? "\"" j(cd) "\"" : vals[mk] ",\"" j(cd) "\"")
                                    }
                                }
                            }
                            END {
                                printf "{"
                                for (i = 1; i <= nk; i++) {
                                    mk = order[i]
                                    if (i > 1) printf ","
                                    printf "\"%s\":[%s]", j(mk), vals[mk]
                                }
                                printf "}"
                            }
                        ' /tmp/wgopilot_cache/city_codes.txt 2>/dev/null)
                        case "$_gd_ccodes" in \{*\}) ;; *) _gd_ccodes="{}" ;; esac
                    fi
                fi
                _gd_af=""
                for _gd_cand in "${HELPERS_DIR}/aliases.txt" "/usr/share/wgopilot/aliases.txt" "/etc/wgopilot/aliases.txt"; do
                    [ -s "$_gd_cand" ] && { _gd_af="$_gd_cand"; break; }
                done
                _gd_ual="{}"
                if [ -n "$_gd_af" ]; then
                    _gd_ual=$(awk -F'=' '
                        function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                        BEGIN { printf "{"; f = 1 }
                        /^[ \t]*#/ || NF < 2 { next }
                        {
                            k = tolower($1); gsub(/^[ \t\r]+|[ \t\r]+$/, "", k)
                            v = $2; gsub(/^[ \t\r]+|[ \t\r]+$/, "", v)
                            if (k != "" && v != "" && !(k in seen_air)) {
                                seen_air[k] = 1
                                if (!f) printf ","
                                printf "\"%s\":\"%s\"", j(k), j(v)
                                f = 0
                            }
                        }
                        END { printf "}" }
                    ' "$_gd_af" 2>/dev/null)
                    [ -z "$_gd_ual" ] && _gd_ual="{}"
                fi
                _gd_air="{}"
                if [ -s "${HELPERS_DIR}/airports.txt" ]; then
                    _gd_air=$(awk -F'=' '
                        function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                        BEGIN { printf "{"; f = 1 }
                        /^[ \t]*#/ || NF < 2 { next }
                        {
                            v = $1; gsub(/^[ \t\r]+|[ \t\r]+$/, "", v)
                            k = tolower($2); gsub(/^[ \t\r]+|[ \t\r]+$/, "", k)
                            if (k != "" && v != "" && !(k in seen_air)) {
                                seen_air[k] = 1
                                if (!f) printf ","
                                printf "\"%s\":\"%s\"", j(k), j(v)
                                f = 0
                            }
                        }
                        END { printf "}" }
                    ' "${HELPERS_DIR}/airports.txt" 2>/dev/null)
                    [ -z "$_gd_air" ] && _gd_air="{}"
                fi
                _gd_al="$_gd_ual"
                if [ "$_gd_air" != "{}" ]; then
                    _gd_al=$(awk -v af="$_gd_af" -v apf="${HELPERS_DIR}/airports.txt" '
                        function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                        BEGIN {
                            if (af != "") {
                                while ((getline l < af) > 0) {
                                    sub(/\r$/, "", l)
                                    if (l ~ /^[ \t]*#/ || l == "") continue
                                    eq = index(l, "=")
                                    if (eq > 1) {
                                        k = tolower(substr(l, 1, eq - 1)); gsub(/^[ \t]+|[ \t]+$/, "", k)
                                        v = substr(l, eq + 1); gsub(/^[ \t]+|[ \t]+$/, "", v)
                                        if (k != "" && !(k in map)) { map[k] = v; order[++n] = k }
                                    }
                                }
                                close(af)
                            }
                            while ((getline l < apf) > 0) {
                                sub(/\r$/, "", l)
                                if (l ~ /^[ \t]*#/ || l == "") continue
                                eq = index(l, "=")
                                if (eq > 1) {
                                    v = substr(l, 1, eq - 1); gsub(/^[ \t]+|[ \t]+$/, "", v)
                                    k = tolower(substr(l, eq + 1)); gsub(/^[ \t]+|[ \t]+$/, "", k)
                                    if (k != "" && !(k in map)) { map[k] = v; order[++n] = k }
                                }
                            }
                            close(apf)
                            printf "{"
                            for (i = 1; i <= n; i++) {
                                if (i > 1) printf ","
                                printf "\"%s\":\"%s\"", j(order[i]), j(map[order[i]])
                            }
                            printf "}"
                        }
                    ' 2>/dev/null)
                    [ -z "$_gd_al" ] && _gd_al="{}"
                fi
                _gd_rec_raw=$(get_config_value "RECENT_DESTINATIONS" "" 2>/dev/null)
                _gd_rec="[]"
                if [ -n "$_gd_rec_raw" ]; then
                    _gd_rec=$(printf '%s' "$_gd_rec_raw" | awk -v prov="$_gd_prov" '
                        BEGIN { RS="[;,]"; out=""; n=0; pfilt=tolower(prov) }
                        {
                            gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "")
                            if (length($0) == 0) next
                            nf = split($0, fp, "^")
                            eprov = (nf >= 3 ? tolower(fp[3]) : "")
                            gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", eprov)
                            if (pfilt != "" && eprov != "" && eprov != pfilt) next
                            tgt = fp[1]
                            gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", tgt)
                            if (length(tgt) > 0 && n < 8) {
                                k = tolower(tgt)
                                if (!seen[k]) {
                                    seen[k] = 1
                                    gsub(/\\/, "\\\\", tgt); gsub(/"/, "\\\"", tgt)
                                    if (n > 0) out = out ","
                                    out = out "\"" tgt "\""
                                    n++
                                }
                            }
                        }
                        END { printf "[%s]", out }
                    ')
                    [ -z "$_gd_rec" ] && _gd_rec="[]"
                fi
                printf '{"status":"ok","provider":"%s","destinations":%s,"aliases":%s,"user_aliases":%s,"airports":%s,"city_codes":%s,"recent_destinations":%s}\n'                     "$(jesc "$_gd_prov")" "$_gd_dests" "$_gd_al" "$_gd_ual" "$_gd_air" "$_gd_ccodes" "$_gd_rec"
                fi
                ;;
            clearRecentDestinations)
                _cr_prov=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_cr_prov" ] && _cr_prov="nordvpn"
                sh -c '. "$1/common.sh" 2>/dev/null; clear_recent_destinations "$2" >/dev/null 2>&1' _ "$HELPERS_DIR" "$_cr_prov"
                printf '{"status":"ok","recent_destinations":[]}\n'
                ;;
            getCityServers)
                _cs_city=$(_rpc_jval city | tr -cd 'a-zA-Z0-9_:-')
                if [ -z "$_cs_city" ]; then
                    printf '{"status":"error","message":"Missing city"}\n'
                else
                    case "$_cs_city" in
                        [a-zA-Z0-9]*)
                            _cs_prov=$(get_active_session_var "ACTIVE_PROVIDER" "$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null)" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                            [ -z "$_cs_prov" ] && _cs_prov="nordvpn"
                            _cs_sgrp=$(get_config_value "SERVER_GROUP" "" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                            sh "${HELPERS_DIR}/lookup_city.sh" "$_cs_city" --list-servers 2>/dev/null | awk -v city="$_cs_city" -v prov="$_cs_prov" -v sgrp="$_cs_sgrp" '
                                function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                                BEGIN { in_s = 0; cc = ""; pool = ""; ns = 0 }
                                /^COUNTRY_CODE=/ { cc = tolower(substr($0, 14)); gsub(/[^a-z]/, "", cc); next }
                                /^POOL_HOST=/ { pool = substr($0, 11); gsub(/[\r\n]/, "", pool); next }
                                /^SERVERS_BEGIN$/ { in_s = 1; next }
                                /^SERVERS_END$/ { in_s = 0; next }
                                in_s && NF > 0 {
                                    gsub(/\r$/, "")
                                    n = split($0, p, "|")
                                    if (n >= 3) {
                                        ns++
                                        hosts[ns] = p[1]
                                        ips[ns] = p[2]
                                        loads[ns] = p[3] + 0
                                    }
                                }
                                END {
                                    for (i = 2; i <= ns; i++) {
                                        kh = hosts[i]; ki = ips[i]; kl = loads[i]; k = i - 1
                                        while (k >= 1 && loads[k] > kl) {
                                            hosts[k + 1] = hosts[k]; ips[k + 1] = ips[k]; loads[k + 1] = loads[k]; k--
                                        }
                                        hosts[k + 1] = kh; ips[k + 1] = ki; loads[k + 1] = kl
                                    }
                                    if (pool == "" && prov == "nordvpn" && (sgrp == "" || sgrp == "standard")) {
                                        cslug = city; sub(/:.*$/, "", cslug)
                                        cuse = (cc != "" ? cc : "us")
                                        pool = cslug "." cuse ".wg.nordhold.net"
                                    }
                                    srv = ""
                                    for (i = 1; i <= ns; i++) {
                                        if (i > 1) srv = srv ","
                                        srv = srv "{\"hostname\":\"" j(hosts[i]) "\",\"ip\":\"" j(ips[i]) "\",\"load\":" loads[i] ",\"pubkey\":\"[PROTECTED_IN_VAULT]\"}"
                                    }
                                    printf "{\"status\":\"ok\",\"city\":\"%s\",\"country_code\":\"%s\",\"pool\":\"%s\",\"servers\":[%s]}\n", j(city), j(cc), j(pool), srv
                                }
                            '
                            ;;
                        *)
                            printf '{"status":"error","message":"Invalid city name. Use 2-48 letters and hyphens (e.g. charlotte or new-york)."}\n'
                            ;;
                    esac
                fi
                ;;
            switchServer|switchDestination)
                _sd_tgt=$(_rpc_jval target | tr -cd 'a-zA-Z0-9_.:-')
                _sd_prov=$(_rpc_jval provider | tr -cd 'a-z0-9_-')
                if [ -z "$_sd_tgt" ]; then
                    printf '{"status":"error","message":"Missing target"}\n'
                elif ! printf '%s\n' "$_sd_tgt" | grep -qE '^[a-zA-Z0-9]'; then
                    printf '{"status":"error","message":"Invalid target. Enter a valid server hostname (e.g. us1234.nordvpn.com), IP, or .conf name."}\n'
                elif _rpc_is_reserved_verb "$_sd_tgt"; then
                    printf '{"status":"error","message":"Reserved command verb is not a valid destination target."}\n'
                elif _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _sd_err=0
                    if [ -n "$_sd_prov" ]; then
                        _sd_pres=$(WGOPILOT_NO_TUI=1 sh "${HELPERS_DIR}/settings_api.sh" --set provider "$_sd_prov" 2>/dev/null)
                        case "$_sd_pres" in
                            *'"status":"ok"'*) ;;
                            *)
                                _sd_err=1
                                [ -n "$_sd_pres" ] && printf '%s\n' "$_sd_pres" || printf '{"status":"error","message":"Failed to switch VPN provider."}\n'
                                ;;
                        esac
                    fi
                    if [ "$_sd_err" -eq 0 ]; then
                        _rpc_reserve_lock
                        _sd_rot=$(_rpc_jbool01 rotate)
                        if [ "$_sd_rot" = "1" ]; then
                            export WGOPILOT_ROTATE_IP=1
                            _rpc_bg_run "switchDestination (${_sd_tgt})" 1 "$WGOPILOT_BIN" "$_sd_tgt"
                            unset WGOPILOT_ROTATE_IP
                            printf '{"status":"ok","target":"%s","rotate":true}\n' "$(jesc "$_sd_tgt")"
                        else
                            unset WGOPILOT_ROTATE_IP
                            _rpc_bg_run "switchDestination (${_sd_tgt})" 1 "$WGOPILOT_BIN" "$_sd_tgt"
                            printf '{"status":"ok","target":"%s","rotate":false}\n' "$(jesc "$_sd_tgt")"
                        fi
                    fi
                fi
                ;;

            # ---- WireGuard Configuration Profiles ----
            getConfigs)
                _gc_sb_file=$(get_config_value "STANDBY_CONF_FILE" "" 2>/dev/null)
                _gc_sb_prof=$(get_config_value "STANDBY_PROFILE" "" 2>/dev/null)
                find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name '*.conf' -print 2>/dev/null | sort | awk -v sbf="$_gc_sb_file" -v sbp="$_gc_sb_prof" '
                    function j(s) { gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s); return s }
                    BEGIN { printf "{\"status\":\"ok\",\"configs\":[" ; n = 0 }
                    {
                        f = $0; gsub(/\r$/, "", f)
                        if (length(f) == 0) next
                        rel = f; sub(/^\/etc\/wgopilot\/wg_config\//, "", rel)
                        slash = index(rel, "/")
                        prov = (slash > 1 ? tolower(substr(rel, 1, slash - 1)) : "custom")
                        if (prov == "" || prov == "manual" || prov == "static") prov = "custom"
                        fn = rel; sub(/^.*\//, "", fn)
                        base = fn; sub(/\.conf$/, "", base)
                        is_sb = "false"
                        if (length(sbf) > 0) {
                            if (f == sbf) is_sb = "true"
                        } else if (base == sbp && length(sbp) > 0) {
                            is_sb = "true"
                        }
                        printf "%s{\"filename\":\"%s\",\"relative_path\":\"%s\",\"path\":\"%s\",\"provider\":\"%s\",\"size\":0,\"is_standby\":%s}", (n > 0 ? "," : ""), j(fn), j(rel), j(f), j(prov), is_sb
                        n++
                    }
                    END { print "]}" }
                '
                ;;
            toggleStandbyConfig)
                _ts_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                _ts_en=$(_rpc_jbool01 enabled)
                case "$_ts_fn" in
                    ""|*..*|-*|/*) printf '{"status":"error","message":"Invalid configuration filename."}\n' ;;
                    *)
                        case "$_ts_fn" in *.conf) ;; *) _ts_fn="${_ts_fn}.conf" ;; esac
                        _ts_base="${_ts_fn##*/}"
                        _ts_stem="${_ts_base%.conf}"
                        mkdir -p /etc/wgopilot/wg_config/standby 2>/dev/null
                        if [ "$_ts_en" = "1" ]; then
                            _ts_src=""
                            if [ -f "/etc/wgopilot/wg_config/${_ts_fn}" ]; then
                                _ts_src="/etc/wgopilot/wg_config/${_ts_fn}"
                            else
                                _ts_src=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name "$_ts_base" -print 2>/dev/null | head -n1)
                            fi
                            if [ -n "$_ts_src" ]; then
                                cp -f "$_ts_src" "/etc/wgopilot/wg_config/standby/${_ts_base}" 2>/dev/null
                                chmod 600 "/etc/wgopilot/wg_config/standby/${_ts_base}" 2>/dev/null
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_CONF_FILE "$_ts_src" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PROFILE "$_ts_stem" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PINNED "1" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PIN_TARGET "conf:${_ts_base}" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot on >/dev/null 2>&1
                                _rpc_bg_run "toggleStandbyConfig refresh" 0 sh "${HELPERS_DIR}/standby_manager.sh" --refresh
                                printf '{"status":"ok","filename":"%s","is_standby":true}\n' "$(jesc "$_ts_fn")"
                            else
                                printf '{"status":"error","message":"Source file not found"}\n'
                            fi
                        else
                            rm -f "/etc/wgopilot/wg_config/standby/${_ts_base}" 2>/dev/null
                            _ts_next=$(find /etc/wgopilot/wg_config/standby -maxdepth 1 -type f -name '*.conf' 2>/dev/null | sort | head -n1)
                            if [ -n "$_ts_next" ]; then
                                _ts_nbase="${_ts_next##*/}"
                                _ts_nstem="${_ts_nbase%.conf}"
                                _ts_nsrc=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name "$_ts_nbase" -print 2>/dev/null | head -n1)
                                [ -z "$_ts_nsrc" ] && _ts_nsrc="$_ts_next"
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_CONF_FILE "$_ts_nsrc" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PROFILE "$_ts_nstem" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PINNED "1" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PIN_TARGET "conf:${_ts_nbase}" >/dev/null 2>&1
                                _rpc_bg_run "toggleStandbyConfig refresh" 0 sh "${HELPERS_DIR}/standby_manager.sh" --refresh
                            else
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_CONF_FILE "" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PROFILE "" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PINNED "0" >/dev/null 2>&1
                                sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PIN_TARGET "" >/dev/null 2>&1
                                rm -f /tmp/wgopilot_standby.conf 2>/dev/null
                                _rpc_invalidate_caches
                            fi
                            printf '{"status":"ok","filename":"%s","is_standby":false}\n' "$(jesc "$_ts_fn")"
                        fi
                        ;;
                esac
                ;;
            importConfig)
                _ic_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_.-')
                _ic_pr=$(_rpc_jval provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_ic_pr" ] && _ic_pr="custom"
                _ic_ct=$(_rpc_jval content)
                if [ -z "$_ic_fn" ] || [ -z "$_ic_ct" ]; then
                    printf '{"status":"error","message":"Missing filename or content"}\n'
                elif [ "$_ic_pr" = "standby" ] || { [ "$_ic_pr" != "custom" ] && [ ! -f "${HELPERS_DIR}/providers/${_ic_pr}.sh" ]; }; then
                    _ic_ct=""
                    printf '{"status":"error","message":"Unsupported or disallowed provider."}\n'
                else
                    case "$_ic_fn" in *.conf) ;; *) _ic_fn="${_ic_fn}.conf" ;; esac
                    _ic_dir="/etc/wgopilot/wg_config/${_ic_pr}"
                    [ "$_ic_pr" = "custom" ] && _ic_dir="/etc/wgopilot/wg_config/custom/outbound_vpn"
                    mkdir -p "$_ic_dir" 2>/dev/null && chmod 700 "$_ic_dir" 2>/dev/null
                    _ic_tgt="${_ic_dir}/${_ic_fn}"
                    _ic_tmp="${_ic_tgt}.tmp.$$"
                    _rpc_reg_tmp "$_ic_tmp"
                    _ic_u=$(umask)
                    umask 077
                    if printf '%s\n' "$_ic_ct" > "$_ic_tmp" 2>/dev/null && chmod 600 "$_ic_tmp" 2>/dev/null; then
                        umask "$_ic_u"
                        sed -i '1s/^\xEF\xBB\xBF//' "$_ic_tmp" 2>/dev/null
                        if command -v validate_vpn_profile_file >/dev/null 2>&1 && ! validate_vpn_profile_file "$_ic_tmp" 0 0; then
                            rm -f "$_ic_tmp" 2>/dev/null
                            _ic_ct=""
                            printf '{"status":"error","filename":"%s","message":"%s"}\n' \
                                "$(jesc "$_ic_fn")" "$(jesc "${VPN_PROFILE_ERR:-Invalid WireGuard configuration profile.}")"
                        elif mv -f "$_ic_tmp" "$_ic_tgt" 2>/dev/null; then
                            chmod 600 "$_ic_tgt" 2>/dev/null
                            sh "${HELPERS_DIR}/settings_api.sh" --scrub-conf "$_ic_tgt" >/dev/null 2>&1
                            _ic_awg_det="false"
                            printf '%s\n' "$_ic_ct" | grep -qiE '^[[:space:]]*(Jc|Jmin|Jmax|S1|S2|H1|H2|H3|H4)[[:space:]]*=' && _ic_awg_det="true"
                            _ic_ct=""
                            _ic_awg_inst="false"
                            { [ -x "/usr/bin/awg" ] || [ -d "/sys/module/amneziawg" ]; } && _ic_awg_inst="true"
                            _rpc_invalidate_caches
                            printf '{"status":"ok","filename":"%s","path":"%s","provider":"%s","amnezia_detected":%s,"amnezia_installed":%s}\n' \
                                "$(jesc "$_ic_fn")" "$(jesc "$_ic_tgt")" "$(jesc "$_ic_pr")" "$_ic_awg_det" "$_ic_awg_inst"
                        else
                            rm -f "$_ic_tmp" 2>/dev/null
                            _ic_ct=""
                            printf '{"status":"error","message":"Failed to write config"}\n'
                        fi
                    else
                        rm -f "$_ic_tmp" 2>/dev/null
                        umask "$_ic_u"
                        _ic_ct=""
                        printf '{"status":"error","message":"Failed to write config"}\n'
                    fi
                fi
                ;;
            deleteConfig)
                _dc_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                case "$_dc_fn" in
                    ""|*..*|-*|/*|*inbound_server*) printf '{"status":"error","message":"Invalid configuration filename."}\n' ;;
                    *)
                        case "$_dc_fn" in *.conf) ;; *) _dc_fn="${_dc_fn}.conf" ;; esac
                        _dc_base="${_dc_fn##*/}"
                        _dc_stem="${_dc_base%.conf}"
                        _dc_sbf=$(get_config_value "STANDBY_CONF_FILE" "" 2>/dev/null)
                        _dc_sbp=$(get_config_value "STANDBY_PROFILE" "" 2>/dev/null)
                        _dc_tgt=""
                        if [ -f "/etc/wgopilot/wg_config/${_dc_fn}" ]; then
                            _dc_tgt="/etc/wgopilot/wg_config/${_dc_fn}"
                        else
                            _dc_prov=$(get_active_session_var "ACTIVE_PROVIDER" "$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null)" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                            [ -z "$_dc_prov" ] && _dc_prov="nordvpn"
                            _dc_tgt=$(find "/etc/wgopilot/wg_config/${_dc_prov}" /etc/wgopilot/wg_config/custom/outbound_vpn -type f -name "$_dc_base" -print 2>/dev/null | head -n1)
                            [ -z "$_dc_tgt" ] && _dc_tgt=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -path '/etc/wgopilot/wg_config/standby' -prune -o -type f -name "$_dc_base" -print 2>/dev/null | head -n1)
                        fi
                        if [ -n "$_dc_tgt" ]; then
                            sh "${HELPERS_DIR}/settings_api.sh" --delete-conf-secrets "$_dc_tgt" >/dev/null 2>&1
                            rm -f "$_dc_tgt" 2>/dev/null
                        fi
                        rm -f "/etc/wgopilot/wg_config/standby/${_dc_base}" 2>/dev/null
                        if [ "$_dc_sbf" = "$_dc_tgt" ] || [ "$_dc_sbp" = "$_dc_stem" ] || [ "$_dc_sbp" = "$_dc_base" ]; then
                            sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_CONF_FILE "" >/dev/null 2>&1
                            sh "${HELPERS_DIR}/settings_api.sh" --set STANDBY_PROFILE "" >/dev/null 2>&1
                        fi
                        printf '{"status":"ok","deleted":"%s"}\n' "$(jesc "$_dc_fn")"
                        ;;
                esac
                ;;
            viewConfig)
                _vc_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                case "$_vc_fn" in
                    ""|*..*|-*|/*|*inbound_server*) printf '{"status":"error","message":"Invalid configuration filename."}\n' ;;
                    *)
                        _vc_ovpn="0"
                        case "$_vc_fn" in
                            *.ovpn|*.OVPN) _vc_ovpn="1" ;;
                            *.conf|*.CONF) ;;
                            *) _vc_fn="${_vc_fn}.conf" ;;
                        esac
                        _vc_base="${_vc_fn##*/}"
                        _vc_match=""
                        if [ "$_vc_ovpn" = "1" ]; then
                            [ -f "/etc/wgopilot/ovpn_config/${_vc_fn}" ] && _vc_match="/etc/wgopilot/ovpn_config/${_vc_fn}"
                            [ -z "$_vc_match" ] && _vc_match=$(find /etc/wgopilot/ovpn_config -type f -name "$_vc_base" 2>/dev/null | head -n1)
                        else
                            [ -f "/etc/wgopilot/wg_config/${_vc_fn}" ] && _vc_match="/etc/wgopilot/wg_config/${_vc_fn}"
                            [ -z "$_vc_match" ] && _vc_match=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name "$_vc_base" -print 2>/dev/null | head -n1)
                        fi
                        if [ -z "$_vc_match" ] || [ ! -f "$_vc_match" ]; then
                            printf '{"status":"error","message":"Config file not found"}\n'
                        else
                            _vc_masked=$(_rpc_mask_conf "$_vc_match" "$_vc_ovpn")
                            _vc_mt=$(wgp_file_mtime "$_vc_match" 0)
                            _vc_ver=$(_rpc_jbool01 verify)
                            if [ "$_vc_ver" = "1" ]; then
                                _vc_pf=$(_rpc_view_config_preflight "$_vc_match" "$_vc_ovpn")
                                printf '{"status":"ok","filename":"%s","path":"%s","content":"%s","mtime":%s,"preflight":%s}\n' \
                                    "$(jesc "$_vc_fn")" "$(jesc "$_vc_match")" "$(_rpc_jesc_ml "$_vc_masked")" "$_vc_mt" "$_vc_pf"
                            else
                                printf '{"status":"ok","filename":"%s","path":"%s","content":"%s","mtime":%s}\n' \
                                    "$(jesc "$_vc_fn")" "$(jesc "$_vc_match")" "$(_rpc_jesc_ml "$_vc_masked")" "$_vc_mt"
                            fi
                        fi
                        ;;
                esac
                ;;
            exportConfig)
                _ec_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                case "$_ec_fn" in
                    ""|*..*|-*|/*|*inbound_server*) printf '{"status":"error","message":"Invalid configuration filename."}\n' ;;
                    *)
                        _ec_ovpn="0"
                        case "$_ec_fn" in
                            *.ovpn|*.OVPN) _ec_ovpn="1" ;;
                            *.conf|*.CONF) ;;
                            *) _ec_fn="${_ec_fn}.conf" ;;
                        esac
                        _ec_base="${_ec_fn##*/}"
                        _ec_match=""
                        if [ "$_ec_ovpn" = "1" ]; then
                            [ -f "/etc/wgopilot/ovpn_config/${_ec_fn}" ] && _ec_match="/etc/wgopilot/ovpn_config/${_ec_fn}"
                            [ -z "$_ec_match" ] && _ec_match=$(find /etc/wgopilot/ovpn_config -type f -name "$_ec_base" 2>/dev/null | head -n1)
                        else
                            [ -f "/etc/wgopilot/wg_config/${_ec_fn}" ] && _ec_match="/etc/wgopilot/wg_config/${_ec_fn}"
                            [ -z "$_ec_match" ] && _ec_match=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name "$_ec_base" -print 2>/dev/null | head -n1)
                        fi
                        if [ -z "$_ec_match" ] || [ ! -f "$_ec_match" ]; then
                            printf '{"status":"error","message":"Config file not found"}\n'
                        else
                            if [ "$_ec_ovpn" = "1" ]; then
                                _ec_ct=$(cat "$_ec_match" 2>/dev/null)
                            else
                                _ec_ct=$(sh "${HELPERS_DIR}/settings_api.sh" --export-conf "$_ec_match" 2>/dev/null)
                                [ -z "$_ec_ct" ] && _ec_ct=$(cat "$_ec_match" 2>/dev/null)
                            fi
                            printf '{"status":"ok","filename":"%s","path":"%s","content":"%s"}\n' \
                                "$(jesc "$_ec_fn")" "$(jesc "$_ec_match")" "$(_rpc_jesc_ml "$_ec_ct")"
                        fi
                        ;;
                esac
                ;;
            saveEditedConfig)
                _se_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                _se_nfn=$(_rpc_jval new_filename | tr -cd 'a-zA-Z0-9_./-')
                [ -z "$_se_nfn" ] && _se_nfn="$_se_fn"
                _se_keep="1"
                if _rpc_jhas keep_old && [ "$(_rpc_jbool01 keep_old)" = "0" ]; then _se_keep="0"; fi
                _se_ct=$(_rpc_jval content)
                case "$_se_fn" in
                    ""|*..*|-*|/*|*inbound_server*) printf '{"status":"error","message":"Missing or invalid filename."}\n' ;;
                    *)
                        if [ -z "$_se_ct" ]; then
                            printf '{"status":"error","message":"Missing configuration content."}\n'
                        else
                            _se_ovpn="0"
                            case "$_se_fn" in *.ovpn|*.OVPN) _se_ovpn="1" ;; *.conf|*.CONF) ;; *) _se_fn="${_se_fn}.conf" ;; esac
                            _se_nfn="${_se_nfn##*/}"
                            if [ "$_se_ovpn" = "1" ]; then
                                case "$_se_nfn" in *.ovpn|*.OVPN) ;; *) _se_nfn="${_se_nfn}.ovpn" ;; esac
                                _se_dir="/etc/wgopilot/ovpn_config"
                            else
                                case "$_se_nfn" in *.conf|*.CONF) ;; *) _se_nfn="${_se_nfn}.conf" ;; esac
                                _se_dir="/etc/wgopilot/wg_config/custom/outbound_vpn"
                            fi
                            _se_base="${_se_fn##*/}"
                            _se_old=$(find "$_se_dir" /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/standby' -prune -o -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -type f -name "$_se_base" -print 2>/dev/null | head -n1)
                            [ -n "$_se_old" ] && _se_dir="${_se_old%/*}"
                            _se_tgt="${_se_dir}/${_se_nfn}"
                            _se_base_mt=$(_rpc_jval base_mtime | tr -dc '0-9')
                            [ -z "$_se_base_mt" ] && _se_base_mt=0
                            _se_chk_p="$_se_old"
                            [ -z "$_se_chk_p" ] && _se_chk_p="$_se_tgt"
                            _se_cur_mt=$(wgp_file_mtime "$_se_chk_p" 0)
                            if _rpc_check_conflict "$_se_base_mt" "$_se_cur_mt"; then
                                _se_ct=""
                            else
                            mkdir -p "$_se_dir" 2>/dev/null && chmod 700 "$_se_dir" 2>/dev/null
                            _se_old_bak=""
                            _se_u=$(umask)
                            umask 077
                            if [ -n "$_se_old" ] && [ -f "$_se_old" ]; then
                                _se_old_bak="/tmp/wgopilot_se_old_$$.bak"
                                _rpc_reg_tmp "$_se_old_bak"
                                if [ "$_se_ovpn" = "0" ]; then
                                    sh "${HELPERS_DIR}/settings_api.sh" --export-conf "$_se_old" > "$_se_old_bak" 2>/dev/null
                                    [ ! -s "$_se_old_bak" ] && cp -f "$_se_old" "$_se_old_bak" 2>/dev/null
                                else
                                    cp -f "$_se_old" "$_se_old_bak" 2>/dev/null || _se_old_bak=""
                                fi
                                [ -n "$_se_old_bak" ] && [ -f "$_se_old_bak" ] && chmod 600 "$_se_old_bak" 2>/dev/null
                            fi
                            _se_wtmp="${_se_tgt}.wtmp.$$"
                            _rpc_reg_tmp "$_se_wtmp"
                            _se_wr_ok=0
                            if printf '%s\n' "$_se_ct" > "$_se_wtmp" 2>/dev/null && sed -i '1s/^\xEF\xBB\xBF//' "$_se_wtmp" 2>/dev/null && chmod 600 "$_se_wtmp" 2>/dev/null; then
                                _se_wr_ok=1
                            else
                                rm -f "$_se_wtmp" 2>/dev/null
                                _se_ct=""
                                [ -n "$_se_old_bak" ] && rm -f "$_se_old_bak" 2>/dev/null
                                printf '{"status":"error","message":"Failed to write configuration file"}\n'
                            fi
                            umask "$_se_u"
                            if [ "$_se_wr_ok" -eq 1 ]; then
                                if [ "$_se_ovpn" = "0" ]; then
                                    if [ -n "$_se_old_bak" ] && [ -s "$_se_old_bak" ] && grep -qE '(\[PROTECTED_IN_VAULT\]|VAULT_MANAGED)' "$_se_wtmp" 2>/dev/null; then
                                        _rpc_reg_tmp "${_se_wtmp}.r"
                                        _se_u2=$(umask)
                                        umask 077
                                        { awk '
                                            NR == FNR {
                                                line = $0; sub(/\r$/, "", line)
                                                t = line; sub(/[ \t]*[#;].*$/, "", t); gsub(/^[ \t]+|[ \t]+$/, "", t)
                                                tlc = tolower(t)
                                                if (tlc == "[peer]") { p_idx++; next }
                                                eq = index(t, "=")
                                                if (eq > 0) {
                                                    k = tolower(substr(t, 1, eq - 1)); gsub(/^[ \t]+|[ \t]+$/, "", k)
                                                    v = substr(t, eq + 1); gsub(/^[ \t]+|[ \t]+$/, "", v)
                                                    if (v != "" && index(v, "[PROTECTED_IN_VAULT]") == 0 && index(v, "VAULT_MANAGED") != 1) {
                                                        if (k == "privatekey" && orig_priv == "") orig_priv = v
                                                        else if (k == "presharedkey") { orig_psk[p_idx > 0 ? p_idx : 1] = v; if (first_psk == "") first_psk = v }
                                                        else if (k == "publickey") { orig_pub[p_idx > 0 ? p_idx : 1] = v; if (first_pub == "") first_pub = v }
                                                    }
                                                }
                                                next
                                            }
                                            {
                                                line = $0; sub(/\r$/, "", line)
                                                t = line; sub(/[ \t]*[#;].*$/, "", t); gsub(/^[ \t]+|[ \t]+$/, "", t)
                                                tlc = tolower(t)
                                                if (tlc == "[peer]") { cp_idx++; print line; next }
                                                eq = index(t, "=")
                                                if (eq > 0) {
                                                    k = tolower(substr(t, 1, eq - 1)); gsub(/^[ \t]+|[ \t]+$/, "", k)
                                                    v = substr(t, eq + 1); gsub(/^[ \t]+|[ \t]+$/, "", v)
                                                    if (k == "privatekey" && (v == "[PROTECTED_IN_VAULT]" || index(v, "VAULT_MANAGED") == 1) && orig_priv != "") {
                                                        print "PrivateKey = " orig_priv; next
                                                    }
                                                    if (k == "presharedkey" && (v == "[PROTECTED_IN_VAULT]" || index(v, "VAULT_MANAGED") == 1)) {
                                                        rp = ((cp_idx in orig_psk) ? orig_psk[cp_idx] : first_psk)
                                                        if (rp != "") { print "PresharedKey = " rp; next }
                                                    }
                                                    if (k == "publickey" && v == "[PROTECTED_IN_VAULT]") {
                                                        rpub = ((cp_idx in orig_pub) ? orig_pub[cp_idx] : first_pub)
                                                        if (rpub != "") { print "PublicKey = " rpub; next }
                                                    }
                                                }
                                                print line
                                            }
                                        ' "$_se_old_bak" "$_se_wtmp" > "${_se_wtmp}.r" 2>/dev/null && chmod 600 "${_se_wtmp}.r" 2>/dev/null && mv -f "${_se_wtmp}.r" "$_se_wtmp" 2>/dev/null; } || rm -f "${_se_wtmp}.r" 2>/dev/null
                                        umask "$_se_u2"
                                    fi
                                else
                                    if [ -n "$_se_old_bak" ] && [ -f "$_se_old_bak" ] && grep -q '\[PROTECTED_IN_VAULT\]' "$_se_wtmp" 2>/dev/null; then
                                        _rpc_reg_tmp "${_se_wtmp}.r"
                                        _se_u2=$(umask)
                                        umask 077
                                        { awk '
                                            NR == FNR {
                                                line = $0
                                                sub(/\r$/, "", line)
                                                t = line; gsub(/^[ \t]+|[ \t]+$/, "", t)
                                                tlc = tolower(t)
                                                if (otag == "") {
                                                    if (tlc == "<key>" || tlc == "<tls-auth>" || tlc == "<tls-crypt>" || tlc == "<tls-crypt-v2>" || tlc == "<secret>" || tlc == "<pkcs12>" || tlc == "<auth-user-pass>" || tlc == "<http-proxy-user-pass>") {
                                                        otag = substr(tlc, 2, length(tlc) - 2)
                                                        has_blk[otag] = 1
                                                        blk[otag] = ""
                                                    }
                                                } else if (tlc == "</" otag ">") {
                                                    otag = ""
                                                } else {
                                                    blk[otag] = blk[otag] line "\n"
                                                }
                                                next
                                            }
                                            {
                                                line = $0
                                                sub(/\r$/, "", line)
                                                t = line; gsub(/^[ \t]+|[ \t]+$/, "", t)
                                                tlc = tolower(t)
                                                if (ctag == "") {
                                                    if ((tlc == "<key>" || tlc == "<tls-auth>" || tlc == "<tls-crypt>" || tlc == "<tls-crypt-v2>" || tlc == "<secret>" || tlc == "<pkcs12>" || tlc == "<auth-user-pass>" || tlc == "<http-proxy-user-pass>") && has_blk[substr(tlc, 2, length(tlc) - 2)]) {
                                                        ctag = substr(tlc, 2, length(tlc) - 2)
                                                        open_ln = line
                                                        inner = ""
                                                        raw_buf = line "\n"
                                                        next
                                                    }
                                                    print line
                                                } else if (tlc == "</" ctag ">") {
                                                    if (inner == "[PROTECTED_IN_VAULT]") {
                                                        print open_ln
                                                        printf "%s", blk[ctag]
                                                        print line
                                                    } else {
                                                        printf "%s", raw_buf line "\n"
                                                    }
                                                    ctag = ""
                                                    raw_buf = ""
                                                } else {
                                                    inner = inner t
                                                    raw_buf = raw_buf line "\n"
                                                }
                                            }
                                            END {
                                                if (ctag != "") printf "%s", raw_buf
                                            }
                                        ' "$_se_old_bak" "$_se_wtmp" > "${_se_wtmp}.r" 2>/dev/null && chmod 600 "${_se_wtmp}.r" 2>/dev/null && mv -f "${_se_wtmp}.r" "$_se_wtmp" 2>/dev/null; } || rm -f "${_se_wtmp}.r" 2>/dev/null
                                        umask "$_se_u2"
                                    fi
                                fi
                                _se_ct=""
                                [ -n "$_se_old_bak" ] && rm -f "$_se_old_bak" 2>/dev/null
                                _se_san_ok=1
                                if [ "$_se_ovpn" = "1" ]; then
                                    _rpc_reg_tmp "${_se_wtmp}.san"
                                    _se_u3=$(umask)
                                    umask 077
                                    if awk '
                                        BEGIN { in_cred = "" }
                                        {
                                            sub(/\r$/, "")
                                            line = $0
                                            lead = line
                                            sub(/^[ \t]+/, "", lead)
                                            if (lead == "") { print line; next }
                                            lead_lc = tolower(lead)
                                            if (in_cred != "") {
                                                t_chk = lead_lc
                                                sub(/[ \t]+$/, "", t_chk)
                                                if (t_chk == "</" in_cred ">") in_cred = ""
                                                print line
                                                next
                                            }
                                            c0 = substr(lead, 1, 1)
                                            if (c0 == "#" || c0 == ";") { print line; next }
                                            if (lead_lc ~ /^<\/?[a-z0-9_-]+>[ \t]*$/) {
                                                t_chk = lead_lc
                                                sub(/[ \t]+$/, "", t_chk)
                                                if (t_chk == "<auth-user-pass>" || t_chk == "<http-proxy-user-pass>") {
                                                    in_cred = substr(t_chk, 2, length(t_chk) - 2)
                                                }
                                                print line
                                                next
                                            }
                                            lc = lead_lc
                                            sub(/^--/, "", lc)
                                            l0 = substr(lc, 1, 1)
                                            if (l0 == "\"" || l0 == "\047") next
                                            tok = lc
                                            sub(/[ \t].*$/, "", tok)
                                            if (index(tok, "\\") > 0 || index(tok, "\f") > 0 || index(tok, "\v") > 0 || index(tok, "\r") > 0 || tok ~ /[\001-\037\177]/) next
                                        }
                                        lc ~ /^(script-security|up|down|route-up|route-pre-down|ipchange|tls-verify|auth-user-pass-verify|client-connect|client-disconnect|learn-address|plugin|setenv|setenv-safe|cd|chroot|config|management|up-restart|down-pre|iproute|dns-updown|pkcs11-providers|engine|tls-export-cert|status|log|log-append|ifconfig-pool-persist|writepid|daemon|askpass|http-proxy-user-pass|replay-persist)([ \t]|$)/ { next }
                                        lc ~ /^auth-user-pass[ \t]+[^ \t]/ { print "auth-user-pass"; next }
                                        lc ~ /^(http-proxy|socks-proxy)[ \t]+/ {
                                            if (index(lead, "\f") > 0 || index(lead, "\v") > 0 || index(lead, "\r") > 0 || lead ~ /[\001-\010\013-\037\177]/) next
                                            n = split(lead, pt, /[ \t]+/)
                                            if (n > 3) { print pt[1] " " pt[2] " " pt[3]; next }
                                        }
                                        { print line }
                                    ' "$_se_wtmp" > "${_se_wtmp}.san" 2>/dev/null && chmod 600 "${_se_wtmp}.san" 2>/dev/null && mv -f "${_se_wtmp}.san" "$_se_wtmp" 2>/dev/null; then
                                        :
                                    else
                                        rm -f "${_se_wtmp}.san" 2>/dev/null
                                        _se_san_ok=0
                                    fi
                                    umask "$_se_u3"
                                fi
                                if [ "$_se_san_ok" -ne 1 ]; then
                                    rm -f "$_se_wtmp" 2>/dev/null
                                    printf '{"status":"error","message":"Failed to sanitize OpenVPN profile."}\n'
                                elif command -v validate_vpn_profile_file >/dev/null 2>&1 && ! validate_vpn_profile_file "$_se_wtmp" "$_se_ovpn" 0; then
                                    rm -f "$_se_wtmp" 2>/dev/null
                                    printf '{"status":"error","message":"%s"}\n' "$(jesc "${VPN_PROFILE_ERR:-Invalid VPN configuration profile.}")"
                                elif ! mv -f "$_se_wtmp" "$_se_tgt" 2>/dev/null; then
                                    rm -f "$_se_wtmp" 2>/dev/null
                                    printf '{"status":"error","message":"Failed to write configuration file"}\n'
                                else
                                    chmod 600 "$_se_tgt" 2>/dev/null
                                    if [ "$_se_ovpn" = "0" ]; then
                                        sh "${HELPERS_DIR}/settings_api.sh" --scrub-conf "$_se_tgt" >/dev/null 2>&1
                                    fi
                                    if [ "$_se_keep" = "0" ] && [ -n "$_se_old" ] && [ "$_se_old" != "$_se_tgt" ]; then
                                        sh "${HELPERS_DIR}/settings_api.sh" --delete-conf-secrets "$_se_old" >/dev/null 2>&1
                                        rm -f "$_se_old" 2>/dev/null
                                    fi
                                    _rpc_invalidate_caches
                                    _se_masked=$(_rpc_mask_conf "$_se_tgt" "$_se_ovpn")
                                    _se_new_mt=$(wgp_file_mtime "$_se_tgt" 0)
                                    printf '{"status":"ok","filename":"%s","old_filename":"%s","path":"%s","content":"%s","mtime":%s,"message":"Configuration saved."}\n' \
                                        "$(jesc "$_se_nfn")" "$(jesc "$_se_fn")" "$(jesc "$_se_tgt")" "$(_rpc_jesc_ml "$_se_masked")" "$_se_new_mt"
                                fi
                            fi
                            fi
                        fi
                        ;;
                esac
                ;;
            saveServerConfig)
                _ss_host=$(_rpc_jval hostname | tr -cd 'a-zA-Z0-9_.-')
                _ss_ip=$(_rpc_jval ip | tr -cd '0-9a-fA-F.:')
                _ss_pub=$(_rpc_jval pubkey | tr -cd 'a-zA-Z0-9+/=')
                _ss_city=$(_rpc_jval city | tr -cd 'a-zA-Z0-9_:- ')
                [ -z "$_ss_city" ] && _ss_city="saved"
                if [ -z "$_ss_host" ] && [ -z "$_ss_ip" ]; then
                    printf '{"status":"error","message":"Missing server hostname or IP"}\n'
                elif { [ -n "$_ss_host" ] && ! printf '%s\n' "$_ss_host" | grep -qE '^[a-zA-Z0-9]'; } || { [ -n "$_ss_ip" ] && ! printf '%s\n' "$_ss_ip" | grep -qE '^[0-9a-fA-F]'; }; then
                    printf '{"status":"error","message":"Invalid server hostname or IP address."}\n'
                else
                    _ss_iface=$(get_config_value "INTERFACE" "wgopilot" 2>/dev/null | tr -cd 'a-zA-Z0-9_.-')
                    [ -z "$_ss_iface" ] && _ss_iface="wgopilot"
                    _ss_prov=$(get_active_session_var "ACTIVE_PROVIDER" "$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null)" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                    [ -z "$_ss_prov" ] && _ss_prov="nordvpn"
                    _ss_c1="${_ss_city%%:*}"
                    _ss_cc=""
                    case "$_ss_city" in *:*) _ss_cc="${_ss_city#*:}" ;; esac
                    _ss_fold=$(sh -c '. "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; format_city_conf_folder "$1" "$2"' _ "$_ss_c1" "$_ss_cc" 2>/dev/null | tr -cd 'a-zA-Z0-9_-')
                    [ -z "$_ss_fold" ] && _ss_fold="saved"

                    _ss_priv=$(uci -q get "network.${_ss_iface}.private_key" 2>/dev/null | tr -d '\r\n')
                    case "$_ss_priv" in
                        ""|*PROTECTED*|VAULT_MANAGED*)
                            _ss_priv=$(sh -c '. "'"${HELPERS_DIR}"'/vault.sh" 2>/dev/null; vault_get_secret "$1"' _ "$_ss_prov" 2>/dev/null | tr -d '\r\n')
                            ;;
                    esac
                    [ -z "$_ss_priv" ] && _ss_priv="VAULT_MANAGED_KEY"

                    _ss_addr=$(uci -q get "network.${_ss_iface}.addresses" 2>/dev/null | tr ' ' ',' | tr -d '\r\n')
                    [ -z "$_ss_addr" ] && _ss_addr=$(get_config_value "INTERNAL_IP" "" 2>/dev/null)
                    if [ -z "$_ss_addr" ]; then
                        _ss_live_ip=$(ip -4 -br addr show dev "$_ss_iface" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/) {print $i; exit}}')
                        if [ -n "$_ss_live_ip" ]; then
                            case "$_ss_live_ip" in */*) _ss_addr="$_ss_live_ip" ;; *) _ss_addr="${_ss_live_ip}/32" ;; esac
                        fi
                    fi
                    [ -z "$_ss_addr" ] && _ss_addr=$(sh "${HELPERS_DIR}/providers/${_ss_prov}.sh" get_default_client_ip 2>/dev/null | tr -d '\r\n')
                    [ -z "$_ss_addr" ] && _ss_addr="10.5.0.2/32"

                    _ss_dns=$(uci -q get "network.${_ss_iface}.dns" 2>/dev/null | tr '\r\n' '  ' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                    [ -z "$_ss_dns" ] && _ss_dns=$(get_config_value "DNS" "" 2>/dev/null)
                    [ -z "$_ss_dns" ] && _ss_dns=$(get_config_value "CUSTOM_DNS" "" 2>/dev/null)
                    [ -z "$_ss_dns" ] && _ss_dns=$(sh "${HELPERS_DIR}/providers/${_ss_prov}.sh" get_default_dns 2>/dev/null | tr -d '\r\n')
                    [ -z "$_ss_dns" ] && _ss_dns="1.1.1.1, 1.0.0.1"
                    _ss_addr_fmt=$(printf '%s' "$_ss_addr" | sed 's/[[:space:]]\+/, /g')
                    _ss_dns_fmt=$(printf '%s' "$_ss_dns" | sed 's/[[:space:]]\+/, /g')

                    _ss_mtu=$(get_config_value "MTU" "" 2>/dev/null | tr -dc '0-9')
                    [ -n "$_ss_mtu" ] && [ "$_ss_mtu" -ge 1200 ] 2>/dev/null || _ss_mtu=""
                    [ -z "$_ss_mtu" ] && _ss_mtu=$(tr -dc '0-9' < "/sys/class/net/${_ss_iface}/mtu" 2>/dev/null)
                    [ -n "$_ss_mtu" ] && [ "$_ss_mtu" -ge 1200 ] 2>/dev/null || _ss_mtu=""
                    [ -z "$_ss_mtu" ] && _ss_mtu=$(uci -q get "network.${_ss_iface}.mtu" 2>/dev/null | tr -dc '0-9')
                    [ -n "$_ss_mtu" ] && [ "$_ss_mtu" -ge 1200 ] 2>/dev/null || _ss_mtu="1350"
                    _ss_ka=$(get_config_value "KEEPALIVE" "25" 2>/dev/null | tr -dc '0-9')
                    [ -z "$_ss_ka" ] && _ss_ka="25"

                    if { [ -z "$_ss_pub" ] || printf '%s' "$_ss_pub" | grep -q 'PROTECTED'; } && [ -n "$_ss_host" ]; then
                        _ss_pub=$(sh "${HELPERS_DIR}/lookup_city.sh" "$_ss_host" 2>/dev/null | sed -n 's/^PUBKEY=//p' | head -n1 | tr -d '\r\n')
                    fi
                    if [ -z "$_ss_pub" ] || printf '%s' "$_ss_pub" | grep -q 'PROTECTED'; then
                        _ss_pub=$(get_config_value "PUBKEY" "" 2>/dev/null)
                        [ -z "$_ss_pub" ] && _ss_pub=$(uci -q get "network.${_ss_iface}.public_key" 2>/dev/null | tr -d '\r\n')
                    fi

                    _ss_port=$(get_config_value "WG_ENDPOINT_PORT" "" 2>/dev/null | tr -dc '0-9')
                    [ -z "$_ss_port" ] && _ss_port=$(get_config_value "WG_PORT" "" 2>/dev/null | tr -dc '0-9')
                    [ -z "$_ss_port" ] && _ss_port=$(sh "${HELPERS_DIR}/providers/${_ss_prov}.sh" get_default_port 2>/dev/null | tr -dc '0-9')
                    [ -z "$_ss_port" ] && _ss_port="51820"
                    _ss_ep="${_ss_ip:-$_ss_host}"
                    _ss_short="${_ss_host%%.*}"
                    [ -z "$_ss_short" ] && _ss_short=$(printf '%s' "$_ss_ip" | tr -c '0-9a-zA-Z_-' '_')
                    _ss_dir="/etc/wgopilot/wg_config/${_ss_prov}/${_ss_fold}"
                    [ "$_ss_prov" = "custom" ] && _ss_dir="/etc/wgopilot/wg_config/custom/outbound_vpn"
                    mkdir -p "$_ss_dir" 2>/dev/null && chmod 700 "$_ss_dir" 2>/dev/null
                    _ss_tgt="${_ss_dir}/${_ss_short}.conf"
                    _ss_tmp="${_ss_tgt}.tmp.$$"
                    _rpc_reg_tmp "$_ss_tmp"
                    _ss_u=$(umask)
                    umask 077
                    if cat << EOF_CONF > "$_ss_tmp" 2>/dev/null && chmod 600 "$_ss_tmp" 2>/dev/null && mv -f "$_ss_tmp" "$_ss_tgt" 2>/dev/null; then
# WGOPilot Saved Server Profile (${_ss_host:-$_ss_ip})
# Provider: ${_ss_prov} | City: ${_ss_city} (${_ss_fold})
[Interface]
PrivateKey = ${_ss_priv}
Address = ${_ss_addr_fmt}
DNS = ${_ss_dns_fmt}
MTU = ${_ss_mtu}

[Peer]
PublicKey = ${_ss_pub}
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = ${_ss_ep}:${_ss_port}
PersistentKeepalive = ${_ss_ka}
EOF_CONF
                        chmod 600 "$_ss_tgt" 2>/dev/null
                    else
                        rm -f "$_ss_tmp" 2>/dev/null
                    fi
                    umask "$_ss_u"
                    _ss_priv=""
                    _rpc_invalidate_caches
                    sh "${HELPERS_DIR}/settings_api.sh" --scrub-conf "$_ss_tgt" >/dev/null 2>&1
                    printf '{"status":"ok","filename":"%s.conf","path":"%s","message":"Saved %s.conf to %s!"}\n' "$(jesc "$_ss_short")" "$(jesc "$_ss_tgt")" "$(jesc "$_ss_short")" "$(jesc "$_ss_tgt")"
                fi
                ;;
            activateConfig)
                _ac_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_./-')
                case "$_ac_fn" in
                    ""|*..*|-*|/*) printf '{"status":"error","message":"Invalid configuration filename."}\n' ;;
                    *.ovpn|*.OVPN) printf '{"status":"error","message":"OpenVPN (.ovpn) profiles must be activated via activateOvpnProfile."}\n' ;;
                    [a-zA-Z0-9]*)
                        if _rpc_is_locked; then
                            _rpc_busy_json
                        else
                            _ac_base="${_ac_fn##*/}"
                            _ac_match=""
                            if [ -f "/etc/wgopilot/wg_config/${_ac_fn}" ]; then
                                _ac_match="/etc/wgopilot/wg_config/${_ac_fn}"
                            elif [ -f "/etc/wgopilot/wg_config/${_ac_fn}.conf" ]; then
                                _ac_match="/etc/wgopilot/wg_config/${_ac_fn}.conf"
                            else
                                _ac_match=$(find /etc/wgopilot/wg_config -path '/etc/wgopilot/wg_config/custom/inbound_server' -prune -o -path '/etc/wgopilot/wg_config/standby' -prune -o -type f \( -name "$_ac_base" -o -name "${_ac_base}.conf" \) -print 2>/dev/null | head -n1)
                            fi
                            if [ -z "$_ac_match" ] || [ ! -f "$_ac_match" ]; then
                                printf '{"status":"error","message":"Configuration file '\''%s'\'' not found."}\n' "$(jesc "$_ac_base")"
                            elif command -v validate_vpn_profile_file >/dev/null 2>&1 && ! validate_vpn_profile_file "$_ac_match" 0 0; then
                                printf '{"status":"error","message":"%s"}\n' "$(jesc "${VPN_PROFILE_ERR:-Invalid WireGuard configuration profile.}")"
                            else
                                _rpc_reserve_lock
                                _rpc_bg_run "activateConfig (${_ac_base})" 1 sh "${HELPERS_DIR}/config_picker.sh" --connect "$_ac_match"
                                printf '{"status":"ok","activating":"%s","path":"%s"}\n' "$(jesc "$_ac_fn")" "$(jesc "$_ac_match")"
                            fi
                        fi
                        ;;
                    *)
                        printf '{"status":"error","message":"Invalid configuration filename."}\n'
                        ;;
                esac
                ;;

            # ---- OpenVPN Engine ----
            getOvpnStatus)
                _rpc_exec_json '{"status":"error","protocol":"wireguard"}' sh "${HELPERS_DIR}/openvpn_engine.sh" --status-json
                ;;
            manageOvpnPackage)
                _op_act=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                _op_purge=""
                [ "$_op_act" = "remove" ] && [ "$(_rpc_jbool01 purge_data)" = "1" ] && _op_purge="--remove-data"
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    if [ -n "$_op_purge" ]; then
                        _rpc_launch_async_job "ovpn_pkg" "OpenVPN package management failed" sh "${HELPERS_DIR}/openvpn_engine.sh" --pkg "$_op_act" "$_op_purge"
                    else
                        _rpc_launch_async_job "ovpn_pkg" "OpenVPN package management failed" sh "${HELPERS_DIR}/openvpn_engine.sh" --pkg "$_op_act"
                    fi
                else
                    if [ -n "$_op_purge" ]; then
                        _rpc_exec_json "OpenVPN package management failed" sh "${HELPERS_DIR}/openvpn_engine.sh" --pkg "$_op_act" "$_op_purge"
                    else
                        _rpc_exec_json "OpenVPN package management failed" sh "${HELPERS_DIR}/openvpn_engine.sh" --pkg "$_op_act"
                    fi
                fi
                ;;
            saveOvpnCredentials)
                _oc_prov=$(_rpc_jval provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_oc_prov" ] && _oc_prov="nordvpn"
                _oc_user=$(_rpc_jval username | tr -d '\r\n')
                _oc_pass=$(_rpc_jval password | tr -d '\r\n')
                (
                    WGOPILOT_SECRET_PAYLOAD="$_oc_pass"
                    export WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to save OpenVPN credentials" sh "${HELPERS_DIR}/openvpn_engine.sh" --save-creds "$_oc_prov" "$_oc_user" "@env"
                )
                _oc_user=""; _oc_pass=""
                ;;
            deleteOvpnCredentials)
                _od_prov=$(_rpc_jval provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                if _rpc_jhas provider && [ -z "$_od_prov" ]; then
                    printf '{"status":"error","message":"Invalid provider name."}\n'
                else
                    [ -z "$_od_prov" ] && _od_prov="nordvpn"
                    _rpc_exec_json "Failed to delete OpenVPN credentials" sh "${HELPERS_DIR}/openvpn_engine.sh" --del-creds "$_od_prov"
                fi
                ;;
            importOvpnProfile)
                _io_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9._-')
                _io_pr=$(_rpc_jval provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_io_pr" ] && _io_pr="custom"
                _io_ct=$(_rpc_jval content)
                if [ -z "$_io_fn" ] || [ -z "$_io_ct" ]; then
                    printf '{"status":"error","message":"Missing filename or content"}\n'
                else
                    _io_tmp="/tmp/wgopilot_ovpn_import_$$.tmp"
                    _rpc_reg_tmp "$_io_tmp"
                    _io_u=$(umask)
                    umask 077
                    printf '%s\n' "$_io_ct" > "$_io_tmp" 2>/dev/null
                    chmod 600 "$_io_tmp" 2>/dev/null
                    umask "$_io_u"
                    _io_ct=""
                    _io_res=$(_rpc_exec_json "Failed to import .ovpn profile" sh "${HELPERS_DIR}/openvpn_engine.sh" --import "$_io_fn" "$_io_pr" "$_io_tmp")
                    rm -f "$_io_tmp" 2>/dev/null
                    printf '%s\n' "$_io_res"
                fi
                ;;
            deleteOvpnProfile)
                _do_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9._-')
                _rpc_exec_json "Failed to delete .ovpn profile" sh "${HELPERS_DIR}/openvpn_engine.sh" --delete "$_do_fn"
                ;;
            activateOvpnProfile)
                _ao_raw_fn=$(_rpc_jval filename)
                [ -z "$_ao_raw_fn" ] && _ao_raw_fn=$(_rpc_jval profile)
                _ao_fn=$(printf '%s' "$_ao_raw_fn" | tr -cd 'a-zA-Z0-9._/-')
                _ao_pr=$(_rpc_jval protocol | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
                _ao_ac=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                case "$_ao_raw_fn" in
                    *..*) printf '{"status":"error","message":"Invalid OpenVPN profile path."}\n' ;;
                    *)
                        if [ -n "$_ao_ac" ] && [ "$_ao_ac" != "up" ] && [ "$_ao_ac" != "down" ]; then
                            printf '{"status":"error","message":"Invalid OpenVPN action."}\n'
                        elif _rpc_is_locked; then
                            _rpc_busy_json
                        elif [ "$_ao_ac" = "down" ]; then
                            _rpc_invalidate_caches
                            WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to disconnect OpenVPN" sh "${HELPERS_DIR}/openvpn_engine.sh" --down intentional_down
                        else
                            _rpc_invalidate_caches
                            WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to connect OpenVPN" sh "${HELPERS_DIR}/openvpn_engine.sh" --up "$_ao_fn" "$_ao_pr"
                        fi
                        ;;
                esac
                ;;
            setTunnelProtocol)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                _tp_pr_raw=$(_rpc_jval protocol | tr -d ' \t\r\n')
                _tp_pr=$(printf '%s' "$_tp_pr_raw" | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
                _tp_fb=""
                _tp_err=""
                if [ -n "$_tp_pr_raw" ]; then
                    case "$_tp_pr" in
                        wireguard|wg|amneziawg|awg) _tp_pr="wireguard" ;;
                        openvpn_udp|ovpn|ovpn_udp) _tp_pr="openvpn_udp" ;;
                        openvpn_tcp|ovpn_tcp) _tp_pr="openvpn_tcp" ;;
                        *) _tp_err="Invalid tunnel protocol. Use: wireguard, amneziawg, openvpn_udp, or openvpn_tcp." ;;
                    esac
                fi
                if [ -z "$_tp_err" ] && _rpc_jhas stealth_fallback; then
                    _tp_fb_raw=$(_rpc_jval stealth_fallback)
                    if [ -n "$_tp_fb_raw" ] && ! _rpc_is_bool_like "$_tp_fb_raw"; then
                        _tp_err="Invalid stealth_fallback value."
                    else
                        [ -n "$_tp_fb_raw" ] && _tp_fb=$(_rpc_jbool01 stealth_fallback)
                    fi
                fi
                _tp_pf=$(_rpc_jval profile | tr -cd 'a-zA-Z0-9._/-')
                case "$_tp_pf" in *..*|-*|/*) _tp_pf="" ;; esac
                if [ -z "$_tp_err" ] && [ -z "$_tp_pr" ] && [ -n "$_tp_pf" ]; then
                    _tp_pr=$(get_config_value "TUNNEL_PROTOCOL" "wireguard" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
                    case "$_tp_pr" in
                        ""|wireguard|wg|amneziawg|awg) _tp_pr="wireguard" ;;
                        openvpn_udp|ovpn|ovpn_udp) _tp_pr="openvpn_udp" ;;
                        openvpn_tcp|ovpn_tcp) _tp_pr="openvpn_tcp" ;;
                        *) _tp_pr="wireguard" ;;
                    esac
                fi
                if [ -n "$_tp_err" ]; then
                    printf '{"status":"error","message":"%s"}\n' "$(jesc "$_tp_err")"
                elif [ -z "$_tp_pr" ] && [ -z "$_tp_fb" ] && [ -z "$_tp_pf" ]; then
                    printf '{"status":"error","message":"Missing tunnel protocol or profile."}\n'
                else
                    _tp_fb_err=0
                    if [ -n "$_tp_fb" ] && [ -z "$_tp_pr" ] && [ -z "$_tp_pf" ]; then
                        _tp_fb_res=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to update stealth fallback" sh "${HELPERS_DIR}/openvpn_engine.sh" --set-fallback "$_tp_fb")
                        case "$_tp_fb_res" in
                            *'"status":"error"'*|*'"status": "error"'*)
                                _tp_fb_err=1
                                printf '%s\n' "$_tp_fb_res"
                                ;;
                        esac
                    fi
                    if [ "$_tp_fb_err" -eq 0 ]; then
                        if [ -n "$_tp_pr" ] || [ -n "$_tp_pf" ]; then
                            _tp_out=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Failed to set tunnel protocol" sh "${HELPERS_DIR}/openvpn_engine.sh" --set-protocol "$_tp_pr" "$_tp_fb" "$_tp_pf")
                            _rpc_invalidate_caches
                            printf '%s\n' "$_tp_out"
                        else
                            _rpc_invalidate_caches
                            printf '{"status":"ok"}\n'
                        fi
                    fi
                fi
                fi
                ;;

            # ---- Split-Tunneling, Presets, Domains & Network Interfaces ----
            getSplitTunnel)
                _gst_base=$(_rpc_exec_json '{"status":"ok","rules":[],"devices":[],"presets":[]}' sh "${HELPERS_DIR}/split_tunnel.sh" --devices-json)
                _gst_doms="[]"
                if [ -s /etc/wgopilot_domains.conf ]; then
                    _gst_doms=$(awk '
                        BEGIN { printf "["; first = 1 }
                        {
                            gsub(/\r/, "")
                            gsub(/^[ \t]+|[ \t]+$/, "")
                            if (length($0) == 0 || substr($0, 1, 1) == "#") next
                            gsub(/\\/, "\\\\")
                            gsub(/"/, "\\\"")
                            if (!first) printf ","
                            printf "\"%s\"", $0
                            first = 0
                        }
                        END { printf "]" }
                    ' /etc/wgopilot_domains.conf 2>/dev/null)
                    [ -z "$_gst_doms" ] && _gst_doms="[]"
                fi
                _gst_tree="[]"
                if [ -s /etc/wgopilot/bypass_tree.json ]; then
                    _gst_tr_raw=$(tr -d '\r\n' < /etc/wgopilot/bypass_tree.json 2>/dev/null | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                    case "$_gst_tr_raw" in
                        \[*\]) _gst_tree="$_gst_tr_raw" ;;
                    esac
                fi
                _gst_dnsm="false"
                if dnsmasq -v 2>/dev/null | grep -qE 'nftset|ipset'; then
                    _gst_dnsm="true"
                fi
                _gst_subs="[]"
                if [ -s /etc/wgopilot_domains.conf ]; then
                    _gst_subs=$(awk '
                        BEGIN { printf "["; first = 1 }
                        {
                            gsub(/\r/, "")
                            gsub(/^[ \t]+|[ \t]+$/, "")
                            if (length($0) == 0 || substr($0, 1, 1) == "#") next
                            if ($0 ~ /\/[0-9]+$/ && !seen[$0]) {
                                seen[$0] = 1
                                gsub(/\\/, "\\\\"); gsub(/"/, "\\\"")
                                if (!first) printf ","
                                printf "\"%s\"", $0
                                first = 0
                            }
                        }
                        END { printf "]" }
                    ' /etc/wgopilot_domains.conf 2>/dev/null)
                    [ -z "$_gst_subs" ] && _gst_subs="[]"
                fi
                _gst_head=$(printf '%s' "$_gst_base" | tr -d '\r\n' | sed 's/[[:space:]]*$//')
                case "$_gst_head" in
                    *\})
                        _gst_head="${_gst_head%\}}"
                        printf '%s,"domains":%s,"bypass_tree":%s,"dnsmasq_full_installed":%s,"subnets":%s}\n' \
                            "$_gst_head" "$_gst_doms" "$_gst_tree" "$_gst_dnsm" "$_gst_subs"
                        ;;
                    *)
                        printf '%s\n' "$_gst_base"
                        ;;
                esac
                ;;
            addDeviceBypass)
                _adb_ip=$(_rpc_jval ip | tr -cd '0-9./')
                _adb_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_. -')
                if [ -z "$_adb_ip" ]; then
                    printf '{"status":"error","message":"Missing IP"}\n'
                else
                    _rpc_exec_json "{\"status\":\"error\",\"ip\":\"${_adb_ip}\",\"bypassed\":false,\"message\":\"Failed to add device bypass rule\"}" sh "${HELPERS_DIR}/split_tunnel.sh" --add-device-bypass "$_adb_ip" "$_adb_nm"
                fi
                ;;
            removeDeviceBypass)
                _rdb_ip=$(_rpc_jval ip | tr -cd '0-9./')
                if [ -z "$_rdb_ip" ]; then
                    printf '{"status":"error","message":"Missing IP"}\n'
                else
                    _rpc_exec_json "{\"status\":\"error\",\"ip\":\"${_rdb_ip}\",\"message\":\"Failed to remove device bypass rule\"}" sh "${HELPERS_DIR}/split_tunnel.sh" --remove-device-bypass "$_rdb_ip"
                fi
                ;;
            setDeviceName)
                _sdn_tgt=$(_rpc_jval target | tr -d ' \t\r\n')
                _sdn_mac=$(_rpc_jval mac | tr 'A-Z' 'a-z' | tr -cd '0-9a-f:*')
                _sdn_ip=$(_rpc_jval ip | tr -cd '0-9./')
                if [ -z "$_sdn_mac" ] && [ -z "$_sdn_ip" ] && [ -n "$_sdn_tgt" ]; then
                    case "$_sdn_tgt" in
                        *:*) _sdn_mac=$(printf '%s' "$_sdn_tgt" | tr 'A-Z' 'a-z' | tr -cd '0-9a-f:*') ;;
                        *)   _sdn_ip=$(printf '%s' "$_sdn_tgt" | tr -cd '0-9./') ;;
                    esac
                fi
                _sdn_nm=$(_rpc_jval name | tr -d '\r\n|"')
                _sdn_valid=0
                if [ -n "$_sdn_mac" ] && printf '%s\n' "$_sdn_mac" | grep -qE '^([0-9a-f]{2}:){5}[0-9a-f]{2}$|^[*]$'; then
                    _sdn_valid=1
                fi
                if [ -n "$_sdn_ip" ] && printf '%s\n' "$_sdn_ip" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]{1,2})?$'; then
                    _sdn_valid=1
                fi
                if [ -z "$_sdn_mac" ] && [ -z "$_sdn_ip" ]; then
                    printf '{"status":"error","message":"Missing MAC or IP"}\n'
                elif [ "$_sdn_valid" -eq 0 ]; then
                    printf '{"status":"error","message":"Invalid MAC or IPv4 address."}\n'
                else
                    _rpc_exec_json "Could not save device name" sh "${HELPERS_DIR}/split_tunnel.sh" --set-device-name "$_sdn_mac" "$_sdn_ip" "$_sdn_nm"
                fi
                ;;
            addServicePreset)
                _asp_s=$(_rpc_jval service | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                if [ -z "$_asp_s" ]; then
                    printf '{"status":"error","message":"Missing service key"}\n'
                else
                    _rpc_exec_json "Preset could not be applied" sh "${HELPERS_DIR}/split_tunnel.sh" --preset "$_asp_s"
                fi
                ;;
            getServicePresets)
                _gsp_raw=$(_rpc_exec_json '{"status":"ok","presets":[]}' sh "${HELPERS_DIR}/split_tunnel.sh" --list-presets)
                _gsp_out=$(_rpc_attach_bypass_tree "$_gsp_raw")
                _gsp_mt=$(_rpc_presets_mtime)
                case "$_gsp_out" in
                    *\}) printf '%s,"mtime":%s}\n' "${_gsp_out%\}}" "$_gsp_mt" ;;
                    *) printf '%s\n' "$_gsp_out" ;;
                esac
                ;;
            saveServicePreset)
                _ssp_base_mt=$(_rpc_jval base_mtime | tr -dc '0-9')
                [ -z "$_ssp_base_mt" ] && _ssp_base_mt=0
                _ssp_cur_mt=$(_rpc_presets_mtime)
                if _rpc_check_conflict "$_ssp_base_mt" "$_ssp_cur_mt"; then
                    :
                else
                _ssp_tree=$(_rpc_jval tree_json)
                _ssp_apply=$(_rpc_jval apply_domains | tr -cd '01')
                if [ -n "$_ssp_tree" ] || [ "$_ssp_apply" = "1" ]; then
                    _ssp_bad_tree=0
                    if [ -n "$_ssp_tree" ]; then
                        _ssp_tt=$(printf '%s' "$_ssp_tree" | jsonfilter -t '@' 2>/dev/null)
                        [ "$_ssp_tt" != "array" ] && _ssp_bad_tree=1
                    fi
                    if [ "$_ssp_bad_tree" -eq 1 ]; then
                        printf '{"status":"error","message":"Invalid bypass tree format"}\n'
                    else
                        mkdir -p /etc/wgopilot 2>/dev/null
                        _ssp_bt_ok=1
                        if [ -n "$_ssp_tree" ]; then
                            if acquire_file_lock "bypass_tree" 5; then
                                _ssp_tu=$(umask)
                                umask 077
                                if printf '%s\n' "$_ssp_tree" > "/etc/wgopilot/bypass_tree.json.tmp.$$" 2>/dev/null && \
                                    chmod 600 "/etc/wgopilot/bypass_tree.json.tmp.$$" 2>/dev/null && \
                                    mv -f "/etc/wgopilot/bypass_tree.json.tmp.$$" /etc/wgopilot/bypass_tree.json 2>/dev/null; then
                                    :
                                else
                                    rm -f "/etc/wgopilot/bypass_tree.json.tmp.$$" 2>/dev/null
                                    _ssp_bt_ok=0
                                fi
                                umask "$_ssp_tu"
                                release_file_lock "bypass_tree"
                            else
                                _ssp_bt_ok=0
                            fi
                        fi
                        if [ "$_ssp_bt_ok" -ne 1 ]; then
                            printf '{"status":"error","message":"Failed to save service presets tree."}\n'
                        else
                        if [ "$_ssp_apply" = "1" ]; then
                            _ssp_sel=$(_rpc_jval selected_domains)
                            _ssp_unsel=$(_rpc_jval unselected_domains)
                            if acquire_file_lock "domains" 5; then
                                [ -f /etc/wgopilot_domains.conf ] || touch /etc/wgopilot_domains.conf 2>/dev/null
                                _ssp_du=$(umask)
                                umask 077
                                awk -v sel="$_ssp_sel" -v unsel="$_ssp_unsel" '
                                    BEGIN {
                                        n1 = split(unsel, u, /[\r\n,;|\t ]+/)
                                        for (i = 1; i <= n1; i++) if (length(u[i])) umap[tolower(u[i])] = 1
                                    }
                                    {
                                        gsub(/^[ \t\r]+|[ \t\r]+$/, "")
                                        if (length($0) == 0 || substr($0, 1, 1) == "#") next
                                        k = tolower($0)
                                        if (umap[k]) next
                                        if (!seen[k]) { seen[k] = 1; print $0 }
                                    }
                                    END {
                                        n2 = split(sel, s, /[\r\n,;|\t ]+/)
                                        for (i = 1; i <= n2; i++) {
                                            d = tolower(s[i]); gsub(/[^a-z0-9.\/_-]/, "", d)
                                            if (length(d) && !seen[d]) { seen[d] = 1; print d }
                                        }
                                    }
                                ' /etc/wgopilot_domains.conf > "/etc/wgopilot_domains.conf.tmp.$$" 2>/dev/null && \
                                    chmod 600 "/etc/wgopilot_domains.conf.tmp.$$" 2>/dev/null && \
                                    mv -f "/etc/wgopilot_domains.conf.tmp.$$" /etc/wgopilot_domains.conf 2>/dev/null || \
                                    rm -f "/etc/wgopilot_domains.conf.tmp.$$" 2>/dev/null
                                umask "$_ssp_du"
                                release_file_lock "domains"
                            fi
                            if [ -n "$(printf '%s' "$_ssp_unsel" | tr -d ' \t\r\n,;|')" ]; then
                                _rpc_bg_run "saveServicePreset domain_bypass" 0 sh "${HELPERS_DIR}/domain_bypass.sh" --apply flush
                            else
                                _rpc_bg_run "saveServicePreset domain_bypass" 0 sh "${HELPERS_DIR}/domain_bypass.sh" --apply
                            fi
                        else
                            _rpc_invalidate_caches
                        fi
                        _ssp_out_bt=$(_rpc_load_bypass_tree_json)
                        [ -z "$_ssp_out_bt" ] && _ssp_out_bt="[]"
                        _ssp_new_mt=$(_rpc_presets_mtime)
                        printf '{"status":"ok","bypass_tree":%s,"mtime":%s}\n' "$_ssp_out_bt" "$_ssp_new_mt"
                        fi
                    fi
                else
                    _ssp_k=$(_rpc_jval key | tr -d '\r\n')
                    _ssp_ic=$(_rpc_jval icon | tr -d '\r\n')
                    [ -z "$_ssp_ic" ] && _ssp_ic="⚡"
                    _ssp_tl=$(_rpc_jval title | tr -d '\r\n')
                    _ssp_dm=$(_rpc_jval domains | tr -d '\r\n')
                    if [ -z "$_ssp_tl" ] && [ -z "$_ssp_k" ]; then
                        printf '{"status":"error","message":"Missing preset title or key"}\n'
                    elif [ -z "$_ssp_dm" ]; then
                        printf '{"status":"error","message":"Missing preset domains or app name"}\n'
                    else
                        _ssp_res=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Could not save preset" sh "${HELPERS_DIR}/split_tunnel.sh" --save-preset "$_ssp_k" "$_ssp_ic" "$_ssp_tl" "$_ssp_dm")
                        _rpc_invalidate_caches
                        case "$_ssp_res" in
                            *'"status":"ok"'*\})
                                _ssp_new_mt=$(_rpc_presets_mtime)
                                printf '%s,"mtime":%s}\n' "${_ssp_res%\}}" "$_ssp_new_mt"
                                ;;
                            *)
                                printf '%s\n' "$_ssp_res"
                                ;;
                        esac
                    fi
                fi
                fi
                ;;
            resetServicePresets)
                rm -f /etc/wgopilot/bypass_tree.json 2>/dev/null
                _rpc_invalidate_caches
                _rsp_raw=$(_rpc_exec_json "Could not reset default presets" sh "${HELPERS_DIR}/split_tunnel.sh" --reset-presets)
                case "$_rsp_raw" in
                    *'"status":"ok"'*) _rpc_attach_bypass_tree "$_rsp_raw" ;;
                    *) printf '%s\n' "$_rsp_raw" ;;
                esac
                ;;
            discoverAppDomains)
                _dad_q=$(_rpc_jval query | tr -d '\r\n|"`$\\')
                if [ -z "$_dad_q" ]; then
                    printf '{"status":"error","message":"Enter an app or service name."}\n'
                else
                    _rpc_exec_json "Could not discover app domains" sh "${HELPERS_DIR}/domain_bypass.sh" --discover-json "$_dad_q"
                fi
                ;;
            clearDeviceBypasses)
                _rpc_exec_json "Could not clear device bypass rules" sh "${HELPERS_DIR}/split_tunnel.sh" --clear-devices
                ;;
            clearNetworkBypasses)
                _rpc_exec_json "Could not clear network bypass rules" sh "${HELPERS_DIR}/split_tunnel.sh" --clear-networks
                ;;
            resyncBypassRules)
                _rpc_exec_json '{"status":"error","message":"Failed to resync bypass rules"}' sh "${HELPERS_DIR}/split_tunnel.sh" --sync
                ;;
            addDomainBypass)
                _adb_raw=$(printf '%s' "$input" | jsonfilter -e '@.domain' 2>/dev/null; printf 'X')
                _adb_raw="${_adb_raw%X}"
                _adb_raw="${_adb_raw%?}"
                _adb_bad=0
                _adb_first=""
                _adb_list=""
                _adb_jarr=""
                if [ -z "$_adb_raw" ]; then
                    _adb_bad=1
                else
                    case "$_adb_raw" in
                        *\;*|*\|*|*\&*|*\$*|*\`*|*\<*|*\>*|*\\*|*\'*|*\"*|*\(*|*\)*|*\**|*\?*|*\!*|*\#*)
                            _adb_bad=1
                            ;;
                    esac
                    if [ "$_adb_bad" -eq 0 ] && printf '%s' "$_adb_raw" | grep -q '[[:cntrl:]]'; then
                        _adb_bad=1
                    fi
                fi
                if [ "$_adb_bad" -eq 0 ]; then
                    _adb_norm_in=$(printf '%s' "$_adb_raw" | tr ',' ' ')
                    for _adb_tok in $_adb_norm_in; do
                        [ -z "$_adb_tok" ] && continue
                        case "$_adb_tok" in
                            *..*|.*|*.) _adb_bad=1; break ;;
                        esac
                        if ! is_valid_domain "$_adb_tok" && ! is_valid_ipv4_or_cidr "$_adb_tok"; then
                            _adb_bad=1
                            break
                        fi
                        _adb_lc=$(printf '%s' "$_adb_tok" | tr 'A-Z' 'a-z')
                        _adb_nm="${_adb_lc%/32}"
                        case " $_adb_list " in
                            *" $_adb_lc "*|*" $_adb_nm "*|*" ${_adb_nm}/32 "*) continue ;;
                        esac
                        [ -z "$_adb_first" ] && _adb_first="$_adb_lc"
                        _adb_list="${_adb_list:+$_adb_list }$_adb_lc"
                        _adb_jarr="${_adb_jarr:+$_adb_jarr,}\"$(jesc "$_adb_lc")\""
                    done
                    [ -z "$_adb_first" ] && _adb_bad=1
                fi
                if [ "$_adb_bad" -eq 1 ]; then
                    printf '{"status":"error","message":"Invalid domain or CIDR format."}\n'
                else
                    _adb_added=0
                    _adb_tmp="/etc/wgopilot_domains.conf.tmp.$$"
                    _adb_u=$(umask)
                    umask 077
                    [ -f /etc/wgopilot_domains.conf ] && cp -f /etc/wgopilot_domains.conf "$_adb_tmp" 2>/dev/null || : > "$_adb_tmp" 2>/dev/null
                    for _adb_dom in $_adb_list; do
                        _adb_nomask="${_adb_dom%/32}"
                        if ! grep -Fixq -e "$_adb_dom" "$_adb_tmp" 2>/dev/null && \
                           ! grep -Fixq -e "$_adb_nomask" "$_adb_tmp" 2>/dev/null && \
                           ! grep -Fixq -e "${_adb_nomask}/32" "$_adb_tmp" 2>/dev/null; then
                            printf '%s\n' "$_adb_dom" >> "$_adb_tmp"
                            _adb_added=$((_adb_added + 1))
                        fi
                    done
                    if [ "$_adb_added" -gt 0 ]; then
                        chmod 600 "$_adb_tmp" 2>/dev/null
                        mv -f "$_adb_tmp" /etc/wgopilot_domains.conf 2>/dev/null || rm -f "$_adb_tmp" 2>/dev/null
                        _rpc_bg_run "addDomainBypass domain_bypass" 0 sh "${HELPERS_DIR}/domain_bypass.sh" --apply
                    else
                        rm -f "$_adb_tmp" 2>/dev/null
                    fi
                    umask "$_adb_u"
                    printf '{"status":"ok","domain":"%s","domains":[%s],"added_count":%s}\n' "$(jesc "$_adb_first")" "$_adb_jarr" "$_adb_added"
                fi
                ;;
            removeDomainBypass)
                _rmd_raw=$(_rpc_jval domain)
                if [ -z "$_rmd_raw" ]; then
                    printf '{"status":"error","message":"Missing or invalid domain or IP"}\n'
                else
                    _rmd_list=""
                    _rmd_first=""
                    _rmd_jarr=""
                    _rmd_seen=" "
                    _rmd_norm=$(printf '%s' "$_rmd_raw" | tr ',\t\r\n' '    ')
                    for _rmd_tok in $_rmd_norm; do
                        _rmd_tok=$(printf '%s' "$_rmd_tok" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9./_-')
                        [ -z "$_rmd_tok" ] && continue
                        printf '%s\n' "$_rmd_tok" | grep -qE '^[a-z0-9]' || continue
                        case "$_rmd_seen" in *" ${_rmd_tok} "*) continue ;; esac
                        _rmd_seen="${_rmd_seen}${_rmd_tok} "
                        [ -z "$_rmd_first" ] && _rmd_first="$_rmd_tok"
                        _rmd_list="${_rmd_list:+${_rmd_list} }${_rmd_tok}"
                        _rmd_jarr="${_rmd_jarr:+${_rmd_jarr},}\"$(jesc "$_rmd_tok")\""
                    done
                    if [ -z "$_rmd_first" ]; then
                        printf '{"status":"error","message":"Missing or invalid domain or IP"}\n'
                    else
                        _rmd_cnt=0
                        if [ -f "/etc/wgopilot_domains.conf" ]; then
                            _rmd_tmp="/etc/wgopilot_domains.conf.tmp.$$"
                            _rmd_u=$(umask)
                            umask 077
                            _rmd_rmfile="/tmp/.wgp_rmd.$$"
                            : > "$_rmd_rmfile" 2>/dev/null || true
                            for _rmd_it in $_rmd_list; do
                                _rmd_nm="${_rmd_it%/32}"
                                printf '%s\n' "$_rmd_it" >> "$_rmd_rmfile"
                                [ "$_rmd_nm" != "$_rmd_it" ] && printf '%s\n' "$_rmd_nm" >> "$_rmd_rmfile"
                                printf '%s/32\n' "$_rmd_nm" >> "$_rmd_rmfile"
                            done
                            _rmd_cntfile="/tmp/.wgp_rmd_cnt.$$"
                            awk -v cf="$_rmd_cntfile" 'NR==FNR{rm[tolower($0)]=1; next} {t=$0; gsub(/^[ \t\r]+|[ \t\r]+$/,"",t); if(t=="") next; tl=tolower(t); tnm=tl; sub(/\/32$/,"",tnm); if((tl in rm) || (tnm in rm)){c++; next} print t} END{print c+0 > cf}' "$_rmd_rmfile" /etc/wgopilot_domains.conf > "$_rmd_tmp" 2>/dev/null || true
                            _rmd_cnt=$(tr -dc '0-9' < "$_rmd_cntfile" 2>/dev/null || echo 0)
                            rm -f "$_rmd_rmfile" "$_rmd_cntfile" 2>/dev/null
                            if [ "${_rmd_cnt:-0}" -gt 0 ] 2>/dev/null || ! cmp -s /etc/wgopilot_domains.conf "$_rmd_tmp" 2>/dev/null; then
                                chmod 600 "$_rmd_tmp" 2>/dev/null
                                mv -f "$_rmd_tmp" /etc/wgopilot_domains.conf 2>/dev/null || rm -f "$_rmd_tmp" 2>/dev/null
                                _rpc_bg_run "removeDomainBypass domain_bypass" 0 sh "${HELPERS_DIR}/domain_bypass.sh" --apply flush
                            else
                                rm -f "$_rmd_tmp" 2>/dev/null
                            fi
                            umask "$_rmd_u"
                        fi
                        printf '{"status":"ok","removed":"%s","domains":[%s],"removed_count":%s}\n' "$(jesc "$_rmd_first")" "$_rmd_jarr" "${_rmd_cnt:-0}"
                    fi
                fi
                ;;
            clearDomainBypasses)
                _cdb_tmp="/etc/wgopilot_domains.conf.tmp.$$"
                ( umask 077; : > "$_cdb_tmp" 2>/dev/null && chmod 600 "$_cdb_tmp" 2>/dev/null && mv -f "$_cdb_tmp" /etc/wgopilot_domains.conf 2>/dev/null ) || rm -f "$_cdb_tmp" 2>/dev/null
                rm -f /tmp/wgopilot_bypass_v4.cache /tmp/wgopilot_bypass_v6.cache 2>/dev/null
                _rpc_bg_run "clearDomainBypasses domain_bypass" 0 sh "${HELPERS_DIR}/domain_bypass.sh" --apply flush
                printf '{"status":"ok","cleared":true}\n'
                ;;
            testDomainBypass)
                _tdb_dom=$(_rpc_jval domain | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9.:/-')
                if [ -z "$_tdb_dom" ]; then
                    printf '{"status":"error","message":"Enter a domain or app name to test"}\n'
                else
                    _rpc_exec_json "Domain diagnostic failed" sh "${HELPERS_DIR}/domain_bypass.sh" --test-json "$_tdb_dom"
                fi
                ;;
            installDnsmasqFull)
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "dnsmasq_full" "Failed to install dnsmasq-full" sh "${HELPERS_DIR}/domain_bypass.sh" --install-dnsmasq-full
                else
                    _rpc_exec_json "Failed to install dnsmasq-full" sh "${HELPERS_DIR}/domain_bypass.sh" --install-dnsmasq-full
                fi
                ;;
            getNetworkInterfaces)
                _rpc_exec_json '{"status":"ok","interfaces":[]}' sh "${HELPERS_DIR}/split_tunnel.sh" --interfaces-json
                ;;
            addInterfaceBypass)
                _aib_if=$(_rpc_jval interface | tr -cd 'a-zA-Z0-9_-')
                _aib_dv=$(_rpc_jval device | tr -cd 'a-zA-Z0-9_.-')
                if [ -z "$_aib_if" ] || [ -z "$_aib_dv" ]; then
                    printf '{"status":"error","message":"Invalid interface or device"}\n'
                else
                    _rpc_exec_json "{\"status\":\"error\",\"device\":\"${_aib_dv}\",\"bypassed\":false,\"message\":\"Failed to add interface bypass rule\"}" sh "${HELPERS_DIR}/split_tunnel.sh" --add-iface-bypass "$_aib_if" "$_aib_dv"
                fi
                ;;
            removeInterfaceBypass)
                _rib_dv=$(_rpc_jval device | tr -cd 'a-zA-Z0-9_.-')
                if [ -z "$_rib_dv" ] || ! printf '%s\n' "$_rib_dv" | grep -qE '^[a-zA-Z0-9]'; then
                    printf '{"status":"error","message":"Invalid device"}\n'
                else
                    _rpc_exec_json "{\"status\":\"error\",\"device\":\"${_rib_dv}\",\"message\":\"Failed to remove interface bypass rule\"}" sh "${HELPERS_DIR}/split_tunnel.sh" --remove-iface-bypass "$_rib_dv"
                fi
                ;;
            setDevicePolicy)
                _sdp_ip=$(_rpc_jval ip | tr -cd '0-9./')
                _sdp_pl=$(_rpc_jval policy | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_sdp_pl" ] && _sdp_pl="vpn"
                _sdp_nm=$(_rpc_jval name | tr -d '\r\n')
                if [ -z "$_sdp_ip" ]; then
                    printf '{"status":"error","message":"Missing device IPv4 address"}\n'
                else
                    _rpc_exec_json "Failed to apply per-device routing policy" sh "${HELPERS_DIR}/split_tunnel.sh" --set-device-policy "$_sdp_ip" "$_sdp_pl" "$_sdp_nm"
                fi
                ;;
            sendWakeOnLan)
                _wol_mac=$(_rpc_jval mac | tr -cd 'a-fA-F0-9:-')
                _wol_ip=$(_rpc_jval ip | tr -cd '0-9.')
                _wol_tgt="${_wol_mac:-$_wol_ip}"
                if [ -z "$_wol_tgt" ]; then
                    printf '{"status":"error","message":"Missing device MAC or IP address for Wake-on-LAN"}\n'
                else
                    _rpc_exec_json "Failed to send Wake-on-LAN magic packet" sh "${HELPERS_DIR}/censorship_shield.sh" --wol "$_wol_tgt" "$_wol_ip"
                fi
                ;;

            # ---- Settings, Kill Switch, Benchmarks, Leak Test, Backups & Vault ----
            getSettings)
                _gs_sc="/tmp/wgopilot_settings.cache"
                _gs_hit=0
                if [ -s "$_gs_sc" ]; then
                    _gs_now=$(date +%s 2>/dev/null | tr -dc '0-9')
                    _gs_mt=$(wgp_file_mtime "$_gs_sc" 0)
                    if [ -n "$_gs_now" ] && [ -n "$_gs_mt" ] && [ "$((_gs_now - _gs_mt))" -le 120 ] 2>/dev/null; then
                        _gs_stale=0
                        for _dep_f in /etc/wgopilot.conf /etc/config/network /etc/config/firewall /tmp/wgopilot_standby.conf /tmp/wgopilot_session; do
                            [ -e "$_dep_f" ] || continue
                            _dm=$(wgp_file_mtime "$_dep_f" 0)
                            if [ -n "$_dm" ] && [ "$_dm" -ge "$_gs_mt" ] 2>/dev/null; then
                                _gs_stale=1
                                break
                            fi
                        done
                        if [ "$_gs_stale" -eq 0 ] && grep -q '"status":"ok"' "$_gs_sc" 2>/dev/null; then
                            sed 's/"led",\([^:]\)/\1/g; s/,"led"\]/]/g; s/\["led"\]/[]/g' "$_gs_sc"
                            _gs_hit=1
                        fi
                    fi
                fi
                if [ "$_gs_hit" -eq 0 ]; then
                    _gs_out=$(_rpc_exec_json "Settings unavailable" sh "${HELPERS_DIR}/settings_api.sh" --get-json | sed 's/"led",\([^:]\)/\1/g; s/,"led"\]/]/g; s/\["led"\]/[]/g')
                    if printf '%s' "$_gs_out" | grep -q '"status":"ok"'; then
                        ( umask 077; printf '%s\n' "$_gs_out" > "${_gs_sc}.tmp.$$" 2>/dev/null && mv -f "${_gs_sc}.tmp.$$" "$_gs_sc" 2>/dev/null ) || rm -f "${_gs_sc}.tmp.$$" 2>/dev/null
                    fi
                    printf '%s\n' "$_gs_out"
                fi
                ;;
            setSetting)
                _st_k=$(_rpc_jval key | tr -cd 'a-zA-Z0-9_')
                _st_v=$(_rpc_jval value | tr -d '\r\n')
                if [ -z "$_st_k" ]; then
                    _st_v=""
                    printf '{"status":"error","message":"Invalid setting key"}\n'
                else
                    _st_ku=$(printf '%s' "$_st_k" | tr 'a-z' 'A-Z')
                    if [ "$_st_ku" = "SERVER_GROUP" ]; then
                        if _rpc_is_locked; then
                            _st_v=""
                            _rpc_busy_json
                        else
                            _rpc_reserve_lock
                            _st_res=$(_rpc_exec_json "Setting could not be applied" sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode() { :; }; . "'"${HELPERS_DIR}"'/settings_api.sh"' "${HELPERS_DIR}/settings_api.sh" --set "$_st_k" "$_st_v")
                            if printf '%s' "$_st_res" | grep -qE '"status"[[:space:]]*:[[:space:]]*"ok"' && printf '%s' "$_st_res" | grep -qE '"syncing"[[:space:]]*:[[:space:]]*true'; then
                                _st_gs=$(get_config_value "GATE_SELECT" "pool" 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                                if [ "$_st_gs" = "pool" ] || [ "$_st_gs" = "server" ]; then
                                    _rpc_bg_run "setSetting SERVER_GROUP (${_st_v})" 1 sh -c 'export WGOPILOT_NO_TUI=1; . "'"${HELPERS_DIR}"'/common.sh" 2>/dev/null; sync_active_tunnel_to_gate_mode "$1"' _ "$_st_gs"
                                else
                                    rm -f /tmp/wgopilot.lock.d/rpcd_prelock 2>/dev/null
                                    if [ ! -f /tmp/wgopilot.lock.d/pid ]; then
                                        rm -f /tmp/wgopilot.lock.d/reason 2>/dev/null
                                        rmdir /tmp/wgopilot.lock.d 2>/dev/null
                                    fi
                                    _rpc_invalidate_caches
                                fi
                            else
                                rm -f /tmp/wgopilot.lock.d/rpcd_prelock 2>/dev/null
                                if [ ! -f /tmp/wgopilot.lock.d/pid ]; then
                                    rm -f /tmp/wgopilot.lock.d/reason 2>/dev/null
                                    rmdir /tmp/wgopilot.lock.d 2>/dev/null
                                fi
                                _rpc_invalidate_caches
                            fi
                            _st_v=""
                            printf '%s\n' "$_st_res"
                        fi
                    else
                        _st_is_sec=0
                        if [ -n "$_st_v" ]; then
                            case "$_st_ku" in
                                DDNS_TOKEN|WG_PRESHARED_KEY|TAILSCALE_AUTH_KEY|NOTIFY_DISCORD_WEBHOOK|PEER_NOTIFY_DISCORD_WEBHOOK|NOTIFY_TELEGRAM_BOT_TOKEN|PEER_NOTIFY_TELEGRAM_BOT_TOKEN)
                                    _st_is_sec=1
                                    ;;
                            esac
                        fi
                        if [ "$_st_is_sec" -eq 1 ]; then
                            _st_res=$(
                                WGOPILOT_SECRET_PAYLOAD="$_st_v"
                                export WGOPILOT_SECRET_PAYLOAD
                                _rpc_exec_json "Setting could not be applied" sh "${HELPERS_DIR}/settings_api.sh" --set "$_st_k" "@env"
                            )
                        else
                            _st_res=$(_rpc_exec_json "Setting could not be applied" sh "${HELPERS_DIR}/settings_api.sh" --set "$_st_k" "$_st_v")
                        fi
                        _st_v=""
                        _rpc_invalidate_caches
                        printf '%s\n' "$_st_res"
                    fi
                fi
                ;;
            setSettings)
                _ss_pairs_file="/tmp/.wgp_ss_$$"
                _rpc_reg_tmp "$_ss_pairs_file"
                (
                    umask 077
                    : > "$_ss_pairs_file" 2>/dev/null || exit 1
                    printf '%s' "$input" | awk '
                        function unesc(s,   out, i, c, n) {
                            out = ""
                            for (i = 1; i <= length(s); i++) {
                                c = substr(s, i, 1)
                                if (c == "\\" && i < length(s)) {
                                    n = substr(s, ++i, 1)
                                    if (n == "n") out = out " "
                                    else if (n == "r") out = out ""
                                    else if (n == "t") out = out " "
                                    else out = out n
                                } else {
                                    out = out c
                                }
                            }
                            return out
                        }
                        function parse_str(s, pos,   q, i, c, raw) {
                            raw = ""; i = pos + 1
                            while (i <= length(s)) {
                                c = substr(s, i, 1)
                                if (c == "\\" && i < length(s)) { raw = raw c substr(s, i+1, 1); i += 2; continue }
                                if (c == "\"") { return raw SUBSEP (i + 1) }
                                raw = raw c; i++
                            }
                            return "" SUBSEP (length(s) + 1)
                        }
                        function skip_ws(s, i) {
                            while (i <= length(s) && substr(s, i, 1) ~ /[ \t\r\n]/) i++
                            return i
                        }
                        function parse_prim(s, i,   j, c, tok) {
                            if (substr(s, i, 1) == "\"") {
                                r = parse_str(s, i); split(r, rp, SUBSEP); return unesc(rp[1]) SUBSEP rp[2]
                            }
                            j = i
                            while (j <= length(s)) { c = substr(s, j, 1); if (c ~ /[,}\] \t\r\n]/) break; j++ }
                            tok = substr(s, i, j - i)
                            if (tok == "null") tok = ""
                            return tok SUBSEP j
                        }
                        { buf = buf $0 " " }
                        END {
                            n = length(buf); pos = index(buf, "\"settings\"")
                            if (pos > 0) {
                                i = skip_ws(buf, pos + 10)
                                if (substr(buf, i, 1) == ":") {
                                    i = skip_ws(buf, i + 1)
                                    if (substr(buf, i, 1) == "{") {
                                        i++
                                        while (i <= n) {
                                            i = skip_ws(buf, i)
                                            if (substr(buf, i, 1) == "}") break
                                            if (substr(buf, i, 1) == ",") { i++; continue }
                                            if (substr(buf, i, 1) != "\"") break
                                            rk = parse_str(buf, i); split(rk, kp, SUBSEP); k = unesc(kp[1]); i = skip_ws(buf, kp[2]+0)
                                            if (substr(buf, i, 1) != ":") break
                                            i = skip_ws(buf, i + 1)
                                            rv = parse_prim(buf, i); split(rv, vp, SUBSEP); v = vp[1]; i = vp[2]+0
                                            gsub(/[\r\n]/, "", k); gsub(/[\r\n]/, "", v)
                                            if (k ~ /^[A-Za-z0-9_]{1,40}$/) print k "\t" v
                                        }
                                    }
                                }
                            }
                            pos = index(buf, "\"pairs\"")
                            if (pos > 0) {
                                i = skip_ws(buf, pos + 7)
                                if (substr(buf, i, 1) == ":") {
                                    i = skip_ws(buf, i + 1)
                                    if (substr(buf, i, 1) == "[") {
                                        i++
                                        while (i <= n) {
                                            i = skip_ws(buf, i)
                                            c = substr(buf, i, 1)
                                            if (c == "]") break
                                            if (c == ",") { i++; continue }
                                            if (c == "[") {
                                                i = skip_ws(buf, i + 1)
                                                rk = parse_prim(buf, i); split(rk, kp, SUBSEP); k = kp[1]; i = skip_ws(buf, kp[2]+0)
                                                if (substr(buf, i, 1) == ",") i = skip_ws(buf, i + 1)
                                                rv = parse_prim(buf, i); split(rv, vp, SUBSEP); v = vp[1]; i = vp[2]+0
                                                while (i <= n && substr(buf, i, 1) != "]") i++
                                                i++
                                                if (k ~ /^[A-Za-z0-9_]{1,40}$/) print k "\t" v
                                            } else if (c == "{") {
                                                k = ""; v = ""; i++
                                                while (i <= n) {
                                                    i = skip_ws(buf, i)
                                                    if (substr(buf, i, 1) == "}") { i++; break }
                                                    if (substr(buf, i, 1) == ",") { i++; continue }
                                                    if (substr(buf, i, 1) != "\"") { i++; continue }
                                                    rf = parse_str(buf, i); split(rf, fp, SUBSEP); fn = unesc(fp[1]); i = skip_ws(buf, fp[2]+0)
                                                    if (substr(buf, i, 1) != ":") break
                                                    i = skip_ws(buf, i + 1)
                                                    rv = parse_prim(buf, i); split(rv, vp, SUBSEP); fv = vp[1]; i = vp[2]+0
                                                    if (fn == "key") k = fv
                                                    else if (fn == "value") v = fv
                                                }
                                                if (k ~ /^[A-Za-z0-9_]{1,40}$/) print k "\t" v
                                            } else break
                                        }
                                    }
                                }
                            }
                        }
                    ' > "$_ss_pairs_file" 2>/dev/null
                )
                if [ ! -s "$_ss_pairs_file" ]; then
                    rm -f "$_ss_pairs_file" 2>/dev/null
                    printf '{"status":"error","message":"No valid settings provided"}\n'
                else
                    _ss_cnt=0
                    _ss_err_cnt=0
                    _ss_applied=""
                    _ss_results=""
                    _ss_errors=""
                    _ss_tab=$(printf '\t')
                    while IFS="$_ss_tab" read -r _ss_k _ss_v || [ -n "$_ss_k" ]; do
                        [ -z "$_ss_k" ] && continue
                        _ss_cnt=$((_ss_cnt + 1))
                        [ "$_ss_cnt" -gt 50 ] && break
                        _ss_ku=$(printf '%s' "$_ss_k" | tr 'a-z' 'A-Z')
                        _ss_is_sec=0
                        if [ -n "$_ss_v" ]; then
                            case "$_ss_ku" in
                                DDNS_TOKEN|WG_PRESHARED_KEY|TAILSCALE_AUTH_KEY|NOTIFY_DISCORD_WEBHOOK|PEER_NOTIFY_DISCORD_WEBHOOK|NOTIFY_TELEGRAM_BOT_TOKEN|PEER_NOTIFY_TELEGRAM_BOT_TOKEN) _ss_is_sec=1 ;;
                            esac
                        fi
                        if [ "$_ss_is_sec" -eq 1 ]; then
                            _ss_res=$(WGOPILOT_SECRET_PAYLOAD="$_ss_v"; export WGOPILOT_SECRET_PAYLOAD; _rpc_exec_json "Setting could not be applied" sh "${HELPERS_DIR}/settings_api.sh" --set "$_ss_k" "@env")
                        else
                            _ss_res=$(_rpc_exec_json "Setting could not be applied" sh "${HELPERS_DIR}/settings_api.sh" --set "$_ss_k" "$_ss_v")
                        fi
                        _ss_v=""
                        _ss_results="${_ss_results:+${_ss_results},}${_ss_res}"
                        if printf '%s' "$_ss_res" | grep -qE '"status"[[:space:]]*:[[:space:]]*"ok"'; then
                            _ss_applied="${_ss_applied:+${_ss_applied},}\"$(jesc "$_ss_k")\""
                        else
                            _ss_err_cnt=$((_ss_err_cnt + 1))
                            _ss_errors="${_ss_errors:+${_ss_errors},}${_ss_res}"
                        fi
                    done < "$_ss_pairs_file"
                    rm -f "$_ss_pairs_file" 2>/dev/null
                    _rpc_invalidate_caches
                    _ss_cm=$(wgp_file_mtime "/etc/wgopilot.conf" 0)
                    if [ "$_ss_err_cnt" -eq 0 ]; then
                        printf '{"status":"ok","applied":[%s],"results":[%s],"errors":[],"updated_count":%d,"conf_mtime":%s}\n' "$_ss_applied" "$_ss_results" "$_ss_cnt" "${_ss_cm:-0}"
                    elif [ -z "$_ss_applied" ]; then
                        printf '{"status":"error","applied":[],"results":[%s],"errors":[%s],"updated_count":0,"message":"Settings could not be applied","conf_mtime":%s}\n' "$_ss_results" "$_ss_errors" "${_ss_cm:-0}"
                    else
                        _ss_ok_n=$((_ss_cnt - _ss_err_cnt))
                        printf '{"status":"partial","applied":[%s],"results":[%s],"errors":[%s],"updated_count":%d,"message":"Some settings could not be applied","conf_mtime":%s}\n' "$_ss_applied" "$_ss_results" "$_ss_errors" "$_ss_ok_n" "${_ss_cm:-0}"
                    fi
                fi
                ;;
            toggleKillSwitch)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _tks_cur=$(get_killswitch_status 2>/dev/null)
                    if [ "$_tks_cur" = "1" ]; then _tks_tgt="off"; else _tks_tgt="on"; fi
                    _tks_res=$(_rpc_exec_json "Kill switch could not be changed" sh "${HELPERS_DIR}/settings_api.sh" --set KILL_SWITCH "$_tks_tgt")
                    _rpc_invalidate_caches
                    if printf '%s' "$_tks_res" | grep -q '"status":"ok"'; then
                        [ "$_tks_tgt" = "on" ] && printf '{"status":"ok","kill_switch":true}\n' || printf '{"status":"ok","kill_switch":false}\n'
                    else
                        printf '%s\n' "$_tks_res"
                    fi
                fi
                ;;
            setKillSwitch)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    if [ "$(_rpc_jbool01 enabled)" = "1" ]; then _sks_tgt="on"; else _sks_tgt="off"; fi
                    _sks_res=$(_rpc_exec_json "Kill switch could not be changed" sh "${HELPERS_DIR}/settings_api.sh" --set KILL_SWITCH "$_sks_tgt")
                    _rpc_invalidate_caches
                    if printf '%s' "$_sks_res" | grep -q '"status":"ok"'; then
                        [ "$_sks_tgt" = "on" ] && printf '{"status":"ok","kill_switch":true}\n' || printf '{"status":"ok","kill_switch":false}\n'
                    else
                        printf '%s\n' "$_sks_res"
                    fi
                fi
                ;;
            runSpeedtest)
                _rpc_exec_json "Failed to run speed benchmark" sh "${HELPERS_DIR}/benchmark.sh" --json
                ;;
            runLatencyBenchmark)
                _rpc_exec_json "Failed to run latency benchmark" sh "${HELPERS_DIR}/benchmark.sh" --latency-json
                ;;
            runLeakTest)
                _rpc_exec_json "Failed to run leak audit" sh "${HELPERS_DIR}/leak_test.sh" --json
                ;;
            getBackups|getBackupList)
                _rpc_exec_json '{"status":"ok","backups":[]}' sh "${HELPERS_DIR}/backup_manager.sh" --list-json
                ;;
            createBackup)
                _rpc_exec_json "Failed to create backup" sh "${HELPERS_DIR}/backup_manager.sh" --create-json
                ;;
            restoreBackup)
                _rb_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_.-')
                _rb_pw=$(_rpc_jval passphrase | tr -d '\r\n')
                case "$_rb_fn" in
                    ""|*..*|-*)
                        _rb_pw=""
                        printf '{"status":"error","message":"Invalid backup filename."}\n'
                        ;;
                    *)
                        if [ -n "$_rb_pw" ]; then
                            _rb_res=$(
                                WGOPILOT_BACKUP_PASS="$_rb_pw"
                                export WGOPILOT_BACKUP_PASS
                                _rpc_exec_json '{"status":"error","message":"Failed to decrypt or restore backup archive"}' sh "${HELPERS_DIR}/backup_manager.sh" --restore-file "$_rb_fn" --passphrase @env
                            )
                        else
                            _rb_res=$(_rpc_exec_json '{"status":"error","message":"Failed to restore backup archive"}' sh "${HELPERS_DIR}/backup_manager.sh" --restore-file "$_rb_fn")
                        fi
                        _rb_pw=""
                        _rpc_invalidate_caches
                        printf '%s\n' "$_rb_res"
                        ;;
                esac
                ;;
            downloadBackup)
                _db_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_.-')
                _db_pw=$(_rpc_jval passphrase | tr -d '\r\n')
                case "$_db_fn" in
                    ""|*..*|-*) printf '{"status":"error","message":"Invalid backup filename."}\n' ;;
                    *)
                        _db_tgt="/etc/wgopilot/backups/${_db_fn}"
                        if [ ! -s "$_db_tgt" ]; then
                            _db_pw=""
                            printf '{"status":"error","message":"Backup archive not found on router"}\n'
                        else
                            _db_sz=$(wc -c < "$_db_tgt" 2>/dev/null | tr -dc '0-9')
                            _db_sz="${_db_sz:-0}"
                            _db_kb=$(( (_db_sz + 1023) / 1024 ))
                            _db_free_kb=$(_rpc_free_tmp_ram_kb)
                            if [ "$_db_sz" -gt 716800 ]; then
                                _db_pw=""
                                printf '{"status":"error","message":"Large backup (%s KB) exceeds Web UI transfer limit (700 KB) — use CLI or scp instead."}\n' "$_db_kb"
                            elif [ $((_db_kb * 3 + 512)) -gt "${_db_free_kb:-16384}" ]; then
                                _db_pw=""
                                printf '{"status":"error","message":"Backup archive (%s KB) exceeds safe RAM download limit (%s KB free). Copy via scp instead."}\n' "$_db_kb" "${_db_free_kb:-0}"
                            elif [ -n "$_db_pw" ]; then
                                if ! command -v openssl >/dev/null 2>&1; then
                                    _db_pw=""
                                    printf '{"status":"error","message":"openssl-util is required on the router for passphrase encryption."}\n'
                                else
                                    _db_enc="/tmp/wgopilot_dl_$$.enc"
                                    _db_u=$(umask)
                                    umask 077
                                    : > "$_db_enc" 2>/dev/null && chmod 600 "$_db_enc" 2>/dev/null
                                    umask "$_db_u"
                                    (
                                        WGOPILOT_SECRET_PAYLOAD="$_db_pw"
                                        export WGOPILOT_SECRET_PAYLOAD
                                        openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass env:WGOPILOT_SECRET_PAYLOAD -in "$_db_tgt" -out "$_db_enc" 2>/dev/null || rm -f "$_db_enc" 2>/dev/null
                                    )
                                    _db_pw=""
                                    _db_esz=$(wc -c < "$_db_enc" 2>/dev/null | tr -dc '0-9')
                                    _db_esz="${_db_esz:-0}"
                                    _db_ekb=$(( (_db_esz + 1023) / 1024 ))
                                    if [ "$_db_esz" -le 0 ]; then
                                        rm -f "$_db_enc" 2>/dev/null
                                        printf '{"status":"error","message":"Failed to encrypt backup archive with passphrase."}\n'
                                    elif [ "$_db_esz" -gt 716800 ]; then
                                        rm -f "$_db_enc" 2>/dev/null
                                        printf '{"status":"error","message":"Large backup (%s KB encrypted) exceeds Web UI transfer limit (700 KB) — use CLI or scp instead."}\n' "$_db_ekb"
                                    elif [ $((_db_ekb * 3 + 512)) -gt "${_db_free_kb:-16384}" ]; then
                                        rm -f "$_db_enc" 2>/dev/null
                                        printf '{"status":"error","message":"Encrypted backup staging exceeds available router RAM."}\n'
                                    else
                                        case "$_db_fn" in *.enc) _db_outfn="$_db_fn" ;; *) _db_outfn="${_db_fn}.enc" ;; esac
                                        _db_base_json=$(printf '{"status":"ok","filename":"%s","encrypted":true,"size":%s}' "$(jesc "$_db_outfn")" "$_db_esz")
                                        if [ "$_db_esz" -le 184320 ] 2>/dev/null; then
                                            _db_b64=$(_rpc_b64enc_file "$_db_enc")
                                            rm -f "$_db_enc" 2>/dev/null
                                            printf '%s,"data_b64":"%s"}\n' "${_db_base_json%\}}" "$_db_b64"
                                        else
                                            if _rpc_attach_capsule_download "$_db_base_json" "$_db_enc"; then
                                                ( sleep 120; rm -f "$_db_enc" 2>/dev/null ) </dev/null >/dev/null 2>&1 &
                                            else
                                                rm -f "$_db_enc" 2>/dev/null
                                            fi
                                        fi
                                    fi
                                fi
                            else
                                _db_pw=""
                                _db_base_json=$(printf '{"status":"ok","filename":"%s","encrypted":false,"size":%s}' "$(jesc "$_db_fn")" "$_db_sz")
                                if [ "$_db_sz" -le 184320 ] 2>/dev/null; then
                                    _db_b64=$(_rpc_b64enc_file "$_db_tgt")
                                    printf '%s,"data_b64":"%s"}\n' "${_db_base_json%\}}" "$_db_b64"
                                else
                                    _rpc_attach_capsule_download "$_db_base_json" "$_db_tgt"
                                fi
                            fi
                        fi
                        ;;
                esac
                ;;
            uploadBackup)
                _ub_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_.-')
                _ub_b64=$(_rpc_jval data_b64 | tr -d ' \t\r\n')
                _ub_pw=$(_rpc_jval passphrase | tr -d '\r\n')
                case "$_ub_fn" in
                    *.tgz)     _ub_fn="${_ub_fn%.tgz}.tar.gz" ;;
                    *.tgz.enc) _ub_fn="${_ub_fn%.tgz.enc}.tar.gz.enc" ;;
                    *.TGZ)     _ub_fn="${_ub_fn%.TGZ}.tar.gz" ;;
                    *.TGZ.ENC) _ub_fn="${_ub_fn%.TGZ.ENC}.tar.gz.enc" ;;
                esac
                case "$_ub_fn" in
                    ""|*..*|-*)
                        _ub_b64=""; _ub_pw=""
                        printf '{"status":"error","message":"Missing or invalid backup filename."}\n'
                        ;;
                    *)
                        _ub_fmt_ok=0
                        case "$_ub_fn" in
                            *.tar.gz|*.tar.gz.enc|*.bak|*.bak.enc) _ub_fmt_ok=1 ;;
                        esac
                        if [ "$_ub_fmt_ok" -eq 0 ]; then
                            _ub_b64=""; _ub_pw=""
                            printf '{"status":"error","message":"Snapshot must be a .tar.gz, .tar.gz.enc, or .bak archive"}\n'
                        elif [ -z "$_ub_b64" ]; then
                            _ub_pw=""
                            printf '{"status":"error","message":"Missing archive data"}\n'
                        elif [ "${#_ub_b64}" -gt 983040 ]; then
                            _ub_b64=""; _ub_pw=""
                            printf '{"status":"error","message":"Large backup exceeds Web UI upload limit (700 KB raw / 960 KB base64) — use CLI or scp instead."}\n'
                        else
                            _ub_free_kb=$(_rpc_free_tmp_ram_kb)
                            _ub_est_kb=$(( ${#_ub_b64} * 3 / 4096 + 1 ))
                            if [ $((_ub_est_kb * 3 + 512)) -gt "${_ub_free_kb:-16384}" ]; then
                                _ub_b64=""; _ub_pw=""
                                printf '{"status":"error","message":"Insufficient free router RAM/tmpfs (%s KB available) to safely stage this backup archive."}\n' "${_ub_free_kb:-0}"
                            else
                                _ub_tmp="/tmp/wgopilot_up_$$.bin"
                                _rpc_reg_tmp "$_ub_tmp"
                                _ub_u=$(umask)
                                umask 077
                                : > "$_ub_tmp" 2>/dev/null && chmod 600 "$_ub_tmp" 2>/dev/null
                                _ub_b64_ok=0
                                if _rpc_b64dec_to_file "$_ub_b64" "$_ub_tmp" && [ -s "$_ub_tmp" ]; then
                                    _ub_b64_ok=1
                                    chmod 600 "$_ub_tmp" 2>/dev/null
                                fi
                                umask "$_ub_u"
                                _ub_b64=""
                                _ub_raw_sz=$(wc -c < "$_ub_tmp" 2>/dev/null | tr -dc '0-9')
                                if [ "$_ub_b64_ok" -eq 0 ] || [ "${_ub_raw_sz:-0}" -lt 16 ]; then
                                    rm -f "$_ub_tmp" 2>/dev/null
                                    _ub_pw=""
                                    printf '{"status":"error","message":"Invalid or empty archive payload"}\n'
                                else
                                    _ub_is_enc=0
                                    case "$_ub_fn" in *.enc) _ub_is_enc=1 ;; esac
                                    if [ "$_ub_is_enc" -eq 0 ] && dd bs=8 count=1 if="$_ub_tmp" 2>/dev/null | grep -q '^Salted__'; then
                                        _ub_is_enc=1
                                    fi
                                    if [ "$_ub_is_enc" -eq 1 ]; then
                                        if [ -z "$_ub_pw" ]; then
                                            rm -f "$_ub_tmp" 2>/dev/null
                                            printf '{"status":"error","needs_passphrase":true,"message":"This backup archive is passphrase-encrypted. Please provide the decryption passphrase."}\n'
                                            _ub_tmp=""
                                        else
                                            _ub_dec="/tmp/wgopilot_up_$$.dec"
                                            _rpc_reg_tmp "$_ub_dec"
                                            _ub_u2=$(umask)
                                            umask 077
                                            : > "$_ub_dec" 2>/dev/null && chmod 600 "$_ub_dec" 2>/dev/null
                                            (
                                                WGOPILOT_SECRET_PAYLOAD="$_ub_pw"
                                                export WGOPILOT_SECRET_PAYLOAD
                                                openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass env:WGOPILOT_SECRET_PAYLOAD -in "$_ub_tmp" -out "$_ub_dec" 2>/dev/null || \
                                                openssl enc -d -aes-256-cbc -pbkdf2 -pass env:WGOPILOT_SECRET_PAYLOAD -in "$_ub_tmp" -out "$_ub_dec" 2>/dev/null || \
                                                openssl enc -d -aes-256-cbc -pass env:WGOPILOT_SECRET_PAYLOAD -in "$_ub_tmp" -out "$_ub_dec" 2>/dev/null
                                            )
                                            umask "$_ub_u2"
                                            _ub_pw=""
                                            rm -f "$_ub_tmp" 2>/dev/null
                                            _ub_dec_sz=$(wc -c < "$_ub_dec" 2>/dev/null | tr -dc '0-9')
                                            if [ ! -s "$_ub_dec" ] || [ "${_ub_dec_sz:-0}" -lt 16 ]; then
                                                rm -f "$_ub_dec" 2>/dev/null
                                                printf '{"status":"error","message":"Decryption failed — incorrect passphrase or corrupted encrypted archive."}\n'
                                                _ub_tmp=""
                                            else
                                                _ub_tmp="$_ub_dec"
                                                _ub_fn="${_ub_fn%.enc}"
                                            fi
                                        fi
                                    fi
                                    _ub_pw=""
                                    if [ -n "$_ub_tmp" ] && [ -s "$_ub_tmp" ]; then
                                        _ub_val_ok=1
                                        _ub_val_err=""
                                        case "$_ub_fn" in
                                            *.tar.gz)
                                                _ub_sym=$(tar -tvzf "$_ub_tmp" 2>/dev/null | awk '$1 ~ /^[lhcbsp]/ { print "BAD"; exit }')
                                                _ub_chk=$(tar -tzf "$_ub_tmp" 2>/dev/null | awk '
                                                    BEGIN { c=0; bad=0 }
                                                    {
                                                        c++; p=$0; sub(/^\/+/, "", p)
                                                        if (p ~ /(^|\/)\.\.(\/|$)/) { bad=1; exit }
                                                        if (p !~ /^(etc\/wgopilot(\/|$)|etc\/wgopilot_notes(\/.*)?$|etc\/wgopilot[_a-zA-Z0-9.-]*$|etc\/config\/(network|firewall|dhcp)$|etc\/crontabs\/root$|etc\/sysctl\.d\/99-wgopilot-tuning\.conf$|usr\/share\/wgopilot\/(helpers\/)?aliases\.txt$)/) { bad=1; exit }
                                                    }
                                                    END { if (c > 0 && bad == 0) print "OK"; else print "BAD" }
                                                ')
                                                if [ "$_ub_chk" != "OK" ] || [ "$_ub_sym" = "BAD" ]; then
                                                    _ub_val_ok=0
                                                    _ub_val_err="Uploaded file is not a valid WGOPilot .tar.gz snapshot archive"
                                                fi
                                                ;;
                                            *.bak)
                                                if ! grep -q '^config interface' "$_ub_tmp" 2>/dev/null; then
                                                    _ub_val_ok=0
                                                    _ub_val_err="Uploaded .bak file is not a valid OpenWrt UCI network config."
                                                fi
                                                ;;
                                        esac
                                        if [ "$_ub_val_ok" -eq 0 ]; then
                                            rm -f "$_ub_tmp" 2>/dev/null
                                            printf '{"status":"error","message":"%s"}\n' "$(jesc "$_ub_val_err")"
                                        else
                                            mkdir -p /etc/wgopilot/backups 2>/dev/null && chmod 700 /etc/wgopilot/backups 2>/dev/null
                                            _ub_tgt="/etc/wgopilot/backups/${_ub_fn}"
                                            _ub_ftmp="${_ub_tgt}.tmp.$$"
                                            _ub_fu=$(umask)
                                            umask 077
                                            if cp -f "$_ub_tmp" "$_ub_ftmp" 2>/dev/null && chmod 600 "$_ub_ftmp" 2>/dev/null && mv -f "$_ub_ftmp" "$_ub_tgt" 2>/dev/null; then
                                                chmod 600 "$_ub_tgt" 2>/dev/null
                                                umask "$_ub_fu"
                                                rm -f "$_ub_tmp" 2>/dev/null
                                                _ub_sz=$(wc -c < "$_ub_tgt" 2>/dev/null | tr -dc '0-9')
                                                _rpc_invalidate_caches
                                                printf '{"status":"ok","filename":"%s","size":%s,"message":"Uploaded snapshot %s"}\n' "$(jesc "$_ub_fn")" "${_ub_sz:-0}" "$(jesc "$_ub_fn")"
                                            else
                                                rm -f "$_ub_ftmp" "$_ub_tmp" 2>/dev/null
                                                umask "$_ub_fu"
                                                printf '{"status":"error","message":"Failed to write verified snapshot to /etc/wgopilot/backups"}\n'
                                            fi
                                        fi
                                    fi
                                fi
                            fi
                        fi
                        ;;
                esac
                ;;
            deleteBackup)
                _delb_fn=$(_rpc_jval filename | tr -cd 'a-zA-Z0-9_.-')
                case "$_delb_fn" in
                    ""|*..*|-*) printf '{"status":"error","message":"Invalid backup filename."}\n' ;;
                    *)
                        if [ ! -f "/etc/wgopilot/backups/${_delb_fn}" ]; then
                            printf '{"status":"error","message":"Snapshot not found"}\n'
                        else
                            rm -f "/etc/wgopilot/backups/${_delb_fn}" 2>/dev/null
                            printf '{"status":"ok","deleted":"%s"}\n' "$(jesc "$_delb_fn")"
                        fi
                        ;;
                esac
                ;;
            getVaultStatus)
                _rpc_exec_json "Vault status unavailable" sh "${HELPERS_DIR}/maintenance_api.sh" --vault-json
                ;;
            vaultAction)
                _va_act=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
                _va_prv=$(_rpc_jval provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                _va_sec=$(_rpc_jval secret | tr -d '\r\n')
                [ -z "$_va_sec" ] && _va_sec=$(_rpc_jval value | tr -d '\r\n')
                _va_syn="1"
                if _rpc_jhas sync_configs && [ "$(_rpc_jbool01 sync_configs)" = "0" ]; then _va_syn="0"; fi
                if [ -z "$_va_act" ] || [ -z "$_va_prv" ]; then
                    printf '{"status":"error","message":"Missing vault action or provider"}\n'
                else
                    (
                        WGOPILOT_SECRET_PAYLOAD="$_va_sec"
                        export WGOPILOT_SECRET_PAYLOAD
                        _rpc_exec_json "Vault operation failed" sh "${HELPERS_DIR}/maintenance_api.sh" --vault-action "$_va_act" "$_va_prv" "@env" "$_va_syn"
                    )
                    _va_sec=""
                fi
                ;;

            # ---- Inbound WireGuard Server, Remote Guard, Double-Hop & Port Forward ----
            getServerStatus)
                _rpc_exec_json '{"status":"ok","active":false,"clients":[]}' sh "${HELPERS_DIR}/server_manager.sh" --json
                ;;
            testInboundDoors)
                _rpc_exec_json "Failed to test inbound travel doors" sh "${HELPERS_DIR}/server_manager.sh" --test-doors-json
                ;;
            toggleServer)
                _ts_proto=$(_rpc_jval protocol | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                case "$_ts_proto" in
                    ""|wg|wireguard)
                        _rpc_bg_run "toggleServer" 0 sh "${HELPERS_DIR}/server_manager.sh" --toggle
                        printf '{"status":"ok"}\n'
                        ;;
                    ovpn|openvpn)
                        _rpc_invalidate_caches
                        _rpc_exec_json "Failed to toggle Inbound OpenVPN Travel Server" sh "${HELPERS_DIR}/server_manager.sh" --toggle-ovpn-server
                        ;;
                    *)
                        printf '{"status":"error","message":"Invalid server protocol. Use wg or ovpn."}\n'
                        ;;
                esac
                ;;
            configureServer)
                _cs_rt=$(_rpc_jval routing | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
                [ -z "$_cs_rt" ] && _cs_rt="full"
                [ "$_cs_rt" = "split" ] && _cs_rt="lan_only"
                _cs_dn=$(_rpc_jval client_dns | tr -cd '0-9., ')
                [ -z "$_cs_dn" ] && _cs_dn="10.10.10.1, 1.1.1.1"
                _cs_ka=$(_rpc_jval keepalive | tr -cd '0-9')
                [ -z "$_cs_ka" ] && _cs_ka="25"
                _cs_ep=$(_rpc_jval custom_endpoint | tr -cd 'a-zA-Z0-9.:_\[\]-')
                _cs_pt=$(_rpc_jval port | tr -cd '0-9')
                [ -z "$_cs_pt" ] && _cs_pt="51821"
                _cs_ddns_en=""
                _cs_ddns_err=""
                if _rpc_jhas ddns_enabled; then
                    _cs_ddns_en=$(_rpc_jbool01 ddns_enabled)
                    _cs_dres=$(_rpc_exec_json "Failed to save DDNS enabled setting" sh "${HELPERS_DIR}/settings_api.sh" --set DDNS_ENABLED "$_cs_ddns_en")
                    case "$_cs_dres" in *'"status":"error"'*|*'"status": "error"'*) _cs_ddns_err="$_cs_dres" ;; esac
                fi
                if [ -z "$_cs_ddns_err" ] && _rpc_jhas ddns_provider; then
                    _cs_ddns_pr=$(_rpc_jval ddns_provider | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                    if [ -n "$_cs_ddns_pr" ]; then
                        _cs_dres=$(_rpc_exec_json "Failed to save DDNS provider" sh "${HELPERS_DIR}/settings_api.sh" --set DDNS_PROVIDER "$_cs_ddns_pr")
                        case "$_cs_dres" in *'"status":"error"'*|*'"status": "error"'*) _cs_ddns_err="$_cs_dres" ;; esac
                    fi
                fi
                if [ -z "$_cs_ddns_err" ] && _rpc_jhas ddns_domain; then
                    _cs_ddns_dm=$(_rpc_jval ddns_domain | tr -d '\r\n'\''"\\`')
                    _cs_dres=$(_rpc_exec_json "Failed to save DDNS domain" sh "${HELPERS_DIR}/settings_api.sh" --set DDNS_DOMAIN "$_cs_ddns_dm")
                    case "$_cs_dres" in *'"status":"error"'*|*'"status": "error"'*) _cs_ddns_err="$_cs_dres" ;; esac
                fi
                if [ -z "$_cs_ddns_err" ] && _rpc_jhas ddns_token; then
                    _cs_ddns_tk=$(_rpc_jval ddns_token | tr -d '\r\n')
                    case "$_cs_ddns_tk" in
                        ""|*••••*) ;;
                        *)
                            _cs_dres=$(
                                WGOPILOT_SECRET_PAYLOAD="$_cs_ddns_tk"
                                export WGOPILOT_SECRET_PAYLOAD
                                _rpc_exec_json "Failed to save DDNS token" sh "${HELPERS_DIR}/settings_api.sh" --set DDNS_TOKEN "@env"
                            )
                            case "$_cs_dres" in *'"status":"error"'*|*'"status": "error"'*) _cs_ddns_err="$_cs_dres" ;; esac
                            ;;
                    esac
                    _cs_ddns_tk=""
                fi
                if [ -n "$_cs_ddns_err" ]; then
                    _rpc_invalidate_caches
                    printf '%s\n' "$_cs_ddns_err"
                else
                    if [ "$_cs_ddns_en" = "1" ]; then
                        _rpc_bg_run "configureServer update-ddns" 0 sh "${HELPERS_DIR}/settings_api.sh" --update-ddns
                    fi
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to update server settings" sh "${HELPERS_DIR}/server_manager.sh" --set-config "$_cs_rt" "$_cs_dn" "$_cs_ka" "$_cs_ep" "$_cs_pt"
                fi
                ;;
            getClientConf)
                _gcc_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_-')
                _gcc_fm=$(_rpc_jval format | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                if [ "$_gcc_fm" != "awg" ] && [ "$_gcc_fm" != "wg_443" ] && [ "$_gcc_fm" != "wg_split" ] && [ "$_gcc_fm" != "wg_split_443" ] && [ "$_gcc_fm" != "ovpn_tcp" ] && [ "$_gcc_fm" != "ovpn_udp" ] && [ "$_gcc_fm" != "ovpn" ]; then
                    _gcc_fm="wg"
                fi
                if [ -z "$_gcc_nm" ]; then
                    printf '{"status":"error","message":"Missing client name"}\n'
                elif command -v is_valid_peer_name >/dev/null 2>&1 && ! is_valid_peer_name "$_gcc_nm"; then
                    printf '{"status":"error","message":"Invalid client name."}\n'
                elif [ "$_gcc_fm" = "ovpn_tcp" ] || [ "$_gcc_fm" = "ovpn_udp" ] || [ "$_gcc_fm" = "ovpn" ]; then
                    _gcc_md="tcp443"
                    [ "$_gcc_fm" = "ovpn_udp" ] && _gcc_md="udp1194"
                    _gcc_ov=$(sh "${HELPERS_DIR}/server_manager.sh" --raw-ovpn "$_gcc_nm" "$_gcc_md" 2>/dev/null)
                    if [ -z "$_gcc_ov" ] || [ "$_gcc_ov" = "NOT_FOUND" ]; then
                        printf '{"status":"error","message":"Could not generate OpenVPN profile for %s."}\n' "$(jesc "$_gcc_nm")"
                    else
                        printf '{"status":"ok","name":"%s","format":"%s","conf":"%s","config":"%s","svg":"","qr_svg":""}\n' \
                            "$(jesc "$_gcc_nm")" "$_gcc_fm" "$(_rpc_jesc_ml "$_gcc_ov")" "$(_rpc_jesc_ml "$_gcc_ov")"
                    fi
                else
                    _gcc_f="/etc/wgopilot/server/clients/${_gcc_nm}.conf"
                    _gcc_ct=$(cat "$_gcc_f" 2>/dev/null)
                    _gcc_svg=""
                    if { [ "$_gcc_fm" = "wg_split" ] || [ "$_gcc_fm" = "wg_split_443" ]; } && [ -n "$_gcc_ct" ]; then
                        _gcc_lsub=""
                        command -v get_lan_cidr >/dev/null 2>&1 && _gcc_lsub=$(get_lan_cidr 2>/dev/null)
                        if [ -z "$_gcc_lsub" ]; then
                            _gcc_lip=$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1; exit}')
                            _gcc_lmsk=$(uci -q get network.lan.netmask 2>/dev/null | tr -d ' \t\r\n')
                            case "$_gcc_lip" in
                                */*) _gcc_lsub=$(compute_masked_cidr "$_gcc_lip" 2>/dev/null) ;;
                                *)
                                    if [ -n "$_gcc_lmsk" ] && command -v netmask_to_prefix >/dev/null 2>&1; then
                                        _gcc_lpfx=$(netmask_to_prefix "$_gcc_lmsk")
                                        _gcc_lsub=$(compute_masked_cidr "${_gcc_lip:-192.168.1.1}/${_gcc_lpfx:-24}" 2>/dev/null)
                                    fi
                                    ;;
                            esac
                        fi
                        [ -z "$_gcc_lsub" ] && _gcc_lsub="192.168.1.0/24"
                        _gcc_sraw=$(get_config_value "SERVER_SUBNET" "10.10.10.1/24" 2>/dev/null)
                        [ -z "$_gcc_sraw" ] && _gcc_sraw="10.10.10.1/24"
                        _gcc_ssub=$(printf '%s' "$_gcc_sraw" | awk -F/ '{m=($2!=""?$2:"24"); split($1,o,"."); if(length(o)==4) print o[1]"."o[2]"."o[3]".0/"m; else print "10.10.10.0/24"}')
                        _gcc_fb=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" 2>/dev/null | tr -dc '0-9')
                        [ -z "$_gcc_fb" ] && _gcc_fb="443"
                        _gcc_tmpsp="/tmp/wgopilot_client_${_gcc_fm}_$$.conf"
                        _rpc_reg_tmp "$_gcc_tmpsp"
                        _gcc_u=$(umask)
                        umask 077
                        awk -v lsub="$_gcc_lsub" -v ssub="$_gcc_ssub" -v fb="$_gcc_fb" -v fmt="$_gcc_fm" '
                            /^[ \t]*AllowedIPs[ \t]*=/ {
                                print "AllowedIPs = " lsub ", " ssub
                                next
                            }
                            fmt == "wg_split_443" && /^[ \t]*Endpoint[ \t]*=/ {
                                sub(/:[0-9]+[ \t\r]*$/, ":" fb)
                            }
                            { print }
                        ' "$_gcc_f" > "$_gcc_tmpsp" 2>/dev/null
                        chmod 600 "$_gcc_tmpsp" 2>/dev/null
                        umask "$_gcc_u"
                        _gcc_ct=$(cat "$_gcc_tmpsp" 2>/dev/null)
                        command -v qrencode >/dev/null 2>&1 && _gcc_svg=$(qrencode -t SVG < "$_gcc_tmpsp" 2>/dev/null)
                        rm -f "$_gcc_tmpsp" 2>/dev/null
                    elif [ "$_gcc_fm" = "wg_443" ] && [ -n "$_gcc_ct" ]; then
                        _gcc_fb=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" 2>/dev/null | tr -dc '0-9')
                        [ -z "$_gcc_fb" ] && _gcc_fb="443"
                        _gcc_tmp443="/tmp/wgopilot_client_443_$$.conf"
                        _rpc_reg_tmp "$_gcc_tmp443"
                        _gcc_u=$(umask)
                        umask 077
                        awk -v fb="$_gcc_fb" '
                            /^[ \t]*Endpoint[ \t]*=/ {
                                sub(/:[0-9]+[ \t\r]*$/, ":" fb)
                            }
                            { print }
                        ' "$_gcc_f" > "$_gcc_tmp443" 2>/dev/null
                        chmod 600 "$_gcc_tmp443" 2>/dev/null
                        umask "$_gcc_u"
                        _gcc_ct=$(cat "$_gcc_tmp443" 2>/dev/null)
                        command -v qrencode >/dev/null 2>&1 && _gcc_svg=$(qrencode -t SVG < "$_gcc_tmp443" 2>/dev/null)
                        rm -f "$_gcc_tmp443" 2>/dev/null
                    elif [ "$_gcc_fm" = "awg" ] && [ -n "$_gcc_ct" ]; then
                        if [ ! -x "/usr/bin/awg" ] && [ ! -d "/sys/module/amneziawg" ]; then
                            printf '{"status":"error","code":"amnezia_not_installed","message":"AmneziaWG Engine (kmod-amneziawg) is not installed on this router."}\n'
                            _gcc_nm=""
                        else
                            _gcc_p=$(sh "${HELPERS_DIR}/server_manager.sh" --ensure-awg-params 2>/dev/null)
                            [ -z "$_gcc_p" ] && _gcc_p="Jc = 4
Jmin = 40
Jmax = 400
S1 = 28
S2 = 84
H1 = 142851
H2 = 242851
H3 = 342851
H4 = 442851"
                            _gcc_tmp="/tmp/wgopilot_client_awg_$$.conf"
                            _rpc_reg_tmp "$_gcc_tmp"
                            _gcc_u=$(umask)
                            umask 077
                            awk -v p="$_gcc_p" 'tolower($0) ~ /^\[interface\]/ { print "[Interface]"; print p; next } { print }' "$_gcc_f" > "$_gcc_tmp" 2>/dev/null
                            chmod 600 "$_gcc_tmp" 2>/dev/null
                            umask "$_gcc_u"
                            _gcc_ct=$(cat "$_gcc_tmp" 2>/dev/null)
                            command -v qrencode >/dev/null 2>&1 && _gcc_svg=$(qrencode -t SVG < "$_gcc_tmp" 2>/dev/null)
                            rm -f "$_gcc_tmp" 2>/dev/null
                        fi
                    elif [ -f "$_gcc_f" ] && command -v qrencode >/dev/null 2>&1; then
                        _gcc_svg=$(qrencode -t SVG < "$_gcc_f" 2>/dev/null)
                    fi
                    if [ -n "$_gcc_nm" ]; then
                        printf '{"status":"ok","name":"%s","format":"%s","conf":"%s","config":"%s","svg":"%s","qr_svg":"%s"}\n' \
                            "$(jesc "$_gcc_nm")" "$_gcc_fm" "$(_rpc_jesc_ml "$_gcc_ct")" "$(_rpc_jesc_ml "$_gcc_ct")" "$(_rpc_jesc_ml "$_gcc_svg")" "$(_rpc_jesc_ml "$_gcc_svg")"
                    fi
                fi
                ;;
            addServerClient)
                _asc_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_-')
                _asc_sb=$(_rpc_jval remote_subnet | tr -cd '0-9./, ')
                _asc_ex=$(_rpc_jval expire_days | tr -cd '0-9')
                [ -z "$_asc_ex" ] && _asc_ex="0"
                if [ -z "$_asc_nm" ]; then
                    printf '{"status":"error","message":"Missing client name"}\n'
                elif command -v is_valid_peer_name >/dev/null 2>&1 && ! is_valid_peer_name "$_asc_nm"; then
                    printf '{"status":"error","message":"Invalid client name. Use 2-32 alphanumeric characters, hyphens, or underscores (e.g. iphone-15)."}\n'
                else
                    _asc_out=$(sh "${HELPERS_DIR}/server_manager.sh" --add "$_asc_nm" "" "$_asc_sb" "$_asc_ex" 2>&1)
                    case "$_asc_out" in
                        *"Error:"*|*"❌"*) printf '{"status":"error","message":"%s"}\n' "$(jesc "$_asc_out")" ;;
                        *) _rpc_invalidate_caches; printf '{"status":"ok","name":"%s"}\n' "$(jesc "$_asc_nm")" ;;
                    esac
                fi
                ;;
            removeServerClient)
                _rsc_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_-')
                if [ -z "$_rsc_nm" ]; then
                    printf '{"status":"error","message":"Missing client name"}\n'
                elif command -v is_valid_peer_name >/dev/null 2>&1 && ! is_valid_peer_name "$_rsc_nm"; then
                    printf '{"status":"error","message":"Invalid client name. Use 2-32 alphanumeric characters, hyphens, or underscores (e.g. iphone-15)."}\n'
                else
                    _rsc_out=$(sh "${HELPERS_DIR}/server_manager.sh" --remove "$_rsc_nm" 2>&1)
                    case "$_rsc_out" in
                        *"Error:"*|*"❌"*) printf '{"status":"error","message":"%s"}\n' "$(jesc "$_rsc_out")" ;;
                        *) _rpc_invalidate_caches; printf '{"status":"ok","name":"%s"}\n' "$(jesc "$_rsc_nm")" ;;
                    esac
                fi
                ;;
            renameServerClient)
                _rn_o=$(_rpc_jval old_name | tr -cd 'a-zA-Z0-9_-')
                _rn_n=$(_rpc_jval new_name | tr -cd 'a-zA-Z0-9_-')
                if [ -z "$_rn_o" ] || [ -z "$_rn_n" ]; then
                    printf '{"status":"error","message":"Invalid client name."}\n'
                elif [ "$_rn_o" = "$_rn_n" ]; then
                    printf '{"status":"ok","old_name":"%s","name":"%s"}\n' "$(jesc "$_rn_o")" "$(jesc "$_rn_n")"
                else
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to rename client peer" sh "${HELPERS_DIR}/server_manager.sh" --rename-client "$_rn_o" "$_rn_n" --json
                fi
                ;;
            toggleServerClient)
                _tsc_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_-')
                _tsc_md=$(_rpc_jval mode | tr -cd 'a-z')
                [ -z "$_tsc_md" ] && _tsc_md="toggle"
                if [ -z "$_tsc_nm" ]; then
                    printf '{"status":"error","message":"Missing client name"}\n'
                else
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to toggle client" sh "${HELPERS_DIR}/server_manager.sh" --toggle-client "$_tsc_nm" "$_tsc_md" --json
                fi
                ;;
            updateServerClient)
                _usc_nm=$(_rpc_jval name | tr -cd 'a-zA-Z0-9_-')
                _usc_sb=$(_rpc_jval remote_subnet | tr -cd 'a-zA-Z0-9./,- ')
                [ -z "$_usc_sb" ] && _usc_sb="none"
                _usc_ex=$(_rpc_jval expire_days | tr -cd 'a-zA-Z0-9')
                [ -z "$_usc_ex" ] && _usc_ex="keep"
                if [ -z "$_usc_nm" ]; then
                    printf '{"status":"error","message":"Missing client name"}\n'
                else
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to update client settings" sh "${HELPERS_DIR}/server_manager.sh" --update-client "$_usc_nm" "$_usc_sb" "$_usc_ex" --json
                fi
                ;;
            saveRemoteGuard)
                _srg_err=""
                if _rpc_jhas enabled && ! _rpc_is_bool_like "$(_rpc_jval enabled)"; then
                    _srg_err="Invalid enabled flag for Remote Management Guard."
                elif _rpc_jhas upnp && ! _rpc_is_bool_like "$(_rpc_jval upnp)"; then
                    _srg_err="Invalid upnp flag for Remote Management Guard."
                fi
                _srg_en=$(_rpc_jbool01 enabled)
                _srg_fp=$(_rpc_jval fallback_port | tr -cd '0-9')
                [ -z "$_srg_fp" ] && _srg_fp="443"
                if [ -z "$_srg_err" ] && { [ "$_srg_fp" -lt 0 ] || [ "$_srg_fp" -gt 65535 ]; } 2>/dev/null; then
                    _srg_err="Invalid fallback port."
                fi
                _srg_up="1"
                if _rpc_jhas upnp && [ "$(_rpc_jbool01 upnp)" = "0" ]; then _srg_up="0"; fi
                _srg_mm=$(_rpc_jval mesh_mode | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_srg_mm" ] && _srg_mm=$(_rpc_jval mesh_failover | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_srg_mm" ] && _srg_mm="auto"
                case "$_srg_mm" in
                    auto|tailscale|zerotier|off) ;;
                    *) [ -z "$_srg_err" ] && _srg_err="Invalid mesh_mode. Use auto, tailscale, zerotier, or off." ;;
                esac
                _srg_pp=$(_rpc_jval primary_port | tr -cd '0-9')
                if [ -n "$_srg_err" ]; then
                    printf '{"status":"error","message":"%s"}\n' "$(jesc "$_srg_err")"
                else
                    _rpc_invalidate_caches
                    _rpc_exec_json "Remote Management Guard update failed" sh "${HELPERS_DIR}/server_manager.sh" --save-remote-guard "$_srg_en" "$_srg_fp" "$_srg_up" "$_srg_mm" "$_srg_pp"
                fi
                ;;
            manageMeshPackage)
                _mmp_pk=$(_rpc_jval pkg | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                _mmp_ac=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                _rpc_invalidate_caches
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "mesh_pkg" "Mesh package operation failed" sh "${HELPERS_DIR}/server_manager.sh" --manage-mesh "$_mmp_pk" "$_mmp_ac"
                else
                    _rpc_exec_json "Mesh package operation failed" sh "${HELPERS_DIR}/server_manager.sh" --manage-mesh "$_mmp_pk" "$_mmp_ac"
                fi
                ;;
            setDoubleHop)
                if [ "$(_rpc_jbool01 enabled)" = "1" ]; then _sdh_f="on"; else _sdh_f="off"; fi
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to change Double-Hop mode" sh "${HELPERS_DIR}/server_manager.sh" --double-hop "$_sdh_f"
                ;;
            getPortForward)
                _rpc_exec_json '{"enabled":false,"active":false,"port":0}' sh "${HELPERS_DIR}/port_forward.sh" --status-json
                ;;
            setPortForward)
                _rpc_invalidate_caches
                if [ "$(_rpc_jbool01 enabled)" = "1" ]; then
                    _pf_out=$(sh "${HELPERS_DIR}/port_forward.sh" --start 2>/dev/null)
                    _pf_rc=$?
                    case "$_pf_out" in
                        *\{*\}*) _rpc_exec_json "Port forwarding operation failed" printf '%s\n' "$_pf_out" ;;
                        *)
                            if [ "$_pf_rc" -ne 0 ]; then
                                printf '{"status":"error","enabled":false,"message":"%s"}\n' "$(jesc "${_pf_out:-Port forwarding operation failed}")"
                            else
                                printf '{"status":"ok","enabled":true}\n'
                            fi
                            ;;
                    esac
                else
                    _pf_out=$(sh "${HELPERS_DIR}/port_forward.sh" --stop 2>/dev/null)
                    _pf_rc=$?
                    case "$_pf_out" in
                        *\{*\}*) _rpc_exec_json "Port forwarding operation failed" printf '%s\n' "$_pf_out" ;;
                        *)
                            if [ "$_pf_rc" -ne 0 ]; then
                                printf '{"status":"error","enabled":false,"message":"%s"}\n' "$(jesc "${_pf_out:-Port forwarding operation failed}")"
                            else
                                printf '{"status":"ok","enabled":false}\n'
                            fi
                            ;;
                    esac
                fi
                ;;
            setPortForwardTarget)
                _pft_ip=$(_rpc_jval target_ip | tr -cd '0-9.')
                _pft_pt=$(_rpc_jval target_port | tr -cd '0-9')
                _rpc_invalidate_caches
                _pft_out=$(sh "${HELPERS_DIR}/port_forward.sh" --set-target "$_pft_ip" "$_pft_pt" 2>/dev/null)
                _pft_rc=$?
                case "$_pft_out" in
                    *\{*\}*) _rpc_exec_json "Failed to update port forward target" printf '%s\n' "$_pft_out" ;;
                    *)
                        if [ "$_pft_rc" -ne 0 ]; then
                            printf '{"status":"error","message":"%s"}\n' "$(jesc "${_pft_out:-Failed to update port forward target}")"
                        else
                            printf '{"status":"ok","target_ip":"%s","target_port":"%s"}\n' "$(jesc "$_pft_ip")" "$(jesc "$_pft_pt")"
                        fi
                        ;;
                esac
                ;;

            # ---- Notifications & SMTP Engine (with smtp_user & @env secrets) ----
            getNotifications|getNotificationSettings)
                _gn_raw=$(_rpc_exec_json "Failed to read notification config" sh "${HELPERS_DIR}/notification_manager.sh" --json)
                case "$_gn_raw" in
                    *'"status":"ok"'*)
                        _gn_dw="false"; case "$_gn_raw" in *'"discord_webhook":""'*) ;; *'"discord_webhook":"'*) _gn_dw="true" ;; esac
                        _gn_tg="false"; case "$_gn_raw" in *'"telegram_bot_token":""'*) ;; *'"telegram_bot_token":"'*) _gn_tg="true" ;; esac
                        _gn_pdw="false"; case "$_gn_raw" in *'"peer_discord_webhook":""'*) ;; *'"peer_discord_webhook":"'*) _gn_pdw="true" ;; esac
                        _gn_ptg="false"; case "$_gn_raw" in *'"peer_telegram_bot_token":""'*) ;; *'"peer_telegram_bot_token":"'*) _gn_ptg="true" ;; esac
                        _gn_mt=$(_rpc_notify_mtime)
                        printf '%s,"discord_webhook_set":%s,"telegram_bot_token_set":%s,"peer_discord_webhook_set":%s,"peer_telegram_bot_token_set":%s,"mtime":%s}\n' \
                            "${_gn_raw%\}}" "$_gn_dw" "$_gn_tg" "$_gn_pdw" "$_gn_ptg" "$_gn_mt"
                        ;;
                    *)
                        printf '%s\n' "$_gn_raw"
                        ;;
                esac
                ;;
            saveNotifications)
                _snf_base_mt=$(_rpc_jval base_mtime | tr -dc '0-9')
                [ -z "$_snf_base_mt" ] && _snf_base_mt=0
                _snf_cur_mt=$(_rpc_notify_mtime)
                if _rpc_check_conflict "$_snf_base_mt" "$_snf_cur_mt"; then
                    :
                else
                (
                    set -- --save
                    _rpc_jhas enabled && set -- "$@" "NOTIFY_ENABLED" "$(_rpc_jbool01 enabled)"
                    if _rpc_jhas service; then
                        _v=$(_rpc_jval service | tr -cd 'a-z0-9_-')
                        [ -n "$_v" ] && set -- "$@" "NOTIFY_SERVICE" "$_v"
                    fi
                    _rpc_jhas ntfy_topic && set -- "$@" "NOTIFY_NTFY_TOPIC" "$(_rpc_jval ntfy_topic | tr -d '\r\n')"
                    _rpc_jhas ntfy_server && set -- "$@" "NOTIFY_NTFY_SERVER" "$(_rpc_jval ntfy_server | tr -d '\r\n')"
                    if _rpc_jhas discord_webhook; then
                        _v=$(_rpc_jval discord_webhook | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_DISCORD_WEBHOOK" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_DISCORD_WEBHOOK="$_v"; export WGOPILOT_SEC_NOTIFY_DISCORD_WEBHOOK; set -- "$@" "NOTIFY_DISCORD_WEBHOOK" "@env:WGOPILOT_SEC_NOTIFY_DISCORD_WEBHOOK" ;;
                        esac
                    fi
                    if _rpc_jhas telegram_bot_token; then
                        _v=$(_rpc_jval telegram_bot_token | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_TELEGRAM_BOT_TOKEN" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_TELEGRAM_BOT_TOKEN="$_v"; export WGOPILOT_SEC_NOTIFY_TELEGRAM_BOT_TOKEN; set -- "$@" "NOTIFY_TELEGRAM_BOT_TOKEN" "@env:WGOPILOT_SEC_NOTIFY_TELEGRAM_BOT_TOKEN" ;;
                        esac
                    fi
                    _rpc_jhas telegram_chat_id && set -- "$@" "NOTIFY_TELEGRAM_CHAT_ID" "$(_rpc_jval telegram_chat_id | tr -d '\r\n')"
                    if _rpc_jhas generic_url; then
                        _v=$(_rpc_jval generic_url | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_GENERIC_URL" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_GENERIC_URL="$_v"; export WGOPILOT_SEC_NOTIFY_GENERIC_URL; set -- "$@" "NOTIFY_GENERIC_URL" "@env:WGOPILOT_SEC_NOTIFY_GENERIC_URL" ;;
                        esac
                    fi
                    _rpc_jhas smtp_host && set -- "$@" "NOTIFY_SMTP_HOST" "$(_rpc_jval smtp_host | tr -d '\r\n')"
                    _rpc_jhas smtp_port && set -- "$@" "NOTIFY_SMTP_PORT" "$(_rpc_jval smtp_port | tr -dc '0-9')"
                    _rpc_jhas smtp_security && set -- "$@" "NOTIFY_SMTP_SECURITY" "$(_rpc_jval smtp_security | tr -d '\r\n')"
                    if _rpc_jhas smtp_from; then
                        _v=$(_rpc_jval smtp_from | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_SMTP_FROM" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_SMTP_FROM="$_v"; export WGOPILOT_SEC_NOTIFY_SMTP_FROM; set -- "$@" "NOTIFY_SMTP_FROM" "@env:WGOPILOT_SEC_NOTIFY_SMTP_FROM" ;;
                        esac
                    fi
                    if _rpc_jhas smtp_to; then
                        _v=$(_rpc_jval smtp_to | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_SMTP_TO" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_SMTP_TO="$_v"; export WGOPILOT_SEC_NOTIFY_SMTP_TO; set -- "$@" "NOTIFY_SMTP_TO" "@env:WGOPILOT_SEC_NOTIFY_SMTP_TO" ;;
                        esac
                    fi
                    if _rpc_jhas smtp_user; then
                        _v=$(_rpc_jval smtp_user | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_SMTP_USER" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_SMTP_USER="$_v"; export WGOPILOT_SEC_NOTIFY_SMTP_USER; set -- "$@" "NOTIFY_SMTP_USER" "@env:WGOPILOT_SEC_NOTIFY_SMTP_USER" ;;
                        esac
                    fi
                    if _rpc_jhas smtp_pass; then
                        _v=$(_rpc_jval smtp_pass | tr -d '\r\n')
                        case "$_v" in
                            ""|*"••••"*) ;;
                            *) WGOPILOT_SEC_NOTIFY_SMTP_PASS="$_v"; export WGOPILOT_SEC_NOTIFY_SMTP_PASS; set -- "$@" "NOTIFY_SMTP_PASS" "@env:WGOPILOT_SEC_NOTIFY_SMTP_PASS" ;;
                        esac
                    fi
                    _rpc_jhas deadman_enabled && set -- "$@" "NOTIFY_DEADMAN_ENABLED" "$(_rpc_jbool01 deadman_enabled)"
                    if _rpc_jhas deadman_url; then
                        _v=$(_rpc_jval deadman_url | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "NOTIFY_DEADMAN_URL" "" ;;
                            *) WGOPILOT_SEC_NOTIFY_DEADMAN_URL="$_v"; export WGOPILOT_SEC_NOTIFY_DEADMAN_URL; set -- "$@" "NOTIFY_DEADMAN_URL" "@env:WGOPILOT_SEC_NOTIFY_DEADMAN_URL" ;;
                        esac
                    fi
                    if _rpc_jhas throttle_minutes; then
                        _v=$(_rpc_jval throttle_minutes | tr -dc '0-9'); [ -z "$_v" ] && _v="30"
                        set -- "$@" "NOTIFY_THROTTLE_MINUTES" "$_v"
                    fi
                    if _rpc_jhas wan_down_threshold_min; then
                        _v=$(_rpc_jval wan_down_threshold_min | tr -dc '0-9'); [ -z "$_v" ] && _v="10"
                        set -- "$@" "NOTIFY_WAN_DOWN_THRESHOLD_MIN" "$_v"
                    fi
                    if _rpc_jhas key_age_days; then
                        _v=$(_rpc_jval key_age_days | tr -dc '0-9'); [ -z "$_v" ] && _v="60"
                        set -- "$@" "NOTIFY_KEY_AGE_DAYS" "$_v"
                    fi
                    if _rpc_jhas notify_peer_connect; then
                        set -- "$@" "NOTIFY_PEER_CONNECT" "$(_rpc_jbool01 notify_peer_connect)"
                    elif _rpc_jhas peer_connect; then
                        set -- "$@" "NOTIFY_PEER_CONNECT" "$(_rpc_jbool01 peer_connect)"
                    fi
                    _rpc_jhas peer_enabled && set -- "$@" "PEER_NOTIFY_ENABLED" "$(_rpc_jbool01 peer_enabled)"
                    if _rpc_jhas peer_service; then
                        _v=$(_rpc_jval peer_service | tr -cd 'a-z0-9_-')
                        [ -n "$_v" ] && set -- "$@" "PEER_NOTIFY_SERVICE" "$_v"
                    fi
                    _rpc_jhas peer_ntfy_topic && set -- "$@" "PEER_NOTIFY_NTFY_TOPIC" "$(_rpc_jval peer_ntfy_topic | tr -d '\r\n')"
                    _rpc_jhas peer_ntfy_server && set -- "$@" "PEER_NOTIFY_NTFY_SERVER" "$(_rpc_jval peer_ntfy_server | tr -d '\r\n')"
                    if _rpc_jhas peer_discord_webhook; then
                        _v=$(_rpc_jval peer_discord_webhook | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "PEER_NOTIFY_DISCORD_WEBHOOK" "" ;;
                            *) WGOPILOT_SEC_PEER_NOTIFY_DISCORD_WEBHOOK="$_v"; export WGOPILOT_SEC_PEER_NOTIFY_DISCORD_WEBHOOK; set -- "$@" "PEER_NOTIFY_DISCORD_WEBHOOK" "@env:WGOPILOT_SEC_PEER_NOTIFY_DISCORD_WEBHOOK" ;;
                        esac
                    fi
                    if _rpc_jhas peer_telegram_bot_token; then
                        _v=$(_rpc_jval peer_telegram_bot_token | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" "" ;;
                            *) WGOPILOT_SEC_PEER_NOTIFY_TELEGRAM_BOT_TOKEN="$_v"; export WGOPILOT_SEC_PEER_NOTIFY_TELEGRAM_BOT_TOKEN; set -- "$@" "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" "@env:WGOPILOT_SEC_PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ;;
                        esac
                    fi
                    _rpc_jhas peer_telegram_chat_id && set -- "$@" "PEER_NOTIFY_TELEGRAM_CHAT_ID" "$(_rpc_jval peer_telegram_chat_id | tr -d '\r\n')"
                    if _rpc_jhas peer_generic_url; then
                        _v=$(_rpc_jval peer_generic_url | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "PEER_NOTIFY_GENERIC_URL" "" ;;
                            *) WGOPILOT_SEC_PEER_NOTIFY_GENERIC_URL="$_v"; export WGOPILOT_SEC_PEER_NOTIFY_GENERIC_URL; set -- "$@" "PEER_NOTIFY_GENERIC_URL" "@env:WGOPILOT_SEC_PEER_NOTIFY_GENERIC_URL" ;;
                        esac
                    fi
                    if _rpc_jhas peer_smtp_to; then
                        _v=$(_rpc_jval peer_smtp_to | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "PEER_NOTIFY_SMTP_TO" "" ;;
                            *) WGOPILOT_SEC_PEER_NOTIFY_SMTP_TO="$_v"; export WGOPILOT_SEC_PEER_NOTIFY_SMTP_TO; set -- "$@" "PEER_NOTIFY_SMTP_TO" "@env:WGOPILOT_SEC_PEER_NOTIFY_SMTP_TO" ;;
                        esac
                    fi
                    _rpc_jhas peer_deadman_enabled && set -- "$@" "PEER_DEADMAN_ENABLED" "$(_rpc_jbool01 peer_deadman_enabled)"
                    if _rpc_jhas peer_deadman_url; then
                        _v=$(_rpc_jval peer_deadman_url | tr -d '\r\n')
                        case "$_v" in
                            *"••••"*) ;;
                            "") set -- "$@" "PEER_DEADMAN_URL" "" ;;
                            *) WGOPILOT_SEC_PEER_DEADMAN_URL="$_v"; export WGOPILOT_SEC_PEER_DEADMAN_URL; set -- "$@" "PEER_DEADMAN_URL" "@env:WGOPILOT_SEC_PEER_DEADMAN_URL" ;;
                        esac
                    fi
                    if [ "$#" -gt 1 ]; then
                        _ns_out=$(WGOPILOT_NO_TUI=1 sh "${HELPERS_DIR}/notification_manager.sh" "$@" 2>/dev/null)
                        _rpc_invalidate_caches
                        case "$_ns_out" in
                            *'"status":"ok"'*|*'"status": "ok"'*)
                                _ns_thr=$(get_config_value "NOTIFY_THROTTLE_MINUTES" "30" 2>/dev/null | tr -dc '0-9')
                                [ -z "$_ns_thr" ] && _ns_thr="30"
                                mkdir -p /etc/wgopilot 2>/dev/null && chmod 700 /etc/wgopilot 2>/dev/null
                                ( umask 077; printf 'THROTTLE_MINUTES=%s\nNOTIFY_THROTTLE_MINUTES=%s\n' "$_ns_thr" "$_ns_thr" > "/etc/wgopilot/notifications.conf.tmp.$$" 2>/dev/null && mv -f "/etc/wgopilot/notifications.conf.tmp.$$" "/etc/wgopilot/notifications.conf" 2>/dev/null ) || rm -f "/etc/wgopilot/notifications.conf.tmp.$$" 2>/dev/null
                                ;;
                            *'"status":"error"'*|*'"status": "error"'*)
                                printf '%s\n' "$_ns_out"
                                exit 0
                                ;;
                            *)
                                printf '{"status":"error","message":"Failed to save notification preferences"}\n'
                                exit 0
                                ;;
                        esac
                    fi
                    _snf_new_mt=$(_rpc_notify_mtime)
                    printf '{"status":"ok","message":"Notification preferences saved","mtime":%s}\n' "$_snf_new_mt"
                )
                fi
                ;;
            testNotification)
                _rpc_exec_json "Notification test failed" sh "${HELPERS_DIR}/notification_manager.sh" --test-json
                ;;
            testPeerNotifications)
                _rpc_exec_json "Peer broadcast test failed" sh "${HELPERS_DIR}/notification_manager.sh" --test-peer-json
                ;;
            installSmtpEngine)
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "smtp_engine" "Failed to install SMTP engine" sh "${HELPERS_DIR}/notification_manager.sh" --install-smtp-json
                else
                    _rpc_exec_json "Failed to install SMTP engine" sh "${HELPERS_DIR}/notification_manager.sh" --install-smtp-json
                fi
                ;;
            shredSmtpCredentials)
                _ssc_u=$(_rpc_jbool01 uninstall_pkg)
                _rpc_exec_json "Failed to delete SMTP credentials" sh "${HELPERS_DIR}/notification_manager.sh" --shred-smtp-json "$_ssc_u"
                ;;
            sendSupportEmail)
                _sse_to=$(_rpc_jval to_email | tr -d '\r\n')
                _sse_nt=$(_rpc_jval user_note | tr '\r\n' '  ')
                if [ -n "$_sse_to" ] && command -v is_valid_email_list >/dev/null 2>&1 && ! is_valid_email_list "$_sse_to"; then
                    printf '{"status":"error","code":"INVALID_EMAIL","message":"Recipient email address must be a valid email or comma-separated list of emails."}\n'
                else
                    _rpc_exec_json "Failed to dispatch support email" sh "${HELPERS_DIR}/notification_manager.sh" --send-support-email-json "$_sse_to" "$_sse_nt"
                fi
                ;;

            # ---- Maintenance, Watchdog, Standby, Cron & Conflicts ----
            getConflicts)
                _rpc_exec_json '{"status":"ok","has_conflicts":false,"conflicts":[]}' sh "${HELPERS_DIR}/conflict_detector.sh" --json
                ;;
            getUsage|getUsageStats)
                _rpc_exec_json "Usage tracker unavailable" sh "${HELPERS_DIR}/usage_tracker.sh" --json
                ;;
            resetUsage)
                _ru_out=$(sh "${HELPERS_DIR}/usage_tracker.sh" --reset 2>/dev/null)
                _ru_rc=$?
                _rpc_invalidate_caches
                if [ "$_ru_rc" -ne 0 ]; then
                    case "$_ru_out" in
                        *'"status":"error"'*|*'"status": "error"'*) printf '%s\n' "$_ru_out" ;;
                        *) printf '{"status":"error","message":"Failed to reset usage statistics"}\n' ;;
                    esac
                else
                    case "$_ru_out" in
                        *'"status":"ok"'*|*'"status": "ok"'*|*'"status":"error"'*|*'"status": "error"'*) printf '%s\n' "$_ru_out" ;;
                        *) printf '{"status":"error","message":"Failed to reset usage statistics"}\n' ;;
                    esac
                fi
                ;;
            getAutopilot)
                _gap_raw=$(_rpc_exec_json "Autopilot status unavailable" sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot-json)
                case "$_gap_raw" in
                    *'"status":"ok"'*)
                        case "$_gap_raw" in
                            *'"tod_rotation_schedule":'*) printf '%s\n' "$_gap_raw" ;;
                            *)
                                _gap_tod=$(get_config_value "TOD_ROTATION_SCHEDULE" "off" 2>/dev/null)
                                [ -z "$_gap_tod" ] && _gap_tod="off"
                                printf '%s,"tod_rotation_schedule":"%s"}\n' "${_gap_raw%\}}" "$(jesc "$_gap_tod")"
                                ;;
                        esac
                        ;;
                    *)
                        printf '%s\n' "$_gap_raw"
                        ;;
                esac
                ;;
            setAutopilot)
                _da=$(_rpc_jbool01 dismiss_advisory)
                _ddc=$(_rpc_jbool01 dismiss_data_cap)
                if [ "$_da" = "1" ]; then
                    cp -f /tmp/autopilot_advisory.last /tmp/autopilot_advisory.dismissed 2>/dev/null || printf '1\n' > /tmp/autopilot_advisory.dismissed 2>/dev/null
                    printf '1\n' > /tmp/autopilot_recovered.dismissed 2>/dev/null
                    printf '{"status":"ok","dismissed":true}\n'
                elif [ "$_ddc" = "1" ]; then
                    rm -f /tmp/wgopilot_usage/data_cap_alert.state 2>/dev/null
                    printf '{"status":"ok","dismissed":true}\n'
                else
                    if [ "$(_rpc_jbool01 enabled)" = "1" ]; then _sap_m="on"; else _sap_m="off"; fi
                    _rpc_invalidate_caches
                    _rpc_exec_json "Could not change Autopilot" sh "${HELPERS_DIR}/maintenance_api.sh" --autopilot "$_sap_m"
                fi
                ;;
            dismissAdvisory)
                _da_id=$(_rpc_jval id | tr -d '\r\n ')
                if [ -z "$_da_id" ] || ! printf '%s\n' "$_da_id" | grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'; then
                    printf '{"status":"error","message":"Invalid advisory ID."}\n'
                else
                    _da_file="${DISMISSED_ADVISORIES:-/etc/wgopilot/dismissed_advisories}"
                    mkdir -p "$(dirname "$_da_file")" 2>/dev/null
                    _da_save_ok=1
                    if ! grep -Fxq -e "$_da_id" "$_da_file" 2>/dev/null; then
                        _da_tmp="${_da_file}.tmp.$$"
                        if [ -f "$_da_file" ]; then
                            cp -f "$_da_file" "$_da_tmp" 2>/dev/null || : > "$_da_tmp"
                        else
                            : > "$_da_tmp"
                        fi
                        if printf '%s\n' "$_da_id" >> "$_da_tmp" 2>/dev/null; then
                            chmod 600 "$_da_tmp" 2>/dev/null || true
                            if ! mv -f "$_da_tmp" "$_da_file" 2>/dev/null; then
                                rm -f "$_da_tmp" 2>/dev/null
                                _da_save_ok=0
                            fi
                        else
                            rm -f "$_da_tmp" 2>/dev/null
                            _da_save_ok=0
                        fi
                    fi
                    if [ "$_da_save_ok" -eq 1 ]; then
                        printf '{"status":"ok","id":"%s","dismissed":true}\n' "$(jesc "$_da_id")"
                    else
                        printf '{"status":"error","message":"Failed to save dismissed advisory."}\n'
                    fi
                fi
                ;;
            getStandby)
                _rpc_exec_json "Standby status unavailable" sh "${HELPERS_DIR}/maintenance_api.sh" --standby-json
                ;;
            standbySwap)
                if _rpc_is_locked; then
                    _rpc_busy_json
                else
                    _rpc_invalidate_caches
                    WGOPILOT_NO_TUI=1 _rpc_exec_json "Standby swap failed" sh "${HELPERS_DIR}/maintenance_api.sh" --standby-swap
                    _rpc_invalidate_caches
                fi
                ;;
            standbyRefresh)
                _rpc_exec_json "Standby refresh failed" sh "${HELPERS_DIR}/maintenance_api.sh" --standby-refresh
                ;;
            pinStandby)
                _psb_t=$(_rpc_jval target | tr -cd 'a-zA-Z0-9_.:-')
                _psb_i=$(_rpc_jval ip | tr -cd '0-9a-fA-F.:')
                _psb_k=$(_rpc_jval pubkey | tr -cd 'a-zA-Z0-9+/=')
                _psb_p=$(_rpc_jval port | tr -cd '0-9')
                if [ -z "$_psb_t" ]; then
                    printf '{"status":"error","message":"Specify a server, city, or config file to pin as standby."}\n'
                else
                    _rpc_exec_json "Failed to pin standby server" sh "${HELPERS_DIR}/maintenance_api.sh" --standby-pin "$_psb_t" "$_psb_i" "$_psb_k" "$_psb_p"
                fi
                ;;
            unpinStandby)
                _rpc_exec_json "Failed to unpin standby server" sh "${HELPERS_DIR}/maintenance_api.sh" --standby-unpin
                ;;
            getFirewall)
                _rpc_exec_json "Firewall status unavailable" sh "${HELPERS_DIR}/maintenance_api.sh" --firewall-json
                ;;
            firewallRepair)
                if [ "$(_rpc_jbool01 rebuild)" = "1" ]; then _fwr_f="--firewall-rebuild"; else _fwr_f="--firewall-patch"; fi
                _rpc_invalidate_caches
                _rpc_exec_json "Firewall repair failed" sh "${HELPERS_DIR}/maintenance_api.sh" "$_fwr_f"
                ;;
            getCron)
                _rpc_exec_json '{"status":"ok","jobs":[]}' sh "${HELPERS_DIR}/maintenance_api.sh" --cron-json
                ;;
            restartNetwork)
                _rpc_exec_json '{"status":"ok","message":"Network restart started."}' sh "${HELPERS_DIR}/maintenance_api.sh" --restart-network
                ;;
            rebuildCache)
                _rpc_exec_json "Cache rebuild failed" sh "${HELPERS_DIR}/maintenance_api.sh" --rebuild-cache
                ;;
            syncAirports)
                _rpc_exec_json "Airport sync failed" sh "${HELPERS_DIR}/maintenance_api.sh" --sync-airports
                ;;
            setCronSchedule)
                _scs_j=$(_rpc_jval job | tr -cd 'a-zA-Z0-9_.-')
                _scs_s=$(_rpc_jval schedule | tr -d '\r\n')
                _rpc_exec_json "Could not update cron schedule" sh "${HELPERS_DIR}/maintenance_api.sh" --set-cron "$_scs_j" "$_scs_s"
                ;;
            runRepairWizard)
                _rpc_exec_json "Repair wizard failed" sh "${HELPERS_DIR}/maintenance_api.sh" --repair-json
                ;;
            syncDdnsEndpoint)
                _rpc_exec_json "DDNS endpoint sync failed" sh "${HELPERS_DIR}/autopilot.sh" --ddns-sync-json
                ;;
            updateDdns)
                _rpc_exec_json "DDNS update failed" sh "${HELPERS_DIR}/settings_api.sh" --update-ddns
                ;;
            rotateKeysNow)
                _rk_out=$(WGOPILOT_NO_TUI=1 _rpc_exec_json "Key rotation failed" sh "${HELPERS_DIR}/key_manager.sh" --rotate-json)
                _rpc_invalidate_caches
                printf '%s\n' "$_rk_out"
                ;;

            # ---- Optimizer, Network Advisor & Diagnostics ----
            getWorkloadAudit)
                _gwa_p=$(_rpc_jval profile | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                _rpc_exec_json "Workload audit unavailable" sh "${HELPERS_DIR}/optimizer.sh" --audit-json "$_gwa_p"
                ;;
            applyWorkloadProfile)
                _awp_p=$(_rpc_jval profile | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                if _rpc_jhas profile && [ -z "$_awp_p" ]; then
                    printf '{"status":"error","message":"Missing or invalid workload profile."}\n'
                else
                    [ -z "$_awp_p" ] && _awp_p="streaming"
                    case "$_awp_p" in
                        streaming|kodi|debrid|4k|video|iptv|gaming|game|voip|latency|p2p|torrent|torrenting|seed|privacy|security|lockdown|strict|wholehome|home|daily|work|wfh|balanced|standard)
                            _awp_out=$(_rpc_exec_json "Failed to apply workload profile" sh "${HELPERS_DIR}/optimizer.sh" --apply-json "$_awp_p")
                            _rpc_invalidate_caches
                            printf '%s\n' "$_awp_out"
                            ;;
                        *)
                            printf '{"status":"error","message":"Invalid workload profile."}\n'
                            ;;
                    esac
                fi
                ;;
            resetWorkloadProfile)
                _rwp_out=$(_rpc_exec_json "Failed to reset kernel parameters" sh "${HELPERS_DIR}/optimizer.sh" --reset-json)
                _rpc_invalidate_caches
                printf '%s\n' "$_rwp_out"
                ;;
            inspectDeviceConnections)
                _idc_ip=$(_rpc_jval ip | tr -cd '0-9.')
                if [ -z "$_idc_ip" ]; then
                    printf '{"status":"error","message":"Invalid LAN device IP."}\n'
                else
                    _rpc_exec_json "Device connection inspection failed" sh "${HELPERS_DIR}/network_advisor.sh" --inspect-device-json "$_idc_ip"
                fi
                ;;
            runBottleneckAnalysis)
                _rpc_exec_json "Bottleneck analysis failed" sh "${HELPERS_DIR}/network_advisor.sh" --bottleneck-json
                ;;
            probePathMtu)
                _rpc_exec_json "Path MTU probe failed" sh "${HELPERS_DIR}/network_advisor.sh" --mtu-probe-json
                ;;
            runDnsRace)
                _rpc_exec_json "DNS speed race failed" sh "${HELPERS_DIR}/network_advisor.sh" --dns-race-json
                ;;
            addCustomDns)
                _acd_l=$(_rpc_jval label | tr -cd 'a-zA-Z0-9 _.+-')
                _acd_i=$(_rpc_jval ip | tr -cd '0-9.')
                if [ -z "$_acd_l" ] || [ -z "$_acd_i" ]; then
                    printf '{"status":"error","message":"Enter a valid DNS label and IPv4 address"}\n'
                else
                    _rpc_exec_json "Failed to add custom DNS" sh "${HELPERS_DIR}/network_advisor.sh" --dns-add "$_acd_l" "$_acd_i"
                fi
                ;;
            removeCustomDns)
                _rcd_i=$(_rpc_jval ip | tr -cd '0-9.')
                if ! printf '%s\n' "$_rcd_i" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
                    printf '{"status":"error","message":"Invalid DNS IPv4 address. Enter 1 to 4 space-separated IP addresses (e.g. 1.1.1.1 9.9.9.9)."}\n'
                elif command -v is_valid_ipv4 >/dev/null 2>&1 && ! is_valid_ipv4 "$_rcd_i"; then
                    printf '{"status":"error","message":"Invalid DNS IPv4 address."}\n'
                else
                    _rpc_exec_json "Failed to remove custom DNS" sh "${HELPERS_DIR}/network_advisor.sh" --dns-del "$_rcd_i"
                fi
                ;;
            getHealthCard)
                _rpc_exec_json "Health card unavailable" sh "${HELPERS_DIR}/network_advisor.sh" --health-card-json
                ;;
            getDiagnostics)
                _gd_t=$(_rpc_jval type | tr -cd 'a-z')
                [ -z "$_gd_t" ] && _gd_t="alerts"
                _gd_n=$(_rpc_jval lines | tr -dc '0-9')
                [ -z "$_gd_n" ] && _gd_n=30
                [ "$_gd_n" -lt 1 ] 2>/dev/null && _gd_n=30
                [ "$_gd_n" -gt 500 ] 2>/dev/null && _gd_n=500
                case "$_gd_t" in
                    alerts)    _gd_raw=$(grep -v HEARTBEAT /tmp/net_catch.log 2>/dev/null | tail -n "$_gd_n") ;;
                    heartbeat) _gd_raw=$(tail -n "$_gd_n" /tmp/net_catch.log 2>/dev/null) ;;
                    autopilot) _gd_raw=$(tail -n "$_gd_n" /tmp/vpn_autopilot.log 2>/dev/null) ;;
                    *)         _gd_raw=$(logread 2>/dev/null | tail -n "$_gd_n" | sh "${HELPERS_DIR}/diagnostics.sh" --redact-stdin 2>/dev/null) ;;
                esac
                _gd_arr="[]"
                if [ -n "$_gd_raw" ]; then
                    _gd_arr=$(printf '%s\n' "$_gd_raw" | awk '
                        BEGIN { out=""; n=0 }
                        {
                            gsub(/\r$/, ""); gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); gsub(/\t/, "\\t")
                            if (n > 0) out = out ","
                            out = out "\"" $0 "\""
                            n++
                        }
                        END { printf "[%s]", out }
                    ')
                    [ -z "$_gd_arr" ] && _gd_arr="[]"
                fi
                printf '{"status":"ok","type":"%s","logs":%s}\n' "$(jesc "$_gd_t")" "$_gd_arr"
                ;;
            getUciChecklist)
                _rpc_exec_json "UCI checklist unavailable" sh "${HELPERS_DIR}/diagnostics.sh" --checklist-json
                ;;
            getMetrics)
                _rpc_exec_json "Metrics unavailable" sh "${HELPERS_DIR}/diagnostics.sh" --metrics-json
                ;;
            getComplianceReport)
                _rpc_exec_json "Compliance report unavailable" sh "${HELPERS_DIR}/diagnostics.sh" --compliance-json
                ;;
            getDebugStatus)
                _rpc_exec_json "Debug Flight Recorder status unavailable" sh "${HELPERS_DIR}/diagnostics.sh" --debug-status-json
                ;;
            startDebugTrace)
                _sdt_c=$(_rpc_jval code | tr -cd 'a-zA-Z0-9_-')
                if [ -z "$_sdt_c" ]; then
                    printf '{"status":"error","message":"Please enter the Support Unlock Code (WGO-XXXX-XXXX)."}\n'
                else
                    _rpc_exec_json "Failed to start Support Flight Recorder" sh "${HELPERS_DIR}/diagnostics.sh" --debug-start-json "$_sdt_c"
                fi
                ;;
            stopDebugTrace)
                _rpc_exec_json "Failed to close Support Flight Recorder" sh "${HELPERS_DIR}/diagnostics.sh" --debug-stop-json
                ;;
            runSelfAnalyzer)
                _rpc_exec_json "Pre-Support System Self-Analyzer failed" sh "${HELPERS_DIR}/diagnostics.sh" --self-analyze-json
                ;;
            applySelfAnalyzerFix)
                _asf_id=$(_rpc_jval fix_id | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                if [ -z "$_asf_id" ]; then
                    printf '{"status":"error","message":"Missing fix ID"}\n'
                else
                    _rpc_exec_json "Auto-Doctor remediation failed" sh "${HELPERS_DIR}/diagnostics.sh" --apply-fix-json "$_asf_id"
                fi
                ;;
            skipSelfAnalyzerFix)
                _ssf_id=$(_rpc_jval fix_id | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                if _rpc_jhas fix_id && [ -z "$_ssf_id" ]; then
                    printf '{"status":"error","message":"Invalid fix ID."}\n'
                else
                    [ -z "$_ssf_id" ] && _ssf_id="general"
                    _ssf_r=$(_rpc_jval reason | tr -d '\r\n')
                    [ -z "$_ssf_r" ] && _ssf_r="Preserving custom router/VPN configuration"
                    _rpc_exec_json "Failed to record skip reason" sh "${HELPERS_DIR}/diagnostics.sh" --skip-fix-json "$_ssf_id" "$_ssf_r"
                fi
                ;;
            pruneLogs)
                _pl_r=$(_rpc_jval retention | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9')
                [ -z "$_pl_r" ] && _pl_r=$(_rpc_jval target | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9')
                if { _rpc_jhas retention || _rpc_jhas target; } && [ -z "$_pl_r" ]; then
                    printf '{"status":"error","message":"Invalid log retention setting."}\n'
                else
                    [ -z "$_pl_r" ] && _pl_r="clear"
                    case "$_pl_r" in
                        clear|all|0|1d|3d|7d|14d|30d|90d|reports)
                            _rpc_exec_json "Log pruning failed" sh "${HELPERS_DIR}/diagnostics.sh" --prune-logs "$_pl_r"
                            ;;
                        *)
                            printf '{"status":"error","message":"Invalid log retention value. Use clear, 1d, 3d, 7d, 14d, 30d, or reports."}\n'
                            ;;
                    esac
                fi
                ;;
            cleanupReports)
                _rpc_exec_json "Diagnostic report & temp file cleanup failed" sh "${HELPERS_DIR}/diagnostics.sh" --cleanup-reports-json
                ;;

            # ---- Aliases, Help, Deals & Pilot's Logbook ----
            getAliases)
                _rpc_exec_json '{"status":"ok","aliases":[]}' sh "${HELPERS_DIR}/alias_manager.sh" --list-json
                ;;
            setAlias)
                _sa_a=$(_rpc_jval alias | tr -d '\r\n')
                _sa_c=$(_rpc_jval city | tr -d '\r\n')
                _sa_k=$(_rpc_jval country | tr -d '\r\n')
                _rpc_exec_json "Alias could not be saved" sh "${HELPERS_DIR}/alias_manager.sh" --set "$_sa_a" "$_sa_c" "$_sa_k"
                ;;
            removeAlias)
                _ra_a=$(_rpc_jval alias | tr -d '\r\n')
                _rpc_exec_json "Alias could not be removed" sh "${HELPERS_DIR}/alias_manager.sh" --remove "$_ra_a"
                ;;
            getHelp)
                if [ "$(get_config_value "DISCREET_MODE" "0" 2>/dev/null)" = "1" ]; then
                    printf '{"status":"ok","topic":"main","topics":["main"],"text":"Standard OpenWrt® network interface, routing policy, and diagnostics console."}\n'
                else
                    _gh_tp=$(_rpc_jval topic | tr -cd 'a-z_')
                    [ -z "$_gh_tp" ] && _gh_tp="main"
                    _gh_txt=$(cat "${HELPERS_DIR}/help/${_gh_tp}.txt" 2>/dev/null)
                    [ -z "$_gh_txt" ] && _gh_txt="No help text for this topic."
                    _gh_list=$(ls -1 "${HELPERS_DIR}/help/"*.txt 2>/dev/null | awk '
                        BEGIN { out=""; n=0 }
                        {
                            sub(/^.*\//, ""); sub(/\.txt$/, "")
                            if (n > 0) out = out ","
                            out = out "\"" $0 "\""
                            n++
                        }
                        END { print "[" out "]" }
                    ')
                    [ -z "$_gh_list" ] && _gh_list='["main"]'
                    printf '{"status":"ok","topic":"%s","topics":%s,"text":"%s"}\n' "$(jesc "$_gh_tp")" "$_gh_list" "$(_rpc_jesc_ml "$_gh_txt")"
                fi
                ;;
            getDeals)
                _dl_n="https://popeye-d-sailor.github.io/go/nordvpn"
                _dl_m="https://popeye-d-sailor.github.io/go/mullvad"
                _dl_s="https://popeye-d-sailor.github.io/go/surfshark"
                _dl_pr="https://popeye-d-sailor.github.io/go/protonvpn"
                _dl_pi="https://popeye-d-sailor.github.io/go/pia"
                _dl_gl="https://popeye-d-sailor.github.io/go/glinet"
                _dl_hw="https://popeye-d-sailor.github.io/go/hardware"
                _dl_sp="https://popeye-d-sailor.github.io/go/sponsor"
                if [ -f "/etc/wgopilot_links.conf" ]; then
                    while IFS='=' read -r _lk _lv || [ -n "$_lk" ]; do
                        _lv="${_lv%\"}" ; _lv="${_lv#\"}"
                        _lv="${_lv%"$(printf '\r')"}"
                        case "$_lk" in
                            URL_NORDVPN)   [ -n "$_lv" ] && _dl_n="$_lv" ;;
                            URL_MULLVAD)   [ -n "$_lv" ] && _dl_m="$_lv" ;;
                            URL_SURFSHARK) [ -n "$_lv" ] && _dl_s="$_lv" ;;
                            URL_PROTON)    [ -n "$_lv" ] && _dl_pr="$_lv" ;;
                            URL_PIA)       [ -n "$_lv" ] && _dl_pi="$_lv" ;;
                            URL_GLINET)    [ -n "$_lv" ] && _dl_gl="$_lv" ;;
                            URL_AMAZON_HW) [ -n "$_lv" ] && _dl_hw="$_lv" ;;
                            URL_SPONSOR)   [ -n "$_lv" ] && _dl_sp="$_lv" ;;
                        esac
                    done < "/etc/wgopilot_links.conf"
                fi
                printf '{"status":"ok","links":[{"name":"NordVPN®","url":"%s"},{"name":"Mullvad®","url":"%s"},{"name":"Surfshark®","url":"%s"},{"name":"Proton VPN®","url":"%s"},{"name":"Private Internet Access®","url":"%s"},{"name":"GL.iNet OpenWrt® Routers","url":"%s"},{"name":"Recommended Router Hardware","url":"%s"},{"name":"Support the Project (Sponsor / Ko-fi)","url":"%s"}]}\n' \
                    "$(jesc "$_dl_n")" "$(jesc "$_dl_m")" "$(jesc "$_dl_s")" "$(jesc "$_dl_pr")" "$(jesc "$_dl_pi")" "$(jesc "$_dl_gl")" "$(jesc "$_dl_hw")" "$(jesc "$_dl_sp")"
                ;;
            getNotes)
                _gn_tp=$(_rpc_jval topic | tr -cd 'a-zA-Z0-9_-')
                [ -z "$_gn_tp" ] && _gn_tp="general"
                _gn_path="/etc/wgopilot_notes/${_gn_tp}.txt"
                _gn_txt=$(cat "$_gn_path" 2>/dev/null)
                _gn_mt=$(wgp_file_mtime "$_gn_path" 0)
                printf '{"status":"ok","topic":"%s","note":"%s","mtime":%s}\n' "$(jesc "$_gn_tp")" "$(_rpc_jesc_ml "$_gn_txt")" "$_gn_mt"
                ;;
            saveNote)
                _sn_tp=$(_rpc_jval topic | tr -cd 'a-zA-Z0-9_-')
                [ -z "$_sn_tp" ] && ! _rpc_jhas topic && _sn_tp="general"
                _sn_nt=$(_rpc_jval note)
                if [ -z "$_sn_tp" ] || ! printf '%s\n' "$_sn_tp" | grep -qE '^[a-zA-Z0-9]'; then
                    printf '{"status":"error","message":"Invalid topic name. Use 2-64 letters, numbers, hyphens, or underscores."}\n'
                elif [ "${#_sn_nt}" -gt 65536 ] 2>/dev/null; then
                    printf '{"status":"error","message":"Note exceeds maximum Logbook page size of 64 KB (65,536 characters) to protect router flash."}\n'
                else
                    _sn_path="/etc/wgopilot_notes/${_sn_tp}.txt"
                    _sn_base_mt=$(_rpc_jval base_mtime | tr -dc '0-9')
                    [ -z "$_sn_base_mt" ] && _sn_base_mt=0
                    _sn_cur_mt=$(wgp_file_mtime "$_sn_path" 0)
                    if _rpc_check_conflict "$_sn_base_mt" "$_sn_cur_mt"; then
                        :
                    else
                        _rpc_ensure_notes_init "$_sn_tp"
                        _sn_tmp="${_sn_path}.tmp.$$"
                        _rpc_reg_tmp "$_sn_tmp"
                        _sn_u=$(umask)
                        umask 077
                        if printf '%s' "$_sn_nt" > "$_sn_tmp" 2>/dev/null && chmod 600 "$_sn_tmp" 2>/dev/null && mv -f "$_sn_tmp" "$_sn_path" 2>/dev/null; then
                            chmod 600 "$_sn_path" 2>/dev/null
                            umask "$_sn_u"
                            _sn_new_mt=$(wgp_file_mtime "$_sn_path" 0)
                            printf '{"status":"ok","topic":"%s","saved":true,"mtime":%s}\n' "$(jesc "$_sn_tp")" "$_sn_new_mt"
                        else
                            rm -f "$_sn_tmp" 2>/dev/null
                            umask "$_sn_u"
                            printf '{"status":"error","code":"flash_full","message":"Router flash storage (/overlay) is full or read-only. Free up space in Backups or Diagnostics."}\n'
                        fi
                    fi
                fi
                ;;
            deleteNote)
                _dn_tp=$(_rpc_jval topic | tr -cd 'a-zA-Z0-9_-')
                [ -z "$_dn_tp" ] && ! _rpc_jhas topic && _dn_tp="general"
                if [ -z "$_dn_tp" ] || ! printf '%s\n' "$_dn_tp" | grep -qE '^[a-zA-Z0-9]'; then
                    printf '{"status":"error","message":"Invalid topic name. Use 2-64 letters, numbers, hyphens, or underscores."}\n'
                else
                    _rpc_ensure_notes_init "$_dn_tp"
                    rm -f "/etc/wgopilot_notes/${_dn_tp}.txt" 2>/dev/null
                    printf '{"status":"ok","topic":"%s","deleted":true}\n' "$(jesc "$_dn_tp")"
                fi
                ;;
            renameNote)
                _rnn_o=$(_rpc_jval old_topic | tr -cd 'a-zA-Z0-9_-')
                _rnn_n=$(_rpc_jval new_topic | tr -cd 'a-zA-Z0-9_-')
                if [ -z "$_rnn_o" ] || [ -z "$_rnn_n" ]; then
                    printf '{"status":"error","message":"Invalid page name."}\n'
                elif [ "$_rnn_o" = "$_rnn_n" ]; then
                    printf '{"status":"ok","old_topic":"%s","topic":"%s"}\n' "$(jesc "$_rnn_o")" "$(jesc "$_rnn_n")"
                elif [ -f "/etc/wgopilot_notes/${_rnn_n}.txt" ]; then
                    printf '{"status":"error","message":"A Logbook page with that name already exists."}\n'
                else
                    _rpc_ensure_notes_init "$_rnn_o" "$_rnn_n"
                    _rn_tmp="/etc/wgopilot_notes/${_rnn_n}.txt.tmp.$$"
                    _rpc_reg_tmp "$_rn_tmp"
                    _rn_u=$(umask)
                    umask 077
                    _rn_ok=0
                    if [ -f "/etc/wgopilot_notes/${_rnn_o}.txt" ]; then
                        if cp -f "/etc/wgopilot_notes/${_rnn_o}.txt" "$_rn_tmp" 2>/dev/null && chmod 600 "$_rn_tmp" 2>/dev/null && mv -f "$_rn_tmp" "/etc/wgopilot_notes/${_rnn_n}.txt" 2>/dev/null; then
                            chmod 600 "/etc/wgopilot_notes/${_rnn_n}.txt" 2>/dev/null
                            rm -f "/etc/wgopilot_notes/${_rnn_o}.txt" 2>/dev/null
                            _rn_ok=1
                        else
                            rm -f "$_rn_tmp" 2>/dev/null
                        fi
                    else
                        if : > "$_rn_tmp" 2>/dev/null && chmod 600 "$_rn_tmp" 2>/dev/null && mv -f "$_rn_tmp" "/etc/wgopilot_notes/${_rnn_n}.txt" 2>/dev/null; then
                            chmod 600 "/etc/wgopilot_notes/${_rnn_n}.txt" 2>/dev/null
                            _rn_ok=1
                        else
                            rm -f "$_rn_tmp" 2>/dev/null
                        fi
                    fi
                    umask "$_rn_u"
                    if [ "$_rn_ok" -eq 1 ]; then
                        printf '{"status":"ok","old_topic":"%s","topic":"%s"}\n' "$(jesc "$_rnn_o")" "$(jesc "$_rnn_n")"
                    else
                        printf '{"status":"error","message":"Failed to write renamed Logbook page (storage full or read-only)."}\n'
                    fi
                fi
                ;;
            listNotes)
                _ln_topics=""
                if [ -d "/etc/wgopilot_notes" ]; then
                    for _nf in /etc/wgopilot_notes/*.txt; do
                        [ -f "$_nf" ] || continue
                        _nt="${_nf##*/}"; _nt="${_nt%.txt}"
                        _ln_topics="${_ln_topics}${_nt}
"
                    done
                fi
                if [ ! -f "/etc/wgopilot_notes/.initialized" ]; then
                    for _seed in general devices port_forward isp_quirks cockpit-status split-tunnel-domains diagnostics-stream; do
                        _ln_topics="${_ln_topics}${_seed}
"
                    done
                fi
                printf '{"status":"ok","notes":['
                _ln_first="1"
                _ln_sorted=$(printf '%s' "$_ln_topics" | grep -v '^$' | sort -u)
                while IFS= read -r _nt; do
                    [ -z "$_nt" ] && continue
                    _nf="/etc/wgopilot_notes/${_nt}.txt"
                    _nc=""
                    _ns="0"
                    _np=""
                    if [ -f "$_nf" ]; then
                        _nc=$(cat "$_nf" 2>/dev/null)
                        _ns=$(wc -c < "$_nf" 2>/dev/null | tr -dc '0-9')
                        _np=$(printf '%s' "$_nc" | awk '{ s=$0; if (length(s)>80) s=substr(s,1,80); printf "%s", s; exit }')
                    fi
                    [ "$_ln_first" = "0" ] && printf ','
                    _ln_first="0"
                    printf '{"topic":"%s","size":%s,"preview":"%s","content":"%s"}' \
                        "$(jesc "$_nt")" "${_ns:-0}" "$(_rpc_jesc_ml "$_np")" "$(_rpc_jesc_ml "$_nc")"
                done << EOF
$_ln_sorted
EOF
                printf ']}\n'
                ;;

            # ---- Software Updates ----
            getUpdateStatus)
                _rpc_exec_json "Update status unavailable" sh "${HELPERS_DIR}/update_manager.sh" --status-json
                ;;
            checkUpdate)
                _rpc_exec_json "Update check failed" sh "${HELPERS_DIR}/update_manager.sh" --check --json
                ;;
            runUpdate)
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "run_update" "Software update failed" sh "${HELPERS_DIR}/update_manager.sh" --apply --json
                else
                    _rpc_exec_json "Software update failed" sh "${HELPERS_DIR}/update_manager.sh" --apply --json
                fi
                ;;
            fixAndRetryUpdate)
                _rpc_exec_json "Update auto-fix and retry failed" sh "${HELPERS_DIR}/update_manager.sh" --fix-and-retry --json
                ;;
            setAutoUpdate)
                if [ "$(_rpc_jbool01 enabled)" = "1" ]; then
                    _rpc_exec_json "Failed to update Auto-Update mode" sh "${HELPERS_DIR}/update_manager.sh" --set-mode auto
                else
                    _rpc_exec_json "Failed to update Auto-Update mode" sh "${HELPERS_DIR}/update_manager.sh" --set-mode manual
                fi
                ;;
            clearUpdateError)
                _rpc_exec_json "Failed to clear update rollback alert" sh "${HELPERS_DIR}/update_manager.sh" --simulate-fail "clear" --json
                ;;

            # ---- i18n Language Engine ----
            getLanguagePack)
                _gl_lg=$(get_config_value "UI_LANG" "en" 2>/dev/null | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                [ -z "$_gl_lg" ] && _gl_lg="en"
                if [ "$_gl_lg" = "en" ] || [ ! -s "/etc/wgopilot/i18n_active.json" ]; then
                    printf '{"status":"ok","lang":"%s","pack_installed":false,"pack_size":0,"dictionary":{}}\n' "$(jesc "$_gl_lg")"
                else
                    _gl_sz=$(wc -c < /etc/wgopilot/i18n_active.json 2>/dev/null | tr -dc '0-9')
                    _gl_dc=$(cat /etc/wgopilot/i18n_active.json 2>/dev/null)
                    [ -z "$_gl_dc" ] && _gl_dc="{}"
                    printf '{"status":"ok","lang":"%s","pack_installed":true,"pack_size":%s,"dictionary":%s}\n' "$(jesc "$_gl_lg")" "${_gl_sz:-0}" "$_gl_dc"
                fi
                ;;
            setLanguage)
                _sl_lg=$(_rpc_jval lang | tr 'A-Z' 'a-z' | tr -cd 'a-z')
                [ -z "$_sl_lg" ] && ! _rpc_jhas lang && _sl_lg="en"
                _sl_pk=$(_rpc_jval pack_json)
                if [ -z "$_sl_lg" ]; then
                    printf '{"status":"error","message":"Invalid language code."}\n'
                elif [ -n "$_sl_pk" ] && [ "$_sl_lg" != "en" ]; then
                    _sl_pt=$(printf '%s' "$_sl_pk" | jsonfilter -t '@' 2>/dev/null)
                    if [ "$_sl_pt" != "object" ]; then
                        printf '{"status":"error","message":"Invalid JSON in offline language pack"}\n'
                    elif [ "${#_sl_pk}" -gt 262144 ] 2>/dev/null; then
                        printf '{"status":"error","message":"Offline language pack exceeds 256 KB maximum limit"}\n'
                    else
                        _sl_tmp="/tmp/wgopilot_i18n_upload_$$.json"
                        _rpc_reg_tmp "$_sl_tmp"
                        _sl_u=$(umask)
                        umask 077
                        printf '%s\n' "$_sl_pk" > "$_sl_tmp" 2>/dev/null
                        chmod 600 "$_sl_tmp" 2>/dev/null
                        umask "$_sl_u"
                        _sl_pk=""
                        _sl_res=$(_rpc_exec_json "Failed to apply offline language pack" sh "${HELPERS_DIR}/i18n_manager.sh" --set-lang "$_sl_lg" --offline-file "$_sl_tmp")
                        rm -f "$_sl_tmp" 2>/dev/null
                        printf '%s\n' "$_sl_res"
                    fi
                else
                    _rpc_exec_json "Failed to switch interface language" sh "${HELPERS_DIR}/i18n_manager.sh" --set-lang "$_sl_lg"
                fi
                ;;

            # ---- Anti-Censorship, Stealth, Travel Capsule, Duress & Cover Mode ----
            getCensorshipStatus)
                _rpc_exec_json "Failed to query censorship & network shield status" sh "${HELPERS_DIR}/censorship_shield.sh" --status
                ;;
            acknowledgeStealthBriefing)
                if _rpc_jhas ack && ! _rpc_is_bool_like "$(_rpc_jval ack)"; then
                    printf '{"status":"error","message":"Invalid ack value."}\n'
                else
                    _asb_a=$(_rpc_jbool01 ack)
                    _rpc_exec_json "Failed to update Safety Briefing acknowledgment" sh "${HELPERS_DIR}/censorship_shield.sh" --set-stealth-ack "$_asb_a"
                fi
                ;;
            setStealthPreset)
                if _rpc_jhas enabled && ! _rpc_is_bool_like "$(_rpc_jval enabled)"; then
                    printf '{"status":"error","message":"Invalid enabled value."}\n'
                else
                    if [ "$(_rpc_jbool01 enabled)" = "1" ]; then _ssp_m="on"; else _ssp_m="off"; fi
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to update Stealth & Resilient Transport Preset" sh "${HELPERS_DIR}/censorship_shield.sh" --stealth-preset "$_ssp_m"
                fi
                ;;
            syncClockHttps)
                _rpc_exec_json "Failed to synchronize router clock over HTTPS" sh "${HELPERS_DIR}/censorship_shield.sh" --sync-clock
                ;;
            installAmneziaWg)
                _rpc_invalidate_caches
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "amnezia_wg" "Failed to install AmneziaWG packages" sh "${HELPERS_DIR}/censorship_shield.sh" --install-amnezia
                else
                    _rpc_exec_json "Failed to install AmneziaWG packages" sh "${HELPERS_DIR}/censorship_shield.sh" --install-amnezia
                fi
                ;;
            uninstallAmneziaWg)
                _rpc_invalidate_caches
                if [ "$(_rpc_jbool01 async)" = "1" ]; then
                    _rpc_launch_async_job "amnezia_wg_rm" "Failed to uninstall AmneziaWG packages" sh "${HELPERS_DIR}/censorship_shield.sh" --uninstall-amneziawg
                else
                    _rpc_exec_json "Failed to uninstall AmneziaWG packages" sh "${HELPERS_DIR}/censorship_shield.sh" --uninstall-amneziawg
                fi
                ;;
            setDnsShield)
                _sds_m=$(_rpc_jval mode | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_sds_m" ] && _sds_m="off"
                _sds_u=$(_rpc_jval custom_url | tr -d '\r\n')
                _rpc_invalidate_caches
                if [ -n "$_sds_u" ]; then
                    _rpc_exec_json "Failed to configure RAM-only DNS Shield" sh "${HELPERS_DIR}/censorship_shield.sh" --dns-shield "$_sds_m" "$_sds_u"
                else
                    _rpc_exec_json "Failed to configure RAM-only DNS Shield" sh "${HELPERS_DIR}/censorship_shield.sh" --dns-shield "$_sds_m"
                fi
                ;;
            setFlightSchedule)
                _sfs_m=$(_rpc_jval mode | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_sfs_m" ] && _sfs_m="off"
                _sfs_s=$(_rpc_jval start_hour | tr -cd '0-9'); [ -z "$_sfs_s" ] && _sfs_s="0"
                _sfs_e=$(_rpc_jval end_hour | tr -cd '0-9'); [ -z "$_sfs_e" ] && _sfs_e="6"
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to update daily VPN flight schedule" sh "${HELPERS_DIR}/censorship_shield.sh" --flight-schedule "$_sfs_m" "$_sfs_s" "$_sfs_e"
                ;;
            emergencyClearCredentials)
                _ecc_c=$(_rpc_jval confirm | tr -d ' \t\r\n')
                if [ "$_ecc_c" != "CLEAR" ]; then
                    printf '{"status":"error","message":"Confirmation token CLEAR is required"}\n'
                else
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to clear stored keys and profiles" sh "${HELPERS_DIR}/censorship_shield.sh" --emergency-clear
                fi
                ;;
            getCapsuleChannels)
                _rpc_exec_json "Failed to query notification channels for Travel Capsule" sh "${HELPERS_DIR}/censorship_shield.sh" --capsule-channels-json
                ;;
            createTravelCapsule)
                _ctc_pw=$(_rpc_jval passphrase | tr -d '\r\n')
                _ctc_res=$(
                    WGOPILOT_SECRET_PAYLOAD="$_ctc_pw"
                    export WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to create Travel & Checkpoint Capsule" sh "${HELPERS_DIR}/censorship_shield.sh" --create-capsule "@env"
                )
                _ctc_pw=""
                if printf '%s' "$_ctc_res" | grep -q '"status":"ok"' && [ -s "/tmp/sys-gateway-diag.bin" ]; then
                    _rpc_attach_capsule_download "$_ctc_res" "/tmp/sys-gateway-diag.bin"
                else
                    printf '%s\n' "$_ctc_res"
                fi
                ;;
            dispatchTravelCapsule)
                _dtc_ch=$(_rpc_jval channels | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_,')
                _rpc_exec_json "Failed to dispatch Travel & Checkpoint Capsule" sh "${HELPERS_DIR}/censorship_shield.sh" --dispatch-capsule "$_dtc_ch"
                ;;
            restoreTravelCapsule)
                _rtc_pw=$(_rpc_jval passphrase | tr -d '\r\n')
                _rtc_b64=$(_rpc_jval data_b64 | tr -d ' \t\r\n')
                _rtc_tgt="/tmp/sys-gateway-diag.bin"
                if [ -n "$_rtc_b64" ]; then
                    if [ "${#_rtc_b64}" -gt 1398104 ]; then
                        _rtc_b64=""
                        _rtc_pw=""
                        printf '{"status":"error","failed_step":"Capsule Upload Size Check","message":"Capsule archive exceeds Web UI upload limit (1 MB raw) — copy to /tmp and restore via CLI instead."}\n'
                        _rtc_tgt=""
                    else
                        _rtc_free_kb=$(_rpc_free_tmp_ram_kb)
                        _rtc_est_kb=$(( ${#_rtc_b64} * 3 / 4096 + 1 ))
                        if [ $((_rtc_est_kb * 3 + 512)) -gt "${_rtc_free_kb:-16384}" ]; then
                            _rtc_b64=""
                            _rtc_pw=""
                            printf '{"status":"error","failed_step":"Capsule Upload RAM Check","message":"Insufficient free router RAM/tmpfs (%s KB available) to safely stage this Travel Capsule."}\n' "${_rtc_free_kb:-0}"
                            _rtc_tgt=""
                        else
                            _rtc_u=$(umask)
                            umask 077
                            if ! _rpc_b64dec_to_file "$_rtc_b64" "$_rtc_tgt" || [ ! -s "$_rtc_tgt" ]; then
                                umask "$_rtc_u"
                                _rtc_b64=""
                                _rtc_pw=""
                                printf '{"status":"error","failed_step":"Capsule Upload Decode","message":"Invalid base64 capsule upload payload."}\n'
                                _rtc_tgt=""
                            else
                                chmod 600 "$_rtc_tgt" 2>/dev/null
                                umask "$_rtc_u"
                            fi
                        fi
                    fi
                fi
                _rtc_b64=""
                if [ -n "$_rtc_tgt" ]; then
                    (
                        WGOPILOT_SECRET_PAYLOAD="$_rtc_pw"
                        export WGOPILOT_SECRET_PAYLOAD
                        _rpc_exec_json "Failed to restore Travel & Checkpoint Capsule" sh "${HELPERS_DIR}/censorship_shield.sh" --restore-capsule "$_rtc_tgt"
                    )
                fi
                _rtc_pw=""
                ;;
            uninstallAfterCapsule)
                _uac_c=$(_rpc_jval confirm | tr -d ' \t\r\n')
                _uac_d=$(_rpc_jbool01 ack_download)
                _uac_n=$(_rpc_jbool01 ack_notify)
                _rpc_exec_json "Failed to initiate post-capsule uninstall" sh "${HELPERS_DIR}/censorship_shield.sh" --uninstall-after-capsule "$_uac_c" "$_uac_d" "$_uac_n"
                ;;
            configureDuressPassword)
                if _rpc_jhas enabled && ! _rpc_is_bool_like "$(_rpc_jval enabled)"; then
                    printf '{"status":"error","message":"Invalid enabled value."}\n'
                else
                _cdp_en=$(_rpc_jbool01 enabled)
                _cdp_dur=$(_rpc_jval duress_pass | tr -d '\r\n')
                _cdp_adm=$(_rpc_jval admin_pass | tr -d '\r\n')
                if [ -z "$_cdp_dur" ] && [ -n "$_cdp_adm" ]; then
                    _cdp_dur="$_cdp_adm"
                    _cdp_adm=""
                fi
                _cdp_cap=$(_rpc_jval capsule_pass | tr -d '\r\n')
                _cdp_ssh=$(_rpc_jval ssh_duress_pass | tr -d '\r\n')
                _cdp_ch=$(_rpc_jval channels | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_,')
                _cdp_sc=$(_rpc_jval sync_schedule | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_*/ -')
                [ -z "$_cdp_sc" ] && _cdp_sc="off"
                _cdp_cg="1"
                if _rpc_jhas sync_only_changed && [ "$(_rpc_jbool01 sync_only_changed)" = "0" ]; then _cdp_cg="0"; fi
                _cdp_se=$(_rpc_jbool01 ssh_enabled)
                _cdp_bm=$(_rpc_jval button_mode | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                (
                    WGOPILOT_DURESS_PASS="$_cdp_dur"
                    WGOPILOT_DURESS_ADMIN_PASS="$_cdp_adm"
                    WGOPILOT_DURESS_SSH_PASS="$_cdp_ssh"
                    WGOPILOT_SECRET_PAYLOAD="$_cdp_cap"
                    export WGOPILOT_DURESS_PASS WGOPILOT_DURESS_ADMIN_PASS WGOPILOT_DURESS_SSH_PASS WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to configure Secondary Privacy / Duress Password" sh "${HELPERS_DIR}/censorship_shield.sh" --configure-duress "$_cdp_en" "$_cdp_ch" "$_cdp_sc" "$_cdp_cg" "$_cdp_se" "$_cdp_bm"
                )
                _cdp_dur=""; _cdp_adm=""; _cdp_cap=""; _cdp_ssh=""
                fi
                ;;
            testDuressPassword)
                _tdp_c=$(_rpc_jval candidate_pass | tr -d '\r\n')
                (
                    WGOPILOT_SECRET_PAYLOAD="$_tdp_c"
                    export WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to run Secondary Privacy / Duress Password practice test" sh "${HELPERS_DIR}/censorship_shield.sh" --test-duress "@env"
                )
                _tdp_c=""
                ;;
            runPeriodicCapsuleSync)
                _rpc_dl=$(_rpc_jbool01 download_copy)
                _rpc_res=$(_rpc_exec_json "Failed to run Periodic Capsule Auto-Sync" sh "${HELPERS_DIR}/censorship_shield.sh" --periodic-capsule-sync --force)
                if [ "$_rpc_dl" = "1" ] && printf '%s' "$_rpc_res" | grep -q '"status":"ok"'; then
                    _rpc_bin="/etc/wgopilot/capsule_staged/sys-gateway-diag.bin"
                    [ ! -s "$_rpc_bin" ] && _rpc_bin="/tmp/sys-gateway-diag.bin"
                    _rpc_attach_capsule_download "$_rpc_res" "$_rpc_bin"
                else
                    printf '%s\n' "$_rpc_res"
                fi
                ;;
            setPhysicalButtonTrigger)
                _pbt_m=$(_rpc_jval mode | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                [ -z "$_pbt_m" ] && _pbt_m="off"
                _rpc_exec_json "Failed to configure physical router button trigger" sh "${HELPERS_DIR}/censorship_shield.sh" --button-trigger "$_pbt_m"
                ;;
            setGuestLanIsolation)
                if _rpc_jhas enabled && ! _rpc_is_bool_like "$(_rpc_jval enabled)"; then
                    printf '{"status":"error","message":"Invalid enabled value."}\n'
                elif _rpc_jhas use_port_443 && ! _rpc_is_bool_like "$(_rpc_jval use_port_443)"; then
                    printf '{"status":"error","message":"Invalid use_port_443 value."}\n'
                else
                    if [ "$(_rpc_jbool01 enabled)" = "1" ]; then _sdg_e="on"; else _sdg_e="off"; fi
                    _sdg_p="1"
                    if _rpc_jhas use_port_443 && [ "$(_rpc_jbool01 use_port_443)" = "0" ]; then _sdg_p="0"; fi
                    _rpc_invalidate_caches
                    _rpc_exec_json "Failed to configure Guest LAN Isolation" sh "${HELPERS_DIR}/censorship_shield.sh" --isolate-lan "$_sdg_e" "$_sdg_p"
                fi
                ;;
            setDomesticBypass)
                _sdb_c=$(_rpc_jval country | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                [ -z "$_sdb_c" ] && _sdb_c="off"
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to configure Domestic Country Services Direct Bypass" sh "${HELPERS_DIR}/censorship_shield.sh" --domestic-bypass "$_sdb_c"
                ;;
            setWanMacPrivacy)
                _swm_m=$(_rpc_jval mode | tr -cd 'a-zA-Z0-9:_-')
                [ -z "$_swm_m" ] && _swm_m="restore"
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to configure WAN MAC Address Privacy" sh "${HELPERS_DIR}/censorship_shield.sh" --wan-mac "$_swm_m"
                ;;
            captivePortalAssist)
                _cpa_a=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                [ -z "$_cpa_a" ] && ! _rpc_jhas action && _cpa_a="status"
                case "$_cpa_a" in
                    stop)
                        _cpa_pid=""
                        [ -f /tmp/wgopilot_captive.pid ] && _cpa_pid=$(tr -dc '0-9' < /tmp/wgopilot_captive.pid 2>/dev/null)
                        _cpa_was_ks="1"
                        _cpa_was_conn="1"
                        _cpa_proto=""
                        if [ -f /tmp/wgopilot_captive.state ]; then
                            _v_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -d '\r\n')
                            [ -n "$_v_ks" ] && _cpa_was_ks="$_v_ks"
                            _v_cn=$(awk -F= '$1=="WAS_CONN"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -d '\r\n')
                            [ -n "$_v_cn" ] && _cpa_was_conn="$_v_cn"
                            _cpa_proto=$(awk -F= '$1=="CAPTIVE_PROTO"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                        fi
                        rm -f /tmp/wgopilot_captive.pid /tmp/wgopilot_captive.state 2>/dev/null
                        [ -n "$_cpa_pid" ] && _kill_pid_tree "$_cpa_pid"
                        if [ "$_cpa_was_ks" = "1" ]; then
                            (
                                load_config 2>/dev/null
                                set_config_value "KILL_SWITCH" "1"
                                KILL_SWITCH="1"
                                set_killswitch_state 1 1 >/dev/null 2>&1 || true
                                enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
                                apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1 || true
                                apply_ks_conntrack_guard >/dev/null 2>&1 || true
                            ) >/dev/null 2>&1
                            _rpc_invalidate_caches
                        fi
                        if [ "$_cpa_was_conn" = "1" ]; then
                            _cpa_force_ovpn="0"
                            [ "$_cpa_proto" = "ovpn" ] && _cpa_force_ovpn="1"
                            _rpc_bg_run "captivePortalAssist reconnect" 0 sh -c '
                                _h="$1"; _b="$2"; _ks="$3"; _fo="$4"
                                . "$_h/common.sh" 2>/dev/null
                                load_config
                                _cp_tp="${TUNNEL_PROTOCOL:-wireguard}"
                                if [ "$_fo" = "1" ]; then
                                    case "$_cp_tp" in openvpn*) ;; *) _cp_tp="openvpn_udp" ;; esac
                                fi
                                case "$_cp_tp" in
                                    openvpn*) "$_h/openvpn_engine.sh" --up "${OVPN_ACTIVE_PROFILE:-}" "$_cp_tp" || connect_vpn || "$_b" up ;;
                                    *) connect_vpn || "$_b" up ;;
                                esac
                                if [ "$_ks" = "1" ]; then
                                    set_killswitch_state 1 1 >/dev/null 2>&1 || true
                                    enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
                                    apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1 || true
                                    apply_ks_conntrack_guard >/dev/null 2>&1 || true
                                fi
                            ' _ "$HELPERS_DIR" "$WGOPILOT_BIN" "$_cpa_was_ks" "$_cpa_force_ovpn"
                            printf '{"status":"ok","active":false,"remaining_sec":0,"redirect_detected":false,"portal_url":"","reconnecting":true,"reconnected":false,"message":"Cabin Seal (Kill Switch) re-engaged; reconnecting VPN tunnel in background..."}\n'
                        else
                            _rpc_invalidate_caches
                            printf '{"status":"ok","active":false,"remaining_sec":0,"redirect_detected":false,"portal_url":"","reconnecting":false,"reconnected":false,"message":"Captive Portal Assist ended and previous firewall settings restored."}\n'
                        fi
                        ;;
                    status|start|extend|check)
                        _cpa_m=$(_rpc_jval minutes | tr -dc '0-9')
                        [ -z "$_cpa_m" ] && _cpa_m=5
                        [ "$_cpa_m" -lt 1 ] 2>/dev/null && _cpa_m=1
                        [ "$_cpa_m" -gt 120 ] 2>/dev/null && _cpa_m=120
                        [ "$_cpa_a" != "status" ] && _rpc_invalidate_caches
                        _rpc_exec_json "Failed to execute Captive Portal Assistant" sh "${HELPERS_DIR}/censorship_shield.sh" --captive-portal "$_cpa_a" "$_cpa_m"
                        ;;
                    *)
                        printf '{"status":"error","message":"Invalid captive portal action. Use status, start, stop, or extend."}\n'
                        ;;
                esac
                ;;
            getWanUplinks)
                _rpc_exec_json "Failed to query WAN uplinks status" sh "${HELPERS_DIR}/censorship_shield.sh" --wan-uplink status
                ;;
            setWanUplink)
                _swu_i=$(_rpc_jval interface | tr -cd 'a-zA-Z0-9_.-')
                [ -z "$_swu_i" ] && _swu_i="auto"
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to set WAN uplink interface" sh "${HELPERS_DIR}/censorship_shield.sh" --wan-uplink set "$_swu_i"
                ;;
            applyAwgPreset)
                _aap_p=$(_rpc_jval preset | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
                [ -z "$_aap_p" ] && _aap_p="off"
                _rpc_invalidate_caches
                if [ "$_aap_p" = "generate_warp" ]; then
                    _aap_wn=$(_rpc_jval warp_name | tr -cd 'a-zA-Z0-9_-'); [ -z "$_aap_wn" ] && _aap_wn="warp_amnezia"
                    _aap_wp=$(_rpc_jval warp_port | tr -dc '0-9'); [ -z "$_aap_wp" ] && _aap_wp="2408"
                    _aap_wc=$(_rpc_jbool01 warp_connect)
                    _rpc_exec_json "Failed to generate Cloudflare WARP AmneziaWG profile" sh "${HELPERS_DIR}/censorship_shield.sh" --generate-warp-awg "$_aap_wn" "$_aap_wp" "$_aap_wc"
                else
                    _aap_cp=$(_rpc_jval custom_params | tr -cd '0-9,')
                    _rpc_exec_json "Failed to apply AmneziaWG framing preset" sh "${HELPERS_DIR}/censorship_shield.sh" --awg-preset "$_aap_p" "$_aap_cp"
                fi
                ;;
            setColdBootGuard)
                _cbg_m=$(_rpc_jval mode | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                [ -z "$_cbg_m" ] && _cbg_m=$(_rpc_jval action | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                case "$_cbg_m" in
                    confirm)
                        date +%s > /tmp/wgopilot_boot_confirmed 2>/dev/null
                        if [ -f "/tmp/wgopilot_deadman_boot.pid" ]; then
                            _cbg_pid=$(tr -dc '0-9' < /tmp/wgopilot_deadman_boot.pid 2>/dev/null)
                            rm -f /tmp/wgopilot_deadman_boot.pid /tmp/wgopilot_deadman_boot.expires 2>/dev/null
                            [ -n "$_cbg_pid" ] && _kill_pid_tree "$_cbg_pid"
                        else
                            rm -f /tmp/wgopilot_deadman_boot.expires 2>/dev/null
                        fi
                        printf '{"status":"ok","confirmed":true,"message":"Router custody confirmed — Cold Boot Dead-Man timer disarmed."}\n'
                        ;;
                    off|discreet_standby|smart_standby|deadman_10m|status)
                        [ "$_cbg_m" != "status" ] && _rpc_invalidate_caches
                        _rpc_exec_json "Failed to configure Power-Loss / Cold Boot Guard" sh "${HELPERS_DIR}/censorship_shield.sh" --cold-boot-guard "$_cbg_m"
                        ;;
                    *)
                        printf '{"status":"error","message":"Invalid mode. Use: off | discreet_standby | smart_standby | deadman_10m | confirm | status"}\n'
                        ;;
                esac
                ;;
            verifyCoverUnlock)
                _vcu_k=$(_rpc_jval keyword | tr -d '\r\n')
                (
                    WGOPILOT_SECRET_PAYLOAD="$_vcu_k"
                    export WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to verify cover unlock keyword" sh "${HELPERS_DIR}/censorship_shield.sh" --verify-cover-unlock
                )
                _vcu_k=""
                ;;
            setCoverUnlockKey)
                _scu_k=$(_rpc_jval keyword | tr -d '\r\n')
                (
                    WGOPILOT_SECRET_PAYLOAD="$_scu_k"
                    export WGOPILOT_SECRET_PAYLOAD
                    _rpc_exec_json "Failed to set cover unlock key" sh "${HELPERS_DIR}/censorship_shield.sh" --set-cover-unlock
                )
                _scu_k=""
                ;;
            getCoverAuditLog)
                _rpc_exec_json "Failed to read Cover Mode Activity Log" sh "${HELPERS_DIR}/censorship_shield.sh" --cover-audit-get-json
                ;;
            clearCoverAuditLog)
                _rpc_exec_json "Failed to clear Cover Mode Activity Log" sh "${HELPERS_DIR}/censorship_shield.sh" --cover-audit-clear
                ;;
            sendCoverAuditLog)
                _sca_t=$(_rpc_jval target | tr -d '\r\n')
                [ -z "$_sca_t" ] && _sca_t="notify"
                _rpc_exec_json "Failed to dispatch Cover Mode Activity Log" sh "${HELPERS_DIR}/censorship_shield.sh" --cover-audit-send "$_sca_t"
                ;;
            getProviderCatalog)
                _gpc_sync=$(get_config_value "REMOTE_CATALOG_SYNC" "manual" 2>/dev/null)
                [ -z "$_gpc_sync" ] && _gpc_sync="manual"
                _gpc_cat='{"status":"ok","source":"builtin","providers":{}}'
                if [ -s "/etc/wgopilot/provider_catalog.json" ]; then
                    _gpc_raw=$(cat /etc/wgopilot/provider_catalog.json 2>/dev/null)
                    case "$_gpc_raw" in \{*\}) _gpc_cat="$_gpc_raw" ;; esac
                fi
                printf '{"status":"ok","remote_catalog_sync":"%s","provider_catalog":%s}\n' "$(jesc "$_gpc_sync")" "$_gpc_cat"
                ;;
            lockCoverView)
                _rpc_invalidate_caches
                _rpc_exec_json "Failed to re-lock Cover View" sh "${HELPERS_DIR}/censorship_shield.sh" --lock-cover-view
                ;;
            getAsyncJobStatus)
                _gaj_id=$(_rpc_jval job_id | tr -d '\r\n ')
                case "$_gaj_id" in
                    ""|*[!a-zA-Z0-9_-]*)
                        printf '{"status":"error","state":"invalid","message":"Invalid job_id format."}\n'
                        ;;
                    *)
                        if [ "${#_gaj_id}" -gt 120 ] 2>/dev/null; then
                            printf '{"status":"error","state":"invalid","message":"Invalid job_id format."}\n'
                        else
                            _rpc_prune_async_jobs
                            _gaj_f="/tmp/wgopilot_job_${_gaj_id}.json"
                            if [ -s "$_gaj_f" ]; then
                                cat "$_gaj_f"
                            else
                                printf '{"status":"error","state":"not_found","job_id":"%s","message":"Async job not found or expired."}\n' "$(jesc "$_gaj_id")"
                            fi
                        fi
                        ;;
                esac
                ;;
            syncRemoteCatalogs)
                _rpc_invalidate_caches
                _rpc_exec_json "Remote catalog refresh completed (using local built-in fallback)" sh "${HELPERS_DIR}/referral_menu.sh" --sync-catalogs-json
                ;;
            testLed)
                _tl_led=$(_rpc_jval led | tr -d '\r\n ')
                if [ -z "$_tl_led" ]; then
                    printf '{"status":"error","message":"Select a router hardware LED first before testing."}\n'
                elif [ "$_tl_led" = "led" ]; then
                    printf '{"status":"error","message":"Generic unnamed pwm-leds device (led) is excluded; select a named router LED."}\n'
                else
                    case "$_tl_led" in
                        *..*|*/*|*[!A-Za-z0-9:._-]*)
                            printf '{"status":"error","message":"Invalid router LED device name."}\n'
                            ;;
                        *)
                            _rpc_exec_json "Failed to blink router LED" sh "${HELPERS_DIR}/led_manager.sh" --test "$_tl_led" --json
                            ;;
                    esac
                fi
                ;;
            importGlinetVpn)
                if [ ! -f "/etc/config/wireguard" ]; then
                    printf '{"status":"error","message":"GL.iNet WireGuard configuration (/etc/config/wireguard) was not found on this router."}\n'
                else
                    (
                        . "${HELPERS_DIR}/common.sh" 2>/dev/null
                        . "${HELPERS_DIR}/vault.sh" 2>/dev/null
                        _gl_main=$(uci -q get wireguard.global.main_server 2>/dev/null || uci -q get wireguard.@proxy[0].main_server 2>/dev/null || true)
                        _gl_sec=""
                        if [ -n "$_gl_main" ]; then
                            for _cand in "$_gl_main" "peer_${_gl_main}"; do
                                _cpk=$(uci -q get "wireguard.${_cand}.private_key" 2>/dev/null || true)
                                if [ -n "$_cpk" ] && is_wireguard_private_key_valid "$_cpk"; then
                                    _gl_sec="$_cand"
                                    break
                                fi
                            done
                        fi
                        if [ -z "$_gl_sec" ]; then
                            for _cand in $(uci -q show wireguard 2>/dev/null | sed -n 's/^wireguard\.\([^.=]*\)\.private_key=.*/\1/p'); do
                                _cpk=$(uci -q get "wireguard.${_cand}.private_key" 2>/dev/null || true)
                                if [ -n "$_cpk" ] && is_wireguard_private_key_valid "$_cpk"; then
                                    _gl_sec="$_cand"
                                    break
                                fi
                            done
                        fi
                        _gl_pk=""
                        [ -n "$_gl_sec" ] && _gl_pk=$(uci -q get "wireguard.${_gl_sec}.private_key" 2>/dev/null | tr -d '\r\n ')
                        if [ -z "$_gl_pk" ] || ! is_wireguard_private_key_valid "$_gl_pk"; then
                            unset -v _gl_pk _cpk
                            printf '{"status":"error","message":"No valid WireGuard private key was found in /etc/config/wireguard."}\n'
                            exit 0
                        fi
                        _gl_gid=$(uci -q get "wireguard.${_gl_sec}.group_id" 2>/dev/null || true)
                        _gl_gname=""
                        [ -n "$_gl_gid" ] && _gl_gname=$(uci -q get "wireguard.group_${_gl_gid}.name" 2>/dev/null || true)
                        _gl_pname=$(uci -q get "wireguard.${_gl_sec}.name" 2>/dev/null || true)
                        _gl_ep=$(uci -q get "wireguard.${_gl_sec}.end_point" 2>/dev/null || uci -q get "wireguard.${_gl_sec}.endpoint" 2>/dev/null || true)
                        _gl_dns=$(uci -q get "wireguard.${_gl_sec}.dns" 2>/dev/null || true)
                        _gl_hint=$(printf '%s %s %s %s' "$_gl_gname" "$_gl_pname" "$_gl_ep" "$_gl_dns" | tr 'A-Z' 'a-z')
                        _gl_prov="custom"
                        _gl_lbl="Static Config Mode"
                        case "$_gl_hint" in
                            *nordvpn*|*" nord "*|nord*|*103.86.96.100*) _gl_prov="nordvpn"; _gl_lbl="NordVPN" ;;
                            *surfshark*|*162.252.172.57*) _gl_prov="surfshark"; _gl_lbl="Surfshark" ;;
                            *mullvad*|*10.64.0.1*) _gl_prov="mullvad"; _gl_lbl="Mullvad" ;;
                            *"private internet access"*|*privateinternetaccess*|*" pia "*|pia*) _gl_prov="pia"; _gl_lbl="PIA" ;;
                        esac
                        if ! vault_store_secret "$_gl_prov" "$_gl_pk" --force; then
                            unset -v _gl_pk _cpk
                            printf '{"status":"error","message":"Failed to seal WireGuard key into Hardware Vault."}\n'
                            exit 0
                        fi
                        _gl_if=$(get_config_value "INTERFACE" "wgopilot"); [ -z "$_gl_if" ] && _gl_if="wgopilot"
                        if uci -q get "network.${_gl_if}" >/dev/null 2>&1; then
                            printf 'set network.%s.private_key=%s\ncommit network\n' "$_gl_if" "$_gl_pk" | uci -q batch 2>/dev/null || true
                        fi
                        unset -v _gl_pk _cpk
                        set_config_value "PROVIDER" "$_gl_prov"
                        set_config_value "PROVIDER_CONFIGURED" "1"
                        _rpc_invalidate_caches
                        printf '{"status":"ok","provider":"%s","provider_label":"%s","message":"Imported %s key for WireGuard from GL.iNet into WGOPilot Hardware Vault."}\n' \
                            "$(jesc "$_gl_prov")" "$(jesc "$_gl_lbl")" "$(jesc "$_gl_lbl")"
                    )
                fi
                ;;
            disableGlinetVpn)
                if [ -f /etc/config/wireguard ]; then
                    uci -q set wireguard.global.enable='0' 2>/dev/null || true
                    uci -q set wireguard.@proxy[0].enable='0' 2>/dev/null || true
                    uci -q commit wireguard 2>/dev/null || true
                fi
                [ -x /etc/init.d/wireguard ] && /etc/init.d/wireguard stop >/dev/null 2>&1 || true
                [ -x /etc/init.d/gl_vpn ] && { /etc/init.d/gl_vpn stop >/dev/null 2>&1; /etc/init.d/gl_vpn disable >/dev/null 2>&1; } || true
                for _gli in wgclient1 wgclient; do
                    command -v ifdown >/dev/null 2>&1 && ifdown "$_gli" >/dev/null 2>&1 || true
                    command -v ip >/dev/null 2>&1 && ip link set dev "$_gli" down >/dev/null 2>&1 || true
                done
                _rpc_invalidate_caches
                printf '{"status":"ok","message":"Disabled stock GL.iNet VPN client cleanly."}\n'
                ;;
            *)
                printf '{"status":"error","message":"Method not supported in legacy shell RPC mode"}\n'
                ;;
        esac
        ;;
esac
