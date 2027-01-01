import { ubus, safeStorageGet, safeStorageSet, safeStorageRemove } from './api.js';

const viewConfigModal = (...args) => window.viewConfigModal(...args);
const renderContentArea = (...args) => window.renderContentArea(...args);

// ==============================================================================
// WGOPilot™ — Shared Reactive State, Constants & Formatting Primitives (state.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

export const DOCS_TOPICS = {};
window.DOCS_TOPICS = DOCS_TOPICS;
let _docsMod = null;
let _docsLoadPromise = null;
export async function ensureDocsLoaded() {
  if (_docsMod) return _docsMod;
  if (!_docsLoadPromise) {
    _docsLoadPromise = import('./docs.js?v=1.0.0').then(async (mod) => {
      if (typeof mod.ensureEnhancedSecurityHelpLoaded === 'function') {
        await mod.ensureEnhancedSecurityHelpLoaded();
      }
      _docsMod = mod;
      Object.assign(DOCS_TOPICS, mod.DOCS_TOPICS || {});
      window.DOCS_TOPICS = DOCS_TOPICS;
      return mod;
    }).catch((err) => {
      _docsLoadPromise = null;
      throw err;
    });
  }
  return _docsLoadPromise;
}
window.ensureDocsLoaded = ensureDocsLoaded;

// Canonical Operational Constants & Dynamic Runtime Resolvers
export const COCKPIT_DEFAULTS = Object.freeze({
  INTERFACE: 'wgopilot',
  OPENWRT_FALLBACK_VER: 'OpenWrt',
  APP_FALLBACK_VER: '1.0.0',
  MTU: 1350,
  MTU_MIN: 1200,
  MTU_MAX: 1500,
  MTU_WG_MAX: 1420,
  MTU_OVPN_SAFE: 1310,
  SAFE_MTU: 1350,
  TCP_IP_OVERHEAD: 40,
  WG_PORT: 51820,
  OVPN_PORT: 1194,
  SERVER_PORT: 51821,
  FALLBACK_HTTPS_PORT: 443,
  SERVER_SUBNET: '10.10.10.1/24',
  SERVER_GW_IP: '10.10.10.1',
  KEEPALIVE: 25,
  KEEPALIVE_FAST: 15,
  KEEPALIVE_CELLULAR: 15,
  LOAD_THRESHOLD: 80,
  MAX_RAM_PCT: 80,
  IDLE_LOCK_MINUTES: 15,
  MAX_LOSS_PCT: 40,
  MAX_RTT_MS: 450,
  SELF_HEAL_LOSS_PCT: 15,
  SELF_HEAL_RTT_MS: 250,
  HANDSHAKE_TIMEOUT: 180,
  STREAM_GUARD_KBPS: 1500,
  SMTP_PORT_STARTTLS: 587,
  SMTP_PORT_TLS: 465,
  NOTIF_THROTTLE_MIN: 30,
  NOTIF_WAN_DOWN_MIN: 10,
  NOTIF_KEY_AGE_DAYS: 60,
  DNS_CLOUDFLARE_PRIMARY: '1.1.1.1',
  DNS_CLOUDFLARE: '1.1.1.1, 1.0.0.1',
  DNS_QUAD9_PRIMARY: '9.9.9.9',
  DNS_QUAD9: '9.9.9.9, 149.112.112.112',
  DNS_GOOGLE_EXAMPLE: '8.8.8.8',
  NTFY_SERVER: 'https://ntfy.sh',
  SPEEDTEST_DOWN_URL: 'https://speed.cloudflare.com/__down',
  SPEEDTEST_UP_URL: 'https://speed.cloudflare.com/__up',
  PATHS: Object.freeze({
    ROOT: '/etc/wgopilot',
    CONF: '/etc/wgopilot.conf',
    WG_CONFIG: '/etc/wgopilot/wg_config',
    OVPN_CONFIG: '/etc/wgopilot/ovpn_config',
    VAULT: '/etc/wgopilot/vault',
    BACKUPS: '/etc/wgopilot/backups',
    NOTES: '/etc/wgopilot_notes',
    HOOKS: '/etc/wgopilot/hooks',
    BYPASS_TREE: '/etc/wgopilot/bypass_tree.json',
    I18N_ACTIVE: '/etc/wgopilot/i18n_active.json',
    DNS_SHIELD_CONF: '/tmp/dnsmasq.d/wgopilot_shield.conf',
    COVER_AUDIT_BIN: '/etc/wgopilot/vault/.cal_crc.bin',
    KEY_HISTORY_LOG: '/etc/wgopilot/vault/key_history.log',
    DOMAINS_CONF: '/etc/wgopilot_domains.conf',
    APP_CATALOG: '/etc/wgopilot/app_catalog.conf',
    DURESS_HASHES: '/etc/wgopilot/vault/duress_hashes.dat',
    DEBUG_TRACE: '/tmp/wgopilot_debug.trace',
    DEBUG_REPORT: '/tmp/wgopilot_support_report.txt'
  })
});
window.COCKPIT_DEFAULTS = COCKPIT_DEFAULTS;

export const BUSY_TOAST_MSG = '⏳ Another session is currently updating the router — your inputs were preserved. Refreshing in a moment...';
export const CONFLICT_TOAST_MSG = '⚠️ Another session updated this item while you were editing. Review or click Save again to overwrite, or Reload to load the latest.';

const _activeRpcLocks = new Set();
export async function runCockpitRpc(method, params = {}, opts = {}) {
  const lockKey = opts.lockKey === false ? '' : (opts.lockKey || `rpc:${method}`);
  if (lockKey && _activeRpcLocks.has(lockKey)) return null;
  if (lockKey) _activeRpcLocks.add(lockKey);
  const showProgress = Boolean(opts.progressTitle);
  if (showProgress) {
    window.showFlightProgressModal?.(
      opts.progressTitle,
      opts.progressSub || 'Updating router settings & verifying protections — please wait...',
      opts.progressDelayMs ?? 120
    );
  }
  try {
    const res = await ubus.call('wgopilot', method, params || {});
    const isOk = Boolean(res && res.status === 'ok');
    if (isOk) {
      if (typeof opts.onSuccess === 'function') await opts.onSuccess(res);
      const msg = typeof opts.successMsg === 'function' ? opts.successMsg(res) : opts.successMsg;
      if (msg) window.showToast?.(msg, opts.successType || 'success');
    } else if (res && res.status === 'busy') {
      if (typeof opts.onError === 'function') await opts.onError(res);
      if (typeof window !== 'undefined' && !window._ubusWriteGuardActive) {
        window.handleWriteRpcBusy?.(res);
      }
    } else if (res && res.status === 'conflict') {
      if (typeof opts.onError === 'function') await opts.onError(res);
      if (!opts.silentError) window.showToast?.(CONFLICT_TOAST_MSG, 'warning');
    } else {
      if (typeof opts.onError === 'function') await opts.onError(res);
      const errMsg = res?.message || opts.errorMsg || 'Operation failed.';
      if (!opts.silentError) window.showToast?.(errMsg, 'error');
    }
    return res;
  } catch (e) {
    if (typeof opts.onError === 'function') await opts.onError(e);
    if (!opts.silentError) {
      const prefix = opts.errorPrefix || 'Error';
      window.showToast?.(`${prefix}: ${e.message || e}`, 'error');
    }
    return null;
  } finally {
    if (showProgress) window.hideFlightProgressModal?.();
    if (typeof opts.onFinally === 'function') {
      try { await opts.onFinally(); } catch (_) {}
    }
    if (lockKey) _activeRpcLocks.delete(lockKey);
  }
}
window.runCockpitRpc = runCockpitRpc;

export function recordNoteMtime(topic, mtime) {
  if (!topic) return 0;
  const val = Number(mtime || 0) || 0;
  if (!state.notes) state.notes = { list: [], activeTopic: 'general', currentContent: '', currentMtime: 0, mtimes: {} };
  if (!state.notes.mtimes) state.notes.mtimes = {};
  state.notes.mtimes[topic] = val;
  if (state.notes.activeTopic === topic) state.notes.currentMtime = val;
  if (state.modalNote?.topic === topic) state.modalNote.mtime = val;
  if (state.docNoteMtimeTopic === topic) state.docNoteMtime = val;
  return val;
}
window.recordNoteMtime = recordNoteMtime;

export function getNoteBaseMtime(topic) {
  if (!topic) return 0;
  return Number(state.notes?.mtimes?.[topic] || 0) || 0;
}

export async function saveNoteWithConcurrency(topic, noteText, opts = {}) {
  const baseMtime = opts.baseMtimeOverride !== undefined
    ? (Number(opts.baseMtimeOverride) || 0)
    : getNoteBaseMtime(topic);
  const payload = { topic, note: noteText };
  if (baseMtime > 0) payload.base_mtime = baseMtime;
  const res = await ubus.call('wgopilot', 'saveNote', payload);
  if (res && (res.status === 'ok' || (res.saved === true && !res.status))) {
    recordNoteMtime(topic, res.mtime);
    return { ok: true, res };
  }
  if (res && res.status === 'conflict') {
    const curMtime = (res.current_mtime !== undefined && res.current_mtime !== null)
      ? (Number(res.current_mtime) || 0)
      : 0;
    recordNoteMtime(topic, curMtime);
    window.showToast?.(CONFLICT_TOAST_MSG, 'warning');
    return { ok: false, conflict: true, res };
  }
  if (res && res.status === 'busy') {
    return { ok: false, busy: true, res };
  }
  return { ok: false, error: true, res, message: res?.message || 'Could not save note.' };
}
window.saveNoteWithConcurrency = saveNoteWithConcurrency;

