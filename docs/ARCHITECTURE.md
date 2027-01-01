<p align="center"><img src="../web/img/wgopilot-crest.jpg" alt="WGOPilot™ Crest" width="96"></p>

<h1 align="center">WGOPilot™ Architecture &amp; Network Engineering Reference</h1>

<p align="center">
  <a href="../README.md">🎛️ Main README</a> •
  <a href="./USER_GUIDE.md">📚 User Guide</a> •
  <a href="./ADMIN_GUIDE.md">🛡️ Admin Guide</a> •
  <a href="./QUICK_REFERENCE.md">⚡ Quick Reference</a> •
  <a href="#8-resilient-transport-privacy-standby--system-capsule-architecture">🛡️ Privacy &amp; Continuity Architecture</a> •
  <a href="./ARCHITECTURE.md">📡 Architecture</a> •
  <a href="../CHANGELOG.md">📝 Changelog</a> •
  <a href="../LICENSE.md">🔒 License</a>
</p>
<div align="center">
<details>
<summary><sub>🌐 Language (20 — incl. 3 RTL) ▾</sub></summary>
<p align="center"><sub>
🇺🇸 English • 🇪🇸 Español • 🇫🇷 Français • 🇩🇪 Deutsch • 🇧🇷 Português • 🇵🇱 Polski • 🇺🇦 Українська • 🇷🇺 Русский • 🇹🇷 Türkçe • 🇸🇦 العربية • 🇮🇷 فارسی • 🇮🇱 עברית • 🇮🇳 हिन्दी • 🇻🇳 Tiếng Việt • 🇹🇭 ไทย • 🇮🇩 Bahasa Indonesia • 🇲🇲 မြန်မာဘာသာ • 🇨🇳 中文 • 🇯🇵 日本語 • 🇰🇷 한국어<br>
<em>In the Web Cockpit &amp; Knowledge Base (<code>#/help</code>): click <strong>🌐 EN</strong> in the top bar to switch among 20 languages (1 built-in English + 19 downloadable packs, including 3 RTL: Arabic, Persian/Farsi &amp; Hebrew).</em>
</sub></p>
</details>
</div>

---

This document details the internal packet-routing, zero-leak control-plane, concurrency locking, firewall, cryptographic, storage isolation, and RPC architecture of **WGOPilot™** (`bin/wgopilot`) across OpenWrt® `21.02` through `25.12`.

---

## 1. Dual-Protocol Tunnel Engine (`wgopilot` + `tun_ovpn`) & Storage Layout

**WGOPilot™** runs WireGuard® and OpenVPN® behind a single firewall zone, Kill Switch, and routing table, with sub-second standby failover and packed `/tmp` caches.

WGOPilot™ operates a unified control plane supporting two data-plane engines that share the same firewall zone (`wgopilot`), Strict Cabin Seal (Kill Switch), and Policy-Based Routing (PBR) tables:

1. **Primary Kernel WireGuard® Engine (`wgopilot`)**:
   - Configured via OpenWrt® UCI (`network.wgopilot`, `proto='wireguard'`) using ChaCha20-Poly1305 in kernel space, with a universal **`MTU=1350` default** (`DEFAULT_WG_MTU=1350`, `1310B` TCP MSS clamping) to prevent fragmentation drops across PPPoE, Double-NAT, and cellular links.
   - Default route installed at metric `50` (with native WAN at metric `10` when disconnected or suppressed via PBR when active).
   - **Warm Standby (`helpers/standby_manager.sh`)**: Pre-stages a secondary peer configuration in `/tmp/wgopilot_standby.conf` (and `wg_config/standby/`) so Autopilot or `wgopilot standby swap` can execute sub-second endpoint/key swaps via atomic `wg set wgopilot` without tearing down the interface. Features a **Mode-Aware Standby Selector (`STANDBY_GATE`)**:
     - *Auto-Follow (`STANDBY_MODE="auto"`)*: Automatically tracks closest alternate regional pool domain (in *Pool* mode) or benchmarks 2nd-fastest standalone server (in *Server* mode).
     - *Provider Pool Mode (`STANDBY_MODE="pinned_pool"`)*: Pins one of Top 5 regional city pool domains.
     - *Fastest Server Mode (`STANDBY_MODE="pinned_server"`)*: Pins a specific standalone individual server from the city's separate server cluster.
     - *Static Config Mode (`STANDBY_MODE="pinned_conf"`)*: Pins an uploaded backup profile (`conf:<filename>.conf`).
     - *Non-Blocking Unpinning*: Clearing pin immediately re-arms Auto-Follow standby in background (with 5-second non-blocking timeout cap so RPC/UI never hangs) and restores `STANDBY_MODE="auto"`.
   - **Custom `.conf` Dual-Unreachable Safety Net & Continuous Auto-Retry (`helpers/autopilot.sh`):**
     - Autopilot audits tunnel handshakes every 5 minutes (`--silent`).
     - If active profile fails handshake, auto-fails over to pinned standby `.conf`.
     - If *both* Primary and Standby profiles fail handshakes:
       - Keeps Cabin Seal locked (`STRICT` mode blocks all plaintext leaks).
       - Keeps interface up to **continue auto-retrying every 5 minutes**.
       - Logs `CONF_DUAL_DOWN` to `/tmp/vpn_autopilot.log` and syslog, and dispatches rate-limited alert.
       - As soon as either profile responds again, Autopilot automatically restores the tunnel, clears outage state, logs `CONF_RESTORED`, and dispatches a **VPN Tunnel Restored** recovery notification.
2. **On-Demand OpenVPN® Engine (`tun_ovpn` via `helpers/openvpn_engine.sh`)**:
   - **On-Demand Packaging**: `openvpn-openssl` and `kmod-tun` (~450 KB) are installed only on demand (`pkg_install` via `apk` or `opkg`) after verifying $\ge 3\text{ MB}$ free flash headroom.
   - **Profile Sanitization**: Uploaded `.ovpn` profiles are sanitized to strip desktop-only directives (`block-outside-dns`, `register-dns`, `ip-win32`, `route-method`, `service`) and bind explicitly to `dev tun_ovpn` (`dev-type tun`).
   - **Autopilot Stealth TCP `:443` Failover, 30m UDP Failback & Reboot Persistence (`helpers/autopilot.sh` & `helpers/init_wgopilot.sh`)**: When upstream Wi-Fi blocks outbound UDP (`100%` WireGuard® handshake loss), Autopilot automatically transitions to `tun_ovpn` using `proto tcp-client` on port `443` (`STEALTH_FALLBACK_ACTIVE=1`), and probes the primary WireGuard® UDP endpoint every 30 minutes (`1800s`, timestamped in `/tmp/wgopilot_stealth_probe.ts`) to automatically fail back to WireGuard® once UDP recovers. Across router reboots, `init_wgopilot.sh` checks `ACTIVE_TUNNEL_PROTO=ovpn` and `STEALTH_FALLBACK_ACTIVE=1`, restores the active Stealth `:443` tunnel via `WGOPILOT_STEALTH_FALLBACK=1 openvpn_engine.sh --up`, and safely falls back to `connect_vpn` (WireGuard®) plus Warm Standby refresh if OpenVPN® boot restore fails.
   - **WireGuard® ↔ OpenVPN® Cross-Switching Safety**: Before disconnecting an active WireGuard® interface, `helpers/openvpn_engine.sh` validates the `.ovpn` profile (`validate_vpn_profile_file`) and pre-validates Hardware Vault credentials (`ovpn_<provider>_user` / `ovpn_<provider>_pass`), locks Cabin Seal (`set_killswitch_state 1`), `enforce_no_isp_peerdns`, `apply_dnsmasq_wan_leak_shield`, and `apply_ks_conntrack_guard`, snapshots the active WireGuard® session state for rollback, and ensures Priority `988`/`991` Table `100` inbound server routes remain pinned before bringing up `tun_ovpn`.
   - **15-Minute Router System Health Monitor (`SYSTEM_HEALTH`)**: `autopilot.sh` checks every 15 minutes (`/tmp/wgopilot_syshealth_check.ts`) that `rpcd`, `uhttpd`, and `dnsmasq` are running (auto-restarting stopped daemons) and monitors `/overlay` and `/tmp` usage (`>= 90%`), dispatching `SYSTEM_HEALTH` alerts with a 6-hour (`21600s`) per-target cooldown.
3. **Small-Flash, Low-RAM & Auto-`.gz` Web Assets**:
   - **Packed Cities Cache (`cities_by_cc.txt`)**: Country city catalogs in `/tmp/wgopilot_cache` are packed into a single consolidated `cities_by_cc.txt` file (~2.4 KB instead of 130 separate 4 KB `tmpfs` RAM pages), preventing memory fragmentation on 128 MB RAM routers.
   - **Inactive Relay Cache Auto-Pruning**: Relay caches for unselected commercial providers are automatically pruned upon provider switch, reducing volatile `/tmp` RAM consumption by `-88%`.
   - **Pre-Compressed `.gz` Web Assets (`setup_compress_web_assets` in `bin/setup.sh`)**: Pre-compresses `.js`/`.css` assets to `.gz` siblings when `nginx` is active (deleting raw files only when `nginx` `gzip_static` and `--gzip-only` are both explicitly active) and removes `.gz` siblings under `uhttpd` to recover ~600 KB of `/overlay` flash.

4. **Executable & Profile Directory Hierarchy (`bin/`, `wg_config/` & `helpers/aliases.txt`)**:
   ```text
   wgopilot/
   ├── install.sh                # Root one-command installer
   ├── VERSION                   # Semantic version file
   ├── LICENSE.md                # Dual License Agreement
   ├── README.md                 # Main overview
   ├── bin/
   │   ├── wgopilot              # Main CLI & Cockpit executable (linked to /usr/bin/wgopilot)
   │   ├── setup.sh              # System dependency & UCI/RPCD provisioner
   │   └── uninstall.sh          # Clean uninstaller
   ├── docs/                     # Markdown documentation suite
   ├── helpers/                  # Modular POSIX sh subsystems, aliases.txt, airports.txt & providers/
   ├── luci/                     # LuCI Makefile, menu.d JSON & controller
   ├── rpcd/                     # Native ucode RPC plugin, 21.02 shell bridge & ACLs
   ├── web/                      # Zero-dependency SPA & inline Avionics SVG icons (web/js/theme_icons.js)
   └── wg_config/                # Isolated provider & custom profile directories
       ├── {nordvpn,surfshark,mullvad,proton,pia,standby}/
       └── custom/
           ├── outbound_vpn/     # User-imported custom outbound VPN client profiles (.conf / .ovpn)
           └── inbound_server/   # Generated Inbound WG Server (wgserver) peer .conf files
   ```

---

## 2. Routing Tables, Zero-Leak Control Plane & Split-Tunneling Architecture

Linux Policy Routing Table `100` separates ISP bypasses and router recovery traffic from encrypted tunnel routes so LAN clients stay blocked on tunnel drops. This section also covers the 2-file provider contract and port forwarding.

```mermaid
flowchart TD
    LAN["LAN / Wi-Fi Client Packet"] --> PREROUTE["PREROUTING: Check Bypass Rules"]
    PREROUTE -->|"Device IP in PBR or Guest Interface"| RULE85["ip rule prio 85/90 -> Table 100 (Direct WAN + DNS DNAT)"]
    PREROUTE -->|"Dest IP in @wan_bypass_v4 / @wan_bypass_cidrs"| MARK["Set fwmark 0x100 -> ip rule lookup 100 (Direct WAN)"]
    PREROUTE -->|"Standard LAN Traffic"| VPN["Main Table (Metric 50) -> wgopilot / tun_ovpn"]
    VPN -->|"Cabin Seal STRICT & Tunnel Down"| DROP["Firewall Zone REJECT/DROP + Conntrack Flush (Zero LAN Leak)"]
    CTRL["Router Control Plane (fetch_api.sh / DoH / Endpoint Pin)"] -->|"Tunnel Stalled & Cabin Seal STRICT"| T100["Router OUTPUT Socket + Table 100 / Ephemeral /32 WAN Route"]
```

### Policy-Based Routing Table `100` & Asymmetric RP Filter
- **Routing Table `100` (Direct WAN Bypass)**:
  - Populated with the physical WAN gateway (`ip route replace default via <wan_gw> dev <wan_dev> table 100`).
  - **Loose Reverse-Path Filtering (`rp_filter=2`)**: Enforces `net.ipv4.conf.all.rp_filter=2` so asymmetric split-tunnel and multi-interface packets are never silently dropped by the kernel.
  - **Interface Bypass** (`helpers/split_tunnel.sh`): `ip rule add iif <dev> lookup 100 priority 85`.
  - **4-Policy LAN Device Routing** (`helpers/split_tunnel.sh` & `helpers/lib/firewall_and_ipv6.sh`):
    - `VPN Encrypted` (`vpn`, default): Packets route through `wgopilot` / `tun_ovpn` at metric 50.
    - `Direct WAN Bypass` (`wan` / `/etc/wgopilot_devices.conf`): `ip rule add from <lan_ip> lookup 100 priority 90`, paired with `wgopilot_bypass_dns_dnat` so bypassed LAN clients resolve DNS directly without leaking non-bypassed queries.
    - `VPN-Only Strict` (`vpn_only` / `/etc/wgopilot_devices_strict.conf`): Enforces a dedicated per-device forwarding drop rule blocking IPv4 and IPv6 MAC-matched (`ether saddr` in `fw4`, `-m mac --mac-source` in `fw3`) LAN-to-WAN egress if the VPN drops, even when global Cabin Seal is disarmed.
    - `Internet Paused` (`block` / `/etc/wgopilot_devices_blocked.conf`): Injects IPv4 and IPv6 MAC-matched forward drop rules across both VPN and native WAN interfaces to quarantine misbehaving devices or enforce daily **Scheduled Bedtime Pause** curfews (`DEVICE_BEDTIME_SCHEDULE` / `DEVICE_BEDTIME_IPS`).
    - All 4 policy assignments persist across sysupgrades, backups, and Travel Capsules.
  - **Domain & CIDR Bypass** (`helpers/domain_bypass.sh`): `dnsmasq-full` populates `inet fw4 wan_bypass_v4` (`nftset` on OpenWrt® 22.03–25.12) or `ipset wan_bypass_v4` (OpenWrt® 21.02 `fw3`). Matching packets receive `fwmark 0x100` in `mangle_prerouting` and route via `ip rule add fwmark 0x100 lookup 100`.
- **Overlay & 4-Door Inbound Travel Server Coexistence (`100.64.0.0/10`, `wgserver` & `ovpn_server`)**:
  - Preserves Tailscale® (`tailscale0`, routing table `52`), ZeroTier® (`zt+`), Inbound WireGuard® (**Door 1:** `wgserver` `10.10.10.1/24` UDP `:51821` + **Door 2:** Stealth UDP `:443 -> :51821`), and Inbound OpenVPN® Travel Server (`ovpn_server`: **Door 3:** `tun_ovpnsrv_tcp` `10.10.21.0/24` Stealth TCP WAN `:443 -> :11940` and **Door 4:** `tun_ovpnsrv` `10.10.20.0/24` Fast UDP `:1194`), verified end-to-end by **4-Door Self-Test** (`testInboundDoors` / `wgopilot server --test-doors`) and featuring **`renameServerClient` (`✏️ Rename Client`)**.
  - `ensure_wgserver_routing_rules` installs deterministic priority `988`–`995` rules (`988` WAN subnet -&gt; Table `100`, `989` server subnets -&gt; `main`, `990` WAN IP -&gt; Table `100`, `991`/`992` `iif lo` source-port rules for `wgserver` UDP and OpenVPN® UDP `:1194` / TCP `:11940` -&gt; Table `100`, and `994`/`995` direct LAN/WAN forwarding when `SERVER_DOUBLE_HOP=0`), guaranteeing full **Double-Hop (`SERVER_DOUBLE_HOP=1`)** compatibility while keeping inbound handshakes pinned to physical WAN.
  - **6-Topology WAN / IPv6 Probe & 7-Provider Dual-Stack DDNS**: `probe_physical_wan_public_ipv4` binds strictly via `--interface "$wan_dev"` with Table `100` source-IP pinning and DNS-free raw-IP (`1.1.1.1`/`1.0.0.1`) fallback; `is_public_routable_ipv4` rejects RFC1918, CGNAT `100.64.0.0/10`, and active VPN exit IPs; `detect_wan_ipv6` captures Global Unicast IPv6 (`2000::/3`); and `format_wg_endpoint_host` wraps raw IPv6 literals as `[IPv6]:Port`. `update_ddns` (`helpers/settings_api.sh`) updates 7 dual-stack providers (`duckdns`, `noip`, `dynu`, `cloudflare`, `freedns`, `custom_url`, `openwrt_ddns`) over physical WAN.
  - **Travel Guardrails & Peer Split-Tunneling**: `detect_active_wgserver_admin_peer` arms **Travel Self-Lockout Guard** to prevent pausing, deleting, stopping, re-porting, or LAN-isolating an active admin tunnel; `split_tunnel.sh` and `network_advisor.sh` include inbound travel peers in Split-Tunneling and the Live Traffic Inspector.

### Regional City Domain Pools, Workload Optimizer (`helpers/optimizer.sh`) & Provider Adapters
- **Regional City Domain Pools (`pool`) & Provider-Aware Gate Mode**: **`pool (Regional Pool)`** is **`🟢 OPTIMAL`** and the primary recommended default for `streaming` and `wholehome` on pool-capable providers (such as `NordVPN®` `*.wg.nordhold.net` and `Surfshark®` `*.prod.surfshark.com`) in the `standard` group. `getAllowedGateModes` (`web/js/catalogs.js`) enforces provider-aware Gate Mode options: **Surfshark® Standard** automatically offers **Provider Pool (Auto)** (`pool`) & **Static Config Mode** (`custom`), while **Static IP** (`static`) / **MultiHop** (`double_vpn`) and **NordVPN®** offer **Fastest Server** (`server`) & **Manual** (`manual`). A City/Country Pool is a separate provider-managed server pool behind a load-balanced / double-NAT ingress gateway, reachable exclusively via its pool domain (the gateway dynamically assigns the backend pool server; individual servers inside a pool cannot be picked directly), whereas each city's Individual Servers list is a completely separate cluster of standalone servers. At connect time, `common.sh` + `api_get_city_pool` resolve the pool domain via DNS and pair the pool-assigned IPv4 ingress gateway with its exact matching Curve25519 `PublicKey`. OpenWrt® stays locked onto that single unchanging gateway IP for the entire session (zero mid-movie IP shifts), guarded by **Active Stream Guard (`STREAM_GUARD_KBPS=1500` / `12 Mbps`)** and multi-metro **Warm Standby** failover; on cold-boot or DNS rotation of a pool domain, `autopilot.sh` refreshes `get_city_pool` to pair the resolved IPv4 with its verified `PublicKey` before re-binding (deferring to Warm Standby if unavailable).
- **5 Workload Profiles & Bidirectional `FLIGHT_PRESET` Sync**: `optimizer.sh` persists sysctl tuning to `/etc/sysctl.d/99-wgopilot-tuning.conf` (RAM-scaled socket buffers `4 MB`/`1 MB`, `RPS`/`XPS`, `nf_conntrack_max`, default `MTU=1350`) and stays bidirectionally synced with the 5 Cockpit Flight Mode Presets (`FLIGHT_PRESET`: `streaming`, `gaming`, `p2p`, `privacy`, `wholehome` — with `standard` accepted as an alias for `wholehome`). `wholehome` audits the 5 core whole-home stability pillars without forcing domain bypass injection; `privacy` accepts Provider DNS, active `DNS_SHIELD_MODE`, or any custom privacy DNS (Quad9®, AdGuard®, Cloudflare® Security, Mullvad®, NextDNS®, Control D™). Official Workload Profile & Flight Wizard values (`KEEPALIVE` `15s`/`25s`, `LOAD_THRESHOLD` `50%`/`80%`, `MAX_LOSS_PCT` `15%`/`40%`, `MAX_RTT_MS` `250ms`/`450ms`, and all 5 `FLIGHT_PRESET` modes) classify as **🟢 Recommended** (`[=]` in CLI).
- **2-File Dynamic Provider Plug-In Model (`helpers/providers/<id>.sh` + `web/js/catalogs.js`)**:
  - Core WGOPilot™ scripts (`common.sh`, `autopilot.sh`, `standby_manager.sh`, `leak_test.sh`, `benchmark.sh`, `build_cache.sh`, `lookup_city.sh`, `settings_manager.sh`, `settings_api.sh`, `maintenance_api.sh`, and `rpcd`) query provider capabilities dynamically through `helpers/lib/provider_common.sh` (`provider_dispatch "$@"` / `get_metadata_json`) rather than hardcoding provider IDs.
  - Adding a new built-in provider touches only two files: (1) POSIX `/bin/sh` adapter `helpers/providers/<id>.sh` (see [`../helpers/providers/README.md`](../helpers/providers/README.md)) and (2) declarative UI metadata in `web/js/catalogs.js` (`PROVIDER_BRAND_CATALOG` and `BUILTIN_PROVIDER_CAPABILITIES`, see [`../PROVIDERS_ROADMAP.md`](../PROVIDERS_ROADMAP.md)).
- **Cross-Provider Adapter Enhancements (`helpers/providers/`)**:
  - `mullvad.sh`: **16-Digit Account Number** registration (`/wg/`) persists `MULLVAD_CLIENT_IP` / `MULLVAD_CLIENT_IPV6` in `/etc/wgopilot.conf`.
  - `nordvpn.sh`: **Access Token** key registration and `limit=5000` servers per country (`nord_servers_<cid>_<grp>.txt`) so all regional `*.wg.nordhold.net` pool ingress endpoints and keys are indexed.
  - `surfshark.sh`: `api_get_server_load` resolves active cluster load from IPv4 endpoints via active session/config hostname mapping.
  - `protonvpn.sh`: `standard` server group excludes `-TOR`, `-SC`, and multi-hop (`-[A-Z]{2}#`) relays.
  - `pia.sh`: **Account Login (`username:password`)** registration (`uclient-fetch` fallback on `:1337/addKey`) and full ~95-country ISO code-to-name mapping (`CNAMES`).
- **Automated VPN Port Forwarding (`helpers/port_forward.sh`)**:
  - **Proton VPN® (`NAT-PMP`, RFC 6886)**: Executes `natpmpc` against the VPN gateway (`10.2.0.1:5351` or dynamically detected interface gateway) to lease UDP and TCP ports with a 60-second TTL, renewed every 45 seconds by the background daemon.
  - **Private Internet Access® (`PIA®` HTTPS REST API `:19999`)**: Calls `https://<gw>:19999/getSignature` and `/bindPort`, caches signature payloads in `/tmp/pia_pf_sig.cache` for fast renewals, and automatically refreshes expired credentials from Hardware Vault (**PIA® Account Login `username:password`**).
  - Both install/update `fw4`/`fw3` DNAT rules redirecting incoming traffic on the leased port to the target LAN IP (or router-hosted service) and automatically re-negotiate on server switches.

### Zero-Leak Control-Plane WAN Pinning (`helpers/fetch_api.sh` + Table 100)
When the VPN tunnel is down or stalled and **Strict Cabin Seal** is armed, WGOPilot™ separates **LAN forwarding** from **router-originated control-plane recovery**:
1. **Unconditional LAN & Dnsmasq Seal**:
   - Primary `lan -> wan` forwarding is removed (`REJECT`/`DROP`)—sealing the primary `lan -> wan` forwarding zone by default while leaving custom Guest/IoT firewall zones independent unless explicitly routed—established non-bypassed flows are flushed via `wgopilot_ks_conntrack_guard`, and `wgopilot_dnsmasq_wan_guard` blocks `dnsmasq` from sending unencrypted port `:53` queries out `WAN_DEV`.
2. **Router-Origin Recovery (`OUTPUT` Only)**:
   - To fetch fresh server lists from VPN provider APIs, perform DoH fallback (`1.1.1.1` / `9.9.9.9`), or pin a new VPN endpoint route while the tunnel is down, `helpers/fetch_api.sh` and `resolve_domain_ip` run on the router's own `OUTPUT` socket using Table `100` / `--interface <wan_dev>` and temporary `/32` host routes.
   - An `EXIT INT TERM HUP` trap (`cleanup_fetch_routes`) immediately removes any ephemeral `/32` route upon completion, ensuring LAN client packets can never traverse WAN while Cabin Seal is armed.

---

## 3. Atomic Concurrency Locking, Flash-Wear Guard & Rich Notification Telemetry

Atomic locks prevent concurrent script collisions, diff-before-write checks spare NAND flash, and shadow files handle abrupt power loss. Opt-in alerts and the Support Flight Recorder run with zero telemetry.

- **Atomic Concurrency Locking (`acquire_wgopilot_lock` / `release_wgopilot_lock` in `helpers/common.sh`)**:
  - Uses POSIX-atomic directory creation (`mkdir "${LOCKFILE}.d"`) storing the holder's PID (`${LOCKFILE}.d/pid`) and lock reason (`${LOCKFILE}.d/reason`).
  - Before failing on contention, `is_wgopilot_locked` checks `kill -0 "$lock_pid"` and automatically reclaims stale locks left by crashed processes.
  - Serializes concurrent execution across cron Autopilot checks (`autopilot.sh`), netifd hotplug hooks (`hotplug_wgopilot.sh`), and interactive Web Cockpit / CLI operations.
- **Flash-Wear Guard Engine & OOM-Safe Streaming**:
  - Staging configurations in `/tmp` and comparing via `cmp -s` before writing to `/etc` prevents unnecessary NAND/NOR flash erase cycles.
  - High-frequency telemetry (`wgopilot_self_analysis`, `wgopilot_remote_guard.state`, session caches) and large provider server catalogs (`ensure_relays_cache` for Proton VPN®, PIA®, and Mullvad®) are streamed directly to `/tmp` RAM disk to prevent `ash` memory exhaustion on 64 MB / 128 MB routers.
- **Rich Status Event Dispatch & Auto-Healed `PublicKey` Sync (`helpers/notification_manager.sh` & `helpers/key_manager.sh`)**:
  - Resolves the router's custom `SITE_LABEL` (or falls back to UCI `system.@system[0].hostname` / `/proc/sys/kernel/hostname`) via `get_router_notify_label()` and embeds the Router Name, live **Tunnel Status (`🟢 Connected` / `🔴 Disconnected`)**, and **Cabin Seal Status (`🛡️ STRICT` / `⚪ OFF`)** in every `ntfy.sh`, Discord®, Telegram®, SMTP Email, and Custom JSON webhook payload with 0 KB resident daemon overhead.
  - When `key_manager.sh` detects a rotated server `PublicKey` (`PUBKEY_STALE`), it automatically pulls the updated `PublicKey` from the provider catalog, updates the `.conf` profile, and dispatches a notification reporting whether the automatic key update succeeded or requires user attention.

### Crash-Safe Power-Loss Recovery & Resilience (`wgopilot --recover`)
- **Shadow Configuration State (`/etc/wgopilot/.shadow_good/*.good`) & Write-Ahead Journal (`/etc/wgopilot/.tx_journal`)**:
  - Every valid configuration write creates an atomic verified copy in `/etc/wgopilot/.shadow_good/`.
  - State changes record their intended operations to `/etc/wgopilot/.tx_journal` before applying modifications. On boot or when `wgopilot --recover` is called, broken or truncated configuration files are automatically restored from the verified `.good` copy, and incomplete journal transactions roll back.
- **180-Second Concurrency Lock TTL Guard**:
  - `is_wgopilot_locked` checks PID liveness and calculates directory age using POSIX file timestamps. Lock directories older than 180 seconds are treated as abandoned due to power loss or abnormal process termination, logged, and cleared automatically.
- **Schema Auto-Migration (`CONFIG_SCHEMA_VERSION=2`)**:
  - The configuration subsystem inspects `CONFIG_SCHEMA_VERSION` and migrates older parameter layouts to version 2 automatically without clobbering existing settings.
- **Post-Outage Slow-Modem Clock Recovery**:
  - When ISP fiber/cable modems reboot after power loss, NTP (UDP 123) may be delayed or unreachable for several minutes. WGOPilot™ extracts UTC timestamps from TLS HTTP `Date:` response headers to advance system time, satisfying WireGuard® `TAI64N` timestamp validation.
- **Dynamic WAN DHCP Renewal Route Re-Pinning (`ACTION=update`)**:
  - OpenWrt® `netifd` emits `ACTION=update` during DHCP lease renewals. `hotplug_wgopilot.sh` catches this event and re-pins the policy routing Table 100 default gateway and active VPN endpoint `/32` host route without cycling the tunnel.
- **Flash Headroom Auto-Pruning (`ensure_flash_headroom`)**:
  - Monitors `/overlay` storage and automatically prunes stale cached reports and temporary files before write operations when storage headroom is constrained.
- **Staged Backup Restore Validation & Safety Rollback (`pre_restore_network.bak`)**:
  - Archive uploads and restores unpack into a memory staging buffer in `/tmp`, validate path and file safety, stage UCI network modifications, and preserve `/etc/config/pre_restore_network.bak` so network connectivity can be restored if new settings fail validation.
- **Enhanced Support Flight Recorder**:
  - Diagnostic reports (`/tmp/wgopilot_support_report.txt`) incorporate:
    - **Section 2B**: Shadow configuration, Hardware Vault backup, and profile directory tree status.
    - **Section 5B**: Live `nftables` `fw4` chains, sets, and MSS clamping rules.
    - **Section 5C**: `dnsmasq` resolver wiring, leak prevention rules, and domain bypass sets.
    - **Section 5D**: Inbound `wgserver` and OpenVPN® `tun_ovpn` runtime state.
    - **Report Integrity SHA-256**: Cryptographic hash footer generated over the report content for audit verification.

---

## 4. Firewall Architecture & Drift Self-Healing (`fw4` `nftables` & `fw3` `iptables`)

Side-by-side mapping of each protection to its OpenWrt® `fw4` (`nftables`) and legacy `fw3` (`iptables`) rule.

| Feature | OpenWrt® 22.03 – 25.12 (`fw4` / `nftables`) | OpenWrt® 21.02 (`fw3` / `iptables` + `ipset`) |
| :--- | :--- | :--- |
| **VPN Firewall Zone** | UCI zone `wgopilot` (`device='wgopilot tun_ovpn'`, `masq='1'`, `mtu_fix='1'`) | UCI zone `wgopilot` (`device='wgopilot tun_ovpn'`, `masq='1'`, `mtu_fix='1'`) |
| **Strict Cabin Seal (Kill Switch)** | Removes primary `lan -> wan` forwarding (custom Guest/IoT zones stay independent unless routed); allows `lan -> wgopilot` (plus `mark 0x100` PBR bypass) + conntrack flush | Removes primary `lan -> wan` forwarding (custom Guest/IoT zones stay independent unless routed); allows `lan -> wgopilot` (plus `mark 0x100` PBR bypass) + conntrack flush |
| **Router DNS WAN Shield** | `nft` `wgopilot_dnsmasq_wan_guard` blocks router DNS leaks on WAN | `iptables` `wgopilot_dnsmasq_wan_guard` blocks router DNS leaks on WAN |
| **Transition-WAN IPv6 Guard (`wgopilot_v6_out_guard`)** | Detects `dslite` / `map` / `464xlat` / `lw4o6` WANs and permits only encap (`nexthdr 4`), `464xlat` NAT64 prefixes, active VPN endpoint IPv6, DHCPv6 (`546/547`), and ICMPv6 ND (`133–136`), rejecting other IPv6 egress | Equivalent `ip6tables` transition-WAN outbound guard rules (`_apply_ipv6_out_transition_rules`) |
| **Per-Device IPv6 MAC Drops (`vpn_only` / `block`)** | `firewall_manager.sh` resolves client MAC (`_resolve_client_mac`) and inserts `meta nfproto ipv6 ether saddr <mac> drop` | `ip6tables -I FORWARD 1 -o <dev> -m mac --mac-source <mac> -j DROP` |
| **Domain Split-Tunnel Sets** | `nft add set inet fw4 wan_bypass_v4` + `nftset=/domain/4#inet#fw4#wan_bypass_v4` | `ipset create wan_bypass_v4 hash:ip` + `ipset=/domain/wan_bypass_v4` |
| **Stealth TTL Spoofing** | `/etc/nftables.d/91-wgopilot-ttl.nft` (`ip ttl set <val>`) | `iptables -t mangle -A POSTROUTING -o wgopilot -j TTL --ttl-set <val>` |
| **System Integrity & Drift Repair** | `audit_system_integrity` (`wgopilot drift`) & `repair_system_integrity` (`wgopilot repair-drift`) with `ORPHAN_SUBNET_DEVICE` and `INTERFACE_MISSING` | `audit_system_integrity` (`wgopilot drift`) & `repair_system_integrity` (`wgopilot repair-drift`) with `ORPHAN_SUBNET_DEVICE` and `INTERFACE_MISSING` |
| **dnsmasq-full & Vermagic Diagnostics** | 1-Click `dnsmasq-full` Installer with `nftset` detection & `pkg_install` vermagic diagnostics | 1-Click installer with `ipset` check & vermagic diagnostics |

---

## 5. Hardware-Bound Cryptographic Vault (`helpers/vault.sh`)

PBKDF2 + AES-256-CBC encryption scheme for WireGuard® private keys, provider account credentials (Access Tokens, Account Numbers, logins), and OpenVPN® logins at rest, plus portable shadow backups for hardware migration.

- **Key Derivation**: Derives a hardware-unique encryption key from the router's CPU identifier + physical WAN MAC address + `/etc/wgopilot/vault/.salt` (`0600`) using **PBKDF2-HMAC-SHA256 (20,000 iterations)** *(encrypted `.tar.gz.enc` backup archives use `100,000` iterations)*.
- **Cipher**: **AES-256-CBC** via `openssl enc -aes-256-cbc -pbkdf2 -iter 20000` *(backup archives: `-iter 100000`)*.
- **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**:
  - **Primary Secrets Key Derivation**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) are encrypted with `get_hardware_key()` derived from physical WAN MAC + CPU ID + `/etc/wgopilot/vault/.salt`.
  - **Portable Shadow Key Derivation**: Shadow backups (`/etc/wgopilot/vault/.backup/*.enc`) are encrypted with `get_portable_key()` derived from `PORTABLE_SALT_KEY` + `.salt` alongside a portable hardware fingerprint (`.hw_fp`), enabling disaster recovery snapshots and Travel Capsules across different router devices.
  - **Automated Universal Rebind (`vault.sh --rebind-all`)**: Invoked by `vault_rebind_all_secrets` on backup restore, Travel Capsule recovery, and post-`sysupgrade` / `owut` first boot (`uci_defaults_restore.sh`), re-encrypting all secrets to the host router's unique hardware key.
  - **Cross-Model Hardware Protection**: Backups record `/tmp/sysinfo/board_name` in `/etc/wgopilot/.backup_board_name`. When restored onto a different router hardware model, WGOPilot™ automatically preserves the target router's native physical `/etc/config/network` and `/etc/config/dhcp` interfaces while transplanting all WGOPilot™ settings, profiles, and Vault secrets.
