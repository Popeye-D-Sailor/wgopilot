#!/bin/sh
# ==============================================================================
# Helper: Hardware-Bound AES-256 Secret Vault & Key Manager
# ==============================================================================

[ -z "$HELPERS_DIR" ] && HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

VAULT_DIR="${DIR_VAULT:-/etc/wgopilot/vault}"
VAULT_BACKUP_DIR="${VAULT_DIR}/.backup"
SALT_FILE="${PATH_VAULT_SALT:-${VAULT_DIR}/.salt}"

# Initialize vault and continuous self-healing shadow backup directory
init_vault() {
    local b_salt="${VAULT_BACKUP_DIR}/.salt"
    if [ -d "$VAULT_DIR" ] && [ -d "$VAULT_BACKUP_DIR" ] && [ -s "$SALT_FILE" ] && [ -s "$b_salt" ]; then
        return 0
    fi
    local old_u=$(umask)
    umask 077
    mkdir -p "$VAULT_DIR" 2>/dev/null
    chmod 700 "$VAULT_DIR" 2>/dev/null
    chown root:root "$VAULT_DIR" 2>/dev/null

    mkdir -p "$VAULT_BACKUP_DIR" 2>/dev/null
    chmod 700 "$VAULT_BACKUP_DIR" 2>/dev/null
    chown root:root "$VAULT_BACKUP_DIR" 2>/dev/null

    # Mirror or restore .salt
    if [ -s "$SALT_FILE" ]; then
        if [ ! -s "$b_salt" ]; then
            cp -f "$SALT_FILE" "$b_salt" 2>/dev/null
            chmod 600 "$b_salt" 2>/dev/null
        fi
    elif [ -s "$b_salt" ]; then
        cp -f "$b_salt" "$SALT_FILE" 2>/dev/null
        chmod 600 "$SALT_FILE" 2>/dev/null
    fi
    umask "$old_u"
}

# Enforce strict root-only directory permissions (chmod 700)
ensure_vault_dir() {
    init_vault
}

# Generate or retrieve installation-unique salt
get_vault_salt() {
    init_vault
    local b_salt="${VAULT_BACKUP_DIR}/.salt"
    if [ ! -s "$SALT_FILE" ]; then
        local _salt_lock="${VAULT_DIR}/.salt.lock.d" _sl_try=0 _sl_got=0 _sl_pid="" _old_u
        _old_u=$(umask)
        umask 077
        while [ "$_sl_try" -lt 20 ]; do
            if mkdir "$_salt_lock" 2>/dev/null; then
                chmod 700 "$_salt_lock" 2>/dev/null || true
                printf '%s\n' "$$" > "${_salt_lock}/pid" 2>/dev/null
                _sl_got=1
                break
            fi
            _sl_pid=""
            [ -f "${_salt_lock}/pid" ] && read -r _sl_pid < "${_salt_lock}/pid" 2>/dev/null
            _sl_pid=$(printf '%s' "$_sl_pid" | tr -dc '0-9')
            if [ -n "$_sl_pid" ] && ! kill -0 "$_sl_pid" 2>/dev/null; then
                rm -rf "$_salt_lock" 2>/dev/null
                continue
            elif [ -z "$_sl_pid" ] && [ "$_sl_try" -ge 5 ]; then
                rm -rf "$_salt_lock" 2>/dev/null
                continue
            fi
            [ -s "$SALT_FILE" ] && break
            _sl_try=$((_sl_try + 1))
            sleep 1
        done
        if [ "$_sl_got" -eq 1 ]; then
            if [ ! -s "$SALT_FILE" ]; then
                if [ -s "$b_salt" ]; then
                    local _bs_tmp="${SALT_FILE}.tmp.$$"
                    if cp -f "$b_salt" "$_bs_tmp" 2>/dev/null && [ -s "$_bs_tmp" ]; then
                        chmod 600 "$_bs_tmp" 2>/dev/null
                        [ ! -s "$SALT_FILE" ] && mv -f "$_bs_tmp" "$SALT_FILE" 2>/dev/null || rm -f "$_bs_tmp" 2>/dev/null
                    else
                        rm -f "$_bs_tmp" 2>/dev/null
                    fi
                else
                    local s=""
                    if [ -c /dev/urandom ] && [ -r /dev/urandom ]; then
                        if command -v openssl >/dev/null 2>&1; then
                            s=$(openssl rand -hex 32 2>/dev/null)
                        fi
                        if [ -z "$s" ] && command -v hexdump >/dev/null 2>&1; then
                            local _rnd_hex
                            _rnd_hex=$(head -c 32 /dev/urandom 2>/dev/null | hexdump -v -e '/1 "%02x"' 2>/dev/null)
                            if [ "${#_rnd_hex}" -ge 32 ]; then
                                if command -v sha256sum >/dev/null 2>&1; then
                                    s=$(printf '%s' "$_rnd_hex" | sha256sum 2>/dev/null | awk '{print $1}')
                                elif command -v md5sum >/dev/null 2>&1; then
                                    s=$(printf '%s' "$_rnd_hex" | md5sum 2>/dev/null | awk '{print $1}')
                                else
                                    s="$_rnd_hex"
                                fi
                            fi
                            unset -v _rnd_hex
                        fi
                    fi
                    if [ -z "$s" ]; then
                        rm -rf "$_salt_lock" 2>/dev/null
                        umask "$_old_u"
                        return 1
                    fi
                    local _s_tmp="${SALT_FILE}.tmp.$$"
                    if printf '%s\n' "$s" > "$_s_tmp" 2>/dev/null && [ -s "$_s_tmp" ]; then
                        chmod 600 "$_s_tmp" 2>/dev/null
                        if [ ! -s "$SALT_FILE" ]; then
                            mv -f "$_s_tmp" "$SALT_FILE" 2>/dev/null || rm -f "$_s_tmp" 2>/dev/null
                        else
                            rm -f "$_s_tmp" 2>/dev/null
                        fi
                    else
                        rm -f "$_s_tmp" 2>/dev/null
                    fi
                    unset -v s
                    if [ -s "$SALT_FILE" ] && [ ! -s "$b_salt" ]; then
                        local _bs_wtmp="${b_salt}.tmp.$$"
                        if cp -f "$SALT_FILE" "$_bs_wtmp" 2>/dev/null && [ -s "$_bs_wtmp" ]; then
                            chmod 600 "$_bs_wtmp" 2>/dev/null
                            mv -f "$_bs_wtmp" "$b_salt" 2>/dev/null || rm -f "$_bs_wtmp" 2>/dev/null
                        else
                            rm -f "$_bs_wtmp" 2>/dev/null
                        fi
                    fi
                fi
            fi
            rm -rf "$_salt_lock" 2>/dev/null
        fi
        umask "$_old_u"
    elif [ ! -s "$b_salt" ]; then
        local _old_bu
        _old_bu=$(umask)
        umask 077
        local _b_tmp="${b_salt}.tmp.$$"
        if cp -f "$SALT_FILE" "$_b_tmp" 2>/dev/null && [ -s "$_b_tmp" ]; then
            chmod 600 "$_b_tmp" 2>/dev/null
            mv -f "$_b_tmp" "$b_salt" 2>/dev/null || rm -f "$_b_tmp" 2>/dev/null
        else
            rm -f "$_b_tmp" 2>/dev/null
        fi
        umask "$_old_bu"
    fi
    [ -s "$SALT_FILE" ] || return 1
    cat "$SALT_FILE" 2>/dev/null
}