export function getDynamicLanPrefix() {
  const lanIp = state?.status?.lan_ip || '';
  const candidate = lanIp || (typeof window !== 'undefined' ? window.location.hostname : '');
  const m = /^(\d{1,3}\.\d{1,3}\.\d{1,3})\.\d{1,3}$/.exec(candidate);
  if (m && (candidate.startsWith('192.168.') || candidate.startsWith('10.') || /^172\.(1[6-9]|2\d|3[0-1])\./.test(candidate))) {
    return m[1];
  }
  return '192.168.1';
}

export function getDynamicLanExampleIp(hostOctet = 100) {
  return `${getDynamicLanPrefix()}.${hostOctet}`;
}

export function getDynamicLanSubnetExample() {
  const lanCidr = String(state?.status?.lan_cidr || '').trim();
  if (/^\d{1,3}(?:\.\d{1,3}){3}\/\d{1,2}$/.test(lanCidr)) {
    return lanCidr;
  }
  return `${getDynamicLanPrefix()}.0/24`;
}

export function getDynamicRemoteLanSubnetExample() {
  return getDynamicLanPrefix() === '192.168.50' ? '192.168.60.0/24' : '192.168.50.0/24';
}

export function getDynamicServerDefaultDns() {
  if (state?.server?.client_dns) return state.server.client_dns;
  const sub = state?.server?.subnet || COCKPIT_DEFAULTS.SERVER_SUBNET;
  const gw = String(sub).split('/')[0].trim() || COCKPIT_DEFAULTS.SERVER_GW_IP;
  return `${gw}, ${COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY}`;
}

// Global Reactive State
export const state = {
  currentRoute: 'cockpit',
  routeSection: {
    'configs': 'all',
    'quick-setup': 'all',
    'split-tunnel': 'all',
    'server-mode': 'all',
    'speedtest': 'all',
    'diagnostics': 'all',
    'maintenance': 'all',
    'settings': 'all'
  },
  quickSetupCategory: 'all',
  allClientsQrModal: null,
  quickSetupModal: {
    active: false,
    id: '',
    busy: false,
    stepStatus: '',
    receipt: null
  },
  lastWizardRollback: null,
  _quickSetupLoadedOnce: false,
  activeFlyoutRoute: null,
  helpModal: null, // active topic key for contextual card help
  selectedWebDocTopic: 'quick-start',
  helpReturnRoute: 'cockpit',
  modalNote: { topic: '', text: '', mtime: 0 },
  notes: {
    list: [],
    activeTopic: 'general',
    currentContent: '',
    currentMtime: 0,
    mtimes: {}
  },
  isHudCollapsed: (() => {
    const v = safeStorageGet('localStorage', 'sys_gw_hud_collapsed', '');
    if (v === '1' || v === 'true') return true;
    if (v === '0' || v === 'false') return false;
    return typeof window !== 'undefined' && window.innerWidth <= 640;
  })(),
  _hudExplicitlyExpanded: false,
  isDrawerOpen: false,
  busyMessage: '',
  updateInfo: {
    current_version: COCKPIT_DEFAULTS.APP_FALLBACK_VER,
    latest_version: COCKPIT_DEFAULTS.APP_FALLBACK_VER,
    update_available: false,
    auto_update: false,
    last_checked: '',
    last_error: '',
    last_error_ts: '',
    last_cause: '',
    last_recommendation: '',
    last_fix_desc: '',
    manual_retry_hint: '',
    rolled_back_to: '',
    checking: false,
    updating: false
  },
  destSearchQuery: '',
  manualCityPicker: null, // { city: string, loading: bool, servers: [] }
  status: {
    connected: false,
    interface: COCKPIT_DEFAULTS.INTERFACE,
    provider: '',
    provider_configured: false,
    auto_connect: true,
    clock_sync_mode: 'auto_https',
    ipv6_mode: 'block',
    dns_mode: 'provider',
    location: '',
    city: '',
    hostname: '',
    endpoint: '',
    external_ip: '',
    internal_ip: '',
    handshake_age_seconds: 0,
    transfer_rx_bytes: 0,
    transfer_tx_bytes: 0,
    kill_switch: true,
    gate_select: 'pool',
    gate_select_display: 'Provider Pool',
    server_group: 'standard',
    autopilot_enabled: true,
    standby_ready: false,
    standby_pinned: false,
    standby_host: '',
    wg_server_active: false,
    cpu_load_pct: 0,
    ram_used_pct: 0,
    load_threshold: COCKPIT_DEFAULTS.LOAD_THRESHOLD,
    latency_ms: 0.0,
    locked: false,
    debug_active: false,
    board: 'Router',
    openwrt_version: '',
    router_hostname: '',
    site_label: '',
    mtu: COCKPIT_DEFAULTS.MTU,
    mtu_fix: true,
    remote_guard_enabled: false,
    tunnel_protocol: 'wireguard',
    ovpn_installed: false,
    ovpn_active: false,
    ovpn_stealth_fallback: false,
    ovpn_active_profile: '',
    ram_total_mb: 0,
    cpu_cores: 0,
    flash_total_mb: 0,
    flash_free_mb: 0,
    recent_destinations: [],
    configured: true,
    _telemetryHydrated: false
  },
  providerCatalog: {
    loaded: false,
    syncing: false,
    remote_sync_mode: 'manual',
    last_synced: '',
    source: 'builtin',
    global_advisory: null,
    providers: {}
  },
  domainFilterQuery: '',
  interfaceSearchQuery: '',
  interfaceSearchOpen: false,
  interfaceSearchModal: null,
  kbSearch: {
    query: '',
    matches: [],
    topics: [],
    activeIdx: 0,
    wrapNotice: '',
    showTopicList: false
  },
  destinations: [],
  recentDestinations: [],
  aliases: {},
  userAliases: {},
  airports: {},
  configs: [],
  ovpn: {
    installed: false,
    kmod_tun: false,
    active: false,
    protocol: 'wireguard',
    stealth_fallback: false,
    active_profile: '',
    has_credentials: false,
    flash_free_mb: 0,
    profiles: [],
    loading: false
  },
  diagnostics: {
    type: 'alerts',
    logs: []
  },
  splitTunnel: {
    loaded: false,
    domains: [],
    devices: [],
    rules: [],
    subnets: [],
    interfaces: [],
    bypassedInterfaces: [],
    presetsMtime: 0
  },
  settings: {},
  speedtest: {
    running: false,
    result: null,
    error: null
  },
  leakTest: {
    running: false,
    result: null,
    error: null
  },
  backups: [],
  notifications: {
    loading: false,
    testing: false,
    installingSmtp: false,
    shreddingSmtp: false,
    testResult: null,
    savedSuccess: false,
    mtime: 0,
    config: {
      enabled: false,
      service: 'ntfy',
      ntfy_topic: '',
      ntfy_server: COCKPIT_DEFAULTS.NTFY_SERVER,
      discord_webhook: '',
      discord_webhook_set: false,
      telegram_bot_token: '',
      telegram_bot_token_set: false,
      telegram_chat_id: '',
      generic_url: '',
      smtp_engine_installed: false,
      smtp_engine_bin: 'none',
      smtp_host: '',
      smtp_port: COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS,
      smtp_security: 'starttls',
      smtp_from: '',
      smtp_to: '',
      smtp_user: '',
      smtp_pass: '',
      smtp_pass_set: false,
      deadman_enabled: false,
      deadman_url: '',
      throttle_minutes: COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN,
      wan_down_threshold_min: COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN,
      key_age_days: COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS,
      notify_peer_connect: false
    }
  },
  server: {
    active: false,
    port: COCKPIT_DEFAULTS.SERVER_PORT,
    subnet: COCKPIT_DEFAULTS.SERVER_SUBNET,
    pubkey: '',
    endpoint: '',
    clients: []
  },
  navCollapsed: {},
  configsTab: 'wireguard',
  supportEmailModal: null,
  smtpVaultModal: null,
  clientModal: null,
  staticModal: null,
  viewConfigModal: null,
  vaultStatus: {},
  uciChecklist: null,
  workloadOptimizer: {
    selectedProfile: '',
    loading: false,
    applying: false,
    data: null
  },
  deviceInspector: {
    ip: '',
    name: '',
    loading: false,
    data: null
  },
  bottleneck: {
    running: false,
    data: null
  },
  mtuProbe: {
    running: false,
    data: null
  },
  dnsRace: {
    running: false,
    data: null
  },
  healthCard: {
    loading: false,
    data: null
  },
  debugRecorder: {
    loading: false,
    submitting: false,
    analyzing: false,
    cleaning: false,
    fixingId: '',
    analyzer: null,
    data: null
  },
  repairWizard: {
    running: false,
    steps: null,
    status: null,
    message: null
  },
  latencyBenchmark: {
    running: false,
    results: null,
    error: null
  },
  portForward: {
    enabled: false,
    active: false,
    port: 0,
    gateway: '',
    protocol: '',
    target_ip: '',
    target_port: '',
    expires_in: 0
  },
  interfaces: [],
  conflicts: [],
  usage: null,
  destinationsLoaded: false,
  maintenance: { loaded: false, autopilot: null, standby: null, firewall: null, cron: null },
  help: { topic: 'main', topics: [], text: '', deals: [] },
  auth: { visible: false, error: '', busy: false },
  cardOpen: {},
  cardPopup: {
    active: false,
    cardId: '',
    renderingPopup: false,
    loading: false,
    committing: false,
    cancelling: false,
    undoStack: []
  },
  lastSyncAt: 0,
  _lastLocalMutationAt: 0,
  _lastSeenConfMtime: 0,
  _lastExternalConfToastAt: 0,
  i18n: { lang: 'en', packInstalled: false, packSize: 0, dictionary: {}, modalOpen: false },
  wizard: {
    step: 1,
    provider: '',
    key: '',
    token: '',
    country: 'us',
    city: 'charlotte',
    gateSelect: 'pool',
    serverGroup: 'standard',
    killSwitch: true,
    autopilot: true,
    autoConnect: true,
    clockSyncMode: 'auto_https',
    ipv6Mode: 'block',
    dnsMode: 'provider',
    loadThreshold: COCKPIT_DEFAULTS.LOAD_THRESHOLD,
    autoUpdate: false,
    submitting: false
  }
};
window.state = state;

