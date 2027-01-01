#!/bin/sh
# ==============================================================================
# Helper: WGOPilot™ On-Demand OpenVPN® Engine & Stealth TCP :443 Adapter
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
# Zero-bloat on-demand package manager, .ovpn sanitizer, AES-256 hardware vault
# credential injector, and Autopilot TCP :443 Stealth Fallback controller.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
type get_hardware_key >/dev/null 2>&1 || { [ -f "${HELPERS_DIR}/vault.sh" ] && . "${HELPERS_DIR}/vault.sh"; }

OVPN_BASE_DIR="/etc/wgopilot/ovpn_config"
OVPN_PID_FILE="/tmp/wgopilot_ovpn.pid"
OVPN_LOG_FILE="/tmp/wgopilot_ovpn.log"
OVPN_RUN_CONF="/tmp/wgopilot_ovpn_run.ovpn"
OVPN_AUTH_FILE="/tmp/wgopilot_ovpn_auth"
OVPN_IFACE="tun_ovpn"
_OVPN_OWN_AUTH=0
_OVPN_OWN_LOCK=0

trap '[ -t 0 ] && stty echo 2>/dev/null || true; [ "${_OVPN_OWN_AUTH:-0}" = "1" ] && { shred_file "$OVPN_AUTH_FILE" 2>/dev/null || rm -f "$OVPN_AUTH_FILE" 2>/dev/null; }; [ "${_OVPN_OWN_LOCK:-0}" = "1" ] && { type release_wgopilot_lock >/dev/null 2>&1 && release_wgopilot_lock || rm -rf "${LOCKFILE:-/tmp/wgopilot.lock}.d" "${LOCKFILE:-/tmp/wgopilot.lock}" 2>/dev/null; }; rm -f "/tmp/wgopilot_seed_ovpn.$$.ovpn" 2>/dev/null' EXIT INT TERM HUP

_ovpn_acquire_lock() {
    local _reason="${1:-ovpn}"
    local _lf="${LOCKFILE:-/tmp/wgopilot.lock}"
    if type is_wgopilot_lock_held_by_lineage >/dev/null 2>&1 && is_wgopilot_lock_held_by_lineage; then
        return 0
    fi
    if type acquire_wgopilot_lock >/dev/null 2>&1; then
        if acquire_wgopilot_lock "$_reason" 5; then
            _OVPN_OWN_LOCK=1
            return 0
        fi
        return 1
    fi
    local _w=0
    while [ $_w -lt 5 ]; do
        if mkdir "${_lf}.d" 2>/dev/null; then
            printf '%s\n' "$$" > "${_lf}.d/pid" 2>/dev/null
            printf '%s\n' "$$" > "$_lf" 2>/dev/null
            _OVPN_OWN_LOCK=1
            return 0
        fi
        sleep 1
        _w=$((_w + 1))
    done
    return 1
}

_ovpn_release_lock() {
    local _owned="${1:-0}"
    [ "$_owned" = "1" ] || return 0
    local _lf="${LOCKFILE:-/tmp/wgopilot.lock}"
    if type release_wgopilot_lock >/dev/null 2>&1; then
        release_wgopilot_lock
    else
        rm -rf "${_lf}.d" "$_lf" 2>/dev/null
    fi
    _OVPN_OWN_LOCK=0
}

ensure_ovpn_dirs() {
    local p
    for p in $(list_available_providers) custom; do
        mkdir -p "${OVPN_BASE_DIR}/${p}" 2>/dev/null
    done
}

is_ovpn_installed() {
    command -v openvpn >/dev/null 2>&1
}

get_ovpn_flash_free_mb() {
    local free_kb=$({ df -kP /overlay 2>/dev/null || df -kP / 2>/dev/null || df -k /overlay 2>/dev/null || df -k / 2>/dev/null; } | awk 'NR > 1 && NF >= 4 && $(NF-2) ~ /^[0-9]+$/ { a = $(NF-2) } END { print a }' | tr -dc '0-9')
    free_kb=${free_kb:-0}
    echo $(( (free_kb + 512) / 1024 ))
}

ensure_ovpn_firewall_binding() {
    local vz_sec=""
    if ! vz_sec=$(detect_vpn_firewall_zone_section 2>/dev/null) || [ -z "$vz_sec" ]; then
        command -v ensure_vpn_firewall_zone >/dev/null 2>&1 && ensure_vpn_firewall_zone "${INTERFACE:-wgopilot}" >/dev/null 2>&1 || true
        vz_sec=$(detect_vpn_firewall_zone_section 2>/dev/null || echo "wgopilot")
    fi
    local dev_list=$(uci -q get firewall.${vz_sec}.device 2>/dev/null)
    local net_list=$(uci -q get firewall.${vz_sec}.network 2>/dev/null)
    local fw_changed=0

    # Ensure UCI network interface section exists for OpenWrt 21.02 fw3 interface binding
    if [ "$(uci -q get network.tun_ovpn)" != "interface" ]; then
        uci set network.tun_ovpn=interface 2>/dev/null
        uci set network.tun_ovpn.proto='none' 2>/dev/null
        uci set network.tun_ovpn.device="${OVPN_IFACE}" 2>/dev/null
        uci_commit_if_changed network
    fi

    if ! echo " $dev_list " | grep -q " ${OVPN_IFACE} "; then
        uci -q add_list firewall.${vz_sec}.device="${OVPN_IFACE}" 2>/dev/null
        fw_changed=1
    fi
    if ! echo " $net_list " | grep -q " tun_ovpn "; then
        uci -q add_list firewall.${vz_sec}.network="tun_ovpn" 2>/dev/null
        fw_changed=1
    fi
    if [ "$fw_changed" -eq 1 ]; then
        commit_firewall >/dev/null 2>&1
    fi
}

ovpn_has_credentials() {
    local prov=$(printf '%s' "${1:-${PROVIDER:-nordvpn}}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    vault_has_secret "ovpn_${prov}_user" && vault_has_secret "ovpn_${prov}_pass"
}

ovpn_save_credentials() {
    local prov=$(printf '%s' "${1:-${PROVIDER:-nordvpn}}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    local user="$2"
    local pass="$3"
    if [ "$pass" = "@env" ] && [ -n "$WGOPILOT_SECRET_PAYLOAD" ]; then
        pass="$WGOPILOT_SECRET_PAYLOAD"
        unset -v WGOPILOT_SECRET_PAYLOAD
    fi
    if [ -z "$user" ] || [ -z "$pass" ]; then
        printf '{"status":"error","message":"Both OpenVPN Service Username and Password are required."}\n'
        return 1
    fi
    vault_store_secret "ovpn_${prov}_user" "$user"
    vault_store_secret "ovpn_${prov}_pass" "$pass"
    unset -v user pass
    printf '{"status":"ok","provider":"%s","message":"OpenVPN Service Credentials encrypted and sealed in Hardware Vault."}\n' "$(jesc "$prov")"
    return 0
}

ovpn_delete_credentials() {
    local prov=$(printf '%s' "${1:-${PROVIDER:-nordvpn}}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    vault_delete_secret "ovpn_${prov}_user"
    vault_delete_secret "ovpn_${prov}_pass"
    shred_file "$OVPN_AUTH_FILE"
    printf '{"status":"ok","provider":"%s","message":"OpenVPN Service Credentials erased from Hardware Vault."}\n' "$(jesc "$prov")"
    return 0
}

ovpn_manage_pkg() {
    local action="$1"
    local purge_data=0
    case "${2:-0}" in
        1|true|yes|--remove-data|remove-data) purge_data=1 ;;
    esac
    if [ "$action" = "install" ]; then
        if is_ovpn_installed; then
            printf '{"status":"ok","installed":true,"message":"OpenVPN engine is already installed."}\n'
            return 0
        fi
        local free_mb=$(get_ovpn_flash_free_mb)
        if [ "${free_mb:-0}" -lt 3 ]; then
            printf '{"status":"error","message":"Insufficient router flash storage (%s MB free, 3 MB minimum required for openvpn-openssl)."}\n' "$free_mb"
            return 1
        fi
        pkg_update
        pkg_install openvpn-openssl kmod-tun || pkg_install openvpn-mbedtls kmod-tun
        if is_ovpn_installed; then
            # Disable stock /etc/init.d/openvpn auto-start so WGOPilot manages tun_ovpn cleanly
            [ -x /etc/init.d/openvpn ] && /etc/init.d/openvpn disable >/dev/null 2>&1 || true
            printf '{"status":"ok","installed":true,"message":"OpenVPN Engine (openvpn + kmod-tun) installed successfully!"}\n'
            return 0
        else
            printf '{"status":"error","message":"Package installation failed: %s"}\n' "$(jesc "$(get_last_pkg_error_reason)")"
            return 1
        fi
    elif [ "$action" = "remove" ]; then
        ovpn_down >/dev/null 2>&1
        if [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ] || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
            sh "${HELPERS_DIR}/server_manager.sh" --stop-ovpn-server >/dev/null 2>&1 || true
        fi
        pkg_remove openvpn-openssl openvpn-mbedtls openvpn-wolfssl || true
        if ! is_ovpn_installed; then
            if [ "$purge_data" -eq 1 ]; then
                if [ -d "$OVPN_BASE_DIR" ]; then
                    find "$OVPN_BASE_DIR" -type f -name '*.ovpn' 2>/dev/null | while IFS= read -r _opf; do
                        [ -n "$_opf" ] && rm -f "$_opf" 2>/dev/null || true
                    done
                fi
                set_config_value "OVPN_ACTIVE_PROFILE" ""
                set_config_value "ACTIVE_OVPN_PROFILE" ""
                local _vd _vbd _vf _vb _vn _vdir
                _vd="${VAULT_DIR:-${DIR_VAULT:-/etc/wgopilot/vault}}"
                _vbd="${VAULT_BACKUP_DIR:-${_vd}/.backup}"
                for _vdir in "$_vd" "$_vbd"; do
                    [ -d "$_vdir" ] || continue
                    for _vf in "$_vdir"/ovpn_*_user.* "$_vdir"/ovpn_*_pass.*; do
                        [ -f "$_vf" ] || continue
                        _vb=$(basename "$_vf")
                        _vn="${_vb%.*}"
                        if [ -n "$_vn" ] && command -v vault_delete_secret >/dev/null 2>&1; then
                            vault_delete_secret "$_vn" >/dev/null 2>&1 || true
                        else
                            rm -f "$_vf" 2>/dev/null || true
                        fi
                    done
                done
                printf '{"status":"ok","installed":false,"cleaned_data":true,"message":"OpenVPN packages removed, router flash space reclaimed, and .ovpn profiles and Vault credentials were removed."}\n'
            else
                printf '{"status":"ok","installed":false,"cleaned_data":false,"message":"OpenVPN packages removed and router flash space reclaimed. Your .ovpn profiles and Vault credentials were preserved."}\n'
            fi
            return 0
        else
            printf '{"status":"error","message":"Could not remove OpenVPN package."}\n'
            return 1
        fi
    fi
    printf '{"status":"error","message":"Invalid package action."}\n'
    return 1
}

_ovpn_sanitize_profile() {
    local _src="$1" _dst="$2"
    [ -f "$_src" ] || return 1
    awk '
        BEGIN { has_dev=0; has_devtype=0; has_dc=0; in_cred="" }
        {
            sub(/\r$/, "")
            line = $0
            lead = line
            sub(/^[ \t]+/, "", lead)
            if (lead == "") { print line; next }
            lead_lc = tolower(lead)
            if (in_cred != "") {
                t_chk = lead_lc
                sub(/[ \t]+$/, "", t_chk)
                if (t_chk == "</" in_cred ">") in_cred = ""
                print line
                next
            }
            c0 = substr(lead, 1, 1)
            if (c0 == "#" || c0 == ";") { print line; next }
            if (lead_lc ~ /^<\/?[a-z0-9_-]+>[ \t]*$/) {
                t_chk = lead_lc
                sub(/[ \t]+$/, "", t_chk)
                if (t_chk == "<auth-user-pass>" || t_chk == "<http-proxy-user-pass>") {
                    in_cred = substr(t_chk, 2, length(t_chk) - 2)
                }
                print line
                next
            }
            lc = lead_lc
            sub(/^--/, "", lc)
            l0 = substr(lc, 1, 1)
            if (l0 == "\"" || l0 == "\047") next
            tok = lc
            sub(/[ \t].*$/, "", tok)
            if (index(tok, "\\") > 0 || index(tok, "\f") > 0 || index(tok, "\v") > 0 || index(tok, "\r") > 0 || tok ~ /[\001-\037\177]/) next
        }
        lc ~ /^(block-outside-dns|register-dns|ip-win32|route-method|service|comp-lzo|fast-io)([ \t]|$)/ { next }
        lc ~ /^(script-security|up|down|route-up|route-pre-down|ipchange|tls-verify|auth-user-pass-verify|client-connect|client-disconnect|learn-address|plugin|setenv|setenv-safe|cd|chroot|config|management|up-restart|down-pre|iproute|dns-updown|pkcs11-providers|engine|tls-export-cert|status|log|log-append|ifconfig-pool-persist|writepid|daemon|askpass|http-proxy-user-pass|replay-persist)([ \t]|$)/ { next }
        lc ~ /^auth-user-pass[ \t]+[^ \t]/ { print "auth-user-pass"; next }
        lc ~ /^(http-proxy|socks-proxy)[ \t]+/ {
            if (index(lead, "\f") > 0 || index(lead, "\v") > 0 || index(lead, "\r") > 0 || lead ~ /[\001-\010\013-\037\177]/) next
            n = split(lead, pt, /[ \t]+/)
            if (n > 3) { print pt[1] " " pt[2] " " pt[3]; next }
        }
        lc ~ /^dev[ \t]+/ { print "dev tun_ovpn"; has_dev=1; next }
        lc ~ /^dev-type[ \t]+/ { print "dev-type tun"; has_devtype=1; next }
        lc ~ /^data-ciphers[ \t]+/ { has_dc=1 }
        { print line }
        END {
            if (!has_dev) print "dev tun_ovpn"
            if (!has_devtype) print "dev-type tun"
            if (!has_dc) print "data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC"
        }
    ' "$_src" > "$_dst" 2>/dev/null && [ -s "$_dst" ]
}

ovpn_import_profile() {
    local raw_name="$1"
    local prov=$(printf '%s' "${2:-${PROVIDER:-custom}}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    local src_file="$3"
    ensure_ovpn_dirs
    local clean_name=$(printf '%s' "$raw_name" | tr -cd 'a-zA-Z0-9._-')
    clean_name="${clean_name%.ovpn}"
    clean_name="${clean_name%.conf}"
    [ -z "$clean_name" ] && clean_name="profile_$(date +%s)"
    local target="${OVPN_BASE_DIR}/${prov}/${clean_name}.ovpn"

    if [ ! -f "$src_file" ]; then
        printf '{"status":"error","message":"Source .ovpn file not found."}\n'
        return 1
    fi
    local _src_u=$(umask)
    umask 077
    local _src_tmp="/tmp/wgopilot_ovpn_import.$$.ovpn"
    if ! strip_utf8_bom "$src_file" "$_src_tmp"; then
        rm -f "$_src_tmp" 2>/dev/null
        umask "$_src_u"
        printf '{"status":"error","message":"Failed to read source .ovpn file."}\n'
        return 1
    fi
    umask "$_src_u"
    if ! grep -qiE '^(remote |<ca>|client|dev )' "$_src_tmp" 2>/dev/null; then
        rm -f "$_src_tmp" 2>/dev/null
        printf '{"status":"error","message":"Invalid .ovpn file: missing remote/client/dev directives."}\n'
        return 1
    fi
    if ! validate_vpn_profile_file "$_src_tmp" 1; then
        rm -f "$_src_tmp" 2>/dev/null
        printf '{"status":"error","message":"%s"}\n' "$(jesc "${VPN_PROFILE_ERR:-Invalid .ovpn profile}")"
        return 1
    fi

    # Sanitize OpenWrt-incompatible AND dangerous arbitrary-command directives & bind to tun_ovpn (with OpenVPN 2.6/2.7 data-ciphers compatibility)
    local _old_u=$(umask)
    umask 077
    local _ov_tmp="${target}.tmp.$$"
    if _ovpn_sanitize_profile "$_src_tmp" "$_ov_tmp"; then
        rm -f "$_src_tmp" 2>/dev/null
        chmod 600 "$_ov_tmp" 2>/dev/null
        if ! mv -f "$_ov_tmp" "$target" 2>/dev/null; then
            rm -f "$_ov_tmp" 2>/dev/null
            umask "$_old_u"
            printf '{"status":"error","message":"Failed to write OpenVPN profile %s."}\n' "$(jesc "$clean_name")"
            return 1
        fi
    else
        rm -f "$_src_tmp" "$_ov_tmp" 2>/dev/null
        umask "$_old_u"
        printf '{"status":"error","message":"Failed to sanitize OpenVPN profile %s."}\n' "$(jesc "$clean_name")"
        return 1
    fi
    chmod 600 "$target" 2>/dev/null
    umask "$_old_u"
    local _cur_ovpn_prof=$(get_config_value "OVPN_ACTIVE_PROFILE" "")
    if [ -z "$_cur_ovpn_prof" ] || [ "$_cur_ovpn_prof" = "None" ] || [ "$_cur_ovpn_prof" = "none" ]; then
        set_config_value "OVPN_ACTIVE_PROFILE" "${clean_name}.ovpn"
    fi
    printf '{"status":"ok","filename":"%s.ovpn","provider":"%s","message":"Imported & sanitized %s.ovpn for OpenWrt (bound to tun_ovpn)."}\n' "$(jesc "$clean_name")" "$(jesc "$prov")" "$(jesc "$clean_name")"
    return 0
}

ovpn_delete_profile() {
    local fname=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9._-')
    [ -z "$fname" ] && { printf '{"status":"error","message":"Missing filename"}\n'; return 1; }
    local found=$(find "$OVPN_BASE_DIR" -type f -name "$fname" 2>/dev/null | head -n1)
    if [ -z "$found" ]; then
        case "$fname" in
            *.ovpn) ;;
            *) found=$(find "$OVPN_BASE_DIR" -type f -name "${fname}.ovpn" 2>/dev/null | head -n1) ;;
        esac
    fi
    if [ -n "$found" ] && [ -f "$found" ]; then
        local del_name=$(basename "$found")
        rm -f "$found"
        printf '{"status":"ok","filename":"%s","message":"Deleted %s"}\n' "$(jesc "$del_name")" "$(jesc "$del_name")"
        return 0
    fi
    printf '{"status":"error","message":"Profile not found"}\n'
    return 1
}

_ovpn_find_profile_for_proto() {
    local _dir="$1" _proto="${2:-}" _found="" _cand=""
    [ -d "$_dir" ] || return 1
    case "$_proto" in
        openvpn_udp|udp)
            _found=$(find "$_dir" -type f -name "*.udp*.ovpn" 2>/dev/null | sort | head -n1)
            if [ -z "$_found" ]; then
                while IFS= read -r _cand; do
                    [ -z "$_cand" ] && continue
                    case "$(basename "$_cand")" in *.tcp*.ovpn) continue ;; esac
                    if grep -qiE '^[[:space:]]*proto[[:space:]]+udp' "$_cand" 2>/dev/null; then
                        _found="$_cand"
                        break
                    fi
                done <<EOF
