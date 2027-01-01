#!/bin/sh
# ==============================================================================
# WGOPilot™ Helper Sub-Library: Cryptographic Key Masking & Strict Input Validators (validators.sh)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Sourced automatically by helpers/common.sh
# ==============================================================================

# ==============================================================================
# Cryptographic Key & Input Helpers
# ==============================================================================

mask_key() {
    local key="$1"
    if [ -z "$key" ]; then
        echo "(None)"
    elif [ ${#key} -eq 44 ]; then
        echo "🔒 Protected (44c)"
    else
        echo "🔒 Protected (${#key}c)"
    fi
}

is_wireguard_key_valid() {
    local key="$1"
    _val_has_newline "$key" && return 1
    key=$(_val_trim_invisible "$key")
    [ -z "$key" ] && return 1
    [ ${#key} -ne 44 ] && return 1

    if command -v wg >/dev/null 2>&1; then
        local derived_pub=$(echo "$key" | wg pubkey 2>/dev/null)
        if [ -n "$derived_pub" ] && [ ${#derived_pub} -eq 44 ]; then
            return 0
        fi
        # If input was already a public key (cannot derive pubkey from pubkey)
        case "$key" in
            *[!a-zA-Z0-9/+=]*) return 1 ;;
            *=)
                case "${key%?}" in *=*) return 1 ;; esac
                return 0
                ;;
            *) return 1 ;;
        esac
    fi
    case "$key" in
        *[!a-zA-Z0-9/+=]*) return 1 ;;
        *=)
            case "${key%?}" in *=*) return 1 ;; esac
            return 0
            ;;
        *) return 1 ;;
    esac
}

is_wireguard_private_key_valid() {
    local key="$1"
    [ -z "$key" ] && return 1
    [ ${#key} -ne 44 ] && return 1

    if command -v wg >/dev/null 2>&1; then
        local derived_pub=$(echo "$key" | wg pubkey 2>/dev/null)
        if [ -n "$derived_pub" ] && [ ${#derived_pub} -eq 44 ]; then
            return 0
        fi
        return 1
    fi

    case "$key" in
        *[!a-zA-Z0-9/+=]*) return 1 ;;
        *=)
            case "${key%?}" in *=*) return 1 ;; esac
            return 0
            ;;
        *) return 1 ;;
    esac
}

# Validate non-empty JSON file (rejects HTML, empty []/{}, truncated delimiters, and syntax errors)
is_valid_json_file() {
    local j_file="$1"
    [ -s "$j_file" ] || return 1
    grep -qiE '<(html|!doctype|head|script)' "$j_file" 2>/dev/null && return 1
    awk '
        BEGIN { first = ""; last = ""; nonws = 0 }
        {
            s = $0
            gsub(/[ \t\r\n]+/, "", s)
            if (length(s) > 0) {
                if (first == "") first = substr(s, 1, 1)
                last = substr(s, length(s), 1)
                nonws += length(s)
            }
        }
        END {
            if (nonws <= 2) exit 1
            if (first == "[" && last == "]") exit 0
            if (first == "{" && last == "}") exit 0
            exit 1
        }
    ' "$j_file" 2>/dev/null || return 1
    if command -v jq >/dev/null 2>&1; then
        jq -e 'length > 0' "$j_file" >/dev/null 2>&1 || return 1
    elif command -v jsonfilter >/dev/null 2>&1; then
        jsonfilter -i "$j_file" -e '@' >/dev/null 2>&1 || return 1
    fi
    return 0
}


# ==============================================================================
# Universal Input Validation Engine
# ==============================================================================

_val_has_newline() {
    case "$1" in
        *"
"*) return 0 ;;
    esac
    return 1
}

_val_trim_invisible() {
    printf '%s\n' "$1" | LC_ALL=C awk '
    {
        s = $0
        gsub(/\342\200[\213\214\215]/, "", s)
        gsub(/\357\273\277/, "", s)
        gsub(/\302\240/, "", s)
        sub(/^[ \t\r]+/, "", s)
        sub(/[ \t\r]+$/, "", s)
        printf "%s", s
        exit 0
    }' 2>/dev/null
}

is_valid_ipv4() {
    local ip="$1"
    _val_has_newline "$ip" && return 1
    case "$ip" in
        *[!0-9.]*) ip=$(_val_trim_invisible "$ip") ;;
    esac
    [ -z "$ip" ] && return 1
    case "$ip" in
        *[!0-9.]*|.*|*.|*..*) return 1 ;;
    esac
    local o1 o2 o3 o4 rest
    o1="${ip%%.*}"
    rest="${ip#*.}"
    [ "$rest" = "$ip" ] && return 1

    o2="${rest%%.*}"
    rest="${rest#*.}"
    [ "$rest" = "${ip#*.}" ] && return 1

    o3="${rest%%.*}"
    o4="${rest#*.}"
    [ "$o4" = "$rest" ] && return 1

    case "$o4" in
        *.*) return 1 ;;
    esac

    [ -z "$o1" ] || [ -z "$o2" ] || [ -z "$o3" ] || [ -z "$o4" ] && return 1
    [ "$o1" -ge 0 ] && [ "$o1" -le 255 ] && \
    [ "$o2" -ge 0 ] && [ "$o2" -le 255 ] && \
    [ "$o3" -ge 0 ] && [ "$o3" -le 255 ] && \
    [ "$o4" -ge 0 ] && [ "$o4" -le 255 ] 2>/dev/null || return 1
    return 0
}

