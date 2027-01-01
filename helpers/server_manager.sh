#!/bin/sh
# ==============================================================================
# Helper: WGOPilot Inbound Server (Remote Access) Orchestrator (for WireGuard®)
# Host an inbound WireGuard® server for mobile phones, laptops, and remote clients
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config

SERVER_DIR="/etc/wgopilot/server"
SERVER_CLIENTS_DIR="${SERVER_DIR}/clients"
SERVER_CLIENTS_DB="${SERVER_DIR}/clients.db"
SERVER_KEY_FILE="${SERVER_DIR}/server.key"
SERVER_PUB_FILE="${SERVER_DIR}/server.pub"
_SRV_LOCK_HELD_BY_ME=0

_srv_cleanup_tmps() {
    local _p
    [ -t 0 ] && command -v stty >/dev/null 2>&1 && stty echo 2>/dev/null || true
    for _p in "/tmp/psk_$$.tmp" "${SERVER_CLIENTS_DB}.tmp.$$" "/tmp/wgopilot_cf_edit.$$.tmp" "/tmp/wgopilot_qr_443.$$.conf" "/tmp/wgopilot_qr_awg.$$.conf" "/tmp/wgopilot_raw_ovpn.$$.tmp" "/tmp/wgopilot_ovpn_exp.$$.tmp" "/tmp/wgopilot_ovpn_srv_ext.$$.cnf" "/tmp/wgopilot_ovpn_srv.$$.csr" "/tmp/wgopilot_ovpn_cli_ext.$$.cnf" "/tmp/wgopilot_ovpn_cli.$$.csr" "${SERVER_KEY_FILE}.tmp.$$"; do
        [ -e "$_p" ] && { shred_file "$_p" 2>/dev/null || rm -f "$_p" 2>/dev/null; }
    done
    if [ "${_SRV_LOCK_HELD_BY_ME:-0}" = "1" ]; then
        rm -rf "/tmp/wgopilot_srv_clients.lock.d" 2>/dev/null || true
        _SRV_LOCK_HELD_BY_ME=0
    fi
}
trap '_srv_cleanup_tmps' EXIT
trap '_srv_cleanup_tmps; trap - EXIT; exit 130' INT
trap '_srv_cleanup_tmps; trap - EXIT; exit 143' TERM
trap '_srv_cleanup_tmps; trap - EXIT; exit 129' HUP

_srv_read_secret() {
    case "${1:-}" in
        ''|[0-9]*|*[!A-Za-z0-9_]*) return 1 ;;
    esac
    local _rs_v="" _rs_tty=0 _rs_old=""
    if [ -t 0 ] && command -v stty >/dev/null 2>&1; then
        _rs_tty=1
        _rs_old=$(stty -g 2>/dev/null)
        stty -echo 2>/dev/null || true
    fi
    if ! IFS= read -r _rs_v; then
        [ "$_rs_tty" -eq 1 ] && { [ -n "$_rs_old" ] && stty "$_rs_old" 2>/dev/null || stty echo 2>/dev/null || true; }
        echo ""
        return 1
    fi
    [ "$_rs_tty" -eq 1 ] && { [ -n "$_rs_old" ] && stty "$_rs_old" 2>/dev/null || stty echo 2>/dev/null || true; }
    echo ""
    local _cr
    _cr=$(printf '\r')
    _rs_v="${_rs_v%"$_cr"}"
    _rs_v=$(printf '%s' "$_rs_v" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    eval "$1=\$_rs_v"
    unset -v _rs_v
    return 0
}

_srv_apply_setting() {
    local _sk="$1" _sv="$2" _sout=""
    _sout=$("${HELPERS_DIR}/settings_api.sh" --set "$_sk" "$_sv" 2>/dev/null)
    cli_print_json_result "$_sout" "${_sk} updated." "Failed to update ${_sk}."
    return $?
}

ensure_server_dirs() {
    mkdir -p "$SERVER_DIR" "$SERVER_CLIENTS_DIR" 2>/dev/null
    chmod 700 "$SERVER_DIR" "$SERVER_CLIENTS_DIR" 2>/dev/null
    [ ! -f "$SERVER_CLIENTS_DB" ] && touch "$SERVER_CLIENTS_DB" && chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null
}

ensure_server_keys() {
    ensure_server_dirs
    local s_priv="" file_val="" _key_u
    _key_u=$(umask)
    umask 077
    if command -v vault_get_secret >/dev/null 2>&1; then
        s_priv=$(vault_get_secret "wgserver_privkey" 2>/dev/null | tr -d '\r\n ')
    fi
    if [ -s "$SERVER_KEY_FILE" ]; then
        file_val=$(head -n 1 "$SERVER_KEY_FILE" 2>/dev/null | tr -d '\r\n ')
        case "$file_val" in
            VAULT_MANAGED:*|"") ;;
            *)
                if [ -z "$s_priv" ]; then
                    s_priv="$file_val"
                fi
                if command -v vault_store_secret >/dev/null 2>&1 && vault_store_secret "wgserver_privkey" "$s_priv" 2>/dev/null; then
                    { printf 'VAULT_MANAGED:wgserver_privkey\n' > "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                        chmod 600 "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                        mv -f "${SERVER_KEY_FILE}.tmp.$$" "$SERVER_KEY_FILE" 2>/dev/null; } || rm -f "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null
                fi
                ;;
        esac
    fi
    if [ -z "$s_priv" ]; then
        s_priv=$(uci -q get network.wgserver.private_key 2>/dev/null | tr -d '\r\n ')
        if [ -n "$s_priv" ] && command -v vault_store_secret >/dev/null 2>&1; then
            if vault_store_secret "wgserver_privkey" "$s_priv" 2>/dev/null; then
                { printf 'VAULT_MANAGED:wgserver_privkey\n' > "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    chmod 600 "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    mv -f "${SERVER_KEY_FILE}.tmp.$$" "$SERVER_KEY_FILE" 2>/dev/null; } || rm -f "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null
            fi
        fi
    fi
    if [ -z "$s_priv" ] && command -v wg >/dev/null 2>&1; then
        s_priv=$(wg genkey 2>/dev/null | tr -d '\r\n ')
        if [ -n "$s_priv" ]; then
            if command -v vault_store_secret >/dev/null 2>&1 && vault_store_secret "wgserver_privkey" "$s_priv" 2>/dev/null; then
                { printf 'VAULT_MANAGED:wgserver_privkey\n' > "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    chmod 600 "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    mv -f "${SERVER_KEY_FILE}.tmp.$$" "$SERVER_KEY_FILE" 2>/dev/null; } || rm -f "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null
            else
                { printf '%s\n' "$s_priv" > "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    chmod 600 "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
                    mv -f "${SERVER_KEY_FILE}.tmp.$$" "$SERVER_KEY_FILE" 2>/dev/null; } || rm -f "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null
            fi
            printf '%s\n' "$s_priv" | wg pubkey > "$SERVER_PUB_FILE" 2>/dev/null
            chmod 644 "$SERVER_PUB_FILE" 2>/dev/null
        fi
    fi
    if [ -n "$s_priv" ] && [ ! -s "$SERVER_KEY_FILE" ]; then
        { printf 'VAULT_MANAGED:wgserver_privkey\n' > "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
            chmod 600 "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null && \
            mv -f "${SERVER_KEY_FILE}.tmp.$$" "$SERVER_KEY_FILE" 2>/dev/null; } || rm -f "${SERVER_KEY_FILE}.tmp.$$" 2>/dev/null
    fi
    if [ -n "$s_priv" ] && [ ! -s "$SERVER_PUB_FILE" ] && command -v wg >/dev/null 2>&1; then
        printf '%s\n' "$s_priv" | wg pubkey > "$SERVER_PUB_FILE" 2>/dev/null
        chmod 644 "$SERVER_PUB_FILE" 2>/dev/null
    fi
    umask "$_key_u"
    unset -v s_priv file_val
}

get_wgserver_privkey() {
    ensure_server_keys
    local s_priv=""
    if command -v vault_get_secret >/dev/null 2>&1; then
        s_priv=$(vault_get_secret "wgserver_privkey" 2>/dev/null | tr -d '\r\n ')
    fi
    if [ -z "$s_priv" ] && [ -s "$SERVER_KEY_FILE" ]; then
        local file_val
        file_val=$(head -n 1 "$SERVER_KEY_FILE" 2>/dev/null | tr -d '\r\n ')
        case "$file_val" in
            VAULT_MANAGED:*|"") ;;
            *) s_priv="$file_val" ;;
        esac
    fi
    if [ -z "$s_priv" ]; then
        s_priv=$(uci -q get network.wgserver.private_key 2>/dev/null | tr -d '\r\n ')
    fi
    [ -n "$s_priv" ] && printf '%s\n' "$s_priv"
}

get_server_privkey() {
    get_wgserver_privkey
}

get_server_pubkey() {
    ensure_server_keys
    cat "$SERVER_PUB_FILE" 2>/dev/null
}

is_server_active() {
    if uci -q get network.wgserver >/dev/null 2>&1; then
        if command -v wg >/dev/null 2>&1 && wg show wgserver >/dev/null 2>&1; then
            return 0
        fi
    fi
    return 1
}

OVPN_SRV_DIR="${SERVER_DIR}/ovpn"
OVPN_SRV_CLIENTS_DIR="${OVPN_SRV_DIR}/clients"
OVPN_SRV_UDP_PID="/tmp/wgopilot_ovpnsrv_udp.pid"
OVPN_SRV_TCP_PID="/tmp/wgopilot_ovpnsrv_tcp.pid"
OVPN_SRV_UDP_CONF="/tmp/wgopilot_ovpnsrv_udp.conf"
OVPN_SRV_TCP_CONF="/tmp/wgopilot_ovpnsrv_tcp.conf"
OVPN_SRV_UDP_IFACE="tun_ovpnsrv"
OVPN_SRV_TCP_IFACE="tun_ovpnsrv_tcp"

is_ovpn_server_active() {
    if [ -d "/sys/class/net/${OVPN_SRV_UDP_IFACE}" ] || [ -d "/sys/class/net/${OVPN_SRV_TCP_IFACE}" ]; then
        return 0
    fi
    return 1
}

ensure_ovpn_server_pki() {
    command -v openssl >/dev/null 2>&1 || return 1
    mkdir -p "$OVPN_SRV_DIR" "$OVPN_SRV_CLIENTS_DIR" 2>/dev/null
    chmod 700 "$OVPN_SRV_DIR" "$OVPN_SRV_CLIENTS_DIR" 2>/dev/null
    local _pki_u
    _pki_u=$(umask)
    umask 077

    # 1. Root CA (10-year RSA-2048 CA)
    if [ ! -s "${OVPN_SRV_DIR}/ca.crt" ] || [ ! -s "${OVPN_SRV_DIR}/ca.key" ]; then
        if ! openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -sha256 \
            -keyout "${OVPN_SRV_DIR}/ca.key" -out "${OVPN_SRV_DIR}/ca.crt" \
            -subj "/CN=WGOPilot-Inbound-CA" >/dev/null 2>&1; then
            umask "$_pki_u"
            return 1
        fi
        chmod 600 "${OVPN_SRV_DIR}/ca.key" "${OVPN_SRV_DIR}/ca.crt" 2>/dev/null
    fi

    # 2. Server TLS Certificate (with serverAuth EKU)
    if [ ! -s "${OVPN_SRV_DIR}/server.crt" ] || [ ! -s "${OVPN_SRV_DIR}/server.key" ]; then
        local ext_f="/tmp/wgopilot_ovpn_srv_ext.$$.cnf"
        cat << 'EOF' > "$ext_f"
basicConstraints=CA:FALSE
keyUsage=digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
EOF
        openssl req -newkey rsa:2048 -nodes \
            -keyout "${OVPN_SRV_DIR}/server.key" -out "/tmp/wgopilot_ovpn_srv.$$.csr" \
            -subj "/CN=WGOPilot-Inbound-Server" >/dev/null 2>&1
        openssl x509 -req -in "/tmp/wgopilot_ovpn_srv.$$.csr" \
            -CA "${OVPN_SRV_DIR}/ca.crt" -CAkey "${OVPN_SRV_DIR}/ca.key" -CAcreateserial \
            -out "${OVPN_SRV_DIR}/server.crt" -days 3650 -sha256 -extfile "$ext_f" >/dev/null 2>&1
        rm -f "/tmp/wgopilot_ovpn_srv.$$.csr" "$ext_f" 2>/dev/null
        chmod 600 "${OVPN_SRV_DIR}/server.key" "${OVPN_SRV_DIR}/server.crt" 2>/dev/null
    fi

    # 3. TLS-Crypt Static Key (2048-bit OpenVPN static key)
    if [ ! -s "${OVPN_SRV_DIR}/ta.key" ]; then
        if command -v openvpn >/dev/null 2>&1; then
            openvpn --genkey secret "${OVPN_SRV_DIR}/ta.key" >/dev/null 2>&1 || \
            openvpn --genkey --secret "${OVPN_SRV_DIR}/ta.key" >/dev/null 2>&1 || true
        fi
        if [ ! -s "${OVPN_SRV_DIR}/ta.key" ]; then
            {
                echo "# 2048 bit OpenVPN static key"
                echo "-----BEGIN OpenVPN Static key V1-----"
                openssl rand -hex 256 | fold -w 32
                echo "-----END OpenVPN Static key V1-----"
            } > "${OVPN_SRV_DIR}/ta.key" 2>/dev/null
        fi
        chmod 600 "${OVPN_SRV_DIR}/ta.key" 2>/dev/null
    fi
    umask "$_pki_u"
    return 0
}

generate_ovpn_client_profiles() {
    local c_name="$1"
    [ -z "$c_name" ] && return 1
    ensure_ovpn_server_pki || return 1

    local c_crt="${OVPN_SRV_CLIENTS_DIR}/${c_name}.crt"
    local c_key="${OVPN_SRV_CLIENTS_DIR}/${c_name}.key"
    local _cli_u=$(umask)
    umask 077
    if [ ! -s "$c_crt" ] || [ ! -s "$c_key" ]; then
        command -v openssl >/dev/null 2>&1 || { umask "$_cli_u"; return 1; }
        local ext_f="/tmp/wgopilot_ovpn_cli_ext.$$.cnf"
        cat << 'EOF' > "$ext_f"
basicConstraints=CA:FALSE
keyUsage=digitalSignature
extendedKeyUsage=clientAuth
EOF
        openssl req -newkey rsa:2048 -nodes \
            -keyout "$c_key" -out "/tmp/wgopilot_ovpn_cli.$$.csr" \
            -subj "/CN=${c_name}" >/dev/null 2>&1
        openssl x509 -req -in "/tmp/wgopilot_ovpn_cli.$$.csr" \
            -CA "${OVPN_SRV_DIR}/ca.crt" -CAkey "${OVPN_SRV_DIR}/ca.key" -CAcreateserial \
            -out "$c_crt" -days 3650 -sha256 -extfile "$ext_f" >/dev/null 2>&1
        rm -f "/tmp/wgopilot_ovpn_cli.$$.csr" "$ext_f" 2>/dev/null
        chmod 600 "$c_key" "$c_crt" 2>/dev/null
    fi
    umask "$_cli_u"

    local s_ep
    s_ep=$(detect_external_endpoint)
    local ovpn_ep="${s_ep#[}"
    ovpn_ep="${ovpn_ep%]}"
    local udp_port=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$udp_port" ] && udp_port=1194
    local tcp_ext_port=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
    [ -z "$tcp_ext_port" ] && tcp_ext_port=443
    local ovpn_tcp_proto="tcp-client"
    local ovpn_udp_proto="udp"
    case "$ovpn_ep" in
        *:*) ovpn_tcp_proto="tcp6-client"; ovpn_udp_proto="udp6" ;;
    esac

    local ca_pem=$(cat "${OVPN_SRV_DIR}/ca.crt" 2>/dev/null)
    local cli_pem=$(openssl x509 -in "$c_crt" 2>/dev/null || cat "$c_crt" 2>/dev/null)
    local key_pem=$(cat "$c_key" 2>/dev/null)
    local ta_pem=$(cat "${OVPN_SRV_DIR}/ta.key" 2>/dev/null)

    local _prof_u=$(umask)
    umask 077
    # 1. Stealth TCP :443 Profile (with UDP :1194 automatic fallback)
    local tcp_ovpn="${OVPN_SRV_CLIENTS_DIR}/${c_name}-tcp443.ovpn"
    cat << EOF > "$tcp_ovpn"
# WGOPilot Inbound OpenVPN Travel Profile (Stealth TCP :${tcp_ext_port})
# Peer: ${c_name}
client
dev tun
proto ${ovpn_tcp_proto}
remote ${ovpn_ep} ${tcp_ext_port} ${ovpn_tcp_proto}
remote ${ovpn_ep} ${udp_port} ${ovpn_udp_proto}
resolv-retry infinite
nobind
persist-key
persist-tun
remote-cert-tls server
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC
cipher AES-256-GCM
auth SHA256
verb 3
<ca>
${ca_pem}
</ca>
<cert>
${cli_pem}
</cert>
<key>
${key_pem}
</key>
<tls-crypt>
${ta_pem}
</tls-crypt>
EOF
    chmod 600 "$tcp_ovpn" 2>/dev/null

    # 2. Fast UDP :1194 Profile (with TCP :443 automatic fallback)
    local udp_ovpn="${OVPN_SRV_CLIENTS_DIR}/${c_name}-udp1194.ovpn"
    cat << EOF > "$udp_ovpn"
# WGOPilot Inbound OpenVPN Travel Profile (Fast UDP :${udp_port})
# Peer: ${c_name}
client
dev tun
proto ${ovpn_udp_proto}
remote ${ovpn_ep} ${udp_port} ${ovpn_udp_proto}
remote ${ovpn_ep} ${tcp_ext_port} ${ovpn_tcp_proto}
resolv-retry infinite
nobind
persist-key
persist-tun
remote-cert-tls server
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC
cipher AES-256-GCM
auth SHA256
verb 3
<ca>
${ca_pem}
</ca>
<cert>
${cli_pem}
</cert>
<key>
${key_pem}
</key>
<tls-crypt>
${ta_pem}
</tls-crypt>
EOF
    chmod 600 "$udp_ovpn" 2>/dev/null
    umask "$_prof_u"
    unset -v key_pem ta_pem
    return 0
}

sync_all_ovpn_client_profiles() {
    ensure_ovpn_server_pki || return 1
    if [ -f "$SERVER_CLIENTS_DB" ]; then
        while IFS='|' read -r c_name _rest || [ -n "$c_name" ]; do
            [ -z "$c_name" ] && continue
            generate_ovpn_client_profiles "$c_name" >/dev/null 2>&1 || true
        done < "$SERVER_CLIENTS_DB"
    fi
    return 0
}

reorder_wgserver_wan_rule() {
    local r_sec="$1"
    [ -z "$r_sec" ] && return 0
    local drop_sec
    drop_sec=$(fw_list_sections '^Drop-All-Other-WAN-Traffic$' | head -n1)
    if [ -n "$drop_sec" ]; then
        local drop_idx
        drop_idx=$(uci -q show firewall | awk -F'[][]' "/=rule$/ {idx=\$2} /^firewall\.@rule\[[0-9]+\]\.name='Drop-All-Other-WAN-Traffic'\$/ {print idx; exit}")
        [ -n "$drop_idx" ] && uci reorder "firewall.${r_sec}=${drop_idx}" 2>/dev/null || true
    fi
}

start_ovpn_server() {
    load_config
    if ! command -v openvpn >/dev/null 2>&1; then
        echo '{"status":"error","message":"Engine for OpenVPN® (openvpn-openssl) is not installed yet. Click Install Engine for OpenVPN® first."}'
        return 1
    fi
    ensure_ovpn_server_pki || {
        echo '{"status":"error","message":"Failed to initialize PKI certificates for OpenVPN®."}'
        return 1
    }
    mkdir -p "${OVPN_SRV_DIR}/ccd" 2>/dev/null
    chmod 700 "${OVPN_SRV_DIR}/ccd" 2>/dev/null
    sync_all_ovpn_client_profiles >/dev/null 2>&1

    local udp_port=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$udp_port" ] && udp_port=1194
    local tcp_int_port="11940"
    local tcp_ext_port=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
    [ -z "$tcp_ext_port" ] && tcp_ext_port=443
    # Canonical default for SERVER_ROUTING is "full" across server_manager.sh / rpcd / #server;
    # Quick Setup Dial-Home (quick_setup.sh) intentionally writes "lan_only" when applied as a travel preset.
    local s_routing=$(get_config_value "SERVER_ROUTING" "full")
    local s_iso=$(get_config_value "SERVER_ISOLATE_LAN" "0")
    local lan_sub=$(get_lan_cidr)
    local lan_ip="${lan_sub%%/*}"
    local lan_pfx="${lan_sub#*/}"
    [ "$lan_pfx" = "$lan_sub" ] && lan_pfx="24"
    local lan_net="" lan_mask=""
    if [ -x /bin/ipcalc.sh ]; then
        local _ipc
        _ipc=$(/bin/ipcalc.sh "$lan_sub" 2>/dev/null)
        lan_net=$(printf '%s\n' "$_ipc" | awk -F= '/^NETWORK=/ {print $2; exit}')
        lan_mask=$(printf '%s\n' "$_ipc" | awk -F= '/^NETMASK=/ {print $2; exit}')
    fi
    [ -z "$lan_mask" ] && lan_mask=$(uci -q get network.lan.netmask 2>/dev/null)
    if [ -z "$lan_mask" ] && [ -n "$lan_pfx" ]; then
        case "$lan_pfx" in
            8)  lan_mask="255.0.0.0" ;;
            16) lan_mask="255.255.0.0" ;;
            20) lan_mask="255.255.240.0" ;;
            22) lan_mask="255.255.252.0" ;;
            23) lan_mask="255.255.254.0" ;;
            24) lan_mask="255.255.255.0" ;;
            25) lan_mask="255.255.255.128" ;;
            26) lan_mask="255.255.255.192" ;;
            27) lan_mask="255.255.255.224" ;;
            28) lan_mask="255.255.255.240" ;;
        esac
    fi
    [ -z "$lan_mask" ] && lan_mask="255.255.255.0"
    [ -z "$lan_net" ] && lan_net="${lan_ip%.*}.0"

    stop_ovpn_server "restart" >/dev/null 2>&1

    local push_routes='push "redirect-gateway def1 bypass-dhcp"'
    if [ "$s_iso" = "1" ]; then
        push_routes='push "redirect-gateway def1 bypass-dhcp"'
    elif [ "$s_routing" = "lan_only" ]; then
        push_routes="push \"route ${lan_net} ${lan_mask}\""
    else
        push_routes="push \"route ${lan_net} ${lan_mask}\"
push \"redirect-gateway def1 bypass-dhcp\""
    fi

    local srv_udp_proto="udp"
    local srv_tcp_proto="tcp-server"
    if [ -f /proc/sys/net/ipv6/conf/all/disable_ipv6 ] && [ "$(cat /proc/sys/net/ipv6/conf/all/disable_ipv6 2>/dev/null)" = "0" ]; then
        srv_udp_proto="udp6"
        srv_tcp_proto="tcp6-server"
    fi

    local _ovpn_conf_u=$(umask)
    umask 077
    # Write UDP :1194 Server Config (10.10.20.0/24, dual-stack udp6 when IPv6 kernel enabled)
    cat << EOF > "$OVPN_SRV_UDP_CONF"
port ${udp_port}
proto ${srv_udp_proto}
dev ${OVPN_SRV_UDP_IFACE}
dev-type tun
topology subnet
server 10.10.20.0 255.255.255.0
ca ${OVPN_SRV_DIR}/ca.crt
cert ${OVPN_SRV_DIR}/server.crt
key ${OVPN_SRV_DIR}/server.key
dh none
tls-crypt ${OVPN_SRV_DIR}/ta.key
client-config-dir ${OVPN_SRV_DIR}/ccd
${push_routes}
push "dhcp-option DNS 10.10.20.1"
push "dhcp-option DNS 1.1.1.1"
keepalive 10 60
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC
cipher AES-256-GCM
auth SHA256
persist-key
persist-tun
duplicate-cn
status /tmp/wgopilot_ovpnsrv_udp.status 5
verb 2
EOF

    # Write Stealth TCP :11940 (WAN DNAT :443 -> :11940) Server Config (10.10.21.0/24, dual-stack tcp6-server when IPv6 kernel enabled)
    cat << EOF > "$OVPN_SRV_TCP_CONF"
port ${tcp_int_port}
proto ${srv_tcp_proto}
dev ${OVPN_SRV_TCP_IFACE}
dev-type tun
topology subnet
server 10.10.21.0 255.255.255.0
ca ${OVPN_SRV_DIR}/ca.crt
cert ${OVPN_SRV_DIR}/server.crt
key ${OVPN_SRV_DIR}/server.key
dh none
tls-crypt ${OVPN_SRV_DIR}/ta.key
client-config-dir ${OVPN_SRV_DIR}/ccd
${push_routes}
push "dhcp-option DNS 10.10.21.1"
push "dhcp-option DNS 1.1.1.1"
keepalive 10 60
data-ciphers AES-256-GCM:AES-128-GCM:CHACHA20-POLY1305:AES-256-CBC
cipher AES-256-GCM
auth SHA256
persist-key
persist-tun
duplicate-cn
status /tmp/wgopilot_ovpnsrv_tcp.status 5
verb 2
EOF
    chmod 600 "$OVPN_SRV_UDP_CONF" "$OVPN_SRV_TCP_CONF" 2>/dev/null
    umask "$_ovpn_conf_u"

    openvpn --daemon wgopilot_ovpnsrv_udp --config "$OVPN_SRV_UDP_CONF" --writepid "$OVPN_SRV_UDP_PID" --log /tmp/wgopilot_ovpnsrv_udp.log >/dev/null 2>&1
    openvpn --daemon wgopilot_ovpnsrv_tcp --config "$OVPN_SRV_TCP_CONF" --writepid "$OVPN_SRV_TCP_PID" --log /tmp/wgopilot_ovpnsrv_tcp.log >/dev/null 2>&1

    # Ensure wgserver firewall zone & forwardings exist even if WireGuard wgserver has not been started yet
    local wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    wan_z="${wan_z:-wan}"
    local lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    lan_z="${lan_z:-lan}"
    local z_sec=$(uci -q show firewall | awk -F'[.=]' "/\.name='wgserver'\$/ {print \$2; exit}")
    if [ -z "$z_sec" ]; then
        z_sec=$(uci add firewall zone)
        uci set firewall.${z_sec}.name="wgserver"
        uci set firewall.${z_sec}.network="wgserver"
        uci set firewall.${z_sec}.input="ACCEPT"
        uci set firewall.${z_sec}.output="ACCEPT"
        uci set firewall.${z_sec}.forward="REJECT"
        uci set firewall.${z_sec}.masq="1"
        uci set firewall.${z_sec}.mtu_fix="1"
        if [ "$s_iso" = "1" ]; then
            local r_dns=$(uci add firewall rule)
            uci set firewall.${r_dns}.name="Allow-WGServer-DNS"
            uci set firewall.${r_dns}.src="wgserver"
            uci set firewall.${r_dns}.proto="tcp udp"
            uci set firewall.${r_dns}.dest_port="53"
            uci set firewall.${r_dns}.target="ACCEPT"
            local r_adm=$(uci add firewall rule)
            uci set firewall.${r_adm}.name="Reject-WGServer-Router-Admin"
            uci set firewall.${r_adm}.src="wgserver"
            uci set firewall.${r_adm}.proto="tcp udp"
            uci set firewall.${r_adm}.target="REJECT"
            local r_lan=$(uci add firewall rule)
            uci set firewall.${r_lan}.name="Reject-WGServer-LAN-Forward"
            uci set firewall.${r_lan}.src="wgserver"
            uci set firewall.${r_lan}.dest="$lan_z"
            uci set firewall.${r_lan}.target="REJECT"
            _apply_wgserver_rfc1918_reject_rules "$wan_z"
        elif ! uci -q show firewall | grep -q "name='wgserver-to-lan'"; then
            local f_lan=$(uci add firewall forwarding)
            uci set firewall.${f_lan}.name="wgserver-to-lan"
            uci set firewall.${f_lan}.src="wgserver"
            uci set firewall.${f_lan}.dest="$lan_z"
        fi
        if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" != "1" ] && ! uci -q show firewall | grep -q "name='wgserver-to-wan'"; then
            local f_wan=$(uci add firewall forwarding)
            uci set firewall.${f_wan}.name="wgserver-to-wan"
            uci set firewall.${f_wan}.src="wgserver"
            uci set firewall.${f_wan}.dest="$wan_z"
        fi
        local out_if="${INTERFACE:-$(detect_interface)}"
        local out_vz="" out_vz_ok=0
        out_vz=$(detect_vpn_firewall_zone "$out_if") && out_vz_ok=1
        if { uci -q get network.${out_if} >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ] || [ "$out_vz_ok" -eq 1 ]; } && ! uci -q show firewall | grep -q "name='wgserver-to-wgopilot'"; then
            local f_vpn=$(uci add firewall forwarding)
            uci set firewall.${f_vpn}.name="wgserver-to-wgopilot"
            uci set firewall.${f_vpn}.src="wgserver"
            uci set firewall.${f_vpn}.dest="${out_vz:-wgopilot}"
        fi
    fi
    if [ -n "$z_sec" ]; then
        local dev_list=$(uci -q get firewall.${z_sec}.device 2>/dev/null)
        for _oif in "$OVPN_SRV_UDP_IFACE" "$OVPN_SRV_TCP_IFACE"; do
            if ! echo " $dev_list " | grep -q " ${_oif} "; then
                uci -q add_list firewall.${z_sec}.device="$_oif" 2>/dev/null
            fi
        done
    fi

    fw_delete_sections '^(Allow-WGOPilot-OVPN-Server-UDP|Allow-WGOPilot-OVPN-Server-TCP)$' >/dev/null
    uci -q delete firewall.wgopilot_ovpnsrv_tcp_redir

    local r_udp=$(uci add firewall rule)
    uci set firewall.${r_udp}.name="Allow-WGOPilot-OVPN-Server-UDP"
    uci set firewall.${r_udp}.src="$wan_z"
    uci set firewall.${r_udp}.proto="udp"
    uci set firewall.${r_udp}.dest_port="$udp_port"
    uci set firewall.${r_udp}.target="ACCEPT"
    reorder_wgserver_wan_rule "$r_udp"

    uci set firewall.wgopilot_ovpnsrv_tcp_redir="redirect"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.name="Allow-WGOPilot-OVPN-Stealth-TCP443"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.src="$wan_z"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.proto="tcp"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.src_dport="$tcp_ext_port"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.dest_port="$tcp_int_port"
    uci set firewall.wgopilot_ovpnsrv_tcp_redir.target="DNAT"

    commit_firewall 2>/dev/null
    if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; then
        apply_double_hop 1 >/dev/null 2>&1
    fi
    set_config_value "SERVER_OVPN_ENABLED" "1"
    ensure_wgserver_routing_rules
    sleep 1
    [ "${WGOPILOT_SILENT_NOTIFY:-0}" != "1" ] && [ -x "${HELPERS_DIR}/notification_manager.sh" ] && ("${HELPERS_DIR}/notification_manager.sh" --event SERVER_STATUS "OpenVPN Travel Server" "Inbound Travel Server for OpenVPN® started" &) >/dev/null 2>&1
    printf '{"status":"ok","ovpn_server_active":true,"udp_port":%d,"tcp_port":%d,"message":"Inbound Travel Server for OpenVPN® active on Stealth TCP :%d and Fast UDP :%d!"}\n' "$udp_port" "$tcp_ext_port" "$tcp_ext_port" "$udp_port"
    return 0
}

