<p align="center"><img src="./web/img/wgopilot-crest.jpg" alt="WGOPilot™ Crest" width="110"></p>

<h1 align="center">⚖️ WGOPilot™ Non-Commercial & Commercial Dual License Agreement</h1>

<p align="center">
  <strong>WGOPilot™ — Flight Control for WireGuard® &amp; OpenVPN® on OpenWrt®</strong><br>
  Copyright &copy; 2026 <a href="https://github.com/Popeye-D-Sailor">Popeye-D-Sailor</a>. All rights reserved.
</p>

<p align="center">
  <a href="./README.md">🎛️ Main README</a> •
  <a href="./docs/USER_GUIDE.md">📚 User Guide</a> •
  <a href="./docs/ADMIN_GUIDE.md">🛡️ Admin Guide</a> •
  <a href="./docs/QUICK_REFERENCE.md">⚡ Quick Reference</a> •
  <a href="./docs/ARCHITECTURE.md">📡 Architecture</a> •
  <a href="./CHANGELOG.md">📝 Changelog</a>
</p>

---

> [!IMPORTANT]
> **License Summary (At a Glance)**
> - **Personal & Non-Commercial Home Use (`Free`)**: Free to download, install, use, and modify on personal routers owned or leased by you, provided all `WGOPilot™` and `Popeye-D-Sailor` copyright and attribution notices remain intact.
> - **Commercial, MSP & Fleet Use (`Commercial License Required`)**: Pre-installing or bundling on hardware sold/leased commercially, deploying as part of a paid IT/MSP service, or operating within a commercial business requires a separate written Commercial License Agreement from **Popeye-D-Sailor**.

This software, including all source code, shell scripts, `ucode` RPC modules, user interface designs, documentation, and brand assets (collectively, the **"Software"**), is licensed, not sold, under a **Dual-License** model:

---

## 1. Personal & Non-Commercial License Grant (Free)

Subject to the terms of this Agreement, the copyright holder (**"Licensor"**) grants individuals, hobbyists, and non-profit home users a **free, worldwide, royalty-free, non-exclusive, revocable license** to download, install, use, and modify the Software strictly for **personal, private, and non-commercial use** on devices owned or personally leased by the individual user, provided that:

1. **Attribution Preservation (`a`)**: All copyright notices, trademark attributions (`"WGOPilot™"`), and developer credits (`"Popeye-D-Sailor"`) remain intact in all copies and in the user interface; and
2. **No Commercial Resale or Bundling (`b`)**: You do not sell, rent, lease, sublicense, or charge any fee for the Software, or bundle the Software with any hardware or service sold for commercial gain.

---

## 2. Commercial, MSP & Fleet License Requirement

**ANY COMMERCIAL USE OF THE SOFTWARE IS STRICTLY PROHIBITED WITHOUT A SEPARATE, WRITTEN COMMERCIAL LICENSE AGREEMENT EXECUTED BY THE LICENSOR.**

**"Commercial Use"** includes, without limitation:

- **(a) Hardware / Router Bundling**: Pre-installing, flashing, bundling, or distributing the Software on routers, gateways, or hardware appliances offered for sale, lease, or commercial distribution (including online storefronts, Amazon, eBay, Etsy, or custom hardware builds);
- **(b) Managed Services & IT Consulting**: Installing, deploying, or maintaining the Software for clients or third parties as part of a paid IT service, Managed Service Provider (MSP) offering, or consulting engagement;
- **(c) Business & Enterprise Networks**: Deploying the Software within a for-profit business, corporate network, hospitality network, or ISP;
- **(d) White-Labeling & Derivative Commercial Products**: Removing or replacing the `"WGOPilot™"` branding or selling derivative works based on the Software.

