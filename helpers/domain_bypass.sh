#!/bin/sh
# ==============================================================================
# Helper: Domain & CIDR Split-Tunneling Bypass Manager
# ==============================================================================

if [ -z "${HELPERS_DIR:-}" ] || [ ! -f "${HELPERS_DIR}/common.sh" ]; then
    HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
    [ ! -f "${HELPERS_DIR}/common.sh" ] && [ -d "/usr/share/wgopilot/helpers" ] && HELPERS_DIR="/usr/share/wgopilot/helpers"
fi
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

DOMAINS_CONF="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
APP_CATALOG_FILE="${PATH_APP_CATALOG:-/etc/wgopilot/app_catalog.conf}"
BYPASS_PRESETS_FILE="${PATH_BYPASS_PRESETS:-/etc/wgopilot/bypass_presets.conf}"
NFT_BYPASS_FILE="${PATH_NFT_BYPASS:-/etc/nftables.d/90-wgopilot-bypass.nft}"

get_dnsmasq_conf_dirs() {
    mkdir -p "${DIR_DNSMASQ:-/tmp/dnsmasq.d}" 2>/dev/null
    local dirs="${DIR_DNSMASQ:-/tmp/dnsmasq.d}"
    local found=$(grep -hs '^conf-dir=' /var/etc/dnsmasq.conf* 2>/dev/null | cut -d= -f2)
    for d in $found; do
        [ -n "$d" ] && [ -d "$d" ] && dirs="${dirs} ${d}"
    done
    local pdirs=$(ps 2>/dev/null | grep '[d]nsmasq' | grep -oE -- '--conf-dir=[^ ]+' | cut -d= -f2)
    for d in $pdirs; do
        [ -n "$d" ] && [ -d "$d" ] && dirs="${dirs} ${d}"
    done
    for d in /tmp/dnsmasq.*.d /tmp/dnsmasq.d; do
        [ -d "$d" ] && dirs="${dirs} ${d}"
    done
    echo "$dirs" | tr ' ' '\n' | sort -u | grep -v '^$'
}

_dnsmasq_ver_has_cap() {
    local ver="$1" cap="$2"
    printf '%s\n' "$ver" | grep -qiE "(^|[[:space:]])${cap}([[:space:]]|$)" && \
        ! printf '%s\n' "$ver" | grep -qiE "(^|[[:space:]])no-${cap}([[:space:]]|$)"
}

check_dnsmasq_bypass_support() {
    local dm_ver fw_eng
    dm_ver=$(dnsmasq -v 2>/dev/null | head -n3)
    fw_eng=$(detect_fw_engine 2>/dev/null)
    if [ "$fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1 && _dnsmasq_ver_has_cap "$dm_ver" "nftset"; then
        echo "nftset"
        return 0
    elif _dnsmasq_ver_has_cap "$dm_ver" "ipset" && { command -v ipset >/dev/null 2>&1 || { [ "$fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1; }; }; then
        if [ "$fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1; then
            echo "nft_prepopulate"
        else
            echo "ipset"
        fi
        return 0
    fi
    return 1
}

validate_and_clean_domain() {
    local raw="$1"
    [ -z "$raw" ] && return 1
    local _nl='
'
    case "$raw" in
        *"${_nl}"*) return 1 ;;
    esac
    local clean
    clean=$(printf '%s' "$raw" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    case "$clean" in
        ""|*" "*|*"	"*) return 1 ;;
    esac
    printf '%s' "$clean" | grep -q '[[:space:]]' && return 1
    clean=$(printf '%s' "$clean" | tr 'A-Z' 'a-z' | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
    [ -z "$clean" ] && return 1
    [ "${#clean}" -gt 253 ] && return 1
    if printf '%s\n' "$clean" | grep -qE '^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$'; then
        printf '%s\n' "$clean"
        return 0
    fi
    return 1
}

validate_and_clean_cidr() {
    local raw="$1"
    local clean=$(printf '%s' "$raw" | tr -d '\r ' | awk '{print $1}')
    clean="${clean#http://}"
    clean="${clean#https://}"
    case "$clean" in
        */*)
            local ip="${clean%/*}"
            local mask="${clean#*/}"
            ;;
        *)
            local ip="$clean"
            local mask="32"
            ;;
    esac

    local o1 o2 o3 o4 _r
    case "$ip" in
        *.*.*.*)
            o1="${ip%%.*}"; _r="${ip#*.}"
            o2="${_r%%.*}"; _r="${_r#*.}"
            o3="${_r%%.*}"; o4="${_r#*.}"
            case "$o4" in *.*) return 1 ;; esac
            ;;
        *) return 1 ;;
    esac

    for oct in "$o1" "$o2" "$o3" "$o4"; do
        case "$oct" in
            ''|*[!0-9]*) return 1 ;;
        esac
        [ "$oct" -ge 0 ] 2>/dev/null && [ "$oct" -le 255 ] 2>/dev/null || return 1
    done

    case "$mask" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$mask" -ge 0 ] 2>/dev/null && [ "$mask" -le 32 ] 2>/dev/null || return 1

    echo "${o1}.${o2}.${o3}.${o4}/${mask}"
    return 0
}

aggregate_cidrs() {
    awk '
function ip2int(ip,    p, n, i) {
    n = split(ip, p, ".")
    if (n != 4) return -1
    for (i = 1; i <= 4; i++) {
        if (p[i] !~ /^[0-9]+$/ || p[i] + 0 < 0 || p[i] + 0 > 255) return -1
    }
    return ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4]
}

function int2ip(val,    o1, o2, o3, o4) {
    o4 = val % 256; val = int(val / 256)
    o3 = val % 256; val = int(val / 256)
    o2 = val % 256; val = int(val / 256)
    o1 = val % 256
    return o1 "." o2 "." o3 "." o4
}

function pow2(p,    res, i) {
    res = 1
    for (i = 0; i < p; i++) res *= 2
    return res
}

function parse_cidr(line,    parts, np, ip, mask, ip_val, size, start_val, end_val) {
    np = split(line, parts, "/")
    if (np > 2) return ""
    ip = parts[1]
    if (np == 2) {
        if (parts[2] !~ /^[0-9]+$/) return ""
        mask = parts[2] + 0
    } else {
        mask = 32
    }
    if (mask < 0 || mask > 32) return ""
    ip_val = ip2int(ip)
    if (ip_val < 0) return ""
    size = pow2(32 - mask)
    start_val = ip_val - (ip_val % size)
    end_val = start_val + size - 1
    return start_val ":" end_val ":" mask
}

{
    line = $0
    gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "", line)
    if (line == "" || substr(line, 1, 1) == "#") next
    res = parse_cidr(line)
    if (res != "") {
        count++
        items[count] = res
    }
}

END {
    if (count == 0) exit 0

    # Sort by start ASC, then end DESC (mask ASC)
    for (i = 1; i <= count; i++) {
        for (j = i + 1; j <= count; j++) {
            split(items[i], p1, ":")
            split(items[j], p2, ":")
            s1 = p1[1] + 0; e1 = p1[2] + 0
            s2 = p2[1] + 0; e2 = p2[2] + 0
            if (s2 < s1 || (s2 == s1 && e2 > e1)) {
                tmp = items[i]; items[i] = items[j]; items[j] = tmp
            }
        }
    }

    # Pass 1: Eliminate subsets & duplicates
    out_cnt = 0
    cur_start = -1
    cur_end = -1
    cur_mask = -1

    for (i = 1; i <= count; i++) {
        split(items[i], p, ":")
        s = p[1] + 0; e = p[2] + 0; m = p[3] + 0
        if (cur_start == -1) {
            cur_start = s; cur_end = e; cur_mask = m
        } else if (s <= cur_end) {
            # Subsumed or duplicate!
            if (e > cur_end) {
                cur_end = e
            }
        } else {
            out_cnt++
            out_s[out_cnt] = cur_start
            out_e[out_cnt] = cur_end
            out_m[out_cnt] = cur_mask
            cur_start = s; cur_end = e; cur_mask = m
        }
    }
    if (cur_start != -1) {
        out_cnt++
        out_s[out_cnt] = cur_start
        out_e[out_cnt] = cur_end
        out_m[out_cnt] = cur_mask
    }

    # Pass 2: Merge adjacent buddy blocks iteratively
    merged = 1
    while (merged && out_cnt > 1) {
        merged = 0
        new_cnt = 0
        for (i = 1; i <= out_cnt; i++) {
            if (i < out_cnt) {
                s1 = out_s[i]; m1 = out_m[i]; sz1 = pow2(32 - m1)
                s2 = out_s[i+1]; m2 = out_m[i+1]; sz2 = pow2(32 - m2)
                if (m1 == m2 && m1 > 0 && (s1 % (2 * sz1) == 0) && (s2 == s1 + sz1)) {
                    new_cnt++
                    out_s[new_cnt] = s1
                    out_m[new_cnt] = m1 - 1
                    out_e[new_cnt] = s1 + (2 * sz1) - 1
                    merged = 1
                    i++
                    continue
                }
            }
            new_cnt++
            out_s[new_cnt] = out_s[i]
            out_m[new_cnt] = out_m[i]
            out_e[new_cnt] = out_e[i]
        }
        out_cnt = new_cnt
    }

    for (i = 1; i <= out_cnt; i++) {
        print int2ip(out_s[i]) "/" out_m[i]
    }
}'
}

BYPASS_V4_CACHE="/tmp/wgopilot_bypass_v4.cache"
BYPASS_V6_CACHE="/tmp/wgopilot_bypass_v6.cache"

