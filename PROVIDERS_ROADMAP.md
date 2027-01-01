# WGOPilot™ Native VPN Provider Integration Roadmap

> **Every VPN Provider Already Works Today — 100% Free:**
> **WGOPilot™** supports **100% of WireGuard® and OpenVPN® providers for FREE** via Custom `.conf` and `.ovpn` import (`Config Files` / `#/configs`), complete with AES-256 Hardware Vault key protection (`VAULT_MANAGED:<id>`), Cabin Seal Kill Switch, Split-Tunneling (`table 100`), Warm Standby sub-second failover, and OpenVPN® Stealth TCP `:443`.
>
> This roadmap tracks **native 1-click API automation** (automated city/country pool discovery, server load ranking, and automated credential-based key provisioning).

---

## Currently Built-In Providers (`v1.0.0`)

- **Native 1-Click API Providers:** **NordVPN®**, **Surfshark®**, **Mullvad®**, and **Private Internet Access® (PIA®)** are **100% automated** for WireGuard® (zero `.conf` or `.ovpn` files required), while **Proton VPN®** uses a **hybrid model** (live country, city, and server-load browsing via Proton's public API + portal-downloaded `.conf` profiles for WireGuard®, and automated Vault credentials + `.ovpn` profiles for OpenVPN®).
- **Universal Custom Import (Free for All Providers):** **Custom WireGuard® (`.conf`)** & **Custom OpenVPN® (`.ovpn`)**

---

## The 3-Track Hybrid Sponsored Provider Model

Maintaining native API integrations across OpenWrt® `21.02`–`25.12` (with zero-dependency POSIX `/bin/sh` + BusyBox `ash` compatibility and hardware matrix verification) requires ongoing engineering whenever providers change API endpoints or authentication flows. To keep Custom `.conf`/`.ovpn` free forever while sustainably expanding native API support, new native provider integrations use a transparent **3-Track Hybrid Model**:

1. **Community Crowdfunding Pool**
   - Community members chip in (`$5–$25` or any preferred amount) toward a specific provider's integration pool.
   - Once the funding milestone is reached, the adapter is built, tested against live endpoints and OpenWrt® hardware profiles, and released in `main` for all users.
2. **Single-Sponsor Priority Fast-Track**
   - An individual user, homelab organization, commercial licensee, or VPN vendor sponsors a dedicated priority sprint for immediate implementation and end-to-end QA validation.
3. **Affiliate Self-Funding**
   - Providers with transparent, sustainable partner programs can self-fund initial development and ongoing API schema maintenance once community demand reaches critical mass.

---

## 2-File Drop-In Plug-In Architecture

WGOPilot™ separates provider logic cleanly from core routing, firewall, and UI engines using a **2-file drop-in plug-in architecture**:

1. **POSIX `/bin/sh` Provider Adapter (`helpers/providers/<id>.sh`)**
   - Implements the standard adapter contract (`get_countries`, `get_recommended`, `get_servers`, `get_server_by_id`, `get_server_load`, `get_default_dns`, `get_default_port`, plus optional `fetch_credentials` / `supports_tokens`).
   - Full specification: [`helpers/providers/README.md`](./helpers/providers/README.md).
2. **Declarative Cockpit Metadata (`web/js/catalogs.js`)**
   - Registers the provider in `PROVIDER_BRAND_CATALOG` and `BUILTIN_PROVIDER_CAPABILITIES` (supported protocols, pool/server capabilities, group labels, and notices), automatically surfacing it across the Web Cockpit, Flight Wizards, and Spotlight Search.

---

## Which Providers Can Be Automated? (Eligibility Guide)

Not every VPN provider allows a router to fetch server lists or register WireGuard® keys automatically without a desktop app or browser login. Before requesting or sponsoring a native integration, check how a provider fits the **3-Point Eligibility Rule**:

### 3-Point Eligibility Rule

To be automated inside **WGOPilot™**, a provider must offer:
1. **Standard WireGuard® or OpenVPN®** support (proprietary-only protocols cannot run inside standard OpenWrt® kernel/userspace tunnels).
2. **A reachable server list** (a machine-readable endpoint or catalog that the router can query directly).
3. **An API, token, or credential login flow without browser CAPTCHAs** (headless OpenWrt® routers cannot solve interactive web CAPTCHAs or browser-only 2FA walls).

### Automation / Hybrid Candidates (Eligible for Native Integration)

- **IVPN®** — Public server API + WireGuard® key API
- **AzireVPN®** — Public WireGuard® key API
- **AirVPN®** — Server list + WireGuard® / OpenVPN® generator API
- **Windscribe®** — Server list + hybrid portal `.conf` / `.ovpn`
- **TorGuard®** — Hybrid WireGuard® / OpenVPN®

### Tier-2 Custom Import Only (Cannot Be Automated Inside OpenWrt®)

- **ExpressVPN®** — Proprietary Lightway protocol; works today via **Tier 2 OpenVPN® `.ovpn` import** (`Config Files` / `#/configs`).
- **CyberGhost® / IPVanish® / proprietary-app-only VPNs** — No public WireGuard® key-registration API or browser CAPTCHA/2FA required; work today via **Tier 2 `.conf` / `.ovpn` import** (`Config Files` / `#/configs`).

---

## Native Provider Integration Queue

| Provider | Community Votes | Funding Track | Status |
| :--- | :---: | :--- | :--- |
| **IVPN®** | 0 | Community Crowdfunding Pool | Open for Votes |
| **AzireVPN®** | 0 | Community Crowdfunding Pool | Open for Votes |
| **AirVPN®** | 0 | Community Crowdfunding Pool | Open for Votes |
| **Windscribe®** | 0 | Community Crowdfunding Pool | Open for Votes (Hybrid Candidate) |
| **TorGuard®** | 0 | Community Crowdfunding Pool | Open for Votes (Hybrid Candidate) |
| **ExpressVPN®** | 0 | Tier-2 Custom Import Only | Works Today via `.ovpn` Import |
| **CyberGhost®** | 0 | Tier-2 Custom Import Only | Works Today via `.conf`/`.ovpn` Import |

---

## How to Vote, Request, or Sponsor a Provider

- **Request or Upvote a Provider:** Open a [New VPN Provider Request](https://github.com/Popeye-D-Sailor/wgopilot/issues/new?template=provider_request.yml) or upvote an existing request with a 👍 reaction.
- **GitHub Sponsors (0% fee):** [Sponsor `Popeye-D-Sailor` on GitHub](https://github.com/sponsors/Popeye-D-Sailor) — recurring or one-time support (mention a provider name in your note to direct funds to its integration pool).
- **Ko-fi (0% platform fee):** [Support via Ko-fi](https://popeye-d-sailor.github.io/go/kofi) — quick one-time tips or provider crowdfunding (include the provider name, e.g. `IVPN`, in your message).

---

## Trademark & Copyright Notices

Copyright (c) 2026 Popeye-D-Sailor. Dual-licensed, zero telemetry, and full third-party trademark attributions: see [`LICENSE.md`](./LICENSE.md).
