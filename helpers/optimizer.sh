#!/bin/sh
# ==============================================================================
# Helper: VPN Workload & Flight Profile Optimizer (Zero Continuous Overhead)
# Audits live kernel sysctl, hardware RAM/CPU, and UCI/WGOPilot settings against
# real-world router VPN workloads and applies 1-click optimizations.
#
#   optimizer.sh                         (Interactive CLI Advisor Menu)
#   optimizer.sh --audit [profile]       (CLI report card for profile)
#   optimizer.sh --apply <profile>       (CLI apply profile optimizations)
#   optimizer.sh --reset                 (CLI restore stock OpenWrt kernel defaults)
#   optimizer.sh --audit-json [profile]  (JSON output for Web Cockpit / ubus)
#   optimizer.sh --apply-json <profile>  (Apply & return JSON for Web Cockpit)
#   optimizer.sh --reset-json            (Reset & return JSON for Web Cockpit)
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

SYSCTL_TUNE_FILE="${SYSCTL_TUNE_FILE:-/etc/sysctl.d/99-wgopilot-tuning.conf}"

format_bytes_human() {
    local b="${1:-0}"
    b=$(echo "$b" | tr -dc '0-9')
    [ -z "$b" ] && b=0
    if [ "$b" -ge 1048576 ]; then
        echo "$((b / 1048576)) MB (${b})"
    elif [ "$b" -ge 1024 ]; then
        echo "$((b / 1024)) KB (${b})"
    else
        echo "${b} B"
    fi
}

get_profile_title() {
    case "$1" in
        streaming) echo "4K UHD Remux Streaming, Media & IPTV" ;;
        gaming)    echo "Low-Latency Gaming, VoIP & Video Calls" ;;
        p2p)       echo "High-Connection P2P, Torrenting & Seeding" ;;
        privacy)   echo "Maximum Privacy & Anti-Tracking Lockdown" ;;
        wholehome) echo "Whole-Home Everyday Browsing & Work-From-Home" ;;
        *)         echo "4K UHD Remux Streaming, Media & IPTV" ;;
    esac
}

get_profile_summary() {
    case "$1" in
        streaming) echo "Eliminates UDP socket buffer drops and packet segmentation stalls on 60 GB+ 4K UHD Remuxes, cloud media relays, and high-bitrate HTTPS streams." ;;
        gaming)    echo "Minimizes ping jitter, NAT state timeouts, and server crowding for competitive gaming consoles, PC gaming, VoIP, and video conferencing." ;;
        p2p)       echo "Expands NAT connection-tracking tables and accelerates stale UDP peer cleanup so 1,000+ torrent peers never bog down home internet, with strict leak protection." ;;
        privacy)   echo "Enforces strict firewall Kill Switch, blocks IPv6 identity leaks, locks encrypted tunnel DNS, and enables full-speed multi-core encryption." ;;
        wholehome) echo "Combines high-availability server pools, RAM-scaled buffers, and smart Banking + AI/Cloud Domain Bypasses so everyday websites and work tools never break." ;;
        *)         echo "Tunes kernel buffers, CPU packet steering, and VPN tunnel parameters for your workload." ;;
    esac
}

normalize_profile() {
    case "$(echo "$1" | tr 'A-Z' 'a-z' | tr -d '\r\n ')" in
        streaming|kodi|debrid|4k|video|iptv)             echo "streaming" ;;
        gaming|game|voip|latency)                        echo "gaming" ;;
        p2p|torrent|torrenting|seed)                     echo "p2p" ;;
        privacy|security|lockdown|strict)                echo "privacy" ;;
        wholehome|standard|balanced|home|daily|work|wfh) echo "wholehome" ;;
        *)                                               echo "streaming" ;;
    esac
}

