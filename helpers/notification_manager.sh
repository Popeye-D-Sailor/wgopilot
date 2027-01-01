#!/bin/sh
# ==============================================================================
# Helper: Push & Webhook Notification Engine & Preferences
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

NOTIFY_LAST_RES="/tmp/wgopilot_notify_last.$$.res"
_NOTIFY_TMP_RT_IP=""
_NOTIFY_TMP_RT_GW=""
_NOTIFY_TMP_RT_DEV=""

trap cleanup_notify EXIT INT TERM HUP

cleanup_notify() {
    [ -t 0 ] && command -v stty >/dev/null 2>&1 && stty echo 2>/dev/null || true
    shred_file /tmp/wgopilot_msmtp.$$.rc
    shred_file /tmp/wgopilot_smtp_msg.$$.tmp
    shred_file /tmp/wgopilot_notify_payload.$$.tmp
    rm -f /tmp/wgopilot_curl_err.$$.txt "$NOTIFY_LAST_RES" 2>/dev/null
    if [ -n "${_NOTIFY_TMP_RT_IP:-}" ]; then
        [ -n "${_NOTIFY_TMP_RT_GW:-}" ] && [ -n "${_NOTIFY_TMP_RT_DEV:-}" ] && ip route del "${_NOTIFY_TMP_RT_IP}/32" via "$_NOTIFY_TMP_RT_GW" dev "$_NOTIFY_TMP_RT_DEV" 2>/dev/null || true
        [ -n "${_NOTIFY_TMP_RT_DEV:-}" ] && ip route del "${_NOTIFY_TMP_RT_IP}/32" dev "$_NOTIFY_TMP_RT_DEV" 2>/dev/null || true
        _NOTIFY_TMP_RT_IP=""
        _NOTIFY_TMP_RT_GW=""
        _NOTIFY_TMP_RT_DEV=""
    fi
    unset -v NOTIFY_DISCORD_WEBHOOK NOTIFY_TELEGRAM_BOT_TOKEN PEER_NOTIFY_DISCORD_WEBHOOK PEER_NOTIFY_TELEGRAM_BOT_TOKEN \
        NOTIFY_GENERIC_URL PEER_NOTIFY_GENERIC_URL NOTIFY_DEADMAN_URL PEER_DEADMAN_URL NOTIFY_SMTP_PASS \
        smtp_pass m_pass tg_url v
    command -v release_file_lock >/dev/null 2>&1 && release_file_lock "notify_conf" 2>/dev/null || true
}

_notify_clear_secrets() {
    unset -v NOTIFY_DISCORD_WEBHOOK NOTIFY_TELEGRAM_BOT_TOKEN PEER_NOTIFY_DISCORD_WEBHOOK PEER_NOTIFY_TELEGRAM_BOT_TOKEN \
        NOTIFY_GENERIC_URL PEER_NOTIFY_GENERIC_URL NOTIFY_DEADMAN_URL PEER_DEADMAN_URL NOTIFY_SMTP_PASS
}

_notify_curl_esc() {
    printf '%s' "$1" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'
}

is_valid_email_addr() {
    local em="$1"
    [ -n "$em" ] && [ "${#em}" -le 128 ] || return 1
    case "$em" in
        -*|*[[:space:]]*) return 1 ;;
    esac
    printf '%s' "$em" | grep -qE '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$'
}

tg_html_esc() {
    printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'
}

