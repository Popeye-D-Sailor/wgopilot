#!/bin/sh
# ==============================================================================
# Helper: Software Version & Automatic/Manual Update Engine
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

UPDATE_STATUS_CACHE="${UPDATE_STATUS_CACHE:-/tmp/wgopilot_update_status}"
UPDATE_CONF="${UPDATE_CONF:-/etc/wgopilot/update.conf}"
ADVISORIES_URL="${WGOPILOT_ADVISORIES_URL:-https://popeye-d-sailor.github.io/catalog/advisories.json}"
ADVISORIES_CACHE="${ADVISORIES_CACHE:-/tmp/wgopilot_advisories.json}"
DISMISSED_ADVISORIES="${DISMISSED_ADVISORIES:-/etc/wgopilot/dismissed_advisories}"
DEFAULT_UPDATE_URL="https://raw.githubusercontent.com/Popeye-D-Sailor/wgopilot/main/VERSION"
DEFAULT_TARBALL_URL="https://github.com/Popeye-D-Sailor/wgopilot/archive/refs/heads/main.tar.gz"
UPDATE_CRON_PATTERN="update_manager.sh"
UPDATE_CRON_LINE="15 4 * * * /usr/share/wgopilot/helpers/update_manager.sh --cron >/dev/null 2>&1"
MANUAL_RETRY_HINT="Run 'wgopilot update' in SSH, press 'U' in the CLI Cockpit menu, or click 'Retry Install Manually' in the Web Cockpit."

# Compare two semantic versions (returns 0 if $1 > $2, 1 otherwise)
version_gt() {
    local raw1="${1#v}"
    local raw2="${2#v}"
    raw1="${raw1%%+*}"
    raw2="${raw2%%+*}"
    local c1="${raw1%%-*}"
    local c2="${raw2%%-*}"
    local pre1="" pre2=""
    case "$raw1" in *-*) pre1="${raw1#*-}" ;; esac
    case "$raw2" in *-*) pre2="${raw2#*-}" ;; esac

    local v1=$(printf '%s' "$c1" | sed 's/[^0-9.].*//')
    local v2=$(printf '%s' "$c2" | sed 's/[^0-9.].*//')
    [ -z "$v1" ] && return 1
    [ -z "$v2" ] && return 0

    local m1=$(printf '%s' "$v1" | cut -d. -f1)
    local n1=$(printf '%s' "$v1" | cut -d. -f2)
    local p1=$(printf '%s' "$v1" | cut -d. -f3)
    local m2=$(printf '%s' "$v2" | cut -d. -f1)
    local n2=$(printf '%s' "$v2" | cut -d. -f2)
    local p2=$(printf '%s' "$v2" | cut -d. -f3)

    m1=${m1:-0}; n1=${n1:-0}; p1=${p1:-0}
    m2=${m2:-0}; n2=${n2:-0}; p2=${p2:-0}

    [ "$m1" -gt "$m2" ] 2>/dev/null && return 0
    [ "$m1" -lt "$m2" ] 2>/dev/null && return 1
    [ "$n1" -gt "$n2" ] 2>/dev/null && return 0
    [ "$n1" -lt "$n2" ] 2>/dev/null && return 1
    [ "$p1" -gt "$p2" ] 2>/dev/null && return 0
    [ "$p1" -lt "$p2" ] 2>/dev/null && return 1

    # Core versions are equal: release > pre-release
    [ -z "$pre1" ] && [ -n "$pre2" ] && return 0
    [ -n "$pre1" ] && [ -z "$pre2" ] && return 1
    [ "$pre1" = "$pre2" ] && return 1

    # Compare dot-separated pre-release identifiers (with numeric suffix awareness, e.g. rc10 > rc2 > rc1)
    local idx=1 s1 s2 a1 a2 d1 d2 is_n1 is_n2
    while true; do
        s1=$(printf '%s' "$pre1" | awk -F. -v i="$idx" '{print $i}')
        s2=$(printf '%s' "$pre2" | awk -F. -v i="$idx" '{print $i}')
        [ -z "$s1" ] && [ -z "$s2" ] && return 1
        [ -z "$s1" ] && return 1
        [ -z "$s2" ] && return 0
        if [ "$s1" != "$s2" ]; then
            is_n1=0; is_n2=0
            case "$s1" in ''|*[!0-9]*) ;; *) is_n1=1 ;; esac
            case "$s2" in ''|*[!0-9]*) ;; *) is_n2=1 ;; esac
            if [ "$is_n1" -eq 1 ] && [ "$is_n2" -eq 1 ]; then
                [ "$s1" -gt "$s2" ] 2>/dev/null && return 0 || return 1
            fi
            [ "$is_n1" -eq 1 ] && [ "$is_n2" -eq 0 ] && return 1
            [ "$is_n1" -eq 0 ] && [ "$is_n2" -eq 1 ] && return 0
            a1=$(printf '%s' "$s1" | sed 's/[0-9]*$//')
            d1=$(printf '%s' "$s1" | sed 's/^[^0-9]*//')
            a2=$(printf '%s' "$s2" | sed 's/[0-9]*$//')
            d2=$(printf '%s' "$s2" | sed 's/^[^0-9]*//')
            if [ "$a1" = "$a2" ] && [ -n "$d1" ] && [ -n "$d2" ]; then
                case "$d1" in *[!0-9]*) ;; *)
                    case "$d2" in *[!0-9]*) ;; *)
                        [ "$d1" -gt "$d2" ] 2>/dev/null && return 0 || return 1
                    ;; esac
                ;; esac
            fi
            if awk -v x="$s1" -v y="$s2" 'BEGIN { exit (x > y ? 0 : 1) }'; then
                return 0
            fi
            return 1
        fi
        idx=$((idx + 1))
    done
}

get_current_version() {
    local v=""
    if [ -f "${INSTALL_DIR:-/usr/share/wgopilot}/VERSION" ]; then
        v=$(cat "${INSTALL_DIR:-/usr/share/wgopilot}/VERSION" 2>/dev/null | tr -d '\r\n ')
    fi
    [ -z "$v" ] && v="${WGOPILOT_VERSION:-1.0.0}"
    echo "$v"
}

is_auto_update_enabled() {
    load_config 2>/dev/null
    local au=$(get_config_value "AUTO_UPDATE" "${DEFAULT_AUTO_UPDATE:-0}")
    case "$au" in
        1|true|on|auto|yes) return 0 ;;
        *) return 1 ;;
    esac
}

is_advisories_enabled() {
    load_config 2>/dev/null
    local adv_en
    adv_en=$(get_config_value "ADVISORIES_ENABLED" "${DEFAULT_ADVISORIES_ENABLED:-1}")
    case "$(printf '%s' "$adv_en" | tr 'A-Z' 'a-z')" in
        0|false|off|no|disabled) return 1 ;;
        *) return 0 ;;
    esac
}

_advisories_awk_parse() {
    local mode="${1:-json}"
    local cli_id_file="${ADVISORY_CLI_ID_FILE:-/tmp/wgopilot_last_cli_advisory_id}"
    [ "$mode" = "cli" ] && rm -f "$cli_id_file" 2>/dev/null || true
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || ! is_advisories_enabled || [ ! -s "$ADVISORIES_CACHE" ]; then
        [ "$mode" = "json" ] && printf '[]\n'
        return 0
    fi
    local now_s
    now_s=$(date '+%s' 2>/dev/null | tr -dc '0-9')
    [ -z "$now_s" ] && now_s=0
    awk -v mode="$mode" -v now="$now_s" -v dism_file="$DISMISSED_ADVISORIES" -v cli_id_file="$cli_id_file" '
        function jesc(s) {
            gsub(/\\/, "\\\\", s)
            gsub(/"/, "\\\"", s)
            gsub(/\r/, " ", s)
            gsub(/\n/, " ", s)
            gsub(/\t/, " ", s)
            gsub(/[\001-\037]/, "", s)
            return s
        }
        function trim(s) {
            sub(/^[ \t\r\n]+/, "", s)
            sub(/[ \t\r\n]+$/, "", s)
            return s
        }
        function unesc_json(s,   i, n, ch, nx, out) {
            out = ""
            n = length(s)
            for (i = 1; i <= n; i++) {
                ch = substr(s, i, 1)
                if (ch == "\\" && i < n) {
                    i++
                    nx = substr(s, i, 1)
                    if (nx == "n" || nx == "r" || nx == "t") out = out " "
                    else if (nx == "\"" || nx == "\\" || nx == "/") out = out nx
                    else out = out nx
                } else {
                    out = out ch
                }
            }
            return out
        }
        function civil_to_epoch(y, m, d, hh, mi, ss,   yr, era, yoe, mp, doy, doe, days) {
            yr = y + 0; m = m + 0; d = d + 0
            if (m <= 2) yr -= 1
            era = int(yr >= 0 ? yr / 400 : (yr - 399) / 400)
            yoe = yr - era * 400
            mp = (m > 2 ? m - 3 : m + 9)
            doy = int((153 * mp + 2) / 5) + d - 1
            doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
            days = era * 146097 + doe - 719468
            return days * 86400 + (hh + 0) * 3600 + (mi + 0) * 60 + (ss + 0)
        }
        function parse_expiry(raw,   s, y, m, d, hh, mi, ss) {
            s = trim(raw)
            if (s == "" || s == "null") return 0
            if (s ~ /^[0-9]+$/) return s + 0
            if (match(s, /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/)) {
                y = substr(s, 1, 4) + 0
                m = substr(s, 6, 2) + 0
                d = substr(s, 9, 2) + 0
                hh = 23; mi = 59; ss = 59
                if (length(s) >= 16 && substr(s, 14, 1) == ":") {
                    hh = substr(s, 12, 2) + 0
                    mi = substr(s, 15, 2) + 0
                    ss = (length(s) >= 19 && substr(s, 17, 1) == ":") ? (substr(s, 18, 2) + 0) : 0
                }
                if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
                    return civil_to_epoch(y, m, d, hh, mi, ss)
                }
            }
            return 0
        }
        function skip_ws(s, p, n,   c) {
            while (p <= n) {
                c = substr(s, p, 1)
                if (c == " " || c == "\t" || c == "\r" || c == "\n") p++
                else break
            }
            return p
        }
        function read_jstr(s, p, n,   q, ch) {
            q = p + 1
            while (q <= n) {
                ch = substr(s, q, 1)
                if (ch == "\\") { q += 2; continue }
                if (ch == "\"") {
                    _str_val = unesc_json(substr(s, p + 1, q - p - 1))
                    return q + 1
                }
                q++
            }
            _str_val = ""
            return n + 1
        }
        function skip_val(s, p, n,   ch, depth) {
            ch = substr(s, p, 1)
            if (ch == "\"") return read_jstr(s, p, n)
            if (ch == "{" || ch == "[") {
                depth = 1; p++
                while (p <= n && depth > 0) {
                    ch = substr(s, p, 1)
                    if (ch == "\"") { p = read_jstr(s, p, n); continue }
                    if (ch == "{" || ch == "[") depth++
                    else if (ch == "}" || ch == "]") depth--
                    p++
                }
                return p
            }
            while (p <= n) {
                ch = substr(s, p, 1)
                if (ch == "," || ch == "}" || ch == "]" || ch == " " || ch == "\t" || ch == "\r" || ch == "\n") break
                p++
            }
            return p
        }
        BEGIN {
            if (dism_file != "") {
                while ((getline dl < dism_file) > 0) {
                    dl = trim(dl)
                    if (dl != "") dismissed[dl] = 1
                }
                close(dism_file)
            }
            buf = ""
        }
        { buf = buf $0 "\n" }
        END {
            n = length(buf)
            if (n > 65536) { if (mode == "json") print "[]"; exit }
            kpos = index(buf, "\"advisories\"")
            if (kpos == 0) { if (mode == "json") print "[]"; exit }
            p = skip_ws(buf, kpos + 12, n)
            if (substr(buf, p, 1) != ":") { if (mode == "json") print "[]"; exit }
            p = skip_ws(buf, p + 1, n)
            if (substr(buf, p, 1) != "[") { if (mode == "json") print "[]"; exit }
            p = skip_ws(buf, p + 1, n)
            out_cnt = 0
            if (mode == "json") printf "["
            while (p <= n) {
                p = skip_ws(buf, p, n)
                ch = substr(buf, p, 1)
                if (ch == "]") break
                if (ch == ",") { p++; continue }
                if (ch != "{") { np = skip_val(buf, p, n); if (np <= p) np = p + 1; p = np; continue }
                p++
                id = ""; sev = "info"; title = ""; msg = ""; url = ""; exp_raw = ""; act = 1
                while (p <= n) {
                    p = skip_ws(buf, p, n)
                    ch = substr(buf, p, 1)
                    if (ch == "}") { p++; break }
                    if (ch == ",") { p++; continue }
                    if (ch != "\"") { np = skip_val(buf, p, n); if (np <= p) np = p + 1; p = np; continue }
                    p = read_jstr(buf, p, n)
                    key = _str_val
                    p = skip_ws(buf, p, n)
                    if (substr(buf, p, 1) != ":") { p++; continue }
                    p = skip_ws(buf, p + 1, n)
                    vch = substr(buf, p, 1)
                    val_str = ""; is_bool_false = 0
                    if (vch == "\"") {
                        p = read_jstr(buf, p, n)
                        val_str = _str_val
                    } else if (vch == "{" || vch == "[") {
                        np = skip_val(buf, p, n); if (np <= p) np = p + 1; p = np
                    } else {
                        vstart = p
                        np = skip_val(buf, p, n); if (np <= p) np = p + 1; p = np
                        val_str = trim(substr(buf, vstart, p - vstart))
                        if (val_str == "false" || val_str == "0") is_bool_false = 1
                    }
                    if (key == "id") id = trim(val_str)
                    else if (key == "severity") sev = tolower(trim(val_str))
                    else if (key == "title") title = trim(val_str)
                    else if (key == "message") msg = trim(val_str)
                    else if (key == "url") url = trim(val_str)
                    else if (key == "expires_at") exp_raw = trim(val_str)
                    else if (key == "active") {
                        if (is_bool_false || tolower(val_str) == "false" || val_str == "0") act = 0
                    }
                }
                if (id == "" || id !~ /^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$/) continue
                if (dismissed[id]) continue
                if (!act) continue
                exp_ep = parse_expiry(exp_raw)
                if (exp_ep > 0 && now > 0 && now >= exp_ep) continue
                if (sev != "info" && sev != "low" && sev != "medium" && sev != "high" && sev != "critical") sev = "info"
                if (url != "" && url !~ /^https:\/\//) url = ""
                if (mode == "json") {
                    if (out_cnt > 0) printf ","
                    printf "{\"id\":\"%s\",\"severity\":\"%s\",\"title\":\"%s\",\"message\":\"%s\",\"url\":\"%s\",\"active\":true,\"expires_at\":\"%s\"}", jesc(id), jesc(sev), jesc(title), jesc(msg), jesc(url), jesc(exp_raw)
                    out_cnt++
                } else if (mode == "cli") {
                    if (sev == "medium" || sev == "high" || sev == "critical") {
                        if (cli_id_file != "") {
                            print id > cli_id_file
                            close(cli_id_file)
                        }
                        if (sev == "critical") badge = "🚨 ADVISORY [CRITICAL]"
                        else if (sev == "high") badge = "🚨 ADVISORY [HIGH]"
                        else badge = "⚠️ ADVISORY [MEDIUM]"
                        print " " badge
                        if (title != "") {
                            t_clean = title
                            gsub(/[\r\n\t]+/, " ", t_clean)
                            gsub(/[\001-\037]/, "", t_clean)
                            if (length(t_clean) > 39) t_clean = substr(t_clean, 1, 36) "..."
                            print " " t_clean
                        }
                        exit 0
                    }
                }
            }
            if (mode == "json") print "]"
        }
    ' "$ADVISORIES_CACHE" 2>/dev/null
}

