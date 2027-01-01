<p align="center"><img src="../web/img/wgopilot-crest.jpg" alt="WGOPilot™ Crest" width="96"></p>

<h1 align="center">WGOPilot™ User Guide (Home Users &amp; Travel / Remote Access)</h1>

<p align="center">
  <a href="../README.md">🎛️ Main README</a> •
  <a href="#everyday-how-to-recipes-10-step-by-step-guides">📖 10 How-To Recipes</a> •
  <a href="#8-enhanced-security-privacy--continuity-controls">🔒 Enhanced Security</a> •
  <a href="./USER_GUIDE.md">📚 User Guide</a> •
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

Welcome to **WGOPilot™**! This guide walks you from initial setup to everyday browsing on home routers (such as Linksys® or x86 gateways), streaming without geo-blocks, and staying connected on restrictive hotel or airport Wi-Fi with portable routers (such as GL.iNet® travel routers).

<details open>
<summary><strong>📑 Table of Contents — Quick Jump</strong></summary>

- [1. Getting Started: 3-Track Quick-Start Guide (First 5 Minutes)](#1-getting-started-3-track-quick-start-guide-first-5-minutes)
- [Everyday How-To Recipes (10 Step-by-Step Guides)](#everyday-how-to-recipes-10-step-by-step-guides)
  - [Recipe 1: Bypass Netflix, Hulu, or Banking on One Smart TV](#recipe-1-bypass-netflix-hulu-or-banking-on-one-smart-tv-keep-vpn-on-everything-else)
  - [Recipe 2: Connect Your Phone Back to Your Home Router While Traveling (QR Code)](#recipe-2-connect-your-phone-back-to-your-home-router-while-traveling-step-by-step-qr-code)
  - [Recipe 3: Log Into Hotel or Airport Wi-Fi (Captive Portals) Without Losing Protection](#recipe-3-log-into-hotel-or-airport-wi-fi-captive-portals-without-losing-protection)
  - [Recipe 4: Migrate a GL.iNet® Travel Router From Stock VPN to WGOPilot™](#recipe-4-migrate-a-glinet-travel-router-from-stock-vpn-to-wgopilot)
  - [Recipe 5: Switch VPN Providers Without Interrupting a Live Movie Stream](#recipe-5-switch-vpn-providers-without-interrupting-a-live-movie-stream)
  - [Recipe 6: Back Up Your Router Before an OpenWrt® Firmware Upgrade (and Restore in 60 Seconds)](#recipe-6-back-up-your-router-before-an-openwrt-firmware-upgrade-and-restore-in-60-seconds)
  - [Recipe 7: Set Up Instant Phone Alerts (ntfy, Discord, Telegram, or Email) for Outages & Failovers](#recipe-7-set-up-instant-phone-alerts-ntfy-discord-telegram-or-email-for-outages--failovers)
  - [Recipe 8: Fix Slow VPN Speeds or Buffering (Speedometer, Auto-MTU & Workload Optimizer)](#recipe-8-fix-slow-vpn-speeds-or-buffering-speedometer-auto-mtu--workload-optimizer)
  - [Recipe 9: Block Ads, Trackers & Malware Across Every Phone & Smart TV (Zero-Flash DNS Shield)](#recipe-9-block-ads-trackers--malware-across-every-phone--smart-tv-zero-flash-dns-shield)
  - [Recipe 10: Set Up Safe Travel & Checkpoint Protection (Discreet Mode, Cover Screen & Physical Button)](#recipe-10-set-up-safe-travel--checkpoint-protection-discreet-mode-cover-screen--physical-button)
- [2. Understanding the Web Cockpit HUD & Navigation](#2-understanding-the-web-cockpit-hud--navigation-cockpit)
- [3. Using the Interactive SSH Cockpit & Sub-Menus](#3-using-the-interactive-ssh-cockpit--sub-menus-wgopilot)
- [4. Boarding Destinations & One-Shot CLI Commands](#4-boarding-destinations--one-shot-cli-commands-servers)
- [5. Streaming & Banking Without VPN Blocks](#5-streaming--banking-without-vpn-blocks-split-tunnel)
- [6. Remote Router Access While Strict Cabin Seal (Kill Switch) Is Active](#6-remote-router-access-while-strict-cabin-seal-kill-switch-is-active)
- [7. Travel Routers: Hotel Captive Portals, USB Tethering & OpenVPN® Stealth TCP :443](#7-travel-routers-hotel-captive-portals-usb-tethering--openvpn-stealth-tcp-443)
- [8. Enhanced Security, Privacy & Continuity Controls](#8-enhanced-security-privacy--continuity-controls)
- [9. Pre-Support Self-Analyzer, Support Flight Recorder, Rich Alerts & Updates](#9-pre-support-self-analyzer-support-flight-recorder-rich-alerts--updates)
- [10. Frequently Asked Questions](#10-frequently-asked-questions-why-wgopilot-works-this-way)
- [11. Glossary of Terms](#11-glossary-of-terms-definitions--technical-reference)
- [12. Troubleshooting Guide](#12-troubleshooting-guide-symptom--1-click-fix)

</details>
---

## 1. Getting Started: 3-Track Quick-Start Guide (First 5 Minutes)

Install **WGOPilot™**, pick a built-in provider or upload a `.conf`/`.ovpn` profile, and verify your first encrypted connection in about five minutes. Track 2 covers dialing back home from your phone; Track 3 covers hotel Wi-Fi and streaming TVs.

Run `sh install.sh` (or the 1-line `bootstrap.sh` installer) over SSH and press **`Enter`** for **`1) ⚡ Express Install (Recommended)`** (or choose **`2) ⚙️ Custom Interactive Install`**). Setup automatically snapshots your pre-install router configs into `/etc/wgopilot/backups/pre_install_<timestamp>/` and writes a permanent audit summary to `/etc/wgopilot/INSTALL_RECEIPT.txt` and **📝 Pilot's Logbook** (`install-receipt`). Then open the **Web Cockpit** at `http://<router-lan-ip>/wgopilot/` (e.g., `http://192.168.1.1/wgopilot/`, or click **Services ➔ WGOPilot™ ✈️** in LuCI; run `wgopilot web` over SSH to check your exact IP) and sign in with your router `root` password, or run `wgopilot` in SSH for the 42-column CLI Cockpit. Choose the quick-start track that matches your goal (also available anytime in **`#/help` ➔ 3-Track Quick-Start Hub**):

### Track 1: Outbound VPN Setup in 60 Seconds
- **Option A: 5 Built-In Providers (4 100%-Automated WireGuard® + Proton VPN® Hybrid Model):**
  1. Launch the **3-Step First-Flight Setup Wizard** (`#/setup`, or CLI `4 -> P`).
  2. Choose your commercial provider: **NordVPN®**, **Surfshark®**, **Mullvad®**, and **PIA®** are **100% automated** for WireGuard® (zero `.conf` or `.ovpn` files needed). Store your **NordVPN® Access Token**, **Surfshark® WireGuard® Private Key**, **Mullvad® 16-digit Account Number**, **PIA® Account Login (`username:password`)**, or 44-character WireGuard® Private Key in the 🔑 AES-256 Hardware Vault. **Proton VPN®** uses a **hybrid model**: WGOPilot™ automatically browses Proton's live countries, cities, and server loads via Proton's public API, while WireGuard® connections use **`.conf` profiles** downloaded from the Proton VPN® web portal (because Proton requires portal-side SRP-6a/2FA key generation rather than an API credential), and OpenVPN® uses automated Vault credentials + `.ovpn` profiles. Once imported, WGOPilot™ automatically seals the key in Hardware Vault and manages Kill Switch, Split-Tunneling, Autopilot, Warm Standby, and Leak Audit. *(Under the hood, each native provider uses a 2-file dynamic plug-in model: `helpers/providers/<id>.sh` + `web/js/catalogs.js`, documented in [`../helpers/providers/README.md`](../helpers/providers/README.md) and [`../PROVIDERS_ROADMAP.md`](../PROVIDERS_ROADMAP.md).)*
  3. On **GL.iNet®** travel routers, `setup.sh` installs `/etc/nginx/gl-conf.d/wgopilot.conf` for direct port-80 Web Cockpit access, and both interactive `setup.sh` and `#/setup` offer a **1-click GL.iNet® WireGuard® Key Importer & Stock VPN Disable** plus conflict advisories (`gl_dns`, `tor`, `gl_ipv6`).
  4. Open 🌐 `Select Destination` (`#/servers` or CLI `2` / `@`), pick a city or 3-letter airport code (`ATL`, `CLT`, `LHR`, `NRT`), and click **Connect**.
- **Option B: Custom `.conf` or `.ovpn` Profiles:**
  1. Open 📁 `Config Files (.conf)` / `Config Files (.conf / .ovpn)` (`#/configs`, or CLI `3`). The sidebar label automatically adapts once OpenVPN® profiles or the OpenVPN® engine are active.
  2. Drag-and-drop (or import) your WireGuard® `.conf` or OpenVPN® `.ovpn` files into `wg_config/custom/outbound_vpn/`. Private keys are immediately vaulted under unique per-file `VAULT_MANAGED:<id>` pointers with `.backup/` shadow protection.
  3. Activate your chosen profile and verify your public exit IP on the 🎛️ `Cockpit` HUD (`#/cockpit`).

### Track 2: Inbound VPN Server & Phone QR Quick Start
1. **Check Your WAN NAT Posture (`#/server-mode` ➔ `Inbound Server Status & Controls`)**:
   - WGOPilot™ probes your true public IPv4 (automatically rejecting private RFC1918, carrier-shared CGNAT `100.64.0.0/10`, and active VPN exit IPs) and Global Unicast IPv6 (`2000::/3` with bracketed `[IPv6]:Port` formatting) strictly over your router's physical WAN connection across all 6 WAN topologies:
   - **`Public WAN`**: Your router holds a public IPv4 (or GUA IPv6) address directly. Start `wgserver` (`10.10.10.1/24`, UDP `:51821`) immediately.
   - **`Double-NAT Port Forward Verified`**: Your router sits behind an ISP modem/gateway. Forward **UDP `51821`** on the ISP modem to your router's WAN IP (or enable UPnP/NAT-PMP assist inside `Remote Management Guard`), then verify the status badge turns green.
   - **`CGNAT Mesh Backup`**: Your ISP shares IPv4 addresses (`100.64.0.0/10`, common on Starlink®, 5G/LTE, and fiber CGNAT) so inbound port forwarding is blocked. Enable **Tailscale® (`tailscale0`) or ZeroTier® (`zt+`)** inside the `Remote Management Guard (Away Mode)` card (`#/server-mode`, or CLI `6 -> 13 -> 4/5/6`) for zero-port-forward access.
2. **Add a Phone/Laptop Peer, 4-Door Travel Server & Scan QR (`Connected Peers & QR Codes`)**:
   - Create a peer (e.g., `My-Phone`), rename any peer cleanly anytime via **`✏️ Rename Client`** (CLI `6 -> R`), choose **Full-Tunnel**, **LAN-Only**, or **Guest Internet-Only LAN Isolation**, and scan the instant on-screen **QR code** (or click **`📱 View All Client QR Codes`**).
   - **4-Door Inbound Travel Server (`wgserver` + `ovpn_server`) & 4-Door Self-Test**: Hosts 4 reachable travel doors: **Door 1:** WireGuard® UDP `:51821` (`10.10.10.1/24`), **Door 2:** WireGuard® Stealth UDP `:443 -> :51821`, **Door 3:** OpenVPN® Stealth TCP `:443 -> :11940` (`10.10.21.0/24`), and **Door 4:** OpenVPN® Fast UDP `:1194` (`10.10.20.0/24`), with Priority `988`/`991` Double-Hop compatibility for hotel/airplane/cruise Wi-Fi. Click **`🚪 Verify 4 Travel Doors`** (CLI `6 -> V` or `wgopilot server --test-doors`) to verify all 4 doors end-to-end.
   - **7-Provider Dual-Stack DDNS**: Point a permanent hostname via built-in `duckdns`, `noip`, `dynu`, `cloudflare`, `freedns`, `custom_url`, or `openwrt_ddns` (`ddns-scripts`).
3. **Arm `Remote Management Guard (Away Mode)` & Test on Cellular**:
   - Toggle **Remote Management Guard (Away Mode)** ON (`#/server-mode` or CLI `6 -> 13 -> 1`) so any potentially disruptive change prompts a **Proceed / Cancel** confirmation guard and WAN IP changes auto-update endpoints. Active remote travel sessions are further protected by **Travel Self-Lockout Guard** (preventing pausing, deleting, or isolating your live session).
   - **Before leaving home**, switch your phone off Wi-Fi onto **cellular data**, connect the WireGuard® app, and verify you can load `http://<router-lan-ip>/wgopilot/` or `http://10.10.10.1/wgopilot/`.

### Track 3: Hotel, Airport & Split-Tunneling Quick Start
- **5-Min Captive Portal Login Assist**: When a hotel, airport, or cafe Wi-Fi requires a browser splash login while Strict Cabin Seal is armed, click **`🏨 5-Min Captive Portal Assist`** on `#/cockpit` (or press `J` in CLI Cockpit) to temporarily unseal WAN for 5 minutes, complete login, and automatically re-seal.
- **Port 443 / OpenVPN® Stealth TCP `:443`**: If restrictive Wi-Fi blocks outbound UDP, run **Flight Wizard `#6` (Connect Safely on Hotel & Public Wi-Fi: Captive Portal + MAC Privacy)** or **`#7` (Bypass Blocked Hotel & Office Wi-Fi: OpenVPN® Stealth TCP `:443`)** via `#/quick-setup` (or CLI `4 -> 6` / `4 -> 7` / `O -> 3`) to wrap VPN traffic over HTTPS TCP port `:443`.
- **Device & Domain Split-Tunneling (`#/split-tunnel`)**: Route streaming boxes (`Netflix`, `Disney+`, `Prime Video`) or banking sites directly out native ISP WAN via **Table 100** (`wgopilot split` / `wgopilot bypass add <domain>` or Flight Wizard `#1`: **Keep Streaming TVs & Banking Working**) while keeping the rest of your network encrypted.
---

## Everyday How-To Recipes (10 Step-by-Step Guides)

Ten step-by-step guides for the tasks people do most often, with both **Web Cockpit** steps and **SSH CLI** shortcuts. These same guides live in your router under **`#/help` ➔ Everyday How-To Recipes**.

### Recipe 1: Bypass Netflix, Hulu, or Banking on One Smart TV (Keep VPN on Everything Else)
*Why do this?* Streaming apps and banks often block shared VPN addresses. Sending just your Smart TV (or specific streaming/banking websites) over your regular home internet fixes those blocks while keeping every phone, tablet, and computer protected behind the VPN.

**Web Cockpit Steps:**
1. Open **🔀 Split-Tunneling** (`#/split-tunnel`) in the left sidebar (or open **🚀 Flight Wizards** `#/quick-setup` ➔ **#1 Keep Streaming TVs & Banking Working**).
2. Under **Connected LAN Devices**, locate your Smart TV, Roku®, Apple TV®, or Fire TV® stick in the device list.
3. Change that device's policy dropdown from **🛡️ VPN Encrypted** to **🌐 Direct WAN Bypass**, then click **💾 Save Changes**.
4. *(Optional — to bypass Netflix, Hulu, or a bank on laptops and phones too)* Open **Domain & App Bypass** on the same page, expand **1-Click Category Domain Templates**, and turn on the **Streaming** and/or **Banking** packs (or type custom domains like `netflix.com` or `hulu.com`). Keep **Force Smart-TVs to Use Router DNS** and **Block Browser DoH/DoT Bypass** switched **ON** so smart TVs cannot sneak around your rules.
5. Open your streaming app on the TV to confirm playback works, while checking **🎛️ Cockpit** (`#/cockpit`) on your phone to confirm your phone still shows your VPN Exit IP.

**CLI Shortcut:** Run `wgopilot` ➔ `5) Split-Tunnel` ➔ `1` (devices) or `2` (1-Click Presets), or run `wgopilot split add <tv-ip> "LivingRoom-TV" wan` and `wgopilot bypass add netflix.com`.

---

### Recipe 2: Connect Your Phone Back to Your Home Router While Traveling (Step-by-Step QR Code)
*Why do this?* Use your own home internet connection, access local printers or home storage, and stay safer on hotel Wi-Fi by dialing straight into your home router in 30 seconds.

**Web Cockpit Steps:**
1. Open **🛩️ Inbound Server (Hangar)** (`#/server-mode`), or launch **Flight Wizard #4** (`Connect Back Home While Traveling`) in `#/quick-setup`.
2. Look at the **WAN / NAT Posture** status badge at the top of the card:
   - **`🟢 Public WAN`** or **`🟢 Double-NAT Port Forward Verified`**: You are ready for direct connections!
   - **`🟡 Double-NAT`**: Log into your ISP modem/router and forward **UDP port `51821`** to your WGOPilot™ router's WAN IP (or enable **UPnP Assist** inside **Remote Management Guard**).
   - **`🔴 CGNAT`** *(common on 5G home internet and Starlink®)*: Enable **Tailscale®** or **ZeroTier®** inside the **Remote Management Guard (Away Mode)** card (no modem port forwarding required).
3. Under **Connected Peers & QR Codes**, type a friendly name like `My-Phone`, choose **Full-Tunnel** *(all phone traffic goes through home)* or **LAN-Only** *(only reach home devices)*, and click **➕ Add Peer & QR**.
4. Install and open the free **WireGuard®** app on your phone, tap **+ ➔ Scan from QR code**, and point your camera at the QR code on screen.
5. Turn **ON** **🛫 Remote Management Guard (Away Mode)** (`#/server-mode`). Before leaving home, turn **OFF Wi-Fi** on your phone so it uses cellular data, switch the WireGuard® app **ON**, and verify you can load `http://10.10.10.1/wgopilot/`.

**CLI Shortcut:** Run `wgopilot` ➔ `6) Inbound VPN Server` (and `6 -> 13` for Away Mode), or run `wgopilot server start` followed by `wgopilot server add My-Phone`.

---

### Recipe 3: Log Into Hotel or Airport Wi-Fi (Captive Portals) Without Losing Protection
*Why do this?* Hotel, airport, and cafe Wi-Fi often require clicking "Accept" or entering a room number on a pop-up login page. When your **Cabin Seal (Kill Switch)** is locked, that login page cannot load until you give it a safe temporary window.

**Web Cockpit Steps:**
1. Connect your travel router to the hotel or airport Wi-Fi (or room Ethernet port) and open **🎛️ Cockpit** (`#/cockpit`).
2. On the amber **Traffic Lock Active** banner near the top (or via the **⏸️ Pause / Captive Portal** button), open the unified **Pause / Hotel Wi-Fi Captive Portal Assist** modal (`⏸️ Normal Temporary Pause` + `🏨 Hotel / Airport Wi-Fi Captive Portal Assist`)—or run **Flight Wizard #6** (*Connect Safely on Hotel & Public Wi-Fi* in `#/quick-setup`).
3. Choose **🏨 5-Min Captive Portal Assist** (or 15-min) and wait for the countdown timer to appear. WGOPilot™ temporarily opens normal web access so the hotel login page can load.
4. Open a browser tab on your phone or laptop (try `http://neverssl.com` or `http://captive.apple.com` if the pop-up doesn't appear automatically) and complete the hotel/airport Wi-Fi login.
5. As soon as you are online, click **🔒 Re-Seal VPN Now** (or let the 5-minute timer automatically re-lock Cabin Seal) and connect your VPN.
6. *(If the hotel blocks normal WireGuard® connections)* Open **📁 Config Files (.conf / .ovpn)** (`#/configs`) or **Flight Wizard #7** (*Bypass Blocked Hotel & Office Wi-Fi*) to connect via **OpenVPN® Stealth TCP `:443`**, which disguises VPN traffic like ordinary secure web browsing.

**CLI Shortcut:** Press `J` in the `wgopilot` Cockpit for **Captive Portal Assist** (or run `wgopilot --captive-portal start 5`), and press `O` for **OpenVPN® Stealth TCP `:443`**.

---

### Recipe 4: Migrate a GL.iNet® Travel Router From Stock VPN to WGOPilot™
*Why do this?* Upgrade OpenWrt®-based GL.iNet® travel routers from basic stock VPN switches to WGOPilot™'s AES-256 Hardware Vault key protection, Cabin Seal Kill Switch, sub-second Warm Standby failover, and 1-click hotel portal tools.

**Step-by-Step Migration:**
1. **Install WGOPilot™ Over SSH (Includes Port-80 Web Cockpit & 1-Click GL.iNet® Importer):** Connect via SSH (`ssh root@192.168.8.1` or your router's LAN IP) and run `sh install.sh`, pressing **`Enter`** for **`1) ⚡ Express Install (Recommended)`**. Setup installs `/etc/nginx/gl-conf.d/wgopilot.conf` for direct port-80 Web Cockpit access alongside the stock admin panel, saves a snapshot of your original router settings, and—during interactive `setup.sh`—offers a **1-Click GL.iNet® WireGuard® Key Importer & Stock VPN Disable** plus conflict advisories for `gl_dns`, `tor`, and `gl_ipv6`.
2. **Or Import in the `#/setup` Web Wizard:** Visit `http://<router-lan-ip>/wgopilot/` and sign in with your router `root` password. If a stock GL.iNet® client for WireGuard® is detected, the **3-Step First-Flight Setup Wizard** (`#/setup`) also presents a **1-click `📥 Import Existing GL.iNet® WireGuard® Key`** and **`🛑 Stop GL.iNet® Stock VPN Client`** banner.
3. **Or Use Commercial Providers / Custom Files:** **NordVPN®**, **Surfshark®**, **Mullvad®**, and **PIA®** are **100% automated** for WireGuard® (zero `.conf` or `.ovpn` files needed); **Proton VPN®** uses a **hybrid model** (browsing live countries, cities, and loads via API while WireGuard® uses portal-downloaded `.conf` profiles due to SRP-6a/2FA keygen, and OpenVPN® uses Vault credentials + `.ovpn` profiles). You can also drag-and-drop custom `.conf`/`.ovpn` files into **📁 Config Files** (`#/configs`). Every secret key is locked inside the Hardware Vault automatically.
4. **Run a Quick Health & Leak Check:** Open **🩺 Diagnostics & Recorder** (`#/diagnostics`) and run the **12-Point Self-Analyzer & Auto-Doctor** to clear any leftover `gl_dns`, `tor`, or `gl_ipv6` firewall conflicts, then verify your VPN Exit IP in **🛡️ Security & Leak Audit** (`#/leak-test`).

**CLI Shortcut:** Run `wgopilot doctor --fix` right after `sh install.sh`, then `wgopilot --setup` to connect your provider.

---

### Recipe 5: Switch VPN Providers Without Interrupting a Live Movie Stream
*Why do this?* Normally, switching VPN providers or accounts drops every active connection and freezes whatever is playing on your TV. With WGOPilot™, you can keep the movie playing smoothly while changing providers underneath.

**Web Cockpit Steps:**
1. **Keep the Movie Uninterrupted First:** Open **🔀 Split-Tunneling** (`#/split-tunnel`) and temporarily set the TV or streaming box playing the movie to **🌐 Direct WAN Bypass** (or toggle on the **Streaming** domain pack). Because that device now rides your native internet directly, your movie keeps playing with zero pause while you change VPN providers.
2. *(Switching between servers or `.conf` profiles on the same provider)* Pin a backup server or 2nd `.conf` file as your **Warm Standby** in **🌐 Select Destination** (`#/servers`) or **📁 Config Files** (`#/configs` ➔ **📌 Standby**), then click **Instant Swap** in **🛠️ Maintenance Hangar** (`#/maintenance`) to switch in under 1 second without dropping the interface.
3. *(Switching to a brand-new provider like NordVPN®, Surfshark®, Mullvad®, Proton VPN®, or PIA®)* Open **⚙️ Settings & Tuning** (`#/settings` ➔ **Core VPN & Cabin Seal**), choose the new provider, enter your new account credentials (Access Token, Account Number, login, or WireGuard® Private Key) into the **Hardware Vault**, and click **💾 Save Changes**. WGOPilot™ verifies your new credentials *before* taking down the old tunnel so **Cabin Seal** stays locked throughout.
4. Open **🌐 Select Destination** (`#/servers`), choose a city (keep **Pool Mode** enabled for steady movie playback), click **🎯 Fly**, and switch the TV back to **🛡️ VPN Encrypted** in **🔀 Split-Tunneling** whenever you're ready.

**CLI Shortcut:** Press `W` in `wgopilot` for a sub-second Warm Standby swap, or go to `9 -> 1 -> 1` to switch commercial providers safely.

---

### Recipe 6: Back Up Your Router Before an OpenWrt® Firmware Upgrade (and Restore in 60 Seconds)
*Why do this?* Firmware upgrades can occasionally reset installed packages or custom configs. Saving a backup snapshot to your computer takes 10 seconds and lets you restore your entire VPN setup in under a minute.

**Web Cockpit Steps:**
1. Open **🔐 Backup & Restore** (`#/backup`) in the left sidebar.
2. Click **💾 Create Snapshot**—or check **`🔐 Encrypt Snapshot (Optional AES-256 Passphrase)`** and enter a passphrase to create an encrypted **`.tar.gz.enc`** snapshot directly in the Backup Manager. *(Automatic network-only rollback `.bak` files from `/etc/config/network` are neatly separated in a collapsible section below your full snapshots so your backup list stays clutter-free.)*
3. Click **📥 Download to PC** and save the file somewhere safe on your computer *(always keep a copy off the router before upgrading firmware!)*.
4. Perform your OpenWrt® firmware upgrade (`owut`, `auc`, or `sysupgrade`). WGOPilot™ automatically registers its files and Vault keys to survive upgrades.
5. After the router reboots: if anything looks missing, run `wgopilot self-heal` in SSH—or open **🔐 Backup & Restore** (`#/backup`), click **📤 Upload from PC**, select your saved snapshot, and click **🔄 Restore**. *(WGOPilot™ checks the file for errors before applying it and saves a safety rollback copy automatically.)*

**CLI Shortcut:** Run `/usr/share/wgopilot/helpers/backup_manager.sh --create` (or `wgopilot` ➔ `8 -> 6`) before upgrading, and `wgopilot self-heal` after reboot if needed.

---

### Recipe 7: Set Up Instant Phone Alerts (ntfy, Discord, Telegram, or Email) for Outages & Failovers
*Why do this?* Know right away if your home internet goes out, your router switches to a backup VPN server, or your home IP address changes while you are traveling.

**Web Cockpit Steps:**
1. Open **🚀 Flight Wizards** (`#/quick-setup`) ➔ **#5 Get Alerts If Internet or VPN Drops** for guided 30-second setup, or open **🔔 Push & Email Alerts** (`#/notifications`).
2. Choose how you want to receive alerts:
   - **ntfy.sh™ *(Fastest, No Account Needed)*:** Install the free **ntfy** app on your iPhone/Android, tap **+** to subscribe to the unique topic name shown on screen, and save.
   - **Discord® / Telegram® / Email (SMTP):** Paste your Discord® Webhook URL, Telegram® Bot Token + Chat ID, or email server details *(supports multiple comma-separated email addresses like `you@home.com, partner@home.com`)*.
3. Leave **Anti-Spam Alert Cooldown** at **`30 min`** so brief Wi-Fi hiccups never spam your phone.
4. Click **🔔 Send Test Alert** and check your phone. You should receive a clean status card showing your router's name, Tunnel state, and Cabin Seal status.

**CLI Shortcut:** Run `wgopilot` ➔ `9 -> 4` to configure channels, or run `wgopilot notify test` to send a test alert immediately.

---

### Recipe 8: Fix Slow VPN Speeds or Buffering (Speedometer, Auto-MTU & Workload Optimizer)
*Why do this?* Buffering video and sluggish web pages usually happen when packets are slightly too large for your ISP link, your chosen VPN city is busy, or router buffers aren't tuned for high-speed streaming.

**Web Cockpit Steps:**
1. Open **⚡ Speedometer** (`#/speedtest`) to measure your live VPN speed, and run the **ISP vs. VPN Bottleneck Analyzer** in **🩺 Diagnostics & Recorder** (`#/diagnostics`) to see whether your ISP, router CPU, or VPN server is the bottleneck.
2. In **🩺 Diagnostics & Recorder** (`#/diagnostics`) (or **⚙️ Settings & Tuning** ➔ **Probe MTU**), click **📏 Probe Optimal MTU** and apply the suggested packet size (often `1350`, or `1320` on PPPoE, cellular, or hotel Wi-Fi) so large pages never stall halfway.
3. Open **⚙️ Settings & Tuning** (`#/settings`) ➔ **Workload & CPU Optimizer** (or pick a **Flight Mode Preset** on **🎛️ Cockpit** `#/cockpit`): select **🎬 Streaming** *(turns on multi-core CPU sharing, 4 MB RAM buffers, and Pool Mode so a movie stream never changes IP mid-play)* or **🎮 Gaming** *(for lowest ping)*.
4. Still sluggish? Open **🌐 Select Destination** (`#/servers`) and click **🎯 Fly** on a closer city, then run **DNS Speed Race** in **⚙️ Settings & Tuning** to switch to the fastest DNS resolver in 1 click.

**CLI Shortcut:** Run `wgopilot speedtest`, `wgopilot mtu auto`, `wgopilot optimize --apply streaming`, and `wgopilot dns fastest`.

---

### Recipe 9: Block Ads, Trackers & Malware Across Every Phone & Smart TV (Zero-Flash DNS Shield)
*Why do this?* Stop pop-ups, ad trackers, and malicious websites on every TV, game console, and phone in your home without installing browser extensions and with **zero wear** on router flash storage because blocklists live strictly in temporary memory (RAM).

**Web Cockpit Steps:**
1. Open **🚀 Flight Wizards** (`#/quick-setup`) ➔ **#3 Block Ads, Trackers & Malware**, or open **⚙️ Settings & Tuning** (`#/settings`) ➔ **Threat Shield, RAM Budget & Daily Flight Schedule**.
2. Pick your protection level: **Ad, Tracker & Malware Shield** *(blocks ads, trackers, and phishing/malware)* or **Family Shield** *(also blocks adult sites and enables SafeSearch)*.
3. Switch **ON** **Force Smart-TVs to Use Router DNS** and **Block Encrypted Browser DNS Bypass** so apps and smart TVs cannot sidestep your filter using hardcoded `8.8.8.8` or browser private DNS.
4. Keep **Max Router RAM Ceiling** at **`80%`** (default) so smaller routers always stay well within safe memory limits, then click **💾 Save Changes**.

**CLI Shortcut:** Run `wgopilot` ➔ `9 -> 1` to configure Threat Shield and `wgopilot set MAX_RAM_PCT 80` to confirm the memory ceiling.

---

### Recipe 10: Set Up Safe Travel & Checkpoint Protection (Discreet Mode, Cover Screen & Physical Button)
*Why do this?* When traveling through strict regions or border checkpoints, keep your router looking like a plain, ordinary home gateway and keep an encrypted off-router backup ready just in case.

**Web Cockpit Steps:**
1. **Save Your Off-Router Travel Capsule First:** Open **🔐 Backup & Restore** (`#/backup`), create an **Encrypted System & Travel Capsule** (saved and dispatched with timestamped filenames **`sys-gateway-diag-YYYYMMDD-HHMM.bin`**, and sent via genuine **RFC-2045 `multipart/mixed` MIME email attachments** with `System Gateway` sender when SMTP alerts are enabled), and download both the encrypted capsule file and its matching restore guide to your laptop, phone, or cloud drive before leaving home.
2. **Turn On 8-Surface Discreet Mode (Cover Screen):** Open **⚙️ Settings & Tuning** (`#/settings`) ➔ **Travel, Privacy Standby & Anti-DPI Suite** and turn **ON** **Discreet Mode** (and optionally **Cover Mode Idle Auto-Lock**). Browser tabs, login screens, sidebar menus, router web links, alerts, and the SSH menu immediately switch to plain "System Administration Gateway" labels and hide Help pages while active. *(Turn Discreet Mode OFF in Settings anytime to restore the normal Cockpit.)*
3. **Set Up the Physical Button Trigger (Optional):** In the same **Travel, Privacy Standby & Anti-DPI Suite** card, assign your router's physical **WPS / Action button** (triggered by 3 deliberate presses within 5 seconds) to **Discreet Mode**, **Clear Keys**, or **Capsule Standby** so you can activate protection without opening a browser.
4. **Enable Smart Cold-Boot Standby Guard (Optional):** Choose **Smart Location-Aware Standby** so if your router is unplugged and powered back on away from your trusted home modem, it boots quietly into safe Cover Standby until you sign in.

**CLI Shortcut:** Run `wgopilot` ➔ `9 -> 6` (Stealth, Privacy & Travel); full Cover Mode & offline recovery options are documented directly inside your authenticated router's **`#/help`** Knowledge Base and CLI **`?`** manual.
---

## 2. Understanding the Web Cockpit HUD & Navigation (`#/cockpit`)

Four live cards across the top of every browser screen show VPN state, Kill Switch status, ping/Autopilot health, and live throughput. Clicking any badge opens the matching tool or popup.

At the top of every screen, 4 live instrument cards summarize your connection *(on mobile screens `<= 640px`, the HUD automatically collapses when navigating off `#/cockpit` (unless you explicitly expand it) to give you maximum screen room)*:
- **Gauge 1: Flight Status & Destination**: Shows whether your tunnel is **🟢 Flying** or **⚪ Grounded**, your active city/airport, and Inbound Server state. *Click the destination or gate name to jump directly to 🌐 `Select Destination` (`#/servers`) or 📁 `Config Files (.conf / .ovpn)` (`#/configs`).*
- **Gauge 2: VPN Exit IP & Cabin Seal (Kill Switch)**: Displays your active **VPN Exit IP** (or **ISP / WAN IP** when disconnected) and whether your **Cabin Seal (Kill Switch)** is **🟢 STRICT** (blocks all leaks if the VPN drops) or **⚪ OFF**. *Click the IP to open 🛡️ `Security & Leak Audit` (`#/leak-test`).*
- **Gauge 3: Latency, Handshake & Autopilot**: Shows live ping RTT, handshake freshness, and whether **Autopilot** is active. *Click the latency readout to open ⚡ `Speedometer` (`#/speedtest`).*
- **Gauge 4: Live Traffic & Router Load**: Shows real-time Download (`↓ RX`) and Upload (`↑ TX`) throughput, CPU load, and available RAM/Flash.

### Web Cockpit Navigation & Screen Reference (4 Avionics Groups + Spotlight Search)
- **✈️ Flight Control**: 🎛️ `Cockpit` (`#/cockpit`), `🚀 Flight Wizards ▸` (`#/quick-setup` — 3-Step First-Flight Setup + 9 Frequency-Ordered Multi-Setting Workflows with attached flyout submenu & clickable summary tiles), 🌐 `Select Destination` (`#/servers`), 📁 `Config Files (.conf)` / `Config Files (.conf / .ovpn)` (`#/configs` — dynamic sidebar label based on whether OpenVPN® is active)
- **🛡️ Routing & Security**: 🔀 `Split-Tunneling ▸` (`#/split-tunnel`), 🛡️ `Security & Leak Audit` (`#/leak-test`), 🛩️ `Inbound Server (Hangar)` (`#/server-mode` — **4 independent sibling cards**: `Inbound Server Status & Controls` with live NAT posture badge, `Connected Peers & QR Codes` with **`📱 View All Client QR Codes`**, `Remote Management Guard (Away Mode)`, and `Router Wake-on-LAN & Local Tools`)
- **⚙️ Tools & Tuning**: ⚙️ `Settings & Tuning ▸` (`#/settings`), ⚡ `Speedometer` (`#/speedtest`), 🩺 `Diagnostics & Recorder ▸` (`#/diagnostics`), 🛠️ `Maintenance Hangar ▸` (`#/maintenance`)
- **📚 System & Records**: 🔔 `Push & Email Alerts` (`#/notifications`), 🔐 `Backup & Restore` (`#/backup`), 📝 `Pilot's Logbook` (`#/notes`), 📚 `Knowledge Base` (`#/help` — **3-Track Quick-Start Hub**, **Categorized Knowledge Base**, and **Interactive Glossary** where clicking any underlined `.glossary-term` opens a centered definition popup plus full A–Z lookup)
- **🔍 Spotlight Search (`Ctrl+K` / `/`)**: Press `Ctrl+K` or `/` from any screen to jump directly to any setting, card, or documentation topic, or type a city, country, or 3-letter IATA airport code (`clt`, `lhr`) to fly directly to a VPN destination!

### Key Web Cockpit UX Features
- **Dynamic SVG Network Topology Map**: Directly on 🎛️ `Cockpit`, an interactive live SVG diagram visualizes your LAN clients, Bypassed devices/domains (Table 100), Active WireGuard®/OpenVPN® tunnel, Warm Standby peer, and Inbound `wgserver` remote peers in real time.
- **Real-Time System Integrity & Drift Alert Banner**: WGOPilot™ monitors **your configured security preferences**, including Cabin Seal (Kill Switch), IPv6 Shield, DNS Leak Protection, Stealth TTL, and Split-Tunnel rules that you can customize at any time in ⚙️ `Settings & Tuning` (`#/settings`) and 🔀 `Split-Tunneling` (`#/split-tunnel`). If an external tool or OpenWrt® package update modifies those underlying firewall or routing rules (`wgopilot drift`), the banner alerts you and offers a 1-click **🛠️ Auto-Heal & Restore** button (`wgopilot repair-drift`) to re-apply your configured settings (or you can adjust your preferences directly in `#/settings`).
- **Cabin Seal (`STRICT`) Traffic Lock Active Banner & Unified Pause / Captive Portal Modal**: Whenever your outbound VPN is disconnected while Cabin Seal (Kill Switch) is set to `STRICT`, Cockpit displays a prominent Traffic Lock Active banner (and CLI shows `Skies (WAN) : 🔒 Sealed by Cabin Seal`) with 1-click rescue actions (`🛫 Reconnect VPN`, `🔓 Temporarily Unseal`) plus the unified **Pause / Hotel Wi-Fi Captive Portal Assist** modal (`⏸️ Normal Temporary Pause` + `🏨 Hotel / Airport Wi-Fi Captive Portal Assist`).
- **Guided Connection Recovery Modal**: If a WireGuard® or OpenVPN® tunnel fails to handshake or lacks valid Hardware Vault credentials, WGOPilot™ automatically presents the Guided Connection Recovery Modal with 5 in-place Card Popups and recovery actions: *Retry Connection*, *Open Warm Standby & Failover*, *Check Hardware Vault Keys*, *Connect Safely on Hotel & Public Wi-Fi*, and *Network, MTU & DNS Tuning*.
- **🚀 Flight Wizards Flyout Submenu (`▸`) & 3-Step Wizard (`10 Guided`)**: The left sidebar flyout submenu (`▸`), `Ctrl+K` Spotlight Search, and CLI Option `4` provide both the **🧭 3-Step Provider & Key Setup Wizard** (`#/setup`, CLI `P`) and **⚡ 9 Frequency-Ordered Multi-Setting Feature Wizards** (`#1` Keep Streaming TVs & Banking Working *(Split-Tunnel Bypass)*, `#2` Auto-Fix Drops & Slow Servers *(Autopilot + < 1s Standby)*, `#3` Block Ads, Trackers & Malware *(DNS Threat Shield)*, `#4` Connect Back Home While Traveling *(Inbound VPN Server + QR)*, `#5` Get Alerts If Internet or VPN Drops *(Opt-In Push & Email)*, `#6` Connect Safely on Hotel & Public Wi-Fi *(Captive Portal + MAC Privacy)*, `#7` Bypass Blocked Hotel & Office Wi-Fi *(OpenVPN® Stealth TCP :443)*, `#8` Fix Game Console Strict NAT (PS5 / Xbox) *(Direct WAN Gaming)*, `#9` Save Data on Cellular & Metered Hotspots *(Monthly Data-Cap Guard)*).
- **Proactive Resource Health Alert Notice (≥ 85% Flash/RAM)**: The Cockpit HUD continuously monitors available memory and storage, automatically displaying an alert notice whenever Flash or RAM utilization reaches or exceeds 85%, prompting proactive cache cleanup before storage headroom is constrained.
- **`⋮` Related Cards In-Place Popup Modal & 3-Tier Card Help (`?`)**: Every card in the Web Cockpit provides instant modal assistance in its top-right corner without navigating away:
  - **`⋮` Related Cards Modal & Safe Edit & Save**: Opens related configuration or diagnostic cards in an in-place modal. Changes wait safely until you click **✓ OK** or **💾 Save Changes**; clicking **✕ Cancel** undoes everything instantly.
  - **Contextual 3-Tier Card Help (`?`)**: Clicking the **`?`** button opens 3-tier clear step-by-step guidance, key actions, and technical mechanics for that exact instrument.
  - **`📓 Add to Pilot's Logbook` Quick Popup**: Inside Card Help, click **`📓 Add to Pilot's Logbook`** to launch a quick note popup pre-filled with the current topic title and text. Choose an existing logbook page or create a brand new page in 1 click and save without losing your workflow.
  - **Automatic Return-to-Card-Help**: Saving or closing the Logbook popup automatically returns you directly back to your Card Help modal. Similarly, clicking **`🪟 Connected Card`** launches the live settings card in an in-place modal; saving or closing the Connected Card returns you immediately to Card Help.
  - **🪟 Single Canonical Homes & In-Place Card Popups**: Core subsystems maintain single canonical homes with convenient in-place card popups: **Autopilot & Warm Standby** is canonically hosted on 🛠️ `Maintenance Hangar` (`#/maintenance`) and accessible from ⚙️ `Settings & Tuning` (`#/settings`) via **`🛠️ Configure Autopilot & Standby`**, while duplicate full cards in Settings are replaced with fast popup launchers (`Workload Optimizer`, `DNS Speed Race`, `Probe MTU`, `Report & /tmp Cleanup`, and `Configure Schedules`).
  - **✈️ Universal Flight Progress Modal**: Every top-level menu navigation, flyout submenu switch, and in-place Card Popup displays a responsive loading modal while fetching fresh telemetry, dismissing automatically on the exact animation frame rendering finishes so the UI stays smooth, responsive, and flicker-free.
- **Per-File Unique Vault Pointers (`VAULT_MANAGED:<id>`), Shadow Backups & `📥 Export .conf (Restore Keys)`**:
  - Whether you keep multiple commercial VPN `.conf` profiles or several work/branch office `.conf` files on your router, each file's `PrivateKey` and `PresharedKey` is stored under a unique `VAULT_MANAGED:<id>` pointer in `/etc/wgopilot/vault/` and continuously mirrored into `/etc/wgopilot/vault/.backup/` with SHA-256 verification and automatic self-healing, so multiple `.conf` files never overwrite or lose each other's keys.
  - If you want to use a saved `.conf` profile on another device (such as a laptop or phone outside WGOPilot™), click **`📥 Export .conf (Restore Keys)`** on 📁 `Config Files (.conf / .ovpn)` (`#/configs`) to download a standalone copy with your decrypted keys re-inserted.
  - ⚠️ **Security Note**: Exported `.conf` files contain live plaintext cryptographic keys. Store them securely and delete them from your PC's `Downloads` folder after importing them into your target device.
- **Standalone Individual Servers vs. City/Country Pools (Two Completely Separate Architectures)**:
  - Many online router guides assume WireGuard® can only connect to a single static server IP. A standalone individual server points to one physical machine, so if it gets overloaded or goes down for maintenance, a static `.conf` breaks until you manually replace it.
  - Modern VPN providers also offer **City & Country Pools**, a **separate provider-managed server pool** behind a load-balanced / double-NAT ingress gateway, reachable **only via its pool domain**. The provider's domain/gateway dynamically assigns your backend pool server (individual servers inside a pool cannot be picked directly). Meanwhile, each city's **Individual Servers list** is a **completely separate cluster of standalone servers** in that city, unrelated to the City Pool. WGOPilot™ natively resolves pool domains, pairs the matching key, and automatically re-binds via DDNS/Autopilot if the pool rotates, eliminating manual `.conf` file juggling while still letting you pick standalone individual servers or import custom `.conf`/`.ovpn` files whenever you want.
---

## 3. Using the Interactive SSH Cockpit & Sub-Menus (`wgopilot`)

Run every setting from a desktop or phone SSH client using the 42-column interactive menu. Number keys open submenus, letters toggle common controls, and `00` jumps back to the main menu.

Run `wgopilot` from any SSH terminal (desktop terminals or mobile SSH clients like Termux, Termius, and JuiceSSH) to launch the 42-column interactive CLI Cockpit:

### Main CLI Cockpit Menu & Hotkeys (1:1 Web-Aligned 4-Group Menu)
- **Main Menu Options (`1–9`, `?`, `/`, `0`)**:
  - *Group 1: Flight Control:*
    - `1) ⚡ Connect / 🛑 Disconnect VPN` : Toggle VPN tunnel connection
    - `2) 🌐 Select Destination (Cities / Aliases)` : Browse countries/cities/IATA codes, or press `@` for Quick Alias (`helpers/aliases.txt`)
    - `3) 📁 Config Files (.conf / .ovpn)` : Manage saved profiles, Vault key protection, OpenVPN® TCP `:443`, & standalone exports
    - `4) 🚀 Flight Wizards (10 Guided)` : `P` 3-Step First-Flight Wizard + 9 guided multi-setting workflows (`1` Keep Streaming TVs & Banking Working *(Split-Tunnel Bypass)*, `2` Auto-Fix Drops & Slow Servers *(Autopilot + < 1s Standby)*, `3` Block Ads, Trackers & Malware *(DNS Threat Shield)*, `4` Connect Back Home While Traveling *(Inbound VPN Server + QR)*, `5` Get Alerts If Internet or VPN Drops *(Opt-In Push & Email)*, `6` Connect Safely on Hotel & Public Wi-Fi *(Captive Portal + MAC Privacy)*, `7` Bypass Blocked Hotel & Office Wi-Fi *(OpenVPN® Stealth TCP :443)*, `8` Fix Game Console Strict NAT (PS5 / Xbox) *(Direct WAN Gaming)*, `9` Save Data on Cellular & Metered Hotspots *(Monthly Data-Cap Guard)*) (`wgopilot -fw` / `-qs`)
  - *Group 2: Routing & Remote Access:*
    - `5) 🔀 Split-Tunnel (Devices & Apps)` : `1` Devices, `2` 1-Click Presets, `3` Custom Domains, `4` Test Website, `5` Network/VLAN, `6` Domestic Country
    - `6) 🛩️ Inbound VPN Server (Hangar)` : Host `wgserver`, QR codes, Guest LAN Isolation & Remote Guard (`[I]`)
  - *Group 3: Performance, Health & Maintenance:*
    - `7) 🩺 Diagnostics, Speed & Leak Audit` : 17-tool suite (`1` Self-Analyzer, `2` Leak Test, `3` Speedometer, `4` Ping Benchmarker, `5` Status/IP, `6` Flight Recorder Log, `7` Bandwidth Trends, `8` Conflict Scan, `9–17` Probes/Audit incl. `13` Workload Optimizer)
    - `8) 🛠️ Maintenance, Autopilot & Backup` : `1` Autopilot (`helpers/autopilot.sh` with live `Loss / RTT`, `T` thresholds, `2` Max Load %, `P` Pin/Unpin, `S` Standby), `2` Warm Standby, `3` Self-Healing Repair Wizard, `4` Cron Schedules, `5` Firewall Audit, `6` Config Backup & Restore, `7` Software Updates, `8` Restart Network
  - *Group 4: Settings, Alerts & Help:*
    - `9) ⚙️ Settings, Vault, Alerts & Stealth` : `1` Tunnel & Network Prefs (`1` Provider, `2` Kill Switch, `3` DNS, `4` Gate Select, `5` Server Group, `6` Autopilot/SB, `7` MTU, `8` IPv6, `9` Keepalive, `10` Preset, `11` Interface, `12` WAN GW, `13` Advanced, `14` Label, `15` Time Fmt, `16` LED incl. **`💡 Blink LED (3s)`** test & generic unnamed `led` filter, `P` Unified Pause/Portal Assist, `E` CLI Editor, `L` Language), `2` Key & Credential Vault, `3` Destination Aliases, `4` Push & Email Alerts, `5` Port Forwarding, `6` Stealth, Privacy & Travel, `7` System Setup & Uninstall
    - `?) 📚 Help, Logbook & Deals` : Offline 42-col manuals (`1` CLI Shortcuts, `2` Feature Docs, `3` Pilot's Logbook, `4` Partner Deals, **`G` Glossary of VPN & Network Terms**, **`T` Troubleshooting Symptom → Fix**)
    - `/) 🔍 Search` : Instant destination, setting & tool search
    - `0) 🚪 Exit wgopilot` (or `q`)
- **Direct Toggle & Jump Hotkeys**:
  - **`[A]` Cabin Seal (Kill Switch)**: Toggle Strict Cabin Seal on/off (with safety confirmation before disarming).
  - **`[B]` Gate Select 42-Col Picker Menu**: Open the 42-col Gate Select picker menu (`🌐 Pool` — dynamic provider pool domain, Fastest Server, and Manual Server Picker modes — standalone individual servers; automatically locked to `🔒 Dedicated Gate` when using Dedicated IP).
  - **`[G]` 7-Group Server Group Picker**: Switch across all 7 WGOPilot™ server groups (`Standard`, `P2P Optimized`, `Double VPN / MultiHop / Secure Core`, `Onion Over VPN`, `Dedicated IP`, `Static IP`, and `Port Forwarding`) with automatic alias normalization and provider-capability filtering.
  - **`[@]` Quick Alias (Cockpit & Option 2)**: Jump straight to 3-letter IATA airport or custom alias boarding (`Q` exits `wgopilot` on Cockpit).
  - **`[P]` Pause / Resume VPN Menu**: Available in Settings (`9` ➔ `1` ➔ `P`) or the Related Tools drawer (`J`). Steps traffic onto direct ISP WAN for 1–120 minutes (default 15m), preserves Cabin Seal state, exposes a live remaining countdown, and automatically reconnects and re-seals when the timer expires.
  - **`[W]` Warm Standby Manager**: Inspect, pin, or instant-swap (`< 1s`) your pre-staged Warm Standby peer (or `Option 8 -> 2`).
  - **`[I]` Inbound WG Server**: Jump directly to the Inbound WireGuard® Server Hangar (`wgserver`, or `Option 6`).
  - **`[O]` Stealth 443 & OpenVPN®**: Launch the On-Demand OpenVPN® Engine & TCP `:443` stealth mode.
  - **`[L]` Pilot's Logbook**: Open persistent per-topic router engineering notes.
  - **`[U]` Update / `[F]` Auto-Fix & Retry**: Conditional hotkeys shown when a new release is ready (`U`) or if an update rolled back and can be auto-healed (`F`).
- **Quick Row (`Quick: @)Alias O)OVPN V)Leak C)Chk R)Spd`)**:
  - **`@`** — Jump directly to **Quick Alias** (`helpers/aliases.txt`).
  - **`O`** — Open **Stealth 443 & OpenVPN®** engine.
  - **`V`** — Launch the 5-vector Security & Leak Audit (`--leak-test`).
  - **`C`** — Run the 12-point Pre-Support System Self-Analyzer & Auto-Doctor (`doctor`).
  - **`R`** — Run the live Speed & Latency Benchmarker (`speedtest`).
  - **`D`** — Dismiss an active **User Advisory** notice (when shown above the Quick Row).
  - **`J`** — Open the **🔗 Related Tools** jump menu inside sub-menus (or from the Quick Menu / Pause options).

### Universal Sub-Menu Navigation, Text Editor Choice & Picker Shortcuts
- **Easy-to-Use CLI Text Editor (`vi` vs. `nano`)**: During `bin/setup.sh` or at any time inside **Settings (`9` ➔ `1` ➔ `E`)**, you can choose between OpenWrt®'s built-in `vi` editor or one-click install and select **`nano`** (an easy-to-use text editor with on-screen shortcut hints) for editing Pilot's Logbook notes and `.conf` files. Whenever `nano` is installed, the CLI editor prompts in both **Pilot's Logbook notes** and **Config Editor** automatically show both **`[V] vi`** and **`[N] nano`** direct shortcuts so you can pick either editor on the fly.
- **`J) 🔗 Related tools`**: Available in every sub-menu to jump directly to related configuration or diagnostic screens without backtracking.
- **Context-Aware `Next:` Action Bars**: Every diagnostic and status screen ends with actionable next steps (e.g., `Next: [A] Toggle Cabin Seal | [V] Verify | [Enter] Done`) (no dead-end `Press Enter` prompts).
- **`Before -> After` Change Feedback**: Changing any setting prints immediate `Before -> After` confirmation.
- **Location & Server Picker Shortcuts**: Inside the CLI Destination Country & City Lists (`Option 2`), lists are **sorted A–Z** with **left-gutter `⭐` active markers**, a **1 Hz CLI progress spinner** during API/cache steps, and a unified **`0) ⬅️ Previous Menu (or Enter/q)`** footer. Use **`[n/p]`** to page forward/back and **`[a-z]`** or **`/a`** for instant letter jump to any country starting with that letter. Inside City/Server Pickers, press **`B`** to open the 42-col Gate Select picker menu (**Provider-Aware Gate Mode**: `Surfshark® Standard` offers **Provider Pool (Auto)** & **Static Config Mode**, while `Static IP` / `MultiHop` and `NordVPN®` offer **Fastest Server** & **Manual**), **`W<n>`** (e.g., `W1`) to pin server `#n` as your Warm Standby peer, or **`S<n>`** (e.g., `S1`) to save server `#n` as a local `.conf` profile.
- **Inline Diagnostics Tools & Stability Counter Log Drawer (`#/diagnostics`)**: Both the **ISP WAN vs. VPN Bottleneck Analyzer** and **VPN vs. WAN Domain Checker** render inline right on **Diagnostics & Recorder (`#/diagnostics`)**, while **Connection Stability Counters** (`Tunnel Drops`, `Handshake Timeouts`, `DNS Lookup Errors`) inside the 12-Point Self-Analyzer display an expandable syslog excerpt drawer whenever any counter is `> 0`, paired with the zero-exposure **Flight Data Card** (`wgopilot card`).
- **`0` / `q` & `00`**: Press `0` or `q` to step back one menu level, or type `00` from any nested sub-menu to jump straight back to the Main Cockpit.
- **Clean Plain-Text Mode (`NO_COLOR` / `TERM=dumb`)**: ANSI colors are used automatically on interactive terminals and disabled automatically when piped or when `NO_COLOR` or `TERM=dumb` is set.
---

## 4. Boarding Destinations & One-Shot CLI Commands (`#/servers`)

Search by city, country, or 3-letter airport code (`ATL`, `LHR`), tune kernel settings for streaming, gaming, or privacy, and open forwarded ports on supported providers.

On the 🌐 **`Select Destination` (`#/servers`)** page or via SSH:
1. **Above-the-Fold Search Bar (🔍)**: Type a country (`US`, `Germany`), city (`Charlotte`, `Tokyo`), **3-letter IATA airport code** (`ATL`, `CLT`, `ORD`, `LHR`, `FRA`, `NRT`), or **Custom Alias** (`home`, `work`, `hq` stored in `helpers/aliases.txt`).
2. **🎯 Direct Match — Click to Fly**: Matching cities appear immediately at the top of the card above the fold. Click any green pill to board immediately without scrolling.
3. **Profile Storage Separation (`wg_config/custom/`)**:
   - Outbound custom VPN client profiles (`.conf` and `.ovpn`) live in `wg_config/custom/outbound_vpn/`.
   - Generated Inbound Server client profiles (for your phones, laptops, or branch routers connecting into `wgserver`) live in `wg_config/custom/inbound_server/`.
4. **One-Shot SSH Commands**:
   - **🌐 Connection, Pause & Destinations**: `wgopilot up`, `wgopilot down`, `wgopilot status`, `wgopilot pause [1-120]`, `wgopilot resume`, `wgopilot rotate [target]`, `wgopilot <iata|alias|country>` (e.g., `wgopilot clt`, `wgopilot fr`), `wgopilot -s <code|alias>`, `wgopilot -g <group>`.
   - **🩺 Speed, Health & Self-Healing**: `wgopilot speedtest`, `wgopilot ping`, `wgopilot doctor [--fix|--json]`, `wgopilot --recover [--json]`, `wgopilot card [--save]`, `wgopilot drift`, `wgopilot repair-drift`, `wgopilot repair`, `wgopilot self-heal`, `wgopilot --leak-test`, `wgopilot --conflicts`.
   - **⚙️ Smart Tuning & Workloads**: `wgopilot mtu [auto|<1200-1500>|--raw|--json]`, `wgopilot dns [fastest|race|<ip>|--raw|--json]`, `wgopilot optimize [--audit|--apply|--reset] [streaming|gaming|p2p|privacy|wholehome]`, `wgopilot get <KEY> [--raw|--json]` / `set <KEY> <VAL>`, plus `WGOPILOT_NON_INTERACTIVE=1` (zero-prompt scripting mode exiting with code `2` on unknown `--flag` or when interactive TTY is required).
   - **🛡️ High Availability & Protocol**: `wgopilot ovpn [status|up|down|install|remove|tcp|udp]`, `wgopilot standby [status|pin|unpin|swap|refresh]`, `wgopilot autopilot [status|on|off|log]`.
   - **🔀 Split-Tunneling**: `wgopilot bypass [list|add <domain>|del <domain>]`, `wgopilot split [add <ip> [name] [pol]|policy <ip> <vpn|wan|vpn_only|block>|preset <name>]`.

### Workload Optimizer (`helpers/optimizer.sh`), Regional Pools & Input Border Key
- **5 On-Demand Workload Profiles & Bidirectional Flight Mode Sync**: Run the **VPN Workload Optimizer** (`#/settings` popup or CLI `7 -> 13`) or click any of the **5 Cockpit 1-Click Flight Mode Presets** (`FLIGHT_PRESET`: `streaming`, `gaming`, `p2p`, `privacy`, `wholehome` — with `standard` accepted as an alias for `wholehome`). Both stay bidirectionally synchronized (`standard` &harr; `wholehome`) and apply RAM-scaled kernel buffer tuning (`4 MB` on &ge;256 MB RAM, `1 MB` on &lt;256 MB RAM) + multi-core packet steering (`RPS`/`XPS`):
  - **`streaming` (4K UHD Remux, Media & IPTV)** & **`wholehome` (Whole-Home & Work)**: Recommend **`pool (Regional Pool)`** (**`🟢 OPTIMAL`** on pool-capable providers such as `NordVPN®` `*.wg.nordhold.net` and `Surfshark®` `*.prod.surfshark.com` in the `standard` group). A City/Country Pool is a separate provider-managed pool behind a load-balanced / double-NAT ingress gateway reachable only via its pool domain; WGOPilot™ resolves the pool domain at connect time, pairs the pool-assigned ingress gateway IP with its exact matching Curve25519 `PublicKey`, and keeps OpenWrt® locked onto that single unchanging IP for the entire session (zero mid-movie shifts), protected by **Active Stream Guard (`1500 KB/s` / `12 Mbps`)** and multi-metro **Warm Standby** failover. `wholehome` audits the 5 core whole-home stability pillars (HA Gate Mode, Cabin Seal & IPv6 Leak Protection, 4 MB Socket Buffers, Multi-Core RPS/XPS, and 1350 MTU & MSS Clamping) without forcibly injecting domain bypass lists.
  - **`gaming` (Low-Latency Gaming & VoIP)**: Sets `15s` NAT keepalive, `50%` Autopilot max load cap, `1350` MTU, and RPS/XPS.
  - **`p2p` (High-Connection P2P & Seeding)**: Expands `nf_conntrack_max`, lowers stale UDP peer timeout to `15s`, and locks Cabin Seal + IPv6 block.
  - **`privacy` (Maximum Privacy & Lockdown)**: Enforces Cabin Seal, IPv6 block, and Encrypted Tunnel DNS (accepting Provider DNS, Router RAM DNS Shield `DNS_SHIELD_MODE`, or any custom privacy DNS such as Quad9®, AdGuard®, Cloudflare® Security, Mullvad®, NextDNS®, or Control D™).
- **Input Border Key (`🟢 Recommended`, `🟡 Custom Value`, `🔵 Unsaved`) & CLI `[=]` / `[*]`**: Settings applied by official Workload Profiles and Flight Wizards (`KEEPALIVE` `15s`/`25s`, `LOAD_THRESHOLD` `50%`/`80%`, `MAX_LOSS_PCT` `15%`/`40%`, `MAX_RTT_MS` `250ms`/`450ms`, and all 5 `FLIGHT_PRESET` modes) display as **🟢 Recommended** in the Web Cockpit and **`[=]`** in CLI menus.

### Automated VPN Port Forwarding (Proton VPN® NAT-PMP & PIA® REST API)
Lease an incoming public port from your VPN provider and forward it to a PC, NAS, or router service without exposing your home IP. The lease renews automatically and refreshes when you switch servers.
- **Proton VPN® (`NAT-PMP`, RFC 6886)**: Uses `natpmpc` against the VPN tunnel gateway (`10.2.0.1:5351` or detected interface gateway) to lease UDP and TCP ports on a 60-second TTL, renewed every 45 seconds in the background (`wgopilot pf on|off|status|refresh`).
- **Private Internet Access® (`PIA®` HTTPS REST API `:19999`)**: Authenticates over HTTPS `:19999` (`/getSignature` and `/bindPort`) using your Hardware Vault credentials (**PIA® Account Login (`username:password`)** with automatic API auth & `/tmp/pia_pf_sig.cache` signature renewal) and creates dynamic firewall DNAT rules to your target LAN IP.
---

## 5. Streaming & Banking Without VPN Blocks (`#/split-tunnel`)

Send specific TVs, apps, banking domains, or Guest Wi-Fi networks out your normal ISP connection while keeping everything else encrypted. You can also pause a device or set a daily bedtime curfew.

Some streaming services (Netflix, Disney+, Prime Video, regional sports) and banks block commercial VPN IPs. 🔀 **`Split-Tunneling` (`#/split-tunnel`)** solves this without turning off your VPN:
- **1-Click `dnsmasq-full` Installer & Kernel Mismatch Diagnostics**: Automatically detects whether router `dnsmasq -v` supports `nftset` and provides a 1-click `📦 Install dnsmasq-full Now` button; captures package manager stderr to diagnose kernel `vermagic` mismatches versus storage or network errors.
- **LAN Subnet Migration Drift Detection & Auto-Fix**: Running a drift check (`wgopilot drift` or the Cockpit Drift Banner) automatically detects when you change your router's LAN IP subnet in LuCI (leaving device policies or port forwards pointing to an outdated subnet) and offers a 1-click Auto-Fix button to migrate all device IPs cleanly.
- **1-Click Streaming & Banking Domain Templates**: Expand **1-Click Category Domain Templates** (or run `wgopilot bypass add <domain>`) to route Streaming CDNs, Banking, or Cloud/AI domains directly out WAN.
- **4-Policy LAN Device & Inbound Peer Split-Tunneling (Smart TVs, Gaming, Travel Peers, Quarantine)**: Under **Local LAN Clients** (or via `wgopilot split`), assign any connected LAN device (or any active **Inbound Server (`wgserver`) travel peer**) to one of 4 discrete policies (and inspect live per-peer flows in the **Live Traffic Inspector**):
  - **🛡️ VPN Encrypted (`vpn`)**: Default full-tunnel encryption through your active WireGuard® or OpenVPN® connection.
  - **🌐 Direct WAN Bypass (`wan` / `/etc/wgopilot_devices.conf`)**: Routes streaming boxes, gaming consoles, or work laptops directly out native ISP WAN via Linux Table 100 with DNS DNAT protection.
  - **🔒 VPN-Only Strict (`vpn_only` / `/etc/wgopilot_devices_strict.conf`)**: Device traffic is locked strictly to the VPN (including per-device IPv6 MAC-drop enforcement); if the tunnel drops, device traffic is immediately blocked to prevent leaks even if global Cabin Seal is disarmed.
  - **⏸️ Internet Paused (`block` / `/etc/wgopilot_devices_blocked.conf`)**: Instantly blocks all IPv4 and IPv6 MAC-matched traffic for the device across both VPN and native WAN (parental controls or smart device quarantine), plus **🌙 Scheduled Bedtime Pause** (`DEVICE_BEDTIME_SCHEDULE` / `DEVICE_BEDTIME_IPS`, `#/split-tunnel` or CLI `5 -> 1 -> B`) for automated daily curfews.
  - All 4 device policies are fully persisted across `sysupgrade`, backups, and Travel Capsules.
- **Guest Wi-Fi / IoT VLAN Bypass**: Route an entire Guest Wi-Fi SSID directly out WAN.
---

## 6. Remote Router Access While Strict Cabin Seal (Kill Switch) Is Active

Stay able to reach your router from away even if the outbound VPN drops under Strict Cabin Seal, using either **Tailscale® / ZeroTier®** or the built-in **Inbound Server** (`wgserver` + OpenVPN®).

When **Strict Cabin Seal (Kill Switch)** is armed and your outbound VPN tunnel drops or is turned off, WGOPilot™ blocks primary `lan -> wan` forwarding to prevent leaks (sealing the primary `lan -> wan` forwarding zone by default, while leaving custom Guest/IoT firewall zones independent unless explicitly routed through the VPN zone). You can still securely reach and manage your router from anywhere in the world using either of two built-in methods:

1. **Option 1: Tailscale® (`tailscale0`) or ZeroTier® (`zt+`) + Remote Management Guard *(Recommended if behind ISP CGNAT / Double-NAT or not running `wgserver`)*:**
   - Install Tailscale® or ZeroTier® on your OpenWrt® router and enable **Remote Management Guard** on 🛩️ `Inbound Server (Hangar)` (`#/server-mode`).
   - WGOPilot™ automatically exempts `tailscale0` (routing table `52` and CGNAT range `100.64.0.0/10`) and `zt+` from outbound VPN routing transitions and Strict Cabin Seal lockdowns, requiring **zero open WAN ports** and working behind Starlink®, 5G Home Internet, or apartment/hotel Double-NAT.
2. **Option 2: Self-Hosted Dual-Protocol Inbound Server (`wgserver` + `ovpn_server`) + Away Mode + Dual-Stack DDNS:**
   - Enable 🛩️ `Inbound Server (Hangar)` (`wgserver`, `10.10.10.1/24` on UDP `:51821` with Away Mode `:443` fallback, plus optional OpenVPN® Travel Server `TCP :443` / `UDP :1194` for UDP-blocked hotel/airline Wi-Fi) and scan a peer QR code onto your phone or laptop.
   - Traffic inside `wgserver` (`10.10.10.1/24`) is permanently exempted from outbound Kill Switch lockdowns, allowing you to open `http://10.10.10.1/wgopilot/` or SSH into your router even if the outbound commercial VPN is disconnected (protected by **Active Travel Session Self-Lockout Guard** and 7-provider dual-stack DDNS).

3. **Away Mode (`Remote Management Guard`) Confirmation Guard & 5 Footgun Safety Interlocks:**
   - **Away Mode Proceed/Cancel Guard**: Whenever Away Mode (`REMOTE_GUARD_ENABLED=1`) is armed, any Web Cockpit or CLI action that could disrupt your active VPN or remote management session, such as disconnecting or switching outbound VPN, toggling Cabin Seal (Kill Switch), restarting the network stack, changing MTU/ports/interfaces, stopping `wgserver`, or restoring a backup, prompts you with a mandatory **Proceed / Cancel** confirmation guard.
   - **5 Footgun Confirmation Guards**: Built-in safety interlocks protect against:
     1. Deleting an active or armed standby `.conf` profile.
     2. Restoring a configuration backup or snapshot over an active VPN tunnel.
     3. Disabling Cabin Seal (Kill Switch) while the VPN tunnel is up and active.
     4. Applying extreme MTU values outside the safe envelope (< 1280 or > 1500).
     5. Setting a custom WireGuard® interface name that collides with reserved OpenWrt® system interfaces (`lan`, `wan`, `br-lan`, `wgserver`).

> [!CAUTION]
> **Never Expose Raw SSH (`:22`) or Web UI (`:80` / `:443`) Directly to the Public WAN**
> Opening raw SSH or HTTP/HTTPS management ports directly on your public ISP WAN IP exposes your router to automated credential-stuffing botnets and CVE scanners. Always access the Web Cockpit and SSH over an encrypted overlay (**Tailscale®** / **ZeroTier®**) or your private **`wgserver`** WireGuard® tunnel.
---

## 7. Travel Routers: Hotel Captive Portals, USB Tethering &amp; OpenVPN® Stealth TCP `:443`

Handle hotel splash logins, phone USB tethering, and Wi-Fi networks that block UDP. When WireGuard® UDP is blocked, WGOPilot™ switches to OpenVPN® Stealth TCP `:443` and probes UDP every 30 minutes to switch back.

When traveling with a portable or embedded router on hotel, cafe, campus, airport, or airline Wi-Fi:
1. **🏨 Captive Portal Login Assistant (5-Min Assist)**:
   - If the hotel or airport requires a browser login splash page while your Strict Kill Switch is on, click **🏨 Captive Portal Assist** right on 🎛️ `Cockpit` (`#/cockpit`) or ⚙️ `Settings` (`#/settings`).
   - WGOPilot™ temporarily pauses the VPN and unseals the Cabin Seal (Kill Switch) for 5 minutes with a background countdown timer, detects the login portal URL, and opens the splash page. When done, it automatically re-seals the tunnel (or click **🔒 Re-Seal VPN Now** anytime).
2. **📱 Upstream WAN Uplink / Phone USB Tethering &amp; Hotspot Selector**:
   - In `#/settings` (Section 2: Network &amp; Interfaces), switch your router's primary upstream connection in 1 click to a USB-tethered phone (`usb0` / `rndis0`), cellular modem (`wwan0`), or travel Wi-Fi client repeater (`wwan` / `sta0`).
   - Click **🔍 Scan** to auto-detect and populate all active upstream network interfaces on your router.
3. **📉 Smart Packet-Loss, Latency RTT Failover & Mode-Aware Standby**:
   - **Mode-Aware Warm Standby Selector (`STANDBY_GATE`)**:
     - *Auto-Follow (Default, Recommended)*: Automatically follows the closest alternate regional city pool domain (in *Provider Pool* mode) or benchmarks the 2nd-fastest standalone individual server (in *Fastest Server* mode).
     - *Provider Pool Mode (`GATE_SELECT=pool`)*: Allows pinning one of the Top 5 closest alternate regional city pool domains (e.g., `atlanta.us.wg.nordhold.net`).
     - *Fastest Server Mode (`GATE_SELECT=server`)*: Allows pinning a specific standalone individual server from the city's separate server cluster (in the active city or alternate top cities).
     - *Static Config Mode (`PROVIDER=custom`)*: Allows pinning a specific uploaded backup `.conf` profile from `/etc/wgopilot/wg_config/custom/outbound_vpn/` (`conf:<filename>.conf`).
     - *Unpinning (`STANDBY_GATE=""`)*: Clears any pinned gate, immediately re-arms Auto-Follow standby in the background (with a fast 5-second non-blocking timeout so RPC/UI never hangs), and restores `STANDBY_MODE="auto"`.
   - **Smart Packet-Loss &amp; Throttling Failover**: Configure **Smart Packet-Loss &amp; Throttling Thresholds** (`MAX_LOSS_PCT`, default `40%`, and `MAX_RTT_MS`, default `450 ms`; `15%` / `250 ms` in the Streaming preset). Autopilot verifies packet-loss failures with an **independent dual-ASN ICMP probe (`8.8.8.8` / `9.9.9.9`)** and **2-strike confirmation (5s retry)** so transient 2–4s ICMP blips never cause false failovers; when in **Provider Pool** mode, it performs a **Same-City Provider Pool Refresh** (~2–3s) for a fresh backend IP in your chosen city before jumping to a Standby city. Autopilot also runs a **15-minute Router System Health Monitor** (automatically restarting stopped `rpcd`, `uhttpd`, or `dnsmasq` daemons and alerting on `/overlay` or `/tmp` storage `>= 90%`).
   - **Custom `.conf` Dual-Unreachable Safety Net &amp; Continuous Auto-Retry**: When using uploaded `.conf` files (`PROVIDER=custom`) with a pinned standby `.conf`, Autopilot monitors the tunnel every 5 minutes (`--silent`). If the active `.conf` fails handshake, Autopilot automatically fails over to the standby `.conf`. If *both* Primary and Standby profiles are unreachable, Autopilot keeps Cabin Seal locked (`STRICT` mode blocks leaks), keeps the interface up to **continue retrying automatically every 5 minutes**, logs `CONF_DUAL_DOWN` to `/tmp/vpn_autopilot.log` and syslog, and dispatches rate-limited alerts. As soon as either profile recovers, Autopilot automatically restores the tunnel, clears the outage state, logs `CONF_RESTORED`, and sends a **VPN Tunnel Restored** recovery notification.
   - **Consolidated Single Canonical Homes**: Configure **Autopilot & Warm Standby** (`Autopilot Check Schedule`, clickable **Last Autopilot Event** log viewer) in its canonical home on **Maintenance Hangar (`#/maintenance`)** or via the in-place **`🛠️ Configure Autopilot & Standby`** button on **Settings & Tuning (`#/settings`)**.
4. **🥷 1-Click AmneziaWG Anti-DPI Packet Framing Presets**:
   - In `#/settings` (Section 4: Stealth &amp; Censorship), apply anti-DPI packet junk parameters and header obfuscation across your WireGuard® profiles in 1 click: `Off`, `Light Mobile Framing (Jc=3)`, `Balanced Anti-DPI Packet Cloak (Jc=5, S1/S2)`, or `Maximum Deep-Packet Inspection Cloak (Jc=8, Full Header Cloak)`.
5. **Bypassing Blocked UDP with OpenVPN® Stealth TCP `:443` (📁 `#/configs` or `wgopilot ovpn`)**:
   - Some strict hotel or corporate networks block all UDP traffic (preventing WireGuard® handshakes).
   - Open 📁 `Config Files (.conf / .ovpn)` (`#/configs`) (or run `wgopilot ovpn install` and `wgopilot ovpn tcp`), upload a `.ovpn` profile, and connect over **Stealth TCP `:443`**.
   - **Autopilot Auto-Failover, 30-Minute UDP Failback & Reboot Persistence**: Enable **Autopilot Stealth TCP `:443` Fallback** so your router automatically switches to OpenVPN® over HTTPS port `:443` whenever WireGuard® UDP is blocked and probes primary WireGuard® UDP every 30 minutes to switch back once UDP recovers. If the router reboots while Stealth `:443` fallback is active, `init_wgopilot.sh` automatically restores your active Stealth `:443` session on boot (falling back safely to WireGuard® if OpenVPN® boot restore fails).
   - **Safe WireGuard® ↔ OpenVPN® Cross-Switching**: When switching between WireGuard® and OpenVPN®, WGOPilot™ pre-validates your `.ovpn` profile and Hardware Vault credentials *before* disconnecting an active tunnel, while keeping Cabin Seal (Kill Switch) and DNS leak protection sealed throughout the transition so traffic never leaks in between.
---

## 8. Enhanced Security, Privacy & Continuity Controls

- **Dual-Key Hardware + Portable Shadow Vault & Cross-Model Restore**: Primary Vault secrets (`/etc/wgopilot/vault/*.enc`) are encrypted with a hardware-bound key derived from your router's MAC address, CPU ID, and local salt, while shadow backups (`/etc/wgopilot/vault/.backup/*.enc`) use a portable backup key so snapshots and Travel Capsules work across different routers. On backup restore, Travel Capsule recovery, or post-upgrade first boot, `wgopilot vault --rebind-all` automatically re-encrypts all secrets to the host router, while preserving the target router's native physical network and DHCP interfaces across different router models.
- **Transition-WAN IPv6 Guard (DS-Lite / MAP-E / 464XLAT)**: If your ISP uses an IPv6 transition WAN link (`dslite`, `map`, `464xlat`, or `lw4o6`), WGOPilot™ keeps essential carrier encapsulation, NAT64 prefixes, active VPN endpoint IPv6, DHCPv6, and ICMPv6 Neighbor Discovery working while blocking all other IPv6 egress so nothing leaks.
- **Cover Mode Idle Auto-Lock**: When the Web Cockpit Cover Mode idle auto-lock timer expires, it re-engages the cover screen and ends the authenticated Web Cockpit session (`ubus.logout()`), requiring you to sign in again to resume access.
- **Duress & Travel Capsule Passphrase Separation**: When configuring Duress alongside a Travel Capsule, the Capsule passphrase must be explicitly set and must be different from the Duress passphrase.

Detailed documentation, configuration steps, and operational safety guidance for enhanced privacy and continuity controls are built directly into the authenticated Web Cockpit (**❓ Help & Knowledge Base** and **⚙️ Settings → Section 4**) and interactive CLI (enter `--pilot` at the Cover Mode prompt to unlock the Pilot menu; key CLI flags include `--cold-boot-guard` and `--clear-browser-cache`) on your router.
---

## 9. Pre-Support Self-Analyzer, Support Flight Recorder, Rich Alerts & Updates

Run a 12-point health check, configure optional push or email alerts, and install updates without losing settings across OpenWrt® upgrades.

- **🩺 Pre-Support 12-Point System Self-Analyzer & Support Flight Recorder (`#/diagnostics` / `wgopilot doctor`)**:
  - **Unified 12-Point Self-Analyzer with Stability Counters**: Features live stability telemetry counters (`Tunnel Drops`, `Handshake Timeouts`, `DNS Errors`), 100% in-place Card Popup / Auto-Fix button coverage, and drift detection for LAN Subnet Migration and Missing Interfaces.
  - **Small-Flash, Low-RAM & Pre-Compressed `.gz` Web Assets**: Country cities cache in `/tmp/wgopilot_cache` is packed into a single `cities_by_cc.txt` file (~2.4 KB instead of 130 separate 4 KB `tmpfs` pages), inactive provider relay caches are automatically pruned (`-88%` `/tmp` RAM), and `bin/setup.sh` pre-compresses `.js`/`.css` assets to `.gz` siblings when `nginx` is active (deleting raw files only when `nginx` `gzip_static` + `--gzip-only` are both explicitly active) and removes `.gz` siblings under `uhttpd` to recover ~600 KB of `/overlay` flash.
  - **Immediate Self-Analyzer Report Generation + Root-Cause & Fix/Skip Explanations**: Running the **12-Point Self-Analyzer & Auto-Doctor** (`#/diagnostics` or `wgopilot doctor [--fix]`) immediately populates `/tmp/wgopilot_support_report.txt` (**Section 1A**) with all 12 check results, what was fixed, *why* Auto-Doctor fixed it (root-cause explanation + post-fix verification), and what was not fixed (including your recorded skip reason if you chose to skip a repair).
  - **One-Time Unlock Code (`WGO-XXXX-XXXX`) Is Only for Reproducible Issues**: Completing the 12-point Self-Analyzer generates a one-time unlock code (`WGO-XXXX-XXXX`) for the **Support Flight Recorder (Live Debug Trace)**. Unlocking and starting a live Debug Trace is **only useful for issues that can be recreated on demand** while recording; static configuration or connection issues are already captured immediately by the Self-Analyzer report (`/tmp/wgopilot_support_report.txt`).
  - **RAM-Only Live Backend Anomaly Sentinel (`/tmp/wgopilot_debug_backend.log`)**: While a live Debug Trace is active, a background sentinel runs strictly in `/tmp` (`tmpfs` RAM, zero flash wear) monitoring for lock contention, `rpcd`/`ucode`/`nftables`/OOM errors, Kill Switch/DNS gaps, and duplicate `ip rule` entries while you reproduce the issue. When debugging is turned off, it merges its findings into **Section 6B** of `/tmp/wgopilot_support_report.txt` and automatically deletes the temporary `/tmp/wgopilot_debug_backend.log` file.
  - **Diagnostic Report Retention & Auto-Cleanup (`REPORT_CLEANUP_DAYS`)**: Diagnostic reports, debug traces, and temporary test archives in `/tmp` (router RAM) are automatically pruned on a scheduled basis according to `REPORT_CLEANUP_DAYS` (default: `7d` retention). In addition, you can perform 1-click on-demand cleanup at any time via Web Cockpit (`#/diagnostics` ➔ 🧹 Clean Reports & Temp Files) or CLI (`wgopilot doctor` / Option `C`) to instantly free router memory.
- **5 Curated Avionics Color Themes**: Click the **🎨 Theme** button in the top navigation bar to switch between *Flight Deck Titanium*, *Deep Navy*, *Eucalyptus Pewter*, *Land Cruiser*, and *High-Contrast Daylight*, or customize individual colors in the **Custom Palette Builder**.
- **🔔 Rich Status Push & Email Alerts & 2-Tier Notification Architecture (`#/notifications`)**:
  - Customize your router's **Site Identity Badge (`🏷️ SITE_LABEL`)** in the top header (e.g., `Home-Gateway` or `Travel-Beryl`).
  - **Primary Admin Alerts & Multi-Admin Email (`To:`)**: Every administrator alert (`ntfy.sh`, Discord®, Telegram®, SMTPS Email, Custom JSON) includes your **Router Name (`SITE_LABEL` / hostname)**, live **Tunnel Status (`🟢 Connected` / `🔴 Disconnected`)**, and **Cabin Seal Status (`🛡️ STRICT` / `⚪ OFF`)**. Primary Admin SMTPS alerts support a **comma-separated list of recipient email addresses** (e.g., `admin1@domain.com, admin2@domain.com`) so multiple administrators co-managing a router all receive full operational and security alerts (including 15-minute `SYSTEM_HEALTH` daemon auto-restart and `/overlay` / `/tmp` `>= 90%` storage alerts with a 6h cooldown).
  - **Auto-Healed Server `PublicKey` Sync (`PUBKEY_STALE`)**: If a saved `.conf` server rotates its WireGuard® `PublicKey`, WGOPilot™ automatically queries the provider catalog to pull the updated `PublicKey` and sends a notification reporting whether the automatic key update succeeded or needs manual attention.
  - **Away Mode & WAN Posture Alerts (`REMOTE_GUARD` — `🛫 [<Router>] [AWAY MODE] Remote Guard`)**: Triggers when **Remote Guard (Away Mode)** detects that your router's external WAN IP address has changed (automatically updating Inbound Server client `.conf` endpoints and syncing Dynamic DNS if enabled), when WAN NAT posture changes (e.g., to Double-NAT or CGNAT, engaging Tailscale®/ZeroTier® mesh backup), or when `wgserver` is auto-healed.
  - **Optional Inbound Server User / Peer Broadcast (`👥 Server-User Broadcast`)**: Available across all 5 delivery channels (**`ntfy.sh`**, **Discord® Webhook**, **Telegram® Group**, **Comma-Separated Email List**, and **Generic Webhook**) in `#/notifications` (`Push & Email Alerts`) and CLI `wgopilot` ➔ `9` ➔ `4` ➔ `P`. Sends clean, plain-language alerts to family, travelers, or employees connecting into `wgserver` **only** on 4 events:
    1. `REMOTE_GUARD` (External WAN IP changed or ISP CGNAT/Double-NAT detected)
    2. `WAN_OUTAGE` (Router ISP internet restored after an outage)
    3. `SERVER_STATUS` (Inbound VPN server started/restored or paused for maintenance)
    4. `PEER_TEST` (Test broadcast)
  - **Server-User Dead-Man's Switch Heartbeat (`PEER_DEADMAN_URL`)**: Configure a dedicated external cloud heartbeat URL (Healthchecks.io, Uptime Kuma, Cronitor) tied to your Server Users' notification group or email list so if the router completely loses ISP internet or power, the external service alerts your Server Users from the cloud.
  - **Complete 26-Event Notification Reference & Direct Alert Help Links**: Every push, email, and webhook alert automatically includes a direct *"What does this mean?"* help link pointing to its exact entry in the [Notification Reference Guide](./NOTIFICATIONS.md) (automatically omitted when Cover Mode `DISCREET_MODE=1` is active for discreet privacy).
- **1-Click Update, User Advisories & Rollback Self-Healing (🛠️)**: Click **Update Now** in the Web Cockpit banner, press `U` in the CLI menu (`F` to auto-fix & retry if an update rolled back), or run `wgopilot update [--fix]` to upgrade in-place while preserving 100% of your VPN configs, Hardware Vault keys, and Split-Tunnel rules. Daily at `04:15` via cron (or on-demand via `wgopilot update --fetch-advisories`), WGOPilot™ checks `popeye-d-sailor.github.io/catalog/advisories.json` for read-only **User Advisories** (`low`, `medium`, `high`, or `critical`), showing a dismissible banner in the Web Cockpit (`dismissAdvisory` RPC) and a notice in the 42-column CLI (`[D]` dismiss). Advisories are automatically hidden when Discreet Mode is active and can be opted out anytime in **⚙️ Settings** (`ADVISORIES_ENABLED=0`).
- **Automatic Crash & Power-Loss Recovery (`wgopilot --recover`)**: If router power is abruptly cut during configuration writes, the boot service and Repair Wizard automatically restore damaged configurations from verified shadow copies (`.shadow_good`), clear stale lockfiles older than 180 seconds, audit write-ahead journals (`.tx_journal`), and verify Hardware Vault backups.
- **Staged Backup Restore Safety (`pre_restore_network.bak`)**: Restoring a configuration snapshot (`#/backup`) validates archive integrity in memory before unpacking, stages network configuration, and automatically preserves a pre-restore network rollback point (`/etc/config/pre_restore_network.bak`) to prevent router lockouts if restored network settings encounter issues.
- **OpenWrt® Firmware Upgrades (`owut` / `auc` / `sysupgrade`) & 1-Command Self-Healing**:
  - **Automatic Survival**: WGOPilot™ automatically registers its scripts, Web Cockpit, LuCI menu tab, and Hardware Vault in `/etc/sysupgrade.conf` and installs a first-boot self-healing hook (`/etc/uci-defaults/99-wgopilot-restore`).
  - **Manual 1-Command Restore & Clean Uninstall**: If a manual package upgrade (`apk upgrade` / `opkg upgrade`) ever overwrites a LuCI file, run `wgopilot self-heal`. To cleanly remove WGOPilot™ and restore stock router networking, run `wgopilot --uninstall` (or `bin/uninstall.sh -y` for non-interactive removal).
---

## 10. Frequently Asked Questions (Why WGOPilot™ Works This Way)

- **1. Why do network settings use a "Save" button (with an Unsaved Changes prompt) instead of auto-saving on every keystroke?**
  Unlike a plain-text note, changing VPN protocol, DNS, MTU, or Firewall rules reloads OpenWrt® network and firewall daemons (`netifd`, `fw4`, `dnsmasq`) and can briefly reset active connections. Applying changes only when you click **Save** (while guarding against accidental navigation with the **Unsaved Changes Modal**) ensures your router never drops connections while you are still typing.
- **2. Why does Select Destination (`#/servers`) use searchable Country/City cards instead of a 3D or vector World Map?**
  Interactive map tile libraries consume hundreds of kilobytes of scarce router `/overlay` flash storage (many OpenWrt® routers have only `8–16 MB` free) and slow down mobile browsers. Searchable Country/City cards with multi-select Region filters, 3-letter Airport Codes, and live latency (`ms`) badges load in milliseconds and preserve flash memory.
- **3. Why is the Speedometer (`#/speedtest`) run on-demand instead of on an automated hourly schedule?**
  Full download/upload throughput benchmarks transfer tens or hundreds of megabytes of data per run, which would consume ISP data caps, trigger VPN provider rate limits, and cause lag spikes during video calls or gaming. For continuous 24/7 health monitoring, **Autopilot** uses featherweight `ping` latency and handshake probes that consume virtually zero bandwidth.
- **4. Why does the Web Cockpit require logging into OpenWrt® even just to view tunnel status?**
  Even read-only status telemetry displays your public WAN/VPN IP, connected LAN device MAC/IP addresses, and split-tunneling policies. Requiring standard OpenWrt® `rpcd` session authentication guarantees that guests or untrusted IoT devices on your Wi-Fi cannot inspect your network topology.
- **5. Why are Inbound Server peers (`#/server-mode`) and Outbound VPN profiles (`.conf` & `.ovpn` in `#/configs`) exported with keys one file at a time instead of a "Download All Unencrypted Profiles" bundle?**
  Phones and tablets enroll in the Inbound Server directly by scanning their on-screen **QR code** without needing a file download at all. When exporting desktop/laptop profiles with restored plaintext keys (whether Inbound Server `.conf` peers or Outbound WireGuard® (`.conf`) and OpenVPN® (`.ovpn`) profiles), exporting one file at a time prevents leaving a single unencrypted master archive of *all* your private keys and credentials sitting in a computer's `Downloads` folder (where a single compromised PC would expose every tunnel at once). For full router disaster recovery, use **Backup & Restore (`#/backup`)**, which keeps secrets protected inside `VAULT_MANAGED:<id>` Hardware Vault pointers.

---

## 11. Glossary of Terms (Definitions & Technical Reference)

Short definitions of terms used throughout **WGOPilot™**. Inside the Web Cockpit, click any underlined term to open its definition popup.

All of these terms are also clickable directly inside the Web Cockpit via **`.glossary-term` centered popups** and searchable A–Z inside **`#/help` (Knowledge Base)** or CLI **`? -> G`**:

| Term | Definition & Technical Description |
| :--- | :--- |
| **`AllowedIPs`** | Determines which IP subnets travel through a VPN tunnel (`0.0.0.0/0` sends all internet traffic through the VPN; `10.10.10.2/32` routes only that specific peer's tunnel IP). |
| **`AmneziaWG`** | Anti-DPI WireGuard® packet-framing extension (`Jc`, `Jmin`, `Jmax`, `S1`, `S2`, `H1`–`H4`) that pads and disguises handshake signatures on censored networks. |
| **`Autopilot`** | Background self-healing daemon (`helpers/autopilot.sh`) checking handshake freshness, packet loss (`MAX_LOSS_PCT`, default `40%`; `15%` Streaming) via independent dual-ASN ICMP probes (`8.8.8.8`/`9.9.9.9`) + 2-strike 5s confirmation, RTT (`MAX_RTT_MS`, default `450 ms`; `250 ms` Streaming), and Same-City Provider Pool Refresh every 5 minutes, probing WireGuard® UDP every 30m during Stealth TCP `:443` fallback, and running the 15m Router System Health Monitor (`SYSTEM_HEALTH`). |
| **`Cabin Seal`** | **Kill Switch (Traffic Lock)**. Enforces strict OpenWrt® `fw4`/`fw3` firewall locks (`REJECT`/`DROP` on primary `lan -> wan` + conntrack flush) so no unencrypted traffic leaks if the VPN drops. Seals the primary `lan -> wan` forwarding zone by default, leaving custom Guest/IoT firewall zones independent unless explicitly routed. |
| **`CGNAT`** | **Carrier-Grade NAT** (`100.64.0.0/10`). Multiple ISP customers (Starlink®, 5G/LTE, fiber) share one public IPv4, preventing inbound port forwards, solved by **Tailscale® / ZeroTier® Mesh**. |
| **`CIDR`** | Subnet notation (e.g., `/24` = 256 addresses on a typical home LAN like `192.168.1.0/24`; `/32` = one exact host IP). |
| **`Curve25519`** | High-speed elliptic-curve Diffie-Hellman cryptography used by WireGuard® for key exchange and peer identity verification. |
| **`DDNS`** | **7-Provider Dual-Stack Dynamic DNS** (`duckdns`, `noip`, `dynu`, `cloudflare`, `freedns`, `custom_url`, `openwrt_ddns`) bound to physical WAN `--interface` so a stable hostname always tracks your changing home IPv4/IPv6 WAN address. |
| **`Dead-Man's Switch`** | External cloud heartbeat monitor (`PEER_DEADMAN_URL` via Healthchecks.io, Uptime Kuma, or Cronitor) that alerts remote Server Users if your router loses power or ISP internet completely. |
| **`DoH (DNS-over-HTTPS)`** | Encrypts DNS lookups over HTTPS (`TCP :443` to `1.1.1.1`/`9.9.9.9`) so ISPs cannot inspect, throttle, or poison unencrypted UDP `:53` DNS queries. |
| **`Double-Hop`** | Routes traffic from clients dialing *into* your home `wgserver` back *out* through your router's commercial outbound VPN tunnel (`SERVER_DOUBLE_HOP=1`). |
| **`Double-NAT`** | Two routers in series (e.g., ISP modem/router in front of your OpenWrt® router). Hosting `wgserver` requires forwarding `UDP :51821` on the ISP modem (or enabling UPnP/NAT-PMP). |
| **`Gate Select`** | Selects **`pool`** (provider-managed load-balanced gateway domain with fixed session IP, Active Stream Guard, and Warm Standby; default for Streaming & Whole-Home) or a standalone **`server`** from the city cluster (`[B]` in CLI or `#/settings`). |
| **`Hardware Vault`** | AES-256-CBC + PBKDF2 secret store (`/etc/wgopilot/vault/`, `0600`) bound to your router's CPU + MAC + `.salt`, with portable shadow backups (`.backup/`) and `VAULT_MANAGED:<id>` pointers. |
| **`IATA Airport Code`** | 3-letter aviation code (`clt`, `atl`, `mia`, `lhr`, `fra`, `nrt`) used as instant destination shortcuts in `Select Destination`, `Ctrl+K` Spotlight, and `wgopilot <code >`. |
| **`Keepalive`** | `PersistentKeepalive` heartbeat (default `25s`) sent to keep NAT firewall mappings open when a peer sits behind cellular or home routers. |
| **`MSS Clamping`** | Automatically trims TCP Maximum Segment Size (`mtu_fix=1`) to fit inside the VPN tunnel's MTU so HTTPS websites never stall mid-load. |
| **`MTU (1420 / 1320)`** | Maximum Transmission Unit packet byte limit (`1420` standard WireGuard®, `1350` safe WGOPilot™ default, `1320` hardened for AmneziaWG, PPPoE, and cellular/satellite uplinks). |
| **`nftables / fw4`** | Modern Linux packet filter (`inet fw4`) used in OpenWrt® `22.03`–`25.12+` with `nftset` domain bypass sets (replacing legacy `fw3` `iptables` + `ipset` in `21.02`). |
| **`Remote Guard (Away Mode)`** | Anti-lockout protection (`REMOTE_GUARD_ENABLED=1`) that wraps disruptive actions in a **Proceed / Cancel** guard, auto-heals `wgserver`, syncs DDNS, and manages Tailscale®/ZeroTier® failover. |
| **`Stealth TCP :443`** | Runs **OpenVPN®** (`tun_ovpn`) over HTTPS port `TCP :443` to traverse hotel, airport, or corporate networks that block outbound UDP. |
| **`Table 100`** | Dedicated Linux policy-routing table (`ip rule lookup 100`) carrying your direct native ISP WAN gateway for Split-Tunnel bypassed devices, domains, and zero-leak router control-plane API calls. |
| **`UPnP / NAT-PMP`** | Automated local port-mapping protocol allowing WGOPilot™ to request an upstream port pinhole (`UDP :51821`) on an ISP gateway or acquire a VPN port-forward lease. |
| **`Wake-on-LAN (WoL)`** | Sends a Layer-2 Magic Packet from `Inbound Server (Hangar)` (`#/server-mode` or `6 -> W`) to power on a sleeping desktop/NAS over your LAN remotely. |
| **`Warm Standby`** | Pre-stages a secondary WireGuard® peer in kernel RAM (`wg_config/standby/`) so Autopilot or `[W]` can fail over in under 1 second without tearing down the interface. |

---

## 12. Troubleshooting Guide (Symptom → 1-Click Fix)

Quick mapping from common symptoms to the matching fix in the Web Cockpit or SSH CLI.

| Symptom | Likely Cause | 1-Click Fix (Web Cockpit & SSH CLI) |
| :--- | :--- | :--- |
| **Bank or streaming site says "VPN detected / blocked"** | Service blocks shared commercial VPN exit IPs | Open **`Split-Tunneling` (`#/split-tunnel`)** ➔ add your Smart TV/device or **1-Click Streaming/Banking Domain Preset** (or run **Flight Wizard `#1`: Keep Streaming TVs & Banking Working** / CLI `wgopilot bypass add <domain>`). |
| **Inbound Server unreachable behind ISP modem (`Double-NAT`)** | Upstream ISP modem/router blocks unsolicited inbound UDP `:51821` | Check the NAT badge on **`#/server-mode`**. Forward **UDP `51821`** on your ISP modem to your router's WAN IP (or enable UPnP/NAT-PMP in **Remote Management Guard**) until status shows **`Double-NAT Port Forward Verified`**. |
| **Inbound Server unreachable on Cellular / Starlink® (`CGNAT`)** | ISP shares one IPv4 among many users; port forwarding is impossible | On **`#/server-mode`** ➔ **Remote Management Guard**, install/enable **Tailscale®** or **ZeroTier®** Mesh Backup (CLI `6 -> 13 -> 4/5/6`) for zero-port-forward access under Cabin Seal. |
| **Web pages stall half-loaded or VPN speed feels slow** | Path MTU fragmentation (PPPoE/cellular) or congested gate/CPU bottleneck | Open **`Diagnostics & Recorder` (`#/diagnostics`)** (or **`Settings` popup**) and run **Auto-Probe MTU** (`wgopilot mtu auto` / CLI `7 -> 10`) and **ISP vs VPN Bottleneck** (`wgopilot bottleneck` / CLI `7 -> 9`). |
| **Hotel, airport, or office Wi-Fi never completes WireGuard® handshake** | Strict firewall blocks all outbound UDP traffic | Run **Flight Wizard `#6` (Connect Safely on Hotel & Public Wi-Fi)** or **`#7` (Bypass Blocked Hotel & Office Wi-Fi: OpenVPN® Stealth TCP `:443`)**, or switch to **Stealth TCP `:443` (OpenVPN®)** in `#/configs` (CLI `O -> 3` or `4 -> 6` / `4 -> 7`). |
| **Hotel Wi-Fi login splash page won't load** | Strict **Cabin Seal (Kill Switch)** blocks direct WAN captive portal redirects | Click **`🏨 5-Min Captive Portal Assist`** in `#/cockpit` (or press `J` in CLI Cockpit / `wgopilot --captive-portal start 5`) to unseal for 5 minutes, log in, and auto-re-seal. |
| **Firewall, DNS, or LuCI settings out of sync after firmware/package update** | UCI drift, missing symlinks, or stale `/tmp` locks | Click **🛠️ Auto-Heal & Restore** on the Cockpit Drift Banner, run **12-Point Auto-Doctor** in `#/diagnostics` (`wgopilot doctor --fix` / CLI `7 -> 1`), or run `wgopilot self-heal`. |

---

## Legal, Privacy & Trademark Notice

**Copyright (c) 2026 Popeye-D-Sailor.** Licensed under the **WGOPilot™ Dual Non-Commercial & Commercial License** — free for personal, non-commercial use; commercial use requires a separate license (see [`LICENSE.md`](../LICENSE.md)). **100% Local Zero-Telemetry Privacy:** WGOPilot™ executes entirely on your local router hardware, collects zero telemetry or analytics, and stores all credentials locally inside your router's AES-256 Hardware Vault without ever transmitting them off your router to **Popeye-D-Sailor** or any third party. **Non-Affiliation & Trademarks:** "WGOPilot™" and the WGOPilot Winged Shield & Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). LuCI is distributed under the Apache License 2.0. "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.
