#!/bin/sh
# ==============================================================================
# Helper: Unified Settings API
# One implementation shared by the CLI (wgopilot --get / --set), the CLI menus and
# the Web Cockpit RPC layer, so all three surfaces validate and apply settings the
# same way (config file + UCI + live wg state where applicable).
#
#   settings_api.sh --get-json
#   settings_api.sh --set <KEY> <VALUE>      (prints JSON, exit 0 on success)
#   settings_api.sh --keys                   (human-readable key list)
#
# Keys: PROVIDER GATE_SELECT SERVER_GROUP MTU KEEPALIVE LOAD_THRESHOLD DNS
#       KILL_SWITCH IPV6_MODE INTERFACE WAN_GW LED_DEVICE LED_MODE
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ ! -f "${HELPERS_DIR}/common.sh" ] && [ -d "/usr/share/wgopilot/helpers" ] && HELPERS_DIR="/usr/share/wgopilot/helpers"
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

emit_ok() { # key value message
    rm -f /tmp/wgopilot_settings.cache /tmp/wgopilot_status.cache 2>/dev/null || true
    printf '{"status":"ok","key":"%s","value":"%s","message":"%s"}\n' "$(jesc "$1")" "$(jesc "$2")" "$(jesc "$3")"
    return 0
}
emit_err() { # message
    printf '{"status":"error","message":"%s"}\n' "$(jesc "$1")"
    return 1
}

_settings_provider_tm_name() {
    case "$1" in
        custom)           printf '%s' "Static Config" ;;
        nordvpn)          printf '%s' "NordVPN®" ;;
        surfshark)        printf '%s' "Surfshark®" ;;
        protonvpn|proton) printf '%s' "Proton VPN®" ;;
        mullvad)          printf '%s' "Mullvad®" ;;
        pia)              printf '%s' "PIA®" ;;
        *)                printf '%s' "$(title_case "$1")" ;;
    esac
}

_is_pool_only_standard_provider() {
    local _ip _ig _pfile
    _ip=$(printf '%s' "${1:-}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    _ig=$(printf '%s' "${2:-standard}" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
    [ -z "$_ig" ] && _ig="standard"
    [ "$_ig" = "standard" ] || return 1
    [ "$_ip" = "surfshark" ] && return 0
    _pfile="${PROVIDERS_DIR:-${HELPERS_DIR}/providers}/${_ip}.sh"
    if [ -n "$_ip" ] && [ -f "$_pfile" ] && grep -qE '^PROVIDER_POOL_ONLY_STANDARD=["'\'']?(1|true)["'\'']?[[:space:]]*$' "$_pfile" 2>/dev/null; then
        return 0
    fi
    return 1
}

list_led_devices_json() {
    local first=1 d
    printf '['
    if [ -d /sys/class/leds ]; then
        for d in /sys/class/leds/*; do
            [ -e "$d" ] || continue
            [ "${d##*/}" = "led" ] && continue
            [ $first -eq 0 ] && printf ','
            first=0
            printf '"%s"' "$(jesc "${d##*/}")"
        done
    fi
    printf ']'
}

supported_groups_json() {
    local p_script first=1 line key label
    p_script=$(get_provider_script "${1:-${eff_prov:-${PROVIDER:-nordvpn}}}")
    printf '['
    if [ -f "$p_script" ]; then
        sh "$p_script" get_supported_groups 2>/dev/null | while IFS='|' read -r key label; do
            [ -z "$key" ] && continue
            printf '{"key":"%s","label":"%s"},' "$(jesc "$key")" "$(jesc "$label")"
        done | sed 's/,$//'
    fi
    printf ']'
}

get_all_settings_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local raw_prov="${PROVIDER:-}"
    [ -z "$raw_prov" ] && raw_prov=$(get_active_session_var "ACTIVE_PROVIDER")
    local eff_prov="${raw_prov:-nordvpn}"
    local prov_cfg="0"
    if [ "${PROVIDER_CONFIGURED:-}" = "1" ]; then
        prov_cfg="1"
    elif [ -n "$raw_prov" ] && { vault_has_secret "$raw_prov" || vault_has_secret "${raw_prov}_token" || vault_has_secret "ovpn_${raw_prov}_user"; }; then
        prov_cfg="1"
    elif is_tunnel_active "$iface"; then
        prov_cfg="1"
    fi
    local auto_conn="${AUTO_CONNECT:-1}"
    local clk_sync="${CLOCK_SYNC_MODE:-auto_https}"
    local automated=0
    is_provider_automated "$eff_prov" && automated=1

    local gate=$(get_gate_select_mode)
    [ "$automated" = "0" ] && gate="custom"
    local grp="${SERVER_GROUP:-standard}"
    if [ "$automated" = "1" ] && _is_pool_only_standard_provider "$eff_prov" "$grp"; then
        case "$gate" in
            server|manual) gate="pool" ;;
        esac
    fi
    local mtu=$(get_effective_mtu "$iface" | tr -dc '0-9'); mtu=${mtu:-${DEFAULT_WG_MTU:-1350}}
    local ka=$(printf '%s' "${KEEPALIVE:-${DEFAULT_WG_KEEPALIVE:-25}}" | tr -dc '0-9'); ka=${ka:-${DEFAULT_WG_KEEPALIVE:-25}}
    local lt=$(printf '%s' "${LOAD_THRESHOLD:-${DEFAULT_LOAD_THRESHOLD:-80}}" | tr -dc '0-9'); lt=${lt:-${DEFAULT_LOAD_THRESHOLD:-80}}; lt=$(printf '%s' "$lt" | tr -dc '0-9'); lt=${lt:-80}
    local ks=$(get_killswitch_status)
    local v6=$(get_ipv6_mode)
    local cfg_if="${CFG_INTERFACE:-}"
    local cfg_gw="${CFG_WAN_GW:-}"
    local led_dev="${LED_DEVICE:-}"
    local led_mode="${LED_MODE:-pulse}"

    local eff_dns=$(get_current_effective_dns "$iface")
    local dns_mode="custom"
    local p_dns=$(get_provider_default_dns "$eff_prov")
    local cfg_dns="${DNS:-}"
    case "$cfg_dns" in
        ""|"provider"|"$p_dns")
            dns_mode="provider"
            ;;
        1.1.1.1*|1.0.0.1*)
            dns_mode="cloudflare"
            ;;
        9.9.9.9*|149.112.112.112*)
            dns_mode="quad9"
            ;;
        *)
            if is_known_provider_dns "$cfg_dns"; then
                dns_mode="provider"
            else
                dns_mode="custom"
            fi
            ;;
    esac
    [ "$automated" = "0" ] && [ -z "$cfg_dns" ] && dns_mode="auto"

    local pools=0
    provider_supports_pools "$eff_prov" && pools=1
    local has_vk=0
    vault_has_secret "$eff_prov" && has_vk=1

    # Warm Standby state (single-pass read of /tmp/wgopilot_standby.conf)
    local sb_conf="${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}"
    local sb_pinned="${STANDBY_PINNED:-0}"
    local sb_pin_t="${STANDBY_PIN_TARGET:-}"
    local sb_host="" sb_ip="" sb_load="0" sb_upd="" sb_col_ovr="0" sb_col_pin=""
    if [ -f "$sb_conf" ]; then
        local _sbl _sbk _sbv _cr
        _cr=$(printf '\r')
        while IFS= read -r _sbl || [ -n "$_sbl" ]; do
            case "$_sbl" in
                *=*)
                    _sbk="${_sbl%%=*}"
                    _sbv="${_sbl#*=}"; _sbv="${_sbv%"$_cr"}"
                    case "$_sbk" in
                        STANDBY_HOST) sb_host="$_sbv" ;;
                        STANDBY_IP)   sb_ip="$_sbv" ;;
                        STANDBY_LOAD) sb_load=$(printf '%s' "$_sbv" | tr -dc '0-9'); sb_load="${sb_load:-0}" ;;
                        UPDATED_AT)   sb_upd="$_sbv" ;;
                        STANDBY_COLLISION_OVERRIDE) sb_col_ovr="$_sbv" ;;
                        STANDBY_COLLISION_PIN)      sb_col_pin="$_sbv" ;;
                    esac
                    ;;
            esac
        done < "$sb_conf"
    fi
    if [ -z "$sb_host" ] && [ "$automated" = "0" ]; then
        local sb_prof="${STANDBY_PROFILE:-}"
        [ -n "$sb_prof" ] && sb_host="${sb_prof}.conf"
    fi
    local sb_cands_raw="" sb_mode_type="server" sb_cands_arr="[]"
    if [ -f "${HELPERS_DIR}/standby_manager.sh" ]; then
        sb_cands_raw=$(sh "${HELPERS_DIR}/standby_manager.sh" --candidates-json --fast 2>/dev/null)
        if [ -n "$sb_cands_raw" ]; then
            case "$sb_cands_raw" in
                *'"mode_type":"pool"'*) sb_mode_type="pool" ;;
                *'"mode_type":"conf"'*) sb_mode_type="conf" ;;
                *) sb_mode_type="server" ;;
            esac
            sb_cands_arr="${sb_cands_raw#*\"candidates\":}"
            sb_cands_arr="${sb_cands_arr%\}}"
            [ -z "$sb_cands_arr" ] && sb_cands_arr="[]"
        fi
    fi

    # Advanced Avionics & Tuning Settings (already populated by load_config in 1 pass)
    local rot_sched="${ROTATE_SCHEDULE:-off}"
    local adv_ep_port="${WG_ENDPOINT_PORT:-}"
    local adv_listen="${WG_LISTEN_PORT:-}"
    [ -z "$adv_listen" ] && adv_listen=$(uci -q get network.${iface}.listen_port)
    local adv_fwmark="${WG_FWMARK:-}"
    [ -z "$adv_fwmark" ] && adv_fwmark=$(uci -q get network.${iface}.fwmark)
    local adv_metric="${WG_METRIC:-}"
    if [ -z "$adv_metric" ]; then
        local _uci_met=$(uci -q get network.${iface}.metric)
        [ -n "$_uci_met" ] && [ "$_uci_met" != "5" ] && adv_metric="$_uci_met"
    fi
    local adv_nhr="${WG_NOHOSTROUTE:-0}"
    local raw_psk
    raw_psk=$(get_wg_preshared_key 2>/dev/null || printf '%s' "${WG_PRESHARED_KEY:-}")
    [ -z "$raw_psk" ] && raw_psk=$(get_uci_wg_peer_opt "$iface" "preshared_key" 2>/dev/null)
    local adv_psk_set="0"
    is_wireguard_key_valid "$raw_psk" && adv_psk_set="1"
    unset -v raw_psk
    local adv_aips="${ALLOWED_IPS_OVERRIDE:-}"
    local adv_route_aips="${ROUTE_ALLOWED_IPS:-1}"
    local adv_dns_hijack="${DNS_HIJACK:-0}"
    local adv_block_dot_doh="${BLOCK_DOT_DOH:-0}"
    local adv_block_quic="${BLOCK_QUIC:-0}"
    local adv_mtu_fix="${MTU_FIX:-1}"
    local adv_ttl=$(printf '%s' "${TTL_SPOOF:-0}" | tr -dc '0-9'); adv_ttl=${adv_ttl:-0}
    local adv_ep_wd="${ENDPOINT_WATCHDOG:-1}"
    local adv_hs_to=$(printf '%s' "${HANDSHAKE_TIMEOUT:-${DEFAULT_HANDSHAKE_TIMEOUT:-180}}" | tr -dc '0-9'); adv_hs_to=${adv_hs_to:-${DEFAULT_HANDSHAKE_TIMEOUT:-180}}
    local adv_sg_kbps=$(printf '%s' "${STREAM_GUARD_KBPS:-${DEFAULT_STREAM_GUARD_KBPS:-1500}}" | tr -dc '0-9'); adv_sg_kbps=${adv_sg_kbps:-${DEFAULT_STREAM_GUARD_KBPS:-1500}}
    local key_rot_sched="${KEY_ROTATE_SCHEDULE:-off}"
    local log_ret="${LOG_RETENTION:-7d}"
    local rep_clean="${REPORT_CLEANUP_DAYS:-7d}"
    local rep_stats=$(get_report_temp_files_stats 2>/dev/null || echo "0|0|0")
    local rep_cnt=$(printf '%s' "$rep_stats" | cut -d'|' -f1 | tr -dc '0-9'); rep_cnt=${rep_cnt:-0}
    local rep_kb=$(printf '%s' "$rep_stats" | cut -d'|' -f3 | tr -dc '0-9'); rep_kb=${rep_kb:-0}
    local free_ram_kb=$({ df -kP /tmp 2>/dev/null || df -k /tmp 2>/dev/null; } | awk 'END {if (NF >= 4) print $(NF-2)}' | tr -dc '0-9')
    [ -z "$free_ram_kb" ] && free_ram_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null | tr -dc '0-9')
    free_ram_kb=${free_ram_kb:-16384}
    local adv_discreet="${DISCREET_MODE:-0}"
    local adv_stealth="${STEALTH_MODE:-0}"
    local cold_boot_g="${COLD_BOOT_GUARD:-off}"
    local adv_doh="${DOH_BOOTSTRAP:-0}"
    local adv_ext_tun="${EXTERNAL_TRANSPORT_IFACE:-}"
    local dns_shield_m="${DNS_SHIELD_MODE:-off}"
    local dns_shield_u="${DNS_SHIELD_URL:-}"
    local fl_sched_m="${FLIGHT_SCHEDULE_MODE:-off}"
    local fl_sched_s="${FLIGHT_SCHEDULE_START:-22}"
    local fl_sched_e="${FLIGHT_SCHEDULE_END:-6}"
    local max_ram_p=$(printf '%s' "${MAX_RAM_PCT:-${DEFAULT_MAX_RAM_PCT:-80}}" | tr -dc '0-9'); max_ram_p=${max_ram_p:-${DEFAULT_MAX_RAM_PCT:-80}}
    local dur_btn_m="${DURESS_BTN_MODE:-off}"
    local srv_iso_l="${SERVER_ISOLATE_LAN:-0}"
    local dom_byp_c="${DOMESTIC_BYPASS_COUNTRY:-off}"
    local wan_mac_m="${WAN_MAC_MODE:-default}"
    case "$(printf '%s' "$wan_mac_m" | tr 'A-Z' 'a-z')" in
        restore|default|factory|off|0|"") wan_mac_m="default" ;;
    esac
    local wan_mac_o="${ORIG_WAN_MAC:-${WAN_MAC_ORIG:-}}"
    local wan_mac_c="${WAN_MAC_CURRENT:-}"
    if [ -z "$wan_mac_c" ]; then
        local _w_if=$(detect_wan_iface_name 2>/dev/null)
        [ -z "$_w_if" ] && _w_if="wan"
        wan_mac_c=$(uci -q get "network.${_w_if}.macaddr" 2>/dev/null)
        if [ -z "$wan_mac_c" ]; then
            local _w_dev=$(detect_wan_dev 2>/dev/null)
            [ -n "$_w_dev" ] && [ -r "/sys/class/net/${_w_dev}/address" ] && read -r wan_mac_c < "/sys/class/net/${_w_dev}/address" 2>/dev/null
        fi
        wan_mac_c=$(printf '%s' "$wan_mac_c" | tr 'a-z' 'A-Z' | tr -d '\r\n ')
    fi
    local stealth_ack="${STEALTH_ACK:-0}"
    local adv_cover_audit="${COVER_AUDIT_LOG:-0}"
    local cap_rdy="0"
    local poly_cap=""
    if [ -f "${PATH_POLY_NAMES:-/etc/wgopilot/vault/.poly_names}" ]; then
        poly_cap=$(awk -F= '$1=="POLY_CAPSULE_FILE"{gsub(/["'\'']/,"",$2); print $2}' "${PATH_POLY_NAMES:-/etc/wgopilot/vault/.poly_names}" 2>/dev/null | tr -d '\r\n')
    fi
    local dur_sync_t="${DURESS_LAST_SYNC_TIME:-}"
    if [ -f "/tmp/sys-gateway-diag.bin" ] || [ -f "/etc/wgopilot/vault/duress_capsule.bin" ] || [ -n "$dur_sync_t" ] || { [ -n "$poly_cap" ] && [ -f "/tmp/${poly_cap}" ]; }; then
        cap_rdy="1"
    fi
    local cp_act=0 cp_rem=0
    if [ -f "${PATH_CAPTIVE_STATE:-/tmp/wgopilot_captive.state}" ]; then
        local cp_exp
        cp_exp=$(awk -F= '$1=="CAPTIVE_EXPIRES"{print $2}' "${PATH_CAPTIVE_STATE:-/tmp/wgopilot_captive.state}" 2>/dev/null | tr -dc '0-9')
        local now_s=$(date +%s 2>/dev/null || echo 0)
        if [ -n "$cp_exp" ] && [ "$cp_exp" -gt "$now_s" ]; then
            cp_act=1
            cp_rem=$((cp_exp - now_s))
        else
            rm -f "${PATH_CAPTIVE_STATE:-/tmp/wgopilot_captive.state}" "${PATH_CAPTIVE_PID:-/tmp/wgopilot_captive.pid}" 2>/dev/null
        fi
    fi
    local wan_if_cfg="${WAN_INTERFACE:-auto}"
    [ -z "$wan_if_cfg" ] && wan_if_cfg="auto"
    local awg_pr_cfg="${AWG_PRESET:-off}"
    local max_loss_cfg=$(printf '%s' "${MAX_LOSS_PCT:-${DEFAULT_MAX_LOSS_PCT:-40}}" | tr -dc '0-9'); max_loss_cfg=${max_loss_cfg:-${DEFAULT_MAX_LOSS_PCT:-40}}
    local max_rtt_cfg=$(printf '%s' "${MAX_RTT_MS:-${DEFAULT_MAX_RTT_MS:-450}}" | tr -dc '0-9'); max_rtt_cfg=${max_rtt_cfg:-${DEFAULT_MAX_RTT_MS:-450}}
    local idle_lock_m=$(printf '%s' "${IDLE_LOCK_MINUTES:-${DEFAULT_IDLE_LOCK_MINUTES:-15}}" | tr -dc '0-9'); idle_lock_m=${idle_lock_m:-${DEFAULT_IDLE_LOCK_MINUTES:-15}}
    local data_cap_gb=$(printf '%s' "${DATA_CAP_GB:-0}" | tr -dc '0-9'); data_cap_gb=${data_cap_gb:-0}
    local billing_reset_day=$(printf '%s' "${BILLING_RESET_DAY:-1}" | tr -dc '0-9'); billing_reset_day=${billing_reset_day:-1}
    local metered_saver="${METERED_WAN_SAVER:-0}"
    local data_warn_pct=$(printf '%s' "${DATA_CAP_WARN_PCT:-80}" | tr -dc '0-9'); data_warn_pct=${data_warn_pct:-80}

    # FEAT-07 - FEAT-10: Flight Presets, Notification Heartbeat, Bedtime, and Time-of-Day Rotation
    local fl_preset="${FLIGHT_PRESET:-wholehome}"
    local notif_hb="${NOTIFY_HEARTBEAT:-0}"
    local dev_bt_sched="${DEVICE_BEDTIME_SCHEDULE:-off}"
    local dev_bt_ips="${DEVICE_BEDTIME_IPS:-}"
    local tod_rot_sched="${TOD_ROTATION_SCHEDULE:-off}"
    local time_fmt="${TIME_FORMAT:-24h}"
    case "$(printf '%s' "$time_fmt" | tr 'A-Z' 'a-z' | tr -d ' ')" in
        12|12h|am|ampm|am/pm) time_fmt="12h" ;;
        *) time_fmt="24h" ;;
    esac

    local syslog_mir="${SYSLOG_MIRROR:-1}"
    local hook_up="${HOOK_POST_UP:-}"
    local hook_down="${HOOK_POST_DOWN:-}"
    local hook_pf="${HOOK_PORT_CHANGE:-}"
    local adv_fo="0"
    local uci_fo=$(uci -q get firewall.@defaults[0].flow_offloading)
    local uci_fo_hw=$(uci -q get firewall.@defaults[0].flow_offloading_hw)
    if [ "$uci_fo" = "1" ]; then
        if [ "$uci_fo_hw" = "1" ]; then adv_fo="2"; else adv_fo="1"; fi
    fi
    local uci_ps=$(uci -q get network.globals.packet_steering)
    local adv_ps="0"
    [ "${uci_ps:-0}" -ge 1 ] 2>/dev/null && adv_ps="1"
    local hw_cores=$(get_cpu_core_count)
    local rps_mask=$(get_cpu_bitmask_hex "$hw_cores")
    local site_lbl="${SITE_LABEL:-}"
    local r_host=""
    [ -f /proc/sys/kernel/hostname ] && read -r r_host < /proc/sys/kernel/hostname 2>/dev/null
    r_host=$(printf '%s' "$r_host" | tr -d '\r\n')
    [ -z "$r_host" ] && r_host=$(uci -q get system.@system[0].hostname || echo "OpenWrt")
    local auto_upd="${AUTO_UPDATE:-0}"
    local advisories_en="${ADVISORIES_ENABLED:-1}"
    local upd_avail="0"
    local upd_rb="0"
    local upd_err=""
    local upd_cause=""
    local upd_rec=""
    local upd_fix=""
    local lat_ver="${WGOPILOT_VERSION:-1.0.0}"
    if [ -f "${UPDATE_STATUS_CACHE:-/tmp/wgopilot_update_status}" ]; then
        local _ul _uk _uv _ucr
        _ucr=$(printf '\r')
        while IFS= read -r _ul || [ -n "$_ul" ]; do
            case "$_ul" in
                *=*)
                    _uk="${_ul%%=*}"
                    _uv="${_ul#*=}"; _uv="${_uv%"$_ucr"}"
                    case "$_uk" in
                        UPDATE_AVAILABLE)           upd_avail="$_uv" ;;
                        ROLLED_BACK)                upd_rb="$_uv" ;;
                        LAST_UPDATE_ERROR)          upd_err="$_uv" ;;
                        LAST_UPDATE_CAUSE)          upd_cause="$_uv" ;;
                        LAST_UPDATE_RECOMMENDATION) upd_rec="$_uv" ;;
                        LAST_UPDATE_FIX_DESC)       upd_fix="$_uv" ;;
                        LATEST_VERSION)             [ -n "$_uv" ] && lat_ver="$_uv" ;;
                    esac
                    ;;
            esac
        done < "${UPDATE_STATUS_CACHE:-/tmp/wgopilot_update_status}"
    fi
    local owrt_ver=$(get_openwrt_version)

    printf '{"status":"ok",'
    printf '"version":"%s","openwrt_version":"%s","latest_version":"%s","update_available":%s,"auto_update":%s,"advisories_enabled":%s,"update_rolled_back":%s,"last_update_error":"%s","last_update_cause":"%s","last_update_recommendation":"%s","last_update_fix_desc":"%s",' \
        "$(jesc "${WGOPILOT_VERSION:-1.0.0}")" "$(jesc "$owrt_ver")" "$(jesc "$lat_ver")" "$(jbool "$upd_avail")" "$(jbool "$auto_upd")" "$(jbool "$advisories_en")" "$(jbool "$upd_rb")" "$(jesc "$upd_err")" "$(jesc "$upd_cause")" "$(jesc "$upd_rec")" "$(jesc "$upd_fix")"
    printf '"site_label":"%s","router_hostname":"%s",' "$(jesc "$site_lbl")" "$(jesc "$r_host")"
    printf '"provider":"%s","provider_configured":%s,"provider_label":"%s","provider_automated":%s,"supports_pools":%s,"has_vault_key":%s,"auto_connect":%s,"clock_sync_mode":"%s","remote_catalog_sync":"%s",' \
        "$(jesc "$raw_prov")" "$(jbool "$prov_cfg")" "$(jesc "$([ -n "$raw_prov" ] && title_case "$raw_prov" || echo "Not Selected Yet")")" "$(jbool $automated)" "$(jbool $pools)" "$(jbool $has_vk)" "$(jbool "$auto_conn")" "$(jesc "$clk_sync")" "$(jesc "${REMOTE_CATALOG_SYNC:-manual}")"
    printf '"gate_select":"%s","server_group":"%s","groups":%s,' "$(jesc "$gate")" "$(jesc "$grp")" "$(supported_groups_json "$eff_prov")"
    printf '"mtu":%d,"keepalive":%d,"persistent_keepalive":%d,"load_threshold":%d,"rotate_schedule":"%s","key_rotate_schedule":"%s","log_retention":"%s","report_cleanup_days":"%s","report_temp_files_count":%d,"report_temp_files_kb":%d,"free_ram_kb":%d,"syslog_mirror":%s,' \
        "${mtu:-${DEFAULT_WG_MTU:-1350}}" "$ka" "$ka" "${lt:-80}" "$(jesc "$rot_sched")" "$(jesc "$key_rot_sched")" "$(jesc "$log_ret")" "$(jesc "$rep_clean")" "$rep_cnt" "$rep_kb" "$free_ram_kb" "$(jbool "$syslog_mir")"
    printf '"flight_preset":"%s","notify_heartbeat":"%s","notify_peer_connect":%s,"device_bedtime_schedule":"%s","device_bedtime_ips":"%s","tod_rotation_schedule":"%s","time_format":"%s",' \
        "$(jesc "$fl_preset")" "$(jesc "$notif_hb")" "$([ "$(get_config_value "NOTIFY_PEER_CONNECT" "0")" = "1" ] && echo true || echo false)" "$(jesc "$dev_bt_sched")" "$(jesc "$dev_bt_ips")" "$(jesc "$tod_rot_sched")" "$(jesc "$time_fmt")"
    printf '"kill_switch":%s,"ipv6_mode":"%s","discreet_mode":%s,"cover_audit_log":%s,"stealth_mode":%s,"stealth_ack":%s,"capsule_ready":%s,"cold_boot_guard":"%s","doh_bootstrap":%s,"external_transport_iface":"%s","dns_shield_mode":"%s","dns_shield_url":"%s","flight_schedule_mode":"%s","flight_schedule_start":"%s","flight_schedule_end":"%s","max_ram_pct":%d,"duress_button_mode":"%s","server_isolate_lan":%s,"domestic_bypass":"%s","wan_mac_mode":"%s","wan_mac_orig":"%s","wan_mac_current":"%s","captive_portal_active":%s,"captive_portal_remaining":%d,"wan_interface":"%s","awg_preset":"%s","max_loss_pct":%d,"max_rtt_ms":%d,"idle_lock_minutes":%d,"data_cap_gb":%d,"billing_reset_day":%d,"metered_wan_saver":%s,"data_cap_warn_pct":%d,' \
        "$(jbool "$ks")" "$(jesc "$v6")" "$(jbool "$adv_discreet")" "$(jbool "$adv_cover_audit")" "$(jbool "$adv_stealth")" "$(jbool "$stealth_ack")" "$(jbool "$cap_rdy")" "$(jesc "$cold_boot_g")" "$(jbool "$adv_doh")" "$(jesc "$adv_ext_tun")" "$(jesc "$dns_shield_m")" "$(jesc "$dns_shield_u")" "$(jesc "$fl_sched_m")" "$(jesc "${fl_sched_s%%:*}")" "$(jesc "${fl_sched_e%%:*}")" "${max_ram_p:-80}" "$(jesc "$dur_btn_m")" "$(jbool "$srv_iso_l")" "$(jesc "$dom_byp_c")" "$(jesc "$wan_mac_m")" "$(jesc "$wan_mac_o")" "$(jesc "$wan_mac_c")" "$(jbool "$cp_act")" "$cp_rem" "$(jesc "$wan_if_cfg")" "$(jesc "$awg_pr_cfg")" "$max_loss_cfg" "$max_rtt_cfg" "$idle_lock_m" "$data_cap_gb" "$billing_reset_day" "$(jbool "$metered_saver")" "$data_warn_pct"
    printf '"dns":{"effective":"%s","mode":"%s","provider_default":"%s"},' "$(jesc "$eff_dns")" "$dns_mode" "$(jesc "$p_dns")"
    printf '"interface":"%s","interface_effective":"%s","wan_gw":"%s",' "$(jesc "$cfg_if")" "$(jesc "$iface")" "$(jesc "$cfg_gw")"
    printf '"led":{"device":"%s","mode":"%s","devices":%s},' "$(jesc "$led_dev")" "$(jesc "$led_mode")" "$(list_led_devices_json)"
    printf '"standby":{"pinned":%s,"pin_target":"%s","host":"%s","ip":"%s","load":"%s","updated":"%s","mode_type":"%s","collision_override":%s,"collision_pin":"%s","candidates":%s},' \
        "$(jbool "$sb_pinned")" "$(jesc "$sb_pin_t")" "$(jesc "$sb_host")" "$(jesc "$sb_ip")" "$(jesc "${sb_load:-0}")" "$(jesc "$sb_upd")" "$(jesc "$sb_mode_type")" "$(jbool "$sb_col_ovr")" "$(jesc "$sb_col_pin")" "${sb_cands_arr:-[]}"
    printf '"advanced":{'
    printf '"stealth_ack":%s,"capsule_ready":%s,' "$(jbool "$stealth_ack")" "$(jbool "$cap_rdy")"
    printf '"discreet_mode":%s,"cover_audit_log":%s,"stealth_mode":%s,"cold_boot_guard":"%s","doh_bootstrap":%s,"external_transport_iface":"%s",' \
        "$(jbool "$adv_discreet")" "$(jbool "$adv_cover_audit")" "$(jbool "$adv_stealth")" "$(jesc "$cold_boot_g")" "$(jbool "$adv_doh")" "$(jesc "$adv_ext_tun")"
    printf '"wg_endpoint_port":"%s","wg_listen_port":"%s","wg_fwmark":"%s","wg_metric":"%s","wg_nohostroute":%s,"wg_preshared_key_set":%s,' \
        "$(jesc "$adv_ep_port")" "$(jesc "$adv_listen")" "$(jesc "$adv_fwmark")" "$(jesc "$adv_metric")" "$(jbool "$adv_nhr")" "$(jbool "$adv_psk_set")"
    printf '"allowed_ips_override":"%s","route_allowed_ips":%s,' \
        "$(jesc "$adv_aips")" "$(jbool "$adv_route_aips")"
    printf '"dns_hijack":%s,"block_dot_doh":%s,"block_quic":%s,"mtu_fix":%s,"ttl_spoof":%d,' \
        "$(jbool "$adv_dns_hijack")" "$(jbool "$adv_block_dot_doh")" "$(jbool "$adv_block_quic")" "$(jbool "$adv_mtu_fix")" "$adv_ttl"
    printf '"endpoint_watchdog":%s,"handshake_timeout":%d,"stream_guard_kbps":%d,"max_loss_pct":%d,"max_rtt_ms":%d,"rotate_schedule":"%s","key_rotate_schedule":"%s","syslog_mirror":%s,' \
        "$(jbool "$adv_ep_wd")" "$adv_hs_to" "$adv_sg_kbps" "$max_loss_cfg" "$max_rtt_cfg" "$(jesc "$rot_sched")" "$(jesc "$key_rot_sched")" "$(jbool "$syslog_mir")"
    printf '"hook_post_up":"%s","hook_post_down":"%s","hook_port_change":"%s",' \
        "$(jesc "$hook_up")" "$(jesc "$hook_down")" "$(jesc "$hook_pf")"
    printf '"flow_offloading":%d,"packet_steering":%s,"cpu_cores":%d,"rps_mask":"0x%s"' \
        "$adv_fo" "$(jbool "$adv_ps")" "${hw_cores:-1}" "$(jesc "$rps_mask")"
    printf '}'
    printf '}\n'
}