$(find "$_dir" -type f -name "*.ovpn" 2>/dev/null | sort)
EOF
            fi
            ;;
        openvpn_tcp|tcp)
            _found=$(find "$_dir" -type f -name "*.tcp*.ovpn" 2>/dev/null | sort | head -n1)
            if [ -z "$_found" ]; then
                while IFS= read -r _cand; do
                    [ -z "$_cand" ] && continue
                    case "$(basename "$_cand")" in *.udp*.ovpn) continue ;; esac
                    if grep -qiE '^[[:space:]]*proto[[:space:]]+tcp' "$_cand" 2>/dev/null; then
                        _found="$_cand"
                        break
                    fi
                done <<EOF
$(find "$_dir" -type f -name "*.ovpn" 2>/dev/null | sort)
EOF
            fi
            ;;
    esac
    [ -z "$_found" ] && _found=$(find "$_dir" -type f -name "*.ovpn" 2>/dev/null | sort | head -n1)
    [ -n "$_found" ] && printf '%s\n' "$_found"
}

ovpn_up() {
    local _my_ovpn_lock=0
    if [ "$_OVPN_OWN_LOCK" != "1" ]; then
        if ! _ovpn_acquire_lock "ovpn_up"; then
            printf '{"status":"error","message":"Another WGOPilot operation is currently in progress. Please retry in a moment."}\n'
            return 1
        fi
        [ "$_OVPN_OWN_LOCK" = "1" ] && _my_ovpn_lock=1
    fi
    load_config
    ensure_ovpn_dirs
    if ! is_ovpn_installed; then
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"OpenVPN Engine is not installed yet. Click Install OpenVPN Engine first."}\n'
        return 1
    fi

    local req_prof="$1"
    local _explicit_proto=0
    local req_proto=""
    if [ -n "$2" ]; then
        _explicit_proto=1
        req_proto="$2"
        case "$req_proto" in
            openvpn_udp|openvpn_tcp) ;;
            udp) req_proto="openvpn_udp" ;;
            tcp|tcp443|443) req_proto="openvpn_tcp" ;;
            *) req_proto="openvpn_udp" ;;
        esac
    else
        req_proto=$(get_config_value "TUNNEL_PROTOCOL" "openvpn_udp")
        case "$req_proto" in
            openvpn_udp|openvpn_tcp) ;;
            udp) req_proto="openvpn_udp" ;;
            tcp|tcp443|443) req_proto="openvpn_tcp" ;;
            *) req_proto="openvpn_udp" ;;
        esac
    fi
    local _explicit_prof=0
    [ -n "$req_prof" ] && _explicit_prof=1
    [ -z "$req_prof" ] && req_prof=$(get_config_value "OVPN_ACTIVE_PROFILE" "")

    local prof_path=""
    local _base_real=""
    _base_real=$(cd -P "$OVPN_BASE_DIR" 2>/dev/null && pwd -P)
    [ -z "$_base_real" ] && _base_real="$OVPN_BASE_DIR"
    if [ -n "$req_prof" ]; then
        if [ -f "$req_prof" ] && [ ! -L "$req_prof" ]; then
            local _rp_dir_real=""
            _rp_dir_real=$(cd -P "$(dirname "$req_prof")" 2>/dev/null && pwd -P)
            case "$_rp_dir_real" in
                "$_base_real"|"${_base_real}/"*) prof_path="${_rp_dir_real}/$(basename "$req_prof")" ;;
            esac
        fi
        if [ -z "$prof_path" ]; then
            local _rp_bn=$(basename "$req_prof")
            if [ -n "${PROVIDER:-}" ] && [ -d "${OVPN_BASE_DIR}/${PROVIDER}" ]; then
                prof_path=$(find "${OVPN_BASE_DIR}/${PROVIDER}" -type f -name "$_rp_bn" 2>/dev/null | head -n1)
            fi
            [ -z "$prof_path" ] && prof_path=$(find "$OVPN_BASE_DIR" -type f -name "$_rp_bn" 2>/dev/null | head -n1)
        fi
    fi
    if [ "$_explicit_prof" -eq 0 ] && [ -n "$prof_path" ]; then
        local _rp_bn_chk
        _rp_bn_chk=$(basename "$prof_path")
        case "${req_proto}:${_rp_bn_chk}" in
            openvpn_udp:*.tcp*.ovpn|openvpn_tcp:*.udp*.ovpn)
                local _proto_pref=""
                if [ -n "${PROVIDER:-}" ] && [ -d "${OVPN_BASE_DIR}/${PROVIDER}" ]; then
                    _proto_pref=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${PROVIDER}" "$req_proto")
                fi
                [ -z "$_proto_pref" ] && _proto_pref=$(_ovpn_find_profile_for_proto "$OVPN_BASE_DIR" "$req_proto")
                [ -n "$_proto_pref" ] && prof_path="$_proto_pref"
                ;;
        esac
    fi
    if [ -z "$prof_path" ] || [ ! -f "$prof_path" ]; then
        if [ -n "${PROVIDER:-}" ] && [ -d "${OVPN_BASE_DIR}/${PROVIDER}" ]; then
            prof_path=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${PROVIDER}" "$req_proto")
        fi
    fi
    if [ -z "$prof_path" ] || [ ! -f "$prof_path" ]; then
        prof_path=$(_ovpn_find_profile_for_proto "$OVPN_BASE_DIR" "$req_proto")
    fi
    if [ -z "$prof_path" ] || [ ! -f "$prof_path" ]; then
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"No .ovpn profile found in /etc/wgopilot/ovpn_config/. Import an .ovpn file first."}\n'
        return 1
    fi

    local prof_name=$(basename "$prof_path")
    local prof_prov=$(basename "$(dirname "$prof_path")")

    if [ "$_explicit_proto" -eq 0 ]; then
        if grep -qiE '^[[:space:]]*proto[[:space:]]+tcp' "$prof_path" 2>/dev/null || \
           grep -qiE '^[[:space:]]*remote[[:space:]]+[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+tcp' "$prof_path" 2>/dev/null; then
            req_proto="openvpn_tcp"
        else
            req_proto="openvpn_udp"
        fi
    fi

    if ! validate_vpn_profile_file "$prof_path" 1; then
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"%s"}\n' "$(jesc "${VPN_PROFILE_ERR:-Invalid .ovpn profile}")"
        return 1
    fi

    # Pre-validate Hardware Vault auth-user-pass BEFORE tearing down any active WireGuard tunnel
    local u_val="" p_val="" _needs_ovpn_auth=0
    if awk '{sub(/\r$/,""); l=tolower($0); sub(/^[ \t]+/,"",l); if (l == "<auth-user-pass>") { has_inline=1 } else { sub(/^--/,"",l); if (l ~ /^auth-user-pass([ \t]|$)/) has_aup=1 }} END { exit (has_aup && !has_inline) ? 0 : 1 }' "$prof_path" 2>/dev/null; then
        _needs_ovpn_auth=1
        u_val=$(vault_get_secret "ovpn_${prof_prov}_user")
        p_val=$(vault_get_secret "ovpn_${prof_prov}_pass")
        if [ -z "$u_val" ] || [ -z "$p_val" ]; then
            local eff_p="${PROVIDER:-nordvpn}"
            u_val=$(vault_get_secret "ovpn_${eff_p}_user")
            p_val=$(vault_get_secret "ovpn_${eff_p}_pass")
        fi
        if [ -z "$u_val" ] || [ -z "$p_val" ]; then
            _ovpn_release_lock "$_my_ovpn_lock"
            printf '{"status":"error","message":"Profile %s requires OpenVPN Service Credentials (Username & Password) in the Hardware Vault."}\n' "$(jesc "$prof_name")"
            return 1
        fi
    fi

    # Ensure Kill Switch is sealed BEFORE bringing down WireGuard or starting OpenVPN
    if [ "$(get_config_value "KILL_SWITCH" "1")" = "1" ]; then
        set_killswitch_state 1 >/dev/null 2>&1
    fi
    enforce_no_isp_peerdns 1 >/dev/null 2>&1
    apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
    apply_ks_conntrack_guard >/dev/null 2>&1

    # Stop existing OpenVPN daemon or WireGuard interface cleanly (recording active WG or OVPN state for rollback)
    local wg_if="${INTERFACE:-wgopilot}"
    local _was_wg_active=0 _was_ovpn_active=0 _prev_ovpn_prof="" _prev_ovpn_proto=""
    local _ovpn_gen="$(date +%s).$$"
    local _active_travel_peer=""
    if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        _active_travel_peer=$(sh "${HELPERS_DIR}/server_manager.sh" --detect-admin-peer 2>/dev/null || true)
    fi
    if [ -d "/sys/class/net/${wg_if}" ] && ip -4 addr show dev "$wg_if" 2>/dev/null | grep -q 'inet '; then
        _was_wg_active=1
        local _act_sess="${SESSION_FILE:-/tmp/wgopilot_session}"
        local _pst_sess="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"
        local _bak_u=$(umask)
        umask 077
        if [ -f "$_act_sess" ]; then
            cp -f "$_act_sess" /tmp/wgopilot_wg_session.bak 2>/dev/null || true
            cp -f "$_act_sess" /tmp/wgopilot_pre_ovpn_session 2>/dev/null || true
            chmod 600 /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session 2>/dev/null || true
        fi
        if [ -f "$_pst_sess" ]; then
            cp -f "$_pst_sess" /tmp/wgopilot_wg_persist_session.bak 2>/dev/null || true
            chmod 600 /tmp/wgopilot_wg_persist_session.bak 2>/dev/null || true
        fi
        umask "$_bak_u"
    elif is_ovpn_active; then
        _was_ovpn_active=1
        _prev_ovpn_prof=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
        _prev_ovpn_proto=$(get_active_session_var "ACTIVE_PROTOCOL" "")
        local _cur_ov_sess="${SESSION_FILE:-/tmp/wgopilot_session}"
        if [ -f "$_cur_ov_sess" ] && [ "${_OVPN_NO_ROLLBACK:-0}" != "1" ]; then
            local _ovb_u=$(umask)
            umask 077
            cp -f "$_cur_ov_sess" /tmp/wgopilot_prev_ovpn_session.bak 2>/dev/null || true
            chmod 600 /tmp/wgopilot_prev_ovpn_session.bak 2>/dev/null || true
            umask "$_ovb_u"
        fi
    fi
    printf '%s\n' "$_ovpn_gen" > /tmp/wgopilot_ovpn_gen 2>/dev/null || true
    _OVPN_KEEP_WG_BAK=1 _OVPN_SKIP_SESSION_RESTORE=1 _OVPN_KEEP_GEN=1 ovpn_down "pre_up" >/dev/null 2>&1
    ifdown "$wg_if" >/dev/null 2>&1 || true
    ip link set "$wg_if" down >/dev/null 2>&1 || true
    if [ -n "$(uci -q get "network.${wg_if}" 2>/dev/null)" ]; then
        uci -q set "network.${wg_if}.disabled=1" 2>/dev/null || true
        uci_commit_if_changed network >/dev/null 2>&1 || true
    fi

    # Ensure Priority 988/991 Table 100 Source-Port Pinning is active BEFORE OpenVPN pushes 0.0.0.0/1 (def1)
    if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
        sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
    fi

    ensure_ovpn_firewall_binding

    # Prepare runtime .ovpn config with mandatory re-sanitization + optional Stealth TCP :443 or UDP :1194 override (0600 from creation)
    local _run_u=$(umask)
    umask 077
    local _san_tmp="${OVPN_RUN_CONF}.san.$$"
    if ! _ovpn_sanitize_profile "$prof_path" "$_san_tmp"; then
        rm -f "$_san_tmp" 2>/dev/null
        umask "$_run_u"
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"Failed to sanitize OpenVPN runtime profile."}\n'
        return 1
    fi
    if [ "$_explicit_proto" -eq 1 ] && [ "$req_proto" = "openvpn_tcp" ]; then
        local _is_udp_prof=0
        grep -qE '^[ \t]*proto[ \t]+udp' "$_san_tmp" 2>/dev/null && _is_udp_prof=1
        awk -v is_udp="$_is_udp_prof" '
            /^[ \t]*proto[ \t]+/ { print "proto tcp-client"; has_proto=1; next }
            /^[ \t]*remote[ \t]+/ {
                if ($2 != "") {
                    p = $3
                    if (p == "" || p == "1194" || is_udp == 1) p = "443"
                    if ($4 ~ /^tcp/ || $4 ~ /^udp/) {
                        print $1, $2, p, "tcp-client"
                    } else {
                        print $1, $2, p
                    }
                } else {
                    print
                }
                next
            }
            /^[ \t]*explicit-exit-notify/ { next }
            { print }
            END { if (!has_proto) print "proto tcp-client" }
        ' "$_san_tmp" > "$OVPN_RUN_CONF"
    elif [ "$_explicit_proto" -eq 1 ] && [ "$req_proto" = "openvpn_udp" ]; then
        local _is_tcp_prof=0
        grep -qE '^[ \t]*proto[ \t]+tcp' "$_san_tmp" 2>/dev/null && _is_tcp_prof=1
        awk -v is_tcp="$_is_tcp_prof" '
            /^[ \t]*proto[ \t]+tcp/ { print "proto udp"; next }
            /^[ \t]*remote[ \t]+/ {
                if (is_tcp == 1 && $3 == "443") {
                    $3 = "1194"
                    if ($4 ~ /^tcp/) $4 = "udp"
                }
                print
                next
            }
            { print }
        ' "$_san_tmp" > "$OVPN_RUN_CONF"
    else
        cp "$_san_tmp" "$OVPN_RUN_CONF"
    fi
    rm -f "$_san_tmp" 2>/dev/null
    chmod 600 "$OVPN_RUN_CONF" 2>/dev/null

    # Inject pre-validated Hardware Vault auth-user-pass if required
    if [ "$_needs_ovpn_auth" = "1" ] && [ -n "$u_val" ] && [ -n "$p_val" ]; then
        _OVPN_OWN_AUTH=1
        printf '%s\n%s\n' "$u_val" "$p_val" > "$OVPN_AUTH_FILE"
        chmod 600 "$OVPN_AUTH_FILE"
        sed -i -e "s|^[ \t]*--auth-user-pass[ \t]*$|auth-user-pass ${OVPN_AUTH_FILE}|g" -e "s|^[ \t]*auth-user-pass[ \t]*$|auth-user-pass ${OVPN_AUTH_FILE}|g" "$OVPN_RUN_CONF"
        unset -v u_val p_val
    fi
    echo "mute 20" >> "$OVPN_RUN_CONF"
    if [ "$(get_ipv6_mode)" != "tunnel" ]; then
        echo 'pull-filter ignore "ifconfig-ipv6"' >> "$OVPN_RUN_CONF"
        echo 'pull-filter ignore "route-ipv6"' >> "$OVPN_RUN_CONF"
    fi
    umask "$_run_u"
    local _wan_gw=$(detect_wan_gw)
    local _wan_dev=$(detect_wan_dev)
    local pre_rem_host
    for pre_rem_host in $(awk '/^[ \t]*remote[ \t]+/ && $2 != "" && !seen[$2]++ {print $2}' "$OVPN_RUN_CONF" 2>/dev/null); do
        [ -n "$pre_rem_host" ] && pin_endpoint_route "$pre_rem_host" "$_wan_gw" "$_wan_dev"
    done
    if ! command -v openvpn >/dev/null 2>&1; then
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"OpenVPN binary is not installed."}\n'
        return 1
    fi
    : > "$OVPN_LOG_FILE" 2>/dev/null
    openvpn --daemon wgopilot_ovpn --config "$OVPN_RUN_CONF" --script-security 1 --writepid "$OVPN_PID_FILE" --log "$OVPN_LOG_FILE" >/dev/null 2>&1

    # Wait up to 20 seconds (200ms polling with sleep 1 fallback) for tun_ovpn interface to come up with an IPv4 address
    local i=0 connected=0 _up_max=20 _up_usleep=0
    if command -v usleep >/dev/null 2>&1; then
        _up_usleep=1
        _up_max=100
    fi
    while [ $i -lt $_up_max ]; do
        if [ "$_up_usleep" -eq 1 ]; then
            usleep 200000 2>/dev/null || sleep 1
        else
            sleep 1
        fi
        i=$((i + 1))
        if [ $((i % 5)) -eq 0 ]; then
            type refresh_wgopilot_lock >/dev/null 2>&1 && refresh_wgopilot_lock 2>/dev/null || true
        fi
        if is_ovpn_active; then
            local tun_ip=$(ip -4 addr show "$OVPN_IFACE" 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
            if [ -n "$tun_ip" ]; then
                connected=1
                break
            fi
        fi
    done

    # Shred temporary RAM auth file once openvpn has read it into memory
    shred_file "$OVPN_AUTH_FILE"
    _OVPN_OWN_AUTH=0

    if [ $connected -eq 1 ]; then
        if [ "$(get_ipv6_mode)" = "tunnel" ] && ip -6 addr show dev "$OVPN_IFACE" scope global 2>/dev/null | grep -q 'inet6 '; then
            if command -v _safe_del_v6_unreachable_default >/dev/null 2>&1; then
                _safe_del_v6_unreachable_default 1 >/dev/null 2>&1 || true
            else
                ip -6 route del unreachable default metric 1 2>/dev/null || true
            fi
        fi
        local rem_host=$(awk '/^[ \t]*remote[ \t]+/ {print $2; exit}' "$OVPN_RUN_CONF" 2>/dev/null)
        local rem_port=$(awk '/^[ \t]*remote[ \t]+/ {print $3; exit}' "$OVPN_RUN_CONF" 2>/dev/null)
        local proto_tag="OpenVPN UDP"
        [ "$req_proto" = "openvpn_tcp" ] && proto_tag="OpenVPN Stealth (TCP :443)"
        # Ensure resolv.conf.wgopilot uses OpenVPN-reachable DNS ( WireGuard internal DNS like 10.64.0.1 is unreachable over tun_ovpn )
        local ovpn_dns="${DNS_CLOUDFLARE:-1.1.1.1 1.0.0.1}"
        local cfg_d=$(normalize_dns_list "$(get_config_value "DNS" "")")
        if [ -n "$cfg_d" ] && ! is_known_provider_dns "$cfg_d"; then
            ovpn_dns="$cfg_d"
        fi
        mkdir -p /tmp/resolv.conf.d 2>/dev/null
        chmod 755 /tmp/resolv.conf.d 2>/dev/null
        {
            echo "# Interface tun_ovpn (WGOPilot OpenVPN strict DNS guard)"
            for d_ip in $ovpn_dns; do
                echo "nameserver $d_ip"
            done
        } > /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
        chmod 644 /tmp/resolv.conf.d/resolv.conf.wgopilot 2>/dev/null
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
        if type set_config_values >/dev/null 2>&1; then
            set_config_values \
                "TUNNEL_PROTOCOL=${req_proto}" \
                "OVPN_ACTIVE_PROFILE=${prof_name}" \
                "ACTIVE_TUNNEL_PROTO=ovpn" \
                "ACTIVE_OVPN_PROFILE=${prof_name}" \
                "VPN_INTENTIONALLY_DOWN=0"
        else
            set_config_value "TUNNEL_PROTOCOL" "$req_proto"
            set_config_value "OVPN_ACTIVE_PROFILE" "$prof_name"
            set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
            set_config_value "ACTIVE_OVPN_PROFILE" "$prof_name"
            set_config_value "VPN_INTENTIONALLY_DOWN" "0"
        fi
        local _cur_sf _sf_val="0"
        _cur_sf=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")
        if [ "${WGOPILOT_STEALTH_FALLBACK:-0}" = "1" ]; then
            _sf_val="1"
            date +%s > /tmp/wgopilot_stealth_probe.ts 2>/dev/null || true
        elif [ "${WGOPILOT_CLEAR_STEALTH_FALLBACK:-0}" = "1" ]; then
            _sf_val="0"
        elif [ "$_cur_sf" = "1" ]; then
            _sf_val="1"
            [ ! -f /tmp/wgopilot_stealth_probe.ts ] && date +%s > /tmp/wgopilot_stealth_probe.ts 2>/dev/null || true
        else
            _sf_val="0"
        fi
        set_config_value "STEALTH_FALLBACK_ACTIVE" "$_sf_val"
        local act_ovpn_ip=$(awk '/Peer Connection Initiated with \[AF_INET\]|link remote: \[AF_INET\]/ { sub(/.*\[AF_INET\]/, ""); sub(/:.*/, ""); ip=$0 } END { print ip }' "$OVPN_LOG_FILE" 2>/dev/null)
        [ -z "$act_ovpn_ip" ] && [ -n "$rem_host" ] && act_ovpn_ip=$(resolve_domain_ip "$rem_host")
        _ovpn_set_session_vars \
            "STEALTH_FALLBACK_ACTIVE=${_sf_val}" \
            "ACTIVE_PROTOCOL=${req_proto}" \
            "ACTIVE_PROVIDER=${prof_prov:-${PROVIDER:-nordvpn}}" \
            "ACTIVE_PROFILE=${prof_name%.ovpn}" \
            "ACTIVE_CITY=" \
            "ACTIVE_ENDPOINT_DOMAIN=${rem_host:-}" \
            "ACTIVE_HOSTNAME=${rem_host:-$prof_name}" \
            "ACTIVE_IP=${rem_host}:${rem_port:-1194}" \
            "ACTIVE_OVPN_IP=${act_ovpn_ip:-}" \
            "ACTIVE_LOCATION=${proto_tag} • ${prof_name%.ovpn}" \
            "CONNECTED_AT=$(date +%s)"
        persist_active_session
        if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
            sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
        fi
        apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
        apply_ks_conntrack_guard >/dev/null 2>&1
        flush_wan_conntrack
        rm -f /tmp/wgopilot_prev_ovpn_session.bak 2>/dev/null || true
        _ovpn_release_lock "$_my_ovpn_lock"
        (
            (
                trap - EXIT INT TERM HUP
                _OVPN_OWN_LOCK=0
                _OVPN_OWN_AUTH=0
                _bg_gen="$_ovpn_gen"
                _bg_ext_ip=$(get_public_ip 2>/dev/null)
                if [ -n "$_bg_ext_ip" ] && [ "$(cat /tmp/wgopilot_ovpn_gen 2>/dev/null)" = "$_bg_gen" ] && [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ]; then
                    set_active_session_var "ACTIVE_EXTERNAL_IP" "$_bg_ext_ip"
                    rm -f /tmp/wgopilot_status.cache 2>/dev/null
                fi
            ) </dev/null >/dev/null 2>&1 &
        )
        # If an active remote travel admin session is present, verify outbound connectivity & travel tunnel health (dead-man rollback)
        if [ -n "$_active_travel_peer" ] && [ "$_was_wg_active" = "1" ]; then
            (
                (
                    trap - EXIT INT TERM
                    _OVPN_OWN_LOCK=0
                    _OVPN_OWN_AUTH=0
                    sleep 2
                    [ "$(cat /tmp/wgopilot_ovpn_gen 2>/dev/null)" = "$_ovpn_gen" ] || exit 0
                    [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || exit 0
                    if ! ping -c 1 -W 4 -I "$OVPN_IFACE" 1.1.1.1 >/dev/null 2>&1 && ! ping -c 1 -W 4 -I "$OVPN_IFACE" 8.8.8.8 >/dev/null 2>&1; then
                        [ "$(cat /tmp/wgopilot_ovpn_gen 2>/dev/null)" = "$_ovpn_gen" ] || exit 0
                        [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || exit 0
                        if _ovpn_acquire_lock "ovpn_deadman"; then
                            if [ "$(cat /tmp/wgopilot_ovpn_gen 2>/dev/null)" = "$_ovpn_gen" ] && [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ]; then
                                sh "${HELPERS_DIR}/openvpn_engine.sh" --down "pre_up" >/dev/null 2>&1
                                _ovpn_pin_and_up_wg "$wg_if"
                                set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
                                set_config_value "TUNNEL_PROTOCOL" "wireguard"
                                sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
                            fi
                            _ovpn_release_lock "$_OVPN_OWN_LOCK"
                        fi
                    fi
                ) </dev/null >/dev/null 2>&1 &
            )
        fi
        printf '{"status":"ok","connected":true,"interface":"%s","profile":"%s","protocol":"%s","message":"Connected via %s (%s)!"}\n' "$OVPN_IFACE" "$(jesc "$prof_name")" "$(jesc "$req_proto")" "$proto_tag" "$(jesc "$prof_name")"
        return 0
    else
        local err_tail=$(tail -n 3 "$OVPN_LOG_FILE" 2>/dev/null | tr '\n' ' ')
        if [ "$_was_wg_active" = "1" ]; then
            ovpn_down "pre_up" >/dev/null 2>&1
            _ovpn_pin_and_up_wg "$wg_if"
            local _wg_pk=$(uci -q get "network.${wg_if}.public_key" 2>/dev/null)
            [ -z "$_wg_pk" ] && _wg_pk=$(get_uci_wg_peer_opt "$wg_if" "public_key" 2>/dev/null)
            local _rb_wait=0 _rb_ok=0
            while [ $_rb_wait -lt 5 ]; do
                if is_wireguard_connected "$_wg_pk" 60 "$wg_if" >/dev/null 2>&1; then
                    _rb_ok=1
                    break
                fi
                sleep 1
                _rb_wait=$((_rb_wait + 1))
            done
            syslog_wgopilot "warn" "OVPN_ROLLBACK" "OpenVPN handshake failed on ${prof_name}; rolled back to active VPN interface ${wg_if}"
            debug_trace "OVPN_UP_ROLLBACK: profile=${prof_name} restored_wg=${wg_if} connected=${_rb_ok}"
            if [ "$_rb_ok" -eq 1 ]; then
                log_autopilot_event "HEALED" "${wg_if}" "OpenVPN handshake failed (${prof_name}); restored active VPN tunnel" "/tmp/vpn_autopilot.log"
            fi
        elif [ "$_was_ovpn_active" = "1" ] && [ "${_OVPN_NO_ROLLBACK:-0}" != "1" ] && [ -n "$_prev_ovpn_prof" ]; then
            _OVPN_KEEP_WG_BAK=1 _OVPN_SKIP_SESSION_RESTORE=1 ovpn_down "pre_up" >/dev/null 2>&1
            if [ -f /tmp/wgopilot_prev_ovpn_session.bak ]; then
                cp -f /tmp/wgopilot_prev_ovpn_session.bak "${SESSION_FILE:-/tmp/wgopilot_session}" 2>/dev/null || true
                chmod 600 "${SESSION_FILE:-/tmp/wgopilot_session}" 2>/dev/null || true
            fi
            rm -f /tmp/wgopilot_prev_ovpn_session.bak 2>/dev/null || true
            syslog_wgopilot "warn" "OVPN_ROLLBACK" "OpenVPN handshake failed on ${prof_name} (${req_proto}); restoring previous OpenVPN profile ${_prev_ovpn_prof} (${_prev_ovpn_proto:-native})"
            debug_trace "OVPN_UP_ROLLBACK_OVPN: failed=${prof_name} proto=${req_proto} restored=${_prev_ovpn_prof} prev_proto=${_prev_ovpn_proto:-native}"
            _OVPN_NO_ROLLBACK=1 ovpn_up "$_prev_ovpn_prof" "$_prev_ovpn_proto" >/dev/null 2>&1 || true
        else
            rm -f /tmp/wgopilot_prev_ovpn_session.bak 2>/dev/null || true
            _OVPN_SKIP_SESSION_RESTORE=1 ovpn_down "pre_up" >/dev/null 2>&1
        fi
        _ovpn_release_lock "$_my_ovpn_lock"
        printf '{"status":"error","message":"OpenVPN handshake timed out on %s. %s"}\n' "$(jesc "$prof_name")" "$(jesc "$err_tail")"
        return 1
    fi
}

_ovpn_set_session_vars() {
    [ $# -eq 0 ] && return 0
    local _sf="${SESSION_FILE:-/tmp/wgopilot_session}"
    mkdir -p /tmp 2>/dev/null
    local _tmp_s="${_sf}.tmp.$$"
    local _line="" _arg _k _v _matched _seen="|" _old_u
    _old_u=$(umask)
    umask 077
    {
        if [ -f "$_sf" ]; then
            while IFS= read -r _line || [ -n "$_line" ]; do
                _matched=0
                for _arg in "$@"; do
                    _k="${_arg%%=*}"
                    _v="${_arg#*=}"
                    case "$_line" in
                        "${_k}="*)
                            printf '%s="%s"\n' "$_k" "$_v"
                            _seen="${_seen}${_k}|"
                            _matched=1
                            break
                            ;;
                    esac
                done
                [ "$_matched" -eq 0 ] && printf '%s\n' "$_line"
            done < "$_sf"
        fi
        for _arg in "$@"; do
            _k="${_arg%%=*}"
            _v="${_arg#*=}"
            case "$_seen" in
                *"|${_k}|"*) ;;
                *) printf '%s="%s"\n' "$_k" "$_v"; _seen="${_seen}${_k}|" ;;
            esac
        done
    } > "$_tmp_s"
    umask "$_old_u"
    mv -f "$_tmp_s" "$_sf" 2>/dev/null || rm -f "$_tmp_s" 2>/dev/null
}