gather_system_telemetry() {
    load_config
    INTERFACE="${INTERFACE:-$(detect_interface)}"

    HW_RAM_KB=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
    HW_RAM_KB=${HW_RAM_KB:-262144}
    HW_RAM_MB=$((HW_RAM_KB / 1024))

    HW_CORES=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null)
    [ -z "$HW_CORES" ] || [ "$HW_CORES" -lt 1 ] && HW_CORES=1

    HW_BOARD=$(cat /tmp/sysinfo/model 2>/dev/null | tr -d '\r\n')
    [ -z "$HW_BOARD" ] && HW_BOARD="Router"

    if [ "$HW_RAM_MB" -ge 256 ]; then
        TARGET_BUF=4194304
        TARGET_BUF_DEF=262144
        TARGET_CONNTRACK_P2P=32768
        TARGET_CONNTRACK_STD=16384
    else
        TARGET_BUF=1048576
        TARGET_BUF_DEF=131072
        TARGET_CONNTRACK_P2P=16384
        TARGET_CONNTRACK_STD=8192
    fi

    CURR_RMEM=$(cat /proc/sys/net/core/rmem_max 2>/dev/null | tr -dc '0-9')
    CURR_RMEM=${CURR_RMEM:-180224}
    CURR_WMEM=$(cat /proc/sys/net/core/wmem_max 2>/dev/null | tr -dc '0-9')
    CURR_WMEM=${CURR_WMEM:-180224}
    CURR_BACKLOG=$(cat /proc/sys/net/core/netdev_max_backlog 2>/dev/null | tr -dc '0-9')
    CURR_BACKLOG=${CURR_BACKLOG:-1000}

    CURR_STEERING=$(uci -q get network.globals.packet_steering 2>/dev/null | tr -dc '0-9')
    CURR_STEERING=${CURR_STEERING:-0}
    CURR_IRQBAL="not_installed"
    if command -v irqbalance >/dev/null 2>&1; then
        if pidof irqbalance >/dev/null 2>&1; then
            CURR_IRQBAL="running"
        else
            CURR_IRQBAL="stopped"
        fi
    fi

    CURR_MTU=$(uci -q get network.${INTERFACE}.mtu 2>/dev/null | tr -dc '0-9')
    [ -z "$CURR_MTU" ] && CURR_MTU=$(get_config_value "MTU" "1350" | tr -dc '0-9')
    if [ -d /sys/class/net/tun_ovpn ] && ip -4 addr show dev tun_ovpn 2>/dev/null | grep -q 'inet '; then
        if [ -r /sys/class/net/tun_ovpn/mtu ]; then
            local _ov_mtu=$(cat /sys/class/net/tun_ovpn/mtu 2>/dev/null | tr -dc '0-9')
            [ -n "$_ov_mtu" ] && CURR_MTU="$_ov_mtu"
        fi
    fi
    CURR_MTU=${CURR_MTU:-1350}

    CURR_KA=$(get_uci_wg_peer_opt "$INTERFACE" "persistent_keepalive" 2>/dev/null | tr -dc '0-9')
    [ -z "$CURR_KA" ] && CURR_KA=$(get_config_value "KEEPALIVE" "25" | tr -dc '0-9')
    CURR_KA=${CURR_KA:-25}

    CURR_GATE=$(get_gate_select_mode)
    CURR_GROUP=$(get_config_value "SERVER_GROUP" "standard")
    CURR_LOAD=$(get_config_value "LOAD_THRESHOLD" "80" | tr -dc '0-9')
    CURR_LOAD=${CURR_LOAD:-80}
    CURR_KS=$(get_killswitch_status)
    CURR_IPV6=$(get_ipv6_mode)

    CURR_CT_MAX=$(cat /proc/sys/net/netfilter/nf_conntrack_max 2>/dev/null | tr -dc '0-9')
    CURR_CT_MAX=${CURR_CT_MAX:-16384}
    CURR_UDP_TO=$(cat /proc/sys/net/netfilter/nf_conntrack_udp_timeout 2>/dev/null | tr -dc '0-9')
    CURR_UDP_TO=${CURR_UDP_TO:-30}

    SAVED_PROFILE=$(get_config_value "WORKLOAD_PROFILE" "")
    [ -z "$SAVED_PROFILE" ] && SAVED_PROFILE=$(get_config_value "FLIGHT_PRESET" "")
    IS_AUTO=0
    is_provider_automated "${PROVIDER:-nordvpn}" && IS_AUTO=1

    # FEAT-04: Detect 5G / LTE / WWAN / Cellular or CGNAT (100.64.0.0/10) uplinks
    IS_CELLULAR_OR_CGNAT=0
    local w_if=$(detect_wan_iface_name 2>/dev/null || echo wan)
    local w_dev=$(detect_wan_dev 2>/dev/null || echo "")
    case "$w_dev" in
        wwan*|lte*|usb*|cdc*|qmi*|rndis*|modem*|*3g*|*4g*|*5g*) IS_CELLULAR_OR_CGNAT=1 ;;
    esac
    case "$w_if" in
        *wwan*|*lte*|*usb*|*modem*|*tether*) IS_CELLULAR_OR_CGNAT=1 ;;
    esac
    local w_proto=$(uci -q get network.${w_if}.proto 2>/dev/null)
    case "$w_proto" in
        qmi|mbim|modemmanager|3g|ncm|huawei_cdc_ncm) IS_CELLULAR_OR_CGNAT=1 ;;
    esac
    local w_ip=$(uci -q get network.${w_if}.ipaddr 2>/dev/null)
    [ -z "$w_ip" ] && command -v ubus >/dev/null 2>&1 && w_ip=$(ubus call network.interface.${w_if} status 2>/dev/null | jsonfilter -e '@.ipv4-address[0].address' 2>/dev/null)
    if [ -n "$w_ip" ]; then
        local o1=$(echo "$w_ip" | cut -d'.' -f1)
        local o2=$(echo "$w_ip" | cut -d'.' -f2)
        if [ "$o1" = "100" ] && [ -n "$o2" ] && [ "$o2" -ge 64 ] 2>/dev/null && [ "$o2" -le 127 ] 2>/dev/null; then
            IS_CELLULAR_OR_CGNAT=1
        fi
    fi
}

