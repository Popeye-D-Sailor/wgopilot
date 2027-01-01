<p align="center"><img src="../web/img/wgopilot-crest.jpg" alt="WGOPilot™ Crest" width="96"></p>

<h1 align="center">WGOPilot™ Administrator &amp; Fleet Manager Guide</h1>

<p align="center">
  <a href="../README.md">🎛️ Main README</a> •
  <a href="./USER_GUIDE.md">📚 User Guide</a> •
  <a href="#7-enhanced-security-privacy--continuity-controls">🔒 Enhanced Security</a> •
  <a href="./ADMIN_GUIDE.md">🛡️ Admin Guide</a> •
  <a href="./QUICK_REFERENCE.md">⚡ Quick Reference</a> •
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

This guide covers advanced administration, security engineering, and automation for **Business / Organization Admins**, **IT / MSP Fleet Managers**, and **Network Engineers** managing one or more OpenWrt® routers (including Linksys®, GL.iNet®, and x86 appliances) with **WGOPilot™**.

---

## 1. Hosting a Dual-Protocol Inbound Travel Server (`#/server-mode` / `wgopilot server`)

Host a WireGuard® and OpenVPN® gateway on your router so authorized phones, laptops, and branch sites can dial in over four entry doors, backed by NAT posture checks, QR provisioning, and anti-lockout guards.

The 🛩️ **`Inbound Server (Hangar)` (`#/server-mode` or `wgopilot server`)** is organized into **4 independent sibling cards** (`Inbound Server Status & Controls`, `Connected Peers & QR Codes`, `Remote Management Guard (Away Mode)`, and `Router Wake-on-LAN & Local Tools`). It runs a **4-Door Inbound Travel Server**—WireGuard® (**Door 1:** `wgserver` UDP `:51821` + **Door 2:** Stealth UDP `:443 -> :51821`, subnet `10.10.10.1/24`) and an optional simultaneous **OpenVPN® Travel Server** (`ovpn_server`: **Door 3:** Stealth TCP `:443` via WAN DNAT `:443 -> :11940` on `10.10.21.0/24` + **Door 4:** Fast UDP `:1194` on `10.10.20.0/24` for hotel/airplane/cruise Wi-Fi that blocks all UDP)—with **4-Door Self-Test** (`🚪 Verify 4 Travel Doors`, CLI `6 -> V` / `wgopilot server --test-doors`), Priority `988`/`991` Double-Hop compatibility, and 6-topology WAN/IPv6 NAT posture detection (`Public WAN`, `Double-NAT Port Forward Verified`, or `CGNAT Mesh Backup`):

1. **Provisioning & Renaming Peers (Phones, Laptops & Site-to-Site Routers)**:
   - In `#/server-mode` (or via `wgopilot server add`), enter a peer name (e.g., `Laptop-Remote` or `Branch-NYC`), rename any existing peer cleanly in place via **`✏️ Rename Client`** (CLI `6 -> R`, preserving IP, keys, and slot), select **Full-Tunnel**, **LAN-Only Split-Tunnel**, or **Guest Internet-Only LAN Isolation** (`--isolate-lan on`, also configurable via Flight Wizard `#4`), and optionally set an **Expiration Window** (`Never`, `24h`, `7d`, `30d`, or `90d`).
   - For **Site-to-Site Branch Routers**, specify the remote branch's LAN CIDR (e.g., `192.168.50.0/24`) so both networks route directly.
   - Scan the instant **QR Code** (`wgopilot server qr <peer>`), click **`📱 View All Client QR Codes`** in `#/server-mode` to view all peer QR codes at once, or export the `.conf` / `.ovpn` profile (`wgopilot server conf <peer>`).
   - **Per-Peer Split-Tunneling, Live Traffic Inspector & Travel Self-Lockout Guard**: Provisioned inbound `wgserver` peers automatically appear in **`Split-Tunneling` (`#/split-tunnel`)** and the **Live Traffic Inspector** (`network_advisor.sh --inspect-device`) so admins can assign per-peer policies (`vpn`, `wan`, `vpn_only`, `block`) and trace flows. When administering the router remotely over an inbound travel peer, **`detect_active_wgserver_admin_peer` arms Travel Self-Lockout Guard**—blocking pausing, deleting, stopping, changing listen ports, or enabling Guest LAN Isolation on your active session.
   - **Clean Profile Isolation (`wg_config/custom/inbound_server/`)**: Generated client `.conf` files for inbound peers are stored in `wg_config/custom/inbound_server/`, strictly separated from outbound custom VPN profiles (`wg_config/custom/outbound_vpn/`).
2. **Zero-Downtime Peer Management**:
   - Start, stop, inspect, or revoke individual peers dynamically (`wgopilot server [status|start|stop|add|remove|qr|conf]`) without disconnecting active users.

---

## 2. Remote Router Access While Strict Cabin Seal (Kill Switch) Is Active

Keep Web Cockpit and SSH administration reachable even if the outbound VPN drops under Strict Cabin Seal. Use either a Tailscale®/ZeroTier® overlay or the built-in Inbound Server rather than opening management ports on WAN.

Fleet administrators and remote owners must be able to reach the router's Web Cockpit (`http://<router-ip>/wgopilot/`) and SSH terminal even when **Strict Cabin Seal (Kill Switch)** is active and the outbound commercial VPN tunnel is down or stalled. Note that Cabin Seal seals the primary `lan -> wan` forwarding zone by default, leaving custom Guest/IoT firewall zones independent unless explicitly routed through the VPN zone. WGOPilot™ provides two hardened, zero-leak remote management architectures:

### Option 1: Tailscale® (`tailscale0`) or ZeroTier® (`zt+`) + Remote Management Guard *(No `wgserver` Required — Works Behind CGNAT & Double-NAT)*
- Ideal when the router sits behind ISP Carrier-Grade NAT (`100.64.0.0/10`, such as Starlink®, 5G/LTE gateways, or fiber CGNAT) or upstream Double-NAT where inbound port forwarding is impossible.
- Enable **Remote Management Guard (Away Mode)** on 🛩️ `Inbound Server (Hangar)` (`#/server-mode`).
- WGOPilot™ automatically preserves `tailscale0` (routing table `52` and `100.64.0.0/10`) and `zt+` overlay routes across all outbound VPN transitions and **exempts them from Strict Cabin Seal lockdowns**—requiring **zero open WAN ports**.

