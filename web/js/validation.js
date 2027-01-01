import { getDynamicLanExampleIp } from './state.js';
import { showToast } from './ui_dialogs.js';

// ==============================================================================
// WGOPilot™ — Field-by-Field Input & UCI Setting Validation Engine (validation.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

// ---------------------------------------------------------------------------
// Strict Field-by-Field Input Validation Engine
// Validates user-typed values before saving (both inline & in popup modals)
// ---------------------------------------------------------------------------
export function getActiveEl(id) {
  if (!id) return null;
  const escaped = (typeof CSS !== 'undefined' && CSS.escape) ? CSS.escape(id) : id;
  const sel = `#${escaped}`;
  const popup = document.getElementById('card-popup-backdrop');
  if (popup) {
    // 1. Check active stacked sub-modals rendered above #card-popup-backdrop first (topmost wins)
    const stackedModals = document.querySelectorAll(
      '#cockpit-dialog-backdrop, #confirm-modal-backdrop, #help-modal-backdrop, #quick-setup-modal-backdrop, #theme-modal-backdrop, #language-modal-backdrop, #pause-vpn-modal-backdrop, #support-email-modal-backdrop, #smtp-vault-modal-backdrop, .cockpit-modal-backdrop:not(#card-popup-backdrop)'
    );
    for (let i = stackedModals.length - 1; i >= 0; i--) {
      const hit = stackedModals[i].querySelector(sel);
      if (hit) return hit;
    }
    // 2. Check inside #card-popup-backdrop itself
    const inPopup = popup.querySelector(sel);
    if (inPopup) return inPopup;
    // 3. Never fall back to hidden background route cards inside #content-area (prevents popup DOM bleed)
    const globalHit = document.getElementById(id);
    if (globalHit && !globalHit.closest('#content-area')) {
      return globalHit;
    }
    return null;
  }
  return document.getElementById(id);
}
window.getActiveEl = getActiveEl;

export function markInputInvalid(elOrId, message) {
  const el = typeof elOrId === 'string' ? getActiveEl(elOrId) : elOrId;
  if (el) {
    el.classList.add('input-invalid');
    try { el.focus(); } catch (e) {}
    const clearInvalid = () => {
      el.classList.remove('input-invalid');
      el.removeEventListener('input', clearInvalid);
    };
    el.addEventListener('input', clearInvalid);
  }
  if (message) showToast(message, 'error');
  return false;
}
window.markInputInvalid = markInputInvalid;

export function _normValResult(res) {
  if (!res || typeof res !== 'object') return { valid: true, ok: true, clean: '', value: '' };
  const valid = Boolean(res.valid ?? res.ok);
  const clean = String(res.clean ?? res.value ?? '');
  return { valid, ok: valid, clean, value: clean, error: res.error || '' };
}

export function stripInvisibleChars(val) {
  return String(val ?? '').replace(/[\u200B-\u200D\uFEFF\u00A0]/g, '').trim();
}
if (typeof window !== 'undefined') window.stripInvisibleChars = stripInvisibleChars;

