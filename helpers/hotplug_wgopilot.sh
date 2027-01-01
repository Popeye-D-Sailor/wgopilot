#!/bin/sh
# ==============================================================================
# Helper: OpenWrt Hotplug Interface Handler (/etc/hotplug.d/iface/99-wgopilot)
# Coordinates with WGOPilot lockfile so hotplug never steps on active CLI/Web/
# Autopilot transitions, prevents duplicate default routes, and keeps Table 100
# & wan_bypass_v4 intact across netifd / firewall reloads.
# ==============================================================================

CONF_FILE="${CONF_FILE:-/etc/wgopilot.conf}"
TARGET_IFACE="wgopilot"
INSTALL_DIR="/usr/share/wgopilot"
WAN_IFACE="wan"
_CFG_WAN_IF=""
if [ -f "$CONF_FILE" ]; then
    _cr=$(printf '\r')
    while IFS= read -r _line || [ -n "$_line" ]; do
        case "$_line" in
            INTERFACE=*)
                _v="${_line#*=}"; _v="${_v%"$_cr"}"; _v="${_v#\"}"; _v="${_v%\"}"; _v="${_v#\'}"; _v="${_v%\'}"
                [ -n "$_v" ] && TARGET_IFACE="$_v"
                ;;
            INSTALL_DIR=*)
                _v="${_line#*=}"; _v="${_v%"$_cr"}"; _v="${_v#\"}"; _v="${_v%\"}"; _v="${_v#\'}"; _v="${_v%\'}"
                [ -n "$_v" ] && [ -d "$_v" ] && INSTALL_DIR="$_v"
                ;;
            WAN_INTERFACE=*)
                _v="${_line#*=}"; _v="${_v%"$_cr"}"; _v="${_v#\"}"; _v="${_v%\"}"; _v="${_v#\'}"; _v="${_v%\'}"
                [ -n "$_v" ] && _CFG_WAN_IF="$_v"
                ;;
        esac
    done < "$CONF_FILE"
fi
_CFG_WAN_DEV=""
_resolve_hotplug_uci_for_netdev() {
    local _rdev="${1%%@*}"
    [ -z "$_rdev" ] && return 1
    uci show network 2>/dev/null | awk -v dev="$_rdev" -v tgt="$TARGET_IFACE" '
        /^network\.[^.]+\.(device|ifname)=/ {
            eq = index($0, "=")
            lhs = substr($0, 1, eq - 1)
            val = substr($0, eq + 1)
            gsub(/^["'\'']|["'\'']$/, "", val)
            split(lhs, k, ".")
            sec = k[2]
            if (sec ~ /^@/ || sec == tgt || sec == "wgopilot" || sec == "wgserver" || sec == "loopback" || sec == "lan") next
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
    '
}
if [ -n "$_CFG_WAN_IF" ] && [ "$_CFG_WAN_IF" != "auto" ]; then
    _cfg_wan_clean="${_CFG_WAN_IF%%@*}"
    if uci -q get "network.${_cfg_wan_clean}" >/dev/null 2>&1; then
        WAN_IFACE="$_cfg_wan_clean"
    else
        _CFG_WAN_DEV="$_cfg_wan_clean"
        WAN_IFACE=$(_resolve_hotplug_uci_for_netdev "$_cfg_wan_clean" 2>/dev/null || echo "")
        [ -z "$WAN_IFACE" ] && WAN_IFACE="$_cfg_wan_clean"
    fi
else
    WAN_IFACE=""
    if command -v detect_wan_iface_name >/dev/null 2>&1; then
        WAN_IFACE=$(detect_wan_iface_name 2>/dev/null || echo "")
    fi
    [ -z "$WAN_IFACE" ] && WAN_IFACE="wan"
fi

# Fast-exit before sourcing 288KB common.sh on irrelevant actions or local/LAN/loopback interfaces
[ -n "$INTERFACE" ] || exit 0
case "$ACTION" in
    ifup|ifdown|ifupdate|update) ;;
    *) exit 0 ;;
esac
case "$INTERFACE" in
    lo|loopback|lan|br-lan|guest*) exit 0 ;;
esac

export WGOPILOT_NO_TUI=1