get_json() {
    get_all_settings_json "$@"
}

set_setting_json() {
    local key=$(echo "$1" | tr 'a-z' 'A-Z' | tr -d '\r ')
    local val="$2"
    if [ "$val" = "@env" ] && [ -n "$WGOPILOT_SECRET_PAYLOAD" ]; then
        val="$WGOPILOT_SECRET_PAYLOAD"
        unset -v WGOPILOT_SECRET_PAYLOAD
    fi
    val=$(printf '%s' "$val" | tr -d '\r\n')
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"

    case "$key" in
        PROVIDER)
            case "$val" in
                ""|*[!a-z0-9_-]*)
                    emit_err "Invalid provider name '$val'. Use lowercase letters, digits, hyphens, or underscores."
                    return 1
                    ;;
            esac
            if [ "$val" != "custom" ] && [ ! -f "${PROVIDERS_DIR}/${val}.sh" ]; then
                emit_err "Unknown provider '$val'. Must be an installed provider plugin or 'custom'."
                return 1
            fi
            local old_p="${PROVIDER:-nordvpn}"
            if is_provider_automated "$old_p"; then
                set_config_value "LAST_AUTO_PROVIDER" "$old_p"
                if ! vault_has_secret "$old_p" && [ "$(get_active_session_var "ACTIVE_PROVIDER" "")" = "$old_p" ]; then
                    local cur_k=$(uci -q get network.${iface}.private_key)
                    if is_wireguard_private_key_valid "$cur_k"; then
                        vault_store_secret "$old_p" "$cur_k"
                    fi
                    unset -v cur_k
                fi
            fi
            set_config_value "PROVIDER" "$val"
            set_config_value "PROVIDER_CONFIGURED" "1"
            PROVIDER="$val"
            PROVIDER_CONFIGURED="1"
            local _has_prov_key=0 _prov_key_val=""
            if [ "$val" != "custom" ] && vault_has_secret "$val"; then
                _prov_key_val=$(vault_get_secret "$val")
                if is_wireguard_private_key_valid "$_prov_key_val"; then
                    _has_prov_key=1
                else
                    _prov_key_val=""
                fi
            fi
            local _tun_act=0
            is_tunnel_active "$iface" && _tun_act=1
            local _live_p
            _live_p=$(get_active_session_var "ACTIVE_PROVIDER" "")
            [ -z "$_live_p" ] && _live_p="$old_p"
            local _old_name=""
            _old_name=$(_settings_provider_tm_name "$_live_p")
            if [ "$old_p" != "$val" ]; then
                local _new_lt
                _new_lt=$(get_config_value "LAST_TARGET_${val}" "")
                set_config_value "LAST_ENDPOINT_DOMAIN" ""
                set_config_value "CITY_POOL_DOMAIN" ""
                CITY_POOL_DOMAIN=""
                if [ "$(provider_cap "$val" supports_openvpn "1")" != "1" ]; then
                    set_config_value "TUNNEL_PROTOCOL" "wireguard"
                    TUNNEL_PROTOCOL="wireguard"
                fi
                if [ "$_tun_act" -eq 0 ] || [ -z "$(get_active_session_var "ACTIVE_PROVIDER" "")" ]; then
                    set_active_session_var "ACTIVE_PROVIDER" "$val"
                    set_active_session_var "ACTIVE_ENDPOINT_DOMAIN" ""
                    set_active_session_var "ACTIVE_HOSTNAME" ""
                    set_active_session_var "ACTIVE_SERVER_ID" ""
                    set_active_session_var "ACTIVE_IP" ""
                    set_active_session_var "ACTIVE_PUBKEY" ""
                    set_active_session_var "ACTIVE_PROFILE" ""
                    set_active_session_var "ACTIVE_CITY" ""
                    set_active_session_var "ACTIVE_TARGET" "$_new_lt"
                fi
                set_active_session_var "LAST_ENDPOINT_DOMAIN" ""
                set_active_session_var "LAST_HOSTNAME" ""
                set_active_session_var "LAST_SERVER_ID" ""
                set_active_session_var "LAST_IP" ""
                set_active_session_var "LAST_PUBKEY" ""
                set_active_session_var "LAST_PROFILE" ""
                set_active_session_var "LAST_CITY" ""
                set_active_session_var "LAST_TARGET" "$_new_lt"
                persist_active_session
                rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_settings.cache /tmp/wgopilot_standby_cands.cache 2>/dev/null
                if [ -f "${HELPERS_DIR}/port_forward.sh" ]; then
                    sh "${HELPERS_DIR}/port_forward.sh" --clear >/dev/null 2>&1 || true
                fi
                if [ "$_tun_act" -eq 0 ]; then
                    local _p_sec
                    _p_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _p_sec="@wireguard_${iface}[0]"
                    uci -q delete "network.${iface}.endpoint_host" 2>/dev/null
                    uci -q delete "network.${iface}.endpoint_port" 2>/dev/null
                    uci -q delete "network.${iface}.public_key" 2>/dev/null
                    uci -q delete "network.${iface}.preshared_key" 2>/dev/null
                    uci -q delete "network.${_p_sec}.endpoint_host" 2>/dev/null
                    uci -q delete "network.${_p_sec}.endpoint_port" 2>/dev/null
                    uci -q delete "network.${_p_sec}.public_key" 2>/dev/null
                    uci -q delete "network.${_p_sec}.preshared_key" 2>/dev/null
                    if ! vault_has_secret "$val"; then
                        uci -q delete "network.${iface}.private_key" 2>/dev/null
                    fi
                else
                    debug_trace "PROVIDER_SWITCH_DEFERRED_UCI: old=${old_p} new=${val} reason=tunnel_active"
                fi
                local _cache_d="${DIR_CACHE:-/tmp/wgopilot_cache}"
                rm -f "${_cache_d}/countries.json" "${_cache_d}/countries_sorted.txt" "${_cache_d}/cities_by_cc.txt" "${_cache_d}"/cities_*.txt "${_cache_d}/city_codes.txt" "${_cache_d}/cache_provider.txt" 2>/dev/null
            elif [ "$_tun_act" -eq 0 ] && [ "$(get_active_session_var "ACTIVE_PROVIDER" "")" != "$val" ]; then
                set_active_session_var "ACTIVE_PROVIDER" "$val"
                persist_active_session
                rm -f /tmp/wgopilot_status.cache /tmp/wgopilot_settings.cache /tmp/wgopilot_standby_cands.cache 2>/dev/null
            fi
            if [ "$val" = "custom" ]; then
                unset -v _prov_key_val
                local curr_dns=$(get_config_value "DNS")
                if is_known_provider_dns "$curr_dns"; then
                    set_config_value "DNS" ""
                    [ "$_tun_act" -eq 0 ] && uci -q delete network.${iface}.dns
                fi
                [ "$_tun_act" -eq 0 ] && uci_commit_if_changed network
                if [ "$old_p" != "$val" ]; then
                    local cur_pin_t=$(get_config_value "STANDBY_PIN_TARGET" "")
                    case "$cur_pin_t" in
                        conf:*) ;;
                        *)
                            set_config_value "STANDBY_PINNED" "0"
                            set_config_value "STANDBY_PIN_HOST" ""
                            set_config_value "STANDBY_PIN_TARGET" ""
                            set_config_value "STANDBY_PIN_PUBKEY" ""
                            rm -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" /tmp/wgopilot_cache/nord_* /tmp/wgopilot_cache/protonvpn_* /tmp/wgopilot_cache/surfshark_* /tmp/wgopilot_cache/mullvad_* /tmp/wgopilot_cache/pia_* /tmp/wgopilot_cache/cities_*.txt /tmp/wgopilot_cache/countries.json /tmp/wgopilot_cache/countries_sorted.txt /tmp/wgopilot_cache/cities_by_cc.txt /tmp/wgopilot_cache/city_codes.txt /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null
                            ;;
                    esac
                fi
                rm -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" /tmp/wgopilot_cache/nord_* /tmp/wgopilot_cache/protonvpn_* /tmp/wgopilot_cache/surfshark_* /tmp/wgopilot_cache/mullvad_* /tmp/wgopilot_cache/pia_* /tmp/wgopilot_cache/cities_*.txt /tmp/wgopilot_cache/countries.json /tmp/wgopilot_cache/countries_sorted.txt /tmp/wgopilot_cache/cities_by_cc.txt /tmp/wgopilot_cache/city_codes.txt /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null
                set_config_value "CITY_POOL_DOMAIN" ""
                remove_cron_job "build_cache.sh"
                remove_cron_job "sync_airports.sh"
                ( sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
                if [ "$_tun_act" -eq 1 ] && [ "$_live_p" != "custom" ]; then
                    emit_ok "$key" "$val" "Default mode set to Static Config (live tunnel remains on ${_old_name} until you launch a .conf/.ovpn profile)."
                else
                    emit_ok "$key" "$val" "Switched to Static Config Mode."
                fi
            else
                if [ "$old_p" != "$val" ]; then
                    set_config_value "STANDBY_PINNED" "0"
                    set_config_value "STANDBY_PIN_HOST" ""
                    set_config_value "STANDBY_PIN_TARGET" ""
                    set_config_value "STANDBY_PIN_PUBKEY" ""
                    set_config_value "STANDBY_CONF_FILE" ""
                    set_config_value "STANDBY_PROFILE" ""
                    rm -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" /tmp/wgopilot_cache/nord_* /tmp/wgopilot_cache/protonvpn_* /tmp/wgopilot_cache/surfshark_* /tmp/wgopilot_cache/mullvad_* /tmp/wgopilot_cache/pia_* /tmp/wgopilot_cache/cities_*.txt /tmp/wgopilot_cache/countries.json /tmp/wgopilot_cache/countries_sorted.txt /tmp/wgopilot_cache/cities_by_cc.txt /tmp/wgopilot_cache/city_codes.txt /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null
                fi
                set_config_value "LAST_AUTO_PROVIDER" "$val"
                set_active_session_var "ACTIVE_PROFILE" ""
                local p_script=$(get_provider_script "$val")
                if [ "$_tun_act" -eq 0 ]; then
                    if [ "$_has_prov_key" = "1" ] && [ -n "$_prov_key_val" ]; then
                        uci_set_secret_opt "network.${iface}.private_key" "$_prov_key_val"
                    elif ! vault_has_secret "$val"; then
                        uci -q delete "network.${iface}.private_key" 2>/dev/null
                    fi
                fi
                unset -v _prov_key_val
                local supp_grps=$(sh "$p_script" get_supported_groups 2>/dev/null)
                if [ -n "$supp_grps" ] && ! echo "$supp_grps" | grep -q "^${SERVER_GROUP:-standard}|"; then
                    set_config_value "SERVER_GROUP" "standard"
                    SERVER_GROUP="standard"
                fi
                local curr_gs=$(get_config_value "GATE_SELECT" "${GATE_SELECT:-pool}")
                if [ "$curr_gs" = "pool" ] && ! provider_supports_pools "$val"; then
                    set_config_value "GATE_SELECT" "server"
                    GATE_SELECT="server"
                elif _is_pool_only_standard_provider "$val" "${SERVER_GROUP:-standard}"; then
                    case "$curr_gs" in
                        server|manual)
                            set_config_value "GATE_SELECT" "pool"
                            GATE_SELECT="pool"
                            set_config_value "USE_RECOMMENDED" "1"
                            ;;
                    esac
                fi
                # Only overwrite live interface addresses & upstream DNS immediately when the tunnel is offline
                if [ "$_tun_act" -eq 0 ]; then
                    local p_ip=$(sh "$p_script" get_default_client_ip 2>/dev/null)
                    local _aips_ovr=$(get_config_value "ALLOWED_IPS_OVERRIDE" "${ALLOWED_IPS_OVERRIDE:-}")
                    local _uci_aips=""
                    if [ -n "$_aips_ovr" ] && [ "$_aips_ovr" != "auto" ]; then
                        _uci_aips=$(normalize_cidr_list "$_aips_ovr" 2>/dev/null)
                        [ -z "$_uci_aips" ] && _uci_aips=$(printf '%s' "$_aips_ovr" | tr ',' ' ' | tr -s ' \t' ' ' | sed 's/^ //;s/ $//')
                    fi
                    if [ "$(get_ipv6_mode)" = "tunnel" ]; then
                        local p_ip6=$(sh "$p_script" get_default_client_ipv6 2>/dev/null)
                        if [ -n "$p_ip6" ]; then
                            p_ip="${p_ip} ${p_ip6}"
                            uci set network.${iface}.ipv6='1'
                            uci set network.@wireguard_${iface}[0].allowed_ips="${_uci_aips:-0.0.0.0/0 ::/0}" 2>/dev/null
                        else
                            uci set network.${iface}.ipv6='0'
                            uci set network.@wireguard_${iface}[0].allowed_ips="${_uci_aips:-0.0.0.0/0}" 2>/dev/null
                        fi
                    else
                        uci set network.${iface}.ipv6='0'
                        uci set network.@wireguard_${iface}[0].allowed_ips="${_uci_aips:-0.0.0.0/0}" 2>/dev/null
                    fi
                    [ -n "$p_ip" ] && uci set network.${iface}.addresses="$p_ip"
                    uci_commit_if_changed network
                    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" != "ovpn" ] && [ ! -d /sys/class/net/tun_ovpn ]; then
                        apply_dns_settings "$val" "" 0 >/dev/null 2>&1
                    fi
                else
                    debug_trace "PROVIDER_SWITCH_DEFERRED_UCI_NET: old=${old_p} new=${val} reason=tunnel_active"
                fi
                set_cron_job "autopilot.sh" "*/5 * * * * ${INSTALL_DIR}/helpers/autopilot.sh --silent"
                set_cron_job "build_cache.sh" "0 3 * * * ${INSTALL_DIR}/helpers/build_cache.sh >/dev/null 2>&1"
                set_cron_job "sync_airports.sh" "0 4 1 * * ${INSTALL_DIR}/helpers/sync_airports.sh >/dev/null 2>&1"
                if [ "$old_p" != "$val" ] || [ ! -s "/tmp/wgopilot_cache/countries_sorted.txt" ]; then
                    rm -f "${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}" /tmp/wgopilot_cache/nord_* /tmp/wgopilot_cache/protonvpn_* /tmp/wgopilot_cache/surfshark_* /tmp/wgopilot_cache/mullvad_* /tmp/wgopilot_cache/pia_* /tmp/wgopilot_cache/cities_*.txt /tmp/wgopilot_cache/countries.json /tmp/wgopilot_cache/countries_sorted.txt /tmp/wgopilot_cache/cities_by_cc.txt /tmp/wgopilot_cache/city_codes.txt /tmp/wgopilot_cache/cache_provider.txt 2>/dev/null
                    ( sh "${HELPERS_DIR}/build_cache.sh" "$val" >/dev/null 2>&1; sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 &
                fi
                local _new_name
                _new_name=$(_settings_provider_tm_name "$val")
                if [ "$_tun_act" -eq 1 ] && [ "$_live_p" != "$val" ]; then
                    emit_ok "$key" "$val" "Preferred provider set to ${_new_name} (live tunnel remains on ${_old_name} until you pick a destination)."
                else
                    emit_ok "$key" "$val" "Provider set to ${_new_name}."
                fi
            fi
            ;;
        STANDBY_CONF_FILE|STANDBY_PROFILE)
            set_config_value "$key" "$val"
            ( sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) >/dev/null 2>&1 &
            emit_ok "$key" "$val" "$key set to $val."
            ;;
        STANDBY_PINNED)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no|"") val="0" ;;
                *) emit_err "STANDBY_PINNED must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "STANDBY_PINNED" "$val"
            emit_ok "$key" "$val" "STANDBY_PINNED set to $val."
            ;;
        STANDBY_PIN_TARGET)
            val=$(printf '%s' "$val" | tr -cd 'a-zA-Z0-9_.:/-')
            set_config_value "STANDBY_PIN_TARGET" "$val"
            emit_ok "$key" "$val" "STANDBY_PIN_TARGET set to $val."
            ;;
        ACTIVE_PROFILE)
            val=$(printf '%s' "$val" | tr -cd 'a-zA-Z0-9_./-')
            set_config_value "ACTIVE_PROFILE" "$val"
            set_active_session_var "ACTIVE_PROFILE" "$val"
            persist_active_session >/dev/null 2>&1 || true
            emit_ok "$key" "$val" "ACTIVE_PROFILE set to $val."
            ;;
        OVPN_PROFILE|OVPN_ACTIVE_PROFILE)
            val=$(printf '%s' "$val" | tr -cd 'a-zA-Z0-9._/-')
            set_config_value "OVPN_ACTIVE_PROFILE" "$val"
            set_config_value "ACTIVE_OVPN_PROFILE" "$val"
            emit_ok "$key" "$val" "Default OpenVPN® profile set to $val (takes effect on next OpenVPN® connect)."
            ;;
        OVPN_STEALTH_FALLBACK)
            local n_val=""
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) n_val="1" ;;
                0|off|false|no|"") n_val="0" ;;
                *) emit_err "OVPN_STEALTH_FALLBACK must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "OVPN_STEALTH_FALLBACK" "$n_val"
            emit_ok "$key" "$n_val" "OpenVPN Stealth TCP :443 automatic fallback set to $n_val."
            ;;
        NOTIFY_PEER_CONNECT)
            local n_val=""
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) n_val="1" ;;
                0|off|false|no|"") n_val="0" ;;
                *) emit_err "NOTIFY_PEER_CONNECT must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "NOTIFY_PEER_CONNECT" "$n_val"
            emit_ok "$key" "$n_val" "Inbound travel peer connect notification set to $n_val."
            ;;
        GATE_SELECT)
            if [ "$val" = "custom" ] || [ "$val" = "static" ]; then
                local _gs_live=0
                is_tunnel_active "$iface" && _gs_live=1
                set_value "PROVIDER" "custom" >/dev/null 2>&1
                if [ "$_gs_live" -eq 1 ]; then
                    printf '{"status":"ok","key":"GATE_SELECT","value":"custom","provider":"custom","message":"Gate Select set to Static Config Mode (live tunnel remains active until you launch a .conf/.ovpn profile)."}\n'
                else
                    printf '{"status":"ok","key":"GATE_SELECT","value":"custom","provider":"custom","message":"Switched to Static Config Mode."}\n'
                fi
                return 0
            fi
            case "$val" in
                pool|server|manual|dedicated) ;;
                *) emit_err "Gate Select must be pool, server, manual, dedicated, or custom."; return 1 ;;
            esac
            local eff_prov="${PROVIDER:-nordvpn}"
            local need_restore_p=0
            if ! is_provider_automated "$eff_prov"; then
                eff_prov=$(get_config_value "LAST_AUTO_PROVIDER" "nordvpn")
                is_provider_automated "$eff_prov" || eff_prov="nordvpn"
                need_restore_p=1
            fi
            local _gs_grp_raw
            _gs_grp_raw=$(get_config_value "SERVER_GROUP" "standard")
            local grp
            if type normalize_server_group_key >/dev/null 2>&1; then
                grp=$(normalize_server_group_key "$_gs_grp_raw")
            else
                grp=$(printf '%s' "${_gs_grp_raw:-standard}" | tr 'A-Z' 'a-z' | tr -d ' \t\r\n')
                [ -z "$grp" ] && grp="standard"
            fi
            local _gs_norm_msg=""
            if _is_pool_only_standard_provider "$eff_prov" "$grp"; then
                case "$val" in
                    server|manual)
                        val="pool"
                        _gs_norm_msg="Surfshark® Standard uses regional cluster pools — Gate Select set to Provider Pool."
                        ;;
                esac
            fi
            if [ "$val" = "pool" ] && { ! provider_supports_pools "$eff_prov" || [ "$grp" != "standard" ]; }; then
                emit_err "Pool mode needs a pool-capable provider and the Standard server group."; return 1
            fi
            if [ "$val" = "dedicated" ] && [ "$grp" != "dedicated" ]; then
                emit_err "Dedicated mode requires the Dedicated IP server group."; return 1
            fi
            if [ "$need_restore_p" = "1" ]; then
                set_value "PROVIDER" "$eff_prov" >/dev/null 2>&1
                PROVIDER="$eff_prov"
            fi
            set_config_value "GATE_SELECT" "$val"
            GATE_SELECT="$val"
            if [ "$val" = "manual" ]; then set_config_value "USE_RECOMMENDED" "0"; else set_config_value "USE_RECOMMENDED" "1"; fi
            sync_active_tunnel_to_gate_mode "$val" >/dev/null 2>&1
            ( sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) >/dev/null 2>&1 &
            local _gs_out_msg="${_gs_norm_msg:-Gate Select set to ${val}.}"
            printf '{"status":"ok","key":"GATE_SELECT","value":"%s","provider":"%s","message":"%s"}\n' "$(jesc "$val")" "$(jesc "${PROVIDER:-nordvpn}")" "$(jesc "$_gs_out_msg")"
            return 0
            ;;
        SERVER_GROUP)
            is_provider_automated "${PROVIDER:-nordvpn}" || { emit_err "Server groups need an automated provider."; return 1; }
            case "$val" in
                double|multihop) val="double_vpn" ;;
                tor) val="onion" ;;
            esac
            case "$val" in
                standard|p2p|double_vpn|onion|dedicated|static|port_forward|streaming) ;;
                *) emit_err "Unknown server group '$val'."; return 1 ;;
            esac
            local p_script=$(get_provider_script "${PROVIDER:-nordvpn}")
            local supp=$(sh "$p_script" get_supported_groups 2>/dev/null)
            if [ -n "$supp" ] && ! echo "$supp" | grep -q "^${val}|"; then
                emit_err "Provider ${PROVIDER:-nordvpn} does not support the '$val' group."; return 1
            fi
            set_config_value "SERVER_GROUP" "$val"
            SERVER_GROUP="$val"
            local cur_gs=$(get_config_value "GATE_SELECT" "pool")
            local gs_note=""
            if [ "$val" = "dedicated" ] && [ "$cur_gs" != "dedicated" ]; then
                set_config_value "GATE_SELECT" "dedicated"
                GATE_SELECT="dedicated"
                cur_gs="dedicated"
                gs_note=" (Gate Select set to Dedicated IP)"
            elif [ "$val" != "dedicated" ] && [ "$cur_gs" = "dedicated" ]; then
                local next_gs="server"
                if [ "$val" = "standard" ] && provider_supports_pools "${PROVIDER:-nordvpn}"; then
                    next_gs="pool"
                fi
                set_config_value "GATE_SELECT" "$next_gs"
                GATE_SELECT="$next_gs"
                cur_gs="$next_gs"
                gs_note=" (Gate Select switched from Dedicated IP to ${next_gs})"
            elif [ "$val" != "standard" ] && [ "$cur_gs" = "pool" ]; then
                set_config_value "GATE_SELECT" "server"
                GATE_SELECT="server"
                cur_gs="server"
                gs_note=" (Gate Select switched from Pool to Fastest Server)"
            elif _is_pool_only_standard_provider "${PROVIDER:-nordvpn}" "$val"; then
                case "$cur_gs" in
                    server|manual)
                        set_config_value "GATE_SELECT" "pool"
                        GATE_SELECT="pool"
                        cur_gs="pool"
                        set_config_value "USE_RECOMMENDED" "1"
                        gs_note=" (Gate Select set to Provider Pool)"
                        ;;
                esac
            fi
            local _sg_syncing=0 _sg_live=0 _sg_ovpn=0
            is_tunnel_active "$iface" && _sg_live=1
            if is_ovpn_active || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
                _sg_ovpn=1
            fi
            if [ "$cur_gs" = "pool" ] || [ "$cur_gs" = "server" ]; then
                type sync_active_tunnel_to_gate_mode >/dev/null 2>&1 || . "${HELPERS_DIR}/lib/tui_and_menus.sh" 2>/dev/null
                if [ "$_sg_live" -eq 1 ] && [ "$_sg_ovpn" -eq 0 ] && type sync_active_tunnel_to_gate_mode >/dev/null 2>&1; then
                    _sg_syncing=1
                    if [ "${WGOPILOT_NO_TUI:-0}" = "1" ]; then
                        local _sg_orig_ep _sg_orig_pk _sg_orig_tgt
                        _sg_orig_ep=$(uci -q get "network.${iface}.endpoint_host" 2>/dev/null)
                        _sg_orig_pk=$(uci -q get "network.${iface}.public_key" 2>/dev/null)
                        _sg_orig_tgt=$(get_active_session_var "LAST_TARGET" 2>/dev/null)
                        (
                            sh -c '
                                HELPERS_DIR="$1"
                                export HELPERS_DIR
                                . "$1/common.sh" >/dev/null 2>&1 || exit 1
                                _sg_mode="$2"
                                _sg_if="$3"
                                _sg_orig_ep="$4"
                                _sg_orig_pk="$5"
                                _sg_orig_tgt="$6"
                                [ -e "${LOCKFILE:-/tmp/wgopilot.lock}.d/rpcd_prelock" ] && exit 0
                                _sg_got_lock=0
                                trap '\''[ "$_sg_got_lock" = "1" ] && release_wgopilot_lock 2>/dev/null || true'\'' EXIT INT TERM HUP
                                acquire_wgopilot_lock "sync_gate_mode" 0 || exit 0
                                _sg_got_lock=1
                                _sg_cur_ep=$(uci -q get "network.${_sg_if}.endpoint_host" 2>/dev/null)
                                _sg_cur_pk=$(uci -q get "network.${_sg_if}.public_key" 2>/dev/null)
                                _sg_cur_tgt=$(get_active_session_var "LAST_TARGET" 2>/dev/null)
                                if [ "$_sg_cur_ep" = "$_sg_orig_ep" ] && [ "$_sg_cur_pk" = "$_sg_orig_pk" ] && [ "$_sg_cur_tgt" = "$_sg_orig_tgt" ]; then
                                    sync_active_tunnel_to_gate_mode "$_sg_mode"
                                fi
                            ' _ "$HELPERS_DIR" "$cur_gs" "$iface" "$_sg_orig_ep" "$_sg_orig_pk" "$_sg_orig_tgt" </dev/null >/dev/null 2>&1 &
                        )
                    else
                        sync_active_tunnel_to_gate_mode "$cur_gs" >/dev/null 2>&1
                    fi
                fi
            fi
            ( sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1 ) >/dev/null 2>&1 &
            if [ "$_sg_syncing" -eq 1 ]; then
                local _sg_msg="Server group set to ${val}${gs_note} (syncing active tunnel)."
                printf '{"status":"ok","key":"%s","value":"%s","syncing":true,"message":"%s"}\n' "$(jesc "$key")" "$(jesc "$val")" "$(jesc "$_sg_msg")"
            else
                emit_ok "$key" "$val" "Server group saved as ${val}${gs_note} (applies on next connection)."
            fi
            ;;
        MTU)
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge "${DEFAULT_MTU_MIN:-1200}" ] && [ "$val" -le "${DEFAULT_MTU_MAX:-1500}" ] || { emit_err "MTU must be a number from ${DEFAULT_MTU_MIN:-1200} to ${DEFAULT_MTU_MAX:-1500}."; return 1; }
            set_config_value "MTU" "$val"
            uci set network.${iface}.mtu="$val" 2>/dev/null
            uci_commit_if_changed network
            local _mtu_ovpn=0 _mtu_live=0 _mtu_applied=0
            if is_ovpn_active || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
                _mtu_ovpn=1
            fi
            is_tunnel_active "$iface" && _mtu_live=1
            if [ "$_mtu_ovpn" -eq 0 ] && [ "$_mtu_live" -eq 1 ]; then
                ip link set dev "$iface" mtu "$val" 2>/dev/null && _mtu_applied=1
            fi
            if [ "$_mtu_applied" -eq 1 ]; then
                emit_ok "$key" "$val" "MTU set to ${val} and applied live to ${iface}."
            else
                emit_ok "$key" "$val" "MTU saved (${val}); applies to WireGuard® on next reconnect."
            fi
            ;;
        KEEPALIVE|PERSISTENT_KEEPALIVE)
            echo "$val" | grep -qE '^[0-9]+$' || { emit_err "Keepalive must be 0 (off) or 5-120 seconds."; return 1; }
            if [ "$val" != "0" ] && { [ "$val" -lt 5 ] || [ "$val" -gt 120 ]; }; then
                emit_err "Keepalive must be 0 (off) or 5-120 seconds."; return 1
            fi
            set_config_value "KEEPALIVE" "$val"
            local _ka_peer_sec _ka_wg_bin
            _ka_peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _ka_peer_sec="@wireguard_${iface}[0]"
            _ka_wg_bin=$(_wg_bin "$iface" 2>/dev/null) || _ka_wg_bin="wg"
            uci set "network.${iface}.persistent_keepalive=$val" 2>/dev/null
            uci set "network.${_ka_peer_sec}.persistent_keepalive=$val" 2>/dev/null
            uci_commit_if_changed network
            local pk
            pk=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
            [ -z "$pk" ] && pk=$(uci -q get "network.@wireguard_${iface}[0].public_key" 2>/dev/null)
            [ -n "$pk" ] && "$_ka_wg_bin" set "$iface" peer "$pk" persistent-keepalive "$val" 2>/dev/null
            emit_ok "$key" "$val" "Keepalive set to ${val}s."
            ;;
        FLIGHT_PRESET)
            val=$(printf '%s' "$val" | tr 'A-Z' 'a-z' | tr -d ' ')
            case "$val" in
                streaming|gaming|p2p|privacy|wholehome|standard) ;;
                *) emit_err "Flight preset must be 'streaming', 'gaming', 'p2p', 'privacy', 'wholehome', or 'standard'."; return 1 ;;
            esac
            local _fp_canon="$val"
            [ "$_fp_canon" = "standard" ] && _fp_canon="wholehome"
            if ! sh "${HELPERS_DIR}/optimizer.sh" --apply-json "$_fp_canon" >/dev/null 2>&1; then
                emit_err "Failed to apply flight preset '${_fp_canon}'."
                return 1
            fi
            set_config_value "FLIGHT_PRESET" "$_fp_canon"
            load_config
            local _fp_mtu="${MTU:-${DEFAULT_WG_MTU:-1350}}"
            local _fp_ka="${KEEPALIVE:-${DEFAULT_WG_KEEPALIVE:-25}}"
            local _fp_lt="${LOAD_THRESHOLD:-${DEFAULT_LOAD_THRESHOLD:-80}}"
            case "$_fp_canon" in
                gaming)
                    emit_ok "$key" "$_fp_canon" "Gaming flight preset applied (MTU ${_fp_mtu}, Keepalive ${_fp_ka}s, ${_fp_lt}% Load Cap, Multi-Core Packet Steering & Kernel Buffers tuned)."
                    ;;
                streaming)
                    emit_ok "$key" "$_fp_canon" "Streaming flight preset applied (MTU ${_fp_mtu}, Keepalive ${_fp_ka}s, ${_fp_lt}% Load Cap, Multi-Core Packet Steering & 4K Kernel Buffers tuned)."
                    ;;
                p2p)
                    emit_ok "$key" "$_fp_canon" "P2P & Torrenting flight preset applied (MTU ${_fp_mtu}, Keepalive ${_fp_ka}s, ${_fp_lt}% Load Cap, High-Conntrack NAT Table, Cabin Seal STRICT & IPv6 Blocked)."
                    ;;
                privacy)
                    emit_ok "$key" "$_fp_canon" "Maximum Privacy flight preset applied (Cabin Seal STRICT, IPv6 Blocked, MTU ${_fp_mtu}, Keepalive ${_fp_ka}s, ${_fp_lt}% Load Cap & Multi-Core Packet Steering tuned)."
                    ;;
                wholehome)
                    emit_ok "$key" "$_fp_canon" "Whole-Home flight preset applied (Cabin Seal STRICT, IPv6 Blocked, MTU ${_fp_mtu}, Keepalive ${_fp_ka}s, ${_fp_lt}% Load Cap, Multi-Core Packet Steering & Kernel Buffers tuned)."
                    ;;
            esac
            ;;
        NOTIFY_HEARTBEAT)
            case "$val" in
                0|off|daily|weekly) ;;
                *) emit_err "Notify heartbeat must be 0, off, daily, or weekly."; return 1 ;;
            esac
            [ "$val" = "off" ] && val="0"
            set_config_value "NOTIFY_HEARTBEAT" "$val"
            emit_ok "$key" "$val" "Heartbeat notification schedule set to ${val}."
            ;;
        NOTIFY_THROTTLE|NOTIFY_THROTTLE_MINUTES)
            local _nt_val
            _nt_val=$(printf '%s' "$val" | tr -d ' ')
            if ! printf '%s' "$_nt_val" | grep -qE '^[0-9]+$' || [ "$_nt_val" -lt 5 ] || [ "$_nt_val" -gt 120 ]; then
                emit_err "NOTIFY_THROTTLE_MINUTES must be between 5 and 120 minutes."
                return 1
            fi
            if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                sh "${HELPERS_DIR}/notification_manager.sh" --save NOTIFY_THROTTLE_MINUTES "$_nt_val" >/dev/null 2>&1 || set_config_value "NOTIFY_THROTTLE_MINUTES" "$_nt_val"
            else
                set_config_value "NOTIFY_THROTTLE_MINUTES" "$_nt_val"
            fi
            emit_ok "NOTIFY_THROTTLE_MINUTES" "$_nt_val" "Notification anti-spam cooldown set to ${_nt_val} minutes."
            ;;
        DEVICE_BEDTIME_SCHEDULE)
            [ -z "$val" ] && val="off"
            if [ "$val" != "off" ] && ! echo "$val" | grep -qE '^[0-2][0-9]:[0-5][0-9]-[0-2][0-9]:[0-5][0-9]$'; then
                emit_err "Device bedtime schedule must be 'off' or HH:MM-HH:MM (e.g. 22:00-06:00)."
                return 1
            fi
            set_config_value "DEVICE_BEDTIME_SCHEDULE" "$val"
            if [ "$val" = "off" ]; then
                _settings_clear_bedtime_auto
            fi
            emit_ok "$key" "$val" "Device bedtime schedule set to ${val}."
            ;;
        DEVICE_BEDTIME_IPS)
            local clean_ips=""
            for ip in $(echo "$val" | tr ',' ' '); do
                if echo "$ip" | grep -qE '^((25[0-5]|(2[0-4]|1[0-9]|[1-9]|)[0-9])\.){3}(25[0-5]|(2[0-4]|1[0-9]|[1-9]|)[0-9])$'; then
                    clean_ips="${clean_ips:+$clean_ips,}$ip"
                fi
            done
            set_config_value "DEVICE_BEDTIME_IPS" "$clean_ips"
            if [ -z "$clean_ips" ]; then
                _settings_clear_bedtime_auto
            fi
            emit_ok "$key" "$clean_ips" "Device bedtime IP list saved."
            ;;
        TOD_ROTATION_SCHEDULE)
            if [ "$val" != "off" ] && ! echo "$val" | grep -qE '^[a-zA-Z0-9_:.,=-]+$'; then
                emit_err "Time-of-Day rotation schedule must be 'off' or HH:MM=target,HH:MM=target."
                return 1
            fi
            set_config_value "TOD_ROTATION_SCHEDULE" "$val"
            emit_ok "$key" "$val" "Time-of-day rotation schedule set to ${val}."
            ;;
        TIME_FORMAT)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z' | tr -d ' ')" in
                12|12h|am|ampm|am/pm)
                    set_config_value "TIME_FORMAT" "12h"
                    emit_ok "$key" "12h" "Time display format set to 12-hour (AM/PM)."
                    ;;
                24|24h|military)
                    set_config_value "TIME_FORMAT" "24h"
                    emit_ok "$key" "24h" "Time display format set to 24-hour (Military 22:00)."
                    ;;
                *)
                    emit_err "TIME_FORMAT must be 24h (or 24/military) or 12h (or 12/ampm)."
                    return 1
                    ;;
            esac
            ;;
        LOAD_THRESHOLD)
            is_provider_automated "${PROVIDER:-nordvpn}" || { emit_err "Load threshold needs an automated provider."; return 1; }
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 0 ] && [ "$val" -le 100 ] || { emit_err "Load threshold must be 0-100."; return 1; }
            set_config_value "LOAD_THRESHOLD" "$val"
            emit_ok "$key" "$val" "Max server load set to ${val}%."
            ;;
        DNS)
            local chosen=""
            case "$val" in
                provider) chosen=$(get_provider_default_dns "${PROVIDER:-nordvpn}") ;;
                cloudflare) chosen="${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}" ;;
                quad9) chosen="${DNS_QUAD9:-9.9.9.9 149.112.112.112}" ;;
                custom:*) chosen=$(normalize_dns_list "${val#custom:}") ;;
                *) chosen=$(normalize_dns_list "$val") ;;
            esac
            [ -n "$chosen" ] || { emit_err "No DNS servers resolved for '$val'."; return 1; }
            validate_dns_list "$chosen" >/dev/null 2>&1 || { emit_err "Invalid DNS list: $chosen. Enter 1 to 4 valid IPv4 addresses separated by spaces (e.g. 1.1.1.1 9.9.9.9)."; return 1; }
            local clean_dns="$chosen"
            set_config_value "DNS" "$clean_dns"
            uci set network.${iface}.dns="$clean_dns" 2>/dev/null
            uci_commit_if_changed network
            local _dns_live=0 _dns_ovpn=0
            is_tunnel_active "$iface" && _dns_live=1
            if is_ovpn_active || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
                _dns_ovpn=1
            fi
            if [ "$_dns_live" -eq 1 ] && [ "$_dns_ovpn" -eq 0 ]; then
                command -v sync_wgopilot_resolv_file >/dev/null 2>&1 && sync_wgopilot_resolv_file "$iface" >/dev/null 2>&1 || true
                ubus call network reload >/dev/null 2>&1
                /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null
                emit_ok "$key" "$clean_dns" "DNS set to $clean_dns and applied live."
            else
                emit_ok "$key" "$clean_dns" "DNS saved ($clean_dns); applies on next tunnel connection."
            fi
            ;;
        KILL_SWITCH)
            case "$val" in
                on|1|true|strict) set_killswitch_state 1 >/dev/null 2>&1; emit_ok "$key" "on" "Cabin Seal (kill switch) is STRICT." ;;
                off|0|false) set_killswitch_state 0 >/dev/null 2>&1; emit_ok "$key" "off" "Cabin Seal is OFF (permissive)." ;;
                *) emit_err "Kill switch must be on or off." ; return 1 ;;
            esac
            ;;
        IPV6_MODE)
            case "$val" in
                block|tunnel|native) ;;
                *) emit_err "IPv6 mode must be block, tunnel or native."; return 1 ;;
            esac
            set_ipv6_mode "$val" >/dev/null 2>&1
            emit_ok "$key" "$val" "IPv6 policy set to $val."
            ;;
        INTERFACE)
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                set_config_value "INTERFACE" ""; emit_ok "$key" "" "Interface reset to auto-detect."; return 0
            fi
            echo "$val" | grep -qE '^(tun[0-9]*|singtun[0-9]*|utun[0-9]*|awg[0-9]*|wg[0-9a-zA-Z_-]*|[A-Za-z0-9_.-]{1,15})$' && [ "${#val}" -le 15 ] || { emit_err "Invalid interface name. Must be 1–15 characters (e.g. wg0, tun0, singtun0, utun0, awg0, or wgopilot)."; return 1; }
            set_config_value "INTERFACE" "$val"
            emit_ok "$key" "$val" "Interface set to $val."
            ;;
        WAN_GW)
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                set_config_value "WAN_GW" ""
                ensure_pbr_table_100 "$(detect_wan_gw)" "$(detect_wan_dev)" 2>/dev/null
                emit_ok "$key" "" "WAN gateway reset to auto-detect."
                return 0
            fi
            is_valid_ipv4 "$val" || { emit_err "WAN gateway must be a valid IPv4 address."; return 1; }
            set_config_value "WAN_GW" "$val"
            ensure_pbr_table_100 "$val" "$(detect_wan_dev)" 2>/dev/null
            emit_ok "$key" "$val" "WAN gateway set to $val."
            ;;
        LED_DEVICE)
            if [ -n "$val" ] && [ "$val" != "off" ]; then
                [ -d "/sys/class/leds/$val" ] || { emit_err "LED '$val' not found on this router."; return 1; }
            fi
            [ "$val" = "off" ] && val=""
            set_config_value "LED_DEVICE" "$val"
            if [ -f "${HELPERS_DIR}/led_manager.sh" ]; then
                if [ -z "$val" ]; then
                    sh "${HELPERS_DIR}/led_manager.sh" --set off >/dev/null 2>&1
                elif is_tunnel_active "$iface"; then
                    sh "${HELPERS_DIR}/led_manager.sh" --set connected >/dev/null 2>&1
                else
                    sh "${HELPERS_DIR}/led_manager.sh" --set off >/dev/null 2>&1
                fi
            fi
            emit_ok "$key" "$val" "Status LED updated."
            ;;
        LED_MODE)
            case "$val" in pulse|solid) ;; *) emit_err "LED mode must be pulse or solid."; return 1 ;; esac
            set_config_value "LED_MODE" "$val"
            if [ -f "${HELPERS_DIR}/led_manager.sh" ] && is_tunnel_active "$iface"; then
                sh "${HELPERS_DIR}/led_manager.sh" --set connected >/dev/null 2>&1
            fi
            emit_ok "$key" "$val" "LED mode set to $val."
            ;;
        WG_ENDPOINT_PORT)
            local prev_cfg_port=$(get_config_value "WG_ENDPOINT_PORT" "")
            local prev_uci_port=$(uci -q get network.${iface}.endpoint_port)
            [ -z "$prev_uci_port" ] && prev_uci_port=$(uci -q get network.@wireguard_${iface}[0].endpoint_port)
            prev_uci_port="${prev_uci_port:-${DEFAULT_WG_PORT:-51820}}"
            local cur_pk=$(uci -q get network.${iface}.public_key)
            [ -z "$cur_pk" ] && cur_pk=$(uci -q get network.@wireguard_${iface}[0].public_key)
            local cur_ep=$(uci -q get network.${iface}.endpoint_host)
            [ -z "$cur_ep" ] && cur_ep=$(uci -q get network.@wireguard_${iface}[0].endpoint_host)
            local eff_port=""
            local is_reset_port=0
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "0" ] || [ "$val" = "-" ]; then
                is_reset_port=1
                local def_p=""
                if is_provider_automated "${PROVIDER:-nordvpn}"; then
                    def_p=$(get_provider_default_port)
                else
                    local act_pr=$(get_active_session_var "ACTIVE_PROFILE")
                    if [ -n "$act_pr" ] && [ -d "$CONFIG_DIR" ]; then
                        local match_cf=""
                        if [ -f "${CONFIG_DIR}/${act_pr}.conf" ]; then
                            match_cf="${CONFIG_DIR}/${act_pr}.conf"
                        elif [ -f "${CONFIG_DIR}/${act_pr}" ]; then
                            match_cf="${CONFIG_DIR}/${act_pr}"
                        else
                            local _pr_base=$(basename "$act_pr" .conf)
                            match_cf=$(find "$CONFIG_DIR" -type f ! -path "*/inbound_server/*" \( -iname "${_pr_base}.conf" -o -iname "${_pr_base}" \) 2>/dev/null | head -n1)
                        fi
                        [ -n "$match_cf" ] && [ -f "$match_cf" ] && def_p=$(parse_endpoint_port "$(parse_conf_value "$match_cf" "Endpoint")")
                    fi
                    [ -z "$def_p" ] && def_p="$prev_uci_port"
                fi
                eff_port="${def_p:-${DEFAULT_WG_PORT:-51820}}"
                set_config_value "WG_ENDPOINT_PORT" ""
            else
                echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 1 ] && [ "$val" -le 65535 ] || { emit_err "Endpoint port must be 1-65535 (or blank/auto)."; return 1; }
                eff_port="$val"
                set_config_value "WG_ENDPOINT_PORT" "$val"
            fi
            uci set network.${iface}.endpoint_port="$eff_port" 2>/dev/null
            uci set network.@wireguard_${iface}[0].endpoint_port="$eff_port" 2>/dev/null
            uci_commit_if_changed network
            if [ -n "$cur_pk" ] && [ -n "$cur_ep" ] && is_wireguard_connected "$cur_pk" 180 "$iface"; then
                if [ "$eff_port" != "$prev_uci_port" ]; then
                    local _p_start=$(date +%s 2>/dev/null || echo 0)
                    local _prev_hts=$(wg show "$iface" latest-handshakes 2>/dev/null | awk -v k="$cur_pk" '$1==k {print $2+0; exit}')
                    _prev_hts=${_prev_hts:-0}
                    wg set "$iface" peer "$cur_pk" endpoint "${cur_ep}:${eff_port}" 2>/dev/null
                    ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
                    local _pw=0 _pw_max=10 _pw_usleep=0 _hs_ok=0
                    if command -v usleep >/dev/null 2>&1; then
                        _pw_usleep=1
                        _pw_max=40
                    fi
                    while [ "$_pw" -lt "$_pw_max" ]; do
                        if { [ "$_pw_usleep" -eq 1 ] && { [ "$_pw" -eq 12 ] || [ "$_pw" -eq 24 ]; }; } || { [ "$_pw_usleep" -eq 0 ] && { [ "$_pw" -eq 3 ] || [ "$_pw" -eq 6 ]; }; }; then
                            ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
                        fi
                        local _hts=$(wg show "$iface" latest-handshakes 2>/dev/null | awk -v k="$cur_pk" '$1 == k {print $2+0; exit}')
                        if [ -n "$_hts" ] && [ "$_hts" -gt "${_prev_hts:-0}" ] 2>/dev/null && [ "$_hts" -ge "$_p_start" ] 2>/dev/null; then
                            _hs_ok=1
                            break
                        fi
                        if [ "$_pw_usleep" -eq 1 ]; then
                            usleep 250000 2>/dev/null || sleep 1
                        else
                            sleep 1
                        fi
                        _pw=$((_pw + 1))
                    done
                    if [ "$_hs_ok" -ne 1 ]; then
                        set_config_value "WG_ENDPOINT_PORT" "$prev_cfg_port"
                        uci set network.${iface}.endpoint_port="$prev_uci_port" 2>/dev/null
                        uci set network.@wireguard_${iface}[0].endpoint_port="$prev_uci_port" 2>/dev/null
                        uci_commit_if_changed network
                        wg set "$iface" peer "$cur_pk" endpoint "${cur_ep}:${prev_uci_port}" 2>/dev/null
                        ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
                        emit_err "Port ${eff_port} did not complete a WireGuard handshake on ${cur_ep} within 10s; automatically rolled back to working port ${prev_uci_port}."
                        return 1
                    fi
                fi
            fi
            if [ "$is_reset_port" -eq 1 ]; then
                emit_ok "$key" "" "Remote WireGuard port reset to provider default (${eff_port})."
            else
                emit_ok "$key" "$val" "Remote WireGuard UDP port override set to ${val}."
            fi
            ;;
        WG_LISTEN_PORT)
            local _lp_live=0 _lp_ovpn=0 _lp_hot=0 _lp_sfx="."
            is_tunnel_active "$iface" && _lp_live=1
            if is_ovpn_active || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
                _lp_ovpn=1
            fi
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "0" ] || [ "$val" = "-" ]; then
                set_config_value "WG_LISTEN_PORT" ""
                uci -q delete network.${iface}.listen_port 2>/dev/null
                uci_commit_if_changed network
                if [ "$_lp_ovpn" -eq 0 ] && wg set "$iface" listen-port 0 2>/dev/null; then
                    _lp_hot=1
                fi
                [ "$_lp_live" -eq 1 ] && [ "$_lp_hot" -eq 0 ] && _lp_sfx=" (takes effect on next tunnel reconnect)."
                emit_ok "$key" "" "Local WireGuard listen port reset to dynamic ephemeral port${_lp_sfx}"
                return 0
            fi
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 1024 ] && [ "$val" -le 65535 ] || { emit_err "Local listen port must be 1024-65535 (or blank/auto)."; return 1; }
            set_config_value "WG_LISTEN_PORT" "$val"
            uci set network.${iface}.listen_port="$val" 2>/dev/null
            uci_commit_if_changed network
            if [ "$_lp_ovpn" -eq 0 ] && wg set "$iface" listen-port "$val" 2>/dev/null; then
                _lp_hot=1
            fi
            [ "$_lp_live" -eq 1 ] && [ "$_lp_hot" -eq 0 ] && _lp_sfx=" (takes effect on next tunnel reconnect)."
            emit_ok "$key" "$val" "Local WireGuard listen port set to ${val}${_lp_sfx}"
            ;;
        WG_FWMARK)
            local _fm_live=0 _fm_ovpn=0 _fm_hot=0 _fm_sfx="."
            is_tunnel_active "$iface" && _fm_live=1
            if is_ovpn_active || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
                _fm_ovpn=1
            fi
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "none" ] || [ "$val" = "0" ] || [ "$val" = "-" ]; then
                set_config_value "WG_FWMARK" ""
                uci -q delete network.${iface}.fwmark 2>/dev/null
                uci_commit_if_changed network
                if [ "$_fm_ovpn" -eq 0 ] && wg set "$iface" fwmark off 2>/dev/null; then
                    _fm_hot=1
                fi
                [ "$_fm_live" -eq 1 ] && [ "$_fm_hot" -eq 0 ] && _fm_sfx=" (takes effect on next tunnel reconnect)."
                emit_ok "$key" "" "WireGuard fwmark cleared${_fm_sfx}"
                return 0
            fi
            echo "$val" | grep -qE '^(0x[0-9a-fA-F]{1,8}|[0-9]{1,10})$' || { emit_err "fwmark must be hex (e.g. 0xca6c) or integer."; return 1; }
            set_config_value "WG_FWMARK" "$val"
            uci set network.${iface}.fwmark="$val" 2>/dev/null
            uci_commit_if_changed network
            if [ "$_fm_ovpn" -eq 0 ] && wg set "$iface" fwmark "$val" 2>/dev/null; then
                _fm_hot=1
            fi
            [ "$_fm_live" -eq 1 ] && [ "$_fm_hot" -eq 0 ] && _fm_sfx=" (takes effect on next tunnel reconnect)."
            emit_ok "$key" "$val" "WireGuard fwmark set to ${val}${_fm_sfx}"
            ;;
        ALLOWED_IPS_OVERRIDE)
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                set_config_value "ALLOWED_IPS_OVERRIDE" ""
                local def_aips_uci="0.0.0.0/0"
                if [ "$(get_ipv6_mode)" = "tunnel" ]; then
                    local v6_cidr=""
                    type resolve_tunnel_ipv6_cidr >/dev/null 2>&1 && v6_cidr=$(resolve_tunnel_ipv6_cidr "${PROVIDER:-nordvpn}" 2>/dev/null)
                    [ -n "$v6_cidr" ] && def_aips_uci="0.0.0.0/0 ::/0"
                fi
                if [ "$(get_config_value "ROUTE_ALLOWED_IPS" "1")" != "0" ] && command -v _expand_wg_default_allowed_ips >/dev/null 2>&1; then
                    def_aips_uci=$(_expand_wg_default_allowed_ips "$def_aips_uci")
                fi
                local def_aips_wg=$(echo "$def_aips_uci" | tr ' ' ',')
                local _aip_peer_sec _aip_wg_bin
                _aip_peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _aip_peer_sec="@wireguard_${iface}[0]"
                _aip_wg_bin=$(_wg_bin "$iface" 2>/dev/null) || _aip_wg_bin="wg"
                uci set "network.${_aip_peer_sec}.allowed_ips=$def_aips_uci" 2>/dev/null
                uci_commit_if_changed network
                local pk
                pk=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
                [ -z "$pk" ] && pk=$(uci -q get "network.@wireguard_${iface}[0].public_key" 2>/dev/null)
                [ -n "$pk" ] && "$_aip_wg_bin" set "$iface" peer "$pk" allowed-ips "$def_aips_wg" 2>/dev/null
                emit_ok "$key" "" "AllowedIPs reset to default (${def_aips_uci})."
                return 0
            fi
            local clean_aips=$(normalize_cidr_list "$val")
            [ -n "$clean_aips" ] || { emit_err "Invalid CIDR list for AllowedIPs (e.g. 0.0.0.0/0 or 10.0.0.0/8)."; return 1; }
            set_config_value "ALLOWED_IPS_OVERRIDE" "$clean_aips"
            local _aip2_peer_sec _aip2_wg_bin
            _aip2_peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _aip2_peer_sec="@wireguard_${iface}[0]"
            _aip2_wg_bin=$(_wg_bin "$iface" 2>/dev/null) || _aip2_wg_bin="wg"
            uci set "network.${_aip2_peer_sec}.allowed_ips=$clean_aips" 2>/dev/null
            uci_commit_if_changed network
            local pk
            pk=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
            [ -z "$pk" ] && pk=$(uci -q get "network.@wireguard_${iface}[0].public_key" 2>/dev/null)
            [ -n "$pk" ] && "$_aip2_wg_bin" set "$iface" peer "$pk" allowed-ips "$(echo "$clean_aips" | tr ' ' ',')" 2>/dev/null
            emit_ok "$key" "$clean_aips" "AllowedIPs override set to ${clean_aips}."
            ;;
        ROUTE_ALLOWED_IPS)
            local _ra_sfx="."
            is_tunnel_active "$iface" && _ra_sfx=" (takes effect on next tunnel reconnect)."
            case "$val" in
                1|on|true)
                    set_config_value "ROUTE_ALLOWED_IPS" "1"
                    uci set network.@wireguard_${iface}[0].route_allowed_ips='1' 2>/dev/null
                    uci_commit_if_changed network
                    emit_ok "$key" "1" "Route AllowedIPs enabled (default)${_ra_sfx}"
                    ;;
                0|off|false)
                    set_config_value "ROUTE_ALLOWED_IPS" "0"
                    uci set network.@wireguard_${iface}[0].route_allowed_ips='0' 2>/dev/null
                    uci_commit_if_changed network
                    emit_ok "$key" "0" "Route AllowedIPs disabled (manual routing table mode)${_ra_sfx}"
                    ;;
                *) emit_err "ROUTE_ALLOWED_IPS must be on (1) or off (0)."; return 1 ;;
            esac
            ;;
        DNS_HIJACK)
            case "$val" in
                1|on|true)
                    set_config_value "DNS_HIJACK" "1"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "1" "Force Router DNS (Port 53 Hijack) enabled — hardcoded LAN device DNS redirected to VPN."
                    ;;
                0|off|false)
                    set_config_value "DNS_HIJACK" "0"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "0" "Force Router DNS (Port 53 Hijack) disabled."
                    ;;
                *) emit_err "DNS_HIJACK must be on (1) or off (0)."; return 1 ;;
            esac
            ;;
        MTU_FIX)
            case "$val" in
                1|on|true)
                    set_config_value "MTU_FIX" "1"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "1" "TCP MSS Clamping (mtu_fix) enabled."
                    ;;
                0|off|false)
                    set_config_value "MTU_FIX" "0"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "0" "TCP MSS Clamping (mtu_fix) disabled."
                    ;;
                *) emit_err "MTU_FIX must be on (1) or off (0)."; return 1 ;;
            esac
            ;;
        TTL_SPOOF)
            if [ -z "$val" ] || [ "$val" = "0" ] || [ "$val" = "off" ] || [ "$val" = "auto" ]; then
                set_config_value "TTL_SPOOF" "0"
                [ -f "${HELPERS_DIR}/domain_bypass.sh" ] && sh "${HELPERS_DIR}/domain_bypass.sh" --save-cache >/dev/null 2>&1 || true
                apply_ttl_spoof_rule
                commit_firewall >/dev/null 2>&1
                if [ "$(detect_fw_engine)" != "fw4" ] && { [ ! -d /etc/nftables.d ] || command -v iptables >/dev/null 2>&1; }; then
                    apply_ttl_spoof_rule
                fi
                emit_ok "$key" "0" "TTL / Hop-Limit spoofing disabled."
                return 0
            fi
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 32 ] && [ "$val" -le 255 ] || { emit_err "TTL value must be 0 (off) or 32-255 (e.g. 64 or 65)."; return 1; }
            set_config_value "TTL_SPOOF" "$val"
            [ -f "${HELPERS_DIR}/domain_bypass.sh" ] && sh "${HELPERS_DIR}/domain_bypass.sh" --save-cache >/dev/null 2>&1 || true
            apply_ttl_spoof_rule
            commit_firewall >/dev/null 2>&1
            if [ "$(detect_fw_engine)" != "fw4" ] && { [ ! -d /etc/nftables.d ] || command -v iptables >/dev/null 2>&1; }; then
                apply_ttl_spoof_rule
            fi
            emit_ok "$key" "$val" "Outbound TTL / Hop-Limit spoofing set to ${val}."
            ;;
        HANDSHAKE_TIMEOUT)
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 60 ] && [ "$val" -le 600 ] || { emit_err "Handshake timeout must be 60-600 seconds."; return 1; }
            set_config_value "HANDSHAKE_TIMEOUT" "$val"
            emit_ok "$key" "$val" "Autopilot handshake timeout set to ${val}s."
            ;;
        STREAM_GUARD_KBPS)
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 0 ] && [ "$val" -le 100000 ] || { emit_err "Stream Guard threshold must be 0 (off) or 100-100000 KB/s."; return 1; }
            set_config_value "STREAM_GUARD_KBPS" "$val"
            emit_ok "$key" "$val" "Autopilot Stream Guard set to ${val} KB/s."
            ;;
        FLOW_OFFLOADING)
            local _fo_split_note=""
            if [ -s "${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}" ] || \
               [ -s "${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}" ] || \
               [ -s "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}" ] || \
               [ -s "${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}" ] || \
               [ -s "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ]; then
                _fo_split_note=" Note: Flow Offloading can bypass mangle fwmark 0x100 split-tunnel marking (FLOW_OFFLOADING=0 is recommended for strict domain/device split-tunneling)."
            fi
            case "$val" in
                0|off)
                    uci set firewall.@defaults[0].flow_offloading='0' 2>/dev/null
                    uci set firewall.@defaults[0].flow_offloading_hw='0' 2>/dev/null
                    commit_firewall
                    emit_ok "$key" "0" "Firewall flow offloading disabled (recommended for PBR split-tunneling)."
                    ;;
                1|sw|software)
                    uci set firewall.@defaults[0].flow_offloading='1' 2>/dev/null
                    uci set firewall.@defaults[0].flow_offloading_hw='0' 2>/dev/null
                    commit_firewall
                    emit_ok "$key" "1" "Software flow offloading enabled.${_fo_split_note}"
                    ;;
                2|hw|hardware)
                    uci set firewall.@defaults[0].flow_offloading='1' 2>/dev/null
                    uci set firewall.@defaults[0].flow_offloading_hw='1' 2>/dev/null
                    commit_firewall
                    emit_ok "$key" "2" "Hardware + Software flow offloading enabled.${_fo_split_note}"
                    ;;
                *) emit_err "FLOW_OFFLOADING must be 0 (off), 1 (software), or 2 (hardware)."; return 1 ;;
            esac
            ;;
        PACKET_STEERING)
            case "$val" in
                1|2|on|true)
                    set_config_value "PACKET_STEERING" "1"
                    apply_multicore_packet_steering 1
                    local cores=$(get_cpu_core_count)
                    local mask=$(get_cpu_bitmask_hex "$cores")
                    emit_ok "$key" "1" "Multi-core CPU Packet Steering (RPS/XPS + RFS) enabled across all ${cores} CPU cores (mask 0x${mask})."
                    ;;
                0|off|false)
                    set_config_value "PACKET_STEERING" "0"
                    apply_multicore_packet_steering 0
                    emit_ok "$key" "0" "CPU Packet Steering disabled."
                    ;;
                *) emit_err "PACKET_STEERING must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        WG_METRIC)
            local _wm_sfx="."
            is_tunnel_active "$iface" && _wm_sfx=" (takes effect on next tunnel reconnect)."
            if [ -z "$val" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                set_config_value "WG_METRIC" ""
                uci set network.${iface}.metric='5' 2>/dev/null
                uci_commit_if_changed network
                emit_ok "$key" "" "Interface route metric reset to WGOPilot default (5)${_wm_sfx}"
                return 0
            fi
            echo "$val" | grep -qE '^[0-9]+$' && [ "$val" -ge 0 ] && [ "$val" -le 65535 ] || { emit_err "Route metric must be 0-65535 (or blank/auto)."; return 1; }
            set_config_value "WG_METRIC" "$val"
            uci set network.${iface}.metric="$val" 2>/dev/null
            uci_commit_if_changed network
            emit_ok "$key" "$val" "VPN interface route metric set to ${val}${_wm_sfx}"
            ;;
        WG_NOHOSTROUTE)
            local _nhr_sfx="."
            is_tunnel_active "$iface" && _nhr_sfx=" (takes effect on next tunnel reconnect)."
            case "$val" in
                1|on|true)
                    set_config_value "WG_NOHOSTROUTE" "1"
                    uci set network.${iface}.nohostroute='1' 2>/dev/null
                    uci_commit_if_changed network
                    emit_ok "$key" "1" "Automatic endpoint host route suppressed (nohostroute=1)${_nhr_sfx}"
                    ;;
                0|off|false)
                    set_config_value "WG_NOHOSTROUTE" "0"
                    uci -q delete network.${iface}.nohostroute 2>/dev/null
                    uci_commit_if_changed network
                    emit_ok "$key" "0" "Automatic endpoint host route enabled (default)${_nhr_sfx}"
                    ;;
                *) emit_err "WG_NOHOSTROUTE must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        WG_PRESHARED_KEY)
            local _psk_peer_sec _psk_wg_bin
            _psk_peer_sec=$(get_uci_wg_peer_section "$iface" 2>/dev/null) || _psk_peer_sec="@wireguard_${iface}[0]"
            _psk_wg_bin=$(_wg_bin "$iface" 2>/dev/null) || _psk_wg_bin="wg"
            if [ -z "$val" ] || [ "$val" = "none" ] || [ "$val" = "clear" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                type vault_delete_secret >/dev/null 2>&1 && vault_delete_secret "wg_preshared_key" >/dev/null 2>&1 || true
                set_config_value "WG_PRESHARED_KEY" ""
                uci -q delete "network.${_psk_peer_sec}.preshared_key" 2>/dev/null
                uci_commit_if_changed network
                local pk
                pk=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
                [ -z "$pk" ] && pk=$(uci -q get "network.@wireguard_${iface}[0].public_key" 2>/dev/null)
                [ -n "$pk" ] && "$_psk_wg_bin" set "$iface" peer "$pk" preshared-key /dev/null 2>/dev/null
                emit_ok "$key" "cleared" "Outbound WireGuard PresharedKey cleared."
                return 0
            fi
            is_wireguard_key_valid "$val" || { unset -v val; emit_err "PresharedKey must be a valid 44-character Base64 WireGuard key (or 'clear')."; return 1; }
            if ! type vault_set_secret >/dev/null 2>&1 || ! vault_set_secret "wg_preshared_key" "$val" >/dev/null 2>&1; then
                unset -v val
                emit_err "Failed to seal PresharedKey in Hardware Vault."
                return 1
            fi
            set_config_value "WG_PRESHARED_KEY" ""
            uci_set_secret_opt "network.${_psk_peer_sec}.preshared_key" "$val"
            uci_commit_if_changed network
            local pk
            pk=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
            [ -z "$pk" ] && pk=$(uci -q get "network.@wireguard_${iface}[0].public_key" 2>/dev/null)
            if [ -n "$pk" ]; then
                local tmp_psk="" _psk_u
                _psk_u=$(umask)
                umask 077
                if command -v mktemp >/dev/null 2>&1; then
                    tmp_psk=$(mktemp /tmp/wg_adv_psk.XXXXXX 2>/dev/null)
                else
                    tmp_psk="/tmp/wg_adv_psk_$$.$(date +%s 2>/dev/null).tmp"
                    : > "$tmp_psk" 2>/dev/null
                fi
                if [ -n "$tmp_psk" ]; then
                    chmod 600 "$tmp_psk" 2>/dev/null
                    printf '%s\n' "$val" > "$tmp_psk"
                    "$_psk_wg_bin" set "$iface" peer "$pk" preshared-key "$tmp_psk" 2>/dev/null
                    shred_file "$tmp_psk"
                fi
                umask "$_psk_u"
            fi
            unset -v val
            emit_ok "$key" "validated" "Outbound Post-Quantum PresharedKey (PSK) validated and sealed in Hardware Vault."
            ;;
        AUTO_CONNECT)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes)
                    set_config_value "AUTO_CONNECT" "1"
                    emit_ok "$key" "1" "Auto-Connect VPN on Router Boot-Up enabled (AUTO_CONNECT=1)."
                    ;;
                0|off|false|no)
                    set_config_value "AUTO_CONNECT" "0"
                    emit_ok "$key" "0" "Auto-Connect VPN on Router Boot-Up disabled (manual connect after reboot)."
                    ;;
                *) emit_err "AUTO_CONNECT must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        CLOCK_SYNC_MODE)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                auto_https|auto|https|1|on)
                    set_config_value "CLOCK_SYNC_MODE" "auto_https"
                    CLOCK_SYNC_MODE="auto_https"
                    ensure_clock_synced_for_handshake >/dev/null 2>&1 || true
                    emit_ok "$key" "auto_https" "Boot & Runtime Clock Drift Sync set to Auto HTTPS/NTP (recommended for routers without RTC battery)."
                    ;;
                ntp_only|ntp)
                    set_config_value "CLOCK_SYNC_MODE" "ntp_only"
                    CLOCK_SYNC_MODE="ntp_only"
                    emit_ok "$key" "ntp_only" "Clock Drift Sync set to Standard OpenWrt NTP Only (sysntpd)."
                    ;;
                off|0|manual)
                    set_config_value "CLOCK_SYNC_MODE" "off"
                    CLOCK_SYNC_MODE="off"
                    emit_ok "$key" "off" "Automatic Clock Drift Sync disabled (Manual Only)."
                    ;;
                *) emit_err "CLOCK_SYNC_MODE must be auto_https, ntp_only, or off."; return 1 ;;
            esac
            ;;
        PROVIDER_CONFIGURED)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) set_config_value "PROVIDER_CONFIGURED" "1"; emit_ok "$key" "1" "Provider marked configured." ;;
                0|off|false|no|"") set_config_value "PROVIDER_CONFIGURED" "0"; emit_ok "$key" "0" "Provider marked unconfigured." ;;
                *) emit_err "PROVIDER_CONFIGURED must be 1 or 0."; return 1 ;;
            esac
            ;;
        REMOTE_CATALOG_SYNC)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                on|auto|1|true)
                    set_config_value "REMOTE_CATALOG_SYNC" "auto"
                    emit_ok "$key" "auto" "Remote github.io Catalog Sync set to Auto (refreshes during update checks)."
                    ;;
                manual)
                    set_config_value "REMOTE_CATALOG_SYNC" "manual"
                    emit_ok "$key" "manual" "Remote github.io Catalog Sync set to Manual Only (1-click refresh)."
                    ;;
                off|0|false)
                    set_config_value "REMOTE_CATALOG_SYNC" "off"
                    emit_ok "$key" "off" "Remote github.io Catalog Sync disabled (100% Built-in Offline Catalog Only)."
                    ;;
                *)
                    emit_err "REMOTE_CATALOG_SYNC must be auto, manual, or off."
                    return 1
                    ;;
            esac
            ;;
        BLOCK_DOT_DOH)
            case "$val" in
                1|on|true)
                    set_config_value "BLOCK_DOT_DOH" "1"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "1" "Encrypted DNS & Browser Bypass Shield enabled (Port 853 DoT blocked + DoH / iCloud Relay canary domains active)."
                    ;;
                0|off|false)
                    set_config_value "BLOCK_DOT_DOH" "0"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "0" "Encrypted DNS & Browser Bypass Shield disabled."
                    ;;
                *) emit_err "BLOCK_DOT_DOH must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        BLOCK_QUIC)
            case "$val" in
                1|on|true)
                    set_config_value "BLOCK_QUIC" "1"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "1" "Outbound QUIC (UDP 443) blocked — browsers & streams forced to TCP/TLS 443."
                    ;;
                0|off|false)
                    set_config_value "BLOCK_QUIC" "0"
                    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
                    emit_ok "$key" "0" "Outbound QUIC (UDP 443) permitted."
                    ;;
                *) emit_err "BLOCK_QUIC must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        ENDPOINT_WATCHDOG)
            case "$val" in
                1|on|true)
                    set_config_value "ENDPOINT_WATCHDOG" "1"
                    emit_ok "$key" "1" "Dynamic Endpoint DNS Watchdog enabled."
                    ;;
                0|off|false)
                    set_config_value "ENDPOINT_WATCHDOG" "0"
                    emit_ok "$key" "0" "Dynamic Endpoint DNS Watchdog disabled."
                    ;;
                *) emit_err "ENDPOINT_WATCHDOG must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        ROTATE_SCHEDULE)
            case "$val" in
                off|daily|weekly)
                    set_config_value "ROTATE_SCHEDULE" "$val"
                    emit_ok "$key" "$val" "Scheduled Privacy IP Rotation set to ${val}."
                    ;;
                *) emit_err "ROTATE_SCHEDULE must be off, daily, or weekly."; return 1 ;;
            esac
            ;;
        KEY_ROTATE_SCHEDULE)
            case "$val" in
                off|weekly|monthly)
                    set_config_value "KEY_ROTATE_SCHEDULE" "$val"
                    [ "$val" != "off" ] && [ -z "$(get_config_value "KEY_CREATED_AT" "")" ] && set_config_value "KEY_CREATED_AT" "$(date +%s 2>/dev/null || echo 0)"
                    emit_ok "$key" "$val" "Automated WireGuard Key Rotation set to ${val}."
                    ;;
                *) emit_err "KEY_ROTATE_SCHEDULE must be off, weekly, or monthly."; return 1 ;;
            esac
            ;;
        SYSLOG_MIRROR)
            case "$val" in
                1|on|true)
                    set_config_value "SYSLOG_MIRROR" "1"
                    emit_ok "$key" "1" "Native OpenWrt Syslog (logread) Mirroring enabled."
                    ;;
                0|off|false)
                    set_config_value "SYSLOG_MIRROR" "0"
                    emit_ok "$key" "0" "Native OpenWrt Syslog Mirroring disabled."
                    ;;
                *) emit_err "SYSLOG_MIRROR must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        HOOK_POST_UP|HOOK_POST_DOWN|HOOK_PORT_CHANGE)
            if [ -z "$val" ] || [ "$val" = "none" ] || [ "$val" = "clear" ] || [ "$val" = "-" ]; then
                set_config_value "$key" ""
                emit_ok "$key" "" "${key} hook cleared."
            elif is_valid_hook_path "$val"; then
                set_config_value "$key" "$val"
                emit_ok "$key" "$val" "${key} hook saved (${val})."
            else
                emit_err "${key} must be a valid script path inside /etc/wgopilot/ or /usr/share/wgopilot/ with no shell metacharacters."
                return 1
            fi
            ;;
        RESET_ADVANCED)
            set_config_value "WG_ENDPOINT_PORT" ""
            set_config_value "WG_LISTEN_PORT" ""
            set_config_value "WG_FWMARK" ""
            set_config_value "WG_METRIC" ""
            set_config_value "WG_NOHOSTROUTE" "0"
            type vault_delete_secret >/dev/null 2>&1 && vault_delete_secret "wg_preshared_key" >/dev/null 2>&1 || true
            set_config_value "WG_PRESHARED_KEY" ""
            set_config_value "ALLOWED_IPS_OVERRIDE" ""
            set_config_value "ROUTE_ALLOWED_IPS" "1"
            set_config_value "DNS_HIJACK" "0"
            set_config_value "BLOCK_DOT_DOH" "0"
            set_config_value "BLOCK_QUIC" "0"
            set_config_value "MTU_FIX" "1"
            set_config_value "TTL_SPOOF" "0"
            set_config_value "ENDPOINT_WATCHDOG" "1"
            set_config_value "HANDSHAKE_TIMEOUT" "${DEFAULT_HANDSHAKE_TIMEOUT:-180}"
            set_config_value "STREAM_GUARD_KBPS" "${DEFAULT_STREAM_GUARD_KBPS:-1500}"
            set_config_value "ROTATE_SCHEDULE" "off"
            set_config_value "KEY_ROTATE_SCHEDULE" "off"
            set_config_value "SYSLOG_MIRROR" "1"
            set_config_value "HOOK_POST_UP" ""
            set_config_value "HOOK_POST_DOWN" ""
            set_config_value "HOOK_PORT_CHANGE" ""
            uci -q delete network.${iface}.listen_port 2>/dev/null
            uci -q delete network.${iface}.fwmark 2>/dev/null
            uci set network.${iface}.metric='5' 2>/dev/null
            uci -q delete network.${iface}.nohostroute 2>/dev/null
            uci -q delete network.@wireguard_${iface}[0].preshared_key 2>/dev/null
            uci set network.@wireguard_${iface}[0].allowed_ips='0.0.0.0/1 128.0.0.0/1' 2>/dev/null
            uci set network.@wireguard_${iface}[0].route_allowed_ips='1' 2>/dev/null
            uci_commit_if_changed network
            wg set "$iface" fwmark off 2>/dev/null
            apply_ttl_spoof_rule
            ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
            emit_ok "$key" "reset" "All Advanced Avionics & Tuning settings restored to safe defaults."
            ;;
        LOG_RETENTION)
            case "$val" in
                24h|7d|30d|365d|reboot)
                    set_config_value "LOG_RETENTION" "$val"
                    prune_wgopilot_logs "$val"
                    emit_ok "$key" "$val" "Log retention set to ${val}."
                    ;;
                *)
                    emit_err "LOG_RETENTION must be 24h, 7d, 30d, 365d, or reboot."
                    return 1
                    ;;
            esac
            ;;
        REPORT_CLEANUP_DAYS)
            local norm_rc=$(echo "$val" | tr 'A-Z' 'a-z' | tr -d ' ')
            case "$norm_rc" in
                24h|1d)      norm_rc="1d" ;;
                3d)          norm_rc="3d" ;;
                7d|week)     norm_rc="7d" ;;
                14d|2w)      norm_rc="14d" ;;
                30d|1m)      norm_rc="30d" ;;
                60d|2m)      norm_rc="60d" ;;
                90d|3m)      norm_rc="90d" ;;
                manual|off|reboot) norm_rc="manual" ;;
                *)
                    emit_err "REPORT_CLEANUP_DAYS must be 1d, 3d, 7d, 14d, 30d, 60d, 90d, or manual."
                    return 1
                    ;;
            esac
            set_config_value "REPORT_CLEANUP_DAYS" "$norm_rc"
            cleanup_wgopilot_reports_and_temp "--auto" "$norm_rc" >/dev/null 2>&1
            emit_ok "$key" "$norm_rc" "Auto-cleanup schedule set to ${norm_rc}."
            ;;
        SITE_LABEL)
            if [ -z "$val" ] || [ "$val" = "none" ] || [ "$val" = "clear" ] || [ "$val" = "-" ]; then
                set_config_value "SITE_LABEL" ""
                emit_ok "$key" "" "Router site label cleared (using system hostname)."
            else
                local clean_lbl=$(printf '%s' "$val" | tr -cd 'a-zA-Z0-9 _.()/&-' | cut -c1-32)
                set_config_value "SITE_LABEL" "$clean_lbl"
                emit_ok "$key" "$clean_lbl" "Router site label set to '${clean_lbl}'."
            fi
            ;;
        AUTO_UPDATE)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|auto|yes|enabled)
                    sh "${HELPERS_DIR}/update_manager.sh" --set-mode auto >/dev/null 2>&1
                    emit_ok "$key" "1" "Automatic software updates enabled (daily at 04:15 AM)."
                    ;;
                0|off|false|manual|no|disabled)
                    sh "${HELPERS_DIR}/update_manager.sh" --set-mode manual >/dev/null 2>&1
                    emit_ok "$key" "0" "Manual software update mode enabled (notify & 1-click install)."
                    ;;
                *)
                    emit_err "AUTO_UPDATE must be 1 (auto/on) or 0 (manual/off)."
                    return 1
                    ;;
            esac
            ;;
        ADVISORIES_ENABLED)
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes|enabled)
                    set_config_value "ADVISORIES_ENABLED" "1"
                    emit_ok "$key" "1" "Static read-only advisories enabled (zero telemetry)."
                    ;;
                0|off|false|no|disabled)
                    set_config_value "ADVISORIES_ENABLED" "0"
                    rm -f "${ADVISORIES_CACHE:-/tmp/wgopilot_advisories.json}" 2>/dev/null || true
                    emit_ok "$key" "0" "Static advisories disabled and cached advisory file cleared."
                    ;;
                *)
                    emit_err "ADVISORIES_ENABLED must be 1 (on) or 0 (off)."
                    return 1
                    ;;
            esac
            ;;
        DDNS_ENABLED)
            case "$val" in
                1|on|true) val="1" ;;
                0|off|false) val="0" ;;
                *) emit_err "DDNS_ENABLED must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "DDNS_ENABLED" "$val"
            emit_ok "$key" "$val" "Dynamic DNS state set to $val."
            ;;
        DDNS_PROVIDER)
            case "$val" in
                duckdns|noip|dynu|cloudflare|freedns|custom_url|openwrt_ddns) ;;
                *) emit_err "DDNS_PROVIDER must be duckdns, noip, dynu, cloudflare, freedns, custom_url, or openwrt_ddns."; return 1 ;;
            esac
            set_config_value "DDNS_PROVIDER" "$val"
            emit_ok "$key" "$val" "Dynamic DNS provider set to $val."
            ;;
        DDNS_DOMAIN)
            if [ -z "$val" ]; then
                set_config_value "DDNS_DOMAIN" ""
                emit_ok "$key" "" "DDNS domain cleared."
                return 0
            fi
            if [ "$val" != "$(printf '%s' "$val" | tr -d '"\\\r\n')" ]; then
                emit_err "DDNS_DOMAIN cannot contain quotes, backslashes, or newlines."
                return 1
            fi
            case "$val" in
                https://*|http://*)
                    ;;
                *)
                    is_valid_hostname "$val" || { emit_err "DDNS_DOMAIN must be a valid domain name or custom update URL."; return 1; }
                    ;;
            esac
            set_config_value "DDNS_DOMAIN" "$val"
            emit_ok "$key" "$val" "DDNS domain set to $val."
            ;;
        DDNS_TOKEN)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                set_config_value "DDNS_TOKEN" ""
                vault_delete_secret "ddns_token" 2>/dev/null
                emit_ok "$key" "" "DDNS token cleared."
                return 0
            fi
            if [ "$val" != "$(printf '%s' "$val" | tr -d '"\\\r\n')" ]; then
                unset -v val
                emit_err "DDNS_TOKEN cannot contain quotes, backslashes, or newlines."
                return 1
            fi
            vault_set_secret "ddns_token" "$val" 2>/dev/null || vault_store_secret "ddns_token" "$val" 2>/dev/null
            set_config_value "DDNS_TOKEN" ""
            unset -v val
            emit_ok "$key" "••••••••" "DDNS token updated and sealed in Hardware Vault."
            ;;
        NOTIFY_DISCORD_WEBHOOK)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                vault_delete_secret "notify_discord_webhook" 2>/dev/null
                set_config_value "NOTIFY_DISCORD_WEBHOOK" ""
                emit_ok "$key" "" "Discord Webhook cleared."
                return 0
            fi
            vault_set_secret "notify_discord_webhook" "$val" 2>/dev/null || vault_store_secret "notify_discord_webhook" "$val" 2>/dev/null
            set_config_value "NOTIFY_DISCORD_WEBHOOK" ""
            unset -v val
            emit_ok "$key" "••••••••" "Discord Webhook sealed in Hardware Vault."
            ;;
        PEER_NOTIFY_DISCORD_WEBHOOK)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                vault_delete_secret "peer_notify_discord_webhook" 2>/dev/null
                set_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" ""
                emit_ok "$key" "" "Peer Discord Webhook cleared."
                return 0
            fi
            vault_set_secret "peer_notify_discord_webhook" "$val" 2>/dev/null || vault_store_secret "peer_notify_discord_webhook" "$val" 2>/dev/null
            set_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" ""
            unset -v val
            emit_ok "$key" "••••••••" "Peer Discord Webhook sealed in Hardware Vault."
            ;;
        NOTIFY_TELEGRAM_BOT_TOKEN)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                vault_delete_secret "notify_telegram_bot_token" 2>/dev/null
                set_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" ""
                emit_ok "$key" "" "Telegram Bot Token cleared."
                return 0
            fi
            vault_set_secret "notify_telegram_bot_token" "$val" 2>/dev/null || vault_store_secret "notify_telegram_bot_token" "$val" 2>/dev/null
            set_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" ""
            unset -v val
            emit_ok "$key" "••••••••" "Telegram Bot Token sealed in Hardware Vault."
            ;;
        PEER_NOTIFY_TELEGRAM_BOT_TOKEN)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                vault_delete_secret "peer_notify_telegram_bot_token" 2>/dev/null
                set_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ""
                emit_ok "$key" "" "Peer Telegram Bot Token cleared."
                return 0
            fi
            vault_set_secret "peer_notify_telegram_bot_token" "$val" 2>/dev/null || vault_store_secret "peer_notify_telegram_bot_token" "$val" 2>/dev/null
            set_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ""
            unset -v val
            emit_ok "$key" "••••••••" "Peer Telegram Bot Token sealed in Hardware Vault."
            ;;
        ZEROTIER_NETWORK_ID)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                set_config_value "ZEROTIER_NETWORK_ID" ""
                emit_ok "$key" "" "Network ID for ZeroTier® cleared."
                return 0
            fi
            is_valid_zerotier_nwid "$val" || { emit_err "Network ID for ZeroTier® must be a 16-character hexadecimal string (e.g. 17d70945c2cca485)."; return 1; }
            set_config_value "ZEROTIER_NETWORK_ID" "$val"
            emit_ok "$key" "$val" "Network ID for ZeroTier® set to $val."
            ;;
        TAILSCALE_AUTH_KEY)
            if [ -z "$val" ] || [ "$val" = "-" ]; then
                vault_delete_secret "tailscale_auth_key" 2>/dev/null
                emit_ok "$key" "" "Tailscale Auth Key cleared from Vault."
                return 0
            fi
            is_valid_tailscale_key "$val" || { unset -v val; emit_err "Tailscale Auth Key must start with tskey-auth- (e.g. tskey-auth-...)."; return 1; }
            vault_set_secret "tailscale_auth_key" "$val"
            unset -v val
            emit_ok "$key" "••••••••" "Tailscale Auth Key validated and saved in Hardware Vault."
            ;;
        DISCREET_MODE)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no) val="0" ;;
                *) emit_err "DISCREET_MODE must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "DISCREET_MODE" "$val"
            if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                if [ "$val" = "1" ]; then
                    sh "${HELPERS_DIR}/censorship_shield.sh" --apply-discreet 1 >/dev/null 2>&1 || true
                else
                    sh "${HELPERS_DIR}/censorship_shield.sh" --recover-cover >/dev/null 2>&1 || true
                fi
            elif [ -f "/www/wgopilot/index.html" ] && [ "$val" = "1" ]; then
                sed -i 's|<title>[^<]*</title>|<title>System Administration Gateway</title>|' /www/wgopilot/index.html 2>/dev/null || true
                chmod 644 /www/wgopilot/index.html 2>/dev/null || true
                if [ -f "/www/wgopilot/index.html.gz" ]; then
                    command -v gzip >/dev/null 2>&1 && gzip -k -f /www/wgopilot/index.html 2>/dev/null || true
                    chmod 644 /www/wgopilot/index.html.gz 2>/dev/null || true
                fi
            fi
            if [ "$val" = "1" ]; then
                emit_ok "$key" "1" "Discreet Mode enabled (neutral Gateway Control presentation)."
            else
                emit_ok "$key" "0" "Discreet Mode disabled (standard WGOPilot presentation)."
            fi
            ;;
        COVER_AUDIT_LOG)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no) val="0" ;;
                *) emit_err "COVER_AUDIT_LOG must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                sh "${HELPERS_DIR}/censorship_shield.sh" --cover-audit-toggle "$val" >/dev/null 2>&1 || true
            else
                set_config_value "COVER_AUDIT_LOG" "$val"
            fi
            emit_ok "$key" "$val" "Cover Mode Activity Log set to ${val}."
            ;;
        STEALTH_MODE)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes)
                    sh "${HELPERS_DIR}/censorship_shield.sh" --stealth-preset on >/dev/null 2>&1
                    emit_ok "$key" "1" "Stealth & Resilient Transport Preset enabled."
                    ;;
                0|off|false|no)
                    sh "${HELPERS_DIR}/censorship_shield.sh" --stealth-preset off >/dev/null 2>&1
                    emit_ok "$key" "0" "Stealth Preset disabled (standard MTU 1350)."
                    ;;
                *) emit_err "STEALTH_MODE must be on or off."; return 1 ;;
            esac
            ;;
        STEALTH_ACK)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes)
                    set_config_value "STEALTH_ACK" "1"
                    emit_ok "$key" "1" "Safety Briefing acknowledged — Travel & Privacy controls unlocked."
                    ;;
                0|off|false|no)
                    set_config_value "STEALTH_ACK" "0"
                    emit_ok "$key" "0" "Travel & Privacy controls locked."
                    ;;
                *) emit_err "STEALTH_ACK must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            ;;
        FIRST_FLIGHT_READY)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no) val="0" ;;
                *) emit_err "FIRST_FLIGHT_READY must be 1 or 0."; return 1 ;;
            esac
            set_config_value "FIRST_FLIGHT_READY" "$val"
            emit_ok "$key" "$val" "First-flight readiness updated."
            ;;
        IDLE_LOCK_MINUTES)
            is_uint "$val" && { [ "$val" -eq 0 ] || { [ "$val" -ge 1 ] && [ "$val" -le 120 ]; }; } || { emit_err "IDLE_LOCK_MINUTES must be 0 (off) or 1-120 minutes."; return 1; }
            set_config_value "IDLE_LOCK_MINUTES" "$val"
            if [ "$val" -eq 0 ]; then
                emit_ok "$key" "0" "Automatic session idle auto-lock disabled."
            else
                emit_ok "$key" "$val" "Automatic session idle auto-lock set to ${val} minute(s)."
            fi
            ;;
        COLD_BOOT_GUARD)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                off|discreet_standby|smart_standby|deadman_10m)
                    sh "${HELPERS_DIR}/censorship_shield.sh" --cold-boot-guard "$val" >/dev/null 2>&1
                    emit_ok "$key" "$val" "Cold-Boot & Seizure Guard set to ${val}."
                    ;;
                *)
                    emit_err "COLD_BOOT_GUARD must be off, discreet_standby, smart_standby, or deadman_10m."
                    return 1
                    ;;
            esac
            ;;
        DOH_BOOTSTRAP)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no) val="0" ;;
                *) emit_err "DOH_BOOTSTRAP must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "DOH_BOOTSTRAP" "$val"
            emit_ok "$key" "$val" "DoH Bootstrap mode set to $val."
            ;;
        EXTERNAL_TRANSPORT_IFACE)
            if [ -z "$val" ] || [ "$val" = "none" ] || [ "$val" = "auto" ] || [ "$val" = "-" ]; then
                set_config_value "EXTERNAL_TRANSPORT_IFACE" ""
                emit_ok "$key" "" "External pluggable transport interface cleared."
                return 0
            fi
            echo "$val" | grep -qE '^[A-Za-z0-9_.-]{1,15}$' || { emit_err "Invalid transport interface name (1-15 alphanumeric chars, e.g. xray0, tun2socks0, singtun0)."; return 1; }
            set_config_value "EXTERNAL_TRANSPORT_IFACE" "$val"
            emit_ok "$key" "$val" "External transport TUN interface set to $val."
            ;;
        MAX_RAM_PCT)
            is_uint "$val" && [ "$val" -ge 50 ] && [ "$val" -le 90 ] || { emit_err "MAX_RAM_PCT must be an integer between 50 and 90 (recommended: 80)."; return 1; }
            set_config_value "MAX_RAM_PCT" "$val"
            emit_ok "$key" "$val" "Max Router RAM Usage Ceiling set to ${val}%."
            ;;
        MAX_LOSS_PCT)
            local mlp=""
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z' | tr -d ' ')" in
                0|off|false|none|disable*) mlp=0 ;;
                *)
                    is_uint "$val" || { emit_err "MAX_LOSS_PCT must be 0 (disabled) or between 10 and 90 percent."; return 1; }
                    mlp="$val"
                    ;;
            esac
            if [ "$mlp" -ne 0 ] && { [ "$mlp" -lt 10 ] || [ "$mlp" -gt 90 ]; }; then
                emit_err "MAX_LOSS_PCT must be 0 (disabled) or between 10 and 90 percent."
                return 1
            fi
            set_config_value "MAX_LOSS_PCT" "$mlp"
            emit_ok "$key" "$mlp" "Smart Packet-Loss Autopilot Failover threshold set to ${mlp}%."
            ;;
        MAX_RTT_MS)
            local mrtt=""
            case "$(printf '%s' "$val" | tr 'A-Z' 'a-z' | tr -d ' ')" in
                0|off|false|none|disable*) mrtt=0 ;;
                *)
                    is_uint "$val" || { emit_err "MAX_RTT_MS must be 0 (disabled) or between 100 and 2000 ms."; return 1; }
                    mrtt="$val"
                    ;;
            esac
            if [ "$mrtt" -ne 0 ] && { [ "$mrtt" -lt 100 ] || [ "$mrtt" -gt 2000 ]; }; then
                emit_err "MAX_RTT_MS must be 0 (disabled) or between 100 and 2000 ms."
                return 1
            fi
            set_config_value "MAX_RTT_MS" "$mrtt"
            emit_ok "$key" "$mrtt" "Smart Throttling Autopilot Failover RTT threshold set to ${mrtt}ms."
            ;;
        WAN_INTERFACE|WAN_UPLINK)
            if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                sh "${HELPERS_DIR}/censorship_shield.sh" --wan-uplink set "$val"
                return $?
            fi
            emit_err "censorship_shield.sh helper not found."
            return 1
            ;;
        AWG_PRESET)
            if [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                sh "${HELPERS_DIR}/censorship_shield.sh" --awg-preset "$val"
                return $?
            fi
            emit_err "censorship_shield.sh helper not found."
            return 1
            ;;
        DATA_CAP_GB)
            local dcg
            dcg=$(printf '%s' "$val" | tr -dc '0-9')
            dcg=${dcg:-0}
            if [ "$dcg" -gt 50000 ]; then
                emit_err "DATA_CAP_GB must be 0 (unlimited) or between 1 and 50000 GB."
                return 1
            fi
            set_config_value "DATA_CAP_GB" "$dcg"
            emit_ok "$key" "$dcg" "Monthly data-cap limit set to ${dcg} GB."
            ;;
        BILLING_RESET_DAY)
            local brd
            brd=$(printf '%s' "$val" | tr -dc '0-9')
            brd=${brd:-1}
            if [ "$brd" -lt 1 ] || [ "$brd" -gt 31 ]; then
                emit_err "BILLING_RESET_DAY must be between 1 and 31."
                return 1
            fi
            set_config_value "BILLING_RESET_DAY" "$brd"
            emit_ok "$key" "$brd" "Monthly billing cycle reset day set to day ${brd}."
            ;;
        METERED_WAN_SAVER)
            case "$(echo "$val" | tr 'A-Z' 'a-z')" in
                1|on|true|yes) val="1" ;;
                0|off|false|no) val="0" ;;
                *) emit_err "METERED_WAN_SAVER must be 1 (on) or 0 (off)."; return 1 ;;
            esac
            set_config_value "METERED_WAN_SAVER" "$val"
            emit_ok "$key" "$val" "Metered WAN / Hotspot Low-Data Saver set to ${val}."
            ;;
        DATA_CAP_WARN_PCT)
            local dwp
            dwp=$(printf '%s' "$val" | tr -dc '0-9')
            dwp=${dwp:-80}
            if [ "$dwp" -lt 10 ] || [ "$dwp" -gt 100 ]; then
                emit_err "DATA_CAP_WARN_PCT must be between 10 and 100 percent."
                return 1
            fi
            set_config_value "DATA_CAP_WARN_PCT" "$dwp"
            emit_ok "$key" "$dwp" "Data-cap warning threshold set to ${dwp}%."
            ;;
        *)
            emit_err "Unknown or read-only setting '$1'. Run --keys for the list."
            return 1
            ;;
    esac
}