export function validateFieldValue(type, rawVal, opts = {}) {
  let val = stripInvisibleChars(rawVal)
    .replace(/[“”]/g, '"')
    .replace(/[‘’]/g, "'")
    .trim();
  if (type === 'api_token') {
    val = val.replace(/^token:/i, '').trim();
  }
  const label = opts.label || 'Field';
  const allowEmpty = Boolean(opts.allowEmpty || opts.required === false);

  if (!val) {
    if (allowEmpty) return _normValResult({ valid: true, clean: '' });
    return _normValResult({ valid: false, error: `${label} cannot be blank.` });
  }

  const isValidIpv4 = (s) => {
    const m = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/.exec(s);
    if (!m) return false;
    return [m[1], m[2], m[3], m[4]].every(o => Number(o) >= 0 && Number(o) <= 255);
  };

  switch (type) {
    case 'ipv4': {
      if (opts.allowAuto && val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      if (!isValidIpv4(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is not a valid IPv4 address (e.g. ${getDynamicLanExampleIp(100)}).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'ipv4_or_cidr': {
      if (val.includes('/')) {
        const [ipPart, maskPart] = val.split('/');
        const mask = Number(maskPart);
        if (/(^|\.)0\d/.test(ipPart) || /^0\d/.test(maskPart)) {
          return _normValResult({ valid: false, error: `${label}: "${val}" must not contain leading zeros in CIDR octets or mask.` });
        }
        if (!isValidIpv4(ipPart) || !/^\d{1,2}$/.test(maskPart) || mask < 0 || mask > 32) {
          return _normValResult({ valid: false, error: `${label}: "${val}" must be a valid IPv4 or CIDR subnet (e.g. 192.168.1.50 or 192.168.50.0/24).` });
        }
        return _normValResult({ valid: true, clean: val });
      }
      if (!isValidIpv4(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" must be a valid IPv4 address or CIDR subnet (e.g. 192.168.1.50 or 192.168.1.0/24).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'ipv4_list': {
      const parts = val.split(/[\s,]+/).filter(Boolean);
      if (parts.length === 0 || parts.length > 4 || !parts.every(isValidIpv4)) {
        return _normValResult({ valid: false, error: `${label}: Enter 1 to 4 valid IPv4 DNS addresses separated by spaces or commas (e.g. 1.1.1.1 9.9.9.9).` });
      }
      return _normValResult({ valid: true, clean: parts.join(' ') });
    }
    case 'port': {
      if (opts.allowAuto && val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      const min = opts.min ?? 1;
      const max = opts.max ?? 65535;
      if (!/^\d{1,5}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is invalid. Port must be a number between ${min} and ${max}${opts.allowZero ? ' (or 0 to disable)' : ''}.` });
      }
      const n = Number(val);
      if (opts.allowZero && n === 0) return _normValResult({ valid: true, clean: '0' });
      if (n < min || n > max) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is out of range. Port must be between ${min} and ${max}${opts.allowZero ? ' (or 0 to disable)' : ''}.` });
      }
      return _normValResult({ valid: true, clean: String(n) });
    }
    case 'int_range': {
      if (opts.allowAuto && val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      const min = opts.min ?? 0;
      const max = opts.max ?? 100000;
      if (!/^-?\d+$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is invalid. Must be a whole number between ${min} and ${max}${opts.allowZero ? ' (or 0 for off)' : ''}.` });
      }
      const n = Number(val);
      if (opts.allowZero && n === 0) return _normValResult({ valid: true, clean: '0' });
      if (n < min || n > max) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is out of range. Value must be between ${min} and ${max}${opts.allowZero ? ' (or 0 for off)' : ''}.` });
      }
      return _normValResult({ valid: true, clean: String(n) });
    }
    case 'domain': {
      let stripped = val.toLowerCase();
      if (opts.allowUrl) {
        stripped = stripped.replace(/^https?:\/\//, '').replace(/\/.*$/, '').replace(/:.*$/, '');
        if (isValidIpv4(stripped)) return _normValResult({ valid: true, clean: stripped });
      }
      try {
        if (/[^\x00-\x7F]/.test(stripped) && !/[:/?#]/.test(stripped) && typeof URL !== 'undefined') {
          const puny = new URL('http://' + stripped).hostname;
          if (puny) stripped = puny.toLowerCase();
        }
      } catch (e) {}
      if (stripped.length > 253) {
        return _normValResult({ valid: false, error: `${label}: "${val}" exceeds maximum 253-character domain length.` });
      }
      if (!/^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+(?:[a-z]{2,24}|xn--[a-z0-9-]{2,24})$/.test(stripped)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is not a valid domain name (e.g. netflix.com or chase.com).` });
      }
      return _normValResult({ valid: true, clean: stripped });
    }
    case 'hostname':
    case 'hostname_or_ip': {
      let hostVal = val;
      try {
        if (/[^\x00-\x7F]/.test(hostVal) && !/[:/?#]/.test(hostVal) && typeof URL !== 'undefined') {
          const puny = new URL('http://' + hostVal).hostname;
          if (puny) hostVal = puny;
        }
      } catch (e) {}
      if (hostVal.length <= 253 && (isValidIpv4(hostVal) || /^([a-zA-Z0-9]([a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)+(?:[a-zA-Z]{2,24}|xn--[a-zA-Z0-9-]{2,24})$/i.test(hostVal))) {
        return _normValResult({ valid: true, clean: hostVal });
      }
      return _normValResult({ valid: false, error: `${label}: Must be a valid hostname/DDNS (e.g. vpn.example.com) or IPv4 address.` });
    }
    case 'alias_name': {
      const clean = val.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
      if (!/^[a-z0-9_-]{2,16}$/.test(clean)) {
        return _normValResult({ valid: false, error: `${label}: Use 2–16 letters, numbers, hyphens, or underscores (e.g. home, work, hq).` });
      }
      return _normValResult({ valid: true, clean });
    }
    case 'city_name': {
      const clean = val.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, '-');
      if (!/^[a-z0-9_-]{2,48}$/.test(clean)) {
        return _normValResult({ valid: false, error: `${label}: Enter a valid city name (2–48 letters, e.g. charlotte or new-york).` });
      }
      return _normValResult({ valid: true, clean });
    }
    case 'country_code': {
      const clean = val.toUpperCase();
      if (!/^[A-Z]{2}$/.test(clean)) {
        return _normValResult({ valid: false, error: `${label}: Enter a 2-letter ISO country code (e.g. US, GB, CA, DE).` });
      }
      return _normValResult({ valid: true, clean });
    }
    case 'client_name':
    case 'peer_name': {
      const clean = val.normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/\s+/g, '-');
      if (!/^[a-z0-9_-]{2,32}$/.test(clean)) {
        return _normValResult({ valid: false, error: `${label}: Use 2–32 letters, numbers, hyphens, or underscores (e.g. iphone-15, cabin-router).` });
      }
      return _normValResult({ valid: true, clean });
    }
    case 'wg_key': {
      if (!/^[A-Za-z0-9+/]{43}=$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Must be a valid 44-character Curve25519 Base64 key ending in '='.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'api_token': {
      if (!/^[A-Za-z0-9._~+/-]{8,256}=*$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Token must be 8–256 valid token characters with no spaces.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'iface_name': {
      if (val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      if (!/^[a-zA-Z0-9_]{2,15}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Interface name must be 2–15 alphanumeric/underscore characters (e.g. wgopilot).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'fwmark': {
      if (val.toLowerCase() === 'none' || val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      if (!/^(0x[0-9a-fA-F]{1,8}|\d{1,10})$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is invalid. Enter a hex value (e.g. 0xca6c), decimal integer (0 to 4294967295), or 'auto'/'none'.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'cidr_list': {
      if (val.toLowerCase() === 'auto') return _normValResult({ valid: true, clean: '' });
      const tokens = val.split(/[\s,]+/).filter(Boolean);
      const validCidr = (t) => {
        if (!t.includes('/')) return false;
        const parts = t.split('/');
        if (parts.length !== 2) return false;
        const [addr, prefix] = parts;
        if (!/^\d{1,3}$/.test(prefix)) return false;
        const p = Number(prefix);
        if (addr.includes(':')) return p >= 0 && p <= 128 && /^[0-9a-fA-F:]+$/.test(addr);
        if (/(^|\.)0\d/.test(addr) || /^0\d/.test(prefix)) return false;
        return isValidIpv4(addr) && p >= 0 && p <= 32;
      };
      if (tokens.length === 0 || !tokens.every(validCidr)) {
        return _normValResult({ valid: false, error: `${label}: Enter valid CIDR subnet(s) such as 0.0.0.0/0 or 10.0.0.0/8.` });
      }
      return _normValResult({ valid: true, clean: tokens.join(', ') });
    }
    case 'hook_path': {
      if (val.includes('..') || !/^\/(etc|usr\/share)\/wgopilot\/[a-zA-Z0-9._/-]{1,140}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Must be an absolute script path under /etc/wgopilot/ or /usr/share/wgopilot/ (e.g. /etc/wgopilot/hooks/post-up.sh) without '..' or shell metacharacters.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'url': {
      if (!/^https?:\/\/[a-zA-Z0-9.-]+(:\d{1,5})?(\/[^\s'"`$<>|;\\]*)?$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: "${val}" is invalid. Must be a valid http:// or https:// URL (e.g. https://example.com/webhook).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'email': {
      if (val.length > 128 || val.startsWith('-') || /\s/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Enter a valid email address (max 128 characters, cannot start with '-' or contain whitespace).` });
      }
      if (!/^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,24}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Enter a valid email address (e.g. pilot@domain.com).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'email_list': {
      const addrs = val.split(',').map(s => s.trim()).filter(Boolean);
      const emailRe = /^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,24}$/;
      if (addrs.length === 0 || addrs.length > 15 || !addrs.every(a => a.length <= 128 && !a.startsWith('-') && !/\s/.test(a) && emailRe.test(a))) {
        return _normValResult({ valid: false, error: `${label}: Enter 1 to 15 valid email addresses separated by commas (e.g. admin1@domain.com, admin2@domain.com).` });
      }
      return _normValResult({ valid: true, clean: addrs.join(', ') });
    }
    case 'ntfy_topic': {
      if (!/^[a-zA-Z0-9_-]{3,64}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Topic name must be 3–64 letters, numbers, hyphens, or underscores.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'tg_token': {
      if (!/^\d{6,14}:[A-Za-z0-9_-]{25,64}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Telegram Bot Token must match format 123456789:ABC-DEF...` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'tg_chat': {
      if (!/^(-?\d{5,20}|@[a-zA-Z0-9_]{4,64})$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Enter a numeric Telegram Chat ID (e.g. 987654321 or -100123456) or @channel.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'wgp_code': {
      const clean = val.toUpperCase().replace(/\s+/g, '');
      if (!/^((WG[OP]-?)?[A-Z0-9]{4}-?[A-Z0-9]{4}|[A-Z0-9-]{20,40})$/.test(clean)) {
        return _normValResult({ valid: false, error: `${label}: Support Unlock Code must match format WGO-XXXX-XXXX (or 8-character shortcut).` });
      }
      return _normValResult({ valid: true, clean });
    }
    case 'standby_target': {
      if (!/^[a-zA-Z0-9._:-]{2,96}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Enter a valid server hostname, IP, city, or .conf profile name.` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    case 'site_label': {
      if (val.toLowerCase() === 'clear' || val.toLowerCase() === 'none') return _normValResult({ valid: true, clean: '' });
      if (val.length > 32 || !/^[a-zA-Z0-9 _.\-()/&]{1,32}$/.test(val)) {
        return _normValResult({ valid: false, error: `${label}: Use 1–32 letters, numbers, spaces, hyphens, underscores, dots, or ()/& (e.g. Home, Cabin, HQ-Router).` });
      }
      return _normValResult({ valid: true, clean: val });
    }
    default:
      return _normValResult({ valid: true, clean: val });
  }
}
window.validateFieldValue = validateFieldValue;

export function validateSettingValue(key, rawValue, inputEl = null) {
  const el = inputEl || getActiveEl(`set-${key}`);
  const strVal = stripInvisibleChars(rawValue);
  const fail = (targetEl, err) => {
    markInputInvalid(targetEl, err);
    return { ok: false, valid: false, error: err };
  };
  const pass = (val) => ({ ok: true, valid: true, value: val, clean: val });

  switch (key) {
    case 'LOAD_THRESHOLD': {
      const r = validateFieldValue('int_range', strVal, { label: 'Max Server Load', min: 0, max: 100 });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'MTU': {
      const r = validateFieldValue('int_range', strVal, { label: 'MTU', min: 1200, max: 1500 });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'KEEPALIVE': {
      const r = validateFieldValue('int_range', strVal, { label: 'Persistent Keepalive', min: 5, max: 120, allowZero: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'DNS': {
      if (strVal.startsWith('custom:')) {
        const customPart = strVal.slice(7).trim();
        const r = validateFieldValue('ipv4_list', customPart, { label: 'Custom DNS' });
        if (!r.valid) return fail(getActiveEl('set-DNS_CUSTOM') || el, r.error);
        return pass(`custom:${r.clean}`);
      }
      return pass(strVal);
    }
    case 'INTERFACE': {
      const r = validateFieldValue('iface_name', strVal, { label: 'VPN Interface', allowEmpty: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WAN_GW': {
      const r = validateFieldValue('ipv4', strVal, { label: 'WAN Gateway Override', allowEmpty: true, allowAuto: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WG_ENDPOINT_PORT': {
      const r = validateFieldValue('port', strVal, { label: 'Remote Endpoint UDP Port', min: 1, max: 65535, allowEmpty: true, allowAuto: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WG_LISTEN_PORT': {
      const r = validateFieldValue('port', strVal, { label: 'Local Listen Port', min: 1024, max: 65535, allowEmpty: true, allowAuto: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WG_FWMARK': {
      const r = validateFieldValue('fwmark', strVal, { label: 'WireGuard Firewall Mark', allowEmpty: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'ALLOWED_IPS_OVERRIDE': {
      const r = validateFieldValue('cidr_list', strVal, { label: 'AllowedIPs Override', allowEmpty: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WG_PRESHARED_KEY': {
      if (strVal === 'clear') return pass('clear');
      const r = validateFieldValue('wg_key', strVal, { label: 'Post-Quantum PresharedKey (PSK)' });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'WG_METRIC': {
      const r = validateFieldValue('int_range', strVal, { label: 'Route Metric', min: 0, max: 65535, allowEmpty: true, allowAuto: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'HANDSHAKE_TIMEOUT': {
      const r = validateFieldValue('int_range', strVal, { label: 'Handshake Timeout', min: 60, max: 600 });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'STREAM_GUARD_KBPS': {
      const r = validateFieldValue('int_range', strVal, { label: 'Stream Guard Threshold', min: 0, max: 100000 });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'HOOK_POST_UP':
    case 'HOOK_POST_DOWN':
    case 'HOOK_PORT_CHANGE': {
      const r = validateFieldValue('hook_path', strVal, { label: key, allowEmpty: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'SITE_LABEL': {
      const r = validateFieldValue('site_label', strVal, { label: 'Router Site Label', allowEmpty: true });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'MAX_RAM_PCT': {
      const r = validateFieldValue('int_range', strVal, { label: 'Max Router RAM Usage Ceiling (%)', min: 50, max: 90 });
      if (!r.valid) return fail(el, r.error);
      return pass(r.clean);
    }
    case 'TIME_FORMAT': {
      const clean = strVal.toLowerCase();
      if (clean !== '12h' && clean !== '24h') {
        return fail(el, 'Time Display Format: Must be either 24h (Military) or 12h (AM/PM).');
      }
      return pass(clean);
    }
    default:
      return pass(strVal);
  }
}


window._normValResult = _normValResult;
window.validateSettingValue = validateSettingValue;

// ---------------------------------------------------------------------------
// Global Input Max-Length Guard, Smart Paste Trimmer & Bottom-Right Toast
// Enforces character/digit limits on <input type="number"> and <input type="text">
// ---------------------------------------------------------------------------
const _maxLenToastTimers = {};

export function getInputMaxLengthMeta(el) {
  if (!el || el.tagName !== 'INPUT') return null;
  const type = String(el.type || 'text').toLowerCase();
  if (['checkbox', 'radio', 'file', 'range', 'button', 'submit', 'reset', 'color', 'hidden'].includes(type)) {
    return null;
  }
  const id = String(el.id || '');
  const ph = String(el.placeholder || '');
  const idLower = id.toLowerCase();
  const phLower = ph.toLowerCase();

  // 1. Specific known field IDs & patterns
  if (id === 'set-MTU' || id === 'srv-mtu' || idLower.includes('mtu')) {
    return { maxLen: 4, numericOnly: true, trimPaste: true, label: 'Tunnel MTU (1200–1500)' };
  }
  if (id === 'set-LOAD_THRESHOLD' || id === 'sqm-pct' || idLower.includes('pct') || idLower.includes('percent') || (type === 'number' && el.getAttribute('max') === '100')) {
    return { maxLen: 3, numericOnly: true, trimPaste: true, label: 'Percentage (0–100%)' };
  }
  if (id === 'set-KEEPALIVE' || (type === 'number' && el.getAttribute('max') === '120')) {
    return { maxLen: 3, numericOnly: true, trimPaste: true, label: 'Persistent Keepalive (0–120s)' };
  }
  if (id === 'set-HANDSHAKE_TIMEOUT' || (type === 'number' && el.getAttribute('max') === '600')) {
    return { maxLen: 3, numericOnly: true, trimPaste: true, label: 'Handshake Timeout (60–600s)' };
  }
  if (id === 'set-MAX_RTT_MS' || (type === 'number' && el.getAttribute('max') === '2000')) {
    return { maxLen: 4, numericOnly: true, trimPaste: true, label: 'Max Latency Threshold (50–2000 ms)' };
  }
  if (
    id === 'set-WG_ENDPOINT_PORT' || id === 'set-WG_LISTEN_PORT' ||
    id === 'srv-port' || id === 'ovpn-srv-port' ||
    id === 'pf-ext-port' || id === 'pf-int-port' || id === 'pf-target-port' ||
    id === 'smtp-port' || id === 'socks-port' ||
    (type === 'number' && el.getAttribute('max') === '65535')
  ) {
    return { maxLen: 5, numericOnly: true, trimPaste: true, label: 'Port Number (1–65535)' };
  }
  if (
    id === 'set-PRIVATE_KEY' || id === 'set-WG_PRESHARED_KEY' ||
    id === 'srv-peer-psk' || id === 'import-wg-privkey' ||
    phLower.includes('44-char') || phLower.includes('curve25519') ||
    (idLower.includes('psk') || idLower.includes('privkey') || idLower.includes('pubkey') || idLower.includes('preshared_key'))
  ) {
    return { maxLen: 44, numericOnly: false, trimPaste: true, label: 'WireGuard® Key (44 characters)' };
  }
  if (id === 'zt-net-id' || phLower.includes('16-char') || idLower.includes('zerotier')) {
    return { maxLen: 16, numericOnly: false, trimPaste: true, label: 'Network ID for ZeroTier® (16 hex characters)' };
  }
  if (id === 'manual-device-ip' || id === 'srv-subnet' || id === 'set-WAN_GW' || id === 'pf-dest-ip' || id === 'pf-target-ip') {
    return { maxLen: 18, numericOnly: false, trimPaste: true, label: 'IPv4 Address or CIDR (max 18 characters)' };
  }
  if (id === 'manual-device-name' || id === 'set-SITE_LABEL' || id === 'srv-peer-name') {
    return { maxLen: 32, numericOnly: false, trimPaste: true, label: 'Device / Site Label (max 32 characters)' };
  }
  if (id === 'set-INTERFACE') {
    return { maxLen: 15, numericOnly: false, trimPaste: true, label: 'VPN Interface Name (max 15 characters)' };
  }

  // 2. Generic <input type="number"> with a max attribute
  if (type === 'number') {
    const maxAttr = String(el.getAttribute('max') || '').trim();
    if (/^\d+$/.test(maxAttr) && maxAttr.length > 0) {
      const lbl = el.getAttribute('aria-label') || id.replace(/^set-/, '') || 'Numeric field';
      return { maxLen: maxAttr.length, numericOnly: true, trimPaste: true, label: `${lbl} (max ${maxAttr})` };
    }
  }

  // 3. Explicit maxlength attribute on <input>
  const mlAttr = parseInt(el.getAttribute('maxlength') || '', 10);
  if (!Number.isNaN(mlAttr) && mlAttr > 0) {
    const lbl = el.getAttribute('aria-label') || id.replace(/^set-/, '') || 'Input field';
    return { maxLen: mlAttr, numericOnly: false, trimPaste: mlAttr <= 64, label: `${lbl} (max ${mlAttr} characters)` };
  }

  return null;
}

function _notifyMaxLenExceeded(meta, isPaste = false) {
  if (!meta) return;
  const key = meta.label || 'field';
  const now = Date.now();
  if (_maxLenToastTimers[key] && (now - _maxLenToastTimers[key]) < 1800) return;
  _maxLenToastTimers[key] = now;
  const unit = meta.numericOnly ? 'digits' : 'characters';
  if (isPaste) {
    showToast(`⚠️ Pasted value exceeded the maximum length for ${meta.label} (${meta.maxLen} ${unit}) and was trimmed.`, 'warning');
  } else {
    showToast(`⚠️ Maximum length reached for ${meta.label} (max ${meta.maxLen} ${unit}).`, 'warning');
  }
}

export function initGlobalInputLengthGuards() {
  if (typeof document === 'undefined' || window.__wgopilotInputGuardsInit) return;
  window.__wgopilotInputGuardsInit = true;

  // 1. Smart Paste Handler (trims accidental whitespace first, caps at maxLen, and shows toast if exceeded)
  document.addEventListener('paste', (e) => {
    const el = e.target;
    const meta = getInputMaxLengthMeta(el);
    if (!meta || !e.clipboardData) return;

    let rawPaste = String(e.clipboardData.getData('text') || '');
    if (!rawPaste) return;

    let cleanedPaste = rawPaste;
    if (meta.trimPaste) {
      cleanedPaste = cleanedPaste.replace(/^[\s\u200B-\u200D\uFEFF]+|[\s\u200B-\u200D\uFEFF]+$/g, '');
    }
    if (meta.numericOnly) {
      cleanedPaste = cleanedPaste.replace(/[^0-9]/g, '');
    }

    const curVal = String(el.value || '');
    let selStart = 0;
    let selEnd = curVal.length;
    try {
      if (typeof el.selectionStart === 'number' && typeof el.selectionEnd === 'number') {
        selStart = el.selectionStart;
        selEnd = el.selectionEnd;
      }
    } catch (_) {}

    const prefix = curVal.slice(0, selStart);
    const suffix = curVal.slice(selEnd);
    const combined = prefix + cleanedPaste + suffix;

    if (combined.length > meta.maxLen || cleanedPaste !== rawPaste) {
      e.preventDefault();
      const allowedInsertLen = Math.max(0, meta.maxLen - prefix.length - suffix.length);
      const finalInsert = cleanedPaste.slice(0, allowedInsertLen);
      el.value = (prefix + finalInsert + suffix).slice(0, meta.maxLen);
      if (combined.length > meta.maxLen) {
        _notifyMaxLenExceeded(meta, true);
      }
      el.dispatchEvent(new Event('input', { bubbles: true }));
    }
  }, true);

  // 2. Keydown Handler (blocks typing past maxLen on both <input type="number"> and <input type="text">)
  document.addEventListener('keydown', (e) => {
    const el = e.target;
    const meta = getInputMaxLengthMeta(el);
    if (!meta) return;
    if (e.ctrlKey || e.metaKey || e.altKey) return;
    if (!e.key || e.key.length !== 1) return;

    if (meta.numericOnly && !/^\d$/.test(e.key)) {
      e.preventDefault();
      return;
    }

    const curVal = String(el.value || '');
    let hasSelection = false;
    try {
      if (typeof el.selectionStart === 'number' && typeof el.selectionEnd === 'number') {
        hasSelection = el.selectionEnd > el.selectionStart;
      }
    } catch (_) {}

    if (!hasSelection && curVal.length >= meta.maxLen) {
      e.preventDefault();
      _notifyMaxLenExceeded(meta, false);
    }
  }, true);

  // 3. Input Fallback (mobile keyboards / autofill / number spinners)
  document.addEventListener('input', (e) => {
    const el = e.target;
    const meta = getInputMaxLengthMeta(el);
    if (!meta) return;
    let curVal = String(el.value || '');
    if (meta.numericOnly && /[^0-9]/.test(curVal)) {
      curVal = curVal.replace(/[^0-9]/g, '');
      el.value = curVal;
    }
    if (curVal.length > meta.maxLen) {
      el.value = curVal.slice(0, meta.maxLen);
      _notifyMaxLenExceeded(meta, false);
    }
  }, true);
}

if (typeof document !== 'undefined') {
  initGlobalInputLengthGuards();
}