fetch_remote_advisories() {
    local quiet=0 json_out=0
    for arg in "$@"; do
        case "$arg" in
            --quiet|-q) quiet=1 ;;
            --json|-j)  json_out=1 ;;
        esac
    done
    load_config 2>/dev/null
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || ! is_advisories_enabled; then
        rm -f "$ADVISORIES_CACHE" 2>/dev/null || true
        if [ $json_out -eq 1 ]; then
            printf '{"status":"ok","skipped":true,"advisories":[]}\n'
        elif [ $quiet -eq 0 ]; then
            echo "ℹ️ Advisories fetch skipped (disabled or Discreet Mode)."
        fi
        return 0
    fi

    local src="${WGOPILOT_ADVISORIES_URL:-$ADVISORIES_URL}"
    local tmp_a="${ADVISORIES_CACHE}.tmp.$$"
    rm -f "$tmp_a" 2>/dev/null || true

    case "$src" in
        file://*)
            local fpath="${src#file://}"
            [ -f "$fpath" ] && cp "$fpath" "$tmp_a" 2>/dev/null
            ;;
        /*|./*|../*)
            [ -f "$src" ] && cp "$src" "$tmp_a" 2>/dev/null
            ;;
        http://*|https://*)
            if command -v curl >/dev/null 2>&1; then
                curl -fsSL --max-filesize 65536 --proto-redir =https --max-time 6 -o "$tmp_a" "$src" 2>/dev/null
                if [ ! -s "$tmp_a" ] && command -v resolve_via_doh >/dev/null 2>&1; then
                    local host_part doh_ip
                    host_part=$(printf '%s' "$src" | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
                    doh_ip=$(resolve_via_doh "$host_part" 2>/dev/null)
                    if [ -n "$doh_ip" ]; then
                        curl -fsSL --max-filesize 65536 --proto-redir =https --resolve "${host_part}:443:${doh_ip}" --max-time 6 -o "$tmp_a" "$src" 2>/dev/null
                    fi
                fi
            fi
            if [ ! -s "$tmp_a" ] && command -v uclient-fetch >/dev/null 2>&1; then
                uclient-fetch -q -T 6 -O "$tmp_a" "$src" 2>/dev/null
            fi
            ;;
    esac

    local ok=0
    if [ -s "$tmp_a" ]; then
        local sz first_ch last_ch
        sz=$(wc -c < "$tmp_a" 2>/dev/null | tr -dc '0-9')
        first_ch=$(tr -d ' \t\r\n' < "$tmp_a" 2>/dev/null | cut -c1)
        last_ch=$(tr -d ' \t\r\n' < "$tmp_a" 2>/dev/null | awk '{print substr($0, length($0), 1)}')
        if [ -n "$sz" ] && [ "$sz" -le 65536 ] 2>/dev/null && [ "$first_ch" = "{" ] && [ "$last_ch" = "}" ] && grep -q '"advisories"' "$tmp_a" 2>/dev/null; then
            chmod 644 "$tmp_a" 2>/dev/null
            mv -f "$tmp_a" "$ADVISORIES_CACHE" 2>/dev/null && ok=1
        fi
    fi
    rm -f "$tmp_a" 2>/dev/null || true

    if [ $json_out -eq 1 ]; then
        local arr
        arr=$(_advisories_awk_parse json)
        [ -z "$arr" ] && arr="[]"
        printf '{"status":"ok","fetched":%s,"advisories":%s}\n' "$([ $ok -eq 1 ] && echo true || echo false)" "$arr"
        return 0
    fi
    if [ $quiet -eq 0 ]; then
        if [ $ok -eq 1 ]; then
            echo "✓ Static advisories refreshed."
        else
            echo "ℹ️ No new advisories fetched (endpoint unreachable or invalid)."
        fi
    fi
    return 0
}

do_refresh_catalogs() {
    local quiet=0 json_out=0
    for arg in "$@"; do
        case "$arg" in
            --quiet|-q) quiet=1 ;;
            --json|-j)  json_out=1 ;;
        esac
    done
    load_config 2>/dev/null
    if [ "$(get_config_value "DISCREET_MODE" "0")" != "1" ] && [ -f "${HELPERS_DIR}/referral_menu.sh" ]; then
        sh "${HELPERS_DIR}/referral_menu.sh" --sync-catalogs >/dev/null 2>&1 || true
    fi
    if [ $json_out -eq 1 ]; then
        fetch_remote_advisories --json
    elif [ $quiet -eq 1 ]; then
        fetch_remote_advisories --quiet
    else
        fetch_remote_advisories
    fi
}

diagnose_update_failure() {
    local err_text="$1"
    local hint="$2"
    DIAG_CAUSE="corrupt_download"
    DIAG_RECOMMENDATION="Clear temporary staging files in /tmp, flush DNS cache, and retry the update."
    DIAG_FIX_DESC="Clear corrupted /tmp staging cache, flush DNS resolvers, verify GitHub reachability, and retry install."

    local lc_err=$(printf '%s %s' "$err_text" "$hint" | tr 'A-Z' 'a-z')
    local cur_year=$(date '+%Y' 2>/dev/null | tr -dc '0-9')
    local tmp_free=$(df -k /tmp 2>/dev/null | awk 'NR==2 {print $4}' | tr -dc '0-9')

    if [ -n "$cur_year" ] && [ "$cur_year" -lt 2025 ] 2>/dev/null; then
        DIAG_CAUSE="clock_or_ssl"
    elif [ -n "$tmp_free" ] && [ "$tmp_free" -lt 2048 ] 2>/dev/null; then
        DIAG_CAUSE="low_storage"
    else
        case "$lc_err" in
            *network*|*download*|*dns*|*resolve*|*timeout*|*interrupted*|*unreachable*|*"connection refused"*)
                DIAG_CAUSE="dns_or_vpn_stall"
                ;;
            *clock*|*ssl*|*tls*|*cert*|*wrong*time*|*time*skew*)
                DIAG_CAUSE="clock_or_ssl"
                ;;
            *disk*|*storage*|*space*|*overlay*|*post-install*|*write*)
                DIAG_CAUSE="low_storage"
                ;;
            *lock*|*permission*|*busy*)
                DIAG_CAUSE="permissions_or_lock"
                ;;
            *)
                DIAG_CAUSE="corrupt_download"
                ;;
        esac
    fi

    case "$DIAG_CAUSE" in
        dns_or_vpn_stall)
            DIAG_RECOMMENDATION="Your VPN tunnel or DNS resolver interrupted the GitHub download. Flush the DNS resolver cache (or verify internet reachability), then retry."
            DIAG_FIX_DESC="Flush DNS resolver cache, clear corrupted /tmp staging files, verify GitHub reachability, and retry install."
            ;;
        clock_or_ssl)
            DIAG_RECOMMENDATION="Router system clock is out of sync, causing HTTPS certificate verification to fail. Sync router time via NTP (ntpd -q -p pool.ntp.org), then retry."
            DIAG_FIX_DESC="Sync router system clock with pool.ntp.org via NTP, clear staging cache, and retry install."
            ;;
        low_storage)
            DIAG_RECOMMENDATION="Insufficient free space in /tmp or /overlay flash. Remove stale temporary archives and prune old logs, then retry."
            DIAG_FIX_DESC="Clean up stale /tmp archives, prune old diagnostic logs, verify free space, and retry install."
            ;;
        permissions_or_lock)
            DIAG_RECOMMENDATION="A stale lockfile or file permission blocked the installer. Remove stale /tmp/wgopilot.lock and repair /usr/share/wgopilot permissions, then retry."
            DIAG_FIX_DESC="Clear stale lockfiles, repair /usr/share/wgopilot executable permissions, and retry install."
            ;;
        *)
            DIAG_RECOMMENDATION="Clear stale /tmp/wgopilot_update_* staging files, flush DNS cache to avoid cached corrupt responses, and re-download the release archive."
            DIAG_FIX_DESC="Clear corrupted /tmp staging cache, flush DNS & verify GitHub reachability, and retry install."
            ;;
    esac
}

read_update_cache() {
    CACHED_CURRENT_VERSION=$(get_current_version)
    CACHED_LATEST_VERSION="$CACHED_CURRENT_VERSION"
    CACHED_UPDATE_AVAILABLE="0"
    CACHED_LAST_CHECKED="Never"
    CACHED_LAST_CHECKED_TS="0"
    CACHED_SIMULATED="0"
    CACHED_CHANNEL="stable"
    CACHED_LAST_UPDATE_STATUS=""
    CACHED_LAST_UPDATE_ERROR=""
    CACHED_LAST_UPDATE_CAUSE=""
    CACHED_LAST_UPDATE_RECOMMENDATION=""
    CACHED_LAST_UPDATE_FIX_DESC=""
    CACHED_ROLLED_BACK="0"

    if [ -f "$UPDATE_STATUS_CACHE" ]; then
        local _line _k _v _cr
        _cr=$(printf '\r')
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                ''|\#*) continue ;;
                *=*)
                    _k="${_line%%=*}"
                    _v="${_line#*=}"
                    _v="${_v%"$_cr"}"
                    case "$_k" in
                        LATEST_VERSION)             [ -n "$_v" ] && CACHED_LATEST_VERSION="$_v" ;;
                        UPDATE_AVAILABLE)           [ -n "$_v" ] && CACHED_UPDATE_AVAILABLE="$_v" ;;
                        LAST_CHECKED)               [ -n "$_v" ] && CACHED_LAST_CHECKED="$_v" ;;
                        LAST_CHECKED_TS)            [ -n "$_v" ] && CACHED_LAST_CHECKED_TS="$_v" ;;
                        SIMULATED)                  [ -n "$_v" ] && CACHED_SIMULATED="$_v" ;;
                        CHANNEL)                    [ -n "$_v" ] && CACHED_CHANNEL="$_v" ;;
                        LAST_UPDATE_STATUS)         CACHED_LAST_UPDATE_STATUS="$_v" ;;
                        LAST_UPDATE_ERROR)          CACHED_LAST_UPDATE_ERROR="$_v" ;;
                        LAST_UPDATE_CAUSE)          CACHED_LAST_UPDATE_CAUSE="$_v" ;;
                        LAST_UPDATE_RECOMMENDATION) CACHED_LAST_UPDATE_RECOMMENDATION="$_v" ;;
                        LAST_UPDATE_FIX_DESC)       CACHED_LAST_UPDATE_FIX_DESC="$_v" ;;
                        ROLLED_BACK)                [ -n "$_v" ] && CACHED_ROLLED_BACK="$_v" ;;
                    esac
                    ;;
            esac
        done < "$UPDATE_STATUS_CACHE"
    fi

    if [ "$CACHED_ROLLED_BACK" = "1" ] && [ -z "$CACHED_LAST_UPDATE_RECOMMENDATION" ]; then
        diagnose_update_failure "$CACHED_LAST_UPDATE_ERROR" "$CACHED_LAST_UPDATE_CAUSE"
        CACHED_LAST_UPDATE_CAUSE="$DIAG_CAUSE"
        CACHED_LAST_UPDATE_RECOMMENDATION="$DIAG_RECOMMENDATION"
        CACHED_LAST_UPDATE_FIX_DESC="$DIAG_FIX_DESC"
    fi

    # Re-evaluate update_available against actual current version
    if version_gt "$CACHED_LATEST_VERSION" "$CACHED_CURRENT_VERSION"; then
        CACHED_UPDATE_AVAILABLE="1"
    else
        CACHED_UPDATE_AVAILABLE="0"
        CACHED_LATEST_VERSION="$CACHED_CURRENT_VERSION"
    fi
}

write_update_cache() {
    local cur_v="$1"
    local lat_v="$2"
    local avail="$3"
    local sim="${4:-0}"
    local last_stat="${5-$CACHED_LAST_UPDATE_STATUS}"
    local last_err="${6-$CACHED_LAST_UPDATE_ERROR}"
    local rb="${7-${CACHED_ROLLED_BACK:-0}}"
    local last_cause="${8-$CACHED_LAST_UPDATE_CAUSE}"
    local last_rec="${9-$CACHED_LAST_UPDATE_RECOMMENDATION}"
    local last_fix="${10-$CACHED_LAST_UPDATE_FIX_DESC}"
    [ -z "$rb" ] && rb="0"
    if [ "$rb" = "0" ] && [ "$last_stat" = "ok" ]; then
        last_err=""
        last_cause=""
        last_rec=""
        last_fix=""
    fi
    last_err=$(printf '%s' "$last_err" | tr '\r\n' '  ')
    last_rec=$(printf '%s' "$last_rec" | tr '\r\n' '  ')
    last_fix=$(printf '%s' "$last_fix" | tr '\r\n' '  ')
    local ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "Unknown")
    local epoch=$(date '+%s' 2>/dev/null || echo "0")
    local tmp_f="${UPDATE_STATUS_CACHE}.tmp.$$"
    cat <<EOF > "$tmp_f" 2>/dev/null
CURRENT_VERSION=${cur_v}
LATEST_VERSION=${lat_v}
UPDATE_AVAILABLE=${avail}
LAST_CHECKED=${ts}
LAST_CHECKED_TS=${epoch}
SIMULATED=${sim}
CHANNEL=stable
LAST_UPDATE_STATUS=${last_stat}
LAST_UPDATE_ERROR=${last_err}
LAST_UPDATE_CAUSE=${last_cause}
LAST_UPDATE_RECOMMENDATION=${last_rec}
LAST_UPDATE_FIX_DESC=${last_fix}
ROLLED_BACK=${rb}
EOF
    mv -f "$tmp_f" "$UPDATE_STATUS_CACHE" 2>/dev/null
}

record_update_failure() {
    local reason="$1"
    local rolled_back="${2:-1}"
    local target_ver="$3"
    local cause_hint="$4"
    local sim_override="$5"
    read_update_cache
    local cur_v=$(get_current_version)
    local lat_v="${target_ver:-${CACHED_LATEST_VERSION:-$cur_v}}"
    local avail="${CACHED_UPDATE_AVAILABLE:-0}"
    version_gt "$lat_v" "$cur_v" && avail="1"
    local sim_flag="${sim_override:-${CACHED_SIMULATED:-0}}"
    local st="rolled_back"
    [ "$rolled_back" = "0" ] && st="failed"

    diagnose_update_failure "$reason" "$cause_hint"

    CACHED_LAST_UPDATE_STATUS="$st"
    CACHED_LAST_UPDATE_ERROR="$reason"
    CACHED_LAST_UPDATE_CAUSE="$DIAG_CAUSE"
    CACHED_LAST_UPDATE_RECOMMENDATION="$DIAG_RECOMMENDATION"
    CACHED_LAST_UPDATE_FIX_DESC="$DIAG_FIX_DESC"
    CACHED_ROLLED_BACK="$rolled_back"
    write_update_cache "$cur_v" "$lat_v" "$avail" "$sim_flag" "$st" "$reason" "$rolled_back" "$DIAG_CAUSE" "$DIAG_RECOMMENDATION" "$DIAG_FIX_DESC"
    if command -v logger >/dev/null 2>&1; then
        logger -t wgopilot "UPDATE FAILED (Rolled Back to v${cur_v} | Cause: ${DIAG_CAUSE}): ${reason}" 2>/dev/null
    fi
    if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
        sh "${HELPERS_DIR}/notification_manager.sh" --send "UPDATE_FAILED" "WGOPilot Update Failed (Rolled Back to v${cur_v})" "${reason} Recommended Fix: ${DIAG_RECOMMENDATION}" >/dev/null 2>&1 &
    fi
}

print_manual_retry_guidance() {
    local rec="${1:-$CACHED_LAST_UPDATE_RECOMMENDATION}"
    echo ""
    hd
    echo " ℹ️  HOW TO FIX & RETRY LATER:"
    if [ -n "$rec" ]; then
        echo "  1. Recommended Action:"
        printf '%s\n' "     ${rec}" | fold -s -w 42
    fi
    echo "  2. When ready to initiate a retry:"
    echo "     • CLI : wgopilot update [--fix]"
    echo "     • Menu: Press 'U' or 'F' in Cockpit"
    echo "     • Web : Click '⬆️ Retry Install'"
    hd
}

offer_cli_autofix_or_manual_guidance() {
    read_update_cache
    echo ""
    hd
    echo " 🔍 ROOT CAUSE & RECOMMENDED REMEDIATION"
    hd
    [ -n "$CACHED_LAST_UPDATE_CAUSE" ] && printf '%s\n' " Cause : ${CACHED_LAST_UPDATE_CAUSE}" | fold -s -w 42
    [ -n "$CACHED_LAST_UPDATE_RECOMMENDATION" ] && printf '%s\n' " Fix   : ${CACHED_LAST_UPDATE_RECOMMENDATION}" | fold -s -w 42
    [ -n "$CACHED_LAST_UPDATE_FIX_DESC" ] && printf '%s\n' " Action: ${CACHED_LAST_UPDATE_FIX_DESC}" | fold -s -w 42
    hd
    if [ "${WGOPILOT_NO_PROMPT:-0}" = "1" ] || [ ! -t 0 ]; then
        print_manual_retry_guidance "$CACHED_LAST_UPDATE_RECOMMENDATION"
        return 1
    fi
    printf "Auto-fix and retry install now? [Y/n]: "
    local ans=""
    if ! read_choice ans; then
        print_manual_retry_guidance "$CACHED_LAST_UPDATE_RECOMMENDATION"
        return 1
    fi
    ans=$(echo "$ans" | tr -d '\r\n ')
    case "$ans" in
        ""|[yY]|[yY][eE][sS])
            do_fix_and_retry
            return $?
            ;;
        *)
            print_manual_retry_guidance "$CACHED_LAST_UPDATE_RECOMMENDATION"
            return 1
            ;;
    esac
}

output_status_json() {
    read_update_cache
    local au_bool="false"
    is_auto_update_enabled && au_bool="true"
    local adv_en_bool="true"
    is_advisories_enabled || adv_en_bool="false"
    local ua_bool="false"
    [ "$CACHED_UPDATE_AVAILABLE" = "1" ] && ua_bool="true"
    local sim_bool="false"
    [ "$CACHED_SIMULATED" = "1" ] && sim_bool="true"
    local rb_bool="false"
    [ "$CACHED_ROLLED_BACK" = "1" ] && rb_bool="true"

    printf '{"status":"ok","current_version":"%s","latest_version":"%s","update_available":%s,"auto_update":%s,"advisories_enabled":%s,"last_checked":"%s","channel":"%s","simulated":%s,"rolled_back":%s,"last_update_status":"%s","last_update_error":"%s","last_update_cause":"%s","last_update_recommendation":"%s","last_update_fix_desc":"%s","manual_retry_hint":"%s"}\n' \
        "$(jesc "$CACHED_CURRENT_VERSION")" \
        "$(jesc "$CACHED_LATEST_VERSION")" \
        "$ua_bool" \
        "$au_bool" \
        "$adv_en_bool" \
        "$(jesc "$CACHED_LAST_CHECKED")" \
        "$(jesc "$CACHED_CHANNEL")" \
        "$sim_bool" \
        "$rb_bool" \
        "$(jesc "$CACHED_LAST_UPDATE_STATUS")" \
        "$(jesc "$CACHED_LAST_UPDATE_ERROR")" \
        "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" \
        "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" \
        "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" \
        "$(jesc "$MANUAL_RETRY_HINT")"
}

fetch_remote_version() {
    local src="${WGOPILOT_UPDATE_URL:-$DEFAULT_UPDATE_URL}"
    local raw=""

    case "$src" in
        file://*)
            local fpath="${src#file://}"
            [ -f "$fpath" ] && raw=$(cat "$fpath" 2>/dev/null)
            ;;
        /*|./*|../*)
            [ -f "$src" ] && raw=$(cat "$src" 2>/dev/null)
            ;;
        http://*|https://*)
            if command -v curl >/dev/null 2>&1; then
                raw=$(curl -fsSL --max-time 4 "$src" 2>/dev/null)
                if [ -z "$raw" ] && command -v resolve_via_doh >/dev/null 2>&1; then
                    local host_part doh_ip
                    host_part=$(printf '%s' "$src" | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
                    doh_ip=$(resolve_via_doh "$host_part" 2>/dev/null)
                    if [ -n "$doh_ip" ]; then
                        raw=$(curl -fsSL --resolve "${host_part}:443:${doh_ip}" --max-time 6 "$src" 2>/dev/null)
                    fi
                fi
            fi
            if [ -z "$raw" ] && command -v uclient-fetch >/dev/null 2>&1; then
                raw=$(uclient-fetch -q -T 4 -O - "$src" 2>/dev/null)
            fi
            ;;
        *)
            if [ -f "$src" ]; then
                raw=$(cat "$src" 2>/dev/null)
            fi
            ;;
    esac

    raw=$(printf '%s' "$raw" | head -n1 | tr -d '\r\n ' | sed 's/^v//')
    if echo "$raw" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'; then
        echo "$raw"
        return 0
    fi
    return 1
}

do_check() {
    local quiet=0
    local json_out=0
    for arg in "$@"; do
        case "$arg" in
            --quiet|-q) quiet=1 ;;
            --json|-j)  json_out=1 ;;
        esac
    done

    read_update_cache
    local cur_v=$(get_current_version)
    local rem_v=""
    rem_v=$(fetch_remote_version)

    if [ -z "$rem_v" ]; then
        if [ "$CACHED_SIMULATED" = "1" ] && [ -z "$WGOPILOT_UPDATE_URL" ]; then
            rem_v="$CACHED_LATEST_VERSION"
        else
            rem_v="$cur_v"
        fi
    fi

    local avail="0"
    if version_gt "$rem_v" "$cur_v"; then
        avail="1"
    else
        rem_v="$cur_v"
    fi

    local sim_flag="0"
    [ "$CACHED_SIMULATED" = "1" ] && [ -z "$WGOPILOT_UPDATE_URL" ] && [ "$avail" = "1" ] && sim_flag="1"
    write_update_cache "$cur_v" "$rem_v" "$avail" "$sim_flag"
    fetch_remote_advisories --quiet >/dev/null 2>&1 || true

    if [ $json_out -eq 1 ]; then
        output_status_json
        return 0
    fi
    [ $quiet -eq 1 ] && return 0

    hr
    echo "     🔍  WGOPILOT UPDATE CHECK 🔍         "
    hr
    echo " Current Version : v${cur_v}"
    echo " Latest Version  : v${rem_v}"
    if [ "$avail" = "1" ]; then
        echo " Status          : ⬆️ Update Available!"
        hd
        echo " Run 'wgopilot update' to install v${rem_v}."
    else
        echo " Status          : 🟢 Up to date"
    fi
    hr
    return 0
}

do_simulate() {
    local target_ver="$1"
    local json_out=0
    [ "$2" = "--json" ] && json_out=1
    local cur_v=$(get_current_version)

    case "$target_ver" in
        ''|clear|off|reset|0)
            write_update_cache "$cur_v" "$cur_v" "0" "0" "ok" "" "0" "" "" ""
            if [ $json_out -eq 1 ]; then
                output_status_json
            else
                echo "✓ Cleared simulated update state (v${cur_v})."
            fi
            return 0
            ;;
    esac

    target_ver=$(echo "$target_ver" | tr -d '\r\n ' | sed 's/^v//')
    if ! echo "$target_ver" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'; then
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","message":"Invalid semantic version: %s"}\n' "$(jesc "$target_ver")"
        else
            echo "❌ Invalid version (use e.g. 1.1.0)."
        fi
        return 1
    fi

    local avail="0"
    version_gt "$target_ver" "$cur_v" && avail="1"
    write_update_cache "$cur_v" "$target_ver" "$avail" "1" "ok" "" "0" "" "" ""

    if [ $json_out -eq 1 ]; then
        output_status_json
    else
        echo "✓ Simulated update v${target_ver} staged in cache."
    fi
    return 0
}

do_simulate_fail() {
    local raw_reason="$1"
    local json_out=0
    [ "$2" = "--json" ] && json_out=1
    read_update_cache
    local cur_v=$(get_current_version)
    local target_v="${CACHED_LATEST_VERSION:-1.1.0}"
    [ "$target_v" = "$cur_v" ] && target_v="1.1.0"
    local reason="$raw_reason"
    local cause_hint="$raw_reason"

    case "$raw_reason" in
        clear|off|reset|0)
            write_update_cache "$cur_v" "$cur_v" "0" "0" "ok" "" "0" "" "" ""
            if [ $json_out -eq 1 ]; then
                output_status_json
            else
                echo "✓ Cleared update failure/rollback state (v${cur_v})."
            fi
            return 0
            ;;
        corrupt|archive|"")
            cause_hint="corrupt_download"
            reason="Corrupted release archive detected during pre-flight verification — rolled back to v${cur_v}."
            ;;
        network|download|dns)
            cause_hint="dns_or_vpn_stall"
            reason="Release tarball download interrupted (DNS or VPN tunnel stall) — preserved active installation v${cur_v}."
            ;;
        clock|ssl|tls)
            cause_hint="clock_or_ssl"
            reason="HTTPS certificate validation failed due to out-of-sync router clock — preserved active installation v${cur_v}."
            ;;
        storage|disk|space)
            cause_hint="low_storage"
            reason="Insufficient free space in /tmp or /overlay during extraction — automatically rolled back to v${cur_v}."
            ;;
        syntax|verify)
            cause_hint="corrupt_download"
            reason="Pre-flight syntax validation failed — rolled back to snapshot v${cur_v}."
            ;;
    esac

    record_update_failure "$reason" "1" "$target_v" "$cause_hint" "1"
    if [ $json_out -eq 1 ]; then
        output_status_json
    else
        printf '%s\n' "⚠️ Rollback to v${cur_v}: ${reason}" | fold -s -w 42
        printf '%s\n' "   Fix: ${CACHED_LAST_UPDATE_RECOMMENDATION}" | fold -s -w 42
        echo "   Run: wgopilot update [--fix]"
    fi
    return 0
}

do_set_mode() {
    local mode="$1"
    local enable="0"
    case "$(echo "$mode" | tr 'A-Z' 'a-z' | tr -d '\r\n ')" in
        auto|1|on|true|yes|enabled) enable="1" ;;
        manual|0|off|false|no|disabled) enable="0" ;;
        *)
            printf '{"status":"error","message":"Invalid update mode. Use auto (1) or manual (0)."}\n'
            return 1
            ;;
    esac

    set_config_value "AUTO_UPDATE" "$enable"
    if [ "$enable" = "1" ]; then
        set_cron_job "$UPDATE_CRON_PATTERN" "$UPDATE_CRON_LINE"
        printf '{"status":"ok","auto_update":true,"value":"1","message":"Automatic Updates enabled (daily check & install at 04:15 AM)."}\n'
    else
        remove_cron_job "$UPDATE_CRON_PATTERN"
        printf '{"status":"ok","auto_update":false,"value":"0","message":"Manual Update mode active (notify & 1-click install)."}\n'
    fi
    return 0
}

do_fix_and_retry() {
    local json_out=0
    for arg in "$@"; do
        case "$arg" in
            --json|-j) json_out=1 ;;
        esac
    done

    read_update_cache
    local cause="${CACHED_LAST_UPDATE_CAUSE:-corrupt_download}"
    local actions_taken=""

    if [ $json_out -eq 0 ]; then
        hr
        echo " 🛠️  WGOPILOT AUTO-FIX & RETRY 🛠️ "
        hr
        echo "  • Diagnosed Cause: ${cause}"
    fi

    # 1. Clean stale update staging directories, rollback snapshots, and dead locks
    rm -rf /tmp/wgopilot_update_stage_* /tmp/wgopilot_rollback_*.tar.gz 2>/dev/null
    if [ -d "/tmp/wgopilot.lock.d" ]; then
        local _lk_keep=0
        if [ -f "/tmp/wgopilot.lock.d/pid" ]; then
            local lpid=$(tr -dc '0-9' < /tmp/wgopilot.lock.d/pid 2>/dev/null)
            if [ -n "$lpid" ] && [ -d "/proc/$lpid" ]; then
                _lk_keep=1
            fi
        elif [ -f "/tmp/wgopilot.lock.d/rpcd_prelock" ]; then
            local _p_now=$(date +%s 2>/dev/null)
            local _p_mt=""
            command -v wgp_file_mtime >/dev/null 2>&1 && _p_mt=$(wgp_file_mtime /tmp/wgopilot.lock.d/rpcd_prelock)
            if [ -n "$_p_now" ] && [ -n "$_p_mt" ] && [ $((_p_now - _p_mt)) -lt 15 ] 2>/dev/null; then
                _lk_keep=1
            fi
        else
            local _d_now=$(date +%s 2>/dev/null)
            local _d_mt=""
            command -v wgp_file_mtime >/dev/null 2>&1 && _d_mt=$(wgp_file_mtime /tmp/wgopilot.lock.d)
            if [ -n "$_d_now" ] && [ -n "$_d_mt" ] && [ $((_d_now - _d_mt)) -lt 5 ] 2>/dev/null; then
                _lk_keep=1
            fi
        fi
        [ "$_lk_keep" -eq 0 ] && rm -rf /tmp/wgopilot.lock.d 2>/dev/null
    fi
    if [ -f "/tmp/wgopilot.lock" ]; then
        local lpid=$(cat /tmp/wgopilot.lock 2>/dev/null | tr -dc '0-9')
        if [ -z "$lpid" ] || [ ! -d "/proc/$lpid" ]; then
            rm -f /tmp/wgopilot.lock 2>/dev/null
        fi
    fi
    actions_taken="Cleared stale /tmp staging cache"
    [ $json_out -eq 0 ] && echo "  ✓ Cleared stale /tmp staging cache & verified lock state"

    # 2. Free storage if low_storage or general hygiene
    if [ "$cause" = "low_storage" ] || [ -f "${HELPERS_DIR}/diagnostics.sh" ]; then
        rm -f /tmp/*.tar.gz /tmp/speedtest_*.tmp 2>/dev/null
        sh "${HELPERS_DIR}/diagnostics.sh" --prune-logs 7d >/dev/null 2>&1
        actions_taken="${actions_taken}, pruned temporary logs"
        [ $json_out -eq 0 ] && echo "  ✓ Freed /tmp & log storage space"
    fi

    # 3. Sync NTP clock if clock_or_ssl or year < 2025
    local yr=$(date '+%Y' 2>/dev/null | tr -dc '0-9')
    if [ "$cause" = "clock_or_ssl" ] || { [ -n "$yr" ] && [ "$yr" -lt 2025 ] 2>/dev/null; }; then
        if command -v ntpd >/dev/null 2>&1; then
            ntpd -q -p pool.ntp.org >/dev/null 2>&1 &
            sleep 1
        fi
        actions_taken="${actions_taken}, synced NTP clock"
        [ $json_out -eq 0 ] && echo "  ✓ Triggered NTP system clock synchronization"
    fi

    # 4. Flush DNS resolver cache & verify routing (never alter user's LAN domain bypass list)
    killall -HUP dnsmasq 2>/dev/null
    /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
    actions_taken="${actions_taken}, flushed DNS resolver cache"
    [ $json_out -eq 0 ] && echo "  ✓ Flushed DNS resolver cache"

    # 5. Repair executable permissions
    chmod +x "${INSTALL_DIR:-/usr/share/wgopilot}/wgopilot" "${INSTALL_DIR:-/usr/share/wgopilot}/helpers/"*.sh 2>/dev/null
    [ $json_out -eq 0 ] && echo "  ✓ Verified executable permissions on /usr/share/wgopilot"
    [ $json_out -eq 0 ] && echo "------------------------------------------"

    # 6. Retry the update installation
    if [ $json_out -eq 1 ]; then
        WGOPILOT_AUTO_FIXED_DESC="$actions_taken" do_apply --json
        return $?
    else
        WGOPILOT_NO_PROMPT=1 WGOPILOT_AUTO_FIXED_DESC="$actions_taken" do_apply
        return $?
    fi
}

do_apply() {
    local json_out=0
    for arg in "$@"; do
        case "$arg" in
            --json|-j) json_out=1 ;;
        esac
    done

    read_update_cache
    local cur_v=$(get_current_version)
    local target_v="${CACHED_LATEST_VERSION:-$cur_v}"
    local stage_dir="/tmp/wgopilot_update_stage_$$"
    local tarball_path="${WGOPILOT_UPDATE_TARBALL:-}"

    if [ "$CACHED_SIMULATED" = "1" ] && [ -z "$tarball_path" ]; then
        if [ $json_out -eq 0 ]; then
            hr
            echo "   ⬆️  INSTALLING WGOPILOT UPDATE... ⬆️    "
            hr
            echo "  • Preserving /etc/wgopilot.conf & Vault"
            echo "  • Updating WGOPilot core & Web Cockpit"
            echo "  • Reloading rpcd RPC service"
        fi
        chmod +x "${INSTALL_DIR}/wgopilot" "${INSTALL_DIR}/helpers/"*.sh 2>/dev/null
        if [ -d "${INSTALL_DIR}/web" ] && [ -d /www/wgopilot ]; then
            [ ! -L "${INSTALL_DIR}/web" ] && cp -r "${INSTALL_DIR}/web/"* /www/wgopilot/ 2>/dev/null
            rm -f /www/wgopilot/img/wgopilot-crest.png 2>/dev/null
            rm -rf /www/wgopilot/img/icons 2>/dev/null
            local _wgo_ver _jsf
            _wgo_ver=$(printf '%s' "$cur_v" | tr -cd '0-9A-Za-z._-')
            [ -z "$_wgo_ver" ] && _wgo_ver="1.0.0"
            if command -v stamp_web_assets >/dev/null 2>&1; then
                stamp_web_assets "/www/wgopilot" "$_wgo_ver"
            elif [ -f /www/wgopilot/index.html ]; then
                sed -i "s|css/cockpit\.css?v=[^\"']*|css/cockpit.css?v=${_wgo_ver}|g; s|js/app\.js?v=[^\"']*|js/app.js?v=${_wgo_ver}|g" /www/wgopilot/index.html 2>/dev/null || true
                if [ -d /www/wgopilot/js ]; then
                    for _jsf in /www/wgopilot/js/*.js; do
                        [ -f "$_jsf" ] || continue
                        [ "$(basename "$_jsf")" = "docs.js" ] && continue
                        sed -i -E "s|(from[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import\(['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"]\))|\1?v=${_wgo_ver}\3|g" "$_jsf" 2>/dev/null || true
                    done
                fi
            fi
            if type precompress_web_assets >/dev/null 2>&1; then
                precompress_web_assets
            elif [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1 && command -v gzip >/dev/null 2>&1; then
                for _wf in /www/wgopilot/css/*.css /www/wgopilot/js/*.js; do
                    [ -f "$_wf" ] && gzip -9 -k -f "$_wf" 2>/dev/null
                done
            else
                rm -f /www/wgopilot/index.html.gz /www/wgopilot/js/*.gz /www/wgopilot/css/*.gz 2>/dev/null
            fi
        fi
        [ -f "${INSTALL_DIR}/rpcd/ucode/wgopilot" ] && [ -d /usr/share/rpcd/ucode ] && cp "${INSTALL_DIR}/rpcd/ucode/wgopilot" /usr/share/rpcd/ucode/wgopilot 2>/dev/null
        if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ]; then
            if command -v apply_discreet_mode >/dev/null 2>&1; then
                apply_discreet_mode 1 >/dev/null 2>&1 || true
            elif [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
                sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
            elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                sh "${HELPERS_DIR}/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
            fi
        fi
        write_update_cache "$cur_v" "$cur_v" "0" "0" "ok" "" "0" "" "" ""
        ( [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1 ) &
        local ok_msg="WGOPilot updated successfully!"
        [ -n "$WGOPILOT_AUTO_FIXED_DESC" ] && ok_msg="Auto-Fix completed (${WGOPILOT_AUTO_FIXED_DESC}) and WGOPilot updated successfully!"
        if [ $json_out -eq 1 ]; then
            printf '{"status":"ok","version":"%s","previous_version":"%s","simulated":true,"auto_fixed":%s,"message":"%s"}\n' \
                "$(jesc "$target_v")" "$(jesc "$cur_v")" "$([ -n "$WGOPILOT_AUTO_FIXED_DESC" ] && echo true || echo false)" "$(jesc "$ok_msg")"
        else
            echo "✓ ${ok_msg}"
            hr
        fi
        return 0
    fi

    # Pre-flight RAM check: require at least 6144 KB free in /tmp
    local free_tmp_kb=$(df -k /tmp 2>/dev/null | awk 'NR>1 {print $4}' | head -n1)
    if [ -n "$free_tmp_kb" ] && [ "$free_tmp_kb" -lt 6144 ] 2>/dev/null; then
        command -v prune_wgopilot_logs >/dev/null 2>&1 && prune_wgopilot_logs "clear" >/dev/null 2>&1
        rm -rf /tmp/wgopilot_cache/* /tmp/wgopilot_rollback_*.tar.gz 2>/dev/null
        free_tmp_kb=$(df -k /tmp 2>/dev/null | awk 'NR>1 {print $4}' | head -n1)
    fi
    if [ -n "$free_tmp_kb" ] && [ "$free_tmp_kb" -lt 6144 ] 2>/dev/null; then
        local ram_err="Insufficient free space in /tmp (${free_tmp_kb} KB free, 6144 KB required). Free RAM or prune logs before updating."
        record_update_failure "$ram_err" "1" "$target_v" "low_storage"
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","rolled_back":false,"version":"%s","cause":"low_storage","recommendation":"Free up router RAM or delete stale files in /tmp","fix_desc":"Clean /tmp and retry","manual_retry_hint":"Reboot router or prune logs","message":"%s"}\n' \
                "$(jesc "$cur_v")" "$(jesc "$ram_err")"
        else
            echo "❌ ${ram_err}"
        fi
        return 1
    fi

    mkdir -p "$stage_dir" 2>/dev/null
    local archive_file="${stage_dir}/wgopilot_update.tar.gz"

    if [ -n "$tarball_path" ]; then
        [ -f "$tarball_path" ] && cp "$tarball_path" "$archive_file" 2>/dev/null
    else
        [ $json_out -eq 0 ] && echo "⏳ Downloading latest WGOPilot release..."
        local dl_url="${WGOPILOT_TARBALL_URL:-$DEFAULT_TARBALL_URL}"
        if command -v curl >/dev/null 2>&1; then
            curl -fsSL --max-time 20 -o "$archive_file" "$dl_url" 2>/dev/null
            if [ ! -s "$archive_file" ] && command -v resolve_via_doh >/dev/null 2>&1; then
                local dl_host dl_ip
                dl_host=$(printf '%s' "$dl_url" | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
                dl_ip=$(resolve_via_doh "$dl_host" 2>/dev/null)
                if [ -n "$dl_ip" ]; then
                    curl -fsSL --resolve "${dl_host}:443:${dl_ip}" --max-time 25 -o "$archive_file" "$dl_url" 2>/dev/null
                fi
            fi
        fi
        if [ ! -s "$archive_file" ] && command -v uclient-fetch >/dev/null 2>&1; then
            uclient-fetch -q -T 20 -O "$archive_file" "$dl_url" 2>/dev/null
        fi
        # Local-tree repack fallback is strictly opt-in for private dev testing (WGOPILOT_ALLOW_LOCAL_REPACK=1).
        if [ ! -s "$archive_file" ] && [ "${WGOPILOT_ALLOW_LOCAL_REPACK:-0}" = "1" ] && [ -z "$WGOPILOT_TARBALL_URL" ] && [ -n "$WGOPILOT_AUTO_FIXED_DESC" ] && [ -f "${INSTALL_DIR:-/usr/share/wgopilot}/wgopilot" ]; then
            tar -czf "$archive_file" -C "$(dirname "${INSTALL_DIR:-/usr/share/wgopilot}")" "$(basename "${INSTALL_DIR:-/usr/share/wgopilot}")" 2>/dev/null
        fi
    fi

    if [ ! -s "$archive_file" ] || ! tar -tzf "$archive_file" >/dev/null 2>&1; then
        rm -rf "$stage_dir" 2>/dev/null
        local dl_err="Failed to download or verify update archive — preserved active v${cur_v} installation."
        record_update_failure "$dl_err" "1" "$target_v" "dns_or_vpn_stall"
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","rolled_back":true,"version":"%s","cause":"%s","recommendation":"%s","fix_desc":"%s","manual_retry_hint":"%s","message":"%s"}\n' \
                "$(jesc "$cur_v")" "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" "$(jesc "$MANUAL_RETRY_HINT")" "$(jesc "$dl_err")"
        else
            echo "❌ ${dl_err}"
            offer_cli_autofix_or_manual_guidance
            return $?
        fi
        return 1
    fi

    tar -xzf "$archive_file" -C "$stage_dir" 2>/dev/null
    rm -f "$archive_file" 2>/dev/null
    local _common_hit=$(find "$stage_dir" -mindepth 2 -maxdepth 3 -type f -name "common.sh" 2>/dev/null | grep '/helpers/common\.sh$' | head -n1)
    local extracted_root=""
    [ -n "$_common_hit" ] && extracted_root=$(dirname "$(dirname "$_common_hit")")
    [ -n "$extracted_root" ] && rm -rf "${extracted_root}/tests" "${extracted_root}/qa" "${extracted_root}/.github" "${extracted_root}/docs" 2>/dev/null

    if [ -z "$extracted_root" ] || [ ! -f "${extracted_root}/helpers/common.sh" ] || [ ! -s "${extracted_root}/web/js/app.js" ] || [ ! -s "${extracted_root}/rpcd/ucode/wgopilot" ]; then
        rm -rf "$stage_dir" 2>/dev/null
        local struct_err="Update archive structure is invalid (missing common.sh, app.js, or rpcd ucode) — preserved active v${cur_v} installation."
        record_update_failure "$struct_err" "1" "$target_v" "corrupt_download"
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","rolled_back":true,"version":"%s","cause":"%s","recommendation":"%s","fix_desc":"%s","manual_retry_hint":"%s","message":"%s"}\n' \
                "$(jesc "$cur_v")" "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" "$(jesc "$MANUAL_RETRY_HINT")" "$(jesc "$struct_err")"
        else
            echo "❌ ${struct_err}"
            offer_cli_autofix_or_manual_guidance
            return $?
        fi
        return 1
    fi

    # Pre-flight syntax verification on staged files before touching live installation
    local syntax_err=""
    local _staged_bin="${extracted_root}/bin/wgopilot"
    [ -f "$_staged_bin" ] || _staged_bin="${extracted_root}/wgopilot"
    if [ ! -f "$_staged_bin" ] || ! sh -n "$_staged_bin" >/dev/null 2>&1; then
        syntax_err="Pre-flight syntax check failed on staged wgopilot binary."
    fi
    if [ -z "$syntax_err" ]; then
        for sh_f in "${extracted_root}/helpers/"*.sh "${extracted_root}/helpers/lib/"*.sh "${extracted_root}/helpers/providers/"*.sh "${extracted_root}/bin/"*.sh; do
            [ -f "$sh_f" ] || continue
            if ! sh -n "$sh_f" >/dev/null 2>&1; then
                syntax_err="Pre-flight syntax check failed on staged helper $(basename "$sh_f")."
                break
            fi
        done
    fi
    if [ -z "$syntax_err" ] && [ -f "${extracted_root}/rpcd/ucode/wgopilot" ] && command -v ucode >/dev/null 2>&1; then
        if ! ucode -c "${extracted_root}/rpcd/ucode/wgopilot" >/dev/null 2>&1; then
            syntax_err="Pre-flight ucode compilation check failed on staged rpcd backend."
        fi
    fi

    if [ -n "$syntax_err" ]; then
        rm -rf "$stage_dir" 2>/dev/null
        record_update_failure "${syntax_err} Rolled back to v${cur_v}." "1" "$target_v" "corrupt_download"
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","rolled_back":true,"version":"%s","cause":"%s","recommendation":"%s","fix_desc":"%s","manual_retry_hint":"%s","message":"%s Rolled back to v%s."}\n' \
                "$(jesc "$cur_v")" "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" "$(jesc "$MANUAL_RETRY_HINT")" "$(jesc "$syntax_err")" "$(jesc "$cur_v")"
        else
            echo "❌ ${syntax_err} Kept v${cur_v} intact."
            offer_cli_autofix_or_manual_guidance
            return $?
        fi
        return 1
    fi

    [ $json_out -eq 0 ] && echo "📦 Creating pre-update rollback snapshot & applying in-place update..."

    local _own_upd_lock=0
    local _um_own_lock=0
    if command -v acquire_wgopilot_lock >/dev/null 2>&1 && ! is_wgopilot_locked; then
        if acquire_wgopilot_lock "update" 25; then
            _own_upd_lock=1
            _um_own_lock=1
            trap 'if [ "$_own_upd_lock" = "1" ] || [ "$_um_own_lock" = "1" ]; then release_wgopilot_lock; fi; exit 130' INT TERM
            trap 'if [ "$_own_upd_lock" = "1" ] || [ "$_um_own_lock" = "1" ]; then release_wgopilot_lock; fi' EXIT
        fi
    fi

    local dest_dir="${INSTALL_DIR:-/usr/share/wgopilot}"
    mkdir -p "$dest_dir" 2>/dev/null

    local snap_file="/tmp/wgopilot_rollback_$$.tar.gz"
    local snap_targets=""
    [ -d "$dest_dir" ] && snap_targets="$snap_targets $dest_dir"
    [ -d /www/wgopilot ] && snap_targets="$snap_targets /www/wgopilot"
    [ -f /usr/share/rpcd/ucode/wgopilot ] && snap_targets="$snap_targets /usr/share/rpcd/ucode/wgopilot"
    [ -f /usr/share/rpcd/acl.d/luci-app-wgopilot.json ] && snap_targets="$snap_targets /usr/share/rpcd/acl.d/luci-app-wgopilot.json"
    [ -f /usr/share/luci/menu.d/luci-app-wgopilot.json ] && snap_targets="$snap_targets /usr/share/luci/menu.d/luci-app-wgopilot.json"
    [ -f /usr/share/ucode/luci/controller/admin/wgopilot.uc ] && snap_targets="$snap_targets /usr/share/ucode/luci/controller/admin/wgopilot.uc"
    [ -f /usr/lib/lua/luci/controller/wgopilot.lua ] && snap_targets="$snap_targets /usr/lib/lua/luci/controller/wgopilot.lua"
    [ -f /www/luci-static/resources/view/wgopilot.js ] && snap_targets="$snap_targets /www/luci-static/resources/view/wgopilot.js"
    [ -f /www/luci-static/resources/preload/wgopilot.js ] && snap_targets="$snap_targets /www/luci-static/resources/preload/wgopilot.js"
    [ -f /usr/libexec/rpcd/wgopilot ] && snap_targets="$snap_targets /usr/libexec/rpcd/wgopilot"
    [ -f /etc/hotplug.d/iface/99-wgopilot ] && snap_targets="$snap_targets /etc/hotplug.d/iface/99-wgopilot"
    [ -f /etc/hotplug.d/firewall/99-wgopilot ] && snap_targets="$snap_targets /etc/hotplug.d/firewall/99-wgopilot"
    [ -f /etc/profile.d/99-wgopilot-debug.sh ] && snap_targets="$snap_targets /etc/profile.d/99-wgopilot-debug.sh"
    [ -f /etc/uci-defaults/99-wgopilot-restore ] && snap_targets="$snap_targets /etc/uci-defaults/99-wgopilot-restore"
    [ -f /etc/init.d/wgopilot ] && snap_targets="$snap_targets /etc/init.d/wgopilot"
    if [ -n "$snap_targets" ]; then
        ( umask 077; tar -czf "$snap_file" $snap_targets >/dev/null 2>&1 )
        chmod 600 "$snap_file" 2>/dev/null
        if [ ! -s "$snap_file" ] || ! tar -tzf "$snap_file" >/dev/null 2>&1; then
            rm -f "$snap_file" 2>/dev/null
            rm -rf "$stage_dir" 2>/dev/null
            if [ "$_own_upd_lock" = "1" ] || [ "$_um_own_lock" = "1" ]; then
                release_wgopilot_lock
                _own_upd_lock=0
                _um_own_lock=0
                trap - EXIT INT TERM
            fi
            local snap_err="Failed to create verified pre-update rollback snapshot (insufficient /tmp RAM or tar error). Aborting update before touching flash."
            record_update_failure "$snap_err" "0" "$target_v" "low_storage"
            if [ $json_out -eq 1 ]; then
                printf '{"status":"error","rolled_back":false,"version":"%s","cause":"%s","recommendation":"%s","fix_desc":"%s","manual_retry_hint":"%s","message":"%s"}\n' \
                    "$(jesc "$cur_v")" "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" "$(jesc "$MANUAL_RETRY_HINT")" "$(jesc "$snap_err")"
            else
                echo "❌ ${snap_err}"
                offer_cli_autofix_or_manual_guidance
                return $?
            fi
            return 1
        fi
    fi

    # Preserve existing aliases.txt if present
    if [ -f "${dest_dir}/helpers/aliases.txt" ]; then
        cp "${dest_dir}/helpers/aliases.txt" "${stage_dir}/aliases.txt.bak" 2>/dev/null
    elif [ -f "${dest_dir}/aliases.txt" ]; then
        cp "${dest_dir}/aliases.txt" "${stage_dir}/aliases.txt.bak" 2>/dev/null
    fi

    _atomic_copy_tree() {
        local _src="$1" _dst="$2"
        if [ -f "$_src" ]; then
            local _d_dir="${_dst%/*}"
            [ -n "$_d_dir" ] && [ "$_d_dir" != "$_dst" ] && mkdir -p "$_d_dir" 2>/dev/null
            local _tmp="${_dst}.tmp.$$"
            if cp -p "$_src" "$_tmp" 2>/dev/null && mv -f "$_tmp" "$_dst" 2>/dev/null; then
                return 0
            fi
            rm -f "$_tmp" 2>/dev/null
            return 1
        elif [ -d "$_src" ]; then
            mkdir -p "$_dst" 2>/dev/null || return 1
            (
                cd "$_src" || exit 1
                find . -type d 2>/dev/null | while IFS= read -r _rel; do
                    [ "$_rel" = "." ] && continue
                    mkdir -p "${_dst}/${_rel#./}" 2>/dev/null || exit 1
                done || exit 1
                find . -type f 2>/dev/null | while IFS= read -r _rel; do
                    _f="${_rel#./}"
                    _tdst="${_dst}/${_f}"
                    _tmp="${_tdst}.tmp.$$"
                    if cp -p "${_src}/${_f}" "$_tmp" 2>/dev/null && mv -f "$_tmp" "$_tdst" 2>/dev/null; then
                        :
                    else
                        rm -f "$_tmp" 2>/dev/null
                        exit 1
                    fi
                done || exit 1
            ) || return 1
            return 0
        fi
        return 0
    }

    local copy_failed=0
    for item in VERSION helpers luci rpcd; do
        if [ -e "${extracted_root}/${item}" ]; then
            if ! _atomic_copy_tree "${extracted_root}/${item}" "${dest_dir}/${item}"; then
                copy_failed=1
                break
            fi
        fi
    done
    rm -f "${dest_dir}/USER_GUIDE.md" "${dest_dir}/ADMIN_GUIDE.md" "${dest_dir}/QUICK_REFERENCE.md" "${dest_dir}/ARCHITECTURE.md" 2>/dev/null
    rm -rf "${dest_dir}/docs" 2>/dev/null
    for b in wgopilot setup.sh uninstall.sh; do
        local _b_src=""
        if [ -f "${extracted_root}/bin/${b}" ]; then
            _b_src="${extracted_root}/bin/${b}"
        elif [ -f "${extracted_root}/${b}" ]; then
            _b_src="${extracted_root}/${b}"
        fi
        if [ -n "$_b_src" ]; then
            _atomic_copy_tree "$_b_src" "${dest_dir}/${b}" || copy_failed=1
        fi
    done
    mkdir -p "${dest_dir}/bin" 2>/dev/null
    for b in wgopilot setup.sh uninstall.sh; do
        ln -sf "${dest_dir}/${b}" "${dest_dir}/bin/${b}" 2>/dev/null
    done

    if [ -f "${stage_dir}/aliases.txt.bak" ]; then
        cp "${stage_dir}/aliases.txt.bak" "${dest_dir}/helpers/aliases.txt" 2>/dev/null
    elif [ ! -f "${dest_dir}/helpers/aliases.txt" ] && [ -f "${extracted_root}/helpers/aliases.txt" ]; then
        cp "${extracted_root}/helpers/aliases.txt" "${dest_dir}/helpers/aliases.txt" 2>/dev/null
    elif [ ! -f "${dest_dir}/helpers/aliases.txt" ] && [ -f "${extracted_root}/aliases.txt" ]; then
        cp "${extracted_root}/aliases.txt" "${dest_dir}/helpers/aliases.txt" 2>/dev/null
    fi

    chmod +x "${dest_dir}/wgopilot" "${dest_dir}/setup.sh" "${dest_dir}/install.sh" "${dest_dir}/uninstall.sh" \
             "${dest_dir}/bin/"* "${dest_dir}/helpers/"*.sh "${dest_dir}/helpers/lib/"*.sh "${dest_dir}/helpers/providers/"*.sh 2>/dev/null
    ln -sf "${dest_dir}/wgopilot" /usr/bin/wgopilot 2>/dev/null

    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/helpers/hotplug_wgopilot.sh" ] && [ -d /etc/hotplug.d/iface ]; then
        local hp_tmp="/etc/hotplug.d/iface/.99-wgopilot.tmp.$$"
        cp "${dest_dir}/helpers/hotplug_wgopilot.sh" "$hp_tmp" 2>/dev/null
        if [ -f "$hp_tmp" ]; then
            if [ ! -f /etc/hotplug.d/iface/99-wgopilot ] || ! cmp -s "$hp_tmp" /etc/hotplug.d/iface/99-wgopilot 2>/dev/null; then
                chmod +x "$hp_tmp" 2>/dev/null
                mv -f "$hp_tmp" /etc/hotplug.d/iface/99-wgopilot 2>/dev/null || rm -f "$hp_tmp" 2>/dev/null
            else
                rm -f "$hp_tmp" 2>/dev/null
            fi
        fi
    fi
    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/helpers/init_wgopilot.sh" ] && [ -f /etc/init.d/wgopilot ]; then
        local in_tmp="/etc/init.d/.wgopilot.init.tmp.$$"
        cp "${dest_dir}/helpers/init_wgopilot.sh" "$in_tmp" 2>/dev/null
        if [ -f "$in_tmp" ]; then
            if [ ! -f /etc/init.d/wgopilot ] || ! cmp -s "$in_tmp" /etc/init.d/wgopilot 2>/dev/null; then
                chmod +x "$in_tmp" 2>/dev/null
                mv -f "$in_tmp" /etc/init.d/wgopilot 2>/dev/null || rm -f "$in_tmp" 2>/dev/null
            else
                rm -f "$in_tmp" 2>/dev/null
            fi
        fi
    fi
    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/helpers/fw_reload_hook.sh" ]; then
        chmod +x "${dest_dir}/helpers/fw_reload_hook.sh" 2>/dev/null
        if [ "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" != "${dest_dir}/helpers/fw_reload_hook.sh" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.reload 2>/dev/null)" != "1" ]; then
            uci set firewall.wgopilot_fw_hook="include" 2>/dev/null
            uci set firewall.wgopilot_fw_hook.type="script" 2>/dev/null
            uci set firewall.wgopilot_fw_hook.path="${dest_dir}/helpers/fw_reload_hook.sh" 2>/dev/null
            uci set firewall.wgopilot_fw_hook.reload='1' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.fw4_compatible="1" 2>/dev/null
            uci commit firewall 2>/dev/null
        fi
    fi

    if [ $copy_failed -eq 0 ] && [ -d "${extracted_root}/web" ]; then
        mkdir -p /www/wgopilot 2>/dev/null
        if ! cp -r "${extracted_root}/web/"* /www/wgopilot/ 2>/dev/null; then
            copy_failed=1
        else
            rm -f /www/wgopilot/img/wgopilot-crest.png 2>/dev/null
            rm -rf /www/wgopilot/img/icons 2>/dev/null
            local _wgo_ver _jsf
            _wgo_ver=$(tr -d '\r\n ' < "${dest_dir}/VERSION" 2>/dev/null)
            [ -z "$_wgo_ver" ] && _wgo_ver="$target_v"
            _wgo_ver=$(printf '%s' "$_wgo_ver" | tr -cd '0-9A-Za-z._-')
            [ -z "$_wgo_ver" ] && _wgo_ver="1.0.0"
            if command -v stamp_web_assets >/dev/null 2>&1; then
                stamp_web_assets "/www/wgopilot" "$_wgo_ver"
            elif [ -f /www/wgopilot/index.html ]; then
                sed -i "s|css/cockpit\.css?v=[^\"']*|css/cockpit.css?v=${_wgo_ver}|g; s|js/app\.js?v=[^\"']*|js/app.js?v=${_wgo_ver}|g" /www/wgopilot/index.html 2>/dev/null || true
                if [ -d /www/wgopilot/js ]; then
                    for _jsf in /www/wgopilot/js/*.js; do
                        [ -f "$_jsf" ] || continue
                        [ "$(basename "$_jsf")" = "docs.js" ] && continue
                        sed -i -E "s|(from[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import[[:space:]]+['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"])|\1?v=${_wgo_ver}\3|g; s|(import\(['\"]\./[^'?\"[:space:]]+\.js)(\?v=[^'\"]*)?(['\"]\))|\1?v=${_wgo_ver}\3|g" "$_jsf" 2>/dev/null || true
                    done
                fi
            fi
            if type precompress_web_assets >/dev/null 2>&1; then
                precompress_web_assets
            elif [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1 && command -v gzip >/dev/null 2>&1; then
                for asset in /www/wgopilot/js/*.js /www/wgopilot/css/*.css; do
                    [ -f "$asset" ] && gzip -9 -k -f "$asset" 2>/dev/null
                done
            else
                rm -f /www/wgopilot/index.html.gz /www/wgopilot/js/*.gz /www/wgopilot/css/*.gz 2>/dev/null
            fi
        fi
    fi

    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/rpcd/ucode/wgopilot" ] && [ -d /usr/share/rpcd/ucode ]; then
        cp "${dest_dir}/rpcd/ucode/wgopilot" /usr/share/rpcd/ucode/wgopilot 2>/dev/null || copy_failed=1
    fi
    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/rpcd/luci-app-wgopilot.json" ] && [ -d /usr/share/rpcd/acl.d ]; then
        cp "${dest_dir}/rpcd/luci-app-wgopilot.json" /usr/share/rpcd/acl.d/luci-app-wgopilot.json 2>/dev/null
    fi
    if [ "$(get_config_value "DISCREET_MODE" "0")" != "1" ]; then
        if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/luci/luci-app-wgopilot.json" ] && [ -d /usr/share/luci/menu.d ] && [ -d /usr/share/ucode/luci ]; then
            cp "${dest_dir}/luci/luci-app-wgopilot.json" /usr/share/luci/menu.d/luci-app-wgopilot.json 2>/dev/null
        fi
        if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/luci/controller/wgopilot.lua" ] && [ -d /usr/lib/lua/luci/controller ]; then
            cp "${dest_dir}/luci/controller/wgopilot.lua" /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null
            chmod 644 /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null
        fi
        if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/luci/wgopilot.js" ] && [ -d /www/luci-static/resources/view ]; then
            rm -f /www/luci-static/resources/view/wgopilot.js.gz 2>/dev/null
            cp "${dest_dir}/luci/wgopilot.js" /www/luci-static/resources/view/wgopilot.js 2>/dev/null
        fi
        if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/luci/preload/wgopilot.js" ] && [ -d /www/luci-static/resources ]; then
            mkdir -p /www/luci-static/resources/preload 2>/dev/null
            rm -f /www/luci-static/resources/preload/wgopilot.js.gz 2>/dev/null
            cp "${dest_dir}/luci/preload/wgopilot.js" /www/luci-static/resources/preload/wgopilot.js 2>/dev/null
        fi
    elif [ $copy_failed -eq 0 ]; then
        [ -f "${dest_dir}/luci/luci-app-wgopilot.json" ] && [ -d /etc/wgopilot/vault ] && cp "${dest_dir}/luci/luci-app-wgopilot.json" /etc/wgopilot/vault/.luci_menu.bak 2>/dev/null
        if [ -d /etc/wgopilot/vault/.luci_cover_stash ]; then
            [ -f "${dest_dir}/luci/wgopilot.js" ] && mkdir -p /etc/wgopilot/vault/.luci_cover_stash/view 2>/dev/null && cp "${dest_dir}/luci/wgopilot.js" /etc/wgopilot/vault/.luci_cover_stash/view/wgopilot.js 2>/dev/null
            [ -f "${dest_dir}/luci/preload/wgopilot.js" ] && mkdir -p /etc/wgopilot/vault/.luci_cover_stash/preload 2>/dev/null && cp "${dest_dir}/luci/preload/wgopilot.js" /etc/wgopilot/vault/.luci_cover_stash/preload/wgopilot.js 2>/dev/null
        fi
    fi
    rm -f /www/luci-static/resources/wgopilot-menu-icon.js /www/luci-static/resources/wgopilot-menu-icon.js.gz 2>/dev/null
    for _ut_hdr in /usr/share/ucode/luci/template/themes/*/header.ut; do
        [ -f "$_ut_hdr" ] && sed -i '/WGOPILOT-LUCI-ICON/d; /wgopilot-menu-icon\.js/d' "$_ut_hdr" 2>/dev/null
    done
    [ -f /lib/apk/db/installed ] && touch /lib/apk/db/installed 2>/dev/null
    [ -f /usr/lib/opkg/status ] && touch /usr/lib/opkg/status 2>/dev/null
    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
    if [ $copy_failed -eq 0 ] && [ ! -f /usr/lib/rpcd/ucode.so ] && [ -f "${dest_dir}/rpcd/wgopilot.sh" ]; then
        mkdir -p /usr/libexec/rpcd 2>/dev/null
        cp "${dest_dir}/rpcd/wgopilot.sh" /usr/libexec/rpcd/wgopilot 2>/dev/null
        chmod +x /usr/libexec/rpcd/wgopilot 2>/dev/null
    fi
    if [ $copy_failed -eq 0 ] && [ ! -f /etc/profile.d/99-wgopilot-debug.sh ]; then
        mkdir -p /etc/profile.d 2>/dev/null
        cat << 'DBG_HOOK_EOF' > /etc/profile.d/99-wgopilot-debug.sh
