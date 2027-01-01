#!/bin/sh
# ==============================================================================
# Helper: Private Key Manager, Validator, Canary Tester & Token Auto-Fetcher
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

# Ephemeral secret hygiene: purge sensitive variables on any exit or interruption
_KM_LOCK_HELD=0
_KM_PREV_TRAPS=""
_km_cleanup_secrets() {
    unset -v TOKEN NEW_KEY FETCHED_KEY CURR_KEY RAW_KEY f_key gen_priv curr_priv old_key prev_priv tok fetched 2>/dev/null
    rm -f /tmp/wg_key_sync_*.tmp 2>/dev/null
}
_km_release_lock() {
    if [ "${_KM_LOCK_HELD:-0}" = "1" ]; then
        type release_wgopilot_lock >/dev/null 2>&1 && release_wgopilot_lock || rm -rf "${LOCKFILE:-/tmp/wgopilot.lock}.d" "${LOCKFILE:-/tmp/wgopilot.lock}" 2>/dev/null
        _KM_LOCK_HELD=0
    fi
}
_km_on_lock_signal() {
    local _rc="${1:-143}" _saved="$_KM_PREV_TRAPS"
    _km_release_lock
    _km_cleanup_secrets
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    exit "$_rc"
}
_km_arm_lock_traps() {
    _KM_PREV_TRAPS=$(trap 2>/dev/null)
    _KM_LOCK_HELD=1
    trap '_km_release_lock; _km_cleanup_secrets' EXIT
    trap '_km_on_lock_signal 130' INT
    trap '_km_on_lock_signal 143' TERM
    trap '_km_on_lock_signal 129' HUP
}
_km_restore_lock_traps() {
    local _saved="$_KM_PREV_TRAPS"
    _km_release_lock
    trap - EXIT INT TERM HUP
    [ -n "$_saved" ] && eval "$_saved"
    _KM_PREV_TRAPS=""
}
trap '_km_cleanup_secrets' EXIT INT TERM HUP

FETCH_HELPER="${HELPERS_DIR}/fetch_api.sh"
KEY_HISTORY_FILE="/etc/wgopilot/vault/key_history.log"

_km_uci_set_privkey() {
    local _km_if="$1" _km_pk="$2"
    [ -z "$_km_if" ] || [ -z "$_km_pk" ] && return 1
    printf 'set network.%s.private_key=%s\ncommit network\n' "$_km_if" "$_km_pk" | uci -q batch 2>/dev/null
}

archive_key_to_vault() {
    local prov="${1:-${PROVIDER:-nordvpn}}"
    local old_key="$2"
    is_wireguard_private_key_valid "$old_key" || return 0
    local old_u=$(umask)
    umask 077
    mkdir -p "/etc/wgopilot/vault" 2>/dev/null
    chmod 700 "/etc/wgopilot/vault" 2>/dev/null
    # Encrypt the previous private key inside the AES-256 hardware vault instead of plaintext log
    if type vault_store_secret >/dev/null 2>&1; then
        vault_store_secret "${prov}_prev" "$old_key" >/dev/null 2>&1
    fi
    local now_ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local masked_priv="[ENCRYPTED_IN_VAULT]"
    echo "${now_ts}|${prov}|[PROTECTED_PUBKEY]|${masked_priv}" >> "$KEY_HISTORY_FILE" 2>/dev/null
    chmod 600 "$KEY_HISTORY_FILE" 2>/dev/null
    if [ -f "$KEY_HISTORY_FILE" ] && [ "$(wc -l < "$KEY_HISTORY_FILE" 2>/dev/null || echo 0)" -gt 10 ]; then
        local trimmed=$(tail -n 10 "$KEY_HISTORY_FILE" 2>/dev/null)
        echo "$trimmed" > "$KEY_HISTORY_FILE" 2>/dev/null
        chmod 600 "$KEY_HISTORY_FILE" 2>/dev/null
    fi
    umask "$old_u"
}

_verify_rotated_key_or_rollback() {
    local iface="$1"
    local prov="$2"
    local prev_priv="$3"
    local prev_ts="$4"
    local json_mode="${5:-0}"

    if [ "$(uci -q get network.${iface}.disabled 2>/dev/null)" = "1" ] || \
       [ "$(get_config_value "VPN_INTENTIONALLY_DOWN" "0")" = "1" ] || \
       [ -z "$(uci -q get network.${iface}.endpoint_host 2>/dev/null)" ]; then
        return 0
    fi
    if ! uci -q show "network" 2>/dev/null | grep -q "wireguard_${iface}"; then
        return 0
    fi
    if command -v is_wan_physically_up >/dev/null 2>&1; then
        if ! is_wan_physically_up; then
            return 0
        fi
    fi

    local _w=0
    while [ "$_w" -lt 10 ]; do
        if [ "$_w" -eq 1 ] || [ "$_w" -eq 5 ]; then
            ping -c 1 -W 1 -I "$iface" "${PING_PROBE_TARGET:-1.1.1.1}" >/dev/null 2>&1 &
        fi
        local hs
        hs=$(get_handshake_age "" "$iface" 2>/dev/null || echo -1)
        if [ "$hs" -ge 0 ] && [ "$hs" -le 45 ]; then
            return 0
        fi
        sleep 1
        _w=$((_w + 1))
    done

    if [ -n "$prev_priv" ]; then
        _km_uci_set_privkey "$iface" "$prev_priv"
        vault_store_secret "$prov" "$prev_priv"
        [ -n "$prev_ts" ] && set_config_value "KEY_CREATED_AT" "$prev_ts"
        bounce_wireguard "$iface" >/dev/null 2>&1
        type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "warn" "KEY_ROLLBACK" "WireGuard key rotation handshake failed for ${prov}; rolled back to previous key"
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "WARN" "KeyVault:${prov}" "Rotated key handshake failed; rolled back to previous key"
    fi
    return 1
}