save_bypass_v4_cache() {
    local ips=""
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        ips=$(nft list set inet fw4 wan_bypass_v4 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | grep -v '^192\.0\.0\.' | sort -u)
    elif command -v ipset >/dev/null 2>&1; then
        ips=$(ipset list wan_bypass_v4 2>/dev/null | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/ {print $1}' | grep -v '^192\.0\.0\.' | sort -u)
    else
        return 0
    fi
    if [ -n "$ips" ]; then
        echo "$ips" > "$BYPASS_V4_CACHE" 2>/dev/null
    else
        rm -f "$BYPASS_V4_CACHE" 2>/dev/null
    fi
}

restore_bypass_v4_cache() {
    local _fw_eng
    _fw_eng=$(detect_fw_engine 2>/dev/null)
    if [ "$_fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        nft add set inet fw4 wan_bypass_v4 '{ type ipv4_addr; flags timeout; timeout 2h; }' 2>/dev/null
        if [ -s "$BYPASS_V4_CACHE" ]; then
            local elem_list
            elem_list=$(grep -v '^192\.0\.0\.' "$BYPASS_V4_CACHE" 2>/dev/null | grep -vE '^(1\.1\.1\.1|8\.8\.8\.8)$' | tr '\n' ',' | sed 's/,$//; s/,/, /g')
            if [ -n "$elem_list" ]; then
                nft add element inet fw4 wan_bypass_v4 "{ ${elem_list} }" 2>/dev/null || true
            fi
        fi
    elif command -v ipset >/dev/null 2>&1; then
        ipset create wan_bypass_v4 hash:ip timeout 300 2>/dev/null || true
        if [ -s "$BYPASS_V4_CACHE" ]; then
            local _rip
            while IFS= read -r _rip || [ -n "$_rip" ]; do
                case "$_rip" in ""|192.0.0.*) continue ;; esac
                ipset add wan_bypass_v4 "$_rip" -exist 2>/dev/null || ipset add wan_bypass_v4 "$_rip" 2>/dev/null || true
            done < "$BYPASS_V4_CACHE"
        fi
    else
        return 0
    fi
    # Also restore CIDRs from DOMAINS_CONF if present
    if [ -s "$DOMAINS_CONF" ]; then
        local tmp_c="/tmp/wgopilot_cidrs_restore.$$.tmp"
        > "$tmp_c"
        while read -r entry || [ -n "$entry" ]; do
            [ -z "$entry" ] && continue
            case "$entry" in \#*) continue ;; esac
            local cc=$(validate_and_clean_cidr "$entry")
            [ -n "$cc" ] && echo "$cc" >> "$tmp_c"
        done < "$DOMAINS_CONF"
        [ -s "$tmp_c" ] && apply_aggregated_cidrs "$tmp_c"
        rm -f "$tmp_c"
    fi
    if [ ! -s "$BYPASS_V4_CACHE" ] && [ -s "$DOMAINS_CONF" ]; then
        if grep -qv '^[[:space:]]*#' "$DOMAINS_CONF" 2>/dev/null; then
            prepopulate_bypass_domains </dev/null >/dev/null 2>&1
        fi
    fi
}

prepopulate_bypass_domains() {
    [ -f "$DOMAINS_CONF" ] || return 0
    (
        (
            trap - EXIT INT TERM
            local _pb_lock="/tmp/wgopilot_prepop.lock.d" _pb_pid="" _pb_age="" _pb_now="" _pb_mt="" _pb_u=""
            _pb_u=$(umask)
            umask 077
            if ! mkdir "$_pb_lock" 2>/dev/null; then
                if [ -f "${_pb_lock}/pid" ]; then
                    read -r _pb_pid < "${_pb_lock}/pid" 2>/dev/null || true
                    _pb_pid=$(printf '%s' "$_pb_pid" | tr -dc '0-9')
                    if [ -n "$_pb_pid" ] && ! kill -0 "$_pb_pid" 2>/dev/null; then
                        rm -rf "$_pb_lock" 2>/dev/null
                    fi
                fi
                if [ -d "$_pb_lock" ]; then
                    _pb_now=$(date +%s 2>/dev/null | tr -dc '0-9')
                    _pb_mt=$(date -r "$_pb_lock" +%s 2>/dev/null | tr -dc '0-9')
                    if [ -n "$_pb_now" ] && [ -n "$_pb_mt" ] && [ "$_pb_now" -ge "$_pb_mt" ] 2>/dev/null; then
                        _pb_age=$((_pb_now - _pb_mt))
                        [ "$_pb_age" -ge 60 ] 2>/dev/null && rm -rf "$_pb_lock" 2>/dev/null
                    fi
                fi
                if ! mkdir "$_pb_lock" 2>/dev/null; then
                    umask "$_pb_u"
                    exit 0
                fi
            fi
            printf '%s\n' "$$" > "${_pb_lock}/pid" 2>/dev/null || true
            umask "$_pb_u"
            trap 'rm -rf "/tmp/wgopilot_prepop.lock.d" 2>/dev/null' EXIT INT TERM
            local _pb_fw _pb_v6 _pb_v4_list="" _pb_v6_list=""
        _pb_fw=$(detect_fw_engine 2>/dev/null)
        _pb_v6=$(get_config_value "IPV6_MODE" "block" 2>/dev/null)
        [ -z "$_pb_v6" ] && _pb_v6=$(get_ipv6_mode 2>/dev/null)
        while read -r entry; do
            [ -z "$entry" ] && continue
            case "$entry" in \#*|*/*) continue ;; esac
            local d=$(validate_and_clean_domain "$entry")
            [ -z "$d" ] && continue
            local _ns_out="" _d_ips="" _pb_try=0
            while [ "$_pb_try" -lt 3 ]; do
                _ns_out=$(run_with_timeout 3 nslookup "$d" 127.0.0.1 2>/dev/null || true)
                _d_ips=$(printf '%s\n' "$_ns_out" | _extract_nslookup_ipv4 "127.0.0.1" 1)
                [ -n "$_d_ips" ] && break
                _pb_try=$((_pb_try + 1))
                [ "$_pb_try" -lt 3 ] && sleep 1
            done
            if [ -z "$_d_ips" ]; then
                _ns_out=$(run_with_timeout 3 nslookup "$d" 1.1.1.1 2>/dev/null || true)
                _d_ips=$(printf '%s\n' "$_ns_out" | _extract_nslookup_ipv4 "1.1.1.1" 1)
            fi
            if [ "$_pb_fw" = "fw4" ] && command -v nft >/dev/null 2>&1; then
                local _dip
                for _dip in $_d_ips; do
                    case "$_dip" in
                        ""|127.*|0.0.0.0|192.0.0.*|1.1.1.1|8.8.8.8) continue ;;
                    esac
                    case " $_pb_v4_list " in
                        *" ${_dip} "*) ;;
                        *) _pb_v4_list="${_pb_v4_list:+${_pb_v4_list} }${_dip}" ;;
                    esac
                done
                if [ "$_pb_v6" = "native" ] && [ -n "$_ns_out" ]; then
                    local _d_ip6s _dip6
                    _d_ip6s=$(printf '%s\n' "$_ns_out" | awk '
                        BEGIN { in_ans = 0 }
                        /^[ \t]*Server:/ { in_ans = 0; next }
                        /^[ \t]*Name:/ { in_ans = 1; next }
                        in_ans && /^[ \t]*Address([ \t]*:|[ \t]+[0-9]+:)/ {
                            sub(/^[^:]*:[ \t]*/, "")
                            split($0, tok, /[ \t]+/)
                            if (tok[1] ~ /^[0-9a-fA-F:]+$/ && index(tok[1], ":") > 0) print tok[1]
                        }
                    ')
                    for _dip6 in $_d_ip6s; do
                        is_valid_ipv6 "$_dip6" || continue
                        case "$_dip6" in
                            ::|::1|fe80:*) continue ;;
                        esac
                        case " $_pb_v6_list " in
                            *" ${_dip6} "*) ;;
                            *) _pb_v6_list="${_pb_v6_list:+${_pb_v6_list} }${_dip6}" ;;
                        esac
                    done
                fi
            fi
            if [ "$d" = "googleapis.com" ] || [ "$d" = "daily-cloudcode-pa.googleapis.com" ]; then
                for gd in "daily-cloudcode-pa.googleapis.com" "generativelanguage.googleapis.com" "oauth2.googleapis.com" "accounts.google.com" "www.googleapis.com" "antigravity-unleash.goog"; do
                    local g_ips=$(run_with_timeout 3 nslookup "$gd" 1.1.1.1 2>/dev/null | _extract_nslookup_ipv4 "1.1.1.1" 1 | grep -v '^192\.0\.0\.' | grep -v '^127\.')
                    [ -z "$g_ips" ] && g_ips=$(run_with_timeout 3 nslookup "$gd" 127.0.0.1 2>/dev/null | _extract_nslookup_ipv4 "127.0.0.1" 1 | grep -v '^192\.0\.0\.' | grep -v '^127\.')
                    for gip in $g_ips; do
                        local g_sub="${gip%.*}.0/24"
                        if [ "$_pb_fw" = "fw4" ] && command -v nft >/dev/null 2>&1; then
                            nft add element inet fw4 wan_bypass_cidrs "{ ${g_sub} }" 2>/dev/null || true
                        elif command -v ipset >/dev/null 2>&1; then
                            ipset add wan_bypass_cidrs "$g_sub" -exist 2>/dev/null || ipset add wan_bypass_cidrs "$g_sub" 2>/dev/null || true
                        fi
                    done
                done
            fi
        done < "$DOMAINS_CONF"
        if [ "$_pb_fw" = "fw4" ] && command -v nft >/dev/null 2>&1; then
            if [ -n "$_pb_v4_list" ]; then
                local _v4_csv="" _e4
                for _e4 in $_pb_v4_list; do
                    _v4_csv="${_v4_csv:+${_v4_csv}, }${_e4}"
                done
                if [ -n "$_v4_csv" ]; then
                    nft add element inet fw4 wan_bypass_v4 "{ ${_v4_csv} }" 2>/dev/null || {
                        for _e4 in $_pb_v4_list; do
                            nft add element inet fw4 wan_bypass_v4 "{ ${_e4} }" 2>/dev/null || true
                        done
                    }
                fi
            fi
            if [ -n "$_pb_v6_list" ] && [ "$_pb_v6" = "native" ]; then
                local _v6_csv="" _e6
                for _e6 in $_pb_v6_list; do
                    _v6_csv="${_v6_csv:+${_v6_csv}, }${_e6}"
                done
                if [ -n "$_v6_csv" ]; then
                    nft add element inet fw4 wan_bypass_v6 "{ ${_v6_csv} }" 2>/dev/null || {
                        for _e6 in $_pb_v6_list; do
                            nft add element inet fw4 wan_bypass_v6 "{ ${_e6} }" 2>/dev/null || true
                        done
                    }
                fi
            fi
        fi
            save_bypass_v4_cache
        ) </dev/null >/dev/null 2>&1 &
    )
}

flush_bypass_cache() {
    local verbose="${1:-1}"

    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        if nft list set inet fw4 wan_bypass_v4 >/dev/null 2>&1; then
            nft flush set inet fw4 wan_bypass_v4 2>/dev/null
        fi
    elif command -v ipset >/dev/null 2>&1; then
        if ipset list wan_bypass_v4 >/dev/null 2>&1; then
            ipset flush wan_bypass_v4 2>/dev/null
        fi
    fi

    # Flush Dnsmasq internal DNS cache
    killall -HUP dnsmasq 2>/dev/null
    prepopulate_bypass_domains

    if [ "$verbose" = "1" ]; then
        hr
        echo "      🔄  BYPASS CACHE FLUSHED  🔄        "
        hr
        echo "• Stale wan_bypass_v4 IPs cleared"
        echo "• Dnsmasq DNS cache cleared (SIGHUP sent)"
        echo "• Active domains re-populated"
        hr
    fi
    return 0
}

discover_service_domains() {
    local raw="$1"
    local norm=$(printf '%s' "$raw" | tr -d '\r\n' | tr 'A-Z' 'a-z' | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||' -e 's|^www\.||' -e 's|[+_ -]||g' | tr -cd 'a-z0-9._-')
    [ -z "$norm" ] && return 1
    local norm_nodot=$(printf '%s' "$norm" | sed -E -e 's/\.(com|net|org|io|tv|co|ai|gg|app|us|uk)$//' -e 's/\.//g' | tr -cd 'a-z0-9_-')
    [ -z "$norm_nodot" ] && norm_nodot=$(printf '%s' "$norm" | tr -cd 'a-z0-9_-')
    [ -z "$norm_nodot" ] && return 1

    DISC_APP="$norm_nodot"
    DISC_SOURCE=""
    DISC_LEARNED_SAVED=0
    local found=""

    # 1. Persistent Self-Learning & User App Catalog (/etc/wgopilot/app_catalog.conf)
    if [ -s "$APP_CATALOG_FILE" ]; then
        found=$(awk -F'|' -v k1="$norm" -v k2="$norm_nodot" '
            $1 == k1 || $1 == k2 { res = $2 }
            END { if (res != "") print res }
        ' "$APP_CATALOG_FILE" 2>/dev/null)
        if [ -n "$found" ]; then
            DISC_SOURCE="learned_catalog"
            echo "$found"
            return 0
        fi
    fi

    # 2. Check User-Customized 1-Click Presets (/etc/wgopilot/bypass_presets.conf)
    if [ -s "$BYPASS_PRESETS_FILE" ]; then
        found=$(awk -F'|' -v k1="$norm" -v k2="$norm_nodot" '
            $1 == k1 || $1 == k2 { res = $4 }
            END { if (res != "") print res }
        ' "$BYPASS_PRESETS_FILE" 2>/dev/null)
    fi

    # 3. High-Speed Built-in Curated Catalog (instant & offline)
    if [ -z "$found" ]; then
        local _q=""
        for _q in "$norm" "$norm_nodot"; do
            case "$_q" in
                pluto|plutotv)
                    found="pluto.tv plutotv.net"
                    ;;
                peacock|peacocktv)
                    found="peacocktv.com peacock.com"
                    ;;
                paramount|paramountplus)
                    found="paramountplus.com cbsi.com cbsaavideo.com cbsivideo.com paramount.com"
                    ;;
                max|hbo|hbomax)
                    found="max.com hbomax.com hbo.com warnermediacdn.com"
                    ;;
                disney|disneyplus)
                    found="disneyplus.com bamgrid.com dssott.com disney-plus.net"
                    ;;
                hulu)
                    found="hulu.com hulustream.com"
                    ;;
                netflix)
                    found="netflix.com nflxvideo.net nflximg.net nflxext.com netflixdnstest0.com"
                    ;;
                prime|primevideo|amazonvideo|firetv|firestick)
                    found="primevideo.com amazonvideo.com aiv-cdn.net aiv-delivery.net atv-ps.amazon.com firetvcaptiveportal.com dp-gw-na.amazon.com mas-ext.amazon.com"
                    ;;
                tubi|tubitv)
                    found="tubitv.com tubi.io tubi.video adrise.tv"
                    ;;
                fast|fasttv)
                    found="tubitv.com tubi.io tubi.video adrise.tv pluto.tv plutotv.net"
                    ;;
                crunchyroll|funimation)
                    found="crunchyroll.com vrv.co funimation.com"
                    ;;
                sling|slingtv)
                    found="sling.com slinginternational.com"
                    ;;
                fubo|fubotv)
                    found="fubo.tv fubotv.com"
                    ;;
                roku|therokuchannel)
                    found="roku.com rokutime.com therokuchannel.roku.com"
                    ;;
                plex)
                    found="plex.tv plex.direct"
                    ;;
                espn|espnplus)
                    found="espn.com espncdn.com watchespn.com"
                    ;;
                appletv|appletvplus)
                    found="tv.apple.com apple-dns.net"
                    ;;
                youtube|yt|youtubetv)
                    found="youtube.com googlevideo.com ytimg.com youtu.be"
                    ;;
                twitch)
                    found="twitch.tv ttvnw.net jtvnw.net"
                    ;;
                spotify)
                    found="spotify.com scdn.co spotifycdn.com"
                    ;;
                pandora)
                    found="pandora.com p-cdn.us"
                    ;;
                bbc|iplayer|bbciplayer)
                    found="bbc.co.uk bbci.co.uk"
                    ;;
                discovery|discoveryplus)
                    found="discoveryplus.com"
                    ;;
                starz)
                    found="starz.com"
                    ;;
                showtime)
                    found="sho.com showtime.com"
                    ;;
                vudu|fandango|fandangoathome)
                    found="vudu.com fandango.com"
                    ;;
                cw|cwtv)
                    found="cwtv.com"
                    ;;
                fox|foxsports)
                    found="fox.com foxsports.com foxnews.com"
                    ;;
                directv|directvstream)
                    found="directv.com att.com"
                    ;;
                philo)
                    found="philo.com"
                    ;;
                britbox)
                    found="britbox.com"
                    ;;
                acorn|acorntv)
                    found="acorn.tv"
                    ;;
                dazn)
                    found="dazn.com dazn-api.com"
                    ;;
                mlb|mlbtv)
                    found="mlb.com mlbstatic.com bamgrid.com"
                    ;;
                nba|nbatv)
                    found="nba.com cdn.nba.com"
                    ;;
                nfl|nflplus)
                    found="nfl.com"
                    ;;
                nhl|nhltv)
                    found="nhl.com"
                    ;;
                steam|valve)
                    found="steampowered.com steamcommunity.com steamstatic.com steamcontent.com"
                    ;;
                xbox|xboxlive)
                    found="xbox.com xboxlive.com live.com"
                    ;;
                playstation|psn)
                    found="playstation.com playstation.net sonyentertainmentnetwork.com"
                    ;;
                nintendo)
                    found="nintendo.com nintendo.net"
                    ;;
                discord)
                    found="discord.com discord.gg discordapp.com discordapp.net"
                    ;;
                zoom)
                    found="zoom.us zoom.com"
                    ;;
                teams|msteams)
                    found="teams.microsoft.com skype.com"
                    ;;
                slack)
                    found="slack.com slack-edge.com"
                    ;;
                whatsapp)
                    found="whatsapp.com whatsapp.net"
                    ;;
                telegram)
                    found="telegram.org t.me"
                    ;;
                signal)
                    found="signal.org whispersystems.org"
                    ;;
                tiktok)
                    found="tiktok.com tiktokv.com tiktokcdn.com"
                    ;;
                reddit)
                    found="reddit.com redd.it redditmedia.com redditstatic.com"
                    ;;
                ai|antigravity|gemini|googleai|claude|chatgpt|openai)
                    found="googleapis.com daily-cloudcode-pa.googleapis.com antigravity-unleash.goog antigravity.google googleusercontent.com gstatic.com accounts.google.com gemini.google.com dl.google.com openai.com chatgpt.com claude.ai anthropic.com"
                    ;;
                banking|bank|chase|bofa|wellsfargo|citi|capitalone)
                    found="chase.com bankofamerica.com wellsfargo.com capitalone.com citi.com americanexpress.com"
                    ;;
            esac
            [ -n "$found" ] && break
        done
    fi

    if [ -n "$found" ]; then
        DISC_SOURCE="builtin_catalog"
        echo "$found"
        return 0
    fi

    # 4. Live Online Community Lookup (v2fly repository) + Auto-Save to Persistent Catalog
    local remote_raw=""
    local matched_try=""
    for try_name in "$norm_nodot" "$norm" "${norm_nodot}tv" "${norm_nodot%tv}" "${norm_nodot%plus}"; do
        case "$try_name" in ''|*[!a-z0-9._-]*|*..*) continue ;; esac
        remote_raw=$(uclient-fetch --timeout=3 -q -O - "https://raw.githubusercontent.com/v2fly/domain-list-community/master/data/${try_name}" 2>/dev/null)
        if [ -n "$remote_raw" ]; then
            matched_try="$try_name"
            break
        fi
    done

    if [ -n "$remote_raw" ]; then
        local remote_domains=$(echo "$remote_raw" | grep -v '^[[:space:]]*#' | sed -e 's/[[:space:]]*#.*$//' | awk '{print $1}' | sed -e 's/^full://' -e 's/^domain://' -e 's/@.*//' | grep -vE '^(include|regexp|keyword):' | tr -d '\r ' | grep -E '^([a-z0-9]+(-[a-z0-9]+)*\.)+[a-z]{2,}$' | head -n 20 | tr '\n' ' ' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        if [ -n "$remote_domains" ]; then
            local save_key
            save_key=$(printf '%s' "${norm_nodot:-$matched_try}" | tr -cd 'a-z0-9_-')
            if [ -n "$save_key" ] && acquire_file_lock "app_catalog" 5; then
                mkdir -p "$(dirname "$APP_CATALOG_FILE")" 2>/dev/null
                local tmp_cat="${APP_CATALOG_FILE}.tmp.$$" _ac_u
                _ac_u=$(umask)
                umask 077
                if [ -f "$APP_CATALOG_FILE" ]; then
                    awk -F'|' -v k="$save_key" '$1 != k' "$APP_CATALOG_FILE" > "$tmp_cat" 2>/dev/null || : > "$tmp_cat"
                else
                    : > "$tmp_cat"
                fi
                printf '%s|%s\n' "$save_key" "$remote_domains" >> "$tmp_cat"
                chmod 600 "$tmp_cat" 2>/dev/null || true
                mv -f "$tmp_cat" "$APP_CATALOG_FILE" 2>/dev/null || rm -f "$tmp_cat" 2>/dev/null
                umask "$_ac_u"
                release_file_lock "app_catalog"
                DISC_LEARNED_SAVED=1
            fi
            DISC_SOURCE="online_learned"
            echo "$remote_domains"
            return 0
        fi
    fi

    return 1
}

