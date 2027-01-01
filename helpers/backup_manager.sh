#!/bin/sh
# ==============================================================================
# Helper: Dynamic Backup & Restore Manager (Self-Cleaning)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

trap 'stty echo 2>/dev/null; unset -v enc_pass enc_pass2 dec_pass 2>/dev/null; rm -f "/tmp/wgopilot_bak_idx.$$.txt" "/tmp/wgopilot_arc_net.$$.tmp" "${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}.tmp.$$" 2>/dev/null' EXIT INT TERM HUP

_backup_read_secret() {
    case "${1:-}" in
        ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    local _br_v=""
    local _old_tty=""
    if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
        _old_tty=$(stty -g 2>/dev/null)
        stty -echo 2>/dev/null
    fi
    if ! IFS= read -r _br_v; then
        if [ -n "$_old_tty" ]; then
            stty "$_old_tty" 2>/dev/null || stty echo 2>/dev/null
        else
            stty echo 2>/dev/null
        fi
        echo ""
        return 1
    fi
    if [ -n "$_old_tty" ]; then
        stty "$_old_tty" 2>/dev/null || stty echo 2>/dev/null
    else
        stty echo 2>/dev/null
    fi
    echo ""
    local _cr
    _cr=$(printf '\r')
    _br_v="${_br_v%"$_cr"}"
    eval "$1=\$_br_v"
    unset -v _br_v
    return 0
}

DEFAULT_BACKUP_DIR="${DIR_BACKUPS:-/etc/wgopilot/backups}"
if [ -d "$DEFAULT_BACKUP_DIR" ]; then
    [ -w "$DEFAULT_BACKUP_DIR" ] || DEFAULT_BACKUP_DIR="${INSTALL_DIR}/backups"
else
    _bk_parent=$(dirname "$DEFAULT_BACKUP_DIR")
    [ -d "$_bk_parent" ] || _bk_parent=$(dirname "$_bk_parent")
    [ -w "$_bk_parent" ] || DEFAULT_BACKUP_DIR="${INSTALL_DIR}/backups"
    unset -v _bk_parent
fi

get_backup_dir() {
    echo "Folder: ${DEFAULT_BACKUP_DIR}"
    printf "New path [Enter default, 0 cancel]: "
    if ! read_choice INPUT_DIR; then return 1; fi
    
    if [ "$INPUT_DIR" = "0" ]; then
        echo "⏩ Operation cancelled."
        return 1
    fi

    TARGET_DIR="${INPUT_DIR:-$DEFAULT_BACKUP_DIR}"
    TARGET_DIR=$(echo "$TARGET_DIR" | tr -d '\r ' | awk '{print $1}')

    if [ ! -d "$TARGET_DIR" ]; then
        echo ""
        echo "⚠️ Folder '$TARGET_DIR' not found."
        if ! confirm_prompt "Create it now?" "y"; then
            echo "❌ Destination unavailable."
            return 1
        fi
        mkdir -p "$TARGET_DIR" 2>/dev/null
        if [ $? -ne 0 ]; then
            display_error_banner \
                "Failed to Create Backup Folder" \
                "Could not create folder: '$TARGET_DIR' (Permission denied or read-only filesystem)" \
                "Use a writable path such as /tmp/backups or ${INSTALL_DIR}/backups." \
                "Check storage space with 'df -h'."
            pause "Press Enter to return..."
            return 1
        fi
        echo "✓ Directory created successfully."
    fi

    SELECTED_BACKUP_DIR="$TARGET_DIR"
    return 0
}

create_automatic_backup() {
    local _ab_rc=0
    local old_u=$(umask)
    umask 077
    mkdir -p "$DEFAULT_BACKUP_DIR" 2>/dev/null || _ab_rc=1
    chmod 700 "$DEFAULT_BACKUP_DIR" 2>/dev/null
    local latest_bak=$(ls -1t "${DEFAULT_BACKUP_DIR}"/network_config_*.bak 2>/dev/null | head -n1)
    if [ -f /etc/config/network ] && { [ -z "$latest_bak" ] || ! cmp -s /etc/config/network "$latest_bak" 2>/dev/null; }; then
        STAMP=$(date +%Y%m%d_%H%M%S)
        local bak_f="${DEFAULT_BACKUP_DIR}/network_config_${STAMP}.bak"
        cp /etc/config/network "$bak_f" 2>/dev/null || _ab_rc=1
        chmod 600 "$bak_f" 2>/dev/null
    fi
    umask "$old_u"
    
    # Cap automatic backups at 10 files and prune backups older than 3 days
    ls -1t "${DEFAULT_BACKUP_DIR}"/network_config_*.bak 2>/dev/null | tail -n +11 | xargs rm -f 2>/dev/null || true
    find "$DEFAULT_BACKUP_DIR" -name "network_config_*.bak" -mtime +3 -exec rm {} \; 2>/dev/null || true
    return "$_ab_rc"
}

create_manual_backup() {
    clear_screen
    hr
    echo "     💾  CREATE FULL SNAPSHOT BACKUP 💾   "
    hr
    get_backup_dir || return 1
    echo ""
    echo "Optional AES-256 Encryption:"
    echo "  Press Enter for unencrypted .tar.gz,"
    echo "  or enter passphrase for .tar.gz.enc"
    printf "Passphrase [Enter = unencrypted]: "
    local enc_pass="" enc_pass2=""
    if ! _backup_read_secret enc_pass; then return 1; fi
    if [ -n "$enc_pass" ]; then
        printf "Confirm Passphrase: "
        if ! _backup_read_secret enc_pass2; then
            unset -v enc_pass
            return 1
        fi
        if [ "$enc_pass" != "$enc_pass2" ]; then
            unset -v enc_pass enc_pass2
            echo "❌ Passphrases do not match. Cancelled."
            pause
            return 1
        fi
        unset -v enc_pass2
    fi
    local old_def="$DEFAULT_BACKUP_DIR"
    DEFAULT_BACKUP_DIR="$SELECTED_BACKUP_DIR"
    local snap_json
    snap_json=$(create_snapshot_tar "$enc_pass")
    unset -v enc_pass
    DEFAULT_BACKUP_DIR="$old_def"
    local stamp=$(date +%Y%m%d_%H%M%S)
    local bak_file="${SELECTED_BACKUP_DIR}/network_config_${stamp}.bak"
    local old_u=$(umask)
    umask 077
    chmod 700 "$SELECTED_BACKUP_DIR" 2>/dev/null
    cp /etc/config/network "$bak_file" 2>/dev/null && chmod 600 "$bak_file" 2>/dev/null
    umask "$old_u"
    local snap_fn snap_err
    snap_fn=$(echo "$snap_json" | grep -o '"filename":"[^"]*"' | cut -d'"' -f4)
    snap_err=$(echo "$snap_json" | grep -o '"message":"[^"]*"' | cut -d'"' -f4)
    local _mb_rc=0
    if echo "$snap_json" | grep -q '"status":"ok"' && [ -n "$snap_fn" ] && [ -f "${SELECTED_BACKUP_DIR}/${snap_fn}" ]; then
        echo "✓ Full Snapshot & Vault Backup created:"
        printf '%s\n' "${SELECTED_BACKUP_DIR}/${snap_fn}" | fold -s -w 40 | sed 's/^/  /'
        echo "✓ Network config backup created:"
        printf '%s\n' "$bak_file" | fold -s -w 40 | sed 's/^/  /'
        find "$SELECTED_BACKUP_DIR" -name "network_config_*.bak" -mtime +3 -exec rm {} \; 2>/dev/null || true
    else
        _mb_rc=1
        display_error_banner \
            "Failed to Write Backup File" \
            "${snap_err:-Could not create snapshot in $SELECTED_BACKUP_DIR}" \
            "Verify write permissions, openssl-util, and disk space."
    fi
    pause
    return "$_mb_rc"
}