// 5S-01: On phone viewports (<= 640px), keep HUD collapsed on non-Cockpit routes
// unless the user explicitly tapped Expand (#hud-toggle-btn).
(() => {
  if (typeof window === 'undefined') return;
  let _curRoute = state.currentRoute || 'cockpit';
  Object.defineProperty(state, 'currentRoute', {
    configurable: true,
    enumerable: true,
    get() { return _curRoute; },
    set(nextRoute) {
      const prev = _curRoute;
      _curRoute = nextRoute;
      if (nextRoute && nextRoute !== prev && nextRoute !== 'cockpit' && window.innerWidth <= 640) {
        if (!state._hudExplicitlyExpanded) {
          state.isHudCollapsed = true;
        }
      }
    }
  });
  if (typeof document !== 'undefined' && !document._wgopHudExpandTrackerBound) {
    document._wgopHudExpandTrackerBound = true;
    document.addEventListener('click', (e) => {
      const btn = e.target && typeof e.target.closest === 'function' ? e.target.closest('#hud-toggle-btn') : null;
      if (!btn) return;
      // Track explicit user Expand vs Collapse intent (runs in capture before toggle flips state.isHudCollapsed)
      state._hudExplicitlyExpanded = Boolean(state.isHudCollapsed);
    }, true);
  }
})();

// ---------------------------------------------------------------------------
// Collapsible Card Engine (Session-Persistent + Default State per Card)
// Primary action cards start EXPANDED; heavy/reference tools start COLLAPSED
// ---------------------------------------------------------------------------
export const CARD_STORAGE_KEY = 'sys_gw_cards_v4';
export const CARD_DEFAULTS = {
  'cockpit-flight-deck': true,
  'configs-installed': true,
  'maint-watchdog-group': true,
  'maint-repair': true,
  'maint-cron': false,
  'maint-firewall': false,
  'server-hangar': true,
  'server-remote-guard': false,
  'server-profile-cfg': false,
  'settings-core': true,
  'settings-card-network': true,
  'settings-card-shield': false,
  'settings-card-stealth': false,
  'settings-card-appearance': false,
  'settings-vault': false,
  'settings-aliases': false,
  'settings-workload': false,
  'settings-dns-race': false,
  'settings-mtu': false,
  'settings-portforward': false,
  'settings-advanced': false,
  'software-updates': false,
  'settings-report-cleanup': false,
  'diag-usage': true,
  'diag-logs': true,
  'diag-support-debug': false,
  'diag-checklist': false,
  'diag-mtu': false,
  'diag-dns-race': false,
  'diag-workload': false,
  'diag-healthcard': false,
  'diag-compliance': false,
  'diag-prometheus': false,
  'split-devices': true,
  'split-presets': false,
  'split-domains': false,
  'split-interfaces': false,
  'speedtest-regional': false,
  'notif-engine': true,
  'notif-matrix': false
};

try {
  safeStorageRemove('sessionStorage', 'wgopilot_cards_v1');
  safeStorageRemove('sessionStorage', 'wgopilot_cards_v2');
  safeStorageRemove('sessionStorage', 'sys_gw_cards_v2');
  safeStorageRemove('sessionStorage', 'sys_gw_cards_v3');
  const savedCards = JSON.parse(safeStorageGet('sessionStorage', CARD_STORAGE_KEY, '{}') || '{}');
  if (savedCards && typeof savedCards === 'object') {
    state.cardOpen = savedCards;
  }
} catch (e) {}

export function isCardOpen(cardId, defaultOpen = true) {
  if (state.cardPopup?.active && state.cardPopup.cardId === cardId) {
    return !!state.cardPopup.renderingPopup;
  }
  if (Object.prototype.hasOwnProperty.call(state.cardOpen, cardId)) {
    return !!state.cardOpen[cardId];
  }
  if (cardId === 'configs-dropzone') {
    return ((state.configs?.length || 0) + (state.ovpn?.profiles?.length || 0)) === 0;
  }
  if (cardId === 'ovpn-engine') {
    return Boolean(state.ovpn?.installed || state.status?.ovpn_installed || state.ovpn?.active || state.status?.ovpn_active);
  }
  return Object.prototype.hasOwnProperty.call(CARD_DEFAULTS, cardId) ? !!CARD_DEFAULTS[cardId] : !!defaultOpen;
}
window.isCardOpen = isCardOpen;

const PARENT_CARD_GROUP_MAP = {
  'cockpit-gateway': 'cockpit-flight-deck',
  'cockpit-controls': 'cockpit-flight-deck',
  'maint-autopilot': 'maint-watchdog-group',
  'maint-standby': 'maint-watchdog-group',
  'server-remote-guard': 'server-hangar',
  'server-profile-cfg': 'server-hangar'
};

export function setCardOpen(cardId, open, shouldRender = true) {
  if (state.cardPopup?.active && state.cardPopup.cardId === cardId) {
    return;
  }
  state.cardOpen[cardId] = !!open;
  if (open && PARENT_CARD_GROUP_MAP[cardId]) {
    state.cardOpen[PARENT_CARD_GROUP_MAP[cardId]] = true;
  }
  if (cardId === 'settings-advanced') {
    state.showAdvancedSettings = !!open;
  }
  try {
    safeStorageSet('sessionStorage', CARD_STORAGE_KEY, JSON.stringify(state.cardOpen));
  } catch (e) {}
  if (shouldRender) renderContentArea();
}
window.setCardOpen = setCardOpen;

export function toggleCard(cardId) {
  if (state.cardPopup?.active && state.cardPopup.cardId === cardId) {
    return;
  }
  const nextOpen = !isCardOpen(cardId);
  setCardOpen(cardId, nextOpen, true);
  if (nextOpen) {
    if ((cardId === 'settings-workload' || cardId === 'diag-workload') && !state.workloadOptimizer?.data && typeof window.selectWorkloadProfile === 'function') {
      window.selectWorkloadProfile(state.workloadOptimizer?.selectedProfile || 'streaming');
    } else if (cardId === 'diag-support-debug' && !state.debugRecorder?.data && typeof window.loadSupportDebugStatus === 'function') {
      window.loadSupportDebugStatus('diag-support-debug');
    } else if (cardId === 'diag-compliance' && !state.compliance && !state.complianceReport) {
      if (typeof window.WGOPilotApp?.runComplianceAudit === 'function') window.WGOPilotApp.runComplianceAudit();
      else if (typeof window.fetchRouteData === 'function') window.fetchRouteData('diagnostics');
    } else if (cardId === 'diag-prometheus' && !state.metrics && !state.metricsData) {
      if (typeof window.WGOPilotApp?.refreshMetrics === 'function') window.WGOPilotApp.refreshMetrics();
      else if (typeof window.refreshPrometheusMetrics === 'function') window.refreshPrometheusMetrics();
      else if (typeof window.fetchRouteData === 'function') window.fetchRouteData('diagnostics');
    } else if (cardId === 'settings-report-cleanup' && !state.debugRecorder?.data && typeof window.ensureCardPopupData === 'function') {
      window.showFlightProgressModal?.('Loading Report Cleanup Status...', 'Checking /tmp RAM diagnostic files & schedule — please wait...', 80);
      Promise.resolve(window.ensureCardPopupData('settings-report-cleanup')).finally(() => {
        window.hideFlightProgressModal?.();
        renderContentArea();
      });
    }
  }
}
window.toggleCard = toggleCard;

export function escapeHtml(s) {
  return String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}
window.escapeHtml = escapeHtml;