- **Per-File Unique Vault Pointers (`VAULT_MANAGED:<id>`) & Self-Healing Shadow Backup (`/etc/wgopilot/vault/.backup/`)**:
  - Every imported or saved `.conf` file has its `PrivateKey` and `PresharedKey` extracted into `/etc/wgopilot/vault/` (`0600`) and replaced on disk with unique per-file pointers (`VAULT_MANAGED:<id>` -> `conf_pk_<slug>`, `conf_psk_<slug>`). When removing profiles or folders, `--delete-conf-secrets` automatically removes corresponding vault entries.
  - **Inbound Server Master Key & Notification Secrets Custody**: The Inbound WireGuard® Server (`wgserver`) master private key is stored encrypted in the Hardware Vault (`wgserver_privkey`) with automatic transparent migration from `/etc/wgopilot/server/server.key`. Furthermore, all 9 notification credentials (including `NOTIFY_SMTP_USER` when SMTP login differs from `From:`) are encrypted in the Hardware Vault and passed to notification dispatchers strictly via scoped `@env:WGOPILOT_SEC_*` environment variables—guaranteeing zero exposure in `/proc/<pid>/cmdline`.
  - Every vaulted secret is automatically mirrored into `/etc/wgopilot/vault/.backup/` with SHA-256 checksum verification (`vault_read` automatically self-heals from `.backup/` if a primary vault entry is ever missing or corrupted).
  - Secrets are decrypted only into memory when applying UCI/kernel tunnel state or when the user explicitly triggers **`📥 Export .conf (Restore Keys)`** (`exportConfigWithKeys`).