_ovpn_pin_and_up_wg() {
    local _w_if="${1:-wgopilot}"
    local _w_ep=$(get_uci_wg_peer_opt "$_w_if" "endpoint_host" 2>/dev/null)
    [ -z "$_w_ep" ] && _w_ep=$(uci -q get "network.${_w_if}.endpoint_host" 2>/dev/null)
    local _w_gw=$(detect_wan_gw 2>/dev/null)
    local _w_dev=$(detect_wan_dev 2>/dev/null)
    if [ -n "$_w_ep" ] && [ -n "$_w_gw" ] && [ -n "$_w_dev" ]; then
        pin_endpoint_route "$_w_ep" "$_w_gw" "$_w_dev" >/dev/null 2>&1 || true
    fi
    if [ -n "$(uci -q get "network.${_w_if}" 2>/dev/null)" ]; then
        uci -q delete "network.${_w_if}.disabled" 2>/dev/null
        uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null || true
    fi
    ifup "$_w_if" >/dev/null 2>&1 || true
    _wait_iface_up "$_w_if" 5 >/dev/null 2>&1 || true
    apply_awg_runtime_params "$_w_if" >/dev/null 2>&1 || true
    sync_wgopilot_resolv_file "$_w_if" >/dev/null 2>&1 || true
    /etc/init.d/dnsmasq reload >/dev/null 2>&1 || killall -HUP dnsmasq 2>/dev/null || true
}