### Option 2: Self-Hosted Dual-Protocol Inbound Server (`wgserver` + `ovpn_server`) + Away Mode + 7-Provider Dual-Stack DDNS
- Ideal when your router has a public WAN IPv4/IPv6 address (or upstream port-forwarding control).
- **6-Topology WAN / IPv6 External Endpoint Detection**: `server_manager.sh` binds probes strictly to the physical WAN interface (`--interface "$wan_dev"`) with Table 100 source-IP pinning and raw-IP (`1.1.1.1`/`1.0.0.1`) fallback—using `is_public_routable_ipv4` (rejecting RFC1918, CGNAT `100.64.0.0/10`, and active VPN exit IPs without ever overwriting a cached public IP with Double-NAT RFC1918) and `detect_wan_ipv6` (Global Unicast IPv6 `2000::/3`, automatically formatted as bracketed `[IPv6]:Port` in WireGuard® endpoints).
- Enable **`wgserver`** (and optionally **`ovpn_server`** TCP `:443` / UDP `:1194`) + **Away Mode** + **7-Provider Dual-Stack DDNS** (`duckdns`, `noip`, `dynu`, `cloudflare` `A`/`AAAA`, `freedns`, `custom_url`, and `openwrt_ddns` via `ddns-scripts`):
  - **5-Minute Self-Healing Autopilot Check & Priority `988`/`991` Double-Hop PBR**: Autopilot verifies every 5 minutes that `wgserver`, its IP address, its Policy-Based Routing rules (`ensure_wgserver_routing_rules`: prio `988` WAN subnet -> Table `100`, prio `989` server subnets -> `main`, prio `991` `iif lo` source-port rules for `wgserver` UDP and OpenVPN® UDP `:1194` / TCP `:11940` -> Table `100`), and its WAN firewall rules are intact, automatically repairing them if a WAN DHCP renewal or firewall reload occurred.
  - **Secondary UDP `:443` Fallback Port**: Automatically adds a DNAT redirect from WAN `UDP :443` ➔ `:51821` so remote administrators on restrictive corporate/hotel networks that block `:51821` can still connect via port `443`.
  - **Automatic UPnP / NAT-PMP Upstream Port Pinhole**: Requests an upstream port pinhole automatically via `upnpc` / `natpmpc` when behind a home ISP gateway.

### Away Mode Proceed/Cancel Guard & 5 Footgun Safety Interlocks
- **Away Mode Confirmation Guard (`REMOTE_GUARD_ENABLED=1`)**: When Away Mode is armed, any Web Cockpit or CLI operation that could disrupt the router's active VPN or remote management reachability (disconnecting/switching outbound VPN, changing Cabin Seal, restarting network daemons, reconfiguring MTU/ports/interfaces, stopping `wgserver`, or restoring snapshots) automatically triggers an explicit **Proceed / Cancel** confirmation guard.
- **5 Footgun Confirmation Guards**: Strict safety interlocks prevent high-risk misconfigurations:
  1. *Deleting an active or standby `.conf` profile*.
  2. *Restoring a backup snapshot over an active VPN tunnel*.
  3. *Disabling Cabin Seal (Kill Switch) while the VPN tunnel is up*.
  4. *Applying extreme MTU values* outside the standard envelope (< 1280 or > 1500).
  5. *Setting a custom WireGuard® interface name* colliding with OpenWrt® system interfaces (`lan`, `wan`, `br-lan`, `wgserver`).

> [!CAUTION]
> **Security Policy: Never Expose Raw SSH (`:22`) or Web Cockpit (`:80` / `:443`) on Public WAN**
> Never open TCP `:22`, `:80`, or `:443` directly on the `wan` firewall zone for router administration. Exposing raw management daemons invites brute-force botnets, credential stuffing, and unauthenticated exploit scans. Always bind administrative access to your encrypted **Tailscale® / ZeroTier®** mesh IP or your **`wgserver` (`10.10.10.1`)** tunnel interface.

---

## 3. Per-File Hardware Vault Custody (`VAULT_MANAGED:<id>`), Shadow Backups & `.conf` Export

Private keys, OpenVPN® logins, the Inbound Server master key, and notification bot tokens/webhooks are encrypted locally at rest instead of sitting in plaintext `.conf` files, with portable shadow backups for migrating onto replacement hardware.

- **Per-File Unique Vault Pointers (`VAULT_MANAGED:<id>`) & Profile Secret Cleanup**: Whenever a `.conf` file is imported or saved into `wg_config/`, WGOPilot™ extracts its `PrivateKey` and `PresharedKey` into the hardware-bound AES-256-CBC Vault (`/etc/wgopilot/vault/`, `0600`) using unique per-file `VAULT_MANAGED:<id>` (`conf_pk_<slug>`, `conf_psk_<slug>`) pointers. When deleting profiles or folders, `--delete-conf-secrets` automatically removes corresponding vault entries so orphaned keys never linger.
- **Inbound Server Master Key & Notification Secrets Custody**: The Inbound WireGuard® Server (`wgserver`) master private key is stored encrypted in the Hardware Vault (`wgserver_privkey`) with automatic transparent migration from `/etc/wgopilot/server/server.key`. Furthermore, all 9 notification credentials (including `NOTIFY_SMTP_USER` when SMTP login differs from `From:`) are encrypted in the Hardware Vault and injected strictly via scoped `@env:WGOPILOT_SEC_*` environment variables, ensuring zero exposure in `/proc/<pid>/cmdline`.
- **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) are encrypted with `get_hardware_key()` (`MAC + CPU + .salt`), while shadow backups (`/etc/wgopilot/vault/.backup/*.enc`) are encrypted with `get_portable_key()` (`PORTABLE_SALT_KEY + .salt`) alongside `.hw_fp`. On backup restore, Travel Capsule recovery, or post-`sysupgrade` first boot, `vault.sh --rebind-all` (`vault_rebind_all_secrets`) automatically rebinds all secrets to the host router. Backups record `/tmp/sysinfo/board_name` in `/etc/wgopilot/.backup_board_name`, preserving the target router's native physical network and DHCP interfaces across different router models.
- **Self-Healing Vault Shadow Backup (`/etc/wgopilot/vault/.backup/`)**: Every vaulted secret is continuously mirrored into `/etc/wgopilot/vault/.backup/` with SHA-256 integrity verification and automatic self-healing if a primary vault file is ever corrupted or accidentally deleted.
- **`📥 Export .conf (Restore Keys)` (📁 `Config Files (.conf)` / `Config Files (.conf / .ovpn)` — `#/configs`, dynamic label when OpenVPN® is active)**:
  - When an administrator needs to deploy a router profile onto an external device not running WGOPilot™, clicking **`📥 Export .conf (Restore Keys)`** on `#/configs` (or exporting via CLI) decrypts the Vault secrets in memory and streams a complete standalone `.conf` file to the browser.
  - ⚠️ **Security Warning**: Exported `.conf` files contain live plaintext cryptographic keys (`PrivateKey` / `PresharedKey`). Transmit them only over encrypted channels and securely delete temporary copies after provisioning.

---

## 4. Zero-Leak Control Plane, Concurrency & Drift Self-Healing

Control-plane recovery runs on Table 100 while atomic locks serialize config writes against concurrent cron or UI calls. If a firewall reload or package upgrade alters rules out-of-band, Drift Auto-Heal and Autopilot restore them.