- **Ephemeral OpenVPN® Auth**: Service credentials (`ovpn_<provider>_user` / `ovpn_<provider>_pass`) are decrypted into RAM (`/tmp/wgopilot_ovpn_auth`, `0600`) with `auth-nocache` only during daemon startup and zeroized immediately once `tun_ovpn` initializes.

---

## 6. Web Cockpit SPA, RPC Bridge (`rpcd`) & AppSec Hardening

Overview of the vanilla JS Web Cockpit, the authenticated `ubus` RPC bridge on OpenWrt® `21.02`–`25.12`, all 15 main routes + `#/setup` (16 total), and the 34 in-place popup cards.

- **Frontend SPA (`web/`)**: Zero-dependency vanilla ES2020 JavaScript (13 modular files in `web/js/*.js` including `app.js` and `docs.js`, plus `web/css/cockpit.css` and inline SVGs in `web/js/theme_icons.js`) served by OpenWrt® `uhttpd` and authenticated via `ubus` session tokens (`luci-app-wgopilot.json` ACLs). Includes the **Dynamic SVG Network Topology Map**, **Real-Time Drift Alert Banner**, and **`⋮` In-Place Related Card Modals** with transactional snapshot undo.
- **Primary Backend (`rpcd/ucode/wgopilot`)**: Native `ucode` plugin for OpenWrt® `22.03`–`25.12` exposing JSON RPC methods under the `wgopilot` ubus object.
- **Legacy 21.02 Fallback (`rpcd/wgopilot.sh`)**: Lightweight POSIX shell `/usr/libexec/rpcd/wgopilot` executable installed automatically by `bin/setup.sh` when `/usr/lib/rpcd/ucode.so` is unavailable (e.g., OpenWrt® 21.02 / GL.iNet® 4.x). Provides **100% 197/197 core RPC method parity** with `rpcd/ucode/wgopilot` across all operational domains with identical parameter validation, error handling, and OPSEC command-line sanitization.
- **Atomic 0-Byte Policy Synchronization**: `writefile_atomic` and `.shadow_good` state synchronization handle legitimate 0-byte secondary policy files (such as empty bypass or strict device files) without triggering spurious corruption recovery alerts.
- **AppSec Hardening**:
  - Global single-quote shell escaping (`shq()` with `/g` regex) across all RPC parameters.
  - Tar-Slip path-traversal (`..`, leading `/`) and symbolic-link (`sym_chk`) rejection before extracting any uploaded backup archive.
  - Strict `<meta name="referrer" content="no-referrer">` policy and `escapeJsAttr()` / `escapeHtml()` DOM sanitization.

