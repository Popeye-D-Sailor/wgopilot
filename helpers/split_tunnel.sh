#!/bin/sh
# ==============================================================================
# Helper: Device Split-Tunneling & Bypass Manager (Policy-Based Routing)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

# Local Trap for Immediate RAM & Staging Temp Cleanup
trap 'rm -f /tmp/wgp_active_devices.$$ /tmp/wgp_active_ifaces.$$ "${DEVICE_NAMES_FILE:-/etc/wgopilot/device_names.txt}.tmp.$$" "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}.tmp.$$" "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}.tmp.$$" "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}.tmp.$$" "${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}.tmp.$$" "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}.tmp.$$" "${BYPASS_PRESETS_FILE:-/etc/wgopilot/bypass_presets.conf}.tmp.$$" 2>/dev/null' EXIT INT TERM HUP

DEVICE_NAMES_FILE="${DEVICE_NAMES_FILE:-/etc/wgopilot/device_names.txt}"

_utf8_trunc() {
    local _s="$1"
    local _max="${2:-14}"
    [ -z "$_s" ] && return 0
    printf '%s' "$_s" | tr '\r\n' '  ' | LC_ALL=C awk -v max="$_max" '
    BEGIN {
        for (i = 0; i < 256; i++) ord[sprintf("%c", i)] = i
    }
    {
        n = length($0); i = 1; cols = 0; out = ""
        while (i <= n) {
            b = ord[substr($0, i, 1)]
            if (b < 128) { clen = 1; w = 1 }
            else if (b >= 192 && b < 224) { clen = 2; w = 1 }
            else if (b >= 224 && b < 240) { clen = 3; w = 1 }
            else if (b >= 240 && b < 248) { clen = 4; w = 2 }
            else { i++; continue }
            if (i + clen - 1 > n) break
            if (cols + w > max) break
            out = out substr($0, i, clen)
            cols += w
            i += clen
        }
        printf "%s", out
    }'
}