# Build check list for a profile. Populates CHECK_COUNT, OPTIMAL_COUNT, and lines in $ CHECK_LINES
# Format per line: id|category|label|current|recommended|optimal(1/0)|reason
build_profile_checks() {
    local prof=$(normalize_profile "$1")
    gather_system_telemetry

    CHECK_LINES=""
    CHECK_COUNT=0
    OPTIMAL_COUNT=0

    add_check() {
        local cid="$1" cat="$2" lbl="$3" cur="$4" rec="$5" opt="$6" rsn="$7"
        CHECK_COUNT=$((CHECK_COUNT + 1))
        [ "$opt" = "1" ] && OPTIMAL_COUNT=$((OPTIMAL_COUNT + 1))
        local row="${cid}|${cat}|${lbl}|${cur}|${rec}|${opt}|${rsn}"
        if [ -z "$CHECK_LINES" ]; then
            CHECK_LINES="$row"
        else
            CHECK_LINES=$(printf "%s\n%s" "$CHECK_LINES" "$row")
        fi
    }

    local buf_ok=0
    [ "$CURR_RMEM" -ge "$TARGET_BUF" ] && [ "$CURR_WMEM" -ge "$TARGET_BUF" ] && buf_ok=1
    local cur_buf_str="$(format_bytes_human "$CURR_RMEM")"
    local rec_buf_str="$(format_bytes_human "$TARGET_BUF")"

    local bl_ok=0
    [ "$CURR_BACKLOG" -ge 4096 ] && bl_ok=1

    local st_ok=0
    if [ "$HW_CORES" -le 1 ] || [ "${CURR_STEERING:-0}" -ge 1 ] 2>/dev/null; then
        st_ok=1
    fi
    local cur_st_str="Disabled (Single-Core)"
    [ "${CURR_STEERING:-0}" -ge 1 ] 2>/dev/null && cur_st_str="Enabled (${HW_CORES} CPU Cores)"
    local rec_st_str="Enabled (${HW_CORES} CPU Cores)"

    local mtu_ok=0
    local _def_mtu_cap="${DEFAULT_WG_MTU:-1350}"
    if [ "$(get_config_value "STEALTH_MODE" "0")" = "1" ]; then
        [ "$CURR_MTU" -ge 1280 ] && [ "$CURR_MTU" -le 1320 ] && mtu_ok=1
    else
        [ "$CURR_MTU" -ge 1280 ] && [ "$CURR_MTU" -le "$_def_mtu_cap" ] && mtu_ok=1
    fi

    case "$prof" in
        streaming)
            add_check "socket_buffers" "Kernel & Memory" \
                "UDP/TCP Socket Buffers (rmem_max / wmem_max)" \
                "$cur_buf_str" "$rec_buf_str" "$buf_ok" \
                "OpenWrt's default 176 KB UDP buffer overflows during 60 GB+ 4K UHD Remux bursts over WireGuard, causing TCP window collapses and stream buffering."

            add_check "netdev_backlog" "Kernel & Memory" \
                "NIC Packet Input Queue (netdev_max_backlog)" \
                "${CURR_BACKLOG} packets" "4096 packets" "$bl_ok" \
                "Prevents burst packet drops between the physical WAN port and the WireGuard decryption queue at 300+ Mbps."

            add_check "packet_steering" "CPU & Hardware" \
                "Multi-Core Packet Steering (RPS / XPS)" \
                "$cur_st_str" "$rec_st_str" "$st_ok" \
                "Distributes WireGuard ChaCha20-Poly1305 decryption and network interrupts across all ${HW_CORES} CPU cores."

            if [ "${HW_CORES:-1}" -ge 2 ]; then
                local irqb_ok=0
                local cur_irqb_str="Not Installed (~25 KB)"
                [ "$CURR_IRQBAL" = "running" ] && { irqb_ok=1; cur_irqb_str="Enabled & Running"; }
                [ "$CURR_IRQBAL" = "stopped" ] && cur_irqb_str="Installed (Stopped)"
                add_check "irqbalance" "CPU & Hardware" \
                    "Multi-Core IRQ Balancing (irqbalance)" \
                    "$cur_irqb_str" "Enabled & Running" "$irqb_ok" \
                    "Spreads Ethernet/Wi-Fi hardware interrupts across all ${HW_CORES} CPU cores so CPU0 does not bottleneck WireGuard throughput (safe with Split-Tunnel & Kill Switch)."
            fi

            add_check "wg_mtu" "Tunnel Payload" \
                "Tunnel Payload MTU" \
                "${CURR_MTU} bytes" "1350 bytes" "$mtu_ok" \
                "Safe 1350 MTU (1310B MSS) eliminates outer-UDP fragmentation and PMTUD blackhole stalls during heavy 4K UHD Remux video streaming."

            local gs_ok=0
            local rec_str_gs="pool (Regional Pool)"
            if [ "$IS_AUTO" = "0" ]; then
                gs_ok=1
            elif provider_supports_pools "${PROVIDER:-nordvpn}" && [ "$CURR_GROUP" = "standard" ]; then
                { [ "$CURR_GATE" = "pool" ] || [ "$CURR_GATE" = "server" ]; } && gs_ok=1
                [ "$CURR_GATE" = "server" ] && rec_str_gs="server (Fastest Server)"
            else
                rec_str_gs="server (Fastest Server)"
                [ "$CURR_GATE" = "server" ] && gs_ok=1
            fi
            local cur_gs_lbl="$CURR_GATE"
            [ "$CURR_GATE" = "server" ] && cur_gs_lbl="server (Fastest Server)"
            [ "$CURR_GATE" = "pool" ] && cur_gs_lbl="pool (Regional Pool)"
            add_check "gate_select" "Routing & CDN Stability" \
                "Gate Selection Mode" \
                "$cur_gs_lbl" "$rec_str_gs" "$gs_ok" \
                "Regional Pool mode locks onto a stable pool gateway IP with Active Stream Guard (zero mid-movie IP shifts) and multi-metro Warm Standby failover."
            ;;

        gaming)
            local ka_ok=0
            [ "$CURR_KA" -ge 15 ] && [ "$CURR_KA" -le 20 ] && ka_ok=1
            add_check "keepalive" "VPN Tunnel" \
                "NAT Traversal Heartbeat (Persistent Keepalive)" \
                "${CURR_KA}s" "15s" "$ka_ok" \
                "A 15-second heartbeat keeps stateful UDP NAT mappings warm so gaming consoles and voice calls never drop."

            add_check "wg_mtu" "VPN Tunnel" \
                "Fragmentation-Free Tunnel MTU" \
                "${CURR_MTU} bytes" "1350 bytes" "$mtu_ok" \
                "Prevents IP packet fragmentation that adds double-serialization latency to real-time game and VoIP packets."

            local ld_ok=0
            [ "$IS_AUTO" = "0" ] || [ "$CURR_LOAD" -le 50 ] && ld_ok=1
            add_check "load_threshold" "Routing & Jitter Control" \
                "Autopilot Max Server Load Cap" \
                "${CURR_LOAD}%" "50%" "$ld_ok" \
                "Instructs Autopilot to skip crowded VPN servers (>50% load) where queuing jitter spikes during peak evening hours."

            add_check "packet_steering" "CPU & Hardware" \
                "Multi-Core Packet Steering (RPS)" \
                "$cur_st_str" "$rec_st_str" "$st_ok" \
                "Prevents single-core CPU spikes when another household device downloads files while you are gaming."

            local g_gs_ok=0
            local rec_gm_gs="server (Fastest Server)"
            if [ "$IS_AUTO" = "0" ] || [ "$CURR_GATE" = "server" ] || [ "$CURR_GATE" = "pool" ]; then
                g_gs_ok=1
                [ "$CURR_GATE" = "pool" ] && rec_gm_gs="pool (Regional Pool)"
            fi
            local cur_gm_lbl="$CURR_GATE"
            [ "$CURR_GATE" = "server" ] && cur_gm_lbl="server (Fastest Server)"
            [ "$CURR_GATE" = "pool" ] && cur_gm_lbl="pool (Regional Pool)"
            add_check "gate_select" "Routing & Jitter Control" \
                "Low-Jitter Gate Mode" \
                "$cur_gm_lbl" "$rec_gm_gs" "$g_gs_ok" \
                "Locks onto a low-latency server or regional pool gateway in your chosen city for consistent ping."
            ;;

        p2p)
            local ct_ok=0
            [ "$CURR_CT_MAX" -ge "$TARGET_CONNTRACK_P2P" ] && ct_ok=1
            add_check "conntrack_max" "Kernel & NAT Table" \
                "NAT Connection Tracking Table (nf_conntrack_max)" \
                "${CURR_CT_MAX} states" "${TARGET_CONNTRACK_P2P} states" "$ct_ok" \
                "P2P swarms open thousands of simultaneous UDP/TCP peer connections; a small state table overflows and drops web/DNS for the whole house."

            local uto_ok=0
            [ "$CURR_UDP_TO" -le 20 ] && uto_ok=1
            add_check "conntrack_udp" "Kernel & NAT Table" \
                "Stale UDP Peer Cleanup Timeout" \
                "${CURR_UDP_TO}s" "15s" "$uto_ok" \
                "Evicts dead DHT/uTP peer state entries twice as fast so unreachable torrent peers don't exhaust router RAM."

            add_check "socket_buffers" "Kernel & Memory" \
                "UDP/TCP Socket Buffers (rmem_max / wmem_max)" \
                "$cur_buf_str" "$rec_buf_str" "$buf_ok" \
                "Handles high-throughput multi-peer uTP/TCP swarms without kernel socket drops."

            local grp_ok=0
            if [ "$IS_AUTO" = "0" ] || [ "$CURR_GROUP" = "p2p" ]; then
                grp_ok=1
            else
                local p_script=$(get_provider_script "${PROVIDER:-nordvpn}")
                local supp=$(sh "$p_script" get_supported_groups 2>/dev/null)
                echo "$supp" | grep -q "^p2p|" || grp_ok=1
            fi
            add_check "server_group" "Routing & Peers" \
                "P2P-Designated Server Group" \
                "$CURR_GROUP" "p2p" "$grp_ok" \
                "Routes traffic through P2P-optimized VPN gateways that do not throttle BitTorrent or DHT traffic."

            local sec_ok=0
            [ "$CURR_KS" = "1" ] && [ "$CURR_IPV6" = "block" ] && sec_ok=1
            local cur_sec="Kill Switch: $( [ "$CURR_KS" = "1" ] && echo "STRICT" || echo "OFF" ), IPv6: ${CURR_IPV6}"
            add_check "leak_lockdown" "Security & Leak Shield" \
                "Kill Switch & IPv6 Leak Lockdown" \
                "$cur_sec" "Kill Switch: STRICT, IPv6: block" "$sec_ok" \
                "Guarantees zero peer IP leakage over physical WAN or IPv6 if the VPN tunnel ever fluctuates."
            ;;

        privacy)
            local ks_ok=0
            [ "$CURR_KS" = "1" ] && ks_ok=1
            add_check "killswitch" "Security & Leak Shield" \
                "Cabin Seal (Strict Firewall Kill Switch)" \
                "$( [ "$CURR_KS" = "1" ] && echo "STRICT (Leaks Blocked)" || echo "OFF (Permissive)" )" \
                "STRICT (Leaks Blocked)" "$ks_ok" \
                "Blocks all LAN-to-WAN forwarding at the firewall level if the VPN tunnel drops."

            local v6_ok=0
            [ "$CURR_IPV6" = "block" ] && v6_ok=1
            add_check "ipv6_mode" "Security & Leak Shield" \
                "IPv6 Leak Protection Policy" \
                "$CURR_IPV6" "block (IPv4 Only)" "$v6_ok" \
                "Prevents dual-stack ISP connections from leaking client identity over native IPv6 outside the VPN."

            local eff_dns=$(get_current_effective_dns "$INTERFACE")
            local p_dns=$(get_provider_default_dns "${PROVIDER:-nordvpn}")
            local cfg_dns=$(get_config_value "DNS" "")
            local dsm_mode=$(get_config_value "DNS_SHIELD_MODE" "off")
            local dns_ok=0
            if [ -n "$eff_dns" ] && [ "$eff_dns" != "System / ISP" ] && [ "$eff_dns" != "none" ]; then
                dns_ok=1
            fi
            add_check "dns_shield" "Security & Leak Shield" \
                "Encrypted Tunnel DNS Shield" \
                "${eff_dns:-Auto}" "Provider / Custom Privacy DNS" "$dns_ok" \
                "Forces all DNS lookups through the encrypted VPN tunnel and blocks plain ISP DNS leaks."

            add_check "packet_steering" "CPU & Hardware" \
                "Multi-Core Crypto & Packet Steering" \
                "$cur_st_str" "$rec_st_str" "$st_ok" \
                "Maintains line-rate WireGuard encryption across all ${HW_CORES} CPU cores with zero background overhead."

            add_check "socket_buffers" "Kernel & Memory" \
                "Hardened Kernel Socket Buffers" \
                "$cur_buf_str" "$rec_buf_str" "$buf_ok" \
                "Prevents packet drops under heavy encrypted traffic loads."
            ;;

        wholehome)
            local wh_gs_ok=0
            local rec_wh_gs="pool (Regional Pool)"
            if [ "$IS_AUTO" = "0" ]; then
                wh_gs_ok=1
            elif provider_supports_pools "${PROVIDER:-nordvpn}" && [ "$CURR_GROUP" = "standard" ]; then
                { [ "$CURR_GATE" = "pool" ] || [ "$CURR_GATE" = "server" ]; } && wh_gs_ok=1
                [ "$CURR_GATE" = "server" ] && rec_wh_gs="server (Fastest Server)"
            else
                rec_wh_gs="server (Fastest Server)"
                [ "$CURR_GATE" = "server" ] && wh_gs_ok=1
            fi
            local cur_wh_lbl="$CURR_GATE"
            [ "$CURR_GATE" = "server" ] && cur_wh_lbl="server (Fastest Server)"
            [ "$CURR_GATE" = "pool" ] && cur_wh_lbl="pool (Regional Pool)"
            add_check "gate_select" "High Availability" \
                "Whole-Home High-Availability Gate Mode" \
                "$cur_wh_lbl" "$rec_wh_gs" "$wh_gs_ok" \
                "Uses multi-server regional pools (where supported) so household internet stays online even if an individual VPN server goes down for maintenance."

            local wh_sec_ok=0
            [ "$CURR_KS" = "1" ] && [ "$CURR_IPV6" = "block" ] && wh_sec_ok=1
            local cur_wh_sec="Kill Switch: $( [ "$CURR_KS" = "1" ] && echo "STRICT" || echo "OFF" ), IPv6: ${CURR_IPV6}"
            add_check "leak_lockdown" "Security & Leak Shield" \
                "Cabin Seal & IPv6 Leak Protection" \
                "$cur_wh_sec" "Kill Switch: STRICT, IPv6: block" "$wh_sec_ok" \
                "Protects every household device against accidental WAN or IPv6 leaks if the tunnel ever fluctuates."

            add_check "socket_buffers" "Kernel & Memory" \
                "Multi-Device Kernel Socket Buffers" \
                "$cur_buf_str" "$rec_buf_str" "$buf_ok" \
                "Sizes UDP/TCP buffers (${rec_buf_str}) so multiple TVs, phones, and laptops can stream and video-call simultaneously."

            add_check "packet_steering" "CPU & Hardware" \
                "Multi-Core Packet Steering (RPS)" \
                "$cur_st_str" "$rec_st_str" "$st_ok" \
                "Spreads whole-home routing and encryption load across all ${HW_CORES} CPU cores."

            add_check "wg_mtu" "Tunnel Payload" \
                "Tunnel Payload MTU" \
                "${CURR_MTU} bytes" "1350 bytes" "$mtu_ok" \
                "Optimal 1350 byte MTU (1310B MSS) prevents packet fragmentation and PMTUD blackhole stalls across all LAN devices."
            ;;
    esac

    # FEAT-04: If WAN is cellular / CGNAT, recommend 15s keepalive across any profile
    if [ "$IS_CELLULAR_OR_CGNAT" = "1" ] && [ "$prof" != "gaming" ]; then
        local cell_ka_ok=0
        [ "$CURR_KA" -ge 10 ] && [ "$CURR_KA" -le 15 ] && cell_ka_ok=1
        add_check "cgnat_keepalive" "VPN Tunnel" \
            "5G / Cellular / CGNAT Keepalive Heartbeat" \
            "${CURR_KA}s" "15s" "$cell_ka_ok" \
            "Cellular (5G/LTE/WWAN/USB) and CGNAT uplinks (100.64.0.0/10) drop idle UDP NAT states after 15-20s. A 15-second heartbeat prevents silent tunnel stalls."
    fi
}