# Compute unique hardware fingerprint for this specific router
get_hardware_key() {
    local mac="" iface=""
    for iface in eth0 eth1 lan wan; do
        if [ -f "/sys/class/net/${iface}/address" ]; then
            mac=$(cat "/sys/class/net/${iface}/address" 2>/dev/null)
            [ -n "$mac" ] && break
        fi
    done
    if [ -z "$mac" ]; then
        mac=$(ip link 2>/dev/null | grep -o 'link/ether [0-9a-f:]*' | head -n1 | awk '{print $2}')
    fi

    local cpu_id=$(grep -m1 -E 'Hardware|model name|system type|Processor' /proc/cpuinfo 2>/dev/null | cut -d':' -f2 | tr -d '\r \t')
    local salt=$(get_vault_salt)
    if [ -z "$salt" ]; then
        unset -v mac cpu_id salt
        return 1
    fi

    local raw_fp="${mac}:${cpu_id}:${salt}"
    local hw_key=""
    if command -v sha256sum >/dev/null 2>&1; then
        hw_key=$(printf '%s' "$raw_fp" | sha256sum 2>/dev/null | awk '{print $1}')
    else
        hw_key=$(printf '%s' "$raw_fp" | md5sum 2>/dev/null | awk '{print $1}')
    fi
    echo "$hw_key"
    unset -v raw_fp hw_key mac cpu_id salt
}

# Compute portable salt-only fallback key for disaster recovery (hardware change)
get_portable_key() {
    local salt=$(get_vault_salt)
    if [ -z "$salt" ]; then
        unset -v salt
        return 1
    fi
    local raw_p="PORTABLE_SALT_KEY:${salt}"
    local port_key=""
    if command -v sha256sum >/dev/null 2>&1; then
        port_key=$(printf '%s' "$raw_p" | sha256sum 2>/dev/null | awk '{print $1}')
    else
        port_key=$(printf '%s' "$raw_p" | md5sum 2>/dev/null | awk '{print $1}')
    fi
    echo "$port_key"
    unset -v raw_p port_key salt
}