discover_service_domains_json() {
    local raw_q="$1"
    local doms=""
    DISC_SOURCE=""
    DISC_APP=""
    DISC_LEARNED_SAVED=0
    local norm_q=$(printf '%s' "$raw_q" | tr -d '\r\n' | tr 'A-Z' 'a-z' | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||' -e 's|^www\.||' -e 's|[+_ -]||g' | tr -cd 'a-z0-9._-')
    local norm_nodot=$(printf '%s' "$norm_q" | sed -E -e 's/\.(com|net|org|io|tv|co|ai|gg|app|us|uk)$//' -e 's/\.//g' | tr -cd 'a-z0-9_-')
    [ -z "$norm_nodot" ] && norm_nodot="$norm_q"
    if [ -z "$norm_q" ]; then
        echo '{"status":"error","message":"Please enter an application or service name (e.g. tubi, plutotv, peacock, plex, steam)."}'
        return 1
    fi
    local tmp_disc="/tmp/wgp_disc_$$.txt"
    if discover_service_domains "$raw_q" > "$tmp_disc"; then
        doms=$(cat "$tmp_disc" 2>/dev/null | tr '\n' ' ' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        rm -f "$tmp_disc"
    else
        rm -f "$tmp_disc"
        printf '{"status":"error","query":"%s","message":"No known domain list found for '\''%s'\''. Try entering its domain directly (e.g. %s.com) or create a custom 1-Click Preset."}\n' \
            "$(jesc "$raw_q")" "$(jesc "$raw_q")" "$(jesc "$norm_nodot")"
        return 1
    fi
    printf '{"status":"ok","query":"%s","app":"%s","source":"%s","learned_saved":%s,"domains":[' \
        "$(jesc "$raw_q")" "$(jesc "${DISC_APP:-$norm_nodot}")" "$(jesc "${DISC_SOURCE:-builtin_catalog}")" "$(jb "${DISC_LEARNED_SAVED:-0}")"
    local first=1 d
    for d in $doms; do
        [ -z "$d" ] && continue
        [ $first -eq 0 ] && printf ','
        first=0
        printf '"%s"' "$(jesc "$d")"
    done
    printf '],"already_bypassed":['
    first=1
    if [ -s "$DOMAINS_CONF" ]; then
        for d in $doms; do
            [ -z "$d" ] && continue
            if grep -q -F -x "$d" "$DOMAINS_CONF" 2>/dev/null; then
                [ $first -eq 0 ] && printf ','
                first=0
                printf '"%s"' "$(jesc "$d")"
            fi
        done
    fi
    printf ']}\n'
    return 0
}

_db_is_valid_ipv4_or_cidr() {
    if command -v is_valid_ipv4_or_cidr >/dev/null 2>&1; then
        is_valid_ipv4_or_cidr "$1"
        return $?
    fi
    case "$1" in
        ''|*[!0-9./]*|*/*/*) return 1 ;;
        */*)
            local _ip="${1%/*}" _mask="${1#*/}"
            [ -n "$_mask" ] || return 1
            case "$_mask" in *[!0-9]*) return 1 ;; esac
            [ "$_mask" -ge 0 ] && [ "$_mask" -le 32 ] 2>/dev/null || return 1
            printf '%s\n' "$_ip" | awk -F. 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i < 0 || $i > 255) exit 1 }'
            ;;
        *)
            printf '%s\n' "$1" | awk -F. 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i < 0 || $i > 255) exit 1 }'
            ;;
    esac
}

_domain_bypass_has_active() {
    if [ -s "$DOMAINS_CONF" ] && grep -qvE '^[[:space:]]*(#|$)' "$DOMAINS_CONF" 2>/dev/null; then
        return 0
    fi
    local _dom_c=""
    _dom_c=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off" 2>/dev/null)
    case "$_dom_c" in
        ""|off|0|false|none) ;;
        *) return 0 ;;
    esac
    [ -s /tmp/dnsmasq.d/wgopilot_domestic.conf ] && return 0
    return 1
}

_ensure_domain_bypass_uci_rule() {
    local pbr_mark="${1:-${PBR_FWMARK:-0x100}}"
    command -v uci >/dev/null 2>&1 || return 0
    local _fw_lan_z _fw_wan_z
    _fw_lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    [ -z "$_fw_lan_z" ] && _fw_lan_z="lan"
    _fw_wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    [ -z "$_fw_wan_z" ] && _fw_wan_z="wan"
    if [ "$(uci -q get firewall.wgopilot_domain_bypass_allow 2>/dev/null)" != "rule" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.name 2>/dev/null)" != "VPN-Domain-Bypass-Allow" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.src 2>/dev/null)" != "$_fw_lan_z" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.dest 2>/dev/null)" != "$_fw_wan_z" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.mark 2>/dev/null)" != "$pbr_mark" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.proto 2>/dev/null)" != "all" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.target 2>/dev/null)" != "ACCEPT" ] || \
       [ "$(uci -q get firewall.wgopilot_domain_bypass_allow.enabled 2>/dev/null)" = "0" ]; then
        uci set firewall.wgopilot_domain_bypass_allow='rule' 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.name='VPN-Domain-Bypass-Allow' 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.src="$_fw_lan_z" 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.dest="$_fw_wan_z" 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.mark="$pbr_mark" 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.proto='all' 2>/dev/null
        uci set firewall.wgopilot_domain_bypass_allow.target='ACCEPT' 2>/dev/null
        uci -q delete firewall.wgopilot_domain_bypass_allow.enabled 2>/dev/null || true
        if command -v uci_commit_if_changed >/dev/null 2>&1; then
            uci_commit_if_changed firewall >/dev/null 2>&1
        elif [ -n "$(uci -q changes firewall 2>/dev/null)" ]; then
            uci commit firewall 2>/dev/null
        fi
        _CACHED_UCI_FW_LOADED=0
        _CACHED_UCI_FIREWALL=""
    fi
}

teardown_domain_bypass_firewall() {
    local pbr_mark="${PBR_FWMARK:-0x100}"
    local _fw_lan_z _fw_wan_z
    _fw_lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    [ -z "$_fw_lan_z" ] && _fw_lan_z="lan"
    _fw_wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    [ -z "$_fw_wan_z" ] && _fw_wan_z="wan"

    if command -v uci >/dev/null 2>&1 && uci -q get firewall.wgopilot_domain_bypass_allow >/dev/null 2>&1; then
        uci -q delete firewall.wgopilot_domain_bypass_allow 2>/dev/null || true
        if command -v uci_commit_if_changed >/dev/null 2>&1; then
            uci_commit_if_changed firewall >/dev/null 2>&1
        elif [ -n "$(uci -q changes firewall 2>/dev/null)" ]; then
            uci commit firewall 2>/dev/null
        fi
        _CACHED_UCI_FW_LOADED=0
        _CACHED_UCI_FIREWALL=""
    fi

    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        local _ch _h
        for _ch in "forward_${_fw_lan_z}" "forward_lan"; do
            for _h in $(nft -a list chain inet fw4 "$_ch" 2>/dev/null | awk '/VPN-Domain-Bypass-Allow/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}'); do
                [ -n "$_h" ] && nft delete rule inet fw4 "$_ch" handle "$_h" 2>/dev/null || true
            done
            [ "$_fw_lan_z" = "lan" ] && break
        done
        if nft list chain inet fw4 wgopilot_bypass_forward >/dev/null 2>&1; then
            nft flush chain inet fw4 wgopilot_bypass_forward 2>/dev/null || true
            nft delete chain inet fw4 wgopilot_bypass_forward 2>/dev/null || true
        fi
        for _mch in wgopilot_mangle_prerouting wgopilot_mangle_output; do
            if nft list chain inet fw4 "$_mch" >/dev/null 2>&1; then
                nft flush chain inet fw4 "$_mch" 2>/dev/null || true
                nft delete chain inet fw4 "$_mch" 2>/dev/null || true
            fi
        done
    fi

    if command -v iptables >/dev/null 2>&1 && [ "$(detect_fw_engine 2>/dev/null)" != "fw4" ]; then
        local _td_lan_dev="" _ret_st="/tmp/wgopilot_mangle_ret.state" _rs_ip=""
        _td_lan_dev=$(detect_lan_dev 2>/dev/null)
        [ -z "$_td_lan_dev" ] && _td_lan_dev="br-lan"
        if [ -s "$_ret_st" ]; then
            while IFS= read -r _rs_ip || [ -n "$_rs_ip" ]; do
                [ -n "$_rs_ip" ] && _fw_ipt_del_all iptables mangle PREROUTING -s "$_rs_ip" -j RETURN
            done < "$_ret_st"
            rm -f "$_ret_st" 2>/dev/null
        fi
        _fw_ipt_del_all iptables filter FORWARD -m mark --mark "$pbr_mark" -j ACCEPT
        _fw_ipt_del_all iptables filter "zone_${_fw_lan_z}_forward" -m mark --mark "$pbr_mark" -j ACCEPT
        _fw_ipt_del_all iptables filter "zone_${_fw_lan_z}_forward" -m mark --mark "$pbr_mark" -m comment --comment "!fw3: VPN-Domain-Bypass-Allow" -j "zone_${_fw_wan_z}_dest_ACCEPT"
        _fw_ipt_del_all iptables nat PREROUTING -i "$_td_lan_dev" -p udp --dport 53 -j REDIRECT --to-ports 53
        _fw_ipt_del_all iptables nat PREROUTING -i "$_td_lan_dev" -p tcp --dport 53 -j REDIRECT --to-ports 53
        for _m_ch in PREROUTING OUTPUT; do
            _fw_ipt_del_all iptables mangle "$_m_ch" -m connmark --mark "$pbr_mark" -j CONNMARK --restore-mark
            _fw_ipt_del_all iptables mangle "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_v4 dst -j MARK --set-mark "$pbr_mark"
            _fw_ipt_del_all iptables mangle "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_cidrs dst -j MARK --set-mark "$pbr_mark"
            _fw_ipt_del_all iptables mangle "$_m_ch" -m set --match-set wan_bypass_v4 dst -j MARK --set-mark "$pbr_mark"
            _fw_ipt_del_all iptables mangle "$_m_ch" -m set --match-set wan_bypass_cidrs dst -j MARK --set-mark "$pbr_mark"
            _fw_ipt_del_all iptables mangle "$_m_ch" -m mark --mark "$pbr_mark" -j CONNMARK --save-mark
        done
    fi
}