ovpn_down() {
    local mode="${1:-}"
    local _my_down_lock=0
    if [ "$_OVPN_OWN_LOCK" != "1" ]; then
        if ! _ovpn_acquire_lock "ovpn_down"; then
            printf '{"status":"error","message":"Another WGOPilot operation is currently in progress. Please retry in a moment."}\n'
            return 1
        fi
        [ "$_OVPN_OWN_LOCK" = "1" ] && _my_down_lock=1
    fi
    local _ovpn_was_active=0
    if [ -d "/sys/class/net/${OVPN_IFACE}" ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ]; then
        _ovpn_was_active=1
    fi
    local _killed_pids=""
    if [ -f "$OVPN_PID_FILE" ]; then
        local pid=$(cat "$OVPN_PID_FILE" 2>/dev/null | tr -dc '0-9')
        if [ -n "$pid" ]; then
            kill "$pid" >/dev/null 2>&1 || true
            _killed_pids="$pid"
        fi
        rm -f "$OVPN_PID_FILE"
    fi
    # Terminate only outbound client openvpn instances (never kill inbound server tun_ovpnsrv instances)
    for _opid in $(pidof openvpn 2>/dev/null); do
        if grep -q "wgopilot_ovpn_run\.ovpn" "/proc/${_opid}/cmdline" 2>/dev/null; then
            kill "$_opid" >/dev/null 2>&1 || true
            case " $_killed_pids " in
                *" $_opid "*) ;;
                *) _killed_pids="${_killed_pids:+$_killed_pids }$_opid" ;;
            esac
        fi
    done
    [ -n "$_killed_pids" ] && _ovpn_was_active=1
    # Wait up to 5 seconds (200ms polling with sleep 1 fallback) for OpenVPN to exit cleanly so tun_ovpn is never busy on relaunch
    if [ -n "$_killed_pids" ]; then
        local _w_tick=0 _w_max=5 _w_usleep=0 _still_alive=0 _wpid
        if command -v usleep >/dev/null 2>&1; then
            _w_usleep=1
            _w_max=25
        fi
        while [ $_w_tick -lt $_w_max ]; do
            _still_alive=0
            for _wpid in $_killed_pids; do
                if kill -0 "$_wpid" 2>/dev/null; then
                    _still_alive=1
                    break
                fi
            done
            [ "$_still_alive" -eq 0 ] && break
            if [ "$_w_usleep" -eq 1 ]; then
                usleep 200000 2>/dev/null || sleep 1
            else
                sleep 1
            fi
            _w_tick=$((_w_tick + 1))
        done
        if [ "$_still_alive" -eq 1 ]; then
            for _wpid in $_killed_pids; do
                kill -9 "$_wpid" >/dev/null 2>&1 || true
            done
            if [ "$_w_usleep" -eq 1 ]; then
                usleep 200000 2>/dev/null || sleep 1
            else
                sleep 1
            fi
        fi
    fi
    ip link set "$OVPN_IFACE" down >/dev/null 2>&1 || true
    shred_file "$OVPN_AUTH_FILE"
    rm -f "$OVPN_RUN_CONF" 2>/dev/null
    [ "${_OVPN_KEEP_GEN:-0}" != "1" ] && rm -f /tmp/wgopilot_ovpn_gen 2>/dev/null
    set_active_session_var "ACTIVE_OVPN_IP" ""
    if [ "$mode" = "pre_up" ]; then
        clean_stale_routes "$OVPN_IFACE" "$(detect_wan_gw)" "$(detect_wan_dev)" >/dev/null 2>&1
        if [ "${_OVPN_SKIP_SESSION_RESTORE:-0}" != "1" ]; then
            local _pre_act_sess="${SESSION_FILE:-/tmp/wgopilot_session}"
            local _pre_pst_sess="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"
            if [ -f /tmp/wgopilot_wg_session.bak ] || [ -f /tmp/wgopilot_pre_ovpn_session ]; then
                local _pre_bak="/tmp/wgopilot_wg_session.bak"
                [ ! -f "$_pre_bak" ] && _pre_bak="/tmp/wgopilot_pre_ovpn_session"
                cp -f "$_pre_bak" "$_pre_act_sess" 2>/dev/null || true
                if [ -f /tmp/wgopilot_wg_persist_session.bak ]; then
                    cp -f /tmp/wgopilot_wg_persist_session.bak "$_pre_pst_sess" 2>/dev/null || true
                else
                    cp -f "$_pre_bak" "$_pre_pst_sess" 2>/dev/null || true
                fi
                if [ "${_OVPN_KEEP_WG_BAK:-0}" != "1" ]; then
                    rm -f /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session /tmp/wgopilot_wg_persist_session.bak 2>/dev/null
                fi
            else
                case "$(get_active_session_var "ACTIVE_PROTOCOL" "")" in
                    openvpn*)
                        set_active_session_var "ACTIVE_PROTOCOL" ""
                        set_active_session_var "ACTIVE_PROFILE" ""
                        set_active_session_var "LAST_PROFILE" ""
                        persist_active_session
                        ;;
                esac
            fi
        fi
    else
        set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
        set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
        clean_stale_routes "$OVPN_IFACE" "$(detect_wan_gw)" "$(detect_wan_dev)" >/dev/null 2>&1
        local wg_if="${INTERFACE:-wgopilot}"
        local wg_ep=$(uci -q get "network.${wg_if}.endpoint_host" 2>/dev/null)
        [ -z "$wg_ep" ] && wg_ep=$(uci -q show "network" 2>/dev/null | awk -F= "/wireguard_${wg_if}.*\.endpoint_host=/ {gsub(/'/,\"\",\$2); print \$2; exit}")
        if [ "$mode" = "intentional_down" ]; then
            local _cur_tp=$(get_config_value "TUNNEL_PROTOCOL" "")
            if [ -z "$_cur_tp" ] && [ "$_ovpn_was_active" = "1" ]; then
                set_config_value "TUNNEL_PROTOCOL" "openvpn_udp"
            fi
            if [ "$_ovpn_was_active" = "1" ]; then
                set_config_value "ACTIVE_TUNNEL_PROTO" "ovpn"
            fi
            set_config_value "VPN_INTENTIONALLY_DOWN" "1"
            _ovpn_set_session_vars \
                "ACTIVE_HOSTNAME=" \
                "ACTIVE_IP=" \
                "ACTIVE_PROFILE=" \
                "ACTIVE_CITY=" \
                "ACTIVE_ENDPOINT_DOMAIN=" \
                "ACTIVE_LOCATION=Disconnected"
            persist_active_session
            rm -f /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session /tmp/wgopilot_wg_persist_session.bak 2>/dev/null
        elif [ -n "$wg_ep" ] && [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" != "1" ] && { [ -f /tmp/wgopilot_wg_session.bak ] || [ -f /tmp/wgopilot_pre_ovpn_session ]; }; then
            set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
            set_config_value "TUNNEL_PROTOCOL" "wireguard"
            local _act_sess="${SESSION_FILE:-/tmp/wgopilot_session}"
            local _pst_sess="${PERSIST_SESSION_FILE:-/etc/wgopilot_session}"
            local _bak_s="/tmp/wgopilot_wg_session.bak"
            [ ! -f "$_bak_s" ] && _bak_s="/tmp/wgopilot_pre_ovpn_session"
            cp -f "$_bak_s" "$_act_sess" 2>/dev/null || true
            if [ -f /tmp/wgopilot_wg_persist_session.bak ]; then
                cp -f /tmp/wgopilot_wg_persist_session.bak "$_pst_sess" 2>/dev/null || true
            else
                cp -f "$_bak_s" "$_pst_sess" 2>/dev/null || true
            fi
            rm -f /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session /tmp/wgopilot_wg_persist_session.bak 2>/dev/null
            _ovpn_pin_and_up_wg "$wg_if"
            sleep 2
        else
            set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
            set_config_value "TUNNEL_PROTOCOL" "wireguard"
            _ovpn_set_session_vars \
                "ACTIVE_HOSTNAME=" \
                "ACTIVE_IP=" \
                "ACTIVE_PROFILE=" \
                "ACTIVE_CITY=" \
                "ACTIVE_ENDPOINT_DOMAIN=" \
                "ACTIVE_LOCATION=Disconnected"
            persist_active_session
            rm -f /tmp/wgopilot_wg_session.bak /tmp/wgopilot_pre_ovpn_session /tmp/wgopilot_wg_persist_session.bak 2>/dev/null
        fi
        if [ -f "${HELPERS_DIR}/server_manager.sh" ]; then
            sh "${HELPERS_DIR}/server_manager.sh" --ensure-routes >/dev/null 2>&1 || true
        fi
        if [ "$(get_config_value "KILL_SWITCH" "1")" = "1" ]; then
            set_killswitch_state 1 1 >/dev/null 2>&1
            apply_dnsmasq_wan_leak_shield 1 >/dev/null 2>&1
            apply_ks_conntrack_guard >/dev/null 2>&1
            flush_wan_conntrack
        else
            set_killswitch_state 0 1 >/dev/null 2>&1
            enforce_no_isp_peerdns 0 >/dev/null 2>&1
            apply_dnsmasq_wan_leak_shield 0 >/dev/null 2>&1
            apply_ks_conntrack_guard >/dev/null 2>&1
        fi
    fi
    _ovpn_release_lock "$_my_down_lock"
    printf '{"status":"ok","connected":false,"message":"Tunnel for OpenVPN® closed."}\n'
    return 0
}

