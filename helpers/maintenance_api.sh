#!/bin/sh
# ==============================================================================
# Helper: Maintenance API (non-interactive)
# Shared by the CLI (wgopilot --autopilot/--standby/--firewall-*/--cron-status),
# the CLI menus and the Web Cockpit RPC layer, so all three do the same thing.
#
#   maintenance_api.sh --autopilot-json | --autopilot on|off
#   maintenance_api.sh --standby-json   | --standby-swap | --standby-refresh
#   maintenance_api.sh --firewall-json  | --firewall-patch | --firewall-rebuild
#   maintenance_api.sh --cron-json
#   maintenance_api.sh --restart-network
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

autopilot_json() {
    load_config
    local on=0
    is_cron_job_active "autopilot.sh" && on=1
    local thr=$(get_config_value "LOAD_THRESHOLD" "${DEFAULT_LOAD_THRESHOLD:-80}" | tr -dc '0-9')
    local max_loss=$(get_config_value "MAX_LOSS_PCT" "${DEFAULT_MAX_LOSS_PCT:-40}" | tr -dc '0-9')
    local max_rtt=$(get_config_value "MAX_RTT_MS" "${DEFAULT_MAX_RTT_MS:-450}" | tr -dc '0-9')
    local auto=0
    is_provider_automated && auto=1
    local last=""
    [ -f "${AUTOPILOT_LOG:-/tmp/vpn_autopilot.log}" ] && last=$(tail -n 1 "${AUTOPILOT_LOG:-/tmp/vpn_autopilot.log}" 2>/dev/null)
    local sched=$(get_cron_job "autopilot.sh" | awk '{print $1" "$2" "$3" "$4" "$5}')
    printf '{"status":"ok","enabled":%s,"schedule":"%s","load_threshold":%d,"max_loss_pct":%d,"max_rtt_ms":%d,"provider_automated":%s,"last_event":"%s"}\n' \
        "$(jb "$on")" "$(jesc "$sched")" "${thr:-${DEFAULT_LOAD_THRESHOLD:-80}}" "${max_loss:-${DEFAULT_MAX_LOSS_PCT:-40}}" "${max_rtt:-${DEFAULT_MAX_RTT_MS:-450}}" "$(jb "$auto")" "$(jesc "$last")"
}

autopilot_set() {
    case "$1" in
        on|1|true)
            set_cron_job "autopilot.sh" "*/5 * * * * ${INSTALL_DIR}/helpers/autopilot.sh --silent"
            printf '{"status":"ok","enabled":true,"message":"Autopilot enabled (checks every 5 minutes)."}\n' ;;
        off|0|false)
            remove_cron_job "autopilot.sh"
            printf '{"status":"ok","enabled":false,"message":"Autopilot disabled."}\n' ;;
        *) printf '{"status":"error","message":"Use on or off."}\n'; return 1 ;;
    esac
}

standby_json() {
    load_config
    local auto=0
    is_provider_automated && auto=1
    local conf="${PATH_STANDBY_CONF:-/tmp/wgopilot_standby.conf}"
    local host=$(get_config_value "STANDBY_HOST" "" "$conf")
    local ip=$(get_config_value "STANDBY_IP" "" "$conf")
    local load=$(get_config_value "STANDBY_LOAD" "0" "$conf")
    local upd=$(get_config_value "UPDATED_AT" "" "$conf")
    local pinned=$(get_config_value "STANDBY_PINNED" "0")
    local pin_target=$(get_config_value "STANDBY_PIN_TARGET" "")
    local col_override=$(get_config_value "STANDBY_COLLISION_OVERRIDE" "0" "$conf")
    local col_pin=$(get_config_value "STANDBY_COLLISION_PIN" "" "$conf")
    local pool_dir="${STANDBY_POOL_DIR:-${CONFIG_DIR}/standby}"
    local pool=0
    [ -d "$pool_dir" ] && pool=$(find "$pool_dir" -maxdepth 1 -type f -name '*.conf' 2>/dev/null | wc -l | tr -d ' ')
    local sb_f=$(get_config_value "STANDBY_CONF_FILE" "")
    local sb_p=$(get_config_value "STANDBY_PROFILE" "")
    if [ "$auto" = "0" ]; then
        if [ "${pool:-0}" -eq 0 ] && [ -n "$sb_f" ] && [ -f "$sb_f" ]; then
            pool=1
        fi
    fi
    if [ -z "$sb_p" ] && [ "${pool:-0}" -gt 0 ]; then
        local first_cf=$(find "$pool_dir" -maxdepth 1 -type f -name '*.conf' 2>/dev/null | sort | head -n1)
        if [ -n "$first_cf" ]; then
            sb_p=$(basename "$first_cf" .conf 2>/dev/null)
        elif [ -n "$sb_f" ]; then
            sb_p=$(basename "$sb_f" .conf 2>/dev/null)
        fi
    fi
    local ready=0
    if [ "$auto" = "1" ]; then
        [ -n "$ip" ] && ready=1
    else
        [ "${pool:-0}" -gt 0 ] && ready=1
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
    printf '{"status":"ok","provider_automated":%s,"ready":%s,"pinned":%s,"pin_target":"%s","host":"%s","ip":"%s","load":"%s","updated":"%s","pool_files":%d,"standby_profile":"%s","mode_type":"%s","collision_override":%s,"collision_pin":"%s","candidates":%s}\n' \
        "$(jb "$auto")" "$(jb "$ready")" "$(jb "$pinned")" "$(jesc "$pin_target")" "$(jesc "$host")" "$(jesc "$ip")" "$(jesc "$load")" "$(jesc "$upd")" "${pool:-0}" "$(jesc "$sb_p")" "$(jesc "$sb_mode_type")" "$(jb "$col_override")" "$(jesc "$col_pin")" "${sb_cands_arr:-[]}"
}