clear_all_bypass_rules() {
    local _mode="${1:-}"
    if acquire_file_lock "domains" 5; then
        rm -f "$DOMAINS_CONF" "$BYPASS_V4_CACHE" "$BYPASS_V6_CACHE" 2>/dev/null
        command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$DOMAINS_CONF" >/dev/null 2>&1 || true
        release_file_lock "domains"
    else
        command -v logger >/dev/null 2>&1 && logger -t wgopilot -p user.warn "clear_all_bypass_rules: skipped deleting $DOMAINS_CONF (domains lock timeout)" 2>/dev/null || true
        return 1
    fi
    local _dom_c=""
    _dom_c=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off" 2>/dev/null)
    local _keep_domestic=0
    case "$_dom_c" in
        ""|off|0|false|none) ;;
        *) _keep_domestic=1 ;;
    esac
    [ -s /tmp/dnsmasq.d/wgopilot_domestic.conf ] && _keep_domestic=1
    if [ "$_keep_domestic" -eq 0 ]; then
        rm -f "$NFT_BYPASS_FILE" 2>/dev/null
        teardown_domain_bypass_firewall >/dev/null 2>&1 || true
    fi
    for cdir in $(get_dnsmasq_conf_dirs); do
        rm -f "${cdir}/wgopilot_bypass.conf" 2>/dev/null
    done
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        if [ "$_keep_domestic" -eq 0 ]; then
            nft flush set inet fw4 wan_bypass_v4 2>/dev/null
            nft flush set inet fw4 wan_bypass_v6 2>/dev/null
        fi
        nft flush set inet fw4 wan_bypass_cidrs 2>/dev/null
        if [ "$_keep_domestic" -eq 1 ]; then
            setup_domain_routing >/dev/null 2>&1 || true
        elif [ "$_mode" != "--no-reload" ]; then
            commit_firewall >/dev/null 2>&1
        fi
    elif command -v ipset >/dev/null 2>&1; then
        if [ "$_keep_domestic" -eq 0 ]; then
            ipset flush wan_bypass_v4 2>/dev/null
        fi
        ipset flush wan_bypass_cidrs 2>/dev/null
        if [ "$_keep_domestic" -eq 1 ]; then
            setup_domain_routing >/dev/null 2>&1 || true
        elif [ "$_mode" != "--no-reload" ]; then
            commit_firewall >/dev/null 2>&1
        fi
    fi
    /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
}

_db_resolve_client_mac() {
    local _dip="${1%/32}" _mac=""
    case "$_dip" in
        ""|*/*|*:*) return 1 ;;
    esac
    if [ -s /tmp/dhcp.leases ]; then
        _mac=$(awk -v ip="$_dip" '$3 == ip { print tolower($2); exit }' /tmp/dhcp.leases 2>/dev/null)
    fi
    if [ -z "$_mac" ] && command -v ip >/dev/null 2>&1; then
        _mac=$(ip neigh show "$_dip" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="lladdr") { print tolower($(i+1)); exit }}')
    fi
    case "$_mac" in
        00:00:00:00:00:00|ff:ff:ff:ff:ff:ff) return 1 ;;
        [0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f]:[0-9a-f][0-9a-f])
            printf '%s\n' "$_mac"
            return 0
            ;;
    esac
    return 1
}

setup_domain_routing() {
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_prio="${PBR_PRIORITY:-900}"
    local pbr_mark="${PBR_FWMARK:-0x100}"
    local ipv6_mode=$(get_config_value "IPV6_MODE" "block" 2>/dev/null)
    [ -z "$ipv6_mode" ] && ipv6_mode=$(get_ipv6_mode 2>/dev/null)

    if command -v sync_good_shadow_file >/dev/null 2>&1; then
        local _sf
        for _sf in \
            "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}" \
            "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" \
            "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" \
            "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" \
            "${PATH_LINKS_CONF:-/etc/wgopilot_links.conf}"; do
            [ -f "$_sf" ] && sync_good_shadow_file "$_sf" >/dev/null 2>&1 || true
        done
    fi

    # Ensure PBR table has default WAN route
    ensure_pbr_table_100

    # Setup nftables set or ipset
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        mkdir -p "$(dirname "$NFT_BYPASS_FILE")" 2>/dev/null
        local no_bypass_saddrs="" _nbs="" _raw_nbs=""
        local _b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
        local _s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
        if [ -s "$_b_conf" ] || [ -s "$_s_conf" ]; then
            _raw_nbs=$(sed 's/#.*//' "$_b_conf" "$_s_conf" 2>/dev/null | awk 'NF {print $1}' | sort -u)
            for _nbs in $_raw_nbs; do
                _db_is_valid_ipv4_or_cidr "$_nbs" || continue
                no_bypass_saddrs="${no_bypass_saddrs:+${no_bypass_saddrs} }${_nbs}"
            done
        fi
        local no_bypass_macs="" _nbm="" _nb_state_sig=""
        if [ -n "$no_bypass_saddrs" ]; then
            local _wb_macs=" " _d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" _wb_ip _wb_mac _wb_r
            if [ -s "$_d_conf" ]; then
                while IFS= read -r _wb_ip || [ -n "$_wb_ip" ]; do
                    _wb_ip=$(printf '%s' "$_wb_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                    [ -z "$_wb_ip" ] && continue
                    _wb_mac=$(_db_resolve_client_mac "$_wb_ip" 2>/dev/null || true)
                    [ -n "$_wb_mac" ] && _wb_macs="${_wb_macs}${_wb_mac} "
                done < "$_d_conf"
            fi
            for _wb_r in $(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net'); do
                [ "$(uci -q get "firewall.${_wb_r}.enabled")" = "0" ] && continue
                _wb_ip=$(uci -q get "firewall.${_wb_r}.src_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$_wb_ip" ] && continue
                _wb_mac=$(_db_resolve_client_mac "$_wb_ip" 2>/dev/null || true)
                [ -n "$_wb_mac" ] && _wb_macs="${_wb_macs}${_wb_mac} "
            done
            for _nbs in $no_bypass_saddrs; do
                _nbm=$(_db_resolve_client_mac "$_nbs" 2>/dev/null || true)
                [ -z "$_nbm" ] && continue
                case "$_wb_macs" in *" ${_nbm} "*) continue ;; esac
                case " ${no_bypass_macs} " in *" ${_nbm} "*) continue ;; esac
                no_bypass_macs="${no_bypass_macs:+${no_bypass_macs} }${_nbm}"
            done
        fi
        _nb_state_sig="${no_bypass_saddrs}|${no_bypass_macs}"
        local tmp_nft="/tmp/wgopilot_bypass_nft.$$.tmp"
        cat << EOF > "$tmp_nft"
# Persistent fw4 domain-bypass sets and conntrack-mark restoration:
#   no_bypass_saddrs : Strict/Blocked devices return before marking (precedence invariant)
#   ct mark 0x100    : Restores connection mark to meta mark for ip rule fwmark 0x100 lookup 100
#   != 192.0.0.0/24  : Keeps synthetic CLAT/DNS ranges untouched
#   forward_lan rule : UCI firewall.wgopilot_domain_bypass_allow (VPN-Domain-Bypass-Allow) allows marked flows through fw4/fw3 Kill Switch
set wan_bypass_v4 {
    type ipv4_addr;
    flags timeout;
    timeout 2h;
}

set wan_bypass_cidrs {
    type ipv4_addr;
    flags interval;
}
$( [ "$ipv6_mode" = "native" ] && cat << 'V6_SET_EOF'
set wan_bypass_v6 {
    type ipv6_addr;
    flags interval, timeout;
    timeout 2h;
}
V6_SET_EOF
)

chain wgopilot_mangle_prerouting {
    type filter hook prerouting priority mangle; policy accept;
$(for _nbs in $no_bypass_saddrs; do _db_is_valid_ipv4_or_cidr "$_nbs" || continue; printf '    ip saddr %s return\n' "$_nbs"; done)
$(for _nbm in $no_bypass_macs; do printf '    ether saddr %s return\n' "$_nbm"; done)
    ct mark 0x00000100 meta mark set 0x00000100
    ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_v4 meta mark set 0x00000100 ct mark set 0x00000100
    ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_cidrs meta mark set 0x00000100 ct mark set 0x00000100
    $( [ "$ipv6_mode" = "native" ] && echo "ip6 daddr @wan_bypass_v6 meta mark set 0x00000100 ct mark set 0x00000100" )
}

chain wgopilot_mangle_output {
    type route hook output priority mangle; policy accept;
    ct mark 0x00000100 meta mark set 0x00000100
    ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_v4 meta mark set 0x00000100 ct mark set 0x00000100
    ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_cidrs meta mark set 0x00000100 ct mark set 0x00000100
    $( [ "$ipv6_mode" = "native" ] && echo "ip6 daddr @wan_bypass_v6 meta mark set 0x00000100 ct mark set 0x00000100" )
}
EOF
        if ! cmp -s "$tmp_nft" "$NFT_BYPASS_FILE" 2>/dev/null; then
            mv -f "$tmp_nft" "$NFT_BYPASS_FILE" 2>/dev/null || rm -f "$tmp_nft" 2>/dev/null
        else
            rm -f "$tmp_nft" 2>/dev/null
        fi
        _ensure_domain_bypass_uci_rule "$pbr_mark"
        local _nft_setup_ok=1 _nft_rule_ok=1 _leg_ch _leg_h
        # Surgically remove only legacy WGOPilot wan_bypass_* rules from built-in mangle_* chains (never flush built-in chains!)
        for _leg_ch in mangle_prerouting mangle_output; do
            for _leg_h in $(nft -a list chain inet fw4 "$_leg_ch" 2>/dev/null | awk '/wan_bypass_(v4|cidrs|v6)/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}'); do
                [ -n "$_leg_h" ] && nft delete rule inet fw4 "$_leg_ch" handle "$_leg_h" 2>/dev/null || true
            done
        done
        nft add chain inet fw4 wgopilot_mangle_prerouting '{ type filter hook prerouting priority mangle; policy accept; }' 2>/dev/null || _nft_setup_ok=0
        nft add chain inet fw4 wgopilot_mangle_output '{ type route hook output priority mangle; policy accept; }' 2>/dev/null || _nft_setup_ok=0
        nft add set inet fw4 wan_bypass_v4 '{ type ipv4_addr; flags timeout; timeout 2h; }' 2>/dev/null || _nft_setup_ok=0
        nft add set inet fw4 wan_bypass_cidrs '{ type ipv4_addr; flags interval; }' 2>/dev/null || _nft_setup_ok=0
        if [ "$ipv6_mode" = "native" ]; then
            nft add set inet fw4 wan_bypass_v6 '{ type ipv6_addr; flags interval, timeout; timeout 2h; }' 2>/dev/null || _nft_setup_ok=0
        fi
        if [ "$_nft_setup_ok" -ne 1 ]; then
            return 1
        fi
        local prev_no_bypass="" _fw4_dump=""
        _fw4_dump=$(nft list table inet fw4 2>/dev/null)
        _nft_chain_has() {
            printf '%s\n' "$_fw4_dump" | awk -v ch="$1" -v pat="$2" '
                $1 == "chain" && $2 == ch { in_c=1; next }
                in_c && /^[[:space:]]*\}[[:space:]]*$/ { in_c=0 }
                in_c && $0 ~ pat { found=1; exit }
                END { exit !found }
            '
        }
        local _want_v6=0 _pre_v6_ok=1 _out_v6_ok=1
        [ "$ipv6_mode" = "native" ] && _want_v6=1
        if [ "$_want_v6" -eq 1 ]; then
            _nft_chain_has "wgopilot_mangle_prerouting" 'wan_bypass_v6.*ct mark set' || _pre_v6_ok=0
            _nft_chain_has "wgopilot_mangle_output" 'wan_bypass_v6.*ct mark set' || _out_v6_ok=0
        else
            _nft_chain_has "wgopilot_mangle_prerouting" 'wan_bypass_v6' && _pre_v6_ok=0
            _nft_chain_has "wgopilot_mangle_output" 'wan_bypass_v6' && _out_v6_ok=0
        fi
        [ -f /tmp/wgopilot_no_bypass_saddrs.state ] && read -r prev_no_bypass < /tmp/wgopilot_no_bypass_saddrs.state 2>/dev/null
        if [ "$prev_no_bypass" != "$_nb_state_sig" ] || [ "$_pre_v6_ok" -ne 1 ] || ! _nft_chain_has "wgopilot_mangle_prerouting" '192\.0\.0\.0/24.*wan_bypass_v4.*ct mark set'; then
            nft flush chain inet fw4 wgopilot_mangle_prerouting 2>/dev/null || _nft_rule_ok=0
            for _nbs in $no_bypass_saddrs; do
                _db_is_valid_ipv4_or_cidr "$_nbs" || continue
                nft add rule inet fw4 wgopilot_mangle_prerouting ip saddr "$_nbs" return 2>/dev/null || _nft_rule_ok=0
            done
            for _nbm in $no_bypass_macs; do
                nft add rule inet fw4 wgopilot_mangle_prerouting ether saddr "$_nbm" return 2>/dev/null || _nft_rule_ok=0
            done
            nft add rule inet fw4 wgopilot_mangle_prerouting ct mark "$pbr_mark" meta mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            nft add rule inet fw4 wgopilot_mangle_prerouting ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_v4 meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            nft add rule inet fw4 wgopilot_mangle_prerouting ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_cidrs meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            if [ "$ipv6_mode" = "native" ]; then
                nft add rule inet fw4 wgopilot_mangle_prerouting ip6 daddr @wan_bypass_v6 meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            fi
            if [ "$_nft_rule_ok" -eq 1 ]; then
                printf '%s\n' "$_nb_state_sig" > /tmp/wgopilot_no_bypass_saddrs.state 2>/dev/null
            else
                rm -f /tmp/wgopilot_no_bypass_saddrs.state 2>/dev/null
            fi
        fi
        if [ "$_out_v6_ok" -ne 1 ] || ! _nft_chain_has "wgopilot_mangle_output" '192\.0\.0\.0/24.*wan_bypass_v4.*ct mark set'; then
            nft flush chain inet fw4 wgopilot_mangle_output 2>/dev/null || _nft_rule_ok=0
            nft add rule inet fw4 wgopilot_mangle_output ct mark "$pbr_mark" meta mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            nft add rule inet fw4 wgopilot_mangle_output ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_v4 meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            nft add rule inet fw4 wgopilot_mangle_output ip daddr != 192.0.0.0/24 ip daddr @wan_bypass_cidrs meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            if [ "$ipv6_mode" = "native" ]; then
                nft add rule inet fw4 wgopilot_mangle_output ip6 daddr @wan_bypass_v6 meta mark set "$pbr_mark" ct mark set "$pbr_mark" 2>/dev/null || _nft_rule_ok=0
            fi
        fi
        if nft list chain inet fw4 wgopilot_bypass_forward >/dev/null 2>&1; then
            nft flush chain inet fw4 wgopilot_bypass_forward 2>/dev/null || true
            nft delete chain inet fw4 wgopilot_bypass_forward 2>/dev/null || true
        fi
        local _fw_lan_z _fw_wan_z _fwd_chain _accept_chain
        _fw_lan_z=$(detect_lan_firewall_zone 2>/dev/null)
        [ -z "$_fw_lan_z" ] && _fw_lan_z="lan"
        _fw_wan_z=$(detect_wan_firewall_zone 2>/dev/null)
        [ -z "$_fw_wan_z" ] && _fw_wan_z="wan"
        _fwd_chain="forward_${_fw_lan_z}"
        _accept_chain="accept_to_${_fw_wan_z}"
        if printf '%s\n' "$_fw4_dump" | grep -qE "^[[:space:]]*chain ${_fwd_chain} \{"; then
            if ! _nft_chain_has "$_fwd_chain" 'VPN-Domain-Bypass-Allow'; then
                if printf '%s\n' "$_fw4_dump" | grep -qE "^[[:space:]]*chain ${_accept_chain} \{"; then
                    nft insert rule inet fw4 "$_fwd_chain" meta mark "$pbr_mark" jump "$_accept_chain" comment '"!fw4: VPN-Domain-Bypass-Allow"' 2>/dev/null || _nft_rule_ok=0
                else
                    nft insert rule inet fw4 "$_fwd_chain" meta mark "$pbr_mark" accept comment '"!fw4: VPN-Domain-Bypass-Allow"' 2>/dev/null || _nft_rule_ok=0
                fi
            fi
        fi
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
        if ! ip rule show 2>/dev/null | grep -q "${pbr_mark} lookup ${pbr_tbl}"; then
            ip rule add fwmark "$pbr_mark" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
        fi
        if [ "$ipv6_mode" = "native" ]; then
            if ! ip -6 rule show 2>/dev/null | grep -q "${pbr_mark} lookup ${pbr_tbl}"; then
                ip -6 rule add fwmark "$pbr_mark" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true
            fi
        else
            while ip -6 rule show 2>/dev/null | grep -q "${pbr_mark} lookup ${pbr_tbl}"; do
                ip -6 rule del fwmark "$pbr_mark" lookup "$pbr_tbl" 2>/dev/null || break
            done
        fi
        # Ensure fw4 reload hook is registered in UCI so LuCI firewall reloads preserve wan_bypass_v4
        if [ -f "/usr/share/wgopilot/helpers/fw_reload_hook.sh" ] && { [ "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" != "/usr/share/wgopilot/helpers/fw_reload_hook.sh" ] || [ "$(uci -q get firewall.wgopilot_fw_hook.reload 2>/dev/null)" != "1" ]; }; then
            uci set firewall.wgopilot_fw_hook='include' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.type='script' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.path='/usr/share/wgopilot/helpers/fw_reload_hook.sh' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.fw4_compatible='1' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.reload='1' 2>/dev/null
            uci set firewall.wgopilot_fw_hook.enabled='1' 2>/dev/null
            uci commit firewall 2>/dev/null
        fi
        [ "$_nft_rule_ok" -eq 1 ] || return 1
    elif command -v ipset >/dev/null 2>&1; then
        _ensure_domain_bypass_uci_rule "$pbr_mark"
        ipset create wan_bypass_v4 hash:ip timeout 300 2>/dev/null
        ipset create wan_bypass_cidrs hash:net 2>/dev/null
        local _b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
        local _s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
        local _ret_st="/tmp/wgopilot_mangle_ret.state" _rs_ip="" _ret_u=""
        if [ -s "$_ret_st" ]; then
            while IFS= read -r _rs_ip || [ -n "$_rs_ip" ]; do
                [ -n "$_rs_ip" ] && _fw_ipt_del_all iptables mangle PREROUTING -s "$_rs_ip" -j RETURN
            done < "$_ret_st"
            rm -f "$_ret_st" 2>/dev/null
        fi
        local _pol_f _dip
        _ret_u=$(umask)
        umask 077
        : > "$_ret_st" 2>/dev/null
        chmod 600 "$_ret_st" 2>/dev/null
        umask "$_ret_u"
        for _pol_f in "$_b_conf" "$_s_conf"; do
            if [ -f "$_pol_f" ]; then
                while IFS= read -r _dip || [ -n "$_dip" ]; do
                    _dip=$(printf '%s' "$_dip" | sed 's/#.*//' | tr -d ' \t\r\n')
                    _db_is_valid_ipv4_or_cidr "$_dip" || continue
                    if ! iptables -t mangle -C PREROUTING -s "$_dip" -j RETURN 2>/dev/null; then
                        iptables -t mangle -I PREROUTING 1 -s "$_dip" -j RETURN 2>/dev/null
                    fi
                    printf '%s\n' "$_dip" >> "$_ret_st" 2>/dev/null
                done < "$_pol_f"
            fi
        done
        [ -s "$_ret_st" ] || rm -f "$_ret_st" 2>/dev/null
        for _m_ch in PREROUTING OUTPUT; do
            _fw_ipt_del_all iptables mangle "$_m_ch" -m set --match-set wan_bypass_v4 dst -j MARK --set-mark "$pbr_mark"
            _fw_ipt_del_all iptables mangle "$_m_ch" -m set --match-set wan_bypass_cidrs dst -j MARK --set-mark "$pbr_mark"
            if ! iptables -t mangle -C "$_m_ch" -m connmark --mark "$pbr_mark" -j CONNMARK --restore-mark 2>/dev/null; then
                iptables -t mangle -A "$_m_ch" -m connmark --mark "$pbr_mark" -j CONNMARK --restore-mark 2>/dev/null
            fi
            if ! iptables -t mangle -C "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_v4 dst -j MARK --set-mark "$pbr_mark" 2>/dev/null; then
                iptables -t mangle -A "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_v4 dst -j MARK --set-mark "$pbr_mark" 2>/dev/null
            fi
            if ! iptables -t mangle -C "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_cidrs dst -j MARK --set-mark "$pbr_mark" 2>/dev/null; then
                iptables -t mangle -A "$_m_ch" ! -d 192.0.0.0/24 -m set --match-set wan_bypass_cidrs dst -j MARK --set-mark "$pbr_mark" 2>/dev/null
            fi
            if ! iptables -t mangle -C "$_m_ch" -m mark --mark "$pbr_mark" -j CONNMARK --save-mark 2>/dev/null; then
                iptables -t mangle -A "$_m_ch" -m mark --mark "$pbr_mark" -j CONNMARK --save-mark 2>/dev/null
            fi
        done
        if ! ip rule show 2>/dev/null | grep -q "${pbr_mark} lookup ${pbr_tbl}"; then
            ip rule add fwmark "$pbr_mark" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
        fi
        local lan_dev
        lan_dev=$(detect_lan_dev 2>/dev/null)
        [ -z "$lan_dev" ] && lan_dev="br-lan"
        if [ "$(get_config_value "DNS_HIJACK" "0")" = "1" ]; then
            if ! iptables -t nat -C PREROUTING -i "$lan_dev" -p udp --dport 53 -j REDIRECT --to-ports 53 2>/dev/null; then
                iptables -t nat -A PREROUTING -i "$lan_dev" -p udp --dport 53 -j REDIRECT --to-ports 53 2>/dev/null
                iptables -t nat -A PREROUTING -i "$lan_dev" -p tcp --dport 53 -j REDIRECT --to-ports 53 2>/dev/null
            fi
        else
            _fw_ipt_del_all iptables nat PREROUTING -i "$lan_dev" -p udp --dport 53 -j REDIRECT --to-ports 53
            _fw_ipt_del_all iptables nat PREROUTING -i "$lan_dev" -p tcp --dport 53 -j REDIRECT --to-ports 53
        fi
        if ! iptables -C FORWARD -m mark --mark "$pbr_mark" -j ACCEPT 2>/dev/null; then
            iptables -I FORWARD -m mark --mark "$pbr_mark" -j ACCEPT 2>/dev/null
        fi
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1 || true
    fi
}