export function escapeJsAttr(s) {
  return escapeHtml(
    String(s ?? '')
      .replace(/\\/g, '\\\\')
      .replace(/'/g, "\\'")
      .replace(/\r/g, '\\r')
      .replace(/\n/g, '\\n')
      .replace(/\u2028/g, '\\u2028')
      .replace(/\u2029/g, '\\u2029')
  );
}
window.escapeJsAttr = escapeJsAttr;

export function slugifyUnicodeIdentifier(raw, fallbackPrefix = 'page', maxLen = 64) {
  const trimmed = String(raw ?? '').trim();
  if (!trimmed) return '';
  let ascii = trimmed
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9_-]+/g, '-')
    .replace(/-+/g, '-')
    .replace(/^[-_]+|[-_]+$/g, '')
    .slice(0, maxLen);
  if (ascii.length >= 2 && /^[a-z0-9]/.test(ascii)) {
    return ascii;
  }
  let h = 2166136261;
  for (let i = 0; i < trimmed.length; i++) {
    h ^= trimmed.charCodeAt(i);
    h = Math.imul(h, 16777619) >>> 0;
  }
  return `${fallbackPrefix}-${h.toString(16)}`.slice(0, maxLen);
}
window.slugifyUnicodeIdentifier = slugifyUnicodeIdentifier;

export function applyBrowserTranslateGuards(root = document) {
  if (!root || typeof root.querySelectorAll !== 'function') return;
  const techSelectors = 'code, pre, kbd, samp, .mono, .hud-pill-value, .server-host-mono, [data-notranslate]';
  root.querySelectorAll(techSelectors).forEach(el => {
    if (!el.hasAttribute('translate')) {
      el.setAttribute('translate', 'no');
      el.classList.add('notranslate');
    }
  });
}
window.applyBrowserTranslateGuards = applyBrowserTranslateGuards;

const _searchDebounceTimers = {};
export function bindDebouncedSearchInput(inputEl, {
  key,
  stateField,
  delayMs = 120,
  resolveInput,
  onAfterRender,
  bindEscape = true
} = {}) {
  if (!inputEl || !stateField) return;
  const timerKey = key || inputEl.id || stateField;
  const findFresh = typeof resolveInput === 'function'
    ? resolveInput
    : () => (inputEl.id ? document.getElementById(inputEl.id) : null);

  if (bindEscape) {
    inputEl.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && e.target.value) {
        e.stopPropagation();
        if (_searchDebounceTimers[timerKey]) {
          clearTimeout(_searchDebounceTimers[timerKey]);
          delete _searchDebounceTimers[timerKey];
        }
        e.target.value = '';
        state[stateField] = '';
        renderContentArea();
        findFresh()?.focus({ preventScroll: true });
      }
    });
  }

  inputEl.addEventListener('input', (e) => {
    state[stateField] = e.target.value;
    if (_searchDebounceTimers[timerKey]) {
      clearTimeout(_searchDebounceTimers[timerKey]);
    }
    _searchDebounceTimers[timerKey] = setTimeout(() => {
      delete _searchDebounceTimers[timerKey];
      if (inputEl.isConnected === false) return;
      const curEl = findFresh();
      if (!curEl) return;
      const wasFocused = (typeof document !== 'undefined' && document.activeElement === curEl);
      let selStart = null;
      let selEnd = null;
      if (wasFocused && typeof curEl.selectionStart === 'number') {
        selStart = curEl.selectionStart;
        selEnd = typeof curEl.selectionEnd === 'number' ? curEl.selectionEnd : selStart;
      }
      renderContentArea();
      const fresh = findFresh();
      if (fresh && wasFocused) {
        fresh.focus({ preventScroll: true });
        if (selStart !== null && typeof fresh.setSelectionRange === 'function') {
          const len = String(fresh.value || '').length;
          fresh.setSelectionRange(Math.min(selStart, len), Math.min(selEnd, len));
        }
      }
      if (typeof onAfterRender === 'function') {
        onAfterRender(fresh);
      }
    }, delayMs);
  });
}
window.bindDebouncedSearchInput = bindDebouncedSearchInput;

export function formatBytes(bytes) {
  const n = Number(bytes);
  if (!Number.isFinite(n) || n <= 0) return '0 B';
  const k = 1024;
  const sizes = ['B', 'KB', 'MB', 'GB', 'TB'];
  const i = Math.min(sizes.length - 1, Math.floor(Math.log(n) / Math.log(k)));
  return parseFloat((n / Math.pow(k, i)).toFixed(2)) + ' ' + sizes[i];
}
window.formatBytes = formatBytes;

export function formatMonthName(mStr) {
  if (typeof mStr !== 'string' || !mStr.includes('-')) return String(mStr || 'Current Month');
  const [y, m] = mStr.split('-');
  const names = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  const idx = parseInt(m, 10) - 1;
  return (names[idx] ? `${names[idx]} ${y}` : mStr);
}
window.formatMonthName = formatMonthName;

export function getCockpitTimeFormat() {
  const fmt = String(state.settings?.time_format || state.settings?.TIME_FORMAT || state.status?.time_format || '24h').toLowerCase();
  return fmt === '12h' ? '12h' : '24h';
}
window.getCockpitTimeFormat = getCockpitTimeFormat;

function _format24hHourMin(h, m = 0, mode = getCockpitTimeFormat()) {
  const hh = ((Number(h) % 24) + 24) % 24;
  const mm = Math.max(0, Math.min(59, Number(m) || 0));
  const mmStr = String(mm).padStart(2, '0');
  if (mode === '12h') {
    const ampm = hh >= 12 ? 'PM' : 'AM';
    const h12 = (hh % 12) || 12;
    return `${h12}:${mmStr} ${ampm}`;
  }
  return `${String(hh).padStart(2, '0')}:${mmStr}`;
}

export function formatCockpitTime(val, forceMode = null) {
  if (val === null || val === undefined || val === '') return '';
  const mode = forceMode || getCockpitTimeFormat();
  if (val instanceof Date) {
    if (Number.isNaN(val.getTime())) return '';
    return _format24hHourMin(val.getHours(), val.getMinutes(), mode);
  }
  if (typeof val === 'number') {
    if (val >= 0 && val <= 24 && Number.isInteger(val)) {
      return _format24hHourMin(val, 0, mode);
    }
    if (val > 1000000000) {
      const d = new Date(val < 10000000000 ? val * 1000 : val);
      return _format24hHourMin(d.getHours(), d.getMinutes(), mode);
    }
  }
  const s = String(val).trim();
  const mRange = /^(\d{1,2})(?::(\d{2}))?\s*(?:-|–|to|→)\s*(\d{1,2})(?::(\d{2}))?$/i.exec(s);
  if (mRange) {
    return `${_format24hHourMin(mRange[1], mRange[2] || 0, mode)} – ${_format24hHourMin(mRange[3], mRange[4] || 0, mode)}`;
  }
  const mHm = /^(\d{1,2}):(\d{2})(?::(\d{2}))?$/.exec(s);
  if (mHm) {
    return _format24hHourMin(mHm[1], mHm[2], mode);
  }
  if (/^\d{1,2}$/.test(s) && Number(s) >= 0 && Number(s) <= 24) {
    return _format24hHourMin(Number(s), 0, mode);
  }
  if (/^\d{10,13}$/.test(s)) {
    const n = Number(s);
    const d = new Date(n < 10000000000 ? n * 1000 : n);
    return _format24hHourMin(d.getHours(), d.getMinutes(), mode);
  }
  const mIso = /^(\d{4}-\d{2}-\d{2})[T ](\d{1,2}):(\d{2})(?::\d{2})?/.exec(s);
  if (mIso) {
    return `${mIso[1]} ${_format24hHourMin(mIso[2], mIso[3], mode)}`;
  }
  return s;
}
window.formatCockpitTime = formatCockpitTime;

export function formatCockpitHourOption(hour24) {
  const h = ((Number(hour24) % 24) + 24) % 24;
  const h24Str = `${String(h).padStart(2, '0')}:00`;
  if (getCockpitTimeFormat() === '12h') {
    return `${_format24hHourMin(h, 0, '12h')} (${h24Str})`;
  }
  return h24Str;
}
window.formatCockpitHourOption = formatCockpitHourOption;

window.getDynamicLanPrefix = getDynamicLanPrefix;
window.getDynamicLanExampleIp = getDynamicLanExampleIp;
window.getDynamicLanSubnetExample = getDynamicLanSubnetExample;
window.getDynamicRemoteLanSubnetExample = getDynamicRemoteLanSubnetExample;
window.getDynamicServerDefaultDns = getDynamicServerDefaultDns;

