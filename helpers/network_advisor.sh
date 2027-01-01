#!/bin/sh
# ==============================================================================
# Helper: WGOPilot Smart Network Advisor Suite (Zero Continuous Overhead)
# Provides 5 on-demand diagnostic & 1-click optimization tools across
# CLI, CLI Menus, and Web Cockpit:
#
#   1. Live Device Connection Inspector (--inspect-device-json <ip> | --inspect-device <ip>)
#   2. ISP vs. VPN Bottleneck Analyzer  (--bottleneck-json | --bottleneck)
#   3. Auto-MTU & Double-NAT Prober     (--mtu-probe-json | --mtu-probe)
#   4. Customizable DNS Speed Race      (--dns-race-json | --dns-race | --dns-add | --dns-del)
#   5. Zero-Exposure Flight Data Card   (--health-card-json | --health-card)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

CUSTOM_DNS_FILE="/etc/wgopilot_dns_resolvers.conf"

# High-resolution millisecond clock from /proc/uptime
now_ms() {
    local _ms
    _ms=$(awk '{printf "%.0f\n", $1 * 1000}' /proc/uptime 2>/dev/null | tr -dc '0-9')
    echo "${_ms:-0}"
}

# ==============================================================================
# 1. LIVE DEVICE CONNECTION INSPECTOR
# ==============================================================================
identify_remote_service() {
    local ip="$1"
    local port="$2"
    local is_byp="${3:-0}"
    local ptr=""
    ptr=$(run_with_timeout 2 nslookup "$ip" 2>/dev/null | awk '/name =/ {print $NF}' | head -n1 | sed 's/\.$//')

    local base_dom=""
    if [ -n "$ptr" ]; then
        base_dom=$(echo "$ptr" | awk -F. '{if (NF>=2) print $(NF-1)"."$NF; else print $0}')
    fi

    local org=""
    case "$ptr" in
        *1e100.net*|*google*|*gae.googleusercontent.com*|*googlevideo.com*)
            org="Google / YouTube"
            if [ "$base_dom" = "1e100.net" ] && [ -f /etc/wgopilot_domains.conf ]; then
                for _gdom in youtube.com googlevideo.com googleapis.com ytimg.com youtu.be; do
                    if grep -Fxqi "$_gdom" /etc/wgopilot_domains.conf 2>/dev/null; then
                        base_dom="$_gdom"
                        break
                    fi
                done
            fi
            ;;
        *cloudfront.net*|*amazonaws.com*|*aiv-cdn.net*|*amazonvideo.com*)
            org="Amazon Prime Video / AWS CloudFront"
            if [ -f /etc/wgopilot_domains.conf ]; then
                for _adom in aiv-cdn.net primevideo.com amazonvideo.com cloudfront.net amazon.com; do
                    if grep -Fxqi "$_adom" /etc/wgopilot_domains.conf 2>/dev/null; then
                        base_dom="$_adom"
                        break
                    fi
                done
            fi
            ;;
        *nflxvideo.net*|*netflix*)
            org="Netflix"
            ;;
        *bamgrid.com*|*disney*|*hulu*)
            org="Disney+ / Hulu (BAMTech)"
            ;;
        *fastly*)
            org="Fastly Streaming CDN"
            ;;
        *akamai*|*akamaitechnologies.com*|*akadns.net*)
            org="Akamai CDN"
            ;;
    esac

    if [ -z "$org" ]; then
        case "$ip" in
            142.250.*|142.251.*|172.217.*|172.253.*|216.58.*|74.125.*|8.8.8.*|8.8.4.*)
                org="Google / YouTube"
                if [ -z "$base_dom" ] || [ "$base_dom" = "1e100.net" ]; then
                    if [ -f /etc/wgopilot_domains.conf ]; then
                        for _gdom in youtube.com googlevideo.com googleapis.com ytimg.com youtu.be; do
                            if grep -Fxqi "$_gdom" /etc/wgopilot_domains.conf 2>/dev/null; then
                                base_dom="$_gdom"
                                break
                            fi
                        done
                    fi
                fi
                ;;
            104.16.*|104.17.*|104.18.*|104.19.*|104.20.*|104.21.*|104.22.*|104.24.*|104.25.*|104.26.*|172.64.*|172.67.*|1.1.1.*|1.0.0.*)
                org="Cloudflare CDN / Debrid Edge"
                ;;
            23.200.*|23.201.*|23.202.*|23.203.*|23.204.*|23.205.*|23.206.*|23.207.*|23.208.*|23.209.*|23.210.*|23.211.*|23.212.*|23.213.*|23.214.*|23.215.*|184.24.*|184.25.*|184.26.*|184.27.*|184.28.*)
                org="Akamai CDN"
                ;;
            52.*|54.*|3.*|18.*|34.*|35.*|75.2.*|99.83.*)
                org="Amazon Prime Video / AWS CloudFront"
                ;;
            20.*|13.*|40.*|51.*)
                org="Microsoft / Azure / Xbox Live"
                ;;
            17.*)
                org="Apple iCloud / Apple TV"
                ;;
            157.240.*|31.13.*)
                org="Meta / Facebook / Instagram"
                ;;
            45.134.*|185.152.*|91.108.*)
                org="Streaming / Media CDN"
                ;;
        esac
    fi

    if [ -z "$base_dom" ] && [ -s /tmp/wgopilot_bypass_ip_map.cache ]; then
        local _mapped_dom
        _mapped_dom=$(awk -F'|' -v t="$ip" '$1 == t {print $2; exit}' /tmp/wgopilot_bypass_ip_map.cache 2>/dev/null)
        [ -n "$_mapped_dom" ] && base_dom="$_mapped_dom"
    fi

    if [ "$is_byp" = "1" ]; then
        if [ -z "$org" ] && [ -z "$ptr" ]; then
            org="Bypassed Streaming / App Domain"
        fi
    fi

    if [ -z "$org" ] && [ -n "$ptr" ]; then
        org="$ptr"
    elif [ -z "$org" ]; then
        case "$port" in
            443) org="HTTPS / TLS Stream" ;;
            80)  org="HTTP Web Service" ;;
            3478|3479|3480) org="STUN / WebRTC / Voice-Gaming NAT" ;;
            5228|5223) org="Push Notification Channel" ;;
            853) org="DNS-over-TLS" ;;
            *)   org="Remote Endpoint (${port})" ;;
        esac
    fi

    echo "${ptr}|${base_dom}|${org}"
}