apply_aggregated_cidrs() {
    local cidr_file="$1"
    local agg_cidrs=""
    if [ -s "$cidr_file" ]; then
        agg_cidrs=$(aggregate_cidrs < "$cidr_file")
    fi

    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        nft add chain inet fw4 mangle_prerouting '{ type filter hook prerouting priority mangle; policy accept; }' 2>/dev/null
        nft add set inet fw4 wan_bypass_cidrs '{ type ipv4_addr; flags interval; }' 2>/dev/null
        nft flush set inet fw4 wan_bypass_cidrs 2>/dev/null
        if [ -n "$agg_cidrs" ]; then
            local _cidr_elems="" _c
            for _c in $agg_cidrs; do
                [ -z "$_c" ] && continue
                _cidr_elems="${_cidr_elems:+${_cidr_elems}, }${_c}"
            done
            if [ -n "$_cidr_elems" ]; then
                nft add element inet fw4 wan_bypass_cidrs "{ ${_cidr_elems} }" 2>/dev/null || {
                    for _c in $agg_cidrs; do
                        [ -n "$_c" ] && nft add element inet fw4 wan_bypass_cidrs "{ $_c }" 2>/dev/null
                    done
                }
            fi
        fi
    elif command -v ipset >/dev/null 2>&1; then
        ipset create wan_bypass_cidrs hash:net 2>/dev/null
        ipset flush wan_bypass_cidrs 2>/dev/null
        if [ -n "$agg_cidrs" ]; then
            for c in $agg_cidrs; do
                [ -n "$c" ] && ipset add wan_bypass_cidrs "$c" 2>/dev/null
            done
        fi
    fi
}

apply_bypass_rules() {
    local _dom_lock="/tmp/wgopilot_domain_bypass.lock.d"
    local _dom_wait=0
    while ! mkdir "$_dom_lock" 2>/dev/null; do
        if [ -f "${_dom_lock}/pid" ]; then
            local _old_dpid
            read -r _old_dpid < "${_dom_lock}/pid" 2>/dev/null
            _old_dpid=$(printf '%s' "$_old_dpid" | tr -dc '0-9')
            if [ -n "$_old_dpid" ] && ! kill -0 "$_old_dpid" 2>/dev/null; then
                rm -rf "$_dom_lock" 2>/dev/null
                continue
            fi
        fi
        _dom_wait=$((_dom_wait + 1))
        if [ "$_dom_wait" -ge 15 ]; then
            if [ -f "${_dom_lock}/pid" ]; then
                local _chk_dpid=""
                read -r _chk_dpid < "${_dom_lock}/pid" 2>/dev/null
                _chk_dpid=$(printf '%s' "$_chk_dpid" | tr -dc '0-9')
                if [ -n "$_chk_dpid" ] && kill -0 "$_chk_dpid" 2>/dev/null; then
                    return 1
                fi
            fi
            rm -rf "$_dom_lock" 2>/dev/null
            mkdir "$_dom_lock" 2>/dev/null || return 1
            break
        fi
        sleep 1
    done
    echo "$$" > "${_dom_lock}/pid" 2>/dev/null
    _DOM_LOCK_HELD_BY_ME=1

    local support_type=$(check_dnsmasq_bypass_support)
    if [ -z "$support_type" ]; then
        for cdir in $(get_dnsmasq_conf_dirs); do
            rm -f "${cdir}/wgopilot_bypass.conf" 2>/dev/null
        done
        local pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "opkg")
        display_error_banner "Domain Bypass Unsupported by Dnsmasq" \
            "Your router's dnsmasq binary was compiled without 'nftset' or 'ipset' support." \
            "To enable domain bypass, install dnsmasq-full:" \
            "  1. ${pkg_mgr} update" \
            "  2. ${pkg_mgr} remove dnsmasq" \
            "  3. ${pkg_mgr} install dnsmasq-full" \
            "Or press 'V' for Device Split-Tunneling (Cockpit 5 -> 1)."
        rm -rf "$_dom_lock" 2>/dev/null
        _DOM_LOCK_HELD_BY_ME=0
        return 1
    fi

    if [ "${1:-}" = "flush" ] && ! _domain_bypass_has_active; then
        clear_all_bypass_rules --no-reload >/dev/null 2>&1 || true
        rm -rf "$_dom_lock" 2>/dev/null
        _DOM_LOCK_HELD_BY_ME=0
        return 0
    fi

    setup_domain_routing
    command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$DOMAINS_CONF" >/dev/null 2>&1 || true

    local tmp_rule_file="/tmp/wgopilot_bypass.conf.tmp.$$"
    local tmp_cidrs_file="/tmp/wgopilot_cidrs.tmp.$$"
    > "$tmp_rule_file"
    > "$tmp_cidrs_file"

    local ipv6_mode="block" nft_entry="4#inet#fw4#wan_bypass_v4"
    if [ "$support_type" = "nftset" ]; then
        ipv6_mode=$(get_config_value "IPV6_MODE" "block" 2>/dev/null)
        [ -z "$ipv6_mode" ] && ipv6_mode=$(get_ipv6_mode 2>/dev/null)
        if [ "$ipv6_mode" = "native" ]; then
            nft_entry="4#inet#fw4#wan_bypass_v4,6#inet#fw4#wan_bypass_v6"
        fi
    fi

    if [ -f "$DOMAINS_CONF" ]; then
        while read -r entry || [ -n "$entry" ]; do
            [ -z "$entry" ] && continue
            case "$entry" in
                \#*) continue ;;
            esac
            local clean_cidr=$(validate_and_clean_cidr "$entry")
            if [ -n "$clean_cidr" ]; then
                echo "$clean_cidr" >> "$tmp_cidrs_file"
                continue
            fi
            local clean_dom=$(validate_and_clean_domain "$entry")
            if [ -n "$clean_dom" ]; then
                echo "server=/${clean_dom}/1.1.1.1" >> "$tmp_rule_file"
                echo "server=/${clean_dom}/8.8.8.8" >> "$tmp_rule_file"
                if [ "$clean_dom" = "googleapis.com" ]; then
                    echo "server=/google.com/1.1.1.1" >> "$tmp_rule_file"
                    echo "server=/google.com/8.8.8.8" >> "$tmp_rule_file"
                fi
                if [ "$support_type" = "nftset" ]; then
                    echo "nftset=/${clean_dom}/${nft_entry}" >> "$tmp_rule_file"
                elif [ "$support_type" = "ipset" ]; then
                    echo "ipset=/${clean_dom}/wan_bypass_v4" >> "$tmp_rule_file"
                fi
            fi
        done < "$DOMAINS_CONF"
    fi

    # Apply Aggregated CIDRs
    apply_aggregated_cidrs "$tmp_cidrs_file"
    rm -f "$tmp_cidrs_file"

    # Only flush dynamic IP set if explicitly requested (e.g. rule removal) so active streams never drop
    [ "${1:-}" = "flush" ] && flush_bypass_cache 0

    # Verify dnsmasq syntax with the temporary rule file before applying
    if [ -s "$tmp_rule_file" ]; then
        local check_err
        check_err=$(dnsmasq --conf-file="$tmp_rule_file" --test 2>&1)
        if [ $? -ne 0 ]; then
            rm -f "$tmp_rule_file"
            display_error_banner "Dnsmasq Syntax Check Failed" \
                "${check_err:-Dnsmasq rejected bypass configuration directives.}" \
                "Aborted rule application to prevent breaking router DNS resolution." \
                "Verify dnsmasq-full is installed with nftset support."
            rm -rf "$_dom_lock" 2>/dev/null
            _DOM_LOCK_HELD_BY_ME=0
            return 1
        fi
        chmod 644 "$tmp_rule_file" 2>/dev/null
        for cdir in $(get_dnsmasq_conf_dirs); do
            [ -d "$cdir" ] || mkdir -p "$cdir"
            chmod 755 "$cdir" 2>/dev/null
            rm -f "${cdir}/wgopilot_bypass.conf" 2>/dev/null
            cp "$tmp_rule_file" "${cdir}/wgopilot_bypass.conf"
            chmod 644 "${cdir}/wgopilot_bypass.conf" 2>/dev/null
        done
        rm -f "$tmp_rule_file"
    else
        rm -f "$tmp_rule_file"
        for cdir in $(get_dnsmasq_conf_dirs); do
            rm -f "${cdir}/wgopilot_bypass.conf" 2>/dev/null
        done
    fi

    # Always ensure /tmp/resolv.conf.d/resolv.conf.wgopilot is world-readable (0644) by unprivileged ujail dnsmasq before restarting
    chmod 755 /tmp/resolv.conf.d /tmp/dnsmasq.d 2>/dev/null
    [ -f /tmp/resolv.conf.d/resolv.conf.wgopilot ] && chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
    if ! /etc/init.d/dnsmasq restart >/dev/null 2>&1; then
        display_error_banner "Dnsmasq Restart Failed" \
            "Failed to restart dnsmasq daemon service." \
            "Check system logs using $(nav_hint diag) (Diagnostics)."
        rm -rf "$_dom_lock" 2>/dev/null
        _DOM_LOCK_HELD_BY_ME=0
        return 1
    fi
    # Ensure any newly created /tmp/dnsmasq.*.d instance dir also has wgopilot_bypass.conf
    if [ -f "/tmp/dnsmasq.d/wgopilot_bypass.conf" ]; then
        for cdir in /tmp/dnsmasq.*.d; do
            [ -d "$cdir" ] && cp "/tmp/dnsmasq.d/wgopilot_bypass.conf" "${cdir}/wgopilot_bypass.conf" 2>/dev/null
        done
        killall -HUP dnsmasq 2>/dev/null || true
    fi
    rm -rf "$_dom_lock" 2>/dev/null
    _DOM_LOCK_HELD_BY_ME=0
    prepopulate_bypass_domains </dev/null >/dev/null 2>&1
    return 0
}