stop_ovpn_server() {
    local mode="${1:-}"
    if [ "$mode" != "restart" ] && [ "$mode" != "--force" ]; then
        local _active_adm=""
        if _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
            local _adm_ip="${_active_adm%%|*}"
            local _adm_nm="${_active_adm#*|}"
            case "$_adm_ip" in
                10.10.20.*|10.10.21.*)
                    local _msg="Travel Self-Lockout Guard: You are currently administering this router remotely through Inbound OpenVPN® peer '${_adm_nm}' (${_adm_ip}). Stopping the Inbound Travel Server for OpenVPN® would sever your remote connection."
                    printf '{"status":"error","message":"%s"}\n' "$(jesc "$_msg")"
                    return 1
                    ;;
            esac
        fi
    fi
    local _was_ovpn_up=0
    is_ovpn_server_active && _was_ovpn_up=1
    for _pf in "$OVPN_SRV_UDP_PID" "$OVPN_SRV_TCP_PID"; do
        if [ -f "$_pf" ]; then
            local _p=$(cat "$_pf" 2>/dev/null | tr -dc '0-9')
            [ -n "$_p" ] && kill "$_p" >/dev/null 2>&1 || true
            rm -f "$_pf"
        fi
    done
    for _opid in $(pidof openvpn 2>/dev/null); do
        if grep -qE "wgopilot_ovpnsrv_(udp|tcp)\.conf" "/proc/${_opid}/cmdline" 2>/dev/null; then
            kill "$_opid" >/dev/null 2>&1 || true
        fi
    done
    rm -f "$OVPN_SRV_UDP_CONF" "$OVPN_SRV_TCP_CONF" /tmp/wgopilot_ovpnsrv_udp.status /tmp/wgopilot_ovpnsrv_tcp.status 2>/dev/null
    if [ "$mode" != "restart" ]; then
        local z_sec=$(uci -q show firewall | awk -F'[.=]' "/\.name='wgserver'\$/ {print \$2; exit}")
        if [ -n "$z_sec" ]; then
            for _oif in "$OVPN_SRV_UDP_IFACE" "$OVPN_SRV_TCP_IFACE"; do
                uci -q del_list firewall.${z_sec}.device="$_oif" 2>/dev/null || true
            done
        fi
        fw_delete_sections '^(Allow-WGOPilot-OVPN-Server-UDP|Allow-WGOPilot-OVPN-Server-TCP)$' >/dev/null
        uci -q delete firewall.wgopilot_ovpnsrv_tcp_redir
        if ! is_server_active && { ! uci -q get network.wgserver >/dev/null 2>&1 || [ "$(get_config_value "SERVER_ENABLED" "0")" != "1" ]; }; then
            fw_delete_sections '^(Allow-WireGuard-Server|Allow-WGServer-DNS|Reject-WGServer-Router-Admin|Reject-WGServer-LAN-Forward|Reject-WGServer-RFC1918|wgserver)' >/dev/null
            fw_delete_type_where zone name wgserver >/dev/null
            fw_delete_type_where forwarding src wgserver >/dev/null
        fi
        commit_firewall 2>/dev/null
        set_config_value "SERVER_OVPN_ENABLED" "0"
        ensure_wgserver_routing_rules
        if [ "$_was_ovpn_up" = "1" ] && [ "${WGOPILOT_SILENT_NOTIFY:-0}" != "1" ] && [ -x "${HELPERS_DIR}/notification_manager.sh" ]; then
            ("${HELPERS_DIR}/notification_manager.sh" --event SERVER_STATUS "OpenVPN Travel Server" "Inbound Travel Server for OpenVPN® stopped" &) >/dev/null 2>&1
        fi
        echo '{"status":"ok","ovpn_server_active":false,"message":"Inbound Travel Server for OpenVPN® stopped."}'
    fi
    return 0
}

# Detect if the current admin session (SSH :22 or Web Cockpit :80/:443) is actively
# tunneling through an Inbound Server (wgserver or OpenVPN® tun_ovpnsrv*) peer IP
# (e.g. 10.10.10.x, 10.10.20.x, or 10.10.21.x).
# Prints "<peer_ip>|<peer_name>" and returns 0 when a remote travel admin session is active.
detect_active_wgserver_admin_peer() {
    [ "${WGOPILOT_FORCE_SERVER_ACTION:-0}" = "1" ] && return 1
    is_server_active || is_ovpn_server_active || return 1
    local srv_sub=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
    local net_prefix=$(printf '%s' "$srv_sub" | awk -F'.' '{print $1"."$2"."$3"."}')
    [ -z "$net_prefix" ] && net_prefix="10.10.10."
    local admin_ip=""
    if [ -n "${SSH_CLIENT:-}" ]; then
        local ssh_ip=$(printf '%s' "$SSH_CLIENT" | awk '{ip=$1; gsub(/^\[|\]$/, "", ip); if (tolower(ip) ~ /^::ffff:/) ip=substr(ip, 8); print ip}')
        case "$ssh_ip" in
            "${net_prefix}"*|10.10.20.*|10.10.21.*) admin_ip="$ssh_ip" ;;
        esac
    fi
    if [ -z "$admin_ip" ] && command -v netstat >/dev/null 2>&1; then
        admin_ip=$(netstat -tn 2>/dev/null | awk -v pfx="$net_prefix" '
            $6 == "ESTABLISHED" && $4 ~ /:(22|80|443)$/ {
                rip = $5
                sub(/:[0-9]+$/, "", rip)
                gsub(/^\[|\]$/, "", rip)
                if (tolower(rip) ~ /^::ffff:/) rip = substr(rip, 8)
                if (index(rip, pfx) == 1 || index(rip, "10.10.20.") == 1 || index(rip, "10.10.21.") == 1) {
                    print rip
                    exit
                }
            }
        ')
    fi
    if [ -z "$admin_ip" ] && command -v ss >/dev/null 2>&1; then
        admin_ip=$(ss -tn 2>/dev/null | awk -v pfx="$net_prefix" '
            $1 == "ESTAB" && $4 ~ /:(22|80|443)$/ {
                rip = $5
                sub(/:[0-9]+$/, "", rip)
                gsub(/^\[|\]$/, "", rip)
                if (tolower(rip) ~ /^::ffff:/) rip = substr(rip, 8)
                if (index(rip, pfx) == 1 || index(rip, "10.10.20.") == 1 || index(rip, "10.10.21.") == 1) {
                    print rip
                    exit
                }
            }
        ')
    fi
    [ -z "$admin_ip" ] && return 1
    local p_name=""
    case "$admin_ip" in
        10.10.20.*|10.10.21.*)
            local _sf=""
            for _sf in /tmp/wgopilot_ovpnsrv_tcp.status /tmp/wgopilot_ovpnsrv_udp.status; do
                [ -s "$_sf" ] || continue
                p_name=$(awk -F',' -v vip="$admin_ip" '
                    /^ROUTING TABLE/ { in_rt=1; next }
                    /^GLOBAL STATS/ || /^END/ { in_rt=0 }
                    in_rt && $1 == vip && $2 != "Common Name" {
                        gsub(/\r/, "", $2)
                        print $2
                        exit
                    }
                ' "$_sf" 2>/dev/null)
                [ -n "$p_name" ] && break
            done
            ;;
    esac
    if [ -z "$p_name" ] && [ -f "$SERVER_CLIENTS_DB" ]; then
        p_name=$(awk -F'|' -v ip="$admin_ip" '$2 == ip {print $1; exit}' "$SERVER_CLIENTS_DB" 2>/dev/null)
    fi
    printf '%s|%s\n' "$admin_ip" "${p_name:-$admin_ip}"
    return 0
}

# Lookup live Inbound OpenVPN® Server peer status across TCP (:443->:11940) and UDP (:1194)
# Outputs: "ovpn_tcp|RealAddr|BytesRx|BytesTx|ConnectedSince|VirtualIP" or "ovpn_udp|..." if connected
lookup_ovpn_server_peer_status() {
    local peer_cn="$1"
    [ -z "$peer_cn" ] && return 1
    local _sf _proto _line
    for _proto in ovpn_tcp ovpn_udp; do
        if [ "$_proto" = "ovpn_tcp" ]; then
            _sf="/tmp/wgopilot_ovpnsrv_tcp.status"
        else
            _sf="/tmp/wgopilot_ovpnsrv_udp.status"
        fi
        [ -s "$_sf" ] || continue
        _line=$(awk -F',' -v cn="$peer_cn" '
            { gsub(/\r/, "", $0) }
            /^Common Name,Real Address,Bytes Received,Bytes Sent,Connected Since/ { in_cl=1; in_rt=0; next }
            /^ROUTING TABLE/ { in_cl=0; in_rt=1; next }
            /^Virtual Address,Common Name/ { in_rt=1; next }
            /^GLOBAL STATS/ || /^END/ { in_cl=0; in_rt=0; next }
            /^CLIENT_LIST,/ && $2 == cn {
                ra=$3; vip=$4; sub(/\/.*/, "", vip)
                rx=($5+0); tx=($6+0); since=$8
                found=1
            }
            in_cl && $1 == cn {
                ra=$2; rx=($3+0); tx=($4+0); since=$5
                found=1
            }
            in_rt && $2 == cn {
                if ($1 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/) {
                    vip=$1; sub(/\/.*/, "", vip)
                }
            }
            END {
                if (found) printf "%s|%s|%s|%s|%s\n", ra, rx, tx, since, vip
            }
        ' "$_sf" 2>/dev/null)
        if [ -n "$_line" ]; then
            printf '%s|%s\n' "$_proto" "$_line"
            return 0
        fi
    done
    return 1
}

compute_masked_cidr() {
    local raw_cidr="$1"
    [ -z "$raw_cidr" ] && return 1
    if command -v cidr_network_addr >/dev/null 2>&1; then
        cidr_network_addr "$raw_cidr" 24
        return $?
    fi
    local ip="${raw_cidr%%/*}"
    local pfx="${raw_cidr#*/}"
    [ "$pfx" = "$raw_cidr" ] || [ -z "$pfx" ] && pfx="24"
    awk -v ip="$ip" -v pfx="$pfx" '
    BEGIN {
        n = split(ip, p, ".")
        m = int(pfx)
        if (n != 4 || m < 0 || m > 32) exit 1
        val = ((p[1] * 256 + p[2]) * 256 + p[3]) * 256 + p[4]
        size = 1
        for (i = 0; i < (32 - m); i++) size *= 2
        net = val - (val % size)
        o4 = net % 256; net = int(net / 256)
        o3 = net % 256; net = int(net / 256)
        o2 = net % 256; o1 = int(net / 256)
        printf "%d.%d.%d.%d/%d\n", o1, o2, o3, o4, m
    }'
}

validate_server_subnet_no_conflict() {
    local raw_cidrs="$1"
    [ -z "$raw_cidrs" ] && return 0

    local lan_cidr
    lan_cidr=$(get_lan_cidr 2>/dev/null)
    local wan_dev
    wan_dev=$(detect_wan_dev 2>/dev/null)
    local wan_cidr=""
    if [ -n "$wan_dev" ]; then
        wan_cidr=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet /{print $2}' | head -n1)
    fi

    local c
    for c in $(echo "$raw_cidrs" | tr ',' ' '); do
        [ -z "$c" ] && continue
        case "$c" in
            none|keep|-) continue ;;
            0.0.0.0/0|0.0.0.0|default)
                echo "❌ Subnet conflict: Default route ($c) cannot be used as server or client subnet." >&2
                return 1
                ;;
        esac

        if [ -n "$lan_cidr" ] && cidrs_overlap "$c" "$lan_cidr"; then
            echo "❌ Subnet conflict: Subnet $c overlaps with Router LAN ($lan_cidr)." >&2
            return 1
        fi

        if [ -n "$wan_cidr" ] && cidrs_overlap "$c" "$wan_cidr"; then
            echo "❌ Subnet conflict: Subnet $c overlaps with Physical WAN ($wan_cidr)." >&2
            return 1
        fi
    done
    return 0
}

acquire_srv_db_lock() {
    local ldir="/tmp/wgopilot_srv_clients.lock.d"
    local w=0
    while ! mkdir "$ldir" 2>/dev/null; do
        local stale=0 _holder_alive=0
        if [ -f "${ldir}/pid" ]; then
            local lpid=$(cat "${ldir}/pid" 2>/dev/null | tr -dc '0-9')
            if [ -n "$lpid" ]; then
                if kill -0 "$lpid" 2>/dev/null; then
                    _holder_alive=1
                else
                    stale=1
                fi
            fi
        fi
        if [ "$stale" -eq 0 ] && [ "$_holder_alive" -eq 0 ] && command -v date >/dev/null 2>&1; then
            local lmtime=$(date -r "$ldir" +%s 2>/dev/null | tr -dc '0-9')
            local now=$(date +%s 2>/dev/null | tr -dc '0-9')
            if [ -n "$lmtime" ] && [ -n "$now" ] && [ "$lmtime" -gt 0 ] && [ "$now" -gt 0 ] && [ "$(( now - lmtime ))" -ge 60 ]; then
                stale=1
            fi
        fi
        if [ "$stale" -eq 1 ]; then
            rm -rf "$ldir" 2>/dev/null
            mkdir "$ldir" 2>/dev/null && break
        fi
        w=$((w + 1))
        [ "$w" -ge 15 ] && return 1
        sleep 1
    done
    echo "$$" > "${ldir}/pid" 2>/dev/null
    _SRV_LOCK_HELD_BY_ME=1
    return 0
}

release_srv_db_lock() {
    rm -rf "/tmp/wgopilot_srv_clients.lock.d" 2>/dev/null || true
    _SRV_LOCK_HELD_BY_ME=0
}

# Return 0 if IPv4 is a globally routable public IPv4 address (not RFC1918, CGNAT 100.64/10, loopback, or link-local)
is_public_routable_ipv4() {
    local ip="$1"
    case "$ip" in
        [0-9]*.[0-9]*.[0-9]*.[0-9]*) ;;
        *) return 1 ;;
    esac
    case "$ip" in
        0.*|10.*|127.*|169.254.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*|22[4-9].*|2[3-5][0-9].*)
            return 1
            ;;
    esac
    return 0
}

# Format endpoint host for WireGuard Endpoint = <host>:<port> (brackets raw IPv6 literals automatically)
format_wg_endpoint_host() {
    local ep="${1#[}"
    ep="${ep%]}"
    case "$ep" in
        *:*) printf '[%s]' "$ep" ;;
        *)   printf '%s' "$ep" ;;
    esac
}

# Detect physical Global Unicast WAN IPv6 address (2000::/3, ignoring fe80:: link-local, fc00::/fd00:: ULA, and deprecated addresses)
detect_wan_ipv6() {
    local wan_dev
    wan_dev=$(detect_wan_dev 2>/dev/null)
    local ip6=""
    if command -v ubus >/dev/null 2>&1; then
        for _w6 in wan6 wan; do
            ip6=$(ubus call "network.interface.${_w6}" status 2>/dev/null | jsonfilter -e '@["ipv6-address"][*].address' 2>/dev/null | awk '/^[23][0-9a-fA-F]{3}:/ {print; exit}')
            [ -n "$ip6" ] && break
        done
    fi
    if [ -z "$ip6" ] && [ -n "$wan_dev" ]; then
        ip6=$(ip -6 addr show dev "$wan_dev" scope global 2>/dev/null | awk '/inet6 [23][0-9a-fA-F]{3}:/ && !/deprecated/ {sub(/\/.*/, "", $2); print $2; exit}')
    fi
    if [ -z "$ip6" ] && [ -n "$wan_dev" ] && command -v curl >/dev/null 2>&1; then
        ip6=$(curl -6 -s -m 3 --interface "$wan_dev" "https://[2606:4700:4700::1111]/cdn-cgi/trace" 2>/dev/null | awk -F= '/^ip=/ {print $2; exit}' | tr -d '\r\n ')
        case "$ip6" in
            [23][0-9a-fA-F]*:*) ;;
            *) ip6="" ;;
        esac
    fi
    if [ -n "$ip6" ]; then
        echo "$ip6" > /tmp/wgopilot_srv_wan_ip6 2>/dev/null
    elif [ -s /tmp/wgopilot_srv_wan_ip6 ]; then
        ip6=$(head -n1 /tmp/wgopilot_srv_wan_ip6 2>/dev/null | tr -d '\r\n ')
    fi
    [ -n "$ip6" ] && printf '%s\n' "$ip6"
}

# Probe true public external IPv4 strictly via physical WAN device (with Table 100 source-IP pin + DNS-free raw-IP fallback)
probe_physical_wan_public_ipv4() {
    local wan_dev="${1:-$(detect_wan_dev 2>/dev/null)}"
    local force_probe="${2:-}"
    [ -z "$wan_dev" ] && return 1

    # Honor 60s positive/negative probe cache unless forced; stale positive cache returns immediately + refreshes asynchronously
    if [ "${WGOPILOT_FORCE_WAN_PROBE:-0}" != "1" ] && [ "$force_probe" != "--force" ]; then
        if [ -s /tmp/wgopilot_srv_wan_ip ]; then
            local _cached_ip=$(head -n1 /tmp/wgopilot_srv_wan_ip 2>/dev/null | tr -d '\r\n ')
            if is_public_routable_ipv4 "$_cached_ip"; then
                local _pc_fresh=0
                if type is_cache_fresh >/dev/null 2>&1; then
                    is_cache_fresh "/tmp/wgopilot_srv_wan_ip" 60 5 && _pc_fresh=1
                else
                    local _pn=$(date +%s 2>/dev/null || echo 0) _pm=$(date -r /tmp/wgopilot_srv_wan_ip +%s 2>/dev/null || echo 0)
                    [ "$_pn" -gt 0 ] && [ "$_pm" -gt 0 ] && [ "$((_pn - _pm))" -lt 60 ] && _pc_fresh=1
                fi
                if [ "$_pc_fresh" -ne 1 ]; then
                    (
                        _wp_lock="/tmp/wgopilot_wan_probe.lock.d"
                        if ! mkdir "$_wp_lock" 2>/dev/null; then
                            _wp_pid=""
                            [ -f "${_wp_lock}/pid" ] && read -r _wp_pid < "${_wp_lock}/pid" 2>/dev/null
                            _wp_pid=$(printf '%s' "$_wp_pid" | tr -dc '0-9')
                            if [ -n "$_wp_pid" ] && ! kill -0 "$_wp_pid" 2>/dev/null; then
                                rm -rf "$_wp_lock" 2>/dev/null
                                mkdir "$_wp_lock" 2>/dev/null || exit 0
                            else
                                exit 0
                            fi
                        fi
                        _wp_sp=""
                        [ -r /proc/self/stat ] && read -r _wp_sp _ < /proc/self/stat 2>/dev/null || true
                        case "$_wp_sp" in ''|*[!0-9]*) _wp_sp="$$" ;; esac
                        printf '%s\n' "$_wp_sp" > "${_wp_lock}/pid" 2>/dev/null
                        trap 'rm -rf "$_wp_lock" 2>/dev/null' EXIT
                        trap 'rm -rf "$_wp_lock" 2>/dev/null; trap - EXIT; exit 130' INT
                        trap 'rm -rf "$_wp_lock" 2>/dev/null; trap - EXIT; exit 143' TERM
                        trap 'rm -rf "$_wp_lock" 2>/dev/null; trap - EXIT; exit 129' HUP
                        probe_physical_wan_public_ipv4 "$wan_dev" --force >/dev/null 2>&1 || true
                    ) </dev/null >/dev/null 2>&1 &
                fi
                printf '%s\n' "$_cached_ip"
                return 0
            fi
        fi
        if [ -s /tmp/wgopilot_srv_wan_ip.neg ]; then
            local _nc_fresh=0
            if type is_cache_fresh >/dev/null 2>&1; then
                is_cache_fresh "/tmp/wgopilot_srv_wan_ip.neg" 60 1 && _nc_fresh=1
            else
                local _nn=$(date +%s 2>/dev/null || echo 0) _nm=$(date -r /tmp/wgopilot_srv_wan_ip.neg +%s 2>/dev/null || echo 0)
                [ "$_nn" -gt 0 ] && [ "$_nm" -gt 0 ] && [ "$((_nn - _nm))" -lt 60 ] && _nc_fresh=1
            fi
            [ "$_nc_fresh" -eq 1 ] && return 1
        fi
    fi

    local wan_if_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    local tbl="${PBR_TABLE_ID:-100}"
    local _added_rule990=0
    if [ -n "$wan_if_ip" ]; then
        ensure_pbr_table_100 >/dev/null 2>&1
        if ! ip rule show 2>/dev/null | grep -q "from ${wan_if_ip} lookup ${tbl}"; then
            if ip rule add from "$wan_if_ip" lookup "$tbl" priority 990 2>/dev/null; then
                _added_rule990=1
            fi
        fi
    fi
    local ext_ip="" _is_cold=0 _probe_t0="" _probe_now=""
    if [ "${WGOPILOT_FORCE_WAN_PROBE:-0}" != "1" ] && [ "$force_probe" != "--force" ]; then
        _is_cold=1
        if [ -r /proc/uptime ]; then
            read -r _probe_t0 _ < /proc/uptime 2>/dev/null || true
            _probe_t0="${_probe_t0%%.*}"
            case "$_probe_t0" in ''|*[!0-9]*) _probe_t0="" ;; esac
        fi
    fi
    if command -v curl >/dev/null 2>&1 && [ -f /etc/ssl/certs/ca-certificates.crt ]; then
        # 1. Standard HTTPS public IP probes bound to physical WAN device (cold unforced capped at 2s)
        local _curl_m=3 _curl_ct=2
        [ "$_is_cold" -eq 1 ] && { _curl_m=2; _curl_ct=1; }
        for _url in "https://api.ipify.org" "https://ipv4.icanhazip.com" "https://checkip.amazonaws.com"; do
            if [ "$_is_cold" -eq 1 ] && [ -n "$_probe_t0" ] && [ -r /proc/uptime ]; then
                read -r _probe_now _ < /proc/uptime 2>/dev/null || true
                _probe_now="${_probe_now%%.*}"
                case "$_probe_now" in ''|*[!0-9]*) _probe_now="" ;; esac
                [ -n "$_probe_now" ] && [ $((_probe_now - _probe_t0)) -ge 2 ] 2>/dev/null && break
            fi
            ext_ip=$(curl -4 -s --connect-timeout "$_curl_ct" -m "$_curl_m" --interface "$wan_dev" "$_url" 2>/dev/null | tr -d '\r\n ')
            if is_public_routable_ipv4 "$ext_ip"; then
                break
            fi
            ext_ip=""
        done
        # 2. DNS-independent raw-IP fallback probe (succeeds even when dnsmasq / tunnel DNS is mid-transition!)
        if [ -z "$ext_ip" ]; then
            for _raw_url in "https://1.1.1.1/cdn-cgi/trace" "https://1.0.0.1/cdn-cgi/trace"; do
                if [ "$_is_cold" -eq 1 ] && [ -n "$_probe_t0" ] && [ -r /proc/uptime ]; then
                    read -r _probe_now _ < /proc/uptime 2>/dev/null || true
                    _probe_now="${_probe_now%%.*}"
                    case "$_probe_now" in ''|*[!0-9]*) _probe_now="" ;; esac
                    [ -n "$_probe_now" ] && [ $((_probe_now - _probe_t0)) -ge 2 ] 2>/dev/null && break
                fi
                ext_ip=$(curl -4 -s --connect-timeout "$_curl_ct" -m "$_curl_m" --interface "$wan_dev" "$_raw_url" 2>/dev/null | awk -F= '/^ip=/ {print $2; exit}' | tr -d '\r\n ')
                if is_public_routable_ipv4 "$ext_ip"; then
                    break
                fi
                ext_ip=""
            done
        fi
    fi
    if [ "$_added_rule990" -eq 1 ] && [ -n "$wan_if_ip" ]; then
        if ! is_server_active && ! is_ovpn_server_active; then
            ip rule del from "$wan_if_ip" lookup "$tbl" priority 990 2>/dev/null || true
        fi
    fi
    if is_public_routable_ipv4 "$ext_ip"; then
        echo "$ext_ip" > /tmp/wgopilot_srv_wan_ip 2>/dev/null
        rm -f /tmp/wgopilot_srv_wan_ip.neg 2>/dev/null
        printf '%s\n' "$ext_ip"
        return 0
    fi
    # 3. If the physical WAN interface itself holds a direct public IPv4 (Bridge-Mode Modem / PPPoE), use it directly
    if is_public_routable_ipv4 "$wan_if_ip"; then
        echo "$wan_if_ip" > /tmp/wgopilot_srv_wan_ip 2>/dev/null
        rm -f /tmp/wgopilot_srv_wan_ip.neg 2>/dev/null
        printf '%s\n' "$wan_if_ip"
        return 0
    fi
    echo "1" > /tmp/wgopilot_srv_wan_ip.neg 2>/dev/null
    return 1
}

# Detect physical WAN IP / endpoint for remote clients across all 6 WAN topologies (IPv4 + IPv6 + DDNS)
detect_external_endpoint() {
    load_config
    local cfg_ep
    cfg_ep=$(get_config_value "SERVER_ENDPOINT" "")
    if [ -n "$cfg_ep" ]; then
        echo "$cfg_ep"
        return 0
    fi
    local ddns_en=$(get_config_value "DDNS_ENABLED" "0")
    local ddns_dom=$(get_config_value "DDNS_DOMAIN" "")
    if [ "$ddns_en" = "1" ] && [ -n "$ddns_dom" ]; then
        echo "$ddns_dom"
        return 0
    fi

    local wan_dev
    wan_dev=$(detect_wan_dev 2>/dev/null)
    local wan_ip=""

    # 1. Probe true public IPv4 via physical WAN (with Table 100 pin + raw-IP 1.1.1.1 fallback)
    wan_ip=$(probe_physical_wan_public_ipv4 "$wan_dev" 2>/dev/null || true)

    # 2. If probe succeeded with a public IPv4, update cache. If probe timed out, preserve cached public IPv4!
    #    NEVER overwrite a cached public IPv4 (e.g. 198.51.100.42) with a local Double-NAT RFC1918 IP (e.g. 192.168.1.100)!
    if is_public_routable_ipv4 "$wan_ip"; then
        echo "$wan_ip" > /tmp/wgopilot_srv_wan_ip 2>/dev/null
    elif [ -s /tmp/wgopilot_srv_wan_ip ]; then
        local cached_wan
        cached_wan=$(head -n1 /tmp/wgopilot_srv_wan_ip 2>/dev/null | tr -d '\r\n ')
        if [ -n "$cached_wan" ] && [ "$cached_wan" != "127.0.0.1" ]; then
            wan_ip="$cached_wan"
        fi
    fi

    # 3. Only if no public IPv4 was probed or cached: check if CGNAT + Global IPv6 exists, else fall back to WAN interface IP
    if [ -z "$wan_ip" ]; then
        local local_wan_ip=""
        [ -n "$wan_dev" ] && local_wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
        if [ -z "$local_wan_ip" ] && command -v ubus >/dev/null 2>&1; then
            local_wan_ip=$(ubus call network.interface.wan status 2>/dev/null | jsonfilter -e '@["ipv4-address"][0].address' 2>/dev/null)
        fi
        case "$local_wan_ip" in
            100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
                local g_ip6=$(detect_wan_ipv6 2>/dev/null)
                if [ -n "$g_ip6" ]; then
                    wan_ip="$g_ip6"
                else
                    wan_ip="$local_wan_ip"
                fi
                ;;
            *)
                wan_ip="$local_wan_ip"
                ;;
        esac
    fi

    echo "${wan_ip:-127.0.0.1}"
}

# Select a conflict-free initial SERVER_SUBNET only when unconfigured and clients.db is empty
select_initial_server_subnet() {
    local persist_mode="${1:-}"
    local def_sub="${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}"
    local cfg_file="${CONF_FILE:-/etc/wgopilot.conf}"
    local saved_sub=""
    if [ -f "$cfg_file" ] && grep -q '^SERVER_SUBNET=' "$cfg_file" 2>/dev/null; then
        saved_sub=$(get_config_value "SERVER_SUBNET" "")
    fi
    if [ -n "$saved_sub" ]; then
        echo "$saved_sub"
        return 0
    fi
    if [ -s "$SERVER_CLIENTS_DB" ]; then
        echo "$(get_config_value "SERVER_SUBNET" "$def_sub")"
        return 0
    fi

    local live_routes
    live_routes=$(ip -4 route show 2>/dev/null | awk '$1 != "default" && $0 !~ /dev wgserver/ && $1 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/ {print $1}')
    local cand rt conflict
    for cand in "$def_sub" "10.29.10.1/24" "10.77.10.1/24" "172.27.10.1/24"; do
        validate_server_subnet_no_conflict "$cand" >/dev/null 2>&1 || continue
        conflict=0
        for rt in $live_routes; do
            if cidrs_overlap "$cand" "$rt"; then
                conflict=1
                break
            fi
        done
        if [ "$conflict" -eq 0 ]; then
            [ "$persist_mode" = "--persist" ] && set_config_value "SERVER_SUBNET" "$cand"
            echo "$cand"
            return 0
        fi
    done
    echo "$def_sub"
    return 0
}

# Assign the next sequential client IP from the server subnet (e.g. 10.10.10.X)
get_next_client_ip() {
    load_config
    local subnet
    subnet=$(select_initial_server_subnet)
    local base_ip="${subnet%%/*}"
    local net_prefix="${base_ip%.*}"
    local gw_host=$(printf '%s' "${base_ip##*.}" | tr -dc '0-9')
    [ -z "$gw_host" ] && gw_host=1

    # Collect all IPs already assigned in SERVER_CLIENTS_DB plus any active DHCP leases
    # (in case an admin ever configured a subnet near LAN DHCP)
    local used_ips=" ${base_ip} "
    if [ -f "$SERVER_CLIENTS_DB" ]; then
        local db_ips
        db_ips=$(awk -F'|' 'NF>=2 && $2!="" {gsub(/\/[0-9]+$/, "", $2); print $2}' "$SERVER_CLIENTS_DB" 2>/dev/null | tr '\n' ' ')
        used_ips="${used_ips}${db_ips} "
    fi
    if [ -f /tmp/dhcp.leases ]; then
        local dhcp_ips
        dhcp_ips=$(awk '{print $3}' /tmp/dhcp.leases 2>/dev/null | tr '\n' ' ')
        used_ips="${used_ips}${dhcp_ips} "
    fi

    # Scan .2 through .254 for the first unused host IP (reusing freed slots and preventing .254 collisions)
    local cand=2
    while [ "$cand" -le 254 ]; do
        if [ "$cand" -ne "$gw_host" ]; then
            local cand_ip="${net_prefix}.${cand}"
            case "$used_ips" in
                *" ${cand_ip} "*) ;;
                *)
                    echo "$cand_ip"
                    return 0
                    ;;
            esac
        fi
        cand=$((cand + 1))
    done

    return 1
}