// ==============================================================================
// Attached Right-Side Sidebar Flyout Submenu & Single-Section / Show-All Filtering
// ==============================================================================
export const ROUTE_FLYOUT_SECTIONS = Object.freeze({
  'configs': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'configs-sec-list', icon: '📁', label: 'Installed Tunnel Profiles (.conf / .ovpn)', cards: ['configs-installed'] },
    { id: 'configs-sec-dropzone', icon: '📥', label: 'Multi-File Dropzone Upload', cards: ['configs-dropzone'] },
    { id: 'configs-sec-ovpn', icon: '🛡️', label: 'OpenVPN® Engine & Stealth TCP :443', cards: ['ovpn-engine'] }
  ],
  'quick-setup': [
    { id: 'all', icon: '📑', label: 'Show All Wizards', isShowAll: true },
    { id: 'qs-provider-wizard', icon: '🧭', label: '3-Step Provider, Key & First-Flight Wizard', cards: ['qs-provider-wizard'] },
    { id: 'qs-streaming-bypass', icon: '📺', label: 'Keep Streaming TVs & Banking Working', cards: ['qs-streaming-bypass'] },
    { id: 'qs-self-healing', icon: '🤖', label: 'Auto-Fix Drops & Slow Servers', cards: ['qs-self-healing'] },
    { id: 'qs-family-shield', icon: '🛡️', label: 'Block Ads, Trackers & Malware', cards: ['qs-family-shield'] },
    { id: 'qs-dial-home', icon: '🏠', label: 'Connect Back Home While Traveling', cards: ['qs-dial-home'] },
    { id: 'qs-outage-alerts', icon: '🔔', label: 'Get Alerts If Internet or VPN Drops', cards: ['qs-outage-alerts'] },
    { id: 'qs-restricted-wifi', icon: '🏨', label: 'Connect Safely on Hotel & Public Wi-Fi', cards: ['qs-restricted-wifi'] },
    { id: 'qs-ovpn-fallback', icon: '🛟', label: 'Bypass Blocked Hotel & Office Wi-Fi', cards: ['qs-ovpn-fallback'] },
    { id: 'qs-console-nat', icon: '🎮', label: 'Fix Game Console Strict NAT (PS5 / Xbox)', cards: ['qs-console-nat'] },
    { id: 'qs-datacap-saver', icon: '📶', label: 'Save Data on Cellular & Metered Hotspots', cards: ['qs-datacap-saver'] }
  ],
  'split-tunnel': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'split-sec-devices', icon: '📱', label: 'Connected LAN Devices', cards: ['split-devices'] },
    { id: 'split-sec-presets', icon: '🌳', label: '1-Click App & Domain Tree', cards: ['split-presets'] },
    { id: 'split-sec-domains', icon: '🔀', label: 'Custom Domain & App Rules', cards: ['split-domains'] },
    { id: 'split-sec-interfaces', icon: '📶', label: 'Network Interface & Wi-Fi Bypass', cards: ['split-interfaces'] }
  ],
  'server-mode': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'srv-sec-clients', icon: '📱', label: 'Status, Provision Client & Peer List', cards: ['server-hangar'] },
    { id: 'srv-sec-profile', icon: '⚙️', label: 'Remote Client Profile & Routing Policy', cards: ['server-hangar', 'server-profile-cfg'] },
    { id: 'srv-sec-guard', icon: '🛫', label: 'Remote Management Guard (Away Mode)', cards: ['server-hangar', 'server-remote-guard'] },
    { id: 'srv-sec-isolation', icon: '🛡️', label: 'Guest LAN Isolation & Double-Hop', cards: ['server-hangar'] }
  ],
  'speedtest': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'speed-sec-main', icon: '⚡', label: 'Real-Time Tunnel Speedometer', cards: ['speedtest-main'] },
    { id: 'speed-sec-bottleneck', icon: '⚖️', label: 'ISP WAN vs. VPN Bottleneck Analyzer', cards: ['speedtest-bottleneck'] },
    { id: 'speed-sec-regional', icon: '📡', label: 'Multi-Server Regional Latency Benchmark', cards: ['speedtest-regional'] }
  ],
  'diagnostics': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'diag-sec-recorder', icon: '🎙️', label: '12-Pt Self-Analyzer, Recorder & Domain Checker', cards: ['diag-support-debug'] },
    { id: 'diag-sec-bottleneck', icon: '🔎', label: 'Bottleneck, Bandwidth & Ping Trend', cards: ['diag-bottleneck', 'diag-usage'] },
    { id: 'diag-sec-logs', icon: '📋', label: 'Master Diagnostics & Incident Stream', cards: ['diag-logs'] },
    { id: 'diag-sec-checklist', icon: '🔍', label: 'UCI & Kernel Configuration Checklist', cards: ['diag-checklist'] },
    { id: 'diag-sec-tuning', icon: '⚡', label: 'Auto-MTU, DNS Race, Workload & Flight Data Card', cards: ['diag-mtu', 'diag-dns-race', 'diag-workload', 'diag-healthcard'] },
    { id: 'diag-sec-compliance', icon: '🏛️', label: 'Compliance Audit & Prometheus® Telemetry', cards: ['diag-compliance', 'diag-prometheus'] }
  ],
  'maintenance': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'maint-sec-watchdog', icon: '🛡️', label: 'Autopilot & Warm Standby', cards: ['maint-watchdog-group', 'maint-autopilot', 'maint-standby'] },
    { id: 'maint-sec-repair', icon: '🛠️', label: 'Repair Wizard, Updates & Network Restart', cards: ['maint-repair', 'software-updates', 'maint-restart'] },
    { id: 'maint-sec-cron', icon: '⏰', label: 'Scheduled Maintenance (Cron)', cards: ['maint-cron'] },
    { id: 'maint-sec-firewall', icon: '🧱', label: 'Firewall & Kill-Switch Audit', cards: ['maint-firewall'] }
  ],
  'settings': [
    { id: 'all', icon: '📑', label: 'Show All Sections', isShowAll: true },
    { id: 'settings-sec-tunnel', icon: '🛫', label: 'Tunnel, Provider & Failover', cards: ['settings-core', 'settings-sec-tunnel'] },
    { id: 'settings-sec-network', icon: '🌐', label: 'Network, DNS, Captive Portal & MTU', cards: ['settings-card-network', 'settings-sec-network', 'settings-workload', 'settings-dns-race', 'settings-mtu'] },
    { id: 'settings-sec-vault', icon: '🔐', label: 'Hardware Vault, Aliases & Port Forward', cards: ['settings-vault', 'settings-aliases', 'settings-portforward'] },
    { id: 'settings-sec-shield', icon: '🛡️', label: 'Threat Shield, RAM Cap & Schedule', cards: ['settings-card-shield', 'settings-sec-shield'] },
    { id: 'settings-sec-appearance', icon: '🎨', label: 'Theme, Language & Onboarding Wizard', cards: ['settings-card-appearance', 'settings-sec-appearance'] },
    { id: 'settings-sec-stealth', icon: '🕵️', label: 'Travel, Privacy Standby & Anti-DPI', cards: ['settings-card-stealth', 'settings-sec-stealth'] },
    { id: 'settings-sec-advanced', icon: '🔬', label: 'Advanced Kernel & Cleanup', cards: ['settings-advanced', 'settings-report-cleanup'] }
  ]
});
window.ROUTE_FLYOUT_SECTIONS = ROUTE_FLYOUT_SECTIONS;

export const ROUTE_EXPANDABLE_CARDS = Object.freeze({
  'configs': ['configs-installed', 'configs-dropzone', 'ovpn-engine'],
  'settings': ['settings-core', 'settings-card-network', 'settings-vault', 'settings-aliases', 'settings-portforward', 'settings-card-shield', 'settings-card-appearance', 'settings-card-stealth', 'settings-advanced', 'settings-report-cleanup'],
  'diagnostics': ['diag-support-debug', 'diag-usage', 'diag-logs', 'diag-checklist', 'diag-mtu', 'diag-dns-race', 'diag-workload', 'diag-healthcard', 'diag-compliance', 'diag-prometheus'],
  'server-mode': ['server-hangar', 'server-profile-cfg', 'server-remote-guard', 'server-isolation-card'],
  'maintenance': ['maint-watchdog-group', 'software-updates', 'maint-cron', 'maint-firewall'],
  'split-tunnel': ['split-devices', 'split-presets', 'split-domains', 'split-interfaces']
});

function _getRouteVisibleExpandableCards(route) {
  const r = String(route || state.currentRoute || 'cockpit');
  let base = ROUTE_EXPANDABLE_CARDS[r] || [];
  if (r === 'maintenance' && Array.isArray(state.repairWizard?.steps) && state.repairWizard.steps.length > 0) {
    base = [base[0], 'maint-repair', ...base.slice(1)];
  }
  const activeSec = getRouteActiveSection(r);
  if (!activeSec || activeSec === 'all') return base;
  const secDef = (ROUTE_FLYOUT_SECTIONS[r] || []).find(s => s.id === activeSec);
  if (secDef && Array.isArray(secDef.cards)) {
    const scoped = base.filter(cid => secDef.cards.includes(cid));
    if (scoped.length > 0) return scoped;
  }
  return base;
}

export function areAllRouteCardsExpanded(route) {
  const cards = _getRouteVisibleExpandableCards(route);
  if (!cards.length) return false;
  return cards.every(cid => isCardOpen(cid));
}
window.areAllRouteCardsExpanded = areAllRouteCardsExpanded;