add_rules() {
    local list="$1"
    local support_type=$(check_dnsmasq_bypass_support)
    if [ -z "$support_type" ]; then
        local pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "opkg")
        display_error_banner "Domain Bypass Unsupported by Dnsmasq" \
            "Your router's dnsmasq binary was compiled without 'nftset' or 'ipset' support." \
            "To enable domain bypass, install dnsmasq-full:" \
            "  1. ${pkg_mgr} update" \
            "  2. ${pkg_mgr} remove dnsmasq" \
            "  3. ${pkg_mgr} install dnsmasq-full" \
            "Or press 'V' for Device Split-Tunneling (Cockpit 5 -> 1)."
        return 1
    fi

    local added_any=0 _dom_u
    acquire_file_lock "domains" 5 || return 1
    _dom_u=$(umask)
    umask 077
    local tmp_dom="${DOMAINS_CONF}.tmp.$$"
    if [ -f "$DOMAINS_CONF" ]; then
        if ! cp -f "$DOMAINS_CONF" "$tmp_dom" 2>/dev/null; then
            rm -f "$tmp_dom" 2>/dev/null
            umask "$_dom_u"
            release_file_lock "domains"
            return 1
        fi
    else
        : > "$tmp_dom"
    fi
    for item in $list; do
        local clean_c=$(validate_and_clean_cidr "$item")
        if [ -n "$clean_c" ]; then
            case "$clean_c" in
                1.1.1.1/32|8.8.8.8/32)
                    printf '  [!] Refused: %s (core DNS resolver)\n' "$clean_c" | cut -c1-42 >&2
                    continue
                    ;;
            esac
            if ! grep -qFx "$clean_c" "$tmp_dom" 2>/dev/null; then
                printf '%s\n' "$clean_c" >> "$tmp_dom"
                printf '  [+] Bypass CIDR: %s\n' "$clean_c" | cut -c1-42
                added_any=1
            fi
            continue
        fi
        local clean_d=$(validate_and_clean_domain "$item")
        if [ -n "$clean_d" ]; then
            if ! grep -qFx "$clean_d" "$tmp_dom" 2>/dev/null; then
                printf '%s\n' "$clean_d" >> "$tmp_dom"
                printf '  [+] Bypass: %s\n' "$clean_d" | cut -c1-42
                added_any=1
            fi
            continue
        fi
    done

    if [ $added_any -eq 1 ]; then
        mkdir -p "$(dirname "$DOMAINS_CONF")" 2>/dev/null
        chmod 600 "$tmp_dom" 2>/dev/null || true
        sync 2>/dev/null || true
        if ! mv -f "$tmp_dom" "$DOMAINS_CONF" 2>/dev/null; then
            rm -f "$tmp_dom" 2>/dev/null
            umask "$_dom_u"
            release_file_lock "domains"
            return 1
        fi
        umask "$_dom_u"
        release_file_lock "domains"
        apply_bypass_rules
    else
        rm -f "$tmp_dom" 2>/dev/null
        umask "$_dom_u"
        release_file_lock "domains"
        echo "ℹ️ Entry/entries already in bypass list."
        return 2
    fi
}

extract_base_domain() {
    local d="$1"
    echo "$d" | awk -F. '{
        if (NF <= 2) { print $0; next }
        tld = $NF
        sld = $(NF-1)
        if (length(tld) == 2 && (sld == "co" || sld == "com" || sld == "org" || sld == "net" || sld == "gov" || sld == "edu" || sld == "ac")) {
            if (NF >= 3) print $(NF-2) "." sld "." tld
            else print $0
        } else {
            print sld "." tld
        }
    }'
}

classify_domain_sensitivity() {
    local dom="$1"
    local base="$2"
    case "$dom $base" in
        *googleapis.com*|*googleusercontent.com*|*gemini.google.com*|*openai.com*|*chatgpt.com*|*anthropic.com*|*claude.ai*|*cursor.sh*|*cursor.com*|*githubcopilot.com*)
            echo "AI & Cloud Streaming API|Uses long-lived SSE streams and strict per-IP rate limits that frequently drop or throttle shared VPN exit IPs under load."
            return 0
            ;;
        *netflix.com*|*nflxvideo.net*|*primevideo.com*|*amazonvideo.com*|*disneyplus.com*|*bamgrid.com*|*hulu.com*|*max.com*|*peacocktv.com*|*paramountplus.com*|*tubitv.com*|*pluto.tv*|*bbc.co.uk*|*espn.com*|*fubo.tv*|*sling.com*|*crunchyroll.com*)
            echo "Streaming Video Platform|Homepages often load normally over a VPN, but authenticated video playback APIs actively block or throttle commercial VPN exit IPs."
            return 0
            ;;
        *chase.com*|*bankofamerica.com*|*wellsfargo.com*|*capitalone.com*|*citi.com*|*americanexpress.com*|*paypal.com*|*venmo.com*|*fidelity.com*|*schwab.com*|*vanguard.com*|*coinbase.com*|*intuit.com*|*turbotax.com*|*irs.gov*|*login.gov*|*id.me*|*ticketmaster.com*)
            echo "Banking / Financial / Identity|Fraud-prevention engines frequently trigger login blocks, CAPTCHAs, or session resets when accessed from shared VPN IPs."
            return 0
            ;;
    esac
    return 1
}