is_valid_ipv4_cidr() {
    local cidr="$1"
    _val_has_newline "$cidr" && return 1
    case "$cidr" in
        *[!0-9./]*) cidr=$(_val_trim_invisible "$cidr") ;;
    esac
    [ -z "$cidr" ] && return 1
    case "$cidr" in
        */*/*|*/*[!0-9]*) return 1 ;;
        */*) ;;
        *) return 1 ;;
    esac
    local ip="${cidr%/*}"
    local mask="${cidr#*/}"
    [ -z "$mask" ] && return 1
    is_valid_ipv4 "$ip" || return 1
    case ".$ip." in
        *.0[0-9]*) return 1 ;;
    esac
    case "$mask" in
        0[0-9]*) return 1 ;;
    esac
    [ "$mask" -ge 0 ] && [ "$mask" -le 32 ] 2>/dev/null || return 1
    return 0
}

is_valid_ipv6() {
    local ip="$1"
    [ -z "$ip" ] && return 1
    case "$ip" in
        *:*:*) ;;
        *) return 1 ;;
    esac
    case "$ip" in
        *:::*) return 1 ;;
        *[!0-9a-fA-F:]*) return 1 ;;
        :[!:]*) return 1 ;;
        *[!:]:) return 1 ;;
    esac
    printf '%s\n' "$ip" | awk '
    {
        n_dbl = gsub(/::/, "::")
        if (n_dbl > 1) exit 1
        c = split($0, parts, ":")
        non_empty = 0
        for (i = 1; i <= c; i++) {
            if (length(parts[i]) > 4) exit 1
            if (parts[i] != "") non_empty++
        }
        if (n_dbl == 0 && (c != 8 || non_empty != 8)) exit 1
        if (n_dbl == 1 && non_empty > 7) exit 1
        exit 0
    }' || return 1
    return 0
}

is_valid_ipv6_cidr() {
    local cidr="$1"
    [ -z "$cidr" ] && return 1
    case "$cidr" in
        */*/*) return 1 ;;
        */*) ;;
        *) return 1 ;;
    esac
    local ip="${cidr%/*}"
    local mask="${cidr#*/}"
    [ -z "$mask" ] && return 1
    is_valid_ipv6 "$ip" || return 1
    case "$mask" in
        ''|*[!0-9]*) return 1 ;;
    esac
    [ "$mask" -ge 0 ] && [ "$mask" -le 128 ] 2>/dev/null || return 1
    return 0
}

is_valid_ip() {
    is_valid_ipv4 "$1" || is_valid_ipv6 "$1"
}

is_valid_cidr() {
    is_valid_ipv4_cidr "$1" || is_valid_ipv6_cidr "$1"
}

is_valid_port() {
    local port="$1"
    _val_has_newline "$port" && return 1
    case "$port" in
        *[!0-9]*) port=$(_val_trim_invisible "$port") ;;
    esac
    [ -z "$port" ] && return 1
    [ "${#port}" -gt 5 ] && return 1
    case "$port" in
        *[!0-9]*) return 1 ;;
    esac
    [ "$port" -ge 1 ] && [ "$port" -le 65535 ] 2>/dev/null || return 1
    return 0
}

is_valid_domain() {
    local d="$1"
    _val_has_newline "$d" && return 1
    case "$d" in
        *[!a-zA-Z0-9.-]*) d=$(_val_trim_invisible "$d") ;;
    esac
    [ -z "$d" ] && return 1
    [ ${#d} -gt 253 ] && return 1
    case "$d" in *"
"*) return 1 ;; esac
    if printf '%s\n' "$d" | grep -qE '^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+[a-zA-Z]{2,}$'; then
        return 0
    fi
    printf '%s\n' "$d" | grep -qiE '^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+xn--[a-zA-Z0-9]([a-zA-Z0-9-]{0,57}[a-zA-Z0-9])?$'
}

is_valid_mac() {
    local mac="$1"
    [ -z "$mac" ] && return 1
    case "$mac" in *"
"*) return 1 ;; esac
    printf '%s\n' "$mac" | grep -qiE '^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$'
}

is_valid_ipv4_or_cidr() {
    is_valid_ipv4 "$1" || is_valid_ipv4_cidr "$1"
}

is_uint() {
    [ -n "$1" ] && case "$1" in *[!0-9]*) return 1 ;; *) return 0 ;; esac
}