get_friendly_device_name() {
    local q_mac=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
    local q_ip=$(printf '%s' "$2" | tr -d '\r\n ')
    local f_mac f_ip f_name
    if [ -f "$DEVICE_NAMES_FILE" ]; then
        while IFS='|' read -r f_mac f_ip f_name || [ -n "$f_mac" ]; do
            [ -z "$f_name" ] && continue
            f_mac=$(printf '%s' "$f_mac" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
            f_ip=$(printf '%s' "$f_ip" | tr -d '\r\n ')
            if [ -n "$q_mac" ] && [ "$q_mac" != "*" ] && [ "$f_mac" = "$q_mac" ]; then
                printf '%s' "$f_name"
                return 0
            fi
            if [ -n "$q_ip" ] && [ "$f_ip" = "$q_ip" ]; then
                printf '%s' "$f_name"
                return 0
            fi
        done < "$DEVICE_NAMES_FILE"
    fi
    # Read-only fallback: check cached firewall UCI for existing VPN-Bypass-<Name> rule (never write flash on reads)
    if [ -n "$q_ip" ]; then
        if [ "${_CACHED_UCI_FW_LOADED:-0}" != "1" ]; then
            _CACHED_UCI_FIREWALL=$(uci -q show firewall 2>/dev/null)
            _CACHED_UCI_FW_LOADED=1
        fi
        if [ -n "$_CACHED_UCI_FIREWALL" ]; then
            local dhcp_h="" fw_clean=""
            if [ "${_ST_CACHE_READY:-0}" = "1" ]; then
                [ -n "$_CACHED_DHCP_LEASES" ] && dhcp_h=$(printf '%s\n' "$_CACHED_DHCP_LEASES" | awk -v ip="$q_ip" '$3 == ip { print $4; exit }' 2>/dev/null)
            elif [ -s /tmp/dhcp.leases ]; then
                dhcp_h=$(awk -v ip="$q_ip" '$3 == ip { print $4; exit }' /tmp/dhcp.leases 2>/dev/null)
            fi
            fw_clean=$(printf '%s\n' "$_CACHED_UCI_FIREWALL" | awk -v ip="$q_ip" -v dh="$dhcp_h" '
                /^firewall\.[^.]+\.src_ip=/ {
                    sec = $0; sub(/^firewall\./, "", sec); sub(/\.src_ip=.*/, "", sec)
                    val = $0; sub(/^[^=]*=/, "", val); gsub(/^[\047\042]|[\047\042]$/, "", val)
                    if (val == ip && !(sec in seen)) { seen[sec] = 1; order[++cnt] = sec }
                    next
                }
                /^firewall\.[^.]+\.name=/ {
                    sec = $0; sub(/^firewall\./, "", sec); sub(/\.name=.*/, "", sec)
                    val = $0; sub(/^[^=]*=/, "", val); gsub(/^[\047\042]|[\047\042]$/, "", val)
                    rname[sec] = val
                    next
                }
                END {
                    for (i = 1; i <= cnt; i++) {
                        n = rname[order[i]]
                        if (n ~ /^VPN-Bypass-Net-/ || n !~ /^VPN-Bypass-/) continue
                        sub(/^VPN-Bypass-/, "", n)
                        gsub(/[\r\n|"]/, "", n)
                        if (n == "" || n ~ /^Device-/ || n ~ /^Client-/) continue
                        if (dh == "" || dh == "*" || n != dh) {
                            print n
                            exit
                        }
                    }
                }
            ' 2>/dev/null)
            if [ -n "$fw_clean" ]; then
                printf '%s' "$fw_clean"
                return 0
            fi
        fi
    fi
    if [ -n "$q_ip" ] && [ -s /etc/wgopilot/server/clients.db ]; then
        local wgs_n=$(awk -F'|' -v ip="$q_ip" '$2 == ip { print $1; exit }' /etc/wgopilot/server/clients.db 2>/dev/null)
        if [ -n "$wgs_n" ]; then
            printf '%s' "$wgs_n"
            return 0
        fi
    fi
    return 1
}

set_device_name() {
    local raw_mac=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
    local raw_ip=$(printf '%s' "$2" | tr -d '\r\n ')
    local raw_name=$(printf '%s' "$3" | tr -d '\r\n|"' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -z "$raw_mac" ] || [ "$raw_mac" = "*" ]; then
        if [ -n "$raw_ip" ] && [ -s /tmp/dhcp.leases ]; then
            local lease_mac=$(awk -v ip="$raw_ip" '$3 == ip { print $2; exit }' /tmp/dhcp.leases 2>/dev/null)
            [ -n "$lease_mac" ] && raw_mac=$(printf '%s' "$lease_mac" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
        fi
    fi
    if ! acquire_file_lock "device_names" 5; then
        return 1
    fi
    mkdir -p "$(dirname "$DEVICE_NAMES_FILE")" 2>/dev/null
    touch "$DEVICE_NAMES_FILE" 2>/dev/null
    local tmp_f="${DEVICE_NAMES_FILE}.tmp.$$" _dn_u
    _dn_u=$(umask)
    umask 077
    : > "$tmp_f"
    while IFS='|' read -r f_mac f_ip f_name || [ -n "$f_mac" ]; do
        [ -z "$f_mac" ] && [ -z "$f_ip" ] && continue
        local l_mac=$(printf '%s' "$f_mac" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
        local l_ip=$(printf '%s' "$f_ip" | tr -d '\r\n ')
        if [ -n "$raw_mac" ] && [ "$raw_mac" != "*" ] && [ "$l_mac" = "$raw_mac" ]; then
            continue
        fi
        if [ -n "$raw_ip" ] && [ "$l_ip" = "$raw_ip" ]; then
            continue
        fi
        printf '%s|%s|%s\n' "$l_mac" "$l_ip" "$f_name" >> "$tmp_f"
    done < "$DEVICE_NAMES_FILE"
    if [ -n "$raw_name" ]; then
        printf '%s|%s|%s\n' "${raw_mac:-*}" "$raw_ip" "$raw_name" >> "$tmp_f"
    fi
    chmod 600 "$tmp_f" 2>/dev/null || true
    local _dn_rc=0
    if ! mv -f "$tmp_f" "$DEVICE_NAMES_FILE" 2>/dev/null; then
        rm -f "$tmp_f" 2>/dev/null
        _dn_rc=1
    fi
    umask "$_dn_u"
    release_file_lock "device_names"
    [ "$_dn_rc" -ne 0 ] && return "$_dn_rc"
    # Also update all matching firewall rule names for this IP
    if [ -n "$raw_ip" ]; then
        local target_rule_lbl="$raw_name"
        if [ -z "$target_rule_lbl" ] && [ -s /tmp/dhcp.leases ]; then
            target_rule_lbl=$(awk -v ip="$raw_ip" '$3 == ip { print ($4 == "*" ? "Client-" substr(ip, index(ip, ".")+1) : $4); exit }' /tmp/dhcp.leases 2>/dev/null)
        fi
        local safe_rule=$(printf '%s' "${target_rule_lbl:-Device-${raw_ip##*.}}" | tr ' ' '-' | tr -cd 'a-zA-Z0-9_.-')
        local r_sec changed_fw=0
        for r_sec in $(uci -q show firewall 2>/dev/null | grep -F "src_ip='${raw_ip}'" | cut -d'.' -f2); do
            if [ -n "$r_sec" ] && [ -n "$safe_rule" ]; then
                uci set firewall.${r_sec}.name="VPN-Bypass-${safe_rule}"
                changed_fw=1
            fi
        done
        [ "$changed_fw" -eq 1 ] && { uci commit firewall 2>/dev/null; _CACHED_UCI_FW_LOADED=0; _CACHED_UCI_FIREWALL=""; }
    fi
    return 0
}

ensure_pbr_local_vlan_rule() {
    command -v ip >/dev/null 2>&1 || return 0
    # PBR Priority Hierarchy for Table 100:
    #   988-995 : Server handshakes / Double-Hop routing rules (server_manager.sh)
    #   999     : Lookup 'main' with suppress_prefixlength 1 so local LAN/VLAN routes stay reachable even under WireGuard 0.0.0.0/0 or OpenVPN 0.0.0.0/1+128.0.0.0/1
    #   1000    : Per-device bypasses (from <IP>), interface bypasses (iif <dev>), and fwmark 0x100 domain bypass -> Table 100 (WAN)
    if ip rule show 2>/dev/null | grep -q '999:.*suppress_prefixlength 1'; then
        return 0
    fi
    if ! ip rule add lookup main suppress_prefixlength 1 priority 999 2>/dev/null; then
        # BusyBox ip rejects suppress_prefixlength (requires ip-tiny/ip-full): pin LAN CIDR to main at prio 999 without aborting
        local _lan_sub=""
        command -v get_lan_cidr >/dev/null 2>&1 && _lan_sub=$(get_lan_cidr 2>/dev/null)
        if [ -n "$_lan_sub" ] && ! ip rule show 2>/dev/null | grep -q "999:.*to ${_lan_sub} lookup main"; then
            ip rule add to "$_lan_sub" lookup main priority 999 2>/dev/null || true
        fi
    fi
    return 0
}

migrate_legacy_devices_vpn_conf() {
    local v_conf="${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    [ ! -e "$v_conf" ] && return 0
    acquire_file_lock "devices" 5 || return 1
    if [ ! -e "$v_conf" ]; then
        release_file_lock "devices"
        return 0
    fi
    if [ -s "$v_conf" ]; then
        mkdir -p "$(dirname "$s_conf")" 2>/dev/null
        local tmp_s="${s_conf}.tmp.$$"
        local _old_u=$(umask)
        umask 077
        local _first_file="/dev/null"
        [ -f "$s_conf" ] && _first_file="$s_conf"
        if awk -v s_path="$s_conf" '
            function norm_key(line,    k) {
                k = line
                sub(/#.*/, "", k)
                gsub(/[ \t\r\n]+/, "", k)
                return k
            }
            {
                gsub(/\r$/, "", $0)
                if (FNR == NR && FILENAME == s_path) {
                    print $0
                    nk = norm_key($0)
                    if (nk != "") seen[nk] = 1
                    next
                }
                nk = norm_key($0)
                if (nk == "" || nk ~ /^#/) next
                if (!(nk in seen)) {
                    seen[nk] = 1
                    print $0
                }
            }
        ' "$_first_file" "$v_conf" > "$tmp_s" 2>/dev/null; then
            chmod 600 "$tmp_s" 2>/dev/null
            if mv -f "$tmp_s" "$s_conf" 2>/dev/null; then
                umask "$_old_u"
                command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$s_conf" >/dev/null 2>&1 || true
            else
                umask "$_old_u"
                rm -f "$tmp_s" 2>/dev/null
                release_file_lock "devices"
                return 1
            fi
        else
            umask "$_old_u"
            rm -f "$tmp_s" 2>/dev/null
            release_file_lock "devices"
            return 1
        fi
    fi
    rm -f "$v_conf" 2>/dev/null || : > "$v_conf" 2>/dev/null
    release_file_lock "devices"
    return 0
}

get_device_policy() {
    migrate_legacy_devices_vpn_conf
    local q_ip="$1"
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"

    if [ -f "$b_conf" ] && awk -v t="$q_ip" '{sub(/#.*/, ""); gsub(/[ \t\r\n]+/, ""); if ($0 == t) {found=1; exit}} END{exit !found}' "$b_conf" 2>/dev/null; then
        echo "block"
        return 0
    fi
    if [ -f "$s_conf" ] && awk -v t="$q_ip" '{sub(/#.*/, ""); gsub(/[ \t\r\n]+/, ""); if ($0 == t) {found=1; exit}} END{exit !found}' "$s_conf" 2>/dev/null; then
        echo "vpn_only"
        return 0
    fi
    if [ -f "$d_conf" ] && awk -v t="$q_ip" '{sub(/#.*/, ""); gsub(/[ \t\r\n]+/, ""); if ($0 == t) {found=1; exit}} END{exit !found}' "$d_conf" 2>/dev/null; then
        echo "wan"
        return 0
    fi
    if [ "${_ST_CACHE_READY:-0}" = "1" ]; then
        if printf '%s\n' "$_CACHED_IP_RULES" | grep -q "from $q_ip lookup $pbr_tbl"; then
            echo "wan"
            return 0
        fi
    elif ip rule show 2>/dev/null | grep -q "from $q_ip lookup $pbr_tbl"; then
        echo "wan"
        return 0
    fi
    echo "vpn"
    return 0
}

_st_purge_fw3_device_bypass_rules() {
    local _tip="${1%/32}"
    [ -z "$_tip" ] && return 0
    [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && return 0
    command -v iptables >/dev/null 2>&1 || return 0
    local _lan_d _wan_d _in_if _rule_args
    _lan_d=$(detect_lan_dev 2>/dev/null || echo "br-lan")
    _wan_d=$(detect_wan_dev 2>/dev/null)
    if [ -n "$_wan_d" ]; then
        for _in_if in "$_lan_d" wgserver tun_ovpnsrv tun_ovpnsrv_tcp; do
            [ -z "$_in_if" ] && continue
            _fw_ipt_del_all iptables filter FORWARD -i "$_in_if" -o "$_wan_d" -s "$_tip" -j ACCEPT
            _fw_ipt_del_all iptables filter FORWARD -i "$_in_if" -o "$_wan_d" -s "${_tip}/32" -j ACCEPT
        done
    fi
    # Catch rules whose wan_dev changed or where iptables -S normalized -s <ip>/32
    local _old_f=0
    case "$-" in *f*) _old_f=1 ;; esac
    set -f
    iptables -S FORWARD 2>/dev/null | awk -v ip="$_tip" -v ld="$_lan_d" '
        /^-A FORWARD / && /-j ACCEPT$/ {
            if ((index($0, " -s " ip " ") > 0 || index($0, " -s " ip "/32 ") > 0) &&
                (index($0, " -i " ld " ") > 0 || index($0, " -i wgserver ") > 0 || index($0, " -i tun_ovpnsrv ") > 0 || index($0, " -i tun_ovpnsrv_tcp ") > 0)) {
                sub(/^-A FORWARD /, "")
                print
            }
        }
    ' | while IFS= read -r _rule_args; do
        [ -z "$_rule_args" ] && continue
        case "$_rule_args" in *[!a-zA-Z0-9_.:/\ !-]*) continue ;; esac
        _fw_ipt_del_all iptables filter FORWARD $_rule_args
    done
    [ "$_old_f" -eq 0 ] && set +f
    return 0
}

set_device_policy() {
    local target_ip target_pol target_host
    target_ip=$(printf '%s' "$1" | tr -d '\r\n ')
    target_pol=$(printf '%s' "$2" | tr 'A-Z' 'a-z' | tr -d '\r\n ')
    target_host="$3"

    if [ -z "$target_ip" ] || ! is_valid_ipv4_or_cidr "$target_ip"; then
        printf '{"status":"error","message":"Please enter a valid IPv4 address (e.g. 192.168.1.50) or CIDR subnet."}\n'
        return 1
    fi
    target_ip="${target_ip%/32}"

    case "$target_pol" in
        vpn|wan|vpn_only|block) ;;
        bypass) target_pol="wan" ;;
        strict|vpn_strict) target_pol="vpn_only" ;;
        default) target_pol="vpn" ;;
        *)
            printf '{"status":"error","message":"Invalid policy '\''%s\''. Must be vpn, wan, vpn_only, or block."}\n' "$(jesc "$target_pol")"
            return 1
            ;;
    esac

    # Remote Travel Self-Lockout Guard: prevent blocking the active wgserver admin peer
    if [ "$target_pol" = "block" ] && [ -s /etc/wgopilot/server/clients.db ]; then
        local active_travel_ip=""
        if [ -n "${SSH_CLIENT:-}" ]; then
            local sc_ip=$(printf '%s' "${SSH_CLIENT%% *}" | awk '{ip=$1; gsub(/^\[|\]$/, "", ip); if (tolower(ip) ~ /^::ffff:/) ip=substr(ip, 8); print ip}')
            if awk -F'|' -v ip="$sc_ip" '$2 == ip { found=1; exit } END { exit !found }' /etc/wgopilot/server/clients.db 2>/dev/null; then
                active_travel_ip="$sc_ip"
            else
                case "$sc_ip" in
                    10.10.20.*|10.10.21.*) active_travel_ip="$sc_ip" ;;
                esac
            fi
        fi
        if [ -z "$active_travel_ip" ]; then
            local _act_socks
            _act_socks=$(ss -tn 2>/dev/null || netstat -tn 2>/dev/null)
            active_travel_ip=$(printf '%s\n' "$_act_socks" | awk -F'|' '
                NR==FNR { if ($2 != "") peers[$2] = $1; next }
                {
                    split($0, f, /[[:space:]]+/)
                    if ($0 ~ /ESTAB/ || $0 ~ /10\.10\./) {
                        for (i in f) {
                            if (f[i] ~ /:(22|80|443)$/) {
                                nxt = f[i+1]
                                sub(/:[0-9]+$/, "", nxt)
                                gsub(/^\[|\]$/, "", nxt)
                                if (tolower(nxt) ~ /^::ffff:/) nxt = substr(nxt, 8)
                                if ((nxt in peers) || index(nxt, "10.10.20.") == 1 || index(nxt, "10.10.21.") == 1) { print nxt; exit }
                            }
                        }
                    }
                }
            ' /etc/wgopilot/server/clients.db - 2>/dev/null)
        fi
        if [ -n "$active_travel_ip" ] && [ "$target_ip" = "$active_travel_ip" ]; then
            printf '{"status":"error","message":"Travel Self-Lockout Protection: Cannot set your active travel peer (%s) to Pause Internet (block) while administering the router over this tunnel."}\n' "$(jesc "$target_ip")"
            return 1
        fi
    fi

    local b_conf s_conf d_conf pbr_tbl pbr_prio tmp_f _dp_u
    if ! acquire_file_lock "devices" 5; then
        printf '{"status":"error","message":"Another process is updating device policies. Please retry."}\n'
        return 1
    fi
    migrate_legacy_devices_vpn_conf
    b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"

    mkdir -p "$(dirname "$b_conf")" "$(dirname "$s_conf")" "$(dirname "$d_conf")" 2>/dev/null
    touch "$b_conf" "$s_conf" "$d_conf" 2>/dev/null

    # Clear target IP from all three policy files first
    _dp_u=$(umask)
    umask 077
    for cf in "$b_conf" "$s_conf" "$d_conf"; do
        if [ -f "$cf" ]; then
            tmp_f="${cf}.tmp.$$"
            if ! awk -v ip="$target_ip" '{ k=$1; sub(/#.*/, "", k); if (k == ip) next; print }' "$cf" > "$tmp_f" 2>/dev/null; then
                rm -f "$tmp_f" 2>/dev/null
                umask "$_dp_u"
                release_file_lock "devices"
                printf '{"status":"error","message":"Failed to update device policy file."}\n'
                return 1
            fi
            chmod 600 "$tmp_f" 2>/dev/null || true
            if ! mv -f "$tmp_f" "$cf" 2>/dev/null; then
                rm -f "$tmp_f" 2>/dev/null
                umask "$_dp_u"
                release_file_lock "devices"
                return 1
            fi
        fi
    done
    umask "$_dp_u"

    # Remove existing Table 100 bypass rule if any
    pbr_tbl="${PBR_TABLE_ID:-100}"
    pbr_prio="${PBR_PRIORITY:-1000}"
    while ip rule show 2>/dev/null | grep -q "from $target_ip lookup $pbr_tbl"; do
        ip rule del from "$target_ip" lookup "$pbr_tbl" 2>/dev/null || break
    done

    # Remove existing UCI bypass firewall rules
    fw_delete_where src_ip "$target_ip" '^VPN-Bypass' '^VPN-Bypass-Net' >/dev/null
    if [ "$target_pol" != "wan" ]; then
        _st_purge_fw3_device_bypass_rules "$target_ip"
    fi

    if [ "$target_pol" = "wan" ]; then
        _dp_u=$(umask)
        umask 077
        tmp_f="${d_conf}.tmp.$$"
        { [ -f "$d_conf" ] && cat "$d_conf" 2>/dev/null || true; printf '%s\n' "$target_ip"; } > "$tmp_f" 2>/dev/null && \
            chmod 600 "$tmp_f" 2>/dev/null && mv -f "$tmp_f" "$d_conf" 2>/dev/null || rm -f "$tmp_f" 2>/dev/null
        umask "$_dp_u"
        release_file_lock "devices"
        ensure_pbr_table_100
        ensure_pbr_local_vlan_rule
        if ! ip rule show 2>/dev/null | grep -q "from $target_ip lookup $pbr_tbl"; then
            ip rule add from "$target_ip" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
        fi
        local saved_fn=$(get_friendly_device_name "" "$target_ip")
        if [ -n "$saved_fn" ]; then
            target_host="$saved_fn"
        elif [ -z "$target_host" ] || [ "$target_host" = "$target_ip" ]; then
            if [ -s /tmp/dhcp.leases ]; then
                target_host=$(awk -v ip="$target_ip" '$3 == ip && $4 != "*" { print $4; exit }' /tmp/dhcp.leases 2>/dev/null)
            fi
        fi
        [ -z "$target_host" ] && target_host="Device-$(echo "${target_ip##*.}" | tr '/' '_')"
        target_host=$(printf '%s' "$target_host" | tr ' ' '-' | tr -cd 'a-zA-Z0-9_.-')
        local lan_z wan_z src_z rule_id
        lan_z=$(detect_lan_firewall_zone)
        wan_z=$(detect_wan_firewall_zone)
        src_z="${lan_z:-lan}"
        if [ -s /etc/wgopilot/server/clients.db ] && awk -F'|' -v ip="$target_ip" '$2 == ip { found=1; exit } END { exit !found }' /etc/wgopilot/server/clients.db 2>/dev/null; then
            src_z="wgserver"
        fi
        rule_id=$(uci add firewall rule)
        uci set firewall.${rule_id}.name="VPN-Bypass-${target_host}"
        uci set firewall.${rule_id}.src="$src_z"
        uci set firewall.${rule_id}.dest="${wan_z:-wan}"
        uci set firewall.${rule_id}.src_ip="$target_ip"
        uci set firewall.${rule_id}.target='ACCEPT'
        commit_firewall
    elif [ "$target_pol" = "vpn_only" ]; then
        _dp_u=$(umask)
        umask 077
        tmp_f="${s_conf}.tmp.$$"
        { [ -f "$s_conf" ] && cat "$s_conf" 2>/dev/null || true; printf '%s\n' "$target_ip"; } > "$tmp_f" 2>/dev/null && \
            chmod 600 "$tmp_f" 2>/dev/null && mv -f "$tmp_f" "$s_conf" 2>/dev/null || rm -f "$tmp_f" 2>/dev/null
        umask "$_dp_u"
        release_file_lock "devices"
        commit_firewall
    elif [ "$target_pol" = "block" ]; then
        _dp_u=$(umask)
        umask 077
        tmp_f="${b_conf}.tmp.$$"
        { [ -f "$b_conf" ] && cat "$b_conf" 2>/dev/null || true; printf '%s\n' "$target_ip"; } > "$tmp_f" 2>/dev/null && \
            chmod 600 "$tmp_f" 2>/dev/null && mv -f "$tmp_f" "$b_conf" 2>/dev/null || rm -f "$tmp_f" 2>/dev/null
        umask "$_dp_u"
        release_file_lock "devices"
        commit_firewall
    else
        release_file_lock "devices"
        commit_firewall
    fi
    _CACHED_UCI_FW_LOADED=0
    _CACHED_UCI_FIREWALL=""

    # Enforce kernel firewall rules (nftables / iptables)
    if [ "$target_pol" != "wan" ] && type apply_ks_conntrack_guard >/dev/null 2>&1; then
        apply_ks_conntrack_guard --force >/dev/null 2>&1 || true
    fi
    if [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1
    fi

    local is_byp=false
    [ "$target_pol" = "wan" ] && is_byp=true
    printf '{"status":"ok","ip":"%s","policy":"%s","bypassed":%s,"message":"Device %s policy set to %s."}\n' \
        "$(jesc "$target_ip")" "$(jesc "$target_pol")" "$is_byp" "$(jesc "$target_ip")" "$(jesc "$target_pol")"
    return 0
}

rename_device_interactive() {
    clear_screen
    hr
    echo "   ✏️  RENAME LAN DEVICE (FRIENDLY) ✏️   "
    hr
    local lease_file="/tmp/dhcp.leases"
    if [ ! -s "$lease_file" ]; then
        echo "ℹ️ No active DHCP leases found in $lease_file."
        pause
        return 0
    fi
    awk '{print $3 " " $2 " " ($4=="*"?"Client-"substr($3,index($3,".")+1):$4)}' "$lease_file" | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n > /tmp/wgp_active_devices.$$
    local idx=1
    while read -r ip mac host || [ -n "$ip" ]; do
        [ -z "$ip" ] && continue
        [ "$host" = "*" ] || [ -z "$host" ] && host="Client-${ip##*.}"
        local custom_n=$(get_friendly_device_name "$mac" "$ip")
        if [ -n "$custom_n" ]; then
            printf " %2d) %-14s [%s]\n" "$idx" "$ip" "$(_utf8_trunc "$custom_n" 18)"
        else
            printf " %2d) %-14s [%s]\n" "$idx" "$ip" "$(_utf8_trunc "$host" 18)"
        fi
        idx=$((idx + 1))
    done < /tmp/wgp_active_devices.$$
    local total=$((idx - 1))
    hr
    printf "Select device [1-%d, 0 cancel]: " "$total"
    local sel=""
    read_choice sel || { rm -f /tmp/wgp_active_devices.$$; return 0; }
    [ "$sel" = "00" ] && { rm -f /tmp/wgp_active_devices.$$; return 99; }
    if [ -z "$sel" ] || [ "$sel" = "0" ] || ! echo "$sel" | grep -qE '^[0-9]+$' || [ "$sel" -lt 1 ] || [ "$sel" -gt "$total" ]; then
        rm -f /tmp/wgp_active_devices.$$
        return 0
    fi
    local dev_line=$(sed -n "${sel}p" /tmp/wgp_active_devices.$$)
    rm -f /tmp/wgp_active_devices.$$
    local t_ip=$(echo "$dev_line" | awk '{print $1}')
    local t_mac=$(echo "$dev_line" | awk '{print $2}')
    local t_host=$(echo "$dev_line" | awk '{print $3}')
    echo ""
    echo "Device : ${t_ip} (${t_host})"
    printf "Friendly name [Enter=reset to DHCP]: "
    local new_name=""
    read_choice new_name || return 0
    set_device_name "$t_mac" "$t_ip" "$new_name"
    if [ -n "$new_name" ]; then
        echo "✓ Saved name '${new_name}' for ${t_ip}."
    else
        echo "✓ Reset ${t_ip} to DHCP (${t_host})."
    fi
    pause
}

reconcile_dhcp_device_leases() {
    migrate_legacy_devices_vpn_conf
    local lease_file="/tmp/dhcp.leases"
    local dev_names="${DEVICE_NAMES_FILE:-/etc/wgopilot/device_names.txt}"
    [ -s "$lease_file" ] || return 0

    local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_prio="${PBR_PRIORITY:-1000}"
    local _fw_reconciled=0

    # 1. Inline MAC comments: e.g. "192.168.1.50 # MAC=aa:bb:cc:dd:ee:ff"
    local cf _rc_u
    if acquire_file_lock "devices" 5; then
        _rc_u=$(umask)
        umask 077
        for cf in "$d_conf" "$s_conf" "$b_conf"; do
            [ -f "$cf" ] || continue
            local tmp_c="${cf}.tmp.$$"
            : > "$tmp_c"
            local modified=0
            while IFS= read -r line || [ -n "$line" ]; do
                local cur_ip cur_mac
                cur_ip=$(printf '%s' "$line" | sed 's/#.*//' | tr -d ' \t\r\n')
                case "$line" in
                    *MAC=*|*mac=*)
                        cur_mac=$(printf '%s' "$line" | grep -oE '([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}' | tr 'A-Z' 'a-z')
                        ;;
                    *)
                        cur_mac=""
                        ;;
                esac
                if [ -n "$cur_mac" ] && [ -n "$cur_ip" ]; then
                    local lease_ip
                    lease_ip=$(awk -v m="$cur_mac" 'tolower($2) == tolower(m) { print $3; exit }' "$lease_file" 2>/dev/null)
                    if [ -n "$lease_ip" ] && [ "$lease_ip" != "$cur_ip" ]; then
                        line="${lease_ip} # MAC=${cur_mac}"
                        modified=1
                        if [ "$cf" = "$d_conf" ]; then
                            ip rule del from "$cur_ip" lookup "$pbr_tbl" 2>/dev/null || true
                            ip rule add from "$lease_ip" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true
                            uci -q show firewall 2>/dev/null | grep -F "src_ip='${cur_ip}'" | cut -d'.' -f2 | while read -r r_sec; do
                                [ -n "$r_sec" ] && uci set firewall.${r_sec}.src_ip="$lease_ip"
                            done
                            _CACHED_UCI_FW_LOADED=0
                            _CACHED_UCI_FIREWALL=""
                            _fw_reconciled=1
                        fi
                    fi
                fi
                printf '%s\n' "$line" >> "$tmp_c"
            done < "$cf"
            if [ "$modified" -eq 1 ]; then
                chmod 600 "$tmp_c" 2>/dev/null || true
                mv -f "$tmp_c" "$cf" 2>/dev/null || rm -f "$tmp_c" 2>/dev/null
            else
                rm -f "$tmp_c" 2>/dev/null
            fi
        done
        umask "$_rc_u"
        release_file_lock "devices"
    fi

    # 2. Reconcile against device_names.txt: format is mac|old_ip|name
    if [ -s "$dev_names" ] && acquire_file_lock "device_names" 5; then
        if acquire_file_lock "devices" 5; then
            _rc_u=$(umask)
            umask 077
            local tmp_n="${dev_names}.tmp.$$"
            : > "$tmp_n"
            local names_modified=0
            while IFS='|' read -r mac old_ip name || [ -n "$mac" ]; do
                if [ -z "$mac" ] || [ "$mac" = "*" ] || [ -z "$old_ip" ]; then
                    [ -n "$mac" ] && printf '%s|%s|%s\n' "$mac" "$old_ip" "$name" >> "$tmp_n"
                    continue
                fi
                local active_ip
                active_ip=$(awk -v m="$mac" 'tolower($2) == tolower(m) { print $3; exit }' "$lease_file" 2>/dev/null)
                if [ -n "$active_ip" ] && [ "$active_ip" != "$old_ip" ]; then
                    printf '%s|%s|%s\n' "$mac" "$active_ip" "$name" >> "$tmp_n"
                    names_modified=1
                    for cf in "$d_conf" "$s_conf" "$b_conf"; do
                        if [ -f "$cf" ] && awk -v ip="$old_ip" '{ k=$1; sub(/#.*/, "", k); if (k == ip) { f=1; exit } } END { exit !f }' "$cf" 2>/dev/null; then
                            local tmp_cf="${cf}.tmp.$$"
                            awk -v o="$old_ip" -v n="$active_ip" '{
                                k=$1; sub(/#.*/, "", k)
                                if (k == o) {
                                    sub(/^[^[:space:]#]+/, n)
                                }
                                print
                            }' "$cf" > "$tmp_cf" 2>/dev/null && chmod 600 "$tmp_cf" 2>/dev/null && mv -f "$tmp_cf" "$cf" 2>/dev/null || rm -f "$tmp_cf" 2>/dev/null
                            if [ "$cf" = "$d_conf" ]; then
                                ip rule del from "$old_ip" lookup "$pbr_tbl" 2>/dev/null || true
                                ip rule add from "$active_ip" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true
                                uci -q show firewall 2>/dev/null | grep -F "src_ip='${old_ip}'" | cut -d'.' -f2 | while read -r r_sec; do
                                    [ -n "$r_sec" ] && uci set firewall.${r_sec}.src_ip="$active_ip"
                                done
                                _CACHED_UCI_FW_LOADED=0
                                _CACHED_UCI_FIREWALL=""
                                _fw_reconciled=1
                            fi
                        fi
                    done
                else
                    printf '%s|%s|%s\n' "$mac" "$old_ip" "$name" >> "$tmp_n"
                fi
            done < "$dev_names"
            if [ "$names_modified" -eq 1 ]; then
                chmod 600 "$tmp_n" 2>/dev/null || true
                mv -f "$tmp_n" "$dev_names" 2>/dev/null || rm -f "$tmp_n" 2>/dev/null
            else
                rm -f "$tmp_n" 2>/dev/null
            fi
            umask "$_rc_u"
            release_file_lock "devices"
        fi
        release_file_lock "device_names"
    fi
    if [ "${_fw_reconciled:-0}" = "1" ]; then
        commit_firewall >/dev/null 2>&1 || true
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1 || true
    fi
}

sync_pbr_rules() {
    migrate_legacy_devices_vpn_conf
    reconcile_dhcp_device_leases
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_prio="${PBR_PRIORITY:-1000}"
    ensure_pbr_table_100
    ensure_pbr_local_vlan_rule

    # NET-07: Mutual exclusion - Strict and Blocked devices must never have WAN bypass
    local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local conflict_ip pol_f _sp_u
    if acquire_file_lock "devices" 5; then
        _sp_u=$(umask)
        umask 077
        for pol_f in "$s_conf" "$b_conf"; do
            if [ -s "$pol_f" ]; then
                while read -r conflict_ip || [ -n "$conflict_ip" ]; do
                    conflict_ip=$(printf '%s' "$conflict_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                    [ -z "$conflict_ip" ] && continue
                    if [ -f "$d_conf" ] && awk -v ip="$conflict_ip" '{ k=$1; sub(/#.*/, "", k); if (k == ip) { f=1; exit } } END { exit !f }' "$d_conf" 2>/dev/null; then
                        local tmp_d="${d_conf}.tmp.$$"
                        awk -v ip="$conflict_ip" '{ k=$1; sub(/#.*/, "", k); if (k == ip) next; print }' "$d_conf" > "$tmp_d" 2>/dev/null || : > "$tmp_d"
                        chmod 600 "$tmp_d" 2>/dev/null || true
                        mv -f "$tmp_d" "$d_conf" 2>/dev/null || rm -f "$tmp_d" 2>/dev/null
                    fi
                    conflict_ip="${conflict_ip%/32}"
                    while ip rule show 2>/dev/null | grep -q "from $conflict_ip lookup $pbr_tbl"; do
                        ip rule del from "$conflict_ip" lookup "$pbr_tbl" 2>/dev/null || break
                    done
                done < "$pol_f"
            fi
        done
        umask "$_sp_u"
        release_file_lock "devices"
    fi
    local rules=$(fw_list_sections '^VPN-Bypass')
    local enabled_ips=" "
    local enabled_devs=" "
    for r in $rules; do
        # Honor disabled rules: a rule the user (or an operator) switched off must not
        # silently re-activate policy routing.
        [ "$(uci -q get firewall.${r}.enabled)" = "0" ] && continue
        local ip=$(uci -q get firewall.${r}.src_ip)
        ip="${ip%/32}"
        if [ -n "$ip" ]; then
            enabled_ips="${enabled_ips}${ip} "
            if ! ip rule show 2>/dev/null | grep -q "from $ip lookup $pbr_tbl"; then
                ip rule add from "$ip" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
            fi
        fi
        local dev=$(uci -q get firewall.${r}.src_dev)
        if [ -z "$dev" ]; then
            local _rname=$(uci -q get firewall.${r}.name)
            case "$_rname" in
                VPN-Bypass-Net-*) dev="${_rname#VPN-Bypass-Net-}" ;;
            esac
        fi
        if [ -n "$dev" ]; then
            enabled_devs="${enabled_devs}${dev} "
            if ! ip rule show 2>/dev/null | grep -qE "iif ${dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                ip rule add iif "$dev" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
            fi
        fi
    done
    local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    if [ -s "$_ib_conf" ]; then
        while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
            [ -z "$_ib_dev" ] && continue
            case "$_ib_if" in \#*) continue ;; esac
            enabled_devs="${enabled_devs}${_ib_dev} "
            if ! ip rule show 2>/dev/null | grep -qE "iif ${_ib_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                ip rule add iif "$_ib_dev" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
            fi
        done < "$_ib_conf"
    fi

    # Prune any orphaned priority-1000 device/interface rules disabled or deleted in LuCI
    # (Preserves priority 990 Remote Management Guard WAN rule and fwmark 0x100 rule)
    ip rule show 2>/dev/null | awk -v tbl="$pbr_tbl" -v prio="${pbr_prio}:" '
        $1 == prio && $0 ~ ("lookup " tbl "$") && $0 !~ /fwmark/ {
            for (i = 2; i < NF; i++) {
                if ($i == "from" && $(i+1) != "all") print "IP|" $(i+1)
                if ($i == "iif")  print "DEV|" $(i+1)
            }
        }
    ' | while IFS='|' read -r rtype rval; do
        [ -z "$rval" ] && continue
        if [ "$rtype" = "IP" ]; then
            case "$enabled_ips" in
                *" ${rval} "*|*" ${rval}/32 "*) ;;
                *) ip rule del from "$rval" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true ;;
            esac
        elif [ "$rtype" = "DEV" ]; then
            case "$enabled_devs" in
                *" ${rval} "*) ;;
                *) ip rule del iif "$rval" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true ;;
            esac
        fi
    done
    if [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
    fi
}

parse_range_input() {
    local raw_input="$1"
    local clean_input=$(echo "$raw_input" | tr ',' ' ')
    local expanded=""

    for item in $clean_input; do
        case "$item" in
            *-*)
                local start="${item%%-*}"
                local end="${item#*-}"
                start=$(printf '%s' "$start" | tr -dc '0-9')
                end=$(printf '%s' "$end" | tr -dc '0-9')
                if [ -n "$start" ] && [ -n "$end" ] && [ "$start" -le "$end" ]; then
                    local i=$start
                    while [ $i -le $end ]; do
                        expanded="${expanded} $i"
                        i=$((i + 1))
                    done
                fi
                ;;
            *)
                local clean_item=$(printf '%s' "$item" | tr -dc '0-9')
                [ -n "$clean_item" ] && expanded="${expanded} $clean_item"
                ;;
        esac
    done
    echo "$expanded"
}

