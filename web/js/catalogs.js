import { state, COCKPIT_DEFAULTS, escapeHtml, escapeJsAttr } from './state.js';

// ==============================================================================
// WGOPilot™ — Popup Metadata, Related Card Menus & Interface Search Catalog (catalogs.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

// ---------------------------------------------------------------------------
// Shared Provider Brand Metadata, Remote github.io Capability/Advisory Overlay
// & Inbound CGNAT / Double-NAT Notice Banner
// ---------------------------------------------------------------------------
export const PROVIDER_BRAND_CATALOG = Object.freeze({
  nordvpn:    { provider: 'nordvpn',    label: 'NordVPN®',                        icon: '🛡️', supportsTokens: true,  authSecretLabel: 'Access Token',   authSecretShort: 'Token',     authSecretHint: 'NordVPN® Access Token (from my.nordaccount.com)' },
  surfshark:  { provider: 'surfshark',  label: 'Surfshark®',                      icon: '🦈', supportsTokens: false, authSecretLabel: '',               authSecretShort: '',          authSecretHint: '' },
  mullvad:    { provider: 'mullvad',    label: 'Mullvad®',                        icon: '🦫', supportsTokens: true,  authSecretLabel: 'Account Number', authSecretShort: 'Account #', authSecretHint: '16-digit Mullvad® Account Number (from mullvad.net/account)' },
  protonvpn:  { provider: 'protonvpn',  label: 'Proton VPN®',                     icon: '⚛️', supportsTokens: false, authSecretLabel: '',               authSecretShort: '',          authSecretHint: '' },
  pia:        { provider: 'pia',        label: 'Private Internet Access® (PIA®)', icon: '🌐', supportsTokens: true,  authSecretLabel: 'Account Login',  authSecretShort: 'Login',     authSecretHint: 'PIA® Account Login (username:password)' }
});
window.PROVIDER_BRAND_CATALOG = PROVIDER_BRAND_CATALOG;

export const BUILTIN_PROVIDER_CAPABILITIES = Object.freeze({
  nordvpn: {
    id: 'nordvpn',
    icon: '🛡️',
    name: 'NordVPN®',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'Recommended • Regional City Pools',
    servers: '6,000+ servers • 110+ countries',
    pools: '🟢 City/Country Pool Domains (*.wg.nordhold.net) + Standalone Servers',
    tokenFetch: '🟢 Automated Key Fetch via Token OR 44-char Key',
    tokenLabel: 'NordVPN® Access Token (Auto-Fetches Your Private Key)',
    tokenPlaceholder: 'Paste NordVPN Access Token (64-char hex)',
    authSecretLabel: 'Access Token',
    authSecretShort: 'Token',
    authSecretHint: 'NordVPN® Access Token (from my.nordaccount.com)',
    portalNote: '',
    stripTokenWhitespace: false,
    supports_tokens: true,
    supports_pools: true,
    defaultPort: 51820,
    supportsOpenVpn: true,
    protocols: ['wireguard', 'openvpn'],
    protocol_label: '🟢 WireGuard® (NordLynx™) + 🛡️ OpenVPN® (UDP & TCP :443)',
    protocol_notices: {},
    gate_modes: ['pool', 'server', 'manual', 'dedicated', 'custom'],
    gate_notices: {},
    groups: [
      ['standard', 'Standard (Fastest)'],
      ['p2p', 'P2P Optimized'],
      ['double_vpn', 'Double VPN (Multi-Hop)'],
      ['onion', 'Onion Over VPN'],
      ['dedicated', 'Dedicated IP']
    ],
    group_notices: {},
    groups_summary: 'Standard, P2P, Double VPN, Onion Over VPN, Dedicated IP',
    portForward: false,
    portForwardSummary: '⚪ Outbound only (Use Inbound Server for LAN)',
    bestFor: 'Sub-second regional pool failover, streaming & low latency',
    wizardDesc: 'Compatible with NordLynx™ (WireGuard®) & OpenVPN® UDP/TCP :443 across 6,000+ servers with regional pool failover.',
    wizardTag: '[Token or 44-char Key • Auto-Pool]',
    dealLinkLabel: '🔗 Need an account? Get Official Deal ↗',
    dealUrl: 'https://popeye-d-sailor.github.io/go/nordvpn'
  },
  surfshark: {
    id: 'surfshark',
    icon: '🦈',
    name: 'Surfshark®',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'Unlimited Devices • 10Gbps RAM Servers',
    servers: '3,200+ servers • 100+ countries',
    pools: '🟢 City/Country Cluster Pools (*.prod.surfshark.com)',
    tokenFetch: '🔑 44-char WireGuard® Private Key (from Web Portal) + OpenVPN® Service Creds',
    tokenLabel: '',
    tokenPlaceholder: '',
    authSecretLabel: '',
    authSecretShort: '',
    authSecretHint: '',
    portalNote: 'Generate your 44-character WireGuard® Private Key in my.surfshark.com ➔ VPN ➔ Manual Setup ➔ Router ➔ WireGuard.',
    stripTokenWhitespace: false,
    supports_tokens: false,
    supports_pools: true,
    poolOnlyStandard: true,
    defaultPort: 51820,
    supportsOpenVpn: true,
    protocols: ['wireguard', 'openvpn'],
    protocol_label: '🟢 WireGuard® UDP + 🛡️ OpenVPN® (UDP & TCP :443)',
    protocol_notices: {},
    gate_modes: ['pool', 'custom'],
    group_gate_modes: {
      standard: ['pool', 'custom'],
      static: ['server', 'manual', 'custom'],
      double_vpn: ['server', 'manual', 'custom']
    },
    gate_notices: {},
    groups: [
      ['standard', 'Standard (Fastest)'],
      ['static', 'Static IP'],
      ['double_vpn', 'MultiHop (Double VPN)']
    ],
    group_notices: {},
    groups_summary: 'Standard, Static IP, MultiHop (Double VPN)',
    portForward: false,
    portForwardSummary: '⚪ Outbound only',
    bestFor: 'Unlimited simultaneous devices & high-bandwidth households',
    wizardDesc: 'WireGuard® & OpenVPN® UDP/TCP :443 across 3,200+ 10Gbps RAM-only servers in 100+ countries.',
    wizardTag: '[44-char Key • Unlimited Devices]',
    dealLinkLabel: '🔗 Need an account? Get Official Deal ↗',
    dealUrl: 'https://popeye-d-sailor.github.io/go/surfshark'
  },
  protonvpn: {
    id: 'protonvpn',
    icon: '⚛️',
    name: 'Proton VPN®',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'Swiss Privacy • NAT-PMP Port Forwarding',
    servers: '8,000+ servers • 110+ countries',
    pools: '⚡ Fastest Standalone Server (No Provider Pools)',
    tokenFetch: '🔑 44-char WireGuard® Private Key (Router Config) + OpenVPN® Service Creds',
    tokenLabel: '',
    tokenPlaceholder: '',
    authSecretLabel: '',
    authSecretShort: '',
    authSecretHint: '',
    portalNote: 'Generate your 44-character WireGuard® Private Key in account.protonvpn.com ➔ Downloads ➔ WireGuard configuration.',
    stripTokenWhitespace: false,
    supports_tokens: false,
    supports_pools: false,
    defaultPort: 51820,
    supportsOpenVpn: true,
    protocols: ['wireguard', 'openvpn'],
    protocol_label: '🟢 WireGuard® UDP + 🛡️ OpenVPN® (UDP & TCP :443)',
    protocol_notices: {},
    gate_modes: ['server', 'manual', 'custom'],
    gate_notices: {},
    groups: [
      ['standard', 'Standard (Fastest)'],
      ['p2p', 'P2P / Port-Forwarding'],
      ['double_vpn', 'Secure Core (Multi-Hop)']
    ],
    group_notices: {},
    groups_summary: 'Standard, P2P / Port-Forwarding, Secure Core',
    portForward: true,
    portForwardSummary: '🟢 Automated NAT-PMP Inbound Port Lease',
    bestFor: 'Swiss jurisdiction, P2P / game console Open-NAT port forwarding',
    wizardDesc: 'Swiss-based Secure Core servers supporting WireGuard® & OpenVPN® with automated NAT-PMP port forwarding.',
    wizardTag: '[44-char Key • Swiss Privacy & P2P]',
    dealLinkLabel: '🔗 Need an account? Get Official Deal ↗',
    dealUrl: 'https://popeye-d-sailor.github.io/go/protonvpn'
  },
  mullvad: {
    id: 'mullvad',
    icon: '🦫',
    name: 'Mullvad® VPN',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'Anonymous 16-Digit Account • WireGuard® Only',
    servers: '650+ servers • 40+ countries',
    pools: '⚡ Fastest Standalone Server (No Provider Pools)',
    tokenFetch: '🟢 Automated Key Fetch via 16-Digit Account Number OR 44-char Key',
    tokenLabel: '16-Digit Mullvad® Account Number (Auto-Generates & Registers Key)',
    tokenPlaceholder: 'Enter 16-digit Mullvad Account Number (spaces optional)',
    tokenCredPhrase: '16-Digit Mullvad® Account Number or 44-Char WireGuard® Key',
    authSecretLabel: 'Account Number',
    authSecretShort: 'Account #',
    authSecretHint: '16-digit Mullvad® Account Number (from mullvad.net/account)',
    portalNote: '',
    stripTokenWhitespace: true,
    supports_tokens: true,
    supports_pools: false,
    defaultPort: 51820,
    supportsOpenVpn: false,
    protocols: ['wireguard'],
    protocol_label: '⚡ WireGuard® Only (⚪ No OpenVPN® — retired by Mullvad®)',
    protocol_notices: {
      openvpn: {
        status: 'unavailable',
        reason: 'Mullvad® VPN officially retired support for the OpenVPN® protocol across its network and operates exclusively on the WireGuard® protocol.',
        url: 'https://mullvad.net/en/blog/removing-openvpn-15th-january-2026'
      }
    },
    gate_modes: ['server', 'manual', 'custom'],
    gate_notices: {},
    groups: [
      ['standard', 'Standard High-Privacy Relays'],
      ['double_vpn', 'MultiHop (Bridge)']
    ],
    group_notices: {},
    groups_summary: 'Standard High-Privacy Relays, MultiHop (Bridge)',
    portForward: false,
    portForwardSummary: '⚪ Outbound only',
    bestFor: 'Flat-rate anonymous accounts with zero personal data or email',
    wizardDesc: 'Anonymous 16-digit account number or 44-char key. WireGuard®-only network (OpenVPN® retired by Mullvad®).',
    wizardTag: '[16-Digit Account Number or 44-char Key • WireGuard® Only]',
    dealLinkLabel: '🔗 Need an account? Get Official Site ↗',
    dealUrl: 'https://popeye-d-sailor.github.io/go/mullvad'
  },
  pia: {
    id: 'pia',
    icon: '🌐',
    name: 'Private Internet Access®',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'Court-Tested No-Logs • API Port Forwarding',
    servers: '3,300+ servers • 90+ countries',
    pools: '⚡ Fastest Standalone Server (No Provider Pools)',
    tokenFetch: '🟢 Automated Key Fetch via Account Login (username:password) OR 44-char Key',
    tokenLabel: 'PIA® Account Login (Username:Password — Auto-Generates & Registers Key)',
    tokenPlaceholder: 'Enter PIA Account Login (p1234567:password)',
    tokenCredPhrase: 'PIA® Account Login (username:password) or 44-Char WireGuard® Key',
    authSecretLabel: 'Account Login',
    authSecretShort: 'Login',
    authSecretHint: 'PIA® Account Login (username:password)',
    portalNote: '',
    stripTokenWhitespace: false,
    supports_tokens: true,
    supports_pools: false,
    defaultPort: 1337,
    supportsOpenVpn: true,
    protocols: ['wireguard', 'openvpn'],
    protocol_label: '🟢 WireGuard® NextGen + 🛡️ OpenVPN® (UDP & TCP :443)',
    protocol_notices: {},
    gate_modes: ['server', 'manual', 'custom'],
    gate_notices: {},
    groups: [
      ['standard', 'Standard (Fastest)'],
      ['port_forward', 'Port Forwarding Enabled'],
      ['streaming', 'Streaming Optimized']
    ],
    group_notices: {},
    groups_summary: 'Standard, Port Forwarding, Streaming Optimized',
    portForward: true,
    portForwardSummary: '🟢 Automated PIA® API Inbound Port Lease',
    bestFor: 'US & global regional coverage with automated API port forwarding',
    wizardDesc: 'WireGuard® NextGen & OpenVPN® UDP/TCP :443 network with automated Account Login auth & port forwarding.',
    wizardTag: '[Account Login or 44-char Key • Port Forward]',
    dealLinkLabel: '🔗 Need an account? Get Official Deal ↗',
    dealUrl: 'https://popeye-d-sailor.github.io/go/pia'
  },
  custom: {
    id: 'custom',
    icon: '📁',
    name: 'Static Config Mode (.conf / .ovpn)',
    status: 'active',
    notice_title: '',
    notice_message: '',
    notice_url: '',
    tag: 'BYO Profile • Work / VPS / Any VPN',
    servers: 'User-uploaded .conf / .ovpn profiles',
    pools: 'Manual static profile files',
    tokenFetch: 'Static PrivateKey inside .conf / .ovpn',
    tokenLabel: '',
    tokenPlaceholder: '',
    authSecretLabel: '',
    authSecretShort: '',
    authSecretHint: '',
    portalNote: '',
    stripTokenWhitespace: false,
    supports_tokens: false,
    supports_pools: false,
    defaultPort: 51820,
    supportsOpenVpn: true,
    protocols: ['wireguard', 'openvpn'],
    protocol_label: '🟢 WireGuard® (.conf) + 🛡️ OpenVPN® (.ovpn)',
    protocol_notices: {},
    gate_modes: ['custom'],
    gate_notices: {},
    groups: [
      ['standard', 'Standard (.conf)']
    ],
    group_notices: {},
    groups_summary: 'Standard (.conf)',
    portForward: true,
    portForwardSummary: '🟢 Supported by compatible custom gateways',
    bestFor: 'Work / Office VPN, private VPS, or third-party WireGuard® / OpenVPN® profiles',
    wizardDesc: 'Connect to your Work / Office VPN, private VPS, or any third-party WireGuard® (.conf) or OpenVPN® (.ovpn) server.',
    wizardTag: '[Work / Office / BYO .conf or .ovpn]',
    dealLinkLabel: '',
    dealUrl: ''
  }
});
window.BUILTIN_PROVIDER_CAPABILITIES = BUILTIN_PROVIDER_CAPABILITIES;