is_valid_hostname() {
    is_valid_ipv4 "$1" || is_valid_domain "$1"
}

is_reserved_airport_code() {
    local code=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
    [ ${#code} -eq 3 ] || return 1
    echo "$code" | grep -qE '^[a-z]{3}$' || return 1
    local ap_file="${AIRPORTS_FILE:-${HELPERS_DIR}/airports.txt}"
    [ -f "$ap_file" ] && grep -qi "=${code}$" "$ap_file" 2>/dev/null
}

is_valid_alias_name() {
    local al=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
    [ -z "$al" ] && return 1
    case "$al" in
        0|q|help|connect|disconnect|status|audit|debug|settings|server|standby|repair) return 1 ;;
    esac
    echo "$al" | grep -qE '^[a-z0-9][a-z0-9_-]{1,15}$' || return 1
    if is_reserved_airport_code "$al"; then
        return 2
    fi
    return 0
}

is_valid_country_code() {
    case "$1" in
        [a-zA-Z][a-zA-Z]) return 0 ;;
        *) return 1 ;;
    esac
}

is_valid_peer_name() {
    local _pn="$1"
    [ -z "$_pn" ] && return 1
    case "$_pn" in *"
"*) return 1 ;; esac
    printf '%s\n' "$_pn" | grep -qE '^[a-zA-Z0-9][a-zA-Z0-9_-]{1,31}$'
}

is_valid_hook_path() {
    local hp="$1"
    _val_has_newline "$hp" && return 1
    [ -z "$hp" ] && return 1
    case "$hp" in
        *"
"*|*..*|*\;*|*\&*|*\|*|*\$*|*\>*|*\<*|*\`*|*\'*|*\"*|*\\*|*\(*) return 1 ;;
    esac
    printf '%s\n' "$hp" | grep -qE '^/(etc|usr/share)/wgopilot/[A-Za-z0-9._/-]{1,140}$'
}

is_valid_http_url() {
    local u="$1"
    _val_has_newline "$u" && return 1
    case "$u" in
        *[[:space:]]*|*[!a-zA-Z0-9:/._?\&=%+-]*) u=$(_val_trim_invisible "$u") ;;
    esac
    [ -z "$u" ] && return 1
    case "$u" in
        *"
"*|*[[:space:]]*|*\'*|*\"*|*\`*|*\$*|*\;*|*\<*|*\>*|*\|*|*\\*) return 1 ;;
    esac
    printf '%s\n' "$u" | grep -qE '^https?://[A-Za-z0-9.-]+(:[0-9]{1,5})?(/.*)?$'
}

is_valid_discord_webhook() {
    local _dw="$1"
    [ -z "$_dw" ] && return 1
    case "$_dw" in *"
"*) return 1 ;; esac
    printf '%s\n' "$_dw" | grep -qE '^https://(ptb\.|canary\.)?discord(app)?\.com/api/webhooks/[0-9]+/[A-Za-z0-9_-]+$'
}

is_valid_telegram_token() {
    local _tt="$1"
    [ -z "$_tt" ] && return 1
    case "$_tt" in *"
"*) return 1 ;; esac
    printf '%s\n' "$_tt" | grep -qE '^[0-9]{6,12}:[A-Za-z0-9_-]{30,50}$'
}

is_valid_telegram_chat_id() {
    local _tc="$1"
    [ -z "$_tc" ] && return 1
    case "$_tc" in *"
"*) return 1 ;; esac
    printf '%s\n' "$_tc" | grep -qE '^-?[0-9]{5,20}$'
}

is_valid_ntfy_topic() {
    local _nt="$1"
    [ -z "$_nt" ] && return 1
    case "$_nt" in *"
"*) return 1 ;; esac
    printf '%s\n' "$_nt" | grep -qE '^[A-Za-z0-9_-]{3,64}$'
}

is_valid_zerotier_nwid() {
    local nwid=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
    [ -n "$nwid" ] && [ "${#nwid}" -eq 16 ] && echo "$nwid" | grep -qE '^[0-9a-f]{16}$'
}

is_valid_tailscale_key() {
    local k=$(printf '%s' "$1" | tr -d ' \t\r\n')
    [ -n "$k" ] && echo "$k" | grep -qE '^tskey-(auth-)?[a-zA-Z0-9_-]{10,128}$'
}

is_valid_wgp_code() {
    local c=$(printf '%s' "$1" | tr 'a-z' 'A-Z' | tr -d ' \t\r\n')
    if [ "$(get_config_value "DEBUG_PERMANENT_UNLOCK" "0")" = "1" ] && { [ -z "$c" ] || [ "$c" = "PERMANENT" ] || [ "$c" = "UNLOCKED" ]; }; then
        return 0
    fi
    echo "$c" | grep -qE '^((WG[OP]-?)?[A-Z0-9]{4}-?[A-Z0-9]{4}|[A-Z0-9-]{20,40})$'
}