### In-Place Popup Recovery & Self-Healing UX
- **Cabin Seal (`STRICT`) Traffic Lock Active Banner & Unified Pause / Captive Portal Modal**: Displayed on `#/cockpit` (where the 4-gauge HUD also auto-collapses on mobile `<= 640px` outside `#/cockpit` unless explicitly expanded) and in CLI Main Menu / `wgopilot status` (`Skies (WAN) : 🔒 Sealed by Cabin Seal`) whenever the VPN is disconnected while Cabin Seal is `STRICT`, offering 1-click rescue actions (`🛫 Reconnect VPN`, `🔓 Temporarily Unseal`) plus the unified **Pause / Hotel Wi-Fi Captive Portal Assist** modal (`⏸️ Normal Temporary Pause` + `🏨 Hotel / Airport Wi-Fi Captive Portal Assist`).
- **GL.iNet® Direct Port-80 Web Access, Key Importer & Conflict Advisories**: On GL.iNet® routers, `bin/setup.sh` installs `/etc/nginx/gl-conf.d/wgopilot.conf` for direct port-80 Web Cockpit access alongside the stock UI; both interactive `setup.sh` and the `#/setup` Wizard provide a 1-click GL.iNet® WireGuard® Key Importer & Stock VPN Disable; and `conflict_detector.sh` / `setup.sh` surface GL.iNet® conflict advisories for `gl_dns`, `tor`, and `gl_ipv6`.
- **Hardware Status LED Test (`💡 Blink LED (3s)`)**: `helpers/led_manager.sh --test` and `#/settings` provide a 3-second physical LED blink test to identify chassis LEDs while filtering out generic unnamed `led` pwm-leds devices.
- **Guided Connection Recovery Modal**: Automatically launches if a WireGuard® or OpenVPN® tunnel fails to handshake or lacks valid Hardware Vault credentials, offering 5 in-place Card Popup recovery actions: *Retry Connection*, *Open Warm Standby & Failover*, *Check Hardware Vault Keys*, *Restricted Wi-Fi / Port 443 Mode*, and *Network, MTU & DNS Tuning*.
- **1-Click `dnsmasq-full` Installer & Kernel Mismatch Diagnostics**: `#/split-tunnel` detects whether router `dnsmasq -v` supports `nftset` and offers a 1-click `📦 Install dnsmasq-full Now` button; `pkg_install` captures package manager stderr to diagnose kernel `vermagic` mismatches versus storage or network errors.
- **LAN Subnet Migration & Missing Interface Drift Auto-Fix**: `--check-drift` detects when an administrator modifies the router LAN IP subnet in LuCI (`ORPHAN_SUBNET_DEVICE`, leaving Split-Tunnel device policies or Port Forward targets on an outdated `/24` subnet) or deletes `wgopilot`/`wgserver` in LuCI (`INTERFACE_MISSING`), offering a 1-click Auto-Fix button to migrate device IPs or re-create interface stanzas cleanly.

### Zero-Leak Control-Plane WAN Pinning (`helpers/fetch_api.sh` + Table 100)
When a VPN tunnel stalls or disconnects while **Strict Cabin Seal (Kill Switch)** is armed, the router must still be able to reach VPN provider APIs (to discover healthy replacement servers), query DoH fallback (`1.1.1.1` / `9.9.9.9`), and pin the new WireGuard®/OpenVPN® endpoint route—**without ever lowering the Kill Switch or exposing LAN clients**:
- **Strict LAN Isolation**: Primary `lan -> wan` forwarding remains strictly `REJECT`/`DROP` in `fw4`/`fw3` (custom Guest/IoT firewall zones remain independent unless explicitly routed), conntrack state is flushed via `wgopilot_ks_conntrack_guard`, and router `dnsmasq` WAN queries are blocked by `wgopilot_dnsmasq_wan_guard` (`OUTPUT` chain rule blocking UDP/TCP `:53` on WAN except root-pinned control-plane probes).
- **Router-Only Socket & Route Pinning**: `helpers/fetch_api.sh` and `resolve_domain_ip` execute as root on the router's own `OUTPUT` control plane using Policy Routing Table `100` and ephemeral `/32` WAN host routes (automatically cleaned up via `EXIT`/`INT`/`TERM`/`HUP` traps) to resolve and fetch provider API metadata over TLS while LAN client traffic remains 100% sealed.

### Autopilot, Mode-Aware Standby & Custom `.conf` Dual-Down Safety Net
WGOPilot™ integrates a multi-tiered high-availability subsystem combining background Autopilot health checks with sub-second in-kernel failover:
- **Mode-Aware Warm Standby Selector (`STANDBY_GATE`)**:
  - `STANDBY_MODE="auto"` *(Default, Recommended)*: Automatically follows the closest alternate regional city pool domain (when `GATE_SELECT="pool"`) or benchmarks the 2nd-fastest standalone individual server (when `GATE_SELECT="server"`).
  - `STANDBY_MODE="pinned_pool"`: Pins one of the Top 5 closest alternate regional city pool domains (e.g., `atlanta.us.wg.nordhold.net`).
  - `STANDBY_MODE="pinned_server"`: Pins a specific standalone individual server from the city's separate server cluster (in the active city or alternate top cities).
  - `STANDBY_MODE="pinned_conf"`: Pins a specific uploaded backup profile from `/etc/wgopilot/wg_config/custom/outbound_vpn/` (`conf:<filename>.conf`).
  - **Non-Blocking Background Unpinning**: Clearing `STANDBY_GATE` immediately triggers background Auto-Follow re-arming with a fast 5-second non-blocking timeout cap, restoring `STANDBY_MODE="auto"` without freezing `rpcd` worker threads or CLI menus.
