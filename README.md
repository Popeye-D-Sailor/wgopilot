<p align="center"><img src="./web/img/wgopilot-crest.jpg" alt="WGOPilot™ Winged Shield & Jet Crest" width="140"></p>

<h1 align="center">WGOPilot™</h1>

<p align="center">
  <strong>Flight Control for WireGuard® &amp; OpenVPN® on OpenWrt®</strong>
</p>

<p align="center">
  <a href="#enhanced-security-privacy--continuity-controls">🔒 Enhanced Security &amp; Continuity</a> •
  <a href="./docs/USER_GUIDE.md">📚 User Guide</a> •
  <a href="./docs/ADMIN_GUIDE.md">🛡️ Admin Guide</a> •
  <a href="./docs/QUICK_REFERENCE.md">⚡ Quick Reference</a> •
  <a href="./docs/ARCHITECTURE.md">📡 Architecture</a> •
  <a href="./CHANGELOG.md">📝 Changelog</a> •
  <a href="./ROADMAP.md">🗺️ Roadmap</a> •
  <a href="./LICENSE.md">🔒 License</a>
</p>
<div align="center">
<details>
<summary><sub>🌐 Language (20 — incl. 3 RTL) ▾</sub></summary>
<p align="center"><sub>
🇺🇸 English • 🇪🇸 Español • 🇫🇷 Français • 🇩🇪 Deutsch • 🇧🇷 Português • 🇵🇱 Polski • 🇺🇦 Українська • 🇷🇺 Русский • 🇹🇷 Türkçe • 🇸🇦 العربية<br>
🇮🇷 فارسی • 🇮🇱 עברית • 🇮🇳 हिन्दी • 🇻🇳 Tiếng Việt • 🇹🇭 ไทย • 🇮🇩 Bahasa Indonesia • 🇲🇲 မြန်မာဘာသာ • 🇨🇳 中文 • 🇯🇵 日本語 • 🇰🇷 한국어<br>
<em>In the Web Cockpit &amp; Knowledge Base (<code>#/help</code>): click <strong>🌐 EN</strong> in the top bar to switch among 20 languages (1 built-in English + 19 downloadable packs, including 3 RTL: Arabic, Persian/Farsi &amp; Hebrew; 0 KB idle flash). On GitHub, use your browser's page translation.</em>
</sub></p>
</details>
</div>

`wgopilot` manages WireGuard® and OpenVPN® tunnels directly on OpenWrt® routers, from small MIPS/ARM boxes to GL.iNet® travel gateways and x86 boxes. It wraps the parts that normally require hand-edited UCI configs—Kill Switch enforcement, policy-based split-tunneling, DNS/IPv6 leak checks, automated server failover, and encrypted credential storage—behind a dependency-free Web Cockpit and a 42-column SSH menu.

> **License (Source-Available Dual License):** Licensed under the [**WGOPilot™ Non-Commercial & Commercial Dual License Agreement**](./LICENSE.md) — **free for personal, non-commercial home use**; commercial, MSP, or hardware-bundling deployments require a separate Commercial License.

---

> ### 🧳 Before You Start
> - **Router:** OpenWrt® `21.02` – `25.12` (MIPS, ARM, ARM64, or x86) with **~3 MB free `/overlay` flash** (16 MB+ flash routers for Core WireGuard®; 32 MB+ recommended if adding optional OpenVPN® + `dnsmasq-full` — the installer checks free space automatically and backs up your router configs first).
> - **Access:** SSH login to your router (usually `ssh root@192.168.1.1` or your router's LAN IP).
> - **VPN Account or Profile:** A WireGuard® / OpenVPN® account (**NordVPN®**, **Surfshark®**, **Mullvad®**, **Proton VPN®**, or **PIA®**) **or** any custom `.conf` / `.ovpn` file from any VPN provider.

## Quick Start (First 5 Minutes)

1. **Install on Your OpenWrt® Router (Inspect-First Recommended or 1-Line Express)**:
   ```sh
   # Recommended: Download, inspect the installer script, then run
   uclient-fetch -qO /tmp/bootstrap.sh https://raw.githubusercontent.com/Popeye-D-Sailor/wgopilot/main/bootstrap.sh
   less /tmp/bootstrap.sh
   sh /tmp/bootstrap.sh

   # Or 1-line direct bootstrap:
   sh -c "$(uclient-fetch -qO- https://raw.githubusercontent.com/Popeye-D-Sailor/wgopilot/main/bootstrap.sh)"
   ```
   *(Or from an extracted directory / offline tarball: `sh install.sh` — press **`Enter`** for **`1) ⚡ Express Install (Recommended)`** or choose **`2) ⚙️ Custom Interactive Install`**. Setup automatically snapshots `/etc/config/network`, `firewall`, `dhcp`, and `crontab` into `/etc/wgopilot/backups/pre_install_<timestamp>/` and records a full audit summary in `/etc/wgopilot/INSTALL_RECEIPT.txt` and **📝 Pilot's Logbook** (`install-receipt`).)*
2. **Open the Web Cockpit (or SSH Flight Deck)**:
   - **Web Browser**: Navigate to `http://<router-lan-ip>/wgopilot/` (or click **Services ➔ WGOPilot™ ✈️** inside LuCI)—on **GL.iNet®** routers, `setup.sh` also installs `/etc/nginx/gl-conf.d/wgopilot.conf` for direct port-80 Web Cockpit access alongside the stock admin panel—and sign in with your router `root` password.
   - **SSH Terminal**: Type `wgopilot` from any SSH session to launch the 42-column interactive Cockpit menu.
3. **Board Your First Flight**:
   - Complete the 3-step **First-Flight Setup Wizard** (`#/setup`): choose your provider—**NordVPN®**, **Surfshark®**, **Mullvad®**, and **PIA®** are **100% automated** for WireGuard® (zero `.conf` or `.ovpn` files needed), while **Proton VPN®** uses a **hybrid model** (browsing live countries, cities, and server loads via Proton's public API while WireGuard® connections use `.conf` profiles downloaded from the Proton VPN® web portal due to portal-side SRP-6a/2FA key generation, and OpenVPN® uses automated Vault credentials + `.ovpn` profiles; once imported, WGOPilot™ seals the key in Hardware Vault and manages Kill Switch, Split-Tunneling, Autopilot, Warm Standby, and Leak Audit). On **GL.iNet®** routers, both interactive `setup.sh` and `#/setup` offer a **1-click GL.iNet® WireGuard® Key Importer & Stock VPN Disable** plus conflict checks (`gl_dns`, `tor`, `gl_ipv6`). Or drop any custom `.conf`/`.ovpn` file and pick a destination gate in 🌐 `Select Destination` (e.g., type `ATL`, `CLT`, or `LHR`).

---

## Why WGOPilot™? (Built for Real-World OpenWrt® Routers)

1. **Zero Manual `.conf` File Juggling:** Setting up WireGuard® on a router normally means visiting a provider account portal, manually generating a `.conf` file, guessing which server isn't overloaded, copying it to the router, and repeating the whole process whenever that server slows down. With WGOPilot™, **NordVPN®**, **Surfshark®**, **PIA®**, and **Mullvad®** require zero `.conf` or `.ovpn` files—just pick a Country/City Pool, a standalone individual server, or a Guided Flight Wizard and connect—while still supporting drag-and-drop `.conf` and `.ovpn` imports whenever you want custom profiles.
2. **Dynamic City/Country Pools vs. Individual Servers:** Many router guides assume WireGuard® can only connect to a single static server IP. Modern VPN providers serve **City & Country Pool hostnames**—separate provider-managed server pools behind a load-balanced / double-NAT ingress gateway, reachable **only via their pool domain** where the gateway dynamically assigns your backend server (individual servers inside a pool cannot be picked directly)—completely separate from each city's **Individual Servers** cluster. WGOPilot™ natively resolves, pairs, and dynamically re-binds pool hostnames via DDNS/Autopilot, while also letting you pick standalone individual servers whenever you want.
3. **Survives Restrictive Hotel, Airport & Office Wi-Fi Automatically:** When UDP WireGuard® is blocked, WGOPilot™ fails over to **OpenVPN® Stealth TCP `:443`**, then probes WireGuard® UDP every 30 minutes and automatically switches back to fast WireGuard® once UDP returns.
4. **Streaming TVs & Banking Apps Stop Breaking:** 1-click Device, Domain, and Wi-Fi SSID split-tunneling (`table 100`) keeps streaming boxes and banking apps working while every other device stays locked behind a strict zero-leak Kill Switch.
5. **Dial Home & Set-and-Forget Reliability:** Built-in Inbound VPN Travel Server (`WireGuard®` + `OpenVPN®`) with QR codes, Guest LAN Isolation, and fail-closed Double-Hop routing—running on pure POSIX `/bin/sh` + native OpenWrt® `ucode`/`rpcd` with **zero telemetry**, **100% opt-in alerts**, and **zero-residue uninstall** (`wgopilot --uninstall`).

---

<details>
<summary><strong>🛠️ Technical Architecture &amp; Feature Matrix</strong> <em>(Click to expand full Web Cockpit, Firewall, Autopilot &amp; CLI specs)</em></summary>

## Key Features

### Flight Control: Multi-Provider, Dual-Protocol & Web Cockpit
- **🎛️ `Cockpit` (`luci-app-wgopilot`)**: Responsive, zero-dependency Single-Page Application (SPA) powered by native OpenWrt® `rpcd` + `ucode` (`http://<router-ip>/wgopilot/`):
  - **4 Avionics Navigation Groups (15 Main Web Cockpit Route Hashes + `#/setup`, 16 Total)**:
    - **✈️ Flight Control**: 🎛️ `Cockpit` (`#/cockpit`), `🚀 Flight Wizards ▸` (`#/quick-setup`), 🌐 `Select Destination` (`#/servers`), 📁 `Config Files (.conf)` / `Config Files (.conf / .ovpn)` (`#/configs` — dynamic label based on whether OpenVPN® is active)
    - **🛡️ Routing & Security**: 🔀 `Split-Tunneling ▸` (`#/split-tunnel`), 🛡️ `Security & Leak Audit` (`#/leak-test`), 🛩️ `Inbound Server (Hangar)` (`#/server-mode` — 4 independent sibling cards with live WAN NAT posture status)
    - **⚙️ Tools & Tuning**: ⚙️ `Settings & Tuning ▸` (`#/settings`), ⚡ `Speedometer` (`#/speedtest`), 🩺 `Diagnostics & Recorder ▸` (`#/diagnostics`), 🛠️ `Maintenance Hangar ▸` (`#/maintenance`)
    - **📚 System & Records**: 🔔 `Push & Email Alerts` (`#/notifications`), 🔐 `Backup & Restore` (`#/backup`), 📝 `Pilot's Logbook` (`#/notes`), 📚 `Knowledge Base` (`#/help`) *(plus First-Flight Setup `#/setup` inside Flight Wizards)*
  - **🔍 Spotlight Search (`Ctrl+K` / `/`)**: Press `Ctrl+K` or `/` anywhere in the Web Cockpit to jump straight to any setting, card, or documentation topic—or type a city, country, or 3-letter IATA airport code (`clt`, `lhr`) to fly directly to a VPN destination!
  - **Dynamic SVG Network Topology Map**: Live visual topology on 🎛️ `Cockpit` showing LAN clients, Bypassed devices/domains, Active WireGuard®/OpenVPN® tunnel, Warm Standby peer, and Inbound `wgserver` peers.
  - **Real-Time System Integrity & Drift Alert Banner**: Continuously monitors **your configured security preferences** (Kill Switch, IPv6 Shield, DNS Leak Protection, Stealth TTL, Split-Tunnel rules, LAN subnet migration `ORPHAN_SUBNET_DEVICE`, and missing interface stanzas `INTERFACE_MISSING`), displaying a high-visibility alert with a 1-click **🛠️ Auto-Heal & Restore** button (`wgopilot repair-drift`).
  - **Cabin Seal (`STRICT`) Traffic Lock Active Banner, Unified Pause / Captive Portal Modal & Mobile Auto-Collapsed HUD**: On mobile viewports (`<= 640px`), the 4-gauge HUD automatically collapses on non-Cockpit pages (unless explicitly expanded) to maximize working space. When the VPN is disconnected while Cabin Seal is `STRICT`, Cockpit displays a prominent Traffic Lock Active banner (and CLI shows `Skies (WAN) : 🔒 Sealed by Cabin Seal`) with 1-click rescue actions (`🛫 Reconnect VPN`, `🔓 Temporarily Unseal`) plus the unified **Pause / Hotel Wi-Fi Captive Portal Assist** modal (`⏸️ Normal Temporary Pause` + `🏨 Hotel / Airport Wi-Fi Captive Portal Assist`).
  - **Guided Connection Recovery Modal**: Automatically launches if a WireGuard® or OpenVPN® connection fails to handshake or lacks Hardware Vault credentials, offering 5 in-place Card Popup recovery actions: *Retry Connection*, *Open Warm Standby & Failover*, *Check Hardware Vault Keys*, *Connect Safely on Hotel & Public Wi-Fi*, and *Network, MTU & DNS Tuning*.
  - **🚀 Flight Wizards Flyout Submenu (`10 Guided`)**: Groups the **🧭 3-Step Provider & Key Setup Wizard** (`#/setup` / CLI `P`) and **⚡ 9 Frequency-Ordered Multi-Setting Feature Wizards** (`#1` Keep Streaming TVs & Banking Working *(Split-Tunnel Bypass)*, `#2` Auto-Fix Drops & Slow Servers *(Autopilot + < 1s Standby)*, `#3` Block Ads, Trackers & Malware *(DNS Threat Shield)*, `#4` Connect Back Home While Traveling *(Inbound VPN Server + QR)*, `#5` Get Alerts If Internet or VPN Drops *(Opt-In Push & Email)*, `#6` Connect Safely on Hotel & Public Wi-Fi *(Captive Portal + MAC Privacy)*, `#7` Bypass Blocked Hotel & Office Wi-Fi *(OpenVPN® Stealth TCP :443)*, `#8` Fix Game Console Strict NAT (PS5 / Xbox) *(Direct WAN Gaming)*, `#9` Save Data on Cellular & Metered Hotspots *(Monthly Data-Cap Guard)*) directly in the Web UI sidebar flyout (`▸`) and interactive CLI (`Option 4`).
  - **`⋮` Related Cards In-Place Popup Modal**: Click `⋮` on any card across all 15 Web Cockpit screens to inspect or edit related cards in an interactive modal popup without leaving your current screen—complete with **✓ OK** field validation and **✕ Cancel** automatic snapshot undo.
  - **🪟 Single Canonical Homes & In-Place Card Popups**: Core subsystems maintain single canonical homes with convenient in-place card popups: **Autopilot & Warm Standby** is canonically hosted on 🛠️ `Maintenance Hangar` (`#/maintenance`) and accessible from ⚙️ `Settings & Tuning` (`#/settings`) via **`🛠️ Configure Autopilot & Standby`**, while duplicate full cards in Settings are replaced with fast popup launchers (`Workload Optimizer`, `DNS Speed Race`, `Probe MTU`, `Report & /tmp Cleanup`, and `Configure Schedules`).
  - **✈️ Universal Flight Progress Modal**: Every top-level menu navigation, flyout submenu switch, and in-place Card Popup displays a responsive loading modal while fetching fresh telemetry, dismissing automatically on the exact animation frame rendering finishes so the UI stays smooth, responsive, and flicker-free.
  - **📡 Multi-Router Site Label (`SITE_LABEL`)**: Customize a per-router badge (`🏷️ Austin-HQ`, `🏷️ Cabin-Router`) shown in the top header, browser tab title (`[Austin-HQ] WGOPilot™`), and every push/webhook/email notification.
  - **📢 Static Read-Only User Advisories (Opt-Out Ready)**: Fetches read-only notices from `popeye-d-sailor.github.io/catalog/advisories.json` daily at `04:15` via cron or on-demand via `wgopilot update --fetch-advisories` (`update_manager.sh --fetch-advisories`), displaying `low`/`medium`/`high`/`critical` banners in the Web Cockpit (`dismissAdvisory` RPC) and notices in the 42-column CLI (`[D]` dismiss). Automatically hidden when Discreet Mode is active and can be disabled anytime via `ADVISORIES_ENABLED=0` (zero telemetry).
- **🌐 `Select Destination` & 5 Built-In Providers (4 100%-Automated WireGuard® + Proton VPN® Hybrid)**: **NordVPN®**, **Surfshark®**, **Mullvad®**, and **PIA®** are **100% automated** for WireGuard® (zero `.conf` or `.ovpn` files needed); **Proton VPN®** uses a **hybrid model** (browsing live countries, cities, and server loads via Proton's public API while WireGuard® uses `.conf` profiles from the Proton VPN® web portal due to portal-side SRP-6a/2FA key generation, and OpenVPN® uses automated Vault credentials + `.ovpn` profiles—once imported, WGOPilot™ seals the key in Hardware Vault and manages Kill Switch, Split-Tunneling, Autopilot, Warm Standby, and Leak Audit). Features A–Z sorted countries & cities, OOM-safe disk-streamed relay catalogs, 3-letter IATA airport codes (`clt`, `mia`, `atl`, `lhr`), `[n/p]` country/city paging & `[a-z]` / `/a` instant letter jump, left-gutter `⭐` active markers, CLI `[B]` 42-col Gate Select picker menu, 1 Hz CLI progress spinner, **Provider-Aware Gate Mode** (`Surfshark® Standard` automatically offers **Provider Pool (Auto)** & **Static Config Mode**, while `Static IP` / `MultiHop` and `NordVPN®` offer **Fastest Server** & **Manual**), and custom shortcuts in `helpers/aliases.txt`.
  - **2-File Dynamic Provider Plug-In Architecture**: Core routing, firewall, CLI, and `rpcd` engines discover provider capabilities dynamically through a 2-file plug-in model—a POSIX `/bin/sh` adapter (`helpers/providers/<id>.sh`) paired with declarative UI metadata (`web/js/catalogs.js`). See [`helpers/providers/README.md`](./helpers/providers/README.md) and [`PROVIDERS_ROADMAP.md`](./PROVIDERS_ROADMAP.md).
- **📁 `Config Files (.conf / .ovpn)` & Per-File Hardware Vault Key Protection & Masking (`VAULT_MANAGED:<id>`)**:
  - Supports **Custom WireGuard® (`.conf`)** and **On-Demand OpenVPN® (`.ovpn`)** profiles for any VPN provider, with **Stealth TCP `:443`** firewall bypass (including reboot persistence via `init_wgopilot.sh` and pre-validated WireGuard® ↔ OpenVPN® cross-switching).
  - **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) are encrypted with a hardware-bound key (`MAC + CPU + .salt`), while shadow backups (`/etc/wgopilot/vault/.backup/*.enc`) are encrypted with a portable shadow key (`PORTABLE_SALT_KEY + .salt`) alongside `.hw_fp` (*encrypted at rest against casual file exfiltration; not against root access, `/etc/config/network` (required by OpenWrt® `netifd`), or unencrypted backup archives*). On backup restore, Travel Capsule recovery, or post-`sysupgrade` first boot, `vault.sh --rebind-all` automatically rebinds all secrets to the host router. Backups record `/tmp/sysinfo/board_name` in `/etc/wgopilot/.backup_board_name`, preserving the target router's native physical network and DHCP interfaces across different router models.
  - **Per-File Unique Vault Pointers, Master Inbound Key & Shadow Backup**: Imported `.conf` files automatically have their `PrivateKey` and `PresharedKey` extracted into the AES-256-CBC Hardware Vault (`/etc/wgopilot/vault/`, `0600`; *encrypted at rest against casual file exfiltration; not against root access, `/etc/config/network` (required by OpenWrt® `netifd`), or unencrypted backup archives*) using unique per-file `VAULT_MANAGED:<id>` (`conf_pk_<slug>`, `conf_psk_<slug>`) pointers with automatic cleanup (`--delete-conf-secrets`) on deletion, mirrored into a SHA-256 verified shadow backup (`/etc/wgopilot/vault/.backup/`). Inbound WireGuard® Server master key (`wgserver_privkey`) and all 9 notification secrets (including `NOTIFY_SMTP_USER`) are securely encrypted in the Hardware Vault and passed strictly via scoped `@env:WGOPILOT_SEC_*` environment variables—never exposed in `/proc/<pid>/cmdline`. When needed outside WGOPilot™, click **`📥 Export .conf (Restore Keys)`** to download a standalone `.conf` with keys re-inserted.
  - **Strict Provider & Direction Isolation**: Profiles are isolated in `wg_config/{nordvpn,surfshark,mullvad,proton,pia,standby}/`, with custom profiles separated into `wg_config/custom/outbound_vpn/` (outbound VPN client tunnels) and `wg_config/custom/inbound_server/` (generated road-warrior & site-to-site client `.conf` files for `wgserver`).

### Routing & Security: Split-Tunneling, Leak Audit & Inbound Hangar
- **🔒 Cabin Seal (Strict Kill Switch)**: Strict OpenWrt® UCI firewall rules (`fw4` `nftables` / `fw3` `iptables`) and conntrack flushing block primary `lan -> wan` leaks instantly if the tunnel stalls or disconnects (seals the primary `lan -> wan` forwarding zone by default, leaving custom Guest/IoT firewall zones independent unless explicitly routed), with explicit confirmation before disarming (`[A]`).
- **🎯 Zero-Leak Control-Plane WAN Pinning (`helpers/fetch_api.sh` + Table 100)**: When the VPN tunnel is down and Strict Cabin Seal is armed, router-originated control-plane requests (VPN provider API server discovery, DoH fallback to `1.1.1.1`/`9.9.9.9`, and endpoint route pinning) use Policy Routing Table 100 and ephemeral `/32` WAN host routes on the router's own socket (`OUTPUT`)—while `lan -> wan` forwarding and router `dnsmasq` WAN queries remain strictly blocked (`REJECT`/`DROP`) so LAN client devices can never leak a single packet.
- **🔀 `Split-Tunneling` (4-Policy LAN Routing & Domain PBR)**:
  - **4-Policy LAN Device Split-Tunneling (`wgopilot split`) & Bedtime Pause**: Assign connected devices to 4 discrete policies: `VPN Encrypted` (`vpn`, default), `Direct WAN Bypass` (`wan` / `/etc/wgopilot_devices.conf` via Linux Table 100 with DNS DNAT protection), `VPN-Only Strict` (`vpn_only` / `/etc/wgopilot_devices_strict.conf` dropping WAN forwarding + per-device IPv6 MAC-drop enforcement if VPN drops), or `Internet Paused` (`block` / `/etc/wgopilot_devices_blocked.conf` blocking all IPv4 and IPv6 MAC-matched traffic for parental or quarantine control)—plus **🌙 Scheduled Bedtime Pause** (`DEVICE_BEDTIME_SCHEDULE` / `DEVICE_BEDTIME_IPS`, `#/split-tunnel` or CLI `5 -> 1 -> B`)—persisted across `sysupgrade`, backups, and Travel Capsules.
  - **1-Click `dnsmasq-full` Installer & Kernel Mismatch Diagnostics**: `#/split-tunnel` detects whether router `dnsmasq -v` supports `nftset` and provides a 1-click `📦 Install dnsmasq-full Now` button; `pkg_install` captures package manager stderr to diagnose kernel `vermagic` mismatches versus storage or network errors.
  - **Domain Bypass (`wgopilot bypass`)**: Route streaming services (Netflix, Disney+, Prime, Tubi) and banking apps straight out native ISP WAN via Dnsmasq `nftset` (`fw4`) / `ipset` (`fw3`).
- **🛡️ `Security & Leak Audit`**: 5-vector external public IP, DNS resolver, IPv6 leakage (including DS-Lite / MAP-E / 464XLAT transition-WAN `wgopilot_v6_out_guard`), and firewall zone verification (`wgopilot --leak-test`), plus competing daemon detection (`wgopilot --conflicts`, including GL.iNet® `gl_dns`, `tor`, and `gl_ipv6` conflict advisories).
- **🛩️ `Inbound Server (Hangar)` & Remote Management Guard (`#/server-mode`)**: Structured as **4 independent sibling cards** (`Inbound Server Status & Controls` showing `Public WAN`, `Double-NAT Port Forward Verified`, or `CGNAT Mesh Backup` posture; `Connected Peers & QR Codes` with **`📱 View All Client QR Codes`** and **`✏️ Rename Client`**; `Remote Management Guard (Away Mode)`; and `Router Wake-on-LAN & Local Tools`). Hosts a **4-Door Inbound Travel Server**—WireGuard® (`wgserver`, `10.10.10.1/24`, **Door 1:** UDP `:51821` + **Door 2:** Stealth UDP `:443 -> :51821`) and optional OpenVPN® Travel Server (`ovpn_server`: **Door 3:** Stealth TCP `:443 -> :11940` + **Door 4:** Fast UDP `:1194` for UDP-blocked hotel/airline Wi-Fi) with **4-Door Self-Test** (`🚪 Verify 4 Travel Doors`, CLI `6 -> V` / `wgopilot server --test-doors`) and Priority `988`/`991` Double-Hop compatibility—plus 6-topology WAN/IPv6 detection (`--interface`, `[IPv6]:Port`), 7-provider dual-stack DDNS (`duckdns`, `noip`, `dynu`, `cloudflare`, `freedns`, `custom_url`, `openwrt_ddns`), **Active Travel Session Self-Lockout Guard**, per-peer Split-Tunneling & Live Traffic Inspector support, Peer Expiry (`24h`–`90d`), Away Mode Proceed/Cancel Guard & 5 Footgun Safety Interlocks, and zero-port-forwarding **Tailscale® (`tailscale0`) / ZeroTier® (`zt+`)** Kill-Switch exemption.

### Tools & Tuning: Settings, Speedometer, Diagnostics & Maintenance Hangar
- **⚙️ `Settings & Tuning`**: **Safe Edit & Save** (Changes wait safely until you click **✓ OK** or **💾 Save Changes**; clicking **✕ Cancel** undoes everything instantly.), Smart DNS Engine & Resolver Race (`wgopilot dns fastest`), Path MTU auto-probing (`wgopilot mtu auto`, default `MTU=1350`), **5-Profile VPN Workload Optimizer** (`wgopilot optimize`) bidirectionally synced with the **5 Cockpit 1-Click Flight Mode Presets** (`streaming`, `gaming`, `p2p`, `privacy`, `wholehome` — with `standard` accepted as an alias for `wholehome`) and RAM-scaled kernel buffers, **Regional Pool (`pool`)** stability (separate provider-managed pool domains such as `NordVPN®` `*.wg.nordhold.net` / `Surfshark®` `*.prod.surfshark.com`, pairing the pool-resolved ingress gateway IP + exact Curve25519 `PublicKey` with **Active Stream Guard `1500 KB/s`**), **Input Border Key (`🟢 Recommended`, `🟡 Custom Value`, `🔵 Unsaved` / CLI `[=]` & `[*]`)**, Hardware Status LED **`💡 Blink LED (3s)`** test (filtering out generic unnamed `led` devices), Stealth TTL spoofing, and CLI text editor selection (`vi` vs. easy-to-use `nano`).
- **⚡ `Speedometer`**: Live throughput speedtest (`wgopilot speedtest`), regional gate ping comparison (`wgopilot ping`), and 1Hz real-time kernel bandwidth gauge (`wgopilot -sp`).
- **🩺 `Diagnostics & Recorder`**: Pre-Support 12-Point Self-Analyzer & Auto-Doctor (`wgopilot doctor [--fix]`) featuring live **Connection Stability Counters** (`Tunnel Drops`, `Handshake Timeouts`, `DNS Lookup Errors`) with an expandable **syslog excerpt drawer** when `> 0` and 100% in-place Card Popup / Auto-Fix button coverage, inline **ISP WAN vs. VPN Bottleneck Analyzer** & **VPN vs. WAN Domain Checker** cards directly on `#/diagnostics`, shareable ASCII **Flight Data Card** (`wgopilot card`), 10-Control Enterprise Compliance Audit (`wgopilot compliance`), OpenMetrics exporter (`wgopilot metrics`), Zero-Exposure Support Flight Recorder (`wgopilot debug`), and automated `/tmp` diagnostic report retention cleanup (`REPORT_CLEANUP_DAYS`, default 7d + 1-click cleanup).
- **🛠️ `Maintenance Hangar`**:
  - **Autopilot & Warm Standby (Unified Dual Card)**: Canonical home on `#/maintenance` (and `maint-autopilot` popup) with **Autopilot Check Schedule** and clickable **Last Autopilot Event** log viewer, CLI Option `8 -> 1` / `8 -> 2` (`helpers/autopilot.sh`), and a clean consolidated summary row on `#/settings` (`🛠️ Configure Autopilot & Standby`).
  - **Mode-Aware Warm Standby Selector (`STANDBY_GATE`)**: Pre-stages a standby WireGuard® peer in kernel RAM for sub-second (< 1s) recovery. Supports **Auto-Follow** (default, auto-selecting the closest alternate regional pool domain in *Pool* mode or 2nd-fastest standalone server in *Server* mode), Top 5 Regional City Pool domains (*Provider Pool* mode), Standalone Individual Servers (*Fastest Server* mode), or uploaded backup profiles (`conf:<name>.conf`). Unpinning immediately re-arms Auto-Follow in the background (with a 5-second non-blocking timeout) and restores `STANDBY_MODE="auto"`.
  - **Autopilot (Self-Healing Monitor, `wgopilot autopilot`) & Smart Loss/RTT Failover**: Periodically audits WireGuard® handshake freshness, server load, and throttling. Features **Smart Packet-Loss & Latency RTT Thresholds** (`MAX_LOSS_PCT=40` / `MAX_RTT_MS=450` defaults; `15%` / `250ms` in the Streaming preset) backed by an **independent dual-ASN ICMP probe (`8.8.8.8` / `9.9.9.9`)** and **2-strike confirmation (5s retry)** so transient blips never trigger false failovers, **Same-City Provider Pool Refresh** (attempting 1 fresh backend IP in the active city in ~2–3s before jumping to a Standby city), **30-minute Stealth TCP `:443` WireGuard® UDP failback probing** (automatically restoring primary WireGuard® when UDP connectivity returns) with **reboot persistence** (`init_wgopilot.sh`), and a **15-minute Router System Health Monitor** (`SYSTEM_HEALTH`: auto-restarts stopped `rpcd`, `uhttpd`, or `dnsmasq` daemons and alerts on `/overlay` or `/tmp` `>= 90%` capacity with a 6h cooldown).
  - **Custom `.conf` Dual-Unreachable Safety Net & Continuous Auto-Retry**: When using uploaded `.conf` files (`PROVIDER=custom`) with a pinned standby `.conf`, if both Primary and Standby profiles fail handshakes, Autopilot keeps Cabin Seal locked (`STRICT` mode blocks leaks), keeps the interface up to **continue auto-retrying every 5 minutes**, logs `CONF_DUAL_DOWN` to `/tmp/vpn_autopilot.log` and syslog, and dispatches rate-limited alerts. As soon as either profile recovers, Autopilot automatically restores the tunnel, clears the outage state, logs `CONF_RESTORED`, and sends a **VPN Tunnel Restored** recovery notification.
  - **Small-Flash, Low-RAM & Auto-`.gz` Web Assets**: Country cities cache in `/tmp/wgopilot_cache` is packed into a single `cities_by_cc.txt` file (~2.4 KB instead of 130 separate 4 KB `tmpfs` pages), inactive provider relay caches are automatically pruned (`-88%` `/tmp` RAM), and `bin/setup.sh` pre-compresses `.js`/`.css` assets to `.gz` siblings when `nginx` is active (deleting raw files only when `nginx` `gzip_static` + `--gzip-only` are both explicitly active) and removes `.gz` siblings under `uhttpd` to recover ~600 KB of `/overlay` flash.
  - **Atomic Concurrency Locking & Flash Guard**: PID-aware atomic `mkdir` mutex locks and diff-before-write (`cmp -s`) NAND flash protection.

### System & Records: Alerts, Vault Backups, Logbook & Knowledge Base
- **🔔 `Push & Email Alerts` (`wgopilot notify`)**: **100% opt-in and disabled by default** (nothing is ever sent off your router unless you explicitly enable and configure your own destination). Zero-daemon event alerts via **`ntfy.sh`**, **Discord® Webhooks**, **Telegram® Bot API**, **SMTP Email** (including genuine **RFC-2045 `multipart/mixed` MIME email attachments** with `System Gateway` sender for Travel Capsules), and **Custom JSON Webhooks** (plus Dead-Man's Switch heartbeats). Every notification includes the **Router Name (`SITE_LABEL` / hostname)**, live **Tunnel Status (`🟢 Connected` / `🔴 Disconnected`)**, and **Cabin Seal Status (`🛡️ STRICT` / `⚪ OFF`)**, dispatches **`REMOTE_GUARD` (`🛫 [<Router>] [AWAY MODE] Remote Guard`)** alerts when WAN IP or NAT posture changes (auto-updating Inbound Server `.conf` endpoints, syncing DDNS, engaging Tailscale®/ZeroTier® mesh backup, or auto-healing `wgserver`) plus **`SYSTEM_HEALTH`** alerts (15m daemon auto-restart & `/overlay` / `/tmp` `>= 90%` storage warnings, 6h cooldown), and automatically pulls & updates rotated server `PublicKey` entries (`PUBKEY_STALE`).
- **🔐 `Backup & Restore` (`wgopilot -b`)**: Create router snapshots (`.tar.gz` or optional passphrase-encrypted `.tar.gz.enc` with inline **Encrypt Snapshot** toggle; Vault keys remain encrypted at rest against casual file exfiltration, not against root access, `/etc/config/network`, or unencrypted backup archives), keep auto-rollback `.bak` files (`/etc/config/network` only) cleanly separated in a collapsible section from full snapshots, generate timestamped Travel Capsules (`sys-gateway-diag-YYYYMMDD-HHMM.bin`), download snapshots to your PC, or upload & restore with Tar-Slip/symlink security validation.
- **📝 `Pilot's Logbook` & 📚 `Knowledge Base` (`#/help`)**: Persistent per-topic router engineering notes (`wgopilot notes`) and a built-in **Categorized Knowledge Base** featuring a **3-Track Quick-Start Hub**, **Interactive Glossary** (clickable `.glossary-term` terms opening centered definition popups plus full A–Z lookup), and **Symptom → Fix Troubleshooting** (`wgopilot manual` or CLI `? -> G` / `? -> T`).

### 42-Column Mobile SSH CLI Cockpit (`wgopilot` — 1:1 Web-Aligned 4-Group Menu)
- **42-Column CLI Standard**: Formatted to fit without wrapping on mobile SSH clients (Termius, JuiceSSH) and serial consoles:
  - `1) ⚡ Connect / 🛑 Disconnect VPN` • `2) 🌐 Select Destination (Cities / Aliases; @=Quick Alias)` • `3) 📁 Config Files (.conf / .ovpn)` • `4) 🚀 Flight Wizards (10 Guided)` • `5) 🔀 Split-Tunnel (Devices & Apps)` • `6) 🛩️ Inbound VPN Server (Hangar)` • `7) 🩺 Diagnostics, Speed & Leak Audit (17 Tools)` • `8) 🛠️ Maintenance, Autopilot & Backup` • `9) ⚙️ Settings, Vault, Alerts & Stealth` • `?) 📚 Help, Logbook & Deals` • `/) 🔍 Search` • `0) 🚪 Exit`
- **Universal Sub-Menu Navigation & TTY-Gated ANSI Output**: Every sub-menu includes `J) 🔗 Related tools`, unified `0) ⬅️ Previous Menu (or Enter/q)` footer, 1 Hz CLI progress spinner during remote/cache operations, context-aware `Next:` action bars, `Before -> After` setting confirmation, choice of `vi` or `nano` text editor (`9` ➔ `1` ➔ `E`), `00` instant Main Cockpit return, and clean plain-text output when piped or when `NO_COLOR` / `TERM=dumb` is set.

</details>

---

### Documentation Library
- **[🔒 Enhanced Security, Privacy & Continuity Controls](#enhanced-security-privacy--continuity-controls)** — In-app documentation and configuration guidance for enhanced security, continuity controls, and operational safety built into the authenticated Web Cockpit and CLI.
- **[📚 User Guide (`./docs/USER_GUIDE.md`)](./docs/USER_GUIDE.md)** — Step-by-step handbook for Home Users & Travel / Remote Access (First-Flight Wizard, Web Cockpit SVG Topology & Drift Banner, `⋮` In-Place Popups, Interactive SSH Cockpit hotkeys, `vi`/`nano` editor choice, Remote Access While Kill Switch Is Active, Per-File Vault Pointers & `.conf` Export, Hotel Captive Portal Release, OpenVPN® Stealth TCP `:443`).
- **[🛡️ Admin & Fleet Guide (`./docs/ADMIN_GUIDE.md`)](./docs/ADMIN_GUIDE.md)** — Guide for Business Admins, Network Engineers & Multi-Router Fleet Managers (Complete One-Shot CLI Automation Suite, Remote Router Access Behind Kill Switch & CGNAT via Tailscale®/ZeroTier® or `wgserver`, Per-File Vault Shadow Backups, Zero-Leak Control-Plane Routing, Atomic Concurrency Locking, Rich Notification Telemetry & Firmware Upgrade Survival).
- **[⚡ Quick Reference (`./docs/QUICK_REFERENCE.md`)](./docs/QUICK_REFERENCE.md)** — 1-page cheat sheet of all one-shot CLI verbs, interactive CLI Cockpit hotkeys (`1`–`9`, `?`, `/`, `0`, `A`, `B`, `G`, `@`, `W`, `I`, `O`, `L`, `V`, `C`, `R`, `J`, `00`), Picker shortcuts (`W<n>`, `S<n>`), and Web Cockpit routes.
- **[📡 Architecture & Internals (`./docs/ARCHITECTURE.md`)](./docs/ARCHITECTURE.md)** — Deep technical reference (Dual-Engine `wgopilot` + `tun_ovpn` lifecycle, Zero-Leak Control-Plane WAN Pinning via `helpers/fetch_api.sh` & Table `100`, Atomic Concurrency Locking, `fw4` `nftables` vs `fw3` `iptables`/`ipset` chains, Hardware Vault `VAULT_MANAGED:<id>` & shadow backup cryptography, `rpcd` RPC catalog, and Core Engineering Pillars).
- **[📝 Release Changelog (`./CHANGELOG.md`)](./CHANGELOG.md)** — Full release history and feature inventory for **WGOPilot™**.
- **[🗺️ Public Roadmap (`./ROADMAP.md`)](./ROADMAP.md)** — Planned `v1.1+` user-facing features and improvements after `v1.0.0`.
- **[🔌 Provider Integration Roadmap (`./PROVIDERS_ROADMAP.md`)](./PROVIDERS_ROADMAP.md)** — Eligibility guide, funding tracks, and voting queue for additional automated VPN providers.
- **[🔒 Dual License Agreement (`./LICENSE.md`)](./LICENSE.md)** — Personal Free & Commercial License terms, local cryptographic custody policy, trademark attributions, and zero-telemetry guarantee.

---

### Enhanced Security, Privacy & Continuity Controls

Detailed documentation, configuration steps, and operational safety guidance for enhanced privacy and continuity controls are built directly into the authenticated Web Cockpit (**❓ Help & Knowledge Base** and **⚙️ Settings → Section 4**) and interactive CLI (enter `--pilot` at the Cover Mode prompt to unlock the Pilot menu; see `wgopilot -h` for CLI flags) on your router.

#### Opt-In Travel, Privacy Standby & Discreet Mode Disclosure
- **100% Disabled by Default (Explicit Opt-In Only):** All optional travel and privacy standby features—including Discreet UI Mode, Encrypted System & Travel Capsules, physical button triggers, cold-boot guards, and system-style service/cache names such as `/usr/libexec/netifd-health`, `14-eth-coalesce`, `mtd-cal-*.bin`, and optional secondary login hooks—are **100% disabled by default** and are **never installed or activated** unless you explicitly unlock the in-app Safety Briefing and enable them yourself.
- **Dedicated User-Chosen Secondary Privacy / Duress Password:** If you opt in to Secondary Privacy Login, you configure a **dedicated secondary password** explicitly distinct from your normal router admin password—so normal login typos can never trigger a reset.
- **Honest Flash Storage Sanitization Caveat:** When a cleanup or uninstall pass runs, WGOPilot™ performs a **best-effort file overwrite + flash-balloon pass** before unlinking files; because NAND/NOR flash wear-leveling may retain unallocated blocks, a **full factory reset is recommended for maximum assurance**.
- **Full Auditability:** Every optional travel and privacy standby hook can be inspected directly in [`helpers/censorship_shield.sh`](./helpers/censorship_shield.sh).

---

## OpenWrt® Version Compatibility Matrix (21.02 – 25.12)

| OpenWrt® Release | Package Manager | Firewall & Domain Sets | Web Cockpit (`rpcd`) & LuCI | Status |
| :--- | :---: | :---: | :---: | :---: |
| **OpenWrt® 25.12+** | `apk` (or `opkg`) | `fw4` (`nftables` + `nftset`) | Native `ucode` (`rpcd-mod-ucode` + LuCI ucode) | 🟢 **Tier-1 Native** |
| **OpenWrt® 24.10** | `opkg` | `fw4` (`nftables` + `nftset`) | Native `ucode` (`rpcd-mod-ucode` + LuCI ucode) | 🟢 **Tier-1 Native** |
| **OpenWrt® 23.05** | `opkg` | `fw4` (`nftables` + `nftset`) | Native `ucode` (`rpcd-mod-ucode` + LuCI ucode) | 🟢 **Tier-1 Native** |
| **OpenWrt® 22.03** | `opkg` | `fw4` (`nftables` + `nftset`) | Auto-installs `rpcd-mod-ucode` + LuCI JS View | 🟢 **Tier-1 Native** |
| **OpenWrt® 21.02** *(incl. GL.iNet® 4.x)* | `opkg` | `fw3` (`iptables` + `ipset`) | POSIX shell `/usr/libexec/rpcd/wgopilot` bridge (100% 197/197 core RPC parity) + LuCI JS View | 🟢 **197/197 RPC Parity** |

### Tested Hardware & Known Quirks

- **Primary live hardware:** Linksys® WRT1900ACS (`mvebu`, ARMv7, 512 MB RAM) running OpenWrt® `24.10` and `25.12` (`fw4`/`nftables`), with CI/emulator coverage across `21.02`–`25.12` (`fw3`/`fw4`, `opkg`/`apk`) and low-RAM `64–128 MB` profiles.
- **Domain split-tunneling requires `dnsmasq-full`:** Stock OpenWrt® ships `dnsmasq` without `nftset`/`ipset` support. The Split-Tunneling page detects this and offers a 1-click installer; if you run a snapshot build, kernel `vermagic` mismatches may block installation until packages match your kernel.
- **Flash headroom on 16 MB routers:** Reserve ~3 MB free on `/overlay` (measured core compressed footprint is ~2.31 MB on JFFS2/UBIFS; 32 MB+ flash recommended if also installing optional `openvpn-openssl` + `dnsmasq-full`). City caches live in `/tmp` RAM and inactive provider relay caches are pruned automatically.
- **GL.iNet® stock firmware coexistence:** `setup.sh` adds `/etc/nginx/gl-conf.d/wgopilot.conf` so the Web Cockpit is reachable on port 80 alongside the stock panel. Stop GL.iNet®'s built-in VPN client (`gl_dns`, `gl_ipv6`, `tor`) to avoid competing firewall rules.
- **Flash overwrite caveat:** NAND/NOR wear-leveling can keep unallocated blocks after file deletion, so overwrite passes are best-effort; run a factory reset when retiring or transferring a router.

---

## Complete One-Shot CLI Reference

One-shot `wgopilot` subcommands for SSH scripts and cron jobs:

| Category | Command | Description |
| :--- | :--- | :--- |
| **🌐 Connection & Destinations** | `wgopilot` | Launch the interactive 42-column Cockpit dashboard |
| | `wgopilot up\|down\|status` | Connect to last destination, disconnect VPN, or print live flight status |
| | `wgopilot pause [1-120]\|resume` | Temporarily step onto direct ISP WAN for 1–120 minutes (default 15m, saving & restoring Cabin Seal) or resume VPN immediately |
| | `wgopilot <iata\|alias\|country>` | Fly directly by airport code, alias, or country (`wgopilot clt`, `wgopilot fr`) |
| | `wgopilot -s <code\|alias>` | List and connect to standalone individual servers in a destination city or alias |
| **🩺 Speed, Diagnostics & Self-Healing** | `wgopilot speedtest` / `wgopilot ping` | Run live payload throughput speedtest or regional latency ping test |
| | `wgopilot doctor [--fix\|--json]` | Run 12-point Pre-Support Self-Analyzer & Auto-Doctor (`--fix` to auto-heal) |
| | `wgopilot card [--save]` | Generate shareable ASCII Flight Data Card (`--save` to `/tmp`) |
| | `wgopilot drift` (`--check-drift`) | Audit live firewall, routing, IPv6, and PBR rules against your configured settings |
| | `wgopilot repair-drift` (`--repair-drift`) | Auto-heal and restore your configured UCI/firewall/routing state without dropping VPN |
| | `wgopilot repair` (`--repair`) | Dispatch router to Maintenance Hangar for full self-healing repair |
| | `wgopilot self-heal` | Re-verify and restore symlinks, LuCI/RPCD hooks, and `/tmp` DNS after OpenWrt® upgrade |
| | `wgopilot --leak-test` / `--conflicts` | Run 5-vector DNS/IPv6/Kill-Switch leak audit or scan for competing daemons |
| **⚙️ Tuning & Network Advisor** | `wgopilot mtu [auto\|<1200-1500>\|--raw\|--json]` | Probe optimal path MTU (`auto`), set a specific WireGuard® MTU, or read `MTU` (`--raw`/`--json`) |
| | `wgopilot dns [fastest\|race\|<ip>\|--raw\|--json]` | Benchmark & apply fastest DNS resolver (`fastest`/`race`), set DNS mode, or read `DNS` (`--raw`/`--json`) |
| | `wgopilot optimize [--audit\|--apply\|--reset] [streaming\|gaming\|p2p\|privacy\|wholehome]` | Audit or apply workload-specific sysctl, MTU, keepalive, and socket buffer tuning profile (synced with Cockpit Flight Mode Presets) |
| **🛡️ Dual-Protocol & High Availability** | `wgopilot ovpn [status\|up\|down\|install\|remove\|tcp\|udp]` | Manage On-Demand OpenVPN® Engine, tunnel state, and Stealth TCP `:443` |
| | `wgopilot standby [status\|pin\|unpin\|swap\|refresh]` | Inspect, pin/unpin, instant-swap (`< 1s`), or refresh Warm Standby peer |
| | `wgopilot autopilot [status\|on\|off\|log]` | Control Autopilot daemon or inspect incident logs |
| **🔀 Split-Tunneling & Bypass** | `wgopilot bypass [list\|add <domain>\|del <domain>]` | List, add, or remove Domain Split-Tunneling entries (`nftset`/`ipset`) |
| | `wgopilot split [add <ip> [name] [pol]\|policy <ip> <vpn\|wan\|vpn_only\|block>\|preset <name>]` | Manage 4-policy LAN device routing (VPN, WAN bypass, Strict VPN-only, Paused) or apply a preset |
| **📚 Services & Administration** | `wgopilot server [status\|start\|stop\|add\|remove\|qr\|conf\|--test-doors]` | Manage 4-Door Inbound Server (`wgserver` + OpenVPN®), peer provisioning & 4-Door Self-Test |
| | `wgopilot pf [status\|on\|off\|refresh]` | Manage dynamic NAT-PMP / PIA® port forwarding daemon |
| | `wgopilot notify [status\|test\|on\|off]` | Configure push/webhook/email notifications or send a router-identified test alert |
| | `wgopilot get [KEY] [--raw\|--json]` / `set <KEY> <VAL>` | Read config keys (plain, `--raw`, or `--json`) or update settings via the shared settings API |
| | `WGOPILOT_NON_INTERACTIVE=1` *(env)* | Force zero-prompt scripting mode (exits with code `2` when interactive TTY is required or an unknown `--flag` is passed) |
| | `wgopilot cache rebuild` | Rebuild local provider server and city catalog cache |
| | `wgopilot update [--fix\|--fetch-advisories]` | Apply in-place software updates, auto-fix & retry after rollback, or fetch static User Advisories |
| | `wgopilot web [--restart]` | Inspect Web Cockpit URL & daemon health or restart `rpcd` + `uhttpd` |
| | `wgopilot compliance [--json]` | Run 10-control security & compliance audit (`A+` to `C` grade) |
| | `wgopilot --uninstall` / `bin/uninstall.sh [-y]` | Cleanly uninstall WGOPilot™ (`-y` for non-interactive removal) and restore stock router networking |
| **🔒 Security & Continuity** | `wgopilot rotate [target]` | Rotate active VPN exit IP / server (WireGuard® or OpenVPN®) |
| | `wgopilot --stealth <on|off|status>` | Toggle Stealth Anti-DPI framing, DoH bootstrap, HTTPS clock sync & MTU 1320 preset |
| | `wgopilot --cold-boot-guard <off|discreet_standby|smart_standby|deadman_10m|confirm|status>` | Configure or confirm Cold-Boot Power-Loss Guard (`--cold-boot`) |
| | `wgopilot --clear-browser-cache` | Send cache/storage clearing headers for browser hygiene |
| | `wgopilot --wan-uplink [status|scan|<iface>|auto]` | Select upstream WAN / USB tether / hotspot uplink (`--uplink`) |
| | `wgopilot --captive-portal [start [mins]|stop|status]` | Launch or manage hotel/airport captive portal assist (`--captive`) |
| | `wgopilot --awg-preset [off|mobile_light|dpi_balanced|stealth_max]` | Apply AmneziaWG anti-DPI packet framing preset (`--awg`) |
| | `wgopilot --double-hop <on|off>` | Toggle Double-Hop routing for inbound server travel peers |
| | `wgopilot --isolate-lan <on|off>` | Toggle Guest LAN Isolation (Internet-only guest VPN + UDP :443) |
| | *(Web / Menu-Only)* `--pilot` prompt | Enter `--pilot` inside the interactive Cover Mode prompt to unlock the Pilot menu; Domestic Bypass, WAN MAC Privacy, DNS Shield & Discreet Mode are configured in Web Cockpit (`#/settings` → Section 4) or CLI `9 → 6` |

---

## Repository Architecture

```text
wgopilot/
├── install.sh                # Universal one-command installer (OpenWrt 21.02–25.12)
├── VERSION                   # Canonical semantic version file (e.g. 1.0.0)
├── LICENSE.md                # WGOPilot™ Non-Commercial & Commercial Dual License Agreement
├── NOTICE                    # Apache 2.0 LuCI & third-party trademark attributions
├── CHANGELOG.md              # Full semantic version release history
├── README.md                 # Project overview, feature matrix & quick start
├── bin/                      # Core CLI executable & lifecycle provisioning scripts
│   ├── wgopilot              # Main executable CLI and 42-column Cockpit dashboard
│   ├── setup.sh              # Automated system provisioning & dependency installer
│   └── uninstall.sh          # Clean uninstaller (restores stock OpenWrt firewall)
├── docs/                     # Comprehensive documentation library
│   ├── USER_GUIDE.md         # Home User, Streaming & Travel Router guide
│   ├── ADMIN_GUIDE.md        # Business Admin, Fleet Manager & Security Engineer guide
│   ├── QUICK_REFERENCE.md    # 1-page CLI verb, hotkey & Web Cockpit route cheat sheet
│   ├── NOTIFICATIONS.md      # Complete 26-event push, email & webhook alert reference guide
│   └── ARCHITECTURE.md       # Deep routing, firewall, vault & RPC internals reference
├── web/                      # Web Cockpit SPA (index.html, css/cockpit.css, 13 modular js/*.js incl. app.js & docs.js, inline SVGs in js/theme_icons.js)
├── rpcd/                     # OpenWrt ucode RPCD backend, 21.02 shell bridge & LuCI ACLs
├── luci/                     # LuCI package Makefile, menu integration & fallback JS view
│   └── Makefile              # OpenWrt LuCI package build definition (luci-app-wgopilot)
├── helpers/
│   ├── common.sh             # Universal core library (locking, networking, pkg_mgr, fw4/fw3, flash guard)
│   ├── aliases.txt           # Custom destination shortcut database (e.g. home, work, streaming)
│   ├── airports.txt          # Built-in 225+ global IATA airport code database
│   ├── fetch_api.sh          # Zero-leak control-plane API fetcher (Table 100 / ephemeral WAN route pinning)
│   ├── openvpn_engine.sh     # On-Demand OpenVPN® engine, .ovpn sanitizer & Stealth TCP :443
│   ├── server_manager.sh     # Inbound WireGuard Hangar, QR provisioning & Away Mode guard
│   ├── server_picker.sh      # Real-time server discovery, pool gateway & picker engine
│   ├── location_picker.sh    # Interactive country/city/IATA browser
│   ├── lookup_city.sh        # Country, city pool, airport code & alias resolver
│   ├── alias_manager.sh      # Custom destination alias manager
│   ├── config_picker.sh      # WireGuard .conf file manager, Vault protection & standalone exporter
│   ├── import_wizard.sh      # External .conf auto-classifier and batch importer
│   ├── autopilot.sh          # Autopilot self-healing monitor, Warm Standby & OpenVPN TCP :443 failover
│   ├── standby_manager.sh    # Warm Standby (< 1s instant failover) manager
│   ├── split_tunnel.sh       # Policy-Based Routing (PBR) device & interface bypass manager
│   ├── domain_bypass.sh      # Dnsmasq nftset (fw4) / ipset (fw3) domain streaming bypass
│   ├── port_forward.sh       # Proton VPN® NAT-PMP & PIA dynamic port-forwarding daemon
│   ├── firewall_manager.sh   # Cabin Seal (Kill Switch) & zone rules controller
│   ├── conflict_detector.sh  # Detects competing VPN/PBR daemons (mwan3, pbr, tailscale)
│   ├── key_manager.sh        # Curve25519 key generation, auto-healed PublicKey sync & canary auditor
│   ├── vault.sh              # Hardware-bound AES-256-CBC Vault (VAULT_MANAGED:<id> + .backup/ shadow)
│   ├── settings_manager.sh   # Preferences manager (MTU, Keepalive, Provider, DNS, TTL, Editor, Updates)
│   ├── settings_api.sh       # Non-interactive JSON settings & site label API for RPCD/CLI
│   ├── update_manager.sh     # In-place software update engine, version checker & auto-update cron
│   ├── uci_defaults_restore.sh # First-boot & post-upgrade self-healing hook (wgopilot self-heal)
│   ├── maintenance_api.sh    # Non-interactive JSON maintenance & Autopilot API
│   ├── repair_wizard.sh      # Maintenance Hangar automated self-healing repair wizard
│   ├── network_advisor.sh    # 12-point Pre-Support Doctor, Flight Data Card, DNS race & MTU analyzer
│   ├── optimizer.sh          # Workload profiles, MTU path discovery & kernel socket buffer tuner
│   ├── diagnostics.sh        # System diagnostics probe, compliance audit & Prometheus metrics
│   ├── usage_tracker.sh      # Per-day/per-month bandwidth accounting & rolling RTT tracker
│   ├── speedometer.sh        # 1Hz kernel telemetry and ASCII bandwidth gauge
│   ├── benchmark.sh          # Payload throughput and latency ping benchmarker
│   ├── leak_test.sh          # DNS resolver, IPv6, and kill switch auditor
│   ├── notification_manager.sh # Router-identified push/webhook/email notification engine + Dead-Man's Switch
│   ├── cron_manager.sh       # Crontab scheduler for cache sync and autopilot
│   ├── backup_manager.sh     # Flash-guarded config snapshot, PC download/upload & restore
│   ├── led_manager.sh        # Hardware front-panel LED trigger controller
│   ├── help_viewer.sh        # Interactive 42-col contextual documentation & logbook engine
│   ├── help/                 # Built-in 42-column CLI topic manuals
│   └── providers/            # Provider adapters (NordVPN, Surfshark, Mullvad, Proton, PIA, Custom)
└── wg_config/                # Isolated profile storage by provider and direction
    ├── nordvpn/              # NordVPN WireGuard & OpenVPN profiles
    ├── surfshark/            # Surfshark WireGuard & OpenVPN profiles
    ├── mullvad/              # Mullvad WireGuard & OpenVPN profiles
    ├── proton/               # Proton VPN WireGuard & OpenVPN profiles
    ├── pia/                  # Private Internet Access profiles
    ├── standby/              # Armed Warm Standby failover profiles
    └── custom/               # User-managed custom profiles (strictly separated by direction)
        ├── outbound_vpn/     # Outbound commercial/custom VPN client tunnels (.conf / .ovpn)
        └── inbound_server/   # Generated Inbound WG Server client profiles (road-warrior & site-to-site)
```

---

## Built-In Self-Analyzer, Auto-Doctor & 10-Control Compliance Audit

`wgopilot` includes 100% local, zero-telemetry self-healing and security posture verification tools:
- **Pre-Support 12-Point System Self-Analyzer & Auto-Doctor (`wgopilot doctor [--fix]`)**: Evaluates hardware RAM/flash, physical ISP WAN link, Hardware Credential Vault & Curve25519 keys, WireGuard® peer handshake, firewall zone & Cabin Seal synchronization, DNS leak shield, and MTU/MSS clamping—offering user-approved 1-click fixes and recording a strictly redacted audit trail.
- **10-Control Enterprise Security & Compliance Audit (`wgopilot compliance` / `wgopilot audit --report`)**: Verifies kernel crypto, key integrity, Cabin Seal kill switch, IPv6 leak policy, firewall zone isolation, DNS leak shield, `0600` secret permissions, Autopilot DDNS monitor, Warm Standby readiness, and syslog audit trail.
- **Zero-Exposure Support Flight Recorder (`wgopilot debug`)**: Captures a local, strictly redacted diagnostic bundle in `/tmp` with zero private keys, access tokens, webhooks, MAC addresses, or WAN IPs exposed; temporary reports and traces are auto-cleaned via `REPORT_CLEANUP_DAYS` (default: 7d).

---

## Recommended VPN Providers & Compatible Router Hardware

Need a compatible VPN subscription or high-throughput router for **WGOPilot™**? Visit the [**Official Partner & Hardware Portal (`popeye-d-sailor.github.io`)**](https://popeye-d-sailor.github.io/) or use the direct links below:

- **Supported Commercial VPN Providers**:
  - [**NordVPN®**](https://popeye-d-sailor.github.io/go/nordvpn) • [**Surfshark®**](https://popeye-d-sailor.github.io/go/surfshark) • [**Proton VPN®**](https://popeye-d-sailor.github.io/go/protonvpn) • [**Private Internet Access® (PIA®)**](https://popeye-d-sailor.github.io/go/pia) • [**Mullvad®**](https://popeye-d-sailor.github.io/go/mullvad)
  - **Zero `.conf` or `.ovpn` Files Required (1-Click City/Country Switching):** **NordVPN®** (`Access Token` or `WireGuard® Private Key`), **Surfshark®** (`WireGuard® Private Key`), **PIA®** (`Account Login (username:password)`), and **Mullvad®** (`16-digit Account Number` or `WireGuard® Private Key`) require **zero `.conf` or `.ovpn` files**—connect and switch cities or countries in 1 click. **Proton VPN®** uses a **hybrid model** (live country/city/load browsing via Proton's public API + portal `.conf` for WireGuard® due to SRP-6a/2FA key generation, or automated Vault credentials + `.ovpn` for OpenVPN®). Custom `.conf` / `.ovpn` files from any other VPN provider are always supported for free.
  - **Want Another Automated Provider?** [Request or Upvote a Native Provider](https://github.com/Popeye-D-Sailor/wgopilot/issues/new?template=provider_request.yml) • [Provider Integration Roadmap](./PROVIDERS_ROADMAP.md)
- **Recommended Router Hardware (Amazon)**:
  - [**GL.iNet® Flint 2 (`GL-MT6000` Home Wi-Fi 6 Flagship)**](https://popeye-d-sailor.github.io/go/hw-flint2) • [**GL.iNet® Beryl AX (`GL-MT3000` Travel Router)**](https://popeye-d-sailor.github.io/go/hw-beryl) • [**GL.iNet® Slate AX (`GL-AXT1800`)**](https://popeye-d-sailor.github.io/go/hw-slate) • [**GL.iNet® Brume 2 (`GL-MT2500` Wired Gateway)**](https://popeye-d-sailor.github.io/go/hw-brume2) • [**GL.iNet® Wi-Fi 7 & Wi-Fi 6 Lineup (*Beryl 7*, *Slate 7*, *Flint 3*)**](https://popeye-d-sailor.github.io/go/glinet) • [**Cudy `WR3000`**](https://popeye-d-sailor.github.io/go/hw-cudy) • [**Banana Pi `BPI-R3` / `BPI-R4`**](https://popeye-d-sailor.github.io/go/hw-banana) • [**FriendlyElec `NanoPi` Series**](https://popeye-d-sailor.github.io/go/hw-friendly) • [**Browse All Compatible Hardware →**](https://popeye-d-sailor.github.io/go/hardware)

---

## Legal, Privacy, Warranty & Trademark Notices

**Copyright (c) 2026 Popeye-D-Sailor (`https://github.com/Popeye-D-Sailor`). All rights reserved.**

1. **Dual License (Personal Free / Commercial Licensed)**:
   - **Personal & Non-Commercial Use (Free):** Individuals, hobbyists, and non-profit home users are granted a free license to install, use, and modify **WGOPilot™** on their personal routers for non-commercial purposes, provided all copyright and attribution notices remain intact.
   - **Commercial Use Requires a Commercial License:** Pre-installing or bundling **WGOPilot™** on routers or hardware appliances sold commercially, deploying it as part of a paid IT/MSP service, or using it in a commercial business requires a separate written Commercial License Agreement from **Popeye-D-Sailor**. See [`LICENSE.md`](./LICENSE.md) for full terms.
2. **100% Local Zero-Telemetry Privacy Guarantee**:
   - **WGOPilot™** executes 100% locally on your OpenWrt® router hardware. It collects **zero telemetry, analytics, or crash reports**, and never transmits your WireGuard® private keys, OpenVPN® credentials, Access Tokens, Account Numbers, logins, or browsing activity off your router to **Popeye-D-Sailor** or any third party. All secrets remain encrypted locally inside your router's AES-256 Hardware Vault (`/etc/wgopilot/vault/`).
3. **Independent Project & Non-Affiliation Disclaimer**:
   - **WGOPilot™** is an independent software project and is **not affiliated with, endorsed by, sponsored by, or officially connected with** Jason A. Donenfeld, OpenVPN Inc., Software in the Public Interest, Inc. (SPI) (including its LuCI web interface framework), Tailscale Inc., ZeroTier, Inc., GL Technologies, Linksys Holdings, Inc., or any commercial VPN or DNS service provider.
4. **No Warranty, Responsible Use & FTC / Amazon Associates Disclosure (16 CFR Part 255)**:
   - This software is provided **"AS IS"**, without warranty of any kind, express or implied. Users are solely responsible for ensuring that their use of VPN tunneling, routing policies, and DNS settings complies with applicable local laws, regulations, ISP terms of service, and third-party VPN provider agreements. Optional Partner Deals & Hardware links may earn an affiliate commission at no extra cost to you. **As an Amazon Associate I earn from qualifying purchases.**
5. **Third-Party Trademark Attributions**:
   - **"WGOPilot™"** and the WGOPilot Winged Shield & Jet Crest are trademarks of Popeye-D-Sailor. **"WireGuard®"** is a registered trademark of Jason A. Donenfeld. **"OpenVPN®"** is a registered trademark of OpenVPN Inc. **"OpenWrt®"** is a registered trademark of Software in the Public Interest, Inc. (SPI) (including its **LuCI** web interface framework). **"Tailscale®"** is a registered trademark of Tailscale Inc. **"ZeroTier®"** is a registered trademark of ZeroTier, Inc. **"GL.iNet®"** is a registered trademark of GL Technologies. **"Linksys®"** is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (**NordVPN®**, **ExpressVPN®**, **Surfshark®**, **Mullvad®**, **Proton VPN®**, **Private Internet Access®** / **PIA®**, **CyberGhost®**, **Windscribe®**, **IPVanish®**, **Cloudflare®**, **AdGuard®**, **NextDNS®**, **Quad9®**, **Control D™**, **Prometheus®**, **Home Assistant™**, **Discord®**, **Telegram®**, **ntfy.sh™**) are trademarks™ or registered® trademarks of their respective owners and are referenced solely for nominative compatibility identification without implying affiliation or endorsement.
