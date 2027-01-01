import { ubus, callAsyncRpc, testLed, safeStorageGet, safeStorageSet, safeStorageRemove } from './api.js';
import { ensureDocsLoaded, COCKPIT_DEFAULTS, runCockpitRpc, getDynamicLanSubnetExample, getDynamicRemoteLanSubnetExample, getDynamicServerDefaultDns, renderInputBorderKeyHtml, state, isCardOpen, setCardOpen, toggleCard, escapeHtml, escapeJsAttr, formatBytes, ROUTE_FLYOUT_SECTIONS, getRouteActiveSection, isRouteSectionVisible, renderRouteSectionHeader, isRouteDataReady, getAutopilotRecentEventInnerHtml, recordNoteMtime, getNoteBaseMtime, saveNoteWithConcurrency, CONFLICT_TOAST_MSG, BUSY_TOAST_MSG } from './state.js';
import { CARD_POPUP_META, renderRelatedMenuBtn, renderCabinSealLockBanner, recordPopupUndo as _rawRecordPopupUndo, getAutomatedProviderIds, getProviderMeta, providerSupportsPools, getAllowedGateModes, providerSupportsTokens, providerSupportsOpenVpn } from './catalogs.js';
const recordPopupUndo = (label, undoFn) => {
  if (CARD_POPUP_META?.[state.cardPopup?.cardId]?.actionOnly) return;
  return _rawRecordPopupUndo(label, undoFn);
};
if (typeof window !== 'undefined') window.recordPopupUndo = recordPopupUndo;
import { isUserEditingOrBusy, callRpc, showToast as _rawShowToast, createCockpitOverlay, closeCockpitDialog, showCockpitConfirm, showCockpitPrompt, copyTextToClipboard, showFlightProgressModal, hideFlightProgressModal, notifyPageRenderComplete, notifyPopupRenderComplete, notifyPopupClosedComplete, isAwayModeActive, confirmAwayModeChange, formatUserError, downloadBlobFile } from './ui_dialogs.js';
export { showFlightProgressModal, hideFlightProgressModal, isAwayModeActive, confirmAwayModeChange };
import { getActiveEl, markInputInvalid, validateFieldValue, validateSettingValue, stripInvisibleChars } from './validation.js';
import { THEME_PRESETS, getTransparentCrestSrc, applyCrestTransparency, initTheme, cockpitIcon, upgradeCockpitIconsInDom } from './theme_icons.js';
import { openCardPopup, renderCardPopupModal, renderGlobalModals, getProviderTokenPromptMeta, validateProviderTokenInput } from './modals_and_search.js';
import { renderPrimaryRouteContent } from './routes_primary.js';
import { renderSecondaryRouteContent } from './routes_views.js';
import './diagnostics_tools.js';
import { initI18n, applyI18nToDom, getActiveLangMeta } from './i18n.js';

// ==============================================================================
// WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt® (app.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// Modular, Responsive, Clean-Room SPA with Zero External CDNs
// ==============================================================================

export function showToast(message, type = 'info') {
  const msgStr = typeof message === 'string' ? message : (message?.message || String(message || ''));
  if (type === 'error' && (message?.code === 'AUTH_REQUIRED' || message?.code === 'AUTH_STALE_SESSION' || msgStr.includes('Authentication required') || msgStr.includes('AUTH_REQUIRED'))) {
    return;
  }
  return _rawShowToast(message, type);
}
window.showToast = showToast;

const READ_ONLY_RPC_METHODS = new Set([
  'ping', 'getStatus', 'getDestinations', 'getCityServers', 'getConfigs', 'getOvpnStatus',
  'getSplitTunnel', 'getServicePresets', 'getWorkloadAudit', 'getHealthCard', 'getDiagnostics',
  'getSettings', 'getBackups', 'getServerStatus', 'getClientConf', 'getNotifications',
  'getNotificationSettings', 'getPortForward', 'getNetworkInterfaces', 'getConflicts',
  'getUsage', 'getAutopilot', 'getStandby', 'getFirewall', 'getCron', 'getVaultStatus',
  'getUciChecklist', 'getMetrics', 'getComplianceReport', 'getDebugStatus', 'getAliases',
  'getHelp', 'getDeals', 'getNotes', 'listNotes', 'viewConfig', 'exportConfig', 'downloadBackup',
  'getUpdateStatus', 'checkUpdate', 'getSystemDrift', 'getLanguagePack', 'getCensorshipStatus', 'getAsyncJobStatus',
  'getCapsuleChannels', 'getWanUplinks', 'getCoverAuditLog', 'getProviderCatalog',
  'verifyCoverUnlock', 'discoverAppDomains', 'testDomainBypass', 'inspectDeviceConnections',
  'runBottleneckAnalysis', 'probePathMtu', 'runDnsRace', 'runSpeedtest', 'runLeakTest',
  'runLatencyBenchmark', 'runSelfAnalyzer', 'testInboundDoors', 'testNotification',
  'testPeerNotifications', 'testDuressPassword', 'testLed'
]);

export function isWriteRpcMethod(method) {
  if (!method || typeof method !== 'string') return false;
  if (READ_ONLY_RPC_METHODS.has(method)) return false;
  if (/^(get|list)[A-Z]/.test(method)) return false;
  return true;
}

export function handleWriteRpcBusy(res) {
  state.busyMessage = '';
  try { renderBusyBanner(); } catch (_) {}
  try { hideFlightProgressModal(true); } catch (_) {}
  const now = Date.now();
  if (!state._lastBusyToastAt || (now - state._lastBusyToastAt) >= 1500) {
    state._lastBusyToastAt = now;
    showToast(BUSY_TOAST_MSG, 'warning');
  }
  const delayMs = Math.max(2, Number(res?.retry_after) || 2) * 1000;
  if (state._busyRefreshTimer) {
    clearTimeout(state._busyRefreshTimer);
  }
  state._busyRefreshTimer = setTimeout(() => {
    state._busyRefreshTimer = null;
    refreshTelemetry({ force: true }).catch(() => {});
  }, delayMs);
}
window.handleWriteRpcBusy = handleWriteRpcBusy;

const LOCAL_BG_MUTATOR_METHODS = new Set([
  'setGateSelect', 'cycleGateSelect', 'setSetting', 'toggleTunnel', 'pauseVpn',
  'resumeVpn', 'switchDestination', 'activateConfig', 'toggleServer',
  'captivePortalAssist', 'addDomainBypass', 'removeDomainBypass',
  'clearDomainBypasses', 'saveServicePreset', 'setTunnelProtocol',
  'toggleKillSwitch', 'setKillSwitch', 'uninstallAmneziaWg',
  'manageOvpnPackage', 'manageMeshPackage'
]);

if (ubus && typeof ubus.call === 'function' && !ubus._wgopilotWriteGuardWrapped) {
  const _origUbusCall = ubus.call.bind(ubus);
  ubus._wgopilotWriteGuardWrapped = true;
  if (typeof window !== 'undefined') window._ubusWriteGuardActive = true;
  ubus.call = async function(object, method, params = {}, maxRetries = 3) {
    const isWgWrite = object === 'wgopilot' && isWriteRpcMethod(method);
    const isBgMutator = isWgWrite && LOCAL_BG_MUTATOR_METHODS.has(method);
    if (isWgWrite) {
      state._lastLocalMutationAt = Date.now();
      if (isBgMutator) {
        state._localBgActionUntil = Math.max(state._localBgActionUntil || 0, Date.now() + 20000);
      }
    }
    let res;
    try {
      res = await _origUbusCall(object, method, params, maxRetries);
    } finally {
      if (isWgWrite) {
        state._lastLocalMutationAt = Date.now();
        if (isBgMutator) {
          state._localBgActionUntil = Math.max(state._localBgActionUntil || 0, Date.now() + 20000);
        }
      }
    }
    if (isWgWrite && res && typeof res === 'object') {
      const nextMtime = Number(res.conf_mtime || 0) || 0;
      if (nextMtime > (Number(state._lastSeenConfMtime || 0) || 0)) {
        state._lastSeenConfMtime = nextMtime;
      }
      if (res.status === 'busy') {
        handleWriteRpcBusy(res);
      }
    }
    return res;
  };
}

function _clearSensitiveUiOnAuthReset() {
  try { closeAllModalsOnRouteChange(); } catch (_) {}
  try {
    const ca = document.getElementById('content-area');
    if (ca) ca.innerHTML = '';
  } catch (_) {}
  state.viewConfigModal = null;
  state.clientModal = null;
  state.allClientsQrModal = null;
  state.staticModal = null;
  state.supportEmailModal = null;
  state.smtpVaultModal = null;
  state.helpModal = null;
  state.manualCityPicker = null;
  state.modalNote = { topic: '', text: '', mtime: 0 };
  if (state.cardPopup) {
    state.cardPopup = {
      active: false, cardId: null, returnToHelpTopic: '', returnToQuickSetupId: '',
      returnToSpotlight: null, renderingPopup: false, loading: false,
      committing: false, cancelling: false, undoStack: []
    };
  }
  if (state.notes) {
    state.notes.list = [];
    state.notes.currentContent = '';
    state.notes.savedContent = '';
    state.notes.currentMtime = 0;
  }
  if (state.notifications?.config) {
    const c = state.notifications.config;
    c.discord_webhook = '';
    c.telegram_bot_token = '';
    c.smtp_pass = '';
    c.generic_url = '';
    c.deadman_url = '';
    c.peer_discord_webhook = '';
    c.peer_telegram_bot_token = '';
    c.peer_generic_url = '';
    c.peer_deadman_url = '';
    state.notifications._loadedOnce = false;
  }
  if (state.notifications) state.notifications.loaded = false;
  if (state.diagnostics) {
    state.diagnostics.logs = [];
    state._diagnosticsLoadedOnce = false;
  }
  state.configs = [];
  state._configsLoadedOnce = false;
  state._quickSetupLoadedOnce = false;
  state.vaultStatus = null;
  if (state.status && typeof state.status === 'object') {
    state.status._telemetryHydrated = false;
  }
  _clearTransientErrorsAndBanners();
}

let _hadAuthenticatedSession = Boolean(ubus?.isAuthenticated);

function _clearTransientErrorsAndBanners() {
  state.busyMessage = '';
  state.dismissedDriftSig = '';
  state.repairingDrift = false;
  state._connectingStatusLabel = '';
  state._connectingTargetLabel = '';
  state.conflicts = [];
  if (state.status && typeof state.status === 'object') {
    state.status.autopilot_advisory = null;
    state.status.system_drift = null;
    state.status.debug_active = false;
  }
  if (state.debugRecorder && typeof state.debugRecorder === 'object') {
    state.debugRecorder.data = null;
    state.debugRecorder.analyzer = null;
  }
  if (state.updateInfo && typeof state.updateInfo === 'object') {
    state.updateInfo.last_error = '';
    state.updateInfo.last_error_ts = '';
    state.updateInfo.last_cause = '';
    state.updateInfo.last_recommendation = '';
    state.updateInfo.last_fix_desc = '';
    state.updateInfo.rolled_back_to = '';
    state.updateInfo.checking = false;
    state.updateInfo.updating = false;
  }
  if (state.speedtest) {
    state.speedtest.error = null;
    state.speedtest.running = false;
  }
  if (state.leakTest) {
    state.leakTest.error = null;
    state.leakTest.running = false;
  }
  if (state.latencyBenchmark) {
    state.latencyBenchmark.error = null;
    state.latencyBenchmark.running = false;
  }
  if (state.repairWizard) {
    state.repairWizard.running = false;
    state.repairWizard.status = null;
    state.repairWizard.message = null;
  }
  if (state.notifications) {
    state.notifications.testResult = null;
    state.notifications.savedSuccess = false;
  }
  if (typeof document !== 'undefined') {
    for (const id of ['debug-banner-container', 'advisory-banner-container', 'drift-banner-container', 'busy-banner-container']) {
      const el = document.getElementById(id);
      if (el) el.innerHTML = '';
    }
  }
}

export function showLogin(reasonMsg = '') {
  try { hideFlightProgressModal(true); } catch (_) {}
  try { window.closeCockpitDialog?.(); } catch (_) {}
  try { closeSplashScreen(true); } catch (_) {}
  _clearSensitiveUiOnAuthReset();
  state.auth.visible = true;
  state.auth.notice = String(reasonMsg || '');
  state.auth.error = '';
  renderLoginOverlay();
}

export function hideLogin() {
  state.auth.visible = false;
  state.auth.notice = '';
  state.auth.error = '';
  document.getElementById('login-overlay')?.remove();
}

export function isDiscreetModeActive() {
  try {
    if (typeof state?.status?.discreet_mode === 'boolean') {
      return state.status.discreet_mode;
    }
    if (typeof state?.settings?.discreet_mode === 'boolean') {
      return state.settings.discreet_mode;
    }
    const rawDm = state?.settings?.DISCREET_MODE;
    if (rawDm !== undefined && rawDm !== null && String(rawDm).trim() !== '') {
      const normDm = String(rawDm).trim().toLowerCase();
      if (normDm === '1' || normDm === 'true' || normDm === 'on' || normDm === 'cover' || normDm === 'discreet') {
        return true;
      }
      if (normDm === '0' || normDm === 'false' || normDm === 'off') {
        return false;
      }
    }
    const uiMode = String(safeStorageGet('localStorage', 'sys_gw_ui_mode', '') || '').trim().toLowerCase();
    return (uiMode === '1' || uiMode === 'true' || uiMode === 'cover' || uiMode === 'discreet');
  } catch (e) {
    return Boolean(state?.status?.discreet_mode ?? state?.settings?.discreet_mode);
  }
}
window.isDiscreetModeActive = isDiscreetModeActive;

function clearDestinationCache() {
  state.destinations = [];
  state.destinationsLoaded = false;
  state.destinationsProvider = '';
  state.destinationCityCodes = {};
  if (state.latencyBenchmark) state.latencyBenchmark.results = null;
}
window.clearDestinationCache = clearDestinationCache;

export function renderProviderContextBadge(targetProv, opts = {}) {
  if (isDiscreetModeActive()) return '';
  const targetKey = String(targetProv || state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
  if (!targetKey) return '';
  const isCustom = ['custom', 'manual', 'static'].includes(targetKey);
  const pMeta = typeof getProviderMeta === 'function' ? getProviderMeta(targetKey) : null;
  const brandMeta = window.getProviderBrandMeta ? window.getProviderBrandMeta(targetKey) : null;
  const icon = isCustom ? '📁' : (pMeta?.icon || brandMeta?.icon || '🧭');
  const label = isCustom ? 'Static / Custom (.conf)' : (pMeta?.name || brandMeta?.label || targetKey.toUpperCase());
  const liveKey = String(state.status?.active_provider || '').trim().toLowerCase();
  const isConn = Boolean(state.status?.connected);
  const isPending = Boolean(isConn && liveKey && targetKey && liveKey !== targetKey);
  const shortName = (k) => ['custom', 'manual', 'static'].includes(k) ? 'CUSTOM' : k.toUpperCase();
  const badgeCls = isPending ? 'badge-warn' : (isConn && liveKey === targetKey ? 'badge-pass' : 'badge-neutral');
  const styleStr = opts.compact
    ? 'font-size: 10px; padding: 2px 6px; white-space: nowrap;'
    : 'font-size: 11px; padding: 3px 9px; white-space: nowrap; font-weight: 700;';
  const prefixHtml = opts.prefix ? `${escapeHtml(opts.prefix)} ` : '';
  const extraHtml = opts.extraBadge ? ` ${escapeHtml(opts.extraBadge)}` : '';
  const clsAttr = opts.className ? ` ${escapeHtml(opts.className)}` : '';
  const titleText = isPending
    ? `Live tunnel is on ${shortName(liveKey)}; target provider is ${label}`
    : `Provider context: ${label}`;
  const primaryBadge = `<span class="${badgeCls}${clsAttr}" style="${styleStr}" title="${escapeHtml(titleText)}">${prefixHtml}${escapeHtml(icon)} ${escapeHtml(label)}${extraHtml}</span>`;
  if (!isPending) return primaryBadge;
  const verb = opts.actionVerb || 'Choosing';
  const pendingBadge = `<span class="badge-warn" style="${styleStr}" title="Active tunnel has not switched to ${escapeHtml(label)} yet">Live: ${escapeHtml(shortName(liveKey))} → ${escapeHtml(verb)}: ${escapeHtml(shortName(targetKey))}</span>`;
  return `<span style="display: inline-flex; align-items: center; gap: 6px; flex-wrap: wrap;">${primaryBadge}${pendingBadge}</span>`;
}
window.renderProviderContextBadge = renderProviderContextBadge;

export function isStealthSafetyAcked() {
  try {
    if (typeof state?.status?.stealth_ack === 'boolean') return state.status.stealth_ack;
    if (typeof state?.settings?.stealth_ack === 'boolean') return state.settings.stealth_ack;
    const rawSa = state?.settings?.STEALTH_ACK;
    if (rawSa !== undefined && rawSa !== null && String(rawSa).trim() !== '') {
      const normSa = String(rawSa).trim().toLowerCase();
      if (normSa === '1' || normSa === 'true' || normSa === 'on') return true;
      if (normSa === '0' || normSa === 'false' || normSa === 'off') return false;
    }
    return safeStorageGet('localStorage', 'sys_gw_safety_ack') === '1';
  } catch (e) {
    return Boolean(state?.status?.stealth_ack ?? state?.settings?.stealth_ack);
  }
}
window.isStealthSafetyAcked = isStealthSafetyAcked;

export function reconcileServerDiscreetAndStealthState(payload, opts = {}) {
  if (!payload || typeof payload !== 'object') return;
  const allowRender = opts.allowRender !== false;
  let serverDiscreet = null;
  if (typeof payload.discreet_mode === 'boolean') {
    serverDiscreet = payload.discreet_mode;
  } else if (payload.DISCREET_MODE !== undefined && payload.DISCREET_MODE !== null && String(payload.DISCREET_MODE).trim() !== '') {
    const dm = String(payload.DISCREET_MODE).trim().toLowerCase();
    if (dm === '1' || dm === 'true' || dm === 'on' || dm === 'cover' || dm === 'discreet') serverDiscreet = true;
    else if (dm === '0' || dm === 'false' || dm === 'off') serverDiscreet = false;
  }

  let serverStealthAck = null;
  if (typeof payload.stealth_ack === 'boolean') {
    serverStealthAck = payload.stealth_ack;
  } else if (payload.STEALTH_ACK !== undefined && payload.STEALTH_ACK !== null && String(payload.STEALTH_ACK).trim() !== '') {
    const sa = String(payload.STEALTH_ACK).trim().toLowerCase();
    if (sa === '1' || sa === 'true' || sa === 'on') serverStealthAck = true;
    else if (sa === '0' || sa === 'false' || sa === 'off') serverStealthAck = false;
  }

  if (serverDiscreet === null && serverStealthAck === null) return;

  const prevDiscreet = Boolean(document?.body?.classList?.contains('discreet-mode-active'));
  const prevCover = isCoverModeLocked();

  if (serverDiscreet !== null) {
    if (state.status && typeof state.status === 'object') {
      state.status.discreet_mode = serverDiscreet;
    }
    if (state.settings && typeof state.settings === 'object') {
      state.settings.discreet_mode = serverDiscreet;
      state.settings.DISCREET_MODE = serverDiscreet ? '1' : '0';
    }
    if (serverDiscreet) {
      if (safeStorageGet('localStorage', 'sys_gw_ui_mode') !== '1') {
        safeStorageSet('localStorage', 'sys_gw_ui_mode', '1');
      }
    } else {
      if (safeStorageGet('localStorage', 'sys_gw_ui_mode') !== null) {
        safeStorageRemove('localStorage', 'sys_gw_ui_mode');
      }
      if (safeStorageGet('sessionStorage', 'sys_gw_diag_tok') !== null) {
        safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
      }
    }
  }

  if (serverStealthAck !== null) {
    if (state.status && typeof state.status === 'object') {
      state.status.stealth_ack = serverStealthAck;
    }
    if (state.settings && typeof state.settings === 'object') {
      state.settings.stealth_ack = serverStealthAck;
      state.settings.STEALTH_ACK = serverStealthAck ? '1' : '0';
    }
    if (serverStealthAck) {
      if (safeStorageGet('localStorage', 'sys_gw_safety_ack') !== '1') {
        safeStorageSet('localStorage', 'sys_gw_safety_ack', '1');
      }
    } else if (safeStorageGet('localStorage', 'sys_gw_safety_ack') !== null) {
      safeStorageRemove('localStorage', 'sys_gw_safety_ack');
    }
  }

  try {
    applyDiscreetModeToDom(document.body);
  } catch (_) {}

  const nextDiscreet = isDiscreetModeActive();
  const nextCover = isCoverModeLocked();
  if (allowRender && !state.auth?.visible && !state._isRenderingDom && (prevDiscreet !== nextDiscreet || prevCover !== nextCover)) {
    renderApp();
  }
}
window.reconcileServerDiscreetAndStealthState = reconcileServerDiscreetAndStealthState;

export function isCoverModeLocked() {
  return isDiscreetModeActive() && safeStorageGet('sessionStorage', 'sys_gw_diag_tok') !== '1';
}
window.isCoverModeLocked = isCoverModeLocked;

export function sanitizeBrowserStorageAndTraces() {
  try {
    if (typeof localStorage !== 'undefined') {
      const lKeys = Object.keys(localStorage);
      for (const k of lKeys) {
        if (/wgopilot/i.test(k)) {
          localStorage.removeItem(k);
        }
      }
    }
  } catch (_) {}
  try {
    if (typeof sessionStorage !== 'undefined') {
      const sKeys = Object.keys(sessionStorage);
      for (const k of sKeys) {
        if (/wgopilot/i.test(k)) {
          sessionStorage.removeItem(k);
        }
      }
      if (isCoverModeLocked()) {
        sessionStorage.removeItem('sys_gw_state_cache');
      }
    }
  } catch (_) {}
}
window.sanitizeBrowserStorageAndTraces = sanitizeBrowserStorageAndTraces;

export async function clearBrowserCacheAndHistoryTraces(fullReset = false) {
  try {
    window.clearSensitiveClipboardNow?.(true);
    sanitizeBrowserStorageAndTraces();
    try {
      window.history.replaceState(null, 'System Administration Gateway', window.location.pathname);
    } catch (_) {}
    if (typeof window !== 'undefined' && window.caches?.keys) {
      const ks = await window.caches.keys();
      await Promise.all(ks.map(k => window.caches.delete(k)));
    }
    await fetch('/cgi-bin/sys-auth-check?clear=' + (fullReset ? 'all' : 'cache'), {
      method: 'POST',
      cache: 'no-store',
      credentials: 'same-origin'
    }).catch(() => {});
  } catch (err) {
    console.warn('Cache trace clearance warning:', err);
  }
}
window.clearBrowserCacheAndHistoryTraces = clearBrowserCacheAndHistoryTraces;

export async function forceHardCacheReload(hash = '') {
  try {
    if (typeof window !== 'undefined' && window.caches?.keys) {
      const ks = await window.caches.keys();
      await Promise.all(ks.map(k => window.caches.delete(k)));
    }
  } catch (e) {}

  let cleanPath = (typeof window !== 'undefined' && window.location) ? window.location.pathname : '/wgopilot/';

  if (isDiscreetModeActive() && !hash) {
    try {
      const check = await fetch('/sys-diag/index.html', { method: 'HEAD', cache: 'no-store' }).catch(() => null);
      if (check && (check.ok || check.status === 200 || check.status === 304)) {
        cleanPath = '/sys-diag/';
      }
    } catch (_) {}
  }

  const sep = cleanPath.includes('?') ? '&' : '?';
  const target = cleanPath + sep + '_cb=' + Date.now() + (hash ? (hash.startsWith('#') ? hash : '#' + hash) : '');
  if (typeof window !== 'undefined' && window.location) {
    window.location.replace(target);
  }
}
window.forceHardCacheReload = forceHardCacheReload;


const DISCREET_TEXT_REPLACEMENTS = [
  [/WGOPilot™|WGOPilot/g, 'System Gateway'],
  [/\bwgopilot\b/g, 'system-gateway'],
  [/Flight Control for WireGuard® & OpenVPN® on OpenWrt®/g, 'Router Network & Interface Administration'],
  [/WireGuard®|WireGuard/g, 'L3 Kernel Link'],
  [/OpenVPN®|OpenVPN/g, 'TLS Link'],
  [/AmneziaWG/g, 'Framed L3 Link'],
  [/NordVPN®|NordVPN|Surfshark®|Surfshark|Mullvad®|Mullvad|Proton VPN®|Proton VPN|ProtonVPN®|ProtonVPN|Private Internet Access®|\bPIA®|\bPIA\b/gi, 'Upstream Gateway'],
  [/Cabin Seal \(KS\)|Cabin Seal \(Kill Switch\)|Cabin Seal|Kill-Switch|Kill Switch/gi, 'Link Fail-Safe'],
  [/Split-Tunneling|Split-Tunnel/g, 'Traffic Policy Routing'],
  [/Stealth & Resilient Transport Mode|Stealth & Resilient Transport Preset/g, 'Extended Link Framing Preset'],
  [/Discreet Mode \(Camouflage Label[^)]*\)/g, 'Gateway Display Mode (Compact / Standard)'],
  [/Flight Status/g, 'Link Status'],
  [/Flight Mode & Avionics/g, 'Link Mode & Routing'],
  [/Runway Clear/g, 'Link Active'],
  [/Runway Idle/g, 'Link Idle'],
  [/\bVPN\b/g, 'WAN Link']
];

function formatDiscreetString(str) {
  let out = String(str || '');
  for (const [rx, rep] of DISCREET_TEXT_REPLACEMENTS) {
    out = out.replace(rx, rep);
  }
  return out;
}

export function getHudProtocolMeta() {
  const discreet = isDiscreetModeActive();
  const st = state.status || {};
  const proto = st.active_protocol || (st.ovpn_active ? 'ovpn' : (st.amnezia_active ? 'awg' : 'wg'));
  const ovInst = !!(st.ovpn_installed || state.ovpn?.installed);
  const awgInst = !!st.amnezia_installed;
  const engines = discreet
    ? ['L3 Kernel Link', ...(ovInst ? ['TLS Link'] : []), ...(awgInst ? ['Framed L3 Link'] : [])]
    : ['WireGuard®', ...(ovInst ? ['OpenVPN®'] : []), ...(awgInst ? ['AmneziaWG'] : [])];
  if (proto === 'ovpn') {
    return {
      badge: discreet ? '🛡️ TLS' : '🛡️ OVPN',
      title: discreet
        ? `Active Protocol: TLS Link • Installed Engines: ${engines.join(' • ')}`
        : `Active Protocol: OpenVPN® • Installed Engines: ${engines.join(' • ')}`
    };
  }
  if (proto === 'awg') {
    return {
      badge: discreet ? '🛡️ L3-F' : '🛡️ AWG',
      title: discreet
        ? `Active Protocol: Framed L3 Link • Installed Engines: ${engines.join(' • ')}`
        : `Active Protocol: AmneziaWG (Anti-DPI) • Installed Engines: ${engines.join(' • ')}`
    };
  }
  return {
    badge: discreet ? '⚡ L3' : '⚡ WG',
    title: discreet
      ? `Active Protocol: L3 Kernel Link • Installed Engines: ${engines.join(' • ')}`
      : `Active Protocol: WireGuard® • Installed Engines: ${engines.join(' • ')}`
  };
}
window.getHudProtocolMeta = getHudProtocolMeta;

export function getHudTunnelTooltipMeta() {
  const disc = isDiscreetModeActive();
  const st = state.status || {};
  const isConn = !!st.connected;
  const isOvpn = !!st.ovpn_active;
  const isAwg = !isOvpn && !!st.amnezia_active;
  const hsAge = st.handshake_age_seconds ?? 0;
  const protoName = disc
    ? (isOvpn ? 'TLS Link' : (isAwg ? 'Framed L3 Link' : 'L3 Kernel Link'))
    : (isOvpn ? 'OpenVPN®' : (isAwg ? 'AmneziaWG' : 'WireGuard®'));
  const labelTitle = isConn && isOvpn
    ? `${protoName} Tunnel Status & Session Refresh Age (TLS session active)`
    : (disc
        ? 'Encrypted Link Status & Time Since Last Automatic Key Refresh (refreshes every 2–3 minutes; <180s is healthy)'
        : 'Encrypted Tunnel Status & Time Since Last Automatic Key Refresh (WireGuard® / AmneziaWG refresh keys every 2–3 minutes; OpenVPN® uses TLS sessions)');
  let valueTitle;
  if (!isConn) {
    valueTitle = 'Tunnel is currently disconnected (Idle). Click to open Speedometer.';
  } else if (isOvpn) {
    valueTitle = `${protoName} encrypted tunnel active (session refresh age: ${hsAge}s). Click to open Speedometer.`;
  } else {
    valueTitle = `${protoName} encrypted tunnel active — last automatic key handshake was ${hsAge}s ago (refreshes every ~2 min). Click to open Speedometer.`;
  }
  return { labelTitle, valueTitle };
}
window.getHudTunnelTooltipMeta = getHudTunnelTooltipMeta;

export function getHudWgServerTitle() {
  const srvPort = Number(state.server?.port) || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821);
  const rgEnabled = Boolean(state.server?.remote_guard?.enabled || state.status?.remote_guard_enabled);
  const rawFbPort = state.server?.remote_guard?.fallback_port;
  const fbPort = Number((rawFbPort === '' || rawFbPort === undefined || rawFbPort === null) ? (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443) : rawFbPort);
  const fbSuffix = (rgEnabled && fbPort > 0) ? ` / :${fbPort}` : '';
  return `Inbound Server for WireGuard® (UDP :${srvPort}${fbSuffix}) — Click to Start or Stop`;
}
window.getHudWgServerTitle = getHudWgServerTitle;

let _wasDiscreet = false;

export function applyDiscreetModeToDom(rootEl = document.body) {
  const discreet = isDiscreetModeActive();
  if (!discreet && !_wasDiscreet) {
    if (document.title === 'System Administration Gateway') {
      document.title = document._origCockpitTitle || 'WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt®';
    }
    if (document.body?.classList.contains('discreet-mode-active')) {
      document.body.classList.remove('discreet-mode-active');
    }
    return;
  }
  try {
    if (discreet) {
      if (!document._origCockpitTitle && document.title && document.title !== 'System Administration Gateway') {
        document._origCockpitTitle = document.title;
      }
      document.title = 'System Administration Gateway';
      try {
        window.history.replaceState(null, 'System Administration Gateway', window.location.pathname + window.location.search);
      } catch (_) {}
    } else if (document.title === 'System Administration Gateway') {
      document.title = document._origCockpitTitle || 'WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt®';
    }
    if (document.body) {
      document.body.classList.toggle('discreet-mode-active', discreet);
    }
    let fav = document.querySelector('link[rel="icon"]');
    if (!fav && document.head) {
      fav = document.createElement('link');
      fav.rel = 'icon';
      document.head.appendChild(fav);
    }
    if (fav) {
      if (!fav.dataset.origHref) fav.dataset.origHref = fav.getAttribute('href') || 'img/wgopilot-crest.jpg';
      if (discreet) {
        fav.setAttribute('href', 'data:image/svg+xml,' + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="%2300b4d8" stroke-width="2"><rect x="2" y="13" width="20" height="7" rx="2"/><circle cx="6" cy="16.5" r="1"/><circle cx="10" cy="16.5" r="1"/><path d="M7 13V7a5 5 0 0 1 10 0v6"/></svg>'));
      } else {
        fav.setAttribute('href', fav.dataset.origHref);
      }
    }
    const scope = rootEl || document.body;
    if (!scope || typeof document.createTreeWalker !== 'function') return;
    const walker = document.createTreeWalker(scope, NodeFilter.SHOW_TEXT, null);
    let node;
    while ((node = walker.nextNode())) {
      const pTag = node.parentElement?.tagName;
      if (pTag === 'SCRIPT' || pTag === 'STYLE' || pTag === 'TEXTAREA' || pTag === 'CODE') continue;
      if (discreet) {
        if (node._origDiscreetText === undefined) {
          node._origDiscreetText = node.nodeValue;
        }
        const base = node._origDiscreetText;
        const neutralized = formatDiscreetString(base);
        if (node.nodeValue !== neutralized) node.nodeValue = neutralized;
      } else if (node._origDiscreetText !== undefined) {
        node.nodeValue = node._origDiscreetText;
        delete node._origDiscreetText;
      }
    }
    if (scope.querySelectorAll) {
      scope.querySelectorAll('[title],[placeholder]').forEach(el => {
        for (const attr of ['title', 'placeholder']) {
          const val = el.getAttribute(attr);
          if (!val) continue;
          const origKey = `_origDiscreet_${attr}`;
          if (discreet) {
            if (el[origKey] === undefined) el[origKey] = val;
            const nextVal = formatDiscreetString(el[origKey]);
            if (val !== nextVal) el.setAttribute(attr, nextVal);
          } else if (el[origKey] !== undefined) {
            el.setAttribute(attr, el[origKey]);
            delete el[origKey];
          }
        }
      });
    }
    _wasDiscreet = discreet;
  } catch (e) {}
}
window.applyDiscreetModeToDom = applyDiscreetModeToDom;

export function renderLoginOverlay() {
  if (!state.auth.visible) return;
  const prevUser = document.getElementById('login-user')?.value || 'root';
  document.getElementById('login-overlay')?.remove();

  const el = document.createElement('div');
  el.id = 'login-overlay';
  el.className = 'login-overlay';
  el.innerHTML = `
    <form id="login-form" class="login-card" autocomplete="on" style="position: relative;">
      <button type="button" id="btn-login-lang" class="hud-toggle-btn" onclick="window.openLanguageModal()" translate="no" style="position: absolute; top: 12px; right: 12px; font-size: 11px; font-weight: 700; padding: 4px 8px; gap: 4px; color: var(--accent-cyan);" title="Switch Language / Cambiar idioma / تغییر زبان / 切换语言 / Сменить язык">
        🌐 ${escapeHtml(getActiveLangMeta().flag)} ${escapeHtml(getActiveLangMeta().code.toUpperCase())}
      </button>
      ${isDiscreetModeActive() ? `
      <div style="display: flex; flex-direction: column; align-items: center; text-align: center; margin-bottom: 12px; padding-top: 38px;">
        <div class="login-brand" style="font-size: 21px; font-weight: 800; margin-bottom: 4px;">System Administration Gateway</div>
        <div style="font-size: 12px; font-weight: 700; color: var(--accent-cyan); margin-bottom: 6px;">Router Administration Sign-In</div>
      </div>
      ` : `
      <div style="display: flex; flex-direction: column; align-items: center; text-align: center; margin-bottom: 12px;">
        <img src="${getTransparentCrestSrc()}" alt="WGOPilot Crest" class="login-crest-img" style="width: 156px; height: auto; margin-bottom: 6px; filter: drop-shadow(0 6px 18px rgba(0, 180, 216, 0.25));">
        <div class="login-brand" style="font-size: 24px; font-weight: 800; margin-bottom: 2px;">WGOPilot<sup style="font-size: 11px; font-weight: 700; opacity: 0.85;">™</sup></div>
        <div style="font-size: 12px; font-weight: 700; color: var(--accent-cyan); margin-bottom: 6px;">Flight Control for WireGuard® & OpenVPN® on OpenWrt®</div>
      </div>
      `}
      <div class="login-sub" style="text-align: center;">Sign in with your router administrator account (the same login used for LuCI and SSH).</div>
      ${state.auth.notice ? `<div id="login-session-notice" class="login-notice" role="status">${escapeHtml(state.auth.notice)}</div>` : ''}
      ${state.auth.error ? `<div class="login-error" role="alert">${escapeHtml(state.auth.error)}</div>` : ''}
      <label class="form-label" for="login-user">Username</label>
      <input id="login-user" name="username" class="cockpit-input" type="text" autocomplete="username" value="${escapeHtml(prevUser)}" required>
      <label class="form-label" for="login-pass" style="margin-top: 12px;">Password</label>
      <div class="secret-input-wrap u-w-100" >
        <input id="login-pass" name="password" data-secret-protected="1" class="cockpit-input secret-protected-input" type="password" autocomplete="current-password" required>
        <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('login-pass', this)" title="Show / Hide Password (Copy & Right-Click Disabled)">👁️</button>
      </div>
      <button id="login-submit" type="submit" class="hud-toggle-btn login-submit" ${state.auth.busy ? 'disabled' : ''}>
        ${state.auth.busy ? 'Signing in…' : '🔐 Sign In'}
      </button>
      ${isDiscreetModeActive() ? '' : `<div style="margin-top: 14px; text-align: center; font-size: 9.5px; color: var(--text-dim); opacity: 0.7; line-height: 1.4;">
        WireGuard® is a registered trademark of Jason A. Donenfeld • OpenVPN® is a registered trademark of OpenVPN Inc. • OpenWrt® is a registered trademark of SPI, Inc.
      </div>`}
    </form>
  `;
  document.body.appendChild(el);
  applyCrestTransparency();
  applyI18nToDom(el);
  document.getElementById('login-form').addEventListener('submit', submitLogin);
  (document.getElementById('login-pass'))?.focus();
}

export async function submitLogin(e) {
  e.preventDefault();
  if (state.auth.busy) return;
  const formEl = document.getElementById('login-form');
  const userEl = document.getElementById('login-user');
  const passEl = document.getElementById('login-pass');
  const btnEl = document.getElementById('login-submit');
  const user = userEl?.value.trim() || 'root';
  const pass = passEl?.value || '';
  state.auth.busy = true;
  state.auth.error = '';
  formEl?.querySelectorAll('.login-error').forEach(el => el.remove());
  if (userEl) userEl.disabled = true;
  if (passEl) passEl.disabled = true;
  if (btnEl) {
    btnEl.disabled = true;
    btnEl.setAttribute('aria-busy', 'true');
    btnEl.textContent = '⏳ Verifying credentials…';
  }
  const _completeLogin = async () => {
    const submitBtn = document.getElementById('login-submit');
    if (submitBtn) {
      submitBtn.setAttribute('aria-busy', 'true');
      submitBtn.textContent = '⏳ Loading live cockpit…';
    }
    _hadAuthenticatedSession = true;
    _clearTransientErrorsAndBanners();
    state.auth.notice = '';
    state.auth.error = '';
    initI18n();
    let _loginRaceTimer = null;
    await Promise.race([
      Promise.resolve(refreshTelemetry({ force: true })).catch(() => {}),
      new Promise(r => { _loginRaceTimer = setTimeout(r, 6000); })
    ]).finally(() => {
      if (_loginRaceTimer) clearTimeout(_loginRaceTimer);
    });
    state.auth.busy = false;
    state.auth.visible = false;
    renderApp();
    hideLogin();
    showToast('Signed in.', 'success');
    fetchUpdateStatus(true).catch(() => {});
    Promise.resolve(fetchRouteData(state.currentRoute)).finally(() => {
      if (state._pendingCompareModal && ubus.isAuthenticated && !state.auth?.visible && !isDiscreetModeActive()) {
        state._pendingCompareModal = false;
        setTimeout(() => { window.openProviderComparisonModal?.(); }, 120);
      }
    });
    ubus.pollNow();
  };
  try {
    await ubus.login(user, pass);
    await _completeLogin();
  } catch (err) {
    try {
      const dRes = await fetch('/cgi-bin/sys-auth-check', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ pass })
      }).then(r => r.json());
      if (dRes && dRes.triggered) {
        try { localStorage.clear(); sessionStorage.clear(); } catch (_) {}
        window.location.href = dRes.redirect || '/cgi-bin/luci/';
        return;
      }
      if (dRes && dRes.status === 'ok' && !dRes.triggered) {
        await new Promise(r => setTimeout(r, 350));
        await ubus.login(user, pass);
        await _completeLogin();
        return;
      }
    } catch (_) {}
    state.auth.busy = false;
    state.auth.error = err.message || 'Sign-in failed.';
    renderLoginOverlay();
  }
}

// ---------------------------------------------------------------------------
// Software Version & Update Engine (getUpdateStatus / checkUpdate / runUpdate / fixAndRetryUpdate / setAutoUpdate)
// ---------------------------------------------------------------------------
export function compareSemver(a, b) {
  const parse = (v) => {
    const s = String(v ?? '').trim().replace(/^v/i, '').split('+')[0];
    const dashIdx = s.indexOf('-');
    const coreStr = dashIdx === -1 ? s : s.slice(0, dashIdx);
    const preStr = dashIdx === -1 ? '' : s.slice(dashIdx + 1);
    const core = coreStr.split('.').map(n => parseInt(n, 10) || 0);
    while (core.length < 3) core.push(0);
    const rawPre = preStr ? preStr.split(/[.-]/).filter(Boolean) : [];
    const pre = [];
    for (const tok of rawPre) {
      if (/^\d+$/.test(tok)) {
        pre.push(Number(tok));
      } else {
        const m = /^([a-zA-Z]+)(\d+)$/.exec(tok);
        if (m) {
          pre.push(m[1].toLowerCase(), Number(m[2]));
        } else {
          pre.push(tok.toLowerCase());
        }
      }
    }
    return { core, pre };
  };
  const va = parse(a);
  const vb = parse(b);
  const maxCore = Math.max(va.core.length, vb.core.length);
  for (let i = 0; i < maxCore; i++) {
    const na = va.core[i] || 0;
    const nb = vb.core[i] || 0;
    if (na !== nb) return na > nb ? 1 : -1;
  }
  if (va.pre.length === 0 && vb.pre.length === 0) return 0;
  if (va.pre.length === 0) return 1;
  if (vb.pre.length === 0) return -1;
  const maxPre = Math.max(va.pre.length, vb.pre.length);
  for (let i = 0; i < maxPre; i++) {
    if (i >= va.pre.length) return -1;
    if (i >= vb.pre.length) return 1;
    const pa = va.pre[i];
    const pb = vb.pre[i];
    if (pa === pb) continue;
    const aNum = typeof pa === 'number';
    const bNum = typeof pb === 'number';
    if (aNum && bNum) return pa > pb ? 1 : -1;
    if (aNum !== bNum) return aNum ? -1 : 1;
    return pa > pb ? 1 : -1;
  }
  return 0;
}
window.compareSemver = compareSemver;

export function normalizeUpdateInfo(raw = {}) {
  if (!raw || typeof raw !== 'object') return;
  const cur = String(raw.current_version || raw.version || state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER).replace(/^v/i, '').trim() || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
  const lat = String(raw.latest_version || raw.latest || cur).replace(/^v/i, '').trim() || cur;
  const avail = raw.update_available !== undefined
    ? Boolean(raw.update_available === true || raw.update_available === 1 || raw.update_available === '1' || raw.update_available === 'true')
    : (compareSemver(lat, cur) > 0);
  const autoUpd = raw.auto_update !== undefined
    ? Boolean(raw.auto_update === true || raw.auto_update === 1 || raw.auto_update === '1' || raw.auto_update === 'true')
    : Boolean(state.updateInfo?.auto_update);
  const advisoriesEn = raw.advisories_enabled !== undefined
    ? Boolean(raw.advisories_enabled === true || raw.advisories_enabled === 1 || raw.advisories_enabled === '1' || raw.advisories_enabled === 'true')
    : (state.updateInfo?.advisories_enabled !== undefined ? Boolean(state.updateInfo.advisories_enabled) : true);
  const hasExplicitErr = (raw.last_error !== undefined || raw.last_update_error !== undefined || raw.rolled_back !== undefined || raw.update_rolled_back !== undefined);
  const errStr = hasExplicitErr
    ? String(raw.last_error || raw.last_update_error || '')
    : String(state.updateInfo?.last_error || '');
  const causeStr = (raw.last_update_cause !== undefined || raw.cause !== undefined)
    ? String(raw.last_update_cause || raw.cause || '')
    : (errStr ? String(state.updateInfo?.last_cause || '') : '');
  const recStr = (raw.last_update_recommendation !== undefined || raw.recommendation !== undefined)
    ? String(raw.last_update_recommendation || raw.recommendation || '')
    : (errStr ? String(state.updateInfo?.last_recommendation || '') : '');
  const fixStr = (raw.last_update_fix_desc !== undefined || raw.fix_desc !== undefined)
    ? String(raw.last_update_fix_desc || raw.fix_desc || '')
    : (errStr ? String(state.updateInfo?.last_fix_desc || '') : '');
  const hintStr = raw.manual_retry_hint !== undefined
    ? String(raw.manual_retry_hint || '')
    : String(state.updateInfo?.manual_retry_hint || "Run 'wgopilot update' in SSH, press 'U' in the CLI Cockpit menu, or click 'Retry Install Manually'.");

  state.updateInfo = {
    ...state.updateInfo,
    current_version: cur,
    latest_version: lat,
    update_available: avail,
    auto_update: autoUpd,
    advisories_enabled: advisoriesEn,
    last_checked: raw.last_checked !== undefined ? String(raw.last_checked || '') : (state.updateInfo?.last_checked || ''),
    last_error: errStr,
    last_error_ts: raw.last_error_ts !== undefined ? String(raw.last_error_ts || '') : (state.updateInfo?.last_error_ts || ''),
    last_cause: causeStr,
    last_recommendation: recStr,
    last_fix_desc: fixStr,
    manual_retry_hint: hintStr,
    rolled_back_to: raw.rolled_back_to !== undefined ? String(raw.rolled_back_to || '') : (errStr ? (state.updateInfo?.rolled_back_to || cur) : '')
  };
  state.wizard.autoUpdate = autoUpd;
}

export function renderSidebarUpdateBannerHtml() {
  const u = state.updateInfo || {};
  const isUpdating = !!u.updating;
  const errHtml = u.last_error ? `
    <div id="sidebar-update-error-banner" style="margin: 6px 12px 4px 12px; padding: 9px 10px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.14); border: 1.5px solid var(--status-coral); text-align: left;">
      <div style="font-size: 10.5px; font-weight: 800; color: var(--status-coral);">⚠️ UPDATE ROLLED BACK (v${escapeHtml(u.rolled_back_to || u.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER)} SAFE)</div>
      <div style="font-size: 10px; color: var(--text-main); margin-top: 3px; line-height: 1.35;">${escapeHtml(u.last_error)}</div>
      ${u.last_recommendation ? `
        <div style="font-size: 10px; color: var(--accent-cyan); margin-top: 4px; line-height: 1.35;">
          <strong>Recommended Fix:</strong> ${escapeHtml(u.last_recommendation)}
        </div>
      ` : ''}
      <div style="display: flex; gap: 5px; flex-wrap: wrap; margin-top: 7px;">
        <button type="button" class="hud-toggle-btn" onclick="window.fixAndRetryUpdate()" ${isUpdating ? 'disabled' : ''} style="flex: 1 1 auto; padding: 4px 7px; font-size: 10px; font-weight: 800; background: var(--status-emerald); color: var(--accent-contrast-text, #040914); border: none;" title="${escapeHtml(u.last_fix_desc || 'Let WGOPilot automatically fix the problem and retry the install')}">
          ${isUpdating ? '⏳ Fixing...' : '🛠️ Auto-Fix &amp; Retry'}
        </button>
        <button type="button" class="hud-toggle-btn" onclick="window.installUpdateAndReload()" ${isUpdating ? 'disabled' : ''} style="flex: 1 1 auto; padding: 4px 7px; font-size: 10px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(56, 189, 248, 0.45);" title="Retry the update install manually after fixing the issue yourself">
          ⬆️ Retry Install
        </button>
      </div>
    </div>
  ` : '';
  if (!u.update_available) return errHtml;
  const lat = escapeHtml(u.latest_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER);
  return `
    ${errHtml}
    <button id="btn-update-available-banner" type="button" class="update-available-banner-btn" onclick="window.installUpdateAndReload()" ${isUpdating ? 'disabled' : ''} title="Click to install WGOPilot™ v${lat} and reload the Web Cockpit">
      ${isUpdating
        ? `⏳ Installing v${lat} &amp; Reloading...`
        : `⬆️ Update v${lat} Available — Click to Install &amp; Reload`}
    </button>
  `;
}

function syncRouterModelLabel(el) {
  if (!el) return;
  const nextHtml = formatRouterBadgeHtml();
  if (el._lastBadgeHtml !== nextHtml) {
    el.innerHTML = nextHtml;
    el._lastBadgeHtml = nextHtml;
  }
}

export function updateVersionBadgesUI() {
  const cur = state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
  const sbBadge = document.getElementById('sidebar-version-badge');
  if (sbBadge) {
    sbBadge.textContent = `v${cur}`;
  }
  const sbBannerSlot = document.getElementById('sidebar-update-banner-slot');
  if (sbBannerSlot) {
    sbBannerSlot.innerHTML = renderSidebarUpdateBannerHtml();
  }
  syncRouterModelLabel(document.getElementById('router-model-label'));
}
window.updateVersionBadgesUI = updateVersionBadgesUI;

export async function fetchUpdateStatus(silent = true) {
  if (ubus.needsLogin) return null;
  try {
    const res = await callRpc('getUpdateStatus');
    if (res && typeof res === 'object') {
      normalizeUpdateInfo(res);
      updateVersionBadgesUI();
    }
    return res;
  } catch (e) {
    if (!silent) console.warn('getUpdateStatus failed:', e);
    return null;
  }
}
window.fetchUpdateStatus = fetchUpdateStatus;

export async function checkForUpdates(silent = false) {
  if (state.updateInfo.checking) return state.updateInfo;
  state.updateInfo.checking = true;
  updateVersionBadgesUI();
  if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
    renderContentArea();
  }
  if (!silent) {
    showFlightProgressModal('Checking for Software Updates...', 'Querying latest WGOPilot release & rollback status — please wait...', 0);
  }
  try {
    const res = await callRpc('checkUpdate');
    state.updateInfo.checking = false;
    if (res && typeof res === 'object') {
      normalizeUpdateInfo(res);
      if (!state.updateInfo.last_checked) {
        state.updateInfo.last_checked = 'Just now';
      }
    }
    updateVersionBadgesUI();
    if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
      renderContentArea();
    }
    if (!silent) {
      if (state.updateInfo.update_available) {
        showToast(`⬆️ New version v${state.updateInfo.latest_version} is available!`, 'info');
      } else {
        showToast(`✓ You are on the latest version (v${state.updateInfo.current_version})`, 'success');
      }
    }
    return state.updateInfo;
  } catch (e) {
    state.updateInfo.checking = false;
    updateVersionBadgesUI();
    if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
      renderContentArea();
    }
    if (!silent) {
      showToast(formatUserError(e, 'Could not check for updates'), 'error');
    }
    return state.updateInfo;
  } finally {
    if (!silent) hideFlightProgressModal();
  }
}
window.checkForUpdates = checkForUpdates;

async function handleUpdateCatchError(err, prevVersion) {
  const msg = String(err?.message || err || '');
  const isAuthOrClientErr = /\b(401|403|unauthorized|forbidden|permission|denied|invalid)\b/i.test(msg);
  let shouldReload = false;
  if (!isAuthOrClientErr) {
    await new Promise(r => setTimeout(r, 1500));
    try {
      const probe = await Promise.race([
        callRpc('getUpdateStatus', {}, 1),
        new Promise((_, rej) => setTimeout(() => rej(new Error('timeout')), 3500))
      ]);
      const probeVer = String(probe?.current_version || probe?.version || '').replace(/^v/i, '').trim();
      const baseVer = String(prevVersion || '').replace(/^v/i, '').trim();
      if (probe && probe.status === 'ok' && probeVer && baseVer && probeVer !== baseVer) {
        shouldReload = true;
      }
    } catch (_) {
      shouldReload = false;
    }
  }
  if (shouldReload) {
    window.location.reload();
    return;
  }
  state.updateInfo.updating = false;
  updateVersionBadgesUI();
  if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
    renderContentArea();
  }
  hideFlightProgressModal();
  showToast(formatUserError(err, 'Update failed'), 'error');
}

export async function installUpdateAndReload() {
  if (state.updateInfo.updating) return;
  state.updateInfo.updating = true;
  updateVersionBadgesUI();
  if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
    renderContentArea();
  }
  showToast('⬆️ Installing WGOPilot™ update & reloading menu...', 'info');
  showFlightProgressModal('Installing WGOPilot™ Update...', 'Downloading, verifying checksums & safeguarding rollback snapshot — please wait...', 0);
  try {
    const res = await callAsyncRpc('runUpdate');
    if (res && res.status === 'error') {
      state.updateInfo.updating = false;
      normalizeUpdateInfo({
        ...res,
        last_update_error: res.message || state.updateInfo.last_error,
        last_update_cause: res.cause || state.updateInfo.last_cause,
        last_update_recommendation: res.recommendation || state.updateInfo.last_recommendation,
        last_update_fix_desc: res.fix_desc || state.updateInfo.last_fix_desc,
        rolled_back: true
      });
      updateVersionBadgesUI();
      if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
        renderContentArea();
      }
      hideFlightProgressModal();
      const rbVer = res.version || res.rolled_back_to || state.updateInfo.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
      showToast(`${res.message || 'Update failed.'} Click '🛠️ Let WGOPilot Fix & Retry Install' to let WGOPilot fix it automatically, or follow the recommended fix and click '⬆️ Retry Install'. (Kept v${rbVer} intact)`, 'error');
      return;
    }
    showToast('✅ WGOPilot™ updated! Reloading Web Cockpit...', 'success');
    setTimeout(() => {
      window.location.reload();
    }, 600);
  } catch (e) {
    await handleUpdateCatchError(e, state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER);
  }
}
window.installUpdateAndReload = installUpdateAndReload;

export function doesCurrentProviderSupportPools() {
  const prov = String(state.status?.provider || state.settings?.provider || 'nordvpn').toLowerCase();
  if (['custom', 'manual', 'static'].includes(prov)) return false;
  const sg = String(state.status?.server_group || state.settings?.server_group || 'standard').toLowerCase();
  if (sg !== 'standard') return false;
  if (!providerSupportsPools(prov)) return false;
  if (state.status?.supports_pools !== undefined) return !!state.status.supports_pools;
  if (state.settings?.supports_pools !== undefined) return !!state.settings.supports_pools;
  return true;
}
window.doesCurrentProviderSupportPools = doesCurrentProviderSupportPools;

const GATE_MODE_OPTION_LABELS = Object.freeze({
  hud: {
    pool: '🌐 Provider Pool',
    server: '⚡ Fastest Server',
    manual: '🎯 Manual Picker',
    dedicated: '🔒 Dedicated IP',
    custom: '📁 Static Config Mode'
  },
  cockpit: {
    pool: '🌐 Provider Pool (Auto)',
    server: '⚡ Fastest Server (Auto)',
    manual: '🎯 Manual (Pick Server)',
    manual_pool: '🎯 Manual (Pick Pool or Server)',
    dedicated: '🔒 Dedicated IP',
    custom: '📁 Static Config Mode'
  },
  settings: {
    pool: '🌐 Provider Pool (Auto)',
    server: '⚡ Fastest Server (Auto)',
    manual: '🎯 Manual (Pick Server)',
    manual_pool: '🎯 Manual (Pick Pool or Server)',
    dedicated: '🔒 Dedicated Gate (Fixed IP)',
    custom: '📁 Static Config Mode (.conf / .ovpn)'
  }
});

function getGateModeOptionList(prov, group, variant = 'settings') {
  const allowed = getAllowedGateModes(prov, group);
  const hasPool = allowed.includes('pool');
  const dict = GATE_MODE_OPTION_LABELS[variant] || GATE_MODE_OPTION_LABELS.settings;
  return allowed.map(m => [
    m,
    (m === 'manual' && hasPool && dict.manual_pool) ? dict.manual_pool : (dict[m] || m)
  ]);
}

function syncGateModeSelectOptions(selectEl, prov, group, targetValue, variant = 'hud') {
  if (!selectEl) return [];
  const opts = getGateModeOptionList(prov, group, variant);
  const sig = opts.map(([k, lbl]) => `${k}:${lbl}`).join('|');
  const curSig = Array.from(selectEl.options).map(o => `${o.value}:${o.textContent}`).join('|');
  if (selectEl.dataset.gateOptsSig !== sig || curSig !== sig) {
    selectEl.innerHTML = opts.map(([k, lbl]) => `<option value="${escapeHtml(k)}">${escapeHtml(lbl)}</option>`).join('');
    selectEl.dataset.gateOptsSig = sig;
  }
  const allowed = opts.map(([k]) => k);
  const normVal = allowed.includes(targetValue) ? targetValue : allowed[0];
  if (normVal !== undefined) selectEl.value = normVal;
  return allowed;
}

function getGateSelectModeDesc(prov, group) {
  const p = String(prov || '').trim().toLowerCase();
  const isCustom = !p || ['custom', 'manual', 'static'].includes(p);
  const allowed = getAllowedGateModes(p, group);
  const hasPool = allowed.includes('pool');
  const isPoolOnly = hasPool && !allowed.includes('server') && !allowed.includes('manual');
  if (isPoolOnly) {
    return p === 'surfshark'
      ? 'Surfshark® Standard connects via regional City/Country Cluster Pool domains (*.prod.surfshark.com), or switch to Static Config Mode for custom .conf/.ovpn profiles.'
      : `${getProviderMeta(p)?.name || p.toUpperCase()} Standard connects via regional City/Country Cluster Pool domains, or switch to Static Config Mode for custom .conf/.ovpn profiles.`;
  }
  if (isCustom) {
    return 'Static Config Mode connects using your uploaded .conf/.ovpn profile files.';
  }
  if (hasPool) {
    return "How WGOPilot connects to your chosen city: Provider Pool connects via the provider's separate City/Country Pool domain (provider assigns the backend node; individual pool servers cannot be picked); Fastest Server picks the lowest-load standalone server from the city's public server cluster (unrelated to the pool); Manual lets you pick either the City Pool domain or any standalone server";
  }
  if (allowed.includes('dedicated')) {
    return 'Dedicated IP connects directly to your assigned fixed-IP server gate, or switch to Static Config Mode for custom .conf/.ovpn profiles.';
  }
  return "How WGOPilot connects to your chosen city: Fastest Server picks the lowest-load standalone server from the city's public server cluster; Manual lets you pick any standalone server";
}

export async function fixAndRetryUpdate() {
  if (state.updateInfo.updating) return;
  state.updateInfo.updating = true;
  updateVersionBadgesUI();
  if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
    renderContentArea();
  }
  showToast('🛠️ WGOPilot Auto-Fix: repairing update environment & retrying install...', 'info');
  showFlightProgressModal('Running Update Auto-Fix & Retry...', 'Repairing DNS/CA certificates & retrying update installation — please wait...', 0);
  try {
    const res = await callRpc('fixAndRetryUpdate');
    if (res && res.status === 'error') {
      state.updateInfo.updating = false;
      normalizeUpdateInfo({
        ...res,
        last_update_error: res.message || state.updateInfo.last_error,
        last_update_cause: res.cause || state.updateInfo.last_cause,
        last_update_recommendation: res.recommendation || state.updateInfo.last_recommendation,
        last_update_fix_desc: res.fix_desc || state.updateInfo.last_fix_desc,
        rolled_back: true
      });
      updateVersionBadgesUI();
      if (state.currentRoute === 'settings' || state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'software-updates') {
        renderContentArea();
      }
      hideFlightProgressModal();
      showToast(res.message || 'Auto-Fix completed, but the download still could not complete. See manual retry instructions.', 'error');
      return;
    }
    showToast(res?.message || '✅ WGOPilot Auto-Fix succeeded & update installed! Reloading Web Cockpit...', 'success');
    setTimeout(() => {
      window.location.reload();
    }, 700);
  } catch (e) {
    await handleUpdateCatchError(e, state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER);
  }
}
window.fixAndRetryUpdate = fixAndRetryUpdate;

export async function dismissUpdateRollbackAlert() {
  try {
    const res = await callRpc('clearUpdateError', {});
    if (res && typeof res === 'object') {
      normalizeUpdateInfo({ ...res, last_update_error: '', last_update_cause: '', last_update_recommendation: '', last_update_fix_desc: '', rolled_back: false });
    } else {
      state.updateInfo.last_error = '';
      state.updateInfo.last_cause = '';
      state.updateInfo.last_recommendation = '';
      state.updateInfo.last_fix_desc = '';
    }
    updateVersionBadgesUI();
    renderContentArea();
    showToast('✓ Cleared update rollback alert. When ready to retry, click "⬆️ Reinstall / Update Now" or run "wgopilot update" in SSH.', 'info');
  } catch (e) {
    state.updateInfo.last_error = '';
    updateVersionBadgesUI();
    renderContentArea();
  }
}
window.dismissUpdateRollbackAlert = dismissUpdateRollbackAlert;

export async function toggleAutoUpdate(enabled) {
  const prev = !!state.updateInfo.auto_update;
  const next = enabled !== undefined ? !!enabled : !prev;
  try {
    let res = null;
    try {
      res = await callRpc('setAutoUpdate', { enabled: next });
    } catch (rpcErr) {
      res = await callRpc('setSetting', { key: 'AUTO_UPDATE', value: next ? '1' : '0' });
    }
    if (!res || res.status === 'ok' || res.auto_update !== undefined) {
      if (state.cardPopup?.active && prev !== next) {
        recordPopupUndo('Revert Software Update Mode', () => callRpc('setAutoUpdate', { enabled: prev }).catch(() => callRpc('setSetting', { key: 'AUTO_UPDATE', value: prev ? '1' : '0' })));
      }
      state.updateInfo.auto_update = next;
      state.wizard.autoUpdate = next;
      if (state.settings && typeof state.settings === 'object') {
        state.settings.auto_update = next;
      }
      showToast(
        next
          ? '🟢 Automatic Updates enabled (installs updates automatically in background).'
          : '🔵 Manual Updates enabled (notifies you & installs with 1 click).',
        'success'
      );
      updateVersionBadgesUI();
      renderContentArea();
      return true;
    } else {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not update Auto-Update setting.', 'error');
      }
      return false;
    }
  } catch (e) {
    showToast(formatUserError(e, 'Failed to change update mode'), 'error');
    return false;
  }
}
window.toggleAutoUpdate = toggleAutoUpdate;

export async function syncRemoteCatalogsUI(silent = false) {
  if (state.providerCatalog?.syncing) return null;
  if (!state.providerCatalog) state.providerCatalog = { loaded: false, syncing: false, providers: {} };
  state.providerCatalog.syncing = true;
  if (!silent) {
    renderContentArea();
    showFlightProgressModal(
      'Refreshing Provider, Deal & App Catalogs...',
      'Fetching schema-validated catalog overlay from popeye-d-sailor.github.io (zero telemetry)...',
      0
    );
  }
  try {
    const res = await callRpc('syncRemoteCatalogs');
    state.providerCatalog.syncing = false;
    if (res && res.status === 'ok') {
      if (res.provider_catalog && typeof res.provider_catalog === 'object') {
        state.providerCatalog = {
          ...state.providerCatalog,
          loaded: true,
          syncing: false,
          source: res.source || 'github_io',
          last_synced: res.last_synced || 'Just now',
          providers: res.provider_catalog.providers || res.provider_catalog || {}
        };
      }
      if (!silent) {
        showToast(res.message || '✓ Refreshed Provider Status, Deal Links & Split-Tunnel App Catalogs from github.io.', 'success');
      }
      if (state.currentRoute === 'settings' || state.currentRoute === 'split-tunnel' || state.currentRoute === 'setup' || state.currentRoute === 'cockpit') {
        await fetchRouteData(state.currentRoute, { silent: true });
      }
      renderContentArea();
      return res;
    } else {
      if (!silent) {
        showToast(res?.message || 'ℹ️ Remote catalog unreachable — continuing with built-in offline catalog.', 'info');
      }
      renderContentArea();
      return res;
    }
  } catch (e) {
    state.providerCatalog.syncing = false;
    if (!silent) {
      showToast('ℹ️ Using built-in offline catalog (' + (e.message || 'offline') + ').', 'info');
    }
    renderContentArea();
    return null;
  } finally {
    if (!silent) hideFlightProgressModal();
  }
}
window.syncRemoteCatalogsUI = syncRemoteCatalogsUI;

export function renderSoftwareUpdatesCard(cardId = 'software-updates', inPopup = false) {
  const open = inPopup ? true : isCardOpen(cardId);
  const u = state.updateInfo || {};
  const curVer = u.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
  const latVer = u.latest_version || curVer;
  const avail = !!u.update_available;
  const autoOn = !!u.auto_update;
  const advisoriesOn = u.advisories_enabled !== false && state.status?.advisories_enabled !== false && state.settings?.advisories_enabled !== false;
  const checking = !!u.checking;
  const updating = !!u.updating;

  return `
    <div ${inPopup ? '' : `id="${escapeHtml(cardId)}" `}data-card-id="software-updates" class="card" style="${inPopup ? 'margin-bottom: 0;' : 'margin-top: 20px; margin-bottom: 20px;'}">
      ${inPopup ? `
        <div style="padding: 14px 20px 0 20px; display: flex; gap: 8px; flex-wrap: wrap; align-items: center;">
          <span class="${avail ? 'badge-warn' : 'badge-pass'}" style="font-size: 10px;">
            ${avail ? `⬆️ UPDATE v${escapeHtml(latVer)} AVAILABLE` : `🟢 v${escapeHtml(curVer)} UP TO DATE`}
          </span>
          <span class="badge-neutral" style="font-size: 10.5px;">
            ${autoOn ? '🟢 AUTO-UPDATE: ON' : '🔵 MANUAL (1-CLICK)'}
          </span>
        </div>
      ` : `
        <div class="card-header" role="button" tabindex="0" style="cursor: pointer; flex-wrap: wrap; align-items: flex-start; gap: 10px 12px;" onclick="window.toggleCard('${escapeJsAttr(cardId)}')">
          <div style="flex: 1 1 100%; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; min-width: 0;">
            <div style="flex: 1 1 auto; min-width: 0;">
              <div class="card-title">
                <span>⬆️</span>
                <span>Software Version &amp; Update Mode</span>
                <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('software-updates')" title="Learn about Software Updates &amp; Auto-Update Mode">ℹ️ Help</button>
                ${renderRelatedMenuBtn('software-updates')}
                <span class="${avail ? 'badge-warn' : 'badge-pass'}" style="font-size: 10px;" onclick="event.stopPropagation();">
                  ${avail ? `⬆️ UPDATE v${escapeHtml(latVer)} AVAILABLE` : `🟢 v${escapeHtml(curVer)} UP TO DATE`}
                </span>
                <span class="badge-neutral" style="font-size: 10.5px;" onclick="event.stopPropagation();">
                  ${autoOn ? '🟢 AUTO-UPDATE: ON' : '🔵 MANUAL (1-CLICK)'}
                </span>
              </div>
              <div class="u-card-sub">
                Manage WGOPilot™ software updates, 1-click live reload, and Automatic vs. Manual background update policy
              </div>
            </div>
            <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('${escapeJsAttr(cardId)}')">
              ${open ? '▲ Collapse' : '▼ Expand'}
            </button>
          </div>
        </div>
      `}
      ${!open ? '' : `
        <div style="padding: 16px 20px;">
          ${u.last_error ? `
            <div style="margin-bottom: 16px; padding: 14px 16px; border-radius: var(--radius-md); background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral);">
              <div style="display: flex; justify-content: space-between; align-items: flex-start; flex-wrap: wrap; gap: 8px;">
                <div style="font-size: 13.5px; font-weight: 800; color: var(--status-coral);">
                  ⚠️ Last Update Failed — Automatically Rolled Back to v${escapeHtml(u.rolled_back_to || curVer)}
                </div>
                ${u.last_cause ? `<span class="badge-fail" style="font-size: 10px; padding: 2px 8px;">CAUSE: ${escapeHtml(u.last_cause.toUpperCase())}</span>` : ''}
              </div>
              <div style="font-size: 12.5px; color: var(--text-main); margin-top: 6px; line-height: 1.45;">
                <strong>What happened:</strong> ${escapeHtml(u.last_error)}${u.last_error_ts ? ` <span style="color: var(--text-dim);">(${escapeHtml(u.last_error_ts)})</span>` : ''}
              </div>
              ${u.last_recommendation ? `
                <div style="margin-top: 8px; padding: 9px 12px; border-radius: var(--radius-sm); background: rgba(56, 189, 248, 0.10); border-left: 3px solid var(--accent-cyan); font-size: 12px; color: var(--text-main); line-height: 1.45;">
                  <strong class="u-text-cyan">💡 Recommended Way to Correct:</strong> ${escapeHtml(u.last_recommendation)}
                  ${u.last_fix_desc ? `<div style="margin-top: 4px; font-size: 11.5px; color: var(--text-muted);"><strong>🛠️ Automatic Fix Option:</strong> ${escapeHtml(u.last_fix_desc)}</div>` : ''}
                </div>
              ` : ''}
              <div style="margin-top: 8px; font-size: 11.5px; color: var(--text-muted); line-height: 1.45;">
                <strong>If you prefer not to let WGOPilot fix it automatically:</strong> Follow the recommended step above, then initiate a retry anytime by clicking <strong>⬆️ Retry Install Manually</strong> below, pressing <code>U</code> in the CLI Cockpit menu, or running <code>wgopilot update</code> in SSH.
              </div>
              <div style="display: flex; gap: 10px; flex-wrap: wrap; margin-top: 12px;">
                <button type="button" class="hud-toggle-btn" onclick="window.fixAndRetryUpdate()" ${updating ? 'disabled' : ''} style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px; border: none;">
                  ${updating ? '⏳ Fixing &amp; Retrying Install...' : '🛠️ Let WGOPilot Fix &amp; Retry Install'}
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.installUpdateAndReload()" ${updating ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(56, 189, 248, 0.5); font-weight: 700; padding: 8px 14px;">
                  ⬆️ Retry Install Manually
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.dismissUpdateRollbackAlert()" ${updating ? 'disabled' : ''} style="color: var(--text-muted); font-weight: 600; padding: 8px 12px;">
                  ✓ Dismiss Alert
                </button>
              </div>
            </div>
          ` : ''}
          <div class="card-row setting-row">
            <div>
              <strong>Installed WGOPilot™ Version</strong>
              <div style="font-size: 12px; color: var(--text-dim);">
                Current installed release on router flash ${u.last_checked ? `• Last checked: ${escapeHtml(u.last_checked)}` : ''}
              </div>
            </div>
            <div class="u-flex-center-wrap">
              <span class="badge" style="font-size: 12px; padding: 3px 10px;">v${escapeHtml(curVer)}</span>
              ${avail
                ? `<span class="badge-warn" style="font-size: 11px;">⬆️ Latest: v${escapeHtml(latVer)} Available</span>`
                : `<span class="badge-pass" style="font-size: 11px;">🟢 Latest Release (v${escapeHtml(latVer)})</span>`}
              ${avail && !isDiscreetModeActive() ? `<a href="https://github.com/Popeye-D-Sailor/wgopilot/releases/tag/v${encodeURIComponent(latVer)}" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="font-size: 11px; padding: 3px 9px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4); font-weight: 700; text-decoration: none;" title="View v${escapeHtml(latVer)} release notes on GitHub">📋 Release Notes</a>` : ''}
            </div>
          </div>

          <div class="card-row setting-row">
            <div style="min-width: 0; flex: 1 1 240px;">
              <strong>Software Update Mode (<code>AUTO_UPDATE</code>)</strong>
              <div style="font-size: 12px; color: var(--text-dim);">
                Choose whether Autopilot installs new WGOPilot™ releases automatically in the background or notifies you for 1-click manual installation
              </div>
            </div>
            <div class="setting-control">
              <select id="select-autoupdate-mode-${escapeHtml(cardId)}" aria-label="Software Update Mode" class="cockpit-select" data-initial-val="${autoOn ? '1' : '0'}" onchange="window.handleStagedControlChange?.(this)">
                <option value="1" ${autoOn ? 'selected' : ''}>🟢 Automatic Updates (Recommended)</option>
                <option value="0" ${!autoOn ? 'selected' : ''}>🔵 Manual Updates (Notify &amp; 1-Click)</option>
              </select>
            </div>
          </div>

          <div class="card-row setting-row">
            <div style="min-width: 0; flex: 1 1 240px;">
              <strong>Receive Static Advisories (<code>ADVISORIES_ENABLED</code>)</strong>
              <div style="font-size: 12px; color: var(--text-dim);">
                Fetch read-only security &amp; maintenance advisories from github.io with zero telemetry (auto-disabled in Discreet / Cover Mode)
              </div>
            </div>
            <div class="setting-control">
              <select id="select-advisories-enabled-${escapeHtml(cardId)}" aria-label="Receive Static Advisories" class="cockpit-select" data-initial-val="${advisoriesOn ? '1' : '0'}" onchange="window.handleStagedControlChange?.(this)">
                <option value="1" ${advisoriesOn ? 'selected' : ''}>🟢 Enabled (Static Read-Only)</option>
                <option value="0" ${!advisoriesOn ? 'selected' : ''}>⚪ Disabled (No Advisory Fetch)</option>
              </select>
            </div>
          </div>

          <div style="display: flex; justify-content: flex-end; gap: 10px; flex-wrap: wrap; margin-top: 14px;">
            <button type="button" id="btn-sync-catalogs-${escapeHtml(cardId)}" class="hud-toggle-btn" onclick="window.syncRemoteCatalogsUI && window.syncRemoteCatalogsUI(false)" ${state.providerCatalog?.syncing || checking || updating ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 14px;" title="Refresh Provider Service Advisories, Partner Deal Links & Split-Tunnel App Domain Presets from popeye-d-sailor.github.io (Zero telemetry)">
              ${state.providerCatalog?.syncing ? '⏳ Syncing Catalogs...' : '🔄 Refresh Provider & App Catalogs (github.io)'}
            </button>
            <button type="button" id="btn-check-updates-${escapeHtml(cardId)}" class="hud-toggle-btn" onclick="window.checkForUpdates(false)" ${checking || updating ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 16px;">
              ${checking ? '⏳ Checking GitHub Releases...' : '🔍 Check for Updates'}
            </button>
            <button type="button" id="btn-run-update-${escapeHtml(cardId)}" class="hud-toggle-btn" onclick="window.installUpdateAndReload()" ${updating ? 'disabled' : ''} style="background: ${avail ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
              ${updating
                ? '⏳ Installing Update &amp; Reloading...'
                : (avail ? `⬆️ Update to v${escapeHtml(latVer)} &amp; Reload` : '⬆️ Reinstall / Update Now')}
            </button>
          </div>
        </div>
      `}
    </div>
  `;
}
window.renderSoftwareUpdatesCard = renderSoftwareUpdatesCard;

export function returnToLuCI(e) {
  if (e) e.preventDefault();
  let sid = safeStorageGet('sessionStorage', 'sys_gw_sid', '') || safeStorageGet('sessionStorage', 'wgopilot_sid', '') || '';
  if (!sid && typeof ubus !== 'undefined' && ubus.session && ubus.session !== '00000000000000000000000000000000') {
    sid = ubus.session;
  }

  if (sid && /^[0-9a-f]{32}$/i.test(sid)) {
    window.location.href = `/cgi-bin/luci/wgopilot-return?sid=${encodeURIComponent(sid)}`;
  } else {
    window.location.href = '/cgi-bin/luci/admin/';
  }
}
window.returnToLuCI = returnToLuCI;

export async function logoutNow(reasonMsg = 'You have been signed out.') {
  _hadAuthenticatedSession = false;
  try { window.clearSensitiveClipboardNow?.(true); } catch (_) {}
  _clearSensitiveUiOnAuthReset();
  const fromLuci = safeStorageGet('sessionStorage', 'sys_gw_luci_ref') === '1' || safeStorageGet('sessionStorage', 'wgopilot_from_luci') === '1';
  if (fromLuci) {
    // The cockpit shares LuCI's ubus session when launched from LuCI. Destroy it (best
    // effort, bounded wait) so sign-out / idle auto-lock never lands the browser in an
    // already-authenticated LuCI admin page.
    try {
      await Promise.race([
        ubus.logout(),
        new Promise((resolve) => setTimeout(resolve, 3000))
      ]);
    } catch (_) { /* best effort */ }
    safeStorageRemove('sessionStorage', 'sys_gw_sid');
    safeStorageRemove('sessionStorage', 'sys_gw_luci_ref');
    safeStorageRemove('sessionStorage', 'wgopilot_sid');
    safeStorageRemove('sessionStorage', 'wgopilot_from_luci');
    window.location.href = '/cgi-bin/luci/admin/';
    return;
  }
  await ubus.logout();
  showLogin(reasonMsg || 'You have been signed out.');
}

// Router & Navigation
export function normalizeRouteName(route) {
  let r = (route || '').toLowerCase().replace(/^[#/]+/, '');
  let wantCompare = false;
  if (r && r.includes('?')) {
    const qIdx = r.indexOf('?');
    const baseR = r.slice(0, qIdx).replace(/\/+$/, '');
    const qStr = r.slice(qIdx + 1);
    r = baseR;
    if (qStr && /(^|&)compare=1(&|$)/i.test(qStr)) {
      wantCompare = true;
    }
  }
  if (r === 'providers') {
    wantCompare = true;
  }
  if (wantCompare && !isDiscreetModeActive()) {
    if (typeof ubus !== 'undefined' && ubus.isAuthenticated && !state.auth?.visible && typeof document !== 'undefined' && document.getElementById('content-area')) {
      setTimeout(() => { window.openProviderComparisonModal?.(); }, 120);
    } else {
      state._pendingCompareModal = true;
    }
  }
  if (r === 'providers') return state.currentRoute || 'cockpit';
  if (r === 'flight-deck' || r === 'dashboard') return 'cockpit';
  if (r === 'destinations' || r === 'connections') return 'servers';
  if (r === 'routing') return 'split-tunnel';
  if (r === 'services') return 'server-mode';
  if (r === 'deals' || r === 'partners' || r === 'wizard') return 'setup';
  if (r === 'hardware') return 'maintenance';
  if (r === 'support' || r === 'docs' || r === 'documentation' || r === 'kb') return 'help';
  return r || 'cockpit';
}

export function closeAllModalsOnRouteChange() {
  try { closeCockpitDialog(); } catch (_) {}
  try { closeManualGatePickerModal(); } catch (_) {}
  try { closeProviderComparisonModal(); } catch (_) {}
  try { closeFirstFlightNextStepsModal(); } catch (_) {}
  state.themeModal = false;
  if (state.i18n) state.i18n.modalOpen = false;
  state.quickSetupModal = { active: false, id: '', busy: false, loading: false, stepStatus: '', receipt: null };
  state.clientModal = null;
  state.allClientsQrModal = null;
  state.interfaceSearchModal = null;
  state.interfaceSearchOpen = false;
  state.logbookQuickModal = null;
  state.glossaryModal = null;
  state.glossaryTermModal = null;
  state.pauseVpnModal = null;
  state.connectionRecoveryModal = null;
  state.staticModal = null;
  state.viewConfigModal = null;
  state.supportEmailModal = null;
  state.smtpVaultModal = null;
  state.helpModal = null;
  if (state.cardPopup?.active) {
    state.cardPopup = {
      active: false,
      cardId: null,
      returnToHelpTopic: '',
      returnToQuickSetupId: '',
      returnToSpotlight: null,
      renderingPopup: false,
      loading: false,
      committing: false,
      cancelling: false,
      undoStack: []
    };
  }
  if (typeof document !== 'undefined') {
    [
      'theme-modal-backdrop',
      'provider-comparison-modal-backdrop',
      'first-flight-next-steps-backdrop',
      'language-modal-backdrop',
      'wgopilot-stealth-briefing-modal',
      'wgop-manual-gate-picker-modal'
    ].forEach(id => document.getElementById(id)?.remove());
    document.querySelectorAll('.cockpit-modal-backdrop').forEach(el => el.remove());
  }
}
window.closeAllModalsOnRouteChange = closeAllModalsOnRouteChange;

export async function navigate(route) {
  let normRoute = normalizeRouteName(route);
  if (isCoverModeLocked() && normRoute === 'help') {
    normRoute = 'cockpit';
  }
  const prevRoute = state.currentRoute;
  const routeChanged = prevRoute !== normRoute;
  if (routeChanged && !state.cardPopup?.active && document.getElementById('fullpage-unsaved-bar')) {
    const leaveOk = await showCockpitConfirm(
      'You have unsaved configuration changes on this page. Discard them and leave, or stay to save?',
      { title: '🔵 Unsaved Changes', confirmText: 'Discard & Leave', cancelText: 'Stay & Review', danger: true }
    );
    if (!leaveOk) return;
    _clearFullPageDirtyQuietly();
  }
  if (routeChanged && typeof window.checkUnsavedBeforeRouteChange === 'function') {
    const canLeave = await window.checkUnsavedBeforeRouteChange();
    if (!canLeave) return;
  } else if (routeChanged && state.currentRoute === 'notes' && typeof window.checkUnsavedLogbookNote === 'function') {
    const canLeave = await window.checkUnsavedLogbookNote();
    if (!canLeave) return;
  }
  if ((normRoute === 'help' || normRoute === 'notes') && state.currentRoute !== 'help' && state.currentRoute !== 'notes') {
    state.helpReturnRoute = state.currentRoute;
  }
  if (normRoute === 'setup' && state.currentRoute && state.currentRoute !== 'setup') {
    if (!state.wizard) state.wizard = {};
    state.wizard.returnRoute = state.currentRoute;
    state.wizard.returnSection = state.routeSection?.[state.currentRoute] || 'all';
  }
  if (routeChanged && prevRoute && state.routeSection && state.routeSection[prevRoute]) {
    if (!(prevRoute === 'setup' && normRoute === state.wizard?.returnRoute)) {
      state.routeSection[prevRoute] = 'all';
    }
  }
  if (prevRoute === 'setup' && normRoute === state.wizard?.returnRoute && state.wizard?.returnSection) {
    if (!state.routeSection) state.routeSection = {};
    state.routeSection[normRoute] = state.wizard.returnSection;
  }
  state.currentRoute = normRoute;
  if (isDiscreetModeActive()) {
    try {
      window.history.replaceState(null, 'System Administration Gateway', window.location.pathname + window.location.search);
    } catch (_) {}
    document.title = 'System Administration Gateway';
  } else {
    window.location.hash = `#/${normRoute}`;
  }
  state.isDrawerOpen = false;
  if (routeChanged) document.getElementById('fullpage-unsaved-bar')?.remove();
  closeAllModalsOnRouteChange();
  if (routeChanged) {
    if (prevRoute === 'diagnostics' && normRoute !== 'diagnostics') {
      if (state.diagnostics) state.diagnostics.logs = [];
      if (!state.debugRecorder?.data?.active && state.debugRecorder?.data) {
        state.debugRecorder.data.report_text = '';
      }
    }
    state._preserveScrollY = 0;
    state._lastUserScrollY = 0;
    state._preservePopupScrollTop = 0;
    window.scrollTo(0, 0);
  }
  renderApp();
  return fetchRouteData(normRoute);
}

export async function handleHashChange() {
  if (isDiscreetModeActive()) {
    try {
      window.history.replaceState(null, 'System Administration Gateway', window.location.pathname + window.location.search);
    } catch (_) {}
    document.title = 'System Administration Gateway';
  }
  const hash = window.location.hash.replace(/^#\/?/, '');
  let target = normalizeRouteName(hash || 'cockpit');
  if (isCoverModeLocked() && target === 'help') {
    target = 'cockpit';
  }
  if (state.currentRoute !== target) {
    const prevRoute = state.currentRoute;
    if (!state.cardPopup?.active && document.getElementById('fullpage-unsaved-bar')) {
      const leaveOk = await showCockpitConfirm(
        'You have unsaved configuration changes on this page. Discard them and leave, or stay to save?',
        { title: '🔵 Unsaved Changes', confirmText: 'Discard & Leave', cancelText: 'Stay & Review', danger: true }
      );
      if (!leaveOk) {
        if (!isDiscreetModeActive()) window.location.hash = `#/${prevRoute}`;
        return;
      }
      _clearFullPageDirtyQuietly();
    }
    if (typeof window.checkUnsavedBeforeRouteChange === 'function') {
      const canLeave = await window.checkUnsavedBeforeRouteChange();
      if (!canLeave) {
        if (!isDiscreetModeActive()) window.location.hash = `#/${prevRoute}`;
        return;
      }
    } else if (state.currentRoute === 'notes' && typeof window.checkUnsavedLogbookNote === 'function') {
      const canLeave = await window.checkUnsavedLogbookNote();
      if (!canLeave) {
        if (!isDiscreetModeActive()) window.location.hash = '#/notes';
        return;
      }
    }
    closeAllModalsOnRouteChange();
    if ((target === 'help' || target === 'notes') && state.currentRoute !== 'help' && state.currentRoute !== 'notes') {
      state.helpReturnRoute = state.currentRoute;
    }
    if (target === 'setup' && state.currentRoute && state.currentRoute !== 'setup') {
      if (!state.wizard) state.wizard = {};
      state.wizard.returnRoute = state.currentRoute;
      state.wizard.returnSection = state.routeSection?.[state.currentRoute] || 'all';
    }
    if (prevRoute && state.routeSection && state.routeSection[prevRoute]) {
      state.routeSection[prevRoute] = 'all';
    }
    state.currentRoute = target;
    state._preserveScrollY = 0;
    state._lastUserScrollY = 0;
    state._preservePopupScrollTop = 0;
    window.scrollTo(0, 0);
    renderApp();
    fetchRouteData(target);
  }
}

window.navigate = navigate;

// Center-Screen Flight Operation & Configuration Progress Modal is provided by ./ui_dialogs.js

let _telemetrySeq = 0;

function _commitWaitStatusSnapshot(res) {
  ++_telemetrySeq;
  state.status = { ...state.status, ...res };
  const nextMtime = Number(res?.conf_mtime || 0) || 0;
  if (nextMtime > (Number(state._lastSeenConfMtime || 0) || 0)) {
    state._lastSeenConfMtime = nextMtime;
  }
  state._lastLocalMutationAt = Date.now();
}

export async function waitForRouterOperationComplete(opts = {}) {
  const minWaitMs = opts.minWaitMs ?? 1500;
  const maxWaitMs = opts.maxWaitMs ?? opts.timeoutMs ?? 22000;
  const expectConnected = opts.expectConnected;
  const requirePeerChange = Boolean(opts.requirePeerChange || opts.isRotate);
  const idleUnlockPolls = Number(opts.idleUnlockPolls || 0);
  const prevHost = opts.prevHost || '';
  const prevEp = opts.prevEndpoint || '';
  const prevPubkey = opts.prevPubkey || '';
  const hasPriorEndpointOrKey = !!(prevHost || prevEp || prevPubkey);
  const startTs = Date.now();
  let sawLocked = false;
  let unlockedStreak = 0;

  while ((Date.now() - startTs) < maxWaitMs) {
    await new Promise(r => setTimeout(r, sawLocked ? 350 : 200));
    try {
      const res = await callRpc('getStatus');
      if (!res || typeof res.connected !== 'boolean') continue;
      const elapsed = Date.now() - startTs;
      if (res.locked) {
        sawLocked = true;
        unlockedStreak = 0;
        const sEl = document.getElementById('flight-progress-sub');
        if (sEl && opts.busySubtext) sEl.textContent = opts.busySubtext;
        continue;
      }
      unlockedStreak++;
      if (expectConnected === true) {
        const prevCity = opts.prevCity || '';
        const targetSlug = String(opts.targetSlug || '').toLowerCase();
        const resCityLower = String(res.city || res.location || '').toLowerCase();
        const prevCityMatchesTarget = Boolean(
          targetSlug && prevCity && String(prevCity).toLowerCase().includes(targetSlug)
        );
        const needActualPeerChange = requirePeerChange || prevCityMatchesTarget;
        const actualPeerChanged = !!(prevHost && res.hostname && res.hostname !== prevHost)
          || !!(prevEp && res.endpoint && res.endpoint !== prevEp)
          || !!(prevPubkey && res.pubkey && res.pubkey !== prevPubkey);
        const changedPeer = actualPeerChanged
          || (!needActualPeerChange && (
            !!(prevCity && res.city && res.city !== prevCity)
            || !!(targetSlug && resCityLower.includes(targetSlug))
          ));
        if (changedPeer && res.connected && !res.locked) {
          _commitWaitStatusSnapshot(res);
          return res;
        }
        if (elapsed < minWaitMs && !sawLocked) {
          continue;
        }
        const idleSettled = Boolean(!sawLocked && idleUnlockPolls > 0 && unlockedStreak >= idleUnlockPolls);
        if (res.connected && !res.locked && ((sawLocked && unlockedStreak >= 2) || idleSettled || (!hasPriorEndpointOrKey && !needActualPeerChange && elapsed >= 2800))) {
          _commitWaitStatusSnapshot(res);
          return res;
        }
      } else if (elapsed < minWaitMs && !sawLocked) {
        continue;
      } else if (expectConnected === false) {
        if (!res.connected) {
          _commitWaitStatusSnapshot(res);
          return res;
        }
        if (sawLocked && unlockedStreak >= 2) {
          _commitWaitStatusSnapshot(res);
          reconcileServerDiscreetAndStealthState(res, { allowRender: false });
          return res;
        }
      } else if (!res.locked && (sawLocked || elapsed >= minWaitMs)) {
        _commitWaitStatusSnapshot(res);
        reconcileServerDiscreetAndStealthState(res, { allowRender: false });
        return res;
      }
    } catch (e) {}
  }
  return null;
}

// Fetch live telemetry from ubus
export async function refreshTelemetry(opts = {}) {
  if (ubus.needsLogin) return;
  if (state.flightOpActive && !opts.force) return;
  const reqSeq = ++_telemetrySeq;
  state.lastSyncAt = Date.now();
  try {
    const res = await callRpc('getStatus');
    if (reqSeq !== _telemetrySeq) return;
    if (state.flightOpActive && !opts.force) return;
    if (res && (typeof res.connected === 'boolean' || (res.status === 'ok' && res.conf_mtime !== undefined))) {
      // Do not paint intermediate transient states while router lock is held during an active operation
      if (res.locked && !opts.force) {
        return;
      }
      const wasHydrated = Boolean(state.status?._telemetryHydrated);
      const prevConfigured = Boolean(state.status?.configured);
      const prevConn = Boolean(state.status?.connected);
      const prevHasGate = Boolean(state.status?.has_initial_gate);
      const prevHasCreds = Boolean(state.status?.has_vault_creds);
      const prevConfMtime = Number(state._lastSeenConfMtime || 0) || 0;
      const nextConfMtime = Number(res.conf_mtime || 0) || 0;
      const hasNewConfMtime = nextConfMtime > 0 && prevConfMtime > 0 && nextConfMtime > prevConfMtime;
      const suppressExternalConf = Boolean(
        res.locked ||
        state.status?.locked ||
        Date.now() < (state._localBgActionUntil || 0) ||
        state.cardPopup?.cancelling
      );
      if (nextConfMtime > 0 && nextConfMtime > prevConfMtime) {
        state._lastSeenConfMtime = nextConfMtime;
      }
      const prevProvForCache = String(state.status?.provider || '').trim().toLowerCase();
      const nextProvForCache = String(res.provider || '').trim().toLowerCase();
      const providerSwitchedOutOfBand = Boolean(prevProvForCache && nextProvForCache && prevProvForCache !== nextProvForCache);
      const isExternalConfChange = !suppressExternalConf && hasNewConfMtime && ((Date.now() - (state._lastLocalMutationAt || 0)) > 5000);
      if (isExternalConfChange || providerSwitchedOutOfBand) {
        state._pendingExternalConfRefresh = true;
      }
      if (providerSwitchedOutOfBand) {
        clearDestinationCache();
        if (state.settings && typeof state.settings === 'object') {
          state.settings.provider = res.provider;
        }
      }
      state.status = { ...state.status, ...res, _telemetryHydrated: true };
      if (res.provider_catalog && typeof res.provider_catalog === 'object') {
        state.providerCatalog = {
          ...state.providerCatalog,
          loaded: true,
          providers: res.provider_catalog.providers || res.provider_catalog || {},
          last_synced: res.provider_catalog.last_synced || state.providerCatalog?.last_synced || ''
        };
      }
      if (Array.isArray(res.recent_destinations)) {
        state.recentDestinations = res.recent_destinations;
      }
      reconcileServerDiscreetAndStealthState(res);
      if (res.version || res.current_version || res.update_available !== undefined || res.auto_update !== undefined) {
        normalizeUpdateInfo(res);
      }
      try {
        if (!isCoverModeLocked()) {
          const { provider_catalog: _pc, recent_destinations: _rd, ...cacheableStatus } = state.status || {};
          const serializedStatus = JSON.stringify(cacheableStatus);
          if (serializedStatus !== state._lastCachedStatusStr) {
            state._lastCachedStatusStr = serializedStatus;
            safeStorageSet('sessionStorage', 'sys_gw_state_cache', serializedStatus);
          }
        } else if (state._lastCachedStatusStr !== null) {
          state._lastCachedStatusStr = null;
          safeStorageRemove('sessionStorage', 'sys_gw_state_cache');
        }
      } catch (e) {}
      updateTelemetryUI();
      updateVersionBadgesUI();
      const activeEl = typeof document !== 'undefined' ? document.activeElement : null;
      const hasFocusedControl = Boolean(activeEl && ['INPUT', 'TEXTAREA', 'SELECT'].includes(activeEl.tagName));
      const canRefreshExternalView = !hasFocusedControl && !isUserEditingOrBusy() && !state.flightOpActive;
      const checklistEl = typeof document !== 'undefined' ? document.getElementById('cockpit-first-flight-checklist') : null;
      const shouldHideChecklistNow = Boolean(res.connected || res.wg_server_active || (res.has_initial_gate && (res.has_vault_creds || Number(res.wg_conf_count || 0) + Number(res.ovpn_conf_count || 0) > 0)));
      let renderedCockpit = false;
      if (
        state.currentRoute === 'cockpit' &&
        !hasFocusedControl &&
        !isUserEditingOrBusy() &&
        (!wasHydrated ||
          prevConn !== Boolean(res.connected) ||
          prevConfigured !== Boolean(res.configured) ||
          prevHasGate !== Boolean(res.has_initial_gate) ||
          prevHasCreds !== Boolean(res.has_vault_creds) ||
          (checklistEl && shouldHideChecklistNow) ||
          isExternalConfChange)
      ) {
        renderContentArea();
        renderedCockpit = true;
      }
      if (isExternalConfChange) {
        const nowMs = Date.now();
        if (!state._lastExternalConfToastAt || (nowMs - state._lastExternalConfToastAt) >= 10000) {
          state._lastExternalConfToastAt = nowMs;
          showToast('🔄 Router settings updated from another session — view refreshed.', 'info');
        }
      }
      if (state._pendingExternalConfRefresh && canRefreshExternalView && !opts.skipRouteRefresh) {
        state._pendingExternalConfRefresh = false;
        if (state.currentRoute === 'cockpit') {
          if (!renderedCockpit) renderContentArea();
        } else if (['settings', 'split-tunnel', 'diagnostics', 'maintenance', 'configs', 'server-mode', 'backup', 'servers', 'quick-setup', 'setup'].includes(state.currentRoute)) {
          await fetchRouteData(state.currentRoute, { silent: true }).catch(() => {});
        }
      }
      if (res.configured === false && !isCoverModeLocked() && !state._autoLaunchedFirstFlight) {
        const skipped = safeStorageGet('sessionStorage', 'sys_gw_skip_first_flight') === '1';
        if (!skipped && (state.currentRoute === 'cockpit' || !state.currentRoute)) {
          state._autoLaunchedFirstFlight = true;
          state.wizard.step = 1;
          navigate('setup');
        }
      }
    }
  } catch (err) {
    console.warn('Telemetry fetch error:', err);
  }
}

const ROUTE_PROGRESS_TITLES = {
  cockpit: 'Flight Deck (HUD)',
  'quick-setup': 'Quick Feature Setup',
  setup: 'Guided Setup Wizard',
  servers: 'Select Destination',
  configs: 'Config Files (.conf / .ovpn)',
  diagnostics: 'Diagnostics & Recorder',
  'split-tunnel': 'Split-Tunneling',
  speedtest: 'Tunnel Speedometer',
  'leak-test': 'Security & DNS Leak Test',
  settings: 'Settings & Tuning',
  backup: 'Backups & Snapshots',
  'server-mode': 'Inbound Server (Hangar)',
  maintenance: 'Maintenance Hangar',
  help: 'Flight Manual & Help',
  notes: 'Personal Logbook',
  notifications: 'Push & Email Alerts'
};

// Fetch view-specific data
export async function fetchRouteData(route, opts = {}) {
  const silent = !!opts.silent;
  if (silent && state._fetchingRouteData) return;
  const mySeq = (state._routeFetchSeq = (state._routeFetchSeq || 0) + 1);
  const isStale = () => mySeq !== state._routeFetchSeq;
  const entryScrollY = Math.max(
    window.scrollY || window.pageYOffset || document.documentElement?.scrollTop || 0,
    state._preserveScrollY || 0,
    state._lastUserScrollY || 0
  );
  if (entryScrollY > 0) {
    state._preserveScrollY = entryScrollY;
  }
  const safeRender = () => {
    if (isStale() || state.currentRoute !== route) return;
    if (silent && isUserEditingOrBusy()) return;
    renderContentArea();
  };
  const showRouteModal = !silent && !state.flightOpActive && (!isRouteDataReady(route) || Boolean(ROUTE_PROGRESS_TITLES[route]));
  if (!silent) {
    state._fetchingRouteData = true;
    state._activeRouteFetchNonSilentSeq = mySeq;
  }
  if (showRouteModal) {
    state._routeLoadingSeq = mySeq;
    const routeLabel = opts.sectionLabel || ROUTE_PROGRESS_TITLES[route] || route;
    showFlightProgressModal(
      `Loading ${routeLabel}...`,
      'Fetching live router telemetry & configuration — please wait...',
      0,
      { isRouteLoad: true, route }
    );
  }

  try {
  if (route === 'servers') {
    try {
      const targetProv = String((state.currentRoute === 'setup' ? state.wizard?.provider : (state.settings?.provider || state.status?.provider)) || '').trim().toLowerCase();
      const destArgs = targetProv ? { provider: targetProv } : {};
      const [res, sRes] = await Promise.all([
        callRpc('getDestinations', destArgs),
        callRpc('getSettings').catch(() => null)
      ]);
      if (isStale()) return;
      if (sRes && sRes.status === 'ok') {
        state.settings = sRes;
        reconcileServerDiscreetAndStealthState(sRes, { allowRender: false });
        if (sRes.gate_select) state.status.gate_select = sRes.gate_select;
      }
      state.aliases = res?.aliases || {};
      state.userAliases = res?.user_aliases || {};
      state.airports = res?.airports || {};
      state.destinationCityCodes = (res?.city_codes && typeof res.city_codes === 'object') ? res.city_codes : {};
      state.destinationsProvider = String(res?.provider || targetProv || '').trim().toLowerCase();
      if (Array.isArray(res?.recent_destinations)) {
        state.recentDestinations = res.recent_destinations;
        state.status.recent_destinations = res.recent_destinations;
      }
      state.destinations = (res?.destinations || []).map(d => {
        if (d.cities && Array.isArray(d.cities)) {
          d.cities.sort((a, b) => a.localeCompare(b));
        }
        return d;
      });
      state.destinationsLoaded = Array.isArray(res?.destinations) && res.destinations.length > 0;
      safeRender();
    } catch (e) {
      console.warn(e);
      if (isStale()) return;
      state.destinationsLoaded = false;
      safeRender();
    }
  } else if (route === 'configs') {
    try {
      const [res, ovRes] = await Promise.all([
        callRpc('getConfigs'),
        callRpc('getOvpnStatus').catch(() => null)
      ]);
      if (isStale()) return;
      state.configs = res?.configs || [];
      state._configsLoadedOnce = true;
      if (ovRes && ovRes.status === 'ok') {
        state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
      }
      safeRender();
    } catch (e) { console.warn(e); }
  } else if (route === 'diagnostics') {
    try {
      const [res, cRes, uRes, uciRes, dbgRes] = await Promise.all([
        callRpc('getDiagnostics', { type: state.diagnostics.type, lines: 40 }),
        callRpc('getConflicts').catch(() => ({})),
        callRpc('getUsage').catch(() => null),
        callRpc('getUciChecklist').catch(() => null),
        callRpc('getDebugStatus').catch(() => null)
      ]);
      if (isStale()) return;
      state.diagnostics.logs = res?.logs || [];
      state._diagnosticsLoadedOnce = true;
      state.conflicts = cRes?.conflicts || [];
      state.usage = (uRes && uRes.status === 'ok') ? uRes : null;
      state.uciChecklist = uciRes;
      if (dbgRes && dbgRes.status === 'ok') {
        const wasDebugActive = !!state.debugRecorder.data?.active;
        state.debugRecorder.data = dbgRes;
        state.status.debug_active = !!dbgRes.active;
        // Auto-expand only on an explicit (non-silent) load or when a trace newly starts;
        // background syncs must not reopen a card the user has closed.
        if (dbgRes.active && (!silent || !wasDebugActive)) state.cardOpen['diag-support-debug'] = true;
      }
      safeRender();
      renderDebugBanner();
      // Hydrate secondary/collapsed audit cards asynchronously so initial view renders in ~0.3s
      Promise.all([
        callRpc('getWorkloadAudit', { profile: state.workloadOptimizer.selectedProfile || '' }).catch(() => null),
        callRpc('getComplianceReport').catch(() => null),
        callRpc('getMetrics').catch(() => null),
        (!state.settings || state.settings.status !== 'ok') ? callRpc('getSettings').catch(() => null) : Promise.resolve(null)
      ]).then(([wRes, compRes, metRes, sRes]) => {
        if (isStale()) return;
        if (sRes && sRes.status === 'ok') {
          state.settings = sRes;
          reconcileServerDiscreetAndStealthState(sRes, { allowRender: false });
        }
        if (compRes && compRes.status === 'ok') state.complianceReport = compRes;
        if (metRes && metRes.status === 'ok') state.metricsData = metRes;
        if (wRes && wRes.status === 'ok') {
          state.workloadOptimizer.data = wRes;
          if (!state.workloadOptimizer.selectedProfile) state.workloadOptimizer.selectedProfile = wRes.profile || 'streaming';
        }
        if (state.currentRoute === 'diagnostics' && !isUserEditingOrBusy()) safeRender();
      }).catch(() => {});
    } catch (e) { console.warn(e); }
  } else if (route === 'split-tunnel') {
    try {
      const [res, ifRes, presetsRes] = await Promise.all([
        callRpc('getSplitTunnel'),
        callRpc('getNetworkInterfaces').catch(() => null),
        callRpc('getServicePresets').catch(() => null)
      ]);
      if (isStale()) return;
      const treeMtime = Number(presetsRes?.mtime ?? res?.bypass_tree_mtime ?? res?.mtime ?? state.splitTunnel?.presetsMtime ?? 0) || 0;
      state.splitTunnel = res
        ? { loaded: true, domains: [], devices: [], rules: [], subnets: [], ...res }
        : { loaded: true, domains: [], devices: [], rules: [], subnets: [] };
      if (!state.splitTunnel.bypass_tree && Array.isArray(presetsRes?.bypass_tree)) {
        state.splitTunnel.bypass_tree = presetsRes.bypass_tree;
      }
      state.splitTunnel.presetsMtime = treeMtime;
      if (state.bypassTreeUI && !state.bypassTreeUI.dirtyStructure) {
        state.bypassTreeUI.mtime = treeMtime;
      }
      state.splitTunnel.interfaces = ifRes?.interfaces || [];
      state.splitTunnel.bypassedInterfaces = ifRes?.bypassed || [];
      state.interfaces = ifRes?.interfaces || [];
      state._splitTunnelLoadedOnce = true;
      safeRender();
    } catch (e) { console.warn(e); }
  } else if (route === 'settings') {
    try {
      const [res, pfRes, alRes, vRes] = await Promise.all([
        callRpc('getSettings'),
        callRpc('getPortForward').catch(() => null),
        callRpc('getAliases').catch(() => ({})),
        callRpc('getVaultStatus').catch(() => ({}))
      ]);
      if (isStale()) return;
      state.settings = res || {};
      if (res && typeof res === 'object') {
        reconcileServerDiscreetAndStealthState(res, { allowRender: false });
      }
      if (res && (res.version || res.current_version || res.auto_update !== undefined)) {
        normalizeUpdateInfo(res);
      }
      updateVersionBadgesUI();
      if (pfRes) state.portForward = pfRes;
      state.aliasList = alRes?.aliases || [];
      state.vaultStatus = vRes || {};
      safeRender();
      // Hydrate secondary workload & destinations catalogs asynchronously
      Promise.all([
        (!state.workloadOptimizer?.data) ? callRpc('getWorkloadAudit', { profile: state.workloadOptimizer.selectedProfile || '' }).catch(() => null) : Promise.resolve(null),
        (!state.destinations || state.destinations.length === 0) ? callRpc('getDestinations').catch(() => null) : Promise.resolve(null)
      ]).then(([wRes, destRes]) => {
        if (isStale()) return;
        let changed = false;
        if (destRes && Array.isArray(destRes.destinations)) {
          state.destinations = destRes.destinations;
          changed = true;
        }
        if (wRes && wRes.status === 'ok') {
          state.workloadOptimizer.data = wRes;
          if (!state.workloadOptimizer.selectedProfile) state.workloadOptimizer.selectedProfile = wRes.profile || 'streaming';
          changed = true;
        }
        if (changed && state.currentRoute === 'settings' && !isUserEditingOrBusy()) safeRender();
      }).catch(() => {});
    } catch (e) { console.warn(e); }
  } else if (route === 'backup') {
    try {
      const res = await callRpc('getBackups');
      if (isStale()) return;
      state.backups = res?.backups || [];
      state._backupsLoadedOnce = true;
      safeRender();
    } catch (e) { console.warn(e); }
  } else if (route === 'server-mode') {
    try {
      const [res, ovRes] = await Promise.all([
        callRpc('getServerStatus'),
        callRpc('getOvpnStatus').catch(() => null)
      ]);
      if (isStale()) return;
      if (res && res.status === 'ok') {
        state.server = res;
        state._serverLoadedOnce = true;
      }
      if (ovRes && ovRes.status === 'ok') {
        state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
      }
      safeRender();
    } catch (e) { console.warn(e); }
  } else if (route === 'leak-test') {
    if (!state.leakTest.result && !state.leakTest.running && !silent) {
      runLeakTest();
    } else {
      safeRender();
    }
  } else if (route === 'maintenance') {
    if (!silent && !state.maintenance?.autopilot) {
      state.maintenance.loaded = false;
      renderContentArea();
    }
    try {
      const [ap, sb, fw, cr, uRes, sRes] = await Promise.all([
        callRpc('getAutopilot'),
        callRpc('getStandby'),
        callRpc('getFirewall'),
        callRpc('getCron'),
        callRpc('getUpdateStatus').catch(() => null),
        (!state.settings || state.settings.status !== 'ok') ? callRpc('getSettings').catch(() => null) : Promise.resolve(null)
      ]);
      if (isStale()) return;
      if (sRes && sRes.status === 'ok') {
        state.settings = sRes;
        reconcileServerDiscreetAndStealthState(sRes, { allowRender: false });
      }
      if (ap && typeof ap === 'object') {
        if (!ap.tod_rotation_schedule && state.settings?.tod_rotation_schedule) {
          ap.tod_rotation_schedule = state.settings.tod_rotation_schedule;
        } else if (ap.tod_rotation_schedule && state.settings && !state.settings.tod_rotation_schedule) {
          state.settings.tod_rotation_schedule = ap.tod_rotation_schedule;
        }
      }
      if (uRes && typeof uRes === 'object') {
        normalizeUpdateInfo(uRes);
        updateVersionBadgesUI();
      }
      state.maintenance = { loaded: true, autopilot: ap || {}, standby: sb || {}, firewall: fw || {}, cron: cr || {} };
    } catch (e) {
      console.warn(e);
      if (isStale()) return;
      state.maintenance.loaded = true;
    }
    safeRender();
  } else if (route === 'help') {
    try {
      const curKey = state.selectedWebDocTopic || 'quick-start';
      const [, h, d, n] = await Promise.all([
        ensureDocsLoaded(),
        callRpc('getHelp', { topic: state.help.topic }),
        callRpc('getDeals'),
        callRpc('getNotes', { topic: curKey })
      ]);
      if (isStale()) return;
      state.help = { topic: h?.topic || state.help.topic, topics: h?.topics || [], text: h?.text || '', deals: d?.links || [] };
      if (!silent) {
        state.docNoteContent = n?.note || '';
        state.docNoteMtimeTopic = curKey;
        state.docNoteMtime = recordNoteMtime(curKey, n?.mtime);
      }
    } catch (e) { console.warn(e); }
    safeRender();
  } else if (route === 'notes') {
    if (silent) return; // Never overwrite logbook editor while open
    try {
      const res = await callRpc('listNotes');
      if (isStale()) return;
      state.notes.list = res?.notes || [];
      const activeTop = state.notes.activeTopic || 'general';
      const curRes = await callRpc('getNotes', { topic: activeTop });
      if (isStale()) return;
      state.notes.currentContent = curRes?.note || '';
      state.notes.currentMtime = recordNoteMtime(activeTop, curRes?.mtime);
      state.notes.savedContent = state.notes.currentContent;
      state.notes._savedTopic = activeTop;
    } catch (e) { console.warn(e); }
    if (!isStale() && state.currentRoute === route) renderContentArea();
  } else if (route === 'quick-setup') {
    if (typeof window.ensureQuickSetupDataLoaded === 'function') {
      await window.ensureQuickSetupDataLoaded();
    }
    if (isStale()) return;
    safeRender();
  } else if (route === 'setup') {
    if (!state._preserveWizardPick) {
      syncWizardFromLiveStatus({ syncProvider: true });
    }
    try {
      const ok = await hydrateSetupCatalogs(isStale);
      if (!ok) return;
    } catch (e) {}
    safeRender();
  } else if (route === 'speedtest') {
    safeRender();
  } else if (route === 'notifications') {
    if (silent && !opts.force) return; // Never overwrite notification form inputs while open
    if (!state.notifications?._loadedOnce) {
      state.notifications.loading = true;
      renderContentArea();
    }
    try {
      const [res, srvRes, sRes] = await Promise.all([
        callRpc('getNotifications'),
        (!state.server || state.server.status !== 'ok') ? callRpc('getServerStatus').catch(() => null) : Promise.resolve(null),
        (!state.settings || state.settings.status !== 'ok') ? callRpc('getSettings').catch(() => null) : Promise.resolve(null)
      ]);
      if (isStale()) return;
      if (sRes && sRes.status === 'ok') {
        state.settings = sRes;
        reconcileServerDiscreetAndStealthState(sRes, { allowRender: false });
      }
      if (srvRes && srvRes.status === 'ok') {
        state.server = srvRes;
        state._serverLoadedOnce = true;
      }
      if (res && res.status === 'ok') {
        hydrateNotificationsConfigFromRpc(res);
      }
    } catch (e) {
      console.warn('Failed to fetch notification preferences:', e);
    } finally {
      state.notifications.loading = false;
      if (!isStale()) {
        state.notifications._loadedOnce = true;
        state.notifications.loaded = true;
        if (!silent && state.currentRoute === route) renderContentArea();
        else safeRender();
      }
    }
  }
  } finally {
    if (!silent && (!state._activeRouteFetchNonSilentSeq || mySeq === state._activeRouteFetchNonSilentSeq)) {
      state._fetchingRouteData = false;
    }
    if (!isStale() && !silent) {
      safeRender();
    }
    if ((showRouteModal && state._routeLoadingSeq === mySeq) || (!isStale() && state._isRouteLoadingModal)) {
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(() => {
          if (state._isRouteLoadingModal && (state._routeLoadingSeq === mySeq || !isStale())) hideFlightProgressModal();
        });
      } else {
        hideFlightProgressModal();
      }
    }
    if (!isStale() && entryScrollY > 0 && state.currentRoute === route) {
      window.scrollTo(0, entryScrollY);
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(() => {
          if (state.currentRoute === route && (window.scrollY || 0) < entryScrollY) {
            window.scrollTo(0, entryScrollY);
          }
        });
      }
    }
  }
}

function hydrateNotificationsConfigFromRpc(res) {
  if (!res || res.status !== 'ok') return;
  state.notifications.mtime = Number(res.mtime || 0) || 0;
  state.notifications.config = {
    enabled: res.enabled === 1 || res.enabled === true || res.enabled === '1',
    service: res.service || 'ntfy',
    ntfy_topic: res.ntfy_topic || '',
    ntfy_server: res.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER,
    discord_webhook: res.discord_webhook || '',
    discord_webhook_set: !!(res.discord_webhook_set === 1 || res.discord_webhook_set === true || (res.discord_webhook && String(res.discord_webhook).includes('••••'))),
    telegram_bot_token: res.telegram_bot_token || '',
    telegram_bot_token_set: !!(res.telegram_bot_token_set === 1 || res.telegram_bot_token_set === true || (res.telegram_bot_token && String(res.telegram_bot_token).includes('••••'))),
    telegram_chat_id: res.telegram_chat_id || '',
    generic_url: res.generic_url || '',
    smtp_engine_installed: !!(res.smtp_engine_installed === 1 || res.smtp_engine_installed === true),
    smtp_engine_bin: res.smtp_engine_bin || 'none',
    smtp_host: res.smtp_host || '',
    smtp_port: Number(res.smtp_port || COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS),
    smtp_security: res.smtp_security || 'starttls',
    smtp_from: res.smtp_from || '',
    smtp_to: res.smtp_to || '',
    smtp_user: res.smtp_user || '',
    smtp_pass: res.smtp_pass || '',
    smtp_pass_set: !!(res.smtp_pass_set === 1 || res.smtp_pass_set === true || (res.smtp_pass && String(res.smtp_pass).includes('••••'))),
    deadman_enabled: res.deadman_enabled === 1 || res.deadman_enabled === true || res.deadman_enabled === '1',
    deadman_url: res.deadman_url || '',
    notify_heartbeat: String(res.notify_heartbeat || '0'),
    throttle_minutes: (res.throttle_minutes !== undefined && res.throttle_minutes !== null && Number.isFinite(Number(res.throttle_minutes))) ? Number(res.throttle_minutes) : COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN,
    wan_down_threshold_min: (res.wan_down_threshold_min !== undefined && res.wan_down_threshold_min !== null && Number.isFinite(Number(res.wan_down_threshold_min))) ? Number(res.wan_down_threshold_min) : COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN,
    key_age_days: (res.key_age_days !== undefined && res.key_age_days !== null && Number.isFinite(Number(res.key_age_days))) ? Number(res.key_age_days) : COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS,
    remote_guard_enabled: res.remote_guard_enabled === 1 || res.remote_guard_enabled === true || res.remote_guard_enabled === '1',
    peer_enabled: res.peer_enabled === 1 || res.peer_enabled === true || res.peer_enabled === '1',
    peer_service: res.peer_service || 'ntfy',
    peer_ntfy_topic: res.peer_ntfy_topic || '',
    peer_ntfy_server: res.peer_ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER,
    peer_discord_webhook: res.peer_discord_webhook || '',
    peer_discord_webhook_set: !!(res.peer_discord_webhook_set === 1 || res.peer_discord_webhook_set === true || (res.peer_discord_webhook && String(res.peer_discord_webhook).includes('••••'))),
    peer_telegram_bot_token: res.peer_telegram_bot_token || '',
    peer_telegram_bot_token_set: !!(res.peer_telegram_bot_token_set === 1 || res.peer_telegram_bot_token_set === true || (res.peer_telegram_bot_token && String(res.peer_telegram_bot_token).includes('••••'))),
    peer_telegram_chat_id: res.peer_telegram_chat_id || '',
    peer_generic_url: res.peer_generic_url || '',
    peer_smtp_to: res.peer_smtp_to || '',
    peer_deadman_enabled: res.peer_deadman_enabled === 1 || res.peer_deadman_enabled === true || res.peer_deadman_enabled === '1',
    peer_deadman_url: res.peer_deadman_url || '',
    notify_peer_connect: !!(res.notify_peer_connect || res.NOTIFY_PEER_CONNECT === '1' || res.NOTIFY_PEER_CONNECT === true)
  };
}

// Build a lightweight router state fingerprint so silent 45s sync skips heavy multi-RPC route reloads when nothing changed
export function computeTelemetryStateHash(st) {
  if (!st || typeof st !== 'object') return '';
  return [
    st.connected ? 1 : 0,
    st.interface || '',
    st.provider || '',
    st.location || '',
    st.endpoint || '',
    st.external_ip || '',
    st.internal_ip || '',
    st.kill_switch ? 1 : 0,
    st.gate_select || '',
    st.server_group || '',
    st.autopilot_enabled ? 1 : 0,
    st.standby_ready ? 1 : 0,
    st.standby_host || '',
    st.wg_server_active ? 1 : 0,
    st.ovpn_active ? 1 : 0,
    st.ovpn_installed ? 1 : 0,
    st.ovpn_server_active ? 1 : 0,
    st.tunnel_protocol || '',
    st.stealth_mode ? 1 : 0,
    st.mtu || 0,
    st.latest_version || '',
    st.update_available ? 1 : 0,
    st.update_rolled_back ? 1 : 0,
    st.debug_active ? 1 : 0,
    st.system_drift?.has_drift ? 1 : 0,
    st.conf_mtime || 0,
    st.last_autopilot_event || '',
    st.autopilot_advisory?.code || '',
    st.autopilot_advisory?.timestamp || 0
  ].join('|');
}

// Silent background re-sync when tab regains focus/visibility or after idle period
export async function syncActiveViewSilently(reason = 'auto') {
  if (ubus.needsLogin || document.hidden) return;
  const now = Date.now();
  if (reason !== 'manual' && now - (state.lastRouteSyncAt || 0) < 3000) {
    return;
  }
  state.lastRouteSyncAt = now;

  const prevHash = computeTelemetryStateHash(state.status);
  await refreshTelemetry({ skipRouteRefresh: true });
  const nextHash = computeTelemetryStateHash(state.status);
  const stateChanged = (prevHash !== nextHash) || (reason === 'manual');

  const flightBusy = Boolean(state.flightOpActive || state._isRouteLoadingModal || state._fetchingRouteData);
  if (reason === 'manual' || (!flightBusy && !isUserEditingOrBusy())) {
    const syncableRoutes = ['cockpit', 'settings', 'split-tunnel', 'diagnostics', 'maintenance', 'configs', 'server-mode', 'backup'];
    if (syncableRoutes.includes(state.currentRoute)) {
      if (state.currentRoute === 'cockpit') {
        if (stateChanged) renderContentArea();
      } else if (stateChanged || state.lastRouteFetchedForSync !== state.currentRoute) {
        state.lastRouteFetchedForSync = state.currentRoute;
        await fetchRouteData(state.currentRoute, { silent: true });
      }
    }
  }
  const badge = document.getElementById('sync-status-pill');
  if (badge) {
    badge.innerHTML = `${cockpitIcon('sync', 13, 'var(--status-emerald)')} Synced`;
    badge.style.opacity = '1';
    setTimeout(() => {
      const b = document.getElementById('sync-status-pill');
      if (b) b.style.opacity = '0.65';
    }, 2500);
  }
  if (reason === 'manual') {
    showToast('✓ Live router state synchronized.', 'info');
  }
}
window.syncActiveViewSilently = syncActiveViewSilently;

// Tunnel Toggle Action
export async function toggleTunnel() {
  if (state._toggleBusy) return;
  state._toggleBusy = true;
  try {
    const wasConn = !!state.status.connected;
  if (wasConn) {
    if (isAwayModeActive()) {
      const awayOk = await confirmAwayModeChange(
        'Disconnect Outbound VPN Tunnel',
        state.status.kill_switch
          ? 'Disconnecting the outbound VPN while Cabin Seal (Kill Switch) is STRICT will block normal LAN-to-WAN traffic and may interrupt Double-Hop remote clients.'
          : 'Disconnecting the outbound VPN tunnel will route traffic back to Direct WAN and may interrupt active VPN sessions.'
      );
      if (!awayOk) return;
    } else if (state.status.kill_switch || state.status.kill_switch_configured) {
      const ksOk = await showCockpitConfirm(
        'Disconnect the VPN tunnel while Cabin Seal (Kill Switch) is set to STRICT?\n\n' +
        'Because Cabin Seal is active to prevent IP leaks, normal LAN-to-WAN internet access will remain blocked while the tunnel is down unless you reconnect or switch Cabin Seal to OPEN.',
        { title: '🔒 Cabin Seal (Kill Switch) Active — Confirm Disconnect', confirmText: 'Disconnect Tunnel', danger: true }
      );
      if (!ksOk) return;
    }
  } else if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange('Connect Outbound VPN Tunnel', 'Connecting the outbound VPN tunnel will update router routing tables and firewall forwarding rules.'))) return;
  }
  state._connectingStatusLabel = wasConn ? 'STOPPING...' : 'CONNECTING';
  const btnOuter = document.getElementById('master-switch-ring');
  if (btnOuter) {
    btnOuter.className = 'power-btn-ring-outer connecting';
    const statusText = document.getElementById('switch-status-text');
    if (statusText) statusText.innerText = state._connectingStatusLabel;
  }

  showFlightProgressModal(
    wasConn ? 'Disconnecting VPN Tunnel...' : 'Connecting Encrypted VPN Tunnel...',
    wasConn
      ? 'Closing tunnel interface & updating Cabin Seal firewall rules — please wait...'
      : 'Negotiating WireGuard handshake & verifying router protections — please wait...',
    0
  );

  let skipRecoveryModal = false;
  let shouldShowRecovery = false;
  try {
    const res = await callRpc('toggleTunnel', { action: wasConn ? 'down' : 'up' });
    if (!res || res.status === 'error' || res.status === 'busy') {
      skipRecoveryModal = true;
      state._connectingStatusLabel = '';
      document.getElementById('master-switch-ring')?.classList.remove('connecting');
      updateTelemetryUI();
      hideFlightProgressModal();
      if (!res || res.status !== 'busy') {
        showToast(res?.message || 'Failed to toggle VPN tunnel.', 'error');
      }
      return;
    }
    await waitForRouterOperationComplete({
      expectConnected: !wasConn,
      minWaitMs: wasConn ? 600 : 800,
      maxWaitMs: 18000
    });
  } catch (e) {
    showToast(formatUserError(e, 'Action failed'), 'error');
  } finally {
    state._connectingStatusLabel = '';
    document.getElementById('master-switch-ring')?.classList.remove('connecting');
    try {
      if (!skipRecoveryModal) {
        await refreshTelemetry({ force: true });
        if (state.currentRoute && state.currentRoute !== 'cockpit') {
          await fetchRouteData(state.currentRoute, { silent: true }).catch(() => {});
        }
        renderApp();
        shouldShowRecovery = Boolean(!wasConn && !state.status.connected && !state.status.ovpn_active);
      } else {
        updateTelemetryUI();
      }
    } finally {
      hideFlightProgressModal();
    }
    if (shouldShowRecovery) {
      showConnectionRecoveryModal(state.status.hostname || state.status.endpoint || 'VPN Gateway', 'WireGuard® handshake did not complete within the timeout window.', { retryFn: () => toggleTunnel() });
    }
  }
  } finally {
    state._toggleBusy = false;
    state._connectingStatusLabel = '';
    const btnOuterDone = document.getElementById('master-switch-ring');
    if (btnOuterDone) btnOuterDone.classList.remove('connecting');
    updateTelemetryUI();
  }
}

// Format raw destination target (e.g. "edinburgh:GB", "new-york:US", "edinburgh.gb.wg.nordhold.net") into Title Case with (CC)
export function formatDestinationLabel(rawTarget) {
  const clean = String(rawTarget || '').split(';')[0].split('^')[0].trim();
  if (!clean) return '';
  const poolMatch = clean.match(/^([a-z0-9_-]+)\.([a-z]{2})\.wg\.nordhold\.net$/i);
  if (poolMatch) {
    const niceC = poolMatch[1].replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
    return `${niceC} (${poolMatch[2].toUpperCase()}) Pool`;
  }
  if (clean.includes(':')) {
    const parts = clean.split(':');
    const cPart = (parts[0] || '').trim();
    const ccPart = (parts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
    const niceC = cPart.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
    return ccPart ? `${niceC} (${ccPart})` : niceC;
  }
  if (clean.includes('.')) {
    return clean;
  }
  return clean.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
}
window.formatDestinationLabel = formatDestinationLabel;

// Close Manual Gate Picker Overlay Modal (preserves underlying scroll position)
export function closeManualGatePickerModal() {
  state.manualCityPicker = null;
  document.getElementById('wgop-manual-gate-picker-modal')?.remove();
}
window.closeManualGatePickerModal = closeManualGatePickerModal;

// Render Manual Gate Picker as a scroll-preserving overlay modal popup
export function renderManualGatePickerModal() {
  document.getElementById('wgop-manual-gate-picker-modal')?.remove();
  if (!state.manualCityPicker) return;

  const mp = state.manualCityPicker;
  const cleanCityLabel = formatDestinationLabel(mp.city);
  const currentLoc = (state.status.location || '').toLowerCase();
  const currentCity = (state.status.city || '').toLowerCase();
  const pickerCity = (mp.city || '').toLowerCase();
  const isCityConnected = state.status.connected && (currentLoc.includes(pickerCity) || currentCity === pickerCity);
  const activeHost = (state.status.hostname || '').toLowerCase();
  const activeIp = formatEndpointIpAndPort(state.status.endpoint || '').ip.toLowerCase();
  const activeShort = activeHost.split('.')[0];
  const poolHost = (mp.pool || '').trim().toLowerCase();
  const isPoolActive = Boolean(poolHost && isCityConnected && (
    state.status.gate_select === 'pool' ||
    activeHost === poolHost ||
    activeIp === poolHost
  ));
  const curSbHost = (state.status?.standby_host || state.settings?.standby?.host || state.maintenance?.standby?.host || '').toLowerCase();

  const overlay = document.createElement('div');
  overlay.id = 'wgop-manual-gate-picker-modal';
  overlay.setAttribute('role', 'dialog');
  overlay.setAttribute('aria-modal', 'true');
  overlay.setAttribute('aria-label', `Manual Gate Picker: ${cleanCityLabel}`);
  overlay.style.cssText = 'position:fixed; inset:0; z-index:1550; background:rgba(4,9,18,0.78); backdrop-filter:blur(5px); display:flex; align-items:center; justify-content:center; padding:12px; box-sizing:border-box;';
  overlay.addEventListener('click', (e) => {
    if (e.target === overlay) closeManualGatePickerModal();
  });

  const renderServerCard = (s, idx = -1) => {
    const sHost = String(s.hostname || '');
    const sHostLower = sHost.toLowerCase();
    const sLoad = Number(s.load ?? 0);
    const isSrvActive = state.status.connected && (
      activeHost === sHostLower ||
      (activeIp && activeIp === formatEndpointIpAndPort(s.ip || '').ip.toLowerCase()) ||
      (activeShort && sHostLower.split('.')[0] === activeShort)
    );
    const isSrvStandby = Boolean(curSbHost && sHostLower && curSbHost === sHostLower);
    const isTop = idx >= 0;
    const bgStyle = isSrvActive ? 'rgba(16, 185, 129, 0.16)' : (isTop ? 'rgba(245, 158, 11, 0.07)' : 'var(--bg-card)');
    const borderStyle = isSrvActive ? 'var(--status-emerald)' : (isTop ? 'rgba(245, 158, 11, 0.45)' : 'rgba(255, 255, 255, 0.1)');
    const loadBg = isTop ? 'rgba(16, 185, 129, 0.2)' : (sLoad < 35 ? 'rgba(16, 185, 129, 0.2)' : (sLoad < 75 ? 'rgba(245, 158, 11, 0.2)' : 'rgba(239, 68, 68, 0.2)'));
    const loadColor = isTop ? 'var(--status-emerald)' : (sLoad < 35 ? 'var(--status-emerald)' : (sLoad < 75 ? 'var(--status-amber)' : 'var(--status-coral)'));
    return `
      <div class="${isTop ? 'manual-gate-top-card' : 'manual-gate-server-card'}" data-filter="${escapeHtml(`${sHost} ${s.ip || ''} ${sLoad}% ${sLoad}`.toLowerCase())}" style="display: flex; flex-direction: column; gap: 6px; padding: 10px 12px; border-radius: var(--radius-sm); background: ${bgStyle}; border: 1.5px solid ${borderStyle}; box-sizing: border-box; min-width: 0;">
        <button type="button" class="hud-toggle-btn btn-pick-server" data-host="${escapeHtml(sHost)}" style="width: 100%; display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; background: transparent; border: none; padding: 2px 2px; text-align: left;">
          <div style="min-width: 0;">
            ${isTop ? `<span style="font-size: 11px; color: var(--status-amber); font-weight: 800; margin-right: 4px;">#${idx + 1}</span>` : ''}
            <strong style="color: var(--text-main); font-family: var(--font-mono); font-size: 13px;">${escapeHtml(sHost.split('.')[0])}</strong>
          </div>
          <div style="display: flex; align-items: center; gap: 5px; flex-wrap: wrap; justify-content: flex-end;">
            ${isSrvActive ? '<span class="badge-pass" style="font-size: 10px; padding: 2px 5px;">⭐ ACTIVE</span>' : ''}
            ${isSrvStandby ? '<span class="badge-warn" style="font-size: 10px; padding: 2px 5px;">⚡ STANDBY</span>' : ''}
            <span style="font-size: 11px; font-weight: 700; padding: 2px 7px; border-radius: 4px; background: ${loadBg}; color: ${loadColor};">
              ${isTop ? '🟢 ' : ''}${sLoad}% load
            </span>
          </div>
        </button>
        ${s.ip ? `
          <div style="display: flex; align-items: center; gap: 6px; padding: 0 2px; min-width: 0;">
            <span style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono); overflow: hidden; text-overflow: ellipsis;">${escapeHtml(s.ip)}</span>
            <button type="button" class="hud-toggle-btn btn-copy-server-ip" onclick="event.stopPropagation(); window.copyTextToClipboard?.('${escapeJsAttr(s.ip)}', '📋 Copied IP ${escapeJsAttr(s.ip)}!', this)" title="Copy server IP ${escapeHtml(s.ip)}" aria-label="Copy IP ${escapeHtml(s.ip)}" style="padding: 1px 6px; font-size: 10.5px; line-height: 1.3; min-height: 22px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);">📋</button>
          </div>
        ` : ''}
        <div style="display: flex; gap: 6px; padding-top: 6px; border-top: 1px solid rgba(255, 255, 255, 0.08);">
          <button type="button" class="hud-toggle-btn" onclick="event.stopPropagation(); Promise.resolve(window.pinStandbyServer('${escapeJsAttr(sHost)}', '${escapeJsAttr(s.ip || '')}', '')).then(() => { if (window.renderManualGatePickerModal) window.renderManualGatePickerModal(); })" title="Pin this server as your Warm Standby failover gate" style="flex: 1; justify-content: center; padding: 5px 8px; font-size: 11px; color: ${isSrvStandby ? 'var(--status-amber)' : 'var(--accent-cyan)'}; border-color: ${isSrvStandby ? 'rgba(245, 158, 11, 0.5)' : 'rgba(0, 180, 216, 0.35)'};">
            📌 Standby
          </button>
          <button type="button" class="hud-toggle-btn" onclick="event.stopPropagation(); window.saveServerToConf('${escapeJsAttr(sHost)}', '${escapeJsAttr(s.ip || '')}', '', '${escapeJsAttr(mp.city)}')" title="Save this server to ${escapeHtml(COCKPIT_DEFAULTS.PATHS.WG_CONFIG)}/ as a .conf profile" style="flex: 1; justify-content: center; padding: 5px 8px; font-size: 11px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);">
            💾 Save .conf
          </button>
        </div>
      </div>
    `;
  };

  overlay.innerHTML = `
    <div id="manual-city-picker-card" class="card" style="width: 100%; max-width: 980px; max-height: 88vh; display: flex; flex-direction: column; margin: 0; border: 1.5px solid var(--accent-cyan); background: var(--bg-card-elevated); box-shadow: 0 22px 60px rgba(0,0,0,0.65); overflow: hidden; box-sizing: border-box;">
      <div class="card-header" style="border-bottom: 1px solid rgba(0, 180, 216, 0.2); flex-shrink: 0;">
        <div>
          <div class="card-title" style="color: var(--accent-cyan); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>🎯</span>
            <span>Manual Gate Picker: ${escapeHtml(cleanCityLabel)}</span>
            ${renderProviderContextBadge(mp.provider || state.settings?.provider || state.status?.provider, { compact: true })}
            <button type="button" class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('servers-city-picker')" title="Learn about Manual Gate Picker">ℹ️ Help</button>
            ${typeof renderRelatedMenuBtn === 'function' ? renderRelatedMenuBtn('servers-city-picker') : ''}
          </div>
          <div class="u-card-sub">
            ${mp.pool
              ? 'Choose the provider-managed City Pool domain at the top (provider dynamically assigns backend node) OR pick any standalone individual server below (separate cluster unrelated to the pool):'
              : 'Pick any standalone individual server below to connect directly:'}
          </div>
        </div>
        <div class="u-flex-center-wrap">
          <button type="button" class="hud-toggle-btn" onclick="window.quickCreateCityAliasUI('${escapeJsAttr(mp.city)}', '${escapeJsAttr(mp.country_code || mp.country || '')}', '${escapeJsAttr(mp.country || '')}')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4); font-size: 11.5px; padding: 5px 10px;" title="View, create, or manage shortcut aliases for this city">🏷️ City Aliases</button>
          <button type="button" id="btn-close-server-picker" class="hud-toggle-btn modal-close-btn" title="Close Picker (Esc)">✕</button>
        </div>
      </div>
      <div style="padding: 16px; overflow-y: auto; flex: 1; min-height: 0; box-sizing: border-box;">
        ${mp.loading ? `
          <div style="padding: 28px; text-align: center; color: var(--accent-cyan);">
            <div style="font-size: 24px; animation: radarPulse 1.2s infinite ease-in-out;">⚡</div>
            <div style="margin-top: 8px; font-weight: 600;">Querying live server load for ${escapeHtml(cleanCityLabel)}...</div>
          </div>
        ` : `
          ${mp.pool ? `
            <button type="button" class="hud-toggle-btn btn-pick-server" data-host="${escapeHtml(mp.pool || mp.city)}" style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; width: 100%; padding: 12px 16px; margin-bottom: 16px; background: ${isPoolActive ? 'rgba(16, 185, 129, 0.15)' : 'rgba(0, 180, 216, 0.08)'}; border: 1.5px solid ${isPoolActive ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; border-radius: var(--radius-md); text-align: left; box-sizing: border-box;">
              <div style="min-width: 0;">
                <div style="font-weight: 800; color: ${isPoolActive ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; font-size: 13.5px;">
                  🌐 ${escapeHtml(cleanCityLabel)} City Pool Gateway (Provider-Managed Pool)
                </div>
                <div style="font-size: 11.5px; color: var(--text-muted); font-family: var(--font-mono); margin-top: 2px; word-break: break-all;">
                  ${escapeHtml(mp.pool)}
                </div>
                <div style="font-size: 11px; color: var(--text-dim); margin-top: 3px;">
                  Provider dynamically assigns a backend node behind this pool domain (separate from standalone servers below; individual pool nodes cannot be picked directly).
                </div>
              </div>
              ${isPoolActive ? '<span class="badge-pass" style="font-size: 11px;">⭐ ACTIVE GATEWAY</span>' : ''}
            </button>
          ` : ''}

          ${(mp.servers || []).length > 8 ? `
            <div style="display: flex; align-items: center; gap: 8px; margin-bottom: 14px;">
              <input id="manual-gate-filter-input" type="text" class="cockpit-input" value="${escapeHtml(mp.filterQuery || '')}" placeholder="🔍 Filter ${(mp.servers || []).length} standalone servers by hostname, IP, or load %..." style="flex: 1; font-size: 12.5px; padding: 7px 11px;">
              <span id="manual-gate-filter-count" style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono); white-space: nowrap; display: ${mp.filterQuery ? 'inline' : 'none'};"></span>
              <button type="button" id="btn-clear-gate-filter" class="hud-toggle-btn" style="display: ${mp.filterQuery ? 'inline-flex' : 'none'}; padding: 6px 10px; font-size: 11px; color: var(--status-amber);" title="Clear server filter">✕ Clear</button>
            </div>
          ` : ''}

          ${(mp.servers || []).length > 5 ? `
            <div id="manual-gate-top5-wrap">
              <div style="font-size: 11px; text-transform: uppercase; color: var(--status-amber); font-weight: 800; margin-bottom: 8px; letter-spacing: 0.5px;">
                🏆 Top 5 Lowest-Load Standalone Servers (Separate from City Pool)
              </div>
              <div style="display: grid; grid-template-columns: repeat(auto-fill, minmax(min(260px, 100%), 1fr)); gap: 10px; margin-bottom: 18px;">
                ${(mp.servers || []).slice(0, 5).map((s, idx) => renderServerCard(s, idx)).join('')}
              </div>
            </div>
          ` : ''}

          <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 10px;">
            All Standalone Individual Servers in ${escapeHtml(cleanCityLabel)} (${(mp.servers || []).length} Servers • Separate from City Pool • Sorted by Load)
          </div>
          ${(mp.servers || []).length === 0 ? `
            <div style="padding: 18px; text-align: center; color: var(--text-dim); font-size: 12.5px;">
              No individual servers found for ${escapeHtml(cleanCityLabel)}. Try rebuilding the server cache in Maintenance → Scheduled Maintenance.
            </div>
          ` : `
            <div id="manual-gate-all-grid" style="display: grid; grid-template-columns: repeat(auto-fill, minmax(min(260px, 100%), 1fr)); gap: 10px;">
              ${(mp.servers || []).map(s => renderServerCard(s, -1)).join('')}
            </div>
            <div id="manual-gate-filter-empty" style="display: none; padding: 18px; text-align: center; color: var(--text-dim); font-size: 12.5px;">
              No standalone servers matched your filter.
            </div>
          `}
        `}
      </div>
    </div>
  `;

  document.body.appendChild(overlay);
  overlay.querySelector('#btn-close-server-picker')?.addEventListener('click', closeManualGatePickerModal);
  overlay.querySelectorAll('.btn-pick-server').forEach(btn => {
    btn.addEventListener('click', () => {
      const host = btn.getAttribute('data-host');
      closeManualGatePickerModal();
      switchDestination(host);
    });
  });

  const gateFilterInput = overlay.querySelector('#manual-gate-filter-input');
  const applyGateServerFilter = () => {
    const rawQ = String(gateFilterInput?.value || '');
    if (state.manualCityPicker) state.manualCityPicker.filterQuery = rawQ;
    const q = rawQ.trim().toLowerCase();
    const top5Wrap = overlay.querySelector('#manual-gate-top5-wrap');
    if (top5Wrap) top5Wrap.style.display = q ? 'none' : '';
    const cards = overlay.querySelectorAll('#manual-gate-all-grid .manual-gate-server-card');
    let visible = 0;
    cards.forEach(card => {
      const hay = card.getAttribute('data-filter') || '';
      const match = !q || hay.includes(q);
      card.style.display = match ? 'flex' : 'none';
      if (match) visible++;
    });
    const emptyEl = overlay.querySelector('#manual-gate-filter-empty');
    if (emptyEl) emptyEl.style.display = (cards.length > 0 && visible === 0) ? 'block' : 'none';
    const countEl = overlay.querySelector('#manual-gate-filter-count');
    const clearBtn = overlay.querySelector('#btn-clear-gate-filter');
    if (countEl) {
      countEl.style.display = q ? 'inline' : 'none';
      countEl.textContent = q ? `${visible}/${cards.length}` : '';
    }
    if (clearBtn) clearBtn.style.display = q ? 'inline-flex' : 'none';
  };
  if (gateFilterInput) {
    gateFilterInput.addEventListener('input', applyGateServerFilter);
    gateFilterInput.addEventListener('keydown', (ev) => {
      if (ev.key === 'Escape' && gateFilterInput.value) {
        ev.stopPropagation();
        gateFilterInput.value = '';
        applyGateServerFilter();
      }
    });
    overlay.querySelector('#btn-clear-gate-filter')?.addEventListener('click', () => {
      gateFilterInput.value = '';
      applyGateServerFilter();
      gateFilterInput.focus();
    });
    if (mp.filterQuery) applyGateServerFilter();
  }
}
window.renderManualGatePickerModal = renderManualGatePickerModal;

// Open City Server Picker Modal directly (overlay popup — preserves underlying scroll position)
export async function openCityServerModal(cityName) {
  if (!cityName) return;
  const cityLabel = formatDestinationLabel(cityName);
  state.manualCityPicker = { city: cityName, loading: true, servers: [], pool: '' };
  renderManualGatePickerModal();

  try {
    const res = await callRpc('getCityServers', { city: cityName });
    if (!state.manualCityPicker || state.manualCityPicker.city !== cityName) return;
    const servers = res?.servers || [];
    servers.sort((a, b) => (a.load || 0) - (b.load || 0));
    state.manualCityPicker = {
      city: cityName,
      loading: false,
      country_code: res?.country_code || '',
      pool: (res?.pool || '').trim(),
      servers: servers
    };
    renderManualGatePickerModal();
  } catch (e) {
    showToast(`Failed to load server list for ${cityLabel}: ` + e.message, 'error');
    closeManualGatePickerModal();
  }
}
window.openCityServerModal = openCityServerModal;

// Handle City Click (Depends on Gate Select Mode)
export async function handleCityClick(cityName) {
  if (!cityName) return;

  // If in Manual Mode: show server picker modal with live servers list sorted by load
  if (state.status.gate_select === 'manual') {
    return openCityServerModal(cityName);
  }

  // Otherwise (Pool or Fastest Server mode): connect directly to the city
  return switchDestination(cityName);
}

// Set Server Group directly (Dropdown Selection in HUD or Destinations page)
export async function setServerGroup(newGroup) {
  if (!newGroup) return false;
  const prevGroup = state.status.server_group || state.settings?.server_group || 'standard';
  const curGate = String(state.status?.gate_select || state.settings?.gate_select || '').toLowerCase();
  const isConnWg = Boolean(state.status?.connected && !state.status?.ovpn_active);
  const isLiveGroupSwitch = Boolean(isConnWg && (curGate === 'pool' || curGate === 'server'));
  const prevHost = state.status?.hostname || '';
  const prevEp = state.status?.endpoint || '';
  const prevPubkey = state.status?.pubkey || '';
  let savedToastMsg = '';
  showFlightProgressModal(
    isLiveGroupSwitch ? 'Applying Server Group...' : 'Saving Server Specialty Group...',
    isLiveGroupSwitch
      ? `Switching specialty server group to ${newGroup} — please wait...`
      : `Saving specialty server group as ${newGroup} — please wait...`,
    160
  );
  try {
    const res = await callRpc('setSetting', { key: 'SERVER_GROUP', value: newGroup });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && prevGroup !== newGroup) {
        recordPopupUndo(`Revert Server Group to ${prevGroup}`, () => callRpc('setSetting', { key: 'SERVER_GROUP', value: prevGroup }));
      }
      state.status.server_group = newGroup;
      if (state.settings && state.settings.status === 'ok') {
        state.settings.server_group = newGroup;
      }
      if (res.syncing === true) {
        showFlightProgressModal(
          'Synchronizing Active Tunnel Group...',
          `Switching active tunnel to ${newGroup} specialty server group — please wait...`,
          0
        );
        await waitForRouterOperationComplete({
          expectConnected: isConnWg ? true : undefined,
          requirePeerChange: isConnWg,
          prevHost,
          prevEndpoint: prevEp,
          prevPubkey,
          minWaitMs: 1200,
          maxWaitMs: 16000,
          idleUnlockPolls: 4,
          busySubtext: `Switching active tunnel to ${newGroup} specialty server group & verifying handshake — please wait...`
        });
      }
      savedToastMsg = res.message || `Server specialty group updated to ${newGroup}.`;
    } else {
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not change Server Group.', 'error');
      }
      return false;
    }
    if (state.currentRoute === 'servers') await fetchRouteData('servers', { silent: true });
    else if (state.currentRoute === 'settings') await fetchRouteData('settings', { silent: true });
    await refreshTelemetry({ force: true });
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
    if (savedToastMsg) showToast(savedToastMsg, 'success');
    return true;
  } catch (e) {
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
    showToast('Failed to set Server Group: ' + e.message, 'error');
    return false;
  }
}
window.setServerGroup = setServerGroup;

export async function toggleHudAutopilot() {
  if (state._togglingAutopilot) return;
  state._togglingAutopilot = true;
  const prev = !!state.status.autopilot_enabled;
  const next = !prev;
  showFlightProgressModal('Updating Autopilot...', next ? 'Arming self-healing Autopilot cron monitor — please wait...' : 'Pausing Autopilot — please wait...', 160);
  try {
    const res = await callRpc('setAutopilot', { enabled: next });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Autopilot', () => callRpc('setAutopilot', { enabled: prev }));
      }
      state.status.autopilot_enabled = !!res.enabled;
      showToast(res.message || (res.enabled ? 'Autopilot enabled.' : 'Autopilot disabled.'), 'success');
      if (state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'maint-autopilot') await fetchRouteData('maintenance', { silent: true });
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
    } else {
      updateTelemetryUI();
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not toggle Autopilot.', 'error');
      }
    }
  } catch (e) {
    updateTelemetryUI();
    hideFlightProgressModal();
    showToast(formatUserError(e, 'Failed to toggle Autopilot'), 'error');
  } finally {
    state._togglingAutopilot = false;
  }
}
window.toggleHudAutopilot = toggleHudAutopilot;

export async function toggleHudWgServer() {
  const wasOn = !!(state.status.wg_server_active || state.server?.active);
  if (wasOn) {
    if (isAwayModeActive()) {
      if (!(await confirmAwayModeChange('Stop Inbound VPN Server (WireGuard®)', 'Stopping the Inbound VPN Server (wgserver) will immediately disconnect all remote phones, laptops, and Site-to-Site peers connected via wgserver.'))) return false;
    } else {
      const stopOk = await showCockpitConfirm(
        'Stop the Inbound VPN Server (WireGuard® / wgserver)?\n\nAny remote phones, laptops, or Site-to-Site peers currently connected to your home router will be disconnected until the server is started again.',
        { title: '🛑 Stop Inbound VPN Server (WireGuard®)', confirmText: 'Stop Server', danger: true }
      );
      if (!stopOk) return false;
    }
  }
  showFlightProgressModal(
    wasOn ? 'Stopping Inbound VPN Server (WireGuard®)...' : 'Starting Inbound VPN Server (WireGuard®)...',
    'Applying local Inbound Server interface & firewall rules — please wait...',
    0
  );
  let wasBusy = false;
  try {
    const res = await callRpc('toggleServer');
    if (res && res.status === 'busy') {
      wasBusy = true;
      return false;
    }
    if (res && res.status === 'error') {
      showToast(res.message || 'Failed to toggle server.', 'error');
      return false;
    }
    for (let i = 0; i < 4; i++) {
      await new Promise(r => setTimeout(r, 500));
      const stPoll = await callRpc('getStatus').catch(() => null);
      if (stPoll && stPoll.status === 'ok') {
        state.status = Object.assign({}, state.status, stPoll);
        if (Boolean(stPoll.wg_server_active) !== wasOn) break;
      }
    }
    if (state.currentRoute === 'server-mode') await fetchRouteData('server-mode', { silent: true });
    return true;
  } catch (e) {
    showToast('Failed to toggle server: ' + e.message, 'error');
    return false;
  } finally {
    try {
      if (!wasBusy) {
        await refreshTelemetry({ force: true }).catch(() => {});
        updateTelemetryUI();
        renderContentArea();
      } else {
        updateTelemetryUI();
      }
    } finally {
      hideFlightProgressModal();
    }
  }
}
window.toggleHudWgServer = toggleHudWgServer;

function scheduleGateSyncRefresh(modeLabel, gateSelectVal, alreadySynced = false, skippedSync = false) {
  if (state._gateSyncTimer3s) { clearTimeout(state._gateSyncTimer3s); state._gateSyncTimer3s = null; }
  if (state._gateSyncTimer9s) { clearTimeout(state._gateSyncTimer9s); state._gateSyncTimer9s = null; }
  const isSyncingActive = Boolean(
    !alreadySynced &&
    !skippedSync &&
    state.status.connected &&
    !state.status.ovpn_active &&
    (gateSelectVal === 'pool' || gateSelectVal === 'server')
  );
  if (isSyncingActive) {
    showToast(`Gate Mode set to ${modeLabel} — syncing active tunnel...`, 'success');
    state._gateSyncTimer3s = setTimeout(() => {
      state._gateSyncTimer3s = null;
      refreshTelemetry({ force: true }).catch(() => {});
    }, 3000);
    state._gateSyncTimer9s = setTimeout(() => {
      state._gateSyncTimer9s = null;
      refreshTelemetry({ force: true }).catch(() => {});
    }, 9000);
  } else if (alreadySynced) {
    showToast(`Gate Select Mode updated to ${modeLabel}.`, 'success');
  } else if (gateSelectVal === 'manual') {
    showToast(`Gate Select set to ${modeLabel} (applies on next destination pick).`, 'success');
  } else if (!state.status.connected) {
    showToast(`Gate Select set to ${modeLabel} (applies on next connection).`, 'success');
  } else if (state.status.ovpn_active) {
    showToast(`Gate Select set to ${modeLabel} (applies when WireGuard® is active).`, 'success');
  } else {
    showToast(`Gate Select Mode updated to ${modeLabel}.`, 'success');
  }
}

// Set Gate Select Mode directly (Dropdown Selection)
export async function setGateSelectMode(mode) {
  const prevMode = state.status.gate_select || state.settings?.gate_select || 'pool';
  const wasConnWg = Boolean(state.status?.connected && !state.status?.ovpn_active);
  const prevHost = state.status?.hostname || '';
  const prevEp = state.status?.endpoint || '';
  const prevPubkey = state.status?.pubkey || '';
  showFlightProgressModal('Applying Gate Select Mode...', 'Updating gateway selection policy on router — please wait...', 160);
  try {
    const res = await callRpc('setGateSelect', { mode });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && prevMode !== res.gate_select) {
        recordPopupUndo(`Revert Gate Select Mode to ${prevMode}`, () => callRpc('setGateSelect', { mode: prevMode }));
      }
      state.status.gate_select = res.gate_select;
      state.status.gate_select_display = res.gate_select_display;
      if (res.provider) state.status.provider = res.provider;
      if (state.settings && typeof state.settings === 'object') {
        state.settings.gate_select = res.gate_select;
        if (res.gate_select_display) state.settings.gate_select_display = res.gate_select_display;
        if (res.provider) state.settings.provider = res.provider;
      }
      const effProv = String(res.provider || state.status?.provider || state.settings?.provider || '').toLowerCase();
      const isAutoProv = Boolean(effProv && !['custom', 'manual', 'static'].includes(effProv));
      const shouldWaitGateSync = Boolean(
        wasConnWg &&
        isAutoProv &&
        (res.gate_select === 'pool' || res.gate_select === 'server') &&
        (res.syncing === true || (res.syncing !== false && prevMode !== res.gate_select))
      );
      let gateWaitRes = null;
      if (shouldWaitGateSync) {
        showFlightProgressModal(
          'Synchronizing Active Tunnel Gate...',
          `Switching active tunnel gateway to ${res.gate_select_display || mode} — please wait...`,
          0
        );
        gateWaitRes = await waitForRouterOperationComplete({
          expectConnected: true,
          requirePeerChange: true,
          prevHost,
          prevEndpoint: prevEp,
          prevPubkey,
          minWaitMs: 1200,
          maxWaitMs: 16000,
          idleUnlockPolls: 4,
          busySubtext: `Switching active tunnel gateway to ${res.gate_select_display || mode} & verifying handshake — please wait...`
        });
      }
      if (state.currentRoute === 'settings' || state.cardPopup?.cardId === 'settings-core') {
        await fetchRouteData('settings', { silent: true });
      } else if (state.currentRoute === 'servers' || state.cardPopup?.cardId === 'servers-gate') {
        await fetchRouteData('servers', { silent: true });
      }
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderApp();
      hideFlightProgressModal();
      scheduleGateSyncRefresh(res.gate_select_display || mode, res.gate_select, Boolean(gateWaitRes), res.syncing === false);
      if (mode === 'custom' || res.gate_select === 'custom') {
        await showStaticModeModal();
      }
      return true;
    } else {
      if (res?.status !== 'busy') {
        if (state.currentRoute === 'settings' || state.cardPopup?.cardId === 'settings-core') {
          await fetchRouteData('settings', { silent: true });
        }
        renderContentArea();
      }
      updateTelemetryUI();
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not change Gate Select mode.', 'error');
      }
      return false;
    }
  } catch (e) {
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
    showToast('Failed to set Gate Select mode: ' + e.message, 'error');
    return false;
  }
}

// Switch Destination Action (Fly to Gate/City/Server)
export async function switchDestination(target, opts = {}) {
  if (!target) return false;
  if (state._switchBusy) return false;
  state._switchBusy = true;
  try {
    const targetLabel = formatDestinationLabel(target);
    const isRotate = Boolean(opts && opts.rotate);
    if (isAwayModeActive()) {
      if (!(await confirmAwayModeChange(
        isRotate ? `Rotate VPN Server / IP in ${targetLabel}` : `Switch VPN Destination to ${targetLabel}`,
        isRotate
          ? 'Rotating to a different VPN server IP will briefly tear down and renegotiate the encrypted tunnel.'
          : 'Switching VPN servers will briefly tear down and renegotiate the encrypted tunnel.'
      ))) return false;
    }
    const prevHost = state.status.hostname || '';
    const prevEp = state.status.endpoint || '';
    const prevPubkey = state.status.pubkey || '';
    const prevCity = state.status.city || '';
    const targetSlug = String(target).split(':')[0].split('.')[0].toLowerCase();
    state.manualCityPicker = null;
    state._connectingTargetLabel = targetLabel;
    state._connectingStatusLabel = isRotate ? 'ROTATING...' : 'ROUTING...';
    const btnOuter = document.getElementById('master-switch-ring');
    if (btnOuter) btnOuter.className = 'power-btn-ring-outer connecting';
    renderContentArea();

    showFlightProgressModal(
      isRotate ? `Rotating IP / Server in ${targetLabel}...` : `Switching Server to ${targetLabel}...`,
      isRotate
        ? 'Selecting a fresh VPN server IP & renegotiating encrypted handshake — please wait...'
        : 'Negotiating encrypted WireGuard handshake & updating router routes — please wait...',
      0
    );

    try {
      const payload = isRotate ? { target, rotate: true } : { target };
      const res = await callRpc('switchDestination', payload);
      if (!res || res.status === 'error' || res.status === 'busy') {
        state._connectingTargetLabel = '';
        state._connectingStatusLabel = '';
        document.getElementById('master-switch-ring')?.classList.remove('connecting');
        updateTelemetryUI();
        renderContentArea();
        hideFlightProgressModal();
        if (!res || res.status !== 'busy') {
          showToast(res?.message || (isRotate ? 'Failed to rotate IP / server.' : 'Failed to switch destination.'), 'error');
        }
        return false;
      }
      const waitRes = await waitForRouterOperationComplete({
        expectConnected: true,
        isRotate,
        requirePeerChange: isRotate,
        prevHost,
        prevEndpoint: prevEp,
        prevPubkey,
        prevCity,
        targetSlug,
        minWaitMs: 800,
        maxWaitMs: 35000,
        busySubtext: isRotate
          ? `Rotating to a fresh server IP in ${targetLabel} & verifying tunnel handshake — please wait...`
          : `Connecting to ${targetLabel} & verifying tunnel handshake — please wait...`
      });
      state._connectingTargetLabel = '';
      state._connectingStatusLabel = '';
      document.getElementById('master-switch-ring')?.classList.remove('connecting');
      if (!waitRes) {
        await refreshTelemetry({ force: true });
      }
      updateTelemetryUI();
      if (!state.status.connected && !state.status.ovpn_active) {
        renderContentArea();
        hideFlightProgressModal();
        showConnectionRecoveryModal(targetLabel, `WireGuard® handshake with ${targetLabel} did not complete within the timeout window.`, { retryFn: () => switchDestination(target, opts), target });
        return false;
      }
      if (opts.returnRoute && state.currentRoute !== opts.returnRoute) {
        await navigate(opts.returnRoute);
      } else {
        renderContentArea();
      }
      hideFlightProgressModal();
      return true;
    } catch (e) {
      // During tunnel interface bring-up, uhttpd/ubus can briefly drop with Unknown router error (code 9).
      // Wait briefly and verify actual live router telemetry before reporting an error.
      await new Promise(r => setTimeout(r, 2000));
      state._connectingTargetLabel = '';
      state._connectingStatusLabel = '';
      document.getElementById('master-switch-ring')?.classList.remove('connecting');
      await refreshTelemetry({ force: true }).catch(() => {});
      updateTelemetryUI();
      const targetSlug = String(target).split(':')[0].split('.')[0].toLowerCase();
      const curCitySlug = String(state.status?.city || state.status?.location || state.status?.hostname || '').toLowerCase();
      const actualChanged = Boolean(
        (prevHost && state.status?.hostname && state.status.hostname !== prevHost) ||
        (prevEp && state.status?.endpoint && state.status.endpoint !== prevEp) ||
        (prevPubkey && state.status?.pubkey && state.status.pubkey !== prevPubkey)
      );
      const sameCityTarget = Boolean(isRotate || (targetSlug && prevCity && String(prevCity).toLowerCase().includes(targetSlug)));
      if ((state.status.connected || state.status.ovpn_active) && (actualChanged || (!sameCityTarget && curCitySlug.includes(targetSlug)))) {
        if (opts.returnRoute && state.currentRoute !== opts.returnRoute) {
          await navigate(opts.returnRoute);
        } else {
          renderContentArea();
        }
        hideFlightProgressModal();
        showToast(`Connected to ${targetLabel}.`, 'success');
        return true;
      }
      renderContentArea();
      hideFlightProgressModal();
      showToast(formatUserError(e, 'Failed to switch destination'), 'error');
      if (!state.status.connected && !state.status.ovpn_active) {
        showConnectionRecoveryModal(targetLabel, `Connection error to ${targetLabel}: ${e.message}`, { retryFn: () => switchDestination(target, opts), target });
      }
      return false;
    }
  } finally {
    state._switchBusy = false;
    state._connectingTargetLabel = '';
    state._connectingStatusLabel = '';
    const btnOuterDone = document.getElementById('master-switch-ring');
    if (btnOuterDone) btnOuterDone.classList.remove('connecting');
    updateTelemetryUI();
  }
}

// Cycle Gate Select Mode Action
export async function cycleGateSelect() {
  if (state._gateBusy) return;
  state._gateBusy = true;
  const prevMode = state.status.gate_select || state.settings?.gate_select || 'pool';
  const wasConnWg = Boolean(state.status?.connected && !state.status?.ovpn_active);
  const prevHost = state.status?.hostname || '';
  const prevEp = state.status?.endpoint || '';
  const prevPubkey = state.status?.pubkey || '';
  showFlightProgressModal('Updating Gate Select Mode...', 'Cycling gateway selection policy — please wait...', 160);
  try {
    const res = await callRpc('cycleGateSelect');
    if (res && res.status === 'ok') {
      state.status.gate_select = res.gate_select;
      state.status.gate_select_display = res.gate_select_display;
      if (state.settings && typeof state.settings === 'object') {
        state.settings.gate_select = res.gate_select;
        if (res.gate_select_display) state.settings.gate_select_display = res.gate_select_display;
      }
      const effProv = String(res.provider || state.status?.provider || state.settings?.provider || '').toLowerCase();
      const isAutoProv = Boolean(effProv && !['custom', 'manual', 'static'].includes(effProv));
      const shouldWaitGateSync = Boolean(
        wasConnWg &&
        isAutoProv &&
        (res.gate_select === 'pool' || res.gate_select === 'server') &&
        (res.syncing === true || (res.syncing !== false && prevMode !== res.gate_select))
      );
      let gateWaitRes = null;
      if (shouldWaitGateSync) {
        gateWaitRes = await waitForRouterOperationComplete({
          expectConnected: true,
          requirePeerChange: true,
          prevHost,
          prevEndpoint: prevEp,
          prevPubkey,
          minWaitMs: 1200,
          maxWaitMs: 16000,
          idleUnlockPolls: 10
        });
      }
      await refreshTelemetry({ force: true });
      scheduleGateSyncRefresh(res.gate_select_display || res.gate_select, res.gate_select, Boolean(gateWaitRes), res.syncing === false);
    }
  } catch (e) {
    showToast('Failed to cycle Gate Select mode: ' + e.message, 'error');
  } finally {
    state._gateBusy = false;
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
  }
}

// Activate Config (.conf profile)
export async function activateConfig(filename) {
  if (state._activateBusy) return false;
  state._activateBusy = true;
  try {
    if (isAwayModeActive()) {
      if (!(await confirmAwayModeChange(`Activate Tunnel Profile (${filename})`, 'Switching active tunnel profiles will renegotiate your VPN connection.'))) return false;
    } else {
      if (!(await showCockpitConfirm(`Fly using profile ${filename}?`, { title: '🚀 Activate Tunnel Profile', confirmText: 'Fly Now' }))) return false;
    }

    state._connectingTargetLabel = formatDestinationLabel(filename);
    state._connectingStatusLabel = 'ROUTING...';
    const prevHost = state.status.hostname || '';
    const prevEp = state.status.endpoint || '';
    const prevPubkey = state.status.pubkey || '';
    const btnOuter = document.getElementById('master-switch-ring');
    if (btnOuter) btnOuter.className = 'power-btn-ring-outer connecting';
    updateTelemetryUI();

    showFlightProgressModal(
      `Activating Profile ${filename}...`,
      'Applying tunnel configuration & verifying Cabin Seal — please wait...',
      0
    );

    try {
      const res = await callRpc('activateConfig', { filename });
      if (!res || res.status === 'error' || res.status === 'busy') {
        state._connectingTargetLabel = '';
        state._connectingStatusLabel = '';
        document.getElementById('master-switch-ring')?.classList.remove('connecting');
        updateTelemetryUI();
        hideFlightProgressModal();
        if (!res || res.status !== 'busy') {
          showToast(res?.message || 'Failed to activate tunnel profile.', 'error');
        }
        return false;
      }
      await waitForRouterOperationComplete({
        expectConnected: true,
        prevHost,
        prevEndpoint: prevEp,
        prevPubkey,
        minWaitMs: 800,
        maxWaitMs: 35000
      });
      state._connectingTargetLabel = '';
      state._connectingStatusLabel = '';
      document.getElementById('master-switch-ring')?.classList.remove('connecting');
      await refreshTelemetry({ force: true });
      if (state.currentRoute === 'configs') {
        await fetchRouteData('configs', { silent: true }).catch(() => {});
      }
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      if (!state.status.connected && !state.status.ovpn_active) {
        showConnectionRecoveryModal(filename, `WireGuard® profile ${filename} did not complete handshake within the timeout window.`, { retryFn: () => activateConfig(filename) });
        return false;
      } else {
        return true;
      }
    } catch (e) {
      state._connectingTargetLabel = '';
      state._connectingStatusLabel = '';
      document.getElementById('master-switch-ring')?.classList.remove('connecting');
      await refreshTelemetry({ force: true }).catch(() => {});
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(formatUserError(e, 'Failed to activate config'), 'error');
      if (!state.status.connected && !state.status.ovpn_active) {
        showConnectionRecoveryModal(filename, `Profile activation error for ${filename}: ${e.message}`, { retryFn: () => activateConfig(filename) });
      }
      return false;
    }
  } finally {
    state._activateBusy = false;
    state._connectingTargetLabel = '';
    state._connectingStatusLabel = '';
    const btnOuterDone = document.getElementById('master-switch-ring');
    if (btnOuterDone) btnOuterDone.classList.remove('connecting');
    updateTelemetryUI();
  }
}

// Toggle Kill Switch Action
export async function toggleKillSwitch() {
  if (state._ksBusy) return false;
  state._ksBusy = true;
  let progressShown = false;
  try {
    if (isAwayModeActive()) {
      if (!(await confirmAwayModeChange('Toggle Cabin Seal (Kill Switch)', 'Changing firewall leak-shield forwarding rules while remote may affect traffic if the VPN tunnel drops.'))) return false;
    }
    progressShown = true;
    showFlightProgressModal('Updating Cabin Seal (Kill Switch)...', 'Synchronizing router firewall forwarding rules — please wait...', 160);
    const res = await callRpc('toggleKillSwitch');
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && !CARD_POPUP_META?.[state.cardPopup.cardId]?.actionOnly) {
        recordPopupUndo('Revert Cabin Seal Kill Switch', () => callRpc('toggleKillSwitch'));
      }
      state.status.kill_switch = res.kill_switch;
      if (state.currentRoute === 'settings' || state.cardPopup?.cardId === 'settings-core') await fetchRouteData('settings', { silent: true });
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      progressShown = false;
      showToast(res.kill_switch ? 'Cabin Seal STRICT: leaks blocked.' : 'Cabin Seal OFF: traffic may use the WAN if the tunnel drops.', res.kill_switch ? 'success' : 'warning');
      return true;
    } else {
      updateTelemetryUI();
      hideFlightProgressModal();
      progressShown = false;
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not change Cabin Seal.', 'error');
      }
      return false;
    }
  } catch (e) {
    updateTelemetryUI();
    hideFlightProgressModal();
    progressShown = false;
    showToast(formatUserError(e, 'Failed to toggle Cabin Seal'), 'error');
    return false;
  } finally {
    if (progressShown) hideFlightProgressModal();
    state._ksBusy = false;
  }
}

// Add Domain or App Bypass (supports app names like tubi/plutotv, single OR multiple domains, or IPv4/CIDRs)
export async function addDomainBypass() {
  if (state._bypassBusy) return false;
  state._bypassBusy = true;
  try {
  const input = getActiveEl('new-domain-input');
  if (!input) return false;
  const raw = input.value.trim();
  if (!raw) {
    markInputInvalid(input, 'Enter an app name (e.g. tubi, plutotv), domain (netflix.com), or IP/CIDR (1.2.3.4/32).');
    return false;
  }
  const tokens = raw.split(/[\s,;]+/).map(t => t.trim()).filter(Boolean);
  const finalTargets = [];
  let discoveredApp = '';
  let learnedSaved = false;

  try {
    for (const tok of tokens) {
      const vDom = validateFieldValue('domain', tok, { required: true, label: 'Domain Bypass' });
      if (vDom.ok) {
        finalTargets.push(vDom.value);
        continue;
      }
      const vCidr = validateFieldValue('ipv4_or_cidr', tok, { required: true, label: 'Domain / IP Bypass' });
      if (vCidr.ok) {
        finalTargets.push(vCidr.value);
        continue;
      }
      if (/^[a-zA-Z0-9_+-]{2,32}$/.test(tok)) {
        const q = tok.toLowerCase();
        const disc = await callRpc('discoverAppDomains', { query: q });
        if (disc && disc.status === 'ok' && Array.isArray(disc.domains) && disc.domains.length > 0) {
          for (const dd of disc.domains) {
            const vd = validateFieldValue('domain', String(dd || ''), { required: true, label: 'Domain Bypass' });
            const vc = !vd.ok ? validateFieldValue('ipv4_or_cidr', String(dd || ''), { required: true, label: 'Domain / IP Bypass' }) : vd;
            if (vd.ok || vc.ok) finalTargets.push(vd.ok ? vd.value : vc.value);
          }
          discoveredApp = disc.app || q;
          if (disc.learned_saved) learnedSaved = true;
          continue;
        }
        markInputInvalid(input, disc?.message || `Could not resolve '${q}' as a domain, IPv4/CIDR, or known app (e.g. tubi, plutotv, netflix.com).`);
        return false;
      }
      markInputInvalid(input, 'Enter a valid domain (e.g. netflix.com), app name (e.g. tubi, plutotv), or IPv4/CIDR.');
      return false;
    }
    if (finalTargets.length === 0) {
      markInputInvalid(input, 'Enter a valid domain, app name, or IPv4/CIDR.');
      return false;
    }

    const res = await callRpc('addDomainBypass', { domain: finalTargets.join(' ') });
    if (!res || res.status !== 'ok') {
      if (res?.status !== 'busy') {
        markInputInvalid(input, res?.message || 'Invalid domain or CIDR format.');
      }
      return false;
    }
    const addedCount = Number(res.added_count ?? finalTargets.length);
    const addedList = (Array.isArray(res.domains) && res.domains.length)
      ? res.domains
      : (res.domain ? [res.domain] : finalTargets);

    const addedDom = addedList[0] || finalTargets[0];
    if (state.cardPopup?.active) {
      for (const d of addedList) {
        recordPopupUndo(`Remove domain bypass ${d}`, () => callRpc('removeDomainBypass', { domain: d }));
      }
    }
    if (discoveredApp) {
      if (learnedSaved) {
        showToast(`✨ Learned "${discoveredApp}" & saved to App Catalog (${addedCount} domain(s) bypassed)!`, 'success');
      } else {
        showToast(`🔎 Discovered "${discoveredApp}": ${addedCount} domain(s) added to WAN Bypass!`, 'success');
      }
    } else {
      showToast(addedList.length > 1 ? `Added ${addedCount} domain(s)/IP(s) to Domain Bypass!` : `Added "${addedDom}" to Domain Bypass!`, 'success');
    }
    input.value = '';
    if (state.domainTest?.result && addedList.includes(state.domainTest.result.base_domain || state.domainTest.result.domain)) {
      state.domainTest.result.already_bypassed = true;
    }
    await fetchRouteData('split-tunnel');
    return true;
  } catch (e) {
    showToast('Failed to add domain: ' + e.message, 'error');
    return false;
  }
  } finally {
    state._bypassBusy = false;
  }
}

// Discover App Domains (Local Curated + Self-Learning Community Catalog)
export async function discoverAppDomainsUI() {
  const input = getActiveEl('new-domain-input');
  const val = (input ? input.value : (state.appDiscovery?.query || '')).trim();
  if (!val) {
    markInputInvalid(input, 'Enter an app or service name first (e.g. tubi, plutotv, peacock, plex, steam)');
    return;
  }
  state.appDiscovery = { running: true, query: val, result: null };
  renderContentArea();
  try {
    const res = await callRpc('discoverAppDomains', { query: val });
    if (res && res.status === 'ok' && Array.isArray(res.domains) && res.domains.length > 0) {
      state.appDiscovery = { running: false, query: val, result: res };
      if (res.learned_saved) {
        showToast(`✨ Discovered ${res.domains.length} domain(s) for "${res.app || val}" & saved to your local App Catalog!`, 'success');
      }
    } else {
      state.appDiscovery = { running: false, query: val, error: res?.message || `No known domains found for "${val}".` };
    }
  } catch (e) {
    state.appDiscovery = { running: false, query: val, error: e.message };
  }
  renderContentArea();
}
window.discoverAppDomainsUI = discoverAppDomainsUI;

window.dismissAppDiscovery = function() {
  state.appDiscovery = null;
  renderContentArea();
};

window.bypassDiscoveredAppDomains = async function() {
  const doms = state.appDiscovery?.result?.domains;
  if (!Array.isArray(doms) || doms.length === 0) return;
  try {
    const cleanDoms = Array.from(new Set(doms.map(d => String(d || '').trim()).filter(Boolean)));
    if (cleanDoms.length === 0) return;
    let cnt = 0;
    let firstErr = '';
    for (let i = 0; i < cleanDoms.length; i += 25) {
      const chunk = cleanDoms.slice(i, i + 25);
      const res = await callRpc('addDomainBypass', { domain: chunk.join(',') });
      if (res && res.status === 'ok') {
        cnt += Number(res.added_count ?? 0);
      } else if (!firstErr) {
        firstErr = res?.message || `Could not bypass ${chunk[0]}`;
      }
    }
    if (cnt > 0 || !firstErr) {
      showToast(cnt > 0 ? `✓ Added ${cnt} discovered domain(s) for "${state.appDiscovery?.result?.app || 'app'}" to WAN Bypass!` : 'All discovered domains are already in your WAN Bypass list.', 'success');
      await fetchRouteData('split-tunnel');
    } else {
      showToast(firstErr || 'Could not bypass discovered domains', 'error');
    }
  } catch (e) {
    showToast('Failed to bypass discovered domains: ' + e.message, 'error');
  }
};

window.saveDiscoveredAsPreset = async function() {
  const r = state.appDiscovery?.result;
  if (!r || !Array.isArray(r.domains) || !r.domains.length) return;
  if (typeof window.openBypassTreePopup === 'function') {
    await window.openBypassTreePopup('streaming');
    const inp = getActiveEl('tree-discover-app-input');
    if (inp) {
      inp.value = String(r.app || r.query || '');
      if (typeof window.discoverAndAddTreeAppUI === 'function') {
        await window.discoverAndAddTreeAppUI();
      }
    }
    return;
  }
  setCardOpen('split-presets', true, false);
  renderContentArea();
};

// Test Domain (VPN vs. Direct WAN Diagnostic Advisor)
export async function testDomainBypass() {
  const input = getActiveEl('new-domain-input');
  const val = (input ? input.value : (state.domainTest?.query || '')).trim();
  if (!val) {
    markInputInvalid(input, 'Enter a domain or app name first (e.g. tubi, plutotv, googleapis.com, netflix.com)');
    return;
  }
  const v = validateFieldValue('domain', val, { required: true, label: 'Domain to Test' });
  let queryVal = v.ok ? v.value : '';
  if (!queryVal) {
    if (/^[a-zA-Z0-9_+-]{2,32}$/.test(val)) {
      queryVal = val.toLowerCase();
    } else {
      markInputInvalid(input, v.error);
      return;
    }
  }
  state.domainTest = { running: true, query: queryVal, result: null };
  renderContentArea();
  showFlightProgressModal(`Testing ${queryVal}...`, 'Probing DNS resolution & VPN vs. Direct WAN routing — please wait...', 0);
  try {
    const res = await callRpc('testDomainBypass', { domain: queryVal });
    if (res && res.status === 'ok') {
      state.domainTest = { running: false, query: queryVal, result: res };
    } else {
      state.domainTest = { running: false, query: queryVal, error: res?.message || 'Could not test domain' };
    }
  } catch (e) {
    state.domainTest = { running: false, query: queryVal, error: e.message };
  } finally {
    renderContentArea();
    hideFlightProgressModal();
  }
}

export async function bypassTestedDomain(domain) {
  if (!domain) return;
  try {
    const res = await callRpc('addDomainBypass', { domain });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo(`Remove domain bypass ${domain}`, () => callRpc('removeDomainBypass', { domain }));
      }
      showToast(`"${domain}" added to Domain Bypass (routed via Direct WAN)!`, 'success');
      if (state.domainTest?.result) state.domainTest.result.already_bypassed = true;
      await fetchRouteData('split-tunnel');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not bypass domain', 'error');
    }
  } catch (e) {
    showToast('Failed to bypass domain: ' + e.message, 'error');
  }
}
window.bypassTestedDomain = bypassTestedDomain;
window.openDomainChecker = function() {
  if (state.currentRoute !== 'split-tunnel') {
    openCardPopup('split-domains');
  }
  setTimeout(() => getActiveEl('new-domain-input')?.focus(), 150);
};

// Remove Domain Bypass
export async function removeDomainBypass(domain) {
  if (!domain || state._bypassBusy) return;
  const ok = await showCockpitConfirm(
    `Remove Direct WAN bypass rule for "${domain}"? Traffic to this domain will route back through the VPN tunnel.`,
    { title: '🔀 Remove Domain Bypass Rule', confirmText: 'Remove Rule', danger: true }
  );
  if (!ok) return;
  state._bypassBusy = true;
  try {
    const res = await callRpc('removeDomainBypass', { domain });
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return;
    }
    if (state.cardPopup?.active) {
      recordPopupUndo(`Restore domain bypass ${domain}`, () => callRpc('addDomainBypass', { domain }));
    }
    await fetchRouteData('split-tunnel');
  } catch (e) {
    showToast('Failed to remove domain: ' + e.message, 'error');
  } finally {
    state._bypassBusy = false;
  }
}

// Add 1-Click App & Domain(s) Preset
export async function addServicePreset(serviceKey) {
  if (!serviceKey) return;
  await runCockpitRpc('addServicePreset', { service: serviceKey }, {
    lockKey: `addServicePreset:${serviceKey}`,
    successMsg: (res) => {
      const added = Number(res.added || 0);
      const lbl = res.label || serviceKey;
      return added > 0 ? `${lbl}: Added ${added} domain(s) to WAN Bypass!` : `${lbl}: All preset domains are already in WAN Bypass.`;
    },
    errorMsg: `Could not apply preset ${serviceKey}`,
    errorPrefix: `Failed to add preset ${serviceKey}`,
    onSuccess: () => fetchRouteData('split-tunnel')
  });
}

window.resetServicePresetsUI = async function() {
  const ok = await showCockpitConfirm(
    `Restore the default App & Domain Bypass Tree Groups (Streaming, Free TV, Banking, AI & Cloud, Gaming)?\n\nAny custom groups or apps in ${COCKPIT_DEFAULTS.PATHS.BYPASS_TREE} will be reset to the built-in defaults.`,
    { title: '🔄 Reset Default App & Domain Bypass Tree', confirmText: 'Reset Defaults', danger: false }
  );
  if (!ok) return;
  try {
    const res = await callRpc('resetServicePresets');
    if (res && res.status === 'ok') {
      state.bypassTreeUI = null;
      showToast('✓ Restored default App & Domain Bypass Tree Groups.', 'success');
      await fetchRouteData('split-tunnel');
      if (state.cardPopup?.active && state.cardPopup.cardId === 'split-presets' && typeof window.renderCardPopupBody === 'function') {
        const bodyEl = document.getElementById('card-popup-body-container');
        if (bodyEl) bodyEl.innerHTML = window.renderCardPopupBody('split-presets');
      }
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not reset presets.', 'error');
    }
  } catch (e) {
    showToast('Failed to reset presets: ' + e.message, 'error');
  }
};

// Run a maintenance RPC, report the router's own message, then refresh the page data
export async function maintAction(method, args = {}) {
  state._maintActionBusy = state._maintActionBusy || {};
  if (state._maintActionBusy[method]) return;
  state._maintActionBusy[method] = true;
  try {
    if (method === 'restartNetwork') {
      if (isAwayModeActive()) {
        if (!(await confirmAwayModeChange('Restart Router Network Stack (/etc/init.d/network restart)', 'All LAN, Wi-Fi, Inbound Server, and Outbound VPN connections will drop for 5–10 seconds while networking restarts.'))) return;
      } else {
        const ok = await showCockpitConfirm(
          'Restart the router network stack (/etc/init.d/network restart)?\n\nAll LAN, Wi-Fi, Inbound Server, and Outbound VPN sessions will briefly drop for 5–10 seconds while interfaces come back up.',
          { title: '🔄 Restart Router Network Stack', confirmText: 'Restart Network', danger: true }
        );
        if (!ok) return;
      }
    } else if ((method === 'firewallRepair' || method === 'rebuildFirewall') && isAwayModeActive()) {
      if (!(await confirmAwayModeChange('Rebuild Firewall & Routing Rules', 'Reloading router firewall zones and PBR Table 100 may briefly pause active VPN or remote packets.'))) return;
    }
    const maintModalTitles = {
      setAutopilot: ['Updating Autopilot...', 'Applying Autopilot cron schedule & tunnel health policy — please wait...'],
      standbySwap: ['Swapping to Warm Standby Gate...', 'Performing instant failover swap & verifying handshake — please wait...'],
      standbyRefresh: ['Refreshing Warm Standby Gate...', 'Selecting optimal mode-aware standby peer — please wait...'],
      firewallRepair: ['Auditing & Repairing Firewall Zone...', 'Verifying VPN firewall rules & Cabin Seal protections — please wait...'],
      restartNetwork: ['Restarting Router Network Stack...', 'Reloading OpenWrt networking & VPN tunnel (~8–15s) — please wait...']
    };
    const [mTitle, mSub] = maintModalTitles[method] || ['Applying Maintenance Action...', 'Updating router state — please wait...'];
    const prevHost = state.status?.hostname || '';
    const prevEp = state.status?.endpoint || '';
    const prevPubkey = state.status?.pubkey || '';
    showFlightProgressModal(mTitle, mSub, 60);
    try {
      const res = await callRpc(method, args);
      if (res && res.status === 'busy') {
        return;
      }
      if (res && res.status === 'ok') {
        if (method === 'standbySwap' && (res.locked || res.swapping)) {
          await waitForRouterOperationComplete({ expectConnected: true, prevHost, prevEndpoint: prevEp, prevPubkey, minWaitMs: 600, maxWaitMs: 12000, idleUnlockPolls: 8 });
        }
        showToast(res.message || 'Done.', 'success');
      } else {
        showToast(res?.message || 'The router could not complete that action.', 'error');
      }
      if (method === 'restartNetwork') {
        await new Promise(r => setTimeout(r, 8000));
      }
      hideFlightProgressModal();
      await Promise.all([
        (state.currentRoute === 'maintenance' || state.cardPopup?.cardId === 'maint-autopilot' || state.cardPopup?.active)
          ? fetchRouteData('maintenance', { silent: true })
          : Promise.resolve(),
        refreshTelemetry({ force: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
    } catch (e) {
      showToast(`Action failed: ${e.message}`, 'error');
    } finally {
      hideFlightProgressModal();
    }
  } finally {
    state._maintActionBusy[method] = false;
  }
}

// Clear every device / network bypass rule (confirmed)
export async function clearBypasses(method, label) {
  if (!(await showCockpitConfirm(`Remove ALL ${label} bypass rules? Those ${label}s will go back through the VPN.`, { title: '🧹 Clear Bypass Rules', confirmText: 'Clear All', danger: true }))) return;
  try {
    const res = await callRpc(method);
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return;
    }
    showToast(`Removed ${res?.removed ?? 0} ${label} bypass rule(s).`, 'success');
  } catch (e) {
    showToast(`Could not clear ${label} rules: ${e.message}`, 'error');
  }
  fetchRouteData('split-tunnel');
}

// Toggle Interface / SSID Bypass
export async function toggleInterfaceBypass(iface, dev, currentBypassed) {
  if (!dev) return;
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange(`${currentBypassed ? 'Remove' : 'Add'} Interface Bypass for ${iface} (${dev})`, 'Changing network interface bypass rules updates Policy-Based Routing (Table 100) and firewall marks.'))) return;
  }
  try {
    let res;
    if (currentBypassed) {
      res = await callRpc('removeInterfaceBypass', { device: dev });
    } else {
      res = await callRpc('addInterfaceBypass', { interface: iface, device: dev });
    }
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return;
    }
    fetchRouteData('split-tunnel');
  } catch (e) {
    showToast(`Failed to update bypass for interface ${iface}: ` + e.message, 'error');
  }
}

// Toggle Double-Hop (remote clients exit via VPN only)
export async function toggleDoubleHop() {
  const prev = !!state.server.double_hop;
  const next = !prev;
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange(`${next ? 'Enable' : 'Disable'} Inbound Server Double-Hop`, 'Changing Double-Hop alters how remote Inbound Server peers route traffic through the outbound VPN tunnel.'))) return;
  }
  try {
    const res = await callRpc('setDoubleHop', { enabled: next });
    if (res && res.status === 'busy') return;
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Double-Hop mode', () => callRpc('setDoubleHop', { enabled: prev }));
      }
      showToast(`Double-Hop ${next ? 'enabled: remote clients now exit through the VPN tunnel only' : 'disabled: remote clients exit directly via WAN'}`, 'success');
    } else {
      showToast(res?.message || 'Failed to change Double-Hop mode', 'error');
    }
    await fetchRouteData('server-mode');
  } catch (e) {
    showToast('Failed to change Double-Hop mode: ' + e.message, 'error');
  }
}

// Reset RAM-only usage counters
export async function resetUsageCounters() {
  const ramOnly = state.usage?.ram_only !== false;
  const confirmMsg = ramOnly
    ? 'Reset all bandwidth usage counters? (RAM-only data)'
    : 'Reset all bandwidth usage counters? (Clears persisted flash and RAM usage history)';
  if (!(await showCockpitConfirm(confirmMsg, { title: '🔄 Reset Usage Counters', confirmText: 'Reset' }))) return;
  try {
    const res = await callRpc('resetUsage');
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return;
    }
    showToast('Usage counters reset.', 'info');
    await fetchRouteData('diagnostics', { silent: true });
    if (state.cardPopup?.active) {
      renderContentArea();
    }
  } catch (e) {
    showToast('Failed to reset usage counters: ' + e.message, 'error');
  }
}

// Toggle Port Forward Engine
export async function togglePortForward() {
  const prev = !!state.portForward.enabled;
  const next = !prev;
  try {
    const res = await callRpc('setPortForward', { enabled: next });
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return;
    }
    if (state.cardPopup?.active) {
      recordPopupUndo('Revert Port Forwarding toggle', () => callRpc('setPortForward', { enabled: prev }));
    }
    showToast(`Port Forwarding ${next ? 'enabled' : 'disabled'}`, 'info');
    setTimeout(() => fetchRouteData('settings'), 1200);
  } catch (e) {
    showToast('Failed to toggle port forwarding: ' + e.message, 'error');
  }
}

// Save Port Forward Target Device (with strict IPv4 + Port field validation)
export async function savePortForwardTarget() {
  const ipInput = getActiveEl('pf-target-ip');
  const portInput = getActiveEl('pf-target-port');
  const ip = ipInput?.value.trim() || '';
  const port = portInput?.value.trim() || '';

  if (ip) {
    const vIp = validateFieldValue('ipv4', ip, { required: false, label: 'Target LAN Device IP' });
    if (!vIp.ok) {
      markInputInvalid(ipInput, vIp.error);
      return false;
    }
  }
  if (port) {
    const vPort = validateFieldValue('port', port, { required: false, label: 'Target LAN Port' });
    if (!vPort.ok) {
      markInputInvalid(portInput, vPort.error);
      return false;
    }
  }

  const prevIp = state.portForward?.target_ip || '';
  const prevPort = state.portForward?.target_port || '';

  try {
    const res = await callRpc('setPortForwardTarget', { target_ip: ip, target_port: port });
    if (!res || res.status === 'busy') return false;
    if (res.status === 'error') {
      showToast(res.message || 'Operation failed', 'error');
      return false;
    }
    if (state.cardPopup?.active && (prevIp !== ip || prevPort !== port)) {
      recordPopupUndo('Revert Port Forward Target', () => callRpc('setPortForwardTarget', { target_ip: prevIp, target_port: prevPort }));
    }
    showToast('Port forward target device saved successfully!', 'success');
    await fetchRouteData('settings');
    return true;
  } catch (e) {
    showToast('Failed to save port forward target: ' + e.message, 'error');
    return false;
  }
}

// Multi-File Drag-and-Drop Handler (.conf and .ovpn) with Overwrite Check & Validation Fix-in-Place (D-05)
export async function handleFilesUpload(files) {
  if (!files || !files.length) return;
  const fileList = Array.from(files);
  const statusElem = document.getElementById('upload-status-queue');
  if (statusElem) statusElem.innerHTML = `<div style="color: var(--accent-cyan); font-weight:600;">Validating &amp; importing ${fileList.length} profile(s)...</div>`;

  const existingWg = new Set((Array.isArray(state.configs) ? state.configs : []).map(c => String(c.filename || '').toLowerCase()));
  const existingOv = new Set((Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : []).map(p => String(p.filename || '').toLowerCase()));

  let wgCount = 0;
  let ovpnCount = 0;
  let amneziaNeedsInstall = false;
  let ovpnNeedsInstall = false;
  const failedFiles = [];
  const MAX_PROFILE_BYTES = 512 * 1024;
  let idx = 0;

  for (let file of fileList) {
    idx++;
    const fname = String(file.name || '').trim();
    if (!fname.endsWith('.conf') && !fname.endsWith('.ovpn')) {
      failedFiles.push({ filename: fname || '(unnamed)', error: 'Unsupported file type (expected .conf or .ovpn)', isOvpn: false, content: '' });
      continue;
    }
    const isOv = fname.endsWith('.ovpn');
    if (/[;`$|&<>\\]/.test(fname) || fname.includes('..')) {
      failedFiles.push({ filename: fname, error: 'Filename contains disallowed characters', isOvpn: isOv, content: '' });
      continue;
    }
    if (file.size === 0) {
      failedFiles.push({ filename: fname, error: 'File is empty (0 bytes)', isOvpn: isOv, content: '' });
      continue;
    }
    if (file.size > MAX_PROFILE_BYTES) {
      failedFiles.push({ filename: fname, error: `File exceeds 512 KB limit (${Math.round(file.size / 1024)} KB)`, isOvpn: isOv, content: '' });
      continue;
    }
    const existsAlready = isOv ? existingOv.has(fname.toLowerCase()) : existingWg.has(fname.toLowerCase());
    if (existsAlready) {
      const okOverwrite = await showCockpitConfirm(
        `A profile named "${fname}" already exists on the router.\n\nWould you like to overwrite "${fname}" and encrypt its updated keys in the Hardware Vault?`,
        { title: '🔄 Overwrite Existing Profile?', confirmText: 'Overwrite & Update Vault', cancelText: 'Skip File' }
      );
      if (!okOverwrite) continue;
    }
    showFlightProgressModal(`Importing ${idx}/${fileList.length}: ${fname}...`, 'Validating keys & encrypting in Hardware Vault — please wait...', 0);
    try {
      const rawContent = await file.text();
      if (/\x00/.test(rawContent)) {
        failedFiles.push({ filename: fname, error: 'Binary or corrupted file detected (expected plain text config)', isOvpn: isOv, content: '' });
        continue;
      }
      const content = isOv ? rawContent.replace(/[\u200B-\u200D\uFEFF]/g, '').replace(/\u00A0/g, ' ').trim() : stripInvisibleChars(rawContent);
      if (isOv) {
        const res = await callRpc('importOvpnProfile', {
          filename: fname,
          content: content,
          provider: state.status.provider || 'custom'
        });
        if (res && res.status === 'busy') {
          failedFiles.push({ filename: fname, content: '', error: res.message || 'Router busy — try again in a moment.', isOvpn: true });
          continue;
        }
        if (res && res.status === 'error') {
          failedFiles.push({ filename: fname, content, error: res.message || 'Invalid OpenVPN configuration', field: res.field || 'remote', isOvpn: true });
          continue;
        }
        if (res && res.ovpn_installed === false) ovpnNeedsInstall = true;
        ovpnCount++;
      } else {
        const res = await callRpc('importConfig', { filename: fname, content: content, provider: 'custom' });
        if (res && res.status === 'busy') {
          failedFiles.push({ filename: fname, content: '', error: res.message || 'Router busy — try again in a moment.', isOvpn: false });
          continue;
        }
        if (res && res.status === 'error') {
          failedFiles.push({ filename: fname, content, error: res.message || 'Key validation failed', field: res.field || 'PrivateKey', isOvpn: false });
          continue;
        }
        if (res && res.amnezia_detected && !res.amnezia_installed) amneziaNeedsInstall = true;
        wgCount++;
      }
    } catch (e) {
      console.error('Failed to import ' + fname, e);
      failedFiles.push({ filename: fname, error: e?.message || 'Upload failed', isOvpn: isOv, content: '' });
    }
  }

  if (ovpnCount > 0 && wgCount === 0 && (state.configsTab || 'wireguard') === 'wireguard') {
    state.configsTab = 'openvpn';
  } else if (ovpnCount > 0 && wgCount > 0 && (state.configsTab || 'wireguard') !== 'all') {
    state.configsTab = 'all';
  }
  await Promise.all([
    fetchRouteData('configs', { silent: true }),
    refreshTelemetry({ force: true })
  ]);
  updateTelemetryUI();
  renderContentArea();
  hideFlightProgressModal();

  const singleFailure = (fileList.length === 1 && failedFiles.length === 1) ? failedFiles[0] : null;

  if (!singleFailure && amneziaNeedsInstall) {
    const installAwg = await showCockpitConfirm(
      'This WireGuard® .conf file contains AmneziaWG anti-DPI obfuscation parameters (Jc, Jmin, Jmax, S1, S2, H1–H4), which disguise WireGuard handshakes against national firewall Deep Packet Inspection.\n\n' +
      '• Install AmneziaWG Now (Recommended for Restricted Networks): Installs amneziawg-tools / kmod-amneziawg so your router uses full anti-DPI packet obfuscation.\n' +
      '• Skip & Use Standard WireGuard®: Keeps your original .conf file 100% intact on disk and automatically strips the extra fields only in temporary RAM (/tmp) when connecting.',
      { title: '🛡️ AmneziaWG Anti-DPI Profile Detected', confirmText: '📦 Install AmneziaWG Engine Now', cancelText: 'Use Standard WireGuard®' }
    );
    if (installAwg && window.installAmneziaWgUI) {
      await window.installAmneziaWgUI();
    }
  } else if (!singleFailure && ovpnNeedsInstall && fileList.length <= 3) {
    const installOv = await showCockpitConfirm(
      'Your .ovpn profile was imported and encrypted in the Hardware Vault, but the client engine for OpenVPN® (openvpn-openssl) is not yet installed on this router.\n\nWould you like to install OpenVPN® now so you can connect with this profile?',
      { title: '📦 Install OpenVPN® Engine?', confirmText: '📦 Install OpenVPN® Now', cancelText: 'Later' }
    );
    if (installOv && window.manageOvpnPkg) {
      await window.manageOvpnPkg('install');
    }
  }

  const liveStatusElem = document.getElementById('upload-status-queue');
  if (singleFailure && singleFailure.content) {
    if (liveStatusElem) {
      liveStatusElem.innerHTML = `<div style="color: var(--status-coral); font-weight:700;">⚠️ Validation issue in ${escapeHtml(singleFailure.filename)}: ${escapeHtml(singleFailure.error)} — opened in editor below so you can fix &amp; save.</div>`;
    }
    showToast(`⚠️ Validation failed for ${singleFailure.filename}. Please fix the highlighted issue in the editor.`, 'error');
    const secrets = extractSecretsFromRawConf(singleFailure.content, singleFailure.isOvpn);
    state.viewConfigModal = {
      filename: singleFailure.filename,
      newFilename: null,
      keepOld: true,
      path: singleFailure.isOvpn ? `/etc/wgopilot/ovpn_config/${singleFailure.filename}` : `/etc/wgopilot/wg_config/custom/outbound_vpn/${singleFailure.filename}`,
      content: singleFailure.content,
      initialContent: '',
      dirty: true,
      keysRevealed: true,
      draftSecrets: secrets,
      validationError: singleFailure.error,
      validationField: singleFailure.field,
      conflictMessage: null,
      mtime: 0
    };
    renderContentArea();
    return;
  }

  const totalCount = wgCount + ovpnCount;
  if (failedFiles.length > 0) {
    const failRows = failedFiles.slice(0, 25).map(f =>
      `<div style="font-size: 11.5px; color: var(--status-coral); padding: 2px 0;">• <code>${escapeHtml(f.filename)}</code>: ${escapeHtml(f.error)}</div>`
    ).join('');
    const extraNote = failedFiles.length > 25 ? `<div style="font-size: 11px; color: var(--text-dim);">…and ${failedFiles.length - 25} more skipped file(s).</div>` : '';
    if (liveStatusElem) {
      liveStatusElem.innerHTML = `
        <div style="padding: 10px 12px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.08); border: 1px solid rgba(239, 68, 68, 0.35); margin-top: 8px;">
          <div style="font-weight: 700; color: var(--text-main); margin-bottom: 6px;">
            ${totalCount > 0 ? `✅ Imported ${totalCount} profile(s) (${wgCount} .conf, ${ovpnCount} .ovpn) • ` : ''}⚠️ Skipped ${failedFiles.length} invalid file(s):
          </div>
          <div style="max-height: 160px; overflow-y: auto;">${failRows}${extraNote}</div>
        </div>
      `;
    }
    showToast(
      totalCount > 0
        ? `Imported ${totalCount} profile(s) (${wgCount} .conf, ${ovpnCount} .ovpn); skipped ${failedFiles.length} invalid file(s).`
        : `Skipped ${failedFiles.length} invalid profile file(s) — see details below.`,
      totalCount > 0 ? 'warning' : 'error'
    );
  } else if (totalCount > 0) {
    if (liveStatusElem) {
      liveStatusElem.innerHTML = `<div style="color: var(--status-emerald); font-weight:600;">✓ Validated &amp; encrypted ${totalCount} profile(s) in Hardware Vault (${wgCount} .conf, ${ovpnCount} .ovpn)!</div>`;
    }
    showToast(`Successfully imported & protected ${totalCount} profile(s) in Hardware Vault!`, 'success');
  } else if (liveStatusElem) {
    liveStatusElem.innerHTML = '';
  }
}


// ---------------------------------------------------------------------------
// SYS-05: Graceful Package-Install Timeout Recovery Helper
// ---------------------------------------------------------------------------
async function recoverPackageInstallTimeout(verifyFn) {
  showFlightProgressModal('Verifying package installation...', 'Package manager is completing on router — checking status...', 0);
  for (let i = 0; i < 6; i++) {
    await new Promise(r => setTimeout(r, 4000));
    try {
      const [settingsRes, statusRes] = await Promise.all([
        callRpc('getSettings', {}).catch(() => null),
        callRpc('getStatus', {}).catch(() => null)
      ]);
      if (verifyFn) {
        const verified = await verifyFn(settingsRes, statusRes);
        if (verified) return true;
      } else if (settingsRes?.status === 'ok' || statusRes?.status === 'ok') {
        return true;
      }
    } catch (_) {}
  }
  return false;
}

// ---------------------------------------------------------------------------
// On-Demand OpenVPN® Engine & Stealth TCP :443 Handlers
// ---------------------------------------------------------------------------
export async function manageOvpnPkg(action) {
  let purgeData = false;
  if (action === 'remove') {
    const ovpnServerActive = Boolean(state.server?.ovpn_server_active || state.status?.ovpn_server_active);
    const serverWarn = ovpnServerActive
      ? '\n\n⚠️ Notice: Your Inbound travel server for OpenVPN® is currently active and will be stopped.'
      : '';
    const confirmed = await showCockpitConfirm(
      `Remove openvpn-openssl from the router to free ~450 KB of flash storage?${serverWarn}\n\nYour saved .ovpn profiles and OpenVPN® Vault credentials are preserved by default.`,
      { title: '🗑️ Uninstall OpenVPN® Engine', confirmText: 'Continue Uninstall', cancelText: 'Cancel', danger: true }
    );
    if (!confirmed) return;
    purgeData = await showCockpitConfirm(
      'Also delete saved .ovpn profiles and OpenVPN® Vault credentials? (Tip: Export any .ovpn files from Tunnel Configs first if you want a local copy.)',
      { title: '🧹 Optional Data Cleanup', confirmText: 'Delete Profiles & Creds', cancelText: 'Keep Saved Data', danger: true }
    );
  }
  state.ovpn.loading = true;
  renderContentArea();
  showToast(
    action === 'install'
      ? '📦 Installing openvpn-openssl & kmod-tun (~450 KB)...'
      : (purgeData ? '🗑️ Removing openvpn-openssl & saved .ovpn data...' : '🗑️ Removing openvpn-openssl package (profiles & Vault preserved)...'),
    'info'
  );
  showFlightProgressModal(action === 'install' ? 'Installing OpenVPN® Engine...' : 'Removing OpenVPN® Engine...', 'Running router package manager (apk/opkg) — please wait...', 0);
  try {
    const pkgPayload = action === 'remove'
      ? { action: 'remove', purge_data: purgeData ? '1' : '0' }
      : { action };
    let res = await callAsyncRpc('manageOvpnPackage', pkgPayload).catch(e => ({ error: e }));
    const isTimeout = res?.error?.message?.includes('timeout') || res?.error?.message?.includes('Gateway') || (!res || res.error);
    if (isTimeout && action === 'install') {
      const ok = await recoverPackageInstallTimeout(async () => {
        const ov = await callRpc('getOvpnStatus').catch(() => null);
        return Boolean(ov?.installed);
      });
      if (ok) {
        res = { status: 'ok', message: 'OpenVPN engine installed successfully!' };
      }
    }
    if (res && res.status === 'ok') {
      showToast(res.message || `OpenVPN package ${action} complete!`, 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || res?.error?.message || `OpenVPN package ${action} failed.`, 'error');
    }
  } catch (e) {
    showToast(`OpenVPN package ${action} error: ` + e.message, 'error');
  } finally {
    const ovRes = await callRpc('getOvpnStatus').catch(() => null);
    if (ovRes && ovRes.status === 'ok') {
      state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
    } else {
      state.ovpn.loading = false;
    }
    await refreshTelemetry({ force: true });
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.manageOvpnPkg = manageOvpnPkg;

export async function setTunnelProtocolMode(protocol, stealthFallback) {
  const curProto = state.ovpn.protocol || state.status.tunnel_protocol || 'wireguard';
  const nextProto = protocol || curProto;
  const nextFallback = stealthFallback !== undefined ? !!stealthFallback : !!(state.ovpn.stealth_fallback || state.status.ovpn_stealth_fallback);
  if (isAwayModeActive() && nextProto !== curProto) {
    if (!(await confirmAwayModeChange(`Switch Tunnel Protocol to ${nextProto}`, 'Changing the active VPN tunnel protocol between WireGuard and OpenVPN will reconfigure the tunnel.'))) {
      renderContentArea();
      return;
    }
  }
  showFlightProgressModal('Updating Tunnel Protocol...', `Configuring ${nextProto} protocol policy on router — please wait...`, 120);
  try {
    const res = await callRpc('setTunnelProtocol', { protocol: nextProto, stealth_fallback: nextFallback ? '1' : '0' });
    if (res && res.status === 'ok') {
      state.ovpn.protocol = res.protocol || nextProto;
      state.ovpn.stealth_fallback = !!res.stealth_fallback;
      state.status.tunnel_protocol = state.ovpn.protocol;
      state.status.ovpn_stealth_fallback = state.ovpn.stealth_fallback;
      const wasOvpnToWg = Boolean(String(curProto).startsWith('openvpn') && (nextProto === 'wireguard' || nextProto === 'wg' || nextProto === 'amneziawg' || nextProto === 'awg'));
      const wasConnected = Boolean(state.status?.connected || state.status?.ovpn_active || state.ovpn?.active);
      const switchingToWg = (res.protocol || nextProto) === 'wireguard' || nextProto === 'wg' || nextProto === 'amneziawg' || nextProto === 'awg';
      const shouldExpectConn = Boolean(res.reconnecting || (wasOvpnToWg && wasConnected && switchingToWg));
      if (res.reconnecting || res.activating || (wasConnected && nextProto !== curProto)) {
        if (shouldExpectConn) {
          showFlightProgressModal(
            'Reconnecting Tunnel for WireGuard®...',
            'Switching back from OpenVPN® to WireGuard® & verifying live handshake — please wait...',
            0
          );
        }
        await waitForRouterOperationComplete({
          expectConnected: shouldExpectConn ? true : undefined,
          minWaitMs: 600,
          maxWaitMs: shouldExpectConn ? 20000 : 15000,
          idleUnlockPolls: shouldExpectConn ? 6 : 8,
          busySubtext: shouldExpectConn ? 'Switching back to WireGuard® & verifying live handshake — please wait...' : undefined
        });
      }
      if (state.currentRoute === 'configs' || state.cardPopup?.cardId === 'ovpn-engine') {
        const ovRes = await callRpc('getOvpnStatus').catch(() => null);
        if (ovRes && ovRes.status === 'ok') state.ovpn = { ...state.ovpn, ...ovRes };
      }
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderContentArea();
      const protoLabel = state.ovpn.protocol === 'wireguard' ? 'WireGuard®' : (state.ovpn.protocol || nextProto);
      if (shouldExpectConn && (!state.status?.connected || (switchingToWg && state.status?.ovpn_active))) {
        showToast(`Protocol saved as ${protoLabel}, but the tunnel has not confirmed connected yet — check live tunnel status.`, 'warning');
      } else {
        showToast(res.message || `Tunnel protocol updated to ${protoLabel}.`, 'success');
      }
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not update tunnel protocol.', 'error');
    }
  } catch (e) {
    showToast('Failed to update tunnel protocol: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.setTunnelProtocolMode = setTunnelProtocolMode;

export async function saveOvpnVaultCreds() {
  const userEl = getActiveEl('ovpn-vault-user');
  const passEl = getActiveEl('ovpn-vault-pass');
  const username = userEl?.value.trim() || '';
  const password = passEl?.value.trim() || '';
  if (!username || !password) {
    showToast('Enter both your OpenVPN® Service Username and Service Password.', 'warning');
    return false;
  }
  const prov = state.status.provider || 'custom';
  showFlightProgressModal('Encrypting OpenVPN® Credentials...', 'Sealing service username & password in AES-256 Hardware Vault — please wait...', 0);
  try {
    const res = await callRpc('saveOvpnCredentials', { provider: prov, username, password });
    if (res && res.status === 'ok') {
      if (userEl) userEl.value = '';
      if (passEl) passEl.value = '';
      state.ovpn.has_credentials = true;
      showToast(res.message || 'OpenVPN® credentials encrypted in Hardware Vault (AES-256-CBC)!', 'success');
      renderContentArea();
      return true;
    } else {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Failed to save OpenVPN® credentials.', 'error');
      }
      return false;
    }
  } catch (e) {
    showToast('Error saving OpenVPN® credentials: ' + e.message, 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.saveOvpnVaultCreds = saveOvpnVaultCreds;

export async function deleteOvpnVaultCreds() {
  if (!(await showCockpitConfirm('Remove stored OpenVPN® service credentials from the Hardware Vault?', { title: '🗑️ Clear OpenVPN® Credentials', confirmText: 'Remove', danger: true }))) return;
  const prov = state.status.provider || 'custom';
  try {
    const res = await callRpc('deleteOvpnCredentials', { provider: prov });
    if (res && res.status === 'ok') {
      state.ovpn.has_credentials = false;
      showToast(res.message || 'OpenVPN® credentials removed from Hardware Vault.', 'info');
      renderContentArea();
    }
  } catch (e) {
    showToast('Failed to delete OpenVPN® credentials: ' + e.message, 'error');
  }
}
window.deleteOvpnVaultCreds = deleteOvpnVaultCreds;

export async function activateOvpn(filename, protocol = 'openvpn_udp') {
  const modeLabel = protocol === 'openvpn_tcp' ? 'Stealth TCP :443' : 'OpenVPN® UDP';
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange(`Launch VPN Tunnel for OpenVPN® (${filename} • ${modeLabel})`, 'Launching a tunnel for OpenVPN® will replace the current active outbound VPN session.'))) return false;
  } else {
    if (!(await showCockpitConfirm(`Launch tunnel for OpenVPN® using ${filename} (${modeLabel})?`, { title: '🛡️ Launch VPN Tunnel (OpenVPN®)', confirmText: 'Launch' }))) return false;
  }

  showToast(`🚀 Launching OpenVPN® (${modeLabel}): ${filename}...`, 'info');
  showFlightProgressModal(`Launching OpenVPN® (${modeLabel})...`, `Connecting ${filename} & verifying Cabin Seal — please wait...`, 0);
  try {
    const res = await callRpc('activateOvpnProfile', { filename, protocol });
    if (res && res.status === 'ok') {
      if (res.activating) {
        let finalOvRes = null;
        let failedMsg = '';
        const ovStartTs = Date.now();
        while ((Date.now() - ovStartTs) < 18000) {
          await new Promise(r => setTimeout(r, 400));
          const ovPoll = await callRpc('getOvpnStatus').catch(() => null);
          if (ovPoll && ovPoll.status === 'ok') {
            finalOvRes = ovPoll;
            state.ovpn = { ...state.ovpn, ...ovPoll };
            if (ovPoll.active) break;
            if (!ovPoll.activating && ovPoll.last_up_status === 'error') {
              failedMsg = ovPoll.last_up_message || 'OpenVPN® handshake did not complete.';
              break;
            }
          }
        }
        await refreshTelemetry({ force: true });
        updateTelemetryUI();
        renderContentArea();
        if (failedMsg) {
          showToast(failedMsg, 'error');
          showConnectionRecoveryModal(filename, failedMsg, { retryFn: () => activateOvpn(filename, protocol) });
          return false;
        } else if (finalOvRes?.active) {
          const tunIp = finalOvRes?.internal_ip || finalOvRes?.local_ip || '';
          showToast(`OpenVPN® connected via ${finalOvRes.active_profile || filename} (${modeLabel})${tunIp ? ' — Tunnel IP ' + tunIp : ''}!`, 'success');
          return true;
        } else {
          showToast('OpenVPN® handshake timed out — verify Vault credentials and .ovpn endpoint.', 'warning');
          showConnectionRecoveryModal(filename, 'OpenVPN® handshake timed out — verify Vault credentials and .ovpn endpoint.', { retryFn: () => activateOvpn(filename, protocol) });
          return false;
        }
      } else {
        const ovRes = await callRpc('getOvpnStatus').catch(() => null);
        if (ovRes && ovRes.status === 'ok') state.ovpn = { ...state.ovpn, ...ovRes };
        await refreshTelemetry({ force: true });
        updateTelemetryUI();
        renderContentArea();
        showToast(res.message || `OpenVPN® connected via ${filename} (${modeLabel})!`, 'success');
        return true;
      }
    } else {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Connection for OpenVPN® failed.', 'error');
        if (res?.message && /vault|credential|password|user/i.test(res.message)) {
          showConnectionRecoveryModal(filename, res.message, { retryFn: () => activateOvpn(filename, protocol) });
        }
      }
      return false;
    }
  } catch (e) {
    showToast('OpenVPN® launch error: ' + e.message, 'error');
    showConnectionRecoveryModal(filename, `OpenVPN® launch error: ${e.message}`, { retryFn: () => activateOvpn(filename, protocol) });
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.activateOvpn = activateOvpn;

export async function stopOvpnTunnel() {
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange('Stop Active VPN Tunnel (OpenVPN®)', 'Stopping the tunnel for OpenVPN® will close the encrypted outbound interface.'))) return;
  } else if (state.status.kill_switch || state.status.kill_switch_configured) {
    const ksOk = await showCockpitConfirm(
      'Stop the tunnel for OpenVPN® while Cabin Seal (Kill Switch) is set to STRICT?\n\n' +
      'Because Cabin Seal is active to prevent IP leaks, normal LAN-to-WAN internet access will remain blocked while the tunnel is down unless you reconnect or switch Cabin Seal to OPEN.',
      { title: '🔒 Cabin Seal (Kill Switch) Active — Confirm Stop', confirmText: 'Stop Tunnel', danger: true }
    );
    if (!ksOk) return;
  }
  showFlightProgressModal('Stopping Active VPN Tunnel (OpenVPN®)...', 'Closing encrypted tunnel interface & updating Cabin Seal firewall rules — please wait...', 0);
  try {
    const res = await callRpc('activateOvpnProfile', { profile: '', action: 'down' });
    if (!res || res.status === 'error' || res.status === 'busy') {
      if (!res || res.status !== 'busy') {
        showToast(res?.message || 'Failed to stop tunnel for OpenVPN®.', 'error');
      }
      return;
    }
    await waitForRouterOperationComplete({ expectConnected: false, minWaitMs: 800, maxWaitMs: 12000 });
    const ovRes = await callRpc('getOvpnStatus').catch(() => null);
    if (ovRes && ovRes.status === 'ok') state.ovpn = { ...state.ovpn, ...ovRes };
    await refreshTelemetry({ force: true });
    updateTelemetryUI();
    renderContentArea();
    showToast(res.message || 'Stopped active tunnel for OpenVPN®.', 'info');
  } catch (e) {
    showToast('Failed to stop tunnel: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.stopOvpnTunnel = stopOvpnTunnel;

export async function deleteOvpn(filename) {
  if (!(await showCockpitConfirm(`Delete OpenVPN® profile ${filename}?`, { title: '🗑️ Delete .ovpn Profile', confirmText: 'Delete', danger: true }))) return;
  try {
    const res = await callRpc('deleteOvpnProfile', { filename });
    if (res && res.status === 'ok') {
      showToast(`Deleted ${filename}.`, 'info');
      fetchRouteData('configs');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not delete profile.', 'error');
    }
  } catch (e) {
    showToast('Delete error: ' + e.message, 'error');
  }
}
window.deleteOvpn = deleteOvpn;

function _getStagedToggleVal(key, liveVal) {
  const t = state._stagedToggles;
  if (t && Object.prototype.hasOwnProperty.call(t, key) && t[key] !== undefined) {
    return String(t[key]);
  }
  return String(liveVal);
}

function _getStagedToggleMeta(key, val) {
  const isOn = val === '1';
  const cpuCores = Number(state.status?.cpu_cores || state.settings?.cpu_cores || state.settings?.advanced?.cpu_cores || 1);
  const isMultiCore = cpuCores >= 2;
  const curMtu = Number(state.settings?.mtu || state.status?.mtu || COCKPIT_DEFAULTS.MTU);
  const curMss = curMtu - COCKPIT_DEFAULTS.TCP_IP_OVERHEAD;
  const map = {
    ROUTE_ALLOWED_IPS: {
      text: isOn ? '🟢 ENABLED (Default)' : '🟡 DISABLED (Manual Routes)',
      color: isOn ? 'var(--status-emerald)' : 'var(--status-amber)',
      cls: isOn ? 'btn-state-recommended' : 'btn-state-custom'
    },
    WG_NOHOSTROUTE: {
      text: isOn ? '🟡 SUPPRESSED (nohostroute=1)' : '🟢 STANDARD HOST ROUTE (Default)',
      color: isOn ? 'var(--status-amber)' : 'var(--status-emerald)',
      cls: isOn ? 'btn-state-custom' : 'btn-state-recommended'
    },
    DNS_HIJACK: {
      text: isOn ? '🟢 ENFORCED (Intercepting Port 53)' : '⚪ OFF (Standard DNS)',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    },
    BLOCK_DOT_DOH: {
      text: isOn ? '🟢 SHIELD ACTIVE (Port 853 + Canary)' : '⚪ OFF',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    },
    BLOCK_QUIC: {
      text: isOn ? '🟢 BLOCKED (Forcing TCP/TLS 443)' : '⚪ OFF (UDP 443 Allowed)',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    },
    MTU_FIX: {
      text: isOn ? '🟢 ENABLED (Clamped)' : '🔴 DISABLED',
      netText: isOn ? `🟢 MSS Clamped (${curMss}B)` : '⚪ MSS Unclamped',
      color: isOn ? 'var(--status-emerald)' : 'var(--status-coral)',
      netColor: isOn ? 'var(--status-emerald)' : 'var(--status-amber)',
      cls: isOn ? 'btn-state-recommended' : 'btn-state-custom'
    },
    DOH_BOOTSTRAP: {
      text: isOn ? '🟢 DoH BOOTSTRAP ON (Encrypted HTTPS)' : '⚪ AUTO FALLBACK (Standard DNS → DoH)',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    },
    ENDPOINT_WATCHDOG: {
      text: isOn ? '🟢 ENABLED (Default)' : '⚪ OFF',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: isOn ? 'btn-state-recommended' : 'btn-state-custom'
    },
    PACKET_STEERING: {
      text: isOn ? `🟢 ENABLED (${cpuCores} Core${cpuCores === 1 ? '' : 's'} • Mask ${state.settings?.advanced?.rps_mask || 'Active'})` : '⚪ DISABLED',
      color: isOn ? 'var(--status-emerald)' : (isMultiCore ? 'var(--status-amber)' : 'var(--text-dim)'),
      cls: isMultiCore ? (isOn ? 'btn-state-recommended' : 'btn-state-custom') : ''
    },
    SYSLOG_MIRROR: {
      text: isOn ? '🟢 ENABLED (Default)' : '⚪ OFF',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: isOn ? 'btn-state-recommended' : 'btn-state-custom'
    },
    STEALTH_MODE: {
      text: isOn ? '🟢 STEALTH MODE ACTIVE (Click to Disable)' : '🕵️ Enable 1-Click Stealth Preset',
      color: isOn ? 'var(--status-emerald)' : 'var(--accent-cyan)',
      cls: ''
    },
    DISCREET_MODE: {
      text: isOn ? '🟢 DISCREET MODE ON (Neutral Branding)' : '⚪ OFF (Standard WGOPilot™ Branding)',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    },
    COVER_AUDIT_LOG: {
      text: isOn ? '🟢 LOGGING ON (While in Cover Mode)' : '⚪ OFF',
      color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)',
      cls: ''
    }
  };
  return map[key] || { text: isOn ? '🟢 ON' : '⚪ OFF', color: isOn ? 'var(--status-emerald)' : 'var(--text-dim)', cls: '' };
}

window.toggleStagedSettingBtn = function toggleStagedSettingBtn(btn, key) {
  if (!key) return;
  if ((key === 'DISCREET_MODE' || key === 'COVER_AUDIT_LOG') && !isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return;
  }
  state._stagedToggles = state._stagedToggles || {};
  const liveVal = String(btn?.dataset?.initialVal ?? '0');
  const curVal = _getStagedToggleVal(key, liveVal);
  const nextVal = curVal === '1' ? '0' : '1';
  if (nextVal === liveVal) {
    delete state._stagedToggles[key];
  } else {
    state._stagedToggles[key] = nextVal;
  }
  const meta = _getStagedToggleMeta(key, nextVal);
  document.querySelectorAll(`[data-staged-toggle="${key}"]`).forEach(el => {
    el.dataset.val = nextVal;
    const isDirty = nextVal !== String(el.dataset.initialVal ?? liveVal);
    const isNetBtn = el.dataset.toggleVariant === 'network';
    el.textContent = (isNetBtn && meta.netText) ? meta.netText : meta.text;
    el.style.color = (isNetBtn && meta.netColor) ? meta.netColor : meta.color;
    el.classList.remove('btn-state-recommended', 'btn-state-custom');
    if (meta.cls) el.classList.add(meta.cls);
    el.classList.toggle('input-unsaved', isDirty);
    const rowEl = el.closest('.setting-row');
    if (rowEl) {
      rowEl.classList.toggle('is-pending-edit', isDirty);
    }
  });
  handleStagedControlChange(btn);
};

window.clearStagedStateForCard = function clearStagedStateForCard(cardId) {
  const cid = String(cardId || '');
  if (!cid || cid === '__fullpage__') {
    state._stagedToggles = {};
    return;
  }
  if (cid === 'split-devices') {
    state._splitDeviceDraft = { policies: {}, bedtimeSchedule: undefined, bedtimeIps: undefined };
    return;
  }
  if (cid === 'ovpn-engine') {
    state._ovpnDraft = { protocol: undefined, stealthFallback: undefined };
    return;
  }
  if (!state._stagedToggles) return;
  const cardKeys = {
    'settings-card-network': ['MTU_FIX'],
    'settings-card-stealth': ['STEALTH_MODE', 'DISCREET_MODE', 'COVER_AUDIT_LOG'],
    'settings-advanced': [
      'ROUTE_ALLOWED_IPS', 'WG_NOHOSTROUTE', 'DNS_HIJACK', 'BLOCK_DOT_DOH',
      'BLOCK_QUIC', 'MTU_FIX', 'DOH_BOOTSTRAP', 'ENDPOINT_WATCHDOG',
      'PACKET_STEERING', 'SYSLOG_MIRROR'
    ]
  };
  for (const k of (cardKeys[cid] || [])) {
    delete state._stagedToggles[k];
  }
};

function _getOvpnDraft() {
  if (!state._ovpnDraft || typeof state._ovpnDraft !== 'object') {
    state._ovpnDraft = { protocol: undefined, stealthFallback: undefined };
  }
  return state._ovpnDraft;
}

function _getOvpnDraftDirtyCount() {
  const ov = state.ovpn || {};
  const liveProto = String(ov.protocol || state.status?.tunnel_protocol || 'wireguard');
  const liveFb = Boolean(ov.stealth_fallback || state.status?.ovpn_stealth_fallback);
  const d = state._ovpnDraft || {};
  let cnt = 0;
  if (d.protocol !== undefined && String(d.protocol) !== liveProto) cnt++;
  if (d.stealthFallback !== undefined && Boolean(d.stealthFallback) !== liveFb) cnt++;
  return cnt;
}

function _syncOvpnDraftUI() {
  const ov = state.ovpn || {};
  const installed = Boolean(ov.installed || state.status?.ovpn_installed);
  const liveProto = String(ov.protocol || state.status?.tunnel_protocol || 'wireguard');
  const liveFb = Boolean(ov.stealth_fallback || state.status?.ovpn_stealth_fallback);
  const d = _getOvpnDraft();
  const effProto = d.protocol !== undefined ? String(d.protocol) : liveProto;
  const effFb = d.stealthFallback !== undefined ? Boolean(d.stealthFallback) : liveFb;
  const cnt = _getOvpnDraftDirtyCount();

  document.querySelectorAll('#ovpn-select-protocol').forEach(sel => {
    sel.classList.toggle('input-unsaved', effProto !== liveProto);
  });
  document.querySelectorAll('#btn-ovpn-stealth-fallback').forEach(btn => {
    btn.classList.toggle('input-unsaved', effFb !== liveFb);
    btn.classList.toggle('btn-state-recommended', effFb && installed);
    btn.style.color = (effFb && installed) ? 'var(--status-emerald)' : 'var(--accent-cyan)';
    if (installed) {
      btn.textContent = effFb ? '🟢 Stealth TCP :443 Auto-Fallback ARMED (Click to Disable)' : '🥷 Arm Stealth TCP :443 Auto-Fallback';
    }
  });
  document.querySelectorAll('#ovpn-stealth-fallback-badge').forEach(bdg => {
    bdg.className = (effFb && installed) ? 'badge-pass' : 'badge-neutral';
    bdg.textContent = !installed ? '🔒 LOCKED' : (effFb ? '🟢 ARMED' : '⚪ OFF');
  });
  const bar = document.getElementById('ovpn-protocol-unsaved-bar');
  if (bar) {
    bar.style.display = cnt > 0 ? 'flex' : 'none';
    const stEl = bar.querySelector('.ovpn-draft-status');
    if (stEl) stEl.textContent = `🔵 ${cnt} unsaved protocol change${cnt === 1 ? '' : 's'}`;
    const btn = bar.querySelector('#btn-apply-ovpn-protocol-draft');
    if (btn) btn.textContent = `💾 Apply Protocol Changes`;
  }
  if (state.cardPopup?.active && state.cardPopup.cardId === 'ovpn-engine') {
    window.updatePopupStagedBadge?.('ovpn-engine');
  }
}

window.stageOvpnProtocolChange = function stageOvpnProtocolChange(field, value) {
  const ov = state.ovpn || {};
  const liveProto = String(ov.protocol || state.status?.tunnel_protocol || 'wireguard');
  const liveFb = Boolean(ov.stealth_fallback || state.status?.ovpn_stealth_fallback);
  const d = _getOvpnDraft();
  if (field === 'protocol') {
    const nextProto = String(value || 'wireguard');
    d.protocol = nextProto === liveProto ? undefined : nextProto;
  } else if (field === 'stealthFallback') {
    const curFb = d.stealthFallback !== undefined ? Boolean(d.stealthFallback) : liveFb;
    const nextFb = value !== undefined ? Boolean(value) : !curFb;
    d.stealthFallback = nextFb === liveFb ? undefined : nextFb;
  }
  _syncOvpnDraftUI();
};

window.discardOvpnProtocolDraft = function discardOvpnProtocolDraft() {
  state._ovpnDraft = { protocol: undefined, stealthFallback: undefined };
  renderContentArea();
  showToast('Discarded unsaved protocol changes.', 'info');
};

window.applyOvpnProtocolDraft = async function applyOvpnProtocolDraft() {
  const ov = state.ovpn || {};
  const liveProto = String(ov.protocol || state.status?.tunnel_protocol || 'wireguard');
  const liveFb = Boolean(ov.stealth_fallback || state.status?.ovpn_stealth_fallback);
  const d = _getOvpnDraft();
  const nextProto = d.protocol !== undefined ? String(d.protocol) : liveProto;
  const nextFb = d.stealthFallback !== undefined ? Boolean(d.stealthFallback) : liveFb;
  if (nextProto === liveProto && nextFb === liveFb) return true;
  await setTunnelProtocolMode(nextProto, nextFb);
  state._ovpnDraft = { protocol: undefined, stealthFallback: undefined };
  _syncOvpnDraftUI();
  return true;
};

export function renderOvpnEngineCard(cardId = 'ovpn-engine', inPopup = false, hideProfilesList = false) {
  const ov = state.ovpn || {};
  const installed = !!(ov.installed || state.status.ovpn_installed);
  const active = !!(ov.active || state.status.ovpn_active);
  const isWgConn = !active && !!state.status?.connected;
  const isAwg = !active && isWgConn && !!state.status?.amnezia_active;
  const activeProtoLabel = isAwg ? 'AmneziaWG' : 'WireGuard®';
  const activeProtoUpper = isAwg ? 'AMNEZIAWG' : 'WIREGUARD®';
  const liveProto = ov.protocol || state.status.tunnel_protocol || 'wireguard';
  const liveFallbackOn = !!(ov.stealth_fallback || state.status.ovpn_stealth_fallback);
  const ovDraft = state._ovpnDraft || {};
  const proto = ovDraft.protocol !== undefined ? ovDraft.protocol : liveProto;
  const fallbackOn = ovDraft.stealthFallback !== undefined ? !!ovDraft.stealthFallback : liveFallbackOn;
  const ovDraftCount = _getOvpnDraftDirtyCount();
  const hasCreds = !!ov.has_credentials;
  const freeMb = Number(ov.flash_free_mb || state.status.flash_free_mb || 0);
  const profiles = Array.isArray(ov.profiles) ? ov.profiles : [];
  const provName = (state.status.provider || 'custom').toUpperCase();
  const isOpen = inPopup ? true : isCardOpen(cardId, installed || active);
  const disAttr = installed ? '' : 'disabled';
  const disZoneClass = installed ? '' : 'ovpn-disabled-zone';

  return `
    <div id="${escapeHtml(cardId)}" data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${inPopup ? '0' : '24px'}; border: 1.5px solid ${active ? 'var(--status-emerald)' : (installed ? 'rgba(0, 180, 216, 0.35)' : 'var(--border-subtle)')};">
      ${inPopup ? `
      <div class="card-header" style="display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 12px 20px;">
        <div style="font-size: 12px; color: var(--text-muted);">
          Currently Routing Outbound Via: <strong style="color: ${(active || isWgConn) ? 'var(--status-emerald)' : 'var(--text-dim)'};">${active ? `🛡️ OpenVPN® (${escapeHtml(ov.active_profile || 'tun_ovpn')})` : (isWgConn ? `${isAwg ? '🛡️' : '⚡'} ${activeProtoLabel} (${escapeHtml(state.status?.location || 'wgopilot')})` : '⚪ Disconnected (Direct WAN)')}</strong>
        </div>
        <div style="display: flex; gap: 8px; flex-wrap: wrap; align-items: center;" onclick="event.stopPropagation();">
          <span class="${(active || isWgConn) ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px; white-space: nowrap;">
            ${active ? '🟢 ACTIVE: OPENVPN®' : (isWgConn ? `🟢 ACTIVE: ${activeProtoUpper}` : '⚪ DISCONNECTED')}
          </span>
          <span class="${active ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px; white-space: nowrap;" title="${active ? 'Outbound OpenVPN® (tun_ovpn) is actively routing traffic' : (installed ? (isWgConn ? `OpenVPN® Engine is installed on flash and standing by while ${activeProtoLabel} is active` : 'OpenVPN® Engine is installed on flash and standing by (outbound tunnel is currently disconnected)') : 'OpenVPN® Engine is not installed')}">
            ${active ? '🛡️ TUN_OVPN UP' : (installed ? '⚪ OVPN: STANDBY' : '⚪ OVPN: NOT INSTALLED')}
          </span>
          ${active ? `
            <button class="hud-toggle-btn" onclick="window.setTunnelProtocolMode('wireguard', undefined)" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45); font-weight: 800; white-space: nowrap;" title="Switch outbound tunnel protocol back to WireGuard® (disconnects OpenVPN® tun_ovpn)">
              ⚡ Switch to WireGuard®
            </button>
          ` : ''}
          ${!installed ? `
            <button class="hud-toggle-btn" onclick="window.manageOvpnPkg('install')" ${ov.loading ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 12px; white-space: nowrap;" title="Requires approx. 450 KB of router flash storage (${freeMb} MB currently available)">
              ${ov.loading ? '⏳ Installing...' : `📦 Install OpenVPN® (~450 KB)`}
            </button>
          ` : ''}
        </div>
      </div>
      ` : `
      <div class="card-header" role="button" tabindex="0" style="display: flex; justify-content: space-between; align-items: flex-start; flex-wrap: wrap; gap: 10px 12px; cursor: pointer;" onclick="window.toggleCard('${escapeJsAttr(cardId)}')">
        <div style="flex: 1 1 100%; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; min-width: 0;">
          <div style="flex: 1 1 auto; min-width: 0;">
            <div class="card-title">
              <span>⚡</span> <span>Outbound Protocol Engine</span>
              <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('ovpn-engine')" title="Learn about Outbound Protocol Engine (WireGuard® &amp; OpenVPN® Stealth TCP :443)">ℹ️ Help</button>
              ${renderRelatedMenuBtn('ovpn-engine')}
              <span class="${(active || isWgConn) ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px; margin-left: 6px; white-space: nowrap;" onclick="event.stopPropagation();" title="${active ? 'Outbound OpenVPN® (tun_ovpn) is actively routing traffic' : (isWgConn ? (installed ? `${activeProtoLabel} is active • OpenVPN® Engine is installed on flash and standing by` : `${activeProtoLabel} is active • OpenVPN® Engine is not installed`) : (installed ? 'Outbound tunnel is currently disconnected • OpenVPN® Engine is installed on flash and standing by' : 'Outbound tunnel is currently disconnected • OpenVPN® Engine is not installed'))}">
                ${active ? '🟢 ACTIVE: OPENVPN® (TUN_OVPN)' : (isWgConn ? `🟢 ACTIVE: ${activeProtoUpper}` : '⚪ DISCONNECTED')}
              </span>
            </div>
            <div class="u-card-sub">
              Switch your active outbound VPN protocol between in-kernel <strong>WireGuard®</strong> (fastest default) and on-demand <strong>OpenVPN®</strong> (UDP or Stealth TCP :443 for restrictive Wi-Fi).
            </div>
          </div>
          <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('${escapeJsAttr(cardId)}')">
            ${isOpen ? '▲ Collapse' : '▼ Expand'}
          </button>
        </div>
        ${(active || !installed) ? `
          <div class="u-flex-center-wrap" style="flex: 1 1 100%; justify-content: flex-end; margin-left: 0; gap: 8px;" onclick="event.stopPropagation();">
            ${active ? `
              <button class="hud-toggle-btn" onclick="window.setTunnelProtocolMode('wireguard', undefined)" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45); font-weight: 800; white-space: nowrap;" title="Switch outbound tunnel protocol back to WireGuard® (disconnects OpenVPN® tun_ovpn)">
                ⚡ Switch to WireGuard®
              </button>
            ` : ''}
            ${!installed ? `
              <button class="hud-toggle-btn" onclick="window.manageOvpnPkg('install')" ${ov.loading ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 12px; white-space: nowrap;" title="Requires approx. 450 KB of router flash storage (${freeMb} MB currently available)">
                ${ov.loading ? '⏳ Installing...' : `📦 Install OpenVPN® (~450 KB)`}
              </button>
            ` : ''}
          </div>
        ` : ''}
      </div>
      `}

      ${!isOpen ? '' : `
      <div style="padding: 18px 20px;">
        ${!installed ? `
          <div style="margin-bottom: 16px; padding: 12px 16px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.1); border: 1px solid rgba(245, 158, 11, 0.4); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div style="font-size: 12.5px; color: var(--text-main); line-height: 1.45;">
              🔒 <strong>OpenVPN® Engine Not Installed:</strong> All OpenVPN®-specific settings and tunnel launch controls are greyed out below until the OpenVPN® package (~450 KB) is installed. You can still stage and manage <code>.ovpn</code> files in the router profile list anytime.
            </div>
            <button class="hud-toggle-btn" onclick="window.manageOvpnPkg('install')" ${ov.loading ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
              ${ov.loading ? '⏳ Installing (~450 KB)...' : `📦 Install Now (~450 KB Needed • ${freeMb} MB Free)`}
            </button>
          </div>
        ` : ''}

        <!-- Protocol Selector & Autopilot Stealth Fallback Row -->
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 14px; margin-bottom: ${inPopup ? '18px' : '12px'};">
          <div class="card ${disZoneClass}" style="padding: 14px 16px; background: var(--bg-surface-recessed);">
            <div style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 700; margin-bottom: 6px;">
              1. Active Tunnel Protocol Mode
            </div>
            <select id="ovpn-select-protocol" data-initial-val="${escapeHtml(liveProto)}" class="cockpit-select u-w-100${proto !== liveProto ? ' input-unsaved' : ''}" onchange="window.stageOvpnProtocolChange('protocol', this.value)" ${disAttr} title="${installed ? 'Stage active tunnel protocol engine (apply below or via popup OK)' : 'Install OpenVPN® Engine (~450 KB) first to enable OpenVPN® protocol modes'}">
              <option value="wireguard" ${proto === 'wireguard' || !installed ? 'selected' : ''}>⚡ WireGuard® (Kernel UDP — Fastest Default)</option>
              <option value="openvpn_udp" ${proto === 'openvpn_udp' && installed ? 'selected' : ''} ${disAttr}>🛡️ OpenVPN® Standard (UDP)${installed ? ' — High Compatibility' : ' — [Requires OpenVPN® Installed]'}</option>
              <option value="openvpn_tcp" ${proto === 'openvpn_tcp' && installed ? 'selected' : ''} ${disAttr}>🥷 OpenVPN® Stealth (TCP :443)${installed ? ' — Bypass Firewalls' : ' — [Requires OpenVPN® Installed]'}</option>
            </select>
            <div style="font-size: 11px; color: var(--text-dim); margin-top: 6px;">
              ${installed ? 'WireGuard® runs in-kernel for maximum speed; stage OpenVPN® UDP or Stealth TCP :443 and apply below when ready.' : '🔒 Install the OpenVPN® Engine above to unlock OpenVPN® UDP and Stealth TCP :443 protocol modes.'}
            </div>
          </div>

          <div class="card ${disZoneClass}" style="padding: 14px 16px; background: var(--bg-surface-recessed); display: flex; flex-direction: column; justify-content: space-between;">
            <div>
              <div class="u-flex-between-wrap">
                <span style="font-size: 11px; text-transform: uppercase; color: var(--status-amber); font-weight: 700;">
                  2. Autopilot Stealth TCP :443 Failover
                </span>
                <span id="ovpn-stealth-fallback-badge" class="${fallbackOn && installed ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">
                  ${!installed ? '🔒 LOCKED' : (fallbackOn ? '🟢 ARMED' : '⚪ OFF')}
                </span>
              </div>
              <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 5px; line-height: 1.4;">
                If strict hotel, airline, or campus Wi-Fi blocks all outbound WireGuard® UDP ports, Autopilot automatically falls back to your OpenVPN® profile over <strong>TCP Port 443</strong>.
              </div>
            </div>
            <div style="margin-top: 10px;">
              <button type="button" id="btn-ovpn-stealth-fallback" class="hud-toggle-btn${fallbackOn && installed ? ' btn-state-recommended' : ''}${fallbackOn !== liveFallbackOn ? ' input-unsaved' : ''}" ${disAttr} onclick="window.stageOvpnProtocolChange('stealthFallback', undefined)" style="width: 100%; justify-content: center; color: ${fallbackOn && installed ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; font-weight: 800;">
                ${!installed ? '🔒 Install OpenVPN® Engine to Arm Stealth TCP :443' : (fallbackOn ? '🟢 Stealth TCP :443 Auto-Fallback ARMED (Click to Disable)' : '🥷 Arm Stealth TCP :443 Auto-Fallback')}
              </button>
            </div>
          </div>
        </div>
        ${inPopup ? '' : `
          <div id="ovpn-protocol-unsaved-bar" style="display: ${ovDraftCount > 0 ? 'flex' : 'none'}; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: 18px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.1); border: 1.5px solid var(--accent-cyan);">
            <span class="ovpn-draft-status" style="font-size: 12.5px; font-weight: 800; color: var(--accent-cyan);">🔵 ${ovDraftCount} unsaved protocol change${ovDraftCount === 1 ? '' : 's'}</span>
            <div style="display: flex; gap: 8px; flex-wrap: wrap;">
              <button type="button" class="hud-toggle-btn btn-xs" onclick="window.discardOvpnProtocolDraft()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 700; padding: 6px 12px;">✕ Discard</button>
              <button type="button" id="btn-apply-ovpn-protocol-draft" class="hud-toggle-btn btn-xs" onclick="window.applyOvpnProtocolDraft()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 14px;">💾 Apply Protocol Changes</button>
            </div>
          </div>
        `}

        <!-- Hardware Vault OpenVPN® Service Credentials -->
        <div class="card ${disZoneClass}" style="padding: 14px 16px; background: var(--bg-surface-recessed); margin-bottom: 18px; border-color: ${hasCreds ? 'rgba(16, 185, 129, 0.3)' : 'var(--border-subtle)'};">
          <div class="u-flex-between-mb10">
            <div>
              <strong style="font-size: 13px; color: var(--text-main);">🔐 Hardware Vault OpenVPN® Service Credentials (${escapeHtml(provName)})</strong>
              <span class="${hasCreds ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px; margin-left: 8px;">
                ${hasCreds ? '🔒 ENCRYPTED IN VAULT (AES-256-CBC • 0600)' : (!installed ? '🔒 REQUIRES ENGINE' : '⚪ OPTIONAL (NONE STORED)')}
              </span>
              <div class="u-text-sm-muted">
                Store your VPN provider's OpenVPN® Service Username &amp; Password once. WGOPilot™ decrypts them into RAM-only <code>/tmp</code> at tunnel launch and wipes them on disconnect.
              </div>
            </div>
            ${hasCreds ? `
              <button class="hud-toggle-btn" ${disAttr} onclick="window.deleteOvpnVaultCreds()" style="color: var(--status-coral); font-size: 11.5px; padding: 5px 10px;">
                🗑️ Clear Credentials
              </button>
            ` : ''}
          </div>
          <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: flex-end;">
            <div style="flex: 1 1 180px;">
              <label class="form-label">OpenVPN® Service Username</label>
              <input type="text" id="ovpn-vault-user" ${disAttr} class="cockpit-input" placeholder="${hasCreds ? '•••••••• (Stored — enter to replace)' : 'Service / Manual Setup Username'}" style="font-family: var(--font-mono); font-size: 12.5px;">
            </div>
            <div style="flex: 1 1 180px;">
              <label class="form-label">OpenVPN® Service Password</label>
              <div class="secret-input-wrap">
                <input type="password" id="ovpn-vault-pass" data-secret-protected="1" ${disAttr} class="cockpit-input secret-protected-input" placeholder="${hasCreds ? '•••••••• (Stored — enter to replace)' : 'Service / Manual Setup Password'}" style="font-family: var(--font-mono); font-size: 12.5px;">
                <button type="button" class="secret-toggle-btn" ${disAttr} onclick="window.toggleSecretReveal('ovpn-vault-pass', this)" title="Show / Hide Password (Copy & Right-Click Disabled)">👁️</button>
              </div>
            </div>
            <button class="hud-toggle-btn" ${disAttr} onclick="window.saveOvpnVaultCreds()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 18px;">
              🔒 Encrypt &amp; Save
            </button>
          </div>
        </div>

        ${hideProfilesList ? '' : `
        <!-- Imported .ovpn Profiles List -->
        <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 8px; letter-spacing: 0.5px;">
          Installed OpenVPN® Profiles (.ovpn) (${profiles.length})
        </div>
        ${profiles.length === 0 ? `
          <div style="padding: 14px 16px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); color: var(--text-dim); font-size: 12.5px;">
            No <code>.ovpn</code> profiles imported yet. Drag &amp; drop any <code>.ovpn</code> file into the dropzone to import and sanitize it for OpenWrt®.
          </div>
        ` : `
          <div class="u-flex-col-gap8">
            ${profiles.map(p => `
              <div class="card-row" style="padding: 10px 14px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border-left: 3px solid ${p.active ? 'var(--status-emerald)' : 'var(--accent-cyan)'};">
                <div style="flex: 1 1 280px; min-width: 240px; overflow-wrap: anywhere;">
                  <div class="u-flex-center-wrap">
                    <strong style="color: var(--text-main); font-family: var(--font-mono); font-size: 13px; overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(p.filename)}</strong>
                    <span class="badge-neutral" style="font-size: 10px; font-family: var(--font-mono);">${escapeHtml((p.proto || 'udp').toUpperCase())} • ${escapeHtml(p.remote || 'remote')}</span>
                    ${p.active ? `<span class="badge-pass" style="font-size: 10px;">🟢 ACTIVE TUNNEL</span>` : ''}
                  </div>
                  <div style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono); margin-top: 2px; overflow-wrap: anywhere;">
                    ${escapeHtml(p.path)} (${formatBytes(p.size)})
                  </div>
                </div>
                <div style="display: flex; gap: 8px; flex-wrap: wrap; justify-content: flex-end;">
                  <button class="hud-toggle-btn" onclick="window.viewConfigModal('${escapeJsAttr(p.filename)}')" style="color: var(--text-main); border-color: var(--border-subtle); font-weight: 700; font-size: 12px;">
                    👁️ View
                  </button>
                  <button class="hud-toggle-btn" ${disAttr} onclick="window.activateOvpn('${escapeJsAttr(p.filename)}', 'openvpn_udp')" style="background: rgba(0, 180, 216, 0.14); border-color: rgba(0, 180, 216, 0.45); color: var(--accent-cyan); font-weight: 700; font-size: 12px;" title="${installed ? 'Launch OpenVPN® UDP tunnel with this profile' : 'Install OpenVPN® Engine (~450 KB) first to launch .ovpn profiles'}">
                    🛡️ Launch UDP
                  </button>
                  <button class="hud-toggle-btn" ${disAttr} onclick="window.activateOvpn('${escapeJsAttr(p.filename)}', 'openvpn_tcp')" style="background: rgba(245, 158, 11, 0.14); border-color: rgba(245, 158, 11, 0.45); color: var(--status-amber); font-weight: 700; font-size: 12px;" title="${installed ? 'Force TCP Port 443 Stealth mode to bypass strict firewalls' : 'Install OpenVPN® Engine (~450 KB) first to launch Stealth TCP :443'}">
                    🥷 Stealth TCP :443
                  </button>
                  <button class="hud-toggle-btn" onclick="window.deleteOvpn('${escapeJsAttr(p.filename)}')" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.3); font-size: 12px;">
                    🗑️ Delete
                  </button>
                </div>
              </div>
            `).join('')}
          </div>
        `}`}
        ${installed ? `
          <div style="margin-top: 18px; padding-top: 12px; border-top: 1px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div class="u-text-115-dim">
              📦 <strong>Optional OpenVPN® Package (<code>openvpn-openssl</code> + <code>kmod-tun</code>):</strong> Installed on router flash (~450 KB used • ${freeMb} MB free). WireGuard® is built into the kernel and is never affected if you uninstall OpenVPN®.
            </div>
            <button class="hud-toggle-btn" onclick="window.manageOvpnPkg('remove')" ${ov.loading ? 'disabled' : ''} style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.35); font-size: 11.5px; white-space: nowrap;">
              🗑️ Uninstall OpenVPN® Package (Reclaim ~450 KB)
            </button>
          </div>
        ` : ''}
      </div>
      `}
    </div>
  `;
}
window.renderOvpnEngineCard = renderOvpnEngineCard;

// Delete Config
export async function deleteConfig(filename) {
  const isOvpn = String(filename || '').toLowerCase().endsWith('.ovpn');
  if (!(await showCockpitConfirm(`Delete configuration profile ${filename}?`, { title: isOvpn ? '🗑️ Delete .ovpn Profile' : '🗑️ Delete .conf Profile', confirmText: 'Delete', danger: true }))) return;
  try {
    const res = await callRpc('deleteConfig', { filename });
    if (res && res.status === 'busy') return;
    if (res && res.status === 'error') {
      showToast(res.message || `Failed to delete ${filename}.`, 'error');
      return;
    }
    showToast(`Deleted ${filename}.`, 'info');
    fetchRouteData('configs');
  } catch (e) {
    showToast('Failed to delete config: ' + e.message, 'error');
  }
}

// ---------------------------------------------------------------------------
// FEAT-06: Pre-Flight .conf / .ovpn Dry-Run Validator
// ---------------------------------------------------------------------------
export async function verifySavedConfig(filename) {
  if (!filename) return;
  showFlightProgressModal('Verifying Profile Pre-Flight...', `Running dry-run checks on ${filename} — verifying syntax, endpoint & routes...`, 0);
  try {
    const res = await callRpc('viewConfig', { filename, verify: true });
    hideFlightProgressModal();
    if (res && res.status === 'ok') {
      const rep = res.preflight || res.verify_report || res.verification || res;
      const isValid = rep.valid !== false && !rep.error;
      const epHost = rep.endpoint_host || rep.endpoint || 'Not Specified';
      const epReachable = rep.endpoint_reachable !== undefined ? (rep.endpoint_reachable ? '🟢 Reachable' : '🔴 Unreachable') : '⚪ Not Tested';
      const lanConflict = rep.lan_conflict ? `⚠️ LAN Conflict Detected: ${rep.lan_conflict_detail || 'Overlaps router subnet'}` : '🟢 No Subnet Conflicts';

      const msg = 
`Profile: ${filename}
Status: ${isValid ? '🟢 VALID' : '🔴 INVALID'}
Endpoint: ${epHost} (${epReachable})
Subnet Safety: ${lanConflict}
${rep.notes || rep.message || (isValid ? 'Ready for flight.' : 'Please review profile configuration before activating.')}`;

      await showCockpitConfirm(msg, {
        title: isValid ? '🧪 Pre-Flight Check Passed' : '⚠️ Pre-Flight Check Warning',
        confirmText: 'Done',
        hideCancel: true
      });
    } else {
      showToast(res?.message || 'Pre-flight verification failed.', 'error');
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Verification error: ' + e.message, 'error');
  }
}
window.verifySavedConfig = verifySavedConfig;

function updateSpeedtestDialPhase(title, sub) {
  state.speedtest.phaseTitle = title;
  state.speedtest.phaseSub = sub;
  document.querySelectorAll('.speed-dial-phase-title').forEach(el => { el.textContent = title; });
  document.querySelectorAll('.speed-dial-phase-sub').forEach(el => { el.textContent = sub; });
}

function syncSpeedtestPopupIfOpen() {
  if (state.cardPopup?.active && state.cardPopup?.cardId === 'speedtest-main' && typeof window.renderPopupCardContent === 'function') {
    const popBody = document.getElementById('card-popup-body-container') || document.getElementById('cockpit-card-popup-body');
    if (popBody) popBody.innerHTML = window.renderPopupCardContent('speedtest-main');
  }
}

export async function runBrowserSpeedtest() {
  const fetchWithTimeout = async (url, opts = {}, timeoutMs = 15000) => {
    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), timeoutMs);
    try {
      return await fetch(url, { ...opts, signal: controller.signal });
    } finally {
      clearTimeout(timer);
    }
  };

  // 1. Measure round-trip latency from browser through router/VPN to edge
  updateSpeedtestDialPhase('1/3 Measuring Ping & Jitter...', 'Sampling round-trip latency (Browser → VPN)');
  const pingSamples = [];
  for (let i = 0; i < 3; i++) {
    const t0 = performance.now();
    const ok = await fetchWithTimeout(`${COCKPIT_DEFAULTS.SPEEDTEST_DOWN_URL}?bytes=0&t=${Date.now()}_${i}`, { cache: 'no-store' })
      .then(r => r.ok)
      .catch(() => false);
    if (ok) pingSamples.push(performance.now() - t0);
  }
  if (pingSamples.length === 0) {
    throw new Error('BROWSER_FETCH_BLOCKED');
  }
  pingSamples.sort((a, b) => a - b);
  const ping = Math.max(1, Number(pingSamples[0].toFixed(1)));
  const jitter = pingSamples.length > 1
    ? Number(Math.max(0.1, pingSamples[pingSamples.length - 1] - pingSamples[0]).toFixed(1))
    : 0.2;

  // 2. Measure 4-parallel-stream download throughput (4 x 10 MB = 40 MB, resilient per stream)
  updateSpeedtestDialPhase('2/3 Testing Download...', `4 parallel streams • Ping: ${ping} ms (±${jitter} ms)`);
  const dlStart = performance.now();
  const dlStreams = [0, 1, 2, 3].map(idx =>
    fetchWithTimeout(`${COCKPIT_DEFAULTS.SPEEDTEST_DOWN_URL}?bytes=10000000&t=${Date.now()}_${idx}`, { cache: 'no-store' })
      .then(r => (r.ok ? r.arrayBuffer() : Promise.resolve(new ArrayBuffer(0))))
      .then(buf => buf.byteLength)
      .catch(() => 0)
  );
  const dlBytesArr = await Promise.all(dlStreams);
  const totalDlBytes = dlBytesArr.reduce((a, b) => a + b, 0);
  if (totalDlBytes === 0) {
    throw new Error('BROWSER_FETCH_BLOCKED');
  }
  const dlElapsedSec = Math.max(0.1, (performance.now() - dlStart) / 1000);
  const download = Number(((totalDlBytes * 8) / (dlElapsedSec * 1000000)).toFixed(2));

  // 3. Measure 3-parallel-stream upload throughput (3 x 3 MB = 9 MB)
  updateSpeedtestDialPhase('3/3 Testing Upload...', `Download: ${download.toFixed(1)} Mbps • Testing 3 upload streams`);
  const ulPayload = new Uint8Array(3000000);
  const ulStart = performance.now();
  const ulArr = await Promise.all([0, 1, 2].map(idx =>
    fetchWithTimeout(`${COCKPIT_DEFAULTS.SPEEDTEST_UP_URL}?t=${Date.now()}_${idx}`, {
      method: 'POST',
      body: ulPayload,
      cache: 'no-store'
    }).then(r => (r.ok ? 3000000 : 0)).catch(() => 0)
  ));
  const totalUlBytes = ulArr.reduce((a, b) => a + b, 0);
  const ulElapsedSec = Math.max(0.1, (performance.now() - ulStart) / 1000);
  const upload = totalUlBytes > 0 ? Number(((totalUlBytes * 8) / (ulElapsedSec * 1000000)).toFixed(2)) : 0;

  return {
    status: 'ok',
    mode: 'device',
    ping,
    jitter,
    download,
    upload,
    endpoint: state.status.connected ? (state.status.hostname || state.status.endpoint || 'VPN') : 'Direct WAN',
    pub_ip: state.status.external_ip || 'Auto'
  };
}

// Run Speed Benchmark (Router 4-Stream or This Device Browser Mode)
export async function runSpeedtest(modeOverride) {
  if (state.speedtest.running) return;
  if (modeOverride === 'router' || modeOverride === 'device') {
    state.speedtest.mode = modeOverride;
  }
  const activeMode = state.speedtest.mode === 'device' ? 'device' : 'router';
  state.speedtest.running = true;
  state.speedtest.error = null;
  state.speedtest.fallbackNotice = null;
  state.speedtest.phaseTitle = '1/3 Measuring Ping & Jitter...';
  state.speedtest.phaseSub = activeMode === 'device'
    ? 'Sampling round-trip latency (Browser → VPN)'
    : 'Sampling edge latency from Router CPU';
  renderContentArea();
  syncSpeedtestPopupIfOpen();

  const routerTimers = [];
  const startRouterPhaseTimers = (prefix = '') => {
    routerTimers.push(setTimeout(() => {
      if (state.speedtest.running) {
        updateSpeedtestDialPhase('2/3 Testing 4-Stream Download...', `${prefix}4 parallel encrypted tunnel streams on Router`);
      }
    }, 1500));
    routerTimers.push(setTimeout(() => {
      if (state.speedtest.running) {
        updateSpeedtestDialPhase('3/3 Testing Tunnel Upload...', `${prefix}Measuring outbound encrypted upload speed`);
      }
    }, 4200));
  };
  const clearRouterPhaseTimers = () => {
    while (routerTimers.length) clearTimeout(routerTimers.pop());
  };

  try {
    const prevRun = state.speedtest.result ? { ...state.speedtest.result } : null;
    let freshResult = null;
    if (activeMode === 'device') {
      try {
        const res = await runBrowserSpeedtest();
        freshResult = res;
        state.speedtest.result = freshResult;
        state.speedtest.error = null;
      } catch (browserErr) {
        // Explicit user notification + automatic fallback to router benchmark if browser cross-origin fetch is blocked or reset
        updateSpeedtestDialPhase('1/3 Router Fallback: Measuring Ping...', 'Browser stream blocked — running on Router CPU');
        startRouterPhaseTimers('Router Fallback • ');
        const fallbackRes = await callRpc('runSpeedtest');
        clearRouterPhaseTimers();
        if (fallbackRes && fallbackRes.status === 'ok') {
          const fallbackNotice = 'Browser blocked direct external speedtest streams (privacy shield, ad-blocker, or CORS reset) — automatically completed benchmark on Router 4-Stream Tunnel instead.';
          freshResult = { ...fallbackRes, mode: 'router', fallbackFromDevice: true, fallbackNotice };
          state.speedtest.mode = 'router';
          state.speedtest.fallbackNotice = fallbackNotice;
          state.speedtest.result = freshResult;
          state.speedtest.error = null;
          showToast('ℹ️ Browser blocked direct external speedtest streams — automatically ran Router 4-Stream benchmark instead.', 'info');
        } else {
          state.speedtest.error = fallbackRes?.message || 'Unable to complete speed benchmark. Please verify tunnel connectivity and try again.';
        }
      }
    } else {
      startRouterPhaseTimers('');
      const res = await callRpc('runSpeedtest');
      clearRouterPhaseTimers();
      if (res && res.status === 'ok') {
        freshResult = { ...res, mode: 'router' };
        state.speedtest.result = freshResult;
        state.speedtest.error = null;
      } else {
        state.speedtest.error = res?.message || 'Unable to complete speed benchmark. Router may be busy.';
      }
    }
    if (freshResult) {
      if (prevRun) state.speedtest.previousResult = prevRun;
      if (!Array.isArray(state.speedtest.history)) state.speedtest.history = [];
      const now = new Date();
      const timeLabel = now.toTimeString().slice(0, 5);
      state.speedtest.history.unshift({ ...freshResult, timeLabel });
      if (state.speedtest.history.length > 8) state.speedtest.history.length = 8;
    }
  } catch (e) {
    state.speedtest.error = e.message || 'Connection timeout or network error.';
  } finally {
    clearRouterPhaseTimers();
    state.speedtest.running = false;
    state.speedtest.phaseTitle = '';
    state.speedtest.phaseSub = '';
    renderContentArea();
    syncSpeedtestPopupIfOpen();
  }
}

// Run Deep Leak Audit
export async function runLeakTest() {
  if (state.leakTest.running) return;
  state.leakTest.running = true;
  state.leakTest.error = null;
  renderContentArea();
  showFlightProgressModal('Running Deep Privacy & Leak Audit...', 'Auditing IPv4, DNS, IPv6, Kill Switch & UPnP exposure — please wait...', 0);

  try {
    const res = await callRpc('runLeakTest');
    if (res && res.status === 'ok') {
      state.leakTest.result = res;
      state.leakTest.error = null;
    } else {
      state.leakTest.error = res?.message || 'Unable to complete leak audit.';
    }
  } catch (e) {
    state.leakTest.error = e.message || 'Connection timeout during leak audit.';
  } finally {
    state.leakTest.running = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}

// Create Backup Snapshot
export async function createBackup() {
  if (state.backupCreating) return;
  state.backupCreating = true;
  showFlightProgressModal('Creating Configuration Snapshot...', 'Archiving router network, firewall & WGOPilot settings — please wait...', 0);
  try {
    const res = await callRpc('createBackup');
    if (res && res.status === 'ok') {
      await fetchRouteData('backup', { silent: true });
      showToast(`Backup snapshot ${res.filename} created successfully! (${formatBytes(res.size)})`, 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to create backup snapshot.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Failed to create backup'), 'error');
  } finally {
    state.backupCreating = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}

// Restore Backup Snapshot (with G-18 Pre-Restore Archive Metadata & Checklist Preview)
export async function restoreBackup(filename) {
  const meta = (Array.isArray(state.backups) ? state.backups : []).find(b => b.filename === filename) || {};
  let parsedDate = meta.date || '';
  if (!parsedDate) {
    const m = String(filename || '').match(/(\d{4}-\d{2}-\d{2})[_-](\d{2})(\d{2})(\d{2})?/);
    if (m) parsedDate = `${m[1]} ${m[2]}:${m[3]}${m[4] ? ':' + m[4] : ''}`;
  }
  const sizeLabel = meta.size ? formatBytes(meta.size) : 'Archive verified';
  const isBakOnly = String(filename || '').toLowerCase().endsWith('.bak');
  const previewMsg = isBakOnly
    ? [
        `Backup File: ${filename}`,
        `Created: ${parsedDate || 'Pre-Change Network Snapshot'} • Size: ${sizeLabel}`,
        '',
        'Scope of .bak Network Rollback:',
        '• Restores /etc/config/network only — does not overwrite Vault keys, profiles, or notes',
        "• Hardware Vault secrets, WireGuard (.conf) / OpenVPN (.ovpn) profiles, Split-Tunnel rules, and Pilot's Logbook notes remain untouched",
        '',
        'Proceed with restoring /etc/config/network and reloading network interfaces?'
      ].join('\n')
    : [
        `Archive File: ${filename}`,
        `Created: ${parsedDate || 'Saved Router Snapshot'} • Size: ${sizeLabel}`,
        '',
        'What will be restored & overwritten:',
        `• WireGuard (.conf) & OpenVPN (.ovpn) tunnel profiles (${COCKPIT_DEFAULTS.PATHS.WG_CONFIG}/)`,
        `• Encrypted Hardware Vault keys & tokens (${COCKPIT_DEFAULTS.PATHS.VAULT}/)`,
        `• Split-Tunnel device & domain bypass rules (${COCKPIT_DEFAULTS.PATHS.CONF})`,
        `• Pilot's Logbook notes & Custom Destination Aliases (${COCKPIT_DEFAULTS.PATHS.NOTES}/)`,
        '• UCI network & firewall VPN stanzas (/etc/config/network & firewall)',
        '',
        'Proceed with restoring this snapshot and reloading network interfaces?'
      ].join('\n');
  if (!(await showCockpitConfirm(previewMsg, { title: '♻️ Pre-Restore Snapshot Preview & Confirmation', confirmText: '🔄 Confirm & Restore Now' }))) return;
  let passphrase = '';
  if (String(filename || '').toLowerCase().endsWith('.enc')) {
    const entered = await showCockpitPrompt(
      'Enter the decryption passphrase for this encrypted backup:',
      '',
      { title: '🔐 Decrypt Backup Snapshot', placeholder: 'Backup passphrase', secret: true, okText: '🔓 Decrypt & Restore' }
    );
    if (entered === null) return;
    passphrase = stripInvisibleChars(entered);
    if (!passphrase) {
      showToast('⚠️ Decryption passphrase is required to restore an encrypted (.enc) backup.', 'warning');
      return;
    }
  }
  showFlightProgressModal(`Restoring ${filename}...`, 'Restoring router configuration & reloading network interfaces — please wait...', 0);
  try {
    const res = await callRpc('restoreBackup', { filename, passphrase });
    if (res && res.status === 'ok') {
      await waitForRouterOperationComplete({ minWaitMs: 1200, maxWaitMs: 12000 }).catch(() => null);
      await refreshTelemetry({ force: true });
      if (state.currentRoute) {
        await fetchRouteData(state.currentRoute, { silent: true }).catch(() => {});
      }
      renderApp();
      showToast(res.message || 'Restore executed successfully!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to restore backup snapshot.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Failed to restore backup'), 'error');
  } finally {
    hideFlightProgressModal();
  }
}

// Download Backup Snapshot (.tar.gz or passphrase-encrypted .tar.gz.enc) to PC
export async function downloadBackup(filename, opts = {}) {
  if (!filename) return;
  try {
    let passphrase = '';
    if (!opts.skipPassphrasePrompt) {
      const entered = await showCockpitPrompt(
        'Optional Security Step: Enter a passphrase below to encrypt this backup archive with AES-256-CBC (PBKDF2) before downloading to your computer, or leave blank to download a standard .tar.gz snapshot:',
        '',
        {
          title: '🔒 Download Backup Snapshot (Optional AES-256 Encryption)',
          placeholder: 'Leave blank for standard .tar.gz, or enter passphrase for .tar.gz.enc',
          okText: '📥 Download Backup Now',
          secret: true
        }
      );
      if (entered === null) return;
      passphrase = stripInvisibleChars(entered);
    }
    showToast(`📥 Preparing ${filename}${passphrase ? ' (AES-256 Encrypted)' : ''} for download...`, 'info');
    const res = await callRpc('downloadBackup', { filename, passphrase });
    if (res && res.status === 'ok' && res.data_b64) {
      const binStr = atob(res.data_b64);
      const bytes = new Uint8Array(binStr.length);
      for (let i = 0; i < binStr.length; i++) {
        bytes[i] = binStr.charCodeAt(i);
      }
      downloadBlobFile(res.filename || filename, bytes, res.encrypted ? 'application/octet-stream' : 'application/gzip', 1000);
      showToast(`✓ Downloaded ${res.filename || filename} (${formatBytes(bytes.length)}${res.encrypted ? ', AES-256 Encrypted' : ''}) to your computer!`, 'success');
    } else {
      showToast(res?.message || 'Could not download backup archive.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Backup download failed'), 'error');
  }
}
window.downloadBackup = downloadBackup;

// Upload Backup Snapshot (.tar.gz or encrypted .tar.gz.enc) from PC to Router
export async function uploadBackupFile(file) {
  if (!file) return;
  const isCapsuleBin = /\.bin$/i.test(file.name);
  if (!/\.(tar\.gz|tgz|bak|bin)(\.enc)?$/i.test(file.name)) {
    showToast('Please select a valid .tar.gz, .tar.gz.enc, .bin, .tgz, or .bak snapshot archive.', 'error');
    return;
  }
  if (file.size > 8 * 1024 * 1024) {
    showToast('Snapshot archive exceeds 8 MB safety limit.', 'error');
    return;
  }
  try {
    let passphrase = '';
    if (/\.(enc|bin)$/i.test(file.name)) {
      const entered = await showCockpitPrompt(
        `Enter the passphrase used to encrypt "${file.name}":`,
        '',
        { title: '🔓 Decrypt Encrypted Backup Snapshot', placeholder: 'Enter backup decryption passphrase', okText: '🔓 Decrypt & Upload', secret: true }
      );
      if (entered === null) return;
      passphrase = stripInvisibleChars(entered);
    }
    showToast(`📤 Uploading & verifying ${file.name}...`, 'info');
    const buf = await file.arrayBuffer();
    const bytes = new Uint8Array(buf);
    let binary = '';
    const chunk = 8192;
    for (let i = 0; i < bytes.length; i += chunk) {
      binary += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
    }
    const data_b64 = btoa(binary);
    if (isCapsuleBin) {
      const capRes = await callRpc('restoreTravelCapsule', { data_b64, passphrase });
      if (capRes && capRes.status === 'ok') {
        showToast(capRes.message || '✓ Restored Travel & Encrypted Capsule!', 'success');
        if (state.currentRoute !== 'backup' && state.cardPopup?.active && state.cardPopup.cardId === 'backup-main') {
          await fetchRouteData('backup', { silent: true });
        }
        await fetchRouteData(state.currentRoute, { silent: true });
        renderContentArea();
      } else if (capRes?.status !== 'busy') {
        showToast(capRes?.message || 'Could not restore Travel Capsule. Verify passphrase.', 'error');
      }
      return;
    }
    let res = await callRpc('uploadBackup', { filename: file.name, data_b64, passphrase });
    if (res && res.needs_passphrase) {
      const retryPass = await showCockpitPrompt(
        `"${file.name}" is passphrase-encrypted. Enter the decryption passphrase:`,
        '',
        { title: '🔓 Decrypt Encrypted Backup Snapshot', placeholder: 'Enter backup decryption passphrase', okText: '🔓 Decrypt & Upload', secret: true }
      );
      if (retryPass === null) return;
      res = await callRpc('uploadBackup', { filename: file.name, data_b64, passphrase: stripInvisibleChars(retryPass) });
    }
    if (res && res.status === 'ok') {
      showToast(`✓ ${res.message || `Uploaded ${res.filename} (${formatBytes(res.size)})!`}`, 'success');
      await fetchRouteData('backup', { silent: true });
      if (state.activeRoute === 'backup' || (state.cardPopup?.active && state.cardPopup.cardId === 'backup-main')) {
        renderContentArea();
      }
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Invalid or corrupted snapshot archive. Please select a valid .tar.gz, .tar.gz.enc, .tgz, .bak, or .bin file under 8 MB (.tar.gz / .bin).', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Backup upload failed'), 'error');
  }
}
window.uploadBackupFile = uploadBackupFile;

// Delete Backup Snapshot from Router Flash
export async function deleteBackup(filename) {
  if (!filename) return;
  if (!(await showCockpitConfirm(`Delete backup snapshot "${filename}" from router flash storage?`, { title: '🗑️ Delete Backup Snapshot', confirmText: 'Delete', danger: true }))) return;
  try {
    const res = await callRpc('deleteBackup', { filename });
    if (res && res.status === 'ok') {
      showToast(`🗑️ Deleted snapshot ${filename}.`, 'info');
      await fetchRouteData('backup', { silent: true });
      if (state.cardPopup?.active && state.cardPopup.cardId === 'backup-main') {
        renderContentArea();
      }
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not delete backup.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Failed to delete backup'), 'error');
  }
}
window.deleteBackup = deleteBackup;

// Toggle Inbound WireGuard Server
export async function toggleServer() {
  return toggleHudWgServer();
}

// Save Inbound WireGuard Server Settings (Routing Mode, Client DNS, Keepalive, Custom DDNS, Port)
export async function saveServerConfig() {
  const routingEl = getActiveEl('srv-select-routing');
  const dnsEl = getActiveEl('srv-input-dns');
  const kaEl = getActiveEl('srv-input-keepalive');
  const epEl = getActiveEl('srv-input-endpoint');
  const portEl = getActiveEl('srv-input-port');
  const ddnsEnEl = getActiveEl('srv-chk-ddns-enabled');
  const ddnsProvEl = getActiveEl('srv-select-ddns-provider');
  const ddnsDomEl = getActiveEl('srv-input-ddns-domain');
  const ddnsTokEl = getActiveEl('srv-input-ddns-token');

  const routing = routingEl?.value || 'full';
  const client_dns = stripInvisibleChars(dnsEl?.value) || getDynamicServerDefaultDns();
  const keepalive = stripInvisibleChars(kaEl?.value) || String(COCKPIT_DEFAULTS.KEEPALIVE);
  const custom_endpoint = stripInvisibleChars(epEl?.value) || '';
  const port = stripInvisibleChars(portEl?.value) || String(COCKPIT_DEFAULTS.SERVER_PORT);
  const ddns_enabled = ddnsEnEl ? Boolean(ddnsEnEl.checked) : Boolean(state.server?.ddns?.enabled);
  const ddns_provider = ddnsProvEl?.value || state.server?.ddns?.provider || 'duckdns';
  const ddns_domain = ddnsDomEl ? stripInvisibleChars(ddnsDomEl.value) : (state.server?.ddns?.domain || '');
  const ddns_token = ddnsTokEl ? stripInvisibleChars(ddnsTokEl.value) : '';

  const vDns = validateFieldValue('ipv4_list', client_dns, { required: true, label: 'Client DNS Servers' });
  if (!vDns.ok) {
    markInputInvalid(dnsEl, vDns.error);
    return false;
  }
  const vKa = validateFieldValue('int_range', keepalive, { required: true, min: 0, max: 120, label: 'Persistent Keepalive' });
  if (!vKa.ok) {
    markInputInvalid(kaEl, vKa.error);
    return false;
  }
  if (custom_endpoint) {
    const vEp = validateFieldValue('hostname_or_ip', custom_endpoint, { required: false, label: 'Public DDNS / Endpoint' });
    if (!vEp.ok) {
      markInputInvalid(epEl, vEp.error);
      return false;
    }
  }
  const vPort = validateFieldValue('port', port, { required: true, label: 'Server UDP Listen Port' });
  if (!vPort.ok) {
    markInputInvalid(portEl, vPort.error);
    return false;
  }

  const prevSnap = {
    routing: state.server?.routing || 'full',
    client_dns: state.server?.client_dns || getDynamicServerDefaultDns(),
    keepalive: String(state.server?.keepalive ?? COCKPIT_DEFAULTS.KEEPALIVE),
    custom_endpoint: state.server?.custom_endpoint || '',
    port: String(state.server?.port || COCKPIT_DEFAULTS.SERVER_PORT),
    ddns_enabled: Boolean(state.server?.ddns?.enabled),
    ddns_provider: state.server?.ddns?.provider || 'duckdns',
    ddns_domain: state.server?.ddns?.domain || ''
  };

  if (isAwayModeActive()) {
    const ok = await confirmAwayModeChange(
      `Save Inbound Server Settings (UDP Port ${vPort.value}, Routing: ${routing})`,
      'Updating Inbound Server port, DNS, or routing mode will restart wgserver if the port changed and may interrupt active remote peers.'
    );
    if (!ok) return false;
  }

  showFlightProgressModal('Saving Inbound Server Settings...', 'Updating Inbound Server (WireGuard®) configuration & synchronizing client profiles — please wait...', 0);
  try {
    const res = await callRpc('configureServer', {
      routing,
      client_dns: vDns.value,
      keepalive: String(vKa.value),
      custom_endpoint,
      port: String(vPort.value),
      ddns_enabled,
      ddns_provider,
      ddns_domain,
      ddns_token
    });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Inbound Server Configuration', () => callRpc('configureServer', prevSnap));
      }
      state.server = Object.assign({}, state.server, res);
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderContentArea();
      showToast('✓ Inbound Server settings saved and client .conf profiles synchronized!', 'success');
      return true;
    } else {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not update Inbound Server settings.', 'error');
      }
      return false;
    }
  } catch (e) {
    showToast(formatUserError(e, 'Failed to save server settings'), 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.saveServerConfig = saveServerConfig;

// Add Server Client Peer (supports Site-to-Site subnet & temporary guest expiration)
export async function addServerClient() {
  const input = getActiveEl('new-client-name');
  if (!input) return false;
  const rawName = input.value.trim();
  const vName = validateFieldValue('peer_name', rawName, { required: true, label: 'Client Peer Name' });
  if (!vName.ok) {
    markInputInvalid(input, vName.error);
    return false;
  }
  const val = vName.value;
  const subInput = getActiveEl('new-client-subnet');
  const expSelect = getActiveEl('new-client-expiry');
  const remoteSubnet = subInput ? subInput.value.trim() : '';
  if (remoteSubnet) {
    const vSub = validateFieldValue('ipv4_or_cidr', remoteSubnet, { required: false, label: 'Site-to-Site Remote Subnet' });
    if (!vSub.ok) {
      markInputInvalid(subInput, vSub.error);
      return false;
    }
  }
  if (state.serverClientCreating) return false;
  state.serverClientCreating = true;
  const expireDays = expSelect ? expSelect.value : '0';
  showFlightProgressModal(`Generating Peer Keys (${val})...`, 'Creating Curve25519 keypair, PresharedKey & QR profile — please wait...', 0);
  try {
    const res = await callRpc('addServerClient', {
      name: val,
      remote_subnet: remoteSubnet,
      expire_days: String(expireDays || '0')
    });
    if (res && res.status === 'ok') {
      input.value = '';
      if (subInput) subInput.value = '';
      if (expSelect) expSelect.value = '0';
      state.serverClientCreating = false;
      await Promise.all([
        fetchRouteData('server-mode', { silent: true }),
        refreshTelemetry({ force: true })
      ]);
      renderContentArea();
      hideFlightProgressModal();
      openClientModal(val);
      return true;
    }
    if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not add client peer.', 'error');
    }
    return false;
  } catch (e) {
    showToast('Failed to add client device: ' + e.message, 'error');
    return false;
  } finally {
    state.serverClientCreating = false;
    hideFlightProgressModal();
  }
}

export async function toggleServerClientState(name) {
  if (!name) return;
  const peer = (state.server?.clients || []).find(c => c.name === name);
  const isPausing = !peer || peer.enabled !== false;
  if (isPausing) {
    if (isAwayModeActive()) {
      const awayOk = await confirmAwayModeChange(
        `Pause Inbound Client Peer "${name}"`,
        `Pausing "${name}" immediately removes its public key from the live wgserver interface. If you are currently connected via "${name}", your remote session will drop.`
      );
      if (!awayOk) return;
    } else {
      const pauseOk = await showCockpitConfirm(
        `Pause access for Inbound Server peer "${name}"?\n\nThis immediately disables VPN access for "${name}" until resumed (keys and QR code are preserved).`,
        { title: `⏸️ Pause Client Peer (${name})`, confirmText: 'Pause Peer', danger: true }
      );
      if (!pauseOk) return;
    }
  }
  await runCockpitRpc('toggleServerClient', { name, mode: 'toggle' }, {
    lockKey: `toggleServerClient:${name}`,
    successMsg: (res) => res.message || `Updated client ${name}`,
    errorMsg: 'Could not toggle client state.',
    errorPrefix: 'Failed to toggle client',
    onSuccess: () => fetchRouteData('server-mode')
  });
}
window.toggleServerClientState = toggleServerClientState;

export async function editServerClientMeta(name, currentSubnet) {
  if (!name) return;
  const exRemoteCidr = getDynamicRemoteLanSubnetExample();
  const newSub = await showCockpitPrompt(
    `Site-to-Site Remote LAN CIDR for '${name}' (e.g. ${exRemoteCidr}, or leave blank for standard single-device /32):`,
    currentSubnet || '',
    { title: `🏢 Site-to-Site Subnet (${name})`, placeholder: `e.g. ${exRemoteCidr} or blank`, okText: 'Next' }
  );
  if (newSub === null) return;
  if (newSub.trim() && newSub.trim() !== 'none') {
    const vSub = validateFieldValue('ipv4_or_cidr', newSub.trim(), { required: false, label: 'Remote LAN CIDR' });
    if (!vSub.ok) {
      showToast('⚠️ ' + vSub.error, 'error');
      return;
    }
  }
  const newExp = await showCockpitPrompt(
    `Access Expiration in Days for '${name}' (enter 0 for Never, 1 for 24h, 7 for 7 days, 30 for 30 days, or 'keep' to leave unchanged):`,
    'keep',
    { title: `⏱️ Peer Access Expiration (${name})`, placeholder: 'keep, 0, 1, 7, 30, 90', okText: 'Save Peer' }
  );
  if (newExp === null) return;
  const cleanExp = newExp.trim().toLowerCase() || 'keep';
  if (cleanExp !== 'keep' && (!/^\d+$/.test(cleanExp) || Number(cleanExp) > 3650)) {
    showToast(`⚠️ Invalid expiration "${newExp.trim()}". Enter 'keep', 0 (Never), or 1–3650 days.`, 'error');
    return;
  }
  await runCockpitRpc('updateServerClient', {
    name,
    remote_subnet: newSub.trim() || 'none',
    expire_days: cleanExp
  }, {
    lockKey: `updateServerClient:${name}`,
    successMsg: (res) => res.message || `Updated ${name} settings.`,
    errorMsg: `Invalid value. Expiration must be 'keep', 0 (Never), or 1–3650 days; Remote LAN CIDR must be e.g. ${exRemoteCidr} or blank.`,
    errorPrefix: 'Failed to update client',
    onSuccess: () => fetchRouteData('server-mode')
  });
}
window.editServerClientMeta = editServerClientMeta;

export async function quickPeerExpiryUI(name, currentSubnet) {
  if (!name) return;
  const newExp = await showCockpitPrompt(
    `Set or extend access expiration for peer '${name}':\n\n• Enter 0 for Never Expires (Permanent)\n• Enter 1 for +24 Hours (Guest)\n• Enter 7 for +7 Days\n• Enter 30 for +30 Days\n• Enter 90 for +90 Days`,
    '30',
    { title: `⏱️ Renew / Set Peer Expiration (${name})`, placeholder: '0 (Never), 1, 7, 30, 90, or 1–3650 days', okText: 'Update Expiration' }
  );
  if (newExp === null) return;
  const cleanExp = newExp.trim().toLowerCase();
  if (!/^\d+$/.test(cleanExp) || Number(cleanExp) > 3650) {
    showToast(`⚠️ Invalid expiration "${newExp.trim()}". Enter 0 (Never) or 1–3650 days.`, 'error');
    return;
  }
  try {
    const res = await callRpc('updateServerClient', {
      name,
      remote_subnet: (currentSubnet && currentSubnet.trim()) ? currentSubnet.trim() : 'none',
      expire_days: cleanExp
    });
    if (res && res.status === 'ok') {
      showToast(Number(cleanExp) === 0 ? `✓ Peer '${name}' set to Never Expire.` : `✓ Peer '${name}' expiration set to ${cleanExp} day(s) from now.`, 'success');
      await fetchRouteData('server-mode');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not update peer expiration.', 'error');
    }
  } catch (e) {
    showToast('Failed to update peer expiration: ' + e.message, 'error');
  }
}
window.quickPeerExpiryUI = quickPeerExpiryUI;

export function openPauseVpnModal() {
  state.pauseVpnModal = { open: true };
  renderContentArea();
}
window.openPauseVpnModal = openPauseVpnModal;

export function closePauseVpnModal() {
  state.pauseVpnModal = null;
  renderContentArea();
}
window.closePauseVpnModal = closePauseVpnModal;

export async function triggerPauseVpn(minutes) {
  const mins = Number(minutes || 0);
  state.pauseVpnModal = null;
  renderContentArea();
  showFlightProgressModal(
    mins > 0 ? `Pausing VPN for ${mins} Minutes...` : 'Resuming VPN Tunnel...',
    mins > 0 ? 'Disconnecting outbound tunnel & arming auto-resume timer...' : 'Reconnecting encrypted VPN tunnel now...',
    0
  );
  try {
    const res = await callRpc('pauseVpn', { minutes: mins });
    if (res && res.status === 'ok') {
      state.status.paused_until = Number(res.paused_until || 0);
      state.status.paused_remaining = Number(res.paused_remaining ?? (mins > 0 ? mins * 60 : 0));
      await waitForRouterOperationComplete({ expectConnected: mins === 0, minWaitMs: 800, maxWaitMs: 15000 });
      await refreshTelemetry({ force: true });
      showToast(res.message || (mins > 0 ? `⏸️ VPN paused for ${mins} minutes.` : '▶️ Resuming VPN tunnel...'), 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not update VPN pause state.', 'error');
    }
  } catch (e) {
    showToast('VPN pause/resume error: ' + e.message, 'error');
  } finally {
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.triggerPauseVpn = triggerPauseVpn;

export async function syncDdnsEndpointNow() {
  try {
    showToast('🔄 Checking DDNS endpoint A record...', 'info');
    const res = await callRpc('syncDdnsEndpoint');
    if (res && res.status === 'ok') {
      showToast(res.message || 'DDNS endpoint checked.', res.changed ? 'success' : 'info');
      refreshTelemetry();
    } else {
      showToast(res?.message || 'Could not resolve DDNS endpoint.', 'warning');
    }
  } catch (e) {
    showToast('DDNS sync failed: ' + e.message, 'error');
  }
}
window.syncDdnsEndpointNow = syncDdnsEndpointNow;

export async function rotateKeysNowUI() {
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange('Rotate Curve25519 WireGuard Keypair Now', 'Rotating the tunnel private/public keypair may reconnect the active VPN tunnel.'))) return;
  }
  try {
    showToast('🔑 Rotating / staging fresh Curve25519 keypair...', 'info');
    const res = await callRpc('rotateKeysNow');
    if (res && res.status === 'ok') {
      showToast(res.message || 'Key rotation completed!', 'success');
      if (state.currentRoute === 'settings') fetchRouteData('settings');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Key rotation failed.', 'error');
    }
  } catch (e) {
    showToast('Key rotation error: ' + e.message, 'error');
  }
}
window.rotateKeysNowUI = rotateKeysNowUI;

export async function clearRecentDestinationsUI() {
  const ok = await showCockpitConfirm(
    'Clear your entire Recent Destinations flight history? Saved custom aliases and presets will not be affected.',
    { title: '🧹 Clear Recent Destinations History', confirmText: 'Clear History', danger: true }
  );
  if (!ok) return;
  try {
    const res = await callRpc('clearRecentDestinations');
    if (res && res.status === 'ok') {
      state.recentDestinations = [];
      if (state.status) state.status.recent_destinations = [];
      showToast('🧹 Cleared recent destinations history.', 'info');
      renderContentArea();
    }
  } catch (e) {
    showToast('Could not clear recent destinations: ' + e.message, 'error');
  }
}
window.clearRecentDestinationsUI = clearRecentDestinationsUI;

export async function pruneLogsUI(target = 'all') {
  const ok = await showCockpitConfirm(
    target === 'all'
      ? 'Clear all WGOPilot diagnostic and incident stream logs now? This cannot be undone.'
      : 'Prune old WGOPilot diagnostic logs according to retention settings?',
    { title: '🧹 Clear Diagnostic Logs', confirmText: 'Clear Logs', danger: true }
  );
  if (!ok) return;
  try {
    const res = await callRpc('pruneLogs', { target });
    if (res && res.status === 'ok') {
      showToast(res.message || '🧹 WGOPilot logs cleared!', 'success');
      if (state.currentRoute === 'diagnostics') await fetchRouteData('diagnostics');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not clear logs.', 'error');
    }
  } catch (e) {
    showToast('Log prune error: ' + e.message, 'error');
  }
}
window.pruneLogsUI = pruneLogsUI;

export async function saveLogRetentionUI(val) {
  if (!val) return;
  await applySetting('LOG_RETENTION', val);
  await callRpc('pruneLogs', { target: 'retention' }).catch(() => null);
}
window.saveLogRetentionUI = saveLogRetentionUI;

export async function vaultActionUI(provider, action, value = '', syncConfigs = '1') {
  if (!provider || !action) return false;
  const tokMeta = getProviderTokenPromptMeta(provider);
  if (action.startsWith('delete_') && !(await showCockpitConfirm(`Remove stored ${action === 'delete_token' ? tokMeta.fullLabel : 'tunnel private key'} for ${provider.toUpperCase()} from the encrypted Hardware Vault?`, { title: '🗑️ Remove Vault Credential', confirmText: 'Remove', danger: true }))) {
    return false;
  }
  showFlightProgressModal(`Updating Hardware Vault (${provider.toUpperCase()})...`, 'Encrypting & synchronizing credentials in AES-256 Vault — please wait...', 0);
  try {
    const actionLabelMap = {
      validate_token: `Validating ${tokMeta.shortLabel}`,
      replace_token: `Saving ${tokMeta.shortLabel}`,
      delete_token: `Removing ${tokMeta.shortLabel}`,
      validate_key: 'Validating tunnel private key',
      replace_key: 'Saving tunnel private key',
      delete_key: 'Removing tunnel private key'
    };
    const actionLabel = actionLabelMap[action] || action.replace('_', ' ');
    showToast(`🔐 ${actionLabel} for ${provider.toUpperCase()}...`, 'info');
    const res = await callRpc('vaultAction', { provider, action, secret: String(value || ''), value: String(value || ''), sync_configs: String(syncConfigs) });
    const ok = Boolean(res && res.status === 'ok');
    if (ok) {
      showToast(`✅ ${res.message || 'Vault action succeeded.'}`, 'success');
    } else if (res?.status !== 'busy') {
      showToast(`⚠️ ${res?.message || 'Validation or vault update failed.'}`, 'error');
    }
    const [vRes] = await Promise.all([
      callRpc('getVaultStatus').catch(() => null),
      refreshTelemetry({ force: true }).catch(() => null)
    ]);
    if (vRes) state.vaultStatus = vRes;
    updateTelemetryUI();
    renderContentArea();
    return ok;
  } catch (e) {
    showToast(formatUserError(e, 'Vault action failed'), 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.vaultActionUI = vaultActionUI;

export async function promptReplaceVaultSecret(provider, label, secretType = 'key') {
  const isTok = secretType === 'token';
  const tokMeta = getProviderTokenPromptMeta(provider);
  const res = await showCockpitPrompt(
    isTok
      ? `Enter your ${tokMeta.fullLabel} for ${label}. It will be encrypted with AES-256-CBC in /etc/wgopilot/vault (0600 permissions) and never displayed in plaintext:`
      : `Enter new 44-character Curve25519 Private Key for ${label}. It will be validated for cryptographic format and encrypted with AES-256-CBC in /etc/wgopilot/vault:`,
    '',
    {
      title: isTok ? `🔑 Store ${tokMeta.shortLabel} — ${label}` : `🔐 Store Private Key — ${label}`,
      placeholder: isTok ? tokMeta.placeholder : '44-character base64 PrivateKey (ends with =)',
      okText: 'Encrypt & Save',
      secret: true,
      checkboxLabel: isTok ? '' : `Also update saved ${label} .conf profiles on router with this key & validate Peer PublicKeys`,
      checkboxDefault: true,
      returnObject: true
    }
  );
  if (!res || res.value === null) return;
  const clean = String(res.value || '').trim();
  const v = isTok
    ? validateProviderTokenInput(provider, clean, `${label} ${tokMeta.fullLabel}`)
    : validateFieldValue('wg_key', clean, { required: true, label: `${label} Tunnel Private Key` });
  if (!v.ok) {
    showToast('⚠️ ' + v.error, 'error');
    return;
  }
  vaultActionUI(provider, isTok ? 'replace_token' : 'replace_key', v.value, res.checked ? '1' : '0');
}
window.promptReplaceVaultSecret = promptReplaceVaultSecret;

export async function saveRemoteGuardUI(overrides = {}) {
  const curRg = state.server?.remote_guard || {};
  const enabled = overrides.enabled !== undefined ? !!overrides.enabled : !!curRg.enabled;
  const fbInput = getActiveEl('rg-input-fallback-port');
  const priInput = getActiveEl('rg-input-primary-port');
  const fallback_port = overrides.fallback_port !== undefined
    ? String(overrides.fallback_port)
    : (fbInput ? fbInput.value.trim() : String(curRg.fallback_port ?? 443));
  const upnp = overrides.upnp !== undefined
    ? !!overrides.upnp
    : (getActiveEl('rg-chk-upnp') ? getActiveEl('rg-chk-upnp').checked : (curRg.upnp !== false));
  const mesh_failover = overrides.mesh_failover !== undefined
    ? String(overrides.mesh_failover)
    : (getActiveEl('rg-sel-mesh-failover')?.value || curRg.mesh_failover || 'auto');
  const primary_port = overrides.primary_port !== undefined
    ? String(overrides.primary_port)
    : (priInput ? priInput.value.trim() : String(state.server?.port || COCKPIT_DEFAULTS.SERVER_PORT));

  // Validate Primary UDP Port (1..65535) and Fallback Port (0 or 1..65535)
  const vPri = validateFieldValue('port', primary_port, { required: true, label: 'Primary WireGuard® UDP Port' });
  if (!vPri.ok) {
    markInputInvalid(priInput, vPri.error);
    return false;
  }
  const vFb = validateFieldValue('int_range', fallback_port, { required: true, min: 0, max: 65535, label: 'Fallback Port' });
  if (!vFb.ok) {
    markInputInvalid(fbInput, vFb.error);
    return false;
  }

  const wasArmed = !!(curRg.enabled || state.status?.remote_guard_enabled);
  if (wasArmed && !enabled) {
    const disarmOk = await showCockpitConfirm(
      'Disarm Remote Management Guard (Away Mode)?\n\nTurning off Away Mode disables the 5-minute Inbound Server self-healing Autopilot monitor, fallback UDP port redirect, and remote change warnings.',
      { title: '🛫 Disarm Away Mode (Remote Guard)?', confirmText: 'Disarm Away Mode', danger: true }
    );
    if (!disarmOk) {
      renderContentArea();
      return false;
    }
  }

  const prevSnap = {
    enabled: curRg.enabled ? '1' : '0',
    fallback_port: String(curRg.fallback_port ?? COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT),
    upnp: (curRg.upnp !== false) ? '1' : '0',
    mesh_mode: String(curRg.mesh_failover || 'auto'),
    mesh_failover: String(curRg.mesh_failover || 'auto'),
    primary_port: String(state.server?.port || COCKPIT_DEFAULTS.SERVER_PORT)
  };

  showFlightProgressModal('Updating Remote Management Guard...', 'Synchronizing Away-Mode anti-lockout & fallback port rules — please wait...', 0);
  try {
    const res = await callRpc('saveRemoteGuard', {
      enabled: enabled ? '1' : '0',
      fallback_port: String(vFb.value),
      upnp: upnp ? '1' : '0',
      mesh_mode: String(mesh_failover),
      mesh_failover: String(mesh_failover),
      primary_port: String(vPri.value)
    });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Remote Management Guard', () => callRpc('saveRemoteGuard', prevSnap));
      }
      state.server = Object.assign({}, state.server, res);
      state.status.remote_guard_enabled = enabled;
      if (state.server?.remote_guard) {
        state.server.remote_guard.enabled = enabled;
      }
      if (state.notifications?.config) {
        state.notifications.config.remote_guard_enabled = enabled;
      }
      await refreshTelemetry({ force: true });
      updateTelemetryUI();
      renderContentArea();
      showToast(enabled ? '🛫 Remote Management Guard (Away Mode) ARMED!' : '⚪ Remote Management Guard (Away Mode) updated.', 'success');
      return true;
    } else {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not update Remote Management Guard.', 'error');
      }
      return false;
    }
  } catch (e) {
    showToast(formatUserError(e, 'Remote Management Guard error'), 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.saveRemoteGuardUI = saveRemoteGuardUI;

export async function manageMeshPkg(pkg, action) {
  if (!pkg || !action) return;
  const pkgLabel = pkg === 'tailscale' ? 'Tailscale®' : 'ZeroTier®';
  if (action === 'install' && !(await showCockpitConfirm(`Install and start ${pkgLabel} on your router via package manager (apk/opkg)?`, { title: `📦 Install ${pkgLabel}`, confirmText: 'Install & Start' }))) {
    return;
  }
  if (action === 'remove') {
    const preservedKey = pkg === 'tailscale' ? 'tailscale_auth_key' : 'ZEROTIER_NETWORK_ID';
    if (!(await showCockpitConfirm(`Uninstall ${pkgLabel} from your router to reclaim flash storage?\n\nYour saved ${preservedKey} is preserved unless cleared in Settings/Vault.`, { title: `🗑️ Uninstall ${pkgLabel}`, confirmText: 'Uninstall', danger: true }))) {
      return;
    }
  }
  try {
    showToast(`⏳ Running ${action} for ${pkg}...`, 'info');
    let res = await callAsyncRpc('manageMeshPackage', { pkg, action }).catch(e => ({ error: e }));
    const isTimeout = res?.error?.message?.includes('timeout') || res?.error?.message?.includes('Gateway') || (!res || res.error);
    if (isTimeout && action === 'install') {
      const ok = await recoverPackageInstallTimeout((settings, status) => {
        return Boolean(settings?.status === 'ok' || status?.status === 'ok');
      });
      if (ok) {
        res = { status: 'ok', message: `${pkgLabel} installed successfully!` };
      }
    }
    if (res && res.status === 'ok') {
      showToast(`✅ ${res.message || `${pkg} ${action} complete!`}`, 'success');
      await fetchRouteData('server-mode');
    } else if (res?.status !== 'busy') {
      showToast(`⚠️ ${res?.message || res?.error?.message || `Could not ${action} ${pkg}.`}`, 'error');
    }
  } catch (e) {
    showToast(`Mesh package error: ${e.message}`, 'error');
  }
}
window.manageMeshPkg = manageMeshPkg;

export async function downloadComplianceReport() {
  let rep = state.complianceReport;
  if (!rep || (!rep.report_text && !Array.isArray(rep.controls))) {
    try {
      showToast('⏳ Loading Enterprise Security & Compliance Report...', 'info');
      const compRes = await callRpc('getComplianceReport');
      if (compRes && compRes.status === 'ok') {
        state.complianceReport = compRes;
        rep = compRes;
        renderContentArea();
      }
    } catch (e) {
      showToast('Failed to load compliance report: ' + e.message, 'error');
      return;
    }
  }
  if (!rep || (!rep.report_text && !Array.isArray(rep.controls))) {
    showToast('Could not load compliance report from router.', 'warning');
    return;
  }
  let text = rep.report_text || '';
  if (!text.includes('\n') && Array.isArray(rep.controls)) {
    const lines = [
      '======================================================',
      '  WGOPILOT™ ENTERPRISE SECURITY & COMPLIANCE REPORT',
      '======================================================',
      `Generated : ${rep.generated_at || new Date().toISOString()}`,
      `Hardware  : ${rep.board || 'Router'}`,
      `Interface : ${rep.interface || 'wgopilot'}`,
      `Score     : ${rep.passed ?? 0}/${rep.total ?? 10} Controls Passed (Grade: ${rep.grade || 'A+'})`,
      '------------------------------------------------------'
    ];
    rep.controls.forEach((c, idx) => {
      const num = String(c.id || idx + 1).padStart(2, '0');
      lines.push(`[${c.ok ? 'PASS' : 'WARN'}] ${num}. ${c.name}`);
      lines.push(`       └─ ${c.detail}`);
    });
    lines.push('======================================================');
    text = lines.join('\r\n') + '\r\n';
  } else {
    text = text.replace(/\r?\n/g, '\r\n');
    if (!text.endsWith('\r\n')) text += '\r\n';
  }
  downloadBlobFile(`wgopilot-compliance-report-${new Date().toISOString().slice(0, 10)}.txt`, text, 'text/plain;charset=utf-8', 0);
  showToast('✓ Downloaded Enterprise Security & Compliance Report!', 'success');
}
window.downloadComplianceReport = downloadComplianceReport;

export async function copyPrometheusMetrics() {
  let txt = state.metricsData?.prometheus_text || '';
  if (!txt) {
    try {
      showToast('⏳ Fetching Prometheus metrics from router...', 'info');
      const metRes = await callRpc('getMetrics');
      if (metRes && metRes.status === 'ok') {
        state.metricsData = metRes;
        txt = metRes.prometheus_text || '';
        renderContentArea();
      }
    } catch (e) {
      showToast('Failed to fetch Prometheus metrics: ' + e.message, 'error');
      return;
    }
  }
  if (!txt) {
    showToast('No Prometheus metrics available to copy.', 'warning');
    return;
  }
  if (typeof window.copyTextToClipboard === 'function') {
    window.copyTextToClipboard(txt, '✓ Copied Prometheus metrics to clipboard!');
  }
}
window.copyPrometheusMetrics = copyPrometheusMetrics;

// Remove Server Client Peer
export async function removeServerClient(name) {
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange(
      `Revoke Inbound Client Peer "${name}"`,
      `Revoking "${name}" permanently removes its keys and immediately drops its tunnel. If you are currently connected via "${name}", your remote session will drop.`
    ))) return;
  } else if (!(await showCockpitConfirm(`Revoke and remove client peer '${name}'?`, { title: '🗑️ Revoke Client Peer', confirmText: 'Revoke', danger: true }))) {
    return;
  }
  try {
    const res = await callRpc('removeServerClient', { name });
    if (res && res.status === 'busy') return;
    if (res && res.status === 'error') {
      showToast(res.message || 'Failed to revoke client peer.', 'error');
      return;
    }
    await Promise.all([
      fetchRouteData('server-mode', { silent: true }),
      refreshTelemetry({ force: true })
    ]);
    updateTelemetryUI();
    renderContentArea();
  } catch (e) {
    showToast('Failed to remove client: ' + e.message, 'error');
  }
}

export async function renameServerClientUI(oldName) {
  if (!oldName) return;
  const rawNew = await showCockpitPrompt(
    `Enter a new name for Inbound Server (WireGuard®) peer "${oldName}" (2–32 letters, numbers, hyphens, or underscores):`,
    oldName,
    { title: `✏️ Rename Client Peer ("${oldName}")`, placeholder: 'e.g. iphone-16, work-laptop', okText: '💾 Rename Peer' }
  );
  if (rawNew === null) return;
  const v = validateFieldValue('peer_name', rawNew.trim(), { required: true, label: 'Client Peer Name' });
  if (!v.ok) {
    showToast('⚠️ ' + v.error, 'error');
    return;
  }
  if (v.value === oldName) return;
  try {
    const res = await callRpc('renameServerClient', { old_name: oldName, new_name: v.value });
    if (res && res.status === 'ok') {
      showToast(res.message || `✓ Renamed client peer "${oldName}" to "${v.value}"!`, 'success');
      await fetchRouteData('server-mode');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not rename client peer.', 'error');
    }
  } catch (e) {
    showToast('Failed to rename client peer: ' + e.message, 'error');
  }
}
window.renameServerClientUI = renameServerClientUI;

// Open Client QR & Config Modal
export async function toggleOvpnTravelServerUI() {
  const isAct = Boolean(state.server?.ovpn_server_active || state.status?.ovpn_server_active);
  const ovpnTcpPort = Number(state.server?.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
  const ovpnUdpPort = Number(state.server?.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
  if (isAwayModeActive()) {
    if (!(await confirmAwayModeChange(
      isAct ? 'Stop Inbound OpenVPN® Travel Server' : 'Start Inbound OpenVPN® Travel Server',
      isAct
        ? `Stopping the OpenVPN® Travel Server will immediately disconnect any remote phones or laptops connected via TCP :${ovpnTcpPort} or UDP :${ovpnUdpPort}.`
        : `Starting the Dual-Protocol OpenVPN® Travel Server will configure inbound listeners on TCP :${ovpnTcpPort} & UDP :${ovpnUdpPort} and update router firewall rules.`
    ))) return;
  } else if (isAct) {
    const stopOk = await showCockpitConfirm(
      `Stop the Inbound OpenVPN® Travel Server?\n\nAny remote phones or laptops currently connected via OpenVPN® TCP :${ovpnTcpPort} or UDP :${ovpnUdpPort} will be disconnected until the server is started again.`,
      { title: '🛑 Stop Inbound OpenVPN® Travel Server', confirmText: 'Stop Travel Server', danger: true }
    );
    if (!stopOk) return;
  }
  showFlightProgressModal(isAct ? 'Stopping OpenVPN® Travel Server...' : 'Starting Dual-Protocol OpenVPN® Travel Server...', `Configuring Stealth TCP :${ovpnTcpPort} & Fast UDP :${ovpnUdpPort} travel listeners and firewall rules...`, 100);
  try {
    const res = await callRpc('toggleServer', { protocol: 'ovpn' });
    if (res && res.status === 'ok') {
      const [sRes] = await Promise.all([
        callRpc('getServerStatus').catch(() => null),
        refreshTelemetry({ force: true })
      ]);
      if (sRes && sRes.status === 'ok') state.server = sRes;
      updateTelemetryUI();
      renderContentArea();
      showToast(res.message || 'OpenVPN® Travel Server updated!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not toggle OpenVPN® Travel Server.', 'error');
    }
  } catch (e) {
    showToast('Error: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.toggleOvpnTravelServerUI = toggleOvpnTravelServerUI;

export async function runInboundDoorsSelfTestUI() {
  showFlightProgressModal('Verifying All 4 Inbound Travel Doors...', 'Inspecting sockets, firewall redirect/accept rules, and LAN forwarding...', 100);
  try {
    const res = await callRpc('testInboundDoors');
    const srvPort = Number(state.server?.port) || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821);
    const rawFb = state.server?.remote_guard?.fallback_port;
    const fbPort = (rawFb !== undefined && rawFb !== null && rawFb !== '')
      ? Number(rawFb)
      : (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const fbDoorLabel = (Number.isFinite(fbPort) && fbPort > 0)
      ? `Door 2: WireGuard® Stealth UDP :${fbPort}`
      : 'Door 2: WireGuard® Stealth UDP (fallback port off)';
    const ovpnTcpPort = Number(state.server?.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const ovpnUdpPort = Number(state.server?.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
    const defaultDoors = [
      { id: 'door1', label: `Door 1: WireGuard® Primary UDP :${srvPort}`, proto: 'UDP', port: srvPort },
      { id: 'door2', label: fbDoorLabel, proto: 'UDP', port: Number.isFinite(fbPort) ? fbPort : 0 },
      { id: 'door3', label: `Door 3: OpenVPN® Stealth TCP :${ovpnTcpPort}`, proto: 'TCP', port: ovpnTcpPort },
      { id: 'door4', label: `Door 4: OpenVPN® Fast UDP :${ovpnUdpPort}`, proto: 'UDP', port: ovpnUdpPort }
    ];
    const rawDoors = Array.isArray(res?.doors) && res.doors.length > 0 ? res.doors : defaultDoors;
    const normDoors = defaultDoors.map((d, idx) => {
      const m = rawDoors[idx] || {};
      const sockOk = Boolean(m.socket_ok ?? m.listening ?? m.active ?? m.ready);
      const fwOk = Boolean(m.firewall_ok ?? m.fw_ok ?? m.rule_ok ?? m.ready);
      const rtOk = Boolean(m.routing_ok ?? m.forward_ok ?? m.route_ok ?? true);
      const isReady = Boolean(m.ready ?? (sockOk && fwOk && rtOk));
      return {
        label: m.label || m.name || d.label,
        ready: isReady,
        socket_ok: sockOk,
        firewall_ok: fwOk,
        routing_ok: rtOk,
        detail: m.detail || m.note || m.status_text || ''
      };
    });
    const readyCount = Number(res?.ready_count ?? normDoors.filter(d => d.ready).length);
    const totalCount = Number(res?.total_count ?? normDoors.length);
    const summaryText = res?.summary || `${readyCount}/${totalCount} Inbound Travel Doors Ready`;
    showToast(summaryText, readyCount === totalCount ? 'success' : 'info');
    const box = (typeof getActiveEl === 'function' ? getActiveEl('server-doors-selftest-box') : null) || document.getElementById('server-doors-selftest-box');
    if (box) {
      box.style.display = 'block';
      box.innerHTML = `
        <div class="card" style="padding: 12px 16px; background: var(--bg-surface-recessed); border: 1.5px solid ${readyCount === totalCount ? 'rgba(16, 185, 129, 0.45)' : 'rgba(245, 158, 11, 0.45)'};">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: 10px;">
            <div style="font-size: 12.5px; font-weight: 800; color: var(--text-main);">
              🩺 Inbound Travel Doors Verification — <span style="color: ${readyCount === totalCount ? 'var(--status-emerald)' : 'var(--status-amber)'};">${escapeHtml(summaryText)}</span>
            </div>
            <button type="button" class="hud-toggle-btn" onclick="const b=document.getElementById('server-doors-selftest-box'); if(b) b.style.display='none';" style="font-size: 11px; padding: 3px 9px;">✕ Hide</button>
          </div>
          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(230px, 1fr)); gap: 8px;">
            ${normDoors.map(d => `
              <div style="padding: 9px 12px; border-radius: var(--radius-sm); background: rgba(255,255,255,0.03); border: 1px solid ${d.ready ? 'rgba(16, 185, 129, 0.35)' : 'rgba(245, 158, 11, 0.35)'};">
                <div style="display: flex; justify-content: space-between; align-items: center; gap: 6px; margin-bottom: 4px;">
                  <strong style="font-size: 11.5px; color: var(--text-main);">${escapeHtml(d.label)}</strong>
                  <span class="${d.ready ? 'badge-pass' : 'badge-warn'}" style="font-size: 9.5px;">${d.ready ? '🟢 READY' : '🟠 STANDBY'}</span>
                </div>
                <div style="font-size: 10.5px; color: var(--text-dim); font-family: var(--font-mono);">
                  Socket: ${d.socket_ok ? '✓' : '○'} • Firewall: ${d.firewall_ok ? '✓' : '○'} • Routing: ${d.routing_ok ? '✓' : '○'}
                </div>
                ${d.detail ? `<div style="font-size: 10.5px; color: var(--text-muted); margin-top: 3px;">${escapeHtml(d.detail)}</div>` : ''}
              </div>
            `).join('')}
          </div>
        </div>
      `;
    }
  } catch (e) {
    showToast('Failed to verify travel doors: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.runInboundDoorsSelfTestUI = runInboundDoorsSelfTestUI;

export async function openClientModal(name, format = 'wg') {
  const mySeq = (state._clientModalSeq = (state._clientModalSeq || 0) + 1);
  const fmt = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'awg', 'ovpn_tcp', 'ovpn_udp'].includes(format) ? format : 'wg';
  showFlightProgressModal(`Loading Client Profile (${name})...`, fmt.startsWith('ovpn') ? 'Generating self-contained OpenVPN® (.ovpn) travel profile — please wait...' : (fmt === 'awg' ? 'Generating AmneziaWG anti-DPI QR code & tunnel configuration — please wait...' : 'Generating QR code & tunnel configuration — please wait...'), 100);
  try {
    const res = await callRpc('getClientConf', { name, format: fmt });
    if (mySeq !== state._clientModalSeq) return;
    if (res && res.status === 'ok') {
      state.clientModal = {
        name: res.name,
        format: res.format || fmt,
        conf: res.conf,
        svg: res.svg
      };
      renderContentArea();
    } else {
      showToast(res?.message || 'Could not load client configuration. Ensure the VPN Server is running.', 'error');
    }
  } catch (e) {
    if (mySeq === state._clientModalSeq) {
      showToast('Failed to fetch client configuration: ' + e.message, 'error');
    }
  } finally {
    if (mySeq === state._clientModalSeq) {
      hideFlightProgressModal();
    }
  }
}

// Close Client Modal
export function closeClientModal() {
  state._clientModalSeq = (state._clientModalSeq || 0) + 1;
  state.clientModal = null;
  renderContentArea();
}

// Contextual Help Modal Handlers
export async function showHelpModal(topicKey) {
  if (isDiscreetModeActive()) {
    await showCockpitConfirm(
      'Standard router network interface (OpenWrt®), policy routing (Table 100), and ICMP/throughput diagnostics console.\n\nAll configuration files reside in /etc/config/network and /etc/config/firewall.',
      { title: '🖥️ System Administration Gateway — Reference', confirmText: 'Close', hideCancel: true }
    );
    return;
  }
  if (state.helpModal && state.helpModal !== topicKey) {
    const txtArea = document.getElementById('modal-note-text');
    const currentText = txtArea ? txtArea.value : '';
    const savedText = state.modalNote?.text || '';
    const prevTopic = state.modalNote?.topic || state.helpModal;
    if (prevTopic && currentText.trim() !== savedText.trim()) {
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in your Card Help note ("${prevTopic}").\n\nWould you like to save your note before switching topics?`,
        {
          title: '📝 Unsaved Card Help Note',
          confirmText: '💾 Save Note & Switch',
          cancelText: 'Don\'t Save & Switch',
          danger: false
        }
      );
      if (shouldSave) {
        await saveModalNote();
      }
    }
  }
  const docsReady = Object.keys(window.DOCS_TOPICS || {}).length > 0;
  if (!docsReady) {
    showFlightProgressModal('Loading Flight Manual & Notes...', 'Opening contextual help & personal logbook notes — please wait...', 100, { isPopupLoad: true });
  }
  try {
    await ensureDocsLoaded();
    state.helpModal = topicKey;
    state.modalNote = { topic: topicKey, text: '', mtime: 0 };
    renderContentArea();
    notifyPopupRenderComplete();
    callRpc('getNotes', { topic: topicKey }).then(res => {
      if (state.helpModal === topicKey) {
        state.modalNote.text = res?.note || '';
        state.modalNote.mtime = recordNoteMtime(topicKey, res?.mtime);
        const txt = document.getElementById('modal-note-text');
        if (txt && txt.value === '' && !txt.dataset.userEdited) {
          txt.value = state.modalNote.text;
          window.updateModalNoteCounter?.(txt);
        }
      }
    }).catch(() => {});
  } catch (e) {
    console.warn(e);
  } finally {
    notifyPopupRenderComplete();
  }
}

export async function saveModalNote() {
  const topic = state.modalNote.topic;
  if (!topic) return false;
  const txtArea = document.getElementById('modal-note-text');
  const text = txtArea ? txtArea.value : '';
  if (text.length > 65536) {
    await showCockpitConfirm(
      `Your note for "${topic}" is ${(text.length / 1024).toFixed(1)} / 64 KB (${text.length.toLocaleString()} characters), exceeding the 64 KB (65,536 characters) limit.\n\nPlease shorten the note before saving.`,
      { title: '⚠️ Note Size Limit Exceeded (64 KB Max)', confirmText: 'Understood', hideCancel: true, danger: true }
    );
    return false;
  }
  try {
    const outcome = await saveNoteWithConcurrency(topic, text, {
      baseMtimeOverride: state.modalNote?.mtime || getNoteBaseMtime(topic)
    });
    if (!outcome.ok) {
      if (outcome.conflict) {
        state.modalNote.mtime = getNoteBaseMtime(topic);
      } else if (!outcome.busy) {
        showToast(`Failed to save note: ${outcome.message}`, 'error');
      }
      return false;
    }
    state.modalNote.text = text;
    state.modalNote.mtime = getNoteBaseMtime(topic);
    showToast(`Note for "${topic}" saved to router!`, 'success');
    return true;
  } catch (e) {
    showToast(`Failed to save note: ${e.message}`, 'error');
    return false;
  }
}

export function closeHelpModal() {
  state.helpModal = null;
  renderContentArea();
  notifyPopupClosedComplete();
}

export async function selectWebDocTopic(topicKey) {
  if (state.currentRoute === 'help' && state.selectedWebDocTopic !== topicKey) {
    const ed = document.getElementById('doc-note-editor');
    const curDocNote = ed ? ed.value : (state.docNoteContent || '');
    const savedDocNote = state.docNoteContent || '';
    const prevTopic = state.selectedWebDocTopic || 'quick-start';
    if (curDocNote.trim() !== savedDocNote.trim()) {
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in your personal note for "${prevTopic}".\n\nWould you like to save your note before switching topics?`,
        {
          title: '📝 Unsaved Help Note',
          confirmText: '💾 Save Note & Switch',
          cancelText: 'Don\'t Save & Switch',
          danger: false
        }
      );
      if (shouldSave) {
        const savedOk = await saveDocNote();
        if (!savedOk) return;
      }
    }
  }
  state.selectedWebDocTopic = topicKey;
  state.docNoteContent = '';
  state.docNoteMtimeTopic = topicKey;
  state.docNoteMtime = 0;
  renderContentArea();
  try {
    const res = await callRpc('getNotes', { topic: topicKey });
    state.docNoteContent = res?.note || '';
    state.docNoteMtime = recordNoteMtime(topicKey, res?.mtime);
    const ed = document.getElementById('doc-note-editor');
    if (ed) ed.value = state.docNoteContent;
  } catch (e) {
    console.warn(e);
  }
}

export async function saveDocNote() {
  const topic = state.selectedWebDocTopic || 'quick-start';
  const ed = document.getElementById('doc-note-editor');
  const text = ed ? ed.value : '';
  if (text.length > 65536) {
    await showCockpitConfirm(
      `Your note for "${topic}" is ${(text.length / 1024).toFixed(1)} / 64 KB (${text.length.toLocaleString()} characters), exceeding the 64 KB (65,536 characters) limit.\n\nPlease shorten the note before saving.`,
      { title: '⚠️ Note Size Limit Exceeded (64 KB Max)', confirmText: 'Understood', hideCancel: true, danger: true }
    );
    return false;
  }
  try {
    const curDocMtime = state.docNoteMtimeTopic === topic ? state.docNoteMtime : getNoteBaseMtime(topic);
    const outcome = await saveNoteWithConcurrency(topic, text, { baseMtimeOverride: curDocMtime });
    if (!outcome.ok) {
      if (outcome.conflict) {
        state.docNoteMtimeTopic = topic;
        state.docNoteMtime = getNoteBaseMtime(topic);
      } else if (!outcome.busy) {
        showToast(`Failed to save note: ${outcome.message}`, 'error');
      }
      return false;
    }
    state.docNoteContent = text;
    state.docNoteMtimeTopic = topic;
    state.docNoteMtime = getNoteBaseMtime(topic);
    showToast(`Note for "${topic}" saved to router!`, 'success');
    return true;
  } catch (e) {
    showToast(`Failed to save note: ${e.message}`, 'error');
    return false;
  }
}

// Logbook & Notes Management Handlers
export async function selectNoteTopic(topic, opts = {}) {
  if (!opts.skipUnsavedCheck && state.currentRoute === 'notes' && state.notes.activeTopic !== topic && typeof window.checkUnsavedLogbookNote === 'function') {
    const canSwitch = await window.checkUnsavedLogbookNote();
    if (!canSwitch) return;
  }
  state.notes.activeTopic = topic;
  try {
    const res = await callRpc('getNotes', { topic: topic });
    state.notes.currentContent = res?.note || '';
    state.notes.currentMtime = recordNoteMtime(topic, res?.mtime);
  } catch (e) {
    state.notes.currentContent = '';
    state.notes.currentMtime = recordNoteMtime(topic, 0);
  }
  state.notes.savedContent = state.notes.currentContent;
  state.notes._savedTopic = topic;
  renderContentArea();
}

export async function saveCurrentNote(textOverride) {
  const topic = state.notes.activeTopic || 'general';
  const textarea = document.getElementById('logbook-note-editor');
  const text = (textOverride !== undefined) ? textOverride : (textarea ? textarea.value : state.notes.currentContent);
  try {
    const outcome = await saveNoteWithConcurrency(topic, text, {
      baseMtimeOverride: state.notes?.currentMtime || getNoteBaseMtime(topic)
    });
    if (!outcome.ok) {
      if (outcome.conflict) {
        state.notes.currentMtime = getNoteBaseMtime(topic);
      } else if (!outcome.busy) {
        showToast(`Failed to save note: ${outcome.message}`, 'error');
      }
      return false;
    }
    state.notes.currentContent = text;
    state.notes.savedContent = text;
    state.notes._savedTopic = topic;
    state.notes.currentMtime = getNoteBaseMtime(topic);
    showToast(`Note for "${topic}" saved to router!`, 'success');
    const res = await callRpc('listNotes');
    state.notes.list = res?.notes || [];
    renderContentArea();
    return true;
  } catch (e) {
    showToast(`Failed to save note: ${e.message}`, 'error');
    return false;
  }
}

export async function deleteNotePage(topic) {
  const target = topic || state.notes.activeTopic || 'general';
  if (!(await showCockpitConfirm(`Permanently delete the note page "${target}"? This will remove the file from your router.`, { title: '🗑️ Delete Logbook Page', confirmText: 'Delete', danger: true }))) return;
  try {
    const delRes = await callRpc('deleteNote', { topic: target });
    if (delRes && delRes.status === 'busy') return;
    if (delRes && delRes.status === 'error') {
      showToast(delRes.message || `Failed to delete note page "${target}".`, 'error');
      return;
    }
    recordNoteMtime(target, 0);
    showToast(`Note page "${target}" deleted.`, 'info');
    const res = await callRpc('listNotes');
    state.notes.list = res?.notes || [];
    const remaining = state.notes.list.map(n => n.topic);
    state.notes.activeTopic = remaining.length > 0 ? remaining[0] : 'general';
    state.notes.activeSubtopic = '';
    if (remaining.length > 0) {
      const curRes = await callRpc('getNotes', { topic: state.notes.activeTopic });
      state.notes.currentContent = curRes?.note || '';
      state.notes.currentMtime = recordNoteMtime(state.notes.activeTopic, curRes?.mtime);
    } else {
      state.notes.currentContent = '';
      state.notes.currentMtime = recordNoteMtime(state.notes.activeTopic, 0);
    }
    state.notes.savedContent = state.notes.currentContent;
    state.notes._savedTopic = state.notes.activeTopic;
    renderContentArea();
  } catch (e) {
    showToast(`Failed to delete note page: ${e.message}`, 'error');
  }
}

export async function toggleStandbyConfig(filename, enable) {
  try {
    const res = await callRpc('toggleStandbyConfig', { filename: filename, enabled: enable });
    if (res && res.status === 'ok') {
      showToast(enable ? `"${filename}" armed as Standby Failover!` : `"${filename}" removed from Standby pool.`, 'success');
      const cRes = await callRpc('getConfigs');
      state.configs = cRes?.configs || [];
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(`Standby toggle failed: ${res?.message || 'Unknown error'}`, 'error');
    }
  } catch (e) {
    showToast(`Standby toggle error: ${e.message}`, 'error');
  }
}

export async function renameLanDeviceUI(ip, mac, currentName) {
  const idTarget = (mac && mac !== 'unknown' && mac !== '') ? mac : ip;
  const currentClean = (currentName && !/^Unknown|^Client-/i.test(currentName)) ? currentName : '';
  const input = await showCockpitPrompt(
    `Enter a friendly display name for device ${ip}${mac ? ` (${mac})` : ''}:\n(Leave blank to restore the default DHCP hostname)`,
    currentClean,
    { title: '✏️ Rename LAN Device', placeholder: 'e.g. LivingRoom-AppleTV, Office-PC', okText: 'Save Name' }
  );
  if (input === null) return;
  const friendlyName = input.trim();
  try {
    const res = await callRpc('setDeviceName', { mac: mac || '', ip: ip || '', target: idTarget, name: friendlyName });
    if (!res || res.status === 'busy') return;
    if (res.status === 'error') {
      showToast(res.message || 'Could not rename device', 'error');
      return;
    }
    showToast(friendlyName ? `Device renamed to "${friendlyName}"` : 'Restored default DHCP hostname', 'success');
    await fetchRouteData('split-tunnel');
  } catch (e) {
    showToast(`Failed to rename device: ${e.message}`, 'error');
  }
}
window.renameLanDeviceUI = renameLanDeviceUI;

export async function addManualDeviceBypass() {
  if (state._deviceBypassBusy) return false;
  const ipInput = getActiveEl('manual-device-ip');
  const nameInput = getActiveEl('manual-device-name');
  const ip = ipInput ? ipInput.value.trim() : '';
  const name = nameInput ? nameInput.value.trim() : '';
  const vIp = validateFieldValue('ipv4_or_cidr', ip, { required: true, label: 'Device IP or Subnet' });
  if (!vIp.ok) {
    markInputInvalid(ipInput, vIp.error);
    return false;
  }
  state._deviceBypassBusy = true;
  showFlightProgressModal(
    'Adding Device Bypass Rule...',
    `Applying Direct WAN routing and firewall rules for ${vIp.value} — please wait...`,
    150
  );
  try {
    const res = await callRpc('addDeviceBypass', { ip: vIp.value, name: name || vIp.value });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo(`Remove device bypass for ${vIp.value}`, () => callRpc('removeDeviceBypass', { ip: vIp.value }));
      }
      if (ipInput) ipInput.value = '';
      if (nameInput) nameInput.value = '';
      state._deviceBypassBusy = false;
      await Promise.all([
        fetchRouteData('split-tunnel', { silent: true }),
        refreshTelemetry({ force: true })
      ]);
      renderContentArea();
      showToast(`Device ${vIp.value} set to bypass VPN (Direct WAN)!`, 'success');
      return true;
    } else {
      if (res?.status !== 'busy') {
        markInputInvalid(ipInput, res?.message || 'Failed to add device bypass');
      }
      return false;
    }
  } catch (e) {
    showToast(`Error adding device bypass: ${e.message}`, 'error');
    return false;
  } finally {
    state._deviceBypassBusy = false;
    hideFlightProgressModal();
  }
}

export async function removeDeviceBypassRule(ip) {
  if (!ip || state._deviceBypassBusy) return;
  const ok = await showCockpitConfirm(
    `Remove device split-tunnel rule for "${ip}"? Traffic for this device will return to the default VPN tunnel policy.`,
    { title: '📱 Remove Device Split-Tunnel Rule', confirmText: 'Remove Rule', danger: true }
  );
  if (!ok) return;
  state._deviceBypassBusy = true;
  showFlightProgressModal(
    'Removing Device Bypass Rule...',
    `Restoring default VPN tunnel routing for ${ip} — please wait...`,
    150
  );
  try {
    const res = await callRpc('removeDeviceBypass', { ip: ip });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo(`Restore device bypass for ${ip}`, () => callRpc('addDeviceBypass', { ip, name: ip }));
      }
      state._deviceBypassBusy = false;
      await Promise.all([
        fetchRouteData('split-tunnel', { silent: true }),
        refreshTelemetry({ force: true })
      ]);
      renderContentArea();
      showToast(`Bypass rule for ${ip} removed (routed via VPN)!`, 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || `Failed to remove bypass rule for ${ip}.`, 'error');
    }
  } catch (e) {
    showToast(`Error removing rule: ${e.message}`, 'error');
  } finally {
    state._deviceBypassBusy = false;
    hideFlightProgressModal();
  }
}

export async function promptCreateCustomNote() {
  if (typeof window.checkUnsavedLogbookNote === 'function' && !(await window.checkUnsavedLogbookNote())) return;
  const name = await showCockpitPrompt('Enter a name for your new logbook note page (e.g. homelab, tv_box, work_wifi):', '', { title: '📝 New Logbook Page', placeholder: 'e.g. homelab', okText: 'Create Page' });
  if (!name) return;
  const clean = window.slugifyUnicodeIdentifier ? window.slugifyUnicodeIdentifier(name, 'page', 32) : name.trim().toLowerCase().replace(/[^a-z0-9_-]/g, '-');
  if (!clean || clean.length < 2 || clean.length > 32) {
    showToast('⚠️ Invalid page name. Enter 2–32 characters.', 'warning');
    return;
  }
  state.notes = state.notes || { list: [], activeTopic: 'general', currentContent: '' };
  if (!Array.isArray(state.notes.list)) state.notes.list = [];
  if (!state.notes.list.some(n => (typeof n === 'string' ? n : n?.topic) === clean)) {
    state.notes.list.push({ topic: clean, size: 0, preview: '', content: '' });
  }
  await selectNoteTopic(clean);
}

export async function showStaticModeModal() {
  showFlightProgressModal('Loading Tunnel Profiles...', 'Reading imported WireGuard & OpenVPN configurations — please wait...', 100);
  try {
    const [res, ovpnRes] = await Promise.all([
      callRpc('getConfigs'),
      callRpc('getOvpnStatus').catch(() => null)
    ]);
    state.staticModal = {
      configs: res?.configs || [],
      ovpnProfiles: ovpnRes?.profiles || [],
      activeProfile: state.status?.profile || '',
      activeProtocol: state.status?.active_protocol || state.status?.tunnel_protocol || 'wireguard'
    };
    renderApp();
  } catch (e) {
    showToast(`Could not load profiles: ${e.message}`, 'error');
  } finally {
    hideFlightProgressModal();
  }
}

export function closeStaticModal() {
  state.staticModal = null;
  renderApp();
}

export function showConnectionRecoveryModal(targetLabel, reasonMsg, opts = {}) {
  const hasConfigs = Boolean(
    state.status?.has_configs ||
    (Number(state.status?.wg_conf_count || 0) + Number(state.status?.ovpn_conf_count || 0)) > 0 ||
    (Array.isArray(state.configs) && state.configs.length > 0) ||
    (Array.isArray(state.ovpn?.profiles) && state.ovpn.profiles.length > 0)
  );
  if (!state.status?.provider_configured && !state.status?.has_configs && !hasConfigs && !state.status?.connected) {
    return;
  }
  state.connectionRecoveryModal = { targetLabel, reasonMsg, opts };
  renderApp();
}

export function closeConnectionRecoveryModal() {
  state.connectionRecoveryModal = null;
  renderApp();
}

export async function retryConnectionRecoveryUI() {
  const rm = state.connectionRecoveryModal;
  const retryFn = rm?.opts?.retryFn;
  closeConnectionRecoveryModal();
  if (typeof retryFn === 'function') {
    await retryFn();
  } else {
    await toggleTunnel();
  }
}

export async function installDnsmasqFullUI() {
  const confirmed = await showCockpitConfirm(
    'Upgrade dnsmasq to dnsmasq-full (with nftset support)?\n\n' +
    'This installs dnsmasq-full using your router system package manager (apk/opkg), allowing WGOPilot to dynamically populate nftables sets from DNS queries for lightning-fast domain split-tunneling.',
    {
      title: '📦 Install dnsmasq-full',
      confirmText: 'Install dnsmasq-full',
      cancelText: 'Cancel'
    }
  );
  if (!confirmed) return;

  showFlightProgressModal(
    'Installing dnsmasq-full...',
    'Upgrading dnsmasq via router system package manager (apk/opkg) — please wait...',
    65
  );
  try {
    // Attempt via applySelfAnalyzerFix or dedicated RPC
    const rpcMethod = 'installDnsmasqFull';
    let res = await callRpc('applySelfAnalyzerFix', { fix_id: 'install_dnsmasq_full' }).catch(() => null);
    if (!res || res.status !== 'ok') {
      res = await callAsyncRpc(rpcMethod).catch(e => ({ error: e }));
    }
    const isTimeout = res?.error?.message?.includes('timeout') || res?.error?.message?.includes('Gateway') || (!res || res.error);
    if (isTimeout) {
      const ok = await recoverPackageInstallTimeout(async (settings, status) => {
        const split = await callRpc('getSplitTunnel').catch(() => null);
        return Boolean(split?.dnsmasq_full_installed || status?.dnsmasq_full || settings?.status === 'ok');
      });
      if (ok) {
        res = { status: 'ok', message: 'dnsmasq-full installed successfully!' };
      }
    }
    if (res && res.status === 'ok') {
      await Promise.all([
        fetchRouteData('split-tunnel', { silent: true }),
        refreshTelemetry({ force: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      showToast(res.message || 'dnsmasq-full installed successfully!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || res?.error?.message || 'Failed to install dnsmasq-full.', 'error');
    }
  } catch (e) {
    showToast('Failed to install dnsmasq-full: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}

window.showConnectionRecoveryModal = showConnectionRecoveryModal;
window.closeConnectionRecoveryModal = closeConnectionRecoveryModal;
window.retryConnectionRecoveryUI = retryConnectionRecoveryUI;
window.installDnsmasqFullUI = installDnsmasqFullUI;

window.showStaticModeModal = showStaticModeModal;
window.openStaticModal = showStaticModeModal;
window.closeStaticModal = closeStaticModal;
window.closePauseModal = function(...args) { return (window.closePauseVpnModal || closePauseVpnModal)(...args); };
window.closeQuickLogNoteModal = function(...args) { return (window.closeLogbookQuickModal || closeLogbookQuickModal)(...args); };
window.showHelpModal = showHelpModal;
window.closeHelpModal = closeHelpModal;
window.saveModalNote = saveModalNote;
window.saveDocNote = saveDocNote;
window.selectWebDocTopic = selectWebDocTopic;
window.selectNoteTopic = selectNoteTopic;
window.saveCurrentNote = saveCurrentNote;
window.deleteNotePage = deleteNotePage;
window.toggleStandbyConfig = toggleStandbyConfig;
window.addManualDeviceBypass = addManualDeviceBypass;
window.removeDeviceBypassRule = removeDeviceBypassRule;
window.promptCreateCustomNote = promptCreateCustomNote;

// Format Month String e.g. 2026-10 -> October 2026

export async function setDiagTab(type, notifyMsg = '') {
  state.diagnostics.type = type;
  await fetchRouteData('diagnostics');
  if (notifyMsg) showToast(notifyMsg, 'info');
}

export async function openAutopilotLog() {
  if (state.cardPopup?.active) {
    if (typeof window.cancelCardPopup === 'function') {
      await window.cancelCardPopup();
    }
    if (state.cardPopup?.active) return;
  }
  if (!state.diagnostics) state.diagnostics = {};
  state.diagnostics.type = 'autopilot';
  setCardOpen('diag-logs', true, false);
  if (!state.routeSection) state.routeSection = {};
  state.routeSection.diagnostics = 'all';
  await navigate('diagnostics');
  setTimeout(() => {
    document.getElementById('diag-logs')?.scrollIntoView({ behavior: 'smooth', block: 'start' });
  }, 150);
}
window.openAutopilotLog = openAutopilotLog;

// Toggle Notification Master Switch
export async function toggleNotificationMaster() {
  const prev = !!state.notifications.config.enabled;
  const next = !prev;
  state.notifications.config.enabled = next;
  if (state.notificationSettings) state.notificationSettings.NOTIFY_ENABLED = next ? '1' : '0';
  renderContentArea();
  try {
    const res = await callRpc('saveNotifications', { enabled: next });
    if (!res || res.status !== 'ok') {
      state.notifications.config.enabled = prev;
      if (state.notificationSettings) state.notificationSettings.NOTIFY_ENABLED = prev ? '1' : '0';
      renderContentArea();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Failed to update notification switch.', 'error');
      }
      return;
    }
    state.notifications.mtime = Number(res.mtime || 0) || 0;
    if (state.cardPopup?.active) {
      recordPopupUndo('Revert Notification Master Switch', () => callRpc('saveNotifications', { enabled: prev }));
    }
  } catch (e) {
    state.notifications.config.enabled = prev;
    if (state.notificationSettings) state.notificationSettings.NOTIFY_ENABLED = prev ? '1' : '0';
    renderContentArea();
    showToast('Failed to toggle notifications: ' + e.message, 'error');
  }
}

// Select Notification Delivery Service
export async function selectNotificationService(srv, opts = {}) {
  if (state.notifications.config.service === srv) return;
  const skipConfirm = Boolean(opts && opts.skipConfirm);
  if (!skipConfirm && typeof window.hasDirtyInputsInCard === 'function' && window.hasDirtyInputsInCard('notif-engine')) {
    const shouldSave = await showCockpitConfirm(
      'You have unsaved credential changes in your current Notification Channel.\n\nWould you like to save your changes before switching channels, or switch without saving?',
      {
        title: '📝 Unsaved Notification Settings',
        confirmText: '💾 Save & Switch',
        cancelText: 'Don\'t Save & Switch',
        danger: false
      }
    );
    if (shouldSave) {
      const ok = await saveNotificationConfig();
      if (!ok) return;
    }
  }
  state.notifications.config.service = srv;
  renderContentArea();
}
export async function selectPeerNotificationService(srv, opts = {}) {
  if (state.notifications.config.peer_service === srv) return;
  const skipConfirm = Boolean(opts && opts.skipConfirm);
  if (!skipConfirm && typeof window.hasDirtyInputsInCard === 'function' && window.hasDirtyInputsInCard('notif-engine')) {
    const shouldSave = await showCockpitConfirm(
      'You have unsaved changes in your Server-User Broadcast notification settings.\n\nWould you like to save before switching broadcast channels, or switch without saving?',
      {
        title: '📝 Unsaved Broadcast Settings',
        confirmText: '💾 Save & Switch',
        cancelText: 'Don\'t Save & Switch',
        danger: false
      }
    );
    if (shouldSave) {
      const ok = await saveNotificationConfig();
      if (!ok) return;
    }
  }
  state.notifications.config.peer_service = srv;
  renderContentArea();
}
window.selectPeerNotificationService = selectPeerNotificationService;

export async function testPeerNotificationAlert() {
  if (state.notifications.testingPeer) return;
  state.notifications.testingPeer = true;
  state.notifications.testResult = null;
  renderContentArea();
  try {
    const saved = await saveNotificationConfig();
    if (!saved) {
      return;
    }
    const res = await callRpc('testPeerNotifications');
    state.notifications.testResult = {
      status: res?.status || 'error',
      message: res?.message || (res?.status === 'ok' ? 'Server-User Broadcast test delivered successfully!' : 'Failed to deliver Server-User Broadcast test.')
    };
  } catch (e) {
    state.notifications.testResult = {
      status: 'error',
      message: 'Failed to test Server-User Broadcast: ' + e.message
    };
  } finally {
    state.notifications.testingPeer = false;
    renderContentArea();
  }
}
window.testPeerNotificationAlert = testPeerNotificationAlert;

// Save Notification Preferences (with strict field-by-field validation)
export async function saveNotificationConfig(opts = {}) {
  const cfg = state.notifications.config;
  const topicInput = getActiveEl('notif-input-ntfy-topic');
  const serverInput = getActiveEl('notif-input-ntfy-server');
  const discordInput = getActiveEl('notif-input-discord-webhook');
  const tgTokenInput = getActiveEl('notif-input-tg-token');
  const tgChatInput = getActiveEl('notif-input-tg-chat');
  const genericInput = getActiveEl('notif-input-generic-url');
  const smtpHostInput = getActiveEl('notif-input-smtp-host');
  const smtpPortInput = getActiveEl('notif-input-smtp-port');
  const smtpSecSel = getActiveEl('notif-input-smtp-sec');
  const smtpFromInput = getActiveEl('notif-input-smtp-from');
  const smtpToInput = getActiveEl('notif-input-smtp-to');
  const smtpUserInput = getActiveEl('notif-input-smtp-user');
  const smtpPassInput = getActiveEl('notif-input-smtp-pass');
  const deadmanUrlInput = getActiveEl('notif-input-deadman-url');
  const deadmanChk = getActiveEl('notif-chk-deadman');
  const throttleSel = getActiveEl('notif-sel-throttle');
  const wanDownSel = getActiveEl('notif-sel-wandown');
  const keyAgeSel = getActiveEl('notif-sel-keyage');
  const peerConnEl = getActiveEl('notif-peer-connect-toggle');

  const srv = cfg.service || 'ntfy';
  const requireChannel = Boolean(cfg.enabled || (opts && opts.forceEnable));
  const payload = Object.assign({}, cfg);

  if (topicInput) {
    const val = topicInput.value.trim();
    if ((requireChannel && srv === 'ntfy') || val) {
      const v = validateFieldValue('ntfy_topic', val, { required: requireChannel && srv === 'ntfy', label: 'ntfy.sh Topic' });
      if (!v.ok) { markInputInvalid(topicInput, v.error); return false; }
      payload.ntfy_topic = v.value;
    } else {
      payload.ntfy_topic = '';
    }
  }
  if (serverInput) {
    const val = serverInput.value.trim() || COCKPIT_DEFAULTS.NTFY_SERVER;
    const v = validateFieldValue('url', val, { required: true, label: 'ntfy Server URL' });
    if (!v.ok) { markInputInvalid(serverInput, v.error); return false; }
    payload.ntfy_server = v.value;
  }
  if (discordInput) {
    const val = stripInvisibleChars(discordInput.value);
    if (val && !val.includes('••••')) {
      const v = validateFieldValue('url', val, { required: true, label: 'Discord Webhook URL' });
      if (!v.ok) { markInputInvalid(discordInput, v.error); return false; }
      payload.discord_webhook = v.value;
    } else {
      delete payload.discord_webhook;
    }
  }
  if (tgTokenInput) {
    const val = stripInvisibleChars(tgTokenInput.value);
    if (val && !val.includes('••••')) {
      const v = validateFieldValue('tg_token', val, { required: true, label: 'Telegram Bot Token' });
      if (!v.ok) { markInputInvalid(tgTokenInput, v.error); return false; }
      payload.telegram_bot_token = v.value;
    } else {
      delete payload.telegram_bot_token;
    }
  }
  if (tgChatInput) {
    const val = stripInvisibleChars(tgChatInput.value);
    if ((requireChannel && srv === 'telegram') || val) {
      const v = validateFieldValue('tg_chat', val, { required: requireChannel && srv === 'telegram', label: 'Telegram Chat ID' });
      if (!v.ok) { markInputInvalid(tgChatInput, v.error); return false; }
      payload.telegram_chat_id = v.value;
    } else {
      payload.telegram_chat_id = '';
    }
  }
  if (genericInput) {
    const val = stripInvisibleChars(genericInput.value);
    if (val.includes('••••')) {
      delete payload.generic_url;
    } else if ((requireChannel && srv === 'generic') || val) {
      const v = validateFieldValue('url', val, { required: requireChannel && srv === 'generic', label: 'Webhook Endpoint URL' });
      if (!v.ok) { markInputInvalid(genericInput, v.error); return false; }
      payload.generic_url = v.value;
    } else {
      payload.generic_url = '';
    }
  } else if (cfg.generic_url === '') {
    delete payload.generic_url;
  }
  if (smtpHostInput) {
    const val = stripInvisibleChars(smtpHostInput.value);
    if ((requireChannel && srv === 'smtp') || val) {
      const v = validateFieldValue('hostname_or_ip', val, { required: requireChannel && srv === 'smtp', label: 'SMTP Server Host' });
      if (!v.ok) { markInputInvalid(smtpHostInput, v.error); return false; }
      payload.smtp_host = v.value;
    } else {
      payload.smtp_host = '';
    }
  }
  if (smtpPortInput) {
    const val = stripInvisibleChars(smtpPortInput.value) || String(COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS);
    const v = validateFieldValue('port', val, { required: requireChannel && srv === 'smtp', label: 'SMTP Port' });
    if (!v.ok) { markInputInvalid(smtpPortInput, v.error); return false; }
    payload.smtp_port = String(v.value || String(COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS));
  } else if (payload.smtp_port != null) {
    payload.smtp_port = String(payload.smtp_port);
  }
  if (smtpSecSel) {
    payload.smtp_security = smtpSecSel.value || 'starttls';
  }
  if (smtpFromInput) {
    const val = stripInvisibleChars(smtpFromInput.value);
    if ((requireChannel && srv === 'smtp') || val) {
      const v = validateFieldValue('email', val, { required: requireChannel && srv === 'smtp', label: 'Sender Email Address (From)' });
      if (!v.ok) { markInputInvalid(smtpFromInput, v.error); return false; }
      payload.smtp_from = v.value;
    } else {
      payload.smtp_from = '';
    }
  }
  if (smtpToInput) {
    const val = stripInvisibleChars(smtpToInput.value);
    if ((requireChannel && srv === 'smtp') || val) {
      const v = validateFieldValue('email_list', val, { required: requireChannel && srv === 'smtp', label: 'Admin Recipient Email(s) (To)' });
      if (!v.ok) { markInputInvalid(smtpToInput, v.error); return false; }
      payload.smtp_to = v.value;
    } else {
      payload.smtp_to = '';
    }
  }
  if (smtpUserInput) {
    payload.smtp_user = stripInvisibleChars(smtpUserInput.value) || payload.smtp_from || '';
  }
  if (smtpPassInput) {
    const val = stripInvisibleChars(smtpPassInput.value);
    if (val && !val.includes('••••')) {
      payload.smtp_pass = val;
    } else if (requireChannel && srv === 'smtp' && !cfg.smtp_pass_set) {
      markInputInvalid(smtpPassInput, 'SMTP App Password is required for initial Vault setup.');
      return false;
    } else {
      delete payload.smtp_pass;
    }
  }
  let _dmNormalizedOff = false;
  if (deadmanUrlInput) {
    const val = stripInvisibleChars(deadmanUrlInput.value);
    const dmActive = deadmanChk ? deadmanChk.checked : !!cfg.deadman_enabled;
    const dmOrphanedUnconfigured = Boolean(
      dmActive && !val && !String(cfg.deadman_url || '').trim() &&
      (!deadmanChk || (deadmanChk.hasAttribute('data-initial-val') && !window.isControlModifiedByUser?.(deadmanChk)))
    );
    if (dmOrphanedUnconfigured) {
      _dmNormalizedOff = true;
      payload.deadman_enabled = false;
      payload.deadman_url = '';
      if (deadmanChk) {
        deadmanChk.checked = false;
        deadmanChk.setAttribute('data-initial-val', '0');
      }
    } else if (val.includes('••••')) {
      delete payload.deadman_url;
    } else if (val || dmActive) {
      const v = validateFieldValue('url', val, { required: dmActive, label: 'Dead-Man Heartbeat URL' });
      if (!v.ok) { markInputInvalid(deadmanUrlInput, v.error); return false; }
      payload.deadman_url = v.value;
    } else {
      payload.deadman_url = '';
    }
  } else if (cfg.deadman_url === '') {
    delete payload.deadman_url;
  }
  if (deadmanChk && !_dmNormalizedOff) payload.deadman_enabled = deadmanChk.checked;
  if (opts && opts.forceEnable) payload.enabled = true;
  if (throttleSel) {
    const parsedTh = parseInt(throttleSel.value, 10);
    payload.throttle_minutes = Number.isFinite(parsedTh) ? parsedTh : COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN;
  }
  if (wanDownSel) {
    const parsedWd = parseInt(wanDownSel.value, 10);
    payload.wan_down_threshold_min = Number.isFinite(parsedWd) ? parsedWd : COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN;
  }
  if (keyAgeSel) {
    const parsedKad = parseInt(keyAgeSel.value, 10);
    payload.key_age_days = (!Number.isNaN(parsedKad) && parsedKad >= 0) ? parsedKad : COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS;
  }
  payload.notify_peer_connect = peerConnEl ? (peerConnEl.checked ? '1' : '0') : (cfg.notify_peer_connect ? '1' : '0');

  // Server-User / Peer Broadcast inputs
  const peerEnChk = getActiveEl('notif-chk-peer-enabled');
  const peerTopicInput = getActiveEl('notif-input-peer-ntfy-topic');
  const peerServerInput = getActiveEl('notif-input-peer-ntfy-server');
  const peerDiscordInput = getActiveEl('notif-input-peer-discord-webhook');
  const peerTgTokenInput = getActiveEl('notif-input-peer-tg-token');
  const peerTgChatInput = getActiveEl('notif-input-peer-tg-chat');
  const peerGenericInput = getActiveEl('notif-input-peer-generic-url');
  const peerSmtpToInput = getActiveEl('notif-input-peer-smtp-to');
  const peerDeadmanChk = getActiveEl('notif-chk-peer-deadman');
  const peerDeadmanUrlInput = getActiveEl('notif-input-peer-deadman-url');

  let peerEn = peerEnChk ? peerEnChk.checked : !!cfg.peer_enabled;
  const peerSrv = cfg.peer_service || 'ntfy';
  const peerUnmodified = !peerEnChk || (peerEnChk.hasAttribute('data-initial-val') && !window.isControlModifiedByUser?.(peerEnChk));
  const peerTargetMissing = (
    (peerSrv === 'ntfy' && (!peerTopicInput || !peerTopicInput.value.trim()) && !String(cfg.peer_ntfy_topic || '').trim()) ||
    (peerSrv === 'discord' && (!peerDiscordInput || !peerDiscordInput.value.trim()) && !cfg.peer_discord_webhook_set) ||
    (peerSrv === 'telegram' && (
      ((!peerTgTokenInput || !peerTgTokenInput.value.trim()) && !cfg.peer_telegram_bot_token_set) ||
      ((!peerTgChatInput || !peerTgChatInput.value.trim()) && !String(cfg.peer_telegram_chat_id || '').trim())
    )) ||
    (peerSrv === 'generic' && (!peerGenericInput || !peerGenericInput.value.trim()) && !String(cfg.peer_generic_url || '').trim()) ||
    (peerSrv === 'smtp' && (!peerSmtpToInput || !peerSmtpToInput.value.trim()) && !String(cfg.peer_smtp_to || '').trim())
  );
  if (peerEn && peerUnmodified && peerTargetMissing) {
    peerEn = false;
    if (peerEnChk) {
      peerEnChk.checked = false;
      peerEnChk.setAttribute('data-initial-val', '0');
    }
  }
  payload.peer_enabled = peerEn;
  payload.peer_service = peerSrv;

  if (peerTopicInput) {
    const val = peerTopicInput.value.trim();
    if ((peerEn && peerSrv === 'ntfy') || val) {
      const v = validateFieldValue('ntfy_topic', val, { required: peerEn && peerSrv === 'ntfy', label: 'Server-User ntfy.sh Topic' });
      if (!v.ok) { markInputInvalid(peerTopicInput, v.error); return false; }
      payload.peer_ntfy_topic = v.value;
    } else {
      payload.peer_ntfy_topic = '';
    }
  }
  if (peerServerInput) {
    const val = peerServerInput.value.trim() || COCKPIT_DEFAULTS.NTFY_SERVER;
    const v = validateFieldValue('url', val, { required: true, label: 'Server-User ntfy Server URL' });
    if (!v.ok) { markInputInvalid(peerServerInput, v.error); return false; }
    payload.peer_ntfy_server = v.value;
  }
  if (peerDiscordInput) {
    const val = peerDiscordInput.value.trim();
    if (val && !val.includes('••••')) {
      const v = validateFieldValue('url', val, { required: true, label: 'Server-User Discord Webhook URL' });
      if (!v.ok) { markInputInvalid(peerDiscordInput, v.error); return false; }
      payload.peer_discord_webhook = v.value;
    } else {
      delete payload.peer_discord_webhook;
    }
  }
  if (peerTgTokenInput) {
    const val = peerTgTokenInput.value.trim();
    if (val && !val.includes('••••')) {
      const v = validateFieldValue('tg_token', val, { required: true, label: 'Server-User Telegram Bot Token' });
      if (!v.ok) { markInputInvalid(peerTgTokenInput, v.error); return false; }
      payload.peer_telegram_bot_token = v.value;
    } else {
      delete payload.peer_telegram_bot_token;
    }
  }
  if (peerTgChatInput) {
    const val = peerTgChatInput.value.trim();
    if ((peerEn && peerSrv === 'telegram') || val) {
      const v = validateFieldValue('tg_chat', val, { required: peerEn && peerSrv === 'telegram', label: 'Server-User Telegram Chat ID' });
      if (!v.ok) { markInputInvalid(peerTgChatInput, v.error); return false; }
      payload.peer_telegram_chat_id = v.value;
    } else {
      payload.peer_telegram_chat_id = '';
    }
  }
  if (peerGenericInput) {
    const val = peerGenericInput.value.trim();
    if (val.includes('••••')) {
      delete payload.peer_generic_url;
    } else if ((peerEn && peerSrv === 'generic') || val) {
      const v = validateFieldValue('url', val, { required: peerEn && peerSrv === 'generic', label: 'Server-User Webhook URL' });
      if (!v.ok) { markInputInvalid(peerGenericInput, v.error); return false; }
      payload.peer_generic_url = v.value;
    } else {
      payload.peer_generic_url = '';
    }
  } else if (cfg.peer_generic_url === '') {
    delete payload.peer_generic_url;
  }
  if (peerSmtpToInput) {
    const val = peerSmtpToInput.value.trim();
    if ((peerEn && peerSrv === 'smtp') || val) {
      const v = validateFieldValue('email_list', val, { required: peerEn && peerSrv === 'smtp', label: 'Server-User Recipient Email(s)' });
      if (!v.ok) { markInputInvalid(peerSmtpToInput, v.error); return false; }
      payload.peer_smtp_to = v.value;
    } else {
      payload.peer_smtp_to = '';
    }
  }
  let _peerDmNormalizedOff = false;
  if (peerDeadmanUrlInput) {
    const val = peerDeadmanUrlInput.value.trim();
    const pDmActive = peerDeadmanChk ? peerDeadmanChk.checked : !!cfg.peer_deadman_enabled;
    const pDmOrphanedUnconfigured = Boolean(
      pDmActive && !val && !String(cfg.peer_deadman_url || '').trim() &&
      (!peerDeadmanChk || (peerDeadmanChk.hasAttribute('data-initial-val') && !window.isControlModifiedByUser?.(peerDeadmanChk)))
    );
    if (pDmOrphanedUnconfigured) {
      _peerDmNormalizedOff = true;
      payload.peer_deadman_enabled = false;
      payload.peer_deadman_url = '';
      if (peerDeadmanChk) {
        peerDeadmanChk.checked = false;
        peerDeadmanChk.setAttribute('data-initial-val', '0');
      }
    } else if (val.includes('••••')) {
      delete payload.peer_deadman_url;
    } else if (val || pDmActive) {
      const v = validateFieldValue('url', val, { required: pDmActive, label: 'Server-User Dead-Man Heartbeat URL' });
      if (!v.ok) { markInputInvalid(peerDeadmanUrlInput, v.error); return false; }
      payload.peer_deadman_url = v.value;
    } else {
      payload.peer_deadman_url = '';
    }
  } else if (cfg.peer_deadman_url === '') {
    delete payload.peer_deadman_url;
  }
  if (peerDeadmanChk && !_peerDmNormalizedOff) payload.peer_deadman_enabled = peerDeadmanChk.checked;

  const SAVE_NOTIF_ALLOWED_ARGS = new Set([
    'enabled', 'service', 'ntfy_topic', 'ntfy_server', 'discord_webhook',
    'telegram_bot_token', 'telegram_chat_id', 'generic_url',
    'smtp_host', 'smtp_port', 'smtp_security', 'smtp_from', 'smtp_to', 'smtp_user', 'smtp_pass',
    'deadman_enabled', 'deadman_url', 'throttle_minutes', 'wan_down_threshold_min', 'key_age_days',
    'notify_peer_connect', 'peer_connect', 'peer_enabled', 'peer_service',
    'peer_ntfy_topic', 'peer_ntfy_server', 'peer_discord_webhook',
    'peer_telegram_bot_token', 'peer_telegram_chat_id', 'peer_generic_url',
    'peer_smtp_to', 'peer_deadman_enabled', 'peer_deadman_url', 'base_mtime'
  ]);
  delete payload.mtime;
  if (payload.smtp_user && String(payload.smtp_user).includes('••••')) {
    delete payload.smtp_user;
  }
  for (const k of Object.keys(payload)) {
    if (!SAVE_NOTIF_ALLOWED_ARGS.has(k)) delete payload[k];
  }

  const prevCfgSnap = JSON.parse(JSON.stringify(cfg));
  delete prevCfgSnap.mtime;
  delete prevCfgSnap.discord_webhook;
  delete prevCfgSnap.telegram_bot_token;
  delete prevCfgSnap.smtp_pass;
  delete prevCfgSnap.peer_discord_webhook;
  delete prevCfgSnap.peer_telegram_bot_token;
  if (prevCfgSnap.smtp_user && String(prevCfgSnap.smtp_user).includes('••••')) {
    delete prevCfgSnap.smtp_user;
  }
  for (const k of Object.keys(prevCfgSnap)) {
    if (!SAVE_NOTIF_ALLOWED_ARGS.has(k)) delete prevCfgSnap[k];
  }
  if (prevCfgSnap.notify_peer_connect != null) prevCfgSnap.notify_peer_connect = prevCfgSnap.notify_peer_connect ? '1' : '0';
  if (prevCfgSnap.smtp_port != null) prevCfgSnap.smtp_port = String(prevCfgSnap.smtp_port);

  const baseMtime = Number(state.notifications?.mtime || 0) || 0;
  if (baseMtime > 0) payload.base_mtime = baseMtime;

  showFlightProgressModal('Saving Notification & Vault Settings...', 'Encrypting webhook/SMTP secrets & updating alert preferences — please wait...', 0);
  try {
    const res = await callRpc('saveNotifications', payload);
    if (res && res.status === 'ok') {
      state.notifications.mtime = Number(res.mtime || 0) || 0;
      delete payload.base_mtime;
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Notification Settings', () => callRpc('saveNotifications', prevCfgSnap));
      }
      if (payload.smtp_pass) {
        state.notifications.config.smtp_pass_set = true;
        delete payload.smtp_pass;
      }
      state.notifications.config = Object.assign({}, state.notifications.config, payload, {
        notify_peer_connect: payload.notify_peer_connect === '1' || payload.notify_peer_connect === true
      });
      state.notifications.savedSuccess = true;
      showToast('✓ Notification & Vault preferences validated & saved!', 'success');
      renderContentArea();
      setTimeout(() => {
        state.notifications.savedSuccess = false;
        if (!isUserEditingOrBusy()) renderContentArea();
      }, 3500);
      return true;
    }
    if (res && res.status === 'conflict') {
      state.notifications.mtime = (res.current_mtime !== undefined && res.current_mtime !== null)
        ? (Number(res.current_mtime) || 0)
        : 0;
      showToast(CONFLICT_TOAST_MSG, 'warning');
      return false;
    }
    if (res && res.status === 'busy') {
      return false;
    }
    showToast(res?.message || 'Could not save notification preferences.', 'error');
    return false;
  } catch (e) {
    showToast('Failed to save notification preferences: ' + e.message, 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}

// Sidebar & In-Screen Segmented Tab Controllers
window.toggleNavSection = function(secKey) {
  state.navCollapsed = state.navCollapsed || {};
  state.navCollapsed[secKey] = !state.navCollapsed[secKey];
  const groupEl = document.getElementById('nav-group-' + secKey);
  const chevEl = document.getElementById('nav-chev-' + secKey);
  if (groupEl) groupEl.classList.toggle('collapsed', !!state.navCollapsed[secKey]);
  if (chevEl) chevEl.textContent = state.navCollapsed[secKey] ? '▸' : '▾';
};

window.setConfigsTab = function(tab) {
  state.configsTab = ['wireguard', 'openvpn', 'all'].includes(tab) ? tab : 'wireguard';
  renderContentArea();
};

// Apply common SMTP provider presets
window.applySmtpPreset = function(provider, prefix = 'notif-input-smtp') {
  const presets = {
    gmail: { host: 'smtp.gmail.com', port: 587, sec: 'starttls' },
    icloud: { host: 'smtp.mail.me.com', port: 587, sec: 'starttls' },
    outlook: { host: 'smtp.office365.com', port: 587, sec: 'starttls' },
    fastmail: { host: 'smtp.fastmail.com', port: 465, sec: 'tls' },
    yahoo: { host: 'smtp.mail.yahoo.com', port: 465, sec: 'tls' }
  };
  const p = presets[provider];
  if (!p) return;
  const hEl = getActiveEl(prefix + '-host');
  const pEl = getActiveEl(prefix + '-port');
  const sEl = getActiveEl(prefix + '-sec');
  if (hEl) hEl.value = p.host;
  if (pEl) pEl.value = String(p.port);
  if (sEl) sEl.value = p.sec;
  showToast(`Applied ${provider.toUpperCase()} SMTPS preset (${p.host}:${p.port})`, 'info');
};

// Install lightweight msmtp SMTPS engine on demand
window.installSmtpEngineUI = async function() {
  if (state.notifications.installingSmtp) return;
  state.notifications.installingSmtp = true;
  renderContentArea();
  try {
    const res = await callAsyncRpc('installSmtpEngine');
    if (res && res.status === 'ok') {
      state.notifications.config.smtp_engine_installed = true;
      state.notifications.config.smtp_engine_bin = res.engine || 'msmtp';
      showToast(res.message || '✓ Lightweight SMTPS engine ready!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not install msmtp package.', 'error');
    }
  } catch (e) {
    showToast('SMTP install error: ' + e.message, 'error');
  } finally {
    state.notifications.installingSmtp = false;
    renderContentArea();
  }
};

// Shred / Delete Email & SMTP Credentials from Hardware Vault (+ optional msmtp removal)
window.shredSmtpCredentialsUI = async function(uninstallPkg = false) {
  const confirmMsg = uninstallPkg
    ? 'Clear all saved Email & SMTP credentials from the Hardware Vault AND uninstall msmtp from the router? (Your VPN keys are untouched.)'
    : 'Clear all saved Email addresses, SMTP server settings, and App Passwords from the Hardware Vault (/etc/wgopilot/vault)? (Your VPN keys are untouched.)';
  if (!(await showCockpitConfirm(confirmMsg, { title: '🗑️ Clear Saved Email & Vault Credentials', confirmText: 'Clear Email Credentials', cancelText: 'Cancel', danger: true }))) return;
  state.notifications.shreddingSmtp = true;
  renderContentArea();
  try {
    const res = await callRpc('shredSmtpCredentials', { uninstall_pkg: !!uninstallPkg });
    if (res && res.status === 'ok') {
      const cfg = state.notifications.config;
      cfg.smtp_host = '';
      cfg.smtp_port = 587;
      cfg.smtp_security = 'starttls';
      cfg.smtp_from = '';
      cfg.smtp_to = '';
      cfg.smtp_user = '';
      cfg.smtp_pass = '';
      cfg.smtp_pass_set = false;
      if (cfg.service === 'smtp') cfg.service = 'ntfy';
      if (uninstallPkg) {
        cfg.smtp_engine_installed = !!(res.smtp_engine_installed);
        cfg.smtp_engine_bin = res.smtp_engine_bin || 'none';
      }
      state.smtpVaultModal = null;
      showToast(res.message || '🗑️ Saved Email & SMTP credentials cleared from Hardware Vault.', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to clear SMTP credentials.', 'error');
    }
  } catch (e) {
    showToast('Error clearing SMTP credentials: ' + e.message, 'error');
  } finally {
    state.notifications.shreddingSmtp = false;
    renderContentArea();
  }
};

// Open Quick Popup Modal for Encrypted SMTPS Vault Setup (with explicit Cancel / Consent Notice)
window.openSmtpVaultSetupModal = async function() {
  showFlightProgressModal('Loading Encrypted SMTPS Vault...', 'Reading Hardware Vault email configuration — please wait...', 100);
  try {
    const res = await callRpc('getNotifications');
    if (res && res.status === 'ok') {
      hydrateNotificationsConfigFromRpc(res);
    }
  } catch (e) {
    console.warn(e);
  } finally {
    state.smtpVaultModal = { open: true, saving: false };
    renderContentArea();
    hideFlightProgressModal();
  }
};

window.closeSmtpVaultSetupModal = async function() {
  if (!state.smtpVaultModal) return;
  const passVal = stripInvisibleChars(document.getElementById('modal-smtp-pass')?.value);
  const hostVal = stripInvisibleChars(document.getElementById('modal-smtp-host')?.value);
  const fromVal = stripInvisibleChars(document.getElementById('modal-smtp-from')?.value);
  const cfg = state.notifications?.config || {};
  const isDirty = Boolean(passVal || (hostVal && hostVal !== (cfg.smtp_host || '')) || (fromVal && fromVal !== (cfg.smtp_from || '')));
  if (isDirty) {
    const discard = await showCockpitConfirm(
      'Discard unsaved SMTPS Email Vault changes and close without storing credentials on the router?',
      { title: '✖ Cancel SMTPS Vault Setup', confirmText: 'Discard & Close', cancelText: 'Keep Editing', danger: true }
    );
    if (!discard) return;
  }
  state.smtpVaultModal = null;
  showToast('⏩ Cancelled — no new email credentials were stored on the router.', 'info');
  renderContentArea();
};

window.saveSmtpVaultModal = async function() {
  if (!state.smtpVaultModal || state.smtpVaultModal.saving) return;
  const cfg = state.notifications.config;
  const hostEl = document.getElementById('modal-smtp-host');
  const portEl = document.getElementById('modal-smtp-port');
  const secEl = document.getElementById('modal-smtp-sec');
  const fromEl = document.getElementById('modal-smtp-from');
  const toEl = document.getElementById('modal-smtp-to');
  const userEl = document.getElementById('modal-smtp-user');
  const passEl = document.getElementById('modal-smtp-pass');

  const hostVal = hostEl ? stripInvisibleChars(hostEl.value) : '';
  const portVal = portEl ? stripInvisibleChars(portEl.value) : '587';
  const secVal = secEl ? secEl.value : 'starttls';
  const fromVal = fromEl ? stripInvisibleChars(fromEl.value) : '';
  const toVal = toEl ? stripInvisibleChars(toEl.value) : (fromVal || '');
  const userVal = userEl ? stripInvisibleChars(userEl.value) : fromVal;
  const passVal = passEl ? stripInvisibleChars(passEl.value) : '';

  const vHost = validateFieldValue('hostname_or_ip', hostVal, { required: true, label: 'SMTP Server Host' });
  if (!vHost.ok) { markInputInvalid(hostEl, vHost.error); return; }
  const vPort = validateFieldValue('port', portVal, { required: true, label: 'SMTP Port' });
  if (!vPort.ok) { markInputInvalid(portEl, vPort.error); return; }
  const vFrom = validateFieldValue('email', fromVal, { required: true, label: 'Sender Email (From)' });
  if (!vFrom.ok) { markInputInvalid(fromEl, vFrom.error); return; }
  const vTo = validateFieldValue('email_list', toVal || fromVal, { required: true, label: 'Recipient Email (To)' });
  if (!vTo.ok) { markInputInvalid(toEl, vTo.error); return; }
  if (!passVal && !cfg.smtp_pass_set) {
    markInputInvalid(passEl, 'Enter an App-Specific Password to encrypt in the Hardware Vault.');
    return;
  }

  const restoreSmtpDraftInputs = () => {
    if (!state.smtpVaultModal) return;
    const setVal = (id, v) => { const el = document.getElementById(id); if (el && v !== undefined) el.value = v; };
    setVal('modal-smtp-host', hostVal);
    setVal('modal-smtp-port', portVal);
    setVal('modal-smtp-sec', secVal);
    setVal('modal-smtp-from', fromVal);
    setVal('modal-smtp-to', toVal);
    setVal('modal-smtp-user', userVal);
    setVal('modal-smtp-pass', passVal);
  };
  state.smtpVaultModal.saving = true;
  renderContentArea();
  restoreSmtpDraftInputs();
  showFlightProgressModal('Encrypting SMTPS Credentials...', 'Sealing email credentials in AES-256 Hardware Vault — please wait...', 0);
  try {
    const payload = {
      smtp_host: vHost.value,
      smtp_port: String(vPort.value || COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS),
      smtp_security: secVal === 'tls' ? 'smtps' : secVal,
      smtp_from: vFrom.value,
      smtp_to: vTo.value,
      smtp_user: (userVal && !userVal.includes('••••')) ? userVal : vFrom.value
    };
    if (passVal && !passVal.includes('••••')) {
      payload.smtp_pass = passVal;
    }
    const baseMtime = Number(state.notifications?.mtime || 0) || 0;
    if (baseMtime > 0) payload.base_mtime = baseMtime;
    const res = await callRpc('saveNotifications', payload);
    if (res && res.status === 'ok') {
      state.notifications.mtime = Number(res.mtime || 0) || 0;
      cfg.smtp_host = payload.smtp_host;
      cfg.smtp_port = payload.smtp_port;
      cfg.smtp_security = payload.smtp_security;
      cfg.smtp_from = payload.smtp_from;
      cfg.smtp_to = payload.smtp_to;
      cfg.smtp_user = payload.smtp_user;
      cfg.smtp_pass_set = true;
      state.smtpVaultModal = null;
      showToast('🔒 Email & SMTP credentials encrypted and saved in Hardware Vault!', 'success');
    } else if (res && res.status === 'conflict') {
      state.notifications.mtime = (res.current_mtime !== undefined && res.current_mtime !== null)
        ? (Number(res.current_mtime) || 0)
        : 0;
      showToast(CONFLICT_TOAST_MSG, 'warning');
      if (state.smtpVaultModal) state.smtpVaultModal.saving = false;
    } else if (res && res.status === 'busy') {
      if (state.smtpVaultModal) state.smtpVaultModal.saving = false;
    } else {
      showToast(res?.message || 'Failed to save SMTP Vault credentials.', 'error');
      if (state.smtpVaultModal) state.smtpVaultModal.saving = false;
    }
  } catch (e) {
    showToast('Error saving SMTP Vault credentials: ' + e.message, 'error');
    if (state.smtpVaultModal) state.smtpVaultModal.saving = false;
  } finally {
    renderContentArea();
    restoreSmtpDraftInputs();
    hideFlightProgressModal();
  }
};

// Hybrid Support Email Composer Modal (Pre-populates Router Support Request ID + Body + Report)
window.openSupportEmailModal = async function() {
  showFlightProgressModal('Preparing Support Email Composer...', 'Loading Support Request ID & sanitized diagnostic report — please wait...', 100);
  try {
    const nRes = await callRpc('getNotifications').catch(() => null);
    if (nRes && nRes.status === 'ok') {
      hydrateNotificationsConfigFromRpc(nRes);
    }
    const freshDbg = await callRpc('getDebugStatus').catch(() => null);
    if (freshDbg && freshDbg.status === 'ok') {
      state.debugRecorder.data = freshDbg;
    }
  } catch (e) {
    console.warn(e);
  } finally {
    hideFlightProgressModal();
  }

  const d = state.debugRecorder?.data || {};
  const an = state.debugRecorder?.analyzer || {};
  const hasReport = Boolean(d.has_report && d.report_text);
  const repText = hasReport ? String(d.report_text) : '';
  const repReqMatch = repText.match(/Support Request ID\s*:\s*(REQ-[A-Z0-9]{4}-[A-Z0-9]{4})/i) || repText.match(/\b(REQ-[A-Z0-9]{4}-[A-Z0-9]{4})\b/);
  const embeddedReqId = repReqMatch ? repReqMatch[1].toUpperCase() : '';
  const rawReqId = d.request_id || an.request_id || '';
  const reqIdUnlocked = Boolean((d.req_id_unlocked || d.request_id_unlocked || an.req_id_unlocked || an.request_id_unlocked) && rawReqId && rawReqId !== 'LOCKED');
  const reqId = embeddedReqId || (reqIdUnlocked ? rawReqId : 'REQ-PENDING (Run Self-Analyzer to Unlock)');
  const board = state.status?.board || state.status?.device_model || state.status?.board_name || 'Router';
  const owVer = state.status?.openwrt_version || COCKPIT_DEFAULTS.OPENWRT_FALLBACK_VER;
  const wgoVer = state.status?.version || state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
  const analyzerTime = d.analyzer_at || d.self_analysis_time || an.analyzed_at || d.analyzer_last_run_iso || 'Not yet run';
  const isDiscreet = isDiscreetModeActive();

  const subject = isDiscreet
    ? `[Router Diagnostics] Request ID: ${reqId} — ${board} (OpenWrt ${owVer})`
    : `[WGOPilot Support] Request ID: ${reqId} — ${board} (OpenWrt ${owVer})`;
  const headerBlock = [
    '====================================================================',
    isDiscreet ? 'ROUTER DIAGNOSTIC REQUEST & SUMMARY' : 'WGOPILOT ROUTER SUPPORT REQUEST & DIAGNOSTIC SUMMARY',
    '====================================================================',
    `Router Support Request ID : ${reqId}`,
    `${isDiscreet ? 'Gateway Version ' : 'WGOPilot Version'}          : v${wgoVer}`,
    `Router Model / Firmware   : ${board} (OpenWrt ${owVer})`,
    `Self-Analyzer Timestamp   : ${analyzerTime}`,
    `Sanitized Report Ready    : ${hasReport ? `YES (${COCKPIT_DEFAULTS.PATHS.DEBUG_REPORT})` : 'NO (Summary Only)'}`,
    '====================================================================',
    '',
    'USER DESCRIPTION OF ISSUE:',
    '[Please describe what you were doing and what happened here]',
    '',
    '====================================================================',
    hasReport ? 'ATTACHED REDACTED FLIGHT RECORDER REPORT:' : 'NOTE: Run Debug Trace or Self-Analyzer to attach full diagnostics.',
    '====================================================================',
    hasReport ? d.report_text : ''
  ].join('\n');

  state.supportEmailModal = {
    open: true,
    sending: false,
    toEmail: isDiscreet ? '' : 'wgopilot.keybot@gmail.com',
    subject,
    userNote: '',
    bodyPreview: headerBlock,
    reqId,
    hasReport
  };
  renderContentArea();
};

window.closeSupportEmailModal = function() {
  state.supportEmailModal = null;
  renderContentArea();
};

// Option A: Zero-Storage Local Email Client (Copies full body to clipboard + opens mailto:)
window.openSupportMailtoClient = async function() {
  const m = state.supportEmailModal;
  if (!m) return;
  const toEl = document.getElementById('sup-email-to');
  const subjEl = document.getElementById('sup-email-subject');
  const noteEl = document.getElementById('sup-email-note');
  const bodyEl = document.getElementById('sup-email-body');

  const rawTo = (toEl ? toEl.value.trim() : m.toEmail) || 'wgopilot.keybot@gmail.com';
  const vTo = validateFieldValue('email_list', rawTo, { required: true, label: 'Recipient Support / Destination Email' });
  if (!vTo.ok) { markInputInvalid(toEl, vTo.error); return; }
  const subj = (subjEl ? subjEl.value.trim() : m.subject) || m.subject;
  const note = (noteEl ? noteEl.value.trim() : '') || '[See description above]';
  m.toEmail = vTo.value;
  m.userNote = noteEl ? noteEl.value.trim() : m.userNote;
  let fullBody = bodyEl ? bodyEl.value : m.bodyPreview;
  if (note && fullBody.includes('[Please describe what you were doing and what happened here]')) {
    fullBody = fullBody.replace('[Please describe what you were doing and what happened here]', note);
  }

  await copyTextToClipboard(fullBody, '📋 Full Support Report & Request ID copied to clipboard!');

  // Mailto URLs have ~1900 char limit across OS handlers; include header + Request ID in mailto body and prompt paste if truncated
  const shortMailtoBody = fullBody.length > 1600
    ? (fullBody.slice(0, 1550) + '\n\n... [Full redacted report copied to your clipboard — press Ctrl+V / Cmd+V to paste full report]')
    : fullBody;
  const mailtoHref = `mailto:${vTo.value.split(',').map(s => encodeURIComponent(s.trim())).join(',')}?subject=${encodeURIComponent(subj)}&body=${encodeURIComponent(shortMailtoBody)}`;
  window.location.href = mailtoHref;
};

// Option B: Direct Router SMTPS Dispatch (Uses Vault credentials + WAN route bypass if VPN is down)
window.sendSupportEmailViaRouter = async function() {
  const m = state.supportEmailModal;
  if (!m || m.sending) return;
  const cfg = state.notifications.config;
  if (!cfg.smtp_host || !cfg.smtp_from || !cfg.smtp_pass_set) {
    showToast('Configure SMTPS Vault credentials first (or use "Open in My Default Email App").', 'warn');
    window.openSmtpVaultSetupModal();
    return;
  }
  const toEl = document.getElementById('sup-email-to');
  const noteEl = document.getElementById('sup-email-note');
  const toAddr = (toEl ? toEl.value.trim() : '') || 'wgopilot.keybot@gmail.com';
  const vTo = validateFieldValue('email_list', toAddr, { required: true, label: 'Recipient Support / Destination Email' });
  if (!vTo.ok) { markInputInvalid(toEl, vTo.error); return; }

  const userNote = noteEl ? noteEl.value.trim() : '';
  m.toEmail = vTo.value;
  m.userNote = userNote;
  m.sending = true;
  renderContentArea();
  showFlightProgressModal('Dispatching Support Email...', 'Sending sanitized report via router SMTPS engine — please wait...', 0);
  try {
    const res = await callRpc('sendSupportEmail', { to_email: vTo.value, user_note: userNote });
    if (res && res.status === 'ok') {
      showToast(res.message || `✓ Support Email (ID: ${m.reqId}) dispatched via SMTPS!`, 'success');
      state.supportEmailModal = null;
    } else {
      showToast(res?.message || 'SMTPS delivery failed. Check SMTP settings or use Default Email App.', 'error');
      if (state.supportEmailModal) state.supportEmailModal.sending = false;
    }
  } catch (e) {
    showToast('Error dispatching Support Email: ' + e.message, 'error');
    if (state.supportEmailModal) state.supportEmailModal.sending = false;
  } finally {
    renderContentArea();
    hideFlightProgressModal();
  }
};

// Test Notification Alert (Supports both instant test of saved settings and Save & Send Live Test Alert)
export async function testNotificationAlert(opts = {}) {
  const skipSave = Boolean(opts && opts.skipSave);
  if (state.notifications.testing) return;
  if (!skipSave) {
    const savedOk = await saveNotificationConfig({ forceEnable: true });
    if (!savedOk) return;
  }
  state.notifications.testing = true;
  state.notifications.testingMode = skipSave ? 'saved' : 'save_and_test';
  state.notifications.testResult = null;
  renderContentArea();

  showFlightProgressModal(
    skipSave ? 'Sending Live Test Alert...' : 'Saving & Sending Live Test Alert...',
    skipSave
      ? 'Dispatching live test notification using your existing saved router settings...'
      : 'Saved current on-screen alert settings — dispatching live test notification from router...',
    0
  );

  try {
    const res = await callRpc('testNotification');
    state.notifications.testResult = res;
    if (res && res.status === 'ok') {
      showToast(res.message || '✓ Live test alert sent! Check your device.', 'success');
    } else if (res && res.message) {
      showToast(res.message, 'error');
    }
  } catch (e) {
    const errMsg = e.message || 'Communication test timeout or network error.';
    state.notifications.testResult = {
      status: 'error',
      message: errMsg
    };
    showToast(errMsg, 'error');
  } finally {
    state.notifications.testing = false;
    state.notifications.testingMode = null;
    renderContentArea();
    hideFlightProgressModal();
  }
}

// Self-Healing Repair Wizard (Maintenance Hangar)
export async function runWebRepairWizard() {
  if (state.repairWizard.running) return;
  state.repairWizard.running = true;
  renderContentArea();
  showFlightProgressModal('Running Self-Healing Repair Wizard...', 'Auditing & repairing tunnel, firewall, DNS & routing rules — please wait...', 0);

  try {
    const res = await callRpc('runRepairWizard');
    state.repairWizard.steps = res?.steps || [];
    state.repairWizard.status = res?.status || 'ok';
    state.repairWizard.message = res?.message || 'Self-healing repair audit complete.';
    await refreshTelemetry({ force: true });
    showToast(state.repairWizard.message, res?.status === 'error' ? 'error' : 'success');
  } catch (e) {
    state.repairWizard.steps = [];
    state.repairWizard.status = 'error';
    state.repairWizard.message = 'Repair wizard failed: ' + e.message;
    showToast('Repair wizard failed: ' + e.message, 'error');
  } finally {
    state.repairWizard.running = false;
    updateTelemetryUI();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.runWebRepairWizard = runWebRepairWizard;

// Rebuild Server Cache & Sync Airport DB (Maintenance Hangar)
export async function rebuildServerCache() {
  if (state._rebuildingServerCache) return;
  state._rebuildingServerCache = true;
  showToast('Rebuilding live VPN server cache...', 'info');
  showFlightProgressModal('Rebuilding Live Server Cache...', 'Refreshing provider server catalog & load metrics — please wait...', 0);
  try {
    const res = await callRpc('rebuildCache');
    if (res && res.status === 'ok') {
      showToast(res.message || 'Server cache rebuilt successfully!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not rebuild server cache.', 'error');
    }
    hideFlightProgressModal();
    await Promise.all([
      fetchRouteData('maintenance', { silent: true }),
      refreshTelemetry({ force: true })
    ]);
    renderContentArea();
  } catch (e) {
    showToast('Cache rebuild failed: ' + e.message, 'error');
  } finally {
    state._rebuildingServerCache = false;
    hideFlightProgressModal();
  }
}
window.rebuildServerCache = rebuildServerCache;

export async function syncAirportDb() {
  if (state._syncingAirportDb) return;
  state._syncingAirportDb = true;
  showToast('Syncing global airport code database...', 'info');
  showFlightProgressModal('Syncing Airport Code Database...', 'Updating IATA/city destination mappings on router — please wait...', 0);
  try {
    const res = await callRpc('syncAirports');
    if (res && res.status === 'ok') {
      showToast(res.message || 'Airport code database synced successfully!', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not sync airport database.', 'error');
    }
    hideFlightProgressModal();
    await Promise.all([
      fetchRouteData('maintenance', { silent: true }),
      refreshTelemetry({ force: true })
    ]);
    renderContentArea();
  } catch (e) {
    showToast('Airport DB sync failed: ' + e.message, 'error');
  } finally {
    state._syncingAirportDb = false;
    hideFlightProgressModal();
  }
}
window.syncAirportDb = syncAirportDb;

// Update Cron Job Schedule (Maintenance Hangar)
export async function setCronJobSchedule(job, schedule) {
  if (!job || !schedule) return;
  const cronJobsList = Array.isArray(state.maintenance?.cron?.jobs) ? state.maintenance.cron.jobs : [];
  const matchedJob = cronJobsList.find(j => j.id === job || j.job === job || j.script === job || (j.id && job.replace(/\.sh$/, '') === j.id));
  const prevSchedule = matchedJob?.schedule ?? ((state.cronJobs && state.cronJobs[job]) ? state.cronJobs[job].schedule : null);
  try {
    let res = await callRpc('setCronSchedule', { job, schedule });
    if (res && res.status === 'error' && job.endsWith('.sh')) {
      res = await callRpc('setCronSchedule', { job: job.replace(/\.sh$/, ''), schedule });
    }
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && state.cardPopup.cardId === 'maint-cron' && prevSchedule !== null && prevSchedule !== schedule) {
        if (typeof recordPopupUndo === 'function') {
          recordPopupUndo('Revert Cron Schedule for ' + job, async () => {
            await callRpc('setCronSchedule', { job, schedule: prevSchedule });
            await fetchRouteData('maintenance', { silent: true });
          });
        }
      }
      showToast(res.message || `Updated schedule for ${job}.`, 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || `Could not update schedule for ${job}.`, 'error');
    }
  } catch (e) {
    showToast('Failed to update cron schedule: ' + e.message, 'error');
  }
  await Promise.all([
    fetchRouteData('maintenance', { silent: true }),
    refreshTelemetry({ force: true })
  ]);
  renderContentArea();
}
window.setCronJobSchedule = setCronJobSchedule;

function extractSecretsFromRawConf(rawText, isOvpn) {
  const secrets = { PrivateKey: '', PresharedKey: '', PublicKey: '', ovpnBlocks: {} };
  const txt = String(rawText || '');
  if (!isOvpn) {
    for (const rawLn of txt.split(/\r?\n/)) {
      const ln = rawLn.trim();
      if (!ln || ln.startsWith('#')) continue;
      const mPriv = ln.match(/^PrivateKey\s*=\s*(.+)$/i);
      if (mPriv && !mPriv[1].includes('PROTECTED_IN_VAULT') && !mPriv[1].startsWith('VAULT_MANAGED')) {
        secrets.PrivateKey = stripInvisibleChars(mPriv[1]);
      }
      const mPsk = ln.match(/^PresharedKey\s*=\s*(.+)$/i);
      if (mPsk && !mPsk[1].includes('PROTECTED_IN_VAULT') && !mPsk[1].startsWith('VAULT_MANAGED')) {
        secrets.PresharedKey = stripInvisibleChars(mPsk[1]);
      }
      const mPub = ln.match(/^PublicKey\s*=\s*(.+)$/i);
      if (mPub && !mPub[1].includes('PROTECTED_IN_VAULT')) {
        secrets.PublicKey = stripInvisibleChars(mPub[1]);
      }
    }
  } else {
    for (const tag of ['key', 'tls-auth', 'tls-crypt', 'tls-crypt-v2']) {
      const re = new RegExp(`<${tag}>([\\s\\S]*?)<\\/${tag}>`, 'i');
      const m = txt.match(re);
      if (m && !m[1].includes('[PROTECTED_IN_VAULT]')) {
        secrets.ovpnBlocks[tag] = m[0];
      }
    }
  }
  return secrets;
}

function applySecretsToConfText(confText, secrets, reveal, isOvpn) {
  let out = String(confText || '');
  if (!isOvpn) {
    if (reveal && secrets) {
      if (secrets.PrivateKey) {
        out = out.replace(/^(\s*PrivateKey\s*=\s*)(\[PROTECTED_IN_VAULT\]|VAULT_MANAGED[^\r\n]*)$/gim, `$1${secrets.PrivateKey}`);
      }
      if (secrets.PresharedKey) {
        out = out.replace(/^(\s*PresharedKey\s*=\s*)(\[PROTECTED_IN_VAULT\]|VAULT_MANAGED[^\r\n]*)$/gim, `$1${secrets.PresharedKey}`);
      }
      if (secrets.PublicKey) {
        out = out.replace(/^(\s*PublicKey\s*=\s*)(\[PROTECTED_IN_VAULT\])$/gim, `$1${secrets.PublicKey}`);
      }
    } else {
      out = out
        .replace(/^(\s*PrivateKey\s*=\s*)([^\r\n]+)$/gim, '$1[PROTECTED_IN_VAULT]')
        .replace(/^(\s*PresharedKey\s*=\s*)([^\r\n]+)$/gim, '$1[PROTECTED_IN_VAULT]')
        .replace(/^(\s*PublicKey\s*=\s*)([^\r\n]+)$/gim, '$1[PROTECTED_IN_VAULT]');
    }
  } else {
    for (const tag of ['key', 'tls-auth', 'tls-crypt', 'tls-crypt-v2']) {
      const re = new RegExp(`<${tag}>[\\s\\S]*?<\\/${tag}>`, 'gi');
      if (reveal && secrets?.ovpnBlocks?.[tag]) {
        out = out.replace(re, secrets.ovpnBlocks[tag]);
      } else {
        out = out.replace(re, `<${tag}>\n[PROTECTED_IN_VAULT]\n</${tag}>`);
      }
    }
  }
  return out;
}

// Vault-Aware View / Edit Config (.conf / .ovpn) Modal (D-05)
export async function viewConfigModal(filename) {
  if (!filename) return;
  showFlightProgressModal(`Loading ${filename}...`, 'Reading configuration from Hardware Vault — please wait...', 100);
  try {
    const res = await callRpc('viewConfig', { filename });
    if (res && (res.status === 'ok' || res.content !== undefined || res.conf !== undefined)) {
      const isOvpn = String(res.filename || filename).toLowerCase().endsWith('.ovpn');
      const rawContent = String(res.content ?? res.conf ?? res.text ?? '');
      const maskedContent = applySecretsToConfText(rawContent, null, false, isOvpn);
      state.viewConfigModal = {
        filename: res.filename || filename,
        newFilename: null,
        keepOld: true,
        path: res.path || (isOvpn ? `/etc/wgopilot/ovpn_config/${filename}` : `/etc/wgopilot/wg_config/${filename}`),
        content: maskedContent,
        initialContent: maskedContent,
        dirty: false,
        keysRevealed: false,
        draftSecrets: null,
        validationError: null,
        validationField: null,
        conflictMessage: null,
        mtime: Number(res.mtime || 0) || 0
      };
      renderContentArea();
    } else {
      showToast(res?.message || `Could not read ${filename}.`, 'error');
    }
  } catch (e) {
    showToast(`Failed to open ${filename}: ` + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.viewConfigModal = viewConfigModal;

export async function toggleViewConfigKeys() {
  const vc = state.viewConfigModal;
  if (!vc) return;
  const txtEl = document.getElementById('view-conf-textarea');
  if (txtEl) vc.content = txtEl.value;
  const isOvpn = String(vc.newFilename || vc.filename || '').toLowerCase().endsWith('.ovpn');

  // Instant 1-Click Hide Keys (preserves any unsaved key edits in vc.draftSecrets!)
  if (vc.keysRevealed) {
    const currentSecrets = extractSecretsFromRawConf(vc.content, isOvpn);
    vc.draftSecrets = {
      ...(vc.draftSecrets || {}),
      PrivateKey: currentSecrets.PrivateKey || vc.draftSecrets?.PrivateKey || '',
      PresharedKey: currentSecrets.PresharedKey || vc.draftSecrets?.PresharedKey || '',
      PublicKey: currentSecrets.PublicKey || vc.draftSecrets?.PublicKey || '',
      ovpnBlocks: { ...(vc.draftSecrets?.ovpnBlocks || {}), ...(currentSecrets.ovpnBlocks || {}) }
    };
    vc.content = applySecretsToConfText(vc.content, vc.draftSecrets, false, isOvpn);
    vc.keysRevealed = false;
    renderContentArea();
    showToast('🔒 Keys hidden in editor (any unsaved key edits are preserved).', 'info');
    return;
  }

  // Reveal Keys: If user already revealed (or imported a replacement file) in this session, restore from vc.draftSecrets instead of pulling from Vault again!
  if (!vc.draftSecrets) {
    const ok = await showCockpitConfirm(
      `Reveal decrypted keys in the editor for "${vc.filename}"?\n\nAnyone looking at your screen will be able to see them. You can click "🔒 Hide Keys" at any time in 1 click to mask them again.`,
      { title: '🔓 Reveal Protected Keys in Editor', confirmText: 'Reveal Keys', danger: false }
    );
    if (!ok) return;
    try {
      const res = await callRpc('exportConfig', { filename: vc.filename });
      const unmasked = String(res?.content ?? res?.conf ?? '');
      if (!unmasked) {
        showToast(res?.message || 'Could not decrypt keys from Hardware Vault.', 'error');
        return;
      }
      vc.draftSecrets = extractSecretsFromRawConf(unmasked, isOvpn);
      vc.initialSecrets = JSON.parse(JSON.stringify(vc.draftSecrets));
    } catch (e) {
      showToast('Failed to reveal keys: ' + e.message, 'error');
      return;
    }
  }

  vc.content = applySecretsToConfText(vc.content, vc.draftSecrets, true, isOvpn);
  vc.keysRevealed = true;
  renderContentArea();
}
window.toggleViewConfigKeys = toggleViewConfigKeys;

export function toggleViewConfigKeepOld() {
  const vc = state.viewConfigModal;
  if (!vc) return;
  vc.keepOld = vc.keepOld === false ? true : false;
  renderContentArea();
}
window.toggleViewConfigKeepOld = toggleViewConfigKeepOld;

export async function handleReplaceConfigFromFile(file) {
  const vc = state.viewConfigModal;
  if (!vc || !file) return;
  const rawName = String(file.name || '').trim().replace(/[^a-zA-Z0-9_.-]/g, '');
  if (!rawName.endsWith('.conf') && !rawName.endsWith('.ovpn')) {
    showToast('Please select a valid .conf or .ovpn configuration file.', 'error');
    return;
  }
  const isOvpn = rawName.toLowerCase().endsWith('.ovpn');
  const rawNewText = await file.text();
  const newText = isOvpn ? rawNewText.replace(/[\u200B-\u200D\uFEFF]/g, '').replace(/\u00A0/g, ' ').trim() : stripInvisibleChars(rawNewText);
  vc.draftSecrets = extractSecretsFromRawConf(newText, isOvpn);
  vc.content = applySecretsToConfText(newText, vc.draftSecrets, vc.keysRevealed, isOvpn);
  vc.validationError = null;
  vc.validationField = null;
  vc.replacedFromFile = true;
  vc.dirty = true;

  if (rawName && rawName !== vc.filename) {
    const adoptNew = await showCockpitConfirm(
      `The imported file has a different filename ("${rawName}") than the current profile ("${vc.filename}").\n\nWould you like to adopt the new filename "${rawName}" across WGOPilot (automatically updating any Standby / Active profile references)?\n\n• Click "Adopt New Filename" to rename to ${rawName}\n• Click "Keep Current Name" to update ${vc.filename} in place`,
      { title: '🔄 Adopt New Profile Filename?', confirmText: `Adopt "${rawName}"`, cancelText: `Keep "${vc.filename}"` }
    );
    if (adoptNew) {
      vc.newFilename = rawName;
      const keepOld = await showCockpitConfirm(
        `When saving "${rawName}", would you also like to keep the previous "${vc.filename}" file on the router as a fallback copy, or delete the old file?`,
        { title: '📁 Keep Previous Config File as Fallback?', confirmText: `Keep Old "${vc.filename}"`, cancelText: `Delete Old "${vc.filename}"` }
      );
      vc.keepOld = Boolean(keepOld);
    } else {
      vc.newFilename = null;
      vc.keepOld = true;
    }
  }
  renderContentArea();
  showToast(`Loaded "${rawName}" into editor. Review and click "💾 Save & Protect in Vault" to apply.`, 'info');
}
window.handleReplaceConfigFromFile = handleReplaceConfigFromFile;

export function inspectConfMtuWarning(content, isOvpn = false) {
  if (isOvpn || !content) return { valid: true, mtu: 0, error: '', ipv6Warning: '' };
  const lines = String(content).split(/\r?\n/);
  let section = '';
  let mtuRaw = '';
  for (const rawLn of lines) {
    const ln = rawLn.replace(/[ \t]*[#;].*$/, '').trim();
    if (!ln) continue;
    if (/^\[[ \t]*interface[ \t]*\]$/i.test(ln)) { section = 'interface'; continue; }
    if (/^\[[^\]]+\]$/.test(ln)) { section = 'other'; continue; }
    if (section === 'interface') {
      const m = /^MTU[ \t]*=[ \t]*(.+)$/i.exec(ln);
      if (m) mtuRaw = m[1].trim();
    }
  }
  if (!mtuRaw) return { valid: true, mtu: 0, error: '', ipv6Warning: '' };
  const minMtu = COCKPIT_DEFAULTS.MTU_MIN ?? 1200;
  const maxMtu = COCKPIT_DEFAULTS.MTU_MAX ?? 1500;
  if (!/^\d+$/.test(mtuRaw)) {
    return { valid: false, mtu: 0, error: `Invalid MTU "${mtuRaw}" under [Interface] (must be ${minMtu}–${maxMtu}).`, ipv6Warning: '' };
  }
  const n = Number(mtuRaw);
  if (n < minMtu || n > maxMtu) {
    return { valid: false, mtu: n, error: `Invalid MTU ${n} under [Interface] (must be ${minMtu}–${maxMtu}).`, ipv6Warning: '' };
  }
  const ipv6Mode = String(state.settings?.ipv6_mode || state.status?.ipv6_mode || 'block').toLowerCase();
  const ipv6Warning = (n < 1280 && ipv6Mode !== 'block')
    ? '⚠️ Note: IPv6 requires MTU >= 1280 (RFC 8200). Consider 1280+ or setting IPv6 Policy to Block.'
    : '';
  return { valid: true, mtu: n, error: '', ipv6Warning };
}
window.inspectConfMtuWarning = inspectConfMtuWarning;

export async function saveViewConfigModal() {
  const vc = state.viewConfigModal;
  if (!vc) return false;
  const isOvpn = String(vc.newFilename || vc.filename || '').toLowerCase().endsWith('.ovpn');
  const txtEl = document.getElementById('view-conf-textarea');
  if (txtEl) vc.content = isOvpn ? txtEl.value.replace(/[\u200B-\u200D\uFEFF]/g, '').replace(/\u00A0/g, ' ').trim() : stripInvisibleChars(txtEl.value);

  // If keys are currently hidden in the editor but the user edited them (or replaced from file) earlier, merge vc.draftSecrets before sending!
  let payloadContent = vc.content;
  if (!vc.keysRevealed && vc.draftSecrets) {
    payloadContent = applySecretsToConfText(vc.content, vc.draftSecrets, true, isOvpn);
  }

  const mtuInfo = inspectConfMtuWarning(payloadContent, isOvpn);
  if (!mtuInfo.valid) {
    vc.validationError = mtuInfo.error;
    vc.validationField = 'MTU';
    renderContentArea();
    showToast('⚠️ ' + vc.validationError, 'error');
    return false;
  }

  const savePayload = {
    filename: vc.filename,
    new_filename: vc.newFilename || vc.filename,
    keep_old: vc.keepOld !== false,
    content: payloadContent
  };
  if (Number(vc.mtime || 0) > 0) {
    savePayload.base_mtime = Number(vc.mtime);
  }

  showFlightProgressModal('Validating & Saving Profile...', 'Validating cryptographic keys & encrypting in AES-256 Hardware Vault...', 0);
  try {
    const res = await callRpc('saveEditedConfig', savePayload);
    if (res && res.status === 'ok') {
      vc.mtime = Number(res.mtime || 0) || 0;
      vc.conflictMessage = null;
      showToast(res.message || `✓ Saved ${res.filename || vc.filename} & protected keys in Hardware Vault!`, 'success');
      if (mtuInfo.ipv6Warning || res.warning) {
        showToast(mtuInfo.ipv6Warning || (`⚠️ ${res.warning}`), 'warning');
      }
      state.viewConfigModal = null;
      await fetchRouteData('configs');
      renderContentArea();
      return true;
    } else if (res && res.status === 'conflict') {
      vc.mtime = (res.current_mtime !== undefined && res.current_mtime !== null)
        ? (Number(res.current_mtime) || 0)
        : 0;
      vc.validationError = null;
      vc.validationField = null;
      vc.conflictMessage = res.message || 'Another session updated this profile while you were editing. Review or click Save again to overwrite, or Reload to load the latest.';
      renderContentArea();
      showToast(CONFLICT_TOAST_MSG, 'warning');
      return false;
    } else if (res && res.status === 'busy') {
      return false;
    } else {
      vc.conflictMessage = null;
      vc.validationError = res?.message || 'Configuration validation failed. Please review your keys and settings below.';
      vc.validationField = res?.field || '';
      renderContentArea();
      showToast('⚠️ ' + vc.validationError, 'error');
      return false;
    }
  } catch (e) {
    vc.validationError = 'Save error: ' + e.message;
    renderContentArea();
    showToast('Failed to save configuration: ' + e.message, 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.saveViewConfigModal = saveViewConfigModal;

export async function closeViewConfigModal() {
  const vc = state.viewConfigModal;
  if (!vc) return;
  const txtEl = document.getElementById('view-conf-textarea');
  if (txtEl) {
    vc.content = txtEl.value;
    const isOvpn = String(vc.newFilename || vc.filename || '').toLowerCase().endsWith('.ovpn');
    const normInit = applySecretsToConfText(String(vc.initialContent || '').replace(/\r\n/g, '\n'), null, false, isOvpn);
    const normCur = applySecretsToConfText(String(vc.content || '').replace(/\r\n/g, '\n'), null, false, isOvpn);
    const curSecrets = vc.initialSecrets
      ? extractSecretsFromRawConf(vc.keysRevealed ? vc.content : applySecretsToConfText(vc.content, vc.draftSecrets, true, isOvpn), isOvpn)
      : null;
    const secretsDirty = Boolean(vc.initialSecrets && curSecrets && JSON.stringify(curSecrets) !== JSON.stringify(vc.initialSecrets));
    const isRenamed = Boolean(vc.newFilename && vc.newFilename !== vc.filename);
    vc.dirty = (normCur !== normInit) || secretsDirty || Boolean(vc.replacedFromFile) || isRenamed;
  }
  if (vc.dirty) {
    const choice = await showUnsavedChangesModal(`Tunnel Profile "${vc.newFilename || vc.filename}"`);
    if (choice === 'cancel') return;
    if (choice === 'save') {
      const saved = await saveViewConfigModal();
      if (!saved) return;
      return;
    }
  }
  state.viewConfigModal = null;
  renderContentArea();
}
window.closeViewConfigModal = closeViewConfigModal;

export async function exportConfigWithKeys(filename) {
  if (!filename) return;
  const vc = state.viewConfigModal;
  if (vc && (vc.filename === filename || vc.newFilename === filename)) {
    const isRenamed = Boolean(vc.newFilename && vc.newFilename !== vc.filename);
    if (vc.dirty || isRenamed) {
      const proceedExport = await showCockpitConfirm(
        `You have unsaved edits or a pending rename in the open editor for "${vc.newFilename || vc.filename}".\n\nExporting now downloads the last SAVED copy on the router (without your unsaved changes). Save first if you want your latest edits included.\n\nExport the last saved router copy anyway?`,
        { title: '⚠️ Unsaved Editor Changes Before Export', confirmText: 'Export Last Saved Copy', cancelText: 'Cancel & Save First', danger: false }
      );
      if (!proceedExport) return;
    }
  }
  const isOvpn = String(filename).toLowerCase().endsWith('.ovpn');
  const ok = await showCockpitConfirm(
    isOvpn
      ? `Exporting "${filename}" outside of WGOPilot re-inserts any stored service credentials or private keys for OpenVPN® from the router's AES-256 Hardware Vault into the downloaded .ovpn file so external apps compatible with OpenVPN® can use it.\n\n` +
        `Anyone who obtains this exported .ovpn file may be able to access your VPN tunnel. Store it securely and delete temporary copies after importing.\n\n` +
        `Proceed with exporting ${filename}?`
      : `Exporting "${filename}" outside of WGOPilot re-inserts your decrypted PrivateKey (and PresharedKey, if present) from the router's AES-256 Hardware Vault back into the downloaded .conf file so external WireGuard apps can use it.\n\n` +
        `Anyone who obtains this exported .conf file can access your VPN tunnel. Store it securely and delete temporary copies after importing.\n\n` +
        `Proceed with exporting ${filename}?`,
    { title: isOvpn ? '⚠️ Security Warning — Export Decrypted .ovpn' : '⚠️ Security Warning — Export Decrypted .conf', confirmText: isOvpn ? 'Export .ovpn' : 'Export .conf', danger: true }
  );
  if (!ok) return;
  try {
    const res = await callRpc('exportConfig', { filename });
    const content = String(res?.content ?? res?.conf ?? '');
    if (!res || res.status === 'error' || !content) {
      showToast(res?.message || `Could not export ${filename}.`, 'error');
      return;
    }
    downloadBlobFile(res.filename || filename, content, 'text/plain;charset=utf-8', 300);
    showToast(`Exported ${res.filename || filename} (${isOvpn ? 'OpenVPN® profile' : 'keys restored'}). Keep this file secure!`, 'warning');
  } catch (e) {
    showToast(formatUserError(e, `Failed to export ${filename}`), 'error');
  }
}
window.exportConfigWithKeys = exportConfigWithKeys;

// Save Live Server from City Picker to /etc/wgopilot/wg_config/ (.conf)
export async function saveServerToConf(hostname, ip, pubkey, city) {
  if (!hostname) return;
  try {
    const res = await callRpc('saveServerConfig', {
      hostname: String(hostname),
      ip: String(ip || ''),
      pubkey: String(pubkey || ''),
      city: String(city || '')
    });
    if (res && res.status === 'ok') {
      showToast(
        res.message || `Saved ${res.filename || hostname.split('.')[0] + '.conf'} to /etc/wgopilot/wg_config/!`,
        'success'
      );
    } else {
      showToast(res?.message || 'Could not save server .conf profile.', 'error');
    }
  } catch (e) {
    showToast('Failed to save .conf: ' + e.message, 'error');
  }
}
window.saveServerToConf = saveServerToConf;

// Run Multi-Server Regional / Standby Latency Benchmark
export async function runMultiLatencyBenchmark() {
  if (state.latencyBenchmark.running) return;
  state.latencyBenchmark.running = true;
  state.latencyBenchmark.error = null;
  renderContentArea();

  try {
    const res = await callRpc('runLatencyBenchmark');
    if (
      res &&
      (res.status === 'ok' ||
        Array.isArray(res.results) ||
        Array.isArray(res.targets) ||
        Array.isArray(res.servers) ||
        Array.isArray(res.endpoints) ||
        Array.isArray(res.benchmarks))
    ) {
      state.latencyBenchmark.results =
        res.results || res.targets || res.servers || res.endpoints || res.benchmarks || [];
      state.latencyBenchmark.error = null;
    } else {
      state.latencyBenchmark.error =
        res?.message || 'Unable to complete regional/standby latency benchmark.';
    }
  } catch (e) {
    state.latencyBenchmark.error = e.message || 'Latency benchmark timeout or error.';
  } finally {
    state.latencyBenchmark.running = false;
    renderContentArea();
  }
}
window.runMultiLatencyBenchmark = runMultiLatencyBenchmark;

// First-Flight Wizard Handlers
export function clearAllSecretInputsInDom(root = document) {
  try {
    root.querySelectorAll('input[data-secret-protected="1"], .secret-protected-input').forEach(inp => {
      if (inp.id && inp.id.startsWith('notif-input-')) return;
      inp.value = '';
      inp.setAttribute('type', 'password');
    });
  } catch (_) {}
}
window.clearAllSecretInputsInDom = clearAllSecretInputsInDom;

export function syncWizardFromLiveStatus({ syncProvider = false } = {}) {
  if (!state.wizard) return;
  const liveProv = String(state.status?.provider || '').trim().toLowerCase();
  const isProvConfigured = Boolean(state.status?.provider_configured || state.status?.connected || state.status?.has_vault_creds);
  if (syncProvider) {
    if (isProvConfigured && liveProv && liveProv !== 'none' && liveProv !== 'unconfigured') {
      state.wizard.provider = liveProv;
    } else if (!isProvConfigured) {
      state.wizard.provider = '';
    }
  }
  const liveGate = String(state.status?.gate_select || '').trim().toLowerCase();
  if (['pool', 'server', 'manual'].includes(liveGate)) {
    state.wizard.gateSelect = liveGate;
  }
  if (state.status?.server_group) state.wizard.serverGroup = state.status.server_group;
  if (state.status?.kill_switch_configured !== undefined) state.wizard.killSwitch = Boolean(state.status.kill_switch_configured);
  if (state.status?.autopilot_enabled !== undefined) state.wizard.autopilot = Boolean(state.status.autopilot_enabled);
  if (state.status?.auto_connect !== undefined) state.wizard.autoConnect = Boolean(state.status.auto_connect);
  if (state.status?.clock_sync_mode) state.wizard.clockSyncMode = state.status.clock_sync_mode;
  if (state.status?.ipv6_mode) state.wizard.ipv6Mode = state.status.ipv6_mode;
  if (state.status?.dns_mode) state.wizard.dnsMode = state.status.dns_mode;
  const rawCity = String(state.status?.city || state.status?.location || '').trim();
  const rawCityLow = rawCity.toLowerCase();
  const isPlaceholderLoc = !rawCity || rawCityLow === 'none' || rawCityLow === 'connected' || rawCityLow === 'disconnected' || rawCityLow.includes('native wan') || rawCityLow.includes('direct wan');
  const rawHost = String(state.status?.hostname || '').trim();
  if (!isPlaceholderLoc) {
    if (rawCity.includes(':')) {
      state.wizard.city = rawCity;
    } else {
      const mCc = rawCity.match(/\(([A-Za-z]{2})\)/);
      const slug = rawCity.split(':')[0].split('(')[0].split(',')[0].trim().toLowerCase().replace(/\s+/g, '-');
      if (slug && slug !== 'native-wan' && slug !== 'direct-wan') {
        state.wizard.city = mCc ? `${slug}:${mCc[1].toUpperCase()}` : slug;
      }
    }
  } else if (rawHost && rawHost.includes('.')) {
    const firstPart = rawHost.split('.')[0].toLowerCase().replace(/[0-9]+$/, '');
    if (firstPart && firstPart.length > 2) state.wizard.city = firstPart;
  }
}
window.syncWizardFromLiveStatus = syncWizardFromLiveStatus;

export async function setWizardStep(step) {
  if (state.currentRoute && state.currentRoute !== 'setup') {
    state.wizard.returnRoute = state.currentRoute;
    state.wizard.returnSection = state.routeSection?.[state.currentRoute] || 'all';
    syncWizardFromLiveStatus({ syncProvider: true });
  }
  state.wizard.step = step;
  renderContentArea();
  try {
    await hydrateSetupCatalogs();
    renderContentArea();
  } catch (e) {}
}

async function hydrateSetupCatalogs(isStaleFn = null) {
  const [vRes, dRes, cRes, ovRes] = await Promise.all([
    callRpc('getVaultStatus').catch(() => null),
    (!state.destinations || state.destinations.length === 0) ? callRpc('getDestinations').catch(() => null) : Promise.resolve(null),
    callRpc('getConfigs').catch(() => null),
    callRpc('getOvpnStatus').catch(() => null)
  ]);
  if (typeof isStaleFn === 'function' && isStaleFn()) return false;
  if (vRes) state.vaultStatus = vRes;
  if (cRes && Array.isArray(cRes.configs)) {
    state.configs = cRes.configs;
    state._configsLoadedOnce = true;
  }
  if (ovRes && ovRes.status === 'ok') {
    state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
  }
  if (dRes && Array.isArray(dRes.destinations)) {
    state.destinations = dRes.destinations;
    state.destinationsLoaded = true;
    if (dRes.aliases) state.aliases = dRes.aliases;
    if (dRes.airports) state.airports = dRes.airports;
    if (dRes.user_aliases) state.userAliases = dRes.user_aliases;
  }
  return true;
}

export async function saveWizardVaultCredential(secretType = 'key') {
  const prov = state.wizard.provider;
  if (!prov || prov === 'custom') return false;
  const isTok = secretType === 'token';
  const inputEl = document.getElementById(isTok ? 'wizard-vault-token' : 'wizard-vault-key');
  if (!inputEl) return false;
  let val = stripInvisibleChars(inputEl.value);
  const tokMeta = getProviderTokenPromptMeta(prov);
  if (isTok && tokMeta.stripWhitespace) {
    val = val.replace(/\s+/g, '');
  }
  const v = isTok
    ? validateProviderTokenInput(prov, val, `${prov.toUpperCase()} ${tokMeta.fullLabel}`)
    : validateFieldValue('wg_key', val, {
        required: true,
        label: `${prov.toUpperCase()} WireGuard Private Key`
      });
  if (!v.ok) {
    markInputInvalid(inputEl, v.error);
    return false;
  }
  const savedOk = await vaultActionUI(prov, isTok ? 'replace_token' : 'replace_key', v.value);
  if (!savedOk) {
    val = '';
    return false;
  }
  inputEl.value = '';
  inputEl.setAttribute('type', 'password');
  state.wizard.key = '';
  state.wizard.token = '';
  val = '';
  return true;
}
window.saveWizardVaultCredential = saveWizardVaultCredential;

export function setWizardProvider(prov) {
  const prev = String(state.wizard?.provider || '').trim().toLowerCase();
  const next = String(prov || '').trim().toLowerCase();
  state.wizard.provider = prov;
  if (prev !== next || String(state.destinationsProvider || '').toLowerCase() !== next) {
    clearDestinationCache();
  }
  renderContentArea();
}

export function skipFirstFlightWizardToCockpit() {
  safeStorageSet('sessionStorage', 'sys_gw_skip_first_flight', '1');
  state._autoLaunchedFirstFlight = true;
  navigate('cockpit');
}
window.skipFirstFlightWizardToCockpit = skipFirstFlightWizardToCockpit;

export function skipFirstFlightToBackupRestore() {
  safeStorageSet('sessionStorage', 'sys_gw_skip_first_flight', '1');
  state._autoLaunchedFirstFlight = true;
  navigate('backup');
}
window.skipFirstFlightToBackupRestore = skipFirstFlightToBackupRestore;

export function closeFirstFlightNextStepsModal() {
  document.getElementById('first-flight-next-steps-backdrop')?.remove();
}
window.closeFirstFlightNextStepsModal = closeFirstFlightNextStepsModal;

export function chainNextStepFeatureWizard(wizardId) {
  closeFirstFlightNextStepsModal();
  if (typeof window.openQuickSetupModal === 'function') {
    window.openQuickSetupModal(wizardId);
  } else {
    window.selectRouteSection?.('quick-setup', wizardId);
  }
}
window.chainNextStepFeatureWizard = chainNextStepFeatureWizard;

export async function completeFirstFlightChecklist() {
  safeStorageSet('sessionStorage', 'sys_gw_checklist_done', '1');
  if (state.status) {
    state.status.has_initial_gate = true;
    state.status.configured = true;
  }
  renderContentArea();
  try {
    const res = await callRpc('setSetting', { key: 'FIRST_FLIGHT_READY', value: '1' });
    if (res?.status === 'ok') {
      showToast('✓ First-Flight Setup complete — tunnel credentials & profiles are staged for on-demand use.', 'success');
    } else {
      const msg = res?.message || 'Could not persist First-Flight Setup status.';
      console.warn('[completeFirstFlightChecklist] setSetting FIRST_FLIGHT_READY failed:', res);
      showToast(msg, 'error');
    }
  } catch (e) {
    console.warn('[completeFirstFlightChecklist] setSetting FIRST_FLIGHT_READY error:', e);
    showToast('Failed to persist First-Flight Setup status: ' + (e?.message || e), 'error');
  }
}
window.completeFirstFlightChecklist = completeFirstFlightChecklist;

export function closeProviderComparisonModal() {
  document.getElementById('provider-comparison-modal-backdrop')?.remove();
}
window.closeProviderComparisonModal = closeProviderComparisonModal;

export async function selectProviderFromComparison(prov) {
  closeProviderComparisonModal();
  clearDestinationCache();
  if (state.currentRoute !== 'setup') {
    state._preserveWizardPick = true;
    state.wizard.provider = prov;
    state.wizard.step = 2;
    try {
      await navigate('setup');
    } finally {
      state._preserveWizardPick = false;
    }
    setWizardProvider(prov);
    await setWizardStep(2);
  } else {
    setWizardProvider(prov);
    await setWizardStep(2);
  }
}
window.selectProviderFromComparison = selectProviderFromComparison;

export function openProviderComparisonModal() {
  closeProviderComparisonModal();
  const isProvConfigured = Boolean(state.status?.provider_configured || state.status?.connected || state.status?.has_vault_creds);
  const curProv = String(state.wizard?.provider || (isProvConfigured ? state.status?.provider : '') || '').toLowerCase();
  const rows = getAutomatedProviderIds().map(pid => {
    const m = getProviderMeta(pid) || {};
    return {
      id: pid,
      icon: m.icon || '🛡️',
      name: m.name || pid.toUpperCase(),
      status: m.status || 'active',
      notice_title: m.notice_title || '',
      notice_message: m.notice_message || '',
      notice_url: m.notice_url || '',
      tag: m.tag || '',
      servers: m.servers || '',
      pools: m.pools || '',
      tokenFetch: m.tokenFetch || '',
      groups: m.groups_summary || '',
      portForward: m.portForwardSummary || (typeof m.portForward === 'string' ? m.portForward : (m.portForward ? '🟢 Automated Port Forwarding' : '⚪ Outbound only')),
      protocols: m.protocol_label || '',
      ovpnSupported: providerSupportsOpenVpn(pid),
      bestFor: m.bestFor || '',
      dealUrl: m.dealUrl || ('https://popeye-d-sailor.github.io/go/' + pid)
    };
  });

  const wrap = document.createElement('div');
  wrap.id = 'provider-comparison-modal-backdrop';
  wrap.className = 'cockpit-modal-backdrop';
  wrap.style.zIndex = '1860';
  wrap.innerHTML = `
    <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 1080px; width: calc(100vw - 28px); max-height: 88vh; display: flex; flex-direction: column; padding: 0; overflow: hidden;">
      <div style="padding: 18px 22px; border-bottom: 1px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: flex-start; gap: 12px;">
        <div>
          <div style="font-size: 18px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>🎁</span> Side-by-Side VPN Provider Comparison &amp; Official Partner Deals
          </div>
          <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px; line-height: 1.45;">
            Compare WGOPilot™ key/token automation, WireGuard® &amp; OpenVPN® protocol support, server groups, and port forwarding across all ${rows.length} supported providers (plus Custom / Work <code>.conf</code> &amp; <code>.ovpn</code> profiles).
          </div>
        </div>
        <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeProviderComparisonModal()" title="Close (Esc)">✕</button>
      </div>

      <div style="padding: 18px 22px; overflow-y: auto; flex: 1;">
        <div style="font-size: 11px; color: var(--text-dim); text-align: right; margin-bottom: 6px;">Swipe table horizontally to compare all providers →</div>
        <div style="overflow-x: auto;">
          <table style="width: 100%; border-collapse: collapse; font-size: 12px; min-width: 820px;">
            <thead>
              <tr style="border-bottom: 1.5px solid var(--border-subtle); text-align: left; color: var(--accent-cyan); font-size: 11px; text-transform: uppercase;">
                <th style="padding: 10px 10px;">Provider</th>
                <th style="padding: 10px 10px;">Key / Credential Setup &amp; Clustering</th>
                <th style="padding: 10px 10px;">Protocols (WireGuard® &amp; OpenVPN®)</th>
                <th style="padding: 10px 10px;">Groups, Port Forward &amp; Best For</th>
                <th style="padding: 10px 10px; text-align: right;">Select / Official Deal</th>
              </tr>
            </thead>
            <tbody>
              ${rows.map(r => {
                const isSel = Boolean(curProv && curProv === r.id);
                return `
                  <tr style="border-bottom: 1px solid var(--border-subtle); background: ${isSel ? 'rgba(0, 180, 216, 0.08)' : 'transparent'};">
                    <td style="padding: 12px 10px; vertical-align: top; min-width: 165px;">
                      <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main); display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                        <span>${r.icon}</span> ${escapeHtml(r.name)}
                        ${r.status === 'unavailable' || r.status === 'discontinued'
                          ? '<span class="badge-fail" style="font-size: 9.5px;">🚨 UNAVAILABLE</span>'
                          : (r.status === 'advisory' || r.status === 'deprecated' || r.notice_message
                            ? '<span class="badge-warn" style="font-size: 9.5px;">⚠️ ADVISORY</span>'
                            : '')}
                      </div>
                      <div style="font-size: 10.5px; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 3px;">[${escapeHtml(r.tag)}]</div>
                      <div style="font-size: 11px; color: var(--text-muted); margin-top: 3px;">${escapeHtml(r.servers)}</div>
                      ${r.notice_message ? `
                        <div style="margin-top: 6px; padding: 6px 8px; border-radius: 4px; background: rgba(245, 158, 11, 0.14); border-left: 2.5px solid var(--status-amber); font-size: 10.5px; color: var(--text-main); line-height: 1.35;">
                          <strong>⚠️ Notice:</strong> ${escapeHtml(r.notice_message)}
                          ${r.notice_url ? ` <a href="${escapeHtml(r.notice_url)}" target="_blank" rel="noopener noreferrer" style="color: var(--accent-cyan); font-weight: 700;">Read Notice ↗</a>` : ''}
                        </div>
                      ` : ''}
                    </td>
                    <td style="padding: 12px 10px; vertical-align: top;">
                      <div style="font-weight: 700; color: var(--text-main);">${escapeHtml(r.tokenFetch)}</div>
                      <div style="font-size: 11px; color: var(--text-muted); margin-top: 4px;">${escapeHtml(r.pools)}</div>
                    </td>
                    <td style="padding: 12px 10px; vertical-align: top;">
                      <div style="font-weight: 700; color: ${r.ovpnSupported ? 'var(--status-emerald)' : 'var(--status-amber)'};">${escapeHtml(r.protocols)}</div>
                      <div style="font-size: 11px; color: var(--text-muted); margin-top: 4px;">
                        ${r.ovpnSupported ? '✓ Supports both WireGuard® &amp; OpenVPN® (.ovpn)' : `ℹ️ WireGuard® Only (No OpenVPN® on ${escapeHtml(r.name)})`}
                      </div>
                    </td>
                    <td style="padding: 12px 10px; vertical-align: top;">
                      <div class="u-text-main"><strong>Groups:</strong> ${escapeHtml(r.groups)}</div>
                      <div style="font-size: 11px; color: var(--text-muted); margin-top: 3px;"><strong>Port Forward:</strong> ${escapeHtml(r.portForward)}</div>
                      <div class="u-text-xs-dim-mt3"><strong>Best For:</strong> ${escapeHtml(r.bestFor)}</div>
                    </td>
                    <td style="padding: 12px 10px; vertical-align: top; text-align: right; white-space: nowrap;">
                      <div style="display: flex; flex-direction: column; gap: 6px; align-items: flex-end;">
                        <button type="button" class="hud-toggle-btn" onclick="window.selectProviderFromComparison('${escapeJsAttr(r.id)}')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; ${isSel ? 'background: var(--status-emerald); color: #040914;' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);'}">
                          ${isSel ? '✓ Selected in Wizard' : '✓ Select Provider'}
                        </button>
                        <a href="${escapeHtml(r.dealUrl)}" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="text-decoration: none; font-size: 11.5px; font-weight: 800; padding: 6px 12px; background: rgba(0, 180, 216, 0.14); color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);">
                          🎁 Get Official Deal ↗
                        </a>
                      </div>
                    </td>
                  </tr>
                `;
              }).join('')}
              <tr style="background: rgba(255, 255, 255, 0.02);">
                <td style="padding: 12px 10px; vertical-align: top;">
                  <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main);">📁 Custom / Work (.conf / .ovpn)</div>
                  <div style="font-size: 10.5px; color: var(--text-muted); font-family: var(--font-mono); margin-top: 3px;">[BYO Profile • Work / VPS / Any VPN]</div>
                </td>
                <td style="padding: 12px 10px; vertical-align: top;" colspan="3">
                  <div style="color: var(--text-main); font-weight: 600;">Connect to your Work / Office VPN, private VPS, or any third-party WireGuard® (<code>.conf</code>) or OpenVPN® (<code>.ovpn</code>) server.</div>
                  <div style="font-size: 11px; color: var(--text-muted); margin-top: 3px;">Includes full Autopilot self-healing monitor, multi-profile standby failover pool, Cabin Seal Kill Switch, and Split-Tunneling.</div>
                </td>
                <td style="padding: 12px 10px; vertical-align: top; text-align: right; white-space: nowrap;">
                  <button type="button" class="hud-toggle-btn" onclick="window.selectProviderFromComparison('custom')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; ${curProv === 'custom' ? 'background: var(--status-emerald); color: #040914;' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);'}">
                    ${curProv === 'custom' ? '✓ Selected in Wizard' : '📁 Use Custom .conf / .ovpn'}
                  </button>
                </td>
              </tr>
            </tbody>
          </table>
        </div>
      </div>

      <div style="padding: 14px 22px; border-top: 1px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; background: var(--bg-surface-recessed);">
        <div style="font-size: 11px; color: var(--text-muted); line-height: 1.45; max-width: 820px;">
          ${(() => {
            const tokNames = rows.filter(r => providerSupportsTokens(r.id)).map(r => escapeHtml(r.name));
            const ovpnNames = rows.filter(r => r.ovpnSupported).map(r => escapeHtml(r.name));
            const wgOnlyNames = rows.filter(r => !r.ovpnSupported).map(r => escapeHtml(r.name));
            return `🔒 <strong>Protocols &amp; Vault Security:</strong> All ${rows.length} providers support 44-character Curve25519 WireGuard® keys${tokNames.length ? ` (and ${tokNames.join(', ')} also support automated key fetch via Token / Account Number)` : ''}. ${ovpnNames.length} of ${rows.length} providers (${ovpnNames.join(', ')}) also support OpenVPN® (<code>.ovpn</code> UDP &amp; Stealth TCP :443)${wgOnlyNames.length ? `; ${wgOnlyNames.join(', ')} ${wgOnlyNames.length === 1 ? 'is' : 'are'} WireGuard®-only` : ''}. All keys and tokens are encrypted in your router's AES-256-CBC Hardware Vault and zeroed from memory after storage. Independent integration — trademarks belong to their respective owners.`;
          })()}
        </div>
        <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
          <a href="https://popeye-d-sailor.github.io/go/kofi" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="text-decoration: none; font-size: 11.5px; font-weight: 700; padding: 6px 12px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45);">☕ Support on Ko-fi</a>
          <a href="https://popeye-d-sailor.github.io/go/hardware" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="text-decoration: none; font-size: 11.5px; font-weight: 700; padding: 6px 12px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);">🛒 Recommended Routers</a>
          <button type="button" class="hud-toggle-btn" onclick="window.closeProviderComparisonModal()" style="font-weight: 800; padding: 7px 18px; color: var(--text-main);">Close</button>
        </div>
      </div>
    </div>
  `;
  document.body.appendChild(wrap);
}
window.openProviderComparisonModal = openProviderComparisonModal;
window.dismissSupportOnceBar = function() {
  safeStorageSet('localStorage', 'sys_gw_support_bar_dismissed', '1');
  document.getElementById('wgop-providers-tip-bar')?.remove();
};

export function openFirstFlightNextStepsModal() {
  closeFirstFlightNextStepsModal();
  const wrap = document.createElement('div');
  wrap.id = 'first-flight-next-steps-backdrop';
  wrap.className = 'cockpit-modal-backdrop';
  wrap.style.zIndex = '1850';
  wrap.innerHTML = `
    <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 640px; width: calc(100vw - 32px); padding: 24px;">
      <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 14px;">
        <div>
          <div style="font-size: 18px; font-weight: 800; color: var(--status-emerald); display: flex; align-items: center; gap: 8px;">
            <span>🎉</span> First-Flight Tunnel Configured!
          </div>
          <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 4px; line-height: 1.5;">
            Your primary VPN tunnel is provisioned. Would you like to chain directly into any of these optional 1-Click Feature Wizards next, or head straight to the Cockpit?
          </div>
        </div>
        <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeFirstFlightNextStepsModal()" title="Close">✕</button>
      </div>

      <div style="display: flex; flex-direction: column; gap: 10px; margin-bottom: 20px;">
        <div class="card" onclick="window.chainNextStepFeatureWizard('qs-streaming-bypass')" style="padding: 13px 16px; background: var(--bg-surface-recessed); cursor: pointer; border: 1px solid rgba(0, 180, 216, 0.35); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div>
            <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main);">📺 1. Streaming &amp; Banking Split-Tunnel Bypass</div>
            <div class="u-text-sm-muted">Keep Netflix, Disney+, local banking, or Smart TVs on direct ISP WAN so they are never blocked by the VPN</div>
          </div>
          <span style="font-size: 12px; font-weight: 800; color: var(--accent-cyan); white-space: nowrap;">Launch Wizard ➔</span>
        </div>

        <div class="card" onclick="window.chainNextStepFeatureWizard('qs-outage-alerts')" style="padding: 13px 16px; background: var(--bg-surface-recessed); cursor: pointer; border: 1px solid rgba(0, 180, 216, 0.35); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div>
            <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main);">🔔 2. Outage &amp; WAN IP-Change Push Alerts</div>
            <div class="u-text-sm-muted">Receive instant free mobile/desktop alerts via ntfy.sh, Discord, Telegram, or Email if your tunnel or WAN drops</div>
          </div>
          <span style="font-size: 12px; font-weight: 800; color: var(--accent-cyan); white-space: nowrap;">Launch Wizard ➔</span>
        </div>

        <div class="card" onclick="window.chainNextStepFeatureWizard('qs-dial-home')" style="padding: 13px 16px; background: var(--bg-surface-recessed); cursor: pointer; border: 1px solid rgba(0, 180, 216, 0.35); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div>
            <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main);">🏠 3. "Dial-Home" Travel VPN Server</div>
            <div class="u-text-sm-muted">Generate a QR code for your phone or laptop so you can securely connect back to your home router while traveling</div>
          </div>
          <span style="font-size: 12px; font-weight: 800; color: var(--accent-cyan); white-space: nowrap;">Launch Wizard ➔</span>
        </div>
      </div>

      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding-top: 12px; border-top: 1px solid var(--border-subtle);">
        <button type="button" class="hud-toggle-btn" onclick="window.closeFirstFlightNextStepsModal(); window.navigate('quick-setup');" style="font-size: 12px; font-weight: 700; color: var(--accent-cyan); padding: 8px 14px;">
          🚀 View All 9 Feature Wizards
        </button>
        <button type="button" class="hud-toggle-btn" onclick="window.closeFirstFlightNextStepsModal(); window.navigate('cockpit');" style="background: var(--status-emerald); color: #040914; font-weight: 800; font-size: 13px; padding: 9px 22px;">
          ✅ Done — Go to Cockpit Flight Deck
        </button>
      </div>
    </div>
  `;
  document.body.appendChild(wrap);
}
window.openFirstFlightNextStepsModal = openFirstFlightNextStepsModal;

export async function finishSetupWizard() {
  const w = state.wizard;
  if (w.submitting) return;
  if (!w.provider) {
    showToast('🧭 Please select a VPN provider first.', 'warning');
    return;
  }
  w.submitting = true;
  renderContentArea();

  try {
    // 1. Apply provider & mark configured
    const curProv = String(state.status?.provider || '').trim().toLowerCase();
    if (w.provider && (w.provider.toLowerCase() !== curProv || !state.status?.provider_configured)) {
      await callRpc('setSetting', { key: 'PROVIDER', value: w.provider });
      if (state.status) {
        state.status.provider = w.provider;
        state.status.provider_configured = true;
      }
      clearDestinationCache();
    }

    // 2. Apply Core Security, Boot Auto-Connect, Clock Drift Sync, Autopilot, IPv6 & DNS
    const ksVal = document.getElementById('wizard-select-killswitch')?.value ?? (w.killSwitch !== false ? '1' : '0');
    const apVal = document.getElementById('wizard-select-autopilot')?.value ?? (w.autopilot !== false ? '1' : '0');
    const acVal = document.getElementById('wizard-select-autoconnect')?.value ?? (w.autoConnect !== false ? '1' : '0');
    const csVal = document.getElementById('wizard-select-clocksync')?.value || w.clockSyncMode || 'auto_https';
    const v6Val = document.getElementById('wizard-select-ipv6mode')?.value || w.ipv6Mode || 'block';
    const dnsVal = document.getElementById('wizard-select-dnsmode')?.value || w.dnsMode || 'provider';

    w.killSwitch = (ksVal === '1');
    w.autopilot = (apVal === '1');
    w.autoConnect = (acVal === '1');
    w.clockSyncMode = csVal;
    w.ipv6Mode = v6Val;
    w.dnsMode = dnsVal;

    await Promise.all([
      ...(ksVal === '0' ? [callRpc('setSetting', { key: 'KILL_SWITCH', value: '0' }).catch(() => null)] : []),
      callRpc('setAutopilot', { enabled: apVal === '1' }).catch(() => null),
      callRpc('setSetting', { key: 'AUTO_CONNECT', value: acVal }).catch(() => null),
      callRpc('setSetting', { key: 'CLOCK_SYNC_MODE', value: csVal }).catch(() => null),
      callRpc('setSetting', { key: 'IPV6_MODE', value: v6Val }).catch(() => null),
      callRpc('setSetting', { key: 'DNS', value: dnsVal }).catch(() => null)
    ]);

    const reconcileKillSwitchAfterConnect = async (connectOk) => {
      if (ksVal !== '1') return;
      const tunnelUp = Boolean(connectOk && (state.status?.connected || state.status?.ovpn_active || state.ovpn?.active));
      if (tunnelUp) {
        const ksRes = await callRpc('setSetting', { key: 'KILL_SWITCH', value: '1' }).catch(() => null);
        if (ksRes && ksRes.status === 'ok' && state.status) {
          state.status.kill_switch = true;
          state.status.kill_switch_configured = true;
        }
        await refreshTelemetry({ force: true }).catch(() => null);
        updateTelemetryUI();
      } else if (!state.status?.connected && !state.status?.ovpn_active && !state.ovpn?.active) {
        if (state.status?.kill_switch || state.status?.kill_switch_configured) {
          await callRpc('setSetting', { key: 'KILL_SWITCH', value: '0' }).catch(() => null);
          if (state.status) {
            state.status.kill_switch = false;
            state.status.kill_switch_configured = false;
          }
        }
        showToast('ℹ️ Tunnel did not connect, so Strict Kill Switch was left off to keep your LAN online.', 'warning');
      }
    };

    if (w.provider === 'custom') {
      const chosenProfile = document.getElementById('wizard-select-custom-profile')?.value || state.configs?.[0]?.filename || state.ovpn?.profiles?.[0]?.filename;
      if (!chosenProfile) {
        w.submitting = false;
        showToast('⚠️ Please import or select a .conf or .ovpn profile before launching.', 'warning');
        renderContentArea();
        return;
      }
      let actOk = false;
      if (chosenProfile.endsWith('.ovpn')) {
        if (!state.ovpn?.installed && !state.status?.ovpn_installed && typeof window.manageOvpnPkg === 'function') {
          await window.manageOvpnPkg('install');
        }
        actOk = await activateOvpn(chosenProfile, 'openvpn_udp');
      } else {
        actOk = await activateConfig(chosenProfile);
      }
      await reconcileKillSwitchAfterConnect(actOk === true);
      w.submitting = false;
      clearAllSecretInputsInDom();
      if (actOk === false) {
        renderContentArea();
        return;
      }
      await navigate('cockpit');
      window.openFirstFlightNextStepsModal?.();
    } else {
      const srvGrp = document.getElementById('wizard-select-servergroup')?.value || w.serverGroup || 'standard';
      w.serverGroup = srvGrp;
      if (srvGrp && srvGrp !== state.status?.server_group) {
        await callRpc('setSetting', { key: 'SERVER_GROUP', value: srvGrp }).catch(() => null);
      }

      const gateMode = document.getElementById('wizard-select-gatemode')?.value || w.gateSelect || 'pool';
      w.gateSelect = gateMode;
      if (gateMode !== state.status?.gate_select) {
        const gateRes = await callRpc('setGateSelect', { mode: gateMode, skip_sync: true });
        if (gateRes && gateRes.status && gateRes.status !== 'ok') {
          showToast(gateRes.message || 'Could not apply Gate Select mode.', 'warning');
        }
      }

      const chosenCity = document.getElementById('wizard-select-city')?.value || w.city || 'charlotte';
      w.city = chosenCity;
      const ok = await switchDestination(chosenCity, { returnRoute: 'cockpit' });
      await reconcileKillSwitchAfterConnect(ok);
      w.submitting = false;
      clearAllSecretInputsInDom();
      if (!ok) {
        renderContentArea();
      } else {
        if (state.currentRoute === 'cockpit') renderContentArea();
        window.openFirstFlightNextStepsModal?.();
      }
    }
  } catch (e) {
    w.submitting = false;
    showToast('Wizard failed: ' + e.message, 'error');
    renderContentArea();
  }
}

function formatEndpointIpAndPort(rawEp) {
  const ep = String(rawEp || '').trim();
  if (!ep) return { ip: '', port: '', tooltip: '' };
  const m = ep.match(/:(\d+)$/);
  const ip = ep.replace(/:\d+$/, '').replace(/^\[(.+)\]$/, '$1');
  const port = m ? m[1] : '';
  const tooltip = port ? `${ip} (Port ${port})` : ip;
  return { ip, port, tooltip };
}

function formatActiveProfileBadge(st, isCustomMode) {
  const proto = String(st?.active_protocol || '').toLowerCase();
  const isOvpn = proto === 'ovpn' || proto === 'openvpn' || proto.startsWith('openvpn') || !!st?.ovpn_active;
  const ext = isOvpn ? '.ovpn' : '.conf';
  const rawProf = String(st?.profile || (isCustomMode ? 'custom' : '')).replace(/\.(conf|ovpn)$/i, '');
  return `${rawProf || 'custom'}${ext}`;
}

function getHudServerGroupsList() {
  return (state.settings && Array.isArray(state.settings.groups) && state.settings.groups.length > 0)
    ? state.settings.groups
    : [
        { key: 'standard', label: 'Standard' },
        { key: 'p2p', label: 'P2P Optimized' },
        { key: 'double_vpn', label: 'Double VPN' },
        { key: 'onion', label: 'Onion Over VPN' },
        { key: 'dedicated', label: 'Dedicated IP' }
      ];
}

function formatHudServerGroupOptionsHtml(curSg) {
  return getHudServerGroupsList().map(g => {
    const gIcon = g.key === 'p2p' ? '🔁 ' : (g.key === 'double_vpn' ? '🔒 ' : (g.key === 'onion' ? '🧅 ' : ((g.key === 'dedicated' || g.key === 'static') ? '📌 ' : (g.key === 'port_forward' ? '🔌 ' : (g.key === 'streaming' ? '🎬 ' : '🛡️ ')))));
    return `<option value="${escapeHtml(g.key)}" ${curSg === g.key ? 'selected' : ''}>${gIcon}${escapeHtml(g.label)}</option>`;
  }).join('');
}

export function formatActiveGateMeta(st = state.status, isCustomMode = false) {
  const isConn = Boolean(st?.connected);
  const epMeta = formatEndpointIpAndPort(st?.endpoint);
  if (!isConn) {
    return {
      display: 'None (Direct WAN)',
      icon: '⚪',
      title: 'Disconnected (Direct WAN)',
      ipDisplay: 'None',
      ipTooltip: 'None',
      isPoolHost: false,
      epMeta
    };
  }
  let display = '';
  let icon = '⚡';
  let isPoolHost = false;
  if (isCustomMode || st?.profile) {
    display = formatActiveProfileBadge(st, isCustomMode);
    icon = '📁';
  } else {
    const rawHost = String(st?.hostname || '').trim();
    const hostLc = rawHost.toLowerCase();
    if (rawHost) {
      isPoolHost = hostLc.includes('pool') || hostLc.endsWith('.wg.nordhold.net') || (st?.gate_select === 'pool' && hostLc.endsWith('.prod.surfshark.com'));
      icon = isPoolHost ? '🌐' : '⚡';
      display = rawHost;
    } else if (epMeta.ip) {
      icon = st?.gate_select === 'pool' ? '🌐' : '⚡';
      display = epMeta.ip;
    } else {
      const _canP = doesCurrentProviderSupportPools();
      icon = _canP ? '🌐' : '⚡';
      display = _canP ? 'Provider Pool' : 'Fastest Server';
    }
  }
  const pendingNote = (!isPoolHost && st?.gate_select === 'pool' && !isCustomMode && !st?.profile)
    ? ' (Target mode: Provider Pool — awaiting pool sync)'
    : '';
  return {
    display,
    icon,
    title: `Full Gate Domain: ${display}${pendingNote} — Click to select Destination Server or Config File`,
    ipDisplay: epMeta.ip || 'Unavailable',
    ipTooltip: epMeta.tooltip || 'Unavailable',
    isPoolHost,
    epMeta
  };
}
window.formatActiveGateMeta = formatActiveGateMeta;

// Render DOM Structure
export function renderApp() {
  const root = document.getElementById('app');
  if (!root) return;
  const savedWindowScrollY = Math.max(
    window.scrollY || window.pageYOffset || document.documentElement?.scrollTop || 0,
    state._preserveScrollY || 0,
    state._lastUserScrollY || 0
  );
  const savedSidebarScrollTop = document.querySelector('.sidebar-nav')?.scrollTop ?? state._preserveSidebarScrollTop ?? 0;
  const savedPopupScrollTop = document.querySelector('.card-popup-body')?.scrollTop ?? state._preservePopupScrollTop ?? 0;
  if (savedWindowScrollY > 0) state._preserveScrollY = savedWindowScrollY;
  if (savedSidebarScrollTop > 0) state._preserveSidebarScrollTop = savedSidebarScrollTop;
  if (savedPopupScrollTop > 0) state._preservePopupScrollTop = savedPopupScrollTop;
  state._isRenderingDom = true;

  if (isCoverModeLocked()) {
    root.innerHTML = `
      <!-- Cover Mode Minimal Container -->
      <div id="drawer-backdrop" class="drawer-backdrop"></div>
      <aside class="sidebar" style="display: none;"></aside>
      <main class="viewport" style="margin-left: 0; width: 100%;">
        <header class="topbar">
          <div class="topbar-left">
            <h1 class="page-title" style="font-size: 15px; font-weight: 800; color: var(--text-main);">System Administration &amp; LAN Diagnostics Gateway</h1>
          </div>
          <div class="topbar-right">
            <a href="/cgi-bin/luci/admin/" class="btn-luci-exit" id="btn-return-luci" onclick="window.returnToLuCI(event)" style="font-size: 11.5px; padding: 5px 10px; display: inline-flex; align-items: center; gap: 4px; text-decoration: none; border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); color: var(--text-dim);">
              <span>←</span> Return to LuCI
            </a>
            ${(safeStorageGet('sessionStorage', 'sys_gw_luci_ref') === '1' || safeStorageGet('sessionStorage', 'wgopilot_from_luci') === '1') ? '' : `
            <button id="btn-logout" class="btn-luci-exit" style="cursor: pointer; font-family: inherit; font-size: 11.5px; padding: 5px 10px; display: inline-flex; align-items: center; gap: 4px; border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); color: var(--text-dim);" onclick="window.logoutNow && window.logoutNow()">
              <span>🔓</span> Sign out
            </button>
            `}
            <div id="router-model-label" class="router-model" style="display: flex; flex-direction: column; align-items: flex-end; justify-content: center; line-height: 1.25; font-family: var(--font-mono); white-space: nowrap; padding: 3px 9px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
              ${formatRouterBadgeHtml()}
            </div>
          </div>
        </header>
        <section id="hud-banner" class="hud-banner" style="display: none;"></section>
        <section id="content-area" class="content-area" style="padding: 20px; max-width: 1200px; margin: 0 auto; width: 100%;">
          ${renderCoverDashboardHtml()}
        </section>
      </main>
    `;
    applyDiscreetModeToDom(document.body);
    if (savedWindowScrollY > 0) {
      window.scrollTo(0, savedWindowScrollY);
    }
    state._isRenderingDom = false;
    return;
  }

  const isHydrated = Boolean(state.status?._telemetryHydrated);
  const isConn = Boolean(state.status.connected);
  const isCustomMode = (state.status.provider && ['custom', 'manual', 'static'].includes(state.status.provider.toLowerCase())) || state.status.gate_select === 'custom';
  const isAutomated = !isCustomMode;
  const activeProv = state.status.active_provider || state.status.provider;
  const provDisp = !isHydrated
    ? 'SYNCING…'
    : (isConn ? (activeProv ? activeProv.toUpperCase() : 'VPN TUNNEL') : 'DIRECT WAN');
  const locDisp = !isHydrated
    ? 'Loading live router telemetry…'
    : (isConn ? (state.status.location || 'Connected') : 'Direct WAN (Native)');

  const gateMeta = formatActiveGateMeta(state.status, isCustomMode);
  const gateIdDisplay = gateMeta.display;
  const gateIdIcon = gateMeta.icon;
  const gateIdTitle = gateMeta.title;
  const gateIpDisplay = gateMeta.ipDisplay;
  const gateIpTooltip = gateMeta.ipTooltip;

  root.innerHTML = `
    <!-- Mobile Drawer Backdrop -->
    <div id="drawer-backdrop" class="drawer-backdrop ${state.isDrawerOpen ? 'active' : ''}"></div>

    <!-- Left Navigation Sidebar -->
    <aside class="sidebar ${state.isDrawerOpen ? 'open' : ''}">
      <div class="sidebar-header" role="button" tabindex="0" onclick="window.showSplashScreen(true)" title="${isDiscreetModeActive() ? 'System Administration Gateway — Router Control' : 'WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt® (Click to view splash)'}">
        ${isDiscreetModeActive() ? `
        <div class="brand-text-col">
          <span class="brand-title">Gateway Admin</span>
          <span class="brand-subtitle" style="display: inline-flex; align-items: center;">System Control <span id="sidebar-version-badge" class="badge" style="font-size: 10px; padding: 1px 6px; margin-left: 4px;" title="Installed Gateway Version">v${escapeHtml(state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER)}</span></span>
        </div>
        ` : `
        <img src="${getTransparentCrestSrc()}" alt="WGOPilot" class="brand-crest-img">
        <div class="brand-text-col">
          <span class="brand-title">WGOPilot<sup style="font-size: 9px; color: var(--accent-cyan); font-weight: 700; margin-left: 1px;">™</sup></span>
          <span class="brand-subtitle" style="display: inline-flex; align-items: center;">Flight Control <span id="sidebar-version-badge" class="badge" style="font-size: 10px; padding: 1px 6px; margin-left: 4px;" title="Installed WGOPilot™ Version">v${escapeHtml(state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER)}</span></span>
        </div>
        `}
      </div>
      <div id="mobile-drawer-meta" data-drawer-meta="1" style="display: ${state.isDrawerOpen ? 'flex' : 'none'}; flex-direction: column; gap: 6px; padding: 8px 12px; border-bottom: 1px solid var(--border-subtle); background: var(--bg-surface-recessed);">
        <button type="button" class="hud-toggle-btn" onclick="window.promptSiteLabel()" style="width: 100%; justify-content: flex-start; font-family: var(--font-mono); font-size: 11px; padding: 5px 8px; text-align: start;" title="Click to set or edit Router Site Label">
          ${formatRouterBadgeHtml()}
        </button>
        <button type="button" id="drawer-sync-status-pill" class="hud-toggle-btn" onclick="window.syncActiveViewSilently('manual')" style="width: 100%; justify-content: center; color: var(--status-emerald); font-weight: 700; font-size: 11px; padding: 5px 9px;" title="Auto-syncs when tab regains focus or after idle. Click to sync now.">
          ${cockpitIcon('sync', 13, 'var(--status-emerald)')} Live Sync
        </button>
      </div>
      <div id="sidebar-update-banner-slot">${renderSidebarUpdateBannerHtml()}</div>

      <nav class="sidebar-nav">
        <div class="nav-section-label collapsible" role="button" tabindex="0" onclick="window.toggleNavSection('flight')" title="Click to expand/collapse Flight Control menu group">
          <span>${cockpitIcon('plane', 12)} Flight Control</span>
          <span id="nav-chev-flight" class="nav-section-chevron">${state.navCollapsed?.flight ? '▸' : '▾'}</span>
        </div>
        <div id="nav-group-flight" class="nav-section-group ${state.navCollapsed?.flight ? 'collapsed' : ''}">
          <a class="nav-item ${state.currentRoute === 'cockpit' ? 'active' : ''}" data-route="cockpit" title="Cockpit Flight Deck — Live VPN tunnel status, 1-click connect/disconnect, kill switch, and gateway telemetry">
            <span class="nav-icon">📊</span> Cockpit
          </a>
          <a class="nav-item ${state.currentRoute === 'servers' ? 'active' : ''}" data-route="servers" title="${isAutomated ? 'Select Destination — Browse and connect to live VPN servers, cities, and countries via Provider API' : 'Destination Selection (Automated API Only) — Switch Gate Mode from Static Config Mode to API mode to browse live provider cities'}">
            <span class="nav-icon">${isAutomated ? '🌐' : '🔒'}</span> ${isAutomated ? 'Select Destination' : 'Destinations (API Only)'}
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'configs' ? 'active' : ''} ${state.activeFlyoutRoute === 'configs' ? 'flyout-open' : ''}" data-route="configs" title="Config Files — Hover or click to jump directly to Installed Profiles, Multi-File Dropzone, or OpenVPN® Engine">
            <span class="nav-icon">📁</span> ${(state.ovpn?.installed || state.status?.ovpn_installed) ? 'Config Files (.conf / .ovpn)' : 'Config Files (.conf)'} <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'configs' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'quick-setup' ? 'active' : ''} ${state.activeFlyoutRoute === 'quick-setup' ? 'flyout-open' : ''}" data-route="quick-setup" title="Flight Wizards — Hover or click to open any of the 10 guided wizards (1 3-step setup + 9 multi-setting workflows)">
            <span class="nav-icon">🚀</span> Flight Wizards <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'quick-setup' ? '▶' : '▸'}</span>
          </a>
        </div>

        <div class="nav-section-label collapsible" role="button" tabindex="0" onclick="window.toggleNavSection('routing')" title="Click to expand/collapse Routing &amp; Security menu group">
          <span>${cockpitIcon('shield', 12)} Routing &amp; Security</span>
          <span id="nav-chev-routing" class="nav-section-chevron">${state.navCollapsed?.routing ? '▸' : '▾'}</span>
        </div>
        <div id="nav-group-routing" class="nav-section-group ${state.navCollapsed?.routing ? 'collapsed' : ''}">
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'split-tunnel' ? 'active' : ''} ${state.activeFlyoutRoute === 'split-tunnel' ? 'flyout-open' : ''}" data-route="split-tunnel" title="Split-Tunneling — Hover or click to filter by section or view all Split-Tunneling sections">
            <span class="nav-icon">🔀</span> Split-Tunneling <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'split-tunnel' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'server-mode' ? 'active' : ''} ${state.activeFlyoutRoute === 'server-mode' ? 'flyout-open' : ''}" data-route="server-mode" title="Inbound Server (Hangar) — Hover or click to open Client Provisioning, Routing Policy, Remote Guard, or Guest Isolation">
            <span class="nav-icon">🛩️</span> Inbound Server (Hangar) <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'server-mode' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item ${state.currentRoute === 'leak-test' ? 'active' : ''}" data-route="leak-test" title="Security &amp; Leak Audit — Run a 5-vector deep audit for Public IP, DNS resolver, IPv6, Kill Switch, and UPnP leaks">
            <span class="nav-icon">🛡️</span> Security &amp; Leak Audit
          </a>
        </div>

        <div class="nav-section-label collapsible" role="button" tabindex="0" onclick="window.toggleNavSection('tools')" title="Click to expand/collapse Tools &amp; Tuning menu group">
          <span>${cockpitIcon('gear', 12)} Tools &amp; Tuning</span>
          <span id="nav-chev-tools" class="nav-section-chevron">${state.navCollapsed?.tools ? '▸' : '▾'}</span>
        </div>
        <div id="nav-group-tools" class="nav-section-group ${state.navCollapsed?.tools ? 'collapsed' : ''}">
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'speedtest' ? 'active' : ''} ${state.activeFlyoutRoute === 'speedtest' ? 'flyout-open' : ''}" data-route="speedtest" title="Speedometer — Hover or click to open Speedometer, Bottleneck Analyzer, or Regional Latency Benchmark">
            <span class="nav-icon">⚡</span> Speedometer <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'speedtest' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'diagnostics' ? 'active' : ''} ${state.activeFlyoutRoute === 'diagnostics' ? 'flyout-open' : ''}" data-route="diagnostics" title="Diagnostics &amp; Recorder — Hover or click to open section submenu or view all sections">
            <span class="nav-icon">🩺</span> Diagnostics &amp; Recorder <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'diagnostics' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'maintenance' ? 'active' : ''} ${state.activeFlyoutRoute === 'maintenance' ? 'flyout-open' : ''}" data-route="maintenance" title="Maintenance Hangar — Hover or click to open section submenu or view all sections">
            <span class="nav-icon">🛠️</span> Maintenance Hangar <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'maintenance' ? '▶' : '▸'}</span>
          </a>
          <a class="nav-item nav-item-has-flyout ${state.currentRoute === 'settings' ? 'active' : ''} ${state.activeFlyoutRoute === 'settings' ? 'flyout-open' : ''}" data-route="settings" title="Settings &amp; Tuning — Hover or click to open section submenu or view all sections">
            <span class="nav-icon">⚙️</span> Settings &amp; Tuning <span class="nav-flyout-arrow">${state.activeFlyoutRoute === 'settings' ? '▶' : '▸'}</span>
          </a>
        </div>

        <div class="nav-section-label collapsible" role="button" tabindex="0" onclick="window.toggleNavSection('records')" title="Click to expand/collapse System &amp; Records menu group">
          <span>${cockpitIcon('book', 12)} System &amp; Records</span>
          <span id="nav-chev-records" class="nav-section-chevron">${state.navCollapsed?.records ? '▸' : '▾'}</span>
        </div>
        <div id="nav-group-records" class="nav-section-group ${state.navCollapsed?.records ? 'collapsed' : ''}">
          <a class="nav-item ${state.currentRoute === 'notifications' ? 'active' : ''}" data-route="notifications" title="Push &amp; Email Notifications — Configure ntfy.sh, Discord, Telegram, Webhook, or Vault-encrypted SMTPS Email alerts">
            <span class="nav-icon">🔔</span> Push &amp; Email Alerts
          </a>
          <a class="nav-item ${state.currentRoute === 'backup' ? 'active' : ''}" data-route="backup" title="Backup &amp; Restore — Create, download, upload, and restore full snapshots of your WGOPilot™ configuration">
            <span class="nav-icon">💾</span> Backup &amp; Restore
          </a>
          <a class="nav-item ${state.currentRoute === 'notes' ? 'active' : ''}" data-route="notes" title="Pilot's Logbook — Save personal operational notes, custom server remarks, and router configuration reminders on flash">
            <span class="nav-icon">📝</span> Pilot's Logbook
          </a>
          <a class="nav-item ${state.currentRoute === 'help' ? 'active' : ''}" data-route="help" title="Knowledge Base — Feature overviews, 3-Track Quick-Start Hub, interactive A–Z glossary definitions, and technical CLI reference">
            <span class="nav-icon">📚</span> Knowledge Base
          </a>
          ${isDiscreetModeActive() ? '' : `
          <a class="nav-item" id="nav-providers-support" href="#/providers" data-action="providers-modal" onclick="event.preventDefault(); window.dismissSupportOnceBar?.(); window.openProviderComparisonModal();" title="Supported VPN Providers, Partner Links &amp; Support WGOPilot™">
            <span class="nav-icon">🎁</span> Providers &amp; Support
          </a>
          `}
        </div>
      </nav>

      <div class="sidebar-footer">
        ${isDiscreetModeActive() ? '' : `
        <a href="https://github.com/Popeye-D-Sailor" target="_blank" rel="noopener" class="sidebar-creator-card" title="© 2026 Popeye-D-Sailor • All Rights Reserved">
          <div class="creator-avatar">⚓</div>
          <div class="creator-meta">
            <span class="creator-label">© 2026 DEVELOPED BY</span>
            <span class="creator-name">Popeye-D-Sailor</span>
          </div>
        </a>`}
        <a href="/cgi-bin/luci/admin/" class="btn-luci-exit" id="btn-return-luci" onclick="window.returnToLuCI(event)">
          <span>←</span> Return to LuCI
        </a>
        ${(safeStorageGet('sessionStorage', 'sys_gw_luci_ref') === '1' || safeStorageGet('sessionStorage', 'wgopilot_from_luci') === '1') ? '' : `
        <button id="btn-logout" class="btn-luci-exit" style="cursor: pointer; font-family: inherit;">
          <span>🔓</span> Sign out
        </button>
        `}
      </div>
    </aside>
    <div id="sidebar-flyout-portal" class="sidebar-flyout-portal" tabindex="-1" aria-label="Section Submenu"></div>

    <!-- Main Viewport -->
    <main class="viewport">
      <!-- Top Bar -->
      <header class="topbar">
        <div class="topbar-left">
          <button id="menu-toggle-btn" class="menu-toggle">☰</button>
          <h1 class="page-title" title="${escapeHtml(getRouteTitle(state.currentRoute))}">${getRouteTitle(state.currentRoute)}</h1>
        </div>
        <div class="topbar-right">
          <div class="topbar-search-wrap" style="position: relative; display: inline-flex; align-items: center;">
            <button
              id="btn-topbar-search-toggle"
              type="button"
              class="hud-toggle-btn ${state.interfaceSearchOpen ? 'active' : ''}"
              onclick="window.toggleTopbarSearch(event)"
              style="color: var(--accent-cyan); font-weight: 700; font-size: 12px; padding: 5px 9px; border-color: ${state.interfaceSearchOpen || state.interfaceSearchQuery ? 'rgba(0, 180, 216, 0.55)' : 'var(--border-subtle)'};"
              title="Search WGOPilot interface screens, settings & tools (e.g. ntfy, mtu, dns, port)"
              aria-label="Search Interface"
            >
              ${cockpitIcon('search', 14, 'var(--accent-cyan)')}
            </button>
            <div
              id="topbar-search-popover"
              onclick="event.stopPropagation()"
              style="display: ${state.interfaceSearchOpen ? 'flex' : 'none'}; position: absolute; top: calc(100% + 8px); left: 0; right: auto; z-index: 1500; align-items: center; gap: 6px; padding: 7px 9px; width: min(420px, calc(100vw - 32px)); background: var(--bg-card-elevated, #1e293b); border: 1.5px solid var(--accent-cyan); border-radius: var(--radius-md); box-shadow: 0 12px 32px rgba(0, 0, 0, 0.65);"
            >
              <input
                id="topbar-interface-search-input"
                type="text"
                class="cockpit-input"
                placeholder="Find setting or tool (e.g. ntfy, mtu, dns, port)..."
                value="${escapeHtml(state.interfaceSearchQuery || '')}"
                onkeydown="if (event.key === 'Enter') { event.preventDefault(); window.runInterfaceSearch(this.value); } else if (event.key === 'Escape') { event.preventDefault(); window.closeTopbarSearch(); }"
                style="flex: 1; min-width: 0; width: 100%; font-size: 12.5px; padding: 6px 10px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid rgba(0, 180, 216, 0.45);"
              >
              <button
                type="button"
                class="hud-toggle-btn"
                onclick="window.runInterfaceSearch(document.getElementById('topbar-interface-search-input')?.value)"
                style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-size: 12px; font-weight: 800; padding: 6px 14px; border: none; white-space: nowrap;"
                title="Find in Interface"
              >
                Go
              </button>
              <button
                type="button"
                class="hud-toggle-btn"
                onclick="window.closeTopbarSearch()"
                style="padding: 6px 8px; font-size: 11.5px; color: var(--text-muted);"
                title="Close search box (Esc)"
              >
                ✕
              </button>
            </div>
          </div>
          <button id="sync-status-pill" class="hud-toggle-btn" onclick="window.syncActiveViewSilently('manual')" style="color: var(--status-emerald); font-weight: 700; font-size: 11px; padding: 5px 9px; opacity: 0.75;" title="Auto-syncs when tab regains focus or after idle. Click to sync now.">
            ${cockpitIcon('sync', 13, 'var(--status-emerald)')} Live Sync
          </button>
          ${(isDiscreetModeActive() && (safeStorageGet('sessionStorage', 'sys_gw_diag_tok') === '1' || safeStorageGet('sessionStorage', 'wgopilot_pilot_unlocked') === '1')) ? `
          <button id="btn-lock-cover-view" class="hud-toggle-btn" onclick="window.lockCoverViewUI()" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); background: rgba(245, 158, 11, 0.08); font-weight: 800; font-size: 11.5px; padding: 5px 9px; display: inline-flex; align-items: center; gap: 4px; white-space: nowrap;" title="Immediately return to Cover View">
            🕵️ <span class="desktop-only">Return to </span>Cover<span class="desktop-only"> View</span>
          </button>
          ` : ''}
          <button id="btn-topbar-lang" class="hud-toggle-btn" onclick="window.openLanguageModal()" translate="no" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 9px; gap: 4px;" title="Switch Interface Language (19 Languages • 0 KB Flash Bloat • Offline Sideload)">
            🌐 ${escapeHtml(getActiveLangMeta().flag)} <span class="desktop-only">${escapeHtml(getActiveLangMeta().code.toUpperCase())}</span>
          </button>
          <button id="hud-toggle-btn" class="hud-toggle-btn" style="padding: 5px 10px; font-size: 11.5px;">
            ${state.isHudCollapsed ? '▼ <span class="desktop-only">Expand </span>HUD' : '▲ <span class="desktop-only">Collapse </span>HUD'}
          </button>
          <div id="router-model-label" class="router-model" onclick="window.promptSiteLabel()" style="display: flex; flex-direction: column; align-items: flex-end; justify-content: center; line-height: 1.25; font-family: var(--font-mono); white-space: nowrap; padding: 3px 9px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); cursor: pointer;" title="Click to set or edit Router Site Label (e.g. Home, Cabin, HQ) for multi-router identification">
            ${formatRouterBadgeHtml()}
          </div>
        </div>
      </header>

      <!-- Global Support Debug Flight Recorder Active Warning Banner -->
      <div id="debug-banner-container"></div>

      <!-- Global Static Read-Only User Advisories Banner -->
      <div id="advisory-banner-container"></div>

      <!-- Global System Integrity & Out-of-Band Config Drift Alert Banner -->
      <div id="drift-banner-container"></div>

      <!-- System Busy Auto-Retry Banner -->
      <div id="busy-banner-container"></div>

      <!-- Collapsible Telemetry HUD -->
      <section id="hud-banner" class="hud-banner ${state.isHudCollapsed ? 'collapsed' : ''}">
        <!-- Expanded Cards -->
        <div class="hud-cards">
          <!-- Card 1: Flight Status with Compact Power Button & WG Server -->
          <div class="hud-card hud-card-power">
            <div style="display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 4px; flex-shrink: 0;">
              <div id="switch-status-text" onclick="window.toggleTunnel && window.toggleTunnel()" style="font-size: 9.5px; font-weight: 800; letter-spacing: 0.6px; text-transform: uppercase; color: ${isConn ? 'var(--status-emerald)' : 'var(--text-dim)'}; cursor: pointer; text-align: center;" title="Click to ${isConn ? 'Disconnect' : 'Connect'} VPN">
                ${isConn ? 'CONNECTED' : 'DISCONNECTED'}
              </div>
              <div id="master-switch-ring" class="power-btn-ring-outer ${isConn ? 'connected' : 'disconnected'}">
                <div id="master-switch-btn" class="power-btn-ring-inner" title="Click to Connect or Disconnect VPN">
                  <span class="power-icon">⏻</span>
                </div>
              </div>
            </div>
            <div style="flex: 1; min-width: 0; padding-right: 2px;">
              ${(() => {
                const disc = isDiscreetModeActive();
                const pMeta = getHudProtocolMeta();
                const ovInst = !!(state.status.ovpn_installed || state.ovpn?.installed);
                const ovSrvOn = !!(state.status.ovpn_server_active || state.server?.ovpn_server_active);
                const ovpnTcpPort = Number(state.server?.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
                const ovpnUdpPort = Number(state.server?.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
                const protoSuffix = disc ? ' — Click to switch Outbound Link Protocol' : ' — Click to switch Outbound Tunnel Protocol (WireGuard® / OpenVPN® / AmneziaWG)';
                const effProvDisp = disc ? (isConn ? 'UPSTREAM GATEWAY' : 'DIRECT WAN') : provDisp;
                const cfgProvLow = String(state.status.provider || state.settings?.provider || '').toLowerCase();
                const liveProvLow = String(state.status.active_provider || cfgProvLow || '').toLowerCase();
                const isProvPending = Boolean(isConn && !disc && cfgProvLow && liveProvLow && cfgProvLow !== liveProvLow);
                const pendingTargetAction = cfgProvLow === 'custom' ? "window.navigate('configs')" : "window.openCardPopup('servers-gate')";
                const pendingLabel = cfgProvLow === 'custom' ? 'STATIC' : cfgProvLow.toUpperCase();
                return `
                  <div class="hud-card-label" style="display: flex; align-items: center; justify-content: space-between; gap: 4px;">
                    <span>${disc ? 'Link Status' : 'Flight Status'}</span>
                    <span id="hud-val-proto" class="badge" role="button" tabindex="0" onclick="window.openCardPopup('ovpn-engine')" style="font-size: 9.5px; padding: 1px 6px; cursor: pointer; flex-shrink: 0;" title="${escapeHtml(pMeta.title + protoSuffix)}">${escapeHtml(pMeta.badge)}</span>
                  </div>
                  <div class="hud-card-value" style="display: flex; align-items: center; gap: 6px; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
                    <span id="hud-val-provider" role="button" tabindex="0" onclick="window.openCardPopup('settings-core')" style="cursor: pointer; overflow: hidden; text-overflow: ellipsis;" title="Active VPN Provider — Click to switch provider or core tunnel settings">${escapeHtml(effProvDisp)}</span>
                    <span id="hud-val-provider-pending" role="button" tabindex="0" onclick="${pendingTargetAction}" style="display: ${isProvPending ? 'inline-flex' : 'none'}; align-items: center; font-size: 10px; font-weight: 800; color: var(--status-amber); cursor: pointer; flex-shrink: 0; letter-spacing: 0.2px;" title="${escapeHtml(`Live tunnel is still on ${liveProvLow.toUpperCase()} — Click to switch to ${pendingLabel}`)}">→ ${escapeHtml(pendingLabel)}</span>
                  </div>
                  <div id="hud-val-location" class="hud-card-sub" role="button" tabindex="0" onclick="window.navigateGateOrConfigs()" style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: var(--text-main); cursor: pointer;" title="${escapeHtml(locDisp)} — Click to change Destination Server or Config File">${escapeHtml(locDisp)}</div>
                  <div class="hud-mode-row" style="margin-top: 5px; gap: 3px; align-items: center; justify-content: space-between; padding-right: 2px; flex-wrap: nowrap;">
                    <span class="hud-mode-label" role="button" tabindex="0" style="font-size: 10.5px; cursor: pointer; white-space: nowrap;" onclick="window.navigate('server-mode')" title="Inbound Travel VPN Servers (WireGuard® &amp; OpenVPN®) — Click to open Inbound Server Hangar">${disc ? 'Admin:' : 'Srv:'}</span>
                    <span style="display: inline-flex; align-items: center; gap: 4px; flex-shrink: 0; white-space: nowrap;">
                      <span id="hud-val-wgserver" class="hud-mode-val" role="button" tabindex="0" style="cursor: pointer; font-weight: 700; font-size: 10.5px; flex-shrink: 0; overflow: visible; color: ${state.status.wg_server_active ? 'var(--status-emerald)' : 'var(--text-dim)'};" onclick="window.toggleHudWgServer()" title="${escapeHtml(getHudWgServerTitle())}">${state.status.wg_server_active ? '🟢WG' : '⚪WG'}</span>
                      <span id="hud-val-ovpnsrv" role="button" tabindex="0" onclick="window.navigate('server-mode')" style="display: ${ovInst && !disc ? 'inline-flex' : 'none'}; align-items: center; font-size: 10.5px; font-weight: 700; color: ${ovSrvOn ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; cursor: pointer;" title="Inbound OpenVPN® Travel Server (${ovSrvOn ? `Active on TCP :${ovpnTcpPort} & UDP :${ovpnUdpPort}` : 'Ready'}) — Click to manage in Inbound Server">${ovSrvOn ? '🟢OVPN' : '⚪OVPN'}</span>
                      <span role="button" tabindex="0" onclick="window.openCardPopup('server-profile-cfg')" style="cursor: pointer; font-size: 11px; line-height: 1; padding: 0 1px; flex-shrink: 0; color: var(--accent-cyan); opacity: 0.95;" title="Configure Inbound VPN Server settings &amp; peers in place">⚙️</span>
                    </span>
                  </div>
                `;
              })()}
            </div>
          </div>

          <!-- Card 2: Cabin Seal (KS) & Flight Gate -->
          <div class="hud-card">
            <div class="hud-card-label">Cabin Seal (KS) &amp; Gate</div>
            <div class="hud-mode-row" style="margin-top: 2px;">
              <span class="hud-mode-label" title="Cabin Seal (Firewall Kill Switch)">Kill Switch:</span>
              <span id="hud-val-ks" class="hud-mode-val" role="button" tabindex="0" style="color: ${state.status.kill_switch ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-weight: 700; cursor: pointer;" title="Cabin Seal Kill Switch — Click to toggle ON (block leaks) or OFF" onclick="window.toggleKillSwitch()">
                ${state.status.kill_switch ? '🟢 STRICT (Leaks Blocked)' : '🟠 OFF (Open)'}
              </span>
            </div>
            <div class="hud-mode-row">
              <span class="hud-mode-label" title="Active VPN Server Hostname or Config File">Gate ID:</span>
              <span id="hud-val-gate" class="hud-mode-val" role="button" tabindex="0" onclick="window.navigateGateOrConfigs()" style="cursor: pointer;" title="${escapeHtml(gateIdTitle)}">
                ${gateIdIcon} ${escapeHtml(gateIdDisplay)}
              </span>
            </div>
            <div class="hud-mode-row">
              <span class="hud-mode-label" title="Remote VPN Server IP &amp; Port">Gate IP:</span>
              <span id="hud-val-gate-ip" class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('settings-advanced')" style="cursor: pointer;" title="VPN Endpoint IP: ${escapeHtml(gateIpTooltip)} — Click to open Advanced Protocol &amp; Port Settings in place">
                ${escapeHtml(gateIpDisplay)}
              </span>
            </div>
            <div class="hud-mode-row">
              <span id="hud-lbl-extip" class="hud-mode-label" title="${isConn ? 'Protected VPN Exit IP visible to external websites &amp; apps' : 'Direct ISP / WAN Public IP visible to external websites (VPN Disconnected)'}">${isConn ? 'VPN Exit IP:' : 'ISP / WAN IP:'}</span>
              <span id="hud-val-ip" class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('leak-audit')" style="cursor: pointer; color: var(--accent-cyan); font-weight: 700;" title="Click to run 5-Vector Security &amp; Leak Audit in place (${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'}: ${escapeHtml(state.status.external_ip || 'Unavailable')})">
                ${escapeHtml(state.status.external_ip || 'Unavailable')}
              </span>
            </div>
          </div>

          <!-- Card 3: Flight Mode & Avionics (Gate Mode, Specialty, Autopilot & Standby) -->
          <div class="hud-card">
            <div class="hud-card-label">Flight Mode &amp; Avionics</div>
            <div class="hud-mode-row" style="margin-top: 2px;">
              <span class="hud-mode-label">Gate Mode:</span>
              <select id="hud-select-gatemode" class="hud-inline-select" onchange="window.setGateSelectMode(this.value)" title="Switch Gate Select Mode">
                ${(() => {
                  const hudProv = String(state.status.provider || state.settings?.provider || 'nordvpn').toLowerCase();
                  const hudGrp = String(state.status.server_group || state.settings?.server_group || 'standard').toLowerCase();
                  const hudOpts = getGateModeOptionList(hudProv, hudGrp, 'hud');
                  const hudAllowed = hudOpts.map(([k]) => k);
                  const rawHudGate = isCustomMode ? 'custom' : (state.status.gate_select || hudAllowed[0]);
                  const effHudGate = hudAllowed.includes(rawHudGate) ? rawHudGate : hudAllowed[0];
                  return hudOpts.map(([k, lbl]) => `<option value="${escapeHtml(k)}" ${k === effHudGate ? 'selected' : ''}>${escapeHtml(lbl)}</option>`).join('');
                })()}
              </select>
            </div>
            <div class="hud-mode-row">
              <span class="hud-mode-label">Server Group:</span>
              <select id="hud-select-servergroup" class="hud-inline-select" onchange="window.setServerGroup(this.value)" ${isCustomMode ? 'disabled' : ''} title="Switch Server Group">
                ${formatHudServerGroupOptionsHtml(state.status.server_group === 'double' ? 'double_vpn' : (state.status.server_group || 'standard'))}
              </select>
            </div>
            <div class="hud-mode-row">
              <span class="hud-mode-label">Autopilot:</span>
              <span id="hud-val-autopilot" class="hud-mode-val" role="button" tabindex="0" style="cursor: pointer; font-weight: 700; color: ${state.status.autopilot_enabled !== false ? 'var(--status-emerald)' : 'var(--text-dim)'};" onclick="window.toggleHudAutopilot()" title="Click to toggle Autopilot ON or OFF">
                ${state.status.autopilot_enabled !== false ? '🟢 ON (Self-Healing)' : '⚪ OFF'}
              </span>
            </div>
            <div class="hud-mode-row">
              <span class="hud-mode-label">Standby:</span>
              <span id="hud-val-standby" class="hud-mode-val" role="button" tabindex="0" style="cursor: pointer; font-weight: 700; color: ${state.status.standby_pinned ? 'var(--status-amber)' : (state.status.standby_ready ? 'var(--accent-cyan)' : 'var(--text-dim)')};" onclick="window.openCardPopup('maint-autopilot')" title="${state.status.standby_host ? `Armed Standby: ${escapeHtml(state.status.standby_host)} (Click to configure Warm Standby)` : 'Click to configure Warm Standby'}">
                ${state.status.standby_pinned ? '📌 Pinned' : (state.status.standby_ready ? '⚡ Standby Armed' : '⚪ Idle')}
              </span>
            </div>
          </div>

          <!-- Card 4: Runway, Traffic & Universal Router CPU / RAM Telemetry -->
          <div class="hud-card">
            <div class="hud-card-label">Runway, Traffic &amp; CPU</div>
            <div class="hud-mode-row" style="margin-top: 2px;">
              <span class="hud-mode-label" title="Tunnel Round-Trip Ping Delay">Ping:</span>
              <span class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('speedtest-main')" style="cursor: pointer;" title="Click to open Speedometer &amp; Latency Benchmark in place without leaving this screen">
                ⚡ <span id="hud-val-latency" style="color: var(--text-main); font-weight: 700;">${state.status.latency_ms > 0 ? state.status.latency_ms.toFixed(1) + ' ms' : 'N/A'}</span>
              </span>
            </div>
            ${(() => {
              const tMeta = getHudTunnelTooltipMeta();
              return `
              <div class="hud-mode-row">
                <span id="hud-lbl-hs" class="hud-mode-label" title="${escapeHtml(tMeta.labelTitle)}">Tunnel:</span>
                <span id="hud-val-hs" class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('speedtest-main')" style="font-weight: 700; color: ${isConn ? 'var(--status-emerald)' : 'var(--text-dim)'}; cursor: pointer;" title="${escapeHtml(tMeta.valueTitle)}">
                  ${isConn ? `🟢 Clear (${state.status.handshake_age_seconds ?? 0}s)` : '⚪ Idle'}
                </span>
              </div>`;
            })()}
            <div class="hud-mode-row">
              <span class="hud-mode-label" title="Session VPN Data Downloaded (↓) &amp; Uploaded (↑)">Traffic:</span>
              <span class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('diag-usage')" style="cursor: pointer; font-size: 11.5px;" title="Click to open Today &amp; Monthly Bandwidth Accounting in place without leaving this screen">
                <span id="hud-val-traffic" style="color: var(--accent-cyan); font-weight: 700;">↓ ${formatBytes(state.status.transfer_rx_bytes)}</span>
                <span style="color: var(--text-dim);"> · </span>
                <span id="hud-val-traffic-tx" style="color: var(--text-muted);">↑ ${formatBytes(state.status.transfer_tx_bytes)}</span>
              </span>
            </div>
            ${(() => {
              const cpuPct = Number(state.status.cpu_load_pct || 0);
              const ramPct = Number(state.status.ram_used_pct || 0);
              const flashPct = Number(state.status.flash_used_pct || 0);
              const cpuCol = cpuPct >= 85 ? 'var(--status-coral)' : (cpuPct >= 60 ? 'var(--status-amber)' : 'var(--status-emerald)');
              const ramCol = (ramPct >= 85 || flashPct >= 85) ? 'var(--status-amber)' : 'var(--text-muted)';
              const ramText = flashPct >= 85 ? `RAM ${ramPct}% • FLASH ${flashPct}%` : `RAM ${ramPct}%`;
              return `
                <div class="hud-mode-row">
                  <span class="hud-mode-label" title="Router CPU &amp; RAM Utilization">Load:</span>
                  <span class="hud-mode-val" role="button" tabindex="0" onclick="window.openCardPopup('settings-workload')" style="cursor: pointer;" title="Click to open Router Hardware &amp; VPN Workload Optimizer in place without leaving this screen">
                    <span id="hud-val-cpu" style="font-weight: 700; color: ${cpuCol};">CPU ${cpuPct}%</span>
                    <span style="color: var(--text-dim);"> • </span>
                    <span id="hud-val-ram" style="color: ${ramCol};">${ramText}</span>
                  </span>
                </div>
                <div role="button" tabindex="0" onclick="window.openCardPopup('settings-workload')" style="width: 100%; height: 4px; background: rgba(255,255,255,0.08); border-radius: 3px; overflow: hidden; margin-top: 5px; cursor: pointer;" title="Router CPU Load (${cpuPct}%) — Click to open Workload Optimizer in place">
                  <div id="hud-cpu-bar-fill" style="height: 100%; width: ${Math.min(100, Math.max(3, cpuPct))}%; background: ${cpuCol}; transition: width 0.35s ease, background 0.35s ease;"></div>
                </div>
              `;
            })()}
          </div>
        </div>

        <!-- Collapsed Slim Status Pill -->
        <div class="hud-pill-bar">
          <div id="master-switch-btn-pill" role="button" tabindex="0" style="cursor: pointer; display: flex; align-items: center; gap: 6px; padding: 2px 8px; border-radius: var(--radius-sm); background: var(--bg-surface-subtle);" title="Click to Connect or Disconnect VPN">
            <span id="pill-val-power-icon" style="color: ${isConn ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-size: 14px;">⏻</span>
            <strong id="pill-val-runway" class="u-text-main">${isConn ? 'Runway Clear' : 'Runway Idle'}</strong>
          </div>
          <div id="pill-val-dest" class="hud-pill-item" role="button" tabindex="0" onclick="window.navigateGateOrConfigs()" style="cursor: pointer;" title="Click to change Destination Server or Config File">
            <strong>${escapeHtml(provDisp)}:</strong> ${escapeHtml(locDisp)}
          </div>
          <div class="hud-pill-item">
            <span id="pill-val-latency" role="button" tabindex="0" onclick="window.openCardPopup('speedtest-main')" style="cursor: pointer;" title="Click to open Speedometer &amp; Latency Benchmark in place">${Number(state.status.latency_ms) > 0 ? `⚡ ${Number(state.status.latency_ms).toFixed(1)}ms` : '⚡ N/A'}</span>
          </div>
          <div class="hud-pill-item">
            <span id="pill-val-ks" role="button" tabindex="0" onclick="window.toggleKillSwitch()" style="cursor: pointer;" title="Cabin Seal Kill Switch — Click to toggle ON or OFF">Cabin Seal: ${state.status.kill_switch ? '🟢 STRICT' : '🟠 OFF'}</span>
          </div>
          <div id="pill-val-gate" class="hud-pill-item" role="button" tabindex="0" onclick="window.navigateGateOrConfigs()" style="cursor: pointer;" title="${escapeHtml(gateIdTitle)}">
            <span id="hud-pill-gate">Gate: ${gateIdIcon} ${escapeHtml(gateIdDisplay)}</span>
          </div>
          <div class="hud-pill-item" role="button" tabindex="0" onclick="window.openCardPopup('diag-usage')" style="cursor: pointer;" title="Click to view Today &amp; Monthly Bandwidth Accounting in place">
            <span id="pill-val-traffic">🚀 ${formatBytes(state.status.transfer_rx_bytes)}</span>
          </div>
          <div class="hud-pill-item" role="button" tabindex="0" onclick="window.openCardPopup('settings-workload')" style="cursor: pointer;" title="Click to open Hardware &amp; VPN Workload Optimizer in place">
            <span id="hud-pill-cpu">🖥️ CPU: ${Number(state.status.cpu_load_pct || 0)}%</span>
          </div>
        </div>
      </section>

      <!-- Dynamic Content Area -->
      <div id="content-area" class="content"></div>
      ${(!isDiscreetModeActive() && safeStorageGet('localStorage', 'sys_gw_support_bar_dismissed') !== '1') ? `
      <div id="wgop-providers-tip-bar" style="margin: 12px 18px 18px; padding: 10px 14px; border-radius: var(--radius-md); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; font-size: 12px; color: var(--text-muted);">
        <span>☕ <strong>Enjoying WGOPilot™?</strong> View supported VPN partner links or support independent development.</span>
        <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
          <button type="button" class="hud-toggle-btn" onclick="window.dismissSupportOnceBar(); window.openProviderComparisonModal();" style="font-size: 11.5px; font-weight: 700; padding: 4px 10px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);">🎁 Providers &amp; Support</button>
          <button type="button" class="hud-toggle-btn" onclick="window.dismissSupportOnceBar();" style="font-size: 11.5px; padding: 4px 9px; color: var(--text-dim);" title="Dismiss permanently — will not appear again">✕ Dismiss</button>
        </div>
      </div>
      ` : ''}
    </main>
  `;

  bindEvents();
  window.applyBrowserTranslateGuards?.(document.body);
  renderDebugBanner();
  renderUserAdvisoriesBanner();
  renderDriftBanner();
  renderContentArea();
  applyCrestTransparency();
  const newSidebar = document.querySelector('.sidebar-nav');
  if (newSidebar && savedSidebarScrollTop > 0) {
    newSidebar.scrollTop = savedSidebarScrollTop;
  }
  const newPopup = document.querySelector('.card-popup-body');
  if (newPopup && savedPopupScrollTop > 0) {
    newPopup.scrollTop = savedPopupScrollTop;
  }
  if (savedWindowScrollY > 0) {
    state._ignoreZeroScrollUntil = Date.now() + 350;
    window.scrollTo(0, savedWindowScrollY);
    if (typeof requestAnimationFrame === 'function') {
      requestAnimationFrame(() => {
        window.scrollTo(0, savedWindowScrollY);
        state._preserveScrollY = savedWindowScrollY;
        state._lastUserScrollY = savedWindowScrollY;
        state._isRenderingDom = false;
      });
    } else {
      state._isRenderingDom = false;
    }
  } else {
    state._isRenderingDom = false;
  }
  upgradeCockpitIconsInDom();
}

export function getRouteTitle(route) {
  const map = {
    'cockpit': 'Cockpit',
    'quick-setup': 'Flight Wizards',
    'servers': 'Select Destination (Live Servers)',
    'configs': 'Tunnel Configs (.conf / .ovpn)',
    'split-tunnel': 'Split-Tunneling (Devices & Domains)',
    'speedtest': 'Speedometer & Latency Benchmark',
    'leak-test': 'Security & Leak Audit',
    'backup': 'Backup & Restore Manager',
    'server-mode': 'Inbound VPN Server (Hangar)',
    'settings': 'Settings & Avionics Tuning',
    'notifications': 'Push & Email Alerts',
    'setup': '3-Step First-Flight Wizard',
    'maintenance': 'Maintenance Hangar',
    'notes': "Pilot's Logbook & Notes",
    'help': 'Documentation & Knowledge Base',
    'diagnostics': 'Diagnostics & Flight Recorder'
  };
  return map[route] || 'WGOPilot Cockpit';
}

export function formatRouterBadgeHtml() {
  const bName = state.status.board || state.workloadOptimizer?.data?.hardware?.board || 'Router';
  const siteLbl = String(state.status.site_label || state.settings?.site_label || '').trim();
  const hostLbl = String(state.status.router_hostname || state.settings?.router_hostname || '').trim();
  const bRam  = state.status.ram_total_mb || state.workloadOptimizer?.data?.hardware?.ram_mb || 0;
  const bCore = state.status.cpu_cores || state.workloadOptimizer?.data?.hardware?.cpu_cores || 0;
  const fTot  = state.status.flash_total_mb || 0;
  const fFree = state.status.flash_free_mb ?? 0;
  const fUsed = Math.max(0, fTot - fFree);
  const specParts = [];
  if (bRam) specParts.push(`${bRam}MB RAM`);
  if (bCore) specParts.push(`${bCore} Core${bCore > 1 ? 's' : ''}`);
  if (fTot > 0) specParts.push(`Flash: ${fFree}MB/${fTot}MB Free`);
  const specLine = specParts.join(' • ');

  const activeTag = siteLbl || (hostLbl && hostLbl.toLowerCase() !== 'openwrt' ? hostLbl : '');
  const discreet = isDiscreetModeActive();
  try {
    if (discreet) {
      document.title = 'System Administration Gateway';
    } else {
      document.title = activeTag
        ? `[${activeTag}] WGOPilot™ — Flight Control`
        : 'WGOPilot™ — Flight Control for WireGuard® & OpenVPN® on OpenWrt®';
    }
    applyDiscreetModeToDom();
  } catch (e) {}

  const curVer = state.updateInfo?.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
  const rawOwrtVer = String(state.status?.openwrt_version || '').replace(/^OpenWrt(?:®)?\s*/i, '').trim();
  const owrtVer = rawOwrtVer || COCKPIT_DEFAULTS.OPENWRT_FALLBACK_VER || '24.10';
  const hwTooltip = `Router Hardware: ${bRam}MB RAM • ${bCore} CPU Core(s) • Flash Storage: ${fFree}MB Free / ${fUsed}MB Used / ${fTot}MB Total — Click this line to open Hardware & Workload Optimizer in place`;
  const badgeTitle = discreet
    ? `${activeTag ? `${activeTag} — ` : ''}${bName} (OpenWrt® ${owrtVer}) • System Gateway v${curVer} • Click router name to set Site Label`
    : `${activeTag ? `${activeTag} — ` : ''}${bName} (OpenWrt® ${owrtVer}) • Running WGOPilot™ v${curVer} • Click router name to set Site Label`;
  return `
    <div style="font-size: 11px; font-weight: 700; color: var(--text-main); max-width: 440px; overflow: hidden; display: flex; align-items: center; gap: 5px;" title="${escapeHtml(badgeTitle)}">
      ${activeTag ? `<span style="flex-shrink: 0; padding: 1px 6px; border-radius: 4px; background: rgba(0, 180, 216, 0.18); border: 1px solid rgba(0, 180, 216, 0.45); color: var(--accent-cyan); font-size: 10px; font-weight: 800;">🏷️ ${escapeHtml(activeTag)}</span>` : ''}
      <span style="display: inline-flex; align-items: center; gap: 4px; min-width: 0; flex: 0 1 auto; overflow: hidden;"><span style="flex-shrink: 0; display: inline-flex; align-items: center;">${cockpitIcon('router', 13, 'var(--accent-cyan)')}</span><span style="overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">${escapeHtml(bName)}</span></span>
      <span class="badge desktop-only" style="flex-shrink: 0; white-space: nowrap; font-size: 9.5px; padding: 1px 6px;">OpenWrt®: ${escapeHtml(owrtVer)}</span>
    </div>
    ${specLine ? `
      <div onclick="event.stopPropagation(); window.openCardPopup('settings-workload')" style="font-size: 10px; color: var(--text-dim); margin-top: 1px; cursor: pointer;" title="${escapeHtml(hwTooltip)}">
        ${escapeHtml(specLine)}
      </div>
    ` : ''}
  `;
}

export async function promptSiteLabel() {
  const cur = String(state.status.site_label || state.settings?.site_label || '').trim();
  const next = await showCockpitPrompt(
    'Enter a Router Site Label to identify this router in the top-right badge, push notifications, and browser tab title when managing multiple routers (leave blank to clear):',
    cur,
    { title: '🏷️ Set Router Site Label', placeholder: 'e.g. Home, Cabin, Office-HQ, Travel-GL', okText: 'Save Label' }
  );
  if (next === null) return;
  const clean = next.trim();
  const v = validateFieldValue('site_label', clean, { allowEmpty: true, label: 'Router Site Label' });
  if (!v.ok) {
    showToast('⚠️ ' + v.error, 'error');
    return;
  }
  const ok = await applySetting('SITE_LABEL', v.value || 'clear');
  if (ok) {
    state.status.site_label = v.value;
    if (state.settings) state.settings.site_label = v.value;
    updateTelemetryUI();
  }
}
window.promptSiteLabel = promptSiteLabel;

export function updateTelemetryUI() {
  const isHydrated = Boolean(state.status?._telemetryHydrated);
  const isConn = Boolean(state.status.connected);
  const disc = isDiscreetModeActive();
  const activeProv = state.status.active_provider || state.status.provider;
  const provDisp = !isHydrated
    ? 'SYNCING…'
    : (disc
      ? (isConn ? 'UPSTREAM GATEWAY' : 'DIRECT WAN')
      : (isConn ? (activeProv ? activeProv.toUpperCase() : 'VPN TUNNEL') : 'DIRECT WAN'));
  const locDisp = !isHydrated
    ? 'Loading live router telemetry…'
    : (isConn ? (state.status.location || 'Connected') : 'Direct WAN (Native)');
  const protoEl = document.getElementById('hud-val-proto');
  if (protoEl) {
    const pMeta = getHudProtocolMeta();
    const protoSuffix = disc ? ' — Click to switch Outbound Link Protocol' : ' — Click to switch Outbound Tunnel Protocol (WireGuard® / OpenVPN® / AmneziaWG)';
    protoEl.innerText = pMeta.badge;
    protoEl.title = pMeta.title + protoSuffix;
  }
  const ovSrvEl = document.getElementById('hud-val-ovpnsrv');
  if (ovSrvEl) {
    const ovInst = !!(state.status.ovpn_installed || state.ovpn?.installed);
    const ovSrvOn = !!(state.status.ovpn_server_active || state.server?.ovpn_server_active);
    const ovpnTcpPort = Number(state.server?.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const ovpnUdpPort = Number(state.server?.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
    ovSrvEl.style.display = (ovInst && !disc) ? 'inline-flex' : 'none';
    ovSrvEl.style.color = ovSrvOn ? 'var(--status-emerald)' : 'var(--accent-cyan)';
    ovSrvEl.innerText = ovSrvOn ? '🟢OVPN' : '⚪OVPN';
    ovSrvEl.title = `Inbound OpenVPN® Travel Server (${ovSrvOn ? `Active on TCP :${ovpnTcpPort} & UDP :${ovpnUdpPort}` : 'Ready'}) — Click to manage in Inbound Server`;
  }

  const prov = document.getElementById('hud-val-provider');
  const loc = document.getElementById('hud-val-location');
  const lat = document.getElementById('hud-val-latency');
  const hs = document.getElementById('hud-val-hs');
  const traf = document.getElementById('hud-val-traffic');
  const trafTx = document.getElementById('hud-val-traffic-tx');
  const ks = document.getElementById('hud-val-ks');
  const hudIpLbl = document.getElementById('hud-lbl-extip');
  const hudIp = document.getElementById('hud-val-ip');
  const boardLbl = document.getElementById('router-model-label');
  const hudExtIpDisp = state.status.external_ip || 'Unavailable';
  if (hudIpLbl) {
    hudIpLbl.innerText = isConn ? 'VPN Exit IP:' : 'ISP / WAN IP:';
    hudIpLbl.title = isConn
      ? 'Protected VPN Exit IP visible to external websites & apps'
      : 'Direct ISP / WAN Public IP visible to external websites (VPN Disconnected)';
    if (disc) applyDiscreetModeToDom(hudIpLbl);
  }
  if (hudIp) {
    hudIp.innerText = hudExtIpDisp;
    hudIp.title = `Click to run Security & Leak Audit (${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'}: ${hudExtIpDisp})`;
    if (disc) applyDiscreetModeToDom(hudIp);
  }
  syncRouterModelLabel(boardLbl);
  const ring = document.getElementById('master-switch-ring');
  const txt = document.getElementById('switch-status-text');

  const isConnectingOp = Boolean(state._connectingStatusLabel);
  if (prov) prov.innerText = provDisp;
  const provPendingEl = document.getElementById('hud-val-provider-pending');
  if (provPendingEl) {
    const cfgProvLow = String(state.status.provider || state.settings?.provider || '').toLowerCase();
    const liveProvLow = String(state.status.active_provider || cfgProvLow || '').toLowerCase();
    const isProvPending = Boolean(isConn && !disc && cfgProvLow && liveProvLow && cfgProvLow !== liveProvLow);
    if (isProvPending) {
      const pendingLabel = cfgProvLow === 'custom' ? 'STATIC' : cfgProvLow.toUpperCase();
      provPendingEl.style.display = 'inline-flex';
      provPendingEl.innerText = `→ ${pendingLabel}`;
      provPendingEl.title = `Live tunnel is still on ${liveProvLow.toUpperCase()} — Click to switch to ${pendingLabel}`;
      provPendingEl.onclick = () => {
        if (cfgProvLow === 'custom') window.navigate?.('configs');
        else window.openCardPopup?.('servers-gate');
      };
    } else {
      provPendingEl.style.display = 'none';
    }
  }
  if (loc) {
    if (isConnectingOp && state._connectingTargetLabel) {
      loc.innerText = `➔ ${state._connectingTargetLabel}`;
      loc.style.color = 'var(--accent-cyan)';
      loc.title = `Routing flight to ${state._connectingTargetLabel}...`;
    } else {
      loc.innerText = locDisp;
      loc.style.color = '';
      loc.title = `${locDisp} — Click to change Destination Server or Config File`;
    }
  }
  const latMs = Number(state.status.latency_ms) || 0;
  if (lat) lat.innerText = latMs > 0 ? `${latMs.toFixed(1)} ms` : 'N/A';
  const pillLat = document.getElementById('pill-val-latency');
  if (pillLat) pillLat.innerText = latMs > 0 ? `⚡ ${latMs.toFixed(1)}ms` : '⚡ N/A';
  if (hs) {
    const tMeta = getHudTunnelTooltipMeta();
    hs.innerText = isConn ? `🟢 Clear (${state.status.handshake_age_seconds ?? 0}s)` : '⚪ Idle';
    hs.style.color = isConn ? 'var(--status-emerald)' : 'var(--text-dim)';
    hs.title = tMeta.valueTitle;
    const hsLbl = document.getElementById('hud-lbl-hs');
    if (hsLbl) hsLbl.title = tMeta.labelTitle;
  }
  if (traf) traf.innerText = `↓ ${formatBytes(state.status.transfer_rx_bytes)}`;
  if (trafTx) trafTx.innerText = `↑ ${formatBytes(state.status.transfer_tx_bytes)}`;
  if (ks) {
    ks.innerText = state.status.kill_switch ? '🟢 STRICT (Leaks Blocked)' : '🟠 OFF (Open)';
    ks.style.color = state.status.kill_switch ? 'var(--status-emerald)' : 'var(--status-amber)';
  }
  const pillKs = document.getElementById('pill-val-ks');
  if (pillKs) {
    pillKs.innerText = `Cabin Seal: ${state.status.kill_switch ? '🟢 STRICT' : '🟠 OFF'}`;
  }

  const isCustomMode = (state.status.provider && ['custom', 'manual', 'static'].includes(state.status.provider.toLowerCase())) || state.status.gate_select === 'custom';

  const pillPwrIcon = document.getElementById('pill-val-power-icon');
  if (pillPwrIcon) pillPwrIcon.style.color = isConn ? 'var(--status-emerald)' : 'var(--text-dim)';
  const pillRunway = document.getElementById('pill-val-runway');
  if (pillRunway) pillRunway.innerText = isConn ? 'Runway Clear' : 'Runway Idle';
  const pillDest = document.getElementById('pill-val-dest');
  if (pillDest) pillDest.innerHTML = `<strong>${escapeHtml(provDisp)}:</strong> ${escapeHtml(locDisp)}`;
  const pillTraffic = document.getElementById('pill-val-traffic');
  if (pillTraffic) pillTraffic.innerText = `🚀 ${formatBytes(state.status.transfer_rx_bytes)}`;

  // Update Card 3: Flight Mode & Avionics controls
  const hudGateModeSel = document.getElementById('hud-select-gatemode');
  if (hudGateModeSel) {
    if (document.activeElement !== hudGateModeSel) {
      const gmProv = String(state.status.provider || state.settings?.provider || 'nordvpn').toLowerCase();
      const gmGrp = String(state.status.server_group || state.settings?.server_group || 'standard').toLowerCase();
      const targetGm = isCustomMode ? 'custom' : (state.status.gate_select || '');
      syncGateModeSelectOptions(hudGateModeSel, gmProv, gmGrp, targetGm, 'hud');
    }
  }
  const hudSrvGroupSel = document.getElementById('hud-select-servergroup');
  if (hudSrvGroupSel) {
    hudSrvGroupSel.disabled = !!isCustomMode;
    if (document.activeElement !== hudSrvGroupSel) {
      const normSg = state.status.server_group === 'double' ? 'double_vpn' : (state.status.server_group || 'standard');
      const nextGroups = getHudServerGroupsList();
      const curKeys = Array.from(hudSrvGroupSel.options).map(o => o.value).join('|');
      const nextKeys = nextGroups.map(g => g.key).join('|');
      if (curKeys !== nextKeys) {
        hudSrvGroupSel.innerHTML = formatHudServerGroupOptionsHtml(normSg);
      }
      if (Array.from(hudSrvGroupSel.options).some(o => o.value === normSg)) {
        hudSrvGroupSel.value = normSg;
      } else if (hudSrvGroupSel.options.length > 0) {
        hudSrvGroupSel.selectedIndex = 0;
      }
    }
  }
  const hudAp = document.getElementById('hud-val-autopilot');
  if (hudAp) {
    const apOn = state.status.autopilot_enabled !== false;
    hudAp.innerText = apOn ? '🟢 ON (Self-Healing)' : '⚪ OFF';
    hudAp.style.color = apOn ? 'var(--status-emerald)' : 'var(--text-dim)';
  }
  const hudSb = document.getElementById('hud-val-standby');
  if (hudSb) {
    const sbPin = !!state.status.standby_pinned;
    const sbRdy = !!state.status.standby_ready;
    hudSb.innerText = sbPin ? '📌 Pinned' : (sbRdy ? '⚡ Standby Armed' : '⚪ Idle');
    hudSb.style.color = sbPin ? 'var(--status-amber)' : (sbRdy ? 'var(--accent-cyan)' : 'var(--text-dim)');
    hudSb.title = state.status.standby_host ? `Armed Standby: ${state.status.standby_host} (Click to manage)` : 'Click to configure Warm Standby';
  }
  const hudWgSrv = document.getElementById('hud-val-wgserver');
  if (hudWgSrv) {
    const srvOn = !!state.status.wg_server_active;
    hudWgSrv.innerText = srvOn ? '🟢WG' : '⚪WG';
    hudWgSrv.style.color = srvOn ? 'var(--status-emerald)' : 'var(--text-dim)';
    hudWgSrv.title = getHudWgServerTitle();
  }

  // Update Card 4: CPU & RAM telemetry
  const cpuPct = Number(state.status.cpu_load_pct || 0);
  const ramPct = Number(state.status.ram_used_pct || 0);
  const cpuCol = cpuPct >= 85 ? 'var(--status-coral)' : (cpuPct >= 60 ? 'var(--status-amber)' : 'var(--status-emerald)');
  const hudCpu = document.getElementById('hud-val-cpu');
  if (hudCpu) {
    hudCpu.innerText = `CPU ${cpuPct}%`;
    hudCpu.style.color = cpuCol;
  }
  const flashPct = Number(state.status.flash_used_pct || 0);
  const hudRam = document.getElementById('hud-val-ram');
  if (hudRam) {
    hudRam.innerText = flashPct >= 85 ? `RAM ${ramPct}% • FLASH ${flashPct}%` : `RAM ${ramPct}%`;
    hudRam.style.color = (ramPct >= 85 || flashPct >= 85) ? 'var(--status-amber)' : 'var(--text-muted)';
  }
  const hudCpuBar = document.getElementById('hud-cpu-bar-fill');
  if (hudCpuBar) {
    hudCpuBar.style.width = `${Math.min(100, Math.max(3, cpuPct))}%`;
    hudCpuBar.style.background = cpuCol;
    if (hudCpuBar.parentElement) {
      hudCpuBar.parentElement.title = `Router CPU Load (${cpuPct}%) — Click to open Workload Optimizer in place`;
    }
  }
  const pillCpu = document.getElementById('hud-pill-cpu');
  if (pillCpu) pillCpu.innerText = `🖥️ CPU: ${cpuPct}%`;
  const gateMeta = formatActiveGateMeta(state.status, isCustomMode);
  const gateIdDisplay = gateMeta.display;
  const gateIdIcon = gateMeta.icon;
  const gateIpDisplay = gateMeta.ipDisplay;
  const gateIpTooltip = gateMeta.ipTooltip;
  const epMeta = gateMeta.epMeta;

  const hudGate = document.getElementById('hud-val-gate');
  if (hudGate) {
    hudGate.innerHTML = `${gateIdIcon} ${escapeHtml(gateIdDisplay)}`;
    hudGate.title = gateMeta.title;
  }
  const hudGateIp = document.getElementById('hud-val-gate-ip');
  if (hudGateIp) {
    hudGateIp.innerText = gateIpDisplay;
    hudGateIp.title = `VPN Endpoint IP: ${gateIpTooltip} — Click to open Advanced Protocol & Port Settings in place`;
  }
  const pillGate = document.getElementById('hud-pill-gate');
  if (pillGate) pillGate.innerHTML = `Gate: ${gateIdIcon} ${escapeHtml(gateIdDisplay)}`;
  const pillGateWrap = document.getElementById('pill-val-gate');
  if (pillGateWrap) pillGateWrap.title = gateMeta.title;

  if (ring) {
    if (isConnectingOp) {
      ring.className = 'power-btn-ring-outer connecting';
    } else {
      ring.className = `power-btn-ring-outer ${isConn ? 'connected' : 'disconnected'}`;
    }
  }
  if (txt) {
    if (isConnectingOp) {
      txt.innerText = state._connectingStatusLabel || 'ROUTING...';
      txt.style.color = 'var(--accent-cyan)';
      txt.title = state._connectingStatusLabel || 'Routing VPN Tunnel...';
    } else {
      txt.innerText = isConn ? 'CONNECTED' : 'DISCONNECTED';
      txt.style.color = isConn ? 'var(--status-emerald)' : 'var(--text-dim)';
      txt.title = `Click to ${isConn ? 'Disconnect' : 'Connect'} VPN`;
    }
  }

  // Update Cockpit Cards
  const cardProv = document.getElementById('card-val-provider');
  const cardDest = document.getElementById('card-val-destination');
  const cardGate = document.getElementById('card-val-gate');
  const cardRunway = document.getElementById('card-val-runway');
  const cardSkies = document.getElementById('card-val-skies');
  const cardKs = document.getElementById('card-val-ks');
  const cardIp = document.getElementById('card-val-ip');
  const cardAssigned = document.getElementById('card-val-assigned');
  const cardGateSelect = document.getElementById('select-cockpit-gateselect');

  const btnSwitchGate = document.getElementById('btn-switch-gate');
  if (btnSwitchGate) btnSwitchGate.innerText = '🌐 Select Destination';
  if (cardProv) cardProv.innerText = isConn ? (activeProv ? activeProv.toUpperCase() : 'VPN TUNNEL') : 'None (Direct WAN)';
  if (cardDest) cardDest.innerText = locDisp;
  if (cardGate) {
    cardGate.innerText = isConn ? (state.status.hostname || epMeta.ip || 'Connected') : 'None (Direct WAN)';
    const epHint = (isConn && epMeta.ip)
      ? (epMeta.port ? ` (Endpoint ${epMeta.ip} • Port ${epMeta.port})` : ` (Endpoint ${epMeta.ip})`)
      : '';
    cardGate.title = `Remote VPN Server Endpoint${epHint} — Click to change Destination Gate or Config Profile`;
  }
  const cardCopyGateBtn = document.getElementById('card-btn-copy-gate');
  if (cardCopyGateBtn) {
    const hasGateIp = Boolean(isConn && epMeta.ip);
    cardCopyGateBtn.style.display = hasGateIp ? '' : 'none';
    cardCopyGateBtn.title = hasGateIp ? `Copy Endpoint IP (${epMeta.ip})` : 'Copy Endpoint IP';
  }
  if (cardRunway) {
    if (isConn) {
      cardRunway.innerHTML = state.status.ovpn_active
        ? `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (OpenVPN® ${escapeHtml(state.status.interface || 'tun_ovpn')})</span>`
        : `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (Handshake ${Number(state.status.handshake_age_seconds) || 0}s)</span>`;
    } else {
      cardRunway.innerHTML = `<span style="color: var(--text-dim); font-weight:700;">⚪ Idle (Disconnected)</span>`;
    }
  }
  if (cardSkies) {
    if (state.status?.wan_online === false) {
      cardSkies.innerHTML = `<span style="color: var(--danger, var(--status-coral)); font-weight: 700;">🔴 Offline (Check ISP WAN)</span>`;
    } else if (!isConn && (state.status.kill_switch || state.status.killswitch)) {
      cardSkies.innerHTML = `<span class="badge badge-warn" style="font-weight: 700;">🔒 Sealed by Cabin Seal (No Leaks)</span>`;
    } else {
      cardSkies.innerHTML = `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (Native WAN)</span>`;
    }
  }
  const flightDeck = document.getElementById('cockpit-flight-deck');
  if (flightDeck) {
    const isKsStrict = Boolean(state.status.kill_switch || state.status.killswitch);
    const pu = Number(state.status.paused_until || 0);
    const nowSec = Math.floor(Date.now() / 1000);
    const hasRem = state.status.paused_remaining !== undefined && state.status.paused_remaining !== null;
    const remSec = hasRem ? Number(state.status.paused_remaining) : (pu > nowSec ? (pu - nowSec) : 0);
    const isPaused = Boolean(state.status.paused || remSec > 0);
    let banner = document.getElementById('cockpit-cabinseal-lock-banner');
    if (state.status?._telemetryHydrated && !isConn && !isPaused && isKsStrict) {
      if (!banner) {
        flightDeck.insertAdjacentHTML('beforebegin', renderCabinSealLockBanner());
      }
    } else if (banner) {
      banner.remove();
    }
  }
  if (cardKs) {
    cardKs.className = `badge ${state.status.kill_switch ? 'badge-pass' : 'badge-warn'}`;
    cardKs.innerText = state.status.kill_switch ? '🟢 STRICT (Leaks Blocked)' : '🟠 OFF (Open)';
  }
  const cardBtnKs = document.getElementById('card-btn-ks');
  if (cardBtnKs) {
    const ksStrict = state.status.kill_switch_configured !== undefined ? (state.status.kill_switch_configured !== false) : Boolean(state.status.kill_switch);
    if (cardBtnKs.tagName === 'SELECT') {
      if (document.activeElement !== cardBtnKs) {
        cardBtnKs.value = ksStrict ? 'on' : 'off';
      }
      cardBtnKs.style.color = ksStrict ? 'var(--status-emerald)' : 'var(--status-coral)';
    } else {
      cardBtnKs.innerText = ksStrict ? '🟢 STRICT (Leaks Blocked)' : '🔴 OFF (Permissive)';
      cardBtnKs.style.color = ksStrict ? 'var(--status-emerald)' : 'var(--status-coral)';
    }
  }
  const extIpVal = String(state.status.external_ip || '').trim();
  const hasValidExtIp = Boolean(extIpVal && extIpVal !== 'Unavailable');
  const extIpRoleLabel = isConn ? 'VPN Exit IP' : 'ISP / WAN IP';
  if (cardIp) {
    cardIp.innerText = hasValidExtIp ? extIpVal : 'Unavailable';
    cardIp.title = `${extIpRoleLabel} — Click to run 5-Vector Security & Leak Audit in place`;
  }
  const cardCopyIpBtn = document.getElementById('card-btn-copy-ip');
  if (cardCopyIpBtn) {
    cardCopyIpBtn.style.display = hasValidExtIp ? '' : 'none';
    const copyTip = hasValidExtIp ? `Copy ${extIpRoleLabel} (${extIpVal})` : `Copy ${extIpRoleLabel}`;
    cardCopyIpBtn.title = copyTip;
    cardCopyIpBtn.setAttribute('aria-label', copyTip);
  }
  if (cardAssigned) cardAssigned.innerText = `${state.status.interface || state.settings?.interface || COCKPIT_DEFAULTS.INTERFACE} (${isConn ? (state.status.internal_ip || state.settings?.internal_ip || 'Assigned') : 'Unassigned'})`;
  if (cardGateSelect && document.activeElement !== cardGateSelect) {
    const gmProv = String(state.status.provider || state.settings?.provider || 'nordvpn').toLowerCase();
    const gmGrp = String(state.status.server_group || state.settings?.server_group || 'standard').toLowerCase();
    const isCockpitCustom = isCustomMode || state.status.gate_select === 'custom';
    const targetGm = isCockpitCustom ? 'custom' : (state.status.gate_select || '');
    syncGateModeSelectOptions(cardGateSelect, gmProv, gmGrp, targetGm, 'cockpit');
  }
  const cardDnsShield = document.getElementById('card-btn-dns-shield');
  if (cardDnsShield) {
    const rawHijack = state.status?.dns_hijack ?? state.settings?.advanced?.dns_hijack ?? state.settings?.dns_hijack;
    const dnsHijackOn = (rawHijack === true || rawHijack === '1' || rawHijack === 1);
    cardDnsShield.innerText = isConn
      ? (dnsHijackOn ? '🟢 ENFORCED (Hijack + Tunnel DNS)' : '🟢 ACTIVE (Encrypted Tunnel DNS)')
      : '⚪ STANDBY (Tunnel Disconnected)';
    cardDnsShield.style.color = isConn ? 'var(--status-emerald)' : 'var(--text-dim)';
  }
  const cardOvpnEngine = document.getElementById('card-btn-ovpn-engine');
  if (cardOvpnEngine) {
    const tp = state.status.tunnel_protocol || state.ovpn?.protocol || 'wireguard';
    const fb = !!(state.status.ovpn_stealth_fallback || state.ovpn?.stealth_fallback);
    const isOvpn = tp.startsWith('openvpn') || Boolean(state.status.ovpn_active);
    cardOvpnEngine.innerText = tp === 'openvpn_tcp'
      ? '🥷 OpenVPN® Stealth (TCP :443)'
      : (tp === 'openvpn_udp' || state.status.ovpn_active
        ? '🛡️ OpenVPN® Standard (UDP)'
        : `⚡ WireGuard® (Kernel UDP)${fb ? ' + 443 Fallback' : ''}`);
    cardOvpnEngine.style.color = isOvpn ? 'var(--status-amber)' : 'var(--accent-cyan)';
  }
  const cardMss = document.getElementById('card-val-mss');
  if (cardMss) {
    const activeMtu = Number(state.status.mtu || state.settings?.mtu || COCKPIT_DEFAULTS.MTU);
    const activeMss = activeMtu - (COCKPIT_DEFAULTS.TCP_IP_OVERHEAD ?? 40);
    const mtuFixOn = state.status.mtu_fix !== false;
    cardMss.innerText = `⚙️ ${activeMss}B (MTU ${activeMtu} • ${mtuFixOn ? 'Clamped' : 'Unclamped'})`;
    cardMss.title = `Click to configure Tunnel MTU (${activeMtu}), TCP MSS Clamping, or run Path MTU Probe`;
  }
  const cardApFailover = document.getElementById('card-btn-autopilot-failover');
  if (cardApFailover) {
    const loadThr = state.status.load_threshold ?? state.settings?.load_threshold ?? COCKPIT_DEFAULTS.LOAD_THRESHOLD ?? 80;
    cardApFailover.innerText = `⚙️ Failover @ ${loadThr}% Load`;
    cardApFailover.title = `Click to configure Autopilot Failover Load Threshold (${loadThr}%) & Autopilot Settings`;
  }
  const cardApEvent = document.getElementById('cockpit-autopilot-recent-event');
  if (cardApEvent) {
    const inner = getAutopilotRecentEventInnerHtml();
    if (cardApEvent.innerHTML !== inner) cardApEvent.innerHTML = inner;
    cardApEvent.style.display = inner ? 'block' : 'none';
  }
  const cardAwayBtn = document.getElementById('card-btn-away-mode');
  if (cardAwayBtn) {
    const awayOn = !!(state.status.remote_guard_enabled || state.server?.remote_guard?.enabled);
    cardAwayBtn.innerText = awayOn ? '🟢 ARMED (Away Mode)' : '⚪ STANDBY (Click to Arm)';
    cardAwayBtn.style.color = awayOn ? 'var(--status-emerald)' : 'var(--text-muted)';
  }
  renderDebugBanner();
  renderUserAdvisoriesBanner();
  renderDriftBanner();
  if (isDiscreetModeActive()) {
    applyDiscreetModeToDom(document.getElementById('hud-banner'));
  }
}

export function renderDebugBanner() {
  const container = document.getElementById('debug-banner-container');
  if (!container) return;
  const isDebugOn = !!(state.status?.debug_active || state.debugRecorder?.data?.active);
  const reqId = (state.debugRecorder?.data?.request_id && state.debugRecorder.data.request_id !== 'LOCKED')
    ? state.debugRecorder.data.request_id
    : (state.status?.debug_req_id || 'TRACING');
  const nextHtml = isDebugOn ? `
      <div class="global-banner-wrap" style="padding: 12px 18px; border-radius: var(--radius-md); background: rgba(245, 158, 11, 0.14); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap; box-shadow: 0 4px 16px rgba(245, 158, 11, 0.18);">
        <div style="display: flex; align-items: center; gap: 10px; flex: 1 1 320px;">
          <span style="font-size: 20px;">🛠️</span>
          <div>
            <div style="font-weight: 800; font-size: 13.5px; color: var(--status-amber); letter-spacing: 0.3px;">
              SUPPORT DEBUG FLIGHT RECORDER IS ACTIVE (${escapeHtml(reqId)})
            </div>
            <div style="font-size: 12px; color: var(--text-main); margin-top: 2px;">
              All WGOPilot CLI &amp; Web actions are being traced in RAM (Zero keys or tokens exposed). Reproduce your issue, then close &amp; export the report to turn off debugging.
            </div>
          </div>
        </div>
        <div class="u-flex-center-wrap">
          <button class="hud-toggle-btn" onclick="window.openSupportDebugRecorder()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px; font-size: 12px;">
            🩺 Open Flight Recorder
          </button>
          <button class="hud-toggle-btn" onclick="window.stopSupportDebugTrace()" style="background: var(--status-coral); color: #ffffff; border-color: var(--status-coral); font-weight: 800; padding: 7px 14px; font-size: 12px;">
            🛑 Close &amp; Export Support Report
          </button>
        </div>
      </div>
    ` : '';
  if (container.innerHTML !== nextHtml) {
    container.innerHTML = nextHtml;
  }
}
window.renderDebugBanner = renderDebugBanner;

export async function dismissAdvisoryBanner(id) {
  const cleanId = String(id || '').trim();
  if (!cleanId || !/^[A-Za-z0-9._-]{1,64}$/.test(cleanId)) return;
  if (!(state._dismissedAdvisoryIds instanceof Set)) {
    state._dismissedAdvisoryIds = new Set();
  }
  state._dismissedAdvisoryIds.add(cleanId);
  const prevList = Array.isArray(state.status?.active_advisories) ? state.status.active_advisories.slice() : [];
  if (state.status && Array.isArray(state.status.active_advisories)) {
    state.status.active_advisories = state.status.active_advisories.filter(a => String(a?.id || '') !== cleanId);
  }
  renderUserAdvisoriesBanner();
  try {
    const res = await callRpc('dismissAdvisory', { id: cleanId });
    if (res && res.status === 'error') {
      state._dismissedAdvisoryIds.delete(cleanId);
      if (state.status) state.status.active_advisories = prevList;
      renderUserAdvisoriesBanner();
      showToast(res.message || 'Could not dismiss advisory.', 'error');
    }
  } catch (e) {
    state._dismissedAdvisoryIds.delete(cleanId);
    if (state.status) state.status.active_advisories = prevList;
    renderUserAdvisoriesBanner();
  }
}
window.dismissAdvisoryBanner = dismissAdvisoryBanner;

export function renderUserAdvisoriesBanner() {
  const container = document.getElementById('advisory-banner-container');
  if (!container) return;
  if (isDiscreetModeActive() || isCoverModeLocked() || state.status?.advisories_enabled === false) {
    if (container.innerHTML !== '') container.innerHTML = '';
    return;
  }
  const rawList = Array.isArray(state.status?.active_advisories) ? state.status.active_advisories : [];
  const dismissedSet = state._dismissedAdvisoryIds instanceof Set ? state._dismissedAdvisoryIds : null;
  const list = rawList.filter(a => {
    if (!a || typeof a !== 'object') return false;
    const id = String(a.id || '').trim();
    if (!id || a.active === false) return false;
    if (dismissedSet && dismissedSet.has(id)) return false;
    return true;
  });
  if (list.length === 0) {
    if (container.innerHTML !== '') container.innerHTML = '';
    return;
  }
  const nextHtml = list.map(a => {
    const id = String(a.id || '').trim();
    const sev = String(a.severity || 'info').toLowerCase();
    const isCrit = sev === 'critical';
    const isHigh = sev === 'high';
    const isMed = sev === 'medium';
    const borderCol = (isCrit || isHigh) ? 'var(--status-coral)' : (isMed ? 'var(--status-amber)' : 'var(--accent-cyan)');
    const bgCol = isCrit ? 'rgba(239, 68, 68, 0.18)' : (isHigh ? 'rgba(239, 68, 68, 0.14)' : (isMed ? 'rgba(245, 158, 11, 0.14)' : 'rgba(0, 180, 216, 0.12)'));
    const badgeText = isCrit ? '🚨 Advisory (Critical)' : (isHigh ? '🚨 Advisory (High)' : (isMed ? '⚠️ Advisory (Medium)' : 'ℹ️ Advisory (Low)'));
    const safeUrl = /^https:\/\//i.test(String(a.url || '').trim()) ? String(a.url).trim() : '';
    return `
      <div class="global-banner-wrap user-advisory-banner" data-advisory-id="${escapeHtml(id)}" style="margin-bottom: 8px; padding: 12px 18px; border-radius: var(--radius-md); background: ${bgCol}; border: 1.5px solid ${borderCol}; display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.20);">
        <div style="flex: 1 1 360px; min-width: 0;">
          <div style="font-weight: 800; font-size: 13px; color: ${borderCol}; letter-spacing: 0.2px;">
            ${badgeText}${a.title ? ` — ${escapeHtml(a.title)}` : ''}
          </div>
          ${a.message ? `<div class="u-text-sm-main-mt3">${escapeHtml(a.message)}</div>` : ''}
        </div>
        <div class="u-flex-center-wrap">
          ${safeUrl ? `<a href="${escapeHtml(safeUrl)}" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn" style="text-decoration: none; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 6px 12px; font-size: 12px;">Details ↗</a>` : ''}
          <button type="button" class="hud-toggle-btn" onclick="window.dismissAdvisoryBanner('${escapeJsAttr(id)}')" style="color: var(--text-muted); font-weight: 600; padding: 6px 10px; font-size: 12px;">✕ Dismiss</button>
        </div>
      </div>
    `;
  }).join('');
  if (container.innerHTML !== nextHtml) container.innerHTML = nextHtml;
}
window.renderUserAdvisoriesBanner = renderUserAdvisoriesBanner;

export async function dismissAutopilotAdvisoryBanner() {
  if (state.status?.autopilot_advisory) {
    state.status.autopilot_advisory.active = false;
  }
  renderDriftBanner();
  try {
    await callRpc('setAutopilot', { dismiss_advisory: true });
  } catch (_) {}
}
window.dismissAutopilotAdvisoryBanner = dismissAutopilotAdvisoryBanner;

export function renderDriftBanner() {
  const container = document.getElementById('drift-banner-container');
  if (!container) return;

  const adv = state.status?.autopilot_advisory;
  let advHtml = '';
  if (adv && adv.active) {
    const isRecovered = adv.state === 'recovered' || adv.code === 'HEALED' || adv.code === 'CONF_RESTORED' || adv.code === 'WAN_OUTAGE';
    const isPoolRefresh = !isRecovered && (adv.code === 'POOL_REFRESH' || /^Same-city pool refreshed/i.test(String(adv.reason || '')));
    const isRerouted = !isRecovered && !isPoolRefresh && (adv.state === 'rerouted' || ['STANDBY_SWAP', 'FAILOVER_GATE', 'STEALTH_FALLBACK', 'OVPN_FAILOVER', 'OVPN_RESTARTED'].includes(adv.code));
    const advBorder = isRecovered ? 'var(--status-emerald)' : (isPoolRefresh ? 'var(--accent-cyan)' : (isRerouted ? 'var(--status-amber)' : 'var(--status-coral)'));
    const advBg = isRecovered ? 'rgba(16, 185, 129, 0.14)' : (isPoolRefresh ? 'rgba(0, 180, 216, 0.14)' : (isRerouted ? 'rgba(245, 158, 11, 0.14)' : 'rgba(239, 68, 68, 0.14)'));
    const countTag = (!isRecovered && !isPoolRefresh && !isRerouted && Number(adv.count || 1) > 1) ? ` • Retry #${Number(adv.count)}` : '';
    const advTitle = isRecovered
      ? `✅ AUTOPILOT CONNECTION RESTORED — ${escapeHtml(adv.target || 'Tunnel Active')}`
      : (isPoolRefresh
        ? `🔄 AUTOPILOT POOL REFRESH — ${escapeHtml(adv.target || 'Fresh IP Active')}`
        : (isRerouted
          ? `🔄 AUTOPILOT TUNNEL REROUTED (${adv.code === 'STEALTH_FALLBACK' ? 'SWITCHED TO OPENVPN® STEALTH TCP :443' : ((adv.code === 'OVPN_RESTARTED' || adv.code === 'OVPN_FAILOVER') ? 'TUNNEL FOR OPENVPN® HEALED / FAILOVER PROFILE ACTIVE' : 'STANDBY / BACKUP GATEWAY ACTIVE')}) — ${escapeHtml(adv.target || 'Tunnel Online')}`
          : `🚨 AUTOPILOT FAILOVER ALERT (CONTINUOUS RETRY ACTIVE) — ${escapeHtml(adv.target || 'Unreachable')}${escapeHtml(countTag)}`));
    advHtml = `
      <div id="autopilot-advisory-banner" class="global-banner-wrap" style="padding: 12px 18px; border-radius: var(--radius-md); background: ${advBg}; border: 1.5px solid ${advBorder}; display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.22);">
        <div style="flex: 1 1 360px; min-width: 0;">
          <div style="font-weight: 800; font-size: 13px; color: ${advBorder}; letter-spacing: 0.3px;">${advTitle}</div>
          <div class="u-text-sm-main-mt3">${escapeHtml(adv.reason || '')}</div>
        </div>
        <div class="u-flex-center-wrap">
          <button type="button" class="hud-toggle-btn" onclick="window.openAutopilotLog()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 6px 12px; font-size: 12px;">
            📋 Flight Recorder Log
          </button>
          <button type="button" class="hud-toggle-btn" onclick="window.dismissAutopilotAdvisoryBanner()" style="color: var(--text-muted); font-weight: 600; padding: 6px 10px; font-size: 12px;">
            ✕ Dismiss
          </button>
        </div>
      </div>
    `;
  }

  const drift = state.status?.system_drift;
  const items = Array.isArray(drift?.items) ? drift.items : [];
  if (!drift?.has_drift || items.length === 0) {
    const nextHtml = advHtml;
    if (container.innerHTML !== nextHtml) container.innerHTML = nextHtml;
    return;
  }
  const sig = items.map(i => `${i.code}:${i.title}`).join('|');
  if (state.dismissedDriftSig && state.dismissedDriftSig === sig) {
    const nextHtml = advHtml;
    if (container.innerHTML !== nextHtml) container.innerHTML = nextHtml;
    return;
  }
  const hasCrit = items.some(i => i.severity === 'CRIT');
  const borderCol = hasCrit ? 'var(--status-coral)' : 'var(--status-amber)';
  const bgCol = hasCrit ? 'rgba(239, 68, 68, 0.14)' : 'rgba(245, 158, 11, 0.14)';
  const repairing = !!state.repairingDrift;

  const rowsHtml = items.map(it => {
    const isCrit = it.severity === 'CRIT';
    const badgeCol = isCrit ? 'var(--status-coral)' : 'var(--status-amber)';
    const icon = isCrit ? '🚨' : '⚠️';
    return `
      <div style="margin-top: 6px; padding: 7px 10px; border-radius: var(--radius-sm); background: rgba(4, 9, 20, 0.45); border-left: 3px solid ${badgeCol}; font-size: 12px; line-height: 1.4;">
        <div style="font-weight: 800; color: ${badgeCol};">${icon} ${escapeHtml(it.title || 'Protection Setting Changed')}</div>
        <div style="color: var(--text-main); margin-top: 2px;">${escapeHtml(it.detail || '')}</div>
      </div>
    `;
  }).join('');

  const nextHtml = advHtml + `
    <div id="system-drift-alert-banner" class="global-banner-wrap" style="padding: 14px 18px; border-radius: var(--radius-md); background: ${bgCol}; border: 1.5px solid ${borderCol}; display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; flex-wrap: wrap; box-shadow: 0 4px 16px rgba(0, 0, 0, 0.25);">
      <div style="flex: 1 1 380px; min-width: 0;">
        <div style="font-weight: 800; font-size: 13.5px; color: ${borderCol}; letter-spacing: 0.3px;">
          ⚠️ VPN PROTECTION SETTINGS CHANGED OUTSIDE WGOPILOT™ (${items.length} ${items.length === 1 ? 'Issue' : 'Issues'} Found)
        </div>
        <div class="u-text-sm-main-mt3">
          One or more router settings were changed outside of WGOPilot™ (or reset by the router). This may leave your VPN connection, Kill Switch, or Split-Tunneling unprotected:
        </div>
        ${rowsHtml}
      </div>
      <div style="display: flex; gap: 8px; flex-wrap: wrap; align-items: center; align-self: center;">
        <button id="btn-repair-system-drift" type="button" class="hud-toggle-btn" onclick="window.repairSystemDriftNow()" ${repairing ? 'disabled=""' : ''} style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); border: none; font-weight: 800; padding: 8px 16px; font-size: 12.5px;">
          ${repairing ? '⏳ Working...' : '🛠️ Fix &amp; Restore My Protections'}
        </button>
        <button id="btn-adopt-system-drift" type="button" class="hud-toggle-btn" onclick="window.adoptSystemDriftNow()" ${repairing ? 'disabled=""' : ''} title="Keep your external router change and update WGOPilot settings to match" style="font-weight: 700; padding: 8px 14px; font-size: 12px;">
          ✅ Keep My Router Change
        </button>
        <button type="button" class="hud-toggle-btn" onclick="window.dismissDriftBanner()" ${repairing ? 'disabled=""' : ''} style="color: var(--text-muted); font-weight: 600; padding: 8px 12px; font-size: 12px;">
          ✕ Dismiss
        </button>
      </div>
    </div>
  `;
  if (container.innerHTML !== nextHtml) {
    container.innerHTML = nextHtml;
  }
}
window.renderDriftBanner = renderDriftBanner;

export async function repairSystemDriftNow() {
  if (state.repairingDrift) return;
  state.repairingDrift = true;
  renderDriftBanner();
  showFlightProgressModal('Restoring VPN Protections...', 'Repairing router firewall, Kill Switch, IPv6, and split-tunnel rules — please wait...', 0);
  try {
    const res = await callRpc('repairSystemDrift');
    state.repairingDrift = false;
    state.dismissedDriftSig = '';
    if (res && res.status === 'ok') {
      state.status.system_drift = { status: 'ok', has_drift: false, items: [] };
      showToast(res.message || '✅ System protections restored and synchronized!', 'success');
    } else {
      showToast(res?.message || 'Could not auto-repair all drift items.', 'error');
    }
    await refreshTelemetry({ force: true });
    if (state.currentRoute && state.currentRoute !== 'cockpit') {
      await fetchRouteData(state.currentRoute, { silent: true });
    }
    renderApp();
    hideFlightProgressModal();
  } catch (e) {
    state.repairingDrift = false;
    renderDriftBanner();
    hideFlightProgressModal();
    showToast('Failed to repair system drift: ' + e.message, 'error');
  }
}
window.repairSystemDriftNow = repairSystemDriftNow;

export async function adoptSystemDriftNow() {
  if (state.repairingDrift) return;
  state.repairingDrift = true;
  renderDriftBanner();
  showFlightProgressModal('Syncing WGOPilot to Router Changes...', 'Updating WGOPilot preferences to match your router settings — please wait...', 0);
  try {
    const res = await callRpc('adoptSystemDrift');
    state.repairingDrift = false;
    state.dismissedDriftSig = '';
    if (res && res.status === 'ok') {
      state.status.system_drift = { status: 'ok', has_drift: false, items: [] };
      showToast(res.message || '✅ Kept your router changes and synced WGOPilot settings!', 'success');
    } else {
      showToast(res?.message || 'Could not sync all router changes.', 'error');
    }
    await refreshTelemetry({ force: true });
    if (state.currentRoute && state.currentRoute !== 'cockpit') {
      await fetchRouteData(state.currentRoute, { silent: true });
    }
    renderApp();
    hideFlightProgressModal();
  } catch (e) {
    state.repairingDrift = false;
    renderDriftBanner();
    hideFlightProgressModal();
    showToast('Failed to sync router changes: ' + e.message, 'error');
  }
}
window.adoptSystemDriftNow = adoptSystemDriftNow;

export function dismissDriftBanner() {
  const items = Array.isArray(state.status?.system_drift?.items) ? state.status.system_drift.items : [];
  state.dismissedDriftSig = items.map(i => `${i.code}:${i.title}`).join('|');
  renderDriftBanner();
}
window.dismissDriftBanner = dismissDriftBanner;

export function renderBusyBanner() {
  const container = document.getElementById('busy-banner-container');
  if (!container) return;
  if (state.busyMessage) {
    container.innerHTML = `
      <div class="busy-banner global-banner-wrap">
        <span>⏳</span>
        <span>${escapeHtml(state.busyMessage)}</span>
      </div>
    `;
  } else {
    container.innerHTML = '';
  }
}

// Render Content Area Views
// ---------------------------------------------------------------------------
// Settings editor (same validated backend as `wgopilot --set KEY VALUE`)
// ---------------------------------------------------------------------------
const SETTING_LABELS = Object.freeze({
  PROVIDER: 'Preferred Provider',
  SERVER_GROUP: 'Server Specialty Group',
  GATE_SELECT: 'Gate Select Mode',
  KILL_SWITCH: 'Kill Switch',
  AUTO_CONNECT: 'Auto-Connect',
  CLOCK_SYNC_MODE: 'Clock Sync Mode',
  CLOCK_SYNC: 'Clock Sync',
  REMOTE_CATALOG_SYNC: 'Remote Catalog Sync',
  MTU: 'MTU Size',
  KEEPALIVE: 'Persistent Keepalive',
  DNS: 'DNS Servers',
  IPV6_MODE: 'IPv6 Mode',
  PACKET_STEERING: 'Packet Steering',
  FLOW_OFFLOADING: 'Flow Offloading',
  DNS_HIJACK: 'DNS Port 53 Hijack',
  BLOCK_DOT_DOH: 'DoT/DoH Blocking',
  BLOCK_QUIC: 'QUIC Blocking',
  MTU_FIX: 'TCP MSS Clamping (MTU Fix)',
  DOH_BOOTSTRAP: 'DoH Bootstrap',
  IDLE_LOCK_MINUTES: 'Session Idle Lock',
  TIME_FORMAT: 'Time Format',
  SITE_LABEL: 'Router Site Label',
  STEALTH_MODE: 'Stealth Mode',
  DISCREET_MODE: 'Discreet Mode',
  LOAD_THRESHOLD: 'Server Load Threshold',
  MAX_RAM_PCT: 'Max RAM Alert Threshold',
  REPORT_CLEANUP_DAYS: 'Report Cleanup Retention',
  INTERFACE: 'Tunnel Interface',
  WAN_GW: 'WAN Gateway Override',
  LED_DEVICE: 'Status LED Device',
  LED_MODE: 'Status LED Mode',
  ROTATE_SCHEDULE: 'Server Rotation Schedule',
  KEY_ROTATE_SCHEDULE: 'Key Rotation Schedule',
  WG_ENDPOINT_PORT: 'WireGuard® Endpoint Port',
  WG_LISTEN_PORT: 'WireGuard® Listen Port',
  WG_FWMARK: 'Firewall Mark (fwmark)',
  ALLOWED_IPS_OVERRIDE: 'AllowedIPs Override',
  ROUTE_ALLOWED_IPS: 'Route AllowedIPs',
  WG_METRIC: 'Tunnel Route Metric',
  WG_NOHOSTROUTE: 'Disable Host Route',
  TTL_SPOOF: 'TTL Adjustment',
  EXTERNAL_TRANSPORT_IFACE: 'External Transport Interface',
  HANDSHAKE_TIMEOUT: 'Handshake Timeout',
  ENDPOINT_WATCHDOG: 'Endpoint DNS Autopilot',
  STREAM_GUARD_KBPS: 'Stream Guard Threshold',
  SYSLOG_MIRROR: 'Syslog Mirroring',
  HOOK_POST_UP: 'Post-Up Hook',
  HOOK_POST_DOWN: 'Post-Down Hook',
  HOOK_PORT_CHANGE: 'Port-Change Hook',
  FLIGHT_PRESET: 'Connection Preset',
  NOTIFY_HEARTBEAT: 'Heartbeat Notification',
  NOTIFY_PEER_CONNECT: 'Peer Connect Notification',
  DEVICE_BEDTIME_SCHEDULE: 'Device Bedtime Schedule',
  DEVICE_BEDTIME_IPS: 'Device Bedtime Devices',
  TOD_ROTATION_SCHEDULE: 'Time-of-Day Rotation Schedule',
  DATA_CAP_GB: 'Monthly Data Cap',
  BILLING_RESET_DAY: 'Billing Reset Day',
  METERED_WAN_SAVER: 'Metered WAN Saver',
  DATA_CAP_WARN_PCT: 'Data Cap Warning Threshold',
  AUTO_UPDATE_MODE: 'Auto-Update Mode',
  ADVISORIES_ENABLED: 'Static Advisories',
  LOG_RETENTION: 'Log Retention',
  MAX_RTT_MS: 'Max Ping Latency Threshold',
  MAX_LOSS_PCT: 'Max Packet Loss Threshold',
  DNS_SHIELD_MODE: 'DNS Shield Mode',
  AWG_PRESET: 'Obfuscation Preset',
  FLIGHT_SCHEDULE_MODE: 'Schedule Mode',
  DDNS_TOKEN: 'DDNS Token',
  WG_PRESHARED_KEY: 'WireGuard® Preshared Key',
  TAILSCALE_AUTH_KEY: 'Tailscale Auth Key',
  NOTIFY_DISCORD_WEBHOOK: 'Discord Webhook',
  PEER_NOTIFY_DISCORD_WEBHOOK: 'Peer Alert Discord Webhook',
  NOTIFY_TELEGRAM_BOT_TOKEN: 'Telegram Bot Token',
  PEER_NOTIFY_TELEGRAM_BOT_TOKEN: 'Peer Alert Telegram Bot Token',
  RESET_ADVANCED: 'Advanced Settings Reset'
});

function formatSettingLabel(key) {
  const k = String(key || '').toUpperCase();
  if (Object.prototype.hasOwnProperty.call(SETTING_LABELS, k)) {
    return SETTING_LABELS[k];
  }
  return k
    .replace(/_/g, ' ')
    .toLowerCase()
    .replace(/\b\w/g, c => c.toUpperCase()) || 'setting';
}

export async function applySetting(key, value, opts = {}) {
  const batchMode = Boolean(opts?.batchMode || opts?.batchSilent);
  const prevConnectedEarly = Boolean(state.status?.connected);
  const prevProvEarly = String(state.settings?.provider || state.status?.provider || '').toLowerCase();
  const batchFail = (msg, extra = {}) => (
    batchMode
      ? { ok: false, key, value: String(value ?? ''), prevConnected: prevConnectedEarly, prevProv: prevProvEarly, message: msg || 'Could not save setting.', syncing: false, ...extra }
      : false
  );
  if (key === 'PERSISTENT_KEEPALIVE') {
    key = 'KEEPALIVE';
  }
  state._settingBusy = state._settingBusy || {};
  if (state._settingBusy[key]) return batchFail(`${formatSettingLabel(key)} is already updating.`, { busy: true });
  state._settingBusy[key] = true;
  try {
    const inputEl = getActiveEl(`set-${key}`) || (key === 'DNS' ? getActiveEl('set-DNS_CUSTOM') : null);
  const v = validateSettingValue(key, value, inputEl);
  if (!v.ok) {
    return batchFail(v.error || `Invalid value for ${formatSettingLabel(key)}.`);
  }
  const cleanValue = v.value !== undefined ? String(v.value) : String(value);

  const LOW_LEVEL_ROUTING_KEYS = ['WAN_GW', 'INTERFACE', 'WG_FWMARK', 'ALLOWED_IPS_OVERRIDE', 'ROUTE_ALLOWED_IPS', 'HOOK_POST_UP', 'HOOK_POST_DOWN'];
  const AWAY_MODE_SETTINGS_KEYS = [
    'PROVIDER', 'MTU', 'DNS', 'IPV6_MODE', 'INTERFACE', 'WAN_GW',
    'WG_ENDPOINT_PORT', 'WG_LISTEN_PORT', 'WG_FWMARK', 'ALLOWED_IPS_OVERRIDE',
    'ROUTE_ALLOWED_IPS', 'WG_METRIC', 'WG_NOHOSTROUTE', 'DNS_HIJACK',
    'BLOCK_DOT_DOH', 'BLOCK_QUIC', 'MTU_FIX', 'FLOW_OFFLOADING',
    'HOOK_POST_UP', 'HOOK_POST_DOWN'
  ];

  if (isAwayModeActive() && AWAY_MODE_SETTINGS_KEYS.includes(key)) {
    const awayOk = await confirmAwayModeChange(
      `Update Router Setting: ${key} = ${cleanValue || 'default'}`,
      `Changing ${key} while Away Mode is active will reconfigure tunnel, routing, or firewall rules on the router.`
    );
    if (!awayOk) return batchFail('Change cancelled.', { value: cleanValue, cancelled: true });
  } else if (LOW_LEVEL_ROUTING_KEYS.includes(key)) {
    const routeOk = await showCockpitConfirm(
      `Apply low-level routing/interface override for ${key} (${cleanValue || 'default'})?\n\nIncorrect gateway, interface, or AllowedIPs values can disrupt VPN or WAN routing until reverted.`,
      { title: `⚙️ Confirm Routing Override (${key})`, confirmText: 'Apply Change', danger: true }
    );
    if (!routeOk) return batchFail('Change cancelled.', { value: cleanValue, cancelled: true });
  }

  if (key === 'RESET_ADVANCED') {
    const resetOk = await showCockpitConfirm(
      'Reset all Advanced VPN & Kernel Avionics overrides (custom ports, fwmark, metric, PSK, Port 53 Hijack, DoT/DoH/QUIC Shield, TTL Spoofing, and hooks) back to safe defaults?',
      { title: '↩️ Reset Advanced Settings to Defaults?', confirmText: 'Reset to Defaults', danger: true }
    );
    if (!resetOk) return batchFail('Change cancelled.', { value: cleanValue, cancelled: true });
  }

  // Snapshot previous value for popup undo stack if popup is open
  let prevVal = null;
  const S = (state.settings && state.settings.status === 'ok') ? state.settings : null;
  if (S && state.cardPopup?.active) {
    const A = S.advanced || {};
    const prevMap = {
      PROVIDER: (S.provider || 'nordvpn').toLowerCase(),
      KILL_SWITCH: S.kill_switch ? 'on' : 'off',
      AUTO_CONNECT: (S.auto_connect !== false && S.auto_connect !== '0') ? '1' : '0',
      CLOCK_SYNC_MODE: S.clock_sync_mode || state.status?.clock_sync_mode || 'auto_https',
      REMOTE_CATALOG_SYNC: S.remote_catalog_sync || state.status?.remote_catalog_sync || 'manual',
      ADVISORIES_ENABLED: (S.advisories_enabled === false || state.status?.advisories_enabled === false) ? '0' : '1',
      SERVER_GROUP: S.server_group || 'standard',
      LOAD_THRESHOLD: String(S.load_threshold ?? COCKPIT_DEFAULTS.LOAD_THRESHOLD),
      MTU: String(S.mtu ?? COCKPIT_DEFAULTS.MTU),
      KEEPALIVE: String(S.keepalive ?? COCKPIT_DEFAULTS.KEEPALIVE),
      DNS: S.dns?.mode === 'custom' ? `custom:${S.dns?.effective || ''}` : (S.dns?.mode || 'provider'),
      IPV6_MODE: S.ipv6_mode || 'block',
      SITE_LABEL: S.site_label || '',
      TIME_FORMAT: (S.time_format || S.TIME_FORMAT || state.status?.time_format || '24h').toLowerCase(),
      MAX_RAM_PCT: String(S.max_ram_pct ?? state.status?.max_ram_pct ?? COCKPIT_DEFAULTS.MAX_RAM_PCT),
      REPORT_CLEANUP_DAYS: String(S.report_cleanup_days || state.debugRecorder?.data?.report_cleanup_days || '7d'),
      IDLE_LOCK_MINUTES: String(S.idle_lock_minutes ?? state.status?.idle_lock_minutes ?? COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES),
      INTERFACE: S.interface || '',
      WAN_GW: S.wan_gw || '',
      LED_DEVICE: S.led?.device || '',
      LED_MODE: S.led?.mode || 'pulse',
      ROTATE_SCHEDULE: A.rotate_schedule || 'off',
      KEY_ROTATE_SCHEDULE: A.key_rotate_schedule || 'off',
      WG_ENDPOINT_PORT: A.wg_endpoint_port || '',
      WG_LISTEN_PORT: A.wg_listen_port || '',
      WG_FWMARK: A.wg_fwmark || '',
      ALLOWED_IPS_OVERRIDE: A.allowed_ips_override || '',
      ROUTE_ALLOWED_IPS: A.route_allowed_ips === false ? '0' : '1',
      WG_METRIC: A.wg_metric || '',
      WG_NOHOSTROUTE: A.wg_nohostroute ? '1' : '0',
      DNS_HIJACK: A.dns_hijack ? '1' : '0',
      BLOCK_DOT_DOH: A.block_dot_doh ? '1' : '0',
      BLOCK_QUIC: A.block_quic ? '1' : '0',
      MTU_FIX: A.mtu_fix === false ? '0' : '1',
      TTL_SPOOF: String(A.ttl_spoof ?? 0),
      DOH_BOOTSTRAP: (A.doh_bootstrap || S.doh_bootstrap || state.status?.doh_bootstrap) ? '1' : '0',
      EXTERNAL_TRANSPORT_IFACE: A.external_transport_iface || S.external_transport_iface || '',
      HANDSHAKE_TIMEOUT: String(A.handshake_timeout ?? COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT),
      ENDPOINT_WATCHDOG: A.endpoint_watchdog === false ? '0' : '1',
      STREAM_GUARD_KBPS: String(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS),
      FLOW_OFFLOADING: String(A.flow_offloading ?? 0),
      PACKET_STEERING: A.packet_steering ? '1' : '0',
      SYSLOG_MIRROR: A.syslog_mirror === false ? '0' : '1',
      HOOK_POST_UP: A.hook_post_up || '',
      HOOK_POST_DOWN: A.hook_post_down || '',
      HOOK_PORT_CHANGE: A.hook_port_change || '',
      FLIGHT_PRESET: S.flight_preset || state.status?.flight_preset || 'standard',
      NOTIFY_HEARTBEAT: S.notify_heartbeat || A.notify_heartbeat || 'off',
      DEVICE_BEDTIME_SCHEDULE: S.device_bedtime_schedule || A.device_bedtime_schedule || 'off',
      DEVICE_BEDTIME_IPS: S.device_bedtime_ips || A.device_bedtime_ips || '',
      TOD_ROTATION_SCHEDULE: S.tod_rotation_schedule || A.tod_rotation_schedule || 'off',
      DATA_CAP_GB: String(S.data_cap_gb ?? A.data_cap_gb ?? 0),
      BILLING_RESET_DAY: String(S.billing_reset_day ?? A.billing_reset_day ?? 1),
      METERED_WAN_SAVER: (S.metered_wan_saver || A.metered_wan_saver) ? '1' : '0',
      DATA_CAP_WARN_PCT: String(S.data_cap_warn_pct ?? A.data_cap_warn_pct ?? 80),
      STEALTH_MODE: (S.stealth_mode || state.status?.stealth_mode) ? '1' : '0',
      DISCREET_MODE: (S.discreet_mode || state.status?.discreet_mode) ? '1' : '0'
    };
    if (Object.prototype.hasOwnProperty.call(prevMap, key)) {
      prevVal = prevMap[key];
    }
  }

  if (key === 'PROVIDER') {
    const curProv = String(state.settings?.provider || state.status?.provider || 'nordvpn').toLowerCase();
    const revertProvSelect = () => {
      if (inputEl) {
        inputEl.value = curProv;
        syncDependentProviderControls(inputEl.closest('#card-popup-modal') || inputEl.closest('#content-area') || document);
      }
    };
    if (cleanValue !== curProv) {
      if (!batchMode && inputEl) inputEl.value = curProv;
      if (cleanValue === 'custom') {
        const [cfgRes, ovpnRes] = await Promise.all([
          callRpc('getConfigs').catch(() => null),
          callRpc('getOvpnStatus').catch(() => null)
        ]);
        const wgCount = Array.isArray(cfgRes?.configs) ? cfgRes.configs.length : 0;
        const ovpnCount = Array.isArray(ovpnRes?.profiles) ? ovpnRes.profiles.length : 0;
        if (wgCount === 0 && ovpnCount === 0) {
          revertProvSelect();
          const goImport = await showCockpitConfirm(
            'No personal .conf or .ovpn profile is stored on the router yet.\n\nBefore switching to Static Config Mode, please import and validate at least one .conf or .ovpn profile on the Tunnel Configs screen so your active VPN connection is never stranded.',
            { title: '📁 Import a Profile Before Switching to Static Config Mode', confirmText: 'Go to Tunnel Configs', cancelText: 'Keep ' + curProv.toUpperCase() }
          );
          if (goImport) {
            navigateTo('configs');
          }
          return batchFail('No .conf or .ovpn profile imported yet.', { value: cleanValue });
        }
      } else {
        const vStatus = await callRpc('getVaultStatus').catch(() => state.vaultStatus);
        if (vStatus) state.vaultStatus = vStatus;
        const pInfo = (vStatus?.providers || []).find(p => String(p.id || '').toLowerCase() === cleanValue);
        if (pInfo && !pInfo.has_key) {
          const pLabel = pInfo.label || cleanValue.toUpperCase();
          const canToken = !!pInfo.supports_tokens;
          const tokMeta = getProviderTokenPromptMeta(cleanValue);
          const promptRes = await showCockpitPrompt(
            canToken
              ? `No WireGuard® Private Key is stored in the Hardware Vault for ${pLabel} yet.\n\nEnter your 44-character Curve25519 Private Key (or your ${pLabel} ${tokMeta.fullLabel} to auto-fetch a key) before switching providers:`
              : `No WireGuard® Private Key is stored in the Hardware Vault for ${pLabel} yet.\n\nEnter your 44-character Curve25519 Private Key for ${pLabel} to validate and encrypt in the Hardware Vault before switching providers:`,
            '',
            {
              title: `🔐 Required Before Switching: ${pLabel} Key${canToken ? ` / ${tokMeta.shortLabel}` : ''}`,
              placeholder: canToken ? tokMeta.switchPlaceholder : '44-character Base64 PrivateKey (ends with =)',
              okText: 'Verify & Switch Provider',
              secret: true,
              returnObject: true
            }
          );
          if (!promptRes || promptRes.value === null) {
            revertProvSelect();
            if (!batchMode) showToast(`⏩ Provider switch cancelled — remaining on ${curProv.toUpperCase()}.`, 'info');
            return batchFail(`Provider switch cancelled — remaining on ${curProv.toUpperCase()}.`, { value: cleanValue, cancelled: true });
          }
          const rawSecret = stripInvisibleChars(promptRes.value);
          const isWgKey = /^[A-Za-z0-9+/]{42,43}=$/.test(rawSecret);
          const vCheck = isWgKey
            ? validateFieldValue('wg_key', rawSecret, { required: true, label: `${pLabel} Private Key` })
            : (canToken
              ? validateProviderTokenInput(cleanValue, rawSecret, `${pLabel} ${tokMeta.shortLabel}`)
              : validateFieldValue('wg_key', rawSecret, { required: true, label: `${pLabel} Credential` }));
          if (!vCheck.ok) {
            revertProvSelect();
            if (!batchMode) showToast('⚠️ ' + vCheck.error + ` — remaining on ${curProv.toUpperCase()}.`, 'error');
            return batchFail(vCheck.error + ` — remaining on ${curProv.toUpperCase()}.`, { value: cleanValue });
          }
          if (!batchMode) {
            showFlightProgressModal(`Verifying ${pLabel} Credential...`, 'Validating and encrypting credential in AES-256 Hardware Vault — please wait...', 0);
          }
          const vAct = await callRpc('vaultAction', {
            provider: cleanValue,
            action: isWgKey ? 'replace_key' : 'replace_token',
            secret: vCheck.value,
            value: vCheck.value,
            sync_configs: '1'
          }).catch(e => ({ status: 'error', message: e.message }));
          if (!batchMode) hideFlightProgressModal();
          if (!vAct || vAct.status !== 'ok') {
            revertProvSelect();
            const errMsg = vAct?.message || `Credential verification failed — remaining on ${curProv.toUpperCase()}.`;
            if (!batchMode) showToast('⚠️ ' + errMsg, 'error');
            return batchFail(errMsg, { value: cleanValue });
          }
          if (!isWgKey) {
            const vAfter = await callRpc('getVaultStatus').catch(() => null);
            if (vAfter) state.vaultStatus = vAfter;
            const pAfter = (vAfter?.providers || []).find(p => String(p.id || '').toLowerCase() === cleanValue);
            if (pAfter && !pAfter.has_key) {
              revertProvSelect();
              const warnMsg = `${tokMeta.shortLabel} saved, but a 44-character WireGuard Private Key is still required before switching to ${pLabel}.`;
              if (!batchMode) showToast(`⚠️ ${warnMsg}`, 'warning');
              return batchFail(warnMsg, { value: cleanValue });
            }
          }
        }
      }
    }
  }

  let ok = false;
  let syncing = false;
  let wasBusy = false;
  let savedToastMsg = '';
  let errToastMsg = '';
  const prevConnected = Boolean(state.status?.connected);
  const prevProv = String(state.settings?.provider || state.status?.provider || '').toLowerCase();
  if (!batchMode) {
    if (key === 'PROVIDER') {
      const provLabel = getProviderMeta(cleanValue)?.name || (cleanValue === 'custom' ? 'Static Config Mode' : cleanValue.toUpperCase());
      showFlightProgressModal(
        'Saving Preferred Provider...',
        prevConnected
          ? `Saving ${provLabel} as your preferred provider & loading its destination catalog (your live tunnel stays active)...`
          : `Setting provider to ${provLabel} & preparing its destination catalog...`,
        160
      );
    } else {
      const settingLabel = formatSettingLabel(key);
      showFlightProgressModal(
        'Applying Configuration Changes...',
        `Updating ${settingLabel} on router & verifying live state — please wait...`,
        160
      );
    }
  }
  try {
    const res = await callRpc('setSetting', { key, value: cleanValue });
    if (res && res.status === 'ok') {
      ok = true;
      syncing = Boolean(res.syncing);
      if (state.cardPopup?.active && prevVal !== null && String(prevVal) !== cleanValue) {
        recordPopupUndo(`Revert ${key}`, () => callRpc('setSetting', { key, value: String(prevVal) }));
      }
      savedToastMsg = res.message || 'Setting saved.';
      if (key === 'PROVIDER') {
        state.status = state.status || {};
        state.status.provider = cleanValue;
        if (!prevConnected) state.status.active_provider = cleanValue;
        state.status.provider_configured = true;
        const _sgNow = String(state.status.server_group || state.settings?.server_group || 'standard').toLowerCase();
        state.status.supports_pools = !['custom', 'manual', 'static'].includes(cleanValue) && _sgNow === 'standard' && providerSupportsPools(cleanValue);
        state.settings = state.settings || {};
        state.settings.provider = cleanValue;
        state.settings.supports_pools = state.status.supports_pools;
        clearDestinationCache();
      }
      if (key === 'KILL_SWITCH') {
        const isStrict = (cleanValue === '1' || cleanValue === 'on' || cleanValue === 'true' || cleanValue === 'strict');
        state.status.kill_switch = isStrict;
        state.status.kill_switch_configured = isStrict;
        if (state.settings) state.settings.kill_switch = isStrict;
      }
      if (key === 'AUTO_CONNECT') {
        const isAuto = (cleanValue === '1' || cleanValue === 'on' || cleanValue === 'true');
        state.status.auto_connect = isAuto;
        if (state.settings) state.settings.auto_connect = isAuto;
      }
      if (key === 'CLOCK_SYNC_MODE') {
        state.status.clock_sync_mode = cleanValue;
        if (state.settings) state.settings.clock_sync_mode = cleanValue;
      }
      if (key === 'REMOTE_CATALOG_SYNC') {
        state.status.remote_catalog_sync = cleanValue;
        if (state.settings) state.settings.remote_catalog_sync = cleanValue;
      }
      if (key === 'ADVISORIES_ENABLED') {
        const isAdvOn = (cleanValue === '1' || cleanValue === 'on' || cleanValue === 'true');
        state.status.advisories_enabled = isAdvOn;
        if (!isAdvOn) state.status.active_advisories = [];
        if (state.settings) state.settings.advisories_enabled = isAdvOn;
        if (state.updateInfo) state.updateInfo.advisories_enabled = isAdvOn;
        renderUserAdvisoriesBanner();
      }
      if (key === 'FLIGHT_PRESET') {
        state.settings = state.settings || {};
        state.settings.flight_preset = cleanValue;
        if (state.status) state.status.flight_preset = cleanValue;
      }
      if (key === 'NOTIFY_HEARTBEAT') {
        state.settings = state.settings || {};
        state.settings.notify_heartbeat = cleanValue;
        if (state.notifications?.config) {
          state.notifications.config.notify_heartbeat = cleanValue;
        }
      }
      if (key === 'DEVICE_BEDTIME_SCHEDULE') {
        state.settings = state.settings || {};
        state.settings.device_bedtime_schedule = cleanValue;
      }
      if (key === 'DEVICE_BEDTIME_IPS') {
        state.settings = state.settings || {};
        state.settings.device_bedtime_ips = cleanValue;
      }
      if (key === 'TOD_ROTATION_SCHEDULE') {
        state.settings = state.settings || {};
        state.settings.tod_rotation_schedule = cleanValue;
        if (state.maintenance?.autopilot) {
          state.maintenance.autopilot.tod_rotation_schedule = cleanValue;
        }
      }
      if (key === 'TIME_FORMAT') {
        state.settings = state.settings || {};
        state.settings.time_format = cleanValue;
        state.settings.TIME_FORMAT = cleanValue;
        if (state.status) state.status.time_format = cleanValue;
      }
      if (key === 'DNS' && state.dnsRace?.data) {
        const d = state.dnsRace.data;
        const effDns = cleanValue === 'cloudflare'
          ? COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY
          : cleanValue === 'quad9'
            ? COCKPIT_DEFAULTS.DNS_QUAD9_PRIMARY
            : cleanValue.startsWith('custom:')
              ? cleanValue.slice(7).trim()
              : (res.effective_dns || res.value || 'Provider Default');
        d.effective_dns = effDns;
        if (Array.isArray(d.resolvers)) {
          const effPrimary = String(effDns).split(/[,\s]+/)[0].trim();
          d.resolvers.forEach(r => {
            r.active = Boolean(
              (r.apply_value && String(r.apply_value) === cleanValue) ||
              (cleanValue === 'provider' && r.apply_value === 'provider') ||
              (effPrimary && r.ip && String(r.ip) === effPrimary)
            );
          });
        }
      }
      if (key === 'MTU' && state.mtuProbe && state.mtuProbe.data) {
        const d = state.mtuProbe.data;
        const isOvpnNow = Boolean(state.status?.ovpn_active || state.ovpn?.active);
        const protoWord = isOvpnNow ? 'OpenVPN' : 'WireGuard';
        const newMtu = Number(cleanValue) || Number(d.current_wg_mtu) || COCKPIT_DEFAULTS.MTU;
        const recMtu = Number(d.recommended_wg_mtu) || COCKPIT_DEFAULTS.MTU;
        const wanMtu = Number(d.wan_path_mtu) || COCKPIT_DEFAULTS.MTU_MAX;
        d.current_wg_mtu = newMtu;
        d.optimal = (newMtu === recMtu);
        d.tunnel_df_verified = d.optimal;
        d.message = d.optimal
          ? `Verified end-to-end across ${d.double_nat ? `Double-NAT (${d.wan_ip} ➔ ${d.wan_gw}) and ` : ''}ISP WAN: Path ceiling is ${wanMtu} bytes and your ${protoWord} MTU (${newMtu}) passes full non-fragmented packets with zero blackholing.`
          : `End-to-end WAN Path MTU is ${wanMtu} bytes. Setting ${protoWord} MTU to ${recMtu} bytes (currently ${newMtu}) eliminates packet fragmentation and PMTUD blackholes.`;
      }
    } else if (res?.status === 'busy') {
      wasBusy = true;
      errToastMsg = res?.message || BUSY_TOAST_MSG;
    } else {
      errToastMsg = res?.message || 'Could not save setting.';
    }
  } catch (e) {
    errToastMsg = `Could not save ${key}: ${e.message}`;
  }
  if (!ok) {
    if (batchMode) {
      return { ok: false, key, value: cleanValue, prevConnected, prevProv, message: errToastMsg || 'Could not save setting.', syncing: false, busy: wasBusy };
    }
    hideFlightProgressModal();
    if (!wasBusy && errToastMsg) showToast(errToastMsg, 'error');
    return false;
  }
  if (batchMode) {
    return { ok: true, key, value: cleanValue, prevConnected, prevProv, message: savedToastMsg || 'Setting saved.', syncing };
  }
  const SIMPLE_NON_ROUTING_KEYS = new Set([
    'LOAD_THRESHOLD', 'MTU', 'KEEPALIVE', 'TIME_FORMAT', 'SITE_LABEL',
    'REPORT_CLEANUP_DAYS', 'IDLE_LOCK_MINUTES', 'AUTO_CONNECT', 'CLOCK_SYNC',
    'AUTO_UPDATE_MODE', 'ADVISORIES_ENABLED', 'DATA_CAP_GB', 'BILLING_RESET_DAY', 'DATA_CAP_WARN_PCT'
  ]);
  if (SIMPLE_NON_ROUTING_KEYS.has(key)) {
    const [sRes] = await Promise.all([
      callRpc('getSettings').catch(() => null),
      refreshTelemetry({ force: true })
    ]);
    if (sRes && sRes.status === 'ok') {
      state.settings = sRes;
      reconcileServerDiscreetAndStealthState(sRes, { allowRender: false });
    }
  } else {
    await Promise.all([
      fetchRouteData('settings', { silent: true }),
      (state.currentRoute && state.currentRoute !== 'cockpit' && state.currentRoute !== 'settings')
        ? fetchRouteData(state.currentRoute, { silent: true }).catch(() => {})
        : Promise.resolve(),
      refreshTelemetry({ force: true })
    ]);
  }
  renderApp();
  hideFlightProgressModal();
  if (savedToastMsg) showToast(savedToastMsg, 'success');
  if (key === 'PROVIDER' && cleanValue === 'custom') {
    await showStaticModeModal();
  } else if (key === 'PROVIDER' && cleanValue !== 'custom' && cleanValue !== 'static' && prevConnected && prevProv !== cleanValue) {
    const provLabel = getProviderMeta(cleanValue)?.name || cleanValue.toUpperCase();
    const openDest = await showCockpitConfirm(
      `Preferred provider saved as ${provLabel}. Your current tunnel is still active so household traffic isn't interrupted — open Select Destination to pick a ${provLabel} gate now?`,
      { title: `🌐 Pick a ${provLabel} Destination?`, confirmText: '🌐 Open Destination Picker', cancelText: 'Keep Current Tunnel' }
    );
    if (openDest) {
      window.openCardPopup?.('servers-gate');
    }
  }
  return ok;
  } finally {
    state._settingBusy[key] = false;
  }
}

function renderSettingRowHtml(title, desc, control, isCust, extra = '', alignRight = false) {
  const stateCls = isCust ? 'is-custom-override' : 'is-recommended';
  const stateTag = isCust
    ? '<span class="field-state-tag badge-warn" data-state-tag="custom">Custom</span>'
    : '<span class="field-state-tag badge-pass" data-state-tag="recommended">Recommended</span>';
  const descStyle = alignRight ? 'font-size: 12px; color: var(--text-dim); margin-top: 2px;' : 'font-size: 12px; color: var(--text-dim);';
  const ctrlAttr = alignRight ? ' style="margin-left: auto; flex-shrink: 0;"' : '';
  return `
    <div class="card-row setting-row ${stateCls}" data-initial-state="${isCust ? 'custom' : 'recommended'}">
      <div style="min-width: 0; flex: 1 1 160px;">
        <strong>${title}</strong>${stateTag}
        <div style="${descStyle}">${desc}</div>${extra}
      </div>
      <div class="setting-control"${ctrlAttr}>${control}</div>
    </div>`;
}

export function settingsRowsHtml(inPopup = false, popupCardId = '', part = 'head') {
  const S = (state.settings && state.settings.status === 'ok') ? state.settings : null;
  if (!S) {
    return `<div class="card-row"><span class="card-row-label">⏳ Loading settings from the router…</span></div>`;
  }
  const auto = !!S.provider_automated;
  const dis = auto ? '' : 'disabled';
  const autoNote = auto ? '' : `<div style="font-size: 11.5px; color: var(--status-amber); margin-top: 2px;">Needs an automated provider (not Custom / .conf).</div>`;

  const fieldStateLegendHtml = renderInputBorderKeyHtml();

  const detectRowCustomState = (control) => {
    const c = String(control || '');
    if (c.includes('id="set-PROVIDER"')) return (S.provider || 'nordvpn').toLowerCase() === 'custom';
    if (c.includes('id="btn-settings-ks"') || c.includes('id="set-KILL_SWITCH"')) return !S.kill_switch;
    if (c.includes('id="set-AUTO_CONNECT"')) return S.auto_connect === false || S.auto_connect === '0';
    if (c.includes('id="set-CLOCK_SYNC_MODE"')) return (S.clock_sync_mode || state.status?.clock_sync_mode || 'auto_https') !== 'auto_https';
    if (c.includes('id="select-settings-gateselect"')) return S.gate_select !== 'pool' && S.gate_select !== 'server';
    if (c.includes('id="set-SERVER_GROUP"')) return (S.server_group || 'standard') !== 'standard';
    if (c.includes('id="set-MTU"')) return Number(S.mtu || COCKPIT_DEFAULTS.MTU) !== COCKPIT_DEFAULTS.MTU || S.advanced?.mtu_fix === false;
    if (c.includes('id="set-KEEPALIVE"')) { const ka = Number(S.keepalive ?? COCKPIT_DEFAULTS.KEEPALIVE); return ka !== COCKPIT_DEFAULTS.KEEPALIVE && ka !== 15; }
    if (c.includes('id="set-DNS_MODE"')) return (S.dns?.mode || 'provider') !== 'provider';
    if (c.includes('id="set-IPV6_MODE"')) return (S.ipv6_mode || 'block') !== 'block';
    if (c.includes('id="set-INTERFACE"')) return Boolean(S.interface && S.interface !== 'auto' && S.interface !== COCKPIT_DEFAULTS.INTERFACE);
    if (c.includes('id="set-WAN_GW"')) return Boolean(S.wan_gw && S.wan_gw !== 'auto');
    if (c.includes('id="sel-wan-uplink"')) return (S.wan_interface || state.status?.wan_interface || 'auto') !== 'auto';
    if (c.includes('toggleCaptivePortalAssistUI')) return Boolean(S.captive_portal_active || state.status?.captive_portal_active);
    if (c.includes('id="set-LED_DEVICE"')) return Boolean(S.led?.device);
    if (c.includes('id="set-DNS_SHIELD_MODE"')) return (S.dns_shield_mode || S.DNS_SHIELD_MODE || state.status?.dns_shield_mode || 'off') !== 'off';
    if (c.includes('id="set-MAX_RAM_PCT"')) return Number(S.max_ram_pct ?? state.status?.max_ram_pct ?? COCKPIT_DEFAULTS.MAX_RAM_PCT) !== COCKPIT_DEFAULTS.MAX_RAM_PCT;
    if (c.includes("openCardPopup('maint-cron')")) return Boolean((S.flight_schedule_mode || S.FLIGHT_SCHEDULE_MODE || state.status?.flight_schedule_mode || 'off') !== 'off');
    if (c.includes('id="sel-awg-preset"')) return (S.awg_preset || state.status?.awg_preset || 'off') !== 'off';
    if (c.includes('id="sel-idle-lock-minutes"')) return Number(S.idle_lock_minutes ?? state.status?.idle_lock_minutes ?? COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES) !== COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES;
    if (c.includes('id="sel-settings-button-trigger"')) return String(S.duress_button_mode || state.status?.duress_button_mode || 'off') !== 'off';
    if (c.includes('id="sel-settings-cold-boot-guard"')) return String(S.cold_boot_guard || state.status?.cold_boot_guard || 'off') !== 'off';
    if (c.includes('id="sel-settings-domestic-bypass"')) return String(S.domestic_bypass || state.status?.domestic_bypass || 'off') !== 'off';
    if (c.includes('id="sel-wan-mac-mode"')) {
      const wm = String(S.wan_mac_mode || state.status?.wan_mac_mode || 'restore');
      return wm !== 'restore' && wm !== 'default' && Boolean(wm);
    }
    if (c.includes('id="set-SITE_LABEL"')) return Boolean(S.site_label);
    if (c.includes('id="set-TIME_FORMAT"')) return String(S.time_format || S.TIME_FORMAT || state.status?.time_format || '24h').toLowerCase() !== '24h';
    return false;
  };

  const row = (title, desc, control, extra = '') =>
    renderSettingRowHtml(title, desc, control, detectRowCustomState(control), extra, false);
  const num = (key, val, min, max, d = '') => `
    <input id="set-${key}" aria-label="${key}" class="cockpit-input setting-num" type="number" inputmode="numeric" min="${min}" max="${max}" value="${escapeHtml(val)}" data-initial-val="${escapeHtml(val)}" ${d}>`;
  const txt = (key, val, ph) => `
    <input id="set-${key}" aria-label="${key}" class="cockpit-input setting-text" type="text" value="${escapeHtml(val)}" data-initial-val="${escapeHtml(val)}" placeholder="${escapeHtml(ph)}">`;
  const sel = (key, opts, cur, d = '') => `
    <select id="set-${key}" aria-label="${key}" class="cockpit-select setting-sel" data-key="${key}" data-initial-val="${escapeHtml(cur ?? '')}" ${d}>
      ${opts.map(o => `<option value="${escapeHtml(o[0])}" ${o[0] === cur ? 'selected' : ''}>${escapeHtml(o[1])}</option>`).join('')}
    </select>`;

  const customMeta = getProviderMeta('custom');
  const provOpts = [
    ...getAutomatedProviderIds().map(pid => {
      const m = getProviderMeta(pid) || {};
      return [pid, `${m.icon ? `${m.icon} ` : ''}${m.name || pid.toUpperCase()}`];
    }),
    ['custom', `${customMeta?.icon || '📁'} ${customMeta?.name || 'Static Config Mode (.conf / .ovpn)'}`]
  ];

  const _sProvLow = String(S.provider || '').toLowerCase();
  const _sGrpLow = String(S.server_group || 'standard').toLowerCase();
  const allowedGateModes = getAllowedGateModes(_sProvLow, _sGrpLow);
  const gateOpts = getGateModeOptionList(_sProvLow, _sGrpLow, 'settings');
  const gateSelectDesc = getGateSelectModeDesc(_sProvLow, _sGrpLow);

  const groups = (S.groups && S.groups.length ? S.groups : [{ key: S.server_group, label: S.server_group }]).map(g => [g.key, g.label]);

  const rawDnsMode = String(S.dns?.mode || '').toLowerCase();
  const rawDnsEff = String(S.dns?.effective || '').trim();
  const dnsMode = (rawDnsMode === 'cloudflare' || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE.replace(',', ''))
    ? 'cloudflare'
    : ((rawDnsMode === 'quad9' || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9_PRIMARY || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9 || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9.replace(',', ''))
      ? 'quad9'
      : (rawDnsMode === 'custom' ? 'custom' : 'provider'));
  const dnsControl = `
    <select id="set-DNS_MODE" aria-label="DNS Mode" class="cockpit-select" data-initial-val="${escapeHtml(dnsMode)}">
      <option value="provider" ${dnsMode === 'provider' ? 'selected' : ''}>🛡️ Provider DNS</option>
      <option value="cloudflare" ${dnsMode === 'cloudflare' ? 'selected' : ''}>Cloudflare® (${COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY})</option>
      <option value="quad9" ${dnsMode === 'quad9' ? 'selected' : ''}>Quad9® (${COCKPIT_DEFAULTS.DNS_QUAD9_PRIMARY})</option>
      <option value="custom" ${dnsMode === 'custom' ? 'selected' : ''}>Custom…</option>
    </select>
    <input id="set-DNS_CUSTOM" aria-label="Custom DNS IPv4" class="cockpit-input setting-text ${dnsMode !== 'custom' ? 'input-companion-inactive' : ''}" type="text" placeholder="e.g. ${COCKPIT_DEFAULTS.DNS_QUAD9.replace(',', '')}" value="${dnsMode === 'custom' ? escapeHtml(S.dns.effective) : ''}" data-initial-val="${dnsMode === 'custom' ? escapeHtml(S.dns.effective) : ''}">
    <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-dns-race')" style="color: var(--accent-cyan); font-size: 11.5px; padding: 5px 10px;" title="Open DNS Resolver Latency Race &amp; Custom Resolver Manager">⚡ DNS Speed Race</button>`;

  const leds = [['', '⚪ Disabled']].concat((S.led.devices || []).filter(d => d && String(d).trim() !== 'led').map(d => [d, d]));
  const effGateSel = auto ? (allowedGateModes.includes(S.gate_select) ? S.gate_select : allowedGateModes[0]) : 'custom';

  const sb = S.standby || {};
  const sbPinned = !!sb.pinned;
  const sbHost = sb.host || 'Auto-provisioning...';
  const sbIp = sb.ip ? ` (${sb.ip})` : '';
  void sbIp;

  const secHdr = (id, icon, title, subtitle) => renderRouteSectionHeader(id, icon, title, subtitle);
  const secCardWrap = (secId, cardId, icon, bannerTitle, cardTitle, subtitle, badgeHtml, bodyHtml) => {
    const isVis = inPopup ? (!popupCardId || popupCardId === cardId) : isRouteSectionVisible('settings', secId);
    const open = inPopup || getRouteActiveSection('settings') === secId || isCardOpen(cardId, true);
    return `
      <div data-route-sec="${secId}" style="display: ${isVis ? '' : 'none'};">
        ${inPopup ? '' : secHdr(secId, icon, bannerTitle, subtitle)}
        <div ${inPopup ? '' : `id="${cardId}" `}data-card-id="${cardId}" class="card" style="margin-bottom: ${inPopup ? '0' : '24px'};">
          ${inPopup ? (badgeHtml ? `
          <div class="card-header" style="flex-wrap: wrap; align-items: center; justify-content: flex-end; gap: 8px; padding: 8px 14px;" onclick="event.stopPropagation();">
            ${badgeHtml}
          </div>
          ` : '') : `
          <div class="card-header" role="button" tabindex="0" style="cursor: pointer; flex-wrap: wrap; align-items: flex-start; gap: 10px;" onclick="window.toggleCard('${escapeJsAttr(cardId)}')">
            <div style="flex: 1 1 100%; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; min-width: 0;">
              <div style="flex: 1 1 auto; min-width: 0;">
                <div class="card-title">
                  <span>${icon}</span> ${cardTitle}
                  <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('${cardId}')" title="Learn about ${escapeHtml(cardTitle)}">ℹ️ Help</button>
                  ${renderRelatedMenuBtn(cardId)}
                  ${(!/<button\b/i.test(String(badgeHtml || '')) && badgeHtml) ? `<span onclick="event.stopPropagation();" style="display: inline-flex; align-items: center; gap: 6px; flex-wrap: wrap;">${badgeHtml}</span>` : ''}
                </div>
                <div class="u-card-sub">${subtitle}</div>
              </div>
              <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('${escapeJsAttr(cardId)}')">
                ${open ? '▲ Collapse' : '▼ Expand'}
              </button>
            </div>
            ${(/<button\b/i.test(String(badgeHtml || '')) && badgeHtml) ? `
              <div class="u-flex-center-wrap" style="flex: 1 1 100%; justify-content: flex-end; margin-left: 0; gap: 8px;" onclick="event.stopPropagation();">
                ${badgeHtml}
              </div>
            ` : ''}
          </div>
          `}
          ${!open ? '' : `<div>${fieldStateLegendHtml}${bodyHtml}</div>`}
        </div>
      </div>
    `;
  };

  const activeProvAdvisoryHtml = (typeof window.renderProviderServiceAdvisoryBanner === 'function')
    ? window.renderProviderServiceAdvisoryBanner((S.provider || 'nordvpn').toLowerCase(), 'settings')
    : '';
  const curAutoConn = (S.auto_connect !== false && S.auto_connect !== '0') ? '1' : '0';
  const curClockSync = String(S.clock_sync_mode || state.status?.clock_sync_mode || 'auto_https').toLowerCase();
  const _cfgProvLow = String(S.provider || 'nordvpn').toLowerCase();
  const _liveProvLow = String(state.status?.active_provider || '').toLowerCase();
  const _isProvSwitchPending = Boolean(state.status?.connected && _liveProvLow && _cfgProvLow && _liveProvLow !== _cfgProvLow);
  const _liveProvName = getProviderMeta(_liveProvLow)?.name || _liveProvLow.toUpperCase();
  const _cfgProvName = _cfgProvLow === 'custom' ? 'Static Config Mode' : (getProviderMeta(_cfgProvLow)?.name || _cfgProvLow.toUpperCase());
  const _provExtraParts = [];
  if (_isProvSwitchPending) {
    _provExtraParts.push(`<div id="settings-provider-pending-notice" style="font-size: 11.5px; color: var(--status-amber); margin-top: 5px; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
      <span>⏳ Live tunnel is still on <strong>${escapeHtml(_liveProvName)}</strong> — pick a <strong>${escapeHtml(_cfgProvName)}</strong> gate to switch over.</span>
      <button type="button" class="hud-toggle-btn" onclick="${_cfgProvLow === 'custom' ? "window.navigate('configs')" : "window.openCardPopup('servers-gate')"}" style="padding: 2px 8px; font-size: 11px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);">
        ${_cfgProvLow === 'custom' ? '📁 Choose Config' : '🌐 Select Destination'}
      </button>
    </div>`);
  }
  if (!auto) {
    _provExtraParts.push(`<div style="font-size: 11.5px; color: var(--status-amber); margin-top: 4px; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
      <span>📁 In Static Config Mode (automation locked down).</span>
      <button class="hud-toggle-btn" onclick="window.showStaticModeModal()" style="padding: 2px 8px; font-size: 11px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);">
        ⚡ Configure Primary & Failover (.conf)
      </button>
    </div>`);
  }
  const tunnelRows = `
    ${activeProvAdvisoryHtml ? `<div style="padding: 0 18px;">${activeProvAdvisoryHtml}</div>` : ''}
    ${row('Active VPN Provider', 'Select your commercial automated provider or switch to Static Config Mode',
      sel('PROVIDER', provOpts, _cfgProvLow),
      _provExtraParts.join(''))}
    ${(() => {
      const ovInst = !!(state.status?.ovpn_installed || state.ovpn?.installed);
      const ovAct = !!(state.status?.ovpn_active || state.ovpn?.active);
      const curProto = ovAct ? (state.ovpn?.protocol && state.ovpn.protocol !== 'wireguard' ? state.ovpn.protocol : 'openvpn_tcp') : (state.status?.tunnel_protocol || 'wireguard');
      const initProto = !ovInst ? 'wireguard' : ((curProto === 'openvpn_udp' || curProto === 'openvpn_tcp') ? curProto : 'wireguard');
      return row(
        'Outbound Tunnel Protocol Engine',
        ovAct
          ? `🛡️ Currently running on <strong>OpenVPN® (tun_ovpn)</strong> • Switch back to WireGuard® anytime or manage .ovpn profiles`
          : `⚡ Currently running on <strong>WireGuard® (${escapeHtml(state.status?.interface || 'wgopilot')})</strong> in-kernel UDP • ${ovInst ? 'OpenVPN® Engine installed &amp; ready' : 'Optional OpenVPN® Engine (~450 KB) available for TCP :443 networks'}`,
        `<div class="u-flex-end-gap6">
          <select id="settings-core-proto-sel" aria-label="Outbound Tunnel Protocol Engine" class="cockpit-select" data-initial-val="${escapeHtml(initProto)}" style="width: auto; font-size: 12px;" onchange="window.handleStagedControlChange?.(this)">
            <option value="wireguard" ${initProto === 'wireguard' ? 'selected' : ''}>⚡ WireGuard® (Kernel UDP — Fastest Default)</option>
            <option value="openvpn_udp" ${initProto === 'openvpn_udp' ? 'selected' : ''} ${ovInst ? '' : 'disabled'}>🛡️ OpenVPN® Standard (UDP)${ovInst ? '' : ' [Install Engine]'}</option>
            <option value="openvpn_tcp" ${initProto === 'openvpn_tcp' ? 'selected' : ''} ${ovInst ? '' : 'disabled'}>🥷 OpenVPN® Stealth (TCP :443)${ovInst ? '' : ' [Install Engine]'}</option>
          </select>
          <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('ovpn-engine')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 10px;" title="Open Outbound Protocol Engine &amp; OpenVPN (.ovpn) Profile Manager">⚙️ .ovpn &amp; TCP :443 Failover</button>
        </div>`
      );
    })()}
    ${row('Cabin Seal (Firewall Kill Switch)', 'Blocks all unencrypted LAN-to-WAN internet traffic if the VPN tunnel drops or disconnects',
      `<select id="btn-settings-ks" aria-label="Cabin Seal (Firewall Kill Switch)" class="cockpit-select setting-sel" data-key="KILL_SWITCH" data-initial-val="${S.kill_switch ? 'on' : 'off'}">
        <option value="on" ${S.kill_switch ? 'selected' : ''}>🟢 STRICT — Leaks Blocked (Recommended)</option>
        <option value="off" ${!S.kill_switch ? 'selected' : ''}>🔴 OFF — Permissive WAN Fallback</option>
      </select>`)}
    ${row('Gate Select Mode', `<span id="settings-gateselect-desc">${escapeHtml(gateSelectDesc)}</span>`, `<select id="select-settings-gateselect" aria-label="Gate Select Mode" class="cockpit-select" data-gate-prov="${escapeHtml(_sProvLow)}" data-initial-val="${escapeHtml(effGateSel)}">${gateOpts.map(o => `<option value="${escapeHtml(o[0])}" ${o[0] === effGateSel ? 'selected' : ''}>${escapeHtml(o[1])}</option>`).join('')}</select>`)}
    ${row('Server Specialty Group', 'Select specialized provider server clusters (Standard, P2P Optimized, Double VPN, Onion Over VPN, or Dedicated IP)', sel('SERVER_GROUP', groups, S.server_group || 'standard', dis), autoNote)}
    ${row('On Router Boot-Up (Auto-Connect)', 'Automatically restore and connect your encrypted VPN tunnel whenever the router powers on or reboots',
      sel('AUTO_CONNECT', [['1', '🟢 Auto-Connect VPN on Boot (Recommended)'], ['0', '⚪ Manual Connect Only After Reboot']], curAutoConn))}
    ${row('Boot &amp; Runtime Clock Drift Sync', 'Fixes battery-less router clock resets over HTTPS TCP :443 + NTP so WireGuard® and OpenVPN® TLS handshakes never stall after a power cut',
      sel('CLOCK_SYNC_MODE', [['auto_https', '🟢 Auto HTTPS/NTP Clock Drift Fix (Recommended)'], ['ntp_only', '🟡 Standard OpenWrt® NTP Only (sysntpd)'], ['off', '⚪ Off (Manual Clock Management)']], curClockSync))}
    ${row(
      'Autopilot &amp; Warm Standby Failover',
      `Automated tunnel health checks, Warm Standby gate selection, and congestion failover • Standby: <span style="font-family: var(--font-mono); color: var(--accent-cyan); font-weight: 700;">⚡ ${escapeHtml(sbHost)}</span> (${sbPinned ? 'Pinned' : 'Auto-Follow'}) • <span data-keys="LOAD_THRESHOLD,MAX_LOSS_PCT,MAX_RTT_MS" style="font-family: var(--font-mono);">Load ≤ ${escapeHtml(String(S.load_threshold ?? COCKPIT_DEFAULTS.LOAD_THRESHOLD))}% • Loss ≤ ${escapeHtml(String(S.max_loss_pct ?? S.advanced?.max_loss_pct ?? COCKPIT_DEFAULTS.MAX_LOSS_PCT))}% • RTT ≤ ${escapeHtml(String(S.max_rtt_ms ?? S.advanced?.max_rtt_ms ?? COCKPIT_DEFAULTS.MAX_RTT_MS))}ms</span>`,
      `<div class="u-flex-end-gap8" data-keys="LOAD_THRESHOLD,MAX_LOSS_PCT,MAX_RTT_MS">
        <span class="${(state.status?.autopilot_enabled ?? S.autopilot_enabled ?? true) ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">${(state.status?.autopilot_enabled ?? S.autopilot_enabled ?? true) ? '🟢 AUTOPILOT ON' : '⚪ AUTOPILOT OFF'}</span>
        <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-autopilot')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 800; font-size: 11.5px; padding: 6px 12px;" title="Open Autopilot &amp; Warm Standby controls in-place">
          🛠️ Configure Autopilot &amp; Standby
        </button>
      </div>`
    )}
  `;

  const curMtu = Number(S.mtu || state.status.mtu || COCKPIT_DEFAULTS.MTU);
  const curMss = curMtu - COCKPIT_DEFAULTS.TCP_IP_OVERHEAD;
  const mtuFixOn = S.advanced?.mtu_fix !== undefined ? !!S.advanced.mtu_fix : (state.status.mtu_fix !== false);
  const curUplink = S.wan_interface || state.status?.wan_interface || 'auto';
  const portalActive = Boolean(S.captive_portal_active || state.status?.captive_portal_active);

  const networkRows = `
    ${row('Encrypted Tunnel DNS Resolver', `Choose encrypted Provider DNS, Cloudflare®, Quad9®, or custom DNS servers • Currently using: <span style="font-family: var(--font-mono); color: var(--accent-cyan);">${escapeHtml(S.dns.effective)}</span>`, dnsControl)}
    ${(() => {
      const cpRem = Number(S.captive_portal_remaining || state.status?.captive_portal_remaining || 0);
      const cpUntil = Number(S.captive_portal_until || state.status?.captive_portal_until || state.status?.captive_portal_expires || (cpRem > 0 ? Math.floor(Date.now() / 1000) + cpRem : 0));
      const cpMmSs = cpRem > 0 ? `${String(Math.floor(cpRem / 60)).padStart(2, '0')}:${String(cpRem % 60).padStart(2, '0')}` : '05:00';
      return row(
      'Hotel &amp; Airport Captive Portal Login Assistant (5-Min Assist)',
      'Temporarily pauses the VPN &amp; Cabin Seal (Kill Switch) for 5 minutes so you can sign into a hotel or airport Wi-Fi splash page, then automatically re-seals the tunnel',
      portalActive ? `
        <div class="u-flex-end-gap8">
          <span class="badge-pass" style="font-size: 10.5px;">🟢 ASSIST ACTIVE${cpUntil > 0 ? ` (<span data-countdown-until="${cpUntil}">${cpMmSs}</span>)` : ''}</span>
          <button type="button" class="hud-toggle-btn" onclick="window.toggleCaptivePortalAssistUI('stop')" style="color: var(--status-coral); font-weight: 700; font-size: 11.5px; padding: 5px 12px; border-color: rgba(239, 68, 68, 0.45);">
            🔒 Re-Seal VPN &amp; Kill Switch Now
          </button>
        </div>
      ` : `
        <button type="button" id="btn-captive-portal-assist" class="hud-toggle-btn" onclick="window.toggleCaptivePortalAssistUI('start', 5)" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 12px;">
          🏨 Start 5-Min Captive Portal Login Assist
        </button>
      `
    );
    })()}
    ${row(
      'Tunnel MTU &amp; Frame MSS Clamping',
      `WireGuard packet size (${COCKPIT_DEFAULTS.MTU_MIN}–${COCKPIT_DEFAULTS.MTU_MAX}, recommended default: ${COCKPIT_DEFAULTS.MTU} for fragmentation-free 4K streaming, PPPoE & cellular; up to ${COCKPIT_DEFAULTS.MTU_WG_MAX} max) • Effective TCP Frame MSS: <strong>${curMss} Bytes</strong> (${mtuFixOn ? '🟢 MSS Clamping Active' : '⚪ Unclamped'})`,
      `<div class="u-flex-end-gap6">
        ${num('MTU', S.mtu, COCKPIT_DEFAULTS.MTU_MIN, COCKPIT_DEFAULTS.MTU_MAX)}
        <button type="button" id="set-MTU_FIX-net" data-staged-toggle="MTU_FIX" data-toggle-variant="network" data-initial-val="${mtuFixOn ? '1' : '0'}" data-val="${_getStagedToggleVal('MTU_FIX', mtuFixOn ? '1' : '0')}" class="hud-toggle-btn ${_getStagedToggleVal('MTU_FIX', mtuFixOn ? '1' : '0') === '1' ? 'btn-state-recommended' : 'btn-state-custom'}${_getStagedToggleVal('MTU_FIX', mtuFixOn ? '1' : '0') !== (mtuFixOn ? '1' : '0') ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'MTU_FIX')" style="color: ${_getStagedToggleVal('MTU_FIX', mtuFixOn ? '1' : '0') === '1' ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-weight: 700; font-size: 11.5px; padding: 5px 10px;" title="Stage toggling Firewall TCP MSS Clamping (mtu_fix) ON or OFF">
          ${_getStagedToggleVal('MTU_FIX', mtuFixOn ? '1' : '0') === '1' ? `🟢 MSS Clamped (${curMss}B)` : '⚪ MSS Unclamped'}
        </button>
        <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-mtu')" style="color: var(--accent-cyan); font-size: 11.5px; padding: 5px 10px;" title="Run Path MTU Discovery Probe">🔍 Probe MTU</button>
      </div>`
    )}
    ${row('Persistent Keepalive (NAT Heartbeat)', 'Sends periodic UDP keepalive packets to prevent ISP/NAT timeouts (0 = off, or 5–120s; 25s standard for home broadband; 15s for 5G/Starlink/CGNAT)', num('KEEPALIVE', S.keepalive, 0, 120))}
    ${row('IPv6 Leak Protection Policy', 'Block IPv6 completely to prevent dual-stack leaks (recommended), tunnel IPv6 inside the VPN (NAT66), or route native WAN IPv6', sel('IPV6_MODE', [['block', '🔒 Block Unencrypted IPv6 (IPv4 Tunnel — Recommended)'], ['tunnel', '🌐 Tunnel Encrypted IPv6 (NAT66)'], ['native', '🔴 Native WAN (Bypass VPN)']], S.ipv6_mode))}
    ${row('Tunnel Network Interface Name', `OpenWrt® UCI network interface name for the VPN tunnel — leave as auto-detect (currently <b>${escapeHtml(S.interface_effective)}</b>)`, txt('INTERFACE', S.interface, 'auto'))}
    ${row('Upstream WAN Gateway Override', 'Optional custom physical WAN gateway IPv4 for Policy Routing Table 100 — leave as auto unless using a multi-gateway setup', txt('WAN_GW', S.wan_gw, 'auto'))}
    ${row(
      'Upstream WAN Uplink / Phone USB Tethering &amp; Hotspot',
      'Bind WGOPilot™ to a USB-tethered phone (usb0 / rndis0) or travel Wi-Fi repeater (wwan / sta0) in 1 click',
      `<div class="u-flex-end-gap6">
        <select id="sel-wan-uplink" class="cockpit-select" data-initial-val="${escapeHtml(curUplink)}" onchange="window.handleStagedControlChange?.(this)" style="font-size: 12px; width: auto;">
          <option value="auto" ${curUplink === 'auto' ? 'selected' : ''}>🌐 Auto-Detect Primary WAN</option>
          <option value="usb0" ${curUplink === 'usb0' ? 'selected' : ''}>📱 USB Phone Tethering (usb0)</option>
          <option value="rndis0" ${curUplink === 'rndis0' ? 'selected' : ''}>📱 USB RNDIS Tethering (rndis0)</option>
          <option value="wwan0" ${curUplink === 'wwan0' ? 'selected' : ''}>📶 Cellular / USB Modem (wwan0)</option>
          <option value="wwan" ${curUplink === 'wwan' ? 'selected' : ''}>📶 Travel Wi-Fi Hotspot Repeater (wwan)</option>
          <option value="sta0" ${curUplink === 'sta0' ? 'selected' : ''}>📶 Travel Wi-Fi Client Station (sta0)</option>
          ${!['auto', 'usb0', 'rndis0', 'wwan0', 'wwan', 'sta0'].includes(curUplink) ? `<option value="${escapeHtml(curUplink)}" selected>Custom (${escapeHtml(curUplink)})</option>` : ''}
        </select>
        <button type="button" class="hud-toggle-btn" onclick="window.scanWanUplinksUI()" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 5px 8px;">🔍 Scan</button>
      </div>`
    )}
    ${row(
      'Hardware &amp; Workload Buffer Optimizer',
      'Tune Linux kernel socket buffers, conntrack limits, and packet steering for Streaming, Gaming, Bulk Downloads, or Video Calls',
      `<div class="u-flex-end-gap8">
        <span class="badge-pass" style="font-size: 10.5px;">🎯 ${escapeHtml(String(S.workload_profile || state.workloadOptimizer?.data?.active_profile || 'Auto / Balanced').toUpperCase())}</span>
        <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-workload')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 12px;">🎯 Workload Optimizer</button>
      </div>`
    )}
    ${row('Router Hardware Status LED', 'Bind a physical front-panel router LED to indicate live VPN tunnel activity (Pulse on traffic or Solid when connected)', `<div class="u-flex-end-gap6">${sel('LED_DEVICE', leds, S.led.device)}${sel('LED_MODE', [['pulse', 'Pulse'], ['solid', 'Solid']], S.led.mode)}<button type="button" id="btn-blink-led" class="hud-toggle-btn btn-sm" onclick="window.testLedUI()" style="color: var(--accent-cyan); font-weight: 700; white-space: nowrap;" title="Blink the selected physical router LED for 3 seconds to visually identify it">💡 Blink LED (3s)</button></div>`)}
  `;

  const tunnelBadge = `<span class="${S.kill_switch ? 'badge-pass' : 'badge-warn'}" style="font-size: 10px;">${escapeHtml((S.provider || 'nordvpn').toUpperCase())} • ${S.kill_switch ? '🔒 KS STRICT' : '🔓 KS OFF'}</span>`;
  const networkBadgeCls = portalActive ? 'badge-warn' : (dnsMode === 'custom' ? 'badge-neutral' : 'badge-pass');
  const networkBadgeDot = portalActive ? '⚠️ ' : (dnsMode === 'custom' ? '⚙️ ' : '🟢 ');
  const networkBadge = `<span class="${networkBadgeCls}" style="font-size: 10px;">${networkBadgeDot}${dnsMode === 'provider' ? 'PROVIDER DNS' : `DNS: ${escapeHtml(dnsMode.toUpperCase())}`} • MTU ${curMtu}${portalActive ? ' • 🏨 PORTAL ASSIST' : ''}</span>`;
  const headHtml = `
    <div id="settings-core-jumpbar" style="display: none;" aria-hidden="true"></div>
    ${secCardWrap(
      'settings-sec-tunnel',
      'settings-core',
      '🛫',
      'Tunnel, Provider &amp; Failover Routing',
      'Primary Tunnel, Provider &amp; Failover Routing',
      'Commercial provider automation, Kill Switch policy, Gate selection mode, and Warm Standby failover target',
      tunnelBadge,
      tunnelRows
    )}
    ${secCardWrap(
      'settings-sec-network',
      'settings-card-network',
      '🌐',
      'Network, DNS, MTU &amp; Hardware Interface',
      'Network, DNS, MTU &amp; Hardware Interface',
      'Tunnel DNS resolvers, Captive Portal Assist, packet framing, NAT keepalive, IPv6 leak policy, WAN tethering/uplink, and Workload Optimizer',
      networkBadge,
      networkRows
    )}`;

  const tailHtml = (() => {
    const stealthOn = !!(S.stealth_mode || state.status?.stealth_mode || S.STEALTH_MODE === '1');
      const discreetOn = isDiscreetModeActive();
      const shieldMode = S.dns_shield_mode || S.DNS_SHIELD_MODE || state.status?.dns_shield_mode || 'off';
      const shieldUrl = S.dns_shield_url || S.DNS_SHIELD_URL || '';
      const schedMode = S.flight_schedule_mode || S.FLIGHT_SCHEDULE_MODE || state.status?.flight_schedule_mode || 'off';
      const schedStart = S.flight_schedule_start ?? S.FLIGHT_SCHEDULE_START ?? 22;
      const schedEnd = S.flight_schedule_end ?? S.FLIGHT_SCHEDULE_END ?? 6;
      const wanMacMode = String(S.wan_mac_mode || state.status?.wan_mac_mode || 'restore');
      const wanMacCur = String(state.status?.wan_mac_current || '');
      const wanMacOrig = String(S.wan_mac_orig || state.status?.wan_mac_orig || '');
      const domByp = String(S.domestic_bypass || state.status?.domestic_bypass || 'off');
      const btnTrig = String(S.duress_button_mode || state.status?.duress_button_mode || 'off');
      const coldBootGuard = String(S.cold_boot_guard || state.status?.cold_boot_guard || 'off');
      const dOn = Boolean(state.status?.duress_enabled || S.duress_enabled);
      const dSsh = Boolean(state.status?.duress_ssh_enabled || S.duress_ssh_enabled);
      const dLast = String(state.status?.duress_last_sync_time || S.duress_last_sync_time || '');
      const stealthAck = isStealthSafetyAcked();
      const capsuleReady = Boolean(S.capsule_ready || state.status?.capsule_ready || dLast);
      const langMeta = typeof window.getActiveLangMeta === 'function' ? window.getActiveLangMeta() : { code: 'en', flag: '🇺🇸', nativeName: 'English', name: 'English (Built-In)' };

      const shieldRows = `
        ${row(
          'RAM-Only DNS Malware, Phishing &amp; Ad/Tracker Shield (0 KB Flash)',
          'Loads a compact community threat/ad blocklist directly into /tmp/dnsmasq.d/wgopilot_shield.conf in RAM (zero flash wear) while automatically honoring your Split-Tunnel domain whitelist',
          `<div class="u-flex-end-gap6">
            <select id="set-DNS_SHIELD_MODE" class="cockpit-select" data-initial-val="${escapeHtml(shieldMode === 'ads_malware' ? 'ads' : shieldMode)}" onchange="window.handleStagedControlChange?.(this)" style="width: auto; font-size: 12px;">
              <option value="off" ${shieldMode === 'off' ? 'selected' : ''}>⚪ Off</option>
              <option value="malware" ${shieldMode === 'malware' ? 'selected' : ''}>🛡️ Malware &amp; Phishing Only (Compact Threat List)</option>
              <option value="ads" ${(shieldMode === 'ads' || shieldMode === 'ads_malware') ? 'selected' : ''}>🧹 Ads, Trackers &amp; Malware (Balanced Filter)</option>
              <option value="family" ${shieldMode === 'family' ? 'selected' : ''}>👨‍👩‍👧‍👦 Family &amp; Kids Shield (Ads, Malware &amp; Adult + SafeSearch)</option>
              <option value="custom" ${shieldMode === 'custom' ? 'selected' : ''}>🔗 Custom Blocklist URL</option>
            </select>
            <input id="set-DNS_SHIELD_URL" type="text" class="cockpit-input ${shieldMode !== 'custom' && !shieldUrl ? 'input-companion-inactive' : ''}" placeholder="Optional custom hosts/dnsmasq URL" value="${escapeHtml(shieldUrl)}" data-initial-val="${escapeHtml(shieldUrl)}" oninput="window.handleStagedControlChange?.(this)" style="width: min(210px, 100%); max-width: 100%; font-family: var(--font-mono);">
          </div>`
        )}
        ${row(
          'Max Router RAM Usage Ceiling (DNS Shield &amp; RAM Cache Cap)',
          'Caps RAM-only DNS Shield domain lists and temporary caches so total router memory usage never exceeds this ceiling (50%–90%, recommended: 80%)',
          num('MAX_RAM_PCT', S.max_ram_pct ?? state.status?.max_ram_pct ?? 80, 50, 90)
        )}
        ${row(
          'Scheduled Maintenance &amp; Daily Flight Window (Cron)',
          'Configure automated background schedules (Autopilot, Cache Builder, Airport DB Sync, RAM Accounting) and daily VPN auto-connect/pause time windows',
          `<div class="u-flex-end-gap8">
            <span class="${schedMode && schedMode !== 'off' ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">${schedMode && schedMode !== 'off' ? `⏰ WINDOW ACTIVE (${escapeHtml(window.formatCockpitTime ? window.formatCockpitTime(schedStart) : String(schedStart))} → ${escapeHtml(window.formatCockpitTime ? window.formatCockpitTime(schedEnd) : String(schedEnd))})` : '⚪ ALWAYS-ON (24/7)'}</span>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-cron')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 6px 12px;" title="Open Scheduled Maintenance &amp; Daily Flight Window controls">⏰ Configure Schedules</button>
          </div>`
        )}
      `;

      const stealthRows = `
        <div class="u-section-divider" style="margin-top: 2px; margin-bottom: 4px;">
          🌐 Travel Connectivity &amp; Anti-DPI Tools (Ready Immediately — No Reset Risk)
        </div>
        ${row(
          'Stealth &amp; Anti-DPI Mode (1-Click Preset)',
          'Automatically enables Encrypted DoH Bootstrap, HTTPS Clock Sync (bypasses ISP NTP port 123 blocks), Anti-DPI MTU 1320 + MSS Clamping, UDP :443 endpoint preference, and Port 53 + DoT/DoH Shield',
          `<div class="u-flex-end-gap6">
            <button type="button" id="set-STEALTH_MODE" data-staged-toggle="STEALTH_MODE" data-initial-val="${stealthOn ? '1' : '0'}" data-val="${_getStagedToggleVal('STEALTH_MODE', stealthOn ? '1' : '0')}" class="hud-toggle-btn${_getStagedToggleVal('STEALTH_MODE', stealthOn ? '1' : '0') !== (stealthOn ? '1' : '0') ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'STEALTH_MODE')" style="color: ${_getStagedToggleVal('STEALTH_MODE', stealthOn ? '1' : '0') === '1' ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
              ${_getStagedToggleVal('STEALTH_MODE', stealthOn ? '1' : '0') === '1' ? '🟢 STEALTH MODE ACTIVE (Click to Disable)' : '🕵️ Enable 1-Click Stealth Preset'}
            </button>
            <button type="button" class="hud-toggle-btn" onclick="window.syncClockHttpsUI()" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="Sync router clock over HTTPS TCP :443 when ISP blocks UDP port 123 (NTP)">
              🕒 Sync Clock (HTTPS)
            </button>
          </div>`
        )}
        ${(() => {
          const curPreset = S.awg_preset || state.status?.awg_preset || 'off';
          const awgInstalled = Boolean(S.amnezia_installed ?? state.status?.amnezia_installed);
          const canUseAwg = awgInstalled;
          const disAttr = canUseAwg ? '' : 'disabled';
          const lockStyle = awgInstalled ? '' : 'opacity: 0.48; cursor: not-allowed;';
          const lockTip = awgInstalled
            ? ''
            : 'Locked: kmod-amneziawg & amneziawg-tools are not installed on this router. Standard WireGuard® cannot send obfuscated packets.';
          return row(
            '1-Click AmneziaWG Anti-DPI Packet Framing Preset',
            awgInstalled
              ? '🟢 AmneziaWG Kernel Engine Active — Tier 1 (Burst-Timing Jitter Jc/Jmin/Jmax) works with Commercial VPNs &amp; WARP; Tier 2 (Full S1/S2/H1–H4 Header Cloak) requires a Native AmneziaWG server or Inbound Server'
              : '🔒 Locked (AmneziaWG Not Installed) — Standard WireGuard® cannot send junk or header-cloaked packets. Controls are disabled so you never get a false sense of security.',
            `<div class="u-flex-end-gap6">
              ${!awgInstalled ? `<button type="button" class="hud-toggle-btn" onclick="window.installAmneziaWgUI && window.installAmneziaWgUI()" style="color: var(--status-amber); border-color: rgba(245,158,11,0.45); font-weight: 800; font-size: 11.5px; padding: 5px 10px;" title="Install kmod-amneziawg &amp; amneziawg-tools from system package feeds for OpenWrt® to unlock true kernel packet obfuscation">📦 Install AmneziaWG Engine</button>` : `<button type="button" id="btn-uninstall-amneziawg" class="hud-toggle-btn btn-danger" onclick="window.uninstallAmneziaWgUI && window.uninstallAmneziaWgUI()" style="font-weight: 700; font-size: 11.5px; padding: 5px 10px;" title="Uninstall kmod-amneziawg &amp; amneziawg-tools while preserving WireGuard® .conf files and Hardware Vault keys">🗑️ Uninstall AmneziaWG</button>`}
              <select id="sel-awg-preset" ${disAttr} class="cockpit-select" data-initial-val="${escapeHtml(curPreset)}" onchange="window.handleStagedControlChange?.(this)" style="font-size: 12px; width: auto; ${lockStyle}" title="${lockTip}">
                <option value="off" ${curPreset === 'off' ? 'selected' : ''}>⚪ Off (Standard WireGuard® Framing)</option>
                <option value="mobile_light" ${curPreset === 'mobile_light' ? 'selected' : ''}>🟡 Tier 1: Burst-Timing Jitter Only — Light (Jc=3, Commercial VPN / WARP)</option>
                <option value="dpi_balanced" ${curPreset === 'dpi_balanced' ? 'selected' : ''}>🟡 Tier 1: Burst-Timing Jitter Only — Balanced (Jc=5, Commercial VPN / WARP)</option>
                <option value="stealth_max" ${curPreset === 'stealth_max' ? 'selected' : ''}>🟢 Tier 2: Full Header + Packet Cloak (Jc=8 + S1/S2/H1–H4, Native AWG Server)</option>
                <option value="custom" ${curPreset === 'custom' ? 'selected' : ''}>⚙️ Custom / Self-Hosted AmneziaWG Parameters (S1/S2/H1–H4)...</option>
              </select>
              <button type="button" ${disAttr} class="hud-toggle-btn" onclick="window.generateWarpAmneziaProfileUI()" style="color: var(--status-emerald); font-weight: 700; font-size: 11.5px; padding: 5px 10px; ${lockStyle}" title="${lockTip || 'Register and build a free Cloudflare® WARP AmneziaWG (.conf) profile with Tier 1 burst-timing jitter framing'}">⚡ Build Free WARP (AWG) Profile</button>
            </div>`
          );
        })()}
        ${row(
          'Regional Domestic Services Direct Routing (Country TLD WAN Bypass)',
          'Routes a selected country top-level domain (ccTLD) and local banking, municipal, utility, and payment portals directly via your local ISP WAN (Table 100, 0 KB flash wear) so region-locked local services remain accessible while international traffic stays encrypted in the VPN',
          `<div class="u-flex-end-gap6">
            <select id="sel-settings-domestic-bypass" class="cockpit-select" data-initial-val="${escapeHtml(domByp)}" onchange="window.handleStagedControlChange?.(this)" style="width: auto; font-size: 12px;">
              <option value="off" ${domByp === 'off' ? 'selected' : ''}>⚪ Off (100% VPN / Standard Split-Tunnel Policy)</option>
              <option value="ir" ${domByp === 'ir' ? 'selected' : ''}>🇮🇷 Iran (.ir + Domestic Banking, Payments &amp; Portals)</option>
              <option value="cn" ${domByp === 'cn' ? 'selected' : ''}>🇨🇳 China (.cn + Domestic Payments, Messaging &amp; Portals)</option>
              <option value="ru" ${domByp === 'ru' ? 'selected' : ''}>🇷🇺 Russia (.ru / .su + Domestic Gov, Banking &amp; Portals)</option>
              <option value="by" ${domByp === 'by' ? 'selected' : ''}>🇧🇾 Belarus (.by + Domestic Banking, Payments &amp; Portals)</option>
              <option value="mm" ${domByp === 'mm' ? 'selected' : ''}>🇲🇲 Myanmar (.mm + Domestic Mobile Payments &amp; Banking)</option>
              <option value="tr" ${domByp === 'tr' ? 'selected' : ''}>🇹🇷 Türkiye (.tr + Domestic Gov, Banking &amp; Commerce)</option>
              <option value="vn" ${domByp === 'vn' ? 'selected' : ''}>🇻🇳 Vietnam (.vn + Domestic Gov, Banking &amp; Messaging)</option>
              <option value="cu" ${domByp === 'cu' ? 'selected' : ''}>🇨🇺 Cuba (.cu + Domestic Telecom, Payments &amp; Portals)</option>
              <option value="ve" ${domByp === 've' ? 'selected' : ''}>🇻🇪 Venezuela (.ve + Domestic Gov, Banking &amp; Portals)</option>
            </select>
          </div>`
        )}
        ${row(
          'WAN MAC Address Privacy / Client OUI Spoofing',
          `Replaces the router factory WAN MAC address (which reveals travel or home router hardware vendor OUI on hotel or ISP networks) with a generic consumer laptop, phone, or Wi-Fi adapter OUI${wanMacCur ? ` • Active WAN MAC: <code style="font-family:var(--font-mono);">${escapeHtml(wanMacCur)}</code>` : ''}${wanMacOrig ? ` (Factory: <code>${escapeHtml(wanMacOrig)}</code>)` : ''}`,
          `<div class="u-flex-end-gap6">
            <select id="sel-wan-mac-mode" class="cockpit-select" data-initial-val="${escapeHtml((wanMacMode === 'default' || !wanMacMode) ? 'restore' : wanMacMode)}" onchange="window.handleStagedControlChange?.(this)" style="width: auto; font-size: 12px;">
              <option value="restore" ${wanMacMode === 'restore' || wanMacMode === 'default' || !wanMacMode ? 'selected' : ''}>⚪ Factory Default WAN MAC (Restore)</option>
              <option value="random_client" ${wanMacMode === 'random_client' ? 'selected' : ''}>🎭 Random Consumer Laptop / Phone / Wi-Fi Client OUI</option>
            </select>
          </div>`
        )}

        <div class="u-section-divider" style="margin-top: 14px; margin-bottom: 4px; color: var(--status-amber);">
          🛡️ Cover Mode, Snapshot Capsule &amp; Automated Reset Triggers (Safety Briefing Gate)
        </div>
        <div id="stealth-safety-gate-row">
          ${row(
            'Guided Safety Briefing, Combined Setup Examples &amp; Control Lock Gate',
            !stealthAck
              ? '<span style="color:var(--status-amber);font-weight:700;">🔒 Cover Mode, Capsule &amp; Reset Triggers Below Are Disabled for Your Protection:</span> Read the Safety Briefing (independent &amp; combined usage examples + misconfiguration warnings) and check the acknowledgment box at the bottom to unlock and enable them.'
              : `<span style="color:var(--status-emerald);font-weight:700;">🟢 Safety Briefing Acknowledged — Cover &amp; Reset Controls Unlocked.</span> ${capsuleReady ? '<span class="badge-pass" style="font-size:10.5px;margin-left:6px;">✅ Backup Snapshot Ready</span>' : '<span class="badge-warn" style="font-size:10.5px;margin-left:6px;">⚠️ No Snapshot Saved Yet — Create a Snapshot Before Arming Reset Triggers</span>'}`,
            `<div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;justify-content:flex-end;">
              <button type="button" id="btn-open-stealth-briefing" class="hud-toggle-btn" onclick="window.openStealthSafetyBriefingModal()" style="background:${stealthAck ? 'rgba(0,180,216,0.12)' : 'var(--accent-cyan)'};color:${stealthAck ? 'var(--accent-cyan)' : 'var(--accent-contrast-text,#040914)'};border-color:rgba(0,180,216,0.5);font-weight:800;font-size:11.5px;padding:7px 14px;">📘 ${stealthAck ? 'Read Safety Guide &amp; Examples' : 'Read Safety Guide &amp; Unlock Controls'}</button>
              ${stealthAck ? `<button type="button" id="btn-relock-stealth-controls" class="hud-toggle-btn" onclick="window.setStealthAckUI(false)" style="color:var(--text-muted);font-weight:700;font-size:11px;padding:6px 10px;" title="Re-lock and disable Cover Mode, Capsule &amp; Reset Trigger controls">🔒 Lock &amp; Disable Controls</button>` : ''}
            </div>`
          )}
        </div>

        <fieldset id="stealth-controls-lock-wrap" ${stealthAck ? '' : 'disabled inert'} style="border:0;margin:0;padding:0;min-inline-size:0;${stealthAck ? '' : 'opacity:0.42;pointer-events:none;filter:grayscale(0.65);user-select:none;'}" aria-disabled="${!stealthAck}">
          ${row(
            'Encrypted System Snapshot Capsule &amp; Secondary Privacy Login',
            `Create an encrypted full-system snapshot (<code>sys-gateway-diag.bin</code>), dispatch to off-router notification channels, arm a Secondary Privacy Login password, or perform a clean system reset${dLast ? ` • Last Sync: <span style="font-family: var(--font-mono); color: var(--accent-cyan);">${escapeHtml(dLast)}</span>` : ''}`,
            `<div class="u-flex-end-gap8">
              <span class="${dOn ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">
                ${dOn ? `🟢 PRIVACY LOGIN ARMED${dSsh ? ' (+SSH)' : ''}` : '⚪ PRIVACY LOGIN DISARMED'}
              </span>
              <button type="button" id="btn-travel-capsule" ${stealthAck ? '' : 'disabled'} class="hud-toggle-btn" onclick="window.openTravelCapsuleModal()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 800; font-size: 11.5px; padding: 6px 14px;">
                🧳 Open Snapshot Capsule Wizard
              </button>
            </div>`
          )}
          ${row(
            'Discreet Mode (Neutral Gateway Label Across All Surfaces)',
            'Replaces WGOPilot™ &amp; VPN branding on the Splash Screen, Browser Tab Title &amp; Favicon, Login Screen, Sidebar Header, Admin Menu Tab, Phone Notifications, and SSH Banner with neutral "System Administration Gateway" labels',
            `<button type="button" id="set-DISCREET_MODE" data-staged-toggle="DISCREET_MODE" data-initial-val="${discreetOn ? '1' : '0'}" data-val="${_getStagedToggleVal('DISCREET_MODE', discreetOn ? '1' : '0')}" ${stealthAck ? '' : 'disabled'} class="hud-toggle-btn${_getStagedToggleVal('DISCREET_MODE', discreetOn ? '1' : '0') !== (discreetOn ? '1' : '0') ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'DISCREET_MODE')" style="color: ${_getStagedToggleVal('DISCREET_MODE', discreetOn ? '1' : '0') === '1' ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
              ${_getStagedToggleVal('DISCREET_MODE', discreetOn ? '1' : '0') === '1' ? '🟢 DISCREET MODE ON (Neutral Branding)' : '⚪ OFF (Standard WGOPilot™ Branding)'}
            </button>`
          )}
          ${(() => {
            const idleMins = Number(S.idle_lock_minutes ?? state.status?.idle_lock_minutes ?? COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES);
            return row(
              'Automatic Session Idle Auto-Lock',
              'Automatically re-locks Cover View (when Discreet Mode is active) or signs out and clears browser cache/history traces if this browser tab is left unattended',
              `<div class="u-flex-end-gap6">
                <select id="sel-idle-lock-minutes" ${stealthAck ? '' : 'disabled'} class="cockpit-select setting-sel" data-key="IDLE_LOCK_MINUTES" data-initial-val="${escapeHtml(String(idleMins))}" style="width: auto; font-size: 12px;">
                  <option value="0" ${idleMins === 0 ? 'selected' : ''}>⚪ Off (No Idle Auto-Lock)</option>
                  <option value="5" ${idleMins === 5 ? 'selected' : ''}>⚡ 5 Minutes (Fast Travel Auto-Lock)</option>
                  <option value="15" ${idleMins === 15 ? 'selected' : ''}>🛡️ 15 Minutes (Recommended Default)</option>
                  <option value="30" ${idleMins === 30 ? 'selected' : ''}>🕒 30 Minutes</option>
                  <option value="60" ${idleMins === 60 ? 'selected' : ''}>🕒 60 Minutes</option>
                </select>
              </div>`
            );
          })()}
          ${(() => {
            const coverAuditOn = Boolean(S.cover_audit_log === true || S.cover_audit_log === '1' || state.status?.cover_audit_enabled === true);
            const auditCount = Number(state.status?.cover_audit_count || 0);
            return row(
              'Cover Mode Activity Log (Encrypted Standby Audit)',
              'Silently records SSH commands, login attempts, and web probes in an encrypted calibration file while Discreet Cover Mode is active, sends a notification when internet connectivity resumes, and lets you review or share the log',
              `<div class="u-flex-end-gap6">
                <button type="button" id="set-COVER_AUDIT_LOG" data-staged-toggle="COVER_AUDIT_LOG" data-initial-val="${coverAuditOn ? '1' : '0'}" data-val="${_getStagedToggleVal('COVER_AUDIT_LOG', coverAuditOn ? '1' : '0')}" ${stealthAck ? '' : 'disabled'} class="hud-toggle-btn${_getStagedToggleVal('COVER_AUDIT_LOG', coverAuditOn ? '1' : '0') !== (coverAuditOn ? '1' : '0') ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'COVER_AUDIT_LOG')" style="color: ${_getStagedToggleVal('COVER_AUDIT_LOG', coverAuditOn ? '1' : '0') === '1' ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
                  ${_getStagedToggleVal('COVER_AUDIT_LOG', coverAuditOn ? '1' : '0') === '1' ? '🟢 LOGGING ON (While in Cover Mode)' : '⚪ OFF'}
                </button>
                <button type="button" ${stealthAck ? '' : 'disabled'} class="hud-toggle-btn" onclick="window.openCoverAuditLogModal()" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">
                  📋 View / Share Log${auditCount > 0 ? ` (${auditCount})` : ''}
                </button>
              </div>`
            );
          })()}
          ${row(
            'Physical Router Button (3-Press Action Trigger)',
            'Press the physical WPS / Action button on the router 3 times within 5 seconds to trigger an immediate privacy action without opening a laptop or phone',
            `<div class="u-flex-end-gap6">
              <select id="sel-settings-button-trigger" ${stealthAck ? '' : 'disabled'} class="cockpit-select" data-initial-val="${escapeHtml(btnTrig)}" onchange="window.handleStagedControlChange?.(this)" style="width: auto; font-size: 12px;">
                <option value="off" ${btnTrig === 'off' ? 'selected' : ''}>⚪ Off (Button Disabled)</option>
                <option value="discreet" ${btnTrig === 'discreet' ? 'selected' : ''}>🕵️ 3-Press → Toggle Discreet Mode</option>
                <option value="clear_keys" ${btnTrig === 'clear_keys' ? 'selected' : ''}>🔑 3-Press → Clear Stored Keys &amp; Profiles Only</option>
                <option value="duress_capsule" ${btnTrig === 'duress_capsule' ? 'selected' : ''}>🛡️ 3-Press → Full Snapshot Push &amp; Clean System Reset</option>
              </select>
            </div>`
          )}
          ${row(
            'Power-Loss / Unplugged Router Standby Guard',
            'Protects your setup if power fails or the router is moved while traveling (anchors to your home modem MAC, locks serial console UART login, and guards failsafe boot)',
            `<div class="u-flex-end-gap6">
              <select id="sel-settings-cold-boot-guard" ${stealthAck ? '' : 'disabled'} class="cockpit-select" data-initial-val="${escapeHtml(coldBootGuard)}" onchange="window.handleStagedControlChange?.(this)" style="width: auto; font-size: 12px;">
                <option value="off" ${coldBootGuard === 'off' ? 'selected' : ''}>⚪ Off (Normal Persistence Across Power Cuts)</option>
                <option value="smart_standby" ${coldBootGuard === 'smart_standby' ? 'selected' : ''}>⚡ Smart Location-Aware Standby (Auto-Resume at Home / Silent Cover Standby if Moved)</option>
                <option value="discreet_standby" ${coldBootGuard === 'discreet_standby' ? 'selected' : ''}>🕵️ Silent Cover Standby + Pause VPN After Power Cut</option>
                <option value="deadman_10m" ${coldBootGuard === 'deadman_10m' ? 'selected' : ''}>🛡️ Smart Location-Aware + 10-Min Unattended Reset (Auto-Resume at Home / 10m Reset Timer if Moved)</option>
              </select>
            </div>`
          )}
        </fieldset>
      `;

      const appearanceRows = `
        ${row('Router Site Label (Multi-Router ID)', 'Custom name shown in the top-right badge & browser tab title to distinguish multiple routers (e.g. Home, Cabin, Office-HQ)', txt('SITE_LABEL', S.site_label || '', 'e.g. Home, Cabin, Office-HQ'))}
        ${row(
          'Time Display Format (12-Hour vs. 24-Hour Military)',
          'Choose whether daily flight schedule windows, bedtime schedules, and status timestamps are displayed in 24-Hour Military Time (22:00 → 06:00) or 12-Hour AM/PM Time (10:00 PM → 6:00 AM)',
          sel('TIME_FORMAT', [['24h', '🕒 24-Hour Military Time (22:00 → 06:00)'], ['12h', '🕰️ 12-Hour AM/PM Time (10:00 PM → 6:00 AM)']], String(S.time_format || S.TIME_FORMAT || state.status?.time_format || '24h').toLowerCase())
        )}
        ${row(
          'Cockpit Color Theme &amp; Customizer',
          'Preview color swatches for all 5 calibrated dark-to-light avionics presets or build a custom color palette',
          `<button type="button" class="hud-toggle-btn" onclick="window.openThemeModal()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 800; padding: 8px 16px;">
            🎨 Choose Theme &amp; Palette (Current: ${escapeHtml((THEME_PRESETS.find(p => p.id === (state.currentTheme || 'titanium')) || THEME_PRESETS[0]).name)})
          </button>`
        )}
        ${row(
          'Interface Language &amp; Regional Pack (On-Demand Single Pack)',
          'Switch between 20 languages (19 downloadable packs (~6–11 KB), including 11 Extended Regional & 3 RTL Arabic/Persian/Hebrew packs and Offline <code translate="no">.json</code> Sideloading) with zero router flash bloat',
          `<button type="button" class="hud-toggle-btn" onclick="window.openLanguageModal()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 800; padding: 8px 16px;" translate="no">
            🌐 Choose Language (${escapeHtml(langMeta.flag)} ${escapeHtml(langMeta.nativeName)} — ${escapeHtml(langMeta.code.toUpperCase())})
          </button>`
        )}
        ${row(
          'First-Flight Provisioning Wizard',
          'Re-run the initial onboarding wizard to change provider or re-provision tunnel keys',
          `<button id="btn-settings-wizard" type="button" class="hud-toggle-btn" onclick="window.navigate('setup')" style="color: var(--accent-cyan); font-weight: 700;">
            ✈️ Launch 3-Step First-Flight Wizard
          </button>`
        )}
      `;

      const themeName = (THEME_PRESETS.find(p => p.id === (state.currentTheme || 'titanium')) || THEME_PRESETS[0]).name;
      const ramPctCap = S.max_ram_pct ?? state.status?.max_ram_pct ?? 80;
      const shieldBadge = `<span class="${shieldMode !== 'off' ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">${shieldMode !== 'off' ? `🛡️ ${escapeHtml(String(shieldMode).toUpperCase())}` : '⚪ SHIELD OFF'} • RAM ${escapeHtml(String(ramPctCap))}%</span>`;
      const appearanceBadge = `<span class="badge-neutral" style="font-size: 10px; color: var(--accent-cyan);">${escapeHtml(langMeta.flag)} ${escapeHtml(langMeta.code.toUpperCase())} • ${escapeHtml(themeName)}</span>`;
      const stealthBadge = stealthOn
        ? '<span class="badge-pass" style="font-size: 10px;">🕵️ STEALTH ACTIVE</span>'
        : (discreetOn
            ? '<span class="badge-pass" style="font-size: 10px;">🎭 DISCREET ON</span>'
            : (stealthAck
                ? '<span class="badge-pass" style="font-size: 10px;">🟢 ALL CONTROLS UNLOCKED</span>'
                : '<span class="badge-warn" style="font-size: 10px;">🌐 ANTI-DPI READY • 🔒 COVER GATED</span>'));

      return `
        ${secCardWrap(
          'settings-sec-shield',
          'settings-card-shield',
          '🛡️',
          'Threat Shield, RAM Budget &amp; Daily Flight Schedule',
          'Threat Shield, RAM Budget &amp; Daily Flight Schedule',
          'Zero-flash RAM malware/ad/family filtering, router memory safety ceiling, and automated daily VPN schedule windows',
          shieldBadge,
          shieldRows
        )}
        ${secCardWrap(
          'settings-sec-appearance',
          'settings-card-appearance',
          '🎨',
          'Cockpit Theme, Language &amp; Onboarding Wizard',
          'Cockpit Theme, Language &amp; Onboarding Wizard',
          'Customize color themes, switch between 20 languages (19 downloadable packs, including 11 Extended Regional & 3 RTL Arabic/Persian/Hebrew packs), or re-run the setup wizard',
          appearanceBadge,
          appearanceRows
        )}
        ${secCardWrap(
          'settings-sec-stealth',
          'settings-card-stealth',
          '🕵️',
          'Travel, Privacy Standby &amp; Anti-DPI Suite',
          'Travel, Privacy Standby &amp; Anti-DPI Suite',
          'Encrypted System Snapshot Capsule, Secondary Privacy Login, Physical 3-Press Router Button, Stealth Anti-DPI Presets, Discreet Camouflage, Domestic Direct Bypass, and WAN MAC Privacy',
          stealthBadge,
          stealthRows
        )}
      `;
  })();
  if (!inPopup && part === 'tail') return tailHtml;
  if (inPopup) return `${headHtml}${tailHtml}`;
  return headHtml;
}

function _syncRowPendingState(el) {
  if (!el) return;
  const initVal = el.hasAttribute('data-initial-val') ? (el.getAttribute('data-initial-val') ?? '') : '';
  const curVal = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '');
  const isDirty = !el.disabled && el.hasAttribute('data-initial-val') && curVal.trim() !== initVal.trim();
  if (el.id === 'set-WG_PRESHARED_KEY') {
    el.classList.toggle('input-companion-inactive', !isDirty && !state.settings?.advanced?.wg_preshared_key_set);
  }
  el.classList.toggle('input-unsaved', isDirty);
  const rowEl = el.closest('.setting-row');
  if (rowEl) {
    const anyDirty = Array.from(rowEl.querySelectorAll('input.cockpit-input, select.cockpit-select')).some(c => {
      if (c.disabled || !c.hasAttribute('data-initial-val')) return false;
      const cv = c.type === 'checkbox' ? (c.checked ? '1' : '0') : String(c.value ?? '');
      return cv.trim() !== (c.getAttribute('data-initial-val') ?? '').trim();
    });
    rowEl.classList.toggle('is-pending-edit', anyDirty);
  }
}

function _clearFullPageDirtyQuietly() {
  const contentArea = document.getElementById('content-area');
  if (contentArea) {
    const restoreAll = () => {
      contentArea.querySelectorAll('[data-initial-val]').forEach(el => {
        const initVal = el.getAttribute('data-initial-val') ?? '';
        if (el.type === 'checkbox') {
          el.checked = (initVal === '1' || initVal === 'true');
        } else if (el.tagName === 'SELECT') {
          if (Array.from(el.options).some(o => o.value === initVal)) {
            el.value = initVal;
          }
        } else if (el.type !== 'file') {
          el.value = initVal;
        }
        el.classList.remove('input-unsaved', 'input-invalid');
      });
    };
    restoreAll();
    syncDependentProviderControls(contentArea);
    restoreAll();
    syncDependentProviderControls(contentArea);
    const sbSel = contentArea.querySelector('#maint-standby-select');
    const sbRow = contentArea.querySelector('#maint-standby-custom-row');
    if (sbSel && sbRow) {
      sbRow.style.display = sbSel.value === '__custom__' ? 'flex' : 'none';
    }
    state._stagedToggles = {};
    contentArea.querySelectorAll('[data-staged-toggle]').forEach(btn => {
      const k = btn.dataset.stagedToggle;
      const liveVal = String(btn.dataset.initialVal ?? '0');
      btn.dataset.val = liveVal;
      const meta = _getStagedToggleMeta(k, liveVal);
      const isNet = btn.dataset.toggleVariant === 'network';
      btn.textContent = (isNet && meta.netText) ? meta.netText : meta.text;
      btn.style.color = (isNet && meta.netColor) ? meta.netColor : meta.color;
      btn.classList.remove('btn-state-recommended', 'btn-state-custom');
      if (meta.cls) btn.classList.add(meta.cls);
    });
    contentArea.querySelectorAll('.input-unsaved').forEach(el => el.classList.remove('input-unsaved'));
    contentArea.querySelectorAll('.is-pending-edit').forEach(el => el.classList.remove('is-pending-edit'));
    window.applyCockpitInputBorderStates?.(contentArea);
  }
  state._stagedToggles = {};
  document.getElementById('fullpage-unsaved-bar')?.remove();
}

export function syncDependentProviderControls(scopeRoot, changedEl = null) {
  const root = scopeRoot || (state.cardPopup?.active
    ? (document.getElementById('card-popup-modal') || document.getElementById('card-popup-backdrop'))
    : document.getElementById('content-area'));
  if (!root || typeof root.querySelector !== 'function') return;

  const provEl = root.querySelector('#set-PROVIDER');
  const protoEl = root.querySelector('#settings-core-proto-sel');
  const grpEl = root.querySelector('#set-SERVER_GROUP');
  const gateEl = root.querySelector('#select-settings-gateselect');

  if (provEl) {
    const newProv = String(provEl.value || '').trim().toLowerCase();
    const isCustom = ['custom', 'manual', 'static'].includes(newProv);
    const meta = getProviderMeta(newProv) || null;
    const ovInst = Boolean(state.status?.ovpn_installed || state.ovpn?.installed);
    const supOvpn = isCustom ? true : providerSupportsOpenVpn(newProv);

    if (protoEl) {
      Array.from(protoEl.options).forEach(opt => {
        if (opt.value !== 'openvpn_udp' && opt.value !== 'openvpn_tcp') return;
        if (!opt.dataset.baseLabel) {
          opt.dataset.baseLabel = String(opt.textContent || '')
            .replace(/\s*\[Install Engine\]\s*$/i, '')
            .replace(/\s*\[Unavailable[^\]]*\]\s*$/i, '')
            .trim();
        }
        if (!supOvpn) {
          opt.disabled = true;
          opt.textContent = `${opt.dataset.baseLabel} [Unavailable for ${meta?.name || newProv.toUpperCase()}]`;
        } else if (!ovInst) {
          opt.disabled = true;
          opt.textContent = `${opt.dataset.baseLabel} [Install Engine]`;
        } else {
          opt.disabled = false;
          opt.textContent = opt.dataset.baseLabel;
        }
      });
      if ((!supOvpn || !ovInst) && protoEl.value !== 'wireguard') {
        protoEl.value = 'wireguard';
      }
      _syncRowPendingState(protoEl);
    }

    if (grpEl) {
      const prevGrp = String(grpEl.value || 'standard');
      const rawGroups = (Array.isArray(meta?.groups) && meta.groups.length)
        ? meta.groups
        : [['standard', 'Standard (Fastest)']];
      const normGroups = rawGroups.map(g => Array.isArray(g)
        ? [String(g[0]), String(g[1])]
        : [String(g?.key || g?.id || 'standard'), String(g?.label || g?.name || g?.key || 'standard')]);
      const grpSig = normGroups.map(g => `${g[0]}:${g[1]}`).join('|');
      if (grpEl.dataset.provGroupsSig !== grpSig) {
        grpEl.innerHTML = normGroups.map(([k, lbl]) => `<option value="${escapeHtml(k)}">${escapeHtml(lbl)}</option>`).join('');
        grpEl.dataset.provGroupsSig = grpSig;
      }
      if (isCustom) {
        grpEl.value = normGroups.some(g => g[0] === 'standard') ? 'standard' : normGroups[0][0];
        grpEl.disabled = true;
      } else {
        grpEl.disabled = false;
        grpEl.value = normGroups.some(g => g[0] === prevGrp)
          ? prevGrp
          : (normGroups.some(g => g[0] === 'standard') ? 'standard' : normGroups[0][0]);
      }
      _syncRowPendingState(grpEl);
    }
  }

  if (gateEl) {
    const effProv = provEl
      ? String(provEl.value || '').trim().toLowerCase()
      : String(state.settings?.provider || state.status?.provider || 'nordvpn').trim().toLowerCase();
    const isCustom = ['custom', 'manual', 'static'].includes(effProv);
    const curGroup = grpEl
      ? String(grpEl.value || 'standard').trim().toLowerCase()
      : String(state.settings?.server_group || 'standard').trim().toLowerCase();
    const prevGate = String(gateEl.value || '');
    const prevEffProv = String(gateEl.dataset.gateProv || '').trim().toLowerCase();
    const allowedModes = syncGateModeSelectOptions(gateEl, effProv, curGroup, prevGate, 'settings');
    let nextGate = prevGate;
    if (isCustom) {
      nextGate = 'custom';
    } else if (prevGate === 'custom' && ((prevEffProv && prevEffProv !== effProv) || changedEl === provEl)) {
      nextGate = allowedModes[0];
    } else if (!allowedModes.includes(prevGate)) {
      nextGate = allowedModes[0];
    }
    gateEl.value = nextGate;
    gateEl.dataset.gateProv = effProv;
    const gateDescEl = root.querySelector('#settings-gateselect-desc');
    if (gateDescEl) {
      gateDescEl.textContent = getGateSelectModeDesc(effProv, curGroup);
    }
    _syncRowPendingState(gateEl);
  }

  const dnsModeEl = root.querySelector('#set-DNS_MODE');
  const dnsCustEl = root.querySelector('#set-DNS_CUSTOM');
  if (dnsModeEl && dnsCustEl) {
    dnsCustEl.classList.toggle('input-companion-inactive', dnsModeEl.value !== 'custom' && !dnsCustEl.value.trim());
  }
  const shModeEl = root.querySelector('#set-DNS_SHIELD_MODE');
  const shUrlEl = root.querySelector('#set-DNS_SHIELD_URL');
  if (shModeEl && shUrlEl) {
    shUrlEl.classList.toggle('input-companion-inactive', shModeEl.value !== 'custom' && !shUrlEl.value.trim());
  }
}

export function updateFullPageUnsavedBar() {
  const existingBar = document.getElementById('fullpage-unsaved-bar');
  const route = String(state.currentRoute || '');
  const isBatchRoute = (route === 'settings' || route === 'maintenance');
  const blocked = !isBatchRoute || Boolean(state.cardPopup?.active) || Boolean(state.auth?.visible) || !ubus.isAuthenticated || isCoverModeLocked();
  if (blocked) {
    existingBar?.remove();
    return 0;
  }
  const contentArea = document.getElementById('content-area');
  if (!contentArea) {
    existingBar?.remove();
    return 0;
  }
  const countDomDirty = () => Array.from(contentArea.querySelectorAll('.input-unsaved')).filter(el => {
    if (el.disabled || !el.hasAttribute('data-initial-val')) return false;
    const isCfg = Boolean(el.closest('.setting-row, .field-state-recommended, .field-state-will-change, .field-state-pending') || el.hasAttribute('data-key') || el.hasAttribute('data-popup-setting'));
    if (!isCfg) return false;
    const cv = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '');
    return cv.trim() !== String(el.getAttribute('data-initial-val') ?? '').trim();
  }).length;

  let count = 0;
  if (typeof window.collectDirtyCardMutations === 'function') {
    const res = window.collectDirtyCardMutations('__fullpage__', contentArea);
    if (res && Array.isArray(res.actions) && res.actions.length > 0) {
      count = res.actions.length;
    } else if (res && typeof res.count === 'number' && res.count > 0) {
      count = res.count;
    } else if (res && res.isDirty) {
      count = countDomDirty() || 1;
    } else {
      count = countDomDirty();
    }
  } else {
    count = countDomDirty();
  }

  if (count <= 0) {
    existingBar?.remove();
    return 0;
  }

  const msg = `🔵 ${count} unsaved change${count === 1 ? '' : 's'}`;
  if (existingBar) {
    const statusEl = existingBar.querySelector('.fullpage-unsaved-status');
    if (statusEl) statusEl.textContent = msg;
    return count;
  }

  const bar = document.createElement('div');
  bar.id = 'fullpage-unsaved-bar';
  bar.setAttribute('role', 'region');
  bar.setAttribute('aria-label', 'Unsaved configuration changes');
  bar.innerHTML = `
    <div class="fullpage-unsaved-status">${escapeHtml(msg)}</div>
    <div class="fullpage-unsaved-actions">
      <button type="button" class="hud-toggle-btn btn-unsaved-discard" onclick="window.discardFullPageUnsavedChanges()">✕ Discard</button>
      <button type="button" class="hud-toggle-btn btn-unsaved-save" onclick="window.saveFullPageUnsavedChanges()">💾 Save Changes</button>
    </div>
  `;
  document.body.appendChild(bar);
  return count;
}

export function discardFullPageUnsavedChanges() {
  _clearFullPageDirtyQuietly();
  showToast('Unsaved changes discarded.', 'info');
}

export async function saveFullPageUnsavedChanges() {
  const contentArea = document.getElementById('content-area');
  if (!contentArea) return false;
  let ok = true;
  if (typeof window.commitStagedMutations === 'function') {
    ok = await window.commitStagedMutations('__fullpage__', contentArea);
  } else {
    const mutations = typeof window.collectDirtyCardMutations === 'function'
      ? window.collectDirtyCardMutations('__fullpage__', contentArea)
      : null;
    if (mutations?.actions?.length) {
      for (const fn of mutations.actions) {
        const res = await fn();
        if (res === false || (res && typeof res === 'object' && res.ok === false)) ok = false;
      }
    } else {
      ok = false;
      showToast('Batch save engine is unavailable — open the card popup and click "✓ OK (Save & Close)" to save.', 'warning');
    }
  }
  if (ok !== false) {
    document.getElementById('fullpage-unsaved-bar')?.remove();
    await Promise.all([
      fetchRouteData(state.currentRoute || 'settings', { silent: true }).catch(() => {}),
      refreshTelemetry({ force: true }).catch(() => {})
    ]);
    renderApp();
  }
  updateFullPageUnsavedBar();
  return ok !== false;
}

export function handleStagedControlChange(el) {
  const popupModal = document.getElementById('card-popup-modal') || document.getElementById('card-popup-backdrop');
  const inPopup = Boolean(state.cardPopup?.active && popupModal && (!el || popupModal.contains(el)));
  const scope = inPopup
    ? popupModal
    : (el?.closest?.('#content-area') || document.getElementById('content-area') || document);
  syncDependentProviderControls(scope, el);
  window.applyCockpitInputBorderStates?.(scope);
  // Re-assert dependent companion inactive & dirty states after global border pass
  const dnsModeEl = scope.querySelector('#set-DNS_MODE');
  const dnsCustEl = scope.querySelector('#set-DNS_CUSTOM');
  if (dnsModeEl && dnsCustEl) {
    dnsCustEl.classList.toggle('input-companion-inactive', dnsModeEl.value !== 'custom' && !dnsCustEl.value.trim());
  }
  const shModeEl = scope.querySelector('#set-DNS_SHIELD_MODE');
  const shUrlEl = scope.querySelector('#set-DNS_SHIELD_URL');
  if (shModeEl && shUrlEl) {
    shUrlEl.classList.toggle('input-companion-inactive', shModeEl.value !== 'custom' && !shUrlEl.value.trim());
  }
  if (el) _syncRowPendingState(el);
  if (inPopup) {
    const cardId = state.cardPopup?.cardId || '';
    if (typeof window.updatePopupStagedBadge === 'function') {
      window.updatePopupStagedBadge(cardId, popupModal);
    } else if (typeof window.updateCardPopupStagedBadge === 'function') {
      window.updateCardPopupStagedBadge(cardId, popupModal);
    }
  } else {
    updateFullPageUnsavedBar();
  }
}

export function bindSettingsHandlers(rootEl = document) {
  const ksEl = rootEl.querySelector('#btn-settings-ks') || getActiveEl('btn-settings-ks');
  if (ksEl && ksEl.tagName !== 'SELECT') {
    ksEl.addEventListener('click', toggleKillSwitch);
  }
  (rootEl.querySelector('#select-settings-gateselect') || getActiveEl('select-settings-gateselect'))?.addEventListener('change', (e) => handleStagedControlChange(e.target));
  rootEl.querySelectorAll('.btn-save-setting').forEach(btn => {
    btn.addEventListener('click', () => {
      const key = btn.getAttribute('data-key');
      const inputEl = rootEl.querySelector(`#set-${key}`) || getActiveEl(`set-${key}`);
      applySetting(key, inputEl?.value ?? '');
    });
  });
  rootEl.querySelectorAll('select.setting-sel').forEach(s => {
    s.addEventListener('change', () => handleStagedControlChange(s));
  });
  (rootEl.querySelector('#btn-save-dns') || getActiveEl('btn-save-dns'))?.addEventListener('click', () => {
    const mode = (rootEl.querySelector('#set-DNS_MODE') || getActiveEl('set-DNS_MODE'))?.value;
    const custom = (rootEl.querySelector('#set-DNS_CUSTOM') || getActiveEl('set-DNS_CUSTOM'))?.value.trim();
    applySetting('DNS', mode === 'custom' ? `custom:${custom}` : mode);
  });
  (rootEl.querySelector('#set-DNS_MODE') || getActiveEl('set-DNS_MODE'))?.addEventListener('change', (e) => {
    const custInp = rootEl.querySelector('#set-DNS_CUSTOM') || getActiveEl('set-DNS_CUSTOM');
    if (custInp) {
      custInp.classList.toggle('input-companion-inactive', e.target.value !== 'custom' && !custInp.value.trim());
    }
    handleStagedControlChange(e.target);
  });
  (rootEl.querySelector('#set-DNS_SHIELD_MODE') || getActiveEl('set-DNS_SHIELD_MODE'))?.addEventListener('change', (e) => {
    const urlInp = rootEl.querySelector('#set-DNS_SHIELD_URL') || getActiveEl('set-DNS_SHIELD_URL');
    if (urlInp) {
      urlInp.classList.toggle('input-companion-inactive', e.target.value !== 'custom' && !urlInp.value.trim());
    }
    handleStagedControlChange(e.target);
  });
  rootEl.querySelectorAll('.setting-row input.cockpit-input, .setting-row select.cockpit-select, #pf-target-ip, #pf-target-port, #alias-name, #alias-cc, #alias-city').forEach(inp => {
    if (!inp.hasAttribute('data-initial-val')) {
      inp.setAttribute('data-initial-val', inp.value ?? '');
    }
    const updateDirtyState = () => {
      if (inp.id === 'set-DNS_CUSTOM' || inp.id === 'set-DNS_SHIELD_URL') {
        const modeId = inp.id === 'set-DNS_CUSTOM' ? 'set-DNS_MODE' : 'set-DNS_SHIELD_MODE';
        const modeEl = rootEl.querySelector(`#${modeId}`) || getActiveEl(modeId);
        inp.classList.toggle('input-companion-inactive', modeEl?.value !== 'custom' && !(inp.value ?? '').trim());
      }
      _syncRowPendingState(inp);
      if (inp.id !== 'settings-core-proto-sel' && inp.id !== 'select-settings-gateselect' && inp.id !== 'set-DNS_MODE' && inp.id !== 'set-DNS_SHIELD_MODE' && !inp.classList.contains('setting-sel')) {
        handleStagedControlChange(inp);
      }
    };
    inp.addEventListener('input', updateDirtyState);
    inp.addEventListener('change', updateDirtyState);
  });
}

// ---------------------------------------------------------------------------
// Warm Standby Pin / Unpin & Advanced Settings Card
// ---------------------------------------------------------------------------
export async function pinStandbyServer(target, ip = '', pubkey = '', port = '', inputEl = null) {
  const v = validateFieldValue('standby_target', target, { required: true, label: 'Warm Standby Pin Target' });
  if (!v.ok) {
    markInputInvalid(inputEl || getActiveEl('set-STANDBY_PIN_INPUT'), v.error);
    return false;
  }
  const clean = v.value;
  const prevSb = state.settings?.standby || {};
  const wasPinned = !!prevSb.pinned;
  const prevTarget = prevSb.pin_target || '';

  showFlightProgressModal('Pinning Warm Standby Gate...', `Resolving standby endpoint & public key for ${clean} — please wait...`, 60);
  try {
    const res = await callRpc('pinStandby', { target: clean, ip, pubkey, port: String(port || '') });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        recordPopupUndo('Revert Warm Standby Pin', () =>
          wasPinned && prevTarget ? callRpc('pinStandby', { target: prevTarget }) : callRpc('unpinStandby')
        );
      }
      showToast(res.message || `📌 Pinned ${res.host || clean} as Warm Standby!`, 'success');
      await Promise.all([
        fetchRouteData(state.currentRoute, { silent: true }),
        (state.currentRoute !== 'maintenance' && state.cardPopup?.active) ? fetchRouteData('maintenance', { silent: true }) : Promise.resolve(),
        (state.currentRoute !== 'settings') ? callRpc('getSettings').then(sRes => { if (sRes) state.settings = sRes; }).catch(() => null) : Promise.resolve(),
        refreshTelemetry({ force: true })
      ]);
      renderContentArea();
      return true;
    } else {
      if (res?.status !== 'busy') {
        markInputInvalid(inputEl || getActiveEl('set-STANDBY_PIN_INPUT'), res?.message || 'Could not pin standby server.');
      }
      return false;
    }
  } catch (e) {
    showToast('Failed to pin standby: ' + e.message, 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.pinStandbyServer = pinStandbyServer;

export function pinStandbyFromInput(inputId) {
  const el = getActiveEl(inputId);
  const val = el?.value.trim() || '';
  return pinStandbyServer(val, '', '', '', el);
}
window.pinStandbyFromInput = pinStandbyFromInput;

export function onStandbyPickerStageChange(el, customRowId = '', inputId = '') {
  const val = String(el?.value ?? '');
  const customRow = customRowId ? getActiveEl(customRowId) : null;
  if (val === '__custom__') {
    if (customRow) customRow.style.display = 'flex';
    const inp = inputId ? getActiveEl(inputId) : null;
    if (inp) setTimeout(() => inp.focus(), 30);
  } else if (customRow) {
    customRow.style.display = 'none';
  }
  handleStagedControlChange(el);
}
window.onStandbyPickerStageChange = onStandbyPickerStageChange;

export function onStandbyPickerChange(val, customRowId = '', inputId = '') {
  const customRow = customRowId ? getActiveEl(customRowId) : null;
  if (val === '__custom__') {
    if (customRow) customRow.style.display = 'flex';
    const inp = inputId ? getActiveEl(inputId) : null;
    if (inp) setTimeout(() => inp.focus(), 30);
    return;
  }
  if (customRow) customRow.style.display = 'none';
  if (val === '__auto__' || !val) {
    return unpinStandbyServer();
  }
  return pinStandbyServer(val);
}
window.onStandbyPickerChange = onStandbyPickerChange;

export async function unpinStandbyServer() {
  const prevSb = state.settings?.standby || {};
  const prevTarget = prevSb.pin_target || '';
  showFlightProgressModal('Restoring Auto-Follow Standby...', 'Selecting optimal mode-aware Warm Standby gate — please wait...', 60);
  try {
    const res = await callRpc('unpinStandby');
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && prevTarget) {
        recordPopupUndo(`Re-pin Warm Standby to ${prevTarget}`, () => callRpc('pinStandby', { target: prevTarget }));
      }
      showToast(res.message || '🔓 Warm Standby returned to Auto-Follow mode.', 'info');
      await Promise.all([
        fetchRouteData(state.currentRoute, { silent: true }),
        (state.currentRoute !== 'maintenance' && state.cardPopup?.active) ? fetchRouteData('maintenance', { silent: true }) : Promise.resolve(),
        (state.currentRoute !== 'settings') ? callRpc('getSettings').then(sRes => { if (sRes) state.settings = sRes; }).catch(() => null) : Promise.resolve(),
        refreshTelemetry({ force: true })
      ]);
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not unpin standby.', 'error');
    }
  } catch (e) {
    showToast('Failed to unpin standby: ' + e.message, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.unpinStandbyServer = unpinStandbyServer;

export function renderAdvancedSettingsCard(inPopup = false) {
  const S = (state.settings && state.settings.status === 'ok') ? state.settings : null;
  if (!S) return '';
  const A = S.advanced || {};
  const cpuCores = Number(state.status?.cpu_cores || state.settings?.cpu_cores || A.cpu_cores || 1);
  const isMultiCore = cpuCores >= 2;
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === 'settings-advanced'));
  const open = isPopup || getRouteActiveSection('settings') === 'settings-sec-advanced' || isCardOpen('settings-advanced');
  const activeOverrides = [
    Boolean(A.wg_endpoint_port),
    Boolean(A.wg_listen_port),
    Boolean(A.wg_fwmark),
    Boolean(A.allowed_ips_override),
    A.route_allowed_ips === false,
    Boolean(A.wg_preshared_key_set),
    Boolean(A.wg_metric),
    Boolean(A.wg_nohostroute),
    Boolean(A.dns_hijack),
    Boolean(A.block_dot_doh),
    Boolean(A.block_quic),
    A.mtu_fix === false,
    Number(A.ttl_spoof || 0) > 0,
    Boolean(A.doh_bootstrap || S.doh_bootstrap || state.status?.doh_bootstrap),
    Boolean(A.external_transport_iface || S.external_transport_iface),
    Number(A.handshake_timeout ?? COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT) !== COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT,
    A.endpoint_watchdog === false,
    Boolean(A.rotate_schedule && A.rotate_schedule !== 'off'),
    Boolean(A.key_rotate_schedule && A.key_rotate_schedule !== 'off'),
    Number(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS) !== COCKPIT_DEFAULTS.STREAM_GUARD_KBPS,
    Number(A.flow_offloading || 0) !== 0,
    isMultiCore ? !A.packet_steering : false,
    A.syslog_mirror === false,
    Boolean(A.hook_post_up),
    Boolean(A.hook_post_down),
    Boolean(A.hook_port_change)
  ].filter(Boolean).length;

  const detectAdvCustom = (control) => {
    const c = String(control || '');
    if (c.includes('id="set-WG_ENDPOINT_PORT"')) return Boolean(A.wg_endpoint_port);
    if (c.includes('id="set-WG_LISTEN_PORT"')) return Boolean(A.wg_listen_port);
    if (c.includes('id="set-WG_FWMARK"')) return Boolean(A.wg_fwmark);
    if (c.includes('id="set-ALLOWED_IPS_OVERRIDE"')) return Boolean(A.allowed_ips_override);
    if (c.includes('data-staged-toggle="ROUTE_ALLOWED_IPS"') || c.includes("applySetting('ROUTE_ALLOWED_IPS'")) return A.route_allowed_ips === false;
    if (c.includes('id="set-WG_PRESHARED_KEY"')) return Boolean(A.wg_preshared_key_set);
    if (c.includes('id="set-WG_METRIC"')) return Boolean(A.wg_metric);
    if (c.includes('data-staged-toggle="WG_NOHOSTROUTE"') || c.includes("applySetting('WG_NOHOSTROUTE'")) return Boolean(A.wg_nohostroute);
    if (c.includes('id="set-MTU_FIX"')) return A.mtu_fix === false;
    if (c.includes('id="set-TTL_SPOOF"')) return Number(A.ttl_spoof || 0) > 0;
    if (c.includes('id="set-EXTERNAL_TRANSPORT_IFACE"')) return Boolean(A.external_transport_iface || S.external_transport_iface);
    if (c.includes('id="set-HANDSHAKE_TIMEOUT"')) return Number(A.handshake_timeout ?? COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT) !== COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT;
    if (c.includes('data-staged-toggle="ENDPOINT_WATCHDOG"') || c.includes("applySetting('ENDPOINT_WATCHDOG'")) return A.endpoint_watchdog === false;
    if (c.includes('data-key="ROTATE_SCHEDULE"')) return Boolean(A.rotate_schedule && A.rotate_schedule !== 'off');
    if (c.includes('data-key="KEY_ROTATE_SCHEDULE"')) return Boolean(A.key_rotate_schedule && A.key_rotate_schedule !== 'off');
    if (c.includes('id="set-STREAM_GUARD_KBPS"')) return Number(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS) !== COCKPIT_DEFAULTS.STREAM_GUARD_KBPS;
    if (c.includes('data-key="FLOW_OFFLOADING"')) return Number(A.flow_offloading || 0) !== 0;
    if (c.includes('data-staged-toggle="PACKET_STEERING"') || c.includes("applySetting('PACKET_STEERING'")) return isMultiCore ? !A.packet_steering : false;
    if (c.includes('data-staged-toggle="SYSLOG_MIRROR"') || c.includes("applySetting('SYSLOG_MIRROR'")) return A.syslog_mirror === false;
    if (c.includes('id="set-HOOK_POST_UP"')) return Boolean(A.hook_post_up);
    if (c.includes('id="set-HOOK_POST_DOWN"')) return Boolean(A.hook_post_down);
    if (c.includes('id="set-HOOK_PORT_CHANGE"')) return Boolean(A.hook_port_change);
    return false;
  };

  const advRow = (title, desc, control) =>
    renderSettingRowHtml(title, desc, control, detectAdvCustom(control), '', true);

  const advLegendHtml = renderInputBorderKeyHtml('margin-top: 6px;');

  return `
    <div ${isPopup ? '' : 'id="settings-advanced" '}data-card-id="settings-advanced" class="card" style="margin-top: ${isPopup ? '0' : '20px'}; margin-bottom: ${isPopup ? '0' : '20px'}; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
      ${isPopup ? `
      <div class="card-header" style="flex-wrap: wrap; align-items: center; justify-content: flex-end; gap: 8px; padding: 6px 0 10px 0;" onclick="event.stopPropagation();">
        <span class="${activeOverrides > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">
          ${activeOverrides > 0 ? `🟢 ${activeOverrides} CUSTOM OVERRIDE${activeOverrides === 1 ? '' : 'S'}` : 'UCI-PERSISTENT • SAFE DEFAULTS'}
        </span>
        <button type="button" class="hud-toggle-btn" onclick="window.applySetting('RESET_ADVANCED', '1')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.4); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">
          ↩️ Reset Advanced to Defaults
        </button>
      </div>
      ` : `
      <div class="card-header" role="button" tabindex="0" style="flex-wrap: wrap; align-items: flex-start; gap: 10px 12px; cursor: pointer;" onclick="window.toggleCard('settings-advanced')">
        <div style="flex: 1 1 100%; display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; min-width: 0;">
          <div style="flex: 1 1 auto; min-width: 0;">
            <div class="card-title">
              <span>🔬</span> Advanced VPN &amp; Kernel Avionics
              <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('settings-advanced')" title="Learn about Advanced VPN &amp; Kernel Avionics">ℹ️ Help</button>
              ${renderRelatedMenuBtn('settings-advanced')}
              <span class="${activeOverrides > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;" onclick="event.stopPropagation();">
                ${activeOverrides > 0 ? `🟢 ${activeOverrides} CUSTOM OVERRIDE${activeOverrides === 1 ? '' : 'S'}` : 'UCI-PERSISTENT • SAFE DEFAULTS'}
              </span>
            </div>
            <div class="u-card-sub">
              Fine-tune VPN tunnel ports, fwmark, metric, PSK, Port 53 DNS Hijack, DoT/DoH &amp; QUIC Shield, TTL Spoofing, and Stream Guard
            </div>
          </div>
          <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('settings-advanced')">
            ${open ? '▲ Collapse' : '▼ Expand'}
          </button>
        </div>
        ${open ? `
          <div class="u-flex-center-wrap" style="flex: 1 1 100%; justify-content: flex-end; margin-left: 0; gap: 8px;" onclick="event.stopPropagation();">
            <button class="hud-toggle-btn" onclick="window.applySetting('RESET_ADVANCED', '1')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.4); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">
              ↩️ Reset Advanced to Defaults
            </button>
          </div>
        ` : ''}
      </div>
      `}

      ${!open ? '' : `
        <div style="padding: 0 0 8px 0;">
          ${advLegendHtml}
          <div style="padding: 6px 0 8px 0; border-bottom: 1px solid var(--border-subtle); font-size: 11.5px; color: var(--accent-cyan); font-weight: 800; text-transform: uppercase; letter-spacing: 0.5px;">
            Tunnel Interface, Protocol, Port &amp; Routing Overrides
          </div>
          <div id="adv-row-interface-ip" class="card-row setting-row" style="flex-wrap: wrap;">
            <div style="min-width: 0; flex: 1 1 240px;">
              <strong>Active Tunnel Interface &amp; Assigned IP</strong>
              <div style="font-size: 12px; color: var(--text-dim); margin-top: 2px;">Live Linux kernel tunnel interface and internal VPN IPv4 address assigned by your provider or profile.</div>
            </div>
            <div class="setting-control" style="margin-left: auto; flex-shrink: 1; display: flex; gap: 8px; align-items: center; flex-wrap: wrap; justify-content: flex-end; max-width: 100%;">
              <span class="${state.status.connected ? 'badge-pass' : 'badge-neutral'}" style="font-family: var(--font-mono); font-size: 12px; padding: 5px 10px;">${escapeHtml(state.status.interface || S.interface_effective || S.interface || COCKPIT_DEFAULTS.INTERFACE)} • ${escapeHtml(state.status.connected ? (state.status.internal_ip || 'Assigned') : 'Unassigned (Not Connected)')}</span>
              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network', '#set-INTERFACE')" style="font-size: 11.5px; padding: 5px 10px; color: var(--accent-cyan);">⚙️ Edit Interface</button>
            </div>
          </div>
          ${advRow(
            'Remote Endpoint UDP Port Override (WG_ENDPOINT_PORT)',
            `Force a custom remote UDP port (e.g. ${COCKPIT_DEFAULTS.WG_PORT}, ${COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT}, 53) if your ISP, hotel, or workplace throttles standard port ${COCKPIT_DEFAULTS.WG_PORT}. Leave blank for auto.`,
            `<input id="set-WG_ENDPOINT_PORT" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.wg_endpoint_port || '')}" data-initial-val="${escapeHtml(A.wg_endpoint_port || '')}" placeholder="auto (${COCKPIT_DEFAULTS.WG_PORT})" style="width: 130px; font-family: var(--font-mono);">`
          )}
          ${advRow(
            'Local Tunnel Listen Port (WG_LISTEN_PORT)',
            'Pin the local UDP listen port on your router (1024–65535) instead of a dynamic ephemeral port. Leave blank for auto.',
            `<input id="set-WG_LISTEN_PORT" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.wg_listen_port || '')}" data-initial-val="${escapeHtml(A.wg_listen_port || '')}" placeholder="auto (dynamic)" style="width: 130px; font-family: var(--font-mono);">`
          )}
          ${advRow(
            'Tunnel Firewall Mark (WG_FWMARK)',
            'Optional hex (e.g. 0xca6c) or decimal (0–4294967295) packet mark applied to outbound encrypted tunnel UDP packets for custom routing rules. Leave blank for auto.',
            `<input id="set-WG_FWMARK" aria-label="Tunnel Firewall Mark" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.wg_fwmark || '')}" data-initial-val="${escapeHtml(A.wg_fwmark || '')}" placeholder="none" style="width: 130px; font-family: var(--font-mono);">`
          )}
          ${advRow(
            'Peer AllowedIPs Override (ALLOWED_IPS_OVERRIDE)',
            'Override the peer AllowedIPs routing selector (default 0.0.0.0/0). Useful for site-to-site or custom subnet routing.',
            `<input id="set-ALLOWED_IPS_OVERRIDE" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.allowed_ips_override || '')}" data-initial-val="${escapeHtml(A.allowed_ips_override || '')}" placeholder="auto (0.0.0.0/0)" style="width: 180px; font-family: var(--font-mono);">`
          )}
          ${(() => {
            const live = A.route_allowed_ips === false ? '0' : '1';
            const val = _getStagedToggleVal('ROUTE_ALLOWED_IPS', live);
            const meta = _getStagedToggleMeta('ROUTE_ALLOWED_IPS', val);
            return advRow(
              'Auto-Route AllowedIPs (route_allowed_ips)',
              'Automatically install kernel routes for peer AllowedIPs when bringing up the tunnel (disable only for manual routing tables).',
              `<button type="button" id="set-ROUTE_ALLOWED_IPS" data-staged-toggle="ROUTE_ALLOWED_IPS" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'ROUTE_ALLOWED_IPS')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${advRow(
            'Outbound Post-Quantum PresharedKey (WG_PRESHARED_KEY)',
            'Optional 44-character base64 symmetric PresharedKey (PSK) added to the WireGuard handshake for post-quantum resistance. Stored with zero-exposure protection.',
            `<div class="u-flex-wrap-gap6">
              <span class="${A.wg_preshared_key_set ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">
                ${A.wg_preshared_key_set ? '🟢 PSK VALIDATED' : '⚪ NONE'}
              </span>
              <div class="secret-input-wrap" style="flex: 0 1 205px;">
                <input id="set-WG_PRESHARED_KEY" data-secret-protected="1" class="cockpit-input setting-text secret-protected-input${A.wg_preshared_key_set ? '' : ' input-companion-inactive'}" type="password" value="" data-initial-val="" placeholder="${A.wg_preshared_key_set ? '•••••••• (Configured)' : '44-char base64 PSK'}" style="width: 100%; font-family: var(--font-mono);">
                <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('set-WG_PRESHARED_KEY', this)" title="Show / Hide PSK (Copy & Right-Click Disabled)">👁️</button>
              </div>
              ${A.wg_preshared_key_set ? `<button class="hud-toggle-btn" onclick="window.applySetting('WG_PRESHARED_KEY', 'clear')" style="color: var(--status-coral); font-size: 11px;">Clear</button>` : ''}
            </div>`
          )}
          ${advRow(
            'Tunnel Interface Route Metric (WG_METRIC)',
            'Optional OpenWrt UCI route metric (0–65535) for Multi-WAN (mwan3) or secondary backup tunnel prioritization. Leave blank for auto.',
            `<input id="set-WG_METRIC" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.wg_metric || '')}" data-initial-val="${escapeHtml(A.wg_metric || '')}" placeholder="auto (5)" style="width: 110px; font-family: var(--font-mono);">`
          )}
          ${(() => {
            const live = A.wg_nohostroute ? '1' : '0';
            const val = _getStagedToggleVal('WG_NOHOSTROUTE', live);
            const meta = _getStagedToggleMeta('WG_NOHOSTROUTE', val);
            return advRow(
              'Suppress Endpoint Host /32 Route (nohostroute)',
              'Standard: OpenWrt adds a direct WAN route to the VPN server IP. Suppressed: Prevents this automatic route (only needed for advanced Multi-WAN / mwan3 setups).',
              `<button type="button" id="set-WG_NOHOSTROUTE" data-staged-toggle="WG_NOHOSTROUTE" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'WG_NOHOSTROUTE')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}

          <div class="u-section-divider">
            Firewall, DNS Shield &amp; ISP Anti-Throttling
          </div>
          ${(() => {
            const live = A.dns_hijack ? '1' : '0';
            const val = _getStagedToggleVal('DNS_HIJACK', live);
            const meta = _getStagedToggleMeta('DNS_HIJACK', val);
            return advRow(
              'Force Router VPN DNS (Port 53 Hijack / Intercept)',
              'Redirects LAN devices that hardcode external DNS (such as smart TVs, streaming sticks, or media players querying 8.8.8.8:53) back into your encrypted VPN DNS.',
              `<button type="button" id="set-DNS_HIJACK" data-staged-toggle="DNS_HIJACK" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'DNS_HIJACK')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${(() => {
            const live = A.block_dot_doh ? '1' : '0';
            const val = _getStagedToggleVal('BLOCK_DOT_DOH', live);
            const meta = _getStagedToggleMeta('BLOCK_DOT_DOH', val);
            return advRow(
              'Encrypted DNS & Browser Bypass Shield (DoT Port 853 + DoH / Private Relay Canary)',
              'Blocks outbound DNS-over-TLS (Port 853) and configures dnsmasq NXDOMAIN canary domains for browser DoH and OS private relay services so devices use your VPN DNS.',
              `<button type="button" id="set-BLOCK_DOT_DOH" data-staged-toggle="BLOCK_DOT_DOH" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'BLOCK_DOT_DOH')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${(() => {
            const live = A.block_quic ? '1' : '0';
            const val = _getStagedToggleVal('BLOCK_QUIC', live);
            const meta = _getStagedToggleMeta('BLOCK_QUIC', val);
            return advRow(
              'Block Outbound QUIC / HTTP/3 (UDP Port 443)',
              'Rejects outbound UDP Port 443 from LAN so browsers and streaming apps smoothly fall back to standard TCP/TLS 443 (where TCP MSS Clamping and 8 MB buffers apply).',
              `<button type="button" id="set-BLOCK_QUIC" data-staged-toggle="BLOCK_QUIC" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'BLOCK_QUIC')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${(() => {
            const live = A.mtu_fix === false ? '0' : '1';
            const val = _getStagedToggleVal('MTU_FIX', live);
            const meta = _getStagedToggleMeta('MTU_FIX', val);
            return advRow(
              'TCP MSS Clamping (mtu_fix)',
              'Automatically clamps TCP Maximum Segment Size to match VPN tunnel path MTU and prevent packet fragmentation.',
              `<button type="button" id="set-MTU_FIX" data-staged-toggle="MTU_FIX" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'MTU_FIX')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${advRow(
            'Outbound TTL / Hop-Limit Spoofing (5G / LTE Hotspot Anti-Throttle)',
            'Normalizes outbound packet TTL (choose TTL=65 to bypass cellular hotspot or 5G/LTE fixed-wireless carrier tethering throttles).',
            `<select id="set-TTL_SPOOF" aria-label="Outbound TTL Spoofing" class="cockpit-select setting-sel" data-key="TTL_SPOOF" data-initial-val="${escapeHtml(String(Number(A.ttl_spoof || 0)))}">
              <option value="0" ${!A.ttl_spoof ? 'selected' : ''}>⚪ Off (Native Hop Count)</option>
              <option value="64" ${Number(A.ttl_spoof) === 64 ? 'selected' : ''}>🛡️ TTL = 64 (Standard Linux / Android)</option>
              <option value="65" ${Number(A.ttl_spoof) === 65 ? 'selected' : ''}>📱 TTL = 65 (Tethered Hotspot Bypass)</option>
              <option value="128" ${Number(A.ttl_spoof) === 128 ? 'selected' : ''}>💻 TTL = 128 (Windows Profile)</option>
            </select>`
          )}
          ${(() => {
            const live = (A.doh_bootstrap || S.doh_bootstrap || state.status?.doh_bootstrap) ? '1' : '0';
            const val = _getStagedToggleVal('DOH_BOOTSTRAP', live);
            const meta = _getStagedToggleMeta('DOH_BOOTSTRAP', val);
            return advRow(
              'Encrypted DoH Bootstrap Resolver (DOH_BOOTSTRAP)',
              'Resolves VPN provider API and server hostnames over raw-IP HTTPS DNS-over-HTTPS (1.1.1.1 / 8.8.8.8 / 9.9.9.9:5053) when ISP UDP port 53 DNS is poisoned or blocked.',
              `<button type="button" id="set-DOH_BOOTSTRAP" data-staged-toggle="DOH_BOOTSTRAP" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'DOH_BOOTSTRAP')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${advRow(
            'External Pluggable Transport / Proxy TUN Interface (EXTERNAL_TRANSPORT_IFACE)',
            'Optional custom TUN interface (e.g. tun2socks0, xray0, singtun0) created by an external Shadowsocks / VLESS / Xray / sing-box transport so WGOPilot binds its Kill Switch and Split-Tunnel rules to it.',
            `<input id="set-EXTERNAL_TRANSPORT_IFACE" class="cockpit-input setting-text" type="text" value="${escapeHtml(A.external_transport_iface || S.external_transport_iface || '')}" data-initial-val="${escapeHtml(A.external_transport_iface || S.external_transport_iface || '')}" placeholder="none (e.g. xray0, tun2socks0)" style="width: 190px; font-family: var(--font-mono);">`
          )}

          <div class="u-section-divider">
            Autopilot &amp; Hardware Offload Tuning
          </div>
          ${advRow(
            'Handshake Stale Timeout (HANDSHAKE_TIMEOUT)',
            `Seconds without a WireGuard peer handshake before Autopilot declares a tunnel stall and swaps to Warm Standby (60–600s, default ${COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT}s).`,
            `<input id="set-HANDSHAKE_TIMEOUT" class="cockpit-input setting-num" type="number" min="60" max="600" value="${escapeHtml(A.handshake_timeout ?? COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT)}" data-initial-val="${escapeHtml(A.handshake_timeout ?? COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT)}">`
          )}
          ${(() => {
            const live = A.endpoint_watchdog === false ? '0' : '1';
            const val = _getStagedToggleVal('ENDPOINT_WATCHDOG', live);
            const meta = _getStagedToggleMeta('ENDPOINT_WATCHDOG', val);
            return advRow(
              'Dynamic Endpoint DNS Re-Resolution Autopilot (ENDPOINT_WATCHDOG)',
              'Automatically re-resolves hostname/DDNS endpoints when a handshake goes stale (zero-downtime live kernel peer update) before triggering a full server swap.',
              `<button type="button" id="set-ENDPOINT_WATCHDOG" data-staged-toggle="ENDPOINT_WATCHDOG" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'ENDPOINT_WATCHDOG')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>
              <button class="hud-toggle-btn" onclick="window.syncDdnsEndpointNow()" style="color: var(--accent-cyan); font-weight: 700;" title="Re-resolve active DDNS domain right now">
                🔄 Sync DDNS Now
              </button>`
            );
          })()}
          ${advRow(
            'Scheduled Privacy IP Rotation (ROTATE_SCHEDULE)',
            'Automatically rotates your active tunnel to your Armed Warm Standby gate Daily (24h) or Weekly (7d) while honoring Stream Guard so active streams are never interrupted.',
            `<select id="set-ROTATE_SCHEDULE" aria-label="Scheduled Privacy IP Rotation" class="cockpit-select setting-sel" data-key="ROTATE_SCHEDULE" data-initial-val="${escapeHtml(A.rotate_schedule || 'off')}">
              <option value="off" ${(A.rotate_schedule || 'off') === 'off' ? 'selected' : ''}>⚪ Off (Failover Only)</option>
              <option value="daily" ${A.rotate_schedule === 'daily' ? 'selected' : ''}>🔄 Daily Rotation (Every 24h)</option>
              <option value="weekly" ${A.rotate_schedule === 'weekly' ? 'selected' : ''}>📅 Weekly Rotation (Every 7d)</option>
            </select>`
          )}
          ${advRow(
            'Scheduled Tunnel Key Rotation (KEY_ROTATE_SCHEDULE)',
            `Automatically rotates or stages a fresh Curve25519 keypair Weekly (7d) or Monthly (30d) while archiving previous keys in ${COCKPIT_DEFAULTS.PATHS.KEY_HISTORY_LOG}.`,
            `<select id="set-KEY_ROTATE_SCHEDULE" aria-label="Scheduled Tunnel Key Rotation" class="cockpit-select setting-sel" data-key="KEY_ROTATE_SCHEDULE" data-initial-val="${escapeHtml(A.key_rotate_schedule || 'off')}">
              <option value="off" ${(A.key_rotate_schedule || 'off') === 'off' ? 'selected' : ''}>⚪ Off (Manual Only)</option>
              <option value="weekly" ${A.key_rotate_schedule === 'weekly' ? 'selected' : ''}>🔑 Weekly Key Rotation (7d)</option>
              <option value="monthly" ${A.key_rotate_schedule === 'monthly' ? 'selected' : ''}>🗓️ Monthly Key Rotation (30d)</option>
            </select>
            <button class="hud-toggle-btn" onclick="window.rotateKeysNowUI()" style="color: var(--accent-cyan); font-weight: 700;" title="Rotate or stage a fresh Curve25519 keypair right now">
              ⚡ Rotate Now
            </button>`
          )}
          ${advRow(
            'Active Stream Guard Threshold (STREAM_GUARD_KBPS)',
            `Throughput threshold in KB/s (default ${COCKPIT_DEFAULTS.STREAM_GUARD_KBPS} KB/s = 1.5 MB/s) above which Autopilot delays high-load server switches so it never interrupts an active 4K UHD stream or video call.`,
            `<input id="set-STREAM_GUARD_KBPS" class="cockpit-input setting-num" type="number" min="0" max="100000" value="${escapeHtml(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS)}" data-initial-val="${escapeHtml(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS)}">`
          )}
          ${advRow(
            'Firewall Flow Offloading (flow_offloading)',
            '⚠️ Warning: Software/Hardware flow offloading bypasses Linux policy routing (Table 100). Keep OFF if using Device or Domain Split-Tunneling.',
            `<select id="set-FLOW_OFFLOADING" aria-label="Firewall Flow Offloading" class="cockpit-select setting-sel" data-key="FLOW_OFFLOADING" data-initial-val="${escapeHtml(String(Number(A.flow_offloading || 0)))}">
              <option value="0" ${Number(A.flow_offloading || 0) === 0 ? 'selected' : ''}>🟢 Off (Recommended for Split-Tunneling)</option>
              <option value="1" ${Number(A.flow_offloading || 0) === 1 ? 'selected' : ''}>⚡ Software Flow Offloading</option>
              <option value="2" ${Number(A.flow_offloading || 0) === 2 ? 'selected' : ''}>🚀 Hardware + Software Offloading</option>
            </select>`
          )}
          ${(() => {
            const live = A.packet_steering ? '1' : '0';
            const val = _getStagedToggleVal('PACKET_STEERING', live);
            const meta = _getStagedToggleMeta('PACKET_STEERING', val);
            return advRow(
              'Multi-Core CPU Packet Steering (RPS / XPS + RFS)',
              `Distributes network interrupts, Receive/Transmit Packet Steering, and kernel tunnel encryption across all ${cpuCores} CPU core${cpuCores === 1 ? '' : 's'} (${A.rps_mask || (isMultiCore ? 'All Cores' : 'Single Core')}).`,
              `<button type="button" id="set-PACKET_STEERING" data-staged-toggle="PACKET_STEERING" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'PACKET_STEERING')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}
          ${(() => {
            const live = A.syslog_mirror === false ? '0' : '1';
            const val = _getStagedToggleVal('SYSLOG_MIRROR', live);
            const meta = _getStagedToggleMeta('SYSLOG_MIRROR', val);
            return advRow(
              'Enterprise RFC Syslog Mirroring (SYSLOG_MIRROR)',
              'Mirrors Autopilot failovers, tunnel events, and Inbound Server (WireGuard®) peer changes to native router logread (daemon.wgopilot) for SIEM / Graylog / Syslog-NG collection.',
              `<button type="button" id="set-SYSLOG_MIRROR" data-staged-toggle="SYSLOG_MIRROR" data-initial-val="${live}" data-val="${val}" class="hud-toggle-btn ${meta.cls}${val !== live ? ' input-unsaved' : ''}" onclick="window.toggleStagedSettingBtn(this, 'SYSLOG_MIRROR')" style="color: ${meta.color}; font-weight: 700;">${meta.text}</button>`
            );
          })()}

          <div class="u-section-divider">
            Custom Lifecycle Event Hooks (PostUp / PostDown / PortChange)
          </div>
          ${advRow(
            'PostUp Command / Script Hook (HOOK_POST_UP)',
            `Optional shell command or script path executed asynchronously whenever the outbound VPN tunnel connects (also runs ${COCKPIT_DEFAULTS.PATHS.HOOKS}/post-up.sh if present).`,
            `<input id="set-HOOK_POST_UP" class="cockpit-input" type="text" style="width: min(240px, 100%); max-width: 100%; font-family: var(--font-mono);" placeholder="${COCKPIT_DEFAULTS.PATHS.HOOKS}/post-up.sh" value="${escapeHtml(A.hook_post_up || '')}" data-initial-val="${escapeHtml(A.hook_post_up || '')}">`
          )}
          ${advRow(
            'PostDown Command / Script Hook (HOOK_POST_DOWN)',
            `Optional shell command or script path executed asynchronously when the outbound VPN tunnel disconnects (also runs ${COCKPIT_DEFAULTS.PATHS.HOOKS}/post-down.sh if present).`,
            `<input id="set-HOOK_POST_DOWN" class="cockpit-input" type="text" style="width: min(240px, 100%); max-width: 100%; font-family: var(--font-mono);" placeholder="${COCKPIT_DEFAULTS.PATHS.HOOKS}/post-down.sh" value="${escapeHtml(A.hook_post_down || '')}" data-initial-val="${escapeHtml(A.hook_post_down || '')}">`
          )}
          ${advRow(
            'Port-Forward Change Hook (HOOK_PORT_CHANGE)',
            'Executed when PIA or NAT-PMP assigns a new public port ($WGOPILOT_ARG1 = new port, $WGOPILOT_ARG2 = old port, $WGOPILOT_ARG3 = target LAN IP). Ideal for syncing qBittorrent/Transmission.',
            `<input id="set-HOOK_PORT_CHANGE" class="cockpit-input" type="text" style="width: min(240px, 100%); max-width: 100%; font-family: var(--font-mono);" placeholder="${COCKPIT_DEFAULTS.PATHS.HOOKS}/port-change.sh" value="${escapeHtml(A.hook_port_change || '')}" data-initial-val="${escapeHtml(A.hook_port_change || '')}">`
          )}
        </div>
      `}
    </div>
  `;
}


window.renderContentArea = renderContentArea;
export function renderContentArea() {
  const container = document.getElementById('content-area');
  if (state.auth?.visible || !ubus.isAuthenticated) {
    if (container) container.innerHTML = '';
    document.getElementById('fullpage-unsaved-bar')?.remove();
    return;
  }
  if (!container) return;
  const prevScrollY = Math.max(
    window.scrollY || window.pageYOffset || document.documentElement?.scrollTop || 0,
    state._preserveScrollY || 0,
    state._lastUserScrollY || 0
  );
  const prevPopupScrollTop = document.querySelector('.card-popup-body')?.scrollTop ?? state._preservePopupScrollTop ?? 0;
  const prevContainerH = container.offsetHeight || 0;
  state._isRenderingDom = true;
  if (prevContainerH > 200) {
    container.style.minHeight = `${prevContainerH}px`;
  }

  try {
    if (isCoverModeLocked()) {
      document.getElementById('fullpage-unsaved-bar')?.remove();
      if (state.currentRoute === 'help' || (typeof window !== 'undefined' && window.location.hash.includes('help'))) {
        state.currentRoute = 'cockpit';
        if (typeof window !== 'undefined') window.location.hash = '#/cockpit';
      }
      container.innerHTML = renderCoverDashboardHtml();
      upgradeCockpitIconsInDom(container);
      applyI18nToDom(document.body);
      container.style.minHeight = '';
      if (prevScrollY > 0) window.scrollTo(0, prevScrollY);
      state._isRenderingDom = false;
      return;
    }

    if (!renderPrimaryRouteContent(container)) {
      renderSecondaryRouteContent(container);
    }

    renderGlobalModals(container);

    // Render In-Place Card Popup Modal (if active)
    renderCardPopupModal(container);
    window.applyCockpitInputBorderStates?.(document);
    updateFullPageUnsavedBar();
    upgradeCockpitIconsInDom(container);
    window.applyBrowserTranslateGuards?.(container);
    updateTelemetryUI();
    applyI18nToDom(document.body);
    applyDiscreetModeToDom(document.body);
    container.style.minHeight = '';
    if (!state._fetchingRouteData && isRouteDataReady(state.currentRoute)) {
      notifyPageRenderComplete();
    }

    const popupBody = document.querySelector('.card-popup-body');
    if (popupBody && prevPopupScrollTop > 0) {
      popupBody.scrollTop = prevPopupScrollTop;
    }
    if (prevScrollY > 0) {
      state._ignoreZeroScrollUntil = Date.now() + 350;
      window.scrollTo(0, prevScrollY);
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(() => {
          window.scrollTo(0, prevScrollY);
          const pb = document.querySelector('.card-popup-body');
          if (pb && prevPopupScrollTop > 0) pb.scrollTop = prevPopupScrollTop;
          state._preserveScrollY = prevScrollY;
          state._lastUserScrollY = prevScrollY;
          state._isRenderingDom = false;
        });
      } else {
        state._isRenderingDom = false;
      }
    } else {
      state._isRenderingDom = false;
    }
  } catch (err) {
    console.error('[WGOPilot UI Crash Guard]', err);
    state._isRenderingDom = false;
    state._fetchingRouteData = false;
    container.style.minHeight = '';
    try { hideFlightProgressModal(true); } catch (_) {}
    container.innerHTML = `
      <div class="card" style="margin: 24px auto; max-width: 640px; border-left: 4px solid var(--status-coral); padding: 24px;">
        <div style="display: flex; align-items: center; gap: 12px; margin-bottom: 16px;">
          <span style="font-size: 28px;">⚠️</span>
          <div>
            <h2 style="margin: 0; font-size: 18px; font-weight: 700; color: var(--text-main);">View Rendering Exception Encountered</h2>
            <p style="margin: 4px 0 0; font-size: 12px; color: var(--text-muted);">The cockpit caught an unexpected error while rendering this view and protected the interface.</p>
          </div>
        </div>
        <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: 6px; padding: 12px; font-family: monospace; font-size: 11.5px; color: var(--text-muted, #cbd5e1); margin-bottom: 18px; word-break: break-word; white-space: pre-wrap;">${escapeHtml(err?.stack || err?.message || String(err))}</div>
        <div style="display: flex; gap: 10px; flex-wrap: wrap;">
          <button type="button" class="btn btn-primary" onclick="window.renderApp()" style="display: inline-flex; align-items: center; gap: 6px;">
            <span>🔄</span> Reload View
          </button>
          <button type="button" class="btn btn-secondary" onclick="window.navigate('cockpit')" style="display: inline-flex; align-items: center; gap: 6px;">
            <span>🛫</span> Return to Flight Deck
          </button>
        </div>
      </div>
    `;
    upgradeCockpitIconsInDom(container);
  }
}

// Attached Right-Side Sidebar Flyout Submenu Controller
let _flyoutCloseTimer = null;
let _flyoutDocListenersBound = false;

export function cancelCloseSidebarFlyout() {
  if (_flyoutCloseTimer) {
    clearTimeout(_flyoutCloseTimer);
    _flyoutCloseTimer = null;
  }
}
window.cancelCloseSidebarFlyout = cancelCloseSidebarFlyout;

export function scheduleCloseSidebarFlyout(delayMs = 160) {
  cancelCloseSidebarFlyout();
  _flyoutCloseTimer = setTimeout(() => {
    _flyoutCloseTimer = null;
    closeSidebarFlyout();
  }, delayMs);
}
window.scheduleCloseSidebarFlyout = scheduleCloseSidebarFlyout;

export function closeSidebarFlyout() {
  cancelCloseSidebarFlyout();
  state.activeFlyoutRoute = null;
  const portal = document.getElementById('sidebar-flyout-portal');
  if (portal) {
    portal.classList.remove('open');
    portal.innerHTML = '';
  }
  document.querySelectorAll('.nav-item-has-flyout').forEach(el => {
    el.classList.remove('flyout-open');
    const arr = el.querySelector('.nav-flyout-arrow');
    if (arr) arr.textContent = '▸';
  });
}
window.closeSidebarFlyout = closeSidebarFlyout;

export function openSidebarFlyout(route, anchorEl = null) {
  cancelCloseSidebarFlyout();
  const vwNow = (typeof window !== 'undefined' && (window.innerWidth || document.documentElement?.clientWidth)) || 1280;
  if (vwNow <= 900 || document.querySelector('.sidebar.open')) {
    closeSidebarFlyout();
    return;
  }
  const sections = (typeof window.getDynamicFlyoutSections === 'function' ? window.getDynamicFlyoutSections(route) : null) || ROUTE_FLYOUT_SECTIONS[route];
  if (!sections || !sections.length) {
    closeSidebarFlyout();
    return;
  }
  const navEl = anchorEl || document.querySelector(`.nav-item[data-route="${route}"]`);
  const portal = document.getElementById('sidebar-flyout-portal');
  if (!portal || !navEl) return;

  state.activeFlyoutRoute = route;
  document.querySelectorAll('.nav-item-has-flyout').forEach(el => {
    const isThis = el.getAttribute('data-route') === route;
    el.classList.toggle('flyout-open', isThis);
    const arr = el.querySelector('.nav-flyout-arrow');
    if (arr) arr.textContent = isThis ? '▶' : '▸';
  });

  const isCurrentRoute = state.currentRoute === route;
  const activeSec = getRouteActiveSection(route);
  portal.innerHTML = `
    <div id="sidebar-flyout-bridge" class="sidebar-flyout-bridge"></div>
    ${sections.map(sec => {
      const isAct = isCurrentRoute && sec.id === activeSec;
      return `
        <button
          type="button"
          class="sidebar-flyout-item ${sec.isShowAll ? 'show-all' : ''} ${isAct ? 'active' : ''}"
          data-flyout-route="${escapeHtml(route)}"
          data-flyout-sec="${escapeHtml(sec.id)}"
          onclick="window.selectRouteSection('${escapeJsAttr(route)}', '${escapeJsAttr(sec.id)}')"
        >
          <span class="sidebar-flyout-item-icon">${sec.icon}</span>
          <span class="sidebar-flyout-item-label">${escapeHtml(sec.label)}</span>
          ${isAct ? '<span class="sidebar-flyout-item-dot">●</span>' : ''}
        </button>
      `;
    }).join('')}
  `;
  applyI18nToDom(portal);
  portal.classList.add('open');

  // Position flush to the inner edge of the sidebar (left edge in RTL, right edge in LTR) & clamp vertically within viewport
  const sidebarEl = document.querySelector('.sidebar');
  const navRect = navEl.getBoundingClientRect();
  const sideRect = sidebarEl ? sidebarEl.getBoundingClientRect() : navRect;
  const flyoutWidth = portal.offsetWidth || 350;
  const flyoutHeight = portal.offsetHeight || (sections.length * 38 + 18);
  const vh = window.innerHeight || document.documentElement.clientHeight || 800;
  const vw = window.innerWidth || document.documentElement.clientWidth || 1280;

  const isRtl = document.documentElement?.dir === 'rtl';
  let leftPos = isRtl ? Math.round(sideRect.left - flyoutWidth + 1) : Math.round(sideRect.right - 1);
  if (leftPos + flyoutWidth > vw - 8) {
    leftPos = Math.max(8, vw - flyoutWidth - 8);
  }
  if (leftPos < 8) leftPos = 8;
  let topPos = Math.round(navRect.top - 6);
  if (topPos + flyoutHeight > vh - 12) {
    topPos = Math.max(12, vh - flyoutHeight - 12);
  }
  if (topPos < 12) topPos = 12;

  portal.style.left = `${leftPos}px`;
  portal.style.top = `${topPos}px`;

  const bridgeEl = document.getElementById('sidebar-flyout-bridge');
  if (bridgeEl) {
    const navCenterY = navRect.top + (navRect.height / 2);
    const relTop = Math.max(8, Math.min(flyoutHeight - 36, Math.round(navCenterY - topPos - 15)));
    bridgeEl.style.top = `${relTop}px`;
  }
}
window.openSidebarFlyout = openSidebarFlyout;

export async function selectRouteSection(route, sectionId) {
  state.isDrawerOpen = false;
  document.querySelector('.sidebar')?.classList.remove('open');
  document.getElementById('drawer-backdrop')?.classList.remove('active');
  const normRoute = normalizeRouteName(route);
  if (normRoute === 'quick-setup') {
    closeSidebarFlyout();
    if (!state.routeSection) state.routeSection = {};
    const validSec = sectionId || 'all';
    state.routeSection['quick-setup'] = validSec;
    if (state.quickSetupModal) {
      state.quickSetupModal.active = false;
      state.quickSetupModal.receipt = null;
    }
    if (state.currentRoute !== 'quick-setup') {
      await navigate('quick-setup');
    } else {
      if (typeof window.ensureQuickSetupDataLoaded === 'function') {
        window.ensureQuickSetupDataLoaded().then(() => renderContentArea());
      }
      renderApp();
    }
    return;
  }
  if (!state.routeSection) state.routeSection = {};
  state.routeSection[normRoute] = sectionId || 'all';
  if (sectionId && sectionId !== 'all') {
    const secDef = (ROUTE_FLYOUT_SECTIONS[normRoute] || []).find(s => s.id === sectionId);
    if (secDef && Array.isArray(secDef.cards)) {
      secDef.cards.forEach(cId => setCardOpen(cId, true, false));
    }
  }
  closeSidebarFlyout();
  state._preserveScrollY = 0;
  state._lastUserScrollY = 0;
  window.scrollTo(0, 0);
  const matchedSec = (ROUTE_FLYOUT_SECTIONS[normRoute] || []).find(s => s.id === (sectionId || 'all'));
  const secLabel = matchedSec?.label || ROUTE_PROGRESS_TITLES[normRoute] || normRoute;
  if (state.currentRoute !== normRoute) {
    await navigate(normRoute);
  } else {
    renderApp();
    await fetchRouteData(normRoute, { sectionLabel: secLabel });
  }
}
window.selectRouteSection = selectRouteSection;

// Global Event Bindings
export function bindEvents() {
  if (!_flyoutDocListenersBound && typeof document !== 'undefined') {
    _flyoutDocListenersBound = true;
    document.addEventListener('mousedown', (e) => {
      if (!state.activeFlyoutRoute) return;
      const portal = document.getElementById('sidebar-flyout-portal');
      const t = e.target;
      if (portal && portal.contains(t)) return;
      if (t && typeof t.closest === 'function' && t.closest('.nav-item-has-flyout')) return;
      closeSidebarFlyout();
    });
    document.addEventListener('keydown', (e) => {
      if (e.key === 'Escape' && state.activeFlyoutRoute) {
        closeSidebarFlyout();
        return;
      }
      if (e.key === 'Enter' || e.key === ' ' || e.key === 'Spacebar') {
        const t = e.target;
        if (!t || typeof t.closest !== 'function') return;
        const tag = String(t.tagName || '').toUpperCase();
        if (['INPUT', 'TEXTAREA', 'SELECT', 'BUTTON', 'A'].includes(tag) || t.isContentEditable) return;
        const roleBtn = t.closest('[role="button"][tabindex="0"]');
        if (!roleBtn || roleBtn !== t || roleBtn.getAttribute('aria-disabled') === 'true') return;
        e.preventDefault();
        roleBtn.click();
      }
    });
    document.addEventListener('click', async (e) => {
      const btn = e.target && typeof e.target.closest === 'function' ? e.target.closest('[data-action]') : null;
      if (!btn) return;
      const action = btn.getAttribute('data-action');
      if (action === 'confirm-boot-custody') {
        e.preventDefault();
        btn.disabled = true;
        try {
          const res = await callRpc('setColdBootGuard', { mode: 'confirm' });
          if (res && res.status === 'ok') {
            if (state.status) {
              state.status.boot_deadman_active = false;
              state.status.boot_deadman_remaining = 0;
            }
            showToast(res.message || '✅ Router custody confirmed — Cold Boot Dead-Man Timer disarmed.', 'success');
            renderContentArea();
            if (typeof refreshTelemetry === 'function') refreshTelemetry();
          } else {
            showToast(res?.message || 'Failed to confirm router custody.', 'error');
            btn.disabled = false;
          }
        } catch (err) {
          showToast(formatUserError(err, 'Failed to confirm router custody'), 'error');
          btn.disabled = false;
        }
      } else if (action === 'dismiss-data-cap-alert') {
        e.preventDefault();
        if (state.status?.data_cap_alert) {
          state.status.data_cap_alert.active = false;
        }
        const bannerEl = document.getElementById('cockpit-data-cap-alert-banner');
        if (bannerEl) bannerEl.style.display = 'none';
        renderContentArea();
        try {
          await callRpc('setAutopilot', { dismiss_data_cap: true });
        } catch (_) {}
      }
    });
  }

  const portal = document.getElementById('sidebar-flyout-portal');
  if (portal) {
    portal.addEventListener('mouseenter', () => cancelCloseSidebarFlyout());
    portal.addEventListener('mouseleave', () => scheduleCloseSidebarFlyout(160));
    portal.addEventListener('focusout', (e) => {
      const next = e.relatedTarget;
      if (next && (portal.contains(next) || (typeof next.closest === 'function' && next.closest('.nav-item-has-flyout')))) {
        return;
      }
      scheduleCloseSidebarFlyout(120);
    });
  }

  // Navigation clicks & flyout hover/focus bindings
  document.querySelectorAll('.nav-item').forEach(el => {
    const route = el.getAttribute('data-route');
    const hasFlyout = Boolean(ROUTE_FLYOUT_SECTIONS[route]);
    if (hasFlyout) {
      el.addEventListener('mouseenter', () => {
        const vwNow = (window.innerWidth || document.documentElement?.clientWidth || 1280);
        if (vwNow <= 900 || document.querySelector('.sidebar.open')) return;
        openSidebarFlyout(route, el);
      });
      el.addEventListener('mouseleave', () => {
        scheduleCloseSidebarFlyout(160);
      });
      el.addEventListener('focusin', () => {
        const vwNow = (window.innerWidth || document.documentElement?.clientWidth || 1280);
        if (vwNow <= 900 || document.querySelector('.sidebar.open')) return;
        openSidebarFlyout(route, el);
      });
      el.addEventListener('focusout', (e) => {
        const next = e.relatedTarget;
        const p = document.getElementById('sidebar-flyout-portal');
        if (next && ((p && p.contains(next)) || el.contains(next))) return;
        scheduleCloseSidebarFlyout(120);
      });
    } else {
      el.addEventListener('mouseenter', () => {
        if (state.activeFlyoutRoute) closeSidebarFlyout();
      });
    }
    el.addEventListener('click', async (e) => {
      e.preventDefault();
      if (!route || el.getAttribute('data-action')) {
        closeSidebarFlyout();
        return;
      }
      const isNarrowOrDrawer = ((window.innerWidth || document.documentElement?.clientWidth || 1280) <= 900) || Boolean(document.querySelector('.sidebar.open'));
      if (hasFlyout && !isNarrowOrDrawer) {
        if (state.currentRoute !== route) {
          await navigate(route);
        }
        const freshEl = document.querySelector(`.nav-item[data-route="${route}"]`);
        openSidebarFlyout(route, freshEl);
        const p = document.getElementById('sidebar-flyout-portal');
        p?.focus?.({ preventScroll: true });
      } else {
        closeSidebarFlyout();
        await navigate(route);
      }
    });
  });

  // Mobile Drawer toggles
  const syncDrawerMetaVis = () => {
    const dm = document.getElementById('mobile-drawer-meta');
    if (dm) dm.style.display = state.isDrawerOpen ? 'flex' : 'none';
  };
  document.getElementById('menu-toggle-btn')?.addEventListener('click', () => {
    state.isDrawerOpen = !state.isDrawerOpen;
    document.querySelector('.sidebar')?.classList.toggle('open', state.isDrawerOpen);
    document.getElementById('drawer-backdrop')?.classList.toggle('active', state.isDrawerOpen);
    syncDrawerMetaVis();
  });

  document.getElementById('drawer-backdrop')?.addEventListener('click', () => {
    state.isDrawerOpen = false;
    document.querySelector('.sidebar')?.classList.remove('open');
    document.getElementById('drawer-backdrop')?.classList.remove('active');
    syncDrawerMetaVis();
  });

  // HUD Collapse Toggle
  document.getElementById('hud-toggle-btn')?.addEventListener('click', () => {
    state.isHudCollapsed = !state.isHudCollapsed;
    safeStorageSet('localStorage', 'sys_gw_hud_collapsed', state.isHudCollapsed ? '1' : '0');
    const hud = document.getElementById('hud-banner');
    hud?.classList.toggle('collapsed', state.isHudCollapsed);
    const btn = document.getElementById('hud-toggle-btn');
    if (btn) {
      btn.innerHTML = state.isHudCollapsed
        ? '▼ <span class="desktop-only">Expand </span>HUD'
        : '▲ <span class="desktop-only">Collapse </span>HUD';
    }
  });

  // Master Power Button in HUD & Collapsed Pill
  document.getElementById('master-switch-btn')?.addEventListener('click', toggleTunnel);
  document.getElementById('master-switch-btn-pill')?.addEventListener('click', toggleTunnel);
  document.getElementById('btn-logout')?.addEventListener('click', logoutNow);
}

// Window exports
export function navigateGateOrConfigs() {
  const isCustom = state.status?.gate_select === 'custom' || state.settings?.gate_select === 'custom' || (state.status?.provider && ['custom', 'manual', 'static'].includes(String(state.status.provider).toLowerCase()));
  navigate(isCustom ? 'configs' : 'servers');
}
window.navigateGateOrConfigs = navigateGateOrConfigs;
window.applySetting = applySetting;
window.runLeakTest = runLeakTest;
window.toggleKillSwitch = toggleKillSwitch;
window.setGateSelectMode = setGateSelectMode;
window.setDiagTab = setDiagTab;
window.clearDestSearch = () => {
  state.destSearchQuery = '';
  renderContentArea();
  document.getElementById('dest-search-input')?.focus();
};
window.setDomainFilter = (q = '') => {
  state.domainFilterQuery = q;
  renderContentArea();
};
window.clearDomainBypassesUI = () => clearBypasses('clearDomainBypasses', 'domain');
window.refreshPrometheusMetrics = async () => {
  try {
    const metRes = await callRpc('getMetrics');
    if (metRes && metRes.status === 'ok') {
      state.metricsData = metRes;
      showToast('✓ Refreshed local OpenMetrics text output (100% local, on-demand only).', 'info');
      renderContentArea();
    }
  } catch (e) {
    showToast('Could not refresh metrics: ' + e.message, 'error');
  }
};
window.runComplianceAudit = async () => {
  try {
    const compRes = await callRpc('getComplianceReport');
    if (compRes && compRes.status === 'ok') {
      state.complianceReport = compRes;
      renderContentArea();
    }
  } catch (e) {}
};
window.WGOPilotApp = Object.assign(window.WGOPilotApp || {}, {
  applySetting,
  openCardPopup: (...args) => window.openCardPopup?.(...args),
  runComplianceAudit: window.runComplianceAudit,
  refreshMetrics: window.refreshPrometheusMetrics
});

// Splash Screen Engine (holds during authenticated boot telemetry pre-refresh up to 3.5s cap; once per session or on brand click)
export function closeSplashScreen(immediate = false) {
  const splash = document.getElementById('wgopilot-splash');
  if (!splash) return;
  if (immediate) {
    splash.remove();
    return;
  }
  if (!splash.isConnected || splash.classList.contains('fade-out')) return;
  splash.classList.add('fade-out');
  setTimeout(() => splash.remove(), 620);
}
window.closeSplashScreen = closeSplashScreen;

export function showSplashScreen(force = false, opts = {}) {
  const holdForBoot = Boolean(opts && opts.holdForBoot);
  const discreet = isDiscreetModeActive();
  if (discreet && !force) {
    return false;
  }
  if (!force && (safeStorageGet('sessionStorage', 'sys_gw_init_seen') === '1' || safeStorageGet('sessionStorage', 'wgopilot_splash_seen') === '1')) {
    return false;
  }
  safeStorageSet('sessionStorage', 'sys_gw_init_seen', '1');
  safeStorageRemove('sessionStorage', 'wgopilot_splash_seen');

  document.getElementById('wgopilot-splash')?.remove();
  const splash = document.createElement('div');
  splash.id = 'wgopilot-splash';
  splash.className = 'wgopilot-splash';
  splash.title = 'Click anywhere to dismiss';
  splash.innerHTML = discreet ? `
    <div class="splash-title" style="font-size: 26px;">System Administration Gateway</div>
    <div class="splash-tagline">Router Management &amp; Network Control</div>
    <div class="splash-bar-track">
      <div class="splash-bar-fill"></div>
    </div>
    <div class="splash-subtext">Loading gateway telemetry...</div>
  ` : `
    <img src="${getTransparentCrestSrc()}" alt="WGOPilot Crest" class="splash-crest">
    <div class="splash-title">WGOPilot<sup style="font-size: 16px; color: var(--accent-cyan); font-weight: 700; margin-left: 2px;">™</sup></div>
    <div class="splash-tagline">Flight Control for WireGuard® & OpenVPN® on OpenWrt®</div>
    <div class="splash-bar-track">
      <div class="splash-bar-fill"></div>
    </div>
    <div class="splash-subtext">Initializing Flight Deck Instruments...</div>
    <div style="margin-top: 26px; font-size: 10.5px; color: var(--text-dim); text-align: center; line-height: 1.5;">
      Copyright © 2026 Popeye-D-Sailor. All rights reserved.<br>
      <span style="font-size: 9.5px; opacity: 0.8;">WireGuard® is a registered trademark of Jason A. Donenfeld • OpenVPN® is a registered trademark of OpenVPN Inc. • OpenWrt® is a registered trademark of SPI, Inc.</span>
    </div>
  `;
  document.body.appendChild(splash);
  applyCrestTransparency();

  const dismiss = () => {
    if (!splash.isConnected || splash.classList.contains('fade-out')) return;
    splash.classList.add('fade-out');
    setTimeout(() => splash.remove(), 620);
  };

  splash.addEventListener('click', dismiss);
  setTimeout(dismiss, holdForBoot ? 4500 : 3800);
  return true;
}
window.showSplashScreen = showSplashScreen;

window.toggleCaptivePortalAssistUI = async function(action = 'start', minutes = 5) {
  try {
    const isStart = action === 'start';
    if (isStart) {
      const ok = await showCockpitConfirm(
        `Captive Portal Assist is designed for hotel, airport, café, or public Wi-Fi networks that block internet until you sign into a web login page.\n\nProceeding will temporarily pause the VPN tunnel and set the Kill Switch & DNS Shield to Permissive Mode for ${minutes} minutes so you can complete the Wi-Fi login, then automatically re-seal the VPN.\n\n(If you are on your normal home internet, you do not need Captive Portal Assist.)`,
        {
          title: '🏨 Pause VPN for Hotel / Airport Wi-Fi Login?',
          confirmText: `🏨 Pause VPN (${minutes}m) & Check for Portal`,
          cancelText: 'Cancel (Keep VPN Connected)',
          danger: false
        }
      );
      if (!ok) return;
      showFlightProgressModal('🏨 Starting Captive Portal Login Assist...', `Pausing VPN & Cabin Seal for ${minutes} minutes so you can sign into the hotel/airport Wi-Fi splash page...`, 0);
    } else {
      showFlightProgressModal('🔒 Re-Sealing VPN & Cabin Seal...', 'Resuming VPN tunnel and re-engaging Kill Switch protection...', 0);
    }
    const res = await callRpc('captivePortalAssist', { action, minutes: Number(minutes) });
    if (res && res.status === 'ok') {
      const active = Boolean(res.active);
      const remS = Number(res.remaining_sec || (active ? Number(minutes) * 60 : 0));
      const untilS = Number(res.expires_at || res.captive_portal_until || (remS > 0 ? Math.floor(Date.now() / 1000) + remS : 0));
      if (state.status) {
        state.status.captive_portal_active = active;
        state.status.captive_portal_remaining = active ? remS : 0;
        state.status.captive_portal_until = active ? untilS : 0;
      }
      if (state.settings) {
        state.settings.captive_portal_active = active;
        state.settings.captive_portal_remaining = active ? remS : 0;
        state.settings.captive_portal_until = active ? untilS : 0;
      }
      if (!isStart && res.reconnecting) {
        showFlightProgressModal('🔒 Cabin Seal Re-Engaged — Reconnecting VPN...', 'Kill Switch & DNS Leak Shield restored; establishing encrypted VPN tunnel...', 0);
        const stAfter = await waitForRouterOperationComplete({ expectConnected: true, maxWaitMs: 18000, minWaitMs: 1200 });
        await Promise.all([
          refreshTelemetry({ force: true }),
          fetchRouteData(state.currentRoute, { silent: true })
        ]);
        renderApp();
        hideFlightProgressModal();
        if (stAfter?.connected || state.status?.connected) {
          showToast('🔒 VPN tunnel reconnected and Cabin Seal (Kill Switch) re-sealed.', 'success');
        } else {
          showToast('🔒 Cabin Seal (Kill Switch) restored; VPN tunnel is still reconnecting in background.', 'info');
        }
      } else {
        await Promise.all([
          refreshTelemetry({ force: true }),
          fetchRouteData(state.currentRoute, { silent: true })
        ]);
        renderApp();
        hideFlightProgressModal();
        if (isStart && res.redirect_detected && res.portal_url) {
          const safePortal = /^https?:\/\//i.test(String(res.portal_url || '').trim()) ? String(res.portal_url).trim() : '';
          if (safePortal) {
            showToast(`🏨 Portal Assist Active! Opening detected Wi-Fi login page: ${safePortal}`, 'success');
            try {
              window.open(safePortal, '_blank', 'noopener,noreferrer');
            } catch (e) {}
          } else {
            showToast(`🏨 Portal Assist Active! Detected portal target: ${String(res.portal_url || '').trim()}`, 'info');
          }
        } else {
          showToast(res.message || (isStart ? `🏨 Captive Portal Assist active (${minutes} min). Click "Re-Seal VPN Now" anytime to reconnect immediately.` : '🔒 VPN & Cabin Seal re-engaged.'), 'success');
        }
      }
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not toggle Captive Portal Assist.', 'error');
      }
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Captive Portal Assist error: ' + e.message, 'error');
  }
};

window.applyWanUplinkUI = async function(iface = 'auto') {
  if (isAwayModeActive() && !(await confirmAwayModeChange(
    `Switch Primary WAN Uplink Interface (${iface || 'auto'})`,
    'Switching the upstream WAN interface rebinds outbound and inbound routing and can drop your remote session if the target uplink has no internet carrier.'
  ))) {
    renderContentArea();
    return false;
  }
  try {
    showFlightProgressModal('📱 Binding WAN Uplink...', `Switching primary upstream WAN interface to ${iface}...`, 0);
    const res = await callRpc('setWanUplink', { interface: String(iface || 'auto') });
    if (res && res.status === 'ok') {
      const bound = res.interface || iface;
      if (state.status) state.status.wan_interface = bound;
      if (state.settings) {
        state.settings.wan_interface = bound;
        state.settings.WAN_INTERFACE = bound;
      }
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      renderApp();
      hideFlightProgressModal();
      showToast(res.message || `📱 Upstream WAN interface set to ${bound}.`, 'success');
      return true;
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not switch WAN uplink interface.', 'error');
      }
      return false;
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('WAN uplink error: ' + e.message, 'error');
    return false;
  }
};

window.scanWanUplinksUI = async function() {
  try {
    showToast('🔍 Scanning router network interfaces for active WAN uplinks...', 'info');
    const res = await callRpc('getWanUplinks', {});
    if (res && res.status === 'ok') {
      const uplinks = Array.isArray(res.uplinks) ? res.uplinks : [];
      const selEl = getActiveEl('sel-wan-uplink');
      if (selEl && uplinks.length > 0) {
        const curVal = selEl.value;
        selEl.innerHTML = '';
        uplinks.forEach(u => {
          const opt = document.createElement('option');
          opt.value = u.ifname || u.device || u.name;
          opt.textContent = `${u.label || u.ifname || u.device} ${u.carrier ? '🟢 (Connected)' : '⚪ (No Carrier)'}`;
          if (opt.value === curVal || (curVal === 'auto' && u.primary)) opt.selected = true;
          selEl.appendChild(opt);
        });
      }
      const names = uplinks.map(u => u.ifname || u.device || u.name).filter(Boolean);
      showToast(res.message || `🔍 Detected ${uplinks.length} upstream interfaces: ${names.join(', ') || 'none'}`, 'success');
    } else {
      showToast(res?.message || 'No upstream interfaces detected.', 'warning');
    }
  } catch (e) {
    showToast('WAN uplink scan error: ' + e.message, 'error');
  }
};

window.applyAwgPresetUI = async function(preset = 'off') {
  const awgInst = Boolean(state.settings?.amnezia_installed ?? state.status?.amnezia_installed);
  if (!awgInst && preset !== 'off') {
    showToast('🔒 AmneziaWG kernel module (kmod-amneziawg) is not installed on this router. Install AmneziaWG first so you never get a false sense of security.', 'warning');
    return false;
  }
  let customParams = '';
  if (preset === 'custom') {
    const rawCustom = await showCockpitPrompt(
      'Enter your AmneziaWG framing parameters as 9 comma-separated integers:\n\nFormat: Jc, Jmin, Jmax, S1, S2, H1, H2, H3, H4\n• Note: For standard commercial servers using WireGuard®, keep S1=0, S2=0, H1=1, H2=2, H3=3, H4=4.\n• For self-hosted AmneziaWG servers, enter the exact S1/S2/H1–H4 values from your server:',
      state.settings?.awg_custom_params || '5,50,1000,24,48,102401,204802,307203,409604',
      { title: '⚙️ Custom AmneziaWG Framing Parameters', placeholder: 'Jc,Jmin,Jmax,S1,S2,H1,H2,H3,H4', okText: 'Apply Custom Framing' }
    );
    if (rawCustom === null) return false;
    customParams = String(rawCustom || '').replace(/[^0-9,]/g, '');
    if (customParams.split(',').filter(Boolean).length !== 9) {
      showToast('⚠️ Please enter all 9 comma-separated integers: Jc,Jmin,Jmax,S1,S2,H1,H2,H3,H4', 'error');
      return false;
    }
  }
  try {
    showFlightProgressModal('🥷 Applying AmneziaWG Anti-DPI Preset...', `Configuring junk packet (Jc/Jmin/Jmax) and header obfuscation (${preset})...`, 0);
    const res = await callRpc('applyAwgPreset', { preset: String(preset || 'off'), custom_params: customParams });
    if (res && res.status === 'ok') {
      const p = res.awg_preset || res.preset || preset;
      if (state.status) state.status.awg_preset = p;
      if (state.settings) {
        state.settings.awg_preset = p;
        state.settings.AWG_PRESET = p;
        if (customParams) state.settings.awg_custom_params = customParams;
      }
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      renderApp();
      hideFlightProgressModal();
      showToast(res.message || `🥷 AmneziaWG packet framing preset '${p}' applied!`, 'success');
      return true;
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not apply AmneziaWG framing preset.', 'error');
      }
      return false;
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('AmneziaWG preset error: ' + e.message, 'error');
    return false;
  }
};

window.generateWarpAmneziaProfileUI = async function() {
  const awgInst = Boolean(state.settings?.amnezia_installed ?? state.status?.amnezia_installed);
  if (!awgInst) {
    showToast('🔒 AmneziaWG kernel module (kmod-amneziawg) is not installed on this router. Install AmneziaWG first so junk packets are genuinely transmitted.', 'warning');
    return;
  }
  const rawName = await showCockpitPrompt(
    'Step 1 of 2 — Enter a name for your new Cloudflare® WARP (AmneziaWG) profile (saved in /etc/wgopilot/wg_config/custom/):',
    'warp_amnezia',
    { title: '⚡ Build Free Cloudflare® WARP (AmneziaWG) Profile', placeholder: 'e.g. warp_amnezia, warp_hotel', okText: 'Next: Select Port' }
  );
  if (rawName === null) return;
  const cleanName = String(rawName || 'warp_amnezia').trim().replace(/[^a-zA-Z0-9_-]/g, '') || 'warp_amnezia';

  const portObj = await showCockpitPrompt(
    'Step 2 of 2 — Choose the Cloudflare® WARP UDP Endpoint Port:\n\n• 2408 — Standard Cloudflare® WARP UDP Port (Recommended)\n• 500  — IKEv2 Port (Great for hotel/campus Wi-Fi that blocks standard VPN ports)\n• 4500 — IPsec NAT-T Port (Alternative hotel/ISP bypass port)\n• 1701 — L2TP Port',
    '2408',
    {
      title: `⚡ Select UDP Port & Options (${cleanName}.conf)`,
      placeholder: '2408, 500, 4500, or 1701',
      okText: '⚡ Build Profile',
      checkboxLabel: 'Connect to this profile immediately after building',
      checkboxDefault: false,
      returnObject: true
    }
  );
  if (!portObj || portObj.value === null) return;
  const cleanPort = ['2408', '500', '4500', '1701'].includes(String(portObj.value).trim()) ? String(portObj.value).trim() : '2408';
  const connectNow = !!portObj.checked;

  try {
    showFlightProgressModal('⚡ Building Free Cloudflare® WARP (AmneziaWG) Profile...', `Registering Curve25519 keypair & configuring ${cleanName}.conf on UDP :${cleanPort}...`, 0);
    const res = await callRpc('applyAwgPreset', {
      preset: 'generate_warp',
      warp_name: cleanName,
      warp_port: cleanPort,
      warp_connect: connectNow ? '1' : '0'
    });
    if (res && res.status === 'ok') {
      if (connectNow) {
        await waitForRouterOperationComplete({ expectConnected: true, minWaitMs: 800, maxWaitMs: 18000 });
      }
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      renderApp();
      hideFlightProgressModal();
      showToast(res.message || `✅ Built ${cleanName}.conf (UDP :${cleanPort})!`, 'success');
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Failed to build WARP AmneziaWG profile.', 'error');
      }
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('WARP AmneziaWG builder error: ' + e.message, 'error');
  }
};

window.toggleStealthPresetUI = async function(enable) {
  try {
    showFlightProgressModal(enable ? '🕵️ Activating Stealth & Resilient Transport Preset...' : 'Restoring Standard Mode...', 'Configuring Encrypted DoH Bootstrap, HTTPS Clock Sync, MTU 1320 + MSS Clamping & DNS Shield...', 0);
    const res = await callRpc('setStealthPreset', { enabled: enable ? '1' : '0' });
    if (res && res.status === 'ok') {
      if (state.status) state.status.stealth_mode = !!enable;
      if (state.settings) state.settings.stealth_mode = !!enable;
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(res.message || (enable ? '🕵️ Stealth & Resilient Transport Preset enabled.' : 'Standard mode restored.'), 'success');
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not update Stealth Mode.', 'error');
      }
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Stealth Mode error: ' + e.message, 'error');
  }
};

window.syncClockHttpsUI = async function() {
  try {
    showToast('🕒 Synchronizing router clock via encrypted HTTPS Date header...', 'info');
    const res = await callRpc('syncClockHttps', {});
    if (res && res.status === 'ok') {
      showToast(res.message || '🕒 Router clock synchronized over HTTPS (TCP :443).', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not synchronize clock via HTTPS.', 'error');
    }
  } catch (e) {
    showToast('HTTPS clock sync failed: ' + e.message, 'error');
  }
};

window.installAmneziaWgUI = async function() {
  try {
    showFlightProgressModal('📦 Installing AmneziaWG Anti-DPI Engine...', 'Downloading amneziawg-tools & kmod-amneziawg from OpenWrt feeds...', 0);
    let res = await callAsyncRpc('installAmneziaWg', {}).catch(e => ({ error: e }));
    const isTimeout = res?.error?.message?.includes('timeout') || res?.error?.message?.includes('Gateway') || (!res || res.error);
    if (isTimeout) {
      const ok = await recoverPackageInstallTimeout((settings, status) => {
        return Boolean(status?.amnezia_installed || status?.status === 'ok' || settings?.status === 'ok');
      });
      if (ok) {
        res = { status: 'ok', message: '🛡️ AmneziaWG installed successfully!' };
      }
    }
    if (res && res.status === 'ok') {
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(res.message || '🛡️ AmneziaWG installed! Full anti-DPI packet obfuscation is now active.', 'success');
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || res?.error?.message || '⚠️ AmneziaWG packages (kmod-amneziawg / amneziawg-tools) are not available in this router feed. Controls remain locked to prevent false obfuscation.', 'warning');
      }
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('AmneziaWG install error: ' + e.message, 'error');
  }
};

window.uninstallAmneziaWgUI = async function() {
  const ok = await showCockpitConfirm(
    'Remove kmod-amneziawg and amneziawg-tools from the router to reclaim flash storage?\n\nYour WireGuard® .conf files and Hardware Vault keys are preserved.',
    { title: '🗑️ Uninstall AmneziaWG Engine', confirmText: 'Uninstall', danger: true }
  );
  if (!ok) return;
  try {
    showFlightProgressModal('🗑️ Uninstalling AmneziaWG Engine...', 'Removing amneziawg-tools & kmod-amneziawg packages...', 0);
    const res = await callAsyncRpc('uninstallAmneziaWg', {}).catch(e => ({ error: e }));
    if (res && res.status === 'ok') {
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(res.message || 'AmneziaWG removed. WireGuard® .conf files & Vault keys were preserved.', 'success');
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || res?.error?.message || 'Could not uninstall AmneziaWG packages.', 'error');
      }
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('AmneziaWG uninstall error: ' + e.message, 'error');
  }
};

window.toggleDiscreetModeUI = async function(enable) {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return;
  }
  try {
    if (enable) {
      const keyword = await showCockpitPrompt(
        'Set an optional personal Cover Unlock Keyword (used to unlock Pilot View from the 4-card Cover Dashboard):\n\nDefault is #pilot. You can enter any secret diagnostic token or word.\n\nTo unlock Pilot View later, click the Kernel Version badge in Card 1, or type your keyword in Network Connectivity Check in Card 4 and press Enter.',
        '#pilot',
        { title: '🕵️ Cover Unlock Keyword', placeholder: '#pilot', okText: 'Enable Cover Mode', secret: true }
      );
      if (keyword === null) return;
      if (keyword && keyword.trim()) {
        let kwRes = null;
        try {
          kwRes = await callRpc('setCoverUnlockKey', { keyword: keyword.trim() });
        } catch (err) {
          showToast('Could not save Cover Unlock Keyword: ' + err.message, 'error');
          return;
        }
        if (!kwRes || kwRes.status !== 'ok') {
          showToast(kwRes?.message || 'Could not save Cover Unlock Keyword. Cover Mode was not enabled.', 'error');
          return;
        }
      }
      const ok = await applySetting('DISCREET_MODE', '1');
      if (!ok) return;
      safeStorageSet('localStorage', 'sys_gw_ui_mode', '1');
      safeStorageRemove('localStorage', 'wgopilot_discreet_mode');
      if (state.status) state.status.discreet_mode = true;
      if (state.settings) {
        state.settings.discreet_mode = true;
        state.settings.DISCREET_MODE = '1';
      }
      safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
      safeStorageRemove('sessionStorage', 'wgopilot_pilot_unlocked');
      await window.clearBrowserCacheAndHistoryTraces?.(false);
      forceHardCacheReload('');
    } else {
      const ok = await applySetting('DISCREET_MODE', '0');
      if (!ok) return;
      safeStorageRemove('localStorage', 'sys_gw_ui_mode');
      safeStorageRemove('localStorage', 'wgopilot_discreet_mode');
      if (state.status) state.status.discreet_mode = false;
      if (state.settings) {
        state.settings.discreet_mode = false;
        state.settings.DISCREET_MODE = '0';
      }
      safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
      safeStorageRemove('sessionStorage', 'wgopilot_pilot_unlocked');
      forceHardCacheReload('#/settings');
    }
  } catch (e) {
    showToast('Could not toggle Discreet Mode: ' + e.message, 'error');
  }
};

window.toggleCoverAuditLogUI = async function(enable) {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    renderContentArea();
    return;
  }
  try {
    const val = enable ? '1' : '0';
    const res = await callRpc('setSetting', { key: 'COVER_AUDIT_LOG', value: val });
    if (res?.status === 'ok') {
      if (state.settings) state.settings.cover_audit_log = enable;
      if (state.status) state.status.cover_audit_enabled = enable;
      showToast(res.message || `Cover Mode Activity Log ${enable ? 'enabled' : 'disabled'}.`, 'success');
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to update Cover Mode Activity Log setting.', 'error');
    }
  } catch (err) {
    showToast('Cover Mode Activity Log error: ' + (err.message || err), 'error');
  }
};

window.openCoverAuditLogModal = async function() {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return;
  }
  const existing = document.getElementById('wgopilot-cover-audit-modal');
  if (existing) existing.remove();

  let logData = { enabled: false, count: 0, entries: [], raw_text: '' };
  try {
    const res = await callRpc('getCoverAuditLog');
    if (res && res.status === 'ok') {
      logData = res;
    }
  } catch (err) {
    console.warn('getCoverAuditLog error:', err);
  }

  const { overlay, card: modalCard } = createCockpitOverlay('wgopilot-cover-audit-modal', {
    maxWidth: '760px',
    border: '1px solid rgba(56,189,248,0.35)',
    zIndex: 10040,
    padding: '22px'
  });

  const entriesHtml = (logData.entries && logData.entries.length > 0)
    ? `<div style="background:var(--bg-surface-recessed);border:1px solid var(--border-subtle);border-radius:6px;padding:12px;max-height:320px;overflow-y:auto;font-family:monospace;font-size:11.5px;line-height:1.6;white-space:pre-wrap;color:var(--text-main);">` +
      logData.entries.map(e => `<div>${escapeHtml(e)}</div>`).join('') +
      `</div>`
    : `<div style="background:var(--bg-surface-recessed);border:1px dashed var(--border-subtle);border-radius:6px;padding:24px;text-align:center;color:var(--text-dim);font-size:12px;">` +
      `⚪ No Cover Mode activity has been recorded yet.<br><span style="font-size:11px;color:var(--text-muted);">Activity will be silently captured here in encrypted format when Discreet Cover Mode is active and SSH sessions or web gateway probes occur.</span>` +
      `</div>`;

  modalCard.innerHTML = `
      <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:14px;">
        <div>
          <div style="font-size:17px;font-weight:800;color:var(--text-main);display:flex;align-items:center;gap:8px;">
            <span>📋</span> Cover Mode Activity Log (Encrypted Standby Audit)
          </div>
          <div style="font-size:12px;color:var(--text-muted);margin-top:3px;">
            Encrypted calibration file (<code>${COCKPIT_DEFAULTS.PATHS.COVER_AUDIT_BIN}</code>) recording SSH shell commands, logins, and web gateway probes while Discreet Cover Mode is active
          </div>
        </div>
        <button type="button" class="hud-toggle-btn" onclick="document.getElementById('wgopilot-cover-audit-modal')?.remove()" style="padding:4px 8px;font-size:14px;color:var(--text-dim);">&times;</button>
      </div>

      <div style="display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin-bottom:12px;padding:10px 12px;background:rgba(56,189,248,0.06);border:1px solid rgba(56,189,248,0.2);border-radius:6px;font-size:12px;">
        <div><strong>Status:</strong> ${logData.enabled ? '<span style="color:var(--status-emerald);font-weight:700;">🟢 Active (Logging while in Cover Mode)</span>' : '<span style="color:var(--text-dim);">⚪ Logging Off</span>'}</div>
        <div style="margin-left:auto;"><strong>Total Events:</strong> <span style="color:var(--accent-cyan);font-weight:700;">${logData.count || 0}</span></div>
      </div>

      <div style="margin-bottom:16px;">
        <div style="font-size:11.5px;font-weight:700;color:var(--text-dim);text-transform:uppercase;letter-spacing:0.5px;margin-bottom:6px;">Decrypted Activity Stream</div>
        ${entriesHtml}
      </div>

      <div style="display:flex;gap:8px;flex-wrap:wrap;justify-content:space-between;align-items:center;border-top:1px solid var(--border-subtle);padding-top:14px;">
        <div style="display:flex;gap:8px;flex-wrap:wrap;">
          <button type="button" id="btn-cal-send-notify" class="hud-toggle-btn" style="color:var(--accent-cyan);font-weight:700;font-size:12px;padding:6px 12px;">
            📤 Send to Notification Channels
          </button>
          ${isDiscreetModeActive() ? '' : `<button type="button" id="btn-cal-share-support" class="hud-toggle-btn" style="color:var(--accent-purple, #a855f7);font-weight:700;font-size:12px;padding:6px 12px;">
            🐙 Share Sanitized Log on GitHub
          </button>`}
        </div>
        <div style="display:flex;gap:8px;flex-wrap:wrap;">
          <button type="button" id="btn-cal-clear-log" class="hud-toggle-btn" style="color:var(--status-coral);font-weight:700;font-size:12px;padding:6px 12px;">
            🧹 Clear Activity Log
          </button>
          <button type="button" class="hud-toggle-btn" onclick="document.getElementById('wgopilot-cover-audit-modal')?.remove()" style="font-weight:700;font-size:12px;padding:6px 12px;">
            Close
          </button>
        </div>
      </div>
  `;

  document.body.appendChild(overlay);

  const btnSend = overlay.querySelector('#btn-cal-send-notify');
  if (btnSend) {
    btnSend.onclick = async () => {
      try {
        btnSend.disabled = true;
        btnSend.textContent = '📤 Sending Alerts...';
        const res = await callRpc('sendCoverAuditLog', { target: 'notify' });
        if (res && res.status === 'ok') {
          showToast(res.message || 'Activity summary dispatched to notification channels.', 'success');
        } else if (res?.status !== 'busy') {
          showToast(res?.message || 'Could not dispatch activity summary to notification channels.', 'error');
        }
      } catch (e) {
        showToast('Notification error: ' + (e.message || e), 'error');
      } finally {
        btnSend.disabled = false;
        btnSend.textContent = '📤 Send to Notification Channels';
      }
    };
  }

  const btnSupport = overlay.querySelector('#btn-cal-share-support');
  if (btnSupport) {
    btnSupport.onclick = async () => {
      try {
        btnSupport.disabled = true;
        btnSupport.textContent = '🐙 Preparing Sanitized Log for GitHub...';
        const res = await callRpc('sendCoverAuditLog', { target: 'support' });
        if (res && res.status === 'ok') {
          const rawOut = typeof res.raw_text === 'string' ? res.raw_text : '';
          if (!rawOut) {
            showToast('Aborted: router did not return a sanitized log payload — nothing was exported or opened.', 'error');
            return;
          }
          showToast(res.message || 'Sanitized activity log downloaded & copied to clipboard — opening GitHub Issues.', 'success');
          downloadBlobFile('wgopilot-cover-audit-sanitized.txt', rawOut, 'text/plain;charset=utf-8', 200);
          await copyTextToClipboard(rawOut, '');
          window.open("https://github.com/Popeye-D-Sailor/wgopilot/issues", "_blank", "noopener,noreferrer");
        } else if (res?.status !== 'busy') {
          showToast(res?.message || 'Could not prepare sanitized activity log.', 'error');
        }
      } catch (e) {
        showToast(formatUserError(e, 'Support share error'), 'error');
      } finally {
        btnSupport.disabled = false;
        btnSupport.textContent = '🐙 Share Sanitized Log on GitHub';
      }
    };
  }

  const btnClear = overlay.querySelector('#btn-cal-clear-log');
  if (btnClear) {
    btnClear.onclick = async () => {
      const conf = await showCockpitConfirm(
        `Clear all recorded Cover Mode activity entries from encrypted storage?\n\nThis permanently removes the encrypted log from ${COCKPIT_DEFAULTS.PATHS.COVER_AUDIT_BIN}.`,
        { title: '🧹 Clear Cover Mode Activity Log', confirmText: 'Clear Log', danger: true }
      );
      if (!conf) return;
      try {
        const res = await callRpc('clearCoverAuditLog');
        if (res && res.status === 'ok') {
          showToast(res.message || 'Cover Mode Activity Log cleared.', 'success');
          overlay.remove();
          if (typeof window.openCoverAuditLogModal === 'function') {
            window.openCoverAuditLogModal();
          }
        } else if (res?.status !== 'busy') {
          showToast(res?.message || 'Could not clear Cover Mode Activity Log.', 'error');
        }
      } catch (e) {
        showToast('Clear error: ' + (e.message || e), 'error');
      }
    };
  }
};

window.saveDnsShieldUI = async function(modeSelectId = 'set-DNS_SHIELD_MODE', urlInputId = 'set-DNS_SHIELD_URL', modeOverride = undefined, urlOverride = undefined) {
  if (modeSelectId && typeof modeSelectId === 'object') {
    modeOverride = modeSelectId.mode;
    urlOverride = modeSelectId.customUrl;
    urlInputId = modeSelectId.urlInputId || 'set-DNS_SHIELD_URL';
    modeSelectId = modeSelectId.modeSelectId || 'set-DNS_SHIELD_MODE';
  }
  const modeEl = modeSelectId ? getActiveEl(modeSelectId) : null;
  const urlEl = urlInputId ? getActiveEl(urlInputId) : null;
  const mode = (modeOverride !== undefined && modeOverride !== null && String(modeOverride).trim() !== '')
    ? String(modeOverride).trim()
    : (modeEl?.value || state.settings?.dns_shield_mode || state.status?.dns_shield_mode || 'off');
  const customUrl = (urlOverride !== undefined && urlOverride !== null)
    ? String(urlOverride).trim()
    : (urlEl ? urlEl.value.trim() : String(state.settings?.DNS_SHIELD_URL || state.settings?.dns_shield_url || '').trim());
  try {
    showFlightProgressModal('🧹 Updating RAM-Only DNS Shield...', `Configuring ${COCKPIT_DEFAULTS.PATHS.DNS_SHIELD_CONF} (0 KB flash wear)...`, 0);
    const res = await callRpc('setDnsShield', { mode, custom_url: customUrl });
    if (res && res.status === 'ok') {
      if (state.status) state.status.dns_shield_mode = mode;
      if (state.settings) {
        state.settings.dns_shield_mode = mode;
        state.settings.DNS_SHIELD_MODE = mode;
        state.settings.DNS_SHIELD_URL = customUrl;
      }
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      if (res.capped_by_ram && typeof window.showRamCeilingModal === 'function') {
        showToast(res.message || '⚠️ DNS Shield list was capped to respect your Max Router RAM Usage Ceiling.', 'warning');
        window.showRamCeilingModal(res, { context: 'dns_shield', mode, customUrl });
      } else {
        showToast(res.message || `🧹 RAM-Only DNS Shield set to ${mode.toUpperCase()}.`, 'success');
      }
      return true;
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Could not update DNS Shield.', 'error');
      }
      return false;
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('DNS Shield error: ' + e.message, 'error');
    return false;
  }
};

window.saveFlightScheduleUI = async function(modeId = 'set-FLIGHT_SCHEDULE_MODE', startId = 'set-FLIGHT_SCHEDULE_START', endId = 'set-FLIGHT_SCHEDULE_END') {
  const mode = getActiveEl(modeId)?.value || 'off';
  const startHour = Number(getActiveEl(startId)?.value ?? 22);
  const endHour = Number(getActiveEl(endId)?.value ?? 6);
  await runCockpitRpc('setFlightSchedule', { mode, start_hour: String(startHour), end_hour: String(endHour) }, {
    lockKey: 'setFlightSchedule',
    successMsg: (res) => res.message || '⏰ Daily VPN Flight Schedule Window updated.',
    errorMsg: 'Could not save Flight Schedule.',
    errorPrefix: 'Flight Schedule error',
    onSuccess: async () => {
      if (state.status) state.status.flight_schedule_mode = mode;
      if (state.settings) {
        state.settings.FLIGHT_SCHEDULE_MODE = mode;
        state.settings.FLIGHT_SCHEDULE_START = startHour;
        state.settings.FLIGHT_SCHEDULE_END = endHour;
      }
      await fetchRouteData(state.currentRoute, { silent: true });
      renderContentArea();
    }
  });
};

window.triggerWakeOnLan = async function(mac, ip = '', label = '') {
  if (!mac) {
    showToast('Please provide a valid MAC address (AA:BB:CC:DD:EE:FF).', 'warning');
    return;
  }
  await runCockpitRpc('sendWakeOnLan', { mac, ip }, {
    lockKey: `wol:${mac}`,
    successMsg: (res) => res.message || `⚡ Sent Wake-on-LAN magic packet to ${label || mac} (${mac})!`,
    errorMsg: 'Could not send Wake-on-LAN packet.',
    errorPrefix: 'Wake-on-LAN failed'
  });
};

window.promptWakeOnLanModal = async function() {
  if (!state.splitTunnel?.devices?.length) {
    try {
      const stRes = await callRpc('getSplitTunnel');
      if (stRes && Array.isArray(stRes.devices)) {
        state.splitTunnel = { ...state.splitTunnel, ...stRes, loaded: true };
      }
    } catch (_) {}
  }
  const devices = state.splitTunnel?.devices || [];
  const hint = devices.length > 0
    ? `Known LAN devices: ${devices.slice(0, 4).map(d => `${d.name} (${d.mac})`).join(', ')}`
    : 'Enter target device MAC address (format: AA:BB:CC:DD:EE:FF)';
  const mac = await showCockpitPrompt(
    `Enter the MAC address of the Home/Office PC, NAS, or server you want to wake over the LAN:\n\n${hint}`,
    devices[0]?.mac || '',
    { title: '⚡ Wake LAN Device (Wake-on-LAN)', placeholder: 'AA:BB:CC:DD:EE:FF', okText: '⚡ Send Magic Packet' }
  );
  if (mac && mac.trim()) {
    await window.triggerWakeOnLan(mac.trim());
  }
};

window.setDeviceRoutingPolicy = async function(ip, policy, name = '', opts = {}) {
  const batchSilent = Boolean(opts?.batchSilent);
  const isSplitPopup = Boolean(state.cardPopup?.active && state.cardPopup.cardId === 'split-devices');
  const devices = state.splitTunnel?.devices || [];
  const rules = state.splitTunnel?.rules || [];
  const matchDev = devices.find(d => d.ip === ip);
  const matchRule = rules.find(r => r.ip === ip);
  const rawPrev = matchDev?.policy || matchRule?.policy || (matchDev?.bypassed ? 'wan' : (matchRule ? 'wan' : 'vpn'));
  const prevPolicy = rawPrev === 'vpn_only' ? 'vpn_strict' : rawPrev;

  const findDeviceListScroller = (root) => {
    if (!root) return null;
    const divs = root.querySelectorAll('div[style*="overflow-y"]');
    for (const el of divs) {
      if (String(el.style?.maxHeight || '').includes('360px')) return el;
    }
    return null;
  };

  try {
    const res = await callRpc('setDevicePolicy', { ip, policy, name });
    if (res && res.status === 'ok') {
      if (batchSilent) return true;
      const polLabels = {
        vpn: '🛡️ Route via VPN',
        wan: '🌐 Direct WAN Bypass',
        vpn_strict: '🔒 VPN-Only Strict',
        block: '🚫 Pause Internet (LAN-Only)'
      };
      showToast(res.message || `Updated ${name || ip} to ${polLabels[policy] || policy}`, 'success');
      if (isSplitPopup && prevPolicy && prevPolicy !== policy) {
        recordPopupUndo(`Revert ${name || ip} policy to ${prevPolicy}`, async () => {
          await callRpc('setDevicePolicy', { ip, policy: prevPolicy, name });
          await fetchRouteData('split-tunnel', { silent: true });
        });
      }
      const popBody = isSplitPopup ? document.querySelector('#card-popup-backdrop .card-popup-body') : null;
      const savedPopupScroll = popBody ? popBody.scrollTop : 0;
      const devScroller = findDeviceListScroller(popBody);
      const savedDevScroll = devScroller ? devScroller.scrollTop : 0;
      if (savedPopupScroll > 0) state._preservePopupScrollTop = savedPopupScroll;

      await fetchRouteData('split-tunnel', { silent: true });
      renderContentArea();

      if (isSplitPopup && state.cardPopup?.active && state.cardPopup.cardId === 'split-devices') {
        const restoreScrolls = () => {
          const newPopBody = document.querySelector('#card-popup-backdrop .card-popup-body');
          if (newPopBody && savedPopupScroll > 0) newPopBody.scrollTop = savedPopupScroll;
          const newDevScroller = findDeviceListScroller(newPopBody);
          if (newDevScroller && savedDevScroll > 0) newDevScroller.scrollTop = savedDevScroll;
        };
        restoreScrolls();
        if (typeof requestAnimationFrame === 'function') {
          requestAnimationFrame(restoreScrolls);
        }
      }
    } else {
      if (!batchSilent && res?.status !== 'busy') {
        showToast(res?.message || 'Could not update device routing policy.', 'error');
        if (isSplitPopup) renderContentArea();
      }
      return false;
    }
    return true;
  } catch (e) {
    if (!batchSilent) {
      showToast('Device policy update failed: ' + e.message, 'error');
      if (isSplitPopup) renderContentArea();
    }
    return false;
  }
};

window.promptEmergencyClearCredentials = async function() {
  const step1 = await showCockpitConfirm(
    'This action removes all stored VPN private keys, API tokens, and imported .conf / .ovpn profiles from /etc/wgopilot while keeping WGOPilot installed on your router.\n\n' +
    '🔒 Recommended First Step: Would you like to create and download a passphrase-encrypted Backup Snapshot (.tar.gz.enc) to your PC before clearing stored keys?',
    { title: '🔒 Download Encrypted Backup Snapshot First?', confirmText: '🔒 Create & Download Encrypted Backup First', cancelText: 'Continue Without Backup' }
  );
  if (step1) {
    try {
      const res = await callRpc('createBackup');
      if (res && res.status === 'ok' && res.filename) {
        await downloadBackup(res.filename);
      } else {
        await createBackup();
      }
    } catch (e) {}
  }
  const confirmWord = await showCockpitPrompt(
    'To confirm clearing all stored Vault keys, tokens, and tunnel profiles (while keeping the WGOPilot app installed), type CLEAR below:',
    '',
    { title: '🧹 Confirm Clear All Stored Keys & Profiles', placeholder: 'Type CLEAR to confirm', okText: '🧹 Clear Stored Keys Now' }
  );
  if (String(confirmWord || '').trim().toUpperCase() !== 'CLEAR') {
    showToast('Action cancelled — no keys or profiles were removed.', 'info');
    return;
  }
  try {
    showFlightProgressModal('🧹 Clearing Stored Keys & Profiles...', 'Disconnecting active tunnel and removing stored credentials & profiles...', 0);
    const res = await callRpc('emergencyClearCredentials', { confirm: 'CLEAR' });
    if (res && res.status === 'ok') {
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(res.message || '🧹 All stored VPN keys, tokens, and profiles have been cleared.', 'success');
    } else {
      hideFlightProgressModal();
      showToast(res?.message || 'Could not clear stored credentials.', 'error');
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Clear credentials error: ' + e.message, 'error');
  }
};

window.showRamCeilingModal = function(res = {}, opts = {}) {
  const existing = document.getElementById('wgopilot-ram-ceiling-modal');
  if (existing) existing.remove();

  const maxPct = Number(res.max_ram_pct || state.settings?.max_ram_pct || state.status?.max_ram_pct || COCKPIT_DEFAULTS.MAX_RAM_PCT);
  const usedPct = Number(res.used_ram_pct ?? state.status?.ram_used_pct ?? maxPct);
  const loadedCnt = Number(res.domains_count || 0);
  const rawCnt = Number(res.raw_domains_count || 0);
  const nextPct = Math.min(90, maxPct + 5);
  const isDns = opts.context === 'dns_shield' || (!opts.context && loadedCnt > 0);
  const retryMode = opts.mode || state.settings?.dns_shield_mode || state.status?.dns_shield_mode || '';
  const retryCustomUrl = opts.customUrl !== undefined
    ? String(opts.customUrl || '')
    : String(state.settings?.DNS_SHIELD_URL || state.settings?.dns_shield_url || '');
  const onRetry = typeof opts.onRetry === 'function' ? opts.onRetry : null;

  const { overlay, card: ramCard } = createCockpitOverlay('wgopilot-ram-ceiling-modal', {
    maxWidth: '600px',
    border: '1px solid rgba(245,158,11,0.5)',
    zIndex: 10050,
    padding: '22px'
  });

  ramCard.innerHTML = `
      <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:12px;">
        <div style="display:flex;align-items:center;gap:10px;">
          <span style="font-size:24px;">🧠</span>
          <div>
            <div style="font-size:16px;font-weight:800;color:var(--status-amber);">Max Router RAM Usage Ceiling (${maxPct}%) Reached</div>
            <div style="font-size:12px;color:var(--text-muted);margin-top:2px;">Current Router Memory Usage: <strong>${usedPct}%</strong> • Configured Ceiling: <strong>${maxPct}%</strong></div>
          </div>
        </div>
        <button type="button" class="hud-toggle-btn" id="btn-close-ram-modal" style="padding:4px 10px;font-size:12px;">✕</button>
      </div>
      <div style="padding:12px 14px;background:rgba(245,158,11,0.09);border-left:3px solid var(--status-amber);border-radius:var(--radius-sm);font-size:12.5px;color:var(--text-main);line-height:1.5;margin-bottom:16px;">
        <div><strong>What Happened:</strong> ${escapeHtml(res.message || `This task reached your configured Max Router RAM Usage Ceiling (${maxPct}%).`)}</div>
        ${isDns && rawCnt > loadedCnt ? `<div style="margin-top:6px;color:var(--text-muted);">Loaded <strong>${loadedCnt.toLocaleString()}</strong> of <strong>${rawCnt.toLocaleString()}</strong> domains into <code>/tmp</code> RAM so your router never runs out of memory or crashes.</div>` : ''}
        <div style="margin-top:6px;color:var(--text-muted);"><strong>Choose how you would like to proceed right here:</strong></div>
      </div>
      <div style="display:flex;flex-direction:column;gap:8px;">
        ${isDns ? `
          <button type="button" class="hud-toggle-btn" id="btn-ram-keep-capped" style="justify-content:flex-start;text-align:left;padding:10px 14px;color:var(--status-emerald);border-color:rgba(16,185,129,0.4);font-weight:800;">
            ✅ Keep Capped List (${loadedCnt.toLocaleString()} Domains — Safe &amp; Recommended)
          </button>
          <button type="button" class="hud-toggle-btn" id="btn-ram-switch-malware" style="justify-content:flex-start;text-align:left;padding:10px 14px;color:var(--accent-cyan);border-color:rgba(0,180,216,0.4);font-weight:700;">
            🛡️ Switch to Lightweight Malware-Only List (Compact Threat List — Lowest RAM Usage)
          </button>
        ` : ''}
        <button type="button" class="hud-toggle-btn" id="btn-ram-open-cleanup" style="justify-content:flex-start;text-align:left;padding:10px 14px;color:var(--accent-cyan);border-color:rgba(0,180,216,0.4);font-weight:700;">
          🧹 Free /tmp RAM Now (Open Report &amp; Temp File Cleanup Popup Right Here)
        </button>
        <div style="display:flex;gap:8px;flex-wrap:wrap;">
          ${maxPct < 90 ? `
            <button type="button" class="hud-toggle-btn" id="btn-ram-raise-ceiling" style="flex:1 1 220px;justify-content:center;padding:10px 14px;color:var(--status-amber);border-color:rgba(245,158,11,0.45);font-weight:800;">
              ⬆️ Raise RAM Ceiling to ${nextPct}% &amp; Retry
            </button>
          ` : ''}
          <button type="button" class="hud-toggle-btn" id="btn-ram-open-settings" style="flex:1 1 200px;justify-content:center;padding:10px 14px;font-weight:700;">
            🛡️ Open Threat Shield &amp; RAM Ceiling Popup
          </button>
        </div>
      </div>
  `;

  document.body.appendChild(overlay);
  if (typeof window.applyDiscreetModeToDom === 'function') window.applyDiscreetModeToDom(overlay);

  const close = () => overlay.remove();
  overlay.querySelector('#btn-close-ram-modal')?.addEventListener('click', close);
  overlay.querySelector('#btn-ram-keep-capped')?.addEventListener('click', () => {
    close();
    showToast(`✅ Keeping safe RAM-capped list (${loadedCnt.toLocaleString()} domains).`, 'success');
  });
  overlay.querySelector('#btn-ram-switch-malware')?.addEventListener('click', async () => {
    close();
    const sel = getActiveEl('set-DNS_SHIELD_MODE');
    if (sel) sel.value = 'malware';
    await window.saveDnsShieldUI('set-DNS_SHIELD_MODE', 'set-DNS_SHIELD_URL', 'malware', retryCustomUrl);
  });
  overlay.querySelector('#btn-ram-open-cleanup')?.addEventListener('click', () => {
    close();
    if (typeof window.openCardPopup === 'function') window.openCardPopup('settings-report-cleanup');
  });
  overlay.querySelector('#btn-ram-open-settings')?.addEventListener('click', () => {
    close();
    if (typeof window.openCardPopup === 'function') window.openCardPopup('settings-card-shield');
  });
  overlay.querySelector('#btn-ram-raise-ceiling')?.addEventListener('click', async () => {
    close();
    const ok = await applySetting('MAX_RAM_PCT', String(nextPct));
    if (!ok) return;
    if (onRetry) {
      await onRetry();
    } else if (isDns) {
      const effMode = (retryMode && retryMode !== 'off') ? retryMode : (getActiveEl('set-DNS_SHIELD_MODE')?.value || 'ads');
      await window.saveDnsShieldUI('set-DNS_SHIELD_MODE', 'set-DNS_SHIELD_URL', effMode, retryCustomUrl);
    } else if (opts.context === 'debug_recorder' && typeof window.startSupportDebugTrace === 'function') {
      await window.startSupportDebugTrace('diag-support-debug');
    } else if (opts.context === 'capsule') {
      const capBtn = document.querySelector('#wgopilot-travel-capsule-modal #btn-capsule-create');
      if (capBtn) capBtn.click();
      else if (typeof window.openTravelCapsuleModal === 'function') window.openTravelCapsuleModal();
    }
  });
};

window.downloadTextFileHelper = function(filename, textContent) {
  downloadBlobFile(filename, textContent, 'text/plain;charset=utf-8', 500);
};

window.downloadBase64FileHelper = function(filename, b64Data) {
  const binStr = atob(b64Data);
  const bytes = new Uint8Array(binStr.length);
  for (let i = 0; i < binStr.length; i++) bytes[i] = binStr.charCodeAt(i);
  downloadBlobFile(filename, bytes, 'application/octet-stream', 500);
};

window.downloadCapsuleFileHelper = async function(filename, b64Data, downloadUrl) {
  const outName = filename || 'sys-gateway-diag.bin';
  if (downloadUrl) {
    try {
      const resp = await fetch(downloadUrl, { credentials: 'same-origin' });
      if (!resp.ok) {
        throw new Error(`HTTP ${resp.status} (temporary download link may have expired after 120s)`);
      }
      const blob = await resp.blob();
      downloadBlobFile(outName, blob, 'application/octet-stream', 500);
      return true;
    } catch (err) {
      showToast('Capsule download failed: ' + err.message, 'error');
      return false;
    }
  }
  if (b64Data) {
    window.downloadBase64FileHelper(outName, b64Data);
    return true;
  }
  return false;
};


// ==============================================================================
// Guided Safety Briefing & Control Lock Gate
// ==============================================================================
window.openStealthSafetyBriefingModal = async function() {
  const existing = document.getElementById('wgopilot-stealth-briefing-modal');
  if (existing) existing.remove();

  let briefingData = null;
  try {
    if (typeof ensureDocsLoaded === 'function') {
      await ensureDocsLoaded();
    }
    if (typeof window.getStealthSafetyBriefingData === 'function') {
      briefingData = await window.getStealthSafetyBriefingData();
    }
  } catch (e) {
    console.warn('Failed to load briefing data:', e);
  }

  const isAcked = isStealthSafetyAcked();

  const { overlay, card: briefCard } = createCockpitOverlay('wgopilot-stealth-briefing-modal', {
    maxWidth: '760px',
    border: '1px solid rgba(0,180,216,0.45)',
    zIndex: 10050,
    padding: '22px'
  });
  briefCard.style.display = 'flex';
  briefCard.style.flexDirection = 'column';
  briefCard.style.maxHeight = '92vh';

  const bodyContent = briefingData?.html || `
    <div style="padding:14px;background:var(--bg-surface-recessed);border-radius:var(--radius-sm);color:var(--text-main);font-size:12.5px;">
      <p><strong>📘 Guided Safety Briefing:</strong> Advanced travel, physical tamper, and anti-DPI protections.</p>
    </div>
  `;

  briefCard.innerHTML = `
      <!-- Header -->
      <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:12px;padding-bottom:12px;border-bottom:1px solid var(--border-subtle);">
        <div>
          <div style="font-size:17px;font-weight:800;color:var(--text-main);display:flex;align-items:center;gap:8px;">
            <span>📘</span> Guided Safety Briefing &amp; Travel Protection Controls
          </div>
          <div style="font-size:12px;color:var(--text-muted);margin-top:3px;">
            Independent control breakdown, misconfiguration recovery escape hatches, and combined setup profiles
          </div>
        </div>
        <button type="button" class="hud-toggle-btn" id="btn-close-stealth-briefing-x" style="padding:4px 10px;font-size:12px;">✕</button>
      </div>

      <!-- Scrollable Briefing Content -->
      <div style="overflow-y:auto;flex:1 1 auto;padding-right:4px;margin-bottom:14px;">
        ${bodyContent}
      </div>

      <!-- Bottom Acknowledgment Bar -->
      <div style="padding-top:14px;border-top:1px solid var(--border-subtle);background:var(--bg-card);">
        <label style="display:flex;align-items:flex-start;gap:10px;cursor:pointer;user-select:none;font-size:12px;color:var(--text-main);line-height:1.45;margin-bottom:12px;">
          <input type="checkbox" id="chk-stealth-briefing-ack" style="margin-top:2px;width:16px;height:16px;cursor:pointer;" ${isAcked ? 'checked' : ''}>
          <span>I have read and understand how each control works independently and together, and understand that improper configuration can lock the interface or remove WGOPilot™ if triggered without a verified backup snapshot.</span>
        </label>
        <div style="display:flex;gap:10px;justify-content:flex-end;align-items:center;flex-wrap:wrap;">
          <button type="button" class="hud-toggle-btn" id="btn-cancel-stealth-briefing" style="padding:8px 14px;font-size:12px;color:var(--text-muted);">
            Close
          </button>
          <button type="button" class="hud-toggle-btn" id="btn-confirm-stealth-briefing" ${isAcked ? '' : 'disabled'} style="background:var(--accent-cyan);color:var(--accent-contrast-text,#040914);font-weight:800;font-size:12px;padding:8px 18px;border-color:rgba(0,180,216,0.6);opacity:${isAcked ? '1' : '0.5'};cursor:${isAcked ? 'pointer' : 'not-allowed'};">
            ✅ Acknowledge &amp; Unlock Controls
          </button>
        </div>
      </div>
  `;

  document.body.appendChild(overlay);

  const chk = overlay.querySelector('#chk-stealth-briefing-ack');
  const btnConfirm = overlay.querySelector('#btn-confirm-stealth-briefing');
  const btnCloseX = overlay.querySelector('#btn-close-stealth-briefing-x');
  const btnCancel = overlay.querySelector('#btn-cancel-stealth-briefing');

  if (chk && btnConfirm) {
    chk.addEventListener('change', () => {
      btnConfirm.disabled = !chk.checked;
      btnConfirm.style.opacity = chk.checked ? '1' : '0.5';
      btnConfirm.style.cursor = chk.checked ? 'pointer' : 'not-allowed';
    });
    btnConfirm.addEventListener('click', async () => {
      overlay.remove();
      await window.setStealthAckUI(true);
    });
  }

  btnCloseX?.addEventListener('click', () => overlay.remove());
  btnCancel?.addEventListener('click', () => overlay.remove());
};

window.setStealthAckUI = async function(ack) {
  const val = ack ? '1' : '0';
  try {
    const res = await callRpc('acknowledgeStealthBriefing', { ack: val });
    if (!res || res.status !== 'ok') {
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Failed to update briefing acknowledgment — controls remain unchanged.', 'error');
      }
      renderContentArea();
      return false;
    }
    if (ack) {
      safeStorageSet('localStorage', 'sys_gw_safety_ack', '1');
    } else {
      safeStorageRemove('localStorage', 'sys_gw_safety_ack');
    }
    safeStorageRemove('localStorage', 'wgopilot_stealth_ack');
    if (state.settings) {
      state.settings.stealth_ack = !!ack;
      state.settings.STEALTH_ACK = val;
    }
    if (state.status) state.status.stealth_ack = !!ack;
    showToast(ack ? '🔓 Safety Briefing acknowledged — Cover Mode, Capsule & Reset Trigger controls unlocked.' : '🔒 Cover Mode, Capsule & Reset Trigger controls locked and greyed out.', ack ? 'success' : 'info');
    renderContentArea();
    return true;
  } catch (err) {
    showToast('Failed to update briefing acknowledgment — controls remain unchanged: ' + (err?.message || err), 'error');
    renderContentArea();
    return false;
  }
};

window.openTravelCapsuleModal = async function() {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return;
  }
  const existing = document.getElementById('wgopilot-travel-capsule-modal');
  if (existing) existing.remove();

  let channels = [];
  let anyConfigured = false;
  try {
    const chRes = await callRpc('getCapsuleChannels');
    if (chRes && Array.isArray(chRes.channels)) {
      channels = chRes.channels;
      anyConfigured = Boolean(chRes.any_configured);
    }
  } catch (e) {}

  let capsuleState = {
    verified: false,
    downloaded: false,
    notified: false,
    usedChannels: false,
    filename: 'sys-gateway-diag.bin',
    guideFilename: 'gateway-restore-guide.txt',
    restoreGuide: '',
    dataB64: '',
    downloadUrl: '',
    sha256: '',
    size: 0
  };

  const { overlay, card: capCard } = createCockpitOverlay('wgopilot-travel-capsule-modal', {
    maxWidth: '680px',
    border: '1px solid rgba(245,158,11,0.45)',
    zIndex: 10040,
    padding: '22px'
  });

  const popupLabelMap = {
    'notif-engine': '🔔 Open Push & Email Alerts Popup Right Here',
    'settings-card-shield': '🛡️ Open Threat Shield & Max RAM Ceiling Popup Right Here',
    'settings-core': '🛡️ Open Threat Shield & Max RAM Ceiling Popup Right Here',
    'settings-report-cleanup': '🧹 Open Report & Temp File Cleanup Popup Right Here',
    'maint-repair': '🛠️ Open Self-Healing Repair Wizard Popup Right Here'
  };

  capCard.innerHTML = `
      <div style="display:flex;justify-content:space-between;align-items:flex-start;gap:12px;margin-bottom:12px;">
        <div>
          <div style="font-size:17px;font-weight:800;color:var(--text-main);display:flex;align-items:center;gap:8px;">
            <span>🧳</span> Encrypted System Snapshot Capsule &amp; Secondary Privacy Login
          </div>
          <div style="font-size:12px;color:var(--text-muted);margin-top:3px;">
            Self-contained AES-256-CBC archive (<code>sys-gateway-diag.bin</code>) of WGOPilot™, Web Cockpit, Admin Web UI menu hooks, Hardware Vault keys, profiles, and UCI/cron settings
          </div>
        </div>
        <button type="button" class="hud-toggle-btn" id="btn-close-capsule-modal" style="padding:4px 10px;font-size:12px;">✕</button>
      </div>

      <!-- Special-Circumstances Advisory Notice -->
      <div style="padding:11px 14px;background:rgba(245,158,11,0.1);border-left:3px solid var(--status-amber);border-radius:var(--radius-sm);font-size:12px;color:var(--text-main);line-height:1.45;margin-bottom:14px;">
        <strong>⚠️ Special-Circumstances Advisory:</strong> This tool is designed for travel, lost or stolen router protection, and physical tamper defense where you need a complete, cryptographically verified backup of your entire WGOPilot™ installation (including the app binaries, Web Cockpit, Admin Web UI menu hooks, and all credentials/profiles) packaged in an encrypted archive (<code>sys-gateway-diag.bin</code>) before optionally sanitizing or removing WGOPilot™ from the router. <strong>Manual uninstall in Step 3 is automatically blocked if encryption, round-trip verification, download, or notification delivery fails.</strong><br>
        <span style="display:inline-block;margin-top:4px;color:var(--status-amber);font-weight:700;">🚨 Important Step 4 (Secondary Privacy Login / Emergency Trigger) Exception:</span> Unlike Step 3 manual uninstall, triggering <strong>Step 4 (Secondary Privacy Login or Physical 3-Press Router Button)</strong> prioritizes your immediate personal safety and device protection, and <strong>will execute zero-trace removal regardless of whether the live 10-second notification push succeeds or fails</strong>. Always keep a verified off-device copy of <code>sys-gateway-diag.bin</code> (or enable Periodic Auto-Sync) beforehand!
      </div>

      <!-- Failure Diagnostic + In-Place Fix Banner (Hidden until an error occurs) -->
      <div id="capsule-error-box" style="display:none;padding:12px 14px;background:rgba(239,68,68,0.12);border:1px solid rgba(239,68,68,0.45);border-left:4px solid var(--status-coral);border-radius:var(--radius-sm);margin-bottom:14px;">
        <div id="capsule-error-title" style="font-size:13px;font-weight:800;color:var(--status-coral);margin-bottom:4px;">❌ Step Failed</div>
        <div id="capsule-error-msg" style="font-size:12px;color:var(--text-main);margin-bottom:6px;"></div>
        <div id="capsule-error-fix" style="font-size:12px;color:var(--text-muted);margin-bottom:10px;"></div>
        <div style="display:flex;gap:8px;flex-wrap:wrap;" id="capsule-error-actions"></div>
      </div>

      <!-- STEP 1: Encrypt, Verify in RAM & Download to PC -->
      <div id="capsule-step-1" style="padding:14px;background:var(--bg-surface-recessed);border:1px solid var(--border-subtle);border-radius:var(--radius-sm);margin-bottom:12px;">
        <div style="font-size:12.5px;font-weight:800;color:var(--accent-cyan);margin-bottom:8px;">
          STEP 1 — Create, Cryptographically Verify in RAM &amp; Download to Device
        </div>
        <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;">
          <input id="capsule-passphrase-input" type="password" class="cockpit-input" placeholder="Enter encryption passphrase (min 4 characters)" style="flex:1 1 240px;font-size:12.5px;">
          <button type="button" class="hud-toggle-btn" id="btn-capsule-create" style="background:var(--accent-cyan);color:var(--accent-contrast-text,#040914);font-weight:800;padding:8px 16px;">
            🔒 Create &amp; Verify Capsule (sys-gateway-diag.bin)
          </button>
        </div>
        <div id="capsule-verify-status" style="display:none;margin-top:10px;padding:10px 12px;background:rgba(16,185,129,0.1);border:1px solid rgba(16,185,129,0.35);border-radius:var(--radius-sm);font-size:12px;color:var(--text-main);"></div>
      </div>

      <!-- STEP 2: Optional Off-Device Notification Channel Delivery -->
      <div style="padding:14px;background:var(--bg-surface-recessed);border:1px solid var(--border-subtle);border-radius:var(--radius-sm);margin-bottom:12px;">
        <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;margin-bottom:8px;">
          <div style="font-size:12.5px;font-weight:800;color:var(--accent-cyan);">
            STEP 2 (Optional) — Send Encrypted Capsule &amp; Sanitized Restore Guide to Notification Channels
          </div>
          <button type="button" class="hud-toggle-btn" id="btn-capsule-config-notif" style="font-size:11px;padding:4px 10px;color:var(--accent-cyan);">
            🔔 Configure Channels In-Place
          </button>
        </div>
        <div style="font-size:11.5px;color:var(--text-muted);margin-bottom:8px;">
          Select 1 or more configured channels to receive an off-router copy of <code>sys-gateway-diag.bin</code> plus the sanitized 1-line restore instructions (zero VPN/WGOPilot™ terms):
        </div>
        <div id="capsule-channels-list" style="display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:6px;margin-bottom:10px;">
          ${channels.map(ch => `
            <label style="display:flex;align-items:center;gap:8px;padding:7px 10px;background:var(--bg-card);border:1px solid ${ch.configured ? 'rgba(0,180,216,0.35)' : 'var(--border-subtle)'};border-radius:var(--radius-sm);font-size:12px;cursor:${ch.configured ? 'pointer' : 'not-allowed'};opacity:${ch.configured ? '1' : '0.6'};">
              <input type="checkbox" class="capsule-ch-cb" value="${escapeHtml(ch.id)}" ${ch.configured ? 'checked' : 'disabled'}>
              <div style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">
                <div style="font-weight:700;color:var(--text-main);">${escapeHtml(ch.label)}</div>
                <div style="font-size:10.5px;color:var(--text-dim);">${ch.configured ? '🟢 Ready' : '⚪ Not configured'}</div>
              </div>
            </label>
          `).join('')}
        </div>
        <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
          <button type="button" class="hud-toggle-btn" id="btn-capsule-dispatch" ${!anyConfigured ? 'disabled' : ''} style="color:var(--accent-cyan);border-color:rgba(0,180,216,0.45);font-weight:800;padding:7px 14px;">
            📤 Send Capsule + Sanitized Restore Guide to Selected Channels
          </button>
          <span id="capsule-dispatch-status" style="font-size:12px;color:var(--text-muted);"></span>
        </div>
      </div>

      <!-- STEP 3: Sanitized Restore Guide Preview & Receipt Confirmation Before Uninstall -->
      <div style="padding:14px;background:var(--bg-surface-recessed);border:1px solid var(--border-subtle);border-radius:var(--radius-sm);">
        <div style="font-size:12.5px;font-weight:800;color:var(--status-amber);margin-bottom:8px;">
          STEP 3 — Receipt Confirmation &amp; Optional Clean Uninstall
        </div>
        <div style="font-size:11.5px;color:var(--text-muted);margin-bottom:8px;">
          🔑 <strong>Post-Restore Password Reminder:</strong> When triggered via the Web Cockpit or LuCI using your dedicated <strong>Secondary Privacy Password</strong>, your normal <code>root</code> admin password stays unchanged so you keep SSH recovery access. (If optional SSH Privacy Login was armed in Step 4, update your SSH password after restoring.)
        </div>
        <div id="capsule-guide-preview" style="display:none;margin-bottom:10px;">
          <div style="font-size:11px;color:var(--text-muted);margin-bottom:4px;">Sanitized <code>gateway-restore-guide.txt</code> (downloaded to your device &amp; sent with notifications):</div>
          <pre id="capsule-guide-pre" style="margin:0;padding:8px 10px;background:var(--bg-card);border:1px solid var(--border-subtle);border-radius:var(--radius-sm);font-family:var(--font-mono);font-size:11px;color:var(--accent-cyan);white-space:pre-wrap;word-break:break-all;"></pre>
        </div>

        <div style="display:flex;flex-direction:column;gap:8px;margin-bottom:12px;">
          <label style="display:flex;align-items:flex-start;gap:8px;font-size:12px;color:var(--text-main);cursor:pointer;">
            <input type="checkbox" id="capsule-ack-download" style="margin-top:2px;">
            <span>I confirm that <code>sys-gateway-diag.bin</code> and <code>gateway-restore-guide.txt</code> have been downloaded to my computer/device.</span>
          </label>
          <label id="capsule-ack-notify-row" style="display:${anyConfigured ? 'flex' : 'none'};align-items:flex-start;gap:8px;font-size:12px;color:var(--text-main);cursor:pointer;">
            <input type="checkbox" id="capsule-ack-notify" style="margin-top:2px;">
            <span>I confirm that I have received the encrypted capsule and sanitized restore instructions on my notification channel(s).</span>
          </label>
        </div>

        <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;justify-content:space-between;">
          <input id="capsule-uninstall-word" type="text" class="cockpit-input" placeholder="Type UNINSTALL to unlock removal" style="width:230px;font-size:12px;font-family:var(--font-mono);">
          <div style="display:flex;gap:8px;flex-wrap:wrap;">
            <button type="button" class="hud-toggle-btn" id="btn-capsule-keep" style="color:var(--status-emerald);border-color:rgba(16,185,129,0.4);font-weight:800;padding:8px 14px;">
              ✅ Keep WGOPilot Installed (Done)
            </button>
            <button type="button" class="hud-toggle-btn" id="btn-capsule-uninstall" disabled style="color:var(--status-coral);border-color:rgba(239,68,68,0.45);font-weight:800;padding:8px 14px;opacity:0.5;">
              🗑️ Uninstall WGOPilot Now
            </button>
          </div>
        </div>
      </div>

      <!-- STEP 4: One-Off (Duress) Password & Pre-Staged Periodic Capsule Auto-Sync -->
      ${(() => {
        const dOn = Boolean(state.status?.duress_enabled || state.settings?.duress_enabled);
        const dSsh = Boolean(state.status?.duress_ssh_enabled || state.settings?.duress_ssh_enabled);
        const dSched = String(state.status?.duress_sync_schedule || state.settings?.duress_sync_schedule || 'off');
        const dOnlyChg = state.status?.duress_sync_only_changed !== undefined ? Boolean(state.status.duress_sync_only_changed) : true;
        const dLast = String(state.status?.duress_last_sync_time || state.settings?.duress_last_sync_time || '');
        const dBtnMode = String(state.status?.duress_button_mode || state.settings?.duress_button_mode || 'off');
        return `
          <div style="margin-top:12px;padding:14px;background:var(--bg-surface-recessed);border:1px solid ${dOn ? 'rgba(16,185,129,0.45)' : 'var(--border-subtle)'};border-radius:var(--radius-sm);">
            <div style="display:flex;justify-content:space-between;align-items:center;gap:8px;flex-wrap:wrap;margin-bottom:6px;">
              <div style="font-size:12.5px;font-weight:800;color:var(--accent-cyan);display:flex;align-items:center;gap:6px;">
                <span>🛡️</span> STEP 4 (Optional) — Secondary Privacy Login &amp; Periodic Encrypted Capsule Auto-Sync
              </div>
              <span id="duress-status-badge" class="${dOn ? 'badge-pass' : 'badge-neutral'}" style="font-size:10.5px;">
                ${dOn ? `🟢 ARMED${dSsh ? ' (+SSH)' : ''}${dLast ? ` • Last Sync: ${escapeHtml(dLast)}` : ''}` : '⚪ DISARMED'}
              </span>
            </div>
            <div style="font-size:11.5px;color:var(--text-muted);line-height:1.45;margin-bottom:8px;">
              When armed, logging into the router (in LuCI, Web Cockpit, or optionally SSH) with your dedicated <strong>Secondary Privacy / Duress Password</strong> (distinct from your normal admin password, so login typos never trigger a reset) smoothly opens a clean stock OpenWrt® screen while a self-deleting RAM script pushes any latest delta of <code>sys-gateway-diag.bin</code> (10s max timeout), removes all WGOPilot™ &amp; VPN files/cron/UCI stanzas, and clears <code>logread</code>, <code>dmesg</code>, <code>.ash_history</code>, and browser storage.<br>
              <span style="color:var(--status-emerald);font-weight:700;">🔒 Zero-Plaintext Security:</span> Your Secondary Privacy Password is <strong>never stored in reversible form</strong>—only a 1,000-round salted SHA-256 digest (rate-limited per-IP &amp; globally) is stored.
            </div>
            <div style="padding:8px 10px;margin-bottom:10px;border-radius:var(--radius-sm);background:rgba(245,158,11,0.08);border:1px solid rgba(245,158,11,0.35);font-size:11px;color:var(--text-main);line-height:1.45;">
              <strong style="color:var(--status-amber);">⚠️ Safety Precautions (So You Never Lock Yourself Out):</strong>
              <ul style="margin:4px 0 0 16px;padding:0;">
                <li><strong>Executes Regardless of Live Send Failure:</strong> To protect your credentials during an active inspection or tampering, Step 4 Secondary Privacy Login &amp; Button triggers <strong>always complete clean sanitization even if the router is offline or the 10-second notification send fails</strong>. Always confirm you received your pre-staged or periodic <code>sys-gateway-diag.bin</code> copy beforehand!</li>
                <li><strong>Use the Practice Test Box Below:</strong> Never test your Secondary Privacy Password on the real Login screen while Armed—use the <strong>🧪 Practice Test Privacy Login</strong> box below for safe dry-runs.</li>
                <li><strong>Post-Reset Root Password:</strong> Your normal <code>root</code> admin password remains unchanged when triggered via the Web Cockpit or LuCI so you never lose SSH recovery access.</li>
              </ul>
            </div>
            <div style="padding:8px 10px;margin-bottom:10px;border-radius:var(--radius-sm);background:rgba(0,180,216,0.08);border:1px solid rgba(0,180,216,0.35);font-size:11px;color:var(--text-main);line-height:1.45;">
              <strong style="color:var(--accent-cyan);">🛡️ 10-Layer Hardware &amp; Flash Credential Sanitization:</strong>
              <div style="margin-top:3px;color:var(--text-muted);">
                Emergency removal triggers execute a deep, multi-tier hardware sanitization to prevent post-tamper data recovery:
              </div>
              <ul style="margin:4px 0 0 16px;padding:0;color:var(--text-main);">
                <li><strong>Flash &amp; Storage Sanitization:</strong> Best-effort file overwrite-before-unlink + <code>/overlay</code> flash-balloon pass + <code>fstrim</code> (note: NAND/NOR flash wear-leveling may retain unallocated blocks; a full factory reset is recommended for maximum assurance).</li>
                <li><strong>Volatile Memory &amp; Cache Flushing:</strong> Kernel RAM cache release via <code>drop_caches=3</code>, active connection table flush via <code>nf_conntrack</code>, and <code>dnsmasq</code> in-RAM DNS query cache flush.</li>
                <li><strong>Console &amp; Boot Guards:</strong> OpenWrt® Failsafe Mode boot guard (<code>/lib/preinit/99_sys_failsafe_guard</code>, <code>ext4 / x86_64</code> rootfs only) and UART serial console login lock (<code>ttylogin=1</code>).</li>
                <li><strong>System &amp; Browser Residual Cleanup:</strong> <code>opkg</code> / <code>apk</code> package-status cleanup, pending UCI state cleanup in <code>/tmp/.uci/*</code>, and Web Cockpit browser disk-cache clearing via <code>Clear-Site-Data</code> header.</li>
              </ul>
            </div>
            <div style="display:grid;grid-template-columns:repeat(auto-fit,minmax(200px,1fr));gap:8px;margin-bottom:10px;">
              <div>
                <label class="form-label" style="font-size:11px;">Dedicated Secondary Privacy Password</label>
                <input id="duress-admin-pass" type="password" class="cockpit-input" placeholder="${dOn ? 'Stretched SHA-256 armed (enter to update)' : 'Enter dedicated privacy password'}" style="width:100%;font-size:12px;">
              </div>
              <div>
                <label class="form-label" style="font-size:11px;">Capsule Encryption Passphrase</label>
                <input id="duress-capsule-pass" type="password" class="cockpit-input" placeholder="Enter capsule encryption passphrase" style="width:100%;font-size:12px;">
              </div>
              <div>
                <label class="form-label" style="font-size:11px;">Dedicated SSH Privacy Password (Optional)</label>
                <input id="duress-ssh-pass" type="password" class="cockpit-input" placeholder="Required if SSH privacy login is enabled" style="width:100%;font-size:12px;">
              </div>
            </div>
            <div style="display:flex;gap:12px;align-items:center;flex-wrap:wrap;margin-bottom:10px;">
              <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;">
                <span style="font-size:11.5px;font-weight:700;color:var(--text-main);">🔄 Periodic Capsule Auto-Sync:</span>
                <select id="duress-sync-schedule" class="cockpit-select" style="width:auto;font-size:12px;">
                  <option value="off" ${dSched === 'off' ? 'selected' : ''}>⚪ On-Arm &amp; Manual Only (Off)</option>
                  <option value="6h" ${dSched === '6h' || dSched === '0 */6 * * *' ? 'selected' : ''}>⏱️ Every 6 Hours</option>
                  <option value="12h" ${dSched === '12h' || dSched === '0 */12 * * *' ? 'selected' : ''}>⏱️ Every 12 Hours</option>
                  <option value="daily" ${dSched === 'daily' || dSched === '30 3 * * *' ? 'selected' : ''}>📅 Daily at 03:30 AM</option>
                  <option value="weekly" ${dSched === 'weekly' || dSched === '30 3 * * 0' ? 'selected' : ''}>📅 Weekly (Sunday 03:30 AM)</option>
                </select>
              </div>
              <label style="display:flex;align-items:center;gap:6px;font-size:11.5px;color:var(--text-main);cursor:pointer;">
                <input type="checkbox" id="duress-only-changed" ${dOnlyChg ? 'checked' : ''}>
                <span>Only push notification when config/keys/notes changed (always updates local <code>.bin</code>)</span>
              </label>
              <label style="display:flex;align-items:center;gap:6px;font-size:11.5px;color:var(--text-main);cursor:pointer;" title="Sets /etc/shadow to your dedicated SSH privacy password so dropbear SSH logins with that password succeed on Try #1 and remove WGOPilot before the shell prompt appears (SSH key logins by the owner are unaffected).">
                <input type="checkbox" id="duress-ssh-enabled" ${dSsh ? 'checked' : ''}>
                <span>💻 Also Arm for SSH Password Logins (<code>dropbear</code>)</span>
              </label>
              <div style="display:flex;align-items:center;gap:6px;flex-wrap:wrap;width:100%;margin-top:4px;padding-top:6px;border-top:1px dashed var(--border-subtle);">
                <span style="font-size:11.5px;font-weight:700;color:var(--text-main);">🔘 Physical Router Button ("Panic / WPS 3-Press") Trigger:</span>
                <select id="duress-button-mode" class="cockpit-select" style="width:auto;font-size:12px;" title="Hooks /etc/rc.button/wps and /etc/rc.button/BTN_1 so pressing the physical WPS / Action button 3 times within 5 seconds triggers the selected emergency action without needing a phone or laptop.">
                  <option value="off" ${dBtnMode === 'off' ? 'selected' : ''}>⚪ Off (Button Disabled)</option>
                  <option value="discreet" ${dBtnMode === 'discreet' ? 'selected' : ''}>🕵️ 3-Press → Toggle Discreet Camouflage Mode</option>
                  <option value="clear_keys" ${dBtnMode === 'clear_keys' ? 'selected' : ''}>🔑 3-Press → Clear Stored Keys &amp; Profiles Only</option>
                  <option value="duress_capsule" ${dBtnMode === 'duress_capsule' ? 'selected' : ''}>🛡️ 3-Press → Full Capsule Push &amp; Best-Effort Clean Removal</option>
                </select>
                <button type="button" class="hud-toggle-btn" id="btn-duress-save-btnmode" style="color:var(--accent-cyan);font-weight:700;font-size:11px;padding:4px 10px;">Save Button Mode</button>
              </div>
            </div>
            <div style="display:flex;gap:8px;flex-wrap:wrap;align-items:center;margin-bottom:10px;">
              <button type="button" class="hud-toggle-btn" id="btn-duress-arm" style="background:var(--accent-cyan);color:var(--accent-contrast-text,#040914);font-weight:800;font-size:11.5px;padding:7px 14px;">
                🛡️ ${dOn ? 'Update Armed Privacy Login &amp; Sync Capsule' : 'Arm Secondary Privacy Login &amp; Pre-Stage Capsule'}
              </button>
              <button type="button" class="hud-toggle-btn" id="btn-duress-sync-now" ${!dOn ? 'disabled' : ''} style="color:var(--accent-cyan);border-color:rgba(0,180,216,0.45);font-weight:700;font-size:11.5px;padding:7px 12px;">
                📤 Sync &amp; Send Fresh Capsule Now (+ Download)
              </button>
              ${dOn ? `
                <button type="button" class="hud-toggle-btn" id="btn-duress-disarm" style="color:var(--status-coral);border-color:rgba(239,68,68,0.4);font-weight:700;font-size:11.5px;padding:7px 12px;">
                  ⚪ Disarm Secondary Privacy Login
                </button>
              ` : ''}
            </div>
            <div style="padding-top:8px;border-top:1px solid var(--border-subtle);display:flex;gap:8px;align-items:center;flex-wrap:wrap;">
              <input id="duress-test-input" type="password" class="cockpit-input" placeholder="Practice test your Secondary Privacy Password (safe dry run — no removal)" style="flex:1 1 240px;font-size:12px;">
              <button type="button" class="hud-toggle-btn" id="btn-duress-test" style="color:var(--status-amber);border-color:rgba(245,158,11,0.45);font-weight:800;font-size:11.5px;padding:6px 12px;">
                🧪 Practice Test Privacy Login
              </button>
            </div>
            <div id="duress-test-result" style="display:none;margin-top:8px;padding:8px 10px;border-radius:var(--radius-sm);font-size:11.5px;"></div>
          </div>
        `;
      })()}
  `;

  document.body.appendChild(overlay);
  if (typeof window.applyDiscreetModeToDom === 'function') window.applyDiscreetModeToDom(overlay);

  const showErrorDiagnostic = (res, fallbackStep = 'Operation', retryFn = null) => {
    const errBox = overlay.querySelector('#capsule-error-box');
    const errTitle = overlay.querySelector('#capsule-error-title');
    const errMsg = overlay.querySelector('#capsule-error-msg');
    const errFix = overlay.querySelector('#capsule-error-fix');
    const errActions = overlay.querySelector('#capsule-error-actions');
    if (!errBox) return;
    errBox.style.display = 'block';
    errTitle.textContent = `❌ ${res?.failed_step || fallbackStep} Failed — Uninstall Blocked for Safety`;
    errMsg.innerHTML = `<strong>What Failed:</strong> ${escapeHtml(res?.message || 'An unexpected error occurred.')}`;
    errFix.innerHTML = `<strong>How to Fix It:</strong> ${escapeHtml(res?.how_to_fix || 'Correct the issue above and click the button to retry.')}`;
    errActions.innerHTML = '';

    const fixPopup = res?.fix_popup || '';
    if (fixPopup) {
      const fixBtn = document.createElement('button');
      fixBtn.type = 'button';
      fixBtn.className = 'hud-toggle-btn';
      fixBtn.style.cssText = 'color:var(--accent-cyan);border-color:rgba(0,180,216,0.45);font-weight:800;font-size:12px;padding:6px 12px;';
      const targetPopup = fixPopup === 'settings-core' ? 'settings-card-shield' : fixPopup;
      fixBtn.textContent = popupLabelMap[targetPopup] || popupLabelMap[fixPopup] || `🔧 Open ${targetPopup} Card Right Here`;
      fixBtn.addEventListener('click', () => {
        overlay.remove();
        if (typeof window.openCardPopup === 'function') window.openCardPopup(targetPopup);
      });
      errActions.appendChild(fixBtn);
    }
    if (res?.capped_by_ram && typeof window.showRamCeilingModal === 'function') {
      const ramBtn = document.createElement('button');
      ramBtn.type = 'button';
      ramBtn.className = 'hud-toggle-btn';
      ramBtn.style.cssText = 'color:var(--status-amber);border-color:rgba(245,158,11,0.45);font-weight:800;font-size:12px;padding:6px 12px;';
      ramBtn.textContent = '🧠 Open RAM Ceiling Options';
      const defaultCapsuleRetry = () => {
        const btn = overlay.querySelector('#btn-capsule-create');
        if (btn && document.body.contains(btn)) btn.click();
        else if (typeof window.openTravelCapsuleModal === 'function') window.openTravelCapsuleModal();
      };
      ramBtn.addEventListener('click', () => window.showRamCeilingModal(res, { context: 'capsule', onRetry: retryFn || defaultCapsuleRetry }));
      errActions.appendChild(ramBtn);
    }
  };

  const clearErrorDiagnostic = () => {
    const errBox = overlay.querySelector('#capsule-error-box');
    if (errBox) errBox.style.display = 'none';
  };

  const updateUninstallButtonState = () => {
    const ackDl = Boolean(overlay.querySelector('#capsule-ack-download')?.checked);
    const ackNotifRow = overlay.querySelector('#capsule-ack-notify-row');
    const needNotifAck = capsuleState.usedChannels || (ackNotifRow && ackNotifRow.style.display !== 'none' && capsuleState.notified);
    const ackNotif = !needNotifAck || Boolean(overlay.querySelector('#capsule-ack-notify')?.checked);
    const word = String(overlay.querySelector('#capsule-uninstall-word')?.value || '').trim();
    const btn = overlay.querySelector('#btn-capsule-uninstall');
    const unlocked = capsuleState.verified && ackDl && ackNotif && word === 'UNINSTALL';
    if (btn) {
      btn.disabled = !unlocked;
      btn.style.opacity = unlocked ? '1' : '0.5';
    }
  };

  overlay.querySelector('#btn-close-capsule-modal')?.addEventListener('click', () => overlay.remove());
  overlay.querySelector('#btn-capsule-keep')?.addEventListener('click', () => {
    overlay.remove();
    showToast('✅ Encrypted capsule saved. WGOPilot remains installed.', 'success');
  });
  overlay.querySelector('#btn-capsule-config-notif')?.addEventListener('click', () => {
    overlay.remove();
    if (typeof window.openCardPopup === 'function') window.openCardPopup('notif-engine');
  });

  overlay.querySelector('#capsule-ack-download')?.addEventListener('change', updateUninstallButtonState);
  overlay.querySelector('#capsule-ack-notify')?.addEventListener('change', updateUninstallButtonState);
  overlay.querySelector('#capsule-uninstall-word')?.addEventListener('input', updateUninstallButtonState);

  overlay.querySelector('#btn-capsule-create')?.addEventListener('click', async () => {
    clearErrorDiagnostic();
    const pass = stripInvisibleChars(overlay.querySelector('#capsule-passphrase-input')?.value);
    if (pass.length < 4) {
      showErrorDiagnostic({
        failed_step: 'Encryption Passphrase Check',
        message: 'Passphrase must be at least 4 characters.',
        how_to_fix: 'Enter an encryption passphrase (at least 4 characters) in the Step 1 box above and click Create & Verify Capsule again.'
      });
      return;
    }
    const createBtn = overlay.querySelector('#btn-capsule-create');
    if (createBtn) {
      createBtn.disabled = true;
      createBtn.textContent = '⏳ Packaging & Verifying Round-Trip in RAM...';
    }
    try {
      const res = await callRpc('createTravelCapsule', { passphrase: pass });
      if (res && res.status === 'ok' && res.verified && (res.data_b64 || res.download_url)) {
        capsuleState.verified = true;
        capsuleState.downloaded = true;
        capsuleState.filename = res.filename || 'sys-gateway-diag.bin';
        capsuleState.guideFilename = res.guide_filename || 'gateway-restore-guide.txt';
        capsuleState.restoreGuide = res.restore_guide || '';
        capsuleState.dataB64 = res.data_b64 || '';
        capsuleState.downloadUrl = res.download_url || '';
        capsuleState.sha256 = res.sha256 || '';
        capsuleState.size = Number(res.size || res.size_bytes || 0);

        window.downloadCapsuleFileHelper(capsuleState.filename, capsuleState.dataB64, capsuleState.downloadUrl);
        if (capsuleState.restoreGuide) {
          setTimeout(() => window.downloadTextFileHelper(capsuleState.guideFilename, capsuleState.restoreGuide), 350);
        }

        const vStat = overlay.querySelector('#capsule-verify-status');
        if (vStat) {
          vStat.style.display = 'block';
          vStat.innerHTML = `
            <div><strong>✅ Cryptographic Round-Trip Verification Passed!</strong> (<code>openssl enc -d | tar -tzf -</code> verified in <code>/tmp</code> RAM)</div>
            <div style="margin-top:4px;font-size:11.5px;color:var(--text-muted);">
              File: <code>${escapeHtml(capsuleState.filename)}</code> (${formatBytes(capsuleState.size)}, ${Number(res.files_count || 0)} paths) • SHA-256: <code>${escapeHtml((capsuleState.sha256 || '').slice(0, 16))}…</code>
            </div>
            <div style="margin-top:8px;display:flex;gap:8px;flex-wrap:wrap;">
              <button type="button" class="hud-toggle-btn" id="btn-capsule-redownload-bin" style="font-size:11px;padding:4px 10px;color:var(--accent-cyan);">⬇️ Re-Download sys-gateway-diag.bin</button>
              <button type="button" class="hud-toggle-btn" id="btn-capsule-redownload-txt" style="font-size:11px;padding:4px 10px;color:var(--accent-cyan);">📄 Re-Download gateway-restore-guide.txt</button>
            </div>
          `;
          vStat.querySelector('#btn-capsule-redownload-bin')?.addEventListener('click', () => window.downloadCapsuleFileHelper(capsuleState.filename, capsuleState.dataB64, capsuleState.downloadUrl));
          vStat.querySelector('#btn-capsule-redownload-txt')?.addEventListener('click', () => window.downloadTextFileHelper(capsuleState.guideFilename, capsuleState.restoreGuide));
        }

        const gPrev = overlay.querySelector('#capsule-guide-preview');
        const gPre = overlay.querySelector('#capsule-guide-pre');
        if (gPrev && gPre && capsuleState.restoreGuide) {
          gPrev.style.display = 'block';
          gPre.textContent = capsuleState.restoreGuide;
        }
        showToast('🔒 Capsule encrypted, verified in RAM, and downloaded with restore guide!', 'success');
        updateUninstallButtonState();
      } else {
        capsuleState.verified = false;
        showErrorDiagnostic(res, 'Capsule Creation & Verification', () => overlay.querySelector('#btn-capsule-create')?.click());
        updateUninstallButtonState();
      }
    } catch (e) {
      capsuleState.verified = false;
      showErrorDiagnostic({ failed_step: 'Capsule Creation RPC', message: e.message, how_to_fix: 'Check router connectivity and try again.' });
      updateUninstallButtonState();
    } finally {
      if (createBtn) {
        createBtn.disabled = false;
        createBtn.textContent = '🔒 Create & Verify Capsule (sys-gateway-diag.bin)';
      }
    }
  });

  overlay.querySelector('#btn-capsule-dispatch')?.addEventListener('click', async () => {
    clearErrorDiagnostic();
    if (!capsuleState.verified) {
      showErrorDiagnostic({
        failed_step: 'Capsule Prerequisite Check',
        message: 'Please complete Step 1 (Create & Verify Capsule) before sending to notification channels.',
        how_to_fix: 'Enter a passphrase in Step 1 and click Create & Verify Capsule first.'
      });
      return;
    }
    const selected = Array.from(overlay.querySelectorAll('.capsule-ch-cb:checked')).map(cb => cb.value);
    if (selected.length === 0) {
      showErrorDiagnostic({
        failed_step: 'Notification Channel Selection',
        message: 'No notification channels are checked.',
        how_to_fix: 'Check at least one configured notification channel or click Configure Channels In-Place to set one up.',
        fix_popup: 'notif-engine'
      });
      return;
    }
    const dispBtn = overlay.querySelector('#btn-capsule-dispatch');
    const dispStat = overlay.querySelector('#capsule-dispatch-status');
    if (dispBtn) {
      dispBtn.disabled = true;
      dispBtn.textContent = '⏳ Sending Capsule & Restore Guide...';
    }
    try {
      capsuleState.usedChannels = true;
      const ackRow = overlay.querySelector('#capsule-ack-notify-row');
      if (ackRow) ackRow.style.display = 'flex';
      const res = await callRpc('dispatchTravelCapsule', { channels: selected.join(',') });
      if (res && res.status === 'ok') {
        capsuleState.notified = true;
        if (dispStat) {
          dispStat.style.color = 'var(--status-emerald)';
          dispStat.textContent = `✅ Delivered to: ${res.sent_channels || selected.join(', ')}`;
        }
        showToast(res.message || '📤 Capsule and sanitized restore guide delivered!', 'success');
        updateUninstallButtonState();
      } else {
        capsuleState.notified = false;
        if (dispStat) {
          dispStat.style.color = 'var(--status-coral)';
          dispStat.textContent = `❌ Delivery failed (${res?.failed_channels || 'check settings'})`;
        }
        showErrorDiagnostic(res, 'Notification Channel Delivery');
        updateUninstallButtonState();
      }
    } catch (e) {
      capsuleState.notified = false;
      showErrorDiagnostic({
        failed_step: 'Notification Channel Dispatch',
        message: e.message,
        how_to_fix: 'Open Push & Email Alerts right here to verify your notification credentials.',
        fix_popup: 'notif-engine'
      });
      updateUninstallButtonState();
    } finally {
      if (dispBtn) {
        dispBtn.disabled = false;
        dispBtn.textContent = '📤 Send Capsule + Sanitized Restore Guide to Selected Channels';
      }
    }
  });

  overlay.querySelector('#btn-capsule-uninstall')?.addEventListener('click', async () => {
    clearErrorDiagnostic();
    const ackDl = overlay.querySelector('#capsule-ack-download')?.checked ? '1' : '0';
    const ackNt = overlay.querySelector('#capsule-ack-notify')?.checked ? '1' : '0';
    const word = String(overlay.querySelector('#capsule-uninstall-word')?.value || '').trim();
    const unBtn = overlay.querySelector('#btn-capsule-uninstall');
    if (unBtn) {
      unBtn.disabled = true;
      unBtn.textContent = '⏳ Initiating Clean Uninstall...';
    }
    try {
      const res = await callRpc('uninstallAfterCapsule', {
        confirm: word,
        ack_download: ackDl,
        ack_notify: ackNt
      });
      if (res && res.status === 'ok') {
        overlay.innerHTML = `
          <div class="card" style="max-width:560px;width:100%;padding:26px;text-align:center;border:1px solid rgba(16,185,129,0.5);background:var(--bg-card);">
            <div style="font-size:36px;margin-bottom:10px;">✅</div>
            <div style="font-size:18px;font-weight:800;color:var(--status-emerald);margin-bottom:8px;">Clean Uninstall Initiated</div>
            <div style="font-size:13px;color:var(--text-main);line-height:1.5;margin-bottom:14px;">
              WGOPilot™, the Web Cockpit, Admin Web UI menu hooks, UCI VPN stanzas, and <code>${COCKPIT_DEFAULTS.PATHS.ROOT}</code> are now being cleanly removed from your router.
            </div>
            <div style="font-size:12px;color:var(--text-muted);">
              Whenever you are ready to restore your setup, follow the 2-step instructions in your downloaded <code>gateway-restore-guide.txt</code> (or notification message) with <code>sys-gateway-diag.bin</code>.<br>
              <span style="display:inline-block;margin-top:6px;color:var(--status-amber);font-weight:700;">🔑 Note: When triggered via Web Cockpit/LuCI using your dedicated Secondary Privacy Password, your normal <code>root</code> password stays unchanged (update your SSH password after restore if optional SSH Privacy Login was armed).</span>
            </div>
          </div>
        `;
      } else {
        showErrorDiagnostic(res, 'Post-Capsule Uninstall Gate');
        updateUninstallButtonState();
      }
    } catch (e) {
      showErrorDiagnostic({
        failed_step: 'Post-Capsule Uninstall RPC',
        message: e.message,
        how_to_fix: 'Verify all confirmation checkboxes and try again.'
      });
      updateUninstallButtonState();
    } finally {
      if (unBtn && document.body.contains(unBtn)) {
        unBtn.textContent = '🗑️ Uninstall WGOPilot Now';
        updateUninstallButtonState();
      }
    }
  });

  overlay.querySelector('#btn-duress-arm')?.addEventListener('click', async () => {
    clearErrorDiagnostic();
    const admPass = stripInvisibleChars(overlay.querySelector('#duress-admin-pass')?.value);
    const capPass = stripInvisibleChars(overlay.querySelector('#duress-capsule-pass')?.value || overlay.querySelector('#capsule-passphrase-input')?.value);
    const sched = String(overlay.querySelector('#duress-sync-schedule')?.value || 'off');
    const onlyChg = overlay.querySelector('#duress-only-changed')?.checked ? '1' : '0';
    const selectedCh = Array.from(overlay.querySelectorAll('.capsule-ch-cb:checked')).map(cb => cb.value).join(',');
    const armBtn = overlay.querySelector('#btn-duress-arm');
    if (armBtn) {
      armBtn.disabled = true;
      armBtn.textContent = '⏳ Arming & Pre-Staging Capsule...';
    }
    try {
      const sshEn = overlay.querySelector('#duress-ssh-enabled')?.checked ? '1' : '0';
      const sshPass = stripInvisibleChars(overlay.querySelector('#duress-ssh-pass')?.value);
      const btnMode = String(overlay.querySelector('#duress-button-mode')?.value || 'off');
      const res = await callRpc('configureDuressPassword', {
        enabled: '1',
        duress_pass: admPass,
        admin_pass: admPass,
        capsule_pass: capPass,
        ssh_duress_pass: sshPass,
        ssh_enabled: sshEn,
        channels: selectedCh,
        sync_schedule: sched,
        sync_only_changed: onlyChg,
        button_mode: btnMode
      });
      if (res && res.status === 'ok') {
        const armSshOn = res.duress_ssh_enabled !== undefined ? Boolean(res.duress_ssh_enabled) : Boolean(state.status?.duress_ssh_enabled || state.settings?.duress_ssh_enabled);
        if (state.status) {
          state.status.duress_enabled = true;
          state.status.duress_ssh_enabled = armSshOn;
          state.status.duress_sync_schedule = sched;
          state.status.duress_sync_only_changed = (onlyChg === '1');
          state.status.duress_last_sync_time = res.duress_last_sync_time || '';
          state.status.duress_button_mode = btnMode;
        }
        if (state.settings) {
          state.settings.duress_enabled = true;
          state.settings.duress_ssh_enabled = armSshOn;
          state.settings.duress_sync_schedule = sched;
          state.settings.duress_sync_only_changed = (onlyChg === '1');
          state.settings.duress_last_sync_time = res.duress_last_sync_time || '';
          state.settings.duress_button_mode = btnMode;
        }
        showToast(res.message || '🛡️ Secondary Privacy Password armed and pre-staged capsule synced!', 'success');
        await fetchRouteData(state.currentRoute, { silent: true });
        renderContentArea();
        window.openTravelCapsuleModal();
      } else {
        showErrorDiagnostic(res, 'Secondary Privacy Login Setup', () => overlay.querySelector('#btn-duress-arm')?.click());
      }
    } catch (e) {
      showErrorDiagnostic({ failed_step: 'Secondary Privacy Login Configuration', message: e.message, how_to_fix: 'Verify your password and notification channels and try again.' });
    } finally {
      if (armBtn && document.body.contains(armBtn)) {
        armBtn.disabled = false;
        armBtn.textContent = '🛡️ Arm Secondary Privacy Login & Pre-Stage Capsule';
      }
    }
  });

  overlay.querySelector('#btn-duress-save-btnmode')?.addEventListener('click', async () => {
    const m = String(overlay.querySelector('#duress-button-mode')?.value || 'off');
    await window.applyPhysicalButtonTrigger(m);
  });

  overlay.querySelector('#btn-duress-disarm')?.addEventListener('click', async () => {
    const ok = await showCockpitConfirm(
      'Disarm Secondary Privacy Login and remove the scheduled pre-staged capsule trigger?',
      { title: '⚪ Disarm Secondary Privacy Login', confirmText: 'Disarm Now', danger: true }
    );
    if (!ok) return;
    clearErrorDiagnostic();
    try {
      const res = await callRpc('configureDuressPassword', { enabled: '0' });
      if (res && res.status === 'ok') {
        if (state.status) {
          state.status.duress_enabled = false;
          state.status.duress_ssh_enabled = false;
          state.status.duress_sync_schedule = 'off';
        }
        if (state.settings) {
          state.settings.duress_enabled = false;
          state.settings.duress_ssh_enabled = false;
          state.settings.duress_sync_schedule = 'off';
        }
        showToast(res.message || '⚪ Secondary Privacy Login disarmed.', 'info');
        await fetchRouteData(state.currentRoute, { silent: true });
        renderContentArea();
        window.openTravelCapsuleModal();
      }
    } catch (e) {
      showToast('Failed to disarm Secondary Privacy Login: ' + e.message, 'error');
    }
  });

  overlay.querySelector('#btn-duress-sync-now')?.addEventListener('click', async () => {
    clearErrorDiagnostic();
    const sBtn = overlay.querySelector('#btn-duress-sync-now');
    if (sBtn) {
      sBtn.disabled = true;
      sBtn.textContent = '⏳ Syncing & Sending Fresh Capsule...';
    }
    try {
      const res = await callRpc('runPeriodicCapsuleSync', { download_copy: '1' });
      if (res && res.status === 'ok') {
        if (res.download_url || res.data_b64) {
          window.downloadCapsuleFileHelper(res.filename || 'sys-gateway-diag.bin', res.data_b64, res.download_url);
        }
        if (res.last_sync_time) {
          if (state.status) state.status.duress_last_sync_time = res.last_sync_time;
          if (state.settings) state.settings.duress_last_sync_time = res.last_sync_time;
        }
        const bdg = overlay.querySelector('#duress-status-badge');
        const sshOn = Boolean(state.status?.duress_ssh_enabled || state.settings?.duress_ssh_enabled);
        if (bdg && res.last_sync_time) bdg.textContent = `🟢 ARMED${sshOn ? ' (+SSH)' : ''} • Last Sync: ${res.last_sync_time}`;
        showToast(res.message || '📤 Fresh encrypted capsule synced and downloaded!', 'success');
      } else {
        showErrorDiagnostic(res, 'Periodic Capsule Sync', () => overlay.querySelector('#btn-duress-sync-now')?.click());
      }
    } catch (e) {
      showErrorDiagnostic({ failed_step: 'Manual Capsule Sync', message: e.message, how_to_fix: 'Check notification settings and try again.', fix_popup: 'notif-engine' });
    } finally {
      if (sBtn && document.body.contains(sBtn)) {
        sBtn.disabled = false;
        sBtn.textContent = '📤 Sync & Send Fresh Capsule Now (+ Download)';
      }
    }
  });

  overlay.querySelector('#btn-duress-test')?.addEventListener('click', async () => {
    const cand = String(overlay.querySelector('#duress-test-input')?.value || '');
    const resBox = overlay.querySelector('#duress-test-result');
    if (!cand) {
      showToast('Enter a candidate password to test.', 'warning');
      return;
    }
    try {
      const res = await callRpc('testDuressPassword', { candidate_pass: cand });
      if (resBox) {
        resBox.style.display = 'block';
        const isTrig = Boolean(res?.triggers_duress);
        resBox.style.background = isTrig ? 'rgba(16,185,129,0.12)' : 'rgba(0,180,216,0.1)';
        resBox.style.border = `1px solid ${isTrig ? 'rgba(16,185,129,0.45)' : 'rgba(0,180,216,0.35)'}`;
        resBox.style.color = 'var(--text-main)';
        resBox.textContent = res?.message || 'Test completed.';
      }
    } catch (e) {
      if (resBox) {
        resBox.style.display = 'block';
        resBox.textContent = 'Test error: ' + e.message;
      }
    }
  });
};

window.applyPhysicalButtonTrigger = async function(mode = 'off') {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return false;
  }
  if (mode === 'duress_capsule' || mode === 'clear_keys') {
    const hasSnapshot = Boolean(state.settings?.capsule_ready || state.status?.capsule_ready || state.status?.duress_last_sync_time || state.settings?.duress_last_sync_time);
    if (!hasSnapshot) {
      const proceed = await showCockpitConfirm(
        '⚠️ No Backup Snapshot (.bin) has been saved yet!\n\nTriggering a clean reset or key clearance without a backup permanently removes WGOPilot™ and its keys from the router.\n\nDo you want to proceed with arming this trigger anyway without a backup snapshot?',
        {
          title: '⚠️ Pre-Arming Snapshot Readiness Warning',
          confirmText: 'Arm Anyway Without Backup',
          cancelText: 'Cancel & Open Snapshot Capsule',
          danger: true
        }
      );
      if (!proceed) {
        const openModal = document.getElementById('wgopilot-travel-capsule-modal');
        if (openModal) {
          const step1 = openModal.querySelector('#capsule-step-1');
          if (step1) step1.scrollIntoView({ behavior: 'smooth', block: 'start' });
          openModal.querySelector('#capsule-passphrase-input')?.focus?.();
        } else if (typeof window.openTravelCapsuleModal === 'function') {
          window.openTravelCapsuleModal();
        }
        return false;
      }
    }
  }
  const res = await runCockpitRpc('setPhysicalButtonTrigger', { mode: String(mode || 'off') }, {
    lockKey: 'setPhysicalButtonTrigger',
    successMsg: (r) => r.message || '🔘 Physical router button trigger updated.',
    errorMsg: 'Failed to update physical button trigger.',
    errorPrefix: 'Button trigger error',
    onSuccess: (r) => {
      if (state.status) state.status.duress_button_mode = r.button_mode || mode;
      if (state.settings) state.settings.duress_button_mode = r.button_mode || mode;
      renderContentArea();
    }
  });
  return Boolean(res && res.status === 'ok');
};

window.applyColdBootGuardUI = async function(mode = 'off') {
  if (!isStealthSafetyAcked()) {
    if (typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
    }
    return false;
  }
  if (mode === 'deadman_10m') {
    const hasSnapshot = Boolean(state.settings?.capsule_ready || state.status?.capsule_ready || state.status?.duress_last_sync_time || state.settings?.duress_last_sync_time);
    if (!hasSnapshot) {
      const proceed = await showCockpitConfirm(
        '⚠️ No Backup Snapshot (.bin) has been saved yet!\n\nEnabling the 10-Minute Unattended Check-In Timer will automatically remove WGOPilot™ and its keys if an unattended cold boot occurs without login (e.g. power outage while asleep or away).\n\nDo you want to proceed with arming this boot guard anyway without a backup snapshot?',
        {
          title: '⚠️ Pre-Arming Snapshot Readiness Warning',
          confirmText: 'Arm Anyway Without Backup',
          cancelText: 'Cancel & Open Snapshot Capsule',
          danger: true
        }
      );
      if (!proceed) {
        const openModal = document.getElementById('wgopilot-travel-capsule-modal');
        if (openModal) {
          const step1 = openModal.querySelector('#capsule-step-1');
          if (step1) step1.scrollIntoView({ behavior: 'smooth', block: 'start' });
          openModal.querySelector('#capsule-passphrase-input')?.focus?.();
        } else if (typeof window.openTravelCapsuleModal === 'function') {
          window.openTravelCapsuleModal();
        }
        return false;
      }
    }
  }
  const res = await runCockpitRpc('setColdBootGuard', { mode: String(mode || 'off') }, {
    lockKey: 'setColdBootGuard',
    successMsg: (r) => r.message || '⚡ Power-Loss / Cold-Boot Standby Guard updated.',
    errorMsg: 'Failed to update Power-Loss / Cold-Boot Standby Guard.',
    errorPrefix: 'Cold-Boot Guard error',
    onSuccess: async (r) => {
      const activeMode = r.mode || mode;
      if (state.settings) state.settings.cold_boot_guard = activeMode;
      if (state.status) state.status.cold_boot_guard = activeMode;
      if (typeof fetchRouteData === 'function') await fetchRouteData(state.currentRoute, { silent: true });
      renderContentArea();
    }
  });
  return Boolean(res && res.status === 'ok');
};

window.toggleGuestLanIsolation = async function(enable = true, usePort443 = true) {
  if (enable && isAwayModeActive() && !(await confirmAwayModeChange(
    'Enable Guest LAN Isolation (Internet-Only Inbound VPN)',
    'Enabling Guest LAN Isolation blocks inbound VPN peers from accessing local LAN IPs (including router admin access over the VPN tunnel).'
  ))) {
    renderContentArea();
    return;
  }
  await runCockpitRpc('setGuestLanIsolation', {
    enabled: enable ? '1' : '0',
    use_port_443: usePort443 ? '1' : '0'
  }, {
    lockKey: 'setGuestLanIsolation',
    successMsg: (res) => res.message || (enable ? '🛡️ Guest LAN Isolation enabled (Internet-Only Guest VPN active).' : '🏠 Standard Home LAN Access restored for inbound peers.'),
    errorMsg: 'Failed to update Guest LAN Isolation.',
    errorPrefix: 'Guest LAN Isolation error',
    onSuccess: async () => {
      if (state.status) state.status.server_isolate_lan = Boolean(enable);
      if (state.settings) state.settings.server_isolate_lan = Boolean(enable);
      if (state.server) state.server.isolate_lan = Boolean(enable);
      if (state.serverStatus) state.serverStatus.isolate_lan = Boolean(enable);
      await fetchRouteData(state.currentRoute, { silent: true });
      renderContentArea();
    }
  });
};

window.applyDomesticCountryBypass = async function(country = 'off') {
  const cc = String(country || 'off').trim().toLowerCase();
  const res = await runCockpitRpc('setDomesticBypass', { country: cc }, {
    lockKey: 'setDomesticBypass',
    successMsg: (r) => r.message || '🏠 Domestic country services direct bypass updated.',
    errorMsg: 'Failed to apply domestic country bypass.',
    errorPrefix: 'Domestic bypass error',
    onSuccess: async (r) => {
      if (state.status) state.status.domestic_bypass = r.country || cc;
      if (state.settings) state.settings.domestic_bypass = r.country || cc;
      await fetchRouteData(state.currentRoute, { silent: true });
      renderContentArea();
    }
  });
  return Boolean(res && res.status === 'ok');
};

window.applyWanMacPrivacy = async function(mode = 'restore') {
  const m = String(mode || 'restore').trim();
  if (isAwayModeActive() && !(await confirmAwayModeChange(
    `Change WAN MAC Address Privacy (${m})`,
    'Changing the router WAN MAC address bounces the upstream WAN interface and may cause your ISP to assign a different public IP.'
  ))) {
    renderContentArea();
    return false;
  }
  showFlightProgressModal('🎭 Updating WAN MAC Privacy...', `Applying WAN MAC address policy (${m}) — please wait...`, 100);
  try {
    const res = await callRpc('setWanMacPrivacy', { mode: m });
    if (res && res.status === 'ok') {
      const effMode = res.wan_mac_mode || res.mode || m;
      const effMac = res.wan_mac_current || res.wan_mac || '';
      if (state.status) {
        state.status.wan_mac_mode = effMode;
        if (effMac) state.status.wan_mac_current = effMac;
      }
      if (state.settings) {
        state.settings.wan_mac_mode = effMode;
        if (effMac) state.settings.wan_mac_current = effMac;
      }
      await Promise.all([
        refreshTelemetry({ force: true }),
        fetchRouteData(state.currentRoute, { silent: true })
      ]);
      updateTelemetryUI();
      renderContentArea();
      hideFlightProgressModal();
      showToast(res.message || '🎭 WAN MAC address privacy updated.', 'success');
      return true;
    } else {
      hideFlightProgressModal();
      if (res?.status !== 'busy') {
        showToast(res?.message || 'Failed to update WAN MAC address privacy.', 'error');
      }
      return false;
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('WAN MAC privacy error: ' + e.message, 'error');
    return false;
  }
};

// Initialization
window.addEventListener('DOMContentLoaded', () => {
  const bootStartMs = Date.now();
  const isInitialAuthBoot = Boolean(ubus.isAuthenticated && !isCoverModeLocked());
  initTheme();
  initI18n();
  const mountedSplash = showSplashScreen(false, { holdForBoot: isInitialAuthBoot });
  window.addEventListener('hashchange', handleHashChange);
  window.addEventListener('error', () => {
    if (state.flightOpActive || state._isRouteLoadingModal) {
      try { hideFlightProgressModal(true); } catch (_) {}
    }
  });
  window.addEventListener('unhandledrejection', () => {
    if (state.flightOpActive || state._isRouteLoadingModal) {
      try { hideFlightProgressModal(true); } catch (_) {}
    }
  });
  window.addEventListener('scroll', () => {
    const y = window.scrollY || window.pageYOffset || document.documentElement?.scrollTop || 0;
    if (y === 0 && Date.now() < (state._ignoreZeroScrollUntil || 0) && (state._preserveScrollY || 0) > 40) {
      window.scrollTo(0, state._preserveScrollY);
      return;
    }
    if (!state._isRenderingDom && !state.flightOpActive) {
      state._lastUserScrollY = y;
      state._preserveScrollY = y;
    }
  }, { passive: true });
  document.addEventListener('scroll', (e) => {
    const t = e.target;
    if (t && t.classList && t.classList.contains('card-popup-body')) {
      state._preservePopupScrollTop = t.scrollTop || 0;
    } else if (t && t.classList && t.classList.contains('sidebar-nav')) {
      state._preserveSidebarScrollTop = t.scrollTop || 0;
    }
  }, { passive: true, capture: true });
  
  // Register busy and session callbacks
  ubus.onBusyCallback = (isBusy, msg) => {
    state.busyMessage = msg;
    renderBusyBanner();
  };
  ubus.onSessionExpiredCallback = (msg) => {
    const wasAuthenticated = _hadAuthenticatedSession;
    _hadAuthenticatedSession = false;
    if (!state.auth.visible) {
      showLogin(msg || (wasAuthenticated ? '🔒 Session expired — please sign in again.' : ''));
    }
  };

  try {
    sanitizeBrowserStorageAndTraces();
    if (window.location.search && window.location.search.includes('_cb=')) {
      if (isDiscreetModeActive()) {
        window.history.replaceState(null, 'System Administration Gateway', window.location.pathname);
      } else {
        window.history.replaceState(null, document.title, window.location.pathname + window.location.hash);
      }
    }
    if (isDiscreetModeActive()) {
      try {
        window.history.replaceState(null, 'System Administration Gateway', window.location.pathname);
      } catch (_) {}
      document.title = 'System Administration Gateway';
    }
  } catch (_) {}

  // Initial Hash Router check
  const rawHash = window.location.hash.replace(/^#\/?/, '');
  if (rawHash) state.currentRoute = normalizeRouteName(rawHash);

  try {
    const cachedStatus = (ubus.isAuthenticated && !isCoverModeLocked()) ? safeStorageGet('sessionStorage', 'sys_gw_state_cache') : null;
    if (cachedStatus) {
      const parsed = JSON.parse(cachedStatus);
      if (parsed && typeof parsed === 'object') {
        const { autopilot_advisory: _aa, system_drift: _sd, debug_active: _da, ...safeCached } = parsed;
        state.status = { ...state.status, ...safeCached };
      }
    }
  } catch (e) {}

  (async () => {
    if (ubus.isAuthenticated && !isCoverModeLocked()) {
      _clearTransientErrorsAndBanners();
      await Promise.race([
        Promise.all([refreshTelemetry({ force: true }), fetchUpdateStatus(true)]),
        new Promise(r => setTimeout(r, 3500))
      ]);
    }

    renderApp();

    if (mountedSplash) {
      const minSplashMs = state.auth?.visible ? 0 : Math.max(0, 550 - (Date.now() - bootStartMs));
      if (minSplashMs > 0) {
        setTimeout(() => closeSplashScreen(false), minSplashMs);
      } else {
        closeSplashScreen(state.auth?.visible);
      }
    }

    // Load data for the route we landed on (deep link / browser refresh).
    // Without this, refreshing any page except the cockpit showed empty lists.
    // If the router requires a sign-in, the first denied call raises the login dialog.
    Promise.resolve(fetchRouteData(state.currentRoute)).finally(() => {
      if (state._pendingCompareModal && ubus.isAuthenticated && !state.auth?.visible && !isDiscreetModeActive()) {
        state._pendingCompareModal = false;
        setTimeout(() => { window.openProviderComparisonModal?.(); }, 120);
      }
    });

    // Register Polling Loop (Pauses on screen lock / tab hidden)
    ubus.registerPolling(refreshTelemetry);
  })();

  // Smart Focus / Blur / Visibility & Idle Auto-Sync
  let lastHiddenOrBlurAt = 0;
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      lastHiddenOrBlurAt = Date.now();
    } else if (Date.now() - lastHiddenOrBlurAt >= 5000) {
      syncActiveViewSilently('visibility');
    }
  });
  window.addEventListener('blur', () => {
    lastHiddenOrBlurAt = Date.now();
  });
  window.addEventListener('focus', () => {
    if (lastHiddenOrBlurAt > 0 && (Date.now() - lastHiddenOrBlurAt) >= 8000) {
      syncActiveViewSilently('focus');
    }
  });
  setInterval(() => {
    syncActiveViewSilently('idle');
  }, 45000);
  setInterval(updateLiveCountdownTimers, 1000);
});

let _lastCountdownExpiryRefreshAt = 0;
export function updateLiveCountdownTimers() {
  if (typeof document === 'undefined' || document.hidden) return;
  const els = document.querySelectorAll('[data-countdown-until]');
  if (!els || els.length === 0) return;
  const nowSec = Math.floor(Date.now() / 1000);
  let expiredAny = false;
  els.forEach(el => {
    const untilSec = Number(el.getAttribute('data-countdown-until') || 0);
    if (!untilSec || untilSec <= 0) return;
    const rem = Math.max(0, untilSec - nowSec);
    const mm = String(Math.floor(rem / 60)).padStart(2, '0');
    const ss = String(rem % 60).padStart(2, '0');
    const fmt = `${mm}:${ss}`;
    const prefix = el.getAttribute('data-countdown-prefix') || '';
    const suffix = el.getAttribute('data-countdown-suffix') || '';
    const nextText = `${prefix}${fmt}${suffix}`;
    if (el.textContent !== nextText) {
      el.textContent = nextText;
    }
    if (rem === 0 && !el.getAttribute('data-countdown-expired')) {
      el.setAttribute('data-countdown-expired', '1');
      expiredAny = true;
    }
  });
  if (expiredAny && (Date.now() - _lastCountdownExpiryRefreshAt) > 3000) {
    _lastCountdownExpiryRefreshAt = Date.now();
    refreshTelemetry({ force: true });
  }
}
window.updateLiveCountdownTimers = updateLiveCountdownTimers;


window.showLogin = showLogin;
window.hideLogin = hideLogin;
window.renderLoginOverlay = renderLoginOverlay;
window.submitLogin = submitLogin;
window.normalizeUpdateInfo = normalizeUpdateInfo;
window.renderSidebarUpdateBannerHtml = renderSidebarUpdateBannerHtml;
window.logoutNow = logoutNow;
window.normalizeRouteName = normalizeRouteName;
window.handleHashChange = handleHashChange;
window.waitForRouterOperationComplete = waitForRouterOperationComplete;
window.refreshTelemetry = refreshTelemetry;
window.fetchRouteData = fetchRouteData;
window.computeTelemetryStateHash = computeTelemetryStateHash;
window.toggleTunnel = toggleTunnel;
window.handleCityClick = handleCityClick;
window.switchDestination = switchDestination;
window.cycleGateSelect = cycleGateSelect;
window.activateConfig = activateConfig;
window.addDomainBypass = addDomainBypass;
window.testDomainBypass = testDomainBypass;
window.removeDomainBypass = removeDomainBypass;
window.addServicePreset = addServicePreset;
window.maintAction = maintAction;
window.clearBypasses = clearBypasses;
window.toggleInterfaceBypass = toggleInterfaceBypass;
window.toggleDoubleHop = toggleDoubleHop;
window.resetUsageCounters = resetUsageCounters;
window.togglePortForward = togglePortForward;
window.savePortForwardTarget = savePortForwardTarget;
window.handleFilesUpload = handleFilesUpload;
window.deleteConfig = deleteConfig;
window.runBrowserSpeedtest = runBrowserSpeedtest;
window.runSpeedtest = runSpeedtest;
window.createBackup = createBackup;
window.restoreBackup = restoreBackup;
window.toggleServer = toggleServer;
window.addServerClient = addServerClient;
window.removeServerClient = removeServerClient;
window.openClientModal = openClientModal;
window.closeClientModal = closeClientModal;
window.toggleNotificationMaster = toggleNotificationMaster;
window.selectNotificationService = selectNotificationService;
window.saveNotificationConfig = saveNotificationConfig;
window.testNotificationAlert = testNotificationAlert;
window.setWizardStep = setWizardStep;
window.setWizardProvider = setWizardProvider;
window.finishSetupWizard = finishSetupWizard;
window.renderApp = renderApp;
window.getRouteTitle = getRouteTitle;
window.formatRouterBadgeHtml = formatRouterBadgeHtml;
window.updateTelemetryUI = updateTelemetryUI;
window.renderBusyBanner = renderBusyBanner;
window.settingsRowsHtml = settingsRowsHtml;
window.bindSettingsHandlers = bindSettingsHandlers;
window.renderAdvancedSettingsCard = renderAdvancedSettingsCard;
window.syncDependentProviderControls = syncDependentProviderControls;
window.handleStagedControlChange = handleStagedControlChange;
window.updateFullPageUnsavedBar = updateFullPageUnsavedBar;
window.discardFullPageUnsavedChanges = discardFullPageUnsavedChanges;
window.saveFullPageUnsavedChanges = saveFullPageUnsavedChanges;
window.bindEvents = bindEvents;

export async function testLedUI(ledArg) {
  const chosen = String(ledArg ?? getActiveEl('set-LED_DEVICE')?.value ?? state.settings?.led?.device ?? '').trim();
  if (!chosen || chosen === 'led') {
    showToast('Select a router hardware LED from the dropdown first before testing.', 'warning');
    return false;
  }
  if (state._testingLedBusy) return false;
  state._testingLedBusy = true;
  const btn = getActiveEl('btn-blink-led') || getActiveEl('btn-test-led');
  const prevText = btn ? btn.innerHTML : '';
  if (btn) {
    btn.disabled = true;
    btn.textContent = '⏳ Blinking (3s)...';
  }
  try {
    const res = await testLed(chosen);
    if (res && res.status === 'ok') {
      showToast(res.message || `💡 Blinked "${chosen}" for 3 seconds and restored prior LED state.`, 'success');
      return true;
    }
    showToast(res?.message || 'Could not blink the selected router LED.', 'error');
    return false;
  } catch (e) {
    showToast(formatUserError(e, 'Failed to test router LED'), 'error');
    return false;
  } finally {
    state._testingLedBusy = false;
    const liveBtn = getActiveEl('btn-blink-led') || getActiveEl('btn-test-led');
    if (liveBtn) {
      liveBtn.disabled = false;
      if (prevText) liveBtn.innerHTML = prevText;
      else liveBtn.textContent = '💡 Blink LED (3s)';
    }
  }
}
window.testLedUI = testLedUI;

export async function importGlinetVpnUI() {
  if (state._importingGlinetVpn) return null;
  state._importingGlinetVpn = true;
  showFlightProgressModal(
    'Importing GL.iNet® VPN Key...',
    'Sealing configured private key for WireGuard® into WGOPilot™ Hardware Vault — please wait...',
    0
  );
  try {
    const res = await callRpc('importGlinetVpn');
    if (res && res.status === 'ok') {
      const prov = String(res.provider || 'custom').toLowerCase();
      state.status = state.status || {};
      state.status.provider = prov;
      state.status.provider_configured = true;
      state.status.has_vault_creds = true;
      if (state.settings && typeof state.settings === 'object') {
        state.settings.provider = prov;
      }
      if (state.wizard && typeof state.wizard === 'object') {
        state.wizard.provider = prov;
        state.wizard.keyValidated = true;
        if (state.currentRoute === 'setup') {
          state.wizard.step = 3;
          state._preserveWizardPick = true;
        }
      }
      clearDestinationCache();
      await Promise.all([
        refreshTelemetry({ force: true }),
        state.currentRoute ? fetchRouteData(state.currentRoute, { silent: true }).catch(() => null) : Promise.resolve(null),
        callRpc('getVaultStatus').then(v => { if (v) state.vaultStatus = v; }).catch(() => null)
      ]);
      renderApp();
      showToast(res.message || `✅ Imported ${res.provider_label || prov.toUpperCase()} key for WireGuard® into WGOPilot™ Hardware Vault!`, 'success');
      return res;
    }
    if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not import key for WireGuard® from /etc/config/wireguard.', 'error');
    }
    return res || null;
  } catch (e) {
    showToast(formatUserError(e, 'Failed to import GL.iNet® VPN key'), 'error');
    return null;
  } finally {
    state._importingGlinetVpn = false;
    hideFlightProgressModal();
  }
}
window.importGlinetVpnUI = importGlinetVpnUI;

export async function disableGlinetVpnUI() {
  if (state._disablingGlinetVpn) return false;
  if (isAwayModeActive()) {
    const awayOk = await confirmAwayModeChange(
      'Disable Stock GL.iNet® VPN Client',
      'Stopping the stock GL.iNet® VPN client (wgclient1) will briefly pause active tunnel traffic until you connect through WGOPilot™.'
    );
    if (!awayOk) return false;
  } else {
    const ok = await showCockpitConfirm(
      'Stop and disable the stock GL.iNet® VPN client (wireguard.global.enable=0 / wgclient1)?\n\n• Prevents dual-VPN routing table and firewall conflicts with WGOPilot™.\n• Your saved profiles in /etc/config/wireguard are NOT deleted and can be re-enabled in the GL.iNet® Admin Panel anytime.',
      {
        title: '🛑 Disable Stock GL.iNet® VPN Client?',
        confirmText: 'Disable Stock GL.iNet® VPN',
        cancelText: 'Cancel',
        danger: true
      }
    );
    if (!ok) return false;
  }
  state._disablingGlinetVpn = true;
  showFlightProgressModal(
    'Disabling Stock GL.iNet® VPN Client...',
    'Stopping wgclient1 & clearing conflicting routing hooks — please wait...',
    0
  );
  try {
    const res = await callRpc('disableGlinetVpn');
    if (res && res.status === 'ok') {
      await Promise.all([
        refreshTelemetry({ force: true }),
        state.currentRoute ? fetchRouteData(state.currentRoute, { silent: true }).catch(() => null) : Promise.resolve(null)
      ]);
      renderApp();
      showToast(res.message || '✅ Disabled stock GL.iNet® VPN client cleanly.', 'success');
      return true;
    }
    if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not disable stock GL.iNet® VPN client.', 'error');
    }
    return false;
  } catch (e) {
    showToast(formatUserError(e, 'Failed to disable stock GL.iNet® VPN client'), 'error');
    return false;
  } finally {
    state._disablingGlinetVpn = false;
    hideFlightProgressModal();
  }
}
window.disableGlinetVpnUI = disableGlinetVpnUI;


// ==============================================================================
// Cover Dashboard & Diagnostic Gateway (Discreet Camouflage Mode)
// ==============================================================================
export function renderCoverDashboardHtml() {
  const S = state.settings || {};
  const st = state.status || {};
  const split = state.splitTunnel || {};
  const devices = Array.isArray(split.devices) ? split.devices : [];

  const model = st.board || 'Network Gateway Router';
  const arch = st.arch || (st.cpu_cores ? `${st.cpu_cores}-Core Embedded Router` : 'Embedded Linux');
  const kernel = st.kernel || (st.openwrt_version ? `OpenWrt ${st.openwrt_version}` : COCKPIT_DEFAULTS.OPENWRT_FALLBACK_VER);
  const uptime = st.uptime || 'Online (Operational)';
  const cpuPct = st.cpu_pct ?? st.cpu_load_pct;
  const loadavg = st.loadavg || (cpuPct !== undefined && cpuPct !== null ? `${cpuPct}% CPU${st.cpu_cores ? ` (${st.cpu_cores} cores)` : ''}` : 'Normal');

  const ramTotal = Number(st.ram_total_mb || 0);
  const ramUsedPct = Number(st.ram_used_pct ?? 0);
  const ramFreeMb = (st.ram_free_mb !== undefined && st.ram_free_mb !== null)
    ? Number(st.ram_free_mb)
    : (ramTotal > 0 ? Math.max(0, Math.round(ramTotal * (100 - ramUsedPct) / 100)) : 0);
  const ramFree = ramTotal > 0
    ? `${ramFreeMb} MB / ${ramTotal} MB Free (${Math.max(0, 100 - Math.round(ramUsedPct))}%)`
    : 'Unavailable';

  const flashTotal = Number(st.flash_total_mb || 0);
  const flashFreeMb = Number(st.flash_free_mb || 0);
  const flashUsedPct = (st.flash_used_pct !== undefined && st.flash_used_pct !== null)
    ? Number(st.flash_used_pct)
    : (flashTotal > 0 ? Math.round(((flashTotal - flashFreeMb) / flashTotal) * 100) : 0);
  const flashFree = flashTotal > 0
    ? `${flashFreeMb} MB / ${flashTotal} MB Free (${Math.max(0, 100 - Math.round(flashUsedPct))}%)`
    : 'Unavailable';

  const lanSubnet = st.lan_subnet
    || (st.lan_ip ? (String(st.lan_ip).includes('/') ? st.lan_ip : `${st.lan_ip}/24`) : getDynamicLanSubnetExample());
  const lanDev = st.lan_dev || 'br-lan';
  const wanDev = st.wan_dev || (st.wan_interface && st.wan_interface !== 'auto' ? st.wan_interface : 'wan');
  const wanGw = st.wan_ip || st.wan_gw || S.wan_gw || 'DHCP Client (Auto)';
  const lanMtu = st.lan_mtu || st.physical_mtu ? `${st.lan_mtu || st.physical_mtu} (Physical Ethernet)` : '';

  return `
    <div class="cover-dashboard-wrap" style="display: flex; flex-direction: column; gap: 20px;">
      <!-- Card 1: System Hardware, Uptime & Memory Status -->
      <div class="card" id="cover-card-system">
        <div class="card-header" style="display: flex; justify-content: space-between; align-items: center;">
          <div class="card-title">🖥️ System Hardware, Uptime &amp; Memory Status</div>
          <span class="badge badge-pass" style="font-size: 10px; font-weight: 700;">ONLINE</span>
        </div>
        <div class="card-body">
          <div class="card-row">
            <span class="card-row-label">Router Model:</span>
            <span class="card-row-value font-mono"><strong>${escapeHtml(model)}</strong></span>
          </div>
          <div class="card-row">
            <span class="card-row-label">Architecture:</span>
            <span class="card-row-value font-mono">${escapeHtml(arch)}</span>
          </div>
          <div class="card-row">
            <span class="card-row-label">Kernel Version:</span>
            <span class="card-row-value font-mono">
              <span id="cover-kernel-badge" class="badge" onclick="window.openSysDiagCheck()" style="cursor: pointer; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); padding: 2px 8px; font-size: 11px;" title="Kernel and system release">${escapeHtml(kernel)}</span>
            </span>
          </div>
          <div class="card-row">
            <span class="card-row-label">System Uptime:</span>
            <span class="card-row-value font-mono">${escapeHtml(uptime)}</span>
          </div>
          <div class="card-row">
            <span class="card-row-label">CPU Load Average:</span>
            <span class="card-row-value font-mono">${escapeHtml(loadavg)}</span>
          </div>
          <div class="card-row">
            <span class="card-row-label">Available System RAM:</span>
            <span class="card-row-value font-mono">${escapeHtml(ramFree)}</span>
          </div>
          <div class="card-row">
            <span class="card-row-label">Available Flash Storage:</span>
            <span class="card-row-value font-mono">${escapeHtml(flashFree)}</span>
          </div>
        </div>
      </div>

      <!-- Card 2: Physical Port & Interface Summary -->
      <div class="card" id="cover-card-interfaces">
        <div class="card-header" style="display: flex; justify-content: space-between; align-items: center;">
          <div class="card-title">🖧 Physical Port &amp; Interface Summary (${escapeHtml(lanDev)} &amp; ${escapeHtml(wanDev)})</div>
          <span class="badge badge-pass" style="font-size: 10px; font-weight: 700;">LINK ESTABLISHED</span>
        </div>
        <div class="card-body">
          <div class="card-row">
            <span class="card-row-label">Local LAN Bridge (${escapeHtml(lanDev)}):</span>
            <span class="card-row-value font-mono">${escapeHtml(lanSubnet)}</span>
          </div>
          <div class="card-row">
            <span class="card-row-label">Upstream WAN Gateway (${escapeHtml(wanDev)}):</span>
            <span class="card-row-value font-mono">${escapeHtml(wanGw)} • Link Active</span>
          </div>
          ${lanMtu ? `
          <div class="card-row">
            <span class="card-row-label">Physical Interface MTU:</span>
            <span class="card-row-value font-mono">${escapeHtml(lanMtu)}</span>
          </div>` : ''}
          <div class="card-row">
            <span class="card-row-label">Interface Link Status:</span>
            <span class="card-row-value font-mono" style="color: var(--status-emerald);">🟢 Physical Ethernet Connected &amp; Operational</span>
          </div>
        </div>
      </div>

      ${devices.length > 0 ? `
      <!-- Card 3: Connected Local DHCP Clients -->
      <div class="card" id="cover-card-dhcp">
        <div class="card-header" style="display: flex; justify-content: space-between; align-items: center;">
          <div class="card-title">🏠 Connected Local DHCP Clients</div>
          <span class="badge" style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); font-size: 11px;">${devices.length} Devices Online</span>
        </div>
        <div class="card-body">
          <div style="overflow-x: auto;">
            <table class="table-compact" style="width: 100%; border-collapse: collapse; font-size: 12px;">
              <thead>
                <tr style="border-bottom: 1px solid var(--border-subtle); text-align: left; color: var(--text-muted); font-size: 11px;">
                  <th style="padding: 6px 8px;">Hostname</th>
                  <th style="padding: 6px 8px;">IPv4 Address</th>
                  <th style="padding: 6px 8px;">MAC Address</th>
                  <th style="padding: 6px 8px; text-align: right;">Action</th>
                </tr>
              </thead>
              <tbody>
                ${devices.map(dev => `
                  <tr style="border-bottom: 1px solid var(--border-subtle);">
                    <td style="padding: 6px 8px; font-weight: 700;">${escapeHtml(dev.name || dev.hostname || 'Local Host')}</td>
                    <td style="padding: 6px 8px; font-family: var(--font-mono);">${escapeHtml(dev.ip || '—')}</td>
                    <td style="padding: 6px 8px; font-family: var(--font-mono); color: var(--text-muted);">${escapeHtml(dev.mac || '—')}</td>
                    <td style="padding: 6px 8px; text-align: right;">
                      <button type="button" class="hud-toggle-btn" onclick="window.triggerWakeOnLan('${escapeJsAttr(dev.mac || '')}', '${escapeJsAttr(dev.ip || '')}', '${escapeJsAttr(dev.name || dev.hostname || '')}')" style="font-size: 10.5px; padding: 3px 8px;">⚡ Wake-on-LAN</button>
                    </td>
                  </tr>
                `).join('')}
              </tbody>
            </table>
          </div>
        </div>
      </div>` : ''}

      <!-- Card 4: Network Connectivity Check & Temp Cache Utility -->
      <div class="card" id="cover-card-diag">
        <div class="card-header" style="display: flex; justify-content: space-between; align-items: center;">
          <div class="card-title">📡 Network Connectivity Check &amp; Temp Cache Utility</div>
          <span class="badge" style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); font-size: 11px;">ICMP &amp; Cache</span>
        </div>
        <div class="card-body">
          <div class="card-row">
            <div style="display: flex; gap: 8px; align-items: center; flex-wrap: wrap; width: 100%;">
              <input id="cover-diag-input" class="cockpit-input" placeholder="Enter host or IP address (e.g. ${COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY})" style="flex: 1; min-width: min(220px, 100%); font-family: var(--font-mono);" onkeydown="if (event.key === 'Enter') { event.preventDefault(); window.handleCoverDiagSubmit(); }">
              <button type="button" class="hud-toggle-btn" onclick="window.handleCoverDiagSubmit()" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 6px 14px;">📡 Run Check</button>
              <button type="button" class="hud-toggle-btn" onclick="window.cleanTempCacheUI()" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">🧹 Clear Browser Cache</button>
            </div>
          </div>
          <div id="cover-diag-output" style="display: none; margin-top: 10px; padding: 10px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); font-family: var(--font-mono); font-size: 11.5px; line-height: 1.4;"></div>
        </div>
      </div>
    </div>
  `;
}
window.renderCoverDashboardHtml = renderCoverDashboardHtml;

window.handleCoverDiagSubmit = async function() {
  const inputEl = document.getElementById('cover-diag-input');
  const val = inputEl?.value?.trim() || '';
  if (!val) {
    showToast(`Please enter a host or IP address (e.g. ${COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY}).`, 'warning');
    return;
  }
  try {
    let unlocked = false;
    try {
      const res = await callRpc('verifyCoverUnlock', { keyword: val });
      unlocked = Boolean(res?.unlocked);
    } catch (e) {
      unlocked = false;
      const outEl = document.getElementById('cover-diag-output');
      if (outEl) {
        outEl.style.display = 'block';
        outEl.innerHTML = `<span style="color: var(--status-coral);">⚠️ Router verification unavailable (${escapeHtml(e?.message || 'connectivity error')}). Check router connection and retry.</span>`;
      }
      showToast(`Connectivity check unavailable: ${e?.message || 'router connectivity error'}.`, 'error');
      return;
    }
    if (unlocked) {
      safeStorageSet('sessionStorage', 'sys_gw_diag_tok', '1');
      safeStorageRemove('sessionStorage', 'wgopilot_pilot_unlocked');
      showToast('🔓 Pilot Cockpit Unlocked for this browser tab.', 'success');
      forceHardCacheReload('#/cockpit');
      return;
    }
    const outEl = document.getElementById('cover-diag-output');
    try {
      const pRes = await callRpc('ping', {}, 1);
      if (pRes && pRes.status === 'ok') {
        if (outEl) {
          outEl.style.display = 'block';
          outEl.innerHTML = `<span style="color: var(--accent-cyan);">📡 Local gateway RPC reachable (${escapeHtml(pRes.time || 'online')}). External ICMP echo to ${escapeHtml(val)} is not available from this web view — run <code>ping ${escapeHtml(val)}</code> over SSH if needed.</span>`;
        }
        showToast('Local gateway reachable (external ICMP unavailable in web view).', 'info');
      } else {
        if (outEl) {
          outEl.style.display = 'block';
          outEl.innerHTML = `<span style="color: var(--status-amber);">⚠️ Local gateway status unavailable for ${escapeHtml(val)}.</span>`;
        }
        showToast('Local gateway check returned no status.', 'warning');
      }
    } catch (pe) {
      if (outEl) {
        outEl.style.display = 'block';
        outEl.innerHTML = `<span style="color: var(--status-coral);">⚠️ Offline or router gateway unreachable (${escapeHtml(pe?.message || 'connection error')}).</span>`;
      }
      showToast('Router gateway check failed — offline or unreachable.', 'warning');
    }
  } catch (err) {
    showToast('Diagnostic check could not complete for ' + val + '.', 'warning');
  }
};

window.openSysDiagCheck = async function() {
  const token = await showCockpitPrompt(
    'Enter host or IP address:',
    '',
    { title: 'Connectivity Check', placeholder: 'Enter host or IP address' }
  );
  if (token === null) return;
  const inputEl = document.getElementById('cover-diag-input');
  if (inputEl) inputEl.value = token;
  window.handleCoverDiagSubmit();
};
window.promptCoverUnlock = window.openSysDiagCheck;

window.lockCoverViewUI = async function() {
  try {
    await callRpc('lockCoverView').catch(() => {});
    safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
    safeStorageRemove('sessionStorage', 'wgopilot_pilot_unlocked');
    await window.clearBrowserCacheAndHistoryTraces?.(false);
  } catch (e) {}
  forceHardCacheReload('');
};

window.cleanTempCacheUI = async function() {
  try {
    await window.clearBrowserCacheAndHistoryTraces?.(false);
    showToast('🧹 Cleared browser HTTP cache and local session traces (router /tmp unchanged).', 'success');
    const outEl = document.getElementById('cover-diag-output');
    if (outEl) {
      outEl.style.display = 'block';
      outEl.innerHTML = '<span class="u-text-cyan">🧹 Browser cache and local history traces cleared. Router /tmp storage was not modified.</span>';
    }
  } catch (e) {
    showToast('Browser cache cleanup finished.', 'info');
  }
};


// ---------------------------------------------------------------------------
// Automatic Session Idle Auto-Lock Monitor (IDLE_LOCK_MINUTES)
// ---------------------------------------------------------------------------
let _lastUserActivityTs = Date.now();
let _idleLockMonitorStarted = false;

export function touchUserActivity() {
  _lastUserActivityTs = Date.now();
}
window.touchUserActivity = touchUserActivity;

export function initIdleAutoLockMonitor() {
  if (_idleLockMonitorStarted || typeof window === 'undefined') return;
  _idleLockMonitorStarted = true;
  ['mousemove', 'mousedown', 'keydown', 'touchstart', 'scroll', 'click'].forEach(evt => {
    window.addEventListener(evt, touchUserActivity, { passive: true });
  });
  setInterval(async () => {
    try {
      if (!ubus.isAuthenticated || state.auth?.visible || isCoverModeLocked()) {
        _lastUserActivityTs = Date.now();
        return;
      }
      const cfgIdle = state.settings?.idle_lock_minutes ?? state.status?.idle_lock_minutes;
      const idleMins = cfgIdle !== undefined ? Number(cfgIdle) : (isDiscreetModeActive() ? COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES : 0);
      if (!idleMins || idleMins <= 0) return;
      const elapsedMs = Date.now() - _lastUserActivityTs;
      if (elapsedMs >= idleMins * 60 * 1000) {
        _lastUserActivityTs = Date.now();
        window.clearSensitiveClipboardNow?.(true);
        if (isDiscreetModeActive()) {
          _clearSensitiveUiOnAuthReset();
          safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
          safeStorageRemove('sessionStorage', 'wgopilot_pilot_unlocked');
          try { renderContentArea(); } catch (_) {}
          await Promise.race([ubus.logout().catch(() => {}), new Promise(r => setTimeout(r, 1500))]);
          await window.lockCoverViewUI?.();
        } else {
          await window.clearBrowserCacheAndHistoryTraces?.(false);
          await logoutNow('🔒 Session auto-locked after inactivity.');
        }
      }
    } catch (_) {}
  }, 15000);
}
window.initIdleAutoLockMonitor = initIdleAutoLockMonitor;
initIdleAutoLockMonitor();