ovpn_status_json() {
    load_config
    ensure_ovpn_dirs
    local inst="false"
    is_ovpn_installed && inst="true"
    local ktun="false"
    if [ -c /dev/net/tun ] || lsmod 2>/dev/null | grep -q '^tun '; then
        ktun="true"
    fi
    local act="false"
    is_ovpn_active && act="true"
    local free_mb=$(get_ovpn_flash_free_mb)
    local proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
    local fallback=$(get_config_value "OVPN_STEALTH_FALLBACK" "0")
    local fb_bool="false"
    [ "$fallback" = "1" ] && fb_bool="true"
    local act_prof=$(get_config_value "OVPN_ACTIVE_PROFILE" "")
    local eff_prov=$(get_active_session_var "ACTIVE_PROVIDER" "${PROVIDER:-nordvpn}")
    local has_cred="false"
    ovpn_has_credentials "$eff_prov" && has_cred="true"

    local tun_ip="" rx_b=0 tx_b=0
    if [ "$act" = "true" ]; then
        tun_ip=$(ip -4 addr show "$OVPN_IFACE" 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1)
        rx_b=$(cat "/sys/class/net/${OVPN_IFACE}/statistics/rx_bytes" 2>/dev/null || echo 0)
        tx_b=$(cat "/sys/class/net/${OVPN_IFACE}/statistics/tx_bytes" 2>/dev/null || echo 0)
    fi

    printf '{"status":"ok","installed":%s,"kmod_tun":%s,"active":%s,"interface":"%s","protocol":"%s","stealth_fallback":%s,"active_profile":"%s","internal_ip":"%s","rx_bytes":%s,"tx_bytes":%s,"flash_free_mb":%s,"has_credentials":%s,"provider":"%s","profiles":[' \
        "$inst" "$ktun" "$act" "$OVPN_IFACE" "$(jesc "$proto")" "$fb_bool" "$(jesc "$act_prof")" "$(jesc "$tun_ip")" "${rx_b:-0}" "${tx_b:-0}" "${free_mb:-0}" "$has_cred" "$(jesc "$eff_prov")"

    local first=1 f
    while IFS= read -r f; do
        [ -f "$f" ] || continue
        local bn=$(basename "$f")
        local pv=$(basename "$(dirname "$f")")
        local pr=$(awk '/^[ \t]*proto[ \t]+/ {print $2; exit}' "$f" 2>/dev/null)
        local rm_h=$(awk '/^[ \t]*remote[ \t]+/ {print $2; exit}' "$f" 2>/dev/null)
        local rm_p=$(awk '/^[ \t]*remote[ \t]+/ {print $3; exit}' "$f" 2>/dev/null)
        local sz=$(wc -c < "$f" 2>/dev/null | tr -dc '0-9')
        sz=${sz:-0}
        local rel_p="ovpn_config/${pv}/${bn}"
        local is_act="false"
        [ "$bn" = "$act_prof" ] && [ "$act" = "true" ] && is_act="true"
        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"filename":"%s","name":"%s","path":"%s","full_path":"%s","size":%s,"provider":"%s","proto":"%s","remote":"%s","port":"%s","active":%s}' \
            "$(jesc "$bn")" "$(jesc "$bn")" "$(jesc "$rel_p")" "$(jesc "$f")" "$sz" "$(jesc "$pv")" "$(jesc "${pr:-udp}")" "$(jesc "${rm_h:-unknown}")" "$(jesc "${rm_p:-1194}")" "$is_act"
    done <<EOF
$(find "$OVPN_BASE_DIR" -type f -name "*.ovpn" 2>/dev/null | sort)
EOF
    printf ']}\n'
}

ovpn_print_cli_result() {
    local _json="$1" _rc="${2:-0}" _msg=""
    _msg=$(printf '%s\n' "$_json" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
    if printf '%s\n' "$_json" | grep -q '"status":"ok"'; then
        wrap_banner_line "✓ ${_msg:-Done.}" 40 " " "   "
        return 0
    else
        wrap_banner_line "❌ ${_msg:-Operation failed.}" 40 " " "   "
        return "${_rc:-1}"
    fi
}

_ovpn_verify_profile_wizard() {
    local idx="$1" idx_f="$2"
    if [ "${idx:-0}" -eq 0 ]; then
        echo "❌ No profiles to verify."
        sleep 1
        return 0
    fi
    local ver_ch="" ver_line="" ver_path="" ver_bn=""
    printf "Verify # [1-%d, 0/q cancel]: " "$idx"
    if ! read_choice ver_ch; then return 2; fi
    case "$ver_ch" in
        ""|0|q|Q)
            echo "⏩ Verify cancelled."
            sleep 1
            return 0
            ;;
    esac
    if echo "$ver_ch" | grep -qE '^[0-9]+$'; then
        ver_line=$(grep "^${ver_ch}|" "$idx_f" 2>/dev/null | head -n1)
        ver_bn=$(printf '%s' "$ver_line" | cut -d'|' -f2)
        ver_path=$(printf '%s' "$ver_line" | cut -d'|' -f4)
    fi
    if [ -z "$ver_path" ] || [ ! -f "$ver_path" ]; then
        echo "❌ Invalid profile number."
        sleep 1
        return 0
    fi

    local _wg_bin="" _v_out="" _v_rc=0
    _wg_bin=$(command -v wgopilot 2>/dev/null)
    [ -z "$_wg_bin" ] && [ -x "${INSTALL_DIR:-/usr/share/wgopilot}/bin/wgopilot" ] && _wg_bin="${INSTALL_DIR:-/usr/share/wgopilot}/bin/wgopilot"
    [ -z "$_wg_bin" ] && [ -x "${HELPERS_DIR}/../bin/wgopilot" ] && _wg_bin="${HELPERS_DIR}/../bin/wgopilot"

    clear_screen
    hr
    echo "    ✓  PRE-FLIGHT .OVPN VERIFY ✓        "
    hr
    echo " Profile: $(_ovpn_ellipsize_name "$ver_bn" 31)"
    hd
    echo "⏳ Running pre-flight check..."
    if [ -n "$_wg_bin" ]; then
        _v_out=$("$_wg_bin" validate "$ver_path" 2>&1) || _v_rc=$?
    elif [ -f "${HELPERS_DIR}/../bin/wgopilot" ]; then
        _v_out=$(sh "${HELPERS_DIR}/../bin/wgopilot" validate "$ver_path" 2>&1) || _v_rc=$?
    elif command -v validate_vpn_profile_file >/dev/null 2>&1; then
        if validate_vpn_profile_file "$ver_path" 1 1; then
            _v_out="✓ Profile '$ver_path' is valid."
            if [ -n "$VPN_PREFLIGHT_HOST" ]; then
                _v_out="${_v_out}
  Host: ${VPN_PREFLIGHT_HOST}
  Reachable: ${VPN_PREFLIGHT_REACHABLE}"
            fi
        else
            _v_out="❌ Validation failed: ${VPN_PROFILE_ERR:-Invalid profile}"
            _v_rc=1
        fi
    else
        _v_out="❌ wgopilot validator not found."
        _v_rc=1
    fi
    [ -n "$_v_out" ] && printf '%s\n' "$_v_out" | fold -s -w 42
    hr
    pause "Press Enter to continue..."
    return 0
}