export function toggleExpandAllRouteCards(route) {
  const r = String(route || state.currentRoute || 'cockpit');
  const cards = _getRouteVisibleExpandableCards(r);
  if (!cards.length) return;
  const nextOpen = !areAllRouteCardsExpanded(r);
  cards.forEach(cid => setCardOpen(cid, nextOpen, false));
  renderContentArea();
}
window.toggleExpandAllRouteCards = toggleExpandAllRouteCards;

export function getDynamicFlyoutSections(route) {
  const sections = ROUTE_FLYOUT_SECTIONS[route];
  if (!sections) return null;
  if (route !== 'configs') return sections;
  const ovpnInstalled = Boolean(state.ovpn?.installed || state.status?.ovpn_installed);
  return sections.map(sec => {
    if (sec.id === 'configs-sec-list') {
      return { ...sec, label: ovpnInstalled ? 'Installed Tunnel Profiles (.conf / .ovpn)' : 'Installed Tunnel Profiles (.conf)' };
    }
    if (sec.id === 'configs-sec-ovpn') {
      return { ...sec, label: ovpnInstalled ? 'OpenVPN® Engine & Stealth TCP :443' : 'OpenVPN® Engine (Optional — Not Installed)' };
    }
    return sec;
  });
}
window.getDynamicFlyoutSections = getDynamicFlyoutSections;

export function renderRouteFilterAndExpandHeader(route) {
  const r = String(route || state.currentRoute || 'cockpit');
  const activeSec = getRouteActiveSection(r);
  const isFiltered = Boolean(activeSec && activeSec !== 'all');
  const cards = _getRouteVisibleExpandableCards(r);
  const hasExpandToggle = cards.length >= 2;
  if (!isFiltered && !hasExpandToggle) return '';

  let secLabel = activeSec;
  if (isFiltered) {
    const dynList = getDynamicFlyoutSections(r) || ROUTE_FLYOUT_SECTIONS[r] || [];
    const secDef = dynList.find(s => s.id === activeSec);
    if (secDef) secLabel = `${secDef.icon ? secDef.icon + ' ' : ''}${secDef.label}`;
  }
  const allExp = hasExpandToggle ? areAllRouteCardsExpanded(r) : false;

  return `
    <div class="route-filter-expand-bar" style="display: flex; justify-content: ${isFiltered ? 'space-between' : 'flex-end'}; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: ${isFiltered ? '14px' : '12px'}; ${isFiltered ? 'padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.35);' : ''}">
      ${isFiltered ? `
        <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
          <span style="font-size: 12px; font-weight: 700; color: var(--accent-cyan);">📍 Viewing Section: <strong style="color: var(--text-main);">${escapeHtml(secLabel)}</strong></span>
          <button type="button" class="hud-toggle-btn" onclick="window.selectRouteSection('${escapeJsAttr(r)}', 'all')" style="font-size: 11.5px; padding: 4px 10px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;">
            📑 Show All Sections
          </button>
        </div>
      ` : ''}
      ${hasExpandToggle ? `
        <button type="button" class="hud-toggle-btn" onclick="window.toggleExpandAllRouteCards('${escapeJsAttr(r)}')" style="font-size: 11.5px; padding: 5px 12px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);">
          ${allExp ? '▲ Collapse All Cards' : '▼ Expand All Cards'}
        </button>
      ` : ''}
    </div>
  `;
}
window.renderRouteFilterAndExpandHeader = renderRouteFilterAndExpandHeader;

export function isRouteDataReady(route) {
  const r = String(route || state.currentRoute || 'cockpit');
  switch (r) {
    case 'cockpit':
    case 'speedtest':
    case 'setup':
      return true;
    case 'leak-test':
      return Boolean(state.leakTest?.result);
    case 'quick-setup':
      return Boolean(state._quickSetupLoadedOnce);
    case 'servers':
      return Boolean(state.destinationsLoaded && Array.isArray(state.destinations));
    case 'configs':
      return Boolean(state._configsLoadedOnce && Array.isArray(state.configs));
    case 'split-tunnel':
      return Boolean(state._splitTunnelLoadedOnce && state.splitTunnel);
    case 'settings':
      return Boolean(state.settings && state.settings.status === 'ok');
    case 'diagnostics':
      return Boolean(state._diagnosticsLoadedOnce && Array.isArray(state.diagnostics?.logs));
    case 'maintenance':
      return Boolean(state.maintenance?.loaded);
    case 'backup':
      return Boolean(state._backupsLoadedOnce && Array.isArray(state.backups));
    case 'server-mode':
      return Boolean(state._serverLoadedOnce && state.server);
    case 'notifications':
      return Boolean(state.notifications?._loadedOnce);
    case 'help':
      return Boolean(Array.isArray(state.help?.topics) && state.help.topics.length > 0);
    case 'notes':
      return Boolean(state.notes?._savedTopic);
    default:
      return false;
  }
}
window.isRouteDataReady = isRouteDataReady;

export function getRouteActiveSection(route) {
  const r = String(route || state.currentRoute || 'cockpit');
  return state.routeSection?.[r] || 'all';
}
window.getRouteActiveSection = getRouteActiveSection;

export function isRouteSectionVisible(route, sectionId) {
  const active = getRouteActiveSection(route);
  if (!active || active === 'all') return true;
  if (Array.isArray(sectionId)) return sectionId.includes(active);
  return active === sectionId;
}
window.isRouteSectionVisible = isRouteSectionVisible;

export function resolveCardSectionForRoute(route, cardOrSecId) {
  const list = ROUTE_FLYOUT_SECTIONS[route];
  if (!list || !cardOrSecId) return null;
  for (const sec of list) {
    if (sec.id === cardOrSecId) return sec.id;
    if (Array.isArray(sec.cards) && sec.cards.includes(cardOrSecId)) {
      if (cardOrSecId === 'settings-core') return 'all';
      return sec.id;
    }
  }
  return null;
}
window.resolveCardSectionForRoute = resolveCardSectionForRoute;

export function renderRouteSectionHeader(id, icon, title, subtitle = '') {
  return `
    <div ${id ? `id="${escapeHtml(id)}"` : ''} class="route-sec-header-banner">
      <div class="route-sec-header-title">
        <span>${icon}</span>
        <span>${title}</span>
      </div>
      ${subtitle ? `<div class="route-sec-header-sub">${subtitle}</div>` : ''}
    </div>`;
}
window.renderRouteSectionHeader = renderRouteSectionHeader;

export function renderCardHeader({
  id = '',
  icon = '',
  title = '',
  subtitle = '',
  helpTopic = '',
  helpTitle = '',
  relatedKey = '',
  badgesHtml = '',
  open = true,
  inPopup = false,
  collapsible = true,
  hideInPopup = false,
  headerStyle = 'flex-wrap: wrap; gap: 12px;',
  titleStyle = '',
  onToggle = '',
  extraRightHtml = '',
  pinCollapseTopRight = false
} = {}) {
  if (inPopup && hideInPopup) return '';
  const canToggle = collapsible && !inPopup && Boolean(id || onToggle);
  const toggleExpr = canToggle ? (onToggle || `window.toggleCard('${escapeJsAttr(id)}')`) : '';
  const relKey = relatedKey === false ? '' : (relatedKey || helpTopic || id);
  const relatedHtml = relKey && typeof window.renderRelatedMenuBtn === 'function' ? window.renderRelatedMenuBtn(relKey) : '';
  const plainTitle = String(title).replace(/<[^>]+>/g, '').trim();
  const helpBtn = helpTopic
    ? `<button type="button" class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('${escapeJsAttr(helpTopic)}')" title="${escapeHtml(helpTitle || `Learn about ${plainTitle}`)}">ℹ️ Help</button>`
    : '';
  const titleActionsHtml = (helpBtn || relatedHtml)
    ? `<span style="display: inline-flex; align-items: center; gap: 6px; white-space: nowrap; flex-shrink: 0;">${helpBtn}${relatedHtml}</span>`
    : '';
  const collapseBtn = canToggle
    ? `<button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); ${toggleExpr}">${open ? '▲ Collapse' : '▼ Expand'}</button>`
    : '';
  const extraBtnCount = (String(extraRightHtml || '').match(/<button\b/gi) || []).length;
  const splitActionRow = Boolean(canToggle && extraRightHtml && (pinCollapseTopRight || extraBtnCount >= 3));
  const fullHeaderStyle = `${headerStyle}${canToggle ? ' cursor: pointer;' : ''}`.trim();

  if (splitActionRow) {
    return `
    <div class="card-header"${fullHeaderStyle ? ` style="${fullHeaderStyle}"` : ''}${canToggle ? ` role="button" tabindex="0" onclick="${toggleExpr}"` : ''}>
      <div style="flex: 1 1 100%; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; min-width: 0;">
        <div style="flex: 1 1 auto; min-width: 0;">
          <div class="card-title"${titleStyle ? ` style="${titleStyle}"` : ''}>
            ${icon ? `<span>${icon}</span>` : ''}
            <span>${title}</span>
            ${titleActionsHtml}
            ${badgesHtml || ''}
          </div>
          ${subtitle ? `<div class="u-card-sub">${subtitle}</div>` : ''}
        </div>
        ${collapseBtn}
      </div>
      <div class="u-flex-center-wrap" style="flex: 1 1 100%; margin-left: 0; gap: 8px;" onclick="event.stopPropagation();">${extraRightHtml}</div>
    </div>`;
  }

  const rightContent = `${extraRightHtml || ''}${collapseBtn}`;

  return `
    <div class="card-header"${fullHeaderStyle ? ` style="${fullHeaderStyle}"` : ''}${canToggle ? ` role="button" tabindex="0" onclick="${toggleExpr}"` : ''}>
      <div>
        <div class="card-title"${titleStyle ? ` style="${titleStyle}"` : ''}>
          ${icon ? `<span>${icon}</span>` : ''}
          <span>${title}</span>
          ${titleActionsHtml}
          ${badgesHtml || ''}
        </div>
        ${subtitle ? `<div class="u-card-sub">${subtitle}</div>` : ''}
      </div>
      ${rightContent ? `<div class="u-flex-center-wrap" style="margin-left: auto;" onclick="event.stopPropagation();">${rightContent}</div>` : ''}
    </div>`;
}
window.renderCardHeader = renderCardHeader;