# Non-interactive: remove every device bypass rule. Prints the number removed.
do_clear_device_bypasses() {
    migrate_legacy_devices_vpn_conf
    local rules=$(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net')
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local pbr_prio="${PBR_PRIORITY:-1000}"

    if [ -z "$rules" ] && [ ! -s "$d_conf" ] && [ ! -s "$s_conf" ] && [ ! -s "$b_conf" ]; then
        echo 0
        return 0
    fi

    local r ip uci_ips=" "
    # 1) Drop kernel policy rules first (read-only pass over the section ids)
    for r in $rules; do
        ip=$(uci -q get firewall.${r}.src_ip)
        ip="${ip%/32}"
        if [ -n "$ip" ]; then
            uci_ips="${uci_ips}${ip} "
            while ip rule show 2>/dev/null | grep -q "from $ip lookup $pbr_tbl"; do
                ip rule del from "$ip" lookup "$pbr_tbl" 2>/dev/null || break
            done
            _st_purge_fw3_device_bypass_rules "$ip"
        fi
    done

    # 2) Clear all 3 policy files and drop any Table 100 ip rules for listed IPs
    local cf _line extra_cnt=0 _clr_tmp _clr_u
    if acquire_file_lock "devices" 5; then
        _clr_u=$(umask)
        umask 077
        for cf in "$d_conf" "$s_conf" "$b_conf"; do
            [ -f "$cf" ] || continue
            while read -r _line || [ -n "$_line" ]; do
                ip=$(printf '%s' "$_line" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$ip" ] && continue
                ip="${ip%/32}"
                while ip rule show 2>/dev/null | grep -q "from $ip lookup $pbr_tbl"; do
                    ip rule del from "$ip" lookup "$pbr_tbl" 2>/dev/null || break
                done
                [ "$cf" = "$d_conf" ] && _st_purge_fw3_device_bypass_rules "$ip"
                if [ "$cf" = "$d_conf" ]; then
                    case "$uci_ips" in
                        *" ${ip} "*) ;;
                        *) extra_cnt=$((extra_cnt + 1)) ;;
                    esac
                else
                    extra_cnt=$((extra_cnt + 1))
                fi
            done < "$cf"
            _clr_tmp="${cf}.tmp.$$"
            if : > "$_clr_tmp" 2>/dev/null && chmod 600 "$_clr_tmp" 2>/dev/null && mv -f "$_clr_tmp" "$cf" 2>/dev/null; then
                :
            else
                rm -f "$_clr_tmp" "$cf" 2>/dev/null
            fi
        done
        umask "$_clr_u"
        release_file_lock "devices"
    fi

    # Also prune any remaining priority-1000 device 'from' rules on Table 100
    local _r_ip
    for _r_ip in $(ip rule show 2>/dev/null | awk -v tbl="$pbr_tbl" -v prio="${pbr_prio}:" '
        $1 == prio && $0 ~ ("lookup " tbl "$") && $0 !~ /fwmark/ {
            for (i = 2; i < NF; i++) if ($i == "from" && $(i+1) != "all") print $(i+1)
        }
    '); do
        [ -n "$_r_ip" ] && ip rule del from "$_r_ip" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null || true
    done

    # 3) Delete the firewall sections (re-queries after each delete; indexes shift)
    local n=0
    [ -n "$rules" ] && n=$(fw_delete_sections '^VPN-Bypass' '^VPN-Bypass-Net')
    n=$(( ${n:-0} + extra_cnt ))

    # 4) Enforce cleared strict/blocked device policies in firewall (nftables / iptables)
    if [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
    fi

    # 5) If domain bypass is not active, no other bypass rules exist, and no Travel Server is active, flush table
    _st_refresh_or_flush_table_100 "$pbr_tbl"

    commit_firewall
    type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard --force >/dev/null 2>&1 || true
    _CACHED_UCI_FW_LOADED=0
    _CACHED_UCI_FIREWALL=""
    echo "$n"
}

_st_refresh_or_flush_table_100() {
    local pbr_tbl="${1:-${PBR_TABLE_ID:-100}}"
    local dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
    local ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    local rem_rules=$(fw_list_sections '^VPN-Bypass')
    local dom_cc=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off" 2>/dev/null)
    local _has_dom_cc=0
    case "$dom_cc" in
        ""|off|0|false|none) ;;
        *) _has_dom_cc=1 ;;
    esac
    if [ ! -s "$dom_conf" ] && [ ! -s "$ib_conf" ] && [ "$_has_dom_cc" -eq 0 ] && [ -z "$rem_rules" ] && \
       ! { type is_server_active >/dev/null 2>&1 && is_server_active; } && \
       ! { type is_ovpn_server_active >/dev/null 2>&1 && is_ovpn_server_active; } && \
       ! ip link show wgserver >/dev/null 2>&1 && \
       ! ip link show tun_ovpnsrv >/dev/null 2>&1 && \
       ! ip link show tun_ovpnsrv_tcp >/dev/null 2>&1; then
        ip route flush table "$pbr_tbl" 2>/dev/null
    else
        ensure_pbr_table_100
        ensure_pbr_local_vlan_rule
    fi
}

clear_all_device_bypasses() {
    if is_interactive_tty; then
        if ! confirm_prompt "Remove ALL device split-tunnel rules?" "n"; then
            echo "⏩ Cancelled."
            pause
            return 0
        fi
    fi
    local n=$(do_clear_device_bypasses)
    if [ "${n:-0}" -eq 0 ]; then
        echo "ℹ️ No active device bypass rules to remove."
    else
        echo "✓ All device bypass rules removed (${n})."
    fi
    pause
}

set_device_policy_interactive() {
    clear_screen
    hr
    echo "  🔀 4-MODE PER-DEVICE ROUTING POLICY 🔀 "
    hr
    local lease_file="/tmp/dhcp.leases"
    local total=0
    rm -f /tmp/wgp_active_devices.$$
    if [ -s "$lease_file" ]; then
        awk '{print $3 " " $2 " " ($4=="*"?"Client-"substr($3,index($3,".")+1):$4)}' "$lease_file" | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n > /tmp/wgp_active_devices.$$
        local idx=1
        while read -r ip mac host || [ -n "$ip" ]; do
            [ -z "$ip" ] && continue
            [ "$host" = "*" ] || [ -z "$host" ] && host="Client-${ip##*.}"
            local custom_n=$(get_friendly_device_name "$mac" "$ip")
            local disp_n="${custom_n:-$host}"
            local cur_pol=$(get_device_policy "$ip")
            printf " %2d) %-15s %-8s %s\n" "$idx" "$ip" "$cur_pol" "$(_utf8_trunc "$disp_n" 10)"
            idx=$((idx + 1))
        done < /tmp/wgp_active_devices.$$
        total=$((idx - 1))
        hd
    fi
    if [ "$total" -gt 0 ]; then
        printf "Device # (1-%d) or IP [0 cancel]: " "$total"
    else
        printf "Enter device IP [0 to cancel]: "
    fi
    local dev_in="" dev_ip="" dev_label=""
    read_choice dev_in || { rm -f /tmp/wgp_active_devices.$$; return 0; }
    [ "$dev_in" = "00" ] && { rm -f /tmp/wgp_active_devices.$$; return 99; }
    [ -z "$dev_in" ] || [ "$dev_in" = "0" ] && { rm -f /tmp/wgp_active_devices.$$; return 0; }
    if [ "$total" -gt 0 ] && echo "$dev_in" | grep -qE '^[0-9]+$' && [ "$dev_in" -ge 1 ] && [ "$dev_in" -le "$total" ]; then
        local dev_line=$(sed -n "${dev_in}p" /tmp/wgp_active_devices.$$)
        dev_ip=$(echo "$dev_line" | awk '{print $1}')
        local d_mac=$(echo "$dev_line" | awk '{print $2}')
        local d_host=$(echo "$dev_line" | awk '{print $3}')
        dev_label=$(get_friendly_device_name "$d_mac" "$dev_ip")
        [ -z "$dev_label" ] && dev_label="$d_host"
    else
        dev_ip="$dev_in"
    fi
    rm -f /tmp/wgp_active_devices.$$
    if ! is_valid_ipv4_or_cidr "$dev_ip"; then
        echo "❌ Invalid IPv4 address or CIDR: $dev_ip"
        pause
        return 1
    fi
    if [ -z "$dev_label" ]; then
        printf "Device label [Enter=auto]: "
        read_choice dev_label || return 0
    fi
    hd
    echo "Select Policy for ${dev_ip}:"
    echo "  1) Standard VPN (Normal)"
    echo "  2) Direct WAN Bypass"
    echo "  3) Strict VPN (Kill-Switch)"
    echo "  4) Block Internet (Quarantine)"
    printf "Choice [1-4, 0 cancel, 00]: "
    local pol_ch=""
    read_choice pol_ch || return 0
    [ "$pol_ch" = "00" ] && return 99
    local p_mode=""
    case "$pol_ch" in
        1) p_mode="vpn" ;;
        2) p_mode="wan" ;;
        3) p_mode="vpn_only" ;;
        4) p_mode="block" ;;
        *) return 0 ;;
    esac
    set_device_policy "$dev_ip" "$p_mode" "$dev_label" >/dev/null
    echo "✓ Policy for ${dev_ip} set to ${p_mode}."
    pause
}