audit_json() {
    local req_prof="$1"
    load_config
    [ -z "$req_prof" ] && req_prof=$(get_config_value "WORKLOAD_PROFILE" "")
    [ -z "$req_prof" ] && req_prof=$(get_config_value "FLIGHT_PRESET" "wholehome")
    local prof=$(normalize_profile "$req_prof")
    build_profile_checks "$prof"

    local title=$(get_profile_title "$prof")
    local summary=$(get_profile_summary "$prof")
    local status_tag="OPTIMAL"
    [ "$OPTIMAL_COUNT" -lt "$CHECK_COUNT" ] && status_tag="SUBOPTIMAL"

    printf '{"status":"ok","profile":"%s","active_profile":"%s","title":"%s","summary":"%s",' \
        "$(jesc "$prof")" "$(jesc "$SAVED_PROFILE")" "$(jesc "$title")" "$(jesc "$summary")"
    printf '"hardware":{"board":"%s","ram_mb":%d,"cpu_cores":%d,"target_buffer_bytes":%d},' \
        "$(jesc "$HW_BOARD")" "$HW_RAM_MB" "$HW_CORES" "$TARGET_BUF"
    printf '"score":{"optimal":%d,"total":%d,"state":"%s"},' \
        "$OPTIMAL_COUNT" "$CHECK_COUNT" "$status_tag"
    printf '"checks":['

    local first=1
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        local cid=$(echo "$line" | cut -d'|' -f1)
        local cat=$(echo "$line" | cut -d'|' -f2)
        local lbl=$(echo "$line" | cut -d'|' -f3)
        local cur=$(echo "$line" | cut -d'|' -f4)
        local rec=$(echo "$line" | cut -d'|' -f5)
        local opt=$(echo "$line" | cut -d'|' -f6)
        local rsn=$(echo "$line" | cut -d'|' -f7-)
        [ $first -eq 0 ] && printf ','
        first=0
        printf '{"id":"%s","category":"%s","label":"%s","current":"%s","recommended":"%s","optimal":%s,"reason":"%s"}' \
            "$(jesc "$cid")" "$(jesc "$cat")" "$(jesc "$lbl")" "$(jesc "$cur")" "$(jesc "$rec")" "$(jbool "$opt")" "$(jesc "$rsn")"
    done <<EOF
$CHECK_LINES
EOF
    printf ']}\n'
}

