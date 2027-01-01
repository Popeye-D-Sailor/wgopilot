# WGOPilot™ Public Roadmap

> This is what I'm planning to work on after `v1.0.0`. Priorities may shift based on community feedback, and there are no fixed release dates.

**WGOPilot™** `v1.0.0` focused on getting the core experience rock-solid on real OpenWrt® hardware: automated WireGuard® setup for supported providers, custom `.conf`/`.ovpn` imports, a strict Kill Switch, device and domain split-tunneling, an Inbound Travel Server, and failover protection.

Here are the user-facing improvements planned for `v1.1+`:

---

## Planned `v1.1+` Ideas

- **Favorite Cities & Region Filters on the Server Picker**
  Star your go-to cities for 1-click access and filter large country lists by region (*Americas*, *Europe*, *Asia-Pacific*) so you can find a server faster.

- **Idle-Safe Automatic Return to Your Preferred Primary City**
  After failover switches you to a standby location, optionally return to your preferred primary city automatically once it stays healthy—and only when tunnel traffic is quiet, so active streams, games, or calls are never interrupted.

- **Per-Device Inverse Split-Tunneling**
  Put a streaming box, console, or work laptop on direct WAN bypass while still forcing specific apps, domains, or ports on that same device through the VPN tunnel.

- **Per-Device Bandwidth Accounting & Optional Data-Cap Actions**
  See real per-device traffic usage across your LAN and optionally pause or warn when a monthly cellular or metered data cap is reached.

- **Guided Cellular Handshake Verifier for Inbound Travel Server Setup**
  After scanning a QR code on your phone over cellular data, watch a live 30-second handshake check confirm your phone can actually reach home before you leave on a trip.

- **Drag-and-Drop Backup Restore with Pre-Restore Diff Preview**
  Drop a backup snapshot straight onto the Backup & Restore page and preview what will change before confirming the restore.

- **Faster Startup & Optional Low-Flash Optimization for `16 MB` / Low-RAM Routers**
  Load secondary Web Cockpit screens on demand after login and offer lighter web assets so `16 MB` flash and low-RAM routers have more breathing room.

- **Ongoing Research into Deeper Proton VPN® Dynamic Catalog Integration**
  Continue exploring ways to support fuller in-app Proton VPN® server browsing and connection workflows alongside today's hybrid portal `.conf` / `.ovpn` setup.

---

## Looking for Another VPN Provider?

Every WireGuard® and OpenVPN® provider already works for free via `.conf` / `.ovpn` import. To see which providers can be automated natively—or to vote on upcoming integrations—check **[PROVIDERS_ROADMAP.md](./PROVIDERS_ROADMAP.md)**.

## Share Feedback or Ideas

Have a workflow that still feels clumsy, or a feature you'd love to see in `v1.1+`? Open an issue or join the discussion on **[GitHub Issues](https://github.com/Popeye-D-Sailor/wgopilot/issues)**.

---

<p align="center"><sub>Copyright &copy; 2026 Popeye-D-Sailor • WGOPilot™ is an independent project. WireGuard® is a registered trademark of Jason A. Donenfeld; OpenVPN® is a registered trademark of OpenVPN Inc.; OpenWrt® is a registered trademark of Software in the Public Interest, Inc. (SPI); Proton VPN® is a registered trademark of Proton AG.</sub></p>