remove_single_device_bypass() {
    migrate_legacy_devices_vpn_conf
    local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local rules=$(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net')
    rm -f /tmp/wgp_active_devices.$$
    local idx=1
    for r in $rules; do
        local r_ip=$(uci -q get firewall.${r}.src_ip)
        [ -z "$r_ip" ] && continue
        local r_name=$(uci -q get firewall.${r}.name | sed 's/^VPN-Bypass-//')
        local fn=$(get_friendly_device_name "" "$r_ip")
        [ -n "$fn" ] && r_name="$fn"
        echo "${r_ip}|${r_name}|WAN" >> /tmp/wgp_active_devices.$$
        printf " %2d) %-15s %-6s %s\n" "$idx" "$r_ip" "WAN" "$(_utf8_trunc "$r_name" 12)"
        idx=$((idx + 1))
    done
    local pol_f p_ip
    for pol_f in "$s_conf" "$b_conf"; do
        [ -s "$pol_f" ] || continue
        local p_tag="STRICT"
        [ "$pol_f" = "$b_conf" ] && p_tag="BLOCK"
        while read -r p_ip || [ -n "$p_ip" ]; do
            p_ip=$(printf '%s' "$p_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
            [ -z "$p_ip" ] && continue
            local fn=$(get_friendly_device_name "" "$p_ip")
            [ -z "$fn" ] && fn="Device-${p_ip##*.}"
            echo "${p_ip}|${fn}|${p_tag}" >> /tmp/wgp_active_devices.$$
            printf " %2d) %-15s %-6s %s\n" "$idx" "$p_ip" "$p_tag" "$(_utf8_trunc "$fn" 12)"
            idx=$((idx + 1))
        done < "$pol_f"
    done
    local total=$((idx - 1))
    if [ "$total" -eq 0 ]; then
        rm -f /tmp/wgp_active_devices.$$
        echo "ℹ️ No active device rules to remove."
        pause
        return 0
    fi
    printf "Rule # or IP to remove [0 cancel]: "
    local r_sel=""
    read_choice r_sel || { rm -f /tmp/wgp_active_devices.$$; return 0; }
    if [ -z "$r_sel" ] || [ "$r_sel" = "0" ]; then
        rm -f /tmp/wgp_active_devices.$$
        return 0
    fi
    local target_ip="$r_sel"
    if echo "$r_sel" | grep -qE '^[0-9]+$' && [ "$r_sel" -ge 1 ] && [ "$r_sel" -le "$total" ]; then
        local _sel_row
        _sel_row=$(sed -n "${r_sel}p" /tmp/wgp_active_devices.$$)
        target_ip="${_sel_row%%|*}"
    fi
    rm -f /tmp/wgp_active_devices.$$
    if [ -n "$target_ip" ]; then
        if is_interactive_tty; then
            if ! confirm_prompt "Remove split-tunnel policy for ${target_ip}?" "n"; then
                echo "⏩ Cancelled."
                pause
                return 0
            fi
        fi
        set_device_policy "$target_ip" "vpn" >/dev/null 2>&1
        echo "✓ Removed custom policy for ${target_ip}."
    fi
    pause
}

device_bypass_menu() {
    migrate_legacy_devices_vpn_conf
    local prev_depth="${WGOPILOT_DEPTH:-1}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))
    while true; do
        _CACHED_UCI_FW_LOADED=0
        _CACHED_UCI_FIREWALL=""
        clear_screen
        hr
        echo "      📱  DEVICE SPLIT-TUNNELING 📱       "
        hr
        echo "Routes selected LAN devices out via WAN"
        hd
        echo "Active Device Rules:"

        local rules=$(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net')
        local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
        local b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
        local any_rule=0

        if [ -n "$rules" ]; then
            for r in $rules; do
                local name=$(uci -q get firewall.${r}.name | sed 's/^VPN-Bypass-//')
                local ip=$(uci -q get firewall.${r}.src_ip)
                [ -z "$ip" ] && continue
                local fn=$(get_friendly_device_name "" "$ip")
                [ -n "$fn" ] && name="$fn"
                local pbr_tbl="${PBR_TABLE_ID:-100}"
                local pbr_status="[Off]"
                if ip rule show 2>/dev/null | grep -q "from $ip lookup $pbr_tbl"; then
                    pbr_status="[🟢 WAN]"
                fi
                echo "  • $(_utf8_trunc "$name" 10) ${ip} ${pbr_status}"
                any_rule=1
            done
        fi
        local p_ip
        if [ -s "$s_conf" ]; then
            while read -r p_ip || [ -n "$p_ip" ]; do
                p_ip=$(printf '%s' "$p_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$p_ip" ] && continue
                local fn=$(get_friendly_device_name "" "$p_ip")
                [ -z "$fn" ] && fn="Device-${p_ip##*.}"
                echo "  • $(_utf8_trunc "$fn" 10) ${p_ip} [🔒 VPN]"
                any_rule=1
            done < "$s_conf"
        fi
        if [ -s "$b_conf" ]; then
            while read -r p_ip || [ -n "$p_ip" ]; do
                p_ip=$(printf '%s' "$p_ip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$p_ip" ] && continue
                local fn=$(get_friendly_device_name "" "$p_ip")
                [ -z "$fn" ] && fn="Device-${p_ip##*.}"
                echo "  • $(_utf8_trunc "$fn" 10) ${p_ip} [🛑 BLK]"
                any_rule=1
            done < "$b_conf"
        fi
        if [ "$any_rule" -eq 0 ]; then
            echo "  (No active device bypass rules)"
        fi
        hr
        echo "Actions:"
        echo "  1) ➕ Add Device (DHCP List)"
        echo "  2) ➕ Add Static IP / Subnet"
        echo "  3) 🔀 Set Device Policy (4-Mode)"
        echo "  4) ✏️  Rename LAN Device"
        echo "  5) 🔄 Re-sync Routing (Table ${PBR_TABLE_ID:-100})"
        echo "  6) 🧹 Clear All Device Bypass Rules"
        echo "  R) 🗑️  Remove Single Device Rule"
        local _bt_sched _bt_tag="OFF"
        _bt_sched=$(get_config_value "DEVICE_BEDTIME_SCHEDULE" "off")
        if [ -n "$_bt_sched" ] && [ "$_bt_sched" != "off" ]; then
            if type format_cli_time >/dev/null 2>&1; then
                _bt_tag=$(format_cli_time "$_bt_sched")
            else
                _bt_tag="$_bt_sched"
            fi
        fi
        echo "  B) 🌙 Bedtime Pause [${_bt_tag}]"
        echo "  D) 🌐 Domain Bypass"
        echo "  I) 🔎 Inspect a Device"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q, 1-6, R/B/D/I/J, 00, ?]: "
        if ! read_choice DEV_CHOICE; then export WGOPILOT_DEPTH="$prev_depth"; return 0; fi

        case "$DEV_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "split_tunnel"
                ;;
            1) add_device_bypass ;;
            2) add_manual_device_bypass ;;
            3)
                set_device_policy_interactive
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            4)
                rename_device_interactive
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            5)
                sync_pbr_rules
                echo "✓ Policy routing rules re-synchronized."
                pause
                ;;
            6) clear_all_device_bypasses ;;
            7|[rR]) remove_single_device_bypass ;;
            [bB])
                device_bedtime_submenu
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            [dD])
                launch_tool split-domains
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            [iI])
                launch_tool split-inspect
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            [jJ])
                related_tools_menu split-devices "Device Bypass"
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            00) export WGOPILOT_DEPTH="$prev_depth"; return 99 ;;
            0|[qQ]) export WGOPILOT_DEPTH="$prev_depth"; return 0 ;;
            "") continue ;;
            *)
                echo "❌ Invalid option."
                sleep 1
                ;;
        esac
    done
    export WGOPILOT_DEPTH="$prev_depth"
}

device_bedtime_submenu() {
    while true; do
        clear_screen
        local bt_sched bt_ips bt_disp
        bt_sched=$(get_config_value "DEVICE_BEDTIME_SCHEDULE" "off")
        bt_ips=$(get_config_value "DEVICE_BEDTIME_IPS" "")
        if type format_cli_time >/dev/null 2>&1; then
            bt_disp=$(format_cli_time "${bt_sched:-off}")
        else
            bt_disp="${bt_sched:-off}"
        fi
        hr
        echo "    🌙  DEVICE BEDTIME PAUSE 🌙           "
        hr
        echo "Window : ${bt_disp}"
        echo "LAN IPs: ${bt_ips:-none}"
        hd
        echo "  1) 🕒 Set Bedtime Window (HH:MM-HH:MM)"
        echo "  2) 💻 Set Target LAN IPs (comma-sep)"
        if [ "${bt_sched:-off}" = "off" ]; then
            echo "  3) 🟢 Enable Default (22:00-06:00)"
        else
            echo "  3) ⚪ Disable Bedtime (off)"
        fi
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, 00]: "
        local bt_opt="" bt_out=""
        read_choice bt_opt || return 0
        case "$bt_opt" in
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            1)
                printf "Window [HH:MM-HH:MM or off]: "
                local bt_win=""
                read_choice bt_win || continue
                if [ -n "$bt_win" ]; then
                    bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_SCHEDULE "$bt_win" 2>/dev/null)
                    cli_print_json_result "$bt_out" "Bedtime schedule updated." "Invalid bedtime window."
                    pause
                fi
                ;;
            2)
                echo "Comma-sep LAN IPs ('clear' to empty):"
                printf "Device IPs [Enter skip]: "
                local bt_in=""
                read_choice bt_in || continue
                if [ -n "$bt_in" ]; then
                    [ "$bt_in" = "clear" ] || [ "$bt_in" = "-" ] && bt_in=""
                    bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_IPS "$bt_in" 2>/dev/null)
                    cli_print_json_result "$bt_out" "Bedtime IPs updated." "Failed to save device IPs."
                    pause
                fi
                ;;
            3)
                local next_bt="off"
                [ "${bt_sched:-off}" = "off" ] && next_bt="22:00-06:00"
                bt_out=$("${HELPERS_DIR}/settings_api.sh" --set DEVICE_BEDTIME_SCHEDULE "$next_bt" 2>/dev/null)
                cli_print_json_result "$bt_out" "Bedtime updated." "Failed to update bedtime."
                pause
                ;;
        esac
    done
}

add_manual_device_bypass() {
    clear_screen
    hr
    echo "   ➕  ADD STATIC IP / SUBNET BYPASS ➕   "
    hr
    echo "Enter LAN IPv4 (e.g. 192.168.1.50) or"
    echo "CIDR subnet (e.g. 192.168.1.128/25):"
    hd
    printf "IP / Subnet [0/q cancel]: "
    local m_ip=""
    read_choice m_ip || return 0
    if [ -z "$m_ip" ] || [ "$m_ip" = "0" ] || [ "$m_ip" = "q" ] || [ "$m_ip" = "Q" ]; then
        echo "⏩ Cancelled."
        pause
        return 0
    fi
    if ! is_valid_ipv4_or_cidr "$m_ip"; then
        echo "❌ Invalid IPv4 address or CIDR subnet."
        pause
        return 1
    fi
    printf "Device Label (optional, e.g. SmartTV): "
    local m_lbl=""
    read_choice m_lbl || return 0
    m_lbl=$(echo "$m_lbl" | tr -cd 'a-zA-Z0-9_.-')
    [ -z "$m_lbl" ] && m_lbl="Static-${m_ip##*.}"
    m_lbl=$(echo "$m_lbl" | tr '/' '_')
    set_device_policy "$m_ip" "wan" "$m_lbl" >/dev/null 2>&1
    printf '%s\n' "$(_utf8_trunc "✓ Bypass: ${m_lbl} (${m_ip})" 42)"
    pause
}

add_device_bypass() {
    clear_screen
    hr
    echo "    📱  SELECT DEVICES FOR BYPASS 📱      "
    hr

    local lease_file="/tmp/dhcp.leases"
    if [ ! -s "$lease_file" ]; then
        display_error_banner "No Active DHCP Leases" \
            "The router DHCP lease file ($lease_file) is currently empty." \
            "Ensure LAN client devices are powered on and connected via Wi-Fi/LAN." \
            "If using static IPs, use Option 2 (Add Static IP / Subnet)."
        pause "Press Enter to return..."
        return
    fi

    # Fast single-pass parse: IP, MAC, Hostname
    awk '{print $3 " " $2 " " ($4=="*"?"UnknownDevice":$4)}' "$lease_file" | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n > /tmp/wgp_active_devices.$$

    local index=1
    while read -r ip mac host || [ -n "$ip" ]; do
        [ -z "$ip" ] && continue
        local fn=$(get_friendly_device_name "$mac" "$ip")
        local disp="${fn:-$host}"
        printf " %2d) %-15s [%s]\n" "$index" "$ip" "$(_utf8_trunc "$disp" 17)"
        index=$((index + 1))
    done < /tmp/wgp_active_devices.$$

    local total_devs=$((index - 1))
    hr
    echo "Enter numbers to bypass (e.g. 1, 2, 1-3):"
    printf "Selection [0 to cancel]: "
    read_choice USER_SEL || { rm -f /tmp/wgp_active_devices.$$; return; }

    if [ "$USER_SEL" = "0" ] || [ -z "$USER_SEL" ]; then
        rm -f /tmp/wgp_active_devices.$$
        return
    fi

    local selected_indexes=$(parse_range_input "$USER_SEL")
    ensure_pbr_table_100
    ensure_pbr_local_vlan_rule

    local added_count=0
    for idx in $selected_indexes; do
        if echo "$idx" | grep -qE '^[0-9]+$' && [ "$idx" -ge 1 ] && [ "$idx" -le "$total_devs" ]; then
            local dev_line=$(sed -n "${idx}p" /tmp/wgp_active_devices.$$)
            local target_ip=$(echo "$dev_line" | awk '{print $1}')
            local target_mac=$(echo "$dev_line" | awk '{print $2}')
            local target_host=$(echo "$dev_line" | awk '{print $3}')
            local fn=$(get_friendly_device_name "$target_mac" "$target_ip")
            [ -n "$fn" ] && target_host="$fn"

            set_device_policy "$target_ip" "wan" "$target_host" >/dev/null 2>&1
            echo "  [+] Bypassed ${target_host} (${target_ip})"
            added_count=$((added_count + 1))
        fi
    done

    rm -f /tmp/wgp_active_devices.$$

    if [ $added_count -gt 0 ]; then
        echo "✓ Selected devices bypassed out via WAN."
    else
        echo "⚠️ No valid devices were selected."
    fi
    pause
}