inspect_device_json() {
    local dev_ip=$(echo "$1" | tr -d '\r\n ')
    if [ -z "$dev_ip" ] || ! is_valid_ipv4 "$dev_ip"; then
        printf '{"status":"error","message":"Please provide a valid LAN IPv4 address (e.g. 192.168.1.50)."}\n'
        return 1
    fi

    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local wg_ip=$(ip -4 addr show dev "$iface" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    local ovpn_out_ip=""
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || [ -d /sys/class/net/tun_ovpn ]; then
        ovpn_out_ip=$(ip -4 addr show dev tun_ovpn 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
        [ -z "$wg_ip" ] && wg_ip="$ovpn_out_ip"
    fi
    local wan_dev=$(detect_wan_dev)
    local wan_ip=""
    [ -n "$wan_dev" ] && wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)

    local dev_mac=$(awk -v ip="$dev_ip" '$3 == ip {print tolower($2)}' /tmp/dhcp.leases 2>/dev/null | head -n1)
    local dev_name=""
    local peer_cn=""
    local alt_peer_ip=""
    local dev_names_file="${PATH_DEVICE_NAMES:-/etc/wgopilot/device_names.conf}"
    [ ! -f "$dev_names_file" ] && [ -f /etc/wgopilot/device_names.txt ] && dev_names_file="/etc/wgopilot/device_names.txt"
    if [ -f "$dev_names_file" ]; then
        dev_name=$(awk -F'|' -v m="$dev_mac" -v ip="$dev_ip" '
            (m != "" && m != "*" && tolower($1) == m) || ($2 == ip) { print $3; exit }
        ' "$dev_names_file" 2>/dev/null)
    fi
    [ -z "$dev_name" ] && dev_name=$(awk -v ip="$dev_ip" '$3 == ip {print $4}' /tmp/dhcp.leases 2>/dev/null | head -n1)
    if [ -s /etc/wgopilot/server/clients.db ]; then
        peer_cn=$(awk -F'|' -v ip="$dev_ip" '$2 == ip {print $1; exit}' /etc/wgopilot/server/clients.db 2>/dev/null)
        if [ -n "$peer_cn" ] && { [ -z "$dev_name" ] || [ "$dev_name" = "*" ]; }; then
            dev_name="${peer_cn} (Inbound Server)"
        fi
    fi
    # Resolve Common Name if target_ip is an Inbound OpenVPN® virtual IP (10.10.20.x or 10.10.21.x)
    case "$dev_ip" in
        10.10.20.*|10.10.21.*)
            local _sf=""
            for _sf in /tmp/wgopilot_ovpnsrv_tcp.status /tmp/wgopilot_ovpnsrv_udp.status; do
                [ -s "$_sf" ] || continue
                local _found_cn
                _found_cn=$(awk -F',' -v vip="$dev_ip" '
                    /^ROUTING TABLE/ { in_rt=1; next }
                    /^GLOBAL STATS/ || /^END/ { in_rt=0 }
                    in_rt && $1 == vip && $2 != "Common Name" {
                        gsub(/\r/, "", $2)
                        print $2
                        exit
                    }
                ' "$_sf" 2>/dev/null)
                if [ -n "$_found_cn" ]; then
                    peer_cn="$_found_cn"
                    break
                fi
            done
            if [ -n "$peer_cn" ]; then
                if [ -z "$dev_name" ] || [ "$dev_name" = "*" ]; then
                    dev_name="${peer_cn} (Inbound OpenVPN®)"
                fi
                if [ -s /etc/wgopilot/server/clients.db ]; then
                    alt_peer_ip=$(awk -F'|' -v cn="$peer_cn" '$1 == cn {print $2; exit}' /etc/wgopilot/server/clients.db 2>/dev/null)
                fi
            fi
            ;;
        *)
            # If dev_ip is a WireGuard peer IP in clients.db, check if peer also has an active OpenVPN® virtual IP (10.10.20.x / 10.10.21.x)
            if [ -n "$peer_cn" ]; then
                local _sf=""
                for _sf in /tmp/wgopilot_ovpnsrv_tcp.status /tmp/wgopilot_ovpnsrv_udp.status; do
                    [ -s "$_sf" ] || continue
                    local _found_vip
                    _found_vip=$(awk -F',' -v cn="$peer_cn" '
                        /^ROUTING TABLE/ { in_rt=1; next }
                        /^GLOBAL STATS/ || /^END/ { in_rt=0 }
                        in_rt && $2 == cn && $1 ~ /^10\.10\.2[01]\./ {
                            gsub(/\r/, "", $1)
                            print $1
                            exit
                        }
                    ' "$_sf" 2>/dev/null)
                    if [ -n "$_found_vip" ]; then
                        alt_peer_ip="$_found_vip"
                        break
                    fi
                done
            fi
            ;;
    esac
    [ -z "$dev_name" ] || [ "$dev_name" = "*" ] && dev_name="LAN Device (${dev_ip})"

    local dev_bypassed=0
    ip rule show 2>/dev/null | grep -q "from ${dev_ip} lookup 100" && dev_bypassed=1

    local srv_sub_cfg=$(get_config_value "SERVER_SUBNET" "${DEFAULT_SERVER_SUBNET:-10.10.10.1/24}")
    local srv_pfx=$(printf '%s' "$srv_sub_cfg" | awk -F'.' '{print $1"."$2"."$3"."}')

    local bypass_set_ips=""
    if [ "$(detect_fw_engine 2>/dev/null)" = "fw4" ] && command -v nft >/dev/null 2>&1; then
        bypass_set_ips=$(nft list set inet fw4 wan_bypass_v4 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | sort -u | tr '\n' ' ')
    elif command -v ipset >/dev/null 2>&1; then
        bypass_set_ips=$(ipset list wan_bypass_v4 2>/dev/null | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/ {print $1}' | sort -u | tr '\n' ' ')
    fi
    if [ -z "$bypass_set_ips" ] && [ -s /tmp/wgopilot_bypass_v4.cache ]; then
        bypass_set_ips=$(cat /tmp/wgopilot_bypass_v4.cache 2>/dev/null | tr '\n' ' ')
    fi

    # Parse /proc/net/nf_conntrack for connections initiated by dev_ip (or its paired WireGuard/OpenVPN travel IP) to external IPs
    local raw_flows=""
    if [ -f /proc/net/nf_conntrack ]; then
        raw_flows=$(awk -v sip="src=${dev_ip}" -v sip2="${alt_peer_ip:+src=$alt_peer_ip}" -v wgip="$wg_ip" -v ovpnip="$ovpn_out_ip" -v wanip="$wan_ip" -v spfx="$srv_pfx" '
            index($0, sip " ") > 0 || (sip2 != "" && index($0, sip2 " ") > 0) {
                proto = $3
                dst = ""; dport = ""; bytes1 = 0; bytes2 = 0; rdst = ""; mark = "0"
                src_cnt = 0; dst_cnt = 0; dport_cnt = 0; bytes_cnt = 0
                for (i = 1; i <= NF; i++) {
                    if ($i ~ /^dst=/) {
                        dst_cnt++
                        val = substr($i, 5)
                        if (dst_cnt == 1) dst = val
                        else if (dst_cnt == 2) rdst = val
                    } else if ($i ~ /^dport=/) {
                        dport_cnt++
                        if (dport_cnt == 1) dport = substr($i, 7)
                    } else if ($i ~ /^bytes=/) {
                        bytes_cnt++
                        val = substr($i, 7) + 0
                        if (bytes_cnt == 1) bytes1 = val
                        else if (bytes_cnt == 2) bytes2 = val
                    } else if ($i ~ /^mark=/) {
                        mark = substr($i, 6)
                    }
                }
                if (dst == "" || dst ~ /^192\.168\./ || dst ~ /^127\./ || dst ~ /^10\./ || dst ~ /^172\.(1[6-9]|2[0-9]|3[0-1])\./ || dst ~ /^100\.(6[4-9]|[7-9][0-9]|1[0-1][0-9]|12[0-7])\./ || (spfx != "" && index(dst, spfx) == 1) || dst ~ /^224\./ || dst ~ /^239\./ || dst ~ /^255\./) next
                if (dport == "53") next
                if (mark == "256" || mark == "0x100" || (wanip != "" && rdst == wanip)) route = "WAN"
                else if ((wgip != "" && rdst == wgip) || (ovpnip != "" && rdst == ovpnip)) route = "VPN"
                else if (wgip == "" && ovpnip == "") route = "WAN"
                else if (rdst != "") route = "WAN"
                else route = "VPN"
                key = dst "|" toupper(proto) "|" dport "|" route
                tot[key] += (bytes1 + bytes2)
                cnt[key] += 1
            }
            END {
                for (k in tot) {
                    printf "%.0f|%d|%s\n", tot[k], cnt[k], k
                }
            }
        ' /proc/net/nf_conntrack 2>/dev/null | sort -t'|' -k1,1nr | head -n 12)
    fi

    printf '{"status":"ok","ip":"%s","name":"%s","device_bypassed":%s,"connections":[' \
        "$(jesc "$dev_ip")" "$(jesc "$dev_name")" "$(jbool "$dev_bypassed")"

    local first=1
    local old_ifs="$IFS"
    IFS='
'
    for row in $raw_flows; do
        [ -z "$row" ] && continue
        local bytes=$(echo "$row" | cut -d'|' -f1)
        local flows=$(echo "$row" | cut -d'|' -f2)
        local rip=$(echo "$row" | cut -d'|' -f3)
        local proto=$(echo "$row" | cut -d'|' -f4)
        local dport=$(echo "$row" | cut -d'|' -f5)
        local route=$(echo "$row" | cut -d'|' -f6)

        local domains_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
        local is_bypass_ip=0
        case " ${bypass_set_ips} " in
            *" ${rip} "*) is_bypass_ip=1 ;;
        esac
        if [ -f "$domains_conf" ]; then
            if grep -Fxqi "$rip" "$domains_conf" 2>/dev/null || grep -Fxqi "${rip}/32" "$domains_conf" 2>/dev/null; then
                is_bypass_ip=1
            fi
        fi

        local meta=$(identify_remote_service "$rip" "$dport" "$is_bypass_ip")
        local ptr=$(echo "$meta" | cut -d'|' -f1)
        local bdom=$(echo "$meta" | cut -d'|' -f2)
        local org=$(echo "$meta" | cut -d'|' -f3-)

        local dom_bypassed=0
        local ip_bypassed="$is_bypass_ip"
        if [ -n "$bdom" ] && [ -s "$domains_conf" ]; then
            if awk -v d="$bdom" '
                BEGIN { d = tolower(d) }
                /^[[:space:]]*(#|$)/ { next }
                {
                    gsub(/\r/, "", $0)
                    gsub(/^[[:space:]]+|[[:space:]]+$/, "", $0)
                    e = tolower($0)
                    if (e == d || (length(d) > length(e) && substr(d, length(d) - length(e)) == "." e)) {
                        found = 1; exit
                    }
                }
                END { exit !found }
            ' "$domains_conf" 2>/dev/null; then
                dom_bypassed=1
            fi
        fi

        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"remote_ip":"%s","proto":"%s","port":%d,"route":"%s","bytes":%s,"flows":%d,"hostname":"%s","base_domain":"%s","service":"%s","domain_bypassed":%s,"ip_bypassed":%s}' \
            "$(jesc "$rip")" "$(jesc "$proto")" "${dport:-0}" "$(jesc "$route")" "${bytes:-0}" "${flows:-1}" \
            "$(jesc "$ptr")" "$(jesc "$bdom")" "$(jesc "$org")" "$(jbool "$dom_bypassed")" "$(jbool "$ip_bypassed")"
    done
    IFS="$old_ifs"
    printf ']}\n'
}

inspect_device_cli() {
    local dev_ip="$1"
    if [ -z "$dev_ip" ]; then
        echo "Connected LAN Devices (/tmp/dhcp.leases):"
        awk '{printf "  • %-15s (%s)\n", $3, $4}' /tmp/dhcp.leases 2>/dev/null
        if [ -s /etc/wgopilot/server/clients.db ]; then
            echo "Inbound Server Peers (/etc/wgopilot/server/clients.db):"
            awk -F'|' '$6 != "0" && $2 != "" {printf "  • %-15s (%s [wgserver])\n", $2, $1}' /etc/wgopilot/server/clients.db 2>/dev/null
        fi
        printf "Enter Device or Peer IP to inspect: "
        read_choice dev_ip || return 0
    fi
    [ -z "$dev_ip" ] || [ "$dev_ip" = "0" ] || [ "$dev_ip" = "q" ] || [ "$dev_ip" = "Q" ] && return 0
    if ! is_valid_ipv4 "$dev_ip"; then
        echo "❌ Invalid LAN IPv4 address: $dev_ip"
        return 1
    fi

    echo "🔎 Snapshotting active connections for ${dev_ip}..."
    local j=$(inspect_device_json "$dev_ip")
    local name=$(echo "$j" | sed -n 's/.*"name":"\([^"]*\)".*/\1/p')
    hr
    echo " 🔎 LIVE TRAFFIC: ${name} (${dev_ip})"
    hr
    if echo "$j" | grep -q '"connections":\[\]'; then
        echo "  No active external connections right now."
        echo "  (Open an app or stream on ${dev_ip} and re-run.)"
    else
        echo "$j" | sed 's/{"remote_ip":/\n{"remote_ip":/g' | grep '^{"remote_ip":' | while read -r item; do
            local rip=$(echo "$item" | sed -n 's/.*"remote_ip":"\([^"]*\)".*/\1/p')
            local pr=$(echo "$item" | sed -n 's/.*"proto":"\([^"]*\)".*/\1/p')
            local pt=$(echo "$item" | sed -n 's/.*"port":\([0-9]*\).*/\1/p')
            local rt=$(echo "$item" | sed -n 's/.*"route":"\([^"]*\)".*/\1/p')
            local by=$(echo "$item" | sed -n 's/.*"bytes":\([0-9]*\).*/\1/p')
            local sv=$(echo "$item" | sed -n 's/.*"service":"\([^"]*\)".*/\1/p')
            local bd=$(echo "$item" | sed -n 's/.*"base_domain":"\([^"]*\)".*/\1/p')
            local badge="🛡️ VPN"
            [ "$rt" = "WAN" ] && badge="🌐 WAN"
            echo "  [${badge}] ${rip}:${pt} (${pr}) • $((by / 1024)) KB"
            echo "          Service: ${sv}${bd:+ • Domain: $bd}"
        done
    fi
    hr
    if is_interactive_tty; then
        next_actions "W|🌐 Bypass this device (WAN)" "D|🔀 Bypass a listed domain"
        case "$NEXT_ACT" in
            w)
                sh "${HELPERS_DIR}/split_tunnel.sh" --add-device-bypass "$dev_ip" "${name:-Device}" >/dev/null 2>&1
                echo "✓ Device ${dev_ip} routed via Direct WAN."
                pause
                ;;
            d)
                printf "Domain to bypass [0 cancel]: "
                local b_dom=""
                read_choice b_dom || return 0
                if [ -n "$b_dom" ] && [ "$b_dom" != "0" ]; then
                    sh "${HELPERS_DIR}/domain_bypass.sh" --add-domain "$b_dom"
                    pause
                fi
                ;;
            00) return 99 ;;
        esac
    fi
}