_settings_clear_bedtime_auto() {
    local blk_conf="${PATH_DEVICES_BLOCKED_CONF:-/etc/wgopilot_devices_blocked.conf}"
    local d_conf="${PATH_DEVICES_CONF:-/etc/wgopilot_devices.conf}"
    local s_conf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
    local _bt_saved="${PATH_BEDTIME_SAVED_BYPASS:-/etc/wgopilot/bedtime_saved_bypass}"
    local _bt_legacy="/tmp/wgopilot_bedtime_saved_bypass"
    local _need_apply=0 _restored=0

    if acquire_file_lock "devices" 5; then
        local _sb_u _blk_tmp _blk_grc _dc_tmp
        _sb_u=$(umask)
        umask 077
        if [ -f "$blk_conf" ] && grep -q '# BEDTIME_AUTO' "$blk_conf" 2>/dev/null; then
            _blk_tmp="${blk_conf}.tmp.$$"
            _blk_grc=0
            grep -v '# BEDTIME_AUTO' "$blk_conf" > "$_blk_tmp" 2>/dev/null || _blk_grc=$?
            if [ "$_blk_grc" -le 1 ]; then
                chmod 600 "$_blk_tmp" 2>/dev/null || true
                mv -f "$_blk_tmp" "$blk_conf" 2>/dev/null || rm -f "$_blk_tmp" 2>/dev/null
            else
                rm -f "$_blk_tmp" 2>/dev/null
            fi
            _need_apply=1
        fi

        local _sf _sb_ip
        for _sf in "$_bt_saved" "$_bt_legacy"; do
            [ -s "$_sf" ] || continue
            while IFS= read -r _sb_ip || [ -n "$_sb_ip" ]; do
                _sb_ip=$(printf '%s' "$_sb_ip" | tr -d ' \t\r\n')
                [ -z "$_sb_ip" ] && continue
                if [ -f "$blk_conf" ] && grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$blk_conf" 2>/dev/null; then
                    continue
                fi
                if [ -f "$s_conf" ] && grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$s_conf" 2>/dev/null; then
                    continue
                fi
                if [ ! -f "$d_conf" ] || ! grep -qE "^[[:space:]]*${_sb_ip}([[:space:]#]|$)" "$d_conf" 2>/dev/null; then
                    mkdir -p "$(dirname "$d_conf")" 2>/dev/null || true
                    _dc_tmp="${d_conf}.tmp.$$"
                    { [ -f "$d_conf" ] && cat "$d_conf" 2>/dev/null || true; printf '%s\n' "$_sb_ip"; } > "$_dc_tmp" 2>/dev/null && \
                        chmod 600 "$_dc_tmp" 2>/dev/null && mv -f "$_dc_tmp" "$d_conf" 2>/dev/null || rm -f "$_dc_tmp" 2>/dev/null
                fi
                _restored=1
            done < "$_sf"
        done
        umask "$_sb_u"
        release_file_lock "devices"
    fi
    rm -f "$_bt_saved" "$_bt_legacy" /tmp/wgopilot_bedtime.state 2>/dev/null

    if [ "$_restored" -eq 1 ] && [ -f "${HELPERS_DIR}/split_tunnel.sh" ]; then
        sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1 || true
    fi
    if { [ "$_need_apply" -eq 1 ] || [ "$_restored" -eq 1 ]; } && [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
        sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || true
    fi
}

_ddns_curl_v4_flag() {
    if [ "$(get_ipv6_mode 2>/dev/null)" = "block" ] || ! ip -6 route show default 2>/dev/null | grep -vq 'unreachable'; then
        printf '%s' "-4"
    fi
}

_ddns_http_get() {
    local _du="$1"
    local _wdev="$2"
    local _tout="${3:-10}"
    _du=$(printf '%s' "$_du" | tr -d '"\\\r\n')
    [ -z "$_du" ] && return 1
    if command -v curl >/dev/null 2>&1; then
        local _res _rc _v4
        _v4=$(_ddns_curl_v4_flag)
        _res=$(printf 'url = "%s"\n' "$_du" | curl $_v4 -sSL -m "$_tout" ${_wdev:+--interface "$_wdev"} -K - 2>/dev/null)
        _rc=$?
        if [ "$_rc" -ne 0 ] && [ -z "$_v4" ]; then
            _res=$(printf 'url = "%s"\n' "$_du" | curl -4 -sSL -m "$_tout" ${_wdev:+--interface "$_wdev"} -K - 2>/dev/null)
            _rc=$?
        fi
        unset -v _du
        printf '%s' "$_res"
        return $_rc
    elif command -v uclient-fetch >/dev/null 2>&1; then
        # Never expose query/credential URLs on CLI argv when curl is absent
        case "$_du" in
            *\?*|*\&*|*://*:*@*)
                unset -v _du
                logger -t wgopilot "Authenticated DDNS updates require curl (avoids exposing tokens on CLI argv)" 2>/dev/null
                return 127
                ;;
        esac
        local _uf_tls="" _rc
        [ ! -f /etc/ssl/certs/ca-certificates.crt ] && _uf_tls="--no-check-certificate"
        uclient-fetch -q $_uf_tls -T "$_tout" -O - "$_du" 2>/dev/null
        _rc=$?
        unset -v _du
        return $_rc
    fi
    unset -v _du
    return 127
}

update_ddns() {
    load_config
    local d_en=$(get_config_value "DDNS_ENABLED" "0")
    local d_prov=$(get_config_value "DDNS_PROVIDER" "duckdns")
    local d_dom=$(get_config_value "DDNS_DOMAIN" "")
    local d_tok=$(vault_get_secret "ddns_token" 2>/dev/null)
    [ -z "$d_tok" ] && d_tok=$(get_config_value "DDNS_TOKEN" "")
    d_dom=$(printf '%s' "$d_dom" | tr -d '"\\\r\n')
    d_tok=$(printf '%s' "$d_tok" | tr -d '"\\\r\n')

    if [ "$d_en" != "1" ]; then
        printf '{"status":"error","message":"Dynamic DNS is disabled (DDNS_ENABLED=0)."}\n'
        return 1
    fi
    if [ "$d_prov" != "openwrt_ddns" ] && { [ -z "$d_dom" ] || [ -z "$d_tok" ]; }; then
        if [ "$d_prov" != "custom_url" ] || [ -z "$d_dom" ]; then
            printf '{"status":"error","message":"Dynamic DNS requires both DDNS_DOMAIN and DDNS_TOKEN."}\n'
            return 1
        fi
    fi

    local wan_dev=$(detect_wan_dev 2>/dev/null)
    local ext_ip4="" wan_ip4=""
    local ext_ip6=""
    if [ -x "$HELPERS_DIR/server_manager.sh" ]; then
        local sm_json=$("$HELPERS_DIR/server_manager.sh" --json 2>/dev/null)
        ext_ip4=$(printf '%s\n' "$sm_json" | sed -n 's/.*"external_ip":"\([^"]*\)".*/\1/p' | head -n 1)
        wan_ip4=$(printf '%s\n' "$sm_json" | sed -n 's/.*"wan_ip":"\([^"]*\)".*/\1/p' | head -n 1)
        ext_ip6=$(printf '%s\n' "$sm_json" | sed -n 's/.*"wan_ipv6":"\([^"]*\)".*/\1/p' | head -n 1)
    fi
    is_valid_ipv4 "$ext_ip4" && [ "$ext_ip4" != "0.0.0.0" ] || ext_ip4=""
    is_valid_ipv4 "$wan_ip4" && [ "$wan_ip4" != "0.0.0.0" ] || wan_ip4=""
    is_valid_ipv6 "$ext_ip6" || ext_ip6=""
    if [ -z "$ext_ip4" ]; then
        if command -v curl >/dev/null 2>&1; then
            ext_ip4=$(curl -4 -s -m 4 ${wan_dev:+--interface "$wan_dev"} https://api.ipify.org 2>/dev/null | tr -d '\r\n ')
        elif command -v uclient-fetch >/dev/null 2>&1; then
            local _ip4_tls=""
            [ ! -f /etc/ssl/certs/ca-certificates.crt ] && _ip4_tls="--no-check-certificate"
            ext_ip4=$(uclient-fetch -4 -q $_ip4_tls -T 4 -O - https://api.ipify.org 2>/dev/null | tr -d '\r\n ')
            [ -z "$ext_ip4" ] && ext_ip4=$(uclient-fetch -q $_ip4_tls -T 4 -O - https://api.ipify.org 2>/dev/null | tr -d '\r\n ')
        fi
        is_valid_ipv4 "$ext_ip4" && [ "$ext_ip4" != "0.0.0.0" ] || ext_ip4=""
    fi
    if [ -z "$ext_ip4" ] && [ -n "$wan_ip4" ]; then
        ext_ip4="$wan_ip4"
    fi
    if [ -z "$ext_ip4" ] && [ -n "$wan_dev" ]; then
        ext_ip4=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n 1)
        is_valid_ipv4 "$ext_ip4" && [ "$ext_ip4" != "0.0.0.0" ] || ext_ip4=""
    fi
    if [ -z "$ext_ip6" ] && [ -f /proc/net/if_inet6 ]; then
        ext_ip6=$(ip -6 addr show scope global 2>/dev/null | awk '/inet6 [23][0-9a-fA-F]{3}:/ && !/deprecated/ {sub(/\/.*/, "", $2); print $2; exit}')
    fi

    local res=""
    local ddns_url=""
    case "$d_prov" in
        duckdns)
            if ! command -v curl >/dev/null 2>&1; then
                unset -v d_tok
                printf '{"status":"error","provider":"duckdns","domain":"%s","message":"DuckDNS token update requires curl (avoids exposing tokens on CLI arguments)."}\n' "$(jesc "$d_dom")"
                return 1
            fi
            local duck_sub="${d_dom%.duckdns.org}"
            ddns_url=$(printf '%s' "https://www.duckdns.org/update?domains=${duck_sub}&token=${d_tok}${ext_ip4:+&ip=$ext_ip4}${ext_ip6:+&ipv6=$ext_ip6}" | tr -d '"\\\r\n')
            res=$(_ddns_http_get "$ddns_url" "$wan_dev" 10 | tr -d '\r\n')
            unset -v d_tok ddns_url
            if [ "$res" = "OK" ]; then
                printf '{"status":"ok","provider":"duckdns","domain":"%s","ipv4":"%s","ipv6":"%s","result":"OK","message":"DuckDNS updated successfully."}\n' "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")"
                return 0
            else
                printf '{"status":"error","provider":"duckdns","domain":"%s","result":"%s","message":"DuckDNS update failed."}\n' "$(jesc "$d_dom")" "$(jesc "$res")"
                return 1
            fi
            ;;
        noip|dynu)
            local api_host="dynupdate.no-ip.com"
            [ "$d_prov" = "dynu" ] && api_host="api.dynu.com"
            local myip_param="${ext_ip4}"
            if [ -n "$ext_ip6" ]; then
                if [ "$d_prov" = "dynu" ]; then
                    myip_param="${ext_ip4}&myipv6=${ext_ip6}"
                elif [ -n "$ext_ip4" ]; then
                    myip_param="${ext_ip4},${ext_ip6}"
                else
                    myip_param="${ext_ip6}"
                fi
            fi
            ddns_url=$(printf '%s' "https://${api_host}/nic/update?hostname=${d_dom}${myip_param:+&myip=$myip_param}" | tr -d '"\\\r\n')
            d_tok=$(printf '%s' "$d_tok" | tr -d '"\\\r\n')
            local _ddns_v4
            _ddns_v4=$(_ddns_curl_v4_flag)
            if command -v curl >/dev/null 2>&1; then
                res=$(printf 'url = "%s"\nuser = "%s"\n' "$ddns_url" "$d_tok" | curl $_ddns_v4 -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -A "WGOPilot-OpenWrt/1.0" -K - 2>/dev/null | tr -d '\r\n')
                if [ -z "$res" ] && [ -z "$_ddns_v4" ]; then
                    res=$(printf 'url = "%s"\nuser = "%s"\n' "$ddns_url" "$d_tok" | curl -4 -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -A "WGOPilot-OpenWrt/1.0" -K - 2>/dev/null | tr -d '\r\n')
                fi
            else
                unset -v d_tok ddns_url
                printf '{"status":"error","provider":"%s","domain":"%s","message":"%s DDNS requires curl (for authenticated Basic-Auth and physical WAN interface updates)."}\n' "$(jesc "$d_prov")" "$(jesc "$d_dom")" "$(jesc "$d_prov")"
                return 1
            fi
            unset -v d_tok ddns_url
            case "$res" in
                good*|nochg*)
                    printf '{"status":"ok","provider":"%s","domain":"%s","ipv4":"%s","ipv6":"%s","result":"%s","message":"%s DDNS updated (%s)."}\n' "$(jesc "$d_prov")" "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")" "$(jesc "$res")" "$(jesc "$d_prov")" "$(jesc "$res")"
                    return 0
                    ;;
                *)
                    printf '{"status":"error","provider":"%s","domain":"%s","result":"%s","message":"%s DDNS update failed (%s)."}\n' "$(jesc "$d_prov")" "$(jesc "$d_dom")" "$(jesc "$res")" "$(jesc "$d_prov")" "$(jesc "$res")"
                    return 1
                    ;;
            esac
            ;;
        freedns)
            if ! command -v curl >/dev/null 2>&1; then
                unset -v d_tok
                printf '{"status":"error","provider":"freedns","domain":"%s","message":"FreeDNS token update requires curl (avoids exposing tokens on CLI arguments)."}\n' "$(jesc "$d_dom")"
                return 1
            fi
            case "$d_tok" in
                http://*|https://*) ddns_url="$d_tok" ;;
                *) ddns_url="https://freedns.afraid.org/dynamic/update.php?${d_tok}${ext_ip4:+&address=$ext_ip4}" ;;
            esac
            ddns_url=$(printf '%s' "$ddns_url" | tr -d '"\\\r\n')
            res=$(_ddns_http_get "$ddns_url" "$wan_dev" 10 | tr -d '\r\n')
            unset -v d_tok ddns_url
            case "$res" in
                *Updated*|*"has not changed"*|*OK*)
                    printf '{"status":"ok","provider":"freedns","domain":"%s","ipv4":"%s","ipv6":"%s","result":"OK","message":"FreeDNS updated successfully."}\n' "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")"
                    return 0
                    ;;
                *)
                    printf '{"status":"error","provider":"freedns","domain":"%s","result":"%s","message":"FreeDNS update failed."}\n' "$(jesc "$d_dom")" "$(jesc "$res")"
                    return 1
                    ;;
            esac
            ;;
        cloudflare)
            if ! command -v curl >/dev/null 2>&1; then
                unset -v d_tok
                printf '{"status":"error","provider":"cloudflare","domain":"%s","message":"Cloudflare DDNS requires curl (for HTTP PATCH and Authorization Bearer headers). Install curl and retry."}\n' "$(jesc "$d_dom")"
                return 1
            fi
            # Token format: ZONE_ID:API_TOKEN or ZONE_ID:RECORD_ID:API_TOKEN
            local cf_zone="${d_tok%%:*}"
            local cf_rest="${d_tok#*:}"
            local cf_rec=""
            local cf_api="$cf_rest"
            case "$cf_rest" in
                *:*)
                    cf_rec="${cf_rest%%:*}"
                    cf_api="${cf_rest#*:}"
                    ;;
            esac
            if [ -z "$cf_zone" ] || [ -z "$cf_api" ]; then
                unset -v d_tok cf_api
                printf '{"status":"error","provider":"cloudflare","message":"Cloudflare DDNS token must be formatted as ZONE_ID:API_TOKEN."}\n'
                return 1
            fi
            local cf_ok=0 _cf_v4
            _cf_v4=$(_ddns_curl_v4_flag)
            if [ -n "$ext_ip4" ]; then
                local rec4="$cf_rec"
                if [ -z "$rec4" ]; then
                    rec4=$(printf 'url = "https://api.cloudflare.com/client/v4/zones/%s/dns_records?type=A&name=%s"\nheader = "Authorization: Bearer %s"\n' "$cf_zone" "$d_dom" "$cf_api" | curl ${_cf_v4:--4} -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -K - 2>/dev/null | sed -n 's/.*"id":"\([a-f0-9]\{20,40\}\)".*/\1/p' | head -n 1)
                fi
                if [ -n "$rec4" ]; then
                    local cf_res4=$(printf 'url = "https://api.cloudflare.com/client/v4/zones/%s/dns_records/%s"\nrequest = "PATCH"\nheader = "Authorization: Bearer %s"\nheader = "Content-Type: application/json"\ndata = "{\\"type\\":\\"A\\",\\"name\\":\\"%s\\",\\"content\\":\\"%s\\",\\"ttl\\":120}"\n' "$cf_zone" "$rec4" "$cf_api" "$d_dom" "$ext_ip4" | curl ${_cf_v4:--4} -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -K - 2>/dev/null)
                    case "$cf_res4" in *"\"success\":true"*) cf_ok=1 ;; esac
                fi
            fi
            if [ -n "$ext_ip6" ]; then
                local rec6=$(printf 'url = "https://api.cloudflare.com/client/v4/zones/%s/dns_records?type=AAAA&name=%s"\nheader = "Authorization: Bearer %s"\n' "$cf_zone" "$d_dom" "$cf_api" | curl $_cf_v4 -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -K - 2>/dev/null | sed -n 's/.*"id":"\([a-f0-9]\{20,40\}\)".*/\1/p' | head -n 1)
                if [ -n "$rec6" ]; then
                    local cf_res6=$(printf 'url = "https://api.cloudflare.com/client/v4/zones/%s/dns_records/%s"\nrequest = "PATCH"\nheader = "Authorization: Bearer %s"\nheader = "Content-Type: application/json"\ndata = "{\\"type\\":\\"AAAA\\",\\"name\\":\\"%s\\",\\"content\\":\\"%s\\",\\"ttl\\":120}"\n' "$cf_zone" "$rec6" "$cf_api" "$d_dom" "$ext_ip6" | curl $_cf_v4 -sSL -m 10 ${wan_dev:+--interface "$wan_dev"} -K - 2>/dev/null)
                    case "$cf_res6" in *"\"success\":true"*) cf_ok=1 ;; esac
                fi
            fi
            unset -v d_tok cf_api
            if [ "$cf_ok" = "1" ]; then
                printf '{"status":"ok","provider":"cloudflare","domain":"%s","ipv4":"%s","ipv6":"%s","result":"OK","message":"Cloudflare DNS A/AAAA record updated."}\n' "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")"
                return 0
            else
                printf '{"status":"error","provider":"cloudflare","domain":"%s","message":"Cloudflare DNS update failed. Check ZONE_ID:API_TOKEN and record name."}\n' "$(jesc "$d_dom")"
                return 1
            fi
            ;;
        custom_url)
            if ! command -v curl >/dev/null 2>&1 && ! command -v uclient-fetch >/dev/null 2>&1; then
                unset -v d_tok
                printf '{"status":"error","provider":"custom_url","domain":"%s","message":"Custom DDNS URL update requires curl or uclient-fetch."}\n' "$(jesc "$d_dom")"
                return 1
            fi
            local tpl="$d_tok"
            case "$d_dom" in http://*|https://*) tpl="$d_dom" ;; esac
            ddns_url=$(WGOPILOT_DDNS_TPL="$tpl" WGOPILOT_DDNS_IP="$ext_ip4" WGOPILOT_DDNS_IPV6="$ext_ip6" WGOPILOT_DDNS_DOMAIN="$d_dom" WGOPILOT_DDNS_TOKEN="$d_tok" awk '
                function rep(s, pat, val,    out, idx, plen) {
                    out = ""
                    plen = length(pat)
                    while ((idx = index(s, pat)) > 0) {
                        out = out substr(s, 1, idx - 1) val
                        s = substr(s, idx + plen)
                    }
                    return out s
                }
                BEGIN {
                    u = ENVIRON["WGOPILOT_DDNS_TPL"]
                    u = rep(u, "{IP}", ENVIRON["WGOPILOT_DDNS_IP"])
                    u = rep(u, "{IPV6}", ENVIRON["WGOPILOT_DDNS_IPV6"])
                    u = rep(u, "{DOMAIN}", ENVIRON["WGOPILOT_DDNS_DOMAIN"])
                    u = rep(u, "{TOKEN}", ENVIRON["WGOPILOT_DDNS_TOKEN"])
                    gsub(/["\\\r\n]/, "", u)
                    printf "%s", u
                }
            ')
            local _cu_rc=0
            res=$(_ddns_http_get "$ddns_url" "$wan_dev" 10) || _cu_rc=$?
            res=$(printf '%s' "$res" | tr -d '\r\n' | cut -c 1-80)
            unset -v d_tok ddns_url tpl
            if [ "$_cu_rc" -ne 0 ]; then
                printf '{"status":"error","provider":"custom_url","domain":"%s","result":"%s","message":"Custom DDNS URL request failed."}\n' "$(jesc "$d_dom")" "$(jesc "$res")"
                return 1
            fi
            printf '{"status":"ok","provider":"custom_url","domain":"%s","ipv4":"%s","ipv6":"%s","result":"%s","message":"Custom DDNS URL triggered."}\n' "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")" "$(jesc "$res")"
            return 0
            ;;
        openwrt_ddns)
            unset -v d_tok
            if [ -x /usr/lib/ddns/dynamic_dns_updater.sh ] || [ -x /etc/init.d/ddns ]; then
                /etc/init.d/ddns reload >/dev/null 2>&1 || /usr/lib/ddns/dynamic_dns_updater.sh -- start >/dev/null 2>&1 &
                printf '{"status":"ok","provider":"openwrt_ddns","domain":"%s","ipv4":"%s","ipv6":"%s","result":"OK","message":"OpenWrt ddns-scripts reload triggered."}\n' "$(jesc "$d_dom")" "$(jesc "$ext_ip4")" "$(jesc "$ext_ip6")"
                return 0
            else
                printf '{"status":"error","provider":"openwrt_ddns","message":"OpenWrt ddns-scripts (/etc/init.d/ddns) is not installed on this router."}\n'
                return 1
            fi
            ;;
        *)
            unset -v d_tok
            printf '{"status":"error","message":"Unsupported DDNS provider: %s"}\n' "$(jesc "$d_prov")"
            return 1
            ;;
    esac
}