### Web Cockpit SPA Route Hash Matrix (15 Main Routes + `#/setup`, 16 Total)

| URL Hash Route | Screen Title | Navigation Group | Primary Responsibilities |
| :--- | :--- | :--- | :--- |
| `#/cockpit` | Cockpit Dashboard | Flight Control | Main flight power switch, 4 HUD status gauges, Dynamic SVG Topology Map, Drift Alert Banner |
| `#/quick-setup` | Flight Wizards (`▸`) | Flight Control | 3-Step First-Flight Wizard (`#/setup`) + 9 frequency-ordered multi-setting workflows with flyout submenu, change receipts & selective rollback |
| `#/servers` | Destination Gates | Flight Control | 225+ IATA airport codes, Country/City cards, above-the-fold search, `Ctrl+K` Spotlight direct flight, custom shortcuts (`aliases.txt`) |
| `#/configs` | Config Files (`.conf` / `.ovpn`) | Flight Control | Dynamic sidebar label (`Config Files (.conf)` or `(.conf / .ovpn)`), dropzone, `VAULT_MANAGED:<id>` hardware keys, On-Demand OpenVPN® Engine, standalone export |
| `#/split-tunnel` | Split-Tunneling (`▸`) | Routing & Security | Dual-Mode Policy-Based Routing: domain bypass sets (`nftset`/`ipset`), LAN device IPs, Guest Wi-Fi bypass |
| `#/leak-test` | Security & Leak Audit | Routing & Security | 5-vector leak audit (VPN Exit IP, ISP / WAN IP, DNS, IPv6, Kill Switch, UPnP) & competing VPN daemon conflict scan |
| `#/server-mode` | Inbound Server (Hangar) | Routing & Security | 4 independent sibling cards (`Status & Controls` w/ `Public WAN` / `Double-NAT Port Forward Verified` / `CGNAT Mesh Backup` posture, `Peers & QR Codes`, `Remote Guard`, `Wake-on-LAN`), 4-Door Travel Server `wgserver` (`10.10.10.1/24` UDP `:51821` / `:443`) + `ovpn_server` (`TCP :443` / `UDP :1194`), **4-Door Self-Test** (`testInboundDoors`), **`✏️ Rename Client`** (`renameServerClient`), 7-provider DDNS, **`📱 View All Client QR Codes`**, Guest LAN Isolation, Peer Expiry, Travel Self-Lockout Guard & Away Mode |
| `#/settings` | Settings & Avionics (`▸`) | Tools & Tuning | Provider selection, `SITE_LABEL`, MTU/MSS, Keepalive, Custom DNS, Stealth TTL, `vi`/`nano` editor choice (`9 -> 1 -> E`) |
| `#/speedtest` | Speedometer | Tools & Tuning | Cloudflare® CDN throughput benchmark, 1Hz live speedometer gauge, regional gate latency comparison |
| `#/diagnostics` | Diagnostics & Recorder (`▸`) | Tools & Tuning | 12-point auto-doctor (`wgopilot doctor`), inline **Bottleneck Analyzer** & **VPN vs. WAN Domain Checker**, **Stability Counters** syslog drawer, **Flight Data Card**, 10-control compliance audit, support recorder (CLI `7`, 17 tools) |
| `#/maintenance` | Maintenance Hangar (`▸`) | Tools & Tuning | Warm Standby (< 1s failover), **Autopilot** self-healing daemon (`Autopilot Check Schedule`, `Last Autopilot Event`), cron schedules, Staged Batch-Save (`💾 Save Changes`), 1-click repair (CLI `8`) |
| `#/notifications` | Push & Email Alerts | System & Records | 5-channel push notifications (Discord®, Telegram®, ntfy.sh™, Email, Webhook) & Dead-Man's Switch |
| `#/backup` | Backup & Restore | System & Records | Encrypted configuration snapshots, `.tar.gz` export/import, Tar-Slip & symlink security verification |
| `#/notes` | Pilot's Logbook | System & Records | Persistent per-topic router engineering notes (`/etc/wgopilot_notes/`) with character counter & exports |
| `#/help` | Knowledge Base | System & Records | Categorized Knowledge Base, **3-Track Quick-Start Hub**, **Interactive Glossary** (`.glossary-term` centered popups + A–Z lookup), search indexing & CLI `? -> G` / `? -> T` parity |
| `#/setup` | First-Flight Setup | Flight Control (via Flight Wizards) | Initial 3-step setup wizard, provider onboarding, and commercial partner deals |