export function getEffectiveProviderCatalog(providerId = '') {
  const overlays = (state?.providerCatalog?.providers && typeof state.providerCatalog.providers === 'object')
    ? state.providerCatalog.providers
    : (state?.settings?.provider_catalog?.providers || state?.status?.provider_catalog?.providers || {});
  const discList = Array.isArray(state?.status?.providers)
    ? state.status.providers
    : (Array.isArray(state?.vaultStatus?.providers) ? state.vaultStatus.providers : []);
  const discMap = {};
  for (const item of discList) {
    if (!item || typeof item !== 'object') continue;
    const dk = String(item.id || item.provider || item.key || '').trim().toLowerCase();
    if (dk) discMap[dk] = item;
  }

  const buildOne = (pid) => {
    const key = String(pid || '').toLowerCase();
    if (!key) return null;
    const builtin = BUILTIN_PROVIDER_CAPABILITIES[key] || null;
    const disc = discMap[key] || null;
    const ov = (overlays && typeof overlays[key] === 'object' && overlays[key]) ? overlays[key] : {};
    if (!builtin && !disc && Object.keys(ov).length === 0) return null;

    const brand = PROVIDER_BRAND_CATALOG[key] || null;
    const baseName = builtin?.name || brand?.label || disc?.name || disc?.label || key.toUpperCase();
    const baseIcon = builtin?.icon || brand?.icon || disc?.icon || '🌐';
    const basePort = Number(builtin?.defaultPort ?? disc?.default_port ?? COCKPIT_DEFAULTS?.WG_PORT ?? 51820);
    const baseSupTokens = builtin ? Boolean(builtin.supports_tokens) : Boolean(disc?.supports_tokens ?? brand?.supportsTokens);
    const baseSupPools = builtin ? Boolean(builtin.supports_pools) : Boolean(disc?.supports_pools);
    const baseSupPf = builtin ? Boolean(builtin.portForward) : Boolean(disc?.supports_pf ?? disc?.supports_port_forwarding);
    const baseSupOvpn = builtin ? Boolean(builtin.supportsOpenVpn) : (disc?.supports_openvpn !== undefined ? Boolean(disc.supports_openvpn) : true);
    const baseProtocols = builtin?.protocols || (baseSupOvpn ? ['wireguard', 'openvpn'] : ['wireguard']);
    const baseGroups = builtin?.groups || (Array.isArray(disc?.groups) && disc.groups.length ? disc.groups : [['standard', 'Standard (Fastest)']]);
    const baseGates = builtin?.gate_modes || (baseSupPools ? ['pool', 'server', 'manual', 'custom'] : ['server', 'manual', 'custom']);
    const baseDealUrl = builtin?.dealUrl || disc?.deal_url || (key === 'custom' ? '' : `https://popeye-d-sailor.github.io/go/${encodeURIComponent(key)}`);

    const mergedGroups = Array.isArray(ov.groups) && ov.groups.length > 0
      ? ov.groups.map(g => Array.isArray(g) ? [String(g[0]), String(g[1] || g[0])] : [String(g.key || g.id || g), String(g.label || g.name || g.key || g)])
      : baseGroups;
    const mergedProtocols = Array.isArray(ov.protocols) && ov.protocols.length > 0
      ? ov.protocols.map(p => String(p).toLowerCase())
      : baseProtocols;
    const mergedGates = Array.isArray(ov.gate_modes) && ov.gate_modes.length > 0
      ? ov.gate_modes.map(m => String(m).toLowerCase())
      : baseGates;
    const effSupOvpn = ov.supportsOpenVpn !== undefined ? Boolean(ov.supportsOpenVpn) : mergedProtocols.includes('openvpn');
    const effPortForward = ov.supports_pf !== undefined
      ? Boolean(ov.supports_pf)
      : (typeof ov.portForward === 'boolean' ? ov.portForward : baseSupPf);
    const effPortForwardSummary = (typeof ov.portForward === 'string' && ov.portForward)
      ? String(ov.portForward)
      : String(ov.portForwardSummary || builtin?.portForwardSummary || (effPortForward ? '🟢 Automated Port Forwarding' : '⚪ Outbound only'));

    return {
      ...(builtin || {}),
      id: key,
      icon: String(ov.icon || baseIcon),
      name: String(ov.name || baseName),
      status: String(ov.status || builtin?.status || 'active').toLowerCase(),
      notice_title: String(ov.notice_title || builtin?.notice_title || ''),
      notice_message: String(ov.notice_message || ov.reason || builtin?.notice_message || ''),
      notice_url: /^https:\/\//i.test(String(ov.notice_url || ov.url || '')) ? String(ov.notice_url || ov.url) : (builtin?.notice_url || ''),
      tag: String(ov.tag || builtin?.tag || (baseSupPools ? 'Automated WireGuard® • Regional Pools' : 'Automated WireGuard® Provider')),
      servers: String(ov.servers || builtin?.servers || 'Global server network'),
      pools: String(ov.pools || builtin?.pools || (baseSupPools ? '🟢 City/Country Pool Domains + Standalone Servers' : '⚡ Fastest Standalone Server')),
      tokenFetch: String(ov.tokenFetch || builtin?.tokenFetch || (baseSupTokens ? '🟢 Automated Key Fetch via Token OR 44-char Key' : '🔑 44-char WireGuard® Private Key')),
      tokenLabel: String(ov.tokenLabel ?? builtin?.tokenLabel ?? (baseSupTokens ? `${baseName} Access Token (Auto-Fetches Your Private Key)` : '')),
      tokenPlaceholder: String(ov.tokenPlaceholder ?? builtin?.tokenPlaceholder ?? (baseSupTokens ? `Paste ${baseName} Access Token` : '')),
      authSecretLabel: String(ov.authSecretLabel ?? builtin?.authSecretLabel ?? brand?.authSecretLabel ?? (baseSupTokens ? 'Access Token' : '')),
      authSecretShort: String(ov.authSecretShort ?? builtin?.authSecretShort ?? brand?.authSecretShort ?? (baseSupTokens ? 'Token' : '')),
      authSecretHint: String(ov.authSecretHint ?? builtin?.authSecretHint ?? brand?.authSecretHint ?? (baseSupTokens ? `${baseName} Access Token` : '')),
      portalNote: String(ov.portalNote ?? builtin?.portalNote ?? ''),
      stripTokenWhitespace: Boolean(ov.stripTokenWhitespace ?? builtin?.stripTokenWhitespace ?? false),
      supports_tokens: ov.supports_tokens !== undefined ? Boolean(ov.supports_tokens) : baseSupTokens,
      supports_pools: ov.supports_pools !== undefined ? Boolean(ov.supports_pools) : (mergedGates.includes('pool') && baseSupPools),
      poolOnlyStandard: ov.poolOnlyStandard !== undefined ? Boolean(ov.poolOnlyStandard) : Boolean(builtin?.poolOnlyStandard),
      defaultPort: Number(ov.defaultPort ?? basePort) || 51820,
      supportsOpenVpn: effSupOvpn,
      protocols: mergedProtocols,
      ovpnSupported: effSupOvpn,
      protocol_label: String(ov.protocol_label || builtin?.protocol_label || (effSupOvpn ? '🟢 WireGuard® + 🛡️ OpenVPN®' : '⚡ WireGuard® Only')),
      protocol_notices: { ...(builtin?.protocol_notices || {}), ...(ov.protocol_notices || {}) },
      gate_modes: mergedGates,
      group_gate_modes: (ov.group_gate_modes && typeof ov.group_gate_modes === 'object')
        ? { ...(builtin?.group_gate_modes || {}), ...ov.group_gate_modes }
        : (builtin?.group_gate_modes || null),
      gate_notices: { ...(builtin?.gate_notices || {}), ...(ov.gate_notices || {}) },
      groups: mergedGroups,
      group_notices: { ...(builtin?.group_notices || {}), ...(ov.group_notices || {}) },
      groups_summary: String(ov.groups_summary || mergedGroups.map(g => g[1]).join(', ') || builtin?.groups_summary || 'Standard'),
      portForward: effPortForward,
      portForwardSummary: effPortForwardSummary,
      bestFor: String(ov.bestFor || builtin?.bestFor || `${baseName} router VPN integration`),
      wizardDesc: String(ov.wizardDesc || builtin?.wizardDesc || `${baseName} WireGuard®${effSupOvpn ? ' & OpenVPN®' : '-only'} automated router integration.`),
      wizardTag: String(ov.wizardTag || builtin?.wizardTag || `[${baseSupTokens ? 'Token or 44-char Key' : '44-char Key'}${baseSupPools ? ' • Auto-Pool' : (effPortForward ? ' • Port Forward' : '')}]`),
      dealLinkLabel: String(ov.dealLinkLabel || builtin?.dealLinkLabel || '🔗 Need an account? Get Official Deal ↗'),
      dealUrl: /^https:\/\//i.test(String(ov.dealUrl || '')) ? String(ov.dealUrl) : baseDealUrl
    };
  };
  if (providerId) {
    return buildOne(providerId);
  }
  const all = {};
  const allKeys = [...Object.keys(BUILTIN_PROVIDER_CAPABILITIES)];
  for (const dk of Object.keys(discMap)) {
    if (!allKeys.includes(dk)) allKeys.push(dk);
  }
  if (overlays && typeof overlays === 'object') {
    for (const ok of Object.keys(overlays)) {
      const okl = String(ok || '').toLowerCase();
      if (okl && !allKeys.includes(okl) && overlays[ok] && typeof overlays[ok] === 'object') {
        allKeys.push(okl);
      }
    }
  }
  for (const k of allKeys) {
    const built = buildOne(k);
    if (built) all[k] = built;
  }
  return all;
}
window.getEffectiveProviderCatalog = getEffectiveProviderCatalog;