set_value() {
    set_setting_json "$@"
}

get_single_setting() {
    local _raw_k="" _fmt="kv" _arg
    for _arg in "$@"; do
        case "$_arg" in
            --raw)  _fmt="raw" ;;
            --json) _fmt="json" ;;
            --*|-*)
                echo "❌ Unknown option: $_arg (use --raw or --json)" >&2
                return 2
                ;;
            *)
                if [ -z "$_raw_k" ]; then
                    _raw_k="$_arg"
                fi
                ;;
        esac
    done
    if [ -z "$_raw_k" ]; then
        if [ "$_fmt" = "json" ]; then
            get_json
        else
            show_text
        fi
        return $?
    fi
    local key
    key=$(printf '%s' "$_raw_k" | tr 'a-z' 'A-Z' | tr -d '\r ')
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local out_k="$key" v="" _um="" _psk=""

    case "$key" in
        PROVIDER)
            v="${PROVIDER:-$(get_active_session_var "ACTIVE_PROVIDER" "nordvpn")}"
            [ -z "$v" ] && v="nordvpn"
            ;;
        PROVIDER_CONFIGURED)
            v="${PROVIDER_CONFIGURED:-0}"
            ;;
        FIRST_FLIGHT_READY)
            v="${FIRST_FLIGHT_READY:-0}"
            ;;
        GATE_SELECT)
            if ! is_provider_automated "${PROVIDER:-nordvpn}"; then
                v="custom"
            else
                v=$(get_gate_select_mode)
            fi
            ;;
        SERVER_GROUP)
            v="${SERVER_GROUP:-standard}"
            ;;
        FLIGHT_PRESET)
            v="${FLIGHT_PRESET:-${WORKLOAD_PROFILE:-wholehome}}"
            ;;
        WORKLOAD_PROFILE)
            v="${WORKLOAD_PROFILE:-${FLIGHT_PRESET:-wholehome}}"
            ;;
        MTU)
            v=$(get_effective_mtu "$iface" | tr -dc '0-9')
            v="${v:-${MTU:-${DEFAULT_WG_MTU:-1350}}}"
            ;;
        KEEPALIVE|PERSISTENT_KEEPALIVE)
            v=$(printf '%s' "${KEEPALIVE:-${DEFAULT_WG_KEEPALIVE:-25}}" | tr -dc '0-9')
            v="${v:-${DEFAULT_WG_KEEPALIVE:-25}}"
            ;;
        LOAD_THRESHOLD)
            v=$(printf '%s' "${LOAD_THRESHOLD:-${DEFAULT_LOAD_THRESHOLD:-80}}" | tr -dc '0-9')
            v="${v:-80}"
            ;;
        DNS)
            v=$(get_current_effective_dns "$iface")
            [ -z "$v" ] && v="${DNS:-provider}"
            ;;
        KILL_SWITCH)
            if [ "$(get_killswitch_status)" = "1" ]; then v="on"; else v="off"; fi
            ;;
        AUTO_CONNECT)
            v="${AUTO_CONNECT:-1}"
            ;;
        CLOCK_SYNC_MODE)
            v="${CLOCK_SYNC_MODE:-auto_https}"
            ;;
        REMOTE_CATALOG_SYNC)
            v="${REMOTE_CATALOG_SYNC:-manual}"
            ;;
        IPV6_MODE)
            v=$(get_ipv6_mode)
            ;;
        INTERFACE)
            v="${CFG_INTERFACE:-$iface}"
            [ -z "$v" ] && v="auto"
            ;;
        WAN_GW)
            v=$(get_config_value "WAN_GW" "")
            [ -z "$v" ] && v="auto"
            ;;
        WAN_INTERFACE|WAN_UPLINK)
            v="${WAN_INTERFACE:-auto}"
            [ -z "$v" ] && v="auto"
            ;;
        STANDBY_CONF_FILE)
            v="${STANDBY_CONF_FILE:-}"
            ;;
        STANDBY_PROFILE)
            v="${STANDBY_PROFILE:-}"
            ;;
        STANDBY_PINNED)
            v="${STANDBY_PINNED:-0}"
            ;;
        STANDBY_PIN_TARGET)
            v="${STANDBY_PIN_TARGET:-}"
            ;;
        ACTIVE_PROFILE)
            v=$(get_active_session_var "ACTIVE_PROFILE" "${ACTIVE_PROFILE:-}")
            ;;
        OVPN_PROFILE|OVPN_ACTIVE_PROFILE)
            v="${OVPN_ACTIVE_PROFILE:-${ACTIVE_OVPN_PROFILE:-}}"
            ;;
        OVPN_STEALTH_FALLBACK)
            v="${OVPN_STEALTH_FALLBACK:-0}"
            ;;
        TUNNEL_PROTOCOL)
            v="${TUNNEL_PROTOCOL:-wireguard}"
            ;;
        SITE_LABEL)
            v="${SITE_LABEL:-}"
            ;;
        TIME_FORMAT)
            case "$(printf '%s' "${TIME_FORMAT:-24h}" | tr 'A-Z' 'a-z' | tr -d ' ')" in
                12|12h|am|ampm|am/pm) v="12h" ;;
                *) v="24h" ;;
            esac
            ;;
        LED_DEVICE)
            v="${LED_DEVICE:-off}"
            [ -z "$v" ] && v="off"
            ;;
        LED_MODE)
            v="${LED_MODE:-pulse}"
            ;;
        AUTO_UPDATE)
            v="${AUTO_UPDATE:-0}"
            ;;
        ADVISORIES_ENABLED)
            v="${ADVISORIES_ENABLED:-1}"
            ;;
        FLOW_OFFLOADING)
            v="0"
            if [ "$(uci -q get firewall.@defaults[0].flow_offloading)" = "1" ]; then
                if [ "$(uci -q get firewall.@defaults[0].flow_offloading_hw)" = "1" ]; then v="2"; else v="1"; fi
            fi
            ;;
        PACKET_STEERING)
            v="0"
            _um=$(uci -q get network.globals.packet_steering)
            if { [ "${_um:-0}" -ge 1 ] 2>/dev/null || [ "${PACKET_STEERING:-0}" = "1" ]; }; then v="1"; fi
            ;;
        LOG_RETENTION)
            v="${LOG_RETENTION:-7d}"
            ;;
        REPORT_CLEANUP_DAYS)
            v="${REPORT_CLEANUP_DAYS:-7d}"
            ;;
        SYSLOG_MIRROR)
            v="${SYSLOG_MIRROR:-1}"
            ;;
        MAX_RAM_PCT)
            v=$(printf '%s' "${MAX_RAM_PCT:-${DEFAULT_MAX_RAM_PCT:-80}}" | tr -dc '0-9')
            v="${v:-80}"
            ;;
        MAX_LOSS_PCT)
            v=$(printf '%s' "${MAX_LOSS_PCT:-${DEFAULT_MAX_LOSS_PCT:-40}}" | tr -dc '0-9')
            v="${v:-40}"
            ;;
        MAX_RTT_MS)
            v=$(printf '%s' "${MAX_RTT_MS:-${DEFAULT_MAX_RTT_MS:-450}}" | tr -dc '0-9')
            v="${v:-450}"
            ;;
        ENDPOINT_WATCHDOG)
            v="${ENDPOINT_WATCHDOG:-1}"
            ;;
        ROTATE_SCHEDULE)
            v="${ROTATE_SCHEDULE:-off}"
            ;;
        KEY_ROTATE_SCHEDULE)
            v="${KEY_ROTATE_SCHEDULE:-off}"
            ;;
        NOTIFY_HEARTBEAT)
            v="${NOTIFY_HEARTBEAT:-0}"
            { [ -z "$v" ] || [ "$v" = "0" ]; } && v="off"
            ;;
        NOTIFY_PEER_CONNECT)
            v=$(get_config_value "NOTIFY_PEER_CONNECT" "${NOTIFY_PEER_CONNECT:-0}")
            [ "$v" = "1" ] && v="1" || v="0"
            ;;
        NOTIFY_THROTTLE|NOTIFY_THROTTLE_MINUTES)
            v=""
            [ -f "${PATH_NOTIFY_CONF:-/etc/wgopilot_notify.conf}" ] && v=$(get_config_value "NOTIFY_THROTTLE_MINUTES" "" "${PATH_NOTIFY_CONF:-/etc/wgopilot_notify.conf}")
            [ -z "$v" ] && v=$(get_config_value "NOTIFY_THROTTLE_MINUTES" "${NOTIFY_THROTTLE_MINUTES:-30}")
            v=$(printf '%s' "$v" | tr -dc '0-9')
            v="${v:-30}"
            ;;
        DEVICE_BEDTIME_SCHEDULE)
            v="${DEVICE_BEDTIME_SCHEDULE:-off}"
            ;;
        DEVICE_BEDTIME_IPS)
            v="${DEVICE_BEDTIME_IPS:-}"
            ;;
        TOD_ROTATION_SCHEDULE)
            v="${TOD_ROTATION_SCHEDULE:-off}"
            ;;
        DATA_CAP_GB)
            v=$(printf '%s' "${DATA_CAP_GB:-0}" | tr -dc '0-9')
            v="${v:-0}"
            ;;
        BILLING_RESET_DAY)
            v=$(printf '%s' "${BILLING_RESET_DAY:-1}" | tr -dc '0-9')
            v="${v:-1}"
            ;;
        DATA_CAP_WARN_PCT)
            v=$(printf '%s' "${DATA_CAP_WARN_PCT:-80}" | tr -dc '0-9')
            v="${v:-80}"
            ;;
        METERED_WAN_SAVER)
            v="${METERED_WAN_SAVER:-0}"
            ;;
        WG_ENDPOINT_PORT)
            v="${WG_ENDPOINT_PORT:-auto}"
            [ -z "$v" ] && v="auto"
            ;;
        WG_LISTEN_PORT)
            v="${WG_LISTEN_PORT:-$(uci -q get network.${iface}.listen_port)}"
            [ -z "$v" ] && v="auto"
            ;;
        WG_FWMARK)
            v="${WG_FWMARK:-$(uci -q get network.${iface}.fwmark)}"
            [ -z "$v" ] && v="none"
            ;;
        WG_METRIC)
            v="${WG_METRIC:-}"
            if [ -z "$v" ]; then
                _um=$(uci -q get network.${iface}.metric)
                [ -n "$_um" ] && [ "$_um" != "5" ] && v="$_um"
            fi
            [ -z "$v" ] && v="auto"
            ;;
        WG_NOHOSTROUTE)
            v="${WG_NOHOSTROUTE:-0}"
            ;;
        WG_PRESHARED_KEY)
            _psk=$(get_wg_preshared_key 2>/dev/null || printf '%s' "${WG_PRESHARED_KEY:-}")
            [ -z "$_psk" ] && _psk=$(get_uci_wg_peer_opt "$iface" "preshared_key" 2>/dev/null)
            if is_wireguard_key_valid "$_psk"; then v="[sealed]"; else v=""; fi
            unset -v _psk
            ;;
        ALLOWED_IPS_OVERRIDE)
            v="${ALLOWED_IPS_OVERRIDE:-auto}"
            [ -z "$v" ] && v="auto"
            ;;
        ROUTE_ALLOWED_IPS)
            v="${ROUTE_ALLOWED_IPS:-1}"
            ;;
        DNS_HIJACK)
            v="${DNS_HIJACK:-0}"
            ;;
        BLOCK_DOT_DOH)
            v="${BLOCK_DOT_DOH:-0}"
            ;;
        BLOCK_QUIC)
            v="${BLOCK_QUIC:-0}"
            ;;
        MTU_FIX)
            v="${MTU_FIX:-1}"
            ;;
        TTL_SPOOF)
            v=$(printf '%s' "${TTL_SPOOF:-0}" | tr -dc '0-9')
            v="${v:-0}"
            ;;
        HANDSHAKE_TIMEOUT)
            v=$(printf '%s' "${HANDSHAKE_TIMEOUT:-${DEFAULT_HANDSHAKE_TIMEOUT:-180}}" | tr -dc '0-9')
            v="${v:-180}"
            ;;
        STREAM_GUARD_KBPS)
            v=$(printf '%s' "${STREAM_GUARD_KBPS:-${DEFAULT_STREAM_GUARD_KBPS:-1500}}" | tr -dc '0-9')
            v="${v:-1500}"
            ;;
        HOOK_POST_UP)
            v="${HOOK_POST_UP:-}"
            ;;
        HOOK_POST_DOWN)
            v="${HOOK_POST_DOWN:-}"
            ;;
        HOOK_PORT_CHANGE)
            v="${HOOK_PORT_CHANGE:-}"
            ;;
        RESET_ADVANCED)
            v="0"
            ;;
        DISCREET_MODE)
            v="${DISCREET_MODE:-0}"
            ;;
        COVER_AUDIT_LOG)
            v="${COVER_AUDIT_LOG:-0}"
            ;;
        STEALTH_MODE)
            [ "${STEALTH_MODE:-0}" = "1" ] && v="on" || v="off"
            ;;
        STEALTH_ACK)
            [ "${STEALTH_ACK:-0}" = "1" ] && v="on" || v="off"
            ;;
        IDLE_LOCK_MINUTES)
            v=$(printf '%s' "${IDLE_LOCK_MINUTES:-${DEFAULT_IDLE_LOCK_MINUTES:-15}}" | tr -dc '0-9')
            v="${v:-15}"
            ;;
        COLD_BOOT_GUARD)
            v="${COLD_BOOT_GUARD:-off}"
            ;;
        DOH_BOOTSTRAP)
            v="${DOH_BOOTSTRAP:-0}"
            ;;
        EXTERNAL_TRANSPORT_IFACE)
            v="${EXTERNAL_TRANSPORT_IFACE:-none}"
            [ -z "$v" ] && v="none"
            ;;
        AWG_PRESET)
            v="${AWG_PRESET:-off}"
            ;;
        DNS_SHIELD_MODE)
            v="${DNS_SHIELD_MODE:-off}"
            ;;
        DNS_SHIELD_URL)
            v="${DNS_SHIELD_URL:-}"
            ;;
        FLIGHT_SCHEDULE_MODE)
            v="${FLIGHT_SCHEDULE_MODE:-off}"
            ;;
        FLIGHT_SCHEDULE_START)
            v="${FLIGHT_SCHEDULE_START:-22}"
            ;;
        FLIGHT_SCHEDULE_END)
            v="${FLIGHT_SCHEDULE_END:-6}"
            ;;
        DURESS_BTN_MODE)
            v="${DURESS_BTN_MODE:-off}"
            ;;
        SERVER_ISOLATE_LAN)
            v="${SERVER_ISOLATE_LAN:-0}"
            ;;
        DOMESTIC_BYPASS_COUNTRY)
            v="${DOMESTIC_BYPASS_COUNTRY:-off}"
            ;;
        WAN_MAC_MODE)
            v="${WAN_MAC_MODE:-default}"
            ;;
        DDNS_ENABLED)
            v="${DDNS_ENABLED:-0}"
            ;;
        DDNS_PROVIDER)
            v="${DDNS_PROVIDER:-duckdns}"
            ;;
        DDNS_DOMAIN)
            v="${DDNS_DOMAIN:-}"
            ;;
        DDNS_TOKEN)
            if vault_has_secret "ddns_token" || [ -n "${DDNS_TOKEN:-}" ]; then v="[sealed]"; else v=""; fi
            ;;
        ZEROTIER_NETWORK_ID)
            v="${ZEROTIER_NETWORK_ID:-}"
            ;;
        TAILSCALE_AUTH_KEY)
            if vault_has_secret "tailscale_auth_key"; then v="[sealed]"; else v=""; fi
            ;;
        NOTIFY_DISCORD_WEBHOOK)
            if vault_has_secret "notify_discord_webhook" || [ -n "${NOTIFY_DISCORD_WEBHOOK:-}" ]; then v="[sealed]"; else v=""; fi
            ;;
        PEER_NOTIFY_DISCORD_WEBHOOK)
            if vault_has_secret "peer_notify_discord_webhook" || [ -n "${PEER_NOTIFY_DISCORD_WEBHOOK:-}" ]; then v="[sealed]"; else v=""; fi
            ;;
        NOTIFY_TELEGRAM_BOT_TOKEN)
            if vault_has_secret "notify_telegram_bot_token" || [ -n "${NOTIFY_TELEGRAM_BOT_TOKEN:-}" ]; then v="[sealed]"; else v=""; fi
            ;;
        PEER_NOTIFY_TELEGRAM_BOT_TOKEN)
            if vault_has_secret "peer_notify_telegram_bot_token" || [ -n "${PEER_NOTIFY_TELEGRAM_BOT_TOKEN:-}" ]; then v="[sealed]"; else v=""; fi
            ;;
        *)
            if [ "$_fmt" = "json" ]; then
                printf '{"status":"error","key":"%s","message":"Unknown setting key \x27%s\x27. Run --keys for valid keys."}\n' "$(jesc "$key")" "$(jesc "$_raw_k")" >&2
            else
                echo "❌ Unknown setting '${_raw_k}' (see --keys)" >&2
            fi
            return 1
            ;;
    esac

    case "$_fmt" in
        raw)
            printf '%s\n' "$v"
            ;;
        json)
            printf '{"status":"ok","key":"%s","value":"%s"}\n' "$(jesc "$out_k")" "$(jesc "$v")"
            ;;
        *)
            printf '%s=%s\n' "$out_k" "$v"
            ;;
    esac
    return 0
}