export function renderInputBorderKeyHtml(style = '') {
  return `
    <div class="field-state-legend"${style ? ` style="${style}"` : ''}>
      <span style="font-weight: 700; color: var(--text-main);">Input Border Key:</span>
      <span class="input-border-key-item"><span class="input-border-swatch swatch-recommended"></span> Recommended</span>
      <span class="input-border-key-item"><span class="input-border-swatch swatch-custom"></span> Custom Value</span>
      <span class="input-border-key-item"><span class="input-border-swatch swatch-unsaved"></span> Unsaved</span>
    </div>`;
}
window.renderInputBorderKeyHtml = renderInputBorderKeyHtml;

const _CONFIG_POPUP_CARD_IDS = new Set([
  'software-updates',
  'settings-report-cleanup',
  'ovpn-engine',
  'settings-portforward',
  'maint-autopilot',
  'maint-standby',
  'maint-cron',
  'server-remote-guard',
  'server-profile-cfg',
  'notif-engine'
]);

function _classifyPersistentControlState(el, scopeRoot) {
  const id = String(el.id || '');
  const val = String(el.value ?? '').trim();
  const q = (sel) => (scopeRoot && typeof scopeRoot.querySelector === 'function' ? scopeRoot.querySelector(sel) : null) || document.querySelector(sel);

  // 1. Software Updates & Report Cleanup
  if (id.startsWith('select-autoupdate-mode-')) return val === '1' ? 'recommended' : 'custom';
  if (id === 'set-REPORT_CLEANUP_DAYS') return val === '7d' ? 'recommended' : 'custom';

  // 2. OpenVPN Engine
  if (id === 'ovpn-select-protocol') return val === 'wireguard' ? 'recommended' : 'custom';
  if (id === 'ovpn-vault-user' || id === 'ovpn-vault-pass') return val ? 'custom' : 'inactive';

  // 3. Port Forwarding
  if (id === 'pf-target-ip' || id === 'pf-target-port') return val === '' ? 'inactive' : 'custom';

  // 4. Autopilot Watchdog & Warm Standby
  if (id === 'maint-autopilot-sched' || id === 'select-cron-autopilot') {
    return (val === '*/5 * * * *' || val === '*/2 * * * *') ? 'recommended' : 'custom';
  }
  if (id === 'maint-input-load-thr') return (Number(val) === COCKPIT_DEFAULTS.LOAD_THRESHOLD || Number(val) === 50) ? 'recommended' : 'custom';
  if (id === 'maint-input-max-loss') return (Number(val) === COCKPIT_DEFAULTS.SELF_HEAL_LOSS_PCT || Number(val) === COCKPIT_DEFAULTS.MAX_LOSS_PCT) ? 'recommended' : 'custom';
  if (id === 'maint-input-max-rtt') return (Number(val) === COCKPIT_DEFAULTS.SELF_HEAL_RTT_MS || Number(val) === COCKPIT_DEFAULTS.MAX_RTT_MS) ? 'recommended' : 'custom';
  if (id === 'set-TOD_ROTATION_SCHEDULE') return (!val || val.toLowerCase() === 'off') ? 'inactive' : 'custom';
  if (id === 'maint-standby-select' || id === 'maint-standby-conf-select') return val === '__auto__' ? 'recommended' : 'custom';
  if (id === 'maint-standby-pin-input') return val ? 'custom' : 'inactive';

  // 5. Scheduled Maintenance (Cron) & Daily Flight Window
  if (id === 'select-cron-buildcache') return val === '0 3 * * *' ? 'recommended' : 'custom';
  if (id === 'select-cron-syncairports') return val === '0 4 1 * *' ? 'recommended' : 'custom';
  if (id === 'select-cron-usagetracker') return val === '*/5 * * * *' ? 'recommended' : 'custom';
  if (id === 'maint-flight-sched-mode' || id === 'maint-fs-mode-pop') return val === 'off' ? 'recommended' : 'custom';
  if (id === 'maint-flight-sched-start' || id === 'maint-flight-sched-end') {
    const modeVal = q('#maint-flight-sched-mode')?.value || 'off';
    return modeVal === 'off' ? 'inactive' : 'custom';
  }
  if (id === 'maint-fs-start-pop' || id === 'maint-fs-end-pop') {
    const modeVal = q('#maint-fs-mode-pop')?.value || 'off';
    return modeVal === 'off' ? 'inactive' : 'custom';
  }
  if (id === 'select-cron-capsulesync' || id === 'select-cron-capsulesync-popup') return val !== 'off' ? 'recommended' : 'custom';

  // 6. Inbound VPN Server & Remote Guard
  if (id === 'rg-input-primary-port' || id === 'srv-input-port') return Number(val) === COCKPIT_DEFAULTS.SERVER_PORT ? 'recommended' : 'custom';
  if (id === 'rg-input-fallback-port') return Number(val) === COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ? 'recommended' : 'custom';
  if (id === 'rg-sel-mesh-failover') return val === 'auto' ? 'recommended' : 'custom';
  if (id === 'srv-select-routing') return val === 'full' ? 'recommended' : 'custom';
  if (id === 'srv-input-dns') return val.replace(/\s+/g, '') === getDynamicServerDefaultDns().replace(/\s+/g, '') ? 'recommended' : 'custom';
  if (id === 'srv-input-endpoint') return val === '' ? 'inactive' : 'custom';
  if (id === 'srv-input-keepalive') return (Number(val) === COCKPIT_DEFAULTS.KEEPALIVE || Number(val) === 15) ? 'recommended' : 'custom';

  // 7. Push Notifications & Alerts
  if (id === 'notif-sel-throttle') return Number(val) === COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN ? 'recommended' : 'custom';
  if (id === 'notif-sel-wandown') return Number(val) === COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN ? 'recommended' : 'custom';
  if (id === 'notif-sel-keyage') return Number(val) === COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS ? 'recommended' : 'custom';
  if (id === 'notif-sel-heartbeat') return (val === '0' || !val) ? 'recommended' : 'custom';
  if (id === 'notif-input-ntfy-server' || id === 'notif-input-peer-ntfy-server') return val === COCKPIT_DEFAULTS.NTFY_SERVER ? 'recommended' : 'custom';
  if (id === 'notif-input-smtp-port') return Number(val) === COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ? 'recommended' : 'custom';
  if (id === 'notif-input-smtp-sec') return val === 'starttls' ? 'recommended' : 'custom';
  if (id.startsWith('notif-input-')) return val ? 'custom' : 'inactive';

  // 8. Split-Tunnel Bedtime & Leak Test DNS Shield & Setup Step 3
  if (id === 'set-DEVICE_BEDTIME_SCHEDULE') return val === 'off' ? 'recommended' : 'custom';
  if (id === 'set-DEVICE_BEDTIME_IPS') {
    const bedMode = q('#set-DEVICE_BEDTIME_SCHEDULE')?.value || 'off';
    return (bedMode === 'off' && !val) ? 'inactive' : (val ? 'custom' : 'inactive');
  }
  if (id === 'leak-dns-shield-mode') return val === 'off' ? 'recommended' : 'custom';
  if (id === 'wizard-select-gatemode') return (val === 'pool' || val === 'server') ? 'recommended' : 'custom';
  if (id === 'wizard-select-custom-profile') return val ? 'recommended' : 'inactive';

  return null;
}

export function isControlModifiedByUser(el) {
  if (!el || el.disabled) return false;
  if (!el.hasAttribute('data-initial-val')) return false;
  const initVal = el.getAttribute('data-initial-val') ?? '';
  const curVal = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '');
  return curVal.trim() !== String(initVal).trim();
}
window.isControlModifiedByUser = isControlModifiedByUser;