# Normalize client fields and auto-pause any expired temporary peers
check_expired_clients() {
    [ ! -s "$SERVER_CLIENTS_DB" ] && return 0
    if command -v acquire_srv_db_lock >/dev/null 2>&1; then
        acquire_srv_db_lock || return 0
    else
        local exp_lock="/tmp/wgopilot_srv_clients.lock.d"
        if ! mkdir "$exp_lock" 2>/dev/null; then
            local lpid=""
            [ -f "$exp_lock/pid" ] && read -r lpid < "$exp_lock/pid" 2>/dev/null
            if [ -z "$lpid" ] || ! kill -0 "$lpid" 2>/dev/null; then
                rm -rf "$exp_lock" 2>/dev/null
                mkdir "$exp_lock" 2>/dev/null || return 0
            else
                return 0
            fi
        fi
        echo "$$" > "$exp_lock/pid" 2>/dev/null
    fi
    local now=$(date +%s 2>/dev/null || echo 0)
    local tmp_db="${SERVER_CLIENTS_DB}.tmp.$$"
    local changed=0 _db_u=$(umask)
    umask 077
    rm -f "$tmp_db" 2>/dev/null
    : > "$tmp_db"
    chmod 600 "$tmp_db" 2>/dev/null
    umask "$_db_u"

    while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
        [ -z "$c_name" ] && continue
        [ "$c_en" = "0" ] || c_en="1"
        c_exp=$(echo "${c_exp:-0}" | tr -dc '0-9')
        [ -z "$c_exp" ] && c_exp=0
        c_sub=$(echo "$c_sub" | tr -cd '0-9./, ')

        if [ "$c_en" = "1" ] && [ "$c_exp" -gt 0 ] && [ "$now" -ge "$c_exp" ]; then
            c_en="0"
            changed=1
            if [ -n "$c_pk" ] && is_server_active; then
                wg set wgserver peer "$c_pk" remove 2>/dev/null
                for cidr in $(echo "$c_sub" | tr ',' ' '); do
                    [ -n "$cidr" ] && ip route del "$cidr" dev wgserver 2>/dev/null
                done
            fi
            if [ -n "$c_pk" ]; then
                local peers=$(uci -q show network | grep '=wireguard_wgserver' | cut -d'.' -f2 | cut -d'=' -f1)
                for p in $peers; do
                    if [ "$(uci -q get network.${p}.public_key)" = "$c_pk" ]; then
                        uci -q delete network.${p}
                        break
                    fi
                done
            fi
            if [ -d "${OVPN_SRV_CLIENTS_DIR:-/etc/wgopilot/server/ovpn/clients}" ] || [ -d "${OVPN_SRV_DIR:-/etc/wgopilot/server/ovpn}" ]; then
                local _ov_cdir="${OVPN_SRV_CLIENTS_DIR:-/etc/wgopilot/server/ovpn/clients}"
                rm -f "${_ov_cdir}/${c_name}.ovpn" "${_ov_cdir}/${c_name}-tcp443.ovpn" "${_ov_cdir}/${c_name}-udp1194.ovpn" 2>/dev/null
                local _ccd_d="${OVPN_SRV_DIR:-/etc/wgopilot/server/ovpn}/ccd"
                mkdir -p "$_ccd_d" 2>/dev/null
                ( umask 077; printf 'disable\n' > "${_ccd_d}/${c_name}.tmp.$$" 2>/dev/null && chmod 600 "${_ccd_d}/${c_name}.tmp.$$" 2>/dev/null && mv -f "${_ccd_d}/${c_name}.tmp.$$" "${_ccd_d}/${c_name}" 2>/dev/null ) || rm -f "${_ccd_d}/${c_name}.tmp.$$" 2>/dev/null
            fi
            type log_autopilot_event >/dev/null 2>&1 && log_autopilot_event "INFO" "wgserver:${c_name}" "Temporary Inbound Server peer expired and paused"
            type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "notice" "WGSERVER_EXPIRED" "Peer '${c_name}' (${c_ip}) expired and was automatically paused"
            if [ "$(get_config_value "PEER_NOTIFY_ENABLED" "0")" = "1" ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                (sh "${HELPERS_DIR}/notification_manager.sh" --event SERVER_STATUS "Peer ${c_name}" "Inbound peer '${c_name}' access expired and was automatically paused" &) >/dev/null 2>&1
            fi
        fi
        echo "${c_name}|${c_ip}|${c_pk}|${c_psk}|${c_date}|${c_en}|${c_exp}|${c_sub}" >> "$tmp_db"
    done < "$SERVER_CLIENTS_DB"

    if [ $changed -eq 1 ] && [ -f "$tmp_db" ]; then
        uci commit network 2>/dev/null
        mv -f "$tmp_db" "$SERVER_CLIENTS_DB" 2>/dev/null || rm -f "$tmp_db" 2>/dev/null
        chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null
    else
        rm -f "$tmp_db" 2>/dev/null
    fi
    unset -v c_psk
    if command -v release_srv_db_lock >/dev/null 2>&1; then
        release_srv_db_lock
    else
        rm -rf "/tmp/wgopilot_srv_clients.lock.d" 2>/dev/null || true
    fi
    return 0
}

# Start WireGuard server interface & firewall rules
start_server() {
    load_config
    ensure_server_keys
    check_expired_clients
    local priv
    priv=$(get_server_privkey)
    if [ -z "$priv" ]; then
        unset -v priv
        echo "❌ Failed to generate server key."
        return 1
    fi

    local port
    port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}")
    local subnet
    subnet=$(select_initial_server_subnet --persist)

    echo "⏳ Configuring 'wgserver' interface..."

    # Configure interface in UCI
    uci -q delete network.wgserver
    uci set network.wgserver=interface
    uci set network.wgserver.proto='wireguard'
    uci set network.wgserver.private_key="$priv"
    unset -v priv
    uci set network.wgserver.listen_port="$port"
    uci set network.wgserver.addresses="$subnet"

    # Purge stale wireguard_wgserver peers in UCI (index-shift safe)
    net_delete_type wireguard_wgserver >/dev/null

    # Re-inject known enabled clients from database into UCI
    if [ -f "$SERVER_CLIENTS_DB" ]; then
        while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
            [ -z "$c_name" ] || [ -z "$c_pk" ] || [ -z "$c_ip" ] && continue
            [ "$c_en" = "0" ] && continue
            local p_aips="${c_ip}/32"
            c_sub=$(echo "$c_sub" | tr -cd '0-9./ ')
            [ -n "$c_sub" ] && p_aips="${c_ip}/32 ${c_sub}"
            local p_id
            p_id=$(uci add network wireguard_wgserver)
            uci set network.${p_id}.description="$c_name"
            uci set network.${p_id}.public_key="$c_pk"
            [ -n "$c_psk" ] && uci set network.${p_id}.preshared_key="$c_psk"
            uci set network.${p_id}.allowed_ips="$p_aips"
            uci set network.${p_id}.route_allowed_ips='1'
        done < "$SERVER_CLIENTS_DB"
        unset -v c_psk
    fi

    uci commit network

    echo "🛡️ Configuring firewall for 'wgserver'..."
    local wan_z
    wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    wan_z="${wan_z:-wan}"
    local lan_z
    lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    lan_z="${lan_z:-lan}"

    # 1. Clean existing server firewall rules (index-shift safe)
    fw_delete_sections '^(Allow-WireGuard-Server|wgserver)' >/dev/null
    fw_delete_type_where zone name wgserver >/dev/null
    fw_delete_type_where forwarding src wgserver >/dev/null

    # 2. Add WAN inbound rule for server listen port (placed before any custom catch-all WAN DROP rules)
    local r_id
    r_id=$(uci add firewall rule)
    uci set firewall.${r_id}.name="Allow-WireGuard-Server"
    uci set firewall.${r_id}.src="$wan_z"
    uci set firewall.${r_id}.proto="udp"
    uci set firewall.${r_id}.dest_port="$port"
    uci set firewall.${r_id}.target="ACCEPT"
    reorder_wgserver_wan_rule "$r_id"

    # 3. Add firewall zone for wgserver
    local z_id
    z_id=$(uci add firewall zone)
    uci set firewall.${z_id}.name="wgserver"
    uci set firewall.${z_id}.network="wgserver"
    uci set firewall.${z_id}.input="ACCEPT"
    uci set firewall.${z_id}.output="ACCEPT"
    uci set firewall.${z_id}.forward="REJECT"
    uci set firewall.${z_id}.masq="1"
    uci set firewall.${z_id}.mtu_fix="1"
    if is_ovpn_server_active || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
        for _oif in "$OVPN_SRV_UDP_IFACE" "$OVPN_SRV_TCP_IFACE"; do
            uci -q add_list firewall.${z_id}.device="$_oif" 2>/dev/null || true
        done
    fi

    # 4. Add forwarding from wgserver to lan (Access home devices) unless Guest LAN Isolation is active
    if [ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" = "1" ]; then
        local r_dns
        r_dns=$(uci add firewall rule)
        uci set firewall.${r_dns}.name="Allow-WGServer-DNS"
        uci set firewall.${r_dns}.src="wgserver"
        uci set firewall.${r_dns}.proto="tcp udp"
        uci set firewall.${r_dns}.dest_port="53"
        uci set firewall.${r_dns}.target="ACCEPT"

        local r_adm
        r_adm=$(uci add firewall rule)
        uci set firewall.${r_adm}.name="Reject-WGServer-Router-Admin"
        uci set firewall.${r_adm}.src="wgserver"
        uci set firewall.${r_adm}.proto="tcp udp"
        uci set firewall.${r_adm}.target="REJECT"

        local r_lan
        r_lan=$(uci add firewall rule)
        uci set firewall.${r_lan}.name="Reject-WGServer-LAN-Forward"
        uci set firewall.${r_lan}.src="wgserver"
        uci set firewall.${r_lan}.dest="$lan_z"
        uci set firewall.${r_lan}.target="REJECT"
        _apply_wgserver_rfc1918_reject_rules "$wan_z"
    else
        local f_lan
        f_lan=$(uci add firewall forwarding)
        uci set firewall.${f_lan}.name="wgserver-to-lan"
        uci set firewall.${f_lan}.src="wgserver"
        uci set firewall.${f_lan}.dest="$lan_z"
    fi

    # 5. Add forwarding from wgserver to wan (Internet access)
    local f_wan
    f_wan=$(uci add firewall forwarding)
    uci set firewall.${f_wan}.name="wgserver-to-wan"
    uci set firewall.${f_wan}.src="wgserver"
    uci set firewall.${f_wan}.dest="$wan_z"

    # 6. Add forwarding from wgserver to outbound VPN zone if outbound VPN exists (WireGuard® or OpenVPN®)
    local out_if="${INTERFACE:-$(detect_interface)}"
    local out_vz="" out_vz_ok=0
    out_vz=$(detect_vpn_firewall_zone "$out_if") && out_vz_ok=1
    if uci -q get network.${out_if} >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ] || [ "$out_vz_ok" -eq 1 ]; then
        local f_vpn
        f_vpn=$(uci add firewall forwarding)
        uci set firewall.${f_vpn}.name="wgserver-to-wgopilot"
        uci set firewall.${f_vpn}.src="wgserver"
        uci set firewall.${f_vpn}.dest="${out_vz:-wgopilot}"
    fi

    commit_firewall 2>/dev/null

    # Honor persisted Double-Hop preference (remote clients exit via VPN only)
    if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; then
        apply_double_hop 1 >/dev/null 2>&1
    fi

    echo "🔄 Bringing up 'wgserver' interface..."
    ifup wgserver 2>/dev/null
    sleep 2

    # Install Site-to-Site subnet routes for any enabled peers with remote LAN CIDRs
    if [ -f "$SERVER_CLIENTS_DB" ]; then
        while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
            [ "$c_en" = "0" ] && continue
            c_sub=$(echo "$c_sub" | tr -cd '0-9./ ')
            for cidr in $c_sub; do
                [ -n "$cidr" ] && ip route replace "$cidr" dev wgserver 2>/dev/null
            done
        done < "$SERVER_CLIENTS_DB"
        unset -v c_psk
    fi

    set_config_value "SERVER_ENABLED" "1"
    ensure_wgserver_routing_rules
    type apply_remote_guard_rules >/dev/null 2>&1 && apply_remote_guard_rules >/dev/null 2>&1
    type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "WGSERVER_UP" "Inbound Server (WireGuard®) active on UDP port ${port} (${subnet})"

    if is_server_active; then
        if [ "${WGOPILOT_SILENT_NOTIFY:-0}" != "1" ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
            sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "SERVER_STATUS" "Inbound Server (wgserver)" "🟢 Online (UDP ${port}, ${subnet})" >/dev/null 2>&1 &
        fi
        echo "✓ Inbound Server (WireGuard®) started"
        echo "  Port: ${port} (${subnet})"
        return 0
    else
        echo "⚠️ Interface active, awaiting peers."
        return 0
    fi
}

# Stop WireGuard server interface & firewall rules
# Ensure inbound wgserver handshakes & return traffic route via physical WAN (Table 100)
# while respecting Double-Hop (wgserver -> wgopilot) vs Standard (wgserver -> wan) policy
ensure_wgserver_routing_rules() {
    ensure_pbr_table_100
    local tbl="${PBR_TABLE_ID:-100}"
    local s_port=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
    [ -z "$s_port" ] && s_port=51821
    local ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
    local fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
    local rg_en=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
    local wan_dev=$(detect_wan_dev 2>/dev/null)
    local wan_ip=""
    [ -n "$wan_dev" ] && wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    local lan_sub
    lan_sub=$(get_lan_cidr)

    for prio in 988 989 990 991 992 994 995; do
        while ip rule del priority "$prio" 2>/dev/null; do :; done
        while ip -6 rule del priority "$prio" 2>/dev/null; do :; done
    done

    if is_server_active || is_ovpn_server_active; then
        # Table 100 inbound/double-hop priority map:
        #   988 : WAN link subnet -> Table 100 (keeps upstream ISP gateway/DHCP outside VPN)
        #   989 : Server tunnel subnets (wgserver + OVPN 10.10.20/21) -> main (peer return traffic)
        #   990 : WAN IP source -> Table 100 (local sockets bound to physical WAN IP)
        #   991-992 : iif lo sport rules -> Table 100 (pins UDP/TCP handshakes to WAN even with OVPN def1/Double-Hop)
        #   994-995 : Standard (SERVER_DOUBLE_HOP=0) client egress (LAN->main unless isolated; internet->Table 100)
        local wan_sub=""
        [ -n "$wan_dev" ] && wan_sub=$(ip -4 route show dev "$wan_dev" scope link 2>/dev/null | awk '/\// {print $1; exit}')
        if [ -n "$wan_sub" ] && _srv_is_rfc1918_cidr "$wan_sub"; then
            ip rule add to "$wan_sub" lookup "$tbl" priority 988 2>/dev/null
        fi
        local srv_sub_cfg=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
        local srv_net
        srv_net=$(compute_masked_cidr "$srv_sub_cfg" 2>/dev/null)
        [ -n "$srv_net" ] && ip rule add to "$srv_net" lookup main priority 989 2>/dev/null
        if is_ovpn_server_active; then
            ip rule add to 10.10.20.0/24 lookup main priority 989 2>/dev/null
            ip rule add to 10.10.21.0/24 lookup main priority 989 2>/dev/null
            ip rule add iif lo ipproto udp sport "$ovpn_udp_p" lookup "$tbl" priority 991 2>/dev/null
            ip rule add iif lo ipproto tcp sport 11940 lookup "$tbl" priority 991 2>/dev/null
            ip -6 rule add iif lo ipproto udp sport "$ovpn_udp_p" lookup main priority 991 2>/dev/null || true
            ip -6 rule add iif lo ipproto tcp sport 11940 lookup main priority 991 2>/dev/null || true
        fi
        [ -n "$wan_ip" ] && ip rule add from "$wan_ip" lookup "$tbl" priority 990 2>/dev/null
        ip rule add iif lo ipproto udp sport "$s_port" lookup "$tbl" priority 991 2>/dev/null
        ip -6 rule add iif lo ipproto udp sport "$s_port" lookup main priority 991 2>/dev/null || true
        if [ "$rg_en" = "1" ] && [ -n "$fb_port" ] && [ "$fb_port" != "$s_port" ]; then
            ip rule add iif lo ipproto udp sport "$fb_port" lookup "$tbl" priority 992 2>/dev/null
            ip -6 rule add iif lo ipproto udp sport "$fb_port" lookup main priority 992 2>/dev/null || true
        fi
        if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" != "1" ]; then
            if [ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" != "1" ]; then
                [ -n "$lan_sub" ] && ip rule add iif wgserver to "$lan_sub" lookup main priority 994 2>/dev/null
                if is_ovpn_server_active && [ -n "$lan_sub" ]; then
                    ip rule add iif "$OVPN_SRV_UDP_IFACE" to "$lan_sub" lookup main priority 994 2>/dev/null
                    ip rule add iif "$OVPN_SRV_TCP_IFACE" to "$lan_sub" lookup main priority 994 2>/dev/null
                fi
            fi
            ip rule add iif wgserver lookup "$tbl" priority 995 2>/dev/null
            if is_ovpn_server_active; then
                ip rule add iif "$OVPN_SRV_UDP_IFACE" lookup "$tbl" priority 995 2>/dev/null
                ip rule add iif "$OVPN_SRV_TCP_IFACE" lookup "$tbl" priority 995 2>/dev/null
            fi
        fi
        if [ -s "$SERVER_CLIENTS_DB" ]; then
            while IFS='|' read -r _cn _cip _cpk _cpsk _cd _cen _cexp _csub || [ -n "$_cn" ]; do
                [ "$_cen" = "0" ] && continue
                for cidr in $(echo "$_csub" | tr ',' ' '); do
                    [ -n "$cidr" ] && ip route replace "$cidr" dev wgserver 2>/dev/null
                done
            done < "$SERVER_CLIENTS_DB"
        fi
    fi
    apply_ks_conntrack_guard --force >/dev/null 2>&1
}

stop_server() {
    local _active_adm=""
    if [ "${1:-}" != "--force" ] && _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
        local _adm_ip="${_active_adm%%|*}"
        local _adm_nm="${_active_adm#*|}"
        echo "❌ Travel Self-Lockout Guard: You are currently administering this router remotely through Inbound Server peer '${_adm_nm}' (${_adm_ip}). Stopping 'wgserver' would sever your remote connection."
        return 1
    fi
    local _was_wg_up=0
    is_server_active && _was_wg_up=1
    echo "⏳ Stopping 'wgserver' interface..."
    ifdown wgserver 2>/dev/null
    sleep 1

    # Remove interface and peers from UCI
    uci -q delete network.wgserver
    net_delete_type wireguard_wgserver >/dev/null
    uci commit network 2>/dev/null

    echo "🧹 Removing server firewall rules..."
    uci -q delete firewall.wgopilot_rg_redir
    if is_ovpn_server_active; then
        local z_sec=$(uci -q show firewall | awk -F'[.=]' "/\.name='wgserver'\$/ {print \$2; exit}")
        if [ -n "$z_sec" ]; then
            uci -q del_list firewall.${z_sec}.network="wgserver" 2>/dev/null || true
            local _rem_net=$(uci -q get firewall.${z_sec}.network 2>/dev/null)
            if [ "$_rem_net" = "wgserver" ]; then
                uci -q delete firewall.${z_sec}.network 2>/dev/null || true
            fi
        fi
        fw_delete_sections '^Allow-WireGuard-Server$' >/dev/null
        commit_firewall 2>/dev/null
        ensure_wgserver_routing_rules
    else
        for prio in 988 989 990 991 992 993 994 995; do
            while ip rule del priority "$prio" 2>/dev/null; do :; done
        done
        for prio in 991 992; do
            while ip -6 rule del priority "$prio" 2>/dev/null; do :; done
        done
        fw_delete_sections '^(Allow-WireGuard-Server|Allow-WGServer-DNS|Reject-WGServer-Router-Admin|Reject-WGServer-LAN-Forward|Reject-WGServer-RFC1918|wgserver)' >/dev/null
        fw_delete_type_where zone name wgserver >/dev/null
        fw_delete_type_where forwarding src wgserver >/dev/null
        commit_firewall 2>/dev/null
    fi

    set_config_value "SERVER_ENABLED" "0"
    if [ "$_was_wg_up" = "1" ] && [ "${WGOPILOT_SILENT_NOTIFY:-0}" != "1" ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
        sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "SERVER_STATUS" "Inbound Server (wgserver)" "🛑 Offline (Maintenance)" >/dev/null 2>&1 &
    fi
    echo "✓ Inbound Server stopped and cleaned."
    return 0
}

_srv_is_rfc1918_cidr() {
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

_apply_wgserver_rfc1918_reject_rules() {
    local _wz="${1:-$(detect_wan_firewall_zone 2>/dev/null)}"
    [ -z "$_wz" ] && _wz="wan"
    local _cidr _r
    for _cidr in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16; do
        _r=$(uci add firewall rule)
        uci set firewall.${_r}.name="Reject-WGServer-RFC1918"
        uci set firewall.${_r}.src="wgserver"
        uci set firewall.${_r}.dest="$_wz"
        uci set firewall.${_r}.dest_ip="$_cidr"
        uci set firewall.${_r}.target="REJECT"
    done
}

# Guest LAN Isolation (Internet-Only Guest VPN + optional UDP :443)
apply_isolate_lan() {
    local mode="$1"        # 1 = enable, 0 = disable
    local use_p443="${2:-1}"
    load_config
    local lan_z wan_z f r_adm port_changed=0
    lan_z=$(detect_lan_firewall_zone 2>/dev/null)
    lan_z="${lan_z:-lan}"
    wan_z=$(detect_wan_firewall_zone 2>/dev/null)
    wan_z="${wan_z:-wan}"

    if [ "$mode" = "1" ] || [ "$mode" = "on" ] || [ "$mode" = "true" ]; then
        local _active_adm=""
        if _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
            local _adm_ip="${_active_adm%%|*}"
            local _adm_nm="${_active_adm#*|}"
            ISOLATE_LAN_ERR="Travel Self-Lockout Guard: You are currently administering the router remotely via Inbound Server peer '${_adm_nm}' (${_adm_ip}). Guest LAN Isolation blocks router admin (SSH/Web Cockpit) and LAN access from wgserver peers."
            return 1
        fi
        set_config_value "SERVER_ISOLATE_LAN" "1"
        if [ "$use_p443" = "1" ] || [ "$use_p443" = "true" ]; then
            local cur_p
            cur_p=$(get_config_value "SERVER_PORT" "51821")
            if [ "$cur_p" != "443" ]; then
                set_config_value "PREV_SERVER_PORT" "$cur_p"
                set_config_value "SERVER_PORT" "443"
                port_changed=1
                sync_server_client_confs >/dev/null 2>&1
            fi
        fi
        if is_server_active || is_ovpn_server_active; then
            if [ "$port_changed" = "1" ] && is_server_active; then
                WGOPILOT_SILENT_NOTIFY=1 start_server >/dev/null 2>&1
            else
                fw_delete_sections '^wgserver-to-lan$' >/dev/null
                fw_delete_sections '^(Allow-WGServer-DNS|Reject-WGServer-Router-Admin|Reject-WGServer-LAN-Forward|Reject-WGServer-RFC1918)$' >/dev/null
                local r_dns
                r_dns=$(uci add firewall rule)
                uci set firewall.${r_dns}.name="Allow-WGServer-DNS"
                uci set firewall.${r_dns}.src="wgserver"
                uci set firewall.${r_dns}.proto="tcp udp"
                uci set firewall.${r_dns}.dest_port="53"
                uci set firewall.${r_dns}.target="ACCEPT"

                r_adm=$(uci add firewall rule)
                uci set firewall.${r_adm}.name="Reject-WGServer-Router-Admin"
                uci set firewall.${r_adm}.src="wgserver"
                uci set firewall.${r_adm}.proto="tcp udp"
                uci set firewall.${r_adm}.target="REJECT"

                local r_lan
                r_lan=$(uci add firewall rule)
                uci set firewall.${r_lan}.name="Reject-WGServer-LAN-Forward"
                uci set firewall.${r_lan}.src="wgserver"
                uci set firewall.${r_lan}.dest="$lan_z"
                uci set firewall.${r_lan}.target="REJECT"
                _apply_wgserver_rfc1918_reject_rules "$wan_z"
                ensure_wgserver_routing_rules
                commit_firewall 2>/dev/null
            fi
            if is_ovpn_server_active; then
                WGOPILOT_SILENT_NOTIFY=1 start_ovpn_server >/dev/null 2>&1
            fi
        fi
    else
        set_config_value "SERVER_ISOLATE_LAN" "0"
        local cur_p prev_p
        cur_p=$(get_config_value "SERVER_PORT" "51821")
        prev_p=$(get_config_value "PREV_SERVER_PORT" "" | tr -dc '0-9')
        if [ "$cur_p" = "443" ] && [ -n "$prev_p" ] && [ "$prev_p" -ge 1 ] 2>/dev/null && [ "$prev_p" -le 65535 ] 2>/dev/null && [ "$prev_p" != "443" ]; then
            set_config_value "SERVER_PORT" "$prev_p"
            set_config_value "PREV_SERVER_PORT" ""
            port_changed=1
            sync_server_client_confs >/dev/null 2>&1
        elif [ -n "$prev_p" ]; then
            set_config_value "PREV_SERVER_PORT" ""
        fi
        if is_server_active || is_ovpn_server_active; then
            if [ "$port_changed" = "1" ] && is_server_active; then
                WGOPILOT_SILENT_NOTIFY=1 start_server >/dev/null 2>&1
            else
                fw_delete_sections '^(Allow-WGServer-DNS|Reject-WGServer-Router-Admin|Reject-WGServer-LAN-Forward|Reject-WGServer-RFC1918)$' >/dev/null
                if ! uci -q show firewall | grep -q "name='wgserver-to-lan'"; then
                    f=$(uci add firewall forwarding)
                    uci set firewall.${f}.name="wgserver-to-lan"
                    uci set firewall.${f}.src="wgserver"
                    uci set firewall.${f}.dest="$lan_z"
                fi
                ensure_wgserver_routing_rules
                commit_firewall 2>/dev/null
            fi
            if is_ovpn_server_active; then
                WGOPILOT_SILENT_NOTIFY=1 start_ovpn_server >/dev/null 2>&1
            fi
        fi
    fi
    return 0
}

# Double-Hop (Travel & Remote Access via VPN): remote clients exit ONLY through the
# commercial tunnel. Removing wgserver->wan forwarding makes this fail-closed:
# if the tunnel drops, remote client internet access stops instead of leaking.
apply_double_hop() {
    local mode="$1"   # 1 = enable, 0 = disable
    local lan_z wan_z f
    local out_if="${INTERFACE:-$(detect_interface)}"
    local out_vz=$(detect_vpn_firewall_zone "$out_if")

    # Server not running: no 'wgserver' firewall zone exists yet. Persist the
    # preference only; start_server applies it once the zone is created.
    local _has_out_vpn=0
    if uci -q get network.${out_if} >/dev/null 2>&1 || [ -d /sys/class/net/tun_ovpn ] || [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "wg")" = "ovpn" ] || [ -n "$(uci -q get firewall.wgopilot.device 2>/dev/null)" ]; then
        _has_out_vpn=1
    fi
    if ! is_server_active && ! is_ovpn_server_active; then
        if [ "$mode" = "1" ] && [ "$_has_out_vpn" -eq 0 ]; then
            echo "❌ No outbound VPN interface (${out_if}) configured; cannot enable Double-Hop."
            return 1
        fi
        set_config_value "SERVER_DOUBLE_HOP" "$([ "$mode" = "1" ] && echo 1 || echo 0)"
        return 0
    fi

    if [ "$mode" = "1" ]; then
        if [ "$_has_out_vpn" -eq 0 ]; then
            echo "❌ No outbound VPN interface (${out_if}) configured; cannot enable Double-Hop."
            return 1
        fi
        # Ensure wgserver -> outbound VPN zone forwarding exists
        if ! uci -q show firewall | grep -q "name='wgserver-to-wgopilot'"; then
            f=$(uci add firewall forwarding)
            uci set firewall.${f}.name="wgserver-to-wgopilot"
            uci set firewall.${f}.src="wgserver"
            uci set firewall.${f}.dest="${out_vz:-wgopilot}"
        fi
        # Remove direct WAN egress for remote clients
        fw_delete_sections '^wgserver-to-wan$' >/dev/null
        set_config_value "SERVER_DOUBLE_HOP" "1"
    else
        # Restore direct WAN egress
        if ! uci -q show firewall | grep -q "name='wgserver-to-wan'"; then
            wan_z=$(detect_wan_firewall_zone)
            f=$(uci add firewall forwarding)
            uci set firewall.${f}.name="wgserver-to-wan"
            uci set firewall.${f}.src="wgserver"
            uci set firewall.${f}.dest="${wan_z:-wan}"
        fi
        set_config_value "SERVER_DOUBLE_HOP" "0"
    fi

    ensure_wgserver_routing_rules
    commit_firewall 2>/dev/null
    return 0
}

toggle_server() {
    if is_server_active; then
        stop_server
    else
        start_server
    fi
}

# Add a new client peer and generate config/QR code
# Usage: add_client <name> [req_ip] [remote_subnet] [expire_days]
add_client() {
    local c_name="$1"
    local req_ip="$2"
    local req_sub="$3"
    local req_exp_days="$4"

    [ -z "$c_name" ] && return 1
    c_name=$(echo "$c_name" | tr -d '\r ')
    if ! is_valid_peer_name "$c_name"; then
        echo "❌ Invalid client name (2-32 letters, numbers, dashes, or underscores)."
        return 1
    fi

    ensure_server_dirs
    ensure_server_keys

    if ! acquire_srv_db_lock; then
        echo "❌ Server client database busy (lock timeout); please retry."
        return 1
    fi

    # Check if client already exists
    if grep -q "^${c_name}|" "$SERVER_CLIENTS_DB" 2>/dev/null; then
        release_srv_db_lock
        echo "❌ Client '$c_name' already exists!"
        echo "   Use Show QR Code or remove it first."
        return 2
    fi

    SERVER_SUBNET=$(select_initial_server_subnet --persist)
    local c_ip="${req_ip}"
    if [ -z "$c_ip" ] || [ "$c_ip" = "auto" ] || [ "$c_ip" = "-" ]; then
        c_ip=$(get_next_client_ip)
        if [ -z "$c_ip" ]; then
            release_srv_db_lock
            echo "❌ Inbound Server subnet is full (no free client IP addresses available in ${SERVER_SUBNET:-10.10.10.1/24})."
            return 1
        fi
    elif ! is_valid_ipv4 "$c_ip"; then
        release_srv_db_lock
        echo "❌ Invalid client IPv4 address: $c_ip. Must be a host address within ${SERVER_SUBNET:-10.10.10.0/24} (e.g. 10.10.10.5)."
        return 1
    else
        local _srv_sub="${SERVER_SUBNET:-10.10.10.1/24}"
        if ! awk -v ip="$c_ip" -v cidr="$_srv_sub" '
            function ip2int(s,   p) {
                if (split(s, p, ".") != 4) return -1
                return ((p[1]*256 + p[2])*256 + p[3])*256 + p[4]
            }
            BEGIN {
                split(cidr, c, "/")
                m = (c[2] != "") ? int(c[2]) : 24
                if (m < 8 || m > 30) exit 1
                iv = ip2int(ip); nv = ip2int(c[1])
                if (iv < 0 || nv < 0) exit 1
                size = 1; for (i = 0; i < (32 - m); i++) size *= 2
                net = nv - (nv % size)
                bcast = net + size - 1
                if (iv > net && iv < bcast) exit 0
                exit 1
            }' 2>/dev/null; then
            release_srv_db_lock
            echo "❌ Client IPv4 address ($c_ip) is outside the Inbound Server subnet (${_srv_sub})."
            return 1
        fi
        local _gw_ip="${_srv_sub%%/*}"
        if [ "$c_ip" = "$_gw_ip" ]; then
            release_srv_db_lock
            echo "❌ Client IPv4 address ($c_ip) conflicts with the Inbound Server gateway IP ($_gw_ip)."
            return 1
        fi
        if [ -f "$SERVER_CLIENTS_DB" ] && awk -F'|' -v ip="$c_ip" 'NF>=2 {p=$2; sub(/\/[0-9]+$/, "", p); if (p == ip) {found=1; exit}} END {exit !found}' "$SERVER_CLIENTS_DB" 2>/dev/null; then
            release_srv_db_lock
            echo "❌ Client IPv4 address ($c_ip) is already assigned to another peer."
            return 1
        fi
    fi

    local clean_sub=""
    if [ -n "$req_sub" ] && [ "$req_sub" != "none" ] && [ "$req_sub" != "-" ]; then
        clean_sub=$(normalize_ipv4_cidr_list "$req_sub")
        if [ -z "$clean_sub" ]; then
            release_srv_db_lock
            echo "❌ Invalid Site-to-Site IPv4 CIDR subnet (e.g. 192.168.50.0/24)."
            return 1
        fi
        if ! validate_server_subnet_no_conflict "$clean_sub"; then
            release_srv_db_lock
            return 1
        fi
    fi

    local now
    now=$(date +%s 2>/dev/null || echo 0)
    local c_exp=0
    if [ -n "$req_exp_days" ] && [ "$req_exp_days" != "0" ]; then
        if ! echo "$req_exp_days" | grep -qE '^[0-9]+$' || [ "$req_exp_days" -gt 3650 ] 2>/dev/null; then
            release_srv_db_lock
            echo "❌ Invalid expiry days (must be 0 for never, or 1-3650 days)."
            return 1
        fi
        c_exp=$((now + req_exp_days * 86400))
    fi

    # Generate client keys
    local c_priv=""
    local c_pub=""
    local c_psk=""
    if command -v wg >/dev/null 2>&1; then
        c_priv=$(wg genkey 2>/dev/null)
        [ -n "$c_priv" ] && c_pub=$(echo "$c_priv" | wg pubkey 2>/dev/null)
        c_psk=$(wg genpsk 2>/dev/null)
    fi

    if [ -z "$c_priv" ] || [ -z "$c_pub" ]; then
        unset -v c_priv c_psk
        release_srv_db_lock
        echo "❌ Failed to generate client key."
        return 3
    fi

    load_config
    local s_pub
    s_pub=$(get_server_pubkey)
    local s_port
    s_port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}")
    local s_ep
    s_ep=$(detect_external_endpoint)
    local s_routing
    s_routing=$(get_config_value "SERVER_ROUTING" "full")
    local s_dns
    s_dns=$(get_dynamic_server_client_dns)
    local s_ka
    s_ka=$(get_config_value "SERVER_KEEPALIVE" "${DEFAULT_WG_KEEPALIVE:-25}")

    local allowed_ips="0.0.0.0/0, ::/0"
    if [ "$s_routing" = "lan_only" ] || [ -n "$clean_sub" ]; then
        local lan_sub
        lan_sub=$(get_lan_cidr)
        local srv_sub_cfg=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
        local srv_net
        srv_net=$(compute_masked_cidr "$srv_sub_cfg" 2>/dev/null)
        if [ "$s_routing" = "lan_only" ]; then
            allowed_ips="${lan_sub}, ${srv_net}"
        fi
    fi

    local conf_file="${SERVER_CLIENTS_DIR}/${c_name}.conf"
    local conf_tmp="${conf_file}.tmp.$$"
    local _cl_u=$(umask)
    umask 077

    # Write client configuration profile atomically (0600 from creation)
    if cat << EOF > "$conf_tmp" 2>/dev/null && [ -s "$conf_tmp" ]; then
# WGOPilot Client Profile: ${c_name}
$([ -n "$clean_sub" ] && echo "# Site-to-Site Remote LAN Subnet: ${clean_sub}")
$([ "$c_exp" -gt 0 ] && echo "# Temporary Access Expires: $(wgp_format_epoch "${c_exp}" '%Y-%m-%d %H:%M' || echo "Epoch ${c_exp}")")
[Interface]
PrivateKey = ${c_priv}
Address = ${c_ip}/32
DNS = ${s_dns}
MTU = 1340

[Peer]
PublicKey = ${s_pub}
PresharedKey = ${c_psk}
Endpoint = $(format_wg_endpoint_host "$s_ep"):${s_port}
AllowedIPs = ${allowed_ips}
PersistentKeepalive = ${s_ka}
EOF
        chmod 600 "$conf_tmp" 2>/dev/null
        if ! mv -f "$conf_tmp" "$conf_file" 2>/dev/null; then
            rm -f "$conf_tmp" 2>/dev/null
            umask "$_cl_u"
            release_srv_db_lock
            unset -v c_priv c_psk
            echo "❌ Failed to write client profile ${conf_file}." >&2
            return 1
        fi
    else
        rm -f "$conf_tmp" 2>/dev/null
        umask "$_cl_u"
        release_srv_db_lock
        unset -v c_priv c_psk
        echo "❌ Failed to stage client profile ${conf_file}." >&2
        return 1
    fi
    chmod 600 "$conf_file"
    local inbound_mirror_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom/inbound_server"
    mkdir -p "$inbound_mirror_dir" 2>/dev/null
    local _mir_tmp="${inbound_mirror_dir}/${c_name}.conf.tmp.$$"
    if cp -f "$conf_file" "$_mir_tmp" 2>/dev/null; then
        chmod 600 "$_mir_tmp" 2>/dev/null
        mv -f "$_mir_tmp" "${inbound_mirror_dir}/${c_name}.conf" 2>/dev/null || rm -f "$_mir_tmp" 2>/dev/null
    else
        rm -f "$_mir_tmp" 2>/dev/null
    fi

    # Append to database atomically: c_name|c_ip|c_pub|c_psk|c_date|c_enabled|c_expires|c_subnet
    local _add_tmp_db="${SERVER_CLIENTS_DB}.tmp.$$"
    { [ -f "$SERVER_CLIENTS_DB" ] && cat "$SERVER_CLIENTS_DB" 2>/dev/null; echo "${c_name}|${c_ip}|${c_pub}|${c_psk}|${now}|1|${c_exp}|${clean_sub}"; } > "$_add_tmp_db" 2>/dev/null && \
        chmod 600 "$_add_tmp_db" 2>/dev/null && mv -f "$_add_tmp_db" "$SERVER_CLIENTS_DB" 2>/dev/null || rm -f "$_add_tmp_db" 2>/dev/null
    chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null
    umask "$_cl_u"
    unset -v c_priv
    rm -f "${OVPN_SRV_DIR}/ccd/${c_name}" 2>/dev/null || true

    local uci_aips="${c_ip}/32"
    local wg_aips="${c_ip}/32"
    if [ -n "$clean_sub" ]; then
        uci_aips="${c_ip}/32 ${clean_sub}"
        wg_aips="${c_ip}/32,$(echo "$clean_sub" | tr ' ' ',')"
    fi

    # Register dynamically if server is running
    if is_server_active; then
        local p_id
        p_id=$(uci add network wireguard_wgserver)
        uci set network.${p_id}.description="$c_name"
        uci set network.${p_id}.public_key="$c_pub"
        [ -n "$c_psk" ] && uci set network.${p_id}.preshared_key="$c_psk"
        uci set network.${p_id}.allowed_ips="$uci_aips"
        uci set network.${p_id}.route_allowed_ips='1'
        uci commit network 2>/dev/null

        # Live injection into kernel interface without restarting
        if [ -n "$c_psk" ]; then
            local tmp_psk="/tmp/psk_$$.tmp" _psk_u=$(umask)
            umask 077
            printf '%s\n' "$c_psk" > "$tmp_psk"
            chmod 600 "$tmp_psk"
            umask "$_psk_u"
            wg set wgserver peer "$c_pub" preshared-key "$tmp_psk" allowed-ips "$wg_aips" 2>/dev/null
            shred_file "$tmp_psk" 2>/dev/null || rm -f "$tmp_psk"
        else
            wg set wgserver peer "$c_pub" allowed-ips "$wg_aips" 2>/dev/null
        fi
        for cidr in $clean_sub; do
            [ -n "$cidr" ] && ip route replace "$cidr" dev wgserver 2>/dev/null
        done
    fi
    unset -v c_psk
    release_srv_db_lock

    type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "WGSERVER_ADD_PEER" "Added Inbound Server client '${c_name}' (${c_ip}${clean_sub:+, Site-to-Site: $clean_sub})"

    echo "✓ Client '$c_name' added successfully!"
    echo "  Assigned IP: $c_ip"
    [ -n "$clean_sub" ] && echo "  Site-to-Site Subnet: $clean_sub"
    [ "$c_exp" -gt 0 ] && echo "  Expires In : ${req_exp_days} day(s)"
    echo "  Config File: $conf_file"
    echo ""
    show_qr "$c_name"
    return 0
}

# Pause / Resume an existing client without deleting keys or QR code
# Usage: toggle_client_state <name> [enable|disable|toggle] [--json]
toggle_client_state() {
    local c_name="$1"
    local req_mode="${2:-toggle}"
    local out_fmt="$3"
    if ! is_valid_peer_name "$c_name"; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Invalid client name."}\n' || echo "❌ Invalid client name."
        return 1
    fi

    if ! acquire_srv_db_lock; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Server client database busy; please retry."}\n' || echo "❌ Server client database busy; please retry."
        return 1
    fi

    if [ ! -f "$SERVER_CLIENTS_DB" ] || ! grep -q "^${c_name}|" "$SERVER_CLIENTS_DB"; then
        release_srv_db_lock
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Client %s not found."}\n' "$(jesc "$c_name")" || echo "❌ Client '$c_name' not found."
        return 1
    fi

    local now=$(date +%s 2>/dev/null || echo 0)
    local tmp_db="${SERVER_CLIENTS_DB}.tmp.$$"
    local final_en="1"
    local target_pk="" target_psk="" target_ip="" target_sub=""
    local _tdb_u=$(umask)
    umask 077
    rm -f "$tmp_db" 2>/dev/null
    : > "$tmp_db"
    chmod 600 "$tmp_db" 2>/dev/null
    umask "$_tdb_u"

    while IFS='|' read -r r_name r_ip r_pk r_psk r_date r_en r_exp r_sub || [ -n "$r_name" ]; do
        [ -z "$r_name" ] && continue
        [ "$r_en" = "0" ] || r_en="1"
        r_exp=$(echo "${r_exp:-0}" | tr -dc '0-9'); [ -z "$r_exp" ] && r_exp=0
        r_sub=$(echo "$r_sub" | tr -cd '0-9./ ')

        if [ "$r_name" = "$c_name" ]; then
            case "$req_mode" in
                enable|resume|1)  final_en="1" ;;
                disable|pause|0)  final_en="0" ;;
                *)                [ "$r_en" = "1" ] && final_en="0" || final_en="1" ;;
            esac
            if [ "$final_en" = "0" ]; then
                local _active_adm=""
                if _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
                    local _adm_ip="${_active_adm%%|*}"
                    local _adm_nm="${_active_adm#*|}"
                    if [ "$r_ip" = "$_adm_ip" ] || [ "$r_name" = "$_adm_nm" ]; then
                        rm -f "$tmp_db" 2>/dev/null
                        unset -v r_psk target_psk
                        release_srv_db_lock
                        local _msg="Travel Self-Lockout Guard: You are currently connected through peer '${c_name}' (${_adm_ip}). Pausing your active travel tunnel would disconnect your session."
                        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"%s"}\n' "$(jesc "$_msg")" || echo "❌ ${_msg}"
                        return 1
                    fi
                fi
            fi
            # If resuming an expired peer, clear the old expiration timestamp so it stays enabled
            if [ "$final_en" = "1" ] && [ "$r_exp" -gt 0 ] && [ "$now" -ge "$r_exp" ]; then
                r_exp=0
            fi
            r_en="$final_en"
            target_pk="$r_pk"
            target_psk="$r_psk"
            target_ip="$r_ip"
            target_sub="$r_sub"
        fi
        echo "${r_name}|${r_ip}|${r_pk}|${r_psk}|${r_date}|${r_en}|${r_exp}|${r_sub}" >> "$tmp_db"
    done < "$SERVER_CLIENTS_DB"
    unset -v r_psk

    mv -f "$tmp_db" "$SERVER_CLIENTS_DB" 2>/dev/null || rm -f "$tmp_db" 2>/dev/null
    chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null

    if [ -n "$target_pk" ]; then
        # Always purge existing UCI peer entry first to avoid duplicates
        local peers=$(uci -q show network | grep '=wireguard_wgserver' | cut -d'.' -f2 | cut -d'=' -f1)
        for p in $peers; do
            if [ "$(uci -q get network.${p}.public_key)" = "$target_pk" ]; then
                uci -q delete network.${p}
            fi
        done

        if [ "$final_en" = "0" ]; then
            if is_server_active; then
                wg set wgserver peer "$target_pk" remove 2>/dev/null
                for cidr in $target_sub; do
                    [ -n "$cidr" ] && ip route del "$cidr" dev wgserver 2>/dev/null
                done
            fi
            uci commit network 2>/dev/null
            mkdir -p "${OVPN_SRV_DIR}/ccd" 2>/dev/null
            ( umask 077; printf 'disable\n' > "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null && chmod 600 "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null && mv -f "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" "${OVPN_SRV_DIR}/ccd/${c_name}" 2>/dev/null ) || rm -f "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null
            unset -v target_psk
            release_srv_db_lock
            type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "WGSERVER_PAUSE_PEER" "Paused Inbound Server peer '${c_name}'"
            if [ "$(get_config_value "PEER_NOTIFY_ENABLED" "0")" = "1" ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                (sh "${HELPERS_DIR}/notification_manager.sh" --event SERVER_STATUS "Peer ${c_name}" "Inbound peer '${c_name}' access was paused" &) >/dev/null 2>&1
            fi
            if [ "$out_fmt" = "--json" ]; then
                printf '{"status":"ok","name":"%s","enabled":false,"message":"Client %s paused (keys and QR preserved)."}\n' "$(jesc "$c_name")" "$(jesc "$c_name")"
            else
                echo "⏸️ Client '$c_name' paused." | fold -s -w 42
                echo "   Access disabled; keys/QR kept."
            fi
        else
            rm -f "${OVPN_SRV_DIR}/ccd/${c_name}" 2>/dev/null
            if is_ovpn_server_active || [ -d "$OVPN_SRV_DIR" ]; then
                if [ ! -s "${OVPN_SRV_CLIENTS_DIR}/${c_name}-tcp443.ovpn" ] || [ ! -s "${OVPN_SRV_CLIENTS_DIR}/${c_name}-udp1194.ovpn" ]; then
                    generate_ovpn_client_profiles "$c_name" >/dev/null 2>&1 || true
                fi
            fi
            local uci_aips="${target_ip}/32"
            local wg_aips="${target_ip}/32"
            if [ -n "$target_sub" ]; then
                uci_aips="${target_ip}/32 ${target_sub}"
                wg_aips="${target_ip}/32,$(echo "$target_sub" | tr ' ' ',')"
            fi
            local p_id=$(uci add network wireguard_wgserver)
            uci set network.${p_id}.description="$c_name"
            uci set network.${p_id}.public_key="$target_pk"
            [ -n "$target_psk" ] && uci set network.${p_id}.preshared_key="$target_psk"
            uci set network.${p_id}.allowed_ips="$uci_aips"
            uci set network.${p_id}.route_allowed_ips='1'
            uci commit network 2>/dev/null

            if is_server_active; then
                if [ -n "$target_psk" ]; then
                    local tmp_psk="/tmp/psk_$$.tmp" _psk_u=$(umask)
                    umask 077
                    printf '%s\n' "$target_psk" > "$tmp_psk"
                    chmod 600 "$tmp_psk"
                    umask "$_psk_u"
                    wg set wgserver peer "$target_pk" preshared-key "$tmp_psk" allowed-ips "$wg_aips" 2>/dev/null
                    shred_file "$tmp_psk" 2>/dev/null || rm -f "$tmp_psk"
                else
                    wg set wgserver peer "$target_pk" allowed-ips "$wg_aips" 2>/dev/null
                fi
                for cidr in $target_sub; do
                    [ -n "$cidr" ] && ip route replace "$cidr" dev wgserver 2>/dev/null
                done
            fi
            unset -v target_psk
            release_srv_db_lock
            type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "info" "WGSERVER_RESUME_PEER" "Resumed Inbound Server peer '${c_name}'"
            if [ "$out_fmt" = "--json" ]; then
                printf '{"status":"ok","name":"%s","enabled":true,"message":"Client %s resumed and active."}\n' "$(jesc "$c_name")" "$(jesc "$c_name")"
            else
                echo "🟢 Client '$c_name' resumed and active!"
            fi
        fi
    else
        unset -v target_psk
        release_srv_db_lock
    fi
    return 0
}