is_valid_email_list() {
    local list="$1"
    [ -z "$list" ] && return 1
    [ "${#list}" -gt 512 ] && return 1
    local old_ifs="$IFS"
    IFS=','
    set -f
    set -- $list
    IFS="$old_ifs"
    set +f
    [ $# -lt 1 ] || [ $# -gt 15 ] && return 1
    local a=""
    for a in "$@"; do
        a=$(echo "$a" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        ! is_valid_email_addr "$a" && return 1
    done
    return 0
}

is_smtp_engine_installed() {
    if command -v msmtp >/dev/null 2>&1; then
        return 0
    fi
    if command -v curl >/dev/null 2>&1 && curl -V 2>/dev/null | grep -qiE '\bsmtps\b'; then
        return 0
    fi
    return 1
}

load_notify_config() {
    local fast_mask="${1:-}"
    load_config
    NOTIFY_ENABLED="${NOTIFY_ENABLED:-0}"
    NOTIFY_SERVICE="${NOTIFY_SERVICE:-ntfy}"
    NOTIFY_NTFY_TOPIC="${NOTIFY_NTFY_TOPIC:-}"
    NOTIFY_NTFY_SERVER="${NOTIFY_NTFY_SERVER:-https://ntfy.sh}"
    if [ "$fast_mask" = "--fast-mask" ]; then
        if vault_has_secret "notify_discord_webhook" || [ -n "$NOTIFY_DISCORD_WEBHOOK" ]; then
            NOTIFY_DISCORD_WEBHOOK="••••••••"
        else
            NOTIFY_DISCORD_WEBHOOK=""
        fi
        if vault_has_secret "notify_telegram_bot_token" || [ -n "$NOTIFY_TELEGRAM_BOT_TOKEN" ]; then
            NOTIFY_TELEGRAM_BOT_TOKEN="••••••••"
        else
            NOTIFY_TELEGRAM_BOT_TOKEN=""
        fi
    else
        NOTIFY_DISCORD_WEBHOOK=$(vault_get_secret "notify_discord_webhook" 2>/dev/null)
        [ -z "$NOTIFY_DISCORD_WEBHOOK" ] && NOTIFY_DISCORD_WEBHOOK=$(get_config_value "NOTIFY_DISCORD_WEBHOOK" "")
        NOTIFY_TELEGRAM_BOT_TOKEN=$(vault_get_secret "notify_telegram_bot_token" 2>/dev/null)
        [ -z "$NOTIFY_TELEGRAM_BOT_TOKEN" ] && NOTIFY_TELEGRAM_BOT_TOKEN=$(get_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" "")
    fi
    NOTIFY_TELEGRAM_CHAT_ID="${NOTIFY_TELEGRAM_CHAT_ID:-}"
    NOTIFY_GENERIC_URL="${NOTIFY_GENERIC_URL:-}"
    NOTIFY_SMTP_HOST="${NOTIFY_SMTP_HOST:-}"
    NOTIFY_SMTP_PORT="${NOTIFY_SMTP_PORT:-465}"
    NOTIFY_SMTP_SECURITY="${NOTIFY_SMTP_SECURITY:-smtps}"
    NOTIFY_SMTP_FROM=""
    vault_has_secret "smtp_from" && NOTIFY_SMTP_FROM=$(vault_get_secret "smtp_from" 2>/dev/null)
    NOTIFY_SMTP_TO=""
    vault_has_secret "smtp_to" && NOTIFY_SMTP_TO=$(vault_get_secret "smtp_to" 2>/dev/null)
    [ -z "$NOTIFY_SMTP_TO" ] && NOTIFY_SMTP_TO="$NOTIFY_SMTP_FROM"
    NOTIFY_SMTP_USER=""
    vault_has_secret "smtp_user" && NOTIFY_SMTP_USER=$(vault_get_secret "smtp_user" 2>/dev/null)
    [ -z "$NOTIFY_SMTP_USER" ] && NOTIFY_SMTP_USER="$NOTIFY_SMTP_FROM"
    NOTIFY_DEADMAN_ENABLED="${NOTIFY_DEADMAN_ENABLED:-0}"
    NOTIFY_DEADMAN_URL="${NOTIFY_DEADMAN_URL:-}"
    NOTIFY_THROTTLE_MINUTES="${NOTIFY_THROTTLE_MINUTES:-30}"
    NOTIFY_WAN_DOWN_THRESHOLD_MIN="${NOTIFY_WAN_DOWN_THRESHOLD_MIN:-10}"
    NOTIFY_KEY_AGE_DAYS="${NOTIFY_KEY_AGE_DAYS:-60}"
    NOTIFY_PEER_CONNECT=$(get_config_value "NOTIFY_PEER_CONNECT" "${NOTIFY_PEER_CONNECT:-0}")
    [ -n "${NOTIFY_CONF:-}" ] && [ -f "$NOTIFY_CONF" ] && {
        local _npc_val=$(awk -F= '/^[[:space:]]*NOTIFY_PEER_CONNECT[[:space:]]*=/ {gsub(/["\r ]/,"",$2); print $2}' "$NOTIFY_CONF" 2>/dev/null | tail -n1)
        [ -n "$_npc_val" ] && NOTIFY_PEER_CONNECT="$_npc_val"
    }
    [ "$NOTIFY_PEER_CONNECT" != "1" ] && NOTIFY_PEER_CONNECT="0"

    # Inbound Server User / Peer Broadcast Channel & Dead-Man's Switch
    PEER_NOTIFY_ENABLED="${PEER_NOTIFY_ENABLED:-0}"
    PEER_NOTIFY_SERVICE="${PEER_NOTIFY_SERVICE:-ntfy}"
    PEER_NOTIFY_NTFY_TOPIC="${PEER_NOTIFY_NTFY_TOPIC:-}"
    PEER_NOTIFY_NTFY_SERVER="${PEER_NOTIFY_NTFY_SERVER:-https://ntfy.sh}"
    if [ "$fast_mask" = "--fast-mask" ]; then
        if vault_has_secret "peer_notify_discord_webhook" || [ -n "$PEER_NOTIFY_DISCORD_WEBHOOK" ]; then
            PEER_NOTIFY_DISCORD_WEBHOOK="••••••••"
        else
            PEER_NOTIFY_DISCORD_WEBHOOK=""
        fi
        if vault_has_secret "peer_notify_telegram_bot_token" || [ -n "$PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ]; then
            PEER_NOTIFY_TELEGRAM_BOT_TOKEN="••••••••"
        else
            PEER_NOTIFY_TELEGRAM_BOT_TOKEN=""
        fi
    else
        PEER_NOTIFY_DISCORD_WEBHOOK=$(vault_get_secret "peer_notify_discord_webhook" 2>/dev/null)
        [ -z "$PEER_NOTIFY_DISCORD_WEBHOOK" ] && PEER_NOTIFY_DISCORD_WEBHOOK=$(get_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" "")
        PEER_NOTIFY_TELEGRAM_BOT_TOKEN=$(vault_get_secret "peer_notify_telegram_bot_token" 2>/dev/null)
        [ -z "$PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ] && PEER_NOTIFY_TELEGRAM_BOT_TOKEN=$(get_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" "")
    fi
    PEER_NOTIFY_TELEGRAM_CHAT_ID="${PEER_NOTIFY_TELEGRAM_CHAT_ID:-}"
    PEER_NOTIFY_GENERIC_URL="${PEER_NOTIFY_GENERIC_URL:-}"
    PEER_NOTIFY_SMTP_TO=""
    vault_has_secret "peer_smtp_to" && PEER_NOTIFY_SMTP_TO=$(vault_get_secret "peer_smtp_to" 2>/dev/null)
    PEER_DEADMAN_ENABLED="${PEER_DEADMAN_ENABLED:-0}"
    PEER_DEADMAN_URL="${PEER_DEADMAN_URL:-}"
}

install_smtp_engine() {
    local mode="$1"
    if is_smtp_engine_installed; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","installed":true,"message":"SMTP TLS engine (msmtp / curl) is already installed and ready."}\n'
        else
            echo "✓ SMTP TLS engine is already installed."
        fi
        return 0
    fi
    if ! check_flash_space_ok 1; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","installed":false,"message":"Insufficient free router flash storage (<1 MB free) to install msmtp (~96 KB)."}\n'
        else
            echo "❌ Insufficient free router flash storage (<1 MB free)."
        fi
        return 1
    fi
    [ "$mode" != "--json" ] && echo "📥 Installing lightweight SMTP TLS client (msmtp ~96 KB)..."
    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    ! is_tunnel_active && ensure_wan_dns_route "$wan_gw" "$wan_dev"
    pkg_update >/dev/null 2>&1
    if pkg_install msmtp ca-bundle >/dev/null 2>&1 || pkg_install msmtp >/dev/null 2>&1; then
        local pkg_list="${PATH_INSTALLED_PKGS:-/etc/wgopilot/installed_packages.list}"
        mkdir -p "$(dirname "$pkg_list")" 2>/dev/null
        grep -qx "msmtp" "$pkg_list" 2>/dev/null || echo "msmtp" >> "$pkg_list"
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","installed":true,"message":"Installed msmtp (~96 KB) successfully. Ready for encrypted SMTPS delivery."}\n'
        else
            echo "✓ Installed msmtp (~96 KB) successfully."
        fi
        return 0
    else
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","installed":false,"message":"Failed to install msmtp via package manager. Check router internet connection."}\n'
        else
            echo "❌ Failed to install msmtp. Verify internet connectivity."
        fi
        return 1
    fi
}

shred_smtp_credentials() {
    local mode="$1"
    local uninstall_pkg="$2"
    local v_dir="${DIR_VAULT:-/etc/wgopilot/vault}"
    local vk vf
    for vk in smtp_from smtp_to smtp_user smtp_pass peer_smtp_to; do
        for vf in "${v_dir}/${vk}.enc" "${v_dir}/.backup/${vk}.enc"; do
            [ -f "$vf" ] && shred_file "$vf"
        done
        command -v vault_delete_secret >/dev/null 2>&1 && vault_delete_secret "$vk" 2>/dev/null || true
    done
    set_config_value "NOTIFY_SMTP_HOST" ""
    set_config_value "NOTIFY_SMTP_PORT" ""
    set_config_value "NOTIFY_SMTP_SECURITY" ""
    if [ "$(get_config_value "NOTIFY_SERVICE" "")" = "smtp" ]; then
        set_config_value "NOTIFY_SERVICE" "ntfy"
        set_config_value "NOTIFY_ENABLED" "0"
    fi
    local pkg_msg=""
    if [ "$uninstall_pkg" = "1" ] && command -v msmtp >/dev/null 2>&1; then
        pkg_remove msmtp >/dev/null 2>&1
        local _pkg_list="${PATH_INSTALLED_PKGS:-/etc/wgopilot/installed_packages.list}"
        if [ -f "$_pkg_list" ] && acquire_file_lock "installed_pkgs" 5; then
            local _pl_tmp="${_pkg_list}.tmp.$$" _pl_grc=0
            grep -vx 'msmtp' "$_pkg_list" > "$_pl_tmp" 2>/dev/null || _pl_grc=$?
            if [ "$_pl_grc" -le 1 ]; then
                mv -f "$_pl_tmp" "$_pkg_list" 2>/dev/null || rm -f "$_pl_tmp" 2>/dev/null
            else
                rm -f "$_pl_tmp" 2>/dev/null
            fi
            release_file_lock "installed_pkgs"
        fi
        pkg_msg=" and uninstalled msmtp package"
    fi
    if [ "$mode" = "--json" ]; then
        printf '{"status":"ok","message":"Cleared saved SMTP email addresses & credentials from the Hardware Vault%s."}\n' "$pkg_msg"
    else
        echo "✓ Cleared saved SMTP email addresses & credentials from the Hardware Vault${pkg_msg}."
    fi
    return 0
}

# ------------------------------------------------------------------------------
# WAN-Bypassed SMTPS Dispatcher (Works when VPN is UP or DOWN with Kill Switch)
# Passes decrypted credentials via 0600 RAM-only config or stdin (never /proc).
# ------------------------------------------------------------------------------
dispatch_smtp_mail() {
    local to_addr="$1"
    local subj="$2"
    local body_content="$3"
    local body_file="$4"
    local attach_file="$5"
    local attach_name="$6"
    local from_display="$7"
    local timeout=15

    load_notify_config
    local from_addr="$NOTIFY_SMTP_FROM"
    local smtp_user="${NOTIFY_SMTP_USER:-$from_addr}"
    [ -z "$to_addr" ] && to_addr="$NOTIFY_SMTP_TO"
    local smtp_host="$NOTIFY_SMTP_HOST"
    local smtp_port="${NOTIFY_SMTP_PORT:-465}"
    local smtp_sec="${NOTIFY_SMTP_SECURITY:-smtps}"
    local smtp_pass=$(vault_get_secret "smtp_pass" 2>/dev/null)

    if [ -z "$from_addr" ] || [ -z "$to_addr" ] || [ -z "$smtp_host" ] || [ -z "$smtp_pass" ]; then
        unset -v smtp_pass
        return 1
    fi

    # Parse comma-separated recipients
    local old_ifs="$IFS"
    IFS=','
    set -f
    set -- $to_addr
    IFS="$old_ifs"
    set +f

    local rcpt_list=""
    local to_header=""
    local rcpt=""
    for rcpt in "$@"; do
        rcpt=$(echo "$rcpt" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
        [ -z "$rcpt" ] && continue
        if ! is_valid_email_addr "$rcpt"; then
            unset -v smtp_pass
            return 1
        fi
        if [ -z "$to_header" ]; then
            to_header="<$rcpt>"
            rcpt_list="$rcpt"
        else
            to_header="${to_header}, <$rcpt>"
            rcpt_list="${rcpt_list} ${rcpt}"
        fi
    done
    [ -z "$rcpt_list" ] && { unset -v smtp_pass; return 1; }

    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local added_tmp_rt=0
    local resolved_ip=""
    if ! is_tunnel_active; then
        ensure_wan_dns_route "$wan_gw" "$wan_dev"
        resolved_ip=$(resolve_domain_ip "$smtp_host")
        if [ -n "$resolved_ip" ] && [ "$resolved_ip" != "$smtp_host" ] && ! is_user_static_route "$resolved_ip"; then
            _NOTIFY_TMP_RT_IP="$resolved_ip"
            _NOTIFY_TMP_RT_GW="$wan_gw"
            _NOTIFY_TMP_RT_DEV="$wan_dev"
            if [ -n "$wan_gw" ]; then
                ip route replace "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
            else
                ip route replace "$resolved_ip/32" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
            fi
            [ "$added_tmp_rt" = "1" ] || { _NOTIFY_TMP_RT_IP=""; _NOTIFY_TMP_RT_GW=""; _NOTIFY_TMP_RT_DEV=""; }
        fi
    fi

    local msg_tmp="/tmp/wgopilot_smtp_msg.$$.tmp"
    local old_umask=$(umask)
    umask 077
    local rfc_date=$(date -R 2>/dev/null || date)
    local _disp_from="${from_display:-WGOPilot Router}"
    local _mid_dom="wgopilot.local"
    if [ "$_disp_from" = "System Gateway" ] || [ "$(get_config_value "DISCREET_MODE" "0" 2>/dev/null)" = "1" ]; then
        _disp_from="System Gateway"
        _mid_dom="gateway.local"
    fi
    local msg_id="<$(date +%s 2>/dev/null).$$@${_mid_dom}>"
    local clean_from clean_subj
    clean_from=$(printf '%s' "$from_addr" | tr -d '\r\n')
    clean_subj=$(printf '%s' "$subj" | tr -d '\r\n')
    if [ -n "$attach_file" ] && [ -f "$attach_file" ]; then
        local _att_bn="${attach_name:-$(basename "$attach_file")}"
        _att_bn=$(printf '%s' "$_att_bn" | tr -cd 'A-Za-z0-9._-')
        [ -z "$_att_bn" ] && _att_bn="attachment.bin"
        local _bnd="=_gw_mime_$(date +%s 2>/dev/null)_$$"
        {
            printf "From: %s <%s>\n" "$_disp_from" "$clean_from"
            printf "To: %s\n" "$to_header"
            printf "Subject: %s\n" "$clean_subj"
            printf "Date: %s\n" "$rfc_date"
            printf "Message-ID: %s\n" "$msg_id"
            printf "MIME-Version: 1.0\n"
            printf "Content-Type: multipart/mixed; boundary=\"%s\"\n" "$_bnd"
            printf "\n"
            printf -- "--%s\n" "$_bnd"
            printf "Content-Type: text/plain; charset=UTF-8\n"
            printf "Content-Transfer-Encoding: 8bit\n"
            printf "\n"
            if [ -n "$body_file" ] && [ -f "$body_file" ]; then
                [ -n "$body_content" ] && printf "%s\n\n" "$body_content"
                cat "$body_file" 2>/dev/null
            else
                printf "%s\n" "$body_content"
            fi
            printf "\n--%s\n" "$_bnd"
            printf "Content-Type: application/octet-stream; name=\"%s\"\n" "$_att_bn"
            printf "Content-Transfer-Encoding: base64\n"
            printf "Content-Disposition: attachment; filename=\"%s\"\n" "$_att_bn"
            printf "\n"
            if command -v openssl >/dev/null 2>&1; then
                openssl base64 -in "$attach_file" 2>/dev/null
            elif command -v b64_encode >/dev/null 2>&1; then
                b64_encode "$attach_file" 2>/dev/null | fold -w 76
            fi
            printf "\n--%s--\n" "$_bnd"
        } | awk '{ sub(/\r$/, ""); printf "%s\r\n", $0 }' > "$msg_tmp"
    else
        {
            printf "From: %s <%s>\n" "$_disp_from" "$clean_from"
            printf "To: %s\n" "$to_header"
            printf "Subject: %s\n" "$clean_subj"
            printf "Date: %s\n" "$rfc_date"
            printf "Message-ID: %s\n" "$msg_id"
            printf "MIME-Version: 1.0\n"
            printf "Content-Type: text/plain; charset=UTF-8\n"
            printf "\n"
            if [ -n "$body_file" ] && [ -f "$body_file" ]; then
                [ -n "$body_content" ] && printf "%s\n\n" "$body_content"
                cat "$body_file" 2>/dev/null
            else
                printf "%s\n" "$body_content"
            fi
        } | awk '{ sub(/\r$/, ""); printf "%s\r\n", $0 }' > "$msg_tmp"
    fi

    local has_curl_smtp=0
    if command -v curl >/dev/null 2>&1 && curl -V 2>/dev/null | grep -qiE '\bsmtps\b'; then
        has_curl_smtp=1
    fi

    local rc=1
    local use_msmtp=0
    if command -v msmtp >/dev/null 2>&1; then
        use_msmtp=1
        # When WAN IP is pinned outside tunnel and curl supports smtps/smtp, prefer curl --resolve to keep full TLS hostname+cert verification
        if ! is_tunnel_active && [ -n "$resolved_ip" ] && [ "$has_curl_smtp" = "1" ]; then
            use_msmtp=0
        fi
    fi

    if [ "$use_msmtp" = "1" ]; then
        local rc_tmp="/tmp/wgopilot_msmtp.$$.rc"
        local tls_starttls="off"
        [ "$smtp_sec" = "starttls" ] || [ "$smtp_port" = "587" ] && tls_starttls="on"
        local tls_certcheck="on"
        local tls_trust_line=""
        if [ -s /etc/ssl/certs/ca-certificates.crt ]; then
            tls_trust_line="tls_trust_file /etc/ssl/certs/ca-certificates.crt"
        elif [ -s /etc/ssl/certs/ca-bundle.crt ]; then
            tls_trust_line="tls_trust_file /etc/ssl/certs/ca-bundle.crt"
        elif [ -d /etc/ssl/certs ] && [ -n "$(ls /etc/ssl/certs 2>/dev/null)" ]; then
            tls_trust_line=""
        else
            echo "ERROR: CA certificate bundle (/etc/ssl/certs/ca-certificates.crt) is missing; refusing insecure TLS request." >&2
            umask "$old_umask"
            unset -v smtp_pass
            shred_file "$msg_tmp"
            if [ "$added_tmp_rt" = "1" ] && [ -n "$resolved_ip" ]; then
                ip route del "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
                ip route del "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
                _NOTIFY_TMP_RT_IP=""
                _NOTIFY_TMP_RT_GW=""
                _NOTIFY_TMP_RT_DEV=""
            fi
            return 1
        fi
        local target_host
        target_host=$(printf '%s' "$smtp_host" | tr -d '\r\n')
        local m_from m_user m_pass m_port
        m_from=$(printf '%s' "$from_addr" | tr -d '\r\n')
        m_user=$(printf '%s' "$smtp_user" | tr -d '\r\n')
        m_pass=$(printf '%s' "$smtp_pass" | tr -d '\r\n')
        m_port=$(printf '%s' "$smtp_port" | tr -d '\r\n')
        cat <<EOF > "$rc_tmp"
defaults
auth on
tls on
tls_starttls ${tls_starttls}
tls_certcheck ${tls_certcheck}
timeout ${timeout}
account wgopilot
host ${target_host}
port ${m_port}
from ${m_from}
user ${m_user}
password ${m_pass}
account default : wgopilot
EOF
        [ -n "$tls_trust_line" ] && printf '%s\n' "$tls_trust_line" >> "$rc_tmp"
        unset -v m_pass
        chmod 600 "$rc_tmp" 2>/dev/null
        msmtp -C "$rc_tmp" -- $rcpt_list < "$msg_tmp" >/dev/null 2>&1
        rc=$?
        shred_file "$rc_tmp"
    elif [ "$has_curl_smtp" = "1" ]; then
        local proto="smtps"
        [ "$smtp_sec" = "starttls" ] || [ "$smtp_port" = "587" ] && proto="smtp"
        local curl_url="${proto}://${smtp_host}:${smtp_port}"
        set -- -s --ssl-reqd -m "$timeout" --mail-from "$from_addr" --upload-file "$msg_tmp"
        for rcpt in $rcpt_list; do
            set -- "$@" --mail-rcpt "$rcpt"
        done
        ! is_tunnel_active && [ -n "$wan_dev" ] && set -- "$@" --interface "$wan_dev"
        ! is_tunnel_active && [ -n "$resolved_ip" ] && set -- "$@" --resolve "${smtp_host}:${smtp_port}:${resolved_ip}"
        if [ -s /etc/ssl/certs/ca-certificates.crt ]; then
            set -- "$@" --cacert /etc/ssl/certs/ca-certificates.crt
        elif [ -s /etc/ssl/certs/ca-bundle.crt ]; then
            set -- "$@" --cacert /etc/ssl/certs/ca-bundle.crt
        elif [ -d /etc/ssl/certs ] && [ -n "$(ls /etc/ssl/certs 2>/dev/null)" ]; then
            set -- "$@" --capath /etc/ssl/certs
        else
            echo "ERROR: CA certificate bundle (/etc/ssl/certs/ca-certificates.crt) is missing; refusing insecure TLS request." >&2
            umask "$old_umask"
            unset -v smtp_pass
            shred_file "$msg_tmp"
            if [ "$added_tmp_rt" = "1" ] && [ -n "$resolved_ip" ]; then
                ip route del "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
                ip route del "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
                _NOTIFY_TMP_RT_IP=""
                _NOTIFY_TMP_RT_GW=""
                _NOTIFY_TMP_RT_DEV=""
            fi
            return 1
        fi
        smtp_user=$(printf '%s' "$smtp_user" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
        smtp_pass=$(printf '%s' "$smtp_pass" | tr -d '\r\n' | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')
        curl_url=$(printf '%s' "$curl_url" | tr -d ' "\\\r\n')
        printf 'user = "%s:%s"\nurl = "%s"\n' "$smtp_user" "$smtp_pass" "$curl_url" | curl "$@" --config - >/dev/null 2>&1
        rc=$?
    fi

    umask "$old_umask"
    unset -v smtp_pass
    shred_file "$msg_tmp"
    if [ "$added_tmp_rt" = "1" ] && [ -n "$resolved_ip" ]; then
        ip route del "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
        ip route del "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
        _NOTIFY_TMP_RT_IP=""
        _NOTIFY_TMP_RT_GW=""
        _NOTIFY_TMP_RT_DEV=""
    fi
    return $rc
}

# ------------------------------------------------------------------------------
# WAN-Bypassed HTTP POST Dispatcher
# Guarantees notification packets escape out the physical WAN gateway even when
# the WireGuard tunnel or routing table is broken or dead.
# ------------------------------------------------------------------------------
dispatch_http_post() {
    local target_url="$1"
    local payload="$2"
    local header1="$3"
    local header2="$4"
    local header3="$5"
    local header4="$6"
    local header5="$7"
    local timeout=8

    [ -z "$target_url" ] && return 1
    case "$target_url" in
        https://*)
            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                echo "ERROR: CA certificate bundle (/etc/ssl/certs/ca-certificates.crt) is missing; refusing insecure TLS request." >&2
                local _ca_u=$(umask)
                umask 077
                local _ca_tmp="${NOTIFY_LAST_RES}.tmp.$$"
                printf 'rc=1\nhttp_code=000\n' > "$_ca_tmp" 2>/dev/null
                chmod 600 "$_ca_tmp" 2>/dev/null
                mv -f "$_ca_tmp" "$NOTIFY_LAST_RES" 2>/dev/null || rm -f "$_ca_tmp" 2>/dev/null
                chmod 600 "$NOTIFY_LAST_RES" 2>/dev/null
                umask "$_ca_u"
                unset -v target_url payload header1 header2 header3 header4 header5
                return 1
            fi
            ;;
    esac

    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local added_tmp_rt=0
    local resolved_ip=""
    local host_port=$(echo "$target_url" | awk -F/ '{print $3}')
    local host_name="${host_port%%:*}"
    local target_port="${host_port#*:}"
    if [ "$target_port" = "$host_port" ] || [ -z "$target_port" ]; then
        case "$target_url" in
            https://*) target_port="443" ;;
            *)         target_port="80" ;;
        esac
    fi
    if ! is_tunnel_active; then
        ensure_wan_dns_route "$wan_gw" "$wan_dev"
        if [ -n "$host_name" ]; then
            resolved_ip=$(resolve_domain_ip "$host_name")
            if [ -n "$resolved_ip" ] && [ "$resolved_ip" != "$host_name" ] && ! is_user_static_route "$resolved_ip"; then
                _NOTIFY_TMP_RT_IP="$resolved_ip"
                _NOTIFY_TMP_RT_GW="$wan_gw"
                _NOTIFY_TMP_RT_DEV="$wan_dev"
                if [ -n "$wan_gw" ]; then
                    ip route replace "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                else
                    ip route replace "$resolved_ip/32" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                fi
                [ "$added_tmp_rt" = "1" ] || { _NOTIFY_TMP_RT_IP=""; _NOTIFY_TMP_RT_GW=""; _NOTIFY_TMP_RT_DEV=""; }
            fi
        fi
    fi

    local rc=1
    local http_code="000"
    local _old_pu=$(umask)
    umask 077
    if command -v curl >/dev/null 2>&1; then
        local payload_tmp="/tmp/wgopilot_notify_payload.$$.tmp"
        local err_tmp="/tmp/wgopilot_curl_err.$$.txt"
        printf '%s' "$payload" > "$payload_tmp" 2>/dev/null
        chmod 600 "$payload_tmp" 2>/dev/null
        : > "$err_tmp" 2>/dev/null
        chmod 600 "$err_tmp" 2>/dev/null
        set -- -s --connect-timeout 4 -m "$timeout" -w "\nHTTP_STATUS:%{http_code}" --config -
        ! is_tunnel_active && [ -n "$wan_dev" ] && set -- "$@" --interface "$wan_dev"
        ! is_tunnel_active && [ -n "$resolved_ip" ] && [ -n "$host_name" ] && set -- "$@" --resolve "${host_name}:${target_port}:${resolved_ip}"
        local curl_out
        curl_out=$({
            printf 'url = "%s"\n' "$(_notify_curl_esc "$target_url")"
            printf 'request = "POST"\n'
            [ -n "$header1" ] && printf 'header = "%s"\n' "$(_notify_curl_esc "$header1")"
            [ -n "$header2" ] && printf 'header = "%s"\n' "$(_notify_curl_esc "$header2")"
            [ -n "$header3" ] && printf 'header = "%s"\n' "$(_notify_curl_esc "$header3")"
            [ -n "$header4" ] && printf 'header = "%s"\n' "$(_notify_curl_esc "$header4")"
            [ -n "$header5" ] && printf 'header = "%s"\n' "$(_notify_curl_esc "$header5")"
            printf 'data-binary = "@%s"\n' "$payload_tmp"
        } | curl "$@" 2>"$err_tmp")
        rc=$?
        rm -f "$err_tmp" 2>/dev/null
        shred_file "$payload_tmp"
        http_code=$(printf '%s\n' "$curl_out" | grep '^HTTP_STATUS:' | tail -n1 | cut -d: -f2 | tr -dc '0-9')
        [ -z "$http_code" ] && http_code="000"
        local _res_tmp="${NOTIFY_LAST_RES}.tmp.$$"
        printf 'rc=%d\nhttp_code=%s\n' "$rc" "$http_code" > "$_res_tmp" 2>/dev/null
        chmod 600 "$_res_tmp" 2>/dev/null
        mv -f "$_res_tmp" "$NOTIFY_LAST_RES" 2>/dev/null || rm -f "$_res_tmp" 2>/dev/null
        chmod 600 "$NOTIFY_LAST_RES" 2>/dev/null
    else
        # Fallback to uclient-fetch (standard on OpenWrt)
        set -- -q -T "$timeout" "--post-data=$payload" -O -
        [ -n "$header1" ] && set -- "$@" "--header=$header1"
        [ -n "$header2" ] && set -- "$@" "--header=$header2"
        [ -n "$header3" ] && set -- "$@" "--header=$header3"
        [ -n "$header4" ] && set -- "$@" "--header=$header4"
        [ -n "$header5" ] && set -- "$@" "--header=$header5"
        set -- "$@" "$target_url"
        uclient-fetch "$@" >/dev/null 2>&1
        rc=$?
        local _res_tmp="${NOTIFY_LAST_RES}.tmp.$$"
        printf 'rc=%d\nhttp_code=000\n' "$rc" > "$_res_tmp" 2>/dev/null
        chmod 600 "$_res_tmp" 2>/dev/null
        mv -f "$_res_tmp" "$NOTIFY_LAST_RES" 2>/dev/null || rm -f "$_res_tmp" 2>/dev/null
        chmod 600 "$NOTIFY_LAST_RES" 2>/dev/null
    fi
    umask "$_old_pu"
    unset -v target_url payload header1 header2 header3 header4 header5
    if [ "$added_tmp_rt" = "1" ] && [ -n "$resolved_ip" ]; then
        ip route del "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
        ip route del "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
        _NOTIFY_TMP_RT_IP=""
        _NOTIFY_TMP_RT_GW=""
        _NOTIFY_TMP_RT_DEV=""
    fi
    return $rc
}

dispatch_http_get() {
    local target_url="$1"
    local timeout=6

    [ -z "$target_url" ] && return 1
    case "$target_url" in
        https://*)
            if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
                echo "ERROR: CA certificate bundle (/etc/ssl/certs/ca-certificates.crt) is missing; refusing insecure TLS request." >&2
                unset -v target_url
                return 1
            fi
            ;;
    esac
    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local added_tmp_rt=0
    local resolved_ip=""
    local host_port=$(echo "$target_url" | awk -F/ '{print $3}')
    local host_name="${host_port%%:*}"
    local target_port="${host_port#*:}"
    if [ "$target_port" = "$host_port" ] || [ -z "$target_port" ]; then
        case "$target_url" in
            https://*) target_port="443" ;;
            *)         target_port="80" ;;
        esac
    fi
    if ! is_tunnel_active; then
        ensure_wan_dns_route "$wan_gw" "$wan_dev"
        if [ -n "$host_name" ]; then
            resolved_ip=$(resolve_domain_ip "$host_name")
            if [ -n "$resolved_ip" ] && [ "$resolved_ip" != "$host_name" ] && ! is_user_static_route "$resolved_ip"; then
                _NOTIFY_TMP_RT_IP="$resolved_ip"
                _NOTIFY_TMP_RT_GW="$wan_gw"
                _NOTIFY_TMP_RT_DEV="$wan_dev"
                if [ -n "$wan_gw" ]; then
                    ip route replace "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                else
                    ip route replace "$resolved_ip/32" dev "$wan_dev" 2>/dev/null && added_tmp_rt=1
                fi
                [ "$added_tmp_rt" = "1" ] || { _NOTIFY_TMP_RT_IP=""; _NOTIFY_TMP_RT_GW=""; _NOTIFY_TMP_RT_DEV=""; }
            fi
        fi
    fi

    local rc=1
    if command -v curl >/dev/null 2>&1; then
        set -- -s --connect-timeout 4 -m "$timeout" --config -
        ! is_tunnel_active && [ -n "$wan_dev" ] && set -- "$@" --interface "$wan_dev"
        ! is_tunnel_active && [ -n "$resolved_ip" ] && [ -n "$host_name" ] && set -- "$@" --resolve "${host_name}:${target_port}:${resolved_ip}"
        printf 'url = "%s"\n' "$(_notify_curl_esc "$target_url")" | curl "$@" >/dev/null 2>&1
        rc=$?
    else
        uclient-fetch -q -T "$timeout" -O - "$target_url" >/dev/null 2>&1
        rc=$?
    fi
    unset -v target_url
    if [ "$added_tmp_rt" = "1" ] && [ -n "$resolved_ip" ]; then
        ip route del "$resolved_ip/32" via "$wan_gw" dev "$wan_dev" 2>/dev/null
        ip route del "$resolved_ip/32" dev "$wan_dev" 2>/dev/null
        _NOTIFY_TMP_RT_IP=""
        _NOTIFY_TMP_RT_GW=""
        _NOTIFY_TMP_RT_DEV=""
    fi
    return $rc
}

# ------------------------------------------------------------------------------
# Dead-Man's Switch Heartbeat Ping
# ------------------------------------------------------------------------------
send_deadman_ping() {
    load_notify_config
    local sent=1
    if [ "$NOTIFY_DEADMAN_ENABLED" = "1" ] && [ -n "$NOTIFY_DEADMAN_URL" ]; then
        (dispatch_http_get "$NOTIFY_DEADMAN_URL" &) >/dev/null 2>&1
        sent=0
    fi
    if [ "$PEER_DEADMAN_ENABLED" = "1" ] && [ -n "$PEER_DEADMAN_URL" ]; then
        (dispatch_http_get "$PEER_DEADMAN_URL" &) >/dev/null 2>&1
        sent=0
    fi
    _notify_clear_secrets
    return $sent
}

# ------------------------------------------------------------------------------
# Direct Per-Event Notification Help URL (Suppressed in Cover Mode / COVER_AUDIT)
# ------------------------------------------------------------------------------
get_notification_help_url() {
    local ev="$1"
    local disc="${2:-0}"
    [ "$disc" = "1" ] && return 0
    [ "$ev" = "COVER_AUDIT" ] && return 0
    local base="https://github.com/Popeye-D-Sailor/wgopilot/blob/main/docs/NOTIFICATIONS.md"
    local anchor=""
    case "$ev" in
        STANDBY_SWAP)                                   anchor="standby_swap" ;;
        FAILOVER_GATE)                                  anchor="failover_gate" ;;
        HEALED)                                         anchor="healed" ;;
        FAILOVER_FAIL)                                  anchor="failover_fail" ;;
        ROLLBACK|WARN)                                  anchor="rollback" ;;
        STEALTH_FALLBACK)                               anchor="stealth_fallback" ;;
        OVPN_RESTARTED)                                 anchor="ovpn_restarted" ;;
        OVPN_FAILOVER)                                  anchor="ovpn_failover" ;;
        OVPN_EXHAUSTED)                                 anchor="ovpn_exhausted" ;;
        WAN_OUTAGE)                                     anchor="wan_outage" ;;
        SYSTEM_HEALTH)                                  anchor="system_health" ;;
        CLOCK_SYNC)                                     anchor="clock_sync" ;;
        UPDATE)                                         anchor="update" ;;
        UPDATE_FAILED)                                  anchor="update_failed" ;;
        HEARTBEAT)                                      anchor="heartbeat" ;;
        KEY_AGE)                                        anchor="key_age" ;;
        KEY_ROTATED)                                    anchor="key_rotated" ;;
        PUBKEY_STALE|PUBKEY_ROTATED|PUBKEY_AUTO_HEALED) anchor="pubkey_stale" ;;
        BOOT_GUARD)                                     anchor="boot_guard" ;;
        SERVER_STATUS)                                  anchor="server_status" ;;
        PEER_CONNECTED)                                 anchor="peer_connected" ;;
        REMOTE_GUARD)                                   anchor="remote_guard" ;;
        DATA_CAP)                                       anchor="data_cap" ;;
        PORT_FORWARD)                                   anchor="port_forward" ;;
        TEST|PEER_TEST)                                 anchor="test" ;;
        *)                                              anchor="" ;;
    esac
    if [ -n "$anchor" ]; then
        printf '%s#%s' "$base" "$anchor"
    else
        printf '%s' "$base"
    fi
}