export function getAutomatedProviderIds() {
  const cat = getEffectiveProviderCatalog() || {};
  return Object.keys(cat).filter(k => {
    const kl = String(k || '').toLowerCase();
    return kl && kl !== 'custom' && kl !== 'manual' && kl !== 'static';
  });
}
window.getAutomatedProviderIds = getAutomatedProviderIds;

export function getProviderMeta(id) {
  const k = String(id || '').trim().toLowerCase();
  if (!k) return null;
  return getEffectiveProviderCatalog(k);
}
window.getProviderMeta = getProviderMeta;

export function providerSupportsPools(id) {
  const m = getProviderMeta(id);
  return Boolean(m?.supports_pools);
}
window.providerSupportsPools = providerSupportsPools;

export function getAllowedGateModes(provId, serverGroup = 'standard') {
  const p = String(provId ?? state?.status?.provider ?? state?.settings?.provider ?? '').trim().toLowerCase();
  if (!p || ['custom', 'manual', 'static'].includes(p)) return ['custom'];
  const rawGrp = String(serverGroup || 'standard').trim().toLowerCase();
  const g = rawGrp === 'double' ? 'double_vpn' : rawGrp;
  if (g === 'dedicated') return ['dedicated', 'custom'];
  const meta = getProviderMeta(p);
  const hasPools = Boolean(providerSupportsPools(p));
  const isPoolOnlyStd = Boolean(meta?.poolOnlyStandard);
  if (meta?.group_gate_modes && Array.isArray(meta.group_gate_modes[g]) && meta.group_gate_modes[g].length > 0) {
    const grpModes = meta.group_gate_modes[g].map(m => String(m).trim().toLowerCase()).filter(Boolean);
    if (!grpModes.includes('pool') || hasPools) {
      return grpModes;
    }
    const filtered = grpModes.filter(m => m !== 'pool');
    return filtered.length > 1 ? filtered : ['server', 'manual', 'custom'];
  }
  if (g === 'standard' && hasPools) {
    return isPoolOnlyStd ? ['pool', 'custom'] : ['pool', 'server', 'manual', 'custom'];
  }
  return ['server', 'manual', 'custom'];
}
window.getAllowedGateModes = getAllowedGateModes;

export function providerSupportsTokens(id) {
  const m = getProviderMeta(id);
  return Boolean(m?.supports_tokens);
}
window.providerSupportsTokens = providerSupportsTokens;

export function providerSupportsOpenVpn(id) {
  const m = getProviderMeta(id);
  if (!m) return true;
  return m.supportsOpenVpn !== undefined ? Boolean(m.supportsOpenVpn) : Boolean(m.ovpnSupported);
}
window.providerSupportsOpenVpn = providerSupportsOpenVpn;

export function providerSupportsPortForwarding(id) {
  const k = String(id || '').trim().toLowerCase();
  if (k === 'custom' || k === 'manual' || k === 'static') return true;
  return Boolean(getProviderMeta(k)?.portForward);
}
window.providerSupportsPortForwarding = providerSupportsPortForwarding;

export function getProviderDefaultPort(id) {
  const m = getProviderMeta(id);
  return Number(m?.defaultPort || COCKPIT_DEFAULTS?.WG_PORT || 51820);
}
window.getProviderDefaultPort = getProviderDefaultPort;

export function renderProviderServiceAdvisoryBanner(providerId, context = 'general') {
  const pKey = String(providerId || state?.wizard?.provider || state?.status?.provider || state?.settings?.provider || '').toLowerCase();
  if (!pKey || ['custom', 'manual', 'static'].includes(pKey)) return '';
  const meta = getEffectiveProviderCatalog(pKey);
  if (!meta) return '';
  const alerts = [];
  if (meta.status === 'unavailable' || meta.status === 'discontinued' || meta.status === 'deprecated' || meta.status === 'advisory' || meta.notice_message) {
    const isUnavail = meta.status === 'unavailable' || meta.status === 'discontinued';
    alerts.push({
      severity: isUnavail ? 'coral' : 'amber',
      badge: isUnavail ? '🚨 SERVICE UNAVAILABLE' : '⚠️ SERVICE ADVISORY',
      title: meta.notice_title || `${meta.name} Service Notice`,
      message: meta.notice_message || `${meta.name} currently has an active service status advisory (${meta.status}).`,
      url: meta.notice_url
    });
  }
  const curGrp = String(state?.wizard?.serverGroup || state?.status?.server_group || state?.settings?.server_group || 'standard').toLowerCase();
  const grpNotice = meta.group_notices?.[curGrp];
  if (grpNotice && (grpNotice.reason || grpNotice.message)) {
    alerts.push({
      severity: 'amber',
      badge: '⚠️ GROUP NOTICE',
      title: `${meta.name} Server Group Notice (${curGrp.toUpperCase()})`,
      message: grpNotice.reason || grpNotice.message,
      url: /^https:\/\//i.test(String(grpNotice.url || '')) ? String(grpNotice.url) : ''
    });
  }
  const curGate = String(state?.wizard?.gateSelect || state?.status?.gate_select || state?.settings?.gate_select || '').toLowerCase();
  const gateNotice = meta.gate_notices?.[curGate];
  if (gateNotice && (gateNotice.reason || gateNotice.message)) {
    alerts.push({
      severity: 'amber',
      badge: '⚠️ GATE MODE NOTICE',
      title: `${meta.name} Gate Mode Notice (${curGate.toUpperCase()})`,
      message: gateNotice.reason || gateNotice.message,
      url: /^https:\/\//i.test(String(gateNotice.url || '')) ? String(gateNotice.url) : ''
    });
  }
  if (alerts.length === 0) return '';
  return alerts.map(a => {
    const borderCol = a.severity === 'coral' ? 'var(--status-coral)' : 'var(--status-amber)';
    const bgCol = a.severity === 'coral' ? 'rgba(239, 68, 68, 0.12)' : 'rgba(245, 158, 11, 0.12)';
    return `
      <div class="card provider-advisory-banner" style="margin: 10px 0; padding: 12px 16px; background: ${bgCol}; border: 1.5px solid ${borderCol}; border-radius: var(--radius-sm); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; text-align: left;">
        <div style="flex: 1 1 300px;">
          <div style="font-size: 12.5px; font-weight: 800; color: ${borderCol}; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>${a.badge}</span>
            <span>${escapeHtml(a.title)}</span>
          </div>
          <div style="font-size: 11.5px; color: var(--text-main); margin-top: 3px; line-height: 1.45;">
            ${escapeHtml(a.message)}
          </div>
        </div>
        ${a.url ? `
          <a href="${escapeHtml(a.url)}" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="text-decoration: none; font-size: 11px; font-weight: 800; padding: 6px 12px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); white-space: nowrap;">
            🔗 Read Official Notice ↗
          </a>
        ` : ''}
      </div>
    `;
  }).join('');
}
window.renderProviderServiceAdvisoryBanner = renderProviderServiceAdvisoryBanner;

export function normalizeVaultProviderRows(vaultStatus = {}) {
  const vStatus = vaultStatus || {};
  const vList = Array.isArray(vStatus.providers)
    ? vStatus.providers
    : (Array.isArray(vStatus.vault) ? vStatus.vault : null);
  const fallbackList = getAutomatedProviderIds().map(k => {
    const meta = getProviderMeta(k);
    const brand = PROVIDER_BRAND_CATALOG[k];
    return {
      provider: k,
      name: brand?.label || meta?.name || k.toUpperCase(),
      supports_tokens: Boolean(meta?.supports_tokens ?? brand?.supportsTokens),
      stored: false,
      has_token: false
    };
  });
  return (vList && vList.length > 0 ? vList : fallbackList).map(item => {
    const pKey = String(item.provider || item.key || item.id || '').toLowerCase();
    const brand = PROVIDER_BRAND_CATALOG[pKey];
    const meta = getProviderMeta(pKey);
    const rawLabel = brand?.label || meta?.name || String(item.name || item.label || pKey.toUpperCase()).replace(/\s*Provider API Adapter$/i, '');
    const supTokens = Boolean(item.supports_tokens ?? meta?.supports_tokens ?? brand?.supportsTokens);
    return {
      key: pKey,
      label: rawLabel,
      icon: brand?.icon || meta?.icon || '🔐',
      stored: Boolean(item.stored || item.has_key),
      supportsTokens: supTokens,
      hasToken: Boolean(item.has_token),
      authSecretLabel: String(item.auth_secret_label || item.authSecretLabel || meta?.authSecretLabel || brand?.authSecretLabel || (supTokens ? 'Access Token' : '')),
      authSecretShort: String(item.auth_secret_short || item.authSecretShort || meta?.authSecretShort || brand?.authSecretShort || (supTokens ? 'Token' : '')),
      authSecretHint: String(item.auth_secret_hint || item.authSecretHint || meta?.authSecretHint || brand?.authSecretHint || '')
    };
  });
}
window.normalizeVaultProviderRows = normalizeVaultProviderRows;