- **Autopilot Dual-ASN Probe, 2-Strike Confirmation & Same-City Pool Refresh**: `helpers/autopilot.sh` validates packet-loss failures against an **independent dual-ASN ICMP target (`8.8.8.8` / `9.9.9.9`)** with **2-strike confirmation (5s retry)** to eliminate false failovers on transient ICMP rate-limiting, and executes a **Same-City Provider Pool Refresh** (~2–3s) for a fresh backend IP in the active city before jumping to a Standby city.
- **15m Router System Health Monitor (`SYSTEM_HEALTH`) & 30m Stealth TCP `:443` Failback Probe**:
  - **15m System Health Monitor**: Every 15 minutes, `autopilot.sh` verifies that `rpcd`, `uhttpd`, and `dnsmasq` are running (auto-restarting any stopped daemon) and monitors `/overlay` and `/tmp` usage (`>= 90%`), dispatching rate-limited `SYSTEM_HEALTH` alerts (6h per-target cooldown).
  - **30m Stealth TCP `:443` WireGuard® UDP Failback Probe & Reboot Persistence**: When running on OpenVPN® Stealth TCP `:443` fallback (`STEALTH_FALLBACK_ACTIVE=1`), Autopilot probes the primary WireGuard® UDP endpoint every 30 minutes and automatically promotes primary WireGuard® back to active once UDP connectivity recovers. Across router reboots, `helpers/init_wgopilot.sh` inspects `ACTIVE_TUNNEL_PROTO=ovpn` and `STEALTH_FALLBACK_ACTIVE=1`, re-launches `WGOPILOT_STEALTH_FALLBACK=1 openvpn_engine.sh --up`, and falls back safely to `connect_vpn` (WireGuard®) + Warm Standby refresh if OpenVPN® boot restore fails.
  - **WireGuard® ↔ OpenVPN® Cross-Switching Safety (`helpers/openvpn_engine.sh`)**: Before disconnecting an active WireGuard® interface, `openvpn_engine.sh` validates the target `.ovpn` profile (`validate_vpn_profile_file`) and pre-validates Hardware Vault service credentials (`ovpn_<provider>_user` / `ovpn_<provider>_pass`), keeps Cabin Seal (`KILL_SWITCH`), `dnsmasq` WAN leak guard, and conntrack protection sealed throughout the transition, snapshots the active WireGuard® session for rollback, and ensures Priority `988`/`991` Table `100` inbound server routes stay pinned before starting `tun_ovpn`.
  - **Transition-WAN IPv6 Guard (`wgopilot_v6_out_guard`)**: On DS-Lite, MAP-E, 464XLAT, and lw4o6 carrier links, `firewall_and_ipv6.sh` permits only essential IPv4-in-IPv6 encapsulation, `464xlat` NAT64 prefixes, active VPN endpoint IPv6 addresses, DHCPv6 (`546/547`), and ICMPv6 Neighbor Discovery (`133–136`) while rejecting all other IPv6 egress.
- **Custom `.conf` Dual-Unreachable Safety Net & Continuous Auto-Retry**:
  - When using uploaded `.conf` files (`PROVIDER=custom`) with a pinned standby profile, Autopilot monitors tunnel handshakes every 5 minutes (`autopilot.sh --silent`).
  - If the active profile fails handshake, Autopilot executes an immediate in-kernel failover to the standby `.conf`.
  - If *both* Primary and Standby profiles are unreachable:
    - Autopilot keeps Cabin Seal locked (`STRICT` mode prevents plaintext leaks).
    - Keeps the interface up so it **continues auto-retrying every 5 minutes**.
    - Records a `CONF_DUAL_DOWN` entry in `/tmp/vpn_autopilot.log` and system `syslog`, dispatching rate-limited administrator alerts.
    - As soon as either Primary or Standby responds again, Autopilot automatically restores the tunnel, clears the outage flag, logs `CONF_RESTORED`, and dispatches a **VPN Tunnel Restored** notification.
- **Single Canonical Homes, In-Place Popups & Safe Edit & Save**:
  - **Canonical Home**: `#/maintenance` (`Autopilot & Warm Standby` dual card, including **Autopilot Check Schedule** and clickable **Last Autopilot Event** log viewer) and its in-place Card Popup.
  - **Settings Clean Consolidation**: In `#/settings`, individual Autopilot/standby inputs are consolidated into 1 summary row (`🛡️ Autopilot & Warm Standby Failover`) with live status badges and the `🛠️ Configure Autopilot & Standby` button. Duplicate full cards (`Workload Optimizer`, `DNS Speed Race`, `Probe MTU`, `Report Cleanup`, `Schedules`) were removed in favor of compact popup launchers.
  - **Safe Edit & Save**: Changes wait safely until you click **✓ OK** or **💾 Save Changes**; clicking **✕ Cancel** undoes everything instantly (highlighted with a **🔵 cyan border** while staged).
- **Universal Flight Progress Modal**: Every top-level navigation, flyout submenu switch, and in-place Card Popup displays a responsive loading modal while awaiting telemetry, dismissing automatically on the exact animation frame rendering finishes.

### Atomic Concurrency Locking (`acquire_wgopilot_lock` / `release_wgopilot_lock`)
- All state-mutating operations acquire an atomic `mkdir "${LOCKFILE}.d"` mutex with PID tracking (`${LOCKFILE}.d/pid`) and automatic stale-lock recovery if a process terminated abnormally.
- This guarantees zero race conditions between scheduled cron runs (`autopilot.sh`), kernel hotplug interface events (`hotplug_wgopilot.sh`), and concurrent Web Cockpit (`rpcd`) or SSH CLI commands.

### Real-Time Drift Detection & Self-Healing (`wgopilot drift` / `wgopilot repair-drift`)
- External package installs, `fw4`/`fw3` reloads, or manual UCI edits can accidentally alter the firewall zones, IPv6 rules, or PBR tables that enforce your configured WGOPilot™ settings.
- Run `wgopilot drift` (`--check-drift [--json]`) to audit live kernel/UCI state against **your configured WGOPilot™ security and routing preferences** (customizable at any time in `#/settings` and `#/split-tunnel`), and `wgopilot repair-drift` (`--repair-drift [--json]`) to atomically re-apply your configured protections without interrupting active sessions.

### 4-Policy LAN Device Split-Tunneling & Fleet Policy Enforcement
Administrators can enforce granular per-device routing across all connected LAN clients:
- **VPN Encrypted (`vpn`)**: Default full-tunnel privacy routed through active WireGuard® or OpenVPN® interfaces.
- **Direct WAN Bypass (`wan` / `/etc/wgopilot_devices.conf`)**: Table 100 direct ISP WAN routing for smart TVs, consoles, and corporate test machines.
- **VPN-Only Strict (`vpn_only` / `/etc/wgopilot_devices_strict.conf`)**: Strict per-device kill switch dropping all IPv4 and IPv6 MAC-matched (`ether saddr` / `-m mac --mac-source`) WAN traffic if the VPN drops, even if global Cabin Seal is disarmed.
- **Internet Paused (`block` / `/etc/wgopilot_devices_blocked.conf`) & Bedtime Pause**: Complete IPv4 and IPv6 MAC-matched egress quarantine across both VPN and WAN, plus **🌙 Scheduled Bedtime Pause** (`DEVICE_BEDTIME_SCHEDULE` / `DEVICE_BEDTIME_IPS`, `#/split-tunnel` or CLI `5 -> 1 -> B`) for automated daily curfews.
- All 4 policies survive firmware updates, backups, and Travel Capsule restorations.

### OpenWrt® 21.02–25.12 100% 197/197 RPC Parity & POSIX Shell Bridge
- WGOPilot™ delivers complete **197/197 core RPC method parity** between native `ucode` on modern OpenWrt® 22.03–25.12 and the lightweight POSIX shell bridge (`/usr/libexec/rpcd/wgopilot`) on OpenWrt® 21.02 / GL.iNet® 4.x.
- `writefile_atomic` and `.shadow_good` state synchronization handle legitimate 0-byte secondary policy files (such as empty bypass or strict device files) without triggering spurious corruption recovery alerts.