if [ -f "/tmp/wgopilot_debug.active" ] && [ -t 1 ]; then
    echo "=========================================="
    echo " 🛠️  WGOPILOT SUPPORT DEBUG TRACE: ACTIVE"
    echo " All wgopilot commands are being traced."
    echo " Run 'wgopilot debug stop' when finished."
    echo "=========================================="
    case "$PS1" in
        *WGO-DEBUG*) ;;
        *) export PS1="[WGO-DEBUG] ${PS1:-\u@\h:\w\$ }" ;;
    esac
fi
DBG_HOOK_EOF
        chmod 644 /etc/profile.d/99-wgopilot-debug.sh 2>/dev/null
    fi
    if [ $copy_failed -eq 0 ] && [ -f "${dest_dir}/helpers/uci_defaults_restore.sh" ]; then
        chmod +x "${dest_dir}/helpers/uci_defaults_restore.sh" 2>/dev/null
        sh "${dest_dir}/helpers/uci_defaults_restore.sh" --quiet --force >/dev/null 2>&1
    fi
    if [ $copy_failed -eq 0 ] && [ -f /www/wgopilot/js/app.js ]; then
        rm -rf "${dest_dir}/web" "${dest_dir}/tests" 2>/dev/null
    fi

    # Post-install verification check
    if [ $copy_failed -eq 0 ]; then
        if ! sh -n "${dest_dir}/wgopilot" >/dev/null 2>&1 || [ ! -s "${dest_dir}/helpers/common.sh" ] || [ ! -s /www/wgopilot/js/app.js ] || { [ ! -s /usr/share/rpcd/ucode/wgopilot ] && [ ! -s /usr/libexec/rpcd/wgopilot ]; }; then
            copy_failed=1
        fi
    fi

    if [ $copy_failed -ne 0 ]; then
        # Automatic Rollback from snapshot
        if [ -f "$snap_file" ] && tar -tzf "$snap_file" >/dev/null 2>&1; then
            ( umask 022; tar -xzf "$snap_file" -C / >/dev/null 2>&1 )
            local _rb_d
            for _rb_d in / /etc /etc/config /usr /usr/share /usr/libexec /www /www/wgopilot; do
                [ -d "$_rb_d" ] && chmod 755 "$_rb_d" 2>/dev/null || true
            done
            rm -f "$snap_file" 2>/dev/null
        fi
        rm -rf "$stage_dir" 2>/dev/null
        if [ "$_own_upd_lock" = "1" ] || [ "$_um_own_lock" = "1" ]; then
            release_wgopilot_lock
            _own_upd_lock=0
            _um_own_lock=0
            trap - EXIT INT TERM
        fi
        WGOPILOT_VERSION="$cur_v"
        local rb_msg="Post-install verification failed (disk full or interrupted write) — automatically rolled back to v${cur_v}."
        record_update_failure "$rb_msg" "1" "$target_v" "low_storage"
        ( [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1 ) &
        if [ $json_out -eq 1 ]; then
            printf '{"status":"error","rolled_back":true,"version":"%s","cause":"%s","recommendation":"%s","fix_desc":"%s","manual_retry_hint":"%s","message":"%s"}\n' \
                "$(jesc "$cur_v")" "$(jesc "$CACHED_LAST_UPDATE_CAUSE")" "$(jesc "$CACHED_LAST_UPDATE_RECOMMENDATION")" "$(jesc "$CACHED_LAST_UPDATE_FIX_DESC")" "$(jesc "$MANUAL_RETRY_HINT")" "$(jesc "$rb_msg")"
        else
            echo "⚠️ ${rb_msg}"
            offer_cli_autofix_or_manual_guidance
            return $?
        fi
        return 1
    fi

    rm -f "$snap_file" 2>/dev/null
    rm -rf "$stage_dir" 2>/dev/null
    if [ "$_own_upd_lock" = "1" ] || [ "$_um_own_lock" = "1" ]; then
        release_wgopilot_lock
        _own_upd_lock=0
        _um_own_lock=0
        trap - EXIT INT TERM
    fi

    local new_v=$(get_current_version)
    WGOPILOT_VERSION="$new_v"
    write_update_cache "$new_v" "$new_v" "0" "0" "ok" "" "0" "" "" ""

    # Refresh active i18n language pack if non-English is configured
    local cur_lang
    cur_lang=$(get_config_value "UI_LANG" "en")
    if [ -n "$cur_lang" ] && [ "$cur_lang" != "en" ]; then
        if [ -x "${dest_dir}/helpers/i18n_manager.sh" ]; then
            "${dest_dir}/helpers/i18n_manager.sh" --refresh >/dev/null 2>&1 || true
        elif [ -x "${HELPERS_DIR}/i18n_manager.sh" ]; then
            "${HELPERS_DIR}/i18n_manager.sh" --refresh >/dev/null 2>&1 || true
        fi
    fi

    # Re-apply Cover / Discreet Mode after updating Web Cockpit & LuCI assets when DISCREET_MODE=1
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ]; then
        if command -v apply_discreet_mode >/dev/null 2>&1; then
            apply_discreet_mode 1 >/dev/null 2>&1 || true
        elif [ -f "${dest_dir}/helpers/censorship_shield.sh" ]; then
            sh "${dest_dir}/helpers/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
        elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
            sh "${HELPERS_DIR}/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
        fi
    fi

    ( [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1 ) &

    local ok_msg="WGOPilot updated successfully!"
    [ -n "$WGOPILOT_AUTO_FIXED_DESC" ] && ok_msg="Auto-Fix completed (${WGOPILOT_AUTO_FIXED_DESC}) and WGOPilot updated to v${new_v} successfully!"
    if [ $json_out -eq 1 ]; then
        printf '{"status":"ok","version":"%s","previous_version":"%s","rolled_back":false,"auto_fixed":%s,"message":"%s"}\n' \
            "$(jesc "$new_v")" "$(jesc "$cur_v")" "$([ -n "$WGOPILOT_AUTO_FIXED_DESC" ] && echo true || echo false)" "$(jesc "$ok_msg")"
    else
        echo "✓ ${ok_msg}"
    fi
    return 0
}

