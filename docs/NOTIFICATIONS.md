# WGOPilot™ Notification Reference Guide

WGOPilot™ can push real-time router alerts to **ntfy**, **Discord®**, **Telegram®**, **Email (SMTPS)**, and **Generic Webhooks** — plus an optional **Server User / Peer Broadcast** channel for family members or traveling devices connected to your Inbound VPN Server.

Every alert includes your router name, live tunnel status, Cabin Seal (Kill Switch) posture, target, reason, and timestamp. Clicking the help link in any alert jumps straight to its section below.

> **Cover Mode (`DISCREET_MODE=1`) Note:** When Cover Mode is active (or for `COVER_AUDIT` alerts), WGOPilot™ automatically suppresses all `WGOPilot` branding and GitHub help links from outbound notifications for discreet privacy.

---

## Quick Index

- **Autopilot & WireGuard® Failover:** [`STANDBY_SWAP`](#standby_swap) · [`FAILOVER_GATE`](#failover_gate) · [`HEALED`](#healed) · [`FAILOVER_FAIL`](#failover_fail) · [`ROLLBACK` / `WARN`](#rollback)
- **OpenVPN® & Stealth Failback:** [`STEALTH_FALLBACK`](#stealth_fallback) · [`OVPN_RESTARTED`](#ovpn_restarted) · [`OVPN_FAILOVER`](#ovpn_failover) · [`OVPN_EXHAUSTED`](#ovpn_exhausted)
- **WAN, Router Health & Maintenance:** [`WAN_OUTAGE`](#wan_outage) · [`SYSTEM_HEALTH`](#system_health) · [`CLOCK_SYNC`](#clock_sync) · [`UPDATE`](#update) · [`UPDATE_FAILED`](#update_failed) · [`HEARTBEAT`](#heartbeat)
- **Keys, Privacy & Travel Discretion:** [`KEY_AGE`](#key_age) · [`KEY_ROTATED`](#key_rotated) · [`PUBKEY_STALE` / `PUBKEY_ROTATED` / `PUBKEY_AUTO_HEALED`](#pubkey_stale) · [`BOOT_GUARD`](#boot_guard) · [`COVER_AUDIT`](#cover_audit)
- **Inbound VPN Server & Away Mode:** [`SERVER_STATUS`](#server_status) · [`PEER_CONNECTED`](#peer_connected) · [`REMOTE_GUARD`](#remote_guard)
- **Data Cap, Port Forwarding & Tests:** [`DATA_CAP`](#data_cap) · [`PORT_FORWARD`](#port_forward) · [`TEST` / `PEER_TEST`](#test)

---

## Autopilot & WireGuard® Failover

### `STANDBY_SWAP`
**Alert Title:** `⚡ [Router] [AUTOPILOT] Emergency Standby Swap Executed`
- **What Happened:** Autopilot's health probe detected severe packet loss, high latency, or a dead handshake on your active WireGuard® server and automatically switched to your Warm Standby server (or fastest healthy server).
- **Kill Switch Posture:** If Cabin Seal is `STRICT`, zero unencrypted traffic leaked to your ISP during the swap.
- **Recommended Action:** **None required** if the alert shows `Tunnel: 🟢 Connected`. This is normal self-healing behavior (often caused by brief VPN server maintenance). If swaps happen repeatedly, check your **Autopilot** packet-loss/RTT thresholds in **Settings / Maintenance** or pick a lower-load city.

### `FAILOVER_GATE`
**Alert Title:** `🔄 [Router] [FLIGHT PLAN] Diverted to Standby Gateway`
- **What Happened:** Autopilot intentionally diverted traffic from your primary destination to a standby gateway according to your Flight Plan failover rules.
- **Kill Switch Posture:** Protected continuously when Cabin Seal is `STRICT`.
- **Recommended Action:** **None required.** When your primary route stabilizes (or on your next manual switch), normal routing resumes.

### `HEALED`
**Alert Title:** `🟢 [Router] [ALL CLEAR] Runway Clear — Tunnel Restored`
- **What Happened:** After a previous outage, failover, or retry cycle, Autopilot verified that your VPN tunnel is healthy again and passing encrypted traffic normally.
- **Kill Switch Posture:** Normal encrypted tunnel active; Cabin Seal remains armed.
- **Recommended Action:** **None required.** Everything is back to normal.

### `FAILOVER_FAIL`
**Alert Title:** `🚨 [Router] [MAYDAY] Autopilot Stalled — Manual Action Req` *(or `[AUTOPILOT RETRYING]`)*
- **What Happened:** Both your primary VPN endpoint and your standby gateway(s) failed connectivity checks. If the title says `[AUTOPILOT RETRYING]`, Autopilot is continuing to retry automatically in the background.
- **Kill Switch Posture:** **Cabin Seal (`STRICT`) remains locked** to prevent ISP leaks, which means VPN-routed LAN devices will not have internet until a tunnel reconnects.
- **Recommended Action:**
  1. Wait 1–2 minutes if Autopilot is still retrying.
  2. Verify your router's WAN internet link is up and your VPN subscription/key has not expired.
  3. Open the **Web Cockpit → Diagnostics** or run `wgopilot doctor` over SSH, or switch to another country/city (or OpenVPN® Stealth `:443` if WireGuard® UDP is blocked).

### `ROLLBACK`
*(Also covers `WARN`)*  
**Alert Title:** `⚠️ [Router] [AUTOPILOT WARNING] Configuration Rollback`
- **What Happened:** A configuration change, route switch, or policy test failed verification, so WGOPilot™ automatically rolled back to the last known-good state to keep your router reachable and protected.
- **Kill Switch Posture:** Preserved at the prior known-good state.
- **Recommended Action:** Review the `Details` line in the alert and run `wgopilot doctor` if you want to inspect the trigger.

---

## OpenVPN® & Stealth Failback

### `STEALTH_FALLBACK`
**Alert Title:** `🛡️ [Router] [PROTOCOL FALLBACK] Switched WireGuard® → OpenVPN® Stealth TCP :443`
- **What Happened:** WireGuard® UDP traffic appeared blocked or unreachable (common on restrictive hotel/ISP/national firewalls), so WGOPilot™ automatically fell back to your configured OpenVPN® Stealth TCP `:443` profile to keep you connected.
- **Kill Switch Posture:** Cabin Seal remains enforced over the OpenVPN® tunnel (`tun_ovpn`).
- **Recommended Action:** **None required** while on a restrictive network. WGOPilot™ will automatically probe and fail back to WireGuard® when UDP is reachable again (or you can switch manually in **Config Files (.conf / .ovpn)**).

### `OVPN_RESTARTED`
**Alert Title:** `🔄 [Router] [OPENVPN HEALED] Tunnel for OpenVPN® Restarted`
- **What Happened:** Autopilot detected a stalled OpenVPN® daemon or dead `tun_ovpn` interface and automatically restarted it.
- **Kill Switch Posture:** Protected continuously when Cabin Seal is `STRICT`.
- **Recommended Action:** **None required** if the alert reports `🟢 Connected`.

### `OVPN_FAILOVER`
**Alert Title:** `🔄 [Router] [OPENVPN FAILOVER] Switched to Alternate Profile`
- **What Happened:** Your active `.ovpn` profile became unreachable, so Autopilot automatically rotated to the next healthy `.ovpn` profile in your standby list.
- **Kill Switch Posture:** Protected continuously when Cabin Seal is `STRICT`.
- **Recommended Action:** **None required.** If one `.ovpn` profile fails repeatedly, replace or remove it in **Config Files (.conf / .ovpn) → OpenVPN®**.

### `OVPN_EXHAUSTED`
**Alert Title:** `🚨 [Router] [PROTOCOL FALLBACK] OpenVPN® Unreachable — Falling Back to WireGuard®`
- **What Happened:** All configured OpenVPN® `.ovpn` profiles failed connectivity checks, so Autopilot is falling back to WireGuard® to restore encrypted connectivity.
- **Kill Switch Posture:** Cabin Seal remains armed during the protocol transition.
- **Recommended Action:** Verify your `.ovpn` credentials/certificates have not expired in **Config Files (.conf / .ovpn) → OpenVPN®**, and confirm WireGuard® came back online cleanly.

---

## WAN, Router Health & Maintenance

### `WAN_OUTAGE`
**Alert Title:** `📡 [Router] [RADAR CONTACT] WAN Link Restored`
- **What Happened:** Your router's upstream ISP / WAN internet connection was down for longer than your configured outage threshold and has now come back online (so the router was finally able to deliver this alert).
- **Kill Switch Posture:** Cabin Seal stayed sealed while WAN was down and during VPN reconnection.
- **Recommended Action:** **None required** unless your ISP drops frequently — check your modem/ONT or WAN cable if this repeats.

### `SYSTEM_HEALTH`
**Alert Title:** `⚠️ [Router] [ROUTER HEALTH] System Health Monitor`
- **What Happened:** WGOPilot™'s 15-minute Router System Health Monitor detected either:
  - A core OpenWrt® daemon (`rpcd`, `uhttpd`, or `dnsmasq`) stopped and was automatically restarted, **or**
  - Router flash (`/overlay`) or RAM (`/tmp`) storage reached `>= 90%` full.
- **Kill Switch Posture:** Kernel firewall rules (`nftables`/`iptables`) stay enforced even if a web daemon restarts.
- **Recommended Action:** Check the `Details` line. If `/overlay` is `>= 90%`, remove unused packages or old local backups; if `/tmp` is full, check large logs or reboot the router. Run `wgopilot doctor` for a full health summary.

### `CLOCK_SYNC`
**Alert Title:** `🕒 [Router] [CLOCK SYNC] Router Clock Drift Auto-Corrected`
- **What Happened:** After a power outage or cold boot (routers without a battery-backed RTC start with an old date), WGOPilot™ detected clock drift and auto-synced system time so TLS certificates, WireGuard® handshakes, and cron schedules work reliably.
- **Kill Switch Posture:** Unchanged; time sync uses safe bootstrap handling.
- **Recommended Action:** **None required.**

### `UPDATE`
**Alert Title:** `⬆️ [Router] [AUTO-UPDATE] WGOPilot Updated`
- **What Happened:** WGOPilot™ successfully updated to a newer release and passed post-update verification.
- **Kill Switch Posture:** Active tunnel and Cabin Seal rules are preserved across updates.
- **Recommended Action:** **None required.** Refresh your browser tab (`Ctrl+F5`) to load the updated Web Cockpit assets.

### `UPDATE_FAILED`
**Alert Title:** `🚨 [Router] [UPDATE ROLLBACK] Update Failed — Rolled Back Safely`
- **What Happened:** A WGOPilot™ update failed checksum, download, or syntax verification, so the updater aborted and restored your previous working version automatically.
- **Kill Switch Posture:** Preserved cleanly on your prior version.
- **Recommended Action:** Check free flash space (`/overlay`) and internet connectivity, then retry the update from **Maintenance → Software Updates** or `wgopilot update`.

### `HEARTBEAT`
**Alert Title:** `💓 [Router] [HEARTBEAT] Scheduled VPN Health Digest`
- **What Happened:** A routine scheduled health summary confirming your router, VPN tunnel, and Cabin Seal are alive and operating normally.
- **Kill Switch Posture:** Shown live inside the alert (`STRICT` or `OFF`).
- **Recommended Action:** **None required.**

---

## Keys, Privacy & Travel Discretion

### `KEY_AGE`
**Alert Title:** `🔑 [Router] [MAINTENANCE] Private Key Rotation Recommended`
- **What Happened:** Your active WireGuard® private key is older than your configured key-age reminder threshold (default `60` days).
- **Kill Switch Posture:** Unchanged — your tunnel continues working normally.
- **Recommended Action:** Rotate your WireGuard® key when convenient via **Settings → Key Rotation** (or `wgopilot` CLI → Key Management).

### `KEY_ROTATED`
**Alert Title:** `🔑 [Router] [KEY ROTATION] WireGuard® Key Pair Rotated`
- **What Happened:** A new Curve25519 WireGuard® key pair was generated, registered with your VPN provider, encrypted into the Hardware Vault, and applied to the active tunnel.
- **Kill Switch Posture:** Maintained throughout rotation.
- **Recommended Action:** **None required.**

### `PUBKEY_STALE`
*(Also covers `PUBKEY_ROTATED` and `PUBKEY_AUTO_HEALED`)*  
**Alert Title:** `✅ [Router] [AUTO-HEALED] Server Public Key Auto-Updated` *(or `⚠️ [ACTION REQ] Unable to Pull New Server Public Key`)*
- **What Happened:** Your VPN provider rotated the remote server's WireGuard® public key.
  - **`AUTO-HEALED`:** WGOPilot™ automatically fetched the new public key and reconnected.
  - **`ACTION REQ`:** WGOPilot™ could not fetch the updated key automatically (for example, on a static custom `.conf` or offline provider API).
- **Kill Switch Posture:** Cabin Seal stayed armed while the handshake was stale.
- **Recommended Action:** None if `AUTO-HEALED`. If `ACTION REQ`, re-import a fresh `.conf` file or refresh your provider server list in **Select Destination**.

### `BOOT_GUARD`
**Alert Title:** `🛡️ [Router] [COLD BOOT GUARD] Protective Cover Standby Engaged`
- **What Happened:** Your router booted with **Cold Boot Guard** enabled, holding VPN activity in protective standby until you explicitly unlock/confirm it (designed for border crossings or travel checkpoints).
- **Kill Switch Posture:** Follows your configured Cold Boot Guard policy.
- **Recommended Action:** When you are in a safe location, unlock normal operation in the Web Cockpit or SSH CLI.

### `COVER_AUDIT`
**Alert Title:** `🖥️ [Router] System Gateway Access Summary`
- **What Happened:** A discreet security audit notice triggered when **Cover Mode** (`DISCREET_MODE=1`) or your **Secondary Privacy Password** was accessed.
- **Kill Switch Posture:** Discreet/Cover Mode active; VPN branding and external help links are intentionally omitted from this alert.
- **Recommended Action:** Verify the access was expected. If unexpected, rotate your router/Cockpit passwords when safe.

---

## Inbound VPN Server & Away Mode

### `SERVER_STATUS`
**Alert Title:** `🖥️ [Router] [SERVER] Inbound Server Status`
- **What Happened:** One of your Inbound VPN Server doors (WireGuard® `wgserver`, OpenVPN® UDP/TCP, or peer config) changed state (started, stopped, restarted, or updated).
- **Kill Switch Posture:** Inbound Server doors operate independently of outbound Cabin Seal unless Double-Hop is enabled.
- **Recommended Action:** **None required** if you initiated the change; inspect **Inbound VPN Server** if unexpected.

### `PEER_CONNECTED`
**Alert Title:** `📱 [Router] [INBOUND SERVER] Remote Peer Connected`
- **What Happened:** A configured phone, laptop, or Site-to-Site peer completed a fresh WireGuard® handshake with your home router's Inbound VPN Server (only sent when **Notify on Peer Connect** is enabled).
- **Kill Switch Posture:** Normal encrypted inbound peer session.
- **Recommended Action:** **None required** if it is your own or an authorized family device. If unrecognized, revoke that peer in **Inbound VPN Server → Peers**.

### `REMOTE_GUARD`
**Alert Title:** `🛫 [Router] [AWAY MODE] Remote Guard — Endpoint Update`
- **What Happened:** While **Away Mode / Remote Guard** is active, your home ISP changed your public WAN IP, DDNS updated, or a UPnP/router health check refreshed your inbound travel endpoint so you do not get locked out while away from home.
- **Kill Switch Posture:** Inbound travel access preserved safely.
- **Recommended Action:** If your travel devices use a static IP instead of DDNS, update their endpoint to the new address shown in the alert.

---

## Data Cap, Port Forwarding & Tests

### `DATA_CAP`
**Alert Title:** `📶 [Router] [DATA CAP WARNING]` *(or `[DATA CAP REACHED]`)*
- **What Happened:** Your monthly VPN data usage crossed your configured warning threshold (e.g., `80%`) or reached `100%` of your monthly cap.
- **Kill Switch Posture:** Follows your configured Data Cap action (alert-only vs. pause/throttle).
- **Recommended Action:** Review bandwidth and data-cap progress in **Diagnostics → Bandwidth Accounting (`#/diagnostics`)** or adjust your monthly allowance in **Flight Wizards → Data-Cap Guard**.

### `PORT_FORWARD`
**Alert Title:** `🔌 [Router] [PORT FORWARD] Active Forwarded Port Updated` *(or `Inbound Port Lease Expired/Failed`)*
- **What Happened:** Your VPN provider's automated inbound port-forwarding lease (Proton VPN® NAT-PMP or PIA® REST API) either renewed with a new port number or failed to renew.
- **Kill Switch Posture:** Unchanged; outbound Cabin Seal stays intact.
- **Recommended Action:** If the port number changed, update your local app (e.g. torrent/game client) to the new port shown in the alert. If renewal failed, ensure your current server supports port forwarding and check **Settings → Port Forwarding**.

### `TEST`
*(Also covers `PEER_TEST`)*  
**Alert Title:** `📻 [Router] [COMMS CHECK] Notification System Test`
- **What Happened:** You (or a QA script) triggered a manual test notification to confirm delivery, formatting, and credentials.
- **Kill Switch Posture:** Shown live as a snapshot of your current router state.
- **Recommended Action:** **None required** — your notification channel is working!