_ovpn_ellipsize_name() {
    local _nm="$1" _mx="${2:-35}"
    if [ "${#_nm}" -le "$_mx" ]; then
        printf '%s' "$_nm"
        return 0
    fi
    local _tail_len=$(( (_mx + 1) / 2 ))
    [ "$_tail_len" -lt 14 ] && [ "$_mx" -ge 20 ] && _tail_len=14
    local _head_len=$(( _mx - _tail_len - 1 ))
    [ "$_head_len" -lt 4 ] && _head_len=4
    local _head _tail
    _head=$(printf '%s' "$_nm" | cut -c1-"$_head_len")
    _tail=$(printf '%s' "$_nm" | awk -v tl="$_tail_len" '{ l = length($0); print (l > tl ? substr($0, l - tl + 1) : $0) }')
    printf '%s…%s' "$_head" "$_tail"
}

ovpn_profiles_menu() {
    local _idx_f="/tmp/wgopilot_ovpn_idx.$$.txt"
    while true; do
        load_config
        ensure_ovpn_dirs
        local act_prof=$(get_config_value "OVPN_ACTIVE_PROFILE" "")
        local proto=$(get_config_value "TUNNEL_PROTOCOL" "openvpn_udp")
        case "$proto" in openvpn*) ;; *) proto="openvpn_udp" ;; esac
        local _ov_live=0
        is_ovpn_active && _ov_live=1
        local _mark_icon="📌"
        [ "$_ov_live" -eq 1 ] && _mark_icon="⭐"

        clear_screen
        hr
        echo "     📁  MANAGE .OVPN PROFILES 📁      "
        hr

        : > "$_idx_f"
        local idx=0 f bn pv act_tag disp_bn _nm_max
        while IFS= read -r f; do
            [ -f "$f" ] || continue
            idx=$((idx + 1))
            bn=$(basename "$f")
            pv=$(basename "$(dirname "$f")")
            echo "${idx}|${bn}|${pv}|${f}" >> "$_idx_f"
            act_tag="  "
            [ -n "$act_prof" ] && [ "$bn" = "$act_prof" ] && act_tag="$_mark_icon"
            _nm_max=35
            [ "$idx" -ge 100 ] && _nm_max=34
            disp_bn=$(_ovpn_ellipsize_name "$bn" "$_nm_max")
            printf "%s%2d) %s\n" "$act_tag" "$idx" "$disp_bn"
        done <<EOF
$(find "$OVPN_BASE_DIR" -type f -name "[!.]*.ovpn" 2>/dev/null | sort)
EOF

        if [ "$idx" -eq 0 ]; then
            echo "  (No .ovpn profiles saved yet)"
        fi
        hd
        if [ "$idx" -gt 0 ]; then
            if [ "$_ov_live" -eq 1 ]; then
                echo "  ⭐ = Active   # = Switch & Connect"
            else
                echo "  📌 = Staged   # = Switch & Connect"
            fi
        fi
        echo "  I) 📥 Import .ovpn File (Path)"
        if [ "$idx" -gt 0 ]; then
            echo "  V) ✓ Verify .ovpn (Pre-Flight)"
            echo "  D) 🗑️  Delete a .ovpn Profile"
        fi
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ "$idx" -gt 0 ]; then
            printf "Opt [0/q, 1-%d, V verify, I, D, 00]: " "$idx"
        else
            printf "Option [0/q back, I import, 00]: "
        fi

        local p_ch=""
        if ! read_choice p_ch; then rm -f "$_idx_f"; return 0; fi
        case "$p_ch" in
            "") continue ;;
            00) rm -f "$_idx_f"; return 99 ;;
            0|[qQ]|back) rm -f "$_idx_f"; return 0 ;;
            [iI]|import)
                local fp="" _im_out=""
                printf "Path (.ovpn) [0/q cancel]: "
                if ! read_choice fp; then rm -f "$_idx_f"; return 0; fi
                case "$fp" in
                    ""|0|q|Q)
                        echo "⏩ Import cancelled."
                        sleep 1
                        continue
                        ;;
                esac
                if [ -f "$fp" ]; then
                    _im_out=$(ovpn_import_profile "$(basename "$fp")" "${PROVIDER:-custom}" "$fp")
                    ovpn_print_cli_result "$_im_out" "$?"
                else
                    echo "❌ File not found: $fp"
                fi
                pause "Press Enter to continue..."
                ;;
            [vV]|verify)
                local _vr_rc=0
                _ovpn_verify_profile_wizard "$idx" "$_idx_f" || _vr_rc=$?
                [ "$_vr_rc" -eq 2 ] && { rm -f "$_idx_f"; return 0; }
                ;;
            [dD]|del|delete)
                if [ "$idx" -eq 0 ]; then
                    echo "❌ No profiles to delete."
                    sleep 1
                    continue
                fi
                local del_ch="" del_line="" del_bn="" del_out=""
                printf "Delete # [1-%d, 0/q cancel]: " "$idx"
                if ! read_choice del_ch; then rm -f "$_idx_f"; return 0; fi
                case "$del_ch" in
                    ""|0|q|Q)
                        echo "⏩ Delete cancelled."
                        sleep 1
                        continue
                        ;;
                esac
                if echo "$del_ch" | grep -qE '^[0-9]+$'; then
                    del_line=$(grep "^${del_ch}|" "$_idx_f" 2>/dev/null | head -n1)
                    del_bn=$(printf '%s' "$del_line" | cut -d'|' -f2)
                fi
                if [ -z "$del_bn" ]; then
                    echo "❌ Invalid profile number."
                    sleep 1
                elif confirm_prompt "Delete '${del_bn}'?" "n"; then
                    del_out=$(ovpn_delete_profile "$del_bn")
                    ovpn_print_cli_result "$del_out" "$?"
                    [ "$del_bn" = "$act_prof" ] && set_config_value "OVPN_ACTIVE_PROFILE" ""
                    pause "Press Enter to continue..."
                else
                    echo "⏩ Delete cancelled."
                    sleep 1
                fi
                ;;
            *)
                if echo "$p_ch" | grep -qE '^[0-9]+$'; then
                    local sel_line="" sel_bn="" sel_out=""
                    sel_line=$(grep "^${p_ch}|" "$_idx_f" 2>/dev/null | head -n1)
                    sel_bn=$(printf '%s' "$sel_line" | cut -d'|' -f2)
                    if [ -z "$sel_bn" ]; then
                        echo "❌ Invalid choice (1-${idx})."
                        sleep 1
                    else
                        set_config_value "OVPN_ACTIVE_PROFILE" "$sel_bn"
                        echo "⏳ Connecting ${sel_bn}..."
                        sel_out=$(ovpn_up "$sel_bn" "$proto")
                        ovpn_print_cli_result "$sel_out" "$?"
                        pause "Press Enter to continue..."
                    fi
                else
                    echo "❌ Invalid choice."
                    sleep 1
                fi
                ;;
        esac
    done
    rm -f "$_idx_f"
}

ovpn_cli_menu() {
    while true; do
        load_config
        ensure_ovpn_dirs
        local ovpn_inst=0
        is_ovpn_installed && ovpn_inst=1
        local inst_disp="⚪ Not Installed (0 MB)"
        [ "$ovpn_inst" -eq 1 ] && inst_disp="🟢 Installed (openvpn)"
        local act_disp="⚪ Disconnected"
        if is_ovpn_active; then
            act_disp="🟢 ACTIVE (tun_ovpn UP)"
        elif is_tunnel_active; then
            act_disp="⚪ Standby (WireGuard®)"
        fi
        local proto=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
        local fb=$(get_config_value "OVPN_STEALTH_FALLBACK" "0")
        local fb_disp="⚪ Off"
        [ "$fb" = "1" ] && fb_disp="🟢 Armed (TCP :443)"
        local cred_disp="🔴 Not Set"
        ovpn_has_credentials "${PROVIDER:-nordvpn}" && cred_disp="🟢 Sealed in Vault"
        local act_prof=$(get_config_value "OVPN_ACTIVE_PROFILE" "none")
        local act_prof_disp=$(_ovpn_ellipsize_name "$act_prof" 27)

        clear_screen
        hr
        echo "   🛡️  STEALTH 443 TUNNEL (OPENVPN®)    "
        echo " Tabs: [○ WireGuard] [● OpenVPN] (T)"
        hr
        echo " Engine Pkg  : ${inst_disp}"
        echo " Tunnel State: ${act_disp}"
        echo " Protocol    : ${proto}"
        echo " TCP Fallback: ${fb_disp}"
        echo " Vault Creds : ${cred_disp}"
        echo " Profile     : ${act_prof_disp}"
        hr
        if [ "$ovpn_inst" -eq 1 ]; then
            echo "  1) ⚡ Connect Tunnel (OpenVPN®)"
            echo "  2) 🛑 Disconnect Tunnel (OpenVPN®)"
            echo "  3) 🔄 Switch Protocol Mode"
            echo "  4) 🛡️  Auto TCP :443 Stealth Fallback"
            echo "  5) 📁 Manage .ovpn Profiles (Import)"
            echo "  6) 🔐 Vault Service Credentials"
            echo "  7) 📦 Uninstall Package (OpenVPN®)"
        else
            echo "  1) 📥 Install Package (OpenVPN® ~450KB)"
        fi
        echo "  T) 🔄 Switch Tab -> [WireGuard .conf]"
        echo "  K) 🔑 Hardware Vault"
        echo "  W) ✈️  Autopilot Watchdog"
        echo "  S) 🕵️ Stealth & Travel Shield ▸"
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ "$ovpn_inst" -eq 1 ]; then
            printf "Option [0/q back, 1-7, T/K/W/S/J, 00,?]: "
        else
            printf "Option [0/q back, 1, T/K/W/S/J, 00, ?]: "
        fi
        local ch=""
        if ! read_choice ch; then return 0; fi
        case "$ch" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "openvpn"
                ;;
            0|q|Q) return 0 ;;
            00) return 99 2>/dev/null || exit 99 ;;
            [cC]|[tT])
                if [ "${WGOPILOT_FROM_CONFIG_PICKER:-0}" = "1" ]; then
                    return 0
                fi
                local _prev_fo="${WGOPILOT_FROM_OVPN_ENGINE:-0}"
                export WGOPILOT_FROM_OVPN_ENGINE=1
                launch_tool configs-list
                local _cl_rc=$?
                export WGOPILOT_FROM_OVPN_ENGINE="$_prev_fo"
                [ "$_cl_rc" -eq 99 ] && return 99
                ;;
            [kK])
                launch_tool settings-vault
                [ $? -eq 99 ] && return 99
                ;;
            [wW])
                launch_tool maint-autopilot
                [ $? -eq 99 ] && return 99
                ;;
            [sS])
                sh "${HELPERS_DIR}/censorship_shield.sh" --menu
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu ovpn "OpenVPN Engine"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                if [ "$ovpn_inst" -eq 0 ]; then
                    echo "Installing openvpn-openssl + kmod-tun..."
                    local _pkg_out=""
                    _pkg_out=$(ovpn_manage_pkg install)
                    ovpn_print_cli_result "$_pkg_out" "$?"
                    pause "Press Enter to continue..."
                else
                    local _conn_proto="$proto"
                    case "$_conn_proto" in
                        openvpn_udp|openvpn_tcp) ;;
                        *)
                            echo "Select OpenVPN® protocol:"
                            echo "  1) UDP (Faster, default)"
                            echo "  2) TCP :443 (Stealth / bypass)"
                            printf "Choice [1-2, Enter=1, 0/q cancel]: "
                            local _pc=""
                            if ! read_choice _pc; then continue; fi
                            case "$_pc" in
                                ""|1|udp|UDP) _conn_proto="openvpn_udp" ;;
                                2|tcp|TCP|443) _conn_proto="openvpn_tcp" ;;
                                0|q|Q) echo "⏩ Cancelled."; sleep 1; continue ;;
                                *) _conn_proto="openvpn_udp" ;;
                            esac
                            ;;
                    esac
                    echo "⏳ Connecting tunnel via OpenVPN®..."
                    local _up_out=""
                    _up_out=$(ovpn_up "" "$_conn_proto")
                    ovpn_print_cli_result "$_up_out" "$?"
                    pause "Press Enter to continue..."
                fi
                ;;
            2)
                [ "$ovpn_inst" -eq 1 ] || continue
                local _dn_mode="intentional_down"
                local _wg_ep_chk
                _wg_ep_chk=$(uci -q get "network.${INTERFACE:-wgopilot}.endpoint_host" 2>/dev/null)
                if is_ovpn_active && [ -n "$_wg_ep_chk" ] && { [ -f /tmp/wgopilot_wg_session.bak ] || [ -f /tmp/wgopilot_pre_ovpn_session ]; }; then
                    if confirm_prompt "Switch back to WireGuard®?" "n"; then
                        _dn_mode=""
                    fi
                fi
                local _dn_out=""
                _dn_out=$(ovpn_down "$_dn_mode")
                ovpn_print_cli_result "$_dn_out" "$?"
                pause "Press Enter to continue..."
                ;;
            3)
                [ "$ovpn_inst" -eq 1 ] || continue
                local next_proto="openvpn_udp"
                case "$proto" in
                    wireguard) next_proto="openvpn_udp" ;;
                    openvpn_udp) next_proto="openvpn_tcp" ;;
                    *) next_proto="wireguard" ;;
                esac
                set_config_value "TUNNEL_PROTOCOL" "$next_proto"
                print_change "Protocol" "$proto" "$next_proto"
                if [ "$next_proto" != "wireguard" ] && is_ovpn_active; then
                    if confirm_prompt "Reconnect tunnel for OpenVPN® now?" "y"; then
                        local _rc_out=""
                        _rc_out=$(ovpn_up "" "$next_proto")
                        ovpn_print_cli_result "$_rc_out" "$?"
                        pause "Press Enter to continue..."
                    fi
                fi
                ;;
            4)
                [ "$ovpn_inst" -eq 1 ] || continue
                if [ "$fb" = "1" ]; then
                    set_config_value "OVPN_STEALTH_FALLBACK" "0"
                    print_change "TCP :443 Fallback" "Armed" "Off"
                    echo "✓ Auto TCP :443 fallback disabled."
                else
                    set_config_value "OVPN_STEALTH_FALLBACK" "1"
                    print_change "TCP :443 Fallback" "Off" "Armed"
                    echo "⏳ Seeding TCP :443 .ovpn profile..."
                    if ovpn_ensure_default_profile "openvpn_tcp" >/dev/null 2>&1; then
                        echo "✓ Armed & TCP :443 profile ready."
                    else
                        echo "✓ Armed (import/seed .tcp443.ovpn)."
                    fi
                fi
                pause "Press Enter to continue..."
                ;;
            5)
                [ "$ovpn_inst" -eq 1 ] || continue
                ovpn_profiles_menu
                [ $? -eq 99 ] && return 99
                ;;
            6)
                [ "$ovpn_inst" -eq 1 ] || continue
                local ou="" op="" _cr_out="" _cp="${PROVIDER:-nordvpn}"
                echo "Options: username, D delete, 0/q cancel"
                printf "Username [D delete, 0/q cancel]: "
                read_choice ou || continue
                case "$ou" in
                    ""|0|q|Q)
                        echo "⏩ Cancelled."
                        sleep 1
                        continue
                        ;;
                    d|D|del|delete)
                        if confirm_prompt "Delete Vault creds for ${_cp}?" "n"; then
                            _cr_out=$(ovpn_delete_credentials "$_cp")
                            ovpn_print_cli_result "$_cr_out" "$?"
                        else
                            echo "⏩ Cancelled."
                        fi
                        pause "Press Enter to continue..."
                        continue
                        ;;
                esac
                printf "Password [Enter/0/q cancel]: "
                stty -echo 2>/dev/null
                IFS= read -r op || { stty echo 2>/dev/null; echo ""; continue; }
                stty echo 2>/dev/null
                echo ""
                op=$(printf '%s' "$op" | tr -d '\r')
                case "$op" in
                    ""|0|q|Q)
                        unset -v ou op
                        echo "⏩ Cancelled."
                        sleep 1
                        continue
                        ;;
                esac
                _cr_out=$(WGOPILOT_SECRET_PAYLOAD="$op" ovpn_save_credentials "$_cp" "$ou" "@env")
                unset -v ou op
                ovpn_print_cli_result "$_cr_out" "$?"
                pause "Press Enter to continue..."
                ;;
            7)
                [ "$ovpn_inst" -eq 1 ] || continue
                if [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ] || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
                    echo "⚠ Inbound server for OpenVPN® is running!"
                    echo "  It will be stopped before uninstall."
                fi
                echo "Note: .ovpn profiles & Vault creds"
                echo "      are preserved by default."
                if confirm_prompt "Uninstall OpenVPN® package from router?" "n"; then
                    local _purge_ovpn=""
                    if confirm_prompt "Also remove .ovpn profiles & Vault creds?" "n"; then
                        if confirm_prompt "Copy .ovpn backup to /tmp/wgopilot_ovpn_backup first?" "y"; then
                            mkdir -p /tmp/wgopilot_ovpn_backup 2>/dev/null
                            chmod 700 /tmp/wgopilot_ovpn_backup 2>/dev/null
                            [ -d "$OVPN_BASE_DIR" ] && cp -a "${OVPN_BASE_DIR}/." /tmp/wgopilot_ovpn_backup/ 2>/dev/null || true
                            echo "✓ Backup: /tmp/wgopilot_ovpn_backup"
                        fi
                        _purge_ovpn="1"
                    fi
                    local _pkg_out=""
                    _pkg_out=$(ovpn_manage_pkg remove "$_purge_ovpn")
                    ovpn_print_cli_result "$_pkg_out" "$?"
                else
                    echo "⏩ Cancelled."
                fi
                pause "Press Enter to continue..."
                ;;
        esac
    done
}