do_cron() {
    do_check --quiet
    read_update_cache
    if is_auto_update_enabled && [ "$CACHED_UPDATE_AVAILABLE" = "1" ]; then
        local old_v="$CACHED_CURRENT_VERSION"
        local target_v="$CACHED_LATEST_VERSION"
        if do_apply --json >/dev/null 2>&1; then
            if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                sh "${HELPERS_DIR}/notification_manager.sh" --send "UPDATE" \
                    "WGOPilot Auto-Updated to v${target_v}" \
                    "Router automatically updated from v${old_v} to v${target_v}. All tunnel configs & vault keys preserved." >/dev/null 2>&1 &
            fi
        fi
    fi
    return 0
}

update_menu() {
    while true; do
        load_config
        read_update_cache
        clear_screen

        local au_disp="🔵 [OFF] Manual (1-Click)"
        if is_auto_update_enabled; then
            au_disp="🟢 [ON] Daily 04:15"
        fi

        local lat_disp="v${CACHED_LATEST_VERSION} [OK]"
        if [ "$CACHED_UPDATE_AVAILABLE" = "1" ]; then
            lat_disp="v${CACHED_LATEST_VERSION} [!] Update"
        fi

        local rcs_val rcs_disp
        rcs_val=$(get_config_value "REMOTE_CATALOG_SYNC" "manual")
        case "$(printf '%s' "$rcs_val" | tr 'A-Z' 'a-z')" in
            auto|on|1|true) rcs_val="auto";   rcs_disp="🟢 [ON] Auto" ;;
            off|0|false)    rcs_val="off";    rcs_disp="⚪ [OFF] Built-In" ;;
            *)              rcs_val="manual"; rcs_disp="🔵 [OFF] Manual" ;;
        esac

        hr
        echo "     🔄  WGOPILOT SOFTWARE UPDATES 🔄     "
        hr
        echo "📍 Cockpit > Maintenance > Updates"
        echo_last_msg
        echo " Current Ver : v${CACHED_CURRENT_VERSION}"
        echo " Latest Ver  : ${lat_disp}"
        echo " Update Mode : ${au_disp}"
        echo " Catalog Sync: ${rcs_disp}"
        echo " Last Checked: ${CACHED_LAST_CHECKED}"
        if [ "$CACHED_ROLLED_BACK" = "1" ] || [ "$CACHED_LAST_UPDATE_STATUS" = "failed" ]; then
            hd
            echo " ⚠️ ROLLED BACK TO v${CACHED_CURRENT_VERSION} (SAFE)"
            [ -n "$CACHED_LAST_UPDATE_ERROR" ] && printf '%s\n' "   Reason     : ${CACHED_LAST_UPDATE_ERROR}" | fold -s -w 42
            [ -n "$CACHED_LAST_UPDATE_RECOMMENDATION" ] && printf '%s\n' "   Recommended: ${CACHED_LAST_UPDATE_RECOMMENDATION}" | fold -s -w 42
            echo "   Auto-Fix   : Option 4 (fix & retry)"
            echo "   Manual     : Fix above, then Option 2"
        fi
        hd
        echo "  1) 🔍 Check for Updates Now"
        if [ "$CACHED_ROLLED_BACK" = "1" ] || [ "$CACHED_LAST_UPDATE_STATUS" = "failed" ]; then
            echo "  2) ⬆️ Retry Update Install Manually"
        else
            echo "  2) ⬆️ Install Update & Reload"
        fi
        echo "  3) 🔄 Toggle Auto-Update (ON/OFF)"
        local max_u_opt=3
        if [ "$CACHED_ROLLED_BACK" = "1" ] || [ "$CACHED_LAST_UPDATE_STATUS" = "failed" ]; then
            max_u_opt=5
            echo "  4) 🛠️ Auto-Fix & Retry Update"
            echo "  5) ✓ Dismiss Update Rollback Alert"
        fi
        echo "  C) 🌐 Catalog Sync (${rcs_val})"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Opt [0/q, 1-%d, C, J, 00, ?]: " "$max_u_opt"
        local u_opt=""
        if ! read_choice u_opt; then return 0; fi

        case "$u_opt" in
            [jJ])
                related_tools_menu updates "Software Updates"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                echo ""
                echo "🔍 Checking for updates..."
                do_check
                pause
                ;;
            2)
                echo ""
                if do_apply; then
                    pause "Press Enter to reload WGOPilot..."
                else
                    pause
                fi
                ;;
            3)
                local _m_msg=""
                if is_auto_update_enabled; then
                    _m_msg=$(do_set_mode "manual" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                else
                    _m_msg=$(do_set_mode "auto" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                fi
                set_last_msg "${_m_msg:-Update mode updated.}"
                ;;
            4)
                if [ "$CACHED_ROLLED_BACK" = "1" ] || [ "$CACHED_LAST_UPDATE_STATUS" = "failed" ]; then
                    echo ""
                    if do_fix_and_retry; then
                        pause "Press Enter to reload WGOPilot..."
                    else
                        pause
                    fi
                fi
                ;;
            5)
                if [ "$CACHED_ROLLED_BACK" = "1" ] || [ "$CACHED_LAST_UPDATE_STATUS" = "failed" ]; then
                    do_simulate_fail "clear" >/dev/null
                    set_last_msg "Rollback alert dismissed."
                fi
                ;;
            [cC])
                clear_screen
                hr
                echo "     🌐  REMOTE CATALOG SYNC MODE 🌐    "
                hr
                echo " Current: ${rcs_disp}"
                echo " Syncs provider advisories, deals & app"
                echo " split-tunnel lists from github.io."
                hd
                echo "  1) 🔵 Manual (1-Click Sync) [Default]"
                echo "  2) 🟢 Auto (Sync on Update Checks)"
                echo "  3) ⚪ Off (100% Built-In Offline)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-3, 00]: "
                local rcs_sel="" rcs_tgt=""
                if ! read_choice rcs_sel; then return 0; fi
                case "$rcs_sel" in
                    00) return 99 ;;
                    1) rcs_tgt="manual" ;;
                    2) rcs_tgt="auto" ;;
                    3) rcs_tgt="off" ;;
                    0|[qQ]|"") ;;
                    *) echo "⏩ Catalog sync unchanged."; pause ;;
                esac
                if [ -n "$rcs_tgt" ]; then
                    local _rcs_out="" _rcs_msg=""
                    _rcs_out=$("${HELPERS_DIR}/settings_api.sh" --set REMOTE_CATALOG_SYNC "$rcs_tgt" 2>/dev/null)
                    _rcs_msg=$(printf '%s\n' "$_rcs_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p' | head -n1)
                    if printf '%s\n' "$_rcs_out" | grep -q '"status":"ok"'; then
                        set_last_msg "Catalog Sync: ${rcs_tgt}"
                        if type wrap_banner_line >/dev/null 2>&1; then
                            wrap_banner_line "${_rcs_msg:-Catalog sync updated.}" 38 "✓ " "  "
                        else
                            printf '%s\n' "✓ ${_rcs_msg:-Catalog sync updated.}" | fold -s -w 42
                        fi
                    else
                        if type wrap_banner_line >/dev/null 2>&1; then
                            wrap_banner_line "${_rcs_msg:-Catalog sync update failed.}" 38 "❌ " "   "
                        else
                            printf '%s\n' "❌ ${_rcs_msg:-Catalog sync update failed.}" | fold -s -w 42
                        fi
                    fi
                    pause
                fi
                ;;
            \?|help|h|[hH])
                clear_screen
                hr
                echo "     📖  SOFTWARE UPDATES HELP 📖         "
                hr
                echo " • Manual Mode (Default):"
                echo "   Notifies you in the Cockpit when a new"
                echo "   version is released. Install anytime"
                echo "   with 1 click or press 'U' in CLI."
                echo ""
                echo " • Automatic Mode (Daily 04:15 AM):"
                echo "   Checks and applies updates in the"
                echo "   background while keeping 100% of your"
                echo "   VPN configs, Vault keys & rules safe."
                echo ""
                echo " • Auto-Fix & Rollback Protection:"
                echo "   Every update takes a rollback snapshot"
                echo "   and validates syntax first. If an"
                echo "   error occurs, WGOPilot rolls back,"
                echo "   diagnoses it, and offers 1-click"
                echo "   Auto-Fix & Retry (or manual retry via"
                echo "   'wgopilot update')."
                hr
                pause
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