### Crash-Safe Power-Loss Recovery & Resilience (`wgopilot --recover`)
To safeguard router configuration and network stability against abrupt power cuts, brownouts, or flash write interruptions:
- **Shadow Backups (`.shadow_good`) & Write-Ahead Journal (`.tx_journal`)**: Known-good configurations are automatically mirrored to `/etc/wgopilot/.shadow_good/*.good`. State mutations write to `/etc/wgopilot/.tx_journal` prior to applying changes; during recovery, uncommitted or interrupted operations roll back cleanly.
- **180-Second Lock TTL Guard**: The concurrency engine (`acquire_wgopilot_lock`) automatically detects and clears abandoned lock directories older than 180 seconds, ensuring background daemons and Web Cockpit self-heal after an unexpected reboot.
- **Automatic Schema Migration (`CONFIG_SCHEMA_VERSION=2`)**: Schema transitions migrate transparently on startup and recovery without clobbering existing preferences.
- **Slow-Modem HTTPS Clock Synchronization**: When ISP modems or ONT terminals take minutes to sync after power restoration, NTP queries may fail. WGOPilot™ bootstraps the router clock using TLS HTTP `Date:` headers over raw IP, ensuring WireGuard® `TAI64N` timestamp handshakes succeed without waiting for NTP.
- **WAN DHCP Route Re-Pinning (`ACTION=update`)**: When an ISP renews or updates a DHCP lease (`hotplug_wgopilot.sh`), routing table 100 default routes and VPN endpoint host routes are atomically re-pinned without dropping active tunnels.
- **Staged Backup Restore Validation**: Restores validate archive integrity in RAM, stage network settings, and create `/etc/config/pre_restore_network.bak` as an automatic rollback safety point.
- **Support Flight Recorder Diagnostic Sections**: Support reports (`/tmp/wgopilot_support_report.txt`) include Section 2B (Shadow/Vault/Profile Tree health), Section 5B (Live `nftables` `fw4` chains & sets), Section 5C (`dnsmasq` resolver wiring), Section 5D (`wgserver` & `tun_ovpn` status), and a cryptographic `Report Integrity SHA-256` verification footer.

---

## 5. Complete One-Shot CLI Automation Suite for Fleet & Scripting

Every subsystem—tunnels, tuning, port forwarding, leak checks, and compliance audits—has a non-interactive CLI command for scripts and cron jobs, backed by one shared provider plug-in contract.

Administrators can script or run every WGOPilot™ subsystem non-interactively via SSH or cron:

- **🌐 Connection & Destinations**:
  - `wgopilot`, `wgopilot up|down|status`, `wgopilot pause [1-120]`, `wgopilot resume`, `wgopilot rotate [target]`, `wgopilot <iata|alias|country>` (e.g. `wgopilot clt`, `wgopilot fr`, with custom aliases in `helpers/aliases.txt`), `wgopilot -s <code|alias>`, `wgopilot -g <standard|p2p|double_vpn|onion|dedicated|static|port_forward|streaming>`
- **🩺 Speed, Diagnostics & Self-Healing**:
  - `wgopilot speedtest`, `wgopilot ping`, `wgopilot doctor [--fix|--json]`, `wgopilot --recover [--json]`, `wgopilot card [--save]`, `wgopilot drift` (`--check-drift`), `wgopilot repair-drift` (`--repair-drift`), `wgopilot repair`, `wgopilot self-heal`, `wgopilot --leak-test`, `wgopilot --conflicts`
- **⚙️ Tuning & Network Advisor**:
  - `wgopilot mtu [auto|<1200-1500>|--raw|--json]`, `wgopilot dns [fastest|race|<ip>|--raw|--json]`, `wgopilot optimize [--audit|--apply|--reset] [streaming|gaming|p2p|privacy|wholehome]`, `wgopilot get <KEY> [--raw|--json]` / `set <KEY> <VAL>`, plus `WGOPILOT_NON_INTERACTIVE=1` (zero-prompt scripting mode exiting with code `2` on unknown `--flag` or missing TTY).
- **CLI Interactive Picker & Navigation Parity**: A–Z sorted Country & City pickers (`Option 2`) with `/a` instant letter jump, left-gutter `⭐` active markers, `[B]` 42-col Gate Select picker menu, 1 Hz CLI progress spinner, and unified `0) ⬅️ Previous Menu (or Enter/q)` sub-menu footer.

### Workload Optimizer (`helpers/optimizer.sh`), Regional Pools & Cross-Provider Adapter Enhancements
- **Regional City Domain Pools (`pool`) & Provider-Aware Gate Mode**: **`pool (Regional Pool)`** is **`🟢 OPTIMAL`** and the primary recommended default for `streaming` (4K UHD Remux, Media & IPTV) and `wholehome` on pool-capable providers (such as `NordVPN®` `*.wg.nordhold.net` and `Surfshark®` `*.prod.surfshark.com` in the `standard` group). Under **Provider-Aware Gate Mode**, **Surfshark® Standard** automatically offers **Provider Pool (Auto)** & **Static Config Mode**, while **Static IP** / **MultiHop** and **NordVPN®** offer **Fastest Server** & **Manual**. A City/Country Pool is a separate provider-managed server pool behind a load-balanced / double-NAT ingress gateway reachable exclusively via its pool domain (the gateway dynamically assigns your backend server; individual pool servers cannot be picked directly), completely separate from each city's Individual Servers cluster. WGOPilot™ resolves the pool domain via DNS at connect time, pairs the pool-assigned ingress gateway IP with its exact matching Curve25519 `PublicKey`, and keeps OpenWrt® locked onto that single unchanging IP for the entire session (zero mid-movie shifts), protected by **Active Stream Guard (`1500 KB/s` / `12 Mbps`)** and multi-metro **Warm Standby** failover.
- **5 Workload Profiles & Bidirectional Flight Mode Preset Sync**: `wholehome` checks the 5 core whole-home stability pillars (High-Availability Gate Mode, Cabin Seal & IPv6 Leak Protection, 4 MB Kernel Socket Buffers, Multi-Core RPS/XPS, and 1350 MTU & TCP MSS Clamping) without forcibly injecting domain bypass lists; `privacy` accepts Provider DNS, any active Router RAM DNS Shield (`DNS_SHIELD_MODE`), or any custom privacy DNS (Quad9®, AdGuard®, Cloudflare® Security, Mullvad®, NextDNS®, Control D™). The 5 Cockpit 1-Click Flight Mode Presets (`FLIGHT_PRESET`: `streaming`, `gaming`, `p2p`, `privacy`, `wholehome` — with `standard` accepted as an alias for `wholehome`) stay bidirectionally synchronized with `WORKLOAD_PROFILE` and apply RAM-scaled kernel buffer tuning (`4 MB` on &ge;256 MB RAM, `1 MB` on &lt;256 MB RAM).
- **Input Border Key (`🟢 Recommended`, `🟡 Custom Value`, `🔵 Unsaved`) & CLI `[=]` / `[*]`**: Values applied by official Workload Profiles and Flight Wizards (`KEEPALIVE` `15s`/`25s`, `LOAD_THRESHOLD` `50%`/`80%`, `MAX_LOSS_PCT` `15%`/`40%`, `MAX_RTT_MS` `250ms`/`450ms`, and all 5 `FLIGHT_PRESET` modes) are recognized as **Recommended (`🟢` / `[=]`)**.
- **2-File Dynamic Provider Plug-In Model (`helpers/providers/<id>.sh` + `web/js/catalogs.js`)**:
  - Core WGOPilot™ subsystems (`common.sh`, `autopilot.sh`, `standby_manager.sh`, `leak_test.sh`, `benchmark.sh`, `build_cache.sh`, `lookup_city.sh`, `settings_manager.sh`, `settings_api.sh`, `maintenance_api.sh`, and `rpcd`) discover provider capabilities dynamically via a **2-file plug-in contract** rather than hardcoding provider IDs:
    1. **POSIX `/bin/sh` Adapter (`helpers/providers/<id>.sh`)**: Sources `helpers/lib/provider_common.sh`, implements relay/credential API functions, declares capability metadata (`PROVIDER_*`), and invokes `provider_dispatch "$@"` (see [`helpers/providers/README.md`](../helpers/providers/README.md)).
    2. **Declarative Cockpit Metadata (`web/js/catalogs.js`)**: Registers UI brand details and capability flags in `PROVIDER_BRAND_CATALOG` and `BUILTIN_PROVIDER_CAPABILITIES` (see [`PROVIDERS_ROADMAP.md`](../PROVIDERS_ROADMAP.md)).