_record_iface_bypass() {
    local ifn="$1" dev="$2"
    [ -z "$ifn" ] || [ -z "$dev" ] && return 1
    local ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    acquire_file_lock "iface_bypass" 5 || return 1
    mkdir -p "$(dirname "$ib_conf")" 2>/dev/null
    if [ -f "$ib_conf" ] && grep -qFx "${ifn}|${dev}" "$ib_conf" 2>/dev/null; then
        release_file_lock "iface_bypass"
        return 0
    fi
    local tmp_ib="${ib_conf}.tmp.$$" _ib_u _ib_rc=1
    _ib_u=$(umask)
    umask 077
    if {
        [ -f "$ib_conf" ] && cat "$ib_conf" 2>/dev/null || true
        printf '%s|%s\n' "$ifn" "$dev"
    } > "$tmp_ib" 2>/dev/null && [ -s "$tmp_ib" ] && chmod 600 "$tmp_ib" 2>/dev/null && mv -f "$tmp_ib" "$ib_conf" 2>/dev/null; then
        _ib_rc=0
    else
        rm -f "$tmp_ib" 2>/dev/null
    fi
    umask "$_ib_u"
    release_file_lock "iface_bypass"
    return "$_ib_rc"
}

_remove_iface_bypass_entry() {
    local arg="$1" dev="$2"
    local ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    acquire_file_lock "iface_bypass" 5 || return 1
    if [ ! -s "$ib_conf" ]; then
        release_file_lock "iface_bypass"
        return 0
    fi
    local tmp_ib="${ib_conf}.tmp.$$" _ib_u
    _ib_u=$(umask)
    umask 077
    awk -F'|' -v a="$arg" -v d="$dev" '
        $1 == a || $2 == a || $1 == d || $2 == d { next }
        { print }
    ' "$ib_conf" > "$tmp_ib" 2>/dev/null && chmod 600 "$tmp_ib" 2>/dev/null && mv -f "$tmp_ib" "$ib_conf" 2>/dev/null || rm -f "$tmp_ib" 2>/dev/null
    umask "$_ib_u"
    release_file_lock "iface_bypass"
}

# Non-interactive: remove every network/VLAN bypass rule. Prints the number removed.
do_clear_network_bypasses() {
    local rules=$(fw_list_sections '^VPN-Bypass-Net')
    local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    if [ -z "$rules" ] && [ ! -s "$_ib_conf" ]; then
        echo 0
        return 0
    fi

    local pbr_tbl="${PBR_TABLE_ID:-100}"
    local r r_name r_if r_dev u_dev dev
    for r in $rules; do
        r_name=$(uci -q get firewall.${r}.name)
        r_if="${r_name#VPN-Bypass-Net-}"
        r_dev=$(uci -q get firewall.${r}.src_dev)
        u_dev=$(uci -q get network.${r_if}.device)
        [ -z "$u_dev" ] && u_dev=$(uci -q get network.${r_if}.ifname)
        for dev in "$r_dev" "$u_dev" "$r_if"; do
            [ -z "$dev" ] && continue
            while ip rule show 2>/dev/null | grep -qE "iif ${dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
                ip rule del iif "$dev" lookup "$pbr_tbl" 2>/dev/null || break
            done
        done
    done
    local ib_n=0
    if acquire_file_lock "iface_bypass" 5; then
        if [ -s "$_ib_conf" ]; then
            while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
                [ -z "$_ib_dev" ] && continue
                case "$_ib_if" in \#*) continue ;; esac
                while ip rule show 2>/dev/null | grep -qE "iif ${_ib_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
                    ip rule del iif "$_ib_dev" lookup "$pbr_tbl" 2>/dev/null || break
                done
                ib_n=$((ib_n + 1))
            done < "$_ib_conf"
            rm -f "$_ib_conf" 2>/dev/null
        fi
        release_file_lock "iface_bypass"
    fi
    local n=0
    [ -n "$rules" ] && n=$(fw_delete_sections '^VPN-Bypass-Net')
    n=$(( ${n:-0} + ib_n ))

    _st_refresh_or_flush_table_100 "$pbr_tbl"

    commit_firewall
    type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
    echo "$n"
}

clear_all_network_bypasses() {
    if is_interactive_tty; then
        if ! confirm_prompt "Remove ALL network/interface bypass rules?" "n"; then
            echo "⏩ Cancelled."
            pause
            return 0
        fi
    fi
    local n=$(do_clear_network_bypasses)
    if [ "${n:-0}" -eq 0 ]; then
        echo "ℹ️ No active network bypass rules."
    else
        echo "✓ Removed ${n} network bypass rule(s)."
    fi
    pause
}

remove_single_network_bypass() {
    local rules=$(fw_list_sections '^VPN-Bypass-Net')
    local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    local tmp_list="/tmp/wgp_net_rm_$$.txt"
    : > "$tmp_list"
    local r name dev _ib_if _ib_dev
    for r in $rules; do
        name=$(uci -q get "firewall.${r}.name")
        dev=$(uci -q get "firewall.${r}.src_dev")
        local ifn="${name#VPN-Bypass-Net-}"
        [ -z "$dev" ] && dev="$ifn"
        printf '%s|%s\n' "$ifn" "$dev" >> "$tmp_list"
    done
    if [ -s "$_ib_conf" ]; then
        while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
            [ -z "$_ib_dev" ] && continue
            case "$_ib_if" in \#*) continue ;; esac
            if ! grep -qF "${_ib_if}|${_ib_dev}" "$tmp_list" 2>/dev/null; then
                printf '%s|%s\n' "$_ib_if" "$_ib_dev" >> "$tmp_list"
            fi
        done < "$_ib_conf"
    fi

    if [ ! -s "$tmp_list" ]; then
        rm -f "$tmp_list" 2>/dev/null
        echo "ℹ️ No active network bypass rules."
        pause
        return 0
    fi

    echo ""
    echo "Select network bypass to remove:"
    local idx=1
    while IFS='|' read -r _ifn _idev || [ -n "$_ifn" ]; do
        [ -z "$_ifn" ] && continue
        printf " %2d) %s (%s)\n" "$idx" "$(printf '%s' "$_ifn" | cut -c1-18)" "$(printf '%s' "$_idev" | cut -c1-12)"
        idx=$((idx + 1))
    done < "$tmp_list"
    local total=$((idx - 1))
    printf "Network # (1-%d) [0 cancel]: " "$total"
    local sel=""
    read_choice sel || { rm -f "$tmp_list" 2>/dev/null; return 0; }
    if [ -z "$sel" ] || [ "$sel" = "0" ]; then
        rm -f "$tmp_list" 2>/dev/null
        return 0
    fi
    if ! echo "$sel" | grep -qE '^[0-9]+$' || [ "$sel" -lt 1 ] || [ "$sel" -gt "$total" ]; then
        rm -f "$tmp_list" 2>/dev/null
        echo "❌ Invalid selection."
        pause
        return 1
    fi
    local line=$(sed -n "${sel}p" "$tmp_list")
    rm -f "$tmp_list" 2>/dev/null
    local sel_if="${line%%|*}"
    local sel_dev="${line#*|}"
    if is_interactive_tty && ! confirm_prompt "Remove network bypass '${sel_if}'?" "n"; then
        echo "⏩ Cancelled."
        pause
        return 0
    fi

    local pbr_tbl="${PBR_TABLE_ID:-100}"
    while true; do
        local _del_sec=""
        for r in $(fw_list_sections '^VPN-Bypass-Net'); do
            local rn=$(uci -q get "firewall.${r}.name")
            local rd=$(uci -q get "firewall.${r}.src_dev")
            local rif="${rn#VPN-Bypass-Net-}"
            if [ "$rif" = "$sel_if" ] || [ "$rd" = "$sel_dev" ]; then
                for _d in "$rd" "$rif" "$(uci -q get "network.${rif}.device")" "$(uci -q get "network.${rif}.ifname")"; do
                    [ -z "$_d" ] && continue
                    while ip rule show 2>/dev/null | grep -qE "iif ${_d}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
                        ip rule del iif "$_d" lookup "$pbr_tbl" 2>/dev/null || break
                    done
                done
                _del_sec="$r"
                break
            fi
        done
        [ -z "$_del_sec" ] && break
        uci -q delete "firewall.${_del_sec}"
    done
    for _d in "$sel_if" "$sel_dev" "$(uci -q get "network.${sel_if}.device")" "$(uci -q get "network.${sel_if}.ifname")"; do
        [ -z "$_d" ] && continue
        while ip rule show 2>/dev/null | grep -qE "iif ${_d}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
            ip rule del iif "$_d" lookup "$pbr_tbl" 2>/dev/null || break
        done
    done
    _remove_iface_bypass_entry "$sel_if" "$sel_dev"
    commit_firewall
    type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
    echo "✓ Removed network bypass '${sel_if}'."
    pause
}

network_bypass_menu() {
    local prev_depth="${WGOPILOT_DEPTH:-1}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))
    while true; do
        clear_screen
        hr
        echo "      📡  NETWORK / VLAN BYPASS 📡        "
        hr
        echo "Routes entire interfaces/SSIDs out WAN"
        hd
        echo "Active Network Rules:"

        local rules=$(fw_list_sections '^VPN-Bypass-Net')
        local _ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"

        if [ -z "$rules" ] && [ ! -s "$_ib_conf" ]; then
            echo "  (No active network bypass rules)"
        else
            for r in $rules; do
                local name=$(uci -q get firewall.${r}.name)
                local dev=$(uci -q get firewall.${r}.src_dev)
                [ -z "$dev" ] && dev="${name#VPN-Bypass-Net-}"
                local pbr_tbl="${PBR_TABLE_ID:-100}"
                local pbr_status="[Inactive]"
                if ip rule show 2>/dev/null | grep -qE "iif ${dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                    pbr_status="[🟢 WAN]"
                fi
                echo "  • ${name#VPN-Bypass-Net-} (${dev}) ${pbr_status}"
            done
            if [ -s "$_ib_conf" ]; then
                local pbr_tbl="${PBR_TABLE_ID:-100}"
                while IFS='|' read -r _ib_if _ib_dev || [ -n "$_ib_if" ]; do
                    [ -z "$_ib_dev" ] && continue
                    case "$_ib_if" in \#*) continue ;; esac
                    local pbr_status="[Inactive]"
                    if ip rule show 2>/dev/null | grep -qE "iif ${_ib_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                        pbr_status="[🟢 WAN]"
                    fi
                    echo "  • ${_ib_if} (${_ib_dev}) ${pbr_status}"
                done < "$_ib_conf"
            fi
        fi
        hr
        echo "Actions:"
        echo "  1) ➕ Add Network Bypass (Interface)"
        echo "  2) ➖ Remove Single Network Bypass"
        echo "  3) 🧹 Clear All Network Bypass Rules"
        echo "  4) 🔄 Re-sync Routing (Table ${PBR_TABLE_ID:-100})"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-4, J, 00, ?]: "
        if ! read_choice NET_CHOICE; then export WGOPILOT_DEPTH="$prev_depth"; return 0; fi

        case "$NET_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "split_tunnel"
                ;;
            1) add_network_bypass ;;
            2) remove_single_network_bypass ;;
            3) clear_all_network_bypasses ;;
            4)
                sync_pbr_rules
                echo "✓ Policy routing rules re-synchronized."
                pause
                ;;
            [jJ])
                related_tools_menu split-network "Interface Bypass"
                if [ $? -eq 99 ]; then export WGOPILOT_DEPTH="$prev_depth"; return 99; fi
                ;;
            00) export WGOPILOT_DEPTH="$prev_depth"; return 99 ;;
            0|[qQ]) export WGOPILOT_DEPTH="$prev_depth"; return 0 ;;
            "") continue ;;
            *)
                echo "❌ Invalid option."
                sleep 1
                ;;
        esac
    done
    export WGOPILOT_DEPTH="$prev_depth"
}

add_network_bypass() {
    clear_screen
    hr
    echo "  📡 SELECT NETWORK / VLAN TO BYPASS 📡  "
    hr

    local vpn_iface="${INTERFACE:-wgopilot}"
    local wan_iface=$(detect_wan_iface_name 2>/dev/null)
    wan_iface="${wan_iface:-wan}"

    rm -f /tmp/wgp_active_ifaces.$$
    local iface
    for iface in $(uci -q show network | grep '=interface' | cut -d'.' -f2 | cut -d'=' -f1); do
        case "$iface" in
            loopback|lan|br-lan|wan|wan6|wgserver|tun_ovpn|wgopilot|${vpn_iface}|${vpn_iface}_*|"$wan_iface"|"${wan_iface}6") continue ;;
        esac

        local _ubus_st="" dev=""
        if command -v ubus >/dev/null 2>&1; then
            _ubus_st=$(ubus call "network.interface.${iface}" status 2>/dev/null)
        fi
        if [ -n "$_ubus_st" ]; then
            dev=$(printf '%s' "$_ubus_st" | jsonfilter -e '@.l3_device' 2>/dev/null)
            [ -z "$dev" ] && dev=$(printf '%s' "$_ubus_st" | jsonfilter -e '@.device' 2>/dev/null)
        fi
        [ -z "$dev" ] && dev=$(uci -q get network.${iface}.device)
        [ -z "$dev" ] && dev=$(uci -q get network.${iface}.ifname)
        dev="${dev:-$iface}"
        case "$dev" in
            lo|lan|br-lan|wgserver|tun_ovpn|wgopilot|${vpn_iface}|${vpn_iface}_*) continue ;;
        esac

        local ip=""
        if [ -n "$_ubus_st" ]; then
            local ip_addr=$(printf '%s' "$_ubus_st" | jsonfilter -e '@.ipv4-address[0].address' 2>/dev/null)
            local ip_mask=$(printf '%s' "$_ubus_st" | jsonfilter -e '@.ipv4-address[0].mask' 2>/dev/null)
            [ -n "$ip_addr" ] && ip="${ip_addr}/${ip_mask:-24}"
        fi
        [ -z "$ip" ] && ip=$(uci -q get network.${iface}.ipaddr)

        local ssids=""
        if [ -f /etc/config/wireless ]; then
            for sec in $(uci -q show wireless | grep '=wifi-iface' | cut -d'.' -f2 | cut -d'=' -f1); do
                if [ "$(uci -q get wireless.${sec}.network)" = "$iface" ]; then
                    local s=$(uci -q get wireless.${sec}.ssid)
                    [ -n "$s" ] && ssids="${ssids}${s} "
                fi
            done
        fi
        ssids=$(echo "$ssids" | sed 's/ *$//')

        echo "${iface}|${dev}|${ip:-Unconfigured}|${ssids}" >> /tmp/wgp_active_ifaces.$$
    done

    if [ ! -s /tmp/wgp_active_ifaces.$$ ]; then
        display_error_banner "No Local Networks Found" \
            "No eligible local LAN, Guest, or VLAN network interfaces were found." \
            "Configure additional interfaces or Guest Wi-Fi in Network -> Interfaces."
        pause "Press Enter to return..."
        return
    fi

    local index=1
    while IFS='|' read -r n_iface n_dev n_ip n_ssids || [ -n "$n_iface" ]; do
        [ -z "$n_iface" ] && continue
        printf " %2d) %-8s [%s] %s\n" "$index" "$n_iface" "$n_dev" "${n_ip}"
        [ -n "$n_ssids" ] && printf "     SSID: %s\n" "$(_utf8_trunc "$n_ssids" 30)"
        index=$((index + 1))
    done < /tmp/wgp_active_ifaces.$$

    local total_ifaces=$((index - 1))
    hr
    echo "Enter numbers to bypass (e.g. 1, 2):"
    printf "Selection [0 to cancel]: "
    read_choice USER_SEL || { rm -f /tmp/wgp_active_ifaces.$$; return; }

    if [ "$USER_SEL" = "0" ] || [ -z "$USER_SEL" ]; then
        rm -f /tmp/wgp_active_ifaces.$$
        return
    fi

    local selected_indexes=$(parse_range_input "$USER_SEL")
    ensure_pbr_table_100
    ensure_pbr_local_vlan_rule

    local added_count=0
    for idx in $selected_indexes; do
        if echo "$idx" | grep -qE '^[0-9]+$' && [ "$idx" -ge 1 ] && [ "$idx" -le "$total_ifaces" ]; then
            local iface_line=$(sed -n "${idx}p" /tmp/wgp_active_ifaces.$$)
            local sel_iface="${iface_line%%|*}"
            local _iface_rest="${iface_line#*|}"
            local sel_dev="${_iface_rest%%|*}"

            local rule_name="VPN-Bypass-Net-${sel_iface}"

            # 1. Add Policy Routing Rule for interface device
            local pbr_tbl="${PBR_TABLE_ID:-100}"
            local pbr_prio="${PBR_PRIORITY:-1000}"
            if ! ip rule show 2>/dev/null | grep -qE "iif ${sel_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                ip rule add iif "$sel_dev" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
            fi

            # 2. Add Firewall Allow Rule in UCI only when interface belongs to a distinct non-LAN zone;
            # otherwise rely on apply_ks_conntrack_guard()'s iifname "$bd" oifname "$wan_dev" accept rule.
            local iface_zone=""
            for s in $(uci -q show firewall | grep '=zone' | cut -d'.' -f2 | cut -d'=' -f1); do
                local znet=$(uci -q get firewall.${s}.network)
                if echo "$znet" | grep -qw "$sel_iface"; then
                    iface_zone=$(uci -q get firewall.${s}.name)
                    break
                fi
            done
            local lan_z=$(detect_lan_firewall_zone)
            lan_z="${lan_z:-lan}"
            local wan_z=$(detect_wan_firewall_zone)

            if [ -n "$iface_zone" ] && [ "$iface_zone" != "$lan_z" ]; then
                local existing_r=$(uci -q show firewall | grep "name='${rule_name}'" | cut -d'.' -f2)
                if [ -z "$existing_r" ]; then
                    local rule_id=$(uci add firewall rule)
                    uci set firewall.${rule_id}.name="$rule_name"
                    uci set firewall.${rule_id}.src="$iface_zone"
                    uci set firewall.${rule_id}.src_dev="$sel_dev"
                    uci set firewall.${rule_id}.dest="$wan_z"
                    uci set firewall.${rule_id}.target='ACCEPT'
                fi
            else
                fw_delete_sections "^${rule_name}$" >/dev/null
                _record_iface_bypass "$sel_iface" "$sel_dev"
            fi

            echo "  [+] Bypassed ${sel_iface} (${sel_dev})"
            added_count=$((added_count + 1))
        fi
    done

    rm -f /tmp/wgp_active_ifaces.$$

    if [ $added_count -gt 0 ]; then
        commit_firewall
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
        echo "✓ Selected network(s) bypassed via WAN."
    else
        echo "⚠️ No valid networks were selected."
    fi
    pause
}