do_dismiss_advisory() {
    local adv_id
    adv_id=$(printf '%s' "${1:-}" | tr -d '\r\n ')
    if [ -z "$adv_id" ] || ! printf '%s\n' "$adv_id" | grep -qE '^[A-Za-z0-9][A-Za-z0-9._-]{0,63}$'; then
        echo "❌ Invalid advisory ID." >&2
        return 1
    fi
    local da_file="${DISMISSED_ADVISORIES:-/etc/wgopilot/dismissed_advisories}"
    mkdir -p "$(dirname "$da_file")" 2>/dev/null || true
    if ! grep -Fxq -e "$adv_id" "$da_file" 2>/dev/null; then
        local da_tmp="${da_file}.tmp.$$"
        if [ -f "$da_file" ]; then
            cp -f "$da_file" "$da_tmp" 2>/dev/null || : > "$da_tmp"
        else
            : > "$da_tmp"
        fi
        if ! printf '%s\n' "$adv_id" >> "$da_tmp" 2>/dev/null; then
            rm -f "$da_tmp" 2>/dev/null || true
            echo "❌ Failed to save dismissed advisory." >&2
            return 1
        fi
        chmod 600 "$da_tmp" 2>/dev/null || true
        if ! mv -f "$da_tmp" "$da_file" 2>/dev/null; then
            rm -f "$da_tmp" 2>/dev/null || true
            echo "❌ Failed to save dismissed advisory." >&2
            return 1
        fi
    fi
    echo "✓ Advisory dismissed: ${adv_id}"
    return 0
}