apply_profile() {
    local prof=$(normalize_profile "$1")
    local mode="$2"
    gather_system_telemetry

    # 1. Symmetrically compute all owned preset/profile knobs and batch into a SINGLE config write
    local _opt_mtu="${DEFAULT_WG_MTU:-1350}"
    local _cur_cfg_mtu
    _cur_cfg_mtu=$(get_config_value "MTU" "" | tr -dc '0-9')
    if [ "$(get_config_value "STEALTH_MODE" "0")" = "1" ]; then
        _opt_mtu="1320"
    elif [ -n "$_cur_cfg_mtu" ] && [ "$_cur_cfg_mtu" -ge 1280 ] && [ "$_cur_cfg_mtu" -lt "$_opt_mtu" ]; then
        _opt_mtu="$_cur_cfg_mtu"
    fi
    local _opt_ka="${DEFAULT_WG_KEEPALIVE:-25}"
    local _opt_lt="${DEFAULT_LOAD_THRESHOLD:-80}"
    if [ "$prof" = "gaming" ]; then
        _opt_ka="15"
        _opt_lt="50"
    elif [ "$IS_CELLULAR_OR_CGNAT" = "1" ]; then
        # FEAT-04: If WAN is cellular / CGNAT, apply 15s keepalive
        _opt_ka="15"
    fi

    local _opt_gate="" _opt_use_rec="" _opt_grp="" _opt_ks="" _opt_v6=""
    case "$prof" in
        streaming)
            if [ "$IS_AUTO" = "1" ]; then
                if [ "$CURR_GATE" != "pool" ] && [ "$CURR_GATE" != "server" ]; then
                    if provider_supports_pools "${PROVIDER:-nordvpn}" && [ "$CURR_GROUP" = "standard" ]; then
                        _opt_gate="pool"
                    else
                        _opt_gate="server"
                    fi
                fi
                _opt_use_rec="1"
            fi
            ;;
        gaming)
            if [ "$IS_AUTO" = "1" ]; then
                if [ "$CURR_GATE" != "pool" ] && [ "$CURR_GATE" != "server" ]; then
                    _opt_gate="server"
                fi
                _opt_use_rec="1"
            fi
            ;;
        p2p)
            if [ "$IS_AUTO" = "1" ]; then
                local p_script=$(get_provider_script "${PROVIDER:-nordvpn}")
                if sh "$p_script" get_supported_groups 2>/dev/null | grep -q "^p2p|"; then
                    _opt_grp="p2p"
                    _opt_gate="server"
                fi
            fi
            _opt_ks="1"
            _opt_v6="block"
            ;;
        privacy)
            _opt_ks="1"
            _opt_v6="block"
            ;;
        wholehome)
            if [ "$IS_AUTO" = "1" ]; then
                if [ "$CURR_GATE" != "pool" ] && [ "$CURR_GATE" != "server" ]; then
                    if provider_supports_pools "${PROVIDER:-nordvpn}"; then
                        _opt_grp="standard"
                        _opt_gate="pool"
                    else
                        _opt_gate="server"
                    fi
                fi
            fi
            _opt_ks="1"
            _opt_v6="block"
            ;;
    esac

    set -- "WORKLOAD_PROFILE=${prof}" "FLIGHT_PRESET=${prof}" "OPTIMIZER_PROFILE=optimized" \
        "MTU=${_opt_mtu}" "KEEPALIVE=${_opt_ka}" "LOAD_THRESHOLD=${_opt_lt}" "PACKET_STEERING=1"
    [ -n "$_opt_gate" ] && set -- "$@" "GATE_SELECT=${_opt_gate}"
    [ -n "$_opt_use_rec" ] && set -- "$@" "USE_RECOMMENDED=${_opt_use_rec}"
    [ -n "$_opt_grp" ] && set -- "$@" "SERVER_GROUP=${_opt_grp}"
    [ -n "$_opt_ks" ] && set -- "$@" "KILL_SWITCH=${_opt_ks}"
    [ -n "$_opt_v6" ] && set -- "$@" "IPV6_MODE=${_opt_v6}"
    if command -v set_config_values >/dev/null 2>&1; then
        set_config_values "$@"
    else
        for _kv in "$@"; do
            set_config_value "${_kv%%=*}" "${_kv#*=}"
        done
    fi

    tune_kernel_buffers "$TARGET_BUF"
    apply_multicore_packet_steering 1 >/dev/null 2>&1 || true
    if [ "$prof" != "p2p" ]; then
        sysctl -w net.netfilter.nf_conntrack_udp_timeout=30 >/dev/null 2>&1 || true
    fi

    # 1B. Multi-core IRQ balancing (enable/restart only if already installed; skip synchronous pkg_update/pkg_install inside RPC timeout window)
    if [ "${HW_CORES:-1}" -ge 2 ] && [ "$CURR_IRQBAL" != "running" ]; then
        if command -v irqbalance >/dev/null 2>&1; then
            uci set irqbalance.irqbalance.enabled='1' 2>/dev/null
            uci commit irqbalance 2>/dev/null
            /etc/init.d/irqbalance enable >/dev/null 2>&1 || true
            /etc/init.d/irqbalance restart >/dev/null 2>&1 || true
        fi
    fi

    # Apply symmetric MTU & Persistent Keepalive live to UCI and WireGuard / AmneziaWG interface
    local _opt_wg_bin="wg"
    if [ "$(uci -q get "network.${INTERFACE}.proto" 2>/dev/null)" = "amneziawg" ] && command -v awg >/dev/null 2>&1; then
        _opt_wg_bin="awg"
    fi
    local _opt_peer_sec
    _opt_peer_sec=$(get_uci_wg_peer_section "$INTERFACE" 2>/dev/null) || _opt_peer_sec="@wireguard_${INTERFACE}[0]"
    if uci -q get "network.${INTERFACE}" >/dev/null 2>&1; then
        uci set "network.${INTERFACE}.mtu=${_opt_mtu}" 2>/dev/null
        uci set "network.${INTERFACE}.persistent_keepalive=${_opt_ka}" 2>/dev/null
        uci set "network.${_opt_peer_sec}.persistent_keepalive=${_opt_ka}" 2>/dev/null
        uci_commit_if_changed network 2>/dev/null || uci commit network 2>/dev/null
    fi
    ip link set mtu "$_opt_mtu" dev "$INTERFACE" 2>/dev/null || true
    local pk=$(get_uci_wg_peer_opt "$INTERFACE" "public_key" 2>/dev/null)
    [ -z "$pk" ] && pk=$(uci -q get "network.${INTERFACE}.public_key" 2>/dev/null)
    [ -n "$pk" ] && "$_opt_wg_bin" set "$INTERFACE" peer "$pk" persistent-keepalive "$_opt_ka" 2>/dev/null || true

    # 2. Profile-specific live kernel & security actions
    case "$prof" in
        p2p)
            local new_ct="$TARGET_CONNTRACK_P2P"
            [ "$CURR_CT_MAX" -gt "$new_ct" ] && new_ct="$CURR_CT_MAX"
            sysctl -w net.netfilter.nf_conntrack_max="$new_ct" >/dev/null 2>&1
            sysctl -w net.netfilter.nf_conntrack_udp_timeout=15 >/dev/null 2>&1
            mkdir -p "$(dirname "$SYSCTL_TUNE_FILE")" 2>/dev/null
            if { grep -v 'nf_conntrack' "$SYSCTL_TUNE_FILE" 2>/dev/null || :; } > "${SYSCTL_TUNE_FILE}.tmp.$$" 2>/dev/null; then
                cat <<EOF >> "${SYSCTL_TUNE_FILE}.tmp.$$" 2>/dev/null