read_masked_input() {
    local prompt="$1"

    if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
        (
            old_tty=$(stty -g 2>/dev/null)
            _rmi_restore() { [ -n "$old_tty" ] && stty "$old_tty" 2>/dev/null; }
            trap '_rmi_restore; printf "\n" >&2; exit 130' INT TERM HUP
            masked_val=""
            _nl=$(printf '\n_')
            _nl="${_nl%_}"
            _cr=$(printf '\r')
            _del=$(printf '\177')
            _bs=$(printf '\b')
            _eot=$(printf '\004')
            printf "%s" "$prompt" >&2
            stty -echo -icanon min 1 time 0 2>/dev/null

            while true; do
                char=$(dd bs=1 count=1 2>/dev/null; printf 'x')
                if [ "$char" = "x" ]; then
                    printf "\n" >&2
                    break
                fi
                char="${char%x}"
                if [ "$char" = "$_nl" ] || [ "$char" = "$_cr" ] || [ "$char" = "$_eot" ]; then
                    printf "\n" >&2
                    break
                elif [ "$char" = "$_del" ] || [ "$char" = "$_bs" ]; then
                    if [ -n "$masked_val" ]; then
                        masked_val="${masked_val%?}"
                        printf "\b \b" >&2
                    fi
                else
                    masked_val="${masked_val}${char}"
                    printf "*" >&2
                fi
            done
            _rmi_restore
            trap - INT TERM HUP
            printf '%s\n' "$masked_val"
            unset -v masked_val char
        )
        return $?
    else
        local masked_val=""
        printf "%s" "$prompt" >&2
        IFS= read -r masked_val || { printf "\n" >&2; return 1; }
        printf '%s\n' "$masked_val"
        unset -v masked_val
    fi
}

is_lan_subnet_collision() {
    local cand_raw="$1"
    local cand_ip="${cand_raw%/*}"
    is_valid_ipv4 "$cand_ip" || return 1
    local cand_cidr="${cand_ip}/32"
    is_valid_ipv4_cidr "$cand_raw" && cand_cidr="$cand_raw"

    local lan_ip=""
    if command -v detect_lan_ip >/dev/null 2>&1; then
        lan_ip=$(detect_lan_ip 2>/dev/null)
    fi
    [ -z "$lan_ip" ] && lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null)
    lan_ip="${lan_ip%%/*}"
    if is_valid_ipv4 "$lan_ip" && [ "$cand_ip" = "$lan_ip" ]; then
        return 0
    fi

    local lan_cidr=""
    if command -v get_lan_cidr >/dev/null 2>&1; then
        lan_cidr=$(get_lan_cidr 2>/dev/null)
    fi
    if [ -n "$lan_cidr" ] && command -v cidrs_overlap >/dev/null 2>&1; then
        cidrs_overlap "$cand_cidr" "$lan_cidr" && return 0
    elif is_valid_ipv4 "$lan_ip"; then
        local cand_p="${cand_ip%.*}"
        local lan_p="${lan_ip%.*}"
        [ -n "$cand_p" ] && [ "$cand_p" = "$lan_p" ] && return 0
    fi

    local wan_dev=""
    if command -v detect_wan_dev >/dev/null 2>&1; then
        wan_dev=$(detect_wan_dev 2>/dev/null)
    fi
    if [ -n "$wan_dev" ]; then
        local wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {sub(/\/.*/, "", $2); print $2; exit}')
        if is_valid_ipv4 "$wan_ip" && [ "$cand_ip" = "$wan_ip" ]; then
            return 0
        fi
    fi
    return 1
}