To inquire about purchasing a Commercial License, contact the Licensor via:
- **[https://github.com/Popeye-D-Sailor](https://github.com/Popeye-D-Sailor)**

---

## 3. Trademark Attribution & Third-Party Disclaimers

- **"WGOPilot™"** and the WGOPilot Winged Shield & Jet Crest are trademarks of **Popeye-D-Sailor**.
- **"WireGuard®"** and the **"WireGuard®"** logo are registered trademarks of **Jason A. Donenfeld**.
- **"OpenVPN®"** is a registered trademark of **OpenVPN Inc.**
- **"OpenWrt®"** is a registered trademark of **Software in the Public Interest, Inc. (SPI)** (including its **LuCI** web interface framework, which is distributed under the Apache License 2.0).
- **"Tailscale®"** is a registered trademark of **Tailscale Inc.**
- **"ZeroTier®"** is a registered trademark of **ZeroTier, Inc.**
- **"GL.iNet®"** is a registered trademark of **GL Technologies**.
- **"Linksys®"** is a registered trademark of **Linksys Holdings, Inc.**
- All commercial VPN provider names (including **NordVPN®**, **ExpressVPN®**, **Surfshark®**, **Mullvad®**, **Proton VPN®**, **Private Internet Access®** / **PIA®**, **CyberGhost®**, **Windscribe®**, and **IPVanish®**), DNS services (**Cloudflare®**, **AdGuard®**, **NextDNS®**, **Quad9®**, **Control D™**, **OpenDNS**, and **Google Public DNS**), streaming and online service names (Netflix, Amazon Prime Video, Disney+, Google Gemini, Chase, Bank of America, Citibank), and notification platforms (`ntfy.sh™`, Discord®, Telegram®, Healthchecks.io, Uptime Kuma, Cronitor) are trademarks™ or registered® trademarks of their respective owners. Their mention in this Software is solely for nominative fair use to indicate user-configured compatibility and does not imply any partnership, affiliation, or endorsement.

> [!NOTE]
> **Independent Project & Non-Affiliation Statement**
> **WGOPilot™** is an independent software project and is **not affiliated with, endorsed by, sponsored by, or officially connected with** Jason A. Donenfeld, OpenVPN Inc., Software in the Public Interest, Inc. (SPI) (including its LuCI web interface framework), Tailscale Inc., ZeroTier, Inc., GL Technologies, Linksys Holdings, Inc., or any commercial VPN or DNS service provider.

---

## 4. Disclaimer of Warranty & Limitation of Liability

THE SOFTWARE IS PROVIDED **"AS IS"**, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE, AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHOR OR COPYRIGHT HOLDER BE LIABLE FOR ANY CLAIM, DAMAGES, DATA LOSS, NETWORK OUTAGE, OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT, OR OTHERWISE, ARISING FROM, OUT OF, OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

---

## 5. Responsible Use, Network Policy & Export Compliance

This Software is designed for legitimate network administration, privacy protection, and authorized remote access on hardware owned or lawfully administered by the user. Users are solely responsible for ensuring that their installation and use of the Software—including cryptographic tunnel routing, inbound VPN hosting, and DNS configuration—comply with all applicable local, national, and international laws, cryptographic import/export regulations, Internet Service Provider (ISP) terms of service, and third-party VPN or DNS provider subscriber agreements. The Licensor assumes no responsibility or liability for any misuse, unauthorized network access, or violation of third-party terms by any user.

---

## 6. Privacy & Zero-Telemetry Architecture

**WGOPilot™** executes **100% locally** on the user's OpenWrt® router hardware:

- **(a) Zero Telemetry**: The Software contains no analytics SDKs, tracking beacons, crash reporters, or background data collection mechanisms.
- **(b) Local Cryptographic Custody**: All WireGuard® `PrivateKey` and `PresharedKey` secrets (across both automated provider accounts and imported custom `.conf` profiles), OpenVPN® service credentials, API tokens, Tailscale® auth keys, and SMTP credentials are encrypted at rest inside the router's hardware-bound AES-256-CBC Hardware Vault (`/etc/wgopilot/vault/`, `0600`). Each on-disk `.conf` file uses a unique `VAULT_MANAGED:<id>` pointer backed by an automatic self-healing shadow backup (`/etc/wgopilot/vault/.backup/`) with SHA-256 verification so multiple `.conf` files across different providers or work locations never collide or lose keys. All `.conf`/`.ovpn` profiles, vault entries, and backup snapshots remain strictly on local router storage (`0600`/`0700`) and are never transmitted off your router to **Popeye-D-Sailor** or any third party. Decrypted secret keys are only re-inserted into a `.conf` file when the user explicitly triggers a standalone profile export (`📥 Export .conf (Restore Keys)`) for use outside WGOPilot™.
- **(c) User-Controlled Outbound Connections**: Network requests initiated by the Software occur solely to endpoints explicitly selected or configured by the user (such as chosen VPN provider APIs, DNS resolvers, Dead-Man's Switch webhook URLs, or GitHub release checks when requested).
