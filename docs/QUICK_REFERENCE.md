<p align="center"><img src="../web/img/wgopilot-crest.jpg" alt="WGOPilot™ Crest" width="96"></p>

<h1 align="center">WGOPilot™ Quick Reference Cheat Sheet</h1>

<p align="center">
  <a href="../README.md">🎛️ Main README</a> •
  <a href="./USER_GUIDE.md">📚 User Guide</a> •
  <a href="./ADMIN_GUIDE.md">🛡️ Admin Guide</a> •
  <a href="#4-enhanced-security-privacy--continuity-controls">🔒 Enhanced Security</a> •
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

## 1A. 3-Track Quick-Start Guide

Three quick paths to get online. **NordVPN®**, **Surfshark®**, **Mullvad®**, and **PIA®** automate WireGuard® setup directly; **Proton VPN®** uses a hybrid model (live API server browser; WireGuard® `.conf` from Proton's web portal due to SRP-6a/2FA; automated OpenVPN® Vault logins). On GL.iNet® routers, `setup.sh` adds port-80 nginx access and 1-click stock WireGuard® key import.

| Track | Goal | Fast Path (Web Cockpit & CLI) |
| :--- | :--- | :--- |
| **Track 1: Outbound VPN** | Encrypt home/travel LAN | API: `#/setup` (`4 -> P`) → Vault key → `#/servers` (`clt`) → Connect. Custom: drop `.conf`/`.ovpn` in `#/configs` (`3`) → Activate. |
| **Track 2: Inbound Server** | Dial home from anywhere | `#/server-mode` → check NAT posture → enable 4-door server (`wgserver` `:51821`/`:443`, optional OpenVPN® TCP `:443`/UDP `:1194`) → add peer & scan QR → run `--test-doors` → arm Away Mode → test on cellular. |
| **Track 3: Hotel & Bypass** | Portals, UDP blocks, geo-blocks | Captive portal: `5-Min Assist` (`#/cockpit` or `J`). Blocked UDP: Wizard `#6`/`#7` (TCP `:443`). Streaming/banks: `#/split-tunnel` (`wgopilot bypass add <domain>`). |

---

## 1. Complete One-Shot SSH CLI Verb Suite

Single-line `wgopilot` commands for SSH and cron scripts.

### Connection & Destinations
| Command | Action |
| :--- | :--- |
| `wgopilot` | Launch the interactive 42-column Cockpit menu |
| `wgopilot -fw` / `quick-setup [status\|apply <1-9\|slug>]` | Run Flight Wizards, check status, or apply a preset (`streaming-bypass`, `dial-home`, etc.) |
| `wgopilot up\|down\|status` | Connect to last destination, disconnect back to WAN, or print live flight status |
| `wgopilot pause [mins]\|resume` | Temporarily step onto direct ISP WAN for `<mins>` minutes (default `15`, saving & restoring Cabin Seal) or resume VPN immediately |
| `wgopilot rotate [target]` | Rotate active VPN exit IP / server (WireGuard® or OpenVPN®) |
| `wgopilot <iata\|alias\|country>` | Fly directly by airport code, custom alias (`helpers/aliases.txt`), or country (`wgopilot clt`, `wgopilot fr`) |
| `wgopilot -s <code\|alias>` | Browse and connect to standalone individual servers in a destination city or alias |

### Speed, Diagnostics & Self-Healing
| Command | Action |
| :--- | :--- |
| `wgopilot speedtest` / `wgopilot ping` | Run live payload throughput speedtest or regional latency ping comparison |
| `wgopilot doctor [--fix\|--json]` | Run Unified 12-point Self-Analyzer & Auto-Doctor with stability telemetry counters (Drops, Timeouts, DNS Errors) and in-place Auto-Fix |
| `wgopilot vault [--rebind-all]` | Rebind all Hardware and Portable Shadow Vault secrets on restore or post-upgrade |
| `wgopilot --recover [--json]` | Run Crash-Safe Power-Loss & State Recovery self-healer (clears stale locks >180s, restores `.shadow_good`, audits Vault `.backup`) |
| `wgopilot card [--save]` | Print shareable ASCII Flight Data Card (`--save` writes to `/tmp`) |
| `wgopilot drift` (`--check-drift`) | Audit live firewall, routing, IPv6, and split-tunnel rules against your configured preferences |
| `wgopilot repair-drift` (`--repair-drift`) | Auto-heal and re-apply your configured firewall/routing rules without dropping the VPN |
| `wgopilot repair` (`--repair`) | Dispatch router to Maintenance Hangar for full self-healing repair |
| `wgopilot self-heal` | Re-verify and restore symlinks, LuCI/RPCD hooks, and `/tmp` DNS after an OpenWrt® upgrade |
| `wgopilot --leak-test` | Run automated 5-vector DNS, IPv6, and Kill Switch leak audit |
| `wgopilot --conflicts` | Scan for competing VPN/PBR daemons (`mwan3`, `pbr`, `tailscale`, `zerotier`, plus GL.iNet® `gl_dns`, `tor`, `gl_ipv6`) |

### Tuning & Network Advisor
| Command | Action |
| :--- | :--- |
| `wgopilot mtu [auto\|<1200-1500>\|--raw\|--json]` | Probe optimal path MTU (`auto`), apply a specific WireGuard® MTU, or read `MTU` (`--raw`/`--json`) |
| `wgopilot dns [fastest\|race\|<ip>\|--raw\|--json]` | Benchmark & apply fastest DNS resolver (`fastest`/`race`), set DNS mode, or read `DNS` (`--raw`/`--json`) |
| `wgopilot optimize [--audit\|--apply\|--reset] [streaming\|gaming\|p2p\|privacy\|wholehome]` | Audit or apply workload-specific sysctl, MTU, keepalive, and socket buffer tuning (synced with the 5 Cockpit Flight Mode Presets) |

### Dual-Protocol & High Availability
| Command | Action |
| :--- | :--- |
| `wgopilot ovpn [status\|up\|down\|install\|remove\|tcp\|udp]` | Control OpenVPN® (`tun_ovpn`), Stealth TCP `:443`, and safe WG ↔ OVPN switching |
| `wgopilot standby [status\|pin\|unpin\|swap\|refresh]` | Inspect, pin/unpin target, instant-swap (`< 1s`), or refresh Warm Standby peer |
| `wgopilot autopilot [status\|on\|off\|log]` | Manage Autopilot (`40%`/`450ms` probe, 15m health check, 30m UDP failback) |

### Split-Tunneling & Bypass
| Command | Action |
| :--- | :--- |
| `wgopilot bypass [list\|add <domain>\|del <domain>]` | List, add, or remove Domain Split-Tunneling entries (`wgopilot bypass add netflix.com`) |
| `wgopilot split [add <ip> [name] [pol]\|policy <ip> <vpn\|wan\|vpn_only\|block>\|preset <name>]` | Manage 4-policy LAN device routing (VPN, WAN bypass, Strict VPN-only, Paused) or apply a preset |

### Services, Administration & Compliance
| Command | Action |
| :--- | :--- |
| `wgopilot server [status\|start\|stop\|add\|remove\|qr\|conf\|--test-doors]` | Manage 4-Door Inbound Server (`wgserver` + OpenVPN®), peers, QR codes, `.conf` exports (`wg_config/custom/inbound_server/`) & 4-Door Self-Test |
| `wgopilot pf [status\|on\|off\|refresh]` | Manage Proton VPN® NAT-PMP (`10.2.0.1:5351`, 45s renewal) & PIA® HTTPS REST API (`:19999`) port forwarding |
| `wgopilot notify [status\|test\|on\|off]` | Configure rich push/email/webhook alerts (`SITE_LABEL`, Tunnel & Kill Switch status) or dispatch a test alert |
| `wgopilot get [KEY] [--raw\|--json]` / `wgopilot set <KEY> <VAL>` | Read config settings (plain, `--raw`, or `--json`) or update configuration (`wgopilot set SITE_LABEL "HQ"`, `REPORT_CLEANUP_DAYS 7d`) |
| `WGOPILOT_NON_INTERACTIVE=1` *(env)* | Zero-prompt scripting mode (exits `2` on unknown `--flag` or when interactive TTY is required) |
| `wgopilot cache rebuild` | Rebuild local provider server and city catalog cache |
| `wgopilot update [--fix\|--fetch-advisories]` | Apply in-place software updates, auto-fix & retry after rollback, or fetch static User Advisories |
| `wgopilot web [--restart]` | Show Web Cockpit URL & service health, or restart `rpcd` + `uhttpd` |
| `wgopilot compliance [--json]` | Run 10-control security & compliance audit (`A+` to `C` grade) |
| `wgopilot --stealth <on|off|status>` | Toggle Stealth Anti-DPI framing, DoH bootstrap, HTTPS clock sync & MTU 1320 preset |
| `wgopilot --cold-boot-guard <off|discreet_standby|smart_standby|deadman_10m|confirm|status>` | Configure or confirm Cold-Boot Power-Loss Guard (`--cold-boot`) |
| `wgopilot --clear-browser-cache` | Send cache/storage clearing headers for browser hygiene |
| `wgopilot --wan-uplink [status|scan|<iface>|auto]` | Select upstream WAN / USB tether / hotspot uplink (`--uplink`) |
| `wgopilot --captive-portal [start [mins]|stop|status]` | Launch or manage hotel/airport captive portal assist (`--captive`) |
| `wgopilot --awg-preset [off|mobile_light|dpi_balanced|stealth_max]` | Apply AmneziaWG anti-DPI packet framing preset (`--awg`) |
| `wgopilot --double-hop <on|off>` | Toggle Double-Hop routing for inbound server travel peers |
| `wgopilot --isolate-lan <on|off>` | Toggle Guest LAN Isolation (Internet-only guest VPN + UDP :443) |
| *(Web / Menu-Only)* `--pilot` prompt | Enter `--pilot` inside the interactive Cover Mode prompt to unlock the Pilot menu; Domestic Bypass, WAN MAC Privacy, DNS Shield & Discreet Mode are configured in Web Cockpit (`#/settings` → Section 4) or CLI `9 → 6` |
| `wgopilot --uninstall` / `bin/uninstall.sh [-y]` | Cleanly uninstall WGOPilot™ (`-y` for non-interactive removal) and restore stock router networking |

---

## 2. Interactive SSH Terminal Menu & Sub-Menu Shortcuts (`wgopilot`)

Menu numbers and shortcuts for the 42-column SSH Cockpit.

| Key | CLI Terminal Menu / Action (1:1 Web-Aligned 4-Group Menu) |
| :---: | :--- |
| `1` | `1) ⚡ Connect / 🛑 Disconnect VPN` — Toggle main VPN tunnel connection |
| `2` | `2) 🌐 Select Destination (Cities / Aliases)` — Browse countries, cities, IATA codes, City/Country Pools & standalone servers (`@` for Quick Alias via `helpers/aliases.txt`) |
| `3` | `3) 📁 Config Files (.conf / .ovpn)` — Manage profiles (`wg_config/custom/outbound_vpn/`), `VAULT_MANAGED:<id>` keys & standalone `.conf` export |
| `4` | **Flight Wizards (`10 Guided`)** — `P` First-Flight Setup; `1–9` Streaming, Autopilot, DNS Shield, Inbound QR, Alerts, Hotel Wi-Fi, Stealth `:443`, Gaming NAT, Data Cap |
| `5` | **Split-Tunnel** — `1` Devices (`B` Bedtime), `2` Presets, `3` Domains, `4` Test URL, `5` VLAN, `6` Domestic |
| `6` | **Inbound Server** — 4-door WG + OVPN server, DDNS, QR codes, `R` rename, `V` door test, Away Mode (`[I]`) |
| `7` | **Diagnostics (`17 Tools`)** — `1` Doctor, `2` Leaks, `3` Speed, `4` Ping, `6` Flight Recorder, `8` Conflicts, `13` Optimizer |
| `8` | **Maintenance** — `1` Autopilot (`T` Loss/RTT, `2` Load, `S` Standby), `2` Standby, `3` Repair, `4` Cron, `6` Backup, `7` Updates |
| `9` | **Settings** — `1` Tunnel/Network (`E` `vi`/`nano`, `L` language, `P` Pause/Portal, `16` LED), `2` Vault, `3` Aliases, `4` Alerts, `5` Port Forward, `6` Stealth & Travel, `7` Uninstall |
| `?` / `h` | `?) 📚 Help, Logbook & Deals` — `1` CLI Shortcuts, `2` Feature Docs, `3` Pilot's Logbook, `4` Partner Deals, **`G` A–Z Glossary**, **`T` Troubleshooting (Symptom → Fix)** |
| `/` | `/) 🔍 Search` — Instant destination, setting & tool search |
| `0` / `q` | `0) 🚪 Exit wgopilot` (or go back one menu level in submenus) |
| `[A]` | Toggle **Cabin Seal (Kill Switch)**; shows `Skies (WAN) : 🔒 Sealed by Cabin Seal` when disconnected while STRICT |
| `[B]` | Open **Gate Select** 42-col picker menu (`🌐 Pool` domain gateway, Fastest Server, Manual Picker — standalone servers) |
| `[G]` | Open **Server Group** picker (7 groups: Standard, P2P, Double VPN, Onion, Dedicated, Static, Port Forward) |
| `[@]` | Jump directly to **Quick Alias** (Cockpit or Option `2`; `Q` exits `wgopilot` on Cockpit) |
| `[W]` | Open **Warm Standby** manager (`< 1s` instant failover, or `8 -> 2`) |
| `[I]` | Open **Inbound WireGuard® Server** Hangar (`wgserver`, or `6`) |
| `[O]` | Open **Stealth 443 & OpenVPN®** engine |
| `[L]` | Open **Pilot's Logbook** & persistent engineering notes (displays both `[V] vi` and `[N] nano` shortcuts when `nano` is installed) |
| `[U]` / `[F]` | Conditional hotkeys: **Install Update (`U`)** or **Auto-Fix & Retry (`F`)** after update rollback |
| `[D]` | Dismiss an active **User Advisory** notice in the 42-col CLI (`popeye-d-sailor.github.io/catalog/advisories.json`, fetched daily `04:15`; hidden in Discreet Mode) |
| `Quick: @)Alias O)OVPN V)Leak C)Chk R)Spd` | **Main Cockpit Quick Row**: `@` Quick Alias, `O` Stealth 443 & OpenVPN®, `V` Leak Audit (`--leak-test`), `C` Check-up (`doctor`), `R` Speedtest (`speedtest`) |
| `J` | **Universal Sub-Menu Jump**: Open `🔗 Related tools` from inside any sub-menu |
| `B` / `W<n>` / `S<n>` / `[n/p]` | Picker: `[n/p]` page, `[a-z]`/`/a` jump, `B` Gate Select, `W<n>` pin Standby, `S<n>` save `.conf` |
| `00` | Jump immediately back to the Main Cockpit from any nested sub-menu |
| `NO_COLOR` / `TERM=dumb` | TTY-gated ANSI colors: automatically emits clean plain text when piped or when `NO_COLOR` / `TERM=dumb` is set |

---

## 3. Web Cockpit Routes (`http://<router-ip>/wgopilot/` — `Ctrl+K` / `/` Spotlight Search)

All 15 main Web Cockpit URL hash routes + `#/setup` (16 total; press `Ctrl+K` or `/` in-app to jump directly).

| Navigation Group | URL Hash Route | Web Cockpit Screen | Purpose |
| :--- | :--- | :--- | :--- |
| **Flight Control** | `#/cockpit` | 🎛️ **`Cockpit`** | Primary power switch, 4 live HUD gauges (auto-collapsed on mobile `<= 640px` outside `#/cockpit`), **Dynamic SVG Topology**, **Traffic Lock Active Banner**, unified **Pause / Captive Portal Assist** modal, **Guided Connection Recovery** & `⋮` in-place popups |
| **Flight Control** | `#/quick-setup` | **`🚀 Flight Wizards ▸`** | 3-Step First-Flight Wizard + 9 frequency-ordered workflows with attached flyout submenu (`▸`), clickable summary tiles, pre-filled editable popup cards, receipt/rollback, `ℹ️ Help` & `⋮` Related Cards |
| **Flight Control** | `#/servers` | 🌐 **`Select Destination`** | Country/City browser, above-the-fold Airport (`ATL`, `LHR`) & Alias search (`helpers/aliases.txt`), plus `Ctrl+K` Spotlight direct city flight |
| **Flight Control** | `#/configs` | 📁 **`Config Files (.conf)` / `(.conf / .ovpn)`** | Dynamic sidebar label (adapts when OpenVPN® is active), dropzone (`wg_config/custom/outbound_vpn/`), `VAULT_MANAGED:<id>` keys, **`📥 Export .conf (Restore Keys)`**, On-Demand OpenVPN® Engine |
| **Routing & Security** | `#/split-tunnel` | 🔀 **`Split-Tunneling ▸`** | 4-Policy LAN device split-tunneling, 1-Click `dnsmasq-full` Installer, Subnet Migration Drift auto-fix, Domain & Guest Wi-Fi bypass |
| **Routing & Security** | `#/leak-test` | 🛡️ **`Security & Leak Audit`** | 5-vector DNS/IPv6/Kill-Switch audit with 1-click remediation buttons |
| **Routing & Security** | `#/server-mode` | **`Inbound Server`** | 4-door WG/OVPN server, NAT posture, 7-provider DDNS, QR codes, Away Mode, Wake-on-LAN |
| **Tools & Tuning** | `#/settings` | **`Settings & Tuning ▸`** | Provider, `SITE_LABEL`, MTU/DNS/Keepalive, staged save/cancel, popup launchers |
| **Tools & Tuning** | `#/speedtest` | ⚡ **`Speedometer`** | Router-to-Cloudflare throughput test, 1Hz live gauge & regional gate ping comparison |
| **Tools & Tuning** | `#/diagnostics` | **`Diagnostics ▸`** | 12-point Doctor, Bottleneck & Domain checks, Flight Card, Flight Recorder, `/tmp` cleanup |
| **Tools & Tuning** | `#/maintenance` | **`Maintenance ▸`** | Autopilot & Warm Standby (`STANDBY_GATE`), dual-down auto-retry, Drift Auto-Heal, cron |
| **System & Records** | `#/notifications` | 🔔 **`Push & Email Alerts`** | Rich status alerts (`SITE_LABEL`, Tunnel & Cabin Seal state, auto-healed `PublicKey` sync) via Telegram®, Discord®, `ntfy.sh`, SMTP, Webhooks & Dead-Man's Switch |
| **System & Records** | `#/backup` | 🔐 **`Backup & Restore`** | Create/download/upload `.tar.gz` or encrypted `.tar.gz.enc` snapshots, collapsible `.bak` auto-rollback separation (`/etc/config/network` only), and timestamped Travel Capsules (`sys-gateway-diag-YYYYMMDD-HHMM.bin`) |
| **System & Records** | `#/notes` | 📝 **`Pilot's Logbook`** | Persistent per-topic router engineering notes |
| **System & Records** | `#/help` | 📚 **`Knowledge Base`** | **3-Track Quick-Start Hub**, **Categorized Knowledge Base**, and **Interactive Glossary** (`.glossary-term` centered popups + A–Z lookup) |
| **Flight Control (via Flight Wizards)** | `#/setup` | 🧭 **`First-Flight Setup`** | Initial 3-step setup wizard, provider onboarding, and commercial partner deals |

---

## 3A. Concise Glossary Reference

Short definitions for WGOPilot™ networking and security terms.

| Term | Meaning | Term | Meaning |
| :--- | :--- | :--- | :--- |
| **`AllowedIPs`** | Subnets routed via VPN (`0.0.0.0/0` = all; `/32` = 1 peer) | **`Hardware Vault`** | AES-256-CBC secret store (`MAC+CPU+.salt`, `.backup/` shadow) |
| **`AmneziaWG`** | Anti-DPI WireGuard® junk/header packet framing (`Jc/S1/S2`) | **`Keepalive`** | `25s` broadband (`15s` CGNAT/5G/Starlink®) NAT heartbeat |
| **`Cabin Seal`** | Strict `fw4`/`fw3` Kill Switch sealing primary `lan -> wan` (custom Guest/IoT zones stay independent unless routed) | **`MSS Clamping`** | Shrinks TCP segment size to fit VPN MTU without stalling |
| **`CGNAT`** | Shared carrier IPv4 (`100.64.0.0/10`); use Tailscale®/ZeroTier® | **`MTU (1420/1320)`** | Max packet size (`1350` default, `1320` AmneziaWG/cellular) |
| **`Curve25519`** | Fast elliptic-curve cryptography used by WireGuard® | **`nftables / fw4`** | Modern OpenWrt® `22.03+` firewall + `nftset` domain bypass |
| **`Dead-Man's Switch`** | Cloud heartbeat (`PEER_DEADMAN_URL`) alerting on total outage | **`Remote Guard`** | Away Mode confirmation guard, auto-heal & Mesh failover |
| **`DoH`** | DNS-over-HTTPS (`TCP :443` to `1.1.1.1`/`9.9.9.9`) | **`Stealth TCP :443`** | Wraps OpenVPN® (`tun_ovpn`) inside HTTPS port `443` |
| **`Double-Hop`** | Inbound `wgserver` clients exit via outbound VPN | **`Table 100`** | Direct ISP WAN policy-routing table for bypass & control plane |
| **`Double-NAT`** | Router behind ISP modem; forward `UDP :51821` on modem | **`Warm Standby` / `WoL`** | Sub-1s RAM failover peer / Magic Packet LAN PC power-on |

---

## 3B. Core Config Keys & File Paths (CLI & Config Reference)

Common `/etc/wgopilot.conf` keys (`wgopilot get` / `set`) and router file paths.

| Category | Key Settings (`wgopilot get` / `wgopilot set`) & Router File Paths |
| :--- | :--- |
| **Core & Tunnel** | `PROVIDER`, `GATE_SELECT` (`pool`\|`server`\|`manual`\|`custom`), `SERVER_GROUP`, `KILLSWITCH`, `MTU` (`1350`), `MTU_FIX`, `KEEPALIVE` (`25`/`15`), `DNS_MODE`, `CUSTOM_DNS`, `IPV6_MODE` (`block`\|`tunnel`\|`native`, incl. `wgopilot_v6_out_guard` on DS-Lite/MAP-E/464XLAT), `ADVISORIES_ENABLED` (`1` default, `0` opt-out) — stored in `/etc/wgopilot.conf` |
| **Autopilot & Alerts** | `AUTOPILOT_ENABLED`, `LOAD_THRESHOLD` (`80`), `MAX_LOSS_PCT` (`40`, Streaming `15`), `MAX_RTT_MS` (`450`, Streaming `250`), `TOD_ROTATION_SCHEDULE`, `STANDBY_MODE`, `STANDBY_GATE`, `SITE_LABEL`, `REPORT_CLEANUP_DAYS` (`7`) — logs in `/tmp/vpn_autopilot.log` (`SYSTEM_HEALTH` 15m monitor, 6h cooldown) |
| **Split-Tunnel & Devices** | `/etc/wgopilot_devices.conf` (`wan`), `/etc/wgopilot_devices_strict.conf` (`vpn_only` + IPv6 MAC drop), `/etc/wgopilot_devices_blocked.conf` (`block` + IPv6 MAC drop), `/etc/wgopilot_domains.conf`, `/etc/wgopilot_links.conf`, `DEVICE_BEDTIME_SCHEDULE` / `DEVICE_BEDTIME_IPS` |
| **Vault, Profiles & Notes** | `/etc/wgopilot/vault/` (`0600` + `.backup/` shadow), `/etc/wgopilot/wg_config/custom/outbound_vpn/`, `/etc/wgopilot/wg_config/custom/inbound_server/`, `/etc/wgopilot/wg_config/standby/`, `/etc/wgopilot_notes/`, `/tmp/wgopilot_support_report.txt` |

---

## 3C. Hardware-Aware Scaling & Live Config Note

Buffer scaling (`64/128 MB` vs. `>= 256 MB` RAM), packed `/tmp` caches, and live interface preservation.

- **RAM-Scaled Kernel Buffers (`tune_kernel_buffers` in `common.sh` / `optimizer.sh`)**: Checks `/proc/meminfo` `MemTotal`: routers with `< 220000` KB (`64 MB` / `128 MB` class, `< 256 MB` RAM) scale `net.core.rmem_max`/`wmem_max` to **`1 MB` (`1048576` bytes)** and P2P `nf_conntrack_max` to `16384`; routers with **`>= 256 MB` RAM** (`>= 220000` / `250000` KB) scale socket buffers to **`4 MB` (`4194304` bytes)** and P2P `nf_conntrack_max` to `32768`.
- **Small-Flash / Low-RAM Cache Packing**: `build_cache.sh` packs country cities into a single `/tmp/wgopilot_cache/cities_by_cc.txt` (~2.4 KB instead of ~130 separate 4 KB `tmpfs` pages) and prunes inactive provider relay caches (`-88%` `/tmp` RAM).
- **Live UCI `INTERFACE` & Native WAN Preservation**: `detect_interface()` preserves live configured `INTERFACE` (`CFG_INTERFACE` or existing `wireguard`/`amneziawg` UCI stanza, defaulting to `wgopilot`), and backups record `/tmp/sysinfo/board_name` in `/etc/wgopilot/.backup_board_name` so cross-model restores keep the target router's native physical `/etc/config/network` (WAN/LAN) and `/etc/config/dhcp` interfaces intact.

---

## 4. Enhanced Security, Privacy & Continuity Controls

- **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) use a hardware-bound key (MAC, CPU ID, and `.salt`), while shadow copies (`.backup/*.enc`) use a portable backup key for cross-router recovery. `wgopilot vault --rebind-all` re-encrypts secrets to the host router after restore or upgrade while preserving target network and DHCP interfaces.

Detailed documentation, configuration steps, and operational safety guidance for enhanced privacy and continuity controls are built directly into the authenticated Web Cockpit (**❓ Help & Knowledge Base** and **⚙️ Settings → Section 4**) and interactive CLI (enter `--pilot` at the Cover Mode prompt to unlock the Pilot menu; see `wgopilot -h` for CLI flags) on your router.

---

## Legal, Privacy & Trademark Notice

**Copyright (c) 2026 Popeye-D-Sailor.** Dual-licensed for free personal/non-commercial use and commercial licensing (see [`LICENSE.md`](../LICENSE.md)). **100% Local Zero-Telemetry Privacy:** Executes locally on your OpenWrt® router with zero telemetry, and never transmits keys or credentials off your router to **Popeye-D-Sailor** or any third party. **Trademarks & Non-Affiliation:** "WGOPilot™" and the WGOPilot Winged Shield & Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). LuCI is distributed under the Apache License 2.0. "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.