# Backward-compatible function aliases for CLI and external callers
save_config_value() { set_config_value "$@"; }
ovpn_pkg_manage() { ovpn_manage_pkg "$@"; }
ovpn_connect() { ovpn_up "$@"; }
ovpn_disconnect() { ovpn_down "$@"; }
ovpn_restart() {
    local _rst_prof="${1:-$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")}"
    _OVPN_KEEP_WG_BAK=1 ovpn_disconnect "pre_up" >/dev/null 2>&1
    ovpn_connect "$_rst_prof"
}

ovpn_ensure_default_profile() {
    ensure_ovpn_dirs
    local req_proto="${1:-$(get_config_value "TUNNEL_PROTOCOL" "openvpn_tcp")}"
    case "$req_proto" in
        openvpn_udp|udp) req_proto="openvpn_udp" ;;
        *) req_proto="openvpn_tcp" ;;
    esac
    local eff_prov existing_ovpn=""
    eff_prov=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
    [ -z "$eff_prov" ] && eff_prov="nordvpn"
    mkdir -p "${OVPN_BASE_DIR}/${eff_prov}" 2>/dev/null
    if [ "$req_proto" = "openvpn_udp" ]; then
        existing_ovpn=$(find "${OVPN_BASE_DIR}/${eff_prov}" -type f -name "*.udp*.ovpn" 2>/dev/null | sort | head -n1)
        if [ -z "$existing_ovpn" ] && [ "$eff_prov" != "nordvpn" ]; then
            existing_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "openvpn_udp")
        fi
    else
        existing_ovpn=$(find "${OVPN_BASE_DIR}/${eff_prov}" -type f -name "*.tcp*.ovpn" 2>/dev/null | sort | head -n1)
        if [ -z "$existing_ovpn" ] && [ "$eff_prov" != "nordvpn" ]; then
            existing_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "openvpn_tcp")
        fi
    fi
    if [ -z "$existing_ovpn" ]; then
        local rem_host _act_ip _mapped_h _p_sc _rec_h seed_target _ovpn_ca_flag
        rem_host=$(get_active_session_var "ACTIVE_HOSTNAME" "")
        if [ -z "$rem_host" ] && [ -f "/tmp/wgopilot_standby.conf" ]; then
            rem_host=$(awk -F'=' '/^(STANDBY_HOST|HOST)=/ {print $2; exit}' /tmp/wgopilot_standby.conf 2>/dev/null)
            rem_host="${rem_host%.conf}"
        fi
        if [ "$eff_prov" = "nordvpn" ] && { echo "$rem_host" | grep -qE '(\.wg\.nordhold\.net$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$)'; }; then
            _act_ip=$(get_active_session_var "ACTIVE_IP" "$(uci -q get network.${INTERFACE:-wgopilot}.endpoint_host)")
            case "$_act_ip" in *:*) _act_ip="${_act_ip%%:*}" ;; esac
            if [ -n "$_act_ip" ] && ls "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt >/dev/null 2>&1; then
                _mapped_h=$(awk -F'|' -v ip="$_act_ip" 'NR > 1 && $3 == ip && $2 != "" {print $2; exit}' "${DIR_CACHE:-/tmp/wgopilot_cache}"/nord_servers_*.txt 2>/dev/null)
                [ -n "$_mapped_h" ] && rem_host="$_mapped_h"
            fi
        fi
        if [ -z "$rem_host" ] || echo "$rem_host" | grep -qE '(\.wg\.nordhold\.net$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$)'; then
            local _act_city _act_cc
            _act_city=$(get_active_session_var "ACTIVE_CITY" "")
            _act_cc=$(get_active_session_var "ACTIVE_COUNTRY_CODE" "")
            case "$_act_city" in
                *:*) [ -z "$_act_cc" ] && _act_cc="${_act_city#*:}"; _act_city="${_act_city%%:*}" ;;
            esac
            [ "$_act_city" = "custom" ] || [ "$_act_city" = "saved" ] && _act_city=""
            _p_sc=$(get_provider_script "$eff_prov" 2>/dev/null)
            [ "$eff_prov" = "nordvpn" ] && [ -f "${HELPERS_DIR}/providers/nordvpn.sh" ] && _p_sc="${HELPERS_DIR}/providers/nordvpn.sh"
            if [ -f "$_p_sc" ]; then
                _rec_h=""
                if [ -n "$_act_city" ]; then
                    _rec_h=$(sh "$_p_sc" get_recommended "city_id" "$_act_city" 1 2>/dev/null | sed -n 's/^HOSTNAME=//p' | head -n 1)
                    echo "$_rec_h" | grep -qE '(\.wg\.nordhold\.net$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$)' && _rec_h=""
                fi
                if [ -z "$_rec_h" ] && [ -n "$_act_cc" ]; then
                    _rec_h=$(sh "$_p_sc" get_recommended "country_id" "$_act_cc" 1 2>/dev/null | sed -n 's/^HOSTNAME=//p' | head -n 1)
                    echo "$_rec_h" | grep -qE '(\.wg\.nordhold\.net$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$)' && _rec_h=""
                fi
                if [ -z "$_rec_h" ]; then
                    _rec_h=$(sh "$_p_sc" get_recommended "" "" 1 2>/dev/null | sed -n 's/^HOSTNAME=//p' | head -n 1)
                fi
                [ -n "$_rec_h" ] && rem_host="$_rec_h"
            fi
        fi
        [ -z "$rem_host" ] && rem_host=$(uci -q get network.${INTERFACE:-wgopilot}.endpoint_host)
        if [ "$eff_prov" = "nordvpn" ] && echo "$rem_host" | grep -qE '(\.wg\.nordhold\.net$|^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$)'; then
            _rec_h=$(sh "${HELPERS_DIR}/providers/nordvpn.sh" get_recommended "" "" 1 2>/dev/null | sed -n 's/^HOSTNAME=//p' | head -n 1)
            [ -n "$_rec_h" ] && rem_host="$_rec_h"
        fi
        if [ -z "$rem_host" ]; then
            existing_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "$req_proto")
            [ -n "$existing_ovpn" ] && [ -f "$existing_ovpn" ] && return 0
            return 1
        fi
        local _seed_url=""
        if [ "$req_proto" = "openvpn_udp" ]; then
            seed_target="${OVPN_BASE_DIR}/${eff_prov}/${rem_host}.udp1194.ovpn"
            _seed_url="https://downloads.nordcdn.com/configs/files/ovpn_udp/servers/${rem_host}.udp.ovpn"
        else
            seed_target="${OVPN_BASE_DIR}/${eff_prov}/${rem_host}.tcp443.ovpn"
            _seed_url="https://downloads.nordcdn.com/configs/files/ovpn_tcp/servers/${rem_host}.tcp.ovpn"
        fi
        local _tmp_seed="/tmp/wgopilot_seed_ovpn.$$.ovpn"
        local _seed_u=$(umask)
        umask 077
        : > "$_tmp_seed" 2>/dev/null
        chmod 600 "$_tmp_seed" 2>/dev/null
        umask "$_seed_u"
        if [ "$eff_prov" = "nordvpn" ]; then
            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                logger -t wgopilot "OpenVPN seed download aborted: missing /etc/ssl/certs/ca-certificates.crt (install ca-bundle)" 2>/dev/null
                rm -f "$_tmp_seed" 2>/dev/null
                existing_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "$req_proto")
                [ -n "$existing_ovpn" ] && [ -f "$existing_ovpn" ] && return 0
                return 1
            fi
            if command -v curl >/dev/null 2>&1; then
                curl -sSL --connect-timeout 4 --max-time 10 "$_seed_url" -o "$_tmp_seed" 2>/dev/null || true
            elif command -v http_download >/dev/null 2>&1; then
                http_download "$_seed_url" "$_tmp_seed" 10 2>/dev/null || true
            elif command -v uclient-fetch >/dev/null 2>&1; then
                uclient-fetch -q -T 10 -O "$_tmp_seed" "$_seed_url" 2>/dev/null || true
            fi
        fi
        if [ -s "$_tmp_seed" ] && grep -q '<ca>' "$_tmp_seed" 2>/dev/null; then
            ovpn_import_profile "$(basename "$seed_target")" "$eff_prov" "$_tmp_seed" >/dev/null 2>&1 || true
            rm -f "$_tmp_seed" 2>/dev/null
        else
            rm -f "$_tmp_seed" 2>/dev/null
            existing_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "$req_proto")
            [ -n "$existing_ovpn" ] && [ -f "$existing_ovpn" ] && return 0
            return 1
        fi
        if [ ! -s "$seed_target" ]; then
            seed_target=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${eff_prov}" "$req_proto")
        fi
        if [ -z "$seed_target" ] || [ ! -s "$seed_target" ] || ! grep -q '<ca>' "$seed_target" 2>/dev/null; then
            return 1
        fi
        chmod 600 "$seed_target" 2>/dev/null
        save_config_value "OVPN_ACTIVE_PROFILE" "$(basename "$seed_target")"
        save_config_value "ACTIVE_OVPN_PROFILE" "$(basename "$seed_target")"
        existing_ovpn="$seed_target"
    fi
    [ -n "$existing_ovpn" ] && [ -f "$existing_ovpn" ]
}