rotate_keys_automated() {
    local mode="$1" # --silent or --json or interactive
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local prov="${PROVIDER:-nordvpn}"
    local now_epoch=$(date +%s 2>/dev/null || echo 0)
    local _rot_retry_file="/tmp/wgopilot_key_rot_retry.ts"

    # Throttle silent cron retries for 1 hour after a transient API/offline failure
    if [ "$mode" = "--silent" ] && provider_supports_tokens "$prov" && [ -f "$_rot_retry_file" ]; then
        local _last_rt=0
        read -r _last_rt < "$_rot_retry_file" 2>/dev/null
        _last_rt=$(printf '%s' "$_last_rt" | tr -dc '0-9')
        _last_rt=${_last_rt:-0}
        if [ "$_last_rt" -gt 0 ] && [ $((now_epoch - _last_rt)) -lt 3600 ] 2>/dev/null; then
            return 0
        fi
    fi

    if type acquire_wgopilot_lock >/dev/null 2>&1; then
        if ! acquire_wgopilot_lock "key_rotate" 5; then
            if [ "$mode" = "--json" ]; then
                printf '{"status":"error","rotated":false,"message":"Another WGOPilot operation is currently in progress. Please retry in a moment."}\n'
            elif [ "$mode" != "--silent" ]; then
                echo "⏩ Another WGOPilot operation is in progress. Skipping key rotation."
            fi
            return 1
        fi
        _km_arm_lock_traps
    fi

    local curr_priv=$(uci -q get network.${iface}.private_key)
    local tok=""
    [ -f "/etc/wgopilot/pia_token" ] && [ "$prov" = "pia" ] && tok=$(cat /etc/wgopilot/pia_token 2>/dev/null)
    if [ -z "$tok" ] && type vault_get_secret >/dev/null 2>&1; then
        tok=$(vault_get_secret "${prov}_token" 2>/dev/null)
    fi

    if provider_supports_tokens "$prov" && [ -n "$tok" ]; then
        local prov_script=$(get_provider_script "$prov")
        local fetched=$(WGOPILOT_SECRET_PAYLOAD="$tok" sh "$prov_script" fetch_credentials 2>/dev/null)
        unset -v tok
        local f_key=$(echo "$fetched" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
        [ -z "$f_key" ] && f_key=$(echo "$fetched" | tr -d '\r ' | awk '{print $1}')
        unset -v fetched
        if is_wireguard_private_key_valid "$f_key"; then
            local prev_ts=$(get_config_value "KEY_CREATED_AT" "")
            [ -n "$curr_priv" ] && [ "$curr_priv" != "$f_key" ] && archive_key_to_vault "$prov" "$curr_priv"
            _km_uci_set_privkey "$iface" "$f_key"
            vault_store_secret "$prov" "$f_key"
            set_config_value "KEY_CREATED_AT" "$now_epoch"
            rm -f "$_rot_retry_file" 2>/dev/null
            if ! { [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; }; then
                bounce_wireguard "$iface" >/dev/null 2>&1
                local j_mode=0
                [ "$mode" = "--json" ] && j_mode=1
                if ! _verify_rotated_key_or_rollback "$iface" "$prov" "$curr_priv" "$prev_ts" "$j_mode"; then
                    unset -v f_key curr_priv
                    [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps
                    if [ "$mode" = "--json" ]; then
                        printf '{"status":"error","rolled_back":true,"message":"New key did not complete a WireGuard handshake within 10s; automatically rolled back to previous working key."}\n'
                    elif [ "$mode" != "--silent" ]; then
                        echo "❌ Key rotation failed: No handshake within 10s. Automatically rolled back to previous key."
                    fi
                    return 1
                fi
            fi
            local new_pub=$(echo "$f_key" | wg pubkey 2>/dev/null)
            unset -v f_key curr_priv
            [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps
            type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "KEY_ROTATE" "Automated WireGuard key rotation completed for ${prov}"
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "KEY_ROTATED" "${prov}" "Automated WireGuard key rotation completed"
            if [ "$mode" = "--json" ]; then
                printf '{"status":"ok","rotated":true,"provider":"%s","pubkey":"[PROTECTED_IN_VAULT]","message":"Automated key rotation completed and applied for %s."}\n' \
                    "$prov" "$prov"
            elif [ "$mode" != "--silent" ]; then
                echo "✓ Automated key rotation completed for ${prov} (Public Key verified & protected)."
            fi
            return 0
        fi
        # Transient API / offline error: do NOT fall through to overwriting staged_keypair
        unset -v f_key curr_priv
        printf '%s\n' "$now_epoch" > "$_rot_retry_file" 2>/dev/null
        type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "warn" "KEY_ROTATE_DEFER" "Automated key rotation deferred for ${prov}: provider API did not return a valid key (retrying in 1h)"
        type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "WARN" "KeyVault:${prov}" "Automated key rotation deferred: API/offline error (1h retry cooldown)"
        [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","rotated":false,"deferred":true,"provider":"%s","message":"Automated key rotation deferred for %s: provider API did not return a valid key. Will retry automatically later."}\n' \
                "$prov" "$prov"
        elif [ "$mode" != "--silent" ]; then
            echo "⚠️ Automated key rotation deferred for ${prov}: provider API did not return a valid key (1h cooldown)."
        fi
        return 1
    fi
    unset -v tok

    # Manual-portal staging branch: keep existing staged keypair until user activates it
    local _staged_file="/etc/wgopilot/vault/staged_keypair"
    local _key_created_at=$(get_config_value "KEY_CREATED_AT" "0" | tr -dc '0-9')
    _key_created_at=${_key_created_at:-0}
    if [ -f "$_staged_file" ]; then
        local _existing_staged_at=$(grep '^CREATED_AT=' "$_staged_file" 2>/dev/null | cut -d'=' -f2- | tr -dc '0-9')
        _existing_staged_at=${_existing_staged_at:-0}
        if [ "$_existing_staged_at" -gt 0 ] 2>/dev/null && [ "$_existing_staged_at" -ge "$_key_created_at" ] 2>/dev/null; then
            local _existing_staged_pub=$(grep '^PUBLIC_KEY=' "$_staged_file" 2>/dev/null | cut -d'=' -f2-)
            local _cur_k_staged=$(get_config_value "KEY_STAGED_AT" "0" | tr -dc '0-9')
            _cur_k_staged=${_cur_k_staged:-0}
            [ "$_cur_k_staged" -lt "$_existing_staged_at" ] 2>/dev/null && set_config_value "KEY_STAGED_AT" "$_existing_staged_at"
            unset -v curr_priv
            [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps
            if [ "$mode" = "--json" ]; then
                printf '{"status":"ok","rotated":false,"staged":true,"staged_only":true,"already_staged":true,"provider":"%s","pubkey":"%s","message":"A fresh Curve25519 keypair is already staged in Vault for %s. Register the public key in your provider portal and activate it before generating another."}\n' \
                    "$prov" "$(jesc "${_existing_staged_pub:-[PROTECTED_IN_VAULT]}")" "$prov"
            elif [ "$mode" != "--silent" ]; then
                echo "ℹ️ A staged Curve25519 keypair already exists (pending activation)."
                echo "  Public Key (register in portal):"
                echo "${_existing_staged_pub:-[PROTECTED_IN_VAULT]}"
            fi
            return 0
        fi
    fi

    # Generate fresh local Curve25519 keypair and stage or apply
    local gen_priv=$(wg genkey 2>/dev/null)
    local gen_pub=""
    [ -n "$gen_priv" ] && gen_pub=$(echo "$gen_priv" | wg pubkey 2>/dev/null)
    if ! is_wireguard_private_key_valid "$gen_priv"; then
        unset -v gen_priv curr_priv
        [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps
        [ "$mode" = "--json" ] && printf '{"status":"error","rotated":false,"message":"Failed to generate Curve25519 keypair."}\n'
        return 1
    fi

    local old_u=$(umask)
    umask 077
    mkdir -p "/etc/wgopilot/vault" 2>/dev/null
    chmod 700 "/etc/wgopilot/vault" 2>/dev/null
    if type vault_store_secret >/dev/null 2>&1; then
        vault_store_secret "${prov}_staged" "$gen_priv" >/dev/null 2>&1
    fi
    local _sk_tmp="${_staged_file}.tmp.$$"
    {
        echo "PRIVATE_KEY=[ENCRYPTED_IN_VAULT]"
        echo "PUBLIC_KEY=${gen_pub:-[PROTECTED_IN_VAULT]}"
        echo "CREATED_AT=${now_epoch}"
    } > "$_sk_tmp"
    chmod 600 "$_sk_tmp" 2>/dev/null
    mv -f "$_sk_tmp" "$_staged_file" 2>/dev/null || rm -f "$_sk_tmp" 2>/dev/null
    umask "$old_u"
    set_config_value "KEY_STAGED_AT" "$now_epoch"
    unset -v gen_priv curr_priv
    [ "${_KM_LOCK_HELD:-0}" = "1" ] && _km_restore_lock_traps

    type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "KEY_STAGE" "Generated fresh Curve25519 keypair for ${prov} (staged for manual portal registration)"
    if [ "$mode" = "--json" ]; then
        printf '{"status":"ok","rotated":false,"staged":true,"staged_only":true,"provider":"%s","pubkey":"%s","message":"Generated fresh Curve25519 keypair in Vault for %s. Register the public key in your provider portal before activating."}\n' \
            "$prov" "$(jesc "${gen_pub:-[PROTECTED_IN_VAULT]}")" "$prov"
    elif [ "$mode" != "--silent" ]; then
        echo "✓ Fresh Curve25519 keypair staged!"
        echo "  Public Key (register in portal):"
        echo "${gen_pub}"
    fi
    unset -v gen_pub
    return 0
}

# Canary Test against a reliable reference endpoint
run_canary_test() {
    clear_screen
    hr
    echo "   🔍  CANARY KEY INTEGRITY TEST 🔍       "
    hr
    echo "Testing key with canary endpoint..."
    echo ""

    local CANARY_HOST=""
    local CANARY_KEY=""
    local CANARY_PORT=""
    local p_sc="${PROVIDER_SCRIPT:-$(get_provider_script "${PROVIDER:-nordvpn}")}"
    if [ -f "$p_sc" ]; then
        local rec_out
        rec_out=$(sh "$p_sc" get_recommended "" "" 1 2>/dev/null)
        local rec_ip rec_ep rec_pk
        rec_ip=$(printf '%s\n' "$rec_out" | grep '^IP=' | head -n1 | cut -d'=' -f2-)
        rec_ep=$(printf '%s\n' "$rec_out" | grep '^ENDPOINT=' | head -n1 | cut -d'=' -f2-)
        rec_pk=$(printf '%s\n' "$rec_out" | grep '^PUBKEY=' | head -n1 | cut -d'=' -f2-)
        [ -z "$rec_ip" ] && [ -n "$rec_ep" ] && rec_ip=$(parse_endpoint_host "$rec_ep")
        [ -n "$rec_ep" ] && CANARY_PORT=$(parse_endpoint_port "$rec_ep")
        if [ -n "$rec_ip" ] && [ -n "$rec_pk" ]; then
            CANARY_HOST="$rec_ip"
            CANARY_KEY="$rec_pk"
        fi
    fi
    if [ -z "$CANARY_HOST" ] || [ -z "$CANARY_KEY" ]; then
        if [ "${PROVIDER:-nordvpn}" = "nordvpn" ]; then
            CANARY_HOST="185.245.87.59"
            CANARY_KEY="V1WC7wt34kcSDyqPuUhN56NJ0v+GlqY9TwZR5WlzzB4="
        else
            CANARY_HOST=$(uci -q get network.${INTERFACE}.endpoint_host)
            CANARY_KEY=$(uci -q get network.${INTERFACE}.public_key)
        fi
    fi
    [ -z "$CANARY_PORT" ] && [ -f "$p_sc" ] && CANARY_PORT=$(sh "$p_sc" get_default_port 2>/dev/null)
    [ -z "$CANARY_PORT" ] && CANARY_PORT=$(uci -q get network.${INTERFACE}.endpoint_port)
    CANARY_PORT="${CANARY_PORT:-51820}"

    local curr_host=$(uci -q get network.${INTERFACE}.endpoint_host)
    local curr_port=$(uci -q get network.${INTERFACE}.endpoint_port)
    local curr_key=$(uci -q get network.${INTERFACE}.public_key)
    local curr_p_host=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_host 2>/dev/null)
    local curr_p_port=$(uci -q get network.@wireguard_${INTERFACE}[0].endpoint_port 2>/dev/null)
    local curr_p_key=$(uci -q get network.@wireguard_${INTERFACE}[0].public_key 2>/dev/null)

    pin_endpoint_route "$CANARY_HOST"

    uci set network.${INTERFACE}.endpoint_host="$CANARY_HOST"
    uci set network.${INTERFACE}.endpoint_port="$CANARY_PORT"
    uci set network.${INTERFACE}.public_key="$CANARY_KEY"
    uci set network.@wireguard_${INTERFACE}[0].endpoint_host="$CANARY_HOST" 2>/dev/null
    uci set network.@wireguard_${INTERFACE}[0].endpoint_port="$CANARY_PORT" 2>/dev/null
    uci set network.@wireguard_${INTERFACE}[0].public_key="$CANARY_KEY" 2>/dev/null
    uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null

    bounce_wireguard "$INTERFACE"
    sleep 2

    local hs_age=$(get_handshake_age "" "$INTERFACE")

    # Restore original configuration
    uci set network.${INTERFACE}.endpoint_host="$curr_host"
    [ -n "$curr_port" ] && uci set network.${INTERFACE}.endpoint_port="$curr_port"
    uci set network.${INTERFACE}.public_key="$curr_key"
    uci set network.@wireguard_${INTERFACE}[0].endpoint_host="${curr_p_host:-$curr_host}" 2>/dev/null
    [ -n "${curr_p_port:-$curr_port}" ] && uci set network.@wireguard_${INTERFACE}[0].endpoint_port="${curr_p_port:-$curr_port}" 2>/dev/null
    uci set network.@wireguard_${INTERFACE}[0].public_key="${curr_p_key:-$curr_key}" 2>/dev/null
    uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null
    clean_stale_routes
    [ -n "$curr_host" ] && pin_endpoint_route "$curr_host"
    bounce_wireguard "$INTERFACE"

    if [ "$hs_age" -ge 0 ] && [ "$hs_age" -le 60 ]; then
        echo "🎉 CANARY TEST PASSED!"
        echo "   • Private key is active & valid."
        echo "   • Canary handshake ok (${hs_age}s ago)."
        echo "   • If a server fails, that server"
        echo "     is offline or in maintenance."
    else
        local net_diag=$(diagnose_network_health)
        local diag_desc=$(echo "$net_diag" | cut -d'|' -f2-)
        local _canary_tok_tip="Download a new WireGuard private key from your provider dashboard and enter it via Option 2."
        if provider_supports_tokens "${PROVIDER:-nordvpn}"; then
            local _canary_tok_lbl
            _canary_tok_lbl=$(get_provider_token_label "${PROVIDER:-nordvpn}" "full")
            _canary_tok_tip="Check/generate your ${_canary_tok_lbl} in your provider dashboard and run Option 3 (Auto-fetch)."
        fi
        display_error_banner \
            "Canary Key Integrity Test Failed" \
            "${diag_desc:-No handshake received from canary reference server ($CANARY_HOST)}" \
            "Your WireGuard Private Key or VPN subscription may be expired or revoked." \
            "$_canary_tok_tip" \
            "Verify that your ISP or mobile hotspot is not blocking WireGuard UDP traffic (port 51820)." \
            "Ensure physical WAN cable/gateway connectivity via $(nav_hint diag)."
    fi
    hr
    pause "Press Enter to return..."
}

sync_saved_profiles_key() {
    local new_key="$1"
    local prov="${2:-${PROVIDER:-nordvpn}}"
    prov=$(echo "$prov" | tr 'A-Z' 'a-z' | tr -d ' ')
    local active_prov=$(echo "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -d ' ')

    [ -z "$new_key" ] && return 0
    if ! is_wireguard_private_key_valid "$new_key"; then
        echo "❌ Refusing to sync invalid WireGuard PrivateKey into saved profiles." >&2
        return 1
    fi
    [ ! -d "$CONFIG_DIR" ] && return 0

    local local_pub=""
    command -v wg >/dev/null 2>&1 && local_pub=$(printf '%s' "$new_key" | wg pubkey 2>/dev/null)

    local cand_file="/tmp/wg_key_sync_$$.tmp"
    rm -f "$cand_file" 2>/dev/null

    # 1. Matches in provider hierarchy: $CONFIG_DIR/$prov/**/*.conf (never inbound_server)
    if [ -d "${CONFIG_DIR}/${prov}" ]; then
        find "${CONFIG_DIR}/${prov}" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null >> "$cand_file"
    fi

    # 2. Top-level / standby / legacy configs matching provider name (or all root/standby configs if active provider; never inbound_server)
    find "$CONFIG_DIR" -type f -name "*.conf" ! -path "*/inbound_server/*" 2>/dev/null | while IFS= read -r f; do
        case "$f" in
            "${CONFIG_DIR}/${prov}/"*) ;;
            *)
                if grep -qi "$prov" "$f" 2>/dev/null; then
                    echo "$f" >> "$cand_file"
                elif [ "$prov" = "$active_prov" ]; then
                    case "$f" in
                        "${CONFIG_DIR}/"*.conf|"${CONFIG_DIR}/standby/"*.conf)
                            echo "$f" >> "$cand_file"
                            ;;
                    esac
                fi
                ;;
        esac
    done

    local count=0
    if [ -s "$cand_file" ]; then
        sort -u "$cand_file" > "${cand_file}.u" 2>/dev/null && mv "${cand_file}.u" "$cand_file"
        count=$(wc -l < "$cand_file" | tr -d ' ')
    fi

    if [ "$count" -gt 0 ]; then
        echo ""
        echo "Found $count saved .conf file(s) on router."
        local valid_pk=0
        local invalid_pk=0
        while IFS= read -r f; do
            [ -f "$f" ] || continue
            local peer_pk=$(parse_conf_value "$f" "PublicKey")
            if [ -n "$peer_pk" ] && [ "${#peer_pk}" -eq 44 ] && echo "$peer_pk" | grep -qE '^[A-Za-z0-9+/]{43}=$' && [ "$peer_pk" != "$local_pub" ]; then
                valid_pk=$((valid_pk + 1))
            else
                invalid_pk=$((invalid_pk + 1))
            fi
        done < "$cand_file"
        if [ "$invalid_pk" -eq 0 ]; then
            echo "✓ Peer PublicKey validated in all $valid_pk .conf file(s)."
        else
            echo "⚠️ $invalid_pk .conf file(s) have a missing/invalid Peer PublicKey ($valid_pk valid)."
        fi

        local do_sync=1
        if [ -t 0 ]; then
            if ! confirm_prompt "Update PrivateKey in saved .conf files?" "y"; then
                do_sync=0
            fi
        fi
        if [ $do_sync -eq 1 ]; then
            local updated=0
            while IFS= read -r f; do
                [ -f "$f" ] || continue
                if grep -qE '^[ 	]*PrivateKey' "$f" 2>/dev/null; then
                    local _km_tmp="/tmp/wg_km_pk.$$.tmp"
                    local _km_ok=0
                    if (
                        _km_u=$(umask)
                        umask 077
                        WGOPILOT_NEW_KEY="$new_key" awk '
                            /^[ \t]*PrivateKey[ \t]*=/ { print "PrivateKey = " ENVIRON["WGOPILOT_NEW_KEY"]; next }
                            { print }
                        ' "$f" > "$_km_tmp" 2>/dev/null && [ -s "$_km_tmp" ]
                        _rc=$?
                        umask "$_km_u"
                        exit "$_rc"
                    ); then
                        chmod 600 "$_km_tmp" 2>/dev/null || true
                        if mv -f "$_km_tmp" "$f" 2>/dev/null; then
                            chmod 600 "$f" 2>/dev/null || true
                            _km_ok=1
                        else
                            rm -f "$_km_tmp" 2>/dev/null
                        fi
                    else
                        rm -f "$_km_tmp" 2>/dev/null
                    fi
                    if [ "$_km_ok" -eq 1 ]; then
                        if command -v vault_scrub_conf_file >/dev/null 2>&1; then
                            vault_scrub_conf_file "$f" >/dev/null 2>&1 || true
                        fi
                        updated=$((updated + 1))
                    fi
                fi
            done < "$cand_file"
            echo "✓ Updated PrivateKey in $updated .conf file(s)."
        else
            echo "⏩ Saved .conf files left unchanged."
        fi
    fi
    unset -v local_pub
    rm -f "$cand_file" 2>/dev/null
}

prompt_key_wizard() {
    while true; do
        load_config
        local prov="${PROVIDER:-nordvpn}"
        local supports_tokens=0
        provider_supports_tokens "$prov" && supports_tokens=1
        local tok_lbl=$(get_provider_token_label "$prov" "short")
        local tok_full=$(get_provider_token_label "$prov" "full")

        clear_screen
        hr
        if [ $supports_tokens -eq 1 ]; then
            case "$prov" in
                mullvad) echo "      🔑  KEY & ACCOUNT # MANAGER 🔑    " ;;
                pia)     echo "       🔑  KEY & LOGIN MANAGER 🔑       " ;;
                *)       echo "        🔑  KEY & TOKEN MANAGER 🔑        " ;;
            esac
        else
            echo "   🔑  TUNNEL PRIVATE KEY MANAGER 🔑      "
        fi
        hr
        local _km_ovpn=0
        if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || is_ovpn_active 2>/dev/null; then
            _km_ovpn=1
        fi
        CURR_KEY=$(uci -q get network.${INTERFACE}.private_key)

        if [ "$_km_ovpn" -eq 1 ]; then
            echo "Active Key : OpenVPN® (Vault/Profile)"
        elif is_wireguard_private_key_valid "$CURR_KEY"; then
            echo "Active Key : 🔒 Vault (0600) [OK]"
        else
            echo "Active Key : ⚠️ MISSING OR INVALID"
        fi

        echo "Provider   : ${prov}"
        hr
        if [ $supports_tokens -eq 1 ]; then
            echo "  1) 🔍 Validate Key & ${tok_lbl}"
        else
            echo "  1) 🔍 Validate Key Integrity"
        fi
        echo "  2) ✏️  Enter / Replace Private Key"
        if is_provider_automated "$prov"; then
            if [ $supports_tokens -eq 1 ]; then
                echo "  3) 🔑 Auto-fetch (${tok_lbl})"
            else
                echo "  3) 🌐 Key Instructions (Web Portal)"
            fi
            echo "  4) 📡 Canary Test (Handshake Audit)"
        else
            printf "  3) \033[90m🔒 Auto-fetch / Creds (API Only)\033[0m\n"
            printf "  4) \033[90m🔒 Canary Audit (API Only)\033[0m\n"
        fi
        local kr_sched=$(get_config_value "KEY_ROTATE_SCHEDULE" "off")
        echo "  5) 🔄 Key Rotation (Sched: ${kr_sched})"
        if [ $supports_tokens -eq 1 ]; then
            echo "  6) 🗑️  Delete Key / ${tok_lbl}"
        else
            echo "  6) 🗑️  Delete Stored Private Key"
        fi
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-6, J, 00, ?]: "
        if ! read_choice K_CHOICE; then
            unset -v CURR_KEY MASKED_KEY
            return 0
        fi

        case "$K_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "keys"
                ;;
            [jJ])
                local _km_rel_title="Tunnel Private Key Manager"
                if [ $supports_tokens -eq 1 ]; then
                    case "$prov" in
                        mullvad) _km_rel_title="Key & Account # Manager" ;;
                        pia)     _km_rel_title="Key & Login Manager" ;;
                        *)       _km_rel_title="Key & Token Manager" ;;
                    esac
                fi
                related_tools_menu vault "$_km_rel_title"
                if [ $? -eq 99 ]; then
                    unset -v CURR_KEY MASKED_KEY
                    return 99
                fi
                ;;
            1)
                echo ""
                hr
                echo "   🔍 VALIDATING CREDENTIALS (${prov})    "
                hr
                if [ "$_km_ovpn" -eq 1 ]; then
                    echo "✓ Active Tunnel  : OpenVPN® (tun_ovpn)"
                elif is_wireguard_private_key_valid "$CURR_KEY"; then
                    echo "✓ UCI Key   : VALID (Curve25519)"
                else
                    echo "❌ UCI Key   : MISSING OR INVALID"
                fi
                if vault_has_secret "$prov"; then
                    local vk=$(vault_get_secret "$prov")
                    if is_wireguard_private_key_valid "$vk"; then
                        echo "✓ Vault Key : VALID (AES-256 • 0600)"
                    else
                        echo "❌ Vault Key : CORRUPT"
                    fi
                    unset -v vk
                else
                    echo "ℹ️ Vault Key : None stored (${prov})"
                fi
                if [ $supports_tokens -eq 1 ]; then
                    if vault_has_secret "${prov}_token"; then
                        echo "⏳ Validating ${tok_lbl} (${prov})..."
                        local p_sc=$(get_provider_script "$prov")
                        local vt=$(vault_get_secret "${prov}_token")
                        if [ "$prov" = "pia" ]; then
                            local vft
                            vft=$(WGOPILOT_SECRET_PAYLOAD="$vt" sh "$p_sc" fetch_auth_token "@env" 2>/dev/null)
                            local v_rc=$?
                            unset -v vt
                            if [ "$v_rc" -eq 0 ] && [ -n "$vft" ]; then
                                echo "✓ ${tok_lbl} : VALIDATED WITH API"
                            else
                                echo "❌ ${tok_lbl} : REJECTED OR EXPIRED"
                            fi
                            unset -v vft
                        else
                            local vf=$(WGOPILOT_SECRET_PAYLOAD="$vt" sh "$p_sc" fetch_credentials "@env" 2>/dev/null)
                            unset -v vt
                            local vfk=$(echo "$vf" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
                            [ -z "$vfk" ] && vfk=$(echo "$vf" | tr -d '\r ' | awk '{print $1}')
                            unset -v vf
                            if is_wireguard_private_key_valid "$vfk"; then
                                if [ "$prov" = "mullvad" ]; then
                                    [ "$_km_ovpn" -eq 0 ] && is_wireguard_private_key_valid "$CURR_KEY" && [ "$CURR_KEY" != "$vfk" ] && archive_key_to_vault "$prov" "$CURR_KEY"
                                    vault_store_secret "$prov" "$vfk"
                                    _km_uci_set_privkey "$INTERFACE" "$vfk"
                                    echo "✓ ${tok_lbl}: VALIDATED & SYNCED"
                                    sync_saved_profiles_key "$vfk" "$prov"
                                else
                                    echo "✓ ${tok_lbl} : VALIDATED WITH API"
                                fi
                            else
                                echo "❌ ${tok_lbl} : REJECTED OR EXPIRED"
                            fi
                            unset -v vfk
                        fi
                    else
                        echo "ℹ️ ${tok_lbl} : None stored in Vault"
                    fi
                fi
                unset -v CURR_KEY
                pause
                ;;
            2)
                echo ""
                echo_req_legend
                hr
                printf "Private Key%b (44 chars) [0 cancel]: " "$(get_req_star)"
                if ! read_choice NEW_KEY; then
                    unset -v CURR_KEY MASKED_KEY NEW_KEY
                    return 0
                fi
                NEW_KEY=$(echo "$NEW_KEY" | tr -d '\r' | tr -d ' ')

                if [ -z "$NEW_KEY" ] || [ "$NEW_KEY" = "0" ]; then
                    echo "⏩ Key update cancelled."
                elif is_wireguard_private_key_valid "$NEW_KEY"; then
                    local prev_ts=$(get_config_value "KEY_CREATED_AT" "")
                    [ -n "$CURR_KEY" ] && [ "$CURR_KEY" != "$NEW_KEY" ] && archive_key_to_vault "${prov}" "$CURR_KEY"
                    _km_uci_set_privkey "$INTERFACE" "$NEW_KEY"
                    vault_store_secret "${prov}" "$NEW_KEY"
                    set_config_value "KEY_CREATED_AT" "$(date +%s 2>/dev/null || echo 0)"
                    bounce_wireguard "$INTERFACE"
                    if ! _verify_rotated_key_or_rollback "$INTERFACE" "$prov" "$CURR_KEY" "$prev_ts" 0; then
                        echo "⚠️ Handshake timed out (10s). Auto-rolled"
                        echo "   back to previous key."
                    else
                        echo "✓ Private key updated and bounced!"
                        echo "✓ Key encrypted in hardware vault."
                        sync_saved_profiles_key "$NEW_KEY"
                    fi
                else
                    display_error_banner \
                        "Invalid WireGuard Private Key Format" \
                        "Entered key is not a valid 44-character Curve25519 base64 key." \
                        "Ensure you copied the entire key string ending with '='." \
                        "Do not include quotes or surrounding whitespace."
                fi
                unset -v NEW_KEY
                pause
                ;;
            3)
                if ! is_provider_automated "$prov"; then
                    show_static_mode_advisory "Credential Key Auto-Fetch"
                    continue
                fi
                if [ $supports_tokens -eq 1 ]; then
                    echo ""
                    echo_req_legend
                    hr
                    echo "🔑 Enter ${prov} ${tok_lbl} $(get_req_star)"
                    [ "$prov" = "pia" ] && echo "   Format: user:pass (Account Login)"
                    [ "$prov" = "mullvad" ] && echo "   Format: 16-digit account number"
                    TOKEN=$(read_masked_input "${tok_lbl} [0 cancel]: ")
                    if [ "$prov" = "pia" ]; then
                        TOKEN=$(printf '%s' "$TOKEN" | tr -d '\r\n')
                    else
                        TOKEN=$(echo "$TOKEN" | tr -d '\r' | tr -d ' ')
                    fi

                    if [ -z "$TOKEN" ] || [ "$TOKEN" = "0" ]; then
                        echo "⏩ ${tok_lbl} entry cancelled."
                        unset -v TOKEN
                        pause
                        continue
                    fi

                    echo "🔍 Querying Provider API..."
                    local prov_script=$(get_provider_script "$prov")
                    FETCHED_KEY=$(WGOPILOT_SECRET_PAYLOAD="$TOKEN" sh "$prov_script" fetch_credentials)
                    local f_key=$(echo "$FETCHED_KEY" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
                    [ -z "$f_key" ] && f_key=$(echo "$FETCHED_KEY" | tr -d '\r ' | awk '{print $1}')

                    if is_wireguard_private_key_valid "$f_key"; then
                        local prev_ts=$(get_config_value "KEY_CREATED_AT" "")
                        [ -n "$CURR_KEY" ] && [ "$CURR_KEY" != "$f_key" ] && archive_key_to_vault "${prov}" "$CURR_KEY"
                        _km_uci_set_privkey "$INTERFACE" "$f_key"
                        vault_store_secret "${prov}_token" "$TOKEN"
                        vault_store_secret "${prov}" "$f_key"
                        set_config_value "KEY_CREATED_AT" "$(date +%s 2>/dev/null || echo 0)"
                        bounce_wireguard "$INTERFACE"
                        if ! _verify_rotated_key_or_rollback "$INTERFACE" "$prov" "$CURR_KEY" "$prev_ts" 0; then
                            echo "⚠️ Handshake timed out (10s). Auto-rolled"
                            echo "   back to previous key."
                        else
                            echo "🎉 SUCCESS! Key retrieved & applied."
                            echo "✓ ${tok_lbl} & Key encrypted in vault."
                            sync_saved_profiles_key "$f_key"
                        fi
                    else
                        local net_diag=$(diagnose_network_health)
                        local diag_desc=$(echo "$net_diag" | cut -d'|' -f2-)
                        display_error_banner \
                            "Failed to Fetch Private Key from Provider API" \
                            "${diag_desc:-Provider credentials API did not return a valid WireGuard key}" \
                            "Ensure your ${tok_full} is valid, active, and has not expired." \
                            "Make sure it was pasted completely without extra spaces or line breaks." \
                            "If you have a manual WireGuard private key, enter it directly via Option 2."
                    fi
                    unset -v TOKEN FETCHED_KEY f_key
                    pause
                else
                    clear_screen
                    hr
                    echo "    🌐  ${prov} KEY INSTRUCTIONS 🌐     "
                    hr
                    local prov_script=$(get_provider_script "$prov")
                    sh "$prov_script" fetch_credentials 2>/dev/null
                    hr
                    echo ""
                    if confirm_prompt "Enter generated Private Key now?" "y"; then
                        printf "Enter new Private Key [0 cancel]: "
                        if ! read_choice NEW_KEY; then
                            unset -v CURR_KEY MASKED_KEY NEW_KEY
                            return 0
                        fi
                        NEW_KEY=$(echo "$NEW_KEY" | tr -d '\r' | tr -d ' ')
                        if [ -n "$NEW_KEY" ] && [ "$NEW_KEY" != "0" ] && is_wireguard_private_key_valid "$NEW_KEY"; then
                            local prev_ts=$(get_config_value "KEY_CREATED_AT" "")
                            [ -n "$CURR_KEY" ] && [ "$CURR_KEY" != "$NEW_KEY" ] && archive_key_to_vault "${prov}" "$CURR_KEY"
                            _km_uci_set_privkey "$INTERFACE" "$NEW_KEY"
                            vault_store_secret "${prov}" "$NEW_KEY"
                            set_config_value "KEY_CREATED_AT" "$(date +%s 2>/dev/null || echo 0)"
                            bounce_wireguard "$INTERFACE"
                            if ! _verify_rotated_key_or_rollback "$INTERFACE" "$prov" "$CURR_KEY" "$prev_ts" 0; then
                                echo "⚠️ Handshake timed out (10s). Auto-rolled"
                                echo "   back to previous key."
                            else
                                echo "✓ Private key updated and bounced!"
                                echo "✓ Key encrypted in hardware vault."
                                sync_saved_profiles_key "$NEW_KEY"
                            fi
                        else
                            echo "⏩ Key entry cancelled or invalid."
                        fi
                        unset -v NEW_KEY
                    fi
                    pause
                fi
                ;;
            4)
                if ! is_provider_automated "$prov"; then
                    show_static_mode_advisory "Canary Endpoint Audit"
                    continue
                fi
                run_canary_test
                ;;
            5)
                clear_screen
                hr
                echo "     🔄  KEY ROTATION & HISTORY VAULT 🔄  "
                hr
                local cur_kr=$(get_config_value "KEY_ROTATE_SCHEDULE" "off")
                local k_at=$(get_config_value "KEY_CREATED_AT" "0" | tr -dc '0-9')
                echo "Schedule    : ${cur_kr}"
                if [ -n "$k_at" ] && [ "$k_at" -gt 0 ] 2>/dev/null; then
                    local age_d=$(( ($(date +%s) - k_at) / 86400 ))
                    echo "Active Key  : ${age_d} day(s) old"
                fi
                hd
                echo "  1) Set Schedule: OFF"
                echo "  2) Set Schedule: WEEKLY (Every 7d)"
                echo "  3) Set Schedule: MONTHLY (Every 30d)"
                echo "  4) ⚡ Rotate / Stage Fresh Key Now"
                echo "  5) 📜 View Archived Key History"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-5, 00]: "
                local kr_opt=""
                if ! read_choice kr_opt; then
                    unset -v CURR_KEY MASKED_KEY
                    return 0
                fi
                case "$kr_opt" in
                    00)
                        unset -v CURR_KEY MASKED_KEY
                        return 99
                        ;;
                    1) set_config_value "KEY_ROTATE_SCHEDULE" "off"; echo "✓ Key rotation schedule set to OFF."; pause ;;
                    2) set_config_value "KEY_ROTATE_SCHEDULE" "weekly"; echo "✓ Key rotation schedule set to WEEKLY."; pause ;;
                    3) set_config_value "KEY_ROTATE_SCHEDULE" "monthly"; echo "✓ Key rotation schedule set to MONTHLY."; pause ;;
                    4) rotate_keys_automated ""; pause ;;
                    5)
                        echo ""
                        echo "--- ARCHIVED KEY HISTORY (Last 10) ---"
                        if [ -s "$KEY_HISTORY_FILE" ]; then
                            awk -F'|' '{printf " • %s [%s] 🔒 Vault Archived\n", $1, $2}' "$KEY_HISTORY_FILE"
                        else
                            echo " No archived keys recorded yet."
                        fi
                        pause
                        ;;
                esac
                ;;
            6)
                echo ""
                hr
                echo "   🗑️  DELETE VAULT CREDENTIALS (${prov}) "
                hr
                echo "  1) Delete Stored WireGuard Key (${prov})"
                if [ $supports_tokens -eq 1 ]; then
                    echo "  2) Delete ${tok_lbl} (${prov})"
                    echo "  3) Delete Key & ${tok_lbl}"
                fi
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-3, 00]: "
                local del_opt=""
                if ! read_choice del_opt; then
                    unset -v CURR_KEY MASKED_KEY
                    return 0
                fi
                case "$del_opt" in
                    00)
                        unset -v CURR_KEY MASKED_KEY
                        return 99
                        ;;
                    1)
                        if is_interactive_tty && ! confirm_prompt "Permanently delete stored WireGuard key for ${prov} from Vault?" "n"; then
                            echo "⏩ Cancelled."
                        else
                            vault_delete_secret "$prov"
                            echo "✓ Stored WireGuard key for ${prov} deleted from Vault."
                        fi
                        pause
                        ;;
                    2)
                        if [ $supports_tokens -eq 1 ]; then
                            if is_interactive_tty && ! confirm_prompt "Delete ${tok_lbl} (${prov})?" "n"; then
                                echo "⏩ Cancelled."
                            else
                                vault_delete_secret "${prov}_token"
                                [ "$prov" = "pia" ] && rm -f /etc/wgopilot/pia_token /tmp/pia_token 2>/dev/null
                                echo "✓ Stored ${tok_lbl} for ${prov} deleted."
                            fi
                            pause
                        fi
                        ;;
                    3)
                        if [ $supports_tokens -eq 1 ]; then
                            if is_interactive_tty && ! confirm_prompt "Delete Key & ${tok_lbl}?" "n"; then
                                echo "⏩ Cancelled."
                            else
                                vault_delete_secret "$prov"
                                vault_delete_secret "${prov}_token"
                                [ "$prov" = "pia" ] && rm -f /etc/wgopilot/pia_token /tmp/pia_token 2>/dev/null
                                echo "✓ Stored Key & ${tok_lbl} deleted."
                            fi
                            pause
                        fi
                        ;;
                esac
                ;;
            00)
                unset -v CURR_KEY MASKED_KEY
                return 99
                ;;
            0|[qQ])
                unset -v CURR_KEY MASKED_KEY
                return 0
                ;;
            *)
                ;;
        esac
        unset -v CURR_KEY MASKED_KEY
    done
}