# Encrypt and store secret in vault
vault_store_secret() {
    local name=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9_-')
    local raw_val="$2"
    local force_flag="${3:-}"
    [ -z "$name" ] || [ -z "$raw_val" ] && return 1

    # Skip redundant flash write if secret in vault is already identical (unless --force)
    if [ "$force_flag" != "--force" ]; then
        local existing_val=$(vault_get_secret "$name" 2>/dev/null)
        if [ -n "$existing_val" ] && [ "$existing_val" = "$raw_val" ]; then
            unset -v existing_val raw_val
            return 0
        fi
        unset -v existing_val
    fi

    ensure_vault_dir
    local old_u=$(umask)
    umask 077

    local enc_file="${VAULT_DIR}/${name}.enc"
    local raw_file="${VAULT_DIR}/${name}.key"
    local tmp_enc="${VAULT_DIR}/.${name}.$$.enc.tmp"
    local b_enc="${VAULT_BACKUP_DIR}/${name}.enc"
    local b_sha="${VAULT_BACKUP_DIR}/${name}.sha256"

    if command -v openssl >/dev/null 2>&1; then
        local hw_pass=$(get_hardware_key)
        local port_pass=$(get_portable_key)
        if [ -z "$hw_pass" ] || [ -z "$port_pass" ]; then
            unset -v hw_pass port_pass raw_val
            umask "$old_u"
            return 1
        fi
        printf '%s' "$raw_val" | HW_PASS="$hw_pass" openssl enc -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A > "$tmp_enc" 2>/dev/null
        chmod 600 "$tmp_enc" 2>/dev/null

        # Verify non-empty and verifies decryption cleanly back to input value
        local test_dec=""
        if [ -s "$tmp_enc" ]; then
            test_dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$tmp_enc" 2>/dev/null)
        fi
        if [ "$test_dec" = "$raw_val" ]; then
            mv -f "$tmp_enc" "$enc_file" 2>/dev/null
            chmod 600 "$enc_file" 2>/dev/null
            shred_file "$raw_file"
            shred_file "${VAULT_BACKUP_DIR}/${name}.key"

            # Record current router hardware fingerprint for cross-router disaster migration (SHA-256 digest)
            local hw_fp_digest=$(printf 'wgopilot_fp_v2:%s' "$hw_pass" | sha256sum 2>/dev/null | awk '{print $1}')
            local _new_fp="sha256:${hw_fp_digest}" _cur_fp=""
            [ -s "${VAULT_DIR}/.hw_fp" ] && _cur_fp=$(cat "${VAULT_DIR}/.hw_fp" 2>/dev/null)
            if [ "$_cur_fp" != "$_new_fp" ]; then
                local tmp_fp="${VAULT_DIR}/.hw_fp.tmp.$$"
                if printf '%s' "$_new_fp" > "$tmp_fp" 2>/dev/null; then
                    chmod 600 "$tmp_fp" 2>/dev/null
                    mv -f "$tmp_fp" "${VAULT_DIR}/.hw_fp" 2>/dev/null || rm -f "$tmp_fp" 2>/dev/null
                    chmod 600 "${VAULT_DIR}/.hw_fp" 2>/dev/null
                else
                    rm -f "$tmp_fp" 2>/dev/null
                fi
            fi
            if [ -s "${VAULT_DIR}/.hw_fp" ] && { [ ! -s "${VAULT_BACKUP_DIR}/.hw_fp" ] || ! cmp -s "${VAULT_DIR}/.hw_fp" "${VAULT_BACKUP_DIR}/.hw_fp" 2>/dev/null; }; then
                _vault_atomic_copy "${VAULT_DIR}/.hw_fp" "${VAULT_BACKUP_DIR}/.hw_fp"
            fi

            # Encrypt continuous shadow backup using portable key (for disaster recovery / cross-router migration)
            local tmp_b_enc="${VAULT_BACKUP_DIR}/.${name}.$$.enc.tmp"
            printf '%s' "$raw_val" | HW_PASS="$port_pass" openssl enc -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A > "$tmp_b_enc" 2>/dev/null
            chmod 600 "$tmp_b_enc" 2>/dev/null
            local test_b_dec=""
            if [ -s "$tmp_b_enc" ]; then
                test_b_dec=$(HW_PASS="$port_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$tmp_b_enc" 2>/dev/null)
            fi
            if [ "$test_b_dec" = "$raw_val" ]; then
                mv -f "$tmp_b_enc" "$b_enc" 2>/dev/null
                chmod 600 "$b_enc" 2>/dev/null
            else
                shred_file "$tmp_b_enc"
                if [ ! -s "$b_enc" ] || ! cmp -s "$enc_file" "$b_enc" 2>/dev/null; then
                    _vault_atomic_copy "$enc_file" "$b_enc"
                fi
            fi
            unset -v test_b_dec tmp_b_enc

            local _new_sha="" _pt_mac="" _sha_line="" _cur_sha=""
            if command -v sha256sum >/dev/null 2>&1; then
                _new_sha=$(sha256sum "$b_enc" 2>/dev/null | awk '{print $1}')
                _pt_mac=$(printf '%s:%s' "$port_pass" "$raw_val" | sha256sum 2>/dev/null | awk '{print $1}')
            elif command -v md5sum >/dev/null 2>&1; then
                _new_sha=$(md5sum "$b_enc" 2>/dev/null | awk '{print $1}')
                _pt_mac=$(printf '%s:%s' "$port_pass" "$raw_val" | md5sum 2>/dev/null | awk '{print $1}')
            fi
            [ -n "$_new_sha" ] && _sha_line="${_new_sha}${_pt_mac:+ $_pt_mac}"
            [ -s "$b_sha" ] && _cur_sha=$(cat "$b_sha" 2>/dev/null | tr -d '\r\n')
            if [ -n "$_sha_line" ] && [ "$_cur_sha" != "$_sha_line" ]; then
                local tmp_sha="${b_sha}.tmp.$$"
                if printf '%s\n' "$_sha_line" > "$tmp_sha" 2>/dev/null; then
                    chmod 600 "$tmp_sha" 2>/dev/null
                    mv -f "$tmp_sha" "$b_sha" 2>/dev/null || rm -f "$tmp_sha" 2>/dev/null
                    chmod 600 "$b_sha" 2>/dev/null
                else
                    rm -f "$tmp_sha" 2>/dev/null
                fi
            fi
            if [ -s "$SALT_FILE" ] && { [ ! -s "${VAULT_BACKUP_DIR}/.salt" ] || ! cmp -s "$SALT_FILE" "${VAULT_BACKUP_DIR}/.salt" 2>/dev/null; }; then
                _vault_atomic_copy "$SALT_FILE" "${VAULT_BACKUP_DIR}/.salt"
            fi
        else
            shred_file "$tmp_enc"
            unset -v hw_pass port_pass test_dec
            umask "$old_u"
            return 1
        fi
        unset -v hw_pass port_pass test_dec
    else
        # Fallback to strict chmod 600 atomic storage if openssl not yet present
        local _raw_tmp="${raw_file}.tmp.$$"
        if printf '%s' "$raw_val" > "$_raw_tmp" 2>/dev/null && [ -s "$_raw_tmp" ]; then
            chmod 600 "$_raw_tmp" 2>/dev/null
            if ! mv -f "$_raw_tmp" "$raw_file" 2>/dev/null; then
                rm -f "$_raw_tmp" 2>/dev/null
                umask "$old_u"
                unset -v raw_val
                return 1
            fi
        else
            rm -f "$_raw_tmp" 2>/dev/null
            umask "$old_u"
            unset -v raw_val
            return 1
        fi
        chmod 600 "$raw_file" 2>/dev/null
        _vault_atomic_copy "$raw_file" "${VAULT_BACKUP_DIR}/${name}.key"
        rm -f "$enc_file" "$b_enc" "$b_sha" 2>/dev/null
    fi

    if [ "$force_flag" != "--force" ]; then
        local _is_prov_wg_key=0
        case "$name" in
            *_token|conf_*|smtp_*|peer_*|notify_*|ovpn_*|ddns*|tailscale*|*preshared*|duress*|cover*|capsule*|cal_*)
                _is_prov_wg_key=0
                ;;
            custom)
                _is_prov_wg_key=1
                ;;
            *)
                if [ -f "${HELPERS_DIR:-/usr/share/wgopilot/helpers}/providers/${name}.sh" ] || [ -f "/etc/wgopilot/helpers/providers/${name}.sh" ]; then
                    _is_prov_wg_key=1
                fi
                ;;
        esac
        if [ "$_is_prov_wg_key" -eq 1 ]; then
            date +%s > "${VAULT_DIR}/key_timestamp" 2>/dev/null
            chmod 600 "${VAULT_DIR}/key_timestamp" 2>/dev/null
        fi
    fi

    umask "$old_u"
    unset -v raw_val
    return 0
}

