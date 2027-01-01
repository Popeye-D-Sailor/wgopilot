# Contributing to WGOPilot™

Thank you for your interest in contributing to **WGOPilot™**! WGOPilot™ is an open-architecture, dual-licensed router VPN flight deck created by **Popeye-D-Sailor** for OpenWrt® routers.

To maintain production stability across diverse embedded hardware and OpenWrt® releases (21.02–25.12), all contributions must adhere to the engineering standards detailed below.

---

## 1. Code of Conduct & Privacy First

- **Zero Telemetry Integrity**: No telemetry SDKs, external analytics beacons, cloud logging services, or unsolicited outbound network requests may ever be introduced.
- **Strict Privacy & Anonymity**: Never commit personal names, personal email addresses, private router IP/MAC addresses, API tokens, or cryptographic keys. Always credit **Popeye-D-Sailor** (`https://github.com/Popeye-D-Sailor`) where authorship is referenced.
- **Respectful & Constructive Collaboration**: We welcome helpful feedback, bug reports, performance optimizations, and clean pull requests.

---

## 2. Core Engineering Principles

### A. Mobile SSH 42-Column Rule (`helpers/help/*.txt` & CLI Banners)
- Every single line in `helpers/help/*.txt` and interactive terminal banners/menus MUST measure **`<= 42` UTF-8 bytes** (`Buffer.byteLength(line, 'utf8') <= 42`).
- This guarantees clean, non-wrapping readability on mobile SSH apps (Termius, JuiceSSH) and serial consoles without horizontal overflow.
- Note that multi-byte Unicode glyphs consume extra bytes:
  - `®` = 2 bytes
  - `™` = 3 bytes
  - `•` = 3 bytes
  - Emojis (`✈️`, `🛡️`, `⚙️`) = 3–6 bytes
- Verify all help files before committing:
  ```sh
  node -e "
  const fs = require('fs');
  fs.readdirSync('helpers/help').forEach(f => {
    if (!f.endsWith('.txt')) return;
    fs.readFileSync('helpers/help/' + f, 'utf8').split('\n').forEach((l, i) => {
      if (Buffer.byteLength(l, 'utf8') > 42) console.error(f + ':' + (i+1) + ' exceeds 42 bytes: ' + l);
    });
  });"
  ```

### B. Plain, Calm Terminology
- WGOPilot™ avoids alarming or destructive jargon across all user-facing strings, CLI help, and documentation.
- **Prohibited Words**: Do not use `scrub`, `shred`, `purge`, `nuke`, `wipe`, `obliterate`, or `eradicate` in user-facing UI or documentation copy.
- **Approved Equivalents**:
  - Instead of *scrub*: use **masking**, **protection**, **zeroize**, or **shield**
  - Instead of *purge*: use **retention cleanup**, **prune**, or **flush**
  - Instead of *shred*: use **zeroize**, **secure remove**, or **ephemeral overwrite**
  - Instead of *nuke*: use **factory restore**, **reset**, or **decommission**

### C. POSIX `/bin/sh` Compliance (No Bashisms)
- Router shell helpers (`helpers/*.sh` and `bin/wgopilot`) run under BusyBox `/bin/sh` (Ash).
- Do NOT use bashisms such as `[[ ... ]]`, `function foo()`, arrays `arr=(...)`, `<<<`, or `source` (use `.`).
- Validate syntax with `sh -n <script>` and verify with `shellcheck --shell=sh`.

### D. Zero-Dependency Vanilla ES2020 JavaScript (`web/js/`)
- The Web Cockpit SPA is strictly dependency-free vanilla JavaScript (ES2020 modules).
- No Node/npm packages, bundlers, or heavy frameworks may be bundled into `/www/wgopilot/`.
- Validate syntax with `node --check web/js/*.js` before committing.
- Always apply `escapeHtml()` and `escapeJsAttr()` to dynamic data before DOM insertion.

### E. Flash-Wear Longevity & Atomic Concurrency
- Never perform unnecessary flash writes. Use diff-before-write checks (`cmp -s`) on configuration files.
- High-frequency telemetry, caches, and locks must reside strictly in `/tmp` (`tmpfs` volatile RAM).
- Concurrent operations must use atomic directory locking (`acquire_wgopilot_lock`).

---

## 3. Pull Request Workflow

1. **Fork & Branch**: Create a feature or bugfix branch from `main`:
   ```sh
   git checkout -b feat/my-improvement
   ```
2. **Implement & Verify**: Ensure all changes pass syntax and compliance checks:
   - `node --check web/js/*.js`
   - `sh -n helpers/*.sh bin/wgopilot`
   - 42-byte UTF-8 check on `helpers/help/*.txt` (snippet in Section 2A)
3. **Commit Guidelines**: Use standard Conventional Commits:
   - `feat(...)`: New feature or capability
   - `fix(...)`: Bug fix or error resolution
   - `docs(...)`: Documentation or help file updates
   - `perf(...)`: Performance optimization or flash-wear reduction
4. **Submit PR**: Open a Pull Request on GitHub against `Popeye-D-Sailor/wgopilot`.

---

## Legal, Privacy & Trademark Notice

Copyright (c) 2026 Popeye-D-Sailor. Dual-licensed (free personal use; commercial license required for business/MSP/bundling), zero telemetry, and full third-party trademark attributions: see [`LICENSE.md`](./LICENSE.md).
