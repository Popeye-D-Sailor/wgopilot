#!/bin/sh
# ==============================================================================
# Helper: OpenWrt fw4 / fw3 Firewall Reload Hook
# Executed automatically whenever `/etc/init.d/firewall reload|restart` runs
# (including LuCI Save & Apply), preserving wan_bypass_v4, wan_bypass_cidrs,
# and syncing Table 100 PBR rules with zero mid-stream connection drops.
# ==============================================================================

_SELF_HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
HELPERS_DIR="$_SELF_HELPERS_DIR"
[ -d "$HELPERS_DIR" ] || exit 0

# Bounded atomic mutex with monotonic-uptime stale recovery to prevent concurrent firewall reload stampedes
_fwh_reexec="${_WGOPILOT_FWH_REEXEC:-0}"
case "$_fwh_reexec" in ''|*[!0-9]*) _fwh_reexec=0 ;; esac
unset _WGOPILOT_FWH_REEXEC
FWHOOK_LOCK="/tmp/wgopilot_fwhook.lock.d"
_fwh_up_sec() {
    local _u=""
    if [ -r /proc/uptime ]; then
        read -r _u _ < /proc/uptime 2>/dev/null || true
        _u="${_u%%.*}"
        case "$_u" in ''|*[!0-9]*) _u="" ;; esac
    fi
    printf '%s' "$_u"
}
_fwh_lock_age() {
    local _cu="" _ru="" _nw="" _mt=""
    if [ -f "${FWHOOK_LOCK}/up" ]; then
        _cu=$(_fwh_up_sec)
        read -r _ru < "${FWHOOK_LOCK}/up" 2>/dev/null || true
        _ru=$(printf '%s' "$_ru" | tr -dc '0-9')
        if [ -n "$_cu" ] && [ -n "$_ru" ] && [ "$_cu" -ge "$_ru" ] 2>/dev/null; then
            printf '%s' "$((_cu - _ru))"
            return 0
        fi
    fi
    if [ -d "$FWHOOK_LOCK" ]; then
        _nw=$(date +%s 2>/dev/null | tr -dc '0-9')
        _mt=$(date -r "$FWHOOK_LOCK" +%s 2>/dev/null | tr -dc '0-9')
        [ -z "$_mt" ] && command -v stat >/dev/null 2>&1 && _mt=$(stat -c %Y "$FWHOOK_LOCK" 2>/dev/null | tr -dc '0-9')
        if [ -n "$_nw" ] && [ -n "$_mt" ] && [ "$_nw" -ge "$_mt" ] 2>/dev/null; then
            printf '%s' "$((_nw - _mt))"
            return 0
        fi
    fi
    return 1
}
_fwh_wait=0
_fwh_old_u=$(umask)
umask 077
while ! mkdir "$FWHOOK_LOCK" 2>/dev/null; do
    if [ -f "${FWHOOK_LOCK}/pid" ]; then
        read -r _old_fwpid < "${FWHOOK_LOCK}/pid" 2>/dev/null
        _old_fwpid=$(printf '%s' "$_old_fwpid" | tr -dc '0-9')
        if [ -n "$_old_fwpid" ] && ! kill -0 "$_old_fwpid" 2>/dev/null; then
            rm -rf "$FWHOOK_LOCK" 2>/dev/null
            continue
        elif [ -z "$_old_fwpid" ]; then
            _fwh_age=$(_fwh_lock_age)
            if [ -n "$_fwh_age" ] && [ "$_fwh_age" -ge 10 ] 2>/dev/null; then
                rm -rf "$FWHOOK_LOCK" 2>/dev/null
                continue
            fi
        fi
    else
        _fwh_age=$(_fwh_lock_age)
        if [ -n "$_fwh_age" ] && [ "$_fwh_age" -ge 10 ] 2>/dev/null; then
            rm -rf "$FWHOOK_LOCK" 2>/dev/null
            continue
        fi
    fi
    _fwh_wait=$((_fwh_wait + 1))
    [ "$_fwh_wait" -ge 6 ] && { : > "${FWHOOK_LOCK}.pending" 2>/dev/null; umask "$_fwh_old_u"; exit 0; }
    sleep 1