# ------------------------------------------------------------------------------
# Event Formatter & Core Dispatch
# ------------------------------------------------------------------------------
send_event_notification() {
    local event_code="$1"
    local target="$2"
    local reason="$3"

    local _prev_en="${NOTIFY_ENABLED:-}"
    load_notify_config
    [ "$event_code" = "TEST" ] && [ "$_prev_en" = "1" ] && NOTIFY_ENABLED="1"
    [ "$NOTIFY_ENABLED" != "1" ] && [ "$PEER_NOTIFY_ENABLED" != "1" ] && { _notify_clear_secrets; return 0; }

    local time_str=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local router_short=$(get_router_short_name 2>/dev/null)
    [ -z "$router_short" ] && router_short="OpenWrt"
    local router_full=$(get_router_display_name 2>/dev/null)
    [ -z "$router_full" ] && router_full="Router"
    local safe_router_full=$(jesc "${router_full:-Router}")

    local dispatch_rc=1
    if [ "$NOTIFY_ENABLED" = "1" ]; then
        local title=""
        local priority="default"
        local ntfy_tags="airplane"
        local discord_color=3066993

        case "$event_code" in
            HEARTBEAT)
                title="💓 [${router_short}] [HEARTBEAT] Scheduled VPN Health Digest"
                priority="low"
                ntfy_tags="heartpulse,white_check_mark"
                discord_color=3066993
                ;;
            SERVER_STATUS)
                local _srv_title_proto="WireGuard®"
                if printf '%s %s' "$target" "$reason" | grep -qiE 'openvpn|ovpn'; then
                    _srv_title_proto="OpenVPN®"
                elif printf '%s %s' "$target" "$reason" | grep -qiE 'peer'; then
                    _srv_title_proto="Inbound Peer"
                fi
                title="🖥️ [${router_short}] [SERVER] Inbound Server Status (${_srv_title_proto})"
                priority="default"
                ntfy_tags="desktop_computer,satellite"
                discord_color=3066993
                ;;
        STANDBY_SWAP)
            title="⚡ [${router_short}] [AUTOPILOT] Emergency Standby Swap Executed"
            priority="default"
            ntfy_tags="warning,airplane"
            discord_color=16753920
            ;;
        FAILOVER_GATE)
            title="🔄 [${router_short}] [FLIGHT PLAN] Diverted to Standby Gateway"
            priority="default"
            ntfy_tags="arrows_counterclockwise,airplane"
            discord_color=16753920
            ;;
        HEALED)
            title="🟢 [${router_short}] [ALL CLEAR] Runway Clear — Tunnel Restored (${target:-Active})"
            priority="default"
            ntfy_tags="white_check_mark,airplane"
            discord_color=3066993
            ;;
        FAILOVER_FAIL)
            if echo "$reason" | grep -qi "continue retrying"; then
                title="🚨 [${router_short}] [AUTOPILOT RETRYING] Primary & Standby Unreachable — Retrying Automatically"
            else
                title="🚨 [${router_short}] [MAYDAY] Autopilot Stalled — Manual Action Req"
            fi
            priority="urgent"
            ntfy_tags="rotating_light,fire"
            discord_color=15158332
            ;;
        WAN_OUTAGE)
            local wan_name=$(detect_wan_iface_name 2>/dev/null | tr 'a-z' 'A-Z')
            title="📡 [${router_short}] [RADAR CONTACT] ${wan_name:-WAN} Link Restored"
            priority="high"
            ntfy_tags="satellite,white_check_mark"
            discord_color=3066993
            ;;
        KEY_AGE)
            title="🔑 [${router_short}] [MAINTENANCE] Private Key Rotation Recommended"
            priority="low"
            ntfy_tags="key,wrench"
            discord_color=16753920
            ;;
        PUBKEY_STALE|PUBKEY_ROTATED|PUBKEY_AUTO_HEALED)
            if [ "$event_code" = "PUBKEY_STALE" ] || echo "$reason $target" | grep -qiE 'unable|fail|error|action|stale'; then
                title="⚠️ [${router_short}] [ACTION REQ] Unable to Pull New Server Public Key"
                priority="high"
                ntfy_tags="warning,key"
                discord_color=16753920
            else
                title="✅ [${router_short}] [AUTO-HEALED] Server Public Key Auto-Updated"
                priority="low"
                ntfy_tags="white_check_mark,key"
                discord_color=3066993
            fi
            ;;
        REMOTE_GUARD)
            title="🛫 [${router_short}] [AWAY MODE] Remote Guard — ${target:-Endpoint Update}"
            priority="high"
            ntfy_tags="airplane_departure,shield"
            discord_color=3447003
            ;;
        COVER_AUDIT)
            title="🖥️ [${router_short}] System Gateway Access Summary"
            priority="default"
            ntfy_tags="computer,clipboard"
            discord_color=3447003
            ;;
        TEST)
            title="📻 [${router_short}] [COMMS CHECK] Notification System Test"
            priority="default"
            ntfy_tags="satellite,checkered_flag"
            discord_color=3066993
            ;;
        STEALTH_FALLBACK)
            title="🛡️ [${router_short}] [PROTOCOL FALLBACK] Switched WireGuard® → OpenVPN® Stealth TCP :443"
            priority="high"
            ntfy_tags="shield,arrows_counterclockwise"
            discord_color=16753920
            ;;
        OVPN_RESTARTED)
            title="🔄 [${router_short}] [OPENVPN HEALED] Tunnel for OpenVPN® Restarted (${target:-tun_ovpn})"
            priority="default"
            ntfy_tags="arrows_counterclockwise,white_check_mark"
            discord_color=3066993
            ;;
        OVPN_FAILOVER)
            title="🔄 [${router_short}] [OPENVPN FAILOVER] Switched to Alternate Profile (${target:-OpenVPN})"
            priority="default"
            ntfy_tags="arrows_counterclockwise,airplane"
            discord_color=16753920
            ;;
        OVPN_EXHAUSTED)
            title="🚨 [${router_short}] [PROTOCOL FALLBACK] OpenVPN® Unreachable — Falling Back to WireGuard®"
            priority="urgent"
            ntfy_tags="rotating_light,arrows_counterclockwise"
            discord_color=15158332
            ;;
        DATA_CAP)
            if echo "$reason $target" | grep -q "100%" || echo "$reason $target" | grep -qi "reached"; then
                priority="urgent"
                discord_color=15158332
                title="📶 [${router_short}] [DATA CAP REACHED] Monthly VPN Data Cap Reached (${target:-Data Cap})"
            else
                priority="high"
                discord_color=16753920
                title="📶 [${router_short}] [DATA CAP WARNING] Monthly VPN Usage Alert (${target:-Data Cap})"
            fi
            ntfy_tags="signal_strength,warning"
            ;;
        PORT_FORWARD)
            if echo "$reason" | grep -qiE "fail|expir|close"; then
                priority="high"
                discord_color=15158332
                title="🔌 [${router_short}] [PORT FORWARD] Inbound Port Lease Expired/Failed (${target:-Port})"
            else
                priority="default"
                discord_color=3447003
                title="🔌 [${router_short}] [PORT FORWARD] Active Forwarded Port Updated (${target:-Port})"
            fi
            ntfy_tags="electric_plug,airplane"
            ;;
        UPDATE)
            title="⬆️ [${router_short}] [AUTO-UPDATE] WGOPilot Updated (${target:-Latest})"
            priority="default"
            ntfy_tags="arrow_up,white_check_mark"
            discord_color=3066993
            ;;
        UPDATE_FAILED)
            title="🚨 [${router_short}] [UPDATE ROLLBACK] Update Failed — Rolled Back Safely"
            priority="urgent"
            ntfy_tags="rotating_light,warning"
            discord_color=15158332
            ;;
        KEY_ROTATED)
            title="🔑 [${router_short}] [KEY ROTATION] WireGuard® Key Pair Rotated (${target:-Active})"
            priority="default"
            ntfy_tags="key,white_check_mark"
            discord_color=3066993
            ;;
        CLOCK_SYNC)
            title="🕒 [${router_short}] [CLOCK SYNC] Router Clock Drift Auto-Corrected"
            priority="low"
            ntfy_tags="clock3,white_check_mark"
            discord_color=3066993
            ;;
        BOOT_GUARD)
            title="🛡️ [${router_short}] [COLD BOOT GUARD] Protective Cover Standby Engaged (${target:-WAN})"
            priority="urgent"
            ntfy_tags="shield,rotating_light"
            discord_color=16753920
            ;;
        PEER_CONNECTED)
            title="📱 [${router_short}] [INBOUND SERVER] Remote Peer Connected (${target:-Peer})"
            priority="default"
            ntfy_tags="iphone,satellite"
            discord_color=3066993
            ;;
        ROLLBACK|WARN)
            title="⚠️ [${router_short}] [AUTOPILOT WARNING] ${target:-Configuration Rollback}"
            priority="high"
            ntfy_tags="warning,airplane"
            discord_color=16753920
            ;;
        SYSTEM_HEALTH)
            title="⚠️ [${router_short}] [ROUTER HEALTH] ${target:-System Watchdog}"
            priority="high"
            ntfy_tags="warning,wrench"
            discord_color=16753920
            ;;
        *)
            title="✈️ [${router_short}] [FLIGHT NOTICE] wgopilot System Alert"
            priority="default"
            ntfy_tags="information_source,airplane"
            discord_color=3066993
            ;;
    esac

    local disc_mode
    disc_mode=$(get_config_value "DISCREET_MODE" "0")
    if [ "$disc_mode" = "1" ]; then
        title=$(echo "$title" | sed -e 's/WGOPilot/System Gateway/g' -e 's/wgopilot/System Gateway/g' -e 's/VPN/Link Status/g')
    fi

    # Inspect live tunnel status
    local tunnel_state_str=""
    if is_tunnel_active; then
        local act_dst=$(get_active_session_var "ACTIVE_HOSTNAME" "")
        if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
            [ -z "$act_dst" ] && act_dst=$(get_active_session_var "ACTIVE_IP" "")
            [ -z "$act_dst" ] && act_dst=$(get_active_session_var "ACTIVE_CITY" "")
        else
            [ -z "$act_dst" ] && act_dst=$(get_active_session_var "ACTIVE_CITY" "")
            [ -z "$act_dst" ] && act_dst=$(uci -q get network.${INTERFACE:-wgopilot}.endpoint_host 2>/dev/null)
        fi
        [ -z "$act_dst" ] && act_dst="${target:-Active Tunnel}"
        tunnel_state_str="🟢 Connected (${act_dst})"
    else
        tunnel_state_str="🔴 Disconnected (No Active Tunnel)"
    fi

    # Inspect Cabin Seal (Kill Switch) status
    local ks_state_str=""
    local ks_stat=$(get_killswitch_status)
    if [ "$ks_stat" = "1" ]; then
        ks_state_str="🛡️ STRICT (Active — Zero Leaks)"
    else
        ks_state_str="⚪ OFF (Standard Routing)"
    fi

    local safe_tunnel_state=$(jesc "${tunnel_state_str:-Unknown}")
    local safe_ks_state=$(jesc "${ks_state_str:-Unknown}")

    local body_text="Router: ${router_full} | Tunnel: ${tunnel_state_str} | Kill Switch: ${ks_state_str} | Target: ${target:-Active Tunnel} | Reason: ${reason:-Routine Event} | Time: ${time_str}"
    if [ "$disc_mode" = "1" ]; then
        body_text=$(echo "$body_text" | sed -e 's/WGOPilot/System Gateway/g' -e 's/wgopilot/System Gateway/g' -e 's/VPN/Link Status/g' -e 's/Tunnel:/System Link:/g')
    fi
    local help_url=""
    help_url=$(get_notification_help_url "$event_code" "$disc_mode")
    local safe_help_url=$(jesc "$help_url")

    case "$NOTIFY_SERVICE" in
        ntfy)
            if [ -n "$NOTIFY_NTFY_TOPIC" ]; then
                local base_srv="${NOTIFY_NTFY_SERVER:-https://ntfy.sh}"
                base_srv=$(echo "$base_srv" | sed 's|/*$||')
                local ntfy_url="${base_srv}/${NOTIFY_NTFY_TOPIC}"
                local ntfy_hdr_title=$(printf '%s' "$title" | tr -d '\r\n' | LC_ALL=C tr -cd '\40-\176' | sed 's/^[[:space:]]*//')
                [ -z "$ntfy_hdr_title" ] && ntfy_hdr_title="WGOPilot Alert"
                local ntfy_click_hdr=""
                local ntfy_act_hdr=""
                if [ -n "$help_url" ]; then
                    ntfy_click_hdr="Click: $help_url"
                    ntfy_act_hdr="Actions: view, What does this mean?, $help_url"
                fi
                dispatch_http_post "$ntfy_url" \
                    "$body_text" \
                    "Title: $ntfy_hdr_title" \
                    "Priority: $priority" \
                    "Tags: $ntfy_tags" \
                    "$ntfy_click_hdr" \
                    "$ntfy_act_hdr"
                dispatch_rc=$?
            fi
            ;;

        discord)
            if [ -n "$NOTIFY_DISCORD_WEBHOOK" ]; then
                local safe_title=$(jesc "${title:-WGOPilot Alert}")
                local safe_target=$(jesc "${target:-Active Tunnel}")
                local safe_reason=$(jesc "${reason:-Routine Event}")
                local d_user="WGOPilot Cockpit"
                local d_footer="${safe_router_full} • WGOPilot Autopilot"
                if [ "$disc_mode" = "1" ]; then
                    d_user="System Gateway"
                    d_footer="${safe_router_full} • System Gateway"
                fi
                local d_url_prop=""
                local d_help_field=""
                if [ -n "$safe_help_url" ]; then
                    d_url_prop="\"url\":\"$safe_help_url\","
                    d_help_field=",{\"name\":\"Help\",\"value\":\"[What does this mean?]($safe_help_url)\",\"inline\":true}"
                fi
                local d_json="{\"username\":\"$(jesc "$d_user")\",\"embeds\":[{\"title\":\"$safe_title\",${d_url_prop}\"description\":\"$safe_reason\",\"color\":$discord_color,\"fields\":[{\"name\":\"Router\",\"value\":\"$safe_router_full\",\"inline\":true},{\"name\":\"Tunnel Status\",\"value\":\"$safe_tunnel_state\",\"inline\":true},{\"name\":\"Kill Switch\",\"value\":\"$safe_ks_state\",\"inline\":true},{\"name\":\"Target\",\"value\":\"$safe_target\",\"inline\":true},{\"name\":\"Timestamp\",\"value\":\"$(jesc "$time_str")\",\"inline\":true}${d_help_field}],\"footer\":{\"text\":\"$d_footer\"}}]}"
                dispatch_http_post "$NOTIFY_DISCORD_WEBHOOK" \
                    "$d_json" \
                    "Content-Type: application/json"
                dispatch_rc=$?
            fi
            ;;

        telegram)
            if [ -n "$NOTIFY_TELEGRAM_BOT_TOKEN" ] && [ -n "$NOTIFY_TELEGRAM_CHAT_ID" ]; then
                local tg_url="https://api.telegram.org/bot${NOTIFY_TELEGRAM_BOT_TOKEN}/sendMessage"
                local tg_title=$(jesc "$(tg_html_esc "$title")")
                local tg_router=$(jesc "$(tg_html_esc "$router_full")")
                local tg_tun=$(jesc "$(tg_html_esc "$tunnel_state_str")")
                local tg_ks=$(jesc "$(tg_html_esc "$ks_state_str")")
                local tg_tgt=$(jesc "$(tg_html_esc "$target")")
                local tg_rsn=$(jesc "$(tg_html_esc "$reason")")
                local tg_tm=$(jesc "$(tg_html_esc "$time_str")")
                local tg_help_line=""
                [ -n "$safe_help_url" ] && tg_help_line="\\n📖 <a href=\\\"${safe_help_url}\\\">What does this mean?</a>"
                local tg_ks_clean=$(printf '%s' "$tg_ks" | sed 's/^🛡️ *//')
                local tg_json="{\"chat_id\":\"$(jesc "$NOTIFY_TELEGRAM_CHAT_ID")\",\"text\":\"<b>${tg_title}</b>\\n\\n🖥️ <b>Router:</b> ${tg_router}\\n🛫 <b>Tunnel:</b> ${tg_tun}\\n🛡️ <b>Kill Switch:</b> ${tg_ks_clean}\\n🎯 <b>Target:</b> ${tg_tgt}\\n📝 <b>Details:</b> ${tg_rsn}\\n🕒 <b>Time:</b> ${tg_tm}${tg_help_line}\",\"parse_mode\":\"HTML\",\"disable_web_page_preview\":true}"
                dispatch_http_post "$tg_url" \
                    "$tg_json" \
                    "Content-Type: application/json"
                dispatch_rc=$?
                unset -v tg_url
            fi
            ;;

        generic)
            if [ -n "$NOTIFY_GENERIC_URL" ]; then
                local g_epoch=$(date +%s 2>/dev/null || echo 0)
                local safe_title=$(jesc "${title:-WGOPilot Alert}")
                local safe_target=$(jesc "${target:-Active Tunnel}")
                local safe_reason=$(jesc "${reason:-Routine Event}")
                local g_json="{\"event\":\"$(jesc "$event_code")\",\"title\":\"$safe_title\",\"text\":\"${safe_title} - ${safe_reason}\",\"message\":\"$safe_reason\",\"router\":\"$safe_router_full\",\"tunnel_status\":\"$safe_tunnel_state\",\"kill_switch\":\"$safe_ks_state\",\"target\":\"$safe_target\",\"reason\":\"$safe_reason\",\"help_url\":\"$safe_help_url\",\"timestamp\":$g_epoch}"
                dispatch_http_post "$NOTIFY_GENERIC_URL" \
                    "$g_json" \
                    "Content-Type: application/json"
                dispatch_rc=$?
            fi
            ;;

        smtp)
            local smtp_help_line=""
            [ -n "$help_url" ] && smtp_help_line="Help Guide : ${help_url}