_select_backup_file() {
    local scope="${1:-restore}"
    SELECTED_BAK_FILE=""
    local idx_tmp="/tmp/wgopilot_bak_idx.$$.txt"
    : > "$idx_tmp"
    local raw_list=""
    if [ "$scope" = "all" ]; then
        raw_list=$(ls -1t "${SELECTED_BACKUP_DIR}"/*.tar.gz "${SELECTED_BACKUP_DIR}"/*.tar.gz.enc "${SELECTED_BACKUP_DIR}"/*.bak 2>/dev/null)
    else
        raw_list=$(ls -1t "${SELECTED_BACKUP_DIR}"/wgopilot_*.tar.gz "${SELECTED_BACKUP_DIR}"/wgopilot_*.tar.gz.enc "${SELECTED_BACKUP_DIR}"/network_config_*.bak 2>/dev/null)
    fi

    local idx=0 b=""
    while IFS= read -r b; do
        [ -n "$b" ] || continue
        [ -f "$b" ] && [ ! -L "$b" ] || continue
        idx=$((idx + 1))
        if [ "$idx" -eq 1 ]; then
            echo ""
            echo "Available Snapshots & Backups:"
        fi
        printf '%s\n' "$b" >> "$idx_tmp"
        local fname fbytes fsize="" badge="📄" disp_fn
        fname=$(basename "$b")
        fbytes=$(wc -c < "$b" 2>/dev/null | tr -dc '0-9')
        if [ -n "$fbytes" ]; then
            if [ "$fbytes" -ge 1048576 ] 2>/dev/null; then
                fsize="$(( (fbytes + 524288) / 1048576 ))MB"
            elif [ "$fbytes" -ge 1024 ] 2>/dev/null; then
                fsize="$(( (fbytes + 512) / 1024 ))KB"
            else
                fsize="${fbytes}B"
            fi
        fi
        case "$fname" in
            *.enc) badge="🔒" ;;
        esac
        disp_fn="$fname"
        if [ "${#disp_fn}" -gt 23 ]; then
            disp_fn="$(printf '%s' "$disp_fn" | cut -c1-20).."
        fi
        echo "  ${idx}) ${badge} ${disp_fn}${fsize:+ ($fsize)}"
    done <<EOF
$raw_list
EOF

    if [ "$idx" -eq 0 ]; then
        rm -f "$idx_tmp" 2>/dev/null
        echo "No snapshots or backups in"
        printf '%s\n' "'${SELECTED_BACKUP_DIR}'." | fold -s -w 42
        pause "Press Enter to return..."
        return 2
    fi

    hr
    printf "Option [0/q back, 1-%d]: " "$idx"
    local choice=""
    if ! read_choice choice; then
        rm -f "$idx_tmp" 2>/dev/null
        return 2
    fi
    choice=$(printf '%s' "$choice" | tr -d '\r ')
    case "$choice" in
        ''|0|[qQ])
            rm -f "$idx_tmp" 2>/dev/null
            return 2
            ;;
    esac
    if ! printf '%s' "$choice" | grep -qE '^[0-9]+$' || [ "$choice" -lt 1 ] || [ "$choice" -gt "$idx" ]; then
        rm -f "$idx_tmp" 2>/dev/null
        echo "❌ Invalid choice (enter 1-${idx} or 0)."
        return 1
    fi
    SELECTED_BAK_FILE=$(sed -n "${choice}p" "$idx_tmp")
    rm -f "$idx_tmp" 2>/dev/null
    if [ -z "$SELECTED_BAK_FILE" ] || [ ! -f "$SELECTED_BAK_FILE" ]; then
        echo "❌ Selected snapshot not found."
        return 1
    fi
    return 0
}

restore_backup_wizard() {
    clear_screen
    hr
    echo "    💾  RESTORE SNAPSHOT OR BACKUP 💾     "
    hr
    get_backup_dir || return 1

    local _pk_rc=0
    _select_backup_file "restore" || _pk_rc=$?
    [ "$_pk_rc" -eq 2 ] && return 0
    if [ "$_pk_rc" -ne 0 ]; then
        pause
        return 1
    fi

    local selected_bak="$SELECTED_BAK_FILE"
    if [ -n "$selected_bak" ] && [ -f "$selected_bak" ]; then
        local sel_fn=$(basename "$selected_bak")
        if is_away_mode_active; then
            if ! confirm_away_mode_change "Restore Snapshot '${sel_fn}'"; then
                echo "⏩ Restore cancelled."
                pause
                return 0
            fi
        elif is_interactive_tty && ! confirm_prompt "Overwrite current configuration with snapshot '${sel_fn}'?" "n"; then
            echo "⏩ Restore cancelled."
            pause
            return 0
        fi
        if echo "$sel_fn" | grep -qE '\.tar\.gz(\.enc)?$'; then
            local dec_pass=""
            if echo "$sel_fn" | grep -q '\.enc$'; then
                printf "Decryption Passphrase [0 cancel]: "
                if ! _backup_read_secret dec_pass; then return 0; fi
                if [ -z "$dec_pass" ] || [ "$dec_pass" = "0" ]; then
                    unset -v dec_pass
                    echo "⏩ Restore cancelled."
                    pause
                    return 0
                fi
            fi
            local old_def="$DEFAULT_BACKUP_DIR"
            DEFAULT_BACKUP_DIR="$SELECTED_BACKUP_DIR"
            local res_json
            res_json=$(restore_snapshot_tar "$sel_fn" "$dec_pass")
            unset -v dec_pass
            DEFAULT_BACKUP_DIR="$old_def"
            local res_msg _rw_rc=0
            res_msg=$(echo "$res_json" | grep -o '"message":"[^"]*"' | cut -d'"' -f4)
            if echo "$res_json" | grep -q '"status":"ok"'; then
                echo "✓ ${res_msg:-Restored full snapshot and rebound Hardware Vault!}"
            else
                _rw_rc=1
                echo "❌ ${res_msg:-Snapshot restore failed.}"
            fi
            pause
            return "$_rw_rc"
        else
            if ! grep -q '^config interface' "$selected_bak" 2>/dev/null; then
                echo "❌ Invalid UCI network backup file."
                pause
                return 1
            fi
            mkdir -p "$DEFAULT_BACKUP_DIR" 2>/dev/null
            [ -f /etc/config/network ] && cp -f /etc/config/network "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
            chmod 600 "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
            if ! cp "$selected_bak" /etc/config/network; then
                echo "❌ Failed to restore network config."
                pause
                return 1
            fi
            chmod 600 /etc/config/network 2>/dev/null
            uci commit network 2>/dev/null
            /etc/init.d/network reload >/dev/null 2>&1
            if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "" 2>/dev/null)" = "ovpn" ] && [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
            else
                bounce_wireguard "$INTERFACE"
            fi
            echo "✓ Restored from ${selected_bak}!"
            echo "✓ Saved snapshot, reloaded & bounced."
        fi
    fi
    pause
}

delete_backup_wizard() {
    clear_screen
    hr
    echo "     🗑️  DELETE BACKUP SNAPSHOT 🗑️      "
    hr
    get_backup_dir || return 1

    local _pk_rc=0
    _select_backup_file "all" || _pk_rc=$?
    [ "$_pk_rc" -eq 2 ] && return 0
    if [ "$_pk_rc" -ne 0 ]; then
        pause
        return 1
    fi

    local canon_dir="" base_fn="" canon_target="" parent_canon=""
    canon_dir=$(cd "$SELECTED_BACKUP_DIR" 2>/dev/null && pwd -P)
    base_fn=$(basename "$SELECTED_BAK_FILE")
    if [ -z "$canon_dir" ] || [ -z "$base_fn" ] || [ "$base_fn" = "." ] || [ "$base_fn" = ".." ]; then
        echo "❌ Invalid backup directory or file."
        pause
        return 1
    fi
    case "$SELECTED_BAK_FILE" in
        */../*|*/..|../*|..)
            echo "❌ Rejected unsafe file path."
            pause
            return 1
            ;;
    esac
    case "$base_fn" in
        */*|*\\*)
            echo "❌ Rejected unsafe filename."
            pause
            return 1
            ;;
        *.tar.gz|*.tar.gz.enc|*.bak) ;;
        *)
            echo "❌ Unsupported snapshot file type."
            pause
            return 1
            ;;
    esac

    canon_target="${canon_dir}/${base_fn}"
    parent_canon=$(cd "$(dirname "$canon_target")" 2>/dev/null && pwd -P)
    if [ "$parent_canon" != "$canon_dir" ] || [ -L "$canon_target" ] || [ ! -f "$canon_target" ]; then
        echo "❌ Snapshot must reside inside backup"
        echo "   directory."
        pause
        return 1
    fi
    case "$canon_target" in
        "${canon_dir}/"*) ;;
        *)
            echo "❌ Path validation failed."
            pause
            return 1
            ;;
    esac

    local _dw_rc=0
    if confirm_prompt "Delete snapshot '${base_fn}'?" "n"; then
        if rm -f -- "$canon_target" 2>/dev/null && [ ! -e "$canon_target" ]; then
            printf '%s\n' "✓ Deleted snapshot: ${base_fn}" | fold -s -w 42
        else
            _dw_rc=1
            printf '%s\n' "❌ Failed to delete: ${base_fn}" | fold -s -w 42
        fi
    else
        echo "⏩ Delete cancelled."
    fi
    pause
    return "$_dw_rc"
}

backup_menu() {
    is_interactive_tty || { echo "Interactive TTY required (or pass --json/--text)." >&2; exit 2; }
    while true; do
        clear_screen
        hr
        echo "      💾  CONFIG BACKUP & RESTORE 💾      "
        hr
        echo "Storage: $DEFAULT_BACKUP_DIR"
        hd
        echo "  1) 💾 Create Backup Now"
        echo "  2) 🔄 Restore Config from Backup"
        echo "  3) 🗑️  Delete Snapshot"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-3, J, 00, ?]: "
        if ! read_choice B_CHOICE; then return 0; fi

        case "$B_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "backup"
                ;;
            [jJ])
                related_tools_menu backup "Backup & Restore"
                [ $? -eq 99 ] && return 99
                ;;
            1) create_manual_backup ;;
            2) restore_backup_wizard ;;
            3) delete_backup_wizard ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
    done
}