# Alias for vault_store_secret to maintain compatibility across helpers
vault_set_secret() {
    vault_store_secret "$@"
}

# Reject binary garbage from 1/256 wrong-key CBC PKCS#7 padding coincidences
_vault_decrypt_is_valid() {
    [ -n "$1" ] || return 1
    case "$1" in
        *[![:print:][:space:]]*) return 1 ;;
    esac
    return 0
}

# Decrypt and retrieve secret from vault (with continuous shadow recovery & transparent upgrades)
vault_get_secret() {
    local name=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$name" ] && return 1

    local enc_file="${VAULT_DIR}/${name}.enc"
    local raw_file="${VAULT_DIR}/${name}.key"
    local b_enc="${VAULT_BACKUP_DIR}/${name}.enc"
    local b_key="${VAULT_BACKUP_DIR}/${name}.key"

    # Fast short-circuit before computing hardware SHA-256 fingerprint if secret file does not exist
    if [ ! -s "$enc_file" ] && [ ! -s "$b_enc" ] && [ ! -s "$raw_file" ] && [ ! -s "$b_key" ]; then
        return 1
    fi

    ensure_vault_dir

    if command -v openssl >/dev/null 2>&1 && { [ -s "$enc_file" ] || [ -s "$b_enc" ]; }; then
        local hw_pass=$(get_hardware_key)
        [ -z "$hw_pass" ] && return 1
        local port_pass=""
        local dec=""
        local needs_reencrypt=0

        local b_sha="${VAULT_BACKUP_DIR}/${name}.sha256"

        for target in "$enc_file" "$b_enc"; do
            [ -s "$target" ] || continue

            # 1. Primary hardware key with -iter 20000
            if dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$target" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                if [ "$target" = "$b_enc" ]; then
                    _vault_atomic_copy "$b_enc" "$enc_file"
                    sync 2>/dev/null || true
                fi
                break
            fi

            # 2. Primary hardware key legacy un-iterated pbkdf2
            if dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$target" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                needs_reencrypt=1
                break
            fi
            dec=""
        done

        # 3. Portable salt key fallback on shadow backup $b_enc ONLY (verified against $b_sha; fail closed if missing/empty)
        if [ -z "$dec" ] && [ -s "$b_enc" ]; then
            local _sha_ok=0 _exp_ct="" _exp_mac="" _act_ct=""
            if [ -s "$b_sha" ]; then
                read -r _exp_ct _exp_mac < "$b_sha" 2>/dev/null || true
                _exp_ct=$(printf '%s' "$_exp_ct" | tr -d ' \t\r\n')
                _exp_mac=$(printf '%s' "$_exp_mac" | tr -d ' \t\r\n')
                if [ -n "$_exp_ct" ]; then
                    if [ "${#_exp_ct}" -eq 32 ] && command -v md5sum >/dev/null 2>&1; then
                        _act_ct=$(md5sum "$b_enc" 2>/dev/null | awk '{print $1}')
                    elif command -v sha256sum >/dev/null 2>&1; then
                        _act_ct=$(sha256sum "$b_enc" 2>/dev/null | awk '{print $1}')
                    elif command -v md5sum >/dev/null 2>&1; then
                        _act_ct=$(md5sum "$b_enc" 2>/dev/null | awk '{print $1}')
                    fi
                    [ -n "$_act_ct" ] && [ "$_act_ct" = "$_exp_ct" ] && _sha_ok=1
                fi
            fi
            if [ "$_sha_ok" -eq 1 ]; then
                port_pass=$(get_portable_key)
                if ! { dec=$(HW_PASS="$port_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$b_enc" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; }; then
                    dec=""
                    if ! { dec=$(HW_PASS="$port_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$b_enc" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; }; then
                        dec=""
                    fi
                fi
                if [ -n "$dec" ] && [ -n "$_exp_mac" ]; then
                    local _act_mac=""
                    if [ "${#_exp_mac}" -eq 32 ] && command -v md5sum >/dev/null 2>&1; then
                        _act_mac=$(printf '%s:%s' "$port_pass" "$dec" | md5sum 2>/dev/null | awk '{print $1}')
                    elif command -v sha256sum >/dev/null 2>&1; then
                        _act_mac=$(printf '%s:%s' "$port_pass" "$dec" | sha256sum 2>/dev/null | awk '{print $1}')
                    fi
                    if [ -n "$_act_mac" ] && [ "$_act_mac" != "$_exp_mac" ]; then
                        dec=""
                    fi
                fi
                [ -n "$dec" ] && needs_reencrypt=1
            fi
        fi

        # 5. Archived hardware fingerprint fallback (.hw_fp from prior router before migration)
        if [ -z "$dec" ]; then
            local old_hw_pass=""
            if [ -s "${VAULT_DIR}/.hw_fp" ]; then
                old_hw_pass=$(cat "${VAULT_DIR}/.hw_fp" 2>/dev/null | tr -d '\r\n')
            elif [ -s "${VAULT_BACKUP_DIR}/.hw_fp" ]; then
                old_hw_pass=$(cat "${VAULT_BACKUP_DIR}/.hw_fp" 2>/dev/null | tr -d '\r\n')
            fi
            case "$old_hw_pass" in
                sha256:*|"") old_hw_pass="" ;;
            esac
            if [ -n "$old_hw_pass" ] && [ "$old_hw_pass" != "$hw_pass" ]; then
                for target in "$enc_file" "$b_enc"; do
                    [ -s "$target" ] || continue
                    if dec=$(HW_PASS="$old_hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$target" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                        needs_reencrypt=1
                        break
                    fi
                    if dec=$(HW_PASS="$old_hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$target" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                        needs_reencrypt=1
                        break
                    fi
                    dec=""
                done
            fi
            unset -v old_hw_pass
        fi

        case "$dec" in *[![:print:][:space:]]*) dec="" ;; esac
        if [ -n "$dec" ]; then
            if [ "$needs_reencrypt" -eq 1 ]; then
                # Re-encrypt into primary hardware key with -iter 20000
                vault_store_secret "$name" "$dec" --force
            fi
            printf '%s\n' "$dec"
            unset -v hw_pass port_pass dec
            return 0
        fi
        unset -v hw_pass port_pass dec
    fi

    if [ -s "$raw_file" ]; then
        local val=$(cat "$raw_file" 2>/dev/null)
        if _vault_decrypt_is_valid "$val"; then
            printf '%s\n' "$val"
            unset -v val
            return 0
        fi
        unset -v val
    fi
    if [ -s "$b_key" ]; then
        local val=$(cat "$b_key" 2>/dev/null)
        if _vault_decrypt_is_valid "$val"; then
            # Self-heal raw file only with validated key content
            _vault_atomic_copy "$b_key" "$raw_file"
            printf '%s\n' "$val"
            unset -v val
            return 0
        fi
        unset -v val
    fi
    return 1
}

# Check if secret exists in vault
vault_has_secret() {
    local name=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$name" ] && return 1
    if [ -s "${VAULT_DIR}/${name}.enc" ] || [ -s "${VAULT_DIR}/${name}.key" ] || \
       [ -s "${VAULT_BACKUP_DIR}/${name}.enc" ] || [ -s "${VAULT_BACKUP_DIR}/${name}.key" ]; then
        return 0
    fi
    return 1
}

# Securely erase secret from vault
vault_delete_secret() {
    local name=$(printf '%s' "$1" | tr -cd 'a-zA-Z0-9_-')
    [ -z "$name" ] && return 1

    for f in "${VAULT_DIR}/${name}".* "${VAULT_BACKUP_DIR}/${name}".*; do
        if [ -f "$f" ]; then
            shred_file "$f"
        fi
    done
    return 0
}

# Helper: Extract collision-proof vault slug for a given .conf file
# Uses normalized relative path under wg_config and short 8-char hash
get_conf_vault_slug() {
    local f="$1"
    [ -z "$f" ] && return 1

    local cfg_base="${CONFIG_DIR:-/etc/wgopilot/wg_config}"
    local rel="$f"
    case "$rel" in
        "${cfg_base}/"*) rel="${rel#"${cfg_base}/"}" ;;
        /*) rel=$(printf '%s' "$rel" | sed 's|^/||') ;;
    esac

    local no_ext="${rel%.conf}"
    local clean_base=$(printf '%s' "$no_ext" | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9_]/_/g; s/__*/_/g; s/^_//; s/_$//')
    [ -z "$clean_base" ] && clean_base="conf"

    local h=""
    if command -v sha256sum >/dev/null 2>&1; then
        h=$(printf '%s' "$rel" | sha256sum 2>/dev/null | awk '{print substr($1,1,8)}')
    fi
    [ -z "$h" ] && h=$(printf '%s' "$rel" | md5sum 2>/dev/null | awk '{print substr($1,1,8)}')
    [ -z "$h" ] && h="00000000"

    printf '%s_%s' "$clean_base" "$h"
}

# Automatically extract and vault PrivateKey & PresharedKey from .conf profile (Crash-Safe Atomic Rewrite)
vault_scrub_conf_file() {
    local conf_file="$1"
    local slug_path="${2:-$1}"
    [ -s "$conf_file" ] || return 1
    local slug=$(get_conf_vault_slug "$slug_path")
    [ -z "$slug" ] && return 1

    local old_u=$(umask)
    umask 077
    local tmp_conf="${conf_file}.tmp.$$"
    cp -f "$conf_file" "$tmp_conf" 2>/dev/null || { umask "$old_u"; return 1; }
    chmod 600 "$tmp_conf" 2>/dev/null

    local pk=$(grep -iE "^[ \t]*PrivateKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
    case "$pk" in
        *[Pp][Rr][Oo][Tt][Ee][Cc][Tt][Ee][Dd]*|VAULT_MANAGED*|*PROTECTED*|*YOUR_CLIENT_PRIVATE_KEY*|"")
            if [ "$pk" = "VAULT_MANAGED" ] || [ "$pk" = "VAULT_MANAGED_KEY" ] || echo "$pk" | grep -iq "PROTECTED"; then
                sed -i "s/^[ \t]*[Pp][Rr][Ii][Vv][Aa][Tt][Ee][Kk][Ee][Yy][ \t]*=.*/PrivateKey = VAULT_MANAGED:${slug}/" "$tmp_conf" 2>/dev/null
            fi
            ;;
        *)
            if vault_store_secret "conf_pk_${slug}" "$pk" && [ "$(vault_get_secret "conf_pk_${slug}" 2>/dev/null)" = "$pk" ]; then
                local cust_val=$(vault_get_secret "custom" 2>/dev/null)
                if [ -z "$cust_val" ]; then
                    vault_store_secret "custom" "$pk"
                fi
                unset -v cust_val
                sed -i "s/^[ \t]*[Pp][Rr][Ii][Vv][Aa][Tt][Ee][Kk][Ee][Yy][ \t]*=.*/PrivateKey = VAULT_MANAGED:${slug}/" "$tmp_conf" 2>/dev/null
            else
                unset -v pk
                shred_file "$tmp_conf"
                umask "$old_u"
                return 1
            fi
            ;;
    esac
    unset -v pk

    local psk=$(grep -iE "^[ \t]*PresharedKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
    case "$psk" in
        *[Pp][Rr][Oo][Tt][Ee][Cc][Tt][Ee][Dd]*|VAULT_MANAGED*|*PROTECTED*|"")
            if [ "$psk" = "VAULT_MANAGED" ] || [ "$psk" = "VAULT_MANAGED_KEY" ] || echo "$psk" | grep -iq "PROTECTED"; then
                sed -i "s/^[ \t]*[Pp][Rr][Ee][Ss][Hh][Aa][Rr][Ee][Dd][Kk][Ee][Yy][ \t]*=.*/PresharedKey = VAULT_MANAGED:${slug}/" "$tmp_conf" 2>/dev/null
            fi
            ;;
        *)
            if vault_store_secret "conf_psk_${slug}" "$psk" && [ "$(vault_get_secret "conf_psk_${slug}" 2>/dev/null)" = "$psk" ]; then
                sed -i "s/^[ \t]*[Pp][Rr][Ee][Ss][Hh][Aa][Rr][Ee][Dd][Kk][Ee][Yy][ \t]*=.*/PresharedKey = VAULT_MANAGED:${slug}/" "$tmp_conf" 2>/dev/null
            else
                unset -v psk
                shred_file "$tmp_conf"
                umask "$old_u"
                return 1
            fi
            ;;
    esac
    unset -v psk

    if [ -s "$tmp_conf" ]; then
        sync 2>/dev/null || true
        mv -f "$tmp_conf" "$conf_file" 2>/dev/null
        chmod 600 "$conf_file" 2>/dev/null
        sync 2>/dev/null || true
        umask "$old_u"
        return 0
    else
        shred_file "$tmp_conf"
        umask "$old_u"
        return 1
    fi
}