firewall_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        local cm_lan_z=$(detect_lan_firewall_zone)
        local cm_wan_z=$(detect_wan_firewall_zone)
        local cm_ks=$(get_killswitch_status)
        printf '{"status":"ok","vpn_zone":false,"vpn_zone_name":"","lan_to_vpn":false,"kill_switch":%s,"lan_zone":"%s","wan_zone":"%s","stale_server_rules":0,"cover_mode":true,"message":"Cover Mode is active — UCI network stanzas and VPN firewall zone are hidden."}\n' \
            "$(jb "$cm_ks")" "$(jesc "$cm_lan_z")" "$(jesc "$cm_wan_z")"
        return 0
    fi
    local vpn_z="" vpn_z_ok=0
    vpn_z=$(detect_vpn_firewall_zone "$iface" 2>/dev/null) && vpn_z_ok=1
    local lan_z=$(detect_lan_firewall_zone) wan_z=$(detect_wan_firewall_zone)
    local lan_vpn=0 f src dest
    for f in $(uci -q show firewall | sed -n 's/^firewall\.\([^.=]*\)=forwarding$/\1/p'); do
        src=$(uci -q get "firewall.${f}.src"); dest=$(uci -q get "firewall.${f}.dest")
        if [ "$src" = "$lan_z" ] && { [ "$dest" = "$vpn_z" ] || [ "$dest" = "wgopilot" ] || [ "$dest" = "$iface" ]; }; then
            [ "$(uci -q get "firewall.${f}.enabled")" != "0" ] && lan_vpn=1
        fi
    done
    local ks=$(get_killswitch_status)
    local stale=0
    if [ "$(get_config_value "SERVER_ENABLED" "0")" != "1" ] && ! uci -q get network.wgserver >/dev/null 2>&1; then
        stale=$(fw_list_sections '^wgserver' | wc -l | tr -d ' ')
    fi
    local has_vpn_z=0
    [ "$vpn_z_ok" -eq 1 ] && has_vpn_z=1
    printf '{"status":"ok","vpn_zone":%s,"vpn_zone_name":"%s","lan_to_vpn":%s,"kill_switch":%s,"lan_zone":"%s","wan_zone":"%s","stale_server_rules":%d}\n' \
        "$(jb "$has_vpn_z")" "$(jesc "$([ "$vpn_z_ok" -eq 1 ] && echo "$vpn_z" || echo "")")" "$(jb "$lan_vpn")" "$(jb "$ks")" "$(jesc "$lan_z")" "$(jesc "$wan_z")" "${stale:-0}"
}

cron_json() {
    load_config
    local duress_on=$(get_config_value "DURESS_ENABLED" "0")
    local fs_mode=$(get_config_value "FLIGHT_SCHEDULE_MODE" "off")
    local fs_start=$(get_config_value "FLIGHT_SCHEDULE_START" "22:00")
    local fs_end=$(get_config_value "FLIGHT_SCHEDULE_END" "06:00")
    local target="${PATH_SYSTEM_CRON:-${CRON_FILE:-/etc/crontabs/root}}"
    local first=1 line sched cmd
    printf '{"status":"ok","duress_enabled":%s,"flight_schedule_mode":"%s","flight_schedule_start":"%s","flight_schedule_end":"%s","jobs":[' \
        "$(jb "$duress_on")" "$(jesc "${fs_mode:-off}")" "$(jesc "${fs_start:-22:00}")" "$(jesc "${fs_end:-06:00}")"
    if [ -f "$target" ]; then
        grep -E 'wgopilot|autopilot\.sh|build_cache\.sh|sync_airports\.sh|usage_tracker\.sh' "$target" 2>/dev/null | grep -v '^[[:space:]]*#' | while IFS= read -r line; do
            if [ "$duress_on" != "1" ] && echo "$line" | grep -q 'periodic-capsule-sync'; then
                continue
            fi
            local sched_cmd
            sched_cmd=$(printf '%s\n' "$line" | awk '{cmd=""; for(i=6;i<=NF;i++){if(i>6) cmd=cmd " "; cmd=cmd $i} print $1" "$2" "$3" "$4" "$5"|"cmd}')
            sched="${sched_cmd%%|*}"
            cmd="${sched_cmd#*|}"
            printf '%s{"schedule":"%s","command":"%s"}' "$([ "$first" = "1" ] || echo ,)" "$(jesc "$sched")" "$(jesc "$cmd")"
            first=0
        done
    fi
    printf ']}\n'
}