_probe_vpn_preflight() {
    local fpath="$1"
    local is_ovpn="${2:-0}"
    local s_addr="$3"

    local lan_cidr=""
    if command -v get_lan_cidr >/dev/null 2>&1; then
        lan_cidr=$(get_lan_cidr 2>/dev/null)
    fi
    [ -z "$lan_cidr" ] && lan_cidr="192.168.1.0/24"

    local check_addrs="${s_addr}"
    if [ "$is_ovpn" = "1" ] && [ -z "$check_addrs" ]; then
        check_addrs=$(awk '{sub(/\r$/,"")} /^[ \t]*ifconfig[ \t]+/ {print $2}' "$fpath" 2>/dev/null)
    fi

    if [ -n "$check_addrs" ]; then
        local ca_tok ca_ip
        for ca_tok in $(printf '%s' "$check_addrs" | tr ',' ' '); do
            [ -z "$ca_tok" ] && continue
            ca_ip="${ca_tok%/*}"
            if is_lan_subnet_collision "$ca_ip" || { command -v cidrs_overlap >/dev/null 2>&1 && cidrs_overlap "$ca_tok" "$lan_cidr"; }; then
                VPN_PROFILE_ERR="Profile internal Address overlaps router LAN subnet ($(command -v get_lan_cidr >/dev/null 2>&1 && get_lan_cidr 2>/dev/null || echo "$lan_cidr"))"
                return 1
            fi
        done
    fi

    local pf_host=""
    if [ "$is_ovpn" = "1" ]; then
        pf_host=$(awk '{sub(/\r$/,"")} /^[ \t]*remote[ \t]+/ {print $2; exit}' "$fpath" 2>/dev/null)
        pf_host="${pf_host#[}"
        pf_host="${pf_host%]}"
    else
        local raw_ep=$(parse_conf_value "$fpath" "Endpoint")
        pf_host=$(parse_endpoint_host "$raw_ep")
    fi
    case "$pf_host" in *.*.*.*:*) pf_host="${pf_host%:*}" ;; esac
    VPN_PREFLIGHT_HOST="$pf_host"
    VPN_PREFLIGHT_REACHABLE=0
    if [ -n "$pf_host" ]; then
        local pf_ip=""
        if is_valid_ipv4 "$pf_host" || is_valid_ipv6 "$pf_host"; then
            pf_ip="$pf_host"
        elif command -v resolve_domain_ip >/dev/null 2>&1; then
            pf_ip=$(resolve_domain_ip "$pf_host" 2>/dev/null)
        fi
        if [ -n "$pf_ip" ]; then
            if ping -c 1 -W 2 "$pf_ip" >/dev/null 2>&1 || ping -c 1 -w 2 "$pf_ip" >/dev/null 2>&1; then
                VPN_PREFLIGHT_REACHABLE=1
            fi
        fi
    fi
    export VPN_PREFLIGHT_HOST
    export VPN_PREFLIGHT_REACHABLE
    return 0
}

_validate_wg_endpoint() {
    local s_ep="$1"
    local lan_ip="$2"
    local ep_host=$(parse_endpoint_host "$s_ep")
    local ep_port=$(parse_endpoint_port "$s_ep")
    case "$s_ep" in
        \[*\]:*)
            if [ -z "$ep_port" ] || ! is_valid_port "$ep_port"; then
                VPN_PROFILE_ERR="Invalid Endpoint port '${ep_port}' in '${s_ep}' (must be 1-65535)."
                return 1
            fi
            ;;
        *:*:*)
            ;;
        *:*)
            if [ -z "$ep_port" ] || ! is_valid_port "$ep_port"; then
                VPN_PROFILE_ERR="Invalid Endpoint port '${ep_port}' in '${s_ep}' (must be 1-65535)."
                return 1
            fi
            ;;
    esac
    if [ -z "$ep_host" ] || { ! is_valid_ipv4 "$ep_host" && ! is_valid_ipv6 "$ep_host" && ! is_valid_domain "$ep_host"; }; then
        VPN_PROFILE_ERR="Invalid Endpoint host '${ep_host}' (must be a valid IPv4, IPv6, or domain name)."
        return 1
    fi
    if is_valid_ipv4 "$ep_host"; then
        case "$ep_host" in
            0.0.0.0|127.*|255.255.255.255)
                VPN_PROFILE_ERR="Invalid Endpoint IP '${ep_host}' (loopback/broadcast rejected)."
                return 1
                ;;
        esac
        if [ -n "$lan_ip" ] && [ "$ep_host" = "$lan_ip" ]; then
            VPN_PROFILE_ERR="Invalid Endpoint IP '${ep_host}' (collides with router LAN IP ${lan_ip})."
            return 1
        fi
    fi
    return 0
}