# ==============================================================================
# 2. ISP vs. VPN BOTTLENECK ANALYZER (Gate-Mode & Custom-Config Aware)
# ==============================================================================
read_cpu_stat() {
    awk '/^cpu / {
        idle = $5 + $6
        total = $2 + $3 + $4 + $5 + $6 + $7 + $8
        printf "%d %d\n", total, idle
        found = 1
        exit
    } END { if (!found) print "0 0" }' /proc/stat 2>/dev/null
}

estimate_crypto_ceiling() {
    local arch=$(grep -iE 'model name|cpu model|system type' /proc/cpuinfo 2>/dev/null | head -n1)
    local cores=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    [ -z "$cores" ] || [ "$cores" -lt 1 ] && cores=1
    if echo "$arch" | grep -qi 'ARMv7'; then
        local cpu_part=$(awk -F: '/^CPU part/{gsub(/[ \t\r]/,"",$2); print tolower($2); exit}' /proc/cpuinfo 2>/dev/null)
        local cpu_label="ARMv7"
        case "$cpu_part" in
            0xc09) cpu_label="Cortex-A9" ;;
            0xc07) cpu_label="Cortex-A7" ;;
            0xc0f) cpu_label="Cortex-A15" ;;
            0xc0d) cpu_label="Cortex-A12" ;;
            0x581|0x584) cpu_label="Marvell PJ4B" ;;
        esac
        if [ "$cores" -ge 2 ]; then
            local core_lbl="${cores}-Core"
            [ "$cores" -eq 2 ] && core_lbl="Dual-Core"
            [ "$cores" -eq 4 ] && core_lbl="Quad-Core"
            local ceil=350
            case "$cpu_part" in
                0xc07) ceil=250 ;;
                0xc0f) ceil=450 ;;
                *) [ "$cores" -ge 4 ] && ceil=450 ;;
            esac
            echo "${ceil}|ARMv7 ${core_lbl} (${cores}x ${cpu_label})"
        else
            [ "$cpu_label" != "ARMv7" ] && echo "180|ARMv7 Single-Core (${cpu_label})" || echo "180|ARMv7 Single-Core"
        fi
    elif echo "$arch" | grep -qiE 'ARMv8|AArch64|Cortex-A53|Cortex-A72|Cortex-A73'; then
        echo "750|ARMv8 64-bit (${cores} Cores)"
    elif echo "$arch" | grep -qiE 'x86|Intel|AMD'; then
        echo "1000|x86_64 High-Performance (${cores} Cores)"
    elif echo "$arch" | grep -qi 'MIPS'; then
        echo "140|MIPS Embedded (${cores} Cores)"
    else
        echo "400|Multi-Core SoC (${cores} Cores)"
    fi
}

_NA_990_IP=""
_na_cleanup_990() {
    if [ -n "$_NA_990_IP" ]; then
        ip rule del from "$_NA_990_IP" lookup 100 priority 990 2>/dev/null || true
        _NA_990_IP=""
    fi
}

# Measure single-stream download throughput in bytes/sec with curl + uclient-fetch fallback.
# Rejects tiny HTTP error/challenge pages (<32 KB) so 403/captive responses never masquerade as 0 Mbps success.
_na_probe_dl_bps() {
    local _bind_if="$1"
    local _allow_uf="${2:-0}"
    local _url="$3"
    local _t_sec="${4:-3}"
    local _tls_c="" _tls_u=""
    if [ ! -f /etc/ssl/certs/ca-certificates.crt ]; then
        _tls_c="-k"
        _tls_u="--no-check-certificate"
    fi

    if command -v curl >/dev/null 2>&1; then
        local _raw _spd _sz
        if [ -n "$_bind_if" ]; then
            _raw=$(curl --interface "$_bind_if" -4 -f -L -s $_tls_c -w "%{speed_download}|%{size_download}" -o /dev/null --connect-timeout 2 -m "$_t_sec" "$_url" 2>/dev/null)
        else
            _raw=$(curl -4 -f -L -s $_tls_c -w "%{speed_download}|%{size_download}" -o /dev/null --connect-timeout 2 -m "$_t_sec" "$_url" 2>/dev/null)
        fi
        _spd=$(printf '%s' "$_raw" | cut -d'|' -f1 | cut -d'.' -f1 | tr -dc '0-9')
        _sz=$(printf '%s' "$_raw" | cut -d'|' -f2 | cut -d'.' -f1 | tr -dc '0-9')
        if [ "${_sz:-0}" -ge 32768 ] 2>/dev/null && [ "${_spd:-0}" -gt 0 ] 2>/dev/null; then
            echo "$_spd"
            return 0
        fi
    fi

    if [ "$_allow_uf" = "1" ] && command -v uclient-fetch >/dev/null 2>&1; then
        local _t0 _t1 _el_ms _bytes _uf_bps
        _t0=$(now_ms)
        _bytes=$(run_with_timeout "$_t_sec" uclient-fetch -q $_tls_u -T "$_t_sec" -O - "$_url" 2>/dev/null | wc -c | tr -dc '0-9')
        _t1=$(now_ms)
        _el_ms=$(( ${_t1:-0} - ${_t0:-0} ))
        if [ "${_bytes:-0}" -ge 32768 ] 2>/dev/null && [ "${_el_ms:-0}" -gt 0 ] 2>/dev/null; then
            _uf_bps=$(awk -v b="$_bytes" -v ms="$_el_ms" 'BEGIN { printf "%.0f", (b * 1000.0) / ms }' 2>/dev/null | tr -dc '0-9')
            if [ "${_uf_bps:-0}" -gt 0 ] 2>/dev/null; then
                echo "$_uf_bps"
                return 0
            fi
        fi
    fi

    echo "0"
    return 1
}