is_wan_uplink_iface() {
    local ifn="$1"
    [ -z "$ifn" ] && return 1
    case "$ifn" in
        wan*|wwan*|usb*|tether*|modem*) return 0 ;;
    esac
    if [ -n "$WAN_IFACE" ] && [ "$WAN_IFACE" != "auto" ] && { [ "$ifn" = "$WAN_IFACE" ] || [ "$ifn" = "${WAN_IFACE}6" ]; }; then
        return 0
    fi
    if [ -n "$_CFG_WAN_DEV" ]; then
        local _hp_dev="${DEVICE%%@*}"
        [ -n "$_hp_dev" ] && [ "$_hp_dev" = "$_CFG_WAN_DEV" ] && return 0
        local _uci_d _uci_tok
        for _uci_d in $(uci -q get "network.${ifn}.device" 2>/dev/null) $(uci -q get "network.${ifn}.ifname" 2>/dev/null); do
            _uci_tok="${_uci_d%%@*}"
            [ "$_uci_tok" = "$_CFG_WAN_DEV" ] && return 0
        done
    fi
    return 1
}

# If interface is not obviously managed or WAN*, consult detect_wan_iface_name only as a fallback
if [ "$INTERFACE" != "$TARGET_IFACE" ] && [ "$INTERFACE" != "tun_ovpn" ] && [ "$INTERFACE" != "wgserver" ] && ! is_wan_uplink_iface "$INTERFACE"; then
    if [ -f "${INSTALL_DIR}/helpers/common.sh" ]; then
        . "${INSTALL_DIR}/helpers/common.sh" 2>/dev/null
        _det_wan=$(detect_wan_iface_name 2>/dev/null || echo "")
        [ -n "$_det_wan" ] && WAN_IFACE="$_det_wan"
    fi
    if ! is_wan_uplink_iface "$INTERFACE"; then
        exit 0
    fi
fi

LOG_TAG="hotplug-wgopilot"
POLY_FILE="${PATH_POLY_NAMES:-${DIR_VAULT:-/etc/wgopilot/vault}/.poly_names}"
if [ -f "$POLY_FILE" ]; then
    . "$POLY_FILE" 2>/dev/null
    [ -n "$POLY_HOTPLUG" ] && LOG_TAG="hotplug-${POLY_HOTPLUG}"
fi

if [ "$INTERFACE" = "wgserver" ]; then
    if [ "$ACTION" = "ifup" ] && [ -f "${INSTALL_DIR}/helpers/server_manager.sh" ]; then
        ( sleep 1; sh "${INSTALL_DIR}/helpers/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true ) &
    fi
    exit 0
fi

_hp_up_sec() {
    local _u=""
    if [ -r /proc/uptime ]; then
        read -r _u _ < /proc/uptime 2>/dev/null || true
        _u="${_u%%.*}"
        case "$_u" in ''|*[!0-9]*) _u="" ;; esac
    fi
    printf '%s' "$_u"
}

_hp_lock_age() {
    local _dir="$1" _alt="${2:-$1}" _cu="" _ru="" _nw="" _mt=""
    if [ -f "${_dir}/up" ]; then
        _cu=$(_hp_up_sec)
        read -r _ru < "${_dir}/up" 2>/dev/null || true
        _ru=$(printf '%s' "$_ru" | tr -dc '0-9')
        if [ -n "$_cu" ] && [ -n "$_ru" ] && [ "$_cu" -ge "$_ru" ] 2>/dev/null; then
            printf '%s' "$((_cu - _ru))"
            return 0
        fi
    fi
    if [ -e "$_alt" ]; then
        _nw=$(date +%s 2>/dev/null | tr -dc '0-9')
        _mt=$(date -r "$_alt" +%s 2>/dev/null | tr -dc '0-9')
        [ -z "$_mt" ] && command -v stat >/dev/null 2>&1 && _mt=$(stat -c %Y "$_alt" 2>/dev/null | tr -dc '0-9')
        if [ -n "$_nw" ] && [ -n "$_mt" ] && [ "$_nw" -ge "$_mt" ] 2>/dev/null; then
            printf '%s' "$((_nw - _mt))"
            return 0
        fi
    fi
    return 1
}

# 0-fork real PID of the current (sub)shell; avoids $$ returning parent PID in async `( ... ) &` subshells.
# Sets _HP_SELF_PID directly (never invoke inside `$(...)`, which forks an ephemeral PID).
_hp_self_pid() {
    local _sp=""
    [ -r /proc/self/stat ] && read -r _sp _ < /proc/self/stat 2>/dev/null || true
    case "$_sp" in ''|*[!0-9]*) _sp="$$" ;; esac
    _HP_SELF_PID="$_sp"
}