test_domain_vpn_vs_wan() {
    local raw_input="$1"
    local out_mode="${2:-text}"
    local clean_dom=$(validate_and_clean_domain "$raw_input")

    if [ -z "$clean_dom" ]; then
        local disc=$(discover_service_domains "$raw_input" 2>/dev/null | awk '{print $1}')
        [ -n "$disc" ] && clean_dom=$(validate_and_clean_domain "$disc")
    fi

    if [ -z "$clean_dom" ]; then
        if [ "$out_mode" = "json" ]; then
            echo '{"status":"error","message":"Enter a valid domain name (e.g. googleapis.com, netflix.com, chase.com)"}'
        else
            echo "❌ Invalid domain: $raw_input (Enter a domain like netflix.com — omit http:// and trailing /)."
        fi
        return 1
    fi

    local base_dom=$(extract_base_domain "$clean_dom")
    local already_bypassed=0
    if [ -s "$DOMAINS_CONF" ]; then
        if grep -q -F -x "$clean_dom" "$DOMAINS_CONF" 2>/dev/null || grep -q -F -x "$base_dom" "$DOMAINS_CONF" 2>/dev/null; then
            already_bypassed=1
        fi
    fi

    local vpn_iface="${INTERFACE:-wgopilot}"
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        vpn_iface="tun_ovpn"
    fi
    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local resolved_ip=$(resolve_domain_ip "$clean_dom")

    local tls_flag="-k"
    [ -f /etc/ssl/certs/ca-certificates.crt ] && tls_flag=""

    local vpn_up=0
    if ip -br link show "$vpn_iface" 2>/dev/null | grep -qE 'UP|UNKNOWN'; then
        vpn_up=1
    fi

    local vpn_code="000"
    local vpn_ms=0
    local vpn_challenge=0
    local edge_cdn=""

    if [ "$vpn_up" -eq 1 ] && [ -n "$resolved_ip" ] && command -v curl >/dev/null 2>&1; then
        local hdr_vpn="/tmp/wgp_probe_vpn_$$.hdr"
        local vpn_stat=$(curl -s $tls_flag -I -L --max-redirs 2 -m 4 --interface "$vpn_iface" --resolve "${clean_dom}:443:${resolved_ip}" \
            -A "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
            -D "$hdr_vpn" -o /dev/null -w "%{http_code}|%{time_total}" "https://${clean_dom}/" 2>/dev/null)
        vpn_code="${vpn_stat%%|*}"
        local vpn_sec="${vpn_stat#*|}"
        vpn_ms=$(awk -v s="${vpn_sec:-0}" 'BEGIN { printf "%d", s * 1000 }')
        if [ -f "$hdr_vpn" ]; then
            grep -qiE 'cf-mitigated:[[:space:]]*challenge|px-block|datadome|x-sucuri-block' "$hdr_vpn" 2>/dev/null && vpn_challenge=1
            if grep -qiE 'cloudflare|cf-ray' "$hdr_vpn" 2>/dev/null; then
                edge_cdn="Cloudflare"
            elif grep -qi 'akamai' "$hdr_vpn" 2>/dev/null; then
                edge_cdn="Akamai"
            elif grep -qi 'fastly' "$hdr_vpn" 2>/dev/null; then
                edge_cdn="Fastly"
            elif grep -qiE '^server:[[:space:]]*(ESF|gws|scaffolding|Golfe2|sffe)' "$hdr_vpn" 2>/dev/null; then
                edge_cdn="Google Edge"
            elif grep -qiE 'cloudfront|amz-cf' "$hdr_vpn" 2>/dev/null; then
                edge_cdn="CloudFront"
            fi
            rm -f "$hdr_vpn"
        fi
    fi

    local wan_code="000"
    local wan_ms=0
    local wan_challenge=0
    if [ -n "$wan_dev" ] && [ -n "$resolved_ip" ] && command -v curl >/dev/null 2>&1; then
        local had_route=0
        ip route show "$resolved_ip/32" 2>/dev/null | grep -q "$resolved_ip" && had_route=1
        local hdr_wan="/tmp/wgp_probe_wan_$$.hdr"
        local wan_stat
        wan_stat=$(
            if [ "$had_route" -eq 0 ]; then
                trap 'ip route del "$resolved_ip/32" 2>/dev/null' EXIT
                trap 'ip route del "$resolved_ip/32" 2>/dev/null; rm -f "$hdr_wan" 2>/dev/null; exit 130' INT TERM
                if [ -n "$wan_gw" ]; then
                    ip route replace "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
                else
                    ip route replace "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
                fi
            fi
            curl -s $tls_flag -I -L --max-redirs 2 -m 4 --interface "$wan_dev" --resolve "${clean_dom}:443:${resolved_ip}" \
                -A "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36" \
                -D "$hdr_wan" -o /dev/null -w "%{http_code}|%{time_total}" "https://${clean_dom}/" 2>/dev/null
        )
        wan_code="${wan_stat%%|*}"
        local wan_sec="${wan_stat#*|}"
        wan_ms=$(awk -v s="${wan_sec:-0}" 'BEGIN { printf "%d", s * 1000 }')
        if [ -f "$hdr_wan" ]; then
            grep -qiE 'cf-mitigated:[[:space:]]*challenge|px-block|datadome|x-sucuri-block' "$hdr_wan" 2>/dev/null && wan_challenge=1
            if [ -z "$edge_cdn" ]; then
                if grep -qiE 'cloudflare|cf-ray' "$hdr_wan" 2>/dev/null; then
                    edge_cdn="Cloudflare"
                elif grep -qi 'akamai' "$hdr_wan" 2>/dev/null; then
                    edge_cdn="Akamai"
                elif grep -qiE '^server:[[:space:]]*(ESF|gws|scaffolding|Golfe2|sffe)' "$hdr_wan" 2>/dev/null; then
                    edge_cdn="Google Edge"
                fi
            fi
        fi
        rm -f "$hdr_wan"
    fi

    local sens_info=$(classify_domain_sensitivity "$clean_dom" "$base_dom")
    local sens_cat=""
    local sens_reason=""
    if [ -n "$sens_info" ]; then
        sens_cat="${sens_info%%|*}"
        sens_reason="${sens_info#*|}"
    fi

    local state="reachable"
    local title="Basic Connection Succeeded (Test Bypass Available)"
    local summary=""

    local vpn_blocked_code=0
    case "$vpn_code" in
        000|401|403|406|429|451|503) vpn_blocked_code=1 ;;
    esac
    local wan_ok_code=0
    case "$wan_code" in
        2*|3*|404) wan_ok_code=1 ;;
    esac

    if [ "$vpn_up" -eq 1 ] && [ "$wan_ok_code" -eq 1 ] && { { [ "$vpn_blocked_code" -eq 1 ] && [ "$vpn_code" != "$wan_code" ]; } || { [ "$vpn_challenge" -eq 1 ] && [ "$wan_challenge" -eq 0 ]; }; }; then
        state="blocked"
        title="Confirmed VPN Block or Challenge Detected"
        if [ "$vpn_code" = "000" ]; then
            summary="Connection to ${clean_dom} timed out or was reset over the VPN, while Direct WAN succeeded (HTTP ${wan_code} in ${wan_ms}ms). Add ${base_dom} to Domain Bypass to route it directly via your ISP."
        else
            summary="${clean_dom} returned HTTP ${vpn_code} (blocked/challenged) over the VPN, while Direct WAN succeeded (HTTP ${wan_code} in ${wan_ms}ms). Add ${base_dom} to Domain Bypass."
        fi
    elif [ -n "$sens_cat" ]; then
        state="risk"
        title="Reachable Now, But High Risk for Intermittent VPN Drops (${sens_cat})"
        summary="Initial ping succeeded (VPN HTTP ${vpn_code} in ${vpn_ms}ms vs. WAN HTTP ${wan_code} in ${wan_ms}ms). However: ${sens_reason} Bypassing ${base_dom} is recommended to prevent mid-session drops."
    elif { [ "$vpn_ms" -gt 350 ] && [ "$wan_ms" -gt 0 ] && [ "$vpn_ms" -gt $((wan_ms * 3)) ]; } || { [ -n "$edge_cdn" ] && [ "$vpn_blocked_code" -eq 1 ]; }; then
        state="risk"
        title="Reachable Now, But Protected by ${edge_cdn:-Strict Edge} / Elevated VPN Latency"
        summary="Basic connection responded (VPN: HTTP ${vpn_code} in ${vpn_ms}ms vs. WAN: HTTP ${wan_code} in ${wan_ms}ms), but ${edge_cdn:-strict edge} rate-limiting or high tunnel latency may cause intermittent drops. Bypass ${base_dom} if you see errors."
    else
        state="reachable"
        title="Initial Check Passed — Use Test Bypass if App Is Acting Up"
        summary="Initial connection succeeded on both VPN (HTTP ${vpn_code}, ${vpn_ms}ms) and Direct WAN (HTTP ${wan_code}, ${wan_ms}ms)${edge_cdn:+ via ${edge_cdn}}. Because many apps only block specific actions (login, media playback, or long streams), bypass ${base_dom} below if you are experiencing issues."
    fi

    if [ "$out_mode" = "json" ]; then
        printf '{"status":"ok","domain":"%s","base_domain":"%s","ip":"%s","already_bypassed":%s,"vpn_up":%s,"vpn_code":"%s","vpn_ms":%d,"wan_code":"%s","wan_ms":%d,"edge_cdn":"%s","category":"%s","verdict":"%s","title":"%s","summary":"%s"}\n' \
            "$(jesc "$clean_dom")" "$(jesc "$base_dom")" "$(jesc "$resolved_ip")" \
            "$(jb "$already_bypassed")" "$(jb "$vpn_up")" \
            "$(jesc "$vpn_code")" "${vpn_ms:-0}" "$(jesc "$wan_code")" "${wan_ms:-0}" \
            "$(jesc "$edge_cdn")" "$(jesc "$sens_cat")" "$(jesc "$state")" \
            "$(jesc "$title")" "$(jesc "$summary")"
        return 0
    fi

    hr
    echo "   🔍  DOMAIN VPN vs. WAN DIAGNOSTIC 🔍   "
    hr
    echo "Tested Host : ${clean_dom}"
    echo "Resolved IP : ${resolved_ip:-Unresolved}"
    echo "Base Domain : ${base_dom}"
    [ -n "$edge_cdn" ] && echo "CDN / Edge  : ${edge_cdn}"
    [ -n "$sens_cat" ] && echo "Service Type: $(printf '%s' "$sens_cat" | cut -c1-26)"
    hd
    if [ "$vpn_up" -eq 1 ]; then
        echo "VPN Tunnel  : HTTP ${vpn_code} (${vpn_ms} ms)"
    else
        echo "VPN Tunnel  : ⚪ Offline (Tunnel Down)"
    fi
    echo "Direct WAN  : HTTP ${wan_code} (${wan_ms} ms)"
    hd
    case "$state" in
        blocked)   echo "Verdict: 🔴 ${title}" | fold -s -w 42 ;;
        risk)      echo "Verdict: 🟡 ${title}" | fold -s -w 42 ;;
        reachable) echo "Verdict: 🔵 ${title}" | fold -s -w 42 ;;
    esac
    echo ""
    echo "$summary" | fold -s -w 42
    hr
    if [ "$already_bypassed" -eq 1 ]; then
        echo "✓ '${base_dom}' is already bypassed."
    elif [ -t 0 ]; then
        echo ""
        if confirm_prompt "Add '${base_dom}' to bypass now?" "y"; then
            add_rules "$base_dom" && echo "✓ '${base_dom}' added to Domain Bypass."
        fi
    fi
    return 0
}

remove_rule() {
    local r_dom=$(printf '%s' "$1" | tr -d '\r ' | awk '{print $1}')
    [ -z "$r_dom" ] || [ "$r_dom" = "0" ] || [ ! -f "$DOMAINS_CONF" ] && return 1
    acquire_file_lock "domains" 5 || return 1
    if [ ! -f "$DOMAINS_CONF" ]; then
        release_file_lock "domains"
        return 1
    fi
    local match_found=0
    local target_pattern="$r_dom"

    if echo "$r_dom" | grep -qE '^[0-9]+$' && [ "$r_dom" -ge 1 ]; then
        local idx=1
        while read -r d || [ -n "$d" ]; do
            [ -z "$d" ] && continue
            case "$d" in \#*) continue ;; esac
            if [ "$idx" -eq "$r_dom" ]; then
                target_pattern="$d"
                match_found=1
                break
            fi
            idx=$((idx + 1))
        done < "$DOMAINS_CONF"
    fi

    if [ $match_found -eq 0 ]; then
        local clean_rc=$(validate_and_clean_cidr "$r_dom")
        local clean_rd=$(validate_and_clean_domain "$r_dom")
        if [ -n "$clean_rc" ] && grep -q -F -x "$clean_rc" "$DOMAINS_CONF" 2>/dev/null; then
            target_pattern="$clean_rc"
            match_found=1
        elif grep -q -F -x "$r_dom" "$DOMAINS_CONF" 2>/dev/null; then
            target_pattern="$r_dom"
            match_found=1
        elif [ -n "$clean_rd" ] && grep -q -F -x "$clean_rd" "$DOMAINS_CONF" 2>/dev/null; then
            target_pattern="$clean_rd"
            match_found=1
        fi
    fi

    if [ $match_found -eq 1 ]; then
        local _rm_u _rm_tmp="${DOMAINS_CONF}.tmp.$$"
        _rm_u=$(umask)
        umask 077
        if { grep -v -F -x "$target_pattern" "$DOMAINS_CONF" 2>/dev/null || true; } > "$_rm_tmp" 2>/dev/null && chmod 600 "$_rm_tmp" 2>/dev/null && mv -f "$_rm_tmp" "$DOMAINS_CONF" 2>/dev/null; then
            umask "$_rm_u"
            command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$DOMAINS_CONF" >/dev/null 2>&1 || true
            release_file_lock "domains"
            apply_bypass_rules "flush"
            echo "✓ Removed rule '$target_pattern'."
            return 0
        fi
        rm -f "$_rm_tmp" 2>/dev/null
        umask "$_rm_u"
        release_file_lock "domains"
        return 1
    fi
    release_file_lock "domains"
    return 1
}

test_domain_wizard() {
    clear_screen
    hr
    echo "   🔍  TEST WEBSITE / APP (VPN vs WAN) 🔍 "
    hr
    echo "Compare how a domain responds through your"
    echo "VPN tunnel vs. Direct ISP WAN, and check"
    echo "for known intermittent stream/CDN blocks."
    hd
    printf "Domain/App (e.g. chase.com) [0 cancel]: "
    local t_in=""
    read_choice t_in || return 0
    t_in=$(echo "$t_in" | awk '{print $1}')
    if [ -n "$t_in" ] && [ "$t_in" != "0" ] && [ "$t_in" != "q" ] && [ "$t_in" != "Q" ]; then
        echo ""
        echo "⏳ Probing VPN vs. Direct WAN..."
        test_domain_vpn_vs_wan "$t_in" "text"
    else
        echo "⏩ Diagnostic cancelled."
    fi
    pause
}

_db_preset_lbl() {
    local _k="$1" _fb="$2" _lbl=""
    if [ -s "$BYPASS_PRESETS_FILE" ]; then
        _lbl=$(awk -F'|' -v k="$_k" '$1 == k && $3 != "" { res = $2 " " $3 } END { if (res != "") print res }' "$BYPASS_PRESETS_FILE" 2>/dev/null)
    fi
    if [ -n "$_lbl" ]; then
        printf '%s\n' "$_lbl"
    else
        printf '%s\n' "$_fb"
    fi
}