"
            local email_body=$(printf "WGOPilot Automated Router Alert\n==========================================\nAlert      : %s\nTarget     : %s\nDetails    : %s\nTime       : %s\nRouter     : %s (OpenWrt %s)\nTunnel     : %s\nCabin Seal : %s\n%s==========================================\n" \
                "$title" "${target:-Active Tunnel}" "${reason:-Routine Event}" "$time_str" \
                "$router_full" \
                "$(get_openwrt_version)" \
                "$tunnel_state_str" \
                "$ks_state_str" \
                "$smtp_help_line")
            dispatch_smtp_mail "$NOTIFY_SMTP_TO" "$title" "$email_body" ""
            dispatch_rc=$?
            ;;
        esac
        if [ "$dispatch_rc" -eq 0 ] && [ "$NOTIFY_SERVICE" != "smtp" ] && [ -f "$NOTIFY_LAST_RES" ]; then
            local _res_http
            _res_http=$(grep '^http_code=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
            case "$_res_http" in
                ""|000|2??) ;;
                *) dispatch_rc=1 ;;
            esac
        fi
    fi

    # Server-User / Peer Broadcast Channel Dispatch
    if [ "$PEER_NOTIFY_ENABLED" = "1" ]; then
        case "$event_code" in
            REMOTE_GUARD|WAN_OUTAGE|SERVER_STATUS|PEER_TEST)
                send_peer_broadcast "$event_code" "$target" "$reason"
                ;;
            STEALTH_FALLBACK|OVPN_EXHAUSTED|FAILOVER_FAIL|HEALED)
                if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; then
                    send_peer_broadcast "$event_code" "$target" "$reason"
                fi
                ;;
        esac
    fi
    local _out_en="$NOTIFY_ENABLED"
    _notify_clear_secrets
    [ "$_out_en" = "1" ] && return "$dispatch_rc"
    return 0
}

# ------------------------------------------------------------------------------
# Inbound Server User / Peer Broadcast Dispatcher
# Clean user-facing notifications for connected mobile/laptop peers
# ------------------------------------------------------------------------------
send_peer_broadcast() {
    local event_code="$1"
    local target="$2"
    local reason="$3"

    load_notify_config
    local srv="${PEER_NOTIFY_SERVICE:-ntfy}"
    local time_str=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)
    local router_short=$(get_router_short_name 2>/dev/null)
    [ -z "$router_short" ] && router_short="OpenWrt"
    local router_full=$(get_router_display_name 2>/dev/null)
    [ -z "$router_full" ] && router_full="Router"
    local safe_router_full=$(jesc "${router_full:-Router}")

    # Resolve user-facing server endpoint
    local srv_port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}" | tr -dc '0-9')
    [ -z "$srv_port" ] && srv_port="${DEFAULT_SERVER_PORT:-51821}"
    local ddns_dom=$(get_config_value "DDNS_DOMAIN" "$(get_config_value "SERVER_DDNS_DOMAIN" "")")
    local custom_ep=$(get_config_value "SERVER_ENDPOINT" "$(get_config_value "SERVER_CUSTOM_ENDPOINT" "")")
    local pub_ip=""
    if [ -z "$ddns_dom" ] && [ -z "$custom_ep" ]; then
        if command -v detect_wan_ip >/dev/null 2>&1; then
            pub_ip=$(detect_wan_ip 2>/dev/null)
        fi
        local _w_dev=""
        _w_dev=$(detect_wan_dev 2>/dev/null)
        if [ -z "$pub_ip" ] && [ -n "$_w_dev" ]; then
            pub_ip=$(ip -4 addr show dev "$_w_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
        fi
        case "$pub_ip" in
            ""|192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
                local _ext_ip=""
                if [ -s /tmp/wgopilot_srv_wan_ip ]; then
                    _ext_ip=$(head -n1 /tmp/wgopilot_srv_wan_ip 2>/dev/null | tr -d '\r\n ')
                fi
                if [ -z "$_ext_ip" ] && [ -n "$_w_dev" ] && command -v curl >/dev/null 2>&1; then
                    _ext_ip=$(curl --interface "$_w_dev" -4 -s -m 3 https://api.ipify.org 2>/dev/null | tr -d '\r\n ')
                fi
                if [ -z "$_ext_ip" ] && ! is_tunnel_active; then
                    _ext_ip=$(get_public_ip 2>/dev/null)
                fi
                case "$_ext_ip" in
                    [0-9]*.[0-9]*.[0-9]*.[0-9]*)
                        case "$_ext_ip" in
                            192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|127.*) ;;
                            *) pub_ip="$_ext_ip" ;;
                        esac
                        ;;
                esac
                ;;
        esac
    fi
    local ep_host="${custom_ep:-${ddns_dom:-${pub_ip:-Unknown}}}"
    local conn_ep="${ep_host}:${srv_port}"

    # Server interface link status (WireGuard or OpenVPN Travel Server)
    local srv_link_state="🛑 Offline"
    if ip link show wgserver >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; then
        srv_link_state="🟢 Online & Accepting Connections"
    fi
    local _srv_proto_lbl="WireGuard®"
    if ! ip link show wgserver >/dev/null 2>&1 && { [ -d /sys/class/net/tun_ovpnsrv ] || [ -d /sys/class/net/tun_ovpnsrv_tcp ]; }; then
        _srv_proto_lbl="OpenVPN®"
    fi

    local title=""
    local priority="default"
    local ntfy_tags="desktop_computer"
    local discord_color=3066993
    local details=""

    case "$event_code" in
        SERVER_STATUS)
            title="🖥️ [${router_short}] Inbound Server Status Update"
            details="Inbound server (${_srv_proto_lbl}) is now ${reason:-$srv_link_state}."
            if echo "$reason $srv_link_state" | grep -qiE 'offline|stop|down'; then
                ntfy_tags="stop_sign,wrench"
                discord_color=15158332
                priority="high"
            else
                ntfy_tags="white_check_mark,satellite"
                discord_color=3066993
            fi
            ;;
        REMOTE_GUARD)
            title="🛫 [${router_short}] Inbound Server Endpoint Updated"
            details="${reason:-Server connection endpoint updated to ${conn_ep}}."
            ntfy_tags="airplane_departure,satellite"
            priority="high"
            discord_color=3447003
            ;;
        WAN_OUTAGE)
            title="📡 [${router_short}] Router Internet Link Restored"
            details="Router internet connection restored. Server reachable at ${conn_ep}."
            ntfy_tags="satellite,white_check_mark"
            priority="default"
            discord_color=3066993
            ;;
        PEER_TEST)
            title="📻 [${router_short}] Peer Broadcast Channel Test"
            details="Real-time peer broadcast verification probe from WGOPilot Server."
            ntfy_tags="satellite,checkered_flag"
            priority="default"
            discord_color=3066993
            ;;
        STEALTH_FALLBACK)
            title="🛡️ [${router_short}] Home Gateway Double-Hop Protocol Fallback"
            details="Home Gateway Double-Hop switched to OpenVPN® Stealth TCP :443${reason:+ (${reason})}."
            ntfy_tags="shield,arrows_counterclockwise"
            priority="high"
            discord_color=16753920
            ;;
        OVPN_EXHAUSTED)
            title="🚨 [${router_short}] Home Gateway Double-Hop Protocol Fallback"
            details="Home Gateway Double-Hop OpenVPN® unreachable — falling back to WireGuard®${reason:+ (${reason})}."
            ntfy_tags="rotating_light,arrows_counterclockwise"
            priority="urgent"
            discord_color=15158332
            ;;
        FAILOVER_FAIL)
            title="🚨 [${router_short}] Home Gateway Double-Hop Outbound Failover"
            details="Home Gateway Double-Hop outbound VPN is currently retrying failover${reason:+ (${reason})}."
            ntfy_tags="rotating_light,fire"
            priority="urgent"
            discord_color=15158332
            ;;
        HEALED)
            title="🟢 [${router_short}] Home Gateway Double-Hop Outbound Restored"
            details="Home Gateway Double-Hop outbound VPN restored${target:+ (${target})}."
            ntfy_tags="white_check_mark,airplane"
            priority="default"
            discord_color=3066993
            ;;
        *)
            title="✈️ [${router_short}] Inbound Server Notice"
            details="${reason:-System notification for connected users}."
            ntfy_tags="information_source"
            discord_color=3066993
            ;;
    esac

    local disc_mode
    disc_mode=$(get_config_value "DISCREET_MODE" "0")
    if [ "$disc_mode" = "1" ]; then
        title=$(echo "$title" | sed -e 's/WGOPilot/System Gateway/g' -e 's/WireGuard/System/g' -e 's/wgserver/gateway/g')
        details=$(echo "$details" | sed -e 's/WGOPilot/System Gateway/g' -e 's/WireGuard/System/g' -e 's/Server/Gateway/g')
    fi

    local body_text="Router: ${router_full} | Server: ${srv_link_state} | Endpoint: ${conn_ep} | Details: ${details} | Time: ${time_str}"
    if [ "$disc_mode" = "1" ]; then
        body_text=$(echo "$body_text" | sed -e 's/Server:/Gateway:/g')
    fi
    local safe_conn_ep=$(jesc "$conn_ep")
    local safe_srv_state=$(jesc "$srv_link_state")
    local safe_title=$(jesc "$title")
    local safe_details=$(jesc "$details")
    local peer_help_url=""
    peer_help_url=$(get_notification_help_url "$event_code" "$disc_mode")
    local safe_peer_help_url=$(jesc "$peer_help_url")

    rm -f "$NOTIFY_LAST_RES" 2>/dev/null
    local dispatch_rc=1
    case "$srv" in
        ntfy)
            [ -z "$PEER_NOTIFY_NTFY_TOPIC" ] && return 1
            local base_srv="${PEER_NOTIFY_NTFY_SERVER:-https://ntfy.sh}"
            base_srv=$(echo "$base_srv" | sed 's|/*$||')
            local ntfy_url="${base_srv}/${PEER_NOTIFY_NTFY_TOPIC}"
            local ntfy_hdr_title=$(printf '%s' "$title" | tr -d '\r\n' | LC_ALL=C tr -cd '\40-\176' | sed 's/^[[:space:]]*//')
            [ -z "$ntfy_hdr_title" ] && ntfy_hdr_title="WGOPilot Server Alert"
            local p_click_hdr=""
            local p_act_hdr=""
            if [ -n "$peer_help_url" ]; then
                p_click_hdr="Click: $peer_help_url"
                p_act_hdr="Actions: view, What does this mean?, $peer_help_url"
            fi
            dispatch_http_post "$ntfy_url" \
                "$body_text" \
                "Title: $ntfy_hdr_title" \
                "Priority: $priority" \
                "Tags: $ntfy_tags" \
                "$p_click_hdr" \
                "$p_act_hdr"
            dispatch_rc=$?
            ;;
        discord)
            [ -z "$PEER_NOTIFY_DISCORD_WEBHOOK" ] && return 1
            local safe_title=$(jesc "${title:-WGOPilot Server Notice}")
            local safe_details=$(jesc "${details:-System notification for connected users}")
            local safe_conn_ep=$(jesc "${conn_ep:-Unknown}")
            local safe_srv_state=$(jesc "${srv_link_state:-Unknown}")
            local d_user="WGOPilot Server Broadcast"
            local d_footer="${safe_router_full} • WGOPilot Server"
            if [ "$disc_mode" = "1" ]; then
                d_user="System Gateway Broadcast"
                d_footer="${safe_router_full} • System Gateway"
            fi
            local pd_url_prop=""
            local pd_help_field=""
            if [ -n "$safe_peer_help_url" ]; then
                pd_url_prop="\"url\":\"$safe_peer_help_url\","
                pd_help_field=",{\"name\":\"Help\",\"value\":\"[What does this mean?]($safe_peer_help_url)\",\"inline\":true}"
            fi
            local d_json="{\"username\":\"$(jesc "$d_user")\",\"embeds\":[{\"title\":\"$safe_title\",${pd_url_prop}\"description\":\"$safe_details\",\"color\":$discord_color,\"fields\":[{\"name\":\"Router\",\"value\":\"$safe_router_full\",\"inline\":true},{\"name\":\"Server Endpoint\",\"value\":\"$safe_conn_ep\",\"inline\":true},{\"name\":\"Server Status\",\"value\":\"$safe_srv_state\",\"inline\":true},{\"name\":\"Timestamp\",\"value\":\"$(jesc "$time_str")\",\"inline\":true}${pd_help_field}],\"footer\":{\"text\":\"$d_footer\"}}]}"
            dispatch_http_post "$PEER_NOTIFY_DISCORD_WEBHOOK" \
                "$d_json" \
                "Content-Type: application/json"
            dispatch_rc=$?
            ;;
        telegram)
            [ -z "$PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ] || [ -z "$PEER_NOTIFY_TELEGRAM_CHAT_ID" ] && { _notify_clear_secrets; return 1; }
            local tg_url="https://api.telegram.org/bot${PEER_NOTIFY_TELEGRAM_BOT_TOKEN}/sendMessage"
            local tg_title=$(jesc "$(tg_html_esc "$title")")
            local tg_router=$(jesc "$(tg_html_esc "$router_full")")
            local tg_ep=$(jesc "$(tg_html_esc "$conn_ep")")
            local tg_st=$(jesc "$(tg_html_esc "$srv_link_state")")
            local tg_det=$(jesc "$(tg_html_esc "$details")")
            local tg_tm=$(jesc "$(tg_html_esc "$time_str")")
            local ptg_help_line=""
            [ -n "$safe_peer_help_url" ] && ptg_help_line="\\n📖 <a href=\\\"${safe_peer_help_url}\\\">What does this mean?</a>"
            local tg_json="{\"chat_id\":\"$(jesc "$PEER_NOTIFY_TELEGRAM_CHAT_ID")\",\"text\":\"<b>${tg_title}</b>\\n\\n🖥️ <b>Router:</b> ${tg_router}\\n📍 <b>Endpoint:</b> ${tg_ep}\\n⚡ <b>Server Status:</b> ${tg_st}\\n📝 <b>Details:</b> ${tg_det}\\n🕒 <b>Time:</b> ${tg_tm}${ptg_help_line}\",\"parse_mode\":\"HTML\",\"disable_web_page_preview\":true}"
            dispatch_http_post "$tg_url" \
                "$tg_json" \
                "Content-Type: application/json"
            dispatch_rc=$?
            unset -v tg_url
            ;;
        generic)
            [ -z "$PEER_NOTIFY_GENERIC_URL" ] && { _notify_clear_secrets; return 1; }
            local g_epoch=$(date +%s 2>/dev/null || echo 0)
            local safe_title=$(jesc "${title:-WGOPilot Server Notice}")
            local safe_details=$(jesc "${details:-System notification for connected users}")
            local safe_conn_ep=$(jesc "${conn_ep:-Unknown}")
            local safe_srv_state=$(jesc "${srv_link_state:-Unknown}")
            local g_json="{\"event\":\"$(jesc "$event_code")\",\"title\":\"$safe_title\",\"text\":\"${safe_title} - ${safe_details}\",\"message\":\"$safe_details\",\"router\":\"$safe_router_full\",\"endpoint\":\"$safe_conn_ep\",\"status\":\"$safe_srv_state\",\"details\":\"$safe_details\",\"help_url\":\"$safe_peer_help_url\",\"timestamp\":$g_epoch}"
            dispatch_http_post "$PEER_NOTIFY_GENERIC_URL" \
                "$g_json" \
                "Content-Type: application/json"
            dispatch_rc=$?
            ;;
        smtp)
            [ -z "$PEER_NOTIFY_SMTP_TO" ] && return 1
            local email_hdr="WGOPilot™ Inbound Server Notice"
            if [ "$disc_mode" = "1" ]; then
                email_hdr="System Gateway User Notice"
            fi
            local p_smtp_help=""
            [ -n "$peer_help_url" ] && p_smtp_help="Help Guide : ${peer_help_url}
