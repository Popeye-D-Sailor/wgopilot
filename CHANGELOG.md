# Changelog

All notable changes to **WGOPilot™** are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [1.0.0] — Initial Public Release

### Added

#### Core VPN Engines & Routing
- **Dual-Protocol Outbound Architecture:** Native in-kernel **WireGuard®** (`wgopilot`) as the high-speed default, paired with on-demand **OpenVPN®** (`tun_ovpn`) supporting UDP and **Stealth TCP `:443`** for restrictive hotel, corporate, or cellular networks.
- **Two-Way Stealth Failback:** Automatic failover from blocked WireGuard® UDP to OpenVPN® Stealth TCP `:443`, plus a 30-minute background WireGuard® UDP probe that automatically restores WireGuard® once UDP connectivity returns.
- **Multi-Provider & Custom Config Support:** Automated API server pickers, airport-code destination aliases, City Pool rotation, and full drag-and-drop / CLI import for `.conf` (WireGuard®) and `.ovpn` (OpenVPN®) profiles.
- **Policy-Based Split-Tunneling (`table 100`):** Route individual LAN devices (with DHCP lease awareness, Bedtime Pause, and Live Connection Inspector), domains (`dnsmasq` `nftset`/`ipset` + 1-click streaming/banking presets), or entire Wi-Fi SSIDs / network interfaces directly via WAN or strictly through the tunnel.
- **Inbound VPN Travel Server (4-Door Hangar):** Host your own WireGuard® and OpenVPN® remote-access server on your home OpenWrt® router with scannable QR codes, Guest LAN Isolation, fail-closed Double-Hop outbound routing, and Remote Management Guard.

#### Zero-Leak Firewall & ISP Compatibility
- **Unified `fw4` (`nftables`) & `fw3` (`iptables`) Support:** Full compatibility across **OpenWrt® `21.02`, `22.03`, `23.05`, `24.10`, and `25.12+`** (both `opkg` and `apk` package managers).
- **Strict Kill Switch (Cabin Seal) & DNS Hijack:** Blocks unencrypted `lan -> wan` leaks on disconnect, flushes stale conntrack flows, forces LAN DNS through encrypted tunnel resolvers, and blocks rogue DoT (`TCP/853`).
- **DS-Lite / MAP-E / 464XLAT / `lw4o6` ISP Support:** Preserves transition-WAN IPv6 encapsulation (`wgopilot_v6_out_guard`) while blocking unencrypted IPv6 leaks, plus per-device IPv6 MAC-drop rules for `vpn_only` and `block` devices.
- **Automated Diagnostics & Leak Audit:** 12-point Self-Analyzer (`wgopilot doctor [--fix]`), 5-Vector Security & Leak Audit, Auto-MTU Path Prober, DNS Resolver Speed Race, Workload Optimizer, and zero-exposure Flight Health Card (`wgopilot card`).

#### Self-Healing Watchdog & Alerts
- **Autopilot Watchdog & `< 1s` Warm Standby:** Continuous tunnel handshake, server load, packet-loss (`40%` default), and latency (`450ms` default) monitoring with instant Warm Standby failover and Time-of-Day Flight Schedules.
- **15-Minute Router System Health Watchdog:** Monitors core router daemons (`rpcd`, `uhttpd`, `dnsmasq`) with automatic restart on crash and alerts when `/overlay` or `/tmp` reaches `>= 90%` capacity (`SYSTEM_HEALTH` alerts, 6-hour cooldown).
- **Multi-Channel Push & Email Notifications (100% Opt-In):** Disabled by default—**nothing is ever sent off your router unless you explicitly enable notifications and configure your own destination.** Supports `ntfy.sh™`, Discord®, Telegram®, generic webhooks, and WAN-bypassed SMTPS email (`msmtp`), plus optional Deadman's Switch and Heartbeat digests.
- **User Advisories Engine (Opt-Out Ready):** Daily cron (`04:15`) and on-demand (`wgopilot update --fetch-advisories`) checks against `popeye-d-sailor.github.io/catalog/advisories.json` display `low`/`medium`/`high`/`critical` service notices as a Web Cockpit banner (`dismissAdvisory` RPC) and 42-column CLI notice (`[D]` dismiss); automatically hidden in Discreet Mode and controllable via `ADVISORIES_ENABLED=0`.

#### Security, Privacy & Travel Resilience
- **100% Local-First Zero Telemetry:** Runs entirely on your router with zero cloud dependencies, tracking beacons, or external analytics.
- **Hardware-Bound Credential Vault (`/etc/wgopilot/vault/`):** Encrypts WireGuard® keys, OpenVPN® credentials, and provider API tokens at rest (PBKDF2-SHA256 `20,000` iterations + AES-256-CBC, `0600`; encrypted `.tar.gz.enc` backup archives use `100,000` iterations) with SHA-256 shadow backups and atomic `0600` RPCD env-file delivery (zero secrets in `/proc/<pid>/cmdline`).
- **Travel & Privacy Standby Suite:** Dedicated Secondary Privacy Password, Cover / Discreet Mode, Cold-Boot Power-Loss Guard, AmneziaWG anti-DPI framing, and encrypted Travel Capsule backups (`.tar.gz.enc`).

#### Interfaces & Lifecycle
- **Responsive Web Cockpit (`/wgopilot/` & LuCI Menu):** Vanilla ES-module SPA verified across Chrome, Microsoft Edge, Firefox (Gecko), and Safari/iOS (WebKit) on Desktop, Tablet, and Phone viewports, with 1-click Flight Wizards, contextual Help (`? Help`), and `⋮ Related Cards` drawers.
- **42-Column Mobile-Safe SSH CLI (`wgopilot`):** Designed for narrow phone terminals (Termux, Termius) and desktop terminals alike, with TTY-gated high-contrast ANSI styling (`NO_COLOR=1` and `TERM=dumb` safe) and 38 built-in contextual help sheets.
- **Safe Install & Zero-Residue Uninstall:** Pre-flight storage checks (including 16 MB flash guard), atomic backup/rollback (`pre_restore_network.bak`), and complete removal via `wgopilot --uninstall` or `bin/uninstall.sh -y`.

---

## Legal, Privacy & Trademark Notice

Copyright (c) 2026 Popeye-D-Sailor. Dual-licensed, zero telemetry, and full third-party trademark attributions: see [`LICENSE.md`](./LICENSE.md).