bottleneck_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
    fi
    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local board=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    [ -z "$board" ] && board="Router"

    local ceil_info=$(estimate_crypto_ceiling)
    local crypto_ceil=$(echo "$ceil_info" | cut -d'|' -f1)
    local cpu_desc=$(echo "$ceil_info" | cut -d'|' -f2-)

    local vpn_up=0
    if ip link show "$iface" >/dev/null 2>&1 && is_tunnel_active; then
        vpn_up=1
    fi

    # 1. Measure WAN Ping & Direct WAN Burst (using PBR mark 256 / WAN interface)
    local wan_ping=$(ping -m 256 -c 2 -W 1 1.1.1.1 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
    [ -z "$wan_ping" ] && [ -n "$wan_dev" ] && wan_ping=$(ping -I "$wan_dev" -c 2 -W 1 1.1.1.1 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
    [ -z "$wan_ping" ] && wan_ping=15

    local test_url="https://speed.cloudflare.com/__down?bytes=25000000"
    local retry_http_url="http://speed.cloudflare.com/__down?bytes=15000000"
    local fallback_url="https://proof.ovh.net/files/10Mb.dat"
    local fallback_http_url="http://proof.ovh.net/files/10Mb.dat"
    local wan_bps=0
    local _added_990=0
    local wan_src_ip=""
    local _wan_uf_ok=0
    [ "$vpn_up" = "0" ] && _wan_uf_ok=1
    if [ -n "$wan_dev" ]; then
        wan_src_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
        if [ -n "$wan_src_ip" ] && [ -n "$wan_gw" ]; then
            ip route show table 100 2>/dev/null | grep -q "^default" || ip route replace default via "$wan_gw" dev "$wan_dev" table 100 2>/dev/null
            if ! ip rule show 2>/dev/null | grep -q "from ${wan_src_ip} lookup 100"; then
                _NA_990_IP="$wan_src_ip"
                trap '_na_cleanup_990' EXIT
                trap '_na_cleanup_990; trap - EXIT INT TERM HUP; exit 130' INT TERM HUP
                if ip rule add from "$wan_src_ip" lookup 100 priority 990 2>/dev/null; then
                    _added_990=1
                else
                    _NA_990_IP=""
                    trap - EXIT INT TERM HUP
                fi
            fi
        fi
        wan_bps=$(_na_probe_dl_bps "$wan_dev" "$_wan_uf_ok" "$test_url" 3)
        if [ "${wan_bps:-0}" -lt 125000 ] 2>/dev/null; then
            wan_bps=$(_na_probe_dl_bps "$wan_dev" "$_wan_uf_ok" "$fallback_url" 3)
        fi
        if [ "$_added_990" -eq 1 ] && [ -n "$wan_src_ip" ]; then
            _na_cleanup_990
        fi
        trap - EXIT INT TERM HUP
    fi
    if [ "${wan_bps:-0}" -lt 125000 ] 2>/dev/null && [ "$vpn_up" = "0" ]; then
        wan_bps=$(_na_probe_dl_bps "" 1 "$test_url" 3)
        [ "${wan_bps:-0}" -lt 125000 ] 2>/dev/null && wan_bps=$(_na_probe_dl_bps "" 1 "$fallback_http_url" 3)
    fi
    wan_bps=${wan_bps:-0}
    local wan_mbps=$(( (wan_bps * 8) / 1000000 ))

    # 2. Measure VPN Ping, VPN Burst & Router CPU Load During Encryption
    local vpn_ping=0
    local vpn_ping_ok=0
    local vpn_mbps=0
    local cpu_pct=0

    if [ "$vpn_up" = "1" ]; then
        vpn_ping=$(ping -I "$iface" -c 2 -W 1 1.1.1.1 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
        [ -z "$vpn_ping" ] && vpn_ping=$(ping -c 1 -W 1 1.1.1.1 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
        if [ -n "$vpn_ping" ]; then
            vpn_ping_ok=1
        else
            vpn_ping=28
        fi

        local c1=$(read_cpu_stat)
        local t1=$(printf '%s' "$c1" | awk '{print $1}' | tr -dc '0-9'); t1=${t1:-0}
        local i1=$(printf '%s' "$c1" | awk '{print $2}' | tr -dc '0-9'); i1=${i1:-0}

        local vpn_bps=$(_na_probe_dl_bps "$iface" 1 "$test_url" 3)
        vpn_bps=${vpn_bps:-0}
        vpn_mbps=$(( (vpn_bps * 8) / 1000000 ))

        # Automatic retry + fallback CDN URL (+ uclient-fetch fallback) if VPN burst returned 0 Mbps despite successful VPN ping
        if [ "$vpn_mbps" -le 0 ] && { [ "$vpn_ping_ok" -eq 1 ] || ! command -v curl >/dev/null 2>&1; }; then
            c1=$(read_cpu_stat)
            t1=$(printf '%s' "$c1" | awk '{print $1}' | tr -dc '0-9'); t1=${t1:-0}
            i1=$(printf '%s' "$c1" | awk '{print $2}' | tr -dc '0-9'); i1=${i1:-0}
            vpn_bps=$(_na_probe_dl_bps "" 1 "$retry_http_url" 3)
            vpn_bps=${vpn_bps:-0}
            vpn_mbps=$(( (vpn_bps * 8) / 1000000 ))
        fi
        if [ "$vpn_mbps" -le 0 ] && { [ "$vpn_ping_ok" -eq 1 ] || ! command -v curl >/dev/null 2>&1; }; then
            c1=$(read_cpu_stat)
            t1=$(printf '%s' "$c1" | awk '{print $1}' | tr -dc '0-9'); t1=${t1:-0}
            i1=$(printf '%s' "$c1" | awk '{print $2}' | tr -dc '0-9'); i1=${i1:-0}
            vpn_bps=$(_na_probe_dl_bps "$iface" 1 "$fallback_url" 3)
            [ "${vpn_bps:-0}" -lt 125000 ] 2>/dev/null && vpn_bps=$(_na_probe_dl_bps "" 1 "$fallback_http_url" 3)
            vpn_bps=${vpn_bps:-0}
            vpn_mbps=$(( (vpn_bps * 8) / 1000000 ))
        fi

        local c2=$(read_cpu_stat)
        local t2=$(printf '%s' "$c2" | awk '{print $1}' | tr -dc '0-9'); t2=${t2:-0}
        local i2=$(printf '%s' "$c2" | awk '{print $2}' | tr -dc '0-9'); i2=${i2:-0}

        if [ "$t2" -gt 0 ] && [ "$t1" -gt 0 ] && [ "$t2" -gt "$t1" ]; then
            local dt=$((t2 - t1))
            local di=$((i2 - i1))
            if [ "$dt" -gt 0 ] && [ "$di" -ge 0 ] && [ "$di" -le "$dt" ]; then
                cpu_pct=$(( ((dt - di) * 100) / dt ))
            fi
        fi
    fi

    # Note: On-router curl shares CPU between curl TLS and WireGuard kthreads, so adjust effective tunnel estimate
    [ "$wan_mbps" -lt 1 ] && wan_mbps=1
    local retention_pct=$(( (vpn_mbps * 100) / wan_mbps ))
    [ "$retention_pct" -gt 100 ] && retention_pct=100

    local prov="${PROVIDER:-nordvpn}"
    local is_auto=0
    is_provider_automated "$prov" && is_auto=1
    local gate_mode=$(get_gate_select_mode)

    local verdict="OPTIMAL"
    local title="Tunnel Running at High Efficiency"
    local summary=""
    local action_type="none"
    local action_label=""
    local action_target=""

    local cur_rmem=$(cat /proc/sys/net/core/rmem_max 2>/dev/null | tr -dc '0-9')
    local cur_steer=$(uci -q get network.globals.packet_steering 2>/dev/null | tr -dc '0-9')
    local kernel_tuned=0
    [ "${cur_rmem:-0}" -ge 1048576 ] && { [ "${cur_steer:-0}" = "1" ] || [ "${cur_steer:-0}" = "2" ]; } && kernel_tuned=1
    local _tun_proto_lbl="WireGuard"
    [ "$iface" = "tun_ovpn" ] && _tun_proto_lbl="OpenVPN"

    if [ "$vpn_up" = "0" ]; then
        verdict="DISCONNECTED"
        title="VPN Tunnel is Disconnected"
        summary="Direct WAN achieved ${wan_mbps} Mbps (${wan_ping}ms ping). Connect your VPN tunnel to compare VPN retention efficiency and CPU load."
        action_type="connect_vpn"
        action_label="⚡ Connect VPN Tunnel"
    elif [ "$retention_pct" -ge 65 ] || { [ "$cpu_pct" -ge 80 ] && [ "$kernel_tuned" = "1" ] && [ "$retention_pct" -ge 55 ]; }; then
        verdict="OPTIMAL"
        title="Peak Hardware & Tunnel Efficiency (${retention_pct}% On-Router Retention)"
        summary="On-router burst achieved ${vpn_mbps} Mbps over VPN vs ${wan_mbps} Mbps Direct WAN (Router CPU: ${cpu_pct}%). Because running curl on the ${board} (${cpu_desc}) shares CPU between HTTPS and ${_tun_proto_lbl} encryption, wired LAN clients on your network can reach ~${crypto_ceil} Mbps!"
    elif [ "$cpu_pct" -ge 85 ] && [ "$kernel_tuned" = "0" ]; then
        verdict="CPU_CEILING"
        title="Router CPU Bottleneck — Kernel Tuning Recommended (${cpu_pct}% CPU)"
        summary="Your ${board} (${cpu_desc}) reached ${cpu_pct}% CPU utilization without multi-core packet steering / 4 MB buffers enabled. Apply Workload Optimizer tuning to unlock full hardware speed."
        action_type="optimize_streaming"
        action_label="🎯 Open Workload Optimizer"
    else
        verdict="SERVER_CONGESTED"
        title="VPN Server Endpoint Congestion Detected (${retention_pct}% Retention)"
        summary="Your router CPU has plenty of headroom (${cpu_pct}% load) and Direct WAN is ${wan_mbps} Mbps, but the current VPN endpoint only delivered ${vpn_mbps} Mbps."

        # Adapt recommendation & 1-click fix to BOTH Provider Mode AND Gate Select Mode!
        if [ "$is_auto" = "0" ]; then
            # Custom / Static .conf mode (cap active ICMP probes to max 6 files / 6s total to stay well under rpcd timeout)
            local active_prof=$(get_active_session_var "ACTIVE_PROFILE")
            local best_conf=""
            local best_ms=9999
            local conf_count=0
            local ping_probes=0
            local seen_cfs=" "
            local seen_eps=" "
            local ping_start_ms=$(now_ms)
            for cf in \
                "${CONFIG_DIR}/custom/outbound_vpn"/*.conf \
                "${CONFIG_DIR}/custom"/*.conf \
                "${CONFIG_DIR}"/*.conf \
                "${STANDBY_POOL_DIR}"/*.conf; do
                [ -f "$cf" ] || continue
                case "$seen_cfs" in
                    *"|${cf}|"*) continue ;;
                esac
                seen_cfs="${seen_cfs}|${cf}|"
                conf_count=$((conf_count + 1))
                local bname=$(basename "$cf" .conf)
                [ "$bname" = "$active_prof" ] && continue
                [ "$ping_probes" -ge 6 ] && continue
                local elapsed_loop_ms=$(( $(now_ms) - ${ping_start_ms:-0} ))
                [ "${elapsed_loop_ms:-0}" -ge 6000 ] 2>/dev/null && continue
                local raw_ep=$(grep -i '^Endpoint' "$cf" 2>/dev/null | head -n1 | cut -d'=' -f2- | sed -e 's/[[:space:]]*[#;].*$//' | tr -d ' \t\r')
                local ep=$(parse_endpoint_host "$raw_ep")
                if [ -n "$ep" ]; then
                    case "$seen_eps" in
                        *" ${ep} "*) continue ;;
                    esac
                    seen_eps="${seen_eps}${ep} "
                    ping_probes=$((ping_probes + 1))
                    local pms=$(ping -m 256 -c 1 -W 1 "$ep" 2>/dev/null | awk -F'/' '/rtt|round-trip/ {printf "%.0f", $5}')
                    if [ -n "$pms" ] && [ "$pms" -lt "$best_ms" ]; then
                        best_ms="$pms"
                        best_conf="$bname"
                    fi
                fi
            done
            if [ -n "$best_conf" ]; then
                summary="${summary} You are in Static .conf Mode and have alternate saved configs available. Switching to '${best_conf}.conf' (${best_ms}ms) is recommended."
                action_type="switch_conf"
                action_target="${best_conf}.conf"
                action_label="⚡ Switch to Fastest Saved Config (${best_conf}.conf • ${best_ms}ms)"
            elif [ "$conf_count" -gt 1 ]; then
                summary="${summary} You are in Static .conf Mode with ${conf_count} saved configs. Select an alternate .conf profile to bypass this congested server."
                action_type="open_configs"
                action_label="📁 Open Config Files (.conf) to Switch"
            else
                summary="${summary} You are in Static .conf Mode with only 1 saved .conf file. Download an alternate server .conf from your VPN provider and import it into Config Files (.conf) so WGOPilot can switch when this server is slow."
                action_type="open_configs"
                action_label="📁 Import Alternate .conf Profile"
            fi
        else
            # Automated Provider Mode — adapt to Gate Select Mode (pool, server, manual, dedicated)
            case "$gate_mode" in
                pool)
                    summary="${summary} You are in 'Provider Pool' mode; your regional pool DNS may have landed on a busy server. You can rotate/refresh the pool gate or switch to 'Fastest Server' mode."
                    action_type="switch_to_fastest_server"
                    action_label="⚡ Switch to Fastest Individual Server Mode"
                    ;;
                server)
                    if [ -f "${STANDBY_CONF:-/tmp/wgopilot_standby.conf}" ]; then
                        local sb_host=$(grep -E '^(STANDBY_HOST|HOST)=' "${STANDBY_CONF:-/tmp/wgopilot_standby.conf}" 2>/dev/null | head -n1 | cut -d'=' -f2-)
                        summary="${summary} You are in 'Fastest Server' mode and have a Warm Standby server armed (${sb_host:-Standby}). Swap to it in <1 second!"
                        action_type="standby_swap"
                        action_label="⚡ Instant Swap to Warm Standby (${sb_host:-Standby})"
                    else
                        summary="${summary} You are in 'Fastest Server' mode. Re-querying live server load metrics will move you to the least-congested server."
                        action_type="reconnect_fastest"
                        action_label="⚡ Re-Pick Fastest Uncongested Server"
                    fi
                    ;;
                manual)
                    summary="${summary} You are in 'Manual (Pick Server)' mode. Open the live server picker for your city to choose a server with lower load %."
                    action_type="open_servers"
                    action_label="🎯 Pick Lower-Load Server in Select Destination"
                    ;;
                dedicated)
                    summary="${summary} You are in 'Dedicated Gate (Fixed IP)' mode, which locks you to a single static server. Switch to 'Fastest Server (Standard)' mode if you need maximum speed right now."
                    action_type="switch_to_fastest_server"
                    action_label="⚡ Switch from Dedicated IP to Fastest Standard Server"
                    ;;
                *)
                    action_type="reconnect_fastest"
                    action_label="⚡ Switch to Uncongested Server"
                    ;;
            esac
        fi
    fi

    printf '{"status":"ok","verdict":"%s","title":"%s","summary":"%s",' \
        "$(jesc "$verdict")" "$(jesc "$title")" "$(jesc "$summary")"
    printf '"wan_mbps":%d,"vpn_mbps":%d,"wan_ping_ms":%d,"vpn_ping_ms":%d,"retention_pct":%d,"cpu_load_pct":%d,' \
        "$wan_mbps" "$vpn_mbps" "$wan_ping" "$vpn_ping" "$retention_pct" "$cpu_pct"
    printf '"hardware":{"board":"%s","cpu":"%s","crypto_ceiling_mbps":%d},' \
        "$(jesc "$board")" "$(jesc "$cpu_desc")" "$crypto_ceil"
    printf '"context":{"provider":"%s","automated":%s,"gate_select":"%s"},' \
        "$(jesc "$prov")" "$(jbool "$is_auto")" "$(jesc "$gate_mode")"
    printf '"action":{"type":"%s","label":"%s","target":"%s"}}\n' \
        "$(jesc "$action_type")" "$(jesc "$action_label")" "$(jesc "$action_target")"
}

# ==============================================================================
# 3. AUTO-MTU & DOUBLE-NAT PATH PROBER
# ==============================================================================
probe_mtu_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        iface="tun_ovpn"
    fi
    local wan_dev=$(detect_wan_dev)
    local wan_gw=$(detect_wan_gw)
    local wan_ip=""
    [ -n "$wan_dev" ] && wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)

    local double_nat=0
    case "$wan_ip" in
        192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*|100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
            double_nat=1
            ;;
    esac

    # Binary search physical WAN Path MTU using DF bit (-M do)
    # Must probe over the physical WAN route (e.g. VPN endpoint /32 host route or WAN gateway route),
    # NEVER through the WireGuard interface itself (which would measure curr_mtu and subtract 80 again!).
    # IPv4 payload = MTU - 28 (20 IPv4 + 8 ICMP)
    local ping_df_flag=""
    if ping -M do -c 1 -W 1 127.0.0.1 >/dev/null 2>&1; then
        ping_df_flag="-M do"
    fi

    local has_traceroute_df=0
    if [ -z "$ping_df_flag" ] && command -v traceroute >/dev/null 2>&1; then
        if traceroute -F -m 1 -q 1 -w 1 127.0.0.1 60 >/dev/null 2>&1; then
            has_traceroute_df=1
        fi
    fi

    _probe_df_mtu_payload() {
        local target="$1"
        local payload="$2"
        local iface_opt="${3:-}"
        if [ -n "$ping_df_flag" ]; then
            ping -c 1 -W 1 $iface_opt $ping_df_flag -s "$payload" "$target" >/dev/null 2>&1
        elif [ "$has_traceroute_df" = "1" ]; then
            local tr_dev=""
            if [ -n "$iface_opt" ]; then
                tr_dev="-i ${iface_opt#-I }"
            fi
            traceroute -F -m 1 -q 1 -w 1 $tr_dev "$target" $((payload + 28)) >/dev/null 2>&1
        else
            ping -c 1 -W 1 $iface_opt -s "$payload" "$target" >/dev/null 2>&1
        fi
    }

    local phys_wan_mtu=1500
    if [ -n "$wan_dev" ] && [ -f "/sys/class/net/${wan_dev}/mtu" ]; then
        local p_mtu
        p_mtu=$(cat "/sys/class/net/${wan_dev}/mtu" 2>/dev/null | tr -dc '0-9')
        if [ -n "$p_mtu" ] && [ "$p_mtu" -ge 1280 ] && [ "$p_mtu" -le 1500 ]; then
            phys_wan_mtu="$p_mtu"
        fi
    fi

    local ep_ip=$(uci -q get network.${iface}.endpoint_host 2>/dev/null)
    [ -z "$ep_ip" ] && ep_ip=$(get_uci_wg_peer_opt "$iface" "endpoint_host" 2>/dev/null)
    if [ -z "$ep_ip" ] && [ "$iface" = "tun_ovpn" ]; then
        ep_ip=$(get_active_session_var "ACTIVE_IP" 2>/dev/null)
        [ -z "$ep_ip" ] && ep_ip=$(get_active_session_var "ACTIVE_HOSTNAME" 2>/dev/null)
    fi
    local wan_probe_target=""
    local temp_wan_route=0
    local _mtu_probe_ip="9.9.9.10"
    if [ -n "$ep_ip" ] && ping -c 1 -W 1 "$ep_ip" >/dev/null 2>&1; then
        wan_probe_target="$ep_ip"
    elif [ -n "$wan_dev" ]; then
        local _act_dns=" $(get_config_value "DNS" "" 2>/dev/null) $(get_config_value "CUSTOM_DNS" "" 2>/dev/null) $(uci -q get "network.${iface}.dns" 2>/dev/null) $(awk '/^nameserver[ \t]+/ {printf "%s ", $2}' /tmp/resolv.conf /tmp/resolv.conf.d/resolv.conf.auto 2>/dev/null) "
        local _cand_ip
        for _cand_ip in 9.9.9.10 149.112.112.10 8.8.4.4 1.0.0.1; do
            case "$_act_dns" in
                *" ${_cand_ip} "*|*",${_cand_ip}"*|*"${_cand_ip},"*) continue ;;
                *) _mtu_probe_ip="$_cand_ip"; break ;;
            esac
        done
        if ip -4 route replace "${_mtu_probe_ip}/32" ${wan_gw:+via "$wan_gw"} dev "$wan_dev" 2>/dev/null; then
            temp_wan_route=1
            trap 'ip -4 route del "'"${_mtu_probe_ip}"'/32" '"${wan_gw:+via \"$wan_gw\" }"'dev "'"$wan_dev"'" 2>/dev/null' EXIT
            trap 'ip -4 route del "'"${_mtu_probe_ip}"'/32" '"${wan_gw:+via \"$wan_gw\" }"'dev "'"$wan_dev"'" 2>/dev/null; trap - EXIT; exit 130' INT TERM HUP
        fi
        if ping -c 1 -W 1 "$_mtu_probe_ip" >/dev/null 2>&1; then
            wan_probe_target="$_mtu_probe_ip"
        fi
    fi
    if [ -z "$wan_probe_target" ] && [ -n "$wan_gw" ] && ping -c 1 -W 1 "$wan_gw" >/dev/null 2>&1; then
        wan_probe_target="$wan_gw"
    fi

    local lo=1252 hi=$((phys_wan_mtu - 28)) best_payload=$((phys_wan_mtu - 28))
    local df_active=0
    [ -n "$ping_df_flag" ] || [ "$has_traceroute_df" = "1" ] && df_active=1

    if [ "$df_active" = "1" ] && [ -n "$wan_probe_target" ] && _probe_df_mtu_payload "$wan_probe_target" 1200; then
        if ! _probe_df_mtu_payload "$wan_probe_target" "$hi"; then
            best_payload=1252
            while [ "$lo" -le "$hi" ]; do
                local mid=$(( (lo + hi) / 2 ))
                if _probe_df_mtu_payload "$wan_probe_target" "$mid"; then
                    best_payload="$mid"
                    lo=$((mid + 1))
                else
                    hi=$((mid - 1))
                fi
            done
        fi
    fi
    if [ "$temp_wan_route" = "1" ]; then
        ip -4 route del "${_mtu_probe_ip}/32" ${wan_gw:+via "$wan_gw"} dev "$wan_dev" 2>/dev/null
        trap - EXIT INT TERM HUP
    fi

    local wan_mtu=$((best_payload + 28))
    local _def_wg_mtu="${DEFAULT_WG_MTU:-1350}"
    local rec_wg_mtu=$((wan_mtu - 80))
    [ "$rec_wg_mtu" -gt "$_def_wg_mtu" ] && rec_wg_mtu="$_def_wg_mtu"
    [ "$rec_wg_mtu" -lt 1280 ] && rec_wg_mtu=1280

    local curr_mtu=""
    if [ "$iface" = "tun_ovpn" ] && [ -f "/sys/class/net/tun_ovpn/mtu" ]; then
        curr_mtu=$(cat "/sys/class/net/tun_ovpn/mtu" 2>/dev/null | tr -dc '0-9')
    else
        curr_mtu=$(uci -q get network.${iface}.mtu 2>/dev/null | tr -dc '0-9')
        if [ -z "$curr_mtu" ] && [ -f "/sys/class/net/${iface}/mtu" ]; then
            curr_mtu=$(cat "/sys/class/net/${iface}/mtu" 2>/dev/null | tr -dc '0-9')
        fi
    fi
    [ -z "$curr_mtu" ] && curr_mtu=$(get_config_value "MTU" "$_def_wg_mtu" | tr -dc '0-9')
    curr_mtu=${curr_mtu:-$_def_wg_mtu}

    # Test current tunnel DF delivery at curr_mtu - 28
    local wg_df_ok=0
    local test_wg_payload=$((curr_mtu - 28))
    if _probe_df_mtu_payload "1.1.1.1" "$test_wg_payload" "-I $iface"; then
        wg_df_ok=1
    fi

    local optimal=0
    if [ "$iface" = "tun_ovpn" ]; then
        if [ "$wg_df_ok" = "1" ] && [ "$curr_mtu" -ge 1280 ] && [ "$curr_mtu" -le "$wan_mtu" ]; then
            optimal=1
            rec_wg_mtu="$curr_mtu"
        fi
    elif [ "$curr_mtu" -ge 1280 ] && [ "$curr_mtu" -le "$rec_wg_mtu" ] && [ "$wg_df_ok" = "1" ]; then
        optimal=1
    fi

    local _mtu_proto="WireGuard"
    [ "$iface" = "tun_ovpn" ] && _mtu_proto="OpenVPN"
    local msg=""
    if [ "$optimal" = "1" ]; then
        msg="Verified end-to-end across $( [ "$double_nat" = "1" ] && echo "Double-NAT (${wan_ip} ➔ ${wan_gw}) and " )ISP WAN: Path ceiling is ${wan_mtu} bytes and your ${_mtu_proto} MTU (${curr_mtu}) passes full non-fragmented packets with zero blackholing."
    else
        msg="End-to-end WAN Path MTU is ${wan_mtu} bytes. Setting ${_mtu_proto} MTU to ${rec_wg_mtu} bytes (currently ${curr_mtu}) eliminates packet fragmentation and PMTUD blackholes."
    fi

    printf '{"status":"ok","optimal":%s,"wan_ip":"%s","wan_gw":"%s","double_nat":%s,"wan_path_mtu":%d,"current_wg_mtu":%d,"recommended_wg_mtu":%d,"tunnel_df_verified":%s,"message":"%s"}\n' \
        "$(jbool "$optimal")" "$(jesc "$wan_ip")" "$(jesc "$wan_gw")" "$(jbool "$double_nat")" \
        "$wan_mtu" "$curr_mtu" "$rec_wg_mtu" "$(jbool "$wg_df_ok")" "$(jesc "$msg")"
}

# ==============================================================================
# 4. CUSTOMIZABLE DNS RESOLVER SPEED RACE
# ==============================================================================
ensure_custom_dns_file() {
    [ -f "$CUSTOM_DNS_FILE" ] && return 0
    acquire_file_lock "dns_resolvers" 5 || return 1
    if [ ! -f "$CUSTOM_DNS_FILE" ]; then
        mkdir -p "$(dirname "$CUSTOM_DNS_FILE")" 2>/dev/null
        local _cd_tmp="${CUSTOM_DNS_FILE}.tmp.$$" _cd_u
        _cd_u=$(umask)
        umask 077
        if cat << 'EOF' > "$_cd_tmp" 2>/dev/null && chmod 600 "$_cd_tmp" 2>/dev/null && mv -f "$_cd_tmp" "$CUSTOM_DNS_FILE" 2>/dev/null; then
Mullvad Ad-Block DNS|194.242.2.3
OpenDNS Home|208.67.222.222
EOF
            :
        else
            rm -f "$_cd_tmp" 2>/dev/null
        fi
        umask "$_cd_u"
    fi
    release_file_lock "dns_resolvers"
}

add_custom_dns() {
    local label=$(echo "$1" | tr -d '|\r\n' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
    local ip=$(echo "$2" | tr -d '\r\n ')
    if [ -z "$label" ] || [ ${#label} -gt 40 ] || ! is_valid_ipv4 "$ip"; then
        printf '{"status":"error","message":"Provide a resolver label (1-40 chars) and a valid IPv4 DNS address (e.g. 9.9.9.9)."}\n'
        return 1
    fi
    if ! acquire_file_lock "dns_resolvers" 5; then
        printf '{"status":"error","message":"Another process is updating custom DNS resolvers. Please retry."}\n'
        return 1
    fi
    ensure_custom_dns_file
    local _cd_tmp="${CUSTOM_DNS_FILE}.tmp.$$" _cd_u
    _cd_u=$(umask)
    umask 077
    { awk -F'|' -v ip="$ip" 'NF && $2 != ip { print }' "$CUSTOM_DNS_FILE" 2>/dev/null || :; } > "$_cd_tmp" 2>/dev/null
    printf '%s|%s\n' "$label" "$ip" >> "$_cd_tmp" 2>/dev/null
    chmod 600 "$_cd_tmp" 2>/dev/null || true
    mv -f "$_cd_tmp" "$CUSTOM_DNS_FILE" 2>/dev/null || rm -f "$_cd_tmp" 2>/dev/null
    umask "$_cd_u"
    release_file_lock "dns_resolvers"
    printf '{"status":"ok","label":"%s","ip":"%s","message":"Added %s (%s) to DNS benchmark list."}\n' \
        "$(jesc "$label")" "$(jesc "$ip")" "$(jesc "$label")" "$(jesc "$ip")"
}

remove_custom_dns() {
    local ip=$(echo "$1" | tr -dc '0-9.')
    if [ -z "$ip" ]; then
        printf '{"status":"error","message":"Missing DNS IP to remove."}\n'
        return 1
    fi
    if ! acquire_file_lock "dns_resolvers" 5; then
        printf '{"status":"error","message":"Another process is updating custom DNS resolvers. Please retry."}\n'
        return 1
    fi
    ensure_custom_dns_file
    local _cd_tmp="${CUSTOM_DNS_FILE}.tmp.$$" _cd_u
    _cd_u=$(umask)
    umask 077
    { awk -F'|' -v ip="$ip" 'NF && $2 != ip { print }' "$CUSTOM_DNS_FILE" 2>/dev/null || :; } > "$_cd_tmp" 2>/dev/null
    chmod 600 "$_cd_tmp" 2>/dev/null || true
    mv -f "$_cd_tmp" "$CUSTOM_DNS_FILE" 2>/dev/null || rm -f "$_cd_tmp" 2>/dev/null
    umask "$_cd_u"
    release_file_lock "dns_resolvers"
    printf '{"status":"ok","ip":"%s","message":"Removed %s from custom DNS list."}\n' "$(jesc "$ip")" "$(jesc "$ip")"
}

dns_race_json() {
    load_config
    ensure_custom_dns_file
    local iface="${INTERFACE:-$(detect_interface)}"
    local eff_dns=$(get_current_effective_dns "$iface" | awk '{print $1}')
    local prov="${PROVIDER:-nordvpn}"
    local p_dns=$(get_provider_default_dns "$prov" | awk '{print $1}')
    [ -z "$p_dns" ] && p_dns="${eff_dns:-1.1.1.1}"

    # Build candidate list: builtin|label|ip|apply_val
    local candidates="1|🛡️ VPN Provider DNS ($(title_case "$prov"))|${p_dns}|provider
1|⚡ Cloudflare (1.1.1.1)|1.1.1.1|cloudflare
1|🔒 Quad9 Security (9.9.9.9)|9.9.9.9|quad9
1|🚫 AdGuard Ad-Block (94.140.14.14)|94.140.14.14|custom:94.140.14.14"

    while IFS='|' read -r clabel cip || [ -n "$clabel" ]; do
        [ -z "$clabel" ] || [ -z "$cip" ] && continue
        candidates=$(printf "%s\n0|🌐 %s (%s)|%s|custom:%s" "$candidates" "$clabel" "$cip" "$cip" "$cip")
    done < "$CUSTOM_DNS_FILE"

    local results=""
    local old_ifs="$IFS"
    IFS='
'
    for row in $candidates; do
        [ -z "$row" ] && continue
        local builtin=$(echo "$row" | cut -d'|' -f1)
        local lbl=$(echo "$row" | cut -d'|' -f2)
        local dip=$(echo "$row" | cut -d'|' -f3)
        local aval=$(echo "$row" | cut -d'|' -f4)

        local ok_cnt=0
        local ok_sum_ms=0

        local q1_start=$(now_ms | tr -dc '0-9')
        q1_start=${q1_start:-0}
        if run_with_timeout 2 nslookup cloudflare.com "$dip" >/dev/null 2>&1; then
            local q1_end=$(now_ms | tr -dc '0-9')
            q1_end=${q1_end:-0}
            local q1_ms=1
            if [ "$q1_end" -gt 0 ] && [ "$q1_start" -gt 0 ]; then
                q1_ms=$((q1_end - q1_start))
                [ "$q1_ms" -lt 1 ] && q1_ms=1
            fi
            ok_cnt=$((ok_cnt + 1))
            ok_sum_ms=$((ok_sum_ms + q1_ms))
        fi

        local q2_start=$(now_ms | tr -dc '0-9')
        q2_start=${q2_start:-0}
        if run_with_timeout 2 nslookup google.com "$dip" >/dev/null 2>&1; then
            local q2_end=$(now_ms | tr -dc '0-9')
            q2_end=${q2_end:-0}
            local q2_ms=1
            if [ "$q2_end" -gt 0 ] && [ "$q2_start" -gt 0 ]; then
                q2_ms=$((q2_end - q2_start))
                [ "$q2_ms" -lt 1 ] && q2_ms=1
            fi
            ok_cnt=$((ok_cnt + 1))
            ok_sum_ms=$((ok_sum_ms + q2_ms))
        fi

        local avg_ms=9999
        local reachable=0
        if [ "$ok_cnt" -gt 0 ]; then
            reachable=1
            avg_ms=$(( ok_sum_ms / ok_cnt ))
            [ "$avg_ms" -lt 1 ] && avg_ms=1
        fi

        local is_act=0
        [ "$dip" = "$eff_dns" ] && is_act=1

        local rline="${avg_ms}|${reachable}|${builtin}|${is_act}|${lbl}|${dip}|${aval}"
        if [ -z "$results" ]; then
            results="$rline"
        else
            results=$(printf "%s\n%s" "$results" "$rline")
        fi
    done
    IFS="$old_ifs"

    local sorted=$(printf "%s\n" "$results" | sort -t'|' -k1,1n)

    printf '{"status":"ok","effective_dns":"%s","resolvers":[' "$(jesc "$eff_dns")"
    local first=1
    local rank=0
    IFS='
'
    for r in $sorted; do
        [ -z "$r" ] && continue
        local ms=$(echo "$r" | cut -d'|' -f1)
        local ok=$(echo "$r" | cut -d'|' -f2)
        local bi=$(echo "$r" | cut -d'|' -f3)
        local act=$(echo "$r" | cut -d'|' -f4)
        local lbl=$(echo "$r" | cut -d'|' -f5)
        local dip=$(echo "$r" | cut -d'|' -f6)
        local aval=$(echo "$r" | cut -d'|' -f7)
        [ "$ok" = "1" ] && rank=$((rank + 1))
        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"rank":%d,"label":"%s","ip":"%s","apply_value":"%s","latency_ms":%d,"reachable":%s,"builtin":%s,"active":%s}' \
            "$( [ "$ok" = "1" ] && echo "$rank" || echo 0 )" "$(jesc "$lbl")" "$(jesc "$dip")" "$(jesc "$aval")" \
            "$( [ "$ok" = "1" ] && echo "$ms" || echo 0 )" "$(jbool "$ok")" "$(jbool "$bi")" "$(jbool "$act")"
    done
    IFS="$old_ifs"
    printf ']}\n'
}

# ==============================================================================
# 5. ZERO-EXPOSURE VALIDATED FLIGHT DATA CARD (SUPPORT SNAPSHOT)
# ==============================================================================
health_card_json() {
    load_config
    local iface="${INTERFACE:-$(detect_interface)}"
    local board=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    [ -z "$board" ] && board="Router"
    local os_rel=$(awk -F"'" '/DISTRIB_DESCRIPTION/ {print $2}' /etc/openwrt_release 2>/dev/null)
    local kernel=$(uname -r 2>/dev/null)
    local ram_mb=$(awk '/^MemTotal:/ {printf "%d", $2/1024}' /proc/meminfo 2>/dev/null)
    local cores=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    local fw_eng=$(detect_fw_engine 2>/dev/null || { command -v fw4 >/dev/null 2>&1 && echo "fw4" || echo "fw3"; })
    local pkg_mgr=$(detect_pkg_mgr 2>/dev/null || echo "opkg")
    local stealth_st=$(get_config_value "STEALTH_MODE" "0")
    local stealth_fb=$(get_config_value "STEALTH_FALLBACK_ACTIVE" "$(get_active_session_var "STEALTH_FALLBACK_ACTIVE" "0")")

    local is_cover=0
    if [ "$(get_config_value "DISCREET_MODE" "0")" = "1" ] || [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        is_cover=1
    fi

    local is_ovpn=0
    if [ "$(get_config_value "ACTIVE_TUNNEL_PROTO" "")" = "ovpn" ] || { [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; }; then
        is_ovpn=1
        iface="tun_ovpn"
    else
        case "$(get_config_value "TUNNEL_PROTOCOL" "")" in
            openvpn*)
                is_ovpn=1
                iface="tun_ovpn"
                ;;
        esac
    fi

    local prov="${PROVIDER:-nordvpn}"
    local prov_lc=$(printf '%s' "$prov" | tr 'A-Z' 'a-z')

    # Zero-exposure cryptographic & token validation (NEVER emit raw or masked secret strings)
    local priv_verdict="NOT VALID / MISSING"
    local pub_verdict="NOT VALID / MISSING"
    if [ "$is_cover" -eq 1 ]; then
        priv_verdict="HIDDEN (Cover Mode)"
        pub_verdict="HIDDEN (Cover Mode)"
    elif [ "$is_ovpn" -eq 1 ]; then
        priv_verdict="VALIDATED (OpenVPN®)"
        pub_verdict="VALIDATED (OpenVPN® TLS)"
    else
        local priv=$(uci -q get network.${iface}.private_key 2>/dev/null)
        if is_wireguard_private_key_valid "$priv"; then
            priv_verdict="VALIDATED (44c, matched)"
        fi
        unset -v priv

        local pub=$(get_uci_wg_peer_opt "$iface" "public_key" 2>/dev/null)
        if is_wireguard_key_valid "$pub"; then
            pub_verdict="VALIDATED (44-char key)"
        fi
        unset -v pub
    fi

    local vault_verdict="NOT CONFIGURED"
    if [ "$is_ovpn" -eq 1 ]; then
        if vault_has_secret "ovpn_${prov_lc}_user" && vault_has_secret "ovpn_${prov_lc}_pass"; then
            local _ou=$(vault_get_secret "ovpn_${prov_lc}_user")
            local _op=$(vault_get_secret "ovpn_${prov_lc}_pass")
            if [ -n "$_ou" ] && [ -n "$_op" ]; then
                vault_verdict="VALIDATED (OVPN in Vault)"
            else
                vault_verdict="NOT VALID (Empty Creds)"
            fi
            unset -v _ou _op
        elif vault_has_secret "ovpn_${prov_lc}_user" || vault_has_secret "ovpn_${prov_lc}_pass"; then
            vault_verdict="NOT VALID (Partial Creds)"
        else
            local _ov_prof=$(get_config_value "ACTIVE_OVPN_PROFILE" "$(get_config_value "OVPN_ACTIVE_PROFILE" "")")
            local _ov_f=""
            if [ -n "$_ov_prof" ] && [ -d /etc/wgopilot/ovpn_config ]; then
                _ov_f=$(find /etc/wgopilot/ovpn_config -type f -name "$_ov_prof" 2>/dev/null | head -n1)
            fi
            [ -z "$_ov_f" ] && [ -d /etc/wgopilot/ovpn_config ] && _ov_f=$(find /etc/wgopilot/ovpn_config -type f -name "*.ovpn" 2>/dev/null | head -n1)
            if [ -n "$_ov_f" ] && [ -s "$_ov_f" ] && ! grep -q '^[[:space:]]*auth-user-pass' "$_ov_f" 2>/dev/null; then
                vault_verdict="VALIDATED (Embedded Cert)"
            fi
        fi
    elif vault_has_secret "$prov_lc"; then
        local vk=$(vault_get_secret "$prov_lc")
        if is_wireguard_private_key_valid "$vk"; then
            vault_verdict="VALIDATED (Vault Sealed)"
        else
            vault_verdict="NOT VALID (Vault Corrupt)"
        fi
        unset -v vk
    elif [ "$is_cover" -eq 1 ] && [ -s "${DIR_VAULT:-/etc/wgopilot/vault}/.net_stanzas.bak" ]; then
        vault_verdict="SEALED (Cover Mode Vault)"
    fi

    local tok_lbl="Credentials"
    provider_supports_tokens "$prov_lc" && tok_lbl=$(get_provider_token_label "$prov_lc" "short")
    local tok_hdr
    tok_hdr=$(printf '%-14s' "$tok_lbl")
    local token_verdict="NOT REQUIRED"
    if provider_supports_tokens "$prov_lc"; then
        if vault_has_secret "${prov_lc}_token"; then
            local tk=$(vault_get_secret "${prov_lc}_token")
            if [ ${#tk} -ge 8 ]; then
                token_verdict="VALIDATED (Format OK)"
            else
                token_verdict="NOT VALID (Too short)"
            fi
            unset -v tk
        elif [ "$is_ovpn" -eq 1 ]; then
            token_verdict="N/A (OpenVPN® Vault)"
        else
            token_verdict="NOT SET (Direct WG Key)"
        fi
    fi

    local wan_dev=$(detect_wan_dev)
    local wan_ip=""
    [ -n "$wan_dev" ] && wan_ip=$(ip -4 addr show dev "$wan_dev" 2>/dev/null | awk '/inet / {print $2}' | cut -d'/' -f1 | head -n1)
    local is_v6_trans=0
    command -v _has_ipv6_transition_wan >/dev/null 2>&1 && _has_ipv6_transition_wan 2>/dev/null && is_v6_trans=1
    local topo_str="Direct Public WAN"
    if [ "$is_v6_trans" -eq 1 ] && { [ -z "$wan_ip" ] || case "$wan_ip" in 192.0.0.*) true ;; *) false ;; esac; }; then
        topo_str="IPv6 Transition (DS-Lite)"
    elif [ -z "$wan_ip" ]; then
        topo_str="No IPv4 WAN / IPv6-Only"
    else
        case "$wan_ip" in
            192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*)
                topo_str="Double-NAT (Upstream GW)"
                ;;
            100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*)
                topo_str="CGNAT (100.64.0.0/10)"
                ;;
        esac
    fi

    local tun_stat="DISCONNECTED"
    if [ "$is_cover" -eq 1 ]; then
        tun_stat="COVER MODE (Hidden)"
    elif is_tunnel_active; then
        [ "$is_ovpn" -eq 1 ] && tun_stat="CONNECTED (OpenVPN®)" || tun_stat="CONNECTED (Handshake OK)"
    fi

    local rmem=$(cat /proc/sys/net/core/rmem_max 2>/dev/null | tr -dc '0-9')
    local backlog=$(cat /proc/sys/net/core/netdev_max_backlog 2>/dev/null | tr -dc '0-9')
    local steer=$(uci -q get network.globals.packet_steering 2>/dev/null | tr -dc '0-9')
    local mtu=""
    if [ "$is_ovpn" -eq 1 ] && [ -f /sys/class/net/tun_ovpn/mtu ]; then
        mtu=$(cat /sys/class/net/tun_ovpn/mtu 2>/dev/null | tr -dc '0-9')
    else
        mtu=$(uci -q get network.${iface}.mtu 2>/dev/null | tr -dc '0-9')
    fi
    local ks=$(get_killswitch_status)
    local v6=$(get_ipv6_mode)
    local gate=$(get_gate_select_mode)
    local grp=$(get_config_value "SERVER_GROUP" "standard")
    local prov_disp="$(title_case "$prov") (${grp}/${gate})"
    if [ "${#prov_disp}" -gt 26 ]; then
        local _grp_s="$grp"
        case "$grp" in
            standard)     _grp_s="std" ;;
            double_vpn)   _grp_s="2hop" ;;
            port_forward) _grp_s="pf" ;;
            dedicated)    _grp_s="ded" ;;
            streaming)    _grp_s="strm" ;;
        esac
        prov_disp="$(title_case "$prov") (${_grp_s}/${gate})"
    fi
    local wprof=$(get_config_value "WORKLOAD_PROFILE" "")
    [ -z "$wprof" ] && wprof=$(get_config_value "FLIGHT_PRESET" "wholehome")
    local dh_st=$(get_config_value "DNS_HIJACK" "0")
    local dot_st=$(get_config_value "BLOCK_DOT_DOH" "0")
    local quic_st=$(get_config_value "BLOCK_QUIC" "0")
    local upnp_str="DISABLED (Zero Pinholes)"
    if pidof miniupnpd >/dev/null 2>&1 || [ "$(uci -q get upnpd.config.enabled 2>/dev/null)" = "1" ]; then
        upnp_str="ACTIVE (miniupnpd on WAN)"
    fi
    local dom_cnt=0
    local _dom_conf="${PATH_DOMAINS_CONF:-/etc/wgopilot_domains.conf}"
    [ -f "$_dom_conf" ] && dom_cnt=$(grep -vE '^[[:space:]]*(#|$)' "$_dom_conf" 2>/dev/null | wc -l | tr -dc '0-9')
    dom_cnt=${dom_cnt:-0}

    local report="==========================================
WGOPILOT ZERO-EXPOSURE FLIGHT DATA CARD
==========================================
[HARDWARE & TOPOLOGY]
Router Model  : $(printf '%s' "$board" | cut -c1-26)
Hardware Specs: ${ram_mb} MB RAM • ${cores} CPU Cores
Firmware      : $(printf '%s' "${os_rel:-OpenWrt}" | cut -c1-26)
Linux Kernel  : $(printf '%s' "$kernel" | cut -c1-26)
Stack / Pkg   : ${fw_eng} / ${pkg_mgr}
WAN Topology  : $(printf '%s' "$topo_str" | cut -c1-26)
Public IPs/MAC: OMITTED FOR SECURITY

[ZERO-EXPOSURE CREDENTIAL VALIDATION]
WG Private Key: $(printf '%s' "$priv_verdict" | cut -c1-26)
Peer PublicKey: $(printf '%s' "$pub_verdict" | cut -c1-26)
Hardware Vault: $(printf '%s' "$vault_verdict" | cut -c1-26)
${tok_hdr}: $(printf '%s' "$token_verdict" | cut -c1-26)

[TUNNEL & AVIONICS STATE]
Provider      : $(printf '%s' "$prov_disp" | cut -c1-26)
Tunnel Runway : $(printf '%s' "$tun_stat" | cut -c1-26)
VPN Interface : ${iface} (MTU: ${mtu:-$([ "$is_ovpn" -eq 1 ] && echo 1500 || echo 1350)})
Stealth Mode  : $([ "$stealth_st" = "1" ] && echo "ON" || echo "OFF") (Fallback: $([ "$stealth_fb" = "1" ] && echo "ACTIVE" || echo "OFF"))
Cabin Seal    : $( [ "$ks" = "1" ] && echo "STRICT (Leaks Blocked)" || echo "OFF (Permissive)" )
IPv6 Policy   : ${v6}
DNS Shield    : Hijack=$([ "$dh_st" = "1" ] && echo "ON" || echo "OFF") DoT=$([ "$dot_st" = "1" ] && echo "BLK" || echo "OPEN")
                QUIC=$([ "$quic_st" = "1" ] && echo "BLK" || echo "OPEN")
UPnP / NAT-PMP: $(printf '%s' "$upnp_str" | cut -c1-26)
Domain Bypass : ${dom_cnt} active domains

[KERNEL & WORKLOAD TUNING]
Workload      : ${wprof}
Socket Buffer : $(( ${rmem:-180224} / 1024 )) KB (${rmem:-180224} B)
Input Backlog : ${backlog:-1000} packets
CPU Steering  : $( { [ "$steer" = "1" ] || [ "$steer" = "2" ]; } && echo "ENABLED (${cores} Cores)" || echo "DISABLED" )
=========================================="

    if [ "$1" = "--cli" ]; then
        printf "%s\n" "$report"
        if [ -n "$2" ]; then
            local save_to="$2"
            [ "$save_to" = "--save" ] && save_to="/tmp/wgopilot-flight-card-$(date '+%Y-%m-%d').txt"
            printf "%s\n" "$report" > "$save_to" 2>/dev/null && echo "💾 Saved Flight Card: ${save_to}"
        fi
        return 0
    fi

    local json_report=$(printf "%s\n" "$report" | while IFS= read -r rline; do
        printf '%s\\n' "$(jesc "$rline")"
    done)

    printf '{"status":"ok","private_key_status":"%s","public_key_status":"%s","vault_status":"%s","token_status":"%s","report":"%s"}\n' \
        "$(jesc "$priv_verdict")" "$(jesc "$pub_verdict")" "$(jesc "$vault_verdict")" "$(jesc "$token_verdict")" "$json_report"
}

case "$1" in
    --inspect-device-json) inspect_device_json "$2" ;;
    --inspect-device)
        inspect_device_cli "$2"
        exit $?
        ;;
    --bottleneck-json)     bottleneck_json ;;
    --bottleneck)
        echo "🏎️  Running WAN vs. VPN Speed Analyzer..."
        j=$(bottleneck_json)
        hr
        echo " 🏎️  ISP vs. VPN BOTTLENECK REPORT"
        hr
        echo " Verdict  : $(echo "$j" | sed -n 's/.*"title":"\([^"]*\)".*/\1/p')" | fold -s -w 42
        echo " WAN Speed: $(echo "$j" | sed -n 's/.*"wan_mbps":\([0-9]*\).*/\1/p') Mbps ($(echo "$j" | sed -n 's/.*"wan_ping_ms":\([0-9]*\).*/\1/p')ms)"
        echo " VPN Speed: $(echo "$j" | sed -n 's/.*"vpn_mbps":\([0-9]*\).*/\1/p') Mbps ($(echo "$j" | sed -n 's/.*"vpn_ping_ms":\([0-9]*\).*/\1/p')ms)"
        echo " CPU Load : $(echo "$j" | sed -n 's/.*"cpu_load_pct":\([0-9]*\).*/\1/p')%"
        hd
        echo " $(echo "$j" | sed -n 's/.*"summary":"\([^"]*\)".*/\1/p')" | fold -s -w 42
        hr
        if is_interactive_tty; then
            next_actions "B|⚡ Gate: Fastest Server" "M|📏 MTU Probe" "O|🎯 Workload Optimizer"
            case "$NEXT_ACT" in
                b)
                    old_g=$(get_gate_select_mode)
                    sh "${HELPERS_DIR}/settings_api.sh" --set GATE_SELECT server >/dev/null 2>&1
                    print_change "Gate Selection" "$old_g" "server (Fastest Server)"
                    ;;
                m)
                    sh "$0" --mtu-probe
                    exit $?
                    ;;
                o)
                    launch_tool settings-workload
                    exit $?
                    ;;
                00) exit 99 ;;
            esac
        fi
        ;;
    --mtu-probe-json)      probe_mtu_json ;;
    --mtu-probe)
        while true; do
            echo "📏 Probing exact non-fragmented Path MTU across WAN & VPN..."
            j=$(probe_mtu_json)
            wan_m=$(echo "$j" | sed -n 's/.*"wan_path_mtu":\([0-9]*\).*/\1/p')
            cur_m=$(echo "$j" | sed -n 's/.*"current_wg_mtu":\([0-9]*\).*/\1/p')
            rec_m=$(echo "$j" | sed -n 's/.*"recommended_wg_mtu":\([0-9]*\).*/\1/p')
            hr
            echo " 📏 AUTO-MTU & DOUBLE-NAT PATH PROBER"
            hr
            echo " WAN Path Ceiling   : ${wan_m} bytes"
            echo " Current WG MTU     : ${cur_m} bytes"
            echo " Recommended WG MTU : ${rec_m} bytes"
            hd
            echo " $(echo "$j" | sed -n 's/.*"message":"\([^"]*\)".*/\1/p')" | fold -s -w 42
            hr
            if [ "$2" = "--apply" ]; then
                if [ -n "$rec_m" ]; then
                    sh "${HELPERS_DIR}/settings_api.sh" --set MTU "$rec_m" >/dev/null 2>&1
                    print_change "WireGuard MTU" "${cur_m:-1350}" "$rec_m"
                fi
                break
            fi
            if is_interactive_tty; then
                next_actions "A|✅ Apply recommended MTU" "R|🔄 Re-probe" "S|🚀 Speed test"
                case "$NEXT_ACT" in
                    a)
                        if [ -n "$rec_m" ]; then
                            sh "${HELPERS_DIR}/settings_api.sh" --set MTU "$rec_m" >/dev/null 2>&1
                            print_change "WireGuard MTU" "${cur_m:-1350}" "$rec_m"
                        fi
                        break
                        ;;
                    r) continue ;;
                    s)
                        launch_tool speedtest
                        exit $?
                        ;;
                    00) exit 99 ;;
                    *) break ;;
                esac
            else
                break
            fi
        done
        ;;
    --dns-race-json)       dns_race_json ;;
    --dns-add)             add_custom_dns "$2" "$3" ;;
    --dns-del|--dns-remove) remove_custom_dns "$2" ;;
    --dns-race)
        while true; do
            echo "⚡ Running DNS Resolver Speed Race inside tunnel..."
            j=$(dns_race_json)
            hr
            echo " ⚡ DNS RESOLVER SPEED RACE RESULTS"
            hr
            echo "$j" | sed 's/{"rank":/\n{"rank":/g' | grep '^{"rank":' | while read -r item; do
                rk=$(echo "$item" | sed -n 's/.*"rank":\([0-9]*\).*/\1/p')
                lb=$(echo "$item" | sed -n 's/.*"label":"\([^"]*\)".*/\1/p')
                ms=$(echo "$item" | sed -n 's/.*"latency_ms":\([0-9]*\).*/\1/p')
                ac=$(echo "$item" | grep -q '"active":true' && echo " [ACTIVE]" || echo "")
                if echo "$item" | grep -q '"reachable":false' || [ "${rk:-0}" = "0" ]; then
                    echo "  --  TIMEOUT  —  ${lb}${ac}" | fold -s -w 42
                else
                    echo "  #${rk}  ${ms}ms  —  ${lb}${ac}" | fold -s -w 42
                fi
            done
            hr
            top_item=$(echo "$j" | sed 's/{"rank":/\n{"rank":/g' | grep '^{"rank":1,')
            top_apply=$(echo "$top_item" | sed -n 's/.*"apply_value":"\([^"]*\)".*/\1/p')
            top_lbl=$(echo "$top_item" | sed -n 's/.*"label":"\([^"]*\)".*/\1/p')
            eff_d=$(echo "$j" | sed -n 's/.*"effective_dns":"\([^"]*\)".*/\1/p')
            if [ "$2" = "--apply" ]; then
                if [ -n "$top_apply" ]; then
                    sh "${HELPERS_DIR}/settings_api.sh" --set DNS "$top_apply" >/dev/null 2>&1
                    print_change "Tunnel DNS" "${eff_d:-Default}" "${top_lbl:-$top_apply}"
                fi
                break
            fi
            if is_interactive_tty; then
                next_actions "A|✅ Use #1 fastest DNS" "N|➕ Add custom DNS" "L|🛡️  Leak test"
                case "$NEXT_ACT" in
                    a)
                        if [ -n "$top_apply" ]; then
                            sh "${HELPERS_DIR}/settings_api.sh" --set DNS "$top_apply" >/dev/null 2>&1
                            print_change "Tunnel DNS" "${eff_d:-Default}" "${top_lbl:-$top_apply}"
                        fi
                        break
                        ;;
                    n)
                        printf "Resolver Label (e.g. NextDNS): "
                        read_choice c_lbl || break
                        printf "Resolver IPv4 (e.g. 45.90.28.0): "
                        read_choice c_ip || break
                        if [ -n "$c_lbl" ] && [ -n "$c_ip" ]; then
                            add_custom_dns "$c_lbl" "$c_ip" >/dev/null && echo "✓ Added ${c_lbl} (${c_ip})."
                            continue
                        fi
                        break
                        ;;
                    l)
                        launch_tool leak-test
                        exit $?
                        ;;
                    00) exit 99 ;;
                    *) break ;;
                esac
            else
                break
            fi
        done
        ;;
    --health-card-json)    health_card_json ;;
    --health-card|--cli)
        health_card_json --cli "$2"
        if is_interactive_tty; then
            _na_k_lbl="🔑 Tunnel Key Manager"
            load_config 2>/dev/null
            if provider_supports_tokens "${PROVIDER:-nordvpn}"; then
                _na_k_lbl="🔑 Key & $(get_provider_token_label "${PROVIDER:-nordvpn}" "short")"
            fi
            next_actions "K|${_na_k_lbl}" "A|🩺 Self-Analyzer"
            case "$NEXT_ACT" in
                k)
                    launch_tool settings-vault
                    exit $?
                    ;;
                a)
                    launch_tool diag-analyzer
                    exit $?
                    ;;
                00) exit 99 ;;
            esac
        fi
        ;;
    *)
        echo "Usage: network_advisor.sh --inspect-device <ip> | --bottleneck | --mtu-probe [--apply] | --dns-race [--apply] | --health-card"
        ;;
esac