# Update Site-to-Site Remote Subnet & Expiration for an existing client
# Usage: update_client_meta <name> <remote_subnet|none|keep> <expire_days|0|keep> [--json]
update_client_meta() {
    local c_name="$1"
    local req_sub="$2"
    local req_exp="$3"
    local out_fmt="$4"
    if ! is_valid_peer_name "$c_name"; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Invalid client name."}\n' || echo "❌ Invalid client name."
        return 1
    fi

    if ! acquire_srv_db_lock; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Server client database busy; please retry."}\n' || echo "❌ Server client database busy; please retry."
        return 1
    fi

    if [ ! -f "$SERVER_CLIENTS_DB" ] || ! grep -q "^${c_name}|" "$SERVER_CLIENTS_DB"; then
        release_srv_db_lock
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Client %s not found."}\n' "$(jesc "$c_name")" || echo "❌ Client '$c_name' not found."
        return 1
    fi

    local now=$(date +%s 2>/dev/null || echo 0)
    local tmp_db="${SERVER_CLIENTS_DB}.tmp.$$"
    local target_pk="" target_psk="" target_ip="" target_en="1" old_sub="" final_sub="" final_exp=0
    local _udb_u=$(umask)
    umask 077
    rm -f "$tmp_db" 2>/dev/null
    : > "$tmp_db"
    chmod 600 "$tmp_db" 2>/dev/null
    umask "$_udb_u"

    while IFS='|' read -r r_name r_ip r_pk r_psk r_date r_en r_exp r_sub || [ -n "$r_name" ]; do
        [ -z "$r_name" ] && continue
        [ "$r_en" = "0" ] || r_en="1"
        r_exp=$(echo "${r_exp:-0}" | tr -dc '0-9'); [ -z "$r_exp" ] && r_exp=0
        r_sub=$(echo "$r_sub" | tr -cd '0-9./ ')

        if [ "$r_name" = "$c_name" ]; then
            old_sub="$r_sub"
            if [ "$req_sub" = "keep" ]; then
                final_sub="$r_sub"
            elif [ -z "$req_sub" ] || [ "$req_sub" = "none" ] || [ "$req_sub" = "-" ]; then
                final_sub=""
            else
                final_sub=$(normalize_ipv4_cidr_list "$req_sub")
                if [ -z "$final_sub" ]; then
                    rm -f "$tmp_db" 2>/dev/null
                    unset -v r_psk target_psk
                    release_srv_db_lock
                    [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Invalid IPv4 CIDR subnet (example: 192.168.50.0/24)."}\n' || echo "❌ Invalid IPv4 CIDR subnet. Enter a valid CIDR network (e.g. 192.168.50.0/24)."
                    return 1
                fi
                if ! validate_server_subnet_no_conflict "$final_sub"; then
                    rm -f "$tmp_db" 2>/dev/null
                    unset -v r_psk target_psk
                    release_srv_db_lock
                    [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Subnet conflict detected."}\n'
                    return 1
                fi
            fi

            if [ "$req_exp" = "keep" ] || [ -z "$req_exp" ]; then
                final_exp="$r_exp"
            elif [ "$req_exp" = "0" ] || [ "$req_exp" = "never" ] || [ "$req_exp" = "off" ]; then
                final_exp=0
                if [ "$r_exp" -gt 0 ] && [ "$now" -ge "$r_exp" ]; then
                    r_en="1"
                fi
            else
                local d_num=$(echo "$req_exp" | tr -dc '0-9')
                if [ -n "$d_num" ] && [ "$d_num" -gt 0 ] 2>/dev/null; then
                    final_exp=$((now + d_num * 86400))
                    r_en="1"
                else
                    final_exp=0
                fi
            fi

            r_sub="$final_sub"
            r_exp="$final_exp"
            target_pk="$r_pk"
            target_psk="$r_psk"
            target_ip="$r_ip"
            target_en="$r_en"
        fi
        echo "${r_name}|${r_ip}|${r_pk}|${r_psk}|${r_date}|${r_en}|${r_exp}|${r_sub}" >> "$tmp_db"
    done < "$SERVER_CLIENTS_DB"
    unset -v r_psk target_psk

    mv -f "$tmp_db" "$SERVER_CLIENTS_DB" 2>/dev/null || rm -f "$tmp_db" 2>/dev/null
    chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null

    # Sync client .conf metadata (AllowedIPs, Site-to-Site comment, Temporary Access Expires)
    local conf_file="${SERVER_CLIENTS_DIR}/${c_name}.conf"
    if [ -f "$conf_file" ]; then
        local s_routing=$(get_config_value "SERVER_ROUTING" "full")
        local allowed_ips="0.0.0.0/0, ::/0"
        if [ "$s_routing" = "lan_only" ]; then
            local lan_sub=$(get_lan_cidr)
            local srv_sub_cfg=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
            local srv_net
            srv_net=$(compute_masked_cidr "$srv_sub_cfg" 2>/dev/null)
            allowed_ips="${lan_sub}, ${srv_net}"
        fi
        local exp_line=""
        [ "$final_exp" -gt 0 ] && exp_line="# Temporary Access Expires: $(wgp_format_epoch "${final_exp}" '%Y-%m-%d %H:%M' || echo "Epoch ${final_exp}")"
        local sub_line=""
        [ -n "$final_sub" ] && sub_line="# Site-to-Site Remote LAN Subnet: ${final_sub}"
        local tmp_cf="${conf_file}.tmp.$$" _cf_u=$(umask)
        umask 077
        awk -v aips="$allowed_ips" -v sub_l="$sub_line" -v exp_l="$exp_line" '
            /^# Site-to-Site Remote LAN Subnet:/ { next }
            /^# Temporary Access Expires:/ { next }
            /^\[Interface\]/ && !hdr_done {
                if (sub_l != "") print sub_l
                if (exp_l != "") print exp_l
                hdr_done=1
            }
            /^AllowedIPs = / { print "AllowedIPs = " aips; next }
            { print }
        ' "$conf_file" > "$tmp_cf" 2>/dev/null && chmod 600 "$tmp_cf" 2>/dev/null && mv -f "$tmp_cf" "$conf_file" 2>/dev/null
        rm -f "$tmp_cf" 2>/dev/null
        chmod 600 "$conf_file" 2>/dev/null
        local inbound_mirror_cf="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom/inbound_server/${c_name}.conf"
        if [ -f "$inbound_mirror_cf" ]; then
            local _um_tmp="${inbound_mirror_cf}.tmp.$$"
            cp -f "$conf_file" "$_um_tmp" 2>/dev/null && chmod 600 "$_um_tmp" 2>/dev/null && mv -f "$_um_tmp" "$inbound_mirror_cf" 2>/dev/null || rm -f "$_um_tmp" 2>/dev/null
        fi
        umask "$_cf_u"
    fi

    # Hot-apply updated AllowedIPs and kernel routes if peer is enabled
    if [ -n "$target_pk" ] && [ "$target_en" = "1" ]; then
        rm -f "${OVPN_SRV_DIR}/ccd/${c_name}" 2>/dev/null
        if is_ovpn_server_active || [ -d "$OVPN_SRV_DIR" ]; then
            if [ ! -s "${OVPN_SRV_CLIENTS_DIR}/${c_name}-tcp443.ovpn" ] || [ ! -s "${OVPN_SRV_CLIENTS_DIR}/${c_name}-udp1194.ovpn" ]; then
                generate_ovpn_client_profiles "$c_name" >/dev/null 2>&1 || true
            fi
        fi
        local uci_aips="${target_ip}/32"
        local wg_aips="${target_ip}/32"
        if [ -n "$final_sub" ]; then
            uci_aips="${target_ip}/32 ${final_sub}"
            wg_aips="${target_ip}/32,$(echo "$final_sub" | tr ' ' ',')"
        fi
        local peers=$(uci -q show network | grep '=wireguard_wgserver' | cut -d'.' -f2 | cut -d'=' -f1)
        for p in $peers; do
            if [ "$(uci -q get network.${p}.public_key)" = "$target_pk" ]; then
                uci set network.${p}.allowed_ips="$uci_aips"
                uci set network.${p}.route_allowed_ips='1'
            fi
        done
        uci commit network 2>/dev/null

        if is_server_active; then
            for cidr in $old_sub; do
                [ -n "$cidr" ] && ip route del "$cidr" dev wgserver 2>/dev/null
            done
            wg set wgserver peer "$target_pk" allowed-ips "$wg_aips" 2>/dev/null
            for cidr in $final_sub; do
                [ -n "$cidr" ] && ip route replace "$cidr" dev wgserver 2>/dev/null
            done
        fi
    fi
    release_srv_db_lock

    if [ "$out_fmt" = "--json" ]; then
        printf '{"status":"ok","name":"%s","remote_subnet":"%s","expires_at":%d,"message":"Updated %s settings."}\n' \
            "$(jesc "$c_name")" "$(jesc "$final_sub")" "$final_exp" "$(jesc "$c_name")"
    else
        echo "✓ Updated client '$c_name'." | fold -s -w 42
        echo "  Subnet: ${final_sub:-None}" | fold -s -w 42
        echo "  Expires: $([ "$final_exp" -gt 0 ] && echo "Epoch $final_exp" || echo "Never")"
    fi
    return 0
}

# Rename an existing client peer
rename_client() {
    local old_name="$1"
    local new_name="$2"
    local out_fmt="$3"

    if ! is_valid_peer_name "$old_name" || ! is_valid_peer_name "$new_name"; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Client name must be 2-32 characters (a-z, 0-9, -, _)."}\n' || echo "❌ Invalid client peer name."
        return 1
    fi

    if [ "$old_name" = "$new_name" ]; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"ok","old_name":"%s","name":"%s"}\n' "$(jesc "$old_name")" "$(jesc "$new_name")"
        return 0
    fi

    local c_line c_pub _rdb_u
    if ! acquire_srv_db_lock; then
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Server client database busy; please retry."}\n' || echo "❌ Server client database busy; please retry."
        return 1
    fi

    if [ ! -f "$SERVER_CLIENTS_DB" ] || ! grep -q "^${old_name}|" "$SERVER_CLIENTS_DB" 2>/dev/null; then
        release_srv_db_lock
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"Client \x27%s\x27 not found."}\n' "$(jesc "$old_name")" || echo "❌ Client '$old_name' not found."
        return 1
    fi

    if grep -q "^${new_name}|" "$SERVER_CLIENTS_DB" 2>/dev/null; then
        release_srv_db_lock
        [ "$out_fmt" = "--json" ] && printf '{"status":"error","message":"A client peer named \x27%s\x27 already exists."}\n' "$(jesc "$new_name")" || echo "❌ A client peer named '$new_name' already exists."
        return 1
    fi

    c_line=$(grep "^${old_name}|" "$SERVER_CLIENTS_DB" | head -n1)
    c_pub="${c_line#*|}"
    c_pub="${c_pub#*|}"
    c_pub="${c_pub%%|*}"
    unset -v c_line

    _rdb_u=$(umask)
    umask 077
    { awk -F'|' -v OFS='|' -v o="$old_name" -v n="$new_name" '
        $1 == o { $1 = n }
        { print }
    ' "$SERVER_CLIENTS_DB" > "${SERVER_CLIENTS_DB}.tmp.$$" && chmod 600 "${SERVER_CLIENTS_DB}.tmp.$$" 2>/dev/null && mv -f "${SERVER_CLIENTS_DB}.tmp.$$" "$SERVER_CLIENTS_DB"; } || rm -f "${SERVER_CLIENTS_DB}.tmp.$$" 2>/dev/null
    chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null

    if [ -f "${SERVER_CLIENTS_DIR}/${old_name}.conf" ]; then
        local _rc_tmp="${SERVER_CLIENTS_DIR}/${new_name}.conf.tmp.$$"
        sed -e "s/# WGOPilot Client Profile: ${old_name}/# WGOPilot Client Profile: ${new_name}/g" \
            -e "s/# Client: ${old_name}/# Client: ${new_name}/g" \
            "${SERVER_CLIENTS_DIR}/${old_name}.conf" > "$_rc_tmp" 2>/dev/null && chmod 600 "$_rc_tmp" 2>/dev/null && mv -f "$_rc_tmp" "${SERVER_CLIENTS_DIR}/${new_name}.conf" 2>/dev/null && rm -f "${SERVER_CLIENTS_DIR}/${old_name}.conf" 2>/dev/null || rm -f "$_rc_tmp" 2>/dev/null
    fi

    local inbound_mirror_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom/inbound_server"
    if [ -f "${inbound_mirror_dir}/${old_name}.conf" ]; then
        local _mc_tmp="${inbound_mirror_dir}/${new_name}.conf.tmp.$$"
        sed -e "s/# WGOPilot Client Profile: ${old_name}/# WGOPilot Client Profile: ${new_name}/g" \
            -e "s/# Client: ${old_name}/# Client: ${new_name}/g" \
            "${inbound_mirror_dir}/${old_name}.conf" > "$_mc_tmp" 2>/dev/null && chmod 600 "$_mc_tmp" 2>/dev/null && mv -f "$_mc_tmp" "${inbound_mirror_dir}/${new_name}.conf" 2>/dev/null && rm -f "${inbound_mirror_dir}/${old_name}.conf" 2>/dev/null || rm -f "$_mc_tmp" 2>/dev/null
    fi

    local _had_ovpn_client=0
    if [ -d "${OVPN_SRV_CLIENTS_DIR}" ]; then
        local _ov_ext _ov_src
        for _ov_ext in ".crt" ".key" ".ovpn" "-tcp443.ovpn" "-udp1194.ovpn"; do
            _ov_src="${OVPN_SRV_CLIENTS_DIR}/${old_name}${_ov_ext}"
            if [ -f "$_ov_src" ]; then
                _had_ovpn_client=1
                rm -f "$_ov_src" 2>/dev/null
            fi
        done
    fi
    local _old_ccd_disabled=0
    if [ -f "${OVPN_SRV_DIR}/ccd/${old_name}" ] && grep -qx 'disable' "${OVPN_SRV_DIR}/ccd/${old_name}" 2>/dev/null; then
        _old_ccd_disabled=1
    fi
    if [ "$_had_ovpn_client" -eq 1 ] || [ -f "${OVPN_SRV_DIR}/ca.crt" ]; then
        mkdir -p "${OVPN_SRV_DIR}/ccd" 2>/dev/null
        ( umask 077; printf 'disable\n' > "${OVPN_SRV_DIR}/ccd/${old_name}.tmp.$$" 2>/dev/null && chmod 600 "${OVPN_SRV_DIR}/ccd/${old_name}.tmp.$$" 2>/dev/null && mv -f "${OVPN_SRV_DIR}/ccd/${old_name}.tmp.$$" "${OVPN_SRV_DIR}/ccd/${old_name}" 2>/dev/null ) || rm -f "${OVPN_SRV_DIR}/ccd/${old_name}.tmp.$$" 2>/dev/null
        if [ "$_old_ccd_disabled" -eq 1 ]; then
            ( umask 077; printf 'disable\n' > "${OVPN_SRV_DIR}/ccd/${new_name}.tmp.$$" 2>/dev/null && chmod 600 "${OVPN_SRV_DIR}/ccd/${new_name}.tmp.$$" 2>/dev/null && mv -f "${OVPN_SRV_DIR}/ccd/${new_name}.tmp.$$" "${OVPN_SRV_DIR}/ccd/${new_name}" 2>/dev/null ) || rm -f "${OVPN_SRV_DIR}/ccd/${new_name}.tmp.$$" 2>/dev/null
        else
            rm -f "${OVPN_SRV_DIR}/ccd/${new_name}" 2>/dev/null
        fi
        # Re-issue client X.509 certificate & .ovpn profiles with CN=${new_name} so ccd/ pause, revoke & status lookup match
        generate_ovpn_client_profiles "$new_name" >/dev/null 2>&1 || true
    fi
    umask "$_rdb_u"

    if [ -n "$c_pub" ]; then
        local peers
        peers=$(uci -q show network | grep '=wireguard_wgserver' | cut -d'.' -f2 | cut -d'=' -f1)
        for p in $peers; do
            if [ "$(uci -q get network.${p}.public_key)" = "$c_pub" ]; then
                uci set network.${p}.description="$new_name" 2>/dev/null
                break
            fi
        done
        uci commit network 2>/dev/null
    fi
    release_srv_db_lock

    if [ "$out_fmt" = "--json" ]; then
        printf '{"status":"ok","old_name":"%s","name":"%s","message":"Renamed %s to %s."}\n' "$(jesc "$old_name")" "$(jesc "$new_name")" "$(jesc "$old_name")" "$(jesc "$new_name")"
    else
        echo "✓ Renamed client peer '$old_name' to '$new_name'."
    fi
    return 0
}

# Remove an existing client
remove_client() {
    local c_name="$1"
    if ! is_valid_peer_name "$c_name"; then
        echo "❌ Invalid client name."
        return 1
    fi

    if ! acquire_srv_db_lock; then
        echo "❌ Server client database busy; please retry."
        return 1
    fi
    if [ ! -f "$SERVER_CLIENTS_DB" ] || ! grep -q "^${c_name}|" "$SERVER_CLIENTS_DB"; then
        release_srv_db_lock
        echo "❌ Client '$c_name' not found."
        return 1
    fi

    local c_line c_ip c_pub c_sub
    c_line=$(grep "^${c_name}|" "$SERVER_CLIENTS_DB" | head -n1)
    IFS='|' read -r _ c_ip c_pub _ _ _ _ c_sub <<EOF
$c_line
EOF
    unset -v c_line _
    local _active_adm=""
    if _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
        local _adm_ip="${_active_adm%%|*}"
        local _adm_nm="${_active_adm#*|}"
        if [ "$c_ip" = "$_adm_ip" ] || [ "$c_name" = "$_adm_nm" ]; then
            release_srv_db_lock
            echo "❌ Travel Self-Lockout Guard: You are currently connected through peer '${c_name}' (${_adm_ip}). Removing your active travel tunnel would disconnect your session."
            return 1
        fi
    fi
    c_sub=$(printf '%s' "$c_sub" | tr -cd '0-9./, ')

    # Live removal if server active
    if [ -n "$c_pub" ] && is_server_active; then
        wg set wgserver peer "$c_pub" remove 2>/dev/null
        for cidr in $(echo "$c_sub" | tr ',' ' '); do
            [ -n "$cidr" ] && ip route del "$cidr" dev wgserver 2>/dev/null
        done
    fi

    # Remove from UCI
    if [ -n "$c_pub" ]; then
        local peers
        peers=$(uci -q show network | grep '=wireguard_wgserver' | cut -d'.' -f2 | cut -d'=' -f1)
        for p in $peers; do
            if [ "$(uci -q get network.${p}.public_key)" = "$c_pub" ]; then
                uci -q delete network.${p}
                break
            fi
        done
        uci commit network 2>/dev/null
    fi

    # Remove config file & OpenVPN client profiles/certs/ccd
    rm -f "${SERVER_CLIENTS_DIR}/${c_name}.conf" 2>/dev/null
    local inbound_mirror_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom/inbound_server"
    rm -f "${inbound_mirror_dir}/${c_name}.conf" 2>/dev/null
    rm -f "${OVPN_SRV_CLIENTS_DIR}/${c_name}.ovpn" "${OVPN_SRV_CLIENTS_DIR}/${c_name}-tcp443.ovpn" "${OVPN_SRV_CLIENTS_DIR}/${c_name}-udp1194.ovpn" "${OVPN_SRV_CLIENTS_DIR}/${c_name}.crt" "${OVPN_SRV_CLIENTS_DIR}/${c_name}.key" 2>/dev/null
    mkdir -p "${OVPN_SRV_DIR}/ccd" 2>/dev/null
    ( umask 077; printf 'disable\n' > "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null && chmod 600 "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null && mv -f "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" "${OVPN_SRV_DIR}/ccd/${c_name}" 2>/dev/null ) || rm -f "${OVPN_SRV_DIR}/ccd/${c_name}.tmp.$$" 2>/dev/null

    # Remove from database
    local _rmdb_u=$(umask)
    umask 077
    { { grep -v "^${c_name}|" "$SERVER_CLIENTS_DB" 2>/dev/null || :; } > "${SERVER_CLIENTS_DB}.tmp.$$" && chmod 600 "${SERVER_CLIENTS_DB}.tmp.$$" 2>/dev/null && mv -f "${SERVER_CLIENTS_DB}.tmp.$$" "$SERVER_CLIENTS_DB" 2>/dev/null; } || rm -f "${SERVER_CLIENTS_DB}.tmp.$$" 2>/dev/null
    chmod 600 "$SERVER_CLIENTS_DB" 2>/dev/null
    umask "$_rmdb_u"
    release_srv_db_lock

    echo "✓ Client '$c_name' revoked and deleted."
    return 0
}

# Ensure unique per-router AmneziaWG S1/S2/H1-H4 bidirectional header obfuscation parameters for wgserver
ensure_server_awg_params() {
    local awg_f="/etc/wgopilot/server/awg_params.conf"
    mkdir -p /etc/wgopilot/server 2>/dev/null || true
    if [ ! -s "$awg_f" ]; then
        local r_s1 r_s2 r_h1 r_h2 r_h3 r_h4 _u1 _u2 _u3 _u4 _u5 _u6
        _u1=$(hexdump -n 2 -e '/2 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u1" ] && _u1=28
        _u2=$(hexdump -n 2 -e '/2 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u2" ] && _u2=84
        _u3=$(hexdump -n 3 -e '/4 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u3" ] && _u3=142851
        _u4=$(hexdump -n 2 -e '/2 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u4" ] && _u4=23117
        _u5=$(hexdump -n 2 -e '/2 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u5" ] && _u5=31991
        _u6=$(hexdump -n 2 -e '/2 "%u"' /dev/urandom 2>/dev/null | tr -dc '0-9'); [ -z "$_u6" ] && _u6=41203
        r_s1=$(( _u1 % 40 + 16 ))
        r_s2=$(( _u2 % 50 + 64 ))
        [ $((r_s1 + 56)) -eq "$r_s2" ] && r_s2=$((r_s2 + 4))
        r_h1=$(( _u3 % 800000 + 100000 ))
        r_h2=$(( r_h1 + (_u4 % 50000) + 10000 ))
        r_h3=$(( r_h2 + (_u5 % 50000) + 10000 ))
        r_h4=$(( r_h3 + (_u6 % 50000) + 10000 ))
        local _awg_u=$(umask)
        umask 077
        cat <<EOF > "$awg_f"
Jc = 4
Jmin = 40
Jmax = 400
S1 = ${r_s1}
S2 = ${r_s2}
H1 = ${r_h1}
H2 = ${r_h2}
H3 = ${r_h3}
H4 = ${r_h4}
EOF
        chmod 600 "$awg_f" 2>/dev/null || true
        umask "$_awg_u"
    fi
    if command -v awg >/dev/null 2>&1 && ip link show wgserver >/dev/null 2>&1; then
        local _jc _jmin _jmax _s1 _s2 _h1 _h2 _h3 _h4
        _jc=$(awk -F= '/^Jc/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _jmin=$(awk -F= '/^Jmin/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _jmax=$(awk -F= '/^Jmax/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _s1=$(awk -F= '/^S1/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _s2=$(awk -F= '/^S2/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _h1=$(awk -F= '/^H1/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _h2=$(awk -F= '/^H2/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _h3=$(awk -F= '/^H3/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        _h4=$(awk -F= '/^H4/{gsub(/[[:space:]]/,"",$2); print $2}' "$awg_f")
        awg set wgserver jc "${_jc:-4}" jmin "${_jmin:-40}" jmax "${_jmax:-400}" s1 "${_s1:-28}" s2 "${_s2:-84}" h1 "${_h1:-142851}" h2 "${_h2:-242851}" h3 "${_h3:-342851}" h4 "${_h4:-442851}" 2>/dev/null || true
    fi
    cat "$awg_f" 2>/dev/null
    return 0
}

# Display QR code in terminal for mobile import
show_qr() {
    local c_name="$1"
    local req_fmt="${2:-}"
    if ! is_valid_peer_name "$c_name"; then
        echo "❌ Invalid client name."
        return 1
    fi
    local conf_file="${SERVER_CLIENTS_DIR}/${c_name}.conf"

    if [ ! -s "$conf_file" ]; then
        echo "❌ Config file for '$c_name' not found."
        return 1
    fi

    if [ -z "$req_fmt" ] && is_interactive_tty; then
        local _fb_p
        _fb_p=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
        [ -z "$_fb_p" ] && _fb_p=443
        echo ""
        echo "Select client app format:"
        echo "  1) Standard WireGuard® App (Default)"
        if is_amneziawg_installed; then
            echo "  2) AmneziaWG App (S1/S2/H1-H4 Cloak)"
        else
            echo "  2) [Locked] AmneziaWG (Needs kmod)"
        fi
        echo "  3) Stealth UDP :${_fb_p} (Door 2)"
        printf "Format [1-3, Enter=1]: "
        read_choice QR_FMT || true
        case "$QR_FMT" in
            2|awg|amnezia*)
                if is_amneziawg_installed; then
                    req_fmt="awg"
                else
                    echo "⚠️ AmneziaWG not installed; using WG."
                    req_fmt="wg"
                fi
                ;;
            3|443|wg_443) req_fmt="wg_443" ;;
            *) req_fmt="wg" ;;
        esac
    fi

    local use_conf="$conf_file"
    local tmp_awg="" _qr_u=$(umask)
    if [ "$req_fmt" = "wg_443" ] || [ "$req_fmt" = "--port-443" ] || [ "$req_fmt" = "443" ]; then
        local fb_port
        fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
        [ -z "$fb_port" ] && fb_port=443
        tmp_awg="/tmp/wgopilot_qr_443.$$.conf"
        umask 077
        sed -E "s|^([[:space:]]*Endpoint[[:space:]]*=[[:space:]]*.*):[0-9]+[[:space:]]*\$|\1:${fb_port}|" "$conf_file" > "$tmp_awg" 2>/dev/null
        chmod 600 "$tmp_awg" 2>/dev/null
        umask "$_qr_u"
        [ -s "$tmp_awg" ] && use_conf="$tmp_awg"
    elif [ "$req_fmt" = "awg" ]; then
        if ! is_amneziawg_installed; then
            echo "❌ AmneziaWG Engine (kmod-amneziawg) is not installed on this router."
            return 1
        fi
        local awg_params
        awg_params=$(ensure_server_awg_params)
        tmp_awg="/tmp/wgopilot_qr_awg.$$.conf"
        umask 077
        awk -v p="$awg_params" '
            BEGIN { ins = 0 }
            tolower($0) ~ /^[[:space:]]*\[interface\]/ && ins == 0 {
                print $0
                print p
                ins = 1
                next
            }
            { print $0 }
        ' "$conf_file" > "$tmp_awg" 2>/dev/null
        chmod 600 "$tmp_awg" 2>/dev/null
        umask "$_qr_u"
        [ -s "$tmp_awg" ] && use_conf="$tmp_awg"
    fi

    clear_screen
    hr
    echo "     📱  SCAN CLIENT QR CODE 📱        "
    hr
    local _fmt_lbl="Standard WG"
    [ "$req_fmt" = "awg" ] && _fmt_lbl="AmneziaWG"
    [ "$req_fmt" = "wg_443" ] && _fmt_lbl="Stealth :${fb_port:-443}"
    echo " Client: $c_name (${_fmt_lbl})"
    echo " File  : $conf_file"
    hd

    if command -v qrencode >/dev/null 2>&1; then
        qrencode -m 2 -t ANSIUTF8 < "$use_conf"
        hd
        if [ "$req_fmt" = "awg" ]; then
            echo " Scan with AmneziaWG / Amnezia VPN App:"
        else
            echo " Scan with WireGuard App (iOS/Android):"
        fi
        echo " 1. Open App -> Tap '+'"
        echo " 2. Select 'Create from QR code'"
        echo " 3. Scan the code above to connect!"
    else
        echo "ℹ️  'qrencode' utility not installed."
        echo "    Install with: $([ "$(detect_pkg_mgr)" = "apk" ] && echo "apk add qrencode" || echo "opkg install qrencode")"
        hd
        echo " Sanitized Profile (Keys Masked):"
        echo ""
        sed -E 's/^([[:space:]]*(PrivateKey|PublicKey|PresharedKey)[[:space:]]*=[[:space:]]*).*/\1[PROTECTED_IN_VAULT]/' "$use_conf"
    fi
    [ -n "$tmp_awg" ] && rm -f "$tmp_awg" 2>/dev/null
    hr
    return 0
}

_ensure_synced_ovpn_profile() {
    local c_name="$1" o_mode="${2:-tcp443}" o_suffix="tcp443"
    is_valid_peer_name "$c_name" || return 1
    case "$o_mode" in
        ovpn_udp|udp|udp1194) o_suffix="udp1194" ;;
    esac
    _OVPN_SYNCED_FILE="${OVPN_SRV_CLIENTS_DIR}/${c_name}-${o_suffix}.ovpn"
    if [ ! -s "$_OVPN_SYNCED_FILE" ]; then
        generate_ovpn_client_profiles "$c_name" >/dev/null 2>&1 || true
    fi
    [ -s "$_OVPN_SYNCED_FILE" ] || return 1

    local s_ep ovpn_ep ovpn_udp_p ovpn_tcp_p ovpn_tcp_pr ovpn_udp_pr tmp_ovpn _rov_u
    s_ep=$(detect_external_endpoint)
    ovpn_ep="${s_ep#[}"
    ovpn_ep="${ovpn_ep%]}"
    ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9'); [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
    ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9'); [ -z "$ovpn_tcp_p" ] && ovpn_tcp_p=443
    ovpn_tcp_pr="tcp-client"
    ovpn_udp_pr="udp"
    case "$ovpn_ep" in
        *:*) ovpn_tcp_pr="tcp6-client"; ovpn_udp_pr="udp6" ;;
    esac
    if [ -n "$ovpn_ep" ]; then
        tmp_ovpn="${_OVPN_SYNCED_FILE}.tmp.$$"
        _rov_u=$(umask)
        umask 077
        awk -v suf="$o_suffix" -v ep="$ovpn_ep" -v tp="$ovpn_tcp_p" -v up="$ovpn_udp_p" -v tpr="$ovpn_tcp_pr" -v upr="$ovpn_udp_pr" '
            BEGIN { rc=0 }
            /^# WGOPilot Inbound OpenVPN Travel Profile/ {
                if (suf == "udp1194") print "# WGOPilot Inbound OpenVPN Travel Profile (Fast UDP :" up ")"
                else print "# WGOPilot Inbound OpenVPN Travel Profile (Stealth TCP :" tp ")"
                next
            }
            /^proto / {
                print "proto " (suf == "udp1194" ? upr : tpr)
                next
            }
            /^remote / {
                rc++
                if (suf == "udp1194") {
                    if (rc == 1) print "remote " ep " " up " " upr
                    else if (rc == 2) print "remote " ep " " tp " " tpr
                    else print
                } else {
                    if (rc == 1) print "remote " ep " " tp " " tpr
                    else if (rc == 2) print "remote " ep " " up " " upr
                    else print
                }
                next
            }
            { print }
        ' "$_OVPN_SYNCED_FILE" > "$tmp_ovpn" 2>/dev/null && mv -f "$tmp_ovpn" "$_OVPN_SYNCED_FILE" 2>/dev/null
        rm -f "$tmp_ovpn" 2>/dev/null
        chmod 600 "$_OVPN_SYNCED_FILE" 2>/dev/null
        umask "$_rov_u"
    fi
    return 0
}

show_ovpn_conf() {
    local c_name="$1" o_mode="${2:-ovpn_tcp}"
    if ! is_valid_peer_name "$c_name"; then
        echo "❌ Invalid client name."
        return 1
    fi
    local o_suffix="tcp443"
    case "$o_mode" in
        ovpn_udp|udp|udp1194) o_suffix="udp1194" ;;
    esac
    if [ -z "$c_name" ] || { [ ! -s "${SERVER_CLIENTS_DIR}/${c_name}.conf" ] && ! grep -q "^${c_name}|" "$SERVER_CLIENTS_DB" 2>/dev/null; }; then
        printf '%s\n' "❌ Client '$c_name' not found." | fold -s -w 42
        return 1
    fi
    if ! _ensure_synced_ovpn_profile "$c_name" "$o_suffix"; then
        echo "❌ Could not generate .ovpn profile"
        printf '%s\n' "   for '$c_name' (check openssl)." | fold -s -w 42
        return 1
    fi
    local ov_udp_p ov_tcp_p mode_lbl
    ov_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9'); [ -z "$ov_udp_p" ] && ov_udp_p=1194
    ov_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9'); [ -z "$ov_tcp_p" ] && ov_tcp_p=443
    if [ "$o_suffix" = "udp1194" ]; then
        mode_lbl="Fast UDP :${ov_udp_p}"
    else
        mode_lbl="Stealth TCP :${ov_tcp_p}"
    fi

    clear_screen
    hr
    echo "   🛡️  INBOUND .OVPN TRAVEL PROFILE   "
    hr
    echo " Client : $c_name ($mode_lbl)" | fold -s -w 42
    echo " Path   : $_OVPN_SYNCED_FILE" | fold -s -w 42
    echo " Note   : Private key & tls-crypt are"
    echo "          masked on screen; export below"
    echo "          or download via Web Cockpit."
    hd
    awk '
        /^<key>/       { print; print "[PROTECTED_IN_VAULT]"; in_sec=1; next }
        /^<\/key>/     { in_sec=0; print; next }
        /^<tls-crypt>/ { print; print "[PROTECTED_IN_VAULT]"; in_sec=1; next }
        /^<\/tls-crypt>/ { in_sec=0; print; next }
        !in_sec        { print }
    ' "$_OVPN_SYNCED_FILE"
    hr

    if type is_interactive_tty >/dev/null 2>&1 && is_interactive_tty; then
        local out_file="/tmp/${c_name}-${o_suffix}.ovpn"
        if confirm_prompt "Export full .ovpn to /tmp?" "n"; then
            echo ""
            echo " ⚠️  SECURITY WARNING:"
            echo " Exporting writes UNENCRYPTED client"
            echo " private key & tls-crypt key to:"
            echo "   ${out_file}" | fold -s -w 42
            echo " Transfer & delete when done!"
            if confirm_prompt "Proceed with export (chmod 600)?" "n"; then
                local _ex_u tmp_ex="/tmp/wgopilot_ovpn_exp.$$.tmp"
                _ex_u=$(umask)
                umask 077
                cp -f "$_OVPN_SYNCED_FILE" "$tmp_ex" 2>/dev/null && chmod 600 "$tmp_ex" 2>/dev/null && mv -f "$tmp_ex" "$out_file" 2>/dev/null
                rm -f "$tmp_ex" 2>/dev/null
                chmod 600 "$out_file" 2>/dev/null
                umask "$_ex_u"
                if [ -s "$out_file" ]; then
                    echo "✓ Exported: ${out_file}" | fold -s -w 42
                    local _lan_ip
                    _lan_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
                    _lan_ip="${_lan_ip%%/*}"
                    echo "  scp -O root@${_lan_ip}:${out_file} ." | fold -s -w 42
                else
                    echo "❌ Failed to export .ovpn file."
                fi
            else
                echo "⏩ Export cancelled."
            fi
        fi
    fi
    return 0
}

# Print sanitized client config file
show_conf() {
    local c_name="$1"
    local req_fmt="${2:-}"
    if ! is_valid_peer_name "$c_name"; then
        echo "❌ Invalid client name."
        return 1
    fi
    case "$req_fmt" in
        ovpn|ovpn_tcp|ovpn_udp|tcp443|udp1194)
            show_ovpn_conf "$c_name" "$req_fmt"
            return $?
            ;;
    esac
    local conf_file="${SERVER_CLIENTS_DIR}/${c_name}.conf"

    if [ ! -s "$conf_file" ]; then
        echo "❌ Config file for '$c_name' not found."
        return 1
    fi

    local fb_port=""
    if [ "$req_fmt" = "wg_443" ] || [ "$req_fmt" = "--port-443" ] || [ "$req_fmt" = "443" ]; then
        fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
        [ -z "$fb_port" ] && fb_port=443
    fi

    clear_screen
    hr
    echo "   📋  INBOUND CLIENT CONFIG (.conf) 📋   "
    hr
    echo " Client: $c_name"
    echo " Path  : $conf_file"
    echo " Note  : Cryptographic keys are masked on"
    echo "         screen; use QR or Web Download."
    hd
    if [ -n "$fb_port" ]; then
        sed -E \
            -e 's/^([[:space:]]*(PrivateKey|PublicKey|PresharedKey)[[:space:]]*=[[:space:]]*).*/\1[PROTECTED_IN_VAULT]/' \
            -e "s|^([[:space:]]*Endpoint[[:space:]]*=[[:space:]]*.*):[0-9]+[[:space:]]*\$|\1:${fb_port}|" \
            "$conf_file"
    else
        sed -E 's/^([[:space:]]*(PrivateKey|PublicKey|PresharedKey)[[:space:]]*=[[:space:]]*).*/\1[PROTECTED_IN_VAULT]/' "$conf_file"
    fi
    hr
    return 0
}

# List all clients with real-time handshake and transfer metrics
list_clients() {
    check_expired_clients
    clear_screen
    hr
    echo "     👥  INBOUND SERVER CLIENTS 👥       "
    hr

    if [ ! -s "$SERVER_CLIENTS_DB" ]; then
        echo " No clients configured yet."
        echo " Press '2' in the menu to add a client."
        hr
        return 0
    fi

    local live_dump=""
    if is_server_active; then
        live_dump=$(wg show wgserver dump 2>/dev/null)
    fi

    local now
    now=$(date +%s 2>/dev/null || echo 0)

    local _adm_pair="" _adm_ip="" _adm_peer=""
    if _adm_pair=$(detect_active_wgserver_admin_peer 2>/dev/null); then
        _adm_ip="${_adm_pair%%|*}"
        _adm_peer="${_adm_pair#*|}"
    fi
    local ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
    local ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
    [ -z "$ovpn_tcp_p" ] && ovpn_tcp_p=443

    local cnt=0
    local active_cnt=0
    local hs_limit
    hs_limit=$(get_handshake_timeout 2>/dev/null)
    hs_limit=${hs_limit:-180}

    while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
        [ -z "$c_name" ] && continue
        cnt=$((cnt + 1))
        [ "$c_en" = "0" ] || c_en="1"
        c_exp=$(echo "${c_exp:-0}" | tr -dc '0-9'); [ -z "$c_exp" ] && c_exp=0

        local hs_str="Never"
        local rx_bytes="0"
        local tx_bytes="0"
        local status_icon="⚪"
        local state_tag=""
        local wg_active=0

        if [ "$c_en" = "0" ]; then
            status_icon="⏸️"
            if [ "$c_exp" -gt 0 ] && [ "$now" -ge "$c_exp" ]; then
                state_tag=" [EXPIRED]"
            else
                state_tag=" [PAUSED]"
            fi
        else
            if [ -n "$live_dump" ] && [ -n "$c_pk" ]; then
                local _lp_pk _lp_hs _lp_rx _lp_tx
                while read -r _lp_pk _ _ _ _lp_hs _lp_rx _lp_tx _; do
                    [ "$_lp_pk" = "$c_pk" ] || continue
                    if [ -n "$_lp_hs" ] && [ "$_lp_hs" -gt 0 ] 2>/dev/null; then
                        local diff=$((now - _lp_hs))
                        if [ "$diff" -le "$hs_limit" ] 2>/dev/null; then
                            status_icon="🟢"
                            wg_active=1
                            active_cnt=$((active_cnt + 1))
                            hs_str="${diff}s ago"
                        else
                            status_icon="🟡"
                            hs_str="$(format_seconds "$diff") ago"
                        fi
                    fi
                    rx_bytes="${_lp_rx:-0}"
                    tx_bytes="${_lp_tx:-0}"
                    break
                done <<EOF
$live_dump
EOF
            fi

            local _ovpn_info="" _o_proto="" _o_rx="" _o_tx="" _o_vip=""
            if _ovpn_info=$(lookup_ovpn_server_peer_status "$c_name" 2>/dev/null); then
                IFS='|' read -r _o_proto _ _o_rx _o_tx _ _o_vip <<EOF
$_ovpn_info
EOF
                rx_bytes=$(( ${rx_bytes:-0} + ${_o_rx:-0} ))
                tx_bytes=$(( ${tx_bytes:-0} + ${_o_tx:-0} ))
                if [ "$wg_active" -eq 0 ]; then
                    status_icon="🟢"
                    active_cnt=$((active_cnt + 1))
                    if [ "$_o_proto" = "ovpn_tcp" ]; then
                        hs_str="🟢 Connected (OpenVPN TCP :${ovpn_tcp_p})"
                    else
                        hs_str="🟢 Connected (OpenVPN UDP :${ovpn_udp_p})"
                    fi
                fi
            fi
        fi

        if { [ -n "$_adm_peer" ] && [ "$c_name" = "$_adm_peer" ]; } || { [ -n "$_adm_ip" ] && [ "$c_ip" = "$_adm_ip" ]; }; then
            state_tag="${state_tag} [🧳 ACTIVE SESSION]"
        fi

        local rx_fmt=$(format_bytes "$rx_bytes")
        local tx_fmt=$(format_bytes "$tx_bytes")

        echo " ${status_icon} Client #${cnt}: ${c_name}${state_tag}"
        echo "    IP        : ${c_ip}"
        [ -n "$_o_vip" ] && echo "    OVPN IP   : ${_o_vip}"
        [ -n "$c_sub" ] && echo "    Site2Site : ${c_sub}"
        if [ "$c_exp" -gt 0 ] && [ "$now" -lt "$c_exp" ]; then
            local rem_d=$(( (c_exp - now + 86399) / 86400 ))
            echo "    Expires   : in ~${rem_d}d"
        fi
        echo "    Handshake : ${hs_str}"
        echo "    Transfer  : ↓ ${rx_fmt} / ↑ ${tx_fmt}"
        hd
    done < "$SERVER_CLIENTS_DB"
    unset -v c_psk

    echo " Total: ${cnt} client(s) (${active_cnt} active now)"
    hr
    return 0
}

# Synchronize existing client .conf profiles with updated server parameters
sync_server_client_confs() {
    [ ! -d "$SERVER_CLIENTS_DIR" ] && return 0
    load_config
    local s_port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}")
    local s_ep=$(detect_external_endpoint)
    local s_routing=$(get_config_value "SERVER_ROUTING" "full")
    local s_dns=$(get_dynamic_server_client_dns)
    local s_ka=$(get_config_value "SERVER_KEEPALIVE" "${DEFAULT_WG_KEEPALIVE:-25}")

    local allowed_ips="0.0.0.0/0, ::/0"
    if [ "$s_routing" = "lan_only" ]; then
        local lan_sub
        lan_sub=$(get_lan_cidr)
        local srv_sub_cfg=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
        local srv_net
        srv_net=$(compute_masked_cidr "$srv_sub_cfg" 2>/dev/null)
        allowed_ips="${lan_sub}, ${srv_net}"
    fi

    local inbound_mirror_dir="${CONFIG_DIR:-/etc/wgopilot/wg_config}/custom/inbound_server"
    local fmt_ep
    fmt_ep=$(format_wg_endpoint_host "$s_ep")
    local _sc_u=$(umask)
    umask 077
    for cf in "${SERVER_CLIENTS_DIR}"/*.conf "${inbound_mirror_dir}"/*.conf; do
        [ ! -f "$cf" ] && continue
        local _sc_tmp="${cf}.tmp.$$"
        if sed \
            -e "s|^DNS = .*|DNS = ${s_dns}|" \
            -e "s|^Endpoint = .*|Endpoint = ${fmt_ep}:${s_port}|" \
            -e "s|^AllowedIPs = .*|AllowedIPs = ${allowed_ips}|" \
            -e "s|^PersistentKeepalive = .*|PersistentKeepalive = ${s_ka}|" \
            "$cf" > "$_sc_tmp" 2>/dev/null && [ -s "$_sc_tmp" ]; then
            chmod 600 "$_sc_tmp" 2>/dev/null
            mv -f "$_sc_tmp" "$cf" 2>/dev/null || rm -f "$_sc_tmp" 2>/dev/null
            chmod 600 "$cf" 2>/dev/null
        else
            rm -f "$_sc_tmp" 2>/dev/null
        fi
    done
    umask "$_sc_u"
    if [ -d "$OVPN_SRV_CLIENTS_DIR" ] || [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ]; then
        sync_all_ovpn_client_profiles >/dev/null 2>&1 || true
    fi
    return 0
}

# Configure public endpoint & Built-in 7-Provider DDNS Auto-Updater
configure_endpoint() {
    while true; do
        load_config
        clear_screen
        hr
        echo "  🌐  ENDPOINT & DDNS AUTO-UPDATER 🌐   "
        hr
        local cur_ep auto_ip ddns_en ddns_prov ddns_dom ddns_tok_set
        cur_ep=$(get_config_value "SERVER_ENDPOINT" "")
        auto_ip=$(detect_external_endpoint)
        ddns_en=$(get_config_value "DDNS_ENABLED" "0")
        ddns_prov=$(get_config_value "DDNS_PROVIDER" "duckdns")
        ddns_dom=$(get_config_value "DDNS_DOMAIN" "")
        ddns_tok_set=0
        if vault_has_secret "ddns_token" 2>/dev/null || [ -n "$(get_config_value "DDNS_TOKEN" "")" ]; then
            ddns_tok_set=1
        fi
        local ep_disp="${cur_ep:-Auto ($auto_ip)}"
        local ddns_en_disp="⚪ Disabled"
        [ "$ddns_en" = "1" ] && ddns_en_disp="🟢 Enabled (Auto-Sync)"
        local ddns_tok_disp="⚪ Not Set"
        [ "$ddns_tok_set" -eq 1 ] && ddns_tok_disp="🟢 Sealed in Vault"
        echo " Endpoint : $(printf '%s' "$ep_disp" | cut -c1-29)"
        echo " DDNS Sync: ${ddns_en_disp}"
        echo " Provider : ${ddns_prov:-duckdns}"
        echo " Domain   : $(printf '%s' "${ddns_dom:-Unset}" | cut -c1-29)"
        echo " Token    : ${ddns_tok_disp}"
        hd
        echo "  1) 🌐 Set Endpoint Host / Auto WAN"
        echo "  2) 🔄 Toggle DDNS Auto-Updater"
        echo "  3) 🏷️  Select DDNS Provider (7)"
        echo "  4) ✏️  Set DDNS Domain / Update URL"
        echo "  5) 🔐 Set DDNS Token (Vault)"
        echo "  6) ⚡ Sync / Test DDNS Update Now"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-6, 00]: "
        local ep_opt=""
        if ! read_choice ep_opt; then return 0; fi
        case "$ep_opt" in
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            1)
                echo ""
                echo "Enter DDNS hostname or IP, or '-' for"
                echo "auto-detected WAN IP."
                printf "Endpoint [0 cancel, '-' auto]: "
                local new_ep=""
                if ! read_choice new_ep; then return 0; fi
                new_ep=$(printf '%s' "$new_ep" | tr -d '\r ')
                if [ "$new_ep" = "-" ] || [ "$new_ep" = "auto" ]; then
                    set_config_value "SERVER_ENDPOINT" ""
                    sync_server_client_confs
                    echo "✓ Reset to auto-detected WAN IP."
                elif [ -n "$new_ep" ] && [ "$new_ep" != "0" ] && [ "$new_ep" != "q" ]; then
                    if is_valid_hostname "$new_ep"; then
                        set_config_value "SERVER_ENDPOINT" "$new_ep"
                        sync_server_client_confs
                        echo "✓ Endpoint updated: $new_ep" | fold -s -w 42
                    else
                        echo "❌ Invalid endpoint (must be a valid"
                        echo "   DDNS hostname or IPv4 address)."
                    fi
                else
                    echo "⏩ Endpoint unchanged."
                fi
                pause
                ;;
            2)
                if [ "$ddns_en" = "1" ]; then
                    _srv_apply_setting DDNS_ENABLED 0
                else
                    _srv_apply_setting DDNS_ENABLED 1
                fi
                sync_server_client_confs
                pause
                ;;
            3)
                clear_screen
                hr
                echo "     🏷️  SELECT DDNS PROVIDER (7) 🏷️    "
                hr
                echo " Current: ${ddns_prov:-duckdns}"
                hd
                echo "  1) 🦆 duckdns      (duckdns.org)"
                echo "  2) 🌐 noip         (No-IP)"
                echo "  3) ⚡ dynu         (Dynu DNS)"
                echo "  4) ☁️  cloudflare   (Cloudflare® API)"
                echo "  5) 🆓 freedns      (Afraid.org)"
                echo "  6) 🔗 custom_url   (Webhook URL)"
                echo "  7) 📦 openwrt_ddns (ddns-scripts)"
                echo "  0) $(get_menu_exit_label)"
                echo_cockpit_exit
                hr
                printf "Option [0/q back, 1-7, 00]: "
                local dp_ch="" dp_tgt=""
                if ! read_choice dp_ch; then return 0; fi
                case "$dp_ch" in
                    00) return 99 ;;
                    1|duckdns)      dp_tgt="duckdns" ;;
                    2|noip)         dp_tgt="noip" ;;
                    3|dynu)         dp_tgt="dynu" ;;
                    4|cloudflare)   dp_tgt="cloudflare" ;;
                    5|freedns)      dp_tgt="freedns" ;;
                    6|custom_url)   dp_tgt="custom_url" ;;
                    7|openwrt_ddns) dp_tgt="openwrt_ddns" ;;
                    0|[qQ]|"") echo "⏩ Provider unchanged." ;;
                    *) echo "❌ Invalid DDNS provider." ;;
                esac
                if [ -n "$dp_tgt" ]; then
                    _srv_apply_setting DDNS_PROVIDER "$dp_tgt"
                fi
                pause
                ;;
            4)
                echo ""
                if [ "$ddns_prov" = "custom_url" ]; then
                    echo "Enter hostname or http(s) webhook URL"
                    echo "({IP}, {IPV6}, {DOMAIN}, {TOKEN})."
                else
                    echo "Enter DDNS hostname (e.g."
                    echo "myhome.duckdns.org) or '-' to clear."
                fi
                printf "Domain/URL [0 cancel]: "
                local new_dom=""
                if ! read_choice new_dom; then return 0; fi
                new_dom=$(printf '%s' "$new_dom" | tr -d '\r ')
                if [ "$new_dom" = "-" ] || [ "$new_dom" = "clear" ]; then
                    _srv_apply_setting DDNS_DOMAIN ""
                    sync_server_client_confs
                elif [ -n "$new_dom" ] && [ "$new_dom" != "0" ] && [ "$new_dom" != "q" ] && [ "$new_dom" != "Q" ]; then
                    if _srv_apply_setting DDNS_DOMAIN "$new_dom"; then
                        sync_server_client_confs
                    fi
                else
                    echo "⏩ DDNS domain unchanged."
                fi
                pause
                ;;
            5)
                echo ""
                case "$ddns_prov" in
                    duckdns)      echo "Hint: DuckDNS account token" ;;
                    noip|dynu)    echo "Hint: Format username:password" ;;
                    cloudflare)   echo "Hint: ZONE_ID:API_TOKEN" ;;
                    freedns)      echo "Hint: FreeDNS token or update URL" ;;
                    custom_url)   echo "Hint: Optional {TOKEN} secret" ;;
                    openwrt_ddns) echo "Hint: Uses /etc/config/ddns" ;;
                esac
                printf "DDNS Token [hidden, '-' clear]: "
                local new_tok=""
                if ! _srv_read_secret new_tok; then return 0; fi
                if [ -z "$new_tok" ] || [ "$new_tok" = "0" ]; then
                    unset -v new_tok
                    echo "⏩ DDNS token unchanged."
                elif [ "$new_tok" = "-" ] || [ "$new_tok" = "clear" ]; then
                    unset -v new_tok
                    set_config_value "DDNS_TOKEN" ""
                    vault_delete_secret "ddns_token" 2>/dev/null || true
                    echo "✓ DDNS token cleared from Vault."
                elif [ "$new_tok" != "$(printf '%s' "$new_tok" | tr -d '"\\\r\n')" ]; then
                    unset -v new_tok
                    echo "❌ Token cannot contain quotes,"
                    echo "   backslashes, or newlines."
                else
                    if vault_set_secret "ddns_token" "$new_tok" 2>/dev/null || vault_store_secret "ddns_token" "$new_tok" 2>/dev/null; then
                        set_config_value "DDNS_TOKEN" ""
                        echo "✓ DDNS token sealed in Hardware Vault."
                    else
                        echo "❌ Failed to seal token in Vault."
                    fi
                    unset -v new_tok
                fi
                pause
                ;;
            6)
                echo ""
                echo "⏳ Running DDNS update..."
                local _dd_out=""
                _dd_out=$("${HELPERS_DIR}/settings_api.sh" --update-ddns 2>/dev/null)
                cli_print_json_result "$_dd_out" "DDNS updated successfully." "DDNS update failed."
                pause
                ;;
        esac
    done
}

prompt_select_server_client() {
    local hdr_title="$1"
    local prompt_verb="${2:-Select}"
    local disp_mode="${3:-plain}"
    local empty_msg="${4:-ℹ️  No clients configured yet.}"
    SELECTED_CLIENT_NAME=""
    SELECTED_CLIENT_LINE=""
    if [ ! -s "$SERVER_CLIENTS_DB" ]; then
        echo "$empty_msg"
        pause
        return 2
    fi
    clear_screen
    hr
    echo "$hdr_title"
    hr
    local c_idx=0 c_name c_ip c_pk c_psk c_date c_en c_exp c_sub
    while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
        [ -z "$c_name" ] && continue
        c_idx=$((c_idx + 1))
        if [ "$disp_mode" = "status" ]; then
            local st_tag="🟢 Enabled"
            [ "$c_en" = "0" ] && st_tag="⏸️ Paused"
            echo "  ${c_idx}) ${c_name} (${c_ip}) — ${st_tag}"
        else
            echo "  ${c_idx}) ${c_name} (${c_ip})"
            [ "$disp_mode" = "subnet" ] && [ -n "$c_sub" ] && echo "      Subnet: ${c_sub}"
        fi
    done < "$SERVER_CLIENTS_DB"
    hr
    printf '%s client [1-%s, 0 cancel, 00]: ' "$prompt_verb" "$c_idx"
    local c_sel=""
    if ! read_choice c_sel; then return 3; fi
    [ "$c_sel" = "00" ] && return 99
    c_sel=$(echo "$c_sel" | tr -dc '0-9')
    if [ -n "$c_sel" ] && [ "$c_sel" -gt 0 ] && [ "$c_sel" -le "$c_idx" ]; then
        SELECTED_CLIENT_LINE=$(sed -n "${c_sel}p" "$SERVER_CLIENTS_DB")
        SELECTED_CLIENT_NAME=$(printf '%s' "$SELECTED_CLIENT_LINE" | cut -d'|' -f1)
        [ -n "$SELECTED_CLIENT_NAME" ] && return 0
    fi
    return 1
}
configure_port_subnet() {
    local _active_adm=""
    if _active_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
        local _adm_ip=$(printf '%s' "$_active_adm" | cut -d'|' -f1)
        local _adm_nm=$(printf '%s' "$_active_adm" | cut -d'|' -f2)
        echo "❌ Travel Self-Lockout Guard:"
        echo "   Connected via '${_adm_nm}' (${_adm_ip})." | fold -s -w 42
        echo "   Changing Port/Subnet remotely would"
        echo "   disconnect your active travel tunnel."
        pause
        return 1
    fi
    clear_screen
    hr
    echo "   ⚙️  SERVER PORT & SUBNET SETTINGS ⚙️  "
    hr
    load_config
    local cur_port
    cur_port=$(get_config_value "SERVER_PORT" "${DEFAULT_SERVER_PORT:-51821}")
    local cur_sub
    cur_sub=$(select_initial_server_subnet)

    echo "Current Port   : $cur_port"
    echo "Current Subnet : $cur_sub"
    hd
    printf "Server Port [443/1024-65535, keep]: "
    local new_p
    if ! read_choice new_p; then return 0; fi
    new_p=$(echo "$new_p" | tr -d '\r ')
    if [ -n "$new_p" ] && [ "$new_p" != "0" ]; then
        if echo "$new_p" | grep -qE '^[0-9]+$' && { [ "$new_p" -eq 443 ] || { [ "$new_p" -ge 1024 ] && [ "$new_p" -le 65535 ]; }; }; then
            set_config_value "SERVER_PORT" "$new_p"
            echo "✓ Port set to: $new_p"
        else
            echo "❌ Invalid port (443 or 1024-65535)."
            pause
            return 1
        fi
    fi

    printf "Enter Subnet [default 10.10.10.1/24]: "
    local new_s
    if ! read_choice new_s; then return 0; fi
    new_s=$(echo "$new_s" | tr -d '\r ')
    if [ -n "$new_s" ] && [ "$new_s" != "0" ]; then
        if is_valid_ipv4_cidr "$new_s"; then
            if ! validate_server_subnet_no_conflict "$new_s"; then
                pause
                return 1
            fi
            set_config_value "SERVER_SUBNET" "$new_s"
            echo "✓ Subnet set to: $new_s"
        else
            echo "❌ Invalid IPv4 CIDR subnet (e.g. 10.10.10.1/24)."
            pause
            return 1
        fi
    fi

    rm -f /tmp/wgopilot_srv_heal.count 2>/dev/null
    sync_server_client_confs
    if is_server_active; then
        echo ""
        echo "Restarting server to apply changes..."
        start_server
    fi
    pause
}

# Configure client routing mode (Full vs LAN Only)
configure_routing() {
    clear_screen
    hr
    echo "      🔀  CLIENT ROUTING POLICY 🔀       "
    hr
    load_config
    local cur_mode
    cur_mode=$(get_config_value "SERVER_ROUTING" "full")

    echo "Current Mode: $([ "$cur_mode" = "lan_only" ] && echo "LAN-Only Split Tunnel" || echo "Full Internet Tunnel")"
    echo ""
    echo "Choose routing for remote clients:"
    echo "  1) 🌐 Full Internet Tunnel (0.0.0.0/0)"
    echo "     Route all remote client web traffic"
    echo "     and LAN traffic through home router."
    echo ""
    echo "  2) 🏠 LAN-Only Split Tunnel"
    echo "     Remote client only accesses home"
    echo "     devices (NAS, cameras, PCs);"
    echo "     general web traffic stays on phone."
    echo "  0) $(get_menu_exit_label)"
    echo_cockpit_exit
    hr
    printf "Option [0/q back, 1-2, 00]: "
    local r_sel
    if ! read_choice r_sel; then return 0; fi
    case "$r_sel" in
        00) return 99 ;;
        1)
            set_config_value "SERVER_ROUTING" "full"
            sync_server_client_confs
            echo "✓ Set to Full Internet Tunnel."
            ;;
        2)
            set_config_value "SERVER_ROUTING" "lan_only"
            sync_server_client_confs
            echo "✓ Set to LAN-Only Split Tunnel."
            ;;
        *)
            echo "⏩ Routing policy unchanged."
            ;;
    esac
    pause
}

# Interactive Cockpit Menu
server_menu() {
    local _cached_s_ep="" _cached_nat_raw="" _cached_nat_done=0
    while true; do
        load_config
        ensure_server_dirs
        clear_screen
        local srv_tab="${SRV_ACTIVE_TAB:-wg}"
        hr
        echo "   🛡️  INBOUND VPN SERVER (REMOTE) 🛡️  "
        if [ "$srv_tab" = "ovpn" ]; then
            echo " Tabs: [○ WireGuard]  [● OpenVPN]  (T=Tab)"
        else
            echo " Tabs: [● WireGuard]  [○ OpenVPN]  (T=Tab)"
        fi
        hr

        if [ "$srv_tab" = "ovpn" ]; then
            local ovpn_inst=0
            command -v openvpn >/dev/null 2>&1 && ovpn_inst=1
            local ovpn_srv_up=0
            is_ovpn_server_active && ovpn_srv_up=1
            local _ov_t _ov_u
            _ov_t=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
            _ov_u=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
            _ov_t="${_ov_t:-443}"
            _ov_u="${_ov_u:-1194}"
            echo " Engine   : OpenVPN® (TCP:${_ov_t}/UDP:${_ov_u})"
            if [ $ovpn_inst -eq 1 ]; then
                echo " Package  : 🟢 Installed (openvpn-openssl)"
                echo " Inbound  : $([ $ovpn_srv_up -eq 1 ] && echo "🟢 Active (TCP:${_ov_t}/UDP:${_ov_u})" || echo "⚪ Stopped")"
            else
                echo " Package  : 📦 Not Installed (Optional)"
                echo " Need     : openvpn-openssl + kmod-tun"
            fi
            hd
            if [ $ovpn_inst -eq 1 ]; then
                if [ $ovpn_srv_up -eq 1 ]; then
                    echo "  1) 🛑 Stop Inbound Server (OpenVPN®)"
                else
                    echo "  1) 🟢 Start Inbound Server (OpenVPN®)"
                fi
                echo "  2) 🛡️  Outbound OpenVPN® Profiles"
                echo "  3) 📦 Uninstall OpenVPN® Package"
                echo "  4) 📋 Peer .ovpn Profile (TCP/UDP)"
            else
                echo "  1) 📥 Install OpenVPN® Engine Now"
            fi
            echo "  T) 🔄 Switch Tab -> [WireGuard®]"
            hd
            echo_related_hint
            echo "  0) $(get_menu_exit_label)"
            echo_cockpit_exit
            hr
            if [ $ovpn_inst -eq 1 ]; then
                printf "Option [0/q back, 1-4, T, J, 00, ?]: "
            else
                printf "Option [0/q back, 1, T, J, 00, ?]: "
            fi
            local ov_ch=""
            if ! read_choice ov_ch; then return 0; fi
            case "$ov_ch" in
                \?|help|h|[hH])
                    local doc_h="${HELPERS_DIR}/help_viewer.sh"
                    [ -f "$doc_h" ] && "$doc_h" "server"
                    ;;
                [tT])
                    SRV_ACTIVE_TAB="wg"
                    ;;
                [jJ])
                    related_tools_menu server "Inbound Server"
                    [ $? -eq 99 ] && return 99
                    ;;
                1)
                    if [ $ovpn_inst -eq 1 ]; then
                        local _ov_out=""
                        if [ $ovpn_srv_up -eq 1 ]; then
                            _ov_out=$(stop_ovpn_server)
                            cli_print_json_result "$_ov_out" "Inbound Server for OpenVPN® stopped." "Inbound Server for OpenVPN® stop failed."
                        else
                            _ov_out=$(start_ovpn_server)
                            cli_print_json_result "$_ov_out" "Inbound Server for OpenVPN® started." "Inbound Server for OpenVPN® start failed."
                        fi
                        pause
                    else
                        if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                            local _oi_out
                            _oi_out=$(sh "${HELPERS_DIR}/openvpn_engine.sh" --install)
                            cli_print_json_result "$_oi_out" "OpenVPN® engine installed." "OpenVPN® install failed."
                        fi
                        pause
                    fi
                    ;;
                2)
                    if [ $ovpn_inst -eq 1 ]; then
                        launch_tool ovpn-engine
                        [ $? -eq 99 ] && return 99
                    fi
                    ;;
                3)
                    if [ $ovpn_inst -eq 1 ] && confirm_prompt "Uninstall OpenVPN® package from router?" "n"; then
                        stop_ovpn_server >/dev/null 2>&1
                        if [ -f "${HELPERS_DIR}/openvpn_engine.sh" ]; then
                            local _ou_out
                            _ou_out=$(sh "${HELPERS_DIR}/openvpn_engine.sh" --uninstall)
                            cli_print_json_result "$_ou_out" "OpenVPN® engine removed." "OpenVPN® uninstall failed."
                        fi
                        pause
                    fi
                    ;;
                4)
                    if [ $ovpn_inst -eq 1 ]; then
                        prompt_select_server_client "     🛡️  SELECT CLIENT FOR .OVPN 🛡️     " "Select" "plain"
                        case $? in
                            99) return 99 ;;
                            3) return 0 ;;
                            2) continue ;;
                            0)
                                echo ""
                                echo "Select OpenVPN® travel profile:"
                                echo "  1) 🛡️ Stealth TCP :${_ov_t} (Default)"
                                echo "  2) ⚡ Fast UDP    :${_ov_u}"
                                printf "Format [1-2, 0 cancel]: "
                                local _ov_fmt=""
                                if ! read_choice _ov_fmt; then return 0; fi
                                case "$_ov_fmt" in
                                    2|udp) show_conf "$SELECTED_CLIENT_NAME" "ovpn_udp" ;;
                                    1|""|tcp) show_conf "$SELECTED_CLIENT_NAME" "ovpn_tcp" ;;
                                    0|[qQ]) echo "⏩ Cancelled." ;;
                                    *) echo "❌ Invalid format." ;;
                                esac
                                ;;
                        esac
                        pause
                    fi
                    ;;
                00) return 99 ;;
                0|[qQ]) return 0 ;;
            esac
            continue
        fi

        local is_up=0
        local status_str="⚪ Disabled"
        if is_server_active; then
            is_up=1
            local s_p=$(get_config_value "SERVER_PORT" "51821")
            status_str="🟢 Active (Port ${s_p})"
        fi

        local _cfg_s_ep=$(get_config_value "SERVER_ENDPOINT" "")
        local s_ep="$_cfg_s_ep"
        if [ -z "$s_ep" ]; then
            [ -z "$_cached_s_ep" ] && _cached_s_ep=$(detect_external_endpoint)
            s_ep="$_cached_s_ep"
        fi
        local s_port=$(get_config_value "SERVER_PORT" "51821")
        local s_sub=$(get_config_value "SERVER_SUBNET" "10.10.10.1/24")
        local s_rout=$(get_config_value "SERVER_ROUTING" "full")
        local rout_disp="Full Tunnel"
        [ "$s_rout" = "lan_only" ] && rout_disp="LAN Only"

        local client_count=0
        [ -f "$SERVER_CLIENTS_DB" ] && client_count=$(grep -c '^[a-zA-Z0-9]' "$SERVER_CLIENTS_DB" 2>/dev/null || echo 0)

        echo " Status   : ${status_str}"
        if [ "$(get_config_value "SERVER_OVPN_ENABLED" "0")" = "1" ] || is_ovpn_server_active; then
            local _ov_u=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
            local _ov_t=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
            if is_ovpn_server_active; then
                echo " OVPN     : 🟢 UDP:${_ov_u:-1194} / TCP:${_ov_t:-443}"
            else
                echo " OVPN     : ⚪ Stopped (${_ov_u:-1194}/${_ov_t:-443})"
            fi
        fi
        echo " Endpoint : $(format_wg_endpoint_host "$s_ep"):${s_port}"
        local _nat_raw=""
        if [ "$_cached_nat_done" != "1" ]; then
            _cached_nat_raw=$(detect_wan_nat_posture 2>/dev/null)
            _cached_nat_done=1
        fi
        _nat_raw="$_cached_nat_raw"
        case "$_nat_raw" in
            cgnat*)      echo " NAT Type : ⚠️ CGNAT (Opt 13 Mesh/Guard)" ;;
            double_nat*) echo " NAT Type : ⚠️ Double-NAT (Opt 13 UPnP)" ;;
        esac
        echo " Subnet   : ${s_sub}"
        echo " Clients  : ${client_count} configured"
        echo " Routing  : ${rout_disp}"
        local _menu_adm=""
        if _menu_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
            local _m_adm_ip="${_menu_adm%%|*}"
            local _m_adm_peer="${_menu_adm#*|}"
            if [ -n "$_m_adm_peer" ] && [ "$_m_adm_peer" != "$_m_adm_ip" ]; then
                echo " Session  : 🧳 ${_m_adm_peer} (${_m_adm_ip})"
            else
                echo " Session  : 🧳 Remote (${_m_adm_ip})"
            fi
        fi
        hd
        if [ $is_up -eq 1 ]; then
            echo "  1) 🛑 Stop Inbound VPN Server"
        else
            echo "  1) 🟢 Start Inbound VPN Server"
        fi
        echo "  2) 📱 Add Client Profile (Phone/PC)"
        echo "  3) 📲 Show QR Code for Client"
        echo "  4) 📋 Client Config (.conf / .ovpn)"
        echo "  5) 👥 List Connected Clients & Stats"
        echo "  6) 🗑️  Revoke / Delete Client"
        echo "  7) 🌐 Endpoint & DDNS Auto-Updater"
        echo "  8) ⚙️  Configure Port & Subnet"
        echo "  9) 🔀 Configure Client Routing Mode"
        local dh_state="⚪ OFF (WAN exit)"
        [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ] && dh_state="🟢 ON (VPN only)"
        echo " 10) 🔒 Double-Hop: ${dh_state}"
        echo " 11) ⏸️  Pause / Resume Client Access"
        echo " 12) 🏢 Site-to-Site & Expiry Settings"
        local rg_state="⚪ OFF"
        [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ] && rg_state="🟢 ON (Away Mode)"
        echo " 13) 🛫 Remote Guard: ${rg_state}"
        local d_gate_st="⚪ OFF"
        [ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" = "1" ] && d_gate_st="🟢 ON"
        echo "  R) ✏️  Rename Client Peer"
        echo "  V) 🚪 Verify 4 Travel Doors"
        echo "  D) 🛡️ Guest LAN Isolation [${d_gate_st}]"
        echo "  W) ⚡ Send Wake-on-LAN Packet"
        echo "  T) 🔄 Switch Tab -> [OpenVPN® Engine]"
        echo "  N) 🔔 Notifications"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        local choice=""
        while true; do
            printf "Opt [0/q,1-13,R/V/D/W/T/N/J,00,?]: "
            if ! read_choice choice; then return 0; fi
            [ -n "$choice" ] && break
        done

        case "$choice" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "server"
                ;;
            [rR])
                prompt_select_server_client "       ✏️  RENAME CLIENT PEER ✏️         " "Rename" "plain" "ℹ️  No clients to rename."
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0)
                        printf "New name [0/Enter cancel]: "
                        local _new_cn=""
                        if ! read_choice _new_cn; then return 0; fi
                        _new_cn=$(printf '%s' "$_new_cn" | tr -d '\r ')
                        if [ -n "$_new_cn" ] && [ "$_new_cn" != "0" ]; then
                            rename_client "$SELECTED_CLIENT_NAME" "$_new_cn"
                        else
                            echo "⏩ Rename cancelled."
                        fi
                        ;;
                esac
                pause
                ;;
            [vV])
                show_inbound_doors_cli
                pause
                ;;
            [dD])
                local cur_iso _iso_out
                cur_iso=$(get_config_value "SERVER_ISOLATE_LAN" "0")
                if [ "$cur_iso" = "1" ]; then
                    _iso_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --isolate-lan off)
                else
                    _iso_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --isolate-lan on)
                fi
                cli_print_json_result "$_iso_out" "Guest LAN Isolation updated." "Guest LAN Isolation failed."
                pause
                ;;
            [wW])
                printf "Enter target MAC address: "
                local wol_m="" wol_i="" _wol_out=""
                read_choice wol_m || continue
                if [ -n "$wol_m" ]; then
                    printf "Enter broadcast IP [Enter for default]: "
                    read_choice wol_i || continue
                    _wol_out=$(sh "${HELPERS_DIR}/censorship_shield.sh" --wol "$wol_m" "$wol_i")
                    cli_print_json_result "$_wol_out" "Wake-on-LAN packet sent." "Wake-on-LAN failed."
                fi
                pause
                ;;
            [tT])
                SRV_ACTIVE_TAB="ovpn"
                ;;
            [nN])
                launch_tool notif-engine
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu server "Inbound Server"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                if [ $is_up -eq 1 ]; then
                    if is_away_mode_active; then
                        if confirm_away_mode_change "Stop Inbound VPN Server (wgserver)"; then
                            toggle_server
                        else
                            echo "⏩ Stop server cancelled."
                        fi
                    elif confirm_prompt "Stop Inbound VPN Server (disconnects peers)?" "n" "server"; then
                        toggle_server
                    else
                        echo "⏩ Stop server cancelled."
                    fi
                else
                    toggle_server
                fi
                pause
                ;;
            2)
                clear_screen
                hr
                echo "        📱  ADD CLIENT PROFILE 📱         "
                hr
                echo "Enter a name for the remote device"
                echo "(e.g. iphone, laptop, cabin-router)."
                hd
                printf "Client Name [0 cancel]: "
                local n_name
                if ! read_choice n_name; then return 0; fi
                n_name=$(echo "$n_name" | tr -d '\r ')
                if [ -n "$n_name" ] && [ "$n_name" != "0" ]; then
                    printf "Remote LAN CIDR [Enter=none]: "
                    local n_sub=""
                    if ! read_choice n_sub; then return 0; fi
                    n_sub=$(echo "$n_sub" | tr -d '\r ')
                    printf "Expiry in Days [Enter=0/Never]: "
                    local n_exp=""
                    if ! read_choice n_exp; then return 0; fi
                    n_exp=$(echo "$n_exp" | tr -dc '0-9')
                    add_client "$n_name" "" "$n_sub" "${n_exp:-0}"
                else
                    echo "⏩ Client creation cancelled."
                fi
                pause
                ;;
            3)
                prompt_select_server_client "       📲  SELECT CLIENT FOR QR 📲        " "Select" "plain"
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0) show_qr "$SELECTED_CLIENT_NAME" ;;
                esac
                pause
                ;;
            4)
                prompt_select_server_client "      📋  SELECT CLIENT FOR CONFIG 📋     " "Select" "plain"
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0)
                        local _cf_u _cf_t
                        _cf_u=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9'); [ -z "$_cf_u" ] && _cf_u=1194
                        _cf_t=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9'); [ -z "$_cf_t" ] && _cf_t=443
                        echo ""
                        echo "Select profile format:"
                        echo "  1) ⚡ WireGuard® (.conf) [Default]"
                        echo "  2) 🛡️ OpenVPN® TCP :${_cf_t} (.ovpn)"
                        echo "  3) 🌐 OpenVPN® UDP :${_cf_u} (.ovpn)"
                        printf "Format [1-3, 0 cancel]: "
                        local _cf_fmt=""
                        if ! read_choice _cf_fmt; then return 0; fi
                        case "$_cf_fmt" in
                            ""|1|wg)
                                show_conf "$SELECTED_CLIENT_NAME"
                                ;;
                            2|ovpn|ovpn_tcp|tcp)
                                show_conf "$SELECTED_CLIENT_NAME" "ovpn_tcp"
                                ;;
                            3|ovpn_udp|udp)
                                show_conf "$SELECTED_CLIENT_NAME" "ovpn_udp"
                                ;;
                            0|[qQ])
                                echo "⏩ Cancelled."
                                ;;
                            *)
                                echo "❌ Invalid format choice."
                                ;;
                        esac
                        ;;
                esac
                pause
                ;;
            5)
                list_clients
                pause
                ;;
            6)
                prompt_select_server_client "       🗑️  REVOKE / DELETE CLIENT 🗑️    " "Delete" "plain" "ℹ️  No clients to revoke."
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0)
                        if confirm_prompt "Revoke and delete client '$SELECTED_CLIENT_NAME'?" "n"; then
                            remove_client "$SELECTED_CLIENT_NAME"
                        fi
                        ;;
                esac
                pause
                ;;
            7)
                configure_endpoint
                [ $? -eq 99 ] && return 99
                ;;
            8)
                if confirm_away_mode_change "Change Inbound Server Port & Subnet"; then
                    configure_port_subnet
                fi
                ;;
            9)
                if confirm_away_mode_change "Change Inbound Client Routing Mode"; then
                    configure_routing
                    [ $? -eq 99 ] && return 99
                fi
                ;;
            10)
                if ! confirm_away_mode_change "Toggle Inbound Server Double-Hop"; then
                    continue
                fi
                if [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ]; then
                    apply_double_hop 0 && echo "✓ Double-Hop OFF: WAN exit allowed."
                else
                    echo "Double-Hop routes remote clients"
                    echo "through your VPN tunnel only."
                    if confirm_prompt "Enable Double-Hop?" "y"; then
                        apply_double_hop 1 && echo "✓ Double-Hop ON."
                    fi
                fi
                pause
                ;;
            11)
                prompt_select_server_client "     ⏸️  PAUSE / RESUME CLIENT PEER ⏸️    " "Toggle" "status"
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0)
                        local target_en=$(printf '%s' "$SELECTED_CLIENT_LINE" | cut -d'|' -f6)
                        if [ "$target_en" != "0" ]; then
                            if is_away_mode_active; then
                                if confirm_away_mode_change "Pause Client Peer '${SELECTED_CLIENT_NAME}'"; then
                                    toggle_client_state "$SELECTED_CLIENT_NAME" "toggle"
                                fi
                            elif confirm_prompt "Pause access for client '${SELECTED_CLIENT_NAME}'?" "n" "server"; then
                                toggle_client_state "$SELECTED_CLIENT_NAME" "toggle"
                            fi
                        else
                            toggle_client_state "$SELECTED_CLIENT_NAME" "toggle"
                        fi
                        ;;
                esac
                pause
                ;;
            12)
                prompt_select_server_client "   🏢  SITE-TO-SITE & EXPIRY SETTINGS 🏢  " "Select" "subnet"
                case $? in
                    99) return 99 ;;
                    3) return 0 ;;
                    2) continue ;;
                    0)
                        if is_away_mode_active && ! confirm_away_mode_change "Edit Site-to-Site / Expiry '${SELECTED_CLIENT_NAME}'"; then
                            pause
                            continue
                        fi
                        printf "Remote LAN CIDR (- clear, Enter keep): "
                        local u_sub=""
                        if ! read_choice u_sub; then return 0; fi
                        u_sub=$(echo "$u_sub" | tr -d '\r ')
                        [ -z "$u_sub" ] && u_sub="keep"
                        printf "Expiry days (0 never, Enter keep): "
                        local u_exp=""
                        if ! read_choice u_exp; then return 0; fi
                        u_exp=$(echo "$u_exp" | tr -d '\r ')
                        [ -z "$u_exp" ] && u_exp="keep"
                        update_client_meta "$SELECTED_CLIENT_NAME" "$u_sub" "$u_exp"
                        ;;
                esac
                pause
                ;;
            13)
                remote_guard_menu
                [ $? -eq 99 ] && return 99
                ;;
            00)
                return 99
                ;;
            0|[qQ])
                return 0
                ;;
        esac
    done
}

# Detect physical WAN IP and NAT posture: public | double_nat | cgnat | offline
detect_wan_nat_posture() {
    local wan_if wan_ip ext_ip wan_ip6 posture="public"
    wan_if=$(detect_wan_dev 2>/dev/null)
    [ -z "$wan_if" ] && wan_if=$(uci -q get network.wan.device 2>/dev/null)
    [ -z "$wan_if" ] && wan_if=$(uci -q get network.wan.ifname 2>/dev/null)
    [ -z "$wan_if" ] && wan_if=$(ip -4 route show default 2>/dev/null | grep -v "${INTERFACE:-wgopilot}" | awk '/dev / {for(i=1;i<=NF;i++) if($i=="dev") {print $(i+1); exit}}')
    if [ -n "$wan_if" ]; then
        wan_ip=$(ip -4 addr show dev "$wan_if" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
        ext_ip=$(probe_physical_wan_public_ipv4 "$wan_if" 2>/dev/null || true)
    fi
    if [ -z "$ext_ip" ] && [ -s /tmp/wgopilot_srv_wan_ip ]; then
        local cached_pub=$(head -n1 /tmp/wgopilot_srv_wan_ip 2>/dev/null | tr -d '\r\n ')
        if is_public_routable_ipv4 "$cached_pub"; then
            ext_ip="$cached_pub"
        fi
    fi
    [ -z "$ext_ip" ] && ext_ip=$(detect_external_endpoint)
    wan_ip6=$(detect_wan_ipv6 2>/dev/null || true)
    if [ -z "$wan_ip" ]; then
        posture="unknown"
    else
        case "$wan_ip" in
            10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*)
                posture="double_nat"
                ;;
            100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
                posture="cgnat"
                ;;
            *)
                posture="public"
                ;;
        esac
    fi
    echo "${posture}|${wan_ip:-N/A}|${ext_ip:-0.0.0.0}|${wan_ip6:-}"
}

# Apply Remote Management Guard firewall fallback port redirect & optional UPnP mapping
apply_remote_guard_rules() {
    load_config
    local rg_en fb_port s_port rg_upnp ovpn_en ovpn_udp_p ovpn_tcp_p
    rg_en=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
    fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
    [ -z "$fb_port" ] && fb_port=443
    s_port=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
    [ -z "$s_port" ] && s_port=51821
    rg_upnp=$(get_config_value "REMOTE_GUARD_UPNP" "1")
    ovpn_en=$(get_config_value "SERVER_OVPN_ENABLED" "0")
    ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
    ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
    [ -z "$ovpn_tcp_p" ] && ovpn_tcp_p=443

    uci -q delete firewall.wgopilot_rg_redir
    if [ "$rg_en" = "1" ] && { is_server_active || is_ovpn_server_active; }; then
        if is_server_active && [ "$fb_port" -gt 0 ] && [ "$fb_port" -le 65535 ] && [ "$fb_port" != "$s_port" ]; then
            local wan_z=$(detect_wan_firewall_zone 2>/dev/null)
            uci set firewall.wgopilot_rg_redir="redirect"
            uci set firewall.wgopilot_rg_redir.name="Allow-WGOPilot-Fallback-UDP"
            uci set firewall.wgopilot_rg_redir.src="${wan_z:-wan}"
            uci set firewall.wgopilot_rg_redir.proto="udp"
            uci set firewall.wgopilot_rg_redir.src_dport="$fb_port"
            uci set firewall.wgopilot_rg_redir.dest_port="$s_port"
            uci set firewall.wgopilot_rg_redir.target="DNAT"
            uci set firewall.wgopilot_rg_redir.enabled="1"
        fi
        commit_firewall 2>/dev/null

        if [ "$rg_upnp" = "1" ]; then
            local nat_info posture wan_ip
            nat_info=$(detect_wan_nat_posture)
            posture=$(echo "$nat_info" | cut -d'|' -f1)
            wan_ip=$(echo "$nat_info" | cut -d'|' -f2)
            if [ "$posture" = "double_nat" ] && [ -n "$wan_ip" ] && [ "$wan_ip" != "N/A" ]; then
                if command -v upnpc >/dev/null 2>&1; then
                    if is_server_active; then
                        upnpc -a "$wan_ip" "$s_port" "$s_port" UDP 3600 >/dev/null 2>&1
                        [ "$fb_port" -gt 0 ] && [ "$fb_port" != "$s_port" ] && upnpc -a "$wan_ip" "$fb_port" "$fb_port" UDP 3600 >/dev/null 2>&1
                    fi
                    if [ "$ovpn_en" = "1" ] || is_ovpn_server_active; then
                        upnpc -a "$wan_ip" "$ovpn_udp_p" "$ovpn_udp_p" UDP 3600 >/dev/null 2>&1
                        upnpc -a "$wan_ip" "$ovpn_tcp_p" "$ovpn_tcp_p" TCP 3600 >/dev/null 2>&1
                    fi
                elif command -v natpmpc >/dev/null 2>&1; then
                    if is_server_active; then
                        natpmpc -a "$s_port" "$s_port" udp 3600 >/dev/null 2>&1
                        [ "$fb_port" -gt 0 ] && [ "$fb_port" != "$s_port" ] && natpmpc -a "$fb_port" "$fb_port" udp 3600 >/dev/null 2>&1
                    fi
                    if [ "$ovpn_en" = "1" ] || is_ovpn_server_active; then
                        natpmpc -a "$ovpn_udp_p" "$ovpn_udp_p" udp 3600 >/dev/null 2>&1
                        natpmpc -a "$ovpn_tcp_p" "$ovpn_tcp_p" tcp 3600 >/dev/null 2>&1
                    fi
                fi
                date +%s > /tmp/wgopilot_rg_upnp.ts 2>/dev/null
            fi
        fi
    else
        commit_firewall 2>/dev/null
    fi
}

# 5-Minute Remote Management Guard Watchdog (called by autopilot.sh when REMOTE_GUARD_ENABLED=1)
check_remote_guard_watchdog() {
    load_config
    [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" != "1" ] && return 0

    local state_file="/tmp/wgopilot_remote_guard.state"
    local srv_en ovpn_en s_port fb_port mesh_mode
    srv_en=$(get_config_value "SERVER_ENABLED" "0")
    ovpn_en=$(get_config_value "SERVER_OVPN_ENABLED" "0")
    s_port=$(get_config_value "SERVER_PORT" "51821")
    fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443")
    mesh_mode=$(get_config_value "REMOTE_GUARD_MESH_MODE" "auto")

    # 1. Auto-heal Inbound WireGuard Server & OpenVPN Server & Firewall rules if enabled
    if [ "$srv_en" = "1" ]; then
        local heal_cnt_file="/tmp/wgopilot_srv_heal.count"
        local heal_cnt=0
        [ -f "$heal_cnt_file" ] && heal_cnt=$(cat "$heal_cnt_file" 2>/dev/null | tr -dc '0-9')
        heal_cnt=${heal_cnt:-0}

        local needs_heal=0
        if is_server_active; then
            [ "$heal_cnt" -gt 0 ] && echo "0" > "$heal_cnt_file" 2>/dev/null
            if ! uci -q show firewall 2>/dev/null | grep -q "Allow-WireGuard-Server"; then
                needs_heal=1
            fi
        else
            needs_heal=1
        fi
        if [ "$needs_heal" -eq 1 ]; then
            if [ "$heal_cnt" -ge 3 ]; then
                type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "warn" "REMOTE_GUARD_HEAL_CIRCUIT_BREAKER" "Skipping wgserver auto-heal: 3 consecutive start failures reached. Manual reset required."
                if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                    sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "Inbound Server (wgserver)" "Skipping wgserver auto-heal: 3 consecutive start failures reached. Manual reset required." >/dev/null 2>&1
                fi
            else
                WGOPILOT_SILENT_NOTIFY=1 start_server >/dev/null 2>&1
                apply_remote_guard_rules >/dev/null 2>&1
                if is_server_active; then
                    echo "0" > "$heal_cnt_file" 2>/dev/null
                    type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "warn" "REMOTE_GUARD_HEAL" "Auto-healed Inbound Server (WireGuard® / wgserver) on port ${s_port}"
                    if [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                        sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "Inbound Server (wgserver)" "Auto-healed wgserver and restored firewall rules on UDP ${s_port} (Fallback UDP ${fb_port})." >/dev/null 2>&1
                    fi
                else
                    heal_cnt=$((heal_cnt + 1))
                    echo "$heal_cnt" > "$heal_cnt_file" 2>/dev/null
                    type syslog_wgopilot >/dev/null 2>&1 && syslog_wgopilot "err" "REMOTE_GUARD_HEAL_FAILED" "Inbound Server (wgserver) auto-heal failed (consecutive failures: ${heal_cnt}/3)"
                    if [ "$heal_cnt" -ge 3 ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
                        sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "Inbound Server (wgserver)" "Inbound Server (wgserver) auto-heal failed 3/3 times (circuit breaker tripped)." >/dev/null 2>&1
                    fi
                fi
            fi
        fi
    fi

    if [ "$ovpn_en" = "1" ] && ! is_ovpn_server_active; then
        WGOPILOT_SILENT_NOTIFY=1 start_ovpn_server >/dev/null 2>&1
        apply_remote_guard_rules >/dev/null 2>&1
        if is_ovpn_server_active && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
            sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "OpenVPN Travel Server" "Inbound OpenVPN Travel Server auto-healed by Remote Guard" >/dev/null 2>&1
        fi
    fi

    # Renew UPnP / NAT-PMP leases every 30 minutes (1800s) before 3600s lease expiry
    if [ "$(get_config_value "REMOTE_GUARD_UPNP" "1")" = "1" ]; then
        local _now_rg=$(date +%s 2>/dev/null || echo 0)
        local _last_upnp=0
        [ -f /tmp/wgopilot_rg_upnp.ts ] && read -r _last_upnp < /tmp/wgopilot_rg_upnp.ts 2>/dev/null
        _last_upnp=$(printf '%s' "$_last_upnp" | tr -dc '0-9'); _last_upnp=${_last_upnp:-0}
        if [ $((_now_rg - _last_upnp)) -ge 1800 ]; then
            apply_remote_guard_rules >/dev/null 2>&1
        fi
    fi

    # 2. Check WAN IP & NAT posture changes (stored in volatile RAM /tmp to prevent flash wear)
    local nat_info posture wan_ip ext_ip wan_ip6 prev_posture="" prev_ext="" prev_ip6=""
    nat_info=$(detect_wan_nat_posture)
    posture=$(echo "$nat_info" | cut -d'|' -f1)
    wan_ip=$(echo "$nat_info" | cut -d'|' -f2)
    ext_ip=$(echo "$nat_info" | cut -d'|' -f3)
    wan_ip6=$(echo "$nat_info" | cut -d'|' -f4)

    if [ -f "$state_file" ]; then
        prev_posture=$(sed -n '1p' "$state_file" 2>/dev/null)
        prev_ext=$(sed -n '2p' "$state_file" 2>/dev/null)
        prev_ip6=$(sed -n '3p' "$state_file" 2>/dev/null)
    fi

    # Guard against transient probe timeouts in Double-NAT / CGNAT: never overwrite a known public prev_ext with a private/CGNAT local interface IP!
    if is_public_routable_ipv4 "$prev_ext" && ! is_public_routable_ipv4 "$ext_ip"; then
        ext_ip="$prev_ext"
    fi

    if [ "$posture" != "$prev_posture" ] || [ "$ext_ip" != "$prev_ext" ] || [ "$wan_ip6" != "$prev_ip6" ]; then
        printf "%s\n%s\n%s\n" "$posture" "$ext_ip" "$wan_ip6" > "$state_file"
        chmod 600 "$state_file" 2>/dev/null
    fi

    # Only fire WAN IP change sync & push notification when both prev_ext and ext_ip are valid public IPv4s (never when recovering from a local RFC1918 interface IP like 192.168.1.100!)
    local ipv4_changed=0 ipv6_changed=0
    if [ -n "$prev_ext" ] && [ "$ext_ip" != "$prev_ext" ] && is_public_routable_ipv4 "$ext_ip" && is_public_routable_ipv4 "$prev_ext"; then
        ipv4_changed=1
    fi
    if [ -n "$prev_ip6" ] && [ -n "$wan_ip6" ] && [ "$wan_ip6" != "$prev_ip6" ]; then
        ipv6_changed=1
    fi

    if [ "$ipv4_changed" -eq 1 ] || [ "$ipv6_changed" -eq 1 ]; then
        sync_server_client_confs >/dev/null 2>&1
        local ddns_note=""
        if [ "$(get_config_value "DDNS_ENABLED" "0")" = "1" ]; then
            if [ -x "${HELPERS_DIR}/settings_api.sh" ]; then
                local ddns_out=$("${HELPERS_DIR}/settings_api.sh" --update-ddns 2>/dev/null)
                if echo "$ddns_out" | grep -q '"status":"ok"'; then
                    ddns_note=" (DDNS hostname updated successfully)"
                else
                    ddns_note=" (DDNS update pending/failed)"
                fi
            fi
        fi
        if [ "$ipv4_changed" -eq 1 ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
            sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "WAN Endpoint (${ext_ip}:${s_port})" "Router external WAN IP changed from ${prev_ext} to ${ext_ip} (UDP ${s_port}). Inbound client profiles updated${ddns_note}." >/dev/null 2>&1
        elif [ "$ipv6_changed" -eq 1 ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
            sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "WAN IPv6 Endpoint ([${wan_ip6}]:${s_port})" "Router external WAN IPv6 changed from ${prev_ip6} to ${wan_ip6} (UDP ${s_port}). Inbound client profiles updated${ddns_note}." >/dev/null 2>&1
        fi
    fi

    # 3. If CGNAT or Double-NAT or server down, activate mesh backup if configured
    if [ "$posture" = "cgnat" ] || [ "$posture" = "double_nat" ]; then
        if [ "$mesh_mode" = "auto" ] || [ "$mesh_mode" = "tailscale" ]; then
            if command -v tailscale >/dev/null 2>&1 && ! pidof tailscaled >/dev/null 2>&1; then
                /etc/init.d/tailscale start >/dev/null 2>&1
            fi
        fi
        if [ "$mesh_mode" = "auto" ] || [ "$mesh_mode" = "zerotier" ]; then
            if command -v zerotier-cli >/dev/null 2>&1 && ! pidof zerotier-one >/dev/null 2>&1; then
                /etc/init.d/zerotier start >/dev/null 2>&1
            fi
        fi
        if [ -n "$prev_posture" ] && [ "$posture" != "$prev_posture" ] && [ -f "${HELPERS_DIR}/notification_manager.sh" ]; then
            sh "${HELPERS_DIR}/notification_manager.sh" --dispatch "REMOTE_GUARD" "WAN Posture (${posture})" "WAN posture changed to ${posture} (WAN IP ${wan_ip}). Mesh backup/UPnP protection active." >/dev/null 2>&1
        fi
    fi
    return 0
}

# Install / Start / Stop Tailscale or ZeroTier mesh backup daemon
manage_mesh_package() {
    local pkg="$1"
    local action="$2"
    pkg=$(echo "$pkg" | tr 'A-Z' 'a-z' | tr -dc 'a-z')
    action=$(echo "$action" | tr 'A-Z' 'a-z' | tr -dc 'a-z')

    if [ "$pkg" != "tailscale" ] && [ "$pkg" != "zerotier" ]; then
        echo '{"status":"error","message":"Unsupported mesh package. Choose tailscale or zerotier."}'
        return 1
    fi

    local init_s="/etc/init.d/${pkg}"
    case "$action" in
        install)
            local free_mb
            free_mb=$(get_free_flash_mb)
            if [ "${free_mb:-0}" -lt 4 ]; then
                printf '{"status":"error","message":"Insufficient flash storage (%s MB free; minimum 4 MB required to safely install %s)."}\n' "$free_mb" "$pkg"
                return 1
            fi
            pkg_update
            if pkg_install "$pkg"; then
                [ -x "$init_s" ] && "$init_s" enable >/dev/null 2>&1 && "$init_s" start >/dev/null 2>&1
                printf '{"status":"ok","message":"%s installed and started! Authenticate via CLI (%s) to link your mesh network."}\n' \
                    "$pkg" "$([ "$pkg" = "tailscale" ] && echo "tailscale up" || echo "zerotier-cli join <NetworkID>")"
                return 0
            else
                printf '{"status":"error","message":"Package install (%s) failed. Check router internet connectivity or apk/opkg feeds."}\n' "$pkg"
                return 1
            fi
            ;;
        start)
            if [ -x "$init_s" ]; then
                "$init_s" enable >/dev/null 2>&1
                "$init_s" start >/dev/null 2>&1
                printf '{"status":"ok","message":"%s service started."}\n' "$pkg"
                return 0
            fi
            printf '{"status":"error","message":"%s is not installed on this router."}\n' "$pkg"
            return 1
            ;;
        stop)
            if [ -x "$init_s" ]; then
                "$init_s" stop >/dev/null 2>&1
                printf '{"status":"ok","message":"%s service stopped."}\n' "$pkg"
                return 0
            fi
            printf '{"status":"error","message":"%s is not installed on this router."}\n' "$pkg"
            return 1
            ;;
        remove)
            [ -x "$init_s" ] && "$init_s" stop >/dev/null 2>&1
            [ -x "$init_s" ] && "$init_s" disable >/dev/null 2>&1
            pkg_remove "$pkg" >/dev/null 2>&1 || true
            printf '{"status":"ok","installed":false,"message":"%s package removed and router flash space reclaimed."}\n' "$pkg"
            return 0
            ;;
        *)
            echo '{"status":"error","message":"Unsupported mesh action."}'
            return 1
            ;;
    esac
}

# 4-Door Inbound Travel Self-Test (--test-doors-json)
test_inbound_doors_json() {
    load_config
    local srv_port=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
    [ -z "$srv_port" ] && srv_port=51821
    local rg_en=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
    local rg_fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
    [ -z "$rg_fb_port" ] && rg_fb_port=443
    local ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
    [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
    local ovpn_tcp_ext=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
    [ -z "$ovpn_tcp_ext" ] && ovpn_tcp_ext=443
    local ovpn_tcp_int="11940"

    local s_ep=$(detect_external_endpoint)
    local nat_info=$(detect_wan_nat_posture)
    local wan_posture wan_ip ext_ip
    IFS='|' read -r wan_posture wan_ip ext_ip _ <<EOF
$nat_info
EOF
    local wan_is_nat="false"
    case "$wan_ip" in
        10.*|192.168.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
            wan_is_nat="true"
            ;;
    esac
    [ "$wan_posture" = "double_nat" ] || [ "$wan_posture" = "cgnat" ] && wan_is_nat="true"
    local uci_fw=$(uci -q show firewall 2>/dev/null)
    local nft_rs=""
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        nft_rs=$(nft list table inet fw4 2>/dev/null)
    fi
    local ip_rules=$(ip rule show 2>/dev/null)
    local sock_list=""
    if command -v netstat >/dev/null 2>&1; then
        sock_list=$(netstat -tuln 2>/dev/null)
    fi
    if [ -z "$sock_list" ] && command -v ss >/dev/null 2>&1; then
        sock_list=$(ss -tuln 2>/dev/null)
    fi

    local doors_ready=0

    # Door 1 (wg_primary): WireGuard® Primary UDP :${srv_port:-51821}
    local d1_act="false" d1_fw="false" d1_rt="false" d1_det=""
    local d1_sock=0 d1_peers=0 d1_rx=0
    if is_server_active; then
        d1_act="true"
        local _wgd
        _wgd=$(wg show wgserver dump 2>/dev/null)
        if [ -n "$_wgd" ]; then
            d1_peers=$(echo "$_wgd" | awk 'NR>1 && $5 > 0 {c++} END {print c+0}')
            d1_rx=$(echo "$_wgd" | awk 'NR>1 {s+=$6} END {printf "%.0f\n", s+0}')
        fi
    fi
    if [ -n "$sock_list" ]; then
        echo "$sock_list" | grep -qE "udp.*:${srv_port}([[:space:]]|\$)" && d1_sock=1
    elif [ "$d1_act" = "true" ] && ip link show wgserver >/dev/null 2>&1; then
        d1_sock=1
    fi
    if echo "$uci_fw" | grep -qE "Allow-WireGuard-(Server|Inbound)|dest_port='${srv_port}'" || echo "$nft_rs" | grep -qE "udp dport ${srv_port}"; then
        d1_fw="true"
    fi
    if echo "$ip_rules" | grep -qE "991:.*sport ${srv_port} lookup 100"; then
        d1_rt="true"
    fi
    if [ "$d1_act" = "true" ] && [ "$d1_sock" -eq 1 ] && [ "$d1_fw" = "true" ] && [ "$d1_rt" = "true" ]; then
        doors_ready=$((doors_ready + 1))
        d1_det="wgserver active on UDP :${srv_port}, WAN firewall ACCEPT & Table 100 priority 991 verified (${d1_peers} peer(s) with handshake, ${d1_rx} B rx)"
    else
        d1_det="wgserver=$([ "$d1_act" = "true" ] && echo "up" || echo "down"), sock=$([ "$d1_sock" -eq 1 ] && echo "ok" || echo "closed"), fw=$([ "$d1_fw" = "true" ] && echo "ok" || echo "missing"), pbr991=$([ "$d1_rt" = "true" ] && echo "ok" || echo "missing")"
    fi

    # Door 2 (wg_stealth_443): WireGuard® Stealth Fallback UDP :${rg_fb_port:-443} -> :${srv_port:-51821}
    local d2_act="false" d2_fw="false" d2_rt="false" d2_det=""
    if [ "$rg_en" = "1" ] && is_server_active && [ "$rg_fb_port" -gt 0 ] 2>/dev/null; then
        d2_act="true"
    fi
    if echo "$uci_fw" | grep -qE "Allow-WGOPilot-(Fallback-UDP|RG-UDP443)|wgopilot_rg_redir" || echo "$nft_rs" | grep -qE "udp dport ${rg_fb_port}.*redirect to :${srv_port}"; then
        d2_fw="true"
    fi
    if [ "$rg_en" = "1" ] && [ "$rg_fb_port" -gt 0 ] 2>/dev/null && echo "$ip_rules" | grep -qE "992:.*sport ${rg_fb_port} lookup 100"; then
        d2_rt="true"
    fi
    if [ "$d2_act" = "true" ] && [ "$d2_fw" = "true" ] && [ "$d2_rt" = "true" ]; then
        doors_ready=$((doors_ready + 1))
        d2_det="Remote Guard DNAT UDP :${rg_fb_port} -> :${srv_port} active & Table 100 return rule verified"
    else
        d2_det="Remote Guard=$([ "$rg_en" = "1" ] && echo "ON" || echo "OFF"), dnat=$([ "$d2_fw" = "true" ] && echo "ok" || echo "inactive"), pbr992=$([ "$d2_rt" = "true" ] && echo "ok" || echo "inactive")"
    fi

    # Door 3 (ovpn_stealth_tcp443): OpenVPN® Stealth TCP :${ovpn_tcp_ext:-443} -> :11940 (tun_ovpnsrv_tcp)
    local d3_act="false" d3_fw="false" d3_rt="false" d3_det="" d3_pid_ok=0
    [ -s "$OVPN_SRV_TCP_PID" ] && kill -0 "$(cat "$OVPN_SRV_TCP_PID" 2>/dev/null)" 2>/dev/null && d3_pid_ok=1
    if [ -d "/sys/class/net/${OVPN_SRV_TCP_IFACE}" ] && [ "$d3_pid_ok" -eq 1 ] && { [ -z "$sock_list" ] || echo "$sock_list" | grep -qE "tcp.*:${ovpn_tcp_int}([[:space:]]|\$)"; }; then
        d3_act="true"
    fi
    if echo "$uci_fw" | grep -q "Allow-WGOPilot-OVPN-Stealth-TCP443" || echo "$nft_rs" | grep -qE "tcp dport ${ovpn_tcp_ext}.*redirect to :${ovpn_tcp_int}"; then
        d3_fw="true"
    fi
    if echo "$ip_rules" | grep -qE "99[12]:.*sport ${ovpn_tcp_int} lookup 100"; then
        d3_rt="true"
    fi
    if [ "$d3_act" = "true" ] && [ "$d3_fw" = "true" ] && [ "$d3_rt" = "true" ]; then
        doors_ready=$((doors_ready + 1))
        d3_det="${OVPN_SRV_TCP_IFACE} active (WAN TCP :${ovpn_tcp_ext} -> :${ovpn_tcp_int}), DNAT + ACCEPT & Table 100 priority 991 verified"
    else
        d3_det="tun_ovpnsrv_tcp=$([ "$d3_act" = "true" ] && echo "up" || echo "down"), fw=$([ "$d3_fw" = "true" ] && echo "ok" || echo "inactive"), pbr991=$([ "$d3_rt" = "true" ] && echo "ok" || echo "inactive")"
    fi

    # Door 4 (ovpn_fast_udp1194): OpenVPN® Fast UDP :${ovpn_udp_p:-1194} (tun_ovpnsrv)
    local d4_act="false" d4_fw="false" d4_rt="false" d4_det="" d4_pid_ok=0
    [ -s "$OVPN_SRV_UDP_PID" ] && kill -0 "$(cat "$OVPN_SRV_UDP_PID" 2>/dev/null)" 2>/dev/null && d4_pid_ok=1
    if [ -d "/sys/class/net/${OVPN_SRV_UDP_IFACE}" ] && [ "$d4_pid_ok" -eq 1 ] && { [ -z "$sock_list" ] || echo "$sock_list" | grep -qE "udp.*:${ovpn_udp_p}([[:space:]]|\$)"; }; then
        d4_act="true"
    fi
    if echo "$uci_fw" | grep -q "Allow-WGOPilot-OVPN-Server-UDP" || echo "$nft_rs" | grep -qE "udp dport ${ovpn_udp_p}"; then
        d4_fw="true"
    fi
    if echo "$ip_rules" | grep -qE "99[12]:.*sport ${ovpn_udp_p} lookup 100"; then
        d4_rt="true"
    fi
    if [ "$d4_act" = "true" ] && [ "$d4_fw" = "true" ] && [ "$d4_rt" = "true" ]; then
        doors_ready=$((doors_ready + 1))
        d4_det="${OVPN_SRV_UDP_IFACE} active on UDP :${ovpn_udp_p}, WAN ACCEPT & Table 100 priority 991 verified"
    else
        d4_det="tun_ovpnsrv=$([ "$d4_act" = "true" ] && echo "up" || echo "down"), fw=$([ "$d4_fw" = "true" ] && echo "ok" || echo "inactive"), pbr991=$([ "$d4_rt" = "true" ] && echo "ok" || echo "inactive")"
    fi

    printf '{"status":"ok","endpoint":"%s","wan_posture":"%s","wan_ip":"%s","ext_ip":"%s","wan_is_nat":%s,"doors_ready":%d,"doors_total":4,"doors":[{"id":"wg_primary","label":"Door 1: WG Primary (UDP :%d)","port":%d,"proto":"udp","active":%s,"fw_ok":%s,"route_ok":%s,"detail":"%s"},{"id":"wg_stealth_443","label":"Door 2: WG Fallback (UDP :%d)","port":%d,"proto":"udp","active":%s,"fw_ok":%s,"route_ok":%s,"detail":"%s"},{"id":"ovpn_stealth_tcp443","label":"Door 3: OVPN Stealth (TCP :%d)","port":%d,"proto":"tcp","active":%s,"fw_ok":%s,"route_ok":%s,"detail":"%s"},{"id":"ovpn_fast_udp1194","label":"Door 4: OVPN Fast (UDP :%d)","port":%d,"proto":"udp","active":%s,"fw_ok":%s,"route_ok":%s,"detail":"%s"}]}\n' \
        "$(jesc "$s_ep")" "$(jesc "$wan_posture")" "$(jesc "$wan_ip")" "$(jesc "${ext_ip:-0.0.0.0}")" "$wan_is_nat" "$doors_ready" \
        "$srv_port" "$srv_port" "$d1_act" "$d1_fw" "$d1_rt" "$(jesc "$d1_det")" \
        "$rg_fb_port" "$rg_fb_port" "$d2_act" "$d2_fw" "$d2_rt" "$(jesc "$d2_det")" \
        "$ovpn_tcp_ext" "$ovpn_tcp_ext" "$d3_act" "$d3_fw" "$d3_rt" "$(jesc "$d3_det")" \
        "$ovpn_udp_p" "$ovpn_udp_p" "$d4_act" "$d4_fw" "$d4_rt" "$(jesc "$d4_det")"
    return 0
}

show_inbound_doors_cli() {
    local d_json
    d_json=$(test_inbound_doors_json)
    clear_screen
    hr
    echo "     🚪  4-DOOR TRAVEL SELF-TEST 🚪       "
    hr
    printf '%s\n' "$d_json" | awk '
        function jv(str, k,   r, s) {
            r = "\"" k "\":\"?([^\",}]*)"
            if (match(str, r)) {
                s = substr(str, RSTART, RLENGTH)
                sub("^[^:]*:\"?","",s); sub("\"$","",s)
                return s
            }
            return ""
        }
        {
            n = split($0, parts, "\\{\"id\":")
            ep = jv(parts[1], "endpoint")
            wp = jv(parts[1], "wan_posture")
            wip = jv(parts[1], "wan_ip")
            eip = jv(parts[1], "ext_ip")
            dr = jv(parts[1], "doors_ready")
            dt = jv(parts[1], "doors_total")
            print " Endpoint : " substr(ep, 1, 29)
            print " WAN NAT  : " substr(wp " (" wip ")", 1, 30)
            if (eip != "" && eip != "0.0.0.0") {
                print " Home WAN Public IP: " substr(eip, 1, 21)
            }
            print " Ready    : " dr " / " (dt != "" ? dt : "4") " doors ready"
            print "------------------------------------------"
            for (i = 2; i <= n; i++) {
                lbl = jv(parts[i], "label")
                act = jv(parts[i], "active")
                fw  = jv(parts[i], "fw_ok")
                rt  = jv(parts[i], "route_ok")
                ok = (act == "true" && fw == "true" && rt == "true")
                icon = ok ? "[OK] 🟢" : "[--] ⚪"
                print " " icon " " substr(lbl, 1, 33)
                print "    up:" (act == "true" ? "ok" : "no") " fw:" (fw == "true" ? "ok" : "no") " rt:" (rt == "true" ? "ok" : "no")
            }
        }'
    hr
}

# Save Remote Management Guard settings (Guided & Technical)
save_remote_guard_settings() {
    SAVE_REMOTE_GUARD_ERR=""
    load_config
    local en="$1"
    local fb_port="$2"
    local upnp="$3"
    local mesh_mode="$4"
    local pri_port="$5"

    pri_port=$(echo "$pri_port" | tr -dc '0-9')
    local _pri_port_changed=0
    if [ -n "$pri_port" ] && { [ "$pri_port" -eq 443 ] || { [ "$pri_port" -ge 1024 ] && [ "$pri_port" -le 65535 ]; }; }; then
        local old_p=$(get_config_value "SERVER_PORT" "51821")
        if [ "$pri_port" != "$old_p" ]; then
            local _rg_adm=""
            if _rg_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
                local _rg_ip="${_rg_adm%%|*}"
                local _rg_nm="${_rg_adm#*|}"
                SAVE_REMOTE_GUARD_ERR="Travel Self-Lockout Guard: Active admin session via peer '${_rg_nm}' (${_rg_ip}) on UDP port ${old_p}. Changing Server Listen Port remotely is blocked."
                echo "❌ ${SAVE_REMOTE_GUARD_ERR}" >&2
                return 1
            fi
            _pri_port_changed=1
        fi
    fi

    case "$en" in
        1|true|on|ON) set_config_value "REMOTE_GUARD_ENABLED" "1" ;;
        0|false|off|OFF) set_config_value "REMOTE_GUARD_ENABLED" "0" ;;
    esac

    fb_port=$(echo "$fb_port" | tr -dc '0-9')
    if [ -n "$fb_port" ] && [ "$fb_port" -ge 0 ] && [ "$fb_port" -le 65535 ]; then
        set_config_value "REMOTE_GUARD_FALLBACK_PORT" "$fb_port"
    fi

    case "$upnp" in
        1|true|on|ON) set_config_value "REMOTE_GUARD_UPNP" "1" ;;
        0|false|off|OFF) set_config_value "REMOTE_GUARD_UPNP" "0" ;;
    esac

    mesh_mode=$(echo "$mesh_mode" | tr 'A-Z' 'a-z' | tr -dc 'a-z')
    case "$mesh_mode" in
        auto|tailscale|zerotier|off) set_config_value "REMOTE_GUARD_MESH_MODE" "$mesh_mode" ;;
    esac

    if [ "$_pri_port_changed" -eq 1 ]; then
        set_config_value "SERVER_PORT" "$pri_port"
        sync_server_client_confs >/dev/null 2>&1
        is_server_active && start_server >/dev/null 2>&1
    fi

    apply_remote_guard_rules >/dev/null 2>&1
    if is_server_active || is_ovpn_server_active; then
        ensure_wgserver_routing_rules >/dev/null 2>&1
    fi
    [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ] && check_remote_guard_watchdog >/dev/null 2>&1
    return 0
}

remote_guard_menu() {
    while true; do
        load_config
        clear_screen
        local rg_en=$(get_config_value "REMOTE_GUARD_ENABLED" "0")
        local fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443")
        local rg_upnp=$(get_config_value "REMOTE_GUARD_UPNP" "1")
        local mesh_m=$(get_config_value "REMOTE_GUARD_MESH_MODE" "auto")
        local s_port=$(get_config_value "SERVER_PORT" "51821")
        local nat_info=$(detect_wan_nat_posture)
        local posture wan_ip ext_ip
        IFS='|' read -r posture wan_ip ext_ip _ <<EOF
$nat_info
EOF
        local free_mb=$(get_free_flash_mb)

        local ts_stat="Not Installed"
        if command -v tailscale >/dev/null 2>&1; then
            ts_stat="Stopped"
            pidof tailscaled >/dev/null 2>&1 && ts_stat="🟢 Running"
        fi
        local zt_stat="Not Installed"
        if command -v zerotier-cli >/dev/null 2>&1; then
            zt_stat="Stopped"
            pidof zerotier-one >/dev/null 2>&1 && zt_stat="🟢 Running"
        fi

        hr
        echo "  🛫  REMOTE MANAGEMENT GUARD & MESH  🛫  "
        hr
        echo " Guard Mode : $([ "$rg_en" = "1" ] && echo "🟢 ON (Away Mode)" || echo "⚪ OFF (Default)")"
        echo " WAN Posture: ${posture} (${wan_ip})"
        if [ -n "$ext_ip" ] && [ "$ext_ip" != "0.0.0.0" ]; then
            echo " Home WAN IP: ${ext_ip} (Public)"
        fi
        echo " Server Port: UDP ${s_port} (Fallback: ${fb_port})"
        echo " UPnP Assist: $([ "$rg_upnp" = "1" ] && echo "🟢 Enabled" || echo "⚪ Disabled")"
        echo " Mesh Mode  : ${mesh_m} (Free: ${free_mb}MB)"
        echo " Tailscale® : ${ts_stat}"
        echo " ZeroTier®  : ${zt_stat}"
        hd
        echo "  1) 🛫 Toggle Remote Management Guard"
        echo "  2) 🔌 Set Fallback UDP Port (${fb_port})"
        echo "  3) 🌐 Toggle UPnP/NAT-PMP Assist"
        echo "  4) 🕸️  Cycle Mesh Failover (${mesh_m})"
        if command -v tailscale >/dev/null 2>&1; then
            echo "  5) 📦 Manage Tailscale® (Start/Remove)"
        else
            echo "  5) 📦 Install Tailscale® (${free_mb}MB free)"
        fi
        if command -v zerotier-cli >/dev/null 2>&1; then
            echo "  6) 📦 Manage ZeroTier® (Start/Remove)"
        else
            echo "  6) 📦 Install ZeroTier® (${free_mb}MB free)"
        fi
        echo "  N) 🔔 Notifications"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-6, N, J, 00, ?]: "
        local ch
        if ! read_choice ch; then return 0; fi
        case "$ch" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "remote_guard"
                ;;
            [nN])
                launch_tool notif-engine
                [ $? -eq 99 ] && return 99
                ;;
            [jJ])
                related_tools_menu remote-guard "Remote Guard"
                [ $? -eq 99 ] && return 99
                ;;
            1)
                if [ "$rg_en" = "1" ]; then
                    if confirm_prompt "Disarm Remote Management Guard (Away Mode)?" "n" "remote_guard"; then
                        if save_remote_guard_settings "0" "$fb_port" "$rg_upnp" "$mesh_m"; then
                            echo "✓ Remote Management Guard turned OFF."
                        else
                            printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save setting.}" | fold -s -w 42
                        fi
                    else
                        echo "⏩ Disarm cancelled."
                    fi
                else
                    if save_remote_guard_settings "1" "$fb_port" "$rg_upnp" "$mesh_m"; then
                        echo "✓ Remote Management Guard turned ON."
                    else
                        printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save setting.}" | fold -s -w 42
                    fi
                fi
                pause
                ;;
            2)
                printf "Fallback UDP Port [def 443, 0=off]: "
                local np
                if ! read_choice np; then return 0; fi
                np=$(echo "$np" | tr -d '\r ')
                if [ -n "$np" ]; then
                    if echo "$np" | grep -qE '^[0-9]+$' && [ "$np" -ge 0 ] && [ "$np" -le 65535 ]; then
                        if [ "$np" -gt 0 ] && [ "$np" = "$s_port" ]; then
                            echo "❌ Cannot match Primary Port (${s_port})."
                        else
                            if save_remote_guard_settings "$rg_en" "$np" "$rg_upnp" "$mesh_m"; then
                                echo "✓ Fallback UDP Port updated to ${np}."
                            else
                                printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save port.}" | fold -s -w 42
                            fi
                        fi
                    else
                        echo "❌ Invalid port (0=off, or 1-65535)."
                    fi
                fi
                pause
                ;;
            3)
                if [ "$rg_upnp" = "1" ]; then
                    if save_remote_guard_settings "$rg_en" "$fb_port" "0" "$mesh_m"; then
                        echo "✓ UPnP/NAT-PMP Assist disabled."
                    else
                        printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save setting.}" | fold -s -w 42
                    fi
                else
                    if save_remote_guard_settings "$rg_en" "$fb_port" "1" "$mesh_m"; then
                        echo "✓ UPnP/NAT-PMP Assist enabled."
                    else
                        printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save setting.}" | fold -s -w 42
                    fi
                fi
                pause
                ;;
            4)
                local next_m="tailscale"
                [ "$mesh_m" = "tailscale" ] && next_m="zerotier"
                [ "$mesh_m" = "zerotier" ] && next_m="off"
                [ "$mesh_m" = "off" ] && next_m="auto"
                if save_remote_guard_settings "$rg_en" "$fb_port" "$rg_upnp" "$next_m"; then
                    echo "✓ Mesh Failover Mode set to: ${next_m}"
                else
                    printf '%s\n' "❌ ${SAVE_REMOTE_GUARD_ERR:-Failed to save setting.}" | fold -s -w 42
                fi
                pause
                ;;
            5)
                local _ts_out=""
                if ! command -v tailscale >/dev/null 2>&1; then
                    if is_interactive_tty && ! confirm_prompt "Install Tailscale®? (${free_mb}MB free)" "n"; then
                        echo "⏩ Install cancelled."
                    else
                        echo "⏳ Installing & starting Tailscale®..."
                        _ts_out=$(manage_mesh_package "tailscale" "install")
                        cli_print_json_result "$_ts_out" "Tailscale® installed." "Tailscale® install failed."
                    fi
                else
                    echo "Tailscale®: 1=Start 2=Stop 3=Uninstall"
                    printf "Action [1-3, 0=Cancel]: "
                    local ts_act
                    read_choice ts_act || true
                    case "$ts_act" in
                        1)
                            _ts_out=$(manage_mesh_package "tailscale" "start")
                            cli_print_json_result "$_ts_out" "Tailscale® started." "Tailscale® start failed."
                            ;;
                        2)
                            _ts_out=$(manage_mesh_package "tailscale" "stop")
                            cli_print_json_result "$_ts_out" "Tailscale® stopped." "Tailscale® stop failed."
                            ;;
                        3)
                            if is_interactive_tty; then
                                echo "Note: tailscale_auth_key is preserved"
                                echo "      unless cleared manually."
                            fi
                            if is_interactive_tty && ! confirm_prompt "Uninstall Tailscale® from router?" "n"; then
                                echo "⏩ Cancelled."
                            else
                                _ts_out=$(manage_mesh_package "tailscale" "remove")
                                cli_print_json_result "$_ts_out" "Tailscale® removed." "Tailscale® remove failed."
                            fi
                            ;;
                    esac
                fi
                pause
                ;;
            6)
                local _zt_out=""
                if ! command -v zerotier-cli >/dev/null 2>&1; then
                    if is_interactive_tty && ! confirm_prompt "Install ZeroTier®? (${free_mb}MB free)" "n"; then
                        echo "⏩ Install cancelled."
                    else
                        echo "⏳ Installing & starting ZeroTier®..."
                        _zt_out=$(manage_mesh_package "zerotier" "install")
                        cli_print_json_result "$_zt_out" "ZeroTier® installed." "ZeroTier® install failed."
                    fi
                else
                    echo "ZeroTier®: 1=Start 2=Stop 3=Uninstall"
                    printf "Action [1-3, 0=Cancel]: "
                    local zt_act
                    read_choice zt_act || true
                    case "$zt_act" in
                        1)
                            _zt_out=$(manage_mesh_package "zerotier" "start")
                            cli_print_json_result "$_zt_out" "ZeroTier® started." "ZeroTier® start failed."
                            ;;
                        2)
                            _zt_out=$(manage_mesh_package "zerotier" "stop")
                            cli_print_json_result "$_zt_out" "ZeroTier® stopped." "ZeroTier® stop failed."
                            ;;
                        3)
                            if is_interactive_tty; then
                                echo "Note: ZEROTIER_NETWORK_ID is preserved"
                                echo "      unless cleared manually."
                            fi
                            if is_interactive_tty && ! confirm_prompt "Uninstall ZeroTier® from router?" "n"; then
                                echo "⏩ Cancelled."
                            else
                                _zt_out=$(manage_mesh_package "zerotier" "remove")
                                cli_print_json_result "$_zt_out" "ZeroTier® removed." "ZeroTier® remove failed."
                            fi
                            ;;
                    esac
                fi
                pause
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
        esac
    done
}

case "$1" in
    --json)
        load_config
        check_expired_clients
        s_active=false
        is_server_active && s_active=true
        s_port=$(get_config_value "SERVER_PORT" "51821")
        s_sub=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
        s_pub=""
        if [ -s "$SERVER_PUB_FILE" ]; then
            s_pub=$(head -n1 "$SERVER_PUB_FILE" 2>/dev/null | tr -d '\r\n ')
        elif [ "$s_active" = "true" ] && command -v wg >/dev/null 2>&1; then
            s_pub=$(wg show wgserver public-key 2>/dev/null | tr -d '\r\n ')
        fi
        s_ep=$(detect_external_endpoint)
        s_custom_ep=$(get_config_value "SERVER_ENDPOINT" "")
        s_routing=$(get_config_value "SERVER_ROUTING" "full")
        s_dns=$(get_dynamic_server_client_dns)
        s_ka=$(get_config_value "SERVER_KEEPALIVE" "${DEFAULT_WG_KEEPALIVE:-25}" | tr -dc '0-9')
        [ -z "$s_ka" ] && s_ka="${DEFAULT_WG_KEEPALIVE:-25}"

        live_dump=""
        [ "$s_active" = "true" ] && live_dump=$(wg show wgserver dump 2>/dev/null)
        now_ep=$(date +%s 2>/dev/null || echo 0)

        s_dh=false
        [ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ] && s_dh=true
        s_iso=false
        [ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" = "1" ] && s_iso=true

        rg_en=false
        [ "$(get_config_value "REMOTE_GUARD_ENABLED" "0")" = "1" ] && rg_en=true
        rg_fb=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
        [ -z "$rg_fb" ] && rg_fb=443
        rg_upnp=true
        [ "$(get_config_value "REMOTE_GUARD_UPNP" "1")" = "0" ] && rg_upnp=false
        rg_mesh=$(get_config_value "REMOTE_GUARD_MESH_MODE" "auto")
        nat_info=$(detect_wan_nat_posture)
        IFS='|' read -r rg_posture rg_wan_ip rg_ext_ip rg_wan_ip6 _ <<EOF
$nat_info
EOF
        rg_free_mb=$(get_free_flash_mb)

        ddns_en=false
        [ "$(get_config_value "DDNS_ENABLED" "0")" = "1" ] && ddns_en=true
        ddns_prov=$(get_config_value "DDNS_PROVIDER" "duckdns")
        ddns_dom=$(get_config_value "DDNS_DOMAIN" "")
        ddns_tok_set=false
        if vault_has_secret "ddns_token" 2>/dev/null || [ -n "$(get_config_value "DDNS_TOKEN" "")" ]; then
            ddns_tok_set=true
        fi

        ts_inst=false; ts_run=false; ts_ip=""
        if command -v tailscale >/dev/null 2>&1; then
            ts_inst=true
            if pidof tailscaled >/dev/null 2>&1; then
                ts_run=true
                ts_ip=$(tailscale ip -4 2>/dev/null | head -n1 | tr -d '\r\n ')
            fi
        fi
        zt_inst=false; zt_run=false
        if command -v zerotier-cli >/dev/null 2>&1; then
            zt_inst=true
            pidof zerotier-one >/dev/null 2>&1 && zt_run=true
        fi

        s_pub_masked="Not Configured"
        [ -n "$s_pub" ] && s_pub_masked="[PROTECTED_IN_VAULT]"

        _adm_pair=$(detect_active_wgserver_admin_peer 2>/dev/null || true)
        _adm_ip="${_adm_pair%%|*}"
        _adm_peer="${_adm_pair#*|}"
        adm_ip="$_adm_ip"
        adm_peer="$_adm_peer"

        pf_verified=false
        [ "$(get_config_value "SERVER_UPSTREAM_PF_VERIFIED" "0")" = "1" ] && pf_verified=true
        if [ "$pf_verified" = "false" ] && [ -n "$live_dump" ]; then
            if echo "$live_dump" | awk 'NR>1 && ($5 > 0 || $6 > 0) {found=1} END {exit !found}'; then
                pf_verified=true
                set_config_value "SERVER_UPSTREAM_PF_VERIFIED" "1"
            fi
        fi
        _ov_files=""
        [ -s /tmp/wgopilot_ovpnsrv_tcp.status ] && _ov_files="/tmp/wgopilot_ovpnsrv_tcp.status"
        [ -s /tmp/wgopilot_ovpnsrv_udp.status ] && _ov_files="${_ov_files:+$_ov_files }/tmp/wgopilot_ovpnsrv_udp.status"
        _ov_nl='
'
        _ovpn_status_map=""
        if [ -n "$_ov_files" ]; then
            _ovpn_status_map=$(awk -F',' '
                FNR == 1 {
                    in_cl = 0; in_rt = 0
                    cur_p = (FILENAME ~ /_tcp\.status$/) ? "ovpn_tcp" : "ovpn_udp"
                }
                { gsub(/\r/, "", $0) }
                /^Common Name,Real Address,Bytes Received,Bytes Sent,Connected Since/ { in_cl=1; in_rt=0; next }
                /^ROUTING TABLE/ { in_cl=0; in_rt=1; next }
                /^Virtual Address,Common Name/ { in_rt=1; next }
                /^GLOBAL STATS/ || /^END/ { in_cl=0; in_rt=0; next }
                /^CLIENT_LIST,/ && $2 != "" {
                    cn=$2; ra=$3; vip=$4; sub(/\/.*/, "", vip)
                    rx=($5+0); tx=($6+0); since=$8
                    if (rx > 0 || tx > 0 || ra != "") has_tr = 1
                    key = cur_p "|" cn
                    if (!(key in rec)) {
                        rec[key] = ra "|" rx "|" tx "|" since "|" vip
                        order[++n] = key
                    }
                    next
                }
                in_cl && $1 != "" {
                    cn=$1; ra=$2; rx=($3+0); tx=($4+0); since=$5
                    if (rx > 0 || tx > 0 || ra != "") has_tr = 1
                    key = cur_p "|" cn
                    if (!(key in rec)) {
                        rec[key] = ra "|" rx "|" tx "|" since "|" rt_vip[key]
                        order[++n] = key
                    } else {
                        split(rec[key], a, "|")
                        rec[key] = ra "|" rx "|" tx "|" since "|" (a[5] != "" ? a[5] : rt_vip[key])
                    }
                    next
                }
                in_rt && $2 != "" {
                    if ($1 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/) {
                        vip=$1; sub(/\/.*/, "", vip)
                        key = cur_p "|" $2
                        rt_vip[key] = vip
                        if (key in rec) {
                            split(rec[key], a, "|")
                            rec[key] = a[1] "|" a[2] "|" a[3] "|" a[4] "|" vip
                        }
                    }
                    next
                }
                END {
                    if (has_tr) print "__PF_VERIFIED__"
                    for (i = 1; i <= n; i++) {
                        k = order[i]
                        idx = index(k, "|")
                        p = substr(k, 1, idx - 1)
                        cn = substr(k, idx + 1)
                        if (!(cn in emitted)) {
                            emitted[cn] = 1
                            print cn "|" p "|" rec[k]
                        }
                    }
                }
            ' $_ov_files 2>/dev/null)
            [ -n "$_ovpn_status_map" ] && _ovpn_status_map="${_ov_nl}${_ovpn_status_map}${_ov_nl}"
        fi
        if [ "$pf_verified" = "false" ]; then
            case "$_ovpn_status_map" in
                *"${_ov_nl}__PF_VERIFIED__${_ov_nl}"*)
                    pf_verified=true
                    set_config_value "SERVER_UPSTREAM_PF_VERIFIED" "1"
                    ;;
            esac
        fi

        ovpn_srv_act=false
        is_ovpn_server_active && ovpn_srv_act=true
        ovpn_bin_inst=false
        command -v openvpn >/dev/null 2>&1 && ovpn_bin_inst=true
        ovpn_udp_p=$(get_config_value "SERVER_OVPN_UDP_PORT" "1194" | tr -dc '0-9')
        [ -z "$ovpn_udp_p" ] && ovpn_udp_p=1194
        ovpn_tcp_p=$(get_config_value "SERVER_OVPN_TCP_EXT_PORT" "443" | tr -dc '0-9')
        [ -z "$ovpn_tcp_p" ] && ovpn_tcp_p=443

        printf '{"status":"ok","active":%s,"ovpn_server_active":%s,"ovpn_installed":%s,"ovpn_udp_port":%d,"ovpn_tcp_port":%d,"double_hop":%s,"isolate_lan":%s,"port":%d,"subnet":"%s","pubkey":"%s","endpoint":"%s","custom_endpoint":"%s","routing":"%s","client_dns":"%s","keepalive":%d,"nat_posture":"%s","wan_ip":"%s","external_ip":"%s","wan_ipv6":"%s","upstream_pf_verified":%s,"active_admin_ip":"%s","active_admin_peer":"%s","ddns":{"enabled":%s,"provider":"%s","domain":"%s","token_set":%s},"remote_guard":{"enabled":%s,"fallback_port":%d,"upnp":%s,"mesh_mode":"%s","wan_posture":"%s","wan_ip":"%s","external_ip":"%s","wan_ipv6":"%s","upstream_pf_verified":%s,"free_flash_mb":%d,"tailscale_installed":%s,"tailscale_running":%s,"tailscale_ip":"%s","zerotier_installed":%s,"zerotier_running":%s},"clients":[' \
            "$s_active" "$ovpn_srv_act" "$ovpn_bin_inst" "$ovpn_udp_p" "$ovpn_tcp_p" "$s_dh" "$s_iso" "${s_port:-51821}" "$(jesc "$s_sub")" "$(jesc "$s_pub_masked")" "$(jesc "$s_ep")" "$(jesc "$s_custom_ep")" "$(jesc "$s_routing")" "$(jesc "$s_dns")" "${s_ka:-25}" \
            "$(jesc "$rg_posture")" "$(jesc "$rg_wan_ip")" "$(jesc "$rg_ext_ip")" "$(jesc "$rg_wan_ip6")" "$pf_verified" "$(jesc "$adm_ip")" "$(jesc "$adm_peer")" \
            "$ddns_en" "$(jesc "$ddns_prov")" "$(jesc "$ddns_dom")" "$ddns_tok_set" \
            "$rg_en" "${rg_fb:-443}" "$rg_upnp" "$(jesc "$rg_mesh")" "$(jesc "$rg_posture")" "$(jesc "$rg_wan_ip")" "$(jesc "$rg_ext_ip")" "$(jesc "$rg_wan_ip6")" "$pf_verified" "${rg_free_mb:-0}" \
            "$ts_inst" "$ts_run" "$(jesc "$ts_ip")" "$zt_inst" "$zt_run"

        first=1
        if [ -f "$SERVER_CLIENTS_DB" ]; then
            while IFS='|' read -r c_name c_ip c_pk c_psk c_date c_en c_exp c_sub || [ -n "$c_name" ]; do
                [ -z "$c_name" ] && continue
                [ $first -eq 0 ] && printf ','
                first=0
                en_bool="true"
                [ "$c_en" = "0" ] && en_bool="false"
                c_exp=$(echo "${c_exp:-0}" | tr -dc '0-9'); [ -z "$c_exp" ] && c_exp=0
                exp_bool="false"
                if [ "$c_exp" -gt 0 ] && [ "$now_ep" -ge "$c_exp" ]; then
                    exp_bool="true"
                fi
                c_sub=$(echo "$c_sub" | tr -cd '0-9./ ')

                hs_age=-1
                rx_b=0
                tx_b=0
                act_trans="idle"
                if [ -n "$live_dump" ] && [ -n "$c_pk" ] && [ "$en_bool" = "true" ]; then
                    while read -r _jp_pk _ _ _ l_hs rx_b tx_b _; do
                        [ "$_jp_pk" = "$c_pk" ] || continue
                        rx_b=${rx_b:-0}
                        tx_b=${tx_b:-0}
                        if [ -n "$l_hs" ] && [ "$l_hs" -gt 0 ] 2>/dev/null; then
                            hs_age=$((now_ep - l_hs))
                            [ "$hs_age" -lt 0 ] && hs_age=0
                            if [ "$hs_age" -le 180 ] 2>/dev/null; then
                                act_trans="wg"
                            fi
                        fi
                        break
                    done <<EOF
