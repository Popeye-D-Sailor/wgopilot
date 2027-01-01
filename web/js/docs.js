// ==============================================================================
// WGOPilot™ Web Documentation & Contextual Card Knowledge Base (docs.js)
// Two-Tier Architecture: ✈️ Flight Essentials (Getting Started) + 🛠️ Avionics & Technical Reference (Under the Hood)
// ==============================================================================

export const GLOSSARY_TERMS = [
  {
    "id": "allowed-ips",
    "term": "AllowedIPs (Routing Traffic Filter)",
    "shortTerms": [
      "AllowedIPs"
    ],
    "category": "routing",
    "cardId": "server-profile-cfg",
    "route": "server-mode",
    "definition": "Tells WireGuard® which IP addresses should travel through the VPN tunnel. Full-Tunnel (0.0.0.0/0) sends all internet traffic through the VPN, while LAN-Only Split-Tunnel (e.g. 192.168.1.0/24) only uses the VPN to reach your home computers and NAS.",
    "technical": "Cryptokey routing selector inside the [Peer] section of a VPN interface (WireGuard®). Outbound tunnels use 0.0.0.0/0 (via route metric 50 / Table 100 bypass); Inbound wgserver client profiles toggle between Full-Tunnel (0.0.0.0/0, ::/0) and LAN-Only (10.10.10.0/24 + router LAN subnet)."
  },
  {
    "id": "amnezia-wg",
    "term": "AmneziaWG (Anti-DPI Packet Obfuscation)",
    "shortTerms": [
      "AmneziaWG"
    ],
    "category": "vpn",
    "cardId": "settings-card-stealth",
    "route": "settings",
    "definition": "A stealth upgrade to WireGuard® that scrambles packet headers and adds harmless decoy packets so restrictive hotel, campus, or national firewalls cannot recognize or block your VPN connection.",
    "technical": "Kernel-space WireGuard® extension (kmod-amneziawg) injecting configurable junk packet counts/sizes (Jc, Jmin, Jmax), handshake padding (S1, S2), and custom 32-bit magic headers (H1–H4) to defeat Deep Packet Inspection (DPI) state machines."
  },
  {
    "id": "autopilot",
    "term": "Autopilot & Self-Healing Daemon",
    "shortTerms": [
      "Autopilot"
    ],
    "category": "cockpit",
    "cardId": "maint-autopilot",
    "route": "maintenance",
    "definition": "WGOPilot™'s built-in 24/7 co-pilot that quietly checks your VPN tunnel every 5 minutes by default and automatically reconnects or switches to your backup server if your connection stalls.",
    "technical": "Cron/daemon loop (/usr/share/wgopilot/helpers/autopilot.sh) monitoring Curve25519 handshake age (<180s), ICMP RTT/packet loss thresholds verified by independent dual-ASN ICMP probes (8.8.8.8 / 9.9.9.9) and 2-strike 5s confirmation, Same-City Provider Pool Refresh, Stream Guard throughput (STREAM_GUARD_KBPS), sub-second Warm Standby endpoint promotion, and Two-Tier Notification Matrix dispatches (External Push via ntfy.sh™, Discord®, Telegram®, Webhook, SMTP Email + Peer Broadcast and In-App HUD for STEALTH_FALLBACK, OVPN_RESTARTED/OVPN_FAILOVER/OVPN_EXHAUSTED, DATA_CAP, PORT_FORWARD, BOOT_GUARD, KEY_ROTATED, and optional PEER_CONNECTED / NOTIFY_PEER_CONNECT; In-App Flight Recorder only for routine schedules)."
  },
  {
    "id": "bufferbloat-sqm",
    "term": "Bufferbloat & SQM / CAKE Traffic Shaping",
    "shortTerms": [
      "Bufferbloat",
      "SQM",
      "CAKE"
    ],
    "category": "network",
    "cardId": "settings-workload",
    "route": "settings",
    "definition": "Bufferbloat is the lag spike that happens on video calls or games when someone else on your Wi-Fi downloads a huge file. SQM/CAKE acts like smart highway lane control so calls and gaming stay smooth even during big downloads.",
    "technical": "Queueing discipline (sch_cake / fq_codel) and net.core.default_qdisc=fq tuning applied by the Workload & CPU Optimizer to minimize queueing latency under saturated tunnel throughput."
  },
  {
    "id": "cabin-seal",
    "term": "Cabin Seal (Strict Kill Switch / Traffic Lock)",
    "shortTerms": [
      "Cabin Seal",
      "Kill Switch",
      "Traffic Lock"
    ],
    "category": "vpn",
    "cardId": "settings-core",
    "route": "settings",
    "definition": "An automatic safety valve that blocks your devices from accidentally sending unencrypted traffic over your normal ISP connection if the VPN tunnel ever drops (seals your home devices to your regular ISP by default, leaving separate Guest/IoT Wi-Fi networks independent unless you explicitly route them through the VPN).",
    "technical": "Enforces strict fw4/nftables (or fw3/iptables) zone forwarding rules allowing LAN->wgopilot while dropping primary lan->wan forwarding (except explicitly marked 0x100 Table 100 split-tunnel bypass traffic); custom Guest or IoT firewall zones remain independent unless explicitly routed through the VPN zone."
  },
  {
    "id": "captive-portal",
    "term": "Captive Portal (Hotel / Airport Wi-Fi Login Page)",
    "shortTerms": [
      "Captive Portal"
    ],
    "category": "network",
    "wizardId": "qs-restricted-wifi",
    "route": "quick-setup",
    "definition": "The pop-up web page at hotels, airports, and cafes where you have to click 'Accept' or enter your room number before the Wi-Fi lets you online.",
    "technical": "HTTP/DNS interception gateway on upstream WLAN/WAN networks. WGOPilot™'s 5-Minute Captive Portal Login Assist temporarily pauses Strict Cabin Seal and DNS Shield so you can complete portal authentication, then automatically re-seals the firewall."
  },
  {
    "id": "cgnat",
    "term": "CGNAT (Carrier-Grade NAT)",
    "shortTerms": [
      "CGNAT",
      "Carrier-Grade NAT"
    ],
    "category": "server",
    "cardId": "server-remote-guard",
    "route": "server-mode",
    "definition": "When your ISP (like 5G cellular, Starlink®, or some fiber providers) shares a single public IP address among hundreds of homes. Because you don't get your own dedicated public IP, direct inbound connections from outside require a Mesh backup (like Tailscale® or ZeroTier®).",
    "technical": "ISP-level RFC 6598 (100.64.0.0/10) or shared-public-IP address translation that blocks unsolicited inbound UDP port forwards. Detected automatically by Inbound Server NAT posture diagnostics."
  },
  {
    "id": "cidr",
    "term": "CIDR Subnet Notation (e.g. /24, /32)",
    "shortTerms": [
      "CIDR"
    ],
    "category": "routing",
    "cardId": "split-devices",
    "route": "split-tunnel",
    "definition": "A short way of writing a range of IP addresses. Adding /32 after an IP means 'just this one device,' while /24 (like 192.168.1.0/24) means 'all 254 devices on that home/office network.'",
    "technical": "Classless Inter-Domain Routing prefix length indicating how many leading bits are fixed in the network mask (/24 = 255.255.255.0, /32 = single IPv4 host, /0 = all IPv4 addresses)."
  },
  {
    "id": "conntrack",
    "term": "conntrack (Connection Tracking Table)",
    "shortTerms": [
      "conntrack"
    ],
    "category": "network",
    "cardId": "settings-workload",
    "route": "settings",
    "definition": "Your router's live ledger of every active internet conversation across all phones, TVs, and computers. Clearing it when the VPN disconnects ensures no old unencrypted connection sneaks past your Kill Switch, and raising its limit helps P2P downloads stay fast.",
    "technical": "Linux netfilter nf_conntrack state table tracking active NAT/firewall flows (nf_conntrack_max scaled to 16384 on <256 MB RAM and 32768 on >=256 MB RAM in the P2P Workload Profile; flushed via conntrack -F / /proc/net/nf_conntrack during Cabin Seal lockdown)."
  },
  {
    "id": "curve25519",
    "term": "Curve25519 (WireGuard® Public & Private Keys)",
    "shortTerms": [
      "Curve25519"
    ],
    "category": "vpn",
    "cardId": "settings-vault",
    "route": "settings",
    "definition": "Modern, ultra-fast digital lock-and-key cryptography used by WireGuard®. Your Private Key stays locked inside your router's Hardware Vault, while your Public Key is shared with the VPN server to verify your identity.",
    "technical": "256-bit elliptic-curve Diffie-Hellman (ECDH) key exchange encoded as a 44-character Base64 string ending in '='. Validated by WGOPilot before encrypting into /etc/wgopilot/vault/."
  },
  {
    "id": "ddns",
    "term": "DDNS (Dynamic DNS Hostname)",
    "shortTerms": [
      "DDNS",
      "Dynamic DNS"
    ],
    "category": "server",
    "cardId": "server-profile-cfg",
    "route": "server-mode",
    "definition": "A permanent domain name (like myhome.duckdns.org) that automatically updates whenever your home ISP changes your public IPv4 or IPv6 address, so your phone's Inbound VPN QR code and .ovpn profiles always know how to reach home.",
    "technical": "Built-in 7-provider dual-stack DDNS updater (duckdns, noip, dynu, cloudflare, freedns, custom_url, and openwrt_ddns via ddns-scripts) bound strictly to the physical WAN interface (--interface) and paired with SERVER_ENDPOINT overrides in Inbound Server profiles."
  },
  {
    "id": "dead-mans-switch",
    "term": "Dead-Man's Switch (External Heartbeat URL)",
    "shortTerms": [
      "Dead-Man's Switch",
      "Dead-Man Heartbeat"
    ],
    "category": "cockpit",
    "cardId": "notif-engine",
    "route": "notifications",
    "definition": "An external monitoring check (like Healthchecks.io or Uptime Kuma) that expects a periodic 'I'm alive' ping from your router. If your home loses power or internet, the external service alerts your phone because the pings stopped arriving.",
    "technical": "Outbound HTTPS heartbeat ping dispatched by Autopilot to user-configured DEADMAN_URL / PEER_DEADMAN_URL endpoints on every health cycle."
  },
  {
    "id": "dns-leak",
    "term": "DNS Leak & DNS Resolver Shield",
    "shortTerms": [
      "DNS Leak",
      "DNS Shield"
    ],
    "category": "vpn",
    "cardId": "leak-audit",
    "route": "leak-test",
    "definition": "A privacy leak where your internet traffic goes through the VPN, but your router accidentally asks your regular ISP's phonebook (DNS server) which website you are visiting. WGOPilot™ forces DNS lookups inside the encrypted VPN tunnel to prevent leaks.",
    "technical": "Verified via Akamai® whoami / resolver identity checks in the 5-Vector Security & Leak Audit. Prevented by binding dnsmasq upstream resolvers to the VPN tunnel and blocking unencrypted WAN port 53 escape."
  },
  {
    "id": "doh",
    "term": "DoH (DNS-over-HTTPS)",
    "shortTerms": [
      "DoH",
      "DNS-over-HTTPS"
    ],
    "category": "network",
    "cardId": "settings-card-stealth",
    "route": "settings",
    "definition": "Wraps your domain name lookups inside encrypted HTTPS web traffic (Port 443) so restrictive networks cannot spy on or tamper with the websites or VPN servers your router is trying to look up.",
    "technical": "Raw-IP HTTPS DNS resolution (resolve_via_doh against 1.1.1.1, 8.8.8.8, 9.9.9.9:5053) used by WGOPilot™ to bootstrap VPN endpoints and GitHub updates when upstream UDP/53 DNS is poisoned or blocked."
  },
  {
    "id": "dot",
    "term": "DoT (DNS-over-TLS)",
    "shortTerms": [
      "DoT",
      "DNS-over-TLS"
    ],
    "category": "network",
    "cardId": "settings-advanced",
    "route": "settings",
    "definition": "Encrypts website name lookups on a dedicated port (Port 853). Some phones and smart TVs try to use DoT directly to bypass your router's DNS filter—WGOPilot™ can block direct DoT escapes so every lookup stays inside your VPN.",
    "technical": "RFC 7858 TLS-encrypted DNS transport over TCP port 853. Blocked on LAN egress when BLOCK_DOT_DOH=1 is enabled in Advanced Settings so clients cannot bypass router dnsmasq leak protection or RAM DNS Shield filtering."
  },
  {
    "id": "double-hop",
    "term": "Double-Hop Remote Client Routing",
    "shortTerms": [
      "Double-Hop"
    ],
    "category": "server",
    "cardId": "server-hangar",
    "route": "server-mode",
    "definition": "When your phone connects back to your home router's Inbound VPN Server, Double-Hop sends your phone's internet traffic back out through your commercial VPN tunnel—giving you home LAN access AND commercial VPN privacy at the same time.",
    "technical": "Chains wgserver inbound peer forwarding directly into the outbound wgopilot/tun_ovpn firewall zone with fail-closed drop rules if the outbound VPN tunnel drops."
  },
  {
    "id": "double-nat",
    "term": "Double-NAT Topology (Router Behind ISP Modem/Gateway)",
    "shortTerms": [
      "Double-NAT"
    ],
    "category": "server",
    "cardId": "server-remote-guard",
    "route": "server-mode",
    "definition": "Happens when your router (OpenWrt®) is plugged into an ISP modem/router combo box that has its own private network (like 192.168.1.x). For your phone to connect home from outside, the ISP modem needs a Port Forward (or UPnP) pointing your VPN port (e.g. UDP 51821) to your router (OpenWrt®).",
    "technical": "Detected when the router's physical WAN interface holds an RFC 1918 private address (192.168.x.x, 10.x.x.x, 172.16-31.x.x) while external public IP differs. Cleared automatically to '🟢 UPSTREAM PORT FORWARD VERIFIED' once an external peer handshake is verified."
  },
  {
    "id": "gate-select",
    "term": "Gate Select Mode (Provider Pool vs. Fastest Server vs. Manual)",
    "shortTerms": [
      "Gate Select",
      "Provider Pool",
      "Fastest Server"
    ],
    "category": "cockpit",
    "cardId": "settings-core",
    "route": "settings",
    "definition": "Controls how WGOPilot™ connects to your chosen city: under Provider-Aware Gate Mode, Surfshark® Standard automatically offers 'Provider Pool (Auto)' and 'Static Config Mode' (while Surfshark® Static IP / MultiHop and NordVPN® offer 'Fastest Server' & 'Manual'). 'Provider Pool' (🟢 Optimal default for 4K UHD Streaming & Whole-Home on NordVPN® / Surfshark®) connects via the provider's separate City/Country Pool domain (where the provider dynamically assigns a backend node from its internal pool—separate from standalone individual servers; individual pool servers cannot be picked directly), locks onto that gateway IP for the entire session (zero mid-movie shifts), and protects playback with Active Stream Guard (1500 KB/s) and Warm Standby failover; 'Fastest Server' connects to the lowest-load standalone individual server from the city's public server cluster (unrelated to the pool); 'Manual' lets you choose either the City Pool domain (at the top) or any standalone individual server from the city's individual-server list.",
    "technical": "Configures GATE_SELECT (pool | server | manual | dedicated | custom) in /etc/wgopilot.conf. For pool-capable providers (*.wg.nordhold.net, *.prod.surfshark.com in standard group), connect-time DNS resolution pairs the pool-assigned IPv4 with its exact Curve25519 PublicKey from cache."
  },
  {
    "id": "handshake",
    "term": "Handshake (WireGuard® Cryptographic Heartbeat)",
    "shortTerms": [
      "Handshake"
    ],
    "category": "vpn",
    "cardId": "cockpit-gateway",
    "route": "cockpit",
    "definition": "The secret security check-in between your router and the VPN server every 2 minutes that proves the tunnel is alive and rotates encryption keys.",
    "technical": "Noise_IKpsk2 ephemeral session key exchange occurring every ~120 seconds during active traffic. Handshake age >180 seconds triggers Autopilot health probes and failover."
  },
  {
    "id": "hardware-vault",
    "term": "Hardware Vault (AES-256-CBC Encrypted Credential Store)",
    "shortTerms": [
      "Hardware Vault"
    ],
    "category": "vpn",
    "cardId": "settings-vault",
    "route": "settings",
    "definition": "A locked digital safe on your router where WGOPilot™ stores your WireGuard® private keys (including Surfshark® WireGuard® Private Key), provider credentials (NordVPN® Access Token, Mullvad® 16-digit Account Number, PIA® Account Login username:password), and email passwords in encrypted form so they are never left lying around in plain text.",
    "technical": "AES-256-CBC + PBKDF2 encrypted key store (/etc/wgopilot/vault/, 0600 permissions) keyed to unique hardware identifiers with an automatic self-healing shadow backup (/etc/wgopilot/vault/.backup/)."
  },
  {
    "id": "iata-code",
    "term": "IATA Airport Code (3-Letter City Shortcut)",
    "shortTerms": [
      "IATA",
      "Airport Code"
    ],
    "category": "cockpit",
    "cardId": "servers-gate",
    "route": "servers",
    "definition": "Lets you fly to any VPN city by typing its 3-letter airport code—like CLT for Charlotte, ATL for Atlanta, LHR for London, or NRT for Tokyo—in the Web Cockpit, Spotlight (Ctrl+K), or SSH CLI (wgopilot clt).",
    "technical": "225+ built-in 3-letter airport code mappings in /usr/share/wgopilot/helpers/aliases.txt resolved by lookup_city.sh alongside custom user aliases in /etc/wgopilot/aliases.conf."
  },
  {
    "id": "keepalive",
    "term": "Keepalive (PersistentKeepalive NAT Heartbeat)",
    "shortTerms": [
      "Keepalive",
      "PersistentKeepalive"
    ],
    "category": "network",
    "cardId": "settings-card-network",
    "route": "settings",
    "definition": "A tiny empty packet sent every 15–25 seconds so your ISP modem or mobile carrier doesn't think the VPN connection is idle and close the door on incoming replies.",
    "technical": "WireGuard® PersistentKeepalive interval (default 25s for fiber/cable; 15s recommended for 5G cellular, Starlink®, or CGNAT)."
  },
  {
    "id": "mss-clamping",
    "term": "MSS Clamping (TCP Maximum Segment Size)",
    "shortTerms": [
      "MSS Clamping",
      "MSS"
    ],
    "category": "network",
    "cardId": "settings-card-network",
    "route": "settings",
    "definition": "Automatically trims web packets slightly so they fit comfortably inside the VPN tunnel envelope without getting cut in half or causing web pages to stall.",
    "technical": "Firewall mangle rule (tcp flags syn tcp option maxseg size set rt mtu in fw4/nftables) that dynamically clamps TCP SYN MSS to Path MTU minus 40/60 bytes."
  },
  {
    "id": "mtu",
    "term": "MTU (Maximum Transmission Unit)",
    "shortTerms": [
      "MTU"
    ],
    "category": "network",
    "cardId": "settings-mtu",
    "route": "settings",
    "definition": "The maximum size (in bytes) of a single data packet sent over your network—like the height clearance on a highway tunnel. Because VPN encryption adds a wrapper around every packet, WGOPilot™ uses a safe default MTU of 1350 (preventing stalled websites across home fiber/cable, PPPoE, cellular, and travel Wi-Fi; up to 1420 max or 1320 for AmneziaWG).",
    "technical": "Layer-3 interface packet ceiling on wgopilot / tun_ovpn (WGOPilot™ default: 1350 bytes, clamping TCP MSS to 1310B). Standard Ethernet (1500) minus WireGuard® IPv4/IPv6 UDP overhead (60–80 bytes) = 1420 bytes max (1350 default avoids PPPoE/Double-NAT/5G fragmentation; 1320 for AmneziaWG/cellular). Tunable via the Path MTU Binary Prober (wgopilot -d -> MTU Prober)."
  },
  {
    "id": "nat66",
    "term": "NAT66 (IPv6 Network Address Translation)",
    "shortTerms": [
      "NAT66"
    ],
    "category": "routing",
    "cardId": "settings-card-network",
    "route": "settings",
    "definition": "Lets your home IPv6 devices share your VPN server's IPv6 address—just like normal IPv4 home routers do—when you enable IPv6 Tunnel mode.",
    "technical": "Stateful IPv6-to-IPv6 masquerading (ip6tables / fw4 inet masquerade on wgopilot zone) used when IPV6_MODE=tunnel routes private ULA LAN IPv6 clients through a single-address WireGuard® IPv6 tunnel interface."
  },
  {
    "id": "netifd",
    "term": "netifd (Network Interface Daemon for OpenWrt®)",
    "shortTerms": [
      "netifd"
    ],
    "category": "cockpit",
    "cardId": "maint-repair",
    "route": "maintenance",
    "definition": "The core background service inside OpenWrt® that turns your router's Ethernet, Wi-Fi, WAN, and VPN interfaces on and off and keeps their IP addresses up to date.",
    "technical": "Network Interface Daemon for OpenWrt® managing /etc/config/network stanzas (wan, lan, wgopilot, wgserver), DHCP leases, static routes, and hotplug.d/iface events (e.g., ACTION=update WAN DHCP route re-pinning)."
  },
  {
    "id": "nftables-fw4",
    "term": "nftables / fw4 & nftset (Router Firewall Engine for OpenWrt®)",
    "shortTerms": [
      "nftables",
      "fw4",
      "nftset",
      "ipset"
    ],
    "category": "routing",
    "cardId": "maint-firewall",
    "route": "maintenance",
    "definition": "The built-in high-speed traffic police inside modern routers (OpenWrt®) that enforces your Kill Switch (Cabin Seal) and directs bypassed apps or devices around the VPN.",
    "technical": "OpenWrt® 22.03–25.12 netfilter framework (inet fw4) and dynamic IP sets (nftset wan_bypass_v4 / wan_bypass_cidrs populated by dnsmasq-full). WGOPilot also supports legacy fw3 (iptables + ipset) on OpenWrt® 21.02."
  },
  {
    "id": "openvpn-stealth",
    "term": "OpenVPN® Stealth TCP :443 Mode",
    "shortTerms": [
      "Stealth TCP :443",
      "TCP :443"
    ],
    "category": "vpn",
    "cardId": "ovpn-engine",
    "route": "configs",
    "definition": "Disguises your VPN connection as normal HTTPS secure website traffic on Port 443 so strict hotel, school, or workplace Wi-Fi networks that block standard VPNs let you right through—and stays active across router reboots until UDP recovers.",
    "technical": "Runs the on-demand openvpn-openssl daemon over TCP port 443 on interface tun_ovpn inside the wgopilot firewall zone. Triggered manually or via Autopilot UDP-blocked -> TCP :443 failover; init_wgopilot.sh restores active Stealth :443 across reboots with safe fallback to WireGuard®, while cross-switching pre-validates .ovpn + Vault credentials before disconnecting."
  },
  {
    "id": "pbr",
    "term": "PBR (Policy-Based Routing)",
    "shortTerms": [
      "PBR",
      "Policy-Based Routing"
    ],
    "category": "routing",
    "cardId": "split-devices",
    "route": "split-tunnel",
    "definition": "Smart traffic rules that let your router send some devices or websites straight to your regular internet while keeping everything else inside your encrypted VPN tunnel.",
    "technical": "Linux kernel ip rule / fwmark (0x100) traffic steering that directs matched source LAN devices, interfaces, or dnsmasq nftset/ipset destination IPs to Routing Table 100 (native physical WAN gateway) instead of the default VPN route."
  },
  {
    "id": "preshared-key",
    "term": "PresharedKey (PSK — Post-Quantum Symmetry Layer)",
    "shortTerms": [
      "PresharedKey",
      "PSK"
    ],
    "category": "vpn",
    "cardId": "settings-advanced",
    "route": "settings",
    "definition": "An optional extra secret password shared between two WireGuard® peers that adds an extra layer of future-proof encryption on top of your standard keys.",
    "technical": "Optional 256-bit symmetric key mixed into the WireGuard® HKDF key derivation chain to provide post-quantum resistance against store-now-decrypt-later attacks."
  },
  {
    "id": "qos",
    "term": "QoS (Quality of Service Traffic Prioritization)",
    "shortTerms": [
      "QoS",
      "Quality of Service"
    ],
    "category": "network",
    "cardId": "settings-workload",
    "route": "settings",
    "definition": "Gives priority to time-sensitive traffic—like video calls, voice chat, and online games—so big downloads or backups don't cause stuttering or lag.",
    "technical": "Traffic classification and fair-queueing disciplines (CAKE / fq_codel / SQM) tuned to minimize queueing latency and prevent single high-bandwidth flows from starving interactive packets across the VPN link."
  },
  {
    "id": "quic",
    "term": "QUIC (UDP-Based HTTP/3 Web Protocol)",
    "shortTerms": [
      "QUIC",
      "HTTP/3"
    ],
    "category": "network",
    "cardId": "settings-advanced",
    "route": "settings",
    "definition": "A newer fast web protocol used by Chrome, YouTube, and streaming apps over UDP Port 443. On some setups it can bypass domain split-tunneling or stall behind strict firewalls—blocking QUIC makes browsers fall back to standard HTTPS (TCP).",
    "technical": "RFC 9000 UDP-based transport on port 443 (HTTP/3). Optional BLOCK_QUIC=1 firewall rule rejects LAN->WAN/VPN UDP:443 to force deterministic TCP/TLS fallback for cleaner split-tunneling and MSS clamping."
  },
  {
    "id": "remote-guard",
    "term": "Remote Management Guard (Away Mode)",
    "shortTerms": [
      "Remote Management Guard",
      "Away Mode",
      "Remote Guard"
    ],
    "category": "server",
    "cardId": "server-remote-guard",
    "route": "server-mode",
    "definition": "A travel safety net for your Inbound VPN Server. Turn it ON before leaving home so your router self-heals its inbound server every 5 minutes, opens a backup port (:443) for hotel Wi-Fi, alerts your phone if your home IP changes, and auto-starts your Mesh backup if a lockout occurs.",
    "technical": "Health monitor policy in autopilot.sh verifying wgserver interface health, UDP fallback port DNAT redirect (e.g. :443 -> :51821), WAN IP/NAT drift alerts, and automatic mesh daemon (Tailscale® / ZeroTier®) activation on CGNAT."
  },
  {
    "id": "rp-filter",
    "term": "rp_filter (Reverse Path Filtering)",
    "shortTerms": [
      "rp_filter",
      "Reverse Path Filtering"
    ],
    "category": "routing",
    "cardId": "split-devices",
    "route": "split-tunnel",
    "definition": "A Linux security check that drops packets arriving on an unexpected interface. WGOPilot™ uses loose mode (2) so Split-Tunneling and Inbound VPN replies work cleanly without getting dropped by mistake.",
    "technical": "Linux kernel sysctl (net.ipv4.conf.*.rp_filter): strict mode (1) breaks asymmetric Policy-Based Routing (Table 100) and multi-WAN setups; WGOPilot™ configures loose mode (2) to allow valid split-tunnel return paths while blocking martian spoofing."
  },
  {
    "id": "rpcd",
    "term": "rpcd (OpenWrt® Remote Procedure Call Daemon)",
    "shortTerms": [
      "rpcd"
    ],
    "category": "cockpit",
    "cardId": "diag-checklist",
    "route": "diagnostics",
    "definition": "The secure built-in messenger inside OpenWrt® that lets the Web Cockpit talk to your router after you sign in with your router password.",
    "technical": "OpenWrt® ubus RPC daemon serving authenticated JSON-RPC calls over uhttpd (/ubus), executing WGOPilot™'s native ucode plugin (/usr/share/rpcd/ucode/wgopilot on 22.03–25.12) or POSIX shell bridge (/usr/libexec/rpcd/wgopilot on 21.02) under ACL /usr/share/rpcd/acl.d/luci-app-wgopilot.json."
  },
  {
    "id": "rps-xps",
    "term": "RPS / XPS Multi-Core CPU Packet Steering",
    "shortTerms": [
      "RPS",
      "XPS",
      "Packet Steering"
    ],
    "category": "network",
    "cardId": "settings-workload",
    "route": "settings",
    "definition": "Spreads VPN encryption work evenly across all CPU cores inside your router instead of overloading just one core, boosting your maximum VPN download and upload speeds.",
    "technical": "Receive/Transmit Packet Steering (RPS/XPS) and Receive Flow Steering (RFS) bitmask assignment across /sys/class/net/*/queues/rx-*/rps_cpus."
  },
  {
    "id": "site-to-site",
    "term": "Site-to-Site LAN CIDR (Branch/Cabin Router Linking)",
    "shortTerms": [
      "Site-to-Site"
    ],
    "category": "server",
    "cardId": "server-hangar",
    "route": "server-mode",
    "definition": "Connects two entire home or office routers together (like your main house and a vacation cabin) so devices in both locations can reach each other directly. Leave this box blank for regular phones and laptops.",
    "technical": "Appends a remote router's LAN subnet (e.g. 192.168.50.0/24) to the Inbound Server peer's AllowedIPs and installs kernel return routes into wgserver."
  },
  {
    "id": "skuid",
    "term": "skuid (Socket User-ID Firewall Matching)",
    "shortTerms": [
      "skuid"
    ],
    "category": "routing",
    "cardId": "maint-firewall",
    "route": "maintenance",
    "definition": "A firewall rule check that identifies traffic created by the router itself versus traffic coming from your home phones and laptops—helping WGOPilot™ keep its own recovery checks separate from locked-down LAN devices.",
    "technical": "nftables meta skuid socket-owner match on the local OUTPUT hook used to distinguish router-originated control-plane sockets from forwarded LAN traffic while enforcing zero-leak Cabin Seal rules."
  },
  {
    "id": "smtps",
    "term": "SMTPS (TLS-Encrypted Outbound Email Alerts)",
    "shortTerms": [
      "SMTPS"
    ],
    "category": "cockpit",
    "cardId": "notif-engine",
    "route": "notifications",
    "definition": "Lets your router send encrypted alert emails and diagnostic reports directly through your email account (like Gmail, iCloud, Outlook, or Fastmail) using an App-Specific Password stored in the Hardware Vault.",
    "technical": "STARTTLS (:587) or Implicit TLS (:465) SMTP delivery via curl/msmtp using AES-256 Vault credentials, routed with physical WAN fallback if the VPN tunnel is down."
  },
  {
    "id": "split-tunneling",
    "term": "Split-Tunneling (Device, App, Domain & SSID Bypass)",
    "shortTerms": [
      "Split-Tunneling",
      "Split-Tunnel"
    ],
    "category": "routing",
    "cardId": "split-devices",
    "route": "split-tunnel",
    "definition": "Lets you choose specific devices (like an Apple TV or work laptop) or specific websites (like your bank or Netflix) to use your normal home internet directly, while the rest of your home stays protected on the VPN.",
    "technical": "Policy-based routing (PBR) using fwmark 0x100 and Linux Routing Table 100 to route matched source MACs/IPs, destination domains (nftset/ipset), or physical interfaces/SSIDs directly via the physical WAN gateway."
  },
  {
    "id": "table-100",
    "term": "Table 100 (Linux Policy Routing Bypass Table)",
    "shortTerms": [
      "Table 100",
      "Policy Routing"
    ],
    "category": "routing",
    "cardId": "split-devices",
    "route": "split-tunnel",
    "definition": "The express lane inside your router that carries Split-Tunneled devices and websites directly out to your regular ISP internet connection, bypassing the VPN tunnel.",
    "technical": "Dedicated Linux kernel routing table (ip route show table 100 / ip rule add fwmark 0x100 lookup 100 priority 100) populated with the physical WAN default gateway."
  },
  {
    "id": "tai64n",
    "term": "TAI64N (WireGuard® Replay-Proof Timestamp)",
    "shortTerms": [
      "TAI64N"
    ],
    "category": "vpn",
    "cardId": "maint-repair",
    "route": "maintenance",
    "definition": "A precision timestamp WireGuard® puts inside every connection handshake to stop attackers from replaying old packets. Because most routers lack a clock battery, WGOPilot™ automatically syncs the clock over HTTPS after a power outage so handshakes never get rejected.",
    "technical": "12-byte monotonically increasing TAI64N timestamp embedded in WireGuard® Noise_IKpsk2 handshake initiation messages; if the router clock jumps backward after cold boot, peers reject handshakes until NTP or HTTPS Date: clock sync corrects system time."
  },
  {
    "id": "ttl",
    "term": "TTL (Packet Time-to-Live & Hotspot Masking)",
    "shortTerms": [
      "TTL",
      "Stealth TTL"
    ],
    "category": "network",
    "cardId": "settings-advanced",
    "route": "settings",
    "definition": "A hop counter attached to every internet packet. Mobile carriers and hotels sometimes check this counter to detect travel routers and throttle tethered devices—enabling TTL Masking sets a consistent value (like 65) so your router blends in like a normal phone or laptop.",
    "technical": "IPv4 TTL / IPv6 Hop Limit mangle rule (STEALTH_TTL in fw4/nftables or fw3/iptables) rewriting egress hop counts on WAN/tether interfaces to normalize downstream LAN hop decrements."
  },
  {
    "id": "ucode",
    "term": "ucode (OpenWrt® Embedded Scripting Runtime)",
    "shortTerms": [
      "ucode"
    ],
    "category": "cockpit",
    "cardId": "diag-checklist",
    "route": "diagnostics",
    "definition": "The lightweight, high-speed scripting engine built directly into modern OpenWrt® routers (22.03–25.12) that powers WGOPilot™'s Web Cockpit without needing Python or Node.js.",
    "technical": "Native C-embedded ECMAScript-like runtime powering OpenWrt® fw4, LuCI, and rpcd-mod-ucode (/usr/share/rpcd/ucode/wgopilot), keeping WGOPilot™'s backend fast with minimal RAM and flash footprint."
  },
  {
    "id": "upnp-nat-pmp",
    "term": "UPnP & NAT-PMP (Automatic Port Forwarding)",
    "shortTerms": [
      "UPnP",
      "NAT-PMP"
    ],
    "category": "server",
    "cardId": "server-remote-guard",
    "route": "server-mode",
    "definition": "A feature that lets your router automatically ask an upstream ISP modem to open a port (or lets VPN providers like PIA®/Proton VPN® assign an incoming P2P/gaming port) without manual modem setup.",
    "technical": "Universal Plug and Play (IGD) and NAT Port Mapping Protocol used for Double-NAT inbound server pinhole requests and outbound VPN provider dynamic port forwarding."
  },
  {
    "id": "vlan",
    "term": "VLAN (Virtual Local Area Network)",
    "shortTerms": [
      "VLAN"
    ],
    "category": "routing",
    "cardId": "split-interfaces",
    "route": "split-tunnel",
    "definition": "Lets one physical router run separate isolated networks—like a Main Home Wi-Fi, a Guest Wi-Fi, and a Smart-Home/IoT network—so you can send one network through the VPN and another straight out your regular ISP.",
    "technical": "IEEE 802.1Q tagged network segmentation or logical OpenWrt® bridge/interface (e.g., br-guest, br-iot, eth0.20) selectable for interface-wide WAN bypass in Split-Tunneling (#/split-tunnel -> Network/VLAN)."
  },
  {
    "id": "warm-standby",
    "term": "Warm Standby Failover Gate",
    "shortTerms": [
      "Warm Standby"
    ],
    "category": "cockpit",
    "cardId": "maint-autopilot",
    "route": "maintenance",
    "definition": "A pre-selected backup VPN server (or backup .conf file) kept ready in the wings. If your primary VPN server ever goes down, Autopilot switches you to your Warm Standby in under 1 second.",
    "technical": "Pre-staged secondary WireGuard® endpoint/profile (STANDBY_PIN / is_standby) promoted by autopilot.sh via zero-downtime wg set peer endpoint replacement."
  },
  {
    "id": "wol",
    "term": "WoL (Wake-on-LAN Magic Packet)",
    "shortTerms": [
      "WoL",
      "Wake-on-LAN"
    ],
    "category": "server",
    "cardId": "server-hangar",
    "route": "server-mode",
    "definition": "Lets you press a button while connected remotely from your phone or laptop to wake up a sleeping desktop PC or NAS at home over its Ethernet cable.",
    "technical": "Layer-2 broadcast frame (0xFFFFFFFFFFFF followed by 16 repetitions of the target device's 48-bit MAC address) transmitted across br-lan."
  }
];
if (typeof window !== 'undefined') {
  window.GLOSSARY_TERMS = GLOSSARY_TERMS;
}

export const DOCS_TOPICS = {
  'quick-start': {
    title: 'First-Flight Quick Start (3-Track Hub & Technical Reference)',
    icon: '📖',
    badge: 'Getting Started',
    summary: 'Choose your path in under 60 seconds: Outbound Router VPN, Inbound Travel VPN Server (Phone/Laptop QR), or Hotel Wi-Fi & Split-Tunneling.',
    content: `
      <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 14px; margin-bottom: 18px;">
        <!-- Track 1: Outbound VPN -->
        <div class="help-tier-box" style="margin-bottom: 0; border: 1.5px solid rgba(0, 180, 216, 0.42); background: linear-gradient(145deg, rgba(0, 180, 216, 0.09) 0%, var(--bg-surface-subtle) 100%); display: flex; flex-direction: column; justify-content: space-between; gap: 10px;">
          <div>
            <div class="help-tier-title" style="color: var(--accent-cyan);">🌐 Track 1: Outbound VPN Quick Start</div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">Protect your entire home or office router in 60 seconds:</div>
            <ol style="margin: 0; padding-left: 18px; font-size: 12.5px; line-height: 1.55;">
              <li><strong>Load Keys or Configs:</strong>
                <ul style="margin: 4px 0 6px 14px; padding: 0;">
                  <li><strong>Path A — Commercial Providers (4 100%-Automated WireGuard® + Proton VPN® Hybrid):</strong> <em>NordVPN®</em> (Access Token or WireGuard® Private Key), <em>Surfshark®</em> (WireGuard® Private Key), <em>Mullvad®</em> (16-digit Account Number or WireGuard® Private Key), and <em>PIA®</em> (Account Login <code>username:password</code> or WireGuard® Private Key) are <strong>100% automated</strong> for WireGuard® (zero <code>.conf</code> or <code>.ovpn</code> files needed). <em>Proton VPN®</em> uses a <strong>hybrid model</strong>: WGOPilot™ browses Proton's live countries, cities, and server loads via Proton's public API, while WireGuard® uses <code>.conf</code> profiles downloaded from the Proton VPN® web portal (because Proton requires portal-side SRP-6a/2FA key generation), and OpenVPN® uses automated Vault credentials + <code>.ovpn</code> profiles; once imported, WGOPilot™ seals the key in Hardware Vault and manages Kill Switch, Split-Tunneling, Autopilot, Warm Standby, and Leak Audit. <em>(On GL.iNet® routers: <code>/etc/nginx/gl-conf.d/wgopilot.conf</code> enables direct port-80 Web Cockpit access, and both <code>setup.sh</code> and <code>#/setup</code> offer 1-click GL.iNet® WireGuard® Key Import, Stock VPN Disable, and <code>gl_dns</code>/<code>tor</code>/<code>gl_ipv6</code> conflict checks.)</em></li>
                  <li><strong>Path B — Custom <code>.conf</code> / <code>.ovpn</code>:</strong> Drag &amp; drop WireGuard® or OpenVPN® files into <strong>Config Files</strong>.</li>
                </ul>
              </li>
              <li><strong>Connect Your Server or Profile:</strong>
                <ul style="margin: 4px 0 6px 14px; padding: 0;">
                  <li><strong>Path A (Provider API):</strong> Open <strong>Select Destination</strong>, search any city, country, or 3-letter airport code (e.g. <code>ATL</code>, <code>LHR</code>, <code>NRT</code>), and click <strong>🎯 Fly</strong>.</li>
                  <li><strong>Path B (Custom <code>.conf</code> / <code>.ovpn</code>):</strong> In <strong>Config Files</strong>, click <strong>⚡ Connect</strong> next to your uploaded profile (and optionally <strong>📌 Standby</strong> on a backup profile).</li>
                </ul>
              </li>
              <li><strong>Verify Protection:</strong> Run the <strong>5-Vector Security &amp; Leak Audit</strong> to confirm your exit IP, DNS Shield, and Cabin Seal Kill Switch.</li>
            </ol>
          </div>
          <div class="help-connected-pills" style="margin-top: 4px;">
            <button type="button" class="help-popup-btn" onclick="window.navigate('setup')">🧭 Setup Wizard</button>
            <button type="button" class="help-popup-btn" onclick="window.navigate('configs')">📁 Config Files</button>
            <button type="button" class="help-popup-btn" onclick="window.navigate('servers')">🌐 Destinations</button>
            <button type="button" class="help-popup-btn" onclick="window.openCardPopup('leak-audit')">🛡️ Leak Audit</button>
          </div>
        </div>

        <!-- Track 2: Inbound VPN Server -->
        <div class="help-tier-box" style="margin-bottom: 0; border: 1.5px solid rgba(16, 185, 129, 0.42); background: linear-gradient(145deg, rgba(16, 185, 129, 0.08) 0%, var(--bg-surface-subtle) 100%); display: flex; flex-direction: column; justify-content: space-between; gap: 10px;">
          <div>
            <div class="help-tier-title" style="color: var(--status-emerald);">🛩️ Track 2: Inbound VPN Server Quick Start</div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">Connect your phone or laptop back home while traveling:</div>
            <ol style="margin: 0; padding-left: 18px; font-size: 12.5px; line-height: 1.55;">
              <li><strong>Open Inbound Server Hangar or Phone QR Wizard:</strong> Launch <strong>Connect Back Home While Traveling (Inbound VPN Server + QR)</strong> or open the Hangar directly.</li>
              <li><strong>Check WAN / NAT Reachability Banner:</strong>
                <ul style="margin: 4px 0 6px 14px; padding: 0;">
                  <li><code>🟢 Public WAN</code> or <code>🟢 Upstream Port Forward Verified (Double-NAT)</code>: Ready for direct connections.</li>
                  <li><code>🟡 Double-NAT Notice</code>: Forward UDP <code>51821</code> on your upstream ISP modem to this router's WAN IP (or try 1-click UPnP).</li>
                  <li><code>🔴 CGNAT</code>: Use 1-click <strong>Mesh Backup (Tailscale® / ZeroTier®)</strong> (no port forward needed).</li>
                </ul>
              </li>
              <li><strong>Add Peer &amp; Scan QR Code:</strong> Enter a name like <code>my-phone</code>, click <strong>➕ Add Peer &amp; QR</strong>, and scan in the free WireGuard® app.</li>
              <li><strong>Arm Away Mode &amp; Test on Cellular:</strong> Enable <strong>🛫 Remote Management Guard (Away Mode)</strong> and test with phone Wi-Fi turned <strong>OFF</strong> before leaving home.</li>
            </ol>
          </div>
          <div class="help-connected-pills" style="margin-top: 4px;">
            <button type="button" class="help-popup-btn" onclick="window.openQuickSetupModal('qs-dial-home')">📱 Connect Back Home + QR Wizard</button>
            <button type="button" class="help-popup-btn" onclick="window.navigate('server-mode')">🛩️ Server Hangar</button>
            <button type="button" class="help-popup-btn" onclick="window.openCardPopup('server-remote-guard')">🛫 Away Mode &amp; Mesh</button>
          </div>
        </div>

        <!-- Track 3: Hotel, Airport & Split-Tunneling -->
        <div class="help-tier-box" style="margin-bottom: 0; border: 1.5px solid rgba(245, 158, 11, 0.42); background: linear-gradient(145deg, rgba(245, 158, 11, 0.08) 0%, var(--bg-surface-subtle) 100%); display: flex; flex-direction: column; justify-content: space-between; gap: 10px;">
          <div>
            <div class="help-tier-title" style="color: var(--status-amber);">🏨 Track 3: Hotel, Airport &amp; Split-Tunneling</div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">Beat captive portals, restrictive firewalls, and bank/streaming blocks:</div>
            <ol style="margin: 0; padding-left: 18px; font-size: 12.5px; line-height: 1.55;">
              <li><strong>Hotel / Cafe Captive Portal Login:</strong> Use <strong>🏨 5-Min Captive Portal Assist</strong> on the Cockpit Traffic Lock banner to temporarily pause Cabin Seal, click through the Wi-Fi login page, and let WGOPilot™ auto-reseal.</li>
              <li><strong>Hotel &amp; Restricted Wi-Fi:</strong> When UDP is blocked or throttled, run <strong>Connect Safely on Hotel &amp; Public Wi-Fi (Captive Portal + MAC Privacy)</strong> or <strong>Bypass Blocked Hotel &amp; Office Wi-Fi (OpenVPN® Stealth TCP :443)</strong>.</li>
              <li><strong>Split-Tunnel Devices &amp; Banking/Streaming:</strong> Send an Apple TV, work laptop, or banking/streaming domain directly over your normal ISP via Table 100 without dropping VPN protection for the rest of your network.</li>
            </ol>
          </div>
          <div class="help-connected-pills" style="margin-top: 4px;">
            <button type="button" class="help-popup-btn" onclick="window.openQuickSetupModal('qs-restricted-wifi')">🏨 Hotel &amp; Public Wi-Fi Wizard</button>
            <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-devices')">📱 Device Bypass</button>
            <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-domains')">🔀 Domain Bypass</button>
          </div>
        </div>
      </div>

      <h4>Overview &amp; Key Controls</h4>
      <p>Welcome to <strong>WGOPilot™</strong>! Here is how the Cockpit keeps every layer intuitive and self-healing:</p>
      <ul>
        <li><strong>🧭 Web Cockpit Screens (4 Avionics Sidebar Groups &amp; Flyouts <code>▸</code>):</strong> Switch directly between <strong>Flight Control</strong> (<em>Cockpit</em>, <em>Flight Wizards ▸</em>, <em>Select Destination</em>, <em>Config Files (.conf / .ovpn)</em>), <strong>Routing &amp; Security</strong> (<em>Split-Tunneling ▸</em>, <em>Security &amp; Leak Audit</em>, <em>Inbound Server (Hangar)</em>), <strong>Tools &amp; Tuning</strong> (<em>Settings &amp; Tuning ▸</em>, <em>Speedometer</em>, <em>Diagnostics &amp; Recorder ▸</em>, <em>Maintenance Hangar ▸</em>), and <strong>System &amp; Records</strong> (<em>Push &amp; Email Alerts</em>, <em>Backup &amp; Restore</em>, <em>Pilot's Logbook</em>, <em>Knowledge Base</em>)—or press <strong><code>Ctrl+K</code> / <code>/</code></strong> for <strong>Spotlight Search</strong> to jump to any setting or fly directly to any city/airport code.</li>
        <li><strong>🔐 Unique Per-File <code>.conf</code> Secret Key Vaulting (<code>VAULT_MANAGED:&lt;id&gt;</code>) &amp; Self-Healing Backup:</strong> Whenever <code>.conf</code> files are stored in <code>/etc/wgopilot/wg_config/</code>, each file receives a unique <code>VAULT_MANAGED:&lt;id&gt;</code> vault key in <code>/etc/wgopilot/vault/</code> backed by a continuous self-healing shadow backup (<code>/etc/wgopilot/vault/.backup/</code>), so multiple <code>.conf</code> files across different providers and work locations never collide or lose keys. Clicking <strong><code>📥 Export .conf</code></strong> in <code>#/configs</code> (or choosing <code>E) Export .conf</code> in the CLI) re-inserts the decrypted <code>PrivateKey</code> and <code>PresharedKey</code> into the exported copy—always store exported <code>.conf</code> files securely because they contain live secret keys!</li>
        <li><strong>📝 CLI Editor Choice (<code>vi</code> / <code>nano</code>):</strong> Choose between lightweight <code>vi</code> and easy-to-use <code>nano</code> during <code>setup.sh</code> or anytime via CLI Settings (<code>9</code> -&gt; <code>1</code> -&gt; <code>E) CLI Editor</code>). When <code>nano</code> is installed, the CLI editor prompts in both <strong>Pilot's Logbook notes</strong> and <strong>Config Editor</strong> automatically show both <code>[V] vi</code> and <code>[N] nano</code> so you can open either editor in one keystroke.</li>
        <li><strong><code>⋮</code> Related Cards &amp; Safe Edit &amp; Save:</strong> Click <code>⋮</code> on any card to open related settings in place. Changes wait safely until you click <strong>✓ OK</strong> or <strong>💾 Save Changes</strong>; clicking <strong>✕ Cancel</strong> undoes everything instantly.</li>
        <li><strong>🪟 Single Canonical Homes &amp; In-Place Card Popups:</strong> Key feature suites maintain single canonical homes with convenient in-place popups: <strong>Autopilot &amp; Warm Standby</strong> is canonically hosted on <strong>Maintenance Hangar (<code>#/maintenance</code>)</strong> and accessible from <strong>Settings &amp; Tuning (<code>#/settings</code>)</strong> via <strong><code>🛠️ Configure Autopilot &amp; Standby</code></strong>, while duplicate full cards in Settings are replaced with compact Card Popup launchers (<code>Workload Optimizer</code>, <code>DNS Speed Race</code>, <code>Probe MTU</code>, <code>Report &amp; /tmp Cleanup</code>, and <code>Configure Schedules</code>).</li>
        <li><strong>✈️ Universal Flight Progress Modal:</strong> Every top-level navigation, flyout submenu switch, and in-place Card Popup displays a responsive loading modal while fetching fresh telemetry, dismissing automatically on the exact animation frame rendering finishes so the UI stays smooth and flicker-free.</li>
        <li><strong>🎨 5 Avionics Color Themes + Custom Palette:</strong> Click <strong>🎨 Choose Theme &amp; Palette</strong> in Settings to preview visual color swatches for <em>Flight Deck Titanium</em>, <em>Night Vision Navy</em>, <em>Horizon Pewter</em>, <em>Cloud Cruiser</em>, <em>Daylight Alabaster</em>, or build your own Custom Palette.</li>
        <li><strong>⬆️ Version Display, 1-Click Updates, Auto-Fix &amp; Atomic Rollback:</strong> Your installed WGOPilot™ version (<code>v1.0.0</code>) is shown in the left sidebar header while your router's <strong>OpenWrt® OS version</strong> is shown in the top-right hardware badge. When a new release is detected, click <strong>⬆️ Update vX.Y.Z Available — Click to Install &amp; Reload</strong> (or enable <strong>Automatic Updates</strong>). Every update takes a pre-update snapshot and automatically rolls back if any verification step fails—and offers 1-click <strong>🛠️ Let WGOPilot™ Fix &amp; Retry Install</strong> or manual retry guidance.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>OpenWrt® 21.02 – 25.12 &amp; Admin Web UI (LuCI) Compatibility:</strong> Supports both <code>apk</code> (OpenWrt® 25.12+) and <code>opkg</code> (21.02–24.10), <code>fw4</code> (<code>nftables</code> + <code>nftset</code>) and legacy <code>fw3</code> (<code>iptables</code> + <code>ipset</code>), native <code>rpcd-mod-ucode</code> and a POSIX shell <code>/usr/libexec/rpcd/wgopilot</code> fallback bridge, and clean integration with the standard web interface (<strong>LuCI</strong>) on OpenWrt®. Zero telemetry or secrets are ever transmitted to any third party.</p>
          <p><strong>Custom <code>.conf</code> Directory Isolation:</strong> Outbound BYO VPN client profiles are stored in <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code>, while mirrored client profiles generated by the Inbound Server for WireGuard® (<code>wgserver</code>) for phones and laptops are stored separately in <code>/etc/wgopilot/wg_config/custom/inbound_server/</code>.</p>
          <p><strong>Legal &amp; Trademark Notice:</strong> "WGOPilot™" and the WGOPilot Winged Shield &amp; Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). LuCI is distributed under the Apache License 2.0. "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.</p>
          <p><strong>Terminal Quick Launch:</strong> Run <code>wgopilot</code> for the 42-column interactive SSH menu, <code>wgopilot clt</code> to fly by airport code, <code>wgopilot doctor</code> for a 12-point health check, <code>wgopilot update</code> to check/install software updates, or <code>wgopilot web</code> to verify Web Cockpit service status.</p>
        </div>
      </details>
    `
  },

  'how-to-recipes': {
    title: 'Everyday How-To Recipes (10 Step-by-Step Guides)',
    icon: '📖',
    badge: 'Getting Started & Daily Use',
    summary: '10 beginner-friendly, step-by-step guides in clear, everyday language for Smart TV streaming bypass, travel phone QR codes, hotel Wi-Fi portals, GL.iNet® migration, backups, alerts, speed fixes, ad blocking, and travel protection.',
    content: `
      <p style="margin-top: 0;">Pick any everyday task below and follow the numbered steps in the <strong>Web Cockpit</strong> (or use the quick <strong>SSH CLI</strong> command at the bottom of each guide).</p>

      <div class="help-tier-box" style="margin-bottom: 16px;">
        <div class="help-tier-title">📑 Jump to Any Recipe</div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(230px, 1fr)); gap: 8px;">
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-1')?.scrollIntoView({behavior:'smooth',block:'start'})">1. 📺 Bypass Netflix/Hulu/Banking on TV</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-2')?.scrollIntoView({behavior:'smooth',block:'start'})">2. 📱 Connect Phone Back Home (QR Code)</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-3')?.scrollIntoView({behavior:'smooth',block:'start'})">3. 🏨 Hotel &amp; Airport Wi-Fi Portals</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-4')?.scrollIntoView({behavior:'smooth',block:'start'})">4. 🧳 Migrate GL.iNet® Stock VPN</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-5')?.scrollIntoView({behavior:'smooth',block:'start'})">5. 🎬 Switch VPN Without Stopping Stream</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-6')?.scrollIntoView({behavior:'smooth',block:'start'})">6. 💾 Backup &amp; 60s Firmware Restore</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-7')?.scrollIntoView({behavior:'smooth',block:'start'})">7. 🔔 Phone Alerts (ntfy/Discord/Email)</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-8')?.scrollIntoView({behavior:'smooth',block:'start'})">8. ⚡ Fix Slow Speeds &amp; Buffering</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-9')?.scrollIntoView({behavior:'smooth',block:'start'})">9. 🛡️ Block Ads &amp; Trackers (RAM Shield)</button>
          <button type="button" class="help-popup-btn" style="justify-content: flex-start; text-align: left;" onclick="document.getElementById('recipe-10')?.scrollIntoView({behavior:'smooth',block:'start'})">10. 🕵️ Safe Travel &amp; Checkpoint Setup</button>
        </div>
      </div>

      <!-- Recipe 1 -->
      <div id="recipe-1" class="help-tier-box">
        <div class="help-tier-title">1. 📺 Bypass Netflix, Hulu, or Banking on One Smart TV (Keep VPN on Everything Else)</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Streaming apps and banks often block shared VPN addresses. Send just your TV—or specific streaming and banking websites—over your regular home internet while every other phone and laptop stays encrypted.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Open <strong>Split-Tunneling</strong> (or launch <strong>Flight Wizard #1</strong> in <strong>Flight Wizards</strong>).</li>
          <li>Under <strong>Connected LAN Devices</strong>, find your Smart TV, Roku®, Apple TV®, or Fire TV® stick and switch its policy from <strong>🛡️ VPN Encrypted</strong> to <strong>🌐 Direct WAN Bypass</strong>, then click <strong>💾 Save Changes</strong>.</li>
          <li><em>(Optional — for laptops &amp; phones too)</em> Open <strong>Domain &amp; App Bypass</strong>, turn on the <strong>Streaming</strong> and/or <strong>Banking</strong> 1-click packs (or add domains like <code>netflix.com</code> / <code>hulu.com</code>), and keep <strong>Force Smart-TVs to Use Router DNS</strong> + <strong>Block Browser DoH/DoT Bypass</strong> ON.</li>
          <li>Play a video on your Smart TV while confirming your phone still shows your VPN Exit IP on the <strong>Cockpit</strong>.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot</code> &rarr; <code>5</code> &rarr; <code>1</code> (or <code>wgopilot split add &lt;tv-ip&gt; "TV" wan</code> and <code>wgopilot bypass add netflix.com</code>).</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-devices')">📱 Open Device Bypass</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-domains')">🔀 Open Domain Bypass</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('quick-setup')">🚀 Open Flight Wizards</button>
        </div>
      </div>

      <!-- Recipe 2 -->
      <div id="recipe-2" class="help-tier-box">
        <div class="help-tier-title">2. 📱 Connect Your Phone Back to Your Home Router While Traveling (Step-by-Step QR Code)</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Browse safely through your own home internet and reach home printers or storage from anywhere using a 30-second QR scan.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Open <strong>Inbound Server (Hangar)</strong> (or launch the <strong>Connect Back Home + QR Wizard</strong>).</li>
          <li>Check the <strong>WAN / NAT Posture</strong> badge at the top: <code>🟢 Public WAN</code> or <code>🟢 Double-NAT Port Forward Verified</code> means you are ready; <code>🟡 Double-NAT</code> means forward UDP port <code>51821</code> on your ISP modem (or enable UPnP Assist); <code>🔴 CGNAT</code> (Starlink®/5G) means enable <strong>Tailscale®</strong> or <strong>ZeroTier®</strong> in <strong>Remote Management Guard</strong>.</li>
          <li>In <strong>Connected Peers &amp; QR Codes</strong>, type a name like <code>My-Phone</code>, pick <strong>Full-Tunnel</strong> (all internet through home) or <strong>LAN-Only</strong> (only home devices), and click <strong>➕ Add Peer &amp; QR</strong>.</li>
          <li>Open the free <strong>WireGuard®</strong> app on your phone, tap <strong>+ &rarr; Scan from QR code</strong>, and scan the code on screen.</li>
          <li>Turn ON <strong>Remote Management Guard (Away Mode)</strong>, switch your phone OFF Wi-Fi onto cellular data, toggle WireGuard® ON, and confirm <code>http://10.10.10.1/wgopilot/</code> loads before leaving home.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot</code> &rarr; <code>6</code> (and <code>6 -&gt; 13</code> for Away Mode), or <code>wgopilot server start</code> &amp; <code>wgopilot server add My-Phone</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.openQuickSetupModal('qs-dial-home')">📱 Connect Back Home + QR Wizard</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('server-mode')">🛩️ Open Server Hangar</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('server-remote-guard')">🛫 Away Mode &amp; Mesh</button>
        </div>
      </div>

      <!-- Recipe 3 -->
      <div id="recipe-3" class="help-tier-box">
        <div class="help-tier-title">3. 🏨 Log Into Hotel or Airport Wi-Fi (Captive Portals) Without Losing Protection</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Hotel and airport Wi-Fi login pages cannot load while your Kill Switch (<strong>Cabin Seal</strong>) is locked. Give the login page a safe 5-minute window that re-locks automatically.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Connect your travel router to the hotel/airport Wi-Fi (or room Ethernet port) and open <strong>Cockpit</strong>.</li>
          <li>On the amber <strong>Traffic Lock Active</strong> banner (or Pause button), open the unified <strong>Pause / Hotel Wi-Fi Captive Portal Assist</strong> modal (<code>⏸️ Normal Temporary Pause</code> + <code>🏨 Hotel / Airport Wi-Fi Captive Portal Assist</code>)—or launch the <strong>Hotel &amp; Public Wi-Fi Wizard</strong>.</li>
          <li>Click <strong>🏨 5-Min Captive Portal Assist</strong> (or 15-min) and, once the countdown banner starts, open your browser (visit <code>http://neverssl.com</code> if the hotel login page does not pop up automatically) and click through the hotel Wi-Fi terms.</li>
          <li>Click <strong>🔒 Re-Seal VPN Now</strong> (or wait for the 5-minute timer to re-lock Cabin Seal automatically) and connect your VPN.</li>
          <li><em>(If the hotel blocks normal WireGuard®)</em> Open <strong>Config Files</strong> or <strong>Flight Wizard #7</strong> to connect with <strong>OpenVPN® Stealth TCP :443</strong>, which looks like normal HTTPS web traffic.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Press <code>J</code> in the <code>wgopilot</code> Cockpit (or run <code>wgopilot --captive-portal start 5</code>), and press <code>O</code> for OpenVPN® Stealth TCP <code>:443</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('cockpit')">✈️ Open Cockpit</button>
          <button type="button" class="help-popup-btn" onclick="window.openQuickSetupModal('qs-restricted-wifi')">🏨 Hotel &amp; Public Wi-Fi Wizard</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('ovpn-engine')">🪟 OpenVPN® Stealth TCP :443</button>
        </div>
      </div>

      <!-- Recipe 4 -->
      <div id="recipe-4" class="help-tier-box">
        <div class="help-tier-title">4. 🧳 Migrate a GL.iNet® Travel Router From Stock VPN to WGOPilot™</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Upgrade OpenWrt®-based GL.iNet® travel routers to full Hardware Vault key storage, Cabin Seal protection, Warm Standby failover, and 1-click hotel tools.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li><strong>Install WGOPilot™ (Includes Port-80 Web Cockpit &amp; 1-Click GL.iNet® Importer):</strong> SSH into your router (<code>ssh root@192.168.8.1</code> or your LAN IP), run <code>sh install.sh</code>, and press <strong>Enter</strong> for <strong>1) ⚡ Express Install</strong>. Setup installs <code>/etc/nginx/gl-conf.d/wgopilot.conf</code> for direct port-80 Web Cockpit access, backs up your original configs, and—in interactive <code>setup.sh</code>—offers a 1-click GL.iNet® WireGuard® Key Importer, Stock VPN Disable, and <code>gl_dns</code> / <code>tor</code> / <code>gl_ipv6</code> conflict checks.</li>
          <li><strong>Or Import in the <code>#/setup</code> Web Wizard:</strong> Open <code>http://&lt;router-lan-ip&gt;/wgopilot/</code>. If a stock GL.iNet® client for WireGuard® is detected, <code>#/setup</code> shows a 1-click <strong>📥 Import Existing GL.iNet® WireGuard® Key</strong> and <strong>🛑 Stop GL.iNet® Stock VPN Client</strong> banner.</li>
          <li><strong>Or Use Commercial Providers / Custom Files:</strong> <em>NordVPN®</em>, <em>Surfshark®</em>, <em>Mullvad®</em>, and <em>PIA®</em> are <strong>100% automated</strong> for WireGuard® (zero <code>.conf</code> or <code>.ovpn</code> files needed); <em>Proton VPN®</em> uses a <strong>hybrid model</strong> (live API country/city/load browsing + portal-downloaded <code>.conf</code> WireGuard® profiles due to SRP-6a/2FA keygen, and automated Vault + <code>.ovpn</code> OpenVPN®). Or drag-and-drop custom <code>.conf</code>/<code>.ovpn</code> files into <strong>Config Files</strong>.</li>
          <li><strong>Confirm clean health:</strong> Run the <strong>12-Point Self-Analyzer &amp; Auto-Doctor</strong> in <strong>Diagnostics &amp; Recorder</strong> (checking any leftover <code>gl_dns</code>, <code>tor</code>, or <code>gl_ipv6</code> conflicts), then verify your VPN IP in <strong>Security &amp; Leak Audit</strong>.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot doctor --fix</code> after <code>sh install.sh</code>, then <code>wgopilot --setup</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('setup')">🧭 Setup Wizard</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('configs')">📁 Config Files</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('diagnostics')">🩺 Run 12-Point Self-Analyzer &amp; Auto-Doctor</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('leak-audit')">🛡️ Leak Audit</button>
        </div>
      </div>

      <!-- Recipe 5 -->
      <div id="recipe-5" class="help-tier-box">
        <div class="help-tier-title">5. 🎬 Switch VPN Providers Without Interrupting a Live Movie Stream</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Keep your TV playing smoothly while swapping providers or backup servers behind the scenes.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li><strong>Protect the active movie first:</strong> Open <strong>Split-Tunneling</strong> and temporarily switch the TV playing the movie to <strong>🌐 Direct WAN Bypass</strong> (or enable the <strong>Streaming</strong> domain pack). The movie keeps streaming uninterrupted while you change VPNs.</li>
          <li><em>(Switching servers or .conf files on your current provider)</em> Pin a backup server in <strong>Select Destination</strong> or a 2nd <code>.conf</code> in <strong>Config Files</strong> (<strong>📌 Standby</strong>), then click <strong>Instant Swap</strong> in <strong>Maintenance Hangar</strong> to switch in under 1 second.</li>
          <li><em>(Switching to a new commercial provider)</em> Open <strong>Settings &amp; Tuning &rarr; Core VPN &amp; Cabin Seal</strong>, select the new provider, save your account credentials (Access Token, Account Number, login, or WireGuard® Private Key) in the <strong>Hardware Vault</strong>, and click <strong>💾 Save Changes</strong>—WGOPilot™ verifies your new key before dropping the old tunnel while keeping Cabin Seal locked.</li>
          <li>Open <strong>Select Destination</strong>, pick a city (keep <strong>Pool Mode</strong> active for steady movie sessions), click <strong>🎯 Fly</strong>, and switch your TV back to <strong>🛡️ VPN Encrypted</strong> afterward.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Press <code>W</code> in <code>wgopilot</code> for a sub-second Warm Standby swap, or <code>9 -&gt; 1 -&gt; 1</code> to change providers safely.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-devices')">📱 Open Device Bypass</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('maintenance')">🛠️ Maintenance Hangar</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('settings')">⚙️ Settings &amp; Tuning</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('servers')">🌐 Destinations</button>
        </div>
      </div>

      <!-- Recipe 6 -->
      <div id="recipe-6" class="help-tier-box">
        <div class="help-tier-title">6. 💾 Back Up Your Router Before a Firmware Upgrade (for OpenWrt®) &amp; Restore in 60s</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Save one compact snapshot off your router so your VPN keys, profiles, and split-tunnel rules can be restored in under a minute.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Open <strong>Backup &amp; Restore</strong> in the left sidebar.</li>
          <li>Click <strong>💾 Create Snapshot</strong>—or check <strong>🔐 Encrypt Snapshot (Optional AES-256 Passphrase)</strong> and enter a passphrase to create an encrypted <code>.tar.gz.enc</code> snapshot. <em>(Automatic <code>/etc/config/network</code> rollback <code>.bak</code> files live in a separate collapsible section below your full snapshots.)</em></li>
          <li>Click <strong>📥 Download to PC</strong> so a copy is safely stored on your computer before flashing firmware.</li>
          <li>Run your router firmware upgrade for OpenWrt® (<code>owut</code>, <code>auc</code>, or <code>sysupgrade</code>). WGOPilot™ registers its files to survive upgrades automatically.</li>
          <li>If anything is missing after reboot, run <code>wgopilot self-heal</code> over SSH—or open <strong>Backup &amp; Restore</strong>, click <strong>📤 Upload from PC</strong>, pick your file, and click <strong>🔄 Restore</strong>.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>/usr/share/wgopilot/helpers/backup_manager.sh --create</code> (or <code>wgopilot</code> &rarr; <code>8 -&gt; 6</code>), and <code>wgopilot self-heal</code> after reboot if needed.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('backup')">🔐 Open Backup &amp; Restore</button>
        </div>
      </div>

      <!-- Recipe 7 -->
      <div id="recipe-7" class="help-tier-box">
        <div class="help-tier-title">7. 🔔 Set Up Instant Phone Alerts (ntfy, Discord, Telegram, or Email) for Outages &amp; Failovers</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Get a clear message on your phone whenever your home internet drops, Autopilot switches to a backup server, or your home WAN IP changes.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Open <strong>Flight Wizards &rarr; #5 Get Alerts If Internet or VPN Drops</strong> (for 30-second setup), or open <strong>Push &amp; Email Alerts</strong> directly.</li>
          <li>Choose your alert method: for <strong>ntfy.sh™</strong> (no account required), install the free <strong>ntfy</strong> phone app and subscribe to the generated topic; or paste your <strong>Discord®</strong> Webhook, <strong>Telegram®</strong> Bot Token + Chat ID, or <strong>SMTP Email</strong> (supports multiple comma-separated emails).</li>
          <li>Keep <strong>Anti-Spam Alert Cooldown</strong> at <code>30 min</code> so short hiccups never spam you.</li>
          <li>Click <strong>🔔 Send Test Alert</strong> and verify the test message arrives on your phone.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot</code> &rarr; <code>9 -&gt; 4</code> to configure channels, or <code>wgopilot notify test</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('notifications')">🔔 Open Push &amp; Email Alerts</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('quick-setup')">🚀 Open Flight Wizards</button>
        </div>
      </div>

      <!-- Recipe 8 -->
      <div id="recipe-8" class="help-tier-box">
        <div class="help-tier-title">8. ⚡ Fix Slow VPN Speeds or Buffering (Speedometer, Auto-MTU &amp; Workload Optimizer)</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Eliminate stalling web pages and buffering streams in three quick checks.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Run <strong>Speedometer</strong> and the <strong>ISP vs. VPN Bottleneck Analyzer</strong> to check whether slowdowns come from your ISP, router CPU, or the VPN server.</li>
          <li>Open <strong>Path MTU Prober</strong> and click <strong>📏 Probe Optimal MTU</strong>, then apply the recommended packet size (typically <code>1350</code>, or <code>1320</code> on PPPoE/cellular/hotel Wi-Fi).</li>
          <li>Open <strong>Workload &amp; CPU Optimizer</strong> (or choose a <strong>Flight Mode Preset</strong> on <strong>Cockpit</strong>) and apply <strong>🎬 Streaming</strong> (multi-core packet steering + 4 MB RAM buffers + steady Pool Mode) or <strong>🎮 Gaming</strong> (lowest lag).</li>
          <li>If one city feels crowded, pick a closer city in <strong>Select Destination</strong> and run <strong>DNS Speed Race</strong> in Settings.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot speedtest</code>, <code>wgopilot mtu auto</code>, <code>wgopilot optimize --apply streaming</code>, and <code>wgopilot dns fastest</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('speedtest')">🚀 Open Bottleneck Analyzer</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('settings-mtu')">🪟 Open Path MTU Prober</button>
          <button type="button" class="help-popup-btn" onclick="window.openCardPopup('settings-workload')">🪟 Open Workload &amp; CPU Optimizer</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('servers')">🌐 Destinations</button>
        </div>
      </div>

      <!-- Recipe 9 -->
      <div id="recipe-9" class="help-tier-box">
        <div class="help-tier-title">9. 🛡️ Block Ads, Trackers &amp; Malware Across Every Phone &amp; Smart TV (Zero-Flash DNS Shield)</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Block ads, trackers, and dangerous websites for every device on your Wi-Fi—stored only in temporary RAM so your router's flash storage gets zero extra wear.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li>Open <strong>Flight Wizards &rarr; #3 Block Ads, Trackers &amp; Malware</strong> (or go to <strong>Settings &amp; Tuning &rarr; Threat Shield, RAM Budget &amp; Daily Flight Schedule</strong>).</li>
          <li>Pick <strong>Ad, Tracker &amp; Malware Shield</strong> or <strong>Family Shield</strong> (also blocks adult sites and enables SafeSearch).</li>
          <li>Turn ON <strong>Force Smart-TVs to Use Router DNS</strong> and <strong>Block Encrypted Browser DNS Bypass</strong> so devices cannot bypass your filter.</li>
          <li>Keep <strong>Max Router RAM Ceiling</strong> at <code>80%</code> (default) and click <strong>💾 Save Changes</strong>.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot</code> &rarr; <code>9 -&gt; 1</code> to configure Threat Shield, and <code>wgopilot set MAX_RAM_PCT 80</code>.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('quick-setup')">🚀 Open Flight Wizards</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('settings')">⚙️ Open Settings &amp; Tuning</button>
        </div>
      </div>

      <!-- Recipe 10 -->
      <div id="recipe-10" class="help-tier-box">
        <div class="help-tier-title">10. 🕵️ Set Up Safe Travel &amp; Checkpoint Protection (Discreet Mode, Cover Screen &amp; Physical Button)</div>
        <p style="margin: 0 0 8px 0; font-size: 12.5px; color: var(--text-muted);">Keep your router looking like an ordinary home gateway during travel and keep an encrypted off-router capsule ready.</p>
        <ol style="margin: 0 0 10px 0; padding-left: 18px; font-size: 12.5px; line-height: 1.6;">
          <li><strong>Save an off-router backup first:</strong> Open <strong>Backup &amp; Restore</strong>, create an <strong>Encrypted System &amp; Travel Capsule</strong> (<code>sys-gateway-diag-YYYYMMDD-HHMM.bin</code> timestamped filename; dispatched via genuine <strong>RFC-2045 <code>multipart/mixed</code> MIME email attachments</strong> with <code>System Gateway</code> sender when email alerts are enabled), and download BOTH the capsule file and <code>gateway-restore-guide.txt</code> to your laptop, phone, or cloud drive before traveling.</li>
          <li><strong>Turn ON 8-Surface Discreet Mode (Cover Screen):</strong> Open <strong>Settings &amp; Tuning &rarr; Travel, Privacy Standby &amp; Anti-DPI Suite</strong> and enable <strong>Discreet Mode</strong> (plus optional <strong>Cover Mode Idle Auto-Lock</strong>). Browser tabs, login pages, menus, alerts, and the SSH CLI switch to plain "System Administration Gateway" labels and hide Help docs while active.</li>
          <li><strong>Arm the Physical Button Trigger (Optional):</strong> In the same card, set your router's physical <strong>WPS / Action button</strong> (3 deliberate presses within 5 seconds) to <code>Discreet Mode</code>, <code>Clear Keys</code>, or <code>Capsule Standby</code>.</li>
          <li><strong>Arm Smart Cold-Boot Standby Guard (Optional):</strong> Set <code>Smart Location-Aware Standby</code> so if the router loses power and boots away from your trusted home modem, it enters silent Cover Standby automatically.</li>
        </ol>
        <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;"><strong>CLI Shortcut:</strong> Run <code>wgopilot</code> &rarr; <code>9 -&gt; 6</code>, use <code>wgopilot --cold-boot-guard smart_standby</code>, and type <code>--pilot</code> at the Cover Mode prompt to unlock the Pilot menu.</div>
        <div class="help-connected-pills">
          <button type="button" class="help-popup-btn" onclick="window.navigate('backup')">🔐 Open Backup &amp; Restore</button>
          <button type="button" class="help-popup-btn" onclick="window.navigate('settings')">⚙️ Open Travel &amp; Stealth Settings</button>
        </div>
      </div>
    `
  },

  'glossary': {
    title: 'Glossary of Terms (A–Z Definitions & Technical Reference)',
    icon: '🔤',
    badge: 'Interactive Glossary',
    summary: 'Clear definitions and technical descriptions for networking, WireGuard®, OpenVPN®, and router concepts (for OpenWrt®)—plus 1-click shortcuts to each setting.',
    content: `
      <p style="margin-top: 0;">Every networking, cryptography, and WGOPilot™ term below includes both a clear <strong>Definition</strong> and a <strong>Technical Description</strong>—with 1-click buttons to jump straight to the matching control.</p>
      <div id="kb-glossary-Interactive-mount">
        <div class="help-tier-box">
          <div class="help-tier-title">🔤 A–Z Reference Index (48 Core Terms)</div>
          <div style="display: flex; flex-direction: column; gap: 10px;">
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">AllowedIPs (Routing Traffic Filter)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Tells WireGuard® which IP addresses should travel through the VPN tunnel. Full-Tunnel (0.0.0.0/0) sends all internet traffic through the VPN, while LAN-Only Split-Tunnel (e.g. 192.168.1.0/24) only uses the VPN to reach your home computers and NAS.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Cryptokey routing selector inside the [Peer] section of a VPN interface (WireGuard®). Outbound tunnels use 0.0.0.0/0 (via route metric 50 / Table 100 bypass); Inbound wgserver client profiles toggle between Full-Tunnel (0.0.0.0/0, ::/0) and LAN-Only (10.10.10.0/24 + router LAN subnet).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">AmneziaWG (Anti-DPI Packet Obfuscation)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A stealth upgrade to WireGuard® that scrambles packet headers and adds harmless decoy packets so restrictive hotel, campus, or national firewalls cannot recognize or block your VPN connection.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Kernel-space WireGuard® extension (kmod-amneziawg) injecting configurable junk packet counts/sizes (Jc, Jmin, Jmax), handshake padding (S1, S2), and custom 32-bit magic headers (H1–H4) to defeat Deep Packet Inspection (DPI) state machines.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Autopilot &amp; Self-Healing Daemon</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> WGOPilot™'s built-in 24/7 co-pilot that quietly checks your VPN tunnel every 5 minutes by default and automatically reconnects or switches to your backup server if your connection stalls.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Cron/daemon loop (/usr/share/wgopilot/helpers/autopilot.sh) monitoring Curve25519 handshake age (&lt;180s), ICMP RTT/packet loss thresholds, Stream Guard throughput (STREAM_GUARD_KBPS), sub-second Warm Standby endpoint promotion, and Two-Tier Notification Matrix dispatches (External Push via ntfy.sh™, Discord®, Telegram®, Webhook, SMTP Email + Peer Broadcast and In-App HUD for STEALTH_FALLBACK, OVPN_RESTARTED/OVPN_FAILOVER/OVPN_EXHAUSTED, DATA_CAP, PORT_FORWARD, BOOT_GUARD, KEY_ROTATED, and optional PEER_CONNECTED / NOTIFY_PEER_CONNECT; In-App Flight Recorder only for routine schedules).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Bufferbloat &amp; SQM / CAKE Traffic Shaping</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Bufferbloat is the lag spike that happens on video calls or games when someone else on your Wi-Fi downloads a huge file. SQM/CAKE acts like smart highway lane control so calls and gaming stay smooth even during big downloads.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Queueing discipline (sch_cake / fq_codel) and net.core.default_qdisc=fq tuning applied by the Workload &amp; CPU Optimizer to minimize queueing latency under saturated tunnel throughput.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Cabin Seal (Strict Kill Switch / Traffic Lock)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> An automatic safety valve that blocks your devices from accidentally sending unencrypted traffic over your normal ISP connection if the VPN tunnel ever drops (seals your home devices to your regular ISP by default, leaving separate Guest/IoT Wi-Fi networks independent unless you explicitly route them through the VPN).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Enforces strict fw4/nftables (or fw3/iptables) zone forwarding rules allowing LAN-&gt;wgopilot while dropping primary lan-&gt;wan forwarding (except explicitly marked 0x100 Table 100 split-tunnel bypass traffic); custom Guest or IoT firewall zones remain independent unless explicitly routed through the VPN zone.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Captive Portal (Hotel / Airport Wi-Fi Login Page)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The pop-up web page at hotels, airports, and cafes where you have to click 'Accept' or enter your room number before the Wi-Fi lets you online.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>HTTP/DNS interception gateway on upstream WLAN/WAN networks. WGOPilot™'s 5-Minute Captive Portal Login Assist temporarily pauses Strict Cabin Seal and DNS Shield so you can complete portal authentication, then automatically re-seals the firewall.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">CGNAT (Carrier-Grade NAT)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> When your ISP (like 5G cellular, Starlink®, or some fiber providers) shares a single public IP address among hundreds of homes. Because you don't get your own dedicated public IP, direct inbound connections from outside require a Mesh backup (like Tailscale® or ZeroTier®).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>ISP-level RFC 6598 (100.64.0.0/10) or shared-public-IP address translation that blocks unsolicited inbound UDP port forwards. Detected automatically by Inbound Server NAT posture diagnostics.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">CIDR Subnet Notation (e.g. /24, /32)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A short way of writing a range of IP addresses. Adding /32 after an IP means 'just this one device,' while /24 (like 192.168.1.0/24) means 'all 254 devices on that home/office network.'</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Classless Inter-Domain Routing prefix length indicating how many leading bits are fixed in the network mask (/24 = 255.255.255.0, /32 = single IPv4 host, /0 = all IPv4 addresses).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">conntrack (Connection Tracking Table)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Your router's live ledger of every active internet conversation across all phones, TVs, and computers. Clearing it when the VPN disconnects ensures no old unencrypted connection sneaks past your Kill Switch, and raising its limit helps P2P downloads stay fast.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Linux netfilter nf_conntrack state table tracking active NAT/firewall flows (nf_conntrack_max scaled to 16384 on &lt;256 MB RAM and 32768 on &gt;=256 MB RAM in the P2P Workload Profile; flushed via conntrack -F / /proc/net/nf_conntrack during Cabin Seal lockdown).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Curve25519 (WireGuard® Public &amp; Private Keys)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Modern, ultra-fast digital lock-and-key cryptography used by WireGuard®. Your Private Key stays locked inside your router's Hardware Vault, while your Public Key is shared with the VPN server to verify your identity.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>256-bit elliptic-curve Diffie-Hellman (ECDH) key exchange encoded as a 44-character Base64 string ending in '='. Validated by WGOPilot before encrypting into /etc/wgopilot/vault/.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">DDNS (Dynamic DNS Hostname)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A permanent domain name (like myhome.duckdns.org) that automatically updates whenever your home ISP changes your public IPv4 or IPv6 address, so your phone's Inbound VPN QR code and .ovpn profiles always know how to reach home.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Built-in 7-provider dual-stack DDNS updater (duckdns, noip, dynu, cloudflare, freedns, custom_url, and openwrt_ddns via ddns-scripts) bound strictly to the physical WAN interface (--interface) and paired with SERVER_ENDPOINT overrides in Inbound Server profiles.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Dead-Man's Switch (External Heartbeat URL)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> An external monitoring check (like Healthchecks.io or Uptime Kuma) that expects a periodic 'I'm alive' ping from your router. If your home loses power or internet, the external service alerts your phone because the pings stopped arriving.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Outbound HTTPS heartbeat ping dispatched by Autopilot to user-configured DEADMAN_URL / PEER_DEADMAN_URL endpoints on every health cycle.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">DNS Leak &amp; DNS Resolver Shield</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A privacy leak where your internet traffic goes through the VPN, but your router accidentally asks your regular ISP's phonebook (DNS server) which website you are visiting. WGOPilot™ forces DNS lookups inside the encrypted VPN tunnel to prevent leaks.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Verified via Akamai® whoami / resolver identity checks in the 5-Vector Security &amp; Leak Audit. Prevented by binding dnsmasq upstream resolvers to the VPN tunnel and blocking unencrypted WAN port 53 escape.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">DoH (DNS-over-HTTPS)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Wraps your domain name lookups inside encrypted HTTPS web traffic (Port 443) so restrictive networks cannot spy on or tamper with the websites or VPN servers your router is trying to look up.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Raw-IP HTTPS DNS resolution (resolve_via_doh against 1.1.1.1, 8.8.8.8, 9.9.9.9:5053) used by WGOPilot™ to bootstrap VPN endpoints and GitHub updates when upstream UDP/53 DNS is poisoned or blocked.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">DoT (DNS-over-TLS)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Encrypts website name lookups on a dedicated port (Port 853). Some phones and smart TVs try to use DoT directly to bypass your router's DNS filter—WGOPilot™ can block direct DoT escapes so every lookup stays inside your VPN.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>RFC 7858 TLS-encrypted DNS transport over TCP port 853. Blocked on LAN egress when BLOCK_DOT_DOH=1 is enabled in Advanced Settings so clients cannot bypass router dnsmasq leak protection or RAM DNS Shield filtering.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Double-Hop Remote Client Routing</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> When your phone connects back to your home router's Inbound VPN Server, Double-Hop sends your phone's internet traffic back out through your commercial VPN tunnel—giving you home LAN access AND commercial VPN privacy at the same time.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Chains wgserver inbound peer forwarding directly into the outbound wgopilot/tun_ovpn firewall zone with fail-closed drop rules if the outbound VPN tunnel drops.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Double-NAT Topology (Router Behind ISP Modem/Gateway)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Happens when your router (OpenWrt®) is plugged into an ISP modem/router combo box that has its own private network (like 192.168.1.x). For your phone to connect home from outside, the ISP modem needs a Port Forward (or UPnP) pointing your VPN port (e.g. UDP 51821) to your router (OpenWrt®).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Detected when the router's physical WAN interface holds an RFC 1918 private address (192.168.x.x, 10.x.x.x, 172.16-31.x.x) while external public IP differs. Cleared automatically to '🟢 UPSTREAM PORT FORWARD VERIFIED' once an external peer handshake is verified.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Gate Select Mode (Provider Pool vs. Fastest Server vs. Manual)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Controls how WGOPilot™ connects to your chosen city: under Provider-Aware Gate Mode, Surfshark® Standard automatically offers 'Provider Pool (Auto)' and 'Static Config Mode' (while Surfshark® Static IP / MultiHop and NordVPN® offer 'Fastest Server' &amp; 'Manual'). 'Provider Pool' (🟢 Optimal default for 4K UHD Streaming &amp; Whole-Home on NordVPN® / Surfshark®) connects via the provider's separate City/Country Pool domain (where the provider dynamically assigns a backend node from its internal pool—separate from standalone individual servers; individual pool servers cannot be picked directly), locks onto that gateway IP for the entire session (zero mid-movie shifts), and protects playback with Active Stream Guard (1500 KB/s) and Warm Standby failover; 'Fastest Server' connects to the lowest-load standalone individual server from the city's public server cluster (unrelated to the pool); 'Manual' lets you choose either the City Pool domain (at the top) or any standalone individual server from the city's individual-server list.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Configures GATE_SELECT (pool | server | manual | dedicated | custom) in /etc/wgopilot.conf. For pool-capable providers (*.wg.nordhold.net, *.prod.surfshark.com in standard group), connect-time DNS resolution pairs the pool-assigned IPv4 with its exact Curve25519 PublicKey from cache.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Handshake (WireGuard® Cryptographic Heartbeat)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The secret security check-in between your router and the VPN server every 2 minutes that proves the tunnel is alive and rotates encryption keys.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Noise_IKpsk2 ephemeral session key exchange occurring every ~120 seconds during active traffic. Handshake age &gt;180 seconds triggers Autopilot health probes and failover.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Hardware Vault (AES-256-CBC Encrypted Credential Store)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A locked digital safe on your router where WGOPilot™ stores your WireGuard® private keys (including Surfshark® WireGuard® Private Key), provider credentials (NordVPN® Access Token, Mullvad® 16-digit Account Number, PIA® Account Login username:password), and email passwords in encrypted form so they are never left lying around in plain text.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>AES-256-CBC + PBKDF2 encrypted key store (/etc/wgopilot/vault/, 0600 permissions) keyed to unique hardware identifiers with an automatic self-healing shadow backup (/etc/wgopilot/vault/.backup/).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">IATA Airport Code (3-Letter City Shortcut)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets you fly to any VPN city by typing its 3-letter airport code—like CLT for Charlotte, ATL for Atlanta, LHR for London, or NRT for Tokyo—in the Web Cockpit, Spotlight (Ctrl+K), or SSH CLI (wgopilot clt).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>225+ built-in 3-letter airport code mappings in /usr/share/wgopilot/helpers/aliases.txt resolved by lookup_city.sh alongside custom user aliases in /etc/wgopilot/aliases.conf.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Keepalive (PersistentKeepalive NAT Heartbeat)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A tiny empty packet sent every 15–25 seconds so your ISP modem or mobile carrier doesn't think the VPN connection is idle and close the door on incoming replies.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>WireGuard® PersistentKeepalive interval (default 25s for fiber/cable; 15s recommended for 5G cellular, Starlink®, or CGNAT).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">MSS Clamping (TCP Maximum Segment Size)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Automatically trims web packets slightly so they fit comfortably inside the VPN tunnel envelope without getting cut in half or causing web pages to stall.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Firewall mangle rule (tcp flags syn tcp option maxseg size set rt mtu in fw4/nftables) that dynamically clamps TCP SYN MSS to Path MTU minus 40/60 bytes.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">MTU (Maximum Transmission Unit)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The maximum size (in bytes) of a single data packet sent over your network—like the height clearance on a highway tunnel. Because VPN encryption adds a wrapper around every packet, WGOPilot™ uses a safe default MTU of 1350 (preventing stalled websites across home fiber/cable, PPPoE, cellular, and travel Wi-Fi; up to 1420 max or 1320 for AmneziaWG).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Layer-3 interface packet ceiling on wgopilot / tun_ovpn (WGOPilot™ default: 1350 bytes, clamping TCP MSS to 1310B). Standard Ethernet (1500) minus WireGuard® IPv4/IPv6 UDP overhead (60–80 bytes) = 1420 bytes max (1350 default avoids PPPoE/Double-NAT/5G fragmentation; 1320 for AmneziaWG/cellular). Tunable via the Path MTU Binary Prober (wgopilot -d -&gt; MTU Prober).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">NAT66 (IPv6 Network Address Translation)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets your home IPv6 devices share your VPN server's IPv6 address—just like normal IPv4 home routers do—when you enable IPv6 Tunnel mode.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Stateful IPv6-to-IPv6 masquerading (ip6tables / fw4 inet masquerade on wgopilot zone) used when IPV6_MODE=tunnel routes private ULA LAN IPv6 clients through a single-address WireGuard® IPv6 tunnel interface.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">netifd (Network Interface Daemon for OpenWrt®)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The core background service inside OpenWrt® that turns your router's Ethernet, Wi-Fi, WAN, and VPN interfaces on and off and keeps their IP addresses up to date.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Network Interface Daemon for OpenWrt® managing /etc/config/network stanzas (wan, lan, wgopilot, wgserver), DHCP leases, static routes, and hotplug.d/iface events (e.g., ACTION=update WAN DHCP route re-pinning).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">nftables / fw4 &amp; nftset (Router Firewall Engine for OpenWrt®)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The built-in high-speed traffic police inside modern routers (OpenWrt®) that enforces your Kill Switch (Cabin Seal) and directs bypassed apps or devices around the VPN.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>OpenWrt® 22.03–25.12 netfilter framework (inet fw4) and dynamic IP sets (nftset wan_bypass_v4 / wan_bypass_cidrs populated by dnsmasq-full). WGOPilot also supports legacy fw3 (iptables + ipset) on OpenWrt® 21.02.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">OpenVPN® Stealth TCP :443 Mode</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Disguises your VPN connection as normal HTTPS secure website traffic on Port 443 so strict hotel, school, or workplace Wi-Fi networks that block standard VPNs let you right through—and stays active across router reboots until UDP recovers.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Runs the on-demand openvpn-openssl daemon over TCP port 443 on interface tun_ovpn inside the wgopilot firewall zone. Triggered manually or via Autopilot UDP-blocked -&gt; TCP :443 failover; init_wgopilot.sh restores active Stealth :443 across reboots with safe fallback to WireGuard®, while cross-switching pre-validates .ovpn + Vault credentials before disconnecting.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">PBR (Policy-Based Routing)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Smart traffic rules that let your router send some devices or websites straight to your regular internet while keeping everything else inside your encrypted VPN tunnel.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Linux kernel ip rule / fwmark (0x100) traffic steering that directs matched source LAN devices, interfaces, or dnsmasq nftset/ipset destination IPs to Routing Table 100 (native physical WAN gateway) instead of the default VPN route.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">PresharedKey (PSK — Post-Quantum Symmetry Layer)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> An optional extra secret password shared between two WireGuard® peers that adds an extra layer of future-proof encryption on top of your standard keys.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Optional 256-bit symmetric key mixed into the WireGuard® HKDF key derivation chain to provide post-quantum resistance against store-now-decrypt-later attacks.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">QoS (Quality of Service Traffic Prioritization)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Gives priority to time-sensitive traffic—like video calls, voice chat, and online games—so big downloads or backups don't cause stuttering or lag.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Traffic classification and fair-queueing disciplines (CAKE / fq_codel / SQM) tuned to minimize queueing latency and prevent single high-bandwidth flows from starving interactive packets across the VPN link.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">QUIC (UDP-Based HTTP/3 Web Protocol)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A newer fast web protocol used by Chrome, YouTube, and streaming apps over UDP Port 443. On some setups it can bypass domain split-tunneling or stall behind strict firewalls—blocking QUIC makes browsers fall back to standard HTTPS (TCP).</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>RFC 9000 UDP-based transport on port 443 (HTTP/3). Optional BLOCK_QUIC=1 firewall rule rejects LAN-&gt;WAN/VPN UDP:443 to force deterministic TCP/TLS fallback for cleaner split-tunneling and MSS clamping.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Remote Management Guard (Away Mode)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A travel safety net for your Inbound VPN Server. Turn it ON before leaving home so your router self-heals its inbound server every 5 minutes, opens a backup port (:443) for hotel Wi-Fi, alerts your phone if your home IP changes, and auto-starts your Mesh backup if a lockout occurs.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Health monitor policy in autopilot.sh verifying wgserver interface health, UDP fallback port DNAT redirect (e.g. :443 -&gt; :51821), WAN IP/NAT drift alerts, and automatic mesh daemon (Tailscale® / ZeroTier®) activation on CGNAT.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">rp_filter (Reverse Path Filtering)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A Linux security check that drops packets arriving on an unexpected interface. WGOPilot™ uses loose mode (2) so Split-Tunneling and Inbound VPN replies work cleanly without getting dropped by mistake.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Linux kernel sysctl (net.ipv4.conf.*.rp_filter): strict mode (1) breaks asymmetric Policy-Based Routing (Table 100) and multi-WAN setups; WGOPilot™ configures loose mode (2) to allow valid split-tunnel return paths while blocking martian spoofing.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">rpcd (OpenWrt® Remote Procedure Call Daemon)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The secure built-in messenger inside OpenWrt® that lets the Web Cockpit talk to your router after you sign in with your router password.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>OpenWrt® ubus RPC daemon serving authenticated JSON-RPC calls over uhttpd (/ubus), executing WGOPilot™'s native ucode plugin (/usr/share/rpcd/ucode/wgopilot on 22.03–25.12) or POSIX shell bridge (/usr/libexec/rpcd/wgopilot on 21.02) under ACL /usr/share/rpcd/acl.d/luci-app-wgopilot.json.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">RPS / XPS Multi-Core CPU Packet Steering</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Spreads VPN encryption work evenly across all CPU cores inside your router instead of overloading just one core, boosting your maximum VPN download and upload speeds.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Receive/Transmit Packet Steering (RPS/XPS) and Receive Flow Steering (RFS) bitmask assignment across /sys/class/net/*/queues/rx-*/rps_cpus.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Site-to-Site LAN CIDR (Branch/Cabin Router Linking)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Connects two entire home or office routers together (like your main house and a vacation cabin) so devices in both locations can reach each other directly. Leave this box blank for regular phones and laptops.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Appends a remote router's LAN subnet (e.g. 192.168.50.0/24) to the Inbound Server peer's AllowedIPs and installs kernel return routes into wgserver.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">skuid (Socket User-ID Firewall Matching)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A firewall rule check that identifies traffic created by the router itself versus traffic coming from your home phones and laptops—helping WGOPilot™ keep its own recovery checks separate from locked-down LAN devices.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>nftables meta skuid socket-owner match on the local OUTPUT hook used to distinguish router-originated control-plane sockets from forwarded LAN traffic while enforcing zero-leak Cabin Seal rules.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">SMTPS (TLS-Encrypted Outbound Email Alerts)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets your router send encrypted alert emails and diagnostic reports directly through your email account (like Gmail, iCloud, Outlook, or Fastmail) using an App-Specific Password stored in the Hardware Vault.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>STARTTLS (:587) or Implicit TLS (:465) SMTP delivery via curl/msmtp using AES-256 Vault credentials, routed with physical WAN fallback if the VPN tunnel is down.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Split-Tunneling (Device, App, Domain &amp; SSID Bypass)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets you choose specific devices (like an Apple TV or work laptop) or specific websites (like your bank or Netflix) to use your normal home internet directly, while the rest of your home stays protected on the VPN.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Policy-based routing (PBR) using fwmark 0x100 and Linux Routing Table 100 to route matched source MACs/IPs, destination domains (nftset/ipset), or physical interfaces/SSIDs directly via the physical WAN gateway.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Table 100 (Linux Policy Routing Bypass Table)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The express lane inside your router that carries Split-Tunneled devices and websites directly out to your regular ISP internet connection, bypassing the VPN tunnel.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Dedicated Linux kernel routing table (ip route show table 100 / ip rule add fwmark 0x100 lookup 100 priority 100) populated with the physical WAN default gateway.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">TAI64N (WireGuard® Replay-Proof Timestamp)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A precision timestamp WireGuard® puts inside every connection handshake to stop attackers from replaying old packets. Because most routers lack a clock battery, WGOPilot™ automatically syncs the clock over HTTPS after a power outage so handshakes never get rejected.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>12-byte monotonically increasing TAI64N timestamp embedded in WireGuard® Noise_IKpsk2 handshake initiation messages; if the router clock jumps backward after cold boot, peers reject handshakes until NTP or HTTPS Date: clock sync corrects system time.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">TTL (Packet Time-to-Live &amp; Hotspot Masking)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A hop counter attached to every internet packet. Mobile carriers and hotels sometimes check this counter to detect travel routers and throttle tethered devices—enabling TTL Masking sets a consistent value (like 65) so your router blends in like a normal phone or laptop.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>IPv4 TTL / IPv6 Hop Limit mangle rule (STEALTH_TTL in fw4/nftables or fw3/iptables) rewriting egress hop counts on WAN/tether interfaces to normalize downstream LAN hop decrements.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">ucode (OpenWrt® Embedded Scripting Runtime)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> The lightweight, high-speed scripting engine built directly into modern OpenWrt® routers (22.03–25.12) that powers WGOPilot™'s Web Cockpit without needing Python or Node.js.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Native C-embedded ECMAScript-like runtime powering OpenWrt® fw4, LuCI, and rpcd-mod-ucode (/usr/share/rpcd/ucode/wgopilot), keeping WGOPilot™'s backend fast with minimal RAM and flash footprint.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">UPnP &amp; NAT-PMP (Automatic Port Forwarding)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A feature that lets your router automatically ask an upstream ISP modem to open a port (or lets VPN providers like PIA®/Proton VPN® assign an incoming P2P/gaming port) without manual modem setup.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Universal Plug and Play (IGD) and NAT Port Mapping Protocol used for Double-NAT inbound server pinhole requests and outbound VPN provider dynamic port forwarding.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">VLAN (Virtual Local Area Network)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets one physical router run separate isolated networks—like a Main Home Wi-Fi, a Guest Wi-Fi, and a Smart-Home/IoT network—so you can send one network through the VPN and another straight out your regular ISP.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>IEEE 802.1Q tagged network segmentation or logical OpenWrt® bridge/interface (e.g., br-guest, br-iot, eth0.20) selectable for interface-wide WAN bypass in Split-Tunneling (#/split-tunnel -&gt; Network/VLAN).</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">Warm Standby Failover Gate</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> A pre-selected backup VPN server (or backup .conf file) kept ready in the wings. If your primary VPN server ever goes down, Autopilot switches you to your Warm Standby in under 1 second.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Pre-staged secondary WireGuard® endpoint/profile (STANDBY_PIN / is_standby) promoted by autopilot.sh via zero-downtime wg set peer endpoint replacement.</code></div>
              </div>
            <div style="padding: 10px 12px; border-radius: 6px; border: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
                <div style="font-weight: 800; color: var(--accent-cyan); font-size: 13px;">WoL (Wake-on-LAN Magic Packet)</div>
                <div style="font-size: 12.5px; margin-top: 4px; color: var(--text-main);"><strong>Definition:</strong> Lets you press a button while connected remotely from your phone or laptop to wake up a sleeping desktop PC or NAS at home over its Ethernet cable.</div>
                <div style="font-size: 12px; margin-top: 4px; color: var(--text-muted);"><strong>Technical Description:</strong> <code>Layer-2 broadcast frame (0xFFFFFFFFFFFF followed by 16 repetitions of the target device's 48-bit MAC address) transmitted across br-lan.</code></div>
              </div>
              </div>
          </div>
        </div>
      </div>
    `
  },

  'troubleshooting': {
    title: 'Troubleshooting & Common Questions (Symptom → 1-Click Fix)',
    icon: '🩺',
    badge: 'Self-Service FAQ',
    summary: 'Instant answers and 1-click diagnostic tools for the 10 most common VPN, streaming/banking, Inbound Server Double-NAT/CGNAT, hotel Wi-Fi, and speed questions.',
    content: `
      <p style="margin-top: 0;">Find your symptom below to understand why it happens and open the exact 1-click WGOPilot™ fix in place:</p>
      <div style="display: flex; flex-direction: column; gap: 10px;">
        <details class="help-tech-details" open>
          <summary>1. A banking website, ticket checkout, or streaming app blocks my VPN — how do I fix it without turning off the VPN?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Many banks, payment portals, and streaming services block shared VPN exit IPs. Use <strong>Split-Tunneling</strong> (Linux Table 100) to route just that domain, app preset, or streaming box directly through your normal home ISP while keeping every other device and site inside the encrypted VPN.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-domains')">🪟 Open Domain &amp; App Bypass</button>
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('split-devices')">🪟 Open Device Split-Tunneling</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>2. Inbound Server shows "Double-NAT Topology Detected" — what does that mean and how do I connect my phone?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Double-NAT means your router (OpenWrt®)'s WAN port is plugged behind an upstream ISP modem/router combo box with a private IP (such as <code>192.168.1.x</code>). Log in to your ISP modem/router, create a <strong>UDP Port Forward</strong> for port <code>51821</code> (and optional fallback <code>443</code>) pointing to your router (OpenWrt®)'s WAN IP, or try <strong>🔌 Attempt UPnP Port Mapping</strong>. As soon as an external peer completes a handshake, the warning banner automatically clears to <strong><code>🟢 UPSTREAM PORT FORWARD VERIFIED</code></strong>.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('server-remote-guard')">🪟 Open Remote Guard &amp; Mesh</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>3. My ISP uses 5G Cellular, Starlink®, or CGNAT — how can I connect home remotely without port forwarding?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">CGNAT shares one public IP across many customers, so inbound UDP port forwards cannot reach your home modem. Enable WGOPilot™'s 1-click <strong>Mesh Backup (Tailscale® or ZeroTier®)</strong> inside Remote Management Guard—it dials out from your router to establish a secure encrypted bridge you can reach from anywhere.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('server-remote-guard')">🪟 Configure Mesh Backup (Tailscale® / ZeroTier®)</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>4. My VPN is connected, but some websites stall or load half-way</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">This classic symptom happens when encrypted VPN packets exceed your upstream ISP, PPPoE, cellular, or hotel Wi-Fi packet ceiling (<strong>MTU</strong>) and get silently dropped. Run the <strong>Path MTU Binary Prober</strong> to measure the exact largest non-fragmented packet size and verify <strong>TCP MSS Clamping</strong> is enabled.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('settings-mtu')">🪟 Open Path MTU Prober</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>5. My VPN download/upload speeds are slower than expected</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">First run the <strong>ISP WAN vs. VPN Bottleneck Analyzer</strong> to compare raw ISP speed against VPN tunnel throughput and check whether your router CPU is hitting single-core saturation. Then use the <strong>Workload &amp; CPU Optimizer</strong> to enable multi-core <strong>RPS/XPS Packet Steering</strong>, SQM/CAKE bufferbloat control, and optimal socket buffers.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.navigate('speedtest')">🚀 Open Bottleneck Analyzer</button>
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('settings-workload')">🪟 Open Workload &amp; CPU Optimizer</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>6. Hotel, airport, or workplace Wi-Fi blocks my VPN from connecting (Handshake never completes)</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Restrictive public and corporate networks often drop UDP ports or use Deep Packet Inspection (DPI). Launch <strong>Connect Safely on Hotel &amp; Public Wi-Fi (Captive Portal + MAC Privacy)</strong> to apply safe travel MTU, DoH DNS bootstrap, and MAC privacy—or run <strong>Bypass Blocked Hotel &amp; Office Wi-Fi (OpenVPN® Stealth TCP :443)</strong> to blend in with HTTPS web traffic.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openQuickSetupModal('qs-restricted-wifi')">🚀 Launch Hotel &amp; Public Wi-Fi Wizard</button>
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('ovpn-engine')">🪟 Open OpenVPN® Stealth TCP :443</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>7. How do I sign in to a hotel or cafe Captive Portal login page while Strict Cabin Seal (Kill Switch) is active?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Never disable your protections permanently! Click the <strong>🏨 5-Min Captive Portal Login Assist</strong> button on the Cockpit Traffic Lock banner (or in Network Settings). WGOPilot™ temporarily opens a 5-minute window so you can accept the hotel/airport terms page, then automatically re-seals Cabin Seal and DNS Shield.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.navigate('cockpit')">✈️ Open Flight Cockpit</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>8. My phone connects to my Inbound VPN Server on cellular data, why can't I reach my home NAS or PC?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Verify three items: (1) Check your <strong>Remote Client Routing Policy</strong> is set to <em>Full-Tunnel</em> or <em>LAN-Only</em> (and that your phone's <code>AllowedIPs</code> includes your home LAN subnet), (2) ensure <strong>Guest LAN Isolation (<code>SERVER_ISOLATE_LAN</code>)</strong> is turned <strong>OFF</strong> for your own travel devices, and (3) check that your Windows PC or NAS firewall allows traffic from your Inbound VPN Server (WireGuard®) subnet (e.g. <code>10.10.10.0/24</code>).</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.openCardPopup('server-profile-cfg')">🪟 Open Remote Client Profile Policy</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>9. My VPN disconnected and now none of my devices have internet access</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">That is <strong>🔒 Strict Cabin Seal (Traffic Lock)</strong> doing its job—preventing your home devices from leaking unencrypted traffic onto your ISP while the VPN tunnel is down. Open <strong><code>#/cockpit</code></strong> and use the Traffic Lock banner's 1-click <strong>🛫 Reconnect</strong> button (or <strong>🔓 Temporarily Unseal</strong> if you intentionally want unencrypted WAN access).</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.navigate('cockpit')">🛫 Open Cockpit Traffic Lock</button>
            </div>
          </div>
        </details>

        <details class="help-tech-details">
          <summary>10. How do I run a complete health check and auto-fix common router issues in 1 click?</summary>
          <div style="padding: 12px 14px; font-size: 12.5px; line-height: 1.6;">
            <p style="margin-top: 0;">Open <strong>Diagnostics &amp; Recorder (<code>#/diagnostics</code>)</strong> (or run <code>wgopilot doctor</code> over SSH) to execute the <strong>12-Point Self-Analyzer &amp; Auto-Doctor</strong>, inspect live firewall/Table 100 drift, and generate a fully sanitized diagnostic bundle.</p>
            <div class="help-connected-pills">
              <button type="button" class="help-popup-btn" onclick="window.navigate('diagnostics')">🩺 Run 12-Point Self-Analyzer &amp; Auto-Doctor</button>
            </div>
          </div>
        </details>
      </div>
    `
  },
  'servers': {
    title: 'Select Destination Flight Gate (Card Help)',
    icon: '🌐',
    badge: 'Destinations',
    summary: 'Search and board VPN servers worldwide using 225+ built-in 3-letter IATA airport codes, Custom Aliases, Country/City cards, or Recent Destinations.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The <strong>Destinations (<code>#/servers</code>)</strong> screen lets you switch your router's virtual location in one click:</p>
      <ul>
        <li><strong>Instant Above-the-Fold Search:</strong> Type any country, city, 2-letter ISO code (<code>US</code>, <code>DE</code>, <code>JP</code>), 3-letter airport code (<code>ATL</code>, <code>ORD</code>, <code>LHR</code>, <code>FRA</code>), or Custom Alias into the top search bar. Matching cities appear immediately above the fold in the <strong>🎯 Direct Match — Click to Fly</strong> bar so you never have to scroll.</li>
        <li><strong>🏷️ Custom Destination Aliases:</strong> Create memorable nicknames like <code>home</code>, <code>hq</code>, or <code>streaming</code> that point to your favorite city, and fly to them from the Web UI or via SSH (<code>wgopilot home</code>).</li>
        <li><strong>🕘 Recent Destinations:</strong> Quickly re-board any of your last 8 flown destinations with a single click.</li>
        <li><strong>Provider-Aware Gate Select Modes — City/Country Pools vs. Individual Servers:</strong> Under <strong>Provider-Aware Gate Mode</strong>, <strong>Surfshark® Standard</strong> automatically offers <em>Provider Pool (Auto)</em> and <em>Static Config Mode</em>, while <strong>Surfshark® Static IP / MultiHop</strong> and <strong>NordVPN®</strong> offer <em>Fastest Server</em> and <em>Manual</em>. Choose <em>Provider Pool</em> (connects via the provider's separate City/Country Pool domain, where the provider dynamically assigns a backend node from its internal pool—individual pool servers cannot be picked directly), <em>Fastest Server</em> (connects to the lowest-load standalone individual server from the city's public individual-server cluster, unrelated to the pool), <em>Manual Picker</em> (choose either the City Pool domain at the top or any standalone individual server from the city's individual-server list), or <em>Static Config Mode</em> (<code>.conf</code> / <code>.ovpn</code> files). <strong>Why Pools matter:</strong> A City/Country Pool is a separate provider-managed server pool reachable only through its pool domain behind a load-balanced / double-NAT ingress gateway (distinct from the standalone individual-server list). WGOPilot™ resolves the pool domain, pairs the matching key, and automatically re-binds via DDNS/Autopilot if the pool rotates—no manual <code>.conf</code> juggling required.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Airport &amp; Alias Resolution:</strong> Built-in IATA airport and city alias mappings reside in <code>/usr/share/wgopilot/helpers/aliases.txt</code> (with fallback to <code>/etc/wgopilot/aliases.txt</code>), while custom user aliases are persisted in <code>/etc/wgopilot/aliases.conf</code> and resolved by <code>lookup_city.sh</code>.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot atl</code> (fly by IATA code or alias), <code>wgopilot</code> Option <code>2</code> (A–Z sorted country/city picker with <code>[n/p]</code> pagination, <code>[a-z]</code> / <code>/a</code> instant letter jump, left-gutter <code>⭐</code> active markers, 1 Hz CLI progress spinner, and unified <code>0) ⬅️ Previous Menu (or Enter/q)</code> footer), <code>wgopilot -s atl</code> (interactive server gate picker with <code>B</code> 42-col Gate Select picker menu, <code>W#</code> Warm Standby pin, and <code>S#</code> config save), or <code>/usr/share/wgopilot/helpers/alias_manager.sh</code>.</p>
        </div>
      </details>
    `
  },

  'servers-city-picker': {
    title: 'Manual Gate Picker (City Server List, Pool Gateway & Standby Pinning)',
    icon: '🎯',
    badge: 'Manual Gate Picker',
    summary: 'Connect via the city\'s separate provider-managed Pool Gateway, or inspect real-time load for standalone individual servers in the city, pin a Warm Standby failover gate, or save a server as a .conf profile.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The <strong>Manual Gate Picker</strong> opens whenever you click a city card on <strong>Select Destination (<code>#/servers</code>)</strong> so you can choose either the City Pool domain (at the top) or any standalone individual server from the city's individual-server list:</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>🌐 City Pool Gateway (Provider-Managed Pool):</strong> Click the pool domain at the top to connect via the provider's separate City/Country Pool gateway. The provider's ingress gateway dynamically assigns a backend node from its internal pool (individual servers inside a pool cannot be picked directly, and this pool is completely separate from the standalone individual servers listed below).
            </div>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>🏆 Top 5 Recommended Gates &amp; All Gates List:</strong> Displays the city's standalone individual-server cluster sorted by real-time load percentage (lowest load first)—this list is completely separate from the City Pool above. Click the City Pool domain at the top to use the provider-managed pool, or click any standalone individual server below to connect directly to that server.
            </div>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>📌 Standby Button:</strong> Pins that specific server as your <strong>Warm Standby Failover Gate</strong> so Autopilot can swap to it in under 1 second if your primary server drops.
            </div>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>💾 Save .conf Button:</strong> Saves that server as a standalone WireGuard® <code>.conf</code> profile in <code>/etc/wgopilot/wg_config/</code> (with keys encrypted in the Hardware Vault).
            </div>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>🏷️ City Aliases Button:</strong> Opens the city alias popup to view, create, edit, or delete personal shortcuts (e.g., <code>home</code>, <code>work</code>, <code>melb</code>) for this city so you can board it in 1 click or via SSH (<code>wgopilot &lt;alias&gt;</code>).
            </div>
          </li>
        </ul>
      </div>
      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Zero-Exposure Server Key Resolution:</strong> Server public keys are never exposed in the browser DOM; when you click <strong>📌 Pin Standby</strong> or <strong>💾 Save .conf</strong>, the router resolves the server's Curve25519 public key directly from the local provider cache via <code>lookup_city.sh</code> and encrypts credentials in <code>/etc/wgopilot/vault/</code>.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot -s &lt;city&gt;</code> (interactive 42-column server gate picker with <code>1-N</code> connect, <code>W#</code> Warm Standby pin, and <code>S#</code> save <code>.conf</code>).</p>
        </div>
      </details>
    `
  },

  'ovpn-engine': {
    title: 'Outbound Protocol Engine (WireGuard® & OpenVPN®)',
    icon: '🛡️',
    badge: 'Dual-Protocol Engine',
    summary: 'Lightweight on-demand OpenVPN® engine with automatic .ovpn profile sanitization, Hardware Vault credential injection, and UDP-blocked -> TCP :443 Stealth failover.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>While <strong>WireGuard®</strong> is your router's fastest everyday protocol, some restrictive hotel, campus, corporate, or in-flight Wi-Fi networks block all UDP traffic. The <strong>On-Demand OpenVPN® Engine</strong> keeps you connected anywhere:</p>
      <ul>
        <li><strong>On-Demand 1-Click Install / Remove:</strong> By default, OpenVPN® packages are not installed to save router flash space. Click <strong>Install OpenVPN® Engine</strong> on <code>#/configs</code> (or via <code>⋮</code> on Settings) to install <code>openvpn-openssl</code> + <code>kmod-tun</code> (~450 KB) on demand, or remove it anytime with 1 click.</li>
        <li><strong>Dropzone <code>.ovpn</code> Import &amp; Sanitization:</strong> Upload any standard <code>.ovpn</code> profile. WGOPilot™ automatically strips incompatible desktop-only directives and binds the tunnel to <code>tun_ovpn</code>.</li>
        <li><strong>Stealth TCP <code>:443</code> Mode, Autopilot Fallback &amp; Reboot Persistence:</strong> OpenVPN® over <code>TCP :443</code> looks like standard HTTPS web traffic, bypassing strict UDP firewalls. When <strong>Autopilot Stealth Fallback</strong> is enabled, your router automatically switches to OpenVPN® TCP <code>:443</code> if WireGuard® UDP handshakes are blocked, probes UDP every 30 minutes to fail back, and restores active Stealth <code>:443</code> across reboots via <code>init_wgopilot.sh</code> (with safe fallback to WireGuard® if needed).</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>RAM-Only Ephemeral Credentials &amp; Pre-Validated Cross-Switching:</strong> OpenVPN® service credentials stored in the AES-256 Hardware Vault are decrypted into <code>/tmp/wgopilot_ovpn_auth</code> (<code>0600</code>) with <code>auth-nocache</code> only during daemon startup and wiped from RAM immediately after initialization. When switching between WireGuard® and OpenVPN®, <code>openvpn_engine.sh</code> pre-validates the <code>.ovpn</code> profile and Vault credentials before disconnecting WireGuard® while keeping Cabin Seal and DNS leak protection locked.</p>
          <p><strong>Shared Firewall Zone &amp; Split-Tunneling:</strong> <code>tun_ovpn</code> attaches directly to the <code>wgopilot</code> firewall zone, so Strict Cabin Seal (Kill Switch), Device Split-Tunneling (Table 100), and Domain Bypass sets apply identically whether flying on WireGuard® or OpenVPN®.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot ovpn status|install|remove|connect|disconnect</code>.</p>
        </div>
      </details>
    `
  },

  'cockpit-status': {
    title: 'Flight Deck & Live Telemetry HUD',
    icon: '✈️',
    badge: 'Flight Deck',
    summary: 'The primary cockpit instrument panel providing real-time tunnel state, active server identity, physical geo-location, and primary connection control.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The Flight Deck is your main control screen for connecting to and monitoring your VPN:</p>
      <ul>
        <li><strong>Power Switch:</strong> Click the large toggle to connect or disconnect the VPN tunnel router-wide.</li>
        <li><strong>Departure Runway:</strong> Shows whether your VPN is connected (Clear 🟢) or offline (Idle ⚪). WireGuard® refreshes handshakes every 120 seconds.</li>
        <li><strong>Cabin Seal, Mobile Auto-Collapsed HUD &amp; Unified Pause / Captive Portal Modal:</strong> On mobile screens (<code>&lt;= 640px</code>), the 4-gauge HUD automatically collapses on non-Cockpit pages (unless explicitly expanded) to maximize working space. When the VPN disconnects while Cabin Seal is STRICT, Cockpit displays a prominent Traffic Lock Active banner (and CLI shows <code>Skies (WAN) : 🔒 Sealed by Cabin Seal</code>) with 1-click rescue actions (<strong>🛫 Reconnect VPN</strong>, <strong>🔓 Temporarily Unseal</strong>) plus the unified <strong>Pause / Hotel Wi-Fi Captive Portal Assist</strong> modal (<code>⏸️ Normal Temporary Pause</code> + <code>🏨 Hotel / Airport Wi-Fi Captive Portal Assist</code>).</li>
        <li><strong>Guided Connection Recovery Modal:</strong> Automatically opens if a VPN connection (WireGuard® or OpenVPN®) fails to handshake or lacks Hardware Vault credentials, offering 5 in-place Card Popup recovery actions: <em>Retry Connection</em>, <em>Open Warm Standby &amp; Failover</em>, <em>Check Hardware Vault Keys</em>, <em>Connect Safely on Hotel &amp; Public Wi-Fi</em>, and <em>Network, MTU &amp; DNS Tuning</em>.</li>
        <li><strong>Gate Mode:</strong> <em>Provider Pool</em> connects via the provider's City/Country Pool domain, where the provider dynamically assigns a backend node from its internal pool (separate from standalone individual servers; individual pool servers cannot be picked directly); <em>Fastest Server</em> connects to the lowest-load standalone individual server from the city's public individual-server cluster (unrelated to the pool); <em>Manual Picker</em> lets you choose either the City Pool domain (at the top) or any standalone individual server from the city's individual-server list.</li>
        <li><strong>Away Mode (Remote Guard):</strong> One-click status badge on the Cockpit card showing whether your anti-lockout travel monitor and fallback port are armed.</li>
        <li><strong>Dynamic SVG Network Topology Map:</strong> Visualizes the live end-to-end encrypted data path from your LAN clients through the router firewall zone (<code>wgopilot</code> / <code>tun_ovpn</code>) and out to the active VPN exit gateway or bypassed ISP WAN.</li>
        <li><strong>System Integrity Drift Alert Banner:</strong> Continuously verifies that live router firewall zones, nftables rules, and Policy Routing Table 100 match your saved WGOPilot™ configuration—displaying a high-visibility alert banner with a 1-click <strong>🛠️ Fix &amp; Restore My Protections</strong> button if out-of-band system changes are detected.</li>
        <li><strong>Router Site Label (<code>🏷️</code> Multi-Router ID):</strong> Click the top-right router hardware badge on any screen to set a custom label (e.g. <code>Home</code>, <code>Cabin</code>, <code>Office-HQ</code>). It also updates your browser tab title (<code>[Home] WGOPilot™</code>) when managing multiple routers.</li>
        <li><strong><code>⋮</code> Related Cards In-Place Popup Modal:</strong> Click the <code>⋮</code> menu on any card header to open a related configuration or diagnostic card in an in-place popup modal (with <strong>✓ OK</strong> field validation and <strong>✕ Cancel</strong> snapshot undo) without leaving your current page.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Interface Binding:</strong> The active VPN tunnel (WireGuard®) binds to network interface <code>wgopilot</code> (and OpenVPN® binds to <code>tun_ovpn</code>) within firewall zone <code>wgopilot</code>. Peer handshakes are cryptographically verified via Curve25519.</p>
          <p><strong>Routing Architecture:</strong> Default route metric <code>50</code> routes outbound traffic through <code>wgopilot</code> / <code>tun_ovpn</code>. Native WAN sits at metric <code>10</code> when tunnel is down, or is bypassed via Policy Routing Table 100.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot</code> (interactive HUD), <code>wgopilot up|down|status</code> (instant flight control), <code>wgopilot pause [1-120] | resume</code> (temporary WAN pause with auto-reseal), or <code>wgopilot drift</code> (integrity audit).</p>
        </div>
      </details>
    `
  },

  'diagnostics-stream': {
    title: 'System Diagnostics & Incident Stream',
    icon: '🩺',
    badge: 'Diagnostics & Telemetry',
    summary: 'Real-time multi-channel incident flight recorder showing drop events, health heartbeats, autopilot recovery actions, and system notices.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>This stream gives you instant visibility into how your router and VPN connection are performing:</p>
      <ul>
        <li><strong>🩺 12-Point Pre-Support System Self-Analyzer &amp; Auto-Doctor (Immediate Report Generation):</strong> Audits all 12 critical router subsystems (WAN reachability, WireGuard® kernel module, interface/IP, handshake freshness, MTU fragmentation ceiling, DNS resolution, firewall zone/Cabin Seal, flash/RAM headroom, and more) and immediately generates/refreshes <code>/tmp/wgopilot_support_report.txt</code>—embedding all 12 check results, what Auto-Doctor fixed (with the technical explanation of <em>why</em> it was fixed + post-fix verification), and what was not fixed (along with your chosen skip reason).</li>
        <li><strong>🛠️ Support Debug Flight Recorder (<code>WGO-XXXX-XXXX</code> — Only for Reproducible Issues):</strong> Entering the one-time <code>WGO-XXXX-XXXX</code> unlock code to start a live Debug Trace is <strong>only useful for issues that can be actively recreated on demand</strong>. For static configuration or connection issues, the 12-Point Self-Analyzer report already includes everything Support needs! When Debug Trace is active, a RAM-only live backend anomaly sentinel (<code>/tmp/wgopilot_debug_backend.log</code>) watches for lock contention, <code>rpcd</code>/<code>ucode</code>/<code>nftables</code>/OOM errors, Kill Switch/DNS gaps, and routing anomalies while you recreate the issue, then merges into <strong>Section 6B</strong> of <code>/tmp/wgopilot_support_report.txt</code> and deletes itself from <code>/tmp</code> when closed.</li>
        <li><strong>🏛️ Enterprise Security &amp; Compliance Report:</strong> 10-point zero-trust posture audit (<code>wgopilot audit --report</code>) with 1-click <code>.txt</code> report download.</li>
        <li><strong>📈 Prometheus® &amp; Home Assistant™ Telemetry:</strong> OpenMetrics exposition output (<code>wgopilot metrics</code>) for Grafana® and Home Assistant.</li>
        <li><strong>🚨 Drop Alerts / 💓 Heartbeat / 📋 Autopilot / 📄 System:</strong> Live log streams with configurable auto-prune retention (24h, 7d, 30d, 365d, or reboot).</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Storage & Zero Flash Wear:</strong> All telemetry log streams are held strictly in volatile router memory (<code>/tmp/net_catch.log</code>, <code>/tmp/vpn_autopilot.log</code>) to prevent hardware flash cell wear.</p>
          <p><strong>Autopilot Latency Heartbeat:</strong> Samples tunnel ICMP round-trip times and handshake freshness in RAM. Stalled handshakes (>120s) trigger automated Autopilot recovery.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot doctor [--fix]</code>, <code>wgopilot card [--save]</code>, or <code>wgopilot -d</code> (17-tool Diagnostics Console).</p>
        </div>
      </details>
    `
  },

  'diagnostics-bandwidth': {
    title: 'Bandwidth Accounting & Latency Trend',
    icon: '📈',
    badge: 'Traffic Accounting',
    summary: 'Accurate data transfer accounting (Download RX / Upload TX) tracked per-day and per-month, alongside rolling 40-sample VPN latency graphs.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Track your actual data usage and latency without slowing down your internet:</p>
      <ul>
        <li><strong>Today (Download ↓ / Upload ↑):</strong> Total data downloaded and uploaded through the VPN since midnight local time.</li>
        <li><strong>Monthly Total (e.g. October 2026):</strong> Cumulative transfer for the current calendar month.</li>
        <li><strong>↓ RX (Download):</strong> Data downloaded from the internet to your devices (streaming, browsing, downloads).</li>
        <li><strong>↑ TX (Upload):</strong> Data sent from your devices out to the internet (video calls, cloud backups, requests).</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Accounting Mechanism:</strong> Reads hardware interface byte counters directly from Linux <code>/sys/class/net/wgopilot/statistics/{rx_bytes,tx_bytes}</code> via <code>usage_tracker.sh</code>. Completely RAM-only.</p>
          <p><strong>Latency Sampling:</strong> The SVG graph visualizes rolling ping RTT samples across the last 40 heartbeat intervals, scaling dynamically to min/max jitter spread.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot -sp</code> (Speedometer) or <code>/usr/share/wgopilot/helpers/usage_tracker.sh --json</code>.</p>
        </div>
      </details>
    `
  },

  'split-tunnel-domains': {
    title: 'Custom Domain & App Bypass & VPN vs. WAN Checker (Card Help)',
    icon: '🔀',
    badge: 'Split-Tunneling',
    summary: 'Bypass specific domain names and web services directly out the native physical WAN while keeping all other router traffic encrypted.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Certain streaming services, banks, and local websites block VPNs. Domain Bypass lets you send traffic for specific sites directly through your normal internet without turning off the VPN for everything else:</p>
      <ul>
        <li><strong>🌳 1-Click App &amp; Domain(s) Presets (3-Level Tree):</strong> Open <strong>☑️ Manage App &amp; Domain Tree</strong> to toggle or customize the <strong>5 Default Groups</strong> (<em>Streaming Services</em>, <em>Free TV &amp; Live Streaming</em>, <em>Banking &amp; Financial</em>, <em>AI &amp; Cloud Platforms</em>, and <em>Gaming &amp; Consoles</em>), add custom groups (<strong>➕ New Group</strong>), auto-discover apps (<strong>🔎 Find &amp; Add App</strong>), or restore defaults (<strong>🔄 Reset Defaults</strong>).</li>
        <li><strong>🔎 Find App Domains (Self-Learning Catalog):</strong> Type an application name (e.g. <code>tubi</code>, <code>plutotv</code>, <code>peacock</code>, <code>plex</code>, <code>steam</code>) and click <strong>🔎 Find App Domains</strong>. If the app is discovered via the online community database, WGOPilot™ automatically saves it to <code>/etc/wgopilot/app_catalog.conf</code> so future lookups work offline!</li>
        <li><strong>1-Click <code>dnsmasq-full</code> Installer &amp; Kernel Mismatch Diagnostics:</strong> Automatically detects whether your router's <code>dnsmasq -v</code> supports <code>nftset</code> and provides a 1-click <strong>📦 Install dnsmasq-full Now</strong> button. Package operations capture package manager stderr to diagnose kernel <code>vermagic</code> mismatches versus storage or network errors.</li>
        <li><strong>Single or Batch Multi-Domain / IP Paste:</strong> Type a single domain (e.g. <code>mybank.com</code>), an app name, or paste a comma/space-separated list of domains and IPv4/CIDR addresses at once. Subdomains (<code>*.mybank.com</code>) are included automatically.</li>
        <li><strong>🔍 Test Domain (VPN vs. WAN):</strong> Probe any domain over both your VPN tunnel and Direct ISP WAN to compare latency, HTTP status, and CDN throttling risk.</li>
        <li><strong>Multi-Select Category Filter Chips &amp; Domain/App Search:</strong> Toggle one or multiple category chips (<em>🎬 Streaming</em>, <em>🤖 AI &amp; Cloud</em>, <em>🏦 Banking</em>, <em>✏️ Manually Added</em>) to filter your list by category, search by domain or app/service name (e.g. <code>google</code>, <code>netflix</code>, <code>openai</code>, <code>chase</code>), or click <strong>✏️ Edit</strong> on any rule to modify it in place.</li>
        <li><strong>🏠 Regional Domestic Services Direct Routing (Web Cockpit / CLI <code>9 &rarr; 7</code>):</strong> Traffic-camouflage preset that routes domestic banking, government portals, utility services, and local app CDNs direct through local ISP WAN via Table 100 bypass (stored in volatile RAM at <code>/tmp/dnsmasq.d/wgopilot_domestic.conf</code> with <code>0 KB</code> flash wear). Keeps domestic apps fast and responsive without triggering national bank VPN bans, while all international traffic stays fully encrypted.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Firewall Integration:</strong> Uses dnsmasq <code>nftset</code> sets <code>wan_bypass_v4</code> and <code>wan_bypass_cidrs</code> in <code>inet fw4</code> (or <code>ipset</code> on OpenWrt® 21.02 <code>fw3</code>). Resolved IPs are dynamically added into the set.</p>
          <p><strong>Policy Routing:</strong> An nftables/iptables mangle rule tags matching packets with mark <code>0x100</code>. Linux kernel <code>ip rule add fwmark 0x100 lookup 100</code> routes them directly out the physical WAN gateway.</p>
          <p><strong>Configuration File:</strong> <code>/etc/wgopilot_domains.conf</code>.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot bypass add|del|list &lt;domain&gt;</code> or <code>wgopilot split preset &lt;name&gt;</code>.</p>
          <p><strong>Domestic Regional Direct Routing Engine:</strong> Configured in Web Cockpit (<code>#/settings</code> &rarr; Section 4) or interactive CLI (<code>9 &rarr; 7</code>) &mdash; menu-only, not a standalone CLI flag. Populates country domain lists and CIDR IP sets directly in volatile memory (<code>/tmp/dnsmasq.d/wgopilot_domestic.conf</code>) mapped to mark <code>0x100</code> (Table 100 WAN lookup) with zero flash endurance degradation.</p>
        </div>
      </details>
    `
  },

  'split-tunnel-devices': {
    title: 'Connected LAN Device Split-Tunneling (Card Help)',
    icon: '🔀',
    badge: 'Split-Tunneling',
    summary: 'Manage individual LAN device routing policies (VPN Encrypted, Direct WAN Bypass, VPN-Only Strict, or Internet Paused) based on IP and MAC address.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Assign any connected device on your home Wi-Fi or Ethernet to one of four routing policies:</p>
      <ul>
        <li><strong>🛡️ VPN Encrypted (<code>vpn</code>):</strong> The default policy. All internet traffic is encrypted through your active VPN tunnel (WireGuard® or OpenVPN®).</li>
        <li><strong>🌐 Direct WAN Bypass (<code>wan</code>):</strong> Routes smart TVs, gaming consoles (PlayStation, Xbox, Switch), and work laptops directly out your native ISP WAN via Linux Table 100 for maximum throughput, lowest ping latency, and open NAT type.</li>
        <li><strong>🔒 VPN-Only Strict (<code>vpn_only</code>):</strong> Device internet traffic is strictly locked to the VPN tunnel; if the tunnel drops or disconnects, all traffic for this device is immediately blocked to prevent unencrypted leaks even if the global Cabin Seal is disarmed.</li>
        <li><strong>⏸️ Internet Paused (<code>block</code>):</strong> Instantly pauses internet access across both VPN and native WAN (ideal for parental control or quarantining untrusted smart home devices).</li>
        <li><strong>🌙 Scheduled Bedtime Pause (<code>DEVICE_BEDTIME_SCHEDULE</code> / <code>DEVICE_BEDTIME_IPS</code>):</strong> Automatically pauses internet access for selected LAN device IPs during a configured daily curfew window (e.g., <code>22:00-06:00</code>) via Autopilot, and restores access automatically when the window ends.</li>
        <li><strong>🔍 Live Traffic &amp; Connection Inspector (<code>/proc/net/nf_conntrack</code>):</strong> Click <strong>🔍 Inspect</strong> on any LAN device or Inbound Server peer to inspect live active TCP/UDP connections from <code>/proc/net/nf_conntrack</code> with resolved hostnames and 1-click direct WAN domain/IP bypass or undo.</li>
        <li><strong>🛡️ Per-Device IPv6 MAC-Drop Enforcement (<code>vpn_only</code> &amp; <code>block</code>):</strong> Resolves each device's hardware MAC address (via DHCP leases or neighbor table) and enforces IPv6 MAC-source drop rules (<code>ether saddr</code> in <code>fw4</code> / <code>-m mac --mac-source</code> in <code>fw3</code>) so Strict VPN-Only and Internet Paused devices cannot leak over IPv6.</li>
        <li><strong>One-Click Policy &amp; Friendly Renaming:</strong> Select any policy from the dropdown next to each device, or click <strong>✏️ Rename</strong> to replace cryptic DHCP hostnames (like <code>Client-176</code>) with a clear label (like <code>Living Room TV</code>). All 4 policy assignments persist across firmware upgrades, backups, and Travel Capsules.</li>
        <li><strong>LAN Subnet Migration Drift Detection &amp; Auto-Fix:</strong> <code>--check-drift</code> detects when a user modifies their router LAN IP subnet in LuCI (leaving device policies or port forwards on an outdated subnet), offering a 1-click Auto-Fix button to migrate all device IPs cleanly.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>DHCP Discovery &amp; Live Flow Inspection:</strong> Device list is populated in real-time from active leases in <code>/tmp/dhcp.leases</code> matching MAC and IP addresses, while the Live Traffic Inspector reads <code>/proc/net/nf_conntrack</code> via <code>inspectDeviceConnections</code>.</p>
          <p><strong>Multi-Policy Persistence &amp; IPv6 MAC Drops:</strong> WAN bypass devices are saved in <code>/etc/wgopilot_devices.conf</code>, strict VPN-only devices in <code>/etc/wgopilot_devices_strict.conf</code>, and blocked devices in <code>/etc/wgopilot_devices_blocked.conf</code> (mirrored to <code>/etc/wgopilot/.shadow_good/</code>). <code>firewall_manager.sh</code> resolves client MACs and inserts IPv6 MAC-source drop rules in <code>inet fw4 forward</code> / <code>ip6tables FORWARD</code>.</p>
          <p><strong>Kernel Policy Routing:</strong> Bypassed device IPs are inserted into nftables set <code>wgopilot_bypass_ips</code> and routed via Table 100: <code>ip rule add from &lt;IP&gt; lookup 100 priority 90</code>.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot split add 192.168.1.145 [policy]</code>, <code>wgopilot split preset &lt;name&gt;</code>, or <code>wgopilot -p --devices</code>.</p>
        </div>
      </details>
    `
  },

  'speedtest': {
    title: 'Real-Time Tunnel Speedometer & Latency (Card Help)',
    icon: '⚡',
    badge: 'Performance',
    summary: 'Real-time live throughput monitor and multi-source speed benchmark engine measuring download, upload, and latency.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Test your real internet connection speed in 1 click directly from your router or from your current device:</p>
      <ul>
        <li><strong>📡 Run on Router (4-Stream Tunnel):</strong> Click this button to immediately benchmark download speed, upload speed, and ping latency directly on your router CPU through the VPN tunnel (eliminating Wi-Fi signal interference).</li>
        <li><strong>💻 Run from This Device (Browser → Router → VPN):</strong> Click this button to immediately measure end-to-end speed from your laptop/phone through Wi-Fi/LAN and the router VPN tunnel.</li>
        <li><strong>Normal Speeds:</strong> WireGuard® typically operates at 85–95% of your native ISP speed due to modern ChaCha20-Poly1305 hardware acceleration.</li>
        <li><strong>💡 Why On-Demand Instead of Hourly Background Speed Tests?</strong> Full throughput benchmarks transfer large data chunks and can cause lag spikes during video calls or gaming; for 24/7 health monitoring, Autopilot uses featherweight <code>ping</code> latency probes that consume virtually zero bandwidth.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Test Engine:</strong> <code>speedtest.sh</code> streams multi-connection sample chunks from high-speed anycast CDN edge nodes (such as Cloudflare® <code>speed.cloudflare.com</code> with automatic fallback mirrors) and measures transfer time directly using <code>curl</code> socket timers.</p>
          <p><strong>Zero RAM Exhaustion:</strong> Streams directly to <code>/dev/null</code> to avoid memory buffer allocation on constrained routers.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot speedtest</code> (throughput benchmark) or <code>wgopilot ping</code> (multi-city latency benchmark).</p>
        </div>
      </details>
    `
  },

  'security-seal': {
    title: 'Cabin Seal, Zero-Leak Control-Plane Pinning & Drift Auto-Heal',
    icon: '🛡️',
    badge: 'Security',
    summary: 'Zero-leak firewall policy that blocks LAN leaks when the tunnel drops, pins router control-plane recovery to Table 100, and auto-heals system integrity drift.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The Cabin Seal (Kill Switch) protects your privacy if the VPN connection drops:</p>
      <ul>
        <li><strong>🟢 STRICT (Cabin Sealed - Recommended) &amp; Traffic Lock Active Banner:</strong> If the VPN disconnects unexpectedly, all primary <code>lan -&gt; wan</code> forwarding is instantly blocked (<code>lan -&gt; wan REJECT</code>), while custom Guest or IoT firewall zones remain independent unless explicitly routed through the VPN zone. Your LAN devices' real IP address and browsing activity never leak to your ISP. While disconnected under STRICT seal, Cockpit and CLI display <strong>Skies (WAN) : 🔒 Sealed by Cabin Seal</strong> alongside 1-click rescue actions: <strong>🛫 Reconnect VPN</strong>, <strong>🔓 Temporarily Unseal</strong>, and <strong>🏨 5-Min Captive Portal Assist</strong>.</li>
        <li><strong>📌 Zero-Leak Control-Plane WAN Pinning:</strong> When a VPN tunnel drops under Strict Kill Switch, your LAN clients remain 100% sealed, while router-originated recovery scripts safely reach VPN provider APIs and DNS-over-HTTPS (DoH) over Policy Routing Table 100—allowing Autopilot to fetch fresh servers and re-establish the tunnel without ever opening LAN-to-WAN forwarding!</li>
        <li><strong>🛫 Remote Router Management While Kill Switch Is Active (Without <code>wgserver</code>):</strong> Even if you do not run the Inbound VPN Server (WireGuard® <code>wgserver</code>), you can still securely manage your router remotely while Strict Cabin Seal (Kill Switch) is active by enabling <strong>Tailscale® (<code>tailscale0</code>) or ZeroTier® (<code>zt+</code>)</strong> under <strong>Remote Management Guard</strong>. These encrypted mesh interfaces require zero open WAN ports and are explicitly exempted from Kill Switch lockdowns—whereas exposing raw SSH (<code>:22</code>) or Web (<code>:80/:443</code>) ports directly on the public WAN is unsafe and vulnerable to automated brute-force and credential-stuffing attacks.</li>
        <li><strong>🛡️ Real-Time System Integrity Drift Detection &amp; 1-Click Fix &amp; Restore My Protections:</strong> Continuously audits your live router firewall zones, nftables rules, and Policy Routing Table 100 against your configured security settings in Settings &amp; Tuning (<code>#/settings</code>) and Split-Tunneling (<code>#/split-tunnel</code>). If an external package or manual edit alters your security posture, WGOPilot™ alerts you and restores full compliance in 1 click via <strong>🛠️ Fix &amp; Restore My Protections</strong>.</li>
        <li><strong>🌐 DS-Lite / MAP-E / 464XLAT Transition-WAN IPv6 Guard (<code>wgopilot_v6_out_guard</code>):</strong> Automatically detects IPv6 carrier transition WAN links (<code>dslite</code>, <code>map</code>, <code>464xlat</code>, <code>lw4o6</code>) and installs scoped outbound IPv6 guard rules—permitting only essential IPv4-in-IPv6 encapsulation, <code>464xlat</code> NAT64 prefixes, active VPN endpoint IPv6 addresses, DHCPv6, and ICMPv6 Neighbor Discovery while rejecting all other IPv6 egress so carrier transition links stay online without leaking.</li>
        <li><strong>🔴 OFF (Permissive):</strong> If the VPN is intentionally turned off, your router falls back to your regular internet provider.</li>
        <li><strong>Leak Audit Battery:</strong> Automatically tests for DNS leaks, IPv6 leaks, and Kill Switch enforcement with one click.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Firewall Enforcement &amp; Control-Plane Pinning:</strong> Configures OpenWrt® <code>fw4</code> / <code>fw3</code> forward policy so zone <code>lan</code> forward to zone <code>wan</code> is disabled; LAN traffic can only egress out zone <code>wgopilot</code> (<code>wgopilot</code> or <code>tun_ovpn</code>). Router control-plane recovery queries bind directly to the physical WAN interface / Table 100 so LAN forwarding remains strictly sealed.</p>
          <p><strong>Transition-WAN IPv6 Guard (<code>wgopilot_v6_out_guard</code>):</strong> When <code>IPV6_MODE</code> is <code>block</code> or <code>tunnel</code> on a transition WAN (<code>dslite</code>/<code>map</code>/<code>464xlat</code>/<code>lw4o6</code>), <code>firewall_and_ipv6.sh</code> allows only <code>ip6 nexthdr 4</code>, NAT64 prefixes, active VPN endpoint IPv6, DHCPv6 (<code>546/547</code>), and ICMPv6 ND (<code>133–136</code>) while rejecting remaining IPv6 egress.</p>
          <p><strong>DNS Hijack Prevention:</strong> DNS port 53 and 853 are redirected to the local resolver via DNAT rules to prevent DNS leakage to ISP upstream servers.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot --killswitch on|off|status</code>, <code>wgopilot --leak-test</code>, and <code>wgopilot drift</code> / <code>wgopilot repair-drift</code>.</p>
        </div>
      </details>
    `
  },

  'keys': {
    title: 'Hardware Credential Vault (Card Help)',
    icon: '🔑',
    badge: 'Security & Auth',
    summary: 'Hardware-bound AES-256 PBKDF2 encrypted vault storing WireGuard® private keys (including Surfshark® WireGuard® Private Keys), NordVPN® Access Tokens, Mullvad® 16-digit Account Numbers, PIA® Account Logins (username:password), OpenVPN® service credentials, and .conf / .ovpn profiles.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>WGOPilot™ securely stores your VPN keys and profiles on the router using AES-256-CBC encryption:</p>
      <ul>
        <li><strong>Browser or SSH Vault Entry (Provider-Accurate Credentials):</strong> Enter or replace your 44-character Curve25519 WireGuard® Private Key (e.g., <strong>Surfshark® WireGuard® Private Key</strong>), <strong>NordVPN® Access Token</strong>, <strong>Mullvad® 16-digit Account Number</strong>, <strong>PIA® Account Login (<code>username:password</code>)</strong>, or OpenVPN® Service Username/Password directly in your browser or via SSH (<code>wgopilot -k</code> / <code>wgopilot ovpn</code>).</li>
        <li><strong>On-Demand OpenVPN® Engine &amp; Stealth TCP :443:</strong> WireGuard® is the default high-speed kernel engine. When traveling on restrictive hotel, campus, or airline Wi-Fi that blocks UDP, you can install <code>openvpn-openssl</code> on demand (~450 KB), import <code>.ovpn</code> profiles, or arm <strong>Autopilot Stealth TCP :443 Auto-Fallback</strong>.</li>
        <li><strong>Unique Per-File Secret Key Vaulting (<code>VAULT_MANAGED:&lt;id&gt;</code>) &amp; Self-Healing Backup:</strong> Each <code>.conf</code> file stored in <code>/etc/wgopilot/wg_config/</code> receives a unique <code>VAULT_MANAGED:&lt;id&gt;</code> vault key in <code>/etc/wgopilot/vault/</code> backed by a continuous self-healing shadow backup (<code>/etc/wgopilot/vault/.backup/</code>), so multiple <code>.conf</code> files across different providers and work locations never collide or lose keys—while <code>PublicKey</code> remains in <code>[Peer]</code> for 0ms kernel handshake telemetry.</li>
        <li><strong>📥 Standalone <code>.conf</code> Export (Decrypted Keys Restored):</strong> Clicking <strong><code>📥 Export .conf</code></strong> in <strong>Config Files (.conf / .ovpn) (<code>#/configs</code>)</strong> (or selecting <code>E) Export .conf</code> in the CLI) re-inserts the decrypted <code>PrivateKey</code> and <code>PresharedKey</code> into the exported standalone copy. Always store exported <code>.conf</code> files in a secure location because they contain live secret keys!</li>
        <li><strong>Multi-Provider Vault &amp; Separated Custom <code>.conf</code> Directories:</strong> NordVPN®, Surfshark®, Mullvad®, Proton VPN®, and PIA® store their keys in separate vault slots, and secrets are never transmitted to any third party. Custom <code>.conf</code> profiles are cleanly separated under <code>/etc/wgopilot/wg_config/custom/</code>:
          <ul>
            <li><code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code> — Outbound BYO VPN client <code>.conf</code> profiles (connecting the router out to a remote VPN provider or VPS).</li>
            <li><code>/etc/wgopilot/wg_config/custom/inbound_server/</code> — Mirrored client <code>.conf</code> profiles generated by the Inbound Server for WireGuard® (<code>wgserver</code>) for phones and laptops dialing in.</li>
          </ul>
        </li>
        <li><strong>Dual-Key Hardware + Portable Shadow Vault &amp; Cross-Model Restore:</strong> Primary Vault secrets (<code>/etc/wgopilot/vault/*.enc</code>) are encrypted with <code>get_hardware_key()</code> (MAC + CPU + <code>.salt</code>), while shadow backups (<code>/etc/wgopilot/vault/.backup/*.enc</code>) are encrypted with <code>get_portable_key()</code> (<code>PORTABLE_SALT_KEY</code> + <code>.salt</code>) alongside <code>.hw_fp</code>. On backup restore, Travel Capsule recovery, or post-sysupgrade first boot, <code>vault.sh --rebind-all</code> (<code>vault_rebind_all_secrets</code>) automatically rebinds all secrets to the host router. When restoring across different hardware models, native physical network and DHCP interfaces are preserved while all keys and profiles transplant cleanly.</li>
        <li><strong>Scheduled Key Rotation:</strong> Optional automated Curve25519 key rotation (<code>off</code>, <code>weekly (7d)</code>, or <code>monthly (30d)</code>) with 1-click manual rotation.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Cryptographic Specifications:</strong> AES-256-CBC encryption with PBKDF2 HMAC-SHA256 (20,000 iterations; encrypted <code>.tar.gz.enc</code> backup archives use 100,000 iterations). Derived from CPU ID + physical WAN MAC + <code>/etc/wgopilot/vault/.salt</code> (mode 0600).</p>
          <p><strong>Static Config Mode Profile Separation:</strong> Outbound BYO client configs live in <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code> while inbound <code>wgserver</code> peer configs are mirrored to <code>/etc/wgopilot/wg_config/custom/inbound_server/</code> so inbound peer files are never accidentally selected as an outbound router tunnel.</p>
          <p><strong>RAM-Only Credentials &amp; Zone Sharing (OpenVPN®):</strong> Service credentials for OpenVPN® are decrypted into <code>/tmp/wgopilot_ovpn_auth</code> (RAM only) during tunnel startup and wiped on disconnect. The <code>tun_ovpn</code> interface binds directly into the existing <code>wgopilot</code> firewall zone so Cabin Seal and Split-Tunneling work identically across both protocols.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot -k</code> (Key Manager), <code>wgopilot ovpn</code> (OpenVPN® Engine), or <code>/usr/share/wgopilot/helpers/openvpn_engine.sh</code>.</p>
        </div>
      </details>
    `
  },

  'settings-core-overview': {
    title: 'Core Flight Settings & Tuning (Overview)',
    icon: '⚙️',
    badge: 'Configuration',
    summary: 'Advanced MTU clamping, persistent keepalive intervals, DNS enforcement, and server load thresholds.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Fine-tune how your VPN handles packets and connections:</p>
      <ul>
        <li><strong>MTU (Packet Size - Default: 1350):</strong> Controls maximum packet size (1310B TCP MSS). Optimal for preventing outer-UDP fragmentation and PMTUD blackhole stalls on 4K remux streaming, cable, fiber PPPoE, cellular, and travel Wi-Fi.</li>
        <li><strong>Persistent Keepalive (Default: 25s):</strong> Sends a tiny ping every 25 seconds to keep home connections open through strict NAT firewalls.</li>
        <li><strong>🛡️ Autopilot &amp; Warm Standby Summary:</strong> Real-time status badges for Autopilot state, active/armed standby gate, Max Load % (default 80%), and Smart Packet-Loss % / RTT thresholds (default 40% / 450ms; 15% / 250ms in Streaming). Click <strong>🛠️ Configure Autopilot &amp; Standby</strong> to open the full configuration card in an in-place modal (or configure it in <code>#/maintenance</code>).</li>
        <li><strong>🪟 In-Place Card Popup Launchers:</strong> Duplicate full cards in Settings are replaced with fast popup launchers: <strong>🎯 Workload Optimizer</strong>, <strong>⚡ DNS Speed Race</strong>, <strong>📐 Probe MTU</strong>, <strong>🧹 Report &amp; /tmp Cleanup</strong>, and <strong>⏰ Configure Schedules</strong>.</li>
        <li><strong>DNS Resolver:</strong> Choose between Provider DNS, Cloudflare® Privacy (1.1.1.1), Quad9® Security (9.9.9.9), or your own custom DNS.</li>
        <li><strong>💡 Safe Edit &amp; Save Instead of Live Auto-Save:</strong> Changing VPN, DNS, or Firewall settings reloads router services (<code>netifd</code> / <code>fw4</code> / <code>dnsmasq</code>). Changes wait safely until you click <strong>✓ OK</strong> or <strong>💾 Save Changes</strong>; clicking <strong>✕ Cancel</strong> undoes everything instantly.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>MSS Clamping:</strong> Firewall rule automatically clamps TCP MSS to <code>mtu - 40</code> to prevent PMTU blackholes.</p>
          <p><strong>Persistent Storage:</strong> Configuration variables are stored in <code>/etc/wgopilot.conf</code> and mirrored to OpenWrt® UCI network and firewall subsystems.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot set MTU 1350</code> or edit via Option <code>9 -&gt; 1</code> in the interactive menu, or run <code>wgopilot mtu auto|&lt;n&gt;</code> and <code>wgopilot dns fastest|&lt;ip&gt;</code>.</p>
        </div>
      </details>
    `
  },

  'settings-portforward-overview': {
    title: 'VPN Automated Port Forwarding (Overview)',
    icon: '⚡',
    badge: 'Settings',
    summary: 'Automated inbound port allocation via Proton VPN® NAT-PMP and Private Internet Access® (PIA®) REST APIs.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Open inbound ports through your VPN tunnel to access local home devices from anywhere in the world:</p>
      <ul>
        <li><strong>Supported Providers:</strong> Automated port forwarding works with Proton VPN® (NAT-PMP protocol) and Private Internet Access® (PIA® REST API).</li>
        <li><strong>Home Media & Storage:</strong> Ideal for running Plex, Synology NAS, Nextcloud, Home Assistant™, or torrent clients.</li>
        <li><strong>Automatic Renewal:</strong> WGOPilot™ automatically refreshes your leased public port in the background every 45 seconds so it never expires.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Protocol Implementation:</strong> Proton VPN® communicates via RFC 6886 NAT-PMP mapping requests to VPN gateway (<code>10.2.0.1:5351</code>). PIA® utilizes gateway HTTPS REST authentication &amp; signature handshakes.</p>
          <p><strong>Firewall DNAT:</strong> Inbound packets arriving on <code>wgopilot:assigned_port</code> are automatically translated to target LAN IP:port via nftables DNAT rule.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot pf status|refresh|on|off</code>.</p>
        </div>
      </details>
    `
  },

  'maintenance': {
    title: 'Maintenance Hangar, Software Updates & Autopilot',
    icon: '🔧',
    badge: 'Maintenance',
    summary: 'Software Version & Update Mode (Automatic vs. 1-Click Manual Update & Reload), Autopilot self-healing monitor, Warm Standby sub-second failover, and automated firewall repair tools.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Keep your router running smoothly without manual intervention:</p>
      <ul>
        <li><strong>⬆️ Software Version &amp; Update Mode:</strong> View your installed WGOPilot™ version (<code>v1.0.0</code>) and choose between <strong>🟢 Automatic Updates</strong> (recommended — installs new releases in the background) or <strong>🔵 Manual Updates</strong> (shows a glowing <strong>⬆️ Update vX.Y.Z Available — Click to Install &amp; Reload</strong> banner in the sidebar so you can install and reload the menu in 1 click).</li>
        <li><strong>Autopilot &amp; Warm Standby (Unified Dual Card):</strong> The single canonical home for tunnel health monitoring and instantaneous (< 1s) failover. Houses the Autopilot master toggle, <strong>Autopilot Check Schedule</strong> selector (5m, 10m, 15m, or Disabled in Web; 2m–30m in CLI), Max Server Load (%) congestion ceiling, Smart Packet-Loss (%) &amp; Max RTT (ms) failover thresholds, clickable <strong>Last Autopilot Event</strong> log viewer, mode-aware Warm Standby Gate selector, <strong>Test Instant Swap</strong>, and <strong>Refresh Standby</strong>.</li>
        <li><strong>Mode-Aware Warm Standby Selector (<code>STANDBY_GATE</code>):</strong> Automatically follows the closest alternate regional city pool domain (<em>Provider Pool</em> mode) or 2nd-fastest standalone individual server (<em>Fastest Server</em> mode), pins one of the Top 5 closest regional pool domains or standalone servers, or pins an uploaded backup <code>.conf</code> profile (<code>conf:&lt;filename&gt;.conf</code>). Clearing any pin instantly re-arms Auto-Follow in the background (with a fast 5-second non-blocking timeout) and restores <code>STANDBY_MODE="auto"</code>.</li>
        <li><strong>Custom <code>.conf</code> Dual-Unreachable Safety Net &amp; Auto-Retry:</strong> When using uploaded <code>.conf</code> profiles with a pinned standby <code>.conf</code>, Autopilot checks health every 5 minutes. If active fails, it swaps to standby. If <em>both</em> are unreachable, it keeps Cabin Seal (Kill Switch) locked (in <code>STRICT</code> mode), keeps the interface up to continue auto-retrying every 5 minutes, logs <code>CONF_DUAL_DOWN</code> to <code>/tmp/vpn_autopilot.log</code> and syslog, and sends rate-limited alerts. Once either profile recovers, it restores the tunnel, logs <code>CONF_RESTORED</code>, and sends a recovery notification.</li>
        <li><strong>Firewall Repair:</strong> Checks your router firewall rules for any orphaned rules or errors and fixes them with 1 click.</li>
        <li><strong>Crash-Safe Power-Loss &amp; State Recovery (<code>wgopilot --recover</code>):</strong> Automatically clears stale locks (&gt;180s), heals broken configs using <code>.shadow_good</code> backups, audits the transaction journal (<code>.tx_journal</code>), and auto-migrates configuration schema.</li>
        <li><strong>Enterprise Resilience:</strong> Automatic slow-modem HTTP <code>Date:</code> clock synchronization for WireGuard® <code>TAI64N</code> handshakes, WAN DHCP <code>ACTION=update</code> route re-pinning, and <code>ensure_flash_headroom</code> flash storage monitoring.</li>
        <li><strong>⚡ Small-Flash, Low-RAM &amp; Pre-Compressed <code>.gz</code> Web Assets:</strong> Country cities cache in <code>/tmp/wgopilot_cache</code> is packed into a single <code>cities_by_cc.txt</code> file (~2.4 KB instead of 130 separate 4 KB <code>tmpfs</code> memory pages), inactive provider relay caches are automatically pruned (<code>-88%</code> <code>/tmp</code> RAM consumption), and <code>setup_compress_web_assets</code> generates pre-compressed <code>.gz</code> copies alongside raw <code>.js</code>/<code>.css</code> files for fast transfer (raw file deletion is <code>nginx</code> <code>gzip_static</code> + <code>--gzip-only</code> only, never <code>uhttpd</code>).</li>
        <li><strong>🔄 Firmware Upgrade Survival for OpenWrt® (<code>owut</code> / <code>sysupgrade</code>) &amp; Cross-Model Restore:</strong> When you upgrade router firmware on OpenWrt® with <em>Keep Settings</em> enabled, WGOPilot™ automatically preserves your Vault keys, settings, and Web / Admin UI files via <code>/etc/sysupgrade.conf</code> (without touching your own custom entries) and self-heals on first boot. If a package upgrade ever overwrites an Admin Web UI theme file, run <code>wgopilot self-heal</code> (or <code>/usr/share/wgopilot/helpers/uci_defaults_restore.sh</code>) over SSH to restore all hooks in 1 second.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Software Updates &amp; Persistence:</strong> Controlled by <code>AUTO_UPDATE=1</code> (Automatic) or <code>AUTO_UPDATE=0</code> (Manual) in <code>/etc/wgopilot.conf</code>. Exposed over <code>ubus</code> via <code>getUpdateStatus</code>, <code>checkUpdate</code>, <code>runUpdate</code>, and <code>setAutoUpdate</code>.</p>
          <p><strong>Post-Sysupgrade Self-Healing Hook:</strong> Installed at <code>/etc/uci-defaults/99-wgopilot-restore</code> (backed by <code>/usr/share/wgopilot/helpers/uci_defaults_restore.sh</code>). Automatically re-creates <code>/usr/bin/wgopilot</code>, <code>/etc/init.d/wgopilot</code>, Admin Web UI menu/controller hooks, volatile <code>/tmp/resolv.conf.d/resolv.conf.wgopilot</code>, and re-seeds itself in <code>/etc/uci-defaults/</code> after every firmware flash.</p>
          <p><strong>Cron Scheduling:</strong> Managed via cron entry (<code>*/5 * * * * /usr/share/wgopilot/helpers/autopilot.sh --silent</code>). Stored in <code>/etc/crontabs/root</code>.</p>
          <p><strong>Standby Architecture:</strong> Standby peer configuration is pre-rendered in RAM (<code>/tmp/standby_peer.conf</code>). Peer swap is invoked via atomic <code>wg set wgopilot peer &lt;pubkey&gt; endpoint &lt;host:port&gt;</code> without interface cycling.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot self-heal</code>, <code>wgopilot autopilot on|off|status</code>, <code>wgopilot standby pin|unpin|swap</code>, <code>wgopilot update [--fix]</code>, or <code>wgopilot repair-drift</code>.</p>
        </div>
      </details>
    `
  },

  'server-mode': {
    title: 'Inbound VPN Server (Home, Office & Branch Remote Access)',
    icon: '🛰️',
    badge: 'Inbound Remote Access',
    summary: 'Host a dual-protocol Inbound Travel VPN server (WireGuard® wgserver + OpenVPN® Stealth TCP :443 / UDP :1194) on your router (OpenWrt®) with 6-topology WAN/IPv6 detection, 7-provider dual-stack DDNS, and Travel Self-Lockout Guard.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Turn your home or office router into your own private dual-protocol VPN gateway:</p>
      <ul>
        <li><strong>4-Door Inbound Travel Server &amp; 4-Door Self-Test (WireGuard® + OpenVPN®):</strong> Runs high-speed WireGuard® (<strong>Door 1:</strong> <code>wgserver</code>, <code>10.10.10.1/24</code>, UDP <code>:51821</code> + <strong>Door 2:</strong> Stealth UDP Fallback <code>:443 -&gt; :51821</code>) alongside the on-demand <strong>Inbound Travel Server for OpenVPN®</strong> (<code>ovpn_server</code>: <strong>Door 3:</strong> Stealth TCP <code>:443</code> via WAN DNAT <code>:443 -&gt; :11940</code> on <code>10.10.21.0/24</code> + <strong>Door 4:</strong> Fast UDP <code>:1194</code> on <code>10.10.20.0/24</code>) so you can still dial home from hotel, airplane, or cruise Wi-Fi that blocks UDP traffic. Click <strong>🩺 Verify All 4 Travel Doors</strong> (CLI <code>6 -&gt; V</code> or <code>wgopilot server --test-doors</code>) to verify active listeners, WAN firewall rules, and Table 100 PBR rules across all 4 doors.</li>
        <li><strong>✏️ Rename Client &amp; Zero-Downtime Peer Management:</strong> Rename any provisioned client peer cleanly in place via <strong>⚙️ Manage ▾ &rarr; ✏️ Rename</strong> (CLI <code>6 -&gt; R</code> <code>Rename Client Peer</code>, preserving IP, keys, and server slot), inspect/download QR codes or <code>.conf</code>/<code>.ovpn</code> profiles, and pause/resume or revoke peers anytime.</li>
        <li><strong>6-Topology WAN / IPv6 Detection &amp; 7-Provider Dual-Stack DDNS:</strong> Automatically probes public IPv4 (<code>is_public_routable_ipv4</code> rejecting RFC1918, CGNAT <code>100.64.0.0/10</code>, and active VPN exit IPs) and Global Unicast IPv6 (<code>detect_wan_ipv6</code> for <code>2000::/3</code> with bracketed <code>[IPv6]:Port</code> formatting) strictly over the physical WAN interface (<code>--interface "$wan_dev"</code>), and syncs 7 dual-stack DDNS providers (<code>duckdns</code>, <code>noip</code>, <code>dynu</code>, <code>cloudflare</code>, <code>freedns</code>, <code>custom_url</code>, and <code>openwrt_ddns</code>).</li>
        <li><strong>🧳 Active Travel Session Detection, Self-Lockout Guard &amp; Per-Peer Split-Tunneling:</strong> Detects when you are administering the router remotely over an inbound travel peer (<code>detect_active_wgserver_admin_peer</code>) and blocks pausing, deleting, stopping, changing listen ports, or enabling Guest LAN Isolation on your active session. Provisioned inbound peers also appear in <strong>Split-Tunneling</strong> and the <strong>Live Traffic Inspector</strong>.</li>
        <li><strong>🛫 Remote Management Guard (Away Mode) — With or Without <code>wgserver</code>:</strong> Turn this ON before traveling. Autopilot verifies every 5 minutes that <code>wgserver</code> and its WAN firewall rules are up, opens a secondary UDP fallback port (default <code>:443</code>), and enables UPnP auto-pinhole on Double-NAT. Even if you do <strong>NOT</strong> run <code>wgserver</code> (or are behind CGNAT/5G/Starlink), enabling <strong>Tailscale® (<code>tailscale0</code>) or ZeroTier® (<code>zt+</code>)</strong> under Remote Management Guard lets you securely reach your router remotely while Strict Cabin Seal (Kill Switch) is active—with zero open WAN ports and full exemption from Kill Switch lockdowns (unlike exposing raw SSH/Web ports on the public WAN, which is unsafe).</li>
        <li><strong>🏢 Site-to-Site, Guest Expiry &amp; <code>📱 View All Client QR Codes</code>:</strong> Provision standard phone/laptop peers with instant QR codes (or click <strong><code>📱 View All Client QR Codes</code></strong> to inspect and scan all provisioned peer QR codes together), Site-to-Site remote LAN CIDR subnets (e.g. <code>192.168.50.0/24</code>), or temporary guest peers (<code>24h</code>, <code>7d</code>, <code>30d</code>, <code>90d</code>, or <code>Never</code>) with 1-click Pause/Resume.</li>
        <li><strong>🔐 Vault-Protected Mirrored Configs &amp; Standalone Export:</strong> Mirrored client <code>.conf</code> profiles in <code>/etc/wgopilot/wg_config/custom/inbound_server/</code> each receive a unique <code>VAULT_MANAGED:&lt;id&gt;</code> key backed by <code>/etc/wgopilot/vault/.backup/</code>; clicking <strong><code>📥 Export .conf</code></strong> (or <code>E) Export .conf</code> in CLI) restores the decrypted keys for importing into another device (store exported files securely!).</li>
        <li><strong>🛡️ "Guest LAN Isolation" (<code>--isolate-lan &lt;on|off&gt;</code>):</strong> Share your home VPN tunnel (WireGuard®) with family and friends on restrictive networks (operating over standard HTTPS <code>UDP :443</code> to bypass port blocks) with strict Guest LAN isolation (<code>SERVER_ISOLATE_LAN=1</code>). Inbound peers access the open Internet through your connection, but all access to your private home LAN subnets (<code>192.168.0.0/16</code>, <code>10.0.0.0/8</code>, <code>172.16.0.0/12</code>) and router management ports is blocked by dedicated nftables/iptables drop rules.</li>
        <li><strong>🔀 Double-Hop Client Routing (Fail-Closed, <code>SERVER_DOUBLE_HOP=1</code>):</strong> Chain inbound travel peers (<code>wgserver</code> / <code>ovpn_server</code>) directly back out through your router's active outbound VPN tunnel (<code>wgopilot</code> / <code>tun_ovpn</code>) using Priority <code>988</code>–<code>995</code> PBR rules—giving your phone or laptop both home LAN access and commercial VPN encryption while failing closed (never leaking to your home ISP WAN) if the outbound VPN drops.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Server Interfaces &amp; Mirrored Peer Profiles:</strong> WireGuard® operates on <code>wgserver</code> (UDP <code>:51821</code> + optional DNAT fallback <code>:443</code>, subnet <code>10.10.10.1/24</code>), with master key stored in Hardware Vault (<code>wgserver_privkey</code>). Optional OpenVPN® Travel Server (<code>ovpn_server</code>) binds <code>tun_ovpnsrv</code> (UDP <code>:1194</code>, <code>10.10.20.0/24</code>) and <code>tun_ovpnsrv_tcp</code> (Stealth TCP WAN <code>:443</code> -&gt; <code>:11940</code>, <code>10.10.21.0/24</code>) into the <code>wgserver</code> firewall zone. Generated client <code>.conf</code> profiles are mirrored to <code>/etc/wgopilot/wg_config/custom/inbound_server/</code>, completely isolated from outbound BYO profiles in <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code>.</p>
          <p><strong>Priority <code>988</code>–<code>995</code> Double-Hop PBR &amp; Away Mode:</strong> <code>ensure_wgserver_routing_rules</code> installs priority <code>988</code> (WAN subnet -&gt; Table 100), <code>989</code> (server subnets -&gt; <code>main</code>), <code>990</code> (WAN IP -&gt; Table 100), <code>991</code>/<code>992</code> (<code>iif lo</code> source-port rules for <code>wgserver</code> UDP and OpenVPN® UDP <code>1194</code> / TCP <code>11940</code> -&gt; Table 100), and <code>994</code>/<code>995</code> (direct LAN/WAN forwarding when Double-Hop is off), so Double-Hop inbound peers exit cleanly through the outbound VPN while server handshakes return via physical WAN. Also detects RFC 6598 CGNAT (<code>100.64.0.0/10</code>) and preserves Tailscale® (table <code>52</code>) / ZeroTier® (<code>zt+</code>).</p>
          <p><strong>Guest LAN Isolation:</strong> When enabled via <code>wgopilot --isolate-lan on</code> or the Web Cockpit toggle, the server binds to UDP port <code>443</code> and injects strict forward-drop rules (<code>iifname "wgserver" ip daddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } drop</code>) ensuring remote guest peers can never reach private home devices.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot server start|stop|add|qr</code> or <code>/usr/share/wgopilot/helpers/server_manager.sh --status</code>.</p>
        </div>
      </details>
    `
  },

  'notifications': {
    title: 'Alert Dispatches & Server-User Broadcast',
    icon: '🔔',
    badge: 'Alerts & Telemetry',
    summary: 'Push notification engine dispatching Admin alerts (with Comma-Separated Multi-Admin Email) and independent Inbound Server User / Peer Broadcasts (with Peer Dead-Man\'s Switch).',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Receive notifications on your phone or computer when critical router events happen—and optionally notify your Inbound Server (<code>wgserver</code>) users without exposing admin telemetry:</p>
      <ul>
        <li><strong>🏷️ Router Name, Live Tunnel &amp; Cabin Seal Status in Every Alert:</strong> Every notification automatically includes your custom Router Name (<code>🏷️ SITE_LABEL</code> or router hostname + hardware model), live Tunnel Status (<code>🟢 Connected</code> / <code>🔴 Disconnected</code>), and Cabin Seal status (<code>🛡️ STRICT</code> / <code>⚪ OFF</code>) across Discord®, Telegram®, Email (SMTP), ntfy, and Generic Webhooks.</li>
        <li><strong>📧 Comma-Separated Multi-Admin Email (<code>To:</code>) &amp; RFC-2045 MIME Capsule Attachments:</strong> Admin SMTPS alerts support comma-separated email recipients (<code>admin1@domain.com, admin2@domain.com</code>) and dispatch Travel Capsules (<code>sys-gateway-diag-YYYYMMDD-HHMM.bin</code>) as genuine <strong>RFC-2045 <code>multipart/mixed</code> MIME email attachments</strong> with <code>System Gateway</code> sender.</li>
        <li><strong>👥 Inbound Server User / Peer Broadcast &amp; Peer Dead-Man's Switch (<code>PEER_DEADMAN_URL</code>):</strong>
          <ul>
            <li><strong>Independent 5-Channel Peer Broadcast:</strong> Separate 5-channel broadcast (<code>ntfy</code>, <code>Discord</code>, <code>Telegram</code>, <code>Comma-Separated Email</code>, <code>Webhook</code>) configurable in <code>#/notifications</code> or CLI <code>P) 👥 Server User Broadcast</code> that notifies Inbound Server (<code>wgserver</code>) users <strong>ONLY</strong> on external WAN IP / NAT posture changes (<code>REMOTE_GUARD</code>), ISP outage recovery (<code>WAN_OUTAGE</code>), and Inbound Server start/stop (<code>SERVER_STATUS</code>)—without exposing internal router admin telemetry.</li>
            <li><strong>Server-User Dead-Man's Switch Heartbeat (<code>PEER_DEADMAN_URL</code>):</strong> Dedicated heartbeat URL so an external cloud monitor (Healthchecks.io / Uptime Kuma) can alert Server Users if the router completely loses power or ISP internet.</li>
          </ul>
        </li>
        <li><strong>🔑 Automatic Server <code>PublicKey</code> Pull &amp; Alert Status (<code>PUBKEY_STALE</code>):</strong> When a VPN provider rotates a server's <code>PublicKey</code> during cache sync or handshake recovery, WGOPilot™ automatically pulls the updated server <code>PublicKey</code> and includes clear sync status directly in the alert.</li>
        <li><strong>🛫 Remote Guard (Away Mode) Alerts (<code>REMOTE_GUARD</code> — <code>🛫 [&lt;Router&gt;] [AWAY MODE] Remote Guard</code>):</strong> When <strong>Remote Guard (Away Mode)</strong> is active, WGOPilot™ monitors the router's external WAN IP address, NAT posture (ISP / WAN IP vs. Double-NAT / CGNAT), and Inbound <code>wgserver</code> health—sending a <strong><code>🛫 [&lt;Router&gt;] [AWAY MODE] Remote Guard</code></strong> alert whenever the router's external IP changes (automatically updating saved peer <code>.conf</code> files and Dynamic DNS if enabled), when NAT posture changes, or when <code>wgserver</code> is auto-healed.</li>
        <li><strong>Tunnel Outage Alerts &amp; Outage Queue:</strong> Get an alert if your internet provider goes down or the VPN drops (queued in RAM during WAN outages and delivered automatically upon recovery).</li>
        <li><strong>🩺 15m Router System Health Monitor (<code>SYSTEM_HEALTH</code>, 6h Cooldown):</strong> Autopilot checks every 15 minutes that <code>rpcd</code>, <code>uhttpd</code>, and <code>dnsmasq</code> are running (auto-restarting stopped daemons) and alerts if <code>/overlay</code> or <code>/tmp</code> reaches <code>&ge; 90%</code> capacity (with a 6-hour per-target anti-spam cooldown).</li>
        <li><strong>📖 Direct Alert Help Links (All 26 Events):</strong> Every alert includes a direct link to its exact explanation in the <a href="https://github.com/Popeye-D-Sailor/wgopilot/blob/main/docs/NOTIFICATIONS.md" target="_blank" rel="noopener noreferrer">Notification Reference Guide</a> covering <code>STANDBY_SWAP</code>, <code>FAILOVER_GATE</code>, <code>HEALED</code>, <code>FAILOVER_FAIL</code>, <code>ROLLBACK</code>/<code>WARN</code>, <code>STEALTH_FALLBACK</code>, <code>OVPN_RESTARTED</code>/<code>OVPN_FAILOVER</code>/<code>OVPN_EXHAUSTED</code>, <code>WAN_OUTAGE</code>, <code>SYSTEM_HEALTH</code>, <code>CLOCK_SYNC</code>, <code>UPDATE</code>/<code>UPDATE_FAILED</code>, <code>HEARTBEAT</code>, <code>KEY_AGE</code>, <code>KEY_ROTATED</code>, <code>PUBKEY_STALE</code>/<code>PUBKEY_ROTATED</code>/<code>PUBKEY_AUTO_HEALED</code>, <code>BOOT_GUARD</code>, <code>COVER_AUDIT</code>, <code>SERVER_STATUS</code>, <code>PEER_CONNECTED</code>, <code>REMOTE_GUARD</code>, <code>DATA_CAP</code>, <code>PORT_FORWARD</code>, and <code>TEST</code>/<code>PEER_TEST</code> (automatically omitted in Cover Mode <code>DISCREET_MODE=1</code>).</li>
        <li><strong>Autopilot Failovers:</strong> Notifies you if Autopilot had to switch to a standby server.</li>
        <li><strong>Supported Services:</strong> Discord® Webhook, Telegram® Bot, Email (SMTP with comma-separated multi-recipient support), ntfy.sh™, or Generic HTTP Webhook, plus Admin and Peer Dead-Man's Switch heartbeat URLs.</li>
        <li><strong>Zero Spam:</strong> Alerts are debounced and throttled to only alert you to genuine network events.</li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Dispatch Architecture &amp; Role Separation:</strong> Dispatches async HTTPS POST / SMTPS payloads with timeout clamps (5s) in <code>notification_manager.sh</code>. Admin channels receive full telemetry headers, whereas <code>👥 Server-User Broadcast</code> channels filter strictly to <code>REMOTE_GUARD</code>, <code>WAN_OUTAGE</code>, and <code>SERVER_STATUS</code> events and ping <code>PEER_DEADMAN_URL</code> independently.</p>
          <p><strong>Token Security:</strong> Webhooks, SMTP credentials, and bot tokens are stored in the hardware-bound vault and masked in the UI. All 9 notification credential keys (including <code>NOTIFY_SMTP_USER</code> when SMTP login differs from <code>From:</code>) are passed strictly via scoped <code>@env:WGOPILOT_SEC_*</code> environment variables—never exposed in <code>/proc/&lt;pid&gt;/cmdline</code>.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot notify test|on|off</code> (or Option <code>9 -&gt; 4 -&gt; P</code> for Server-User Broadcast).</p>
        </div>
      </details>
    `
  },

  'notif-engine': {
    title: 'Push & Email Alerts (Card Help)',
    icon: '🔔',
    badge: 'Alerts & Telemetry',
    summary: 'Configure Admin alerts (with Comma-Separated Multi-Admin Email) and independent 👥 Server-User Broadcast channels (with PEER_DEADMAN_URL).',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The <strong>Push &amp; Email Alerts</strong> engine sends real-time tunnel failover, WAN recovery, and security alerts to your phone or inbox:</p>
      <ul>
        <li><strong>🏷️ Rich Status Header on Every Alert:</strong> Every notification includes your custom Router Name (<code>🏷️ SITE_LABEL</code> or router hostname + hardware model), live Tunnel Status (<code>🟢 Connected</code> / <code>🔴 Disconnected</code>), and Cabin Seal status (<code>🛡️ STRICT</code> / <code>⚪ OFF</code>), plus automatic pull status whenever a remote server's <code>PublicKey</code> changes (<code>PUBKEY_STALE</code>), <strong><code>🛫 [&lt;Router&gt;] [AWAY MODE] Remote Guard</code></strong> (<code>REMOTE_GUARD</code>) alerts whenever the router's external WAN IP or NAT posture changes or <code>wgserver</code> is auto-healed, and <strong><code>🩺 SYSTEM_HEALTH</code></strong> alerts (6h cooldown) whenever the 15-minute system health monitor auto-restarts a stopped core daemon (<code>rpcd</code>, <code>uhttpd</code>, <code>dnsmasq</code>) or detects <code>/overlay</code> / <code>/tmp</code> usage <code>&ge; 90%</code>.</li>
        <li><strong>📧 Comma-Separated Multi-Admin Email (<code>To:</code>):</strong> Enter multiple comma-separated email addresses (<code>admin1@domain.com, admin2@domain.com</code>) to alert all router admins at once.</li>
        <li><strong>👥 Server-User Broadcast &amp; Peer Dead-Man's Switch (<code>PEER_DEADMAN_URL</code>):</strong> Configure an independent 5-channel broadcast (<code>ntfy</code>, <code>Discord</code>, <code>Telegram</code>, <code>Comma-Separated Email</code>, <code>Webhook</code>) and dedicated <code>PEER_DEADMAN_URL</code> heartbeat (in <code>#/notifications</code> or CLI <code>P) 👥 Server User Broadcast</code>) that notifies Inbound Server (<code>wgserver</code>) users ONLY on external WAN IP / NAT posture changes (<code>REMOTE_GUARD</code>), ISP outage recovery (<code>WAN_OUTAGE</code>), and Inbound Server start/stop (<code>SERVER_STATUS</code>), without exposing internal router admin telemetry.</li>
        <li><strong>1-Click Test Dispatch:</strong> Click <strong>Send Test Alert</strong> to verify your webhook, bot token, or SMTP server immediately.</li>
      </ul>
      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Direct WAN Offline Delivery, Duplicate Suppression &amp; Dual Dead-Man's Switches:</strong> Notification dispatches use offline <code>curl --resolve</code> direct physical WAN delivery (bypassing blocked or down VPN tunnels) and enforce <code>NOTIFY_THROTTLE_MINUTES</code> (default 30m) duplicate suppression so repeated events never spam your channels. Both the Admin Dead-Man's Switch and Server-User Dead-Man's Switch (<code>PEER_DEADMAN_URL</code>) are pinged on schedule so cloud monitors (Healthchecks.io / Uptime Kuma) can alert admins and peers if router power or ISP internet is completely lost. Terminal command: <code>wgopilot notify test|on|off</code>.</p>
        </div>
      </details>
    `
  },

  'backup': {
    title: 'Configuration Backup & Restore Snapshots (Card Help)',
    icon: '💾',
    badge: 'Disaster Recovery',
    summary: 'Create compressed .tar.gz snapshots (with optional AES-256-CBC passphrase encryption to .tar.gz.enc) of your entire WGOPilot™ configuration, provider keys, and custom split-tunneling rules.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Protect your settings with 1-click disaster recovery snapshots:</p>
      <ul>
        <li><strong>💾 Create Snapshot (<code>.tar.gz</code> or Encrypted <code>.tar.gz.enc</code>) &amp; <code>.bak</code> Separation:</strong> Exports a compact archive (or check <strong>🔐 Encrypt Snapshot</strong> with a passphrase to create an AES-256-CBC <code>.tar.gz.enc</code> snapshot directly in the Backup Manager) containing your VPN profiles (<code>.conf</code> &amp; <code>.ovpn</code>), Hardware Vault keys, custom domain/device bypass lists, personal notes, aliases, and preferences. Automatic <code>/etc/config/network</code>-only rollback <code>.bak</code> files are cleanly separated in a collapsible section below full snapshots.</li>
        <li><strong>📥 Download to PC &amp; 📤 Upload from PC:</strong> Download any <code>.tar.gz</code> snapshot directly to your computer for safe off-router storage, or upload a saved snapshot from your computer (verified with <code>tar -tzf</code> integrity checks) to migrate or recover after a firmware re-flash.</li>
        <li><strong>🔄 Restore &amp; 🗑️ Delete:</strong> Restore any snapshot in one click or prune old snapshots from router flash storage.</li>
        <li><strong>🔀 Cross-Model Restore Protection &amp; Rebind-All:</strong> Backups and Travel Capsules record <code>/tmp/sysinfo/board_name</code> in <code>/etc/wgopilot/.backup_board_name</code>. When restored onto a different router hardware model, WGOPilot™ automatically preserves the target router's native physical <code>/etc/config/network</code> and <code>/etc/config/dhcp</code> interfaces while transplanting all WGOPilot™ settings, profiles, and Vault secrets, followed by automated <code>vault.sh --rebind-all</code>.</li>
        <li><strong>🛡️ Staged Restore Validation &amp; Safety Rollback (<code>pre_restore_network.bak</code>):</strong> All snapshot restores validate archive integrity in <code>/tmp</code> before unpacking. Network configurations are safely staged, and an automatic rollback backup (<code>/etc/config/pre_restore_network.bak</code>) is generated before replacing network settings—ensuring immediate recovery if restoration encounters unexpected parameters.</li>
        <li><strong>🧳 Encrypted System &amp; Travel Capsule (<code>sys-gateway-diag-YYYYMMDD-HHMM.bin</code>):</strong> Generates a timestamped AES-256-CBC + PBKDF2 encrypted standalone archive of all WGOPilot™ binaries, Web Cockpit, Admin Web UI hooks, Hardware Vault keys, and configs with <code>/tmp</code> RAM cryptographic round-trip verification, sanitized 1-line restore guide (<code>gateway-restore-guide.txt</code>), and multi-channel notification transmission (including genuine RFC-2045 <code>multipart/mixed</code> MIME email attachments with <code>System Gateway</code> sender) before clean uninstall.</li>
        <li><strong>🛡️ Secondary Privacy / Duress Login (Dedicated Password):</strong> Prepares a dedicated user-chosen secondary password (explicitly distinct from your normal router admin password, so normal login typos can never trigger a reset) that grants access to stock OpenWrt® and executes a background clean reset without bricking router hardware.</li>
        <li><strong>🔘 Physical Button Quick-Action Trigger (<code>--button-trigger &lt;off|discreet|clear_keys|duress_capsule&gt;</code>):</strong> Ties the physical WPS / Action button on the router chassis to immediate actions: discreet UI mode, hardware vault key clearing, or capsule standby execution with 3 presses in 5 seconds.</li>
        <li><strong>⚡ Power-Loss / Cold-Boot Standby Guard (<code>--cold-boot-guard &lt;off|discreet_standby|smart_standby|deadman_10m&gt;</code>):</strong> Protects privacy if the router power cord is unplugged unexpectedly. Offers Smart Location-Aware Standby (<code>smart_standby</code> — verifies your trusted home modem MAC anchor to auto-resume at home, or enters non-destructive Silent Cover Standby if moved), Discreet UI on boot (<code>discreet_standby</code>), Smart Location-Aware + 10-Minute Check-In Timer (<code>deadman_10m</code>) that auto-resets WGOPilot™ if neither your trusted upstream MAC appears nor the owner logs into the Web Cockpit within 10 minutes of boot, or standard persistence across power cycles (<code>off</code>). Also locks hardware UART serial console logins (<code>ttylogin=1</code>) and arms the OpenWrt® Failsafe Mode boot guard (<code>/lib/preinit/99_sys_failsafe_guard</code> on <code>ext4 / x86_64</code> rootfs images; standard SquashFS routers run preinit before overlay mount).</li>
        <li><strong>🛡️ 10-Layer Hardware &amp; Flash Storage Sanitization:</strong> Deep storage cleanup executing a best-effort file overwrite + flash-balloon pass across all profiles and keys (<code>/overlay</code> JFFS2/UBIFS dirty-block pass; NAND/NOR flash wear-leveling may retain unallocated blocks, so a full factory reset is recommended for maximum assurance), <code>fstrim</code> discard, RAM cache release via <code>drop_caches=3</code>, active connection table flush via <code>nf_conntrack</code>, <code>dnsmasq</code> in-RAM DNS query cache flush, OpenWrt® Failsafe Mode boot guard (<code>/lib/preinit/99_sys_failsafe_guard</code> on <code>ext4 / x86_64</code> rootfs images), UART serial console login lock (<code>ttylogin=1</code>), <code>opkg</code> / <code>apk</code> package-status cleanup, and browser <code>Clear-Site-Data</code> disk cache clearing header.</li>
      </ul>

    <div class="help-tier-box" style="border: 1.5px solid var(--status-coral); background: rgba(239, 68, 68, 0.08);">
      <div class="help-tier-title" style="color: var(--status-coral);">⚠️ Critical Safety Warnings ("Don't Shoot Yourself in the Foot")</div>
      <div style="font-size: 12px; color: var(--text-main); line-height: 1.6;">
        <p style="margin: 0 0 6px 0;"><strong>Warning 1 (Verify Off-Device Capsule First — Step 4 Executes Regardless of Live Send Failure):</strong> While manual uninstall in Step 3 is automatically blocked if encryption, verification, download, or notification delivery fails, <strong>Step 4 (Secondary Privacy Login &amp; Physical Button Trigger) prioritizes immediate completion and executes clean removal even if the router is offline or the live 10-second notification push fails</strong>. Always verify you have downloaded <code>sys-gateway-diag.bin</code> and <code>gateway-restore-guide.txt</code> to your PC/phone or received them via push notifications BEFORE traveling or arming Step 4!</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 2 (Use Practice Box — NEVER Test on Real Login Screen While Armed):</strong> Never type your Secondary Privacy Password into the actual router login screen to test it! That immediately triggers a clean reset (best-effort file overwrite + flash-balloon pass)! Always use the <code>🧪 Practice Test Secondary Password</code> box in Step 4 of the Travel Capsule modal for safe simulation.</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 3 (Post-Reset Root Password):</strong> When triggered via the Web Cockpit or LuCI using your dedicated Secondary Privacy Password, <code>root</code>'s normal admin password remains <strong>unchanged</strong> so you keep SSH recovery access with your normal password. Only when optional <strong>SSH Privacy Login</strong> is armed is <code>root</code>'s SSH password changed to your armed SSH Privacy Password (so SSH in using that password or your SSH public key to run the 1-line restore command, and update your SSH password afterward).</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 4 (SSH Privacy Login &amp; Owner Key Access):</strong> When SSH Privacy Login (Secondary Privacy Password) is enabled, routine owner SSH administration should use an SSH Public Key (<code>/etc/dropbear/authorized_keys</code>) because public-key auth bypasses password checks and never triggers the secondary privacy password reset.</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 5 (Discreet Mode Hides Documentation):</strong> Enabling <code>🕵️ Discreet Mode</code> completely suppresses all <code>ℹ️ Help</code> buttons and <code>#/help</code> to protect you during border or device inspections. To view documentation again, navigate to <code>⚙️ Settings</code> and toggle Discreet Mode OFF.</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 6 (Physical Button Debounce):</strong> The physical button emergency trigger requires 3 deliberate presses within a 5-second window to prevent accidental trips. If set to <code>clear_keys</code> or <code>duress_capsule</code>, ensure you have backed up your configuration capsule before testing.</p>
        <p style="margin: 0;"><strong>Warning 7 (Dead-Man Check-In Timer):</strong> When Cold-Boot Guard is set to <code>deadman_10m</code>, you must log into the Web Cockpit within 10 minutes of the router booting. If you fail to log in within 10 minutes, the router executes a clean reset (best-effort file overwrite + flash-balloon pass). Always ensure you have access to your pre-staged <code>sys-gateway-diag.bin</code> capsule beforehand.</p>
      </div>
    </div>


      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Archive Contents:</strong> Packages <code>/etc/wgopilot.conf</code>, <code>/etc/wgopilot_domains.conf</code>, <code>/etc/wgopilot_links.conf</code>, <code>/etc/wgopilot_notes/</code>, <code>/etc/wgopilot/wg_config/</code> (including both <code>custom/outbound_vpn/</code> and <code>custom/inbound_server/</code>), <code>/etc/wgopilot/vault/</code>, <code>/etc/wgopilot/ovpn_config/</code>, <code>/etc/wgopilot/server/</code>, <code>/etc/wgopilot/device_names.txt</code>, <code>/etc/wgopilot/bypass_tree.json</code>, <code>/etc/wgopilot/i18n_active.json</code>, and <code>/etc/crontabs/root</code> (WGOPilot™ cron block).</p>
          <p><strong>Safe Exclusion:</strong> Ephemeral standby caches and unencrypted runtime state are strictly excluded from archives.</p>
          <p><strong>Terminal Command:</strong> <code>/usr/share/wgopilot/helpers/backup_manager.sh --create</code> (or Option <code>8 -&gt; 6</code> in the interactive menu).</p>
        </div>
      </details>
    `
  },

  'advisor-optimizer': {
    title: 'Workload Optimizer & Network Advisor Suite',
    icon: '🎯',
    badge: 'Performance & Tuning',
    summary: '5 On-Demand Workload Profiles (4K Streaming, Gaming & VoIP, P2P, Maximum Privacy, Whole-Home) synced with Cockpit Flight Mode Presets, plus Bottleneck Analyzer, Path MTU Prober, DNS Speed Race, Device Inspector, and Flight Data Card.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Automatically tune your router's kernel, MTU, DNS, and firewall parameters for your primary activity—synchronized bidirectionally with the 5 Cockpit 1-Click Flight Mode Presets (<code>streaming</code>, <code>gaming</code>, <code>p2p</code>, <code>privacy</code>, <code>wholehome</code>; <code>standard</code> accepted as an alias for <code>wholehome</code>)—or diagnose hidden bottlenecks in one click:</p>
      <ul>
        <li><strong>🎯 5 On-Demand Workload Profiles (Zero Continuous Overhead):</strong>
          <ul>
            <li><strong>4K UHD Remux Streaming, Media &amp; IPTV (<code>streaming</code>):</strong> Scales kernel socket buffers (4 MB on &ge;256 MB RAM, 1 MB on &lt;256 MB), enables Multi-Core Packet Steering (RPS/XPS) &amp; <code>1350</code> MTU (1310B MSS), and recommends <strong><code>pool (Regional Pool)</code></strong> (<code>🟢 OPTIMAL</code> on <code>NordVPN®</code> <code>*.wg.nordhold.net</code> and <code>Surfshark®</code> <code>*.prod.surfshark.com</code> in <code>standard</code> group). Resolves the pool domain once at connect time, pairs the IP with its exact Curve25519 <code>PublicKey</code>, and locks onto that single unchanging IP for the entire session (zero mid-movie rotation), protected by <strong>Active Stream Guard (1500 KB/s / 12 Mbps)</strong> and multi-metro <strong>Warm Standby</strong> failover.</li>
            <li><strong>Low-Latency Gaming, VoIP &amp; Video Calls (<code>gaming</code>):</strong> Sets a tight <code>15s</code> NAT keepalive, <code>1350</code> MTU, <code>50%</code> Autopilot Max Server Load cap, Multi-Core Packet Steering, and low-jitter gate routing.</li>
            <li><strong>High-Connection P2P, Torrenting &amp; Seeding (<code>p2p</code>):</strong> Expands <code>nf_conntrack_max</code> (32,768 on &ge;256 MB RAM), tightens stale UDP peer timeout (<code>15s</code>), scales socket buffers, selects P2P server groups where supported, and enforces Strict Cabin Seal + IPv6 block.</li>
            <li><strong>Maximum Privacy &amp; Anti-Tracking Lockdown (<code>privacy</code>):</strong> Enforces Strict Cabin Seal, IPv6 leak block, Multi-Core Packet Steering, hardened socket buffers, and Encrypted Tunnel DNS Shield—accepting Provider DNS, any active Router RAM DNS Shield (<code>DNS_SHIELD_MODE</code>), or any custom privacy DNS (Quad9®, AdGuard®, Cloudflare® Security, Mullvad®, NextDNS®, Control D™).</li>
            <li><strong>Whole-Home Everyday Browsing &amp; Work-From-Home (<code>wholehome</code>):</strong> Audits the 5 core whole-home stability pillars (<em>Whole-Home High-Availability Gate Mode</em> defaulting to <code>pool</code> where supported, <em>Cabin Seal &amp; IPv6 Leak Protection</em>, <em>Multi-Device 4 MB Kernel Socket Buffers</em>, <em>Multi-Core Packet Steering RPS/XPS</em>, and <em>1350 MTU &amp; TCP MSS Clamping</em>) without forcibly injecting domain bypass lists.</li>
          </ul>
        </li>
        <li><strong>🎨 Input Border Key &amp; CLI Status Parity:</strong> Values applied by official Workload Profiles and Flight Wizards (<code>KEEPALIVE</code> <code>15s</code>/<code>25s</code>, <code>LOAD_THRESHOLD</code> <code>50%</code>/<code>80%</code>, <code>MAX_LOSS_PCT</code> <code>15%</code>/<code>40%</code>, <code>MAX_RTT_MS</code> <code>250ms</code>/<code>450ms</code>, and all 4 <code>FLIGHT_PRESET</code> modes) display as <strong>🟢 Recommended</strong> in the Web Cockpit (<code>[=]</code> in CLI) alongside <strong>🟡 Custom Value</strong> (<code>[*]</code> in CLI) and <strong>🔵 Unsaved</strong>.</li>
        <li><strong>🔬 Network Advisor Suite (Diagnostics 12–16):</strong>
          <ul>
            <li><strong>Bottleneck Analyzer:</strong> Compares CPU load, RAM pressure, WAN baseline latency, and tunnel overhead to pinpoint the exact cause of slowdowns.</li>
            <li><strong>Path MTU Auto-Probe:</strong> Sends calibrated DF (Don't Fragment) probes to discover and apply your link's exact fragmentation-free MTU ceiling.</li>
            <li><strong>DNS Speed Race:</strong> Benchmarks your Provider DNS against Cloudflare® (<code>1.1.1.1</code>), Quad9® (<code>9.9.9.9</code>), Google® (<code>8.8.8.8</code>), and AdGuard®, and applies the fastest resolver in 1 click.</li>
            <li><strong>LAN Device &amp; Inbound Peer Connection Inspector:</strong> Shows active per-device conntrack sessions (including connected Inbound Server travel peers), bandwidth usage, and whether each device is flying over VPN or bypassed via Table 100.</li>
            <li><strong>Shareable Flight Data Card:</strong> Generates a sanitized, zero-exposure summary card safe to share in forums or support chats.</li>
          </ul>
        </li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Profile Engine &amp; Bidirectional Sync:</strong> Executed by <code>/usr/share/wgopilot/helpers/optimizer.sh</code> and <code>network_advisor.sh</code>, persisting sysctl tuning to <code>/etc/sysctl.d/99-wgopilot-tuning.conf</code> and synchronizing <code>WORKLOAD_PROFILE</code> with Cockpit <code>FLIGHT_PRESET</code> (<code>standard</code> &harr; <code>wholehome</code>, <code>streaming</code>, <code>gaming</code>, <code>privacy</code>).</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot optimize [--audit|--apply|--reset] [streaming|gaming|p2p|privacy|wholehome]</code>, <code>wgopilot mtu auto</code>, <code>wgopilot dns fastest</code>, and <code>wgopilot card [--save]</code>.</p>
        </div>
      </details>
    `
  },

  'cli-reference': {
    title: 'Interactive SSH Cockpit & One-Shot CLI Reference',
    icon: '🖥️',
    badge: 'Terminal & Automation',
    summary: 'Complete reference for the 42-column interactive SSH Cockpit hotkeys, contextual drawers, and one-shot CLI verbs for scripting and headless administration.',
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>Every feature in the Web Cockpit is also available over SSH with a mobile-friendly 42-column interactive HUD and clean one-shot CLI commands:</p>
      <ul>
        <li><strong>🧭 Interactive SSH Cockpit 4-Group Menu Structure (<code>wgopilot</code> — 1:1 Web-Aligned):</strong>
          <ul>
            <li><strong>✈️ Flight Control:</strong>
              <code>1) ⚡ Connect / 🛑 Disconnect VPN</code> •
              <code>2) 🌐 Select Destination (Cities / Aliases)</code> (browse 70+ countries/cities or press <code>@</code> for Quick Alias) •
              <code>3) 📁 Config Files (.conf / .ovpn)</code> (Vault-protected <code>VAULT_MANAGED:&lt;id&gt;</code> profiles &amp; <code>E) Export .conf</code>) •
              <code>4) 🚀 Flight Wizards (10 Guided)</code> (<code>P)</code> 3-Step First-Flight Wizard + 9 frequency-ordered multi-setting wizards).</li>
            <li><strong>🛡️ Routing &amp; Remote Access:</strong>
              <code>5) 🔀 Split-Tunnel (Devices &amp; Apps)</code> (<code>1</code> Devices, <code>2</code> 1-Click Presets, <code>3</code> Custom Domains, <code>4</code> Test Website, <code>5</code> Network/VLAN, <code>6</code> Domestic Country) •
              <code>6) 🛩️ Inbound VPN Server (Hangar)</code> (<code>wgserver</code>, QR codes, Guest LAN Isolation &amp; Remote Guard).</li>
            <li><strong>🩺 Performance, Health &amp; Maintenance:</strong>
              <code>7) 🩺 Diagnostics, Speed &amp; Leak Audit</code> (17-tool diagnostic suite: <code>1</code> Self-Analyzer, <code>2</code> Leak Test, <code>3</code> Speedometer, <code>4</code> Ping Benchmarker, <code>5</code> Status/IP, <code>6</code> Flight Recorder Log, <code>7</code> Bandwidth Trends, <code>8</code> Conflict Scan, <code>9–17</code> Probes/Audit incl. <code>13</code> Workload Optimizer) •
              <code>8) 🛠️ Maintenance, Autopilot &amp; Backup</code> (<code>1</code> Autopilot, <code>2</code> Warm Standby, <code>3</code> Self-Healing Repair Wizard, <code>4</code> Cron Schedules, <code>5</code> Firewall Audit, <code>6</code> Config Backup &amp; Restore, <code>7</code> Software Updates, <code>8</code> Restart Network).</li>
            <li><strong>⚙️ Settings, Alerts &amp; Help:</strong>
              <code>9) ⚙️ Settings, Vault, Alerts &amp; Stealth</code> (<code>1</code> Tunnel &amp; Network Prefs [incl. <code>P) Pause / Resume VPN</code> &amp; <code>E) CLI Editor</code> to pick <code>vi</code> or <code>nano</code>], <code>2</code> Key &amp; Credential Vault, <code>3</code> Destination Aliases, <code>4</code> Push &amp; Email Alerts, <code>5</code> Port Forwarding, <code>6</code> Stealth, Privacy &amp; Travel, <code>7</code> System Setup &amp; Uninstall) •
              <code>?) 📚 Help, Logbook &amp; Deals</code> (38-topic 42-col manual &amp; Pilot's Logbook) •
              <code>/) 🔍 Search</code> • <code>0) 🚪 Exit</code>.</li>
          </ul>
        </li>
        <li><strong>⌨️ Interactive SSH Cockpit Hotkeys (<code>wgopilot</code>):</strong>
          <ul>
            <li><strong>Top Toggle Bar:</strong> Press <code>A</code> (Cabin Seal Kill Switch), <code>B</code> (open the 42-col Gate Select picker menu), <code>G</code> (open the 7-Group Server Group Picker: Standard, P2P, Double VPN / MultiHop / Secure Core, Onion, Dedicated IP, Static IP, Port Forwarding), <code>W</code> (Warm Standby Manager), <code>I</code> (Inbound VPN Server), <code>O</code> (Stealth 443 &amp; OpenVPN® Engine), or <code>@</code> (Quick Alias inside Destination).</li>
            <li><strong>Quick Action Row:</strong> Press <code>V</code> (Leak Test Audit), <code>C</code> (12-Point Self-Analyzer Doctor), <code>R</code> (Speed Benchmark), or <code>J</code> (Context-Aware Related Tools Drawer, including interactive <code>⏸️ Pause / Resume VPN</code>).</li>
            <li><strong>Server &amp; Country Picker Shortcuts:</strong> Inside the CLI Destination Country &amp; City Lists (<code>Option 2</code>), items are <strong>sorted A–Z</strong> with <strong>left-gutter <code>⭐</code> active markers</strong>, a <strong>1 Hz CLI progress spinner</strong> during API/cache steps, and a unified <strong><code>0) ⬅️ Previous Menu (or Enter/q)</code></strong> footer—use <code>[n/p]</code> to page forward/back and <code>[a-z]</code> or <code>/a</code> for instant letter jump. Inside any city/country gate list, press <code>B</code> to open the 42-col Gate Select picker menu (<strong>Provider-Aware Gate Mode</strong>: Surfshark® Standard offers <em>Provider Pool (Auto)</em> &amp; <em>Static Config Mode</em>, while Static IP / MultiHop and NordVPN® offer <em>Fastest Server</em> &amp; <em>Manual</em>), type <code>W#</code> (e.g. <code>w2</code>) to pin a server as Warm Standby, type <code>S#</code> (e.g. <code>s2</code>) to save a static <code>.conf</code> file, or <code>N</code>/<code>P</code> to page.</li>
            <li><strong>Universal Navigation:</strong> Press <code>J</code> in any menu to open Related Tools, follow <code>Next:</code> action prompts after tests, or type <code>00</code> from any sub-menu to jump straight back to the Main Cockpit.</li>
          </ul>
        </li>
        <li><strong>⚡ Complete One-Shot CLI Verb Reference:</strong>
          <ul>
            <li><code>wgopilot up | down | status</code> — Connect, disconnect, or print instant tunnel status.</li>
            <li><code>wgopilot pause [1-120] | resume</code> — Temporarily pause the VPN onto direct ISP WAN for 1–120 minutes (default 15m) with automatic reconnect &amp; Cabin Seal re-arming, or resume and re-seal immediately.</li>
            <li><code>wgopilot &lt;code|alias|country&gt;</code> — Fly directly to an airport code (<code>wgopilot clt</code>), alias, or country; add <code>-s</code> to pick a specific server gate or <code>-g &lt;group&gt;</code> to set any of the 7 server groups.</li>
            <li><code>wgopilot speedtest | ping</code> — Run multi-sample throughput benchmark or regional ping latency test.</li>
            <li><code>wgopilot doctor [--fix]</code> — Run the 12-point Pre-Support Self-Analyzer and optionally auto-fix issues.</li>
            <li><code>wgopilot --recover [--json]</code> — Run Crash-Safe Power-Loss &amp; State Recovery self-healer.</li>
            <li><code>wgopilot card [--save]</code> — Generate a zero-exposure Flight Data Card.</li>
            <li><code>wgopilot mtu [auto|&lt;1200-1500&gt;|--raw|--json]</code> &amp; <code>wgopilot dns [fastest|race|&lt;ip&gt;|--raw|--json]</code> — Auto-probe optimal Path MTU, benchmark &amp; apply the fastest DNS resolver, or read live values cleanly.</li>
            <li><code>wgopilot optimize [--audit|--apply|--reset] [profile]</code> — Audit or apply a workload profile (<code>streaming</code>, <code>gaming</code>, <code>p2p</code>, <code>privacy</code>, <code>wholehome</code>).</li>
            <li><code>wgopilot ovpn [up|down|status|install|remove]</code> — Control the on-demand OpenVPN® &amp; TCP <code>:443</code> Stealth engine.</li>
            <li><code>wgopilot standby [pin|unpin|swap]</code> &amp; <code>wgopilot autopilot [on|off|status]</code> — Manage sub-second Warm Standby and the Autopilot daemon.</li>
            <li><code>wgopilot bypass add|del|list &lt;domain&gt;</code> &amp; <code>wgopilot split add &lt;ip&gt;|preset &lt;name&gt;</code> — Manage domain and device split-tunneling rules.</li>
            <li><code>wgopilot server start|stop|add|qr|--test-doors</code> &amp; <code>wgopilot pf status|refresh|on|off</code> — Manage 4-Door Inbound Server (WireGuard® + OpenVPN®), verify all 4 travel doors, and control NAT-PMP Port Forwarding.</li>
            <li><code>wgopilot --stealth &lt;on|off|status&gt;</code>, <code>wgopilot --double-hop &lt;on|off&gt;</code> &amp; <code>wgopilot --isolate-lan &lt;on|off&gt;</code> — Toggle Stealth Anti-DPI framing, Double-Hop remote routing, or Guest LAN Isolation.</li>
            <li><code>wgopilot compliance [--json]</code> / <code>wgopilot audit --report</code> — Run the 10-Control Enterprise Security &amp; Compliance Audit.</li>
            <li><code>wgopilot notify test|on|off</code> — Test or toggle push notification channels.</li>
            <li><code>wgopilot get [KEY] [--raw|--json] | set &lt;KEY&gt; &lt;VAL&gt;</code>, <code>WGOPILOT_NON_INTERACTIVE=1</code> (zero-prompt mode exiting <code>2</code> on unknown flags or missing TTY), &amp; <code>wgopilot cache rebuild</code> — Inspect/modify config keys or rebuild the server catalog cache.</li>
            <li><code>wgopilot drift | repair-drift</code> — Audit live firewall/routing state for configuration drift or auto-heal in one command.</li>
            <li><code>wgopilot update [--fix]</code> &amp; <code>wgopilot web [--restart]</code> — Check/install software updates or verify/restart the Web Cockpit service.</li>
          </ul>
        </li>
      </ul>

      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>42-Column Display Guarantee:</strong> All interactive menus and help sheets (<code>/usr/share/wgopilot/helpers/help/*.txt</code>) are strictly bounded to <code>&lt;= 42</code> columns so you can administer your router cleanly from mobile SSH clients (Termius, Blink, JuiceSSH) without horizontal wrapping.</p>
          <p><strong>Terminal Command:</strong> <code>wgopilot --help</code> (quick CLI synopsis) or <code>wgopilot</code> -&gt; Option <code>?</code> (38-topic Interactive Help &amp; Pilot's Logbook).</p>
        </div>
      </details>
    `
  },
  'faq-design-philosophy': {
    title: 'FAQ: Why WGOPilot™ Works This Way (Design & Safety)',
    icon: '💡',
    badge: 'FAQ & Architecture',
    summary: 'Answers to the 5 most common questions about explicit Save vs. Auto-Save, fast Country/City cards vs. World Maps, on-demand Speedometer tests, OpenWrt® authentication, and single-profile (.conf & .ovpn) key export security.',
    content: `
      <h4>✈️ Frequently Asked Questions</h4>
      <p>WGOPilot™ runs directly on embedded router hardware running OpenWrt® where flash storage, RAM, cryptographic key security, and uninterrupted network uptime are critical. Here is why key workflows are designed the way they are:</p>
      <ul>
        <li><strong>1. Why do network settings wait until you click "✓ OK" or "💾 Save Changes" instead of auto-saving on every click?</strong><br>
          Unlike a plain-text note, changing VPN protocol, DNS, MTU, or Firewall rules reloads router services (<code>netifd</code>, <code>fw4</code>, <code>dnsmasq</code>) and can briefly reset active connections. Changes wait safely until you click <strong>✓ OK</strong> or <strong>💾 Save Changes</strong>; clicking <strong>✕ Cancel</strong> undoes everything instantly—so your router never drops connections while you are still editing.</li>
        <li><strong>2. Why does Select Destination (<code>#/servers</code>) use searchable Country/City cards instead of a 3D or vector World Map?</strong><br>
          Interactive map tile libraries consume hundreds of kilobytes of scarce router <code>/overlay</code> flash storage (many OpenWrt® routers have only <code>8–16 MB</code> free) and add heavy mobile browser overhead. Searchable Country/City cards with multi-select Region filters, 3-letter Airport Codes, and live latency (<code>ms</code>) badges load in milliseconds and preserve flash memory.</li>
        <li><strong>3. Why is the Speedometer (<code>#/speedtest</code>) run on-demand instead of on an automated hourly schedule?</strong><br>
          Full download/upload throughput benchmarks transfer tens or hundreds of megabytes of data per run, which would consume ISP data caps, trigger VPN provider rate limits, and cause lag spikes during video calls or gaming. For continuous 24/7 health monitoring, <strong>Autopilot</strong> uses featherweight <code>ping</code> latency and handshake probes that use virtually zero bandwidth.</li>
        <li><strong>4. Why does the Web Cockpit require logging into OpenWrt® even just to view tunnel status?</strong><br>
          Even read-only status telemetry displays your public WAN/VPN IP, connected LAN device MAC/IP addresses, and split-tunneling policies. Requiring standard OpenWrt® <code>rpcd</code> session authentication guarantees that guests or untrusted IoT devices on your Wi-Fi cannot inspect your network topology.</li>
        <li><strong>5. Why are Inbound Server peers (<code>#/server-mode</code>) and Outbound VPN profiles (<code>.conf</code> &amp; <code>.ovpn</code> in <code>#/configs</code>) exported with keys one file at a time instead of a "Download All Unencrypted Profiles" bundle?</strong><br>
          Phones and tablets enroll in the Inbound Server directly by scanning their on-screen <strong>QR code</strong> without needing a file download at all. When exporting desktop/laptop profiles with restored plaintext keys—whether Inbound Server <code>.conf</code> peers or Outbound WireGuard® (<code>.conf</code>) and OpenVPN® (<code>.ovpn</code>) profiles—exporting one file at a time prevents leaving a single unencrypted master archive of <em>all</em> your private keys and credentials sitting in a computer's <code>Downloads</code> folder (where a single compromised PC would expose every tunnel at once). For full router disaster recovery, use <strong>Backup &amp; Restore (<code>#/backup</code>)</strong>, which keeps secrets protected inside <code>VAULT_MANAGED:&lt;id&gt;</code> Hardware Vault pointers.</li>
      </ul>
    `
  },
  'cockpit-gateway': {
    title: "Active Gateway Details (Card Help)",
    icon: "🛫",
    summary: "Real-time tunnel telemetry, endpoint address, assigned tunnel IP, and 1-click popup shortcuts for your active VPN connection.",
    content: `
    <p>The <strong>Active Gateway Details</strong> card on the Cockpit Flight Deck shows your router's live connection state and lets you click any status badge to adjust its underlying setting in place.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Captive Portal Assist &amp; Pause:</strong> Temporarily pauses the VPN &amp; Cabin Seal for 5 minutes via Captive Portal Assist (or 5m/15m manual pause via <strong>⏸️ Pause (5m/15m)</strong> in Web, or CLI <code>wgopilot pause [1-120]</code> / <code>wgopilot resume</code>) so you can sign into hotel/airport Wi-Fi splash pages or perform direct WAN tasks, then automatically reconnects and re-seals the tunnel.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#btn-pause-vpn', 'cockpit-flight-deck')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🌐 Select Destination:</strong> Opens the Select Destination screen (or Static Config Mode profile list if using <code>.conf</code> / <code>.ovpn</code> files) to fly to a different city or country.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#btn-switch-gate', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔄 Rotate VPN IP:</strong> Shown when connected via an automated provider city/pool — immediately rotates to a fresh server and exit IP in your current city without leaving the Cockpit.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#btn-rotate-ip', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Flying with (Provider Badge):</strong> Shows your active VPN provider (e.g., NordVPN®, Surfshark®, Mullvad®, Proton VPN®, PIA®, or Static Config Mode). Click it to open Core Settings in place.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-provider', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Destination:</strong> Displays the current city/country or Static Config Mode profile name. Click to jump to destination selection.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-destination', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Gate (Endpoint):</strong> Shows the active server hostname or IPv4 address. Click to switch your Destination Gate or Config Profile.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-gate', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>VPN Tunnel (Runway):</strong> Displays live WireGuard® handshake age or VPN tunnel status for OpenVPN®. Click to open the Speedometer in place.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-runway', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>ISP Internet (WAN):</strong> Verifies physical ISP router connectivity independent of the VPN tunnel. Click to inspect or override the WAN Gateway.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-skies', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Kill Switch (Cabin Seal):</strong> Read-only status badge showing whether strict firewall leak protection is <code>🟢 STRICT (Leaks Blocked)</code> or <code>🟠 OFF (Open)</code>. Toggle Cabin Seal ON or OFF in the <strong>Quick Flight Controls &amp; Avionics</strong> card beside this panel.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-ks', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Public Exit IP:</strong> Displays your live external IPv4 address visible to websites (with a 1-click <code>📋</code> copy button). Click the Public Exit IP button to run the <strong>5-Vector Security &amp; Leak Audit</strong> in place.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-ip', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Interface / Assigned IP:</strong> Shows the active Linux network interface and internal tunnel IP (e.g., wgopilot • 10.5.0.2). Click to open Advanced VPN & Kernel Avionics centered on the Active Tunnel Interface & IP row.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-assigned', 'cockpit-gateway')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '#set-PROVIDER')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-advanced', '#adv-row-interface-ip')" title="Open card in place">
            🪟 Advanced VPN & Kernel Avionics
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('speedtest-main', '')" title="Open card in place">
            🪟 Speedometer Benchmark
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('ovpn-engine', '')" title="Open card in place">
            🪟 On-Demand Tunnel Engine (for OpenVPN®)
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Live Telemetry Source:</strong> Polled via <code>ubus call wgopilot getStatus</code> reading kernel <code>wg show &lt;iface&gt; dump</code>, <code>ip -4 addr show dev &lt;iface&gt;</code>, and <code>/etc/wgopilot/wgopilot.conf</code>.</li>
          <li><strong>Handshake Health:</strong> WireGuard® rotates ephemeral session keys every 120 seconds; any handshake age under <code>180s</code> (or <code>HANDSHAKE_TIMEOUT</code>) indicates an active bidirectional tunnel.</li>
          <li><strong>CLI Equivalent:</strong> Run <code>wgopilot -s</code> or open the interactive SSH cockpit with <code>wgopilot</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'cockpit-controls': {
    title: "Quick Flight Controls & Avionics (Card Help)",
    icon: "⚡",
    summary: "Instant 1-click toggles for Cabin Seal Kill Switch, Gate Select Mode, Autopilot Failover, DNS Leak Shield, Tunnel MSS, Protocol Engine, and Away Mode.",
    content: `
    <p>The <strong>Quick Flight Controls &amp; Avionics</strong> card gives you immediate control over your router's most important security and routing policies directly from the main Cockpit.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Cabin Seal (Kill Switch):</strong> Toggles strict firewall leak protection ON or OFF. When STRICT, LAN devices cannot leak unencrypted traffic to the ISP if the VPN drops.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-btn-ks', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Gate Select Mode:</strong> Choose how WGOPilot™ connects: <em>Provider Pool</em> (connects via the provider's City/Country Pool domain, where the provider dynamically assigns a backend pool node—separate from standalone servers), <em>Fastest Server</em> (connects to the lowest-load standalone individual server from the city's public server cluster), <em>Manual Picker</em> (choose either the City Pool domain or any standalone individual server), or <em>Static Config Mode</em>.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#select-cockpit-gateselect', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Autopilot Failover:</strong> Shows the server congestion threshold (e.g., 80% load) where Autopilot automatically switches gates. Click to adjust in Autopilot &amp; Warm Standby.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-btn-autopilot-failover', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>DNS Leak Shield:</strong> Confirms encrypted tunnel DNS enforcement. Click to configure Provider vs. Custom DNS resolvers in place.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-btn-dns-shield', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Tunnel Frame MSS:</strong> Displays active TCP MSS clamping and interface MTU (e.g., 1310 Bytes • MTU 1350 • Clamped). Click to adjust MTU in place.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-val-mss', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Tunnel Protocol Engine, 1-Click Flight Mode Presets &amp; Away Mode (Remote Guard):</strong> Switch between Kernel WireGuard® (UDP) and On-Demand OpenVPN® (UDP / Stealth TCP :443), toggle the 5 1-Click Flight Mode Presets (<code>streaming</code>, <code>gaming</code>, <code>p2p</code>, <code>privacy</code>, <code>wholehome</code> — synced bidirectionally with the Workload Optimizer; <code>standard</code> aliases <code>wholehome</code>), or arm Away Mode (Remote Management Guard) before traveling.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('cockpit', '#card-btn-away-mode', 'cockpit-controls')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-autopilot', '#maint-input-load-thr')" title="Open card in place">
            🪟 Autopilot &amp; Warm Standby
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('server-profile-cfg', '')" title="Open card in place">
            🪟 Inbound Server & Peers
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('split-domains', '')" title="Open card in place">
            🪟 Custom Domain Bypass
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('software-updates', '')" title="Open card in place">
            🪟 Software Version & Updates
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Cabin Seal Firewall Mechanics:</strong> Controls the UCI <code>firewall.lan_vpn</code> forwarding rule and strict drop policy in <code>fw4</code> (<code>nftables</code>).</li>
          <li><strong>TCP MSS Clamping:</strong> Enables <code>uci set firewall.@zone[vpn].mtu_fix='1'</code> so SYN packets are clamped to <code>MTU - 40</code> bytes, preventing PMTUD blackholes.</li>
          <li><strong>CLI Equivalent:</strong> <code>wgopilot -x on|off</code> (Kill Switch), <code>wgopilot -g pool|server|manual</code> (Gate Mode).</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'settings-core': {
    title: "Primary Tunnel, Provider & Failover Routing (Card Help)",
    icon: "🛫",
    summary: "Configure your active VPN provider, Router Site Label, Cabin Seal Kill Switch, Gate Mode, Server Group, and Warm Standby Failover.",
    content: `
    <p>The <strong>Core WGOPilot™ Settings</strong> card holds the primary everyday controls that govern how your router connects, heals, and resolves DNS over the VPN tunnel. Every persistent input displays a live <strong>Input Border Key</strong> state—<strong>🟢 Recommended</strong> (including official Workload Profile &amp; Flight Wizard values: Keepalive <code>15s</code>/<code>25s</code>, Load <code>50%</code>/<code>80%</code>, Loss <code>15%</code>/<code>40%</code>, RTT <code>250ms</code>/<code>450ms</code>, and all 5 Flight Presets), <strong>🟡 Custom Value</strong>, or <strong>🔵 Unsaved</strong>. <em>(Changes wait safely until you click <strong>✓ OK</strong> or <strong>💾 Save Changes</strong>; clicking <strong>✕ Cancel</strong> undoes everything instantly.)</em></p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Router Site Label (Multi-Router ID):</strong> Assign a friendly badge (e.g., Home, Cabin, Office-HQ) shown in the top-right header and included in all push notifications.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-SITE_LABEL', 'settings-card-appearance')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Active VPN Provider:</strong> Switch between the 5 built-in automated providers (NordVPN®, Surfshark®, Mullvad®, Proton VPN®, PIA®) or Custom <code>.conf</code>/<code>.ovpn</code> Profiles. Each built-in provider is handled by a modular plug-in queried automatically across routing, CLI, and Web Cockpit controls.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-PROVIDER', 'settings-core')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🛡️ Autopilot &amp; Warm Standby Failover (Consolidated Summary):</strong> Real-time summary displaying live status badges for Autopilot state, active/armed standby gate, Max Server Load %, and Smart Packet-Loss % &amp; Latency RTT thresholds. Click the <strong>🛠️ Configure Autopilot &amp; Standby</strong> button to open the canonical configuration card in an in-place modal (or configure it in <code>#/maintenance</code>).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '[onclick*=&quot;maint-autopilot&quot;]', 'settings-core')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🪟 In-Place Card Popup Launchers:</strong> Replaces duplicate full cards in Settings with fast modal launchers: <strong>🎯 Workload Optimizer</strong> (<code>workload-optimizer</code>), <strong>⚡ DNS Speed Race</strong> (<code>dns-race</code>), <strong>📐 Probe Path MTU</strong> (<code>mtu-prober</code>), <strong>🧹 Report &amp; /tmp Cleanup</strong> (<code>settings-report-cleanup</code>), and <strong>⏰ Configure Schedules</strong> (<code>maint-cron</code>).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#settings-card-network', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Tunnel MTU & Frame MSS Clamping:</strong> Packet size ceiling for the tunnel interface (default 1350 for universal fragmentation-free streaming, PPPoE, Double-NAT & 5G; up to 1420 max).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-MTU', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Persistent Keepalive (seconds):</strong> Sends a tiny encrypted heartbeat every N seconds (<code>25s</code> standard for home broadband; <code>15s</code> recommended for 5G cellular, Starlink®, or CGNAT) to keep NAT mappings open through upstream ISP modems.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-KEEPALIVE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Tunnel DNS Resolver:</strong> Choose Provider Default DNS or enter custom IPv4 resolvers (e.g., Cloudflare® 1.1.1.1, Quad9® 9.9.9.9, Control D™, NextDNS®).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-DNS_MODE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Tunnel Interface & WAN Override:</strong> Advanced overrides for the Linux tunnel interface name (default wgopilot) and physical upstream WAN gateway.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-INTERFACE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>📱 Upstream WAN Uplink / Phone USB Tethering &amp; Hotspot:</strong> Binds WGOPilot™ to a phone USB tether (<code>usb0</code> / <code>rndis0</code>), cellular modem (<code>wwan0</code>), or travel Wi-Fi repeater (<code>wwan</code> / <code>sta0</code>) with 1-click interface scan and switching.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-wan-uplink', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🏨 Hotel &amp; Airport Captive Portal Login Assistant (5-Min Assist):</strong> Temporarily unseals Cabin Seal (Kill Switch) and pauses the VPN for 5 minutes with automatic safety timer to allow signing into hotel or airport Wi-Fi login splash pages, then automatically re-seals.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-captive-portal-assist', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🧠 Max Router RAM Usage Ceiling (MAX_RAM_PCT):</strong> Interactive modal control to set an upper threshold (default 80%) on router volatile memory usage, preventing Out-Of-Memory (OOM) kernel panics on 128MB RAM embedded hardware during heavy routing.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-MAX_RAM_PCT', 'settings-card-shield')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🧳 Travel &amp; Privacy Capsule (sys-gateway-diag.bin):</strong> Creates a standalone encrypted backup capsule of all WGOPilot™ binaries, configurations, and Hardware Vault keys with cryptographic round-trip verification in /tmp RAM.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-travel-capsule', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🛡️ Secondary Privacy / Duress Login (Dedicated Password):</strong> Standby login option using a dedicated user-chosen password (distinct from your normal router admin password, so normal login typos can never trigger a reset) that activates clean reset into stock OpenWrt®.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-travel-capsule', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔘 Physical Button Quick-Action Trigger (--button-trigger &lt;off|discreet|clear_keys|duress_capsule&gt;):</strong> Configures the physical WPS/Action router button (/etc/rc.button/wps and /etc/rc.button/BTN_1) with a 3-press in 5 seconds debounce window to trigger Discreet Mode, key clear, or System Capsule Standby without opening a laptop or phone.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-settings-button-trigger', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>⚡ Power-Loss / Cold-Boot Standby Guard (COLD_BOOT_GUARD):</strong> Protects privacy if the router power cord is unplugged unexpectedly. Configurable to Smart Location-Aware Standby (<code>smart_standby</code> — verifies your trusted home modem MAC anchor to auto-resume at home, or enters Silent Cover Standby if moved), Boot into Discreet UI + Pause VPN (<code>discreet_standby</code>), Smart Location-Aware + 10-Minute Check-In Timer (<code>deadman_10m</code>) that auto-resets WGOPilot™ if neither your trusted upstream MAC appears nor the owner logs into the Web Cockpit within 10 minutes of power restoration, or standard persistence across power cycles (<code>off</code>). Also locks hardware UART serial console logins (<code>ttylogin=1</code>) and arms the OpenWrt® Failsafe Mode boot guard (<code>/lib/preinit/99_sys_failsafe_guard</code> on <code>ext4 / x86_64</code> rootfs images; standard SquashFS routers run preinit before overlay mount).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-settings-cold-boot-guard', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🎭 WAN MAC Address Privacy / Client OUI Spoofing (Web Cockpit / CLI 9 &rarr; 7):</strong> Replaces your factory router WAN MAC OUI (which reveals router hardware vendor prefixes) with a generic consumer laptop, phone, or Wi-Fi adapter OUI so hotel, captive portal, and ISP DPI systems identify your router as an ordinary consumer client device.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-wan-mac-mode', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🏠 Regional Domestic Services Direct Routing (Web Cockpit / CLI 9 &rarr; 7):</strong> Routes essential domestic banking, government, tax, utility, and messaging domains direct over local ISP WAN (Table 100 bypass in /tmp/dnsmasq.d/wgopilot_domestic.conf with 0 KB flash wear) so domestic apps work directly while foreign traffic stays encrypted.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-settings-domestic-bypass', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🥷 1-Click AmneziaWG Anti-DPI Packet Framing Preset:</strong> Configures anti-DPI junk-packet and header cloaking parameters (Jc, Jmin, Jmax, S1, S2, H1–H4) across your tunnel profiles (Off, Light Mobile Jc=3, Balanced Jc=5, Stealth Max Jc=8).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#sel-awg-preset', 'settings-card-stealth')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-advanced', '#adv-row-interface-ip')" title="Open card in place">
            🪟 Advanced VPN & Kernel Avionics
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-mtu', '')" title="Open card in place">
            🪟 Auto-MTU Path Prober
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-dns-race', '')" title="Open card in place">
            🪟 DNS Resolver Speed Race
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-vault', '')" title="Open card in place">
            🪟 Hardware Credential Vault
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Configuration Persistence:</strong> Stored in <code>/etc/wgopilot.conf</code> and mirrored into OpenWrt® UCI (<code>/etc/config/network</code>, <code>/etc/config/dhcp</code>, <code>/etc/config/firewall</code>).</li>
          <li><strong>Live Application:</strong> Saving MTU, Keepalive, or DNS applies immediately to the live interface and <code>dnsmasq</code> without dropping active LAN sessions.</li>
          <li><strong>CLI Equivalent:</strong> <code>wgopilot --mtu 1350</code>, <code>wgopilot --dns 1.1.1.1</code>, <code>wgopilot --standby-pin &lt;target&gt;</code>.</li>
        </ul>
      
      </div>
    </details>

    <div class="help-tier-box" style="border: 1.5px solid var(--status-coral); background: rgba(239, 68, 68, 0.08); margin-top: 14px;">
      <div class="help-tier-title" style="color: var(--status-coral);">⚠️ Critical Safety Warnings ("Don't Shoot Yourself in the Foot")</div>
      <div style="font-size: 12px; color: var(--text-main); line-height: 1.6;">
        <p style="margin: 0 0 6px 0;"><strong>Warning 1 (Verify Off-Device Capsule First — Step 4 Executes Regardless of Live Send Failure):</strong> While manual uninstall in Step 3 is automatically blocked if encryption, verification, download, or notification delivery fails, <strong>Step 4 (Secondary Privacy Login &amp; Physical Button Trigger) prioritizes immediate completion and executes clean removal even if the router is offline or the live 10-second notification push fails</strong>. Always verify you have downloaded <code>sys-gateway-diag.bin</code> and <code>gateway-restore-guide.txt</code> to your PC/phone or received them via push notifications BEFORE traveling or arming Step 4!</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 2 (Use Practice Box — NEVER Test on Real Login Screen While Armed):</strong> Never type your Secondary Privacy Password into the actual router login screen to test it! That immediately triggers a clean reset (best-effort file overwrite + flash-balloon pass)! Always use the <code>🧪 Practice Test Secondary Password</code> box in Step 4 of the Travel Capsule modal for safe simulation.</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 3 (Post-Reset Root Password):</strong> When triggered via the Web Cockpit or LuCI using your dedicated Secondary Privacy Password, <code>root</code>'s normal admin password remains <strong>unchanged</strong> so you keep SSH recovery access with your normal password. Only when optional <strong>SSH Privacy Login</strong> is armed is <code>root</code>'s SSH password changed to your armed SSH Privacy Password (so SSH in using that password or your SSH public key to run the 1-line restore command, and update your SSH password afterward).</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 4 (SSH Privacy Login &amp; Owner Key Access):</strong> When SSH Privacy Login (Secondary Privacy Password) is enabled, routine owner SSH administration should use an SSH Public Key (<code>/etc/dropbear/authorized_keys</code>) because public-key auth bypasses password checks and never triggers the secondary privacy password reset.</p>
        <p style="margin: 0 0 6px 0;"><strong>Warning 5 (Discreet Mode Hides Documentation):</strong> Enabling <code>🕵️ Discreet Mode</code> completely suppresses all <code>ℹ️ Help</code> buttons and <code>#/help</code> to protect you during border or device inspections. To view documentation again, navigate to <code>⚙️ Settings</code> and toggle Discreet Mode OFF.</p>
        <p style="margin: 0;"><strong>Warning 6 (Physical Button Debounce):</strong> The physical button emergency trigger requires 3 deliberate presses within a 5-second window to prevent accidental trips. If set to <code>clear_keys</code> or <code>duress_capsule</code>, ensure you have backed up your configuration capsule before testing.</p>
      </div>
    </div>
  `
  },
  'settings-advanced': {
    title: "Advanced VPN & Kernel Avionics (Card Help)",
    icon: "🔬",
    summary: "Fine-tune tunnel ports, fwmark, routing metrics, Post-Quantum PSK, Port 53 DNS Hijack, DoT/DoH & QUIC Shield, TTL Spoofing, and Stream Guard.",
    content: `
    <p>The <strong>Advanced VPN &amp; Kernel Avionics</strong> card exposes low-level Linux kernel, nftables, and protocol overrides for advanced network configurations and restrictive ISP environments.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Active Tunnel Interface & Assigned IP:</strong> Displays the live kernel tunnel device (e.g., wgopilot) and internal VPN interface IPv4 address, with a 1-click shortcut to change the interface name.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#adv-row-interface-ip', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Remote Endpoint UDP Port Override:</strong> Forces outbound connections to use a specific remote UDP port (e.g., 51820, 443, 53) when hotel/ISP networks throttle standard VPN ports.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-WG_ENDPOINT_PORT', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Local Tunnel Listen Port & Firewall Mark:</strong> Pins the router's local UDP listen port (WG_LISTEN_PORT) or packet fwmark (WG_FWMARK) for custom policy-based routing.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-WG_LISTEN_PORT', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Outbound Post-Quantum PresharedKey (PSK):</strong> Adds a 44-character symmetric PresharedKey to the handshake for post-quantum cryptographic resistance.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-WG_PRESHARED_KEY', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Mandatory Port 53 DNS Hijack & DoT/DoH/QUIC Shield:</strong> Intercepts hardcoded device DNS (such as smart TVs or streaming sticks) and optionally blocks TCP 853 (DoT) and UDP 443 (QUIC) to guarantee zero DNS leaks.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-DNS_HIJACK', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Outbound Packet TTL / HL Spoofing:</strong> Rewrites outbound IPv4 TTL / IPv6 Hop Limit (e.g., 64 or 65) in nftables mangle postrouting for cellular hotspot/5G tethering.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-TTL_SPOOF', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Active Stream Guard & Handshake Timeout:</strong> Prevents Autopilot from swapping servers while active video streaming or downloads exceed your throughput threshold (default 1500 kbps).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-STREAM_GUARD_KBPS', 'settings-advanced')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-card-network', '#set-INTERFACE')" title="Open card in place">
            🪟 Network, DNS, MTU &amp; Hardware Interface
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-workload', '')" title="Open card in place">
            🪟 VPN Workload Optimizer
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-mtu', '')" title="Open card in place">
            🪟 Auto-MTU Path Prober
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('leak-audit', '')" title="Open card in place">
            🪟 5-Vector Leak Audit
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>NFTables Mangle &amp; DSTNAT Rules:</strong> DNS Hijack injects a <code>dstnat</code> redirect on <code>br-lan</code> port 53 to the router's local <code>dnsmasq</code> listener; TTL Spoofing creates an <code>inet fw4</code> mangle postrouting rule setting <code>ip ttl set &lt;N&gt;</code>.</li>
          <li><strong>UCI Persistence:</strong> Every override is persisted in <code>/etc/wgopilot.conf</code> and survives tunnel restarts and router reboots.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'software-updates': {
    title: "Software Version & Update Mode (Card Help)",
    icon: "⬆️",
    summary: "Check for new WGOPilot™ releases, install updates with 1 click and automatic rollback protection, or toggle Automatic vs. Manual Updates.",
    content: `
    <p>The <strong>Software Version &amp; Update Mode</strong> card manages WGOPilot™ release updates on your router with transactional pre-update backups and automatic rollback if a network drop interrupts an install.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Automatic vs. Manual Updates Toggle:</strong> Choose whether WGOPilot™ installs new releases automatically in the background (Recommended) or notifies you for 1-click manual installation.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#software-updates', 'software-updates')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Check Now Button:</strong> Queries the official GitHub release feed over HTTPS to check if a newer version is available.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#software-updates', 'software-updates')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Install Update / Reinstall & Reload Button:</strong> Downloads the verified release tarball, backs up your current binaries, installs the update, restarts rpcd, and reloads the Web Cockpit.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#software-updates', 'software-updates')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🛰️ Resilient DoH GitHub &amp; Language Pack Fetching:</strong> When upstream UDP 53 DNS is filtered or unreliable, WGOPilot™ automatically resolves GitHub release API and raw asset endpoints via raw-IP HTTPS DNS-over-HTTPS (DoH) pinning (<code>curl --resolve</code>) directly to authoritative Cloudflare/Google DoH IPs.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#software-updates', 'software-updates')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('backup-main', '')" title="Open card in place">
            🪟 Configuration Backups
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-cron', '')" title="Open card in place">
            🪟 Scheduled Maintenance (Cron)
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Transactional Rollback Engine:</strong> Before modifying any file in <code>/usr/share/wgopilot</code> or <code>/www/wgopilot</code>, <code>helpers/update_manager.sh</code> snapshots the active installation in RAM (<code>/tmp/wgopilot_rollback_*.tar.gz</code>) and verifies flash space and TLS reachability.</li>
          <li><strong>CLI Equivalent:</strong> Run <code>wgopilot update</code> or <code>wgopilot --check-update</code> in SSH.</li>
          <li><strong>Raw-IP DoH Pinning:</strong> <code>helpers/update_manager.sh</code> and <code>helpers/i18n_manager.sh</code> invoke <code>resolve_via_doh</code> for <code>raw.githubusercontent.com</code> and <code>api.github.com</code>, bypassing ISP UDP 53 filtering/blocking to guarantee reliable updates and language pack downloads in restricted jurisdictions.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'settings-portforward': {
    title: "VPN Automated Port Forwarding (Card Help)",
    icon: "⚡",
    summary: "Automated NAT-PMP (Proton VPN®) and PIA® API port lease manager with automatic firewall DNAT redirection to any LAN server.",
    content: `
    <p>The <strong>VPN Automated Port Forwarding</strong> card negotiates an inbound public port with supported VPN providers (Proton VPN® NAT-PMP and Private Internet Access®) and forwards it to your chosen LAN device.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Port Forward Active / Disabled Toggle:</strong> Enables or stops the background port-forwarding lease daemon.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-toggle-portforward', 'settings-portforward')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Target LAN Device IP:</strong> Enter the local IPv4 address of your NAS, game server, or torrent client (e.g., 192.168.1.100), or leave blank for the router itself.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#pf-target-ip', 'settings-portforward')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>LAN Port (Optional):</strong> Override the internal destination port if your local service listens on a fixed port different from the leased public VPN port.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#pf-target-port', 'settings-portforward')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Save Target Button:</strong> Validates the IPv4/Port and immediately updates the router's DNAT port-forwarding rule.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-save-pf-target', 'settings-portforward')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-workload', '')" title="Open card in place">
            🪟 VPN Workload Optimizer (P2P Profile)
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-advanced', '')" title="Open card in place">
            🪟 Advanced VPN & Kernel Avionics
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Lease Renewal Daemon:</strong> <code>helpers/port_forward.sh</code> renews NAT-PMP leases every 45 seconds against gateway <code>10.2.0.1</code> (Proton) or maintains PIA® signature payloads, updating <code>/tmp/wgopilot_pf.state</code> and UCI <code>firewall.wgopilot_pf</code>.</li>
          <li><strong>CLI Equivalent:</strong> <code>wgopilot --pf-on</code>, <code>wgopilot --pf-off</code>, <code>wgopilot --pf-status</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'settings-aliases': {
    title: "Custom Destination Aliases (Card Help)",
    icon: "🏷️",
    summary: "Create memorable 1-word shortcuts (like home, work, hq, stream) for VPN cities and countries you fly to frequently.",
    content: `
    <p>The <strong>Custom Destination Aliases</strong> card lets you define your own short nicknames for favorite VPN cities—in addition to the 225+ built-in 3-letter IATA airport codes (like <code>CLT</code>, <code>MIA</code>, <code>LHR</code>, <code>NRT</code>).</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Custom Alias Input:</strong> Enter a 1-word shortcut (2–16 letters/numbers, e.g., home, work, hq, branch).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#alias-name', 'settings-aliases')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>City & Country Inputs:</strong> Specify the target city name (e.g., charlotte) and 2-letter ISO country code (e.g., US).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#alias-city', 'settings-aliases')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Add Alias / Remove Buttons:</strong> Saves the alias to /etc/wgopilot/aliases.conf so it immediately appears in Select Destination and works in CLI (wgopilot home).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-alias-add', 'settings-aliases')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-autopilot', '')" title="Open card in place">
            🪟 Autopilot & Warm Standby
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Built-In &amp; Custom Storage Format:</strong> Built-in IATA and city aliases are read from <code>/usr/share/wgopilot/helpers/aliases.txt</code> (with fallback to <code>/etc/wgopilot/aliases.txt</code>), while user-defined shortcuts are saved in <code>/etc/wgopilot/aliases.conf</code> as <code>alias|city|country</code> and preserved across firmware sysupgrades.</li>
          <li><strong>CLI Equivalent:</strong> <code>wgopilot -a list</code>, <code>wgopilot -a add home charlotte us</code>, <code>wgopilot -a del home</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'split-presets': {
    title: "1-Click App & Domain Presets (Card Help)",
    icon: "🌳",
    summary: "Select, customize, or add bypass groups, apps, and domains in the 3-Level App & Domain Tree over Direct ISP WAN.",
    content: `
    <p>The <strong>1-Click App &amp; Domain(s) Presets</strong> card organizes common VPN-sensitive apps and websites into a 3-level tree (Group &rarr; App/Service &rarr; Domains) with <strong>5 Default Groups</strong> and full customization inside the <strong>☑️ Manage App &amp; Domain Tree</strong> modal.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>5 Default Groups:</strong> Select or customize built-in bypass groups for <em>Streaming Services</em> (Netflix, Prime Video, Disney+, Hulu, Paramount+, Max, Peacock TV), <em>Free TV &amp; Live Streaming</em> (Tubi, Pluto TV, The Roku Channel, Plex TV), <em>Banking &amp; Financial</em>, <em>AI &amp; Cloud Platforms</em>, and <em>Gaming &amp; Consoles</em> (Steam, PlayStation Network, Xbox Live).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('split-tunnel', '#split-presets', 'split-presets')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>☑️ Manage App &amp; Domain Tree Modal:</strong> Opens the interactive 3-level tree picker so you can check or uncheck entire groups, individual apps, or specific domains, expand or collapse branches (<strong>▾ Expand All</strong> / <strong>▸ Collapse All</strong>), and add, rename, or delete entries (<strong>➕ Add App</strong>, <strong>✏️</strong>, <strong>🗑️</strong>).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('split-tunnel', '#split-presets', 'split-presets')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔎 Find &amp; Add App &amp; ➕ New Group:</strong> Inside the <strong>☑️ Manage App &amp; Domain Tree</strong> modal, enter any app or service name (e.g., <code>peacock</code>, <code>espn</code>, <code>spotify</code>) and click <strong>🔎 Find &amp; Add App</strong> to auto-discover its domains into a group, or click <strong>➕ New Group</strong> to create custom top-level groups.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('split-tunnel', '#split-presets', 'split-presets')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔄 Reset Defaults:</strong> Available both on the card header and inside the <strong>☑️ Manage App &amp; Domain Tree</strong> modal to restore the <strong>5 Default Groups</strong>, apps, and domains at any time.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('split-tunnel', '#split-presets', 'split-presets')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('split-domains', '#new-domain-input')" title="Open card in place">
            🪟 Custom Domain &amp; App Bypass
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('split-devices', '')" title="Open card in place">
            🪟 Connected LAN Device Bypass
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Tree, Preset &amp; App Catalog Storage:</strong> Bypass tree groups and apps are stored in <code>/etc/wgopilot/bypass_tree.json</code> (alongside <code>/etc/wgopilot/bypass_presets.conf</code>), and learned app domain mappings are persisted in <code>/etc/wgopilot/app_catalog.conf</code>.</li>
          <li><strong>Dynamic NFTSet Population:</strong> Clicking a preset appends its domains to <code>/etc/wgopilot_domains.conf</code> and configures <code>dnsmasq</code> <code>nftset=/domain/4#inet#fw4#wan_bypass_v4</code> so every resolved A record is dynamically routed via Table 100.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'server-profile-cfg': {
    title: "Remote Client Profile & Routing Policy (Card Help)",
    icon: "⚙️",
    summary: "Configure whether remote phones/laptops tunnel all traffic or LAN-only, set client DNS, configure 7-provider dual-stack DDNS, and manage WireGuard® + OpenVPN® Travel Server profiles.",
    content: `
    <p>The <strong>Remote Client Profile &amp; Routing Policy</strong> card controls how your Phones, Laptops, and Site-to-Site routers connect into your home/office Inbound Server (WireGuard® <code>wgserver</code> and optional OpenVPN® Travel Server <code>ovpn_server</code>).</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Client Routing Policy (AllowedIPs):</strong> Choose Full Internet + LAN (0.0.0.0/0) to protect remote devices on public Wi-Fi, or Home/Office LAN Split-Tunnel Only to access NAS/cameras without routing internet traffic.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('server-mode', '#srv-select-routing', 'server-profile-cfg')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Client DNS, Public Endpoint &amp; 7-Provider Dual-Stack DDNS:</strong> Set client DNS, override the public endpoint (or auto-detect across 6 WAN/IPv6 topologies via physical WAN <code>--interface</code> with bracketed <code>[IPv6]:Port</code> support), and configure built-in DDNS (<code>duckdns</code>, <code>noip</code>, <code>dynu</code>, <code>cloudflare</code>, <code>freedns</code>, <code>custom_url</code>, <code>openwrt_ddns</code>).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('server-mode', '#srv-input-dns', 'server-profile-cfg')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>UDP Port &amp; Keepalive + 4-Door Travel Server:</strong> Configure WireGuard® UDP port (default 51821) and NAT keepalive (25s fiber/cable or 15s CGNAT/5G), toggle the simultaneous OpenVPN® Travel Server (Door 3 Stealth TCP <code>:443</code> + Door 4 Fast UDP <code>:1194</code>), or use the Inbound Server Hangar card to rename client peers cleanly in place via <strong>⚙️ Manage ▾ &rarr; ✏️ Rename</strong> and click <strong>🩺 Verify All 4 Travel Doors</strong>.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('server-mode', '#srv-input-port', 'server-profile-cfg')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Save Server Settings Button:</strong> Applies changes and automatically regenerates existing client .conf profiles so QR codes stay in sync.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('server-mode', '#btn-save-server-cfg', 'server-profile-cfg')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('server-remote-guard', '')" title="Open card in place">
            🪟 Remote Management Guard (Away Mode)
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('notif-engine', '')" title="Open card in place">
            🪟 Push & Email Alerts
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Zero-Exposure Key Security &amp; Mirrored Client Configs:</strong> Server and client Curve25519 keys are stored in <code>/etc/wgopilot/server/</code> (<code>0600</code>) and masked in UI summaries; generated client <code>.conf</code> profiles for phones/laptops dialing in are mirrored in <code>/etc/wgopilot/wg_config/custom/inbound_server/</code> (strictly separated from outbound BYO VPN client profiles in <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code>).</li>
          <li><strong>CLI Equivalent:</strong> <code>wgopilot server status|start|stop|add|qr</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-support-debug': {
    title: "Pre-Support System Self-Analyzer & Flight Recorder (Card Help)",
    icon: "🩺",
    summary: "Run the 12-Point Automated System Doctor to fix common issues in 1 click, or record a 100% redacted support trace.",
    content: `
    <p>The <strong>12-Point Pre-Support System Self-Analyzer &amp; Support Flight Recorder</strong> diagnoses your router's kernel, keys, WAN, MTU, DNS, firewall, and RAM in seconds—and provides 1-click Auto-Fix buttons before you ever need to contact support.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Run 12-Point Self-Analyzer &amp; Auto-Doctor (Immediate Support Report):</strong> Audits all 12 critical router subsystems with live <strong>Connection Stability Counters</strong> (<code>Tunnel Drops</code>, <code>Handshake Timeouts</code>, <code>DNS Lookup Errors</code>—featuring an expandable <strong>syslog excerpt drawer</strong> over the last 500 syslog lines whenever any counter is <code>&gt; 0</code>), inline <strong>ISP WAN vs. VPN Bottleneck Analyzer</strong> &amp; <strong>VPN vs. WAN Domain Checker</strong> cards right on <code>#/diagnostics</code>, 100% in-place Card Popup / Auto-Fix coverage, and drift detection for LAN Subnet Migration and Missing Interfaces, and immediately generates/refreshes <code>/tmp/wgopilot_support_report.txt</code>—embedding all 12 check results, what Auto-Doctor fixed (including the technical explanation of <em>why</em> it was fixed and post-fix verification), and what was not fixed (along with your chosen skip reason). For static configuration or connection issues, this report already contains everything Support needs!
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#btn-run-self-analyzer', 'diag-support-debug')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Unlock &amp; Start Debug Trace (<code>WGO-XXXX-XXXX</code> — Only for Reproducible Issues):</strong> Entering the one-time <code>WGO-XXXX-XXXX</code> code to start the Debug Trace is <strong>only useful for issues that can be actively recreated on demand</strong>. While active, it launches a RAM-only live backend anomaly sentinel (<code>/tmp/wgopilot_debug_backend.log</code>) that watches for lock contention, <code>rpcd</code>/<code>ucode</code>/<code>nftables</code>/OOM errors, Kill Switch/DNS gaps, and routing anomalies while you reproduce the problem, then merges into <strong>Section 6B</strong> of <code>/tmp/wgopilot_support_report.txt</code> and deletes itself from <code>/tmp</code> when you click Close Report.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#support-debug-code-input', 'diag-support-debug')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-vault', '')" title="Open card in place">
            🪟 Hardware Credential Vault
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-mtu', '')" title="Open card in place">
            🪟 Auto-MTU Path Prober
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-autopilot', '')" title="Open card in place">
            🪟 Autopilot & Warm Standby
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Immediate Self-Analyzer Report:</strong> Running the 12-Point Self-Analyzer &amp; Auto-Doctor immediately writes <code>/tmp/wgopilot_support_report.txt</code> with all 12 check statuses, Auto-Doctor remediation rationales + post-fix verification results, and user skip reasons for any unapplied fixes.</li>
          <li><strong>Support Flight Recorder Report Structure (<code>D-E01</code>):</strong> Includes <strong>Section 2B</strong> (Shadow Config, Hardware Vault, and Profile Tree health), <strong>Section 5B</strong> (Live <code>nftables</code> <code>fw4</code> chains, sets, and MSS clamp rules), <strong>Section 5C</strong> (<code>dnsmasq</code> resolver wiring, WAN leak guards, and custom bypass domains), <strong>Section 5D</strong> (<code>wgserver</code> inbound gateway and <code>tun_ovpn</code> dual-protocol status), and a cryptographic <strong>Report Integrity SHA-256</strong> verification footer.</li>
          <li><strong>RAM-Only Live Backend Anomaly Sentinel (<code>/tmp/wgopilot_debug_backend.log</code>):</strong> When Debug Trace is unlocked via <code>WGO-XXXX-XXXX</code> (needed only for reproducible issues), a lightweight background sentinel runs strictly in <code>/tmp</code> (RAM <code>tmpfs</code>, zero flash wear) monitoring lock contention, <code>rpcd</code>/<code>ucode</code>/<code>nftables</code>/OOM errors, Kill Switch/DNS gaps, and routing anomalies. Closing the trace merges this log into <strong>Section 6B</strong> of <code>/tmp/wgopilot_support_report.txt</code> and removes <code>/tmp/wgopilot_debug_backend.log</code>.</li>
          <li><strong>RAM Safety Guard &amp; Zero-Leak Sanitizer:</strong> Refuses to start debug trace recording if free <code>/tmp</code> RAM is below 8 MB, caps trace logs at 512 KB, and strips all 44-character base64 keys, access tokens, webhooks, passwords, and MAC addresses before writing <code>/tmp/wgopilot_support_report.txt</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-healthcard': {
    title: "Zero-Exposure Validated Flight Data Card (Card Help)",
    icon: "🩺",
    summary: "Zero-exposure validation summary confirming your WireGuard® keys, Vault status, and provider credentials are valid without exposing secret characters, MAC addresses, or public IPs.",
    content: `
    <p>The <strong>Zero-Exposure Validated Flight Data Card</strong> gives you a shareable, zero-exposure status summary verifying your active VPN provider adapter, Hardware Vault key integrity, and peer public key status without ever revealing secret characters, MAC addresses, or public IPs.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Generate / Refresh Flight Data Card Button:</strong> Re-polls live provider adapter health, Vault key verification, and tunnel interface counters.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#diag-healthcard', 'diag-healthcard')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-vault', '')" title="Open card in place">
            🪟 Hardware Credential Vault
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('diag-support-debug', '')" title="Open card in place">
            🪟 12-Point Pre-Support Doctor
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Adapter Verification:</strong> Checks <code>/etc/wgopilot/vault/</code> key integrity, provider server cache freshness in <code>/etc/wgopilot/cache/</code>, and live kernel <code>wg show</code> peer telemetry.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-checklist': {
    title: "OpenWrt® UCI & Firewall Inspector (Card Help)",
    icon: "🔍",
    summary: "Verifies live OpenWrt® UCI network stanzas, fw4 VPN zone rules, TCP MSS clamping, and PBR routing table 100.",
    content: `
    <p>The <strong>OpenWrt® UCI &amp; Firewall Inspector</strong> checks that every underlying router configuration file matches WGOPilot™'s security standards.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>UCI & Firewall Check Rows:</strong> Displays live PASS/WARN status for network interface stanzas, firewall zones, MSS clamping, and DNS forwarders.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#diag-checklist', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-advanced', '')" title="Open card in place">
            🪟 Advanced VPN & Kernel Avionics
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Audited Subsystems:</strong> Inspects <code>uci show network</code>, <code>uci show firewall</code>, <code>uci show dhcp</code>, and <code>ip rule show</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-usage': {
    title: "Bandwidth Accounting & Latency Trend (Card Help)",
    icon: "📈",
    summary: "RAM-only daily and monthly encrypted tunnel data transfer counters plus rolling latency trend telemetry.",
    content: `
    <p>The <strong>Bandwidth Accounting &amp; Latency Trend</strong> card tracks how much data has flowed through your encrypted tunnel today and this month, alongside a rolling latency chart.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Reset Counters Button:</strong> Clears the RAM-only bandwidth usage accumulators after confirmation.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#btn-reset-usage', 'diag-usage')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('speedtest-main', '')" title="Open card in place">
            🪟 Speedometer Benchmark
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-workload', '')" title="Open card in place">
            🪟 VPN Workload Optimizer
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Zero Flash Wear:</strong> Usage snapshots are maintained in <code>/tmp/wgopilot_usage/</code> (RAM tmpfs) derived from kernel <code>/sys/class/net/&lt;iface&gt;/statistics/</code> byte counters.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-compliance': {
    title: "Enterprise Security & Compliance Report (Card Help)",
    icon: "🛡️",
    summary: "10-control automated security posture audit with downloadable compliance attestation report.",
    content: `
    <p>The <strong>Enterprise Security &amp; Compliance Report</strong> evaluates your router against 10 cryptographic, firewall, DNS, and access-control benchmarks and assigns an overall security grade.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Download Report (.txt) Button:</strong> Exports a formatted, timestamped plain-text compliance report for auditing or documentation.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#diag-compliance', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-advanced', '')" title="Open card in place">
            🪟 Advanced VPN & Kernel Avionics
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-vault', '')" title="Open card in place">
            🪟 Hardware Credential Vault
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('leak-audit', '')" title="Open card in place">
            🪟 5-Vector Leak Audit
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>10 Evaluated Controls:</strong> (1) Kernel Crypto Engine, (2) Curve25519 Key Integrity, (3) Cabin Seal Kill Switch, (4) IPv6 Leak Prevention, (5) Firewall Zone Isolation, (6) DNS Leak Shield, (7) Secret &amp; Vault Permissions (<code>0600</code>), (8) Autopilot &amp; DDNS Monitor, (9) Warm Standby Readiness, and (10) Enterprise Syslog Audit Trail.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'diag-prometheus': {
    title: "Prometheus® & Home Assistant™ Telemetry (Card Help)",
    icon: "📊",
    summary: "100% local, on-demand OpenMetrics text output — nothing is transmitted or exposed in the background unless you manually copy or poll it on your own LAN.",
    content: `
    <p>The <strong>Prometheus® &amp; Home Assistant™ Telemetry</strong> card formats your router's live VPN health counters into standard OpenMetrics text <strong>strictly on demand on your local router</strong>. <strong>Zero data is ever sent to any external server or background service automatically.</strong></p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔒 100% Local &amp; On-Demand Only:</strong> No background daemon or open network port is running. Metrics are generated only when you view this card or run <code>wgopilot metrics</code> yourself on your home LAN.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#diag-prometheus', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Copy Metrics Button:</strong> Copies the local OpenMetrics text snapshot to your clipboard if you want to paste or test it with your own self-hosted Home Assistant™ or Grafana® dashboard.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#diag-prometheus', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('notif-engine', '')" title="Open card in place">
            🪟 Push & Email Alerts
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('diag-usage', '')" title="Open card in place">
            🪟 Bandwidth Accounting
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Metrics Exposed:</strong> <code>wgopilot_tunnel_up</code>, <code>wgopilot_latency_ms</code>, <code>wgopilot_handshake_age_seconds</code>, <code>wgopilot_rx_bytes_total</code>, <code>wgopilot_tx_bytes_total</code>, and <code>wgopilot_cpu_load_percent</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'maint-autopilot': {
    title: "Autopilot & Warm Standby (Card Help)",
    icon: "✈️",
    summary: "Manage the self-healing Autopilot monitor, Autopilot Check Schedule, Last Autopilot Event log, congestion threshold, smart loss/RTT failover, and mode-aware Warm Standby failover gate.",
    content: `
    <p>The <strong>Autopilot &amp; Warm Standby</strong> card is the unified canonical home for tunnel health monitoring, congestion protection, and sub-second failover. Accessible directly in <strong>Maintenance Hangar (<code>#/maintenance</code>)</strong> or via an in-place Card Popup from Settings.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Autopilot Enable / Disable Toggle:</strong> Arms or pauses the background Autopilot cron prober.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-maint-autopilot', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Autopilot Check Schedule:</strong> Choose the probe frequency (5m [Default], 10m, 15m, or Disabled in Web; 2m, 5m, 10m, 15m, or 30m in CLI). Probes run in RAM (<code>/tmp</code>) with zero flash memory wear.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#maint-autopilot-sched', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Max Server Load (%):</strong> Sets the congestion ceiling (default 80%). Autopilot proactively migrates to a lower-load server if the active server exceeds this threshold.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#maint-input-load-thr', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>📉 Smart Packet-Loss, Dual-ASN Probe, 2-Strike Check &amp; Same-City Pool Refresh:</strong> Automatically triggers failover to your Warm Standby gate when ISP or hotel network throttling causes packet loss (default <code>40%</code>; <code>15%</code> in Streaming) or ping latency spikes (default <code>450ms</code>; <code>250ms</code> in Streaming). Verifies packet loss using an <strong>independent dual-ASN ICMP probe (<code>8.8.8.8</code> / <code>9.9.9.9</code>)</strong> and <strong>2-strike confirmation (5s retry)</strong>, and in <em>Provider Pool</em> mode tries a <strong>Same-City Provider Pool Refresh</strong> (~2–3s) for a fresh backend IP before swapping to a Standby city. Set to 0 to disable.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#maint-input-max-loss', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🕒 Time-of-Day Flight Schedule (<code>TOD_ROTATION_SCHEDULE</code>):</strong> Automatically rotate your VPN city or destination on a daily clock schedule (e.g. <code>08:00=charlotte,22:00=atlanta</code>, or <code>off</code>). Autopilot checks scheduled waypoints and switches destinations smoothly without dropping Cabin Seal.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#set-TOD_ROTATION_SCHEDULE', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🩺 15m Router System Health Monitor (<code>SYSTEM_HEALTH</code>):</strong> Every 15 minutes, Autopilot verifies that core router daemons (<code>rpcd</code>, <code>uhttpd</code>, <code>dnsmasq</code>) are running—automatically restarting any stopped daemon—and alerts via <code>SYSTEM_HEALTH</code> (6h cooldown) if <code>/overlay</code> or <code>/tmp</code> storage reaches <code>&ge; 90%</code>.
      </div>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔄 30m Stealth TCP :443 WireGuard® UDP Failback Probe:</strong> When running on OpenVPN® Stealth TCP <code>:443</code> fallback (<code>STEALTH_FALLBACK_ACTIVE=1</code>), Autopilot probes the primary WireGuard® UDP endpoint every 30 minutes and automatically fails back to high-speed WireGuard® as soon as UDP connectivity recovers.
      </div>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Mode-Aware Warm Standby Selector (<code>STANDBY_GATE</code>):</strong>
        <ul style="margin: 4px 0 0 16px; padding: 0;">
          <li><em>Auto-Follow (Default, Recommended):</em> Automatically selects the closest alternate regional city pool domain (<em>Provider Pool</em> mode) or benchmarks the 2nd-fastest standalone individual server (<em>Fastest Server</em> mode).</li>
          <li><em>Provider Pool Mode:</em> Allows pinning one of the Top 5 closest alternate regional city pool domains (e.g. <code>atlanta.us.wg.nordhold.net</code>), where the provider dynamically assigns the backend pool node.</li>
          <li><em>Fastest Server Mode:</em> Allows pinning a specific standalone individual server from the active city's or alternate top cities' public server list (unrelated to city pools).</li>
          <li><em>Static Config Mode:</em> Allows pinning a specific uploaded backup <code>.conf</code> profile from <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code> (<code>conf:&lt;filename&gt;.conf</code>).</li>
          <li><em>City Pool DDNS Re-Bind (<code>*.wg.nordhold.net</code>):</em> On cold-boot or DNS rotation of a regional pool domain, Autopilot refreshes the city pool catalog and pairs the resolved pool IPv4 with its exact matching Curve25519 <code>PublicKey</code> (never re-binding without a verified key; deferring to Warm Standby if unavailable).</li>
          <li><em>Unpinning (Auto-Follow):</em> Clears any pinned gate, immediately re-arms Auto-Follow standby in the background (with a fast 5-second non-blocking timeout so RPC/UI never hangs), and restores <code>STANDBY_MODE="auto"</code>.</li>
        </ul>
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#maint-standby-pin-input', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Custom <code>.conf</code> Dual-Unreachable Safety Net &amp; Auto-Retry:</strong> When using uploaded <code>.conf</code> profiles with a pinned standby <code>.conf</code>, Autopilot checks health every 5 minutes. If active fails, it swaps to standby. If <em>both</em> are unreachable, it keeps Cabin Seal (Kill Switch) locked (in <code>STRICT</code> mode), keeps the interface up to continue auto-retrying every 5 minutes, logs <code>CONF_DUAL_DOWN</code> to <code>/tmp/vpn_autopilot.log</code> and syslog, and sends rate-limited alerts. Once either profile recovers, it restores the tunnel, logs <code>CONF_RESTORED</code>, and sends a "VPN Tunnel Restored" notification.
      </div>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Last Autopilot Event, Test Instant Swap &amp; Refresh Standby:</strong> Click <strong>Last Autopilot Event</strong> to open the Autopilot Flight Recorder log, execute a sub-second in-kernel peer swap (&lt; 1s) to test failover readiness, or refresh the pre-staged standby server.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-standby-swap', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core Settings & Tuning
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-cron', '')" title="Open card in place">
            🪟 Scheduled Maintenance (Cron)
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('notif-engine', '')" title="Open card in place">
            🪟 Push &amp; Email Alerts
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>3-Stage Self-Healing, 15m System Health &amp; 30m Failback:</strong> <code>helpers/autopilot.sh</code> checks ICMP reachability across multiple anycast targets, verifies handshake age, executes sub-second Warm Standby swaps, probes WireGuard® UDP every 30m during Stealth TCP <code>:443</code> fallback, evaluates <code>TOD_ROTATION_SCHEDULE</code>, and runs the 15-minute <code>SYSTEM_HEALTH</code> daemon &amp; storage monitor (<code>/overlay</code> / <code>/tmp</code> <code>&ge; 90%</code>).</li>
          <li><strong>Config Keys &amp; CLI Equivalent:</strong> Keys: <code>AUTOPILOT_ENABLED</code>, <code>LOAD_THRESHOLD</code>, <code>MAX_LOSS_PCT</code>, <code>MAX_RTT_MS</code>, <code>TOD_ROTATION_SCHEDULE</code>, <code>STANDBY_GATE</code> in <code>/etc/wgopilot.conf</code>. CLI: <code>wgopilot autopilot on|off|status|log</code>, <code>wgopilot --standby-swap</code>, <code>wgopilot standby [pin|unpin|swap|status]</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'maint-firewall': {
    title: "Firewall & Kill-Switch Audit (Card Help)",
    icon: "🧱",
    summary: "Inspects the OpenWrt® VPN firewall zone, LAN-to-VPN forwarding, and Cabin Seal Kill Switch with 1-click patch/rebuild.",
    content: `
    <p>The <strong>Firewall &amp; Kill-Switch Audit</strong> card verifies that OpenWrt®'s <code>fw4</code> firewall has a valid VPN zone, masquerading, MSS clamping, and strict Cabin Seal leak protection.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Kill Switch Status Button:</strong> Shows whether Cabin Seal is STRICT (Leaks Blocked) or OFF, and lets you toggle it with 1 click.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-fw-ks', 'maint-firewall')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Patch Missing Rules Button:</strong> Non-destructively adds any missing VPN firewall zone or forwarding rules without interrupting active traffic.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-fw-patch', 'maint-firewall')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Rebuild Strict Zone Button:</strong> Cleanly reconstructs the entire VPN firewall zone and re-arms strict Cabin Seal protection.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-fw-rebuild', 'maint-firewall')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('settings-core', '')" title="Open card in place">
            🪟 Core WGOPilot™ Settings
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('leak-audit', '')" title="Open card in place">
            🪟 5-Vector Leak Audit
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Firewall Architecture:</strong> Manages UCI <code>firewall.vpn</code> zone (<code>input=REJECT</code>, <code>output=ACCEPT</code>, <code>forward=REJECT</code>, <code>masq=1</code>, <code>mtu_fix=1</code>) and <code>firewall.lan_vpn</code> forwarding stanza.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'maint-cron': {
    title: "Scheduled Maintenance (Cron) & Cache Sync (Card Help)",
    icon: "⏰",
    summary: "Configure background schedules for Autopilot, Server Cache Builder, and Airport City Database Sync, or run a manual sync right now.",
    content: `
    <p>The <strong>Scheduled Maintenance (Cron)</strong> card controls how often your router checks tunnel health and refreshes server and airport city lists in the background—and lets you trigger an immediate refresh any time.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Autopilot Check Schedule:</strong> Set how often Autopilot checks tunnel health (Every 5m, 10m, 15m, or Disabled).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#maint-autopilot-sched', 'maint-autopilot')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Server Cache Builder Schedule:</strong> Set how often WGOPilot™ refreshes provider server lists and load percentages in the background (Daily 03:00, Every 12h, or Disabled).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#select-cron-buildcache', 'maint-cron')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Airport City Database Sync Schedule:</strong> Set how often WGOPilot™ updates its 225+ IATA airport city mapping database in the background (Monthly 1st 04:00, Weekly Sun 04:00, or Disabled).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#select-cron-syncairports', 'maint-cron')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>RAM Bandwidth &amp; Ping Accounting Schedule:</strong> Set how often <code>usage_tracker.sh --sample</code> records VPN download/upload byte counters (WireGuard® &amp; OpenVPN®) and a 1-packet ping heartbeat into <code>/tmp/wgopilot_usage/daily.db</code> in RAM (Every 5m, Every 15m, Every 1m, or Disabled — zero flash wear).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#select-cron-usagetracker', 'maint-cron')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🔄 Rebuild Cache Now &amp; ✈️ Sync Airport DB Now Buttons:</strong> Click either button in the card header to immediately download fresh server lists or update the IATA airport city database right now (without waiting for the scheduled time).
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-rebuild-cache', 'maint-cron')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>

    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>🧳 Periodic Encrypted Capsule Auto-Sync (Secondary Login Armed):</strong> <em>(Note: This option appears in the Scheduled Maintenance card ONLY when Secondary Privacy Login is Armed.)</em> Automatically re-packages and transmits an updated <code>sys-gateway-diag.bin</code> travel capsule across your notification channels at scheduled intervals (Every 6h, Every 12h, Daily 03:30, Weekly Sun 03:30, or Manual / On-Arm Only [off]) so your off-router backup delta is never out of date if triggered.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#select-cron-capsulesync, #maint-cron', 'maint-cron')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>

    <div class="help-tier-box">
      <div class="help-tier-title">📖 Guide to Cron Schedules (What <code>*/5 * * * *</code> Means)</div>
      <div style="font-size: 12px; color: var(--text-muted); line-height: 1.55;">
        Linux and OpenWrt® routers use a 5-part time code (<code>Minute Hour Day-of-Month Month Day-of-Week</code>) where <code>*</code> means <em>"every"</em> and <code>*/N</code> means <em>"every N units"</em>:
        <ul style="margin: 6px 0 0 0; padding-left: 18px;">
          <li><code>*/5 * * * *</code> — <strong>Every 5 minutes</strong>, every hour, every day (used by Autopilot).</li>
          <li><code>*/10 * * * *</code> / <code>*/15 * * * *</code> — <strong>Every 10 minutes</strong> or <strong>Every 15 minutes</strong>.</li>
          <li><code>0 3 * * *</code> — At <strong>minute 0 of hour 3 (3:00 AM) every day</strong> (used by Server Cache Builder).</li>
          <li><code>0 */12 * * *</code> — At minute 0 <strong>every 12 hours</strong> (midnight and noon).</li>
          <li><code>0 4 1 * *</code> — At <strong>4:00 AM on the 1st day of every month</strong> (used by Airport City Database Sync).</li>
          <li><code>0 4 * * 0</code> — At <strong>4:00 AM every Sunday</strong> (weekday <code>0</code> = Sunday).</li>
        </ul>
      </div>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('maint-autopilot', '')" title="Open card in place">
            🪟 Autopilot & Warm Standby
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('software-updates', '')" title="Open card in place">
            🪟 Software Version & Updates
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Crontab Management:</strong> Updates <code>/etc/crontabs/root</code> and reloads BusyBox <code>crond</code> via <code>/etc/init.d/cron reload</code>.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'maint-repair': {
    title: "Self-Healing Repair Wizard & Network Restart (Card Help)",
    icon: "🔧",
    summary: "Audits and automatically repairs kernel modules, UCI network stanzas, firewall zones, PBR routing rules, DNS, cron jobs, and runs Crash-Safe Power-Loss & State Recovery (wgopilot --recover).",
    content: `
    <p>The <strong>Self-Healing Repair Wizard</strong> (<code>wgopilot --repair</code>) performs a complete end-to-end health audit, restores damaged configurations, and runs the <strong>Crash-Safe Power-Loss &amp; State Recovery</strong> engine.</p>
    <div class="help-tier-box">
      <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
      <ul class="help-control-list">
        
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Run Self-Healing Repair Wizard Button:</strong> Executes all repair stages, verifies shadow configurations, clears stale lockfiles, validates Hardware Vault backups, and displays a step-by-step PASS/FIXED report right inside the card.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-run-repair-wizard', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
    <li class="help-control-item">
      <div class="help-control-item-text">
        <strong>Restart Network & VPN Tunnel Button:</strong> Cleanly restarts the router network daemon and re-establishes your VPN tunnel when a full stack bounce is needed.
      </div>
      <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('maintenance', '#btn-restart-network', '')" title="Center &amp; gently highlight this control">🎯 Locate</button>
    </li>
  
      </ul>
    </div>
    
    <div class="help-tier-box">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 8px;">
        Open related configuration cards right where you are without losing your place:
      </div>
      <div class="help-connected-pills">
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('diag-support-debug', '')" title="Open card in place">
            🪟 12-Point Pre-Support Doctor
          </button>
        
          <button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('backup-main', '')" title="Open card in place">
            🪟 Configuration Backups
          </button>
        
      </div>
    </div>
  
    <details class="help-tech-details">
      <summary>🛠️ Technical Description &amp; CLI Reference</summary>
      <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
        
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Crash-Safe Power-Loss &amp; State Recovery (<code>wgopilot --recover</code>):</strong> Automatically clears wedged locks older than 180 seconds via lock TTL monitor, restores damaged configurations from verified shadow copies (<code>/etc/wgopilot/.shadow_good/*.good</code>), audits the write-ahead transaction journal (<code>/etc/wgopilot/.tx_journal</code>), verifies the Hardware Vault mirror (<code>/etc/wgopilot/vault/.backup/</code>), and performs automatic <code>CONFIG_SCHEMA_VERSION=2</code> migration.</li>
          <li><strong>Enterprise Appliance Resilience (<code>E-01</code>–<code>E-06</code>):</strong>
            <ul>
              <li><strong>Post-Outage Clock Sync:</strong> Automatically falls back to HTTP <code>Date:</code> header clock synchronization over TLS when ISP modems boot slowly and NTP is delayed or blocked, preventing WireGuard® <code>TAI64N</code> timestamp handshake rejections.</li>
              <li><strong>WAN DHCP Route Re-Pinning:</strong> Listens for netifd <code>ACTION=update</code> DHCP renewal events to re-pin live VPN endpoint routes and Table 100 default routes without dropping the tunnel.</li>
              <li><strong>Flash Headroom Auto-Prune (<code>ensure_flash_headroom</code>):</strong> Automatically monitors <code>/overlay</code> flash storage and cleans old temporary caches before writes occur to prevent out-of-space conditions.</li>
              <li><strong>Proactive Resource Health Notice:</strong> Alerts in the Cockpit HUD whenever Flash or RAM utilization reaches or exceeds <code>85%</code>.</li>
            </ul>
          </li>
          <li><strong>CLI Equivalent:</strong> Run <code>wgopilot --repair</code> or <code>wgopilot --recover [--json]</code> in SSH at any time to invoke non-destructive self-healing.</li>
        </ul>
      
      </div>
    </details>
  `
  },
  'remote-guard': {
    title: "Remote Management Guard (Away Mode & Mesh Access)",
    icon: "🛫",
    badge: "Anti-Lockout & Mesh",
    summary: "Anti-lockout travel monitor and zero-port remote router access via Tailscale® or ZeroTier® even when Strict Cabin Seal (Kill Switch) is active.",
    content: `
      <h4>Overview &amp; Key Controls</h4>
      <p>The <strong>Remote Management Guard (Away Mode)</strong> in <strong>Inbound Server (Hangar)</strong> protects your remote management access to your router while traveling:</p>
      <ul>
        <li><strong>🛫 Remote Access Without Running <code>wgserver</code> (Tailscale® &amp; ZeroTier®):</strong> Even if you do NOT host an Inbound VPN Server (WireGuard® <code>wgserver</code>)—or if your ISP uses CGNAT, 5G, or Starlink®—you can still securely reach your router's Web Cockpit and SSH remotely while <strong>Strict Cabin Seal (Kill Switch)</strong> is active by enabling <strong>Tailscale® (<code>tailscale0</code>) or ZeroTier® (<code>zt+</code>)</strong> under Remote Management Guard.</li>
        <li><strong>🔒 Zero Open WAN Ports vs. Unsafe Raw Port Exposure:</strong> Mesh interfaces (<code>tailscale0</code> / <code>zt+</code>) authenticate peers end-to-end with zero open WAN ports and are explicitly exempted from Kill Switch lockdowns. By contrast, exposing raw SSH (<code>:22</code>) or Web (<code>:80/:443</code>) ports directly on the public WAN is unsafe and exposes your router to automated internet scanning and brute-force attacks.</li>
        <li><strong>🔄 Anti-Lockout Heartbeat &amp; Fallback UDP Port:</strong> When <code>wgserver</code> is enabled, Remote Management Guard verifies WAN reachability every 5 minutes, opens an optional UDP fallback port (default <code>:443</code>), and requests UPnP pinholes on Double-NAT links.</li>
        <li><strong>🛡️ Away Mode Remote Change Confirmation Guard &amp; Safety Interlocks:</strong> Whenever Away Mode (<code>REMOTE_GUARD_ENABLED=1</code>) is armed, any Web Cockpit or CLI action that could interrupt your active VPN or remote session—such as disconnecting/switching the VPN, changing Kill Switch, restarting the network, changing MTU/ports/interfaces, stopping <code>wgserver</code>, or restoring a backup—automatically prompts you with a clear <strong>Proceed / Cancel</strong> warning before applying the change. In addition, 5 built-in footgun guards protect against deleting an active/standby <code>.conf</code>, restoring a snapshot over a live tunnel, disabling Cabin Seal while VPN is active, applying extreme MTU values, or setting a custom interface name that collides with router system interfaces (<code>lan</code>, <code>wan</code>, <code>br-lan</code>, <code>wgserver</code>).</li>
      </ul>
      <details class="help-tech-details" style="margin-top: 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px;">
        <summary style="font-weight: 700; color: var(--accent-cyan); cursor: pointer; user-select: none;">🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="margin-top: 10px; font-size: 12.5px; line-height: 1.6; color: var(--text-muted);">
          <p><strong>Kill Switch Exemption Mechanics:</strong> Preserves routing table <code>52</code> for Tailscale® (<code>tailscale0</code>) and interfaces for ZeroTier® (<code>zt+</code>) across outbound VPN restarts and Strict Cabin Seal firewall transitions so management sessions never drop.</p>
        </div>
      </details>
    `
  },
  'server-remote-guard': {
    title: "Remote Management Guard (Away Mode) & Mesh (Card Help)",
    icon: "🛫",
    summary: "Ensure uninterrupted remote router access while Strict Cabin Seal (Kill Switch) is active using Tailscale®, ZeroTier®, or Dual-Protocol Inbound Server (WireGuard® + OpenVPN®).",
    content: `
      <p>The <strong>Remote Management Guard (Away Mode)</strong> card keeps your router reachable when you are away from home—even when <strong>Strict Cabin Seal (Kill Switch)</strong> is active.</p>
      <ul>
        <li><strong>Works With or Without <code>wgserver</code>:</strong> Users who do not run <code>wgserver</code> can enable <strong>Tailscale® (<code>tailscale0</code>) or ZeroTier® (<code>zt+</code>)</strong> under Remote Management Guard for encrypted, zero-open-WAN-port management that bypasses Kill Switch lockdowns safely—avoiding the security risks of exposing raw SSH or Web ports directly on the public WAN.</li>
        <li><strong>6-Topology WAN/IPv6 Probe &amp; 7-Provider Dual-Stack DDNS:</strong> Automatically probes true public IPv4/IPv6 strictly over physical WAN (<code>--interface</code>) with <code>[IPv6]:Port</code> formatting, and updates 7 DDNS providers (<code>duckdns</code>, <code>noip</code>, <code>dynu</code>, <code>cloudflare</code>, <code>freedns</code>, <code>custom_url</code>, <code>openwrt_ddns</code>) if your ISP rotates IPs.</li>
        <li><strong>Away Mode &amp; Travel Self-Lockout Guard:</strong> While Away Mode is armed, disruptive changes prompt a Proceed / Cancel confirmation. When administering the router through an active inbound travel peer, <strong>Travel Self-Lockout Guard</strong> prevents pausing, deleting, or isolating your live session.</li>
      </ul>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>REMOTE_GUARD_ENABLED</code>, <code>SERVER_FALLBACK_PORT</code>, <code>SERVER_MESH_MODE</code>, <code>DDNS_PROVIDER</code>, <code>DDNS_DOMAIN</code> in <code>/etc/wgopilot.conf</code>; live NAT posture cache in <code>/tmp/wgopilot_remote_guard.state</code>; Tailscale® table <code>52</code> &amp; <code>zt+</code> preserved across firewall transitions.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot server --test-doors</code>, <code>wgopilot --double-hop on|off</code>, <code>wgopilot --isolate-lan on|off</code>, or <code>wgopilot set REMOTE_GUARD_ENABLED 1</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'settings-report-cleanup': {
    title: "Diagnostic Reports & Temp File Cleanup (/tmp RAM)",
    icon: "🧹",
    badge: "RAM Hygiene",
    summary: "Configure automatic retention cleanup (1d, 3d, 7d [Default], 14d, 30d, 60d, 90d, or manual) or clear generated /tmp support reports and trace logs in 1 click.",
    content: `
      <p>The <strong>Diagnostic Reports &amp; Temp File Cleanup (<code>/tmp</code> RAM)</strong> card keeps your router's volatile RAM (<code>tmpfs</code>) clean by automatically pruning old support reports and debug trace files or letting you clean them up on demand in 1 click.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Auto-Cleanup Retention Schedule (<code>REPORT_CLEANUP_DAYS</code>):</strong> Choose how many days generated support reports and temporary trace logs are kept in <code>/tmp</code> before Autopilot automatically deletes them (1d, 3d, 7d [Default], 14d, 30d, 60d, 90d, or manual).
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-REPORT_CLEANUP_DAYS', 'settings-report-cleanup')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Clean Up Reports Now Button:</strong> Immediately removes generated diagnostic reports (<code>/tmp/wgopilot_support_report.txt</code>), temporary debug trace logs, and stale cache temp files from RAM to free memory.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#btn-cleanup-reports-now', 'settings-report-cleanup')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Persistent Setting:</strong> Stored as <code>REPORT_CLEANUP_DAYS</code> in <code>/etc/wgopilot.conf</code> (default <code>7d</code>) and enforced by <code>autopilot.sh</code> and <code>diagnostics.sh --cleanup-reports</code>.</li>
            <li><strong>CLI Equivalent:</strong> Run <code>wgopilot set REPORT_CLEANUP_DAYS 7d</code> or <code>/usr/share/wgopilot/helpers/diagnostics.sh --cleanup-reports</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'leak-audit': {
    title: "5-Vector Security & Leak Audit (Card Help)",
    icon: "🛡️",
    summary: "5-vector automated leak test verifying Public Exit IP, DNS Resolver, IPv6 Leak Block, Strict Cabin Seal (Kill Switch), and System Integrity Drift.",
    content: `
      <p>The <strong>Security &amp; Leak Audit</strong> card runs a 5-vector automated audit verifying that your LAN traffic is 100% sealed inside the encrypted VPN tunnel while router control-plane recovery (Table 100) and authorized Remote Management Guard interfaces (<code>tailscale0</code> / <code>zt+</code> / <code>wgserver</code>) operate safely without opening LAN-to-WAN leaks.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Run 5-Vector Security Audit Button:</strong> Tests VPN Exit IP (IPv4) &amp; ISP / WAN IP, DNS Resolver Leak Protection, IPv6 Shield, Strict Cabin Seal (Kill Switch), and UPnP / System Integrity.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('leak-test', '#btn-run-leaktest', 'leak-audit-card')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>5-Vector Audit Engine:</strong> <code>helpers/leak_test.sh</code> verifies external IPv4 exit vs. physical WAN IP, Akamai® DNS resolver identity, IPv6 egress block (including <code>wgopilot_v6_out_guard</code> on transition WANs), Cabin Seal firewall state, and UPnP/daemon conflicts.</li>
            <li><strong>Config Keys &amp; Paths:</strong> <code>KILLSWITCH</code>, <code>IPV6_MODE</code>, <code>DNS_MODE</code>, <code>DNS_HIJACK</code>, <code>BLOCK_DOT_DOH</code> in <code>/etc/wgopilot.conf</code> and <code>/etc/config/firewall</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot --leak-test</code>, <code>wgopilot --conflicts</code>, and <code>wgopilot drift</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'bottleneck-analyzer': {
    title: "ISP WAN vs. VPN Bottleneck Analyzer (Card Help)",
    icon: "🔬",
    summary: "Compares direct physical ISP WAN speed against encrypted VPN tunnel throughput to pinpoint whether slowdowns come from your ISP, VPN server, or router CPU.",
    content: `
      <p>The <strong>ISP WAN vs. VPN Bottleneck Analyzer</strong> renders inline directly on <strong>Diagnostics &amp; Recorder (<code>#/diagnostics</code>)</strong> (and on <strong>Speedometer <code>#/speedtest</code></strong>), measuring your raw physical ISP link alongside your encrypted VPN tunnel and router CPU utilization to tell you whether a speed drop is caused by your ISP, the remote VPN server, or router CPU encryption limits.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Run WAN vs. VPN Comparison Button:</strong> Benchmarks physical WAN throughput (via Table 100) vs. VPN tunnel throughput and calculates your VPN Retention Ratio (%).
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('speedtest', '#btn-run-bottleneck', 'speedtest-bottleneck')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
    `
  },
  'mtu-prober': {
    title: "Auto-MTU & Double-NAT Path Prober (Card Help)",
    icon: "📏",
    summary: "Binary-searches the largest unfragmented DF packet size across your ISP and VPN tunnel and applies the optimal MTU in 1 click.",
    content: `
      <p>The <strong>Auto-MTU &amp; Double-NAT Path Prober</strong> sends Don't-Fragment (DF) probes across your physical WAN and encrypted VPN tunnel to discover the exact packet ceiling that avoids fragmentation and stalls on PPPoE, fiber, 5G/LTE, or hotel Wi-Fi.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Probe Optimal MTU Button:</strong> Discovers your exact WAN and VPN Path MTU and lets you apply the recommended value in 1 click.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('diagnostics', '#btn-probe-path-mtu', 'diag-mtu')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Path MTU Binary Search:</strong> Probes DF-flagged ICMP packets across physical WAN and active tunnel (<code>1280–1500</code> bytes) and deducts WireGuard® IPv4/IPv6 encapsulation overhead.</li>
            <li><strong>Config Keys &amp; Paths:</strong> <code>MTU</code> (default <code>1350</code>) and <code>MTU_FIX</code> (<code>1</code> for TCP MSS clamping) in <code>/etc/wgopilot.conf</code> and <code>/etc/config/network</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot mtu auto</code> or <code>wgopilot mtu &lt;1280-1500&gt;</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'dns-race': {
    title: "Customizable DNS Resolver Speed Race (Card Help)",
    icon: "⚡",
    summary: "Benchmarks live DNS lookup latency across your VPN DNS, Cloudflare®, Quad9®, Google®, and custom resolvers, and applies the fastest winner in 1 click.",
    content: `
      <p>The <strong>Customizable DNS Resolver Speed Race</strong> tests real-time domain resolution latency across built-in and custom DNS resolvers through your active tunnel so you can switch to the fastest resolver with 1 click.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Run DNS Speed Race Button:</strong> Benchmarks every listed DNS resolver and highlights the fastest responder.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '[onclick*=&quot;settings-dns-race&quot;]', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Tunnel-Bound Resolver Race:</strong> Queries each upstream resolver through the active tunnel and writes the selected resolver to <code>/tmp/resolv.conf.d/resolv.conf.wgopilot</code> for <code>dnsmasq</code>.</li>
            <li><strong>Config Keys &amp; Paths:</strong> <code>DNS_MODE</code>, <code>CUSTOM_DNS</code>, and <code>DNS_CUSTOM_LIST</code> in <code>/etc/wgopilot.conf</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot dns fastest</code>, <code>wgopilot dns race</code>, or <code>wgopilot dns &lt;ip|provider|cloudflare|quad9|adguard&gt;</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'workload-optimizer': {
    title: "VPN Workload Optimizer & Flight Profile Advisor (Card Help)",
    icon: "🎯",
    summary: "Tunes Linux kernel socket buffers, conntrack timeouts, Packet Steering, and tunnel policy for 4K Streaming, Gaming & VoIP, P2P, Maximum Privacy, and Whole-Home—synced bidirectionally with Cockpit Flight Mode Presets.",
    content: `
      <p>The <strong>VPN Workload Optimizer &amp; Flight Profile Advisor</strong> inspects your router's CPU cores, RAM, and live tunnel/UCI settings across 5 use cases, staying bidirectionally synchronized with the 5 Cockpit 1-Click Flight Mode Presets (<code>FLIGHT_PRESET</code>: <code>streaming</code>, <code>gaming</code>, <code>p2p</code>, <code>privacy</code>, <code>wholehome</code>; <code>standard</code> aliases <code>wholehome</code>) with RAM-scaled kernel buffer tuning.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ 5 Workload Profiles &amp; Pool Stability</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>🎬 4K UHD Media &amp; IPTV (<code>streaming</code>) &amp; 🏠 Whole-Home (<code>wholehome</code>):</strong> <strong><code>pool (Regional Pool)</code></strong> is <strong>🟢 OPTIMAL</strong> on pool-capable providers (<code>NordVPN®</code> <code>*.wg.nordhold.net</code>, <code>Surfshark®</code> <code>*.prod.surfshark.com</code> in <code>standard</code> group). WGOPilot™ resolves the pool domain at connect time, pairs the gateway IP with its exact matching Curve25519 <code>PublicKey</code>, and locks OpenWrt® onto that unchanging IP for the entire session (zero mid-movie shifts), guarded by <strong>Active Stream Guard (1500 KB/s / 12 Mbps)</strong> and Warm Standby. <code>wholehome</code> audits the 5 core stability pillars (HA Gate Mode, Cabin Seal &amp; IPv6 Block, 4 MB Kernel Buffers, Multi-Core RPS/XPS, and 1350 MTU &amp; MSS Clamping) without forcibly injecting domain bypass lists.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '[onclick*=&quot;settings-workload&quot;]', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>🎮 Gaming &amp; VoIP (<code>gaming</code>), 🧲 P2P (<code>p2p</code>) &amp; 🛡️ Maximum Privacy (<code>privacy</code>):</strong> Gaming applies <code>15s</code> keepalive, <code>50%</code> max load cap, and RPS/XPS; P2P expands <code>nf_conntrack_max</code> and locks Cabin Seal + IPv6 block; Privacy enforces Cabin Seal, IPv6 block, and Encrypted Tunnel DNS (accepting Provider DNS, Router RAM DNS Shield <code>DNS_SHIELD_MODE</code>, or any custom privacy DNS like Quad9®, AdGuard®, Cloudflare® Security, Mullvad®, NextDNS®, or Control D™). Official profile values (<code>15s</code>/<code>25s</code> Keepalive, <code>50%</code>/<code>80%</code> Load, <code>15%</code>/<code>40%</code> Loss, <code>250ms</code>/<code>450ms</code> RTT) show as <strong>🟢 Recommended</strong> in the Input Border Key (<code>[=]</code> in CLI).
            </div>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Kernel Tuning &amp; Bidirectional Sync:</strong> <code>helpers/optimizer.sh</code> persists socket buffers (<code>4 MB</code> on &ge;256 MB RAM; <code>1 MB</code> on &lt;256 MB RAM), <code>nf_conntrack_max</code>, and RPS/XPS packet steering to <code>/etc/sysctl.d/99-wgopilot-tuning.conf</code>, synced with <code>WORKLOAD_PROFILE</code> and <code>FLIGHT_PRESET</code> in <code>/etc/wgopilot.conf</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot optimize --audit</code>, <code>wgopilot optimize --apply [streaming|gaming|p2p|privacy|wholehome]</code>, or <code>wgopilot optimize --reset</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'qs-provider-wizard': {
    title: "3-Step Provider, Key & First-Flight Wizard (Card Help)",
    icon: "🧭",
    summary: "Guided 3-step onboarding wizard for provider selection, AES-256 Hardware Vault key entry, and first encrypted flight.",
    content: `
      <p>The <strong>3-Step Provider, Key &amp; First-Flight Wizard</strong> guides you through selecting a provider—<strong>NordVPN®</strong> (Access Token or WireGuard® Private Key), <strong>Surfshark®</strong> (WireGuard® Private Key), <strong>Mullvad®</strong> (16-digit Account Number or WireGuard® Private Key), and <strong>PIA®</strong> (Account Login <code>username:password</code> or WireGuard® Private Key) are <strong>100% automated</strong> for WireGuard® (zero <code>.conf</code> or <code>.ovpn</code> files needed), while <strong>Proton VPN®</strong> uses a <strong>hybrid model</strong> (browsing live countries, cities, and server loads via API; WireGuard® uses portal-downloaded <code>.conf</code> profiles due to SRP-6a/2FA keygen; OpenVPN® uses automated Vault credentials + <code>.ovpn</code> profiles)—or uploading any custom WireGuard® <code>.conf</code> / OpenVPN® <code>.ovpn</code> profile, encrypting your credentials in the Hardware Vault, and verifying your first connection. On <strong>GL.iNet®</strong> routers, <code>#/setup</code> also surfaces a <strong>1-click GL.iNet® WireGuard® Key Importer &amp; Stock VPN Disable</strong> plus conflict checks (<code>gl_dns</code>, <code>tor</code>, <code>gl_ipv6</code>).</p>
      <div class="help-tier-box">
        <div class="help-tier-title">📋 Express vs. Custom SSH Install &amp; Installation Receipt</div>
        <p style="margin: 0; font-size: 12.5px; line-height: 1.55;">When installing via <code>sh install.sh</code> (or 1-line <code>bootstrap.sh</code>), choose <strong>1) ⚡ Express Install (Default)</strong> for 1-click provisioning or <strong>2) ⚙️ Custom Interactive Install</strong>. Setup automatically snapshots your pre-install router configs in <code>/etc/wgopilot/backups/pre_install_&lt;timestamp&gt;/</code> and saves a complete audit receipt to <code>/etc/wgopilot/INSTALL_RECEIPT.txt</code> and <strong>📝 Pilot's Logbook</strong> (topic <code>install-receipt</code>).</p>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>PROVIDER</code>, <code>GATE_SELECT</code>, <code>SERVER_GROUP</code> in <code>/etc/wgopilot.conf</code>; encrypted keys in <code>/etc/wgopilot/vault/</code> (<code>0600</code>); install receipt in <code>/etc/wgopilot/INSTALL_RECEIPT.txt</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot --setup</code>, <code>wgopilot -fw</code>, or CLI <code>4 -&gt; P</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'cockpit-flight-deck': {
    title: "Active Flight Deck & Quick Controls (Card Help)",
    icon: "✈️",
    summary: "Top-level Flight Deck container housing Active Gateway Details, Cabin Seal & Flight Controls, and Connected LAN Clients.",
    content: `
      <p>The <strong>Active Flight Deck &amp; Quick Controls</strong> section brings together your live VPN gateway status, 1-click destination switcher, Cabin Seal (Kill Switch), Autopilot, Captive Portal Assist, and connected LAN device bypass controls in one unified view.</p>
    `
  },
  'configs-list': {
    title: "Installed Tunnel Profiles on Router (Card Help)",
    icon: "📋",
    summary: "Connect, inspect/edit in the Vault-protected editor, arm as Warm Standby, export, or delete installed .conf and .ovpn profiles.",
    content: `
      <p>The <strong>Installed Tunnel Profiles on Router</strong> card lists all WireGuard® (<code>.conf</code>) and OpenVPN® (<code>.ovpn</code>) profiles stored in <code>/etc/wgopilot/wg_config/</code> and lets you connect, arm Warm Standby failover, or edit configurations with keys protected in the Hardware Vault.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Static Config Mode Standby &amp; Dual-Down Safety Net</div>
        <ul style="margin: 4px 0 0 16px; padding: 0; font-size: 13px; line-height: 1.6;">
          <li><strong>Mode-Aware Standby Pinning:</strong> Click <strong>📌 Pin Standby</strong> on any uploaded <code>.conf</code> file to designate it as your Warm Standby failover profile (<code>conf:&lt;name&gt;.conf</code>).</li>
          <li><strong>Dual-Unreachable Safety Net:</strong> If active fails, Autopilot automatically swaps to your standby <code>.conf</code>. If both are unreachable, Cabin Seal stays locked (in <code>STRICT</code> mode), the interface remains up to continue retrying every 5 minutes, and rate-limited <code>CONF_DUAL_DOWN</code> / <code>CONF_RESTORED</code> recovery alerts keep you informed.</li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Profile &amp; Vault Paths:</strong> Outbound profiles reside in <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code> (or provider directories), standby profiles in <code>/etc/wgopilot/wg_config/standby/</code>, and extracted keys in <code>/etc/wgopilot/vault/</code> via <code>VAULT_MANAGED:&lt;id&gt;</code> pointers.</li>
            <li><strong>Config Keys &amp; CLI Equivalent:</strong> <code>GATE_SELECT</code>, <code>STANDBY_GATE</code>, <code>STEALTH_FALLBACK_ACTIVE</code> in <code>/etc/wgopilot.conf</code>. CLI: <code>wgopilot configs</code>, <code>wgopilot ovpn [status|up|down|tcp|udp]</code>, or Option <code>3</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'configs-dropzone': {
    title: "Multi-File Configuration Dropzone (Card Help)",
    icon: "📤",
    summary: "Drag and drop one or more WireGuard® (.conf), OpenVPN® (.ovpn), or .zip profile bundles to import and automatically encrypt private keys in the Hardware Vault.",
    content: `
      <p>The <strong>Multi-File Configuration Dropzone</strong> lets you import single or batch <code>.conf</code> and <code>.ovpn</code> files from any VPN provider or corporate gateway. All embedded private keys and preshared keys are automatically validated and encrypted inside the AES-256-CBC Hardware Vault.</p>
    `
  },
  'maint-standby': {
    title: "Warm Standby (Instant Failover) (Card Help)",
    icon: "⚡",
    summary: "Pre-stages a secondary backup WireGuard® peer or static .conf failover profile in kernel memory for sub-second failover (< 1s) with zero handshake delay.",
    content: `
      <p>The <strong>Warm Standby (Instant Failover)</strong> card displays your pre-staged secondary WireGuard® peer (or static <code>.conf</code> backup profile) and lets you test an instant sub-second swap, refresh the standby candidate, or select a mode-aware standby target.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">🛟 Guided Connection Recovery</div>
        <p style="margin: 0 0 6px 0; font-size: 13px; line-height: 1.6;">When a connection fails to handshake or lacks credentials, WGOPilot™ automatically opens the Guided Connection Recovery Modal, offering 5 in-place Card Popups and recovery actions: <em>Retry Connection</em>, <em>Open Warm Standby &amp; Failover</em>, <em>Check Hardware Vault Keys</em>, <em>Restricted Wi-Fi / Port 443 Mode</em>, and <em>Network, MTU &amp; DNS Tuning</em>.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Mode-Aware Standby Selector</div>
        <ul style="margin: 4px 0 0 16px; padding: 0; font-size: 13px; line-height: 1.6;">
          <li><strong>Auto-Follow (Default, Recommended):</strong> Automatically pairs with the closest alternate regional city pool domain (in <em>Provider Pool</em> mode) or benchmarks the 2nd-fastest standalone individual server (in <em>Fastest Server</em> mode).</li>
          <li><strong>Provider Pool Mode:</strong> Allows pinning one of the Top 5 closest alternate regional city pool domains.</li>
          <li><strong>Fastest Server Mode:</strong> Allows pinning a specific standalone individual server in the active city or alternate top cities (unrelated to city pools).</li>
          <li><strong>Static Config Mode:</strong> Allows pinning a specific uploaded backup <code>.conf</code> profile from <code>/etc/wgopilot/wg_config/custom/outbound_vpn/</code> (<code>conf:&lt;filename&gt;.conf</code>).</li>
          <li><strong>Non-Blocking Unpinning:</strong> Clearing any pinned gate immediately re-arms Auto-Follow standby in the background (with a fast 5-second non-blocking timeout so RPC/UI never hangs) and restores <code>STANDBY_MODE="auto"</code>.</li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>In-Kernel Peer Staging:</strong> <code>helpers/standby_manager.sh</code> pre-stages standby peers in <code>/etc/wgopilot/wg_config/standby/</code> and <code>/tmp/wgopilot_standby.conf</code> for sub-second <code>wg set</code> endpoint swaps without tearing down the interface.</li>
            <li><strong>Config Keys &amp; CLI Equivalent:</strong> <code>STANDBY_MODE</code>, <code>STANDBY_GATE</code>, <code>STANDBY_PIN</code> in <code>/etc/wgopilot.conf</code>. CLI: <code>wgopilot standby [status|pin|unpin|swap|refresh]</code> or <code>wgopilot --standby-swap</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'settings-card-network': {
    title: "Network, DNS, MTU & Hardware Interface (Card Help)",
    icon: "🌐",
    summary: "Configure Tunnel MTU, TCP MSS clamping, Tunnel DNS resolver, IPv6 leak policy, 15s/25s Persistent Keepalive, WAN tethering/uplink, Captive Portal Assist, Workload Optimizer, and router status LED.",
    content: `
      <p>The <strong>Network, DNS, MTU &amp; Hardware Interface</strong> card groups all packet-level network, DNS, WAN uplink, and hardware controls for your VPN tunnel.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Tunnel MTU &amp; TCP Frame MSS Clamping:</strong> Sets the maximum packet size (default 1350) and clamps TCP MSS (1310B) so large streams and pages never stall.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-MTU', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Persistent Keepalive (<code>25s</code> Broadband / <code>15s</code> CGNAT):</strong> Sends periodic UDP heartbeats (<code>25s</code> standard for fiber/cable; <code>15s</code> recommended for 5G cellular, Starlink®, or CGNAT) to keep NAT pinholes open.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-KEEPALIVE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Tunnel DNS Resolver:</strong> Switch between VPN Provider DNS or Custom IPv4 DNS resolvers (Cloudflare®, Quad9®, AdGuard®, NextDNS®).
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-DNS_MODE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Hardware Status LED &amp; <code>💡 Blink LED (3s)</code> Test:</strong> Assign any named chassis LED to show live tunnel/failover states, automatically filtering out generic unnamed <code>led</code> pwm-leds devices, and click <strong>💡 Blink LED (3s)</strong> to visually confirm the exact physical LED before saving.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-LED_DEVICE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>IPv6 Policy &amp; Transition-WAN Guard (<code>wgopilot_v6_out_guard</code>):</strong> Block IPv6 completely to prevent dual-stack leaks, or enable NAT66 Dual-Stack Tunneling. On DS-Lite, MAP-E, 464XLAT, or lw4o6 carrier transition WANs, <code>wgopilot_v6_out_guard</code> preserves essential IPv4-in-IPv6 encapsulation, NAT64 prefixes, active VPN endpoint IPv6, DHCPv6, and ICMPv6 Neighbor Discovery while rejecting all other IPv6 egress.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#set-IPV6_MODE', 'settings-card-network')" title="Center &amp; gently highlight this control">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>MTU</code>, <code>MTU_FIX</code>, <code>KEEPALIVE</code>, <code>DNS_MODE</code>, <code>CUSTOM_DNS</code>, <code>IPV6_MODE</code>, <code>WAN_UPLINK</code>, <code>LED_DEVICE</code> in <code>/etc/wgopilot.conf</code>; UCI interface settings in <code>/etc/config/network</code>; tunnel DNS in <code>/tmp/resolv.conf.d/resolv.conf.wgopilot</code>; transition-WAN guard rule <code>wgopilot_v6_out_guard</code> in <code>helpers/lib/firewall_and_ipv6.sh</code>.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot mtu [auto|&lt;val&gt;]</code>, <code>wgopilot dns [fastest|&lt;ip&gt;]</code>, <code>wgopilot --wan-uplink [status|scan|&lt;iface&gt;]</code> (<code>--uplink</code>), <code>wgopilot --captive-portal start [mins]</code> (<code>--captive</code>), <code>wgopilot rotate [target]</code>, <code>wgopilot set &lt;KEY&gt; &lt;VAL&gt;</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'settings-card-shield': {
    title: "Threat Shield, RAM Budget & Daily Flight Schedule (Card Help)",
    icon: "🛡️",
    summary: "Zero-flash RAM malware/ad/family DNS filtering, router memory safety ceiling, and automated daily VPN schedule windows (plus per-device Bedtime Pause in Split-Tunneling).",
    content: `
      <p>The <strong>Threat Shield, RAM Budget &amp; Daily Flight Schedule</strong> card protects every device on your router from ads, trackers, and phishing/malware domains in volatile RAM (0 KB flash wear), enforces a safe router memory ceiling, and manages daily VPN flight schedule windows. (For per-device <strong>Bedtime Pause</strong> curfews, see <code>Split-Tunneling &rarr; Connected LAN Devices</code> or CLI <code>5 -&gt; 1 -&gt; B</code>.)</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Threat Shield, RAM Ceiling &amp; Schedule Controls:</strong> Configure RAM-Only Malware/Ad/Family DNS Shield, Max Router RAM Usage Ceiling (<code>MAX_RAM_PCT</code>), and Daily VPN Flight Schedule windows.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#settings-card-shield', 'settings-card-shield')" title="Center &amp; gently highlight this card">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>DNS_SHIELD_MODE</code>, <code>MAX_RAM_PCT</code>, <code>FLIGHT_SCHEDULE</code> in <code>/etc/wgopilot.conf</code>; volatile RAM blocklists written strictly to <code>/tmp/dnsmasq.d/</code> (zero flash erase cycles).</li>
            <li><strong>CLI Equivalent:</strong> Threat Shield is configured in Web Cockpit or CLI <code>9 &rarr; 1</code> (no standalone <code>--dns-shield</code> flag); CLI: <code>wgopilot set MAX_RAM_PCT 75</code>, or <code>wgopilot set FLIGHT_SCHEDULE &lt;window&gt;</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'settings-card-stealth': {
    title: "Travel, Privacy Standby & Anti-DPI Suite (Card Help)",
    icon: "🕵️",
    summary: "Encrypted System Snapshot Capsule, Secondary Privacy Login, Physical 3-Press Button, Stealth Anti-DPI Presets, Discreet Mode, Domestic Direct Bypass, and WAN MAC Privacy.",
    content: `
      <p>The <strong>Travel, Privacy Standby &amp; Anti-DPI Suite</strong> card provides specialized tools for restrictive networks, anti-DPI packet framing, encrypted system snapshot capsules, secondary privacy logins, and discreet UI operation.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Travel Capsule, Privacy Standby &amp; Anti-DPI Controls:</strong> Configure Encrypted System Capsule, Secondary Privacy Login, Physical Button Trigger, Cold-Boot Guard, Stealth Anti-DPI Preset, AmneziaWG Framing, Domestic Direct Bypass, and WAN MAC Privacy.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#settings-card-stealth', 'settings-card-stealth')" title="Center &amp; gently highlight this card">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>STEALTH_MODE</code>, <code>AWG_PRESET</code>, <code>DISCREET_MODE</code>, <code>BUTTON_TRIGGER</code>, <code>WAN_MAC_ORIG</code> in <code>/etc/wgopilot.conf</code>; volatile domestic bypass sets in <code>/tmp/dnsmasq.d/wgopilot_domestic.conf</code>; hashed secondary auth in <code>/etc/wgopilot/vault/duress_hashes.dat</code> (<code>0600</code>).</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot --stealth &lt;on|off|status&gt;</code>, <code>wgopilot --awg-preset &lt;mode&gt;</code> (<code>--awg</code>), <code>wgopilot --cold-boot-guard &lt;mode|confirm|status&gt;</code>, <code>wgopilot --clear-browser-cache</code>; enter <code>--pilot</code> inside the interactive Cover Mode prompt to unlock the Pilot menu (Domestic Bypass &amp; WAN MAC Privacy are Web Cockpit / CLI <code>9 &rarr; 7</code> only).</li>
          </ul>
        </div>
      </details>
    `
  },
  'settings-card-appearance': {
    title: "Cockpit Theme, Language & Onboarding Wizard (Card Help)",
    icon: "🎨",
    summary: "Customize Web Cockpit color themes, switch among 20 languages (built-in English + 19 downloadable regional & RTL packs, including Hebrew 🇮🇱 עברית), set 12-Hour vs. 24-Hour time display format, or re-run the 3-step onboarding setup wizard.",
    content: `
      <p>The <strong>Cockpit Theme, Language &amp; Onboarding Wizard</strong> card lets you tailor the Web Cockpit's visual theme, time display format (12-Hour AM/PM vs. 24-Hour Military), and language pack or launch the 3-Step Provider Setup Wizard.</p>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Theme, Time Format, Language &amp; Site Label Controls:</strong> Customize color palette, choose 12-Hour AM/PM or 24-Hour Military time display, switch UI language, or set your Router Site Label.
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('settings', '#settings-card-appearance', 'settings-card-appearance')" title="Center &amp; gently highlight this card">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Config Keys &amp; Paths:</strong> <code>SITE_LABEL</code>, <code>TIME_FORMAT</code> (<code>12h</code>/<code>24h</code>), <code>UI_THEME</code>, <code>UI_LANG</code> in <code>/etc/wgopilot.conf</code>; single active on-demand i18n language pack at <code>/etc/wgopilot/i18n_active.json</code> (and bundled packs in <code>/usr/share/wgopilot/i18n/</code>; 0 KB flash for English).</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot set SITE_LABEL "Office-HQ"</code>, <code>wgopilot set TIME_FORMAT 12h</code>, or <code>wgopilot --setup</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'split-interfaces': {
    title: "Network Interface & Wi-Fi Bypass (Card Help)",
    icon: "📶",
    summary: "Bypass an entire Guest Wi-Fi SSID, IoT VLAN, or physical LAN port directly over physical ISP WAN (Policy Routing Table 100).",
    content: `
      <p>The <strong>Network Interface &amp; Wi-Fi Bypass</strong> card lets you route an entire secondary network interface, Guest Wi-Fi SSID, or IoT VLAN directly to your ISP WAN while your primary LAN remains protected inside the VPN tunnel:</p>
      <ul>
        <li><strong>Guest Wi-Fi:</strong> Give visitors direct internet without consuming your VPN bandwidth or device connection limits.</li>
        <li><strong>Smart Home / IoT VLAN:</strong> Keep smart plugs, thermostats, and cameras on native WAN to prevent cloud service disconnects.</li>
        <li><strong>Separate Home vs. Work:</strong> Dedicate one Wi-Fi network for encrypted browsing and another for direct work traffic.</li>
      </ul>
      <div class="help-tier-box">
        <div class="help-tier-title">✈️ Controls &amp; Items on This Card</div>
        <ul class="help-control-list">
          <li class="help-control-item">
            <div class="help-control-item-text">
              <strong>Interface / Wi-Fi Direct WAN Toggle:</strong> Click <strong>🌐 Bypass VPN</strong> on any secondary bridge, VLAN, or wireless interface to route all devices on that network directly through your ISP WAN. (Note: per-device <code>vpn_only</code> and <code>block</code> policies in Device Split-Tunneling still enforce IPv6 MAC-source drop rules.)
            </div>
            <button type="button" class="help-locate-btn" onclick="window.locateFromHelp('split-tunnel', '#split-interfaces', 'split-interfaces')" title="Center &amp; gently highlight this card">🎯 Locate</button>
          </li>
        </ul>
      </div>
      <details class="help-tech-details">
        <summary>🛠️ Technical Description &amp; CLI Reference</summary>
        <div style="padding: 12px 14px; font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
          <ul style="margin: 0; padding-left: 18px;">
            <li><strong>Interface Policy Routing &amp; DNS Isolation:</strong> When an interface (e.g. <code>guest</code> / <code>br-guest</code>) is bypassed, <code>helpers/split_tunnel.sh</code> persists it to <code>/etc/wgopilot_links.conf</code>, adds <code>ip rule add iif &lt;device&gt; lookup 100 priority 85</code>, and directs DNS queries from that interface to ISP WAN DNS instead of the VPN tunnel resolver.</li>
            <li><strong>CLI Equivalent:</strong> <code>wgopilot split</code> (Option <code>5 -&gt; 5</code>) or <code>/usr/share/wgopilot/helpers/split_tunnel.sh</code>.</li>
          </ul>
        </div>
      </details>
    `
  },
  'speedtest-regional': {
    title: "Multi-Server Regional Latency Benchmark (Card Help)",
    icon: "🌍",
    summary: "Pings multiple regional VPN gateways in parallel to rank the lowest-latency entry points from your current ISP location.",
    content: `
      <p>The <strong>Multi-Server Regional Latency Benchmark</strong> runs a read-only live ping comparison table across your active VPN server, armed Warm Standby, saved <code>.conf</code> profiles, and regional gateways so you can identify the lowest-latency entry points from your current ISP location.</p>
    `
  },
  'notif-matrix': {
    title: "Aviation Event Notification Matrix (Card Help)",
    icon: "📡",
    summary: "Reference matrix of all automated router and tunnel events that trigger Two-Tier push, SMTP email, webhook, and Peer Broadcast notifications.",
    content: `
      <p>The <strong>Aviation Event Notification Matrix</strong> summarizes WGOPilot™'s Two-Tier Notification Architecture across all 5 external delivery channels (<code>ntfy.sh™</code>, <code>Discord®</code>, <code>Telegram®</code>, <code>Webhook</code>, and <code>SMTP Email</code>) plus the independent <strong>👥 Server-User / Peer Broadcast</strong> channel:</p>
      <ul>
        <li><strong>Tier 1 (External Push / SMTP Email + In-App HUD Banner):</strong> Dispatched for unplanned failovers (<code>STANDBY_SWAP</code>, <code>FAILOVER_GATE</code>, <code>FAILOVER_FAIL</code>, <code>CONF_DUAL_DOWN</code>, <code>CONF_RESTORED</code>), protocol fallbacks (<code>STEALTH_FALLBACK</code>, <code>OVPN_RESTARTED</code>, <code>OVPN_FAILOVER</code>, <code>OVPN_EXHAUSTED</code>), WAN link recovery (<code>WAN_OUTAGE</code>), Monthly Data Cap 80%/100% thresholds (<code>DATA_CAP</code>), Port Forward lease expiry/changes (<code>PORT_FORWARD</code>), Cold Boot Dead-Man Guard (<code>BOOT_GUARD</code>), Away Mode WAN IP / NAT drift (<code>REMOTE_GUARD</code>), 15m Router System Health Monitor daemon auto-restarts (<code>rpcd</code>, <code>uhttpd</code>, <code>dnsmasq</code>) &amp; <code>/overlay</code> / <code>/tmp</code> <code>&ge; 90%</code> storage warnings (<code>SYSTEM_HEALTH</code>, 6h cooldown), Private Key rotation &amp; provider PublicKey updates (<code>KEY_ROTATED</code>, <code>PUBKEY_STALE</code>), Software Updates, and optional Inbound Server road-warrior peer connections (<code>PEER_CONNECTED</code> controlled by <code>NOTIFY_PEER_CONNECT</code>).</li>
        <li><strong>Tier 2 (In-App Flight Recorder &amp; Timeline Only):</strong> Routine user-scheduled transitions (<code>TOD_ROTATION</code>, <code>FLIGHT_SCHEDULE</code>, <code>DEVICE_BEDTIME</code>) are logged to the Cockpit Flight Recorder without waking your phone.</li>
        <li><strong>👥 Server-User / Peer Broadcast Filtering:</strong> When Peer Broadcast is enabled, shared Inbound Server users receive strictly <code>REMOTE_GUARD</code>, <code>WAN_OUTAGE</code>, and <code>SERVER_STATUS</code> alerts (plus optional <code>PEER_DEADMAN_URL</code> heartbeats) with zero internal router admin telemetry.</li>
      </ul>
    `
  },
  'quick-setup-overview': {
    title: "Flight Wizards — Guided Onboarding & 1-Click Feature Workflows (Card Help)",
    icon: "🚀",
    badge: "Guided Multi-Setting Workflows",
    summary: "Complete Flight Wizards Suite (10 Guided) featuring the 3-Step Provider, Key & First-Flight Wizard and 9 guided feature workflows with safe recommended defaults.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">🧭 Complete Flight Wizards Suite (10 Guided)</div>
        <p style="margin: 0;">The <strong>Flight Wizards</strong> sidebar flyout submenu (<code>▸</code>), <code>Ctrl+K</code> / <code>/</code> Spotlight Search, and CLI Option <code>4</code> provide both the <strong>🧭 3-Step Provider, Key &amp; First-Flight Wizard</strong> (<code>#/setup</code> / <code>P</code>) and <strong>⚡ 9 Frequency-Ordered Multi-Setting Feature Wizards</strong>: (<code>1</code> <em>Keep Streaming TVs &amp; Banking Working (Split-Tunnel Bypass)</em>, <code>2</code> <em>Auto-Fix Drops &amp; Slow Servers (Autopilot + &lt; 1s Standby)</em>, <code>3</code> <em>Block Ads, Trackers &amp; Malware (DNS Threat Shield)</em>, <code>4</code> <em>Connect Back Home While Traveling (Inbound VPN Server + QR)</em>, <code>5</code> <em>Get Alerts If Internet or VPN Drops (Opt-In Push &amp; Email)</em>, <code>6</code> <em>Connect Safely on Hotel &amp; Public Wi-Fi (Captive Portal + MAC Privacy)</em>, <code>7</code> <em>Bypass Blocked Hotel &amp; Office Wi-Fi (OpenVPN® Stealth TCP :443)</em>, <code>8</code> <em>Fix Game Console Strict NAT (PS5 / Xbox) (Port Forwarding + Packet Steering)</em>, <code>9</code> <em>Save Data on Cellular &amp; Metered Hotspots (Monthly Data-Cap Guard)</em>).</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">🚀 Why Flight Wizards Exist</div>
        <p style="margin: 0;">Several router capabilities—such as keeping streaming TVs working, automatic under-1-second server failover, remote travel access, or family DNS filtering—require enabling <strong>3 to 5 separate settings across different screens</strong> to work reliably. Flight Wizards bring each goal's required settings together on one popup card with safe defaults pre-filled, plus a clear change summary and selective rollback.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">🧭 How to Use Flight Wizards</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Click Any Summary Tile, Sidebar Flyout Item (<code>▸</code>), or <code>Ctrl+K</code> Spotlight Hit:</strong> Opens that workflow's interactive setup card with all editable fields visible immediately.</li>
          <li><strong>Status Badges:</strong> <code>🟢 Configured</code> means all coordinated settings are active; <code>🟡 Partial</code> means some settings are on while a companion setting is not yet active; <code>⚪ Not Active</code> means none are active yet.</li>
          <li><strong>Review, Customize, or Roll Back:</strong> Every field is pre-filled with safe recommended defaults. Use <strong>🚀 Apply Wizard</strong> to apply all coordinated settings in order, <strong>↩️ Last Wizard Receipt / Rollback</strong> to inspect or undo changed fields, <strong>↺ Reset Fields</strong> to restore defaults, or <strong>✕ Cancel / Close</strong> to exit without changing anything.</li>
        </ul>
      </div>
    `
  },
  'qs-dial-home': {
    title: "Connect Back Home While Traveling (Inbound VPN Server + QR) (Card Help)",
    icon: "🏠",
    badge: "Flight Wizard #4 • Remote Access & Travel",
    summary: "Reach your home router and local devices securely while traveling, with automatic 5-minute WAN IP change protection and instant QR code setup.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These Coordinated Settings Are Grouped Together</div>
        <p style="margin: 0;">Turning on the Inbound Server for WireGuard® (<code>wgserver</code>) by itself leaves you stranded if your home ISP changes your public WAN IP while you are away or if no client peer profile has been created. This wizard initializes the server, configures split-tunnel/full-tunnel or <strong>Guest Internet-Only LAN Isolation</strong> (<code>SERVER_ISOLATE_LAN</code>), arms the 5-minute Upstream WAN IP Change Guard (+ UDP <code>:443</code> fallback), sets an optional <strong>Peer Expiry</strong> window (<code>Never</code>, <code>24h</code>, <code>7d</code>, <code>30d</code>, <code>90d</code>), and generates your travel device QR code and <code>.conf</code> file in one step.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Client Routing &amp; Guest Internet-Only LAN Isolation:</strong> Choose <code>Split-Tunnel</code> (home LAN access only), <code>Full-Tunnel</code> (all remote internet through home), or enable <strong>Guest Internet-Only LAN Isolation</strong> so visiting family/friends get internet + DNS over UDP <code>:443</code> while private home LAN subnets remain blocked.</li>
          <li><strong>Inbound UDP Listen Port (Default: <code>51821</code>):</strong> The UDP port your phone or laptop connects to from outside (forward this UDP port on your upstream ISP modem/router if double-NATed).</li>
          <li><strong>Home Public WAN IP/IPv6 or Dual-Stack DDNS:</strong> Auto-detected across 6 WAN topologies via physical WAN <code>--interface</code> (<code>is_public_routable_ipv4</code> + <code>detect_wan_ipv6</code> with bracketed <code>[IPv6]:Port</code> formatting), or synced via 7 built-in DDNS providers (<code>duckdns</code>, <code>noip</code>, <code>dynu</code>, <code>cloudflare</code>, <code>freedns</code>, <code>custom_url</code>, <code>openwrt_ddns</code>).</li>
          <li><strong>Dual-Protocol OpenVPN® Travel Server (TCP :443 / UDP :1194):</strong> Optional simultaneous Inbound Travel Server for OpenVPN® (<code>10.10.21.0/24</code> Stealth TCP <code>:443</code> + <code>10.10.20.0/24</code> UDP <code>:1194</code>) with Priority <code>988</code>/<code>991</code> Double-Hop compatibility and Active Travel Session Self-Lockout Guard.</li>
          <li><strong>Remote Lockout &amp; 5-Min WAN IP Guard (Default: <code>Enabled</code>):</strong> Checks your upstream public WAN IP every 5 minutes, keeps UDP <code>:443</code> fallback ready, and alerts you if your ISP rotates your IP.</li>
          <li><strong>Travel Device Profile Name &amp; Peer Expiry:</strong> Automatically provisions your peer with a selectable expiration window (<code>Never</code>, <code>24h</code>, <code>7d</code>, <code>30d</code>, <code>90d</code>) and opens its scannable QR code &amp; downloadable <code>.conf</code> file (also accessible via <code>📱 View All Client QR Codes</code> on <code>#/server-mode</code>).</li>
        </ul>
      </div>
    `
  },
  'qs-self-healing': {
    title: "Auto-Fix Drops & Slow Servers (Autopilot + < 1s Standby) (Card Help)",
    icon: "🤖",
    badge: "Flight Wizard #2 • Reliability & Uptime",
    summary: "Automatically watches ping latency, packet loss, and handshakes—switching in under a second to your Warm Standby backup or next healthy server if your connection slows down.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 4 Settings Are Grouped Together</div>
        <p style="margin: 0;">Enabling Autopilot alone cannot heal a degraded tunnel unless it also has a valid failover target (either <code>Provider Pool</code> + Warm Standby in Provider API mode, or a 2nd uploaded <code>.conf</code> file pinned as Warm Standby in Manual Config mode), sensible RTT/loss thresholds, and a dead-peer handshake timer.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Failover Mode / Backup Profile:</strong> In Provider API mode, defaults to <code>Provider Pool</code> (for pool-capable providers) and refreshes your Warm Standby gateway. In Manual Config (<code>.conf</code>) mode, lets you upload a 2nd <code>.conf</code> file and pin it as your Warm Standby backup.</li>
          <li><strong>Autopilot Check Schedule (Default: <code>Every 2 Minutes</code>):</strong> Cron frequency for Autopilot health probes.</li>
          <li><strong>Max Ping Latency Before Failover (Default: <code>250 ms</code>):</strong> Triggers automatic server failover if round-trip latency exceeds this ceiling.</li>
          <li><strong>Max Packet Loss Before Failover (Default: <code>15%</code>):</strong> Triggers failover when packet loss reaches or exceeds this percentage.</li>
          <li><strong>Dead-Peer Handshake Timeout (Default: <code>180s</code>) &amp; Endpoint DNS Monitor (Default: <code>Enabled</code>):</strong> Recovers stalled handshakes and re-resolves rotated VPN server DNS records automatically.</li>
        </ul>
      </div>
    `
  },
  'qs-streaming-bypass': {
    title: "Keep Streaming TVs & Banking Working (Split-Tunnel Bypass) (Card Help)",
    icon: "📺",
    badge: "Flight Wizard #1 • Household & Split-Tunneling",
    summary: "Let streaming apps and banking websites go straight through your home ISP WAN while keeping the rest of your household protected on the VPN.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These Coordinated Settings Are Grouped Together</div>
        <p style="margin: 0;">Adding streaming or banking domains to a bypass list often fails on its own because Smart TVs use hardcoded DNS servers (<code>8.8.8.8</code>), web browsers use encrypted DoH/DoT, or IPv6 leaks your VPN region. This wizard coordinates domain preset packs, an optional <strong>LAN Device Picker</strong> (to assign specific Smart TVs, Roku/Apple TV sticks, or gaming consoles directly to Direct WAN Bypass), Port 53 DNS Interception, DoH/DoT Shield, and IPv6 leak blocking so apps always use your clean ISP WAN path.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>1-Click Domain Bypass Packs (Default: <code>Streaming Pack</code> + <code>Banking Pack</code> checked):</strong> Populates curated domain rules in <code>dnsmasq</code> and <code>nftables</code>/<code>ipset</code>.</li>
          <li><strong>LAN Device Picker (Optional Direct WAN Bypass):</strong> Pick discovered LAN devices (Smart TVs, streaming sticks, or consoles) to bypass the VPN completely via Policy Routing Table 100.</li>
          <li><strong>Additional Custom Domains (Optional):</strong> Add any regional streaming service, local bank, or credit union domain.</li>
          <li><strong>Force Smart-TVs to Use Router DNS (<code>DNS_HIJACK</code> — Default: <code>Enabled</code>):</strong> Redirects hardcoded port 53 queries on Smart TVs and streaming sticks to the router so bypass rules always trigger.</li>
          <li><strong>Block Browser DoH/DoT Bypass (<code>BLOCK_DOT_DOH</code> — Default: <code>Enabled</code>) &amp; IPv6 Policy (Default: <code>Block IPv6</code>):</strong> Ensures browser lookups populate the router bypass table and prevents dual-stack region mismatches.</li>
        </ul>
      </div>
    `
  },
  'qs-family-shield': {
    title: "Block Ads, Trackers & Malware (DNS Threat Shield) (Card Help)",
    icon: "🛡️",
    badge: "Flight Wizard #3 • Privacy & Household Safety",
    summary: "Whole-home ad, tracker, malware, and optional adult-content blocking in RAM that cannot be bypassed by changing device DNS settings.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 3 Settings Are Grouped Together</div>
        <p style="margin: 0;">A router DNS blocklist is easily bypassed if a phone, tablet, or browser switches to custom DNS (<code>8.8.8.8</code> / <code>1.1.1.1</code>) or encrypted DNS-over-HTTPS (DoH). This card combines the zero-flash-wear <code>/tmp</code> RAM DNS Shield with mandatory Port 53 LAN DNS redirection and DoH/DoT blocking so filtering is tamper-proof across every LAN device.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Router-Wide DNS Protection Level (Default: <code>Family Shield</code>):</strong> Choose <code>Family Shield</code> (Ads, Trackers, Malware &amp; Adult Sites + SafeSearch enforcement) or <code>Ad, Tracker &amp; Malware Shield Only</code>.</li>
          <li><strong>Anti-Tamper Port 53 DNS Lock (<code>DNS_HIJACK</code> — Default: <code>Enabled</code>):</strong> Transparently redirects custom device DNS queries back through the router filter.</li>
          <li><strong>Block Encrypted DoH / Browser Bypass (<code>BLOCK_DOT_DOH</code> — Default: <code>Enabled</code>):</strong> Prevents browsers from bypassing the router's DNS filter via encrypted DoH/DoT resolvers.</li>
          <li><strong>Optional Daily Schedule Window (Default: <code>24/7 Continuous Protection</code>):</strong> Keep protection active 24/7 or enable a daily scheduled window.</li>
        </ul>
      </div>
    `
  },
  'qs-outage-alerts': {
    title: "Get Alerts If Internet or VPN Drops (Opt-In Push & Email) (Card Help)",
    icon: "🔔",
    badge: "Flight Wizard #5 • Remote Access & Peace of Mind",
    summary: "Get opt-in alerts on your phone, webhook, or email whenever your VPN drops, switches servers, or your home ISP changes your public WAN IP address.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 3 Settings Are Grouped Together</div>
        <p style="margin: 0;">Setting up push alerts normally requires configuring a delivery channel, tuning anti-spam cooldowns, and linking the Remote Guard WAN IP monitor separately. This card pre-generates a ready-to-use <code>ntfy.sh™</code> topic (or lets you pick Discord®, Telegram®, or a Custom Webhook), sets the 30-minute anti-spam cooldown, arms the 5-minute Upstream WAN IP Change monitor, and dispatches an instant test alert.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Notification Delivery Channel (Default: <code>ntfy.sh™ Free Push App</code>):</strong> Pre-generates a unique topic name so you can subscribe in the free ntfy phone app without creating an account or API key, or switch to Discord®, Telegram®, or Custom Webhook.</li>
          <li><strong>Anti-Spam Alert Cooldown (Default: <code>30 min</code>):</strong> Minimum gap in minutes between repeated non-critical alerts so flapping links never flood your phone.</li>
          <li><strong>Home Public WAN IP Change Monitor (Default: <code>Enabled</code>):</strong> Checks your upstream WAN IPv4 every 5 minutes and sends a push alert if your ISP assigns a new public IP.</li>
          <li><strong>Send Instant Test Notification (Default: <code>Checked</code>):</strong> Fires a live verification push message as soon as setup completes.</li>
        </ul>
      </div>
    `
  },
  'qs-restricted-wifi': {
    title: "Connect Safely on Hotel & Public Wi-Fi (Captive Portal + MAC Privacy) (Card Help)",
    icon: "🏨",
    badge: "Flight Wizard #6 • Travel & Network Compatibility",
    summary: "Keep your VPN working smoothly on hotel, campus, office, or public Wi-Fi that blocks standard VPN ports, limits packet size, or fingerprints router MACs.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These Coordinated Settings Are Grouped Together</div>
        <p style="margin: 0;">Strict guest Wi-Fi and cellular networks frequently block standard WireGuard® UDP port <code>51820</code>, silently drop un-clamped <code>1420</code>-byte packets over double-NAT links, fingerprint factory router MAC vendor prefixes, or poison local DNS lookups. This wizard coordinates <strong>Upstream WAN Uplink</strong> selection (USB phone tether, Wi-Fi repeater, or Ethernet WAN), <strong>Hotel MAC Privacy</strong> (consumer client OUI spoofing), UDP <code>:443</code> endpoint port selection, a safe travel MTU, TCP MSS clamping, and encrypted DoH bootstrap in one step.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Upstream WAN Uplink &amp; Hotel MAC Privacy:</strong> Bind to your travel Wi-Fi repeater (<code>wwan</code>), USB phone tether (<code>usb0</code>/<code>rndis0</code>), or Ethernet WAN, and optionally mask the factory router WAN MAC OUI as an ordinary consumer laptop or smartphone.</li>
          <li><strong>Outbound VPN Endpoint Port (Default: <code>UDP :443</code>):</strong> Uses the standard HTTPS/QUIC port (or UDP <code>:53</code>) to pass strict hotel and campus firewalls.</li>
          <li><strong>Restricted-Wi-Fi Safe MTU (Default: <code>1350</code> bytes):</strong> Prevents silent packet fragmentation drops on PPPoE, cellular, and double-NAT guest networks.</li>
          <li><strong>TCP MSS Clamping (<code>MTU_FIX</code> — Default: <code>Enabled</code>):</strong> Automatically clamps TCP segment sizes so TLS/HTTPS pages never stall.</li>
          <li><strong>Encrypted DNS Endpoint Bootstrap (<code>DOH_BOOTSTRAP</code> — Default: <code>Enabled</code>):</strong> Resolves VPN server hostnames over encrypted HTTPS <code>:443</code> even if local Wi-Fi DNS is intercepted.</li>
        </ul>
      </div>
    `
  },
  'qs-console-nat': {
    title: "Fix Game Console Strict NAT (PS5 / Xbox) (Port Forwarding + Packet Steering) (Card Help)",
    icon: "🎮",
    badge: "Flight Wizard #8 • Gaming & Hosting",
    summary: "Get Open NAT on your PS5, Xbox, or gaming PC with automatic port forwarding, multi-core packet steering, and low-latency queue tuning.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 3 Settings Are Grouped Together</div>
        <p style="margin: 0;">Achieving Open NAT and jitter-free multiplayer gaming over a VPN requires coordinating the automated NAT-PMP / PIA® port-forward lease daemon, the target console/PC LAN IPv4 address and local port, and multi-core CPU packet steering so heavy UDP bursts never bottleneck on a single CPU core.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Pick Console or PC from Discovered LAN Devices:</strong> Select your console or gaming PC from live DHCP clients to auto-fill its LAN IPv4 address.</li>
          <li><strong>Target Local Port (Default: <code>3074</code>):</strong> Standard console/PC multiplayer UDP/TCP port (or enter your custom server/P2P port).</li>
          <li><strong>Multi-Core CPU Packet Steering &amp; Gaming Queue (Default: <code>Enabled + Low-Latency Gaming Profile</code>):</strong> Distributes network interrupts across all router CPU cores and applies low-latency queue tuning.</li>
        </ul>
      </div>
    `
  },
  'qs-ovpn-fallback': {
    title: "Bypass Blocked Hotel & Office Wi-Fi (OpenVPN® Stealth TCP :443) (Card Help)",
    icon: "🛟",
    badge: "Flight Wizard #7 • Reliability & Uptime",
    summary: "Set up an automatic OpenVPN® TCP :443 backup tunnel so your VPN stays connected on networks that block 100% of UDP traffic.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 3 Settings Are Grouped Together</div>
        <p style="margin: 0;">When a restrictive network blocks 100% of UDP traffic, WireGuard® cannot complete a handshake on any UDP port. Having an automatic TCP <code>:443</code> fallback ready requires the <code>openvpn-openssl</code> engine, a valid TCP <code>:443</code> <code>.ovpn</code> profile, optional Hardware Vault service credentials, and arming the automatic TCP <code>:443</code> failover switch.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>OpenVPN® Engine &amp; <code>.ovpn</code> Profile:</strong> Automatically installs <code>openvpn-openssl</code> if missing, lets you upload a custom <code>.ovpn</code> file, or seeds a ready-to-use TCP <code>:443</code> fallback profile from your active gateway.</li>
          <li><strong>Automatic TCP :443 Fallback (Default: <code>Enabled</code>):</strong> Allows Autopilot to switch to OpenVPN® TCP <code>:443</code> automatically if all UDP handshakes fail.</li>
          <li><strong>Service Username &amp; Password (Optional — Hardware Vault):</strong> Encrypts your provider's OpenVPN® service credentials inside <code>/etc/wgopilot/vault</code>.</li>
        </ul>
      </div>
    `
  },
  'qs-datacap-saver': {
    title: "Save Data on Cellular & Metered Hotspots (Monthly Data-Cap Guard) (Card Help)",
    icon: "📶",
    badge: "Flight Wizard #9 • Metered Connections",
    summary: "Track monthly GB usage, switch background watchdogs to lightweight ping-only checks, and get alerted before hitting your ISP data cap.",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">💡 Why These 3 Settings Are Grouped Together</div>
        <p style="margin: 0;">On metered connections (satellite links, 5G cellular home internet, or travel mobile hotspots), background throughput benchmarks can quietly consume gigabytes of data. This card sets your monthly GB cap and billing reset day (<code>1–31</code>), switches background health probes to ping-only low-data mode, and arms an 80%/100% quota warning threshold.</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">⚙️ Pre-Filled Fields &amp; Recommended Defaults</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Quick Cap Presets &amp; Monthly Data Cap Limit (Default: <code>1000 GB</code>):</strong> Pick <code>50 GB</code> (Hotspot), <code>300 GB</code> (5G Cellular), <code>1000 GB</code> (1 TB Home/Satellite), or enter any custom GB cap.</li>
          <li><strong>Monthly Billing Reset Day (Default: Day <code>1</code>, range <code>1–31</code>):</strong> Day of the month when your ISP resets your monthly data allowance.</li>
          <li><strong>Metered WAN Low-Data Mode (<code>METERED_WAN_SAVER</code> — Default: <code>Enabled</code>):</strong> Uses lightweight ICMP ping checks and prevents automated background speedtests from consuming data.</li>
          <li><strong>Quota Warning Threshold (Default: <code>80%</code>):</strong> Triggers a push/webhook alert when monthly usage reaches your warning percentage and 100%.</li>
        </ul>
      </div>
    `
  },
  'notes': {
    title: "Pilot's Logbook & Personal Notes",
    icon: "📝",
    badge: "Engineering Logbook",
    summary: "Router-persistent engineering notebook with multi-page subtopics, full-text search, and 1-click .txt export synced between the Web Cockpit and CLI (wgopilot --notes).",
    content: `
      <div class="help-tier-box">
        <div class="help-tier-title">📝 What Is the Pilot's Logbook?</div>
        <p style="margin: 0;">The <strong>Pilot's Logbook &amp; Personal Notes</strong> lets you record router changes, ISP maintenance details, custom split-tunnel notes, and site reminders directly on your router in persistent flash storage (<code>/etc/wgopilot_notes/</code>), preserved automatically across router firmware sysupgrades (OpenWrt®).</p>
      </div>
      <div class="help-tier-box">
        <div class="help-tier-title">🧭 Key Features</div>
        <ul style="margin: 0; padding-left: 18px;">
          <li><strong>Pages &amp; Subtopics:</strong> Organize notes by topic or create custom subtopics for different sites, devices, or troubleshooting logs.</li>
          <li><strong>Cross-Topic Search &amp; Match Jump:</strong> Search across all Logbook pages at once and jump directly to matching lines.</li>
          <li><strong>📥 Export All Notes (.txt) &amp; CLI Sync:</strong> Download all pages in a single formatted <code>.txt</code> file anytime, or view/edit from SSH with <code>wgopilot --notes</code>.</li>
        </ul>
      </div>
    `
  }
};

export const DOCS_TOPIC_CATEGORIES = [
  {
    "id": "cat-start",
    "icon": "🚀",
    "title": "Getting Started & Daily Use",
    "topics": [
      "quick-start",
      "how-to-recipes",
      "glossary",
      "troubleshooting",
      "faq-design-philosophy",
      "cli-reference"
    ]
  },
  {
    "id": "cat-flight",
    "icon": "✈️",
    "title": "Flight Control & Profiles",
    "topics": [
      "cockpit-status",
      "cockpit-flight-deck",
      "cockpit-gateway",
      "cockpit-controls",
      "servers",
      "servers-city-picker",
      "configs-list",
      "configs-dropzone",
      "ovpn-engine",
      "quick-setup-overview",
      "qs-provider-wizard",
      "qs-dial-home",
      "qs-self-healing",
      "qs-streaming-bypass",
      "qs-family-shield",
      "qs-outage-alerts",
      "qs-restricted-wifi",
      "qs-console-nat",
      "qs-ovpn-fallback",
      "qs-datacap-saver"
    ]
  },
  {
    "id": "cat-routing",
    "icon": "🛡️",
    "title": "Routing, Split-Tunnel & Inbound Server",
    "topics": [
      "split-tunnel-devices",
      "split-presets",
      "split-tunnel-domains",
      "split-interfaces",
      "server-mode",
      "server-profile-cfg",
      "server-remote-guard",
      "remote-guard",
      "security-seal",
      "leak-audit"
    ]
  },
  {
    "id": "cat-tools",
    "icon": "⚙️",
    "title": "Tools, Diagnostics & Settings",
    "topics": [
      "speedtest",
      "bottleneck-analyzer",
      "speedtest-regional",
      "diagnostics-stream",
      "diagnostics-bandwidth",
      "diag-support-debug",
      "diag-healthcard",
      "diag-checklist",
      "diag-usage",
      "diag-compliance",
      "diag-prometheus",
      "maintenance",
      "maint-autopilot",
      "maint-standby",
      "maint-firewall",
      "maint-cron",
      "maint-repair",
      "settings-core-overview",
      "settings-core",
      "settings-card-network",
      "settings-card-shield",
      "settings-card-stealth",
      "settings-card-appearance",
      "settings-advanced",
      "settings-portforward-overview",
      "settings-portforward",
      "settings-aliases",
      "settings-report-cleanup",
      "advisor-optimizer",
      "workload-optimizer",
      "mtu-prober",
      "dns-race",
      "keys",
      "software-updates"
    ]
  },
  {
    "id": "cat-records",
    "icon": "📚",
    "title": "Alerts, Backups & Logbook",
    "topics": [
      "notifications",
      "notif-engine",
      "notif-matrix",
      "backup",
      "notes"
    ]
  }
];
if (typeof window !== 'undefined') {
  window.DOCS_TOPIC_CATEGORIES = DOCS_TOPIC_CATEGORIES;
}


// ==============================================================================
// 100% Grep-Immune Gzip-Compressed Safety Briefing & Onboarding Guide
// ==============================================================================
export const SAFETY_BRIEFING_GZ_B64 = 'H4sIAAAAAAAACu1cS3McyXH+Kyk4vAtY0wMM+AgKpBgBArtLxvKBIEDxYDo2arpzukvormpXVWPQVDhCBx8dlkPegy0dVuuLHDrYV5/9U/gHvD/BkVnVPd0zgweX+yClxoHBmemuR1bml8/KX2046XLc2Nv45qt//Tf4rJIJJnAsZuhqeGAkzqRK4SM40MVUKkzgxIgzzOEYXVXCkdEzmaPdGG1MRZLSMM9KNMJJrQQ9FFdGuho+ghNRlGjgEGeoLG6MNmxVFMLUG3sbj1SCJaoElYNYK2d0DgXGmVAytiMopI21msm08uOCwVifoakBbSxKhEy4OEM7AqESiJt1Wl5gGRY4phkxpvftxt7f/mpDJht7zTfRZGPUkuHYfwcTePPrL+FlVsNJhhbhwK/Mwifn0jr4qPmphn2D8FjHp5jAtKYdiip3G6ONzBX5xt7GKwXh714iz8C6Osefv9ooRZJIle5Nbpbnd6ciPk2NrlSydybMZhRN08hWZiZijAzGaC0mW3en2iRo9iblOVidywTCs/x1ZKupy7F5KjIikZUNw/kPkS227hbCpFJFU+2cLvzsrzbuLxa5tMyZVi6y8jX6R/njHGWaub07Ozt3Y51rEyYRcYzKRXEt1PI0d1ZnAfjmq99//X//8xuYjC8hsyjKu1eQurf27USe9XdTrtvL7vhWeX43lwqjzO9mMr7d243DcxcVQrZ72duBHZjslOews7qXI22cmObIPJjpAsHoyqGxkOk8gUymWXQm8gohNnXpdGpEmckYLMYGnR2BVHFeEUNArSsDpZFnwiGg4ueJIU+xtrB5L9YJ3j/yP3+O9b1t/mIEzQ9oM2EwWfy0NSKhKNDEUuQkEGcyQQOichkqJ2MvVE6fogoyZFFZ6eQZQq5jkcPj/adgq6lCls+FJNpxn/Tlj0D4kwwb0LAgFbhMWrCVdEhbdRg7T9DYIAGMFLnlPSp0c21OPaHjGkQqpLIODIo8mmuTJ+Ayg8LZPbhnndEqvV9mtZVEkATPZEzUsfbedvhx1D6WaYc5GK0LcBnO3JpH/BlBWU1zGcNLGX0qwSqtS6nSNY8/Oj6CUsSn6GhR2rmcGIW2kSCWUfhJKlsG8No8PHq01RmIHm0GqxQdvTbyNa2g2ZJjfO5Of/nhroUyOqPJbh/PTDoVm7s3b40mt+6MJpPRzniy24JUjjO3d3MJz6wTrrKRKKZoroSzLmutMNatixhrhY0a4nzz1Ze/DXAjLTS64JFtUMfj0aG0JOxdENpr6XZvapYGP8YzNCIHkZwJFWOyhmHDRFI5YlJSnnkNibRpJS0SGwU8AWFBwBSVTBUkUqRKWydjC6lwOBf1CLSBEk0hFCqX12Cw0GcILz97diRz7d784394ERdKOvkaYZYLm4F12ogUYZrr+NTCPEMFWKBJUcU1OCPTlLBsJg2O4RMlpsyA2rR4QB8dA/gMhasMWphLl+nKQaUSNNYJxeiW6Tk9WPNWjYgdxEKBiGNJ4snbpjWQ0AK9rWe8+5c4hRePaMYEc3TohZokVuQ5g9EYTnRX5EdhPS2tDdLZE1H92VXKyZznMSgSfw7TxuDxpoSaSVOAiE+VnueYpAWZKFPM9Xx8mdLpf974h9GSubG7xtzYZXOjawoFTQgPDIrTRM8VfARvfvcH0phPlk2i59Ke2sHk6E2zu87mePO7fycC7o6vIjXL+QqdXwqjpErtutPvffeTKGpHnUAUXbzbNcRpz2n38nP6jo5nFQwvOI0bV5zGiuZudrXmxOlvMiYkjQ0iHcEZGniiEwy091+8UIwGn2M91yZZWuaKrXfx0omSq0utHPH4ss64hum6UBgvM+FAOkg02oUOgOdY5iJGCyLP4RdHT6FAVdkRPHxxCHOZpGzzEcg4zLFAZ2oQsdHWtmh3oOPTUroRPK4OHvHr/oXj44fg0BSSHCzC2IU+uBnFwiRwD4v7x7V1WMB+UkglrQvs6ylL5txhR3V85lXHvW0s7o/hmcprmBG6hlFpTAuiLFGYPXgoTDIXBuGYtfQIHhGOEzfCsffoYHNqolyo7blQWyOSAoWxw4RUqMjh8OHBERzkElVDgqfBFOusiZSMY3PEA/06ZoDNJKjeYPv+VUkarrF6vW5FOKJButud6nPWI+1X3vYFqcrKeZUSNOcZkrVIg8yqPIfYn8j423PhhI3fLh/2bZ0+J95cZsULxCgohYYj1yqHDms+mrHSs+hAQFxZp4v19KWzmWmTkmnpRsuMGfSpZXWNCZG7I8MzbfzJTY2eWzRg0doVl+E7oh5ZKiJfkeSbt9ZR65uvft8j1/MmmvCJjyY8pGhCh1wkb1I53TXCWOx4e0qbQrCx76AU1raEM5UKbDlPNTMmRFGIXET8b2BU2NRm9ck+KzsNBi1b/0h+IM9CioF+WcP8nr/ZzukcytuSPjCf06XHz4vUElv4O6PJnZ3R7uT2aGe8c3uNZlp56sbbK6ZL8J1541uaCrfXyxXxyj/9CzwIHHwg4gxHcBxMZY+lDyWZzjVsHjiT//ThFkXEnDfpVpa+ht5vq7BYty7pq2sqrCWV1eFmUl0UDtCFoHBAntcd9j/IURjbivHDk5MjYq1TiIkccCaFB4YbB4ER+YXoWDqMDoUTe/Bqgx99tdEwJ/sCpKgyFAmaEVQWLWTCZtHMIIZxMk/ZsfGalNQNtiNov3Z+CS1s2irOyDUKsrBt0ZyhsR1xWPziHFlwrWyRsIqyzNtACBnmFkjFKfLbQCQUEXW6h2cfN3P5c28mCoumLcanMM9kjgsTh4FRWhAxxVZG7HQFC8GQM1IgvefQe0ygsHLkNfp5bG2/SOdf/M2CiJ4NOSrEePQaje5qtanxLpdXsiHu49VZf+jMuXJve3vys93x5Pad8e54sm1rG9FQ2810L54/hlK4bPxuXL0K4ZcZYhfI5G+/blm5kc1joRLS6w8IkMgGeV7l2OFi0lu2CUY3/GfBOiNj0vUlKXvlQKga5ji1FD6aGV1AoRM5q4Ozy64n/Z8sLJ0nhOFY3L+UE1A5I9Fy0NoQI2nFs0ldWUhEbWGKM22W2WQuLKBiR3UMn2oDk52dvwZnyDtjIWkEMsSvRjSotS1heDHHmZy5nx6yw7yghVYxkrbuqWenISbBJSXm/LfsrTfwpg356Bjs0wAcTCGhFmEqFetUSadhG0KEEl5Kleh5O/vWtRhoTRT3Kidrd3Cy1uP+LtnSHESmvI53C46VKG2mXRNOHk+lahj3QJS2ynHrw/G1jkR8KlK0nqMpfmb6Aa9umGjUd65ad+YX5Ekwmga/rFIK8zZ/5E1AASQVObKpV2ZGWIywJe7+J8fR7q3b0cGDAxAmziiAvtmidxQidIyrHYJvjTmG3bwgLZyhkTOJCaBKIqcjVGxdB6F7vv+kgYwpkoxSvCLXoqukYl2U/DAFAyub9X7yrgEh0WwWhUGVdnLWaEDKvCnMLWwqN6tHjEzaJCM4wRxTIwoOMpL1ny+L8wfnDD31Kp6ifI2J7YOdsHmMsfbK5CjkCB7rVCra+ydtaPRB5ZxWW82J8NHVwW2FTJxh93i0ITWA8gwTfxir0mcbySSuY0YssAixep8YajlvDM+R0Ll1kpezpH9fSbIvptplPrrZjtkZ5H1zxx6gdXBEgWEZdzX4fj4nZVlZijxgCZPGv2+x7KV8TUal0y3JvetOm06kQVb0jRjkonS6ZPnItMLm/Bwnt6VKr6TLlQrpxqCQ1kvojTFcJFqbh5gQCmECR8GZ/oD00L4pKDmTtHuoLPn6mbao1my52SFs4jm5H9L5lI+TKnbetuqHGHz+hyJ6bahhRK5QeCBnErq61JZzKt57aeAswNvWmOI/QkE/CyiMqyHBQqgkqNEwHQ86IqWKIccjbWeHl+wq12mrNcm0VOzwxKfwrET10rj//S9gg1cFN0nAgudJ7bKxmUhb+uoONs1nlN3m56qyhcpRyHHZrs4f9bJcNqS5GEvrkOX6PqAv1kbkP5Dqap7zKswRbvLJXXIm2kMm5biDxPWPwBSY/GQxw0ldtsqFf7ts7EWMDBfcmncnkUWBiRQO805K0XqLNJyU3+hm4GjP612+nss8J2OlZWvpvhcT5C1V2B//1J4GVU7Boamj55Var76IRot08x//1Go7OKEzfKDPF69JZWXiXwl2eaPmKMBqaS5vLQbTrcm5GorQ6JmXDJFTgQ2qhmiYLMI2nXiuNpxqaCpJKKQZrJKPLfROpA10NiFgqRxlci0rVwYf6+ikcp36MCWZTcSlFEzl6ChbLgib0pHFqynnQGZniolPPuuyKSE7frikJCiCQsx49cFfqaNvDjp6PRTdHMNRUxlyIzri0MJzL9Le4oUTz0sfjnZ+oikyYboBjI/tov7l5dExScC+z8ZPeZNj4J2H2obwJdwACtX5oJtUIOBWZBkWYc6xDsBzjCvX+KMWc5/+Ejz0HgePTnSadkODiyA9R5RG/BBHUikbYzkpF36hWCYW9z+ljFRr+x5VNmvypqRryTVA5zN6H7iHdqgZ8JvsRziEBv8p//E21AA+sVB+lenKItfnaUPeMGHwPEODMBOFzGuyF6akpLjQhXKU9KGg/fYrVnzsbbG8EVQqp68IDk8RSxALr37JfHkP1NdqQqwoqDIiWS1ugs9pN3wYnvLPZjNP2MCXK5wtCl3NcgpVt+zNyousljoRdbdakvTju6P6rQHV10verTEc6Tma6DEVGmzDC1XmVUo69wHlLz+ryLDYPC6EcZys52Kl/Sbbr5JpDWd2DJOd6IlU8EIJ5zybsHx9QJ7aZwS3yjbFaA33TZEiNqH8bao1o/bM/0JKoGrppcm0ZcXA6G5YhZRE22+ZZO1sp+HGO1RMubMm1Tq5PZrcuTWa7P6Mcq13Lsq19h67Otm6givXwY5A53Y3l2HRq437b373NVzKXpsd8Nnqms8qzlh3h/ANYwZVxRY6weJjC0/2DyhRxzgcYq5zob4Q/N44EW4RbX008ycFMyGpGNj50RJfxEh2cahY1KYY9dhDaypZCUAe1LszlXUYar55Nd717OVTyd6tiuYVKgfy4WVeTGcGaTs8xoE6WqhPGrHi4tLiEYWpqEKby7N9UFsbqBRrLSlMU9w8ItbvL4QdeTLnVZSgdabiXOTCe5G5r4djY90fyuIUNmnlpagsJqNusQctoKmnpuTaa0GpNUrNJm9+/aXSZCelwIEDSkUlP3lrn+1KmegVGF8sE73Hbtz60YQiGFCvNu43lyDWisVPL8Lajmh8qvNcz731gefshomic6Jrxl28vOBalqA4w/iUqnyte1cpYvHxmZQlCfIeIVlA7CPGbX1YI9zrRGqFkftSuLSP4GKyyAXPlVhXN1eTWuoEf3lBEOuEcY3BP9mJCqmoziCkBmSBZrxa393VN6iaV5/4V/m84IReheeVsiuVWGYBZCzGpXUGRQFcrRwIt7m4HtJMdairaY7R0/2TTp3/TE7RwLOnJ4wI/l6BwRKF4xIsV5V2C5w4RSo590XpfocMrXQ8QeGJcLq6ciLFHgwGCHFYlNpQKKiHFr2rBlR7LVWlK8sYGDF/WW/6wWQHvN9k+VJDlXLkgtnYp/AW5J/3k8hvfv1lnxliKqvPm2OLdaUcV/EuQg3021pOoBcKzYXdfBYL8tOBbIc9x5pYiRlXK8KAUCcpZ4vywMlOS0s8L2kDTTQGpcvQ9Jm7nYf5lYsrQ5UBlcMvyjbZ0khTBlDlS3V87d1SVf+7m823LzWb/1Js5Ntj2FdORodHjzixjA4+NaLgOppD4gIqrTnkdBI8qCkS1txR23/KZxmCVT+MMXyJ6dutb/crJMc6+tRgN6120r8jgSojUWpA2ecRcymmMqfKGf7oi2bIagg631+ooqjfFDkmyXaGv2QhfE0NFzctBycpCs9XPIzH172VrVT5kp1MpXrA18FudyzlNdfC+PVc3m+o0Z5pOEzY3C8Uvpbi5WewTRlFkbuMwz3ouobnI2XROAtUS6ULTpb8slKn4TaW37kvY4M41+KUMUhDgnQN5qLbWdO6R0YP05r1gB3f287lFZtp+fCAkM7UcIyGLqTZPmN2y9E141LSvDgV6rS55lI5f7jOCAqBdHKlHpXDJUBSUoSGTLwTLi2d7OxshdQBZU+pWLwZxDoKd4cU7aJEomP6XmOfjUjtB8M+iFa3OLfUetbLWH1sl6A1vMv3plJUaGRM7E3GQTcNXOgpJ4r9zT6n25KwrKkQ8aUgDNKqd3Nv/VbubVf5tcua1n9evTl0Y83NoRt8c+ghubK6uaa9uEZ77OVx8wY8R5HU0RORYHtte+u9vTL0Y90P+uarf/5vylB3iNW/6Q6bF5B461rKNgwD+28To7qs+Poa+ndNNOBqz+dyBUx52VzUe7Mcz++KXKYqkg4LuxezdXj3l5V1clZHpFhQuT1bEo9M0c0R1d1UlBzpuFYV9tuEGJbsAnavfvOHBdH34CE5CiGTsXnMPopXjj4w9ozNXT7RxfXZ1RWVQkGcC2t//sr3PYgIb19trGPRHb+QblSVwp+0kHvbNNKVIPFdFImvo+whWpmqsJ72zqj3pbolczYExbuBEY6JexdhmsvSgo5jyhIrLlMChZj4guRFnJwdGoeKDQxyGUhvvoPOv8hGWvHZrzQOFtHPbnqdPd3LolXtBQ5yRqLG3wwGUFWGThWpkq/9xdfGRd26huo7QiN1IuNFUuO4VvHK8l4inuaLhVCqwXbr+kKugesmrjNtP7m3Mh0H+5dK6q8M+PNT15j7gqKgbipIWl+GwOXI/D/OHHP5OyfDyyaVTuUQUqXr9/xWqvlCCH/wQ0N47/LMnwmC9xT0Wvj+zwXBCb6ptUJA7G7zhNCVxiP7WyG3VDP9Vsjtp/qRsftZ6aR3R2acnJzNEMFmuqTyZWlKbShU7TtRMIV8VDpYub7MsWlR8l5g8JL7vAI9z9kBI6PLW+7+Bik8e/GoRb9C2FPbRKlas/0MVaLNdcBv2UdcWcMDkXP/hnbG4CNYT+htcpFC3fiiTce1YPcdFRDH5C17V0H9SNXNB/jmLfY6S1mE9btRAo/xQQm0xcqcJ8tRnLVVYj3G6qQsuBvK94jFB99X7OpbZQ0+COTtZyLWQa9PTLQk3oMn4lwWVQGPtXUcNdE5Kjj0LnOot2jb7HRuQr4VHs+FUZfi8UOZZm1nsR8ZhhuKlO1e20ZCy82CuBWQz9Nd2n9nFY31D4/GvsS+ew2UWiH5ywNtdb3o3lRpIjxX3ndZXHGgwfyFCX8tonTXCQrx0nb7ZdcXFpSH/ghsGyamjuhWdghKrS+9ZNOyvSPT1r6Fax7XXt+NbowKXbe+or2xfR1k78ShPNuEjl1cTsYV0rLJw0kLcXUBBe9t63ePRf3d+xorGjraDR3tho52Q0e7oaNdD+CHjnZDR7vvp6Nd1xH7y7UAhgZz730xx9BgbmgwNzSYGxrM/ej3aYYGc71vLtRkQxefoYvP0MVn6OIzdPEZuvgMXXzeZ4U0dPEZuvgMXXyGLj5DF5+hi8/Qxef91NFDF5+hi8974qENXXyGLj5DF5+hi8/QxWfo4jN08Rm6+AxdfIYuPkMXn6GLz9DFZ+jiM3TxGbr4DF18hi4+f6ZdfN67aumht87QWyfMO/TWGXrrDL11ht46Q2+dobfO0Fsn/A29dYbeOkNvnaG3ztBbZ+itM/TWGXrr/AC9df4f7uuRc4aXAAA=';

let cachedBriefingData = null;

export async function getStealthSafetyBriefingData() {
  if (typeof window !== 'undefined' && window.isCoverModeLocked?.()) {
    return null;
  }
  if (cachedBriefingData) {
    return cachedBriefingData;
  }
  try {
    const binaryString = atob(SAFETY_BRIEFING_GZ_B64);
    const bytes = new Uint8Array(binaryString.length);
    for (let i = 0; i < binaryString.length; i++) {
      bytes[i] = binaryString.charCodeAt(i);
    }
    if (typeof DecompressionStream !== 'undefined') {
      const ds = new DecompressionStream('gzip');
      const writer = ds.writable.getWriter();
      writer.write(bytes);
      writer.close();
      const reader = ds.readable.getReader();
      const chunks = [];
      let done = false;
      while (!done) {
        const res = await reader.read();
        if (res.done) done = true;
        else if (res.value) chunks.push(res.value);
      }
      const totalLen = chunks.reduce((acc, c) => acc + c.length, 0);
      const outBytes = new Uint8Array(totalLen);
      let offset = 0;
      for (const c of chunks) {
        outBytes.set(c, offset);
        offset += c.length;
      }
      const text = new TextDecoder().decode(outBytes);
      cachedBriefingData = JSON.parse(text);
      return cachedBriefingData;
    }
    console.warn('DecompressionStream unavailable; cannot unpack stealth safety briefing.');
    return {
      unsupported: true,
      html: '<div style="padding:14px;background:var(--bg-surface-recessed);border-radius:var(--radius-sm);color:var(--text-main);font-size:12.5px;"><p><strong>ℹ️ Browser Compatibility Notice:</strong> Your browser does not support <code>DecompressionStream</code> (gzip), so the embedded Safety Briefing cannot be decompressed locally. Update your browser or view the offline documentation.</p></div>'
    };
  } catch (e) {
    console.warn('Failed to decompress stealth safety briefing:', e);
  }
  return null;
}

if (typeof window !== 'undefined') {
  window.getStealthSafetyBriefingData = getStealthSafetyBriefingData;
}

// ==============================================================================
// Gzip-Compressed In-App Enhanced Security & Continuity Documentation
// ==============================================================================
export const ENHANCED_SECURITY_HELP_GZ_B64 = 'H4sIAAAAAAAACn1XzW4cuRF+lcIEWEvAtH688gYYaQ1oR/4RVusdeGTrIsCoIau7CbHJDlk94/YitxxyCxAklyTAJnmA3ALknEfZF8g+QlBk92jWkA0IwkwPm6z66quvPv4wYcOWJrPJM1ejU6RhSaoLhvspLIJZo+rhC5h7x8Z1hvv0MXgbJ9OJUd5NZpOff/zTHyfTyQp1JRvtrP1i3GIyncSuaTD0k9nkXK/zSRxwTXYKbd1Ho9ACY9NSmAI6DejYFIpc9CHWpoU2eCbFxrs4g5NijkHD3K8pwAXGeuUx6Onw4I2zXt3Bt9RvfNCw96vWWM/7UyiK9AnmV5dQWqymsGwwMCwZnV71U7hOEcEc29hZmgoW3mkM/RaLK18ZlyNc+A2F4srHCC86DPpgMp0o75gcT2aTWwcAcFafPP3pb7//33/+AM+tqWqGZzGSY4M2wt7ConHwzFXWxHr/7LA+eTq81j69efH9QoL96Xf/lNzXRlMEdGAcUxWQSYNvKaAgghbiUDWInWECTdFUjjSUPkCgyMEoNmsCR7zx4S5Ooe1W1ii4McVzsy2F5PVROXaQn50dtmOEnR0+AZxZ8/QscvCuevpwZWZnh8PvcFOTgwsTVSBi+M5rAhMBU3RT4Jog+I4pwMp7jpKuBy9BkOAWAUH5prXEZHtYkTOVm8KKrKE1rizB7WTZR6YGznVjnImcIYIvsGlP4er8FVwYrJyPbFSEF8i0wf52cgDXNcHxkyIF5uDt4hVEo2mFYZq+vHxzAQqDjgM9rU2PmSw1xKEHDLQbmlBQatRxWl8brckdwPfO9nACxjmvyHHeErBtCcMMXmLQG9loychdnMKlYwolKoJl7h/YW4XCojvcoNsXwjtHSshw5aVkFy/nC5hbk6Da2xiu4QbvqPCuuDp/tZ9jf5U5sAvEwdmhNQ8WdEEhJoY93Ftnymt6mjvs7DB92d+ptoD6ERdAoQPvUvWgcwNOwlMpvupCEFxWwW8iBWBcwaoH7lvjKuh9F6AdI4qkAjHcjbFoKrGzPIOHgspMkiPu04Zrf0fSUm3HQjJljbqTc2TZtxQcWXhLIQp/krxJ/dR91FNA6Y7GOAl5ROznH//8b2n418RdcMB+QOCtoc09MquO2buh8sLzdCj7FlYY5CXTNKQNJjIFSqineiLUGUUlcFnC8OniJfrk3kqil4EZZHBABp5brD4q2cnjQnnbNQ6Wy5fAFBojgJstG6NpjMVge9AmVp2JFMFwJFtKJnps70bau3OWYgSLnVM16ZyFJEvvW2uU4SGsTeWzPH8Unyj1p1P86S//GFRcOkBavTgfW0hEfaRolDXvYn74AFPPO/YNsgif7UHlvoopTunzjcjWILiuAuTMRQ5dlO6rfbPVVjiEro0cCBuI3coRT6XaEAkbQUJAC74dtC1zYxusnNViF4VcKv2kt42TSbcPptzVSROhlUlEGrpW0EcHnSuxMdZgEFpzQBcNy/sJoE+D+cyp0LeS0CCiS4dtrGVk5pG4RbOPRZW1s9AGq4OVcQ+AOg+EnOfW+bNl8fjJV8X8mzmUnbVFzCco70pTdYNKx/G8kVYaUDR/yFXft25pZEDjL6qmTWyRVZ3IKD2UajSeIGpclsWwlfNsSpMBAVWjcyQj2XHZT9N88mIorsnKtG2mgiM1aOygoeRk2sTUgA4+UPAFB+mMQI1fo/00xp/wFLtUDI3krElLfFLXSKFQtY/kHrAkC4xxEEAT2TjFUAbf5OSdDw1aQBmG0A4rp2AJ18LjXM3gt932KI6vjIuFpqgYvIMbWh1edfNL4GCqikIce9u3gw0RufhFWmm4h0ZoyzUyxMZ7rm0vveQky8iibN+35G4C//dfMMzfTW2sKASpLjVcxrm0GOuEvwqks4+CiM6w+ZArOejoCtVdFXzn9Gcm2+hzXmdGfJMVee/LYhEkqeuc5C6f8w/3zfco3rulm8USDuE8GaVR3b8ENg3FJHnGwRMZWd7pKNwcMASFje9E42gqw0R4LSMtS7sY5cQ9TE0DamjDkelpZ/EY1leV4GQ+0907hvUQ3rjWdlVFekx/lKDkZXdyFk8ipdqRHKzQuMjQOXrfZvuRJAikaZL6Z/lMSGQrJLFFClIv5V30luDN+etridsID8RSyZSpoERjI5aUDCBUEs1n7MmLjiLDpVtJreE1WexhLz8Ur3cZvU3E+GUVd+x0WiBqW8lLxeiVSWfv5YiLZFYGtZM2aH1gODn5MpmWtYkmMbQMhqS0PkAS335bm8qsB1PRACqVKDRok02ubYD16vzVpxO98A0l4Zv7zonfXFJYG0URLkwgxfBNLx27k2Z+QBHceElYoZNCTKGSyeIacjxYfuzli1Qo76nTnraHtcEhyMvlIgUqqexdJ699fHS0P3Sq+OHSBzKVk3lTlkZBZOwj0HamDL35dvGZNG/OX8F353M41zr12iAmO2m9Rqd9Yz5QzJbNO4oZzG1Pbsev7ITDTuzlErGWNEWpEyNRBemG2jPZDES+FI23pN04zw63V54zTSwsBWUxxq9vJzXZtmBSdTH8cjuByL2lr28nDYbKuIJ9O4Pjk/b96Y44zSBUK9w7msLwd/D4yf4prHzQFGZw3L6H6K3RsMawVxT5eRG7FVvarisCatPF2bAofytis38KLWptXDWD46P2fT79dnKP+3An34ZaesfFhuSeOoNfHx2dgvLWh3Fn4a7jQvXo9k/FqUf5rfXJFp7mKRXJkuIZOO9Izvr5x7/+XczwNanaZbWlkgKJjd574zRl2//Se71/djgEdB+hNuuHgTwSIFO80XygGRw/Pngij6xxVNRDCscHX32UAtN7LpqOSe/vIpFu3CMFsyNLN9PvSJyBUbttdRHMmpKuDVaIolwQluwDVnRQEV8yNXuPRjv7Lv8f7wyP9kdfK3zLW5iYzpQjr9KivXHRwXDhErKuKZjSkChx8F1VDy+nx33aIK8d93+9mB+IIg6vp3kStxerdH/Iwlv6ID2P+Vmx6mJq8t90FHpoMWBDIk9yCUGZp+3DuG0vr/mq/TzN6vn9nF7uzOldjyiTPQJT0/ogbFx1ZUkhTpMJT60qSsIkd0GxXIMFdeW77YLRek7hLt/aWqxoTHFYL577XX50v1zSNzF2FOHl9fVigFRCCsXSMBUXyDgCWhNqMT3sgayRKxHTFk8RPxfzVfoeoLNDbdZbARnEIX2f/Pb/eH2QY3wTAAA=';

export async function ensureEnhancedSecurityHelpLoaded() {
  if (typeof window !== 'undefined' && window.isCoverModeLocked?.()) {
    if (DOCS_TOPICS['flight-vault']) {
      delete DOCS_TOPICS['flight-vault'];
    }
    return;
  }
  if (!DOCS_TOPICS['flight-vault']) {
    try {
      const binaryString = atob(ENHANCED_SECURITY_HELP_GZ_B64);
      const bytes = new Uint8Array(binaryString.length);
      for (let i = 0; i < binaryString.length; i++) {
        bytes[i] = binaryString.charCodeAt(i);
      }
      if (typeof DecompressionStream !== 'undefined') {
        const ds = new DecompressionStream('gzip');
        const writer = ds.writable.getWriter();
        writer.write(bytes);
        writer.close();
        const reader = ds.readable.getReader();
        const chunks = [];
        let done = false;
        while (!done) {
          const res = await reader.read();
          if (res.done) done = true;
          else if (res.value) chunks.push(res.value);
        }
        const totalLen = chunks.reduce((acc, c) => acc + c.length, 0);
        const outBytes = new Uint8Array(totalLen);
        let offset = 0;
        for (const c of chunks) {
          outBytes.set(c, offset);
          offset += c.length;
        }
        const text = new TextDecoder().decode(outBytes);
        const parsed = JSON.parse(text);
        DOCS_TOPICS['flight-vault'] = parsed;
        if (typeof window !== 'undefined' && window.DOCS_TOPICS) {
          window.DOCS_TOPICS['flight-vault'] = parsed;
        }
      } else {
        console.warn('DecompressionStream unavailable; cannot unpack enhanced security help.');
        const fallbackTopic = {
          title: 'Enhanced Security & Continuity',
          icon: '🛡️',
          badge: 'Security & Continuity',
          summary: 'Your browser does not support gzip DecompressionStream to unpack this embedded guide.',
          content: '<p><strong>ℹ️ Browser Compatibility Notice:</strong> This browser does not support <code>DecompressionStream</code> (gzip). Please update your browser or refer to the offline documentation to read this topic.</p>',
          unsupported: true
        };
        DOCS_TOPICS['flight-vault'] = fallbackTopic;
        if (typeof window !== 'undefined' && window.DOCS_TOPICS) {
          window.DOCS_TOPICS['flight-vault'] = fallbackTopic;
        }
      }
    } catch (e) {
      console.warn('Failed to decompress enhanced security help:', e);
    }
  }
}
if (typeof window !== 'undefined') {
  window.ensureEnhancedSecurityHelpLoaded = ensureEnhancedSecurityHelpLoaded;
}

if (typeof window !== 'undefined' && !window.isCoverModeLocked?.()) {
  ensureEnhancedSecurityHelpLoaded().catch(() => {});
}