"
            local email_body=$(printf "%s\n==========================================\nNotice     : %s\nEndpoint   : %s\nStatus     : %s\nDetails    : %s\nTime       : %s\nRouter     : %s\n%s==========================================\n\n%s\n" \
                "$email_hdr" "$title" "$conn_ep" "$srv_link_state" "$details" "$time_str" "$router_full" "$p_smtp_help" "$details")
            dispatch_smtp_mail "$PEER_NOTIFY_SMTP_TO" "$title" "$email_body" ""
            dispatch_rc=$?
            ;;
        *)
            _notify_clear_secrets
            return 1
            ;;
    esac
    if [ "$dispatch_rc" -eq 0 ] && [ "$srv" != "smtp" ] && [ -f "$NOTIFY_LAST_RES" ]; then
        local _res_http
        _res_http=$(grep '^http_code=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
        case "$_res_http" in
            ""|000|2??) ;;
            *) dispatch_rc=1 ;;
        esac
    fi
    _notify_clear_secrets
    return "$dispatch_rc"
}

send_support_email_report() {
    local mode="$1"
    local custom_to="$2"
    local user_note="$3"
    load_notify_config

    local rep_file="${DEBUG_REPORT_FILE:-/tmp/wgopilot_support_report.txt}"
    if [ ! -s "$rep_file" ] && [ -f "${HELPERS_DIR}/diagnostics.sh" ]; then
        sh "${HELPERS_DIR}/diagnostics.sh" --build-report-snapshot >/dev/null 2>&1
    fi

    if ! is_smtp_engine_installed; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"SMTP_NOT_INSTALLED","message":"SMTP TLS engine (msmtp) is not installed yet. Install it first or use your local email app."}\n'
        else
            echo "❌ SMTP TLS engine (msmtp) is not installed yet."
        fi
        return 1
    fi

    local from_em="$NOTIFY_SMTP_FROM"
    local to_em="${custom_to:-wgopilot.keybot@gmail.com}"
    local smtp_pass=$(vault_get_secret "smtp_pass" 2>/dev/null)
    if [ -z "$from_em" ] || [ -z "$NOTIFY_SMTP_HOST" ] || [ -z "$smtp_pass" ]; then
        unset -v smtp_pass
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"SMTP_NOT_CONFIGURED","message":"Router SMTPS credentials are not configured in the Hardware Vault yet."}\n'
        else
            echo "❌ Router SMTPS credentials are not configured in the Hardware Vault yet."
        fi
        return 1
    fi
    unset -v smtp_pass
    [ -z "$to_em" ] && to_em="$from_em"
    if ! is_valid_email_list "$to_em"; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","code":"INVALID_EMAIL","message":"Recipient email address must be a valid email or comma-separated list of emails."}\n'
        else
            echo "❌ Recipient email address must be a valid email or comma-separated list of emails."
        fi
        return 1
    fi

    local req_file="${DEBUG_REQ_FILE:-/tmp/wgopilot_debug_req_id}"
    local req_id=""
    if [ -s "$rep_file" ]; then
        req_id=$(grep -m1 '^Support Request ID' "$rep_file" 2>/dev/null | grep -oE 'REQ-[A-Z0-9]{4}-[A-Z0-9]{4}' | head -n1)
    fi
    [ -z "$req_id" ] && [ -f "$req_file" ] && req_id=$(head -n1 "$req_file" 2>/dev/null | tr -cd 'A-Z0-9-')
    if [ -z "$req_id" ]; then
        local hex_p=$(dd if=/dev/urandom bs=4 count=1 2>/dev/null | hexdump -e '1/2 "%04X-" 1/2 "%04X"' 2>/dev/null)
        [ -z "$hex_p" ] && hex_p="4F8A-9C2E"
        req_id="REQ-${hex_p}"
        mkdir -p "$(dirname "$req_file")" 2>/dev/null
        echo "$req_id" > "$req_file" 2>/dev/null
    fi

    local board_m=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    [ -z "$board_m" ] && board_m="Router"
    local owrt_v=$(get_openwrt_version)
    local wg_v=$(get_wgopilot_version)
    local disc_mode
    disc_mode=$(get_config_value "DISCREET_MODE" "0")
    local subj="[WGOPilot Support] Request ID: ${req_id} — ${board_m} (OpenWrt ${owrt_v})"
    local banner_hdr="WGOPILOT SUPPORT DIAGNOSTIC SUBMISSION"
    local ver_label="WGOPilot Version"
    if [ "$disc_mode" = "1" ]; then
        subj="[System Gateway Support] Request ID: ${req_id} — ${board_m} (OpenWrt ${owrt_v})"
        banner_hdr="SYSTEM GATEWAY SUPPORT DIAGNOSTIC SUBMISSION"
        ver_label="Gateway Version"
    fi

    local header_block=$(printf "======================================================================\n %s\n======================================================================\n Support Request ID : %s\n Router Hardware    : %s\n Router Firmware    : %s\n %-19s: v%s\n Timestamp          : %s\n----------------------------------------------------------------------\n USER ISSUE DESCRIPTION / NOTES:\n %s\n======================================================================" \
        "$banner_hdr" "$req_id" "$board_m" "$owrt_v" "$ver_label" "$wg_v" "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date)" \
        "${user_note:-No additional user notes provided.}")

    if dispatch_smtp_mail "$to_em" "$subj" "$header_block" "$rep_file"; then
        if [ "$mode" = "--json" ]; then
            printf '{"status":"ok","req_id":"%s","to":"%s","message":"Support report (Request ID: %s) sent via encrypted SMTPS to %s!"}\n' \
                "$(jesc "$req_id")" "$(jesc "$to_em")" "$(jesc "$req_id")" "$(jesc "$to_em")"
        else
            echo "✓ Support report (Request ID: ${req_id}) sent via encrypted SMTPS to ${to_em}!"
        fi
        return 0
    else
        if [ "$mode" = "--json" ]; then
            printf '{"status":"error","req_id":"%s","message":"Failed to send support email via %s:%s. Verify SMTP host, port, and App Password in the Vault."}\n' \
                "$(jesc "$req_id")" "$(jesc "$NOTIFY_SMTP_HOST")" "$(jesc "${NOTIFY_SMTP_PORT:-465}")"
        else
            echo "❌ Failed to send support email via ${NOTIFY_SMTP_HOST}:${NOTIFY_SMTP_PORT:-465}."
        fi
        return 1
    fi
}

# ------------------------------------------------------------------------------
# Key Age Tracker / Rotation Reminder
# ------------------------------------------------------------------------------
check_key_age_alert() {
    load_notify_config
    [ "$NOTIFY_ENABLED" != "1" ] && return 0
    [ "$NOTIFY_KEY_AGE_DAYS" -le 0 ] && return 0

    local key_ts=$(get_config_value "KEY_CREATED_AT" "" 2>/dev/null | tr -dc '0-9')
    if [ -z "$key_ts" ] || [ "$key_ts" -le 0 ] 2>/dev/null; then
        local ts_file="/etc/wgopilot/vault/key_timestamp"
        [ -f "$ts_file" ] && key_ts=$(head -n1 "$ts_file" 2>/dev/null | tr -dc '0-9')
    fi
    [ -z "$key_ts" ] || [ "$key_ts" -le 0 ] 2>/dev/null && return 0

    local now_ts=$(date +%s 2>/dev/null || echo 0)
    local diff_sec=$(( now_ts - key_ts ))
    local max_sec=$(( NOTIFY_KEY_AGE_DAYS * 86400 ))

    if [ "$diff_sec" -ge "$max_sec" ]; then
        local last_alert_file="/tmp/wgopilot_key_age_alert.last"
        local last_alert=0
        [ -f "$last_alert_file" ] && last_alert=$(head -n1 "$last_alert_file" 2>/dev/null | tr -dc '0-9')
        # Only notify once every 7 days (604800 seconds)
        if [ $(( now_ts - last_alert )) -ge 604800 ]; then
            echo "$now_ts" > "$last_alert_file"
            local days_old=$(( diff_sec / 86400 ))
            send_event_notification "KEY_AGE" "Private Key (${days_old}d)" "Key age ($days_old days) exceeded rotation policy ($NOTIFY_KEY_AGE_DAYS days). Rotate via $(nav_hint keys) or Option 3->K."
        fi
    fi
}