domain_menu() {
    while true; do
        clear_screen
        local support_type=$(check_dnsmasq_bypass_support)
        hr
        echo "    🌐  DOMAIN SPLIT-TUNNEL BYPASS 🌐     "
        hr
        echo "Routes streaming / banking out via WAN"
        hd
        if [ -n "$support_type" ]; then
            echo "Dnsmasq : 🟢 Compatible (${support_type})"
        else
            echo "Dnsmasq : ⚠️ Requires dnsmasq-full"
        fi
        hd
        echo "Active Bypass Rules:"
        if [ ! -s "$DOMAINS_CONF" ]; then
            echo "  (No active bypass rules)"
        else
            local _r_shown=0 _r_total=0
            while read -r d || [ -n "$d" ]; do
                [ -z "$d" ] && continue
                case "$d" in \#*) continue ;; esac
                _r_total=$((_r_total + 1))
                if [ "$_r_shown" -lt 6 ]; then
                    local tag=""
                    case "$d" in
                        */*) tag=" [CIDR]" ;;
                    esac
                    printf "  • %s%s\n" "$d" "$tag"
                    _r_shown=$((_r_shown + 1))
                fi
            done < "$DOMAINS_CONF"
            if [ "$_r_total" -eq 0 ]; then
                echo "  (No active bypass rules)"
            elif [ "$_r_total" -gt 6 ]; then
                echo "  ... +$((_r_total - 6)) more; press 8 to list all"
            fi
        fi
        hr
        echo "1-Click App & Domain(s) Presets:"
        local _pl1 _pl2 _pl3 _pl4 _pl5 _plb
        _pl1=$(_db_preset_lbl "netflix" "🎬 Streaming CDN Group A (Video)")
        _pl2=$(_db_preset_lbl "prime" "📺 Streaming CDN Group B (Live/Media)")
        _pl3=$(_db_preset_lbl "disney" "🎞️  Streaming CDN Group C (Family)")
        _pl4=$(_db_preset_lbl "fast" "📡 Free Ad-Supported TV CDNs")
        _pl5=$(_db_preset_lbl "ai" "🤖 AI & Cloud API Domains")
        _plb=$(_db_preset_lbl "banking" "🏦 Major US Banking Domains")
        echo "  1) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_pl1" 34 || printf '%s' "$_pl1")"
        echo "  2) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_pl2" 34 || printf '%s' "$_pl2")"
        echo "  3) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_pl3" 34 || printf '%s' "$_pl3")"
        echo "  4) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_pl4" 34 || printf '%s' "$_pl4")"
        echo "  5) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_pl5" 34 || printf '%s' "$_pl5")"
        echo "  B) $(type _utf8_trunc >/dev/null 2>&1 && _utf8_trunc "$_plb" 34 || printf '%s' "$_plb")"
        echo "  P) ⚡ All / Custom 1-Click Presets"
        hd
        echo "Actions:"
        echo "  6) 🔍 Test Website / App (VPN/WAN)"
        echo "  7) ➕ Add App / Domain / CIDR"
        echo "  8) 📋 List / Remove Rules"
        echo "  9) 🔄 Flush Stale IPs & DNS Cache"
        echo " 10) 🧹 Clear All Bypass Rules"
        echo "  V) 📱 Device Bypass"
        echo "  R) ⚡ DNS Speed Race"
        if [ -z "$support_type" ]; then
            echo "  I) 📦 Install dnsmasq-full"
        fi
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ -z "$support_type" ]; then
            printf "Option [0/q, 1-10, B/P/V/R/I/J, 00, ?]: "
        else
            printf "Option [0/q, 1-10, B/P/V/R/J, 00, ?]: "
        fi
        read_choice D_OPT || return 0

        case "$D_OPT" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "domain_bypass"
                ;;
            [pP])
                sh "${HELPERS_DIR}/split_tunnel.sh" --presets-menu
                [ $? -eq 99 ] && return 99
                ;;
            1)
                echo ""
                add_rules "$(preset_domains netflix)" && echo "✓ Streaming CDN Group A bypass active."
                pause
                ;;
            2)
                echo ""
                add_rules "$(preset_domains prime)" && echo "✓ Streaming CDN Group B bypass active."
                pause
                ;;
            3)
                echo ""
                add_rules "$(preset_domains disney)" && echo "✓ Streaming CDN Group C bypass active."
                pause
                ;;
            4)
                echo ""
                add_rules "$(preset_domains fast)" && echo "✓ Free Ad-Supported TV CDN bypass active."
                pause
                ;;
            5)
                echo ""
                add_rules "$(preset_domains ai)" && echo "✓ AI & Cloud API domain bypass active."
                pause
                ;;
            [bB])
                echo ""
                add_rules "$(preset_domains banking)" && echo "✓ Banking domain bypass active."
                pause
                ;;
            6)
                test_domain_wizard
                ;;
            7)
                clear_screen
                hr
                echo "   ➕  ADD APP / DOMAIN / CIDR RULE ➕    "
                hr
                echo "Enter app name (e.g. tubi, plutotv),"
                echo "domain (e.g. chase.com), or"
                echo "CIDR subnet (e.g. 198.45.48.0/20):"
                hd
                echo_req_legend
                hr
                printf "App/Domain/CIDR%b [0/q cancel]: " "$(get_req_star)"
                read_choice C_TARGET || continue
                C_TARGET=$(echo "$C_TARGET" | awk '{print $1}')
                if [ -n "$C_TARGET" ] && [ "$C_TARGET" != "0" ] && [ "$C_TARGET" != "q" ] && [ "$C_TARGET" != "Q" ]; then
                    local clean_c=$(validate_and_clean_cidr "$C_TARGET")
                    local clean_d=$(validate_and_clean_domain "$C_TARGET")
                    if [ -n "$clean_c" ]; then
                        add_rules "$clean_c" && echo "✓ Bypassed: $clean_c"
                    elif [ -n "$clean_d" ]; then
                        add_rules "$clean_d" && echo "✓ Bypassed: $clean_d"
                    else
                        echo "🔍 Searching for '$C_TARGET' app domains..."
                        local tmp_disc="/tmp/wgp_cli_disc_$$.txt"
                        DISC_LEARNED_SAVED=0
                        DISC_SOURCE=""
                        local discovered=""
                        if discover_service_domains "$C_TARGET" > "$tmp_disc"; then
                            discovered=$(cat "$tmp_disc" 2>/dev/null)
                        fi
                        rm -f "$tmp_disc"
                        if [ -n "$discovered" ]; then
                            echo ""
                            if [ "${DISC_LEARNED_SAVED:-0}" -eq 1 ]; then
                                echo "✨ Saved '$C_TARGET' to App Catalog!"
                            fi
                            echo "Discovered domains for '$C_TARGET':"
                            for d in $discovered; do
                                echo "  • $d"
                            done
                            echo ""
                            if confirm_prompt "Add these domains to WAN bypass?" "y"; then
                                add_rules "$discovered" && echo "✓ Discovered domains bypassed."
                            else
                                echo "⏩ Operation cancelled."
                            fi
                        else
                            display_error_banner "Invalid Input" \
                                "Could not resolve '$C_TARGET' to a known app, domain, or CIDR." \
                                "Examples:" \
                                "  App    : tubi, plutotv, peacock, plex" \
                                "  Domain : chase.com" \
                                "  CIDR   : 198.45.48.0/20"
                        fi
                    fi
                else
                    echo "⏩ Operation cancelled."
                fi
                pause
                ;;
            8)
                echo ""
                if [ ! -s "$DOMAINS_CONF" ]; then
                    echo "ℹ️ No active bypass rules to remove."
                else
                    echo "Active rules:"
                    local r_idx=1
                    while read -r d || [ -n "$d" ]; do
                        [ -z "$d" ] && continue
                        case "$d" in \#*) continue ;; esac
                        printf "  %2d) %s\n" "$r_idx" "$d"
                        r_idx=$((r_idx + 1))
                    done < "$DOMAINS_CONF"
                    printf "Number or Domain to remove [0 cancel]: "
                    read_choice R_DOM || continue
                    R_DOM=$(echo "$R_DOM" | awk '{print $1}')
                    if [ -n "$R_DOM" ] && [ "$R_DOM" != "0" ]; then
                        local _r_disp="$R_DOM"
                        if echo "$R_DOM" | grep -qE '^[0-9]+$' && [ "$R_DOM" -ge 1 ]; then
                            local _r_l
                            _r_l=$(grep -vE '^[[:space:]]*(#|$)' "$DOMAINS_CONF" 2>/dev/null | sed -n "${R_DOM}p")
                            [ -n "$_r_l" ] && _r_disp="$_r_l"
                        fi
                        if is_interactive_tty && ! confirm_prompt "Remove domain bypass rule '${_r_disp}'?" "n"; then
                            echo "⏩ Operation cancelled."
                            pause
                            continue
                        fi
                        if ! remove_rule "$R_DOM"; then
                            display_error_banner "Rule Not Found" \
                                "Rule '$R_DOM' was not found in active bypass list." \
                                "Enter a number from the list or exact domain/CIDR."
                        fi
                    else
                        echo "⏩ Operation cancelled."
                    fi
                fi
                pause
                ;;
            9)
                echo ""
                flush_bypass_cache 1
                pause
                ;;
            10)
                echo ""
                if confirm_prompt "Clear all domain and CIDR bypass rules?" "n"; then
                    if clear_all_bypass_rules; then
                        echo "✓ All bypass rules and sets cleared."
                    else
                        echo "❌ Failed to clear rules (busy/lock)."
                    fi
                else
                    echo "⏩ Operation cancelled."
                fi
                pause
                ;;
            [vV])
                launch_tool split-devices
                [ $? -eq 99 ] && return 99
                ;;
            [rR])
                launch_tool settings-dns-race
                [ $? -eq 99 ] && return 99
                ;;
            [iI])
                if [ -z "$support_type" ]; then
                    local pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "opkg")
                    if confirm_prompt "Install dnsmasq-full via ${pkg_mgr}?" "y"; then
                        if do_upgrade_dnsmasq_full; then
                            apply_bypass_rules
                            echo "✓ dnsmasq-full installed & active."
                        else
                            echo "❌ Failed to install dnsmasq-full."
                        fi
                    fi
                    pause
                fi
                ;;
            [jJ])
                related_tools_menu split-domains "Domain Bypass"
                [ $? -eq 99 ] && return 99
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
            "")
                continue
                ;;
            *)
                echo "❌ Invalid option: $(printf '%s' "$D_OPT" | cut -c1-8)"
                sleep 1
                ;;
        esac
    done
}

do_upgrade_dnsmasq_full() {
    if type upgrade_to_dnsmasq_full >/dev/null 2>&1; then
        upgrade_to_dnsmasq_full
        return $?
    fi
    local pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "opkg")
    mkdir -p /tmp 2>/dev/null
    printf "nameserver %s\nnameserver %s\n" "${DNS_CLOUDFLARE_PRIMARY:-1.1.1.1}" "9.9.9.9" > /tmp/resolv.conf.wgopilot_bootstrap
    if [ ! -s /tmp/resolv.conf ] || grep -q '127\.0\.0\.1' /tmp/resolv.conf 2>/dev/null; then
        cp -f /tmp/resolv.conf.wgopilot_bootstrap /tmp/resolv.conf 2>/dev/null
    fi
    pkg_update >/dev/null 2>&1
    if [ "$pkg_mgr" = "apk" ]; then
        apk del dnsmasq >/dev/null 2>&1 || true
    elif [ "$pkg_mgr" = "opkg" ]; then
        opkg remove dnsmasq --force-depends >/dev/null 2>&1 || opkg remove dnsmasq >/dev/null 2>&1 || true
    else
        rm -f /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
        return 1
    fi
    if ! pkg_install dnsmasq-full; then
        pkg_install dnsmasq >/dev/null 2>&1 || true
        rm -f /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
        /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
        return 1
    fi
    rm -f /tmp/resolv.conf.wgopilot_bootstrap 2>/dev/null
    /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
    return 0
}

install_dnsmasq_full_json() {
    local d_ver
    d_ver=$(dnsmasq -v 2>/dev/null)
    if _dnsmasq_ver_has_cap "$d_ver" "nftset" || _dnsmasq_ver_has_cap "$d_ver" "ipset"; then
        printf '{"status":"ok","message":"dnsmasq-full is already installed with nftset/ipset support."}\n'
        return 0
    fi

    # Check flash headroom
    if ! check_flash_space_ok 2; then
        printf '{"status":"error","message":"Insufficient flash storage (<2 MB) to install dnsmasq-full. Prune old backups first."}\n'
        return 1
    fi

    if ! do_upgrade_dnsmasq_full; then
        local err_r
        err_r=$(get_last_pkg_error_reason)
        printf '{"status":"error","message":"Failed to install dnsmasq-full: %s"}\n' "$(jesc "$err_r")"
        return 1
    fi

    apply_bypass_rules >/dev/null 2>&1 || true
    printf '{"status":"ok","message":"dnsmasq-full installed and restarted successfully with nftset support."}\n'
    return 0
}

if [ "${WGOPILOT_SOURCE_ONLY:-0}" = "1" ]; then
    return 0 2>/dev/null || exit 0
fi

case "$1" in
    --source-only)
        return 0 2>/dev/null || exit 0
        ;;
esac

# Standalone CLI execution only: clean PID-scoped temps/locks on EXIT/signals (never alter caller trap when sourced)
_dom_cleanup_tmps() {
    rm -f /tmp/wgopilot_cidrs_restore.$$.tmp /tmp/wgp_disc_$$.txt /tmp/wgopilot_bypass_nft.$$.tmp /tmp/wgopilot_bypass.conf.tmp.$$ /tmp/wgopilot_cidrs.tmp.$$ /tmp/wgp_probe_vpn_$$.hdr /tmp/wgp_probe_wan_$$.hdr "${APP_CATALOG_FILE:-/etc/wgopilot/app_catalog.conf}.tmp.$$" "${DOMAINS_CONF:-/etc/wgopilot_domains.conf}.tmp.$$" 2>/dev/null
    [ "${_DOM_LOCK_HELD_BY_ME:-0}" = "1" ] && rm -rf /tmp/wgopilot_domain_bypass.lock.d 2>/dev/null
}
trap '_dom_cleanup_tmps' EXIT INT TERM HUP

case "$1" in
    --apply)
        apply_bypass_rules "$2"
        exit $?
        ;;
    --add|--add-domain)
        raw_in=$(printf '%s' "$2" | tr '\r,' '  ')
        if [ -z "$(printf '%s' "$raw_in" | tr -d ' ')" ]; then
            echo "Usage: domain_bypass.sh --add-domain <domain|cidr|service>" >&2
            exit 1
        fi
        rc_all=0
        batch_targets=""
        for t_in in $raw_in; do
            [ -z "$t_in" ] && continue
            clean_c=$(validate_and_clean_cidr "$t_in")
            clean_d=$(validate_and_clean_domain "$t_in")
            if [ -n "$clean_c" ]; then
                batch_targets="${batch_targets} ${clean_c}"
            elif [ -n "$clean_d" ]; then
                batch_targets="${batch_targets} ${clean_d}"
            else
                disc=$(discover_service_domains "$t_in")
                if [ -n "$disc" ]; then
                    batch_targets="${batch_targets} ${disc}"
                else
                    echo "❌ Invalid target: $t_in. Enter a domain (netflix.com), CIDR (1.2.3.4/32), or preset (e.g. netflix, prime)." >&2
                    rc_all=1
                fi
            fi
        done
        if [ -n "$batch_targets" ]; then
            add_rules "$batch_targets"
            _ar_rc=$?
            [ "$_ar_rc" -eq 1 ] && rc_all=1
        fi
        exit "$rc_all"
        ;;
    --remove-domain|--del-domain)
        if [ -z "$2" ]; then
            echo "Usage: domain_bypass.sh --remove-domain <domain|cidr|index>" >&2
            exit 1
        fi
        remove_rule "$2"
        exit $?
        ;;
    --list-domains)
        if [ -s "$DOMAINS_CONF" ]; then
            grep -v '^[[:space:]]*#' "$DOMAINS_CONF" 2>/dev/null | grep -v '^[[:space:]]*$'
        fi
        exit 0
        ;;
    --discover)
        discover_service_domains "$2"
        exit $?
        ;;
    --discover-json)
        discover_service_domains_json "$2"
        exit $?
        ;;
    --test-json)
        test_domain_vpn_vs_wan "$2" "json"
        exit $?
        ;;
    --test-domain)
        if [ -n "$2" ]; then
            test_domain_vpn_vs_wan "$2" "text"
        else
            test_domain_wizard
        fi
        exit $?
        ;;
    --flush)
        flush_bypass_cache "${2:-1}"
        exit $?
        ;;
    --clear|--clear-all|--teardown)
        clear_all_bypass_rules
        exit $?
        ;;
    --save-cache)
        save_bypass_v4_cache
        exit $?
        ;;
    --aggregate)
        aggregate_cidrs
        exit $?
        ;;
    --install-dnsmasq-full)
        install_dnsmasq_full_json
        exit $?
        ;;
    --validate-cidr)
        validate_and_clean_cidr "$2"
        exit $?
        ;;
    *)
        domain_menu
        exit $?
        ;;
esac