DOMAIN_HELPER="${INSTALL_DIR}/helpers/domain_bypass.sh"

get_device_bypass_count() {
    migrate_legacy_devices_vpn_conf
    local cnt s_conf b_conf sc bc
    cnt=$(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net' | wc -l | tr -d ' ')
    cnt=${cnt:-0}
    s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    b_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    if [ -s "$s_conf" ]; then
        sc=$(grep -vE '^[[:space:]]*(#|$)' "$s_conf" 2>/dev/null | wc -l | tr -d ' ')
        cnt=$((cnt + ${sc:-0}))
    fi
    if [ -s "$b_conf" ]; then
        bc=$(grep -vE '^[[:space:]]*(#|$)' "$b_conf" 2>/dev/null | wc -l | tr -d ' ')
        cnt=$((cnt + ${bc:-0}))
    fi
    echo "$cnt"
}

get_network_bypass_count() {
    local cnt ib_conf ibc
    cnt=$(fw_list_sections '^VPN-Bypass-Net' | wc -l | tr -d ' ')
    cnt=${cnt:-0}
    ib_conf="${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}"
    if [ -s "$ib_conf" ]; then
        ibc=$(grep -vE '^[[:space:]]*(#|$)' "$ib_conf" 2>/dev/null | wc -l | tr -d ' ')
        cnt=$((cnt + ${ibc:-0}))
    fi
    echo "$cnt"
}

get_domain_bypass_count() {
    local dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
    if [ -s "$dom_conf" ]; then
        grep -vE '^[[:space:]]*(#|$)' "$dom_conf" 2>/dev/null | wc -l | tr -d ' '
    else
        echo "0"
    fi
}

# ------------------------------------------------------------------------------
# 1-Click App & Domain(s) Presets (single source of truth for CLI, menus and Web)
# ------------------------------------------------------------------------------
BYPASS_PRESETS_FILE="${PATH_BYPASS_PRESETS:-/etc/wgopilot/bypass_presets.conf}"

write_default_presets_file() {
    acquire_file_lock "bypass_presets" 5 || return 1
    mkdir -p "$(dirname "$BYPASS_PRESETS_FILE")" 2>/dev/null
    local tmp_p="${BYPASS_PRESETS_FILE}.tmp.$$" _bp_u _bp_rc=1
    _bp_u=$(umask)
    umask 077
    if cat << 'EOF' > "$tmp_p" 2>/dev/null && chmod 600 "$tmp_p" 2>/dev/null && mv -f "$tmp_p" "$BYPASS_PRESETS_FILE" 2>/dev/null; then
netflix|🎬|Streaming CDN Group A|netflix.com nflxvideo.net nflximg.net nflxext.com netflixdnstest0.com
prime|📺|Streaming CDN Group B|primevideo.com amazonvideo.com aiv-cdn.net aiv-delivery.net atv-ps.amazon.com firetvcaptiveportal.com dp-gw-na.amazon.com mas-ext.amazon.com
disney|🎞️|Streaming CDN Group C|disneyplus.com hulu.com bamgrid.com dssott.com disney-plus.net
fast|📡|Free Ad-Supported TV CDNs|tubitv.com tubi.io tubi.video adrise.tv pluto.tv plutotv.net
ai|🤖|AI & Cloud API Domains|googleapis.com daily-cloudcode-pa.googleapis.com antigravity-unleash.goog antigravity.google googleusercontent.com gstatic.com accounts.google.com gemini.google.com dl.google.com openai.com chatgpt.com claude.ai anthropic.com
banking|🏦|Major US Banking Domains|chase.com bankofamerica.com wellsfargo.com capitalone.com citi.com americanexpress.com
EOF
        _bp_rc=0
    else
        rm -f "$tmp_p" 2>/dev/null
    fi
    umask "$_bp_u"
    release_file_lock "bypass_presets"
    return "$_bp_rc"
}

ensure_bypass_presets_file() {
    if [ ! -s "$BYPASS_PRESETS_FILE" ]; then
        write_default_presets_file
    fi
}

preset_label() {
    local q_key="$1"
    [ -z "$q_key" ] && return 1
    ensure_bypass_presets_file
    local lbl=""
    if [ -s "$BYPASS_PRESETS_FILE" ]; then
        lbl=$(awk -F'|' -v k="$q_key" '$1 == k { res = $2 " " $3 } END { if (res != "") print res }' "$BYPASS_PRESETS_FILE" 2>/dev/null)
        if [ -z "$lbl" ] && [ "$q_key" = "tubi" ]; then
            lbl=$(awk -F'|' '$1 == "fast" { res = $2 " " $3 } END { if (res != "") print res }' "$BYPASS_PRESETS_FILE" 2>/dev/null)
        fi
    fi
    if [ -n "$lbl" ]; then
        echo "$lbl"
        return 0
    fi
    case "$q_key" in
        netflix) echo "🎬 Streaming CDN Group A" ;;
        prime)   echo "📺 Streaming CDN Group B" ;;
        disney)  echo "🎞️ Streaming CDN Group C" ;;
        fast|tubi) echo "📡 Free Ad-Supported TV CDNs" ;;
        ai)      echo "🤖 AI & Cloud API Domains" ;;
        banking) echo "🏦 Major US Banking Domains" ;;
        *) return 1 ;;
    esac
}

emit_presets_json_array() {
    ensure_bypass_presets_file
    printf '['
    local first=1 p_key p_icon p_title p_doms
    if [ -s "$BYPASS_PRESETS_FILE" ]; then
        while IFS='|' read -r p_key p_icon p_title p_doms || [ -n "$p_key" ]; do
            [ -z "$p_key" ] && continue
            case "$p_key" in \#*) continue ;; esac
            [ -z "$p_doms" ] && continue
            [ -z "$p_icon" ] && p_icon="⚡"
            [ -z "$p_title" ] && p_title="$p_key"
            local is_def="false"
            case "$p_key" in
                netflix|prime|disney|fast|ai|banking) is_def="true" ;;
            esac
            local full_lbl="${p_icon} ${p_title}"
            [ $first -eq 0 ] && printf ','
            first=0
            printf '{"key":"%s","icon":"%s","title":"%s","label":"%s","domains":"%s","is_default":%s}' \
                "$(jesc "$p_key")" "$(jesc "$p_icon")" "$(jesc "$p_title")" "$(jesc "$full_lbl")" "$(jesc "$p_doms")" "$is_def"
        done < "$BYPASS_PRESETS_FILE"
    fi
    printf ']'
}

save_bypass_preset() {
    local raw_key="$1"
    local raw_icon="$2"
    local raw_title="$3"
    local raw_doms="$4"
    local clean_key=$(printf '%s' "$raw_key" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-' | cut -c1-24)
    local clean_icon=$(printf '%s' "$raw_icon" | tr -d '\r\n|"' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    [ -z "$clean_icon" ] && clean_icon="⚡"
    local clean_title=$(printf '%s' "$raw_title" | tr -d '\r\n|"' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    if [ -z "$clean_key" ]; then
        clean_key=$(printf '%s' "$clean_title" | tr 'A-Z ' 'a-z_' | tr -cd 'a-z0-9_-' | cut -c1-24)
    fi
    if [ -z "$clean_key" ] && [ -n "$clean_title" ]; then
        clean_key="preset_$(printf '%s' "$clean_title" | cksum | awk '{print $1}')"
    fi
    [ -z "$clean_title" ] && clean_title="$clean_key"
    if [ -z "$clean_key" ]; then
        echo '{"status":"error","message":"Please provide a valid preset key or title."}'
        return 1
    fi

    local norm_tokens=$(printf '%s' "$raw_doms" | tr '\r\n,;|' '     ')
    local valid_doms=""
    local tok
    for tok in $norm_tokens; do
        tok=$(printf '%s' "$tok" | tr 'A-Z' 'a-z' | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
        [ -z "$tok" ] && continue
        if echo "$tok" | grep -qE '^([a-z0-9]+(-[a-z0-9]+)*\.)+([a-z]{2,}|xn--[a-z0-9-]{2,})$'; then
            case " $valid_doms " in *" $tok "*) ;; *) valid_doms="${valid_doms:+$valid_doms }$tok" ;; esac
        elif echo "$tok" | grep -qE '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+(/[0-9]{1,2})?$'; then
            case " $valid_doms " in *" $tok "*) ;; *) valid_doms="${valid_doms:+$valid_doms }$tok" ;; esac
        else
            local exp_doms=$(sh "${HELPERS_DIR}/domain_bypass.sh" --discover "$tok" 2>/dev/null)
            if [ -n "$exp_doms" ]; then
                local ed
                for ed in $exp_doms; do
                    case " $valid_doms " in *" $ed "*) ;; *) valid_doms="${valid_doms:+$valid_doms }$ed" ;; esac
                done
            fi
        fi
    done

    if [ -z "$valid_doms" ]; then
        echo '{"status":"error","message":"No valid domains or recognizable app names found. Enter domains (e.g. tubitv.com pluto.tv) or an app name (e.g. tubi)."}'
        return 1
    fi

    if ! acquire_file_lock "bypass_presets" 5; then
        echo '{"status":"error","message":"Another process is updating presets. Please retry."}'
        return 1
    fi
    ensure_bypass_presets_file
    local tmp_p="${BYPASS_PRESETS_FILE}.tmp.$$" _bp_u
    _bp_u=$(umask)
    umask 077
    : > "$tmp_p"
    local found_existing=0
    local f_k f_i f_t f_d
    while IFS='|' read -r f_k f_i f_t f_d || [ -n "$f_k" ]; do
        [ -z "$f_k" ] && continue
        if [ "$f_k" = "$clean_key" ]; then
            printf '%s|%s|%s|%s\n' "$clean_key" "$clean_icon" "$clean_title" "$valid_doms" >> "$tmp_p"
            found_existing=1
        else
            printf '%s|%s|%s|%s\n' "$f_k" "$f_i" "$f_t" "$f_d" >> "$tmp_p"
        fi
    done < "$BYPASS_PRESETS_FILE"
    if [ "$found_existing" -eq 0 ]; then
        printf '%s|%s|%s|%s\n' "$clean_key" "$clean_icon" "$clean_title" "$valid_doms" >> "$tmp_p"
    fi
    chmod 600 "$tmp_p" 2>/dev/null || true
    mv -f "$tmp_p" "$BYPASS_PRESETS_FILE" 2>/dev/null || rm -f "$tmp_p" 2>/dev/null
    umask "$_bp_u"
    release_file_lock "bypass_presets"
    printf '{"status":"ok","key":"%s","icon":"%s","title":"%s","label":"%s %s","domains":"%s","updated":%s}\n' \
        "$(jesc "$clean_key")" "$(jesc "$clean_icon")" "$(jesc "$clean_title")" \
        "$(jesc "$clean_icon")" "$(jesc "$clean_title")" "$(jesc "$valid_doms")" "$(jb "$found_existing")"
    return 0
}