# ------------------------------------------------------------------------------
# Interactive Configuration Wizard
# ------------------------------------------------------------------------------
notification_menu() {
    is_interactive_tty || { echo "Interactive TTY required (or pass --json/--text)." >&2; exit 2; }
    while true; do
        load_notify_config
        clear_screen
        hr
        echo "   🔔  NOTIFICATION PREFERENCES 🔔        "
        hr
        echo "📍 Cockpit > Settings > Notifications"
        echo_last_msg
        local status_str="⚪ Disabled"
        local dispatch_rc=1
    if [ "$NOTIFY_ENABLED" = "1" ]; then
            status_str="🟢 Active ($(title_case "$NOTIFY_SERVICE"))"
        fi
        echo "Status  : ${status_str}"

        local detail_str="None"
        case "$NOTIFY_SERVICE" in
            ntfy) detail_str="Topic: ${NOTIFY_NTFY_TOPIC:-None}" ;;
            discord) detail_str="Discord ($([ -n "$NOTIFY_DISCORD_WEBHOOK" ] && echo "•••••••• (Configured)" || echo "None"))" ;;
            telegram) detail_str="Chat ID: ${NOTIFY_TELEGRAM_CHAT_ID:-None}" ;;
            smtp)
                if [ -n "$NOTIFY_SMTP_FROM" ] && vault_has_secret "smtp_pass"; then
                    detail_str="SMTPS (${NOTIFY_SMTP_HOST:-unset} • Vault Encrypted)"
                else
                    detail_str="SMTPS (Not Configured)"
                fi
                ;;
            generic) detail_str="Custom Webhook" ;;
        esac
        local tab_ntfy="[○ntfy]"
        local tab_disc="[○Dsc]"
        local tab_tg="[○TG]"
        local tab_smtp="[○Mail]"
        local tab_gen="[○Hook]"
        case "$NOTIFY_SERVICE" in
            ntfy)     tab_ntfy="[●ntfy]" ;;
            discord)  tab_disc="[●Dsc]" ;;
            telegram) tab_tg="[●TG]" ;;
            smtp)     tab_smtp="[●Mail]" ;;
            generic)  tab_gen="[●Hook]" ;;
        esac
        echo "Tabs: ${tab_ntfy} ${tab_disc} ${tab_tg} ${tab_smtp} ${tab_gen}"
        echo "Channel : ${detail_str}" | cut -c1-42

        local dm_str="⚪ Disabled"
        [ "$NOTIFY_DEADMAN_ENABLED" = "1" ] && dm_str="🟢 Armed"
        local wan_lbl=$(detect_wan_iface_name 2>/dev/null | tr 'a-z' 'A-Z')
        wan_lbl=${wan_lbl:-WAN}
        echo "Dead-Man: ${dm_str}"
        echo "Throttle: ${NOTIFY_THROTTLE_MINUTES}m cooldown"
        if [ "$(get_config_value "DISCREET_MODE" "0")" != "1" ]; then
            echo "Guide   : docs/NOTIFICATIONS.md"
        fi
        hd
        echo "Actions:"
        echo "  1) 🔘 Toggle Notifications (On/Off)"
        echo "  2) 📢 Choose Channel (or press T)"
        echo "  3) ⚙️  Configure Active Channel"
        echo "  4) 💓 Dead-Man Heartbeat (Ping)"
        echo "  5) ⏱️  Anti-Spam (${NOTIFY_THROTTLE_MINUTES}m)" | cut -c1-42
        echo "  6) 📡 ${wan_lbl} Alert (${NOTIFY_WAN_DOWN_THRESHOLD_MIN}m)" | cut -c1-42
        echo "  7) 🔑 Key Age Alert (${NOTIFY_KEY_AGE_DAYS}d)" | cut -c1-42
        echo "  8) 📻 Send Comms Check (Test)"
        local rg_st="OFF"
        [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ] && rg_st="ON"
        echo "  9) 🛫 Remote Guard Alerts (${rg_st})"
        local pc_st="⚪ OFF"
        [ "${NOTIFY_PEER_CONNECT:-0}" = "1" ] && pc_st="🟢 ON"
        echo "  C) 📲 Inbound Peer Connect (${pc_st})"
        local hb_raw=$(get_config_value "NOTIFY_HEARTBEAT" "0")
        local hb_disp="off"
        case "$hb_raw" in
            daily|weekly) hb_disp="$hb_raw" ;;
            *) hb_disp="off" ;;
        esac
        echo "  H) 💓 Heartbeat Digest   : [${hb_disp}]"
        local peer_st="⚪ Off"
        [ "$PEER_NOTIFY_ENABLED" = "1" ] && peer_st="🟢 $(title_case "$PEER_NOTIFY_SERVICE")"
        echo "  P) 👥 Peer Broadcast: [${peer_st}]" | cut -c1-42
        local _has_smtp_clr=0
        if [ "$NOTIFY_SERVICE" = "smtp" ] || vault_has_secret "smtp_from" || vault_has_secret "smtp_pass"; then
            echo "  X) 🗑️  Clear Saved SMTP Vault Data"
            _has_smtp_clr=1
        fi
        echo "  T) 🔄 Switch Channel Tab"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        if [ "$_has_smtp_clr" -eq 1 ]; then
            printf "Opt [0/q, 1-9, C/H/P/X/T/J, 00, ?]: "
        else
            printf "Opt [0/q, 1-9, C/H/P/T/J, 00, ?]: "
        fi
        local n_opt=""
        if ! read_choice n_opt; then return 0; fi

        case "$n_opt" in
            \?|help)
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "notifications"
                ;;
            [tT])
                case "$NOTIFY_SERVICE" in
                    ntfy)     set_config_value "NOTIFY_SERVICE" "discord"; set_last_msg "Tab -> Discord" ;;
                    discord)  set_config_value "NOTIFY_SERVICE" "telegram"; set_last_msg "Tab -> Telegram" ;;
                    telegram) set_config_value "NOTIFY_SERVICE" "smtp"; set_last_msg "Tab -> Email (SMTPS Vault)" ;;
                    smtp)     set_config_value "NOTIFY_SERVICE" "generic"; set_last_msg "Tab -> Custom Hook" ;;
                    *)        set_config_value "NOTIFY_SERVICE" "ntfy"; set_last_msg "Tab -> ntfy.sh" ;;
                esac
                ;;
            [xX])
                clear_screen
                hr
                echo " 🗑️  CLEAR SMTP VAULT CREDENTIALS"
                hr
                echo "This permanently overwrites and deletes"
                echo "your saved email addresses and SMTP"
                echo "password from /etc/wgopilot/vault."
                hd
                echo "  1) 🗑️  Clear Credentials Only"
                echo "  2) 📦 Clear + Uninstall msmtp Package"
                echo "  0) Cancel"
                hr
                printf "Choice [0-2]: "
                local sh_c=""
                if ! read_choice sh_c; then return 0; fi
                case "$sh_c" in
                    1) shred_smtp_credentials "" "0"; pause ;;
                    2) shred_smtp_credentials "" "1"; pause ;;
                esac
                ;;
            [jJ])
                related_tools_menu notify "Notifications"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                local dispatch_rc=1
    if [ "$NOTIFY_ENABLED" = "1" ]; then
                    set_config_value "NOTIFY_ENABLED" "0"
                    set_last_msg "Push notifications disabled."
                else
                    set_config_value "NOTIFY_ENABLED" "1"
                    set_last_msg "Push notifications enabled!"
                fi
                ;;
            2)
                clear_screen
                hr
                echo "   📢  CHOOSE NOTIFICATION CHANNEL 📢     "
                hr
                echo "  1) 📢 ntfy.sh    [Free • Mobile App]"
                echo "  2) 💬 Discord    [Free • Webhook]"
                echo "  3) ✈️ Telegram   [Free • Bot API]"
                echo "  4) 📧 Email    [SMTPS • HW Vault]"
                echo "  5) 🌐 Custom     [Generic JSON Webhook]"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-5, 00]: "
                local s_sel=""
                if ! read_choice s_sel; then return 0; fi
                case "$s_sel" in
                    1) set_config_value "NOTIFY_SERVICE" "ntfy"; set_last_msg "Switched to ntfy.sh." ;;
                    2) set_config_value "NOTIFY_SERVICE" "discord"; set_last_msg "Switched to Discord." ;;
                    3) set_config_value "NOTIFY_SERVICE" "telegram"; set_last_msg "Switched to Telegram." ;;
                    4) set_config_value "NOTIFY_SERVICE" "smtp"; set_last_msg "Switched to Email (SMTPS Vault)." ;;
                    5) set_config_value "NOTIFY_SERVICE" "generic"; set_last_msg "Switched to Custom Hook." ;;
                    00) return 99 ;;
                    0|[qQ]) ;;
                esac
                ;;
            3)
                clear_screen
                hr
                echo "   ⚙️  CONFIGURE CHANNEL DETAILS ⚙️       "
                hr
                if [ "$(get_config_value "DISCREET_MODE" "0")" != "1" ]; then
                    echo "📖 Guide: docs/NOTIFICATIONS.md"
                    hd
                fi
                case "$NOTIFY_SERVICE" in
                    ntfy)
                        echo "ntfy.sh Topic (treat like a password)"
                        echo "Topic  : ${NOTIFY_NTFY_TOPIC:-None}" | cut -c1-42
                        echo "Server : ${NOTIFY_NTFY_SERVER:-https://ntfy.sh}" | cut -c1-42
                        echo "  G) Generate random secret topic"
                        echo_req_legend
                        printf "Topic/G%b [0/q cancel]: " "$(get_req_star)"
                        local top=""
                        if ! read_choice top; then return 0; fi
                        top=$(echo "$top" | tr -d '\r ')
                        if [ "$top" = "g" ] || [ "$top" = "G" ]; then
                            local _rand_hex=""
                            _rand_hex=$(dd if=/dev/urandom bs=6 count=1 2>/dev/null | md5sum 2>/dev/null | awk '{print substr($1,1,10)}')
                            [ -z "$_rand_hex" ] && _rand_hex=$(date +%s 2>/dev/null | md5sum 2>/dev/null | awk '{print substr($1,1,10)}')
                            top="wgopilot-${_rand_hex:-$(date +%s)}"
                        fi
                        if [ -n "$top" ] && [ "$top" != "0" ] && [ "$top" != "q" ] && [ "$top" != "Q" ]; then
                            if is_valid_ntfy_topic "$top"; then
                                set_config_value "NOTIFY_NTFY_TOPIC" "$top"
                                NOTIFY_NTFY_TOPIC="$top"
                                echo "✓ Topic updated: $top"
                            else
                                echo "❌ Invalid topic (3-64 A-Z/0-9/-/_)."
                            fi
                        fi
                        echo ""
                        echo "Self-hosted URL [Enter keep current]"
                        printf "Server [https://ntfy.sh]: "
                        local n_srv=""
                        if ! read_choice n_srv; then return 0; fi
                        n_srv=$(echo "$n_srv" | tr -d '\r ')
                        if [ -n "$n_srv" ] && [ "$n_srv" != "0" ] && [ "$n_srv" != "q" ] && [ "$n_srv" != "Q" ]; then
                            if is_valid_http_url "$n_srv"; then
                                set_config_value "NOTIFY_NTFY_SERVER" "$n_srv"
                                echo "✓ Server URL updated."
                            else
                                echo "❌ Invalid URL (http:// or https://)."
                            fi
                        fi
                        ;;
                    discord)
                        echo "Discord Webhook URL"
                        echo "Tip: Server Settings > Integrations >"
                        echo "     Webhooks > Copy Webhook URL"
                        echo "Current: $([ -n "$NOTIFY_DISCORD_WEBHOOK" ] && echo "•••••••• (Hidden)" || echo "None")"
                        echo_req_legend
                        printf "Enter URL%b [0/q cancel]: " "$(get_req_star)"
                        local d_url=""
                        if ! read_choice d_url; then return 0; fi
                        d_url=$(echo "$d_url" | tr -d '\r ')
                        if [ -n "$d_url" ] && [ "$d_url" != "0" ] && [ "$d_url" != "q" ] && [ "$d_url" != "Q" ]; then
                            if is_valid_discord_webhook "$d_url"; then
                                vault_set_secret "notify_discord_webhook" "$d_url"
                                set_config_value "NOTIFY_DISCORD_WEBHOOK" ""
                                echo "✓ Discord webhook saved in Vault."
                            else
                                echo "❌ Invalid Discord webhook URL."
                                echo "   Must be https://discord.com/api/..."
                            fi
                        fi
                        ;;
                    telegram)
                        echo "Telegram Bot Token (from @BotFather)"
                        echo "Tip: Send /newbot to @BotFather"
                        printf "Token [0/q cancel]: "
                        local t_tok=""
                        if ! read_choice t_tok; then return 0; fi
                        t_tok=$(echo "$t_tok" | tr -d '\r ')
                        if [ -n "$t_tok" ] && [ "$t_tok" != "0" ] && [ "$t_tok" != "q" ] && [ "$t_tok" != "Q" ]; then
                            if is_valid_telegram_token "$t_tok"; then
                                vault_set_secret "notify_telegram_bot_token" "$t_tok"
                                set_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" ""
                                echo "✓ Telegram bot token saved in Vault."
                            else
                                echo "❌ Invalid token (e.g. 123456:ABC...)."
                            fi
                        fi
                        echo ""
                        echo "Telegram Chat ID (user or group ID)"
                        echo "Tip: Message @userinfobot to get ID"
                        printf "Chat ID [0/q cancel]: "
                        local t_chat=""
                        if ! read_choice t_chat; then return 0; fi
                        t_chat=$(echo "$t_chat" | tr -d '\r ')
                        if [ -n "$t_chat" ] && [ "$t_chat" != "0" ] && [ "$t_chat" != "q" ] && [ "$t_chat" != "Q" ]; then
                            if is_valid_telegram_chat_id "$t_chat"; then
                                set_config_value "NOTIFY_TELEGRAM_CHAT_ID" "$t_chat"
                                echo "✓ Telegram Chat ID saved."
                            else
                                echo "❌ Invalid Chat ID (must be numeric, e.g. 12345678)."
                            fi
                        fi
                        ;;
                    smtp)
                        echo "🔒 HARDWARE VAULT & PRIVACY NOTICE:"
                        echo "Your email address and SMTP App Password"
                        echo "will be encrypted with AES-256-CBC inside"
                        echo "/etc/wgopilot/vault (0600 permissions)."
                        echo "You can modify or clear them at any time."
                        hd
                        if ! is_smtp_engine_installed; then
                            echo "📦 Engine: msmtp (~96 KB) not installed."
                            printf "Install msmtp now? [y/N, 0 cancel]: "
                            local inst_c=""
                            if ! read_choice inst_c; then return 0; fi
                            case "$inst_c" in
                                [yY]*) install_smtp_engine "" || { pause; continue; } ;;
                                *) echo "⏩ Cancelled."; pause; continue ;;
                            esac
                        fi
                        printf "Proceed with Vault SMTP setup? [y/N]: "
                        local v_ok=""
                        if ! read_choice v_ok; then return 0; fi
                        case "$v_ok" in
                            [yY]*) ;;
                            *) echo "⏩ Cancelled — nothing stored."; pause; continue ;;
                        esac
                        printf "SMTP Host [${NOTIFY_SMTP_HOST:-smtp.gmail.com}]: "
                        local sm_h=""
                        if ! read_choice sm_h; then return 0; fi
                        sm_h=$(echo "$sm_h" | tr -d '\r ')
                        [ -z "$sm_h" ] && sm_h="${NOTIFY_SMTP_HOST:-smtp.gmail.com}"
                        printf "SMTP Port [${NOTIFY_SMTP_PORT:-465}]: "
                        local sm_p=""
                        if ! read_choice sm_p; then return 0; fi
                        sm_p=$(echo "$sm_p" | tr -dc '0-9')
                        [ -z "$sm_p" ] && sm_p="${NOTIFY_SMTP_PORT:-465}"
                        local sm_sec="smtps"
                        [ "$sm_p" = "587" ] && sm_sec="starttls"
                        printf "Sender Email (From) [0 cancel]: "
                        local sm_from=""
                        if ! read_choice sm_from; then return 0; fi
                        sm_from=$(echo "$sm_from" | tr -d '\r ')
                        if [ "$sm_from" = "0" ] || [ "$sm_from" = "q" ]; then
                            echo "⏩ Cancelled."; pause; continue
                        fi
                        if [ -n "$sm_from" ]; then
                            if ! is_valid_email_addr "$sm_from"; then
                                echo "❌ Invalid email address format. Enter a valid address (e.g. pilot@example.com)."; pause; continue
                            fi
                            vault_set_secret "smtp_from" "$sm_from"
                        fi
                        printf "Recipient Email(s) [comma-sep, Enter=From]: "
                        local sm_to=""
                        if ! read_choice sm_to; then return 0; fi
                        sm_to=$(echo "$sm_to" | tr -d '\r ')
                        if [ -n "$sm_to" ]; then
                            if ! is_valid_email_list "$sm_to"; then
                                echo "❌ Invalid email format (must be valid email or comma-separated list)."; pause; continue
                            fi
                            vault_set_secret "smtp_to" "$sm_to"
                        elif [ -n "$sm_from" ]; then
                            vault_set_secret "smtp_to" "$sm_from"
                        fi
                        printf "SMTP Login [Enter=From]: "
                        local sm_usr=""
                        if ! read_choice sm_usr; then return 0; fi
                        sm_usr=$(echo "$sm_usr" | tr -d '\r ')
                        if [ -n "$sm_usr" ] && [ "$sm_usr" != "0" ]; then
                            vault_set_secret "smtp_user" "$sm_usr"
                        elif [ -n "$sm_from" ]; then
                            vault_set_secret "smtp_user" "$sm_from"
                        fi
                        local sm_pw=""
                        if ! sm_pw=$(read_masked_input "SMTP App Password [0 cancel]: "); then return 0; fi
                        sm_pw=$(echo "$sm_pw" | tr -d '\r\n')
                        if [ -n "$sm_pw" ] && [ "$sm_pw" != "0" ]; then
                            vault_set_secret "smtp_pass" "$sm_pw"
                        fi
                        unset -v sm_pw
                        set_config_value "NOTIFY_SMTP_HOST" "$sm_h"
                        set_config_value "NOTIFY_SMTP_PORT" "$sm_p"
                        set_config_value "NOTIFY_SMTP_SECURITY" "$sm_sec"
                        echo "✓ Encrypted SMTPS settings saved in Vault."
                        ;;
                    generic)
                        echo "Custom JSON Webhook Endpoint URL"
                        printf "Enter URL [0/q cancel]: "
                        local g_url=""
                        if ! read_choice g_url; then return 0; fi
                        g_url=$(echo "$g_url" | tr -d '\r ')
                        if [ -n "$g_url" ] && [ "$g_url" != "0" ] && [ "$g_url" != "q" ] && [ "$g_url" != "Q" ]; then
                            if is_valid_http_url "$g_url"; then
                                set_config_value "NOTIFY_GENERIC_URL" "$g_url"
                                echo "✓ Webhook URL saved."
                            else
                                echo "❌ Invalid URL (must start with http:// or https://)."
                            fi
                        fi
                        ;;
                esac
                pause
                ;;
            4)
                clear_screen
                hr
                echo "   💓  HEARTBEAT / DEAD-MAN SWITCH 💓     "
                hr
                echo "Alerts if home power or WAN drops dead."
                echo "Works with Healthchecks.io, Uptime Kuma,"
                echo "Cronitor, or any generic ping URL."
                hd
                echo "Current URL: ${NOTIFY_DEADMAN_URL:-None}"
                echo "Status     : ${dm_str}"
                hr
                echo "  1) 🔘 Toggle Dead-Man Heartbeat"
                echo "  2) ✏️  Set Heartbeat Ping URL"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-2, 00]: "
                local dm_opt=""
                if ! read_choice dm_opt; then return 0; fi
                case "$dm_opt" in
                    1)
                        if [ "$NOTIFY_DEADMAN_ENABLED" = "1" ]; then
                            set_config_value "NOTIFY_DEADMAN_ENABLED" "0"
                            set_last_msg "Heartbeat disabled."
                        else
                            set_config_value "NOTIFY_DEADMAN_ENABLED" "1"
                            set_last_msg "Heartbeat armed!"
                        fi
                        ;;
                    2)
                        printf "Enter Ping URL [0/q cancel]: "
                        local p_url=""
                        if ! read_choice p_url; then return 0; fi
                        p_url=$(echo "$p_url" | tr -d '\r ')
                        if [ -n "$p_url" ] && [ "$p_url" != "0" ] && [ "$p_url" != "q" ] && [ "$p_url" != "Q" ]; then
                            if is_valid_http_url "$p_url"; then
                                set_config_value "NOTIFY_DEADMAN_URL" "$p_url"
                                echo "✓ Heartbeat ping URL saved."
                            else
                                echo "❌ Invalid URL (must start with http:// or https://)."
                            fi
                            pause
                        fi
                        ;;
                    00) return 99 ;;
                esac
                ;;
            5)
                printf "Anti-Spam Cooldown (5-120m) [0 cancel]: "
                local cd_val=""
                if ! read_choice cd_val; then return 0; fi
                cd_val=$(echo "$cd_val" | tr -d '\r ')
                if [ -n "$cd_val" ] && [ "$cd_val" != "0" ]; then
                    if echo "$cd_val" | grep -qE '^[0-9]+$' && [ "$cd_val" -ge 5 ] && [ "$cd_val" -le 120 ]; then
                        set_config_value "NOTIFY_THROTTLE_MINUTES" "$cd_val"
                        set_last_msg "Throttle cooldown set to ${cd_val}m."
                    else
                        set_last_msg "Invalid cooldown (5-120m)."
                    fi
                fi
                ;;
            6)
                printf "${wan_lbl} Outage Alert (2-60m) [0 cancel]: "
                local w_val=""
                if ! read_choice w_val; then return 0; fi
                w_val=$(echo "$w_val" | tr -d '\r ')
                if [ -n "$w_val" ] && [ "$w_val" != "0" ]; then
                    if echo "$w_val" | grep -qE '^[0-9]+$' && [ "$w_val" -ge 2 ] && [ "$w_val" -le 60 ]; then
                        set_config_value "NOTIFY_WAN_DOWN_THRESHOLD_MIN" "$w_val"
                        set_last_msg "${wan_lbl} outage limit set to ${w_val}m."
                    else
                        set_last_msg "Invalid threshold (2-60m)."
                    fi
                fi
                ;;
            7)
                printf "Private Key Alert (0/15-365d) [0 off]: "
                local k_val=""
                if ! read_choice k_val; then return 0; fi
                k_val=$(echo "$k_val" | tr -d '\r ')
                if [ -n "$k_val" ]; then
                    if [ "$k_val" = "0" ] || { echo "$k_val" | grep -qE '^[0-9]+$' && [ "$k_val" -ge 15 ] && [ "$k_val" -le 365 ]; }; then
                        set_config_value "NOTIFY_KEY_AGE_DAYS" "$k_val"
                        set_last_msg "Private key alert set to ${k_val}d."
                    else
                        set_last_msg "Invalid key age (0=off, 15-365d)."
                    fi
                fi
                ;;
            8)
                echo ""
                echo "📻 Dispatching Live Comms Check..."
                if [ "$NOTIFY_ENABLED" != "1" ]; then
                    echo "⚠️ Notifications currently OFF."
                    echo "Sending one-time forced comms check..."
                    NOTIFY_ENABLED="1"
                fi
                rm -f "$NOTIFY_LAST_RES" 2>/dev/null
                if send_event_notification "TEST" "Cockpit Comms Check" "Manual verification from Notification Preferences"; then
                    echo "✓ Comms check sent via ${NOTIFY_SERVICE}."
                else
                    local _n_rc="" _n_http=""
                    if [ -f "$NOTIFY_LAST_RES" ]; then
                        _n_rc=$(grep '^rc=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
                        _n_http=$(grep '^http_code=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
                    fi
                    echo "❌ Comms check FAILED (${NOTIFY_SERVICE})."
                    if [ -n "$_n_http" ] && [ "$_n_http" != "000" ]; then
                        echo "   HTTP status: ${_n_http}"
                    elif [ -n "$_n_rc" ] && [ "$_n_rc" != "0" ]; then
                        echo "   Transfer error (rc=${_n_rc})."
                    else
                        echo "   Verify channel config (Opt 3)."
                    fi
                fi
                pause
                ;;
            9)
                if [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ]; then
                    set_config_value "REMOTE_GUARD_ENABLED" "0"
                    [ -f "${HELPERS_DIR}/server_manager.sh" ] && sh "${HELPERS_DIR}/server_manager.sh" --save-remote-guard 0 >/dev/null 2>&1
                    set_last_msg "Remote Guard (Away Mode) OFF."
                else
                    set_config_value "REMOTE_GUARD_ENABLED" "1"
                    [ -f "${HELPERS_DIR}/server_manager.sh" ] && sh "${HELPERS_DIR}/server_manager.sh" --save-remote-guard 1 >/dev/null 2>&1
                    set_last_msg "Remote Guard (Away Mode) ON!"
                fi
                ;;
            [cC])
                if [ "${NOTIFY_PEER_CONNECT:-0}" = "1" ]; then
                    set_config_value "NOTIFY_PEER_CONNECT" "0"
                    set_last_msg "Inbound Peer Connect Alerts OFF."
                else
                    set_config_value "NOTIFY_PEER_CONNECT" "1"
                    set_last_msg "Inbound Peer Connect Alerts ON!"
                fi
                ;;
            [hH])
                clear_screen
                hr
                echo "   💓  HEARTBEAT DIGEST SCHEDULE 💓       "
                hr
                echo "Current: ${hb_disp}"
                echo "Sends periodic VPN health summary alerts."
                hd
                echo "  1) ⚪ Off (Disabled)"
                echo "  2) 📅 Daily Digest"
                echo "  3) 🗓️  Weekly Digest"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-3, 00]: "
                local hb_sel="" hb_next=""
                if ! read_choice hb_sel; then return 0; fi
                case "$hb_sel" in
                    00) return 99 ;;
                    1) hb_next="off" ;;
                    2) hb_next="daily" ;;
                    3) hb_next="weekly" ;;
                esac
                if [ -n "$hb_next" ]; then
                    local hb_out hb_msg
                    hb_out=$("${HELPERS_DIR}/settings_api.sh" --set NOTIFY_HEARTBEAT "$hb_next" 2>/dev/null)
                    hb_msg=$(printf '%s\n' "$hb_out" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')
                    if printf '%s\n' "$hb_out" | grep -q '"status":"ok"'; then
                        set_last_msg "${hb_msg:-Heartbeat digest set to ${hb_next}.}"
                    else
                        set_last_msg "${hb_msg:-Failed to update heartbeat digest.}"
                    fi
                fi
                ;;
            [pP])
                peer_broadcast_menu
                [ $? -eq 99 ] && return 99
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Server User / Peer Broadcast Interactive Menu
# ------------------------------------------------------------------------------
peer_broadcast_menu() {
    while true; do
        load_notify_config
        clear_screen
        hr
        echo "   👥  SERVER USER BROADCAST 👥          "
        hr
        echo "Separate channel for other people sharing"
        echo "your Inbound VPN Server. Leave OFF if"
        echo "only you connect remotely (your primary"
        echo "channel already gets Away Mode alerts)."
        hd
        local p_st="⚪ Off"
        [ "$PEER_NOTIFY_ENABLED" = "1" ] && p_st="🟢 Active ($(title_case "$PEER_NOTIFY_SERVICE"))"
        echo "Broadcast : ${p_st}"
        echo "Channel   : $(title_case "$PEER_NOTIFY_SERVICE")"
        case "$PEER_NOTIFY_SERVICE" in
            ntfy) echo "Topic     : ${PEER_NOTIFY_NTFY_TOPIC:-None}" ;;
            discord) echo "Webhook   : $([ -n "$PEER_NOTIFY_DISCORD_WEBHOOK" ] && echo "•••••••• (Configured)" || echo "None")" ;;
            telegram) echo "Chat ID   : ${PEER_NOTIFY_TELEGRAM_CHAT_ID:-None}" ;;
            smtp) echo "To        : ${PEER_NOTIFY_SMTP_TO:-None}" ;;
            generic) echo "Endpoint  : ${PEER_NOTIFY_GENERIC_URL:-None}" ;;
        esac
        local p_dm="⚪ Disabled"
        [ "$PEER_DEADMAN_ENABLED" = "1" ] && p_dm="🟢 Armed"
        echo "Dead-Man  : ${p_dm}"
        hr
        echo "  1) 🔘 Toggle Broadcast Channel"
        echo "  2) 📢 Select Broadcast Service"
        echo "  3) ⚙️  Configure Channel Details"
        echo "  4) 💓 Peer Dead-Man's Switch"
        echo "  5) 📻 Send Test Peer Broadcast"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-5, 00]: "
        local p_opt=""
        if ! read_choice p_opt; then return 0; fi
        case "$p_opt" in
            00) return 99 ;;
            1)
                if [ "$PEER_NOTIFY_ENABLED" = "1" ]; then
                    set_config_value "PEER_NOTIFY_ENABLED" "0"
                    set_last_msg "Server broadcast disabled."
                else
                    set_config_value "PEER_NOTIFY_ENABLED" "1"
                    set_last_msg "Server broadcast armed!"
                fi
                ;;
            2)
                clear_screen
                hr
                echo "   📢  CHOOSE BROADCAST SERVICE 📢       "
                hr
                echo "  1) 📢 ntfy.sh    [Public / Shared Topic]"
                echo "  2) 💬 Discord    [User / Announcements]"
                echo "  3) ✈️ Telegram   [Group / Channel]"
                echo "  4) 📧 Email      [Multi-User / SMTPS]"
                echo "  5) 🌐 Custom     [JSON Webhook]"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-5, 00]: "
                local ps_sel=""
                if ! read_choice ps_sel; then return 0; fi
                case "$ps_sel" in
                    00) return 99 ;;
                    1) set_config_value "PEER_NOTIFY_SERVICE" "ntfy" ;;
                    2) set_config_value "PEER_NOTIFY_SERVICE" "discord" ;;
                    3) set_config_value "PEER_NOTIFY_SERVICE" "telegram" ;;
                    4) set_config_value "PEER_NOTIFY_SERVICE" "smtp" ;;
                    5) set_config_value "PEER_NOTIFY_SERVICE" "generic" ;;
                esac
                ;;
            3)
                clear_screen
                hr
                echo "   ⚙️  CONFIGURE BROADCAST CHANNEL ⚙️    "
                hr
                case "$PEER_NOTIFY_SERVICE" in
                    ntfy)
                        echo "ntfy.sh Topic for Inbound Users"
                        echo "Current: ${PEER_NOTIFY_NTFY_TOPIC:-None}"
                        printf "Enter topic [0 cancel]: "
                        local pt=""
                        if ! read_choice pt; then return 0; fi
                        pt=$(echo "$pt" | tr -d '\r ')
                        if [ -n "$pt" ] && [ "$pt" != "0" ] && [ "$pt" != "q" ]; then
                            if is_valid_ntfy_topic "$pt"; then
                                set_config_value "PEER_NOTIFY_NTFY_TOPIC" "$pt"
                                echo "✓ User topic saved."
                            else
                                echo "❌ Invalid topic."
                            fi
                            pause
                        fi
                        ;;
                    discord)
                        echo "Discord Webhook (Announcements Channel)"
                        printf "Enter URL [0 cancel]: "
                        local pd=""
                        if ! read_choice pd; then return 0; fi
                        pd=$(echo "$pd" | tr -d '\r ')
                        if [ -n "$pd" ] && [ "$pd" != "0" ] && [ "$pd" != "q" ]; then
                            if is_valid_discord_webhook "$pd"; then
                                vault_set_secret "peer_notify_discord_webhook" "$pd"
                                set_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" ""
                                echo "✓ Discord webhook saved in Vault."
                            else
                                echo "❌ Invalid Discord webhook URL."
                            fi
                            pause
                        fi
                        ;;
                    telegram)
                        echo "Telegram Bot Token & Chat/Group ID"
                        printf "Bot Token [0 cancel]: "
                        local ptok=""
                        if ! read_choice ptok; then return 0; fi
                        ptok=$(echo "$ptok" | tr -d '\r ')
                        if [ -n "$ptok" ] && [ "$ptok" != "0" ] && [ "$ptok" != "q" ]; then
                            if is_valid_telegram_token "$ptok"; then
                                vault_set_secret "peer_notify_telegram_bot_token" "$ptok"
                                set_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ""
                                echo "✓ Bot token saved in Vault."
                            fi
                        fi
                        printf "Chat/Group ID [0 cancel]: "
                        local pcid=""
                        if ! read_choice pcid; then return 0; fi
                        pcid=$(echo "$pcid" | tr -d '\r ')
                        if [ -n "$pcid" ] && [ "$pcid" != "0" ] && [ "$pcid" != "q" ]; then
                            if is_valid_telegram_chat_id "$pcid"; then
                                set_config_value "PEER_NOTIFY_TELEGRAM_CHAT_ID" "$pcid"
                                echo "✓ Chat ID saved."
                            fi
                        fi
                        pause
                        ;;
                    smtp)
                        echo "Server User Recipient Emails"
                        echo "Enter comma-separated emails for all users"
                        printf "Recipients [0 cancel]: "
                        local pto=""
                        if ! read_choice pto; then return 0; fi
                        pto=$(echo "$pto" | tr -d '\r ')
                        if [ -n "$pto" ] && [ "$pto" != "0" ] && [ "$pto" != "q" ]; then
                            if is_valid_email_list "$pto"; then
                                vault_set_secret "peer_smtp_to" "$pto"
                                echo "✓ User recipient list saved in Vault."
                            else
                                echo "❌ Invalid email list."
                            fi
                            pause
                        fi
                        ;;
                    generic)
                        echo "Custom JSON Webhook Endpoint"
                        printf "Enter URL [0 cancel]: "
                        local pg=""
                        if ! read_choice pg; then return 0; fi
                        pg=$(echo "$pg" | tr -d '\r ')
                        if [ -n "$pg" ] && [ "$pg" != "0" ] && [ "$pg" != "q" ]; then
                            if is_valid_http_url "$pg"; then
                                set_config_value "PEER_NOTIFY_GENERIC_URL" "$pg"
                                echo "✓ Webhook URL saved."
                            else
                                echo "❌ Invalid URL."
                            fi
                            pause
                        fi
                        ;;
                esac
                ;;
            4)
                clear_screen
                hr
                echo "   💓  PEER DEAD-MAN'S SWITCH 💓          "
                hr
                echo "Pings an external monitor for inbound"
                echo "peers/clients (e.g. statuspage/cronitor)."
                hd
                echo "URL   : ${PEER_DEADMAN_URL:-None}"
                echo "Status: ${p_dm}"
                hr
                echo "  1) 🔘 Toggle Peer Dead-Man Heartbeat"
                echo "  2) ✏️  Set Ping URL"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-2, 00]: "
                local pdm_opt=""
                if ! read_choice pdm_opt; then return 0; fi
                case "$pdm_opt" in
                    00) return 99 ;;
                    1)
                        if [ "$PEER_DEADMAN_ENABLED" = "1" ]; then
                            set_config_value "PEER_DEADMAN_ENABLED" "0"
                            set_last_msg "Peer dead-man disabled."
                        else
                            set_config_value "PEER_DEADMAN_ENABLED" "1"
                            set_last_msg "Peer dead-man armed!"
                        fi
                        ;;
                    2)
                        printf "Enter Ping URL [0 cancel]: "
                        local pu=""
                        if ! read_choice pu; then return 0; fi
                        pu=$(echo "$pu" | tr -d '\r ')
                        if [ -n "$pu" ] && [ "$pu" != "0" ] && [ "$pu" != "q" ]; then
                            if is_valid_http_url "$pu"; then
                                set_config_value "PEER_DEADMAN_URL" "$pu"
                                echo "✓ Peer ping URL saved."
                            else
                                echo "❌ Invalid URL."
                            fi
                            pause
                        fi
                        ;;
                esac
                ;;
            5)
                echo ""
                echo "📻 Dispatching Live Peer Test Broadcast..."
                if [ "$PEER_NOTIFY_ENABLED" != "1" ]; then
                    echo "⚠️ Server Broadcast currently OFF."
                    echo "Sending one-time forced test..."
                fi
                if send_peer_broadcast "PEER_TEST" "CLI Test" "Manual verification from Server Broadcast menu"; then
                    echo "✓ Test broadcast sent successfully via $PEER_NOTIFY_SERVICE."
                else
                    echo "❌ Failed to send test broadcast via $PEER_NOTIFY_SERVICE."
                fi
                pause
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