- **Cross-Provider Capabilities & Proton VPN® Hybrid Model (`helpers/providers/*.sh`)**:
  - **100% Automated WireGuard® (Zero `.conf` or `.ovpn` Files Needed)**: **NordVPN®** (Access Token or WireGuard® Private Key; `limit=5000` server queries per country indexing `*.wg.nordhold.net` pool endpoints), **Surfshark®** (WireGuard® Private Key + `*.prod.surfshark.com` cluster load mapping), **Mullvad®** (16-digit Account Number or WireGuard® Private Key, persisting `MULLVAD_CLIENT_IP` / `MULLVAD_CLIENT_IPV6`), and **PIA®** (Account Login `username:password` key registration with `uclient-fetch` fallback + ~95-country ISO mapping and HTTPS `:19999` REST API port forwarding).
  - **Proton VPN® Hybrid Model**: Browses Proton's live countries, cities, and server loads via Proton's public API (`standard` group excludes `-TOR`, `-SC`, and multi-hop relays; supports RFC 6886 NAT-PMP dynamic port forwarding at `10.2.0.1:5351`), while WireGuard® connections use **`.conf` profiles** downloaded from the Proton VPN® web portal (because Proton requires portal-side SRP-6a/2FA key generation rather than an API credential), and OpenVPN® uses automated Vault credentials + `.ovpn` profiles. Once imported, WGOPilot™ automatically seals the key in Hardware Vault and manages Kill Switch, Split-Tunneling, Autopilot, Warm Standby, and Leak Audit.
- **🛡️ Dual-Protocol & High Availability**:
  - `wgopilot ovpn [status|up|down|install|remove|tcp|udp]`, `wgopilot standby [status|pin|unpin|swap|refresh]`, `wgopilot autopilot [status|on|off|log]`, `wgopilot --wan-uplink [status|scan|<iface>|auto]` (`--uplink`), `wgopilot --captive-portal [start [mins]|stop|status]` (`--captive`), `wgopilot --awg-preset [off|mobile_light|dpi_balanced|stealth_max]` (`--awg`)
- **🔀 Split-Tunneling & Bypass**:
  - `wgopilot bypass [list|add <domain>|del <domain>]`, `wgopilot split [add <ip> [name] [pol]|policy <ip> <vpn|wan|vpn_only|block>|preset <name>]`
- **⚡ Automated VPN Port Forwarding (`helpers/port_forward.sh` / `wgopilot pf [status|on|off|refresh]`)**:
  - **Proton VPN® (`NAT-PMP`, RFC 6886)**: Executes `natpmpc` against the VPN gateway (`10.2.0.1:5351` or detected interface gateway) to lease UDP and TCP ports (60s TTL, renewed every 45s by the background keep-alive daemon) and installs `fw4`/`fw3` DNAT rules to the configured LAN target IP or router service.
  - **Private Internet Access® (`PIA®` HTTPS REST API `:19999`)**: Authenticates against `https://<gw>:19999/getSignature` and `/bindPort`, caches signature payloads in `/tmp/pia_pf_sig.cache` for fast renewals, automatically refreshes expired credentials from Hardware Vault (**PIA® Account Login `username:password`**), and re-negotiates DNAT redirection automatically on server switches.
- **📚 Services, Fleet Config, Compliance & Clean Lifecycle**:
  - `wgopilot server [status|start|stop|add|remove|qr|conf|--test-doors]`, `wgopilot pf [status|on|off|refresh]`, `wgopilot notify [status|test|on|off]`, `wgopilot get [KEY]`, `wgopilot set <KEY> <VAL>`, `wgopilot cache rebuild`, `wgopilot update [--fix|--fetch-advisories]`, `wgopilot web [--restart]`, `wgopilot compliance [--json]`, `wgopilot --stealth <on|off|status>`, `wgopilot --cold-boot-guard <off|discreet_standby|smart_standby|deadman_10m|confirm|status>`, `wgopilot --clear-browser-cache`, `wgopilot --double-hop <on|off>`, `wgopilot --isolate-lan <on|off>`, `wgopilot --uninstall` / `bin/uninstall.sh [-y]` *(TTY-gated ANSI colors: disabled automatically when piped or when `NO_COLOR` / `TERM=dumb` is set)*

---

## 6. Multi-Router Fleet Management, Rich Status Alerts & Self-Healing

Tag each router with a site label, receive structured outage and health alerts, and keep hooks intact across OpenWrt® firmware and package upgrades.

