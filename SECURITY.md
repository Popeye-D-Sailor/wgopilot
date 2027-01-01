# WGOPilot™ Security Policy

## Supported Versions

Security updates, vulnerability patches, and posture fixes are actively maintained for the following versions:

| Version | Status | Supported OpenWrt® Platforms |
| :--- | :--- | :--- |
| **v1.0.x (Latest)** | 🟢 **Active Support** | OpenWrt® 21.02, 22.03, 23.05, 24.10, 25.12+ |

---

## Reporting a Vulnerability

Security and privacy are core engineering pillars of **WGOPilot™**. If you discover a potential vulnerability, leakage vector, or credential exposure issue, please report it responsibly:

- **Preferred Channel**: Open a confidential **GitHub Security Advisory** via the official repository:
  [`https://github.com/Popeye-D-Sailor/wgopilot/security/advisories`](https://github.com/Popeye-D-Sailor/wgopilot/security/advisories)
- **Public Disclosure Policy**: Please allow reasonable time for the author to triage, reproduce, and release a patched version before public disclosure. We request a standard 90-day coordinated disclosure timeline.

### What to Include in a Report

To accelerate resolution, please provide:
1. **Affected Component**: Shell helper (`helpers/*.sh`), RPC service (`rpcd/ucode/wgopilot`), Web Cockpit SPA (`web/js/*.js`), or Firewall (`fw4`/`fw3`).
2. **Environment**: Router architecture (e.g., `mvebu`, `ramips`, `x86_64`), OpenWrt® release (e.g., `24.10.0`), and installed package manager (`apk` / `opkg`).
3. **Reproduction Steps**: Minimal steps or script demonstrating the vulnerability.
4. **Sanitized Diagnostics & Evidence**: Run `wgopilot card` (zero-exposure Flight Health Card) and/or `wgopilot doctor` (plus any relevant logs or packet captures) with all public IP addresses, MAC addresses, tokens, and private keys strictly redacted.

---

## Security Architecture & Threat Model

WGOPilot™ is engineered around a defense-in-depth security model:

1. **100% Local-First Privacy (Zero Telemetry)**:
   - WGOPilot™ executes entirely on your local OpenWrt® router.
   - It contains zero analytics, tracking beacons, telemetry SDKs, or cloud dependencies.
   - All network operations are strictly user-directed.

2. **Hardware-Bound AES-256-CBC Credential Vault (`/etc/wgopilot/vault/`)**:
   - Outbound WireGuard® keys (`PrivateKey`, `PresharedKey`), OpenVPN® credentials, and API tokens are encrypted at rest (PBKDF2-SHA256 `20,000` iterations + AES-256-CBC; encrypted `.tar.gz.enc` backup archives use `100,000` iterations) with permissions mode `0600`.
   - On-disk profiles use isolated `VAULT_MANAGED:<id>` pointer references, backed by continuous SHA-256 self-healing shadow backups (`/etc/wgopilot/vault/.backup/`).
   - Private keys and secrets are decrypted into volatile RAM (`tmpfs`, `0600`) only during handshake negotiation, atomic `0600` RPCD env-file delivery (never passed on `/proc/<pid>/cmdline`), or explicit user-initiated profile export.

3. **Strict Cabin Seal & Zero-Leak Routing**:
   - `lan -> wan` forwarding is instantly blocked (`REJECT`/`DROP`) when the tunnel disconnects.
   - Established non-bypassed flows are flushed via conntrack table guards.
   - Router control-plane recovery (`helpers/fetch_api.sh`) operates strictly on the router's local socket (`OUTPUT`) via Policy Routing Table 100 with an immediate `EXIT INT TERM HUP` trap, preventing LAN leakage.

4. **Web Cockpit & RPC Application Security (AppSec)**:
   - **Parameter Sanitization**: All RPC parameters undergo strict single-quote shell escaping (`shq()`) before subshell invocation.
   - **Archive Security**: Backup restore validates paths against Tar-Slip traversal (`..`, leading `/`) and rejects symlinks (`sym_chk`).
   - **DOM XSS Shield**: All user and external API data is sanitized with `escapeHtml()` and `escapeJsAttr()` before DOM insertion.
   - **Referrer Protection**: Hardened `<meta name="referrer" content="no-referrer">` prevents URL leakage to third parties.

---

## Legal, Privacy & Trademark Notice

Copyright (c) 2026 Popeye-D-Sailor. Dual-licensed (free personal use; commercial license required for business/MSP/bundling), zero telemetry, and full third-party trademark attributions: see [`LICENSE.md`](./LICENSE.md).