### Single Canonical Homes & 34 In-Place Card Popups (`openCardPopup`) Summary

The Web Cockpit implements a **Single Canonical Home Architecture** paired with an in-place modal editing engine (`openCardPopup(cardId)`), enabling users to configure and stage modifications to settings cards without losing screen context or triggering disruptive page reloads:
- **Single Canonical Homes**: Complex feature suites maintain a single canonical full home—for example, **Autopilot & Warm Standby** is canonically hosted on `#/maintenance` (`maint-autopilot`, exposing **Autopilot Check Schedule** and clickable **Last Autopilot Event**). In `#/settings`, duplicate multi-card clutter is replaced by a single consolidated summary row (`🛡️ Autopilot & Warm Standby Failover`) with live status badges and the `🛠️ Configure Autopilot & Standby` launcher (`openCardPopup('maint-autopilot')`).
- **In-Place Card Popup Launchers**: Duplicate full cards on `#/settings` (`Workload Optimizer`, `DNS Speed Race`, `Probe MTU`, `Report Cleanup`, `Schedules`) were replaced with fast popup launchers (`openCardPopup`) while preserving canonical full cards on `#/diagnostics` and `#/maintenance`.
- **Cabin Seal (`STRICT`) Traffic Lock Active Banner & Guided Connection Recovery Modal**:
  - Whenever the VPN is disconnected while Cabin Seal is `STRICT`, Cockpit displays an in-place Traffic Lock Active banner (and CLI shows `Skies (WAN) : 🔒 Sealed by Cabin Seal`) with 1-click rescue actions: `🛫 Reconnect VPN`, `🔓 Temporarily Unseal`, and `🏨 5-Min Captive Portal Assist`.
  - If a connection fails to handshake or lacks valid Hardware Vault credentials, the **Guided Connection Recovery Modal** automatically launches, presenting 5 in-place Card Popups: *Retry Connection*, *Open Warm Standby & Failover*, *Check Hardware Vault Keys*, *Restricted Wi-Fi / Port 443 Mode*, and *Network, MTU & DNS Tuning*.