export function applyCockpitInputBorderStates(root = document) {
  if (!root || typeof root.querySelectorAll !== 'function') return;

  // 1. Ensure Input Border Key legend is present in all persistent configuration cards
  const configCardSelectors = [
    '#software-updates',
    '#settings-report-cleanup',
    '#ovpn-engine',
    '#settings-portforward',
    '#maint-watchdog-group',
    '#maint-cron',
    '#server-remote-guard',
    '#server-profile-cfg',
    '#notif-engine',
    '#wizard-step3-card'
  ];
  configCardSelectors.forEach(sel => {
    root.querySelectorAll(sel).forEach(cardEl => {
      if (cardEl.querySelector('.field-state-legend')) return;
      const headerEl = cardEl.querySelector(':scope > .card-header');
      if (headerEl && headerEl.nextElementSibling) {
        headerEl.insertAdjacentHTML('afterend', renderInputBorderKeyHtml('margin-top: 6px; margin-bottom: 10px;'));
      } else if (!headerEl && cardEl.firstElementChild) {
        // Cards without a .card-header child (e.g. #server-remote-guard, #server-profile-cfg, #wizard-step3-card):
        // only inject when expanded (i.e. when form inputs/selects are actually rendered)
        const firstInput = cardEl.querySelector('input.cockpit-input, select.cockpit-select');
        if (firstInput) {
          const headerFlex = cardEl.querySelector(':scope > div[style*="justify-content: space-between"], :scope > .u-flex-between, :scope > .u-flex-between-wrap');
          if (headerFlex && headerFlex.nextElementSibling) {
            headerFlex.insertAdjacentHTML('afterend', renderInputBorderKeyHtml('margin-bottom: 10px;'));
          } else {
            cardEl.insertAdjacentHTML('afterbegin', renderInputBorderKeyHtml('margin-bottom: 10px;'));
          }
        }
      }
    });
  });

  // Also inject into In-Place Card Popup body if active for a configuration card
  const popBody = document.getElementById('card-popup-body-container');
  if (popBody && state.cardPopup?.active && _CONFIG_POPUP_CARD_IDS.has(state.cardPopup.cardId)) {
    if (!popBody.querySelector('.field-state-legend')) {
      const innerCard = popBody.querySelector(':scope > .card') || popBody;
      innerCard.insertAdjacentHTML('afterbegin', renderInputBorderKeyHtml('margin-bottom: 10px;'));
    }
  }

  // 2. Stamp data-initial-val on all form controls and classify .input-recommended / .input-custom / .input-companion-inactive
  const scopes = [document.getElementById('content-area'), document.getElementById('card-popup-backdrop'), document.getElementById('help-modal-backdrop')].filter(Boolean);
  scopes.forEach(scope => {
    scope.querySelectorAll('input, select, textarea').forEach(el => {
      if (el.type === 'file') return;
      if (!el.hasAttribute('data-initial-val')) {
        el.setAttribute('data-initial-val', el.type === 'checkbox' ? (el.checked ? '1' : '0') : (el.value ?? ''));
      }
    });
    scope.querySelectorAll('input.cockpit-input, select.cockpit-select').forEach(el => {
      const clsType = _classifyPersistentControlState(el, scope);
      if (!clsType) return;
      el.classList.remove('input-recommended', 'input-custom', 'input-companion-inactive');
      if (clsType === 'recommended') el.classList.add('input-recommended');
      else if (clsType === 'custom') el.classList.add('input-custom');
      else if (clsType === 'inactive') el.classList.add('input-companion-inactive');
    });
  });

  // 3. Bind global delegated input/change listener once to track Unsaved edits (.input-unsaved)
  if (!document._cockpitBorderStateBound) {
    document._cockpitBorderStateBound = true;
    const onGlobalInputEdit = (e) => {
      const t = e.target;
      if (!t || !['INPUT', 'SELECT', 'TEXTAREA'].includes(t.tagName)) return;
      if (t.type === 'file' || t.type === 'checkbox') return;
      const scope = t.closest('#card-popup-backdrop') || document.getElementById('content-area') || document;
      const clsType = _classifyPersistentControlState(t, scope);
      const inSettingRow = Boolean(t.closest('.setting-row, .field-state-recommended, .field-state-will-change, .field-state-pending'));
      if (!clsType && !inSettingRow) return;

      const initVal = t.getAttribute('data-initial-val') ?? '';
      const isDirty = String(t.value ?? '') !== String(initVal);
      if (isDirty) {
        t.classList.remove('input-companion-inactive');
        t.classList.add('input-unsaved');
      } else {
        t.classList.remove('input-unsaved');
        if (clsType) {
          t.classList.remove('input-recommended', 'input-custom', 'input-companion-inactive');
          if (clsType === 'recommended') t.classList.add('input-recommended');
          else if (clsType === 'custom') t.classList.add('input-custom');
          else if (clsType === 'inactive') t.classList.add('input-companion-inactive');
        }
      }

      // Dynamic companion updates when parent mode dropdown changes
      if (t.id === 'maint-flight-sched-mode' || t.id === 'maint-fs-mode-pop') {
        const isPop = t.id === 'maint-fs-mode-pop';
        const stEl = scope.querySelector(isPop ? '#maint-fs-start-pop' : '#maint-flight-sched-start');
        const enEl = scope.querySelector(isPop ? '#maint-fs-end-pop' : '#maint-flight-sched-end');
        [stEl, enEl].forEach(cEl => {
          if (!cEl) return;
          cEl.classList.toggle('input-companion-inactive', t.value === 'off');
          if (t.value !== 'off') cEl.classList.add('input-custom');
        });
      }
      if (t.id === 'set-DEVICE_BEDTIME_SCHEDULE') {
        const ipEl = scope.querySelector('#set-DEVICE_BEDTIME_IPS');
        if (ipEl) {
          ipEl.classList.toggle('input-companion-inactive', t.value === 'off' && !ipEl.value.trim());
        }
      }
    };
    document.addEventListener('input', onGlobalInputEdit);
    document.addEventListener('change', onGlobalInputEdit);
  }
}
window.applyCockpitInputBorderStates = applyCockpitInputBorderStates;

export function getAutopilotRecentEventInnerHtml() {
  const apEventStr = String(state.status?.last_autopilot_event || '').trim();
  if (!apEventStr) return '';
  const parts = apEventStr.split('|');
  const evEpoch = Number(parts[0]) || 0;
  const evType = (parts[2] || '').trim().toUpperCase();
  const evTarget = parts[3] || '';
  const evDetail = parts.slice(4).join('|') || '';
  const notableTypes = ['SWAPPED', 'REROUTED', 'THROTTLE_SWAP', 'CONF_DUAL_DOWN', 'CONF_RESTORED', 'OVPN_RESTARTED', 'HEALED', 'STANDBY_SWAP', 'FAILOVER_GATE', 'FAILOVER_FAIL', 'STEALTH_FALLBACK', 'OVPN_FAILOVER', 'OVPN_EXHAUSTED', 'WAN_OUTAGE', 'CLOCK_SYNC', 'TOD_ROTATION', 'FLIGHT_SCHEDULE', 'DEVICE_BEDTIME', 'PEER_CONNECTED'];
  const evLabels = {
    STEALTH_FALLBACK: '🛡️ Switched to OpenVPN® TCP :443',
    OVPN_FAILOVER: '🔄 OpenVPN® Failover',
    OVPN_EXHAUSTED: '⚠️ OpenVPN® → WireGuard® Fallback',
    FAILOVER_GATE: '🔄 Backup Gateway Active',
    FAILOVER_FAIL: '🚨 Failover Retrying',
    WAN_OUTAGE: '📡 WAN Link Restored',
    TOD_ROTATION: '🕒 Time-of-Day Rotation',
    FLIGHT_SCHEDULE: '📅 Flight Schedule',
    DEVICE_BEDTIME: '🌙 Device Bedtime',
    PEER_CONNECTED: '📱 Peer Connected'
  };
  const rawAge = state.status?.last_autopilot_event_age_s;
  const ageSeconds = (rawAge !== undefined && rawAge !== null && String(rawAge).trim() !== '' && Number.isFinite(Number(rawAge)))
    ? Number(rawAge)
    : (evEpoch > 0 ? Math.floor(Date.now() / 1000) - evEpoch : 99999);
  if (!notableTypes.includes(evType) || ageSeconds > 3600 || ageSeconds < 0) return '';
  const ageMin = Math.max(1, Math.round(ageSeconds / 60));
  const evLabel = evLabels[evType] || `⚡ ${evType}`;
  return `
    <button type="button" class="hud-toggle-btn btn-xs btn-state-custom" onclick="window.openAutopilotLog()" style="cursor: pointer; font-size: 11px; padding: 2px 8px; display: inline-flex; align-items: center; gap: 4px; font-weight: 700; color: var(--status-amber); text-align: left;" title="Recent Autopilot Event: ${escapeHtml(evType)} (${escapeHtml(evDetail || evTarget)}) — ${ageMin}m ago. Click to open Autopilot Flight Recorder Log.">
      <span>${escapeHtml(evLabel)}: ${escapeHtml(evTarget || evDetail)} (${ageMin}m ago)</span>
    </button>
  `;
}

export function renderAutopilotRecentEventHtml() {
  const inner = getAutopilotRecentEventInnerHtml();
  if (!inner) {
    return '<div id="cockpit-autopilot-recent-event" style="display:none; margin-top: 4px;"></div>';
  }
  return `<div id="cockpit-autopilot-recent-event" style="margin-top: 4px;">${inner}</div>`;
}