done
chmod 700 "$FWHOOK_LOCK" 2>/dev/null || true
printf '%s\n' "$$" > "${FWHOOK_LOCK}/pid" 2>/dev/null
_fwh_now_up=$(_fwh_up_sec)
[ -n "$_fwh_now_up" ] && printf '%s\n' "$_fwh_now_up" > "${FWHOOK_LOCK}/up" 2>/dev/null
umask "$_fwh_old_u"
trap 'rm -rf "$FWHOOK_LOCK" 2>/dev/null' EXIT
trap 'rm -rf "$FWHOOK_LOCK" 2>/dev/null; trap - EXIT; exit 130' INT
trap 'rm -rf "$FWHOOK_LOCK" 2>/dev/null; trap - EXIT; exit 143' TERM
trap 'rm -rf "$FWHOOK_LOCK" 2>/dev/null; trap - EXIT; exit 129' HUP

export WGOPILOT_IN_FWHOOK=1
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

_fwh_iter=0
while [ "$_fwh_iter" -lt 3 ]; do
rm -f "${FWHOOK_LOCK}.pending" 2>/dev/null
_fwh_iter=$((_fwh_iter + 1))

if [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
    WGOPILOT_SOURCE_ONLY=1 . "${HELPERS_DIR}/domain_bypass.sh" 2>/dev/null
    HELPERS_DIR="$_SELF_HELPERS_DIR"
    if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || [ -s "/tmp/wgopilot_bypass_v4.cache" ] || [ -s "/tmp/dnsmasq.d/wgopilot_domestic.conf" ]; then
        setup_domain_routing >/dev/null 2>&1
        restore_bypass_v4_cache >/dev/null 2>&1
        # restore_bypass_v4_cache already triggers double-forked prepopulate_bypass_domains when cache is empty.
        # Only refresh in background when domains exist and cache file is missing (avoid duplicate fw4 reload storms).
        if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && [ ! -s "/tmp/wgopilot_bypass_v4.cache" ]; then
            prepopulate_bypass_domains </dev/null >/dev/null 2>&1
        fi
    fi
fi
HELPERS_DIR="$_SELF_HELPERS_DIR"

if [ -f "${HELPERS_DIR}/split_tunnel.sh" ]; then
    sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1
fi

_fwh_is_rfc1918_cidr() {
    local _c="$1" _s="${1%%/*}" _m="32"
    case "$_c" in
        */*) _m="${_c#*/}" ;;
    esac
    case "$_m" in ''|*[!0-9]*) return 1 ;; esac
    case "$_s" in
        *.*.*.*) ;;
        *) return 1 ;;
    esac
    case "$_s" in
        10.*) [ "$_m" -ge 8 ] && [ "$_m" -le 32 ] && return 0 ;;
        172.1[6-9].*|172.2[0-9].*|172.3[0-1].*) [ "$_m" -ge 12 ] && [ "$_m" -le 32 ] && return 0 ;;
        192.168.*) [ "$_m" -ge 16 ] && [ "$_m" -le 32 ] && return 0 ;;
    esac
    return 1
}