# Securely purge per-profile vaulted secrets when a .conf profile is deleted
vault_delete_conf_secrets() {
    local conf_file="$1"
    [ -z "$conf_file" ] && return 1
    if [ -f "$conf_file" ]; then
        local exp_pk exp_psk
        exp_pk=$(grep -iE "^[ \t]*PrivateKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
        case "$exp_pk" in
            VAULT_MANAGED:*) vault_delete_secret "conf_pk_${exp_pk#VAULT_MANAGED:}" 2>/dev/null || true ;;
        esac
        exp_psk=$(grep -iE "^[ \t]*PresharedKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
        case "$exp_psk" in
            VAULT_MANAGED:*) vault_delete_secret "conf_psk_${exp_psk#VAULT_MANAGED:}" 2>/dev/null || true ;;
        esac
    fi
    local slug=$(get_conf_vault_slug "$conf_file")
    if [ -n "$slug" ]; then
        vault_delete_secret "conf_pk_${slug}" 2>/dev/null || true
        vault_delete_secret "conf_psk_${slug}" 2>/dev/null || true
    fi
    local old_slug=$(basename "$conf_file" .conf 2>/dev/null | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9_]/_/g')
    if [ -n "$old_slug" ] && [ "$old_slug" != "$slug" ]; then
        vault_delete_secret "conf_pk_${old_slug}" 2>/dev/null || true
        vault_delete_secret "conf_psk_${old_slug}" 2>/dev/null || true
    fi
    return 0
}