1. **🔔 Custom Site Identity Badge (`🏷️ SITE_LABEL`), 2-Tier Notification Architecture & Auto-Healed `PublicKey` Sync (`#/notifications`)**:
   - Click the top-right hardware model badge in the Web Cockpit or run `wgopilot set SITE_LABEL "Office-HQ"` to tag each router with a unique site name (`Home`, `Cabin`, `Branch-East`).
   - The browser tab title automatically updates to `[Office-HQ] WGOPilot™`, and **all primary administrator push, email, and webhook notifications** (`helpers/notification_manager.sh` via `ntfy.sh`, Discord®, Telegram®, SMTPS Email, or Custom JSON) automatically include:
     - **Router Name**: `[Office-HQ]` (or UCI system hostname if `SITE_LABEL` is unset)
     - **Live Tunnel Status**: `🟢 Connected` or `🔴 Disconnected`
     - **Cabin Seal Status**: `🛡️ STRICT` or `⚪ OFF`
   - **Tier 1 — Primary Admin Alerts, Multi-Admin SMTPS Email (`To:`) & RFC-2045 MIME Capsule Attachments**: Primary Admin SMTPS alerts support a **comma-separated list of recipient email addresses** (e.g., `admin1@domain.com, admin2@domain.com`) so multiple administrators co-managing a router all receive full operational and security alerts (`FAILOVER`, `DRIFT`, `LEAK`, `PUBKEY_STALE`, `REMOTE_GUARD`, `SYSTEM_HEALTH`, `WAN_OUTAGE`, `SERVER_STATUS`, `UPDATE`). Travel Capsule dispatches use timestamped filenames (**`sys-gateway-diag-YYYYMMDD-HHMM.bin`**) and genuine **RFC-2045 `multipart/mixed` MIME email attachments** (`System Gateway` sender).
   - **Auto-Healed Server `PublicKey` Rotation (`PUBKEY_STALE`)**: When a saved `.conf` server rotates its WireGuard® `PublicKey`, WGOPilot™ automatically queries the provider catalog, pulls the updated `PublicKey` into the profile, and dispatches an alert confirming whether the automatic key update succeeded or requires manual attention.
   - **Away Mode & WAN Posture Alerts (`REMOTE_GUARD` — `🛫 [<Router>] [AWAY MODE] Remote Guard`)**: When **Remote Guard (Away Mode)** is active, WGOPilot™ monitors the router's external WAN IP address, NAT posture (ISP / WAN IP vs. Double-NAT / CGNAT), and Inbound `wgserver` health, and sends a **`🛫 [<Router>] [AWAY MODE] Remote Guard`** alert whenever the router's external IP changes (automatically updating saved peer `.conf` files and Dynamic DNS if enabled), when NAT posture changes (e.g., ISP / WAN IP vs. Double-NAT / CGNAT, engaging Tailscale®/ZeroTier® mesh backup), or when `wgserver` is auto-healed.
   - **Tier 2 — Optional Inbound Server User / Peer Broadcast (`👥 Server-User Broadcast`)**: Available across all 5 delivery channels (**`ntfy.sh`**, **Discord® Webhook**, **Telegram® Group**, **Comma-Separated Email List**, and **Generic Webhook**) in `#/notifications` (`Push & Email Alerts`) and CLI `wgopilot` ➔ `9` ➔ `4` ➔ `P`. Sends clean, plain-language alerts to family, travelers, or employees connecting into `wgserver` **only** on 4 events:
     1. `REMOTE_GUARD` (External WAN IP changed or ISP CGNAT/Double-NAT detected)
     2. `WAN_OUTAGE` (Router ISP internet restored after an outage)
     3. `SERVER_STATUS` (Inbound VPN server started/restored or paused for maintenance)
     4. `PEER_TEST` (Test broadcast)
   - **Server-User Dead-Man's Switch Heartbeat (`PEER_DEADMAN_URL`)**: Allows configuring a dedicated external cloud heartbeat URL (Healthchecks.io, Uptime Kuma, Cronitor) tied to the Server Users' notification group or email list so if the router completely loses ISP internet or power, the external service alerts the Server Users from the cloud.
   - **Complete 26-Event Notification Reference & Direct Help Links**: All 26 alert event codes (`STANDBY_SWAP`, `FAILOVER_GATE`, `HEALED`, `FAILOVER_FAIL`, `ROLLBACK`/`WARN`, `STEALTH_FALLBACK`, `OVPN_*`, `WAN_OUTAGE`, `SYSTEM_HEALTH`, `CLOCK_SYNC`, `UPDATE`/`UPDATE_FAILED`, `HEARTBEAT`, `KEY_AGE`, `KEY_ROTATED`, `PUBKEY_*`, `BOOT_GUARD`, `COVER_AUDIT`, `SERVER_STATUS`, `PEER_CONNECTED`, `REMOTE_GUARD`, `DATA_CAP`, `PORT_FORWARD`, `TEST`/`PEER_TEST`) are documented in [docs/NOTIFICATIONS.md](./NOTIFICATIONS.md), and every non-Cover-Mode alert embeds a direct anchor link to its exact troubleshooting entry across all 5 channels.
2. **🔐 Portable Snapshots, `.bak` Separation, Encrypted `.tar.gz.enc` & Tar-Slip Guarded Restore (`#/backup`)**:
   - Create `.tar.gz` or passphrase-encrypted **`.tar.gz.enc`** configuration snapshots directly in Backup Manager (`#/backup` or `wgopilot -b`) and download them to your PC; automatic `/etc/config/network`-only `.bak` rollback files are cleanly separated into a collapsible section so full snapshots remain front-and-center. Archive uploads and restores enforce strict Tar-Slip path-traversal and symlink rejection (`sym_chk` / `trav_entry`), stage network configuration in memory, and generate `/etc/config/pre_restore_network.bak` as a rollback point before updating system files, preserving `helpers/aliases.txt`, `wg_config/custom/outbound_vpn/`, and `wg_config/custom/inbound_server/`.