export function renderInboundNatNoticeBanner(serverState = state.server, focusMeshInPlace = false) {
  const s = serverState || {};
  const rg = s.remote_guard || {};
  const natStatus = String(rg.wan_posture || rg.wan_nat_status || 'public').toUpperCase();
  const natIp = rg.wan_ip || rg.wan_device_ip || s.endpoint || 'Auto';
  const isServerOn = Boolean(s.enabled || s.active || state.status?.wg_server_active || state.status?.server_enabled || state.status?.server_running);
  const postureStr = String(s.nat_posture || rg.wan_posture || rg.wan_nat_status || natStatus).toLowerCase();
  const isCgnat = postureStr.includes('cgnat') || natStatus === 'CGNAT';
  const isDoubleNat = !isCgnat && (postureStr.includes('double') || natStatus === 'DOUBLE_NAT');
  if (!isServerOn || (!isCgnat && !isDoubleNat)) return '';
  const hasLivePeerHandshake = Array.isArray(s.clients) && s.clients.some(c =>
    c && c.enabled !== false && ((Number(c.latest_handshake ?? -1) >= 0) || Number(c.rx_bytes || 0) > 0)
  );
  const isPfVerified = Boolean(s.upstream_pf_verified || rg.upstream_pf_verified || hasLivePeerHandshake);
  const srvPort = s.port || COCKPIT_DEFAULTS?.SERVER_PORT || 51821;
  const fbPort = Number(rg.fallback_port ?? COCKPIT_DEFAULTS?.FALLBACK_HTTPS_PORT ?? 443);
  const meshOnClick = focusMeshInPlace
    ? `const el = window.getActiveEl?.('rg-sel-mesh-failover') || document.getElementById('rg-sel-mesh-failover'); if (el) { el.focus(); el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }`
    : `window.openCardPopup('server-remote-guard', '#rg-sel-mesh-failover')`;
  if (isDoubleNat && isPfVerified) {
    return `
      <div class="card" style="margin-bottom: 14px; padding: 10px 16px; background: rgba(16, 185, 129, 0.10); border: 1.5px solid rgba(16, 185, 129, 0.45); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
        <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
          <span class="badge-pass" style="font-size: 11px; padding: 3px 9px;">🟢 UPSTREAM PORT FORWARD VERIFIED</span>
          <span style="font-size: 12px; color: var(--text-main);">
            Upstream gateway (<code>${escapeHtml(natIp)}</code>) is forwarding inbound WireGuard® UDP <code>:${escapeHtml(String(srvPort))}</code>${fbPort > 0 && fbPort !== Number(srvPort) ? ` &amp; fallback <code>:${escapeHtml(String(fbPort))}</code>` : ''} to this router${s.endpoint ? ` (Public <code>${escapeHtml(s.endpoint)}</code>)` : ''}.
          </span>
        </div>
        <button type="button" class="hud-toggle-btn" onclick="${meshOnClick}" style="color: var(--accent-cyan); font-weight: 700; font-size: 11px; padding: 4px 10px;">
          🛫 Away Mode &amp; Mesh Options
        </button>
      </div>
    `;
  }
  return `
    <div class="card" style="margin-bottom: 14px; padding: 12px 16px; background: rgba(245, 158, 11, 0.12); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
      <div>
        <div style="font-size: 13px; font-weight: 800; color: var(--status-amber);">
          ${isCgnat ? '⚠️ Inbound Access Notice: Carrier-Grade NAT (CGNAT) Detected' : '🟡 Inbound Access Notice: Double-NAT Topology Detected'}
        </div>
        <div style="font-size: 12px; color: var(--text-main); margin-top: 3px; max-width: 580px;">
          ${isCgnat
            ? `Your ISP assigns an unroutable IP (${escapeHtml(natIp)} / 100.64.x.x CGNAT) and ignores UPnP port-mapping requests. Incoming WireGuard® handshakes cannot reach this router over IPv4 without an outbound Mesh tunnel (Tailscale® / ZeroTier®) or routable IPv6.`
            : `Your router's WAN port is behind an upstream modem/gateway (${escapeHtml(natIp)}). Inbound WireGuard® handshakes require UPnP port forwarding or a static port forward on your upstream modem.`}
        </div>
      </div>
      <div style="display: flex; gap: 8px; flex-wrap: wrap;">
        ${isCgnat ? `
        <span style="font-size: 11px; color: var(--text-dim); align-self: center; padding: 4px 8px;">UPnP unavailable under CGNAT — use Mesh or IPv6</span>
        ` : `
        <button type="button" class="hud-toggle-btn" onclick="window.saveRemoteGuardUI({ upnp: true })" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">
          🔌 Attempt UPnP Port Mapping
        </button>
        `}
        <button type="button" class="hud-toggle-btn" onclick="${meshOnClick}" style="background: var(--status-amber); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
          🕸️ Configure Mesh Backup
        </button>
      </div>
    </div>
  `;
}
window.renderInboundNatNoticeBanner = renderInboundNatNoticeBanner;

export function renderCabinSealLockBanner() {
  return `
    <div id="cockpit-cabinseal-lock-banner" class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
      <div>
        <div style="font-size: 14px; font-weight: 800; color: var(--status-coral);">🔒 Cabin Seal (Kill Switch) Traffic Lock Active</div>
        <div class="u-text-sm-main-mt3">🔒 Cabin Seal (STRICT) is actively blocking unencrypted LAN internet while the VPN tunnel is disconnected (Zero Leaks).</div>
      </div>
      <div class="u-flex-wrap-gap8">
        <button type="button" class="hud-toggle-btn" onclick="window.toggleTunnel()" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 16px;">🛫 Reconnect VPN</button>
        <button type="button" class="hud-toggle-btn" onclick="window.toggleKillSwitch()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); font-weight: 700; padding: 7px 14px;">🔓 Temporarily Unseal</button>
        <button type="button" class="hud-toggle-btn" onclick="typeof window.toggleCaptivePortalAssistUI === 'function' ? window.toggleCaptivePortalAssistUI('start', 5) : window.openCardPopup('settings-card-network')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px;">🏨 5-Min Captive Portal Assist</button>
      </div>
    </div>
  `;
}
window.renderCabinSealLockBanner = renderCabinSealLockBanner;

const HELP_TOPIC_TO_MENU = Object.freeze({
  'servers': 'servers-gate',
  'configs': 'configs-list',
  'ovpn-engine': 'ovpn-engine',
  'split-tunnel-devices': 'split-devices',
  'split-tunnel-domains': 'split-domains',
  'split-interfaces': 'split-interfaces',
  'leak-audit': 'leak-audit',
  'server-mode': 'server-hangar',
  'server-remote-guard': 'server-remote-guard',
  'workload-optimizer': 'settings-workload',
  'mtu-prober': 'settings-mtu',
  'dns-race': 'settings-dns-race',
  'keys': 'settings-vault',
  'speedtest': 'speedtest-main',
  'bottleneck-analyzer': 'speedtest-bottleneck',
  'diagnostics': 'diag-logs',
  'notifications': 'notif-engine',
  'backup': 'backup-main'
});

export function renderConnectedCardsHelpBox(topicKey) {
  const menuKey = HELP_TOPIC_TO_MENU[topicKey] || topicKey;
  const relIds = RELATED_CARD_MENUS[menuKey] || [];
  if (!relIds.length) return '';
  return `
    <div class="help-tier-box" style="margin-top: 14px;">
      <div class="help-tier-title">🔗 Connected Cards &amp; In-Place Shortcuts</div>
      <div class="u-card-sub-mb8">Open related configuration cards right where you are without leaving your current screen:</div>
      <div class="help-connected-pills">
        ${relIds.map(cid => {
          const m = CARD_POPUP_META[cid];
          return m ? `<button type="button" class="help-popup-btn" onclick="window.openPopupFromHelp('${escapeJsAttr(cid)}')">🪟 ${escapeHtml(m.title)}</button>` : '';
        }).join('')}
      </div>
    </div>
  `;
}
window.renderConnectedCardsHelpBox = renderConnectedCardsHelpBox;

// ---------------------------------------------------------------------------
// Contextual Related-Cards Quick-Menu (⋮) & In-Place Card Popup Metadata
// ---------------------------------------------------------------------------
export const CARD_POPUP_META = {
  'servers-gate':        { icon: '🌐', title: 'Select Destination Flight Gate', subtitle: 'Search by country, city, 3-letter airport code (225+ built-in), or custom alias', route: 'servers', helpTopic: 'servers', actionOnly: true },
  'settings-aliases':    { icon: '🏷️', title: 'Custom Destination Aliases', subtitle: 'Add or remove shortcuts like home, work, hq, or branch', route: 'settings', helpTopic: 'settings-aliases' },
  'settings-core':       { icon: '🛫', title: 'Primary Tunnel, Provider & Failover Routing', subtitle: 'Provider automation, Cabin Seal Kill Switch, Gate selection mode, and Warm Standby failover target', route: 'settings', helpTopic: 'settings-core' },
  'settings-card-network': { icon: '🌐', title: 'Network, DNS, MTU & Hardware Interface', subtitle: 'Packet framing, NAT keepalive, tunnel DNS resolvers, IPv6 leak policy, WAN tethering & Captive Portal Assist', route: 'settings', helpTopic: 'settings-card-network' },
  'settings-card-shield':  { icon: '🛡️', title: 'Threat Shield, RAM Budget & Daily Flight Schedule', subtitle: 'Zero-flash RAM malware/ad/family filtering, router memory safety ceiling, and daily VPN schedule windows', route: 'settings', helpTopic: 'settings-card-shield' },
  'settings-card-stealth': { icon: '🕵️', title: 'Travel, Privacy Standby & Anti-DPI Suite', subtitle: 'Encrypted System Capsule, Secondary Privacy Login, Physical 3-Press Button, Stealth Anti-DPI & Discreet Mode', route: 'settings', helpTopic: 'settings-card-stealth' },
  'settings-card-appearance': { icon: '🎨', title: 'Cockpit Theme, Language & Onboarding Wizard', subtitle: 'Customize color themes, switch between 19 regional & RTL languages, or re-run the setup wizard', route: 'settings', helpTopic: 'settings-card-appearance' },
  'settings-workload':   { icon: '🎯', title: 'VPN Workload Optimizer & Flight Profile Advisor', subtitle: 'Tune speed, latency, and CPU balance for streaming, gaming, P2P, or privacy', route: 'diagnostics', helpTopic: 'workload-optimizer', actionOnly: true },
  'settings-mtu':        { icon: '📏', title: 'Auto-MTU & Double-NAT Path Prober', subtitle: 'Automatically probe the largest packet size that passes without splitting across your internet & VPN', route: 'diagnostics', helpTopic: 'mtu-prober', actionOnly: true },
  'settings-dns-race':   { icon: '⚡', title: 'Customizable DNS Resolver Speed Race', subtitle: 'Benchmark tunnel DNS lookup latency and manage custom resolvers', route: 'diagnostics', helpTopic: 'dns-race' },
  'settings-advanced':   { icon: '🔬', title: 'Advanced VPN & Kernel Avionics', subtitle: 'Custom ports, DNS redirect, encrypted DNS shields, pre-shared keys, and packet tuning', route: 'settings', helpTopic: 'settings-advanced' },
  'settings-portforward':{ icon: '⚡', title: 'VPN Automated Port Forwarding', subtitle: 'Proton NAT-PMP & PIA API lease manager and LAN target redirect', route: 'settings', helpTopic: 'settings-portforward' },
  'settings-vault':      { icon: '🔐', title: 'Hardware Credential Vault', subtitle: 'Zero-exposure AES-256-CBC key & API token validation and replacement', route: 'settings', helpTopic: 'keys', actionOnly: true },
  'server-remote-guard': { icon: '🛫', title: 'Remote Management Guard (Away Mode) & Mesh', subtitle: 'Away Mode lockout protection, backup port :443, UPnP port mapping, and Tailscale® / ZeroTier®', route: 'server-mode', helpTopic: 'server-remote-guard' },
  'server-profile-cfg':  { icon: '🛩️', title: 'Remote Client Profile & Routing Policy', subtitle: 'Configure remote client routing, DNS, DDNS, ports, and client peers', route: 'server-mode', helpTopic: 'server-profile-cfg' },
  'split-devices':       { icon: '📱', title: 'Connected LAN Device Split-Tunneling', subtitle: 'Route designated LAN devices or subnets directly over physical WAN', route: 'split-tunnel', helpTopic: 'split-tunnel-devices' },
  'split-presets':       { icon: '🌳', title: '1-Click App & Domain Presets', subtitle: 'Select streaming, banking, AI, or gaming groups, apps, and domains directly in a 3-level tree', route: 'split-tunnel', helpTopic: 'split-presets' },
  'split-domains':       { icon: '🔀', title: 'Custom Domain & App Bypass & VPN vs. WAN Checker', subtitle: 'Discover app domains, test VPN vs. WAN latency, and route domains via WAN', route: 'split-tunnel', helpTopic: 'split-tunnel-domains' },
  'split-interfaces':    { icon: '📶', title: 'Network Interface & Wi-Fi Bypass', subtitle: 'Bypass an entire guest Wi-Fi SSID, VLAN, or physical interface direct to WAN', route: 'split-tunnel', helpTopic: 'split-interfaces', actionOnly: true },
  'qs-provider-wizard':  { icon: '🧭', title: '3-Step Provider, Key & First-Flight Wizard', subtitle: 'Guided onboarding wizard for provider selection, Hardware Vault key entry, and first flight', route: 'quick-setup', helpTopic: 'qs-provider-wizard', actionOnly: true },
  'maint-autopilot':     { icon: '✈️', title: 'Autopilot & Warm Standby', subtitle: 'Configure Autopilot health checks, standby failover pin, and cron schedules', route: 'maintenance', helpTopic: 'maint-autopilot' },
  'maint-firewall':      { icon: '🔥', title: 'Firewall & Kill-Switch Audit', subtitle: 'Rebuild Kill Switch firewall rules, clear stale connections, or safely reset firewall', route: 'maintenance', helpTopic: 'maint-firewall', actionOnly: true },
  'maint-repair':        { icon: '🛠️', title: 'Self-Healing Repair Wizard & Network Restart', subtitle: 'Run the 5-step connection & firewall repair audit or bounce router networking', route: 'maintenance', helpTopic: 'maint-repair', actionOnly: true },
  'notif-engine':        { icon: '🔔', title: 'Push & Email Alerts', subtitle: 'Real-time ntfy.sh™, Discord®, Telegram®, Webhook & Away Mode alerts', route: 'notifications', helpTopic: 'notif-engine' },
  'diag-support-debug':  { icon: '🩺', title: 'Pre-Support System Self-Analyzer & Flight Recorder', subtitle: 'Run the 12-point health check or capture a private, redacted diagnostic report', route: 'diagnostics', helpTopic: 'diag-support-debug', actionOnly: true },
  'ovpn-engine':         { icon: '⚡', title: 'Outbound Protocol Engine (WireGuard® & OpenVPN®)', subtitle: 'Switch active outbound protocol (WireGuard® vs. OpenVPN® UDP / TCP :443), manage .ovpn profiles, and arm Stealth TCP :443 auto-failover', route: 'configs', helpTopic: 'ovpn-engine' },
  'software-updates':    { icon: '⬆️', title: 'Software Version & Update Mode', subtitle: 'Installed version, 1-click update & reload, and Automatic vs. Manual updates', route: 'maintenance', helpTopic: 'software-updates' },
  'settings-report-cleanup': { icon: '🧹', title: 'Diagnostic Reports & Temp File Cleanup (/tmp RAM)', subtitle: 'Configure automatic retention schedule or clean up generated support reports, trace logs & temp files on demand', route: 'settings', helpTopic: 'settings-report-cleanup' },
  'speedtest-main':      { icon: '⚡', title: 'Real-Time Tunnel Speedometer & Latency', subtitle: 'Benchmark live download/upload throughput and round-trip ping latency in place', route: 'speedtest', helpTopic: 'speedtest', actionOnly: true },
  'speedtest-bottleneck': { icon: '⚖️', title: 'ISP WAN vs. VPN Bottleneck Analyzer', subtitle: 'Compare Direct ISP WAN vs. VPN Tunnel throughput and router CPU encryption load', route: 'speedtest', helpTopic: 'bottleneck-analyzer', actionOnly: true },
  'leak-audit':          { icon: '🛡️', title: '5-Vector Security & Leak Audit', subtitle: 'Verify Public IPv4, DNS Resolver, IPv6, Cabin Seal Kill Switch & UPnP in place', route: 'leak-test', helpTopic: 'leak-audit', actionOnly: true },
  'diag-usage':          { icon: '📈', title: 'Bandwidth Accounting & Latency Trend', subtitle: 'View today/monthly data transfer, rolling latency graph, and daily usage in place', route: 'diagnostics', helpTopic: 'diag-usage', actionOnly: true },
  'maint-cron':          { icon: '⏰', title: 'Scheduled Maintenance (Cron) & Cache Sync', subtitle: 'Configure Autopilot & Server Cache cron intervals or rebuild caches in place', route: 'maintenance', helpTopic: 'maint-cron' },
  'backup-main':         { icon: '💾', title: 'Configuration Backup & Restore Snapshots', subtitle: 'Create, download, upload, or restore full WGOPilot™ configuration snapshots in place', route: 'backup', helpTopic: 'backup', actionOnly: true }
};

export const RELATED_CARD_MENUS = {
  'cockpit-flight-deck':   ['settings-core', 'settings-card-network', 'split-devices', 'split-domains', 'maint-autopilot', 'server-remote-guard', 'ovpn-engine'],
  'cockpit-gateway':       ['settings-core', 'settings-aliases', 'maint-autopilot', 'leak-audit', 'speedtest-main', 'settings-workload', 'ovpn-engine'],
  'cockpit-controls':      ['settings-core', 'settings-card-network', 'split-devices', 'split-domains', 'settings-advanced', 'server-remote-guard', 'ovpn-engine', 'settings-workload', 'maint-autopilot'],
  'servers-gate':          ['settings-aliases', 'settings-core', 'maint-autopilot', 'settings-vault'],
  'servers-city-picker':   ['settings-aliases', 'settings-core', 'maint-autopilot', 'settings-vault'],
  'configs-dropzone':      ['ovpn-engine', 'settings-core', 'maint-autopilot', 'settings-vault'],
  'configs-list':          ['ovpn-engine', 'settings-core', 'maint-autopilot', 'settings-vault'],
  'ovpn-engine':           ['settings-core', 'maint-autopilot', 'settings-vault'],
  'split-devices':         ['split-domains', 'split-presets', 'split-interfaces', 'settings-advanced', 'settings-core'],
  'split-presets':         ['split-domains', 'split-devices', 'split-interfaces', 'settings-workload'],
  'split-domains':         ['split-presets', 'split-devices', 'split-interfaces', 'settings-dns-race'],
  'split-interfaces':      ['split-devices', 'split-domains', 'settings-card-network', 'settings-advanced'],
  'leak-audit':            ['settings-core', 'settings-card-network', 'settings-advanced', 'settings-dns-race'],
  'server-hangar':         ['server-remote-guard', 'server-profile-cfg', 'notif-engine', 'settings-core'],
  'server-remote-guard':   ['server-profile-cfg', 'notif-engine', 'settings-core'],
  'server-profile-cfg':    ['server-remote-guard', 'notif-engine', 'settings-core'],
  'settings-core':         ['settings-card-network', 'settings-vault', 'settings-aliases', 'maint-autopilot', 'settings-advanced', 'software-updates', 'settings-report-cleanup', 'server-remote-guard'],
  'settings-card-network': ['settings-core', 'settings-mtu', 'settings-dns-race', 'settings-workload', 'settings-advanced', 'split-domains'],
  'settings-card-shield':  ['maint-firewall', 'maint-cron', 'settings-advanced', 'split-domains'],
  'settings-card-stealth': ['ovpn-engine', 'settings-card-network', 'settings-vault', 'notif-engine', 'backup-main', 'settings-advanced'],
  'settings-card-appearance': ['qs-provider-wizard', 'software-updates', 'settings-core', 'backup-main'],
  'software-updates':      ['settings-core', 'settings-report-cleanup', 'maint-autopilot', 'maint-cron', 'backup-main'],
  'settings-report-cleanup': ['diag-support-debug', 'settings-core', 'maint-autopilot', 'backup-main'],
  'settings-workload':     ['settings-mtu', 'settings-dns-race', 'settings-advanced', 'split-domains'],
  'settings-mtu':          ['settings-card-network', 'settings-core', 'settings-advanced', 'settings-workload'],
  'settings-dns-race':     ['settings-card-network', 'settings-core', 'settings-advanced', 'split-domains'],
  'settings-advanced':     ['settings-core', 'settings-card-network', 'settings-workload', 'split-devices', 'server-remote-guard'],
  'settings-portforward':  ['settings-vault', 'settings-workload', 'settings-advanced'],
  'settings-aliases':      ['settings-core', 'maint-autopilot', 'settings-vault'],
  'settings-vault':        ['settings-core', 'settings-advanced', 'maint-autopilot'],
  'speedtest-main':        ['speedtest-bottleneck', 'diag-usage', 'settings-workload', 'settings-mtu', 'settings-dns-race', 'settings-core'],
  'speedtest-bottleneck':  ['speedtest-main', 'diag-usage', 'settings-workload', 'settings-mtu', 'settings-core'],
  'speedtest-regional':    ['speedtest-main', 'speedtest-bottleneck', 'settings-aliases', 'maint-autopilot', 'settings-workload'],
  'diag-usage':            ['speedtest-main', 'settings-workload', 'settings-mtu', 'settings-core'],
  'diag-support-debug':    ['settings-report-cleanup', 'settings-core', 'settings-vault', 'settings-mtu', 'maint-autopilot'],
  'diag-healthcard':       ['settings-vault', 'diag-support-debug', 'settings-core'],
  'diag-checklist':        ['settings-core', 'settings-advanced', 'diag-support-debug'],
  'diag-logs':             ['diag-support-debug', 'settings-report-cleanup', 'maint-autopilot', 'notif-engine', 'settings-core'],
  'diag-compliance':       ['leak-audit', 'maint-firewall', 'settings-advanced', 'settings-vault', 'settings-core'],
  'diag-prometheus':       ['settings-core', 'settings-advanced', 'notif-engine'],
  'maint-autopilot':       ['software-updates', 'settings-core', 'settings-advanced', 'notif-engine', 'server-remote-guard'],
  'maint-standby':         ['maint-autopilot', 'settings-core', 'settings-aliases', 'notif-engine'],
  'maint-firewall':        ['settings-core', 'settings-card-network', 'settings-advanced', 'split-devices'],
  'maint-cron':            ['software-updates', 'maint-autopilot', 'settings-core', 'notif-engine'],
  'maint-repair':          ['maint-firewall', 'diag-support-debug', 'software-updates', 'settings-core', 'settings-vault', 'backup-main'],
  'notif-engine':          ['server-remote-guard', 'maint-autopilot', 'settings-advanced'],
  'notif-matrix':          ['notif-engine', 'maint-autopilot', 'server-remote-guard', 'settings-core'],
  'backup-main':           ['software-updates', 'settings-core', 'settings-aliases', 'split-domains', 'settings-vault'],
  'quick-setup-overview':  ['split-presets', 'maint-autopilot', 'settings-card-shield', 'server-profile-cfg', 'notif-engine', 'settings-card-stealth', 'ovpn-engine', 'settings-portforward', 'diag-usage'],
  'qs-provider-wizard':    ['settings-core', 'settings-vault', 'servers-gate', 'ovpn-engine'],
  'qs-dial-home':          ['server-profile-cfg', 'server-remote-guard', 'notif-engine', 'settings-core'],
  'qs-self-healing':       ['maint-autopilot', 'maint-cron', 'settings-core', 'settings-advanced', 'notif-engine'],
  'qs-streaming-bypass':   ['split-presets', 'split-domains', 'split-devices', 'settings-advanced', 'settings-card-network'],
  'qs-family-shield':      ['settings-card-shield', 'settings-advanced', 'maint-cron', 'split-domains'],
  'qs-outage-alerts':      ['notif-engine', 'server-remote-guard', 'maint-autopilot', 'settings-core'],
  'qs-restricted-wifi':    ['settings-card-stealth', 'settings-card-network', 'settings-mtu', 'settings-advanced', 'ovpn-engine'],
  'qs-console-nat':        ['settings-portforward', 'settings-workload', 'split-devices', 'settings-advanced'],
  'qs-ovpn-fallback':      ['ovpn-engine', 'settings-vault', 'maint-autopilot', 'settings-card-stealth'],
  'qs-datacap-saver':      ['diag-usage', 'notif-engine', 'maint-autopilot', 'speedtest-main']
};

export function renderRelatedMenuBtn(menuKey) {
  if (state.cardPopup?.active && state.cardPopup?.renderingPopup) return '';
  const cardIds = RELATED_CARD_MENUS[menuKey] || RELATED_CARD_MENUS[String(menuKey || '').replace(/-card$/, '')];
  if (!cardIds || !cardIds.length) return '';
  return `
    <div class="card-related-wrap" onclick="event.stopPropagation();">
      <button type="button" class="card-related-btn" onclick="window.toggleRelatedMenu(this, event)" title="Related Cards — Open a related card in a quick popup without leaving this page">
        ⋮
      </button>
      <div class="card-related-menu" onclick="event.stopPropagation();">
        <div class="card-related-menu-header">🔗 Related Cards (Quick Popup)</div>
        ${cardIds.map(cid => {
          const m = CARD_POPUP_META[cid];
          if (!m) return '';
          return `
            <button type="button" class="card-related-item" onclick="event.stopPropagation(); window.openCardPopup('${escapeJsAttr(cid)}')">
              <span>${m.icon}</span>
              <span style="display: flex; flex-direction: column; min-width: 0;">
                <span style="font-weight: 700; line-height: 1.25;">${escapeHtml(m.title)}</span>
                <span style="font-size: 10.5px; color: var(--text-dim); font-weight: 500; white-space: normal; line-height: 1.25; margin-top: 1px;">${escapeHtml(m.subtitle)}</span>
              </span>
            </button>
          `;
        }).join('')}
      </div>
    </div>
  `;
}
window.renderRelatedMenuBtn = renderRelatedMenuBtn;

export function closeAllRelatedMenus() {
  document.querySelectorAll('.card-related-menu.open').forEach(el => el.classList.remove('open'));
}
window.closeAllRelatedMenus = closeAllRelatedMenus;

export function toggleRelatedMenu(btnEl, event) {
  if (event) event.stopPropagation();
  const wrap = btnEl?.closest('.card-related-wrap');
  const menu = wrap?.querySelector('.card-related-menu');
  if (!menu) return;
  const wasOpen = menu.classList.contains('open');
  closeAllRelatedMenus();
  if (!wasOpen) {
    menu.style.left = '0px';
    menu.style.top = '0px';
    menu.style.right = 'auto';
    menu.classList.add('open');
    const rect = btnEl.getBoundingClientRect();
    const vw = document.documentElement.clientWidth || window.innerWidth || 1024;
    const vh = document.documentElement.clientHeight || window.innerHeight || 768;
    const menuW = Math.min(menu.offsetWidth || 295, vw - 20);
    const menuH = Math.min(menu.offsetHeight || 280, vh - 20);

    // Auto-flip to right edge of ⋮ button if opening to the right would overflow viewport
    let left = rect.left;
    if (left + menuW > vw - 10) {
      left = rect.right - menuW;
    }
    left = Math.max(10, Math.min(left, vw - menuW - 10));

    // Auto-flip above ⋮ button if opening downward would overflow bottom of viewport
    let top = rect.bottom + 6;
    if (top + menuH > vh - 10 && rect.top - menuH - 6 >= 10) {
      top = rect.top - menuH - 6;
    }
    top = Math.max(10, Math.min(top, vh - menuH - 10));

    menu.style.left = `${Math.round(left)}px`;
    menu.style.top = `${Math.round(top)}px`;
  }
}
window.toggleRelatedMenu = toggleRelatedMenu;

document.addEventListener('click', closeAllRelatedMenus);
window.addEventListener('resize', closeAllRelatedMenus);
window.addEventListener('scroll', (e) => {
  if (e && e.target && e.target.closest && e.target.closest('.card-related-menu')) return;
  closeAllRelatedMenus();
}, true);

export function recordPopupUndo(label, undoFn) {
  if (state.cardPopup?.active && !state.cardPopup.cancelling && typeof undoFn === 'function') {
    state.cardPopup.undoStack.push({ label, undoFn });
  }
}


// ===========================================================================
// Global Interface Search (Top Bar) & Knowledge Base Search (Prev/Next/Wrap)
// ===========================================================================
export const INTERFACE_SEARCH_CATALOG = [
  {
    id: 'settings-report-cleanup',
    title: 'Diagnostic Reports & Temp File Cleanup (/tmp RAM)',
    category: 'Settings & Diagnostics',
    breadcrumb: 'Settings → Diagnostic Reports & Temp File Cleanup',
    desc: 'Configure automatic retention schedule (days/months) or clean up support reports, trace logs & temporary files on demand.',
    icon: '🧹',
    route: 'settings',
    cardId: 'settings-report-cleanup',
    focusElId: 'set-REPORT_CLEANUP_DAYS',
    primaryKeywords: ['cleanup', 'clean reports', 'temp files', 'report retention'],
    keywords: 'cleanup clean temp files support report trace ram retention delete clear'
  },
  {
    id: 'notif-ntfy',
    title: 'ntfy.sh™ Push Notifications',
    category: 'System & Alerts',
    breadcrumb: 'Push Notifications → ntfy.sh™ Push Settings',
    desc: 'Configure free mobile/desktop push alerts via ntfy.sh™ topic & server URL.',
    icon: '📢',
    route: 'notifications',
    cardId: 'notif-engine',
    notifService: 'ntfy',
    focusElId: 'notif-input-ntfy-topic',
    primaryKeywords: ['ntfy', 'ntfy.sh', 'ntfy topic'],
    keywords: 'ntfy ntfy.sh push notification topic mobile alert phone'
  },
  {
    id: 'notif-discord',
    title: 'Discord® Webhook Alerts',
    category: 'System & Alerts',
    breadcrumb: 'Push Notifications → Discord® Webhook Settings',
    desc: 'Send tunnel failover, WAN outage, and security alerts to a Discord® channel webhook.',
    icon: '💬',
    route: 'notifications',
    cardId: 'notif-engine',
    notifService: 'discord',
    focusElId: 'notif-input-discord-webhook',
    primaryKeywords: ['discord', 'discord webhook'],
    keywords: 'discord webhook channel notification alert'
  },
  {
    id: 'notif-telegram',
    title: 'Telegram® Bot Alerts',
    category: 'System & Alerts',
    breadcrumb: 'Push Notifications → Telegram Bot Settings',
    desc: 'Send automated router and VPN alerts via Telegram Bot Token and Chat ID.',
    icon: '✈️',
    route: 'notifications',
    cardId: 'notif-engine',
    notifService: 'telegram',
    focusElId: 'notif-input-tg-token',
    primaryKeywords: ['telegram', 'bot token', 'chat id'],
    keywords: 'telegram bot token chat id notification alert'
  },
  {
    id: 'notif-webhook',
    title: 'Custom Webhook & Dead-Man\'s Switch',
    category: 'System & Alerts',
    breadcrumb: 'Push Notifications → Generic Webhook & Dead-Man\'s Switch',
    desc: 'Configure JSON webhooks (Home Assistant, Slack, Gotify), alert cooldown, and Dead-Man\'s heartbeat URL.',
    icon: '🔔',
    route: 'notifications',
    cardId: 'notif-engine',
    notifService: 'generic',
    focusElId: 'notif-input-generic-url',
    primaryKeywords: ['deadman', 'dead-man', 'home assistant', 'gotify', 'webhook'],
    keywords: 'webhook json post home assistant slack gotify pushover deadman heartbeat throttle notification alert'
  },
  {
    id: 'cabin-seal-ks',
    title: 'Cabin Seal (Firewall Kill Switch)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Core WGOPilot Settings → Cabin Seal (Kill Switch)',
    desc: 'Strict firewall drop policy that blocks LAN-to-WAN internet leaks if the VPN tunnel drops.',
    icon: '🔒',
    route: 'settings',
    cardId: 'settings-core',
    focusElId: 'btn-settings-ks',
    primaryKeywords: ['kill switch', 'killswitch', 'cabin seal'],
    keywords: 'kill switch killswitch cabin seal firewall drop leak block'
  },
  {
    id: 'vault-credentials',
    title: 'Hardware Credential Vault (Keys & API Tokens)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Hardware Credential Vault',
    desc: 'AES-256-CBC encrypted storage for WireGuard® private keys, OpenVPN® credentials, and provider API tokens (NordVPN®, Mullvad®, Surfshark®, Proton VPN®, PIA®).',
    icon: '🔐',
    route: 'settings',
    cardId: 'settings-vault',
    primaryKeywords: ['vault', 'private key', 'api token', 'credentials'],
    keywords: 'vault private key api token secret credential encrypt nordvpn mullvad surfshark protonvpn pia'
  },
  {
    id: 'tunnel-dns',
    title: 'Tunnel DNS Resolver & Custom DNS',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Network, MTU, DNS & IPv6 → DNS',
    desc: 'Configure Provider VPN DNS, Cloudflare (1.1.1.1), Quad9 (9.9.9.9), or custom encrypted DNS resolvers.',
    icon: '🛡️',
    route: 'settings',
    cardId: 'settings-card-network',
    focusElId: 'set-DNS_MODE',
    primaryKeywords: ['dns', 'custom dns', 'cloudflare dns', 'quad9'],
    keywords: 'dns resolver custom cloudflare quad9 adguard nextdns peerdns'
  },
  {
    id: 'dns-shield-advanced',
    title: 'Force Router VPN DNS (Port 53 Hijack) & DoT/DoH Shield',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Advanced VPN & Kernel Avionics → DNS Shield',
    desc: 'Intercept hardcoded LAN DNS on Port 53 and block browser DoT (Port 853) / DoH bypasses.',
    icon: '🔒',
    route: 'settings',
    cardId: 'settings-advanced',
    focusElId: 'set-DNS_HIJACK',
    primaryKeywords: ['dns hijack', 'port 53', 'dot', 'doh', 'port 853'],
    keywords: 'dns hijack intercept port 53 dot doh port 853 canary private relay leak shield'
  },
  {
    id: 'dns-race',
    title: 'DNS Resolver Speed Race',
    category: 'Diagnostics & Speed',
    breadcrumb: 'Diagnostics & Recorder → DNS Resolver Speed Race',
    desc: 'Benchmarks live lookup speed across VPN DNS, Cloudflare, Quad9, Google, and custom resolvers and applies the fastest.',
    icon: '⚡',
    route: 'diagnostics',
    cardId: 'diag-dns-race',
    popupCardId: 'settings-dns-race',
    primaryKeywords: ['dns race', 'dns speed', 'fastest dns'],
    keywords: 'dns race speed benchmark fastest resolver lookup'
  },
  {
    id: 'mtu-mss',
    title: 'Tunnel MTU & TCP Frame MSS Clamping',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Network, MTU, DNS & IPv6 → Tunnel MTU & Frame MSS Clamping',
    desc: 'Set VPN tunnel packet size ceiling (1200–1500 bytes) and toggle TCP MSS clamping (mtu_fix) to prevent page freezes.',
    icon: '📏',
    route: 'settings',
    cardId: 'settings-card-network',
    focusElId: 'set-MTU',
    primaryKeywords: ['mtu', 'mss', 'mss clamping', 'mtu_fix', '1350', '1420'],
    keywords: 'mtu mss clamping packet size fragmentation ceiling 1350 1420 mtu_fix'
  },
  {
    id: 'mtu-probe',
    title: 'Auto-MTU & Double-NAT Path Prober',
    category: 'Diagnostics & Speed',
    breadcrumb: 'Diagnostics & Recorder → Auto-MTU & Double-NAT Path Prober',
    desc: 'Binary-searches the largest unfragmented packet size across your ISP and VPN tunnel and applies it in 1 click.',
    icon: '📐',
    route: 'diagnostics',
    cardId: 'diag-mtu',
    popupCardId: 'settings-mtu',
    focusElId: 'btn-probe-path-mtu',
    primaryKeywords: ['mtu probe', 'path mtu', 'pmtu', 'auto-mtu'],
    keywords: 'mtu probe path mtu pmtu auto-mtu binary search fragmentation test'
  },
  {
    id: 'ipv6-policy',
    title: 'IPv6 Policy (Block IPv6 or Dual-Stack Tunnel)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Network, MTU, DNS & IPv6 → IPv6 Policy',
    desc: 'Choose between Block IPv6 (IPv4-Only Seal), Dual-Stack VPN Tunnel (NAT66), or Native WAN.',
    icon: '🌐',
    route: 'settings',
    cardId: 'settings-card-network',
    focusElId: 'set-IPV6_MODE',
    primaryKeywords: ['ipv6', 'nat66', 'dual stack'],
    keywords: 'ipv6 nat66 ula dual stack v6 block policy'
  },
  {
    id: 'keepalive-setting',
    title: 'Persistent Keepalive Interval',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Network, MTU, DNS & IPv6 → Persistent Keepalive',
    desc: 'Configure seconds between WireGuard® NAT keepalive packets (default 25s).',
    icon: '💓',
    route: 'settings',
    cardId: 'settings-card-network',
    focusElId: 'set-KEEPALIVE',
    primaryKeywords: ['keepalive', 'persistent keepalive'],
    keywords: 'keepalive persistent nat timer interval 25'
  },
  {
    id: 'site-label',
    title: 'Router Site Label (Multi-Router ID)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Cockpit Theme, Language & Router Identity → Router Site Label',
    desc: 'Set a custom router name (e.g. Home, Cabin, Office-HQ) shown in the top-right badge and browser tab.',
    icon: '🏷️',
    route: 'settings',
    cardId: 'settings-card-appearance',
    focusElId: 'set-SITE_LABEL',
    primaryKeywords: ['site label', 'router name', 'router label'],
    keywords: 'site label router name title badge multi-router'
  },
  {
    id: 'time-format',
    title: 'Time Display Format (12-Hour AM/PM vs. 24-Hour Military)',
    category: 'Settings & Appearance',
    breadcrumb: 'Settings & Tuning → Cockpit Theme, Language & Router Identity → Time Display Format',
    desc: 'Switch schedule windows, logs, and status timestamps between 24-Hour Military Time (22:00 → 06:00) and 12-Hour AM/PM Time (10:00 PM → 6:00 AM).',
    icon: '🕒',
    route: 'settings',
    cardId: 'settings-card-appearance',
    focusElId: 'set-TIME_FORMAT',
    primaryKeywords: ['time format', '12-hour', '24-hour', 'am/pm', 'military time', 'clock format'],
    keywords: 'time format 12h 24h am pm military clock schedule hours display'
  },
  {
    id: 'led-manager',
    title: 'Router Status LED Tunnel Indicator',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Network, MTU, DNS & IPv6 → Status LED',
    desc: 'Bind a physical router LED to show VPN connection status (Solid or Pulse).',
    icon: '💡',
    route: 'settings',
    cardId: 'settings-card-network',
    focusElId: 'set-LED_DEVICE',
    primaryKeywords: ['led', 'status led', 'router light'],
    keywords: 'led light indicator blink pulse solid router lamp status'
  },
  {
    id: 'advanced-avionics',
    title: 'Advanced VPN & Kernel Avionics (Ports, PSK, QUIC, Rotation, Hooks)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Advanced VPN & Kernel Avionics',
    desc: 'Configure VPN tunnel Endpoint/Listen Port overrides, PresharedKey (PSK), QUIC block, key rotation, and PostUp/PostDown hooks.',
    icon: '🔬',
    route: 'settings',
    cardId: 'settings-advanced',
    focusElId: 'set-WG_ENDPOINT_PORT',
    primaryKeywords: ['listen port', 'endpoint port', 'preshared', 'psk', 'quic', 'postup', 'hooks', 'fwmark'],
    keywords: 'advanced endpoint port listen port preshared key psk fwmark metric quic rotation key rotation hooks postup postdown syslog'
  },
  {
    id: 'ttl-spoof',
    title: 'Outbound TTL / Hop-Limit Spoofing (5G / Hotspot Anti-Throttle)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Advanced VPN & Kernel Avionics → Outbound TTL Spoofing',
    desc: 'Normalize outbound packet TTL (64, 65, 128) to prevent cellular/hotspot carrier throttling.',
    icon: '📱',
    route: 'settings',
    cardId: 'settings-advanced',
    focusElId: 'set-TTL_SPOOF',
    primaryKeywords: ['ttl', 'ttl spoof', 'hop limit', 'hotspot'],
    keywords: 'ttl spoof hop limit 64 65 128 cellular 5g lte hotspot throttle'
  },
  {
    id: 'workload-optimizer',
    title: 'Workload & CPU Optimizer (SQM QoS / Packet Steering)',
    category: 'Settings & Security',
    breadcrumb: 'Diagnostics & Recorder → Workload & CPU Optimizer',
    desc: 'Tune router CPU packet steering, socket buffers, and CAKE/fq_codel SQM for Streaming, Gaming, Calls, or P2P.',
    icon: '🎯',
    route: 'diagnostics',
    cardId: 'diag-workload',
    popupCardId: 'settings-workload',
    primaryKeywords: ['workload', 'sqm', 'bufferbloat', 'packet steering', 'qos'],
    keywords: 'workload optimizer cpu sqm qos bufferbloat gaming streaming video calls p2p packet steering irq'
  },
  {
    id: 'port-forwarding',
    title: 'VPN Automated Port Forwarding (Proton NAT-PMP & PIA API)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → VPN Automated Port Forwarding',
    desc: 'Automatically request and renew an inbound VPN port via NAT-PMP/PIA and forward it to a LAN device.',
    icon: '⚡',
    route: 'settings',
    cardId: 'settings-portforward',
    focusElId: 'pf-target-ip',
    primaryKeywords: ['port forward', 'port forwarding', 'nat-pmp', 'natpmp'],
    keywords: 'port forward forwarding nat-pmp natpmp inbound port p2p torrent plex'
  },
  {
    id: 'custom-aliases',
    title: 'Custom Destination Aliases (Shortcuts)',
    category: 'Settings & Security',
    breadcrumb: 'Settings & Tuning → Custom Destination Aliases',
    desc: 'Create custom short names (e.g. home, work, hq) mapped to any city and country code.',
    icon: '🏷️',
    route: 'settings',
    cardId: 'settings-aliases',
    focusElId: 'alias-name',
    primaryKeywords: ['alias', 'aliases', 'shortcut'],
    keywords: 'alias aliases shortcut custom city code iata airport'
  },
  {
    id: 'inbound-wg-server',
    title: 'Local Inbound Home VPN Server & QR Codes (for WireGuard®)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Inbound Server (Hangar) → Client Peers & Routing Policy',
    desc: 'Host your own private VPN server (for WireGuard®) to dial home securely from phones/laptops with instant QR codes.',
    icon: '🛩️',
    route: 'server-mode',
    cardId: 'server-profile-cfg',
    focusElId: 'srv-select-routing',
    primaryKeywords: ['inbound server', 'wgserver', 'home vpn', 'qr code', 'double-hop'],
    keywords: 'inbound server wgserver home vpn road warrior qr code client peer phone laptop double hop site-to-site'
  },
  {
    id: 'remote-guard',
    title: 'Remote Management Guard (Away Mode) & Mesh Backup (for Tailscale® / ZeroTier®)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Inbound Server (Hangar) → Remote Management Guard (Away Mode)',
    desc: 'Anti-lockout travel watchdog with secondary UDP :443 fallback port and 1-click mesh backup (Tailscale® / ZeroTier®).',
    icon: '🛫',
    route: 'server-mode',
    cardId: 'server-remote-guard',
    focusElId: 'rg-input-primary-port',
    primaryKeywords: ['remote guard', 'away mode', 'tailscale', 'zerotier', 'mesh'],
    keywords: 'remote guard away mode anti-lockout mesh backup tailscale zerotier cgnat travel'
  },
  {
    id: 'select-destination',
    title: 'Select Destination (Countries, Cities & Gate Mode)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Control → Select Destination',
    desc: 'Browse countries, cities, 3-letter airport codes, Dedicated IP, Double VPN, Onion, and P2P server groups.',
    icon: '🌐',
    route: 'servers',
    focusElId: 'dest-search-input',
    primaryKeywords: ['destination', 'country', 'city', 'dedicated ip', 'double vpn', 'onion'],
    keywords: 'select destination country city airport iata gate mode pool server manual dedicated ip double vpn onion'
  },
  {
    id: 'tunnel-configs',
    title: 'Tunnel Configs (.conf & .ovpn Dropzone)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Control → Config Files (.conf / .ovpn)',
    desc: 'Upload, view, activate, or arm standby failover for WireGuard® .conf and OpenVPN® .ovpn profiles.',
    icon: '📁',
    route: 'configs',
    cardId: 'configs-list',
    primaryKeywords: ['.conf', 'dropzone', 'upload config', 'import config'],
    keywords: 'config configs .conf .ovpn upload import dropzone profile static file'
  },
  {
    id: 'openvpn-engine',
    title: 'On-Demand Tunnel Engine & Stealth TCP :443 (for OpenVPN®)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Control → Config Files → OpenVPN® Engine',
    desc: 'Run OpenVPN® UDP or Stealth TCP Port 443 to bypass restrictive firewalls that block UDP.',
    icon: '🛡️',
    route: 'configs',
    cardId: 'ovpn-engine',
    primaryKeywords: ['openvpn', 'ovpn', 'stealth', 'tcp 443'],
    keywords: 'openvpn ovpn stealth tcp 443 udp bridge firewall bypass'
  },
  {
    id: 'split-devices',
    title: 'Device Split-Tunneling (Bypass VPN by LAN Device)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Split-Tunneling → Device Bypass',
    desc: 'Route specific LAN devices (Smart TVs, consoles, work PCs) directly through your ISP WAN while everything else stays on VPN.',
    icon: '📱',
    route: 'split-tunnel',
    cardId: 'split-devices',
    focusElId: 'manual-device-ip',
    primaryKeywords: ['device bypass', 'lan device', 'smart tv'],
    keywords: 'split tunnel device bypass lan client dhcp smart tv console ip mac table 100'
  },
  {
    id: 'split-presets',
    title: '1-Click App & Domain Presets (Streaming, Banking & AI)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Split-Tunneling → 1-Click App & Domain Presets',
    desc: '1-click customizable app & domain bypass presets for Streaming CDNs, Free Ad-Supported TV (Tubi/Pluto), Major US Banks, and AI APIs.',
    icon: '🌳',
    route: 'split-tunnel',
    cardId: 'split-presets',
    primaryKeywords: ['netflix', 'prime', 'disney', 'tubi', 'plutotv', 'banking', 'presets'],
    keywords: 'split tunnel preset presets template app domains netflix prime disney tubi pluto banking ai chatgpt gemini'
  },
  {
    id: 'split-domains',
    title: 'Custom Domain & App Split-Tunneling Rules (App Domain Finder)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Split-Tunneling → Custom Domain & App Bypass Rules',
    desc: 'Search an app name (e.g. tubi, plutotv, peacock, plex) to discover & learn its domains, or bypass specific domains/CIDRs around the VPN.',
    icon: '🔀',
    route: 'split-tunnel',
    cardId: 'split-domains',
    focusElId: 'new-domain-input',
    primaryKeywords: ['domain bypass', 'app domains', 'split domain', 'nftset'],
    keywords: 'split tunnel domain bypass app catalog discover tubi plutotv peacock plex website url fqdn dnsmasq nftset'
  },
  {
    id: 'speedometer',
    title: 'Speedometer & Regional Latency Benchmark',
    category: 'Diagnostics & Speed',
    breadcrumb: 'Tools & Tuning → Speedometer',
    desc: 'Measure live multi-stream download/upload Mbps throughput and compare ping across regional/standby servers.',
    icon: '🚀',
    route: 'speedtest',
    cardId: 'speedtest-main',
    focusElId: 'btn-run-speedtest',
    primaryKeywords: ['speedtest', 'speedometer', 'throughput', 'mbps'],
    keywords: 'speedtest speedometer speed test throughput download upload mbps regional benchmark'
  },
  {
    id: 'autopilot-watchdog',
    title: 'Autopilot Self-Healing & Load Threshold',
    category: 'Maintenance & System',
    breadcrumb: 'Maintenance Hangar → Autopilot & Warm Standby',
    desc: 'Configure automated background Autopilot monitor that heals stalled handshakes and high server load.',
    icon: '✈️',
    route: 'maintenance',
    cardId: 'maint-autopilot',
    focusElId: 'btn-maint-autopilot',
    primaryKeywords: ['autopilot', 'watchdog', 'load threshold'],
    keywords: 'autopilot watchdog self healing tunnel monitor load threshold failover'
  },
  {
    id: 'warm-standby',
    title: 'Warm Standby (<1s Instant Failover & Pinning)',
    category: 'Maintenance & System',
    breadcrumb: 'Maintenance Hangar → Warm Standby',
    desc: 'Pre-stage or pin a backup VPN gateway for sub-second failover swap if the primary server stalls.',
    icon: '⚡',
    route: 'maintenance',
    cardId: 'maint-autopilot',
    focusElId: 'maint-standby-pin-input',
    primaryKeywords: ['warm standby', 'standby', 'pin standby', 'instant swap'],
    keywords: 'warm standby instant failover swap backup server pin auto-follow'
  },
  {
    id: 'cron-schedules',
    title: 'Scheduled Maintenance (Cron) & Server Cache',
    category: 'Maintenance & System',
    breadcrumb: 'Maintenance Hangar → Scheduled Maintenance (Cron)',
    desc: 'Configure cron intervals for Autopilot and Server Cache Builder, or rebuild cache and Airport DB on demand.',
    icon: '⏰',
    route: 'maintenance',
    cardId: 'maint-cron',
    focusElId: 'select-cron-autopilot',
    primaryKeywords: ['cron', 'schedule', 'rebuild cache', 'airport db'],
    keywords: 'cron schedule timer maintenance server cache rebuild airport db'
  },
  {
    id: 'software-updates',
    title: 'Software Updates & Automatic Rollback',
    category: 'Maintenance & System',
    breadcrumb: 'Maintenance Hangar → Software Version & Update Mode',
    desc: 'Check for new WGOPilot releases, install 1-click updates with automatic rollback protection, or toggle auto-update.',
    icon: '⬆️',
    route: 'maintenance',
    cardId: 'software-updates',
    primaryKeywords: ['update', 'updates', 'upgrade', 'version', 'rollback', 'auto-update'],
    keywords: 'software update updates upgrade version auto-update rollback release'
  },
  {
    id: 'providers-support',
    title: 'Providers & Support',
    category: 'Maintenance & System',
    breadcrumb: 'System & Records → Providers & Support',
    desc: 'Compare supported VPN providers side-by-side, view official partner links, and support WGOPilot™.',
    icon: '🎁',
    route: 'providers',
    primaryKeywords: ['providers', 'support', 'partner', 'deals', 'compare providers', 'donate'],
    keywords: 'providers support partner links deals affiliate comparison vpn nordvpn surfshark mullvad proton pia airvpn ivpn windscribe donate sponsor'
  },
  {
    id: 'backup-restore',
    title: 'Configuration Backup & Restore Snapshots',
    category: 'Maintenance & System',
    breadcrumb: 'System & Records → Backup & Restore',
    desc: 'Create, download, upload, or restore full .tar.gz snapshots of your WGOPilot configuration and profiles.',
    icon: '💾',
    route: 'backup',
    cardId: 'backup-main',
    focusElId: 'btn-create-backup',
    primaryKeywords: ['backup', 'restore', 'snapshot'],
    keywords: 'backup restore snapshot archive export download upload tar.gz disaster recovery'
  },
  {
    id: 'quick-setup-hub',
    title: 'Flight Wizards Hub (10 Guided Workflows)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Control → Flight Wizards',
    desc: '1-click guided setup workflows that configure 3–5 related router settings together with safe pre-filled defaults.',
    icon: '🚀',
    route: 'quick-setup',
    cardId: 'quick-setup-overview',
    primaryKeywords: ['quick setup', 'flight wizards', 'wizard', 'guided setup'],
    keywords: 'quick setup flight wizards feature wizard guided workflow 1-click preset overview'
  },
  {
    id: 'qs-streaming-bypass',
    title: 'Flight Wizard #1: Keep Streaming TVs & Banking Working (Split-Tunnel Bypass)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Wizards → #1 Keep Streaming TVs & Banking Working',
    desc: 'Send streaming apps and banking sites straight through your normal internet while keeping the rest of your home on VPN.',
    icon: '📺',
    route: 'quick-setup',
    cardId: 'qs-streaming-bypass',
    primaryKeywords: ['streaming bypass', 'banking bypass', 'keep streaming', 'split-tunnel bypass'],
    keywords: 'quick setup flight wizard streaming banking bypass smart tv netflix hulu prime disney zoom dns hijack'
  },
  {
    id: 'qs-self-healing',
    title: 'Flight Wizard #2: Auto-Fix Drops & Slow Servers (Autopilot + < 1s Standby)',
    category: 'Maintenance & System',
    breadcrumb: 'Flight Wizards → #2 Auto-Fix Drops & Slow Servers',
    desc: 'Automatically monitor ping, packet loss, and handshakes—switching to your Warm Standby backup in under a second.',
    icon: '✈️',
    route: 'quick-setup',
    cardId: 'qs-self-healing',
    primaryKeywords: ['auto-fix drops', 'self-healing', 'failover tunnel', 'standby'],
    keywords: 'quick setup flight wizard self-healing auto-fix drops slow servers failover tunnel autopilot watchdog warm standby ping packet loss'
  },
  {
    id: 'qs-family-shield',
    title: 'Flight Wizard #3: Block Ads, Trackers & Malware (DNS Threat Shield)',
    category: 'Settings & Security',
    breadcrumb: 'Flight Wizards → #3 Block Ads, Trackers & Malware',
    desc: 'Turn on whole-home RAM DNS ad, tracker, malware, and optional adult filtering that devices cannot bypass.',
    icon: '👨‍👩‍👧‍👦',
    route: 'quick-setup',
    cardId: 'qs-family-shield',
    primaryKeywords: ['block ads', 'dns threat shield', 'family shield', 'parental', 'safesearch'],
    keywords: 'quick setup flight wizard block ads trackers malware family shield parental control adblock adult safesearch dns'
  },
  {
    id: 'qs-dial-home',
    title: 'Flight Wizard #4: Connect Back Home While Traveling (Inbound VPN Server + QR)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Wizards → #4 Connect Back Home While Traveling',
    desc: 'Set up your Inbound VPN Server, home IP change protection, and instant phone/laptop QR code in 1 click.',
    icon: '🏠',
    route: 'quick-setup',
    cardId: 'qs-dial-home',
    primaryKeywords: ['connect back home', 'inbound vpn server', 'dial-home', 'travel server'],
    keywords: 'quick setup flight wizard connect back home dial-home inbound travel vpn server road warrior qr code phone laptop'
  },
  {
    id: 'qs-outage-alerts',
    title: 'Flight Wizard #5: Get Alerts If Internet or VPN Drops (Opt-In Push & Email)',
    category: 'Maintenance & System',
    breadcrumb: 'Flight Wizards → #5 Get Alerts If Internet or VPN Drops',
    desc: 'Set up opt-in phone or email alerts for VPN drops, server switches, and home WAN IP changes with anti-spam cooldown.',
    icon: '🔔',
    route: 'quick-setup',
    cardId: 'qs-outage-alerts',
    primaryKeywords: ['get alerts', 'outage alerts', 'wan ip alert', 'push email'],
    keywords: 'quick setup flight wizard outage alert wan ip change push email notification ntfy discord telegram webhook'
  },
  {
    id: 'qs-restricted-wifi',
    title: 'Flight Wizard #6: Connect Safely on Hotel & Public Wi-Fi (Captive Portal + MAC Privacy)',
    category: 'Settings & Security',
    breadcrumb: 'Flight Wizards → #6 Connect Safely on Hotel & Public Wi-Fi',
    desc: 'Use HTTPS port :443, safe packet size, WAN MAC privacy, and encrypted DNS lookup for strict hotel and public Wi-Fi.',
    icon: '🏨',
    route: 'quick-setup',
    cardId: 'qs-restricted-wifi',
    primaryKeywords: ['hotel wifi', 'public wifi', 'captive portal', 'mac privacy', 'restricted wifi'],
    keywords: 'quick setup flight wizard restricted wifi hotel public campus dorm captive portal mac privacy port 443 mtu 1350 doh bootstrap'
  },
  {
    id: 'qs-ovpn-fallback',
    title: 'Flight Wizard #7: Bypass Blocked Hotel & Office Wi-Fi (OpenVPN® Stealth TCP :443)',
    category: 'Navigation & Tunnels',
    breadcrumb: 'Flight Wizards → #7 Bypass Blocked Hotel & Office Wi-Fi',
    desc: 'Install OpenVPN® engine, save Vault credentials, and arm automatic TCP :443 backup when UDP is blocked.',
    icon: '🛡️',
    route: 'quick-setup',
    cardId: 'qs-ovpn-fallback',
    primaryKeywords: ['bypass blocked', 'tcp 443', 'stealth tcp', 'ovpn fallback'],
    keywords: 'quick setup flight wizard bypass blocked hotel office udp blocked tcp 443 backup openvpn stealth fallback firewall'
  },
  {
    id: 'qs-console-nat',
    title: 'Flight Wizard #8: Fix Game Console Strict NAT (PS5 / Xbox) (Direct WAN Gaming)',
    category: 'Settings & Security',
    breadcrumb: 'Flight Wizards → #8 Fix Game Console Strict NAT (PS5 / Xbox)',
    desc: 'Forward game ports to your PS5, Xbox, or gaming PC with multi-core packet steering and low-latency gaming tuning.',
    icon: '🎮',
    route: 'quick-setup',
    cardId: 'qs-console-nat',
    primaryKeywords: ['strict nat', 'ps5', 'xbox', 'direct wan gaming', 'open nat', 'game console'],
    keywords: 'quick setup flight wizard game console strict nat open nat port forward xbox playstation ps5 switch pc gaming packet steering'
  },
  {
    id: 'qs-datacap-saver',
    title: 'Flight Wizard #9: Save Data on Cellular & Metered Hotspots (Monthly Data-Cap Guard)',
    category: 'Settings & Security',
    breadcrumb: 'Flight Wizards → #9 Save Data on Cellular & Metered Hotspots',
    desc: 'Set a monthly GB data cap, billing reset day (1–31), lightweight ping checks, and 80% / 100% quota alerts.',
    icon: '📡',
    route: 'quick-setup',
    cardId: 'qs-datacap-saver',
    primaryKeywords: ['save data', 'data-cap guard', 'data cap', 'hotspot', 'cellular', 'metered'],
    keywords: 'quick setup flight wizard save data satellite 5g lte cellular hotspot data cap guard metered wan billing reset day quota'
  }
];


window.recordPopupUndo = recordPopupUndo;