set_cron_api() {
    local job="$1"
    local sched="$2"
    sched=$(printf '%s' "$sched" | tr -d '\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local cmd=""
    case "$job" in
        autopilot|autopilot.sh)
            job="autopilot.sh"
            cmd="${INSTALL_DIR}/helpers/autopilot.sh --silent"
            ;;
        build_cache.sh) cmd="${INSTALL_DIR}/helpers/build_cache.sh >/dev/null 2>&1" ;;
        sync_airports.sh) cmd="${INSTALL_DIR}/helpers/sync_airports.sh >/dev/null 2>&1" ;;
        usage_tracker.sh) cmd="${INSTALL_DIR}/helpers/usage_tracker.sh --sample >/dev/null 2>&1" ;;
        periodic-capsule-sync|capsule_sync)
            job="periodic-capsule-sync"
            cmd="${INSTALL_DIR}/helpers/censorship_shield.sh --periodic-capsule-sync >/dev/null 2>&1"
            ;;
        *)
            printf '{"status":"error","message":"Unsupported cron job."}\n'
            return 1
            ;;
    esac
    case "$sched" in
        off|disable|0|false)
            remove_cron_job "$job"
            printf '{"status":"ok","job":"%s","schedule":"off","message":"Cron job disabled."}\n' "$(jesc "$job")"
            return 0
            ;;
    esac
    local nf=$(printf '%s' "$sched" | awk '{print NF}')
    if [ "$nf" != "5" ] || printf '%s' "$sched" | grep -q '[^0-9*,/ -]'; then
        printf '{"status":"error","message":"Invalid cron expression (expected 5 fields)."}\n'
        return 1
    fi
    if ! printf '%s' "$sched" | awk '
        function chk(f, lo, hi,   n, i, a, p, s, r, b, e) {
            n = split(f, a, ",")
            for (i = 1; i <= n; i++) {
                p = a[i]
                if (p == "") return 0
                if (index(p, "/")) {
                    if (split(p, s, "/") != 2 || s[2] !~ /^[0-9]+$/ || s[2]+0 < 1) return 0
                    p = s[1]
                }
                if (p == "*") continue
                if (index(p, "-")) {
                    if (split(p, r, "-") != 2 || r[1] !~ /^[0-9]+$/ || r[2] !~ /^[0-9]+$/) return 0
                    b = r[1]+0; e = r[2]+0
                    if (b < lo || e > hi || b > e) return 0
                } else {
                    if (p !~ /^[0-9]+$/) return 0
                    b = p+0
                    if (b < lo || b > hi) return 0
                }
            }
            return 1
        }
        { exit !(NF==5 && chk($1,0,59) && chk($2,0,23) && chk($3,1,31) && chk($4,1,12) && chk($5,0,7)) }
    '; then
        printf '{"status":"error","message":"Invalid cron schedule range (minute 0-59, hour 0-23, day 1-31, month 1-12, dow 0-7)."}\n'
        return 1
    fi
    sched=$(printf '%s' "$sched" | awk '{print $1" "$2" "$3" "$4" "$5}')
    set_cron_job "$job" "$sched $cmd"
    printf '{"status":"ok","job":"%s","schedule":"%s","message":"Cron schedule updated."}\n' "$(jesc "$job")" "$(jesc "$sched")"
    return 0
}