net.netfilter.nf_conntrack_max = ${new_ct}
net.netfilter.nf_conntrack_udp_timeout = 15
EOF
                mv -f "${SYSCTL_TUNE_FILE}.tmp.$$" "$SYSCTL_TUNE_FILE" 2>/dev/null || rm -f "${SYSCTL_TUNE_FILE}.tmp.$$" 2>/dev/null
            fi
            set_killswitch_state 1 >/dev/null 2>&1
            set_ipv6_mode "block" >/dev/null 2>&1 || sh "${HELPERS_DIR}/settings_api.sh" --set IPV6_MODE block >/dev/null 2>&1
            ;;

        privacy)
            set_killswitch_state 1 >/dev/null 2>&1
            set_ipv6_mode "block" >/dev/null 2>&1 || sh "${HELPERS_DIR}/settings_api.sh" --set IPV6_MODE block >/dev/null 2>&1
            local cur_cfg_dns=$(get_config_value "DNS" "")
            if [ -z "$cur_cfg_dns" ]; then
                if [ "$IS_AUTO" = "1" ]; then
                    sh "${HELPERS_DIR}/settings_api.sh" --set DNS provider >/dev/null 2>&1
                else
                    sh "${HELPERS_DIR}/settings_api.sh" --set DNS quad9 >/dev/null 2>&1
                fi
            fi
            ;;

        wholehome)
            set_killswitch_state 1 >/dev/null 2>&1
            set_ipv6_mode "block" >/dev/null 2>&1 || sh "${HELPERS_DIR}/settings_api.sh" --set IPV6_MODE block >/dev/null 2>&1
            ;;
    esac

    if [ "$mode" = "--json" ]; then
        audit_json "$prof"
    else
        echo "✓ Applied '$(get_profile_title "$prof")' optimizations!"
    fi
}