# Resolve PrivateKey for a .conf file (from vault if VAULT_MANAGED or empty)
vault_resolve_conf_private_key() {
    local conf_file="$1"
    [ -f "$conf_file" ] || return 1
    local raw=$(grep -iE "^[ \t]*PrivateKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
    case "$raw" in
        VAULT_MANAGED*|"")
            ;;
        *)
            echo "$raw"
            return 0
            ;;
    esac

    local explicit_slug=""
    case "$raw" in
        VAULT_MANAGED:*)
            explicit_slug="${raw#VAULT_MANAGED:}"
            ;;
    esac

    local val=""
    if [ -n "$explicit_slug" ]; then
        val=$(vault_get_secret "conf_pk_${explicit_slug}" 2>/dev/null)
    fi
    if [ -z "$val" ]; then
        local slug=$(get_conf_vault_slug "$conf_file")
        [ -n "$slug" ] && val=$(vault_get_secret "conf_pk_${slug}" 2>/dev/null)
        if [ -z "$val" ]; then
            local old_slug=$(basename "$conf_file" .conf | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9_]/_/g')
            [ -n "$old_slug" ] && val=$(vault_get_secret "conf_pk_${old_slug}" 2>/dev/null)
        fi
    fi
    [ -z "$val" ] && [ -n "${PROVIDER:-}" ] && val=$(vault_get_secret "$PROVIDER" 2>/dev/null)
    [ -z "$val" ] && val=$(vault_get_secret "custom" 2>/dev/null)
    echo "$val"
}

# Resolve PresharedKey for a .conf file (from vault if VAULT_MANAGED)
vault_resolve_conf_preshared_key() {
    local conf_file="$1"
    [ -f "$conf_file" ] || return 1
    local raw=$(grep -iE "^[ \t]*PresharedKey[ \t]*=" "$conf_file" 2>/dev/null | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r' | head -n1)
    case "$raw" in
        VAULT_MANAGED*|"")
            ;;
        *)
            echo "$raw"
            return 0
            ;;
    esac

    local explicit_slug=""
    case "$raw" in
        VAULT_MANAGED:*)
            explicit_slug="${raw#VAULT_MANAGED:}"
            ;;
    esac

    local val=""
    if [ -n "$explicit_slug" ]; then
        val=$(vault_get_secret "conf_psk_${explicit_slug}" 2>/dev/null)
    fi
    if [ -z "$val" ]; then
        local slug=$(get_conf_vault_slug "$conf_file")
        [ -n "$slug" ] && val=$(vault_get_secret "conf_psk_${slug}" 2>/dev/null)
        if [ -z "$val" ]; then
            local old_slug=$(basename "$conf_file" .conf | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9_]/_/g')
            [ -n "$old_slug" ] && val=$(vault_get_secret "conf_psk_${old_slug}" 2>/dev/null)
        fi
    fi
    echo "$val"
}