3. **🩺 Pre-Support 12-Point System Self-Analyzer, Support Flight Recorder, 10-Control Compliance Audit & OpenMetrics Exporter (`#/diagnostics`)**:
   - **Unified 12-Point Self-Analyzer with Stability Counters, Inline Diagnostics & Flight Data Card**: Running the **12-Point Self-Analyzer & Auto-Doctor** (`#/diagnostics` or `wgopilot doctor [--fix]`) tracks live **Connection Stability Counters** (`Tunnel Drops`, `Handshake Timeouts`, `DNS Lookup Errors`) with an expandable **syslog excerpt drawer** when `> 0`, provides 100% in-place Card Popup / Auto-Fix button coverage, and detects LAN Subnet Migration (`ORPHAN_SUBNET_DEVICE`) and Missing Interface (`INTERFACE_MISSING`) drift. Both **ISP WAN vs. VPN Bottleneck Analyzer** and **VPN vs. WAN Domain Checker** render inline right on `#/diagnostics`, alongside the zero-exposure **Flight Data Card** (`wgopilot card`).
   - **Small-Flash, Low-RAM & Pre-Compressed `.gz` Web Assets**: Country cities cache in `/tmp/wgopilot_cache` is packed into a single `cities_by_cc.txt` file (~2.4 KB instead of 130 separate 4 KB `tmpfs` pages), inactive provider relay caches are automatically pruned (`-88%` `/tmp` RAM), and `bin/setup.sh` pre-compresses `.js`/`.css` assets to `.gz` siblings when `nginx` is active (deleting raw files only when `nginx` `gzip_static` + `--gzip-only` are both explicitly active) and removes `.gz` siblings under `uhttpd` to recover ~600 KB of `/overlay` flash.
   - **User Advisories Engine & Fleet Opt-Out (`ADVISORIES_ENABLED=0`)**: Daily cron (`04:15`) and on-demand (`wgopilot update --fetch-advisories`) checks against `popeye-d-sailor.github.io/catalog/advisories.json` display `low`/`medium`/`high`/`critical` banners in the Web Cockpit (`dismissAdvisory` RPC) and notices in the 42-col CLI (`[D]` dismiss). Advisories are automatically suppressed in Discreet Mode and can be disabled across managed routers via `wgopilot set ADVISORIES_ENABLED 0`.
   - **Immediate Self-Analyzer Report Generation + Root-Cause & Fix/Skip Explanations (`Section 1A`)**: Running the **12-Point Self-Analyzer & Auto-Doctor** (`#/diagnostics` or `wgopilot doctor [--fix]`) immediately populates `/tmp/wgopilot_support_report.txt` (**Section 1A**) with all 12 diagnostic check results, what was fixed, *why* Auto-Doctor fixed it (root-cause explanation + post-fix verification), and what was not fixed (along with the administrator's or user's recorded skip reason).
   - **Support Flight Recorder Diagnostic Report Structure**: The support report embeds **Section 2B** (Shadow Config, Hardware Vault, and Profile Tree health), **Section 5B** (Live `nftables` `fw4` chains & sets), **Section 5C** (`dnsmasq` resolver wiring), **Section 5D** (`wgserver` & `tun_ovpn` status), and a cryptographic **Report Integrity SHA-256** footer for end-to-end auditability.
   - **One-Time Unlock Code (`WGO-XXXX-XXXX`) Is Strictly for Reproducible Issues**: Completing the Self-Analyzer issues a one-time unlock code (`WGO-XXXX-XXXX`) for the **Support Flight Recorder (Live Debug Trace)**. Administrators and users should note that unlocking and starting a live Debug Trace is **only useful for transient or interactive issues that can be recreated on demand** while recording; static configuration, firewall, or connection issues are already captured immediately in `/tmp/wgopilot_support_report.txt` by the Self-Analyzer.
   - **RAM-Only Live Backend Anomaly Sentinel (`/tmp/wgopilot_debug_backend.log` ➔ `Section 6B`)**: While Debug Trace is active, a background anomaly sentinel runs strictly in `/tmp` (`tmpfs` RAM — zero flash wear) monitoring for lock contention, `rpcd`/`ucode`/`nftables`/OOM errors, Kill Switch/DNS gaps, and duplicate `ip rule` entries while the issue is reproduced. When debugging is turned off, the sentinel merges its findings into **Section 6B** of `/tmp/wgopilot_support_report.txt` and deletes the temporary `/tmp/wgopilot_debug_backend.log` file.
   - **10-Control Compliance Audit & OpenMetrics Exporter**: Generate timestamped compliance reports (`wgopilot compliance` or `wgopilot audit --report`) and scrape Prometheus® metrics (`wgopilot metrics`).
   - **Automated Diagnostic Report Retention & Pruning (`REPORT_CLEANUP_DAYS`)**: Diagnostic bundles, debug trace artifacts, and temp files accumulating in volatile `/tmp` RAM are scheduled for automatic pruning via `REPORT_CLEANUP_DAYS` (default: `7d` retention). Administrators can adjust retention or trigger an immediate 1-click retention cleanup via Web Cockpit (`#/diagnostics`, or `Ctrl+K` Spotlight Search) or CLI Option `7 -> 15 -> C` (`wgopilot doctor`).
4. **🛠️ OpenWrt® Firmware & Package Upgrade Survival (`owut` / `auc` / `sysupgrade` / `apk upgrade`)**:
   - **Zero-Clobber `/etc/sysupgrade.conf` & First-Boot Hook**: `bin/setup.sh` and `uci_defaults_restore.sh` register all WGOPilot™ persistence paths in `/etc/sysupgrade.conf` while strictly preserving any custom administrator entries. On the first boot after a firmware flash, `/etc/uci-defaults/99-wgopilot-restore` automatically restores `/usr/bin/wgopilot`, `/etc/init.d/wgopilot` (`S95wgopilot`), LuCI menu hooks, `rpcd` ACLs, volatile `/tmp/resolv.conf.d/resolv.conf.wgopilot` DNS resolvers, and re-seeds `/etc/uci-defaults/99-wgopilot-restore` for subsequent upgrades.
   - **One-Command Post-Upgrade Self-Heal (`wgopilot self-heal`)**: After manual `apk upgrade` / `opkg upgrade` runs or custom image flashes, administrators can run `wgopilot self-heal` (or `/usr/share/wgopilot/helpers/uci_defaults_restore.sh`) to immediately verify and restore all symlinks, LuCI/Web hooks, and volatile `/tmp` DNS/split-tunnel state.

---

## 7. Enhanced Security, Privacy & Continuity Controls

- **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) are encrypted with `get_hardware_key()` (`MAC + CPU + .salt`), while shadow backups (`/etc/wgopilot/vault/.backup/*.enc`) are encrypted with `get_portable_key()` (`PORTABLE_SALT_KEY + .salt`) alongside `.hw_fp`. On backup restore, Travel Capsule recovery, or post-`sysupgrade` first boot, `vault.sh --rebind-all` (`vault_rebind_all_secrets`) automatically rebinds all secrets to the host router. Backups record `/tmp/sysinfo/board_name` in `/etc/wgopilot/.backup_board_name`, preserving the target router's native physical network and DHCP interfaces across different router models.
- **Cover Mode Idle Auto-Lock**: When the Web Cockpit Cover Mode idle auto-lock timer expires, it re-engages the cover screen and terminates the authenticated Web Cockpit session (`ubus.logout()`), requiring re-authentication to regain access.
- **Duress & Travel Capsule Passphrase Separation**: When configuring Duress with a Travel Capsule, the Capsule passphrase must be explicitly set and must differ from the Duress passphrase.

Detailed documentation, configuration steps, and operational safety guidance for enhanced privacy and continuity controls are built directly into the authenticated Web Cockpit (**❓ Knowledge Base `#/help`** — featuring the **3-Track Quick-Start Hub**, **Categorized Knowledge Base**, and **Interactive Glossary** with `.glossary-term` centered popups + A–Z lookup — and **⚙️ Settings → Section 4**) and interactive CLI (enter `--pilot` inside the Cover Mode prompt to unlock the Pilot menu; plus `? -> G` Glossary and `? -> T` Troubleshooting) on your router.

---

## Legal, Privacy & Trademark Notice

**Copyright (c) 2026 Popeye-D-Sailor.** Licensed under the **WGOPilot™ Dual Non-Commercial & Commercial License** — free for personal, non-commercial use; commercial or MSP/fleet deployments require a separate commercial license (see [`LICENSE.md`](../LICENSE.md)). **100% Local Zero-Telemetry Privacy:** WGOPilot™ executes entirely on local router hardware with zero telemetry or cloud data collection, and never transmits your keys, credentials, or snapshots off your router to **Popeye-D-Sailor** or any third party. **Non-Affiliation & Trademarks:** "WGOPilot™" and the WGOPilot Winged Shield & Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). LuCI is distributed under the Apache License 2.0. "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.
