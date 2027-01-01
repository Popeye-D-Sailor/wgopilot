#!/bin/sh
# ==============================================================================
# WGOPilot™ Resilient Transport & Privacy Shield Engine (censorship_shield.sh)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Universal POSIX /bin/sh & BusyBox ash compliant.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ ! -f "${HELPERS_DIR}/common.sh" ] && [ -d "/usr/share/wgopilot/helpers" ] && HELPERS_DIR="/usr/share/wgopilot/helpers"
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
type get_hardware_key >/dev/null 2>&1 || { [ -f "${HELPERS_DIR}/vault.sh" ] && . "${HELPERS_DIR}/vault.sh"; }

_curl_cfg_esc() {
    printf '%s' "$1" | tr -d '\r\n' | sed 's/\\/\\\\/g; s/"/\\"/g'
}

_cs_up_sec() {
    local _u=""
    if [ -r /proc/uptime ]; then
        read -r _u _ < /proc/uptime 2>/dev/null || true
        _u="${_u%%.*}"
        case "$_u" in ''|*[!0-9]*) _u="" ;; esac
    fi
    printf '%s' "$_u"
}

_cs_deadman_remaining() {
    local _exp_f="/tmp/wgopilot_deadman_boot.expires" _exp_s="" _up_now="" _now_s=""
    [ -f "$_exp_f" ] || { printf '0'; return 1; }
    _exp_s=$(cat "$_exp_f" 2>/dev/null | tr -dc '0-9')
    [ -n "$_exp_s" ] || { printf '0'; return 1; }
    if [ "$_exp_s" -lt 1000000000 ] 2>/dev/null; then
        _up_now=$(_cs_up_sec)
        if [ -n "$_up_now" ] && [ "$_exp_s" -gt "$_up_now" ] 2>/dev/null; then
            printf '%d' "$((_exp_s - _up_now))"
            return 0
        fi
    else
        _now_s=$(date +%s 2>/dev/null || echo 0)
        if [ "$_exp_s" -gt "$_now_s" ] 2>/dev/null; then
            printf '%d' "$((_exp_s - _now_s))"
            return 0
        fi
    fi
    printf '0'
    return 1
}

emit_json_status() {
    load_config
    local st_mode disc_mode doh_mode awg_inst clk_sync curr_yr utc_now
    st_mode=$(get_config_value "STEALTH_MODE" "0")
    disc_mode=$(get_config_value "DISCREET_MODE" "0")
    doh_mode=$(get_config_value "DOH_BOOTSTRAP" "0")
    awg_inst=false
    is_amneziawg_installed && awg_inst=true

    clk_sync=false
    curr_yr=$(date -u +%Y 2>/dev/null || echo 0)
    if [ "$curr_yr" -ge 2026 ] 2>/dev/null && { [ -f /tmp/wgopilot_clock_synced ] || [ -f /tmp/wgopilot_clock_sync.ts ] || pidof sysntpd ntpd chronyd >/dev/null 2>&1; }; then
        clk_sync=true
    fi
    utc_now=$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date)

    # RAM DNS Shield metrics
    local d_mode d_url d_active d_count d_ram_kb d_label shield_file sz_bytes
    d_mode=$(get_config_value "DNS_SHIELD_MODE" "off")
    d_url=$(get_config_value "DNS_SHIELD_URL" "")
    d_active=false
    d_count=0
    d_ram_kb=0
    d_label="Disabled"

    case "$d_mode" in
        malware)     d_label="Malware & Phishing Only (Compact Threat List)" ;;
        ads_malware) d_label="Ads, Trackers & Malware (Balanced Filter)" ;;
        family)      d_label="Family & Adult-Content Shield + SafeSearch" ;;
        custom)      d_label="Custom Threat Feed" ;;
        *)           d_label="Disabled" ;;
    esac

    shield_file="${PATH_DNS_SHIELD_CONF:-/tmp/dnsmasq.d/wgopilot_shield.conf}"
    if [ -s "$shield_file" ]; then
        d_active=true
        d_count=$(wc -l < "$shield_file" 2>/dev/null | tr -dc '0-9')
        d_count=${d_count:-0}
        sz_bytes=$(wc -c < "$shield_file" 2>/dev/null | tr -dc '0-9')
        sz_bytes=${sz_bytes:-0}
        d_ram_kb=$(( (sz_bytes + 1023) / 1024 ))
    fi

    # Flight Schedule metrics
    local fs_mode fs_start fs_end
    fs_mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
    fs_start=$(get_config_value "FLIGHT_SCHEDULE_START" "22:00")
    fs_end=$(get_config_value "FLIGHT_SCHEDULE_END" "06:00")

    # Secondary Privacy / Duress Password & Periodic Capsule Auto-Sync metrics
    local dur_en dur_ch dur_sched dur_chg dur_last dur_staged dur_ssh dur_btn srv_iso dom_byp wmac_mode wmac_cur wmac_orig
    dur_en=$(get_config_value "DURESS_ENABLED" "0")
    dur_ch=$(get_config_value "DURESS_CHANNELS" "")
    dur_sched=$(get_config_value "DURESS_SYNC_SCHEDULE" "off")
    dur_chg=$(get_config_value "DURESS_SYNC_ONLY_CHANGED" "1")
    dur_last=$(get_config_value "DURESS_LAST_SYNC_TIME" "")
    dur_ssh=$(get_config_value "DURESS_SSH_ENABLED" "0")
    dur_btn=$(get_config_value "DURESS_BTN_MODE" "off")
    srv_iso=$(get_config_value "SERVER_ISOLATE_LAN" "0")
    dom_byp=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off")
    wmac_mode=$(get_config_value "WAN_MAC_MODE" "default")
    case "$(printf '%s' "$wmac_mode" | tr 'A-Z' 'a-z')" in
        restore|default|factory|off|0|"") wmac_mode="default" ;;
    esac
    wmac_cur=$(get_config_value "WAN_MAC_CURRENT" "")
    wmac_orig=$(get_config_value "ORIG_WAN_MAC" "")
    if [ -z "$wmac_cur" ]; then
        local _w_if
        _w_if=$(detect_wan_iface_name 2>/dev/null)
        [ -z "$_w_if" ] && _w_if="wan"
        wmac_cur=$(uci -q get network.${_w_if}.macaddr 2>/dev/null)
    fi
    dur_staged=false
    [ -f "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin" ] && dur_staged=true

    local cp_act=false cp_rem=0 cp_url=""
    if [ -f /tmp/wgopilot_captive.state ]; then
        local cp_exp
        cp_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
        local now_s=$(date +%s 2>/dev/null || echo 0)
        if [ -n "$cp_exp" ] && [ "$cp_exp" -gt "$now_s" ]; then
            cp_act=true
            cp_rem=$((cp_exp - now_s))
            cp_url=$(awk -F= '$1=="PORTAL_URL"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
        fi
    fi
    local wan_if_cur=$(get_config_value "WAN_INTERFACE" "auto")
    [ -z "$wan_if_cur" ] && wan_if_cur="auto"
    local awg_pr_cur=$(get_config_value "AWG_PRESET" "off")

    local cbg_mode deadman_act=false deadman_rem=0
    cbg_mode=$(get_config_value "COLD_BOOT_GUARD" "off")
    if deadman_rem=$(_cs_deadman_remaining); then
        deadman_act=true
    else
        deadman_rem=0
    fi

    local stealth_ack cap_rdy poly_cap
    stealth_ack=$(get_config_value "STEALTH_ACK" "0")
    cap_rdy="0"
    poly_cap=""
    if [ -f "/etc/wgopilot/vault/.poly_names" ]; then
        poly_cap=$(awk -F= '$1=="POLY_CAPSULE_FILE"{gsub(/["'\'']/,"",$2); print $2}' /etc/wgopilot/vault/.poly_names 2>/dev/null | tr -d '\r\n')
    fi
    if [ -s "/tmp/sys-gateway-diag.bin" ] || \
       [ -s "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin" ] || \
       [ -s "/etc/wgopilot/vault/duress_capsule.bin" ] || \
       { [ -n "$poly_cap" ] && [ -s "/tmp/${poly_cap}" ]; } || \
       [ -s "/etc/wgopilot/travel_capsule.tar.gz.enc" ] || \
       [ -s "/tmp/wgopilot_capsule.tar.gz.enc" ] || \
       ls /etc/wgopilot/backups/*capsule* >/dev/null 2>&1; then
        cap_rdy="1"
    fi

    local cal_en cal_cnt=0
    cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
    if [ -s /etc/wgopilot/vault/.cal_crc.bin ]; then
        cal_cnt=$(get_cover_audit_count 2>/dev/null || echo 0)
    fi

    printf '{"status":"ok",'
    printf '"stealth_mode":%s,' "$(jbool "$st_mode")"
    printf '"discreet_mode":%s,' "$(jbool "$disc_mode")"
    printf '"cover_audit_enabled":%s,' "$([ "$cal_en" = "1" ] && echo "true" || echo "false")"
    printf '"cover_audit_count":%d,' "${cal_cnt:-0}"
    printf '"stealth_ack":%s,' "$(jbool "$stealth_ack")"
    printf '"capsule_ready":%s,' "$(jbool "$cap_rdy")"
    printf '"doh_bootstrap":%s,' "$(jbool "$doh_mode")"
    printf '"amneziawg_installed":%s,' "$awg_inst"
    printf '"clock_synced":%s,' "$clk_sync"
    printf '"utc_time":"%s",' "$(jesc "$utc_now")"
    printf '"cold_boot_guard":"%s",' "$(jesc "$cbg_mode")"
    printf '"boot_deadman_active":%s,' "$deadman_act"
    printf '"boot_deadman_remaining":%d,' "$deadman_rem"
    printf '"duress_enabled":%s,' "$(jbool "$dur_en")"
    printf '"duress_ssh_enabled":%s,' "$(jbool "$dur_ssh")"
    printf '"duress_button_mode":"%s",' "$(jesc "$dur_btn")"
    printf '"duress_channels":"%s",' "$(jesc "$dur_ch")"
    printf '"duress_sync_schedule":"%s",' "$(jesc "$dur_sched")"
    printf '"duress_sync_only_changed":%s,' "$(jbool "$dur_chg")"
    printf '"duress_last_sync_time":"%s",' "$(jesc "$dur_last")"
    printf '"duress_staged_exists":%s,' "$dur_staged"
    printf '"server_isolate_lan":%s,' "$(jbool "$srv_iso")"
    printf '"domestic_bypass":"%s",' "$(jesc "$dom_byp")"
    printf '"wan_mac_mode":"%s",' "$(jesc "$wmac_mode")"
    printf '"wan_mac_current":"%s",' "$(jesc "$wmac_cur")"
    printf '"wan_mac_orig":"%s",' "$(jesc "$wmac_orig")"
    printf '"captive_portal":{"active":%s,"remaining_sec":%d,"portal_url":"%s"},' "$cp_act" "$cp_rem" "$(jesc "$cp_url")"
    printf '"wan_interface":"%s",' "$(jesc "$wan_if_cur")"
    printf '"awg_preset":"%s",' "$(jesc "$awg_pr_cur")"
    printf '"dns_shield":{"mode":"%s","custom_url":"%s","active":%s,"domains_count":%d,"ram_kb":%d,"source_label":"%s"},' \
        "$(jesc "$d_mode")" "$(jesc "$d_url")" "$d_active" "$d_count" "$d_ram_kb" "$(jesc "$d_label")"
    printf '"flight_schedule":{"mode":"%s","start_hour":"%s","end_hour":"%s"}' \
        "$(jesc "$fs_mode")" "$(jesc "$fs_start")" "$(jesc "$fs_end")"
    printf '}\n'
}

do_resolve_doh() {
    local target="$1"
    if [ -z "$target" ]; then
        printf '{"status":"error","message":"Hostname is required for DoH resolution."}\n'
        return 1
    fi
    local res_ip
    res_ip=$(resolve_via_doh "$target" 2>/dev/null)
    if [ -n "$res_ip" ]; then
        printf '{"status":"ok","hostname":"%s","ip":"%s","message":"Resolved via uncensored DoH JSON bootstrap."}\n' "$(jesc "$target")" "$(jesc "$res_ip")"
        return 0
    else
        printf '{"status":"error","hostname":"%s","message":"Failed to resolve hostname via DoH endpoints."}\n' "$(jesc "$target")"
        return 1
    fi
}

do_sync_clock() {
    local force="${1:-1}"
    local utc_now
    if sync_clock_via_https "$force" >/dev/null 2>&1; then
        utc_now=$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date)
        printf '{"status":"ok","utc_time":"%s","message":"Router clock synchronized over encrypted HTTPS TCP :443."}\n' "$(jesc "$utc_now")"
        return 0
    else
        utc_now=$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date)
        printf '{"status":"error","utc_time":"%s","message":"Could not synchronize clock via HTTPS endpoints."}\n' "$(jesc "$utc_now")"
        return 1
    fi
}

do_stealth_preset() {
    local target_state="$1"
    load_config
    local iface curr_port
    iface="${INTERFACE:-$(detect_interface)}"

    case "$target_state" in
        1|on|true|enable)
            local prev_stealth
            prev_stealth=$(get_config_value "STEALTH_MODE" "0")
            if [ "$prev_stealth" != "1" ]; then
                local cur_mtu cur_mtu_fix cur_dns_hijack cur_block_dot_doh cur_port
                cur_mtu=$(get_config_value "MTU" "${DEFAULT_WG_MTU:-1350}")
                cur_mtu_fix=$(get_config_value "MTU_FIX" "1")
                cur_dns_hijack=$(get_config_value "DNS_HIJACK" "0")
                cur_block_dot_doh=$(get_config_value "BLOCK_DOT_DOH" "0")
                cur_port=$(get_config_value "WG_ENDPOINT_PORT" "")
                set_config_value "PREV_STEALTH_MTU" "$cur_mtu"
                set_config_value "PREV_STEALTH_MTU_FIX" "$cur_mtu_fix"
                set_config_value "PREV_STEALTH_DNS_HIJACK" "$cur_dns_hijack"
                set_config_value "PREV_STEALTH_BLOCK_DOT_DOH" "$cur_block_dot_doh"
                set_config_value "PREV_STEALTH_PORT" "$cur_port"
            fi
            set_config_value "STEALTH_MODE" "1"
            set_config_value "DOH_BOOTSTRAP" "1"
            set_config_value "MTU" "1320"
            set_config_value "MTU_FIX" "1"
            set_config_value "DNS_HIJACK" "1"
            set_config_value "BLOCK_DOT_DOH" "1"
            curr_port=$(get_config_value "WG_ENDPOINT_PORT" "")
            if [ -z "$curr_port" ] && ! is_provider_automated; then
                set_config_value "WG_ENDPOINT_PORT" "443"
            fi

            # Hardware UART serial console login password lock
            uci -q set system.@system[0].ttylogin='1'
            uci -q commit system 2>/dev/null || true

            # Apply live MTU 1320 (anti-DPI envelope) & enforce firewall DNS Hijack / DoT-DoH Canary rules
            if [ -n "$iface" ]; then
                uci set network.${iface}.mtu='1320' 2>/dev/null
                uci_commit_if_changed network
                ip link set dev "$iface" mtu 1320 2>/dev/null
                ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1 || true
            fi
            apply_doh_canary_rules >/dev/null 2>&1 || true

            # Background HTTPS clock sync over TCP :443
            sync_clock_via_https 0 >/dev/null 2>&1 &

            printf '{"status":"ok","stealth_mode":true,"message":"Stealth & Resilient Transport Preset enabled (DoH Bootstrap, HTTPS Clock Sync, MTU 1320, and Strict DNS Shield active)."}\n'
            return 0
            ;;

        0|off|false|disable)
            set_config_value "STEALTH_MODE" "0"
            set_config_value "DOH_BOOTSTRAP" "0"
            local rest_mtu rest_mtu_fix rest_dns_hijack rest_block_dot_doh rest_port
            rest_mtu=$(get_config_value "PREV_STEALTH_MTU" "${DEFAULT_WG_MTU:-1350}")
            rest_mtu_fix=$(get_config_value "PREV_STEALTH_MTU_FIX" "1")
            rest_dns_hijack=$(get_config_value "PREV_STEALTH_DNS_HIJACK" "0")
            rest_block_dot_doh=$(get_config_value "PREV_STEALTH_BLOCK_DOT_DOH" "0")
            rest_port=$(get_config_value "PREV_STEALTH_PORT" "")

            set_config_value "MTU" "$rest_mtu"
            set_config_value "MTU_FIX" "$rest_mtu_fix"
            set_config_value "DNS_HIJACK" "$rest_dns_hijack"
            set_config_value "BLOCK_DOT_DOH" "$rest_block_dot_doh"
            set_config_value "WG_ENDPOINT_PORT" "$rest_port"

            if [ -n "$iface" ]; then
                uci set network.${iface}.mtu="$rest_mtu" 2>/dev/null
                uci_commit_if_changed network
                ip link set dev "$iface" mtu "$rest_mtu" 2>/dev/null
                ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1 || true
            fi
            apply_doh_canary_rules >/dev/null 2>&1 || true

            printf '{"status":"ok","stealth_mode":false,"message":"Stealth & Resilient Transport Preset disabled (returned to standard MTU %s)."}\n' "$rest_mtu"
            return 0
            ;;

        *)
            printf '{"status":"error","message":"Invalid argument. Use: --stealth-preset on|off"}\n'
            return 1
            ;;
    esac
}

do_install_amnezia() {
    if is_amneziawg_installed; then
        printf '{"status":"ok","installed":true,"message":"AmneziaWG protocol & kernel module are already installed."}\n'
        return 0
    fi

    if ! check_flash_space_ok 2; then
        printf '{"status":"error","installed":false,"message":"Insufficient free router flash memory (<2 MB free) to install AmneziaWG packages."}\n'
        return 1
    fi

    pkg_update >/dev/null 2>&1
    if pkg_install kmod-amneziawg amneziawg-tools luci-proto-amneziawg >/dev/null 2>&1 || pkg_install kmod-amneziawg amneziawg-tools >/dev/null 2>&1; then
        if is_amneziawg_installed; then
            printf '{"status":"ok","installed":true,"message":"AmneziaWG protocol & kernel module installed successfully."}\n'
            return 0
        fi
    fi

    printf '{"status":"error","installed":false,"message":"Failed to install AmneziaWG packages: %s"}\n' "$(jesc "$(get_last_pkg_error_reason)")"
    return 1
}

do_uninstall_amnezia() {
    set_config_value "AWG_ENABLED" "0"
    set_config_value "AWG_PRESET" "off"
    pkg_remove luci-proto-amneziawg amneziawg-tools kmod-amneziawg >/dev/null 2>&1 || true
    if command -v rmmod >/dev/null 2>&1 && [ -d /sys/module/amneziawg ]; then
        rmmod amneziawg >/dev/null 2>&1 || true
    fi
    local _awg_still_pkg=0
    if command -v awg >/dev/null 2>&1; then
        _awg_still_pkg=1
    elif command -v opkg >/dev/null 2>&1 && opkg list-installed 2>/dev/null | grep -q amneziawg; then
        _awg_still_pkg=1
    elif command -v apk >/dev/null 2>&1 && apk info -e amneziawg-tools >/dev/null 2>&1; then
        _awg_still_pkg=1
    fi
    if [ "$_awg_still_pkg" -eq 0 ]; then
        printf '{"status":"ok","installed":false,"message":"AmneziaWG packages uninstalled. Your WireGuard® configs and Vault keys were preserved."}\n'
        return 0
    fi
    printf '{"status":"error","installed":true,"message":"Failed to uninstall AmneziaWG packages. Check if an active AmneziaWG interface is in use."}\n'
    return 1
}

_cs_fetch_url() {
    local _u="$1" _dest="$2" _tls="$3" _resolve_opt="${4:-}"
    case "$_u" in
        https://*)
            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                logger -t wgopilot "HTTPS fetch aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
                return 1
            fi
            ;;
    esac
    if command -v curl >/dev/null 2>&1; then
        # shellcheck disable=SC2086
        curl -sSL $_resolve_opt --connect-timeout 5 --max-time 25 -o "$_dest" -- "$_u" 2>/dev/null
        return $?
    fi
    [ -n "$_resolve_opt" ] && return 1
    if command -v http_download >/dev/null 2>&1; then
        http_download "$_u" "$_dest" 25 2>/dev/null
        return $?
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -T 25 -O "$_dest" "$_u" 2>/dev/null
        return $?
    fi
    return 127
}

do_dns_shield() {
    local mode="$1"
    local custom_url="$2"
    local shield_file raw_tmp norm_tmp
    shield_file="${PATH_DNS_SHIELD_CONF:-/tmp/dnsmasq.d/wgopilot_shield.conf}"
    raw_tmp="/tmp/wgopilot_shield_raw.$$.tmp"
    norm_tmp="/tmp/wgopilot_shield_norm.$$.tmp"

    case "$mode" in
        off|disable|0)
            rm -f "$shield_file" "$raw_tmp" "$norm_tmp" 2>/dev/null
            for _d in /tmp/dnsmasq.*.d; do
                [ -d "$_d" ] && rm -f "${_d}/wgopilot_shield.conf" 2>/dev/null
            done
            /etc/init.d/dnsmasq restart >/dev/null 2>&1 || /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
            set_config_value "DNS_SHIELD_MODE" "off"
            printf '{"status":"ok","mode":"off","domains_count":0,"ram_kb":0,"message":"RAM DNS Shield disabled and 100%% of RAM reclaimed."}\n'
            return 0
            ;;

        malware|ads|ads_malware|family|custom)
            [ "$mode" = "ads" ] && mode="ads_malware"
            local primary_url fallback_url
            primary_url=""
            fallback_url=""

            if [ "$mode" = "malware" ]; then
                primary_url="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/dnsmasq/tif.mini.txt"
                fallback_url="https://cdn.jsdelivr.net/gh/hagezi/dns-blocklists@latest/dnsmasq/tif.mini.txt"
            elif [ "$mode" = "ads_malware" ]; then
                primary_url="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/dnsmasq/light.txt"
                fallback_url="https://raw.githubusercontent.com/StevenBlack/hosts/master/hosts"
            elif [ "$mode" = "family" ]; then
                primary_url="https://raw.githubusercontent.com/hagezi/dns-blocklists/main/dnsmasq/light.txt"
                fallback_url="https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/fakenews-gambling-porn/hosts"
            else
                if [ -n "$custom_url" ]; then
                    case "$custom_url" in
                        https://*) ;;
                        *)
                            printf '{"status":"error","message":"Custom DNS Shield URL must start with https://."}\n'
                            return 1
                            ;;
                    esac
                    set_config_value "DNS_SHIELD_URL" "$custom_url"
                fi
                primary_url="${custom_url:-$(get_config_value "DNS_SHIELD_URL" "")}"
            fi

            if [ -z "$primary_url" ]; then
                printf '{"status":"error","message":"No download URL provided for custom DNS shield mode."}\n'
                return 1
            fi

            case "$primary_url" in
                https://*) ;;
                *)
                    printf '{"status":"error","message":"DNS Shield blocklist URL must start with https://."}\n'
                    return 1
                    ;;
            esac

            rm -f "$raw_tmp" "$norm_tmp" 2>/dev/null

            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                printf '{"status":"error","message":"Missing TLS CA bundle (/etc/ssl/certs/ca-certificates.crt). Install ca-bundle first."}\n'
                return 1
            fi
            local tls_flag=""

            # Attempt primary download (TLS verified when CA certs exist)
            _cs_fetch_url "$primary_url" "$raw_tmp" "$tls_flag"

            # If download failed or file empty, attempt DoH bootstrap resolution (curl --resolve)
            if [ ! -s "$raw_tmp" ] && command -v curl >/dev/null 2>&1; then
                local host_part doh_ip _r_port=443
                host_part=$(echo "$primary_url" | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
                case "$primary_url" in http://*) _r_port=80 ;; esac
                doh_ip=$(resolve_via_doh "$host_part" 2>/dev/null)
                if [ -n "$doh_ip" ]; then
                    _cs_fetch_url "$primary_url" "$raw_tmp" "$tls_flag" "--resolve ${host_part}:${_r_port}:${doh_ip}"
                fi
            fi

            # Fallback URL attempt if primary failed
            if [ ! -s "$raw_tmp" ] && [ -n "$fallback_url" ]; then
                _cs_fetch_url "$fallback_url" "$raw_tmp" "$tls_flag"
            fi

            if [ ! -s "$raw_tmp" ]; then
                printf '{"status":"error","message":"Failed to download blocklist feed from %s."}\n' "$(jesc "$primary_url")"
                rm -f "$raw_tmp" 2>/dev/null
                return 1
            fi

            # Normalize lines: convert address=/domain/ or local=/domain/ or 0.0.0.0 domain to domain list
            awk '
                /^[[:space:]]*#/ { next }
                /^[[:space:]]*$/ { next }
                {
                    d = ""
                    if ($0 ~ /^(address|local)=\/[^\/]+\//) {
                        split($0, a, "/")
                        d = tolower(a[2])
                    } else if ($1 ~ /^(0\.0\.0\.0|127\.0\.0\.1)$/ && $2 != "") {
                        d = tolower($2)
                    } else if ($1 ~ /^server=\/[^\/]+\//) {
                        split($1, a, "/")
                        d = tolower(a[2])
                    }
                    if (d != "" && d ~ /\./ && d ~ /^[a-z0-9_.-]+$/ && d !~ /^\./ && d !~ /\.$/ && d !~ /^(localhost|local|broadcasthost|0\.0\.0\.0)$/) {
                        print d
                    }
                }
            ' "$raw_tmp" | sort -u > "$norm_tmp"

            # Auto-exclude user domain bypass entries from /etc/wgopilot_domains.conf (1-click whitelist; exact domain & subdomains, ignoring blank/comment lines)
            local dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
            if [ -s "$dom_conf" ]; then
                local filtered_tmp="${norm_tmp}.filtered.$$"
                if awk '
                    NR==FNR {
                        sub(/#.*/, "")
                        gsub(/^[ \t\r\n]+|[ \t\r\n]+$/, "")
                        d = tolower($0)
                        if (d != "" && d !~ /\//) wl[d] = 1
                        next
                    }
                    {
                        dom = tolower($0)
                        if (dom in wl) next
                        skip = 0
                        pos = index(dom, ".")
                        while (pos > 0) {
                            dom = substr(dom, pos + 1)
                            if (dom in wl) { skip = 1; break }
                            pos = index(dom, ".")
                        }
                        if (!skip) print $0
                    }
                ' "$dom_conf" "$norm_tmp" > "$filtered_tmp" 2>/dev/null; then
                    mv -f "$filtered_tmp" "$norm_tmp" 2>/dev/null || rm -f "$filtered_tmp" 2>/dev/null
                else
                    rm -f "$filtered_tmp" 2>/dev/null
                fi
            fi

            # Dynamic line cap based on router RAM capacity and user's MAX_RAM_PCT ceiling (default 80%)
            local total_ram_kb avail_ram_kb used_ram_kb max_ram_pct allowed_used_kb headroom_kb max_cap
            total_ram_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
            total_ram_kb=${total_ram_kb:-262144}
            avail_ram_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
            [ -z "$avail_ram_kb" ] && avail_ram_kb=$((total_ram_kb / 2))
            used_ram_kb=$((total_ram_kb - avail_ram_kb))
            max_ram_pct=$(printf '%s' "$(get_config_value "MAX_RAM_PCT" "80")" | tr -dc '0-9')
            max_ram_pct=${max_ram_pct:-80}
            [ "$max_ram_pct" -lt 50 ] 2>/dev/null && max_ram_pct=50
            [ "$max_ram_pct" -gt 90 ] 2>/dev/null && max_ram_pct=90

            allowed_used_kb=$(( (total_ram_kb * max_ram_pct) / 100 ))
            headroom_kb=$(( allowed_used_kb - used_ram_kb ))
            max_cap=45000
            if [ "$total_ram_kb" -le 131072 ] 2>/dev/null; then
                max_cap=15000
            fi
            if [ "$headroom_kb" -le 2048 ] 2>/dev/null; then
                max_cap=2000
            else
                # Estimate ~100 bytes per domain (file + dnsmasq in-RAM index)
                local budget_cap=$(( (headroom_kb - 2048) * 10 ))
                if [ "$budget_cap" -lt "$max_cap" ] 2>/dev/null; then
                    max_cap="$budget_cap"
                fi
                [ "$max_cap" -lt 2000 ] 2>/dev/null && max_cap=2000
            fi

            local raw_count used_ram_pct capped_by_ram
            raw_count=$(wc -l < "$norm_tmp" 2>/dev/null | tr -dc '0-9')
            raw_count=${raw_count:-0}
            used_ram_pct=$(( (used_ram_kb * 100) / total_ram_kb ))
            capped_by_ram=0
            [ "$raw_count" -gt "$max_cap" ] 2>/dev/null && capped_by_ram=1

            mkdir -p /tmp/dnsmasq.d 2>/dev/null
            if [ "$capped_by_ram" -eq 1 ] && [ "$raw_count" -gt "$max_cap" ] 2>/dev/null; then
                awk -v raw="$raw_count" -v cap="$max_cap" 'BEGIN { step = raw / cap; nxt = 1; count = 0 } NR >= int(nxt) { print "local=/" $0 "/"; count++; nxt += step; if (count >= cap) exit }' "$norm_tmp" > "$shield_file"
            else
                head -n "$max_cap" "$norm_tmp" | awk '{print "local=/" $0 "/"}' > "$shield_file"
            fi
            if [ "$mode" = "family" ]; then
                {
                    echo "address=/forcesafesearch.google.com/216.239.38.120"
                    echo "address=/www.google.com/216.239.38.120"
                    echo "address=/strict.bing.com/204.79.197.220"
                    echo "address=/www.bing.com/204.79.197.220"
                    echo "address=/safe.duckduckgo.com/52.142.124.215"
                } >> "$shield_file"
            fi
            chmod 644 "$shield_file" 2>/dev/null
            rm -f "$raw_tmp" "$norm_tmp" 2>/dev/null

            for _d in /tmp/dnsmasq.*.d; do
                [ -d "$_d" ] && cp -f "$shield_file" "${_d}/wgopilot_shield.conf" 2>/dev/null && chmod 644 "${_d}/wgopilot_shield.conf" 2>/dev/null
            done

            /etc/init.d/dnsmasq restart >/dev/null 2>&1 || /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true
            set_config_value "DNS_SHIELD_MODE" "$mode"

            local final_count final_bytes final_kb cap_msg
            final_count=$(wc -l < "$shield_file" 2>/dev/null | tr -dc '0-9')
            final_count=${final_count:-0}
            final_bytes=$(wc -c < "$shield_file" 2>/dev/null | tr -dc '0-9')
            final_bytes=${final_bytes:-0}
            final_kb=$(( (final_bytes + 1023) / 1024 ))

            cap_msg="RAM DNS Shield loaded ${final_count} domains (${final_kb} KB in /tmp RAM)."
            if [ "$capped_by_ram" = "1" ]; then
                cap_msg="RAM DNS Shield capped at ${final_count} of ${raw_count} domains (${final_kb} KB in /tmp RAM) due to Max Router RAM Usage Ceiling (${max_ram_pct}%, currently ${used_ram_pct}% used)."
            fi

            printf '{"status":"ok","mode":"%s","domains_count":%d,"raw_domains_count":%d,"capped_by_ram":%s,"ram_kb":%d,"used_ram_pct":%d,"max_ram_pct":%d,"fix_popup":"settings-card-shield","message":"%s"}\n' \
                "$(jesc "$mode")" "$final_count" "$raw_count" "$([ "$capped_by_ram" = "1" ] && echo "true" || echo "false")" "$final_kb" "$used_ram_pct" "$max_ram_pct" "$(jesc "$cap_msg")"
            return 0
            ;;

        *)
            printf '{"status":"error","message":"Invalid mode. Use: --dns-shield <off|malware|ads_malware|custom> [url]"}\n'
            return 1
            ;;
    esac
}

do_flight_schedule() {
    local mode="$1"
    local s_hour="$2"
    local e_hour="$3"

    case "$mode" in
        off|disable|0)
            set_config_value "FLIGHT_SCHEDULE_MODE" "off"
            local cron_file="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
            if [ -f "$cron_file" ]; then
                local tmp_cr="${cron_file}.tmp.$$" _grc=0
                grep -v "# wgopilot_flight_schedule" "$cron_file" > "$tmp_cr" 2>/dev/null || _grc=$?
                if [ "$_grc" -gt 1 ]; then
                    rm -f "$tmp_cr" 2>/dev/null
                    printf '{"status":"error","message":"Failed to update crontab (I/O error)."}\n'
                    return 1
                fi
                if ! mv -f "$tmp_cr" "$cron_file" 2>/dev/null; then
                    rm -f "$tmp_cr" 2>/dev/null
                    printf '{"status":"error","message":"Failed to write crontab."}\n'
                    return 1
                fi
                /etc/init.d/cron reload >/dev/null 2>&1 || /etc/init.d/cron restart >/dev/null 2>&1 || true
            fi
            rm -f /tmp/wgopilot_flight_sched.last 2>/dev/null
            printf '{"status":"ok","mode":"off","message":"Flight schedule disabled."}\n'
            return 0
            ;;

        pause_window|connect_window)
            s_hour="${s_hour%%:*}"; e_hour="${e_hour%%:*}"
            case "$s_hour" in ''|*[!0-9]*) s_hour=$(printf '%s' "$s_hour" | tr -dc '0-9') ;; esac
            case "$e_hour" in ''|*[!0-9]*) e_hour=$(printf '%s' "$e_hour" | tr -dc '0-9') ;; esac
            s_hour=${s_hour:-22}
            e_hour=${e_hour:-6}
            s_hour=$(printf '%s' "$s_hour" | sed 's/^0*//'); [ -z "$s_hour" ] && s_hour=0
            e_hour=$(printf '%s' "$e_hour" | sed 's/^0*//'); [ -z "$e_hour" ] && e_hour=0

            if [ "$s_hour" -lt 0 ] || [ "$s_hour" -gt 23 ] || [ "$e_hour" -lt 0 ] || [ "$e_hour" -gt 23 ]; then
                printf '{"status":"error","message":"Invalid schedule hours. Must be 0-23 or HH:00."}\n'
                return 1
            fi

            local fmt_start fmt_end
            fmt_start=$(printf "%02d:00" "$s_hour")
            fmt_end=$(printf "%02d:00" "$e_hour")
            set_config_value "FLIGHT_SCHEDULE_MODE" "$mode"
            set_config_value "FLIGHT_SCHEDULE_START" "$fmt_start"
            set_config_value "FLIGHT_SCHEDULE_END" "$fmt_end"

            local cron_file="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
            mkdir -p "$(dirname "$cron_file")" 2>/dev/null
            touch "$cron_file" 2>/dev/null

            local tmp_cr="${cron_file}.tmp.$$" _grc=0
            grep -v "# wgopilot_flight_schedule" "$cron_file" > "$tmp_cr" 2>/dev/null || _grc=$?
            if [ "$_grc" -gt 1 ]; then
                rm -f "$tmp_cr" 2>/dev/null
                printf '{"status":"error","message":"Failed to update crontab (I/O error)."}\n'
                return 1
            fi

            local helper_path="/usr/share/wgopilot/helpers/censorship_shield.sh"
            [ ! -f "$helper_path" ] && helper_path="${HELPERS_DIR}/censorship_shield.sh"

            echo "0 ${s_hour} * * * ${helper_path} --run-scheduled-action start # wgopilot_flight_schedule" >> "$tmp_cr"
            echo "0 ${e_hour} * * * ${helper_path} --run-scheduled-action end # wgopilot_flight_schedule" >> "$tmp_cr"
            if ! mv -f "$tmp_cr" "$cron_file" 2>/dev/null; then
                rm -f "$tmp_cr" 2>/dev/null
                printf '{"status":"error","message":"Failed to write crontab."}\n'
                return 1
            fi

            /etc/init.d/cron reload >/dev/null 2>&1 || /etc/init.d/cron restart >/dev/null 2>&1 || true
            rm -f /tmp/wgopilot_flight_sched.last 2>/dev/null
            printf '{"status":"ok","mode":"%s","start_hour":"%s","end_hour":"%s","message":"Flight schedule configured (%s: %s to %s)."}\n' \
                "$(jesc "$mode")" "$fmt_start" "$fmt_end" "$(jesc "$mode")" "$fmt_start" "$fmt_end"
            return 0
            ;;

        *)
            printf '{"status":"error","message":"Invalid mode. Use: --flight-schedule <off|pause_window|connect_window> [start] [end]"}\n'
            return 1
            ;;
    esac
}

do_run_scheduled_action() {
    local action="$1"
    load_config
    local mode
    mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
    local _fs_dt _fs_yr _fs_ymd
    _fs_dt=$(date '+%Y|%Y%m%d' 2>/dev/null || echo "1970|19700101")
    _fs_yr="${_fs_dt%%|*}"
    _fs_ymd="${_fs_dt#*|}"
    case "$_fs_yr" in ''|*[!0-9]*) _fs_yr=0 ;; esac
    if [ "$_fs_yr" -ge 2026 ] 2>/dev/null && [ -n "$action" ] && { [ "$mode" = "pause_window" ] || [ "$mode" = "connect_window" ]; }; then
        printf '%s_%s\n' "$_fs_ymd" "$action" > /tmp/wgopilot_flight_sched.last 2>/dev/null
    fi

    case "$mode" in
        pause_window)
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "FLIGHT_SCHEDULE" "${mode}:${action}" "Daily VPN Flight Schedule (${mode} ${action})"
            if [ "$action" = "start" ]; then
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
                    sh "${HELPERS_DIR}/openvpn_engine.sh" --down intentional_down >/dev/null 2>&1 || true
                fi
                disconnect_vpn 1 >/dev/null 2>&1
            elif [ "$action" = "end" ]; then
                local _t_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
                case "$_t_proto" in
                    openvpn*) sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "$_t_proto" >/dev/null 2>&1 ;;
                    *) connect_vpn >/dev/null 2>&1 ;;
                esac
            fi
            ;;
        connect_window)
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "FLIGHT_SCHEDULE" "${mode}:${action}" "Daily VPN Flight Schedule (${mode} ${action})"
            if [ "$action" = "start" ]; then
                local _t_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
                case "$_t_proto" in
                    openvpn*) sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "$_t_proto" >/dev/null 2>&1 ;;
                    *) connect_vpn >/dev/null 2>&1 ;;
                esac
            elif [ "$action" = "end" ]; then
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
                    sh "${HELPERS_DIR}/openvpn_engine.sh" --down intentional_down >/dev/null 2>&1 || true
                fi
                disconnect_vpn 1 >/dev/null 2>&1
            fi
            ;;
        *) ;;
    esac
    return 0
}

do_send_wol() {
    local raw_mac="$1"
    local raw_ip="$2"
    [ -n "$raw_ip" ] && :
    local norm_mac
    norm_mac=$(printf '%s' "$raw_mac" | tr 'A-Z' 'a-z' | tr -d '\r\n ')

    if ! is_valid_mac "$norm_mac"; then
        printf '{"status":"error","message":"Invalid MAC address format (e.g. 00:11:22:33:44:55)."}\n'
        return 1
    fi

    local lan_dev
    lan_dev=$(detect_lan_dev 2>/dev/null)
    [ -z "$lan_dev" ] && lan_dev="br-lan"
    local lan_ip=""
    lan_ip=$(ip -4 addr show dev "$lan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    local lan_brd=""
    lan_brd=$(ip -4 addr show dev "$lan_dev" 2>/dev/null | awk '/inet / {for(i=1;i<=NF;i++) if($i=="brd") {print $(i+1); exit}}')
    local bcast="${lan_brd:-255.255.255.255}"
    if [ -n "$raw_ip" ] && is_valid_ipv4 "$raw_ip"; then
        bcast="${raw_ip%.*}.255"
    fi

    local sent=0
    if command -v etherwake >/dev/null 2>&1; then
        etherwake -i "$lan_dev" "$norm_mac" 2>/dev/null && sent=1
        [ $sent -eq 0 ] && etherwake "$norm_mac" 2>/dev/null && sent=1
    elif command -v wakeonlan >/dev/null 2>&1; then
        wakeonlan -i "$bcast" "$norm_mac" 2>/dev/null && sent=1
        [ $sent -eq 0 ] && wakeonlan "$norm_mac" 2>/dev/null && sent=1
    fi

    # Prefer socat with SO_BINDTODEVICE so WoL always egresses lan_dev even when VPN routes are active
    if [ "$sent" -eq 0 ] && command -v socat >/dev/null 2>&1; then
        local _wol_pkt_oct="" _w_old_ifs="$IFS" _hb _wi=0
        IFS=':-'
        set -f
        set -- $norm_mac
        set +f
        IFS="$_w_old_ifs"
        for _hb in "$@"; do
            _wol_pkt_oct="${_wol_pkt_oct}$(printf '\\%04o' "$((0x${_hb}))")"
        done
        local _wol_payload_oct='\0377\0377\0377\0377\0377\0377'
        while [ "$_wi" -lt 16 ]; do
            _wol_payload_oct="${_wol_payload_oct}${_wol_pkt_oct}"
            _wi=$((_wi + 1))
        done
        local _wb_dst _wb_seen=" "
        for _wb_dst in "$bcast" "$lan_brd" "255.255.255.255"; do
            [ -n "$_wb_dst" ] || continue
            case "$_wb_seen" in *" ${_wb_dst} "*) continue ;; esac
            _wb_seen="${_wb_seen}${_wb_dst} "
            if printf '%b' "$_wol_payload_oct" | socat -u - "UDP4-DATAGRAM:${_wb_dst}:9,broadcast,so-bindtodevice=${lan_dev}" 2>/dev/null; then
                sent=1
            elif [ "$_wb_dst" != "255.255.255.255" ] || ! is_tunnel_active 2>/dev/null; then
                printf '%b' "$_wol_payload_oct" | socat -u - "UDP4-DATAGRAM:${_wb_dst}:9,broadcast" 2>/dev/null && sent=1
            fi
        done
    fi

    # Built-in ucode UDP broadcast fallback (binds SO_BINDTODEVICE / SO_DONTROUTE / lan_ip when available)
    if [ "$sent" -eq 0 ] && command -v ucode >/dev/null 2>&1; then
        local _uc_tun=0
        is_tunnel_active 2>/dev/null && _uc_tun=1
        ucode -e '
            let socket = null;
            try { socket = require("socket"); } catch (e) { socket = null; }
            if (socket) {
                let s = socket.create(socket.AF_INET, socket.SOCK_DGRAM);
                if (s) {
                    s.setopt(socket.SOL_SOCKET, socket.SO_BROADCAST, 1);
                    let dev = ARGV[2] || "";
                    let lip = ARGV[3] || "";
                    let tun_up = (ARGV[4] == "1");
                    let dev_bound = false;
                    if (length(dev) && socket.SO_BINDTODEVICE != null) {
                        try { if (s.setopt(socket.SOL_SOCKET, socket.SO_BINDTODEVICE, dev)) dev_bound = true; } catch (e) {}
                    }
                    if (socket.SO_DONTROUTE != null) {
                        try { s.setopt(socket.SOL_SOCKET, socket.SO_DONTROUTE, 1); } catch (e) {}
                    }
                    if (length(lip)) {
                        try { s.bind(lip, 0); } catch (e) {}
                    }
                    let m = replace(ARGV[0], /[:-]/g, "");
                    let dst = ARGV[1] || "255.255.255.255";
                    let hexstr = "";
                    for (let i = 0; i < 6; i++) hexstr += "ff";
                    for (let i = 0; i < 16; i++) hexstr += m;
                    let buf = "";
                    for (let i = 0; i < length(hexstr); i += 2) {
                        buf += chr(hex(substr(hexstr, i, 2)));
                    }
                    let ok = false;
                    if (dst != "255.255.255.255" && s.sendto(buf, dst, 9) != null) ok = true;
                    if ((dev_bound || !tun_up) && s.sendto(buf, "255.255.255.255", 9) != null) ok = true;
                    s.close();
                    if (ok) exit(0);
                }
            }
            exit(1);
        ' "$norm_mac" "$bcast" "$lan_dev" "$lan_ip" "$_uc_tun" 2>/dev/null && sent=1
    fi

    if [ "$sent" -eq 0 ]; then
        printf '{"status":"error","mac":"%s","message":"Failed to send Wake-on-LAN Magic Packet to %s on %s (no WoL sender available)."}\n' \
            "$(jesc "$norm_mac")" "$(jesc "$norm_mac")" "$(jesc "$lan_dev")"
        return 1
    fi
    printf '{"status":"ok","mac":"%s","message":"Sent Wake-on-LAN Magic Packet to %s on %s."}\n' \
        "$(jesc "$norm_mac")" "$(jesc "$norm_mac")" "$(jesc "$lan_dev")"
    return 0
}

do_emergency_clear() {
    # Cleanly stop tunnels first
    disconnect_vpn 0 >/dev/null 2>&1
    if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
        sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
    fi

    # Safeguard 3: Best-effort file overwrite + flash-balloon pass (NAND/NOR wear-leveling may retain unallocated blocks; full factory reset recommended for maximum assurance)
    secure_flash_erase_overlay 0

    # Safeguard 6: Flush kernel connection table and routing cache
    conntrack -F 2>/dev/null || echo f > /proc/net/nf_conntrack 2>/dev/null || true
    ip route flush table "${PBR_TABLE_ID:-100}" 2>/dev/null || true
    ip route flush cache 2>/dev/null || true
    ip neigh flush all 2>/dev/null || true

    # Clear session and diagnostic logs
    rm -f /tmp/wgopilot*.log "${AUTOPILOT_LOG:-/tmp/vpn_autopilot.log}" /tmp/wgopilot_doh_cache /tmp/wgopilot_session 2>/dev/null
    rm -f /etc/wgopilot_session 2>/dev/null

    # Safeguard 7: Dnsmasq in-RAM DNS query cache flush before clearing logread
    /etc/init.d/dnsmasq restart >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
    [ -x /etc/init.d/log ] && /etc/init.d/log restart >/dev/null 2>&1 || true
    command -v dmesg >/dev/null 2>&1 && dmesg -c >/dev/null 2>&1 || true

    # Safeguard 4: Kernel RAM page-cache, dentry and inode flush
    sync 2>/dev/null || true
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true

    printf '{"status":"ok","message":"Cleared all stored Hardware Vault credentials, tunnel profiles, and session logs using best-effort file overwrite (NAND/NOR wear-leveling may retain unallocated blocks; full factory reset recommended for maximum assurance). WGOPilot remains installed."}\n'
    return 0
}


sha256_digest() {
    printf '%s' "$1" | sha256sum 2>/dev/null | awk '{print $1}'
}

ensure_polymorphic_names() {
    local poly_file="${PATH_POLY_NAMES:-/etc/wgopilot/vault/.poly_names}"
    mkdir -p "${DIR_VAULT:-/etc/wgopilot/vault}" 2>/dev/null || true
    if [ -f "$poly_file" ]; then
        # shellcheck disable=SC1090
        . "$poly_file" 2>/dev/null
    fi
    local changed=0
    if [ -z "$POLY_HOTPLUG" ]; then
        local idx
        idx=$(head -n 1 /dev/urandom 2>/dev/null | tr -dc '0-3' | head -c 1)
        [ -z "$idx" ] && idx=$(( $(date +%s 2>/dev/null || echo 0) % 4 ))
        case "$idx" in
            0) POLY_HOTPLUG="14-eth-coalesce" ;;
            1) POLY_HOTPLUG="22-neigh-gc" ;;
            2) POLY_HOTPLUG="31-bridge-stp" ;;
            *) POLY_HOTPLUG="18-route-mtu" ;;
        esac
        changed=1
    fi
    if [ -z "$POLY_WRAPPER" ]; then
        local w_idx
        w_idx=$(head -n 1 /dev/urandom 2>/dev/null | tr -dc '0-2' | head -c 1)
        [ -z "$w_idx" ] && w_idx=$(( $(date +%s 2>/dev/null || echo 0) % 3 ))
        case "$w_idx" in
            0) POLY_WRAPPER="/usr/libexec/netifd-health" ;;
            1) POLY_WRAPPER="/usr/libexec/ubus-syncd" ;;
            *) POLY_WRAPPER="/usr/libexec/procd-led-sync" ;;
        esac
        changed=1
    fi
    if [ -z "$POLY_CAPSULE_FILE" ]; then
        local rand4
        rand4=$(head -n 1 /dev/urandom 2>/dev/null | tr -dc 'a-f0-9' | head -c 4)
        [ ${#rand4} -ne 4 ] && rand4=$(date +%s 2>/dev/null | tail -c 5 | head -c 4)
        [ -z "$rand4" ] && rand4="9a4b"
        POLY_CAPSULE_FILE="mtd-cal-${rand4}.bin"
        changed=1
    fi
    if [ -z "$POLY_PRELOAD" ]; then
        local p_idx
        p_idx=$(head -n 1 /dev/urandom 2>/dev/null | tr -dc '0-3' | head -c 1)
        [ -z "$p_idx" ] && p_idx=$(( $(date +%s 2>/dev/null || echo 0) % 4 ))
        case "$p_idx" in
            0) POLY_PRELOAD="sys-ui-compat.js" ;;
            1) POLY_PRELOAD="luci-xhr-guard.js" ;;
            2) POLY_PRELOAD="uhttpd-session.js" ;;
            *) POLY_PRELOAD="netifd-preflight.js" ;;
        esac
        changed=1
    fi
    if [ "$changed" -eq 1 ] || [ ! -f "$poly_file" ]; then
        cat <<EOF > "$poly_file"
POLY_HOTPLUG="$POLY_HOTPLUG"
POLY_WRAPPER="$POLY_WRAPPER"
POLY_CAPSULE_FILE="$POLY_CAPSULE_FILE"
POLY_PRELOAD="$POLY_PRELOAD"
EOF
        chmod 0600 "$poly_file" 2>/dev/null || true
    fi

    if [ -n "$POLY_WRAPPER" ]; then
        local w_dir
        w_dir=$(dirname "$POLY_WRAPPER")
        mkdir -p "$w_dir" 2>/dev/null || true
        if [ ! -x "$POLY_WRAPPER" ] || [ ! -s "$POLY_WRAPPER" ]; then
            cat <<'WEOF' > "$POLY_WRAPPER"
#!/bin/sh
exec /bin/sh /usr/share/wgopilot/helpers/censorship_shield.sh "$@"
WEOF
            chmod 0755 "$POLY_WRAPPER" 2>/dev/null || true
        fi
    fi
    if [ -d /www/wgopilot ]; then
        ln -sfn /www/wgopilot /www/sys-diag 2>/dev/null || true
    fi
    if [ "$(get_config_value "DURESS_ENABLED" "0")" = "1" ] || \
       [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || \
       [ "$(get_config_value "COVER_AUDIT_LOG" "0")" = "1" ]; then
        ensure_cache_clear_cgi
    fi
}

ensure_cache_clear_cgi() {
    mkdir -p /www/cgi-bin 2>/dev/null || true
    local _cgi_dst="/www/cgi-bin/sys-auth-check"
    local _cgi_tmp="${_cgi_dst}.tmp.$$"
    cat << 'EOF' > "$_cgi_tmp" 2>/dev/null
#!/bin/sh
_norm_cgi_host() {
    _h=$(printf '%s' "$1" | sed -e 's|^[Hh][Tt][Tt][Pp][Ss]*://||' -e 's|/.*$||' -e 's|[[:space:]]||g' | tr 'A-Z' 'a-z')
    case "$_h" in
        \[*\]:*)
            _h="${_h#\[}"
            _h="${_h%%\]*}"
            ;;
        \[*\])
            _h="${_h#\[}"
            _h="${_h%%\]}"
            ;;
        *:*:*)
            ;;
        *:*)
            _h="${_h%%:*}"
            ;;
    esac
    printf '%s' "$_h"
}
_orig_host=""
_req_host=""
if [ -n "$HTTP_ORIGIN" ]; then
    _orig_host=$(_norm_cgi_host "$HTTP_ORIGIN")
    _req_host=$(_norm_cgi_host "$HTTP_HOST")
    if [ -z "$_req_host" ] || [ "$_orig_host" != "$_req_host" ]; then
        printf "Status: 403 Forbidden\r\n"
        printf "Content-Type: application/json\r\n"
        printf "Cache-Control: no-store\r\n\r\n"
        printf '{"status":"error","message":"Cross-origin request rejected"}\n'
        exit 0
    fi
fi

case "$QUERY_STRING" in
    *clear=cache*|*clear=all*)
        _same_orig=0
        if [ -n "$HTTP_ORIGIN" ] && [ -n "$_req_host" ] && [ "$_orig_host" = "$_req_host" ]; then
            _same_orig=1
        elif [ "$HTTP_SEC_FETCH_SITE" = "same-origin" ]; then
            _same_orig=1
        fi
        if [ "$REQUEST_METHOD" != "POST" ] || [ "$_same_orig" != "1" ]; then
            printf "Status: 403 Forbidden\r\n"
            printf "Content-Type: application/json\r\n"
            printf "Cache-Control: no-store\r\n\r\n"
            printf '{"status":"error","message":"Clear-Site-Data requires a same-origin POST request"}\n'
            exit 0
        fi
        case "$QUERY_STRING" in
            *clear=all*)
                printf "Status: 200 OK\r\n"
                printf "Content-Type: application/json\r\n"
                printf "Cache-Control: no-store, no-cache, must-revalidate, max-age=0\r\n"
                printf "Clear-Site-Data: \"cache\", \"cookies\", \"storage\"\r\n\r\n"
                printf '{"status":"ok","cleared":"all"}\n'
                ;;
            *)
                printf "Status: 200 OK\r\n"
                printf "Content-Type: application/json\r\n"
                printf "Cache-Control: no-store, no-cache, must-revalidate, max-age=0\r\n"
                printf "Clear-Site-Data: \"cache\"\r\n\r\n"
                printf '{"status":"ok","cleared":"cache"}\n'
                ;;
        esac
        exit 0
        ;;
esac

# Atomic mkdir-locked rate limit BEFORE sourcing helpers or checking DURESS_ENABLED (prevents DoS and arm-state oracle)
_rl_lock="/tmp/.sys_auth_rl.lock.d"
_rl_got=0
_rl_try=0
_rl_release() {
    if [ "$_rl_got" = "1" ]; then
        rm -f "${_rl_lock}/pid" 2>/dev/null
        rmdir "$_rl_lock" 2>/dev/null
        _rl_got=0
    fi
}
trap '_rl_release' EXIT
trap '_rl_release; trap - EXIT; exit 130' INT
trap '_rl_release; trap - EXIT; exit 143' TERM
trap '_rl_release; trap - EXIT; exit 129' HUP
while [ "$_rl_try" -lt 6 ]; do
    if mkdir "$_rl_lock" 2>/dev/null; then
        printf '%s\n' "$$" > "${_rl_lock}/pid" 2>/dev/null
        _rl_got=1
        break
    fi
    _rl_pid=""
    [ -f "${_rl_lock}/pid" ] && read -r _rl_pid < "${_rl_lock}/pid" 2>/dev/null
    _rl_pid=$(printf '%s' "$_rl_pid" | tr -dc '0-9')
    if [ -n "$_rl_pid" ]; then
        if ! kill -0 "$_rl_pid" 2>/dev/null; then
            rm -f "${_rl_lock}/pid" 2>/dev/null
            rmdir "$_rl_lock" 2>/dev/null
            continue
        fi
    elif [ -d "$_rl_lock" ]; then
        _rl_now=$(date +%s 2>/dev/null | tr -dc '0-9')
        _rl_mt=$(stat -c %Y "$_rl_lock" 2>/dev/null | tr -dc '0-9')
        [ -z "$_rl_mt" ] && _rl_mt=$(date -r "$_rl_lock" +%s 2>/dev/null | tr -dc '0-9')
        case "$_rl_now" in ''|*[!0-9]*) _rl_now=0 ;; esac
        case "$_rl_mt" in ''|*[!0-9]*) _rl_mt=0 ;; esac
        if [ "$_rl_now" -gt 0 ] && [ "$_rl_mt" -gt 0 ] && [ $(( _rl_now - _rl_mt )) -ge 10 ]; then
            rm -f "${_rl_lock}/pid" 2>/dev/null
            rmdir "$_rl_lock" 2>/dev/null
            continue
        fi
    fi
    _rl_try=$((_rl_try + 1))
done
_rl_limited=0
if [ "$_rl_got" = "1" ]; then
    _rl_min=$(date '+%Y%m%d%H%M' 2>/dev/null || echo "0")
    _g_rl="/tmp/.duress_rl_global"
    _g_min=0; _g_cnt=0
    if [ -f "$_g_rl" ]; then
        read -r _g_min _g_cnt < "$_g_rl" 2>/dev/null || true
    fi
    case "$_g_cnt" in ''|*[!0-9]*) _g_cnt=0 ;; esac
    if [ "$_g_min" = "$_rl_min" ]; then _g_cnt=$((_g_cnt + 1)); else _g_min="$_rl_min"; _g_cnt=1; fi
    printf '%s %s\n' "$_g_min" "$_g_cnt" > "$_g_rl" 2>/dev/null
    chmod 600 "$_g_rl" 2>/dev/null || true

    _rl_ip=$(printf '%s' "${REMOTE_ADDR:-local}" | tr -cd 'a-zA-Z0-9._-')
    [ -z "$_rl_ip" ] && _rl_ip="local"
    _ip_rl="/tmp/.sys_auth_rl_${_rl_ip}"
    _i_min=0; _i_cnt=0
    if [ -f "$_ip_rl" ]; then
        read -r _i_min _i_cnt < "$_ip_rl" 2>/dev/null || true
    fi
    case "$_i_cnt" in ''|*[!0-9]*) _i_cnt=0 ;; esac
    if [ "$_i_min" = "$_rl_min" ]; then _i_cnt=$((_i_cnt + 1)); else _i_min="$_rl_min"; _i_cnt=1; fi
    printf '%s %s\n' "$_i_min" "$_i_cnt" > "$_ip_rl" 2>/dev/null
    chmod 600 "$_ip_rl" 2>/dev/null || true
    _rl_fcnt=0
    for _rl_f in /tmp/.sys_auth_rl_*; do
        [ -f "$_rl_f" ] || continue
        _rl_fcnt=$((_rl_fcnt + 1))
    done
    if [ "$_rl_fcnt" -gt 32 ]; then
        for _rl_f in /tmp/.sys_auth_rl_*; do
            [ -f "$_rl_f" ] || continue
            [ "$_rl_f" = "$_ip_rl" ] && continue
            _f_min=0
            read -r _f_min _ < "$_rl_f" 2>/dev/null || true
            if [ "$_f_min" != "$_rl_min" ]; then
                rm -f "$_rl_f" 2>/dev/null
                _rl_fcnt=$((_rl_fcnt - 1))
            fi
        done
        if [ "$_rl_fcnt" -gt 32 ]; then
            for _rl_f in /tmp/.sys_auth_rl_*; do
                [ -f "$_rl_f" ] || continue
                [ "$_rl_f" = "$_ip_rl" ] && continue
                rm -f "$_rl_f" 2>/dev/null
                _rl_fcnt=$((_rl_fcnt - 1))
                [ "$_rl_fcnt" -le 32 ] && break
            done
        fi
    fi
    _rl_release
    if [ "$_g_cnt" -gt 12 ] || [ "$_i_cnt" -gt 6 ]; then
        _rl_limited=1
    fi
else
    _rl_limited=1
fi
trap - EXIT INT TERM HUP

# Return uniform 200 OK whether rate-limited or DURESS_ENABLED != 1 (eliminates 403 Duress-armed oracle)
_dur_en=$(awk -F= '$1=="DURESS_ENABLED"{gsub(/["'\'' \r]/,"",$2); v=$2} END{print v}' /etc/wgopilot.conf 2>/dev/null)
if [ "$_rl_limited" = "1" ] || [ "$_dur_en" != "1" ]; then
    printf "Status: 200 OK\r\n"
    printf "Content-Type: application/json\r\n"
    printf "Cache-Control: no-store\r\n\r\n"
    printf '{"status":"ok","triggered":false}\n'
    exit 0
fi

RAW_BODY=$(dd bs=1 count=1024 2>/dev/null)
CAND_PASS=""
if command -v jsonfilter >/dev/null 2>&1; then
    CAND_PASS=$(printf '%s' "$RAW_BODY" | jsonfilter -e '@.pass' 2>/dev/null)
fi
if [ -z "$CAND_PASS" ]; then
    CAND_PASS=$(printf '%s' "$RAW_BODY" | sed -n 's/.*"pass"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
fi
RESP=""
POLY_WRAP=""
if [ -f /etc/wgopilot/vault/.poly_names ]; then
    POLY_WRAP=$(awk -F= '$1=="POLY_WRAPPER"{gsub(/["'\'']/,"",$2); print $2}' /etc/wgopilot/vault/.poly_names 2>/dev/null | tr -d '\r\n')
fi
if [ -n "$CAND_PASS" ]; then
    if [ -n "$POLY_WRAP" ] && [ -x "$POLY_WRAP" ]; then
        RESP=$(WGOPILOT_CGI_RL_DONE=1 WGOPILOT_SECRET_PAYLOAD="$CAND_PASS" "$POLY_WRAP" --check-duress-login 2>/dev/null)
    elif [ -f /usr/share/wgopilot/helpers/censorship_shield.sh ]; then
        RESP=$(WGOPILOT_CGI_RL_DONE=1 WGOPILOT_SECRET_PAYLOAD="$CAND_PASS" sh /usr/share/wgopilot/helpers/censorship_shield.sh --check-duress-login 2>/dev/null)
    fi
else
    RESP='{"status":"ok","triggered":false}'
fi
_cal_en=$(awk -F= '$1=="COVER_AUDIT_LOG"{gsub(/["'\'' \r]/,"",$2); v=$2} END{print v}' /etc/wgopilot.conf 2>/dev/null)
if [ "$_cal_en" = "1" ] && [ -f /usr/share/wgopilot/helpers/censorship_shield.sh ]; then
    sh /usr/share/wgopilot/helpers/censorship_shield.sh --cover-audit-record "WEB" "Cover gateway probe / login check" "${REMOTE_ADDR:-}" >/dev/null 2>&1 &
fi
[ -z "$RESP" ] && RESP='{"status":"ok","triggered":false}'
if echo "$RESP" | grep -q '"triggered":true'; then
    printf 'Clear-Site-Data: "cache", "cookies", "storage"\r\n'
fi
printf "Content-Type: application/json\r\nCache-Control: no-store\r\n\r\n"
printf '%s\n' "$RESP"
EOF
    if [ -s "$_cgi_tmp" ]; then
        chmod 0755 "$_cgi_tmp" 2>/dev/null || true
        mv -f "$_cgi_tmp" "$_cgi_dst" 2>/dev/null || rm -f "$_cgi_tmp" 2>/dev/null
    else
        rm -f "$_cgi_tmp" 2>/dev/null
    fi
    chmod 0755 "$_cgi_dst" 2>/dev/null || true
}

backup_and_hide_net_stanzas() {
    local net_cfg="${PATH_UCI_NETWORK:-/etc/config/network}"
    local bak_f="${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak"
    [ -f "$net_cfg" ] || return 0
    local _bak_u _bak_tmp _net_tmp
    _bak_u=$(umask)
    umask 077
    mkdir -p "${DIR_VAULT:-/etc/wgopilot/vault}" 2>/dev/null || true
    chmod 700 "${DIR_VAULT:-/etc/wgopilot/vault}" 2>/dev/null || true

    local bak_in="/dev/null"
    _bak_tmp="${bak_f}.tmp.$$"
    _net_tmp="$(dirname "$net_cfg")/.network.hide.$$"
    rm -f "$_bak_tmp" "$_net_tmp" 2>/dev/null
    if [ -s "$bak_f" ]; then
        bak_in="$bak_f"
        if ! cp -f "$bak_f" "$_bak_tmp" 2>/dev/null; then
            rm -f "$_bak_tmp" "$_net_tmp" 2>/dev/null
            umask "$_bak_u"
            return 1
        fi
    else
        : > "$_bak_tmp"
    fi

    local cfg_if="${INTERFACE:-}"
    [ -z "$cfg_if" ] && type get_config_value >/dev/null 2>&1 && cfg_if=$(get_config_value "INTERFACE" "wgopilot")
    [ -z "$cfg_if" ] && cfg_if="wgopilot"

    awk -v bak_in="$bak_in" -v bak_out="$_bak_tmp" -v net_out="$_net_tmp" -v cfg_if="$cfg_if" '
    function flush_bak(    is_dup) {
        if (!in_target || buf == "") return
        is_dup = 0
        if (sec != "") {
            if (sec in seen_named) is_dup = 1
            seen_named[sec] = 1
        } else if (stype == "wireguard_wgopilot" || stype == "wireguard_wg0" || stype == "wireguard_wgserver" || stype == ("wireguard_" cfg_if) || \
                   stype == "amneziawg_wgopilot" || stype == "amneziawg_wg0" || stype == "amneziawg_wgserver" || stype == ("amneziawg_" cfg_if)) {
            if ((stype in seen_anon_type) || (pk != "" && (pk in seen_pk))) is_dup = 1
            seen_anon_type[stype] = 1
            if (pk != "") seen_pk[pk] = 1
        } else if (pk != "") {
            if (pk in seen_pk) is_dup = 1
            seen_pk[pk] = 1
        }
        if (!is_dup) printf "%s", buf >> bak_out
        buf = ""
    }
    FILENAME == bak_in {
        if ($0 ~ /^config /) {
            cur_t = $2; gsub(/[\x27\x22[:space:]]/, "", cur_t)
            cur_s = $3; gsub(/[\x27\x22[:space:]]/, "", cur_s)
            if (cur_s != "") seen_named[cur_s] = 1
            else if (cur_t != "") seen_anon_type[cur_t] = 1
        } else if ($0 ~ /^[[:space:]]*option[[:space:]]+public_key[[:space:]]+/) {
            k = $3; gsub(/[\x27\x22[:space:]]/, "", k)
            if (k != "") seen_pk[k] = 1
        }
        next
    }
    /^config / {
        flush_bak()
        t = $2; gsub(/[\x27\x22[:space:]]/, "", t)
        s = $3; gsub(/[\x27\x22[:space:]]/, "", s)
        if (s == "wg0" || s == "wgopilot" || s == "wgserver" || s == "tun_ovpn" || s == cfg_if || \
            t == "wireguard_wg0" || t == "wireguard_wgopilot" || t == "wireguard_wgserver" || t == ("wireguard_" cfg_if) || \
            t == "amneziawg_wg0" || t == "amneziawg_wgopilot" || t == "amneziawg_wgserver" || t == ("amneziawg_" cfg_if) || \
            s == "wireguard_wg0" || s == "wireguard_wgopilot" || s == "wireguard_wgserver" || s == ("wireguard_" cfg_if) || \
            s == "amneziawg_wg0" || s == "amneziawg_wgopilot" || s == "amneziawg_wgserver" || s == ("amneziawg_" cfg_if)) {
            in_target = 1
            stype = t
            sec = s
            pk = ""
            buf = $0 "\n"
        } else {
            in_target = 0
            stype = ""
            sec = ""
            pk = ""
            print $0 > net_out
        }
        next
    }
    {
        if (in_target) {
            if ($0 ~ /^[[:space:]]*option[[:space:]]+public_key[[:space:]]+/) {
                pk = $3; gsub(/[\x27\x22[:space:]]/, "", pk)
            }
            buf = buf $0 "\n"
        } else {
            print $0 > net_out
        }
    }
    END { flush_bak() }
    ' "$bak_in" "$net_cfg" 2>/dev/null || true

    if [ -s "$_bak_tmp" ]; then
        chmod 600 "$_bak_tmp" 2>/dev/null || true
        sync 2>/dev/null || true
        mv -f "$_bak_tmp" "$bak_f" 2>/dev/null || rm -f "$_bak_tmp" 2>/dev/null
        chmod 600 "$bak_f" 2>/dev/null || true
    else
        rm -f "$_bak_tmp" 2>/dev/null
    fi

    if [ -f "$_net_tmp" ] && [ -s "$bak_f" ]; then
        chmod 600 "$_net_tmp" 2>/dev/null || true
        sync 2>/dev/null || true
        mv -f "$_net_tmp" "$net_cfg" 2>/dev/null || rm -f "$_net_tmp" 2>/dev/null
        umask "$_bak_u"
        uci -q commit network 2>/dev/null || true
        /etc/init.d/network reload >/dev/null 2>&1 || true
    else
        rm -f "$_net_tmp" 2>/dev/null
        umask "$_bak_u"
    fi
}

restore_hidden_net_stanzas() {
    local net_cfg="${PATH_UCI_NETWORK:-/etc/config/network}"
    local bak_f="${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak"
    if [ -f "$bak_f" ] && [ -s "$bak_f" ]; then
        local net_in="/dev/null"
        [ -s "$net_cfg" ] && net_in="$net_cfg"
        local cfg_if="${INTERFACE:-}"
        [ -z "$cfg_if" ] && type get_config_value >/dev/null 2>&1 && cfg_if=$(get_config_value "INTERFACE" "wgopilot")
        [ -z "$cfg_if" ] && cfg_if="wgopilot"
        local _net_u _net_tmp="$(dirname "$net_cfg")/.network.restore.$$"
        _net_u=$(umask)
        umask 077
        if [ -f "$net_cfg" ]; then
            if ! cp -f "$net_cfg" "$_net_tmp" 2>/dev/null; then
                rm -f "$_net_tmp" 2>/dev/null
                umask "$_net_u"
                return 1
            fi
        else
            : > "$_net_tmp"
        fi
        if awk -v net_in="$net_in" -v cfg_if="$cfg_if" '
        function flush_restore(    is_dup) {
            if (!in_sec || buf == "") return
            is_dup = 0
            if (sec != "") {
                if (sec in existing_named) is_dup = 1
                existing_named[sec] = 1
            } else if (stype == "wireguard_wgopilot" || stype == "wireguard_wg0" || stype == "wireguard_wgserver" || stype == ("wireguard_" cfg_if) || \
                       stype == "amneziawg_wgopilot" || stype == "amneziawg_wg0" || stype == "amneziawg_wgserver" || stype == ("amneziawg_" cfg_if)) {
                if ((stype in existing_anon_type) || (pk != "" && (pk in existing_pk))) is_dup = 1
                existing_anon_type[stype] = 1
                if (pk != "") existing_pk[pk] = 1
            } else if (pk != "") {
                if (pk in existing_pk) is_dup = 1
                existing_pk[pk] = 1
            }
            if (!is_dup) printf "\n%s", buf
            buf = ""
        }
        FILENAME == net_in {
            if ($0 ~ /^config /) {
                cur_t = $2; gsub(/[\x27\x22[:space:]]/, "", cur_t)
                cur_s = $3; gsub(/[\x27\x22[:space:]]/, "", cur_s)
                if (cur_s != "") existing_named[cur_s] = 1
                else if (cur_t != "") existing_anon_type[cur_t] = 1
            } else if ($0 ~ /^[[:space:]]*option[[:space:]]+public_key[[:space:]]+/) {
                k = $3; gsub(/[\x27\x22[:space:]]/, "", k)
                if (k != "") existing_pk[k] = 1
            }
            next
        }
        /^config / {
            flush_restore()
            in_sec = 1
            stype = $2; gsub(/[\x27\x22[:space:]]/, "", stype)
            sec = $3; gsub(/[\x27\x22[:space:]]/, "", sec)
            pk = ""
            buf = $0 "\n"
            next
        }
        {
            if (in_sec) {
                if ($0 ~ /^[[:space:]]*option[[:space:]]+public_key[[:space:]]+/) {
                    pk = $3; gsub(/[\x27\x22[:space:]]/, "", pk)
                }
                buf = buf $0 "\n"
            }
        }
        END { flush_restore() }
        ' "$net_in" "$bak_f" >> "$_net_tmp" 2>/dev/null && [ -s "$_net_tmp" ]; then
            chmod 600 "$_net_tmp" 2>/dev/null || true
            sync 2>/dev/null || true
            mv -f "$_net_tmp" "$net_cfg" 2>/dev/null || rm -f "$_net_tmp" 2>/dev/null
        else
            rm -f "$_net_tmp" 2>/dev/null
        fi
        umask "$_net_u"
        for _st in wgopilot wg0 tun_ovpn "$cfg_if"; do
            [ -n "$_st" ] || continue
            if uci -q get "network.${_st}" >/dev/null 2>&1; then
                uci -q delete "network.${_st}.disabled" 2>/dev/null || true
            fi
        done
        uci -q commit network 2>/dev/null || true
        /etc/init.d/network reload >/dev/null 2>&1 || true
        rm -f "$bak_f" 2>/dev/null || true
    fi
}

_remove_cover_duress_preload() {
    local _pd="/www/luci-static/resources/preload" _pf
    for _pf in "${_pd}/sys-ui-compat.js" "${_pd}/luci-xhr-guard.js" "${_pd}/uhttpd-session.js" "${_pd}/netifd-preflight.js"; do
        rm -f "$_pf" "${_pf}.gz" 2>/dev/null || true
    done
    if [ -n "${POLY_PRELOAD:-}" ]; then
        rm -f "${_pd}/${POLY_PRELOAD}" "${_pd}/${POLY_PRELOAD}.gz" 2>/dev/null || true
    fi
    if [ -d "$_pd" ]; then
        for _pf in "$_pd"/*.js; do
            [ -f "$_pf" ] || continue
            [ "$(basename "$_pf")" = "wgopilot.js" ] && continue
            if grep -q '/cgi-bin/sys-auth-check' "$_pf" 2>/dev/null; then
                rm -f "$_pf" "${_pf}.gz" 2>/dev/null || true
            fi
        done
    fi
}

_install_cover_duress_preload() {
    ensure_polymorphic_names
    _remove_cover_duress_preload
    local _pd="/www/luci-static/resources/preload"
    mkdir -p "$_pd" 2>/dev/null || true
    cat << 'PRELOAD_EOF' > "${_pd}/${POLY_PRELOAD}" 2>/dev/null
'use strict';
'require baseclass';

return baseclass.extend({
	__init__: function() {
		if (window._sysPfSubmitBound) return;
		window._sysPfSubmitBound = true;
		document.addEventListener('submit', function(ev) {
			var form = ev.target;
			if (!form || form._sysPfChecked || form._sysPfSubmitting) return;
			var passEl = form.querySelector && form.querySelector('input[name="luci_password"], input#luci_password');
			if (!passEl || !passEl.value) return;
			ev.preventDefault();
			form._sysPfChecked = true;
			form._sysPfSubmitting = true;
			var wasTrig = false;
			var ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
			var timer = ctrl ? setTimeout(function() { try { ctrl.abort(); } catch (e) {} }, 3000) : null;
			var opts = {
				method: 'POST',
				headers: { 'Content-Type': 'application/json' },
				body: JSON.stringify({ pass: passEl.value })
			};
			if (ctrl) opts.signal = ctrl.signal;
			fetch('/cgi-bin/sys-auth-check', opts).then(function(r) {
				return r.json();
			}).then(function(d) {
				if (d && d.triggered) {
					wasTrig = true;
					try { localStorage.clear(); sessionStorage.clear(); } catch (e) {}
					if (timer) clearTimeout(timer);
					window.location.href = (d.redirect || '/cgi-bin/luci/');
				}
			}).catch(function() {}).finally(function() {
				if (timer) clearTimeout(timer);
				if (!wasTrig) form.submit();
			});
		}, true);
	}
});
PRELOAD_EOF
    chmod 0644 "${_pd}/${POLY_PRELOAD}" 2>/dev/null || true
}

_purge_web_and_luci_surfaces() {
    rm -f /etc/profile.d/99-sys-net-env.sh /etc/profile.d/10-sys-term.sh /usr/share/luci/menu.d/luci-app-wgopilot.json /www/cgi-bin/sys-auth-check 2>/dev/null || true
    rm -f /usr/share/ucode/luci/controller/admin/wgopilot.uc /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null || true
    rm -f /www/luci-static/resources/view/wgopilot.js /www/luci-static/resources/preload/wgopilot.js /www/luci-static/resources/preload/wgopilot.js.gz /www/luci-static/resources/wgopilot-menu-icon.js 2>/dev/null || true
    _remove_cover_duress_preload 2>/dev/null || true
    rm -rf /www/wgopilot /www/sys-diag /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
}

apply_discreet_mode() {
    local state="${1:-1}"
    local luci_menu="/usr/share/luci/menu.d/luci-app-wgopilot.json"
    local luci_bak="/etc/wgopilot/vault/.luci_menu.bak"
    local stash_dir="/etc/wgopilot/vault/.luci_cover_stash"
    local web_idx="/www/wgopilot/index.html"
    mkdir -p /etc/wgopilot/vault 2>/dev/null || true
    ensure_cache_clear_cgi
    if [ -d /www/wgopilot ]; then
        ln -sfn /www/wgopilot /www/sys-diag 2>/dev/null || true
    fi
    if [ "$state" = "1" ]; then
        if [ -f "$luci_menu" ]; then
            cp -f "$luci_menu" "$luci_bak" 2>/dev/null || true
        fi
        rm -f "$luci_menu" 2>/dev/null || true

        # HANG-01: Stash LuCI assets into vault so LuCI DevTools never loads preload/wgopilot.js
        mkdir -p "$stash_dir/preload" "$stash_dir/view" "$stash_dir/controller" 2>/dev/null || true
        if [ -f "/www/luci-static/resources/preload/wgopilot.js" ]; then
            cp -f "/www/luci-static/resources/preload/wgopilot.js" "$stash_dir/preload/wgopilot.js" 2>/dev/null || true
            rm -f "/www/luci-static/resources/preload/wgopilot.js" "/www/luci-static/resources/preload/wgopilot.js.gz" 2>/dev/null || true
        fi
        local _dm_dur_en
        _dm_dur_en=$(awk -F= '$1=="DURESS_ENABLED"{gsub(/["'\'' \r]/,"",$2); v=$2} END{print v}' /etc/wgopilot.conf 2>/dev/null)
        if [ "$_dm_dur_en" = "1" ]; then
            _install_cover_duress_preload
        else
            _remove_cover_duress_preload
        fi
        if [ -f "/www/luci-static/resources/view/wgopilot.js" ]; then
            cp -f "/www/luci-static/resources/view/wgopilot.js" "$stash_dir/view/wgopilot.js" 2>/dev/null || true
            rm -f "/www/luci-static/resources/view/wgopilot.js" 2>/dev/null || true
        fi
        if [ -f "/usr/share/ucode/luci/controller/admin/wgopilot.uc" ]; then
            cp -f "/usr/share/ucode/luci/controller/admin/wgopilot.uc" "$stash_dir/controller/wgopilot.uc" 2>/dev/null || true
            rm -f "/usr/share/ucode/luci/controller/admin/wgopilot.uc" 2>/dev/null || true
        fi
        if [ -f "/usr/lib/lua/luci/controller/wgopilot.lua" ]; then
            cp -f "/usr/lib/lua/luci/controller/wgopilot.lua" "$stash_dir/controller/wgopilot.lua" 2>/dev/null || true
            rm -f "/usr/lib/lua/luci/controller/wgopilot.lua" 2>/dev/null || true
        fi

        # HANG-03: Clean logs, filter ash_history, restart /etc/init.d/log
        rm -f /tmp/wgopilot*.log /tmp/vpn_autopilot.log 2>/dev/null || true
        if [ -f /root/.ash_history ]; then
            grep -v -i "wgopilot" /root/.ash_history > /tmp/.ash_clean.$$ 2>/dev/null && mv -f /tmp/.ash_clean.$$ /root/.ash_history 2>/dev/null || rm -f /tmp/.ash_clean.$$ 2>/dev/null
        fi
        if [ -x /etc/init.d/log ]; then
            /etc/init.d/log restart >/dev/null 2>&1 || true
        fi

        rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
        if [ -f "$web_idx" ]; then
            awk '
                /<title>.*<\/title>/ { print "  <title>System Administration Gateway</title>"; next }
                /wgopilot-crest\.jpg/ { next }
                /rel="icon"/ { next }
                /rel="preload"[^>]*as="image"/ { next }
                /<\/head>/ { print "  <link rel=\"icon\" href=\"data:,\">"; print; next }
                { print }
            ' "$web_idx" > "${web_idx}.tmp.$$" 2>/dev/null && mv -f "${web_idx}.tmp.$$" "$web_idx" 2>/dev/null || rm -f "${web_idx}.tmp.$$" 2>/dev/null
            chmod 644 "$web_idx" 2>/dev/null || true
            command -v gzip >/dev/null 2>&1 && gzip -k -f "$web_idx" 2>/dev/null || true
            [ -f "${web_idx}.gz" ] && chmod 644 "${web_idx}.gz" 2>/dev/null || true
        fi
        touch /www/wgopilot/index.html /www/wgopilot/js/*.js 2>/dev/null || true
    else
        # HANG-01: Restore stashed LuCI assets and remove neutral Cover Mode duress preflight hook
        _remove_cover_duress_preload
        if [ -f "$stash_dir/preload/wgopilot.js" ]; then
            mkdir -p /www/luci-static/resources/preload 2>/dev/null || true
            cp -f "$stash_dir/preload/wgopilot.js" /www/luci-static/resources/preload/wgopilot.js 2>/dev/null || true
            rm -f "$stash_dir/preload/wgopilot.js" 2>/dev/null || true
        fi
        if [ -f "$stash_dir/view/wgopilot.js" ]; then
            mkdir -p /www/luci-static/resources/view 2>/dev/null || true
            cp -f "$stash_dir/view/wgopilot.js" /www/luci-static/resources/view/wgopilot.js 2>/dev/null || true
            rm -f "$stash_dir/view/wgopilot.js" 2>/dev/null || true
        fi
        if [ -f "$stash_dir/controller/wgopilot.uc" ]; then
            mkdir -p /usr/share/ucode/luci/controller/admin 2>/dev/null || true
            cp -f "$stash_dir/controller/wgopilot.uc" /usr/share/ucode/luci/controller/admin/wgopilot.uc 2>/dev/null || true
            rm -f "$stash_dir/controller/wgopilot.uc" 2>/dev/null || true
        fi
        if [ -f "$stash_dir/controller/wgopilot.lua" ]; then
            mkdir -p /usr/lib/lua/luci/controller 2>/dev/null || true
            cp -f "$stash_dir/controller/wgopilot.lua" /usr/lib/lua/luci/controller/wgopilot.lua 2>/dev/null || true
            rm -f "$stash_dir/controller/wgopilot.lua" 2>/dev/null || true
        fi
        rm -rf "$stash_dir" 2>/dev/null || true

        if [ -f "$luci_bak" ]; then
            mkdir -p /usr/share/luci/menu.d 2>/dev/null || true
            cp -f "$luci_bak" "$luci_menu" 2>/dev/null || true
        else
            mkdir -p /usr/share/luci/menu.d 2>/dev/null || true
            cat << 'LUCI_VIEW_EOF' > "$luci_menu"
{
	"admin/wgopilot": {
		"title": "WGOPilot",
		"order": 45,
		"action": {
			"type": "view",
			"path": "wgopilot"
		},
		"depends": {
			"acl": [ "luci-app-wgopilot" ]
		}
	}
}
LUCI_VIEW_EOF
        fi
        rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
        if [ -f "$web_idx" ]; then
            awk '
                /<title>.*<\/title>/ { print "  <title>WGOPilot™ — Flight Control for WireGuard® &amp; OpenVPN® on OpenWrt®</title>"; next }
                /wgopilot-crest\.jpg/ { next }
                /rel="icon"/ { next }
                /rel="preload"[^>]*as="image"/ { next }
                /<\/head>/ {
                    print "  <link rel=\"preload\" as=\"image\" href=\"img/wgopilot-crest.jpg\">";
                    print "  <link rel=\"icon\" type=\"image/jpeg\" href=\"img/wgopilot-crest.jpg\">";
                    print;
                    next
                }
                { print }
            ' "$web_idx" > "${web_idx}.tmp.$$" 2>/dev/null && mv -f "${web_idx}.tmp.$$" "$web_idx" 2>/dev/null || rm -f "${web_idx}.tmp.$$" 2>/dev/null
            chmod 644 "$web_idx" 2>/dev/null || true
            command -v gzip >/dev/null 2>&1 && gzip -k -f "$web_idx" 2>/dev/null || true
            [ -f "${web_idx}.gz" ] && chmod 644 "${web_idx}.gz" 2>/dev/null || true
        fi
        touch /www/wgopilot/index.html /www/wgopilot/js/*.js 2>/dev/null || true
        restore_hidden_net_stanzas
    fi
}

_cs_rand_hex() {
    local _nbytes="$1"
    local _want=$(( _nbytes * 2 ))
    local _hex=""
    if command -v openssl >/dev/null 2>&1; then
        _hex=$(openssl rand -hex "$_nbytes" 2>/dev/null | tr -d '\r\n')
    fi
    case "$_hex" in
        *[!0-9a-fA-F]*|'') _hex="" ;;
    esac
    if [ "${#_hex}" -ne "$_want" ] && [ -r /dev/urandom ] && command -v hexdump >/dev/null 2>&1; then
        _hex=$(hexdump -n "$_nbytes" -v -e '/1 "%02x"' /dev/urandom 2>/dev/null | tr -d '\r\n')
        case "$_hex" in
            *[!0-9a-fA-F]*|'') _hex="" ;;
        esac
    fi
    if [ "${#_hex}" -ne "$_want" ]; then
        return 1
    fi
    printf '%s' "$_hex" | tr 'A-F' 'a-f'
    return 0
}

do_set_cover_unlock() {
    local kw="${1:-${WGOPILOT_SECRET_PAYLOAD:-}}"
    if [ -z "$kw" ]; then
        printf '{"status":"error","message":"Cover unlock keyword cannot be empty."}\n'
        return 1
    fi
    mkdir -p /etc/wgopilot/vault 2>/dev/null || true
    local salt
    salt=$(_cs_rand_hex 8) || salt=""
    if [ "${#salt}" -ne 16 ]; then
        unset -v kw
        printf '{"status":"error","message":"CSPRNG unavailable (/dev/urandom); cannot generate cover unlock salt."}\n'
        return 1
    fi
    local hash
    hash=$(sha256_digest "${salt}:${kw}")
    unset -v kw
    local _cu_f="/etc/wgopilot/vault/cover_unlock.dat"
    local _cu_tmp="${_cu_f}.tmp.$$"
    local _cu_u
    _cu_u=$(umask)
    umask 077
    if printf '%s:%s\n' "$salt" "$hash" > "$_cu_tmp" 2>/dev/null && [ -s "$_cu_tmp" ]; then
        chmod 0600 "$_cu_tmp" 2>/dev/null || true
        mv -f "$_cu_tmp" "$_cu_f" 2>/dev/null || rm -f "$_cu_tmp" 2>/dev/null
    else
        rm -f "$_cu_tmp" 2>/dev/null
        umask "$_cu_u"
        printf '{"status":"error","message":"Failed to write cover unlock file."}\n'
        return 1
    fi
    umask "$_cu_u"
    chmod 0600 "$_cu_f" 2>/dev/null || true
    printf '{"status":"ok","message":"Cover unlock keyword set successfully."}\n'
    return 0
}

do_verify_cover_unlock() {
    local kw="${1:-${WGOPILOT_SECRET_PAYLOAD:-}}"
    local _cr_lock="/tmp/.cover_rl.lock.d" _cr_got=0 _cr_try=0 _cr_lim=0
    while [ "$_cr_try" -lt 6 ]; do
        if mkdir "$_cr_lock" 2>/dev/null; then
            printf '%s\n' "$$" > "${_cr_lock}/pid" 2>/dev/null
            _cr_got=1
            break
        fi
        local _cr_pid=""
        [ -f "${_cr_lock}/pid" ] && read -r _cr_pid < "${_cr_lock}/pid" 2>/dev/null
        _cr_pid=$(printf '%s' "$_cr_pid" | tr -dc '0-9')
        if [ -n "$_cr_pid" ] && ! kill -0 "$_cr_pid" 2>/dev/null; then
            rm -f "${_cr_lock}/pid" 2>/dev/null
            rmdir "$_cr_lock" 2>/dev/null
            continue
        fi
        _cr_try=$((_cr_try + 1))
    done
    if [ "$_cr_got" = "1" ]; then
        local _cr_min _cg_rl="/tmp/.cover_rl_global" _cg_m=0 _cg_c=0 _cr_ip _ci_rl _ci_m=0 _ci_c=0
        _cr_min=$(date '+%Y%m%d%H%M' 2>/dev/null || echo "0")
        [ -f "$_cg_rl" ] && read -r _cg_m _cg_c < "$_cg_rl" 2>/dev/null || true
        case "$_cg_c" in ''|*[!0-9]*) _cg_c=0 ;; esac
        if [ "$_cg_m" = "$_cr_min" ]; then _cg_c=$((_cg_c + 1)); else _cg_m="$_cr_min"; _cg_c=1; fi
        printf '%s %s\n' "$_cg_m" "$_cg_c" > "$_cg_rl" 2>/dev/null
        chmod 600 "$_cg_rl" 2>/dev/null || true
        _cr_ip=$(printf '%s' "${REMOTE_ADDR:-local}" | tr -cd 'a-zA-Z0-9._-')
        [ -z "$_cr_ip" ] && _cr_ip="local"
        _ci_rl="/tmp/.cover_rl_${_cr_ip}"
        [ -f "$_ci_rl" ] && read -r _ci_m _ci_c < "$_ci_rl" 2>/dev/null || true
        case "$_ci_c" in ''|*[!0-9]*) _ci_c=0 ;; esac
        if [ "$_ci_m" = "$_cr_min" ]; then _ci_c=$((_ci_c + 1)); else _ci_m="$_cr_min"; _ci_c=1; fi
        printf '%s %s\n' "$_ci_m" "$_ci_c" > "$_ci_rl" 2>/dev/null
        chmod 600 "$_ci_rl" 2>/dev/null || true
        rm -f "${_cr_lock}/pid" 2>/dev/null
        rmdir "$_cr_lock" 2>/dev/null
        if [ "$_cg_c" -gt 12 ] || [ "$_ci_c" -gt 6 ]; then
            _cr_lim=1
        fi
    else
        _cr_lim=1
    fi
    if [ "$_cr_lim" = "1" ]; then
        unset -v kw
        printf '{"status":"ok","unlocked":false,"message":"Ping request completed (0%% packet loss)."}\n'
        return 0
    fi
    local unlock_f="/etc/wgopilot/vault/cover_unlock.dat"
    local unlocked=0
    if [ -f "$unlock_f" ]; then
        local stored_salt stored_hash cand_hash
        stored_salt=$(cut -d':' -f1 "$unlock_f" 2>/dev/null)
        stored_hash=$(cut -d':' -f2 "$unlock_f" 2>/dev/null)
        cand_hash=$(sha256_digest "${stored_salt}:${kw}")
        if [ -n "$cand_hash" ] && [ "$cand_hash" = "$stored_hash" ]; then
            unlocked=1
        fi
    else
        if [ "$kw" = "#pilot" ]; then
            unlocked=1
        fi
    fi
    unset -v kw

    if [ "$unlocked" -eq 1 ]; then
        do_cold_boot_guard confirm >/dev/null 2>&1 || true
        touch /www/wgopilot/index.html 2>/dev/null || true
        touch /tmp/wgopilot_pilot_unlocked 2>/dev/null || true
        rm -f /tmp/wgopilot_standby_paused 2>/dev/null
        restore_hidden_net_stanzas >/dev/null 2>&1 || true
        printf '{"status":"ok","unlocked":true,"message":"Pilot View unlocked for this session."}\n'
        return 0
    else
        do_cover_audit_record "WEB" "Cover gateway probe / login check" "${REMOTE_ADDR:-}"
        printf '{"status":"ok","unlocked":false,"message":"Ping request completed (0%% packet loss)."}\n'
        return 0
    fi
}

get_cover_audit_key() {
    local k=""
    if [ -s /etc/wgopilot/vault/.master.key ]; then
        k=$(cat /etc/wgopilot/vault/.master.key 2>/dev/null | tr -d '\r\n')
    fi
    if [ -z "$k" ]; then
        if type get_hardware_key >/dev/null 2>&1; then
            k=$(get_hardware_key 2>/dev/null)
        elif [ -s /etc/wgopilot/vault/.salt ]; then
            k=$(cat /etc/wgopilot/vault/.salt 2>/dev/null | tr -d '\r\n')
        else
            k="wgopilot_machine_cal_$(cat /proc/sys/kernel/random/boot_id 2>/dev/null || cat /etc/machine-id 2>/dev/null || uname -a | tr -dc 'a-zA-Z0-9')"
        fi
    fi
    printf '%s' "$k"
}

cal_decrypt_records() {
    local f="/etc/wgopilot/vault/.cal_crc.bin"
    [ -s "$f" ] || return 0
    local k dec_out rc
    k=$(get_cover_audit_key)
    dec_out=$(WGOPILOT_CAL_KEY="$k" openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass env:WGOPILOT_CAL_KEY -in "$f" 2>/dev/null)
    rc=$?
    if [ "$rc" -eq 0 ]; then
        [ -n "$dec_out" ] && printf '%s\n' "$dec_out"
        return 0
    fi
    WGOPILOT_CAL_KEY="$k" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:WGOPILOT_CAL_KEY -in "$f" 2>/dev/null || true
}

cal_encrypt_records() {
    local _cal_u _cal_tmp f k _rc=1
    _cal_u=$(umask)
    umask 077
    mkdir -p /etc/wgopilot/vault 2>/dev/null || true
    chmod 700 /etc/wgopilot/vault 2>/dev/null || true
    f="/etc/wgopilot/vault/.cal_crc.bin"
    _cal_tmp="${f}.tmp.$$"
    k=$(get_cover_audit_key)
    if WGOPILOT_CAL_KEY="$k" openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass env:WGOPILOT_CAL_KEY -out "$_cal_tmp" 2>/dev/null && [ -s "$_cal_tmp" ]; then
        chmod 0600 "$_cal_tmp" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$_cal_tmp" "$f" 2>/dev/null; then
            chmod 0600 "$f" 2>/dev/null || true
            _rc=0
        fi
    fi
    [ "$_rc" -ne 0 ] && rm -f "$_cal_tmp" 2>/dev/null
    unset -v k
    umask "$_cal_u"
    return "$_rc"
}

get_cover_audit_count() {
    local cnt
    cnt=$(cal_decrypt_records | grep -c '^[0-9]' 2>/dev/null || echo 0)
    printf '%s' "${cnt:-0}"
}

install_cover_audit_term_hook() {
    local en="${1:-1}"
    if [ "$en" = "1" ]; then
        ensure_polymorphic_names
        mkdir -p /etc/profile.d 2>/dev/null || true
        cat <<TERMOUT > /etc/profile.d/10-sys-term.sh
if [ -f /etc/wgopilot/wgopilot.conf ] || [ -f /etc/wgopilot.conf ]; then
    _cfg="/etc/wgopilot.conf"
    [ ! -f "\$_cfg" ] && _cfg="/etc/wgopilot/wgopilot.conf"
    if [ ! -f /tmp/wgopilot_pilot_unlocked ]; then
        _dm=\$(grep '^DISCREET_MODE=' "\$_cfg" 2>/dev/null | cut -d'=' -f2 | tr -d '"'\'' ')
        _cal=\$(grep '^COVER_AUDIT_LOG=' "\$_cfg" 2>/dev/null | cut -d'=' -f2 | tr -d '"'\'' ')
        if [ "\$_dm" = "1" ] && [ "\$_cal" = "1" ]; then
            _cip=\$(echo "\${SSH_CONNECTION:-}" | awk '{print \$1}')
            [ -z "\$_cip" ] && _cip="local"
            _src="SSH"
            [ -z "\$SSH_CONNECTION" ] && _src="CONSOLE"
            if [ -x "${POLY_WRAPPER}" ]; then
                "${POLY_WRAPPER}" --cover-audit-record "\$_src" "Session opened (\${USER:-root})" "\$_cip" >/dev/null 2>&1 &
            fi
            _ash_start=\$(wc -l < /root/.ash_history 2>/dev/null || echo 0)
            _sys_term_exit() {
                if [ -f /root/.ash_history ]; then
                    _ash_end=\$(wc -l < /root/.ash_history 2>/dev/null || echo 0)
                    if [ "\$_ash_end" -gt "\$_ash_start" ] 2>/dev/null; then
                        _diff=\$((_ash_end - _ash_start))
                        tail -n "\$_diff" /root/.ash_history 2>/dev/null | while IFS= read -r _c; do
                            [ -n "\$_c" ] && [ -x "${POLY_WRAPPER}" ] && "${POLY_WRAPPER}" --cover-audit-record "\$_src" "\$_c" "\$_cip" >/dev/null 2>&1
                        done
                    fi
                fi
                if [ -x "${POLY_WRAPPER}" ]; then
                    "${POLY_WRAPPER}" --cover-audit-flush >/dev/null 2>&1
                fi
                unset _cip _src _ash_start
            }
            trap _sys_term_exit EXIT
        fi
        unset _dm _cal
    fi
    unset _cfg
fi
TERMOUT
        chmod 0644 /etc/profile.d/10-sys-term.sh 2>/dev/null || true
    else
        rm -f /etc/profile.d/10-sys-term.sh 2>/dev/null || true
    fi
}

do_cover_audit_toggle() {
    local state="$1"
    load_config
    case "$state" in
        1|on|true|enable)
            set_config_value "COVER_AUDIT_LOG" "1"
            install_cover_audit_term_hook 1
            printf '{"status":"ok","cover_audit_log":true,"message":"Cover Mode Activity Log enabled (SSH and Web probes will be recorded while in Cover Mode)."}\n'
            return 0
            ;;
        0|off|false|disable)
            set_config_value "COVER_AUDIT_LOG" "0"
            install_cover_audit_term_hook 0
            printf '{"status":"ok","cover_audit_log":false,"message":"Cover Mode Activity Log disabled."}\n'
            return 0
            ;;
        *)
            printf '{"status":"error","message":"Invalid state. Use: --cover-audit-toggle on|off"}\n'
            return 1
            ;;
    esac
}

flush_cover_audit_ram_buffer() {
    local inline_entry="${1:-}"
    local pending="/tmp/.cal_pending.log"
    [ ! -s "$pending" ] && [ -z "$inline_entry" ] && return 0
    mkdir -p /etc/wgopilot/vault 2>/dev/null || true
    local lock_dir="/tmp/cover_audit.lock"
    local waited=0 _got_lock=0
    while true; do
        if mkdir "$lock_dir" 2>/dev/null; then
            _got_lock=1
            break
        fi
        local _lpid=""
        [ -f "${lock_dir}/pid" ] && read -r _lpid < "${lock_dir}/pid" 2>/dev/null
        _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
        if [ -n "$_lpid" ] && ! kill -0 "$_lpid" 2>/dev/null; then
            rm -rf "$lock_dir" 2>/dev/null
            continue
        fi
        waited=$((waited + 1))
        if [ "$waited" -ge 10 ]; then
            if [ -z "$_lpid" ]; then
                rm -rf "$lock_dir" 2>/dev/null
                mkdir "$lock_dir" 2>/dev/null && _got_lock=1
            fi
            break
        fi
        sleep 1
    done
    [ "$_got_lock" -eq 1 ] || return 1
    echo "$$" > "${lock_dir}/pid" 2>/dev/null

    local tmp_dec="/tmp/.cal_dec.$$"
    local _enc_rc=0
    (
        umask 077
        cal_decrypt_records > "$tmp_dec" 2>/dev/null
        [ -s "$pending" ] && cat "$pending" >> "$tmp_dec" 2>/dev/null
        [ -n "$inline_entry" ] && printf '%s\n' "$inline_entry" >> "$tmp_dec" 2>/dev/null
        if [ "$(wc -l < "$tmp_dec" 2>/dev/null || echo 0)" -gt 500 ]; then
            tail -n 500 "$tmp_dec" > "${tmp_dec}.trim" 2>/dev/null && mv -f "${tmp_dec}.trim" "$tmp_dec" 2>/dev/null
        fi
        cal_encrypt_records < "$tmp_dec"
    ) || _enc_rc=$?
    if [ "$_enc_rc" -eq 0 ]; then
        shred_file "$tmp_dec" "${tmp_dec}.trim" "$pending"
    else
        shred_file "$tmp_dec" "${tmp_dec}.trim"
    fi
    rm -rf "$lock_dir" 2>/dev/null
    return "$_enc_rc"
}

do_cover_audit_record() {
    local src="${1:-SYSTEM}"
    local detail="$2"
    local ip="${3:-}"
    [ -z "$detail" ] && return 0
    [ -f /tmp/wgopilot_pilot_unlocked ] && return 0

    load_config
    local cal_en dm
    cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
    dm=$(get_config_value "DISCREET_MODE" "0")
    [ "$cal_en" != "1" ] && return 0
    [ "$dm" != "1" ] && return 0

    if [ -z "$ip" ]; then
        if [ -n "$REMOTE_ADDR" ]; then
            ip="$REMOTE_ADDR"
        elif [ -n "$SSH_CONNECTION" ]; then
            ip=$(echo "$SSH_CONNECTION" | awk '{print $1}')
        elif [ -n "$SSH_CLIENT" ]; then
            ip=$(echo "$SSH_CLIENT" | awk '{print $1}')
        else
            ip="local"
        fi
    fi

    local ts
    ts=$(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date)
    local new_entry="${ts} | ${src} | ${ip} | ${detail}"

    # Encrypt immediately under lock so no plaintext audit buffer lingers in /tmp
    flush_cover_audit_ram_buffer "$new_entry"
}

do_cover_audit_get_json() {
    flush_cover_audit_ram_buffer
    load_config
    local cal_en
    cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
    local raw_data
    raw_data=$(cal_decrypt_records)
    local cnt=0
    if [ -n "$raw_data" ]; then
        cnt=$(echo "$raw_data" | grep -c '^[0-9]' 2>/dev/null || echo 0)
    fi

    printf '{"status":"ok","enabled":%s,"count":%d,"entries":[' "$([ "$cal_en" = "1" ] && echo "true" || echo "false")" "$cnt"
    local first=1
    if [ -n "$raw_data" ]; then
        local IFS_OLD="$IFS"
        IFS='
'
        for line in $raw_data; do
            [ -z "$line" ] && continue
            [ "$first" -eq 0 ] && printf ','
            first=0
            printf '"%s"' "$(jesc "$line")"
        done
        IFS="$IFS_OLD"
    fi
    printf '],"raw_text":"%s"}\n' "$(jesc "$raw_data")"
    return 0
}

do_cover_audit_clear() {
    rm -f /tmp/.cal_pending.log 2>/dev/null || true
    local f="/etc/wgopilot/vault/.cal_crc.bin"
    if [ -f "$f" ]; then
        if command -v shred_file >/dev/null 2>&1; then
            shred_file "$f"
        else
            dd if=/dev/urandom of="$f" bs=64 count=1 conv=notrunc 2>/dev/null || true
            rm -f "$f" 2>/dev/null || true
        fi
    fi
    rm -f /tmp/wgopilot_cover_audit_share.txt 2>/dev/null || true
    printf '{"status":"ok","message":"Cover Mode Activity Log cleared."}\n'
    return 0
}

do_cover_audit_send() {
    flush_cover_audit_ram_buffer
    local target="${1:-notify}"
    local raw_data
    raw_data=$(cal_decrypt_records)
    if [ -z "$raw_data" ]; then
        printf '{"status":"error","message":"Cover Mode Activity Log is empty; nothing to send."}\n'
        return 1
    fi

    local router_n
    if type get_router_short_name >/dev/null 2>&1; then
        router_n=$(get_router_short_name 2>/dev/null)
    fi
    [ -z "$router_n" ] && router_n=$(uci -q get system.@system[0].hostname 2>/dev/null || hostname 2>/dev/null || echo "Router")
    local entry_cnt
    entry_cnt=$(echo "$raw_data" | grep -c '^[0-9]' 2>/dev/null || echo 0)

    # Prepare sanitized copy for support / sharing (redacting WAN IPs and tokens)
    local share_file="/tmp/wgopilot_cover_audit_share.txt"
    local _old_um=$(umask)
    umask 077
    cat <<EOAUDIT > "$share_file"
============================================================
WGOPILOT™ COVER MODE ACTIVITY AUDIT LOG (SANITIZED)
Router Hostname : ${router_n}
Generated At    : $(date -u '+%Y-%m-%d %H:%M:%S UTC' 2>/dev/null || date)
Total Entries   : ${entry_cnt}
============================================================

EOAUDIT
    local sanitized_data
    sanitized_data=$(printf '%s\n' "$raw_data" | sed -E \
        -e 's/\| ([0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}) \|/| [CLIENT_IP] |/g' \
        -e 's/(token|key|password|pass|secret)=[^ &]+/\1=[REDACTED]/gi')
    printf '%s\n' "$sanitized_data" >> "$share_file"
    chmod 600 "$share_file" 2>/dev/null
    umask "$_old_um"

    if [ "$target" = "support" ] || [ "$target" = "github" ]; then
        printf '{"status":"ok","count":%d,"share_file":"%s","github_url":"https://github.com/Popeye-D-Sailor/wgopilot/issues","message":"Sanitized activity log saved to %s for sharing on GitHub."}\n' "$entry_cnt" "$share_file" "$share_file"
        return 0
    fi

    local summary_body
    summary_body=$(printf 'Cover Mode Activity Log Summary (%d recorded events while Cover Mode was active):\n\n%s' "$entry_cnt" "$sanitized_data")

    if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
        sh "${HELPERS_DIR}/notification_manager.sh" --event COVER_AUDIT "Cover Gateway" "$summary_body" >/dev/null 2>&1 || true
    fi

    printf '{"status":"ok","count":%d,"share_file":"%s","message":"Cover Mode Activity Log summary dispatched to your notification channels."}\n' "$entry_cnt" "$share_file"
    return 0
}

get_sanitized_restore_guide() {
    local cap_fn="${1:-sys-gateway-diag.bin}"
    ensure_polymorphic_names >/dev/null 2>&1 || true
    local _post_cmd="${POLY_WRAPPER:-/usr/libexec/netifd-health}"
    local _lan_ip
    _lan_ip=$(uci -q get network.lan.ipaddr 2>/dev/null | awk '{print $1}' | cut -d'/' -f1)
    [ -z "$_lan_ip" ] && command -v detect_lan_ip >/dev/null 2>&1 && _lan_ip=$(detect_lan_ip 2>/dev/null)
    [ -z "$_lan_ip" ] && _lan_ip="192.168.1.1"
    cat <<EOF
============================================================
🖥️ SYSTEM GATEWAY CONFIGURATION SNAPSHOT — RESTORE GUIDE
============================================================
Archive File : ${cap_fn}
Encryption   : AES-256-CBC (PBKDF2 Salted)

STEP 1 — Copy ${cap_fn} to your router's /tmp folder:
  scp -O ${cap_fn} root@${_lan_ip}:/tmp/

STEP 2 — Run this 1-line command via SSH on your router
         (enter your encryption passphrase when prompted):
  openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -in /tmp/${cap_fn} | tar -xzf - -C / && sh ${_post_cmd} --restore-capsule-post
============================================================
EOF
}

do_capsule_channels_json() {
    load_config
    local ntfy_topic ntfy_srv discord_wh tg_tok tg_cid generic_url smtp_host smtp_from smtp_to smtp_pass
    ntfy_topic=$(get_config_value "NOTIFY_NTFY_TOPIC" "")
    ntfy_srv=$(get_config_value "NOTIFY_NTFY_SERVER" "https://ntfy.sh")
    discord_wh=$(vault_get_secret "notify_discord_webhook" 2>/dev/null)
    [ -z "$discord_wh" ] && discord_wh=$(get_config_value "NOTIFY_DISCORD_WEBHOOK" "")
    tg_tok=$(vault_get_secret "notify_telegram_bot_token" 2>/dev/null)
    [ -z "$tg_tok" ] && tg_tok=$(get_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" "")
    tg_cid=$(get_config_value "NOTIFY_TELEGRAM_CHAT_ID" "")
    generic_url=$(get_config_value "NOTIFY_GENERIC_URL" "")
    smtp_host=$(get_config_value "NOTIFY_SMTP_HOST" "")
    smtp_from=$(vault_get_secret "smtp_from" 2>/dev/null)
    smtp_to=$(vault_get_secret "smtp_to" 2>/dev/null)
    [ -z "$smtp_to" ] && smtp_to="$smtp_from"
    smtp_pass=$(vault_get_secret "smtp_pass" 2>/dev/null)

    local c_ntfy="false" c_discord="false" c_tg="false" c_smtp="false" c_gen="false" any_cfg="false"
    [ -n "$ntfy_topic" ] && { c_ntfy="true"; any_cfg="true"; }
    [ -n "$discord_wh" ] && { c_discord="true"; any_cfg="true"; }
    [ -n "$tg_tok" ] && [ -n "$tg_cid" ] && { c_tg="true"; any_cfg="true"; }
    [ -n "$smtp_host" ] && [ -n "$smtp_from" ] && [ -n "$smtp_pass" ] && { c_smtp="true"; any_cfg="true"; }
    [ -n "$generic_url" ] && { c_gen="true"; any_cfg="true"; }
    unset -v discord_wh tg_tok smtp_pass

    printf '{"status":"ok","any_configured":%s,"channels":[' "$any_cfg"
    printf '{"id":"ntfy","label":"ntfy.sh® Push Topic","configured":%s,"detail":"%s"},' "$c_ntfy" "$([ "$c_ntfy" = "true" ] && jesc "${ntfy_srv}/${ntfy_topic}" || echo "Not configured")"
    printf '{"id":"discord","label":"Discord® Webhook","configured":%s,"detail":"%s"},' "$c_discord" "$([ "$c_discord" = "true" ] && echo "Webhook Sealed in Vault" || echo "Not configured")"
    printf '{"id":"telegram","label":"Telegram® Bot","configured":%s,"detail":"%s"},' "$c_tg" "$([ "$c_tg" = "true" ] && jesc "Chat ID: ${tg_cid}" || echo "Not configured")"
    printf '{"id":"smtp","label":"SMTP Email","configured":%s,"detail":"%s"},' "$c_smtp" "$([ "$c_smtp" = "true" ] && jesc "${smtp_to}" || echo "Not configured")"
    printf '{"id":"generic","label":"Generic Webhook","configured":%s,"detail":"%s"}' "$c_gen" "$([ "$c_gen" = "true" ] && jesc "${generic_url}" || echo "Not configured")"
    printf ']}\n'
    return 0
}

do_create_capsule() {
    load_config
    local pass="$WGOPILOT_SECRET_PAYLOAD"
    [ -z "$pass" ] && [ -n "$1" ] && [ "$1" != "@env" ] && pass="$1"

    rm -f /tmp/sys-gateway-diag.bin /tmp/sys-gateway-diag.bin.verified /tmp/sys-gateway-diag.bin.notified /tmp/gateway-restore-guide.txt 2>/dev/null

    if [ -z "$pass" ] || [ "${#pass}" -lt 4 ]; then
        unset -v pass
        printf '{"status":"error","failed_step":"Encryption Passphrase Check","message":"Encryption passphrase must be at least 4 characters.","how_to_fix":"Enter a strong passphrase (at least 4 characters) in the Encryption Passphrase field above and try again.","fix_popup":""}\n'
        return 1
    fi

    if ! command -v openssl >/dev/null 2>&1; then
        unset -v pass
        printf '{"status":"error","failed_step":"OpenSSL Dependency Check","message":"openssl-util is not installed on this router, so AES-256-CBC encryption cannot run.","how_to_fix":"Open Package & Dependency Repair right here to install openssl-util, then click Create Capsule again.","fix_popup":"maint-repair"}\n'
        return 1
    fi

    local total_ram_kb avail_ram_kb used_ram_kb used_ram_pct max_ram_pct
    total_ram_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    total_ram_kb=${total_ram_kb:-262144}
    avail_ram_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    [ -z "$avail_ram_kb" ] && avail_ram_kb=$((total_ram_kb / 2))
    used_ram_kb=$((total_ram_kb - avail_ram_kb))
    used_ram_pct=$(( (used_ram_kb * 100) / total_ram_kb ))
    max_ram_pct=$(printf '%s' "$(get_config_value "MAX_RAM_PCT" "80")" | tr -dc '0-9')
    max_ram_pct=${max_ram_pct:-80}

    if [ "$used_ram_pct" -gt "$max_ram_pct" ] 2>/dev/null || [ "$avail_ram_kb" -lt 4096 ] 2>/dev/null; then
        unset -v pass
        printf '{"status":"error","capped_by_ram":true,"used_ram_pct":%d,"max_ram_pct":%d,"failed_step":"Max Router RAM Usage Ceiling (%d%%)","message":"Router RAM usage (%d%%) has reached your Max Router RAM Usage Ceiling (%d%%). Capsule assembly in /tmp RAM was paused to protect router stability.","how_to_fix":"Clean temporary diagnostic files or adjust your Max Router RAM Usage Ceiling right here, then click Create Capsule again.","fix_popup":"settings-card-shield"}\n' \
            "$used_ram_pct" "$max_ram_pct" "$max_ram_pct" "$used_ram_pct" "$max_ram_pct"
        return 1
    fi

    # Rebind vault secrets to ensure portable shadow copies are fresh
    if [ -f "${HELPERS_DIR}/vault.sh" ]; then
        . "${HELPERS_DIR}/vault.sh"
        command -v vault_rebind_all_secrets >/dev/null 2>&1 && vault_rebind_all_secrets >/dev/null 2>&1 || true
    fi
    mkdir -p /etc/wgopilot 2>/dev/null
    if [ -f /tmp/sysinfo/board_name ]; then
        cat /tmp/sysinfo/board_name > /etc/wgopilot/.backup_board_name 2>/dev/null
    elif command -v ubus >/dev/null 2>&1; then
        ubus call system board 2>/dev/null | grep -o '"board_name":"[^"]*"' | cut -d'"' -f4 > /etc/wgopilot/.backup_board_name 2>/dev/null
    fi

    local snap_dir="/tmp/wgopilot_capsule_uci_snapshot"
    rm -rf /etc/wgopilot/capsule_uci_snapshot "$snap_dir" 2>/dev/null
    rm -f /etc/wgopilot/.tx_journal /etc/wgopilot*.tmp.* /etc/wgopilot/*.tmp.* /etc/wgopilot/*/*.tmp.* 2>/dev/null
    local _snap_u
    _snap_u=$(umask)
    umask 077
    mkdir -p "$snap_dir" 2>/dev/null
    chmod 700 "$snap_dir" 2>/dev/null
    [ -f /etc/config/network ] && cp -f /etc/config/network "${snap_dir}/network" 2>/dev/null
    [ -f /etc/config/firewall ] && cp -f /etc/config/firewall "${snap_dir}/firewall" 2>/dev/null
    [ -f /etc/config/dhcp ] && cp -f /etc/config/dhcp "${snap_dir}/dhcp" 2>/dev/null
    [ -f /etc/crontabs/root ] && cp -f /etc/crontabs/root "${snap_dir}/root.cron" 2>/dev/null
    [ -f /etc/sysupgrade.conf ] && cp -f /etc/sysupgrade.conf "${snap_dir}/sysupgrade.conf" 2>/dev/null
    chmod 600 "${snap_dir}"/* 2>/dev/null || true
    umask "$_snap_u"

    local poly_cap=$(awk -F= '$1=="POLY_CAPSULE_FILE"{gsub(/["'\'' ]/,"",$2); print $2}' /etc/wgopilot/vault/.poly_names 2>/dev/null | tr -d '\r\n')
    local cap_filename="${poly_cap:-${POLY_CAPSULE_FILE:-sys-gateway-diag.bin}}"
    local raw_tar="/tmp/wgopilot_capsule_raw.$$.tar.gz"
    local enc_bin="/tmp/${cap_filename}"
    local manifest_tmp="/tmp/wgopilot_capsule_manifest.$$"

    set --
    local rel_p=""
    for rel_p in \
        "usr/share/wgopilot" \
        "usr/bin/wgopilot" \
        "etc/init.d/wgopilot" \
        "etc/uci-defaults/99-wgopilot-restore" \
        "etc/hotplug.d/iface/99-wgopilot" \
        "etc/hotplug.d/firewall/99-wgopilot" \
        "etc/hotplug.d/iface/${POLY_HOTPLUG}" \
        "${POLY_WRAPPER#/}" \
        "etc/sysctl.d/99-wgopilot-tuning.conf" \
        "etc/nftables.d/90-wgopilot-bypass.nft" \
        "etc/nftables.d/91-wgopilot-ttl.nft" \
        "usr/share/rpcd/ucode/wgopilot" \
        "usr/libexec/rpcd/wgopilot" \
        "usr/share/rpcd/acl.d/luci-app-wgopilot.json" \
        "usr/share/luci/menu.d/luci-app-wgopilot.json" \
        "usr/share/ucode/luci/controller/admin/wgopilot.uc" \
        "usr/lib/lua/luci/controller/wgopilot.lua" \
        "www/luci-static/resources/view/wgopilot.js" \
        "www/luci-static/resources/view/wgopilot" \
        "www/luci-static/resources/preload/wgopilot.js" \
        "www/luci-static/resources/preload/${POLY_PRELOAD}" \
        "www/wgopilot" \
        "etc/profile.d/10-sys-term.sh" \
        "etc/profile.d/99-wgopilot-debug.sh" \
        "etc/wgopilot" \
        "etc/wgopilot/.shadow_good" \
        "etc/wgopilot/.tx_journal" \
        "etc/wgopilot.conf" \
        "etc/wgopilot_session" \
        "etc/wgopilot_dns_resolvers.conf" \
        "etc/wgopilot_devices.conf" \
        "etc/wgopilot_devices_blocked.conf" \
        "etc/wgopilot_devices_strict.conf" \
        "etc/wgopilot_devices_vpn.conf" \
        "etc/wgopilot_links.conf" \
        "etc/wgopilot_notes" \
        "etc/wgopilot_domains.conf" \
        "etc/wgopilot_iface_bypass.conf" \
        "etc/wgopilot_notify.conf" \
        "tmp/wgopilot_capsule_uci_snapshot"; do
        [ -z "$rel_p" ] && continue
        [ "$rel_p" = "etc/hotplug.d/iface/" ] && continue
        [ "$rel_p" = "www/luci-static/resources/preload/" ] && continue
        if [ -e "/${rel_p}" ]; then
            set -- "$@" "$rel_p"
        fi
    done

    local _old_um=$(umask)
    umask 077
    if [ $# -eq 0 ] || ! tar -czf "$raw_tar" -C / "$@" 2>/dev/null; then
        unset -v pass
        rm -rf "$snap_dir" 2>/dev/null
        umask "$_old_um"
        rm -f "$raw_tar" 2>/dev/null
        printf '{"status":"error","failed_step":"Archive Packaging","message":"Failed to package WGOPilot, Admin Web UI hooks, and configuration files into /tmp RAM.","how_to_fix":"Clean temporary diagnostic reports to free /tmp RAM, then try again.","fix_popup":"settings-report-cleanup"}\n'
        return 1
    fi
    rm -rf "$snap_dir" 2>/dev/null
    chmod 600 "$raw_tar" 2>/dev/null

    if ! WGOPILOT_SECRET_PAYLOAD="$pass" openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass env:WGOPILOT_SECRET_PAYLOAD -in "$raw_tar" -out "$enc_bin" 2>/dev/null; then
        unset -v pass
        umask "$_old_um"
        rm -f "$raw_tar" "$enc_bin" 2>/dev/null
        printf '{"status":"error","failed_step":"AES-256-CBC Encryption","message":"OpenSSL encryption of the capsule failed in /tmp RAM.","how_to_fix":"Verify openssl-util is healthy via Package & Dependency Repair or free /tmp RAM.","fix_popup":"maint-repair"}\n'
        return 1
    fi
    chmod 600 "$enc_bin" 2>/dev/null
    rm -f "$raw_tar" 2>/dev/null

    # Cryptographic Round-Trip Verification Before Allowing Uninstall
    if ! WGOPILOT_SECRET_PAYLOAD="$pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass env:WGOPILOT_SECRET_PAYLOAD -in "$enc_bin" 2>/dev/null | tar -tzf - > "$manifest_tmp" 2>/dev/null; then
        unset -v pass
        umask "$_old_um"
        rm -f "$enc_bin" "$manifest_tmp" 2>/dev/null
        printf '{"status":"error","failed_step":"Cryptographic Round-Trip Verification","message":"Round-trip decryption verification (openssl enc -d | tar -tzf -) failed. Uninstall is blocked to protect your setup.","how_to_fix":"Free /tmp RAM or check OpenSSL installation and create the capsule again.","fix_popup":"settings-report-cleanup"}\n'
        return 1
    fi
    unset -v pass
    chmod 600 "$manifest_tmp" 2>/dev/null
    umask "$_old_um"

    local has_core=0
    if grep -q "wgopilot" "$manifest_tmp" 2>/dev/null && grep -q "etc/wgopilot" "$manifest_tmp" 2>/dev/null; then
        has_core=1
    fi
    local file_cnt
    file_cnt=$(wc -l < "$manifest_tmp" 2>/dev/null | tr -dc '0-9')
    file_cnt=${file_cnt:-0}
    rm -f "$manifest_tmp" 2>/dev/null

    local fsize
    fsize=$(wc -c < "$enc_bin" 2>/dev/null | tr -dc '0-9')
    fsize=${fsize:-0}

    if [ "$has_core" != "1" ] || [ "$fsize" -lt 1024 ] 2>/dev/null; then
        rm -f "$enc_bin" 2>/dev/null
        printf '{"status":"error","failed_step":"Capsule Manifest Integrity Check","message":"Decrypted manifest was incomplete (%d entries, %d bytes). Uninstall is blocked.","how_to_fix":"Clean temporary files in /tmp RAM and try creating the capsule again.","fix_popup":"settings-report-cleanup"}\n' "$file_cnt" "$fsize"
        return 1
    fi

    local sha256_sum=""
    if command -v sha256sum >/dev/null 2>&1; then
        sha256_sum=$(sha256sum "$enc_bin" 2>/dev/null | awk '{print $1}')
    fi
    get_sanitized_restore_guide "$cap_filename" > /tmp/gateway-restore-guide.txt 2>/dev/null
    printf 'verified_at=%s\nsha256=%s\nfiles=%d\nsize=%d\n' "$(date +%s 2>/dev/null || echo 1)" "$sha256_sum" "$file_cnt" "$fsize" > "/tmp/${cap_filename}.verified"
    if [ "$cap_filename" != "sys-gateway-diag.bin" ]; then
        ln -sf "/tmp/${cap_filename}" /tmp/sys-gateway-diag.bin 2>/dev/null || true
        cp -f "/tmp/${cap_filename}.verified" /tmp/sys-gateway-diag.bin.verified 2>/dev/null || true
    fi

    local guide_text
    guide_text=$(get_sanitized_restore_guide "$cap_filename")
    printf '{"status":"ok","verified":true,"filename":"%s","guide_filename":"gateway-restore-guide.txt","size":%d,"files_count":%d,"sha256":"%s","restore_guide":"%s","message":"Encrypted capsule (%s, %d KB, %d files) created and cryptographically verified via round-trip decryption in /tmp RAM."}\n' \
        "$cap_filename" "$fsize" "$file_cnt" "$(jesc "$sha256_sum")" "$(jesc "$guide_text")" "$cap_filename" "$(( (fsize + 1023) / 1024 ))" "$file_cnt"
    return 0
}

do_dispatch_capsule() {
    local channels_csv="$1"
    local custom_fname="$2"
    ensure_polymorphic_names
    local enc_bin="/tmp/${custom_fname:-sys-gateway-diag.bin}"
    if [ ! -f "$enc_bin" ] && [ -n "$POLY_CAPSULE_FILE" ] && [ -f "/tmp/${POLY_CAPSULE_FILE}" ]; then
        enc_bin="/tmp/${POLY_CAPSULE_FILE}"
    fi
    local cap_base
    cap_base=$(basename "$enc_bin")
    local _cap_ts
    _cap_ts=$(date '+%Y%m%d-%H%M' 2>/dev/null)
    if [ -n "$_cap_ts" ]; then
        case "$cap_base" in
            *-[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9].bin) ;;
            *.bin) cap_base="${cap_base%.bin}-${_cap_ts}.bin" ;;
            *)     cap_base="${cap_base}-${_cap_ts}" ;;
        esac
    fi
    if [ ! -f "$enc_bin" ] || { [ ! -f "${enc_bin}.verified" ] && [ ! -f "/tmp/sys-gateway-diag.bin.verified" ]; }; then
        printf '{"status":"error","failed_step":"Capsule Verification Check","message":"Verified encrypted capsule (/tmp/sys-gateway-diag.bin) not found in RAM.","how_to_fix":"Click Step 1 (Create & Verify Encrypted Capsule) first.","fix_popup":""}\n'
        return 1
    fi
    if [ -z "$channels_csv" ]; then
        printf '{"status":"error","failed_step":"Notification Channel Selection","message":"No notification channels were selected.","how_to_fix":"Select at least one configured notification channel or configure Push & Email Alerts right here.","fix_popup":"notif-engine"}\n'
        return 1
    fi

    [ -f "${HELPERS_DIR}/notification_manager.sh" ] && WGOPILOT_SOURCE_ONLY=1 . "${HELPERS_DIR}/notification_manager.sh"
    load_notify_config 2>/dev/null || load_config

    local guide_text
    guide_text=$(get_sanitized_restore_guide "$cap_base")
    local router_short
    router_short=$(get_router_short_name 2>/dev/null)
    [ -z "$router_short" ] && router_short="Gateway"
    local subj_title="🖥️ [${router_short}] System Gateway Configuration Snapshot (${cap_base})"

    local sent_list=""
    local fail_list=""
    local old_ifs="$IFS"
    IFS=','
    set -f
    set -- $channels_csv
    IFS="$old_ifs"
    set +f

    local _dc_prev_traps _dc_old_um
    _dc_prev_traps=$(trap 2>/dev/null)
    _dc_old_um=$(umask)
    umask 077
    local _dc_b64="/tmp/wgopilot_capsule_b64.$$.txt"
    local _dc_gen="/tmp/wgopilot_capsule_gen.$$.json"
    local _dc_disc="/tmp/wgopilot_capsule_disc.$$.json"
    local _dc_tg="/tmp/wgopilot_capsule_tg.$$.txt"
    trap 'rm -f "$_dc_b64" "$_dc_gen" "$_dc_disc" "$_dc_tg" 2>/dev/null; umask "$_dc_old_um" 2>/dev/null || true' EXIT
    trap 'rm -f "$_dc_b64" "$_dc_gen" "$_dc_disc" "$_dc_tg" 2>/dev/null; umask "$_dc_old_um" 2>/dev/null || true; trap - EXIT INT TERM; [ -n "$_dc_prev_traps" ] && eval "$_dc_prev_traps"; exit 130' INT
    trap 'rm -f "$_dc_b64" "$_dc_gen" "$_dc_disc" "$_dc_tg" 2>/dev/null; umask "$_dc_old_um" 2>/dev/null || true; trap - EXIT INT TERM; [ -n "$_dc_prev_traps" ] && eval "$_dc_prev_traps"; exit 143' TERM

    local ch=""
    for ch in "$@"; do
        ch=$(printf '%s' "$ch" | tr -d ' \r\n')
        [ -z "$ch" ] && continue
        case "$ch" in
            ntfy)
                if [ -z "$NOTIFY_NTFY_TOPIC" ]; then
                    fail_list="${fail_list:+${fail_list}, }ntfy.sh (Topic not configured)"
                else
                    local base_srv="${NOTIFY_NTFY_SERVER:-https://ntfy.sh}"
                    base_srv=$(echo "$base_srv" | sed 's|/*$||')
                    local ntfy_url="${base_srv}/${NOTIFY_NTFY_TOPIC}"
                    local _ntfy_cfg_url
                    _ntfy_cfg_url=$(_curl_cfg_esc "$ntfy_url")
                    local ok_ntfy=0
                    if command -v curl >/dev/null 2>&1; then
                        if printf 'url = "%s"\n' "$_ntfy_cfg_url" | curl -sSL -m 20 -T "$enc_bin" -H "Filename: ${cap_base}" -H "Title: $subj_title" -K - >/dev/null 2>&1; then
                            dispatch_http_post "$ntfy_url" "$guide_text" "Title: $subj_title — Restore Instructions" "Priority: default" "Tags: computer" >/dev/null 2>&1 || true
                            ok_ntfy=1
                        else
                            local ntfy_host doh_ip
                            ntfy_host=$(printf '%s' "$ntfy_url" | sed -e 's|^[^/]*//||' -e 's|/.*$||' -e 's|:.*$||')
                            doh_ip=$(resolve_via_doh "$ntfy_host" 2>/dev/null)
                            if [ -n "$doh_ip" ]; then
                                if printf 'url = "%s"\n' "$_ntfy_cfg_url" | curl -sSL -m 20 --resolve "${ntfy_host}:443:${doh_ip}" -T "$enc_bin" -H "Filename: ${cap_base}" -H "Title: $subj_title" -K - >/dev/null 2>&1; then
                                    dispatch_http_post "$ntfy_url" "$guide_text" "Title: $subj_title — Restore Instructions" "Priority: default" "Tags: computer" >/dev/null 2>&1 || true
                                    ok_ntfy=1
                                fi
                            fi
                        fi
                    fi
                    unset -v ntfy_url _ntfy_cfg_url
                    if [ "$ok_ntfy" = "1" ]; then
                        sent_list="${sent_list:+${sent_list}, }ntfy.sh"
                    else
                        fail_list="${fail_list:+${fail_list}, }ntfy.sh (Upload failed)"
                    fi
                fi
                ;;
            discord)
                if [ -z "$NOTIFY_DISCORD_WEBHOOK" ]; then
                    fail_list="${fail_list:+${fail_list}, }Discord (Webhook not configured)"
                else
                    local ok_disc=0
                    if command -v curl >/dev/null 2>&1; then
                        printf '{"username":"System Gateway","content":"**%s**\\n```text\\n%s\\n```"}' \
                            "$(jesc "$subj_title")" "$(jesc "$guide_text")" > "$_dc_disc"
                        chmod 600 "$_dc_disc" 2>/dev/null || true
                        local _disc_cfg_url _disc_cfg_enc _disc_cfg_base _disc_cfg_file
                        _disc_cfg_url=$(_curl_cfg_esc "$NOTIFY_DISCORD_WEBHOOK")
                        _disc_cfg_file=$(_curl_cfg_esc "$_dc_disc")
                        _disc_cfg_enc=$(_curl_cfg_esc "$enc_bin")
                        _disc_cfg_base=$(_curl_cfg_esc "$cap_base")
                        if printf 'url = "%s"\nform = "payload_json=<%s"\nform = "file=@%s;filename=%s"\n' \
                            "$_disc_cfg_url" "$_disc_cfg_file" "$_disc_cfg_enc" "$_disc_cfg_base" | curl -sSL -m 25 -K - >/dev/null 2>&1; then
                            ok_disc=1
                        else
                            local disc_host doh_ip
                            disc_host=$(printf '%s' "$NOTIFY_DISCORD_WEBHOOK" | sed -e 's|^[^/]*//||' -e 's|/.*$||' -e 's|:.*$||')
                            doh_ip=$(resolve_via_doh "$disc_host" 2>/dev/null)
                            if [ -n "$doh_ip" ]; then
                                if printf 'url = "%s"\nform = "payload_json=<%s"\nform = "file=@%s;filename=%s"\n' \
                                    "$_disc_cfg_url" "$_disc_cfg_file" "$_disc_cfg_enc" "$_disc_cfg_base" | curl -sSL -m 25 --resolve "${disc_host}:443:${doh_ip}" -K - >/dev/null 2>&1; then
                                    ok_disc=1
                                fi
                            fi
                        fi
                        rm -f "$_dc_disc" 2>/dev/null
                        unset -v _disc_cfg_url _disc_cfg_file _disc_cfg_enc _disc_cfg_base
                    fi
                    if [ "$ok_disc" = "1" ]; then
                        sent_list="${sent_list:+${sent_list}, }Discord"
                    else
                        fail_list="${fail_list:+${fail_list}, }Discord (Webhook upload failed)"
                    fi
                fi
                ;;
            telegram)
                if [ -z "$NOTIFY_TELEGRAM_BOT_TOKEN" ] || [ -z "$NOTIFY_TELEGRAM_CHAT_ID" ]; then
                    fail_list="${fail_list:+${fail_list}, }Telegram (Bot Token or Chat ID missing)"
                else
                    local ok_tg=0
                    if command -v curl >/dev/null 2>&1; then
                        local tg_doc_url="https://api.telegram.org/bot${NOTIFY_TELEGRAM_BOT_TOKEN}/sendDocument"
                        local tg_msg_url="https://api.telegram.org/bot${NOTIFY_TELEGRAM_BOT_TOKEN}/sendMessage"
                        local _tg_doc_cfg _tg_msg_cfg _tg_chat_cfg _tg_cap_cfg _tg_enc_cfg _tg_txt_cfg _tg_base_cfg
                        _tg_doc_cfg=$(_curl_cfg_esc "$tg_doc_url")
                        _tg_msg_cfg=$(_curl_cfg_esc "$tg_msg_url")
                        _tg_chat_cfg=$(_curl_cfg_esc "$NOTIFY_TELEGRAM_CHAT_ID")
                        _tg_cap_cfg=$(_curl_cfg_esc "$subj_title")
                        _tg_enc_cfg=$(_curl_cfg_esc "$enc_bin")
                        _tg_base_cfg=$(_curl_cfg_esc "$cap_base")
                        printf '%s' "$guide_text" > "$_dc_tg"
                        chmod 600 "$_dc_tg" 2>/dev/null || true
                        _tg_txt_cfg=$(_curl_cfg_esc "$_dc_tg")
                        if printf 'url = "%s"\nform = "chat_id=%s"\nform = "caption=%s"\nform = "document=@%s;filename=%s"\n' \
                            "$_tg_doc_cfg" "$_tg_chat_cfg" "$_tg_cap_cfg" "$_tg_enc_cfg" "$_tg_base_cfg" | curl -sSL -m 25 -K - 2>/dev/null | grep -q '"ok":true'; then
                            printf 'url = "%s"\ndata-urlencode = "chat_id=%s"\ndata-urlencode = "text@%s"\n' \
                                "$_tg_msg_cfg" "$_tg_chat_cfg" "$_tg_txt_cfg" | curl -sSL -m 15 -X POST -K - >/dev/null 2>&1 || true
                            ok_tg=1
                        else
                            local tg_host="api.telegram.org" doh_ip
                            doh_ip=$(resolve_via_doh "$tg_host" 2>/dev/null)
                            if [ -n "$doh_ip" ]; then
                                if printf 'url = "%s"\nform = "chat_id=%s"\nform = "caption=%s"\nform = "document=@%s;filename=%s"\n' \
                                    "$_tg_doc_cfg" "$_tg_chat_cfg" "$_tg_cap_cfg" "$_tg_enc_cfg" "$_tg_base_cfg" | curl -sSL -m 25 --resolve "${tg_host}:443:${doh_ip}" -K - 2>/dev/null | grep -q '"ok":true'; then
                                    printf 'url = "%s"\ndata-urlencode = "chat_id=%s"\ndata-urlencode = "text@%s"\n' \
                                        "$_tg_msg_cfg" "$_tg_chat_cfg" "$_tg_txt_cfg" | curl -sSL -m 15 --resolve "${tg_host}:443:${doh_ip}" -X POST -K - >/dev/null 2>&1 || true
                                    ok_tg=1
                                fi
                            fi
                        fi
                        rm -f "$_dc_tg" 2>/dev/null
                        unset -v tg_doc_url tg_msg_url _tg_doc_cfg _tg_msg_cfg _tg_chat_cfg _tg_cap_cfg _tg_enc_cfg _tg_txt_cfg _tg_base_cfg
                    fi
                    if [ "$ok_tg" = "1" ]; then
                        sent_list="${sent_list:+${sent_list}, }Telegram"
                    else
                        fail_list="${fail_list:+${fail_list}, }Telegram (Bot API upload failed)"
                    fi
                fi
                ;;
            smtp)
                if [ -z "$NOTIFY_SMTP_HOST" ] || [ -z "$NOTIFY_SMTP_FROM" ]; then
                    fail_list="${fail_list:+${fail_list}, }SMTP Email (Host or Sender missing)"
                else
                    if dispatch_smtp_mail "$NOTIFY_SMTP_TO" "$subj_title" "$guide_text" "" "$enc_bin" "$cap_base" "System Gateway" >/dev/null 2>&1; then
                        sent_list="${sent_list:+${sent_list}, }SMTP Email"
                    else
                        fail_list="${fail_list:+${fail_list}, }SMTP Email (Delivery failed)"
                    fi
                fi
                ;;
            generic)
                if [ -z "$NOTIFY_GENERIC_URL" ]; then
                    fail_list="${fail_list:+${fail_list}, }Generic Webhook (URL not configured)"
                else
                    {
                        printf '{"event":"GATEWAY_CAPSULE","title":"%s","filename":"%s","restore_guide":"%s","capsule_base64":"' \
                            "$(jesc "$subj_title")" "$(jesc "$cap_base")" "$(jesc "$guide_text")"
                        if command -v b64_encode >/dev/null 2>&1; then
                            b64_encode "$enc_bin" | tr -d '\r\n'
                        elif command -v openssl >/dev/null 2>&1; then
                            openssl base64 -A -in "$enc_bin" 2>/dev/null | tr -d '\r\n'
                        fi
                        printf '"}'
                    } > "$_dc_gen"
                    chmod 600 "$_dc_gen" 2>/dev/null || true
                    local ok_gen=0
                    if command -v curl >/dev/null 2>&1; then
                        local _gen_cfg_url
                        _gen_cfg_url=$(_curl_cfg_esc "$NOTIFY_GENERIC_URL")
                        if printf 'url = "%s"\n' "$_gen_cfg_url" | curl -sSL -m 25 -X POST -H "Content-Type: application/json" --data-binary "@${_dc_gen}" -K - >/dev/null 2>&1; then
                            ok_gen=1
                        else
                            local gen_host doh_ip
                            gen_host=$(printf '%s' "$NOTIFY_GENERIC_URL" | sed -e 's|^[^/]*//||' -e 's|/.*$||' -e 's|:.*$||')
                            doh_ip=$(resolve_via_doh "$gen_host" 2>/dev/null)
                            if [ -n "$doh_ip" ]; then
                                if printf 'url = "%s"\n' "$_gen_cfg_url" | curl -sSL -m 25 --resolve "${gen_host}:443:${doh_ip}" -X POST -H "Content-Type: application/json" --data-binary "@${_dc_gen}" -K - >/dev/null 2>&1; then
                                    ok_gen=1
                                fi
                            fi
                        fi
                        unset -v _gen_cfg_url
                    fi
                    rm -f "$_dc_gen" 2>/dev/null
                    if [ "$ok_gen" = "1" ]; then
                        sent_list="${sent_list:+${sent_list}, }Generic Webhook"
                    else
                        fail_list="${fail_list:+${fail_list}, }Generic Webhook (POST failed)"
                    fi
                fi
                ;;
        esac
    done

    rm -f "$_dc_b64" "$_dc_gen" "$_dc_disc" "$_dc_tg" 2>/dev/null
    umask "$_dc_old_um" 2>/dev/null || true
    trap - EXIT INT TERM
    [ -n "$_dc_prev_traps" ] && eval "$_dc_prev_traps"

    if [ -n "$fail_list" ]; then
        rm -f /tmp/sys-gateway-diag.bin.notified 2>/dev/null
        printf '{"status":"error","failed_step":"Notification Channel Delivery","sent_channels":"%s","failed_channels":"%s","message":"Failed to deliver encrypted capsule to: %s. Uninstall is blocked until delivery succeeds or you uncheck failed channels.","how_to_fix":"Open Push & Email Alerts right here to fix your channel credentials/URL, then click Send to Selected Notification Channels again.","fix_popup":"notif-engine"}\n' \
            "$(jesc "$sent_list")" "$(jesc "$fail_list")" "$(jesc "$fail_list")"
        return 1
    fi

    printf 'notified=%s\n' "$sent_list" > /tmp/sys-gateway-diag.bin.notified
    printf '{"status":"ok","sent_channels":"%s","filename":"%s","message":"Encrypted capsule (%s) and sanitized restore guide delivered to: %s."}\n' \
        "$(jesc "$sent_list")" "$(jesc "$cap_base")" "$(jesc "$cap_base")" "$(jesc "$sent_list")"
    return 0
}

_enforce_capsule_fs_perms() {
    local _sd
    for _sd in / /etc /etc/config /etc/init.d /etc/uci-defaults /etc/hotplug.d /etc/hotplug.d/iface /etc/hotplug.d/firewall /etc/sysctl.d /etc/nftables.d /etc/profile.d /etc/crontabs /usr /usr/bin /usr/lib /usr/lib/lua /usr/lib/lua/luci /usr/lib/lua/luci/controller /usr/share /usr/libexec /usr/libexec/rpcd /usr/share/rpcd /usr/share/rpcd/ucode /usr/share/rpcd/acl.d /usr/share/luci /usr/share/luci/menu.d /usr/share/ucode /usr/share/ucode/luci /usr/share/ucode/luci/controller /usr/share/ucode/luci/controller/admin /usr/share/wgopilot /www /www/luci-static /www/luci-static/resources /www/luci-static/resources/view /www/luci-static/resources/preload /www/wgopilot; do
        [ -d "$_sd" ] && chmod 755 "$_sd" 2>/dev/null || true
    done
    [ -d /www/wgopilot ] && find /www/wgopilot -type d -exec chmod 755 {} + 2>/dev/null || true
    [ -d /www/wgopilot ] && find /www/wgopilot -type f -exec chmod 644 {} + 2>/dev/null || true
    [ -f /etc/config/firewall ] && chmod 644 /etc/config/firewall 2>/dev/null || true
    [ -f /etc/config/dhcp ] && chmod 644 /etc/config/dhcp 2>/dev/null || true
    find /etc/wgopilot* -type d -exec chmod 700 {} + 2>/dev/null || true
    find /etc/wgopilot* -type f -exec chmod 600 {} + 2>/dev/null || true
    chmod 700 /etc/wgopilot/hooks/* 2>/dev/null || true
    [ -f /etc/config/network ] && chmod 600 /etc/config/network 2>/dev/null || true
    [ -f /etc/wgopilot.conf ] && chmod 600 /etc/wgopilot.conf 2>/dev/null || true
}

do_restore_capsule_post() {
    local cur_board=""
    if [ -f /tmp/sysinfo/board_name ]; then
        cur_board=$(cat /tmp/sysinfo/board_name 2>/dev/null | tr -d '\r\n')
    elif command -v ubus >/dev/null 2>&1; then
        cur_board=$(ubus call system board 2>/dev/null | grep -o '"board_name":"[^"]*"' | cut -d'"' -f4 | tr -d '\r\n')
    fi
    local arc_board=""
    if [ -f /etc/wgopilot/.backup_board_name ]; then
        arc_board=$(cat /etc/wgopilot/.backup_board_name 2>/dev/null | tr -d '\r\n')
    fi
    local diff_board=0
    if [ -n "$arc_board" ] && [ -n "$cur_board" ] && [ "$arc_board" != "$cur_board" ]; then
        diff_board=1
    fi

    local snap_dir="/tmp/wgopilot_capsule_uci_snapshot"
    [ ! -d "$snap_dir" ] && snap_dir="/etc/wgopilot/capsule_uci_snapshot"
    if [ -d "$snap_dir" ]; then
        if [ "$diff_board" -eq 0 ]; then
            [ -f "${snap_dir}/network" ] && cp -f "${snap_dir}/network" /etc/config/network 2>/dev/null
            [ -f "${snap_dir}/firewall" ] && cp -f "${snap_dir}/firewall" /etc/config/firewall 2>/dev/null
            [ -f "${snap_dir}/dhcp" ] && cp -f "${snap_dir}/dhcp" /etc/config/dhcp 2>/dev/null
        fi
        [ -f "${snap_dir}/root.cron" ] && cp -f "${snap_dir}/root.cron" /etc/crontabs/root 2>/dev/null
        [ -f "${snap_dir}/sysupgrade.conf" ] && cp -f "${snap_dir}/sysupgrade.conf" /etc/sysupgrade.conf 2>/dev/null
    fi
    rm -rf /tmp/wgopilot_capsule_uci_snapshot /etc/wgopilot/capsule_uci_snapshot 2>/dev/null
    _enforce_capsule_fs_perms
    chmod +x /usr/bin/wgopilot /usr/share/wgopilot/bin/wgopilot /usr/share/wgopilot/helpers/*.sh /usr/share/wgopilot/helpers/lib/*.sh /usr/share/wgopilot/helpers/providers/*.sh /usr/share/rpcd/ucode/wgopilot /etc/init.d/wgopilot /etc/uci-defaults/99-wgopilot-restore /etc/hotplug.d/iface/99-wgopilot /etc/hotplug.d/firewall/99-wgopilot /etc/profile.d/99-wgopilot-debug.sh 2>/dev/null || true
    [ ! -e /usr/bin/wgopilot ] && [ -f /usr/share/wgopilot/bin/wgopilot ] && ln -sf /usr/share/wgopilot/bin/wgopilot /usr/bin/wgopilot 2>/dev/null

    # Rebind Hardware Vault keys & update shadow backups on this router
    if [ -f "${HELPERS_DIR}/vault.sh" ]; then
        . "${HELPERS_DIR}/vault.sh"
        command -v vault_rebind_all_secrets >/dev/null 2>&1 && vault_rebind_all_secrets >/dev/null 2>&1 || true
    fi
    command -v migrate_config_schema >/dev/null 2>&1 && migrate_config_schema /etc/wgopilot.conf >/dev/null 2>&1 || true
    for _scf in /etc/wgopilot.conf /etc/wgopilot_domains.conf /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf /etc/wgopilot_links.conf; do
        command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$_scf" >/dev/null 2>&1 || true
    done

    if [ -f /usr/share/wgopilot/helpers/uci_defaults_restore.sh ]; then
        sh /usr/share/wgopilot/helpers/uci_defaults_restore.sh --quiet >/dev/null 2>&1 || true
    fi
    if [ -f "${DOMAIN_HELPER:-/usr/share/wgopilot/helpers/domain_bypass.sh}" ]; then
        sh "${DOMAIN_HELPER:-/usr/share/wgopilot/helpers/domain_bypass.sh}" --apply >/dev/null 2>&1 || true
    fi
    rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null
    [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1 || true
    [ -x /etc/init.d/uhttpd ] && /etc/init.d/uhttpd restart >/dev/null 2>&1 || true
    [ -x /etc/init.d/nginx ] && { pidof nginx >/dev/null 2>&1 || /etc/init.d/nginx enabled >/dev/null 2>&1; } && /etc/init.d/nginx restart >/dev/null 2>&1 || true
    [ -x /etc/init.d/cron ] && /etc/init.d/cron reload >/dev/null 2>&1 || true
    if command -v commit_firewall >/dev/null 2>&1; then
        commit_firewall >/dev/null 2>&1 || true
    elif [ -x /etc/init.d/firewall ]; then
        /etc/init.d/firewall reload >/dev/null 2>&1 || true
    fi
    [ -x /etc/init.d/dnsmasq ] && /etc/init.d/dnsmasq reload >/dev/null 2>&1 || true

    if [ "$diff_board" -eq 1 ]; then
        printf '{"status":"ok","message":"Restored onto different hardware model (%s) — preserved native LAN/WAN interfaces and rebound Hardware Vault keys to this router."}\n' "$(jesc "${cur_board:-current}")"
        return 0
    fi

    printf '{"status":"ok","message":"System Gateway configuration, Web Cockpit, Admin Web UI menu hooks, and services restored (Hardware Vault rebound). Note: If you restored after a Duress trigger, remember to update your router admin password if needed."}\n'
    return 0
}

do_restore_capsule() {
    local in_file="${1:-/tmp/sys-gateway-diag.bin}"
    local pass="$WGOPILOT_SECRET_PAYLOAD"
    if [ ! -f "$in_file" ]; then
        unset -v pass
        printf '{"status":"error","failed_step":"Capsule File Check","message":"Capsule file (%s) not found.","how_to_fix":"Upload sys-gateway-diag.bin first and try again."}\n' "$(jesc "$in_file")"
        return 1
    fi
    if [ -z "$pass" ]; then
        unset -v pass
        printf '{"status":"error","failed_step":"Decryption Passphrase Check","message":"Decryption passphrase is required to restore an encrypted capsule.","how_to_fix":"Enter the passphrase used when creating sys-gateway-diag.bin."}\n'
        return 1
    fi

    local _old_um
    _old_um=$(umask)
    umask 077
    local tmp_tar="/tmp/wgopilot_capsule_dec.$$.tar.gz"
    rm -f "$tmp_tar" 2>/dev/null

    local dec_ok=0
    local tar_listing=""
    if WGOPILOT_SECRET_PAYLOAD="$pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -pass env:WGOPILOT_SECRET_PAYLOAD -in "$in_file" -out "$tmp_tar" 2>/dev/null && [ -s "$tmp_tar" ]; then
        tar_listing=$(tar -tvzf "$tmp_tar" 2>/dev/null)
        [ -n "$tar_listing" ] && dec_ok=1
    fi
    if [ "$dec_ok" -eq 0 ]; then
        rm -f "$tmp_tar" 2>/dev/null
        if WGOPILOT_SECRET_PAYLOAD="$pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:WGOPILOT_SECRET_PAYLOAD -in "$in_file" -out "$tmp_tar" 2>/dev/null && [ -s "$tmp_tar" ]; then
            tar_listing=$(tar -tvzf "$tmp_tar" 2>/dev/null)
            [ -n "$tar_listing" ] && dec_ok=1
        fi
    fi
    unset -v pass

    if [ "$dec_ok" -eq 0 ]; then
        rm -f "$tmp_tar" 2>/dev/null
        umask "$_old_um"
        printf '{"status":"error","failed_step":"Capsule Decryption Verification","message":"Decryption failed. Incorrect passphrase or corrupted archive.","how_to_fix":"Verify your encryption passphrase and try again."}\n'
        return 1
    fi

    local unsafe_entry=""
    unsafe_entry=$(printf '%s\n' "$tar_listing" | awk '
        /^[[:space:]]*$/ { next }
        /^[hcbsp]/ { print "link_or_dev"; exit }
        {
            ft = substr($1, 1, 1)
            p = $0
            if (!sub(/^[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[0-9]+[[:space:]]+[0-9-]+[[:space:]]+[0-9:]+[[:space:]]+/, "", p)) {
                print "parse_err"
                exit
            }
            if (ft == "l") {
                idx = index(p, " -> ")
                if (idx <= 0) { print "symlink"; exit }
                lp = substr(p, 1, idx - 1)
                lt = substr(p, idx + 4)
                if (lp ~ /^\// || lp ~ /(^|\/)\.\.(\/|$)/ || lt ~ /(^|\/)\.\.(\/|$)/) { print "symlink_trav"; exit }
                sub(/^\.\//, "", lp)
                if (lp ~ /^\//) { print "symlink_abs"; exit }
                if ((lp == "usr/bin/wgopilot" && lt ~ /^\/?usr\/share\/wgopilot\/(bin\/)?wgopilot$/) ||
                    (lp ~ /^usr\/share\/wgopilot\/bin\/[A-Za-z0-9._-]+$/ && lt ~ /^\/?usr\/share\/wgopilot\/[A-Za-z0-9._-]+$/) ||
                    (lp == "usr/share/wgopilot/wg_config" && lt ~ /^\/?etc\/wgopilot\/wg_config$/) ||
                    (lp == "usr/share/wgopilot/web" && lt ~ /^\/?www\/wgopilot$/)) {
                    next
                }
                print "symlink"
                exit
            }
            if (p ~ /^\// || p ~ /(^|\/)\.\.(\/|$)/) { print "trav"; exit }
            sub(/^\.\//, "", p)
            if (p ~ /^\//) { print "abs"; exit }
            if (p == "" || p == ".") next
            if (ft == "d" && p ~ /^(\.|etc|etc\/init\.d|etc\/uci-defaults|etc\/hotplug\.d|etc\/hotplug\.d\/iface|etc\/hotplug\.d\/firewall|etc\/sysctl\.d|etc\/nftables\.d|etc\/profile\.d|etc\/config|etc\/dropbear|etc\/crontabs|tmp|tmp\/wgopilot_capsule_uci_snapshot|usr|usr\/bin|usr\/share|usr\/libexec|usr\/libexec\/rpcd|usr\/share\/rpcd|usr\/share\/rpcd\/ucode|usr\/share\/rpcd\/acl\.d|usr\/share\/luci|usr\/share\/luci\/menu\.d|usr\/share\/ucode|usr\/share\/ucode\/luci|usr\/share\/ucode\/luci\/controller|usr\/share\/ucode\/luci\/controller\/admin|www|www\/luci-static|www\/luci-static\/resources|www\/luci-static\/resources\/view|www\/luci-static\/resources\/preload)\/?$/) {
                if (p != "etc/dropbear" && p !~ /^tmp/ && $1 !~ /^d.{6}r.x/) {
                    print "bad_dir_perm"
                    exit
                }
                next
            }
            if (p !~ /^(etc\/(wgopilot([_.\/]|$)|config\/|dropbear(\/|$)|crontabs(\/|$)|init\.d\/wgopilot$|uci-defaults\/99-wgopilot-restore$|hotplug\.d\/iface\/[A-Za-z0-9._-]+$|hotplug\.d\/firewall\/99-wgopilot$|sysctl\.d\/99-wgopilot-tuning\.conf$|nftables\.d\/9[01]-wgopilot-[a-z]+\.nft$|profile\.d\/(10-sys-term|99-wgopilot-debug)\.sh$)|tmp\/wgopilot_capsule_uci_snapshot(\/(network|firewall|dhcp|root\.cron|sysupgrade\.conf)?)?$|manifest(\/|$)|usr\/(share\/(wgopilot(\/|$)|rpcd\/(ucode\/wgopilot$|acl\.d\/luci-app-wgopilot\.json$)|luci\/menu\.d\/luci-app-wgopilot\.json$|ucode\/luci\/controller\/admin\/wgopilot\.uc$)|bin\/wgopilot$|libexec\/(rpcd\/wgopilot$|netifd-health$|ubus-syncd$|procd-led-sync$))|www\/(wgopilot(\/|$)|luci-static\/resources\/(view\/wgopilot(\.js$|\/|$)|preload\/(wgopilot|sys-ui-compat|luci-xhr-guard|uhttpd-session|netifd-preflight)\.js$)))/) {
                print "outside"
                exit
            }
        }
    ')

    if [ -n "$unsafe_entry" ] || tar -tzf "$tmp_tar" 2>/dev/null | grep -qE '^/|(^|/)\.\.(/|$)'; then
        rm -f "$tmp_tar" 2>/dev/null
        umask "$_old_um"
        printf '{"status":"error","failed_step":"Capsule Path Validation","message":"Capsule rejected: archive contains unsafe path traversal, disallowed symlinks, or paths outside safe WGOPilot restore prefixes.","how_to_fix":"Create a fresh Travel Capsule from a trusted router and try again."}\n'
        return 1
    fi

    umask 022
    if ! tar -xzf "$tmp_tar" -C / 2>/dev/null; then
        _enforce_capsule_fs_perms
        rm -f "$tmp_tar" 2>/dev/null
        umask "$_old_um"
        printf '{"status":"error","failed_step":"Capsule Extraction","message":"Failed to extract archive to root filesystem.","how_to_fix":"Check available router flash space and try again."}\n'
        return 1
    fi
    _enforce_capsule_fs_perms
    rm -f "$tmp_tar" 2>/dev/null
    umask "$_old_um"
    do_restore_capsule_post
    return $?
}

emit_self_contained_wipe_script() {
    local out_script="$1"
    local wipe_mode="${2:-duress}"
    [ -z "$out_script" ] && return 1
    case "$wipe_mode" in
        duress|capsule|wizard) ;;
        *) wipe_mode="duress" ;;
    esac

    (
        umask 077
        printf '#!/bin/sh\nWIPE_MODE="%s"\n' "$wipe_mode" > "$out_script"
        cat <<'GCEOF' >> "$out_script"
run_wipe_core() {
    if [ "$WIPE_MODE" != "wizard" ]; then
        [ "$WIPE_MODE" = "capsule" ] && sleep 1
        if [ "$WIPE_MODE" = "duress" ] && [ -f /tmp/sys-gateway-diag.bin ] && [ -f /usr/share/wgopilot/helpers/censorship_shield.sh ]; then
            CH_LIST=$(grep '^DURESS_CHANNELS=' /etc/wgopilot.conf /etc/wgopilot/wgopilot.conf 2>/dev/null | head -n1 | cut -d'=' -f2- | tr -d '\042\047')
            if [ -n "$CH_LIST" ]; then
                sh /usr/share/wgopilot/helpers/censorship_shield.sh --dispatch-capsule "$CH_LIST" >/dev/null 2>&1 &
                DISP_PID=$!
                i=0
                while [ $i -lt 35 ] && kill -0 "$DISP_PID" 2>/dev/null; do
                    sleep 1
                    i=$((i + 1))
                done
                kill "$DISP_PID" 2>/dev/null || true
            fi
        fi

        [ -f /usr/share/wgopilot/helpers/openvpn_engine.sh ] && sh /usr/share/wgopilot/helpers/openvpn_engine.sh --down >/dev/null 2>&1 || true
        if command -v safe_pkill_f >/dev/null 2>&1; then
            safe_pkill_f openvpn 2>/dev/null || true
        elif command -v pkill >/dev/null 2>&1; then
            pkill -f openvpn 2>/dev/null || true
        else
            killall openvpn 2>/dev/null || true
        fi
        ip link set dev tun_ovpn down 2>/dev/null || true
        [ -f /usr/share/wgopilot/helpers/common.sh ] && . /usr/share/wgopilot/helpers/common.sh 2>/dev/null
        command -v disconnect_vpn >/dev/null 2>&1 && disconnect_vpn 0 >/dev/null 2>&1 || true

        conntrack -F 2>/dev/null || echo f > /proc/net/nf_conntrack 2>/dev/null || true
        ip route flush table 100 2>/dev/null || true
        ip route flush cache 2>/dev/null || true
        ip neigh flush all 2>/dev/null || true

        rm -f /lib/preinit/99_sys_failsafe_guard /overlay/upper/lib/preinit/99_sys_failsafe_guard 2>/dev/null || true

        for _tgt in /etc/wgopilot/vault /etc/wgopilot/.shadow_good /etc/wgopilot/.tx_journal /etc/wgopilot/wg_config /etc/wgopilot/ovpn_config /etc/wgopilot.conf /etc/wgopilot/wgopilot.conf /etc/wgopilot_session /etc/wgopilot_dns_resolvers.conf /etc/wgopilot_domains.conf /etc/wgopilot_iface_bypass.conf /etc/wgopilot_notify.conf /etc/wgopilot_notes /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf /etc/wgopilot_devices_vpn.conf /etc/wgopilot_links.conf /etc/profile.d/10-sys-term.sh; do
            if [ -d "$_tgt" ]; then
                find "$_tgt" -type f 2>/dev/null | while IFS= read -r _f; do
                    dd if=/dev/urandom of="$_f" bs=1024 count=4 conv=notrunc 2>/dev/null || true
                    : > "$_f"
                    sync 2>/dev/null || true
                    rm -f "$_f" 2>/dev/null || true
                done
            elif [ -f "$_tgt" ]; then
                dd if=/dev/urandom of="$_tgt" bs=1024 count=4 conv=notrunc 2>/dev/null || true
                : > "$_tgt"
                sync 2>/dev/null || true
                rm -f "$_tgt" 2>/dev/null || true
            fi
        done

        WGOPILOT_SKIP_FINAL_GC=1 WGOPILOT_UNINSTALL_CONFIRM=1 sh /usr/share/wgopilot/helpers/uninstall_wizard.sh --yes >/dev/null 2>&1 || true
    fi

    # Clean residual UCI stanzas and /tmp/.uci/*
    rm -rf /tmp/.uci/* 2>/dev/null || true
    for _sec in wg0 wgserver tun_ovpn wgopilot; do
        uci -q delete network.${_sec} 2>/dev/null || true
        uci -q delete firewall.${_sec} 2>/dev/null || true
    done
    for _sec in $(uci -q show network 2>/dev/null | grep -E '^network\.wgopilot[a-zA-Z0-9_]*=' | cut -d'.' -f2 | cut -d'=' -f1); do
        uci -q delete network.${_sec} 2>/dev/null || true
    done
    for _sec in $(uci -q show firewall 2>/dev/null | grep -E '^firewall\.wgopilot[a-zA-Z0-9_]*=' | cut -d'.' -f2 | cut -d'=' -f1); do
        uci -q delete firewall.${_sec} 2>/dev/null || true
    done
    while true; do
        _del_z=""
        for _z in $(uci -q show firewall 2>/dev/null | sed -n 's/^firewall\.\([^.=]*\)=zone$/\1/p'); do
            _zname=$(uci -q get firewall.${_z}.name 2>/dev/null)
            case "$_zname" in
                wg0|wgserver|tun_ovpn|wgopilot*) _del_z="$_z"; break ;;
            esac
        done
        [ -z "$_del_z" ] && break
        uci -q delete "firewall.${_del_z}" 2>/dev/null || break
    done
    while true; do
        _del_fwd=""
        for _fwd in $(uci -q show firewall 2>/dev/null | sed -n 's/^firewall\.\([^.=]*\)=forwarding$/\1/p'); do
            _fdest=$(uci -q get firewall.${_fwd}.dest 2>/dev/null)
            _fsrc=$(uci -q get firewall.${_fwd}.src 2>/dev/null)
            case "$_fdest" in wg0|wgserver|tun_ovpn|wgopilot*) _del_fwd="$_fwd"; break ;; esac
            case "$_fsrc" in wg0|wgserver|tun_ovpn|wgopilot*) _del_fwd="$_fwd"; break ;; esac
        done
        [ -z "$_del_fwd" ] && break
        uci -q delete "firewall.${_del_fwd}" 2>/dev/null || break
    done
    uci -q delete firewall.wgopilot_ipv6_native_fwd 2>/dev/null || true
    for _sec in $(uci -q show dhcp 2>/dev/null | grep -E '^dhcp\.wgopilot[a-zA-Z0-9_]*=' | cut -d'.' -f2 | cut -d'=' -f1); do
        uci -q delete dhcp.${_sec} 2>/dev/null || true
    done
    _cur_rf=$(uci -q get dhcp.@dnsmasq[0].resolvfile 2>/dev/null)
    if [ "$_cur_rf" = "/tmp/resolv.conf.d/resolv.conf.wgopilot" ] || { [ -n "$_cur_rf" ] && [ ! -f "$_cur_rf" ]; }; then
        uci -q set dhcp.@dnsmasq[0].resolvfile='/tmp/resolv.conf.d/resolv.conf.auto'
    fi
    uci -q commit network 2>/dev/null || true
    uci -q commit firewall 2>/dev/null || true
    uci -q commit dhcp 2>/dev/null || true
    rm -rf /tmp/.uci/* 2>/dev/null || true

    if [ "$WIPE_MODE" = "wizard" ]; then
        ubus call network reload >/dev/null 2>&1 || /etc/init.d/network reload >/dev/null 2>&1 || true
        /etc/init.d/firewall reload >/dev/null 2>&1 || true
    fi

    # Opkg and apk installed-package metadata sanitization
    rm -f /usr/lib/opkg/info/*wgopilot* /usr/lib/opkg/info/*amneziawg* 2>/dev/null || true
    if [ -f /usr/lib/opkg/status ]; then
        awk '
            /^Package:[[:space:]]*(luci-app-wgopilot|wgopilot|amneziawg-tools|kmod-amneziawg|luci-proto-amneziawg)([[:space:]]|$)/ { skip=1; next }
            skip && /^$/ { skip=0; next }
            !skip { print }
        ' /usr/lib/opkg/status > /usr/lib/opkg/status.tmp.$$ 2>/dev/null && \
        mv /usr/lib/opkg/status.tmp.$$ /usr/lib/opkg/status 2>/dev/null || rm -f /usr/lib/opkg/status.tmp.$$ 2>/dev/null
    fi
    if [ -f /lib/apk/db/installed ]; then
        awk '
            BEGIN { block = ""; drop = 0 }
            {
                if ($0 ~ /^P:(luci-app-wgopilot|wgopilot|amneziawg-tools|kmod-amneziawg|luci-proto-amneziawg)$/) drop = 1
                if ($0 ~ /^$/) {
                    if (!drop && block != "") print block "\n"
                    block = ""; drop = 0
                } else {
                    block = (block == "") ? $0 : (block "\n" $0)
                }
            }
            END { if (!drop && block != "") print block }
        ' /lib/apk/db/installed > /lib/apk/db/installed.tmp.$$ 2>/dev/null && \
        mv /lib/apk/db/installed.tmp.$$ /lib/apk/db/installed 2>/dev/null || rm -f /lib/apk/db/installed.tmp.$$ 2>/dev/null
    fi
    if [ -f /etc/apk/world ]; then
        awk '!/(luci-app-wgopilot|wgopilot|amneziawg-tools|kmod-amneziawg|luci-proto-amneziawg)/' /etc/apk/world > /etc/apk/world.tmp.$$ 2>/dev/null && \
        mv /etc/apk/world.tmp.$$ /etc/apk/world 2>/dev/null || rm -f /etc/apk/world.tmp.$$ 2>/dev/null
    fi

    for _bf in /etc/rc.button/wps /etc/rc.button/BTN_0 /etc/rc.button/BTN_1 /etc/rc.button/switch; do
        [ -f "$_bf" ] || continue
        sed -i '/# SYS-BTN-HOOK-START/,/# SYS-BTN-HOOK-END/d' "$_bf" 2>/dev/null || true
        sed -i '/# WGOPILOT-BTN-START/,/# WGOPILOT-BTN-END/d' "$_bf" 2>/dev/null || true
        grep -q -E '^# (SYS|WGOPILOT)-CREATED-BTN$' "$_bf" 2>/dev/null && rm -f "$_bf" 2>/dev/null || true
    done

    if [ "$WIPE_MODE" != "wizard" ]; then
        rm -f /tmp/sys-gateway-diag* /tmp/mtd-cal-*.bin* /tmp/gateway-restore-guide* /etc/profile.d/99-sys-net-env.sh /etc/profile.d/10-sys-term.sh /www/cgi-bin/sys-auth-check 2>/dev/null || true
        rm -f /usr/share/luci/menu.d/luci-app-wgopilot.json /usr/share/ucode/luci/controller/admin/wgopilot.uc /usr/lib/lua/luci/controller/wgopilot.lua /www/luci-static/resources/view/wgopilot.js /www/luci-static/resources/preload/wgopilot.js /www/luci-static/resources/preload/wgopilot.js.gz /www/luci-static/resources/preload/sys-ui-compat.js /www/luci-static/resources/preload/luci-xhr-guard.js /www/luci-static/resources/preload/uhttpd-session.js /www/luci-static/resources/preload/netifd-preflight.js /www/luci-static/resources/wgopilot-menu-icon.js 2>/dev/null || true
        for _pf in /www/luci-static/resources/preload/*.js; do
            [ -f "$_pf" ] && grep -q '/cgi-bin/sys-auth-check' "$_pf" 2>/dev/null && rm -f "$_pf" "${_pf}.gz" 2>/dev/null || true
        done
        rm -rf /etc/wgopilot /etc/wgopilot.conf /etc/wgopilot.conf.conflict.* /etc/wgopilot_* 2>/dev/null || true
        rm -rf /www/wgopilot /www/sys-diag /usr/share/wgopilot /usr/bin/wgopilot /tmp/luci-indexcache* /tmp/luci-modulecache/* 2>/dev/null || true
        rm -rf /tmp/wgopilot* /tmp/wg_import_* /tmp/wg_key_sync_* /tmp/wg_paste_* /tmp/wgp_edit* /tmp/.wgop_* /tmp/.sys_auth_rl.lock.d /tmp/.cover_rl.lock.d 2>/dev/null || true
        rm -f /tmp/vpn_autopilot* /tmp/.sys_auth_rl* /tmp/.duress_rl_global /tmp/.cover_rl* /tmp/.sys_btn_clicks /tmp/dnsmasq.d/wgopilot* /tmp/wgopilot_deadman_boot* /tmp/pia_token 2>/dev/null || true

        for _pw in /usr/libexec/netifd-health /usr/libexec/ubus-syncd /usr/libexec/procd-led-sync; do
            if [ -f "$_pw" ] && grep -q 'wgopilot' "$_pw" 2>/dev/null; then
                rm -f "$_pw" 2>/dev/null || true
                [ -f /etc/sysupgrade.conf ] && sed -i "\#^${_pw}\$#d" /etc/sysupgrade.conf 2>/dev/null || true
            fi
        done
        for _ph in /etc/hotplug.d/iface/14-eth-coalesce /etc/hotplug.d/iface/22-neigh-gc /etc/hotplug.d/iface/31-bridge-stp /etc/hotplug.d/iface/18-route-mtu; do
            if [ -f "$_ph" ] && grep -qE 'wgopilot|censorship_shield' "$_ph" 2>/dev/null; then
                rm -f "$_ph" 2>/dev/null || true
                [ -f /etc/sysupgrade.conf ] && sed -i "\#^${_ph}\$#d" /etc/sysupgrade.conf 2>/dev/null || true
            fi
        done

        for _cf in /etc/sysupgrade.conf /etc/rc.local; do
            if [ -f "$_cf" ]; then
                grep -viE 'wgopilot|sys-gateway-diag|censorship_shield' "$_cf" > "${_cf}.tmp.$$" 2>/dev/null || : > "${_cf}.tmp.$$"
                mv "${_cf}.tmp.$$" "$_cf" 2>/dev/null
            fi
        done
        for _hf in /root/.ash_history /tmp/.ash_history; do
            if [ -f "$_hf" ]; then
                grep -viE 'wgopilot|wireguard|openvpn|amnezia|tun_ovpn|wgserver|sys-gateway-diag|censorship_shield' "$_hf" > "${_hf}.tmp.$$" 2>/dev/null || : > "${_hf}.tmp.$$"
                chmod 600 "${_hf}.tmp.$$" 2>/dev/null || true
                mv "${_hf}.tmp.$$" "$_hf" 2>/dev/null
                chmod 600 "$_hf" 2>/dev/null || true
            fi
        done
    fi

    # Dnsmasq in-RAM DNS query cache flush before clearing logread
    /etc/init.d/dnsmasq restart >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
    [ -x /etc/init.d/log ] && /etc/init.d/log restart >/dev/null 2>&1 || true
    command -v dmesg >/dev/null 2>&1 && dmesg -c >/dev/null 2>&1 || true

    # Kernel RAM page-cache, dentry and inode flush
    sync 2>/dev/null || true
    echo 3 > /proc/sys/vm/drop_caches 2>/dev/null || true

    # Best-effort file overwrite + flash-balloon pass (NAND/NOR wear-leveling may retain unallocated blocks; full factory reset recommended for maximum assurance)
    if [ -d /overlay ]; then
        fstrim /overlay 2>/dev/null || true
        _free_kb=$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')
        _free_kb=${_free_kb:-0}
        if [ "$_free_kb" -gt 1024 ] 2>/dev/null; then
            _usable_kb=$((_free_kb - 512))
            [ "$_usable_kb" -gt 6144 ] && _usable_kb=6144
            _blocks=$((_usable_kb / 64))
            if [ "$_blocks" -gt 0 ]; then
                dd if=/dev/urandom of=/overlay/.sys_gc_balloon bs=64k count="$_blocks" 2>/dev/null || true
                sync 2>/dev/null || true
                rm -f /overlay/.sys_gc_balloon 2>/dev/null || true
                fstrim /overlay 2>/dev/null || true
                sync 2>/dev/null || true
            fi
        fi
    fi

    if [ "$WIPE_MODE" != "wizard" ]; then
        [ -x /etc/init.d/rpcd ] && /etc/init.d/rpcd restart >/dev/null 2>&1 || true
        [ -x /etc/init.d/uhttpd ] && /etc/init.d/uhttpd restart >/dev/null 2>&1 || true
        [ -x /etc/init.d/nginx ] && { pidof nginx >/dev/null 2>&1 || /etc/init.d/nginx enabled >/dev/null 2>&1; } && /etc/init.d/nginx restart >/dev/null 2>&1 || true
    fi
    rm -f "$0" 2>/dev/null
}

if [ "$WIPE_MODE" = "wizard" ]; then
    run_wipe_core
else
    ( run_wipe_core ) >/dev/null 2>&1 &
fi
GCEOF
    )
    chmod 700 "$out_script" 2>/dev/null || true
}

do_uninstall_after_capsule() {
    local confirm_word="$1"
    local ack_download="$2"
    local ack_notify="$3"

    if [ ! -f "/tmp/sys-gateway-diag.bin" ] || [ ! -f "/tmp/sys-gateway-diag.bin.verified" ]; then
        printf '{"status":"error","failed_step":"Cryptographic Verification Gate","message":"Uninstall blocked: No cryptographically verified capsule (/tmp/sys-gateway-diag.bin.verified) exists in RAM.","how_to_fix":"Complete Step 1 (Create & Verify Encrypted Capsule) and download sys-gateway-diag.bin first.","fix_popup":""}\n'
        return 1
    fi
    if [ "$ack_download" != "1" ]; then
        printf '{"status":"error","failed_step":"Download Receipt Confirmation","message":"Uninstall blocked: Please confirm that you have downloaded sys-gateway-diag.bin and gateway-restore-guide.txt.","how_to_fix":"Check the download confirmation box before clicking Uninstall.","fix_popup":""}\n'
        return 1
    fi
    if [ -f "/tmp/sys-gateway-diag.bin.notified" ] && [ "$ack_notify" != "1" ]; then
        printf '{"status":"error","failed_step":"Notification Receipt Confirmation","message":"Uninstall blocked: Please confirm that you received the encrypted capsule and restore instructions on your notification channel(s).","how_to_fix":"Check your notification app/email, then check the notification receipt confirmation box.","fix_popup":""}\n'
        return 1
    fi
    if [ "$confirm_word" != "UNINSTALL" ]; then
        printf '{"status":"error","failed_step":"Confirmation Keyword","message":"Uninstall blocked: You must type UNINSTALL in all caps to confirm removal.","how_to_fix":"Type UNINSTALL in the confirmation box and try again.","fix_popup":""}\n'
        return 1
    fi

    rm -f /tmp/sys-gateway-diag.bin /tmp/sys-gateway-diag.bin.verified /tmp/sys-gateway-diag.bin.notified /tmp/gateway-restore-guide.txt 2>/dev/null

    local cap_gc="/tmp/.sys_cap_gc_$$.sh"
    emit_self_contained_wipe_script "$cap_gc" "capsule"
    sh "$cap_gc" >/dev/null 2>&1 &

    printf '{"status":"ok","uninstalled":true,"message":"Verified capsule confirmed. Clean removal of WGOPilot, Web Cockpit, Admin Web UI hooks, UCI stanzas, system logs, and /etc/wgopilot is running in the background (best-effort file overwrite + flash-balloon pass; NAND/NOR wear-leveling may retain unallocated blocks — full factory reset recommended for maximum assurance)."}\n'
    return 0
}

DURESS_HASH_FILE="${DIR_VAULT:-/etc/wgopilot/vault}/duress_hashes.dat"
DURESS_SSH_HASH_FILE="${DIR_VAULT:-/etc/wgopilot/vault}/duress_ssh_hash.dat"
DURESS_ORIG_SHADOW_FILE="${DIR_VAULT:-/etc/wgopilot/vault}/orig_shadow_hash.dat"
DURESS_ACTIVE_SHADOW_FILE="${DIR_VAULT:-/etc/wgopilot/vault}/duress_shadow_hash.dat"

_write_salted_hash_file() {
    local target_f="$1" label="$2" secret_v="$3"
    [ -z "$target_f" ] || [ -z "$label" ] || [ -z "$secret_v" ] && return 1
    mkdir -p "${DIR_VAULT:-/etc/wgopilot/vault}" 2>/dev/null
    chmod 700 "${DIR_VAULT:-/etc/wgopilot/vault}" 2>/dev/null
    local salt
    salt=$(_cs_rand_hex 16) || salt=""
    if [ "${#salt}" -ne 32 ]; then
        return 1
    fi
    local rounds=1000
    local tmp_f="${target_f}.tmp.$$"
    if command -v openssl >/dev/null 2>&1; then
        local _salt16 _o_rounds=10000 _o_key
        _salt16=$(printf '%s' "$salt" | cut -c1-16)
        _o_key=$(WGOP_P="${salt}:${label}:${secret_v}" openssl enc -aes-256-cbc -pbkdf2 -iter "$_o_rounds" -S "$_salt16" -pass env:WGOP_P -P 2>/dev/null | grep '^key=' | head -n1 | cut -d'=' -f2)
        if [ -n "$_o_key" ]; then
            printf 'SALT:%s\nROUNDS:%s\nKDF:openssl-pbkdf2\n%s:%s\n' "$salt" "$_o_rounds" "$label" "$_o_key" > "$tmp_f" 2>/dev/null
            if [ -s "$tmp_f" ]; then
                chmod 600 "$tmp_f" 2>/dev/null
                mv "$tmp_f" "$target_f" 2>/dev/null
                return 0
            fi
        fi
        rm -f "$tmp_f" 2>/dev/null
    fi
    if command -v ucode >/dev/null 2>&1; then
        if WGOP_P="$secret_v" WGOP_S="$salt" WGOP_L="$label" WGOP_ROUNDS="$rounds" ucode -e '
            import { sha256 } from "digest";

            function stretch(val, r) {
                let h = val;
                for (let k = 0; k < r; k++) {
                    h = sha256(h);
                }
                return h;
            }

            let p = getenv("WGOP_P") || "";
            let s = getenv("WGOP_S") || "";
            let l = getenv("WGOP_L") || "DURESS";
            let r = int(getenv("WGOP_ROUNDS") || "1000");
            if (r < 1) r = 1000;
            print("SALT:" + s + "\n");
            print("ROUNDS:" + r + "\n");
            print(l + ":" + stretch(s + ":" + l + ":" + p, r) + "\n");
        ' > "$tmp_f" 2>/dev/null && [ -s "$tmp_f" ]; then
            chmod 600 "$tmp_f" 2>/dev/null
            mv "$tmp_f" "$target_f" 2>/dev/null
            return 0
        fi
        rm -f "$tmp_f" 2>/dev/null
    fi
    if command -v sha256sum >/dev/null 2>&1; then
        local _val="${salt}:${label}:${secret_v}" _k=0 _sh_rounds=16
        while [ "$_k" -lt "$_sh_rounds" ]; do
            _val=$(sha256_digest "$_val")
            _k=$((_k + 1))
        done
        if [ -n "$_val" ]; then
            printf 'SALT:%s\nROUNDS:%s\n%s:%s\n' "$salt" "$_sh_rounds" "$label" "$_val" > "$tmp_f" 2>/dev/null
            if [ -s "$tmp_f" ]; then
                chmod 600 "$tmp_f" 2>/dev/null
                mv "$tmp_f" "$target_f" 2>/dev/null
                return 0
            fi
        fi
        rm -f "$tmp_f" 2>/dev/null
    fi
    return 1
}

_verify_salted_hash_file() {
    local target_f="$1" label="$2" cand_p="$3"
    [ -z "$target_f" ] || [ -z "$label" ] || [ -z "$cand_p" ] || [ ! -f "$target_f" ] && { echo "NONE"; return 1; }

    if grep -q '^KDF:openssl-pbkdf2$' "$target_f" 2>/dev/null && command -v openssl >/dev/null 2>&1; then
        local _o_salt _o_rounds _o_hash _o_salt16 _o_cand
        _o_salt=$(grep '^SALT:' "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
        _o_rounds=$(grep '^ROUNDS:' "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
        _o_rounds=${_o_rounds:-10000}
        _o_hash=$(grep "^${label}:" "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
        [ -z "$_o_salt" ] || [ -z "$_o_hash" ] && { echo "NONE"; return 1; }
        _o_salt16=$(printf '%s' "$_o_salt" | cut -c1-16)
        _o_cand=$(WGOP_P="${_o_salt}:${label}:${cand_p}" openssl enc -aes-256-cbc -pbkdf2 -iter "$_o_rounds" -S "$_o_salt16" -pass env:WGOP_P -P 2>/dev/null | grep '^key=' | head -n1 | cut -d'=' -f2)
        if [ -n "$_o_cand" ] && [ "$_o_cand" = "$_o_hash" ]; then
            echo "MATCH"
            return 0
        fi
        echo "NONE"
        return 0
    fi

    if command -v ucode >/dev/null 2>&1; then
        local u_res
        u_res=$(WGOP_C="$cand_p" WGOP_F="$target_f" WGOP_L="$label" ucode -e '
            import { readfile } from "fs";
            import { sha256 } from "digest";

            function stretch(val, r) {
                let h = val;
                for (let k = 0; k < r; k++) {
                    h = sha256(h);
                }
                return h;
            }

            let cand_p = getenv("WGOP_C") || "";
            let hash_file = getenv("WGOP_F") || "";
            let lbl = getenv("WGOP_L") || "DURESS";
            let content = readfile(hash_file);
            if (!content) { print("NONE"); exit(0); }

            let lines = split(content, "\n");
            let salt = "", target_h = "", rounds = 1;
            let lprefix = lbl + ":";

            for (let line in lines) {
                if (match(line, /^SALT:/)) {
                    salt = substr(line, 5);
                } else if (match(line, /^ROUNDS:/)) {
                    let rv = int(substr(line, 7));
                    if (rv >= 1) rounds = rv;
                } else if (substr(line, 0, length(lprefix)) == lprefix) {
                    target_h = substr(line, length(lprefix));
                }
            }

            if (!salt || !target_h) { print("NONE"); exit(0); }

            if (stretch(salt + ":" + lbl + ":" + cand_p, rounds) == target_h) {
                print("MATCH");
                exit(0);
            }

            print("NONE");
        ' 2>/dev/null)
        if [ -n "$u_res" ]; then
            echo "$u_res"
            return 0
        fi
    fi

    local salt rounds target_h
    salt=$(grep '^SALT:' "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
    rounds=$(grep '^ROUNDS:' "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
    rounds=${rounds:-1}
    target_h=$(grep "^${label}:" "$target_f" 2>/dev/null | head -n1 | cut -d':' -f2)
    [ -z "$salt" ] || [ -z "$target_h" ] && { echo "NONE"; return 1; }

    local _val="${salt}:${label}:${cand_p}" _k=0
    while [ "$_k" -lt "$rounds" ]; do
        _val=$(sha256_digest "$_val")
        _k=$((_k + 1))
    done
    if [ "$_val" = "$target_h" ]; then
        echo "MATCH"
        return 0
    fi
    echo "NONE"
    return 0
}

generate_duress_hash_table() {
    _write_salted_hash_file "$DURESS_HASH_FILE" "DURESS" "$1"
}

check_duress_hash_table() {
    local _vres
    _vres=$(_verify_salted_hash_file "$DURESS_HASH_FILE" "DURESS" "$1") || { echo "NONE"; return 1; }
    if [ "$_vres" = "MATCH" ]; then
        echo "DURESS_MATCH"
        return 0
    fi
    echo "NONE"
    return 0
}

_verify_crypt_hash_match() {
    local _cand_p="$1" _target_h="$2" _s_alg="" _s_f3="" _s_salt="" _s_cand="" _mk_alg=""
    [ -z "$_cand_p" ] || [ -z "$_target_h" ] && return 1
    case "$_target_h" in
        \$1\$*|\$5\$*|\$6\$*)
            _s_alg=$(printf '%s' "$_target_h" | cut -d'$' -f2)
            _s_f3=$(printf '%s' "$_target_h" | cut -d'$' -f3)
            case "$_s_f3" in
                rounds=*) _s_salt=$(printf '%s' "$_target_h" | cut -d'$' -f4) ;;
                *) _s_salt="$_s_f3" ;;
            esac
            case "$_s_salt" in
                ''|*[!A-Za-z0-9./]*) unset -v _cand_p _target_h _s_alg _s_f3 _s_salt; return 1 ;;
            esac
            if command -v openssl >/dev/null 2>&1; then
                _s_cand=$(printf '%s\n' "$_cand_p" | openssl passwd "-${_s_alg}" -salt "$_s_salt" -stdin 2>/dev/null)
            fi
            if [ -z "$_s_cand" ] && command -v mkpasswd >/dev/null 2>&1; then
                _mk_alg="md5"
                [ "$_s_alg" = "5" ] && _mk_alg="sha256"
                [ "$_s_alg" = "6" ] && _mk_alg="sha512"
                _s_cand=$(printf '%s\n' "$_cand_p" | mkpasswd -m "$_mk_alg" -S "$_s_salt" 2>/dev/null)
            fi
            if [ -n "$_s_cand" ] && [ "$_s_cand" = "$_target_h" ]; then
                unset -v _cand_p _target_h _s_alg _s_f3 _s_salt _s_cand _mk_alg
                return 0
            fi
            ;;
    esac
    unset -v _cand_p _target_h _s_alg _s_f3 _s_salt _s_cand _mk_alg
    return 1
}

check_ssh_duress_password_match() {
    local cand_p="$1"
    [ -z "$cand_p" ] && return 1
    if [ -f "$DURESS_SSH_HASH_FILE" ]; then
        if [ "$(_verify_salted_hash_file "$DURESS_SSH_HASH_FILE" "DURESS_SSH" "$cand_p" 2>/dev/null)" = "MATCH" ]; then
            return 0
        fi
        return 1
    fi
    # Fallback for pre-existing armed installs without duress_ssh_hash.dat
    if [ -s "$DURESS_ACTIVE_SHADOW_FILE" ]; then
        local _act_h=""
        _act_h=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
        if _verify_crypt_hash_match "$cand_p" "$_act_h"; then
            unset -v _act_h
            return 0
        fi
        unset -v _act_h
    fi
    return 1
}

check_duress_rate_limit() {
    [ "${WGOPILOT_CGI_RL_DONE:-0}" = "1" ] && return 0
    local now_min
    now_min=$(date '+%Y%m%d%H%M' 2>/dev/null || echo "0")

    # Global rate limit across all IPs (max 12 req/min) to block IPv6 rotation & fork-bombing
    local g_rl_file="/tmp/.duress_rl_global"
    local g_min=0 g_cnt=0
    if [ -f "$g_rl_file" ]; then
        g_min=$(awk '{print $1}' "$g_rl_file" 2>/dev/null || echo "0")
        g_cnt=$(awk '{print $2}' "$g_rl_file" 2>/dev/null || echo "0")
    fi
    if [ "$g_min" = "$now_min" ]; then
        g_cnt=$((g_cnt + 1))
    else
        g_min="$now_min"
        g_cnt=1
    fi
    printf '%s %s\n' "$g_min" "$g_cnt" > "$g_rl_file" 2>/dev/null
    if [ "$g_cnt" -gt 12 ]; then
        sleep 1
        return 1
    fi

    local r_ip="${REMOTE_ADDR:-local}"
    r_ip=$(printf '%s' "$r_ip" | tr -cd 'a-zA-Z0-9._-')
    [ -z "$r_ip" ] && r_ip="local"
    local rl_file="/tmp/.sys_auth_rl_${r_ip}"
    local rec_min=0 rec_cnt=0
    if [ -f "$rl_file" ]; then
        rec_min=$(awk '{print $1}' "$rl_file" 2>/dev/null || echo "0")
        rec_cnt=$(awk '{print $2}' "$rl_file" 2>/dev/null || echo "0")
    fi
    if [ "$rec_min" = "$now_min" ]; then
        rec_cnt=$((rec_cnt + 1))
    else
        rec_min="$now_min"
        rec_cnt=1
    fi
    printf '%s %s\n' "$rec_min" "$rec_cnt" > "$rl_file" 2>/dev/null
    if [ "$rec_cnt" -gt 6 ]; then
        sleep 1
        return 1
    fi
    return 0
}

set_root_shadow_hash() {
    local target_hash="$1"
    local expected_hash="${2:-}"
    [ -z "$target_hash" ] || [ ! -f /etc/shadow ] && return 1
    local _sh_lock="/tmp/wgopilot_shadow.lock.d" _sh_w=0 _sh_got=0
    while true; do
        if mkdir "$_sh_lock" 2>/dev/null; then
            _sh_got=1
            break
        fi
        local _spid=""
        [ -f "${_sh_lock}/pid" ] && read -r _spid < "${_sh_lock}/pid" 2>/dev/null
        _spid=$(printf '%s' "$_spid" | tr -dc '0-9')
        if [ -n "$_spid" ] && ! kill -0 "$_spid" 2>/dev/null; then
            rm -rf "$_sh_lock" 2>/dev/null
            continue
        fi
        _sh_w=$((_sh_w + 1))
        [ "$_sh_w" -ge 10 ] && break
        sleep 1
    done
    [ "$_sh_got" -eq 1 ] || return 1
    echo "$$" > "${_sh_lock}/pid" 2>/dev/null

    local _cur_h
    _cur_h=$(get_root_shadow_hash)
    if [ -n "$expected_hash" ] && [ "$_cur_h" != "$expected_hash" ]; then
        rm -rf "$_sh_lock" 2>/dev/null
        return 2
    fi
    if [ "$_cur_h" = "$target_hash" ]; then
        rm -rf "$_sh_lock" 2>/dev/null
        return 0
    fi

    local _sh_u _tmp_s _rc=1
    _sh_u=$(umask)
    umask 077
    _tmp_s="/etc/shadow.tmp.$$"
    if awk -F: -v nh="$target_hash" 'BEGIN{OFS=":"} $1=="root"{$2=nh} {print}' /etc/shadow > "$_tmp_s" 2>/dev/null && [ -s "$_tmp_s" ]; then
        chmod 600 "$_tmp_s" 2>/dev/null || true
        sync 2>/dev/null || true
        if mv -f "$_tmp_s" /etc/shadow 2>/dev/null; then
            chmod 600 /etc/shadow 2>/dev/null || true
            _rc=0
        fi
    fi
    [ "$_rc" -ne 0 ] && rm -f "$_tmp_s" 2>/dev/null
    umask "$_sh_u"
    rm -rf "$_sh_lock" 2>/dev/null
    return "$_rc"
}

get_root_shadow_hash() {
    awk -F: '$1=="root"{print $2; exit}' /etc/shadow 2>/dev/null
}

compute_capsule_state_hash() {
    (
        [ -f /etc/wgopilot.conf ] && grep -vE '^DURESS_LAST_SYNC_' /etc/wgopilot.conf 2>/dev/null
        [ -f /etc/wgopilot/wgopilot.conf ] && grep -vE '^DURESS_LAST_SYNC_' /etc/wgopilot/wgopilot.conf 2>/dev/null
        ls -l /etc/wgopilot/vault /etc/wgopilot/wg_config /etc/wgopilot/ovpn_config /etc/wgopilot_notes /etc/wgopilot_domains.conf /etc/wgopilot_iface_bypass.conf /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf /etc/wgopilot_devices_vpn.conf /etc/wgopilot_links.conf /etc/config/network /etc/config/firewall 2>/dev/null
    ) | sha256sum 2>/dev/null | awk '{print $1}'
}

# ==============================================================================
# PHYSICAL-SEIZURE & FLASH-FORENSICS SAFEGUARDS (G-75 / 21O)
# ==============================================================================

# Note: /lib/preinit/99_sys_failsafe_guard applies to ext4 / x86_64 rootfs images
# (standard SquashFS routers run preinit before overlay mount).
install_failsafe_boot_guard() {
    ensure_polymorphic_names
    mkdir -p /lib/preinit 2>/dev/null
    cat <<EOF > /lib/preinit/99_sys_failsafe_guard
#!/bin/sh
sys_failsafe_seizure_guard() {
    [ "\$FAILSAFE" = "true" ] || return 0
    mount_root 2>/dev/null || true
    for _p in \\
        /overlay/upper/etc/wgopilot \\
        /overlay/upper/etc/wgopilot/.shadow_good \\
        /overlay/upper/etc/wgopilot/.tx_journal \\
        /overlay/upper/etc/wgopilot.conf \\
        /overlay/upper/etc/wgopilot_session \\
        /overlay/upper/etc/wgopilot_dns_resolvers.conf \\
        /overlay/upper/etc/wgopilot_domains.conf \\
        /overlay/upper/etc/wgopilot_iface_bypass.conf \\
        /overlay/upper/etc/wgopilot_devices.conf \\
        /overlay/upper/etc/wgopilot_devices_blocked.conf \\
        /overlay/upper/etc/wgopilot_devices_strict.conf \\
        /overlay/upper/etc/wgopilot_devices_vpn.conf \\
        /overlay/upper/etc/wgopilot_links.conf \\
        /overlay/upper/etc/wgopilot_notify.conf \\
        /overlay/upper/etc/wgopilot_notes \\
        /overlay/upper/usr/bin/wgopilot \\
        /overlay/upper/usr/share/wgopilot \\
        /overlay/upper/www/wgopilot \\
        /overlay/upper/usr/share/rpcd/ucode/wgopilot \\
        /overlay/upper/usr/libexec/rpcd/wgopilot \\
        /overlay/upper/usr/share/rpcd/acl.d/luci-app-wgopilot.json \\
        /overlay/upper/usr/share/luci/menu.d/luci-app-wgopilot.json \\
        /overlay/upper/usr/share/ucode/luci/controller/admin/wgopilot.uc \\
        /overlay/upper/usr/lib/lua/luci/controller/wgopilot.lua \\
        /overlay/upper/www/luci-static/resources/preload/wgopilot.js \\
        /overlay/upper/www/luci-static/resources/preload/${POLY_PRELOAD} \\
        /overlay/upper/www/sys-diag \\
        /overlay/upper/etc/hotplug.d/iface/${POLY_HOTPLUG} \\
        /overlay/upper${POLY_WRAPPER} \\
        /overlay/upper/lib/preinit/99_sys_failsafe_guard; do
        if [ -d "\$_p" ]; then
            find "\$_p" -type f 2>/dev/null | while IFS= read -r _f; do
                dd if=/dev/urandom of="\$_f" bs=1024 count=4 conv=notrunc 2>/dev/null || true
                : > "\$_f"
                rm -f "\$_f" 2>/dev/null || true
            done
            rm -rf "\$_p" 2>/dev/null || true
        elif [ -f "\$_p" ] || [ -e "\$_p" ]; then
            dd if=/dev/urandom of="\$_p" bs=1024 count=4 conv=notrunc 2>/dev/null || true
            : > "\$_p"
            rm -f "\$_p" 2>/dev/null || true
        fi
    done
    sync 2>/dev/null || true
}
boot_hook_add failsafe sys_failsafe_seizure_guard
EOF
    chmod 0755 /lib/preinit/99_sys_failsafe_guard 2>/dev/null
}

remove_failsafe_boot_guard() {
    rm -f /lib/preinit/99_sys_failsafe_guard /overlay/upper/lib/preinit/99_sys_failsafe_guard 2>/dev/null || true
}

sync_failsafe_boot_guard() {
    load_config
    local dur_en cbg_mode
    dur_en=$(get_config_value "DURESS_ENABLED" "0")
    cbg_mode=$(get_config_value "COLD_BOOT_GUARD" "off")
    if [ "$dur_en" = "1" ] || [ "$cbg_mode" = "discreet_standby" ] || [ "$cbg_mode" = "smart_standby" ] || [ "$cbg_mode" = "deadman_10m" ]; then
        install_failsafe_boot_guard
    else
        remove_failsafe_boot_guard
    fi
}

secure_overwrite_file() {
    local target="$1"
    [ -e "$target" ] || return 0
    if [ -f "$target" ]; then
        dd if=/dev/urandom of="$target" bs=1024 count=4 conv=notrunc 2>/dev/null || true
        : > "$target"
        sync 2>/dev/null || true
        rm -f "$target" 2>/dev/null || true
    elif [ -d "$target" ]; then
        find "$target" -type f 2>/dev/null | while IFS= read -r _f; do
            dd if=/dev/urandom of="$_f" bs=1024 count=4 conv=notrunc 2>/dev/null || true
            : > "$_f"
            sync 2>/dev/null || true
            rm -f "$_f" 2>/dev/null || true
        done
        rm -rf "$target" 2>/dev/null || true
    fi
}

secure_flash_erase_overlay() {
    local do_balloon="${1:-0}"
    # Safeguard 3: Best-effort file overwrite + flash-balloon pass (NAND/NOR wear-leveling may retain unallocated blocks; full factory reset recommended for maximum assurance)
    for _tgt in \
        /etc/wgopilot/vault \
        /etc/wgopilot/.shadow_good \
        /etc/wgopilot/.tx_journal \
        /etc/wgopilot/wg_config \
        /etc/wgopilot/ovpn_config \
        /etc/wgopilot.conf \
        /etc/wgopilot/wgopilot.conf \
        /etc/wgopilot_devices.conf \
        /etc/wgopilot_devices_blocked.conf \
        /etc/wgopilot_devices_strict.conf \
        /etc/wgopilot_links.conf; do
        secure_overwrite_file "$_tgt"
    done
    sync 2>/dev/null || true

    if [ "$do_balloon" = "1" ] && [ -d /overlay ]; then
        fstrim /overlay 2>/dev/null || true
        local free_kb
        free_kb=$(df -k /overlay 2>/dev/null | awk 'NR==2 {print $4}')
        free_kb=${free_kb:-0}
        if [ "$free_kb" -gt 1024 ] 2>/dev/null; then
            local usable_kb=$((free_kb - 512))
            [ "$usable_kb" -gt 6144 ] && usable_kb=6144
            local blocks=$((usable_kb / 64))
            if [ "$blocks" -gt 0 ]; then
                dd if=/dev/urandom of=/overlay/.sys_gc_balloon bs=64k count="$blocks" 2>/dev/null || true
                sync 2>/dev/null || true
                rm -f /overlay/.sys_gc_balloon 2>/dev/null || true
                fstrim /overlay 2>/dev/null || true
                sync 2>/dev/null || true
            fi
        fi
    fi
}

detect_upstream_wan_mac() {
    local wan_gw wan_dev wan_mac=""
    wan_gw="${WAN_GW:-$(detect_wan_gw --refresh 2>/dev/null)}"
    wan_gw="${wan_gw:-$(ip route show table 100 default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')}"
    wan_gw="${wan_gw:-$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')}"
    wan_gw="${wan_gw:-$(uci -q get network.wan.gateway 2>/dev/null)}"
    wan_dev="$(ip route show table 100 default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')"
    [ -z "$wan_dev" ] && wan_dev="$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="dev" && $(i+1)!~"^(wg|tun)") {print $(i+1); exit}}')"
    [ -z "$wan_dev" ] && wan_dev="$(uci -q get network.wan.device 2>/dev/null || uci -q get network.wan.ifname 2>/dev/null || echo wan)"

    if [ -n "$wan_gw" ]; then
        ping -c 1 -W 1 "$wan_gw" >/dev/null 2>&1 || true
        wan_mac=$(ip neigh show "$wan_gw" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="lladdr") {print tolower($(i+1)); exit}}')
    fi
    if [ -z "$wan_mac" ] && [ -n "$wan_dev" ]; then
        wan_mac=$(ip neigh show dev "$wan_dev" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="lladdr") {print tolower($(i+1)); exit}}')
    fi
    if [ -z "$wan_mac" ]; then
        wan_mac=$(ip neigh show dev "${wan_dev:-wan}" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="lladdr") {print tolower($(i+1)); exit}}')
    fi
    if [ -z "$wan_mac" ] && [ -n "$wan_dev" ] && command -v iw >/dev/null 2>&1; then
        wan_mac=$(iw dev "$wan_dev" link 2>/dev/null | awk '/Connected to/{print tolower($3); exit}')
    fi
    if [ -z "$wan_mac" ]; then
        wan_mac=$(arp -n 2>/dev/null | awk -v dev="${wan_dev:-wan}" 'index($0, dev) && $4 ~ /:/ {print tolower($4); exit}')
    fi
    printf '%s' "$wan_mac"
}

verify_trusted_wan_anchor() {
    local anchor_f="${DIR_VAULT:-/etc/wgopilot/vault}/wan_anchor.dat"
    [ -f "$anchor_f" ] || return 1
    local a_salt a_hash cur_mac cand_h
    a_salt=$(cut -d':' -f1 "$anchor_f" 2>/dev/null)
    a_hash=$(cut -d':' -f2 "$anchor_f" 2>/dev/null)
    [ -n "$a_salt" ] && [ -n "$a_hash" ] || return 1
    cur_mac=$(detect_upstream_wan_mac)
    [ -n "$cur_mac" ] || return 1
    cand_h=$(sha256_digest "${a_salt}:${cur_mac}")
    [ "$cand_h" = "$a_hash" ] && return 0
    return 1
}

write_trusted_wan_anchor() {
    local wan_mac="$1"
    [ -n "$wan_mac" ] || return 1
    local v_dir="${DIR_VAULT:-/etc/wgopilot/vault}"
    local salt h_mac
    salt=$(_cs_rand_hex 8) || salt=""
    if [ "${#salt}" -ne 16 ]; then
        return 1
    fi
    h_mac=$(sha256_digest "${salt}:${wan_mac}")
    mkdir -p "$v_dir" 2>/dev/null || true
    printf '%s:%s\n' "$salt" "$h_mac" > "${v_dir}/wan_anchor.dat"
    chmod 0600 "${v_dir}/wan_anchor.dat" 2>/dev/null || true
}

restore_from_boot_standby() {
    local mode_lbl="${1:-smart_standby}"
    logger -t wgopilot "Smart Standby (${mode_lbl}): Trusted upstream WAN Gateway MAC verified. Restoring normal operation."
    rm -f /tmp/wgopilot_standby_paused /tmp/wgopilot_deadman_boot.expires 2>/dev/null
    echo 1 > /tmp/wgopilot_boot_confirmed 2>/dev/null
    local prev_disc prev_ks prev_int_down auto_conn
    prev_disc=$(get_config_value "PREV_BOOT_DISCREET_MODE" "0")
    prev_ks=$(get_config_value "PREV_BOOT_KILL_SWITCH" "")
    prev_int_down=$(get_config_value "PREV_BOOT_INTENTIONALLY_DOWN" "0")
    auto_conn=$(get_config_value "AUTO_CONNECT" "1")
    set_config_value "DISCREET_MODE" "${prev_disc:-0}"
    apply_discreet_mode "${prev_disc:-0}"
    restore_hidden_net_stanzas
    if [ -n "$prev_ks" ]; then
        set_config_value "KILL_SWITCH" "$prev_ks"
        set_killswitch_state "$prev_ks" 1 >/dev/null 2>&1 || true
    fi
    /etc/init.d/network reload >/dev/null 2>&1 || true
    # Restore Domain Bypass, Domestic Bypass, DNS Shield, Split-Tunnel, Cache, Servers & Port Forwarding deferred during standby
    if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] && [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
        if ! ls /tmp/dnsmasq*.d/wgopilot_bypass.conf >/dev/null 2>&1; then
            sh "${HELPERS_DIR}/domain_bypass.sh" --apply >/dev/null 2>&1 || true
        fi
    fi
    local _r_dom_byp
    _r_dom_byp=$(get_config_value "DOMESTIC_BYPASS_COUNTRY" "off")
    if [ -n "$_r_dom_byp" ] && [ "$_r_dom_byp" != "off" ]; then
        if ! ls /tmp/dnsmasq*.d/wgopilot_domestic.conf >/dev/null 2>&1; then
            do_domestic_bypass "$_r_dom_byp" >/dev/null 2>&1 || true
        fi
    fi
    local _r_dns_sh
    _r_dns_sh=$(get_config_value "DNS_SHIELD_MODE" "off")
    if [ -n "$_r_dns_sh" ] && [ "$_r_dns_sh" != "off" ]; then
        if ! ls /tmp/dnsmasq*.d/wgopilot_shield.conf >/dev/null 2>&1; then
            local _r_dns_sh_url
            _r_dns_sh_url=$(get_config_value "DNS_SHIELD_URL" "")
            ( sh "${HELPERS_DIR}/censorship_shield.sh" --dns-shield "$_r_dns_sh" "$_r_dns_sh_url" >/dev/null 2>&1 || true ) </dev/null >/dev/null 2>&1 &
        fi
    fi
    if [ -f "${HELPERS_DIR}/split_tunnel.sh" ]; then
        if [ -s "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" ] || \
           [ -s "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" ] || \
           [ -s "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" ] || \
           [ -e "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ] || \
           [ -s "${PATH_IFACE_BYPASS_CONF:-/etc/wgopilot_iface_bypass.conf}" ] || \
           [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || \
           uci -q show firewall 2>/dev/null | grep -q 'VPN-Bypass'; then
            sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1 || true
        fi
    fi
    local _r_cache_dir="${DIR_CACHE:-/tmp/wgopilot_cache}"
    local _r_prof=""
    command -v get_active_session_var >/dev/null 2>&1 && _r_prof=$(get_active_session_var "ACTIVE_PROFILE" 2>/dev/null)
    [ -z "$_r_prof" ] && command -v get_active_session_var >/dev/null 2>&1 && _r_prof=$(get_active_session_var "LAST_PROFILE" 2>/dev/null)
    if [ ! -s "${_r_cache_dir}/countries_sorted.txt" ] && [ -f "${HELPERS_DIR}/build_cache.sh" ]; then
        if [ "$(get_gate_select_mode 2>/dev/null)" != "custom" ] && [ -z "$_r_prof" ]; then
            if ! command -v is_provider_automated >/dev/null 2>&1 || is_provider_automated "${PROVIDER:-nordvpn}"; then
                sh "${HELPERS_DIR}/build_cache.sh" >/dev/null 2>&1 &
            fi
        fi
    fi
    local _r_srv_en _r_srv_ovpn_en
    _r_srv_en=$(get_config_value "SERVER_ENABLED" "0")
    _r_srv_ovpn_en=$(get_config_value "SERVER_OVPN_ENABLED" "0")
    if { [ "$_r_srv_en" = "1" ] || [ "$_r_srv_ovpn_en" = "1" ]; } && [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        (
            [ "$_r_srv_en" = "1" ] && sh "${HELPERS_DIR}/server_manager.sh" --start >/dev/null 2>&1 || true
            [ "$_r_srv_ovpn_en" = "1" ] && sh "${HELPERS_DIR}/server_manager.sh" --start-ovpn-server >/dev/null 2>&1 || true
        ) </dev/null >/dev/null 2>&1 &
    fi
    if [ "$(get_config_value "PORT_FORWARD_ENABLED" "0")" = "1" ] && [ -f "${HELPERS_DIR}/port_forward.sh" ]; then
        ( sh "${HELPERS_DIR}/port_forward.sh" --daemon >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
    fi
    if [ "${prev_int_down:-0}" != "1" ] && [ "${auto_conn:-1}" != "0" ]; then
        set_config_value "VPN_INTENTIONALLY_DOWN" "0"
        VPN_INTENTIONALLY_DOWN="0"
        local _r_act_proto _r_tun_proto
        _r_act_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
        _r_tun_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
        if { [ "$_r_act_proto" = "ovpn" ] || case "$_r_tun_proto" in openvpn*) true ;; *) false ;; esac; } && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
            ( export WGOPILOT_NO_TUI=1; sh "${HELPERS_DIR}/openvpn_engine.sh" --up >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
        elif [ "$(get_config_value "PROVIDER_CONFIGURED" "0")" = "1" ] || \
             [ -n "$(get_config_value "ACTIVE_PROFILE" "")" ] || \
             [ -n "$(get_active_session_var "ACTIVE_PROFILE" 2>/dev/null)" ] || \
             [ -n "$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)" ] || \
             [ -n "$(get_active_session_var "LAST_HOSTNAME" 2>/dev/null)" ] || \
             [ -n "$(get_active_session_var "LAST_TARGET" 2>/dev/null)" ] || \
             [ -n "$(get_active_session_var "LAST_PROFILE" 2>/dev/null)" ] || \
             [ -n "$(get_config_value "LAST_HOSTNAME" "")" ] || \
             [ -n "$(get_config_value "LAST_TARGET" "")" ] || \
             [ -n "$(get_config_value "LAST_PROFILE" "")" ]; then
            ( export WGOPILOT_NO_TUI=1; connect_vpn >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
        fi
    fi
    local cal_en
    cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
    if [ "$cal_en" = "1" ] && [ -s /etc/wgopilot/vault/.cal_crc.bin ]; then
        sh /usr/share/wgopilot/helpers/censorship_shield.sh --cover-audit-send notify >/dev/null 2>&1 &
    fi
}

do_cold_boot_guard() {
    local mode="$1"
    load_config
    case "$mode" in
        status)
            local cbg_m
            cbg_m=$(get_config_value "COLD_BOOT_GUARD" "off")
            local deadman_active=false deadman_remaining=0
            if deadman_remaining=$(_cs_deadman_remaining); then
                deadman_active=true
            else
                deadman_remaining=0
            fi
            printf '{"status":"ok","cold_boot_guard":"%s","deadman_active":%s,"deadman_remaining":%d}\n' \
                "$(jesc "$cbg_m")" "$deadman_active" "$deadman_remaining"
            return 0
            ;;
        confirm)
            touch /tmp/wgopilot_boot_confirmed 2>/dev/null
            if [ -f /tmp/wgopilot_deadman_boot.pid ]; then
                local bpid
                bpid=$(cat /tmp/wgopilot_deadman_boot.pid 2>/dev/null | tr -dc '0-9')
                [ -n "$bpid" ] && kill "$bpid" 2>/dev/null || true
                rm -f /tmp/wgopilot_deadman_boot.pid 2>/dev/null
            fi
            rm -f /tmp/wgopilot_deadman_boot.expires 2>/dev/null
            printf '{"status":"ok","message":"Boot dead-man countdown disarmed. System access confirmed."}\n'
            return 0
            ;;
        off|discreet_standby)
            set_config_value "COLD_BOOT_GUARD" "$mode"
            sync_failsafe_boot_guard
            if [ "$mode" != "off" ]; then
                uci -q set system.@system[0].ttylogin='1'
                uci -q commit system 2>/dev/null || true
            fi
            printf '{"status":"ok","cold_boot_guard":"%s","message":"Boot Standby Guard configured to %s."}\n' "$mode" "$mode"
            return 0
            ;;
        smart_standby|deadman_10m)
            local wan_mac=""
            wan_mac=$(detect_upstream_wan_mac)
            if [ -z "$wan_mac" ] && [ "$mode" = "smart_standby" ]; then
                printf '{"status":"error","message":"Unable to detect upstream WAN Gateway MAC. Connect WAN cable and try again."}\n'
                return 1
            fi
            if [ -n "$wan_mac" ]; then
                write_trusted_wan_anchor "$wan_mac"
            fi
            set_config_value "COLD_BOOT_GUARD" "$mode"
            sync_failsafe_boot_guard
            uci -q set system.@system[0].ttylogin='1'
            uci -q commit system 2>/dev/null || true
            if [ "$mode" = "deadman_10m" ]; then
                printf '{"status":"ok","cold_boot_guard":"deadman_10m","message":"Smart Location-Aware + 10-Min Unattended Reset active (anchored to home WAN MAC %s)."}\n' "${wan_mac:-existing}"
            else
                printf '{"status":"ok","cold_boot_guard":"smart_standby","message":"Smart Location-Aware Cold-Boot Guard active (anchored to WAN MAC %s)."}\n' "$wan_mac"
            fi
            return 0
            ;;
        *)
            printf '{"status":"error","message":"Invalid mode. Use: off | discreet_standby | smart_standby | deadman_10m | confirm | status"}\n'
            return 1
            ;;
    esac
}

do_on_boot_guard() {
    load_config
    local cbg_m
    cbg_m=$(get_config_value "COLD_BOOT_GUARD" "off")
    case "$cbg_m" in
        smart_standby|deadman_10m)
            if [ ! -s "${DIR_VAULT:-/etc/wgopilot/vault}/wan_anchor.dat" ]; then
                if [ "$(get_config_value "STEALTH_ACK" "0")" != "1" ]; then
                    logger -t wgopilot "Boot Guard (${cbg_m}): No trusted WAN anchor enrolled and STEALTH_ACK=0; resetting COLD_BOOT_GUARD to off."
                    set_config_value "COLD_BOOT_GUARD" "off"
                    return 0
                else
                    local boot_mac
                    boot_mac=$(detect_upstream_wan_mac)
                    if [ -n "$boot_mac" ]; then
                        write_trusted_wan_anchor "$boot_mac"
                    else
                        return 0
                    fi
                fi
            fi
            local matched=0 w_wait=0
            while [ "$w_wait" -lt 10 ]; do
                if verify_trusted_wan_anchor; then
                    matched=1
                    break
                fi
                sleep 1
                w_wait=$((w_wait + 1))
            done
            if [ "$matched" -eq 1 ]; then
                logger -t wgopilot "Smart Standby (${cbg_m}): Trusted WAN Gateway MAC verified immediately on boot."
                rm -f /tmp/wgopilot_standby_paused 2>/dev/null
                echo 1 > /tmp/wgopilot_boot_confirmed 2>/dev/null
                local cal_en
                cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
                if [ "$cal_en" = "1" ] && [ -s /etc/wgopilot/vault/.cal_crc.bin ]; then
                    sh /usr/share/wgopilot/helpers/censorship_shield.sh --cover-audit-send notify >/dev/null 2>&1 &
                fi
                return 0
            fi
            # Upstream modem/router may still be booting after a power outage (or router was moved).
            # Enter protective Cover Standby now, and keep polling verify_trusted_wan_anchor with 10s->30s->60s backoff for 10 minutes!
            logger -t wgopilot "Boot Guard (${cbg_m}): Upstream WAN MAC not yet detected. Entering protective Cover Standby and polling for 10m."
            local cur_mac
            cur_mac=$(detect_upstream_wan_mac 2>/dev/null)
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "BOOT_GUARD" "${cur_mac:-WAN}" "Cold Boot Guard engaged protective Cover Standby"
            local cur_disc cur_ks cur_int_down cur_proto
            cur_disc=$(get_config_value "DISCREET_MODE" "0")
            cur_ks=$(get_config_value "KILL_SWITCH" "1")
            cur_int_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
            cur_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
            set_config_value "PREV_BOOT_DISCREET_MODE" "${cur_disc:-0}"
            set_config_value "PREV_BOOT_KILL_SWITCH" "${cur_ks:-1}"
            set_config_value "PREV_BOOT_INTENTIONALLY_DOWN" "${cur_int_down:-0}"
            echo 1 > /tmp/wgopilot_standby_paused 2>/dev/null
            set_config_value "DISCREET_MODE" "1"
            apply_discreet_mode 1
            disconnect_vpn 0 >/dev/null 2>&1 || true
            if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
            fi
            [ "$cur_proto" = "ovpn" ] && set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
            backup_and_hide_net_stanzas
            rm -f /tmp/wgopilot_boot_confirmed 2>/dev/null
            if [ "$cbg_m" = "deadman_10m" ]; then
                local _up_now exp
                _up_now=$(_cs_up_sec)
                if [ -n "$_up_now" ]; then
                    exp=$(( _up_now + 600 ))
                else
                    exp=$(( $(date +%s 2>/dev/null || echo 0) + 600 ))
                fi
                echo "$exp" > /tmp/wgopilot_deadman_boot.expires 2>/dev/null
            fi
            (
                local elapsed=0 poll_sec=10
                while [ "$elapsed" -lt 600 ]; do
                    if [ "$elapsed" -lt 60 ]; then
                        poll_sec=10
                    elif [ "$elapsed" -lt 180 ]; then
                        poll_sec=30
                    else
                        poll_sec=60
                    fi
                    if [ $((elapsed + poll_sec)) -gt 600 ]; then
                        poll_sec=$((600 - elapsed))
                    fi
                    sleep "$poll_sec"
                    elapsed=$((elapsed + poll_sec))
                    if [ -f /tmp/wgopilot_boot_confirmed ]; then
                        rm -f /tmp/wgopilot_deadman_boot.pid /tmp/wgopilot_deadman_boot.expires 2>/dev/null
                        exit 0
                    fi
                    if verify_trusted_wan_anchor; then
                        restore_from_boot_standby "$cbg_m"
                        rm -f /tmp/wgopilot_deadman_boot.pid /tmp/wgopilot_deadman_boot.expires 2>/dev/null
                        exit 0
                    fi
                done
                if [ "$cbg_m" = "deadman_10m" ] && [ ! -f /tmp/wgopilot_boot_confirmed ]; then
                    if verify_trusted_wan_anchor; then
                        restore_from_boot_standby "$cbg_m"
                    else
                        logger -t wgopilot "Boot dead-man expired after 10m without trusted WAN MAC or admin login. Triggering zero-trace removal."
                        sh /usr/share/wgopilot/helpers/censorship_shield.sh --trigger-boot-deadman >/dev/null 2>&1
                    fi
                fi
                rm -f /tmp/wgopilot_deadman_boot.pid /tmp/wgopilot_deadman_boot.expires 2>/dev/null
            ) >/dev/null 2>&1 &
            echo $! > /tmp/wgopilot_deadman_boot.pid 2>/dev/null
            ;;
        discreet_standby)
            local cur_mac
            cur_mac=$(detect_upstream_wan_mac 2>/dev/null)
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "BOOT_GUARD" "${cur_mac:-WAN}" "Cold Boot Guard engaged protective Cover Standby"
            local cur_ks_ds cur_id_ds cur_proto_ds
            cur_ks_ds=$(get_config_value "KILL_SWITCH" "1")
            cur_id_ds=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
            cur_proto_ds=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
            set_config_value "PREV_BOOT_KILL_SWITCH" "${cur_ks_ds:-1}"
            set_config_value "PREV_BOOT_INTENTIONALLY_DOWN" "${cur_id_ds:-0}"
            echo 1 > /tmp/wgopilot_standby_paused 2>/dev/null
            set_config_value "DISCREET_MODE" "1"
            apply_discreet_mode 1
            disconnect_vpn 0 >/dev/null 2>&1 || true
            if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
            fi
            [ "$cur_proto_ds" = "ovpn" ] && set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
            ;;
        *)
            ;;
    esac
}

install_duress_login_hooks() {
    local ssh_en="${1:-0}"
    ensure_polymorphic_names
    ensure_cache_clear_cgi
    local _idh_dm
    _idh_dm=$(get_config_value "DISCREET_MODE" "0")
    if [ "$_idh_dm" = "1" ]; then
        _install_cover_duress_preload
    fi

    if [ "$ssh_en" = "1" ]; then
        mkdir -p /etc/profile.d 2>/dev/null
        cat <<SSHEOF > /etc/profile.d/99-sys-net-env.sh
if [ -n "\$SSH_CONNECTION" ]; then
    if logread 2>/dev/null | tail -n 30 | grep "dropbear\[\$PPID\]" | grep -q "Password auth succeeded"; then
        if [ -x "${POLY_WRAPPER}" ]; then
            "${POLY_WRAPPER}" --trigger-ssh-duress >/dev/null 2>&1
        fi
    fi
fi
SSHEOF
        chmod 644 /etc/profile.d/99-sys-net-env.sh 2>/dev/null
    else
        rm -f /etc/profile.d/99-sys-net-env.sh 2>/dev/null
    fi
}

remove_duress_login_hooks() {
    rm -f /etc/profile.d/99-sys-net-env.sh /tmp/.sys_auth_rl* /tmp/.duress_rl_global /tmp/.sys_btn_clicks 2>/dev/null
    _remove_cover_duress_preload 2>/dev/null || true
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ "$(get_config_value "COVER_AUDIT_LOG" "0")" = "1" ]; then
        ensure_cache_clear_cgi 2>/dev/null || true
    else
        rm -f /www/cgi-bin/sys-auth-check 2>/dev/null || true
    fi
    sync_failsafe_boot_guard 2>/dev/null || true
    remove_button_trigger_hooks 2>/dev/null || true
    if [ -f "$DURESS_ORIG_SHADOW_FILE" ]; then
        local orig_h act_h
        orig_h=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
        act_h=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
        if [ -n "$orig_h" ] && [ -n "$act_h" ]; then
            set_root_shadow_hash "$orig_h" "$act_h" || true
        fi
        rm -f "$DURESS_ORIG_SHADOW_FILE" "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null
    fi
    local cron_f="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
    if [ -f "$cron_f" ]; then
        local tmp_cr="${cron_f}.tmp.$$" _grc=0
        grep -v "periodic-capsule-sync" "$cron_f" > "$tmp_cr" 2>/dev/null || _grc=$?
        if [ "$_grc" -gt 1 ]; then
            rm -f "$tmp_cr" 2>/dev/null
            return 1
        fi
        mv -f "$tmp_cr" "$cron_f" 2>/dev/null || { rm -f "$tmp_cr" 2>/dev/null; return 1; }
        /etc/init.d/cron reload >/dev/null 2>&1 || true
    fi
}

install_button_trigger_hooks() {
    local b_mode="${1:-off}"
    if [ "$b_mode" = "off" ] || [ -z "$b_mode" ]; then
        remove_button_trigger_hooks
        return 0
    fi
    ensure_polymorphic_names
    mkdir -p /etc/rc.button 2>/dev/null
    local btn_f
    for btn_f in /etc/rc.button/wps /etc/rc.button/BTN_0 /etc/rc.button/BTN_1 /etc/rc.button/switch; do
        if [ -f "$btn_f" ]; then
            sed -i '/# SYS-BTN-HOOK-START/,/# SYS-BTN-HOOK-END/d' "$btn_f" 2>/dev/null
            sed -i '/# WGOPILOT-BTN-START/,/# WGOPILOT-BTN-END/d' "$btn_f" 2>/dev/null
        else
            printf '#!/bin/sh\n# SYS-CREATED-BTN\n' > "$btn_f"
            chmod 755 "$btn_f" 2>/dev/null
        fi
        local tmp_b="${btn_f}.tmp.$$"
        awk -v pw="$POLY_WRAPPER" '
            NR==1 {
                print $0
                print "# SYS-BTN-HOOK-START"
                print "if [ \"$ACTION\" = \"released\" ] && [ -x \"" pw "\" ]; then"
                print "    if [ -r /proc/uptime ]; then"
                print "        read -r _now_s _ < /proc/uptime 2>/dev/null || _now_s=0"
                print "        _now_s=\"${_now_s%%.*}\""
                print "    else"
                print "        _now_s=$(date +%s 2>/dev/null || echo 0)"
                print "    fi"
                print "    case \"$_now_s\" in '\'''\''|*[!0-9]*) _now_s=0 ;; esac"
                print "    _f_ts=0; _cnt=0"
                print "    if [ -f /tmp/.sys_btn_clicks ]; then"
                print "        _f_ts=$(awk '\''{print $1}'\'' /tmp/.sys_btn_clicks 2>/dev/null || echo 0)"
                print "        _cnt=$(awk '\''{print $2}'\'' /tmp/.sys_btn_clicks 2>/dev/null || echo 0)"
                print "    fi"
                print "    case \"$_f_ts\" in '\'''\''|*[!0-9]*) _f_ts=0 ;; esac"
                print "    case \"$_cnt\" in '\'''\''|*[!0-9]*) _cnt=0 ;; esac"
                print "    if [ \"$_now_s\" -ge \"$_f_ts\" ] 2>/dev/null && [ $((_now_s - _f_ts)) -le 5 ] 2>/dev/null && [ \"$_f_ts\" -gt 0 ] 2>/dev/null; then"
                print "        _cnt=$((_cnt + 1))"
                print "    else"
                print "        _f_ts=\"$_now_s\"; _cnt=1"
                print "    fi"
                print "    printf \"%s %s\\n\" \"$_f_ts\" \"$_cnt\" > /tmp/.sys_btn_clicks 2>/dev/null"
                print "    if [ \"$_cnt\" -ge 3 ] 2>/dev/null; then"
                print "        rm -f /tmp/.sys_btn_clicks 2>/dev/null"
                print "        \"" pw "\" --fire-button-trigger >/dev/null 2>&1 &"
                print "        exit 0"
                print "    fi"
                print "fi"
                print "# SYS-BTN-HOOK-END"
                next
            }
            { print $0 }
        ' "$btn_f" > "$tmp_b" 2>/dev/null && mv "$tmp_b" "$btn_f" 2>/dev/null
        chmod 755 "$btn_f" 2>/dev/null
    done
}

remove_button_trigger_hooks() {
    rm -f /tmp/.sys_btn_clicks 2>/dev/null
    local btn_f
    for btn_f in /etc/rc.button/wps /etc/rc.button/BTN_0 /etc/rc.button/BTN_1 /etc/rc.button/switch; do
        [ -f "$btn_f" ] || continue
        sed -i '/# SYS-BTN-HOOK-START/,/# SYS-BTN-HOOK-END/d' "$btn_f" 2>/dev/null
        sed -i '/# WGOPILOT-BTN-START/,/# WGOPILOT-BTN-END/d' "$btn_f" 2>/dev/null
        if grep -qE '^# (SYS|WGOPILOT)-CREATED-BTN$' "$btn_f" 2>/dev/null; then
            local rem_lines
            rem_lines=$(grep -vE '^(#!/bin/sh|# (SYS|WGOPILOT)-CREATED-BTN|[[:space:]]*)$' "$btn_f" 2>/dev/null | wc -l | tr -dc '0-9')
            if [ "${rem_lines:-0}" -eq 0 ]; then
                rm -f "$btn_f" 2>/dev/null
            fi
        fi
    done
}

do_configure_button_trigger() {
    local mode
    mode=$(printf '%s' "${1:-off}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
    load_config
    case "$mode" in
        off|0|disable|disabled|false|"")
            mode="off"
            set_config_value "DURESS_BTN_MODE" "off"
            remove_button_trigger_hooks
            printf '{"status":"ok","duress_button_mode":"off","message":"Physical Router Button (WPS / Side Button 3-Press) trigger disabled."}\n'
            return 0
            ;;
        discreet|discreet_pause|pause)
            mode="discreet"
            set_config_value "DURESS_BTN_MODE" "discreet"
            install_button_trigger_hooks "discreet"
            printf '{"status":"ok","duress_button_mode":"discreet","message":"Physical Router Button 3-Press armed: Pressing WPS / Side Button 3x within 5 seconds activates Discreet Gateway Mode and pauses the VPN tunnel."}\n'
            return 0
            ;;
        clear_keys|clear)
            mode="clear_keys"
            set_config_value "DURESS_BTN_MODE" "clear_keys"
            install_button_trigger_hooks "clear_keys"
            printf '{"status":"ok","duress_button_mode":"clear_keys","message":"Physical Router Button 3-Press armed: Pressing WPS / Side Button 3x within 5 seconds clears all Hardware Vault credentials and tunnel profiles."}\n'
            return 0
            ;;
        duress_capsule|duress_uninstall|duress|uninstall)
            mode="duress_capsule"
            set_config_value "DURESS_BTN_MODE" "duress_capsule"
            install_button_trigger_hooks "duress_capsule"
            printf '{"status":"ok","duress_button_mode":"duress_capsule","message":"Physical Router Button 3-Press armed: Pressing WPS / Side Button 3x within 5 seconds triggers Emergency Encrypted Capsule Dispatch + Zero-Trace Removal."}\n'
            return 0
            ;;
        *)
            printf '{"status":"error","message":"Invalid button trigger mode. Choose off, discreet, clear_keys, or duress_capsule."}\n'
            return 1
            ;;
    esac
}

_do_fire_button_trigger_locked() {
    load_config
    local b_mode
    b_mode=$(get_config_value "DURESS_BTN_MODE" "off")
    case "$b_mode" in
        discreet|discreet_pause|pause)
            echo 1 > /tmp/wgopilot_standby_paused 2>/dev/null
            set_config_value "DISCREET_MODE" "1"
            apply_discreet_mode 1
            [ -f /usr/share/wgopilot/helpers/openvpn_engine.sh ] && sh /usr/share/wgopilot/helpers/openvpn_engine.sh --down >/dev/null 2>&1 || true
            if command -v safe_pkill_f >/dev/null 2>&1; then
                safe_pkill_f openvpn 2>/dev/null || true
            elif command -v pkill >/dev/null 2>&1; then
                pkill -f openvpn 2>/dev/null || true
            else
                killall openvpn 2>/dev/null || true
            fi
            ip link set dev tun_ovpn down 2>/dev/null || true
            if command -v disconnect_vpn >/dev/null 2>&1; then
                disconnect_vpn 0 >/dev/null 2>&1 || true
            else
                local vpn_if="${INTERFACE:-$(detect_interface 2>/dev/null)}"
                [ -n "$vpn_if" ] && ifdown "$vpn_if" >/dev/null 2>&1 || true
            fi
            backup_and_hide_net_stanzas >/dev/null 2>&1 || true
            printf '{"status":"ok","triggered":true,"mode":"discreet","message":"Discreet Gateway Mode activated and VPN paused via physical button trigger."}\n'
            return 0
            ;;
        clear_keys|clear)
            do_emergency_clear >/dev/null 2>&1 || true
            printf '{"status":"ok","triggered":true,"mode":"clear_keys","message":"Emergency Clear triggered via physical button: Hardware Vault credentials and tunnel profiles cleared."}\n'
            return 0
            ;;
        duress_capsule|duress_uninstall|duress|uninstall)
            remove_button_trigger_hooks
            _purge_web_and_luci_surfaces
            spawn_zero_trace_gc_runner
            printf '{"status":"ok","triggered":true,"mode":"duress_capsule","message":"Emergency Capsule Dispatch + Zero-Trace Removal triggered via physical button."}\n'
            return 0
            ;;
        *)
            printf '{"status":"ok","triggered":false,"mode":"off"}\n'
            return 0
            ;;
    esac
}

do_fire_button_trigger() {
    local _btn_lock="/tmp/.sys_btn_fire.lock"
    local _old_u _lpid _btn_prev_traps _rc=0
    local _nw _mt
    _old_u=$(umask)
    umask 077
    if ! mkdir "$_btn_lock" 2>/dev/null; then
        umask "$_old_u"
        _lpid=""
        [ -f "${_btn_lock}/pid" ] && read -r _lpid < "${_btn_lock}/pid" 2>/dev/null
        _lpid=$(printf '%s' "$_lpid" | tr -dc '0-9')
        if [ -n "$_lpid" ] && ! kill -0 "$_lpid" 2>/dev/null; then
            rm -rf "$_btn_lock" 2>/dev/null
        elif [ -z "$_lpid" ]; then
            _nw=$(date +%s 2>/dev/null | tr -dc '0-9')
            _mt=$(date -r "$_btn_lock" +%s 2>/dev/null | tr -dc '0-9')
            [ -n "$_nw" ] && [ -n "$_mt" ] && [ "$_nw" -ge "$_mt" ] 2>/dev/null && [ $((_nw - _mt)) -ge 30 ] 2>/dev/null && rm -rf "$_btn_lock" 2>/dev/null
        fi
        umask 077
        mkdir "$_btn_lock" 2>/dev/null || {
            umask "$_old_u"
            printf '{"status":"ok","triggered":false,"busy":true}\n'
            return 0
        }
    fi
    printf '%s\n' "$$" > "${_btn_lock}/pid" 2>/dev/null
    umask "$_old_u"
    _btn_prev_traps=$(trap 2>/dev/null)
    trap 'rm -rf "$_btn_lock" 2>/dev/null; trap - EXIT INT TERM; [ -n "${_btn_prev_traps:-}" ] && eval "$_btn_prev_traps"; exit 130' INT
    trap 'rm -rf "$_btn_lock" 2>/dev/null; trap - EXIT INT TERM; [ -n "${_btn_prev_traps:-}" ] && eval "$_btn_prev_traps"; exit 143' TERM
    trap 'rm -rf "$_btn_lock" 2>/dev/null' EXIT

    _do_fire_button_trigger_locked || _rc=$?

    rm -rf "$_btn_lock" 2>/dev/null
    trap - EXIT INT TERM
    [ -n "${_btn_prev_traps:-}" ] && eval "$_btn_prev_traps"
    return "$_rc"
}

do_isolate_lan() {
    local state="${1:-on}"
    local p443="${2:-1}"
    if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        sh "${HELPERS_DIR}/server_manager.sh" --isolate-lan "$state" "$p443"
        return $?
    fi
    printf '{"status":"error","message":"server_manager.sh helper not found."}\n'
    return 1
}

get_domestic_country_info() {
    local cc="$1"
    case "$cc" in
        ir) echo "Iran (.ir + Domestic Banking, Payments & Portals)|ir shaparak.ir snapp.ir digikala.com aparat.com divar.ir bmi.ir mellatbank.ir tejaratbank.ir" ;;
        cn) echo "China (.cn + Domestic Payments, Messaging & Portals)|cn com.cn net.cn org.cn gov.cn edu.cn baidu.com qq.com weixin.qq.com taobao.com tmall.com jd.com alipay.com weibo.com bilibili.com 163.com 126.com douyin.com zhihu.com" ;;
        ru) echo "Russia (.ru/.su + Domestic Gov, Banking & Portals)|ru su yandex.ru yandex.net gosuslugi.ru sberbank.ru vk.com vkontakte.ru ozon.ru wildberries.ru mail.ru tbank.ru vtb.ru mos.ru" ;;
        mm) echo "Myanmar (.mm + Domestic Mobile Payments & Banking)|mm com.mm net.mm org.mm gov.mm kbzpay.com kbzbank.com wavemoney.com.mm cbpay.com.mm" ;;
        by) echo "Belarus (.by + Domestic Banking, Payments & Portals)|by gov.by belarusbank.by priorbank.by onliner.by kufar.by tut.by" ;;
        tr) echo "Turkiye (.tr + Domestic Gov, Banking & Commerce)|tr gov.tr com.tr net.tr org.tr turkiye.gov.tr garantibbva.com.tr isbank.com.tr ziraatbank.com.tr trendyol.com sahibinden.com hepsiburada.com" ;;
        vn) echo "Vietnam (.vn + Domestic Gov, Banking & Messaging)|vn gov.vn com.vn net.vn zalo.me vnexpress.net vietcombank.com.vn techcombank.com.vn shopee.vn tiki.vn" ;;
        cu) echo "Cuba (.cu + Domestic Telecom, Payments & Portals)|cu gov.cu sld.cu etecsa.cu transfermovil.cu enzona.net cubadebate.cu" ;;
        ve) echo "Venezuela (.ve + Domestic Gov, Banking & Portals)|ve gob.ve com.ve patria.org.ve banesco.com mercantilbanco.com bancodevenezuela.com" ;;
        *)  return 1 ;;
    esac
    return 0
}

do_domestic_bypass() {
    local cc
    cc=$(printf '%s' "${1:-off}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
    load_config
    local dom_file="/tmp/dnsmasq.d/wgopilot_domestic.conf"
    mkdir -p /tmp/dnsmasq.d 2>/dev/null

    case "$cc" in
        off|0|disable|false|none|"")
            set_config_value "DOMESTIC_BYPASS_COUNTRY" "off"
            rm -f "$dom_file" 2>/dev/null
            for _d in /tmp/dnsmasq.*.d; do
                [ -d "$_d" ] && rm -f "${_d}/wgopilot_domestic.conf" 2>/dev/null
            done
            if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
                nft flush set inet fw4 wan_bypass_v4 2>/dev/null || true
                nft flush set inet fw4 wan_bypass_v6 2>/dev/null || true
            elif command -v ipset >/dev/null 2>&1; then
                ipset flush wan_bypass_v4 2>/dev/null || true
            fi
            local _usr_dom_conf="${DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
            if [ ! -s "$_usr_dom_conf" ] || ! grep -qvE '^[[:space:]]*(#|$)' "$_usr_dom_conf" 2>/dev/null; then
                if command -v clear_all_bypass_rules >/dev/null 2>&1; then
                    clear_all_bypass_rules >/dev/null 2>&1 || true
                elif [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
                    ( WGOPILOT_SOURCE_ONLY=1 . "${HELPERS_DIR}/domain_bypass.sh" 2>/dev/null && clear_all_bypass_rules >/dev/null 2>&1 ) || \
                        sh "${HELPERS_DIR}/domain_bypass.sh" --clear >/dev/null 2>&1 || true
                fi
            elif [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
                sh "${HELPERS_DIR}/domain_bypass.sh" --apply >/dev/null 2>&1 || true
            fi
            /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
            printf '{"status":"ok","domestic_bypass":"off","country_label":"Disabled","domains_count":0,"message":"Domestic Country Direct Bypass disabled (all traffic follows standard VPN/Split-Tunnel policy)."}\n'
            return 0
            ;;
    esac

    local c_info c_label c_doms
    if ! c_info=$(get_domestic_country_info "$cc"); then
        printf '{"status":"error","message":"Unsupported country code (%s). Supported codes: ir, cn, ru, mm, by, tr, vn, cu, ve, off."}\n' "$(jesc "$cc")"
        return 1
    fi
    c_label="${c_info%%|*}"
    c_doms="${c_info#*|}"

    # Ensure Table 100 & wan_bypass_v4 set exist via domain_bypass.sh if available
    if [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
        sh "${HELPERS_DIR}/domain_bypass.sh" --apply >/dev/null 2>&1 || true
    fi
    ensure_pbr_table_100 2>/dev/null || true
    local ipv6_mode
    ipv6_mode=$(get_config_value "IPV6_MODE" "block")
    local _fw_eng
    _fw_eng=$(detect_fw_engine 2>/dev/null)
    if [ "$_fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        nft add set inet fw4 wan_bypass_v4 '{ type ipv4_addr; flags timeout; }' 2>/dev/null || true
        if [ "$ipv6_mode" = "native" ]; then
            nft add set inet fw4 wan_bypass_v6 '{ type ipv6_addr; flags interval, timeout; timeout 2h; }' 2>/dev/null || true
        fi
    elif command -v ipset >/dev/null 2>&1; then
        ipset create wan_bypass_v4 hash:ip timeout 300 2>/dev/null || true
    fi

    local dm_ver sup_type=""
    dm_ver=$(dnsmasq -v 2>/dev/null | head -n2)
    if [ "$_fw_eng" = "fw4" ] && command -v nft >/dev/null 2>&1 && echo "$dm_ver" | grep -Eq '(^|[[:space:]])nftset([[:space:]]|$)'; then
        sup_type="nftset"
    elif command -v ipset >/dev/null 2>&1 && echo "$dm_ver" | grep -Eq '(^|[[:space:]])ipset([[:space:]]|$)'; then
        sup_type="ipset"
    fi

    local _wan_dns_list="" _ns_ip="" _ns_cnt=0
    if [ -s /tmp/resolv.conf.d/resolv.conf.auto ]; then
        for _ns_ip in $(awk '$1=="nameserver" && $2 != "" {gsub(/\r/,"",$2); print $2}' /tmp/resolv.conf.d/resolv.conf.auto 2>/dev/null); do
            case "$_ns_ip" in
                127.*|::1|0.0.0.0) continue ;;
            esac
            if is_valid_ipv4 "$_ns_ip" 2>/dev/null; then
                case " $_wan_dns_list " in
                    *" $_ns_ip "*) ;;
                    *)
                        _wan_dns_list="${_wan_dns_list:+${_wan_dns_list} }$_ns_ip"
                        _ns_cnt=$((_ns_cnt + 1))
                        [ "$_ns_cnt" -ge 2 ] && break
                        ;;
                esac
            fi
        done
    fi
    [ -z "$_wan_dns_list" ] && _wan_dns_list="1.1.1.1"

    local tmp_df="${dom_file}.tmp.$$"
    : > "$tmp_df"
    local cnt=0 d
    for d in $c_doms; do
        [ -z "$d" ] && continue
        cnt=$((cnt + 1))
        for _ns_ip in $_wan_dns_list; do
            printf 'server=/%s/%s\n' "$d" "$_ns_ip" >> "$tmp_df"
        done
        if [ "$sup_type" = "nftset" ]; then
            if [ "$ipv6_mode" = "native" ]; then
                printf 'nftset=/%s/4#inet#fw4#wan_bypass_v4,6#inet#fw4#wan_bypass_v6\n' "$d" >> "$tmp_df"
            else
                printf 'nftset=/%s/4#inet#fw4#wan_bypass_v4\n' "$d" >> "$tmp_df"
            fi
        elif [ "$sup_type" = "ipset" ]; then
            printf 'ipset=/%s/wan_bypass_v4\n' "$d" >> "$tmp_df"
        else
            printf '# domestic-bypass-domain: %s\n' "$d" >> "$tmp_df"
        fi
    done

    mv "$tmp_df" "$dom_file" 2>/dev/null
    chmod 644 "$dom_file" 2>/dev/null
    if command -v dnsmasq >/dev/null 2>&1 && ! dnsmasq --test >/dev/null 2>&1; then
        rm -f "$dom_file" 2>/dev/null
        printf '{"status":"error","message":"dnsmasq syntax validation failed for domestic bypass configuration."}\n'
        return 1
    fi
    for _d in /tmp/dnsmasq.*.d; do
        [ -d "$_d" ] && cp -f "$dom_file" "${_d}/wgopilot_domestic.conf" 2>/dev/null && chmod 644 "${_d}/wgopilot_domestic.conf" 2>/dev/null
    done
    set_config_value "DOMESTIC_BYPASS_COUNTRY" "$cc"
    /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true

    printf '{"status":"ok","domestic_bypass":"%s","country_label":"%s","domains_count":%d,"support_mode":"%s","message":"1-Click Domestic Country Services Direct enabled for %s (%d TLD/service rules in RAM /tmp/dnsmasq.d with 0 KB flash wear)."}\n' \
        "$(jesc "$cc")" "$(jesc "$c_label")" "$cnt" "$(jesc "${sup_type:-staged}")" "$(jesc "$c_label")" "$cnt"
    return 0
}

do_wan_mac_privacy() {
    local req_mode
    req_mode=$(printf '%s' "${1:-restore}" | tr -d '\r\n ')
    load_config

    local wan_dev cur_mac orig_mac
    local _wan_if=$(detect_wan_iface_name 2>/dev/null)
    [ -z "$_wan_if" ] && _wan_if="wan"
    wan_dev=$(detect_wan_dev 2>/dev/null)
    cur_mac=$(uci -q get "network.${_wan_if}.macaddr" 2>/dev/null)
    if [ -z "$cur_mac" ] && [ -n "$wan_dev" ]; then
        cur_mac=$(ip link show dev "$wan_dev" 2>/dev/null | awk '/link\/ether/ {print toupper($2); exit}')
    fi
    orig_mac=$(get_config_value "ORIG_WAN_MAC" "")
    if [ -z "$orig_mac" ] && [ -n "$cur_mac" ]; then
        orig_mac="$cur_mac"
        set_config_value "ORIG_WAN_MAC" "$orig_mac"
    fi

    local lc_mode
    lc_mode=$(printf '%s' "$req_mode" | tr 'A-Z' 'a-z')
    case "$lc_mode" in
        restore|default|factory|off|0)
            if [ -n "$orig_mac" ]; then
                uci set "network.${_wan_if}.macaddr"="$orig_mac" 2>/dev/null
            else
                uci -q delete "network.${_wan_if}.macaddr" 2>/dev/null
            fi
            uci commit network 2>/dev/null
            set_config_value "WAN_MAC_MODE" "default"
            set_config_value "WAN_MAC_CURRENT" "${orig_mac:-}"
            printf '{"status":"ok","wan_mac_mode":"default","wan_mac_current":"%s","wan_mac_orig":"%s","message":"Restored factory WAN MAC address (%s). Reload WAN interface if you want a new DHCP lease immediately."}\n' \
                "$(jesc "${orig_mac:-default}")" "$(jesc "${orig_mac:-}")" "$(jesc "${orig_mac:-default}")"
            return 0
            ;;
        random_client|random|client|apple|samsung|intel)
            local oui="F0:18:98"
            local r_hex b1 b2 b3 sel_idx
            r_hex=$(head -c 4 /dev/urandom 2>/dev/null | hexdump -v -e '/1 "%02X"' 2>/dev/null)
            [ -z "$r_hex" ] && r_hex="4A8B2C01"
            b1=$(printf '%s' "$r_hex" | cut -c1-2)
            b2=$(printf '%s' "$r_hex" | cut -c3-4)
            b3=$(printf '%s' "$r_hex" | cut -c5-6)
            sel_idx=$(( 0x$(printf '%s' "$r_hex" | cut -c7-8) % 4 )) 2>/dev/null || sel_idx=0
            case "$sel_idx" in
                0) oui="F0:18:98" ;; # Apple Laptop / iPhone
                1) oui="34:14:5F" ;; # Samsung Galaxy
                2) oui="8C:85:90" ;; # Intel Wi-Fi Client
                3) oui="BC:D0:74" ;; # Apple iPad / MacBook
            esac
            [ "$lc_mode" = "apple" ] && oui="F0:18:98"
            [ "$lc_mode" = "samsung" ] && oui="34:14:5F"
            [ "$lc_mode" = "intel" ] && oui="8C:85:90"
            local gen_mac="${oui}:${b1}:${b2}:${b3}"
            uci set "network.${_wan_if}.macaddr"="$gen_mac" 2>/dev/null
            uci commit network 2>/dev/null
            set_config_value "WAN_MAC_MODE" "random_client"
            set_config_value "WAN_MAC_CURRENT" "$gen_mac"
            printf '{"status":"ok","wan_mac_mode":"random_client","wan_mac_current":"%s","wan_mac_orig":"%s","message":"Applied consumer client WAN MAC address (%s) to blend in on hotel/ISP networks."}\n' \
                "$(jesc "$gen_mac")" "$(jesc "$orig_mac")" "$(jesc "$gen_mac")"
            return 0
            ;;
        *)
            local up_mac
            up_mac=$(printf '%s' "$req_mode" | tr 'a-z-' 'A-Z:')
            if ! is_valid_mac "$up_mac"; then
                printf '{"status":"error","message":"Invalid WAN MAC address (%s). Use random_client, restore, or a valid 6-byte hex MAC (e.g. F0:18:98:12:34:56)."}\n' "$(jesc "$req_mode")"
                return 1
            fi
            local first_byte="${up_mac%%:*}"
            if [ $(( 0x${first_byte} & 1 )) -ne 0 ] 2>/dev/null; then
                printf '{"status":"error","message":"Invalid WAN MAC address (%s): First octet must be unicast (even hex digit)."}\n' "$(jesc "$up_mac")"
                return 1
            fi
            uci set "network.${_wan_if}.macaddr"="$up_mac" 2>/dev/null
            uci commit network 2>/dev/null
            set_config_value "WAN_MAC_MODE" "custom"
            set_config_value "WAN_MAC_CURRENT" "$up_mac"
            printf '{"status":"ok","wan_mac_mode":"custom","wan_mac_current":"%s","wan_mac_orig":"%s","message":"Applied custom WAN MAC address (%s)."}\n' \
                "$(jesc "$up_mac")" "$(jesc "$orig_mac")" "$(jesc "$up_mac")"
            return 0
            ;;
    esac
}

do_periodic_capsule_sync() {
    local force_send="${1:-0}"
    load_config
    local dur_en
    dur_en=$(get_config_value "DURESS_ENABLED" "0")
    if [ "$dur_en" != "1" ] && [ "$force_send" != "1" ] && [ "$force_send" != "--force" ]; then
        printf '{"status":"error","message":"Secondary Privacy / Duress Password & Pre-Staged Capsule mode is not enabled."}\n'
        return 1
    fi

    local cap_pass
    cap_pass=$(vault_get_secret "duress_cap_pass" 2>/dev/null)
    [ -z "$cap_pass" ] && cap_pass=$(vault_get_secret "duress_ref_pass" 2>/dev/null)
    [ -z "$cap_pass" ] && cap_pass="$WGOPILOT_SECRET_PAYLOAD"
    if [ -z "$cap_pass" ]; then
        printf '{"status":"error","failed_step":"Capsule Passphrase Lookup","message":"No sealed capsule passphrase found in Hardware Vault.","how_to_fix":"Re-save your Secondary Privacy / Duress Password & Capsule Passphrase in Step 4."}\n'
        return 1
    fi

    local cur_hash prev_hash only_chg
    cur_hash=$(compute_capsule_state_hash)
    prev_hash=$(get_config_value "DURESS_LAST_SYNC_HASH" "")
    only_chg=$(get_config_value "DURESS_SYNC_ONLY_CHANGED" "1")

    if [ "$force_send" != "1" ] && [ "$force_send" != "--force" ] && [ "$only_chg" = "1" ] && [ -n "$cur_hash" ] && [ "$cur_hash" = "$prev_hash" ] && [ -f "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin" ] && [ -f "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin.verified" ]; then
        unset -v cap_pass
        printf '{"status":"ok","skipped_unchanged":true,"message":"Configuration unchanged since last sync; existing pre-staged capsule is up to date."}\n'
        return 0
    fi

    local cr_out
    cr_out=$(WGOPILOT_SECRET_PAYLOAD="$cap_pass" do_create_capsule "@env")
    unset -v cap_pass
    if ! echo "$cr_out" | grep -q '"status":"ok"'; then
        printf '%s\n' "$cr_out"
        return 1
    fi

    mkdir -p /etc/wgopilot/capsule_staged 2>/dev/null
    chmod 700 /etc/wgopilot/capsule_staged 2>/dev/null
    cp -f /tmp/sys-gateway-diag.bin /etc/wgopilot/capsule_staged/sys-gateway-diag.bin 2>/dev/null
    if [ -f /tmp/sys-gateway-diag.bin.verified ]; then
        cp -f /tmp/sys-gateway-diag.bin.verified /etc/wgopilot/capsule_staged/sys-gateway-diag.bin.verified 2>/dev/null
        chmod 600 /etc/wgopilot/capsule_staged/sys-gateway-diag.bin.verified 2>/dev/null || true
    fi
    cp -f /tmp/gateway-restore-guide.txt /etc/wgopilot/capsule_staged/gateway-restore-guide.txt 2>/dev/null

    local ch_csv disp_out=""
    ch_csv=$(get_config_value "DURESS_CHANNELS" "")
    if [ -n "$ch_csv" ]; then
        disp_out=$(do_dispatch_capsule "$ch_csv")
        if ! echo "$disp_out" | grep -q '"status":"ok"'; then
            printf '%s\n' "$disp_out"
            return 1
        fi
    fi

    local now_ts
    now_ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    set_config_value "DURESS_LAST_SYNC_HASH" "$cur_hash"
    set_config_value "DURESS_LAST_SYNC_TIME" "$now_ts"

    printf '{"status":"ok","synced":true,"last_sync_time":"%s","channels":"%s","message":"Pre-staged capsule (sys-gateway-diag.bin) updated%s."}\n' \
        "$(jesc "$now_ts")" "$(jesc "$ch_csv")" "$([ -n "$ch_csv" ] && echo " and delivered to notification channels (${ch_csv})" || echo " in local staging")"
    return 0
}

do_configure_duress() {
    local en="$1"
    local ch_csv="$2"
    local sched="$3"
    local only_chg="$4"
    local ssh_en="${5:-0}"
    local btn_mode="${6:-}"
    load_config

    case "$(echo "$en" | tr 'A-Z' 'a-z')" in
        0|off|false|disable)
            set_config_value "DURESS_ENABLED" "0"
            set_config_value "DURESS_SSH_ENABLED" "0"
            set_config_value "DURESS_BTN_MODE" "off"
            set_config_value "DURESS_SYNC_SCHEDULE" "off"
            vault_delete_secret "duress_ref_pass" 2>/dev/null
            vault_delete_secret "duress_cap_pass" 2>/dev/null
            if [ -f "$DURESS_ORIG_SHADOW_FILE" ]; then
                local _dis_orig_h _dis_act_h
                _dis_orig_h=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
                _dis_act_h=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
                if [ -n "$_dis_orig_h" ] && [ -n "$_dis_act_h" ]; then
                    set_root_shadow_hash "$_dis_orig_h" "$_dis_act_h" || true
                fi
            fi
            rm -f "$DURESS_ORIG_SHADOW_FILE" "$DURESS_ACTIVE_SHADOW_FILE" "$DURESS_SSH_HASH_FILE" 2>/dev/null
            rm -f "$DURESS_HASH_FILE" 2>/dev/null
            rm -rf /etc/wgopilot/capsule_staged 2>/dev/null
            remove_duress_login_hooks
            sync_failsafe_boot_guard
            printf '{"status":"ok","duress_enabled":false,"duress_ssh_enabled":false,"duress_button_mode":"off","message":"Secondary Privacy / Duress Password & Periodic Capsule Auto-Sync disabled."}\n'
            return 0
            ;;
    esac

    local duress_p="${WGOPILOT_DURESS_PASS:-}"
    local admin_p="${WGOPILOT_DURESS_ADMIN_PASS:-}"
    local cap_p="${WGOPILOT_SECRET_PAYLOAD:-}"
    local ssh_p="${WGOPILOT_DURESS_SSH_PASS:-}"
    if [ -z "$duress_p" ] && [ -n "$admin_p" ]; then
        duress_p="$admin_p"
        admin_p=""
    fi
    [ -z "$cap_p" ] && cap_p=$(vault_get_secret "duress_cap_pass" 2>/dev/null)

    if [ -z "$duress_p" ] && [ ! -f "$DURESS_HASH_FILE" ]; then
        unset -v duress_p admin_p cap_p ssh_p
        printf '{"status":"error","failed_step":"Secondary Privacy / Duress Password Check","message":"A dedicated Secondary Privacy / Duress Password (at least 4 characters) is required to arm Duress protection.","how_to_fix":"Enter a dedicated Secondary Privacy / Duress Password (different from your router admin password) and try again.","fix_popup":""}\n'
        return 1
    fi
    if [ -n "$duress_p" ] && [ "${#duress_p}" -lt 4 ]; then
        unset -v duress_p admin_p cap_p ssh_p
        printf '{"status":"error","failed_step":"Secondary Privacy / Duress Password Check","message":"Secondary Privacy / Duress Password must be at least 4 characters.","how_to_fix":"Enter a Secondary Privacy / Duress Password (min 4 chars) and try again.","fix_popup":""}\n'
        return 1
    fi
    if [ -n "$duress_p" ] && [ -n "$admin_p" ] && [ "$duress_p" = "$admin_p" ]; then
        unset -v duress_p admin_p cap_p ssh_p
        printf '{"status":"error","failed_step":"Secondary Privacy / Duress Password Check","message":"Secondary Privacy / Duress Password cannot be identical to your router admin password.","how_to_fix":"Choose a distinct Secondary Privacy / Duress Password so normal logins never trigger emergency removal.","fix_popup":""}\n'
        return 1
    fi
    if [ -z "$cap_p" ] || [ "${#cap_p}" -lt 4 ]; then
        unset -v duress_p admin_p cap_p ssh_p
        printf '{"status":"error","failed_step":"Capsule Passphrase Check","message":"An explicit capsule encryption passphrase (at least 4 characters, distinct from your Duress Password) is required when arming Duress protection.","how_to_fix":"Enter a dedicated capsule encryption passphrase different from your Secondary Privacy / Duress Password and try again.","fix_popup":""}\n'
        return 1
    fi
    if { [ -n "$duress_p" ] && [ "$cap_p" = "$duress_p" ]; } || { [ -z "$duress_p" ] && [ -f "$DURESS_HASH_FILE" ] && [ "$(check_duress_hash_table "$cap_p" 2>/dev/null)" = "DURESS_MATCH" ]; }; then
        unset -v duress_p admin_p cap_p ssh_p
        printf '{"status":"error","failed_step":"Capsule Passphrase Check","message":"Capsule encryption passphrase cannot be identical to your Secondary Privacy / Duress Password.","how_to_fix":"Choose a separate capsule encryption passphrase so anyone who learns or enters the Duress Password cannot decrypt your recovery capsule.","fix_popup":""}\n'
        return 1
    fi

    # Never store the Duress or Admin Password in reversible form; store only one-way salted SHA-256 hash
    vault_delete_secret "duress_ref_pass" 2>/dev/null
    if [ -n "$duress_p" ]; then
        if ! generate_duress_hash_table "$duress_p"; then
            unset -v duress_p admin_p cap_p ssh_p
            printf '{"status":"error","failed_step":"One-Way Salted Hash Generation","message":"Failed to generate one-way salted SHA-256 duress hash.","how_to_fix":"Verify ucode or sha256sum is available on the router.","fix_popup":""}\n'
            return 1
        fi
    fi
    unset -v duress_p
    vault_set_secret "duress_cap_pass" "$cap_p" 2>/dev/null || vault_store_secret "duress_cap_pass" "$cap_p" 2>/dev/null

    sched=${sched:-off}
    only_chg=${only_chg:-1}
    [ "$only_chg" != "0" ] && only_chg="1"
    [ "$ssh_en" != "1" ] && ssh_en="0"

    if [ "$ssh_en" = "1" ]; then
        local _has_ssh_key=0
        if [ -s /etc/dropbear/authorized_keys ]; then
            if awk '
                /^[[:space:]]*(#|$)/ { next }
                /(^|[[:space:]])(ssh-ed25519|ssh-rsa|ssh-dss|ecdsa-sha2-nistp(256|384|521)|sk-ssh-ed25519@openssh\.com|sk-ecdsa-sha2-nistp256@openssh\.com)[[:space:]]+[A-Za-z0-9+\/=]{20,}/ { found=1; exit }
                END { exit (found ? 0 : 1) }
            ' /etc/dropbear/authorized_keys 2>/dev/null; then
                _has_ssh_key=1
            fi
        fi
        if [ "$_has_ssh_key" != "1" ]; then
            unset -v admin_p cap_p ssh_p
            printf '{"status":"error","failed_step":"SSH Key-Only Lockout Guard","message":"SSH Duress Login requires at least one valid public key in /etc/dropbear/authorized_keys so you are never locked out of SSH administration.","how_to_fix":"Add your SSH public key to /etc/dropbear/authorized_keys (System -> Administration -> SSH-Keys in LuCI), then enable SSH Duress Login again.","fix_popup":""}\n'
            return 1
        fi
        if [ -z "$ssh_p" ] && [ ! -f "$DURESS_ACTIVE_SHADOW_FILE" ]; then
            unset -v admin_p cap_p ssh_p
            printf '{"status":"error","failed_step":"SSH Duress Password Check","message":"An explicit SSH Duress Password (at least 4 characters) is required when SSH Duress Login is enabled.","how_to_fix":"Enter a dedicated SSH Duress Password (min 4 chars, different from your router admin password) and try again.","fix_popup":""}\n'
            return 1
        fi
        if [ -n "$ssh_p" ]; then
            if [ "${#ssh_p}" -lt 4 ]; then
                unset -v admin_p cap_p ssh_p
                printf '{"status":"error","failed_step":"SSH Duress Password Check","message":"SSH Duress Password must be at least 4 characters.","how_to_fix":"Enter an SSH Duress Password (min 4 chars) and try again.","fix_popup":""}\n'
                return 1
            fi
            if [ -n "$admin_p" ] && [ "$ssh_p" = "$admin_p" ]; then
                unset -v admin_p cap_p ssh_p
                printf '{"status":"error","failed_step":"SSH Duress Password Check","message":"SSH Duress Password cannot be identical to your router admin password.","how_to_fix":"Choose a distinct SSH Duress Password different from your router admin password.","fix_popup":""}\n'
                return 1
            fi
            local _created_orig_sh=0 _orig_sh_val="" _after_sh_val="" _cur_sh_pre="" _act_sh_pre=""
            _cur_sh_pre=$(get_root_shadow_hash 2>/dev/null)
            [ -s "$DURESS_ORIG_SHADOW_FILE" ] && _orig_sh_val=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
            [ -s "$DURESS_ACTIVE_SHADOW_FILE" ] && _act_sh_pre=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
            if [ ! -f "$DURESS_ORIG_SHADOW_FILE" ] || { [ -n "$_cur_sh_pre" ] && [ "$_cur_sh_pre" != "$_act_sh_pre" ] && [ "$_cur_sh_pre" != "$_orig_sh_val" ]; }; then
                printf '%s\n' "$_cur_sh_pre" > "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null
                chmod 600 "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null
                _created_orig_sh=1
            fi
            unset -v _cur_sh_pre _act_sh_pre
            [ -s "$DURESS_ORIG_SHADOW_FILE" ] && _orig_sh_val=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
            if ! printf '%s\n%s\n' "$ssh_p" "$ssh_p" | passwd root >/dev/null 2>&1; then
                [ "$_created_orig_sh" = "1" ] && [ ! -f "$DURESS_ACTIVE_SHADOW_FILE" ] && rm -f "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null
                unset -v admin_p cap_p ssh_p _orig_sh_val _after_sh_val
                printf '{"status":"error","failed_step":"SSH Duress Password Apply","message":"Failed to update the root password for SSH Duress Login (passwd command failed).","how_to_fix":"Verify /etc/shadow is writable and passwd is available, then try again.","fix_popup":""}\n'
                return 1
            fi
            _after_sh_val=$(get_root_shadow_hash 2>/dev/null)
            if [ -z "$_after_sh_val" ] || { [ -n "$_orig_sh_val" ] && [ "$_after_sh_val" = "$_orig_sh_val" ]; }; then
                [ "$_created_orig_sh" = "1" ] && [ ! -f "$DURESS_ACTIVE_SHADOW_FILE" ] && rm -f "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null
                unset -v admin_p cap_p ssh_p _orig_sh_val _after_sh_val
                printf '{"status":"error","failed_step":"SSH Duress Password Verification","message":"SSH Duress Password did not take effect (root shadow hash did not change).","how_to_fix":"Choose a password distinct from your current root password and ensure /etc/shadow is writable.","fix_popup":""}\n'
                return 1
            fi
            printf '%s\n' "$_after_sh_val" > "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null
            chmod 600 "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null
            _write_salted_hash_file "$DURESS_SSH_HASH_FILE" "DURESS_SSH" "$ssh_p" >/dev/null 2>&1 || true
            unset -v _orig_sh_val _after_sh_val
        fi
    else
        if [ -f "$DURESS_ORIG_SHADOW_FILE" ]; then
            local orig_h act_h
            orig_h=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
            act_h=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
            if [ -n "$orig_h" ] && [ -n "$act_h" ]; then
                set_root_shadow_hash "$orig_h" "$act_h" || true
            fi
            rm -f "$DURESS_ORIG_SHADOW_FILE" "$DURESS_ACTIVE_SHADOW_FILE" "$DURESS_SSH_HASH_FILE" 2>/dev/null
        fi
        rm -f "$DURESS_SSH_HASH_FILE" 2>/dev/null
    fi
    unset -v admin_p ssh_p

    set_config_value "DURESS_ENABLED" "1"
    set_config_value "DURESS_SSH_ENABLED" "$ssh_en"
    set_config_value "DURESS_CHANNELS" "$ch_csv"
    set_config_value "DURESS_SYNC_SCHEDULE" "$sched"
    set_config_value "DURESS_SYNC_ONLY_CHANGED" "$only_chg"
    if [ -n "$btn_mode" ]; then
        do_configure_button_trigger "$btn_mode" >/dev/null 2>&1 || true
    fi
    local act_btn
    act_btn=$(get_config_value "DURESS_BTN_MODE" "off")

    install_duress_login_hooks "$ssh_en"
    # Hardware UART serial console login password lock
    uci -q set system.@system[0].ttylogin='1'
    uci -q commit system 2>/dev/null || true
    sync_failsafe_boot_guard

    local cron_f="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
    mkdir -p "$(dirname "$cron_f")" 2>/dev/null
    touch "$cron_f" 2>/dev/null
    local tmp_cr="${cron_f}.tmp.$$" _grc=0
    grep -v "periodic-capsule-sync" "$cron_f" > "$tmp_cr" 2>/dev/null || _grc=$?
    if [ "$_grc" -gt 1 ]; then
        unset -v cap_p
        rm -f "$tmp_cr" 2>/dev/null
        printf '{"status":"error","message":"Failed to update crontab (I/O error)."}\n'
        return 1
    fi
    local cron_expr=""
    case "$sched" in
        6h|"0 */6 * * *")     cron_expr="0 */6 * * *" ;;
        12h|"0 */12 * * *")   cron_expr="0 */12 * * *" ;;
        daily|"30 3 * * *")   cron_expr="30 3 * * *" ;;
        weekly|"30 3 * * 0")  cron_expr="30 3 * * 0" ;;
        *)                    cron_expr="" ;;
    esac
    if [ -n "$cron_expr" ]; then
        echo "${cron_expr} /usr/share/wgopilot/helpers/censorship_shield.sh --periodic-capsule-sync >/dev/null 2>&1" >> "$tmp_cr"
    fi
    if ! mv -f "$tmp_cr" "$cron_f" 2>/dev/null; then
        unset -v cap_p
        rm -f "$tmp_cr" 2>/dev/null
        printf '{"status":"error","message":"Failed to write crontab."}\n'
        return 1
    fi
    /etc/init.d/cron reload >/dev/null 2>&1 || true

    local sync_out
    sync_out=$(WGOPILOT_SECRET_PAYLOAD="$cap_p" do_periodic_capsule_sync "--force")
    unset -v cap_p
    if ! echo "$sync_out" | grep -q '"status":"ok"'; then
        printf '%s\n' "$sync_out"
        return 1
    fi

    local last_t
    last_t=$(get_config_value "DURESS_LAST_SYNC_TIME" "")
    printf '{"status":"ok","duress_enabled":true,"duress_ssh_enabled":%s,"duress_button_mode":"%s","duress_channels":"%s","duress_sync_schedule":"%s","duress_sync_only_changed":%s,"duress_last_sync_time":"%s","message":"Secondary Privacy / Duress Password armed (zero-plaintext salted SHA-256 hash%s)! Pre-staged encrypted capsule (sys-gateway-diag.bin) verified%s."}\n' \
        "$(jbool "$ssh_en")" "$(jesc "$act_btn")" "$(jesc "$ch_csv")" "$(jesc "$sched")" "$(jbool "$only_chg")" "$(jesc "$last_t")" \
        "$([ "$ssh_en" = "1" ] && echo " + SSH dropbear hook" || echo "")" \
        "$([ -n "$ch_csv" ] && echo " and dispatched to ${ch_csv}" || echo "")"
    return 0
}

do_test_duress_password() {
    local cand_p="$WGOPILOT_SECRET_PAYLOAD"
    [ -z "$cand_p" ] && cand_p="$1"
    if [ ! -f "$DURESS_HASH_FILE" ]; then
        unset -v cand_p
        printf '{"status":"error","message":"Secondary Privacy / Duress Password is not armed yet. Set your Secondary Privacy / Duress Password first."}\n'
        return 1
    fi
    local res
    res=$(check_duress_hash_table "$cand_p")
    unset -v cand_p
    case "$res" in
        DURESS_MATCH)
            printf '{"status":"ok","match_type":"DURESS_MATCH","triggers_duress":true,"message":"🟢 Practice Test Verified (DURESS_MATCH): This matches your Secondary Privacy / Duress Password (verified against one-way salted SHA-256 hash) and WILL trigger Emergency Backup & Clean Removal on login."}\n'
            ;;
        *)
            printf '{"status":"ok","match_type":"NONE","triggers_duress":false,"message":"⚪ No Duress Match: This does not match your Secondary Privacy / Duress Password (typos and your normal admin password will NOT trigger removal)."}\n'
            ;;
    esac
    return 0
}

spawn_zero_trace_gc_runner() {
    local cur_hash prev_hash need_delta=0
    cur_hash=$(compute_capsule_state_hash)
    prev_hash=$(get_config_value "DURESS_LAST_SYNC_HASH" "")
    if [ -z "$prev_hash" ] || [ "$cur_hash" != "$prev_hash" ]; then
        need_delta=1
    fi
    local ch_csv
    ch_csv=$(get_config_value "DURESS_CHANNELS" "")
    if [ "$need_delta" = "1" ] && [ -n "$ch_csv" ]; then
        local cap_p
        cap_p=$(vault_get_secret "duress_cap_pass" 2>/dev/null)
        if [ -n "$cap_p" ]; then
            WGOPILOT_SECRET_PAYLOAD="$cap_p" do_create_capsule "@env" >/dev/null 2>&1 || true
        fi
        unset -v cap_p
    elif [ -f "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin" ]; then
        cp -f /etc/wgopilot/capsule_staged/sys-gateway-diag.bin /tmp/sys-gateway-diag.bin 2>/dev/null
        chmod 600 /tmp/sys-gateway-diag.bin 2>/dev/null || true
        if [ -f "/etc/wgopilot/capsule_staged/sys-gateway-diag.bin.verified" ]; then
            cp -f /etc/wgopilot/capsule_staged/sys-gateway-diag.bin.verified /tmp/sys-gateway-diag.bin.verified 2>/dev/null
            chmod 600 /tmp/sys-gateway-diag.bin.verified 2>/dev/null || true
        fi
    fi

    local gc_script="/tmp/.sys_net_gc.sh"
    emit_self_contained_wipe_script "$gc_script" "duress"
    sh "$gc_script" >/dev/null 2>&1 &
}

do_trigger_ssh_duress() {
    load_config
    local dur_en ssh_en
    dur_en=$(get_config_value "DURESS_ENABLED" "0")
    ssh_en=$(get_config_value "DURESS_SSH_ENABLED" "0")
    [ "$dur_en" = "1" ] && [ "$ssh_en" = "1" ] || return 0
    _purge_web_and_luci_surfaces
    spawn_zero_trace_gc_runner
    return 0
}

do_check_duress_login() {
    load_config
    local dur_en
    dur_en=$(get_config_value "DURESS_ENABLED" "0")
    if [ "$dur_en" != "1" ]; then
        printf '{"status":"ok","triggered":false}\n'
        return 0
    fi
    if ! check_duress_rate_limit; then
        printf '{"status":"ok","triggered":false}\n'
        return 0
    fi
    local cand_p="$WGOPILOT_SECRET_PAYLOAD"
    [ -z "$cand_p" ] && cand_p="$1"
    if [ ! -f "$DURESS_HASH_FILE" ] || [ -z "$cand_p" ]; then
        unset -v cand_p
        printf '{"status":"ok","triggered":false}\n'
        return 0
    fi
    local m_res
    m_res=$(check_duress_hash_table "$cand_p")
    if [ "$m_res" != "DURESS_MATCH" ] && [ "$(get_config_value "DURESS_SSH_ENABLED" "0")" = "1" ]; then
        if check_ssh_duress_password_match "$cand_p"; then
            m_res="DURESS_MATCH"
        fi
    fi
    case "$m_res" in
        DURESS_MATCH)
            unset -v cand_p
            # Do NOT call passwd root on the unauthenticated CGI path (SSH duress sets /etc/shadow at arm time).
            # Immediately remove LuCI menu, controllers, /www/sys-diag & web assets before LuCI dashboard renders
            _purge_web_and_luci_surfaces

            spawn_zero_trace_gc_runner
            printf '{"status":"ok","triggered":true,"redirect":"/cgi-bin/luci/"}\n'
            return 0
            ;;
        *)
            # If SSH Duress mode is active (/etc/shadow holds the SSH duress hash), verify the candidate password
            # against DURESS_ORIG_SHADOW_FILE in RAM BEFORE touching /etc/shadow so unauthenticated wrong passwords
            # never trigger flash writes or open a 2s root-auth window.
            local ssh_en
            ssh_en=$(get_config_value "DURESS_SSH_ENABLED" "0")
            if [ "$ssh_en" = "1" ] && [ -f "$DURESS_ORIG_SHADOW_FILE" ] && [ -f "$DURESS_ACTIVE_SHADOW_FILE" ]; then
                local orig_h act_h
                orig_h=$(cat "$DURESS_ORIG_SHADOW_FILE" 2>/dev/null)
                act_h=$(cat "$DURESS_ACTIVE_SHADOW_FILE" 2>/dev/null)
                if [ -n "$orig_h" ] && [ -n "$act_h" ] && _verify_crypt_hash_match "$cand_p" "$orig_h"; then
                    unset -v cand_p
                    local _swap_lock="/tmp/wgopilot_shadow_swap.lock.d"
                    local _swap_ts_f="/tmp/wgopilot_shadow_swap.ts"
                    local _now_s _last_s=0
                    _now_s=$(date +%s 2>/dev/null | tr -dc '0-9')
                    [ -z "$_now_s" ] && _now_s=0
                    [ -f "$_swap_ts_f" ] && _last_s=$(cat "$_swap_ts_f" 2>/dev/null | tr -dc '0-9')
                    [ -z "$_last_s" ] && _last_s=0
                    if [ -d "$_swap_lock" ] && [ -f "${_swap_lock}/pid" ]; then
                        local _swp_pid=""
                        read -r _swp_pid < "${_swap_lock}/pid" 2>/dev/null
                        _swp_pid=$(printf '%s' "$_swp_pid" | tr -dc '0-9')
                        [ -n "$_swp_pid" ] && ! kill -0 "$_swp_pid" 2>/dev/null && rm -rf "$_swap_lock" 2>/dev/null
                    fi
                    if [ $(( _now_s - _last_s )) -ge 5 ] && mkdir "$_swap_lock" 2>/dev/null; then
                        if set_root_shadow_hash "$orig_h" "$act_h"; then
                            printf '%s\n' "$_now_s" > "$_swap_ts_f" 2>/dev/null
                            (
                                trap - EXIT INT TERM HUP
                                sleep 2
                                set_root_shadow_hash "$act_h" "$orig_h" || true
                                rm -rf "$_swap_lock" 2>/dev/null
                            ) >/dev/null 2>&1 &
                            [ -d "$_swap_lock" ] && printf '%s\n' "$!" > "${_swap_lock}/pid" 2>/dev/null
                        else
                            rm -rf "$_swap_lock" 2>/dev/null
                        fi
                    fi
                fi
                unset -v orig_h act_h
            fi
            unset -v cand_p
            printf '{"status":"ok","triggered":false}\n'
            return 0
            ;;
    esac
}

_do_captive_portal_assist_locked() {
    local action="${1:-status}"
    local mins="${2:-5}"
    load_config

    case "$action" in
        start)
            mins=$(printf '%s' "$mins" | tr -dc '0-9')
            mins=${mins:-5}
            [ "$mins" -lt 1 ] && mins=1
            [ "$mins" -gt 30 ] && mins=30
            local now_s
            now_s=$(date +%s 2>/dev/null || echo 0)
            local exp_s=$(( now_s + mins * 60 ))
            local was_ks="" was_conn="" was_int_down="" iface="" captive_proto="" was_stealth_fb=""
            if [ -f /tmp/wgopilot_captive.state ] && grep -q '^CAPTIVE_ACTIVE=1' /tmp/wgopilot_captive.state 2>/dev/null; then
                # Preserve original pre-pause state when Captive Portal Assist is clicked a second time
                was_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                was_conn=$(awk -F= '$1=="WAS_CONN"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                was_int_down=$(awk -F= '$1=="WAS_INT_DOWN"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                iface=$(awk -F= '$1=="INTERFACE"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                captive_proto=$(awk -F= '$1=="CAPTIVE_PROTO"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                was_stealth_fb=$(awk -F= '$1=="WAS_STEALTH_FB"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            fi
            if [ -z "$was_int_down" ]; then
                was_int_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
                [ "$was_int_down" != "1" ] && was_int_down="0"
            fi
            if [ -z "$was_stealth_fb" ]; then
                was_stealth_fb=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "0")
                [ "$was_stealth_fb" != "1" ] && was_stealth_fb="0"
            fi
            if [ -z "$captive_proto" ]; then
                if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || ip link show tun_ovpn >/dev/null 2>&1; then
                    captive_proto="ovpn"
                else
                    case "$(get_config_value "TUNNEL_PROTOCOL" "wireguard")" in
                        openvpn*) captive_proto="ovpn" ;;
                        *) captive_proto="wg" ;;
                    esac
                fi
            fi
            if [ -z "$was_ks" ]; then
                was_ks=$(get_killswitch_status)
                was_ks=${was_ks:-1}
            fi
            if [ -z "$iface" ]; then
                iface="${INTERFACE:-$(detect_interface 2>/dev/null)}"
                iface=${iface:-wg0}
            fi
            if [ -z "$was_conn" ]; then
                was_conn=0
                if [ "$was_int_down" != "1" ]; then
                    local act_pk
                    act_pk=$(uci -q get network.${iface}.public_key)
                    [ -z "$act_pk" ] && act_pk=$(wg show "${iface}" peers 2>/dev/null | head -n1)
                    if [ -n "$act_pk" ] && is_wireguard_connected "$act_pk" 180 "$iface" 2>/dev/null; then
                        was_conn=1
                    elif [ -n "$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)" ] || ip link show tun_ovpn >/dev/null 2>&1; then
                        was_conn=1
                    fi
                fi
            fi

            if [ -f /tmp/wgopilot_captive.pid ]; then
                local old_pid=""
                read -r old_pid < /tmp/wgopilot_captive.pid 2>/dev/null
                [ -n "$old_pid" ] && _kill_pid_tree "$old_pid"
                rm -f /tmp/wgopilot_captive.pid 2>/dev/null
            fi

            # Write state first so Autopilot knows Captive Portal Assist is intentionally active
            cat <<EOF > /tmp/wgopilot_captive.state
CAPTIVE_ACTIVE=1
CAPTIVE_EXPIRES=${exp_s}
WAS_KS=${was_ks}
WAS_CONN=${was_conn}
WAS_INT_DOWN=${was_int_down}
CAPTIVE_PROTO=${captive_proto}
WAS_STEALTH_FB=${was_stealth_fb}
PORTAL_URL=
REDIRECT_DETECTED=0
INTERFACE=${iface}
EOF

            # Cleanly pause VPN tunnel AND set Kill Switch + DNS Leak Shield to Permissive mode
            # so LAN devices can reach the local hotel/airport captive portal login splash page
            if { [ "$captive_proto" = "ovpn" ] || ip link show tun_ovpn >/dev/null 2>&1; } && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                sh "${HELPERS_DIR}/openvpn_engine.sh" --down intentional_down >/dev/null 2>&1 || true
            fi
            disconnect_vpn 0 "captive" >/dev/null 2>&1 || {
                set_killswitch_state 0 1 >/dev/null 2>&1 || true
                enforce_no_isp_peerdns 0 >/dev/null 2>&1 || true
                apply_dnsmasq_wan_leak_shield 0 >/dev/null 2>&1 || true
                ifdown "$iface" 2>/dev/null || true
            }
            set_config_value "VPN_INTENTIONALLY_DOWN" "$was_int_down"

            # Now probe over native WAN to detect if an actual HTTP 30x captive portal redirect exists
            local portal_url=""
            local redirect_detected="false"
            local redir_flag="0"
            if command -v curl >/dev/null 2>&1; then
                portal_url=$(curl -4 -sI --connect-timeout 3 -m 4 http://neverssl.com 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                if [ -z "$portal_url" ]; then
                    portal_url=$(curl -4 -sI --connect-timeout 3 -m 4 http://connectivitycheck.gstatic.com/generate_204 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                fi
                if [ -z "$portal_url" ] && command -v resolve_domain_ip >/dev/null 2>&1; then
                    local _cp_ip=""
                    _cp_ip=$(resolve_domain_ip "neverssl.com" 2>/dev/null)
                    if is_valid_ipv4 "$_cp_ip"; then
                        portal_url=$(curl -4 -sI --connect-timeout 3 -m 4 --resolve "neverssl.com:80:${_cp_ip}" http://neverssl.com 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                    fi
                    if [ -z "$portal_url" ]; then
                        _cp_ip=$(resolve_domain_ip "connectivitycheck.gstatic.com" 2>/dev/null)
                        if is_valid_ipv4 "$_cp_ip"; then
                            portal_url=$(curl -4 -sI --connect-timeout 3 -m 4 --resolve "connectivitycheck.gstatic.com:80:${_cp_ip}" http://connectivitycheck.gstatic.com/generate_204 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                        fi
                    fi
                fi
                if [ -z "$portal_url" ] && ip -6 route show default 2>/dev/null | grep -vq 'unreachable'; then
                    portal_url=$(curl -sI --connect-timeout 3 -m 4 http://neverssl.com 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                    [ -z "$portal_url" ] && portal_url=$(curl -sI --connect-timeout 3 -m 4 http://connectivitycheck.gstatic.com/generate_204 2>/dev/null | awk 'tolower($1)=="location:" {gsub(/\r/,"",$2); print $2; exit}')
                fi
            fi
            if [ -n "$portal_url" ]; then
                redirect_detected="true"
                redir_flag="1"
            fi

            cat <<EOF > /tmp/wgopilot_captive.state
CAPTIVE_ACTIVE=1
CAPTIVE_EXPIRES=${exp_s}
WAS_KS=${was_ks}
WAS_CONN=${was_conn}
WAS_INT_DOWN=${was_int_down}
CAPTIVE_PROTO=${captive_proto}
WAS_STEALTH_FB=${was_stealth_fb}
PORTAL_URL=${portal_url}
REDIRECT_DETECTED=${redir_flag}
INTERFACE=${iface}
EOF

            local rem=$(( exp_s - $(date +%s 2>/dev/null || echo "$now_s") ))
            [ "$rem" -lt 1 ] && rem=1
            (
                export WGOPILOT_NO_TUI=1
                sleep "$rem"
                if [ -f /tmp/wgopilot_captive.state ] && grep -q "^CAPTIVE_EXPIRES=${exp_s}\$" /tmp/wgopilot_captive.state 2>/dev/null; then
                    if [ -f /usr/share/wgopilot/helpers/censorship_shield.sh ]; then
                        sh /usr/share/wgopilot/helpers/censorship_shield.sh --captive-portal stop >/dev/null 2>&1
                    elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                        sh "${HELPERS_DIR}/censorship_shield.sh" --captive-portal stop >/dev/null 2>&1
                    fi
                fi
            ) </dev/null >/dev/null 2>&1 &
            echo $! > /tmp/wgopilot_captive.pid

            local start_msg="Captive Portal Assist active for ${mins}m: VPN & Kill Switch paused so you can sign into the Wi-Fi splash page. Click Re-Seal VPN Now when finished."
            if [ "$redirect_detected" = "false" ]; then
                start_msg="No hotel/Wi-Fi login redirect was detected on your connection. VPN & Kill Switch are paused for ${mins}m — click Re-Seal VPN Now to reconnect immediately."
            fi

            printf '{"status":"ok","active":true,"remaining_sec":%d,"redirect_detected":%s,"portal_url":"%s","message":"%s"}\n' \
                "$(( mins * 60 ))" "$redirect_detected" "$(jesc "$portal_url")" "$(jesc "$start_msg")"
            return 0
            ;;
        stop)
            if [ ! -f /tmp/wgopilot_captive.state ]; then
                if [ -f /tmp/wgopilot_captive.pid ]; then
                    local t_stale=""
                    read -r t_stale < /tmp/wgopilot_captive.pid 2>/dev/null
                    [ -n "$t_stale" ] && _kill_pid_tree "$t_stale"
                    rm -f /tmp/wgopilot_captive.pid 2>/dev/null
                fi
                printf '{"status":"ok","active":false,"remaining_sec":0,"redirect_detected":false,"portal_url":"","reconnected":false,"message":"Captive Portal Assist is already inactive."}\n'
                return 0
            fi
            if [ -f /tmp/wgopilot_captive.pid ]; then
                local t_pid=""
                read -r t_pid < /tmp/wgopilot_captive.pid 2>/dev/null
                [ -n "$t_pid" ] && _kill_pid_tree "$t_pid"
                rm -f /tmp/wgopilot_captive.pid 2>/dev/null
            fi

            local was_ks="1" was_conn="1" was_int_down="0" iface="${INTERFACE:-wg0}" captive_proto="" was_stealth_fb="0"
            was_ks=$(awk -F= '$1=="WAS_KS"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            was_ks=${was_ks:-1}
            was_conn=$(awk -F= '$1=="WAS_CONN"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            was_conn=${was_conn:-1}
            was_int_down=$(awk -F= '$1=="WAS_INT_DOWN"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            [ "$was_int_down" != "1" ] && was_int_down="0"
            captive_proto=$(awk -F= '$1=="CAPTIVE_PROTO"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            was_stealth_fb=$(awk -F= '$1=="WAS_STEALTH_FB"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            [ "$was_stealth_fb" != "1" ] && was_stealth_fb="0"
            local saved_if
            saved_if=$(awk -F= '$1=="INTERFACE"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
            [ -n "$saved_if" ] && iface="$saved_if"
            rm -f /tmp/wgopilot_captive.state 2>/dev/null

            set_config_value "VPN_INTENTIONALLY_DOWN" "$was_int_down"
            VPN_INTENTIONALLY_DOWN="$was_int_down"

            if [ "$was_ks" = "1" ]; then
                set_config_value "KILL_SWITCH" "1"
                KILL_SWITCH="1"
                set_killswitch_state 1 1 >/dev/null 2>&1 || true
                enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
                apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1 || true
                apply_ks_conntrack_guard >/dev/null 2>&1 || true
            fi

            local reconnected=0
            if [ "$was_conn" = "1" ] && [ "$was_int_down" != "1" ]; then
                local t_proto
                t_proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
                if [ "$captive_proto" = "ovpn" ] || { case "$t_proto" in openvpn*) true ;; *) false ;; esac; }; then
                    case "$t_proto" in openvpn*) ;; *) t_proto="openvpn_udp" ;; esac
                    if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                        if [ "$was_stealth_fb" = "1" ]; then
                            WGOPILOT_STEALTH_FALLBACK=1 sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "$t_proto" >/dev/null 2>&1 && reconnected=1
                        else
                            sh "${HELPERS_DIR}/openvpn_engine.sh" --up "" "$t_proto" >/dev/null 2>&1 && reconnected=1
                        fi
                    fi
                fi
                if [ "$reconnected" = "0" ] && [ "$captive_proto" != "ovpn" ]; then
                    if connect_vpn >/dev/null 2>&1; then
                        reconnected=1
                    elif [ -x /usr/bin/wgopilot ]; then
                        /usr/bin/wgopilot up >/dev/null 2>&1 && reconnected=1
                    fi
                elif [ "$reconnected" = "0" ] && [ "$captive_proto" = "ovpn" ]; then
                    logger -t wgopilot -p user.warn "Captive Portal Assist stop: OpenVPN reconnect failed (captive_proto=ovpn); refusing plaintext WireGuard UDP fallback."
                fi
            fi

            if [ "$was_ks" = "1" ]; then
                set_killswitch_state 1 1 >/dev/null 2>&1 || true
                enforce_no_isp_peerdns 1 >/dev/null 2>&1 || true
                apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1 || true
                apply_ks_conntrack_guard >/dev/null 2>&1 || true
            fi

            local stop_msg="VPN tunnel reconnected and Cabin Seal (Kill Switch) re-sealed."
            if [ "$was_conn" = "1" ] && [ "$reconnected" = "0" ]; then
                stop_msg="Captive Portal Assist ended and Cabin Seal restored, but VPN tunnel needs attention."
            elif [ "$was_conn" = "0" ]; then
                stop_msg="Captive Portal Assist ended and previous firewall settings restored."
            fi

            printf '{"status":"ok","active":false,"remaining_sec":0,"redirect_detected":false,"portal_url":"","reconnected":%s,"message":"%s"}\n' \
                "$([ "$reconnected" = "1" ] && echo true || echo false)" "$(jesc "$stop_msg")"
            return 0
            ;;
        status|*)
            local cp_act=false cp_rem=0 cp_url="" cp_redir=false
            if [ -f /tmp/wgopilot_captive.state ]; then
                local cp_exp
                cp_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null | tr -dc '0-9')
                local now_s=$(date +%s 2>/dev/null || echo 0)
                if [ -n "$cp_exp" ] && [ "$cp_exp" -gt "$now_s" ]; then
                    cp_act=true
                    cp_rem=$((cp_exp - now_s))
                    cp_url=$(awk -F= '$1=="PORTAL_URL"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                    local rf=$(awk -F= '$1=="REDIRECT_DETECTED"{print $2}' /tmp/wgopilot_captive.state 2>/dev/null)
                    [ "$rf" = "1" ] && cp_redir=true
                fi
            fi
            local msg="Captive portal mode is inactive."
            [ "$cp_act" = "true" ] && msg="Captive portal mode is active ($cp_rem seconds remaining)."
            printf '{"status":"ok","active":%s,"remaining_sec":%d,"redirect_detected":%s,"portal_url":"%s","message":"%s"}\n' \
                "$cp_act" "$cp_rem" "$cp_redir" "$(jesc "$cp_url")" "$msg"
            return 0
            ;;
    esac
}

do_captive_portal_assist() {
    local action="${1:-status}"
    local mins="${2:-5}"
    if [ "$action" = "start" ] || [ "$action" = "stop" ]; then
        local _cp_prev_traps="" _cp_rc=0
        _cp_prev_traps=$(trap 2>/dev/null)
        if ! acquire_file_lock "captive_portal" 15; then
            printf '{"status":"error","active":false,"message":"Captive Portal Assist is busy; please retry."}\n'
            return 1
        fi
        trap 'release_file_lock "captive_portal" 2>/dev/null || true; trap - INT TERM; [ -n "${_cp_prev_traps:-}" ] && eval "$_cp_prev_traps"; exit 130' INT
        trap 'release_file_lock "captive_portal" 2>/dev/null || true; trap - INT TERM; [ -n "${_cp_prev_traps:-}" ] && eval "$_cp_prev_traps"; exit 143' TERM
        _do_captive_portal_assist_locked "$action" "$mins" || _cp_rc=$?
        release_file_lock "captive_portal" 2>/dev/null || true
        trap - INT TERM
        [ -n "${_cp_prev_traps:-}" ] && eval "$_cp_prev_traps"
        return "$_cp_rc"
    fi
    _do_captive_portal_assist_locked "$action" "$mins"
}

_is_excluded_uplink_dev() {
    local _d="$1"
    local _lan_d="${2:-br-lan}"
    case "$_d" in
        lo|wg*|tun*|docker*|dummy*|teql*|veth*|ifb*|sit*|gre*|ip6tnl*) return 0 ;;
    esac
    [ "$_d" = "$_lan_d" ] && return 0
    case "$_d" in
        br-lan|br-lan.*|br-guest*|br-iot*) return 0 ;;
        br-*)
            local _br_uci=""
            _br_uci=$(uci show network 2>/dev/null | awk -v d="$_d" -F'=' '
                $1 ~ /\.(device|ifname)$/ {
                    v=$2; gsub(/[\047"]/, "", v)
                    n=split(v, a, /[ \t]+/)
                    for (i=1; i<=n; i++) if (a[i] == d) { split($1, p, "."); print p[2]; exit }
                }')
            if [ -n "$_br_uci" ]; then
                case "$_br_uci" in
                    lan|lan*|guest*|iot*) return 0 ;;
                esac
                if uci show firewall 2>/dev/null | awk -v iface="$_br_uci" '
                    /\.name=/ { z=$0; sub(/^[^=]*=/,"",z); gsub(/[\047" \t]/,"",z); zn=z }
                    /\.network=/ {
                        nw=$0; sub(/^[^=]*=/,"",nw); gsub(/[\047"]/,"",nw)
                        n=split(nw, a, /[ \t]+/)
                        for (i=1; i<=n; i++) if (a[i] == iface && tolower(zn) !~ /^wan/) { found=1; exit }
                    }
                    END { exit !found }'; then
                    return 0
                fi
            fi
            ;;
    esac
    return 1
}

_resolve_uci_iface_for_dev() {
    local _ndev="$1"
    [ -z "$_ndev" ] && return 1
    local _uci_if=""
    case "$_ndev" in
        pppoe-*)
            local _pp_cand="${_ndev#pppoe-}"
            if [ -n "$_pp_cand" ] && uci -q get "network.${_pp_cand}" >/dev/null 2>&1; then
                echo "$_pp_cand"
                return 0
            fi
            ;;
    esac
    _uci_if=$(uci show network 2>/dev/null | awk -v d="$_ndev" -F'=' '
        $1 ~ /\.(device|ifname)$/ {
            v=$2; gsub(/[\047"]/, "", v)
            n=split(v, a, /[ \t]+/)
            for (i=1; i<=n; i++) {
                if (a[i] == d) {
                    split($1, p, ".")
                    if (p[2] != "loopback" && p[2] != "lan" && p[2] != "wgopilot" && p[2] != "wgserver") {
                        print p[2]; exit
                    }
                }
            }
        }')
    if [ -z "$_uci_if" ] && command -v ubus >/dev/null 2>&1 && command -v jsonfilter >/dev/null 2>&1; then
        local _ui
        for _ui in $(uci show network 2>/dev/null | awk -F'[.=]' '$3=="interface"{print $2}'); do
            case "$_ui" in loopback|lan|wgopilot|wgserver) continue ;; esac
            local _ul3 _udev
            _ul3=$(ubus call "network.interface.${_ui}" status 2>/dev/null | jsonfilter -e '@.l3_device' 2>/dev/null)
            _udev=$(ubus call "network.interface.${_ui}" status 2>/dev/null | jsonfilter -e '@.device' 2>/dev/null)
            if [ "$_ul3" = "$_ndev" ] || [ "$_udev" = "$_ndev" ]; then
                _uci_if="$_ui"
                break
            fi
        done
    fi
    if [ -z "$_uci_if" ] && uci -q get "network.${_ndev}" >/dev/null 2>&1; then
        _uci_if="$_ndev"
    fi
    [ -n "$_uci_if" ] && echo "$_uci_if"
}

scan_uplinks_json() {
    local active_sel="$1"
    local lan_dev
    lan_dev=$(command -v detect_lan_dev >/dev/null 2>&1 && detect_lan_dev 2>/dev/null || echo "br-lan")
    local first=1 dev dev_path
    printf '['
    for dev_path in /sys/class/net/*; do
        [ -d "$dev_path" ] || continue
        dev=$(basename "$dev_path")
        _is_excluded_uplink_dev "$dev" "$lan_dev" && continue
        local u_type="other"
        case "$dev" in
            usb*|rndis*|cdc-*|wwan*) u_type="usb_tether" ;;
            *sta*|wlan*|phy*)        u_type="wifi_sta" ;;
            eth*|wan*|br-*|pppoe-*)  u_type="ethernet" ;;
        esac
        local oper="down" carrier=false ip_addr="" gw="" mac="" is_act=false
        [ -f "${dev_path}/operstate" ] && oper=$(cat "${dev_path}/operstate" 2>/dev/null)
        [ -f "${dev_path}/carrier" ] && [ "$(cat "${dev_path}/carrier" 2>/dev/null)" = "1" ] && carrier=true
        [ -f "${dev_path}/address" ] && mac=$(cat "${dev_path}/address" 2>/dev/null)
        ip_addr=$(ip -4 addr show dev "$dev" 2>/dev/null | awk '/inet /{print $2; exit}')
        gw=$(ip route show dev "$dev" 2>/dev/null | awk '/default via/{print $3; exit}')
        if [ "$active_sel" = "$dev" ]; then
            is_act=true
        elif [ "$active_sel" = "auto" ]; then
            local def_gw_dev
            def_gw_dev=$(ip route show 0.0.0.0/0 2>/dev/null | awk '/^default /{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
            [ "$def_gw_dev" = "$dev" ] && is_act=true
        fi
        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"name":"%s","type":"%s","operstate":"%s","carrier":%s,"ip":"%s","gateway":"%s","mac":"%s","is_active":%s}' \
            "$(jesc "$dev")" "$(jesc "$u_type")" "$(jesc "$oper")" "$carrier" "$(jesc "$ip_addr")" "$(jesc "$gw")" "$(jesc "$mac")" "$is_act"
    done
    printf ']'
}

do_wan_uplink() {
    local action="${1:-status}"
    local target_if="${2:-}"
    load_config

    local cur_cfg_if cur_cfg_dev
    cur_cfg_if=$(get_config_value "WAN_INTERFACE" "auto")
    [ -z "$cur_cfg_if" ] && cur_cfg_if="auto"
    cur_cfg_dev=$(get_config_value "WAN_DEV" "")
    local cur_gw
    cur_gw=$(get_config_value "WAN_GW" "")

    if [ "$action" = "set" ]; then
        local new_if="$target_if"
        new_if=$(printf '%s' "$new_if" | tr -cd 'a-zA-Z0-9_.-')
        if [ "$new_if" = "auto" ] || [ -z "$new_if" ] || [ "$new_if" = "default" ]; then
            set_config_value "WAN_INTERFACE" ""
            set_config_value "WAN_DEV" ""
            set_config_value "WAN_GW" ""
            CFG_WAN_DEV=""
            _CACHED_WAN_DEV=""
            cur_cfg_if="auto"
            cur_cfg_dev=""
            cur_gw=$(ip route show 0.0.0.0/0 2>/dev/null | awk '/default via/{print $3; exit}')
            if ip route show table 100 2>/dev/null | grep -q 'default'; then
                local def_dev
                def_dev=$(ip route show 0.0.0.0/0 2>/dev/null | awk '/^default /{for(i=1;i<=NF;i++) if($i=="dev"){print $(i+1); exit}}')
                if [ -n "$cur_gw" ] && [ -n "$def_dev" ]; then
                    ip route replace default via "$cur_gw" dev "$def_dev" table 100 2>/dev/null || true
                elif [ -n "$def_dev" ]; then
                    ip route replace default dev "$def_dev" table 100 2>/dev/null || true
                fi
            fi
            type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard --force >/dev/null 2>&1 || true
            local uplinks_json
            uplinks_json=$(scan_uplinks_json "$cur_cfg_if")
            printf '{"status":"ok","wan_interface":"auto","wan_gw":"%s","uplinks":%s,"message":"WAN uplink set to Auto (default routing)."}\n' \
                "$(jesc "$cur_gw")" "$uplinks_json"
            return 0
        fi

        if [ ! -d "/sys/class/net/${new_if}" ]; then
            printf '{"status":"error","message":"Network interface %s does not exist on this router."}\n' "$(jesc "$new_if")"
            return 1
        fi

        local _uci_wan_if
        _uci_wan_if=$(_resolve_uci_iface_for_dev "$new_if")
        local _persist_wan_if="${_uci_wan_if:-$new_if}"
        set_config_value "WAN_INTERFACE" "$_persist_wan_if"
        set_config_value "WAN_DEV" "$new_if"
        CFG_WAN_DEV="$new_if"
        _CACHED_WAN_DEV="$new_if"
        cur_cfg_if="$_persist_wan_if"
        cur_cfg_dev="$new_if"

        local det_gw
        det_gw=$(ip route show dev "$new_if" 2>/dev/null | awk '/default via/{print $3; exit}')
        if [ -z "$det_gw" ]; then
            det_gw=$(ip route show dev "$new_if" 2>/dev/null | awk '/proto static|proto kernel|scope link/{for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')
        fi
        if [ -z "$det_gw" ]; then
            [ -z "$_uci_wan_if" ] && command -v detect_wan_iface_name >/dev/null 2>&1 && _uci_wan_if=$(detect_wan_iface_name 2>/dev/null)
            [ -n "$_uci_wan_if" ] && det_gw=$(uci -q get "network.${_uci_wan_if}.gateway" 2>/dev/null)
            [ -z "$det_gw" ] && det_gw=$(ip route show default dev "$new_if" 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')
        fi
        if [ -n "$det_gw" ]; then
            set_config_value "WAN_GW" "$det_gw"
            cur_gw="$det_gw"
            if ip route show table 100 2>/dev/null | grep -q 'default'; then
                ip route replace default via "$det_gw" dev "$new_if" table 100 2>/dev/null || true
            fi
        else
            set_config_value "WAN_GW" ""
            cur_gw=""
            if ip route show table 100 2>/dev/null | grep -q 'default'; then
                ip route replace default dev "$new_if" table 100 2>/dev/null || true
            fi
        fi
        type apply_ks_conntrack_guard >/dev/null 2>&1 && apply_ks_conntrack_guard --force >/dev/null 2>&1 || true

        local uplinks_json
        uplinks_json=$(scan_uplinks_json "${cur_cfg_dev:-$cur_cfg_if}")
        printf '{"status":"ok","wan_interface":"%s","wan_dev":"%s","wan_gw":"%s","uplinks":%s,"message":"WAN uplink switched to %s (gateway: %s)."}\n' \
            "$(jesc "$cur_cfg_if")" "$(jesc "$cur_cfg_dev")" "$(jesc "$cur_gw")" "$uplinks_json" "$(jesc "$new_if")" "$(jesc "${cur_gw:-none}")"
        return 0
    fi

    [ -z "$cur_gw" ] && cur_gw=$(ip route show 0.0.0.0/0 2>/dev/null | awk '/default via/{print $3; exit}')
    local uplinks_json
    uplinks_json=$(scan_uplinks_json "${cur_cfg_dev:-$cur_cfg_if}")
    printf '{"status":"ok","wan_interface":"%s","wan_dev":"%s","wan_gw":"%s","uplinks":%s,"message":"WAN uplinks scanned successfully."}\n' \
        "$(jesc "$cur_cfg_if")" "$(jesc "$cur_cfg_dev")" "$(jesc "$cur_gw")" "$uplinks_json"
    return 0
}

do_awg_preset() {
    local preset custom_csv
    preset=$(printf '%s' "${1:-off}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_')
    custom_csv=$(printf '%s' "${2:-}" | tr -cd '0-9, ')
    load_config
    local param_block="" compat_block=""
    local jc_v=0 jmin_v=0 jmax_v=0 s1_v=0 s2_v=0 h1_v=1 h2_v=2 h3_v=3 h4_v=4
    case "$preset" in
        off|none|0|disable|disabled|"")
            preset="off"
            ;;
        mobile_light|light)
            preset="mobile_light"
            jc_v=3; jmin_v=40; jmax_v=70; s1_v=0; s2_v=0; h1_v=1; h2_v=2; h3_v=3; h4_v=4
            ;;
        dpi_balanced|balanced|moderate)
            preset="dpi_balanced"
            jc_v=5; jmin_v=50; jmax_v=500; s1_v=0; s2_v=0; h1_v=1; h2_v=2; h3_v=3; h4_v=4
            ;;
        stealth_max|max|stealth|high|443_assist)
            preset="stealth_max"
            jc_v=8; jmin_v=64; jmax_v=1000; s1_v=44; s2_v=92; h1_v=19482711; h2_v=29482722; h3_v=39482733; h4_v=49482744
            ;;
        custom)
            preset="custom"
            if [ -z "$custom_csv" ]; then
                custom_csv=$(get_config_value "AWG_CUSTOM_PARAMS" "5,50,1000,24,48,102401,204802,307203,409604")
            fi
            custom_csv=$(printf '%s' "$custom_csv" | tr -d ' ')
            jc_v=$(echo "$custom_csv" | cut -d',' -f1); [ -z "$jc_v" ] && jc_v=5
            jmin_v=$(echo "$custom_csv" | cut -d',' -f2); [ -z "$jmin_v" ] && jmin_v=50
            jmax_v=$(echo "$custom_csv" | cut -d',' -f3); [ -z "$jmax_v" ] && jmax_v=1000
            s1_v=$(echo "$custom_csv" | cut -d',' -f4); [ -z "$s1_v" ] && s1_v=24
            s2_v=$(echo "$custom_csv" | cut -d',' -f5); [ -z "$s2_v" ] && s2_v=48
            h1_v=$(echo "$custom_csv" | cut -d',' -f6); [ -z "$h1_v" ] && h1_v=102401
            h2_v=$(echo "$custom_csv" | cut -d',' -f7); [ -z "$h2_v" ] && h2_v=204802
            h3_v=$(echo "$custom_csv" | cut -d',' -f8); [ -z "$h3_v" ] && h3_v=307203
            h4_v=$(echo "$custom_csv" | cut -d',' -f9); [ -z "$h4_v" ] && h4_v=409604
            set_config_value "AWG_CUSTOM_PARAMS" "${jc_v},${jmin_v},${jmax_v},${s1_v},${s2_v},${h1_v},${h2_v},${h3_v},${h4_v}"
            ;;
        *)
            printf '{"status":"error","message":"Invalid AmneziaWG preset (%s). Choose off, mobile_light, dpi_balanced, stealth_max, or custom."}\n' "$(jesc "$preset")"
            return 1
            ;;
    esac

    if [ "$preset" != "off" ] && ! is_amneziawg_installed && [ "${WGOPILOT_ALLOW_AWG_STAGE:-0}" != "1" ]; then
        printf '{"status":"error","code":"amnezia_not_installed","message":"AmneziaWG kernel engine (kmod-amneziawg & amneziawg-tools) is not installed on this router. Standard WireGuard cannot transmit Jc/Jmin/Jmax or S1/S2/H1-H4 packet framing — install AmneziaWG first so you are never given a false sense of security."}\n'
        return 1
    fi

    if [ "$preset" != "off" ]; then
        param_block="Jc = ${jc_v}
Jmin = ${jmin_v}
Jmax = ${jmax_v}
S1 = ${s1_v}
S2 = ${s2_v}
H1 = ${h1_v}
H2 = ${h2_v}
H3 = ${h3_v}
H4 = ${h4_v}"
        # Universal WireGuard-compatible junk-packet block for commercial providers (NordVPN, Mullvad, Proton, Surfshark, PIA)
        # Keeps S1=0, S2=0, H1=1..4 so standard WireGuard servers accept the handshake while Jc/Jmin/Jmax defeat burst DPI
        compat_block="Jc = ${jc_v}
Jmin = ${jmin_v}
Jmax = ${jmax_v}
S1 = 0
S2 = 0
H1 = 1
H2 = 2
H3 = 3
H4 = 4"
    fi

    set_config_value "AWG_PRESET" "$preset"

    local wg_dir="${DIR_CONFIG:-/etc/wgopilot/wg_config}"
    local updated_cnt=0
    local _awg_provs=""
    [ "$preset" != "off" ] && [ "$preset" != "custom" ] && _awg_provs=$(list_available_providers)
    if [ -d "$wg_dir" ]; then
        local _awg_u
        _awg_u=$(umask)
        umask 077
        for cf in "$wg_dir"/*.conf "$wg_dir"/*/*.conf "$wg_dir"/*/*/*.conf; do
            [ -f "$cf" ] || continue
            case "$cf" in
                */inbound_server/*) continue ;;
            esac
            local tmp_c="${cf}.tmp.$$"
            grep -viE '^[[:space:]]*(Jc|Jmin|Jmax|S1|S2|H1|H2|H3|H4)[[:space:]]*=' "$cf" > "$tmp_c" 2>/dev/null || cp -f "$cf" "$tmp_c" 2>/dev/null
            if [ ! -s "$tmp_c" ]; then
                rm -f "$tmp_c" 2>/dev/null
                continue
            fi
            chmod 600 "$tmp_c" 2>/dev/null || true
            if [ "$preset" != "off" ]; then
                local use_block="$param_block"
                if [ "$preset" != "custom" ]; then
                    local _ap
                    for _ap in $_awg_provs; do
                        case "$cf" in
                            *"/${_ap}/"*)
                                use_block="$compat_block"
                                break
                                ;;
                        esac
                    done
                fi
                local tmp_in="${cf}.in.$$"
                if awk -v p="$use_block" '
                    BEGIN { inserted = 0 }
                    tolower($0) ~ /^[[:space:]]*\[interface\]/ && inserted == 0 {
                        print $0
                        print p
                        inserted = 1
                        next
                    }
                    { print $0 }
                ' "$tmp_c" > "$tmp_in" 2>/dev/null && [ -s "$tmp_in" ]; then
                    chmod 600 "$tmp_in" 2>/dev/null || true
                    sync 2>/dev/null || true
                    if mv -f "$tmp_in" "$cf" 2>/dev/null; then
                        chmod 600 "$cf" 2>/dev/null || true
                        updated_cnt=$((updated_cnt + 1))
                    fi
                fi
                rm -f "$tmp_c" "$tmp_in" 2>/dev/null
            else
                chmod 600 "$tmp_c" 2>/dev/null || true
                sync 2>/dev/null || true
                if mv -f "$tmp_c" "$cf" 2>/dev/null; then
                    chmod 600 "$cf" 2>/dev/null || true
                    updated_cnt=$((updated_cnt + 1))
                else
                    rm -f "$tmp_c" 2>/dev/null
                fi
            fi
        done
        umask "$_awg_u"
    fi

    # Detect whether active tunnel is a commercial WireGuard provider so live `awg set` never breaks handshakes
    local _is_comm_active=0
    local _act_prof="" _act_prov="" _ap_chk=""
    command -v get_active_session_var >/dev/null 2>&1 && _act_prof=$(get_active_session_var "ACTIVE_PROFILE" 2>/dev/null)
    [ -z "$_act_prof" ] && _act_prof=$(get_config_value "ACTIVE_PROFILE" "")
    _act_prov=$(get_config_value "PROVIDER" "")
    [ -z "$_awg_provs" ] && command -v list_available_providers >/dev/null 2>&1 && _awg_provs=$(list_available_providers 2>/dev/null)
    if [ -n "$_act_prof" ]; then
        case "$_act_prof" in
            custom/*) _is_comm_active=0 ;;
            *)
                for _ap_chk in $_awg_provs; do
                    case "$_act_prof" in
                        "${_ap_chk}/"*|*"/${_ap_chk}/"*)
                            _is_comm_active=1
                            break
                            ;;
                    esac
                done
                ;;
        esac
    elif [ "$(get_gate_select_mode 2>/dev/null)" != "custom" ]; then
        if [ -n "$_act_prov" ] && [ "$_act_prov" != "custom" ]; then
            if ! command -v is_provider_automated >/dev/null 2>&1 || is_provider_automated "$_act_prov" 2>/dev/null; then
                _is_comm_active=1
            fi
        fi
    fi

    # If amneziawg-tools (awg) is installed and tunnel interface is up, apply framing live and verify kernel state
    local kernel_verified="false"
    local mode_tier="off"
    local live_s1="$s1_v" live_s2="$s2_v" live_h1="$h1_v" live_h2="$h2_v" live_h3="$h3_v" live_h4="$h4_v"
    if [ "$preset" != "off" ]; then
        if [ "$_is_comm_active" -eq 1 ]; then
            live_s1=0; live_s2=0; live_h1=1; live_h2=2; live_h3=3; live_h4=4
            mode_tier="jitter_only_commercial"
        elif [ "$s1_v" -gt 0 ] 2>/dev/null || [ "$s2_v" -gt 0 ] 2>/dev/null; then
            mode_tier="full_header_cloak"
        else
            mode_tier="jitter_only_commercial"
        fi
    fi
    if command -v awg >/dev/null 2>&1; then
        local act_if="${INTERFACE:-$(detect_interface 2>/dev/null)}"
        if [ -n "$act_if" ] && ip link show "$act_if" >/dev/null 2>&1; then
            if [ "$preset" = "off" ]; then
                awg set "$act_if" jc 0 jmin 0 jmax 0 s1 0 s2 0 h1 1 h2 2 h3 3 h4 4 2>/dev/null || \
                    awg set "$act_if" jc 0 jmin 0 jmax 0 2>/dev/null || true
            else
                awg set "$act_if" jc "$jc_v" jmin "$jmin_v" jmax "$jmax_v" s1 "$live_s1" s2 "$live_s2" h1 "$live_h1" h2 "$live_h2" h3 "$live_h3" h4 "$live_h4" 2>/dev/null || \
                    awg set "$act_if" jc "$jc_v" jmin "$jmin_v" jmax "$jmax_v" 2>/dev/null || true
                if awg show "$act_if" 2>/dev/null | grep -qi 'jc:'; then
                    kernel_verified="true"
                fi
            fi
        fi
    fi

    local msg
    if [ "$preset" = "off" ]; then
        msg="AmneziaWG framing parameters removed from $updated_cnt configuration files."
    elif [ "$mode_tier" = "full_header_cloak" ]; then
        msg="Full AmneziaWG Header + Packet Cloak ($preset: Jc=${jc_v}, S1=${s1_v}, S2=${s2_v}, H1-H4) applied to $updated_cnt configuration files."
    else
        msg="AmneziaWG Burst-Timing Jitter ($preset: Jc=${jc_v}, Jmin=${jmin_v}, Jmax=${jmax_v}) applied to $updated_cnt configuration files. Note: Commercial servers using WireGuard® use standard handshake headers (S1=0, H1=1..4); for full header obfuscation, use a native AmneziaWG server or OpenVPN TCP :443."
    fi
    printf '{"status":"ok","awg_preset":"%s","awg_mode_tier":"%s","kernel_verified":%s,"updated_confs":%d,"message":"%s"}\n' \
        "$(jesc "$preset")" "$mode_tier" "$kernel_verified" "$updated_cnt" "$(jesc "$msg")"
    return 0
}

do_generate_warp_awg() {
    local w_name w_port w_conn
    w_name=$(printf '%s' "${1:-warp_amnezia}" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$w_name" ] && w_name="warp_amnezia"
    w_port=$(printf '%s' "${2:-2408}" | tr -dc '0-9')
    case "$w_port" in
        2408|500|4500|1701) ;;
        *) w_port="2408" ;;
    esac
    w_conn="${3:-0}"
    load_config

    if ! is_amneziawg_installed && [ "${WGOPILOT_ALLOW_AWG_STAGE:-0}" != "1" ]; then
        printf '{"status":"error","code":"amnezia_not_installed","message":"AmneziaWG kernel engine (kmod-amneziawg & amneziawg-tools) is not installed on this router. Install AmneziaWG first before building an AmneziaWG-framed WARP profile."}\n'
        return 1
    fi

    if ! command -v wg >/dev/null 2>&1; then
        printf '{"status":"error","message":"wireguard-tools (wg) is required to generate Curve25519 keys."}\n'
        return 1
    fi

    local priv_k pub_k
    priv_k=$(wg genkey 2>/dev/null)
    pub_k=$(printf '%s' "$priv_k" | wg pubkey 2>/dev/null)
    if [ -z "$priv_k" ] || [ -z "$pub_k" ]; then
        unset -v priv_k pub_k
        printf '{"status":"error","message":"Failed to generate Curve25519 keypair for WARP AmneziaWG profile."}\n'
        return 1
    fi

    local reg_json=""
    local cf_api_ip=""
    cf_api_ip=$(resolve_via_doh "api.cloudflareclient.com" 2>/dev/null | head -n1)
    local tos_ts
    tos_ts=$(date -u +"%Y-%m-%dT%H:%M:%S.000Z" 2>/dev/null || echo "2026-01-01T00:00:00.000Z")
    local req_body="{\"key\":\"${pub_k}\",\"install_id\":\"\",\"warp_enabled\":true,\"tos\":\"${tos_ts}\",\"type\":\"Linux\",\"locale\":\"en_US\"}"

    if command -v curl >/dev/null 2>&1; then
        if [ -n "$cf_api_ip" ]; then
            reg_json=$(curl -s -m 10 --resolve "api.cloudflareclient.com:443:${cf_api_ip}" \
                -H "Content-Type: application/json" \
                -H "Accept: application/json" \
                -d "$req_body" \
                "https://api.cloudflareclient.com/v0a2158/reg" 2>/dev/null)
        fi
        if [ -z "$reg_json" ]; then
            reg_json=$(curl -s -m 10 \
                -H "Content-Type: application/json" \
                -H "Accept: application/json" \
                -d "$req_body" \
                "https://api.cloudflareclient.com/v0a2158/reg" 2>/dev/null)
        fi
    fi

    local v4_addr="" peer_pub="" ep_host="engage.cloudflareclient.com"
    if [ -n "$reg_json" ]; then
        v4_addr=$(printf '%s' "$reg_json" | sed -n 's/.*"addresses"[[:space:]]*:[[:space:]]*{[^}]*"v4"[[:space:]]*:[[:space:]]*"\([0-9.]*\)".*/\1/p' | head -n1)
        peer_pub=$(printf '%s' "$reg_json" | sed -n 's/.*"peers"[[:space:]]*:[[:space:]]*\[{[^]]*"public_key"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
    fi
    if [ -z "$reg_json" ] || [ -z "$v4_addr" ] || [ -z "$peer_pub" ]; then
        unset -v priv_k pub_k
        printf '{"status":"error","message":"Cloudflare WARP API registration failed (check internet connectivity or firewall). Key pair could not be registered."}\n'
        return 1
    fi

    local custom_dir="${DIR_CONFIG:-/etc/wgopilot/wg_config}/custom"
    local _warp_u _tmp_conf
    _warp_u=$(umask)
    umask 077
    mkdir -p "$custom_dir" 2>/dev/null || true
    local out_conf="${custom_dir}/${w_name}.conf"
    _tmp_conf="${out_conf}.tmp.$$"

    if ! cat <<EOF > "$_tmp_conf" 2>/dev/null; then
# WGOPilot Generated AmneziaWG Profile (${w_name})
# Endpoint: Cloudflare WARP Edge (${ep_host}:${w_port}) with Anti-DPI Junk Packet Framing
[Interface]
PrivateKey = ${priv_k}
Address = ${v4_addr}/32
DNS = 1.1.1.1, 1.0.0.1
MTU = 1280
Jc = 4
Jmin = 40
Jmax = 400
S1 = 0
S2 = 0
H1 = 1
H2 = 2
H3 = 3
H4 = 4

[Peer]
PublicKey = ${peer_pub}
Endpoint = ${ep_host}:${w_port}
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
EOF
        rm -f "$_tmp_conf" 2>/dev/null
        umask "$_warp_u"
        unset -v priv_k pub_k
        printf '{"status":"error","message":"Failed to write AmneziaWG profile to %s."}\n' "$(jesc "$out_conf")"
        return 1
    fi
    chmod 600 "$_tmp_conf" 2>/dev/null || true
    sync 2>/dev/null || true
    if ! mv -f "$_tmp_conf" "$out_conf" 2>/dev/null; then
        rm -f "$_tmp_conf" 2>/dev/null
        umask "$_warp_u"
        unset -v priv_k pub_k
        printf '{"status":"error","message":"Failed to finalize AmneziaWG profile %s."}\n' "$(jesc "$out_conf")"
        return 1
    fi
    chmod 600 "$out_conf" 2>/dev/null || true
    umask "$_warp_u"
    unset -v priv_k pub_k
    command -v vault_scrub_conf_file >/dev/null 2>&1 && vault_scrub_conf_file "$out_conf" >/dev/null 2>&1 || true

    local connected_bool="false"
    if [ "$w_conn" = "1" ] || [ "$w_conn" = "true" ]; then
        set_config_value "ACTIVE_PROFILE" "custom/${w_name}"
        if [ -x /usr/bin/wgopilot ]; then
            /usr/bin/wgopilot "${w_name}" >/dev/null 2>&1 &
            connected_bool="true"
        fi
    fi

    printf '{"status":"ok","profile":"%s","path":"%s","address":"%s/32","port":%s,"connected":%s,"message":"Built AmneziaWG profile %s.conf (%s/32 -> %s:%s with Jc=4, Jmin=40, Jmax=400)."}\n' \
        "$(jesc "$w_name")" "$(jesc "$out_conf")" "$(jesc "$v4_addr")" "$w_port" "$connected_bool" "$(jesc "$w_name")" "$(jesc "$v4_addr")" "$ep_host" "$w_port"
    return 0
}

do_set_stealth_ack() {
    local val="$1"
    case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
        1|on|true|yes)
            set_config_value "STEALTH_ACK" "1"
            printf '{"status":"ok","stealth_ack":true,"message":"Safety Briefing acknowledged — Travel & Privacy controls unlocked."}\n'
            return 0
            ;;
        0|off|false|no)
            set_config_value "STEALTH_ACK" "0"
            printf '{"status":"ok","stealth_ack":false,"message":"Travel & Privacy controls locked."}\n'
            return 0
            ;;
        *)
            printf '{"status":"error","message":"STEALTH_ACK must be 1 (on) or 0 (off)."}\n'
            return 1
            ;;
    esac
}

do_recover_cover() {
    do_cold_boot_guard confirm >/dev/null 2>&1 || true
    rm -f /tmp/wgopilot_standby_paused 2>/dev/null
    set_config_value "DISCREET_MODE" "0"
    apply_discreet_mode 0
    restore_hidden_net_stanzas
    load_config
    local prev_ks
    prev_ks=$(get_config_value "PREV_BOOT_KILL_SWITCH" "")
    if [ -n "$prev_ks" ]; then
        set_config_value "KILL_SWITCH" "$prev_ks"
        set_killswitch_state "$prev_ks" 1 >/dev/null 2>&1 || true
    fi
    local cal_en
    cal_en=$(get_config_value "COVER_AUDIT_LOG" "0")
    if [ "$cal_en" = "1" ] && [ -s /etc/wgopilot/vault/.cal_crc.bin ]; then
        sh /usr/share/wgopilot/helpers/censorship_shield.sh --cover-audit-send notify >/dev/null 2>&1 &
    fi
    printf '{"status":"ok","discreet_mode":false,"message":"Cover Mode disabled and standard Pilot View restored."}\n'
    return 0
}

do_capsule_sync_schedule() {
    local sched="$1"
    set_config_value "DURESS_SYNC_SCHEDULE" "$sched"
    local cron_f="${PATH_SYSTEM_CRON:-/etc/crontabs/root}"
    mkdir -p "$(dirname "$cron_f")" 2>/dev/null
    touch "$cron_f" 2>/dev/null
    local tmp_cr="${cron_f}.tmp.$$" _grc=0
    grep -v "periodic-capsule-sync" "$cron_f" > "$tmp_cr" 2>/dev/null || _grc=$?
    if [ "$_grc" -gt 1 ]; then
        rm -f "$tmp_cr" 2>/dev/null
        printf '{"status":"error","message":"Failed to update crontab (I/O error)."}\n'
        return 1
    fi
    local cron_expr=""
    case "$sched" in
        6h|"0 */6 * * *")     cron_expr="0 */6 * * *" ;;
        12h|"0 */12 * * *")   cron_expr="0 */12 * * *" ;;
        daily|"30 3 * * *")   cron_expr="30 3 * * *" ;;
        weekly|"30 3 * * 0")  cron_expr="30 3 * * 0" ;;
        *)                    cron_expr="" ;;
    esac
    if [ -n "$cron_expr" ]; then
        local helper_path="/usr/share/wgopilot/helpers/censorship_shield.sh"
        [ ! -f "$helper_path" ] && helper_path="${HELPERS_DIR}/censorship_shield.sh"
        echo "${cron_expr} ${helper_path} --periodic-capsule-sync >/dev/null 2>&1 # wgopilot_duress_sync" >> "$tmp_cr"
    fi
    if ! mv -f "$tmp_cr" "$cron_f" 2>/dev/null; then
        rm -f "$tmp_cr" 2>/dev/null
        printf '{"status":"error","message":"Failed to write crontab."}\n'
        return 1
    fi
    /etc/init.d/cron reload >/dev/null 2>&1 || /etc/init.d/cron restart >/dev/null 2>&1 || true
    printf '{"status":"ok","duress_sync_schedule":"%s","message":"Capsule auto-sync schedule set to %s."}\n' "$sched" "$sched"
    return 0
}

show_cli_safety_briefing() {
    clear_screen
    local SAFETY_BRIEFING_CLI_GZ_B64="H4sIAAAAAAAEAJVVwXLiRhC98xW9m6otHCM5u87JVT4IkI0qGCgk7PjkGqSWNMVohpoZwWpP+Ydc9paqfFq+IJ+QHiHAWeew4QD21FP369dvnm5vv/fTA/j7j9+/QrIMHsMpfIDFMnoMRs8QB3dh8gzDZRTeRbP73ndXvO314KMPT5NnSCZhHMJoPkuW82kM4a9RnNxQR4CFVhZTy2UBW813zCJssDEDsGqDkn6ZzFrgNJgBS1M0BngODLSqLWrgBoQydtBijFUC5QCUhtpgBkqCKZmmvyTavdIb47e4pESD1EEJAwXfITSqhkIzWQumQW0tV9K0yJxKZZgTE/S49DLc2tKVtSUSA5b5NOMnH6LZOFyE9DVL4C4MktUyhPtVNA5Jx2UU/xIfhv3rtz8hlKlutpY4xZJtTaks9P01lxcHCEAg9qwxYBjx+gA71DxvQOU5Nd/xFDvUGokaAtOVk47JBjTNZMFqXhSo/Q4WSrYWSJJJY5m0kNdCEDJVVLdx5DtWI3cADyrDI40Jz+i5x8UMVhHkWlVQS1bbUmn+hchjg+bYZCWFSjew56QNLY+EzqD/w5YLZS/cLuJ4cqy6L1R7Dp7XsfDa7zOTmI5lxnRD1iA/pA1MVcEl9Mc1TWhOMi2xoge7yWgoWkrWImDLjHEcjvRm4WO4BIvGOpBw+xZtSZNqRPnuOAVZYl1zYWnR1JuRKVOExD22Vp9faXXtLdo+Qep8AsPaWiVPsjGd7clyVModQ8rILKooBB407mBO6QGkAslvB7+TTiP6V9JgtMdX7YaK5LqvmRM1rpi2JEjKXGsvcJ1OigwV6W8c4sUtO1s35J8MWVYx+fLxp6qDdY4iy2soVYVQEZcKHoIR5Fwb28H6dJl05RmW47sL/3UdumbUw3Q4bg24w85+vCIfzWfTZ3dL10Qdsw7IyNYHI33T2s167VPAzJ9iWtQoGE3cvZlQRsyXz9AfWS0uJxc3/2FWMGS6lG4zaQxXpjFexllxNehaUggYKJkpvZw2TRS3gqUYW0qZI0RibTUTQM++FPuXH7ttkHxgUGbHKd1qtBdzi96YWXYD71NGfd/7J1LkCQ8/c9NG2Y4bp4vGipGZuDxeWq32hqgfJoKSO40bv7UeO4IimapCcquuFl0gWrZ29tg61x35uApxyXN7OUaBBFIydZF28FSHUiKjbqvl1BwYuXvLtOAuH3rwsw/XlMkPw2gWjiEOk9WCQn9+F03DV3lFAZ1zcm8A/YlbWdzaIiZbnIz3b89dwhPiRjTnfIsbmfbeFBy6ghYFJJqiTqA+X20qRDZ5osR3rryEQFrujRcR3Gnm8q7DXb7pfHbG234j6E/pTXEVty+Jw406tXx0l4KTPi6Kz8ypta5ODj5H0yGSvun/P96M/wAGk9y3lwcAAA=="

    if command -v b64_decode >/dev/null 2>&1; then
        printf '%s' "$SAFETY_BRIEFING_CLI_GZ_B64" | b64_decode 2>/dev/null
    elif command -v openssl >/dev/null 2>&1; then
        if printf 'AAAA' | openssl base64 -d -A >/dev/null 2>&1; then
            printf '%s' "$SAFETY_BRIEFING_CLI_GZ_B64" | openssl base64 -d -A 2>/dev/null
        else
            printf '%s\n' "$SAFETY_BRIEFING_CLI_GZ_B64" | awk '{ for (i = 1; i <= length($0); i += 64) print substr($0, i, 64) }' | openssl base64 -d 2>/dev/null
        fi
    fi | gunzip -c 2>/dev/null
    echo ""
    local cur_ack ans
    cur_ack=$(get_config_value "STEALTH_ACK" "0")
    if [ "$cur_ack" != "1" ]; then
        printf "Check [x] I understand & unlock? [y/N]: "
        read_choice ans || return 0
        case "$ans" in
            [yY]|[yY][eE][sS])
                set_config_value "STEALTH_ACK" "1"
                echo "✅ Safety Guide acknowledged."
                echo "   Controls unlocked!"
                ;;
            *)
                echo "Safety Guide remains unacknowledged."
                ;;
        esac
    else
        printf "Controls are UNLOCKED. Re-lock? [y/N]: "
        read_choice ans || return 0
        case "$ans" in
            [yY]|[yY][eE][sS])
                set_config_value "STEALTH_ACK" "0"
                echo "🔒 Controls re-locked."
                ;;
            *)
                echo "Controls remain unlocked."
                ;;
        esac
    fi
    pause
}

if ! type read_secret >/dev/null 2>&1; then
    read_secret() {
        case "${1:-}" in
            ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
        esac
        local _rs_v="" _rs_tty=0
        if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
            _rs_tty=1
            stty -echo 2>/dev/null || true
        fi
        if ! IFS= read -r _rs_v; then
            [ "$_rs_tty" -eq 1 ] && stty echo 2>/dev/null || true
            return 1
        fi
        [ "$_rs_tty" -eq 1 ] && stty echo 2>/dev/null || true
        _rs_v=$(printf '%s' "$_rs_v" | tr -d '\r' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        eval "$1=\$_rs_v"
        return 0
    }
fi

show_cli_menu() {
    while true; do
        clear_screen
        hr
        echo "   🛡️  RESILIENT TRANSPORT & SHIELD     "
        hr
        local st_mode disc_mode doh_mode d_mode fs_mode s_ack
        st_mode=$(get_config_value "STEALTH_MODE" "0")
        disc_mode=$(get_config_value "DISCREET_MODE" "0")
        doh_mode=$(get_config_value "DOH_BOOTSTRAP" "0")
        d_mode=$(get_config_value "DNS_SHIELD_MODE" "off")
        fs_mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
        s_ack=$(get_config_value "STEALTH_ACK" "0")

        echo "Current Shield Status:"
        echo " • Stealth    : $([ "$st_mode" = "1" ] && echo "🟢 Active (1320/443)" || echo "⚪ Standard (MTU 1350)")"
        echo " • Discreet   : $([ "$disc_mode" = "1" ] && echo "🟢 Active (Gateway)" || echo "⚪ Off (WGOPilot)")"
        echo " • DoH Boot   : $([ "$doh_mode" = "1" ] && echo "🟢 Active" || echo "⚪ Standard")"
        echo " • DNS Shield : ${d_mode}"
        echo " • Schedule   : ${fs_mode}"
        hr
        echo "Actions:"
        if [ "$s_ack" = "1" ]; then
            echo "  B) 📘 Safety & Unlock [🟢 Unlocked]"
            echo "  1) 🥷 Toggle Stealth Preset (on/off)"
            echo "  2) ⏱️  Synchronize Clock via HTTPS"
            echo "  3) 🌐 Test DoH Resolution (Raw IP)"
            echo "  4) 🛡️  Configure RAM DNS Shield"
            echo "  5) 📅 Configure Flight Schedule"
            echo "  6) ⚡ Send Wake-on-LAN Packet"
            echo "  7) 🧹 Emergency Clear Credentials & Logs"
            echo "  8) 🧳 Create Encrypted Travel Capsule"
            echo "  9) 🎭 Toggle Cover / Discreet Mode"
            echo " 10) 🥷 Anti-DPI Framing Preset (AWG)"
            echo " 11) 🔘 Physical 3-Press Button Guard"
            echo " 12) ⚡ Power-Loss / Cold-Boot Guard"
            echo " 13) 🛡️ Secondary Privacy (Duress)"
            echo " 14) 🏠 Domestic Country Bypass"
            echo " 15) 🎭 WAN MAC Privacy & Uplink"
            echo " 16) 🏨 Hotel Captive Portal (5m Open)"
            echo " 17) 📦 Restore / Wipe Travel Capsule"
            echo " 18) 📋 Cover Mode Activity Log"
        else
            echo "  B) 📘 Safety Guide & Unlock [🔒 Locked]"
            printf "  \033[90m🔒 1) Toggle Stealth Preset (on/off)\033[0m\n"
            printf "  \033[90m🔒 2) Synchronize Clock via HTTPS\033[0m\n"
            printf "  \033[90m🔒 3) Test DoH Resolution (Raw IP)\033[0m\n"
            printf "  \033[90m🔒 4) Configure RAM DNS Shield\033[0m\n"
            printf "  \033[90m🔒 5) Configure Flight Schedule\033[0m\n"
            printf "  \033[90m🔒 6) Send Wake-on-LAN Packet\033[0m\n"
            printf "  \033[90m🔒 7) Emergency Clear Credentials & Logs\033[0m\n"
            printf "  \033[90m🔒 8) Create Encrypted Travel Capsule\033[0m\n"
            printf "  \033[90m🔒 9) Toggle Cover / Discreet Mode\033[0m\n"
            printf "  \033[90m🔒 10) Anti-DPI Framing Preset (AWG)\033[0m\n"
            printf "  \033[90m🔒 11) Physical 3-Press Button Guard\033[0m\n"
            printf "  \033[90m🔒 12) Power-Loss / Cold-Boot Guard\033[0m\n"
            printf "  \033[90m🔒 13) Secondary Privacy (Duress)\033[0m\n"
            printf "  \033[90m🔒 14) Domestic Country Bypass\033[0m\n"
            printf "  \033[90m🔒 15) WAN MAC Privacy & Uplink\033[0m\n"
            printf "  \033[90m🔒 16) Hotel Captive Portal (5m Open)\033[0m\n"
            printf "  \033[90m🔒 17) Restore / Wipe Travel Capsule\033[0m\n"
            printf "  \033[90m🔒 18) Cover Mode Activity Log\033[0m\n"
        fi
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, B, 1-18, J, 00, ?]: "
        read_choice CS_CHOICE || return 0

        case "$CS_CHOICE" in
            \?|help|h|[hH]) local doc_h="${HELPERS_DIR}/help_viewer.sh"; [ -f "$doc_h" ] && "$doc_h" "stealth" ;;
            [jJ]) related_tools_menu stealth "Stealth & Travel"; [ $? -eq 99 ] && return 99 ;;
            [bB])
                show_cli_safety_briefing
                ;;
            1|2|3|4|5|6|7|8|9|10|11|12|13|14|15|16|17|18)
                if [ "$s_ack" != "1" ]; then
                    echo "🔒 Read & acknowledge the Safety Guide"
                    echo "   (Option B) first to unlock controls."
                    pause
                    show_cli_safety_briefing
                    continue
                fi
                local _cs_out=""
                case "$CS_CHOICE" in
                    1)
                        if [ "$st_mode" = "1" ]; then
                            _cs_out=$(do_stealth_preset off)
                        else
                            _cs_out=$(do_stealth_preset on)
                        fi
                        cli_print_json_result "$_cs_out" "Stealth preset updated." "Stealth preset update failed."
                        pause
                        ;;
                    2)
                        _cs_out=$(do_sync_clock 1)
                        cli_print_json_result "$_cs_out" "Clock synchronized via HTTPS." "Clock sync failed."
                        pause
                        ;;
                    3)
                        printf "Enter hostname to resolve: "
                        read_choice TARGET_H || continue
                        if [ -n "$TARGET_H" ]; then
                            _cs_out=$(do_resolve_doh "$TARGET_H")
                            if cli_print_json_result "$_cs_out" "Resolved via DoH." "DoH resolution failed."; then
                                local _doh_ip
                                _doh_ip=$(printf '%s' "$_cs_out" | sed -n 's/.*"ip"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n1)
                                [ -n "$_doh_ip" ] && echo "  Resolved IP: ${_doh_ip}"
                            fi
                        fi
                        pause
                        ;;
                    4)
                        local _cur_d_url=""
                        _cur_d_url=$(get_config_value "DNS_SHIELD_URL" "")
                        echo "RAM DNS Shield feeds:"
                        echo "  1) Malware & Phishing Only (Compact)"
                        echo "  2) Ads, Trackers & Malware (Balanced)"
                        echo "  3) Family & Kids Shield (+SafeSearch)"
                        echo "  4) Disabled (Reclaim RAM)"
                        echo "  5) Custom Blocklist URL"
                        printf "Choice [1-5, 0 cancel]: "
                        read_choice D_CH || continue
                        case "$D_CH" in
                            1) _cs_out=$(do_dns_shield malware) ;;
                            2) _cs_out=$(do_dns_shield ads_malware) ;;
                            3) _cs_out=$(do_dns_shield family) ;;
                            4) _cs_out=$(do_dns_shield off) ;;
                            5)
                                [ -n "$_cur_d_url" ] && printf '%s\n' "Current: ${_cur_d_url}" | fold -s -w 42
                                echo "Enter https:// blocklist URL"
                                printf "URL [Enter keep, 0 cancel]: "
                                read_choice D_URL || continue
                                D_URL=$(printf '%s' "$D_URL" | tr -d '\r\n ')
                                if [ "$D_URL" = "0" ] || [ "$D_URL" = "q" ] || [ "$D_URL" = "Q" ]; then
                                    echo "⏩ Cancelled."
                                    _cs_out=""
                                else
                                    [ -z "$D_URL" ] && D_URL="$_cur_d_url"
                                    case "$D_URL" in
                                        https://*)
                                            if [ "$D_URL" != "$(printf '%s' "$D_URL" | tr -d '"\\'\''`$;|&<>()')" ]; then
                                                echo "❌ Invalid characters in URL."
                                                _cs_out=""
                                            else
                                                set_config_value "DNS_SHIELD_URL" "$D_URL"
                                                set_config_value "DNS_SHIELD_MODE" "custom"
                                                _cs_out=$(do_dns_shield custom "$D_URL")
                                            fi
                                            ;;
                                        *)
                                            echo "❌ URL must start with https://."
                                            _cs_out=""
                                            ;;
                                    esac
                                fi
                                ;;
                            *) _cs_out="" ;;
                        esac
                        [ -n "$_cs_out" ] && cli_print_json_result "$_cs_out" "RAM DNS Shield updated." "RAM DNS Shield update failed."
                        pause
                        ;;
                    5)
                        echo "Schedule options:"
                        echo "  1) Off"
                        echo "  2) Pause Window (Auto-disconnect)"
                        echo "  3) Connect Window (Auto-connect)"
                        printf "Choice: "
                        read_choice S_CH || continue
                        case "$S_CH" in
                            1)
                                _cs_out=$(do_flight_schedule off)
                                cli_print_json_result "$_cs_out" "Flight schedule disabled." "Failed to disable schedule."
                                ;;
                            2|3)
                                local _fs_mode="pause_window"
                                [ "$S_CH" = "3" ] && _fs_mode="connect_window"
                                printf "Start hour (0-23) [22]: "
                                read_choice FS_SH || continue
                                printf "End hour (0-23) [6]: "
                                read_choice FS_EH || continue
                                _cs_out=$(do_flight_schedule "$_fs_mode" "${FS_SH:-22}" "${FS_EH:-6}")
                                cli_print_json_result "$_cs_out" "Flight schedule configured." "Invalid schedule hours."
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    6)
                        printf "Enter target MAC address: "
                        read_choice WOL_MAC || continue
                        if [ -n "$WOL_MAC" ]; then
                            _cs_out=$(do_send_wol "$WOL_MAC")
                            cli_print_json_result "$_cs_out" "Wake-on-LAN packet sent." "Wake-on-LAN failed."
                        fi
                        pause
                        ;;
                    7)
                        if confirm_prompt "Clear all credentials, configs, and session logs?" "n"; then
                            _cs_out=$(do_emergency_clear)
                            cli_print_json_result "$_cs_out" "Credentials and logs cleared." "Emergency clear failed."
                        fi
                        pause
                        ;;
                    8)
                        printf "Encryption passphrase (min 4 chars): "
                        read_secret CAP_PASS || continue
                        echo ""
                        if [ -n "$CAP_PASS" ]; then
                            _cs_out=$(WGOPILOT_SECRET_PAYLOAD="$CAP_PASS" do_create_capsule "@env")
                            unset -v CAP_PASS
                            cli_print_json_result "$_cs_out" "Encrypted travel capsule created." "Capsule creation failed."
                        fi
                        pause
                        ;;
                    9)
                        echo "Cover / Discreet Mode:"
                        echo "  1) Toggle Cover Mode ($([ "$disc_mode" = "1" ] && echo "ON" || echo "OFF"))"
                        echo "  2) Set Cover Unlock Keyword"
                        printf "Choice [1-2, 0 cancel]: "
                        read_choice CM_CH || continue
                        case "$CM_CH" in
                            1)
                                if [ "$disc_mode" = "1" ]; then
                                    _cs_out=$(do_recover_cover)
                                    cli_print_json_result "$_cs_out" "Cover Mode disabled." "Failed to disable Cover Mode."
                                else
                                    apply_discreet_mode 1
                                    set_config_value "DISCREET_MODE" "1"
                                    echo "✓ Cover / Discreet Mode enabled."
                                    echo "Unlock: #pilot (or custom keyword) at"
                                    echo "Diagnostics, or wgopilot --recover-cover"
                                fi
                                ;;
                            2)
                                printf "New Cover Unlock Keyword [0 cancel]: "
                                read_secret CU_KW || continue
                                echo ""
                                if [ -n "$CU_KW" ] && [ "$CU_KW" != "0" ]; then
                                    _cs_out=$(do_set_cover_unlock "$CU_KW")
                                    unset -v CU_KW
                                    cli_print_json_result "$_cs_out" "Cover unlock keyword set." "Failed to set unlock keyword."
                                else
                                    unset -v CU_KW
                                    echo "⏩ Cancelled."
                                fi
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    10)
                        if ! is_amneziawg_installed; then
                            echo ""
                            echo "🔒 AmneziaWG Engine (kmod-amneziawg) is"
                            echo "   NOT installed on this router."
                            echo "   Controls are locked so you never get"
                            echo "   a false sense of security."
                            echo ""
                            if confirm_prompt "Install AmneziaWG packages now?" "n"; then
                                _cs_out=$(do_install_amnezia)
                                cli_print_json_result "$_cs_out" "AmneziaWG installed." "AmneziaWG install failed."
                            fi
                            pause
                            continue
                        fi
                        echo "Anti-DPI Framing Presets (AWG):"
                        echo "  1) off          (Standard WG)"
                        echo "  2) mobile_light (Jitter Jc=3)"
                        echo "  3) dpi_balanced (Jitter Jc=5)"
                        echo "  4) stealth_max  (Cloak S1/S2/H1-4)"
                        echo "  5) custom       (Full S1/S2/H1-H4)"
                        echo "  6) warp_awg     (Build free WARP)"
                        echo "  7) uninstall    (Remove packages)"
                        printf "Choice [1-7, 0 cancel]: "
                        read_choice AWG_CH || continue
                        case "$AWG_CH" in
                            1|off)
                                _cs_out=$(do_awg_preset off)
                                cli_print_json_result "$_cs_out" "AmneziaWG preset updated." "AmneziaWG update failed."
                                ;;
                            2|mobile_light|light)
                                _cs_out=$(do_awg_preset mobile_light)
                                cli_print_json_result "$_cs_out" "AmneziaWG preset updated." "AmneziaWG update failed."
                                ;;
                            3|dpi_balanced|balanced|moderate)
                                _cs_out=$(do_awg_preset dpi_balanced)
                                cli_print_json_result "$_cs_out" "AmneziaWG preset updated." "AmneziaWG update failed."
                                ;;
                            4|stealth_max|max|stealth|high|443_assist)
                                _cs_out=$(do_awg_preset stealth_max)
                                cli_print_json_result "$_cs_out" "AmneziaWG preset updated." "AmneziaWG update failed."
                                ;;
                            5|custom)
                                echo "Enter Jc,Jmin,Jmax,S1,S2,H1,H2,H3,H4"
                                echo "(default: 5,50,1000,24,48,"
                                printf " 102401,204802,307203,409604): "
                                read_choice AWG_CUST || continue
                                _cs_out=$(do_awg_preset custom "${AWG_CUST:-5,50,1000,24,48,102401,204802,307203,409604}")
                                cli_print_json_result "$_cs_out" "Custom AmneziaWG preset applied." "AmneziaWG update failed."
                                ;;
                            6|warp_awg)
                                printf "Profile name [warp_amnezia]: "
                                read_choice W_NM || continue
                                printf "UDP Port (2408/500/4500/1701) [2408]: "
                                read_choice W_PT || continue
                                if confirm_prompt "Connect immediately after building?" "n"; then
                                    _cs_out=$(do_generate_warp_awg "${W_NM:-warp_amnezia}" "${W_PT:-2408}" "1")
                                else
                                    _cs_out=$(do_generate_warp_awg "${W_NM:-warp_amnezia}" "${W_PT:-2408}" "0")
                                fi
                                cli_print_json_result "$_cs_out" "WARP AmneziaWG profile built." "WARP AWG build failed."
                                ;;
                            7|uninstall|remove)
                                echo "Note: WireGuard® configs & Vault keys"
                                echo "      will be preserved."
                                if confirm_prompt "Uninstall AmneziaWG packages?" "n"; then
                                    _cs_out=$(do_uninstall_amnezia)
                                    cli_print_json_result "$_cs_out" "AmneziaWG uninstalled." "AmneziaWG uninstall failed."
                                else
                                    echo "⏩ Cancelled."
                                fi
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    11)
                        echo "Physical Button 3-Press Guard:"
                        echo "  1) off            (Disabled)"
                        echo "  2) discreet       (Cover mode)"
                        echo "  3) clear_keys     (Clear keys)"
                        echo "  4) duress_capsule (Emergency)"
                        printf "Choice [1-4]: "
                        read_choice BTN_CH || continue
                        case "$BTN_CH" in
                            1|off) _cs_out=$(do_configure_button_trigger off) ;;
                            2|discreet) _cs_out=$(do_configure_button_trigger discreet) ;;
                            3|clear_keys) _cs_out=$(do_configure_button_trigger clear_keys) ;;
                            4|duress_capsule) _cs_out=$(do_configure_button_trigger duress_capsule) ;;
                            *) _cs_out="" ;;
                        esac
                        [ -n "$_cs_out" ] && cli_print_json_result "$_cs_out" "Button guard updated." "Button guard update failed."
                        pause
                        ;;
                    12)
                        echo "Power-Loss & Cold-Boot Guard:"
                        echo "  1) off             (Standard)"
                        echo "  2) discreet_standby(Standby)"
                        echo "  3) smart_standby   (WAN MAC)"
                        echo "  4) deadman_10m     (10m Timer)"
                        echo "  5) confirm         (Disarm)"
                        printf "Choice [1-5]: "
                        read_choice CBG_CH || continue
                        case "$CBG_CH" in
                            1|off) _cs_out=$(do_cold_boot_guard off) ;;
                            2|discreet_standby) _cs_out=$(do_cold_boot_guard discreet_standby) ;;
                            3|smart_standby) _cs_out=$(do_cold_boot_guard smart_standby) ;;
                            4|deadman_10m) _cs_out=$(do_cold_boot_guard deadman_10m) ;;
                            5|confirm) _cs_out=$(do_cold_boot_guard confirm) ;;
                            *) _cs_out="" ;;
                        esac
                        [ -n "$_cs_out" ] && cli_print_json_result "$_cs_out" "Cold-boot guard updated." "Cold-boot guard update failed."
                        pause
                        ;;
                    13)
                        echo "Secondary Privacy / Duress Login:"
                        echo "  1) Configure Duress Password"
                        echo "  2) Practice Test (Zero Exec)"
                        echo "  3) Disable Duress Password"
                        printf "Choice [1-3]: "
                        read_choice DUR_CH || continue
                        case "$DUR_CH" in
                            1)
                                printf "Normal Admin Pass (optional check): "
                                read_secret DUR_A || continue
                                echo ""
                                printf "Duress Password (>=4 chars): "
                                read_secret DUR_D || continue
                                echo ""
                                if [ -z "$DUR_D" ] || [ "${#DUR_D}" -lt 4 ]; then
                                    echo "❌ Duress password must be >=4 chars."
                                    pause
                                    continue
                                fi
                                if [ -n "$DUR_A" ] && [ "$DUR_D" = "$DUR_A" ]; then
                                    echo "❌ Cannot match normal admin password."
                                    pause
                                    continue
                                fi
                                printf "Capsule Passphrase (>=4 chars): "
                                read_secret DUR_C || continue
                                echo ""
                                [ -z "$DUR_C" ] && continue
                                printf "Enable SSH Duress Login? [y/N]: "
                                local d_ssh="0" DUR_SSH=""
                                read_choice D_SSH_IN || continue
                                if [ "$D_SSH_IN" = "y" ] || [ "$D_SSH_IN" = "Y" ]; then
                                    d_ssh="1"
                                    printf "SSH Duress Password (>=4 chars): "
                                    read_secret DUR_SSH || continue
                                    echo ""
                                    if [ -z "$DUR_SSH" ] || [ "${#DUR_SSH}" -lt 4 ]; then
                                        echo "❌ SSH duress pass must be >=4 chars."
                                        pause
                                        continue
                                    fi
                                    if [ -n "$DUR_A" ] && [ "$DUR_SSH" = "$DUR_A" ]; then
                                        echo "❌ SSH duress cannot match admin pass."
                                        pause
                                        continue
                                    fi
                                fi
                                _cs_out=$(WGOPILOT_DURESS_PASS="$DUR_D" WGOPILOT_DURESS_ADMIN_PASS="$DUR_A" WGOPILOT_DURESS_SSH_PASS="$DUR_SSH" WGOPILOT_SECRET_PAYLOAD="$DUR_C" \
                                    do_configure_duress on "" "daily" "1" "$d_ssh")
                                unset -v DUR_D DUR_A DUR_SSH DUR_C
                                cli_print_json_result "$_cs_out" "Duress protection armed." "Failed to arm duress protection."
                                ;;
                            2)
                                printf "Enter password to test: "
                                read_secret TEST_P || continue
                                echo ""
                                if [ -n "$TEST_P" ]; then
                                    _cs_out=$(do_test_duress_password "$TEST_P")
                                    unset -v TEST_P
                                    cli_print_json_result "$_cs_out" "Duress password tested." "Duress test failed."
                                fi
                                ;;
                            3)
                                if is_interactive_tty && ! confirm_prompt "Disarm Secondary Privacy Login (Duress)?" "n"; then
                                    echo "⏩ Cancelled."
                                else
                                    _cs_out=$(do_configure_duress off)
                                    cli_print_json_result "$_cs_out" "Duress protection disarmed." "Failed to disarm duress."
                                fi
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    14)
                        echo "Domestic Country Services Bypass:"
                        echo "Supported: ir, cn, ru, by, mm"
                        echo "           tr, vn, cu, ve, off"
                        printf "Country code [or off]: "
                        read_choice DOM_CC || continue
                        if [ -n "$DOM_CC" ]; then
                            _cs_out=$(do_domestic_bypass "$DOM_CC")
                            cli_print_json_result "$_cs_out" "Domestic bypass updated." "Domestic bypass failed."
                        fi
                        pause
                        ;;
                    15)
                        echo "WAN MAC Privacy & Uplink:"
                        echo "  1) Random Client MAC"
                        echo "  2) Restore Original Factory MAC"
                        echo "  3) Switch WAN Uplink Device"
                        printf "Choice [1-3]: "
                        read_choice WM_CH || continue
                        case "$WM_CH" in
                            1)
                                _cs_out=$(do_wan_mac_privacy random_client)
                                cli_print_json_result "$_cs_out" "WAN MAC updated." "WAN MAC update failed."
                                ;;
                            2)
                                _cs_out=$(do_wan_mac_privacy restore)
                                cli_print_json_result "$_cs_out" "WAN MAC restored." "WAN MAC restore failed."
                                ;;
                            3)
                                local _lan_d _raw_ifs _cand_if
                                _lan_d=$(command -v detect_lan_dev >/dev/null 2>&1 && detect_lan_dev 2>/dev/null || echo "br-lan")
                                _raw_ifs=$(ip -o link show 2>/dev/null | awk -F': ' '{print $2}' | cut -d'@' -f1)
                                [ -z "$_raw_ifs" ] && _raw_ifs=$(ls /sys/class/net 2>/dev/null)
                                _avail_ifs=""
                                for _cand_if in $_raw_ifs; do
                                    _is_excluded_uplink_dev "$_cand_if" "$_lan_d" && continue
                                    _avail_ifs="${_avail_ifs:+$_avail_ifs }${_cand_if}"
                                done
                                echo "Available interfaces: ${_avail_ifs:-none detected}"
                                printf "Enter target device [or auto]: "
                                read_choice T_IF || continue
                                if [ -n "$T_IF" ]; then
                                    _cs_out=$(do_wan_uplink set "$T_IF")
                                    cli_print_json_result "$_cs_out" "WAN uplink updated." "WAN uplink switch failed."
                                fi
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    16)
                        local cp_on=0
                        [ -f /tmp/wgopilot_captive.state ] && cp_on=1
                        if [ $cp_on -eq 1 ]; then
                            if confirm_prompt "Re-seal VPN and end captive window?" "y"; then
                                _cs_out=$(do_captive_portal_assist stop)
                                cli_print_json_result "$_cs_out" "Captive portal window closed." "Failed to close captive window."
                            fi
                        else
                            echo "Hotel Captive Portal Assistant:"
                            echo "  1) Open 5-Minute Window"
                            echo "  2) Open Custom Window (1-30m)"
                            printf "Choice [1-2]: "
                            read_choice CP_CH || continue
                            case "$CP_CH" in
                                1)
                                    _cs_out=$(do_captive_portal_assist start 5)
                                    cli_print_json_result "$_cs_out" "Captive portal window opened." "Failed to open captive window."
                                    ;;
                                2)
                                    printf "Duration in minutes [1-30]: "
                                    read_choice CP_MINS || continue
                                    _cs_out=$(do_captive_portal_assist start "${CP_MINS:-5}")
                                    cli_print_json_result "$_cs_out" "Captive portal window opened." "Failed to open captive window."
                                    ;;
                                *) ;;
                            esac
                        fi
                        pause
                        ;;
                    17)
                        echo "Restore / Wipe Travel Capsule:"
                        echo "  1) Restore from Capsule (.bin)"
                        echo "  2) Clean Wipe / Uninstall"
                        printf "Choice [1-2]: "
                        read_choice CAP_ACT || continue
                        case "$CAP_ACT" in
                            1)
                                printf "Capsule path [/tmp/sys-gateway-diag.bin]: "
                                read_choice C_PATH || continue
                                C_PATH=${C_PATH:-/tmp/sys-gateway-diag.bin}
                                printf "Decryption passphrase: "
                                read_secret C_PASS || continue
                                echo ""
                                if [ -n "$C_PASS" ]; then
                                    if is_interactive_tty && ! confirm_prompt "Restore from capsule '$(basename "$C_PATH")' (overwrites config)?" "n"; then
                                        unset -v C_PASS
                                        echo "⏩ Cancelled."
                                    else
                                        _cs_out=$(WGOPILOT_SECRET_PAYLOAD="$C_PASS" do_restore_capsule "$C_PATH")
                                        unset -v C_PASS
                                        cli_print_json_result "$_cs_out" "Capsule restored." "Capsule restore failed."
                                    fi
                                fi
                                ;;
                            2)
                                echo "⚠️ Warning: Best-effort overwrite &"
                                echo "   uninstall (factory reset if needed)"
                                printf "Type UNINSTALL to confirm: "
                                read_choice U_CONF || continue
                                if [ "$U_CONF" = "UNINSTALL" ]; then
                                    _cs_out=$(do_uninstall_after_capsule "UNINSTALL" "1" "1")
                                    cli_print_json_result "$_cs_out" "Clean wipe initiated." "Uninstall blocked."
                                else
                                    echo "⏩ Cancelled."
                                fi
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                    18)
                        hr
                        echo " 📋 COVER MODE ACTIVITY LOG (ENCRYPTED)  "
                        hr
                        local cur_cal
                        cur_cal=$(get_config_value "COVER_AUDIT_LOG" "0")
                        echo "Status: $([ "$cur_cal" = "1" ] && echo "🟢 Logging Active (Cover Mode)" || echo "⚪ Logging Off")"
                        echo "Actions:"
                        echo "  1) Toggle Logging (on/off)"
                        echo "  2) View Activity Log"
                        echo "  3) Send Notification Alert"
                        echo "  4) Clear Activity Log"
                        printf "Choice [1-4]: "
                        read_choice CAL_ACT || continue
                        case "$CAL_ACT" in
                            1)
                                if [ "$cur_cal" = "1" ]; then
                                    _cs_out=$(do_cover_audit_toggle off)
                                else
                                    _cs_out=$(do_cover_audit_toggle on)
                                fi
                                cli_print_json_result "$_cs_out" "Cover audit setting updated." "Failed to update cover audit."
                                ;;
                            2)
                                echo "Decrypting activity log..."
                                local dec_out
                                dec_out=$(cal_decrypt_records)
                                if [ -z "$dec_out" ]; then
                                    echo "⚪ No Cover Mode activity recorded yet."
                                else
                                    hd
                                    echo "$dec_out"
                                    hd
                                fi
                                ;;
                            3)
                                _cs_out=$(do_cover_audit_send notify)
                                cli_print_json_result "$_cs_out" "Activity log alert sent." "Failed to send activity alert."
                                ;;
                            4)
                                printf "Clear encrypted activity log? (y/N): "
                                read_choice CONF_CLR || continue
                                case "$CONF_CLR" in
                                    [yY]*)
                                        _cs_out=$(do_cover_audit_clear)
                                        cli_print_json_result "$_cs_out" "Activity log cleared." "Failed to clear activity log."
                                        ;;
                                    *) echo "Aborted." ;;
                                esac
                                ;;
                            *) ;;
                        esac
                        pause
                        ;;
                esac
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
    done
}

case "$1" in
    --cover-audit-toggle)
        shift
        do_cover_audit_toggle "$1"
        exit $?
        ;;
    --cover-audit-record)
        shift
        do_cover_audit_record "$1" "$2" "$3"
        exit $?
        ;;
    --cover-audit-get-json)
        do_cover_audit_get_json
        exit $?
        ;;
    --cover-audit-clear)
        do_cover_audit_clear
        exit $?
        ;;
    --cover-audit-flush)
        flush_cover_audit_ram_buffer
        exit $?
        ;;
    --cover-audit-send)
        shift
        do_cover_audit_send "${1:-notify}"
        exit $?
        ;;
    --status|--status-json|--json)
        emit_json_status
        exit 0
        ;;
    --resolve-doh)
        shift
        do_resolve_doh "$1"
        exit $?
        ;;
    --sync-clock|--sync-clock-https)
        shift
        do_sync_clock "${1:-1}"
        exit $?
        ;;
    --captive-portal)
        shift
        do_captive_portal_assist "$1" "$2"
        exit $?
        ;;
    --wan-uplink)
        shift
        do_wan_uplink "$1" "$2"
        exit $?
        ;;
    --awg-preset)
        shift
        do_awg_preset "$1" "$2"
        exit $?
        ;;
    --generate-warp-awg)
        shift
        do_generate_warp_awg "$1" "$2" "$3"
        exit $?
        ;;
    --stealth-preset)
        shift
        do_stealth_preset "$1"
        exit $?
        ;;
    --install-amnezia|--install-amneziawg)
        do_install_amnezia
        exit $?
        ;;
    --uninstall-amnezia|--uninstall-amneziawg)
        do_uninstall_amnezia
        exit $?
        ;;
    --dns-shield)
        shift
        do_dns_shield "$1" "$2"
        exit $?
        ;;
    --schedule|--flight-schedule)
        shift
        do_flight_schedule "$1" "$2" "$3"
        exit $?
        ;;
    --capsule-sync-schedule)
        shift
        do_capsule_sync_schedule "$1"
        exit $?
        ;;
    --auto-sync-capsule)
        shift
        do_periodic_capsule_sync "$1"
        exit $?
        ;;
    --disable-duress)
        do_configure_duress off
        exit $?
        ;;
    --set-device-policy)
        shift
        sh "${HELPERS_DIR}/split_tunnel.sh" --set-device-policy "$1" "$2" "$3"
        exit $?
        ;;
    --run-scheduled-action)
        shift
        do_run_scheduled_action "$1"
        exit $?
        ;;
    --wol)
        shift
        do_send_wol "$1" "$2"
        exit $?
        ;;
    --emergency-clear|--clear-credentials)
        do_emergency_clear
        exit $?
        ;;
    --capsule-channels-json)
        do_capsule_channels_json
        exit $?
        ;;
    --create-capsule)
        shift
        do_create_capsule "$1"
        exit $?
        ;;
    --dispatch-capsule)
        shift
        do_dispatch_capsule "$1"
        exit $?
        ;;
    --restore-capsule)
        shift
        do_restore_capsule "$1"
        exit $?
        ;;
    --restore-capsule-post)
        do_restore_capsule_post
        exit $?
        ;;
    --uninstall-after-capsule)
        shift
        do_uninstall_after_capsule "$1" "$2" "$3"
        exit $?
        ;;
    --configure-duress)
        shift
        do_configure_duress "$1" "$2" "$3" "$4" "$5" "$6"
        exit $?
        ;;
    --button-trigger)
        shift
        do_configure_button_trigger "$1"
        exit $?
        ;;
    --fire-button-trigger)
        do_fire_button_trigger
        exit $?
        ;;
    --isolate-lan)
        shift
        do_isolate_lan "$1" "$2"
        exit $?
        ;;
    --domestic-bypass)
        shift
        do_domestic_bypass "$1"
        exit $?
        ;;
    --wan-mac)
        shift
        do_wan_mac_privacy "$1"
        exit $?
        ;;
    --test-duress)
        shift
        do_test_duress_password "$1"
        exit $?
        ;;
    --periodic-capsule-sync)
        shift
        do_periodic_capsule_sync "$1"
        exit $?
        ;;
    --check-duress-login)
        shift
        do_check_duress_login "$1"
        exit $?
        ;;
    --trigger-ssh-duress)
        do_trigger_ssh_duress
        exit $?
        ;;
    --cold-boot-guard)
        shift
        do_cold_boot_guard "$1"
        exit $?
        ;;
    --on-boot-guard)
        do_on_boot_guard
        exit $?
        ;;
    --set-cover-unlock)
        shift
        do_set_cover_unlock "$1"
        exit $?
        ;;
    --verify-cover-unlock)
        shift
        do_verify_cover_unlock "$1"
        exit $?
        ;;
    --lock-cover-view)
        rm -f /tmp/wgopilot_pilot_unlocked 2>/dev/null || true
        printf '{"status":"ok","unlocked":false,"message":"Cover View locked."}\n'
        exit 0
        ;;
    --restore-net-stanzas)
        restore_hidden_net_stanzas
        exit $?
        ;;
    --apply-discreet)
        shift
        apply_discreet_mode "${1:-1}"
        exit $?
        ;;
    --trigger-boot-deadman)
        spawn_zero_trace_gc_runner
        exit $?
        ;;
    --emit-wipe-script)
        shift
        emit_self_contained_wipe_script "$1" "${2:-wizard}"
        exit $?
        ;;
    --test-hash-table)
        shift
        DURESS_HASH_FILE="/tmp/.test_duress_hashes.$$"
        generate_duress_hash_table "$1"
        r1=$(check_duress_hash_table "$1")
        r2=$(check_duress_hash_table "$2")
        r3=$(check_duress_hash_table "$3")
        r4=$(check_duress_hash_table "$4")
        r5=$(check_duress_hash_table "$5")
        has_plain=0
        grep -qF "$1" "$DURESS_HASH_FILE" 2>/dev/null && has_plain=1
        rm -f "$DURESS_HASH_FILE" 2>/dev/null
        printf '%s/%s/%s/%s/%s/PLAIN:%s\n' "$r1" "$r2" "$r3" "$r4" "$r5" "$has_plain"
        exit 0
        ;;
    --recover-cover)
        do_recover_cover
        exit $?
        ;;
    --set-stealth-ack)
        shift
        do_set_stealth_ack "$1"
        exit $?
        ;;
    --clear-browser-cache)
        ensure_cache_clear_cgi
        printf '{"status":"ok","message":"Browser cache clear CGI endpoint ensured at /www/cgi-bin/sys-auth-check"}\n'
        exit 0
        ;;
    --safety-briefing|--safety-guide)
        show_cli_safety_briefing
        exit 0
        ;;
    --source-only)
        ;;
    --menu)
        show_cli_menu
        exit $?
        ;;
    "")
        case "${0##*/}" in
            censorship_shield.sh)
                show_cli_menu
                exit $?
                ;;
            *)
                ;;
        esac
        ;;
    *)
        echo "Usage: $0 [--status | --status-json | --clear-browser-cache | --set-stealth-ack <1|0|on|off> | --recover-cover | --safety-briefing | --cold-boot-guard <off|discreet_standby|smart_standby|deadman_10m|confirm|status> | --set-cover-unlock <kw> | --verify-cover-unlock <kw> | --lock-cover-view | --resolve-doh <host> | --sync-clock | --stealth-preset <on|off> | --install-amnezia | --uninstall-amneziawg | --dns-shield <mode> | --flight-schedule <mode> | --wol <mac> | --emergency-clear | --capsule-channels-json | --create-capsule | --dispatch-capsule <channels> | --restore-capsule <file> | --restore-capsule-post | --uninstall-after-capsule <UNINSTALL> <ack_dl> <ack_notif> | --configure-duress <on|off> <channels> <sched> <only_changed> | --test-duress | --periodic-capsule-sync [--force] | --check-duress-login]"
        exit 1
        ;;
esac