show_text() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local ks=$(get_killswitch_status)
    local ks_s="🔴 OFF (Permissive)"; [ "$ks" = "1" ] && ks_s="🟢 STRICT (Leaks Blocked)"
    local led_dev=$(get_config_value "LED_DEVICE" "")
    local site_lbl=$(get_config_value "SITE_LABEL" "")
    local fl_preset=$(get_config_value "FLIGHT_PRESET" "wholehome")
    local rep_clean=$(get_config_value "REPORT_CLEANUP_DAYS" "7d")
    local log_ret=$(get_config_value "LOG_RETENTION" "7d")
    local uci_fo=$(uci -q get firewall.@defaults[0].flow_offloading)
    local uci_fo_hw=$(uci -q get firewall.@defaults[0].flow_offloading_hw)
    local fo_s="0 (off)"
    if [ "$uci_fo" = "1" ]; then
        if [ "$uci_fo_hw" = "1" ]; then fo_s="2 (hardware)"; else fo_s="1 (software)"; fi
    fi
    local uci_ps=$(uci -q get network.globals.packet_steering)
    local ps_s="0 (off)"
    { [ "${uci_ps:-0}" -ge 1 ] 2>/dev/null || [ "$(get_config_value "PACKET_STEERING" "0")" = "1" ]; } && ps_s="1 (on)"
    local cap_gb=$(get_config_value "DATA_CAP_GB" "0")
    local cap_s="off"
    [ "${cap_gb:-0}" -gt 0 ] 2>/dev/null && cap_s="${cap_gb} GB (warn $(get_config_value "DATA_CAP_WARN_PCT" "80")%, reset day $(get_config_value "BILLING_RESET_DAY" "1"))"
    local hb_v=$(get_config_value "NOTIFY_HEARTBEAT" "0")
    [ -z "$hb_v" ] || [ "$hb_v" = "0" ] && hb_v="off"
    local time_fmt=$(get_config_value "TIME_FORMAT" "24h")
    local disc_s="off"
    [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] && disc_s="on"
    hr
    echo "      ⚙️  WGOPILOT CURRENT SETTINGS ⚙️     "
    hr
    printf " %-16s %s\n" "Version"        "v${WGOPILOT_VERSION:-1.0.0}"
    printf " %-16s %s\n" "Site Label"     "${site_lbl:-unset (hostname)}   (SITE_LABEL)"
    printf " %-16s %s\n" "Time Format"    "${time_fmt:-24h}   (TIME_FORMAT)"
    printf " %-16s %s\n" "Auto-Update"    "$([ "$(get_config_value "AUTO_UPDATE" "0")" = "1" ] && echo "🟢 Enabled (Daily 04:15)" || echo "🔵 Manual (1-Click)")   (AUTO_UPDATE)"
    printf " %-16s %s\n" "Advisories"     "$([ "$(get_config_value "ADVISORIES_ENABLED" "1")" = "0" ] && echo "off" || echo "on")   (ADVISORIES_ENABLED)"
    printf " %-16s %s\n" "Clock Sync"     "${CLOCK_SYNC_MODE:-auto_https}   (CLOCK_SYNC_MODE)"
    printf " %-16s %s\n" "Provider"       "$(title_case "${PROVIDER:-nordvpn}")"
    printf " %-16s %s\n" "Gate Select"    "$(get_gate_select_mode)   (GATE_SELECT)"
    printf " %-16s %s\n" "Server Group"   "$(get_config_value "SERVER_GROUP" "standard")   (SERVER_GROUP)"
    printf " %-16s %s\n" "Flight Preset"  "${fl_preset:-wholehome}   (FLIGHT_PRESET)"
    printf " %-16s %s\n" "MTU"            "$(get_config_value "MTU" "1350")   (MTU)"
    printf " %-16s %s\n" "Keepalive"      "$(get_config_value "KEEPALIVE" "25")s   (KEEPALIVE)"
    printf " %-16s %s\n" "Max Load"       "$(get_config_value "LOAD_THRESHOLD" "80")%   (LOAD_THRESHOLD)"
    printf " %-16s %s\n" "DNS"            "$(get_current_effective_dns "$iface")   (DNS)"
    printf " %-16s %s\n" "Kill Switch"    "$ks_s   (KILL_SWITCH)"
    printf " %-16s %s\n" "IPv6 Policy"    "$(get_ipv6_mode)   (IPV6_MODE)"
    printf " %-16s %s\n" "Interface"      "${iface}   (INTERFACE: $(get_config_value "INTERFACE" "auto"))"
    printf " %-16s %s\n" "WAN Gateway"    "$(get_config_value "WAN_GW" "auto")   (WAN_GW)"
    printf " %-16s %s\n" "Status LED"     "${led_dev:-disabled} / $(get_config_value "LED_MODE" "pulse")   (LED_DEVICE, LED_MODE)"
    printf " %-16s %s\n" "Flow Offload"   "${fo_s}   (FLOW_OFFLOADING)"
    printf " %-16s %s\n" "Packet Steer"   "${ps_s}   (PACKET_STEERING)"
    printf " %-16s %s\n" "Log Retention"  "${log_ret:-7d}   (LOG_RETENTION)"
    printf " %-16s %s\n" "Report Cleanup" "${rep_clean:-7d}   (REPORT_CLEANUP_DAYS)"
    printf " %-16s %s\n" "Data Cap"       "${cap_s}   (DATA_CAP_GB)"
    printf " %-16s %s\n" "Heartbeat"      "${hb_v}   (NOTIFY_HEARTBEAT)"
    printf " %-16s %s\n" "Discreet Mode"  "${disc_s}   (DISCREET_MODE)"
    hd
    echo " Change any value:  wgopilot --set KEY VALUE"
    echo " List valid values: wgopilot --set --keys"
    hr
}