_extract_wg_block_key() {
    local fpath="$1"
    local blk_type="$2"
    local blk_idx="$3"
    local key_lc="$4"
    local multi="${5:-0}"
    awk -v bt="$blk_type" -v bi="$blk_idx" -v klc="$key_lc" -v multi="$multi" '
    {
        sub(/\r$/, "")
        t = $0
        sub(/^[ \t]+/, "", t)
        if (t ~ /^$/ || t ~ /^[#;]/) next
        if (t ~ /^\[/) {
            hdr = tolower(t)
            sub(/[ \t]*[#;].*$/, "", hdr)
            sub(/[ \t]+$/, "", hdr)
            if (hdr == "[interface]") { ic++; cur = (bt == "interface" && ic == bi) ? 1 : 0 }
            else if (hdr == "[peer]") { pc++; cur = (bt == "peer" && pc == bi) ? 1 : 0 }
            else { cur = 0 }
            next
        }
        if (!cur) next
        eq = index($0, "=")
        if (eq == 0) next
        lhs = tolower(substr($0, 1, eq - 1))
        gsub(/^[ \t]+|[ \t]+$/, "", lhs)
        if (lhs == klc) {
            val = substr($0, eq + 1)
            sub(/[ \t]*[#;].*$/, "", val)
            gsub(/^[ \t]+|[ \t]+$/, "", val)
            if (val != "") {
                print val
                if (multi != 1) exit
            }
        }
    }' "$fpath" 2>/dev/null
}

validate_vpn_profile_file() {
    local fpath="$1"
    local is_ovpn="${2:-0}"
    local run_preflight_probe="${3:-0}"
    VPN_PROFILE_ERR=""

    if [ ! -f "$fpath" ]; then
        VPN_PROFILE_ERR="Profile file not found."
        return 1
    fi

    case "$fpath" in
        *.ovpn) is_ovpn=1 ;;
    esac

    # Strip leading UTF-8 BOM if present and file is writable
    if [ -w "$fpath" ]; then
        if type strip_utf8_bom >/dev/null 2>&1; then
            strip_utf8_bom "$fpath" 2>/dev/null || true
        else
            local _bom_tmp="${fpath}.bom.$$" _bom_str
            _bom_str=$(printf '\357\273\277')
            if sed "1s/^${_bom_str}//" "$fpath" > "$_bom_tmp" 2>/dev/null && ! cmp -s "$fpath" "$_bom_tmp" 2>/dev/null; then
                mv -f "$_bom_tmp" "$fpath" 2>/dev/null || rm -f "$_bom_tmp" 2>/dev/null
            else
                rm -f "$_bom_tmp" 2>/dev/null
            fi
        fi
    fi

    local lan_ip=""
    if command -v detect_lan_ip >/dev/null 2>&1; then
        lan_ip=$(detect_lan_ip 2>/dev/null)
    fi
    [ -z "$lan_ip" ] && lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null)
    lan_ip="${lan_ip%%/*}"

    if [ "$is_ovpn" = "1" ]; then
        if ! grep -qiE '^[[:space:]]*(remote[[:space:]]+|<ca>|client|dev[[:space:]]+)' "$fpath" 2>/dev/null; then
            VPN_PROFILE_ERR="Invalid .ovpn file: missing remote/client/dev directives."
            return 1
        fi
        local rem_lines
        rem_lines=$(awk '{sub(/\r$/,"")} /^[ \t]*remote[ \t]+/ {print $2 "|" $3}' "$fpath" 2>/dev/null)
        if [ -z "$rem_lines" ]; then
            VPN_PROFILE_ERR="Invalid .ovpn file: missing 'remote <host> [port]' server directive."
            return 1
        fi
        local rl r_host r_port
        for rl in $rem_lines; do
            r_host=$(printf '%s' "$rl" | cut -d'|' -f1)
            r_port=$(printf '%s' "$rl" | cut -d'|' -f2)
            r_host="${r_host#[}"
            r_host="${r_host%]}"
            if ! is_valid_ipv4 "$r_host" && ! is_valid_ipv6 "$r_host" && ! is_valid_domain "$r_host"; then
                VPN_PROFILE_ERR="Invalid OpenVPN remote host '${r_host}' (must be a valid IPv4, IPv6, or domain)."
                return 1
            fi
            if is_valid_ipv4 "$r_host"; then
                case "$r_host" in
                    0.0.0.0|127.*|255.255.255.255)
                        VPN_PROFILE_ERR="Invalid OpenVPN remote IP '${r_host}' (loopback/bogon address rejected)."
                        return 1
                        ;;
                esac
                if [ -n "$lan_ip" ] && [ "$r_host" = "$lan_ip" ]; then
                    VPN_PROFILE_ERR="Invalid OpenVPN remote IP '${r_host}' (collides with router LAN IP ${lan_ip})."
                    return 1
                fi
            fi
            if [ -n "$r_port" ]; then
                case "$r_port" in
                    udp*|tcp*) ;;
                    *)
                        if ! is_valid_port "$r_port"; then
                            VPN_PROFILE_ERR="Invalid OpenVPN remote port '${r_port}' (must be 1-65535)."
                            return 1
                        fi
                        ;;
                esac
            fi
        done

        local dns_opts
        dns_opts=$(awk '{sub(/\r$/,"")} /^[ \t]*dhcp-option[ \t]+DNS[ \t]+/ {print $3}' "$fpath" 2>/dev/null)
        local d_ip
        for d_ip in $dns_opts; do
            if ! is_valid_ip "$d_ip" || [ "$d_ip" = "0.0.0.0" ] || [ "$d_ip" = "255.255.255.255" ]; then
                VPN_PROFILE_ERR="Invalid OpenVPN dhcp-option DNS IP '${d_ip}'."
                return 1
            fi
        done
        if [ "$run_preflight_probe" = "1" ]; then
            _probe_vpn_preflight "$fpath" 1 "" || return 1
        fi
        return 0
    fi

    # WireGuard .conf validation (per-block [Interface] and [Peer] parsing)
    if ! grep -qiE '^[[:space:]]*\[Interface\]' "$fpath" 2>/dev/null || ! grep -qiE '^[[:space:]]*\[Peer\]' "$fpath" 2>/dev/null; then
        VPN_PROFILE_ERR="Missing required [Interface] or [Peer] section in .conf file."
        return 1
    fi

    local bad_dir
    bad_dir=$(awk '
    {
        sub(/\r$/, "")
        t = $0
        sub(/^[ \t]+/, "", t)
        if (t ~ /^$/ || t ~ /^[#;\[]/) next
        eq = index(t, "=")
        if (eq == 0) next
        raw_k = substr(t, 1, eq - 1)
        gsub(/^[ \t]+|[ \t]+$/, "", raw_k)
        k = tolower(raw_k)
        if (k == "preup" || k == "postup" || k == "predown" || k == "postdown" || k == "saveconfig") {
            print raw_k
            exit
        }
    }' "$fpath" 2>/dev/null)
    if [ -n "$bad_dir" ]; then
        VPN_PROFILE_ERR="Forbidden WireGuard directive '${bad_dir}' rejected for security reasons (PreUp/PostUp/PreDown/PostDown/SaveConfig are not allowed)."
        return 1
    fi

    local s_priv=$(_extract_wg_block_key "$fpath" "interface" 1 "privatekey" 0 | tr -d ' \t\r' | head -n1)
    if [ -z "$s_priv" ] || [ "$s_priv" = "VAULT_MANAGED" ] || echo "$s_priv" | grep -q '^VAULT_MANAGED:'; then
        if command -v vault_resolve_conf_private_key >/dev/null 2>&1; then
            local _r_priv=$(vault_resolve_conf_private_key "$fpath" 2>/dev/null)
            [ -n "$_r_priv" ] && s_priv="$_r_priv"
            unset -v _r_priv
        fi
    fi
    local s_addr=$(_extract_wg_block_key "$fpath" "interface" 1 "address" 1 | tr ',\r\t\n' '    ' | awk '{for(i=1;i<=NF;i++) printf "%s%s", $i, (i==NF?"":" "); print ""}')
    local s_dns=$(_extract_wg_block_key "$fpath" "interface" 1 "dns" 1 | tr ',\r\t\n' '    ' | awk '{for(i=1;i<=NF;i++) printf "%s%s", $i, (i==NF?"":" "); print ""}')
    local s_mtu=$(_extract_wg_block_key "$fpath" "interface" 1 "mtu" 0 | tr -d ' \t\r' | head -n1)
    if [ -n "$s_mtu" ]; then
        if ! is_uint "$s_mtu" || [ "$s_mtu" -lt "${DEFAULT_MTU_MIN:-1200}" ] || [ "$s_mtu" -gt "${DEFAULT_MTU_MAX:-1500}" ] 2>/dev/null; then
            VPN_PROFILE_ERR="Invalid Interface MTU '${s_mtu}' (must be ${DEFAULT_MTU_MIN:-1200}-${DEFAULT_MTU_MAX:-1500})."
            unset -v s_priv
            return 1
        fi
    fi

    if [ -n "$s_priv" ] && [ "$s_priv" != "YOUR_CLIENT_PRIVATE_KEY" ]; then
        case "$s_priv" in
            VAULT_MANAGED:*) ;;
            *)
                if ! is_wireguard_private_key_valid "$s_priv"; then
                    VPN_PROFILE_ERR="Invalid Interface PrivateKey (must be 44-character Base64 ending in '=')."
                    unset -v s_priv
                    return 1
                fi
                ;;
        esac
    fi
    unset -v s_priv

    if [ -n "$s_addr" ]; then
        local clean_addrs=$(printf '%s' "$s_addr" | tr ',' ' ')
        local a_tok a_ip a_mask o1
        for a_tok in $clean_addrs; do
            [ -z "$a_tok" ] && continue
            a_ip="${a_tok%/*}"
            a_mask=""
            case "$a_tok" in */*) a_mask="${a_tok#*/}" ;; esac
            if echo "$a_ip" | grep -q ':'; then
                if ! is_valid_ipv6 "$a_ip"; then
                    VPN_PROFILE_ERR="Invalid IPv6 tunnel Address '${a_tok}'."
                    return 1
                fi
                if [ -n "$a_mask" ]; then
                    if ! is_uint "$a_mask" || [ "$a_mask" -lt 1 ] || [ "$a_mask" -gt 128 ] 2>/dev/null; then
                        VPN_PROFILE_ERR="Invalid IPv6 prefix '/${a_mask}' in Address '${a_tok}' (must be /1 to /128)."
                        return 1
                    fi
                fi
            else
                if ! is_valid_ipv4 "$a_ip"; then
                    VPN_PROFILE_ERR="Invalid IPv4 tunnel Address '${a_tok}' (octets must be 0-255)."
                    return 1
                fi
                if [ -n "$a_mask" ]; then
                    if ! is_uint "$a_mask" || [ "$a_mask" -lt 1 ] || [ "$a_mask" -gt 32 ] 2>/dev/null; then
                        VPN_PROFILE_ERR="Invalid IPv4 CIDR mask '/${a_mask}' in Address '${a_tok}' (must be /1 to /32)."
                        return 1
                    fi
                fi
                o1="${a_ip%%.*}"
                case "$a_ip" in
                    0.0.0.0|127.*|255.255.255.255)
                        VPN_PROFILE_ERR="Invalid tunnel Address '${a_tok}' (loopback/broadcast address not allowed)."
                        return 1
                        ;;
                esac
                if [ "${o1:-0}" -ge 224 ] && [ "${o1:-0}" -le 239 ] 2>/dev/null; then
                    VPN_PROFILE_ERR="Invalid tunnel Address '${a_tok}' (multicast range 224.0.0.0/4 not allowed)."
                    return 1
                fi
                if is_lan_subnet_collision "$a_tok"; then
                    VPN_PROFILE_ERR="Tunnel Address '${a_tok}' collides with the router's own LAN/WAN subnet (${lan_ip:-LAN}) and would lock out the Admin Web UI/SSH."
                    return 1
                fi
            fi
        done
    fi

    if [ -n "$s_dns" ]; then
        local clean_dns=$(printf '%s' "$s_dns" | tr ',' ' ')
        local d_tok
        for d_tok in $clean_dns; do
            [ -z "$d_tok" ] && continue
            if ! is_valid_ip "$d_tok" || [ "$d_tok" = "0.0.0.0" ] || [ "$d_tok" = "255.255.255.255" ]; then
                VPN_PROFILE_ERR="Invalid DNS server IP '${d_tok}' in .conf file."
                return 1
            fi
        done
    fi

    local peer_count
    peer_count=$(awk '{ sub(/\r$/, ""); t=$0; sub(/^[ \t]+/, "", t); hdr=tolower(t); sub(/[ \t]*[#;].*$/, "", hdr); sub(/[ \t]+$/, "", hdr); if (hdr == "[peer]") c++ } END { print c+0 }' "$fpath" 2>/dev/null)
    local p_idx=1
    while [ "$p_idx" -le "${peer_count:-1}" ]; do
        local p_ep=$(_extract_wg_block_key "$fpath" "peer" "$p_idx" "endpoint" 0 | tr -d ' \t\r' | head -n1)
        local p_pk=$(_extract_wg_block_key "$fpath" "peer" "$p_idx" "publickey" 0 | tr -d ' \t\r' | head -n1)
        local p_psk=$(_extract_wg_block_key "$fpath" "peer" "$p_idx" "presharedkey" 0 | tr -d ' \t\r' | head -n1)
        local p_aips=$(_extract_wg_block_key "$fpath" "peer" "$p_idx" "allowedips" 1 | tr ',\r\t\n' '    ' | awk '{for(i=1;i<=NF;i++) printf "%s%s", $i, (i==NF?"":" "); print ""}')

        if [ "$p_idx" -eq 1 ] && [ -z "$p_ep" ]; then
            unset -v p_psk
            VPN_PROFILE_ERR="Missing Peer Endpoint in .conf file."
            return 1
        fi
        if [ -n "$p_ep" ]; then
            if ! _validate_wg_endpoint "$p_ep" "$lan_ip"; then
                unset -v p_psk
                return 1
            fi
        fi

        if [ -z "$p_pk" ] || ! is_wireguard_key_valid "$p_pk"; then
            unset -v p_psk
            VPN_PROFILE_ERR="Invalid Peer PublicKey (must be 44-character Base64 ending in '=')."
            return 1
        fi

        if [ -n "$p_psk" ]; then
            case "$p_psk" in
                VAULT_MANAGED*)
                    if [ "$p_idx" -eq 1 ] && command -v vault_resolve_conf_preshared_key >/dev/null 2>&1; then
                        local _r_psk=$(vault_resolve_conf_preshared_key "$fpath" 2>/dev/null)
                        if [ -n "$_r_psk" ] && ! is_wireguard_key_valid "$_r_psk"; then
                            unset -v _r_psk p_psk
                            VPN_PROFILE_ERR="Invalid Peer PresharedKey (must be 44-character Base64 ending in '=')."
                            return 1
                        fi
                        unset -v _r_psk
                    fi
                    ;;
                *)
                    if ! is_wireguard_key_valid "$p_psk"; then
                        unset -v p_psk
                        VPN_PROFILE_ERR="Invalid Peer PresharedKey (must be 44-character Base64 ending in '=')."
                        return 1
                    fi
                    ;;
            esac
        fi
        unset -v p_psk

        if [ -n "$p_aips" ]; then
            local clean_aips=$(printf '%s' "$p_aips" | tr ',' ' ')
            local aip_tok
            for aip_tok in $clean_aips; do
                [ -z "$aip_tok" ] && continue
                if ! is_valid_cidr "$aip_tok"; then
                    VPN_PROFILE_ERR="Invalid AllowedIPs CIDR '${aip_tok}' (must be valid IPv4/0-32 or IPv6/0-128)."
                    return 1
                fi
            done
        fi

        p_idx=$((p_idx + 1))
    done

    if [ "$run_preflight_probe" = "1" ]; then
        _probe_vpn_preflight "$fpath" 0 "$s_addr" || return 1
    fi

    return 0
}