$live_dump
EOF
                fi

                ovpn_conn="false"
                ovpn_pr=""
                ovpn_ep=""
                ovpn_rx=0
                ovpn_tx=0
                ovpn_since=""
                c_ovpn_ip=""
                if [ "$ovpn_srv_act" = "true" ] && [ "$en_bool" = "true" ] && [ -n "$_ovpn_status_map" ]; then
                    case "$_ovpn_status_map" in
                        *"${_ov_nl}${c_name}|"*)
                            _ov_tail="${_ovpn_status_map#*"${_ov_nl}${c_name}|"}"
                            _ov_info="${_ov_tail%%"$_ov_nl"*}"
                            ovpn_conn="true"
                            IFS='|' read -r ovpn_pr ovpn_ep ovpn_rx ovpn_tx ovpn_since c_ovpn_ip <<EOF
$_ov_info
EOF
                            ovpn_rx=${ovpn_rx:-0}
                            ovpn_tx=${ovpn_tx:-0}
                            rx_b=$(( ${rx_b:-0} + ${ovpn_rx:-0} ))
                            tx_b=$(( ${tx_b:-0} + ${ovpn_tx:-0} ))
                            if [ "$hs_age" -lt 0 ] || [ "$hs_age" -gt 60 ] 2>/dev/null; then
                                act_trans="$ovpn_pr"
                            fi
                            ;;
                    esac
                fi

                is_adm_bool=$([ -n "$_adm_peer" ] && [ "$c_name" = "$_adm_peer" ] && echo true || echo false)
                if [ "$is_adm_bool" = "false" ] && [ -n "$_adm_ip" ] && [ "$c_ip" = "$_adm_ip" ]; then
                    is_adm_bool="true"
                fi

                printf '{"name":"%s","ip":"%s","ovpn_ip":"%s","pubkey":"[PROTECTED_IN_VAULT]","created":"%s","enabled":%s,"expired":%s,"expires_at":%d,"remote_subnet":"%s","latest_handshake":%d,"rx_bytes":%s,"tx_bytes":%s,"ovpn_connected":%s,"ovpn_proto":"%s","ovpn_endpoint":"%s","ovpn_rx_bytes":%s,"ovpn_tx_bytes":%s,"ovpn_connected_since":"%s","active_transport":"%s","is_admin_session":%s}' \
                    "$(jesc "$c_name")" "$(jesc "$c_ip")" "$(jesc "$c_ovpn_ip")" "$(jesc "$c_date")" "$en_bool" "$exp_bool" "$c_exp" "$(jesc "$c_sub")" "$hs_age" "${rx_b:-0}" "${tx_b:-0}" \
                    "$ovpn_conn" "$(jesc "$ovpn_pr")" "$(jesc "$ovpn_ep")" "${ovpn_rx:-0}" "${ovpn_tx:-0}" "$(jesc "$ovpn_since")" "$(jesc "$act_trans")" "$is_adm_bool"
            done < "$SERVER_CLIENTS_DB"
            unset -v c_psk
        fi
        printf ']}\n'
        exit 0
        ;;
    --set-config)
        # Usage: --set-config <routing> <client_dns> <keepalive> <custom_endpoint> <port>
        load_config
        new_rout=$(echo "$2" | tr 'A-Z' 'a-z' | tr -dc 'a-z_')
        raw_dns=$(printf '%s' "$3" | tr -d '\r\n')
        new_ka=$(printf '%s' "$4" | tr -d '\r\n ')
        new_ep=$(printf '%s' "$5" | tr -d '\r\n ')
        new_port=$(printf '%s' "$6" | tr -d '\r\n ')

        if [ -n "$new_rout" ] && [ "$new_rout" != "full" ] && [ "$new_rout" != "lan_only" ]; then
            echo '{"status":"error","message":"Client Routing Mode must be full or lan_only."}'
            exit 1
        fi
        if [ -n "$raw_dns" ]; then
            valid_s_dns=$(validate_dns_list "$raw_dns")
            if [ -z "$valid_s_dns" ]; then
                echo '{"status":"error","message":"Client DNS must be 1 or more valid IPv4/IPv6 addresses (e.g. 10.10.10.1, 1.1.1.1)."}'
                exit 1
            fi
            new_dns=$(format_dns_for_conf "$valid_s_dns")
        fi
        if [ -n "$new_ka" ]; then
            if ! echo "$new_ka" | grep -qE '^[0-9]+$' || { [ "$new_ka" -ne 0 ] && { [ "$new_ka" -lt 5 ] || [ "$new_ka" -gt 120 ]; }; }; then
                echo '{"status":"error","message":"Client Keepalive must be 0 (off) or between 5 and 120 seconds."}'
                exit 1
            fi
        fi
        if [ -n "$new_ep" ] && [ "$new_ep" != "auto" ] && [ "$new_ep" != "-" ]; then
            _ep_unbracket="${new_ep#\[}"
            _ep_unbracket="${_ep_unbracket%\]}"
            if ! is_valid_hostname "$new_ep" && ! is_valid_ipv6 "$_ep_unbracket"; then
                echo '{"status":"error","message":"Public Endpoint Override must be a valid domain (e.g. home.duckdns.org), IPv4/IPv6 address, or blank for auto-detect."}'
                exit 1
            fi
        fi
        if [ -n "$new_port" ]; then
            if ! echo "$new_port" | grep -qE '^[0-9]+$' || { [ "$new_port" -ne 443 ] && { [ "$new_port" -lt 1024 ] || [ "$new_port" -gt 65535 ]; }; }; then
                echo '{"status":"error","message":"Server UDP Listen Port must be 443 or between 1024 and 65535."}'
                exit 1
            fi
        fi

        port_changed=0
        if [ -n "$new_port" ]; then
            old_p=$(get_config_value "SERVER_PORT" "51821")
            if [ "$new_port" != "$old_p" ]; then
                if _adm_raw=$(detect_active_wgserver_admin_peer 2>/dev/null); then
                    _adm_ip="${_adm_raw%%|*}"
                    _adm_nm="${_adm_raw#*|}"
                    printf '{"status":"error","message":"Travel Self-Lockout Guard: You are currently connected through peer \x27%s\x27 (%s) on UDP port %s. Changing the Server Listen Port remotely would disconnect your active travel session."}\n' "$(jesc "$_adm_nm")" "$(jesc "$_adm_ip")" "$(jesc "$old_p")"
                    exit 1
                fi
                port_changed=1
            fi
        fi

        if [ "$new_rout" = "full" ] || [ "$new_rout" = "lan_only" ]; then
            set_config_value "SERVER_ROUTING" "$new_rout"
        fi
        if [ -n "$new_dns" ]; then
            set_config_value "SERVER_CLIENT_DNS" "$new_dns"
        fi
        if [ -n "$new_ka" ]; then
            set_config_value "SERVER_KEEPALIVE" "$new_ka"
        fi
        if [ "$new_ep" = "auto" ] || [ "$new_ep" = "-" ] || [ -z "$new_ep" ]; then
            set_config_value "SERVER_ENDPOINT" ""
        else
            set_config_value "SERVER_ENDPOINT" "$new_ep"
        fi
        if [ "$port_changed" = "1" ]; then
            set_config_value "SERVER_PORT" "$new_port"
        fi

        sync_server_client_confs
        if [ "$port_changed" = "1" ] && is_server_active; then
            start_server >/dev/null 2>&1
        fi
        if is_ovpn_server_active; then
            _ov_adm_active=0
            if _ov_adm=$(detect_active_wgserver_admin_peer 2>/dev/null); then
                case "${_ov_adm%%|*}" in
                    10.10.20.*|10.10.21.*) _ov_adm_active=1 ;;
                esac
            fi
            if [ "$_ov_adm_active" -eq 0 ]; then
                WGOPILOT_SILENT_NOTIFY=1 start_ovpn_server >/dev/null 2>&1
            fi
        fi
        "$0" --json
        exit 0
        ;;
    --raw-conf|--get-client-conf)
        c_name="$2"
        req_fmt="${3:-}"
        if ! is_valid_peer_name "$c_name"; then
            echo "INVALID_NAME"
            exit 1
        fi
        conf_file="${SERVER_CLIENTS_DIR}/${c_name}.conf"
        if [ -s "$conf_file" ]; then
            fb_port=$(get_config_value "REMOTE_GUARD_FALLBACK_PORT" "443" | tr -dc '0-9')
            [ -z "$fb_port" ] && fb_port=443
            lan_cidr=$(ip -4 route show dev "$(detect_lan_dev 2>/dev/null || echo br-lan)" proto kernel 2>/dev/null | awk '{print $1; exit}')
            [ -z "$lan_cidr" ] && command -v get_lan_cidr >/dev/null 2>&1 && lan_cidr=$(get_lan_cidr 2>/dev/null)
            [ -z "$lan_cidr" ] && lan_cidr="192.168.1.0/24"
            srv_sub=$(compute_masked_cidr "$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")" 2>/dev/null)
            split_aips="${lan_cidr}, ${srv_sub}"
            case "$req_fmt" in
                wg_443|--port-443|443)
                    sed -E "s|^([[:space:]]*Endpoint[[:space:]]*=[[:space:]]*.*):[0-9]+[[:space:]]*\$|\1:${fb_port}|" "$conf_file"
                    ;;
                wg_split)
                    sed -E "s|^[[:space:]]*AllowedIPs[[:space:]]*=.*|AllowedIPs = ${split_aips}|" "$conf_file"
                    ;;
                wg_split_443)
                    sed -E \
                        -e "s|^[[:space:]]*AllowedIPs[[:space:]]*=.*|AllowedIPs = ${split_aips}|" \
                        -e "s|^([[:space:]]*Endpoint[[:space:]]*=[[:space:]]*.*):[0-9]+[[:space:]]*\$|\1:${fb_port}|" \
                        "$conf_file"
                    ;;
                wg_full)
                    sed -E "s|^[[:space:]]*AllowedIPs[[:space:]]*=.*|AllowedIPs = 0.0.0.0/0, ::/0|" "$conf_file"
                    ;;
                wg_full_443)
                    sed -E \
                        -e "s|^[[:space:]]*AllowedIPs[[:space:]]*=.*|AllowedIPs = 0.0.0.0/0, ::/0|" \
                        -e "s|^([[:space:]]*Endpoint[[:space:]]*=[[:space:]]*.*):[0-9]+[[:space:]]*\$|\1:${fb_port}|" \
                        "$conf_file"
                    ;;
                *)
                    cat "$conf_file"
                    ;;
            esac
            exit 0
        fi
        echo "NOT_FOUND"
        exit 1
        ;;
    --test-doors-json)
        test_inbound_doors_json
        exit $?
        ;;
    --test-doors)
        show_inbound_doors_cli
        exit $?
        ;;
    --raw-ovpn)
        load_config
        c_name="$2"
        o_mode="${3:-tcp443}"
        if ! is_valid_peer_name "$c_name"; then
            echo "INVALID_NAME"
            exit 1
        fi
        if _ensure_synced_ovpn_profile "$c_name" "$o_mode"; then
            cat "$_OVPN_SYNCED_FILE"
            exit 0
        fi
        echo "NOT_FOUND"
        exit 1
        ;;
    --start-ovpn-server)
        start_ovpn_server
        exit $?
        ;;
    --stop-ovpn-server)
        stop_ovpn_server
        exit $?
        ;;
    --toggle-ovpn-server)
        if is_ovpn_server_active; then
            stop_ovpn_server
        else
            start_ovpn_server
        fi
        exit $?
        ;;
    --detect-admin-peer)
        detect_active_wgserver_admin_peer
        exit $?
        ;;
    --status)
        if is_server_active; then
            p=$(get_config_value "SERVER_PORT" "51821")
            echo "active|${p}"
            exit 0
        else
            echo "inactive|0"
            exit 1
        fi
        ;;
    --start)
        rm -f /tmp/wgopilot_srv_heal.count 2>/dev/null
        start_server
        exit $?
        ;;
    --stop)
        stop_server
        exit $?
        ;;
    --toggle)
        toggle_server
        exit $?
        ;;
    --ensure-routes)
        ensure_wgserver_routing_rules
        exit $?
        ;;
    --repair)
        rc=0
        load_config
        ensure_server_keys || rc=$?
        start_server || rc=$?
        ensure_wgserver_routing_rules || rc=$?
        exit "$rc"
        ;;
    --double-hop)
        case "$2" in
            on|1)  apply_double_hop 1; rc=$? ;;
            off|0) apply_double_hop 0; rc=$? ;;
            *) echo "Usage: $0 --double-hop on|off"; rc=1 ;;
        esac
        if [ "$rc" -eq 0 ]; then
            echo '{"status":"ok","double_hop":'"$([ "$(get_config_value "SERVER_DOUBLE_HOP" "0")" = "1" ] && echo true || echo false)"'}'
        else
            echo '{"status":"error","message":"Double-Hop requires an active outbound VPN interface (wgopilot)."}'
        fi
        exit $rc
        ;;
    --isolate-lan)
        ISOLATE_LAN_ERR=""
        case "$2" in
            on|1|true)  apply_isolate_lan 1 "${3:-1}"; rc=$? ;;
            off|0|false) apply_isolate_lan 0 "${3:-0}"; rc=$? ;;
            *) echo '{"status":"error","message":"Usage: --isolate-lan on|off [set_port_443]"}'; exit 1 ;;
        esac
        if [ "$rc" -ne 0 ] && [ -n "$ISOLATE_LAN_ERR" ]; then
            printf '{"status":"error","message":"%s"}\n' "$(jesc "$ISOLATE_LAN_ERR")"
            exit "$rc"
        fi
        load_config
        iso_st=$([ "$(get_config_value "SERVER_ISOLATE_LAN" "0")" = "1" ] && echo true || echo false)
        cur_prt=$(get_config_value "SERVER_PORT" "51821" | tr -dc '0-9')
        printf '{"status":"ok","isolate_lan":%s,"port":%d,"message":"Guest LAN Isolation %s (LAN isolation %s, UDP Port %d)."}\n' \
            "$iso_st" "${cur_prt:-51821}" \
            "$([ "$iso_st" = "true" ] && echo "enabled" || echo "disabled")" \
            "$([ "$iso_st" = "true" ] && echo "active: remote peers get internet + DNS only, private LAN blocked" || echo "disabled: standard LAN access")" \
            "${cur_prt:-51821}"
        exit $rc
        ;;
    --add)
        add_client "$2" "$3" "$4" "$5"
        exit $?
        ;;
    --toggle-client)
        toggle_client_state "$2" "${3:-toggle}" "$4"
        exit $?
        ;;
    --pause)
        toggle_client_state "$2" "pause" "$3"
        exit $?
        ;;
    --resume)
        toggle_client_state "$2" "resume" "$3"
        exit $?
        ;;
    --update-client)
        update_client_meta "$2" "$3" "$4" "$5"
        exit $?
        ;;
    --rename-client)
        rename_client "$2" "$3" "$4"
        exit $?
        ;;
    --check-expired)
        check_expired_clients
        exit $?
        ;;
    --check-remote-guard)
        check_remote_guard_watchdog
        exit $?
        ;;
    --save-remote-guard)
        SAVE_REMOTE_GUARD_ERR=""
        save_remote_guard_settings "$2" "$3" "$4" "$5" "$6"
        rc=$?
        if [ "$rc" -ne 0 ]; then
            printf '{"status":"error","message":"%s"}\n' "$(jesc "${SAVE_REMOTE_GUARD_ERR:-Remote Management Guard update failed.}")"
            exit "$rc"
        fi
        "$0" --json
        exit $?
        ;;
    --manage-mesh)
        manage_mesh_package "$2" "$3"
        exit $?
        ;;
    --remove)
        remove_client "$2"
        exit $?
        ;;
    --qr)
        show_qr "$2" "$3"
        exit $?
        ;;
    --ensure-awg-params)
        ensure_server_awg_params
        exit $?
        ;;
    --conf)
        show_conf "$2" "$3"
        exit $?
        ;;
    --list)
        list_clients
        exit $?
        ;;
    --remote-guard)
        remote_guard_menu
        exit $?
        ;;
    --menu|"")
        server_menu
        exit $?
        ;;
    *)
        echo "WGOPilot Inbound Server"
        echo "Usage: $0 [OPTIONS]"
        echo "  --status | --start | --stop"
        echo "  --toggle | --list | --menu"
        echo "  --add <name> | --remove <name>"
        echo "  --qr <name> | --conf <name>"
        exit 1
        ;;
esac