case "$1" in
    --status-json|status|--status)
        output_status_json
        ;;
    --check|check)
        shift
        do_check "$@"
        ;;
    --fetch-advisories|fetch-advisories)
        shift
        fetch_remote_advisories "$@"
        ;;
    --refresh-catalogs|refresh-catalogs)
        shift
        do_refresh_catalogs "$@"
        ;;
    --advisories-json)
        _advisories_awk_parse json
        ;;
    --advisories-cli)
        _advisories_awk_parse cli
        ;;
    --dismiss-advisory|dismiss-advisory)
        shift
        do_dismiss_advisory "$1"
        exit $?
        ;;
    --simulate|simulate)
        shift
        do_simulate "$1" "$2"
        ;;
    --simulate-fail|simulate-fail|--clear-error|clear-error)
        shift
        do_simulate_fail "$1" "$2"
        ;;
    --set-mode|set-mode|--auto)
        shift
        do_set_mode "$1"
        ;;
    --fix-and-retry|fix-and-retry|--fix|fix)
        shift
        do_fix_and_retry "$@"
        ;;
    --apply|apply|install|--install)
        shift
        if [ "$1" = "--fix" ] || [ "$1" = "fix" ] || [ "$1" = "--fix-and-retry" ]; then
            shift
            do_fix_and_retry "$@"
        else
            do_apply "$@"
        fi
        ;;
    --cron|cron)
        do_cron
        ;;
    --menu|menu|"")
        update_menu
        exit $?
        ;;
    *)
        echo "Usage: $0 [OPTIONS]"
        echo "  --status-json"
        echo "  --check [--quiet|--json]"
        echo "  --fetch-advisories [--quiet|--json]"
        echo "  --dismiss-advisory <id>"
        echo "  --refresh-catalogs [--quiet|--json]"
        echo "  --apply [--json]"
        echo "  --fix-and-retry [--json]"
        echo "  --set-mode <auto|manual>"
        echo "  --simulate <ver|clear>"
        echo "  --simulate-fail <reason|clear>"
        echo "  --menu"
        exit 1
        ;;
esac