# Export .conf file with keys decrypted in RAM (leaving on-disk file untouched)
vault_export_conf_with_keys() {
    local conf_file="$1"
    [ -f "$conf_file" ] || return 1
    local pk=$(vault_resolve_conf_private_key "$conf_file" 2>/dev/null)
    local psk=$(vault_resolve_conf_preshared_key "$conf_file" 2>/dev/null)

    while IFS= read -r line || [ -n "$line" ]; do
        case "$line" in
            [Pp][Rr][Ii][Vv][Aa][Tt][Ee][Kk][Ee][Yy]*=*[Vv][Aa][Uu][Ll][Tt]_[Mm][Aa][Nn][Aa][Gg][Ee][Dd]*)
                if [ -n "$pk" ]; then
                    printf "PrivateKey = %s\n" "$pk"
                else
                    printf "%s\n" "$line"
                fi
                ;;
            [Pp][Rr][Ee][Ss][Hh][Aa][Rr][Ee][Dd][Kk][Ee][Yy]*=*[Vv][Aa][Uu][Ll][Tt]_[Mm][Aa][Nn][Aa][Gg][Ee][Dd]*)
                if [ -n "$psk" ]; then
                    printf "PresharedKey = %s\n" "$psk"
                else
                    printf "%s\n" "$line"
                fi
                ;;
            *)
                printf "%s\n" "$line"
                ;;
        esac
    done < "$conf_file"
    unset -v pk psk
}