_hp_acquire_dir_lock() {
    local _ldir="$1" _stale_sec="${2:-10}" _old_u _lpid _age _up
    _hp_self_pid
    _old_u=$(umask)
    umask 077
    if ! mkdir "$_ldir" 2>/dev/null; then
        umask "$_old_u"
        _lpid=""
        [ -f "${_ldir}/pid" ] && read -r _lpid < "${_ldir}/pid" 2>/dev/null
        _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
        if [ -n "$_lpid" ] && [ "$_lpid" != "$_HP_SELF_PID" ] && ! kill -0 "$_lpid" 2>/dev/null; then
            rm -rf "$_ldir" 2>/dev/null
        elif [ -z "$_lpid" ]; then
            _age=$(_hp_lock_age "$_ldir")
            [ -n "$_age" ] && [ "$_age" -ge "$_stale_sec" ] 2>/dev/null && rm -rf "$_ldir" 2>/dev/null
        else
            return 1
        fi
        umask 077
        mkdir "$_ldir" 2>/dev/null || { umask "$_old_u"; return 1; }
    fi
    chmod 700 "$_ldir" 2>/dev/null || true
    printf '%s\n' "$_HP_SELF_PID" > "${_ldir}/pid" 2>/dev/null
    _up=$(_hp_up_sec)
    [ -n "$_up" ] && printf '%s\n' "$_up" > "${_ldir}/up" 2>/dev/null
    umask "$_old_u"
    return 0
}