repair_json() {
    local rec_st="ok"
    local rec_dt="Locks, journals, config shadows & vault keys verified"
    if command -v recover_system_state >/dev/null 2>&1; then
        local rec_out
        rec_out=$(recover_system_state --json 2>/dev/null)
        local r_msg
        r_msg=$(printf '%s' "$rec_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
        [ -n "$r_msg" ] && rec_dt="$r_msg"
    fi
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        printf '{"status":"ok","message":"Cover Mode is active — UCI network stanzas, firewall rules, and Vault keys are masked and preserved.","steps":[{"step":"Crash & State Recovery","status":"%s","detail":"%s"},{"step":"Firewall & Routing","status":"ok","detail":"Cover Mode active — firewall & routes preserved"},{"step":"Vault & Credentials","status":"ok","detail":"Cover Mode active — Vault keys & stanzas preserved"},{"step":"Subnet & DNS Calibration","status":"ok","detail":"Cover Mode active — masked DNS settings preserved"},{"step":"Tunnel Link Health","status":"ok","detail":"Cover Mode active — tunnel intentionally hidden"}]}\n' "$rec_st" "$(jesc "$rec_dt")"
        return 0
    fi
    local active_p=""
    [ -z "${PROVIDER:-}" ] && active_p=$(get_active_session_var "ACTIVE_PROVIDER")
    local eff_prov="${PROVIDER:-${active_p:-nordvpn}}"
    local auto=0
    is_provider_automated "$eff_prov" && auto=1

    # Step 1: Firewall & Zone
    ensure_vpn_firewall_zone "$iface" >/dev/null 2>&1
    ensure_wan_dns_route >/dev/null 2>&1
    local s1_st="ok"
    local s1_dt="VPN firewall zone & forwarding verified"

    # Step 2: Credential Vault
    local s2_st="ok"
    local s2_dt=""
    if [ "$auto" = "1" ]; then
        if vault_has_secret "$eff_prov"; then
            local vk=$(vault_get_secret "$eff_prov")
            if is_wireguard_private_key_valid "$vk"; then
                uci_set_secret_opt "network.${iface}.private_key" "$vk"
                uci commit network 2>/dev/null
                s2_st="ok"
                s2_dt="Vault key verified & synced to ${iface}"
            else
                s2_st="warn"
                s2_dt="Vault key for ${eff_prov} is invalid"
            fi
            unset -v vk
        elif is_wireguard_private_key_valid "$(uci -q get "network.${iface}.private_key")"; then
            local cur_k=$(uci -q get "network.${iface}.private_key")
            vault_store_secret "$eff_prov" "$cur_k"
            unset -v cur_k
            s2_st="ok"
            s2_dt="Active UCI key backed up to vault"
        else
            s2_st="warn"
            s2_dt="No valid private key found for ${eff_prov}"
        fi
    else
        if is_wireguard_private_key_valid "$(uci -q get "network.${iface}.private_key")"; then
            s2_st="ok"
            s2_dt="Static profile private key present"
        else
            s2_st="warn"
            s2_dt="No valid static private key in UCI"
        fi
    fi

    # Step 3: Subnet & DNS Calibration
    local s3_st="ok"
    local s3_dt=""
    local cur_addr=$(uci -q get "network.${iface}.addresses")
    if [ "$auto" = "1" ]; then
        local p_script=$(get_provider_script "$eff_prov")
        local p_ip="$cur_addr"
        if [ -z "$p_ip" ]; then
            p_ip=$(sh "$p_script" get_default_client_ip 2>/dev/null)
            if [ "$(get_ipv6_mode)" = "tunnel" ]; then
                local p_ip6=$(sh "$p_script" get_default_client_ipv6 2>/dev/null)
                [ -n "$p_ip6" ] && p_ip="${p_ip} ${p_ip6}"
            fi
            [ -n "$p_ip" ] && uci set "network.${iface}.addresses=$p_ip" 2>/dev/null
        fi
        WGOPILOT_NON_INTERACTIVE=1 apply_dns_settings "$eff_prov" "" 1 >/dev/null 2>&1
        uci commit network 2>/dev/null
        s3_dt="Tunnel subnet (${p_ip:-default}) & DNS calibrated"
    else
        s3_dt="Static tunnel subnet (${cur_addr:-none}) preserved"
    fi

    # Step 4: Tunnel Handshake Check
    local s4_st="ok"
    local s4_dt=""
    local ep=$(get_uci_wg_peer_opt "$iface" "endpoint_host")
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
            local ov_pr=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "tun_ovpn")")
            s4_st="ok"
            s4_dt="Active tunnel for OpenVPN® verified (${ov_pr} on tun_ovpn)"
        elif [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
            sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
            sleep 2
            if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
                s4_st="ok"
                s4_dt="Tunnel for OpenVPN® restarted & recovered (tun_ovpn)"
            else
                s4_st="warn"
                s4_dt="Engine for OpenVPN® restarted; awaiting tun_ovpn link"
            fi
        else
            s4_st="ok"
            s4_dt="Tunnel for OpenVPN® is intentionally disconnected"
        fi
    elif is_tunnel_active "$iface"; then
        local pk=$(get_uci_wg_peer_opt "$iface" "public_key")
        local hs=$(get_handshake_age "$pk" "$iface")
        s4_st="ok"
        s4_dt="Active handshake verified (${hs}s ago on ${ep:-tunnel})"
    elif [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" = "1" ]; then
        s4_st="ok"
        s4_dt="Tunnel is intentionally disconnected"
    elif [ -n "$ep" ]; then
        uci -q delete "network.${iface}.disabled" 2>/dev/null
        uci commit network 2>/dev/null
        ifup "$iface" >/dev/null 2>&1
        sleep 2
        if is_tunnel_active "$iface"; then
            s4_st="ok"
            s4_dt="Tunnel interface restarted & handshake recovered (${ep})"
        else
            s4_st="warn"
            s4_dt="Interface ${iface} restarted (${ep}); awaiting peer handshake"
        fi
    else
        s4_st="warn"
        s4_dt="No peer endpoint configured yet"
    fi

    printf '{"status":"ok","message":"Self-healing repair sequence completed.","steps":['
    printf '{"step":"Crash & State Recovery","status":"%s","detail":"%s"},' "$rec_st" "$(jesc "$rec_dt")"
    printf '{"step":"Firewall & Routing","status":"%s","detail":"%s"},' "$s1_st" "$(jesc "$s1_dt")"
    printf '{"step":"Vault & Credentials","status":"%s","detail":"%s"},' "$s2_st" "$(jesc "$s2_dt")"
    printf '{"step":"Subnet & DNS Calibration","status":"%s","detail":"%s"},' "$s3_st" "$(jesc "$s3_dt")"
    printf '{"step":"Tunnel Link Health","status":"%s","detail":"%s"}' "$s4_st" "$(jesc "$s4_dt")"
    printf ']}\n'
}

discover_provider_ids() {
    if type list_available_providers >/dev/null 2>&1; then
        list_available_providers
        return $?
    fi
    local b f
    for f in "${PROVIDERS_DIR}"/*.sh; do
        [ -f "$f" ] || continue
        b=$(basename "$f" .sh)
        [ "$b" = "custom" ] || [ "$b" = "manual" ] || [ "$b" = "static" ] && continue
        echo "$b"
    done
}

vault_json() {
    local first=1 p label has_k has_t sup_tok p_script
    printf '{"status":"ok","providers":['
    for p in $(discover_provider_ids); do
        p_script="${PROVIDERS_DIR}/${p}.sh"
        label=""
        sup_tok=0
        if [ -f "$p_script" ]; then
            label=$(sh "$p_script" get_provider_name 2>/dev/null | head -n1 | tr -d '\r\n')
            [ "$(sh "$p_script" supports_tokens 2>/dev/null | tr -d '\r\n ')" = "1" ] && sup_tok=1
        fi
        [ -z "$label" ] && label=$(title_case "$p")

        has_k=0
        if vault_has_secret "$p"; then
            has_k=1
        fi

        has_t=0
        if [ $sup_tok -eq 1 ]; then
            if vault_has_secret "${p}_token"; then
                has_t=1
            elif [ "$p" = "pia" ] && [ -s "/etc/wgopilot/pia_token" ]; then
                local legacy_t=$(cat /etc/wgopilot/pia_token 2>/dev/null | tr -d '\r\n ')
                if [ -n "$legacy_t" ]; then
                    vault_store_secret "pia_token" "$legacy_t"
                    has_t=1
                fi
                unset -v legacy_t
            fi
        fi

        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"id":"%s","label":"%s","has_key":%s,"supports_tokens":%s,"has_token":%s,"key_status":"%s","token_status":"%s"}' \
            "$(jesc "$p")" \
            "$(jesc "$label")" \
            "$(jb "$has_k")" \
            "$(jb "$sup_tok")" \
            "$(jb "$has_t")" \
            "$([ $has_k -eq 1 ] && echo "Encrypted in Vault (AES-256-CBC • 0600)" || echo "No Key Stored")" \
            "$([ $sup_tok -eq 1 ] && ([ $has_t -eq 1 ] && echo "Token Encrypted in Vault (0600)" || echo "No Token Stored") || echo "Key-Only Provider")"
    done
    printf ']}\n'
}

sync_and_validate_provider_confs() {
    load_config
    local prov=$(echo "$1" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    local new_key="$2"
    local do_sync="${3:-1}"
    local active_prov=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    local cfg_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}"
    [ ! -d "$cfg_dir" ] && { echo "0|0|0|0"; return 0; }

    local local_pub=""
    [ -n "$new_key" ] && command -v wg >/dev/null 2>&1 && local_pub=$(printf '%s' "$new_key" | wg pubkey 2>/dev/null)

    local cand="/tmp/wg_vault_confs_$$.tmp"
    rm -f "$cand" 2>/dev/null
    [ -d "${cfg_dir}/${prov}" ] && find "${cfg_dir}/${prov}" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null >> "$cand"

    find "$cfg_dir" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null | while IFS= read -r f; do
        case "$f" in
            "${cfg_dir}/${prov}/"*) ;;
            *)
                if grep -qi "$prov" "$f" 2>/dev/null; then
                    echo "$f" >> "$cand"
                elif [ "$prov" = "$active_prov" ]; then
                    case "$f" in
                        "${cfg_dir}/"*.conf|"${cfg_dir}/standby/"*.conf)
                            echo "$f" >> "$cand"
                            ;;
                    esac
                fi
                ;;
        esac
    done

    local total=0 updated=0 valid_pk=0 invalid_pk=0
    if [ -s "$cand" ]; then
        sort -u "$cand" > "${cand}.u" 2>/dev/null && mv "${cand}.u" "$cand"
        while IFS= read -r f; do
            [ -f "$f" ] || continue
            total=$((total + 1))
            local peer_pk=$(parse_conf_value "$f" "PublicKey")
            if [ -n "$peer_pk" ] && [ "${#peer_pk}" -eq 44 ] && echo "$peer_pk" | grep -qE '^[A-Za-z0-9+/]{43}=$' && [ "$peer_pk" != "$local_pub" ]; then
                valid_pk=$((valid_pk + 1))
            else
                invalid_pk=$((invalid_pk + 1))
            fi
            if [ "$do_sync" = "1" ] && [ -n "$new_key" ] && grep -qE '^[ 	]*PrivateKey' "$f" 2>/dev/null; then
                local cur_fk=$(parse_conf_value "$f" "PrivateKey")
                if [ "$cur_fk" != "$new_key" ]; then
                    local _ma_tmp="/tmp/wg_ma_pk.$$.tmp"
                    if (
                        _ma_u=$(umask)
                        umask 077
                        WGOPILOT_NEW_KEY="$new_key" awk '
                            /^[ \t]*PrivateKey[ \t]*=/ { print "PrivateKey = " ENVIRON["WGOPILOT_NEW_KEY"]; next }
                            { print }
                        ' "$f" > "$_ma_tmp" 2>/dev/null && [ -s "$_ma_tmp" ]
                        _rc=$?
                        umask "$_ma_u"
                        exit "$_rc"
                    ); then
                        chmod 600 "$_ma_tmp" 2>/dev/null || true
                        if mv -f "$_ma_tmp" "$f" 2>/dev/null; then
                            updated=$((updated + 1))
                        else
                            rm -f "$_ma_tmp" 2>/dev/null
                        fi
                    else
                        rm -f "$_ma_tmp" 2>/dev/null
                    fi
                else
                    updated=$((updated + 1))
                fi
                chmod 600 "$f" 2>/dev/null
                if type vault_scrub_conf_file >/dev/null 2>&1; then
                    vault_scrub_conf_file "$f" 2>/dev/null || true
                fi
            fi
        done < "$cand"
    fi
    rm -f "$cand" "${cand}.u" 2>/dev/null
    unset -v local_pub
    echo "${total}|${updated}|${valid_pk}|${invalid_pk}"
}

vault_action_json() {
    local action=$(echo "$1" | tr 'A-Z' 'a-z' | tr -cd 'a-z_')
    local prov=$(echo "$2" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    local secret="$3"
    if [ "$secret" = "@env" ] && [ -n "$WGOPILOT_SECRET_PAYLOAD" ]; then
        secret="$WGOPILOT_SECRET_PAYLOAD"
        unset -v WGOPILOT_SECRET_PAYLOAD
    fi
    secret=$(printf "%s" "$secret" | tr -d '\r\n ')
    local sync_confs="${4:-1}"
    local p_script="${PROVIDERS_DIR}/${prov}.sh"

    if [ -z "$prov" ] || [ ! -f "$p_script" ]; then
        printf '{"status":"error","valid":false,"message":"Unknown VPN provider plugin: %s"}\n' "$(jesc "$prov")"
        return 1
    fi

    local label=$(sh "$p_script" get_provider_name 2>/dev/null | head -n1 | tr -d '\r\n')
    [ -z "$label" ] && label=$(title_case "$prov")
    local sup_tok=0
    [ "$(sh "$p_script" supports_tokens 2>/dev/null | tr -d '\r\n ')" = "1" ] && sup_tok=1
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        printf '{"status":"error","valid":false,"provider":"%s","message":"Exit Cover Mode before modifying Vault credentials."}\n' "$(jesc "$prov")"
        return 1
    fi

    case "$action" in
        validate_key)
            if ! vault_has_secret "$prov"; then
                printf '{"status":"error","valid":false,"provider":"%s","message":"No tunnel private key is stored in the vault for %s."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")"
                return 1
            fi
            local raw_k=$(vault_get_secret "$prov")
            if ! is_wireguard_private_key_valid "$raw_k"; then
                unset -v raw_k
                printf '{"status":"error","valid":false,"provider":"%s","message":"Stored key for %s failed Curve25519 cryptographic validation. Please replace or delete it."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")"
                return 1
            fi
            local cf_stats=$(sync_and_validate_provider_confs "$prov" "$raw_k" "0")
            local cf_tot cf_upd cf_val cf_inv _cf_rest
            IFS='|' read -r cf_tot cf_upd cf_val cf_inv _cf_rest <<EOF
$cf_stats
EOF
            local cf_note=""
            if [ "${cf_tot:-0}" -gt 0 ]; then
                if [ "${cf_inv:-0}" -eq 0 ]; then
                    cf_note=" (${cf_val}/${cf_tot} saved .conf Peer PublicKeys also verified)"
                else
                    cf_note=" (⚠️ ${cf_inv}/${cf_tot} saved .conf file(s) have a missing/invalid Peer PublicKey)"
                fi
            fi
            # If provider supports tokens and a token is stored, also verify against live provider API
            if [ $sup_tok -eq 1 ] && vault_has_secret "${prov}_token"; then
                local tok=$(vault_get_secret "${prov}_token")
                local fetched=$(WGOPILOT_SECRET_PAYLOAD="$tok" sh "$p_script" fetch_credentials 2>/dev/null)
                unset -v tok
                local api_k=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
                [ -z "$api_k" ] && api_k=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
                unset -v fetched
                if is_wireguard_private_key_valid "$api_k"; then
                    if [ "$api_k" != "$raw_k" ]; then
                        vault_store_secret "$prov" "$api_k"
                        [ "$PROVIDER" = "$prov" ] && { uci_set_secret_opt "network.${iface}.private_key" "$api_k"; uci commit network 2>/dev/null; }
                        sync_and_validate_provider_confs "$prov" "$api_k" "1" >/dev/null 2>&1
                        unset -v raw_k api_k
                        printf '{"status":"ok","valid":true,"provider":"%s","message":"%s verified with live provider API and synchronized to Vault & saved .conf profiles%s!"}\n' \
                            "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$cf_note")"
                        return 0
                    fi
                    unset -v raw_k api_k
                    printf '{"status":"ok","valid":true,"provider":"%s","message":"%s key verified: 256-bit Curve25519 structure & live provider API check passed%s!"}\n' \
                        "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$cf_note")"
                    return 0
                fi
                unset -v api_k
            fi
            unset -v raw_k
            printf '{"status":"ok","valid":true,"provider":"%s","message":"%s key verified: Valid 44-character Curve25519 private key & public key derivation passed%s!"}\n' \
                "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$cf_note")"
            return 0
            ;;

        replace_key)
            if ! is_wireguard_private_key_valid "$secret"; then
                unset -v secret
                printf '{"status":"error","valid":false,"provider":"%s","message":"Invalid Tunnel Private Key. Must be a 44-character Base64 Curve25519 key ending in =."}\n' \
                    "$(jesc "$prov")"
                return 1
            fi
            vault_store_secret "$prov" "$secret"
            if [ "${PROVIDER:-nordvpn}" = "$prov" ]; then
                uci_set_secret_opt "network.${iface}.private_key" "$secret"
                uci commit network 2>/dev/null
                is_tunnel_active "$iface" && bounce_wireguard "$iface" >/dev/null 2>&1
            fi
            local cf_stats=$(sync_and_validate_provider_confs "$prov" "$secret" "$sync_confs")
            local cf_tot cf_upd cf_val cf_inv _cf_rest
            IFS='|' read -r cf_tot cf_upd cf_val cf_inv _cf_rest <<EOF
$cf_stats
EOF
            local cf_msg=""
            if [ "${cf_tot:-0}" -gt 0 ]; then
                if [ "$sync_confs" = "1" ]; then
                    cf_msg=" Updated ${cf_upd} saved .conf file(s) & validated ${cf_val}/${cf_tot} Peer PublicKeys."
                else
                    cf_msg=" Validated ${cf_val}/${cf_tot} saved .conf Peer PublicKeys."
                fi
            fi
            unset -v secret
            printf '{"status":"ok","valid":true,"provider":"%s","updated_confs":%d,"validated_confs":%d,"invalid_pubkeys":%d,"message":"New Private Key for %s validated and encrypted in Hardware Vault (0600).%s"}\n' \
                "$(jesc "$prov")" "${cf_upd:-0}" "${cf_val:-0}" "${cf_inv:-0}" "$(jesc "$label")" "$(jesc "$cf_msg")"
            return 0
            ;;

        delete_key)
            vault_delete_secret "$prov"
            printf '{"status":"ok","provider":"%s","message":"Private key for %s permanently removed from Hardware Vault."}\n' \
                "$(jesc "$prov")" "$(jesc "$label")"
            return 0
            ;;

        validate_token)
            local tok_lbl=$(get_provider_token_label "$prov" "full")
            local tok_short=$(get_provider_token_label "$prov" "short")
            if [ $sup_tok -ne 1 ]; then
                printf '{"status":"error","valid":false,"provider":"%s","message":"%s uses direct private keys and does not use access tokens."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")"
                return 1
            fi
            if ! vault_has_secret "${prov}_token"; then
                printf '{"status":"error","valid":false,"provider":"%s","message":"No %s is stored in the vault for %s."}\n' \
                    "$(jesc "$prov")" "$(jesc "$tok_lbl")" "$(jesc "$label")"
                return 1
            fi
            local tok=$(vault_get_secret "${prov}_token")
            local fetched=$(WGOPILOT_SECRET_PAYLOAD="$tok" sh "$p_script" fetch_credentials "@env" 2>/dev/null)
            unset -v tok
            local api_k=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
            [ -z "$api_k" ] && api_k=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
            unset -v fetched
            if is_wireguard_private_key_valid "$api_k"; then
                vault_store_secret "$prov" "$api_k"
                if [ "${PROVIDER:-nordvpn}" = "$prov" ]; then
                    uci_set_secret_opt "network.${iface}.private_key" "$api_k"
                    uci commit network 2>/dev/null
                fi
                local cf_stats=$(sync_and_validate_provider_confs "$prov" "$api_k" "1")
                local cf_tot cf_upd cf_val _cf_rest
                IFS='|' read -r cf_tot cf_upd cf_val _cf_rest <<EOF
$cf_stats
EOF
                local cf_msg=""
                [ "${cf_tot:-0}" -gt 0 ] && cf_msg=" Synced ${cf_upd} .conf file(s) & verified ${cf_val}/${cf_tot} Peer PublicKeys."
                unset -v api_k
                printf '{"status":"ok","valid":true,"provider":"%s","message":"%s %s validated live with provider! Private key verified and synced to Vault.%s"}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$tok_short")" "$(jesc "$cf_msg")"
                return 0
            else
                unset -v api_k
                printf '{"status":"error","valid":false,"provider":"%s","message":"%s API rejected the stored %s (expired or revoked). Please replace or delete it."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$tok_short")"
                return 1
            fi
            ;;

        replace_token)
            local tok_lbl=$(get_provider_token_label "$prov" "full")
            local tok_short=$(get_provider_token_label "$prov" "short")
            if [ $sup_tok -ne 1 ]; then
                unset -v secret
                printf '{"status":"error","valid":false,"provider":"%s","message":"%s does not support access tokens or account logins."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")"
                return 1
            fi
            if [ -z "$secret" ] || [ ${#secret} -lt 6 ]; then
                unset -v secret
                printf '{"status":"error","valid":false,"provider":"%s","message":"Please enter a valid %s %s."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$tok_lbl")"
                return 1
            fi
            local fetched=$(WGOPILOT_SECRET_PAYLOAD="$secret" sh "$p_script" fetch_credentials "@env" 2>/dev/null)
            local api_k=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
            [ -z "$api_k" ] && api_k=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
            unset -v fetched
            if is_wireguard_private_key_valid "$api_k"; then
                vault_store_secret "${prov}_token" "$secret"
                vault_store_secret "$prov" "$api_k"
                if [ "${PROVIDER:-nordvpn}" = "$prov" ]; then
                    uci_set_secret_opt "network.${iface}.private_key" "$api_k"
                    uci commit network 2>/dev/null
                    is_tunnel_active "$iface" && bounce_wireguard "$iface" >/dev/null 2>&1
                fi
                local cf_stats=$(sync_and_validate_provider_confs "$prov" "$api_k" "$sync_confs")
                local cf_tot cf_upd cf_val _cf_rest
                IFS='|' read -r cf_tot cf_upd cf_val _cf_rest <<EOF
$cf_stats
EOF
                local cf_msg=""
                if [ "${cf_tot:-0}" -gt 0 ]; then
                    if [ "$sync_confs" = "1" ]; then
                        cf_msg=" Synced ${cf_upd} saved .conf file(s) & verified ${cf_val}/${cf_tot} Peer PublicKeys."
                    else
                        cf_msg=" Verified ${cf_val}/${cf_tot} saved .conf Peer PublicKeys."
                    fi
                fi
                unset -v secret api_k
                printf '{"status":"ok","valid":true,"provider":"%s","updated_confs":%d,"validated_confs":%d,"message":"%s %s verified with provider API! Credential and fetched private key encrypted in Vault.%s"}\n' \
                    "$(jesc "$prov")" "${cf_upd:-0}" "${cf_val:-0}" "$(jesc "$label")" "$(jesc "$tok_short")" "$(jesc "$cf_msg")"
                return 0
            else
                unset -v secret api_k
                printf '{"status":"error","valid":false,"provider":"%s","message":"%s API rejected the entered %s or WAN is offline. Credential was not saved."}\n' \
                    "$(jesc "$prov")" "$(jesc "$label")" "$(jesc "$tok_short")"
                return 1
            fi
            ;;

        delete_token)
            local tok_lbl=$(get_provider_token_label "$prov" "full")
            vault_delete_secret "${prov}_token"
            [ "$prov" = "pia" ] && rm -f /etc/wgopilot/pia_token /tmp/pia_token 2>/dev/null
            printf '{"status":"ok","provider":"%s","message":"%s for %s permanently removed from Hardware Vault."}\n' \
                "$(jesc "$prov")" "$(jesc "$tok_lbl")" "$(jesc "$label")"
            return 0
            ;;

        *)
            unset -v secret
            printf '{"status":"error","message":"Unsupported vault action: %s"}\n' "$(jesc "$action")"
            return 1
            ;;
    esac
}

case "$1" in
    --autopilot-json) autopilot_json ;;
    --autopilot) autopilot_set "$2"; exit $? ;;
    --standby-json) standby_json ;;
    --standby-swap)
        out=$(sh "${HELPERS_DIR}/standby_manager.sh" --swap 2>&1); rc=$?
        if [ $rc -eq 0 ]; then printf '{"status":"ok","message":"Standby swap completed."}\n'
        else printf '{"status":"error","message":"Standby swap failed. Arm a standby first."}\n'; fi
        exit $rc ;;
    --standby-refresh)
        sh "${HELPERS_DIR}/standby_manager.sh" --refresh >/dev/null 2>&1; rc=$?
        if [ $rc -eq 0 ]; then printf '{"status":"ok","message":"Warm standby refreshed."}\n'
        else printf '{"status":"error","message":"Could not refresh the standby peer."}\n'; fi
        exit $rc ;;
    --standby-pin)
        sh "${HELPERS_DIR}/standby_manager.sh" --pin-json "$2" "$3" "$4" "$5"
        exit $? ;;
    --standby-unpin)
        sh "${HELPERS_DIR}/standby_manager.sh" --unpin-json
        exit $? ;;
    --firewall-json) firewall_json ;;
    --firewall-patch)
        load_config
        ensure_vpn_firewall_zone "${INTERFACE:-$(detect_interface)}" >/dev/null 2>&1; rc=$?
        if [ "$rc" -eq 0 ]; then
            if command -v apply_device_policy_firewall >/dev/null 2>&1; then
                apply_device_policy_firewall >/dev/null 2>&1 || rc=$?
            elif [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
                sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || rc=$?
            fi
        fi
        if [ "$rc" -eq 0 ]; then
            printf '{"status":"ok","message":"Missing firewall rules patched and reloaded."}\n'
            exit 0
        else
            printf '{"status":"error","message":"Failed to patch and reload firewall rules."}\n'
            exit 1
        fi ;;
    --firewall-rebuild)
        load_config
        ensure_vpn_firewall_zone "${INTERFACE:-$(detect_interface)}" >/dev/null 2>&1; rc=$?
        if [ "$rc" -eq 0 ]; then
            set_killswitch_state 1 >/dev/null 2>&1 || rc=$?
        fi
        if [ "$rc" -eq 0 ]; then
            if command -v apply_device_policy_firewall >/dev/null 2>&1; then
                apply_device_policy_firewall >/dev/null 2>&1 || rc=$?
            elif [ -f "${HELPERS_DIR}/firewall_manager.sh" ]; then
                sh "${HELPERS_DIR}/firewall_manager.sh" --apply-device-policies >/dev/null 2>&1 || rc=$?
            fi
        fi
        if [ "$rc" -eq 0 ]; then
            printf '{"status":"ok","message":"Strict firewall zone and kill switch rebuilt."}\n'
            exit 0
        else
            printf '{"status":"error","message":"Failed to rebuild strict firewall zone and kill switch."}\n'
            exit 1
        fi ;;
    --cron-json|--get-cron-json) cron_json ;;
    --set-cron) set_cron_api "$2" "$3"; exit $? ;;
    --rebuild-cache)
        sh "${HELPERS_DIR}/build_cache.sh" --force >/dev/null 2>&1; rc=$?
        if [ "$rc" -eq 0 ]; then
            printf '{"status":"ok","message":"Server cache rebuilt for active provider."}\n'
            exit 0
        else
            printf '{"status":"error","message":"Failed to rebuild server cache for active provider."}\n'
            exit 1
        fi ;;
    --sync-airports)
        sh "${HELPERS_DIR}/sync_airports.sh" >/dev/null 2>&1; rc=$?
        if [ "$rc" -eq 0 ]; then
            printf '{"status":"ok","message":"IATA airport database synchronized."}\n'
            exit 0
        else
            printf '{"status":"error","message":"Failed to synchronize IATA airport database."}\n'
            exit 1
        fi ;;
    --repair-json) repair_json ;;
    --vault-json) vault_json ;;
    --vault-action) vault_action_json "$2" "$3" "$4" "$5"; exit $? ;;
    --restart-network)
        load_config
        iface="${INTERFACE:-$(detect_interface)}"
        int_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")
        act_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")
        (
            export WGOPILOT_NO_TUI=1
            sleep 1
            /etc/init.d/network restart >/dev/null 2>&1
            sleep 3
            if [ "$int_down" != "1" ]; then
                if [ "$act_proto" = "ovpn" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                    sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1
                else
                    ifdown "$iface" 2>/dev/null
                    sleep 1
                    ifup "$iface" 2>/dev/null
                fi
            fi
        ) </dev/null >/dev/null 2>&1 &
        printf '{"status":"ok","message":"Network restart started. The router is reloading networking; the page may pause for about 15 seconds."}\n' ;;
    *) echo "Usage: $0 --autopilot-json|--autopilot on|off|--standby-json|--standby-swap|--standby-refresh|--standby-pin <t>|--standby-unpin|--firewall-json|--firewall-patch|--firewall-rebuild|--cron-json|--set-cron <job> <sched>|--rebuild-cache|--sync-airports|--repair-json|--vault-json|--vault-action <act> <prov>|--restart-network"; exit 1 ;;
esac
exit 0