reset_defaults() {
    local mode="$1"
    load_config
    local prev_prof="${ACTIVE_OPTIMIZER_PROFILE:-$(get_config_value "WORKLOAD_PROFILE" "")}"
    rm -f "$SYSCTL_TUNE_FILE" 2>/dev/null
    sysctl -w net.core.rmem_max=180224 >/dev/null 2>&1
    sysctl -w net.core.wmem_max=180224 >/dev/null 2>&1
    sysctl -w net.core.rmem_default=180224 >/dev/null 2>&1
    sysctl -w net.core.wmem_default=180224 >/dev/null 2>&1
    sysctl -w net.core.netdev_max_backlog=1000 >/dev/null 2>&1
    local _rst_ram_kb _rst_ram_mb _rst_ct=16384
    _rst_ram_kb=$(awk '/^MemTotal:/ {print $2}' /proc/meminfo 2>/dev/null)
    _rst_ram_kb=${_rst_ram_kb:-262144}
    _rst_ram_mb=$((_rst_ram_kb / 1024))
    [ "$_rst_ram_mb" -lt 128 ] && _rst_ct=8192
    sysctl -w net.netfilter.nf_conntrack_max="$_rst_ct" >/dev/null 2>&1
    sysctl -w net.netfilter.nf_conntrack_udp_timeout=30 >/dev/null 2>&1
    if command -v set_config_values >/dev/null 2>&1; then
        set_config_values "WORKLOAD_PROFILE=" "FLIGHT_PRESET=" "OPTIMIZER_PROFILE=default"
    else
        set_config_value "WORKLOAD_PROFILE" ""
        set_config_value "FLIGHT_PRESET" ""
        set_config_value "OPTIMIZER_PROFILE" "default"
    fi

    if [ "$mode" = "--json" ]; then
        audit_json "${prev_prof:-streaming}"
    else
        echo "✓ Restored stock OpenWrt® kernel buffer"
        echo "  & conntrack defaults."
        echo "  (Kill Switch, IPv6 & DNS unchanged.)"
    fi
}