_ovpn_srv_up=0
if [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
    _ovpn_srv_up=1
fi
# Insert RFC1918 upstream management allow rule BEFORE apply_ks_conntrack_guard / --apply-device-policies
# so blocked/vpn_only device drops always stay at the top of inet fw4 forward.
if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
    for _fh in $(nft -a list chain inet fw4 forward 2>/dev/null | awk '/wgopilot_upstream_lan_mgmt/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}'); do
        [ -n "$_fh" ] && nft delete rule inet fw4 forward handle "$_fh" 2>/dev/null
    done
    if ip link show wgserver >/dev/null 2>&1 || [ "$_ovpn_srv_up" -eq 1 ]; then
        _wan_dev=$(detect_wan_dev 2>/dev/null)
        _wan_sub=""
        [ -n "$_wan_dev" ] && _wan_sub=$(ip -4 route show dev "$_wan_dev" scope link 2>/dev/null | awk '/\// {print $1; exit}')
        if [ -n "$_wan_dev" ] && [ -n "$_wan_sub" ] && _fwh_is_rfc1918_cidr "$_wan_sub"; then
            _lan_dev=$(detect_lan_dev 2>/dev/null)
            _lan_sub=""
            [ -n "$_lan_dev" ] && _lan_sub=$(ip -4 route show dev "$_lan_dev" proto kernel scope link 2>/dev/null | awk '{print $1}' | head -n1)
            [ -z "$_lan_sub" ] && _lan_sub=$(get_lan_cidr 2>/dev/null)
            _wan_overlaps_lan=0
            if [ -n "$_lan_sub" ]; then
                if [ "$_wan_sub" = "$_lan_sub" ] || { command -v cidrs_overlap >/dev/null 2>&1 && cidrs_overlap "$_wan_sub" "$_lan_sub"; }; then
                    _wan_overlaps_lan=1
                fi
            fi
            if [ "$_wan_overlaps_lan" -eq 0 ]; then
                if [ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" = "1" ] && [ -n "$_lan_dev" ]; then
                    nft insert rule inet fw4 forward iifname "$_lan_dev" ip daddr "$_wan_sub" oifname "$_wan_dev" counter accept comment "\"wgopilot_upstream_lan_mgmt\"" 2>/dev/null
                else
                    nft insert rule inet fw4 forward ip daddr "$_wan_sub" oifname "$_wan_dev" counter accept comment "\"wgopilot_upstream_lan_mgmt\"" 2>/dev/null
                fi
            fi
        fi
    fi
fi

apply_dnsmasq_wan_leak_shield "" --force >/dev/null 2>&1
apply_ks_conntrack_guard --force >/dev/null 2>&1
command -v apply_ttl_spoof_rule >/dev/null 2>&1 && apply_ttl_spoof_rule >/dev/null 2>&1
command -v apply_doh_canary_rules >/dev/null 2>&1 && apply_doh_canary_rules >/dev/null 2>&1

# Ensure Inbound WireGuard/OpenVPN Server (wgserver / tun_ovpnsrv) and Remote Management Guard rules sit at the top of input_wan
# above any user catch-all WAN DROP rule (e.g. Drop-All-Other-WAN-Traffic)
if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1 && { ip link show wgserver >/dev/null 2>&1 || [ "$_ovpn_srv_up" -eq 1 ]; }; then
    _wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    _in_wan="input_${_wan_z:-wan}"
    _s_port=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
    [ -z "$_s_port" ] && _s_port=51821
    for _h in $(nft -a list chain inet fw4 "$_in_wan" 2>/dev/null | awk '/wgopilot_wgserver_wan_accept/ {for(i=1;i<=NF;i++) if($i=="handle") print $(i+1)}'); do
        [ -n "$_h" ] && nft delete rule inet fw4 "$_in_wan" handle "$_h" 2>/dev/null
    done
    nft insert rule inet fw4 "$_in_wan" ct status dnat counter accept comment "\"wgopilot_wgserver_wan_accept\"" 2>/dev/null
    if ip link show wgserver >/dev/null 2>&1; then
        nft insert rule inet fw4 "$_in_wan" udp dport "$_s_port" counter accept comment "\"wgopilot_wgserver_wan_accept\"" 2>/dev/null
    fi
    if [ -d /sys/class/net/tun_ovpnsrv ]; then
        _ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
        [ -z "$_ovpn_udp_p" ] && _ovpn_udp_p=1194
        nft insert rule inet fw4 "$_in_wan" udp dport "$_ovpn_udp_p" counter accept comment "\"wgopilot_wgserver_wan_accept\"" 2>/dev/null
    fi
    if [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
        _ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_PORT" "" | tr -dc '0-9')
        [ -z "$_ovpn_tcp_p" ] && _ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
        [ -z "$_ovpn_tcp_p" ] && _ovpn_tcp_p=443
        nft insert rule inet fw4 "$_in_wan" tcp dport "$_ovpn_tcp_p" counter accept comment "\"wgopilot_wgserver_wan_accept\"" 2>/dev/null
    fi
fi
if [ "$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] && [ ! -s /tmp/resolv.conf.d/resolv.conf.wgopilot ]; then
    sync_wgopilot_resolv_file >/dev/null 2>&1
    /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
fi

_fwh_seq=$(cat /tmp/wgopilot_fwhook.seq 2>/dev/null | tr -dc '0-9')
printf '%d\n' "$((${_fwh_seq:-0} + 1))" > /tmp/wgopilot_fwhook.seq 2>/dev/null || true
[ -f "${FWHOOK_LOCK}.pending" ] || break
done
_fwh_need_reexec=0
rm -rf "$FWHOOK_LOCK" 2>/dev/null
trap - EXIT INT TERM HUP
if [ -f "${FWHOOK_LOCK}.pending" ] && [ "$_fwh_reexec" -lt 5 ]; then
    rm -f "${FWHOOK_LOCK}.pending" 2>/dev/null
    _fwh_need_reexec=1
fi
if [ "$_fwh_need_reexec" -eq 1 ]; then
    _WGOPILOT_FWH_REEXEC=$((_fwh_reexec + 1)) exec sh "${_SELF_HELPERS_DIR}/fw_reload_hook.sh" "$@"
fi
exit 0