format_notify_probe_error() {
    local srv="$1"
    local kind="${2:-notification}"
    local rc=1 http_code="000" err_msg="" cur_yr=""
    if [ -f "$NOTIFY_LAST_RES" ]; then
        rc=$(grep '^rc=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
        http_code=$(grep '^http_code=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
    fi
    rc=${rc:-1}
    http_code=${http_code:-000}
    if [ "$rc" -eq 6 ]; then
        err_msg="DNS lookup failed: Could not resolve hostname for ${srv}. Check router DNS or internet connection."
    elif [ "$rc" -eq 7 ] || [ "$rc" -eq 28 ]; then
        err_msg="Connection timed out (no route to host or server down). Verify WAN connectivity and firewall rules."
    elif [ "$rc" -eq 35 ] || [ "$rc" -eq 60 ]; then
        cur_yr=$(date +%Y 2>/dev/null || echo 1970)
        err_msg="TLS/SSL certificate error or router clock skew (year=${cur_yr}). Ensure router clock is synchronized and ca-certificates is installed."
    elif [ "$http_code" = "401" ] || [ "$http_code" = "403" ]; then
        err_msg="Authentication failed (HTTP ${http_code}): Invalid Bot Token, Webhook key, or unauthorized access for ${srv}."
    elif [ "$http_code" = "404" ]; then
        err_msg="Resource not found (HTTP 404): Invalid topic, channel ID, or webhook URL for ${srv}."
    elif [ "$http_code" != "000" ] && [ "$http_code" != "200" ] && [ "$http_code" != "204" ]; then
        err_msg="Server rejected notification request (HTTP ${http_code}). Check ${srv} channel configuration."
    else
        err_msg="Failed to dispatch ${kind} via ${srv}. Verify credentials and internet connection."
    fi
    printf '{"status":"error","message":"%s","curl_rc":%d,"http_code":"%s"}\n' "$(jesc "$err_msg")" "$rc" "$http_code"
}

# ------------------------------------------------------------------------------
# Command-Line Dispatch Routing
# ------------------------------------------------------------------------------
[ "${WGOPILOT_SOURCE_ONLY:-0}" = "1" ] && return 0 2>/dev/null
case "$1" in
    --dispatch|--send|--event|event)
        shift
        load_notify_config
        send_event_notification "$1" "$2" "$3"
        exit $?
        ;;
    --deadman-ping)
        send_deadman_ping
        exit $?
        ;;
    --check-key-age)
        check_key_age_alert
        exit $?
        ;;
    --install-smtp|--install-smtp-json)
        install_smtp_engine "$([ "$1" = "--install-smtp-json" ] && echo "--json" || echo "")"
        exit $?
        ;;
    --shred-smtp|--shred-smtp-json)
        shred_smtp_credentials "$([ "$1" = "--shred-smtp-json" ] && echo "--json" || echo "")" "${2:-0}"
        exit $?
        ;;
    --send-support-email|--send-support-email-json)
        send_support_email_report "$([ "$1" = "--send-support-email-json" ] && echo "--json" || echo "")" "$2" "$3"
        exit $?
        ;;
    --json)
        load_notify_config --fast-mask
        rg_en_val="${REMOTE_GUARD_ENABLED:-0}"
        smtp_inst=false
        smtp_bin="none"
        if command -v msmtp >/dev/null 2>&1; then
            smtp_inst=true
            smtp_bin="msmtp"
        elif command -v curl >/dev/null 2>&1 && curl -V 2>/dev/null | grep -qiE '\bsmtps\b'; then
            smtp_inst=true
            smtp_bin="curl"
        fi
        smtp_pw_set=false
        vault_has_secret "smtp_pass" && smtp_pw_set=true
        smtp_cfg=false
        [ "$smtp_pw_set" = "true" ] && [ -n "$NOTIFY_SMTP_FROM" ] && [ -n "$NOTIFY_SMTP_HOST" ] && smtp_cfg=true
        _mask_url_secret() {
            _mu="$1"
            [ -z "$_mu" ] && return 0
            printf '%s' "$_mu" | awk '{
                u = $0
                if (match(u, /^https?:\/\/[^\/?#]+/)) {
                    print substr(u, 1, RLENGTH) "/••••"
                } else {
                    print "••••"
                }
            }'
        }
        disc_mask=""
        [ -n "$NOTIFY_DISCORD_WEBHOOK" ] && disc_mask="••••••••"
        tg_mask=""
        [ -n "$NOTIFY_TELEGRAM_BOT_TOKEN" ] && tg_mask="••••••••"
        gen_mask=""; gen_set=false
        [ -n "$NOTIFY_GENERIC_URL" ] && { gen_mask=$(_mask_url_secret "$NOTIFY_GENERIC_URL"); gen_set=true; }
        dm_mask=""; dm_set=false
        [ -n "$NOTIFY_DEADMAN_URL" ] && { dm_mask=$(_mask_url_secret "$NOTIFY_DEADMAN_URL"); dm_set=true; }
        peer_disc_mask=""
        [ -n "$PEER_NOTIFY_DISCORD_WEBHOOK" ] && peer_disc_mask="••••••••"
        peer_tg_mask=""
        [ -n "$PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ] && peer_tg_mask="••••••••"
        peer_gen_mask=""; peer_gen_set=false
        [ -n "$PEER_NOTIFY_GENERIC_URL" ] && { peer_gen_mask=$(_mask_url_secret "$PEER_NOTIFY_GENERIC_URL"); peer_gen_set=true; }
        peer_dm_mask=""; peer_dm_set=false
        [ -n "$PEER_DEADMAN_URL" ] && { peer_dm_mask=$(_mask_url_secret "$PEER_DEADMAN_URL"); peer_dm_set=true; }
        hb_val=$(get_config_value "NOTIFY_HEARTBEAT" "0")
        [ -z "$hb_val" ] && hb_val="0"
        en_num=$(printf '%s' "${NOTIFY_ENABLED:-0}" | tr -dc '0-9'); [ "$en_num" = "1" ] || en_num="0"
        dm_num=$(printf '%s' "${NOTIFY_DEADMAN_ENABLED:-0}" | tr -dc '0-9'); [ "$dm_num" = "1" ] || dm_num="0"
        th_num=$(printf '%s' "${NOTIFY_THROTTLE_MINUTES:-30}" | tr -dc '0-9'); [ -n "$th_num" ] || th_num="30"
        wd_num=$(printf '%s' "${NOTIFY_WAN_DOWN_THRESHOLD_MIN:-10}" | tr -dc '0-9'); [ -n "$wd_num" ] || wd_num="10"
        ka_num=$(printf '%s' "${NOTIFY_KEY_AGE_DAYS:-60}" | tr -dc '0-9'); [ -n "$ka_num" ] || ka_num="60"
        rg_num=$(printf '%s' "${rg_en_val:-0}" | tr -dc '0-9'); [ "$rg_num" = "1" ] || rg_num="0"
        pe_num=$(printf '%s' "${PEER_NOTIFY_ENABLED:-0}" | tr -dc '0-9'); [ "$pe_num" = "1" ] || pe_num="0"
        pd_num=$(printf '%s' "${PEER_DEADMAN_ENABLED:-0}" | tr -dc '0-9'); [ "$pd_num" = "1" ] || pd_num="0"
        pc_bool=$([ "${NOTIFY_PEER_CONNECT:-0}" = "1" ] && echo true || echo false)
        printf '{"status":"ok","enabled":%s,"service":"%s","ntfy_topic":"%s","ntfy_server":"%s","discord_webhook":"%s","telegram_bot_token":"%s","telegram_chat_id":"%s","generic_url":"%s","generic_url_set":%s,"smtp_installed":%s,"smtp_engine_installed":%s,"smtp_engine_bin":"%s","smtp_configured":%s,"smtp_host":"%s","smtp_port":"%s","smtp_security":"%s","smtp_from":"%s","smtp_to":"%s","smtp_user":"%s","smtp_pass_set":%s,"deadman_enabled":%s,"deadman_url":"%s","deadman_url_set":%s,"throttle_minutes":%s,"wan_down_threshold_min":%s,"key_age_days":%s,"notify_heartbeat":"%s","remote_guard_enabled":%s,"notify_peer_connect":%s,"peer_connect":%s,"peer_enabled":%s,"peer_service":"%s","peer_ntfy_topic":"%s","peer_ntfy_server":"%s","peer_discord_webhook":"%s","peer_telegram_bot_token":"%s","peer_telegram_chat_id":"%s","peer_generic_url":"%s","peer_generic_url_set":%s,"peer_smtp_to":"%s","peer_deadman_enabled":%s,"peer_deadman_url":"%s","peer_deadman_url_set":%s}\n' \
            "$en_num" \
            "$(jesc "${NOTIFY_SERVICE:-ntfy}")" \
            "$(jesc "${NOTIFY_NTFY_TOPIC:-}")" \
            "$(jesc "${NOTIFY_NTFY_SERVER:-https://ntfy.sh}")" \
            "$(jesc "$disc_mask")" \
            "$(jesc "$tg_mask")" \
            "$(jesc "${NOTIFY_TELEGRAM_CHAT_ID:-}")" \
            "$(jesc "$gen_mask")" \
            "$gen_set" \
            "$smtp_inst" \
            "$smtp_inst" \
            "$(jesc "$smtp_bin")" \
            "$smtp_cfg" \
            "$(jesc "${NOTIFY_SMTP_HOST:-}")" \
            "$(jesc "${NOTIFY_SMTP_PORT:-465}")" \
            "$(jesc "${NOTIFY_SMTP_SECURITY:-smtps}")" \
            "$(jesc "${NOTIFY_SMTP_FROM:-}")" \
            "$(jesc "${NOTIFY_SMTP_TO:-}")" \
            "$(jesc "${NOTIFY_SMTP_USER:-}")" \
            "$smtp_pw_set" \
            "$dm_num" \
            "$(jesc "$dm_mask")" \
            "$dm_set" \
            "$th_num" \
            "$wd_num" \
            "$ka_num" \
            "$(jesc "$hb_val")" \
            "$rg_num" \
            "$pc_bool" \
            "$pc_bool" \
            "$pe_num" \
            "$(jesc "${PEER_NOTIFY_SERVICE:-ntfy}")" \
            "$(jesc "${PEER_NOTIFY_NTFY_TOPIC:-}")" \
            "$(jesc "${PEER_NOTIFY_NTFY_SERVER:-https://ntfy.sh}")" \
            "$(jesc "$peer_disc_mask")" \
            "$(jesc "$peer_tg_mask")" \
            "$(jesc "${PEER_NOTIFY_TELEGRAM_CHAT_ID:-}")" \
            "$(jesc "$peer_gen_mask")" \
            "$peer_gen_set" \
            "$(jesc "${PEER_NOTIFY_SMTP_TO:-}")" \
            "$pd_num" \
            "$(jesc "$peer_dm_mask")" \
            "$peer_dm_set"
        exit 0
        ;;
    --save)
        shift
        if ! acquire_file_lock "notify_conf" 5; then
            echo '{"status":"error","message":"Another process is updating notification settings. Please retry."}'
            exit 1
        fi
        while [ $# -ge 2 ]; do
            case "$1" in
                --peer-connect|--notify-peer-connect)
                    k="NOTIFY_PEER_CONNECT"
                    ;;
                *)
                    k=$(printf '%s' "$1" | tr -cd 'A-Z0-9_')
                    [ "$k" = "NOTIFY_THROTTLE" ] && k="NOTIFY_THROTTLE_MINUTES"
                    ;;
            esac
            v=$(printf '%s' "$2" | tr -d '\r\n')
            if [ "$v" = "@env" ] && [ -n "${WGOPILOT_SECRET_PAYLOAD:-}" ]; then
                v="$WGOPILOT_SECRET_PAYLOAD"
                unset -v WGOPILOT_SECRET_PAYLOAD
            else
                case "$v" in
                    @env:WGOPILOT_SEC_*)
                        env_var_name=$(printf '%s' "${v#@env:}" | tr -cd 'A-Z0-9_')
                        case "$env_var_name" in
                            WGOPILOT_SEC_[A-Z0-9_]*)
                                eval "v=\${${env_var_name}:-}"
                                eval "unset -v ${env_var_name}"
                                v=$(printf '%s' "$v" | tr -d '\r\n')
                                ;;
                        esac
                        ;;
                esac
            fi
            if [ -n "$k" ]; then
                case "$k" in
                    NOTIFY_NTFY_TOPIC|PEER_NOTIFY_NTFY_TOPIC)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && ! is_valid_ntfy_topic "$v"; then
                            echo '{"status":"error","message":"ntfy.sh Topic Name must be 3-64 letters, numbers, dashes, or underscores."}'
                            exit 1
                        fi
                        ;;
                    NOTIFY_NTFY_SERVER|PEER_NOTIFY_NTFY_SERVER)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && ! is_valid_http_url "$v"; then
                            printf '{"status":"error","message":"%s must be a valid http:// or https:// URL."}\n' "$k"
                            exit 1
                        fi
                        ;;
                    NOTIFY_GENERIC_URL|NOTIFY_DEADMAN_URL|PEER_NOTIFY_GENERIC_URL|PEER_DEADMAN_URL)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        case "$v" in
                            *"••••"*)
                                unset -v v
                                shift 2
                                continue
                                ;;
                        esac
                        if [ -n "$v" ] && ! is_valid_http_url "$v"; then
                            printf '{"status":"error","message":"%s must be a valid http:// or https:// URL."}\n' "$k"
                            exit 1
                        fi
                        ;;
                    NOTIFY_DISCORD_WEBHOOK)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            if ! is_valid_discord_webhook "$v"; then
                                unset -v v
                                echo '{"status":"error","message":"Discord Webhook URL must start with https://discord.com/api/webhooks/..."}'
                                exit 1
                            fi
                            vault_set_secret "notify_discord_webhook" "$v"
                            set_config_value "NOTIFY_DISCORD_WEBHOOK" ""
                        elif [ -z "$v" ]; then
                            vault_delete_secret "notify_discord_webhook" 2>/dev/null
                            set_config_value "NOTIFY_DISCORD_WEBHOOK" ""
                        fi
                        unset -v v
                        shift 2
                        continue
                        ;;
                    PEER_NOTIFY_DISCORD_WEBHOOK)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            if ! is_valid_discord_webhook "$v"; then
                                unset -v v
                                echo '{"status":"error","message":"Discord Webhook URL must start with https://discord.com/api/webhooks/..."}'
                                exit 1
                            fi
                            vault_set_secret "peer_notify_discord_webhook" "$v"
                            set_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" ""
                        elif [ -z "$v" ]; then
                            vault_delete_secret "peer_notify_discord_webhook" 2>/dev/null
                            set_config_value "PEER_NOTIFY_DISCORD_WEBHOOK" ""
                        fi
                        unset -v v
                        shift 2
                        continue
                        ;;
                    NOTIFY_TELEGRAM_BOT_TOKEN)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            if ! is_valid_telegram_token "$v"; then
                                unset -v v
                                echo '{"status":"error","message":"Telegram Bot Token must match 123456789:ABCdef..."}'
                                exit 1
                            fi
                            vault_set_secret "notify_telegram_bot_token" "$v"
                            set_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" ""
                        elif [ -z "$v" ]; then
                            vault_delete_secret "notify_telegram_bot_token" 2>/dev/null
                            set_config_value "NOTIFY_TELEGRAM_BOT_TOKEN" ""
                        fi
                        unset -v v
                        shift 2
                        continue
                        ;;
                    PEER_NOTIFY_TELEGRAM_BOT_TOKEN)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            if ! is_valid_telegram_token "$v"; then
                                unset -v v
                                echo '{"status":"error","message":"Telegram Bot Token must match 123456789:ABCdef..."}'
                                exit 1
                            fi
                            vault_set_secret "peer_notify_telegram_bot_token" "$v"
                            set_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ""
                        elif [ -z "$v" ]; then
                            vault_delete_secret "peer_notify_telegram_bot_token" 2>/dev/null
                            set_config_value "PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ""
                        fi
                        unset -v v
                        shift 2
                        continue
                        ;;
                    NOTIFY_TELEGRAM_CHAT_ID|PEER_NOTIFY_TELEGRAM_CHAT_ID)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && ! is_valid_telegram_chat_id "$v"; then
                            echo '{"status":"error","message":"Telegram Chat ID must be numeric (e.g. 12345678 or -10012345678)."}'
                            exit 1
                        fi
                        ;;
                    PEER_NOTIFY_ENABLED|PEER_DEADMAN_ENABLED|NOTIFY_ENABLED|NOTIFY_DEADMAN_ENABLED|NOTIFY_PEER_CONNECT)
                        v=$(printf '%s' "$v" | tr 'A-Z' 'a-z' | tr -d ' ')
                        case "$v" in
                            1|true|on|yes) v="1" ;;
                            *) v="0" ;;
                        esac
                        if [ "$k" = "NOTIFY_PEER_CONNECT" ]; then
                            _nc_file="${NOTIFY_CONF:-${PATH_NOTIFY_CONF:-/etc/wgopilot_notify.conf}}"
                            if [ -n "$_nc_file" ] && [ -f "$_nc_file" ]; then
                                _nc_tmp="${_nc_file}.tmp.$$"
                                _old_ncu=$(umask)
                                umask 077
                                { grep -v '^[[:space:]]*NOTIFY_PEER_CONNECT=' "$_nc_file" 2>/dev/null || true; printf 'NOTIFY_PEER_CONNECT="%s"\n' "$v"; } > "$_nc_tmp" 2>/dev/null
                                chmod 600 "$_nc_tmp" 2>/dev/null
                                mv -f "$_nc_tmp" "$_nc_file" 2>/dev/null || rm -f "$_nc_tmp" 2>/dev/null
                                umask "$_old_ncu"
                            fi
                        fi
                        ;;
                    PEER_NOTIFY_SERVICE|NOTIFY_SERVICE)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        case "$v" in
                            ntfy|discord|telegram|smtp|generic) ;;
                            *) v="ntfy" ;;
                        esac
                        ;;
                    NOTIFY_SMTP_HOST)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && ! echo "$v" | grep -qE '^[A-Za-z0-9._-]+$'; then
                            echo '{"status":"error","message":"SMTP Host must be a valid hostname or IP address (e.g. smtp.gmail.com)."}'
                            exit 1
                        fi
                        ;;
                    NOTIFY_SMTP_PORT)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && { ! echo "$v" | grep -qE '^[0-9]+$' || [ "$v" -lt 1 ] || [ "$v" -gt 65535 ]; }; then
                            echo '{"status":"error","message":"SMTP Port must be between 1 and 65535 (typically 465 or 587)."}'
                            exit 1
                        fi
                        ;;
                    NOTIFY_SMTP_SECURITY)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        case "$v" in
                            tls) v="smtps" ;;
                            smtps|starttls|"") ;;
                            *)
                                echo '{"status":"error","message":"SMTP Security must be smtps (Port 465) or starttls (Port 587)."}'
                                exit 1
                                ;;
                        esac
                        ;;
                    NOTIFY_SMTP_FROM)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ]; then
                            if ! is_valid_email_addr "$v"; then
                                echo '{"status":"error","message":"Sender Email (From) must be a valid email address."}'
                                exit 1
                            fi
                            vault_set_secret "smtp_from" "$v"
                        else
                            vault_delete_secret "smtp_from" 2>/dev/null
                        fi
                        shift 2
                        continue
                        ;;
                    NOTIFY_SMTP_TO)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ]; then
                            if ! is_valid_email_list "$v"; then
                                echo '{"status":"error","message":"Recipient Email (To) must be a valid email or comma-separated list of emails."}'
                                exit 1
                            fi
                            vault_set_secret "smtp_to" "$v"
                        else
                            vault_delete_secret "smtp_to" 2>/dev/null
                        fi
                        shift 2
                        continue
                        ;;
                    NOTIFY_SMTP_USER)
                        v=$(printf '%s' "$v" | tr -d '\r\n')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            if [ "${#v}" -gt 128 ]; then
                                echo '{"status":"error","message":"SMTP Login Username must be 128 characters or fewer."}'
                                exit 1
                            fi
                            vault_set_secret "smtp_user" "$v"
                        elif [ -z "$v" ]; then
                            vault_delete_secret "smtp_user" 2>/dev/null
                        fi
                        shift 2
                        continue
                        ;;
                    PEER_NOTIFY_SMTP_TO)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ]; then
                            if ! is_valid_email_list "$v"; then
                                echo '{"status":"error","message":"Server User Broadcast Email must be a valid email or comma-separated list of emails."}'
                                exit 1
                            fi
                            vault_set_secret "peer_smtp_to" "$v"
                        else
                            vault_delete_secret "peer_smtp_to" 2>/dev/null
                        fi
                        shift 2
                        continue
                        ;;
                    NOTIFY_SMTP_PASS)
                        v=$(printf '%s' "$v" | tr -d '\r\n')
                        if [ -n "$v" ] && [ "$v" != "••••••••" ]; then
                            vault_set_secret "smtp_pass" "$v"
                        fi
                        unset -v v
                        shift 2
                        continue
                        ;;
                    NOTIFY_THROTTLE_MINUTES)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && { ! echo "$v" | grep -qE '^[0-9]+$' || [ "$v" -lt 5 ] || [ "$v" -gt 120 ]; }; then
                            echo '{"status":"error","message":"Anti-Spam Cooldown must be between 5 and 120 minutes."}'
                            exit 1
                        fi
                        ;;
                    NOTIFY_WAN_DOWN_THRESHOLD_MIN)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && { ! echo "$v" | grep -qE '^[0-9]+$' || [ "$v" -lt 2 ] || [ "$v" -gt 60 ]; }; then
                            echo '{"status":"error","message":"WAN Outage Alert Threshold must be between 2 and 60 minutes."}'
                            exit 1
                        fi
                        ;;
                    NOTIFY_KEY_AGE_DAYS)
                        v=$(printf '%s' "$v" | tr -d ' ')
                        if [ -n "$v" ] && [ "$v" != "0" ] && { ! echo "$v" | grep -qE '^[0-9]+$' || [ "$v" -lt 15 ] || [ "$v" -gt 365 ]; }; then
                            echo '{"status":"error","message":"Key Rotation Reminder must be 0 (off) or between 15 and 365 days."}'
                            exit 1
                        fi
                        ;;
                    *)
                        shift 2
                        continue
                        ;;
                esac
                set_config_value "$k" "$v"
            fi
            unset -v v
            shift 2
        done
        unset -v v
        release_file_lock "notify_conf"
        printf '{"status":"ok"}\n'
        exit 0
        ;;
    --test-json)
        load_notify_config
        srv="${NOTIFY_SERVICE:-ntfy}"
        case "$srv" in
            ntfy)
                if [ -z "$NOTIFY_NTFY_TOPIC" ]; then
                    printf '{"status":"error","message":"ntfy.sh requires a Topic Name before testing."}\n'
                    exit 1
                fi
                ;;
            discord)
                if [ -z "$NOTIFY_DISCORD_WEBHOOK" ]; then
                    printf '{"status":"error","message":"Discord requires a Webhook URL before testing."}\n'
                    exit 1
                fi
                ;;
            telegram)
                if [ -z "$NOTIFY_TELEGRAM_BOT_TOKEN" ] || [ -z "$NOTIFY_TELEGRAM_CHAT_ID" ]; then
                    printf '{"status":"error","message":"Telegram requires both Bot Token and Chat ID before testing."}\n'
                    exit 1
                fi
                ;;
            smtp)
                if ! is_smtp_engine_installed; then
                    printf '{"status":"error","message":"SMTP TLS engine (msmtp) is not installed yet. Click Install SMTP Engine first."}\n'
                    exit 1
                fi
                if [ -z "$NOTIFY_SMTP_HOST" ] || [ -z "$NOTIFY_SMTP_FROM" ] || ! vault_has_secret "smtp_pass"; then
                    printf '{"status":"error","message":"Email (SMTPS) requires SMTP Host, Sender Email, and App Password in the Vault before testing."}\n'
                    exit 1
                fi
                ;;
            generic)
                if [ -z "$NOTIFY_GENERIC_URL" ]; then
                    printf '{"status":"error","message":"Generic Webhook requires a Target URL before testing."}\n'
                    exit 1
                fi
                ;;
        esac

        NOTIFY_ENABLED="1"
        rm -f "$NOTIFY_LAST_RES" 2>/dev/null
        if send_event_notification "TEST" "Cockpit Live Probe" "Real-time communication verification from WGOPilot Cockpit"; then
            printf '{"status":"ok","message":"Test notification sent successfully via %s! Check your device."}\n' "$srv"
            exit 0
        else
            format_notify_probe_error "$srv" "notification"
            exit 1
        fi
        ;;
    --test-peer-json)
        load_notify_config
        srv="${PEER_NOTIFY_SERVICE:-ntfy}"
        case "$srv" in
            ntfy)
                if [ -z "$PEER_NOTIFY_NTFY_TOPIC" ]; then
                    printf '{"status":"error","message":"ntfy.sh requires a Topic Name before testing peer broadcast."}\n'
                    exit 1
                fi
                ;;
            discord)
                if [ -z "$PEER_NOTIFY_DISCORD_WEBHOOK" ]; then
                    printf '{"status":"error","message":"Discord requires a Webhook URL before testing peer broadcast."}\n'
                    exit 1
                fi
                ;;
            telegram)
                if [ -z "$PEER_NOTIFY_TELEGRAM_BOT_TOKEN" ] || [ -z "$PEER_NOTIFY_TELEGRAM_CHAT_ID" ]; then
                    printf '{"status":"error","message":"Telegram requires both Bot Token and Chat ID before testing peer broadcast."}\n'
                    exit 1
                fi
                ;;
            smtp)
                if ! is_smtp_engine_installed; then
                    printf '{"status":"error","message":"SMTP TLS engine (msmtp) is not installed yet. Click Install SMTP Engine first."}\n'
                    exit 1
                fi
                if [ -z "$NOTIFY_SMTP_HOST" ] || [ -z "$NOTIFY_SMTP_FROM" ] || ! vault_has_secret "smtp_pass"; then
                    printf '{"status":"error","message":"Email (SMTPS) requires SMTP Host, Sender Email, and App Password in the Vault before testing."}\n'
                    exit 1
                fi
                if [ -z "$PEER_NOTIFY_SMTP_TO" ]; then
                    printf '{"status":"error","message":"Server User Broadcast requires at least one recipient email address before testing."}\n'
                    exit 1
                fi
                ;;
            generic)
                if [ -z "$PEER_NOTIFY_GENERIC_URL" ]; then
                    printf '{"status":"error","message":"Generic Webhook requires a Target URL before testing peer broadcast."}\n'
                    exit 1
                fi
                ;;
        esac

        PEER_NOTIFY_ENABLED="1"
        rm -f "$NOTIFY_LAST_RES" 2>/dev/null
        if send_peer_broadcast "PEER_TEST" "Server Broadcast Probe" "Real-time communication verification from WGOPilot Cockpit"; then
            _peer_http=""
            if [ "$srv" != "smtp" ] && [ -f "$NOTIFY_LAST_RES" ]; then
                _peer_http=$(grep '^http_code=' "$NOTIFY_LAST_RES" 2>/dev/null | cut -d= -f2 | tr -dc '0-9')
            fi
            case "$_peer_http" in
                ""|000|2??)
                    printf '{"status":"ok","message":"Peer broadcast notification sent successfully via %s! Check your peer channel."}\n' "$srv"
                    exit 0
                    ;;
                *)
                    format_notify_probe_error "$srv" "peer broadcast"
                    exit 1
                    ;;
            esac
        else
            format_notify_probe_error "$srv" "peer broadcast"
            exit 1
        fi
        ;;
    --test-peer)
        load_notify_config
        PEER_NOTIFY_ENABLED="1"
        send_peer_broadcast "PEER_TEST" "Command Line Test" "Verification probe from --test-peer flag"
        exit $?
        ;;
    --test)
        load_notify_config
        NOTIFY_ENABLED="1"
        send_event_notification "TEST" "Command Line Test" "Verification probe from --test flag"
        exit $?
        ;;
    --source-only)
        return 0 2>/dev/null || exit 0
        ;;
    --text|--status)
        load_notify_config --fast-mask
        hr
        echo "   🔔  NOTIFICATION PREFERENCES 🔔        "
        hr
        echo "Status   : $([ "${NOTIFY_ENABLED:-0}" = "1" ] && echo "🟢 Enabled" || echo "⚪ Disabled")"
        echo "Service  : $(title_case "${NOTIFY_SERVICE:-ntfy}" | cut -c1-30)"
        echo "Throttle : ${NOTIFY_THROTTLE_MINUTES:-30}m cooldown"
        _hb_disp=$(get_config_value "NOTIFY_HEARTBEAT" "0")
        [ "$_hb_disp" = "0" ] || [ -z "$_hb_disp" ] && _hb_disp="off"
        echo "Heartbeat: ${_hb_disp}"
        hr
        exit 0
        ;;
    --help|-h|help)
        echo "Usage: notification_manager.sh [options]"
        echo "  --text           Notification summary"
        echo "  --json           Settings as JSON"
        echo "  --save K V ...   Save setting(s)"
        echo "  --send EV T MSG  Dispatch event alert"
        echo "  --test           Send test alert"
        echo "  --test-peer      Send peer test alert"
        exit 0
        ;;
    --*|-*)
        echo "❌ Unknown option: $1 (see --help)" >&2
        exit 2
        ;;
    "")
        notification_menu
        exit $?
        ;;
    *)
        echo "❌ Unknown argument: $1 (see --help)" >&2
        exit 2
        ;;
esac