delete_bypass_preset() {
    local del_key=$(printf '%s' "$1" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    if [ -z "$del_key" ]; then
        echo '{"status":"error","message":"Missing preset key to delete."}'
        return 1
    fi
    if ! acquire_file_lock "bypass_presets" 5; then
        echo '{"status":"error","message":"Another process is updating presets. Please retry."}'
        return 1
    fi
    ensure_bypass_presets_file
    if ! grep -q "^${del_key}|" "$BYPASS_PRESETS_FILE" 2>/dev/null; then
        release_file_lock "bypass_presets"
        echo '{"status":"error","message":"Preset not found."}'
        return 1
    fi
    local tmp_p="${BYPASS_PRESETS_FILE}.tmp.$$" _grc=0 _bp_u
    _bp_u=$(umask)
    umask 077
    grep -v "^${del_key}|" "$BYPASS_PRESETS_FILE" > "$tmp_p" 2>/dev/null || _grc=$?
    if [ "$_grc" -gt 1 ]; then
        rm -f "$tmp_p" 2>/dev/null
        umask "$_bp_u"
        release_file_lock "bypass_presets"
        echo '{"status":"error","message":"Failed to update presets file."}'
        return 1
    fi
    chmod 600 "$tmp_p" 2>/dev/null || true
    if ! mv -f "$tmp_p" "$BYPASS_PRESETS_FILE" 2>/dev/null; then
        rm -f "$tmp_p" 2>/dev/null
        umask "$_bp_u"
        release_file_lock "bypass_presets"
        return 1
    fi
    umask "$_bp_u"
    release_file_lock "bypass_presets"
    printf '{"status":"ok","deleted":"%s"}\n' "$(jesc "$del_key")"
    return 0
}

apply_preset() {
    local name="$1" doms d added=0
    local dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
    doms=$(preset_domains "$name") || return 1
    acquire_file_lock "domains" 5 || return 1
    mkdir -p "$(dirname "$dom_conf")" 2>/dev/null
    local tmp_dom="${dom_conf}.tmp.$$" _ap_u
    _ap_u=$(umask)
    umask 077
    if [ -f "$dom_conf" ]; then
        if ! cp -f "$dom_conf" "$tmp_dom" 2>/dev/null; then
            rm -f "$tmp_dom" 2>/dev/null
            umask "$_ap_u"
            release_file_lock "domains"
            return 1
        fi
    else
        : > "$tmp_dom"
    fi
    for d in $doms; do
        if ! grep -q -F -x "$d" "$tmp_dom" 2>/dev/null; then
            printf '%s\n' "$d" >> "$tmp_dom"
            added=$((added + 1))
        fi
    done
    if [ "$added" -gt 0 ]; then
        chmod 600 "$tmp_dom" 2>/dev/null || true
        sync 2>/dev/null || true
        if ! mv -f "$tmp_dom" "$dom_conf" 2>/dev/null; then
            rm -f "$tmp_dom" 2>/dev/null
            added=0
        fi
    else
        rm -f "$tmp_dom" 2>/dev/null
    fi
    umask "$_ap_u"
    release_file_lock "domains"
    sh "${HELPERS_DIR}/domain_bypass.sh" --apply >/dev/null 2>&1
    echo "$added"
}

presets_menu() {
    local prev_depth="${WGOPILOT_DEPTH:-1}"
    export WGOPILOT_DEPTH=$((prev_depth + 1))
    while true; do
        ensure_bypass_presets_file
        clear_screen
        hr
        echo "  ⚡ 1-CLICK APP & DOMAIN(S) PRESETS ⚡   "
        hr
        echo "Bypass the VPN for app & domain groups:"
        hd
        local idx=1
        local p_key p_icon p_title p_doms
        while IFS='|' read -r p_key p_icon p_title p_doms || [ -n "$p_key" ]; do
            [ -z "$p_key" ] && continue
            case "$p_key" in \#*) continue ;; esac
            local d_cnt=$(echo "$p_doms" | wc -w | tr -d ' ')
            local d1=$(echo "$p_doms" | awk '{print $1}')
            local d2=$(echo "$p_doms" | awk '{print $2}')
            local preview="$d1"
            [ -n "$d2" ] && preview="${d1}, ${d2}"
            if [ "${d_cnt:-0}" -gt 2 ]; then
                preview="${preview}, +$((d_cnt - 2))"
            fi
            local _disp_title _disp_prev
            _disp_title="$p_title"
            [ ${#p_title} -gt 32 ] && _disp_title="$(_utf8_trunc "$p_title" 29)..."
            _disp_prev="$preview"
            [ ${#preview} -gt 34 ] && _disp_prev="$(_utf8_trunc "$preview" 31)..."
            printf " %2d) %s %s\n" "$idx" "${p_icon:-⚡}" "$_disp_title"
            printf "     (%s)\n" "$_disp_prev"
            idx=$((idx + 1))
        done < "$BYPASS_PRESETS_FILE"
        local max_idx=$((idx - 1))
        hd
        echo "  A) ➕ Add / Edit 1-Click Preset"
        echo "  D) 🗑️  Delete a Preset"
        echo "  R) 🔄 Reset Default Presets"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q, 1-%d, A/D/R/J, 00, ?]: " "$max_idx"
        read_choice PRE_CHOICE || { export WGOPILOT_DEPTH="$prev_depth"; return 0; }
        case "$PRE_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "presets"
                continue
                ;;
            [jJ])
                related_tools_menu split-presets "1-Click Presets"
                [ $? -eq 99 ] && { export WGOPILOT_DEPTH="$prev_depth"; return 99; }
                continue
                ;;
            [aA])
                clear_screen
                hr
                echo "   ➕  ADD / EDIT 1-CLICK PRESET ➕       "
                hr
                echo "Create a new preset or update an existing"
                echo "preset by entering its key, title, and"
                echo "domains (or an app name like 'tubi'):"
                hd
                printf "Preset Title (e.g. Peacock) [0 cancel]: "
                local in_title=""
                read_choice in_title || continue
                [ -z "$in_title" ] || [ "$in_title" = "0" ] && continue
                local def_key=$(printf '%s' "$in_title" | tr 'A-Z ' 'a-z_' | tr -cd 'a-z0-9_-' | cut -c1-20)
                printf "Short Key [Enter='%s']: " "$def_key"
                local in_key=""
                read_choice in_key || continue
                [ -z "$in_key" ] && in_key="$def_key"
                printf "Icon Emoji [Enter='⚡']: "
                local in_icon=""
                read_choice in_icon || continue
                [ -z "$in_icon" ] && in_icon="⚡"
                printf "Domains or App (e.g. peacocktv.com): "
                local in_doms=""
                read_choice in_doms || continue
                [ -z "$in_doms" ] || [ "$in_doms" = "0" ] && continue
                local save_out=$(save_bypass_preset "$in_key" "$in_icon" "$in_title" "$in_doms")
                cli_print_json_result "$save_out" "Saved Preset: ${in_icon} ${in_title}" "Could not save preset."
                pause
                continue
                ;;
            [dD])
                echo ""
                printf "Preset # (1-%d) or key [0 cancel]: " "$max_idx"
                local del_in=""
                read_choice del_in || continue
                [ -z "$del_in" ] || [ "$del_in" = "0" ] && continue
                local target_k="$del_in"
                if echo "$del_in" | grep -qE '^[0-9]+$'; then
                    target_k=$(awk -F'|' -v n="$del_in" '!/^[[:space:]]*#/ && NF>=4 { c++; if (c==n) { print $1; exit } }' "$BYPASS_PRESETS_FILE")
                fi
                if [ -n "$target_k" ] && awk -F'|' -v k="$target_k" '!/^[[:space:]]*#/ && $1==k {f=1; exit} END{exit !f}' "$BYPASS_PRESETS_FILE" 2>/dev/null; then
                    if is_interactive_tty; then
                        if ! confirm_prompt "Delete preset '${target_k}'?" "n"; then
                            echo "⏩ Cancelled."
                            pause
                            continue
                        fi
                    fi
                    if delete_bypass_preset "$target_k" | grep -q '"status":"ok"'; then
                        echo "✓ Deleted preset '$target_k'."
                    else
                        echo "❌ Preset '$del_in' not found."
                    fi
                else
                    echo "❌ Preset '$del_in' not found."
                fi
                pause
                continue
                ;;
            [rR])
                echo ""
                if confirm_prompt "Reset to the 6 default 1-Click Presets?" "n"; then
                    write_default_presets_file
                    echo "✓ Default 1-Click Presets restored."
                fi
                pause
                continue
                ;;
            "") continue ;;
            00) export WGOPILOT_DEPTH="$prev_depth"; return 99 ;;
            0|[qQ]|[bB]|back|Back) export WGOPILOT_DEPTH="$prev_depth"; return 0 ;;
            *)
                if echo "$PRE_CHOICE" | grep -qE '^[0-9]+$' && [ "$PRE_CHOICE" -ge 1 ] && [ "$PRE_CHOICE" -le "$max_idx" ]; then
                    local key=$(awk -F'|' -v n="$PRE_CHOICE" '!/^[[:space:]]*#/ && NF>=4 { c++; if (c==n) { print $1; exit } }' "$BYPASS_PRESETS_FILE")
                    if [ -n "$key" ]; then
                        local n=$(apply_preset "$key")
                        echo "✓ $(preset_label "$key"): ${n:-0} new domain(s) added."
                        pause
                    fi
                else
                    echo "❌ Invalid option."
                    sleep 1
                fi
                continue
                ;;
        esac
    done
    export WGOPILOT_DEPTH="$prev_depth"
}

split_tunnel_menu() {
    sync_pbr_rules
    while true; do
        clear_screen
        local dev_cnt=$(get_device_bypass_count)
        dev_cnt=${dev_cnt:-0}
        local net_cnt=$(get_network_bypass_count)
        net_cnt=${net_cnt:-0}
        local dom_cnt=$(get_domain_bypass_count)
        dom_cnt=${dom_cnt:-0}

        hr
        echo "   🔀  SPLIT-TUNNEL & BYPASS HUB 🔀      "
        hr
        echo "Route specific devices or domains out WAN"
        hd
        echo "Active Bypass Status:"
        echo "  • Devices   : ${dev_cnt} active"
        echo "  • Networks  : ${net_cnt} active"
        echo "  • Domains   : ${dom_cnt} active"
        hr
        echo "  1) 📱 Device Split-Tunneling"
        echo "  2) 🌳 1-Click App & Service Presets"
        echo "  3) 🌐 Custom Domain & App Bypass"
        echo "  4) 🔍 Test Website (VPN vs WAN)"
        local dom_cc dom_badge="OFF"
        dom_cc=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off")
        if [ -n "$dom_cc" ] && [ "$dom_cc" != "off" ]; then
            dom_badge=$(printf '%s' "$dom_cc" | tr 'a-z' 'A-Z')
        fi
        echo "  5) 📡 Network / VLAN Bypass"
        echo "  6) 🏛️  Domestic Direct Routing [${dom_badge}]"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ "${WGOPILOT_DEPTH:-0}" -ge 2 ]; then
            printf "Option [0/q back, 1-6, J, 00, ?]: "
        else
            printf "Option [0/q back, 1-6, J, ?]: "
        fi
        read_choice ST_CHOICE || return 0

        case "$ST_CHOICE" in
            1)
                device_bypass_menu
                [ $? -eq 99 ] && return 99
                ;;
            2)
                presets_menu
                [ $? -eq 99 ] && return 99
                ;;
            3)
                run_helper "$DOMAIN_HELPER" "Domain Split-Tunneling"
                [ $? -eq 99 ] && return 99
                ;;
            4)
                sh "$DOMAIN_HELPER" --test-domain
                ;;
            5)
                network_bypass_menu
                [ $? -eq 99 ] && return 99
                ;;
            6)
                local cur_dom
                cur_dom=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off")
                echo "Domestic Country Services Bypass:"
                echo "Current: [${cur_dom}]"
                echo "Supported: ir, cn, ru, by, mm"
                echo "           tr, vn, cu, ve, off"
                printf "Country code [or 'off' to disable]: "
                local c_c=""
                read_choice c_c || continue
                if [ -n "$c_c" ]; then
                    local _db_out
                    _db_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --domestic-bypass "$c_c")
                    cli_print_json_result "$_db_out" "Domestic bypass updated." "Failed to update domestic bypass."
                fi
                pause
                ;;
            [jJ])
                related_tools_menu split "Split-Tunnel"
                [ $? -eq 99 ] && return 99
                ;;
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "split_tunnel"
                ;;
            "") continue ;;
            00) return 99 ;;
            0|[qQ]|[bB]|back|Back) return 0 ;;
            *)
                echo "❌ Invalid option."
                sleep 1
                ;;
        esac
    done
}

_is_device_ip_connected() {
    local _chk_ip="$1"
    [ -z "$_chk_ip" ] && return 1
    if [ "${_ST_CACHE_READY:-0}" = "1" ]; then
        if [ -n "$_CACHED_DHCP_LEASES" ] && printf '%s\n' "$_CACHED_DHCP_LEASES" | awk -v ip="$_chk_ip" '$3 == ip { found=1; exit } END { exit !found }' 2>/dev/null; then
            return 0
        fi
        if [ -n "$_CACHED_IP_NEIGH" ] && printf '%s\n' "$_CACHED_IP_NEIGH" | awk -v ip="$_chk_ip" '$1 == ip && /REACHABLE|STALE|DELAY/ { found=1; exit } END { exit !found }' 2>/dev/null; then
            return 0
        fi
        if [ "${_CACHED_HAS_WGSERVER:-0}" -eq 1 ] && [ -s /etc/wgopilot/server/clients.db ] && [ -n "$_CACHED_WG_HS" ]; then
            local _wg_pk
            _wg_pk=$(awk -F'|' -v ip="$_chk_ip" '$2 == ip && $6 != "0" {print $3; exit}' /etc/wgopilot/server/clients.db 2>/dev/null)
            if [ -n "$_wg_pk" ]; then
                local _hs_ts
                _hs_ts=$(printf '%s\n' "$_CACHED_WG_HS" | awk -v pk="$_wg_pk" '$1 == pk {print $2; exit}')
                if [ -n "$_hs_ts" ] && [ "$_hs_ts" -gt 0 ] 2>/dev/null && [ $((${_CACHED_NOW_S:-0} - _hs_ts)) -lt 180 ]; then
                    return 0
                fi
            fi
        fi
    else
        if [ -s /tmp/dhcp.leases ] && awk -v ip="$_chk_ip" '$3 == ip { found=1; exit } END { exit !found }' /tmp/dhcp.leases 2>/dev/null; then
            return 0
        fi
        if ip neigh show "$_chk_ip" 2>/dev/null | grep -qE 'REACHABLE|STALE|DELAY'; then
            return 0
        fi
        if [ -s /etc/wgopilot/server/clients.db ] && uci -q get network.wgserver >/dev/null 2>&1; then
            local _wg_pk
            _wg_pk=$(awk -F'|' -v ip="$_chk_ip" '$2 == ip && $6 != "0" {print $3; exit}' /etc/wgopilot/server/clients.db 2>/dev/null)
            if [ -n "$_wg_pk" ] && command -v wg >/dev/null 2>&1; then
                local _hs_ts _now_s
                _hs_ts=$(wg show wgserver latest-handshakes 2>/dev/null | awk -v pk="$_wg_pk" '$1 == pk {print $2; exit}')
                _now_s=$(date +%s 2>/dev/null || echo 0)
                if [ -n "$_hs_ts" ] && [ "$_hs_ts" -gt 0 ] 2>/dev/null && [ $((_now_s - _hs_ts)) -lt 180 ]; then
                    return 0
                fi
            fi
        fi
    fi
    local _osf
    for _osf in /tmp/wgopilot_ovpnsrv_udp.status /tmp/wgopilot_ovpnsrv_tcp.status; do
        [ -s "$_osf" ] || continue
        if awk -F',' -v ip="$_chk_ip" '
            /^ROUTING TABLE/ { in_rt=1; next }
            /^GLOBAL STATS/ || /^END/ { in_rt=0 }
            in_rt && $1 == ip { found=1; exit }
            /^CLIENT_LIST,/ && $4 == ip { found=1; exit }
            END { exit !found }
        ' "$_osf" 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

# ------------------------------------------------------------------------------
# Command-Line Dispatch Routing
# ------------------------------------------------------------------------------
case "$1" in
    --devices-json|--list-json)
        migrate_legacy_devices_vpn_conf
        sync_pbr_rules
        pbr_tbl="${PBR_TABLE_ID:-100}"
        _ST_CACHE_READY=1
        _CACHED_UCI_FW_LOADED=1
        _CACHED_UCI_FIREWALL=$(uci -q show firewall 2>/dev/null)
        _CACHED_IP_RULES=$(ip rule show 2>/dev/null)
        _CACHED_IP_NEIGH=$(ip neigh show 2>/dev/null)
        _CACHED_NOW_S=$(date +%s 2>/dev/null || echo 0)
        _CACHED_DHCP_LEASES=""
        [ -s /tmp/dhcp.leases ] && _CACHED_DHCP_LEASES=$(cat /tmp/dhcp.leases 2>/dev/null)
        _CACHED_HAS_WGSERVER=0
        _CACHED_WG_HS=""
        if uci -q get network.wgserver >/dev/null 2>&1; then
            _CACHED_HAS_WGSERVER=1
            command -v wg >/dev/null 2>&1 && _CACHED_WG_HS=$(wg show wgserver latest-handshakes 2>/dev/null)
        fi
        printf '{"status":"ok","rules":['
        first=1
        seen_rule_ips=" "
        for r in $(fw_list_sections '^VPN-Bypass' '^VPN-Bypass-Net'); do
            r_name=$(uci -q get firewall.${r}.name)
            r_ip=$(uci -q get firewall.${r}.src_ip)
            [ -z "$r_ip" ] && continue
            seen_rule_ips="${seen_rule_ips}${r_ip} "
            r_active=false
            if printf '%s\n' "$_CACHED_IP_RULES" | grep -q "from $r_ip lookup $pbr_tbl"; then
                r_active=true
            fi
            r_conn=false
            _is_device_ip_connected "$r_ip" && r_conn=true
            [ $first -eq 1 ] && first=0 || printf ','
            _r_stripped="${r_name#VPN-Bypass-}"
            clean_disp=$(printf '%s' "$_r_stripped" | tr '"' "'")
            r_custom=$(get_friendly_device_name "" "$r_ip")
            [ -n "$r_custom" ] && clean_disp="$r_custom"
            printf '{"id":"%s","name":"%s","ip":"%s","policy":"wan","active":%s,"connected":%s}' "$r" "$(jesc "$clean_disp")" "$r_ip" "$r_active" "$r_conn"
        done
        for _pf_pair in \
            "vpn_only|${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" \
            "block|${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"; do
            _pol="${_pf_pair%%|*}"
            _pfile="${_pf_pair#*|}"
            [ -s "$_pfile" ] || continue
            while read -r _pip || [ -n "$_pip" ]; do
                _pip=$(printf '%s' "$_pip" | sed 's/#.*//' | tr -d ' \t\r\n')
                [ -z "$_pip" ] && continue
                case "$seen_rule_ips" in *" ${_pip} "*) continue ;; esac
                seen_rule_ips="${seen_rule_ips}${_pip} "
                _pdisp=$(get_friendly_device_name "" "$_pip")
                if [ -z "$_pdisp" ] && [ -n "$_CACHED_DHCP_LEASES" ]; then
                    _pdisp=$(printf '%s\n' "$_CACHED_DHCP_LEASES" | awk -v ip="$_pip" '$3 == ip && $4 != "*" { print $4; exit }' 2>/dev/null)
                fi
                [ -z "$_pdisp" ] && _pdisp="Device-${_pip##*.}"
                _pconn=false
                _is_device_ip_connected "$_pip" && _pconn=true
                [ $first -eq 1 ] && first=0 || printf ','
                printf '{"id":"policy_%s_%s","name":"%s","ip":"%s","policy":"%s","active":true,"connected":%s}' \
                    "$_pol" "$(jesc "$_pip")" "$(jesc "$_pdisp")" "$(jesc "$_pip")" "$_pol" "$_pconn"
            done < "$_pfile"
        done
        printf '],"devices":['
        first=1
        seen_dev_ips=" "
        if [ -n "$_CACHED_DHCP_LEASES" ]; then
            while read -r ts mac ip host client_id; do
                [ -z "$ip" ] && continue
                [ "$ip" = "duid" ] && continue
                case "$ip" in
                    *.*.*.*) ;;
                    *) continue ;;
                esac
                seen_dev_ips="${seen_dev_ips}${ip} "
                dev_policy=$(get_device_policy "$ip")

                is_bypassed=false
                [ "$dev_policy" = "wan" ] && is_bypassed=true
                disp_host="$host"
                [ "$disp_host" = "*" ] || [ -z "$disp_host" ] && disp_host="Client-${ip##*.}"
                dhcp_orig="$disp_host"
                custom_n=$(get_friendly_device_name "$mac" "$ip")
                [ -n "$custom_n" ] && disp_host="$custom_n"
                disp_host_esc=$(jesc "$disp_host")
                dhcp_orig_esc=$(jesc "$dhcp_orig")
                custom_n_esc=$(jesc "$custom_n")
                if [ $first -eq 1 ]; then
                    first=0
                else
                    echo ","
                fi
                printf '{"ip":"%s","mac":"%s","name":"%s","dhcp_name":"%s","custom_name":"%s","bypassed":%s,"policy":"%s"}' "$ip" "$mac" "$disp_host_esc" "$dhcp_orig_esc" "$custom_n_esc" "$is_bypassed" "$dev_policy"
            done <<EOF