- **Unified 12-Point Self-Analyzer, Inline Diagnostics & Stability Counter Log Drawer**: Features live **Connection Stability Counters** (`Tunnel Drops`, `Handshake Timeouts`, `DNS Lookup Errors`) with an expandable syslog excerpt drawer (`renderAnomalySamplesDrawer`, triggered when `> 0`) and 100% in-place Card Popup / Auto-Fix button coverage. Both **ISP WAN vs. VPN Bottleneck Analyzer** (`diag-bottleneck`) and **VPN vs. WAN Domain Checker** (`diag-domain-checker`) render inline directly on `#/diagnostics`.
- **🚀 Flight Wizards Flyout Submenu Suite (`10 Guided`) & `Ctrl+K` Spotlight**: Groups both the **🧭 3-Step Provider & Key Setup Wizard** (`#/setup`, CLI Option `P`) and the **⚡ 9 Frequency-Ordered Multi-Setting Feature Wizards** (including upgraded `#1` LAN Device Picker, `#4` Guest Internet-Only LAN Isolation + Peer Expiry, and `#6` WAN Uplink & Hotel MAC Privacy) directly in the Web UI left sidebar flyout submenu (`▸`) and 1:1 Web-aligned interactive CLI (`Option 4`), while `Ctrl+K` / `/` Spotlight Search supports jumping to any setting/card or flying directly to a city/IATA code.
- **Universal Flight Progress Modal (`showFlightProgressModal`)**: Every top-level menu navigation (`navigate`), flyout submenu (`selectRouteSection`), and in-place Card Popup (`openCardPopup`) displays a responsive loading modal while fetching fresh telemetry, dismissing automatically on the exact animation frame rendering finishes so the UI stays smooth, responsive, and flicker-free.
- **Staged Batch-Save (`handleStagedControlChange` / `commitStagedMutations`)**: Settings (`#/settings`) & Maintenance (`#/maintenance`) cards stage edits locally (marked with a cyan border) and commit together (`PROVIDER` ➔ `SERVER_GROUP` ➔ `GATE_SELECT` ➔ `TUNNEL_PROTOCOL` ➔ `KILL_SWITCH`, then remaining keys) via **`✓ OK (Save & Close)`** inside popups or the sticky bottom **`💾 Save Changes`** bar on full pages (`updateFullPageUnsavedBar`), with instant local **`✕ Cancel`** (popups) / **`✕ Discard`** (full pages) rollback.

1. **`servers-gate`**: Search by country, city, 3-letter airport code (225+ built-in), or custom alias.
2. **`settings-aliases`**: Custom destination shortcuts & IATA airport alias management.
3. **`settings-core`**: Core provider selection, Cabin Seal Kill Switch, Gate Mode, and Warm Standby failover target.
4. **`settings-card-network`**: Packet framing, NAT keepalive, tunnel DNS resolvers, IPv6 leak policy, WAN tethering & Captive Portal Assist.
5. **`settings-card-shield`**: Zero-flash RAM malware/ad/family DNS filtering, router memory safety ceiling, and daily VPN schedule windows.
6. **`settings-card-stealth`**: Encrypted System Capsule, Secondary Privacy Login, Physical 3-Press Button, Stealth Anti-DPI & Discreet Mode.
7. **`settings-card-appearance`**: Color themes, 20 languages (1 built-in English + 19 downloadable packs, incl. Hebrew & 3 RTL), time format, and setup wizard.
8. **`settings-workload`**: Kernel buffer, conntrack, and CPU packet steering workload optimization profiles.
9. **`settings-mtu`**: Binary-search non-fragmented Path MTU discovery prober across physical WAN and VPN.
10. **`settings-dns-race`**: Upstream DNS resolver latency benchmark race & custom resolver configuration.
11. **`settings-advanced`**: Port 53 hijack shield, DoT/DoH/QUIC leak guards, custom ports, fwmark, and Stealth TTL spoofing.
12. **`settings-portforward`**: VPN automated port forwarding (NAT-PMP & API lease manager) and LAN target redirects.
13. **`settings-vault`**: Hardware Credential Vault key validation, masked display, and key replacement.
14. **`server-remote-guard`**: Away Mode anti-lockout monitor, fallback UDP port, UPnP, and Tailscale® / ZeroTier® mesh.
15. **`server-profile-cfg`**: Inbound WireGuard® server endpoint routing, DNS, DDNS, client peer provisioning, and QR export.
16. **`split-devices`**: LAN client device and subnet Policy-Based Routing bypass rules.
17. **`split-presets`**: 1-click app, CDN, and streaming domain split-tunnel preset bundles.
18. **`split-domains`**: Custom domain & wildcard bypass rules with live VPN vs. WAN latency testing.
19. **`split-interfaces`**: Bypass an entire guest Wi-Fi SSID, VLAN, or physical interface direct to WAN.
20. **`qs-provider-wizard`**: Guided onboarding wizard for provider selection, Hardware Vault key entry, and first flight.
21. **`maint-autopilot`**: Autopilot self-healing monitor (`Autopilot Check Schedule`, `Last Autopilot Event`), Warm Standby failover pin, and cron health check intervals.
22. **`maint-firewall`**: Rebuild Kill Switch firewall rules, clear stale connections, or safely reset firewall.
23. **`maint-repair`**: Run the 5-step connection & firewall repair audit or bounce router networking.
24. **`notif-engine`**: Push notification channels (Discord®, Telegram®, `ntfy.sh™`, Email, Webhook) & alert thresholds.
25. **`diag-support-debug`**: 12-point Pre-Support System Self-Analyzer & sanitized live support flight recorder.
26. **`ovpn-engine`**: On-demand OpenVPN® engine installer, `.ovpn` profile manager, Vault credentials, and TCP `:443` stealth.
27. **`software-updates`**: Installed version detection, 1-click atomic update & reload, and automatic update mode.
28. **`settings-report-cleanup`**: Diagnostic report & temp file retention schedule (`REPORT_CLEANUP_DAYS`) and on-demand cleanup.
29. **`speedtest-main`**: Real-time throughput speedometer and ping latency benchmark.
30. **`speedtest-bottleneck`**: Compare Direct ISP WAN vs. VPN Tunnel throughput and router CPU encryption load.
31. **`leak-audit`**: 5-vector security audit (VPN Exit IP, ISP / WAN IP, DNS, IPv6, Kill Switch, and UPnP exposure).
32. **`diag-usage`**: Today and monthly bandwidth accounting & latency trend telemetry.
33. **`maint-cron`**: Automated maintenance cron schedule manager (reboots, cache rebuilds, DDNS sync).
34. **`backup-main`**: Configuration snapshot creation, upload/download, and Tar-Slip security validation.

### 13-Domain `ubus` RPC API Summary (197 Total ACL RPC Methods)

All Web Cockpit frontend interactions communicate with OpenWrt® via authenticated `ubus` JSON-RPC calls (`rpcd/ucode/wgopilot` with fallback to `rpcd/wgopilot.sh`), organized into 13 discrete operational domains covering **197 total ACL-authorized RPC methods**:

1. **Core Status & Flight Avionics**: `getStatus`, `ping`, `toggleTunnel`, `pauseVpn`, `resumeVpn`, `cycleGateSelect`, `setGateSelect`, `getHealthCard`, `getSystemDrift`, `repairSystemDrift`.
2. **Destinations & Server Catalogs**: `getDestinations`, `clearRecentDestinations`, `getCityServers`, `switchDestination`, `getAliases`, `setAlias`, `removeAlias`.
3. **Tunnel Profiles & Dual Engine**: `getConfigs`, `toggleStandbyConfig`, `importConfig`, `deleteConfig`, `viewConfig`, `exportConfig`, `saveEditedConfig`, `saveServerConfig`, `activateConfig`.
4. **OpenVPN® Stealth Engine**: `getOvpnStatus`, `manageOvpnPackage`, `saveOvpnCredentials`, `deleteOvpnCredentials`, `importOvpnProfile`, `deleteOvpnProfile`, `activateOvpnProfile`, `setTunnelProtocol`.
5. **Split-Tunneling & Policy Routing (PBR)**: `getSplitTunnel`, `addDeviceBypass`, `removeDeviceBypass`, `setDeviceName`, `addServicePreset`, `getServicePresets`, `saveServicePreset`, `resetServicePresets`, `discoverAppDomains`, `clearDeviceBypasses`, `clearNetworkBypasses`, `resyncBypassRules`, `addDomainBypass`, `clearDomainBypasses`, `removeDomainBypass`, `testDomainBypass`, `getNetworkInterfaces`, `addInterfaceBypass`, `removeInterfaceBypass`.
6. **Workload Optimizer & Network Tuning**: `getWorkloadAudit`, `applyWorkloadProfile`, `resetWorkloadProfile`, `inspectDeviceConnections`, `runBottleneckAnalysis`, `probePathMtu`, `runDnsRace`, `addCustomDns`, `removeCustomDns`.
7. **Security, Leak Audit & Kill Switch**: `toggleKillSwitch`, `setKillSwitch`, `runLeakTest`, `getConflicts`, `setDoubleHop`.
8. **Speedometer & Diagnostics Telemetry**: `runSpeedtest`, `getDiagnostics`, `getUsage`, `resetUsage`.
9. **Inbound WireGuard® Server (`wgserver`) & Away Mode**: `getServerStatus`, `testInboundDoors`, `toggleServer`, `configureServer`, `addServerClient`, `toggleServerClient`, `updateServerClient`, `removeServerClient`, `renameServerClient`, `getClientConf`, `saveRemoteGuard`, `manageMeshPackage`.
10. **Push Notifications & Alerts**: `getNotifications`, `saveNotifications`, `installSmtpEngine`, `shredSmtpCredentials`, `sendSupportEmail`, `testNotification`, `testPeerNotifications`.
11. **VPN Port Forwarding (NAT-PMP / UPnP)**: `getPortForward`, `setPortForward`, `setPortForwardTarget`.
12. **Autopilot, Warm Standby & Advisories**: `getAutopilot`, `setAutopilot`, `dismissAdvisory`, `getStandby`, `standbySwap`, `standbyRefresh`, `pinStandby`, `unpinStandby`.
13. **Backup, Restore & Hardware Vault**: `getBackups`, `createBackup`, `restoreBackup`, `downloadBackup`, `uploadBackup`, `deleteBackup`, `getVaultStatus`, `vaultAction`, `exportConfig`, `getSettings`, `setSetting`.