case "$1" in
    --get-json|--json|"") get_json ;;
    --text) show_text ;;
    --get)
        shift
        get_single_setting "$@"
        exit $?
        ;;
    --set)
        if [ "$2" = "--help" ] || [ "$2" = "-h" ]; then
            echo "Usage: settings_api.sh --set <KEY> <VAL>"
            echo "       settings_api.sh --keys"
            exit 0
        elif [ "$2" = "--keys" ] || [ -z "$2" ]; then
            sh "$0" --keys
            exit $?
        elif [ "$2" = "--get" ]; then
            shift 2
            get_single_setting "$@"
            exit $?
        fi
        set_value "$2" "$3"
        exit $?
        ;;
    --help|-h|help)
        echo "Usage: settings_api.sh [options]"
        echo "  --get [KEY] [--raw|--json]"
        echo "  --get-json / --text"
        echo "  --set <KEY> <VALUE>"
        echo "  --keys"
        exit 0
        ;;
    --update-ddns) update_ddns; exit $? ;;
    --scrub-conf)
        vault_scrub_conf_file "$2"
        exit $?
        ;;
    --delete-conf-secrets)
        vault_delete_conf_secrets "$2"
        exit $?
        ;;
    --export-conf)
        vault_export_conf_with_keys "$2"
        exit $?
        ;;
    --keys)
        echo "=== Core Tunnel & Network ==="
        _prov_schema=$(list_available_providers | tr '\n ' '||' | sed 's/||*/|/g; s/^|//; s/|$//')
        [ -n "$_prov_schema" ] && _prov_schema="${_prov_schema}|custom" || _prov_schema="custom"
        echo "PROVIDER                  ${_prov_schema}"
        echo "GATE_SELECT               pool|server|manual|dedicated|custom"
        echo "SERVER_GROUP              standard|p2p|double_vpn|onion|dedicated|static|port_forward|streaming"
        echo "FLIGHT_PRESET             wholehome|streaming|gaming|p2p|privacy (alias: standard)"
        echo "MTU                       1200-1500"
        echo "KEEPALIVE                 0 (off) or 5-120 (alias: PERSISTENT_KEEPALIVE)"
        echo "LOAD_THRESHOLD            0-100"
        echo "DNS                       provider|cloudflare|quad9|custom:<ip ip ...>"
        echo "KILL_SWITCH               on|off (or 1|0)"
        echo "AUTO_CONNECT              1 (auto-connect on boot, default) | 0 (manual)"
        echo "CLOCK_SYNC_MODE           auto_https (default) | ntp_only | off"
        echo "REMOTE_CATALOG_SYNC       manual (default) | auto | off"
        echo "IPV6_MODE                 block|tunnel|native"
        echo "INTERFACE                 <name>|auto"
        echo "WAN_GW                    <ipv4>|auto"
        echo "WAN_INTERFACE             <iface>|auto (alias: WAN_UPLINK)"
        echo "STANDBY_CONF_FILE         <path to standby .conf>"
        echo "STANDBY_PROFILE           <standby profile name>"
        echo ""
        echo "=== System, UI & Performance ==="
        echo "SITE_LABEL                <custom router/site label>|clear"
        echo "TIME_FORMAT               24h|12h (default 24h)"
        echo "LED_DEVICE                <led name>|off"
        echo "LED_MODE                  pulse|solid"
        echo "AUTO_UPDATE               1 (auto) | 0 (manual)"
        echo "ADVISORIES_ENABLED        1 (on, default) | 0 (off)"
        echo "FLOW_OFFLOADING           0 (off) | 1 (software) | 2 (hardware)"
        echo "PACKET_STEERING           1 (on) | 0 (off)"
        echo "LOG_RETENTION             24h|7d|30d|365d|reboot"
        echo "REPORT_CLEANUP_DAYS       1d|3d|7d|14d|30d|60d|90d|manual"
        echo "SYSLOG_MIRROR             1 (on) | 0 (off)"
        echo "MAX_RAM_PCT               50-90 (default 80)"
        echo "MAX_LOSS_PCT              0 or 10-90 (default 40)"
        echo "MAX_RTT_MS                0 or 100-2000 (default 450)"
        echo ""
        echo "=== Automation, Schedules & Data Cap ==="
        echo "ENDPOINT_WATCHDOG         1 (on) | 0 (off)"
        echo "ROTATE_SCHEDULE           off|daily|weekly"
        echo "KEY_ROTATE_SCHEDULE       off|weekly|monthly"
        echo "NOTIFY_HEARTBEAT          off|daily|weekly (0=off)"
        echo "NOTIFY_PEER_CONNECT       1 (on) | 0 (off)"
        echo "NOTIFY_THROTTLE_MINUTES   5-120 (alias: NOTIFY_THROTTLE)"
        echo "DEVICE_BEDTIME_SCHEDULE   off|HH:MM-HH:MM (e.g. 22:00-06:00)"
        echo "DEVICE_BEDTIME_IPS        <comma-separated LAN IPv4s>"
        echo "TOD_ROTATION_SCHEDULE     off|HH:MM=target,HH:MM=target"
        echo "DATA_CAP_GB               0 (unlimited) or 1-50000"
        echo "BILLING_RESET_DAY         1-31 (monthly reset day)"
        echo "DATA_CAP_WARN_PCT         10-100 (default 80)"
        echo "METERED_WAN_SAVER         1 (on) | 0 (off)"
        echo ""
        echo "=== WireGuard® & Firewall Avionics ==="
        echo "WG_ENDPOINT_PORT          1-65535|auto"
        echo "WG_LISTEN_PORT            1024-65535|auto"
        echo "WG_FWMARK                 <hex|int>|none"
        echo "WG_METRIC                 0-65535|auto"
        echo "WG_NOHOSTROUTE            1 (on) | 0 (off)"
        echo "WG_PRESHARED_KEY          <44-char base64>|clear"
        echo "ALLOWED_IPS_OVERRIDE      <cidr list>|auto"
        echo "ROUTE_ALLOWED_IPS         1 (on) | 0 (off)"
        echo "DNS_HIJACK                1 (on) | 0 (off)"
        echo "BLOCK_DOT_DOH             1 (on) | 0 (off)"
        echo "BLOCK_QUIC                1 (on) | 0 (off)"
        echo "MTU_FIX                   1 (on) | 0 (off)"
        echo "TTL_SPOOF                 0 (off) or 32-255"
        echo "HANDSHAKE_TIMEOUT         60-600 (seconds)"
        echo "STREAM_GUARD_KBPS         0 (off) or 100-100000"
        echo "HOOK_POST_UP              </etc/wgopilot/... or /usr/share/wgopilot/...>|clear"
        echo "HOOK_POST_DOWN            </etc/wgopilot/... or /usr/share/wgopilot/...>|clear"
        echo "HOOK_PORT_CHANGE          </etc/wgopilot/... or /usr/share/wgopilot/...>|clear"
        echo "RESET_ADVANCED            1 (reset advanced tuning to defaults)"
        echo ""
        echo "=== Stealth, Travel, Mesh, DDNS & Alerts ==="
        echo "DISCREET_MODE             1 (on) | 0 (off)"
        echo "COVER_AUDIT_LOG           1 (on) | 0 (off)"
        echo "STEALTH_MODE              on|off"
        echo "STEALTH_ACK               on|off"
        echo "IDLE_LOCK_MINUTES         0 (off) or 1-120 (default 15)"
        echo "COLD_BOOT_GUARD           off|discreet_standby|smart_standby|deadman_10m"
        echo "DOH_BOOTSTRAP             1 (on) | 0 (off)"
        echo "EXTERNAL_TRANSPORT_IFACE  <iface>|none"
        echo "AWG_PRESET                off|mobile_light|dpi_balanced|stealth_max|custom"
        echo "DDNS_ENABLED              1 (on) | 0 (off)"
        echo "DDNS_PROVIDER             duckdns|noip|dynu|cloudflare|freedns|custom_url|openwrt_ddns"
        echo "DDNS_DOMAIN               <hostname or custom URL>"
        echo "DDNS_TOKEN                <token>|-"
        echo "ZEROTIER_NETWORK_ID       <16-hex network id>|-"
        echo "TAILSCALE_AUTH_KEY        tskey-auth-...|-"
        echo "NOTIFY_DISCORD_WEBHOOK    <webhook url>|-"
        echo "PEER_NOTIFY_DISCORD_WEBHOOK   <webhook url>|-"
        echo "NOTIFY_TELEGRAM_BOT_TOKEN     <bot token>|-"
        echo "PEER_NOTIFY_TELEGRAM_BOT_TOKEN <bot token>|-"
        ;;
    --*|-*)
        echo "❌ Unknown option: $1 (see --help)" >&2
        exit 2
        ;;
    *)
        echo "Usage: $0 [--get [KEY] | --set K V | --keys]" >&2
        exit 2
        ;;
esac
exit 0