# WAN ifup / DHCP ifupdate recovery handler: refresh Table 100, sync clock, clean stale routes & re-pin endpoint
if is_wan_uplink_iface "$INTERFACE"; then
    if [ "$ACTION" = "ifup" ] || [ "$ACTION" = "ifupdate" ] || [ "$ACTION" = "update" ]; then
        (
            WAN_HP_LOCK="/tmp/wgopilot_hotplug_wan.lock.d"
            _whp_rounds=0
            while [ "$_whp_rounds" -lt 5 ]; do
                _whp_rounds=$((_whp_rounds + 1))
                if ! _hp_acquire_dir_lock "$WAN_HP_LOCK" 15; then
                    : > "${WAN_HP_LOCK}.pending" 2>/dev/null
                    exit 0
                fi
                trap 'rm -rf "$WAN_HP_LOCK" 2>/dev/null' EXIT
                trap 'rm -rf "$WAN_HP_LOCK" 2>/dev/null; trap - EXIT; exit 130' INT
                trap 'rm -rf "$WAN_HP_LOCK" 2>/dev/null; trap - EXIT; exit 143' TERM
                trap 'rm -rf "$WAN_HP_LOCK" 2>/dev/null; trap - EXIT; exit 129' HUP
                _whp_iter=0
                while [ "$_whp_iter" -lt 3 ]; do
                    rm -f "${WAN_HP_LOCK}.pending" 2>/dev/null
                    _whp_iter=$((_whp_iter + 1))
                    sleep 2
                    if [ -f "${INSTALL_DIR}/helpers/common.sh" ]; then
                        . "${INSTALL_DIR}/helpers/common.sh" 2>/dev/null
                    fi
                    command -v ensure_clock_synced_for_handshake >/dev/null 2>&1 && ensure_clock_synced_for_handshake >/dev/null 2>&1 || true
                    gw=$(detect_wan_gw --refresh 2>/dev/null)
                    dev=$(detect_wan_dev --refresh 2>/dev/null)
                    ensure_pbr_table_100 "$gw" "$dev" 2>/dev/null || true
                    clean_stale_routes "$TARGET_IFACE" "$gw" "$dev" 2>/dev/null || true
                    if [ "$ACTION" = "ifup" ] && [ -n "$dev" ] && [ -s /tmp/wgopilot_ks_guard.sig ]; then
                        _ks_sig_wan=""
                        IFS='|' read -r _ _ _ks_sig_wan _ < /tmp/wgopilot_ks_guard.sig 2>/dev/null || true
                        _ks_en=$(get_config_value "KILL_SWITCH" "1" 2>/dev/null)
                        _fw_hook_act=0
                        [ -n "$(uci -q get firewall.wgopilot_fw_hook.path 2>/dev/null)" ] && _fw_hook_act=1
                        if [ "$dev" != "$_ks_sig_wan" ] && { [ "$_ks_en" = "1" ] || [ "$_fw_hook_act" -eq 1 ]; }; then
                            if [ -f "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ]; then
                                logger -t "$LOG_TAG" "WAN device changed (${_ks_sig_wan:-none} -> ${dev}) on $INTERFACE ifup; triggering fw_reload_hook.sh."
                                sh "${INSTALL_DIR}/helpers/fw_reload_hook.sh" >/dev/null 2>&1 || true
                            fi
                        fi
                    fi
                ep_host=""
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
                    if type get_active_session_var >/dev/null 2>&1; then
                        _ovpn_act_ip=$(get_active_session_var "ACTIVE_OVPN_IP" "")
                        [ -n "$_ovpn_act_ip" ] && pin_endpoint_route "$_ovpn_act_ip" "$gw" "$dev" 2>/dev/null || true
                        ep_host=$(get_active_session_var "ACTIVE_IP" "")
                    fi
                    if [ -f /tmp/wgopilot_ovpn_run.ovpn ]; then
                        for _ov_rh in $(awk '/^[ \t]*remote[ \t]+/ {print $2}' /tmp/wgopilot_ovpn_run.ovpn 2>/dev/null); do
                            [ -n "$_ov_rh" ] && pin_endpoint_route "$_ov_rh" "$gw" "$dev" 2>/dev/null || true
                        done
                    fi
                fi
                [ -z "$ep_host" ] && ep_host=$(get_uci_wg_peer_opt "$TARGET_IFACE" "endpoint_host" 2>/dev/null)
                [ -z "$ep_host" ] && type get_active_session_var >/dev/null 2>&1 && ep_host=$(get_active_session_var "ACTIVE_IP" "")
                case "$ep_host" in *:*:*) ;; *:*) ep_host="${ep_host%%:*}" ;; esac
                [ -n "$ep_host" ] && pin_endpoint_route "$ep_host" "$gw" "$dev" 2>/dev/null || true
                _ovpn_srv_en=$(grep '^SERVER_OVPN_ENABLED=' "$CONF_FILE" 2>/dev/null | cut -d'=' -f2- | tr -d '\r"'"' ")
                if [ -f "${INSTALL_DIR}/helpers/server_manager.sh" ] && { uci -q get network.wgserver >/dev/null 2>&1 || [ "$_ovpn_srv_en" = "1" ] || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; }; then
                    sh "${INSTALL_DIR}/helpers/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
                fi
                if [ "$ACTION" = "ifup" ] && [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.cal_crc.bin" ] && [ -f "$CONF_FILE" ]; then
                    _cal_en=$(grep '^COVER_AUDIT_LOG=' "$CONF_FILE" 2>/dev/null | cut -d'=' -f2 | tr -d '"'\'' ')
                    if [ "$_cal_en" = "1" ] && [ -f "${INSTALL_DIR}/helpers/censorship_shield.sh" ]; then
                        sh "${INSTALL_DIR}/helpers/censorship_shield.sh" --cover-audit-send notify >/dev/null 2>&1 &
                    fi
                fi
                logger -t "$LOG_TAG" "WAN interface $INTERFACE ($ACTION) refreshed Table 100 and pinned routes (gw=$gw dev=$dev ep=$ep_host)."
                [ -f "${WAN_HP_LOCK}.pending" ] || break
                done
                rm -rf "$WAN_HP_LOCK" 2>/dev/null
                trap - EXIT INT TERM HUP
                if [ -f "${WAN_HP_LOCK}.pending" ] && [ "$_whp_rounds" -lt 5 ]; then
                    rm -f "${WAN_HP_LOCK}.pending" 2>/dev/null
                    continue
                fi
                break
            done
        ) &
    fi
    exit 0
fi

if [ "$ACTION" = "ifdown" ]; then
    ip route del default dev "$INTERFACE" 2>/dev/null || true
    ip route del 0.0.0.0/1 dev "$INTERFACE" 2>/dev/null || true
    ip route del 128.0.0.0/1 dev "$INTERFACE" 2>/dev/null || true
    exit 0
fi

[ "$ACTION" = "ifup" ] || exit 0

# Non-blocking async execution: do not stall other OpenWrt hotplug scripts
(
    HOTPLUG_LOCK="/tmp/wgopilot_hotplug.lock.d"
    _hp_rounds=0
    while [ "$_hp_rounds" -lt 5 ]; do
    _hp_rounds=$((_hp_rounds + 1))
    if ! _hp_acquire_dir_lock "$HOTPLUG_LOCK" 10; then
        : > "${HOTPLUG_LOCK}.pending" 2>/dev/null
        exit 0
    fi
    trap 'rm -rf "$HOTPLUG_LOCK" 2>/dev/null' EXIT
    trap 'rm -rf "$HOTPLUG_LOCK" 2>/dev/null; trap - EXIT; exit 130' INT
    trap 'rm -rf "$HOTPLUG_LOCK" 2>/dev/null; trap - EXIT; exit 143' TERM
    trap 'rm -rf "$HOTPLUG_LOCK" 2>/dev/null; trap - EXIT; exit 129' HUP
    _hp_iter=0
    while [ "$_hp_iter" -lt 3 ]; do
    rm -f "${HOTPLUG_LOCK}.pending" 2>/dev/null
    _hp_iter=$((_hp_iter + 1))

    sleep 1

    # Check if apply_endpoint_config / autopilot (or fresh rpcd prelock) is actively managing this transition
    LOCK_ACTIVE=0
    if [ -d /tmp/wgopilot.lock.d ] || [ -f /tmp/wgopilot.lock ]; then
        LPID=$(cat /tmp/wgopilot.lock.d/pid /tmp/wgopilot.lock 2>/dev/null | head -n1 | tr -dc '0-9')
        if [ -n "$LPID" ] && [ -d "/proc/$LPID" ]; then
            LOCK_ACTIVE=1
        elif [ -f /tmp/wgopilot.lock.d/rpcd_prelock ]; then
            _pre_age=$(_hp_lock_age /tmp/wgopilot.lock.d /tmp/wgopilot.lock.d/rpcd_prelock)
            if [ -n "$_pre_age" ] && [ "$_pre_age" -lt 15 ] 2>/dev/null; then
                LOCK_ACTIVE=1
            fi
        fi
    fi

    # Only touch default routes if netifd brought interface up outside apply_endpoint_config
    # and netifd has not already installed a default route for TARGET_IFACE
    if [ "$LOCK_ACTIVE" -eq 0 ]; then
        _hp_route_aips=$(grep '^ROUTE_ALLOWED_IPS=' "$CONF_FILE" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r"'"' ")
        [ -z "$_hp_route_aips" ] && _hp_route_aips=$(uci -q get "network.${INTERFACE}.route_allowed_ips" 2>/dev/null)
        _hp_aips_ovr=$(grep '^ALLOWED_IPS_OVERRIDE=' "$CONF_FILE" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r"'"'")
        _hp_want_def=1
        if [ "$_hp_route_aips" = "0" ]; then
            _hp_want_def=0
        elif [ -n "$_hp_aips_ovr" ]; then
            case ",$(printf '%s' "$_hp_aips_ovr" | tr -d ' ')," in
                *",0.0.0.0/0,"*) _hp_want_def=1 ;;
                *",0.0.0.0/1,"*",128.0.0.0/1,"*|*",128.0.0.0/1,"*",0.0.0.0/1,"*) _hp_want_def=1 ;;
                *) _hp_want_def=0 ;;
            esac
        fi
        if [ "$_hp_want_def" -eq 1 ] && \
           ! ip route show 0.0.0.0/1 dev "$INTERFACE" 2>/dev/null | grep -q '0\.0\.0\.0/1' && \
           ! ip route show default dev "$INTERFACE" 2>/dev/null | grep -q 'default'; then
            _hp_met=$(uci -q get "network.${INTERFACE}.metric" 2>/dev/null | tr -dc '0-9')
            _hp_met=${_hp_met:-5}
            ip route replace 0.0.0.0/1 dev "$INTERFACE" metric "$_hp_met" 2>/dev/null || true
            ip route replace 128.0.0.0/1 dev "$INTERFACE" metric "$_hp_met" 2>/dev/null || true
        fi

        # Enforce 3-Mode IPv6 Policy on external/boot ifup
        IPV6_M=$(grep '^IPV6_MODE=' "$CONF_FILE" 2>/dev/null | cut -d'=' -f2- | tr -d '\r"'"'")
        _hp_v6_tr=0
        if command -v _has_ipv6_transition_wan >/dev/null 2>&1; then
            _has_ipv6_transition_wan && _hp_v6_tr=1
        else
            uci -q show network 2>/dev/null | awk '
                /^network\.[^.=]+\.proto=/ {
                    sec = $0; sub(/^network\./, "", sec); sub(/\.proto=.*/, "", sec)
                    val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
                    protos[sec] = val
                }
                /^network\.[^.=]+\.disabled=/ {
                    sec = $0; sub(/^network\./, "", sec); sub(/\.disabled=.*/, "", sec)
                    val = $0; sub(/^[^=]+=/, "", val); gsub(/[\x27"]/, "", val)
                    dis[sec] = val
                }
                END {
                    found = 0
                    for (s in protos) {
                        if ((protos[s] == "dslite" || protos[s] == "map" || protos[s] == "464xlat" || protos[s] == "lw4o6") && dis[s] != "1") {
                            found = 1; break
                        }
                    }
                    exit !found
                }
            ' && _hp_v6_tr=1
        fi
        if [ "$IPV6_M" = "tunnel" ] && { [ "$(uci -q get network.${INTERFACE}.ipv6)" = "1" ] || [ "$INTERFACE" = "tun_ovpn" ]; }; then
            if ip -6 route show default 2>/dev/null | grep -qE 'unreachable[[:space:]]+default([[:space:]]|$).*metric[[:space:]]+1([[:space:]]|$)'; then
                ip -6 route del unreachable default metric 1 2>/dev/null || true
            fi
            if ip -6 route show default 2>/dev/null | grep -qE 'unreachable[[:space:]]+default([[:space:]]|$).*metric[[:space:]]+1024([[:space:]]|$)'; then
                ip -6 route del unreachable default metric 1024 2>/dev/null || true
            fi
            if [ "$(uci -q get network.${INTERFACE}.ipv6)" = "1" ]; then
                ip -6 route replace default dev "$INTERFACE" metric 5 2>/dev/null || true
            fi
        elif [ "$IPV6_M" != "native" ] && [ "$IPV6_M" != "tunnel" ] && [ "$_hp_v6_tr" -eq 0 ]; then
            if ip -6 route show default 2>/dev/null | grep -qE 'unreachable[[:space:]]+default([[:space:]]|$).*metric[[:space:]]+1024([[:space:]]|$)'; then
                ip -6 route del unreachable default metric 1024 2>/dev/null || true
            fi
            ip -6 route replace unreachable default metric 1 2>/dev/null || true
        fi
    fi

    # Always re-ensure PBR table 100, wan_bypass_v4, and resolv.conf.wgopilot after OpenWrt 20-firewall / boot hotplug reload
    if [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] && [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
        if [ -f "${INSTALL_DIR}/helpers/common.sh" ]; then
            ( . "${INSTALL_DIR}/helpers/common.sh" 2>/dev/null && sync_wgopilot_resolv_file "$INTERFACE" >/dev/null 2>&1 && /etc/init.d/dnsmasq reload >/dev/null 2>&1 ) &
        fi
    fi
    if [ -x "${INSTALL_DIR}/helpers/fw_reload_hook.sh" ]; then
        ( sleep 1; "${INSTALL_DIR}/helpers/fw_reload_hook.sh" >/dev/null 2>&1 ) &
    elif [ -f "${DOMAIN_HELPER:-${INSTALL_DIR}/helpers/domain_bypass.sh}" ] && [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ]; then
        ( sleep 2; WGOPILOT_SOURCE_ONLY=1 . "${DOMAIN_HELPER:-${INSTALL_DIR}/helpers/domain_bypass.sh}" 2>/dev/null && setup_domain_routing >/dev/null 2>&1 && restore_bypass_v4_cache >/dev/null 2>&1 && prepopulate_bypass_domains ) &
    fi
    logger -t "$LOG_TAG" "VPN interface $INTERFACE ifup processed (lock_active=$LOCK_ACTIVE)."
    [ -f "${HOTPLUG_LOCK}.pending" ] || break
    done
    rm -rf "$HOTPLUG_LOCK" 2>/dev/null
    trap - EXIT INT TERM HUP
    if [ -f "${HOTPLUG_LOCK}.pending" ] && [ "$_hp_rounds" -lt 5 ]; then
        rm -f "${HOTPLUG_LOCK}.pending" 2>/dev/null
        continue
    fi
    break
    done
) &