$_CACHED_DHCP_LEASES
EOF
        fi
        if [ "${_CACHED_HAS_WGSERVER:-0}" -eq 1 ] && [ -s /etc/wgopilot/server/clients.db ]; then
            while IFS='|' read -r w_name w_ip w_pk w_psk w_date w_en w_exp w_sub || [ -n "$w_name" ]; do
                [ -z "$w_name" ] || [ -z "$w_ip" ] || [ "$w_en" = "0" ] && continue
                seen_dev_ips="${seen_dev_ips}${w_ip} "
                dev_policy=$(get_device_policy "$w_ip")
                is_bypassed=false
                [ "$dev_policy" = "wan" ] && is_bypassed=true
                custom_n=$(get_friendly_device_name "WG-PEER" "$w_ip")
                disp_host="${custom_n:-$w_name}"
                if [ $first -eq 1 ]; then
                    first=0
                else
                    echo ","
                fi
                printf '{"ip":"%s","mac":"WG-PEER","name":"%s","dhcp_name":"%s (Inbound Server)","custom_name":"%s","bypassed":%s,"policy":"%s","is_wgserver_peer":true}' \
                    "$(jesc "$w_ip")" "$(jesc "$disp_host")" "$(jesc "$w_name")" "$(jesc "$custom_n")" "$is_bypassed" "$dev_policy"
            done < /etc/wgopilot/server/clients.db
        fi
        for _osf in /tmp/wgopilot_ovpnsrv_udp.status /tmp/wgopilot_ovpnsrv_tcp.status; do
            [ -s "$_osf" ] || continue
            _ovpn_rows=$(awk -F',' '
                /^ROUTING TABLE/ { in_rt=1; next }
                /^GLOBAL STATS/ || /^END/ { in_rt=0 }
                in_rt && $1 ~ /^10\.10\.2[01]\./ && $2 != "Common Name" && $2 != "" {
                    gsub(/\r/, "", $0)
                    print $1 "|" $2
                }
                /^CLIENT_LIST,/ && $4 ~ /^10\.10\.2[01]\./ && $2 != "" {
                    gsub(/\r/, "", $0)
                    print $4 "|" $2
                }
            ' "$_osf" 2>/dev/null)
            while IFS= read -r _orow; do
                [ -z "$_orow" ] && continue
                o_ip="${_orow%%|*}"
                o_name="${_orow#*|}"
                [ -z "$o_ip" ] && continue
                case "$seen_dev_ips" in *" ${o_ip} "*) continue ;; esac
                seen_dev_ips="${seen_dev_ips}${o_ip} "
                dev_policy=$(get_device_policy "$o_ip")
                is_bypassed=false
                [ "$dev_policy" = "wan" ] && is_bypassed=true
                custom_n=$(get_friendly_device_name "OVPN-PEER" "$o_ip")
                disp_host="${custom_n:-$o_name}"
                if [ $first -eq 1 ]; then
                    first=0
                else
                    echo ","
                fi
                printf '{"ip":"%s","mac":"OVPN-PEER","name":"%s","dhcp_name":"%s (Inbound OpenVPN®)","custom_name":"%s","bypassed":%s,"policy":"%s","is_ovpnserver_peer":true}' \
                    "$(jesc "$o_ip")" "$(jesc "$disp_host")" "$(jesc "$o_name")" "$(jesc "$custom_n")" "$is_bypassed" "$dev_policy"
            done <<EOF
$_ovpn_rows
EOF
        done
        printf '],"presets":'
        emit_presets_json_array
        printf '}\n'
        exit 0
        ;;

    --set-device-name)
        shift
        t_mac="$1"
        t_ip="$2"
        t_name="$3"
        if [ -z "$t_mac" ] && [ -z "$t_ip" ]; then
            echo '{"status":"error","message":"MAC or IP address is required to rename a device."}'
            exit 1
        fi
        set_device_name "$t_mac" "$t_ip" "$t_name"
        rc=$?
        if [ "$rc" -ne 0 ]; then
            echo '{"status":"error","message":"Failed to save friendly device name."}'
            exit "$rc"
        fi
        clean_n=$(printf '%s' "$t_name" | tr -d '\r\n|"' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        printf '{"status":"ok","mac":"%s","ip":"%s","name":"%s","message":"Saved friendly name."}\n' "$(jesc "$t_mac")" "$(jesc "$t_ip")" "$(jesc "$clean_n")"
        exit "$rc"
        ;;

    --set-device-policy)
        shift
        set_device_policy "$1" "$2" "$3"
        exit $?
        ;;

    --add-device|--add-device-bypass)
        shift
        set_device_policy "$1" "wan" "$2"
        exit $?
        ;;

    --remove-device|--remove-device-bypass)
        shift
        set_device_policy "$1" "vpn"
        exit $?
        ;;

    --toggle-device|--toggle-device-bypass)
        shift
        curr_p=$(get_device_policy "$1")
        if [ "$curr_p" = "wan" ]; then
            set_device_policy "$1" "vpn"
        else
            set_device_policy "$1" "wan" "$2"
        fi
        exit $?
        ;;

    --sync|--resync)
        sync_pbr_rules
        echo '{"status":"ok"}'
        exit 0
        ;;

    --interfaces-json)
        vpn_iface="${INTERFACE:-wgopilot}"
        wan_iface=$(detect_wan_iface_name 2>/dev/null)
        wan_iface="${wan_iface:-wan}"
        pbr_tbl="${PBR_TABLE_ID:-100}"
        printf '{"status":"ok","interfaces":['
        first=1
        for sec in $(uci -q show network | grep '=interface' | cut -d'.' -f2 | cut -d'=' -f1); do
            case "$sec" in
                loopback|lan|br-lan|wan|wan6|wgserver|tun_ovpn|wgopilot|${vpn_iface}|${vpn_iface}_*|"$wan_iface"|"${wan_iface}6") continue ;;
            esac
            dev=$(uci -q get network.${sec}.device)
            [ -z "$dev" ] && dev=$(uci -q get network.${sec}.ifname)
            [ -z "$dev" ] && dev="$sec"
            case "$dev" in
                lo|lan|br-lan|wgserver|tun_ovpn|wgopilot|${vpn_iface}|${vpn_iface}_*) continue ;;
            esac
            ipaddr=$(uci -q get network.${sec}.ipaddr || echo "")

            is_bypassed=false
            if ip rule show 2>/dev/null | grep -qE "iif ${dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
                is_bypassed=true
            fi

            [ $first -eq 0 ] && printf ','
            first=0
            printf '{"interface":"%s","device":"%s","ip":"%s","bypassed":%s}' \
                "$(jesc "$sec")" "$(jesc "$dev")" "$(jesc "$ipaddr")" "$is_bypassed"
        done
        printf ']}\n'
        exit 0
        ;;

    --add-iface-bypass)
        shift
        target_if=$(printf '%s' "$1" | tr -d '\r\n|' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        target_dev=$(printf '%s' "$2" | tr -d '\r\n|' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [ -z "$target_dev" ] && target_dev="$target_if"
        [ -z "$target_if" ] && target_if="$target_dev"
        if [ -z "$target_if" ] || [ -z "$target_dev" ]; then
            echo '{"status":"error","message":"Interface or device name is required."}'
            exit 1
        fi
        case "$target_if" in
            *[!a-zA-Z0-9_.:@-]*)
                echo '{"status":"error","message":"Invalid interface name."}'
                exit 1
                ;;
        esac
        case "$target_dev" in
            *[!a-zA-Z0-9_.:@-]*)
                echo '{"status":"error","message":"Invalid device name."}'
                exit 1
                ;;
        esac
        pbr_tbl="${PBR_TABLE_ID:-100}"
        pbr_prio="${PBR_PRIORITY:-1000}"
        ensure_pbr_table_100
    ensure_pbr_local_vlan_rule
        if ! ip rule show 2>/dev/null | grep -qE "iif ${target_dev}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; then
            ip rule add iif "$target_dev" lookup "$pbr_tbl" priority "$pbr_prio" 2>/dev/null
        fi
        lan_z=$(detect_lan_firewall_zone)
        lan_z="${lan_z:-lan}"
        wan_z=$(detect_wan_firewall_zone)
        if_zone=""
        if [ -n "$target_if" ]; then
            if_zone=$(uci -q show firewall 2>/dev/null | awk -v ifn="$target_if" '
                /^firewall\.@?zone\[[0-9]+\].name=/ || /^firewall\.[^.]+\.name=/ {
                    z=$0; sub(/^[^=]+=/, "", z); gsub(/[\x27"]/, "", z)
                }
                /firewall\.[^.]+\.network=/ {
                    val=$0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
                    n=split(val, arr, /[ \t]+/)
                    for (i=1; i<=n; i++) {
                        if (arr[i] == ifn) { print z; exit }
                    }
                }
            ')
        fi
        rule_name="VPN-Bypass-Net-${target_if}"
        if [ -n "$if_zone" ] && [ "$if_zone" != "$lan_z" ]; then
            existing_r=$(uci -q show firewall | grep "name='${rule_name}'" | cut -d'.' -f2)
            if [ -z "$existing_r" ]; then
                rule_id=$(uci add firewall rule)
                uci set firewall.${rule_id}.name="$rule_name"
                uci set firewall.${rule_id}.src="$if_zone"
                uci set firewall.${rule_id}.src_dev="$target_dev"
                uci set firewall.${rule_id}.dest="${wan_z:-wan}"
                uci set firewall.${rule_id}.target='ACCEPT'
                commit_firewall
            fi
        else
            _record_iface_bypass "$target_if" "$target_dev"
            fw_delete_sections "^${rule_name}$" >/dev/null && commit_firewall
        fi
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
        printf '{"status":"ok","device":"%s","bypassed":true}\n' "$(jesc "$target_dev")"
        exit 0
        ;;

    --remove-iface-bypass)
        shift
        target_arg="$1"
        target_dev="${2:-$1}"
        pbr_tbl="${PBR_TABLE_ID:-100}"
        while true; do
            _del_sec=""
            for _r in $(fw_list_sections '^VPN-Bypass-Net'); do
                _rn=$(uci -q get firewall.${_r}.name)
                _rd=$(uci -q get firewall.${_r}.src_dev)
                _rif="${_rn#VPN-Bypass-Net-}"
                if [ "$_rif" = "$target_arg" ] || [ "$_rif" = "$target_dev" ] || [ "$_rd" = "$target_arg" ] || [ "$_rd" = "$target_dev" ]; then
                    for _d in "$_rd" "$_rif" "$(uci -q get network.${_rif}.device)" "$(uci -q get network.${_rif}.ifname)"; do
                        [ -z "$_d" ] && continue
                        while ip rule show 2>/dev/null | grep -qE "iif ${_d}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
                            ip rule del iif "$_d" lookup "$pbr_tbl" 2>/dev/null || break
                        done
                    done
                    _del_sec="$_r"
                    break
                fi
            done
            [ -z "$_del_sec" ] && break
            uci -q delete "firewall.${_del_sec}"
        done
        for _d in "$target_arg" "$target_dev" "$(uci -q get network.${target_arg}.device)" "$(uci -q get network.${target_arg}.ifname)"; do
            [ -z "$_d" ] && continue
            while ip rule show 2>/dev/null | grep -qE "iif ${_d}( \[detached\])? lookup ${pbr_tbl}([[:space:]]|\$)"; do
                ip rule del iif "$_d" lookup "$pbr_tbl" 2>/dev/null || break
            done
        done
        _remove_iface_bypass_entry "$target_arg" "$target_dev"
        fw_delete_sections "^VPN-Bypass-Net-${target_arg}$" >/dev/null
        fw_delete_where src_dev "$target_dev" '^VPN-Bypass-Net' >/dev/null
        commit_firewall
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard >/dev/null 2>&1
        printf '{"status":"ok","device":"%s","bypassed":false}\n' "$(jesc "$target_dev")"
        exit 0
        ;;

    --clear-devices)
        n=$(do_clear_device_bypasses)
        echo '{"status":"ok","removed":'"${n:-0}"'}'
        exit 0
        ;;

    --clear-networks)
        n=$(do_clear_network_bypasses)
        echo '{"status":"ok","removed":'"${n:-0}"'}'
        exit 0
        ;;

    --list-presets)
        printf '{"status":"ok","presets":'
        emit_presets_json_array
        printf '}\n'
        exit 0
        ;;

    --preset)
        shift
        key="$1"
        if ! preset_domains "$key" >/dev/null 2>&1; then
            echo '{"status":"error","message":"Unknown preset key."}'
            exit 1
        fi
        n=$(apply_preset "$key")
        lbl=$(preset_label "$key")
        printf '{"status":"ok","service":"%s","label":"%s","added":%d}\n' "$(jesc "$key")" "$(jesc "$lbl")" "${n:-0}"
        exit 0
        ;;

    --save-preset)
        shift
        save_bypass_preset "$1" "$2" "$3" "$4"
        exit $?
        ;;

    --delete-preset)
        shift
        delete_bypass_preset "$1"
        exit $?
        ;;

    --reset-presets)
        write_default_presets_file
        rc=$?
        if [ "$rc" -ne 0 ]; then
            echo '{"status":"error","message":"Failed to reset bypass presets."}'
            exit "$rc"
        fi
        printf '{"status":"ok","presets":'
        emit_presets_json_array
        printf '}\n'
        exit "$rc"
        ;;

    --devices-menu)
        device_bypass_menu
        exit $?
        ;;

    --presets-menu)
        presets_menu
        exit $?
        ;;

    --network-menu)
        network_bypass_menu
        exit $?
        ;;

    *)
        split_tunnel_menu
        exit $?
        ;;
esac