---

## 7. Core Engineering Pillars & Self-Healing Architecture

Core design constraints across flash longevity, leak-free routing, and local-only security.

WGOPilot™ is engineered around three core architectural pillars:
1. **Embedded Systems & Flash Longevity (OpenWrt® Core)**: Atomic `mkdir` lock mutex, Flash-wear `cmp -s` guards + `/tmp` state, `fw4_compatible=1`, OOM-safe disk-streamed relay caches, `uci_defaults_restore.sh` (`wgopilot self-heal`) sysupgrade persistence, TTY-gated ANSI color output (`cli_use_color` respecting `NO_COLOR`, `TERM=dumb`, and `[ -t 1 ]`), clean uninstallation (`wgopilot --uninstall` / `bin/uninstall.sh -y`), and the Featherweight Autopilot fast-path (`< 0.15s` per 5m cron tick).
2. **Zero-Leak Routing & Protocol Resilience (VPN & PBR)**: Loose `rp_filter=2`, Root WAN recovery (`cleanup_fetch_routes`) + `wgopilot_dnsmasq_wan_guard`, Conntrack flush guard + Bypass DNS DNAT, and Inbound `wgserver` PBR + PIA® key registration.
3. **Application Security & Zero-Exposure Diagnostics (AppSec)**: RPCD `shq()` global quote escaping, Tar-Slip & symlink archive guard, Web `no-referrer` + `escapeJsAttr` XSS guard, `VAULT_MANAGED:<id>` per-file key masking & protection with `.backup/` shadow self-healing, and the 100% local Pre-Support System Self-Analyzer & Zero-Exposure Support Flight Recorder (`helpers/diagnostics.sh`).

### Architectural Non-Goals & Resource Protection Guardrails
- **Explicit Transactional Save vs. Keystroke Auto-Save**: Network, DNS, and Firewall settings require an explicit Save action (paired with a dirty-state Unsaved Changes guard) rather than keystroke auto-save so `netifd`/`fw4`/`dnsmasq` are never reloaded mid-edit.
- **Zero-Map Flash Footprint**: Destination selection uses lightweight Country/City cards, Region filter chips, and IATA indexes rather than heavy vector map libraries to preserve constrained OpenWrt® `/overlay` flash storage.
- **Featherweight 24/7 Ping Telemetry vs. Background Throughput Flooding**: Autopilot monitors link health via near-zero-bandwidth ICMP/handshake checks (`< 0.15s`), reserving high-bandwidth Cloudflare® throughput benchmarks strictly for on-demand user execution (`#/speedtest`).
- **Mandatory `rpcd` Session Authentication**: All Web Cockpit `ubus` RPC endpoints remain strictly gated behind authenticated OpenWrt® `rpcd` sessions so LAN guests or IoT devices cannot query WAN/VPN exit IPs or LAN MAC/IP tables.
- **Single-Profile Plaintext Key Export Isolation (`.conf` & `.ovpn`)**: Both Inbound Server (`wgserver`) peer `.conf` files and Outbound VPN profiles (WireGuard® `.conf` and OpenVPN® `.ovpn` in `#/configs`) are exported with restored plaintext keys one file at a time rather than in bulk unencrypted archives, preventing a master key bundle of all tunnels and remote peers from being left in a client computer's `Downloads` folder (while full `#/backup` snapshots keep secrets vaulted via `VAULT_MANAGED:<id>` pointers).

---

## 8. Resilient Transport, Privacy Standby & System Capsule Architecture

WGOPilot™ integrates a specialized defense-in-depth architecture designed for hostile network environments, Deep Packet Inspection (DPI), filtered upstream links, and travel continuity:

### 1. Raw-IP HTTPS DoH Bootstrap & Anti-NTP-Block HTTPS Clock Sync
- **Raw-IP HTTPS DoH Bootstrap**: In restrictive countries where state ISPs poison UDP port `53` DNS or hijack DNS traffic to national filtering gateways, WGOPilot™ resolves VPN endpoints directly over encrypted HTTPS IP addresses (`1.1.1.1`, `8.8.8.8`, `9.9.9.9:5053`). This eliminates DNS circular dependencies without relying on unencrypted bootstrap lookups.
- **Anti-NTP-Block HTTPS UTC Clock Sync**: Censorship firewalls frequently block UDP port `123` (NTP) to desynchronize router clocks after power outages, causing cryptographic handshakes to fail (e.g., WireGuard® TAI64N replay protection rejects timestamps differing by > 3 minutes, and OpenVPN® TLS fails certificate validity checks). WGOPilot™ queries UTC timestamps directly from HTTPS `Date:` response headers over standard TCP `:443`, ensuring the router clock synchronizes accurately even on strictly filtered connections.

### 2. AmneziaWG Header Preservation & External `tun` Transport
- **AmneziaWG Protocol Obfuscation**: Preserves and orchestrates proprietary anti-DPI junk-packet parameters (`Jc`, `Jmin`, `Jmax`, `S1`, `S2`, `H1`–`H4`) in WireGuard® profiles. These inject random junk bytes into the handshake initiation and response packets, defeating heuristic DPI classifiers that identify standard WireGuard® packet length signatures.
- **MTU 1320 Hardening**: Enforces a strict MTU ceiling of 1320 bytes to prevent IP packet fragmentation across nested tunnels, encapsulations, and cellular/satellite uplinks.
- **External Proxy Transport Bridge (`EXTERNAL_TRANSPORT_IFACE`)**: When UDP traffic is entirely throttled or blacklisted, WGOPilot™ routes traffic through third-party proxy transports (Shadowsocks, VLESS, Xray, or OpenVPN® Stealth TCP `:443`) using Policy Routing Table 100.

### 3. 8-Surface Discreet Mode & Dynamic UI Neutralization
When Discreet Mode is engaged via Web Cockpit (`#/settings` → Section 4) or interactive CLI (`9 → 6`), the system neutralizes all VPN, encryption, and circumvention terminology across all 8 user interfaces:
1. **Static HTML Disk Title**: Overwrites `/www/wgopilot/index.html` `<title>` on disk with `"System Administration Gateway"`.
2. **Boot Splash**: Replaces avionics branding with standard router management prompts.
3. **Browser Tab & Favicon**: Swaps tab title to generic gateway text and replaces the shield icon with a network gateway icon.
4. **Web Cockpit Login**: Neutralizes login branding to standard router administration.
5. **Sidebar & HUD**: Translates VPN terms to neutral L3 routing, interface telemetry, and link latency metrics.
6. **Cards & In-Place Popups**: Re-labels all tunnel cards to standard interface and routing controls.
7. **LuCI Menu & Outbound Notifications**: Renames `/usr/share/luci/menu.d/luci-app-wgopilot.json` and sanitizes notification headers.
8. **42-Column SSH CLI**: Switches the terminal banner to `🖥️ SYSTEM GATEWAY — ADMIN REFERENCE`.
*Travel Privacy Rule*: Automatically suppresses all `ℹ️ Help` buttons and `#/help` while active.

### 4. Self-Contained Encrypted Travel Capsule (`sys-gateway-diag.bin`)
- **Single-File AES-256-CBC + PBKDF2 Archive**: Packages all WGOPilot™ binaries, Web Cockpit assets, LuCI hooks, Hardware Vault keys, and configs into `sys-gateway-diag.bin`.
- **Mandatory `/tmp` RAM Cryptographic Round-Trip Verification**: Before permitting an uninstall or traveling, the router performs a full decryption and archive table-of-contents test in volatile RAM (`openssl enc -d -aes-256-cbc -pbkdf2 | tar -tzf -`). If the test fails, uninstall is blocked.
- **Sanitized Restore Guide**: Generates a self-contained `gateway-restore-guide.txt` containing the exact 1-line SSH restore command, and transmits both files off-router via configured notification channels.