_ovpn_print_status_cli() {
    _st_json=$(ovpn_status_json)
    _st_rc=$?
    _st_inst="Not Installed"
    printf '%s' "$_st_json" | grep -q '"installed":true' && _st_inst="Installed"
    _st_act="Standby / Down"
    printf '%s' "$_st_json" | grep -q '"active":true' && _st_act="ACTIVE (tun_ovpn UP)"
    _st_proto=$(printf '%s' "$_st_json" | sed -n 's/.*"protocol":"\([^"]*\)".*/\1/p')
    _st_fb="Off"
    printf '%s' "$_st_json" | grep -q '"stealth_fallback":true' && _st_fb="Armed (TCP :443)"
    _st_cred="Not Set"
    printf '%s' "$_st_json" | grep -q '"has_credentials":true' && _st_cred="Sealed in Vault"
    _st_prof=$(printf '%s' "$_st_json" | sed -n 's/.*"active_profile":"\([^"]*\)".*/\1/p')
    _st_ip=$(printf '%s' "$_st_json" | sed -n 's/.*"internal_ip":"\([^"]*\)".*/\1/p')
    echo "OpenVPN® Engine: ${_st_inst}"
    echo "Tunnel State   : ${_st_act}"
    echo "Protocol       : ${_st_proto:-wireguard}"
    echo "TCP Fallback   : ${_st_fb}"
    echo "Vault Creds    : ${_st_cred}"
    echo "Profile        : ${_st_prof:-none}"
    [ -n "$_st_ip" ] && echo "Tunnel IP      : ${_st_ip}"
    return "$_st_rc"
}

_ovpn_cmd="$1"
_ovpn_want_json=0
_ovpn_assume_yes=0
_ovpn_purge_data=0
case "$_ovpn_cmd" in
    --*) _ovpn_want_json=1 ;;
esac
_ovpn_a2=""
_ovpn_a3=""
_ovpn_a4=""
_ovpn_pos_i=0
for _ovpn_arg in "$2" "$3" "$4" "$5"; do
    case "$_ovpn_arg" in
        --json) _ovpn_want_json=1 ;;
        --yes|-y) _ovpn_assume_yes=1 ;;
        --remove-data|remove-data) _ovpn_purge_data=1 ;;
        "") ;;
        *)
            _ovpn_pos_i=$((_ovpn_pos_i + 1))
            case "$_ovpn_pos_i" in
                1) _ovpn_a2="$_ovpn_arg" ;;
                2) _ovpn_a3="$_ovpn_arg" ;;
                3) _ovpn_a4="$_ovpn_arg" ;;
            esac
            ;;
    esac
done

case "$_ovpn_cmd" in
    --status-json) ovpn_status_json ;;
    status|--status)
        if [ "$_ovpn_want_json" = "1" ]; then
            ovpn_status_json
        else
            _ovpn_print_status_cli
        fi
        ;;
    install|--install)
        _o=$(ovpn_pkg_manage install); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    remove|uninstall|--remove|--uninstall)
        if [ "$_ovpn_want_json" != "1" ] && [ "$_ovpn_assume_yes" != "1" ] && [ -t 0 ]; then
            if [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ] || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
                echo "⚠ Inbound server for OpenVPN® is running!"
                echo "  It will be stopped before uninstall."
            fi
            if [ "$_ovpn_purge_data" = "1" ]; then
                echo "⚠ Data cleanup enabled: .ovpn files &"
                echo "  Vault credentials WILL be removed!"
            else
                echo "Note: .ovpn profiles & Vault creds"
                echo "      are preserved by default."
            fi
            if command -v confirm_prompt >/dev/null 2>&1; then
                if ! confirm_prompt "Uninstall OpenVPN® package from router?" "n"; then
                    echo "⏩ Cancelled."
                    exit 0
                fi
            else
                printf "Uninstall OpenVPN® package? [y/N]: "
                IFS= read -r _ovpn_cfm || _ovpn_cfm="n"
                case "$_ovpn_cfm" in
                    y|Y|yes|YES) ;;
                    *) echo "⏩ Cancelled."; exit 0 ;;
                esac
            fi
        fi
        _o=$(ovpn_pkg_manage remove "$_ovpn_purge_data"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --pkg|pkg)
        _pkg_p="$_ovpn_purge_data"
        [ "$_ovpn_a3" = "1" ] || [ "$_ovpn_a3" = "true" ] && _pkg_p=1
        _o=$(ovpn_pkg_manage "$_ovpn_a2" "$_pkg_p"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --save-creds|save-creds)
        _o=$(ovpn_save_credentials "$_ovpn_a2" "$_ovpn_a3" "$_ovpn_a4"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --del-creds|del-creds)
        _o=$(ovpn_delete_credentials "$_ovpn_a2"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --import|import)
        _o=$(ovpn_import_profile "$_ovpn_a2" "$_ovpn_a3" "$_ovpn_a4"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --delete|delete)
        _o=$(ovpn_delete_profile "$_ovpn_a2"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    connect|--connect|--up|up|on)
        _o=$(ovpn_connect "$_ovpn_a2" "$_ovpn_a3"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    restart|--restart)
        _o=$(ovpn_restart "$_ovpn_a2"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    disconnect|--disconnect|--down|down|off)
        _o=$(ovpn_disconnect "$_ovpn_a2"); _r=$?
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_o" || ovpn_print_cli_result "$_o" "$_r"
        exit "$_r"
        ;;
    --set-protocol|protocol)
        _req_p="$_ovpn_a2"
        case "$_req_p" in
            wireguard|openvpn_udp|openvpn_tcp) ;;
            *)
                printf '{"status":"error","message":"Invalid tunnel protocol. Use wireguard, openvpn_udp, or openvpn_tcp."}\n'
                exit 1
                ;;
        esac
        _req_fb="$_ovpn_a3"
        pref_profile="$_ovpn_a4"
        _prev_tp=$(get_config_value "TUNNEL_PROTOCOL" "wireguard")
        _was_active=0
        if is_tunnel_active || is_ovpn_active; then
            _was_active=1
        fi
        if [ -n "$_req_fb" ]; then
            case "$_req_fb" in
                0|1) save_config_value "OVPN_STEALTH_FALLBACK" "$_req_fb" ;;
                *.ovpn) [ -z "$pref_profile" ] && pref_profile="$_req_fb" ;;
            esac
        fi
        if [ -n "$pref_profile" ]; then
            pref_profile=$(printf '%s' "$pref_profile" | tr -cd 'a-zA-Z0-9._/-')
            set_config_value "OVPN_ACTIVE_PROFILE" "$pref_profile"
            set_config_value "ACTIVE_OVPN_PROFILE" "$pref_profile"
        fi
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "PROTOCOL_SWITCH" "$_req_p" "Switched active tunnel protocol to ${_req_p}"
        if [ "$_req_p" = "wireguard" ]; then
            save_config_value "TUNNEL_PROTOCOL" "$_req_p"
            set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
            set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
            set_config_value "ACTIVE_TUNNEL_PROTO" "wg"
            if is_ovpn_active; then
                ovpn_down "pre_up" >/dev/null 2>&1
                ( ( trap - EXIT INT TERM; export WGOPILOT_NO_TUI=1; _OVPN_OWN_LOCK=0; _OVPN_OWN_AUTH=0; connect_vpn >/dev/null 2>&1 || logger -t wgopilot -p user.err "setTunnelProtocol background WireGuard reconnect failed"; rm -f /tmp/wgopilot_drift.json /tmp/wgopilot_settings.cache /tmp/wgopilot_status.cache /tmp/wgopilot_geo.cache 2>/dev/null ) </dev/null >/dev/null 2>&1 & )
                printf '{"status":"ok","protocol":"wireguard","reconnecting":true,"connected":false,"message":"Closing OpenVPN® and reconnecting via WireGuard®..."}\n'
            else
                printf '{"status":"ok","protocol":"wireguard","message":"Tunnel protocol set to wireguard"}\n'
            fi
        elif [ "$_req_p" = "openvpn_udp" ] || [ "$_req_p" = "openvpn_tcp" ]; then
            if [ "$_was_active" -eq 1 ]; then
                if ! is_ovpn_installed; then
                    set_config_value "TUNNEL_PROTOCOL" "$_prev_tp"
                    printf '{"status":"error","message":"OpenVPN Engine is not installed yet. Install OpenVPN Engine first."}\n'
                    exit 1
                fi
                ovpn_ensure_default_profile "$_req_p"
                _target_ovpn=""
                _cur_prov=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
                [ -z "$_cur_prov" ] && _cur_prov="nordvpn"
                if [ -n "$pref_profile" ]; then
                    _target_ovpn=$(find "$OVPN_BASE_DIR" -type f -name "$(basename "$pref_profile")" 2>/dev/null | head -n1)
                else
                    _saved_pref=$(get_config_value "OVPN_ACTIVE_PROFILE" "$(get_config_value "ACTIVE_OVPN_PROFILE" "")")
                    if [ -n "$_saved_pref" ]; then
                        _target_ovpn=$(find "${OVPN_BASE_DIR}/${_cur_prov}" -type f -name "$(basename "$_saved_pref")" 2>/dev/null | head -n1)
                    fi
                    if [ -n "$_target_ovpn" ]; then
                        case "${_req_p}:$(basename "$_target_ovpn")" in
                            openvpn_udp:*.tcp*.ovpn|openvpn_tcp:*.udp*.ovpn)
                                _proto_match=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${_cur_prov}" "$_req_p")
                                [ -n "$_proto_match" ] && _target_ovpn="$_proto_match"
                                ;;
                        esac
                    fi
                    if [ -z "$_target_ovpn" ]; then
                        _target_ovpn=$(_ovpn_find_profile_for_proto "${OVPN_BASE_DIR}/${_cur_prov}" "$_req_p")
                    fi
                    if [ -z "$_target_ovpn" ] && [ -n "$_saved_pref" ]; then
                        _target_ovpn=$(find "${OVPN_BASE_DIR}/custom" -type f -name "$(basename "$_saved_pref")" 2>/dev/null | head -n1)
                    fi
                    [ -n "$_target_ovpn" ] && pref_profile=$(basename "$_target_ovpn")
                fi
                _up_out=""
                _up_rc=1
                if [ -n "$_target_ovpn" ] && [ -f "$_target_ovpn" ]; then
                    _up_out=$(WGOPILOT_CLEAR_STEALTH_FALLBACK=1 ovpn_up "$pref_profile" "$_req_p" 2>/dev/null)
                    _up_rc=$?
                else
                    _up_out='{"status":"error","message":"No .ovpn profile found. Import or seed an OpenVPN profile first."}'
                fi
                if [ "$_up_rc" -ne 0 ] || ! is_ovpn_active; then
                    set_config_value "TUNNEL_PROTOCOL" "$_prev_tp"
                    case "$_up_out" in
                        *'"status":"error"'*) printf '%s\n' "$_up_out" ;;
                        *) printf '{"status":"error","message":"Failed to connect OpenVPN (%s); restored TUNNEL_PROTOCOL to %s."}\n' "$(jesc "$_req_p")" "$(jesc "$_prev_tp")" ;;
                    esac
                    exit 1
                fi
            else
                save_config_value "TUNNEL_PROTOCOL" "$_req_p"
                set_config_value "STEALTH_FALLBACK_ACTIVE" "0"
                set_active_session_var "STEALTH_FALLBACK_ACTIVE" "0"
            fi
            _ov_act="false"
            is_ovpn_active && _ov_act="true"
            printf '{"status":"ok","protocol":"%s","connected":%s,"message":"Tunnel protocol set to %s"}\n' "$(jesc "$_req_p")" "$_ov_act" "$(jesc "$_req_p")"
        else
            printf '{"status":"ok","protocol":"%s","message":"Tunnel protocol set to %s"}\n' "$(jesc "$_req_p")" "$(jesc "$_req_p")"
        fi
        ;;
    --set-fallback|fallback)
        case "$_ovpn_a2" in
            0|1) ;;
            *)
                _fb_err='{"status":"error","message":"Invalid stealth fallback value. Use 0 or 1."}'
                [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_fb_err" || ovpn_print_cli_result "$_fb_err" 1
                exit 1
                ;;
        esac
        save_config_value "OVPN_STEALTH_FALLBACK" "$_ovpn_a2"
        if [ "$_ovpn_a2" = "1" ] && command -v openvpn >/dev/null 2>&1; then
            ( ( trap - EXIT INT TERM; ovpn_ensure_default_profile "openvpn_tcp" >/dev/null 2>&1 ) </dev/null >/dev/null 2>&1 & )
        fi
        _fb_ok=$(printf '{"status":"ok","stealth_fallback":%s,"message":"Autopilot TCP :443 Stealth Fallback updated."}' "$([ "$_ovpn_a2" = "1" ] && echo true || echo false)")
        [ "$_ovpn_want_json" = "1" ] && printf '%s\n' "$_fb_ok" || ovpn_print_cli_result "$_fb_ok" 0
        ;;
    --menu|menu|"")
        ovpn_cli_menu
        exit $?
        ;;
esac