_vault_enc_file_is_valid() {
    local enc_path="$1"
    local sha_path="$2"
    local hw_pass="$3"
    local port_pass="$4"
    local old_hw_pass="$5"
    [ -s "$enc_path" ] || return 1

    if command -v openssl >/dev/null 2>&1; then
        local dec=""
        if [ -n "$hw_pass" ]; then
            if dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
            if dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
        fi
        if [ -n "$port_pass" ]; then
            if dec=$(HW_PASS="$port_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
            if dec=$(HW_PASS="$port_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
        fi
        if [ -n "$old_hw_pass" ] && [ "$old_hw_pass" != "$hw_pass" ]; then
            if dec=$(HW_PASS="$old_hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
            if dec=$(HW_PASS="$old_hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -pass env:HW_PASS -base64 -A -in "$enc_path" 2>/dev/null) && _vault_decrypt_is_valid "$dec"; then
                unset -v dec
                return 0
            fi
        fi
        unset -v dec
    fi

    if [ -s "$sha_path" ]; then
        local exp_sum cur_sum=""
        exp_sum=$(awk 'NR==1 {print $1; exit}' "$sha_path" 2>/dev/null | tr -d ' \t\r\n')
        if [ -n "$exp_sum" ]; then
            if command -v sha256sum >/dev/null 2>&1; then
                cur_sum=$(sha256sum "$enc_path" 2>/dev/null | awk '{print $1}')
            elif command -v md5sum >/dev/null 2>&1; then
                cur_sum=$(md5sum "$enc_path" 2>/dev/null | awk '{print $1}')
            fi
            [ -n "$cur_sum" ] && [ "$cur_sum" = "$exp_sum" ] && return 0
        fi
        return 1
    fi

    if command -v openssl >/dev/null 2>&1; then
        return 1
    fi
    return 0
}

# Atomic copy helper with strict 0600 permissions for vault files
_vault_atomic_copy() {
    local _src="$1" _dst="$2"
    [ -s "$_src" ] || return 1
    local _old_u _tmp="${_dst}.tmp.$$"
    _old_u=$(umask)
    umask 077
    if cp -f "$_src" "$_tmp" 2>/dev/null && [ -s "$_tmp" ]; then
        chmod 600 "$_tmp" 2>/dev/null
        sync 2>/dev/null || true
        if mv -f "$_tmp" "$_dst" 2>/dev/null; then
            chmod 600 "$_dst" 2>/dev/null
            umask "$_old_u"
            return 0
        fi
    fi
    rm -f "$_tmp" 2>/dev/null
    umask "$_old_u"
    return 1
}

# Ensure all primary vault files have an up-to-date shadow mirror in .backup/
vault_sync_backup() {
    init_vault

    # Auto-migrate legacy unencrypted .key files to encrypted .enc
    if command -v openssl >/dev/null 2>&1; then
        for kf in "${VAULT_DIR}"/*.key "${VAULT_BACKUP_DIR}"/*.key; do
            [ -f "$kf" ] || continue
            local kname=$(basename "$kf" .key)
            [ -z "$kname" ] && continue
            local kval=$(cat "$kf" 2>/dev/null)
            if [ -n "$kval" ]; then
                vault_store_secret "$kname" "$kval" --force
            fi
            unset -v kval
            shred_file "$kf"
        done
    fi

    local hw_pass="" port_pass="" old_hw_pass=""
    if command -v openssl >/dev/null 2>&1; then
        hw_pass=$(get_hardware_key)
        port_pass=$(get_portable_key)
        if [ -s "${VAULT_DIR}/.hw_fp" ]; then
            old_hw_pass=$(cat "${VAULT_DIR}/.hw_fp" 2>/dev/null | tr -d '\r\n')
        elif [ -s "${VAULT_BACKUP_DIR}/.hw_fp" ]; then
            old_hw_pass=$(cat "${VAULT_BACKUP_DIR}/.hw_fp" 2>/dev/null | tr -d '\r\n')
        fi
        case "$old_hw_pass" in
            sha256:*|"") old_hw_pass="" ;;
        esac
    fi

    # Mirror any valid missing or newer .enc files to .backup/, or auto-heal corrupted primary from valid .backup/
    for f in "${VAULT_DIR}"/*.enc; do
        [ -f "$f" ] || continue
        local bname=$(basename "$f")
        local bf="${VAULT_BACKUP_DIR}/${bname}"
        local bsha="${VAULT_BACKUP_DIR}/${bname%.enc}.sha256"
        if _vault_enc_file_is_valid "$f" "$bsha" "$hw_pass" "$port_pass" "$old_hw_pass"; then
            if [ ! -f "$bf" ] || [ ! -s "$bf" ] || [ "$f" -nt "$bf" ] || ! _vault_enc_file_is_valid "$bf" "$bsha" "$hw_pass" "$port_pass" "$old_hw_pass"; then
                _vault_atomic_copy "$f" "$bf"
            fi
            if [ -s "$bf" ]; then
                local _sum="" _cur_sha=""
                if command -v sha256sum >/dev/null 2>&1; then
                    _sum=$(sha256sum "$bf" 2>/dev/null | awk '{print $1}')
                elif command -v md5sum >/dev/null 2>&1; then
                    _sum=$(md5sum "$bf" 2>/dev/null | awk '{print $1}')
                fi
                [ -s "$bsha" ] && _cur_sha=$(awk 'NR==1 {print $1; exit}' "$bsha" 2>/dev/null | tr -d ' \t\r\n')
                if [ -n "$_sum" ] && [ "$_cur_sha" != "$_sum" ]; then
                    local _sha_u _tmp_sha="${bsha}.tmp.$$"
                    _sha_u=$(umask)
                    umask 077
                    if printf '%s\n' "$_sum" > "$_tmp_sha" 2>/dev/null && [ -s "$_tmp_sha" ]; then
                        chmod 600 "$_tmp_sha" 2>/dev/null
                        sync 2>/dev/null || true
                        mv -f "$_tmp_sha" "$bsha" 2>/dev/null || rm -f "$_tmp_sha" 2>/dev/null
                        chmod 600 "$bsha" 2>/dev/null
                    else
                        rm -f "$_tmp_sha" 2>/dev/null
                    fi
                    umask "$_sha_u"
                fi
            fi
        else
            if [ -s "$bf" ] && _vault_enc_file_is_valid "$bf" "$bsha" "$hw_pass" "$port_pass" "$old_hw_pass"; then
                _vault_atomic_copy "$bf" "$f"
            fi
        fi
    done

    # Self-heal missing or empty primary .enc from valid .backup/
    for bf in "${VAULT_BACKUP_DIR}"/*.enc; do
        [ -s "$bf" ] || continue
        local bname=$(basename "$bf")
        local pf="${VAULT_DIR}/${bname}"
        local bsha="${VAULT_BACKUP_DIR}/${bname%.enc}.sha256"
        if [ ! -f "$pf" ] || [ ! -s "$pf" ]; then
            if _vault_enc_file_is_valid "$bf" "$bsha" "$hw_pass" "$port_pass" "$old_hw_pass"; then
                _vault_atomic_copy "$bf" "$pf"
            fi
        fi
    done
    unset -v hw_pass port_pass old_hw_pass
}

# Rebind all encrypted secrets to the current router's hardware fingerprint
vault_rebind_all_secrets() {
    init_vault
    local enc_count=0 seen_names=" " hw_pass="" need_backup_sync=0
    command -v openssl >/dev/null 2>&1 && hw_pass=$(get_hardware_key)
    for f in "${VAULT_DIR}"/*.enc "${VAULT_BACKUP_DIR}"/*.enc; do
        [ -f "$f" ] || continue
        local bname=$(basename "$f" .enc)
        [ -z "$bname" ] && continue
        case "$seen_names" in *" ${bname} "*) continue ;; esac
        seen_names="${seen_names}${bname} "

        local val="" hw_ok=0 pf="${VAULT_DIR}/${bname}.enc"
        if [ -n "$hw_pass" ] && [ -s "$pf" ]; then
            local _hw_dec=""
            if _hw_dec=$(HW_PASS="$hw_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 20000 -pass env:HW_PASS -base64 -A -in "$pf" 2>/dev/null) && _vault_decrypt_is_valid "$_hw_dec"; then
                hw_ok=1
                val="$_hw_dec"
            fi
            unset -v _hw_dec
        fi
        if [ "$hw_ok" -eq 1 ]; then
            [ ! -s "${VAULT_BACKUP_DIR}/${bname}.enc" ] && need_backup_sync=1
            enc_count=$((enc_count + 1))
        else
            val=$(vault_get_secret "$bname" 2>/dev/null)
            if [ -n "$val" ]; then
                vault_store_secret "$bname" "$val" --force
                enc_count=$((enc_count + 1))
            fi
        fi
        unset -v val
    done
    unset -v hw_pass
    [ "$need_backup_sync" -eq 1 ] && vault_sync_backup >/dev/null 2>&1 || true

    # Sync active provider's private key to uci network.${INTERFACE}.private_key
    local cur_provider=""
    if [ -f "/etc/wgopilot.conf" ]; then
        cur_provider=$(grep -E '^[[:space:]]*PROVIDER=' /etc/wgopilot.conf 2>/dev/null | cut -d'=' -f2- | tr -d ' "\r\n')
    fi
    local iface="${INTERFACE:-wgopilot}"
    if [ -n "$cur_provider" ] && command -v uci >/dev/null 2>&1; then
        local pk=""
        pk=$(vault_get_secret "$cur_provider" 2>/dev/null)
        [ -z "$pk" ] && pk=$(vault_get_secret "custom" 2>/dev/null)
        if [ -n "$pk" ] && is_wireguard_private_key_valid "$pk" && uci -q get "network.${iface}" >/dev/null 2>&1; then
            local cur_uci_pk=""
            cur_uci_pk=$(uci -q get "network.${iface}.private_key" 2>/dev/null)
            if [ "$cur_uci_pk" != "$pk" ]; then
                printf 'set network.%s.private_key=%s\ncommit network\n' "$iface" "$pk" | uci -q batch 2>/dev/null
            fi
            unset -v cur_uci_pk
        fi
        unset -v pk
    fi
    return 0
}

case "${0##*/}" in
    vault.sh)
        case "${1:-}" in
            --rebind-all)
                vault_rebind_all_secrets
                exit $?
                ;;
            --delete-conf-secrets)
                vault_delete_conf_secrets "$2"
                exit $?
                ;;
            --scrub-conf)
                vault_scrub_conf_file "$2"
                exit $?
                ;;
            --export-conf)
                vault_export_conf_with_keys "$2"
                exit $?
                ;;
            --get)
                vault_get_secret "$2"
                exit $?
                ;;
            --set)
                vault_store_secret "$2" "$3" "${4:-}"
                exit $?
                ;;
            --delete)
                vault_delete_secret "$2"
                exit $?
                ;;
            --sync-backup)
                vault_sync_backup
                exit $?
                ;;
        esac
        ;;
esac