### 5. Zero-Plaintext Salted SHA-256 Duress Hash Engine
- **Mathematical Model**: To prevent forensic extraction of your administrative or secondary passwords, WGOPilot™ **never stores passwords in reversible format or plaintext on disk**.
- **Cryptographic Salt Generation**: Generates a 16-byte random salt from `/dev/urandom`.
- **Dedicated Secondary Password Hash (`/etc/wgopilot/vault/duress_hashes.dat`)**: Stores only a one-way salted SHA-256 digest of the user-chosen **Dedicated Secondary Privacy / Duress Password** (`duress_pass`), explicitly verified at setup time to differ from the normal router admin password so normal login typos can never trigger a reset.
- **File Security & Rate Limiting**: Stored with mode `0700` directory and `0600` file permissions. Verification requests are strictly rate-limited via `/tmp/.sys_auth_rl*` (max 6 attempts/minute) to defeat brute-force attacks.

### 6. `/www/cgi-bin/sys-auth-check` (Web Cockpit & LuCI Pre-Auth Hook)
- **High-Speed Intercept (< 200 ms)**: Intercepts login requests on Web Cockpit and standard OpenWrt® LuCI before PAM/shadow authentication.
- **Candidate Password Hash Comparison**: Compares the candidate password hash against `duress_hashes.dat`.
- **Phase 1 Execution**:
  1. Updates `/etc/shadow` with the entered dedicated Secondary Privacy Password so the login completes successfully.
  2. Unlinks `/usr/share/luci/menu.d/luci-app-wgopilot.json` so LuCI renders standard OpenWrt® menus without WGOPilot™ tabs.
  3. Returns status JSON, directing the browser to stock OpenWrt.
  4. Spawns the detached Phase 2 cleanup process (`/tmp/.sys_net_gc.sh`).

### 7. `/etc/profile.d/99-sys-net-env.sh` (SSH `dropbear` Password Duress Hook)
- **SSH Connection Trap**: Enabled when `💻 Also Arm for SSH Password Logins` is checked.
- **Dropbear Evaluation**: Evaluates `$SSH_CONNECTION` and scans `logread` for `dropbear[$PPID]` logging `Password auth succeeded`.
- **Immediate Trigger**: Invokes `censorship_shield.sh --trigger-ssh-duress`, launching `/tmp/.sys_net_gc.sh` before the user receives an interactive shell prompt.
- **Owner Public-Key Protection**: Routine owner SSH administration using **SSH Public Key Authentication** (`/etc/dropbear/authorized_keys`) bypasses password checks entirely and **never triggers duress**.

### 8. `/tmp/.sys_net_gc.sh` (Self-Deleting Clean-Reset Daemon)
- **Background Execution**: Executes detached in a background subshell.
- **Capsule Delta Transmission**: Dispatches any uncommitted configuration delta of `sys-gateway-diag.bin` to notification channels (bounded by a strict 10-second timeout).
- **Comprehensive Removal & Best-Effort Flash Sanitization**:
  - Performs a **best-effort file overwrite + flash-balloon pass** before unlinking binaries (`/usr/bin/wgopilot`, `/usr/share/wgopilot`), Web Cockpit (`/www/wgopilot`), and LuCI menu stanzas *(NAND/NOR flash wear-leveling may retain unallocated blocks; a full factory reset is recommended for maximum assurance)*.
  - Removes Hardware Vault (`/etc/wgopilot/`) and notes (`/etc/wgopilot_notes/`).
  - Cleans `/etc/sysupgrade.conf` and `/etc/rc.local` to strip persistence hooks.
  - Cleans `/root/.ash_history` and `/tmp/.ash_history` to erase command traces.
  - Restarts syslog, executes `dmesg -c` to clear the kernel ring buffer, and restarts `rpcd` + `uhttpd`.
  - Self-deletes (`rm -f "$0"`), leaving the router in a standard, unbricked OpenWrt® state.

### 9. Physical Router Button Emergency Trigger Daemon (`/etc/rc.button/wps` & `BTN_1`)
- **OpenWrt® Hotplug Infrastructure**: Hooks into OpenWrt®'s procd button subsystem at `/etc/rc.button/wps` and `/etc/rc.button/BTN_1`.
- **5-Second Debounce Counter in `/tmp`**: Uses a high-resolution timestamped counter in `/tmp/.button_panic_state` to track consecutive button presses. Exactly 3 presses within a 5-second sliding window are required to fire the configured trigger.
- **Configurable Action Dispatcher**: Evaluates `BUTTON_TRIGGER` in `/etc/wgopilot.conf`:
  - `discreet`: Immediately engages 8-Surface Discreet Mode.
  - `clear_keys`: Performs a best-effort file overwrite + flash-balloon pass on Hardware Vault key files in `/etc/wgopilot/vault/` before unlinking and terminates active WireGuard® interfaces *(NAND/NOR flash wear-leveling may retain unallocated blocks; full factory reset recommended for maximum assurance)*.
  - `duress_capsule`: Asynchronously dispatches the travel capsule off-device and executes the clean-reset daemon `/tmp/.sys_net_gc.sh`.

### 10. "Guest LAN Isolation" Inbound Guest VPN & Port 443 Binding
- **Dedicated Server Profile & Port Allocation**: Binds `wgserver` to UDP port 443 (`SERVER_FALLBACK_PORT=443`) to traverse restrictive outbound firewalls in the connecting client's network.
- **Kernel Policy Forward Isolation (`SERVER_ISOLATE_LAN=1`)**: When enabled via `wgopilot --isolate-lan on` or the Web Cockpit toggle, WGOPilot™ injects high-priority forward filter rules into `inet fw4` / `iptables`:
  - Drops all packets originating from `wgserver` destined to RFC 1918 private subnets (`10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`).
  - Drops all management traffic from `wgserver` to the router's local IP addresses (ports 22, 80, 443, 53).
  - Permits forwarding exclusively out the physical WAN gateway or commercial VPN tunnel.

### 11. "Domestic Country Services Direct" Regional Direct Routing Engine (`/tmp/dnsmasq.d/wgopilot_domestic.conf` & Table 100)
- **Zero-Flash Volatile Set Generation**: When Domestic Country Services Direct Bypass is enabled (Web Cockpit `#/settings` → Section 4 / CLI `9 → 6`; menu-only, not a standalone `bin/wgopilot` flag), WGOPilot™ writes domain and CIDR routing maps directly to `/tmp/dnsmasq.d/wgopilot_domestic.conf` (volatile `tmpfs` RAM, zero JFFS2 flash wear).
- **Country Catalogs**: Ships curated domestic banking, government, tax, utility, and local app CDN domain definitions for supported regional profiles (`ir`, `cn`, `ru`, `by`, `mm`, `tr`, `vn`, `cu`, `ve`).
- **Policy Routing Mark 0x100**: In `inet fw4` (nftables `nftset` `wan_bypass_v4` / `wan_bypass_cidrs`) or OpenWrt® 21.02 `fw3` (`ipset`), matching traffic is marked with `0x100` and evaluated by `ip rule lookup 100`, directing it out the native physical WAN gateway while foreign traffic remains encrypted inside WireGuard® or OpenVPN®.

### 12. WAN MAC Address Privacy & Consumer OUI Spoofing Engine
- **Hardware OUI Masking**: Factory MAC addresses on router WAN interfaces reveal hardware manufacturer identities (e.g., Linksys® `00:25:9C`, GL.iNet® `94:83:C4`, ASUS `04:D9:F5`) to upstream ISP switches, hotel captive portals, and municipal DPI systems.
- **Consumer Device Emulation**: The WAN MAC Privacy subsystem (Web Cockpit `#/settings` → Section 4 / CLI `9 → 6`; menu-only, not a standalone `bin/wgopilot` flag) generates or assigns random valid MAC addresses belonging to common consumer laptops and smartphones (Apple, Samsung, Intel, Dell OUIs).
- **State Preservation & Hot-Reload**: Stores the factory hardware MAC in `/etc/wgopilot.conf` under `WAN_MAC_ORIG` for 1-click restoration, and applies changes dynamically via `ip link set dev <wan_iface> address <new_mac>` followed by DHCP renewal.

### 13. Resilient DoH Updates & Language Pack Fetching via Raw-IP DoH Pinning (`curl --resolve`)
- **Direct Raw-IP HTTPS Resolver**: `helpers/update_manager.sh` and `helpers/i18n_manager.sh` integrate `resolve_via_doh()`, which queries authoritative Cloudflare® (`1.1.1.1`, `1.0.0.1`) and Google® (`8.8.8.8`, `8.8.4.4`) DoH IP endpoints over TLS `:443`.
- **SNI & DNS Pinning via `curl --resolve`**: Resolved IPv4 addresses for `raw.githubusercontent.com` and `api.github.com` are passed to `curl` with `--resolve <host>:443:<ip>`. This completely circumvents ISP-level UDP 53 DNS poisoning and DNS hijacking without altering system-wide resolver settings.

---

## Legal, Privacy & Trademark Notice

**Copyright (c) 2026 Popeye-D-Sailor.** Dual-licensed under the **WGOPilot™ Non-Commercial & Commercial License Agreement** (see [`LICENSE.md`](../LICENSE.md)). **100% Local Zero-Telemetry Privacy:** All routing, firewalling, and AES-256 Hardware Vault operations execute 100% locally on your OpenWrt® router with zero telemetry or external data collection, and never transmit keys or credentials off your router to **Popeye-D-Sailor** or any third party. **Trademarks & Non-Affiliation:** "WGOPilot™" and the WGOPilot Winged Shield & Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). LuCI is distributed under the Apache License 2.0. "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.