case "$1" in
    --check)
        CURR_KEY=$(uci -q get network.${INTERFACE}.private_key)
        if ! is_wireguard_private_key_valid "$CURR_KEY"; then
            unset -v CURR_KEY
            echo ""
            echo "⚠️ WireGuard Private Key is missing!"
            echo "A valid key is required to connect."
            echo ""
            pause "Press Enter to launch Key Manager Setup..."
            prompt_key_wizard
        fi
        unset -v CURR_KEY
        ;;
    --fetch-token|--token)
        TOKEN="$2"
        if [ "$TOKEN" = "@env" ] && [ -n "$WGOPILOT_SECRET_PAYLOAD" ]; then
            TOKEN="$WGOPILOT_SECRET_PAYLOAD"
            unset -v WGOPILOT_SECRET_PAYLOAD
        fi
        TOKEN=$(printf '%s' "$TOKEN" | tr -d '\r\n ')
        if [ -z "$TOKEN" ]; then
            echo "ERROR: No token provided." >&2
            exit 1
        fi
        load_config
        prov="${PROVIDER:-nordvpn}"
        if ! provider_supports_tokens "$prov"; then
            unset -v TOKEN
            echo "ERROR: Active provider '${prov}' does not support token auto-fetch." >&2
            exit 1
        fi
        prov_script=$(get_provider_script "$prov")
        FETCHED_KEY=$(WGOPILOT_SECRET_PAYLOAD="$TOKEN" sh "$prov_script" fetch_credentials)
        f_key=$(echo "$FETCHED_KEY" | grep '^PRIVATE_KEY=' | cut -d'=' -f2-)
        [ -z "$f_key" ] && f_key=$(echo "$FETCHED_KEY" | tr -d '\r ' | awk '{print $1}')
        if is_wireguard_private_key_valid "$f_key"; then
            vault_store_secret "${prov}_token" "$TOKEN"
            vault_store_secret "${prov}" "$f_key"
            unset -v TOKEN FETCHED_KEY f_key
            echo "TYPE=SUCCESS"
            echo "PRIVATE_KEY=[STORED_IN_HARDWARE_VAULT]"
            exit 0
        else
            unset -v TOKEN FETCHED_KEY f_key
            echo "ERROR: Failed to fetch valid key from token." >&2
            exit 1
        fi
        ;;

    --canary)
        run_canary_test
        exit $?
        ;;

    --sync-profiles|--sync-configs)
        sync_saved_profiles_key "$2"
        exit $?
        ;;

    --auto-rotate)
        rotate_keys_automated "$2"
        exit $?
        ;;

    --rotate-json)
        rotate_keys_automated "--json"
        exit $?
        ;;

    *)
        prompt_key_wizard
        exit $?
        ;;
esac