print_cli_audit() {
    local prof=$(normalize_profile "$1")
    build_profile_checks "$prof"
    local title=$(get_profile_title "$prof")
    local summary=$(get_profile_summary "$prof")

    hr
    echo "   🚀  VPN WORKLOAD OPTIMIZER ADVISOR 🚀  "
    hr
    wrap_banner_line "${HW_BOARD} (${HW_RAM_MB} MB RAM, ${HW_CORES} Cores)" 30 " Hardware : " "            "
    wrap_banner_line "$title" 30 " Profile  : " "            "
    if [ -n "$SAVED_PROFILE" ]; then
        wrap_banner_line "$(get_profile_title "$(normalize_profile "$SAVED_PROFILE")")" 30 " Active   : " "            "
    fi
    echo " Score    : ${OPTIMAL_COUNT}/${CHECK_COUNT} Checks Optimal"
    hd
    while IFS= read -r line; do
        [ -z "$line" ] && continue
        local cat=$(echo "$line" | cut -d'|' -f2)
        local lbl=$(echo "$line" | cut -d'|' -f3)
        local cur=$(echo "$line" | cut -d'|' -f4)
        local rec=$(echo "$line" | cut -d'|' -f5)
        local opt=$(echo "$line" | cut -d'|' -f6)
        local rsn=$(echo "$line" | cut -d'|' -f7-)
        if [ "$opt" = "1" ]; then
            wrap_banner_line "[OPTIMAL] ${lbl}" 38 " 🟢 " "    "
            wrap_banner_line "$cur" 29 "    Current: " "             "
        else
            wrap_banner_line "[TUNE] ${lbl}" 38 " 🟡 " "    "
            wrap_banner_line "${cur} -> Recommended: ${rec}" 29 "    Current: " "             "
            wrap_banner_line "$rsn" 29 "    Why    : " "             "
        fi
        echo ""
    done <<EOF
$CHECK_LINES
EOF
    hr
}

interactive_menu() {
    load_config
    local cur_prof=$(get_config_value "WORKLOAD_PROFILE" "")
    [ -z "$cur_prof" ] && cur_prof=$(get_config_value "FLIGHT_PRESET" "wholehome")
    [ -z "$cur_prof" ] && cur_prof="wholehome"

    while true; do
        clear_screen
        print_cli_audit "$cur_prof"
        local act_p=$(normalize_profile "${SAVED_PROFILE:-}")
        local s1="  " s2="  " s3="  " s4="  " s5="  "
        if [ -n "$SAVED_PROFILE" ]; then
            case "$act_p" in
                streaming) s1="⭐" ;;
                gaming)    s2="⭐" ;;
                p2p)       s3="⭐" ;;
                privacy)   s4="⭐" ;;
                wholehome) s5="⭐" ;;
            esac
        fi
        echo " Select Workload Profile to Inspect:"
        echo "${s1} 1) 🎬 4K Streaming, Media & IPTV"
        echo "${s2} 2) 🎮 Low-Latency Gaming & VoIP"
        echo "${s3} 3) 🧲 High-Connection P2P & Seeding"
        echo "${s4} 4) 🛡️  Maximum Privacy & Lockdown"
        echo "${s5} 5) 🏠 Whole-Home & Work-From-Home"
        hd
        echo " Actions:"
        echo "  A) ⚡ Apply Fixes for Current Profile"
        echo "  R) 🔄 Restore Stock Kernel Defaults"
        hd
        echo_related_hint
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, 1-5, A/R, J, 00, ?]: "
        if ! read_choice OPT_CHOICE; then return 0; fi

        case "$OPT_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "optimizer"
                ;;
            [jJ])
                related_tools_menu workload "Workload Optimizer"
                [ $? -eq 99 ] && return 99
                ;;
            1) cur_prof="streaming" ;;
            2) cur_prof="gaming" ;;
            3) cur_prof="p2p" ;;
            4) cur_prof="privacy" ;;
            5) cur_prof="wholehome" ;;
            [aA])
                echo ""
                apply_profile "$cur_prof"
                pause "Press Enter to view updated audit..."
                ;;
            [rR])
                echo ""
                if confirm_prompt "Restore stock OpenWrt kernel buffer defaults?" "n"; then
                    reset_defaults
                    pause "Press Enter to continue..."
                fi
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *) ;;
        esac
    done
}

case "$1" in
    --audit-json)
        audit_json "$2"
        exit 0
        ;;
    --apply-json)
        apply_profile "$2" "--json"
        exit $?
        ;;
    --reset-json)
        reset_defaults "--json"
        exit $?
        ;;
    --audit)
        print_cli_audit "${2:-streaming}"
        exit 0
        ;;
    --apply)
        [ -z "$2" ] && { echo "Usage: wgopilot optimize --apply streaming|gaming|p2p|privacy|wholehome|standard"; exit 1; }
        apply_profile "$2"; rc=$?
        [ "$rc" -eq 0 ] && print_cli_audit "$2"
        exit "$rc"
        ;;
    --reset)
        reset_defaults
        exit $?
        ;;
    streaming|gaming|p2p|privacy|wholehome|standard|kodi|debrid)
        print_cli_audit "$1"
        if [ "$OPTIMAL_COUNT" -lt "$CHECK_COUNT" ]; then
            echo ""
            if confirm_prompt "Apply recommended optimizations for '$(get_profile_title "$(normalize_profile "$1")")' now?" "y"; then
                apply_profile "$1"
            fi
        fi
        exit 0
        ;;
    *)
        interactive_menu
        exit $?
        ;;
esac
