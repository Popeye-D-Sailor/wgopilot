#!/bin/sh
# ==============================================================================
# wgopilot: Core Shared Library & Common Utilities
# ==============================================================================

if [ -n "${_WGOPILOT_COMMON_LOADED:-}" ]; then
    return 0 2>/dev/null
fi
_WGOPILOT_COMMON_LOADED=1
_CR=$(printf '\r')
_WS=$(printf ' \t\r')

# Base64 encode stdin or optional file path to single-line stdout (BusyBox-safe)
b64_encode() {
    local _src="${1:-}"
    if [ -n "$_src" ] && [ ! -r "$_src" ]; then
        return 1
    fi
    if [ "${_WGP_B64E_PATH:-}" != "$PATH" ]; then
        _WGP_B64E_PATH="$PATH"
        _WGP_B64E_OK=0
        if command -v base64 >/dev/null 2>&1 && [ "$(printf 'a' | base64 2>/dev/null | tr -d '\r\n')" = "YQ==" ]; then
            _WGP_B64E_OK=1
        fi
    fi
    if [ "${_WGP_B64E_OK:-0}" = "1" ]; then
        if [ -n "$_src" ]; then
            base64 < "$_src" 2>/dev/null | tr -d '\r\n'
        else
            base64 2>/dev/null | tr -d '\r\n'
        fi
        return 0
    fi
    if command -v openssl >/dev/null 2>&1; then
        if printf '' | openssl base64 -A >/dev/null 2>&1; then
            if [ -n "$_src" ]; then
                openssl base64 -A -in "$_src" 2>/dev/null | tr -d '\r\n'
            else
                openssl base64 -A 2>/dev/null | tr -d '\r\n'
            fi
        else
            if [ -n "$_src" ]; then
                openssl base64 -in "$_src" 2>/dev/null | tr -d '\r\n'
            else
                openssl base64 2>/dev/null | tr -d '\r\n'
            fi
        fi
        return 0
    fi
    if command -v ucode >/dev/null 2>&1 && ucode -e 'import { readfile } from "fs";' >/dev/null 2>&1; then
        if [ -n "$_src" ]; then
            ucode -e 'import { readfile } from "fs"; let d = readfile(ARGV[0]); if (d == null) exit(1); print(b64enc(d));' "$_src" 2>/dev/null
            return $?
        fi
        (
            local _tmp="/tmp/.wgop_b64e.$$" _old_u
            _old_u=$(umask)
            umask 077
            trap 'rm -f "$_tmp" 2>/dev/null' EXIT INT TERM
            cat > "$_tmp" 2>/dev/null
            umask "$_old_u"
            ucode -e 'import { readfile } from "fs"; let d = readfile(ARGV[0]); if (d == null) exit(1); print(b64enc(d));' "$_tmp" 2>/dev/null
        )
        return $?
    fi
    return 1
}

# Base64 decode stdin or optional file path to stdout (BusyBox-safe)
b64_decode() {
    local _src="${1:-}"
    if [ -n "$_src" ] && [ ! -r "$_src" ]; then
        return 1
    fi
    if [ "${_WGP_B64D_PATH:-}" != "$PATH" ]; then
        _WGP_B64D_PATH="$PATH"
        _WGP_B64D_OK=0
        if command -v base64 >/dev/null 2>&1 && [ "$(printf 'YQ==' | base64 -d 2>/dev/null)" = "a" ]; then
            _WGP_B64D_OK=1
        fi
    fi
    if [ "${_WGP_B64D_OK:-0}" = "1" ]; then
        if [ -n "$_src" ]; then
            tr -d '\r' < "$_src" | base64 -d 2>/dev/null
        else
            tr -d '\r' | base64 -d 2>/dev/null
        fi
        return $?
    fi
    if command -v openssl >/dev/null 2>&1; then
        if [ "$(printf 'YQ==' | openssl base64 -d -A 2>/dev/null)" = "a" ]; then
            if [ -n "$_src" ]; then
                tr -d ' \t\r\n' < "$_src" | openssl base64 -d -A 2>/dev/null
            else
                tr -d ' \t\r\n' | openssl base64 -d -A 2>/dev/null
            fi
            return $?
        elif [ "$(printf 'YQ==\n' | openssl base64 -d 2>/dev/null)" = "a" ]; then
            if [ -n "$_src" ]; then
                { tr -d ' \t\r\n' < "$_src" | fold -w 64; echo ""; } | openssl base64 -d 2>/dev/null
            else
                { tr -d ' \t\r\n' | fold -w 64; echo ""; } | openssl base64 -d 2>/dev/null
            fi
            return $?
        fi
    fi
    if command -v ucode >/dev/null 2>&1 && ucode -e 'import { readfile } from "fs";' >/dev/null 2>&1; then
        if [ -n "$_src" ]; then
            ucode -e 'import { readfile } from "fs"; let s = replace(readfile(ARGV[0]) || "", /[\r\n\t ]/g, ""); let d = b64dec(s); if (d == null) exit(1); print(d);' "$_src" 2>/dev/null
            return $?
        fi
        (
            local _tmp="/tmp/.wgop_b64d.$$" _old_u
            _old_u=$(umask)
            umask 077
            trap 'rm -f "$_tmp" 2>/dev/null' EXIT INT TERM
            cat > "$_tmp" 2>/dev/null
            umask "$_old_u"
            ucode -e 'import { readfile } from "fs"; let s = replace(readfile(ARGV[0]) || "", /[\r\n\t ]/g, ""); let d = b64dec(s); if (d == null) exit(1); print(d);' "$_tmp" 2>/dev/null
        )
        return $?
    fi
    # Last-resort pure POSIX awk base64 decoder when base64, openssl, and ucode are all absent
    local _awk_b64='
        BEGIN {
            b64="ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
            for (i=1; i<=64; i++) map[substr(b64, i, 1)] = i - 1
        }
        {
            gsub(/[^A-Za-z0-9+\/]/, "")
            len = length($0)
            for (i=1; i<=len; i+=4) {
                c1 = map[substr($0, i, 1)]
                c2 = 0; if (i+1 <= len) c2 = map[substr($0, i+1, 1)]
                c3 = -1; if (i+2 <= len) c3 = map[substr($0, i+2, 1)]
                c4 = -1; if (i+3 <= len) c4 = map[substr($0, i+3, 1)]
                printf "%c", (c1 * 4) + int(c2 / 16)
                if (c3 >= 0) printf "%c", ((c2 % 16) * 16) + int(c3 / 4)
                if (c4 >= 0) printf "%c", ((c3 % 4) * 64) + c4
            }
        }
    '
    if [ -n "$_src" ]; then
        awk "$_awk_b64" "$_src" 2>/dev/null
    else
        awk "$_awk_b64" 2>/dev/null
    fi
}

# Return file/directory mtime in Unix epoch seconds (BusyBox-safe when stat is absent)
wgp_file_mtime() {
    local _p="${1:-}" _def="${2:-}" _mt=""
    if [ -n "$_p" ] && [ -e "$_p" ]; then
        _mt=$(date -r "$_p" +%s 2>/dev/null | tr -dc '0-9')
        if [ -z "$_mt" ]; then
            if [ "${_WGP_STAT_PATH:-}" != "$PATH" ]; then
                _WGP_STAT_PATH="$PATH"
                _WGP_STAT_OK=0
                if command -v stat >/dev/null 2>&1 && stat -c %Y / >/dev/null 2>&1; then
                    _WGP_STAT_OK=1
                fi
            fi
            if [ "${_WGP_STAT_OK:-0}" = "1" ]; then
                _mt=$(stat -c %Y "$_p" 2>/dev/null | tr -dc '0-9')
            fi
        fi
        if [ -z "$_mt" ] && command -v ucode >/dev/null 2>&1 && ucode -e 'import { stat } from "fs";' >/dev/null 2>&1; then
            _mt=$(ucode -e 'import { stat } from "fs"; let s = stat(ARGV[0]); if (s && s.mtime != null) print(int(s.mtime));' "$_p" 2>/dev/null | tr -dc '0-9')
        fi
    fi
    if [ -n "$_mt" ]; then
        printf '%s' "$_mt"
        return 0
    fi
    [ -n "$_def" ] && printf '%s' "$_def"
    return 1
}

# Return regular file byte size (BusyBox-safe via wc -c, stat fallback)
wgp_file_size() {
    local _p="${1:-}" _def="${2:-}" _sz=""
    if [ -n "$_p" ] && [ -f "$_p" ]; then
        _sz=$(wc -c < "$_p" 2>/dev/null | tr -dc '0-9')
        if [ -z "$_sz" ] && command -v stat >/dev/null 2>&1; then
            _sz=$(stat -c %s "$_p" 2>/dev/null | tr -dc '0-9')
        fi
    fi
    if [ -n "$_sz" ]; then
        printf '%s' "$_sz"
        return 0
    fi
    [ -n "$_def" ] && printf '%s' "$_def"
    return 1
}

# Return octal file permissions e.g. 600/400/755 (BusyBox-safe via stat or ls -ld)
wgp_file_perms() {
    local _p="${1:-}" _sp=""
    [ -n "$_p" ] && [ -e "$_p" ] || return 1
    if [ "${_WGP_STAT_PATH:-}" != "$PATH" ]; then
        _WGP_STAT_PATH="$PATH"
        _WGP_STAT_OK=0
        if command -v stat >/dev/null 2>&1 && stat -c %Y / >/dev/null 2>&1; then
            _WGP_STAT_OK=1
        fi
    fi
    if [ "${_WGP_STAT_OK:-0}" = "1" ]; then
        _sp=$(stat -c "%a" "$_p" 2>/dev/null | tr -d ' \t\r\n')
        case "$_sp" in
            [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7])
                printf '%s' "$_sp"
                return 0
                ;;
            *)
                _sp=""
                ;;
        esac
    fi
    _sp=$(ls -ld "$_p" 2>/dev/null | awk '{
        m = substr($1, 2, 9)
        if (length(m) < 9) exit 1
        s = 0; o = 0; g = 0; w = 0
        if (substr(m,1,1) == "r") o += 4
        if (substr(m,2,1) == "w") o += 2
        c3 = substr(m,3,1); if (c3 == "x" || c3 == "s") o += 1; if (c3 == "s" || c3 == "S") s += 4
        if (substr(m,4,1) == "r") g += 4
        if (substr(m,5,1) == "w") g += 2
        c6 = substr(m,6,1); if (c6 == "x" || c6 == "s") g += 1; if (c6 == "s" || c6 == "S") s += 2
        if (substr(m,7,1) == "r") w += 4
        if (substr(m,8,1) == "w") w += 2
        c9 = substr(m,9,1); if (c9 == "x" || c9 == "t") w += 1; if (c9 == "t" || c9 == "T") s += 1
        if (s > 0) printf "%d%d%d%d", s, o, g, w
        else printf "%d%d%d", o, g, w
    }')
    if [ -n "$_sp" ]; then
        printf '%s' "$_sp"
        return 0
    fi
    return 1
}

# Format Unix epoch seconds safely across BusyBox 1.33.2-1.37.0 (date -D %s -d) and GNU date
wgp_format_epoch() {
    local _ep="${1:-}" _fmt="${2:-%Y-%m-%d %H:%M}" _out=""
    case "$_ep" in ''|*[!0-9]*) return 1 ;; esac
    _out=$(date -D %s -d "$_ep" +"$_fmt" 2>/dev/null)
    [ -z "$_out" ] && _out=$(date -d "@${_ep}" +"$_fmt" 2>/dev/null)
    if [ -n "$_out" ]; then
        printf '%s' "$_out"
        return 0
    fi
    _out=$(awk -v ep="$_ep" 'BEGIN {
        z = int(ep / 86400); rem = ep - (z * 86400)
        hh = int(rem / 3600); mm = int((rem % 3600) / 60)
        z += 719468
        if (z >= 0) era = int(z / 146097)
        else era = int((z - 146096) / 146097)
        doe = z - era * 146097
        yoe = int((doe - int(doe / 1460) + int(doe / 36524) - int(doe / 146096)) / 365)
        y = yoe + era * 400
        doy = doe - (365 * yoe + int(yoe / 4) - int(yoe / 100))
        mp = int((5 * doy + 2) / 153)
        d = doy - int((153 * mp + 2) / 5) + 1
        if (mp < 10) m = mp + 3
        else m = mp - 9
        if (m <= 2) y += 1
        printf "%04d-%02d-%02d %02d:%02d", y, m, d, hh, mm
    }' 2>/dev/null)
    if [ -n "$_out" ]; then
        printf '%s' "$_out"
        return 0
    fi
    return 1
}

# Parse UTC datetime ('YYYY-MM-DD HH:MM:SS' or ISO-8601 'YYYY-MM-DDTHH:MM:SSZ') to epoch seconds
wgp_parse_utc_epoch() {
    local _raw="${1:-}" _norm="" _ep=""
    [ -n "$_raw" ] || return 1
    _norm=$(printf '%s' "$_raw" | sed -e 's/T/ /' -e 's/\.[0-9]*//' -e 's/[Zz]$//' -e 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -n "$_norm" ] || return 1
    _ep=$(date -u -D "%Y-%m-%d %H:%M:%S" -d "$_norm" +%s 2>/dev/null | tr -dc '0-9')
    [ -z "$_ep" ] && _ep=$(date -u -d "$_norm" +%s 2>/dev/null | tr -dc '0-9')
    if [ -z "$_ep" ]; then
        _ep=$(printf '%s\n' "$_norm" | awk '{
            n = split($1, d, "-"); tn = split($2, t, ":")
            if (n == 3 && tn == 3) {
                y = d[1] + 0; m = d[2] + 0; day = d[3] + 0
                if (m <= 2) y -= 1
                era = int(y / 400); yoe = y - era * 400
                if (m > 2) m_adj = m - 3
                else m_adj = m + 9
                doy = int((153 * m_adj + 2) / 5) + day - 1
                doe = yoe * 365 + int(yoe / 4) - int(yoe / 100) + doy
                days = era * 146097 + doe - 719468
                print (days * 86400) + (t[1] * 3600) + (t[2] * 60) + t[3]
            }
        }' 2>/dev/null | tr -dc '0-9')
    fi
    if [ -n "$_ep" ]; then
        printf '%s' "$_ep"
        return 0
    fi
    return 1
}

# Portable pgrep -f fallback using BusyBox ps w + awk when pgrep is absent
safe_pgrep_f() {
    local _pat="${1:-}"
    [ -z "$_pat" ] && return 1
    if command -v pgrep >/dev/null 2>&1; then
        pgrep -f "$_pat" 2>/dev/null
        return $?
    fi
    local _ps_out
    _ps_out=$(ps w 2>/dev/null || ps 2>/dev/null)
    [ -z "$_ps_out" ] && return 1
    printf '%s\n' "$_ps_out" | _WGOP_PG_PAT="$_pat" _WGOP_PG_SELF="$$" awk '
        BEGIN { pat = ENVIRON["_WGOP_PG_PAT"]; self = ENVIRON["_WGOP_PG_SELF"]; cmd_col = 5; found = 0 }
        NR == 1 {
            for (i = 1; i <= NF; i++) {
                if ($i == "COMMAND" || $i == "CMD") { cmd_col = i; break }
            }
            if ($1 !~ /^[0-9]+$/) next
        }
        $1 ~ /^[0-9]+$/ {
            if ($1 == self) next
            cmd = ""
            for (i = cmd_col; i <= NF; i++) cmd = (cmd != "" ? cmd " " : "") $i
            if (cmd == "" || cmd ~ /^\[.*\]$/) next
            if (cmd ~ /(^|\/| )awk([[:space:]]|$)/) next
            if (cmd ~ pat) {
                print $1
                found = 1
            }
        }
        END { exit !found }
    ' 2>/dev/null
}

# Portable pkill -f fallback using safe_pgrep_f + kill when pkill is absent
safe_pkill_f() {
    local _sig="" _pat=""
    case "${1:-}" in
        -[A-Za-z0-9]*)
            _sig="$1"
            _pat="${2:-}"
            ;;
        *)
            _pat="${1:-}"
            ;;
    esac
    [ -z "$_pat" ] && return 1
    if command -v pkill >/dev/null 2>&1; then
        if [ -n "$_sig" ]; then
            pkill "$_sig" -f "$_pat" 2>/dev/null
        else
            pkill -f "$_pat" 2>/dev/null
        fi
        return $?
    fi
    local _pids _p _killed=1
    _pids=$(safe_pgrep_f "$_pat") || return 1
    for _p in $_pids; do
        case "$_p" in ''|*[!0-9]*) continue ;; esac
        [ "$_p" = "$$" ] && continue
        if [ -n "$_sig" ]; then
            kill "$_sig" "$_p" 2>/dev/null && _killed=0
        else
            kill "$_p" 2>/dev/null && _killed=0
        fi
    done
    return "$_killed"
}

# Terminate direct child processes of a PID (BusyBox-safe when pkill is absent)
safe_pkill_children() {
    local _ppid="${1:-}" _sig="${2:-}"
    case "$_ppid" in ''|*[!0-9]*) return 0 ;; esac
    if [ -d /proc ]; then
        local _cpid _ksig
        _ksig="${_sig:--TERM}"
        for _cpid in $(awk -v pp="$_ppid" '{
            line = $0; sub(/^.*\) /, "", line); split(line, f, " ")
            if (f[2] == pp) { p = FILENAME; sub(/\/stat$/, "", p); sub(/^.*\//, "", p); print p }
        }' /proc/[0-9]*/stat 2>/dev/null); do
            [ -n "$_cpid" ] && kill "$_ksig" "$_cpid" 2>/dev/null || true
        done
    elif command -v pkill >/dev/null 2>&1; then
        if [ -n "$_sig" ]; then
            pkill "$_sig" -P "$_ppid" 2>/dev/null || true
        else
            pkill -P "$_ppid" 2>/dev/null || true
        fi
    fi
}

# Terminate a background PID and any direct child processes (BusyBox-safe when pkill is absent)
_kill_pid_tree() {
    local _kpid="${1:-}"
    case "$_kpid" in ''|*[!0-9]*) return 0 ;; esac
    safe_pkill_children "$_kpid"
    kill -TERM "$_kpid" 2>/dev/null || true
}

# BusyBox-safe POSIX awk fold() shim for OpenWrt images without coreutils-fold
if ! command -v fold >/dev/null 2>&1; then
    fold() {
        local _w=80 _s=0 _end_opts=0 _flags _rest _ch
        while [ $# -gt 0 ] && [ "$_end_opts" -eq 0 ]; do
            case "$1" in
                --) _end_opts=1; shift ;;
                -s) _s=1; shift ;;
                -b) shift ;;
                -w)
                    shift
                    [ $# -gt 0 ] && { _w="$1"; shift; }
                    ;;
                -w*)
                    _w="${1#-w}"; shift
                    ;;
                -[bsw]*)
                    _flags="${1#-}"
                    shift
                    while [ -n "$_flags" ]; do
                        _rest="${_flags#?}"
                        _ch="${_flags%"$_rest"}"
                        _flags="$_rest"
                        case "$_ch" in
                            s) _s=1 ;;
                            b) ;;
                            w)
                                if [ -n "$_flags" ]; then
                                    _w="$_flags"
                                    _flags=""
                                elif [ $# -gt 0 ]; then
                                    _w="$1"
                                    shift
                                fi
                                ;;
                        esac
                    done
                    ;;
                *) break ;;
            esac
        done
        case "$_w" in
            ''|*[!0-9]*|0) _w=80 ;;
        esac
        awk -v w="$_w" -v s="$_s" '
        {
            line = $0
            if (length(line) == 0) { print ""; next }
            while (length(line) > w) {
                if (s == 1) {
                    if (substr(line, w + 1, 1) ~ /[ \t]/) {
                        print substr(line, 1, w)
                        line = substr(line, w + 2)
                        continue
                    }
                    brk = 0
                    for (i = w; i >= 1; i--) {
                        if (substr(line, i, 1) ~ /[ \t]/) { brk = i; break }
                    }
                    if (brk > 0) {
                        part = substr(line, 1, brk - 1)
                        if (part ~ /[^ \t]/) {
                            print part
                        } else {
                            print substr(line, 1, brk)
                        }
                        line = substr(line, brk + 1)
                        continue
                    }
                }
                print substr(line, 1, w)
                line = substr(line, w + 1)
            }
            if (length(line) > 0) print line
        }' "$@"
    }
fi

# Determine installation directory dynamically
resolve_install_dir() {
    local target="$1"
    if [ ! -e "$target" ]; then
        if [ -d "/usr/share/wgopilot/helpers" ]; then
            echo "/usr/share/wgopilot/helpers"
            return 0
        fi
        if [ -d "/root/tbox/wgopilot/helpers" ]; then
            echo "/root/tbox/wgopilot/helpers"
            return 0
        fi
    fi
    while [ -L "$target" ]; do
        local link_target=$(readlink "$target")
        case "$link_target" in
            /*) target="$link_target" ;;
            *)  target="$(dirname "$target")/$link_target" ;;
        esac
    done
    cd "$(dirname "$target")" && pwd
}

if [ -z "${INSTALL_DIR:-}" ] || [ ! -d "${INSTALL_DIR:-}/helpers" ]; then
    if [ -n "${HELPERS_DIR:-}" ] && [ -d "${HELPERS_DIR:-}" ]; then
        INSTALL_DIR=$(cd "${HELPERS_DIR}/.." && pwd)
    elif [ -d "/usr/share/wgopilot/helpers" ]; then
        INSTALL_DIR="/usr/share/wgopilot"
    else
        COMMON_DIR=$(resolve_install_dir "${0:-}")
        case "$COMMON_DIR" in
            */helpers) INSTALL_DIR=$(cd "${COMMON_DIR}/.." && pwd) ;;
            *) INSTALL_DIR="${COMMON_DIR:-/usr/share/wgopilot}" ;;
        esac
    fi
fi
# ==============================================================================
# CANONICAL SYSTEM & HELPER REGISTRY (Single Source of Truth)
# ==============================================================================

# Core Directory Hierarchy
HELPERS_DIR="${INSTALL_DIR}/helpers"
PROVIDERS_DIR="${HELPERS_DIR}/providers"
WGOPILOT_VERSION=""
if [ -f "${INSTALL_DIR:-/usr/share/wgopilot}/VERSION" ]; then
    read -r WGOPILOT_VERSION < "${INSTALL_DIR:-/usr/share/wgopilot}/VERSION" 2>/dev/null || true
    WGOPILOT_VERSION="${WGOPILOT_VERSION%"$_CR"}"
fi
[ -z "$WGOPILOT_VERSION" ] && WGOPILOT_VERSION="1.0.0"
get_wgopilot_version() {
    echo "$WGOPILOT_VERSION"
}
UPDATE_STATUS_CACHE="/tmp/wgopilot_update_status"
DEFAULT_AUTO_UPDATE="0"
DEFAULT_ADVISORIES_ENABLED="1"
DIR_CONFIG="${CONFIG_DIR:-/etc/wgopilot/wg_config}"
[ ! -d "$DIR_CONFIG" ] && [ -d "${INSTALL_DIR}/wg_config" ] && DIR_CONFIG="${INSTALL_DIR}/wg_config"
CONFIG_DIR="$DIR_CONFIG"
STANDBY_POOL_DIR="${STANDBY_POOL_DIR:-${PATH_WG_CONFIG_STANDBY:-${CONFIG_DIR}/standby}}"
if [ "${WGOPILOT_UNINSTALLING:-0}" != "1" ] && [ ! -d "$STANDBY_POOL_DIR" ]; then
    mkdir -p "$STANDBY_POOL_DIR" 2>/dev/null
fi
DIR_BACKUPS="${DIR_BACKUPS:-/etc/wgopilot/backups}"
DIR_VAULT="${DIR_VAULT:-/etc/wgopilot/vault}"
DIR_CACHE="${CACHE_DIR:-/tmp/wgopilot_cache}"
CACHE_DIR="$DIR_CACHE"
DIR_DNSMASQ="/tmp/dnsmasq.d"
DIR_NOTES="/etc/wgopilot_notes"

# Configuration, Storage & State Files
CONF_FILE="${CONF_FILE:-/etc/wgopilot.conf}"
PATH_CONF="$CONF_FILE"
LOCKFILE="${LOCKFILE:-/tmp/wgopilot.lock}"
SESSION_FILE="${SESSION_FILE:-/tmp/wgopilot_session}"
PATH_SESSION_RAM="$SESSION_FILE"
PERSIST_SESSION_FILE="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"
PATH_SESSION_FLASH="$PERSIST_SESSION_FILE"
STANDBY_CONF="${STANDBY_CONF:-${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}}"
PATH_STANDBY_CONF="$STANDBY_CONF"
PATH_PINNED_ROUTES="/tmp/wgopilot_pinned_routes"
AUTOPILOT_LOG="/tmp/vpn_autopilot.log"
AUTOPILOT_ADVISORY_LAST="/tmp/autopilot_advisory.last"
AUTOPILOT_ADVISORY_DISMISSED="/tmp/autopilot_advisory.dismissed"
ALIAS_FILE="${INSTALL_DIR}/helpers/aliases.txt"
[ ! -f "$ALIAS_FILE" ] && [ -f "${INSTALL_DIR}/aliases.txt" ] && ALIAS_FILE="${INSTALL_DIR}/aliases.txt"
[ ! -f "$ALIAS_FILE" ] && [ -f "/etc/wgopilot/aliases.txt" ] && ALIAS_FILE="/etc/wgopilot/aliases.txt"
AIRPORTS_FILE="${HELPERS_DIR}/airports.txt"
VAULT_DIR="$DIR_VAULT"
SALT_FILE="${DIR_VAULT}/.salt"
PATH_VAULT_SALT="$SALT_FILE"
CRON_FILE="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
PATH_SYSTEM_CRON="$CRON_FILE"
PATH_DOMAINS_CONF="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
PATH_IFACE_BYPASS_CONF="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
PATH_DEVICES_CONF="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
PATH_DEVICES_STRICT_CONF="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
PATH_DEVICES_BLOCKED_CONF="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
PATH_DEVICES_VPN_CONF="${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}"
PATH_DNS_SHIELD_CONF="${PATH_DNS_SHIELD_CONF:-/tmp/dnsmasq.d/wgopilot_shield.conf}"
PATH_APP_CATALOG="/etc/wgopilot/app_catalog.conf"
PATH_BYPASS_PRESETS="/etc/wgopilot/bypass_presets.conf"
PATH_LINKS_CONF="/etc/wgopilot_links.conf"
PATH_NFT_BYPASS="/etc/nftables.d/90-wgopilot-bypass.nft"
PATH_NFT_TTL="/etc/nftables.d/91-wgopilot-ttl.nft"
PATH_SPEED_TEST="/tmp/speedtest_up.tmp"
PATH_UCI_NETWORK="/etc/config/network"
PATH_UCI_FIREWALL="/etc/config/firewall"
PATH_INIT_SERVICE="/etc/init.d/wgopilot"
WGOPILOT_ALL_CONF_PATHS="/etc/wgopilot.conf /etc/wgopilot_session /etc/wgopilot_domains.conf /etc/wgopilot_iface_bypass.conf /etc/wgopilot_devices.conf /etc/wgopilot_devices_strict.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_vpn.conf /etc/wgopilot_links.conf /etc/wgopilot_notify.conf /etc/wgopilot_dns_resolvers.conf /etc/wgopilot_notes /etc/wgopilot"

# Support Flight Recorder (Debug Mode) State & Trace Files
DEBUG_STATE_FILE="/tmp/wgopilot_debug.active"
DEBUG_TRACE_FILE="/tmp/wgopilot_debug.trace"
DEBUG_REPORT_FILE="/tmp/wgopilot_support_report.txt"
DEBUG_REPORT_LOCK="/tmp/wgopilot_debug_report.locked"
DEBUG_REQ_FILE="/tmp/wgopilot_debug_req_id"
DEBUG_PROFILE_HOOK="/etc/profile.d/99-wgopilot-debug.sh"
DEBUG_MIN_RAM_KB=8192

# Canonical Helper Scripts Registry (Preserving R-03 QA-Referenced HELPER_* vars)
HELPER_COMMON="${HELPERS_DIR}/common.sh"
HELPER_AUTOPILOT="${HELPERS_DIR}/autopilot.sh"
AUTOPILOT_HELPER="$HELPER_AUTOPILOT"
HELPER_STANDBY="${HELPERS_DIR}/standby_manager.sh"
STANDBY_HELPER="$HELPER_STANDBY"
HELPER_BACKUP="${HELPERS_DIR}/backup_manager.sh"
BACKUP_HELPER="$HELPER_BACKUP"
LED_HELPER="${HELPERS_DIR}/led_manager.sh"
HELPER_SETTINGS="${HELPERS_DIR}/settings_manager.sh"
SETTINGS_HELPER="$HELPER_SETTINGS"
HELPER_FIREWALL="${HELPERS_DIR}/firewall_manager.sh"
FW_HELPER="$HELPER_FIREWALL"
SPLIT_HELPER="${HELPERS_DIR}/split_tunnel.sh"
DOMAIN_HELPER="${HELPERS_DIR}/domain_bypass.sh"
CENSORSHIP_HELPER="${HELPERS_DIR}/censorship_shield.sh"
KEY_HELPER="${HELPERS_DIR}/key_manager.sh"
LEAK_HELPER="${HELPERS_DIR}/leak_test.sh"
BENCH_HELPER="${HELPERS_DIR}/benchmark.sh"
SPEEDO_HELPER="${HELPERS_DIR}/speedometer.sh"
DEALS_HELPER="${HELPERS_DIR}/referral_menu.sh"
DIAG_HELPER="${HELPERS_DIR}/diagnostics.sh"
CRON_HELPER="${HELPERS_DIR}/cron_manager.sh"
CONFIG_HELPER="${HELPERS_DIR}/config_picker.sh"
IMPORT_HELPER="${HELPERS_DIR}/import_wizard.sh"
REPAIR_HELPER="${HELPERS_DIR}/repair_wizard.sh"
DOC_HELPER="${HELPERS_DIR}/help_viewer.sh"
PORT_FORWARD_HELPER="${HELPERS_DIR}/port_forward.sh"
SERVER_HELPER="${HELPERS_DIR}/server_manager.sh"
ALIAS_HELPER="${HELPERS_DIR}/alias_manager.sh"
SERVER_PICKER_HELPER="${HELPERS_DIR}/server_picker.sh"
NOTIFY_HELPER="${HELPERS_DIR}/notification_manager.sh"
LOCATION_HELPER="${HELPERS_DIR}/location_picker.sh"
LOOKUP_HELPER="${HELPERS_DIR}/lookup_city.sh"
FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
HELPER_BUILD_CACHE="${HELPERS_DIR}/build_cache.sh"
HELPER_SYNC_AIRPORTS="${HELPERS_DIR}/sync_airports.sh"
HELPER_INIT="${HELPERS_DIR}/init_wgopilot.sh"
OPTIMIZER_HELPER="${HELPERS_DIR}/optimizer.sh"
ADVISOR_HELPER="${HELPERS_DIR}/network_advisor.sh"
UPDATE_HELPER="${HELPERS_DIR}/update_manager.sh"
QUICK_SETUP_HELPER="${HELPERS_DIR}/quick_setup.sh"
SCRIPT_SETUP="${INSTALL_DIR}/setup.sh"
SETUP_SCRIPT="$SCRIPT_SETUP"
SCRIPT_UNINSTALL="${INSTALL_DIR}/uninstall.sh"

# Network & Operational Constants
DIR_ETC_WGOPILOT="/etc/wgopilot"
DIR_OVPN_CONFIG="${DIR_ETC_WGOPILOT}/ovpn_config"
DIR_SERVER="${DIR_ETC_WGOPILOT}/server"
DIR_SERVER_CLIENTS="${DIR_SERVER}/clients"
DIR_HOOKS="${DIR_ETC_WGOPILOT}/hooks"
DIR_USAGE="/tmp/wgopilot_usage"

PATH_NOTIFY_CONF="/etc/wgopilot_notify.conf"
PATH_CUSTOM_PROVIDERS="${DIR_ETC_WGOPILOT}/custom_providers.conf"
PATH_DEVICE_NAMES="${DIR_ETC_WGOPILOT}/device_names.txt"
PATH_INSTALLED_PKGS="${DIR_ETC_WGOPILOT}/installed_packages.list"
PATH_CUSTOM_DNS="/etc/wgopilot_dns_resolvers.conf"
PATH_SERVER_DB="${DIR_SERVER}/clients.db"
PATH_SERVER_KEY="${DIR_SERVER}/server.key"
PATH_SERVER_PUB="${DIR_SERVER}/server.pub"
PATH_KEY_HISTORY="${DIR_VAULT}/key_history.log"
PATH_KEY_TIMESTAMP="${DIR_VAULT}/key_timestamp"
PATH_STAGED_KEYPAIR="${DIR_VAULT}/staged_keypair"
PATH_POLY_NAMES="${DIR_VAULT}/.poly_names"

# Ephemeral Runtime State Files (/tmp)
PATH_WAN_DOWN_EPOCH="/tmp/wgopilot_wan_down.epoch"
PATH_PRUNE_TS="/tmp/wgopilot_prune.ts"
PATH_LOAD_CHECK_TS="/tmp/wgopilot_load_check.ts"
PATH_KEY_AGE_TS="/tmp/wgopilot_key_age.ts"
PATH_CLOCK_SYNC_TS="/tmp/wgopilot_clock_sync.ts"
PATH_LED_STATE="/tmp/wgopilot_led.state"
PATH_BYPASS_V4_CACHE="/tmp/wgopilot_bypass_v4.cache"
PATH_DRIFT_CACHE="/tmp/wgopilot_drift.json"
PATH_SELF_ANALYSIS="/tmp/wgopilot_self_analysis"
PATH_AUTODOCTOR_LOG="/tmp/wgopilot_autodoctor.log"
PATH_PF_STATE="/tmp/wgopilot_port_forward"
PATH_PF_LOG="/tmp/wgopilot_port_forward.log"
PATH_PF_LOCK="/tmp/wgopilot_port_forward.lock"
PATH_REMOTE_GUARD_STATE="/tmp/wgopilot_remote_guard.state"
PATH_CAPTIVE_STATE="/tmp/wgopilot_captive.state"
PATH_CAPTIVE_PID="/tmp/wgopilot_captive.pid"
PATH_BOOT_CONFIRMED="/tmp/wgopilot_boot_confirmed"
PATH_DEADMAN_PID="/tmp/wgopilot_deadman_boot.pid"
PATH_DEADMAN_EXPIRES="/tmp/wgopilot_deadman_boot.expires"
PATH_NOTIFY_LAST_RES="${PATH_NOTIFY_LAST_RES:-/tmp/wgopilot_notify_last.res}"

DEFAULT_WG_PORT="51820"
DEFAULT_OVPN_PORT="1194"
DEFAULT_WG_MTU="1350"
DEFAULT_WG_MAX_MTU="1420"
DEFAULT_MTU_MIN="1200"
DEFAULT_MTU_MAX="1500"
DEFAULT_WG_KEEPALIVE="25"
DEFAULT_LOAD_THRESHOLD="80"
DEFAULT_MAX_RAM_PCT="80"
DEFAULT_IDLE_LOCK_MINUTES="15"
DEFAULT_MAX_LOSS_PCT="40"
DEFAULT_MAX_RTT_MS="450"
DEFAULT_HANDSHAKE_TIMEOUT="180"
DEFAULT_STREAM_GUARD_KBPS="1500"
DEFAULT_FAST_RECONNECT_MAX_AGE="60"
DEFAULT_SERVER_PORT="51821"
DEFAULT_SERVER_SUBNET="10.10.10.1/24"
DEFAULT_SERVER_GW_IP="10.10.10.1"
RPS_SOCK_FLOW_ENTRIES_DEFAULT="32768"
PBR_TABLE_ID="100"
PBR_PRIORITY="1000"
PBR_FWMARK="0x100"
IPSET_BYPASS_NAME="vpn_bypass"
FW_ZONE_VPN="wgopilot"

# Public Canary Endpoints & Blackholes
IP_TEST_BLACKHOLE="192.0.2.1"
PING_PROBE_TARGET="1.1.1.1"
DNS_CLOUDFLARE_PRIMARY="1.1.1.1"
DNS_CLOUDFLARE="1.1.1.1 1.0.0.1"
DNS_GOOGLE="8.8.8.8 8.8.4.4"
DNS_QUAD9="9.9.9.9 149.112.112.112"
SPEEDTEST_CF_DOWN_URL="https://speed.cloudflare.com/__down"
SPEEDTEST_CF_UP_URL="https://speed.cloudflare.com/__up"

# Dynamic Runtime System & Network Resolvers
get_openwrt_version() {
    local v=""
    if [ -f /etc/openwrt_release ]; then
        v=$(awk -F"'" '/DISTRIB_RELEASE/ {print $2}' /etc/openwrt_release 2>/dev/null | tr -d '\r\n ')
    fi
    if [ -z "$v" ] && [ -f /etc/os-release ]; then
        v=$(awk -F'"' '/^VERSION_ID=/ {print $2}' /etc/os-release 2>/dev/null | tr -d '\r\n ')
    fi
    [ -z "$v" ] && v=$(uname -r 2>/dev/null | tr -d '\r\n ' || echo "OpenWrt")
    echo "${v:-OpenWrt}"
}

get_router_short_name() {
    local r_name=$(get_config_value "SITE_LABEL" "")
    if [ -z "$r_name" ]; then
        r_name=$(uci -q get system.@system[0].hostname 2>/dev/null | tr -d '\r\n')
    fi
    if [ -z "$r_name" ] && [ -f /proc/sys/kernel/hostname ]; then
        r_name=$(cat /proc/sys/kernel/hostname 2>/dev/null | tr -d '\r\n')
    fi
    echo "${r_name:-OpenWrt}"
}

get_router_display_name() {
    local r_name=$(get_config_value "SITE_LABEL" "")
    if [ -z "$r_name" ]; then
        r_name=$(uci -q get system.@system[0].hostname 2>/dev/null | tr -d '\r\n')
    fi
    if [ -z "$r_name" ] && [ -f /proc/sys/kernel/hostname ]; then
        r_name=$(cat /proc/sys/kernel/hostname 2>/dev/null | tr -d '\r\n')
    fi
    local r_model=""
    if [ -f /tmp/sysinfo/model ]; then
        r_model=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    fi
    [ -z "$r_model" ] && r_model="Router"

    if [ -n "$r_name" ] && [ "$r_name" != "$r_model" ]; then
        echo "${r_name} (${r_model})"
    else
        echo "${r_model}"
    fi
}

get_effective_mtu() {
    local iface="${1:-${INTERFACE:-wgopilot}}"
    local m=$(get_config_value "MTU" "" | tr -dc '0-9')
    if [ -z "$m" ] && [ -n "$iface" ]; then
        m=$(uci -q get "network.${iface}.mtu" 2>/dev/null | tr -dc '0-9')
    fi
    if [ -z "$m" ] && [ -n "$iface" ] && [ -f "/sys/class/net/${iface}/mtu" ]; then
        m=$(cat "/sys/class/net/${iface}/mtu" 2>/dev/null | tr -dc '0-9')
    fi
    echo "${m:-${DEFAULT_WG_MTU:-1350}}"
}

get_effective_tunnel_ip() {
    local iface="${1:-${INTERFACE:-wgopilot}}"
    local tip=""
    if [ -n "$iface" ]; then
        tip=$(ip -4 -o addr show dev "$iface" 2>/dev/null | awk '{print $4}' | head -n1)
        [ -z "$tip" ] && tip=$(uci -q get "network.${iface}.addresses" 2>/dev/null | awk '{print $1}')
    fi
    [ -z "$tip" ] && tip=$(get_config_value "INTERNAL_IP" "")
    echo "$tip"
}

get_dynamic_lan_ip() {
    local lip=$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}' | cut -d/ -f1)
    [ -z "$lip" ] && lip=$(ip -4 -o addr show dev br-lan 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)
    echo "$lip"
}

get_dynamic_server_client_dns() {
    local s_dns=$(get_config_value "SERVER_CLIENT_DNS" "")
    if [ -n "$s_dns" ]; then
        echo "$s_dns"
        return 0
    fi
    local s_sub=$(get_config_value "SERVER_SUBNET" "")
    [ -z "$s_sub" ] && s_sub=$(uci -q get network.wgserver.addresses 2>/dev/null | awk '{print $1}')
    local gw_ip="${s_sub%%/*}"
    case "$gw_ip" in
        *[$_WS]*) gw_ip=$(printf '%s' "$gw_ip" | tr -d ' \t\r') ;;
    esac
    [ -z "$gw_ip" ] && gw_ip=$(get_dynamic_lan_ip)
    [ -z "$gw_ip" ] && gw_ip="${DEFAULT_SERVER_GW_IP:-10.10.10.1}"
    echo "${gw_ip}, ${DNS_CLOUDFLARE_PRIMARY:-1.1.1.1}"
}

EXIT_COCKPIT=99
[ -f "${HELPERS_DIR}/vault.sh" ] && . "${HELPERS_DIR}/vault.sh"
HELPERS_DIR="${INSTALL_DIR}/helpers"

# ==============================================================================
# OpenWrt Package Manager & Firewall Engine Abstraction (21.02 - 25.12+)
# ==============================================================================

# Detect active OpenWrt package manager ('apk' on 24.10+, 'opkg' on 21.02-23.05, or 'none')
detect_pkg_mgr() {
    if command -v apk >/dev/null 2>&1; then
        echo "apk"
    elif command -v opkg >/dev/null 2>&1; then
        echo "opkg"
    else
        echo "none"
    fi
}

# Self-heal stale opkg/apk lockfiles when no package manager process is alive
_pkg_heal_stale_lock() {
    if [ -f /var/lock/opkg.lock ] || [ -f /lib/apk/db/lock ]; then
        if ! pidof opkg >/dev/null 2>&1 && ! pidof apk >/dev/null 2>&1; then
            rm -f /var/lock/opkg.lock /lib/apk/db/lock 2>/dev/null
        fi
    fi
}

# Refresh package manager index feeds quietly
pkg_update() {
    _pkg_heal_stale_lock
    case "$(detect_pkg_mgr)" in
        apk)  run_with_timeout 120 apk update 2>/tmp/wgopilot_pkg.err >/dev/null ;;
        opkg) run_with_timeout 120 opkg update 2>/tmp/wgopilot_pkg.err >/dev/null ;;
        *)    return 1 ;;
    esac
}

# Install one or more packages quietly via apk or opkg
pkg_install() {
    [ $# -eq 0 ] && return 1
    _pkg_heal_stale_lock
    rm -f /tmp/wgopilot_pkg.err 2>/dev/null
    case "$(detect_pkg_mgr)" in
        apk)  run_with_timeout 180 apk add "$@" 2>/tmp/wgopilot_pkg.err >/dev/null ;;
        opkg) run_with_timeout 180 opkg install "$@" 2>/tmp/wgopilot_pkg.err >/dev/null ;;
        *)    return 1 ;;
    esac
}

# Inspect /tmp/wgopilot_pkg.err and return specific reason (H-05)
get_last_pkg_error_reason() {
    if [ -s /tmp/wgopilot_pkg.err ]; then
        if grep -qiE 'kernel|vermagic|satisfy_dependencies_for|unsatisfied constraints' /tmp/wgopilot_pkg.err 2>/dev/null; then
            local k_ver=$(uname -r 2>/dev/null)
            echo "OpenWrt kernel version mismatch: Upstream package feed requires a newer kernel than your running firmware (${k_ver}). Run a firmware upgrade (owut / sysupgrade) or install matching kernel modules."
            return 0
        fi
        if grep -qiE 'No space left|out of space|overlay' /tmp/wgopilot_pkg.err 2>/dev/null; then
            echo "Insufficient router flash storage (/overlay) to install package. Prune old backups or logs first."
            return 0
        fi
        local err_line
        err_line=$(grep -vE '^[[:space:]]*$' /tmp/wgopilot_pkg.err 2>/dev/null | head -n1 | tr '\r\n' ' ' | sed 's/[[:space:]]*$//')
        if [ -n "$err_line" ]; then
            echo "$err_line"
            return 0
        fi
    fi
    echo "Check WAN connectivity and package feeds."
    return 0
}

# Remove one or more packages quietly via apk or opkg
pkg_remove() {
    [ $# -eq 0 ] && return 1
    _pkg_heal_stale_lock
    case "$(detect_pkg_mgr)" in
        apk)  run_with_timeout 120 apk del "$@" >/dev/null 2>&1 ;;
        opkg) run_with_timeout 120 opkg remove "$@" >/dev/null 2>&1 ;;
        *)    return 1 ;;
    esac
}

# Safely upgrade standard dnsmasq to dnsmasq-full across OpenWrt 21.02 (opkg) through 25.12 (apk)
# Stages bootstrap DNS in /tmp/resolv.conf during swap and restores dnsmasq on failure
upgrade_to_dnsmasq_full() {
    local pkg_mgr=$(detect_pkg_mgr)
    mkdir -p /tmp 2>/dev/null
    printf "nameserver %s\nnameserver 9.9.9.9\n" "${DNS_CLOUDFLARE_PRIMARY:-1.1.1.1}" > /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
    if [ ! -s /tmp/resolv.conf ] || grep -q '127.0.0.1' /tmp/resolv.conf 2>/dev/null; then
        cp -f /tmp/resolv.conf.wgopilot_bootstrap /tmp/resolv.conf 2>/dev/null
    fi
    if [ "$pkg_mgr" = "apk" ]; then
        apk del dnsmasq >/dev/null 2>&1 || true
    elif [ "$pkg_mgr" = "opkg" ]; then
        opkg remove dnsmasq --force-depends >/dev/null 2>&1 || true
    fi
    local rc=1
    if pkg_install dnsmasq-full; then
        rc=0
    else
        pkg_install dnsmasq >/dev/null 2>&1 || true
    fi
    rm -f /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
    /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
    return $rc
}

# Stamp cache-busting ?v=<ver> query strings on Web Cockpit HTML and ES module imports.
# Returns non-zero if any sed rewrite fails (e.g. ENOSPC).
stamp_web_assets() {
    local wdir="${1:-/www/wgopilot}"
    local ver="${2:-}"
    [ -d "$wdir" ] || return 1
    case "$ver" in
        ''|*[!a-zA-Z0-9._+-]*) return 1 ;;
    esac
    local _rc=0 _jf="" _base=""
    if [ -f "${wdir}/index.html" ]; then
        sed -i -E \
            -e "s|(cockpit\.css)(\?v=[^\"' ]*)?|\1?v=${ver}|g" \
            -e "s|(app\.js)(\?v=[^\"' ]*)?|\1?v=${ver}|g" \
            "${wdir}/index.html" || _rc=1
    fi
    if [ -f "${wdir}/js/state.js" ]; then
        sed -i -E \
            -e "s|(\./docs\.js)(\?v=[^\"']*)?|\1?v=${ver}|g" \
            "${wdir}/js/state.js" || _rc=1
    fi
    for _jf in "${wdir}/js/"*.js; do
        [ -f "$_jf" ] || continue
        _base="${_jf##*/}"
        [ "$_base" = "docs.js" ] && continue
        sed -i -E \
            -e "s|(from[[:space:]]+['\"])(\./[A-Za-z0-9_-]+\.js)(\?v=[^\"']*)?(['\"])|\1\2?v=${ver}\4|g" \
            -e "s|(import[[:space:]]*\([[:space:]]*['\"])(\./[A-Za-z0-9_-]+\.js)(\?v=[^\"']*)?(['\"])|\1\2?v=${ver}\4|g" \
            -e "s|^([[:space:]]*import[[:space:]]+['\"])(\./[A-Za-z0-9_-]+\.js)(\?v=[^\"']*)?(['\"])|\1\2?v=${ver}\4|g" \
            "$_jf" || _rc=1
    done
    return "$_rc"
}

# Pre-compress Web Cockpit static assets for nginx (or strip .gz on standard uhttpd to save flash)
precompress_web_assets() {
    local wdir="${1:-/www/wgopilot}"
    [ -d "$wdir" ] || return 0
    rm -f "${wdir}/img/wgopilot-crest.png" 2>/dev/null
    if [ -x /usr/sbin/nginx ] && pidof nginx >/dev/null 2>&1 && command -v gzip >/dev/null 2>&1; then
        for _wf in "${wdir}/index.html" "${wdir}/js/"*.js "${wdir}/css/"*.css; do
            [ -f "$_wf" ] && gzip -k -f -9 "$_wf" 2>/dev/null
        done
    else
        rm -f "${wdir}/index.html.gz" "${wdir}/js/"*.gz "${wdir}/css/"*.gz 2>/dev/null
    fi
}

# Query free router flash storage in KB and MB (checks /overlay, /etc, then /)
get_free_flash_kb() {
    local kb=""
    for _mp in /overlay /etc /; do
        [ -d "$_mp" ] || continue
        kb=$({ df -kP "$_mp" 2>/dev/null || df -k "$_mp" 2>/dev/null; } | awk 'NR > 1 && NF >= 4 && $(NF-2) ~ /^[0-9]+$/ { a = $(NF-2) } END { print a }' | tr -dc '0-9')
        [ -n "$kb" ] && break
    done
    echo "${kb:-0}"
}

get_free_flash_mb() {
    local kb=$(get_free_flash_kb)
    echo $(( ${kb:-0} / 1024 ))
}

# Verify sufficient free router flash storage in MB (checks /overlay then /)
check_flash_space_ok() {
    local req_mb="${1:-1}"
    local req_kb=$(( req_mb * 1024 ))
    local free_kb=$(get_free_flash_kb)
    [ "${free_kb:-0}" -ge "$req_kb" ]
}

# Get preferred CLI text editor ('nano' or 'vi')
get_preferred_cli_editor() {
    local pref=$(get_config_value "PREFERRED_EDITOR" "")
    if [ "$pref" = "nano" ] && command -v nano >/dev/null 2>&1; then
        echo "nano"
        return 0
    fi
    if [ "$pref" = "vi" ] && command -v vi >/dev/null 2>&1; then
        echo "vi"
        return 0
    fi
    if command -v vi >/dev/null 2>&1; then
        echo "vi"
    elif command -v nano >/dev/null 2>&1; then
        echo "nano"
    else
        echo "vi"
    fi
}

# Install beginner-friendly nano editor and set as preferred
install_nano_editor() {
    if command -v nano >/dev/null 2>&1; then
        set_config_value "PREFERRED_EDITOR" "nano"
        return 0
    fi
    if ! check_flash_space_ok 1; then
        echo "⚠️ Insufficient flash storage to install nano (< 1MB free)."
        return 1
    fi
    pkg_update
    if pkg_install nano; then
        local pkg_list="${PATH_INSTALLED_PKGS:-/etc/wgopilot/installed_packages.list}"
        mkdir -p "$(dirname "$pkg_list")" 2>/dev/null
        grep -qx "nano" "$pkg_list" 2>/dev/null || echo "nano" >> "$pkg_list"
        set_config_value "PREFERRED_EDITOR" "nano"
        return 0
    fi
    return 1
}

# Uninstall nano editor and revert to standard OpenWrt vi
uninstall_nano_editor() {
    pkg_remove nano >/dev/null 2>&1
    sed -i '/^nano$/d' "${PATH_INSTALLED_PKGS:-/etc/wgopilot/installed_packages.list}" 2>/dev/null
    set_config_value "PREFERRED_EDITOR" "vi"
    return 0
}

# Detect active OpenWrt firewall engine: 'fw4' (nftables, 22.03+) or 'fw3' (iptables, 21.02)
detect_fw_engine() {
    if [ "${1:-}" != "--refresh" ] && [ -n "${_CACHED_FW_ENGINE:-}" ]; then
        printf '%s\n' "$_CACHED_FW_ENGINE"
        return 0
    fi
    if command -v fw4 >/dev/null 2>&1 || nft list tables 2>/dev/null | grep -q 'fw4'; then
        _CACHED_FW_ENGINE="fw4"
    else
        _CACHED_FW_ENGINE="fw3"
    fi
    printf '%s\n' "$_CACHED_FW_ENGINE"
}

# Read outbound WireGuard PresharedKey from Hardware Vault with legacy plaintext config fallback
get_wg_preshared_key() {
    local _psk=""
    if type vault_has_secret >/dev/null 2>&1 && vault_has_secret "wg_preshared_key"; then
        _psk=$(vault_get_secret "wg_preshared_key" 2>/dev/null)
    fi
    [ -z "$_psk" ] && _psk=$(get_config_value "WG_PRESHARED_KEY" "")
    printf '%s' "$_psk"
}

# Write a sensitive UCI option via uci -q batch stdin so secrets never appear on process argv
uci_set_secret_opt() {
    local _us_opt="$1" _us_val="$2"
    [ -z "$_us_opt" ] && return 1
    if [ -z "$_us_val" ]; then
        uci -q delete "$_us_opt" 2>/dev/null || true
        return 0
    fi
    local _us_clean
    _us_clean=$(printf '%s' "$_us_val" | tr -d '\r\n')
    case "$_us_clean" in
        *\'*)
            _us_clean=$(printf '%s' "$_us_clean" | sed "s/'/'\\\\''/g")
            printf "set %s='%s'\n" "$_us_opt" "$_us_clean" | uci -q batch 2>/dev/null
            ;;
        *' '*|*'	'*)
            printf "set %s='%s'\n" "$_us_opt" "$_us_clean" | uci -q batch 2>/dev/null
            ;;
        *)
            printf 'set %s=%s\n' "$_us_opt" "$_us_clean" | uci -q batch 2>/dev/null
            ;;
    esac
}

# Return CLI binary ('awg' for AmneziaWG when installed, else 'wg') for an interface
_wg_bin() {
    local _iface="${1:-${INTERFACE:-wgopilot}}"
    if [ -n "$_iface" ] && [ "$(uci -q get "network.${_iface}.proto" 2>/dev/null)" = "amneziawg" ] && command -v awg >/dev/null 2>&1; then
        printf 'awg'
    else
        printf 'wg'
    fi
}

# Return UCI peer section selector for WireGuard or AmneziaWG interface
get_uci_wg_peer_section() {
    local _iface="${1:-${INTERFACE:-wgopilot}}"
    [ -z "$_iface" ] && return 1
    if [ "$(uci -q get "network.${_iface}.proto" 2>/dev/null)" = "amneziawg" ]; then
        if uci -q get "network.@amneziawg_${_iface}[0]" >/dev/null 2>&1; then
            printf '@amneziawg_%s[0]' "$_iface"
            return 0
        fi
        if uci -q get "network.@wireguard_${_iface}[0]" >/dev/null 2>&1; then
            printf '@wireguard_%s[0]' "$_iface"
            return 0
        fi
        printf '@amneziawg_%s[0]' "$_iface"
        return 1
    fi
    if uci -q get "network.@wireguard_${_iface}[0]" >/dev/null 2>&1; then
        printf '@wireguard_%s[0]' "$_iface"
        return 0
    fi
    if uci -q get "network.@amneziawg_${_iface}[0]" >/dev/null 2>&1; then
        printf '@amneziawg_%s[0]' "$_iface"
        return 0
    fi
    printf '@wireguard_%s[0]' "$_iface"
    return 1
}

# Read UCI peer/interface option with @wireguard_<iface>[0] and @amneziawg_<iface>[0] fallbacks
get_uci_wg_peer_opt() {
    local _iface="$1" _opt="$2" _v=""
    [ -z "$_iface" ] || [ -z "$_opt" ] && return 1
    _v=$(uci -q get "network.${_iface}.${_opt}" 2>/dev/null)
    if [ "$(uci -q get "network.${_iface}.proto" 2>/dev/null)" = "amneziawg" ]; then
        [ -z "$_v" ] && _v=$(uci -q get "network.@amneziawg_${_iface}[0].${_opt}" 2>/dev/null)
        [ -z "$_v" ] && _v=$(uci -q get "network.@wireguard_${_iface}[0].${_opt}" 2>/dev/null)
    else
        [ -z "$_v" ] && _v=$(uci -q get "network.@wireguard_${_iface}[0].${_opt}" 2>/dev/null)
        [ -z "$_v" ] && _v=$(uci -q get "network.@amneziawg_${_iface}[0].${_opt}" 2>/dev/null)
    fi
    printf '%s' "$_v"
}

# ==============================================================================
# Process Concurrency Lock Utilities (PID-Aware + 180s Max-Age TTL Recovery)
# ==============================================================================

[ -z "${PATH_TX_JOURNAL:-}" ] && PATH_TX_JOURNAL="/etc/wgopilot/.tx_journal"
[ -z "${DIR_GOOD_SHADOW:-}" ] && DIR_GOOD_SHADOW="/etc/wgopilot/.shadow_good"
LOCK_MAX_TTL_SEC=180

# 0-fork real PID of the current (sub)shell; avoids $$ returning parent PID in async `( ... ) &` subshells.
# Sets _WGP_SELF_PID directly (never invoke inside `$(...)`, which forks an ephemeral PID).
_wgp_self_pid() {
    local _sp=""
    [ -r /proc/self/stat ] && read -r _sp _ < /proc/self/stat 2>/dev/null || true
    case "$_sp" in ''|*[!0-9]*) _sp="$$" ;; esac
    _WGP_SELF_PID="$_sp"
}

# Return monotonic uptime integer seconds from /proc/uptime (empty if unavailable)
_wgp_uptime_sec() {
    local _up=""
    if [ -r /proc/uptime ]; then
        read -r _up _ < /proc/uptime 2>/dev/null || true
        _up="${_up%%.*}"
        case "$_up" in
            ''|*[!0-9]*) _up="" ;;
        esac
    fi
    printf '%s' "$_up"
}

# Compute lock age in seconds preferring monotonic /proc/uptime stored in <up_file>, falling back to wall-clock mtime
_wgp_lock_age_sec() {
    local _target="${1:-}" _up_file="${2:-}" _cur_up="" _rec_up="" _now="" _mt=""
    if [ -n "$_up_file" ] && [ -f "$_up_file" ]; then
        _cur_up=$(_wgp_uptime_sec)
        read -r _rec_up < "$_up_file" 2>/dev/null || true
        _rec_up=$(printf '%s' "$_rec_up" | tr -dc '0-9')
        if [ -n "$_cur_up" ] && [ -n "$_rec_up" ] && [ "$_cur_up" -ge "$_rec_up" ] 2>/dev/null; then
            printf '%s' "$((_cur_up - _rec_up))"
            return 0
        fi
    fi
    if [ -n "$_target" ] && [ -e "$_target" ]; then
        _now=$(date +%s 2>/dev/null | tr -dc '0-9')
        _mt=$(wgp_file_mtime "$_target")
        if [ -n "$_now" ] && [ -n "$_mt" ] && [ "$_now" -ge "$_mt" ] 2>/dev/null; then
            printf '%s' "$((_now - _mt))"
            return 0
        fi
    fi
    return 1
}

is_wgopilot_locked() {
    local lock_pid="" lock_f="" _age=""
    if [ -f "${LOCKFILE}.d/pid" ]; then
        lock_f="${LOCKFILE}.d/pid"
        read -r lock_pid < "$lock_f" 2>/dev/null
        lock_pid=$(printf '%s' "$lock_pid" | tr -dc '0-9')
        if [ -z "$lock_pid" ]; then
            if [ -f "${LOCKFILE}.d/rpcd_prelock" ]; then
                _age=$(_wgp_lock_age_sec "${LOCKFILE}.d/rpcd_prelock" "${LOCKFILE}.d/up")
                if [ -n "$_age" ] && [ "$_age" -lt 15 ] 2>/dev/null; then
                    return 0
                fi
            else
                _age=$(_wgp_lock_age_sec "$lock_f" "${LOCKFILE}.d/up")
                if [ -n "$_age" ] && [ "$_age" -lt 5 ] 2>/dev/null; then
                    return 0
                fi
            fi
        fi
    elif [ -d "${LOCKFILE}.d" ]; then
        if [ -f "${LOCKFILE}.d/rpcd_prelock" ]; then
            _age=$(_wgp_lock_age_sec "${LOCKFILE}.d/rpcd_prelock" "${LOCKFILE}.d/up")
            if [ -n "$_age" ] && [ "$_age" -lt 15 ] 2>/dev/null; then
                return 0
            fi
            rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
            return 1
        fi
        _age=$(_wgp_lock_age_sec "${LOCKFILE}.d" "${LOCKFILE}.d/up")
        if [ -n "$_age" ] && [ "$_age" -lt 5 ] 2>/dev/null; then
            return 0
        fi
        rm -rf "${LOCKFILE}.d" 2>/dev/null
        return 1
    elif [ -f "$LOCKFILE" ]; then
        lock_f="$LOCKFILE"
        read -r lock_pid < "$LOCKFILE" 2>/dev/null
        lock_pid=$(printf '%s' "$lock_pid" | tr -dc '0-9')
    else
        return 1
    fi
    if [ -n "$lock_pid" ]; then
        if kill -0 "$lock_pid" 2>/dev/null; then
            _age=$(_wgp_lock_age_sec "$lock_f" "${LOCKFILE}.d/up")
            if [ -n "$_age" ] && [ "$_age" -gt "${LOCK_MAX_TTL_SEC:-180}" ] 2>/dev/null; then
                _wgp_self_pid
                [ "$lock_pid" != "$_WGP_SELF_PID" ] && { kill -TERM "$lock_pid" 2>/dev/null; sleep 1; kill -KILL "$lock_pid" 2>/dev/null; } || true
                rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
                return 1
            fi
            return 0
        fi
        rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
        return 1
    fi
    rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
    return 1
}

# Write-Ahead Non-Sensitive Transaction Journal (Zero secrets/IPs/keys stored)
begin_wgopilot_tx() {
    local tx_name=$(printf '%s' "${1:-state_change}" | tr -cd 'a-zA-Z0-9_-')
    local old_u=$(umask)
    umask 077
    mkdir -p /etc/wgopilot 2>/dev/null
    chmod 700 /etc/wgopilot 2>/dev/null
    printf 'TX=%s TS=%s PID=%s\n' "$tx_name" "$(date +%s 2>/dev/null || echo 0)" "$$" > "${PATH_TX_JOURNAL}.tmp.$$" 2>/dev/null
    chmod 600 "${PATH_TX_JOURNAL}.tmp.$$" 2>/dev/null
    sync 2>/dev/null || true
    mv -f "${PATH_TX_JOURNAL}.tmp.$$" "$PATH_TX_JOURNAL" 2>/dev/null
    umask "$old_u"
}

end_wgopilot_tx() {
    if [ -f "$PATH_TX_JOURNAL" ]; then
        rm -f "$PATH_TX_JOURNAL" "${PATH_TX_JOURNAL}.tmp."* 2>/dev/null
        sync 2>/dev/null || true
    fi
}

_get_good_shadow_path() {
    local f="$1"
    case "$f" in
        "/etc/wgopilot.conf"|*/wgopilot.conf) echo "${DIR_GOOD_SHADOW}/wgopilot.conf.good" ;;
        "/etc/wgopilot_domains.conf"|*/wgopilot_domains.conf) echo "${DIR_GOOD_SHADOW}/wgopilot_domains.conf.good" ;;
        "/etc/wgopilot_devices.conf"|*/wgopilot_devices.conf) echo "${DIR_GOOD_SHADOW}/wgopilot_devices.conf.good" ;;
        "/etc/wgopilot_devices_blocked.conf"|*/wgopilot_devices_blocked.conf) echo "${DIR_GOOD_SHADOW}/wgopilot_devices_blocked.conf.good" ;;
        "/etc/wgopilot_devices_strict.conf"|*/wgopilot_devices_strict.conf) echo "${DIR_GOOD_SHADOW}/wgopilot_devices_strict.conf.good" ;;
        "/etc/wgopilot_links.conf"|*/wgopilot_links.conf) echo "${DIR_GOOD_SHADOW}/wgopilot_links.conf.good" ;;
        *) echo "" ;;
    esac
}

is_conf_file_healthy() {
    local f="${1:-$CONF_FILE}"
    local live_f="${2:-}"
    [ -f "$f" ] && [ -s "$f" ] || return 1
    local _bad_ctl
    _bad_ctl=$(LC_ALL=C tr -dc '\000-\010\013\014\016-\037\177' < "$f" 2>/dev/null | wc -c | tr -dc '0-9')
    [ "${_bad_ctl:-1}" = "0" ] || return 1
    case "$f" in
        "$CONF_FILE"|"$CONF_FILE".tmp.*|*/wgopilot.conf|*/wgopilot.conf.*)
            [ -s "$f" ] || return 1
            case "$f" in
                *.tmp.*)
                    [ -z "$live_f" ] && live_f="${f%.tmp.*}"
                    if [ -f "$live_f" ] && grep -qE '^PROVIDER=' "$live_f" 2>/dev/null; then
                        grep -qE '^PROVIDER=' "$f" 2>/dev/null || return 1
                    fi
                    ;;
                *)
                    grep -qE '^PROVIDER=' "$f" 2>/dev/null || return 1
                    ;;
            esac
            ;;
    esac
    return 0
}

CURRENT_CONFIG_SCHEMA_VERSION="2"

_reap_dead_tmp_files() {
    local _f _pid
    for _f in "$@"; do
        [ -f "$_f" ] || continue
        _pid="${_f##*.}"
        case "$_pid" in
            *[!0-9]*|"") ;;
            *)
                if [ "$_pid" != "$$" ] && [ -d "/proc/$_pid" ]; then
                    continue
                fi
                ;;
        esac
        rm -f "$_f" 2>/dev/null
    done
}

ensure_flash_headroom() {
    local min_kb="${1:-64}"
    local free_kb=$(get_free_flash_kb)
    [ -z "$free_kb" ] && return 0
    if [ "$free_kb" -lt 256 ] 2>/dev/null; then
        _reap_dead_tmp_files /etc/wgopilot*.tmp.* /etc/wgopilot/.*.tmp.* /etc/wgopilot/.shadow_good/*.tmp.*
        if [ -d "${DIR_BACKUPS:-/etc/wgopilot/backups}" ]; then
            ls -1t "${DIR_BACKUPS:-/etc/wgopilot/backups}"/*.bak 2>/dev/null | tail -n +3 | xargs rm -f 2>/dev/null || true
            ls -1t "${DIR_BACKUPS:-/etc/wgopilot/backups}"/*.tar.gz 2>/dev/null | tail -n +3 | xargs rm -f 2>/dev/null || true
        fi
        sync 2>/dev/null || true
        free_kb=$(get_free_flash_kb)
    fi
    [ -n "$free_kb" ] && [ "$free_kb" -lt "$min_kb" ] 2>/dev/null && return 1
    return 0
}

ensure_clock_synced_for_handshake() {
    local c_mode="${CLOCK_SYNC_MODE:-auto_https}"
    if [ -f "${CONF_FILE:-/etc/wgopilot.conf}" ] && [ -z "${CLOCK_SYNC_MODE:-}" ]; then
        c_mode=$(grep '^CLOCK_SYNC_MODE=' "${CONF_FILE:-/etc/wgopilot.conf}" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d ' "\r\n')
        c_mode="${c_mode:-auto_https}"
    fi
    if [ "$c_mode" = "off" ]; then
        return 0
    fi
    if [ "$c_mode" = "ntp_only" ]; then
        local _yr=$(date +%Y 2>/dev/null || echo 1970)
        if [ "${_yr:-1970}" -lt 2026 ] 2>/dev/null; then
            /etc/init.d/sysntpd restart >/dev/null 2>&1 &
        fi
        return 0
    fi
    local cur_yr
    cur_yr=$(date +%Y 2>/dev/null || echo 1970)
    if [ -f /tmp/wgopilot_clock_sync.ts ] && [ "${cur_yr:-1970}" -ge 2026 ] 2>/dev/null; then
        return 0
    fi
    local hdr="" epoch=""
    if command -v curl >/dev/null 2>&1; then
        hdr=$(curl -sI -m 3 "http://${PING_PROBE_TARGET:-1.1.1.1}" 2>/dev/null | grep -i '^Date:' | head -n 1)
        [ -z "$hdr" ] && hdr=$(curl -sI -m 3 http://captive.apple.com 2>/dev/null | grep -i '^Date:' | head -n 1)
    elif command -v uclient-fetch >/dev/null 2>&1; then
        hdr=$(uclient-fetch -q -T 3 -s "http://${PING_PROBE_TARGET:-1.1.1.1}" 2>&1 | grep -i '^Date:' | head -n 1)
    fi
    if [ -n "$hdr" ]; then
        epoch=$(echo "$hdr" | awk '
            BEGIN {
                m["Jan"]=1; m["Feb"]=2; m["Mar"]=3; m["Apr"]=4; m["May"]=5; m["Jun"]=6;
                m["Jul"]=7; m["Aug"]=8; m["Sep"]=9; m["Oct"]=10; m["Nov"]=11; m["Dec"]=12;
            }
            {
                day=$3; mon=m[$4]; yr=$5; split($6,t,":");
                if (yr >= 2026 && mon >= 1 && mon <= 12) {
                    printf "%04d-%02d-%02d %02d:%02d:%02d\n", yr, mon, day, t[1], t[2], t[3];
                }
            }
        ' 2>/dev/null)
        if [ -n "$epoch" ]; then
            date -u -s "$epoch" >/dev/null 2>&1
            [ -f "${LOCKFILE:-/tmp/wgopilot.lock}.d/pid" ] && touch "${LOCKFILE:-/tmp/wgopilot.lock}.d/pid" "${LOCKFILE:-/tmp/wgopilot.lock}.d" 2>/dev/null || true
            [ -f "${LOCKFILE:-/tmp/wgopilot.lock}" ] && touch "${LOCKFILE:-/tmp/wgopilot.lock}" 2>/dev/null || true
            /etc/init.d/sysntpd restart >/dev/null 2>&1 &
            date +%s > /tmp/wgopilot_clock_sync.ts 2>/dev/null
            command -v logger >/dev/null 2>&1 && logger -t wgopilot "Synchronized system UTC clock via HTTP Date header ($epoch UTC) for WireGuard TAI64N & TLS" 2>/dev/null
            return 0
        fi
    fi
    return 1
}

# Verify whether router system clock is realistic (year >= 2026 and low skew)
is_clock_sane() {
    local cur_yr
    cur_yr=$(date +%Y 2>/dev/null || echo 1970)
    [ "$cur_yr" -ge 2026 ] 2>/dev/null || return 1
    if command -v get_clock_skew_seconds >/dev/null 2>&1; then
        local skew
        skew=$(get_clock_skew_seconds 2>/dev/null | head -n1 | tr -d '\r\n ')
        [ -z "$skew" ] && skew="-1"
        if [ "$skew" -ge 0 ] 2>/dev/null && [ "$skew" -ge 60 ] 2>/dev/null; then
            return 1
        fi
    fi
    return 0
}

# List available automated VPN providers (canonical order first, then any additional *.sh alphabetically)
list_available_providers() {
    local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
    [ -d "$pdir" ] || return 0
    local out="" _cp _ps _bn _extras=""
    for _cp in nordvpn surfshark mullvad protonvpn pia; do
        if [ -f "${pdir}/${_cp}.sh" ]; then
            out="${out:+${out} }${_cp}"
        fi
    done
    for _ps in "${pdir}"/*.sh; do
        [ -f "$_ps" ] || continue
        _bn=$(basename "$_ps" .sh)
        case "$_bn" in
            custom|nordvpn|surfshark|mullvad|protonvpn|pia) continue ;;
            ''|*[!a-zA-Z0-9_-]*) continue ;;
        esac
        _extras="${_extras:+${_extras} }${_bn}"
    done
    if [ -n "$_extras" ]; then
        for _bn in $(printf '%s\n' $_extras | sort); do
            out="${out:+${out} }${_bn}"
        done
    fi
    [ -n "$out" ] && printf '%s\n' "$out"
}

# Query a single capability/metadata field from a provider adapter with clean fallback
# Usage: provider_cap "$prov" "$cmd" "$fallback" [extra_arg]
_wgp_parse_static_provider_var() {
    local _pfile="$1" _vname="$2" _line="" _val="" _found=0
    while IFS= read -r _line || [ -n "$_line" ]; do
        _line="${_line%"$_CR"}"
        case "$_line" in
            "${_vname}="*)
                _val="${_line#*=}"
                case "$_val" in
                    \"*\") _val="${_val#\"}"; _val="${_val%\"}" ;;
                    \'*\') _val="${_val#\'}"; _val="${_val%\'}" ;;
                esac
                _found=1
                ;;
        esac
    done < "$_pfile"
    [ "$_found" -eq 1 ] || return 1
    printf '%s' "$_val"
    return 0
}

provider_cap() {
    local raw_p="${1:-}"
    local cmd="${2:-}"
    local fallback="${3:-}"
    local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
    local p
    p=$(printf '%s' "$raw_p" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    if [ "${_WGP_PCAP_DIR:-}" != "$pdir" ]; then
        _WGP_PCAP_DIR="$pdir"
        _WGP_PCAP_CACHE=""
        _WGP_ALL_PROV_DNS=""
        _WGP_ALL_PROV_DNS_LOADED=0
    fi
    local _can_cache=0 _ckey="" _static_var="" _static_def=""
    if [ $# -le 3 ] && [ -n "$p" ] && [ -n "$cmd" ]; then
        case "$cmd" in
            supports_pools)           _can_cache=1; _static_var="PROVIDER_SUPPORTS_POOLS"; _static_def="0" ;;
            supports_tokens)          _can_cache=1; _static_var="PROVIDER_SUPPORTS_TOKENS"; _static_def="0" ;;
            supports_port_forwarding) _can_cache=1; _static_var="PROVIDER_SUPPORTS_PF"; _static_def="0" ;;
            supports_openvpn)         _can_cache=1; _static_var="PROVIDER_SUPPORTS_OPENVPN"; _static_def="1" ;;
            needs_key_registration)   _can_cache=1; _static_var="PROVIDER_NEEDS_KEY_REG"; _static_def="0" ;;
            get_country_arg_type)     _can_cache=1; _static_var="PROVIDER_COUNTRY_ARG_TYPE"; _static_def="iso" ;;
            get_domain_pattern)       _can_cache=1; _static_var="PROVIDER_DOMAIN_PATTERN"; _static_def="" ;;
            get_pool_domain_pattern)  _can_cache=1; _static_var="PROVIDER_POOL_DOMAIN_PATTERN"; _static_def="" ;;
            get_probe_host)           _can_cache=1; _static_var="PROVIDER_PROBE_HOST"; _static_def="" ;;
            get_extra_known_dns)      _can_cache=1; _static_var="PROVIDER_EXTRA_KNOWN_DNS"; _static_def="" ;;
            get_cache_prefix|get_default_dns|get_default_port|get_default_client_ip|get_default_client_ipv6|get_isp_dns_pattern|get_deal_slug)
                _can_cache=1 ;;
        esac
    fi
    local out="" _cached_hit=0
    if [ "$_can_cache" -eq 1 ]; then
        _ckey="${p}:${cmd}"
        case "${_WGP_PCAP_CACHE:-}" in
            *"|${_ckey}="*)
                local _rest="${_WGP_PCAP_CACHE#*"|${_ckey}="}"
                out="${_rest%%|*}"
                [ "$out" = "__EMPTY__" ] && out=""
                _cached_hit=1
                ;;
        esac
    fi
    if [ "$_cached_hit" -eq 0 ] && [ -n "$p" ] && [ -n "$cmd" ] && [ -f "${pdir}/${p}.sh" ]; then
        local _got_static=0
        if [ -n "$_static_var" ]; then
            if out=$(_wgp_parse_static_provider_var "${pdir}/${p}.sh" "$_static_var"); then
                _got_static=1
            elif grep -q '^[[:space:]]*provider_dispatch' "${pdir}/${p}.sh" 2>/dev/null; then
                out="$_static_def"
                _got_static=1
            fi
        elif [ "$cmd" = "get_cache_prefix" ]; then
            if out=$(_wgp_parse_static_provider_var "${pdir}/${p}.sh" "PROVIDER_CACHE_PREFIX") && [ -n "$out" ]; then
                _got_static=1
            fi
        elif [ "$cmd" = "get_isp_dns_pattern" ]; then
            if out=$(_wgp_parse_static_provider_var "${pdir}/${p}.sh" "PROVIDER_ISP_DNS_PATTERN") && [ -n "$out" ]; then
                _got_static=1
            fi
        fi
        if [ "$_got_static" -eq 0 ]; then
            if [ $# -ge 4 ]; then
                out=$(sh "${pdir}/${p}.sh" "$cmd" "$4" 2>/dev/null | tr -d '\r') || out=""
            else
                out=$(sh "${pdir}/${p}.sh" "$cmd" 2>/dev/null | tr -d '\r') || out=""
            fi
            case "$out" in
                *"Provider API Adapter"*|*"Usage: "*"["*"|"*) out="" ;;
            esac
        fi
        if [ "$_can_cache" -eq 1 ]; then
            case "$out" in
                *"|"*|*"
"*) ;;
                *) _WGP_PCAP_CACHE="${_WGP_PCAP_CACHE}|${_ckey}=${out:-__EMPTY__}|" ;;
            esac
        fi
    fi
    if [ -n "$out" ]; then
        printf '%s\n' "$out"
    elif [ -n "$fallback" ]; then
        printf '%s\n' "$fallback"
    fi
}

provider_supports_pools() {
    local p=""
    if [ $# -gt 0 ]; then
        p="$1"
    else
        load_config
        p="${PROVIDER:-nordvpn}"
    fi
    [ -n "$p" ] || return 1
    [ "$(provider_cap "$p" supports_pools "0")" = "1" ] && return 0
    return 1
}

migrate_config_schema() {
    local f="${1:-$CONF_FILE}"
    [ -f "$f" ] || return 0
    local cur_ver
    cur_ver=$(grep '^CONFIG_SCHEMA_VERSION=' "$f" 2>/dev/null | tail -n1 | cut -d'=' -f2 | tr -dc '0-9')
    [ "${cur_ver:-0}" = "$CURRENT_CONFIG_SCHEMA_VERSION" ] && return 0

    local p_val gm_val rm_val sg_val
    p_val=$(grep '^PROVIDER=' "$f" 2>/dev/null | tail -n1 | cut -d'=' -f2 | tr -d '\r"'\'' ' | tr 'A-Z' 'a-z')
    gm_val=$(grep '^GATE_SELECT=' "$f" 2>/dev/null | tail -n1 | cut -d'=' -f2 | tr -d '\r"'\'' ' | tr 'A-Z' 'a-z')
    rm_val=$(grep '^ROTATE_MODE=' "$f" 2>/dev/null | tail -n1 | cut -d'=' -f2 | tr -d '\r"'\'' ' | tr 'A-Z' 'a-z')
    sg_val=$(grep '^SERVER_GROUP=' "$f" 2>/dev/null | tail -n1 | cut -d'=' -f2 | tr -d '\r"'\'' ' | tr 'A-Z' 'a-z')

    if ! provider_supports_pools "$p_val"; then
        [ "$gm_val" = "pool" ] && set_config_value "GATE_SELECT" "server" "$f"
        [ "$rm_val" = "pool" ] && set_config_value "ROTATE_MODE" "city" "$f"
    fi
    case "$sg_val" in
        onion_over_vpn|tor) set_config_value "SERVER_GROUP" "onion" "$f" ;;
        dedicated_ip) set_config_value "SERVER_GROUP" "dedicated" "$f" ;;
        static_ip) set_config_value "SERVER_GROUP" "static" "$f" ;;
        double|multihop) set_config_value "SERVER_GROUP" "double_vpn" "$f" ;;
        ""|standard|p2p|double_vpn|onion|dedicated|static|port_forward|streaming) ;;
        *) set_config_value "SERVER_GROUP" "standard" "$f" ;;
    esac
    set_config_value "CONFIG_SCHEMA_VERSION" "$CURRENT_CONFIG_SCHEMA_VERSION" "$f"
    return 0
}

sync_good_shadow_file() {
    local f="${1:-$CONF_FILE}"
    local verified="${2:-0}"
    local sh_path=$(_get_good_shadow_path "$f")
    [ -z "$sh_path" ] && return 0
    if [ "$f" != "/etc/wgopilot.conf" ] && [ ! -f "$f" ]; then
        rm -f "$sh_path" 2>/dev/null
        return 0
    fi
    if [ "$verified" != "--verified" ] && [ "$verified" != "1" ]; then
        is_conf_file_healthy "$f" || return 1
    fi
    local old_u=$(umask)
    umask 077
    mkdir -p "$DIR_GOOD_SHADOW" 2>/dev/null
    chmod 700 /etc/wgopilot "$DIR_GOOD_SHADOW" 2>/dev/null
    if ! cmp -s "$f" "$sh_path" 2>/dev/null; then
        if cp -f "$f" "${sh_path}.tmp.$$" 2>/dev/null && \
           chmod 600 "${sh_path}.tmp.$$" 2>/dev/null; then
            if [ "$verified" != "--verified" ] && [ "$verified" != "1" ]; then
                sync 2>/dev/null || true
            fi
            mv -f "${sh_path}.tmp.$$" "$sh_path" 2>/dev/null
        fi
    fi
    _reap_dead_tmp_files "${sh_path}.tmp."*
    umask "$old_u"
    return 0
}

restore_good_shadow_if_corrupted() {
    local f="${1:-$CONF_FILE}"
    local sh_path=$(_get_good_shadow_path "$f")
    [ -z "$sh_path" ] && return 1
    if ! is_conf_file_healthy "$f" && is_conf_file_healthy "$sh_path"; then
        local old_u=$(umask)
        umask 077
        cp -f "$sh_path" "${f}.tmp.$$" 2>/dev/null && \
        chmod 600 "${f}.tmp.$$" 2>/dev/null && \
        sync 2>/dev/null && \
        mv -f "${f}.tmp.$$" "$f" 2>/dev/null
        _reap_dead_tmp_files "${f}.tmp."*
        umask "$old_u"
        command -v logger >/dev/null 2>&1 && logger -t wgopilot "Self-healed corrupted $(basename "$f") from verified shadow backup" 2>/dev/null
        return 0
    fi
    return 1
}

_wgp_write_lock_meta() {
    local _reason="${1:-}" _up="" _old_u
    _wgp_self_pid
    _old_u=$(umask)
    umask 077
    chmod 700 "${LOCKFILE}.d" 2>/dev/null || true
    printf '%s\n' "$_WGP_SELF_PID" > "${LOCKFILE}.d/pid" 2>/dev/null
    _up=$(_wgp_uptime_sec)
    [ -n "$_up" ] && printf '%s\n' "$_up" > "${LOCKFILE}.d/up" 2>/dev/null
    [ -n "$_reason" ] && printf '%s\n' "$_reason" > "${LOCKFILE}.d/reason" 2>/dev/null
    printf '%s\n' "$_WGP_SELF_PID" > "$LOCKFILE" 2>/dev/null
    umask "$_old_u"
    _WGOPILOT_LOCK_ACQUIRED=1
}

acquire_wgopilot_lock() {
    local _reason="${1:-}"
    local _wait_sec="${2:-0}"
    case "$_reason" in
        ''|*[!0-9]*) ;;
        *) _wait_sec="$_reason"; _reason="" ;;
    esac
    case "$_wait_sec" in
        ''|*[!0-9]*) _wait_sec=0 ;;
    esac

    local _elapsed=0 _old_u
    _wgp_self_pid
    while true; do
        _old_u=$(umask)
        umask 077
        if mkdir "${LOCKFILE}.d" 2>/dev/null; then
            umask "$_old_u"
            _wgp_write_lock_meta "$_reason"
            return 0
        fi
        umask "$_old_u"
        if [ -f "${LOCKFILE}.d/rpcd_prelock" ] && [ ! -f "${LOCKFILE}.d/pid" ]; then
            if mv "${LOCKFILE}.d/rpcd_prelock" "${LOCKFILE}.d/.claim.${_WGP_SELF_PID}" 2>/dev/null; then
                rm -f "${LOCKFILE}.d/.claim.${_WGP_SELF_PID}" 2>/dev/null
                _wgp_write_lock_meta "$_reason"
                return 0
            fi
        fi
        if ! is_wgopilot_locked; then
            _old_u=$(umask)
            umask 077
            if mkdir "${LOCKFILE}.d" 2>/dev/null; then
                umask "$_old_u"
                _wgp_write_lock_meta "$_reason"
                return 0
            fi
            umask "$_old_u"
        fi
        if [ "$_elapsed" -ge "$_wait_sec" ]; then
            return 1
        fi
        sleep 1
        _elapsed=$((_elapsed + 1))
    done
}

release_wgopilot_lock() {
    local lock_pid="" _age=""
    if [ -f "${LOCKFILE}.d/pid" ]; then
        read -r lock_pid < "${LOCKFILE}.d/pid" 2>/dev/null
    elif [ -f "$LOCKFILE" ]; then
        read -r lock_pid < "$LOCKFILE" 2>/dev/null
    fi
    lock_pid=$(printf '%s' "$lock_pid" | tr -dc '0-9')
    if [ -z "$lock_pid" ]; then
        # Refuse to delete an empty-pid lock if rpcd_prelock is present or the lock dir is < 5s old
        [ -f "${LOCKFILE}.d/rpcd_prelock" ] && return 0
        if [ -d "${LOCKFILE}.d" ]; then
            _age=$(_wgp_lock_age_sec "${LOCKFILE}.d" "${LOCKFILE}.d/up")
            if [ -n "$_age" ] && [ "$_age" -lt 5 ] 2>/dev/null; then
                return 0
            fi
        fi
        rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
        _WGOPILOT_LOCK_ACQUIRED=0
    else
        _wgp_self_pid
        if [ "$lock_pid" = "$_WGP_SELF_PID" ] || ! kill -0 "$lock_pid" 2>/dev/null; then
            rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
            [ "$lock_pid" = "$_WGP_SELF_PID" ] && _WGOPILOT_LOCK_ACQUIRED=0
        fi
    fi
}

# Portable POSIX atomic file lock using mkdir (0700) + stale-PID reaping.
# Usage: acquire_file_lock "<name>" [wait_sec]  &&  ...  &&  release_file_lock "<name>"
acquire_file_lock() {
    local _raw_name="${1:-default}"
    local _wait_sec="${2:-5}"
    local _name _lock_dir _reap_dir _old_u _lpid _depth _cur_pid _age _up
    local _use_usleep=0 _iter=0 _max_iter=0 _did_reap=0

    _name=$(printf '%s' "$_raw_name" | tr -cd 'a-zA-Z0-9_.-')
    [ -z "$_name" ] && _name="default"
    case "$_wait_sec" in
        ''|*[!0-9]*) _wait_sec=5 ;;
    esac
    _lock_dir="/tmp/wgopilot_flock_${_name}.lock.d"
    _reap_dir="${_lock_dir}.reap"
    _wgp_self_pid

    if command -v usleep >/dev/null 2>&1; then
        _use_usleep=1
        _max_iter=$((_wait_sec * 5))
    else
        _max_iter="$_wait_sec"
    fi

    while true; do
        _old_u=$(umask)
        umask 077
        if mkdir "$_lock_dir" 2>/dev/null; then
            chmod 700 "$_lock_dir" 2>/dev/null || true
            printf '%s\n' "$_WGP_SELF_PID" > "${_lock_dir}/pid" 2>/dev/null
            printf '1\n' > "${_lock_dir}/depth" 2>/dev/null
            _up=$(_wgp_uptime_sec)
            [ -n "$_up" ] && printf '%s\n' "$_up" > "${_lock_dir}/up" 2>/dev/null
            chmod 600 "${_lock_dir}/pid" "${_lock_dir}/depth" 2>/dev/null || true
            [ -f "${_lock_dir}/up" ] && chmod 600 "${_lock_dir}/up" 2>/dev/null || true
            umask "$_old_u"
            return 0
        fi
        umask "$_old_u"

        _lpid=""
        [ -f "${_lock_dir}/pid" ] && read -r _lpid < "${_lock_dir}/pid" 2>/dev/null
        _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
        if [ -n "$_lpid" ] && [ "$_lpid" = "$_WGP_SELF_PID" ]; then
            _depth=1
            if [ -f "${_lock_dir}/depth" ]; then
                _depth=$(tr -dc '0-9' < "${_lock_dir}/depth" 2>/dev/null)
                _depth=${_depth:-1}
            fi
            _old_u=$(umask)
            umask 077
            printf '%s\n' "$((_depth + 1))" > "${_lock_dir}/depth" 2>/dev/null
            chmod 600 "${_lock_dir}/depth" 2>/dev/null || true
            umask "$_old_u"
            return 0
        fi

        _did_reap=0
        if mkdir "$_reap_dir" 2>/dev/null; then
            _up=$(_wgp_uptime_sec)
            [ -n "$_up" ] && printf '%s\n' "$_up" > "${_reap_dir}/up" 2>/dev/null
            _cur_pid=""
            [ -f "${_lock_dir}/pid" ] && read -r _cur_pid < "${_lock_dir}/pid" 2>/dev/null
            _cur_pid=$(printf '%s' "$_cur_pid" | tr -dc '0-9')
            if [ -n "$_cur_pid" ]; then
                if [ "$_cur_pid" != "$_WGP_SELF_PID" ] && ! kill -0 "$_cur_pid" 2>/dev/null; then
                    rm -rf "$_lock_dir" 2>/dev/null
                    _did_reap=1
                fi
            elif [ -d "$_lock_dir" ]; then
                _age=$(_wgp_lock_age_sec "$_lock_dir" "${_lock_dir}/up")
                if [ -n "$_age" ] && [ "$_age" -ge 5 ] 2>/dev/null; then
                    rm -rf "$_lock_dir" 2>/dev/null
                    _did_reap=1
                fi
            fi
            rm -rf "$_reap_dir" 2>/dev/null
        elif [ -d "$_reap_dir" ]; then
            _age=$(_wgp_lock_age_sec "$_reap_dir" "${_reap_dir}/up")
            if [ -n "$_age" ] && [ "$_age" -ge 10 ] 2>/dev/null; then
                rm -rf "$_reap_dir" 2>/dev/null
            fi
        fi

        [ "$_did_reap" -eq 1 ] && continue

        if [ "$_iter" -ge "$_max_iter" ]; then
            return 1
        fi
        _iter=$((_iter + 1))
        if [ "$_use_usleep" -eq 1 ]; then
            usleep 200000 2>/dev/null || sleep 1
        else
            sleep 1
        fi
    done
}

release_file_lock() {
    local _raw_name="${1:-default}"
    local _name _lock_dir _lpid _depth
    _name=$(printf '%s' "$_raw_name" | tr -cd 'a-zA-Z0-9_.-')
    [ -z "$_name" ] && _name="default"
    _lock_dir="/tmp/wgopilot_flock_${_name}.lock.d"
    [ -d "$_lock_dir" ] || return 0
    _lpid=""
    [ -f "${_lock_dir}/pid" ] && read -r _lpid < "${_lock_dir}/pid" 2>/dev/null
    _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
    _wgp_self_pid
    if [ -n "$_lpid" ] && [ "$_lpid" = "$_WGP_SELF_PID" ]; then
        _depth=1
        if [ -f "${_lock_dir}/depth" ]; then
            _depth=$(tr -dc '0-9' < "${_lock_dir}/depth" 2>/dev/null)
            _depth=${_depth:-1}
        fi
        if [ "$_depth" -gt 1 ] 2>/dev/null; then
            printf '%s\n' "$((_depth - 1))" > "${_lock_dir}/depth" 2>/dev/null
            return 0
        fi
        rm -rf "$_lock_dir" 2>/dev/null
    fi
    return 0
}

# Atomically write contents of <src_file> to <dest_file> with exact <mode> (same-FS rename)
_wgp_atomic_write_from_file() {
    local _src="${1:-}" _dest="${2:-}" _mode="${3:-600}"
    [ -f "$_src" ] && [ -n "$_dest" ] || return 1
    local _dest_dir
    _dest_dir=$(dirname "$_dest")
    mkdir -p "$_dest_dir" 2>/dev/null || return 1
    local _stage="${_dest}.tmp.$$"
    local _old_u
    _old_u=$(umask)
    umask 077
    if ! cp -f "$_src" "$_stage" 2>/dev/null; then
        umask "$_old_u"
        rm -f "$_stage" 2>/dev/null
        return 1
    fi
    chmod "$_mode" "$_stage" 2>/dev/null || true
    umask "$_old_u"
    if ! mv -f "$_stage" "$_dest" 2>/dev/null; then
        rm -f "$_stage" 2>/dev/null
        return 1
    fi
    chmod "$_mode" "$_dest" 2>/dev/null || true
    return 0
}

_wgp_edit_restore_traps() {
    local _saved="${1:-}"
    trap - TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
}

# Safe, conflict-aware CLI file editor wrapper (stages in /tmp, zero write on cancel, lock + mtime conflict check).
# Usage: wgp_edit_file_safely "<editor>" "<target_file>" "<mode>" [lock_name]
# Returns: 0 = saved changes, 2 = no changes / kept theirs (no write), 3 = saved .conflict.<ts>, 1 = error
wgp_edit_file_safely() {
    local _ed="${1:-}"
    local _target="${2:-}"
    local _mode="${3:-600}"
    local _lock_name="${4:-}"

    [ -n "$_target" ] || return 1
    if [ -L "$_target" ]; then
        echo "❌ Target path is a symlink; refusing to edit."
        return 1
    fi
    if [ -d "$_target" ]; then
        echo "❌ Target path is a directory."
        return 1
    fi

    case "$_mode" in
        [0-7][0-7][0-7]|[0-7][0-7][0-7][0-7]) ;;
        *) _mode="600" ;;
    esac

    [ -z "$_ed" ] && _ed=$(get_preferred_cli_editor)
    case "$_ed" in
        nano)
            if ! command -v nano >/dev/null 2>&1; then
                _ed="vi"
            fi
            ;;
        vi) ;;
        *) _ed="vi" ;;
    esac
    if ! command -v "$_ed" >/dev/null 2>&1; then
        echo "❌ CLI editor '${_ed}' is not installed."
        return 1
    fi

    if [ -z "$_lock_name" ]; then
        _lock_name="edit_$(basename "$_target" | tr -cd 'a-zA-Z0-9_.-')"
        [ "$_lock_name" = "edit_" ] && _lock_name="edit_default"
    fi

    local _dir
    _dir=$(dirname "$_target")
    if ! mkdir -p "$_dir" 2>/dev/null; then
        echo "❌ Cannot create directory: ${_dir}"
        return 1
    fi

    local _existed=0
    local _base_mtime=0
    if [ -f "$_target" ]; then
        _existed=1
        _base_mtime=$(wgp_file_mtime "$_target" 0)
    fi

    local _tmp_file="/tmp/wgp_edit.$$.tmp"
    local _orig_file="/tmp/wgp_edit_orig.$$.tmp"
    local _prev_traps=""
    _prev_traps=$(trap 2>/dev/null)
    local _old_u
    _old_u=$(umask)

    trap 'rm -f "$_tmp_file" "$_orig_file" 2>/dev/null; release_file_lock "$_lock_name" 2>/dev/null || true; umask "$_old_u" 2>/dev/null || true; _wgp_edit_restore_traps "$_prev_traps"; exit 143' TERM
    trap 'rm -f "$_tmp_file" "$_orig_file" 2>/dev/null; release_file_lock "$_lock_name" 2>/dev/null || true; umask "$_old_u" 2>/dev/null || true; _wgp_edit_restore_traps "$_prev_traps"; exit 129' HUP

    umask 077
    rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
    if [ "$_existed" -eq 1 ]; then
        if ! cp -f "$_target" "$_tmp_file" 2>/dev/null || ! cp -f "$_target" "$_orig_file" 2>/dev/null; then
            umask "$_old_u"
            rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
            _wgp_edit_restore_traps "$_prev_traps"
            echo "❌ Failed to stage file for editing."
            return 1
        fi
    else
        : > "$_tmp_file" 2>/dev/null
        : > "$_orig_file" 2>/dev/null
    fi
    chmod "$_mode" "$_tmp_file" 2>/dev/null || true
    chmod 600 "$_orig_file" 2>/dev/null || true
    umask "$_old_u"

    "$_ed" "$_tmp_file"
    local _ed_status=$?
    if [ "$_ed_status" -eq 126 ] || [ "$_ed_status" -eq 127 ]; then
        rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
        _wgp_edit_restore_traps "$_prev_traps"
        echo "❌ Failed to launch '${_ed}'."
        return 1
    fi

    # Detect unchanged edits (or empty/whitespace-only new file): zero flash write, zero mtime bump
    if [ "$_existed" -eq 1 ]; then
        local _is_same=0
        if command -v cmp >/dev/null 2>&1; then
            cmp -s "$_tmp_file" "$_orig_file" 2>/dev/null && _is_same=1
        else
            local _h_new _h_orig
            _h_new=$(md5sum < "$_tmp_file" 2>/dev/null)
            _h_orig=$(md5sum < "$_orig_file" 2>/dev/null)
            [ -n "$_h_new" ] && [ "$_h_new" = "$_h_orig" ] && _is_same=1
        fi
        if [ "$_is_same" -eq 1 ]; then
            rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
            _wgp_edit_restore_traps "$_prev_traps"
            return 2
        fi
    else
        local _non_ws
        _non_ws=$(tr -d ' \t\r\n' < "$_tmp_file" 2>/dev/null)
        if [ -z "$_non_ws" ]; then
            rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
            _wgp_edit_restore_traps "$_prev_traps"
            return 2
        fi
    fi

    if ! acquire_file_lock "$_lock_name" 5; then
        local _ts_busy
        _ts_busy=$(date +%s 2>/dev/null || echo "$$")
        local _busy_path="${_target}.conflict.${_ts_busy}"
        if _wgp_atomic_write_from_file "$_tmp_file" "$_busy_path" "$_mode"; then
            echo "⚠️ Lock busy; saved your edits as:"
            echo "  ${_busy_path}"
            rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
            _wgp_edit_restore_traps "$_prev_traps"
            return 3
        fi
        rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
        _wgp_edit_restore_traps "$_prev_traps"
        echo "❌ Could not lock file for saving."
        return 1
    fi

    local _curr_mtime=0
    local _conflict=0
    if [ -e "$_target" ]; then
        _curr_mtime=$(wgp_file_mtime "$_target" 0)
    fi
    if [ "${_base_mtime:-0}" -gt 0 ] 2>/dev/null; then
        [ "$_curr_mtime" != "$_base_mtime" ] && _conflict=1
    else
        if [ -f "$_target" ] && [ -n "$(tr -d ' \t\r\n' < "$_target" 2>/dev/null)" ]; then
            _conflict=1
        fi
    fi

    if [ "$_conflict" -eq 1 ]; then
        # Release lock before prompting human so background RPC/tasks never stall
        release_file_lock "$_lock_name"

        echo ""
        echo "⚠️ Conflict: changed in another session!"
        echo "  1) Keep their version (discard mine)"
        echo "  2) Overwrite with my changes"
        echo "  3) Save as .conflict.<ts> (keep both)"

        local _c_choice=""
        while true; do
            printf "Choice [1/2/3, default 3]: "
            if [ "${WGOPILOT_NON_INTERACTIVE:-0}" = "1" ] || [ "${WGOPILOT_NO_PROMPT:-0}" = "1" ]; then
                _c_choice="3"
                break
            fi
            if command -v read_choice >/dev/null 2>&1; then
                if ! read_choice _c_choice; then
                    _c_choice="3"
                    break
                fi
            else
                if ! IFS= read -r _c_choice; then
                    _c_choice="3"
                    break
                fi
            fi
            [ -z "$_c_choice" ] && _c_choice="3"
            case "$_c_choice" in
                1|2|3) break ;;
                *) echo "Please choose 1, 2, or 3." ;;
            esac
        done

        case "$_c_choice" in
            1)
                rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
                _wgp_edit_restore_traps "$_prev_traps"
                echo "✓ Kept their version (edits discarded)."
                return 2
                ;;
            3)
                local _ts
                _ts=$(date +%s 2>/dev/null || echo "$$")
                local _conflict_path="${_target}.conflict.${_ts}"
                if _wgp_atomic_write_from_file "$_tmp_file" "$_conflict_path" "$_mode"; then
                    echo "✓ Saved conflict copy (both kept):"
                    echo "  ${_conflict_path}"
                    rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
                    _wgp_edit_restore_traps "$_prev_traps"
                    return 3
                fi
                rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
                _wgp_edit_restore_traps "$_prev_traps"
                echo "❌ Failed to save conflict copy."
                return 1
                ;;
            2)
                if ! acquire_file_lock "$_lock_name" 5; then
                    local _ts2
                    _ts2=$(date +%s 2>/dev/null || echo "$$")
                    local _c2="${_target}.conflict.${_ts2}"
                    if _wgp_atomic_write_from_file "$_tmp_file" "$_c2" "$_mode"; then
                        echo "⚠️ Lock busy; saved your edits as:"
                        echo "  ${_c2}"
                        rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
                        _wgp_edit_restore_traps "$_prev_traps"
                        return 3
                    fi
                    rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
                    _wgp_edit_restore_traps "$_prev_traps"
                    echo "❌ Could not re-acquire lock to overwrite."
                    return 1
                fi
                ;;
        esac
    fi

    if ! _wgp_atomic_write_from_file "$_tmp_file" "$_target" "$_mode"; then
        release_file_lock "$_lock_name"
        rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
        _wgp_edit_restore_traps "$_prev_traps"
        echo "❌ Failed to save changes to ${_target}."
        return 1
    fi

    release_file_lock "$_lock_name"
    rm -f "$_tmp_file" "$_orig_file" 2>/dev/null
    _wgp_edit_restore_traps "$_prev_traps"
    return 0
}

is_wgopilot_lock_held_by_lineage() {
    local _lf="${LOCKFILE:-/tmp/wgopilot.lock}"
    local _lpid=""
    if [ -f "${_lf}.d/pid" ]; then
        read -r _lpid < "${_lf}.d/pid" 2>/dev/null
    elif [ -f "$_lf" ]; then
        read -r _lpid < "$_lf" 2>/dev/null
    fi
    case "$_lpid" in ''|*[!0-9]*) return 1 ;; esac
    [ "$_lpid" = "$$" ] && return 0
    [ "$_lpid" = "${PPID:-}" ] && return 0
    local _walk="$$" _depth=0 _stat_ppid=""
    while [ $_depth -lt 8 ] && [ -n "$_walk" ] && [ "$_walk" != "0" ] && [ "$_walk" != "1" ]; do
        if [ -f "/proc/${_walk}/stat" ]; then
            _stat_ppid=$(awk '{sub(/^.*\) /, ""); print $2}' "/proc/${_walk}/stat" 2>/dev/null)
            case "$_stat_ppid" in ''|*[!0-9]*) break ;; esac
            [ "$_stat_ppid" = "$_lpid" ] && return 0
            _walk="$_stat_ppid"
        else
            break
        fi
        _depth=$((_depth + 1))
    done
    return 1
}

# Strip leading UTF-8 BOM (EF BB BF) safely on BusyBox sed (which ignores \xEF\xBB\xBF).
# Usage: strip_utf8_bom <src_file> [dst_file]
strip_utf8_bom() {
    local _src="$1" _dst="${2:-$1}" _bom="" _tmp="" _old_u=""
    [ -f "$_src" ] || return 1
    _bom=$(printf '\357\273\277')
    if [ "$_dst" = "$_src" ]; then
        [ -w "$_src" ] || return 0
        [ "$(head -c 3 "$_src" 2>/dev/null)" = "$_bom" ] || return 0
        _old_u=$(umask)
        umask 077
        _tmp="${_src}.bom.$$"
        if sed "1s/^${_bom}//" "$_src" > "$_tmp" 2>/dev/null; then
            if ! mv -f "$_tmp" "$_src" 2>/dev/null; then
                rm -f "$_tmp" 2>/dev/null
                umask "$_old_u"
                return 1
            fi
            umask "$_old_u"
            return 0
        fi
        rm -f "$_tmp" 2>/dev/null
        umask "$_old_u"
        return 1
    else
        sed "1s/^${_bom}//" "$_src" > "$_dst" 2>/dev/null
    fi
}

refresh_wgopilot_lock() {
    local _lf="${LOCKFILE:-/tmp/wgopilot.lock}" _up=""
    [ -d "${_lf}.d" ] && touch "${_lf}.d" 2>/dev/null || true
    [ -f "${_lf}.d/pid" ] && touch "${_lf}.d/pid" 2>/dev/null || true
    if [ -d "${_lf}.d" ]; then
        _up=$(_wgp_uptime_sec)
        [ -n "$_up" ] && printf '%s\n' "$_up" > "${_lf}.d/up" 2>/dev/null || true
    fi
    [ -f "$_lf" ] && touch "$_lf" 2>/dev/null || true
}

run_with_timeout() {
    local _t="$1"
    shift
    [ $# -eq 0 ] && return 0
    case "$_t" in
        ''|*[!0-9]*|0) _t=5 ;;
    esac
    if [ "${_WGP_TIMEOUT_PATH:-}" != "$PATH" ]; then
        _WGP_TIMEOUT_PATH="$PATH"
        _WGP_TIMEOUT_OK=0
        if command -v timeout >/dev/null 2>&1 && timeout 1 true >/dev/null 2>&1; then
            _WGP_TIMEOUT_OK=1
        fi
    fi
    if [ "${_WGP_TIMEOUT_OK:-0}" = "1" ]; then
        timeout "$_t" "$@"
        return $?
    fi
    # BusyBox ash fallback without a nested background watchdog/trap subshell
    # (prevents orphaned nslookup/sleep zombie pairs under fw4 reload hooks).
    "$@" &
    local _pid=$!
    local _has_usleep=0 _ticks=0 _limit="$_t" _st_k="" _st_v="" _is_alive=0
    if [ "$_t" -lt 10 ] && command -v usleep >/dev/null 2>&1; then
        _has_usleep=1
        _limit=$((_t * 5))
    fi
    while :; do
        _is_alive=0
        if kill -0 "$_pid" 2>/dev/null; then
            _is_alive=1
            if [ -r "/proc/${_pid}/status" ]; then
                while read -r _st_k _st_v; do
                    if [ "$_st_k" = "State:" ]; then
                        case "$_st_v" in Z*|X*) _is_alive=0 ;; esac
                        break
                    fi
                done < "/proc/${_pid}/status" 2>/dev/null
            fi
        fi
        [ "$_is_alive" -eq 0 ] && break
        if [ "$_ticks" -ge "$_limit" ]; then
            kill -TERM "$_pid" 2>/dev/null || true
            sleep 1 2>/dev/null || true
            kill -KILL "$_pid" 2>/dev/null || true
            break
        fi
        if [ "$_has_usleep" -eq 1 ]; then
            usleep 200000 2>/dev/null || sleep 1 2>/dev/null || true
        else
            sleep 1 2>/dev/null || true
        fi
        _ticks=$((_ticks + 1))
    done
    wait "$_pid" 2>/dev/null
    return $?
}

# ==============================================================================
# Terminal & UI Utilities
# ==============================================================================

cli_use_color() {
    [ -n "${NO_COLOR:-}" ] && return 1
    [ "${TERM:-}" = "dumb" ] && return 1
    [ "${WGOPILOT_FORCE_COLOR:-0}" = "1" ] && return 0
    [ -t 1 ] && return 0
    return 1
}

hr() {
    if cli_use_color; then
        printf "\033[2m==========================================\033[0m\n"
    else
        echo "=========================================="
    fi
}

hd() {
    if cli_use_color; then
        printf "\033[2m------------------------------------------\033[0m\n"
    else
        echo "------------------------------------------"
    fi
}

# Render CLI help/menu text with high-contrast ANSI styling on interactive TTYs.
# Preserves exact plain text when piped, NO_COLOR is set, or TERM=dumb.
render_cli_text() {
    if ! cli_use_color; then
        cat "$@"
        return $?
    fi
    awk '
    BEGIN {
        RST = "\033[0m"
        DIM = "\033[2m"
        BLD = "\033[1m"
        CYN = "\033[1;36m"
        YLW = "\033[1;33m"
        GRN = "\033[1;32m"
    }
    /^[=]{6,}$/ || /^[-]{6,}$/ {
        print DIM $0 RST
        next
    }
    /^WireGuard.*TM/ || /^OpenVPN.*TM/ || /^OpenWrt.*TM/ {
        print DIM $0 RST
        next
    }
    /HELP:/ {
        print BLD $0 RST
        next
    }
    /^[ ]*•[ ]+/ {
        pos = index($0, " : ")
        if (pos > 0) {
            print CYN substr($0, 1, pos - 1) RST substr($0, pos)
        } else {
            print CYN $0 RST
        }
        next
    }
    /^  wgopilot/ {
        rest = substr($0, 11)
        if (match(rest, /  +/)) {
            split_at = 10 + RSTART - 1
            print CYN substr($0, 1, split_at) RST substr($0, split_at + 1)
        } else {
            print CYN $0 RST
        }
        next
    }
    /^  [0-9A-Za-z][0-9A-Za-z]?\) / {
        p = index($0, ") ")
        if (p > 0) {
            print CYN substr($0, 1, p) RST substr($0, p + 1)
            next
        }
    }
    /^ \?\) / {
        line = $0
        out = ""
        while (match(line, /[?\/]\)/)) {
            out = out substr(line, 1, RSTART - 1) CYN substr(line, RSTART, RLENGTH) RST
            line = substr(line, RSTART + RLENGTH)
        }
        print out line
        next
    }
    /^ Quick:/ {
        line = $0
        out = ""
        while (match(line, /[A-Z]\)/)) {
            out = out substr(line, 1, RSTART - 1) CYN substr(line, RSTART, RLENGTH) RST
            line = substr(line, RSTART + RLENGTH)
        }
        print out line
        next
    }
    /^ \[/ {
        line = $0
        out = ""
        while (match(line, /\[[^]]+\]/)) {
            out = out substr(line, 1, RSTART - 1) CYN substr(line, RSTART, RLENGTH) RST
            line = substr(line, RSTART + RLENGTH)
        }
        print out line
        next
    }
    /^Usage:$/ || /^ [^ ].*:$/ || /^ (✈️|🛡️|🩺|⚙️|🔗)  [A-Z]/ {
        print YLW $0 RST
        next
    }
    /^ (TIP|NOTE):/ {
        print GRN $0 RST
        next
    }
    { print $0 }
    ' "$@"
}

get_term_width() {
    local w=""
    if [ -t 0 ] || [ -t 1 ]; then
        w=$(stty size 2>/dev/null | awk '{print $2}')
    fi
    if [ -z "$w" ] || [ "$w" -eq 0 ] 2>/dev/null; then
        w="${COLUMNS:-42}"
    fi
    case "$w" in
        ''|*[!0-9]*) w=42 ;;
    esac
    echo "$w"
}

clear_screen() {
    { [ -t 1 ] && is_interactive_tty; } || return 0
    printf "\033[2J\033[3J\033[H" 2>/dev/null || clear 2>/dev/null
}

pause() {
    if [ "$WGOPILOT_NON_INTERACTIVE" = "1" ] || [ "$WGOPILOT_NO_PROMPT" = "1" ] || [ ! -t 0 ]; then
        return 0
    fi
    printf "\n%s " "${1:-Press Enter to continue...}"
    read -r _ || true
}

title_case() {
    local raw="$1"
    local lc
    lc=$(printf '%s' "$raw" | tr 'A-Z' 'a-z')
    case "$lc" in
        ''|*[!a-z0-9_-]*) ;;
        *)
            local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
            if [ -f "${pdir}/${lc}.sh" ]; then
                local pname
                pname=$(provider_cap "$lc" get_provider_name "")
                if [ -n "$pname" ]; then
                    printf '%s\n' "$pname"
                    return 0
                fi
            fi
            ;;
    esac
    printf "%s" "$raw" | awk '{print toupper(substr($0,1,1)) tolower(substr($0,2))}'
}

show_saved_config_banner() {
    local file="$1"
    local access_hint="${2:-Option 3 (Tunnel Configs)}"
    echo "=========================================="
    echo "   💾  CONFIG FILE SAVED TO DISK 💾   "
    echo "=========================================="
    echo " File  : $file"
    echo " Access: $access_hint"
    echo "=========================================="
}

get_req_star() {
    if [ -t 1 ]; then
        printf "\033[1;31m*\033[0m"
    else
        printf "*"
    fi
}

echo_req_legend() {
    local star="*"
    [ -t 1 ] && star="\033[1;31m*\033[0m"
    echo "  ${star} = Required field"
}

confirm_prompt() {
    local prompt="$1"
    local default="${2:-n}"
    local help_topic="$3"

    if [ "$WGOPILOT_NON_INTERACTIVE" = "1" ] || [ "$WGOPILOT_NO_PROMPT" = "1" ] || [ ! -t 0 ]; then
        if [ "$default" = "y" ] || [ "$default" = "Y" ]; then
            return 0
        else
            return 1
        fi
    fi

    local ans
    while true; do
        if [ "$default" = "y" ] || [ "$default" = "Y" ]; then
            printf "%s [Y/n, ?]: " "$prompt"
            read -r ans || return 0
            ans=$(echo "$ans" | tr -d '\r ')
            case "$ans" in
                \?|help|h)
                    if [ -n "$help_topic" ] && [ -f "${HELPERS_DIR}/help/${help_topic}.txt" ]; then
                        local doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "$help_topic"
                    else
                        echo ""
                        echo "  [Y]es   : Proceed with this action (Default)"
                        echo "  [N]o    : Skip or cancel this action"
                        echo "  [?]     : View contextual help"
                        pause "Press Enter to return to prompt..."
                    fi
                    continue
                    ;;
                [nN][oO]|[nN]) return 1 ;;
                *) return 0 ;;
            esac
        else
            printf "%s [y/N, ?]: " "$prompt"
            read -r ans || return 1
            ans=$(echo "$ans" | tr -d '\r ')
            case "$ans" in
                \?|help|h)
                    if [ -n "$help_topic" ] && [ -f "${HELPERS_DIR}/help/${help_topic}.txt" ]; then
                        local doc_h="${HELPERS_DIR}/help_viewer.sh"
                        [ -f "$doc_h" ] && "$doc_h" "$help_topic"
                    else
                        echo ""
                        echo "  [Y]es   : Proceed with this action"
                        echo "  [N]o    : Skip or cancel this action (Default)"
                        echo "  [?]     : View contextual help"
                        pause "Press Enter to return to prompt..."
                    fi
                    continue
                    ;;
                [yY][eE][sS]|[yY]) return 0 ;;
                *) return 1 ;;
            esac
        fi
    done
}

# ==============================================================================
# Standardized Error Handling, Diagnostics & Safe Runner
# ==============================================================================

wrap_banner_line() {
    local text="$1"
    local max_w="${2:-36}"
    local pfx1="${3:-}"
    local pfx2="${4:-}"
    local line=""
    local first=1
    local _wbl_oifs="$IFS"
    IFS=' 	
'

    for w in $text; do
        if [ -z "$line" ]; then
            line="$w"
        elif [ $(( ${#line} + ${#w} + 1 )) -le "$max_w" ]; then
            line="${line} ${w}"
        else
            if [ $first -eq 1 ]; then
                echo "${pfx1}${line}"
                first=0
            else
                echo "${pfx2}${line}"
            fi
            line="$w"
        fi
    done
    IFS="$_wbl_oifs"
    if [ -n "$line" ]; then
        if [ $first -eq 1 ]; then
            echo "${pfx1}${line}"
        else
            echo "${pfx2}${line}"
        fi
    fi
}

display_error_banner() {
    local title="$1"
    local cause="$2"
    shift 2

    echo ""
    echo "=========================================="
    local title_len=${#title}
    if [ $(( title_len + 10 )) -gt 42 ]; then
        echo "❌ ERROR:"
        wrap_banner_line "$title" 38 "   " "   "
    else
        echo "❌ ERROR: $title"
    fi
    echo "=========================================="
    if [ -n "$cause" ]; then
        echo "🔍 Root Cause / Symptom:"
        wrap_banner_line "$cause" 36 "  • " "    "
        echo ""
    fi
    if [ $# -gt 0 ]; then
        echo "💡 What You Can Do:"
        local idx=1
        for tip in "$@"; do
            wrap_banner_line "$tip" 34 "  ${idx}) " "     "
            idx=$((idx + 1))
        done
    fi
    echo "=========================================="
}

diagnose_network_health() {
    local wan_gw=$(detect_wan_gw)
    local wan_dev=$(detect_wan_dev)

    # 1. Physical WAN Gateway reachability
    if [ -n "$wan_gw" ]; then
        if ! ping -c 1 -W 2 "$wan_gw" >/dev/null 2>&1; then
            echo "WAN_GW_UNREACHABLE|Upstream ISP Gateway (${wan_gw}) on ${wan_dev:-wan} is not responding."
            return 1
        fi
    else
        echo "NO_WAN_GW|No default WAN gateway was found. Check WAN cable or DHCP lease."
        return 1
    fi

    # 2. Public IP ICMP Ping (Bound to physical WAN interface to bypass dead tunnel)
    local _p1="${PING_PROBE_TARGET:-1.1.1.1}" _p2="${DNS_GOOGLE%% *}"
    [ -z "$_p2" ] && _p2="8.8.8.8"
    local wan_ping_ok=0
    if [ -n "$wan_dev" ]; then
        if ping -c 1 -W 2 -I "$wan_dev" "$_p1" >/dev/null 2>&1 || ping -c 1 -W 2 -I "$wan_dev" "$_p2" >/dev/null 2>&1; then
            wan_ping_ok=1
        fi
    fi
    if [ $wan_ping_ok -eq 0 ]; then
        if ! ping -c 1 -W 2 "$_p1" >/dev/null 2>&1 && ! ping -c 1 -W 2 "$_p2" >/dev/null 2>&1; then
            echo "INTERNET_DOWN|Cannot ping public IP (${_p1} / ${_p2}). Physical WAN internet connection is down."
            return 2
        fi
    fi

    # 3. DNS resolution test (uses tunnel DNS when connected, or root bootstrap DNS when tunnel is down)
    if ! run_with_timeout 3 nslookup one.one.one.one >/dev/null 2>&1 && ! run_with_timeout 3 nslookup google.com >/dev/null 2>&1; then
        local test_res=$(resolve_domain_ip "one.one.one.one")
        if [ -z "$test_res" ] || [ "$test_res" = "one.one.one.one" ]; then
            echo "DNS_FAILURE|DNS lookup failed. Router cannot resolve domain names via configured DNS servers."
            return 3
        fi
    fi

    # 4. RAM disk /tmp space check
    local tmp_free_kb=$({ df -kP /tmp 2>/dev/null || df -k /tmp 2>/dev/null; } | awk 'END {if (NF >= 4) print $(NF-2)}' | tr -dc '0-9')
    case "$tmp_free_kb" in
        ''|*[!0-9]*) ;;
        *)
            if [ "$tmp_free_kb" -lt 512 ]; then
                echo "LOW_RAM_TMP|Router RAM disk (/tmp) is nearly full (${tmp_free_kb} KB free). Cache or logs may fail to write."
                return 4
            fi
            ;;
    esac

    echo "HEALTHY|Local network, upstream gateway, and internet connectivity are functional."
    return 0
}

# Check strictly if physical WAN interface has active internet access
is_physical_wan_online() {
    local wan_dev=$(detect_wan_dev)
    local w_iface=$(detect_wan_iface_name)
    local wan_ip=$(uci -q get network.${w_iface}.ipaddr)
    [ -z "$wan_ip" ] && command -v ubus >/dev/null 2>&1 && wan_ip=$(ubus call network.interface.${w_iface} status 2>/dev/null | jsonfilter -e '@.ipv4-address[0].address' 2>/dev/null)

    local _p1="${PING_PROBE_TARGET:-1.1.1.1}" _p2="${DNS_GOOGLE%% *}" _p3="${DNS_QUAD9%% *}"
    [ -z "$_p2" ] && _p2="8.8.8.8"
    [ -z "$_p3" ] && _p3="9.9.9.9"

    # 1. Probe public DNS servers bound directly to physical WAN device
    if [ -n "$wan_dev" ]; then
        if ping -c 1 -W 2 -I "$wan_dev" "$_p1" >/dev/null 2>&1 || \
           ping -c 1 -W 2 -I "$wan_dev" "$_p2" >/dev/null 2>&1 || \
           ping -c 1 -W 2 -I "$wan_dev" "$_p3" >/dev/null 2>&1; then
            return 0
        fi
    fi

    # 2. Probe bound to WAN IP if device name didn't bind
    if [ -n "$wan_ip" ]; then
        if ping -c 1 -W 2 -I "$wan_ip" "$_p1" >/dev/null 2>&1 || \
           ping -c 1 -W 2 -I "$wan_ip" "$_p2" >/dev/null 2>&1; then
            return 0
        fi
    fi

    # 3. Direct ping attempt (if default route is active)
    if ping -c 1 -W 2 "$_p1" >/dev/null 2>&1 || ping -c 1 -W 2 "$_p2" >/dev/null 2>&1; then
        return 0
    fi

    # 4. HTTP/TCP probe fallback on ICMP-blocking networks (hotels, airports, captive portals)
    if curl -sS --max-time 2 -I "http://${_p1}" >/dev/null 2>&1 || \
       uclient-fetch -q -O /dev/null --timeout=2 http://detectportal.firefox.com/success.txt >/dev/null 2>&1; then
        return 0
    fi

    return 1
}

get_handshake_timeout() {
    local t="${HANDSHAKE_TIMEOUT:-$(get_config_value "HANDSHAKE_TIMEOUT" "${DEFAULT_HANDSHAKE_TIMEOUT:-180}")}"
    t=$(printf '%s' "$t" | tr -dc '0-9')
    echo "${t:-180}"
}

get_provider_default_port() {
    local ps="$1" p="" p_id=""
    local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
    if [ -z "$ps" ]; then
        p_id="${PROVIDER:-nordvpn}"
    elif [ -f "$ps" ]; then
        if [ "$(dirname "$ps")" = "$pdir" ]; then
            p_id=$(basename "$ps" .sh)
        else
            p=$(sh "$ps" get_default_port 2>/dev/null | tr -dc '0-9')
        fi
    elif [ -f "${pdir}/${ps}.sh" ]; then
        p_id="$ps"
    fi
    if [ -z "$p" ] && [ -n "$p_id" ]; then
        p=$(provider_cap "$p_id" get_default_port "${DEFAULT_WG_PORT:-51820}" | tr -dc '0-9')
    fi
    echo "${p:-${DEFAULT_WG_PORT:-51820}}"
}

# Determine tunnel health status: HEALTHY, INTENTIONALLY_OFF, WAN_OFFLINE, or CONFIG_FOULED
diagnose_tunnel_health() {
    load_config
    if is_ovpn_active; then
        echo "HEALTHY"
        return 0
    fi
    local iface="${INTERFACE:-$(detect_interface)}"
    local act_loc=$(get_active_session_var "ACTIVE_LOCATION")
    local uci_ep=$(uci -q get network.${iface}.endpoint_host)
    local active_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$active_pk" ] && active_pk=$("$(_wg_bin "$iface")" show "$iface" peers 2>/dev/null | head -n1)

    # Intentional user disconnect state or unconfigured state
    if [ "$act_loc" = "Disconnected" ] || \
       { [ -z "$act_loc" ] && [ -z "$active_pk" ] && [ -z "$uci_ep" ]; }; then
        if ! is_physical_wan_online; then
            echo "WAN_OFFLINE"
        else
            echo "INTENTIONALLY_OFF"
        fi
        return 0
    fi

    # Check live WireGuard handshake
    local hs_age=$(get_handshake_age "$active_pk" "$iface")
    local hs_limit=$(get_handshake_timeout)

    # Fresh handshake within configured HANDSHAKE_TIMEOUT = healthy tunnel
    if [ "$hs_age" -ge 0 ] && [ "$hs_age" -le "$hs_limit" ]; then
        echo "HEALTHY"
        return 0
    fi

    # Tunnel has no fresh handshake. Probe physical WAN link
    if ! is_physical_wan_online; then
        echo "WAN_OFFLINE"
        return 0
    fi

    # Physical WAN is online, but tunnel is not functioning = configuration issue
    echo "CONFIG_FOULED"
    return 0
}

is_ovpn_active() {
    local ovpn_if="${1:-${OVPN_IFACE:-tun_ovpn}}"
    [ -d "/sys/class/net/${ovpn_if}" ] || return 1
    local link_out=$(ip -br link show "$ovpn_if" 2>/dev/null)
    [ -n "$link_out" ] && echo "$link_out" | grep -qE 'UP|UNKNOWN' && ip -4 addr show "$ovpn_if" 2>/dev/null | grep -q 'inet '
}

is_tunnel_active() {
    local iface="${1:-$(detect_interface)}"
    for o_if in tun_ovpn tun_wgopilot; do
        if [ -d "/sys/class/net/${o_if}" ] && ip -4 addr show dev "$o_if" 2>/dev/null | grep -q 'inet '; then
            return 0
        fi
    done
    local active_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$active_pk" ] && active_pk=$("$(_wg_bin "$iface")" show "$iface" peers 2>/dev/null | head -n1)
    if [ -n "$active_pk" ]; then
        local age=$(get_handshake_age "$active_pk" "$iface")
        local hs_limit=$(get_handshake_timeout)
        if [ "$age" -ge 0 ] && [ "$age" -le "$hs_limit" ]; then
            return 0
        fi
    fi
    return 1
}

run_helper() {
    local script="$1"
    local name="$2"
    case "$name" in
        -*)
            name="$(basename "$script")"
            shift 1
            ;;
        *)
            shift 2 2>/dev/null || shift $#
            ;;
    esac

    if [ ! -f "$script" ]; then
        display_error_banner \
            "Component Missing: ${name:-$(basename "$script")}" \
            "Script file does not exist at: $script" \
            "Run $(nav_hint setup) (Re-run Setup) to restore missing files." \
            "Verify the installation path in /etc/wgopilot.conf or re-clone wgopilot."
        pause "Press Enter to return to previous menu..."
        return 1
    fi

    if [ ! -x "$script" ]; then
        chmod +x "$script" 2>/dev/null
    fi

    local prev_depth="${WGOPILOT_DEPTH:-0}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))

    if is_debug_mode_active; then
        debug_trace "RUN_HELPER_START: $(basename "$script") (${name:-helper}) args=[$*]"
    fi

    # Execute helper with arguments
    "$script" "$@"
    local exit_code=$?
    export WGOPILOT_DEPTH="$prev_depth"

    if is_debug_mode_active; then
        debug_trace "RUN_HELPER_END: $(basename "$script") exit_code=${exit_code}"
    fi

    # Catch direct jump to Cockpit (code 99)
    if [ $exit_code -eq 99 ]; then
        return 99
    fi

    # If helper exited with an error code (other than normal user cancel 0 or 130)
    if [ $exit_code -ne 0 ] && [ $exit_code -ne 130 ]; then
        echo ""
        echo "=========================================="
        printf '%s\n' "⚠️  ${name:-$(basename "$script")} exited (code ${exit_code})." | fold -s -w 42
        echo "=========================================="
        echo "💡 If this was unexpected:"
        echo "  1) Check $(nav_hint diag) (Diagnostics)."
        echo "  2) Re-run setup: $(nav_hint setup)."
        echo "=========================================="
        pause "Press Enter to return to previous menu..."
        return $exit_code
    fi

    return 0
}


# ==============================================================================
# Configuration Management (/etc/wgopilot.conf)
# ==============================================================================

# Default settings
PROVIDER="nordvpn"
PROVIDER_CONFIGURED="0"
AUTO_CONNECT="1"
CLOCK_SYNC_MODE="auto_https"
USE_RECOMMENDED=1
GATE_SELECT="pool"
MTU="1350"
DNS=""
LOAD_THRESHOLD=80
CFG_INTERFACE=""
CFG_WAN_GW=""
CFG_WAN_DEV=""
KILL_SWITCH="1"
SERVER_GROUP="standard"
IPV6_MODE="block"
BLOCK_IPV6="1"
AUTO_UPDATE="0"
ADVISORIES_ENABLED="1"

load_config() {
    [ "${_WGOP_IN_LOAD_CONFIG:-0}" = "1" ] && return 0
    local _lc_mt="" _lc_sig=""
    if [ -f "$CONF_FILE" ]; then
        _lc_mt=$(date -r "$CONF_FILE" +%s 2>/dev/null || true)
        [ -z "$_lc_mt" ] && command -v stat >/dev/null 2>&1 && _lc_mt=$(stat -c %Y "$CONF_FILE" 2>/dev/null || true)
        [ -n "$_lc_mt" ] && _lc_sig="${CONF_FILE}:${_lc_mt}"
    fi
    if [ "${WGOPILOT_UNINSTALLING:-0}" != "1" ]; then
        if [ -z "$_lc_sig" ] || [ "$_lc_sig" != "${_WGOP_CONF_VERIFIED_MTIME:-}" ]; then
            _WGOP_IN_LOAD_CONFIG=1
            if ! is_conf_file_healthy "$CONF_FILE"; then
                restore_good_shadow_if_corrupted "$CONF_FILE" >/dev/null 2>&1 || true
            fi
            if ! is_conf_file_healthy "$CONF_FILE"; then
                mkdir -p "$(dirname "$CONF_FILE")" 2>/dev/null
                local old_u=$(umask)
                umask 077
                cat <<EOF > "${CONF_FILE}.tmp.$$"
PROVIDER=nordvpn
SERVER_GROUP=standard
GATE_SELECT=pool
USE_RECOMMENDED=1
MTU=${DEFAULT_WG_MTU:-1350}
DNS=$(provider_cap "nordvpn" get_default_dns "${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}" 2>/dev/null)
LOAD_THRESHOLD=${DEFAULT_LOAD_THRESHOLD:-80}
KILL_SWITCH=1
KEEPALIVE=${DEFAULT_WG_KEEPALIVE:-25}
IPV6_MODE=block
BLOCK_IPV6=1
AUTO_UPDATE=${DEFAULT_AUTO_UPDATE:-0}
EOF
                chmod 600 "${CONF_FILE}.tmp.$$" 2>/dev/null
                sync 2>/dev/null || true
                mv -f "${CONF_FILE}.tmp.$$" "$CONF_FILE" 2>/dev/null
                umask "$old_u"
            fi
            _WGOP_IN_LOAD_CONFIG=0
            migrate_config_schema "$CONF_FILE" >/dev/null 2>&1 || true
            if [ "$CONF_FILE" = "/etc/wgopilot.conf" ] && [ ! -s "${DIR_GOOD_SHADOW}/wgopilot.conf.good" ]; then
                sync_good_shadow_file "$CONF_FILE" --verified >/dev/null 2>&1 || true
            fi
            if [ -f "$CONF_FILE" ]; then
                _lc_mt=$(date -r "$CONF_FILE" +%s 2>/dev/null || true)
                [ -z "$_lc_mt" ] && command -v stat >/dev/null 2>&1 && _lc_mt=$(stat -c %Y "$CONF_FILE" 2>/dev/null || true)
                [ -n "$_lc_mt" ] && _WGOP_CONF_VERIFIED_MTIME="${CONF_FILE}:${_lc_mt}"
            fi
        fi
    fi
    [ -f "$CONF_FILE" ] || return 0

    CFG_INTERFACE=""
    CFG_WAN_GW=""
    CFG_WAN_DEV=""
    CLOCK_SYNC_MODE="auto_https"
    IPV6_MODE=""
    BLOCK_IPV6=""
    local _line _k _v
    while IFS= read -r _line || [ -n "$_line" ]; do
        case "$_line" in
            ''|\#*|[!A-Za-z_]*) continue ;;
            *=*)
                _k="${_line%%=*}"
                _v="${_line#*=}"
                _v="${_v%"$_CR"}"
                _v="${_v#\"}"; _v="${_v%\"}"
                _v="${_v#\'}"; _v="${_v%\'}"
                case "$_k" in
                    PROVIDER)        [ -n "$_v" ] && PROVIDER="$_v" ;;
                    GATE_SELECT)     [ -n "$_v" ] && GATE_SELECT="$_v" ;;
                    USE_RECOMMENDED) [ -n "$_v" ] && USE_RECOMMENDED="$_v" ;;
                    MTU)             [ -n "$_v" ] && MTU="$_v" ;;
                    DNS)             DNS="$_v" ;;
                    LOAD_THRESHOLD)  [ -n "$_v" ] && LOAD_THRESHOLD="$_v" ;;
                    INTERFACE)       CFG_INTERFACE="$_v" ;;
                    WAN_GW)          CFG_WAN_GW="$_v" ;;
                    WAN_DEV)         CFG_WAN_DEV="$_v" ;;
                    KILL_SWITCH)     [ -n "$_v" ] && KILL_SWITCH="$_v" ;;
                    KEEPALIVE)       [ -n "$_v" ] && KEEPALIVE="$_v" ;;
                    SERVER_GROUP)    [ -n "$_v" ] && SERVER_GROUP="$_v" ;;
                    IPV6_MODE)       [ -n "$_v" ] && IPV6_MODE="$_v" ;;
                    BLOCK_IPV6)      [ -n "$_v" ] && BLOCK_IPV6="$_v" ;;
                    AUTO_UPDATE)     [ -n "$_v" ] && AUTO_UPDATE="$_v" ;;
                    ADVISORIES_ENABLED) [ -n "$_v" ] && ADVISORIES_ENABLED="$_v" ;;
                    HANDSHAKE_TIMEOUT)    [ -n "$_v" ] && HANDSHAKE_TIMEOUT="$_v" ;;
                    STREAM_GUARD_KBPS)    [ -n "$_v" ] && STREAM_GUARD_KBPS="$_v" ;;
                    REMOTE_GUARD_ENABLED) [ -n "$_v" ] && REMOTE_GUARD_ENABLED="$_v" ;;
                    ENDPOINT_WATCHDOG)    [ -n "$_v" ] && ENDPOINT_WATCHDOG="$_v" ;;
                    ROTATE_SCHEDULE)      [ -n "$_v" ] && ROTATE_SCHEDULE="$_v" ;;
                    KEY_ROTATE_SCHEDULE)  [ -n "$_v" ] && KEY_ROTATE_SCHEDULE="$_v" ;;
                    KEY_CREATED_AT)       [ -n "$_v" ] && KEY_CREATED_AT="$_v" ;;
                    PORT_FORWARD_ENABLED) [ -n "$_v" ] && PORT_FORWARD_ENABLED="$_v" ;;
                    LED_DEVICE)           LED_DEVICE="$_v" ;;
                    LED_MODE)             [ -n "$_v" ] && LED_MODE="$_v" ;;
                    STANDBY_PINNED)       [ -n "$_v" ] && STANDBY_PINNED="$_v" ;;
                    OVPN_STEALTH_FALLBACK) [ -n "$_v" ] && OVPN_STEALTH_FALLBACK="$_v" ;;
                    STEALTH_FALLBACK_ACTIVE) [ -n "$_v" ] && STEALTH_FALLBACK_ACTIVE="$_v" ;;
                    NOTIFY_ENABLED)       [ -n "$_v" ] && NOTIFY_ENABLED="$_v" ;;
                    NOTIFY_DEADMAN_ENABLED) [ -n "$_v" ] && NOTIFY_DEADMAN_ENABLED="$_v" ;;
                    NOTIFY_DEADMAN_URL)   NOTIFY_DEADMAN_URL="$_v" ;;
                    NOTIFY_KEY_AGE_DAYS)  [ -n "$_v" ] && NOTIFY_KEY_AGE_DAYS="$_v" ;;
                    NOTIFY_WAN_DOWN_THRESHOLD_MIN) [ -n "$_v" ] && NOTIFY_WAN_DOWN_THRESHOLD_MIN="$_v" ;;
                    SERVER_ENABLED)       [ -n "$_v" ] && SERVER_ENABLED="$_v" ;;
                    STANDBY_PIN_TARGET)   STANDBY_PIN_TARGET="$_v" ;;
                    STANDBY_PROFILE)      STANDBY_PROFILE="$_v" ;;
                    WG_ENDPOINT_PORT)     WG_ENDPOINT_PORT="$_v" ;;
                    WG_LISTEN_PORT)       WG_LISTEN_PORT="$_v" ;;
                    WG_FWMARK)            WG_FWMARK="$_v" ;;
                    WG_METRIC)            WG_METRIC="$_v" ;;
                    WG_NOHOSTROUTE)       [ -n "$_v" ] && WG_NOHOSTROUTE="$_v" ;;
                    WG_PRESHARED_KEY)     WG_PRESHARED_KEY="$_v" ;;
                    ALLOWED_IPS_OVERRIDE) ALLOWED_IPS_OVERRIDE="$_v" ;;
                    ROUTE_ALLOWED_IPS)    [ -n "$_v" ] && ROUTE_ALLOWED_IPS="$_v" ;;
                    DNS_HIJACK)           [ -n "$_v" ] && DNS_HIJACK="$_v" ;;
                    BLOCK_DOT_DOH)        [ -n "$_v" ] && BLOCK_DOT_DOH="$_v" ;;
                    BLOCK_QUIC)           [ -n "$_v" ] && BLOCK_QUIC="$_v" ;;
                    MTU_FIX)              [ -n "$_v" ] && MTU_FIX="$_v" ;;
                    TTL_SPOOF)            [ -n "$_v" ] && TTL_SPOOF="$_v" ;;
                    LOG_RETENTION)        [ -n "$_v" ] && LOG_RETENTION="$_v" ;;
                    REPORT_CLEANUP_DAYS)  [ -n "$_v" ] && REPORT_CLEANUP_DAYS="$_v" ;;
                    SYSLOG_MIRROR)        [ -n "$_v" ] && SYSLOG_MIRROR="$_v" ;;
                    HOOK_POST_UP)         HOOK_POST_UP="$_v" ;;
                    HOOK_POST_DOWN)       HOOK_POST_DOWN="$_v" ;;
                    HOOK_PORT_CHANGE)     HOOK_PORT_CHANGE="$_v" ;;
                    SITE_LABEL)           SITE_LABEL="$_v" ;;
                    PORT_FORWARD_TARGET_IP)   PORT_FORWARD_TARGET_IP="$_v" ;;
                    PORT_FORWARD_TARGET_PORT) PORT_FORWARD_TARGET_PORT="$_v" ;;
                    PORT_FORWARD_PROTO)       [ -n "$_v" ] && PORT_FORWARD_PROTO="$_v" ;;
                    MAX_LOSS_PCT)             [ -n "$_v" ] && MAX_LOSS_PCT="$_v" ;;
                    MAX_RTT_MS)               [ -n "$_v" ] && MAX_RTT_MS="$_v" ;;
                    TIME_FORMAT)              [ -n "$_v" ] && TIME_FORMAT="$_v" ;;
                    DISCREET_MODE)            DISCREET_MODE="$_v" ;;
                    STEALTH_MODE)             STEALTH_MODE="$_v" ;;
                    COLD_BOOT_GUARD)          COLD_BOOT_GUARD="$_v" ;;
                    DOH_BOOTSTRAP)            DOH_BOOTSTRAP="$_v" ;;
                    EXTERNAL_TRANSPORT_IFACE) EXTERNAL_TRANSPORT_IFACE="$_v" ;;
                    DNS_SHIELD_MODE)          DNS_SHIELD_MODE="$_v" ;;
                    DNS_SHIELD_URL)           DNS_SHIELD_URL="$_v" ;;
                    FLIGHT_SCHEDULE_MODE)     FLIGHT_SCHEDULE_MODE="$_v" ;;
                    FLIGHT_SCHEDULE_START)    FLIGHT_SCHEDULE_START="$_v" ;;
                    FLIGHT_SCHEDULE_END)      FLIGHT_SCHEDULE_END="$_v" ;;
                    MAX_RAM_PCT)              MAX_RAM_PCT="$_v" ;;
                    DURESS_BTN_MODE)          DURESS_BTN_MODE="$_v" ;;
                    SERVER_ISOLATE_LAN)       SERVER_ISOLATE_LAN="$_v" ;;
                    DOMESTIC_BYPASS_COUNTRY)  DOMESTIC_BYPASS_COUNTRY="$_v" ;;
                    WAN_MAC_MODE)             WAN_MAC_MODE="$_v" ;;
                    ORIG_WAN_MAC)             ORIG_WAN_MAC="$_v" ;;
                    WAN_MAC_ORIG)             WAN_MAC_ORIG="$_v" ;;
                    WAN_MAC_CURRENT)          WAN_MAC_CURRENT="$_v" ;;
                    STEALTH_ACK)              STEALTH_ACK="$_v" ;;
                    COVER_AUDIT_LOG)          COVER_AUDIT_LOG="$_v" ;;
                    DURESS_LAST_SYNC_TIME)    DURESS_LAST_SYNC_TIME="$_v" ;;
                    WAN_INTERFACE)            WAN_INTERFACE="$_v" ;;
                    AWG_PRESET)               AWG_PRESET="$_v" ;;
                    IDLE_LOCK_MINUTES)        IDLE_LOCK_MINUTES="$_v" ;;
                    DATA_CAP_GB)              DATA_CAP_GB="$_v" ;;
                    BILLING_RESET_DAY)        BILLING_RESET_DAY="$_v" ;;
                    METERED_WAN_SAVER)        METERED_WAN_SAVER="$_v" ;;
                    DATA_CAP_WARN_PCT)        DATA_CAP_WARN_PCT="$_v" ;;
                    FLIGHT_PRESET)            FLIGHT_PRESET="$_v" ;;
                    NOTIFY_HEARTBEAT)         NOTIFY_HEARTBEAT="$_v" ;;
                    DEVICE_BEDTIME_SCHEDULE)  DEVICE_BEDTIME_SCHEDULE="$_v" ;;
                    DEVICE_BEDTIME_IPS)       DEVICE_BEDTIME_IPS="$_v" ;;
                    TOD_ROTATION_SCHEDULE)    TOD_ROTATION_SCHEDULE="$_v" ;;
                    NOTIFY_SERVICE)           NOTIFY_SERVICE="$_v" ;;
                    NOTIFY_NTFY_TOPIC)        NOTIFY_NTFY_TOPIC="$_v" ;;
                    NOTIFY_NTFY_SERVER)       NOTIFY_NTFY_SERVER="$_v" ;;
                    NOTIFY_DISCORD_WEBHOOK)   NOTIFY_DISCORD_WEBHOOK="$_v" ;;
                    NOTIFY_TELEGRAM_BOT_TOKEN) NOTIFY_TELEGRAM_BOT_TOKEN="$_v" ;;
                    NOTIFY_TELEGRAM_CHAT_ID)  NOTIFY_TELEGRAM_CHAT_ID="$_v" ;;
                    NOTIFY_GENERIC_URL)       NOTIFY_GENERIC_URL="$_v" ;;
                    NOTIFY_SMTP_HOST)         NOTIFY_SMTP_HOST="$_v" ;;
                    NOTIFY_SMTP_PORT)         NOTIFY_SMTP_PORT="$_v" ;;
                    NOTIFY_SMTP_SECURITY)     NOTIFY_SMTP_SECURITY="$_v" ;;
                    NOTIFY_THROTTLE_MINUTES)  NOTIFY_THROTTLE_MINUTES="$_v" ;;
                    PEER_NOTIFY_ENABLED)      PEER_NOTIFY_ENABLED="$_v" ;;
                    PEER_NOTIFY_SERVICE)      PEER_NOTIFY_SERVICE="$_v" ;;
                    PEER_NOTIFY_NTFY_TOPIC)   PEER_NOTIFY_NTFY_TOPIC="$_v" ;;
                    PEER_NOTIFY_NTFY_SERVER)  PEER_NOTIFY_NTFY_SERVER="$_v" ;;
                    PEER_NOTIFY_DISCORD_WEBHOOK) PEER_NOTIFY_DISCORD_WEBHOOK="$_v" ;;
                    PEER_NOTIFY_TELEGRAM_BOT_TOKEN) PEER_NOTIFY_TELEGRAM_BOT_TOKEN="$_v" ;;
                    PEER_NOTIFY_TELEGRAM_CHAT_ID) PEER_NOTIFY_TELEGRAM_CHAT_ID="$_v" ;;
                    PEER_NOTIFY_GENERIC_URL)  PEER_NOTIFY_GENERIC_URL="$_v" ;;
                    PEER_DEADMAN_ENABLED)     PEER_DEADMAN_ENABLED="$_v" ;;
                    PEER_DEADMAN_URL)         PEER_DEADMAN_URL="$_v" ;;
                    AUTO_CONNECT)             AUTO_CONNECT="$_v" ;;
                    CLOCK_SYNC_MODE)          [ -n "$_v" ] && CLOCK_SYNC_MODE="$_v" ;;
                esac
                ;;
        esac
    done < "$CONF_FILE"

    case "${TIME_FORMAT:-24h}" in
        12h|24h) ;;
        *) TIME_FORMAT="24h" ;;
    esac

    if [ -z "$IPV6_MODE" ]; then
        if [ "$BLOCK_IPV6" = "0" ] || [ "$BLOCK_IPV6" = "false" ]; then
            IPV6_MODE="native"
        else
            IPV6_MODE="block"
        fi
    fi
    case "$IPV6_MODE" in
        block|tunnel|native) ;;
        *) IPV6_MODE="block" ;;
    esac
    if [ "$IPV6_MODE" = "block" ]; then
        BLOCK_IPV6="1"
    else
        BLOCK_IPV6="0"
    fi

    if [ -z "$GATE_SELECT" ]; then
        if [ "$USE_RECOMMENDED" = "0" ] || [ "$USE_RECOMMENDED" = "false" ]; then
            GATE_SELECT="manual"
        else
            GATE_SELECT="pool"
        fi
    fi

    if [ -z "$DNS" ] && [ "${PROVIDER:-nordvpn}" != "custom" ]; then
        local p_script="${PROVIDERS_DIR}/${PROVIDER:-nordvpn}.sh"
        [ -f "$p_script" ] && DNS=$(sh "$p_script" get_default_dns 2>/dev/null)
    fi

    return 0
}
if [ "${WGOPILOT_UNINSTALLING:-0}" != "1" ]; then
    load_config || true
fi

_JESC_CR="$_CR"
_JESC_LF='
'
_JESC_BS=$(printf '\010')
_JESC_HT=$(printf '\011')
_JESC_FF=$(printf '\014')
jesc() {
    case "$1" in
        *[\"\\]*|*"$_JESC_CR"*|*"$_JESC_LF"*|*"$_JESC_BS"*|*"$_JESC_HT"*|*"$_JESC_FF"*|*[[:cntrl:]]*)
            printf '%s' "$1" | awk '
                BEGIN {
                    for (i = 1; i < 32; i++) {
                        c = sprintf("%c", i)
                        if (i == 8) esc[c] = "\\b"
                        else if (i == 9) esc[c] = "\\t"
                        else if (i == 10) esc[c] = "\\n"
                        else if (i == 12) esc[c] = "\\f"
                        else if (i == 13) esc[c] = "\\r"
                        else esc[c] = sprintf("\\u%04x", i)
                    }
                    esc["\\"] = "\\\\"
                    esc["\""] = "\\\""
                }
                {
                    if (NR > 1) printf "\\n"
                    n = length($0)
                    for (i = 1; i <= n; i++) {
                        ch = substr($0, i, 1)
                        printf "%s", (ch in esc ? esc[ch] : ch)
                    }
                }
            '
            case "$1" in *"$_JESC_LF") printf '\\n' ;; esac
            ;;
        *)
            printf '%s' "$1"
            ;;
    esac
}
jb() { [ "$1" = "1" ] && echo true || echo false; }
jbool() { [ "$1" = "1" ] && echo true || echo false; }

update_conf_directive() {
    local c_file="$1"
    local key="$2"
    local val="$3"
    [ ! -f "$c_file" ] && return 1
    [ -z "$key" ] && return 1

    local _ucd_u _tmp_c _del=0 _rc=1 _target_sec=""
    _ucd_u=$(umask)
    umask 077
    _tmp_c="${c_file}.tmp.$$"

    if [ -z "$val" ] || [ "$val" = "none" ] || [ "$val" = "NONE" ] || [ "$val" = "clear" ]; then
        _del=1
    fi
    case "$key" in
        Address|PrivateKey|DNS|MTU) _target_sec="[interface]" ;;
        PublicKey|Endpoint|AllowedIPs|PersistentKeepalive|PresharedKey) _target_sec="[peer]" ;;
    esac

    if [ ! -s "$c_file" ]; then
        if [ "$_del" -eq 1 ]; then
            umask "$_ucd_u"
            return 0
        fi
        printf '%s = %s\n' "$key" "$val" > "$_tmp_c" 2>/dev/null
    else
        awk -v k="$key" -v v="$val" -v del="$_del" -v ts="$_target_sec" '
            BEGIN { lk = tolower(k); has_key = 0; ins = 0; pass = 0 }
            FNR == 1 { pass++ }
            pass == 1 {
                if (index($0, "=") > 0) {
                    line_k = $0
                    sub(/[[:space:]]*=.*$/, "", line_k)
                    gsub(/^[[:space:]]*/, "", line_k)
                    if (tolower(line_k) == lk) has_key = 1
                }
                next
            }
            {
                if (has_key) {
                    if (index($0, "=") > 0) {
                        line_k = $0
                        sub(/[[:space:]]*=.*$/, "", line_k)
                        gsub(/^[[:space:]]*/, "", line_k)
                        if (tolower(line_k) == lk) {
                            if (del == 1) next
                            print line_k " = " v
                            next
                        }
                    }
                    print $0
                } else {
                    print $0
                    if (del == 0 && !ins && ts != "") {
                        s = $0
                        gsub(/^[[:space:]]*|[[:space:]]*$/, "", s)
                        if (tolower(s) == ts) {
                            print k " = " v
                            ins = 1
                        }
                    }
                }
            }
            END {
                if (del == 0 && !has_key && !ins) {
                    print k " = " v
                }
            }
        ' "$c_file" "$c_file" > "$_tmp_c" 2>/dev/null
    fi

    if [ $? -eq 0 ] && [ -f "$_tmp_c" ]; then
        chmod 600 "$_tmp_c" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$_tmp_c" "$c_file" 2>/dev/null; then
            chmod 600 "$c_file" 2>/dev/null || true
            _rc=0
        fi
    fi
    [ "$_rc" -ne 0 ] && rm -f "$_tmp_c" 2>/dev/null
    umask "$_ucd_u"
    return "$_rc"
}

get_menu_exit_label() {
    local default_sub="${1:-Previous Menu}"
    if [ "$WGOPILOT_CONTEXT" = "menu" ]; then
        echo "🔙 ${default_sub} (or 'q')"
    else
        echo "🚪 Exit (or 'q')"
    fi
}

echo_cockpit_exit() {
    if [ "$WGOPILOT_CONTEXT" = "menu" ] && [ "${WGOPILOT_DEPTH:-0}" -ge 2 ]; then
        echo " 00) 🚪 Main Cockpit"
    fi
}

_fmt_one_time_12h() {
    local _t="$1" _h="" _m="00" _ampm="AM" _hn=0
    case "$_t" in
        *:*) _h="${_t%%:*}"; _m="${_t#*:}" ;;
        *)   _h="$_t"; _m="00" ;;
    esac
    case "$_h" in
        ""|*[!0-9]*) printf '%s' "$_t"; return 0 ;;
    esac
    _hn="${_h#0}"
    [ -z "$_hn" ] && _hn=0
    if [ "$_hn" -ge 12 ] 2>/dev/null; then
        _ampm="PM"
        [ "$_hn" -gt 12 ] && _hn=$((_hn - 12))
    fi
    [ "$_hn" -eq 0 ] && _hn=12
    printf '%d:%s %s' "$_hn" "$_m" "$_ampm"
}

format_cli_time() {
    local _in="$1" _tf
    [ -z "$_in" ] && return 0
    _tf=$(get_config_value "TIME_FORMAT" "${TIME_FORMAT:-24h}")
    if [ "$_tf" = "12h" ]; then
        case "$_in" in
            *-*)
                printf '%s-%s\n' "$(_fmt_one_time_12h "${_in%%-*}")" "$(_fmt_one_time_12h "${_in#*-}")"
                ;;
            *)
                printf '%s\n' "$(_fmt_one_time_12h "$_in")"
                ;;
        esac
    else
        case "$_in" in
            *[!0-9]*)
                printf '%s\n' "$_in"
                ;;
            *)
                local _hn="${_in#0}"
                [ -z "$_hn" ] && _hn=0
                printf '%02d:00\n' "$_hn"
                ;;
        esac
    fi
}

# nav_hint <topic>  -> prints the current menu path for a topic
nav_hint() {
    case "$1" in
        settings)  echo "Cockpit 9 -> 1" ;;
        provider)  echo "Cockpit 9 -> 1 -> 1" ;;
        mtu)       echo "Cockpit 9 -> 1 -> 7" ;;
        dns)       echo "Cockpit 9 -> 1 -> 3" ;;
        ks)        echo "Cockpit A (Cabin Seal)" ;;
        ipv6)      echo "Cockpit 9 -> 1 -> 8" ;;
        advanced)  echo "Cockpit 9 -> 1 -> 13" ;;
        notify)    echo "Cockpit 9 -> 4" ;;
        portfwd)   echo "Cockpit 9 -> 5" ;;
        server)    echo "Cockpit 6 / I (Inbound Server)" ;;
        updates)   echo "Cockpit 8 -> 7 (or U)" ;;
        keys)      echo "Cockpit 9 -> 2" ;;
        aliases)   echo "Cockpit 9 -> 3" ;;
        autopilot) echo "Cockpit 8 -> 1" ;;
        standby)   echo "Cockpit 8 -> 2 (or W)" ;;
        cron)      echo "Cockpit 8 -> 4" ;;
        cache)     echo "Cockpit 8 -> 4 -> 2" ;;
        backup)    echo "Cockpit 8 -> 6" ;;
        repair)    echo "Cockpit 8 -> 3" ;;
        setup)     echo "Cockpit 9 -> 8 -> 1" ;;
        configs)   echo "Cockpit 3" ;;
        split)     echo "Cockpit 5" ;;
        split-devices) echo "Cockpit 5 -> 1" ;;
        split-presets) echo "Cockpit 5 -> 2" ;;
        split-domains) echo "Cockpit 5 -> 3" ;;
        diag)      echo "Cockpit 7 -> 14" ;;
        leak)      echo "Cockpit V (or 7 -> 2)" ;;
        analyzer)  echo "Cockpit C (or 7 -> 1)" ;;
        ovpn)      echo "Cockpit O" ;;
        pause)     echo "Cockpit 9 -> 1 -> P" ;;
        groups|server-group) echo "Cockpit G (Server Group)" ;;
        quick-setup|qs|fw|flight-wizards) echo "Cockpit 4 (Flight Wizards)" ;;
        deals)     echo "Cockpit ? -> 4" ;;
        *)         echo "Cockpit" ;;
    esac
}

# Format JSON API response {"status":"ok|error","message":"..."} into 42-col human output
cli_print_json_result() {
    local json_in="$1"
    local ok_fallback="${2:-Operation completed successfully.}"
    local err_fallback="${3:-Operation failed.}"
    local want_json="${4:-}"
    if [ "$want_json" = "--json" ]; then
        printf '%s\n' "$json_in"
        return 0
    fi
    local st="" msg=""
    if command -v jsonfilter >/dev/null 2>&1; then
        st=$(printf '%s' "$json_in" | jsonfilter -e '$.status' 2>/dev/null)
        msg=$(printf '%s' "$json_in" | jsonfilter -e '$.message' 2>/dev/null)
        [ -z "$msg" ] && msg=$(printf '%s' "$json_in" | jsonfilter -e '$.error' 2>/dev/null)
    fi
    if [ -z "$st" ]; then
        st=$(printf '%s' "$json_in" | sed -n 's/.*"status"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    fi
    if [ -z "$msg" ]; then
        msg=$(printf '%s' "$json_in" | sed -En 's/.*"message"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' | head -n1)
        [ -z "$msg" ] && msg=$(printf '%s' "$json_in" | sed -En 's/.*"error"[[:space:]]*:[[:space:]]*"(([^"\\]|\\.)*)".*/\1/p' | head -n1)
        msg=$(printf '%s' "$msg" | sed 's/\\"/"/g; s/\\\\/\\/g; s/\\n/ /g')
    fi
    local icon="❌" rc=1
    case "$st" in
        ok|OK|success|true)
            icon="✓"
            rc=0
            [ -z "$msg" ] && msg="$ok_fallback"
            ;;
        *)
            [ -z "$msg" ] && msg="$err_fallback"
            ;;
    esac
    printf '%s\n' "$msg" | awk -v ic="$icon" '
    {
        n = split($0, w, /[ \t]+/)
        line = ic " "
        first = 1
        for (i = 1; i <= n; i++) {
            if (w[i] == "") continue
            if (first) {
                line = line w[i]
                first = 0
            } else if (length(line) + 1 + length(w[i]) <= 40) {
                line = line " " w[i]
            } else {
                print line
                line = "  " w[i]
            }
        }
        if (line != "") print line
    }'
    return $rc
}

fetch_network_utc_datetime() {
    local raw_hdr=""
    if command -v curl >/dev/null 2>&1; then
        raw_hdr=$(curl -sI --connect-timeout 2 --max-time 3 "http://${PING_PROBE_TARGET:-1.1.1.1}" 2>/dev/null | tr -d '\r' | grep -i '^Date:' | head -n1)
        [ -z "$raw_hdr" ] && raw_hdr=$(curl -sI --connect-timeout 2 --max-time 3 http://162.159.200.1 2>/dev/null | tr -d '\r' | grep -i '^Date:' | head -n1)
    elif command -v uclient-fetch >/dev/null 2>&1; then
        raw_hdr=$(uclient-fetch -T 3 -s "http://${PING_PROBE_TARGET:-1.1.1.1}" 2>&1 | tr -d '\r' | grep -i '^Date:' | head -n1)
    fi
    [ -z "$raw_hdr" ] && return 1
    echo "$raw_hdr" | awk '
        BEGIN {
            m["Jan"]="01"; m["Feb"]="02"; m["Mar"]="03"; m["Apr"]="04";
            m["May"]="05"; m["Jun"]="06"; m["Jul"]="07"; m["Aug"]="08";
            m["Sep"]="09"; m["Oct"]="10"; m["Nov"]="11"; m["Dec"]="12";
        }
        {
            day = sprintf("%02d", $3 + 0);
            mon = m[$4];
            yr  = $5;
            tm  = $6;
            if (mon != "" && yr ~ /^[0-9]{4}$/ && tm ~ /^[0-9]{2}:[0-9]{2}:[0-9]{2}$/) {
                printf "%s-%s-%s %s\n", yr, mon, day, tm;
            }
        }
    '
}

get_clock_skew_seconds() {
    local net_dt=$(fetch_network_utc_datetime)
    [ -z "$net_dt" ] && { echo "-1"; return 1; }
    local net_ep=$(wgp_parse_utc_epoch "$net_dt")
    local loc_ep=$(date +%s 2>/dev/null)
    if [ -z "$net_ep" ] || [ -z "$loc_ep" ]; then
        echo "-1"
        return 1
    fi
    local diff=$((loc_ep - net_ep))
    [ "$diff" -lt 0 ] && diff=$((0 - diff))
    echo "$diff"
    return 0
}

sync_router_clock() {
    local synced=0
    if command -v ntpd >/dev/null 2>&1; then
        ntpd -n -q -p 162.159.200.1 -p 216.239.35.0 >/dev/null 2>&1 &
        local npid=$!
        local w=0
        while kill -0 "$npid" 2>/dev/null && [ $w -lt 4 ]; do
            sleep 1
            w=$((w + 1))
        done
        if kill -0 "$npid" 2>/dev/null; then
            kill -9 "$npid" 2>/dev/null
            wait "$npid" 2>/dev/null
        else
            wait "$npid" 2>/dev/null && synced=1
        fi
    fi
    if [ "$synced" -eq 0 ]; then
        local net_dt=$(fetch_network_utc_datetime)
        if [ -n "$net_dt" ]; then
            date -u -s "$net_dt" >/dev/null 2>&1 && synced=1
        fi
    fi
    if [ -x /etc/init.d/sysntpd ]; then
        /etc/init.d/sysntpd enable >/dev/null 2>&1
        pidof ntpd sysntpd >/dev/null 2>&1 || /etc/init.d/sysntpd restart >/dev/null 2>&1
    fi
    date +%s > /tmp/wgopilot_clock_sync.ts 2>/dev/null
    [ "$synced" -eq 1 ] && return 0 || return 1
}

normalize_server_group_key() {
    local _sg
    _sg=$(printf '%s' "${1:-standard}" | tr 'A-Z' 'a-z' | tr -d '\r ')
    case "$_sg" in
        p2p) echo "p2p" ;;
        double_vpn|double|multihop|secure_core) echo "double_vpn" ;;
        onion|onion_over_vpn|tor) echo "onion" ;;
        dedicated|dedicated_ip) echo "dedicated" ;;
        static|static_ip) echo "static" ;;
        port_forward|port_forwarding) echo "port_forward" ;;
        streaming) echo "streaming" ;;
        standard|"") echo "standard" ;;
        *) echo "$_sg" ;;
    esac
}

get_server_group_label() {
    local sg
    sg=$(normalize_server_group_key "${1:-$SERVER_GROUP}")
    local prov="${2:-${PROVIDER:-nordvpn}}"
    local icon="🟢"
    local def_lbl="Standard"
    case "$sg" in
        p2p) icon="🔄"; def_lbl="P2P" ;;
        double_vpn|double|multihop) icon="🛡️"; def_lbl="Double VPN" ;;
        onion|tor) icon="🧅"; def_lbl="Onion" ;;
        dedicated) icon="🏷️"; def_lbl="Dedicated IP" ;;
        static) icon="🏷️"; def_lbl="Static IP" ;;
        port_forward) icon="🔌"; def_lbl="Port Forwarding" ;;
        streaming) icon="🎬"; def_lbl="Streaming" ;;
    esac
    local cap_lbl
    cap_lbl=$(provider_cap "$prov" get_group_label "" "$sg")
    if [ -n "$cap_lbl" ]; then
        case "$cap_lbl" in
            *[!a-zA-Z0-9\ \(\)/_-]*)
                printf '%s\n' "$cap_lbl"
                ;;
            *)
                printf '%s %s\n' "$icon" "$cap_lbl"
                ;;
        esac
        return 0
    fi
    printf '%s %s\n' "$icon" "$def_lbl"
}

get_provider_script() {
    local p="$1"
    if [ -z "$p" ]; then
        [ -z "${PROVIDER:-}" ] && load_config
        p="${PROVIDER:-nordvpn}"
    fi
    if [ -f "${PROVIDERS_DIR}/${p}.sh" ]; then
        echo "${PROVIDERS_DIR}/${p}.sh"
    else
        echo "${PROVIDERS_DIR}/nordvpn.sh"
    fi
}

provider_supports_tokens() {
    local p="$1"
    if [ -z "$p" ]; then
        [ -z "${PROVIDER:-}" ] && load_config
        p="${PROVIDER:-nordvpn}"
    fi
    local p_script=$(get_provider_script "$p")
    if [ -f "$p_script" ]; then
        local sup=$(sh "$p_script" supports_tokens 2>/dev/null)
        [ "$sup" = "1" ] && return 0
    fi
    return 1
}

get_provider_token_label() {
    local p="$1" mode="${2:-full}"
    p=$(printf '%s' "${p:-${PROVIDER:-nordvpn}}" | tr 'A-Z' 'a-z' | tr -d ' ')
    case "$p" in
        mullvad)
            [ "$mode" = "short" ] && echo "Account Number" || echo "16-Digit Account Number"
            ;;
        pia)
            [ "$mode" = "short" ] && echo "Account Login" || echo "Account Login (user:pass)"
            ;;
        *)
            echo "Access Token"
            ;;
    esac
}

is_provider_automated() {
    local p=""
    if [ $# -gt 0 ]; then
        p="$1"
    else
        load_config
        p="${PROVIDER:-nordvpn}"
    fi
    case "$p" in
        *[A-Z]*|*[$_WS]*) p=$(printf '%s' "$p" | tr 'A-Z' 'a-z' | tr -d '\r ') ;;
    esac
    case "$p" in
        *[!a-z0-9_-]*) p=$(printf '%s' "$p" | tr -cd 'a-z0-9_-') ;;
    esac
    local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
    [ -n "$p" ] && [ "$p" != "custom" ] && [ "$p" != "manual" ] && [ "$p" != "static" ] && [ -f "${pdir}/${p}.sh" ]
}

get_gate_select_mode() {
    load_config
    local grp
    grp=$(normalize_server_group_key "$(get_config_value "SERVER_GROUP" "standard")")
    if [ "$grp" = "dedicated" ]; then
        echo "dedicated"
        return 0
    fi

    local gs=$(get_config_value "GATE_SELECT" "")
    if [ -z "$gs" ]; then
        gs="${GATE_SELECT:-}"
    fi
    if [ -z "$gs" ]; then
        if [ "$USE_RECOMMENDED" = "0" ] || [ "$USE_RECOMMENDED" = "false" ]; then
            gs="manual"
        else
            gs="pool"
        fi
    fi
    if [ "$gs" = "pool" ]; then
        if ! provider_supports_pools "${PROVIDER:-nordvpn}" || [ "$grp" != "standard" ]; then
            gs="server"
        fi
    fi
    echo "$gs"
}

get_gate_select_display() {
    local mode=$(get_gate_select_mode)
    case "$mode" in
        dedicated)
            echo "🔒 Dedicated Gate|Dedicated"
            ;;
        server)
            echo "⚡ Fastest Server|Fastest"
            ;;
        manual)
            echo "🟡 Manual Gate|Manual"
            ;;
        pool|*)
            echo "🌐 Pool Gateway|Pool"
            ;;
    esac
}

_is_server_id_token() {
    case "$1" in
        "") return 1 ;;
        *.nordvpn.com|*.relays.mullvad.net|*.protonvpn.net) return 0 ;;
    esac
    echo "$1" | grep -qE '^[a-z]{2}[0-9]+(\.|$)'
}

sync_active_tunnel_to_gate_mode() {
    load_config
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ] || ! is_provider_automated "${PROVIDER:-nordvpn}"; then
        return 0
    fi
    local mode="${1:-$(get_gate_select_mode)}"
    case "$mode" in
        pool|server) ;;
        *) return 0 ;;
    esac

    local iface="${INTERFACE:-$(detect_interface)}"
    local _iface_up=0
    local _wgb
    _wgb=$(_wg_bin "$iface")
    if is_tunnel_active "$iface"; then
        _iface_up=1
    elif ip link show dev "$iface" 2>/dev/null | grep -qE 'UP|UNKNOWN' && \
         [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ] && \
         [ "$(get_active_session_var "ACTIVE_LOCATION")" != "Disconnected" ] && \
         [ -n "$("$_wgb" show "$iface" peers 2>/dev/null)" ]; then
        _iface_up=1
    fi
    [ "$_iface_up" = "1" ] || return 0

    local _tun_stalled=0
    if ! ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 && \
       ! ping -c 1 -W 1 -I "$iface" "8.8.8.8" >/dev/null 2>&1; then
        _tun_stalled=1
    fi

    local last_t=$(get_active_session_var "LAST_TARGET")
    local act_c=$(get_active_session_var "ACTIVE_CITY")
    local last_c=$(get_active_session_var "LAST_CITY")
    local act_loc=$(get_active_session_var "ACTIVE_LOCATION")
    local act_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local act_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
    local city_target=""

    local _cand_t=""
    for _cand_t in "$last_t" "$act_c" "$last_c"; do
        [ -z "$_cand_t" ] && continue
        if ! _is_server_id_token "$_cand_t"; then
            case "$_cand_t" in
                *.wg.nordhold.net)
                    local _lt_city _lt_rest _lt_cc
                    _lt_city="${_cand_t%%.*}"
                    _lt_rest="${_cand_t#*.}"
                    _lt_cc="${_lt_rest%%.*}"
                    case "$_lt_cc" in
                        *[a-z]*) _lt_cc=$(printf '%s' "$_lt_cc" | tr 'a-z' 'A-Z') ;;
                    esac
                    if [ -n "$_lt_city" ] && [ -n "$_lt_cc" ]; then
                        city_target="${_lt_city}:${_lt_cc}"
                    else
                        city_target="$_lt_city"
                    fi
                    ;;
                *)
                    city_target="$_cand_t"
                    ;;
            esac
            [ -n "$city_target" ] && break
        fi
    done

    if [ -z "$city_target" ]; then
        local _pd_src=""
        for _pd_src in "$act_host" "$act_dom"; do
            case "$_pd_src" in
                *.wg.nordhold.net)
                    local _pd_c _pd_r _pd_cc
                    _pd_c="${_pd_src%%.*}"
                    _pd_r="${_pd_src#*.}"
                    _pd_cc="${_pd_r%%.*}"
                    case "$_pd_cc" in
                        *[a-z]*) _pd_cc=$(printf '%s' "$_pd_cc" | tr 'a-z' 'A-Z') ;;
                    esac
                    city_target="${_pd_c}${_pd_cc:+:${_pd_cc}}"
                    break
                    ;;
            esac
        done
    fi

    if [ -z "$city_target" ] && [ -n "$act_loc" ] && [ "$act_loc" != "Disconnected" ] && ! _is_server_id_token "$act_loc"; then
        local loc_city=$(echo "$act_loc" | cut -d',' -f1 | cut -d'(' -f1 | sed 's/^[ \t]*//;s/[ \t]*$//' | tr ' ' '-')
        local loc_cc=$(echo "$act_loc" | sed -n 's/.*(\([A-Za-z]\{2\}\)).*/\1/p')
        [ -z "$loc_cc" ] && loc_cc=$(echo "$act_loc" | sed -n 's/.*, *\([A-Za-z]\{2\}\)[ \t]*$/\1/p')
        if [ -n "$loc_city" ] && [ -n "$loc_cc" ]; then
            city_target="${loc_city}:${loc_cc}"
        elif [ -n "$loc_city" ]; then
            city_target="$loc_city"
        fi
    fi

    if [ -z "$city_target" ] && [ "${PROVIDER:-nordvpn}" = "nordvpn" ] && ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
        local _u_ep=$(uci -q get "network.${iface}.endpoint_host")
        local _nc_city=""
        if [ -n "$act_host" ]; then
            _nc_city=$(awk -F'|' -v h="$act_host" 'NR > 1 && tolower($2) == tolower(h) && $1 != "" { print $1; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
        fi
        if [ -z "$_nc_city" ] && [ -n "$_u_ep" ]; then
            _nc_city=$(awk -F'|' -v ip="$_u_ep" 'NR > 1 && $3 == ip && $1 != "" { print $1; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
        fi
        [ -n "$_nc_city" ] && city_target="$_nc_city"
    fi

    if [ -z "$city_target" ]; then
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) could not determine current city; keeping current endpoint"
        return 0
    fi

    local lookup_h="${HELPERS_DIR}/lookup_city.sh"
    if [ ! -f "$lookup_h" ]; then
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) could not resolve ${city_target}; keeping current endpoint"
        return 0
    fi

    local _fp=0
    [ "$mode" = "pool" ] && _fp=1
    local _own_lock=0
    if ! is_wgopilot_lock_held_by_lineage; then
        if ! acquire_wgopilot_lock "sync_gate_mode" 5; then
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) deferred; another operation holds lock"
            return 1
        fi
        _own_lock=1
    fi
    local res_out="" res_type="" res_host="" res_ip="" res_ep="" res_pk="" _rl
    if [ "$_tun_stalled" = "1" ]; then
        local _st_tmp="/tmp/wgp_sync_lookup.$$"
        WGOPILOT_TUNNEL_STALLED="$_tun_stalled" WGOPILOT_FORCE_POOL="$_fp" run_with_timeout 12 "$lookup_h" "$city_target" >"$_st_tmp" 2>/dev/null
        res_out=$(cat "$_st_tmp" 2>/dev/null)
        rm -f "$_st_tmp" 2>/dev/null
    else
        res_out=$(WGOPILOT_TUNNEL_STALLED="$_tun_stalled" WGOPILOT_FORCE_POOL="$_fp" "$lookup_h" "$city_target" 2>/dev/null)
    fi
    [ "$_own_lock" = "1" ] && refresh_wgopilot_lock 2>/dev/null || true
    while IFS= read -r _rl || [ -n "$_rl" ]; do
        case "$_rl" in
            TYPE=*)     res_type="${_rl#*=}" ;;
            HOSTNAME=*) res_host="${_rl#*=}" ;;
            IP=*)       res_ip="${_rl#*=}" ;;
            ENDPOINT=*) res_ep="${_rl#*=}" ;;
            PUBKEY=*)   res_pk="${_rl#*=}" ;;
        esac
    done <<EOF
$res_out
EOF
    if [ "$res_type" != "RESOLVED" ] || [ -z "$res_host" ]; then
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) could not resolve ${city_target}; keeping current endpoint"
        [ "$_own_lock" = "1" ] && release_wgopilot_lock
        return 0
    fi
    [ -z "$res_ip" ] && res_ip=$(parse_endpoint_host "$res_ep")
    if [ -n "$res_ip" ] && ! is_valid_ipv4 "$res_ip" && ! is_valid_ipv6 "$res_ip"; then
        local _res_ip_resolved=""
        _res_ip_resolved=$(WGOPILOT_TUNNEL_STALLED="$_tun_stalled" resolve_domain_ip "$res_ip" 2>/dev/null)
        if is_valid_ipv4 "$_res_ip_resolved" || is_valid_ipv6 "$_res_ip_resolved"; then
            res_ip="$_res_ip_resolved"
        else
            res_ip=""
        fi
    fi
    if ! { is_valid_ipv4 "$res_ip" || is_valid_ipv6 "$res_ip"; } || ! is_wireguard_key_valid "$res_pk"; then
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) could not resolve ${city_target}; keeping current endpoint"
        [ "$_own_lock" = "1" ] && release_wgopilot_lock
        return 0
    fi

    local curr_ep=$(uci -q get "network.${iface}.endpoint_host")
    local curr_port=$(uci -q get "network.${iface}.endpoint_port")
    local curr_pk=$(uci -q get "network.${iface}.public_key")
    local curr_psk=$(get_uci_wg_peer_opt "$iface" "preshared_key")
    local tun_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")

    # Fallback to live wg/awg peer if UCI lacked public_key/endpoint_host
    if { [ -z "$curr_pk" ] || [ -z "$curr_ep" ]; } && command -v "$_wgb" >/dev/null 2>&1; then
        local _wg_cur_ln="" _wg_cur_pk="" _wg_cur_ep=""
        _wg_cur_ln=$("$_wgb" show "$iface" dump 2>/dev/null | awk 'NR==2 {print $1 "|" $3}')
        if [ -n "$_wg_cur_ln" ]; then
            _wg_cur_pk="${_wg_cur_ln%%|*}"
            _wg_cur_ep="${_wg_cur_ln#*|}"
            [ -z "$curr_pk" ] && is_wireguard_key_valid "$_wg_cur_pk" && curr_pk="$_wg_cur_pk"
            if [ -z "$curr_ep" ] && [ -n "$_wg_cur_ep" ] && [ "$_wg_cur_ep" != "(none)" ]; then
                curr_ep=$(parse_endpoint_host "$_wg_cur_ep")
                [ -z "$curr_port" ] && curr_port=$(parse_endpoint_port "$_wg_cur_ep")
            fi
        fi
    fi

    local _curr_was_connected=0 _curr_hs_ts=0
    if [ -n "$curr_pk" ] && is_wireguard_key_valid "$curr_pk" && command -v "$_wgb" >/dev/null 2>&1; then
        _curr_hs_ts=$("$_wgb" show "$iface" latest-handshakes 2>/dev/null | awk -v pk="$curr_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
        [ -n "$_curr_hs_ts" ] && [ "$_curr_hs_ts" -gt 0 ] 2>/dev/null && _curr_was_connected=1
    fi

    if [ "$res_ip" != "$curr_ep" ] || [ "$res_pk" != "$curr_pk" ]; then
        local wan_gw=$(detect_wan_gw)
        local wan_dev=$(detect_wan_dev)
        local ep_port=$(get_config_value "WG_ENDPOINT_PORT" "")
        case "$ep_port" in
            ""|"0"|"auto")
                [ -n "$res_ep" ] && ep_port=$(parse_endpoint_port "$res_ep")
                if [ -z "$ep_port" ]; then
                    local _p_sc="${PROVIDER_SCRIPT:-$(get_provider_script "${PROVIDER:-nordvpn}")}"
                    [ -f "$_p_sc" ] && ep_port=$(sh "$_p_sc" get_default_port 2>/dev/null)
                fi
                ep_port="${ep_port:-${DEFAULT_WG_PORT:-51820}}"
                ;;
        esac
        local aips_ovr=$(get_config_value "ALLOWED_IPS_OVERRIDE" "")
        local aips="0.0.0.0/1,128.0.0.0/1"
        if [ -n "$aips_ovr" ] && [ "$aips_ovr" != "auto" ]; then
            aips=$(printf '%s' "$(_expand_wg_default_allowed_ips "$aips_ovr")" | tr ' ' ',')
        elif [ "$(get_config_value "IPV6_MODE" "block")" = "tunnel" ]; then
            local v6_c=""
            type resolve_tunnel_ipv6_cidr >/dev/null 2>&1 && v6_c=$(resolve_tunnel_ipv6_cidr "${PROVIDER:-nordvpn}" 2>/dev/null)
            [ -n "$v6_c" ] && aips="0.0.0.0/1,128.0.0.0/1,::/0" || aips="0.0.0.0/1,128.0.0.0/1"
        fi
        local nhr=$(get_config_value "WG_NOHOSTROUTE" "0")
        local ka_val="${KEEPALIVE:-25}"
        local adv_psk=$(get_wg_preshared_key)

        [ "$nhr" != "1" ] && pin_endpoint_route "$res_ip" "$wan_gw" "$wan_dev"
        local _sg_peer_sec
        _sg_peer_sec=$(get_uci_wg_peer_section "$iface")
        uci set "network.${iface}.endpoint_host=$res_ip" 2>/dev/null
        uci set "network.${iface}.endpoint_port=$ep_port" 2>/dev/null
        uci set "network.${iface}.public_key=$res_pk" 2>/dev/null
        uci set "network.${_sg_peer_sec}.endpoint_host=$res_ip" 2>/dev/null
        uci set "network.${_sg_peer_sec}.endpoint_port=$ep_port" 2>/dev/null
        uci set "network.${_sg_peer_sec}.public_key=$res_pk" 2>/dev/null
        uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null

        if ! echo "$tun_proto" | grep -q '^openvpn'; then
            local _swap_ts _prev_res_hs=0 _live_p=""
            _swap_ts=$(date +%s 2>/dev/null | tr -dc '0-9')
            _swap_ts=${_swap_ts:-0}
            _prev_res_hs=$("$_wgb" show "$iface" latest-handshakes 2>/dev/null | awk -v pk="$res_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
            _prev_res_hs=${_prev_res_hs:-0}

            for _live_p in $("$_wgb" show "$iface" peers 2>/dev/null); do
                [ -n "$_live_p" ] && [ "$_live_p" != "$res_pk" ] && "$_wgb" set "$iface" peer "$_live_p" remove 2>/dev/null
            done

            local _res_ep_fmt
            _res_ep_fmt=$(format_endpoint_host_port "$res_ip" "$ep_port")
            if [ -n "$adv_psk" ] && [ "$adv_psk" != "none" ] && [ "$adv_psk" != "auto" ] && [ "$adv_psk" != "0" ] && is_wireguard_key_valid "$adv_psk"; then
                local _sg_psk_f="/tmp/wgopilot_sg_psk.$$.tmp"
                ( umask 077; printf '%s\n' "$adv_psk" > "$_sg_psk_f" )
                "$_wgb" set "$iface" peer "$res_pk" preshared-key "$_sg_psk_f" endpoint "$_res_ep_fmt" allowed-ips "$aips" persistent-keepalive "$ka_val" 2>/dev/null
                shred_file "$_sg_psk_f"
            else
                "$_wgb" set "$iface" peer "$res_pk" endpoint "$_res_ep_fmt" allowed-ips "$aips" persistent-keepalive "$ka_val" 2>/dev/null
            fi

            ping -c 1 -W 2 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
            local _hs_ok=0 _hs_w=0 _hs_max=8 _hs_usleep=0 _cur_hs_ts=0
            if command -v usleep >/dev/null 2>&1; then
                _hs_usleep=1
                _hs_max=32
            fi
            while [ $_hs_w -lt $_hs_max ]; do
                if [ "$_own_lock" = "1" ] && { [ "$_hs_usleep" -eq 0 ] || [ $((_hs_w % 4)) -eq 0 ]; }; then
                    refresh_wgopilot_lock 2>/dev/null || true
                fi
                _cur_hs_ts=$("$_wgb" show "$iface" latest-handshakes 2>/dev/null | awk -v pk="$res_pk" '$1==pk {print $2; exit}' | tr -dc '0-9')
                _cur_hs_ts=${_cur_hs_ts:-0}
                if [ "$_cur_hs_ts" -gt 0 ] 2>/dev/null && [ "$_cur_hs_ts" -gt "$_prev_res_hs" ] 2>/dev/null && [ "$_cur_hs_ts" -ge "$_swap_ts" ] 2>/dev/null; then
                    _hs_ok=1
                    break
                fi
                if [ "$_hs_usleep" -eq 1 ]; then
                    usleep 250000 2>/dev/null || sleep 1
                else
                    sleep 1
                fi
                _hs_w=$((_hs_w + 1))
                if { [ "$_hs_usleep" -eq 1 ] && [ "$_hs_w" -eq 16 ]; } || { [ "$_hs_usleep" -eq 0 ] && [ "$_hs_w" -eq 4 ]; }; then
                    ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
                fi
            done

            if [ $_hs_ok -ne 1 ]; then
                if [ -n "$curr_ep" ] && [ -n "$curr_pk" ] && is_wireguard_key_valid "$curr_pk"; then
                    uci set "network.${iface}.endpoint_host=$curr_ep" 2>/dev/null
                    uci set "network.${iface}.endpoint_port=${curr_port:-51820}" 2>/dev/null
                    uci set "network.${iface}.public_key=$curr_pk" 2>/dev/null
                    uci set "network.${_sg_peer_sec}.endpoint_host=$curr_ep" 2>/dev/null
                    uci set "network.${_sg_peer_sec}.endpoint_port=${curr_port:-51820}" 2>/dev/null
                    uci set "network.${_sg_peer_sec}.public_key=$curr_pk" 2>/dev/null
                    uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null
                    [ "$nhr" != "1" ] && pin_endpoint_route "$curr_ep" "$wan_gw" "$wan_dev" >/dev/null 2>&1
                    for _live_p in $("$_wgb" show "$iface" peers 2>/dev/null); do
                        [ -n "$_live_p" ] && [ "$_live_p" != "$curr_pk" ] && "$_wgb" set "$iface" peer "$_live_p" remove 2>/dev/null
                    done
                    local _rb_ep_fmt
                    _rb_ep_fmt=$(format_endpoint_host_port "$curr_ep" "${curr_port:-51820}")
                    if [ -n "$curr_psk" ] && is_wireguard_key_valid "$curr_psk"; then
                        local _rb_psk_f="/tmp/wgopilot_sg_rb_psk.$$.tmp"
                        ( umask 077; printf '%s\n' "$curr_psk" > "$_rb_psk_f" )
                        "$_wgb" set "$iface" peer "$curr_pk" preshared-key "$_rb_psk_f" endpoint "$_rb_ep_fmt" allowed-ips "$aips" persistent-keepalive "$ka_val" 2>/dev/null
                        shred_file "$_rb_psk_f"
                    else
                        "$_wgb" set "$iface" peer "$curr_pk" preshared-key /dev/null endpoint "$_rb_ep_fmt" allowed-ips "$aips" persistent-keepalive "$ka_val" 2>/dev/null
                    fi
                    clean_stale_routes "$iface" "$wan_gw" "$wan_dev" >/dev/null 2>&1
                fi
                rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_geo.cache 2>/dev/null
                if [ "$_curr_was_connected" = "1" ] && [ -n "$curr_ep" ]; then
                    syslog_wgopilot "warn" "ROLLBACK" "Gate Mode switch (${mode}) candidate ${res_host} (${res_ip}) failed handshake within 8s; rolled back to ${curr_ep}"
                    type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "ROLLBACK" "${curr_ep}" "Gate Mode switch (${mode}) candidate ${res_host} failed handshake within 8s; rolled back to ${curr_ep}"
                else
                    type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$iface" "Gate Mode switch (${mode}) candidate ${res_host} did not complete handshake within 8s; keeping current endpoint"
                fi
                [ "$_own_lock" = "1" ] && release_wgopilot_lock
                return 1
            fi
        fi

        set_active_session_var "ACTIVE_HOSTNAME" "$res_host"
        set_active_session_var "ACTIVE_SERVER_ID" "$res_host"
        set_active_session_var "ACTIVE_DESC" "$res_host"
        set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" "$res_host"
        set_active_session_var "ACTIVE_IP" "$res_ip"
        set_active_session_var "ACTIVE_PUBKEY" "$res_pk"
        set_active_session_var "ACTIVE_EXTERNAL_IP" ""
        set_active_session_var "LAST_HOSTNAME" "$res_host"
        set_active_session_var "LAST_SERVER_ID" "$res_host"
        set_active_session_var "LAST_IP" "$res_ip"
        set_active_session_var "LAST_PUBKEY" "$res_pk"
        set_config_value "LAST_ENDPOINT_DOMAIN" "$res_host"
        rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_geo.cache 2>/dev/null
        clean_stale_routes "$iface" "$wan_gw" "$wan_dev" >/dev/null 2>&1
        flush_wan_conntrack >/dev/null 2>&1
        ( ( get_active_geo 1 ) </dev/null >/dev/null 2>&1 & )
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "$res_host" "Gate Mode switch (${mode}) synced active tunnel to ${res_host} (${res_ip})"
        [ "$_own_lock" = "1" ] && release_wgopilot_lock
    else
        set_active_session_var "ACTIVE_HOSTNAME" "$res_host"
        set_active_session_var "ACTIVE_SERVER_ID" "$res_host"
        set_active_session_var "ACTIVE_DESC" "$res_host"
        set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" "$res_host"
        set_active_session_var "LAST_HOSTNAME" "$res_host"
        set_active_session_var "LAST_SERVER_ID" "$res_host"
        set_config_value "LAST_ENDPOINT_DOMAIN" "$res_host"
        rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_geo.cache 2>/dev/null
        [ "$_own_lock" = "1" ] && release_wgopilot_lock
    fi
    persist_active_session
    return 0
}

cycle_gate_select_mode() {
    local grp
    grp=$(normalize_server_group_key "$(get_config_value "SERVER_GROUP" "standard")")
    if [ "$grp" = "dedicated" ]; then
        echo "dedicated"
        return 0
    fi

    local curr=$(get_gate_select_mode)
    local prov="${PROVIDER:-nordvpn}"
    local next_mode="server"

    # Only standard group can use pool gateways
    if provider_supports_pools "$prov" && [ "$grp" = "standard" ]; then
        case "$curr" in
            pool) next_mode="server" ;;
            server) next_mode="manual" ;;
            manual|*) next_mode="pool" ;;
        esac
    else
        case "$curr" in
            server) next_mode="manual" ;;
            manual|*) next_mode="server" ;;
        esac
    fi

    GATE_SELECT="$next_mode"
    set_config_value "GATE_SELECT" "$next_mode"

    if [ "$next_mode" = "manual" ]; then
        USE_RECOMMENDED=0
        set_config_value "USE_RECOMMENDED" "0"
    else
        USE_RECOMMENDED=1
        set_config_value "USE_RECOMMENDED" "1"
    fi
    sync_active_tunnel_to_gate_mode "$next_mode" >/dev/null 2>&1
    echo "$next_mode"
}

# ==============================================================================
# Source Interactive CLI Menus, Navigation & Interface Search sub-library
if [ "${WGOPILOT_NO_TUI:-0}" != "1" ] && [ -f "${HELPERS_DIR}/lib/tui_and_menus.sh" ]; then
    . "${HELPERS_DIR}/lib/tui_and_menus.sh"
else
    # Lightweight non-interactive stubs for lib/tui_and_menus.sh
    is_interactive_tty() { return 1; }
    read_choice() { return 1; }
    set_last_msg() { WGOPILOT_LAST_MSG="$1"; }
    echo_last_msg() { return 0; }
    print_change() { return 0; }
    confirm_killswitch_off() { return 1; }
    is_away_mode_active() {
        local _rg
        _rg=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
        [ "$_rg" = "1" ] || [ "$_rg" = "true" ]
    }
    confirm_away_mode_change() { return 0; }
    confirm_disconnect_with_ks() { return 0; }
    next_actions() { NEXT_ACT=""; return 0; }
    get_vpn_pause_status_label() { return 1; }
    interactive_pause_vpn_menu() { return 0; }
    tool_label() { return 0; }
    launch_tool() { return 0; }
    related_tool_ids() { return 0; }
    echo_related_hint() { return 0; }
    related_tools_menu() { return 0; }
    cli_interface_search() { return 0; }
    post_connect_actions() { return 0; }
    select_server_group() { return 0; }
    select_gate_select_mode() { return 0; }
    run_with_spinner() { shift; "$@"; }
    show_static_mode_advisory() { return 0; }
    if [ "${WGOPILOT_NO_TUI:-0}" = "1" ]; then
        pause() { return 0; }
        clear_screen() { return 0; }
        hr() { return 0; }
    fi
fi

normalize_dns_list() {
    echo "$1" | tr ',\r\t\n' '    ' | awk '{for(i=1;i<=NF;i++) printf "%s%s", $i, (i==NF?"":" "); print ""}'
}

_filter_ipv4_dns_list() {
    local _in="$1" _out="" _d
    for _d in $_in; do
        case "$_d" in
            *:*) continue ;;
            *) _out="${_out:+${_out} }${_d}" ;;
        esac
    done
    echo "$_out"
}

format_dns_for_conf() {
    local norm=$(normalize_dns_list "$1")
    echo "$norm" | sed 's/ /, /g'
}

normalize_cidr_list() {
    echo "$1" | tr ',\r\t\n' '    ' | awk '{for(i=1;i<=NF;i++) printf "%s%s", $i, (i==NF?"":" "); print ""}'
}

format_cidr_for_conf() {
    local norm=$(normalize_cidr_list "$1")
    echo "$norm" | sed 's/ /, /g'
}

normalize_cidr_list_for_uci() {
    local raw=$(normalize_cidr_list "$1")
    local allow_v6="${2:-0}"
    local out=""
    for item in $raw; do
        case "$item" in
            *:*)
                [ "$allow_v6" = "1" ] || continue
                case "$item" in
                    */*) ;;
                    *) is_valid_ipv6 "$item" && item="${item}/128" ;;
                esac
                if is_valid_ipv6_cidr "$item"; then
                    [ -z "$out" ] && out="$item" || out="${out} ${item}"
                fi
                ;;
            *)
                case "$item" in
                    */*) ;;
                    *) is_valid_ipv4 "$item" && item="${item}/32" ;;
                esac
                if is_valid_ipv4_cidr "$item"; then
                    [ -z "$out" ] && out="$item" || out="${out} ${item}"
                fi
                ;;
        esac
    done
    echo "$out"
}

normalize_ipv4_cidr_list() {
    normalize_cidr_list_for_uci "$1" 0
}

_expand_wg_default_allowed_ips() {
    local _raw="$1" _out="" _tok=""
    for _tok in $_raw; do
        if [ "$_tok" = "0.0.0.0/0" ]; then
            _out="${_out:+${_out} }0.0.0.0/1 128.0.0.0/1"
        else
            _out="${_out:+${_out} }${_tok}"
        fi
    done
    printf '%s\n' "${_out:-0.0.0.0/1 128.0.0.0/1}"
}

_safe_del_v6_unreachable_default() {
    local _m="${1:-1}"
    if ip -6 route show default 2>/dev/null | grep -qE "unreachable[[:space:]]+default([[:space:]]|$).*metric[[:space:]]+${_m}([[:space:]]|$)"; then
        ip -6 route del unreachable default metric "$_m" 2>/dev/null || true
    fi
}

extract_ipv6_cidr_list() {
    local raw=$(normalize_cidr_list "$1")
    local out=""
    for item in $raw; do
        case "$item" in
            *:*)
                case "$item" in
                    */*) ;;
                    *) is_valid_ipv6 "$item" && item="${item}/128" ;;
                esac
                if is_valid_ipv6_cidr "$item"; then
                    [ -z "$out" ] && out="$item" || out="${out} ${item}"
                fi
                ;;
        esac
    done
    echo "$out"
}

parse_endpoint_host() {
    local ep="$1"
    case "$ep" in *[$_WS]*) ep=$(printf '%s' "$ep" | tr -d ' \t\r') ;; esac
    [ -z "$ep" ] && return 0
    case "$ep" in
        \[*\]:*|\[*\])
            local _h="${ep#\[}"
            printf '%s\n' "${_h%%\]*}"
            ;;
        *:*:*)
            # Unbracketed IPv6 literal
            printf '%s\n' "$ep"
            ;;
        *)
            printf '%s\n' "${ep%%:*}"
            ;;
    esac
}

parse_endpoint_port() {
    local ep="$1"
    case "$ep" in *[$_WS]*) ep=$(printf '%s' "$ep" | tr -d ' \t\r') ;; esac
    [ -z "$ep" ] && return 0
    case "$ep" in
        \[*\]:*)
            printf '%s\n' "${ep##*\]:}"
            ;;
        \[*\]|*:*:*)
            echo ""
            ;;
        *:*)
            printf '%s\n' "${ep#*:}"
            ;;
        *)
            echo ""
            ;;
    esac
}

format_endpoint_host_port() {
    local host="$1"
    local port="${2:-51820}"
    case "$host" in *[$_WS]*|*\[*|*\]*) host=$(printf '%s' "$host" | tr -d ' \t\r[]') ;; esac
    case "$port" in *[$_WS]*) port=$(printf '%s' "$port" | tr -d ' \t\r') ;; esac
    [ -z "$port" ] && port="51820"
    case "$host" in
        *:*)
            echo "[${host}]:${port}"
            ;;
        *)
            echo "${host}:${port}"
            ;;
    esac
}

format_bytes() {
    local b="${1:-0}"
    b=$(echo "$b" | tr -dc '0-9')
    b=${b:-0}
    awk -v b="$b" 'BEGIN {
        if (b >= 1073741824) printf "%.2f GB\n", b / 1073741824
        else if (b >= 1048576) printf "%.2f MB\n", b / 1048576
        else if (b >= 1024) printf "%.1f KB\n", b / 1024
        else printf "%d B\n", b
    }'
}

format_seconds() {
    local s="${1:-0}"
    s=$(echo "$s" | tr -dc '0-9')
    s=${s:-0}
    if [ "$s" -ge 86400 ]; then
        echo "$((s / 86400))d"
    elif [ "$s" -ge 3600 ]; then
        echo "$((s / 3600))h"
    elif [ "$s" -ge 60 ]; then
        echo "$((s / 60))m"
    else
        echo "${s}s"
    fi
}

validate_dns_list() {
    local norm=$(normalize_dns_list "$1")
    [ -z "$norm" ] && return 1
    for ip in $norm; do
        if ! is_valid_ipv4 "$ip" && ! is_valid_ipv6 "$ip"; then
            return 1
        fi
    done
    echo "$norm"
    return 0
}

is_known_provider_dns() {
    local dns_to_check
    dns_to_check=$(normalize_dns_list "$1")
    [ -z "$dns_to_check" ] && return 0 # Empty or unset treated as provider/default

    local pdir="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}"
    if [ "${_WGP_PCAP_DIR:-}" != "$pdir" ] || [ "${_WGP_ALL_PROV_DNS_LOADED:-0}" != "1" ]; then
        _WGP_PCAP_DIR="$pdir"
        local p_all_dns="" p bname p_d p_ex
        for p in "${pdir}"/*.sh; do
            [ -f "$p" ] || continue
            bname=$(basename "$p" .sh)
            [ "$bname" = "custom" ] && continue
            p_d=$(provider_cap "$bname" get_default_dns "")
            [ -n "$p_d" ] && p_all_dns="${p_all_dns} ${p_d}"
            p_ex=$(provider_cap "$bname" get_extra_known_dns "")
            [ -n "$p_ex" ] && p_all_dns="${p_all_dns} ${p_ex}"
        done
        _WGP_ALL_PROV_DNS=$(normalize_dns_list "$p_all_dns")
        _WGP_ALL_PROV_DNS_LOADED=1
    fi

    # Check each IP in dns_to_check
    local ip
    for ip in $dns_to_check; do
        case " $_WGP_ALL_PROV_DNS " in
            *" $ip "*) ;; # Known provider DNS IP
            *) return 1 ;; # Custom / non-provider IP found
        esac
    done
    return 0
}

get_provider_default_dns() {
    local p="${1:-${PROVIDER:-nordvpn}}"
    if ! is_provider_automated "$p"; then
        return 0
    fi
    local p_script=$(get_provider_script "$p")
    if [ -f "$p_script" ]; then
        sh "$p_script" get_default_dns 2>/dev/null
    fi
}

get_current_effective_dns() {
    local iface="${1:-${INTERFACE:-wgopilot}}"
    local cfg_dns=$(normalize_dns_list "$(get_config_value "DNS" "")")
    local uci_dns=$(normalize_dns_list "$(uci -q get network.${iface}.dns 2>/dev/null)")
    if [ -n "$cfg_dns" ] && ! is_known_provider_dns "$cfg_dns"; then
        echo "$cfg_dns"
    elif [ -n "$uci_dns" ]; then
        echo "$uci_dns"
    elif [ -n "$cfg_dns" ]; then
        echo "$cfg_dns"
    else
        local p_def=$(normalize_dns_list "$(get_provider_default_dns)")
        [ -n "$p_def" ] && echo "$p_def" || echo "System / ISP"
    fi
}

sync_wgopilot_resolv_file() {
    local iface="${1:-${INTERFACE:-$(detect_interface)}}"
    local dns_list=$(get_current_effective_dns "$iface")
    if [ -z "$dns_list" ] || [ "$dns_list" = "System / ISP" ]; then
        dns_list=$(normalize_dns_list "$(get_provider_default_dns)")
        [ -z "$dns_list" ] && dns_list="${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}"
    fi
    local _v6_m="" _has_tun_v6=0
    if command -v get_ipv6_mode >/dev/null 2>&1; then
        _v6_m=$(get_ipv6_mode 2>/dev/null)
    else
        _v6_m=$(get_config_value "IPV6_MODE" "block")
    fi
    if [ "$_v6_m" = "tunnel" ]; then
        local _tun_addrs=""
        _tun_addrs=$(uci -q get "network.${iface}.addresses" 2>/dev/null)
        case "$_tun_addrs" in
            *:*) _has_tun_v6=1 ;;
        esac
        if [ "$_has_tun_v6" -eq 0 ] && ip -6 addr show dev "$iface" scope global 2>/dev/null | grep -q 'inet6 '; then
            _has_tun_v6=1
        fi
        if [ "$_has_tun_v6" -eq 0 ] && [ -d /sys/class/net/tun_ovpn ] && ip -6 addr show dev tun_ovpn scope global 2>/dev/null | grep -q 'inet6 '; then
            _has_tun_v6=1
        fi
    fi
    if [ "$_v6_m" != "tunnel" ] || [ "$_has_tun_v6" -eq 0 ]; then
        local _v4_dns=$(_filter_ipv4_dns_list "$dns_list")
        if [ -n "$_v4_dns" ]; then
            dns_list="$_v4_dns"
        else
            local _p4=$(_filter_ipv4_dns_list "$(normalize_dns_list "$(get_provider_default_dns)")")
            dns_list="${_p4:-${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}}"
        fi
    fi
    mkdir -p /tmp/resolv.conf.d 2>/dev/null
    chmod 755 /tmp/resolv.conf.d 2>/dev/null
    local target_f="/tmp/resolv.conf.d/resolv.conf.wgopilot"
    local tmp_f="${target_f}.tmp.$$"
    printf "# Interface %s (WGOPilot strict DNS guard)\n" "$iface" > "$tmp_f" 2>/dev/null
    local d_ip
    for d_ip in $dns_list; do
        printf "nameserver %s\n" "$d_ip" >> "$tmp_f" 2>/dev/null
    done
    chmod 644 "$tmp_f" 2>/dev/null
    local changed=0
    if [ ! -f "$target_f" ] || ! cmp -s "$tmp_f" "$target_f" 2>/dev/null; then
        mv -f "$tmp_f" "$target_f" 2>/dev/null
        changed=1
    else
        rm -f "$tmp_f" 2>/dev/null
    fi
    chmod 644 "$target_f" 2>/dev/null
    # Ensure router-local /tmp/resolv.conf points to local dnsmasq (127.0.0.1) so router-origin DNS queries
    # never bypass the VPN tunnel out WAN when resolv.conf.auto still contains stale WAN nameservers
    if [ -L /tmp/resolv.conf ] || ! grep -q '^nameserver 127\.0\.0\.1' /tmp/resolv.conf 2>/dev/null; then
        rm -f /tmp/resolv.conf 2>/dev/null
        printf "search lan\nnameserver 127.0.0.1\nnameserver ::1\n" > /tmp/resolv.conf 2>/dev/null
    fi
    chmod 644 /tmp/resolv.conf 2>/dev/null
    # Note: RFC 8880 synthetic records are handled without invalid UCI rebind_whitelist option.
    [ "$changed" -eq 1 ] && return 0
    return 1
}

enforce_no_isp_peerdns() {
    local enable="${1:-1}"
    local iface="${2:-${INTERFACE:-$(detect_interface)}}"
    local wan_iface=$(detect_wan_iface_name)
    local wan6_iface="${wan_iface}6"
    local _has_wan6=0
    if uci -q get "network.${wan6_iface}" >/dev/null 2>&1; then
        _has_wan6=1
    elif uci -q get network.wan6 >/dev/null 2>&1; then
        wan6_iface="wan6"
        _has_wan6=1
    fi
    local changed=0
    local dhcp_uci_changed=0
    local resolv_changed=0

    if [ "$enable" = "1" ]; then
        if [ -n "$wan_iface" ] && uci -q get "network.${wan_iface}" >/dev/null 2>&1; then
            if [ -z "$(get_config_value "WAN_PREV_PEERDNS" "")" ]; then
                local prev_pd=$(uci -q get "network.${wan_iface}.peerdns")
                set_config_value "WAN_PREV_PEERDNS" "${prev_pd:-1}"
            fi
            if [ "$(uci -q get "network.${wan_iface}.peerdns")" != "0" ]; then
                uci set "network.${wan_iface}.peerdns=0" 2>/dev/null
                changed=1
            fi
        fi
        if [ "$_has_wan6" -eq 1 ]; then
            if [ -z "$(get_config_value "WAN6_PREV_PEERDNS" "")" ]; then
                local prev_pd6=$(uci -q get "network.${wan6_iface}.peerdns")
                set_config_value "WAN6_PREV_PEERDNS" "${prev_pd6:-1}"
            fi
            if [ "$(uci -q get "network.${wan6_iface}.peerdns")" != "0" ]; then
                uci set "network.${wan6_iface}.peerdns=0" 2>/dev/null
                changed=1
            fi
        fi
        if uci -q get "network.${iface}" >/dev/null 2>&1; then
            if [ "$(uci -q get "network.${iface}.dns_metric")" != "1" ]; then
                uci set "network.${iface}.dns_metric=1" 2>/dev/null
                changed=1
            fi
        fi
        sync_wgopilot_resolv_file "$iface" && resolv_changed=1
        local cur_noresolv=$(uci -q get dhcp.@dnsmasq[0].noresolv)
        if [ "$cur_noresolv" = "1" ]; then
            if ! pidof https-dns-proxy dnscrypt-proxy stubby smartdns AdGuardHome >/dev/null 2>&1; then
                set_config_value "DNSMASQ_PREV_NORESOLV" "1"
                uci -q delete dhcp.@dnsmasq[0].noresolv
                local dead_servers=""
                for srv in $(uci -q get dhcp.@dnsmasq[0].server); do
                    case "$srv" in
                        127.0.0.1#*|::1#*|127.0.0.1|::1)
                            dead_servers="${dead_servers} ${srv}"
                            uci -q del_list dhcp.@dnsmasq[0].server="$srv"
                            ;;
                    esac
                done
                if [ -n "$dead_servers" ]; then
                    set_config_value "DNSMASQ_PREV_LOCAL_FWD" "$(echo "$dead_servers" | awk '{$1=$1};1')"
                fi
                uci_commit_if_changed dhcp
                dhcp_uci_changed=1
            fi
        fi
        local cur_rf=$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)
        if [ -n "$cur_rf" ] && [ "$cur_rf" != "/tmp/resolv.conf.d/resolv.conf.wgopilot" ]; then
            if [ -z "$(get_config_value "DNSMASQ_PREV_RESOLVFILE" "")" ]; then
                set_config_value "DNSMASQ_PREV_RESOLVFILE" "$cur_rf"
            fi
        fi
        if [ "$cur_rf" != "/tmp/resolv.conf.d/resolv.conf.wgopilot" ]; then
            uci set dhcp.@dnsmasq[0].resolvfile="/tmp/resolv.conf.d/resolv.conf.wgopilot" 2>/dev/null
            uci_commit_if_changed dhcp
            dhcp_uci_changed=1
        fi
    else
        if [ "$(get_config_value "DNSMASQ_PREV_NORESOLV" "0")" = "1" ]; then
            if pidof https-dns-proxy dnscrypt-proxy stubby smartdns AdGuardHome >/dev/null 2>&1; then
                uci set dhcp.@dnsmasq[0].noresolv='1' 2>/dev/null
                local prev_fwd=$(get_config_value "DNSMASQ_PREV_LOCAL_FWD" "")
                if [ -n "$prev_fwd" ]; then
                    for srv in $prev_fwd; do
                        uci add_list dhcp.@dnsmasq[0].server="$srv" 2>/dev/null
                    done
                    remove_config_value "DNSMASQ_PREV_LOCAL_FWD"
                fi
                uci_commit_if_changed dhcp
                dhcp_uci_changed=1
            fi
            remove_config_value "DNSMASQ_PREV_NORESOLV"
        fi
        local orig_pd=$(get_config_value "WAN_PREV_PEERDNS" "1")
        local orig_pd6=$(get_config_value "WAN6_PREV_PEERDNS" "1")
        if [ -n "$wan_iface" ] && uci -q get "network.${wan_iface}" >/dev/null 2>&1; then
            if [ "$orig_pd" = "0" ]; then
                uci set "network.${wan_iface}.peerdns=0" 2>/dev/null
            else
                uci -q delete "network.${wan_iface}.peerdns" 2>/dev/null
            fi
            changed=1
        fi
        if [ "$_has_wan6" -eq 1 ]; then
            if [ "$orig_pd6" = "0" ]; then
                uci set "network.${wan6_iface}.peerdns=0" 2>/dev/null
            else
                uci -q delete "network.${wan6_iface}.peerdns" 2>/dev/null
            fi
            changed=1
        fi
        local orig_rf=$(get_config_value "DNSMASQ_PREV_RESOLVFILE" "/tmp/resolv.conf.d/resolv.conf.auto")
        [ -z "$orig_rf" ] && orig_rf="/tmp/resolv.conf.d/resolv.conf.auto"
        if [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" != "$orig_rf" ]; then
            uci set dhcp.@dnsmasq[0].resolvfile="$orig_rf" 2>/dev/null
            uci_commit_if_changed dhcp
            dhcp_uci_changed=1
        fi
        rm -f /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
        if [ -f /tmp/resolv.conf ] && ! [ -L /tmp/resolv.conf ] && [ -f /tmp/resolv.conf.d/resolv.conf.auto ]; then
            ln -sf /tmp/resolv.conf.d/resolv.conf.auto /tmp/resolv.conf 2>/dev/null
        fi
    fi

    if [ "$changed" -eq 1 ]; then
        uci_commit_if_changed network
        ubus call network reload >/dev/null 2>&1 || true
    fi
    if [ "$dhcp_uci_changed" -eq 1 ]; then
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
    elif [ "$resolv_changed" -eq 1 ]; then
        killall -HUP dnsmasq 2>/dev/null || /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
    fi
    return 0
}

set_dns_leak_guard() {
    local st="${1:-1}"
    set_config_value "DNS_HIJACK" "$st"
    ensure_vpn_firewall_zone
}

apply_dns_settings() {
    local target_prov="${1:-${PROVIDER:-nordvpn}}"
    local force_dns=$(normalize_dns_list "$2")
    local prompt_user="${3:-0}" # 1 = prompt user if custom DNS detected
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov_script=$(get_provider_script "$target_prov")
    local p_default_dns=$(normalize_dns_list "$(provider_cap "$target_prov" get_default_dns "")")

    if [ -n "$force_dns" ]; then
        uci set network.${iface}.dns="$force_dns"
        set_config_value "DNS" "$force_dns"
        enforce_no_isp_peerdns 1 "$iface"
        return 0
    fi

    # Read current DNS from config or UCI
    local cfg_dns=$(normalize_dns_list "$(get_config_value "DNS" "")")
    local uci_dns=$(normalize_dns_list "$(uci -q get network.${iface}.dns)")
    local curr_dns="$cfg_dns"
    [ -z "$curr_dns" ] && curr_dns="$uci_dns"

    # If either source has a non-provider (custom) DNS, treat as custom DNS
    if [ -n "$cfg_dns" ] && ! is_known_provider_dns "$cfg_dns"; then
        curr_dns="$cfg_dns"
    elif [ -n "$uci_dns" ] && ! is_known_provider_dns "$uci_dns"; then
        curr_dns="$uci_dns"
    fi

    if is_known_provider_dns "$curr_dns"; then
        # Currently using provider DNS (or empty); safe to update to new provider DNS
        if [ -n "$p_default_dns" ]; then
            uci set network.${iface}.dns="$p_default_dns"
            set_config_value "DNS" "$p_default_dns"
            echo "✓ DNS updated to ${target_prov} Private DNS (${p_default_dns})."
        fi
    else
        # Custom DNS configured by operator (e.g. AdGuard, NextDNS, 1.1.1.1)
        if [ "$prompt_user" = "1" ] && [ -t 0 ]; then
            echo ""
            echo "⚡ Custom DNS detected: ${curr_dns}"
            if confirm_prompt "Keep your custom DNS settings?" "y" "settings"; then
                echo "⏩ Retaining custom DNS (${curr_dns})."
                uci set network.${iface}.dns="$curr_dns"
                set_config_value "DNS" "$curr_dns"
            else
                uci set network.${iface}.dns="$p_default_dns"
                set_config_value "DNS" "$p_default_dns"
                echo "✓ Switched to ${target_prov} Private DNS (${p_default_dns})."
            fi
        else
            # Non-interactive / connecting: retain custom DNS
            uci set network.${iface}.dns="$curr_dns"
            set_config_value "DNS" "$curr_dns"
            echo "🛡️ Retaining custom DNS (${curr_dns})."
        fi
    fi
    enforce_no_isp_peerdns 1 "$iface"
}

get_config_value() {
    local key="$1"
    local default="$2"
    local file="${3:-$CONF_FILE}"
    if [ -f "$file" ]; then
        local _line val=""
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                "${key}="*)
                    val="${_line#*=}"
                    val="${val%"$_CR"}"
                    ;;
            esac
        done < "$file"
        if [ -n "$val" ]; then
            echo "$val"
            return 0
        fi
    fi
    echo "$default"
}

uci_commit_if_changed() {
    local pkg="$1"
    if [ -n "$(uci -q changes "$pkg" 2>/dev/null)" ]; then
        uci commit "$pkg" 2>/dev/null
        return $?
    fi
    return 0
}

preset_domains() {
    local q_key="$1"
    [ -z "$q_key" ] && return 1
    local p_file="${BYPASS_PRESETS_FILE:-${PATH_BYPASS_PRESETS:-/etc/wgopilot/bypass_presets.conf}}"
    if [ -s "$p_file" ]; then
        local custom_d=$(awk -F'|' -v k="$q_key" '$1 == k { res = $4 } END { if (res != "") print res }' "$p_file" 2>/dev/null)
        if [ -z "$custom_d" ] && [ "$q_key" = "tubi" ]; then
            custom_d=$(awk -F'|' '$1 == "fast" { res = $4 } END { if (res != "") print res }' "$p_file" 2>/dev/null)
        fi
        if [ -n "$custom_d" ]; then
            echo "$custom_d"
            return 0
        fi
    fi
    case "$q_key" in
        netflix) echo "netflix.com nflxvideo.net nflximg.net nflxext.com netflixdnstest0.com" ;;
        prime)   echo "primevideo.com amazonvideo.com aiv-cdn.net aiv-delivery.net atv-ps.amazon.com firetvcaptiveportal.com dp-gw-na.amazon.com mas-ext.amazon.com" ;;
        disney)  echo "disneyplus.com hulu.com bamgrid.com dssott.com disney-plus.net" ;;
        fast|tubi) echo "tubitv.com tubi.io tubi.video adrise.tv pluto.tv plutotv.net" ;;
        ai)      echo "googleapis.com daily-cloudcode-pa.googleapis.com antigravity-unleash.goog antigravity.google googleusercontent.com gstatic.com accounts.google.com gemini.google.com dl.google.com openai.com chatgpt.com claude.ai anthropic.com" ;;
        banking) echo "chase.com bankofamerica.com wellsfargo.com capitalone.com citi.com americanexpress.com" ;;
        *) return 1 ;;
    esac
}

stop_ovpn_before_wg_up() {
    _WAS_OVPN_ACTIVE=0
    _PREV_OVPN_PROF=""
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
        _WAS_OVPN_ACTIVE=1
        _PREV_OVPN_PROF=$(get_config_value "ACTIVE_OVPN_PROFILE" "")
    fi
    if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ] && { [ -f /tmp/wgopilot_ovpn.pid ] || ip link show tun_ovpn >/dev/null 2>&1 || [ "$_WAS_OVPN_ACTIVE" = "1" ]; }; then
        sh "${HELPERS_DIR}/openvpn_engine.sh" --down pre_up >/dev/null 2>&1 || true
    fi
}

print_preflight_nominal_banner() {
    echo "=========================================="
    echo "   ⛈️  FLIGHTS GROUNDED: SEVERE WEATHER   "
    echo "=========================================="
    echo " Skies (WAN)    : 🔴 Stormy (Offline)"
    echo " Runway (Tunnel): ⚪ Idle (Disconnected)"
    echo " Aircraft (Conf): 🟢 Nominal (Healthy)"
    echo "------------------------------------------"
    echo " Notice   : Upstream ISP/modem is offline."
    echo " Advisory : Check Ethernet cable or modem."
    echo "            VPN config left intact."
    echo "=========================================="
}

shred_file() {
    local f sz
    for f in "$@"; do
        [ -n "$f" ] && [ -f "$f" ] || continue
        if command -v shred >/dev/null 2>&1; then
            shred -u -z -n 1 "$f" 2>/dev/null || rm -f "$f"
        else
            sz=$(wc -c < "$f" 2>/dev/null | tr -dc '0-9')
            if [ -n "$sz" ] && [ "$sz" -gt 0 ] 2>/dev/null; then
                dd if=/dev/urandom of="$f" bs=1 count="$sz" conv=notrunc 2>/dev/null || true
            fi
            rm -f "$f"
        fi
    done
    return 0
}

trim_log_file() {
    local target_file="$1"
    local max_lines="${2:-100}"
    local keep_lines="${3:-$max_lines}"
    [ ! -f "$target_file" ] && return 0
    local line_count
    line_count=$(wc -l < "$target_file" 2>/dev/null)
    line_count=${line_count:-0}
    if [ "$line_count" -gt "$max_lines" ]; then
        local tmp_f="${target_file}.tmp.$$"
        tail -n "$keep_lines" "$target_file" > "$tmp_f" 2>/dev/null && mv -f "$tmp_f" "$target_file" 2>/dev/null || rm -f "$tmp_f" 2>/dev/null
    fi
}

is_cache_fresh() {
    local cache_file="$1"
    local ttl_secs="${2:-3600}"
    local min_bytes="${3:-1}"
    [ ! -f "$cache_file" ] && return 1

    if [ "$min_bytes" -gt 0 ]; then
        local f_size
        f_size=$(wgp_file_size "$cache_file" 0)
        [ "$f_size" -lt "$min_bytes" ] && return 1
    fi

    local now_epoch file_mtime age
    now_epoch=$(date '+%s' 2>/dev/null)
    [ -z "$now_epoch" ] && return 0
    file_mtime=$(wgp_file_mtime "$cache_file")
    [ -z "$file_mtime" ] && return 0

    age=$((now_epoch - file_mtime))
    [ "$age" -ge 0 ] 2>/dev/null && [ "$age" -lt "$ttl_secs" ] 2>/dev/null && return 0
    return 1
}

_acquire_conf_spinlock() {
    acquire_file_lock "conf" "${1:-5}"
}

_release_conf_spinlock() {
    release_file_lock "conf"
}

_restore_conf_traps() {
    local _saved="$1"
    trap - INT TERM
    [ -n "$_saved" ] && eval "$_saved"
}

# Batched config writer: single lock, single temp write, single shadow sync, single sync.
# Usage: set_config_values [--file <path>] KEY=VAL [KEY=VAL ...]
set_config_values() {
    local file="$CONF_FILE"
    if [ "${1:-}" = "--file" ] && [ -n "${2:-}" ]; then
        file="$2"
        shift 2
    fi
    [ $# -eq 0 ] && return 0

    local _arg _k _v _keys_re="" _norm_lines="" _first=1 _nl='
'
    for _arg in "$@"; do
        case "$_arg" in
            *=*) ;;
            *) continue ;;
        esac
        _k="${_arg%%=*}"
        _v="${_arg#*=}"
        [ -z "$_k" ] && continue
        _v=$(printf '%s' "$_v" | tr -d '\r\n')
        if is_debug_mode_active; then
            case "$_k" in
                *KEY*|*TOKEN*|*PASS*|*WEBHOOK*|*SECRET*) debug_trace "SET_CONFIG: ${_k}=[REDACTED-LEN:${#_v}] (${file})" ;;
                *) debug_trace "SET_CONFIG: ${_k}=${_v} (${file})" ;;
            esac
        fi
        if [ "$_first" -eq 1 ]; then
            _keys_re="$_k"
            _norm_lines="${_k}=${_v}"
            _first=0
        else
            _keys_re="${_keys_re}|${_k}"
            _norm_lines="${_norm_lines}${_nl}${_k}=${_v}"
        fi
    done
    [ "$_first" -eq 1 ] && return 0

    local dir
    dir=$(dirname "$file")
    [ -d "$dir" ] || mkdir -p "$dir" 2>/dev/null
    case "$dir" in
        /tmp|/tmp/*|/var|/var/*|/dev/shm|/dev/shm/*) ;;
        *)
            if grep -qE '[[:space:]]/overlay[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*,)?ro(,|[[:space:]]|$)' /proc/mounts 2>/dev/null; then
                logger -t wgopilot -p user.err "Cannot write config: /overlay is mounted read-only (EROFS)"
                return 1
            fi
            ;;
    esac
    if [ ! -d "$dir" ]; then
        logger -t wgopilot -p user.err "Cannot write config: target directory ${dir} does not exist"
        return 1
    fi

    local _sc_prev_traps=""
    _sc_prev_traps=$(trap 2>/dev/null)
    if ! _acquire_conf_spinlock; then
        logger -t wgopilot -p user.err "Config spinlock timeout writing batch to ${file}"
        return 1
    fi

    local old_u tmp_file
    old_u=$(umask)
    tmp_file="${file}.tmp.$$"
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 130' INT
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 143' TERM

    # Smart Flash Guard: skip write when every requested KEY=VAL already matches the live file
    if [ -f "$file" ]; then
        local _any_changed=0 _cur_line
        for _arg in "$@"; do
            case "$_arg" in *=*) ;; *) continue ;; esac
            _k="${_arg%%=*}"
            _v=$(printf '%s' "${_arg#*=}" | tr -d '\r\n')
            [ -z "$_k" ] && continue
            _cur_line=$(awk -v k="$_k" '{ eq = index($0, "="); if (eq > 1 && substr($0, 1, eq - 1) == k) last = $0 } END { printf "%s", last }' "$file" 2>/dev/null)
            if [ "$_cur_line" != "${_k}=${_v}" ]; then
                _any_changed=1
                break
            fi
        done
        if [ "$_any_changed" -eq 0 ]; then
            _release_conf_spinlock
            _restore_conf_traps "$_sc_prev_traps"
            return 0
        fi
    fi

    ensure_flash_headroom 32 >/dev/null 2>&1 || true
    umask 077
    local write_ok=0 _try=0
    while [ "$_try" -lt 2 ]; do
        if (
            if [ -f "$file" ]; then
                awk -v ks="$_keys_re" '
                    BEGIN { n = split(ks, a, "|"); for (i = 1; i <= n; i++) rm[a[i]] = 1 }
                    {
                        eq = index($0, "=")
                        if (eq > 1 && (substr($0, 1, eq - 1) in rm)) next
                        print
                    }
                ' "$file" 2>/dev/null || true
            fi
            printf '%s\n' "$_norm_lines"
        ) > "$tmp_file" 2>/dev/null && [ -s "$tmp_file" ]; then
            write_ok=1
            break
        fi
        rm -f "$tmp_file" 2>/dev/null
        [ "$_try" -eq 0 ] && ensure_flash_headroom 64 >/dev/null 2>&1 || true
        _try=$((_try + 1))
    done

    if [ "$write_ok" -eq 1 ] && [ -s "$tmp_file" ] && is_conf_file_healthy "$tmp_file" "$file"; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$tmp_file" "$file" 2>/dev/null; then
            chmod 600 "$file" 2>/dev/null || true
            [ "$file" = "$CONF_FILE" ] && _WGOP_CONF_VERIFIED_MTIME=""
            [ -n "$(_get_good_shadow_path "$file")" ] && sync_good_shadow_file "$file" --verified >/dev/null 2>&1 || true
            umask "$old_u"
            _release_conf_spinlock
            _restore_conf_traps "$_sc_prev_traps"
            return 0
        fi
    fi
    rm -f "$tmp_file" 2>/dev/null
    umask "$old_u"
    _release_conf_spinlock
    _restore_conf_traps "$_sc_prev_traps"
    logger -t wgopilot -p user.err "Failed to write config batch to ${file}: read-only filesystem, ENOSPC, or invalid file"
    return 1
}

set_config_value() {
    local key="$1"
    local value="$2"
    local file="${3:-$CONF_FILE}"
    value=$(printf '%s' "$value" | tr -d '\r\n')
    local dir="$(dirname "$file")"
    [ -d "$dir" ] || mkdir -p "$dir" 2>/dev/null

    if is_debug_mode_active; then
        case "$key" in
            *KEY*|*TOKEN*|*PASS*|*WEBHOOK*|*SECRET*) debug_trace "SET_CONFIG: ${key}=[REDACTED-LEN:${#value}] (${file})" ;;
            *) debug_trace "SET_CONFIG: ${key}=${value} (${file})" ;;
        esac
    fi

    case "$dir" in
        /tmp|/tmp/*|/var|/var/*|/dev/shm|/dev/shm/*) ;;
        *)
            if grep -qE '[[:space:]]/overlay[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*,)?ro(,|[[:space:]]|$)' /proc/mounts 2>/dev/null; then
                logger -t wgopilot -p user.err "Cannot write config: /overlay is mounted read-only (EROFS)"
                return 1
            fi
            ;;
    esac
    if [ ! -d "$dir" ]; then
        logger -t wgopilot -p user.err "Cannot write config: target directory ${dir} does not exist"
        return 1
    fi

    local _sc_prev_traps=""
    _sc_prev_traps=$(trap 2>/dev/null)
    if ! _acquire_conf_spinlock; then
        logger -t wgopilot -p user.err "Config spinlock timeout writing ${key} to ${file}"
        return 1
    fi

    local old_u=$(umask)
    local tmp_file="${file}.tmp.$$"
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 130' INT
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 143' TERM

    # Smart Flash Guard: Diff-before-write check to prevent redundant flash cycles
    if [ -f "$file" ]; then
        local cur_line
        cur_line=$(grep "^${key}=" "$file" 2>/dev/null | tail -n1)
        if [ "$cur_line" = "${key}=${value}" ]; then
            _release_conf_spinlock
            _restore_conf_traps "$_sc_prev_traps"
            return 0
        fi
    fi

    ensure_flash_headroom 32 >/dev/null 2>&1 || true
    umask 077
    local write_ok=0
    if (
        if [ -f "$file" ]; then
            grep -v "^${key}=" "$file" 2>/dev/null || true
        fi
        printf '%s\n' "${key}=${value}"
    ) > "$tmp_file" 2>/dev/null; then
        write_ok=1
    fi
    if [ "$write_ok" -ne 1 ] || [ ! -s "$tmp_file" ]; then
        rm -f "$tmp_file" 2>/dev/null
        ensure_flash_headroom 64 >/dev/null 2>&1 || true
        write_ok=0
        if (
            if [ -f "$file" ]; then
                grep -v "^${key}=" "$file" 2>/dev/null || true
            fi
            printf '%s\n' "${key}=${value}"
        ) > "$tmp_file" 2>/dev/null; then
            write_ok=1
        fi
    fi
    if [ "$write_ok" -eq 1 ] && [ -s "$tmp_file" ] && is_conf_file_healthy "$tmp_file" "$file"; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$tmp_file" "$file" 2>/dev/null; then
            chmod 600 "$file" 2>/dev/null || true
            [ "$file" = "$CONF_FILE" ] && _WGOP_CONF_VERIFIED_MTIME=""
            [ -n "$(_get_good_shadow_path "$file")" ] && sync_good_shadow_file "$file" --verified >/dev/null 2>&1 || true
            umask "$old_u"
            _release_conf_spinlock
            _restore_conf_traps "$_sc_prev_traps"
            return 0
        fi
    fi
    rm -f "$tmp_file" 2>/dev/null
    umask "$old_u"
    _release_conf_spinlock
    _restore_conf_traps "$_sc_prev_traps"
    logger -t wgopilot -p user.err "Failed to write config key ${key} to ${file}: read-only filesystem, ENOSPC, or invalid file"
    return 1
}

remove_config_value() {
    local key="$1"
    local file="${2:-$CONF_FILE}"
    [ -f "$file" ] || return 0
    local dir="$(dirname "$file")"

    case "$dir" in
        /tmp|/tmp/*|/var|/var/*|/dev/shm|/dev/shm/*) ;;
        *)
            if grep -qE '[[:space:]]/overlay[[:space:]]+[^[:space:]]+[[:space:]]+([^[:space:]]*,)?ro(,|[[:space:]]|$)' /proc/mounts 2>/dev/null; then
                logger -t wgopilot -p user.err "Cannot remove config: /overlay is mounted read-only (EROFS)"
                return 1
            fi
            ;;
    esac

    local _sc_prev_traps=""
    _sc_prev_traps=$(trap 2>/dev/null)
    if ! _acquire_conf_spinlock; then
        logger -t wgopilot -p user.err "Config spinlock timeout removing ${key} from ${file}"
        return 1
    fi

    local old_u=$(umask)
    local tmp_file="${file}.tmp.$$"
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 130' INT
    trap 'rm -f "$tmp_file" 2>/dev/null; _release_conf_spinlock; umask "$old_u" 2>/dev/null || true; _restore_conf_traps "$_sc_prev_traps"; exit 143' TERM

    # Smart Flash Guard: Avoid rewriting file if key does not exist
    if ! grep -q "^${key}=" "$file" 2>/dev/null; then
        _release_conf_spinlock
        _restore_conf_traps "$_sc_prev_traps"
        return 0
    fi

    ensure_flash_headroom 32 >/dev/null 2>&1 || true
    umask 077
    local _rm_rc=1 _rm_ok=0 _rm_verified="0"
    if { grep -v "^${key}=" "$file" 2>/dev/null || true; } > "$tmp_file" 2>/dev/null; then
        case "$file" in
            "$CONF_FILE"|*/wgopilot.conf)
                is_conf_file_healthy "$tmp_file" "$file" && { _rm_ok=1; _rm_verified="--verified"; }
                ;;
            *)
                local _bad_ctl
                _bad_ctl=$(LC_ALL=C tr -dc '\000-\010\013\014\016-\037\177' < "$tmp_file" 2>/dev/null | wc -c | tr -dc '0-9')
                [ -f "$tmp_file" ] && [ "${_bad_ctl:-1}" = "0" ] && _rm_ok=1
                ;;
        esac
    fi
    if [ "$_rm_ok" -eq 1 ]; then
        chmod 600 "$tmp_file" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$tmp_file" "$file" 2>/dev/null; then
            chmod 600 "$file" 2>/dev/null || true
            [ "$file" = "$CONF_FILE" ] && _WGOP_CONF_VERIFIED_MTIME=""
            [ -n "$(_get_good_shadow_path "$file")" ] && sync_good_shadow_file "$file" "$_rm_verified" >/dev/null 2>&1 || true
            _rm_rc=0
        else
            rm -f "$tmp_file" 2>/dev/null
        fi
    else
        rm -f "$tmp_file" 2>/dev/null
    fi
    umask "$old_u"
    _release_conf_spinlock
    _restore_conf_traps "$_sc_prev_traps"
    return "$_rm_rc"
}

# ==============================================================================
# Crontab & System Scheduling (/etc/crontabs/root & /etc/rc.local)
# ==============================================================================

CRON_FILE="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
CRON_TAG_BEGIN="# BEGIN WGOPILOT AUTOMATION (DO NOT EDIT)"
CRON_TAG_END="# END WGOPILOT AUTOMATION"

ensure_crontab() {
    local target="${1:-${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}}"
    local dir=$(dirname "$target")
    local _cr_u=$(umask)
    umask 077
    mkdir -p "$dir" 2>/dev/null
    if [ ! -f "$target" ]; then
        touch "$target" 2>/dev/null || true
    elif grep -qE '^# (BEGIN|END) WGPILOT AUTOMATION' "$target" 2>/dev/null; then
        local _tmp_cr="${target}.tmp.$$"
        if sed 's/^# BEGIN WGPILOT AUTOMATION/# BEGIN WGOPILOT AUTOMATION/g; s/^# END WGPILOT AUTOMATION/# END WGOPILOT AUTOMATION/g' "$target" > "$_tmp_cr" 2>/dev/null; then
            chmod 600 "$_tmp_cr" 2>/dev/null || true
            sync 2>/dev/null || true
            mv -f "$_tmp_cr" "$target" 2>/dev/null || rm -f "$_tmp_cr" 2>/dev/null
        else
            rm -f "$_tmp_cr" 2>/dev/null
        fi
    fi
    chmod 600 "$target" 2>/dev/null
    umask "$_cr_u"
}

get_cron_job() {
    local pattern="$1"
    local target="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
    grep -E "$pattern" "$target" 2>/dev/null | grep -v '^#' | head -n1
}

is_cron_job_active() {
    local pattern="$1"
    local target="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
    grep -v '^[[:space:]]*#' "$target" 2>/dev/null | grep -q "$pattern"
}

set_cron_job() {
    local pattern="$1"
    local job_line="$2"
    [ "$(get_cron_job "$pattern")" = "$job_line" ] && return 0
    local target="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
    ensure_crontab "$target"

    local _cr_u _tmp_cr
    _cr_u=$(umask)
    umask 077
    _tmp_cr="${target}.tmp.$$"

    if awk -v pat="$pattern" -v job="$job_line" -v tb="$CRON_TAG_BEGIN" -v te="$CRON_TAG_END" '
        BEGIN { in_blk = 0; blk_cnt = 0; inserted = 0; out_cnt = 0 }
        {
            if ($0 ~ pat) next
            if ($0 == tb) {
                in_blk = 1
                blk_cnt = 0
                next
            }
            if ($0 == te) {
                if (job != "") {
                    print tb
                    for (i = 1; i <= blk_cnt; i++) print blk[i]
                    print job
                    print te
                    inserted = 1
                } else if (blk_cnt > 0) {
                    has_active = 0
                    for (i = 1; i <= blk_cnt; i++) {
                        if (blk[i] !~ /^#/ && blk[i] !~ /^[[:space:]]*$/) { has_active = 1; break }
                    }
                    if (has_active) {
                        print tb
                        for (i = 1; i <= blk_cnt; i++) print blk[i]
                        print te
                    }
                }
                in_blk = 0
                next
            }
            if (in_blk) {
                blk[++blk_cnt] = $0
            } else {
                print $0
            }
        }
        END {
            if (in_blk) {
                if (job != "" || blk_cnt > 0) {
                    print tb
                    for (i = 1; i <= blk_cnt; i++) print blk[i]
                    if (job != "") {
                        print job
                        inserted = 1
                    }
                    print te
                }
            } else if (job != "" && !inserted) {
                print tb
                print job
                print te
            }
        }
    ' "$target" > "$_tmp_cr" 2>/dev/null; then
        chmod 600 "$_tmp_cr" 2>/dev/null || true
        sync 2>/dev/null || true
        if ! mv -f "$_tmp_cr" "$target" 2>/dev/null; then
            rm -f "$_tmp_cr" 2>/dev/null
            umask "$_cr_u"
            return 1
        fi
    else
        rm -f "$_tmp_cr" 2>/dev/null
        umask "$_cr_u"
        return 1
    fi
    chmod 600 "$target" 2>/dev/null
    umask "$_cr_u"
    /etc/init.d/cron enable >/dev/null 2>&1 || true
    /etc/init.d/cron restart >/dev/null 2>&1
}

remove_cron_job() {
    local pattern="$1"
    set_cron_job "$pattern" ""
}

remove_all_wgopilot_cron() {
    local f="${1:-${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}}"
    [ -f "$f" ] || return 0
    local _cr_u _tmp_cr
    _cr_u=$(umask)
    umask 077
    _tmp_cr="${f}.tmp.$$"
    if awk -v tb="# BEGIN WGOPILOT AUTOMATION" -v te="# END WGOPILOT AUTOMATION" '
        index($0, tb) == 1 { skip = 1; next }
        index($0, te) == 1 { skip = 0; next }
        !skip && $0 !~ /wgopilot/ { print $0 }
    ' "$f" > "$_tmp_cr" 2>/dev/null; then
        chmod 600 "$_tmp_cr" 2>/dev/null || true
        sync 2>/dev/null || true
        mv -f "$_tmp_cr" "$f" 2>/dev/null || rm -f "$_tmp_cr" 2>/dev/null
    else
        rm -f "$_tmp_cr" 2>/dev/null
    fi
    chmod 600 "$f" 2>/dev/null || true
    umask "$_cr_u"
    /etc/init.d/cron restart >/dev/null 2>&1
}


# ==============================================================================
# Network & Interface Detection
# ==============================================================================

detect_interface() {
    if [ -n "${CFG_INTERFACE:-}" ]; then
        echo "$CFG_INTERFACE"
        return 0
    fi
    local iface=$(uci show network 2>/dev/null | grep -E "\.proto='(wireguard|amneziawg)'" | cut -d'.' -f2 | grep -v '^wgserver$' | head -n1)
    echo "${iface:-wgopilot}"
}

_ubus_dump_interfaces() {
    command -v ubus >/dev/null 2>&1 || return 0
    local raw_dump
    raw_dump=$(ubus call network.interface dump 2>/dev/null)
    [ -z "$raw_dump" ] && return 0
    printf '%s\n' "$raw_dump" | awk '
        function get_top_str(obj, key,    i, n, ch, esc, instr, rdepth, kpat, klen, rest, j, rc, resc, out) {
            n = length(obj)
            instr = 0; esc = 0; rdepth = 0
            kpat = "\"" key "\""
            klen = length(kpat)
            for (i = 2; i <= n - 1; i++) {
                ch = substr(obj, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    if (rdepth == 0 && substr(obj, i, klen) == kpat) {
                        rest = substr(obj, i + klen)
                        if (match(rest, /^[ \t\r\n]*:[ \t\r\n]*"/)) {
                            out = ""
                            resc = 0
                            for (j = RLENGTH + 1; j <= length(rest); j++) {
                                rc = substr(rest, j, 1)
                                if (resc) { out = out rc; resc = 0 }
                                else if (rc == "\\") { resc = 1 }
                                else if (rc == "\"") { return out }
                                else { out = out rc }
                            }
                            return out
                        }
                    }
                    instr = 1
                    continue
                }
                if (ch == "{" || ch == "[") rdepth++
                else if (ch == "}" || ch == "]") rdepth--
            }
            return ""
        }
        function get_top_bool(obj, key,    i, n, ch, esc, instr, rdepth, kpat, klen, rest) {
            n = length(obj)
            instr = 0; esc = 0; rdepth = 0
            kpat = "\"" key "\""
            klen = length(kpat)
            for (i = 2; i <= n - 1; i++) {
                ch = substr(obj, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    if (rdepth == 0 && substr(obj, i, klen) == kpat) {
                        rest = substr(obj, i + klen)
                        if (rest ~ /^[ \t\r\n]*:[ \t\r\n]*true/) return "true"
                        if (rest ~ /^[ \t\r\n]*:[ \t\r\n]*false/) return "false"
                    }
                    instr = 1
                    continue
                }
                if (ch == "{" || ch == "[") rdepth++
                else if (ch == "}" || ch == "]") rdepth--
            }
            return ""
        }
        function get_top_def4(obj,    i, n, ch, esc, instr, rdepth, kpat, klen, rest, j, rstart, rarr, rlen, rd, rstr, resc, rc, robj, tgt, nh) {
            n = length(obj)
            instr = 0; esc = 0; rdepth = 0
            kpat = "\"route\""
            klen = length(kpat)
            rarr = ""
            for (i = 2; i <= n - 1; i++) {
                ch = substr(obj, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    if (rdepth == 0 && substr(obj, i, klen) == kpat) {
                        rest = substr(obj, i + klen)
                        if (match(rest, /^[ \t\r\n]*:[ \t\r\n]*\[/)) {
                            rstart = i + klen + RLENGTH - 1
                            rd = 0; rstr = 0; resc = 0
                            for (j = rstart; j <= n; j++) {
                                rc = substr(obj, j, 1)
                                if (rstr) {
                                    if (resc) { resc = 0 }
                                    else if (rc == "\\") { resc = 1 }
                                    else if (rc == "\"") { rstr = 0 }
                                    continue
                                }
                                if (rc == "\"") { rstr = 1; continue }
                                if (rc == "[") rd++
                                else if (rc == "]") {
                                    rd--
                                    if (rd == 0) {
                                        rarr = substr(obj, rstart, j - rstart + 1)
                                        break
                                    }
                                }
                            }
                            break
                        }
                    }
                    instr = 1
                    continue
                }
                if (ch == "{" || ch == "[") rdepth++
                else if (ch == "}" || ch == "]") rdepth--
            }
            if (rarr == "") return ""
            rlen = length(rarr)
            rd = 0; rstr = 0; resc = 0; robj = ""
            for (j = 1; j <= rlen; j++) {
                rc = substr(rarr, j, 1)
                if (rstr) {
                    if (rd >= 1) robj = robj rc
                    if (resc) { resc = 0 }
                    else if (rc == "\\") { resc = 1 }
                    else if (rc == "\"") { rstr = 0 }
                    continue
                }
                if (rc == "\"") {
                    rstr = 1
                    if (rd >= 1) robj = robj rc
                    continue
                }
                if (rc == "{") {
                    rd++
                    if (rd == 1) robj = "{"
                    else robj = robj rc
                } else if (rc == "}") {
                    if (rd >= 1) robj = robj "}"
                    if (rd == 1) {
                        tgt = get_top_str(robj, "target")
                        if (tgt == "0.0.0.0" && robj !~ /"mask"[ \t\r\n]*:[ \t\r\n]*[1-9]/) {
                            nh = get_top_str(robj, "nexthop")
                            return "1|" nh
                        }
                        robj = ""
                    }
                    rd--
                } else if (rd >= 1) {
                    robj = robj rc
                }
            }
            return ""
        }
        { buf = buf " " $0 }
        END {
            n = length(buf)
            depth = 0; instr = 0; esc = 0; obj = ""
            for (i = 1; i <= n; i++) {
                ch = substr(buf, i, 1)
                if (instr) {
                    if (depth >= 2) obj = obj ch
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    instr = 1
                    if (depth >= 2) obj = obj ch
                    continue
                }
                if (ch == "{") {
                    depth++
                    if (depth == 2) obj = "{"
                    else if (depth > 2) obj = obj ch
                } else if (ch == "}") {
                    if (depth >= 2) obj = obj "}"
                    if (depth == 2) {
                        ifn = get_top_str(obj, "interface")
                        if (ifn != "") {
                            up = get_top_bool(obj, "up")
                            l3 = get_top_str(obj, "l3_device")
                            dv = get_top_str(obj, "device")
                            d4 = get_top_def4(obj)
                            has_d = (d4 != "" ? "1" : "0")
                            nh = ""
                            if (d4 != "") {
                                nh = d4
                                sub(/^1\|/, "", nh)
                            }
                            printf "%s|%s|%s|%s|%s|%s\n", ifn, up, l3, dv, has_d, nh
                        }
                        obj = ""
                    }
                    depth--
                } else if (depth >= 2) {
                    obj = obj ch
                }
            }
        }
    ' 2>/dev/null
}

_ubus_status_v4_default_gw() {
    local if_name="$1"
    [ -z "$if_name" ] && return 0
    command -v ubus >/dev/null 2>&1 || return 0
    local raw_st
    raw_st=$(ubus call "network.interface.${if_name}" status 2>/dev/null)
    [ -z "$raw_st" ] && return 0
    printf '%s\n' "$raw_st" | awk '
        function get_top_str(obj, key,    i, n, ch, esc, instr, rdepth, kpat, klen, rest, j, rc, resc, out) {
            n = length(obj)
            instr = 0; esc = 0; rdepth = 0
            kpat = "\"" key "\""
            klen = length(kpat)
            for (i = 2; i <= n - 1; i++) {
                ch = substr(obj, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    if (rdepth == 0 && substr(obj, i, klen) == kpat) {
                        rest = substr(obj, i + klen)
                        if (match(rest, /^[ \t\r\n]*:[ \t\r\n]*"/)) {
                            out = ""; resc = 0
                            for (j = RLENGTH + 1; j <= length(rest); j++) {
                                rc = substr(rest, j, 1)
                                if (resc) { out = out rc; resc = 0 }
                                else if (rc == "\\") { resc = 1 }
                                else if (rc == "\"") { return out }
                                else { out = out rc }
                            }
                            return out
                        }
                    }
                    instr = 1
                    continue
                }
                if (ch == "{" || ch == "[") rdepth++
                else if (ch == "}" || ch == "]") rdepth--
            }
            return ""
        }
        { buf = buf " " $0 }
        END {
            n = length(buf)
            instr = 0; esc = 0; rdepth = 0; rarr = ""
            kpat = "\"route\""; klen = length(kpat)
            for (i = 2; i <= n - 1; i++) {
                ch = substr(buf, i, 1)
                if (instr) {
                    if (esc) { esc = 0 }
                    else if (ch == "\\") { esc = 1 }
                    else if (ch == "\"") { instr = 0 }
                    continue
                }
                if (ch == "\"") {
                    if (rdepth == 0 && substr(buf, i, klen) == kpat) {
                        rest = substr(buf, i + klen)
                        if (match(rest, /^[ \t\r\n]*:[ \t\r\n]*\[/)) {
                            rstart = i + klen + RLENGTH - 1
                            rd = 0; rstr = 0; resc = 0
                            for (j = rstart; j <= n; j++) {
                                rc = substr(buf, j, 1)
                                if (rstr) {
                                    if (resc) { resc = 0 }
                                    else if (rc == "\\") { resc = 1 }
                                    else if (rc == "\"") { rstr = 0 }
                                    continue
                                }
                                if (rc == "\"") { rstr = 1; continue }
                                if (rc == "[") rd++
                                else if (rc == "]") {
                                    rd--
                                    if (rd == 0) { rarr = substr(buf, rstart, j - rstart + 1); break }
                                }
                            }
                            break
                        }
                    }
                    instr = 1
                    continue
                }
                if (ch == "{" || ch == "[") rdepth++
                else if (ch == "}" || ch == "]") rdepth--
            }
            if (rarr == "") exit 0
            rlen = length(rarr); rd = 0; rstr = 0; resc = 0; robj = ""
            for (j = 1; j <= rlen; j++) {
                rc = substr(rarr, j, 1)
                if (rstr) {
                    if (rd >= 1) robj = robj rc
                    if (resc) { resc = 0 }
                    else if (rc == "\\") { resc = 1 }
                    else if (rc == "\"") { rstr = 0 }
                    continue
                }
                if (rc == "\"") { rstr = 1; if (rd >= 1) robj = robj rc; continue }
                if (rc == "{") {
                    rd++
                    if (rd == 1) robj = "{"; else robj = robj rc
                } else if (rc == "}") {
                    if (rd >= 1) robj = robj "}"
                    if (rd == 1) {
                        tgt = get_top_str(robj, "target")
                        if (tgt == "0.0.0.0" && robj !~ /"mask"[ \t\r\n]*:[ \t\r\n]*[1-9]/) {
                            nh = get_top_str(robj, "nexthop")
                            if (nh != "") { print nh; exit 0 }
                        }
                        robj = ""
                    }
                    rd--
                } else if (rd >= 1) {
                    robj = robj rc
                }
            }
        }
    ' 2>/dev/null
}

_get_active_default_v4_route() {
    local exc_re="$1"
    ip -4 route show default 2>/dev/null | awk -v exc="$exc_re" '
        BEGIN {
            n = split(exc, e_arr, "|")
            for (i = 1; i <= n; i++) if (e_arr[i] != "") skip[e_arr[i]] = 1
            best_m = -1; best_dev = ""; best_gw = ""
        }
        {
            d = ""; gw = ""; m = 0
            for (i = 1; i < NF; i++) {
                if ($i == "dev") d = $(i + 1)
                else if ($i == "via") gw = $(i + 1)
                else if ($i == "metric" && $(i + 1) ~ /^[0-9]+$/) m = $(i + 1) + 0
            }
            sub(/@.*/, "", d)
            if (d == "" || (d in skip)) next
            if (best_m < 0 || m < best_m) {
                best_m = m; best_dev = d; best_gw = gw
            }
        }
        END {
            if (best_dev != "") printf "%s|%s\n", best_dev, best_gw
        }
    '
}

_resolve_uci_iface_for_netdev() {
    local raw_dev="${1%%@*}"
    [ -z "$raw_dev" ] && return 1
    local vpn_if="${CFG_INTERFACE:-wgopilot}"
    local ext_tun=$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "")
    local exc="${vpn_if}|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan${ext_tun:+|$ext_tun}"
    local found
    found=$(uci show network 2>/dev/null | awk -v dev="$raw_dev" -v exc="$exc" '
        BEGIN {
            n = split(exc, e_arr, "|")
            for (i = 1; i <= n; i++) if (e_arr[i] != "") skip[e_arr[i]] = 1
        }
        /^network\.[^.]+\.(device|ifname)=/ {
            eq = index($0, "=")
            lhs = substr($0, 1, eq - 1)
            val = substr($0, eq + 1)
            gsub(/^["'\'']|["'\'']$/, "", val)
            split(lhs, k, ".")
            sec = k[2]
            if (sec ~ /^@/ || (sec in skip)) next
            m = split(val, devs, /[[:space:]]+/)
            for (j = 1; j <= m; j++) {
                d = devs[j]
                sub(/@.*/, "", d)
                if (d == dev) {
                    if (sec ~ /6$/) {
                        if (fb == "") fb = sec
                    } else {
                        print sec
                        exit
                    }
                }
            }
        }
        END {
            if (fb != "") print fb
        }
    ')
    if [ -n "$found" ]; then
        echo "$found"
        return 0
    fi
    # Dynamic netdevs (e.g. GL.iNet gl-repeater apclii0 on wwan) lack UCI .device/.ifname
    local _ub_dump _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh _fb_if=""
    _ub_dump=$(_ubus_dump_interfaces)
    if [ -n "$_ub_dump" ]; then
        while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
            [ -z "$_u_if" ] && continue
            case "$_u_if" in
                "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
            esac
            _u_l3="${_u_l3%%@*}"
            _u_dv="${_u_dv%%@*}"
            if [ "$_u_l3" = "$raw_dev" ] || [ "$_u_dv" = "$raw_dev" ]; then
                if [ "$_u_up" = "true" ]; then
                    echo "$_u_if"
                    return 0
                fi
                [ -z "$_fb_if" ] && _fb_if="$_u_if"
            fi
        done <<EOF
$_ub_dump
EOF
        if [ -n "$_fb_if" ]; then
            echo "$_fb_if"
            return 0
        fi
    fi
    return 1
}

detect_wan_iface_name() {
    local cfg_wan=$(get_config_value "WAN_INTERFACE" "")
    if [ -n "$cfg_wan" ] && [ "$cfg_wan" != "auto" ]; then
        if uci -q get "network.${cfg_wan}" >/dev/null 2>&1; then
            echo "$cfg_wan"
            return 0
        fi
        local _cfg_clean="${cfg_wan%%@*}"
        if [ -n "$_cfg_clean" ] && uci -q get "network.${_cfg_clean}" >/dev/null 2>&1; then
            echo "$_cfg_clean"
            return 0
        fi
        local _cfg_uci=$(_resolve_uci_iface_for_netdev "$_cfg_clean")
        if [ -n "$_cfg_uci" ]; then
            echo "$_cfg_uci"
            return 0
        fi
    fi
    local uci_name=""
    local vpn_if="${CFG_INTERFACE:-wgopilot}"
    local ext_tun=$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "")
    local lan_dev=$(detect_lan_dev 2>/dev/null || echo "br-lan")
    local exc_re="${vpn_if}|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|lo|br-lan|${lan_dev:-br-lan}${ext_tun:+|$ext_tun}"
    local _ub_dump=""
    _ub_dump=$(_ubus_dump_interfaces)

    # 1. Prefer live non-VPN IPv4 default route device (e.g. apclii0 -> wwan) over down eth0/wan
    local _rt_pair="" d_dev=""
    _rt_pair=$(_get_active_default_v4_route "$exc_re")
    d_dev="${_rt_pair%%|*}"
    if [ -n "$d_dev" ]; then
        if [ -n "$_ub_dump" ]; then
            local _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh
            while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
                [ -z "$_u_if" ] && continue
                case "$_u_if" in
                    "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
                esac
                _u_l3="${_u_l3%%@*}"
                _u_dv="${_u_dv%%@*}"
                if [ "$_u_up" = "true" ] && { [ "$_u_l3" = "$d_dev" ] || [ "$_u_dv" = "$d_dev" ]; }; then
                    uci_name="$_u_if"
                    break
                fi
            done <<EOF
$_ub_dump
EOF
        fi
        if [ -z "$uci_name" ]; then
            uci_name=$(_resolve_uci_iface_for_netdev "$d_dev" 2>/dev/null || true)
        fi
    fi

    # 2. Ubus dump fallback: interface with up=true and active 0.0.0.0 route (no nested jsonfilter!)
    if [ -z "$uci_name" ] && [ -n "$_ub_dump" ]; then
        local _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh _fb_d4=""
        while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
            [ -z "$_u_if" ] && continue
            case "$_u_if" in
                "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
            esac
            if [ "$_u_d4" = "1" ]; then
                if [ "$_u_up" = "true" ]; then
                    uci_name="$_u_if"
                    break
                fi
                [ -z "$_fb_d4" ] && _fb_d4="$_u_if"
            fi
        done <<EOF
$_ub_dump
EOF
        [ -z "$uci_name" ] && [ -n "$_fb_d4" ] && uci_name="$_fb_d4"
    fi

    # 3. If default route device itself names a UCI interface, use it
    if [ -z "$uci_name" ] && [ -n "$d_dev" ] && uci -q get "network.${d_dev}" >/dev/null 2>&1; then
        uci_name="$d_dev"
    fi

    # 4. Last resort: check standard UCI interface names (preferring any up interface)
    if [ -z "$uci_name" ]; then
        local _cand_fb=""
        for cand in wan wwan wanb modem; do
            if uci -q get "network.${cand}" >/dev/null 2>&1; then
                if [ -z "$_cand_fb" ]; then
                    _cand_fb="$cand"
                fi
                if command -v ubus >/dev/null 2>&1 && ubus call "network.interface.${cand}" status 2>/dev/null | grep -q '"up"[[:space:]]*:[[:space:]]*true'; then
                    uci_name="$cand"
                    break
                fi
            fi
        done
        [ -z "$uci_name" ] && uci_name="$_cand_fb"
    fi
    echo "${uci_name:-wan}"
}

detect_lan_iface_name() {
    local lan_name=""
    if uci -q get network.lan >/dev/null 2>&1; then
        echo "lan"
        return 0
    fi
    if command -v ubus >/dev/null 2>&1; then
        lan_name=$(ubus call network.interface.lan status 2>/dev/null | jsonfilter -e '@.interface' 2>/dev/null)
    fi
    if [ -z "$lan_name" ]; then
        lan_name=$(uci show network 2>/dev/null | grep -iE "=interface.*(lan|br-lan)" | head -n1 | cut -d'.' -f2 | cut -d'=' -f1)
    fi
    echo "${lan_name:-lan}"
}

_find_fw_zone_for_iface() {
    local target_if="$1" def_zone="$2"
    uci -q show firewall 2>/dev/null | awk -v tif="$target_if" -v defz="$def_zone" '
        /^firewall\.[^.=]+=zone$/ {
            sec = $0; sub(/^firewall\./, "", sec); sub(/=.*$/, "", sec)
            if (!seen[sec]++) order[++n] = sec
            is_zone[sec] = 1
            next
        }
        /^firewall\.[^.=]+\.name=/ {
            sec = $0; sub(/^firewall\./, "", sec); sub(/\.name=.*/, "", sec)
            v = $0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, "", v)
            zname[sec] = v
            next
        }
        /^firewall\.[^.=]+\.network=/ {
            sec = $0; sub(/^firewall\./, "", sec); sub(/\.network=.*/, "", sec)
            v = $0; sub(/^[^=]+=/, "", v); gsub(/[\x27"]/, " ", v)
            znet[sec] = v
            next
        }
        END {
            for (i = 1; i <= n; i++) {
                s = order[i]
                if (!is_zone[s]) continue
                if (zname[s] == defz) { print zname[s]; exit }
                if (tif != "") {
                    m = split(znet[s], arr, /[ \t]+/)
                    for (j = 1; j <= m; j++) {
                        if (arr[j] == tif) {
                            print (zname[s] != "" ? zname[s] : defz)
                            exit
                        }
                    }
                }
            }
            print defz
        }
    '
}

detect_wan_firewall_zone() {
    local w_iface
    w_iface=$(detect_wan_iface_name)
    _find_fw_zone_for_iface "$w_iface" "wan"
}

detect_lan_firewall_zone() {
    local l_iface
    l_iface=$(detect_lan_iface_name)
    _find_fw_zone_for_iface "$l_iface" "lan"
}

detect_lan_dev() {
    local l_iface=$(detect_lan_iface_name)
    local dev=""
    if command -v ubus >/dev/null 2>&1; then
        dev=$(ubus call "network.interface.${l_iface}" status 2>/dev/null | jsonfilter -e '@.l3_device' 2>/dev/null)
        [ -z "$dev" ] && dev=$(ubus call "network.interface.${l_iface}" status 2>/dev/null | jsonfilter -e '@.device' 2>/dev/null)
    fi
    [ -z "$dev" ] && dev=$(uci -q get "network.${l_iface}.device" 2>/dev/null)
    [ -z "$dev" ] && dev=$(uci -q get "network.${l_iface}.ifname" 2>/dev/null)
    echo "${dev:-br-lan}"
}

cidrs_overlap() {
    local c1="$1"
    local c2="$2"
    [ -z "$c1" ] || [ -z "$c2" ] && return 1
    awk -v c1="$c1" -v c2="$c2" '
    function ip2int(ip,    p, n, i) {
        n = split(ip, p, ".")
        if (n != 4) return -1
        for (i = 1; i <= 4; i++) {
            if (p[i] !~ /^[0-9]+$/ || p[i] < 0 || p[i] > 255) return -1
        }
        return ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4]
    }
    function get_range(cidr, r,    parts, ip, mask, ip_val, size, i) {
        split(cidr, parts, "/")
        ip = parts[1]
        if (parts[2] == "") {
            mask = 32
        } else if (parts[2] ~ /^[0-9]+$/) {
            mask = int(parts[2])
        } else {
            return 0
        }
        if (mask < 0 || mask > 32) return 0
        ip_val = ip2int(ip)
        if (ip_val < 0) return 0
        size = 1
        for (i = 0; i < (32 - mask); i++) size *= 2
        r["start"] = ip_val - (ip_val % size)
        r["end"] = r["start"] + size - 1
        return 1
    }
    BEGIN {
        if (!get_range(c1, r1) || !get_range(c2, r2)) exit 1
        if (r1["start"] <= r2["end"] && r2["start"] <= r1["end"]) exit 0
        exit 1
    }'
}

cidr_network_addr() {
    local cidr="$1"
    local def_pfx="${2:-24}"
    [ -z "$cidr" ] && return 1
    awk -v c="$cidr" -v dpfx="$def_pfx" '
    BEGIN {
        n = split(c, parts, "/")
        ip = parts[1]
        pfx = (n >= 2 && parts[2] ~ /^[0-9]+$/) ? int(parts[2]) : int(dpfx)
        if (pfx < 0 || pfx > 32) exit 1
        if (split(ip, o, ".") != 4) exit 1
        for (i = 1; i <= 4; i++) {
            if (o[i] !~ /^[0-9]+$/ || o[i] < 0 || o[i] > 255) exit 1
            val = int(o[i])
            bits = pfx - (i - 1) * 8
            if (bits >= 8) {
                res[i] = val
            } else if (bits <= 0) {
                res[i] = 0
            } else {
                step = 1
                for (k = 0; k < (8 - bits); k++) step *= 2
                res[i] = int(val / step) * step
            }
        }
        printf "%d.%d.%d.%d/%d\n", res[1], res[2], res[3], res[4], pfx
    }'
}

netmask_to_prefix() {
    local nm="$1"
    [ -z "$nm" ] && return 1
    awk -v m="$nm" '
    BEGIN {
        if (split(m, o, ".") != 4) exit 1
        pfx = 0
        seen_zero = 0
        for (i = 1; i <= 4; i++) {
            if (o[i] !~ /^[0-9]+$/ || o[i] < 0 || o[i] > 255) exit 1
            v = int(o[i])
            for (b = 7; b >= 0; b--) {
                bit = int(v / (2 ^ b)) % 2
                if (bit == 1) {
                    if (seen_zero) exit 1
                    pfx++
                } else {
                    seen_zero = 1
                }
            }
        }
        print pfx
    }'
}

get_lan_cidr() {
    local ldev
    ldev=$(detect_lan_dev 2>/dev/null || echo "br-lan")
    local lsub
    lsub=$(ip -4 route show dev "${ldev:-br-lan}" proto kernel scope link 2>/dev/null | awk '{print $1}' | head -n1)
    if [ -z "$lsub" ]; then
        local lip
        lip=$(ip -4 addr show dev "${ldev:-br-lan}" 2>/dev/null | awk '/inet / {print $2}' | head -n1)
        if [ -n "$lip" ]; then
            local pfx="${lip#*/}"
            [ "$pfx" = "$lip" ] && pfx="24"
            if [ -x /bin/ipcalc.sh ]; then
                local net_ip=$(/bin/ipcalc.sh "$lip" 2>/dev/null | awk -F= '/^NETWORK=/ {print $2}')
                [ -n "$net_ip" ] && lsub="${net_ip}/${pfx}"
            fi
            [ -z "$lsub" ] && lsub=$(cidr_network_addr "$lip" "$pfx" 2>/dev/null)
        fi
    fi
    if [ -z "$lsub" ]; then
        local l_iface=$(detect_lan_iface_name)
        local u_ip=$(uci -q get "network.${l_iface}.ipaddr" 2>/dev/null | awk '{print $1}')
        if [ -n "$u_ip" ]; then
            case "$u_ip" in
                */*) lsub=$(cidr_network_addr "$u_ip" 24 2>/dev/null) ;;
                *)
                    local u_nm=$(uci -q get "network.${l_iface}.netmask" 2>/dev/null | awk '{print $1}')
                    local u_pfx="24"
                    [ -n "$u_nm" ] && u_pfx=$(netmask_to_prefix "$u_nm" 2>/dev/null || echo "24")
                    lsub=$(cidr_network_addr "${u_ip}/${u_pfx}" "$u_pfx" 2>/dev/null)
                    ;;
            esac
        fi
    fi
    echo "${lsub:-192.168.1.0/24}"
}

detect_lan_ip() {
    local l_iface=$(detect_lan_iface_name)
    local ip=$(uci -q get "network.${l_iface}.ipaddr" 2>/dev/null | awk '{print $1}' | cut -d'/' -f1)
    if [ -z "$ip" ] && command -v ubus >/dev/null 2>&1; then
        ip=$(ubus call "network.interface.${l_iface}" status 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
    fi
    local l_dev=""
    if [ -z "$ip" ]; then
        l_dev=$(detect_lan_dev)
        ip=$(ip -4 addr show dev "$l_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    fi
    if [ -z "$ip" ]; then
        [ -z "$l_dev" ] && l_dev=$(detect_lan_dev)
        ip=$(ip -6 addr show dev "${l_dev:-br-lan}" scope global 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="inet6") {addr=$(i+1); if(addr !~ /^fe80:/) {split(addr,a,"/"); print a[1]; exit}}}')
    fi
    if [ -z "$ip" ] && command -v ubus >/dev/null 2>&1; then
        ip=$(ubus call "network.interface.${l_iface}" status 2>/dev/null | jsonfilter -e '@["ipv6-address"][0].address' 2>/dev/null)
        [ -z "$ip" ] && ip=$(ubus call "network.interface.${l_iface}" status 2>/dev/null | jsonfilter -e '@["ipv6-prefix-assignment"][0]["local-address"].address' 2>/dev/null)
    fi
    if [ -z "$ip" ]; then
        ip=$(uci -q get "network.${l_iface}.ip6addr" 2>/dev/null | awk '{print $1}' | cut -d'/' -f1)
    fi
    echo "${ip:-192.168.1.1}"
}

format_web_cockpit_url() {
    local ip="${1:-}"
    [ -z "$ip" ] && ip=$(detect_lan_ip 2>/dev/null)
    [ -z "$ip" ] && ip="192.168.1.1"
    ip=$(printf '%s' "$ip" | tr -d ' \t\r\n[]')
    ip="${ip%%/*}"

    local host="$ip"
    case "$host" in
        *:*) host="[${host}]" ;;
    esac

    local scheme="http"
    local port_sfx=""
    # Prefer uhttpd's configured listen_http/listen_https port when uhttpd is active
    # (essential on vendor forks like GL.iNet where nginx owns :80/:443 while uhttpd serves /www/wgopilot/ on :8080/:8443)
    local _uh_http="" _uh_https="" _uh_port="" _uh_sport=""
    if [ -x /etc/init.d/uhttpd ] && command -v uci >/dev/null 2>&1; then
        _uh_http=$(uci -q get uhttpd.main.listen_http 2>/dev/null)
        _uh_https=$(uci -q get uhttpd.main.listen_https 2>/dev/null)
        _uh_port=$(printf '%s\n' "$_uh_http" | tr ' ' '\n' | sed -n 's/.*:\([0-9][0-9]*\)$/\1/p' | head -n1)
        _uh_sport=$(printf '%s\n' "$_uh_https" | tr ' ' '\n' | sed -n 's/.*:\([0-9][0-9]*\)$/\1/p' | head -n1)
    fi
    if [ -n "$_uh_port" ]; then
        scheme="http"
        [ "$_uh_port" != "80" ] && port_sfx=":${_uh_port}"
        echo "${scheme}://${host}${port_sfx}/wgopilot/"
        return 0
    elif [ -n "$_uh_sport" ]; then
        scheme="https"
        [ "$_uh_sport" != "443" ] && port_sfx=":${_uh_sport}"
        echo "${scheme}://${host}${port_sfx}/wgopilot/"
        return 0
    fi
    local has_80=0 has_443=0 has_8443=0
    local listen_out=""
    if command -v ss >/dev/null 2>&1; then
        listen_out=$(ss -lnt 2>/dev/null)
    fi
    if [ -z "$listen_out" ] && command -v netstat >/dev/null 2>&1; then
        listen_out=$(netstat -lnt 2>/dev/null)
    fi
    if [ -n "$listen_out" ]; then
        local _p_counts
        _p_counts=$(printf '%s\n' "$listen_out" | awk '
            /LISTEN/ || /^tcp/ {
                if ($0 ~ /:80([^0-9]|$)/) p80 = 1
                if ($0 ~ /:443([^0-9]|$)/) p443 = 1
                if ($0 ~ /:8443([^0-9]|$)/) p8443 = 1
            }
            END { printf "%d %d %d\n", p80+0, p443+0, p8443+0 }
        ')
        set -- $_p_counts
        has_80="${1:-0}"
        has_443="${2:-0}"
        has_8443="${3:-0}"
    elif [ -r /proc/net/tcp ] || [ -r /proc/net/tcp6 ]; then
        local _p_counts
        _p_counts=$(awk '
            $4 == "0A" {
                split($2, a, ":")
                p = toupper(a[2])
                if (p == "0050") p80 = 1
                else if (p == "01BB") p443 = 1
                else if (p == "20FB") p8443 = 1
            }
            END { printf "%d %d %d\n", p80+0, p443+0, p8443+0 }
        ' /proc/net/tcp /proc/net/tcp6 2>/dev/null)
        set -- $_p_counts
        has_80="${1:-0}"
        has_443="${2:-0}"
        has_8443="${3:-0}"
    fi
    if [ "$has_80" -eq 0 ] && [ "$has_443" -eq 0 ] && [ "$has_8443" -eq 0 ]; then
        local uh_http=$(uci -q get uhttpd.main.listen_http 2>/dev/null)
        local uh_https=$(uci -q get uhttpd.main.listen_https 2>/dev/null)
        printf '%s\n' "$uh_http" | grep -qE ':80([^0-9]|$)' && has_80=1
        printf '%s\n' "$uh_https" | grep -qE ':443([^0-9]|$)' && has_443=1
        printf '%s\n' "$uh_https" | grep -qE ':8443([^0-9]|$)' && has_8443=1
    fi
    if [ "$has_80" -eq 0 ]; then
        if [ "$has_443" -eq 1 ]; then
            scheme="https"
        elif [ "$has_8443" -eq 1 ]; then
            scheme="https"
            port_sfx=":8443"
        fi
    fi
    echo "${scheme}://${host}${port_sfx}/wgopilot/"
}

_is_netdev_live() {
    local _nd="${1%%@*}"
    [ -n "$_nd" ] && [ -d "/sys/class/net/$_nd" ] || return 1
    if [ -r "/sys/class/net/${_nd}/operstate" ]; then
        local _ost
        read -r _ost < "/sys/class/net/${_nd}/operstate" 2>/dev/null
        [ "$_ost" = "down" ] && return 1
    fi
    return 0
}

detect_wan_dev() {
    if [ "$1" != "--refresh" ] && [ -n "$_CACHED_WAN_DEV" ]; then
        echo "$_CACHED_WAN_DEV"
        return 0
    fi
    if [ -n "$CFG_WAN_DEV" ]; then
        _CACHED_WAN_DEV="$CFG_WAN_DEV"
        echo "$_CACHED_WAN_DEV"
        return 0
    fi
    local dev="" down_fb=""
    local vpn_if="${CFG_INTERFACE:-wgopilot}"
    local ext_tun=$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "")
    local lan_dev=$(detect_lan_dev 2>/dev/null || echo "br-lan")
    local exc_re="${vpn_if}|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|lo|br-lan|${lan_dev:-br-lan}${ext_tun:+|$ext_tun}"
    local cfg_wan=$(get_config_value "WAN_INTERFACE" "")
    local w_iface=""

    # If user explicitly pinned a WAN_INTERFACE / uplink netdev, honor it first
    if [ -n "$cfg_wan" ] && [ "$cfg_wan" != "auto" ]; then
        local _cfg_dev="${cfg_wan%%@*}"
        if _is_netdev_live "$_cfg_dev"; then
            dev="$_cfg_dev"
        fi
        if [ -z "$dev" ]; then
            w_iface=$(detect_wan_iface_name)
            if command -v ubus >/dev/null 2>&1; then
                local _ust _ul3 _udv
                _ust=$(ubus call "network.interface.${w_iface}" status 2>/dev/null)
                _ul3=$(printf '%s' "$_ust" | jsonfilter -e '@.l3_device' 2>/dev/null)
                _udv=$(printf '%s' "$_ust" | jsonfilter -e '@.device' 2>/dev/null)
                for _cand_d in "${_ul3%%@*}" "${_udv%%@*}"; do
                    if [ -n "$_cand_d" ] && [ -d "/sys/class/net/$_cand_d" ]; then
                        if _is_netdev_live "$_cand_d"; then
                            dev="$_cand_d"
                            break
                        fi
                        [ -z "$down_fb" ] && down_fb="$_cand_d"
                    fi
                done
            fi
        fi
    fi

    # 1. Primary (auto): Live active non-VPN IPv4 default route (e.g. apclii0 on WWAN repeater)
    if [ -z "$dev" ]; then
        local _rt_pair _rt_dev
        _rt_pair=$(_get_active_default_v4_route "$exc_re")
        _rt_dev="${_rt_pair%%|*}"
        if [ -n "$_rt_dev" ] && [ -d "/sys/class/net/$_rt_dev" ]; then
            if _is_netdev_live "$_rt_dev"; then
                dev="$_rt_dev"
            else
                [ -z "$down_fb" ] && down_fb="$_rt_dev"
            fi
        fi
    fi

    # 2. Secondary: Ubus dump for an interface that is up=true and holds a 0.0.0.0 default route
    if [ -z "$dev" ]; then
        local _ub_dump _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh _cand_d
        _ub_dump=$(_ubus_dump_interfaces)
        if [ -n "$_ub_dump" ]; then
            while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
                [ -z "$_u_if" ] && continue
                case "$_u_if" in
                    "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
                esac
                if [ "$_u_up" = "true" ] && [ "$_u_d4" = "1" ]; then
                    for _cand_d in "${_u_l3%%@*}" "${_u_dv%%@*}"; do
                        if [ -n "$_cand_d" ] && [ -d "/sys/class/net/$_cand_d" ]; then
                            if _is_netdev_live "$_cand_d"; then
                                dev="$_cand_d"
                                break 2
                            fi
                            [ -z "$down_fb" ] && down_fb="$_cand_d"
                        fi
                    done
                fi
            done <<EOF
$_ub_dump
EOF
        fi
    fi

    # 3. Tertiary: Ubus query for resolved WAN UCI interface (reject down device if any up WAN exists)
    [ -z "$w_iface" ] && w_iface=$(detect_wan_iface_name)
    if [ -z "$dev" ] && command -v ubus >/dev/null 2>&1; then
        local _ust _ul3 _udv _u_up _cand_d
        _ust=$(ubus call "network.interface.${w_iface}" status 2>/dev/null)
        _ul3=$(printf '%s' "$_ust" | jsonfilter -e '@.l3_device' 2>/dev/null)
        _udv=$(printf '%s' "$_ust" | jsonfilter -e '@.device' 2>/dev/null)
        _u_up=$(printf '%s' "$_ust" | awk '/"up"[ \t]*:[ \t]*false/ {print "false"; exit}')
        for _cand_d in "${_ul3%%@*}" "${_udv%%@*}"; do
            if [ -n "$_cand_d" ] && [ -d "/sys/class/net/$_cand_d" ]; then
                if [ "$_u_up" != "false" ] && _is_netdev_live "$_cand_d"; then
                    dev="$_cand_d"
                    break
                fi
                [ -z "$down_fb" ] && down_fb="$_cand_d"
            fi
        done
    fi

    # 4. Fallback: any up non-VPN interface in ubus dump, then UCI device/ifname, then down fallback
    if [ -z "$dev" ]; then
        local _ub_dump2 _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh _cand_d
        _ub_dump2=$(_ubus_dump_interfaces)
        if [ -n "$_ub_dump2" ]; then
            while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
                [ -z "$_u_if" ] && continue
                case "$_u_if" in
                    "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
                esac
                if [ "$_u_up" = "true" ]; then
                    for _cand_d in "${_u_l3%%@*}" "${_u_dv%%@*}"; do
                        if [ -n "$_cand_d" ] && _is_netdev_live "$_cand_d"; then
                            dev="$_cand_d"
                            break 2
                        fi
                    done
                fi
            done <<EOF
$_ub_dump2
EOF
        fi
    fi
    if [ -z "$dev" ]; then
        local _uci_d
        _uci_d=$(uci -q get "network.${w_iface}.device" 2>/dev/null)
        _uci_d="${_uci_d%%@*}"
        if [ -n "$_uci_d" ] && [ -d "/sys/class/net/$_uci_d" ]; then
            _is_netdev_live "$_uci_d" && dev="$_uci_d" || [ -z "$down_fb" ] && down_fb="$_uci_d"
        fi
    fi
    if [ -z "$dev" ]; then
        local _uci_i
        _uci_i=$(uci -q get "network.${w_iface}.ifname" 2>/dev/null)
        _uci_i="${_uci_i%%@*}"
        if [ -n "$_uci_i" ] && [ -d "/sys/class/net/$_uci_i" ]; then
            _is_netdev_live "$_uci_i" && dev="$_uci_i" || [ -z "$down_fb" ] && down_fb="$_uci_i"
        fi
    fi
    [ -z "$dev" ] && [ -n "$down_fb" ] && dev="$down_fb"
    if [ -z "$dev" ] && [ -d "/sys/class/net/wan" ]; then
        dev="wan"
    fi
    if [ -n "$dev" ] && [ -d "/sys/class/net/$dev" ]; then
        _CACHED_WAN_DEV="$dev"
        echo "$_CACHED_WAN_DEV"
        return 0
    fi
    _CACHED_WAN_DEV=""
    echo ""
    return 1
}

detect_wan_gw() {
    if [ "$1" != "--refresh" ] && [ -n "$_CACHED_WAN_GW" ]; then
        echo "$_CACHED_WAN_GW"
        return 0
    fi
    if [ -n "$CFG_WAN_GW" ]; then
        _CACHED_WAN_GW="$CFG_WAN_GW"
        echo "$_CACHED_WAN_GW"
        return 0
    fi
    local gw=""
    local vpn_if="${CFG_INTERFACE:-wgopilot}"
    local ext_tun=$(get_config_value "EXTERNAL_TRANSPORT_IFACE" "")
    local lan_dev=$(detect_lan_dev 2>/dev/null || echo "br-lan")
    local exc_re="${vpn_if}|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|lo|br-lan|${lan_dev:-br-lan}${ext_tun:+|$ext_tun}"
    local cfg_wan=$(get_config_value "WAN_INTERFACE" "")
    local _is_pinned=0
    [ -n "$cfg_wan" ] && [ "$cfg_wan" != "auto" ] && _is_pinned=1
    local w_iface=$(detect_wan_iface_name)
    local _w_proto=""
    [ -n "$w_iface" ] && _w_proto=$(uci -q get "network.${w_iface}.proto" 2>/dev/null)

    # Point-to-point PPPoE uses device routes with no IPv4 gateway; return "" immediately (no stale table 100 GW)
    if [ "$_w_proto" = "pppoe" ]; then
        _CACHED_WAN_GW=""
        echo ""
        return 0
    fi

    # Resolve pinned netdev when WAN_INTERFACE is explicitly set
    local _pin_dev=""
    if [ "$_is_pinned" -eq 1 ]; then
        local _cfg_clean="${cfg_wan%%@*}"
        if [ -n "$_cfg_clean" ] && [ -d "/sys/class/net/${_cfg_clean}" ]; then
            _pin_dev="$_cfg_clean"
        elif [ -n "$w_iface" ] && command -v ubus >/dev/null 2>&1; then
            local _pust _pl3 _pdv
            _pust=$(ubus call "network.interface.${w_iface}" status 2>/dev/null)
            _pl3=$(printf '%s' "$_pust" | jsonfilter -e '@.l3_device' 2>/dev/null)
            _pdv=$(printf '%s' "$_pust" | jsonfilter -e '@.device' 2>/dev/null)
            _pin_dev="${_pl3%%@*}"
            [ -z "$_pin_dev" ] && _pin_dev="${_pdv%%@*}"
        fi
        [ -z "$_pin_dev" ] && _pin_dev=$(uci -q get "network.${w_iface}.device" 2>/dev/null | cut -d'@' -f1)
        [ -z "$_pin_dev" ] && _pin_dev=$(uci -q get "network.${w_iface}.ifname" 2>/dev/null | cut -d'@' -f1)
    fi

    # Retry loop when refreshing (e.g. during DHCP renewal / WAN bounce)
    local retries=0
    local max_retries=0
    [ "$1" = "--refresh" ] && max_retries=2

    while :; do
        # 1. Kernel active IPv4 default route gateway (scoped to pinned WAN_INTERFACE when set)
        if [ "$_is_pinned" -eq 1 ]; then
            if [ -n "$_pin_dev" ]; then
                gw=$(ip -4 route show default dev "$_pin_dev" 2>/dev/null | awk '{for(i=1;i<NF;i++) if($i=="via") {print $(i+1); exit}}')
            fi
        else
            local _rt_pair _rt_dev
            _rt_pair=$(_get_active_default_v4_route "$exc_re")
            _rt_dev="${_rt_pair%%|*}"
            gw="${_rt_pair#*|}"
            case "$_rt_dev" in
                pppoe-*)
                    _CACHED_WAN_GW=""
                    echo ""
                    return 0
                    ;;
            esac
        fi
        if [ -n "$gw" ]; then
            _CACHED_WAN_GW="$gw"
            echo "$_CACHED_WAN_GW"
            return 0
        fi
        # 2. Ubus status fallback (scoped strictly to pinned WAN_INTERFACE when set)
        gw=$(_ubus_status_v4_default_gw "$w_iface")
        if [ -z "$gw" ] && [ "$_is_pinned" -eq 0 ]; then
            local _ub_dump _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh
            _ub_dump=$(_ubus_dump_interfaces)
            if [ -n "$_ub_dump" ]; then
                while IFS='|' read -r _u_if _u_up _u_l3 _u_dv _u_d4 _u_nh; do
                    case "$_u_if" in
                        "$vpn_if"|"$ext_tun"|wgopilot|wgserver|tun_ovpn|tun_wgopilot|tun_ovpnsrv|tun_ovpnsrv_tcp|loopback|lan) continue ;;
                    esac
                    if [ "$_u_up" = "true" ] && [ "$_u_d4" = "1" ] && [ -n "$_u_nh" ]; then
                        gw="$_u_nh"
                        break
                    fi
                done <<EOF
$_ub_dump
EOF
            fi
        fi
        if [ -n "$gw" ]; then
            _CACHED_WAN_GW="$gw"
            echo "$_CACHED_WAN_GW"
            return 0
        fi
        if [ $retries -lt $max_retries ]; then
            retries=$((retries + 1))
            sleep 1
            continue
        fi
        break
    done

    [ -z "$gw" ] && [ -n "$w_iface" ] && gw=$(uci -q get "network.${w_iface}.gateway" 2>/dev/null)
    if [ -z "$gw" ] && [ "$_is_pinned" -eq 0 ]; then
        gw=$(ip route show table "${PBR_TABLE_ID:-100}" 2>/dev/null | grep 'via' | awk '{for(i=1;i<=NF;i++) if($i=="via") print $(i+1)}' | head -n1)
    fi
    _CACHED_WAN_GW="$gw"
    echo "$_CACHED_WAN_GW"
}

ensure_pbr_table_100() {
    local gw="${1:-$(detect_wan_gw)}"
    local wan_dev="${2:-$(detect_wan_dev)}"
    local tbl="${PBR_TABLE_ID:-100}"
    local _pbr_rc=0
    if [ -n "$gw" ] && [ -n "$wan_dev" ]; then
        if ! ip route replace default via "$gw" dev "$wan_dev" table "$tbl" 2>/dev/null; then
            _pbr_rc=1
            if type syslog_wgopilot >/dev/null 2>&1; then
                syslog_wgopilot "warn" "PBR_ROUTE_ERR" "Failed to set Table ${tbl} default route via ${gw} dev ${wan_dev}"
            else
                logger -t wgopilot -p user.warn "Failed to set Table ${tbl} default route via ${gw} dev ${wan_dev}" 2>/dev/null
            fi
        fi
    elif [ -n "$wan_dev" ]; then
        if ! ip route replace default dev "$wan_dev" table "$tbl" 2>/dev/null; then
            _pbr_rc=1
            if type syslog_wgopilot >/dev/null 2>&1; then
                syslog_wgopilot "warn" "PBR_ROUTE_ERR" "Failed to set Table ${tbl} default route dev ${wan_dev}"
            else
                logger -t wgopilot -p user.warn "Failed to set Table ${tbl} default route dev ${wan_dev}" 2>/dev/null
            fi
        fi
    else
        _pbr_rc=1
        if type syslog_wgopilot >/dev/null 2>&1; then
            syslog_wgopilot "warn" "PBR_ROUTE_ERR" "Cannot populate Table ${tbl}: no valid WAN device resolved (gw=${gw:-none})"
        else
            logger -t wgopilot -p user.warn "Cannot populate Table ${tbl}: no valid WAN device resolved (gw=${gw:-none})" 2>/dev/null
        fi
    fi
    local lan_dev=$(detect_lan_dev)
    local lan_sub=$(ip -4 route show dev "$lan_dev" proto kernel scope link 2>/dev/null | awk '{print $1}' | head -n1)
    [ -n "$lan_sub" ] && ip route replace "$lan_sub" dev "$lan_dev" scope link table "$tbl" 2>/dev/null
    local _eff_lan_sub="${lan_sub:-$(get_lan_cidr 2>/dev/null)}"
    if [ -n "$wan_dev" ]; then
        local wan_sub=$(ip -4 route show dev "$wan_dev" scope link 2>/dev/null | awk '/\// {print $1; exit}')
        if [ -n "$wan_sub" ]; then
            if [ -z "$_eff_lan_sub" ] || { [ "$wan_sub" != "$_eff_lan_sub" ] && ! cidrs_overlap "$wan_sub" "$_eff_lan_sub"; }; then
                ip route replace "$wan_sub" dev "$wan_dev" scope link table "$tbl" 2>/dev/null
            fi
        fi
    fi
    [ -n "$lan_sub" ] && ip route replace "$lan_sub" dev "$lan_dev" scope link table "$tbl" 2>/dev/null
    if ip link show wgserver >/dev/null 2>&1; then
        local srv_sub=$(ip -4 route show dev wgserver scope link 2>/dev/null | awk '/\// {print $1; exit}')
        [ -n "$srv_sub" ] && ip route replace "$srv_sub" dev wgserver scope link table "$tbl" 2>/dev/null
    fi
    if [ "$(get_config_value "IPV6_MODE" "block")" = "native" ] && [ -n "$wan_dev" ]; then
        local gw6=$(ip -6 route show default dev "$wan_dev" 2>/dev/null | awk '/via/ {for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')
        if [ -n "$gw6" ]; then
            ip -6 route replace default via "$gw6" dev "$wan_dev" table "$tbl" 2>/dev/null || true
        else
            ip -6 route replace default dev "$wan_dev" table "$tbl" 2>/dev/null || true
        fi
    else
        ip -6 route del default table "$tbl" 2>/dev/null || true
    fi
    # Loose reverse-path filtering (rp_filter=2) prevents kernel drops on asymmetric PBR / split-tunnel return packets
    sysctl -w net.ipv4.conf.all.rp_filter=2 >/dev/null 2>&1 || true
    [ -n "$wan_dev" ] && [ -w "/proc/sys/net/ipv4/conf/${wan_dev}/rp_filter" ] && printf '2\n' > "/proc/sys/net/ipv4/conf/${wan_dev}/rp_filter" 2>/dev/null || true
    if ! ip -4 route show default table "$tbl" 2>/dev/null | grep -q .; then
        if [ "$_pbr_rc" -eq 0 ]; then
            if type syslog_wgopilot >/dev/null 2>&1; then
                syslog_wgopilot "warn" "PBR_ROUTE_ERR" "Table ${tbl} has no valid IPv4 default WAN route"
            else
                logger -t wgopilot -p user.warn "Table ${tbl} has no valid IPv4 default WAN route" 2>/dev/null
            fi
        fi
        _pbr_rc=1
    fi
    return "$_pbr_rc"
}

get_cpu_core_count() {
    local cores=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    if [ -z "$cores" ] || [ "$cores" -lt 1 ] 2>/dev/null; then
        cores=$(ls -1d /sys/bus/cpu/devices/cpu[0-9]* 2>/dev/null | wc -l)
    fi
    cores=$(echo "$cores" | tr -dc '0-9')
    [ -z "$cores" ] || [ "$cores" -lt 1 ] 2>/dev/null && cores=1
    echo "$cores"
}

get_cpu_bitmask_hex() {
    local cores="${1:-$(get_cpu_core_count)}"
    [ "$cores" -gt 30 ] 2>/dev/null && cores=30
    if [ "$cores" -le 1 ] 2>/dev/null; then
        echo "1"
    else
        printf '%x' $(( (1 << cores) - 1 ))
    fi
}

apply_multicore_packet_steering() {
    local mode="${1:-1}"
    local cores=$(get_cpu_core_count)
    local mask=$(get_cpu_bitmask_hex "$cores")

    if [ "$mode" = "0" ] || [ "$mode" = "off" ] || [ "$mode" = "false" ]; then
        local _cur_ps _cur_sf _ps_changed=0
        _cur_ps=$(uci -q get network.globals.packet_steering 2>/dev/null)
        _cur_sf=$(uci -q get network.globals.steering_flows 2>/dev/null)
        if [ "$_cur_ps" != "0" ]; then
            uci set network.globals.packet_steering='0' 2>/dev/null
            _ps_changed=1
        fi
        if [ -n "$_cur_sf" ]; then
            uci -q delete network.globals.steering_flows 2>/dev/null
            _ps_changed=1
        fi
        if [ "$_ps_changed" -eq 1 ]; then
            uci commit network 2>/dev/null
            [ -x /etc/init.d/packet_steering ] && /etc/init.d/packet_steering reload >/dev/null 2>&1
        fi
        sysctl -w net.core.rps_sock_flow_entries=0 >/dev/null 2>&1 || true
        for rps in /sys/class/net/*/queues/rx-*/rps_cpus; do
            [ -w "$rps" ] && echo "0" > "$rps" 2>/dev/null
        done
        for fcnt in /sys/class/net/*/queues/rx-*/rps_flow_cnt; do
            [ -w "$fcnt" ] && echo "0" > "$fcnt" 2>/dev/null
        done
        return 0
    fi

    # OpenWrt 23.05 / 24.10 / 25.12 packet-steering.uc uses '2' for All-CPUs mode
    # (whereas '1' pins single-NAPI devices like eth0 to CPU0 only).
    local target_uci="1"
    if [ -f /usr/libexec/network/packet-steering.uc ] && grep -q "case '2':" /usr/libexec/network/packet-steering.uc 2>/dev/null; then
        target_uci="2"
    fi
    if [ "$(uci -q get network.globals.packet_steering)" != "$target_uci" ] || [ "$(uci -q get network.globals.steering_flows)" != "128" ]; then
        uci set network.globals.packet_steering="$target_uci" 2>/dev/null
        uci set network.globals.steering_flows='128' 2>/dev/null
        uci commit network 2>/dev/null
        [ -x /etc/init.d/packet_steering ] && /etc/init.d/packet_steering reload >/dev/null 2>&1
    fi

    if [ "$cores" -ge 2 ]; then
        sysctl -w net.core.rps_sock_flow_entries=32768 >/dev/null 2>&1 || true
        for rps in /sys/class/net/*/queues/rx-*/rps_cpus; do
            case "$rps" in */lo/queues/*) continue ;; esac
            [ -w "$rps" ] && echo "$mask" > "$rps" 2>/dev/null
        done
        for fcnt in /sys/class/net/*/queues/rx-*/rps_flow_cnt; do
            case "$fcnt" in */lo/queues/*) continue ;; esac
            [ -w "$fcnt" ] && echo "2048" > "$fcnt" 2>/dev/null
        done
        for xps in /sys/class/net/*/queues/tx-*/xps_cpus; do
            local _xt="${xps#/sys/class/net/}"
            local xdev="${_xt%%/*}"
            [ -e "/sys/class/net/${xdev}/device" ] || continue
            [ -w "$xps" ] && echo "$mask" > "$xps" 2>/dev/null
        done
    fi
    return 0
}

tune_kernel_buffers() {
    local max_buf="${1:-}"
    if [ -z "$max_buf" ]; then
        local tot_mem=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
        if [ -n "$tot_mem" ] && [ "$tot_mem" -lt 220000 ]; then
            max_buf=1048576
        else
            max_buf=4194304
        fi
    fi
    local def_buf=$((max_buf / 4))
    local tcp_max=$((max_buf * 2))

    mkdir -p /etc/sysctl.d 2>/dev/null
    local sysctl_f="/etc/sysctl.d/99-wgopilot-tuning.conf"
    local tmp_f="/tmp/99-wgopilot-tuning.conf.$$"
    cat << EOF > "$tmp_f"
# WGOPilot™ High-Bitrate Tunnel UDP & TCP Buffer Tuning (RAM-Scaled)
net.core.rmem_max=${max_buf}
net.core.wmem_max=${max_buf}
net.core.rmem_default=${def_buf}
net.core.wmem_default=${def_buf}
net.core.netdev_max_backlog=4096
net.core.rps_sock_flow_entries=32768
net.ipv4.tcp_rmem=4096 262144 ${tcp_max}
net.ipv4.tcp_wmem=4096 262144 ${tcp_max}
net.ipv4.conf.all.rp_filter=2
net.ipv4.conf.default.rp_filter=2
EOF
    if [ "$(get_config_value "WORKLOAD_PROFILE" "")" = "p2p" ]; then
        local tot_m=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
        local ct_p2p=16384
        [ -n "$tot_m" ] && [ "$tot_m" -ge 250000 ] && ct_p2p=32768
        cat << EOF >> "$tmp_f"
net.netfilter.nf_conntrack_max=${ct_p2p}
net.netfilter.nf_conntrack_udp_timeout=15
EOF
    fi
    if [ ! -f "$sysctl_f" ] || ! cmp -s "$tmp_f" "$sysctl_f" 2>/dev/null; then
        mv -f "$tmp_f" "$sysctl_f" 2>/dev/null
    else
        rm -f "$tmp_f" 2>/dev/null
    fi
    sysctl -p "$sysctl_f" >/dev/null 2>&1 || true
    local cfg_ps=$(get_config_value "PACKET_STEERING" "")
    local cur_ps=$(uci -q get network.globals.packet_steering)
    if [ "$cfg_ps" = "0" ]; then
        apply_multicore_packet_steering 0
    elif [ "$cur_ps" != "0" ] || [ "$cfg_ps" = "1" ]; then
        apply_multicore_packet_steering 1
    fi
}

# Source System Conflict Detection, Integrity Audit & Log/Report Hygiene sub-library
[ -f "${HELPERS_DIR}/lib/system_audit.sh" ] && . "${HELPERS_DIR}/lib/system_audit.sh"

# Zero-Clobber Route Guard (Dynamic User Route Protection Engine)
# ==============================================================================

# Dynamically extracts all user static route targets and gateways from live UCI config
get_user_static_routes() {
    # Extract all .target and .gateway values from config route sections in /etc/config/network
    uci -q show network | grep -E '\.(target|gateway)=' | cut -d'=' -f2- | tr -d "'\" "
}

is_user_static_route() {
    local ip="$1"
    [ -z "$ip" ] && return 1
    local clean_ip="${ip%%/*}" r
    for r in $(get_user_static_routes); do
        [ "$clean_ip" = "${r%%/*}" ] && return 0
    done
    return 1
}

clean_stale_routes() {
    local iface="${1:-$(detect_interface)}"
    local gw="${2:-$(detect_wan_gw)}"
    local wan_dev="${3:-$(detect_wan_dev)}"
    local active_ep=$(uci -q get network.${iface}.endpoint_host)
    local curr_ep="$active_ep"
    local active_ip=""
    [ -n "$active_ep" ] && active_ip=$(resolve_domain_ip "$active_ep")
    local act_sess_ip=$(get_active_session_var "ACTIVE_IP")
    act_sess_ip="${act_sess_ip%%:*}"
    local act_sess_res_ip=""
    [ -n "$act_sess_ip" ] && act_sess_res_ip=$(resolve_domain_ip "$act_sess_ip")
    local act_ovpn_ip=$(get_active_session_var "ACTIVE_OVPN_IP")
    act_ovpn_ip="${act_ovpn_ip%%:*}"
    local _ovpn_rem_ips=""
    if [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ]; then
        if [ -f /tmp/wgopilot_ovpn.log ]; then
            local _log_ovpn_ip=$(awk '/Peer Connection Initiated with \[AF_INET\]|link remote: \[AF_INET\]/ { sub(/.*\[AF_INET\]/, ""); sub(/:.*/, ""); ip=$0 } END { print ip }' /tmp/wgopilot_ovpn.log 2>/dev/null)
            [ -n "$_log_ovpn_ip" ] && _ovpn_rem_ips="${_ovpn_rem_ips} ${_log_ovpn_ip}"
        fi
        if [ -f /tmp/wgopilot_ovpn_run.ovpn ]; then
            local _rh _rip
            for _rh in $(awk '/^[ \t]*remote[ \t]+/ {print $2}' /tmp/wgopilot_ovpn_run.ovpn 2>/dev/null); do
                _rip=$(resolve_domain_ip "$_rh")
                [ -n "$_rip" ] && _ovpn_rem_ips="${_ovpn_rem_ips} ${_rip}"
            done
        fi
        if pidof openvpn >/dev/null 2>&1; then
            local _ovpn_net_peer=""
            if command -v ss >/dev/null 2>&1; then
                _ovpn_net_peer=$(ss -tunp 2>/dev/null | awk '/openvpn/ {
                    peer = ($1 ~ /^(tcp|udp)/) ? $6 : $5
                    if (peer ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$/ && peer !~ /^(0\.0\.0\.0|127\.)/) {
                        sub(/:.*/, "", peer); print peer; exit
                    }
                }')
            fi
            if [ -z "$_ovpn_net_peer" ] && command -v netstat >/dev/null 2>&1; then
                _ovpn_net_peer=$(netstat -tunp 2>/dev/null | awk '/openvpn/ {
                    if ($5 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$/ && $5 !~ /^(0\.0\.0\.0|127\.)/) {
                        sub(/:.*/, "", $5); print $5; exit
                    }
                }')
            fi
            [ -n "$_ovpn_net_peer" ] && _ovpn_rem_ips="${_ovpn_rem_ips} ${_ovpn_net_peer}"
        fi
    fi
    local _keep_eps=" ${curr_ep} ${active_ip} ${act_sess_ip} ${act_sess_res_ip} ${act_ovpn_ip} ${_ovpn_rem_ips} "

    local pinned_file="${PATH_PINNED_ROUTES:-/tmp/wgopilot_pinned_routes}"

    # 1. Primary Zero-Clobber Sweep: Only touch routes wgopilot explicitly recorded
    if [ -f "$pinned_file" ]; then
        local remaining_routes=""
        while read -r target_ip || [ -n "$target_ip" ]; do
            [ -z "$target_ip" ] && continue
            local old_ep="$target_ip"

            # Zero-Clobber: If this target is currently active, preserve it
            case "$_keep_eps" in
                *" ${old_ep} "*)
                    remaining_routes="${remaining_routes}${target_ip}\n"
                    continue
                    ;;
            esac

            # Zero-Clobber: If the user added this target to their static routes, DO NOT DELETE!
            if is_user_static_route "$target_ip"; then
                remaining_routes="${remaining_routes}${target_ip}\n"
                continue
            fi

            # Safe to delete: It is a stale wgopilot endpoint not matching active server or user routes
            case "$target_ip" in
                *:*)
                    ip -6 route del "${target_ip}/128" dev "$wan_dev" 2>/dev/null
                    ip -6 route del "$target_ip" dev "$wan_dev" 2>/dev/null
                    ;;
                *)
                    ip route del "$target_ip/32" via "$gw" dev "$wan_dev" 2>/dev/null
                    ip route del "$target_ip/32" dev "$wan_dev" 2>/dev/null || ip route del "$target_ip/32" 2>/dev/null
                    ip route del "$target_ip" via "$gw" dev "$wan_dev" 2>/dev/null
                    ip route del "$target_ip" dev "$wan_dev" 2>/dev/null || ip route del "$target_ip" 2>/dev/null
                    ;;
            esac
        done < "$pinned_file"

        printf "%b" "$remaining_routes" > "$pinned_file" 2>/dev/null
    fi

    # 2. Safety Fallback: Sweep unsubnetted host routes on wan_dev, strictly protecting user static routes
    ip route show dev "$wan_dev" 2>/dev/null | grep 'via' | grep -v 'default' | awk '{print $1}' | while read -r IP_ROUTE; do
        case "$IP_ROUTE" in */*) [ "${IP_ROUTE#*/}" != "32" ] && continue ;; esac
        local _clean_r="${IP_ROUTE%/32}"
        if [ -n "$_clean_r" ]; then
            case "$_keep_eps" in
                *" ${_clean_r} "*) continue ;;
            esac
            if ! is_user_static_route "$IP_ROUTE"; then
                ip route del "$IP_ROUTE" via "$gw" dev "$wan_dev" 2>/dev/null || ip route del "$IP_ROUTE" dev "$wan_dev" 2>/dev/null || ip route del "$IP_ROUTE" 2>/dev/null
            fi
        fi
    done

    local wan_dev6="${wan_dev:-$(detect_wan_dev 2>/dev/null)}"
    if [ -n "$wan_dev6" ]; then
        ip -6 route show dev "$wan_dev6" metric 1 2>/dev/null | grep -vE '^(default|fe80:|ff00:|unreachable)' | awk '{print $1}' | while read -r IP6_ROUTE; do
            case "$IP6_ROUTE" in */*) [ "${IP6_ROUTE#*/}" != "128" ] && continue ;; esac
            local clean_ip6="${IP6_ROUTE%/128}"
            if [ -n "$clean_ip6" ]; then
                case "$_keep_eps" in
                    *" ${clean_ip6} "*) continue ;;
                esac
                if ! is_user_static_route "$clean_ip6"; then
                    ip -6 route del "${clean_ip6}/128" dev "$wan_dev6" 2>/dev/null
                    ip -6 route del "$clean_ip6" dev "$wan_dev6" 2>/dev/null
                fi
            fi
        done
    fi

    # 3. Ensure temporary bootstrap DNS host routes are never left pinned to WAN
    for d_ip in ${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}; do
        case "$_keep_eps" in
            *" ${d_ip} "*) continue ;;
        esac
        if ! is_user_static_route "$d_ip"; then
            ip route del "${d_ip}/32" via "$gw" dev "$wan_dev" 2>/dev/null
            ip route del "${d_ip}/32" dev "$wan_dev" 2>/dev/null
        fi
    done
}

_extract_nslookup_ipv4() {
    local _exclude="${1:-}" _all="${2:-0}" _raw_ips="" _ip=""
    _raw_ips=$(awk -v srv="$_exclude" '
        BEGIN { in_ans = 0 }
        /^[ \t]*Server:/ { in_ans = 0; next }
        /^[ \t]*Name:/ { in_ans = 1; next }
        in_ans && /^[ \t]*Address([ \t]*:|[ \t]+[0-9]+:)/ {
            sub(/^[^:]*:[ \t]*/, "")
            split($0, tok, /[ \t]+/)
            if (tok[1] ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ && tok[1] != srv) {
                print tok[1]
            }
        }
    ')
    for _ip in $_raw_ips; do
        [ "$_ip" != "$_exclude" ] || continue
        if command -v is_valid_ipv4 >/dev/null 2>&1; then
            is_valid_ipv4 "$_ip" || continue
        elif ! printf '%s\n' "$_ip" | awk -F. 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i < 0 || $i > 255) exit 1 }'; then
            continue
        fi
        printf '%s\n' "$_ip"
        [ "$_all" = "1" ] || return 0
    done
}

_resolve_domain_wan_doh() {
    local _dh="$1" _wgw="$2" _wdev="$3" _dip _added_list="" _out=""
    command -v resolve_via_doh >/dev/null 2>&1 || return 1
    if [ -n "$_wdev" ]; then
        for _dip in 1.1.1.1 8.8.8.8 9.9.9.9; do
            if ! ip route show "${_dip}/32" 2>/dev/null | grep -q -F "$_dip" && ! is_user_static_route "$_dip"; then
                if [ -n "$_wgw" ]; then
                    ip route replace "${_dip}/32" via "$_wgw" dev "$_wdev" 2>/dev/null && _added_list="${_added_list} ${_dip}"
                else
                    ip route replace "${_dip}/32" dev "$_wdev" 2>/dev/null && _added_list="${_added_list} ${_dip}"
                fi
            fi
        done
    fi
    _out=$(resolve_via_doh "$_dh" 2>/dev/null | head -n1)
    for _dip in $_added_list; do
        ip route del "${_dip}/32" 2>/dev/null || true
    done
    [ -n "$_out" ] && printf '%s\n' "$_out"
}

_nslookup_ipv4_timeout() {
    local _nhost="$1" _nsrv="${2:-}" _raw="" _rc=0 _res=""
    if [ -n "$_nsrv" ]; then
        _raw=$(run_with_timeout 4 nslookup -type=A "$_nhost" "$_nsrv" 2>&1)
        _rc=$?
    else
        _raw=$(run_with_timeout 4 nslookup -type=A "$_nhost" 2>&1)
        _rc=$?
    fi
    if [ -n "$_raw" ]; then
        _res=$(printf '%s\n' "$_raw" | _extract_nslookup_ipv4 "$_nsrv")
    fi
    if [ -z "$_res" ] && [ "$_rc" -ne 124 ] && [ "$_rc" -ne 143 ] && printf '%s\n' "$_raw" | grep -qiE 'unrecognized|invalid option|usage:'; then
        if [ -n "$_nsrv" ]; then
            _res=$(run_with_timeout 4 nslookup "$_nhost" "$_nsrv" 2>/dev/null | _extract_nslookup_ipv4 "$_nsrv")
        else
            _res=$(run_with_timeout 4 nslookup "$_nhost" 2>/dev/null | _extract_nslookup_ipv4 "")
        fi
    fi
    printf '%s\n' "$_res"
}

resolve_domain_ip() {
    local host="$1"
    case "$host" in
        \[*\]) host="${host#[}"; host="${host%]}" ;;
        *\[*|*\]*) host=$(printf '%s' "$host" | tr -d '[]') ;;
    esac
    if is_valid_ipv4 "$host" || is_valid_ipv6 "$host"; then
        echo "$host"
        return 0
    fi
    case "$host" in
        *[a-zA-Z]*)
            local res_ip=""
            local use_doh="${DOH_BOOTSTRAP:-$(get_config_value "DOH_BOOTSTRAP" "0")}"
            local _cf1="${DNS_CLOUDFLARE%% *}" _cf2="${DNS_CLOUDFLARE##* }"
            [ -z "$_cf1" ] && _cf1="1.1.1.1"
            [ -z "$_cf2" ] && _cf2="1.0.0.1"
            # 1. When VPN tunnel is active (and not known-stalled), resolve strictly inside the encrypted tunnel
            if [ "${WGOPILOT_TUNNEL_STALLED:-0}" != "1" ] && is_tunnel_active; then
                if [ "$use_doh" = "1" ] && command -v resolve_via_doh >/dev/null 2>&1; then
                    res_ip=$(resolve_via_doh "$host" 2>/dev/null | head -n1)
                fi
                [ -z "$res_ip" ] && res_ip=$(_nslookup_ipv4_timeout "$host" "")
                [ -z "$res_ip" ] && res_ip=$(_nslookup_ipv4_timeout "$host" "$_cf1")
            fi
            # 2. When VPN tunnel is down or stalled (recovery/bootstrap), resolve as root (uid 0) via ephemeral /32 WAN route
            if [ -z "$res_ip" ]; then
                local wan_gw=$(detect_wan_gw)
                local wan_dev=$(detect_wan_dev)
                local added_tmp_rt=0
                if [ -n "$wan_dev" ] && ! ip route show "${_cf2}/32" 2>/dev/null | grep -q -F "$_cf2" && ! is_user_static_route "$_cf2"; then
                    if [ -n "$wan_gw" ]; then
                        ip route replace "${_cf2}/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                    else
                        ip route replace "${_cf2}/32" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                    fi
                fi
                if [ "$use_doh" = "1" ]; then
                    res_ip=$(_resolve_domain_wan_doh "$host" "$wan_gw" "$wan_dev")
                fi
                [ -z "$res_ip" ] && res_ip=$(_nslookup_ipv4_timeout "$host" "$_cf2")
                [ -z "$res_ip" ] && [ "$use_doh" != "1" ] && res_ip=$(_resolve_domain_wan_doh "$host" "$wan_gw" "$wan_dev")
                [ "$added_tmp_rt" = "1" ] && ip route del "${_cf2}/32" 2>/dev/null
            fi
            [ -z "$res_ip" ] && res_ip=$(_nslookup_ipv4_timeout "$host" "")
            if [ -n "$res_ip" ]; then
                echo "$res_ip"
                return 0
            fi
            ;;
    esac
    echo "$host"
}

_extract_conf_section_key() {
    local conf_file="$1"
    local key_lc="$2"
    local target_sec="$3"
    local multi="${4:-0}"
    awk -v k_lc="$key_lc" -v tsec="$target_sec" -v multi="$multi" '
    {
        sub(/\r$/, "")
        line = $0
        t = line
        sub(/^[ \t]+/, "", t)
        if (t ~ /^$/ || t ~ /^[#;]/) next
        if (t ~ /^\[/) {
            hdr = tolower(t)
            sub(/[ \t]*[#;].*$/, "", hdr)
            sub(/[ \t]+$/, "", hdr)
            if (hdr == "[interface]") {
                iface_cnt++
                sec = (iface_cnt == 1) ? "interface" : "other"
            } else if (hdr == "[peer]") {
                peer_cnt++
                sec = (peer_cnt == 1) ? "peer1" : "other"
            } else {
                sec = "other"
            }
            next
        }
        if (tsec == "any1") {
            if (sec != "" && sec != "interface" && sec != "peer1") next
        } else {
            if (sec != tsec) next
        }
        eq = index(line, "=")
        if (eq == 0) next
        lhs = tolower(substr(line, 1, eq - 1))
        gsub(/^[ \t]+|[ \t]+$/, "", lhs)
        if (lhs == k_lc) {
            val = substr(line, eq + 1)
            sub(/[ \t]*[#;].*$/, "", val)
            gsub(/^[ \t]+|[ \t]+$/, "", val)
            if (val != "") {
                print val
                if (multi != 1) exit
            }
        }
    }' "$conf_file" 2>/dev/null
}

parse_conf_value() {
    local conf_file="$1"
    local key="$2"
    [ -f "$conf_file" ] || return 1
    local key_lc=$(printf '%s' "$key" | tr 'A-Z' 'a-z')
    case "$key_lc" in
        dns)
            local raw_dns=$(_extract_conf_section_key "$conf_file" "dns" "interface" 1)
            normalize_dns_list "$raw_dns"
            ;;
        address)
            local raw_addr=$(_extract_conf_section_key "$conf_file" "address" "interface" 1)
            normalize_cidr_list "$raw_addr"
            ;;
        allowedips)
            local raw_aips=$(_extract_conf_section_key "$conf_file" "allowedips" "peer1" 1)
            normalize_cidr_list "$raw_aips"
            ;;
        privatekey)
            local val=$(_extract_conf_section_key "$conf_file" "privatekey" "interface" 0 | tr -d ' \t\r' | head -n1)
            case "$val" in
                VAULT_MANAGED*|"")
                    local resolved=$(vault_resolve_conf_private_key "$conf_file" 2>/dev/null)
                    [ -n "$resolved" ] && val="$resolved"
                    ;;
            esac
            echo "$val"
            ;;
        presharedkey)
            local val=$(_extract_conf_section_key "$conf_file" "presharedkey" "peer1" 0 | tr -d ' \t\r' | head -n1)
            case "$val" in
                VAULT_MANAGED*)
                    local resolved=$(vault_resolve_conf_preshared_key "$conf_file" 2>/dev/null)
                    [ -n "$resolved" ] && val="$resolved"
                    ;;
            esac
            echo "$val"
            ;;
        publickey|endpoint|persistentkeepalive)
            _extract_conf_section_key "$conf_file" "$key_lc" "peer1" 0 | tr -d ' \t\r' | head -n1
            ;;
        *)
            _extract_conf_section_key "$conf_file" "$key_lc" "any1" 0 | tr -d ' \t\r' | head -n1
            ;;
    esac
}

lookup_airport() {
    local c="$1"
    local cc="$2"
    local clean_c=$(echo "$c" | cut -d':' -f1 | tr 'A-Z' 'a-z' | tr '_ ' '--' | tr -d '\r')
    local clean_cc=$(echo "$cc" | tr 'A-Z' 'a-z' | tr -d '\r ')
    if [ -z "$clean_cc" ] && echo "$c" | grep -q ':'; then
        clean_cc=$(echo "$c" | cut -d':' -f2 | tr 'A-Z' 'a-z' | tr -d '\r ')
    fi
    local res=""
    if [ -f "$AIRPORTS_FILE" ]; then
        if [ -n "$clean_cc" ]; then
            res=$(grep -i "^${clean_c}:${clean_cc}=" "$AIRPORTS_FILE" 2>/dev/null | cut -d'=' -f2 | tr -d '\r ' | tr 'A-Z' 'a-z' | head -n1)
        fi
        if [ -z "$res" ]; then
            res=$(grep -i "^${clean_c}:" "$AIRPORTS_FILE" 2>/dev/null | head -n1 | cut -d'=' -f2 | tr -d '\r ' | tr 'A-Z' 'a-z')
        fi
    fi
    if [ -z "$res" ]; then
        res=$(echo "$clean_c" | tr -cd 'a-z0-9' | cut -c1-6)
    fi
    echo "${res:-custom}"
}

format_city_conf_folder() {
    local raw_c="$1"
    local raw_cc="$2"
    local raw_ap="$3"

    if echo "$raw_c" | grep -q ':'; then
        [ -z "$raw_cc" ] && raw_cc=$(echo "$raw_c" | cut -d':' -f2)
        raw_c=$(echo "$raw_c" | cut -d':' -f1)
    fi

    local clean_c=$(echo "$raw_c" | tr 'A-Z' 'a-z' | tr -d '\r' | sed 's/^[ \t]*//;s/[ \t]*$//' | tr ' -' '__' | tr -cd 'a-z0-9_')
    local clean_cc=$(echo "$raw_cc" | tr 'A-Z' 'a-z' | tr -cd 'a-z' | cut -c1-2)

    if [ -f "$AIRPORTS_FILE" ]; then
        if [ "${#clean_c}" -eq 3 ]; then
            local ap_match=$(grep -i "=${clean_c}$" "$AIRPORTS_FILE" 2>/dev/null | head -n1)
            if [ -n "$ap_match" ]; then
                [ -z "$raw_ap" ] && raw_ap="$clean_c"
                clean_c=$(echo "$ap_match" | cut -d':' -f1 | tr ' -' '__' | tr -cd 'a-z0-9_')
                [ -z "$clean_cc" ] && clean_cc=$(echo "$ap_match" | cut -d':' -f2 | cut -d'=' -f1 | tr 'A-Z' 'a-z' | tr -cd 'a-z')
            fi
        fi
        if [ -z "$clean_cc" ] && [ -n "$clean_c" ]; then
            local hyph_c=$(echo "$clean_c" | tr '_' '-')
            clean_cc=$(grep -iE "^(${clean_c}|${hyph_c}):" "$AIRPORTS_FILE" 2>/dev/null | head -n1 | cut -d':' -f2 | cut -d'=' -f1 | tr 'A-Z' 'a-z' | tr -cd 'a-z')
        fi
    fi

    local clean_ap=$(echo "$raw_ap" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
    if [ -z "$clean_ap" ] && [ -n "$clean_c" ]; then
        local hyph_c=$(echo "$clean_c" | tr '_' '-')
        clean_ap=$(lookup_airport "$hyph_c" "$clean_cc")
    fi

    [ -z "$clean_c" ] && { echo "${clean_ap:-custom}"; return 0; }

    if echo "$clean_c" | grep -qE '^[a-z]{2}_[a-z0-9_]+_[a-z0-9]{3}$'; then
        echo "$clean_c"
        return 0
    fi

    local folder="$clean_c"
    if [ -n "$clean_cc" ]; then
        folder="${clean_cc}_${clean_c}"
    fi
    if [ -n "$clean_ap" ] && [ "$clean_ap" != "custom" ] && [ "$clean_ap" != "$clean_c" ] && [ "$clean_ap" != "$folder" ]; then
        folder="${folder}_${clean_ap}"
    fi
    echo "$folder"
}

prompt_save_folder() {
    local def_folder="$1"
    local prov="${PROVIDER:-nordvpn}"
    [ -z "$def_folder" ] && def_folder="custom"
    local in_f

    echo "------------------------------------------" >&2
    printf "Target folder [%s/%s]: " "$prov" "$def_folder" >&2
    if read -r in_f; then
        in_f=$(echo "$in_f" | tr -d '\r' | tr ' ' '_' | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_/-')
    fi
    echo "${in_f:-$def_folder}"
}

save_wireguard_profile() {
    local srv_host="$1"
    local srv_ip="$2"
    local srv_pk="$3"
    local city_name="$4"
    local country_code="$5"
    local custom_folder="$6"
    local prov="$7"

    [ -z "$prov" ] && prov="${PROVIDER:-nordvpn}"
    prov=$(echo "$prov" | tr 'A-Z' 'a-z' | tr -d ' ')

    local target_dir=""
    if echo "$custom_folder" | grep -q '/'; then
        target_dir="${CONFIG_DIR}/${custom_folder}"
    else
        local folder_name="$custom_folder"
        local def_ap=$(lookup_airport "$city_name" "$country_code")
        if [ -z "$folder_name" ] || [ "$folder_name" = "$def_ap" ] || [ "$folder_name" = "$city_name" ]; then
            folder_name=$(format_city_conf_folder "$city_name" "$country_code" "$def_ap")
        fi
        [ -z "$folder_name" ] && folder_name="custom"
        target_dir="${CONFIG_DIR}/${prov}/${folder_name}"
    fi
    mkdir -p "$target_dir"

    local short_name=$(echo "$srv_host" | cut -d'.' -f1)
    [ -z "$short_name" ] && short_name="$srv_host"
    [ -z "$short_name" ] && short_name="$srv_ip"

    local iface="${INTERFACE:-$(detect_interface)}"
    local curr_priv=$(uci -q get network.${iface}.private_key)
    curr_priv=${curr_priv:-"YOUR_CLIENT_PRIVATE_KEY"}
    local curr_addr=$(uci -q get network.${iface}.addresses)
    if [ -z "$curr_addr" ]; then
        local p_sc_ip=$(get_provider_script "$prov")
        [ -f "$p_sc_ip" ] && curr_addr=$(sh "$p_sc_ip" get_default_client_ip 2>/dev/null)
    fi
    curr_addr=${curr_addr:-"10.5.0.2/16"}
    local conf_addr_fmt=$(format_cidr_for_conf "$curr_addr")
    local curr_dns="${DNS:-$(uci -q get network.${iface}.dns)}"
    if [ -z "$curr_dns" ]; then
        curr_dns=$(get_provider_default_dns "$prov")
    fi
    curr_dns=${curr_dns:-"1.1.1.1 9.9.9.9"}
    local conf_dns_fmt=$(format_dns_for_conf "$curr_dns")
    local curr_mtu="${MTU:-$(uci -q get network.${iface}.mtu)}"
    curr_mtu=${curr_mtu:-"1350"}

    local eff_ka="${KEEPALIVE:-25}"
    eff_ka=$(echo "$eff_ka" | tr -dc '0-9')
    eff_ka=${eff_ka:-25}
    local def_p=""
    local p_sc=$(get_provider_script "$prov")
    [ -f "$p_sc" ] && def_p=$(sh "$p_sc" get_default_port 2>/dev/null)
    def_p="${def_p:-51820}"
    local ep_fmt=$(format_endpoint_host_port "${srv_host:-$srv_ip}" "$def_p")

    local out_conf="${target_dir}/${short_name}.conf"
    local old_u=$(umask)
    umask 077
    cat << CONF_EOF > "$out_conf"
[Interface]
PrivateKey = ${curr_priv}
Address = ${conf_addr_fmt}
DNS = ${conf_dns_fmt}
MTU = ${curr_mtu}

[Peer]
PublicKey = ${srv_pk}
AllowedIPs = 0.0.0.0/0, ::/0
Endpoint = ${ep_fmt}
PersistentKeepalive = ${eff_ka}
CONF_EOF

    chmod 600 "$out_conf" 2>/dev/null
    vault_scrub_conf_file "$out_conf"
    umask "$old_u"
    unset -v curr_priv
    echo "$out_conf"
}

# ==============================================================================
# Interactive Tunnel Server & Relay Picker Engine (Delegated to server_picker.sh)
# ==============================================================================

server_selection_picker() {
    local picker_script="${SERVER_PICKER_HELPER:-${HELPERS_DIR}/server_picker.sh}"
    if [ "${_WGOPILOT_PICKER_LOADING:-0}" = "1" ]; then
        _WGOPILOT_PICKER_LOADING=0
        echo "❌ Server picker failed to register itself: $picker_script"
        return 1
    fi
    if [ -f "$picker_script" ]; then
        _WGOPILOT_PICKER_LOADING=1
        . "$picker_script"
        local _sp_rc=0
        server_selection_picker "$@" || _sp_rc=$?
        _WGOPILOT_PICKER_LOADING=0
        return "$_sp_rc"
    else
        echo "❌ Server picker not found: $picker_script"
        return 1
    fi
}

pin_endpoint_route() {
    local host="$1"
    case "$host" in *.*.*.*:*) host="${host%:*}" ;; esac
    local gw="${2:-$(detect_wan_gw)}"
    local wan_dev="${3:-$(detect_wan_dev)}"
    if [ -n "$host" ]; then
        local ip_target=$(resolve_domain_ip "$host")
        [ -z "$ip_target" ] && ip_target="$host"
        case "$ip_target" in *.*.*.*:*) ip_target="${ip_target%:*}" ;; esac
        case "$ip_target" in
            *:*)
                local wan_dev6
                wan_dev6=$(detect_wan_dev 2>/dev/null)
                [ -n "$wan_dev6" ] && ip -6 route replace "${ip_target}/128" dev "$wan_dev6" metric 1 2>/dev/null || true
                local pinned_file6="${PATH_PINNED_ROUTES:-/tmp/wgopilot_pinned_routes}"
                if [ -n "$ip_target" ] && ! grep -qs "^${ip_target}\$" "$pinned_file6" 2>/dev/null; then
                    echo "$ip_target" >> "$pinned_file6"
                fi
                return 0
                ;;
        esac
        if [ -n "$gw" ] && [ -n "$wan_dev" ]; then
            ip route replace "$ip_target/32" via "$gw" dev "$wan_dev" 2>/dev/null
        elif [ -n "$wan_dev" ]; then
            ip route replace "$ip_target/32" dev "$wan_dev" 2>/dev/null
        fi
        local pinned_file="${PATH_PINNED_ROUTES:-/tmp/wgopilot_pinned_routes}"
        if [ -n "$ip_target" ] && ! grep -qs "^${ip_target}\$" "$pinned_file" 2>/dev/null; then
            echo "$ip_target" >> "$pinned_file"
        fi
    fi
}

# ==============================================================================
# HTTP Client Utilities (Resilient Fallback Engine)
# ==============================================================================

http_get() {
    local url="$1"
    local timeout="${2:-6}"
    local header="$3"
    local header_arg=""
    [ -n "$header" ] && header_arg="--header=${header}"

    local resp=""
    local res_opt=""
    if ! is_tunnel_active; then
        local _uh u_host=""
        case "$url" in
            *://*)
                _uh="${url#*://}"; _uh="${_uh%%/*}"
                case "$_uh" in
                    \[*\]:*|\[*\]) _uh="${_uh#\[}"; u_host="${_uh%%\]*}" ;;
                    *) u_host="${_uh%%:*}" ;;
                esac
                ;;
            *) u_host=$(echo "$url" | awk -F/ '{print $3}' | cut -d: -f1) ;;
        esac
        if [ -n "$u_host" ] && ! is_valid_ipv4 "$u_host" && ! is_valid_ipv6 "$u_host"; then
            local u_ip=$(resolve_domain_ip "$u_host")
            if [ -n "$u_ip" ] && [ "$u_ip" != "$u_host" ]; then
                res_opt="--resolve ${u_host}:443:${u_ip} --resolve ${u_host}:80:${u_ip}"
            fi
        fi
    fi

    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        case "$url" in
            https://*)
                logger -t wgopilot "HTTPS request aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
                return 1
                ;;
        esac
    fi

    local _use_v4_flag=""
    case "$url" in
        *"["*"]"*) ;;
        *)
            if [ "$(get_config_value "IPV6_MODE" "block" 2>/dev/null)" != "native" ] && \
               ! ip -6 route show default 2>/dev/null | grep -vq 'unreachable'; then
                _use_v4_flag="-4"
            fi
            ;;
    esac

    local _tried_ucf=0
    if [ -z "$res_opt" ] && [ -z "$header" ] && command -v uclient-fetch >/dev/null 2>&1; then
        _tried_ucf=1
        if [ -n "$_use_v4_flag" ]; then
            resp=$(uclient-fetch -4 -q -T "$timeout" -O - "$url" 2>/dev/null)
        else
            resp=$(uclient-fetch -q -T "$timeout" -O - "$url" 2>/dev/null)
        fi
    fi
    if [ -z "$resp" ] && command -v curl >/dev/null 2>&1; then
        if [ -n "$header" ]; then
            local _esc_hdr
            _esc_hdr=$(printf '%s' "$header" | tr -d '\r\n' | sed 's/\\/\\\\/g; s/"/\\"/g')
            if [ -n "$_use_v4_flag" ]; then
                resp=$(printf 'header = "%s"\n' "$_esc_hdr" | curl -4 -s -m "$timeout" $res_opt -K - "$url" 2>/dev/null)
            else
                resp=$(printf 'header = "%s"\n' "$_esc_hdr" | curl -s -m "$timeout" $res_opt -K - "$url" 2>/dev/null)
            fi
            unset -v _esc_hdr
        else
            if [ -n "$_use_v4_flag" ]; then
                resp=$(curl -4 -s -m "$timeout" $res_opt "$url" 2>/dev/null)
            else
                resp=$(curl -s -m "$timeout" $res_opt "$url" 2>/dev/null)
            fi
        fi
    fi
    if [ -z "$resp" ] && [ "$_tried_ucf" -eq 0 ] && [ -z "$header" ] && command -v uclient-fetch >/dev/null 2>&1; then
        if [ -n "$_use_v4_flag" ]; then
            resp=$(uclient-fetch -4 -q -T "$timeout" -O - "$url" 2>/dev/null)
        else
            resp=$(uclient-fetch -q -T "$timeout" -O - "$url" 2>/dev/null)
        fi
    fi
    echo "$resp"
}

http_download() {
    local url="$1"
    local dest="$2"
    local timeout="${3:-10}"

    rm -f "$dest" 2>/dev/null
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        case "$url" in
            https://*)
                logger -t wgopilot "HTTPS download aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
                return 1
                ;;
        esac
    fi
    local res_opt=""
    if ! is_tunnel_active; then
        local _uh u_host=""
        case "$url" in
            *://*)
                _uh="${url#*://}"; _uh="${_uh%%/*}"
                case "$_uh" in
                    \[*\]:*|\[*\]) _uh="${_uh#\[}"; u_host="${_uh%%\]*}" ;;
                    *) u_host="${_uh%%:*}" ;;
                esac
                ;;
            *) u_host=$(echo "$url" | awk -F/ '{print $3}' | cut -d: -f1) ;;
        esac
        if [ -n "$u_host" ] && ! is_valid_ipv4 "$u_host" && ! is_valid_ipv6 "$u_host"; then
            local u_ip=$(resolve_domain_ip "$u_host")
            if [ -n "$u_ip" ] && [ "$u_ip" != "$u_host" ]; then
                res_opt="--resolve ${u_host}:443:${u_ip} --resolve ${u_host}:80:${u_ip}"
            fi
        fi
    fi

    if command -v curl >/dev/null 2>&1; then
        curl -sSL -m "$timeout" $res_opt -o "$dest" "$url" 2>/dev/null
    fi
    if [ ! -s "$dest" ] && command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -T "$timeout" -O "$dest" "$url" 2>/dev/null
    fi
    [ -s "$dest" ]
}

# ==============================================================================
# LED Display Formatter & Hardware Translation
# ==============================================================================

_classify_led_tok() {
    local tok="$1"
    case "$tok" in *[A-Z]*) tok=$(printf '%s' "$tok" | tr 'A-Z' 'a-z') ;; esac
    case "$tok" in
        white|blue|green|red|amber|orange|yellow|purple)
            echo "color:$(title_case "$tok")"
            ;;
        wan|lan|lan[0-9]|wlan|wlan[0-9]|wifi|wifi[0-9]|wps|vpn|internet)
            echo "func:$(printf '%s' "$tok" | tr 'a-z' 'A-Z')"
            ;;
        system|sys|status|power|pwr|activity|act|diag|info|usb|usb[0-9])
            case "$tok" in
                sys) echo "func:System" ;;
                pwr) echo "func:Power" ;;
                act) echo "func:Activity" ;;
                *) echo "func:$(title_case "$tok")" ;;
            esac
            ;;
        *)
            echo "unknown:$1"
            ;;
    esac
}

format_led_display_name() {
    local dev="$1"
    local mode="${2:-pulse}"
    [ -z "$dev" ] && { echo "⚪ Disabled"; return 0; }

    local _p1="" _p2="" _p3="" _p4="" _crest=""
    IFS=':' read -r _p1 _p2 _p3 _p4 _crest <<EOF
$dev
EOF
    local func="" color="" tok_res="" _kind="" _val=""

    case "$dev" in
        *:*:*:*)
            tok_res=$(_classify_led_tok "$_p3"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            tok_res=$(_classify_led_tok "$_p4"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            [ -z "$func" ] && func="$_p4"
            [ -z "$color" ] && color="$_p3"
            ;;
        *:*:*)
            tok_res=$(_classify_led_tok "$_p2"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            tok_res=$(_classify_led_tok "$_p3"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            [ -z "$func" ] && func="$_p3"
            [ -z "$color" ] && color="$_p2"
            ;;
        *:*)
            tok_res=$(_classify_led_tok "$_p1"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            tok_res=$(_classify_led_tok "$_p2"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "color" ] && color="$_val"
            [ "$_kind" = "func" ] && func="$_val"
            [ -z "$func" ] && func="$_p2"
            [ -z "$color" ] && color="$_p1"
            ;;
        *)
            tok_res=$(_classify_led_tok "$dev"); _kind="${tok_res%%:*}"; _val="${tok_res#*:}"
            [ "$_kind" = "func" ] && func="$_val"
            [ "$_kind" = "color" ] && color="$_val"
            [ -z "$func" ] && [ -z "$color" ] && func="$dev"
            ;;
    esac

    local name=""
    if [ -n "$func" ] && [ -n "$color" ]; then
        name="${func} ${color}"
    elif [ -n "$func" ]; then
        name="${func}"
    elif [ -n "$color" ]; then
        name="${color}"
    else
        name="$dev"
    fi

    local m_str="$mode"
    [ "$m_str" = "default-on" ] && m_str="on"

    local result="${name} (${m_str})"
    if [ ${#result} -gt 20 ]; then
        while [ ${#result} -gt 19 ]; do
            result="${result%?}"
        done
        result="${result}…"
    fi
    echo "🟢 ${result}"
}

# ==============================================================================
# Public IP, Geolocation & Tunnel Diagnostics
# ==============================================================================

get_us_state_code() {
    local c_norm=$(echo "$1" | tr 'A-Z' 'a-z' | tr -d ' -_')
    case "$c_norm" in
        charlotte|raleigh) echo "NC" ;;
        atlanta) echo "GA" ;;
        miami|tampa|orlando|jacksonville) echo "FL" ;;
        dallas|houston|austin|sanantonio|fortworth) echo "TX" ;;
        ashburn|manassas|richmond) echo "VA" ;;
        chicago) echo "IL" ;;
        newyork|nyc|buffalo) echo "NY" ;;
        losangeles|sanfrancisco|sanjose|sandiego|sacramento) echo "CA" ;;
        seattle|spokane) echo "WA" ;;
        denver) echo "CO" ;;
        phoenix) echo "AZ" ;;
        saltlakecity) echo "UT" ;;
        lasvegas|reno) echo "NV" ;;
        kansascity|stlouis) echo "MO" ;;
        minneapolis) echo "MN" ;;
        detroit) echo "MI" ;;
        boston) echo "MA" ;;
        philadelphia|pittsburgh) echo "PA" ;;
        washington|dc) echo "DC" ;;
        albuquerque) echo "NM" ;;
        anchorage) echo "AK" ;;
        honolulu) echo "HI" ;;
        cheyenne) echo "WY" ;;
        billings) echo "MT" ;;
        boise) echo "ID" ;;
        portland) echo "OR" ;;
        neworleans) echo "LA" ;;
        nashville|memphis) echo "TN" ;;
        indianapolis) echo "IN" ;;
        columbus|cleveland|cincinnati) echo "OH" ;;
        louisville) echo "KY" ;;
        omaha) echo "NE" ;;
        desmoines) echo "IA" ;;
        milwaukee) echo "WI" ;;
        baltimore) echo "MD" ;;
        newark|secaucus) echo "NJ" ;;
        *) echo "" ;;
    esac
}

get_ca_province_code() {
    local c_norm=$(echo "$1" | tr 'A-Z' 'a-z' | tr -d ' -_')
    case "$c_norm" in
        toronto|ottawa) echo "ON" ;;
        montreal|quebec) echo "QC" ;;
        vancouver) echo "BC" ;;
        calgary|edmonton) echo "AB" ;;
        *) echo "" ;;
    esac
}

get_public_ip() {
    if ! is_tunnel_active && [ "$(get_killswitch_status)" = "1" ]; then
        echo ""
        return 1
    fi
    local ip=$(http_get "https://api.ipify.org" 3)
    [ -z "$ip" ] && ip=$(http_get "https://ifconfig.me" 3)
    echo "$ip" | tr -d '\r\n '
}

get_ip_field() {
    local target_ip="$1"
    local field="$2"
    [ -z "$target_ip" ] && target_ip=$(get_public_ip)
    [ -z "$target_ip" ] || [ -z "$field" ] && return 1

    local json=$(http_get "https://ipinfo.io/${target_ip}/json" 3)
    [ -n "$json" ] && echo "$json" | grep -i "\"${field}\"" | cut -d'"' -f4
}

get_ip_geolocation() {
    local target_ip="$1"
    [ -z "$target_ip" ] && target_ip=$(get_public_ip)
    if [ -z "$target_ip" ]; then
        if ! is_tunnel_active && [ "$(get_killswitch_status)" = "1" ]; then
            echo "Sealed (Kill Switch)"
        else
            echo "Unavailable"
        fi
        return 1
    fi

    # 1. Check session cache if matching current external IP
    local cached_ip=$(get_active_session_var "ACTIVE_EXTERNAL_IP")
    local cached_loc=$(get_active_session_var "ACTIVE_LOCATION")
    if [ -n "$cached_loc" ] && [ "$cached_loc" != "Unknown Location" ] && [ "$cached_loc" != "Protected" ] && [ "$cached_loc" != "Disconnected" ]; then
        if [ "$target_ip" = "$cached_ip" ] || [ -z "$cached_ip" ]; then
            echo "$cached_loc"
            return 0
        fi
    fi

    # 2. Query ipwho.is over HTTPS (high-accuracy for VPN egress subnets, returns region_code)
    local json=$(http_get "https://ipwho.is/${target_ip}" 3)
    if [ -n "$json" ] && echo "$json" | grep -q '"success":true'; then
        local geo_city="" geo_region="" geo_country=""
        if command -v jsonfilter >/dev/null 2>&1; then
            geo_city=$(echo "$json" | jsonfilter -e "@.city" 2>/dev/null)
            geo_region=$(echo "$json" | jsonfilter -e "@.region_code" 2>/dev/null)
            [ -z "$geo_region" ] && geo_region=$(echo "$json" | jsonfilter -e "@.region" 2>/dev/null)
            geo_country=$(echo "$json" | jsonfilter -e "@.country_code" 2>/dev/null)
        else
            geo_city=$(echo "$json" | tr ',' '\n' | grep '"city"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            geo_region=$(echo "$json" | tr ',' '\n' | grep '"region_code"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            [ -z "$geo_region" ] && geo_region=$(echo "$json" | tr ',' '\n' | grep '"region"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            geo_country=$(echo "$json" | tr ',' '\n' | grep '"country_code"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
        fi
        if [ -n "$geo_city" ]; then
            local c_code_lower=$(echo "$geo_country" | tr 'A-Z' 'a-z')
            if [ "$c_code_lower" = "us" ] || [ -z "$geo_country" ]; then
                local auth_st=$(get_us_state_code "$geo_city")
                [ -n "$auth_st" ] && geo_region="$auth_st"
            elif [ "$c_code_lower" = "ca" ]; then
                local auth_pr=$(get_ca_province_code "$geo_city")
                [ -n "$auth_pr" ] && geo_region="$auth_pr"
            fi
            if [ -n "$geo_region" ] && [ "$geo_region" != "$geo_city" ]; then
                echo "${geo_city}, ${geo_region} (${geo_country:-US})"
            else
                echo "${geo_city} (${geo_country:-US})"
            fi
            return 0
        fi
    fi

    # 3. Fallback to ipinfo.io over HTTPS
    json=$(http_get "https://ipinfo.io/${target_ip}/json" 3)
    if [ -n "$json" ] && ! echo "$json" | grep -q 'Rate limit'; then
        local geo_city=$(echo "$json" | grep -i '"city"' | cut -d'"' -f4)
        local geo_region=$(echo "$json" | grep -i '"region"' | cut -d'"' -f4)
        local geo_country=$(echo "$json" | grep -i '"country"' | cut -d'"' -f4)
        if [ -n "$geo_city" ]; then
            local c_code_lower=$(echo "$geo_country" | tr 'A-Z' 'a-z')
            if [ "$c_code_lower" = "us" ] || [ -z "$geo_country" ]; then
                local auth_st=$(get_us_state_code "$geo_city")
                [ -n "$auth_st" ] && geo_region="$auth_st"
            elif [ "$c_code_lower" = "ca" ]; then
                local auth_pr=$(get_ca_province_code "$geo_city")
                [ -n "$auth_pr" ] && geo_region="$auth_pr"
            fi
            if [ -n "$geo_region" ] && [ "$geo_region" != "$geo_city" ]; then
                echo "${geo_city}, ${geo_region} (${geo_country})"
            else
                echo "${geo_city} (${geo_country})"
            fi
            return 0
        fi
    fi

    local act_city=$(get_active_session_var "ACTIVE_CITY")
    [ -n "$act_city" ] && { echo "$act_city"; return 0; }
    echo "Unknown Location"
}


get_handshake_age() {
    local target_pubkey="$1"
    local iface="${2:-$(detect_interface)}"
    local handshake="" _wgb
    _wgb=$(_wg_bin "$iface")

    if [ -n "$target_pubkey" ]; then
        handshake=$("$_wgb" show "${iface}" latest-handshakes 2>/dev/null | awk -v pk="$target_pubkey" '$1==pk {print $2; exit}')
    fi
    [ -z "$handshake" ] && handshake=$("$_wgb" show "${iface}" latest-handshakes 2>/dev/null | awk 'NR==1 {print $2; exit}')

    if [ -n "$handshake" ] && [ "$handshake" -gt 0 ] 2>/dev/null; then
        local now=$(date +%s)
        echo $((now - handshake))
        return 0
    fi
    echo "-1"
    return 1
}

get_latest_handshake_age() {
    get_handshake_age "$1" "${2:-$(detect_interface)}"
}

is_wireguard_connected() {
    local target_pubkey="$1"
    local max_age="${2:-150}"
    local iface="${3:-$(detect_interface)}"

    local age=$(get_handshake_age "$target_pubkey" "$iface")
    if [ "$age" -ge 0 ] && [ "$age" -le "$max_age" ]; then
        return 0
    fi

    if ping -c 1 -W 1 -I "$iface" 1.1.1.1 >/dev/null 2>&1; then
        return 0
    fi

    return 1
}

get_filtered_logs() {
    local hours="${1:-2}"
    local now_ts=$(date +%s 2>/dev/null || echo 0)
    local cur_m=$(date +%m 2>/dev/null | sed 's/^0//')
    local cur_d=$(date +%d 2>/dev/null | sed 's/^0//')
    local cur_h=$(date +%H 2>/dev/null | sed 's/^0//')
    local cur_min=$(date +%M 2>/dev/null | sed 's/^0//')
    local cur_s=$(date +%S 2>/dev/null | sed 's/^0//')
    logread 2>/dev/null | awk -v hours="${hours:-2}" -v cm="${cur_m:-1}" -v cd="${cur_d:-1}" -v ch="${cur_h:-0}" -v cmin="${cur_min:-0}" -v cs="${cur_s:-0}" '
    BEGIN {
        m["Jan"]=1; m["Feb"]=2; m["Mar"]=3; m["Apr"]=4; m["May"]=5; m["Jun"]=6;
        m["Jul"]=7; m["Aug"]=8; m["Sep"]=9; m["Oct"]=10; m["Nov"]=11; m["Dec"]=12;
        md[1]=0; md[2]=31; md[3]=59; md[4]=90; md[5]=120; md[6]=151;
        md[7]=181; md[8]=212; md[9]=243; md[10]=273; md[11]=304; md[12]=334;
        now_sec = ((md[cm] + cd) * 86400) + (ch * 3600) + (cmin * 60) + cs;
        win_sec = hours * 3600;
    }
    {
        if ($5 ~ /^[0-9]{4}$/ && ($2 in m) && split($4, t, ":") == 3) {
            l_sec = ((md[m[$2]] + ($3 + 0)) * 86400) + ((t[1] + 0) * 3600) + ((t[2] + 0) * 60) + (t[3] + 0);
            diff = now_sec - l_sec;
            if (diff < -43200) diff += 31536000;
            if (diff <= win_sec) print $0;
        } else {
            print $0;
        }
    }' | tail -n 500
}

SESSION_FILE="${SESSION_FILE:-/tmp/wgopilot_session}"
PERSIST_SESSION_FILE="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"

persist_active_session() {
    [ -s "$SESSION_FILE" ] || return 1
    local _tmp_sess="${PERSIST_SESSION_FILE}.tmp.$$"
    local _old_u=$(umask)
    umask 077
    if cp -f "$SESSION_FILE" "$_tmp_sess" 2>/dev/null && [ -s "$_tmp_sess" ]; then
        chmod 600 "$_tmp_sess" 2>/dev/null
        sync 2>/dev/null || true
        if mv -f "$_tmp_sess" "$PERSIST_SESSION_FILE" 2>/dev/null; then
            chmod 600 "$PERSIST_SESSION_FILE" 2>/dev/null
            sync 2>/dev/null || true
            umask "$_old_u"
            return 0
        fi
    fi
    rm -f "$_tmp_sess" 2>/dev/null
    umask "$_old_u"
    return 1
}

record_recent_destination() {
    local tgt="$1"
    local city_lbl="$2"
    local prov="${3:-${PROVIDER:-nordvpn}}"
    local host="$4"
    [ -z "$tgt" ] && tgt="$city_lbl"
    [ -z "$tgt" ] && return 0
    [ -z "$city_lbl" ] && city_lbl="$tgt"

    local clean_t=$(printf "%s" "$tgt" | cut -d'^' -f1 | cut -d';' -f1 | awk -F':' '{if (NF>=2) print $1":"substr($2,1,2); else print $1}' | tr -d ';\r\n|^' | sed 's/^[ \t]*//;s/[ \t]*$//')
    local clean_l=$(printf "%s" "$city_lbl" | cut -d'^' -f1 | cut -d';' -f1 | tr -d ';\r\n|^' | sed 's/^[ \t]*//;s/[ \t]*$//')
    local clean_p=$(printf "%s" "$prov" | tr -cd 'a-zA-Z0-9_-')
    local clean_h=$(printf "%s" "$host" | cut -d'^' -f1 | cut -d';' -f1 | tr -d ';\r\n|^' | sed 's/^[ \t]*//;s/[ \t]*$//')
    [ -z "$clean_t" ] && return 0

    # Never record raw failover server IPv4 addresses into Recent Destinations on automated providers
    if is_provider_automated "$clean_p" && [ "$(get_config_value "GATE_SELECT" "pool")" != "dedicated" ]; then
        if is_valid_ipv4 "$clean_t" && is_valid_ipv4 "$clean_l"; then
            return 0
        fi
    fi

    local cur_raw=$(get_config_value "RECENT_DESTINATIONS" "")
    local new_entry="${clean_t}^${clean_l}^${clean_p}^${clean_h}"
    local out_list="$new_entry"
    local count=1
    local clean_tl="$clean_t" clean_ll="$clean_l"
    case "$clean_tl" in *[A-Z]*) clean_tl=$(printf '%s' "$clean_tl" | tr 'A-Z' 'a-z') ;; esac
    case "$clean_ll" in *[A-Z]*) clean_ll=$(printf '%s' "$clean_ll" | tr 'A-Z' 'a-z') ;; esac
    local old_ifs="$IFS"
    IFS=';'
    for item in $cur_raw; do
        [ -z "$item" ] && continue
        local it_t="${item%%^*}" _ir="${item#*^}" it_l=""
        [ "$_ir" != "$item" ] && it_l="${_ir%%^*}"
        case "$it_t" in *[A-Z]*) it_t=$(printf '%s' "$it_t" | tr 'A-Z' 'a-z') ;; esac
        case "$it_l" in *[A-Z]*) it_l=$(printf '%s' "$it_l" | tr 'A-Z' 'a-z') ;; esac
        if [ "$it_t" = "$clean_tl" ] || [ "$it_l" = "$clean_ll" ]; then
            continue
        fi
        out_list="${out_list};${item}"
        count=$((count + 1))
        [ "$count" -ge 8 ] && break
    done
    IFS="$old_ifs"
    set_config_value "RECENT_DESTINATIONS" "$out_list"
}

clear_recent_destinations() {
    local target_prov
    target_prov=$(printf '%s' "${1:-}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    if [ -z "$target_prov" ]; then
        remove_config_value "RECENT_DESTINATIONS"
        return 0
    fi
    local cur_raw kept="" item _ir _ep
    cur_raw=$(get_config_value "RECENT_DESTINATIONS" "")
    if [ -z "$cur_raw" ]; then
        remove_config_value "RECENT_DESTINATIONS"
        return 0
    fi
    local old_ifs="$IFS"
    IFS=';'
    for item in $cur_raw; do
        [ -z "$item" ] && continue
        _ep=""
        case "$item" in
            *^*^*)
                _ir="${item#*^}"
                _ir="${_ir#*^}"
                _ep="${_ir%%^*}"
                ;;
        esac
        _ep=$(printf '%s' "$_ep" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
        if [ -z "$_ep" ] || [ "$_ep" = "$target_prov" ]; then
            continue
        fi
        if [ -z "$kept" ]; then
            kept="$item"
        else
            kept="${kept};${item}"
        fi
    done
    IFS="$old_ifs"
    if [ -z "$kept" ]; then
        remove_config_value "RECENT_DESTINATIONS"
    else
        set_config_value "RECENT_DESTINATIONS" "$kept"
    fi
}

format_target_display() {
    local raw_t="$1"
    local clean_t="${raw_t%/}"
    local base_t="${clean_t##*/}"
    base_t="${base_t%.conf}"
    if ! echo "$base_t" | grep -qE '^[a-zA-Z]{2}_[a-zA-Z0-9_-]+_[a-zA-Z0-9]{3}$' && echo "$clean_t" | grep -q '/'; then
        local parent_t="${clean_t%/*}"
        parent_t="${parent_t##*/}"
        if echo "$parent_t" | grep -qE '^[a-zA-Z]{2}_[a-zA-Z0-9_-]+_[a-zA-Z0-9]{3}$'; then
            base_t="$parent_t"
        fi
    fi
    if echo "$raw_t" | grep -qE '^[^:]+:[a-zA-Z]{2}$'; then
        local t_city="${raw_t%%:*}"
        local t_cc="${raw_t#*:}"
        case "$t_cc" in *[a-z]*) t_cc=$(printf '%s' "$t_cc" | tr 'a-z' 'A-Z') ;; esac
        local nice_c=$(echo "$t_city" | tr '_-' '  ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2))}1')
        echo "${nice_c} (${t_cc})"
    elif echo "$base_t" | grep -qE '^[a-zA-Z]{2}_[a-zA-Z0-9_-]+_[a-zA-Z0-9]{3}$'; then
        local f_cc="${base_t%%_*}"
        local f_ap="${base_t##*_}"
        case "$f_cc" in *[a-z]*) f_cc=$(printf '%s' "$f_cc" | tr 'a-z' 'A-Z') ;; esac
        case "$f_ap" in *[a-z]*) f_ap=$(printf '%s' "$f_ap" | tr 'a-z' 'A-Z') ;; esac
        local f_city=$(echo "$base_t" | sed -E 's/^[a-zA-Z]{2}_//; s/_[a-zA-Z0-9]{3}$//' | tr '_-' '  ' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2))}1')
        echo "${f_city} (${f_cc} • ${f_ap})"
    else
        echo "$raw_t"
    fi
}

save_active_session() {
    local host="$1"
    local srv_id="$2"
    local profile="$3"
    local city="$4"
    local pubkey="$5"
    local ip="$6"
    local target="$7"
    local prov="${8:-${PROVIDER:-nordvpn}}"
    local desc="${9:-$host}"

    [ -z "$target" ] && target="$TARGET"
    [ -z "$target" ] && target="$srv_id"
    [ -z "$target" ] && target="$host"

    # Preserve city:CC format when active_city or pool domain supplies a 2-letter country code
    local _lt_save="$target"
    local _ct_base="" _ct_cc=""
    case "$city" in
        *:*:*|""|*" "*) ;;
        ?*:[A-Za-z][A-Za-z])
            _ct_base="${city%:*}"
            _ct_cc="${city#*:}"
            case "$_ct_cc" in *[a-z]*) _ct_cc=$(printf '%s' "$_ct_cc" | tr 'a-z' 'A-Z') ;; esac
            ;;
    esac
    if [ -z "$_ct_cc" ]; then
        local _hd_cand="" _hd_rest=""
        for _hd_cand in "$host" "$srv_id"; do
            case "$_hd_cand" in
                *.[a-zA-Z][a-zA-Z].wg.nordhold.net)
                    _ct_base="${_hd_cand%%.*}"
                    _hd_rest="${_hd_cand#*.}"
                    _ct_cc="${_hd_rest%%.*}"
                    case "$_ct_cc" in *[a-z]*) _ct_cc=$(printf '%s' "$_ct_cc" | tr 'a-z' 'A-Z') ;; esac
                    break
                    ;;
            esac
        done
    fi
    case "$_lt_save" in
        *:*|*.conf|*/*|"")
            case "$_lt_save" in
                *:*:*) ;;
                ?*:[A-Za-z][A-Za-z])
                    local _t_base="${_lt_save%:*}" _t_cc="${_lt_save#*:}"
                    case "$_t_cc" in *[a-z]*) _t_cc=$(printf '%s' "$_t_cc" | tr 'a-z' 'A-Z') ;; esac
                    _lt_save="${_t_base}:${_t_cc}"
                    ;;
            esac
            ;;
        *)
            if [ -n "$_ct_base" ] && [ -n "$_ct_cc" ] && ! _is_server_id_token "$_lt_save" && ! is_valid_ipv4 "$_lt_save" && ! is_valid_ipv6 "$_lt_save"; then
                _lt_save="${_ct_base}:${_ct_cc}"
            fi
            ;;
    esac

    local loc_disp=$(format_target_display "${city:-${desc:-$_lt_save}}")

    mkdir -p /tmp
    local tmp_sess="${SESSION_FILE}.tmp.$$"
    cat << EOF > "$tmp_sess"
ACTIVE_HOSTNAME="${host}"
ACTIVE_SERVER_ID="${srv_id}"
ACTIVE_PROFILE="${profile}"
ACTIVE_CITY="${city}"
ACTIVE_LOCATION="${loc_disp}"
ACTIVE_PUBKEY="${pubkey}"
ACTIVE_IP="${ip}"
ACTIVE_EXTERNAL_IP="${ip}"
ACTIVE_PROVIDER="${prov}"
ACTIVE_DESC="${desc}"
CONNECTED_AT="$(date +%s)"
LAST_HOSTNAME="${host}"
LAST_SERVER_ID="${srv_id}"
LAST_PROFILE="${profile}"
LAST_CITY="${city}"
LAST_PUBKEY="${pubkey}"
LAST_IP="${ip}"
LAST_PROVIDER="${prov}"
LAST_TARGET="${_lt_save}"
EOF
    mv -f "$tmp_sess" "$SESSION_FILE" 2>/dev/null
    # Persist session state to flash storage once upon successful connection establishment
    persist_active_session
    [ -n "$_lt_save" ] && set_config_value "LAST_TARGET_${prov}" "$_lt_save"
    record_recent_destination "${_lt_save:-$city}" "${city:-$_lt_save}" "$prov" "$host"
}

get_active_session_var() {
    local var="$1"
    local default="$2"
    local val="" _line=""
    local _cr="$_CR"

    # Auto-restore persistent state to RAM tmpfs if not yet initialized in /tmp
    if [ ! -f "$SESSION_FILE" ] && [ -f "$PERSIST_SESSION_FILE" ]; then
        cp "$PERSIST_SESSION_FILE" "$SESSION_FILE" 2>/dev/null
    fi

    local found=0
    if [ -f "$SESSION_FILE" ]; then
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                "${var}="*)
                    val="${_line#*=}"
                    val="${val%"$_cr"}"
                    val="${val#\"}"
                    val="${val%\"}"
                    found=1
                    ;;
            esac
        done < "$SESSION_FILE"
    fi
    if [ $found -eq 0 ] && [ -f "$PERSIST_SESSION_FILE" ]; then
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                "${var}="*)
                    val="${_line#*=}"
                    val="${val%"$_cr"}"
                    val="${val#\"}"
                    val="${val%\"}"
                    ;;
            esac
        done < "$PERSIST_SESSION_FILE"
    fi
    echo "${val:-$default}"
}

set_active_session_var() {
    local var="$1"
    local val="$2"
    mkdir -p /tmp
    local tmp_s="${SESSION_FILE}.tmp.$$"
    local _line="" found=0
    if [ -f "$SESSION_FILE" ]; then
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                "${var}="*)
                    printf '%s="%s"\n' "$var" "$val"
                    found=1
                    ;;
                *)
                    printf '%s\n' "$_line"
                    ;;
            esac
        done < "$SESSION_FILE" > "$tmp_s"
    fi
    if [ $found -eq 0 ]; then
        printf '%s="%s"\n' "$var" "$val" >> "$tmp_s"
    fi
    mv -f "$tmp_s" "$SESSION_FILE" 2>/dev/null
    # Smart Flash Guard: Active runtime session state remains strictly in RAM (/tmp)
    # to eliminate unnecessary flash wear cycles. Explicit persistence is handled by persist_active_session.
}

get_active_geo() {
    local force="$1"
    local iface="${INTERFACE:-$(detect_interface)}"
    local curr_ep=$(uci -q get network.${iface}.endpoint_host)

    local cached_ep=$(get_active_session_var "ACTIVE_IP")
    local cached_ext_ip=$(get_active_session_var "ACTIVE_EXTERNAL_IP")
    local cached_loc=$(get_active_session_var "ACTIVE_LOCATION")

    if ! is_tunnel_active "$iface" || [ "$cached_loc" = "Disconnected" ]; then
        if ! is_tunnel_active "$iface"; then
            if [ "$(get_killswitch_status)" = "1" ]; then
                ACT_EXT_IP="${cached_ext_ip:-Sealed (Kill Switch)}"
                ACT_LOCATION="Disconnected"
                return 1
            fi
            if [ "$force" = "1" ] || [ -z "$cached_ext_ip" ]; then
                cached_ext_ip=$(get_public_ip)
                set_active_session_var "ACTIVE_EXTERNAL_IP" "${cached_ext_ip:-Unavailable}"
            fi
            ACT_EXT_IP="${cached_ext_ip:-Unavailable}"
            ACT_LOCATION="Disconnected"
            return 1
        fi
    fi

    if [ "$force" != "1" ] && [ -n "$cached_ext_ip" ] && [ -n "$cached_loc" ] && [ "$cached_loc" != "Disconnected" ]; then
        if is_ovpn_active 2>/dev/null; then
            local _ovpn_ip _ovpn_dom
            _ovpn_ip=$(get_active_session_var "ACTIVE_OVPN_IP")
            _ovpn_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
            if [ -n "$_ovpn_ip" ] || [ -n "$_ovpn_dom" ] || [ -n "$cached_ext_ip" ]; then
                ACT_EXT_IP="$cached_ext_ip"
                ACT_LOCATION="$cached_loc"
                return 0
            fi
        elif [ "$curr_ep" = "$cached_ep" ]; then
            ACT_EXT_IP="$cached_ext_ip"
            ACT_LOCATION="$cached_loc"
            return 0
        fi
    fi

    local active_city=$(get_active_session_var "ACTIVE_CITY")
    [ -z "$active_city" ] && active_city=$(get_active_session_var "LAST_CITY")

    local ext_ip=""
    local city=""
    local region=""
    local country=""

    # Fast path: when connected to a canonical city:CC target, location label is already authoritative;
    # fetch lightweight plain-text exit IP first (~0.25s) before falling back to full JSON geo APIs.
    if [ -n "$active_city" ] && echo "$active_city" | grep -qE '^[^:]+:[a-zA-Z]{2}$'; then
        ext_ip=$(get_public_ip)
    fi

    # 1. Primary: Query ipwho.is over HTTPS when city discovery or fallback IP is needed
    local geo_json=""
    if [ -z "$ext_ip" ]; then
        geo_json=$(http_get "https://ipwho.is/" 2)
    fi

    if [ -n "$geo_json" ] && echo "$geo_json" | grep -q '"success":true'; then
        if command -v jsonfilter >/dev/null 2>&1; then
            city=$(echo "$geo_json" | jsonfilter -e "@.city" 2>/dev/null)
            region=$(echo "$geo_json" | jsonfilter -e "@.region_code" 2>/dev/null)
            [ -z "$region" ] && region=$(echo "$geo_json" | jsonfilter -e "@.region" 2>/dev/null)
            country=$(echo "$geo_json" | jsonfilter -e "@.country_code" 2>/dev/null)
            ext_ip=$(echo "$geo_json" | jsonfilter -e "@.ip" 2>/dev/null)
        else
            city=$(echo "$geo_json" | tr ',' '\n' | grep '"city"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            region=$(echo "$geo_json" | tr ',' '\n' | grep '"region_code"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            [ -z "$region" ] && region=$(echo "$geo_json" | tr ',' '\n' | grep '"region"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            country=$(echo "$geo_json" | tr ',' '\n' | grep '"country_code"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            ext_ip=$(echo "$geo_json" | tr ',' '\n' | grep '"ip"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
        fi
    fi

    #2. Secondary fallback: Query ipinfo.io if available
    if [ -z "$ext_ip" ] && [ -z "$city" ]; then
        geo_json=$(http_get "https://ipinfo.io/json" 2)
        if [ -n "$geo_json" ] && ! echo "$geo_json" | grep -q 'Rate limit'; then
            if command -v jsonfilter >/dev/null 2>&1; then
                city=$(echo "$geo_json" | jsonfilter -e "@.city" 2>/dev/null)
                region=$(echo "$geo_json" | jsonfilter -e "@.region" 2>/dev/null)
                country=$(echo "$geo_json" | jsonfilter -e "@.country" 2>/dev/null)
                [ -z "$ext_ip" ] && ext_ip=$(echo "$geo_json" | jsonfilter -e "@.ip" 2>/dev/null)
            else
                city=$(echo "$geo_json" | tr ',' '\n' | grep '"city"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
                region=$(echo "$geo_json" | tr ',' '\n' | grep '"region"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
                country=$(echo "$geo_json" | tr ',' '\n' | grep '"country"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
                [ -z "$ext_ip" ] && ext_ip=$(echo "$geo_json" | tr ',' '\n' | grep '"ip"' | head -n1 | cut -d':' -f2 | tr -d '"{ }')
            fi
        fi
    fi

    [ -z "$ext_ip" ] && ext_ip=$(get_public_ip)

    if [ -n "$ext_ip" ]; then
        local loc_str=""
        if [ -n "$active_city" ] && echo "$active_city" | grep -qE '^[^:]+:[a-zA-Z]{2}$'; then
            loc_str=$(format_target_display "$active_city")
        elif [ -n "$city" ] && [ -n "$country" ]; then
            local c_code_lower=$(echo "$country" | tr 'A-Z' 'a-z')
            if [ "$c_code_lower" = "us" ]; then
                local auth_st=$(get_us_state_code "$city")
                [ -n "$auth_st" ] && region="$auth_st"
            elif [ "$c_code_lower" = "ca" ]; then
                local auth_pr=$(get_ca_province_code "$city")
                [ -n "$auth_pr" ] && region="$auth_pr"
            fi
            if [ -n "$region" ] && [ "$region" != "$city" ] && [ "${#region}" -le 3 ]; then
                loc_str="${city}, ${region} (${country})"
            else
                loc_str="${city} (${country})"
            fi
        elif [ -n "$active_city" ]; then
            loc_str=$(format_target_display "$active_city")
        elif [ -n "$country" ]; then
            loc_str="${country}"
        elif [ -n "$cached_loc" ] && [ "$cached_loc" != "Protected" ]; then
            loc_str="$cached_loc"
        else
            loc_str="Unknown Location"
        fi

        ACT_EXT_IP="$ext_ip"
        ACT_LOCATION="$loc_str"

        set_active_session_var "ACTIVE_EXTERNAL_IP" "$ext_ip"
        set_active_session_var "ACTIVE_LOCATION" "$loc_str"
        if ! is_ovpn_active 2>/dev/null && is_tunnel_active "$iface"; then
            set_active_session_var "ACTIVE_IP" "$curr_ep"
        fi
        return 0
    fi

    ACT_EXT_IP="${cached_ext_ip:-Unavailable}"
    local fmt_act_city=""
    [ -n "$active_city" ] && fmt_act_city=$(format_target_display "$active_city")
    local fallback_loc="${fmt_act_city:-${cached_loc:-Unknown Location}}"
    [ "$fallback_loc" = "Protected" ] && fallback_loc="${fmt_act_city:-Unknown Location}"
    ACT_LOCATION="$fallback_loc"
    return 1
}

get_active_identity() {
    local iface=$(detect_interface)
    local active_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$active_pk" ] && active_pk=$("$(_wg_bin "$iface")" show "${iface}" peers 2>/dev/null | head -n1)
    local active_ep=$(uci -q get network.${iface}.endpoint_host)

    local s_name=$(get_active_session_var "ACTIVE_HOSTNAME")
    local s_id=$(get_active_session_var "ACTIVE_SERVER_ID")
    local s_prof=$(get_active_session_var "ACTIVE_PROFILE")

    # If session is empty, auto-discover by checking wg_config for matching PublicKey and Endpoint
    if [ -z "$s_name" ] && [ -n "$active_pk" ]; then
        for cf in "${CONFIG_DIR}"/*/*/*.conf "${CONFIG_DIR}"/*/*.conf "${CONFIG_DIR}"/*.conf; do
            [ -f "$cf" ] || continue
            local pk_in_cf=$(parse_conf_value "$cf" "PublicKey")
            local ep_in_cf=$(parse_endpoint_host "$(parse_conf_value "$cf" "Endpoint")")
            if [ "$pk_in_cf" = "$active_pk" ]; then
                local b_name=$(basename "$cf" .conf)
                local d_name=$(basename "$(dirname "$cf")")
                [ "$d_name" = "wg_config" ] && d_name="root"
                local d_prov=$(echo "$cf" | sed "s|^${CONFIG_DIR}/||" | cut -d'/' -f1)
                if [ -n "$active_ep" ] && { [ "$ep_in_cf" = "$active_ep" ] || [ "$(resolve_domain_ip "$ep_in_cf")" = "$active_ep" ]; }; then
                    s_prof="${d_name}/${b_name}"
                    s_id="$b_name"
                    s_name="${ep_in_cf:-$b_name}"
                    save_active_session "$s_name" "$s_id" "$s_prof" "$d_name" "$active_pk" "$active_ep" "$s_id" "$d_prov" "$b_name"
                    break
                fi
            fi
        done
    fi

    echo "ID=${s_id}"
    echo "HOSTNAME=${s_name}"
    echo "PROFILE=${s_prof}"
    echo "PUBKEY=${active_pk}"
    echo "ENDPOINT=${active_ep}"
}

resolve_active_identity() {
    ACT_ID=$(get_active_session_var "ACTIVE_SERVER_ID")
    ACT_HOST=$(get_active_session_var "ACTIVE_HOSTNAME")
    ACT_PROF=$(get_active_session_var "ACTIVE_PROFILE")
    ACT_PROV=$(get_active_session_var "ACTIVE_PROVIDER" "${PROVIDER:-nordvpn}")
    ACT_DESC=$(get_active_session_var "ACTIVE_DESC")

    if [ -z "$ACT_ID" ] && [ -z "$ACT_PROF" ]; then
        local id_block _il
        id_block=$(get_active_identity)
        while IFS= read -r _il || [ -n "$_il" ]; do
            case "$_il" in
                ID=*)       ACT_ID="${_il#*=}" ;;
                HOSTNAME=*) ACT_HOST="${_il#*=}" ;;
                PROFILE=*)  ACT_PROF="${_il#*=}" ;;
            esac
        done <<EOF
$id_block
EOF
        ACT_PROV=$(get_active_session_var "ACTIVE_PROVIDER" "${PROVIDER:-nordvpn}")
        ACT_DESC=$(get_active_session_var "ACTIVE_DESC")
    fi
}

apply_awg_runtime_params() {
    local iface="${1:-$(detect_interface 2>/dev/null)}"
    [ -z "$iface" ] && return 0
    command -v awg >/dev/null 2>&1 || return 0

    local act_prof=""
    if [ $# -ge 2 ]; then
        act_prof="$2"
    else
        act_prof=$(get_active_session_var "ACTIVE_PROFILE")
    fi

    # 1. Check active .conf (when ACTIVE_PROFILE / target profile is set) for Jc..H4 directives first
    if [ -n "$act_prof" ]; then
        local p_file="" _ap_base
        _ap_base=$(basename "$act_prof" .conf)
        for _cand in \
            "$act_prof" \
            "${CONFIG_DIR}/${act_prof}.conf" \
            "${CONFIG_DIR}/${act_prof}" \
            "${CONFIG_DIR}/custom/outbound_vpn/${_ap_base}.conf" \
            "${CONFIG_DIR}/custom/${_ap_base}.conf"; do
            if [ -n "$_cand" ] && [ -f "$_cand" ]; then
                p_file="$_cand"
                break
            fi
        done
        if [ -z "$p_file" ] && [ -d "$CONFIG_DIR" ]; then
            p_file=$(find "$CONFIG_DIR" -maxdepth 3 -type f ! -path "*/inbound_server/*" ! -path "*/standby/*" -iname "${_ap_base}.conf" 2>/dev/null | head -n 1)
        fi
        if [ -n "$p_file" ] && [ -f "$p_file" ]; then
            local p_jc p_jmin p_jmax p_s1 p_s2 p_h1 p_h2 p_h3 p_h4
            p_jc=$(parse_conf_value "$p_file" "Jc" | tr -dc '0-9')
            p_jmin=$(parse_conf_value "$p_file" "Jmin" | tr -dc '0-9')
            p_jmax=$(parse_conf_value "$p_file" "Jmax" | tr -dc '0-9')
            p_s1=$(parse_conf_value "$p_file" "S1" | tr -dc '0-9')
            p_s2=$(parse_conf_value "$p_file" "S2" | tr -dc '0-9')
            p_h1=$(parse_conf_value "$p_file" "H1" | tr -dc '0-9-')
            p_h2=$(parse_conf_value "$p_file" "H2" | tr -dc '0-9-')
            p_h3=$(parse_conf_value "$p_file" "H3" | tr -dc '0-9-')
            p_h4=$(parse_conf_value "$p_file" "H4" | tr -dc '0-9-')
            if [ -n "${p_jc}${p_jmin}${p_jmax}${p_s1}${p_s2}${p_h1}${p_h2}${p_h3}${p_h4}" ]; then
                if ip link show "$iface" >/dev/null 2>&1; then
                    awg set "$iface" jc "${p_jc:-0}" jmin "${p_jmin:-0}" jmax "${p_jmax:-0}" s1 "${p_s1:-0}" s2 "${p_s2:-0}" h1 "${p_h1:-1}" h2 "${p_h2:-2}" h3 "${p_h3:-3}" h4 "${p_h4:-4}" 2>/dev/null || \
                    awg set "$iface" jc "${p_jc:-0}" jmin "${p_jmin:-0}" jmax "${p_jmax:-0}" 2>/dev/null || true
                fi
                return 0
            fi
        fi
    fi

    local preset
    preset=$(get_config_value "AWG_PRESET" "off")
    if [ -z "$preset" ] || [ "$preset" = "off" ] || [ "$preset" = "none" ] || [ "$preset" = "0" ]; then
        if ip link show "$iface" >/dev/null 2>&1; then
            awg set "$iface" jc 0 jmin 0 jmax 0 s1 0 s2 0 h1 1 h2 2 h3 3 h4 4 2>/dev/null || \
            awg set "$iface" jc 0 jmin 0 jmax 0 2>/dev/null || true
        fi
        return 0
    fi

    local jc_v=0 jmin_v=0 jmax_v=0 s1_v=0 s2_v=0 h1_v=1 h2_v=2 h3_v=3 h4_v=4
    case "$preset" in
        mobile_light|light)
            jc_v=3; jmin_v=40; jmax_v=70; s1_v=0; s2_v=0; h1_v=1; h2_v=2; h3_v=3; h4_v=4 ;;
        dpi_balanced|balanced|moderate)
            jc_v=5; jmin_v=50; jmax_v=500; s1_v=0; s2_v=0; h1_v=1; h2_v=2; h3_v=3; h4_v=4 ;;
        stealth_max|max|stealth|high|443_assist)
            jc_v=8; jmin_v=64; jmax_v=1000; s1_v=44; s2_v=92; h1_v=19482711; h2_v=29482722; h3_v=39482733; h4_v=49482744
            if is_provider_automated; then
                s1_v=0; s2_v=0; h1_v=1; h2_v=2; h3_v=3; h4_v=4
            fi
            ;;
        custom)
            local custom_csv _crest
            custom_csv=$(get_config_value "AWG_CUSTOM_PARAMS" "5,50,1000,24,48,102401,204802,307203,409604" | tr -d ' ')
            IFS=',' read -r jc_v jmin_v jmax_v s1_v s2_v h1_v h2_v h3_v h4_v _crest <<EOF
$custom_csv
EOF
            jc_v="${jc_v:-5}"; jmin_v="${jmin_v:-50}"; jmax_v="${jmax_v:-1000}"
            s1_v="${s1_v:-24}"; s2_v="${s2_v:-48}"
            h1_v="${h1_v:-102401}"; h2_v="${h2_v:-204802}"; h3_v="${h3_v:-307203}"; h4_v="${h4_v:-409604}" ;;
        *)
            return 0 ;;
    esac

    if ip link show "$iface" >/dev/null 2>&1; then
        awg set "$iface" jc "$jc_v" jmin "$jmin_v" jmax "$jmax_v" s1 "$s1_v" s2 "$s2_v" h1 "$h1_v" h2 "$h2_v" h3 "$h3_v" h4 "$h4_v" 2>/dev/null || \
        awg set "$iface" jc "$jc_v" jmin "$jmin_v" jmax "$jmax_v" 2>/dev/null || true
    fi
}

_wait_iface_up() {
    local _w_if="$1" _w_max="${2:-5}" _w_need_v6="${3:-0}" _w_i=0 _w_up=0
    [ -z "$_w_if" ] && return 1
    while [ "$_w_i" -lt "$_w_max" ]; do
        if ip link show dev "$_w_if" 2>/dev/null | grep -q 'UP'; then
            _w_up=1
            if [ "$_w_need_v6" = "1" ]; then
                ip -6 addr show dev "$_w_if" 2>/dev/null | grep -q 'inet6 ' && return 0
            else
                return 0
            fi
        fi
        sleep 1
        _w_i=$((_w_i + 1))
    done
    [ "$_w_up" -eq 1 ] && return 0
    return 1
}

bounce_wireguard() {
    local iface="${1:-$(detect_interface)}"
    local _bw_v6=0
    if [ "$(uci -q get "network.${iface}.ipv6" 2>/dev/null)" = "1" ]; then
        _bw_v6=1
    else
        case "$(uci -q get "network.${iface}.addresses" 2>/dev/null)" in
            *:*) _bw_v6=1 ;;
        esac
    fi
    ifdown "$iface" 2>/dev/null
    sleep 1
    ifup "$iface" 2>/dev/null
    _wait_iface_up "$iface" 8 "$_bw_v6"
    apply_awg_runtime_params "$iface" 2>/dev/null || true
}

_abort_endpoint_apply() {
    local own_lock="$1" log_code="$2" log_msg="$3" trace_msg="$4" err_msg="$5"
    uci revert network 2>/dev/null || true
    end_wgopilot_tx
    if [ "$own_lock" = "1" ]; then
        local _rel_lpid=""
        [ -f "${LOCKFILE}.d/pid" ] && read -r _rel_lpid < "${LOCKFILE}.d/pid" 2>/dev/null
        _wgp_self_pid
        [ "$_rel_lpid" = "$_WGP_SELF_PID" ] && release_wgopilot_lock
    fi
    if type syslog_wgopilot >/dev/null 2>&1; then
        syslog_wgopilot "err" "$log_code" "$log_msg"
    else
        logger -t wgopilot -p user.err "$log_msg" 2>/dev/null
    fi
    debug_trace "$trace_msg"
    printf '%s\n' "$err_msg" >&2
    return 1
}

_wgp_has_msleep() {
    command -v usleep >/dev/null 2>&1 && return 0
    command -v ucode >/dev/null 2>&1 && ucode -e 'sleep(1)' >/dev/null 2>&1 && return 0
    return 1
}

_wgp_msleep() {
    local _ms="${1:-200}"
    case "$_ms" in
        ''|*[!0-9]*) _ms=200 ;;
    esac
    while [ "${_ms#0}" != "$_ms" ] && [ "$_ms" != "0" ]; do
        _ms="${_ms#0}"
    done
    [ "$_ms" -le 0 ] && return 0
    [ "$_ms" -gt 60000 ] && _ms=60000
    if command -v usleep >/dev/null 2>&1; then
        usleep "$((_ms * 1000))" 2>/dev/null && return 0
    fi
    if command -v ucode >/dev/null 2>&1; then
        ucode -e "sleep(${_ms})" >/dev/null 2>&1 && return 0
    fi
    sleep 1
}

apply_endpoint_config() {
    local target_host="$1"
    local target_port="${2:-51820}"
    local target_pubkey="$3"
    local target_desc="${4:-$target_host}"
    local privkey="$5"
    local addr="$6"
    local conf_dns="$7"
    local conf_mtu="$8"
    local profile="${9}"
    local srv_id="${10}"
    local city="${11}"
    local srv_prov="${12:-${PROVIDER:-nordvpn}}"
    local conf_psk="${13}"
    local conf_ka="${14}"
    local conf_aips="${15}"

    load_config
    _cancel_pause_timer
    if [ -f "/tmp/wgopilot_captive.pid" ] || [ -f "/tmp/wgopilot_captive.state" ]; then
        local cap_pid=""
        read -r cap_pid < /tmp/wgopilot_captive.pid 2>/dev/null
        [ -n "$cap_pid" ] && _kill_pid_tree "$cap_pid"
        rm -f /tmp/wgopilot_captive.pid /tmp/wgopilot_captive.state 2>/dev/null
    fi
    ensure_clock_synced_for_handshake >/dev/null 2>&1 || true
    local _own_lock=0
    if ! is_wgopilot_lock_held_by_lineage; then
        if ! is_wgopilot_locked || [ -f "${LOCKFILE}.d/rpcd_prelock" ]; then
            acquire_wgopilot_lock "apply_endpoint_config" && _own_lock=1 || { echo "⚠️ Another WGOPilot operation is currently in progress. Please retry in a moment." >&2; return 1; }
        else
            echo "⚠️ Another WGOPilot operation is currently in progress. Please retry in a moment." >&2
            return 1
        fi
    fi
    begin_wgopilot_tx "apply_endpoint_config"
    local iface=$(detect_interface)
    local _saved_cwdev="${_CACHED_WAN_DEV:-}" _saved_cwgw="${_CACHED_WAN_GW:-}"
    local wan_gw=$(detect_wan_gw)
    local wan_dev=$(detect_wan_dev)
    [ -n "$wan_dev" ] && _CACHED_WAN_DEV="$wan_dev"
    [ -n "$wan_gw" ] && _CACHED_WAN_GW="$wan_gw"
    local resolved_host=""
    if is_valid_ipv4 "$target_host" || is_valid_ipv6 "$target_host"; then
        resolved_host="$target_host"
    else
        resolved_host=$(resolve_domain_ip "$target_host")
    fi

    # Ensure *.wg.nordhold.net pool domains always pair the pool-resolved IP with its matching pool PublicKey
    # Skip redundant API/cache lookup when caller already supplied a resolved IP + valid paired PublicKey
    case "${target_host} ${srv_id}" in
        *.wg.nordhold.net*)
            if is_valid_ipv4 "$resolved_host" && { ! is_valid_ipv4 "$target_host" || ! is_wireguard_key_valid "$target_pubkey"; }; then
                local _pool_matched_pk=""
                if ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                    _pool_matched_pk=$(awk -F'|' -v ip="$resolved_host" 'NR > 1 && $3 == ip && $5 != "" { print $5; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
                fi
                if [ -z "$_pool_matched_pk" ] && [ -f "${PROVIDERS_DIR}/nordvpn.sh" ]; then
                    local _pd_dom=""
                    case "$target_host" in
                        *.wg.nordhold.net) _pd_dom="$target_host" ;;
                        *) case "$srv_id" in *.wg.nordhold.net) _pd_dom="$srv_id" ;; esac ;;
                    esac
                    if [ -n "$_pd_dom" ]; then
                        local _pd_city="${_pd_dom%%.*}" _pd_rest="${_pd_dom#*.}" _pd_cc
                        _pd_cc="${_pd_rest%%.*}"
                        case "$_pd_city" in *[A-Z]*) _pd_city=$(printf '%s' "$_pd_city" | tr 'A-Z' 'a-z') ;; esac
                        case "$_pd_cc" in *[A-Z]*) _pd_cc=$(printf '%s' "$_pd_cc" | tr 'A-Z' 'a-z') ;; esac
                        if [ -n "$_pd_city" ] && [ -n "$_pd_cc" ]; then
                            sh "${PROVIDERS_DIR}/nordvpn.sh" get_city_pool "$_pd_cc" "$_pd_city" "$_pd_cc" >/dev/null 2>&1 || true
                            if ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                                _pool_matched_pk=$(awk -F'|' -v ip="$resolved_host" 'NR > 1 && $3 == ip && $5 != "" { print $5; exit }' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
                            fi
                        fi
                    fi
                fi
                if [ -n "$_pool_matched_pk" ] && is_wireguard_key_valid "$_pool_matched_pk"; then
                    target_pubkey="$_pool_matched_pk"
                fi
            fi
            ;;
    esac

    debug_trace "APPLY_ENDPOINT_START: host=${target_host} resolved=${resolved_host} port=${target_port} desc=${target_desc} prov=${srv_prov} iface=${iface} wan=${wan_dev}/${wan_gw}"
    echo "⏳ Applying configuration to OpenWrt UCI..."

    # Batch-read all network.${iface}.* UCI options in a single fork
    local _u_iface_exists=0 _u_proto="" _u_disabled=""
    local _prev_priv_key="" _prev_addrs="" _prev_dns="" _prev_mtu=""
    local _prev_listen_port="" _prev_fwmark="" _prev_metric="" _prev_nhr=""
    local _prev_ep_host="" _prev_ep_port="" _prev_pub_key=""
    local _u_dump _u_kv _u_k _u_v
    _u_dump=$(uci -q show "network.${iface}" 2>/dev/null | awk -v pfx="network.${iface}." '
        $0 == ("network." substr(pfx, 9, length(pfx) - 9) "=interface") { print "__EXISTS__=1"; next }
        index($0, pfx) == 1 {
            rest = substr($0, length(pfx) + 1)
            eq = index(rest, "=")
            if (eq <= 1) next
            k = substr(rest, 1, eq - 1)
            if (index(k, ".") > 0) next
            raw = substr(rest, eq + 1)
            out = ""; i = 1; n = length(raw); in_q = 0; sep = 0
            while (i <= n) {
                ch = substr(raw, i, 1)
                if (in_q) {
                    if (ch == "\x27") {
                        if (substr(raw, i, 4) == "\x27\\\x27\x27") { out = out "\x27"; i += 4; continue }
                        in_q = 0
                    } else {
                        out = out ch
                    }
                } else {
                    if (ch == "\x27") {
                        if (sep && out != "") out = out " "
                        in_q = 1; sep = 0
                    } else if (ch == " " || ch == "\t") {
                        sep = 1
                    } else {
                        if (sep && out != "") out = out " "
                        out = out ch; sep = 0
                    }
                }
                i++
            }
            if (k == "proto" || k == "disabled" || k == "private_key" || k == "addresses" || k == "dns" || k == "mtu" || k == "listen_port" || k == "fwmark" || k == "metric" || k == "nohostroute" || k == "endpoint_host" || k == "endpoint_port" || k == "public_key") {
                print k "=" out
            }
        }
    ')
    while IFS= read -r _u_kv || [ -n "$_u_kv" ]; do
        [ -z "$_u_kv" ] && continue
        _u_k="${_u_kv%%=*}"
        _u_v="${_u_kv#*=}"
        case "$_u_k" in
            __EXISTS__)    _u_iface_exists=1 ;;
            proto)         _u_proto="$_u_v" ;;
            disabled)      _u_disabled="$_u_v" ;;
            private_key)   _prev_priv_key="$_u_v" ;;
            addresses)     _prev_addrs="$_u_v" ;;
            dns)           _prev_dns="$_u_v" ;;
            mtu)           _prev_mtu="$_u_v" ;;
            listen_port)   _prev_listen_port="$_u_v" ;;
            fwmark)        _prev_fwmark="$_u_v" ;;
            metric)        _prev_metric="$_u_v" ;;
            nohostroute)   _prev_nhr="$_u_v" ;;
            endpoint_host) _prev_ep_host="$_u_v" ;;
            endpoint_port) _prev_ep_port="$_u_v" ;;
            public_key)    _prev_pub_key="$_u_v" ;;
        esac
    done <<EOF
$_u_dump
EOF
    unset -v _u_dump _u_kv _u_k _u_v

    local _was_intentionally_down=0
    if [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" = "1" ] || [ "$_u_disabled" = "1" ] || [ "$(get_active_session_var "ACTIVE_LOCATION")" = "Disconnected" ]; then
        _was_intentionally_down=1
    fi

    # Self-heal missing UCI network interface if deleted in LuCI (H-03); preserve amneziawg proto
    [ "$_u_iface_exists" -eq 1 ] || uci set "network.${iface}=interface"
    [ "$_u_proto" != "amneziawg" ] && uci set "network.${iface}.proto=wireguard"

    local _prev_route_aips=$(get_uci_wg_peer_opt "$iface" "route_allowed_ips")
    local _prev_psk=$(get_uci_wg_peer_opt "$iface" "preshared_key")

    if [ -n "$privkey" ] && is_wireguard_private_key_valid "$privkey"; then
        uci_set_secret_opt "network.${iface}.private_key" "$privkey"
    elif type vault_has_secret >/dev/null 2>&1 && vault_has_secret "$srv_prov"; then
        local v_key=$(vault_get_secret "$srv_prov")
        is_wireguard_private_key_valid "$v_key" && uci_set_secret_opt "network.${iface}.private_key" "$v_key"
        unset -v v_key
    fi

    # Dynamic Key Registration: providers needing per-server registration register our WireGuard
    # public key with the target server API to receive the server public_key and peer_ip.
    if [ "$(provider_cap "$srv_prov" needs_key_registration "0")" = "1" ]; then
        local reg_priv=$(uci -q get network.${iface}.private_key)
        if ! is_wireguard_private_key_valid "$reg_priv" && command -v wg >/dev/null 2>&1; then
            reg_priv=$(wg genkey 2>/dev/null)
            if is_wireguard_private_key_valid "$reg_priv"; then
                uci_set_secret_opt "network.${iface}.private_key" "$reg_priv"
                type vault_set_secret >/dev/null 2>&1 && vault_set_secret "$srv_prov" "$reg_priv" >/dev/null 2>&1
            fi
        fi
        local reg_pub=""
        [ -n "$reg_priv" ] && command -v wg >/dev/null 2>&1 && reg_pub=$(echo "$reg_priv" | wg pubkey 2>/dev/null)
        unset -v reg_priv
        local _reg_ok=0
        local reg_script="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}/${srv_prov}.sh"
        if [ -n "$reg_pub" ] && [ -f "$reg_script" ]; then
            pin_endpoint_route "$resolved_host" "$wan_gw" "$wan_dev"
            local reg_out reg_srv_key="" reg_peer_ip="" reg_port="" reg_dns="" _pl
            if reg_out=$(sh "$reg_script" register_server_key "$resolved_host" "$target_host" "$reg_pub" 2>/dev/null); then
                while IFS= read -r _pl || [ -n "$_pl" ]; do
                    case "$_pl" in
                        SERVER_KEY=*)  reg_srv_key="${_pl#*=}" ;;
                        PEER_IP=*)     reg_peer_ip="${_pl#*=}" ;;
                        PORT=*)        reg_port="${_pl#*=}" ;;
                        DNS_SERVERS=*) reg_dns="${_pl#*=}" ;;
                    esac
                done <<EOF
$reg_out
EOF
                if [ -n "$reg_srv_key" ] && is_wireguard_key_valid "$reg_srv_key"; then
                    target_pubkey="$reg_srv_key"
                    _reg_ok=1
                fi
                if [ -n "$reg_peer_ip" ]; then
                    case "$reg_peer_ip" in
                        */*) addr="$reg_peer_ip" ;;
                        *) addr="${reg_peer_ip}/32" ;;
                    esac
                fi
                [ -n "$reg_port" ] && { [ -z "$target_port" ] || [ "$target_port" = "51820" ]; } && target_port="$reg_port"
                [ -n "$reg_dns" ] && [ -z "$conf_dns" ] && conf_dns="$reg_dns"
            fi
        fi
        if [ "$_reg_ok" != "1" ]; then
            unset -v privkey _prev_priv_key conf_psk _prev_psk adv_psk eff_psk
            _abort_endpoint_apply "$_own_lock" "KEY_REG_FAIL" \
                "Dynamic key registration failed for ${srv_prov} (${target_host}); aborting endpoint update" \
                "APPLY_ENDPOINT_ABORT: key_registration_failed prov=${srv_prov} host=${target_host}" \
                "❌ Error: Failed to register public key with ${srv_prov} endpoint (${target_host})."
            _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
            return 1
        fi
    fi

    if [ -z "$target_pubkey" ] || ! is_wireguard_key_valid "$target_pubkey"; then
        unset -v privkey _prev_priv_key conf_psk _prev_psk adv_psk eff_psk
        _abort_endpoint_apply "$_own_lock" "INVALID_PUBKEY" \
            "Refused endpoint update for ${target_host}: invalid peer public key" \
            "APPLY_ENDPOINT_ABORT: invalid_pubkey prov=${srv_prov} host=${target_host}" \
            "❌ Error: Invalid or missing peer public key for ${target_host}."
        _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
        return 1
    fi

    local ipv6_mode=$(get_ipv6_mode)
    local allow_v6=0
    [ "$ipv6_mode" = "tunnel" ] && allow_v6=1

    local eff_addrs=""
    if [ -n "$addr" ]; then
        eff_addrs=$(normalize_cidr_list_for_uci "$addr" "$allow_v6")
        if [ "$allow_v6" = "1" ] && ! echo "$eff_addrs" | grep -q ':' && is_provider_automated "$srv_prov" && [ -z "$profile" ]; then
            local p_v6=$(resolve_tunnel_ipv6_cidr "$srv_prov" "" "1")
            [ -n "$p_v6" ] && eff_addrs="${eff_addrs} ${p_v6}"
        fi
        [ -z "$eff_addrs" ] && eff_addrs=$(normalize_cidr_list "$addr" | awk '{print $1}')
    else
        local prov_def_addr=""
        if is_provider_automated "$srv_prov"; then
            prov_def_addr=$(provider_cap "$srv_prov" get_default_client_ip "")
        fi
        local cur_uci_addrs="${prov_def_addr:-$_prev_addrs}"
        eff_addrs=$(normalize_cidr_list_for_uci "$cur_uci_addrs" "$allow_v6")
        if [ "$allow_v6" = "1" ] && ! echo "$eff_addrs" | grep -q ':'; then
            local p_v6=$(resolve_tunnel_ipv6_cidr "$srv_prov" "$profile")
            [ -n "$p_v6" ] && eff_addrs="${eff_addrs} ${p_v6}"
        fi
    fi
    [ -n "$eff_addrs" ] && uci set network.${iface}.addresses="$eff_addrs"

    local has_tunnel_v6=0
    echo "$eff_addrs" | grep -q ':' && has_tunnel_v6=1

    if [ "$ipv6_mode" = "tunnel" ] && [ $has_tunnel_v6 -eq 1 ]; then
        uci set network.${iface}.ipv6='1'
    else
        uci set network.${iface}.ipv6='0'
    fi
    uci -q delete network.${iface}.disabled

    # Smart DNS: Preserve custom operator DNS if present; otherwise use profile DNS or provider default DNS
    local curr_dns=$(normalize_dns_list "$(get_config_value "DNS" "")")
    [ -z "$curr_dns" ] && curr_dns=$(normalize_dns_list "$_prev_dns")
    local norm_conf_dns=$(normalize_dns_list "$conf_dns")
    local _eff_dns=""
    if [ -n "$curr_dns" ] && ! is_known_provider_dns "$curr_dns"; then
        _eff_dns="$curr_dns"
    elif [ -n "$norm_conf_dns" ]; then
        _eff_dns="$norm_conf_dns"
    else
        _eff_dns=$(normalize_dns_list "$(provider_cap "$srv_prov" get_default_dns "")")
    fi
    if [ "$ipv6_mode" != "tunnel" ] || [ "$has_tunnel_v6" -eq 0 ]; then
        local _v4_dns=$(_filter_ipv4_dns_list "$_eff_dns")
        if [ -n "$_v4_dns" ]; then
            _eff_dns="$_v4_dns"
        elif [ -n "$_eff_dns" ]; then
            local _fb_v4=$(_filter_ipv4_dns_list "$(normalize_dns_list "$(provider_cap "$srv_prov" get_default_dns "")")")
            _eff_dns="${_fb_v4:-${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}}"
        fi
    fi
    if [ -n "$_eff_dns" ]; then
        uci set network.${iface}.dns="$_eff_dns"
        local _raw_cfg_dns=$(normalize_dns_list "$(get_config_value "DNS" "")")
        if [ -n "$_raw_cfg_dns" ] && is_known_provider_dns "$_raw_cfg_dns" && [ "$_raw_cfg_dns" != "$_eff_dns" ]; then
            if is_known_provider_dns "$_eff_dns"; then
                set_config_value "DNS" "$_eff_dns"
            else
                set_config_value "DNS" ""
            fi
        fi
    fi
    local eff_mtu="${conf_mtu:-$MTU}"
    [ -n "$eff_mtu" ] && uci set network.${iface}.mtu="$eff_mtu"

    # Advanced Override: Custom Remote UDP Port (e.g. 51820, 443, 53)
    local adv_ep_port=$(get_config_value "WG_ENDPOINT_PORT" "")
    if [ -n "$adv_ep_port" ] && [ "$adv_ep_port" != "0" ] && [ "$adv_ep_port" != "auto" ]; then
        if echo "$adv_ep_port" | grep -qE '^[0-9]+$' && [ "$adv_ep_port" -ge 1 ] && [ "$adv_ep_port" -le 65535 ]; then
            target_port="$adv_ep_port"
        fi
    fi

    # Advanced Override: Local Listen Port & Firewall Mark (fwmark)
    local adv_listen=$(get_config_value "WG_LISTEN_PORT" "")
    if [ -n "$adv_listen" ] && [ "$adv_listen" != "0" ] && [ "$adv_listen" != "auto" ]; then
        uci set network.${iface}.listen_port="$adv_listen" 2>/dev/null
    else
        uci -q delete network.${iface}.listen_port 2>/dev/null
    fi
    local adv_fwmark=$(get_config_value "WG_FWMARK" "")
    if [ -n "$adv_fwmark" ] && [ "$adv_fwmark" != "none" ] && [ "$adv_fwmark" != "auto" ] && [ "$adv_fwmark" != "0" ]; then
        uci set network.${iface}.fwmark="$adv_fwmark" 2>/dev/null
    else
        uci -q delete network.${iface}.fwmark 2>/dev/null
    fi
    local adv_metric=$(get_config_value "WG_METRIC" "")
    local eff_metric="5"
    if [ -n "$adv_metric" ] && [ "$adv_metric" != "auto" ] && echo "$adv_metric" | grep -qE '^[0-9]+$'; then
        eff_metric="$adv_metric"
    fi
    uci set network.${iface}.metric="$eff_metric" 2>/dev/null
    local adv_nhr=$(get_config_value "WG_NOHOSTROUTE" "0")
    if [ "$adv_nhr" = "1" ]; then
        uci set network.${iface}.nohostroute='1' 2>/dev/null
    else
        uci -q delete network.${iface}.nohostroute 2>/dev/null
    fi

    local _sess_ip=$(get_active_session_var "ACTIVE_IP")
    local _sess_pk=$(get_active_session_var "ACTIVE_PUBKEY")
    [ -n "$_sess_ip" ] && { is_valid_ipv4 "$_sess_ip" || is_valid_ipv6 "$_sess_ip"; } && _prev_ep_host="$_sess_ip"
    _prev_ep_host=$(printf '%s' "$_prev_ep_host" | tr -d ' \t\r[]')
    [ -n "$_sess_pk" ] && is_wireguard_key_valid "$_sess_pk" && _prev_pub_key="$_sess_pk"

    uci set network.${iface}.endpoint_host="$resolved_host"
    uci set network.${iface}.endpoint_port="$target_port"
    [ -n "$target_pubkey" ] && is_wireguard_key_valid "$target_pubkey" && uci set network.${iface}.public_key="$target_pubkey"

    local eff_ka="${conf_ka:-${KEEPALIVE:-25}}"
    eff_ka=$(echo "$eff_ka" | tr -dc '0-9')
    eff_ka=${eff_ka:-25}
    uci set network.${iface}.persistent_keepalive="$eff_ka" 2>/dev/null

    local eff_aips="0.0.0.0/0"
    local adv_aips=$(get_config_value "ALLOWED_IPS_OVERRIDE" "")
    if [ -n "$adv_aips" ] && [ "$adv_aips" != "auto" ]; then
        local custom_aips=$(normalize_cidr_list "$adv_aips")
        [ -n "$custom_aips" ] && eff_aips="$custom_aips"
    elif [ "$ipv6_mode" = "tunnel" ] && [ $has_tunnel_v6 -eq 1 ]; then
        if [ -n "$conf_aips" ]; then
            local norm_aips=$(normalize_cidr_list_for_uci "$conf_aips" 1)
            if [ -n "$norm_aips" ]; then
                echo "$norm_aips" | grep -q ':' || norm_aips="${norm_aips} ::/0"
                eff_aips="$norm_aips"
            else
                eff_aips="0.0.0.0/0 ::/0"
            fi
        else
            eff_aips="0.0.0.0/0 ::/0"
        fi
    else
        if [ -n "$conf_aips" ]; then
            local norm_aips=$(normalize_ipv4_cidr_list "$conf_aips")
            [ -n "$norm_aips" ] && eff_aips="$norm_aips"
        fi
    fi

    local adv_route_aips=$(get_config_value "ROUTE_ALLOWED_IPS" "1")
    [ "$adv_route_aips" != "0" ] && adv_route_aips="1"
    if [ "$adv_route_aips" = "1" ]; then
        eff_aips=$(_expand_wg_default_allowed_ips "$eff_aips")
    fi

    local _peer_sec
    if ! _peer_sec=$(get_uci_wg_peer_section "$iface"); then
        local _peer_type="wireguard_${iface}"
        [ "$_u_proto" = "amneziawg" ] && _peer_type="amneziawg_${iface}"
        _peer_sec=$(uci add network "$_peer_type")
        uci set "network.${_peer_sec}.allowed_ips=$eff_aips"
    fi
    uci set "network.${_peer_sec}.endpoint_host=$resolved_host" 2>/dev/null
    uci set "network.${_peer_sec}.endpoint_port=$target_port" 2>/dev/null
    [ -n "$target_pubkey" ] && is_wireguard_key_valid "$target_pubkey" && uci set "network.${_peer_sec}.public_key=$target_pubkey" 2>/dev/null
    uci set "network.${_peer_sec}.allowed_ips=$eff_aips" 2>/dev/null
    uci set "network.${_peer_sec}.route_allowed_ips=$adv_route_aips" 2>/dev/null
    uci set "network.${_peer_sec}.persistent_keepalive=$eff_ka" 2>/dev/null
    local adv_psk=$(get_wg_preshared_key)
    local eff_psk="$conf_psk"
    if [ -n "$adv_psk" ] && [ "$adv_psk" != "none" ] && [ "$adv_psk" != "auto" ] && [ "$adv_psk" != "0" ]; then
        eff_psk="$adv_psk"
    fi
    if [ -n "$eff_psk" ] && is_wireguard_key_valid "$eff_psk"; then
        uci_set_secret_opt "network.${_peer_sec}.preshared_key" "$eff_psk"
    else
        uci -q delete "network.${_peer_sec}.preshared_key" 2>/dev/null
    fi

    uci_commit_if_changed network

    # Ensure Kill Switch is sealed BEFORE bringing up the interface if configured (skip full reload if already sealed)
    local _ks_already_sealed=0
    [ "$(get_killswitch_status)" = "1" ] && _ks_already_sealed=1
    local _fast_hotswap_guards=0
    if [ "$_ks_already_sealed" = "1" ] && ip link show dev "$iface" 2>/dev/null | grep -q "UP" && \
       [ -f "/tmp/resolv.conf.d/resolv.conf.wgopilot" ]; then
        local _wan_pd_if=$(detect_wan_iface_name)
        [ -n "$_wan_pd_if" ] && [ "$(uci -q get "network.${_wan_pd_if}.peerdns")" = "0" ] && _fast_hotswap_guards=1
    fi
    if [ "$_fast_hotswap_guards" != "1" ]; then
        enforce_no_isp_peerdns 1
    fi
    if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
        if [ "$_ks_already_sealed" != "1" ] || [ -n "$(uci -q changes firewall 2>/dev/null)" ]; then
            set_killswitch_state 1 >/dev/null 2>&1
            _ks_already_sealed=1
        fi
    fi
    if [ "$_fast_hotswap_guards" = "1" ] && command -v nft >/dev/null 2>&1; then
        nft list chain inet fw4 output 2>/dev/null | grep -q "wgopilot_dns_wan_guard" || apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        nft list chain inet fw4 forward 2>/dev/null | grep -q "wgopilot_ks_conntrack_reject" || apply_ks_conntrack_guard >/dev/null 2>&1
    else
        apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
    fi

    stop_ovpn_before_wg_up
    local _was_ovpn_active="$_WAS_OVPN_ACTIVE"
    local _prev_ovpn_prof="$_PREV_OVPN_PROF"

    local count=0
    local connected=0
    local _can_hotswap=0
    local _cur_priv_key="" _cur_addrs="" _hs_wgb=""
    _cur_priv_key=$(uci -q get "network.${iface}.private_key")
    _cur_addrs=$(uci -q get "network.${iface}.addresses")
    _hs_wgb=$(_wg_bin "$iface")
    if [ "$_was_ovpn_active" != "1" ] && ip link show dev "$iface" 2>/dev/null | grep -q "UP" && \
       [ -n "$_cur_priv_key" ] && [ -n "$_cur_addrs" ] && \
       command -v "$_hs_wgb" >/dev/null 2>&1 && \
       [ "$_prev_mtu" = "$(uci -q get network.${iface}.mtu)" ] && \
       [ "$_prev_listen_port" = "$(uci -q get network.${iface}.listen_port)" ] && \
       [ "$_prev_fwmark" = "$(uci -q get network.${iface}.fwmark)" ] && \
       [ "$_prev_metric" = "$(uci -q get network.${iface}.metric)" ] && \
       [ "$_prev_nhr" = "$(uci -q get network.${iface}.nohostroute)" ] && \
       [ "${_prev_route_aips:-1}" = "$(uci -q get "network.${_peer_sec}.route_allowed_ips")" ]; then
        _can_hotswap=1
    fi

    if [ "$_can_hotswap" = "1" ]; then
        echo "⚡ Hot-swapping WireGuard peer on '${iface}'..."
        local _hotswap_err=0 _wgb="$_hs_wgb"
        local _need_pk_update=0
        if [ "$_prev_priv_key" != "$_cur_priv_key" ]; then
            _need_pk_update=1
        else
            local _live_pub="" _exp_pub=""
            _live_pub=$("$_wgb" show "$iface" public-key 2>/dev/null)
            _exp_pub=$(printf '%s\n' "$_cur_priv_key" | "$_wgb" pubkey 2>/dev/null)
            if [ -z "$_live_pub" ] || [ -z "$_exp_pub" ] || [ "$_live_pub" != "$_exp_pub" ]; then
                _need_pk_update=1
            fi
        fi
        if [ "$_need_pk_update" -eq 1 ]; then
            local _pk_tmp="/tmp/wg_pk_$$.key"
            rm -f "$_pk_tmp" 2>/dev/null || true
            if (umask 077; set -C; printf '%s\n' "$_cur_priv_key" > "$_pk_tmp"); then
                if ! "$_wgb" set "$iface" private-key "$_pk_tmp" 2>/dev/null; then
                    _hotswap_err=1
                fi
                shred_file "$_pk_tmp"
            else
                rm -f "$_pk_tmp" 2>/dev/null || true
                _hotswap_err=1
            fi
        fi
        unset -v _cur_priv_key

        if [ "$_hotswap_err" -eq 0 ]; then
            local _need_v4_update=0 _live_v4_dump="" _ta="" _tv4="" _target_v4_cnt=0 _live_v4_cnt=0
            if [ "$_prev_addrs" != "$_cur_addrs" ]; then
                _need_v4_update=1
            else
                _live_v4_dump=$(ip -4 addr show dev "$iface" 2>/dev/null)
                for _ta in $_cur_addrs; do
                    case "$_ta" in
                        *:*) continue ;;
                        *)
                            _target_v4_cnt=$((_target_v4_cnt + 1))
                            _tv4="${_ta%%/*}"
                            if [ -z "$_tv4" ] || ! printf '%s\n' "$_live_v4_dump" | awk -v t="$_tv4" '{for(i=1;i<=NF;i++) if($i=="inet" && i<NF){split($(i+1),a,"/"); if(a[1]==t){found=1}}} END{exit (found?0:1)}'; then
                                _need_v4_update=1
                                break
                            fi
                            ;;
                    esac
                done
                if [ "$_need_v4_update" -eq 0 ]; then
                    _live_v4_cnt=$(printf '%s\n' "$_live_v4_dump" | awk '{for(i=1;i<=NF;i++) if($i=="inet") c++} END{print c+0}')
                    [ "$_live_v4_cnt" -ne "$_target_v4_cnt" ] && _need_v4_update=1
                fi
            fi
            if [ "$_need_v4_update" -eq 1 ]; then
                ip -4 addr flush dev "$iface" 2>/dev/null || true
                for _ta in $_cur_addrs; do
                    case "$_ta" in
                        *:*) continue ;;
                        *)
                            if ! ip -4 addr add "$_ta" dev "$iface" 2>/dev/null; then
                                _hotswap_err=1
                                break
                            fi
                            ;;
                    esac
                done
            fi
        fi

        if [ "$_hotswap_err" -eq 0 ]; then
            if [ "$ipv6_mode" = "tunnel" ] && [ "$has_tunnel_v6" -eq 1 ]; then
                local _need_v6_update=0 _live_v6_dump="" _tv6="" _target_v6_cnt=0 _live_v6_cnt=0
                if [ "$_prev_addrs" != "$_cur_addrs" ]; then
                    _need_v6_update=1
                else
                    _live_v6_dump=$(ip -6 addr show dev "$iface" scope global 2>/dev/null)
                    for _ta in $_cur_addrs; do
                        case "$_ta" in
                            *:*)
                                _target_v6_cnt=$((_target_v6_cnt + 1))
                                _tv6="${_ta%%/*}"
                                if [ -z "$_tv6" ] || ! printf '%s\n' "$_live_v6_dump" | awk -v t="$_tv6" '{for(i=1;i<=NF;i++) if($i=="inet6" && i<NF){split($(i+1),a,"/"); if(tolower(a[1])==tolower(t)){found=1}}} END{exit (found?0:1)}'; then
                                    _need_v6_update=1
                                    break
                                fi
                                ;;
                        esac
                    done
                    if [ "$_need_v6_update" -eq 0 ]; then
                        _live_v6_cnt=$(printf '%s\n' "$_live_v6_dump" | awk '{for(i=1;i<=NF;i++) if($i=="inet6") c++} END{print c+0}')
                        [ "$_live_v6_cnt" -ne "$_target_v6_cnt" ] && _need_v6_update=1
                    fi
                fi
                if [ "$_need_v6_update" -eq 1 ]; then
                    ip -6 addr flush dev "$iface" scope global 2>/dev/null || true
                    for _ta in $_cur_addrs; do
                        case "$_ta" in
                            *:*)
                                if ! ip -6 addr add "$_ta" dev "$iface" 2>/dev/null; then
                                    _hotswap_err=1
                                    break
                                fi
                                ;;
                        esac
                    done
                fi
            else
                ip -6 addr flush dev "$iface" scope global 2>/dev/null || true
                ip -6 route del default dev "$iface" 2>/dev/null || true
                if [ "$ipv6_mode" = "block" ] || { [ "$ipv6_mode" = "tunnel" ] && [ "$has_tunnel_v6" -eq 0 ]; }; then
                    _safe_del_v6_unreachable_default 1024
                    if ! _has_ipv6_transition_wan; then
                        ip -6 route replace unreachable default metric 1 2>/dev/null || true
                    else
                        _safe_del_v6_unreachable_default 1
                    fi
                fi
            fi
        fi

        if [ "$_hotswap_err" -eq 0 ]; then
            if [ "$adv_nhr" != "1" ]; then
                pin_endpoint_route "$resolved_host" "$wan_gw" "$wan_dev"
            fi
            if [ -n "$_prev_ep_host" ] && [ "$_prev_ep_host" != "$resolved_host" ] && [ "$_prev_ep_host" != "$wan_gw" ]; then
                case "$_prev_ep_host" in
                    *:*) ip -6 route del "${_prev_ep_host}/128" 2>/dev/null || true ;;
                    *) ip route del "${_prev_ep_host}/32" 2>/dev/null || true ;;
                esac
            fi
            [ -n "$_prev_pub_key" ] && "$_wgb" set "$iface" peer "$_prev_pub_key" remove 2>/dev/null
            local _csv_aips=$(printf '%s' "${eff_aips:-0.0.0.0/0}" | tr ' ' ',')
            local _wg_ep=$(format_endpoint_host_port "$resolved_host" "$target_port")
            if [ -n "$eff_psk" ] && is_wireguard_key_valid "$eff_psk"; then
                local _psk_tmp="/tmp/wg_psk_$$.key"
                (umask 077; printf '%s\n' "$eff_psk" > "$_psk_tmp")
                "$_wgb" set "$iface" peer "$target_pubkey" preshared-key "$_psk_tmp" endpoint "$_wg_ep" persistent-keepalive "${eff_ka:-25}" allowed-ips "$_csv_aips" 2>/dev/null || _hotswap_err=1
                shred_file "$_psk_tmp"
            else
                "$_wgb" set "$iface" peer "$target_pubkey" endpoint "$_wg_ep" persistent-keepalive "${eff_ka:-25}" allowed-ips "$_csv_aips" 2>/dev/null || _hotswap_err=1
            fi
        fi

        if [ "$_hotswap_err" -eq 0 ]; then
            apply_awg_runtime_params "$iface" "$profile" 2>/dev/null || true
            if [ "$adv_route_aips" = "1" ]; then
                case " $eff_aips " in
                    *" 0.0.0.0/1 "*)
                        ip route del default dev "$iface" 2>/dev/null || true
                        ip route replace 0.0.0.0/1 dev "$iface" metric "${eff_metric:-5}" 2>/dev/null || true
                        ip route replace 128.0.0.0/1 dev "$iface" metric "${eff_metric:-5}" 2>/dev/null || true
                        ;;
                    *" 0.0.0.0/0 "*)
                        ip route replace default dev "$iface" metric "${eff_metric:-5}" 2>/dev/null || true
                        ;;
                esac
            fi
            if [ "$ipv6_mode" = "tunnel" ] && [ "$has_tunnel_v6" -eq 1 ]; then
                _safe_del_v6_unreachable_default 1
                _safe_del_v6_unreachable_default 1024
                ip -6 route replace default dev "$iface" metric "${eff_metric:-5}" 2>/dev/null || true
            fi
            ping -c 1 -W 1 -I "$iface" 1.1.1.1 </dev/null >/dev/null 2>&1 &
            local _has_subsec=0 _hs_max=18 _hs_reping=7 _hs_try=0 _hs_age=-1
            _wgp_has_msleep && _has_subsec=1
            if [ "$_has_subsec" -eq 0 ]; then
                _hs_max=4
                _hs_reping=2
            fi
            while [ $_hs_try -lt $_hs_max ]; do
                _hs_try=$((_hs_try + 1))
                if [ $(((_hs_try - 1) % 5)) -eq 0 ]; then
                    refresh_wgopilot_lock
                fi
                if [ $_hs_try -eq $_hs_reping ]; then
                    ping -c 1 -W 1 -I "$iface" 1.1.1.1 </dev/null >/dev/null 2>&1 &
                fi
                _hs_age=$(get_handshake_age "$target_pubkey" "$iface" 2>/dev/null)
                case "$_hs_age" in
                    ''|*[!0-9-]*) _hs_age=-1 ;;
                esac
                if [ "$_hs_age" -ge 0 ] && [ "$_hs_age" -le 30 ]; then
                    connected=1
                    break
                fi
                if [ $_hs_try -lt $_hs_max ]; then
                    if [ "$_has_subsec" -eq 1 ]; then
                        _wgp_msleep 200
                    else
                        sleep 1
                    fi
                fi
            done
            if [ "$_has_subsec" -eq 1 ]; then
                count=$(( (_hs_try * 2 + 9) / 10 ))
            else
                count=$_hs_try
            fi
        fi
    fi
    unset -v _cur_priv_key

    if [ $connected -eq 0 ]; then
        echo "🔄 Bouncing interface '${iface}'..."
        ifdown ${iface} 2>/dev/null
        sleep 1

        echo "🧹 Sweeping stale routes..."
        clean_stale_routes "$iface" "$wan_gw" "$wan_dev"
        if [ "$adv_nhr" != "1" ]; then
            pin_endpoint_route "$resolved_host" "$wan_gw" "$wan_dev"
        fi

        ifup ${iface}
        _wait_iface_up "$iface" 5
        apply_awg_runtime_params "$iface" "$profile" 2>/dev/null || true
        if [ "$ipv6_mode" = "tunnel" ] && [ $has_tunnel_v6 -eq 1 ]; then
            _safe_del_v6_unreachable_default 1
            _safe_del_v6_unreachable_default 1024
            ip -6 route replace default dev "$iface" metric 5 2>/dev/null
        elif [ "$ipv6_mode" = "block" ] || { [ "$ipv6_mode" = "tunnel" ] && [ $has_tunnel_v6 -eq 0 ]; }; then
            ip -6 route del default dev "$iface" 2>/dev/null
            _safe_del_v6_unreachable_default 1024
            if ! _has_ipv6_transition_wan; then
                ip -6 route replace unreachable default metric 1 2>/dev/null
            else
                _safe_del_v6_unreachable_default 1
            fi
        fi

        echo "⏳ Waiting for VPN tunnel connection..."
        local _has_subsec=0 _cb_max=60 _cb_reping=6 _cb_try=0 _cb_age=-1
        _wgp_has_msleep && _has_subsec=1
        if [ "$_has_subsec" -eq 0 ]; then
            _cb_max=15
            _cb_reping=2
        fi
        count=0
        while [ $_cb_try -lt $_cb_max ]; do
            if [ $((_cb_try % _cb_reping)) -eq 0 ]; then
                ping -c 1 -W 1 -I "$iface" 1.1.1.1 </dev/null >/dev/null 2>&1 &
                refresh_wgopilot_lock
            fi
            _cb_try=$((_cb_try + 1))
            _cb_age=$(get_handshake_age "$target_pubkey" "$iface" 2>/dev/null)
            case "$_cb_age" in
                ''|*[!0-9-]*) _cb_age=-1 ;;
            esac
            if [ "$_cb_age" -ge 0 ] && [ "$_cb_age" -lt 120 ]; then
                connected=1
                break
            fi
            if [ $_cb_try -lt $_cb_max ]; then
                if [ "$_has_subsec" -eq 1 ]; then
                    _wgp_msleep 250
                else
                    sleep 1
                fi
            fi
            if [ "$_has_subsec" -eq 1 ]; then
                [ $((_cb_try % 4)) -eq 0 ] && printf "."
            else
                printf "."
            fi
        done
        if [ "$_has_subsec" -eq 1 ]; then
            count=$(( (_cb_try + 3) / 4 ))
        else
            count=$_cb_try
        fi
        echo ""
    fi

    if [ $connected -eq 1 ]; then
        debug_trace "APPLY_ENDPOINT_SUCCESS: desc=${target_desc} ip=${resolved_host}:${target_port} wait_sec=${count}"
        echo "🎉 SUCCESS! VPN tunnel active on $target_desc ($resolved_host)."
        local s_host="$target_host"
        if ! echo "$s_host" | grep -qE '[a-zA-Z]'; then
            if [ -n "$srv_id" ] && echo "$srv_id" | grep -qE '^[a-zA-Z0-9._-]+$' && echo "$srv_id" | grep -q '\.' && echo "$srv_id" | grep -qE '[a-zA-Z]'; then
                s_host="$srv_id"
            elif [ -n "$target_desc" ] && echo "$target_desc" | grep -qE '^[a-zA-Z0-9._-]+$' && echo "$target_desc" | grep -q '\.' && echo "$target_desc" | grep -qE '[a-zA-Z]'; then
                s_host="$target_desc"
            fi
        fi
        [ -z "$s_host" ] && s_host="${target_desc:-$resolved_host}"
        local s_id="${srv_id:-$s_host}"
        save_active_session "$s_host" "$s_id" "$profile" "$city" "$target_pubkey" "$resolved_host" "$TARGET" "$srv_prov" "$target_desc"
        local _has_ep_dom=0
        if echo "$s_host" | grep -qE '[a-zA-Z]' && echo "$s_host" | grep -q '\.'; then
            _has_ep_dom=1
            set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" "$s_host"
        else
            set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" ""
        fi
        set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
        if command -v set_config_values >/dev/null 2>&1; then
            if [ "$_has_ep_dom" -eq 1 ]; then
                set_config_values \
                    "LAST_ENDPOINT_DOMAIN=${s_host}" \
                    "ACTIVE_TUNNEL_PROTO=wg" \
                    "TUNNEL_PROTOCOL=wireguard" \
                    "STEALTH_FALLBACK_ACTIVE=0" \
                    "VPN_INTENTIONALLY_DOWN=0"
            else
                set_config_values \
                    "ACTIVE_TUNNEL_PROTO=wg" \
                    "TUNNEL_PROTOCOL=wireguard" \
                    "STEALTH_FALLBACK_ACTIVE=0" \
                    "VPN_INTENTIONALLY_DOWN=0"
            fi
        else
            [ "$_has_ep_dom" -eq 1 ] && set_config_value "LAST_ENDPOINT_DOMAIN" "$s_host"
            set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
            set_config_value "TUNNEL_PROTOCOL" "wireguard"
            set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
            set_config_value "VPN_INTENTIONALLY_DOWN" "0"
        fi

        # Re-engage strict kill switch if configured and not already sealed
        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
            if [ "$_ks_already_sealed" != "1" ]; then
                set_killswitch_state 1
            fi
        fi
        end_wgopilot_tx
        if [ "$_own_lock" = "1" ]; then
            local _rel_lpid=""
            [ -f "${LOCKFILE}.d/pid" ] && read -r _rel_lpid < "${LOCKFILE}.d/pid" 2>/dev/null
            _wgp_self_pid
            [ "$_rel_lpid" = "$_WGP_SELF_PID" ] && release_wgopilot_lock
        fi
        flush_wan_conntrack >/dev/null 2>&1
        local _geo_exp_ip="$resolved_host" _geo_exp_ts=""
        _geo_exp_ts=$(get_active_session_var "CONNECTED_AT" "")
        (
            (
                trap - EXIT INT TERM HUP
                _geo_cur_ip=$(get_active_session_var "ACTIVE_IP" "")
                _geo_cur_ts=$(get_active_session_var "CONNECTED_AT" "")
                if [ "$_geo_cur_ip" = "$_geo_exp_ip" ] && [ "$_geo_cur_ts" = "$_geo_exp_ts" ]; then
                    get_active_geo 1 >/dev/null 2>&1
                    rm -f /tmp/wgopilot_status.cache 2>/dev/null
                fi
            ) </dev/null >/dev/null 2>&1 &
        )

        local led_h="${HELPERS_DIR}/led_manager.sh"
        [ -f "$led_h" ] && ( "$led_h" --set connected </dev/null >/dev/null 2>&1 & )
        local standby_h="${HELPERS_DIR}/standby_manager.sh"
        [ -f "$standby_h" ] && ( "$standby_h" --refresh "$city" </dev/null >/dev/null 2>&1 & )
        syslog_wgopilot "info" "TUNNEL_UP" "Connected to ${target_desc} (${resolved_host}:${target_port}) on ${iface}"
        run_wgopilot_hook "post-up" "$iface" "$resolved_host" "$target_port" "$target_desc"
        unset -v privkey _prev_priv_key conf_psk _prev_psk adv_psk eff_psk
        _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
        return 0
    else
        # Roll back UCI and live peer to previous known-good session endpoint/pubkey so a failed candidate never strands the tunnel
        local _wg_rolled_back=0
        if [ "$_was_intentionally_down" -eq 1 ] && [ "$_was_ovpn_active" != "1" ]; then
            uci set network.${iface}.disabled='1' 2>/dev/null
            uci commit network 2>/dev/null
            ifdown "$iface" >/dev/null 2>&1 || true
            set_active_session_var "ACTIVE_LOCATION" "Disconnected"
            set_config_value "VPN_INTENTIONALLY_DOWN" "1"
            syslog_wgopilot "warn" "CONNECT_FAIL" "Candidate ${target_desc:-$resolved_host} (${resolved_host}:${target_port}) failed handshake from disconnected state; keeping ${iface} down"
        elif [ -n "$_prev_ep_host" ] && [ -n "$_prev_pub_key" ] && is_wireguard_key_valid "$_prev_pub_key" && \
           { [ "$_prev_ep_host" != "$resolved_host" ] || [ "$_prev_pub_key" != "$target_pubkey" ] || { [ -n "$_prev_priv_key" ] && [ "$_prev_priv_key" != "$(uci -q get network.${iface}.private_key)" ]; }; }; then
            local _need_ifup=0
            if [ -n "$_prev_priv_key" ] && is_wireguard_key_valid "$_prev_priv_key" && [ "$_prev_priv_key" != "$(uci -q get network.${iface}.private_key)" ]; then
                uci_set_secret_opt "network.${iface}.private_key" "$_prev_priv_key"
                _need_ifup=1
            fi
            if [ -n "$_prev_addrs" ] && [ "$_prev_addrs" != "$(uci -q get network.${iface}.addresses)" ]; then
                uci set network.${iface}.addresses="$_prev_addrs" 2>/dev/null
                _need_ifup=1
            fi
            [ -n "$_prev_dns" ] && uci set network.${iface}.dns="$_prev_dns" 2>/dev/null
            [ -n "$_prev_mtu" ] && uci set network.${iface}.mtu="$_prev_mtu" 2>/dev/null
            if [ -n "$_prev_psk" ] && is_wireguard_key_valid "$_prev_psk"; then
                uci_set_secret_opt "network.${_peer_sec}.preshared_key" "$_prev_psk"
            else
                uci -q delete "network.${_peer_sec}.preshared_key" 2>/dev/null
            fi
            uci set network.${iface}.endpoint_host="$_prev_ep_host" 2>/dev/null
            uci set network.${iface}.endpoint_port="${_prev_ep_port:-51820}" 2>/dev/null
            uci set network.${iface}.public_key="$_prev_pub_key" 2>/dev/null
            uci set "network.${_peer_sec}.endpoint_host=$_prev_ep_host" 2>/dev/null
            uci set "network.${_peer_sec}.endpoint_port=${_prev_ep_port:-51820}" 2>/dev/null
            uci set "network.${_peer_sec}.public_key=$_prev_pub_key" 2>/dev/null
            uci commit network 2>/dev/null
            [ "$adv_nhr" != "1" ] && pin_endpoint_route "$_prev_ep_host" "$wan_gw" "$wan_dev" >/dev/null 2>&1
            if [ "$_need_ifup" = "1" ]; then
                ifup "$iface" >/dev/null 2>&1
                _wait_iface_up "$iface" 5
            else
                local _rb_wgb
                _rb_wgb=$(_wg_bin "$iface")
                [ -n "$target_pubkey" ] && [ "$target_pubkey" != "$_prev_pub_key" ] && "$_rb_wgb" set "$iface" peer "$target_pubkey" remove 2>/dev/null
                local _rb_ep_fmt
                _rb_ep_fmt=$(format_endpoint_host_port "$_prev_ep_host" "${_prev_ep_port:-51820}")
                local _rb_aips
                _rb_aips=$(printf '%s' "${eff_aips:-0.0.0.0/0}" | tr -s ' \t' ',' | sed 's/^,//;s/,$//')
                [ -z "$_rb_aips" ] && _rb_aips="0.0.0.0/0"
                if [ -n "$_prev_psk" ] && is_wireguard_key_valid "$_prev_psk"; then
                    local _rb_psk_f="/tmp/wgopilot_rb_psk.$$.tmp"
                    ( umask 077; printf '%s\n' "$_prev_psk" > "$_rb_psk_f" )
                    "$_rb_wgb" set "$iface" peer "$_prev_pub_key" preshared-key "$_rb_psk_f" endpoint "$_rb_ep_fmt" persistent-keepalive "${eff_ka:-25}" allowed-ips "$_rb_aips" 2>/dev/null
                    rm -f "$_rb_psk_f" 2>/dev/null
                else
                    "$_rb_wgb" set "$iface" peer "$_prev_pub_key" preshared-key /dev/null endpoint "$_rb_ep_fmt" persistent-keepalive "${eff_ka:-25}" allowed-ips "$_rb_aips" 2>/dev/null
                fi
            fi
            local _rb_mtu=$(get_effective_mtu "$iface")
            [ -n "$_rb_mtu" ] && ip link set dev "$iface" mtu "$_rb_mtu" 2>/dev/null || true
            _wg_rolled_back=1
            syslog_wgopilot "warn" "ROLLBACK" "Candidate ${target_desc:-$resolved_host} (${resolved_host}:${target_port}) failed handshake; rolled back to ${_prev_ep_host}"
            debug_trace "APPLY_ENDPOINT_ROLLBACK: failed=${resolved_host}:${target_port} restored=${_prev_ep_host}:${_prev_ep_port:-51820}"
            log_autopilot_event "INFO" "${_prev_ep_host}" "Rolled back failed candidate (${target_desc:-$resolved_host}) to previous peer" "/tmp/vpn_autopilot.log"
        fi

        # If previous tunnel was OpenVPN and no WireGuard peer rollback occurred, restore previous OpenVPN tunnel
        if [ "$_was_ovpn_active" = "1" ] && [ "$_wg_rolled_back" = "0" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
            echo "🔄 Restoring previous tunnel for OpenVPN® (${_prev_ovpn_prof:-active profile})..."
            sh "${HELPERS_DIR}/openvpn_engine.sh" --up "$_prev_ovpn_prof" >/dev/null 2>&1 || true
            set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
            syslog_wgopilot "warn" "ROLLBACK" "WireGuard endpoint failed handshake; restored previous OpenVPN profile (${_prev_ovpn_prof})"
            log_autopilot_event "ROLLBACK" "${_prev_ovpn_prof:-ovpn}" "WireGuard failed handshake; restored previous OpenVPN profile" "/tmp/vpn_autopilot.log"
        fi
        end_wgopilot_tx
        if [ "$_own_lock" = "1" ]; then
            local _rel_lpid=""
            [ -f "${LOCKFILE}.d/pid" ] && read -r _rel_lpid < "${LOCKFILE}.d/pid" 2>/dev/null
            _wgp_self_pid
            [ "$_rel_lpid" = "$_WGP_SELF_PID" ] && release_wgopilot_lock
        fi
        echo ""
        local net_diag=$(diagnose_network_health)
        local diag_code=$(echo "$net_diag" | cut -d'|' -f1)
        local diag_desc=$(echo "$net_diag" | cut -d'|' -f2-)
        local curr_pk=$(uci -q get network.${iface}.private_key)
        debug_trace "APPLY_ENDPOINT_FAIL: desc=${target_desc} ip=${resolved_host}:${target_port} net_diag=${diag_code} (${diag_desc})"

        local key_tip="Verify your Private Key in $(nav_hint keys) (Key Manager)."
        if ! is_wireguard_key_valid "$curr_pk"; then
            key_tip="CRITICAL: Your WireGuard Private Key is MISSING or INVALID. Update it in $(nav_hint keys)."
        fi
        unset -v curr_pk privkey _prev_priv_key conf_psk _prev_psk adv_psk eff_psk

        display_error_banner \
            "VPN Tunnel Failed to Handshake with $target_desc" \
            "${diag_desc:-Handshake timed out after 15s on $resolved_host:$target_port}" \
            "$key_tip" \
            "The remote server ($target_desc) may be under maintenance. Try another location or alias." \
            "Upstream ISP or cellular modem may be filtering UDP port $target_port." \
            "Verify WAN gateway and physical link status in $(nav_hint diag)."

        local led_h="${HELPERS_DIR}/led_manager.sh"
        [ -f "$led_h" ] && "$led_h" --set failover >/dev/null 2>&1

        if ! is_physical_wan_online; then
            echo ""
            print_preflight_nominal_banner
            pause "Press Enter to return..."
            _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
            return 1
        fi

        echo ""
        if [ -t 0 ] && confirm_prompt "Dispatch to Maintenance Hangar?" "y"; then
            repair_vpn_wizard
            local _rw_rc=$?
            _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
            return $_rw_rc
        else
            echo "⏩ Active configuration left intact."
            echo "💡 Run 'wgopilot --repair' to auto-fix."
            pause "Press Enter to return..."
        fi
        _CACHED_WAN_DEV="$_saved_cwdev"; _CACHED_WAN_GW="$_saved_cwgw"
        return 1
    fi
}

# Crash-Safe State, Lock, Vault & UCI Reconciler (G-REC-01..G-REC-06)
recover_system_state() {
    local mode="${1:---auto}"
    local healed_items=""
    local had_journal=0

    # 1. Clear stale or expired (>180s) concurrency locks
    local _had_lock=0
    if [ -e "${LOCKFILE}.d" ] || [ -e "$LOCKFILE" ]; then
        _had_lock=1
    fi
    if ! is_wgopilot_locked; then
        if [ "$_had_lock" -eq 1 ] || [ -e "${LOCKFILE}.d" ] || [ -e "$LOCKFILE" ]; then
            rm -rf "${LOCKFILE}.d" "$LOCKFILE" 2>/dev/null
            healed_items="${healed_items:+$healed_items, }stale lock cleared"
        fi
    fi
    if [ -f "${PATH_PF_LOCK:-/tmp/wgopilot_port_forward.lock}" ]; then
        local pf_pid=$(cat "${PATH_PF_LOCK:-/tmp/wgopilot_port_forward.lock}" 2>/dev/null | tr -dc '0-9')
        if [ -z "$pf_pid" ] || ! kill -0 "$pf_pid" 2>/dev/null; then
            rm -f "${PATH_PF_LOCK:-/tmp/wgopilot_port_forward.lock}" 2>/dev/null
            healed_items="${healed_items:+$healed_items, }port-forward lock cleared"
        fi
    fi

    # 2. Detect interrupted write-ahead transaction journal & revert uncommitted UCI staging deltas
    if [ -f "$PATH_TX_JOURNAL" ] && ! is_wgopilot_locked; then
        had_journal=1
        local tx_info=$(cat "$PATH_TX_JOURNAL" 2>/dev/null | tr -d '\r\n')
        end_wgopilot_tx
        uci revert network 2>/dev/null || true
        uci revert firewall 2>/dev/null || true
        uci revert dhcp 2>/dev/null || true
        healed_items="${healed_items:+$healed_items, }interrupted transaction (${tx_info:-tx}) rolled back"
        command -v logger >/dev/null 2>&1 && logger -t wgopilot "Recovered from interrupted transaction (${tx_info})" 2>/dev/null
    elif [ "$mode" = "--boot" ] && ! is_wgopilot_locked && [ -d /tmp/.uci ]; then
        for _uf in /tmp/.uci/network /tmp/.uci/firewall /tmp/.uci/dhcp; do
            if [ -s "$_uf" ]; then
                uci revert "$(basename "$_uf")" 2>/dev/null || true
                healed_items="${healed_items:+$healed_items, }uncommitted UCI $(basename "$_uf") delta reverted"
            fi
        done
    fi

    # 3. Securely shred any orphaned *.tmp.* or interrupted sed temp files on flash
    for _tf in /etc/wgopilot*.tmp.* /etc/wgopilot/.*.tmp.* /etc/wgopilot/.shadow_good/*.tmp.* /etc/wgopilot/vault/.*.tmp* /etc/wgopilot/vault/*.tmp*; do
        if [ -f "$_tf" ]; then
            local _tpid="${_tf##*.}"
            case "$_tpid" in
                *[!0-9]*|"") ;;
                *) [ "$_tpid" != "$$" ] && [ -d "/proc/$_tpid" ] && continue ;;
            esac
            if type shred_file >/dev/null 2>&1; then
                shred_file "$_tf"
            else
                rm -f "$_tf" 2>/dev/null
            fi
            healed_items="${healed_items:+$healed_items, }orphaned temp file cleared"
        fi
    done
    if [ -d "${CONFIG_DIR:-/etc/wgopilot/wg_config}" ]; then
        find "${CONFIG_DIR:-/etc/wgopilot/wg_config}" -type f -name "*.tmp.*" 2>/dev/null | while IFS= read -r _ctf; do
            local _cpid="${_ctf##*.}"
            case "$_cpid" in
                *[!0-9]*|"") ;;
                *) [ "$_cpid" != "$$" ] && [ -d "/proc/$_cpid" ] && continue ;;
            esac
            if type shred_file >/dev/null 2>&1; then
                shred_file "$_ctf"
            else
                rm -f "$_ctf" 2>/dev/null
            fi
        done
    fi

    # 4. Self-heal /etc/wgopilot.conf & policy files from verified .shadow_good backups (or refresh .good copies)
    for _cf in "$CONF_FILE" "/etc/wgopilot_domains.conf" "/etc/wgopilot_devices.conf" "/etc/wgopilot_devices_blocked.conf" "/etc/wgopilot_devices_strict.conf" "/etc/wgopilot_links.conf"; do
        if [ -f "$_cf" ] && is_conf_file_healthy "$_cf"; then
            sync_good_shadow_file "$_cf" >/dev/null 2>&1 || true
        elif [ "$_cf" = "/etc/wgopilot.conf" ] || [ -f "$_cf" ]; then
            if restore_good_shadow_if_corrupted "$_cf" >/dev/null 2>&1; then
                healed_items="${healed_items:+$healed_items, }$(basename "$_cf") restored from shadow backup"
            fi
        fi
    done
    load_config

    # 5. Synchronize & self-heal Hardware Vault (.enc <-> .backup/ + scrub any un-vaulted .conf profiles)
    if type vault_sync_backup >/dev/null 2>&1; then
        vault_sync_backup >/dev/null 2>&1 || true
    fi
    if [ -d "${CONFIG_DIR:-/etc/wgopilot/wg_config}" ] && type vault_scrub_conf_file >/dev/null 2>&1; then
        find "${CONFIG_DIR:-/etc/wgopilot/wg_config}" ! -path "*/inbound_server/*" -type f -name "*.conf" 2>/dev/null | while IFS= read -r _prof; do
            if [ -s "$_prof" ]; then
                local _raw_pk=$(grep -iE "^[ \t]*PrivateKey[ \t]*=" "$_prof" 2>/dev/null | cut -d'=' -f2- | tr -d ' \t\r' | head -n1)
                local _raw_psk=$(grep -iE "^[ \t]*PresharedKey[ \t]*=" "$_prof" 2>/dev/null | cut -d'=' -f2- | tr -d ' \t\r' | head -n1)
                local _need_scrub=0
                case "$_raw_pk" in
                    VAULT_MANAGED*|*PROTECTED*|*[Pp][Rr][Oo][Tt][Ee][Cc][Tt][Ee][Dd]*|*YOUR_CLIENT_PRIVATE_KEY*|"") ;;
                    *) _need_scrub=1 ;;
                esac
                case "$_raw_psk" in
                    VAULT_MANAGED*|*PROTECTED*|*[Pp][Rr][Oo][Tt][Ee][Cc][Tt][Ee][Dd]*|"") ;;
                    *) _need_scrub=1 ;;
                esac
                [ "$_need_scrub" -eq 1 ] && vault_scrub_conf_file "$_prof" >/dev/null 2>&1 || true
                unset -v _raw_pk _raw_psk
            fi
        done
    fi

    # 6. Restore RAM session from persistent flash session if missing in /tmp
    if [ ! -s "$SESSION_FILE" ] && [ -s "$PERSIST_SESSION_FILE" ]; then
        cp -f "$PERSIST_SESSION_FILE" "$SESSION_FILE" 2>/dev/null
        healed_items="${healed_items:+$healed_items, }RAM session restored"
    fi

    # 6b. Enforce strict file permissions on config, Hardware Vault files, and dnsmasq resolv file
    [ -f /etc/wgopilot.conf ] && chmod 600 /etc/wgopilot.conf 2>/dev/null || true
    [ -n "$CONF_FILE" ] && [ -f "$CONF_FILE" ] && chmod 600 "$CONF_FILE" 2>/dev/null || true
    if [ -d /etc/wgopilot/vault ]; then
        chmod 700 /etc/wgopilot/vault 2>/dev/null || true
        for _vf in /etc/wgopilot/vault/* /etc/wgopilot/vault/.*; do
            case "$_vf" in
                */.|*/..) continue ;;
            esac
            [ -f "$_vf" ] && chmod 600 "$_vf" 2>/dev/null || true
        done
    fi
    if [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null || true
    fi

    # 7. If an interrupted transaction was detected (or --full requested), reconcile PBR Table 100 & Kill Switch
    if [ "$had_journal" -eq 1 ] || [ "$mode" = "--full" ] || [ "$mode" = "--json" ]; then
        ensure_pbr_table_100 >/dev/null 2>&1 || true
        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
            set_killswitch_state 1 1 >/dev/null 2>&1 || true
            apply_ks_conntrack_guard >/dev/null 2>&1 || true
        fi
    fi

    [ -z "$healed_items" ] && healed_items="All locks, transaction journals, config shadows & vault keys verified nominal"
    if [ "$mode" = "--json" ]; then
        printf '{"status":"ok","had_interrupted_tx":%s,"detail":"%s"}\n' "$(jb "$had_journal")" "$(jesc "$healed_items")"
    elif [ "$mode" != "--boot" ] && [ "$mode" != "--quiet" ]; then
        echo "   ✓ ${healed_items}"
    fi
    return 0
}

# Maintenance Hangar: Automated Self-Healing Repair Wizard (Delegated to repair_wizard.sh)
repair_vpn_wizard() {
    local repair_script="${HELPERS_DIR}/repair_wizard.sh"
    if [ -f "$repair_script" ]; then
        sh "$repair_script" "$@"
        return $?
    else
        echo "❌ Repair wizard not found: $repair_script"
        return 1
    fi
}

disconnect_vpn() {
    local keep_killswitch="$1"
    local intentional=1
    case "${2:-}" in
        pause|captive|pre_up) intentional=0 ;;
    esac
    load_config
    if [ "$intentional" -eq 1 ]; then
        _cancel_pause_timer
    fi
    if [ "${2:-}" != "captive" ] && ! { case "$0" in *censorship_shield.sh*) [ "${action:-}" = "start" ] ;; *) false ;; esac; }; then
        if [ -f "/tmp/wgopilot_captive.pid" ] || [ -f "/tmp/wgopilot_captive.state" ]; then
            local cap_pid=""
            read -r cap_pid < /tmp/wgopilot_captive.pid 2>/dev/null
            [ -n "$cap_pid" ] && _kill_pid_tree "$cap_pid"
            rm -f /tmp/wgopilot_captive.pid /tmp/wgopilot_captive.state 2>/dev/null
        fi
    fi
    if [ -z "$keep_killswitch" ]; then
        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
            keep_killswitch="1"
        else
            keep_killswitch="0"
        fi
    fi
    local _own_lock=0
    if ! is_wgopilot_lock_held_by_lineage; then
        if ! is_wgopilot_locked || [ -f "${LOCKFILE}.d/rpcd_prelock" ]; then
            acquire_wgopilot_lock "disconnect_vpn" && _own_lock=1 || { echo "⚠️ Another WGOPilot operation is currently in progress. Please retry in a moment." >&2; return 1; }
        else
            echo "⚠️ Another WGOPilot operation is currently in progress. Please retry in a moment." >&2
            return 1
        fi
    fi
    begin_wgopilot_tx "disconnect_vpn"
    local iface="${INTERFACE:-$(detect_interface)}"
    local wan_gw=$(detect_wan_gw)
    local wan_dev=$(detect_wan_dev)
    local _was_ovpn_sess=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ] || [ -f /tmp/wgopilot_ovpn.pid ]; then
        _was_ovpn_sess=1
    else
        case "$(get_active_session_var "ACTIVE_PROTOCOL" "")" in
            openvpn*) _was_ovpn_sess=1 ;;
        esac
    fi
    debug_trace "DISCONNECT_VPN: iface=${iface} keep_ks=${keep_killswitch:-0} wan=${wan_dev}/${wan_gw} was_ovpn=${_was_ovpn_sess}"

    # Preserve last known connection details before clearing active variables
    local prev_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local prev_id=$(get_active_session_var "ACTIVE_SERVER_ID")
    local prev_ip=$(get_active_session_var "ACTIVE_IP")
    local prev_prof=$(get_active_session_var "ACTIVE_PROFILE")
    local prev_target=$(get_active_session_var "ACTIVE_TARGET")
    local prev_city=$(get_active_session_var "ACTIVE_CITY")
    local prev_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
    local prev_pk=$(get_active_session_var "ACTIVE_PUBKEY")
    [ -z "$prev_pk" ] && prev_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$prev_ip" ] && prev_ip=$(uci -q get network.${iface}.endpoint_host)

    [ -n "$prev_host" ] && set_active_session_var "LAST_HOSTNAME" "$prev_host"
    [ -n "$prev_id" ] && set_active_session_var "LAST_SERVER_ID" "$prev_id"
    [ -n "$prev_ip" ] && set_active_session_var "LAST_IP" "$prev_ip"
    [ -n "$prev_prof" ] && set_active_session_var "LAST_PROFILE" "$prev_prof"
    [ -n "$prev_target" ] && set_active_session_var "LAST_TARGET" "$prev_target"
    [ -n "$prev_city" ] && set_active_session_var "LAST_CITY" "$prev_city"
    if [ -n "$prev_dom" ]; then
        set_active_session_var "LAST_ENDPOINT_DOMAIN" "$prev_dom"
        case "$prev_dom" in
            *.wg.nordhold.net|*.prod.surfshark.com|*.privacy.network)
                set_config_value "LAST_ENDPOINT_DOMAIN" "$prev_dom"
                ;;
        esac
    fi
    [ -n "$prev_pk" ] && set_active_session_var "LAST_PUBKEY" "$prev_pk"

    echo "🛑 Disconnecting VPN interface (${iface})..."
    if [ "$keep_killswitch" -eq 1 ]; then
        apply_ks_conntrack_guard >/dev/null 2>&1
    fi
    uci set network.${iface}.disabled='1' 2>/dev/null
    uci_commit_if_changed network
    ifdown "$iface" 2>/dev/null
    stop_ovpn_before_wg_up
    if [ -f "${HELPERS_DIR}/port_forward.sh" ] && [ -f /tmp/wgopilot_port_forward ]; then
        sh "${HELPERS_DIR}/port_forward.sh" --clear-state >/dev/null 2>&1 || rm -f /tmp/wgopilot_port_forward 2>/dev/null
    fi
    ip route del default dev "$iface" 2>/dev/null
    ip route del 0.0.0.0/1 dev "$iface" 2>/dev/null
    ip route del 128.0.0.0/1 dev "$iface" 2>/dev/null
    ip -6 route del default dev "$iface" 2>/dev/null
    sleep 1

    echo "🧹 Sweeping stale routing tables..."
    clean_stale_routes "$iface" "$wan_gw" "$wan_dev"
    ensure_pbr_table_100 "$wan_gw" "$wan_dev"
    if [ "$keep_killswitch" != "1" ] && [ -n "$wan_gw" ] && [ -n "$wan_dev" ] && ! ip -4 route show default dev "$wan_dev" 2>/dev/null | grep -q 'default'; then
        ip route replace default via "$wan_gw" dev "$wan_dev" 2>/dev/null || true
    fi

    if [ "$keep_killswitch" = "1" ]; then
        set_killswitch_state 1 1
        apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
        flush_wan_conntrack
        echo "🛡️ Kill Switch remains STRICT (Sealed). Unprotected traffic blocked."
    else
        # Permissive mode requested or configured: allow home client devices direct WAN internet
        set_killswitch_state 0 1
        enforce_no_isp_peerdns 0 >/dev/null 2>&1
        apply_dnsmasq_wan_leak_shield 0 >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
    fi

    # Clear active session state in volatile RAM
    set_active_session_var "ACTIVE_HOSTNAME" ""
    set_active_session_var "ACTIVE_SERVER_ID" ""
    set_active_session_var "ACTIVE_IP" ""
    set_active_session_var "ACTIVE_PROFILE" ""
    set_active_session_var "ACTIVE_CITY" ""
    set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" ""
    set_active_session_var "ACTIVE_EXTERNAL_IP" ""
    set_active_session_var "ACTIVE_LOCATION" "Disconnected"
    if [ "$_was_ovpn_sess" -eq 1 ]; then
        set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
    else
        set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
    fi
    [ "$intentional" -eq 1 ] && rm -f /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session /tmp/wgopilot_wg_persist_session.bak 2>/dev/null
    set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
    set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
    set_active_session_var "ACTIVE_OVPN_IP" ""
    set_config_value "VPN_INTENTIONALLY_DOWN" "1"

    # Smart Flash Guard: Persist updated LAST_* and cleared ACTIVE_* to flash storage in a single sync
    persist_active_session

    local led_h="${HELPERS_DIR}/led_manager.sh"
    [ -f "$led_h" ] && "$led_h" --set off >/dev/null 2>&1

    syslog_wgopilot "info" "TUNNEL_DOWN" "Disconnected VPN interface ${iface} (prev: ${prev_host:-$prev_ip}, ks=${keep_killswitch})"
    run_wgopilot_hook "post-down" "$iface" "$prev_ip" "$prev_host"
    end_wgopilot_tx
    [ "$_own_lock" = "1" ] && release_wgopilot_lock

    echo "✓ VPN interface '${iface}' brought down."
    if [ "$keep_killswitch" = "1" ]; then
        echo "🛡️ Cabin Seal (Kill Switch) is STRICT — LAN traffic is sealed against WAN leaks."
    else
        echo "✓ Kill Switch set to Permissive mode."
        echo "🎉 Native ISP WAN internet access restored!"
    fi
}

_cancel_pause_timer() {
    if [ -f "/tmp/wgopilot_pause.state" ]; then
        local _p_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_pause.state 2>/dev/null | tr -dc '0-9')
        if [ "$_p_ks" = "1" ]; then
            set_config_value "KILL_SWITCH" "1"
            KILL_SWITCH="1"
        fi
    fi
    if [ -f "/tmp/wgopilot_pause.pid" ]; then
        local _ppid=""
        read -r _ppid < /tmp/wgopilot_pause.pid 2>/dev/null
        _ppid=$(printf '%s' "$_ppid" | tr -dc '0-9')
        [ -n "$_ppid" ] && _kill_pid_tree "$_ppid"
        rm -f /tmp/wgopilot_pause.pid 2>/dev/null
    fi
    rm -f /tmp/wgopilot_pause_until /tmp/wgopilot_pause.state 2>/dev/null
}

pause_vpn_tunnel() {
    local mins="${1:-15}"
    mins=$(printf '%s' "$mins" | tr -dc '0-9')
    mins=${mins:-15}
    [ "$mins" -lt 1 ] && mins=1
    [ "$mins" -gt 120 ] && mins=120
    load_config

    local was_ks=""
    if [ -f "/tmp/wgopilot_pause.state" ]; then
        was_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_pause.state 2>/dev/null | tr -dc '0-9')
    fi
    if [ -z "$was_ks" ]; then
        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ] || [ "$(get_killswitch_status)" = "1" ]; then
            was_ks="1"
        else
            was_ks="0"
        fi
    fi

    if [ -f "/tmp/wgopilot_pause.pid" ]; then
        local old_pid=""
        read -r old_pid < /tmp/wgopilot_pause.pid 2>/dev/null
        old_pid=$(printf '%s' "$old_pid" | tr -dc '0-9')
        [ -n "$old_pid" ] && _kill_pid_tree "$old_pid"
        rm -f /tmp/wgopilot_pause.pid 2>/dev/null
    fi

    local _paused_proto="wg"
    if [ -f "/tmp/wgopilot_pause.state" ] && [ "$(awk -F= '$1=="PAUSED_PROTO"{print $2}' /tmp/wgopilot_pause.state 2>/dev/null | tr -dc 'a-z_')" = "ovpn" ]; then
        _paused_proto="ovpn"
    elif [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        _paused_proto="ovpn"
    fi

    local now_s=$(date +%s 2>/dev/null || echo 0)
    local pu=$(( now_s + mins * 60 ))
    printf 'WAS_KS=%s\nPAUSE_UNTIL=%s\nPAUSED_PROTO=%s\n' "$was_ks" "$pu" "$_paused_proto" > /tmp/wgopilot_pause.state
    printf '%s\n' "$pu" > /tmp/wgopilot_pause_until

    local _ovpn_helper="${HELPERS_DIR:-${INSTALL_DIR:-/usr/share/wgopilot}/helpers}/openvpn_engine.sh"
    if [ "$_paused_proto" = "ovpn" ] && [ -f "$_ovpn_helper" ]; then
        sh "$_ovpn_helper" --down intentional_down >/dev/null 2>&1 || true
    fi
    stop_ovpn_before_wg_up
    disconnect_vpn 0 "pause"
    if [ "$_paused_proto" = "ovpn" ]; then
        set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
    fi
    set_config_value "VPN_INTENTIONALLY_DOWN" "0"

    printf 'WAS_KS=%s\nPAUSE_UNTIL=%s\nPAUSED_PROTO=%s\n' "$was_ks" "$pu" "$_paused_proto" > /tmp/wgopilot_pause.state
    printf '%s\n' "$pu" > /tmp/wgopilot_pause_until

    local rem=$(( pu - $(date +%s 2>/dev/null || echo "$now_s") ))
    [ "$rem" -lt 1 ] && rem=1
    (
        trap - EXIT INT TERM
        sleep "$rem"
        if [ -f /tmp/wgopilot_pause_until ] && [ "$(cat /tmp/wgopilot_pause_until 2>/dev/null | tr -dc '0-9')" = "$pu" ]; then
            rm -f "${PATH_PAUSE_PID:-/tmp/wgopilot_pause.pid}" 2>/dev/null
            if [ -x /usr/bin/wgopilot ]; then
                /usr/bin/wgopilot resume >/dev/null 2>&1
            elif [ -f /usr/share/wgopilot/helpers/common.sh ]; then
                . /usr/share/wgopilot/helpers/common.sh 2>/dev/null && resume_vpn_tunnel >/dev/null 2>&1
            fi
        fi
    ) >/dev/null 2>&1 &
    echo $! > /tmp/wgopilot_pause.pid
    echo "⏸️ VPN paused for ${mins}m (direct ISP WAN active; auto-resumes in ${mins}m)."
    return 0
}

resume_vpn_tunnel() {
    load_config
    local was_ks=""
    local paused_proto=""
    if [ -f "/tmp/wgopilot_pause.state" ]; then
        was_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_pause.state 2>/dev/null | tr -dc '0-9')
        paused_proto=$(awk -F= '$1=="PAUSED_PROTO"{print $2}' /tmp/wgopilot_pause.state 2>/dev/null | tr -dc 'a-z_')
    fi
    _cancel_pause_timer
    set_active_session_var "ACTIVE_LOCATION" "Resuming..."
    set_config_value "VPN_INTENTIONALLY_DOWN" "0"
    if [ "$was_ks" = "1" ]; then
        set_config_value "KILL_SWITCH" "1"
        KILL_SWITCH="1"
        set_killswitch_state 1 1 >/dev/null 2>&1 || true
        enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
        apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1 || true
        apply_ks_conntrack_guard >/dev/null 2>&1 || true
    fi
    local t_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
    local _ovpn_helper="${HELPERS_DIR:-${INSTALL_DIR:-/usr/share/wgopilot}/helpers}/openvpn_engine.sh"
    if [ "$paused_proto" = "ovpn" ] || echo "$t_proto" | grep -q '^openvpn'; then
        case "$t_proto" in
            openvpn*) ;;
            *) t_proto="openvpn_udp" ;;
        esac
        set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
        if [ -f "$_ovpn_helper" ]; then
            sh "$_ovpn_helper" --up "" "${t_proto:-openvpn_udp}"
            return $?
        fi
    fi
    connect_vpn
    return $?
}

connect_vpn() {
    rm -f /tmp/wgopilot_standby_paused 2>/dev/null
    _cancel_pause_timer
    local target_override="$1"
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local wan_gw=$(detect_wan_gw)
    local wan_dev=$(detect_wan_dev)
    debug_trace "CONNECT_VPN: target_override=${target_override:-none} iface=${iface} wan=${wan_dev}/${wan_gw}"
    local active_pk=$(uci -q get network.${iface}.public_key)
    [ -z "$active_pk" ] && active_pk=$("$(_wg_bin "$iface")" show "${iface}" peers 2>/dev/null | head -n1)

    # If target_override is specified, resolve and connect directly
    if [ -n "$target_override" ]; then
        local _force_pool=0
        if [ "$target_override" = "pool" ] || [ "$target_override" = "POOL" ]; then
            _force_pool=1
            local _pt=""
            _pt=$(get_active_session_var "ACTIVE_CITY")
            [ -z "$_pt" ] && _pt=$(get_active_session_var "LAST_CITY")
            [ -z "$_pt" ] && _pt=$(get_active_session_var "ACTIVE_TARGET")
            [ -z "$_pt" ] && _pt=$(get_active_session_var "LAST_TARGET")
            if [ -z "$_pt" ] || [ "$_pt" = "pool" ] || [ "$_pt" = "POOL" ]; then
                local _pdom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
                [ -z "$_pdom" ] && _pdom=$(get_active_session_var "LAST_ENDPOINT_DOMAIN")
                [ -z "$_pdom" ] && _pdom=$(get_config_value "LAST_ENDPOINT_DOMAIN" "")
                case "$_pdom" in
                    *.wg.nordhold.net)
                        local _pd_r="${_pdom#*.}" _pd_c="${_pd_r%%.*}"
                        case "$_pd_c" in *[a-z]*) _pd_c=$(printf '%s' "$_pd_c" | tr 'a-z' 'A-Z') ;; esac
                        _pt="${_pdom%%.*}:${_pd_c}"
                        ;;
                esac
            fi
            [ -z "$_pt" ] || [ "$_pt" = "pool" ] || [ "$_pt" = "POOL" ] && _pt="clt"
            target_override="$_pt"
            if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "$(get_gate_select_mode)" != "pool" ]; then
                GATE_SELECT="pool"
                set_config_value "GATE_SELECT" "pool"
            fi
        fi
        local disp_override=$(format_target_display "$target_override")
        echo "⚡ Connecting WireGuard to ${disp_override}..."
        local clean_target="$target_override"
        if ! echo "$target_override" | grep -qE '(\.[a-z]{2}\.wg\.nordhold\.net|\.prod\.surfshark\.com|\.privacy\.network)$'; then
            clean_target=$(echo "$target_override" | sed -E 's/\.[a-z0-9.-]+$//')
        fi
        [ -z "$clean_target" ] && clean_target="$target_override"

        local lookup_h="${HELPERS_DIR}/lookup_city.sh"
        if [ -f "$lookup_h" ]; then
            local resolve_out res_type="" endpoint="" pubkey="" host_name="" res_city="" res_c="" res_cc="" _rl
            resolve_out=$(WGOPILOT_FORCE_POOL="$_force_pool" "$lookup_h" "$clean_target" 2>&1)
            while IFS= read -r _rl || [ -n "$_rl" ]; do
                case "$_rl" in
                    TYPE=*)         res_type="${_rl#*=}" ;;
                    ENDPOINT=*)     endpoint="${_rl#*=}" ;;
                    PUBKEY=*)       pubkey="${_rl#*=}" ;;
                    HOSTNAME=*)     host_name="${_rl#*=}" ;;
                    CITY=*)         [ "$res_type" = "RESOLVED" ] && res_city="${_rl#*=}" || res_c="${_rl#*=}" ;;
                    COUNTRY_CODE=*) res_cc="${_rl#*=}" ;;
                esac
            done <<EOF
$resolve_out
EOF
            if [ "$res_type" = "RESOLVED" ]; then
                local ep_host=$(parse_endpoint_host "$endpoint")
                local ep_port=$(parse_endpoint_port "$endpoint")
                [ -z "$ep_port" ] && ep_port=$(get_provider_default_port)

                apply_endpoint_config "$ep_host" "$ep_port" "$pubkey" "${host_name:-$ep_host}" "" "" "" "" "" "${host_name:-$ep_host}" "${res_city:-$target_override}" "${PROVIDER:-nordvpn}"
                return $?
            elif [ "$res_type" = "SERVER_LIST" ]; then
                TARGET="$target_override"
                if [ -t 0 ] && command -v server_selection_picker >/dev/null 2>&1; then
                    server_selection_picker "$resolve_out"
                    return $?
                else
                    local top_line=$(echo "$resolve_out" | awk '/^SERVERS_BEGIN/{flag=1;next}/^SERVERS_END/{flag=0}flag' | head -n1)
                    if [ -n "$top_line" ]; then
                        local _tl_id _tl_rest
                        IFS='|' read -r host_name ep_host _tl_id pubkey _tl_rest <<EOF
$top_line
EOF
                        [ -z "$res_c" ] && res_c="${res_city}"
                        local eff_c="${res_c}${res_cc:+:${res_cc}}"
                        [ -z "$ep_host" ] && ep_host="$host_name"
                        local ep_port=$(get_provider_default_port)
                        apply_endpoint_config "$ep_host" "$ep_port" "$pubkey" "${host_name:-$ep_host}" "" "" "" "" "" "${host_name:-$ep_host}" "${eff_c:-$target_override}" "${PROVIDER:-nordvpn}"
                        return $?
                    fi
                fi
            fi
            echo "❌ Failed to resolve destination '${disp_override}'." >&2
            return 1
        fi
        return 1
    fi

    # 1. Check if already connected
    local diff=$(get_handshake_age "$active_pk" "${iface}")
    if [ -n "$active_pk" ] && [ "$diff" -ge 0 ] && [ "$diff" -le "$(get_handshake_timeout)" ]; then
        get_active_geo
        resolve_active_identity
        local disp_name="${ACT_HOST:-$ACT_ID}"
        [ -z "$disp_name" ] && disp_name=$(uci -q get network.${iface}.endpoint_host)
        echo "🟢 WireGuard is connected!"
        echo "   Server  : ${disp_name}"
        echo "   Location: ${ACT_LOCATION:-Unknown}"
        echo "   IP      : ${ACT_EXT_IP:-Unavailable}"
        if [ "$(get_killswitch_status)" = "1" ]; then
            echo "   KillSw  : 🟢 STRICT (Leaks Blocked)"
        else
            echo "   KillSw  : ⚪ OFF (Standard Routing)"
        fi
        return 0
    fi

    # 2. Retrieve last known server info (fall back to ACTIVE_* so reboot without disconnect_vpn preserves profile/target)
    local last_target=$(get_active_session_var "LAST_TARGET")
    [ -z "$last_target" ] && last_target=$(get_active_session_var "ACTIVE_TARGET")
    local last_host=$(get_active_session_var "LAST_HOSTNAME")
    [ -z "$last_host" ] && last_host=$(get_active_session_var "ACTIVE_HOSTNAME")
    local last_id=$(get_active_session_var "LAST_SERVER_ID")
    [ -z "$last_id" ] && last_id=$(get_active_session_var "ACTIVE_SERVER_ID")
    local last_prof=$(get_active_session_var "LAST_PROFILE")
    [ -z "$last_prof" ] && last_prof=$(get_active_session_var "ACTIVE_PROFILE")
    local last_city=$(get_active_session_var "LAST_CITY")
    [ -z "$last_city" ] && last_city=$(get_active_session_var "ACTIVE_CITY")
    local uci_ep=$(uci -q get network.${iface}.endpoint_host)
    local uci_pk=$(uci -q get network.${iface}.public_key)

    local target_display="${last_host:-${last_id:-${uci_ep:-Last Server}}}"
    echo "⚡ Connecting WireGuard to ${target_display}..."

    stop_ovpn_before_wg_up

    # Stage 1: Fast reconnect if UCI holds valid endpoint and public key
    local _fast_lock=0
    if [ -n "$uci_ep" ] && [ -n "$uci_pk" ] && is_wireguard_key_valid "$uci_pk"; then
        if ! is_wgopilot_lock_held_by_lineage; then
            if acquire_wgopilot_lock "connect" 5; then
                _fast_lock=1
            else
                echo "⚠️ Another WGOPilot operation is currently in progress. Please retry in a moment." >&2
                return 1
            fi
        fi
        echo "⏳ Fast reconnecting (${uci_ep})..."
        local eff_mtu=$(get_effective_mtu "$iface")
        eff_mtu=${eff_mtu:-${DEFAULT_WG_MTU:-1350}}
        uci -q delete network.${iface}.disabled 2>/dev/null
        if [ -z "$(uci -q get network.${iface}.metric 2>/dev/null)" ]; then
            uci set network.${iface}.metric='5' 2>/dev/null
        fi
        if [ "$(uci -q get network.${iface}.mtu 2>/dev/null)" != "$eff_mtu" ]; then
            uci set network.${iface}.mtu="$eff_mtu" 2>/dev/null
        fi
        uci_commit_if_changed network
        enforce_no_isp_peerdns 1 >/dev/null 2>&1
        local _fast_ks_sealed=0
        [ "$(get_killswitch_status)" = "1" ] && _fast_ks_sealed=1
        if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
            if [ "$_fast_ks_sealed" != "1" ]; then
                set_killswitch_state 1 >/dev/null 2>&1
                _fast_ks_sealed=1
            fi
        fi
        apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
        [ "$(get_config_value "WG_NOHOSTROUTE" "0")" != "1" ] && pin_endpoint_route "$uci_ep" "$wan_gw" "$wan_dev"
        if ip link show dev "$iface" 2>/dev/null | grep -q "UP"; then
            ip link set dev "$iface" mtu "$eff_mtu" 2>/dev/null || true
            apply_awg_runtime_params "$iface" "$last_prof" 2>/dev/null || true
            ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 || true
            if ! is_wireguard_connected "$uci_pk" 60 "$iface"; then
                ifup "$iface" 2>/dev/null
                _wait_iface_up "$iface" 5
                apply_awg_runtime_params "$iface" "$last_prof" 2>/dev/null || true
            fi
        else
            ifup "$iface" 2>/dev/null
            _wait_iface_up "$iface" 5
            apply_awg_runtime_params "$iface" "$last_prof" 2>/dev/null || true
        fi
        local ipv6_mode=$(get_ipv6_mode)
        if [ "$ipv6_mode" = "tunnel" ] && [ "$(uci -q get network.${iface}.ipv6)" = "1" ]; then
            _safe_del_v6_unreachable_default 1
            _safe_del_v6_unreachable_default 1024
            ip -6 route replace default dev "$iface" metric 5 2>/dev/null
        elif [ "$ipv6_mode" != "native" ]; then
            ip -6 route del default dev "$iface" 2>/dev/null
            _safe_del_v6_unreachable_default 1024
            if ! _has_ipv6_transition_wan; then
                ip -6 route replace unreachable default metric 1 2>/dev/null
            else
                _safe_del_v6_unreachable_default 1
            fi
        fi

        local count=0
        local connected=0
        while [ $count -lt 6 ]; do
            count=$((count + 1))
            if is_wireguard_connected "$uci_pk" 60 "$iface"; then
                connected=1
                break
            fi
            printf "."
            sleep 1
        done
        echo ""

        if [ $connected -eq 1 ]; then
            echo "🎉 SUCCESS! Reconnected (${uci_ep})."
            local s_host="${last_host:-$uci_ep}"
            local s_id="${last_id:-$s_host}"
            local last_dom=$(get_active_session_var "LAST_ENDPOINT_DOMAIN")
            [ -z "$last_dom" ] && last_dom=$(get_active_session_var "ACTIVE_ENDPOINT_DOMAIN")
            [ -z "$last_dom" ] && last_dom=$(get_config_value "LAST_ENDPOINT_DOMAIN" "")
            save_active_session "$s_host" "$s_id" "$last_prof" "$last_city" "$uci_pk" "$uci_ep" "$last_target"
            local eff_dom=""
            if echo "$s_host" | grep -qE '[a-zA-Z]' && echo "$s_host" | grep -q '\.'; then
                eff_dom="$s_host"
            elif echo "$last_dom" | grep -qE '[a-zA-Z]' && echo "$last_dom" | grep -q '\.'; then
                eff_dom="$last_dom"
            fi
            if [ -n "$eff_dom" ]; then
                set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" "$eff_dom"
                set_active_session_var "LAST_ENDPOINT_DOMAIN" "$eff_dom"
                set_config_value "LAST_ENDPOINT_DOMAIN" "$eff_dom"
                persist_active_session
            fi
            set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
            set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
            set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
            set_config_value "VPN_INTENTIONALLY_DOWN" "0"
            get_active_geo 1 >/dev/null 2>&1

            # Re-engage strict kill switch if configured and not already sealed
            if [ "${KILL_SWITCH:-1}" = "1" ] || [ "$KILL_SWITCH" = "true" ]; then
                if [ "$_fast_ks_sealed" != "1" ]; then
                    set_killswitch_state 1
                fi
            fi
            [ "$_fast_lock" = "1" ] && release_wgopilot_lock
            flush_wan_conntrack >/dev/null 2>&1

            local led_h="${HELPERS_DIR}/led_manager.sh"
            [ -f "$led_h" ] && "$led_h" --set connected >/dev/null 2>&1
            local standby_h="${HELPERS_DIR}/standby_manager.sh"
            [ -f "$standby_h" ] && ( "$standby_h" --refresh "$last_city" </dev/null >/dev/null 2>&1 & )
            return 0
        fi
        [ "$_fast_lock" = "1" ] && release_wgopilot_lock
        echo "⚠️ Fast reconnect timed out. Resolving..."
    fi

    # Stage 2: Fallback to resolving last target or default
    local fallback_target="" _dyn_fb="" _cb_file=""
    if [ -z "$last_target" ] && [ -z "$last_id" ] && [ -z "$last_host" ]; then
        _cb_file="${DIR_CACHE:-/tmp/wgopilot_cache}/cities_by_cc.txt"
        [ -s "$_cb_file" ] && _dyn_fb=$(awk -F'|' 'NF >= 2 && $2 != "" { n = split($2, a, /[ \t]+/); for (i = 1; i <= n; i++) if (a[i] != "") { print a[i]; exit } }' "$_cb_file" 2>/dev/null)
        [ -z "$_dyn_fb" ] && _dyn_fb="us"
    fi
    if [ -n "$last_prof" ] || ! is_provider_automated "$PROVIDER" || [ "$(get_gate_select_mode)" = "custom" ]; then
        if [ -n "$last_prof" ]; then
            if [ -f "${HELPERS_DIR}/config_picker.sh" ]; then
                sh "${HELPERS_DIR}/config_picker.sh" --connect "$last_prof" && return 0
            fi
            fallback_target="$last_prof"
        elif ! is_provider_automated "$PROVIDER" || [ "$(get_gate_select_mode)" = "custom" ]; then
            echo "❌ No active static config found. Please select a .conf file in Option 3." >&2
            return 1
        else
            fallback_target="${last_target:-${last_id:-${last_host:-$_dyn_fb}}}"
        fi
    else
        fallback_target="${last_target:-${last_id:-${last_host:-$_dyn_fb}}}"
    fi
    local clean_target="$fallback_target"
    if ! echo "$fallback_target" | grep -qE '(\.[a-z]{2}\.wg\.nordhold\.net|\.prod\.surfshark\.com|\.privacy\.network)$'; then
        clean_target=$(echo "$fallback_target" | sed -E 's/\.[a-z0-9.-]+$//')
    fi
    if [ -z "$clean_target" ]; then
        if [ -z "$_dyn_fb" ]; then
            _cb_file="${DIR_CACHE:-/tmp/wgopilot_cache}/cities_by_cc.txt"
            [ -s "$_cb_file" ] && _dyn_fb=$(awk -F'|' 'NF >= 2 && $2 != "" { n = split($2, a, /[ \t]+/); for (i = 1; i <= n; i++) if (a[i] != "") { print a[i]; exit } }' "$_cb_file" 2>/dev/null)
            [ -z "$_dyn_fb" ] && _dyn_fb="us"
        fi
        clean_target="$_dyn_fb"
    fi

    echo "🔍 Resolving endpoint for '$(format_target_display "$clean_target")'..."
    local lookup_h="${HELPERS_DIR}/lookup_city.sh"
    if [ -f "$lookup_h" ]; then
        local resolve_out res_type="" endpoint="" pubkey="" host_name="" res_city="" _rl
        resolve_out=$("$lookup_h" "$clean_target" 2>&1)
        while IFS= read -r _rl || [ -n "$_rl" ]; do
            case "$_rl" in
                TYPE=*)     res_type="${_rl#*=}" ;;
                ENDPOINT=*) endpoint="${_rl#*=}" ;;
                PUBKEY=*)   pubkey="${_rl#*=}" ;;
                HOSTNAME=*) host_name="${_rl#*=}" ;;
                CITY=*)     res_city="${_rl#*=}" ;;
            esac
        done <<EOF
$resolve_out
EOF
        if [ "$res_type" = "RESOLVED" ]; then
            local ep_host=$(parse_endpoint_host "$endpoint")
            local ep_port=$(parse_endpoint_port "$endpoint")
            [ -z "$ep_port" ] && ep_port=$(get_provider_default_port)

            apply_endpoint_config "$ep_host" "$ep_port" "$pubkey" "${host_name:-$ep_host}" "" "" "" "" "" "${host_name:-$ep_host}" "${res_city:-$last_city}"
            return $?
        fi
    fi

    if ! is_physical_wan_online; then
        echo ""
        print_preflight_nominal_banner
        return 1
    fi

    echo ""
    echo "=========================================="
    echo "   ⚠️ FLIGHT WARNING: RUNWAY OBSTRUCTED   "
    echo "=========================================="
    echo " Skies (WAN)    : 🟢 Clear (Online)"
    echo " Runway (Tunnel): 🔴 Closed (No Handshake)"
    echo " Aircraft (Conf): 🟡 Misconfigured"
    echo "------------------------------------------"
    echo " Notice   : Physical WAN is online, but"
    echo "            VPN tunnel failed to connect."
    echo "=========================================="
    if [ -t 0 ] && confirm_prompt "Dispatch to Maintenance Hangar?" "y"; then
        repair_vpn_wizard
        return $?
    else
        echo "💡 Run 'wgopilot --repair' to auto-fix."
        return 1
    fi
}

ensure_wan_dns_route() {
    # When VPN tunnel is active, never pin 1.1.1.1/1.0.0.1 to WAN so DNS stays 100% inside the tunnel
    is_tunnel_active && return 0
    local gw="${1:-$(detect_wan_gw)}"
    local wan_dev="${2:-$(detect_wan_dev)}"
    if [ -n "$gw" ] && [ -n "$wan_dev" ]; then
        ip route replace 1.0.0.1/32 via "$gw" dev "$wan_dev" 2>/dev/null
    elif [ -n "$wan_dev" ]; then
        ip route replace 1.0.0.1/32 dev "$wan_dev" 2>/dev/null
    fi
}

# Source Firewall (fw4/fw3), Kill Switch, DNS Leak Shield & IPv6 Policy sub-library
[ -f "${HELPERS_DIR}/lib/firewall_and_ipv6.sh" ] && . "${HELPERS_DIR}/lib/firewall_and_ipv6.sh"

# Source Cryptographic Key Masking & Strict Input Validators sub-library
[ -f "${HELPERS_DIR}/lib/validators.sh" ] && . "${HELPERS_DIR}/lib/validators.sh"

# ==============================================================================
# Resilient Transport, DoH Bootstrap, HTTPS Clock Sync & AmneziaWG Helpers
# ==============================================================================

resolve_via_doh() {
    local host="$1"
    [ -z "$host" ] && return 1

    # Return immediately if already an IPv4 literal or IPv6
    case "$host" in
        *:*)
            echo "$host"
            return 0
            ;;
        *[!0-9.]*) ;;
        *.*.*.*)
            if echo "$host" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$'; then
                echo "$host"
                return 0
            fi
            ;;
    esac

    local cache_file="/tmp/wgopilot_doh_cache"
    local now_ts
    now_ts=$(date +%s 2>/dev/null || echo 0)

    # Check 1-hour RAM cache (/tmp/wgopilot_doh_cache)
    if [ -f "$cache_file" ]; then
        local c_host c_ip c_ts
        while IFS='|' read -r c_host c_ip c_ts || [ -n "$c_host" ]; do
            if [ "$c_host" = "$host" ] && [ -n "$c_ip" ]; then
                if [ "$now_ts" -gt 0 ] && [ "$c_ts" -gt 0 ] 2>/dev/null; then
                    local age=$((now_ts - c_ts))
                    if [ "$age" -ge 0 ] && [ "$age" -le 3600 ]; then
                        echo "$c_ip"
                        return 0
                    fi
                else
                    echo "$c_ip"
                    return 0
                fi
            fi
        done < "$cache_file"
    fi

    # Query uncensored DoH JSON endpoints by raw IP address (bypassing ISP UDP 53 DNS poisoning)
    # 1) Cloudflare: https://1.1.1.1/dns-query?name=${host}&type=A (-H "Accept: application/dns-json")
    # 2) Google: https://8.8.8.8/resolve?name=${host}&type=A
    # 3) Quad9: https://9.9.9.9:5053/dns-query?name=${host}&type=A (-H "Accept: application/dns-json")
    local resolved_ip=""
    local u json_out raw_ips ip_candidate
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        logger -t wgopilot "DoH resolution aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
        return 1
    fi
    local has_curl=0 has_ufetch=0
    command -v curl >/dev/null 2>&1 && has_curl=1
    command -v uclient-fetch >/dev/null 2>&1 && has_ufetch=1
    [ "$has_curl" -eq 0 ] && [ "$has_ufetch" -eq 0 ] && return 1

    for u in "https://1.1.1.1/dns-query?name=${host}&type=A" "https://8.8.8.8/resolve?name=${host}&type=A" "https://9.9.9.9:5053/dns-query?name=${host}&type=A"; do
        json_out=""
        if [ "$has_curl" -eq 1 ]; then
            json_out=$(curl -sSL --connect-timeout 3 --max-time 5 -H "Accept: application/dns-json" "$u" 2>/dev/null)
        elif [ "$has_ufetch" -eq 1 ]; then
            json_out=$(uclient-fetch -q --header="Accept: application/dns-json" -T 5 -O - "$u" 2>/dev/null)
        fi
        [ -z "$json_out" ] && continue

        # Extract IPv4 from "data":"x.x.x.x"
        raw_ips=$(echo "$json_out" | sed -n 's/.*"data"[[:space:]]*:[[:space:]]*"\([0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}\.[0-9]\{1,3\}\)".*/\1/p')
        if [ -z "$raw_ips" ]; then
            raw_ips=$(echo "$json_out" | grep -oE '"data"[[:space:]]*:[[:space:]]*"[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+"' | sed -E 's/.*"([0-9.]+)".*/\1/')
        fi

        for ip_candidate in $raw_ips; do
            [ -z "$ip_candidate" ] && continue
            # Reject poisoned / bogon IPs (e.g. 10.10.34.* GFW poison, 127.*, 0.0.0.0, 255.255.255.255)
            case "$ip_candidate" in
                10.10.34.*|127.*|0.0.0.0|255.255.255.255) continue ;;
            esac
            resolved_ip="$ip_candidate"
            break
        done

        if [ -n "$resolved_ip" ]; then
            break
        fi
    done

    if [ -n "$resolved_ip" ]; then
        local tmp_c="${cache_file}.tmp.$$"
        if [ -f "$cache_file" ]; then
            grep -v "^${host}|" "$cache_file" 2>/dev/null > "$tmp_c" || : > "$tmp_c"
        else
            : > "$tmp_c"
        fi
        echo "${host}|${resolved_ip}|${now_ts}" >> "$tmp_c"
        mv "$tmp_c" "$cache_file" 2>/dev/null
        echo "$resolved_ip"
        return 0
    fi

    return 1
}

sync_clock_via_https() {
    local force="$1"
    local curr_year
    curr_year=$(date -u +%Y 2>/dev/null || echo 0)

    if [ "$force" != "1" ] && [ "$curr_year" -ge 2026 ] 2>/dev/null && [ -f /tmp/wgopilot_clock_synced ]; then
        return 0
    fi

    local test_urls="https://1.1.1.1 https://8.8.8.8 https://www.microsoft.com"
    local tu hdr date_line parsed_date
    local has_curl=0 has_ufetch=0
    command -v curl >/dev/null 2>&1 && has_curl=1
    command -v uclient-fetch >/dev/null 2>&1 && has_ufetch=1
    [ "$has_curl" -eq 0 ] && [ "$has_ufetch" -eq 0 ] && return 1
    for tu in $test_urls; do
        hdr=""
        if [ "$has_curl" -eq 1 ]; then
            hdr=$(curl -sI -k --connect-timeout 4 --max-time 6 "$tu" 2>/dev/null)
        elif [ "$has_ufetch" -eq 1 ]; then
            hdr=$(uclient-fetch --no-check-certificate -T 6 -s "$tu" 2>&1)
        fi
        [ -z "$hdr" ] && continue

        date_line=$(echo "$hdr" | grep -i '^Date:' | head -n1 | tr -d '\r\n')
        [ -z "$date_line" ] && continue

        parsed_date=$(echo "$date_line" | awk '
            BEGIN {
                m["Jan"]="01"; m["Feb"]="02"; m["Mar"]="03"; m["Apr"]="04";
                m["May"]="05"; m["Jun"]="06"; m["Jul"]="07"; m["Aug"]="08";
                m["Sep"]="09"; m["Oct"]="10"; m["Nov"]="11"; m["Dec"]="12";
            }
            {
                if ($2 ~ /^[0-9]+$/) {
                    day = sprintf("%02d", $2); mon = m[$3]; year = $4; tm = $5;
                } else {
                    day = sprintf("%02d", $3); mon = m[$4]; year = $5; tm = $6;
                }
                if (year >= 2026 && mon != "" && day != "" && tm != "") {
                    printf "%s-%s-%s %s", year, mon, day, tm;
                }
            }
        ')

        if [ -n "$parsed_date" ]; then
            date -u -s "$parsed_date" >/dev/null 2>&1
            touch /tmp/wgopilot_clock_synced
            echo "0"
            return 0
        fi
    done

    return 1
}

is_amneziawg_installed() {
    if command -v awg >/dev/null 2>&1; then
        return 0
    fi
    if [ -d /sys/module/amneziawg ]; then
        return 0
    fi
    if command -v opkg >/dev/null 2>&1 && opkg list-installed 2>/dev/null | grep -q amneziawg; then
        return 0
    fi
    if command -v apk >/dev/null 2>&1 && apk info -e amneziawg-tools >/dev/null 2>&1; then
        return 0
    fi
    return 1
}

# ==============================================================================
# Support Flight Recorder (Debug Mode) Core Utilities
# ==============================================================================

is_debug_mode_active() {
    [ -f "${DEBUG_STATE_FILE:-/tmp/wgopilot_debug.active}" ]
}

get_free_tmp_ram_kb() {
    local tmp_kb=$(df -k /tmp 2>/dev/null | awk 'NR==2 {print $4}')
    local mem_avail=$(awk '
        /^MemAvailable:/ { avail=$2 }
        /^MemFree:/      { free=$2 }
        /^Buffers:/      { buf=$2 }
        /^Cached:/       { cached=$2 }
        END {
            if (avail > 0) print avail;
            else if (free + buf + cached > 0) print (free + buf + cached);
        }
    ' /proc/meminfo 2>/dev/null)

    case "$tmp_kb" in ''|*[!0-9]*) tmp_kb=0 ;; esac
    case "$mem_avail" in ''|*[!0-9]*) mem_avail=0 ;; esac

    if [ "$tmp_kb" -gt 0 ] && [ "$mem_avail" -gt 0 ]; then
        if [ "$tmp_kb" -lt "$mem_avail" ]; then
            echo "$tmp_kb"
        else
            echo "$mem_avail"
        fi
    elif [ "$tmp_kb" -gt 0 ]; then
        echo "$tmp_kb"
    elif [ "$mem_avail" -gt 0 ]; then
        echo "$mem_avail"
    else
        echo "16384"
    fi
}

check_debug_ram_ok() {
    local free_kb=$(get_free_tmp_ram_kb)
    local min_kb="${DEBUG_MIN_RAM_KB:-8192}"
    local total_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    local avail_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    local max_pct=$(printf '%s' "$(get_config_value "MAX_RAM_PCT" "80")" | tr -dc '0-9')
    max_pct=${max_pct:-80}
    if [ "${total_kb:-0}" -gt 0 ] && [ "${avail_kb:-0}" -gt 0 ] 2>/dev/null; then
        local used_pct=$(( ((total_kb - avail_kb) * 100) / total_kb ))
        if [ "$used_pct" -ge "$max_pct" ] 2>/dev/null; then
            return 1
        fi
    fi
    [ "$free_kb" -ge "$min_kb" ] 2>/dev/null
}

debug_trace() {
    is_debug_mode_active || return 0
    local msg="$*"
    [ -z "$msg" ] && return 0

    local tfile="${DEBUG_TRACE_FILE:-/tmp/wgopilot_debug.trace}"
    # Cap trace file at 512 KB (524288 bytes) to protect router RAM
    if [ -f "$tfile" ]; then
        local sz=$(wc -c < "$tfile" 2>/dev/null | tr -dc '0-9')
        if [ -n "$sz" ] && [ "$sz" -ge 524288 ] 2>/dev/null; then
            local _old_um=$(umask)
            umask 077
            tail -n 600 "$tfile" > "${tfile}.tmp" 2>/dev/null && chmod 600 "${tfile}.tmp" 2>/dev/null && mv "${tfile}.tmp" "$tfile" 2>/dev/null
            umask "$_old_um"
            echo "[$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)] [TRACE-ROTATED] Capped at 512 KB to protect RAM" >> "$tfile" 2>/dev/null
        fi
    else
        local _old_um=$(umask)
        umask 077
        : > "$tfile" 2>/dev/null
        chmod 600 "$tfile" 2>/dev/null
        umask "$_old_um"
    fi

    # Scrub any 44-char base64 WireGuard keys, tokens, URLs, emails, webhooks, salts, or positional secret CLI args
    local safe_msg=$(printf "%s" "$msg" | sed -E \
        -e 's![A-Za-z0-9+/]{42,43}==?![REDACTED-WG-KEY]!g' \
        -e 's!(https?://)[^[:space:]/@"'\'']+:[^[:space:]/@"'\'']+@!\1[REDACTED]@!g' \
        -e 's!(https?://api\.telegram\.org/bot)[0-9]+:[A-Za-z0-9_-]+!\1[REDACTED]!g' \
        -e 's!(https?://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/)[0-9]+/[A-Za-z0-9_-]+!\1[REDACTED]!g' \
        -e 's!([?&]([Tt]oken|[Aa]ccess_[Tt]oken|[Aa]uth|[Aa]uth_[Kk]ey|[Aa]pi_?[Kk]ey|[Ss]ecret|[Pp]ass(word)?|[Ss]ig(nature)?)=)[^&#[:space:]"'\'']+!\1[REDACTED]!g' \
        -e 's!([Aa]uthorization[[:space:]]*:[[:space:]]*([Bb]earer|[Bb]asic|[Tt]oken)[[:space:]]+|[Bb]earer[[:space:]]+)[A-Za-z0-9._~+/=-]{8,}!\1[REDACTED]!g' \
        -e 's!((^|[[:space:]]|SET_CONFIG:[[:space:]]*)([A-Za-z0-9_.-]*(TOKEN|KEY|PASS(WORD)?|SECRET|WEBHOOK|SALT|token|key|pass(word)?|secret|webhook|salt)|SERVER_ENDPOINT|NOTIFY_NTFY_SERVER|PEER_NOTIFY_NTFY_SERVER|PORT_FORWARD_[A-Za-z0-9_]*|DURESS_[A-Za-z0-9_]*|COVER_UNLOCK[A-Za-z0-9_]*)[[:space:]]*[:=][[:space:]]*)(['\''"][^'\''"]*['\''"]|[^[:space:]]+)!\1[REDACTED]!g' \
        -e 's!(--set[[:space:]]+[A-Za-z0-9_]*([Tt][Oo][Kk][Ee][Nn]|[Kk][Ee][Yy]|[Pp][Aa][Ss][Ss]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Ww][Ee][Bb][Hh][Oo][Oo][Kk]|[Ss][Aa][Ll][Tt]|SERVER_ENDPOINT|NOTIFY_NTFY_SERVER|PEER_NOTIFY_NTFY_SERVER|PORT_FORWARD_[A-Za-z0-9_]*|DURESS_[A-Za-z0-9_]*|COVER_UNLOCK[A-Za-z0-9_]*)[[:space:]]+)[^[:space:]]+!\1[REDACTED]!g' \
        -e 's!(fetch_credentials[[:space:]]+)[^[:space:]]+!\1[REDACTED]!g' \
        -e 's!(^|[^0-9A-Za-z_:])[0-9]{6,14}:[A-Za-z0-9_-]{30,}([^A-Za-z0-9_-]|$)!\1[REDACTED-TG-TOKEN]\2!g' \
        -e 's!(^|[^0-9A-Fa-f])[0-9A-Fa-f]{64}([^0-9A-Fa-f]|$)!\1[REDACTED-HEX-64]\2!g' \
        -e 's![A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}![REDACTED-EMAIL]!g' \
        -e 's!-----BEGIN ([A-Z0-9 ]*PRIVATE KEY|OpenVPN (Static key|tls-crypt-v2)[^-]*)-----![REDACTED-PEM-PRIVATE-KEY]!g')
    local ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "0000-00-00 00:00:00")
    local caller_name=$(basename "${0:-wgopilot}" 2>/dev/null)
    printf "[%s] [PID:%s] [%s] %s\n" "$ts" "$$" "$caller_name" "$safe_msg" >> "$tfile" 2>/dev/null
}

print_cli_debug_banner() {
    is_debug_mode_active || return 0
    echo "=========================================="
    echo " 🛠️  SUPPORT DEBUG TRACE: ACTIVE (ON)"
    echo " Reproduce issue, then: wgopilot debug stop"
    echo "=========================================="
}

# Auto-detect interface upon sourcing
INTERFACE=$(detect_interface)

# Automatic execution path trace on script entry when Support Debug Mode is active
if is_debug_mode_active && [ -z "${_WGOPILOT_PROC_TRACED:-}" ]; then
    _WGOPILOT_PROC_TRACED=1
    debug_trace "SCRIPT_ENTER: $(basename "${0:-wgopilot}") args=[$*]"
fi