list_backups_json() {
    printf '{"status":"ok","backups":['
    local first=1 f
    if [ -d "$DEFAULT_BACKUP_DIR" ]; then
        for f in "$DEFAULT_BACKUP_DIR"/*.tar.gz "$DEFAULT_BACKUP_DIR"/*.tar.gz.enc "$DEFAULT_BACKUP_DIR"/*.bak; do
            [ -f "$f" ] || continue
            local fname="${f##*/}"
            local fsize=$(wc -c < "$f" 2>/dev/null)
            local fdate=$(date -r "$f" "+%Y-%m-%d %H:%M:%S" 2>/dev/null)
            local fenc="false"
            case "$fname" in *.enc) fenc="true" ;; esac
            [ $first -eq 0 ] && printf ','
            first=0
            printf '{"filename":"%s","encrypted":%s,"size":%d,"date":"%s"}' "$(jesc "$fname")" "$fenc" "${fsize:-0}" "$(jesc "$fdate")"
        done
    fi
    printf ']}\n'
}

create_snapshot_tar() {
    local enc_pass="$1"
    local old_u=$(umask)
    umask 077
    mkdir -p "$DEFAULT_BACKUP_DIR" 2>/dev/null
    chmod 700 "$DEFAULT_BACKUP_DIR" 2>/dev/null
    local stamp=$(date +%Y%m%d_%H%M%S)
    local arc_file="${DEFAULT_BACKUP_DIR}/wgopilot_${stamp}.tar.gz"

    # Rebind vault secrets to ensure portable shadow copies are fresh
    if [ -f "${HELPERS_DIR}/vault.sh" ]; then
        . "${HELPERS_DIR}/vault.sh"
        command -v vault_rebind_all_secrets >/dev/null 2>&1 && vault_rebind_all_secrets >/dev/null 2>&1 || true
    fi
    mkdir -p /etc/wgopilot 2>/dev/null
    local _bn_tmp="/tmp/.wgop_bn.$$"
    if [ -f /tmp/sysinfo/board_name ]; then
        cat /tmp/sysinfo/board_name > "$_bn_tmp" 2>/dev/null
    elif command -v ubus >/dev/null 2>&1; then
        ubus call system board 2>/dev/null | grep -o '"board_name":"[^"]*"' | cut -d'"' -f4 > "$_bn_tmp" 2>/dev/null
    fi
    if [ -s "$_bn_tmp" ] && { [ ! -f /etc/wgopilot/.backup_board_name ] || ! cmp -s "$_bn_tmp" /etc/wgopilot/.backup_board_name 2>/dev/null; }; then
        cp -f "$_bn_tmp" /etc/wgopilot/.backup_board_name.tmp.$$ 2>/dev/null && chmod 600 /etc/wgopilot/.backup_board_name.tmp.$$ 2>/dev/null && mv -f /etc/wgopilot/.backup_board_name.tmp.$$ /etc/wgopilot/.backup_board_name 2>/dev/null || rm -f /etc/wgopilot/.backup_board_name.tmp.$$ 2>/dev/null
    fi
    rm -f "$_bn_tmp" 2>/dev/null

    local b_targets=""
    for p in \
        /etc/config/network \
        /etc/config/firewall \
        /etc/config/dhcp \
        /etc/wgopilot.conf \
        /etc/wgopilot_session \
        /etc/wgopilot_domains.conf \
        /etc/wgopilot_iface_bypass.conf \
        /etc/wgopilot_devices.conf \
        /etc/wgopilot_devices_blocked.conf \
        /etc/wgopilot_devices_strict.conf \
        /etc/wgopilot_devices_vpn.conf \
        /etc/wgopilot_dns_resolvers.conf \
        /etc/wgopilot_notify.conf \
        /etc/wgopilot/vault \
        /etc/wgopilot/wg_config \
        /etc/wgopilot/ovpn_config \
        /etc/wgopilot/server \
        /etc/wgopilot/hooks \
        /etc/wgopilot/custom_providers.conf \
        /etc/wgopilot/device_names.conf \
        /etc/wgopilot/device_names.txt \
        /etc/wgopilot/app_catalog.conf \
        /etc/wgopilot/i18n_active.json \
        /etc/wgopilot/installed_packages.list \
        /etc/wgopilot/update.conf \
        /etc/wgopilot/.backup_board_name \
        /etc/wgopilot/bypass_presets.conf \
        /etc/wgopilot/bypass_tree.json \
        /etc/wgopilot_notes \
        /etc/wgopilot_links.conf \
        /etc/crontabs/root \
        /usr/share/wgopilot/helpers/aliases.txt \
        /usr/share/wgopilot/aliases.txt \
        /etc/wgopilot/aliases.txt \
        /etc/sysctl.d/99-wgopilot-tuning.conf; do
        [ -e "$p" ] && b_targets="$b_targets $p"
    done

    # Dynamically include any additional user files in /etc/wgopilot (excluding backups, tx journals, temp files)
    if [ -d /etc/wgopilot ]; then
        for _f in /etc/wgopilot/* /etc/wgopilot/.[!.]*; do
            [ -e "$_f" ] || continue
            case "$_f" in
                /etc/wgopilot/backups*|*/.tx_journal*|*/*.tmp.*|*.tmp.*) continue ;;
            esac
            case " $b_targets " in
                *" $_f "*) ;;
                *) b_targets="$b_targets $_f" ;;
            esac
        done
    fi

    local tmp_base="/tmp/wgopilot_snap_${stamp}.$$"
    local tmp_arc="${tmp_base}.tar.gz"
    local tmp_enc="${tmp_base}.tar.gz.enc"
    rm -f "$tmp_arc" "$tmp_enc" 2>/dev/null
    if [ -z "$b_targets" ] || ! tar -czf "$tmp_arc" $b_targets 2>/dev/null || [ ! -s "$tmp_arc" ] || ! tar -tzf "$tmp_arc" >/dev/null 2>&1; then
        rm -f "$tmp_arc" "$tmp_enc" 2>/dev/null
        unset -v enc_pass
        umask "$old_u"
        echo '{"status":"error","message":"Failed to create backup archive in /tmp (insufficient RAM or tar error)."}'
        return 1
    fi
    chmod 600 "$tmp_arc" 2>/dev/null

    local staged_file="$tmp_arc"
    local out_file="$arc_file"
    local out_name="wgopilot_${stamp}.tar.gz"
    local is_enc="false"
    if [ -n "$enc_pass" ]; then
        if ! command -v openssl >/dev/null 2>&1; then
            rm -f "$tmp_arc" "$tmp_enc" 2>/dev/null
            unset -v enc_pass
            umask "$old_u"
            echo '{"status":"error","message":"openssl-util is required for passphrase-encrypted backups."}'
            return 1
        fi
        if WGOPILOT_BACKUP_PASS="$enc_pass" openssl enc -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass env:WGOPILOT_BACKUP_PASS -in "$tmp_arc" -out "$tmp_enc" 2>/dev/null && [ -s "$tmp_enc" ]; then
            chmod 600 "$tmp_enc" 2>/dev/null
            rm -f "$tmp_arc" 2>/dev/null
            staged_file="$tmp_enc"
            out_file="${arc_file}.enc"
            out_name="wgopilot_${stamp}.tar.gz.enc"
            is_enc="true"
        else
            rm -f "$tmp_arc" "$tmp_enc" 2>/dev/null
            unset -v enc_pass
            umask "$old_u"
            echo '{"status":"error","message":"Failed to encrypt backup archive with OpenSSL."}'
            return 1
        fi
        unset -v enc_pass
    fi

    local out_tmp="${out_file}.tmp.$$"
    if ! cp -f "$staged_file" "$out_tmp" 2>/dev/null || [ ! -s "$out_tmp" ]; then
        rm -f "$out_tmp" "$tmp_arc" "$tmp_enc" 2>/dev/null
        umask "$old_u"
        echo '{"status":"error","message":"Failed to write verified backup archive to flash (disk may be full)."}'
        return 1
    fi
    chmod 600 "$out_tmp" 2>/dev/null
    if ! mv -f "$out_tmp" "$out_file" 2>/dev/null; then
        rm -f "$out_tmp" "$tmp_arc" "$tmp_enc" 2>/dev/null
        umask "$old_u"
        echo '{"status":"error","message":"Failed to finalize backup archive on flash."}'
        return 1
    fi
    chmod 600 "$out_file" 2>/dev/null
    rm -f "$tmp_arc" "$tmp_enc" 2>/dev/null

    # Cap backup archives at 10 files to prevent flash exhaustion
    ls -1t "${DEFAULT_BACKUP_DIR}"/*.tar.gz "${DEFAULT_BACKUP_DIR}"/*.tar.gz.enc 2>/dev/null | tail -n +11 | xargs rm -f 2>/dev/null || true
    umask "$old_u"
    local sz=$(wc -c < "$out_file" 2>/dev/null)
    printf '{"status":"ok","filename":"%s","encrypted":%s,"size":%d}\n' "$(jesc "$out_name")" "$is_enc" "${sz:-0}"
}

restore_snapshot_tar() {
    local fname="$1"
    local dec_pass="$2"
    [ -z "$fname" ] && echo '{"status":"error","message":"Missing filename"}' && return 1
    fname=$(basename "$fname")
    local arc_file="${DEFAULT_BACKUP_DIR}/${fname}"
    if [ ! -f "$arc_file" ]; then
        unset -v dec_pass
        echo '{"status":"error","message":"File not found"}'
        return 1
    fi

    if echo "$fname" | grep -qE '\.tar\.gz(\.enc)?$'; then
        local old_du=$(umask)
        umask 077
        local work_arc="$arc_file"
        local tmp_dec=""
        local tar_listing=""
        if echo "$fname" | grep -q '\.enc$'; then
            if [ -z "$dec_pass" ]; then
                umask "$old_du"
                echo '{"status":"error","needs_passphrase":true,"message":"Passphrase required to decrypt .tar.gz.enc archive."}'
                return 1
            fi
            if ! command -v openssl >/dev/null 2>&1; then
                unset -v dec_pass
                umask "$old_du"
                echo '{"status":"error","message":"openssl-util is required to decrypt .tar.gz.enc archives."}'
                return 1
            fi
            tmp_dec="/tmp/wgopilot_restore_dec.$$.tar.gz"
            WGOPILOT_BACKUP_PASS="$dec_pass" openssl enc -d -aes-256-cbc -pbkdf2 -iter 100000 -salt -pass env:WGOPILOT_BACKUP_PASS -in "$arc_file" -out "$tmp_dec" 2>/dev/null || true
            [ -s "$tmp_dec" ] && tar_listing=$(tar -tvzf "$tmp_dec" 2>/dev/null) || tar_listing=""
            if [ -z "$tar_listing" ]; then
                WGOPILOT_BACKUP_PASS="$dec_pass" openssl enc -d -aes-256-cbc -pbkdf2 -salt -pass env:WGOPILOT_BACKUP_PASS -in "$arc_file" -out "$tmp_dec" 2>/dev/null || true
                [ -s "$tmp_dec" ] && tar_listing=$(tar -tvzf "$tmp_dec" 2>/dev/null) || tar_listing=""
            fi
            unset -v dec_pass
            if [ -z "$tar_listing" ]; then
                umask "$old_du"
                shred_file "$tmp_dec"
                echo '{"status":"error","message":"Decryption failed — incorrect passphrase or corrupt encrypted archive."}'
                return 1
            fi
            work_arc="$tmp_dec"
        else
            tar_listing=$(tar -tvzf "$work_arc" 2>/dev/null) || tar_listing=""
            if [ -z "$tar_listing" ]; then
                umask "$old_du"
                echo '{"status":"error","message":"Corrupt or invalid tar.gz archive"}'
                return 1
            fi
        fi

        local trav_entry
        trav_entry=$(printf '%s\n' "$tar_listing" | awk '
            /^[lhcbsp]/ { print "link"; exit }
            {
                p = $0
                if (!sub(/^[^[:space:]]+[[:space:]]+[^[:space:]]+[[:space:]]+[0-9]+[[:space:]]+[0-9-]+[[:space:]]+[0-9:]+[[:space:]]+/, "", p)) { print "bad"; exit }
                if (p ~ /(^|\/)\.\.(\/|$)/) { print "trav"; exit }
                sub(/^\.\//, "", p)
                sub(/^\//, "", p)
                if (p == "" || p == ".") next
                if ($1 ~ /^d/ && p ~ /^(etc|etc\/config|usr|usr\/share|usr\/share\/wgopilot|usr\/share\/wgopilot\/helpers)\/?$/) next
                if (p !~ /^(etc\/(config\/(network|firewall|dhcp)|wgopilot(\.conf|_session|_domains\.conf|_iface_bypass\.conf|_devices\.conf|_devices_blocked\.conf|_devices_strict\.conf|_devices_vpn\.conf|_dns_resolvers\.conf|_notify\.conf|_notes(\/.*)?|_links\.conf|\/.*)?|sysctl\.d\/99-wgopilot-tuning\.conf|crontabs\/root)|usr\/share\/wgopilot\/(helpers\/)?aliases\.txt)$/) {
                    print "bad"
                    exit
                }
            }
        ')
        if [ -z "$trav_entry" ]; then
            trav_entry=$(tar -tzf "$work_arc" 2>/dev/null | awk '
                BEGIN { c = 0 }
                {
                    c++
                    p = $0
                    if (p ~ /(^|\/)\.\.(\/|$)/) { print "trav"; exit }
                    sub(/^\.\//, "", p)
                    sub(/^\//, "", p)
                    if (p == "" || p == ".") next
                    if (p ~ /^(etc|etc\/config|usr|usr\/share|usr\/share\/wgopilot|usr\/share\/wgopilot\/helpers)\/?$/) next
                    if (p !~ /^(etc\/(config\/(network|firewall|dhcp)|wgopilot(\.conf|_session|_domains\.conf|_iface_bypass\.conf|_devices\.conf|_devices_blocked\.conf|_devices_strict\.conf|_devices_vpn\.conf|_dns_resolvers\.conf|_notify\.conf|_notes(\/.*)?|_links\.conf|\/.*)?|sysctl\.d\/99-wgopilot-tuning\.conf|crontabs\/root)|usr\/share\/wgopilot\/(helpers\/)?aliases\.txt)$/) {
                        print "bad"
                        exit
                    }
                }
                END { if (c == 0) print "empty" }
            ')
        fi
        if [ -n "$trav_entry" ]; then
            umask "$old_du"
            [ -n "$tmp_dec" ] && shred_file "$tmp_dec"
            echo '{"status":"error","message":"Archive rejected: contains unauthorized paths or symlinks"}'
            return 1
        fi
        # E-04: Staged pre-restore validation & automatic rollback point before touching live /etc
        command -v ensure_flash_headroom >/dev/null 2>&1 && ensure_flash_headroom 64 >/dev/null 2>&1 || true
        local stage_dir="/tmp/wgopilot_restore_stage.$$"
        mkdir -p "$stage_dir" 2>/dev/null
        chmod 700 "$stage_dir" 2>/dev/null
        if ! tar -xzf "$work_arc" -C "$stage_dir" 2>/dev/null; then
            umask "$old_du"
            [ -n "$tmp_dec" ] && shred_file "$tmp_dec"
            rm -rf "$stage_dir" 2>/dev/null
            echo '{"status":"error","message":"Restore aborted: failed to stage archive in RAM"}'
            return 1
        fi
        umask "$old_du"
        [ -n "$tmp_dec" ] && shred_file "$tmp_dec"
        if [ ! -f "${stage_dir}/etc/wgopilot.conf" ] || ! is_conf_file_healthy "${stage_dir}/etc/wgopilot.conf"; then
            rm -rf "$stage_dir" 2>/dev/null
            echo '{"status":"error","message":"Restore aborted: archived /etc/wgopilot.conf is missing, incomplete or corrupted"}'
            return 1
        fi
        local cur_board=""
        if [ -f /tmp/sysinfo/board_name ]; then
            cur_board=$(cat /tmp/sysinfo/board_name 2>/dev/null | tr -d '\r\n')
        elif command -v ubus >/dev/null 2>&1; then
            cur_board=$(ubus call system board 2>/dev/null | grep -o '"board_name":"[^"]*"' | cut -d'"' -f4 | tr -d '\r\n')
        fi
        local arc_board=""
        if [ -f "${stage_dir}/etc/wgopilot/.backup_board_name" ]; then
            arc_board=$(cat "${stage_dir}/etc/wgopilot/.backup_board_name" 2>/dev/null | tr -d '\r\n')
        fi
        local diff_board=0
        if [ -n "$arc_board" ] && [ -n "$cur_board" ] && [ "$arc_board" != "$cur_board" ]; then
            diff_board=1
        fi

        local _arc_net_tmp=""
        if [ "$diff_board" -eq 0 ]; then
            if [ -f "${stage_dir}/etc/config/network" ] && ! grep -q '^config interface' "${stage_dir}/etc/config/network" 2>/dev/null; then
                rm -rf "$stage_dir" 2>/dev/null
                echo '{"status":"error","message":"Restore aborted: archived /etc/config/network is invalid"}'
                return 1
            fi
            mkdir -p "$DEFAULT_BACKUP_DIR" 2>/dev/null
            [ -f /etc/config/network ] && cp -f /etc/config/network "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
            chmod 600 "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
        else
            # Different hardware model: preserve live target network, firewall, dhcp configs (stash archived network for VPN stanza extraction)
            if [ -f "${stage_dir}/etc/config/network" ]; then
                _arc_net_tmp="/tmp/wgopilot_arc_net.$$.tmp"
                ( umask 077; cp -f "${stage_dir}/etc/config/network" "$_arc_net_tmp" 2>/dev/null || true )
            fi
            rm -f "${stage_dir}/etc/config/network" "${stage_dir}/etc/config/dhcp" "${stage_dir}/etc/config/firewall" 2>/dev/null
        fi

        command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file /etc/wgopilot.conf >/dev/null 2>&1 || true

        local _was_ovpn_active=0
        if [ -f /tmp/wgopilot_ovpn.pid ] || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "" 2>/dev/null)" = "ovpn" ]; then
            _was_ovpn_active=1
        fi

        # Create pre-restore rollback tarball before extracting into /
        local _rb_targets=""
        for _rbp in /etc/wgopilot.conf /etc/wgopilot_* /etc/config/network /etc/config/firewall; do
            [ -e "$_rbp" ] || continue
            case "$_rbp" in
                *.tmp.*|/etc/wgopilot_saved_configs*) continue ;;
            esac
            _rb_targets="$_rb_targets $_rbp"
        done
        if [ -d /etc/wgopilot ]; then
            for _wgp in /etc/wgopilot/* /etc/wgopilot/.[!.]*; do
                [ -e "$_wgp" ] || continue
                case "$_wgp" in
                    /etc/wgopilot/backups*|*/.tx_journal*|*/*.tmp.*|*.tmp.*) continue ;;
                esac
                _rb_targets="$_rb_targets $_wgp"
            done
        fi
        if [ -n "$_rb_targets" ]; then
            mkdir -p "${DEFAULT_BACKUP_DIR}" 2>/dev/null
            ( umask 077; tar -czf "${DEFAULT_BACKUP_DIR}/pre_restore_rollback.tar.gz" $_rb_targets 2>/dev/null || true )
            chmod 600 "${DEFAULT_BACKUP_DIR}/pre_restore_rollback.tar.gz" 2>/dev/null || true
        fi

        # Stage only the WGOPilot automation block from archived etc/crontabs/root so user cron jobs are preserved
        local _cron_block_tmp=""
        if [ -f "${stage_dir}/etc/crontabs/root" ]; then
            _cron_block_tmp="/tmp/wgopilot_restore_cron.$$.tmp"
            awk '
                /^# BEGIN (WGOPILOT|WGPILOT) AUTOMATION/ { in_blk=1; sub(/^# BEGIN WGPILOT AUTOMATION/, "# BEGIN WGOPILOT AUTOMATION"); print; next }
                /^# END (WGOPILOT|WGPILOT) AUTOMATION/ { if (in_blk) { sub(/^# END WGPILOT AUTOMATION/, "# END WGOPILOT AUTOMATION"); print; in_blk=0 }; next }
                in_blk { print }
            ' "${stage_dir}/etc/crontabs/root" > "$_cron_block_tmp" 2>/dev/null || rm -f "$_cron_block_tmp" 2>/dev/null
            rm -f "${stage_dir}/etc/crontabs/root" 2>/dev/null
        fi

        # Verify sufficient flash headroom before extracting staged files into /
        local _stage_kb
        _stage_kb=$(du -sk "$stage_dir" 2>/dev/null | awk '{print $1}')
        local _req_kb=$(( ${_stage_kb:-32} + 32 ))
        if command -v ensure_flash_headroom >/dev/null 2>&1 && ! ensure_flash_headroom "$_req_kb" >/dev/null 2>&1; then
            rm -rf "$stage_dir" 2>/dev/null
            [ -n "$_arc_net_tmp" ] && rm -f "$_arc_net_tmp" 2>/dev/null
            [ -n "$_cron_block_tmp" ] && rm -f "$_cron_block_tmp" 2>/dev/null
            echo '{"status":"error","message":"Restore failed (possible low flash storage); previous configuration restored."}'
            return 1
        fi

        local _restore_root="${WGOPILOT_RESTORE_ROOT:-}"
        _restore_root="${_restore_root%/}"
        _enforce_restore_perms() {
            chmod 755 "${_restore_root:-/}" "${_restore_root}/etc" "${_restore_root}/etc/config" 2>/dev/null || true
            [ -d "${_restore_root}/etc/sysctl.d" ] && chmod 755 "${_restore_root}/etc/sysctl.d" 2>/dev/null || true
            [ -d "${_restore_root}/etc/crontabs" ] && chmod 755 "${_restore_root}/etc/crontabs" 2>/dev/null || true
            [ -d "${_restore_root}/usr/share/wgopilot" ] && chmod 755 "${_restore_root}/usr" "${_restore_root}/usr/share" "${_restore_root}/usr/share/wgopilot" 2>/dev/null || true
            [ -d "${_restore_root}/usr/share/wgopilot/helpers" ] && chmod 755 "${_restore_root}/usr/share/wgopilot/helpers" 2>/dev/null || true
            [ -f "${_restore_root}/etc/config/firewall" ] && chmod 644 "${_restore_root}/etc/config/firewall" 2>/dev/null || true
            [ -f "${_restore_root}/etc/config/dhcp" ] && chmod 644 "${_restore_root}/etc/config/dhcp" 2>/dev/null || true
            [ -f "${_restore_root}/etc/sysctl.d/99-wgopilot-tuning.conf" ] && chmod 644 "${_restore_root}/etc/sysctl.d/99-wgopilot-tuning.conf" 2>/dev/null || true
            [ -f "${_restore_root}/usr/share/wgopilot/aliases.txt" ] && chmod 644 "${_restore_root}/usr/share/wgopilot/aliases.txt" 2>/dev/null || true
            [ -f "${_restore_root}/usr/share/wgopilot/helpers/aliases.txt" ] && chmod 644 "${_restore_root}/usr/share/wgopilot/helpers/aliases.txt" 2>/dev/null || true
            find "${_restore_root}"/etc/wgopilot* -type d -exec chmod 700 {} + 2>/dev/null || true
            find "${_restore_root}"/etc/wgopilot* -type f -exec chmod 600 {} + 2>/dev/null || true
            chmod 700 "${_restore_root}/etc/wgopilot/hooks/"* 2>/dev/null || true
            [ -f "${_restore_root}/etc/config/network" ] && chmod 600 "${_restore_root}/etc/config/network" 2>/dev/null || true
            [ -f "${_restore_root}/etc/wgopilot.conf" ] && chmod 600 "${_restore_root}/etc/wgopilot.conf" 2>/dev/null || true
        }

        # Copy staged files/wgopilot-dirs to / without overwriting /, /etc, or /etc/config metadata
        local _copy_err=0 _old_cp_u _rel_d _rel_f _dst_f _dst_dir _dst_tmp
        _old_cp_u=$(umask)
        umask 022
        while IFS= read -r _rel_d; do
            [ -z "$_rel_d" ] && continue
            case "$_rel_d" in
                etc/wgopilot|etc/wgopilot/*|etc/wgopilot_notes|etc/wgopilot_notes/*)
                    if ! mkdir -p "${_restore_root}/${_rel_d}" 2>/dev/null; then
                        _copy_err=1
                        break
                    fi
                    chmod 700 "${_restore_root}/${_rel_d}" 2>/dev/null || true
                    ;;
            esac
        done <<EOF
$(cd "$stage_dir" && find . -type d 2>/dev/null | sed 's|^\./||; /^\.$/d')
EOF
        if [ "$_copy_err" -eq 0 ]; then
            while IFS= read -r _rel_f; do
                [ -z "$_rel_f" ] && continue
                _dst_f="${_restore_root}/${_rel_f}"
                _dst_dir=$(dirname "$_dst_f")
                if [ ! -d "$_dst_dir" ] && ! mkdir -p "$_dst_dir" 2>/dev/null; then
                    _copy_err=1
                    break
                fi
                _dst_tmp="${_dst_f}.tmp.$$"
                if cp -f "${stage_dir}/${_rel_f}" "$_dst_tmp" 2>/dev/null && mv -f "$_dst_tmp" "$_dst_f" 2>/dev/null; then
                    :
                else
                    rm -f "$_dst_tmp" 2>/dev/null
                    _copy_err=1
                    break
                fi
            done <<EOF
$(cd "$stage_dir" && find . -type f 2>/dev/null | sed 's|^\./||')
EOF
        fi
        if [ "$_copy_err" -eq 0 ]; then
            # Remove optional split-tunnel / policy files in /etc that were absent from the restored snapshot
            local _stale_cf
            for _stale_cf in \
                etc/wgopilot_domains.conf \
                etc/wgopilot_iface_bypass.conf \
                etc/wgopilot_devices.conf \
                etc/wgopilot_devices_blocked.conf \
                etc/wgopilot_devices_strict.conf \
                etc/wgopilot_devices_vpn.conf; do
                if [ ! -e "${stage_dir}/${_stale_cf}" ]; then
                    rm -f "${_restore_root}/${_stale_cf}" 2>/dev/null || true
                fi
            done
        fi
        umask "$_old_cp_u"
        rm -rf "$stage_dir" 2>/dev/null
        if [ "$_copy_err" -ne 0 ]; then
            [ -n "$_arc_net_tmp" ] && rm -f "$_arc_net_tmp" 2>/dev/null
            [ -n "$_cron_block_tmp" ] && rm -f "$_cron_block_tmp" 2>/dev/null
            if [ -s "${DEFAULT_BACKUP_DIR}/pre_restore_rollback.tar.gz" ]; then
                ( umask 022; tar -xzf "${DEFAULT_BACKUP_DIR}/pre_restore_rollback.tar.gz" -C "${_restore_root:-/}" 2>/dev/null || true )
            fi
            _enforce_restore_perms
            echo '{"status":"error","message":"Restore failed (possible low flash storage); previous configuration restored."}'
            return 1
        fi
        if [ -n "$_cron_block_tmp" ]; then
            if [ -s "$_cron_block_tmp" ]; then
                mkdir -p /etc/crontabs 2>/dev/null
                local _cr_merge_tmp="/etc/crontabs/.root.tmp.$$"
                local _cr_u=$(umask)
                umask 077
                {
                    if [ -f /etc/crontabs/root ]; then
                        awk '
                            /^# BEGIN (WGOPILOT|WGPILOT) AUTOMATION/ { skip=1; next }
                            /^# END (WGOPILOT|WGPILOT) AUTOMATION/ { skip=0; next }
                            !skip { print }
                        ' /etc/crontabs/root 2>/dev/null
                    fi
                    cat "$_cron_block_tmp" 2>/dev/null
                } > "$_cr_merge_tmp" 2>/dev/null && chmod 600 "$_cr_merge_tmp" 2>/dev/null && mv -f "$_cr_merge_tmp" /etc/crontabs/root 2>/dev/null || rm -f "$_cr_merge_tmp" 2>/dev/null
                umask "$_cr_u"
            fi
            rm -f "$_cron_block_tmp" 2>/dev/null
        fi

        _enforce_restore_perms
        command -v migrate_config_schema >/dev/null 2>&1 && migrate_config_schema /etc/wgopilot.conf >/dev/null 2>&1 || true
        if [ -e "${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}" ]; then
            local _r_vconf="${PATH_DEVICES_VPN_CONF:-/etc/wgopilot_devices_vpn.conf}"
            local _r_sconf="${PATH_DEVICES_STRICT_CONF:-/etc/wgopilot_devices_strict.conf}"
            if [ -s "$_r_vconf" ]; then
                local _r_stmp="${_r_sconf}.tmp.$$"
                local _r_u=$(umask)
                umask 077
                local _r_first="/dev/null"
                [ -f "$_r_sconf" ] && _r_first="$_r_sconf"
                if awk -v s_path="$_r_sconf" '
                    function norm_key(line,    k) {
                        k = line; sub(/#.*/, "", k); gsub(/[ \t\r\n]+/, "", k); return k
                    }
                    {
                        gsub(/\r$/, "", $0)
                        if (FNR == NR && FILENAME == s_path) {
                            print $0; nk = norm_key($0); if (nk != "") seen[nk] = 1; next
                        }
                        nk = norm_key($0)
                        if (nk == "" || nk ~ /^#/) next
                        if (!(nk in seen)) { seen[nk] = 1; print $0 }
                    }
                ' "$_r_first" "$_r_vconf" > "$_r_stmp" 2>/dev/null; then
                    chmod 600 "$_r_stmp" 2>/dev/null
                    mv -f "$_r_stmp" "$_r_sconf" 2>/dev/null || rm -f "$_r_stmp" 2>/dev/null
                else
                    rm -f "$_r_stmp" 2>/dev/null
                fi
                umask "$_r_u"
            fi
            rm -f "$_r_vconf" 2>/dev/null || : > "$_r_vconf" 2>/dev/null
        fi
        for _scf in /etc/wgopilot.conf /etc/wgopilot_domains.conf /etc/wgopilot_iface_bypass.conf /etc/wgopilot_dns_resolvers.conf /etc/wgopilot_notify.conf /etc/wgopilot_devices.conf /etc/wgopilot_devices_blocked.conf /etc/wgopilot_devices_strict.conf /etc/wgopilot_devices_vpn.conf /etc/wgopilot_links.conf; do
            command -v sync_good_shadow_file >/dev/null 2>&1 && sync_good_shadow_file "$_scf" >/dev/null 2>&1 || true
        done
        if [ -f "/etc/wgopilot_session" ]; then
            cp "/etc/wgopilot_session" "/tmp/wgopilot_session" 2>/dev/null
        else
            rm -f "/tmp/wgopilot_session" 2>/dev/null
        fi

        # Cancel active pause/captive-portal countdown timers and purge volatile /tmp cache & standby state
        local _tmr_pid=""
        if [ -f /tmp/wgopilot_pause.pid ]; then
            read -r _tmr_pid < /tmp/wgopilot_pause.pid 2>/dev/null || true
            _tmr_pid=$(printf '%s' "$_tmr_pid" | tr -dc '0-9')
            if [ -n "$_tmr_pid" ]; then
                command -v _kill_pid_tree >/dev/null 2>&1 && _kill_pid_tree "$_tmr_pid" || kill "$_tmr_pid" 2>/dev/null || true
            fi
        fi
        if [ -f /tmp/wgopilot_captive.pid ]; then
            _tmr_pid=""
            read -r _tmr_pid < /tmp/wgopilot_captive.pid 2>/dev/null || true
            _tmr_pid=$(printf '%s' "$_tmr_pid" | tr -dc '0-9')
            if [ -n "$_tmr_pid" ]; then
                command -v _kill_pid_tree >/dev/null 2>&1 && _kill_pid_tree "$_tmr_pid" || kill "$_tmr_pid" 2>/dev/null || true
            fi
        fi
        rm -f /tmp/wgopilot_pause.pid /tmp/wgopilot_pause_until /tmp/wgopilot_pause.state \
              /tmp/wgopilot_captive.pid /tmp/wgopilot_captive.state 2>/dev/null || true
        rm -rf /tmp/wgopilot_cache/* /tmp/wgopilot_standby* \
               /tmp/wgopilot_settings.cache /tmp/wgopilot_status.cache /tmp/wgopilot_drift.json 2>/dev/null || true

        # Rebind Hardware Vault keys to this router
        if [ -f "${HELPERS_DIR}/vault.sh" ]; then
            . "${HELPERS_DIR}/vault.sh"
            command -v vault_rebind_all_secrets >/dev/null 2>&1 && vault_rebind_all_secrets >/dev/null 2>&1 || true
        fi

        load_config
        local _rest_iface _rest_ks _rest_v6 _rest_disc _rest_prov
        _rest_iface=$(get_config_value "INTERFACE" "wgopilot" 2>/dev/null)
        [ -z "$_rest_iface" ] && _rest_iface="wgopilot"
        _rest_ks=$(get_config_value "KILL_SWITCH" "1" 2>/dev/null)
        _rest_v6=$(get_config_value "IPV6_MODE" "block" 2>/dev/null)
        _rest_disc=$(get_config_value "DISCREET_MODE" "0" 2>/dev/null)
        _rest_prov=$(get_config_value "PROVIDER" "nordvpn" 2>/dev/null)
        local _restored_proto
        _restored_proto=$(get_config_value "ACTIVE_TUNNEL_PROTO" "" 2>/dev/null)
        local _restored_down
        _restored_down=$(get_config_value "VPN_INTENTIONALLY_DOWN" "0" 2>/dev/null)

        if [ "$diff_board" -eq 1 ]; then
            # Rebuild network.${iface} cleanly from /etc/wgopilot.conf, Vault, and stashed VPN stanza metadata
            local _db_proto="wireguard" _db_addr="" _db_mtu="" _db_dns="" _db_pk="" _db_pub="" _db_psk="" _db_eph="" _db_epp="" _db_aips="" _db_ka="" _db_dis=""
            if [ -n "$_arc_net_tmp" ] && [ -s "$_arc_net_tmp" ]; then
                local _arc_kv
                _arc_kv=$(awk -v ifc="$_rest_iface" '
                    function unq(v) { gsub(/^[\x27\x22]+|[\x27\x22]+$/, "", v); return v }
                    /^config / {
                        t=$2; gsub(/[\x27\x22[:space:]]/, "", t)
                        s=$3; gsub(/[\x27\x22[:space:]]/, "", s)
                        mode=""
                        if (t == "interface" && s == ifc) mode="if"
                        else if (t == ("wireguard_" ifc) || t == ("amneziawg_" ifc)) mode="peer"
                        next
                    }
                    mode != "" && /^[[:space:]]*(option|list)[[:space:]]+/ {
                        k=$2
                        v=$0; sub(/^[[:space:]]*(option|list)[[:space:]]+[^[:space:]]+[[:space:]]+/, "", v); sub(/[[:space:]]*$/, "", v)
                        v=unq(v)
                        if (mode == "if") {
                            if (k == "proto") proto=v
                            else if (k == "addresses") addr=(addr == "" ? v : addr " " v)
                            else if (k == "mtu") mtu=v
                            else if (k == "dns") dns=(dns == "" ? v : dns " " v)
                            else if (k == "private_key") pk=v
                            else if (k == "public_key" && pub == "") pub=v
                            else if (k == "endpoint_host" && eph == "") eph=v
                            else if (k == "endpoint_port" && epp == "") epp=v
                            else if (k == "disabled") dis=v
                        } else if (mode == "peer") {
                            if (k == "public_key") pub=v
                            else if (k == "preshared_key") psk=v
                            else if (k == "endpoint_host") eph=v
                            else if (k == "endpoint_port") epp=v
                            else if (k == "allowed_ips") aips=(aips == "" ? v : aips " " v)
                            else if (k == "persistent_keepalive") ka=v
                        }
                    }
                    END {
                        printf "%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n%s\n", proto, addr, mtu, dns, pk, pub, psk, eph, epp, aips, ka, dis
                    }
                ' "$_arc_net_tmp" 2>/dev/null)
                _db_proto=$(printf '%s\n' "$_arc_kv" | sed -n '1p')
                _db_addr=$(printf '%s\n' "$_arc_kv" | sed -n '2p')
                _db_mtu=$(printf '%s\n' "$_arc_kv" | sed -n '3p')
                _db_dns=$(printf '%s\n' "$_arc_kv" | sed -n '4p')
                _db_pk=$(printf '%s\n' "$_arc_kv" | sed -n '5p')
                _db_pub=$(printf '%s\n' "$_arc_kv" | sed -n '6p')
                _db_psk=$(printf '%s\n' "$_arc_kv" | sed -n '7p')
                _db_eph=$(printf '%s\n' "$_arc_kv" | sed -n '8p')
                _db_epp=$(printf '%s\n' "$_arc_kv" | sed -n '9p')
                _db_aips=$(printf '%s\n' "$_arc_kv" | sed -n '10p')
                _db_ka=$(printf '%s\n' "$_arc_kv" | sed -n '11p')
                _db_dis=$(printf '%s\n' "$_arc_kv" | sed -n '12p')
            fi
            [ -n "$_arc_net_tmp" ] && rm -f "$_arc_net_tmp" 2>/dev/null
            if [ "$_db_proto" = "amneziawg" ] && { command -v is_amneziawg_installed >/dev/null 2>&1 && is_amneziawg_installed || [ -f /lib/netifd/proto/amneziawg.sh ]; }; then
                _db_proto="amneziawg"
            else
                _db_proto="wireguard"
            fi
            local _cfg_mtu _cfg_dns _cfg_ka
            _cfg_mtu=$(get_config_value "MTU" "" 2>/dev/null)
            _cfg_dns=$(normalize_dns_list "$(get_config_value "DNS" "" 2>/dev/null)" 2>/dev/null)
            _cfg_ka=$(get_config_value "KEEPALIVE" "" 2>/dev/null)
            [ -n "$_cfg_mtu" ] && _db_mtu="$_cfg_mtu"
            [ -z "$_db_mtu" ] && _db_mtu="1350"
            [ -n "$_cfg_dns" ] && _db_dns="$_cfg_dns"
            [ -n "$_cfg_ka" ] && _db_ka="$_cfg_ka"
            [ -z "$_db_ka" ] && _db_ka="25"
            [ -z "$_db_addr" ] && _db_addr="10.5.0.2/16"
            [ -z "$_db_aips" ] && _db_aips="0.0.0.0/1 128.0.0.0/1"
            if command -v vault_get_secret >/dev/null 2>&1; then
                local _v_pk
                _v_pk=$(vault_get_secret "${_rest_prov:-nordvpn}" 2>/dev/null | tr -d '\r\n ')
                [ -n "$_v_pk" ] && _db_pk="$_v_pk"
                unset -v _v_pk
            fi
            case "$_db_pk" in VAULT_MANAGED:*) _db_pk="" ;; esac
            [ -z "$_db_pub" ] && _db_pub=$(get_active_session_var "ACTIVE_PUBKEY" 2>/dev/null)
            [ -z "$_db_pub" ] && _db_pub=$(get_active_session_var "LAST_PUBKEY" 2>/dev/null)
            [ -z "$_db_eph" ] && _db_eph=$(get_active_session_var "ACTIVE_IP" 2>/dev/null)
            [ -z "$_db_eph" ] && _db_eph=$(get_active_session_var "LAST_IP" 2>/dev/null)
            if command -v uci >/dev/null 2>&1; then
                uci -q delete "network.${_rest_iface}" 2>/dev/null || true
                while uci -q delete "network.@wireguard_${_rest_iface}[0]" 2>/dev/null; do :; done
                while uci -q delete "network.@amneziawg_${_rest_iface}[0]" 2>/dev/null; do :; done
                uci set "network.${_rest_iface}=interface" 2>/dev/null
                uci set "network.${_rest_iface}.proto=${_db_proto}" 2>/dev/null
                [ -n "$_db_pk" ] && uci_set_secret_opt "network.${_rest_iface}.private_key" "$_db_pk"
                uci set "network.${_rest_iface}.addresses=${_db_addr}" 2>/dev/null
                uci set "network.${_rest_iface}.mtu=${_db_mtu}" 2>/dev/null
                uci set "network.${_rest_iface}.metric=5" 2>/dev/null
                uci set "network.${_rest_iface}.ipv6=0" 2>/dev/null
                [ -n "$_db_dns" ] && uci set "network.${_rest_iface}.dns=${_db_dns}" 2>/dev/null
                [ -n "$_db_eph" ] && uci set "network.${_rest_iface}.endpoint_host=${_db_eph}" 2>/dev/null
                [ -n "$_db_epp" ] && uci set "network.${_rest_iface}.endpoint_port=${_db_epp}" 2>/dev/null
                [ -n "$_db_pub" ] && uci set "network.${_rest_iface}.public_key=${_db_pub}" 2>/dev/null
                if [ "$_restored_down" = "1" ] || [ "$_db_dis" = "1" ] || [ -z "$_db_pub" ] || [ -z "$_db_eph" ]; then
                    uci set "network.${_rest_iface}.disabled=1" 2>/dev/null
                fi
                local _db_pid
                _db_pid=$(uci add network "${_db_proto}_${_rest_iface}" 2>/dev/null)
                if [ -n "$_db_pid" ]; then
                    [ -n "$_db_pub" ] && uci set "network.${_db_pid}.public_key=${_db_pub}" 2>/dev/null
                    [ -n "$_db_psk" ] && uci_set_secret_opt "network.${_db_pid}.preshared_key" "$_db_psk"
                    [ -n "$_db_eph" ] && uci set "network.${_db_pid}.endpoint_host=${_db_eph}" 2>/dev/null
                    uci set "network.${_db_pid}.endpoint_port=${_db_epp:-51820}" 2>/dev/null
                    uci set "network.${_db_pid}.allowed_ips=${_db_aips}" 2>/dev/null
                    uci set "network.${_db_pid}.route_allowed_ips=1" 2>/dev/null
                    uci set "network.${_db_pid}.persistent_keepalive=${_db_ka}" 2>/dev/null
                fi
                uci_commit_if_changed network
            fi
            unset -v _db_pk _db_psk

            ensure_vpn_firewall_zone "$_rest_iface" >/dev/null 2>&1 || true
            set_killswitch_state "${_rest_ks:-1}" 1 >/dev/null 2>&1 || true
            set_ipv6_mode "${_rest_v6:-block}" >/dev/null 2>&1 || true
            command -v sync_wgopilot_resolv_file >/dev/null 2>&1 && sync_wgopilot_resolv_file "$_rest_iface" >/dev/null 2>&1 || true
            if command -v enforce_no_isp_peerdns >/dev/null 2>&1; then
                if [ "${_rest_ks:-1}" != "0" ] || is_tunnel_active; then
                    enforce_no_isp_peerdns 1 "$_rest_iface" >/dev/null 2>&1 || true
                else
                    enforce_no_isp_peerdns 0 "$_rest_iface" >/dev/null 2>&1 || true
                fi
            fi
            command -v apply_ttl_spoof_rule >/dev/null 2>&1 && apply_ttl_spoof_rule >/dev/null 2>&1 || true
            if [ -x "${HELPERS_DIR}/uci_defaults_restore.sh" ]; then
                sh "${HELPERS_DIR}/uci_defaults_restore.sh" --quiet --force >/dev/null 2>&1 || true
            fi
            if command -v apply_discreet_mode >/dev/null 2>&1; then
                apply_discreet_mode "${_rest_disc:-0}" >/dev/null 2>&1 || true
            elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
                sh "${HELPERS_DIR}/censorship_shield.sh" --apply-discreet "${_rest_disc:-0}" >/dev/null 2>&1 || true
            fi
            uci_commit_if_changed network
            uci_commit_if_changed firewall
            uci_commit_if_changed dhcp
            /etc/init.d/network reload >/dev/null 2>&1
            /etc/init.d/firewall reload >/dev/null 2>&1
            /etc/init.d/dnsmasq reload >/dev/null 2>&1 || /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
            /etc/init.d/cron restart >/dev/null 2>&1 || true
            sysctl -p /etc/sysctl.d/99-wgopilot-tuning.conf >/dev/null 2>&1 || sysctl -p >/dev/null 2>&1 || true
            if [ -f "${HELPERS_DIR}/domain_bypass.sh" ]; then
                sh "${HELPERS_DIR}/domain_bypass.sh" --apply flush >/dev/null 2>&1 || true
            fi
            [ -f "${HELPERS_DIR}/split_tunnel.sh" ] && sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1
            [ -f "${HELPERS_DIR}/fw_reload_hook.sh" ] && sh "${HELPERS_DIR}/fw_reload_hook.sh" >/dev/null 2>&1
            if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                if [ "$_restored_proto" = "ovpn" ] || { [ "$_was_ovpn_active" -eq 1 ] && [ "$_restored_proto" != "wg" ]; }; then
                    [ "$_restored_down" != "1" ] && sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
                elif [ "$_was_ovpn_active" -eq 1 ] && [ "$_restored_proto" = "wg" ]; then
                    sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
                fi
            fi
            printf '{"status":"ok","message":"Restored onto different hardware model (%s) — preserved native LAN/WAN interfaces and rebound Hardware Vault keys to this router."}\n' "$(jesc "${cur_board:-current}")"
            return 0
        fi

        command -v sync_wgopilot_resolv_file >/dev/null 2>&1 && sync_wgopilot_resolv_file "$_rest_iface" >/dev/null 2>&1 || true
        if command -v enforce_no_isp_peerdns >/dev/null 2>&1; then
            if [ "${_rest_ks:-1}" != "0" ] || is_tunnel_active; then
                enforce_no_isp_peerdns 1 "$_rest_iface" >/dev/null 2>&1 || true
            else
                enforce_no_isp_peerdns 0 "$_rest_iface" >/dev/null 2>&1 || true
            fi
        fi
        command -v apply_ttl_spoof_rule >/dev/null 2>&1 && apply_ttl_spoof_rule >/dev/null 2>&1 || true
        if command -v apply_discreet_mode >/dev/null 2>&1; then
            apply_discreet_mode "${_rest_disc:-0}" >/dev/null 2>&1 || true
        elif [ -f "${HELPERS_DIR}/censorship_shield.sh" ]; then
            sh "${HELPERS_DIR}/censorship_shield.sh" --apply-discreet "${_rest_disc:-0}" >/dev/null 2>&1 || true
        fi
        uci_commit_if_changed network
        uci_commit_if_changed firewall
        uci_commit_if_changed dhcp
        /etc/init.d/network reload >/dev/null 2>&1
        /etc/init.d/firewall reload >/dev/null 2>&1
        /etc/init.d/dnsmasq reload >/dev/null 2>&1 || /etc/init.d/dnsmasq restart >/dev/null 2>&1 || true
        /etc/init.d/cron restart >/dev/null 2>&1 || true
        sysctl -p /etc/sysctl.d/99-wgopilot-tuning.conf >/dev/null 2>&1 || sysctl -p >/dev/null 2>&1 || true
        [ -f "${HELPERS_DIR}/domain_bypass.sh" ] && sh "${HELPERS_DIR}/domain_bypass.sh" --apply flush >/dev/null 2>&1 || true
        [ -f "${HELPERS_DIR}/split_tunnel.sh" ] && sh "${HELPERS_DIR}/split_tunnel.sh" --sync >/dev/null 2>&1
        [ -f "${HELPERS_DIR}/fw_reload_hook.sh" ] && sh "${HELPERS_DIR}/fw_reload_hook.sh" >/dev/null 2>&1
        if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
            if [ "$_restored_proto" = "ovpn" ] || { [ "$_was_ovpn_active" -eq 1 ] && [ "$_restored_proto" != "wg" ]; }; then
                [ "$_restored_down" != "1" ] && sh "${HELPERS_DIR}/openvpn_engine.sh" --restart >/dev/null 2>&1 || true
            elif [ "$_was_ovpn_active" -eq 1 ] && [ "$_restored_proto" = "wg" ]; then
                sh "${HELPERS_DIR}/openvpn_engine.sh" --down >/dev/null 2>&1 || true
            fi
        fi
        echo '{"status":"ok","message":"Restored from snapshot archive (with pre-restore rollback point saved and Hardware Vault rebound)"}'
    elif echo "$fname" | grep -q '\.bak$'; then
        if ! grep -q '^config interface' "$arc_file" 2>/dev/null; then
            echo '{"status":"error","message":"Restore aborted: backup file is not a valid UCI network config"}'
            return 1
        fi
        mkdir -p "$DEFAULT_BACKUP_DIR" 2>/dev/null
        [ -f /etc/config/network ] && cp -f /etc/config/network "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
        chmod 600 "${DEFAULT_BACKUP_DIR}/pre_restore_network.bak" 2>/dev/null
        if ! cp "$arc_file" /etc/config/network; then
            echo '{"status":"error","message":"Restore aborted: failed to write /etc/config/network"}'
            return 1
        fi
        chmod 600 /etc/config/network 2>/dev/null
        uci commit network 2>/dev/null
        /etc/init.d/network reload >/dev/null 2>&1
        echo '{"status":"ok","message":"Restored network config"}'
    else
        echo '{"status":"error","message":"Unsupported archive format"}'
    fi
}

BM_ACTION=""
BM_FILE=""
BM_PASS=""
while [ $# -gt 0 ]; do
    case "$1" in
        --list-json)
            BM_ACTION="list_json"
            shift
            ;;
        --create-json)
            BM_ACTION="create_json"
            shift
            ;;
        --restore-file)
            BM_ACTION="restore_file"
            if [ $# -ge 2 ]; then
                BM_FILE="$2"
                shift 2
            else
                shift
            fi
            ;;
        --passphrase)
            if [ $# -ge 2 ]; then
                BM_PASS="$2"
                shift 2
            else
                shift
            fi
            ;;
        --passphrase=*)
            BM_PASS="${1#--passphrase=}"
            shift
            ;;
        --auto-backup)
            BM_ACTION="auto_backup"
            shift
            ;;
        --create)
            BM_ACTION="create"
            shift
            ;;
        --restore)
            BM_ACTION="restore"
            shift
            ;;
        --delete)
            BM_ACTION="delete"
            shift
            ;;
        --json)
            BM_ACTION="list_json"
            shift
            ;;
        --text|--list)
            BM_ACTION="list_text"
            shift
            ;;
        --help|-h|help)
            echo "Usage: backup_manager.sh [options]"
            echo "  --text / --list  List saved backups"
            echo "  --json           List backups as JSON"
            echo "  --create         Create manual backup"
            echo "  --create-json    Create snapshot tar"
            echo "  --auto-backup    Auto-snapshot state"
            echo "  --restore        Interactive restore"
            echo "  --restore-file F Restore archive file"
            echo "  --delete         Interactive delete"
            exit 0
            ;;
        --*|-*)
            echo "❌ Unknown option: $1 (see --help)" >&2
            exit 2
            ;;
        *)
            echo "❌ Unknown argument: $1 (see --help)" >&2
            exit 2
            ;;
    esac
done
if [ "$BM_PASS" = "@env" ] && [ -n "$WGOPILOT_BACKUP_PASS" ]; then
    BM_PASS="$WGOPILOT_BACKUP_PASS"
fi
unset -v WGOPILOT_BACKUP_PASS

case "$BM_ACTION" in
    list_json)
        list_backups_json
        exit 0
        ;;
    list_text)
        hr
        echo "      💾  SAVED CONFIG SNAPSHOTS 💾       "
        hr
        _bm_cnt=0
        if [ -d "$DEFAULT_BACKUP_DIR" ]; then
            for _bf in "$DEFAULT_BACKUP_DIR"/*; do
                [ -f "$_bf" ] || continue
                _bm_cnt=$((_bm_cnt + 1))
                printf '  • %s\n' "$(basename "$_bf" | cut -c1-37)"
            done
        fi
        [ "$_bm_cnt" -eq 0 ] && echo "  No saved backups in ${DEFAULT_BACKUP_DIR}." | cut -c1-42
        hr
        exit 0
        ;;
    create_json)
        create_snapshot_tar "$BM_PASS"
        exit $?
        ;;
    restore_file)
        restore_snapshot_tar "$BM_FILE" "$BM_PASS"
        exit $?
        ;;
    auto_backup)
        create_automatic_backup
        exit $?
        ;;
    create)
        is_interactive_tty || { echo "Interactive TTY required (or pass --create-json)." >&2; exit 2; }
        create_manual_backup
        exit $?
        ;;
    restore)
        is_interactive_tty || { echo "Interactive TTY required (or pass --restore-file)." >&2; exit 2; }
        restore_backup_wizard
        exit $?
        ;;
    delete)
        is_interactive_tty || { echo "Interactive TTY required (or pass --json/--text)." >&2; exit 2; }
        delete_backup_wizard
        exit $?
        ;;
    *)
        backup_menu
        exit $?
        ;;
esac
