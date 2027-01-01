import { ubus, safeStorageGet } from './api.js';
import { DOCS_TOPICS, ensureDocsLoaded, COCKPIT_DEFAULTS, getDynamicLanExampleIp, getDynamicServerDefaultDns, state, setCardOpen, escapeHtml, escapeJsAttr, formatBytes, resolveCardSectionForRoute, bindDebouncedSearchInput, recordNoteMtime, saveNoteWithConcurrency, CONFLICT_TOAST_MSG } from './state.js';
import { CARD_POPUP_META, renderRelatedMenuBtn, renderConnectedCardsHelpBox, closeAllRelatedMenus, recordPopupUndo as _rawRecordPopupUndo, INTERFACE_SEARCH_CATALOG, getProviderMeta, providerSupportsPools, providerSupportsOpenVpn, getProviderDefaultPort } from './catalogs.js';
const recordPopupUndo = (label, undoFn) => {
  if (CARD_POPUP_META?.[state.cardPopup?.cardId]?.actionOnly) return;
  return _rawRecordPopupUndo(label, undoFn);
};
import { callRpc, showToast, showCockpitConfirm, showCockpitPrompt, copyTextWithAutoClear, showFlightProgressModal, hideFlightProgressModal, notifyPopupRenderComplete, notifyPopupClosedComplete, downloadBlobFile } from './ui_dialogs.js';
import { getActiveEl, markInputInvalid, validateFieldValue, validateSettingValue, stripInvisibleChars } from './validation.js';
import { renderReportCleanupCard, renderWorkloadOptimizerCard, renderBottleneckCard, renderMtuProbeCard, renderDnsRaceCard, startSupportDebugTrace, renderSupportDebugCard } from './diagnostics_tools.js';
import {
  getProviderBrandMeta,
  inferProfileProvider,
  buildDestinationCatalogView,
  renderDiagUsageSummaryGrid,
  bindDiagUsageCardEvents,
  renderSplitDevicesCoreSection,
  bindSplitDevicesCardEvents,
  renderSplitDomainsCard,
  bindSplitDomainsCardEvents,
  renderSplitInterfacesCard,
  bindSplitInterfacesCardEvents,
  renderSettingsVaultCard,
  renderSettingsAliasesCard,
  bindSettingsAliasesCardEvents,
  renderSettingsPortForwardCard,
  bindSettingsPortForwardCardEvents,
  renderMaintAutopilotCard,
  bindMaintAutopilotCardEvents,
  renderMaintFirewallCard,
  bindMaintFirewallCardEvents,
  renderMaintRepairCard,
  bindMaintRepairCardEvents,
  renderMaintCronCard,
  bindMaintCronCardEvents
} from './routes_primary.js';
import {
  renderServerRemoteGuardCard,
  bindServerRemoteGuardCardEvents,
  renderServerProfileCfgCard,
  bindServerProfileCfgCardEvents,
  renderNotifEngineCoreSection,
  bindNotifEngineCardEvents,
  renderSpeedtestCoreSection,
  renderLeakAuditCoreSection,
  bindLeakAuditCardEvents,
  renderBackupCoreSection,
  bindBackupCardEvents
} from './routes_views.js';

const normalizeUpdateInfo = (...args) => window.normalizeUpdateInfo(...args);
const updateVersionBadgesUI = (...args) => window.updateVersionBadgesUI(...args);
const renderSoftwareUpdatesCard = (...args) => window.renderSoftwareUpdatesCard(...args);
const normalizeRouteName = (...args) => window.normalizeRouteName(...args);
const navigate = (...args) => window.navigate(...args);
const refreshTelemetry = (...args) => window.refreshTelemetry(...args);
const fetchRouteData = (...args) => window.fetchRouteData(...args);
const activateConfig = (...args) => window.activateConfig(...args);
const addDomainBypass = (...args) => window.addDomainBypass(...args);
const removeDomainBypass = (...args) => window.removeDomainBypass(...args);
const addServicePreset = (...args) => window.addServicePreset(...args);
const savePortForwardTarget = (...args) => window.savePortForwardTarget(...args);
const saveOvpnVaultCreds = (...args) => window.saveOvpnVaultCreds(...args);
const renderOvpnEngineCard = (...args) => window.renderOvpnEngineCard(...args);
const runLeakTest = (...args) => window.runLeakTest(...args);
const saveServerConfig = (...args) => window.saveServerConfig(...args);
const saveRemoteGuardUI = (...args) => window.saveRemoteGuardUI(...args);
const closeClientModal = (...args) => window.closeClientModal(...args);
const closeHelpModal = (...args) => window.closeHelpModal(...args);
const toggleStandbyConfig = (...args) => window.toggleStandbyConfig(...args);
const addManualDeviceBypass = (...args) => window.addManualDeviceBypass(...args);
const closeStaticModal = (...args) => window.closeStaticModal(...args);
const saveNotificationConfig = (...args) => window.saveNotificationConfig(...args);
const closeViewConfigModal = (...args) => window.closeViewConfigModal(...args);
const getRouteTitle = (...args) => window.getRouteTitle(...args);
const applySetting = (...args) => window.applySetting(...args);
const settingsRowsHtml = (...args) => window.settingsRowsHtml(...args);
const bindSettingsHandlers = (...args) => window.bindSettingsHandlers(...args);
const pinStandbyFromInput = (...args) => window.pinStandbyFromInput(...args);
const renderAdvancedSettingsCard = (...args) => window.renderAdvancedSettingsCard(...args);
const renderContentArea = (...args) => window.renderContentArea(...args);

// ==============================================================================
// WGOPilot™ — Interface/KB Search, In-Place Card Popups & Global Modals (modals_and_search.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

// QR SVG sanitizer: strict DOMParser allowlist rebuild (not a regex denylist). Only plain
// geometry elements and presentational attributes survive; no href/xlink, no event
// handlers, no style, no <use>/<script>/<foreignObject>. Entity-encoded tricks such as
// "&#106;avascript:" are decoded by the parser and then dropped with their attribute.
const QR_SVG_NS = 'http://www.w3.org/2000/svg';
const QR_SVG_TAGS = new Set(['svg', 'g', 'path', 'rect', 'polygon', 'polyline', 'circle', 'ellipse', 'line', 'title', 'desc']);
const QR_SVG_ATTRS = new Set([
  'width', 'height', 'viewbox', 'version', 'preserveaspectratio', 'shape-rendering',
  'd', 'x', 'y', 'x1', 'y1', 'x2', 'y2', 'cx', 'cy', 'r', 'rx', 'ry', 'points',
  'fill', 'fill-rule', 'fill-opacity', 'stroke', 'stroke-width', 'stroke-linecap',
  'stroke-linejoin', 'stroke-opacity', 'opacity', 'transform'
]);

function sanitizeQrSvg(svg) {
  const s = String(svg || '').trim();
  if (!s) return '';
  if (typeof DOMParser === 'undefined' || typeof XMLSerializer === 'undefined') return '';
  let doc;
  try {
    doc = new DOMParser().parseFromString(s, 'image/svg+xml');
  } catch (_) {
    return '';
  }
  const root = doc && doc.documentElement;
  if (!root || root.localName !== 'svg' || root.namespaceURI !== QR_SVG_NS) return '';
  if (doc.getElementsByTagName('parsererror').length) return '';

  const rebuild = (src, depth) => {
    if (depth > 16) return null;
    const tag = String(src.localName || '').toLowerCase();
    if (src.namespaceURI !== QR_SVG_NS || !QR_SVG_TAGS.has(tag)) return null;
    const out = document.createElementNS(QR_SVG_NS, src.localName);
    for (const attr of Array.from(src.attributes)) {
      if (attr.namespaceURI) continue; // xmlns / xlink:* / any namespaced attribute
      const name = attr.localName;
      if (!QR_SVG_ATTRS.has(name.toLowerCase())) continue;
      const val = String(attr.value || '');
      if (/[<>]|url\s*\(|script\s*:|expression\s*\(/i.test(val)) continue;
      out.setAttribute(name, val);
    }
    // qrencode --svg-path emits style="stroke:#000000"; convert only simple, safe
    // declarations into presentation attributes instead of keeping raw CSS.
    const styleVal = src.getAttribute && src.getAttribute('style');
    if (styleVal) {
      for (const decl of String(styleVal).split(';')) {
        const m = decl.match(/^\s*([a-z-]+)\s*:\s*([#\w.,%\s-]+?)\s*$/i);
        if (!m) continue;
        const prop = m[1].toLowerCase();
        if (QR_SVG_ATTRS.has(prop) && /^(?:fill|stroke|opacity|shape-rendering)/.test(prop) && !out.hasAttribute(prop)) {
          out.setAttribute(prop, m[2]);
        }
      }
    }
    for (const child of Array.from(src.childNodes)) {
      if (child.nodeType === 1) {
        const c = rebuild(child, depth + 1);
        if (c) out.appendChild(c);
      } else if (child.nodeType === 3 && (tag === 'title' || tag === 'desc')) {
        out.appendChild(document.createTextNode(child.nodeValue || ''));
      }
    }
    return out;
  };

  try {
    const cleaned = rebuild(root, 0);
    return cleaned ? new XMLSerializer().serializeToString(cleaned) : '';
  } catch (_) {
    return '';
  }
}

export function navigateToCard(route, cardId) {
  if (cardId && String(cardId).startsWith('qs-') && typeof window.openQuickSetupModal === 'function') {
    return window.openQuickSetupModal(cardId);
  }
  if (cardId && CARD_POPUP_META[cardId]) {
    return openCardPopup(cardId);
  }
  const normRoute = normalizeRouteName(route);
  if (cardId) {
    setCardOpen(cardId, true, false);
    if (state.routeSection && state.routeSection[normRoute] && state.routeSection[normRoute] !== 'all') {
      const targetSec = resolveCardSectionForRoute(normRoute, cardId) || 'all';
      if (state.routeSection[normRoute] !== targetSec) {
        state.routeSection[normRoute] = targetSec;
      }
    }
  }
  if (state.currentRoute !== normRoute) {
    navigate(normRoute);
  } else {
    renderContentArea();
  }
  if (cardId) {
    setTimeout(() => {
      const el = document.querySelector(`[data-card-id="${cardId}"]`) || document.getElementById(cardId);
      if (el) {
        el.scrollIntoView({ behavior: 'smooth', block: 'start' });
        const prevTransition = el.style.transition;
        const prevBoxShadow = el.style.boxShadow;
        el.style.transition = 'box-shadow 0.3s ease, border-color 0.3s ease';
        el.style.boxShadow = '0 0 0 2px var(--accent-cyan), 0 8px 24px rgba(0, 180, 216, 0.28)';
        setTimeout(() => {
          el.style.boxShadow = prevBoxShadow;
          el.style.transition = prevTransition;
        }, 2200);
      }
    }, 150);
  }
}
window.navigateToCard = navigateToCard;


export const INTERFACE_SEARCH_INDEX = INTERFACE_SEARCH_CATALOG;
if (typeof window !== 'undefined') {
  window.INTERFACE_SEARCH_INDEX = INTERFACE_SEARCH_INDEX;
}

function isSection4SearchItem(item) {
  if (!item) return false;
  if (item.requiresStealthAck === true) return true;
  const cardId = String(item.cardId || '').toLowerCase();
  const popupCardId = String(item.popupCardId || '').toLowerCase();
  const focusElId = String(item.focusElId || '').toLowerCase();
  const targetElId = String(item.targetElId || '').toLowerCase();
  return (
    cardId === 'settings-card-stealth' ||
    popupCardId === 'settings-card-stealth' ||
    cardId === 'settings-sec-stealth' ||
    focusElId === 'btn-travel-capsule' ||
    targetElId === 'btn-travel-capsule'
  );
}

function getSpotlightDefaultItems() {
  return [];
}

export function findInterfaceMatches(rawQuery) {
  const q = String(rawQuery || '').trim().toLowerCase();
  if (!q) return { matches: [], exactSingle: null };
  const tokens = q.split(/\s+/).filter(Boolean);
  const coverLocked = typeof window.isCoverModeLocked === 'function' ? window.isCoverModeLocked() : false;
  const isDiscreet = Boolean(typeof window !== 'undefined' && window.isDiscreetModeActive?.());

  const quickFlights = [];
  const prov = String(state.status?.provider || state.settings?.provider || 'nordvpn').toLowerCase();
  const gateSel = String(state.status?.gate_select || state.settings?.gate_select || '').toLowerCase();
  const isAutomated = !['custom', 'manual', 'static'].includes(prov) && gateSel !== 'custom';
  if (isAutomated && typeof buildDestinationCatalogView === 'function') {
    try {
      const catView = buildDestinationCatalogView(q);
      const cityHits = Array.isArray(catView?.directCityMatches) ? catView.directCityMatches.slice(0, 5) : [];
      cityHits.forEach((m) => {
        const cityDisp = typeof window.formatDestinationLabel === 'function' ? window.formatDestinationLabel(m.city) : m.city;
        const cc = String(m.countryCode || '').toUpperCase();
        const iataTag = m.iataCode ? ` [${m.iataCode}]` : '';
        quickFlights.push({
          id: `spotlight-fly-${String(m.city || '').toLowerCase()}-${cc.toLowerCase()}`,
          actionType: 'fly_city',
          flyTarget: `${m.city}:${cc}`,
          icon: '🛫',
          title: `Fly directly to ${cityDisp} (${cc})${iataTag}`,
          category: 'Direct City Flight',
          breadcrumb: `Flight Control > Select Destination > ${m.countryName || cc}`,
          desc: `Connect outbound VPN directly to ${cityDisp} (${cc}) via ${prov.toUpperCase()}`
        });
      });
    } catch (_) {}
  } else if (!isAutomated) {
    const wgCfgs = Array.isArray(state.configs) ? state.configs : [];
    const ovCfgs = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : [];
    const cfgMatches = [];
    wgCfgs.forEach((c) => {
      const name = String(c.relative_path || c.filename || c || '');
      if (!name) return;
      const hay = `${name} ${c.endpoint || ''} wireguard conf`.toLowerCase();
      if (tokens.every(t => hay.includes(t))) {
        cfgMatches.push({ kind: 'wg', name });
      }
    });
    ovCfgs.forEach((p) => {
      const name = String(p.filename || p.name || p || '');
      if (!name) return;
      const hay = `${name} ${p.remote || ''} ${p.proto || ''} openvpn ovpn`.toLowerCase();
      if (tokens.every(t => hay.includes(t))) {
        cfgMatches.push({ kind: 'ovpn', name });
      }
    });
    cfgMatches.slice(0, 5).forEach((m, idx) => {
      quickFlights.push({
        id: `spotlight-cfg-${idx}-${m.kind}`,
        actionType: 'activate_conf',
        confKind: m.kind,
        confName: m.name,
        icon: m.kind === 'ovpn' ? '🛡️' : '📁',
        title: `Fly with ${m.kind === 'ovpn' ? 'OpenVPN®' : 'WireGuard®'} Profile: ${m.name}`,
        category: 'Static Profile',
        breadcrumb: 'Flight Control > Config Files (.conf / .ovpn)',
        desc: `Activate saved ${m.kind === 'ovpn' ? '.ovpn' : '.conf'} tunnel profile directly`
      });
    });
  }

  const scored = [];
  for (const item of INTERFACE_SEARCH_INDEX) {
    if (coverLocked && isSection4SearchItem(item)) {
      continue;
    }
    if (isDiscreet && item.id === 'providers-support') {
      continue;
    }
    const itemTitle = String(item.title || '');
    const itemId = String(item.id || '');
    const primList = (item.primaryKeywords || []).map(k => String(k || '').toLowerCase());
    // Search strictly against setting/tool title and curated keywords (never prose descriptions, reports, or logs)
    const hay = `${itemTitle} ${primList.join(' ')} ${item.keywords || ''}`.toLowerCase();
    const exactPrimary = primList.some(pk => pk === q || (q.length >= 3 && pk.includes(q) && itemId.startsWith('notif-') && q === 'ntfy'));
    const allTokensMatch = tokens.every(t => hay.includes(t));
    if (!allTokensMatch && !exactPrimary) continue;

    let score = 10;
    if (primList.includes(q)) score += 100;
    else if (primList.some(pk => pk.startsWith(q))) score += 60;
    if (itemTitle.toLowerCase().includes(q)) score += 40;
    scored.push({ item, score, exactPrimary: primList.includes(q) });
  }

  scored.sort((a, b) => b.score - a.score);
  const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
  const glossaryHits = [];
  if (!isDiscreet && glossaryList.length) {
    for (const term of glossaryList) {
      if (!term || !term.id) continue;
      const shortList = Array.isArray(term.shortTerms)
        ? term.shortTerms
        : (typeof term.shortTerms === 'string' && term.shortTerms.trim() ? [term.shortTerms.trim()] : []);
      const hay = `${term.term || ''} ${shortList.join(' ')} ${term.id || ''}`.toLowerCase();
      if (!tokens.every(t => hay.includes(t))) continue;

      const lowTerm = String(term.term || '').toLowerCase();
      const lowId = String(term.id || '').toLowerCase();
      const lowShorts = shortList.map(s => String(s || '').toLowerCase());
      let score = 8;
      if (lowId === q || lowTerm === q || lowShorts.includes(q)) score += 90;
      else if (lowTerm.startsWith(q) || lowShorts.some(s => s.startsWith(q))) score += 50;
      else if (lowTerm.includes(q)) score += 30;

      glossaryHits.push({
        item: {
          id: `spotlight-glossary-${term.id}`,
          actionType: 'glossary_term',
          glossaryId: term.id,
          icon: '🔤',
          title: `Glossary: ${term.term}`,
          category: 'Glossary Definition',
          breadcrumb: 'Knowledge Base > Glossary of Terms (A–Z)',
          desc: term.definition || ''
        },
        score
      });
    }
    glossaryHits.sort((a, b) => b.score - a.score);
  }
  const combined = [...scored.map(s => ({ item: s.item, score: s.score })), ...glossaryHits];
  combined.sort((a, b) => b.score - a.score);
  const matches = [...quickFlights, ...combined.map(c => c.item)];
  const exactHits = scored.filter(s => s.exactPrimary);
  const exactSingle = quickFlights.length === 0
    ? (matches.length === 1 ? matches[0] : (exactHits.length === 1 ? exactHits[0].item : null))
    : null;
  return { matches, exactSingle };
}

export function spotlightSearchedElement(targetEl, focusEl = null, inPopup = false) {
  if (!targetEl) return;
  const popupBody = inPopup ? document.querySelector('#card-popup-backdrop .card-popup-body') : null;
  if (popupBody && popupBody.contains(targetEl)) {
    const bodyRect = popupBody.getBoundingClientRect();
    const elRect = targetEl.getBoundingClientRect();
    const targetTopInBody = (elRect.top - bodyRect.top) + popupBody.scrollTop;
    const desiredScrollTop = Math.max(0, targetTopInBody - Math.max(24, (popupBody.clientHeight - elRect.height) / 2));
    popupBody.scrollTo({ top: desiredScrollTop, behavior: 'smooth' });
  } else {
    const viewH = window.innerHeight || document.documentElement.clientHeight || 800;
    const isCompactTarget = Boolean(focusEl) || (targetEl.offsetHeight > 0 && targetEl.offsetHeight < viewH * 0.65);
    if (isCompactTarget) {
      targetEl.scrollIntoView({ behavior: 'smooth', block: 'center' });
    } else {
      const rect = targetEl.getBoundingClientRect();
      const absTop = rect.top + (window.scrollY || window.pageYOffset || 0) - 82;
      window.scrollTo({ top: Math.max(0, absTop), behavior: 'smooth' });
    }
  }

  document.querySelectorAll('.search-spotlight-target').forEach(el => el.classList.remove('search-spotlight-target'));
  document.querySelectorAll('.search-spotlight-control').forEach(el => el.classList.remove('search-spotlight-control'));

  targetEl.classList.add('search-spotlight-target');
  if (focusEl && focusEl !== targetEl) {
    focusEl.classList.add('search-spotlight-control');
  }

  if (focusEl && typeof focusEl.focus === 'function') {
    setTimeout(() => {
      try { focusEl.focus({ preventScroll: true }); } catch (e) {}
    }, 140);
  }

  setTimeout(() => {
    targetEl.classList.remove('search-spotlight-target');
    if (focusEl) focusEl.classList.remove('search-spotlight-control');
  }, 3500);
}
window.spotlightSearchedElement = spotlightSearchedElement;

function safeQuery(root, selector) {
  if (!root || !selector) return null;
  try {
    return root.querySelector(selector);
  } catch (_) {
    return null;
  }
}

export async function locateFromHelp(route, selector, cardId = '') {
  closeHelpModal();
  if (state.cardPopup?.active && (!cardId || state.cardPopup.cardId === cardId)) {
    setTimeout(() => {
      const popupRoot = document.querySelector('#card-popup-backdrop .card-popup-body') || document;
      const focusEl = selector ? (safeQuery(popupRoot, selector) || safeQuery(document, selector)) : null;
      const rowEl = focusEl ? focusEl.closest('.setting-row, .card-row, .form-group, .card') : null;
      spotlightSearchedElement(rowEl || focusEl || popupRoot, focusEl, true);
    }, 80);
    return;
  }
  const normRoute = normalizeRouteName(route || state.currentRoute);
  if (cardId) setCardOpen(cardId, true, false);
  if (state.routeSection && state.routeSection[normRoute] && state.routeSection[normRoute] !== 'all') {
    const targetSec = (cardId ? resolveCardSectionForRoute(normRoute, cardId) : null) || 'all';
    if (state.routeSection[normRoute] !== targetSec) {
      state.routeSection[normRoute] = targetSec;
    }
  }
  if (state.currentRoute !== normRoute) {
    await navigate(normRoute);
  } else {
    renderContentArea();
  }
  setTimeout(() => {
    let focusEl = selector ? safeQuery(document, selector) : null;
    if (focusEl) {
      const secWrap = focusEl.closest('[data-route-sec]');
      const secId = secWrap?.getAttribute('data-route-sec');
      if (secId && state.routeSection && state.routeSection[normRoute] && state.routeSection[normRoute] !== 'all' && state.routeSection[normRoute] !== secId) {
        state.routeSection[normRoute] = secId;
        renderContentArea();
        focusEl = selector ? safeQuery(document, selector) : null;
      }
      const parentCard = focusEl?.closest('[data-card-id]');
      const parentCardId = parentCard?.getAttribute('data-card-id');
      if (parentCardId && parentCard.classList.contains('card-collapsed')) {
        setCardOpen(parentCardId, true, false);
        renderContentArea();
        focusEl = selector ? safeQuery(document, selector) : null;
      }
    }
    const rowEl = focusEl ? focusEl.closest('.setting-row, .card-row, .form-group') : null;
    const cardEl = cardId ? (document.getElementById(cardId) || document.querySelector(`[data-card-id="${cardId}"]`)) : null;
    spotlightSearchedElement(rowEl || focusEl || cardEl, focusEl, false);
  }, 100);
}
window.locateFromHelp = locateFromHelp;

export function hasDirtyHelpNote() {
  const el = document.getElementById('modal-note-text');
  if (!el) return false;
  if (el.hasAttribute('data-initial-val') && typeof window.isControlModifiedByUser === 'function' && !window.isControlModifiedByUser(el)) {
    return false;
  }
  const current = (el.value || '').trim();
  const initial = (state.modalNote?.text || '').trim();
  return current !== initial;
}
window.hasDirtyHelpNote = hasDirtyHelpNote;

export async function openPopupFromHelp(cardId, selector = '') {
  if (hasDirtyHelpNote()) {
    const ok = await (window.uiConfirm || window.showCockpitConfirm)(
      'You have unsaved changes in your Personal Card Note. Discard changes and open connected card?',
      { title: 'Unsaved Personal Note', confirmText: 'Discard & Open', danger: true }
    );
    if (!ok) return;
  }
  const prevHelpTopic = state.helpModal || '';
  closeHelpModal();
  await openCardPopup(cardId, selector, prevHelpTopic);
}
window.openPopupFromHelp = openPopupFromHelp;

window.downloadOfflineHandbook = async function downloadOfflineHandbook() {
  try {
    await ensureDocsLoaded();
    const topics = Object.entries(DOCS_TOPICS || {});
    if (!topics.length) {
      showToast('Knowledge Base topics are still loading...', 'warning');
      return;
    }
    const ver = state.status?.version || '1.0.0';
    const tocHtml = topics.map(([k, t]) =>
      `<a href="#topic-${escapeHtml(k)}" style="display:inline-flex;align-items:center;gap:6px;padding:6px 12px;background:#0f1d3a;border:1px solid #1e3a6e;border-radius:8px;color:#38bdf8;text-decoration:none;font-size:13px;font-weight:700;"><span>${t.icon || '📖'}</span> ${escapeHtml(t.title)}</a>`
    ).join('');
    const bodyHtml = topics.map(([k, t]) => `
      <section id="topic-${escapeHtml(k)}" style="background:#0a1428;border:1px solid #1e293b;border-radius:12px;padding:24px;margin-bottom:24px;">
        <h2 style="margin:0 0 6px 0;color:#f8fafc;font-size:20px;">${escapeHtml(t.icon || '📖')} ${escapeHtml(t.title)}</h2>
        <div style="font-size:12px;color:#38bdf8;font-weight:700;margin-bottom:12px;">${escapeHtml(t.badge || 'WGOPilot™ Cockpit')}</div>
        <div style="background:rgba(56,189,248,0.08);border-left:3px solid #38bdf8;padding:10px 14px;border-radius:6px;color:#cbd5e1;font-size:13.5px;margin-bottom:16px;">${escapeHtml(t.summary || '')}</div>
        <div style="color:#e2e8f0;font-size:14px;line-height:1.7;">${t.content || ''}</div>
        <div style="margin-top:14px;"><a href="#top" style="color:#38bdf8;font-size:12px;text-decoration:none;font-weight:700;">⬆️ Back to Top</a></div>
      </section>
    `).join('');
    const fullHtml = `<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>WGOPilot™ v${escapeHtml(ver)} — Complete Offline User & Admin Handbook</title>
<style>
  body { background:#040914; color:#e2e8f0; font-family:system-ui,-apple-system,sans-serif; margin:0; padding:24px; line-height:1.6; }
  .wrap { max-width:1040px; margin:0 auto; }
  details { background:#070f22; border:1px solid #1e293b; border-radius:8px; padding:10px 14px; margin:10px 0; }
  summary { cursor:pointer; font-weight:700; color:#38bdf8; }
  code, pre { background:#020617; color:#38bdf8; padding:2px 6px; border-radius:4px; font-family:monospace; }
  pre { padding:12px; overflow-x:auto; }
  table { width:100%; border-collapse:collapse; margin:12px 0; }
  th, td { border:1px solid #1e293b; padding:8px 10px; text-align:left; font-size:13px; }
  th { background:#0f1d3a; color:#38bdf8; }
</style>
</head>
<body id="top">
  <div class="wrap">
    <header style="margin-bottom:24px;padding-bottom:16px;border-bottom:1px solid #1e293b;">
      <h1 style="margin:0;color:#f8fafc;font-size:26px;">✈️ WGOPilot™ v${escapeHtml(ver)} — Offline Knowledge Base &amp; Handbook</h1>
      <p style="margin:6px 0 14px 0;color:#94a3b8;font-size:14px;">Self-contained offline reference for PC, Mac, tablet, or phone. Copyright © 2026 Popeye-D-Sailor.</p>
      <div style="display:flex;flex-wrap:wrap;gap:8px;">${tocHtml}</div>
    </header>
    ${bodyHtml}
  </div>
</body>
</html>`;
    downloadBlobFile(`WGOPilot-v${ver}-Offline-Handbook.html`, fullHtml, 'text/html;charset=utf-8', 400);
    showToast('Downloaded WGOPilot Offline Handbook (.html)!', 'success');
  } catch (err) {
    console.error('Failed to download offline handbook:', err);
    showToast('Could not generate offline handbook', 'error');
  }
};

export async function jumpToInterfaceSearchResult(item, openAsPopup = false) {
  if (!item) return;
  if (isSection4SearchItem(item)) {
    const isSection4Acked = Boolean(window.isStealthSafetyAcked?.());
    if (!isSection4Acked && typeof window.openStealthSafetyBriefingModal === 'function') {
      window.openStealthSafetyBriefingModal();
      return;
    }
  }
  const savedSpotlight = (openAsPopup && state.interfaceSearchModal)
    ? { ...state.interfaceSearchModal }
    : null;
  state.interfaceSearchModal = null;
  state.interfaceSearchOpen = false;
  const pop = document.getElementById('topbar-search-popover');
  const btn = document.getElementById('btn-topbar-search-toggle');
  if (pop) pop.style.display = 'none';
  if (btn) btn.classList.remove('active');

  if (item.actionType === 'fly_city' && item.flyTarget) {
    if (typeof window.switchDestination === 'function') {
      await window.switchDestination(item.flyTarget);
    }
    return;
  }
  if (item.actionType === 'activate_conf' && item.confName) {
    if (item.confKind === 'ovpn' && typeof window.activateOvpn === 'function') {
      await window.activateOvpn(item.confName, 'openvpn_udp');
    } else if (typeof activateConfig === 'function') {
      await activateConfig(item.confName);
    }
    return;
  }

  if (item.actionType === 'glossary_term' && item.glossaryId) {
    if (openAsPopup) {
      await openGlossaryTermModal(item.glossaryId);
    } else {
      await jumpToGlossaryTermInKb(item.glossaryId);
    }
    return;
  }

  if (item.cardId && String(item.cardId).startsWith('qs-') && typeof window.openQuickSetupModal === 'function') {
    await window.openQuickSetupModal(item.cardId);
    showToast(`🔍 Opened: ${item.title}`, 'info');
    return;
  }

  if (openAsPopup && (item.popupCardId || item.cardId) && CARD_POPUP_META[item.popupCardId || item.cardId]) {
    await window.openCardPopup(item.popupCardId || item.cardId, '', '', savedSpotlight);
    if (item.notifService && state.notifications?.config) {
      state.notifications.config.service = item.notifService;
      renderContentArea();
    }
    setTimeout(() => {
      const popupRoot = document.querySelector('#card-popup-backdrop .card-popup-body') || document;
      const focusEl = item.focusElId
        ? (popupRoot.querySelector(`#${item.focusElId}`) || getActiveEl(item.focusElId))
        : null;
      const rowEl = focusEl ? focusEl.closest('.setting-row, .card-row, .form-group') : null;
      const targetEl = rowEl || focusEl || popupRoot.querySelector('.card') || popupRoot;
      spotlightSearchedElement(targetEl, focusEl, true);
    }, 80);
    showToast(`🔍 Opened: ${item.title}`, 'info');
    return;
  }

  // Close any open in-place popup when navigating to the full screen
  if (state.cardPopup?.active) {
    state.cardPopup = { active: false, cardId: null, loading: false, committing: false, cancelling: false, undoStack: [] };
  }

  if (item.cardId) {
    setCardOpen(item.cardId, true, false);
  }

  const targetRoute = normalizeRouteName(item.route);
  if (state.currentRoute !== targetRoute) {
    await navigate(targetRoute);
  } else {
    await fetchRouteData(targetRoute, { silent: true });
  }

  if (item.notifService && state.notifications?.config) {
    state.notifications.config.service = item.notifService;
  }
  renderContentArea();

  setTimeout(() => {
    const focusEl = item.focusElId ? document.getElementById(item.focusElId) : null;
    const rowEl = focusEl ? focusEl.closest('.setting-row, .card-row, .form-group') : null;
    const cardEl = item.cardId
      ? (document.getElementById(item.cardId) || document.querySelector(`[data-card-id="${item.cardId}"]`))
      : null;
    const targetEl = rowEl || focusEl || cardEl || document.querySelector('.viewport .card');
    spotlightSearchedElement(targetEl, focusEl, false);
  }, 80);

  showToast(`🔍 Jumped to: ${item.title} (${item.breadcrumb})`, 'success');
}
window.jumpToInterfaceSearchResult = jumpToInterfaceSearchResult;

export function positionTopbarSearchPopover() {
  const pop = document.getElementById('topbar-search-popover');
  const btn = document.getElementById('btn-topbar-search-toggle');
  if (!pop || !btn || !state.interfaceSearchOpen) return;
  pop.style.left = '0px';
  pop.style.right = 'auto';
  const btnRect = btn.getBoundingClientRect();
  const popW = pop.offsetWidth || 420;
  const vpEl = document.querySelector('.viewport');
  const minLeft = vpEl ? vpEl.getBoundingClientRect().left + 12 : 12;
  const maxRight = (document.documentElement.clientWidth || window.innerWidth || 1024) - 12;
  let offsetLeft = 0;
  if (btnRect.left + popW > maxRight) {
    offsetLeft = maxRight - (btnRect.left + popW);
  }
  if (btnRect.left + offsetLeft < minLeft) {
    offsetLeft = minLeft - btnRect.left;
  }
  pop.style.left = `${Math.round(offsetLeft)}px`;
}

export function toggleTopbarSearch(event) {
  if (event) event.stopPropagation();
  state.interfaceSearchOpen = !state.interfaceSearchOpen;
  const pop = document.getElementById('topbar-search-popover');
  const btn = document.getElementById('btn-topbar-search-toggle');
  if (pop) {
    pop.style.display = state.interfaceSearchOpen ? 'flex' : 'none';
  }
  if (btn) {
    btn.classList.toggle('active', state.interfaceSearchOpen);
  }
  if (state.interfaceSearchOpen) {
    positionTopbarSearchPopover();
    setTimeout(() => {
      positionTopbarSearchPopover();
      const inp = document.getElementById('topbar-interface-search-input');
      if (inp) {
        inp.focus();
        inp.select();
      }
    }, 20);
  }
}
window.addEventListener('resize', () => {
  if (state.interfaceSearchOpen) positionTopbarSearchPopover();
});
window.toggleTopbarSearch = toggleTopbarSearch;

export function closeTopbarSearch() {
  if (!state.interfaceSearchOpen) return;
  state.interfaceSearchOpen = false;
  const pop = document.getElementById('topbar-search-popover');
  const btn = document.getElementById('btn-topbar-search-toggle');
  if (pop) pop.style.display = 'none';
  if (btn) btn.classList.remove('active');
}
window.closeTopbarSearch = closeTopbarSearch;

document.addEventListener('click', (e) => {
  if (!state.interfaceSearchOpen) return;
  if (e.target && e.target.closest && e.target.closest('.topbar-search-wrap')) return;
  closeTopbarSearch();
});

export function runInterfaceSearch(rawQuery) {
  const inputEl = document.getElementById('topbar-interface-search-input');
  const q = String(rawQuery !== undefined ? rawQuery : (inputEl ? inputEl.value : state.interfaceSearchQuery || '')).trim();
  state.interfaceSearchQuery = q;
  if (!q) {
    showToast('Type a setting or tool keyword to search (e.g. ntfy, mtu, dns, port, standby).', 'info');
    inputEl?.focus();
    return;
  }
  const { matches, exactSingle } = findInterfaceMatches(q);
  if (matches.length === 0) {
    showToast(`No interface screen or setting matched "${q}". Try searching in 📖 Knowledge Base for articles.`, 'warning');
    return;
  }
  closeTopbarSearch();
  if (matches.length === 1 || (exactSingle && matches.length <= 2 && exactSingle.id.startsWith('notif-'))) {
    const target = exactSingle || matches[0];
    jumpToInterfaceSearchResult(target, false);
    return;
  }
  state.interfaceSearchModal = {
    query: q,
    results: matches,
    activeIdx: 0,
    spotlight: true
  };
  renderContentArea();
  setTimeout(() => {
    const inp = document.getElementById('spotlight-interface-search-input');
    if (inp) {
      inp.focus();
      inp.select();
    }
  }, 20);
}
window.runInterfaceSearch = runInterfaceSearch;

function _renderSpotlightResultsInnerHtml(sm) {
  const results = Array.isArray(sm?.results) ? sm.results : [];
  const trimmedQ = String(sm?.query || '').trim();
  const activeIdx = Math.max(0, Math.min(results.length - 1, Number(sm?.activeIdx || 0)));
  if (!trimmedQ) {
    const suggestions = [
      { label: '📍 Charlotte (CLT)', q: 'charlotte' },
      { label: '🔔 Push Alerts (ntfy)', q: 'ntfy' },
      { label: '🛡️ DNS & MTU', q: 'dns' },
      { label: '🔑 Hardware Vault', q: 'vault' },
      { label: '📱 Client QR Codes', q: 'qr' },
      { label: '🩺 12-Pt Self-Analyzer', q: 'analyzer' }
    ];
    return `
      <div class="card" style="padding: 18px 20px; text-align: center; color: var(--text-muted); background: var(--bg-surface-recessed);">
        <div style="font-size: 13px; font-weight: 700; color: var(--text-main); margin-bottom: 6px;">
          Start typing above to search across every WGOPilot™ screen, setting, or destination city
        </div>
        <div style="font-size: 11.5px; color: var(--text-dim); margin-bottom: 12px;">
          Or click a popular quick search below:
        </div>
        <div style="display: flex; gap: 6px; flex-wrap: wrap; justify-content: center;">
          ${suggestions.map(s => `
            <button type="button" class="hud-toggle-btn" onclick="const inp = document.getElementById('spotlight-interface-search-input'); if (inp) { inp.value = '${escapeJsAttr(s.q)}'; inp.focus(); } window.updateSpotlightSearchInput('${escapeJsAttr(s.q)}');" style="font-size: 11.5px; padding: 5px 11px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.38);">
              ${escapeHtml(s.label)}
            </button>
          `).join('')}
        </div>
      </div>
    `;
  }
  if (!results.length) {
    return `<div style="padding: 20px; text-align: center; color: var(--text-dim); font-size: 12.5px;">No matching settings, actions, or cities found for "<strong>${escapeHtml(trimmedQ)}</strong>".</div>`;
  }
  return results.map((item, idx) => {
    const isGlossary = item.actionType === 'glossary_term';
    const hasPopup = Boolean(((item.popupCardId || item.cardId) && CARD_POPUP_META[item.popupCardId || item.cardId]) || isGlossary);
    const isSel = idx === activeIdx;
    const isDirectAction = item.actionType === 'fly_city' || item.actionType === 'activate_conf';
    return `
      <div
        id="spotlight-result-row-${idx}"
        class="card"
        style="padding: 11px 14px; background: ${isSel ? 'rgba(0, 180, 216, 0.13)' : 'var(--bg-surface-recessed)'}; border: 1.5px solid ${isSel ? 'var(--accent-cyan)' : 'rgba(0, 180, 216, 0.25)'}; display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;"
        onmouseenter="window.selectSpotlightIndex(${idx}, false)"
      >
        <div style="flex: 1 1 320px; min-width: 0;">
          <div class="u-flex-center-wrap">
            <span style="font-size: 18px;">${item.icon}</span>
            <strong style="font-size: 13.5px; color: var(--text-main);">${escapeHtml(item.title)}</strong>
            <span class="${isDirectAction ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">${escapeHtml(item.category)}</span>
          </div>
          <div style="font-size: 11px; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 3px;">
            📍 ${escapeHtml(item.breadcrumb)}
          </div>
          <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 3px; line-height: 1.4;">
            ${escapeHtml(item.desc)}
          </div>
        </div>
        <div class="u-flex-gap6-wrap">
          ${hasPopup ? `
            <button type="button" class="hud-toggle-btn" onclick="window.jumpToInterfaceSearchById('${escapeJsAttr(item.id)}', true)" style="font-size: 11.5px; font-weight: 700; padding: 6px 10px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);" title="Open this card right here as an in-place pop-up without leaving your current page">
              🪟 Open Pop-Up
            </button>
          ` : ''}
          <button type="button" class="hud-toggle-btn" onclick="window.jumpToInterfaceSearchById('${escapeJsAttr(item.id)}', false)" style="background: ${item.actionType === 'fly_city' ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; color: var(--accent-contrast-text, #040914); font-size: 11.5px; font-weight: 800; padding: 6px 12px;">
            ${item.actionType === 'fly_city' ? '🛫 Fly Now' : (item.actionType === 'activate_conf' ? '✈️ Activate' : '🚀 Go to Screen')}
          </button>
        </div>
      </div>
    `;
  }).join('');
}

function _refreshSpotlightDomInPlace() {
  const sm = state.interfaceSearchModal;
  if (!sm) return;
  const listEl = document.getElementById('spotlight-results-list');
  const titleEl = document.getElementById('spotlight-results-heading');
  const q = String(sm.query || '').trim();
  if (titleEl) {
    titleEl.textContent = q
      ? `Spotlight Command Search — ${sm.results.length} Result${sm.results.length === 1 ? '' : 's'} for "${q}"`
      : 'Spotlight Command Search';
  }
  if (listEl) {
    listEl.innerHTML = _renderSpotlightResultsInnerHtml(sm);
    const actEl = document.getElementById(`spotlight-result-row-${sm.activeIdx || 0}`);
    actEl?.scrollIntoView?.({ block: 'nearest' });
  }
}

export function selectSpotlightIndex(idx, scroll = true) {
  const sm = state.interfaceSearchModal;
  if (!sm || !Array.isArray(sm.results) || !sm.results.length) return;
  const n = sm.results.length;
  sm.activeIdx = ((Number(idx) || 0) % n + n) % n;
  document.querySelectorAll('[id^="spotlight-result-row-"]').forEach((el, i) => {
    const active = i === sm.activeIdx;
    el.style.background = active ? 'rgba(0, 180, 216, 0.13)' : 'var(--bg-surface-recessed)';
    el.style.borderColor = active ? 'var(--accent-cyan)' : 'rgba(0, 180, 216, 0.25)';
  });
  if (scroll) {
    document.getElementById(`spotlight-result-row-${sm.activeIdx}`)?.scrollIntoView?.({ block: 'nearest' });
  }
}
window.selectSpotlightIndex = selectSpotlightIndex;

let _spotlightDocsKicked = false;
function _ensureDocsForSpotlight() {
  if (_spotlightDocsKicked) return;
  if (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS) && window.GLOSSARY_TERMS.length) {
    return;
  }
  _spotlightDocsKicked = true;
  ensureDocsLoaded().then(() => {
    if (state.interfaceSearchModal?.spotlight) {
      const curQ = String(state.interfaceSearchModal.query || '').trim();
      if (curQ.length >= 2) {
        state.interfaceSearchModal.results = findInterfaceMatches(curQ).matches;
        state.interfaceSearchModal.activeIdx = 0;
        _refreshSpotlightDomInPlace();
      }
    }
  }).catch(() => {});
}

export function updateSpotlightSearchInput(rawQuery) {
  const qStr = String(rawQuery ?? '');
  const trimmed = qStr.trim();
  const results = trimmed ? findInterfaceMatches(trimmed).matches : getSpotlightDefaultItems();
  if (!state.interfaceSearchModal) {
    state.interfaceSearchModal = { query: qStr, results, activeIdx: 0, spotlight: true };
  } else {
    state.interfaceSearchModal.query = qStr;
    state.interfaceSearchModal.results = results;
    state.interfaceSearchModal.activeIdx = 0;
  }
  _refreshSpotlightDomInPlace();
  if (trimmed.length >= 2) {
    _ensureDocsForSpotlight();
  }
}
window.updateSpotlightSearchInput = updateSpotlightSearchInput;

export function handleSpotlightKeydown(e) {
  const sm = state.interfaceSearchModal;
  if (!sm) return;
  const results = Array.isArray(sm.results) ? sm.results : [];
  if (e.key === 'Escape') {
    e.preventDefault();
    e.stopPropagation();
    closeInterfaceSearchModal();
    return;
  }
  if (e.key === 'ArrowDown') {
    e.preventDefault();
    if (results.length) selectSpotlightIndex((sm.activeIdx || 0) + 1, true);
    return;
  }
  if (e.key === 'ArrowUp') {
    e.preventDefault();
    if (results.length) selectSpotlightIndex((sm.activeIdx || 0) - 1, true);
    return;
  }
  if (e.key === 'Enter' && results.length) {
    e.preventDefault();
    const target = results[sm.activeIdx || 0] || results[0];
    if (target) {
      const asPopup = Boolean(e.shiftKey && (((target.popupCardId || target.cardId) && CARD_POPUP_META[target.popupCardId || target.cardId]) || target.actionType === 'glossary_term'));
      jumpToInterfaceSearchResult(target, asPopup);
    }
  }
}
window.handleSpotlightKeydown = handleSpotlightKeydown;

export async function openInterfaceSearchModal(initialQuery = '') {
  closeTopbarSearch();
  const qStr = String(initialQuery ?? '');
  const trimmed = qStr.trim();
  const results = trimmed ? findInterfaceMatches(trimmed).matches : getSpotlightDefaultItems();
  state.interfaceSearchModal = {
    query: qStr,
    results,
    activeIdx: 0,
    spotlight: true
  };
  renderContentArea();
  setTimeout(() => {
    const inp = document.getElementById('spotlight-interface-search-input');
    if (inp) {
      inp.focus();
      inp.select();
    }
  }, 20);

  const prov = String(state.status?.provider || state.settings?.provider || 'nordvpn').toLowerCase();
  const gateSel = String(state.status?.gate_select || state.settings?.gate_select || '').toLowerCase();
  const isAutomated = !['custom', 'manual', 'static'].includes(prov) && gateSel !== 'custom';
  try {
    if (trimmed.length >= 2) {
      _ensureDocsForSpotlight();
    }
    if (isAutomated && !state.destinationsLoaded) {
      const dRes = await ubus.call('wgopilot', 'getDestinations').catch(() => null);
      if (dRes && Array.isArray(dRes.destinations)) {
        state.destinations = dRes.destinations;
        if (dRes.aliases) state.aliases = dRes.aliases;
        if (dRes.user_aliases) state.userAliases = dRes.user_aliases;
        if (dRes.airports) state.airports = dRes.airports;
        state.destinationsLoaded = true;
      }
    } else if (!isAutomated && !state._configsLoadedOnce) {
      const [cRes, ovRes] = await Promise.all([
        ubus.call('wgopilot', 'getConfigs').catch(() => null),
        ubus.call('wgopilot', 'getOvpnStatus').catch(() => null)
      ]);
      if (cRes && Array.isArray(cRes.configs)) {
        state.configs = cRes.configs;
        state._configsLoadedOnce = true;
      }
      if (ovRes && ovRes.status === 'ok') {
        state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
      }
    }
    if (state.interfaceSearchModal?.spotlight) {
      const curQ = String(state.interfaceSearchModal.query || '').trim();
      state.interfaceSearchModal.results = curQ ? findInterfaceMatches(curQ).matches : getSpotlightDefaultItems();
      state.interfaceSearchModal.activeIdx = 0;
      _refreshSpotlightDomInPlace();
    }
  } catch (_) {}
}
window.openInterfaceSearchModal = openInterfaceSearchModal;

export function closeInterfaceSearchModal() {
  state.interfaceSearchModal = null;
  renderContentArea();
}
window.closeInterfaceSearchModal = closeInterfaceSearchModal;

export function jumpToInterfaceSearchById(itemId, openAsPopup = false) {
  const modalHits = Array.isArray(state.interfaceSearchModal?.results) ? state.interfaceSearchModal.results : [];
  const item = modalHits.find(x => x.id === itemId) || INTERFACE_SEARCH_CATALOG.find(x => x.id === itemId);
  if (item) jumpToInterfaceSearchResult(item, openAsPopup);
}
window.jumpToInterfaceSearchById = jumpToInterfaceSearchById;

// ---------------------------------------------------------------------------
// Knowledge Base Search Engine (First-Match Jump, Prev/Next Wrap-Around & Topic List)
// ---------------------------------------------------------------------------
export function highlightKbHtml(html, query, activeOccurrenceInTopic = -1, startHitIdx = 0) {
  const q = String(query || '').trim();
  if (!q || !html) return { html: html || '', count: 0, nextHitIdx: startHitIdx };
  const escRe = q.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const re = new RegExp(`(${escRe})`, 'gi');
  let hitIdx = startHitIdx;
  let localCount = 0;
  const parts = String(html).split(/(<[^>]+>|&[a-zA-Z0-9#]+;)/g);
  const out = parts.map((part, idx) => {
    if (idx % 2 === 1) return part;
    return part.replace(re, (m) => {
      const isAct = hitIdx === activeOccurrenceInTopic;
      const cls = isAct ? 'kb-search-hit kb-search-hit-active' : 'kb-search-hit';
      const style = isAct
        ? 'background: #f59e0b; color: #040914; font-weight: 800; padding: 1px 6px; border-radius: 3px; box-shadow: 0 0 0 2px rgba(245, 158, 11, 0.8), 0 0 12px rgba(245, 158, 11, 0.55);'
        : 'background: rgba(0, 180, 216, 0.30); color: var(--text-main); font-weight: 700; padding: 0 4px; border-radius: 2px;';
      const idAttr = isAct ? ' id="kb-active-search-hit"' : '';
      hitIdx++;
      localCount++;
      return `<mark class="${cls}"${idAttr} style="${style}">${m}</mark>`;
    });
  }).join('');
  return { html: out, count: localCount, nextHitIdx: hitIdx };
}

export function renderTopicWithHighlights(topicObj, query, activeOccurrenceInTopic = -1) {
  const rawTitle = escapeHtml(topicObj?.title || '');
  const rawSummary = escapeHtml(topicObj?.summary || '');
  const rawContent = topicObj?.content || '';
  if (!query) {
    return { titleHtml: rawTitle, summaryHtml: rawSummary, contentHtml: rawContent, totalCount: 0 };
  }
  const tRes = highlightKbHtml(rawTitle, query, activeOccurrenceInTopic, 0);
  const sRes = highlightKbHtml(rawSummary, query, activeOccurrenceInTopic, tRes.nextHitIdx);
  const cRes = highlightKbHtml(rawContent, query, activeOccurrenceInTopic, sRes.nextHitIdx);
  return {
    titleHtml: tRes.html,
    summaryHtml: sRes.html,
    contentHtml: cRes.html,
    totalCount: tRes.count + sRes.count + cRes.count
  };
}

export function scrollActiveKbHitIntoView() {
  setTimeout(() => {
    const activeHit = document.getElementById('kb-active-search-hit');
    if (activeHit) {
      // Automatically open any collapsed <details> (such as "Avionics & Technical Reference") that contains the active match!
      let parent = activeHit.parentElement;
      while (parent) {
        if (parent.tagName === 'DETAILS' && !parent.open) {
          parent.open = true;
        }
        parent = parent.parentElement;
      }
      activeHit.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, 60);
}

export async function runKbSearch(rawQuery) {
  await ensureDocsLoaded();
  const inputEl = document.getElementById('kb-search-input');
  const q = String(rawQuery !== undefined ? rawQuery : (inputEl ? inputEl.value : state.kbSearch.query || '')).trim();
  if (!q) {
    clearKbSearch();
    return;
  }

  const matches = [];
  const topics = [];
  for (const [topicKey, t] of Object.entries(DOCS_TOPICS)) {
    const fullRes = renderTopicWithHighlights(t, q, -1);
    const totalInTopic = fullRes.totalCount;
    if (totalInTopic > 0) {
      const firstGlobalIdx = matches.length;
      topics.push({
        topicKey,
        topicTitle: t.title || topicKey,
        icon: t.icon || '📖',
        count: totalInTopic,
        firstGlobalIdx
      });
      for (let i = 0; i < totalInTopic; i++) {
        matches.push({
          topicKey,
          topicTitle: t.title || topicKey,
          icon: t.icon || '📖',
          localIdx: i,
          globalIdx: matches.length
        });
      }
    }
  }

  state.kbSearch = {
    query: q,
    matches,
    topics,
    activeIdx: 0,
    wrapNotice: '',
    showTopicList: false
  };

  if (matches.length > 0) {
    const first = matches[0];
    _switchKbSearchTopic(first.topicKey);
  } else {
    renderContentArea();
    showToast(`No Knowledge Base articles matched "${q}".`, 'warning');
  }
}
window.runKbSearch = runKbSearch;

async function _switchKbSearchTopic(topicKey) {
  if (!topicKey) return;
  if (state.selectedWebDocTopic !== topicKey) {
    const ed = document.getElementById('doc-note-editor');
    const isModified = !ed || !ed.hasAttribute('data-initial-val') || (typeof window.isControlModifiedByUser === 'function' ? window.isControlModifiedByUser(ed) : true);
    const curDocNote = ed ? ed.value : (state.docNoteContent || '');
    const savedDocNote = state.docNoteContent || '';
    if (isModified && curDocNote.trim() !== savedDocNote.trim()) {
      const prevTopic = state.selectedWebDocTopic || 'quick-start';
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in your personal note for "${prevTopic}".\n\nWould you like to save your note before switching topics, or continue without saving?`,
        {
          title: '📝 Unsaved Help Note',
          confirmText: '💾 Save Note & Switch',
          cancelText: 'Discard & Switch',
          danger: false
        }
      );
      if (shouldSave && typeof window.saveDocNote === 'function') {
        const savedOk = await window.saveDocNote();
        if (savedOk === false) return;
      }
    }
    state.selectedWebDocTopic = topicKey;
    state.docNoteContent = '';
    state.docNoteMtimeTopic = topicKey;
    state.docNoteMtime = 0;
    const mySeq = (state._kbNoteFetchSeq = (state._kbNoteFetchSeq || 0) + 1);
    renderContentArea();
    scrollActiveKbHitIntoView();
    ubus.call('wgopilot', 'getNotes', { topic: topicKey }).then(r => {
      if (state._kbNoteFetchSeq !== mySeq || state.selectedWebDocTopic !== topicKey) return;
      state.docNoteContent = r?.note || '';
      recordNoteMtime(topicKey, r?.mtime);
      const edNext = document.getElementById('doc-note-editor');
      if (edNext) {
        edNext.value = state.docNoteContent;
        edNext.setAttribute('data-initial-val', state.docNoteContent);
        window.updateDocNoteCounter?.(edNext);
      }
    }).catch(() => {});
    return;
  }
  renderContentArea();
  scrollActiveKbHitIntoView();
}

export function stepKbSearch(delta = 1) {
  const kb = state.kbSearch;
  if (!kb || !Array.isArray(kb.matches) || kb.matches.length === 0) return;
  const total = kb.matches.length;
  let nextIdx = kb.activeIdx + delta;
  let wrapNotice = '';
  if (nextIdx >= total) {
    nextIdx = 0;
    wrapNotice = `↩ Reached last match (${total} of ${total}) — wrapped around to Match #1 at the top`;
  } else if (nextIdx < 0) {
    nextIdx = total - 1;
    wrapNotice = `↩ Wrapped in reverse from Match #1 to last match (${total} of ${total})`;
  }
  kb.activeIdx = nextIdx;
  kb.wrapNotice = wrapNotice;
  const target = kb.matches[nextIdx];
  _switchKbSearchTopic(target ? target.topicKey : state.selectedWebDocTopic);
}
window.stepKbSearch = stepKbSearch;

export function jumpKbSearchTopic(topicKey) {
  const kb = state.kbSearch;
  if (!kb || !topicKey) return;
  const tEntry = (kb.topics || []).find(t => t.topicKey === topicKey);
  if (tEntry) {
    kb.activeIdx = tEntry.firstGlobalIdx;
    kb.wrapNotice = '';
    _switchKbSearchTopic(topicKey);
  } else {
    window.selectWebDocTopic(topicKey);
  }
}
window.jumpKbSearchTopic = jumpKbSearchTopic;

export function clearKbSearch() {
  state.kbSearch = {
    query: '',
    matches: [],
    topics: [],
    activeIdx: 0,
    wrapNotice: '',
    showTopicList: false
  };
  renderContentArea();
}
window.clearKbSearch = clearKbSearch;

// ---------------------------------------------------------------------------
// Inline Glossary Term Decorator & Centered Glossary Definition Popup Modal
// ---------------------------------------------------------------------------
export function decorateHtmlWithGlossaryTerms(html) {
  if (!html || (typeof window !== 'undefined' && window.isDiscreetModeActive?.())) return html;
  const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
  if (!glossaryList.length) return html;

  const aliasToTerm = new Map();
  for (const t of glossaryList) {
    if (!t || !t.id || !t.term) continue;
    const shortList = Array.isArray(t.shortTerms)
      ? t.shortTerms
      : (typeof t.shortTerms === 'string' && t.shortTerms.trim() ? [t.shortTerms.trim()] : []);
    for (const rawAlias of shortList) {
      const alias = String(rawAlias || '').trim();
      if (!alias) continue;
      const key = alias.toLowerCase();
      if (!aliasToTerm.has(key)) {
        aliasToTerm.set(key, { alias, term: t });
      }
    }
  }
  if (!aliasToTerm.size) return html;

  const sortedAliases = Array.from(aliasToTerm.values())
    .sort((a, b) => b.alias.length - a.alias.length)
    .map(entry => entry.alias.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'));

  const re = new RegExp(`(?<![A-Za-z0-9_-])(${sortedAliases.join('|')})(?![A-Za-z0-9_-])`, 'gi');
  const seenTermIds = new Set();
  const SKIP_TAGS = new Set(['button', 'a', 'script', 'style', 'option', 'select', 'textarea', 'h1', 'h2', 'h3', 'h4', 'summary', 'svg']);
  const skipCounts = Object.create(null);
  const spanStack = [];
  let glossarySpanDepth = 0;

  const parts = String(html).split(/(<[^>]+>|&[a-zA-Z0-9#]+;)/g);
  return parts.map((part, idx) => {
    if (idx % 2 === 1) {
      const tagMatch = /^<\s*(\/?)\s*([a-zA-Z0-9]+)\b([^>]*)>/.exec(part);
      if (tagMatch) {
        const isClose = tagMatch[1] === '/';
        const tag = tagMatch[2].toLowerCase();
        const isSelfClosing = /\/\s*>$/.test(part);
        if (!isSelfClosing) {
          if (SKIP_TAGS.has(tag)) {
            if (!isClose) skipCounts[tag] = (skipCounts[tag] || 0) + 1;
            else skipCounts[tag] = Math.max(0, (skipCounts[tag] || 0) - 1);
          }
          if (tag === 'span') {
            if (!isClose) {
              const isGlossarySpan = /\bglossary-term\b/.test(tagMatch[3] || '');
              spanStack.push(isGlossarySpan);
              if (isGlossarySpan) glossarySpanDepth++;
            } else if (spanStack.length > 0) {
              const wasGlossary = spanStack.pop();
              if (wasGlossary && glossarySpanDepth > 0) glossarySpanDepth--;
            }
          }
        }
      }
      return part;
    }

    if (!part || !part.trim()) return part;
    if (glossarySpanDepth > 0 || Object.values(skipCounts).some(c => c > 0)) {
      return part;
    }

    return part.replace(re, (matchedText) => {
      const entry = aliasToTerm.get(matchedText.toLowerCase());
      if (!entry) return matchedText;
      const t = entry.term;
      if (seenTermIds.has(t.id)) return matchedText;
      seenTermIds.add(t.id);
      return `<span class="glossary-term" role="button" tabindex="0" data-glossary-id="${escapeHtml(t.id)}" title="${escapeHtml(t.term)} — ${escapeHtml(t.definition)} (Click for definition & technical description)" onclick="event.stopPropagation(); window.openGlossaryTermModal('${escapeJsAttr(t.id)}')" onkeydown="if(event.key==='Enter'||event.key===' '){event.preventDefault();event.stopPropagation();window.openGlossaryTermModal('${escapeJsAttr(t.id)}');}">${matchedText}</span>`;
    });
  }).join('');
}
window.decorateHtmlWithGlossaryTerms = decorateHtmlWithGlossaryTerms;

export async function openGlossaryTermModal(termId) {
  if (!termId) return;
  if (!(typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS) && window.GLOSSARY_TERMS.length)) {
    await ensureDocsLoaded().catch(() => {});
  }
  state.glossaryTermModal = { open: true, termId };
  renderContentArea();
}
window.openGlossaryTermModal = openGlossaryTermModal;

export function closeGlossaryTermModal() {
  if (!state.glossaryTermModal) return;
  state.glossaryTermModal = null;
  renderContentArea();
}
window.closeGlossaryTermModal = closeGlossaryTermModal;

export async function jumpToGlossaryTermInKb(termId) {
  await ensureDocsLoaded().catch(() => {});
  state.glossaryTermModal = null;
  state.helpModal = null;
  state.interfaceSearchModal = null;
  state.selectedWebDocTopic = 'glossary';
  state.glossaryFilterCategory = 'all';
  state.glossarySearchQuery = '';
  state.highlightedGlossaryTermId = termId;

  const docCategories = (typeof window !== 'undefined' && Array.isArray(window.DOCS_TOPIC_CATEGORIES)) ? window.DOCS_TOPIC_CATEGORIES : [];
  const glossaryCat = docCategories.find(c => Array.isArray(c?.topics) && c.topics.includes('glossary'));
  if (glossaryCat && state.kbCollapsedCategories) {
    state.kbCollapsedCategories[glossaryCat.id] = false;
  }

  if (state.currentRoute !== 'help') {
    await navigate('help');
  } else {
    renderContentArea();
  }
  setTimeout(() => {
    const el = document.getElementById('glossary-card-' + termId);
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, 80);
}
window.jumpToGlossaryTermInKb = jumpToGlossaryTermInKb;

if (typeof document !== 'undefined') {
  document.addEventListener('keydown', (e) => {
    if (
      e.key === 'Escape' &&
      state.glossaryTermModal?.open &&
      !document.getElementById('cockpit-dialog-backdrop') &&
      !state.i18n?.modalOpen &&
      !document.getElementById('language-modal-backdrop') &&
      !document.querySelector('[id^="wgopilot-"][id$="-modal"]')
    ) {
      e.preventDefault();
      e.stopPropagation();
      closeGlossaryTermModal();
    }
  }, true);
}


// ---------------------------------------------------------------------------
// Custom Destination Alias Helpers (with strict field validation & undo)
// ---------------------------------------------------------------------------
export function getAliasCatalogDatalistsHtml() {
  const dests = (Array.isArray(state.destinations) ? state.destinations : [])
    .slice()
    .sort((a, b) => String(a?.name || a?.code || '').localeCompare(String(b?.name || b?.code || '')));
  const selectedCc = (getActiveEl('alias-cc')?.value || state.aliasDraftCountry || '').trim().toLowerCase();
  const countryOpts = dests.map(d => `<option value="${escapeHtml(String(d.code || '').toUpperCase())}">${escapeHtml(d.name || d.code)} (${(d.cities || []).length} cities)</option>`).join('');
  const cityRows = [];
  dests.forEach(d => {
    const ccLow = String(d.code || '').toLowerCase();
    const ccUp = ccLow.toUpperCase();
    if (selectedCc && selectedCc.length === 2 && ccLow !== selectedCc) return;
    (d.cities || []).slice().sort((a, b) => String(a || '').localeCompare(String(b || ''))).forEach(c => {
      cityRows.push(`<option value="${escapeHtml(c)}">${escapeHtml(c)} (${escapeHtml(d.name || ccUp)} - ${ccUp})</option>`);
    });
  });
  return `
    <datalist id="alias-country-datalist">${countryOpts}</datalist>
    <datalist id="alias-city-datalist">${cityRows.join('')}</datalist>
  `;
}
window.getAliasCatalogDatalistsHtml = getAliasCatalogDatalistsHtml;

export function onAliasCountryInput(ccVal) {
  state.aliasDraftCountry = String(ccVal || '').trim().toUpperCase();
  const cityDl = getActiveEl('alias-city-datalist');
  if (!cityDl) return;
  const dests = (Array.isArray(state.destinations) ? state.destinations : [])
    .slice()
    .sort((a, b) => String(a?.name || a?.code || '').localeCompare(String(b?.name || b?.code || '')));
  const ccLow = state.aliasDraftCountry.toLowerCase();
  const opts = [];
  dests.forEach(d => {
    const dLow = String(d.code || '').toLowerCase();
    const dUp = dLow.toUpperCase();
    if (ccLow && ccLow.length === 2 && dLow !== ccLow) return;
    (d.cities || []).slice().sort((a, b) => String(a || '').localeCompare(String(b || ''))).forEach(c => {
      opts.push(`<option value="${escapeHtml(c)}">${escapeHtml(c)} (${escapeHtml(d.name || dUp)} - ${escapeHtml(dUp)})</option>`);
    });
  });
  cityDl.innerHTML = opts.join('');
}
window.onAliasCountryInput = onAliasCountryInput;

export function onAliasCityInput(cityVal) {
  const cleanCity = String(cityVal || '').trim().toLowerCase().replace(/\s+/g, '-');
  if (!cleanCity) return;
  const ccEl = getActiveEl('alias-cc');
  if (ccEl && ccEl.value.trim()) return;
  const dests = Array.isArray(state.destinations) ? state.destinations : [];
  const matchedCountry = dests.find(d => (d.cities || []).some(c => c.toLowerCase() === cleanCity || c.toLowerCase().replace(/-/g, ' ') === cleanCity.replace(/-/g, ' ')));
  if (matchedCountry && ccEl) {
    ccEl.value = String(matchedCountry.code || '').toUpperCase();
    state.aliasDraftCountry = ccEl.value;
  }
}
window.onAliasCityInput = onAliasCityInput;

export function editCustomAliasUI(alias, city, country) {
  const nameEl = getActiveEl('alias-name');
  const cityEl = getActiveEl('alias-city');
  const ccEl = getActiveEl('alias-cc');
  if (nameEl) nameEl.value = alias || '';
  if (ccEl) {
    ccEl.value = String(country || '').toUpperCase();
    onAliasCountryInput(ccEl.value);
  }
  if (cityEl) {
    cityEl.value = city || '';
    cityEl.focus();
  }
  showToast(`✏️ Loaded alias "${alias}" into editor — update City/Country and click Save Alias.`, 'info');
}
window.editCustomAliasUI = editCustomAliasUI;

const DOMAIN_CATEGORY_CATALOG = {
  streaming: {
    label: '🎬 Streaming',
    color: 'var(--status-amber)',
    bg: 'rgba(245, 158, 11, 0.12)',
    domains: ['netflix.com', 'nflxvideo.net', 'nflximg.net', 'nflxext.com', 'netflixdnstest0.com', 'primevideo.com', 'amazonvideo.com', 'aiv-cdn.net', 'aiv-delivery.net', 'atv-ps.amazon.com', 'disneyplus.com', 'bamgrid.com', 'dssott.com', 'disney-plus.net', 'hulu.com', 'hulustream.com', 'paramountplus.com', 'pplusstatic.com', 'cbsi.com', 'cbsivideo.com', 'cbsaavideo.com', 'max.com', 'hbomax.com', 'warnermediacdn.com', 'hbo.com', 'peacocktv.com', 'peacock.com', 'nbcuni.com', 'youtube.com', 'googlevideo.com', 'twitch.tv', 'spotify.com'],
    keywords: 'streaming video movie tv netflix amazon prime video disney disneyplus hulu paramount paramountplus cbs max hbomax hbo peacock youtube twitch spotify cdn'
  },
  fast_tv: {
    label: '📡 Free TV',
    color: '#38bdf8',
    bg: 'rgba(56, 189, 248, 0.12)',
    domains: ['tubitv.com', 'tubi.io', 'tubi.video', 'adrise.tv', 'pluto.tv', 'plutotv.net', 'rokuchannel.roku.com', 'roku.com', 'ravm.tv', 'plex.tv', 'plex.direct'],
    keywords: 'free tv fast live streaming tubi tubitv pluto plutotv roku rokuchannel plex adrise'
  },
  ai: {
    label: '🤖 AI & Cloud',
    color: 'var(--accent-cyan)',
    bg: 'rgba(0, 180, 216, 0.12)',
    domains: ['gemini.google.com', 'aistudio.google.com', 'generativelanguage.googleapis.com', 'daily-cloudcode-pa.googleapis.com', 'antigravity-unleash.goog', 'antigravity.google', 'notebooklm.google.com', 'googleapis.com', 'accounts.google.com', 'gstatic.com', 'googleusercontent.com', 'dl.google.com', 'openai.com', 'chatgpt.com', 'anthropic.com', 'claude.ai', 'perplexity.ai', 'github.com', 'huggingface.co'],
    keywords: 'ai cloud api llm google gemini aistudio notebooklm antigravity gstatic googleapis openai chatgpt anthropic claude perplexity github'
  },
  banking: {
    label: '🏦 Banking',
    color: 'var(--status-emerald)',
    bg: 'rgba(16, 185, 129, 0.12)',
    domains: ['chase.com', 'jpmorganchase.com', 'bankofamerica.com', 'bofa.com', 'wellsfargo.com', 'wf.com', 'citi.com', 'citibank.com', 'capitalone.com', 'americanexpress.com', 'aexp-static.com', 'usbank.com', 'fidelity.com', 'schwab.com', 'vanguard.com', 'paypal.com', 'venmo.com'],
    keywords: 'banking bank finance money chase jpmorgan jpmorganchase bankofamerica bofa wellsfargo wells fargo citi citibank capitalone amex american express fidelity schwab vanguard paypal venmo'
  },
  gaming: {
    label: '🎮 Gaming',
    color: '#c084fc',
    bg: 'rgba(192, 132, 252, 0.12)',
    domains: ['steampowered.com', 'steamcommunity.com', 'steamcontent.com', 'steamstatic.com', 'playstation.com', 'playstation.net', 'sonyentertainmentnetwork.com', 'xbox.com', 'xboxlive.com', 'live.com', 'nintendo.com', 'epicgames.com', 'riotgames.com', 'battle.net'],
    keywords: 'gaming console steam steampowered playstation psn ps5 ps4 sony xbox xboxlive nintendo epic riot battlenet'
  }
};

export function classifyBypassDomain(domainStr) {
  const d = String(domainStr || '').trim().toLowerCase();
  for (const [catKey, info] of Object.entries(DOMAIN_CATEGORY_CATALOG)) {
    if (info.domains.some(cd => d === cd || d.endsWith('.' + cd))) {
      return { key: catKey, label: info.label, color: info.color, bg: info.bg, searchMeta: `${d} ${info.label.toLowerCase()} ${info.keywords}` };
    }
  }
  return {
    key: 'manual',
    label: '✏️ Manually Added',
    color: 'var(--text-main)',
    bg: 'rgba(255, 255, 255, 0.07)',
    searchMeta: `${d} manual custom user added ip cidr`
  };
}
window.classifyBypassDomain = classifyBypassDomain;

export function toggleDomainCategoryFilter(catKey) {
  if (!Array.isArray(state.domainCategoryFilters)) state.domainCategoryFilters = [];
  if (catKey === 'all') {
    state.domainCategoryFilters = [];
  } else {
    const idx = state.domainCategoryFilters.indexOf(catKey);
    if (idx >= 0) {
      state.domainCategoryFilters.splice(idx, 1);
    } else {
      state.domainCategoryFilters.push(catKey);
    }
  }
  renderContentArea();
}
window.toggleDomainCategoryFilter = toggleDomainCategoryFilter;

// G-15: Quick 1-Click Custom Alias Creator directly from Select Destination (#/servers)
window.quickCreateCityAliasUI = async function(cityRaw, countryCodeRaw, countryNameRaw) {
  const rawParts = String(cityRaw || '').trim().split(':');
  const city = (rawParts[0] || '').trim();
  const ccFromCity = (rawParts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
  const cc = (ccFromCity || String(countryCodeRaw || '').trim().toUpperCase() || String(state.status?.country || 'US').toUpperCase()).slice(0, 2);
  const matchedDest = (Array.isArray(state.destinations) ? state.destinations : []).find(d => String(d.code || '').toUpperCase() === cc);
  const rawCountryName = String(countryNameRaw || '').trim();
  const countryName = (rawCountryName && rawCountryName !== 'Destination') ? rawCountryName : (matchedDest?.name || cc);
  if (!city || !cc) return;
  const niceCity = city.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
  const suggestedAlias = city.toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 12) || 'mygate';
  const rawAlias = await showCockpitPrompt(
    `Create a friendly shortcut alias for ${niceCity}, ${countryName} (${cc}).\n\nOnce saved, you can type this alias into the Search bar, select it from the Custom Alias dropdown, or run "wgopilot fly <alias>" in SSH:`,
    suggestedAlias,
    {
      title: `🏷️ Create Custom Alias for ${niceCity} (${cc})`,
      placeholder: 'e.g. streaming, work, gaming, home (2–24 chars)',
      okText: '💾 Save Alias'
    }
  );
  if (rawAlias === null) return;
  const cleanAlias = String(rawAlias || '').trim().toLowerCase();
  if (!cleanAlias) return;
  const vAlias = validateFieldValue('alias_name', cleanAlias, { required: true, label: 'Alias Name' });
  if (!vAlias.ok) {
    showToast(vAlias.error, 'error');
    return;
  }
  const citySlug = city.toLowerCase().replace(/\s+/g, '_');
  const countryCode = cc.toLowerCase();
  try {
    const res = await callRpc('setAlias', { alias: vAlias.value, city: citySlug, country: countryCode });
    if (res && res.status === 'ok') {
      state.userAliases = Object.assign({}, state.userAliases || {}, { [vAlias.value]: `${citySlug}:${countryCode}` });
      ubus.call('wgopilot', 'getDestinations').then(dRes => {
        if (dRes && dRes.status === 'ok') {
          state.aliasList = dRes.aliases || state.aliasList || [];
          renderContentArea();
        }
      }).catch(() => {});
      showToast(`✓ Alias "${vAlias.value}" → ${niceCity} (${cc}) saved!`, 'success');
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to save custom alias.', 'error');
    }
  } catch (e) {
    showToast('Error saving custom alias: ' + e.message, 'error');
  }
};

// G-13: Multi-Select Filter Chips for Config Files (#/configs)
window.toggleConfigFilterChip = function(chipKey) {
  if (!Array.isArray(state.configsFilterChips)) state.configsFilterChips = [];
  const idx = state.configsFilterChips.indexOf(chipKey);
  if (idx >= 0) {
    state.configsFilterChips.splice(idx, 1);
  } else {
    state.configsFilterChips.push(chipKey);
    const curTab = state.configsTab || 'wireguard';
    const hasWgChip = state.configsFilterChips.some(k => k === 'wg' || k === 'standby');
    const hasOvChip = state.configsFilterChips.some(k => k === 'ovpn' || k === 'active');
    if (hasWgChip && hasOvChip) state.configsTab = 'all';
    else if ((chipKey === 'ovpn' || chipKey === 'active') && curTab === 'wireguard') state.configsTab = 'openvpn';
    else if ((chipKey === 'wg' || chipKey === 'standby') && curTab === 'openvpn') state.configsTab = 'wireguard';
  }
  renderContentArea();
};
window.clearConfigFilters = function() {
  state.configsFilterChips = [];
  state.configsSearchQuery = '';
  const wgCount = Array.isArray(state.configs) ? state.configs.length : 0;
  const ovCount = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles.length : 0;
  if (state.configsTab === 'openvpn' && ovCount === 0 && wgCount > 0) {
    state.configsTab = 'wireguard';
  } else if (state.configsTab === 'wireguard' && wgCount === 0 && ovCount > 0) {
    state.configsTab = 'openvpn';
  }
  renderContentArea();
};

// G-14: Multi-Select Policy Filter Chips for LAN Devices (#/split-tunnel)
window.toggleDeviceFilterChip = function(chipKey) {
  if (!Array.isArray(state.deviceFilterChips)) state.deviceFilterChips = [];
  const idx = state.deviceFilterChips.indexOf(chipKey);
  if (idx >= 0) state.deviceFilterChips.splice(idx, 1);
  else state.deviceFilterChips.push(chipKey);
  renderContentArea();
};
window.clearDeviceFilters = function() {
  state.deviceFilterChips = [];
  state.deviceSearchQuery = '';
  renderContentArea();
};

// G-19: Multi-Select Log Category Filter Chips for Diagnostics Flight Recorder (#/diagnostics)
window.toggleDiagLogFilterChip = function(chipKey) {
  if (!Array.isArray(state.diagLogFilterChips)) state.diagLogFilterChips = [];
  const idx = state.diagLogFilterChips.indexOf(chipKey);
  if (idx >= 0) state.diagLogFilterChips.splice(idx, 1);
  else state.diagLogFilterChips.push(chipKey);
  renderContentArea();
};
window.clearDiagLogFilters = function() {
  state.diagLogFilterChips = [];
  state.diagLogSearchQuery = '';
  renderContentArea();
};

export async function editDomainBypassUI(oldDomain) {
  if (!oldDomain) return;
  const nextVal = await showCockpitPrompt(
    `Edit domain or IPv4/CIDR bypass rule "${oldDomain}":`,
    oldDomain,
    { title: '✏️ Edit Domain / IP Bypass Rule', placeholder: 'e.g. netflix.com or 1.2.3.4/32', okText: '💾 Save Rule' }
  );
  if (nextVal === null) return;
  const clean = nextVal.trim().toLowerCase();
  if (!clean || clean === oldDomain.toLowerCase()) return;
  const vDom = validateFieldValue('domain', clean, { required: true, label: 'Domain Bypass' });
  const vCidr = !vDom.ok ? validateFieldValue('ipv4_or_cidr', clean, { required: true, label: 'Domain / IP Bypass' }) : vDom;
  if (!vDom.ok && !vCidr.ok) {
    showToast('⚠️ ' + vDom.error, 'error');
    return;
  }
  const finalDom = vDom.ok ? vDom.value : vCidr.value;
  try {
    const rmRes = await ubus.call('wgopilot', 'removeDomainBypass', { domain: oldDomain });
    if (rmRes && rmRes.status === 'busy') return;
    const res = await ubus.call('wgopilot', 'addDomainBypass', { domain: finalDom });
    if (res && res.status === 'ok') {
      showToast(`✓ Updated bypass rule "${oldDomain}" → "${finalDom}"!`, 'success');
      await fetchRouteData('split-tunnel');
      renderContentArea();
    } else if (res?.status !== 'busy') {
      await ubus.call('wgopilot', 'addDomainBypass', { domain: oldDomain });
      showToast(res?.message || 'Failed to update domain rule.', 'error');
    }
  } catch (e) {
    showToast('Failed to edit domain rule: ' + e.message, 'error');
  }
}
window.editDomainBypassUI = editDomainBypassUI;

export function resetDomainFilters() {
  state.domainCategoryFilters = [];
  if (typeof window.setDomainFilter === 'function') {
    window.setDomainFilter('');
  } else {
    state.domainFilterQuery = '';
    if (typeof window.renderContentArea === 'function') window.renderContentArea();
  }
}
window.resetDomainFilters = resetDomainFilters;

export function dismissSpeedtestFallbackNotice() {
  if (state.speedtest) state.speedtest.fallbackNotice = null;
  if (typeof window.renderContentArea === 'function') window.renderContentArea();
}
window.dismissSpeedtestFallbackNotice = dismissSpeedtestFallbackNotice;

window.testSavedBypassDomain = function(domain) {
  if (!domain) return;
  const inp = getActiveEl('new-domain-input');
  if (inp) inp.value = domain;
  state.domainTest = { running: false, query: domain, result: null };
  if (typeof window.testDomainBypass === 'function') {
    window.testDomainBypass();
  }
  setTimeout(() => getActiveEl('new-domain-input')?.scrollIntoView({ behavior: 'smooth', block: 'center' }), 80);
};

export function renderDomainBypassListSection(domains) {
  const list = Array.isArray(domains) ? domains : [];
  if (list.length === 0) {
    return `
      <div style="color: var(--text-dim); padding: 18px 0; text-align: center;">
        <div style="margin-bottom: 10px;">No custom domain bypass rules currently active.</div>
        <button id="btn-empty-open-presets" class="hud-toggle-btn" onclick="if (window.openCardPopup && document.getElementById('card-popup-backdrop')) { window.openCardPopup('split-presets'); } else { window.setCardOpen('split-presets', true, true); setTimeout(() => document.getElementById('split-presets')?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 50); }" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px; margin: 0 auto;">
          🌳 Open 1-Click App &amp; Domain Presets
        </button>
      </div>
    `;
  }
  const activeCats = Array.isArray(state.domainCategoryFilters) ? state.domainCategoryFilters : [];
  const searchQ = String(state.domainFilterQuery || '').trim().toLowerCase();
  const enriched = list.map(d => ({ domain: d, meta: classifyBypassDomain(d) }));
  const counts = { streaming: 0, fast_tv: 0, ai: 0, banking: 0, gaming: 0, manual: 0 };
  enriched.forEach(item => { counts[item.meta.key] = (counts[item.meta.key] || 0) + 1; });

  const visible = enriched.filter(item => {
    if (activeCats.length > 0 && !activeCats.includes(item.meta.key)) return false;
    if (searchQ && !item.meta.searchMeta.includes(searchQ)) return false;
    return true;
  });

  const chipBtn = (key, label, count) => {
    const isAll = key === 'all';
    const selected = isAll ? activeCats.length === 0 : activeCats.includes(key);
    return `
      <button type="button" class="hud-toggle-btn" onclick="window.toggleDomainCategoryFilter('${escapeJsAttr(key)}')"
        style="padding: 5px 11px; font-size: 11.5px; font-weight: ${selected ? '800' : '600'}; border-radius: 999px; background: ${selected ? 'rgba(0, 180, 216, 0.18)' : 'var(--bg-surface-recessed)'}; color: ${selected ? 'var(--accent-cyan)' : 'var(--text-muted)'}; border-color: ${selected ? 'var(--accent-cyan)' : 'var(--border-subtle)'};"
        title="${isAll ? 'Show all bypass domains' : 'Toggle category filter (you can select multiple categories)'}">
        ${selected && !isAll ? '✓ ' : ''}${label} (${count})
      </button>
    `;
  };

  return `
    <div style="margin-bottom: 12px; display: flex; flex-direction: column; gap: 10px;">
      <div class="u-flex-wrap-gap6">
        <span style="font-size: 11px; font-weight: 700; text-transform: uppercase; color: var(--text-dim); margin-right: 4px;">Filter by Category:</span>
        ${chipBtn('all', 'All', list.length)}
        ${chipBtn('streaming', '🎬 Streaming', counts.streaming)}
        ${chipBtn('fast_tv', '📡 Free TV', counts.fast_tv)}
        ${chipBtn('ai', '🤖 AI & Cloud', counts.ai)}
        ${chipBtn('banking', '🏦 Banking', counts.banking)}
        ${chipBtn('gaming', '🎮 Gaming', counts.gaming)}
        ${chipBtn('manual', '✏️ Manually Added', counts.manual)}
      </div>
      <div class="u-flex-center">
        <input type="text" id="domain-filter-input" value="${escapeHtml(state.domainFilterQuery || '')}" placeholder="🔍 Search ${list.length} domains or app/service name (e.g. google, netflix, openai, chase)..." class="cockpit-input" style="flex: 1; font-size: 12.5px; padding: 7px 12px; font-family: var(--font-mono);">
        ${(state.domainFilterQuery || activeCats.length > 0) ? `<button type="button" class="hud-toggle-btn" onclick="window.resetDomainFilters()" style="padding: 6px 10px; font-size: 11.5px; color: var(--status-coral);">✕ Reset</button>` : ''}
      </div>
    </div>
    <div class="u-flex-col-gap8">
      ${visible.length === 0 ? `<div style="color: var(--text-dim); padding: 12px 0; text-align: center;">No domain rules match the current category filter or search query.</div>` : visible.map(({ domain: d, meta }) => `
        <div class="card" style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding: 10px 16px; background: var(--bg-surface-recessed); border-color: rgba(255, 255, 255, 0.06);">
          <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap; min-width: 0;">
            <span style="color: var(--accent-cyan); font-family: var(--font-mono); font-size: 13px; font-weight: 700;">${escapeHtml(d)}</span>
            <span style="font-size: 10.5px; font-weight: 700; padding: 2px 8px; border-radius: 999px; color: ${meta.color}; background: ${meta.bg}; border: 1px solid rgba(255,255,255,0.08);">${meta.label}</span>
          </div>
          <div style="display: flex; gap: 6px; align-items: center; flex-wrap: wrap;">
            <button type="button" class="hud-toggle-btn btn-test-saved-domain" onclick="window.testSavedBypassDomain('${escapeJsAttr(d)}')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 4px 10px;" title="Compare VPN vs. Direct WAN response for ${escapeHtml(d)}">
              🔍 Test
            </button>
            <button type="button" class="hud-toggle-btn" onclick="window.editDomainBypassUI('${escapeJsAttr(d)}')" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 4px 10px;" title="Edit this domain or IP bypass rule">
              ✏️ Edit
            </button>
            <button class="hud-toggle-btn btn-remove-domain" data-domain="${escapeHtml(d)}" style="color: var(--status-coral); font-weight: 700; font-size: 12px; padding: 5px 12px; border-color: rgba(239, 68, 68, 0.3);">
              🗑️ Remove
            </button>
          </div>
        </div>
      `).join('')}
    </div>
  `;
}
window.renderDomainBypassListSection = renderDomainBypassListSection;

export async function addCustomAliasUI() {
  const nameEl = getActiveEl('alias-name');
  const cityEl = getActiveEl('alias-city');
  const ccEl = getActiveEl('alias-cc');
  const rawName = nameEl?.value.trim() || '';
  const rawCity = cityEl?.value.trim() || '';
  const rawCc = ccEl?.value.trim() || '';

  const vName = validateFieldValue('alias_name', rawName, { required: true, label: 'Custom Alias Name' });
  if (!vName.ok) { markInputInvalid(nameEl, vName.error); return false; }

  const vCity = validateFieldValue('city_name', rawCity, { required: true, label: 'Destination City' });
  if (!vCity.ok) { markInputInvalid(cityEl, vCity.error); return false; }

  const vCc = validateFieldValue('country_code', rawCc, { required: true, label: 'Country Code' });
  if (!vCc.ok) { markInputInvalid(ccEl, vCc.error); return false; }

  if (Array.isArray(state.destinations) && state.destinations.length > 0) {
    const ccLow = vCc.value.toLowerCase();
    const countryObj = state.destinations.find(d => String(d.code || '').toLowerCase() === ccLow);
    if (!countryObj) {
      const sampleCodes = state.destinations.slice(0, 8).map(d => String(d.code || '').toUpperCase()).join(', ');
      markInputInvalid(ccEl, `Country code "${vCc.value.toUpperCase()}" is not in the active VPN provider's server catalog (e.g. ${sampleCodes}). Pick a valid Country from the dropdown list.`);
      return false;
    }
    const cityNorm = vCity.value.toLowerCase().replace(/\s+/g, '-');
    const matchedCity = (countryObj.cities || []).find(c => c.toLowerCase() === cityNorm || c.toLowerCase().replace(/-/g, ' ') === vCity.value.toLowerCase().replace(/-/g, ' '));
    if (!matchedCity) {
      const sampleCities = (countryObj.cities || []).slice(0, 6).join(', ');
      markInputInvalid(cityEl, `City "${rawCity}" was not found in ${countryObj.name || vCc.value.toUpperCase()} for the active provider. Available cities include: ${sampleCities || 'none'}.`);
      return false;
    }
    vCity.value = matchedCity.toLowerCase();
  }

  const prevEntry = (state.aliasList || []).find(a => String(a.alias || '').toLowerCase() === vName.value);
  showFlightProgressModal('Saving Custom Alias...', `Mapping "${vName.value}" → ${vCity.value} (${vCc.value}) — please wait...`, 80);
  try {
    const res = await ubus.call('wgopilot', 'setAlias', {
      alias: vName.value,
      city: vCity.value,
      country: vCc.value.toLowerCase()
    });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active) {
        if (prevEntry) {
          recordPopupUndo(`Restore alias ${vName.value}`, () =>
            ubus.call('wgopilot', 'setAlias', { alias: prevEntry.alias, city: prevEntry.city, country: prevEntry.country })
          );
        } else {
          recordPopupUndo(`Remove alias ${vName.value}`, () =>
            ubus.call('wgopilot', 'removeAlias', { alias: vName.value })
          );
        }
      }
      if (nameEl) nameEl.value = '';
      if (cityEl) cityEl.value = '';
      if (ccEl) ccEl.value = '';
      showToast(res.message || `Saved custom alias "${vName.value}" → ${vCity.value} (${vCc.value})!`, 'success');
      const aRes = await ubus.call('wgopilot', 'getAliases').catch(() => null);
      if (aRes) state.aliasList = aRes.aliases || [];
      const dRes = await ubus.call('wgopilot', 'getDestinations').catch(() => null);
      if (dRes && dRes.user_aliases) state.userAliases = dRes.user_aliases;
      if (dRes && dRes.aliases) state.aliases = dRes.aliases;
      renderContentArea();
      return true;
    } else {
      if (res?.status !== 'busy') {
        markInputInvalid(nameEl, res?.message || 'Could not save alias.');
      }
      return false;
    }
  } catch (e) {
    showToast(`Could not save alias: ${e.message}`, 'error');
    return false;
  } finally {
    hideFlightProgressModal();
  }
}
window.addCustomAliasUI = addCustomAliasUI;

export async function removeCustomAliasUI(alias) {
  if (!alias || state._removingAlias) return;
  const ok = await showCockpitConfirm(
    `Delete custom destination alias "${alias}" from your router? You will still be able to fly to cities directly or by 3-letter airport code.`,
    { title: '🏷️ Remove Custom Alias', confirmText: 'Delete Alias', danger: true }
  );
  if (!ok) return;
  state._removingAlias = true;
  const prevEntry = (state.aliasList || []).find(a => String(a.alias || '').toLowerCase() === String(alias).toLowerCase());
  showFlightProgressModal('Removing Custom Alias...', `Removing "${alias}" from router alias table — please wait...`, 80);
  try {
    const res = await ubus.call('wgopilot', 'removeAlias', { alias });
    if (res && res.status === 'ok') {
      if (state.cardPopup?.active && prevEntry) {
        recordPopupUndo(`Restore alias ${prevEntry.alias}`, () =>
          ubus.call('wgopilot', 'setAlias', { alias: prevEntry.alias, city: prevEntry.city, country: prevEntry.country })
        );
      }
      showToast(res.message || `Removed custom alias "${alias}".`, 'info');
      const aRes = await ubus.call('wgopilot', 'getAliases').catch(() => null);
      if (aRes) state.aliasList = aRes.aliases || [];
      const dRes = await ubus.call('wgopilot', 'getDestinations').catch(() => null);
      if (dRes && dRes.user_aliases) state.userAliases = dRes.user_aliases;
      if (dRes && dRes.aliases) state.aliases = dRes.aliases;
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not remove alias.', 'error');
    }
  } catch (e) {
    showToast(`Could not remove alias: ${e.message}`, 'error');
  } finally {
    state._removingAlias = false;
    hideFlightProgressModal();
  }
}
window.removeCustomAliasUI = removeCustomAliasUI;

// ---------------------------------------------------------------------------
// In-Place Card Popup Modal Engine (Transactional OK = Validate & Save, Cancel = Rollback)
// ---------------------------------------------------------------------------
export async function ensureCardPopupData(cardId) {
  const meta = CARD_POPUP_META[cardId];
  if (!meta) return;
  const r = meta.route;
  const fetchRoute = window.fetchRouteData;
  try {
    // Fast-path single/dual-RPC hydration for lightweight popup cards
    if (cardId === 'software-updates') {
      const uRes = await ubus.call('wgopilot', 'getUpdateStatus').catch(() => null);
      if (uRes && typeof uRes === 'object') {
        normalizeUpdateInfo(uRes);
        updateVersionBadgesUI();
      }
      return;
    }
    if (cardId === 'diag-usage') {
      const uRes = await ubus.call('wgopilot', 'getUsage').catch(() => null);
      if (uRes && uRes.status === 'ok') state.usage = uRes;
      return;
    }
    if (cardId === 'settings-workload') {
      const [sRes, wRes] = await Promise.all([
        (!state.settings || state.settings.status !== 'ok') ? ubus.call('wgopilot', 'getSettings').catch(() => null) : Promise.resolve(null),
        callRpc('getWorkloadAudit', { profile: state.workloadOptimizer?.selectedProfile || 'streaming' }).catch(() => null)
      ]);
      if (sRes) state.settings = sRes;
      if (wRes && wRes.status === 'ok' && state.workloadOptimizer) state.workloadOptimizer.data = wRes;
      return;
    }
    if (cardId === 'settings-core' || cardId === 'settings-mtu' || cardId === 'settings-dns-race') {
      if (!state.settings || state.settings.status !== 'ok') {
        const sRes = await ubus.call('wgopilot', 'getSettings').catch(() => null);
        if (sRes) state.settings = sRes;
      }
      return;
    }
    if (cardId === 'settings-report-cleanup') {
      const [sRes, dbgRes] = await Promise.all([
        ubus.call('wgopilot', 'getSettings').catch(() => null),
        callRpc('getDebugStatus').catch(() => null)
      ]);
      if (sRes) state.settings = sRes;
      if (dbgRes && dbgRes.status === 'ok') state.debugRecorder.data = dbgRes;
      return;
    }
    if (cardId === 'leak-audit') {
      if (!state.leakTest.result && !state.leakTest.running) runLeakTest();
      return;
    }
    if (r === 'diagnostics') {
      const [dbgRes, uciRes] = await Promise.all([
        callRpc('getDebugStatus').catch(() => null),
        !state.uciChecklist ? callRpc('getUciChecklist').catch(() => null) : Promise.resolve(null)
      ]);
      if (dbgRes && dbgRes.status === 'ok') state.debugRecorder.data = dbgRes;
      if (uciRes) state.uciChecklist = uciRes;
      return;
    }

    // Standard routes: delegate to shared window.fetchRouteData(route, { silent: true })
    if (r === 'settings') {
      await Promise.all([
        fetchRoute?.('settings', { silent: true }),
        ubus.call('wgopilot', 'getUpdateStatus').catch(() => null).then(uRes => {
          if (uRes && typeof uRes === 'object') {
            normalizeUpdateInfo(uRes);
            updateVersionBadgesUI();
          }
        }),
        (cardId === 'settings-workload' && !state.workloadOptimizer.data)
          ? callRpc('getWorkloadAudit', { profile: state.workloadOptimizer.selectedProfile || 'streaming' }).catch(() => null).then(wRes => {
              if (wRes && wRes.status === 'ok') state.workloadOptimizer.data = wRes;
            })
          : Promise.resolve(),
        (!state.destinations || state.destinations.length === 0)
          ? ubus.call('wgopilot', 'getDestinations').catch(() => null).then(destRes => {
              if (destRes && Array.isArray(destRes.destinations)) state.destinations = destRes.destinations;
            })
          : Promise.resolve()
      ]);
    } else if (r === 'servers' || cardId === 'servers-gate') {
      const targetProv = String((state.currentRoute === 'setup' ? state.wizard?.provider : (state.settings?.provider || state.status?.provider)) || '').trim().toLowerCase();
      const needsDestRefetch = !state.destinations?.length || (targetProv && String(state.destinationsProvider || '').toLowerCase() !== targetProv);
      await Promise.all([
        needsDestRefetch ? fetchRoute?.('servers', { silent: true }) : Promise.resolve(),
        ubus.call('wgopilot', 'getAliases').catch(() => null).then(alRes => {
          if (alRes) state.aliasList = alRes.aliases || [];
        })
      ]);
    } else if (r === 'notifications') {
      await fetchRoute?.('notifications', { silent: true, force: true });
    } else if (['server-mode', 'split-tunnel', 'maintenance', 'configs', 'backup'].includes(r)) {
      await fetchRoute?.(r, { silent: true });
    }
  } catch (e) {}
}

export function isCardPopupDataReady(cardId) {
  const meta = CARD_POPUP_META[cardId];
  if (!meta) return false;
  const r = meta.route;
  if (r === 'settings') return Boolean(state.settings && state.settings.status === 'ok');
  if (r === 'server-mode') return Boolean(state.server && state.server.status === 'ok');
  if (r === 'split-tunnel') return Boolean(state.splitTunnel && state.splitTunnel.loaded);
  if (r === 'maintenance') return Boolean(state.maintenance && state.maintenance.loaded);
  if (r === 'notifications') return Boolean(state.notifications && state.notifications.loaded);
  if (r === 'diagnostics') {
    if (cardId === 'diag-usage') return Boolean(state.usage && state.usage.today);
    if (cardId === 'settings-workload') return Boolean(state.workloadOptimizer?.data);
    if (cardId === 'settings-mtu' || cardId === 'settings-dns-race') return Boolean(state.settings && state.settings.status === 'ok');
    return Boolean(state.debugRecorder && state.debugRecorder.data);
  }
  if (r === 'servers' || cardId === 'servers-gate') {
    const targetProv = String((state.currentRoute === 'setup' ? state.wizard?.provider : (state.settings?.provider || state.status?.provider)) || '').trim().toLowerCase();
    const provMatches = !targetProv || !state.destinationsProvider || String(state.destinationsProvider).toLowerCase() === targetProv;
    return Boolean(state.destinationsLoaded && provMatches && Array.isArray(state.destinations) && state.destinations.length > 0);
  }
  if (r === 'configs') return Array.isArray(state.configs);
  if (cardId === 'speedtest-main' || cardId === 'speedtest-bottleneck' || cardId === 'leak-audit') return true;
  if (cardId === 'backup-main') return Array.isArray(state.backups);
  return false;
}
window.isCardPopupDataReady = isCardPopupDataReady;

export async function openCardPopup(cardId, focusSelector = '', returnToHelpTopic = '', returnToSpotlight = null) {
  if (!cardId) return;
  if (state.helpModal) {
    state.helpModal = null;
    document.getElementById('help-modal-backdrop')?.remove();
  }
  if (cardId === 'qs-provider-wizard') {
    window.navigate('setup');
    return;
  }
  if (cardId === 'settings-core' && focusSelector) {
    if (focusSelector.includes('#set-SITE_LABEL')) {
      cardId = 'settings-card-appearance';
    }
    const netSelectors = ['#set-MTU_FIX', '#set-MTU', '#set-DNS_MODE', '#set-DNS_PROFILE', '#set-WAN_GW', '#sel-wan-uplink', '#set-IPV6_MODE', '#set-KEEPALIVE', '#set-LED_DEVICE', '#set-INTERFACE'];
    if (netSelectors.some(sel => focusSelector.includes(sel))) {
      cardId = 'settings-card-network';
    }
    const shieldSelectors = ['#set-DNS_SHIELD_MODE', '#set-MAX_RAM_PCT'];
    if (shieldSelectors.some(sel => focusSelector.includes(sel))) {
      cardId = 'settings-card-shield';
    }
    const apSelectors = ['#set-LOAD_THRESHOLD', '#set-TOD_ROTATION_SCHEDULE'];
    if (apSelectors.some(sel => focusSelector.includes(sel))) {
      cardId = 'maint-autopilot';
    }
    if (focusSelector === '#set-DNS_PROFILE') {
      focusSelector = '#set-DNS_MODE';
    }
  }
  if (!CARD_POPUP_META[cardId]) return;
  const meta = CARD_POPUP_META[cardId];
  closeAllRelatedMenus();
  const returnToQuickSetupId = (state.quickSetupModal?.active && !state.quickSetupModal?.busy)
    ? (state.quickSetupModal.id || '')
    : (state.cardPopup?.returnToQuickSetupId || '');
  if (state.quickSetupModal?.active && returnToQuickSetupId) {
    state.quickSetupModal.active = false;
  }
  const alreadyReady = isCardPopupDataReady(cardId);
  const resolvedSpotlight = returnToSpotlight || state.cardPopup?.returnToSpotlight || null;
  const mySeq = (state._cardPopupSeq = (state._cardPopupSeq || 0) + 1);
  state.cardPopup = {
    active: true,
    seq: mySeq,
    cardId,
    focusSelector: focusSelector || '',
    returnToHelpTopic: returnToHelpTopic || state.cardPopup?.returnToHelpTopic || '',
    returnToQuickSetupId,
    returnToSpotlight: resolvedSpotlight,
    renderingPopup: false,
    loading: !alreadyReady,
    committing: false,
    cancelling: false,
    undoStack: []
  };
  renderContentArea();
  const applyFocusIfAny = () => {
    if (focusSelector) {
      setTimeout(() => {
        if (!state.cardPopup?.active || state.cardPopup.seq !== mySeq) return;
        const popupRoot = document.querySelector('#card-popup-backdrop .card-popup-body') || document;
        const focusEl = safeQuery(popupRoot, focusSelector) || safeQuery(document, focusSelector);
        if (focusEl) {
          const rowEl = focusEl.closest('.setting-row, .card-row, .form-group');
          spotlightSearchedElement(rowEl || focusEl, focusEl, true);
        }
      }, 90);
    }
  };
  showFlightProgressModal(
    `Opening ${meta.title || 'Card'}...`,
    'Loading live router configuration & telemetry — please wait...',
    0,
    { isPopupLoad: true }
  );
  if (alreadyReady) {
    applyFocusIfAny();
  }
  try {
    await ensureCardPopupData(cardId);
  } finally {
    if (state.cardPopup?.active && state.cardPopup.cardId === cardId && state.cardPopup.seq === mySeq) {
      state.cardPopup.loading = false;
      renderContentArea();
      if (typeof requestAnimationFrame === 'function') {
        requestAnimationFrame(() => notifyPopupRenderComplete());
      } else {
        notifyPopupRenderComplete();
      }
      applyFocusIfAny();
    } else if (state._cardPopupSeq === mySeq) {
      notifyPopupRenderComplete();
    }
  }
}
window.openCardPopup = openCardPopup;

const BATCH_SAVE_CARD_IDS = [
  'settings-core',
  'settings-card-network',
  'settings-card-shield',
  'settings-card-stealth',
  'settings-advanced',
  'settings-card-appearance',
  'settings-report-cleanup',
  'software-updates',
  'maint-autopilot',
  'maint-cron'
];

const STAGED_SETTING_LABELS = {
  PROVIDER: 'Active VPN Provider',
  SERVER_GROUP: 'Server Specialty Group',
  GATE_SELECT: 'Gate Select Mode',
  TUNNEL_PROTOCOL: 'Outbound Tunnel Protocol',
  KILL_SWITCH: 'Cabin Seal (Kill Switch)',
  AUTO_CONNECT: 'Auto-Connect on Boot',
  CLOCK_SYNC_MODE: 'Clock Drift Sync',
  DNS: 'Encrypted Tunnel DNS',
  MTU: 'Tunnel MTU',
  KEEPALIVE: 'Persistent Keepalive',
  IPV6_MODE: 'IPv6 Leak Protection',
  INTERFACE: 'Tunnel Network Interface',
  WAN_GW: 'Upstream WAN Gateway',
  WAN_UPLINK: 'WAN Uplink Interface',
  LED_DEVICE: 'Hardware Status LED',
  LED_MODE: 'Hardware LED Mode',
  WG_ENDPOINT_PORT: 'Remote Endpoint UDP Port',
  WG_LISTEN_PORT: 'Local Tunnel Listen Port',
  WG_FWMARK: 'Tunnel Firewall Mark',
  ALLOWED_IPS_OVERRIDE: 'Peer AllowedIPs Override',
  WG_METRIC: 'Tunnel Route Metric',
  WG_PRESHARED_KEY: 'Post-Quantum PresharedKey',
  TTL_SPOOF: 'Outbound TTL Spoofing',
  HANDSHAKE_TIMEOUT: 'Handshake Stale Timeout',
  STREAM_GUARD_KBPS: 'Stream Guard Threshold',
  FLOW_OFFLOADING: 'Firewall Flow Offloading',
  HOOK_POST_UP: 'PostUp Lifecycle Hook',
  HOOK_POST_DOWN: 'PostDown Lifecycle Hook',
  HOOK_PORT_CHANGE: 'Port-Forward Change Hook',
  ROTATE_SCHEDULE: 'Privacy IP Rotation Schedule',
  KEY_ROTATE_SCHEDULE: 'Tunnel Key Rotation Schedule',
  ROUTE_ALLOWED_IPS: 'Auto-Route AllowedIPs',
  WG_NOHOSTROUTE: 'Suppress Endpoint Host Route',
  DNS_HIJACK: 'Force Router VPN DNS (Port 53)',
  BLOCK_DOT_DOH: 'Encrypted DNS & DoH Shield',
  BLOCK_QUIC: 'Block Outbound QUIC / HTTP/3',
  MTU_FIX: 'TCP MSS Clamping (mtu_fix)',
  DOH_BOOTSTRAP: 'Encrypted DoH Bootstrap',
  ENDPOINT_WATCHDOG: 'Endpoint DNS Re-Resolution',
  PACKET_STEERING: 'Multi-Core Packet Steering',
  SYSLOG_MIRROR: 'RFC Syslog Mirroring',
  STEALTH_MODE: 'Stealth & Anti-DPI Preset',
  DISCREET_MODE: 'Discreet Mode',
  COVER_AUDIT_LOG: 'Cover Mode Activity Log',
  DEVICE_BEDTIME_SCHEDULE: 'Bedtime Pause Schedule',
  DEVICE_BEDTIME_IPS: 'Bedtime Pause Device IPs',
  EXTERNAL_TRANSPORT_IFACE: 'External Transport Interface',
  SITE_LABEL: 'Router Site Label',
  TIME_FORMAT: 'Time Display Format',
  IDLE_LOCK_MINUTES: 'Session Idle Auto-Lock',
  MAX_RAM_PCT: 'Max Router RAM Ceiling',
  LOAD_THRESHOLD: 'Max Server Load Threshold',
  MAX_LOSS_PCT: 'Max Packet Loss Threshold',
  MAX_RTT_MS: 'Max Ping RTT Threshold',
  TOD_ROTATION_SCHEDULE: 'Time-of-Day Flight Schedule',
  'autopilot.sh': 'Autopilot Self-Healing Schedule',
  'build_cache.sh': 'Server Cache Builder Schedule',
  'sync_airports.sh': 'Airport City DB Sync Schedule',
  'usage_tracker.sh': 'RAM Bandwidth Accounting Schedule',
  'periodic-capsule-sync': 'Encrypted Capsule Auto-Sync Schedule',
  REPORT_CLEANUP_DAYS: 'Diagnostic Report Retention',
  AUTO_UPDATE: 'Software Update Mode',
  ADVISORIES_ENABLED: 'Static Advisories'
};

const STAGED_DEPENDENCY_PRIORITY = {
  PROVIDER: 1,
  SERVER_GROUP: 2,
  GATE_SELECT: 3,
  TUNNEL_PROTOCOL: 4,
  KILL_SWITCH: 5
};

const BATCH_LOW_LEVEL_ROUTING_KEYS = new Set([
  'WAN_GW', 'INTERFACE', 'WG_FWMARK', 'ALLOWED_IPS_OVERRIDE', 'ROUTE_ALLOWED_IPS',
  'HOOK_POST_UP', 'HOOK_POST_DOWN'
]);

const BATCH_AWAY_MODE_KEYS = new Set([
  'PROVIDER', 'MTU', 'DNS', 'IPV6_MODE', 'INTERFACE', 'WAN_GW', 'WAN_UPLINK',
  'TUNNEL_PROTOCOL', 'WG_ENDPOINT_PORT', 'WG_LISTEN_PORT', 'WG_FWMARK',
  'ALLOWED_IPS_OVERRIDE', 'ROUTE_ALLOWED_IPS', 'WG_METRIC', 'WG_NOHOSTROUTE',
  'DNS_HIJACK', 'BLOCK_DOT_DOH', 'BLOCK_QUIC', 'MTU_FIX', 'FLOW_OFFLOADING',
  'HOOK_POST_UP', 'HOOK_POST_DOWN'
]);

function normalizeBatchCardId(cardId) {
  return cardId === 'settings-network' ? 'settings-card-network' : cardId;
}

function getStagedLabel(key) {
  if (STAGED_SETTING_LABELS[key]) return STAGED_SETTING_LABELS[key];
  return String(key || 'setting')
    .replace(/[_-]+/g, ' ')
    .toLowerCase()
    .replace(/\b\w/g, c => c.toUpperCase()) || 'setting';
}

function getStagedPriority(key) {
  return STAGED_DEPENDENCY_PRIORITY[key] ?? 6;
}

let _inSyncSelectDirty = false;
function syncSelectDirtyElement(el) {
  if (!el || el.tagName !== 'SELECT' || !el.hasAttribute('data-initial-val')) return false;
  const initVal = String(el.dataset.initialVal ?? '');
  const curVal = String(el.value ?? '');
  const isDirty = !el.disabled && curVal.trim() !== initVal.trim();
  if (isDirty) {
    if (el.classList.contains('btn-state-recommended')) {
      el.dataset.prevBtnStateRec = '1';
      el.classList.remove('btn-state-recommended');
    }
    if (el.classList.contains('input-recommended')) {
      el.dataset.prevInputRec = '1';
      el.classList.remove('input-recommended');
    }
    el.classList.remove('input-companion-inactive');
    el.classList.add('input-unsaved');
  } else {
    el.classList.remove('input-unsaved');
    if (el.dataset.prevBtnStateRec === '1') {
      el.classList.add('btn-state-recommended');
      delete el.dataset.prevBtnStateRec;
    }
    if (el.dataset.prevInputRec === '1') {
      el.classList.add('input-recommended');
      delete el.dataset.prevInputRec;
    }
  }
  const rowEl = el.closest?.('.setting-row');
  if (rowEl) {
    const anyDirty = Array.from(rowEl.querySelectorAll('input.cockpit-input, select.cockpit-select')).some(
      ctrl => !ctrl.disabled && ctrl.hasAttribute('data-initial-val') && String(ctrl.value ?? '').trim() !== String(ctrl.dataset.initialVal ?? '').trim()
    );
    rowEl.classList.toggle('is-pending-edit', anyDirty);
  }
  return isDirty;
}

export function syncSelectDirtyBorderStates(rootEl = document) {
  if (_inSyncSelectDirty) return;
  _inSyncSelectDirty = true;
  try {
    const contentArea = document.getElementById('content-area');
    const popupBackdrop = document.getElementById('card-popup-backdrop');
    let touchedContentArea = false;
    const roots = [];
    if (!rootEl || rootEl === document) {
      if (contentArea) roots.push(contentArea);
      if (popupBackdrop) roots.push(popupBackdrop);
    } else {
      roots.push(rootEl);
    }
    for (const r of roots) {
      if (!r || typeof r.querySelectorAll !== 'function') continue;
      const inPopup = Boolean(popupBackdrop && (r === popupBackdrop || popupBackdrop.contains(r)));
      const inContent = Boolean(!inPopup && contentArea && (r === contentArea || contentArea.contains(r)));
      r.querySelectorAll('select[data-initial-val]').forEach((sel) => {
        syncSelectDirtyElement(sel);
      });
      if (inContent) touchedContentArea = true;
    }
    if (touchedContentArea && typeof window.updateFullPageUnsavedBar === 'function') {
      window.updateFullPageUnsavedBar();
    }
  } finally {
    _inSyncSelectDirty = false;
  }
}

function installStagedBorderStateHooks() {
  if (typeof window === 'undefined' || typeof document === 'undefined') return;
  if (typeof window.applyCockpitInputBorderStates === 'function' && !window.applyCockpitInputBorderStates._stagedExt) {
    const origApply = window.applyCockpitInputBorderStates;
    const wrappedApply = function extendedApplyCockpitInputBorderStates(root = document) {
      const res = origApply.call(this, root);
      syncSelectDirtyBorderStates(root);
      return res;
    };
    wrappedApply._stagedExt = true;
    window.applyCockpitInputBorderStates = wrappedApply;
  }
  if (!document._stagedSelectDirtyBound) {
    document._stagedSelectDirtyBound = true;
    document.addEventListener('change', (e) => {
      const t = e.target;
      if (!t || t.tagName !== 'SELECT' || !t.hasAttribute('data-initial-val')) return;
      syncSelectDirtyElement(t);
      const inPopup = Boolean(t.closest?.('#card-popup-backdrop'));
      const inContent = Boolean(!inPopup && t.closest?.('#content-area'));
      if (inContent && typeof window.updateFullPageUnsavedBar === 'function' && !_inSyncSelectDirty) {
        _inSyncSelectDirty = true;
        try {
          window.updateFullPageUnsavedBar();
        } finally {
          _inSyncSelectDirty = false;
        }
      }
    });
  }
}
installStagedBorderStateHooks();

function validateStagedItem(item) {
  if (!item) return { ok: true, value: undefined };
  const rawVal = stripInvisibleChars(item.value);
  const el = item.el || null;
  if (item.kind === 'rpc' && item.key === 'STANDBY_PIN') {
    const v = validateFieldValue('standby_target', rawVal, { required: true, label: 'Warm Standby Pin Target' });
    if (!v.ok) {
      markInputInvalid(el || getActiveEl('maint-standby-pin-input') || getActiveEl('set-STANDBY_PIN_INPUT'), v.error);
      return { ok: false };
    }
    return { ok: true, value: v.value };
  }
  if (item.kind !== 'setting') return { ok: true, value: item.value };
  const key = item.key === 'PERSISTENT_KEEPALIVE' ? 'KEEPALIVE' : item.key;
  if (key === 'MAX_LOSS_PCT') {
    const low = rawVal.toLowerCase().replace(/\s+/g, '');
    if (low === '0' || low === 'off') return { ok: true, value: '0' };
    if (!/^\d+$/.test(low)) {
      markInputInvalid(el, 'Max Packet Loss Threshold must be 0 (disabled) or between 10 and 90 percent.');
      return { ok: false };
    }
    const n = parseInt(low, 10);
    if (n < 10 || n > 90) {
      markInputInvalid(el, 'Max Packet Loss Threshold must be 0 (disabled) or between 10 and 90 percent.');
      return { ok: false };
    }
    return { ok: true, value: String(n) };
  }
  if (key === 'MAX_RTT_MS') {
    const low = rawVal.toLowerCase().replace(/\s+/g, '');
    if (low === '0' || low === 'off') return { ok: true, value: '0' };
    if (!/^\d+$/.test(low)) {
      markInputInvalid(el, 'Max Ping RTT Threshold must be 0 (disabled) or between 100 and 2000 ms.');
      return { ok: false };
    }
    const n = parseInt(low, 10);
    if (n < 100 || n > 2000) {
      markInputInvalid(el, 'Max Ping RTT Threshold must be 0 (disabled) or between 100 and 2000 ms.');
      return { ok: false };
    }
    return { ok: true, value: String(n) };
  }
  if (key === 'TOD_ROTATION_SCHEDULE') {
    const cleanTod = rawVal.trim() || 'off';
    if (cleanTod.toLowerCase() !== 'off' && !/^[a-zA-Z0-9_:.,=-]+$/.test(cleanTod)) {
      markInputInvalid(el, "Time-of-day rotation schedule must be 'off' or HH:MM=target,HH:MM=target.");
      return { ok: false };
    }
    return { ok: true, value: cleanTod.toLowerCase() === 'off' ? 'off' : cleanTod };
  }
  if (key === 'IDLE_LOCK_MINUTES') {
    const r = validateFieldValue('int_range', rawVal, { label: 'Session Idle Auto-Lock (Minutes)', min: 0, max: 1440 });
    if (!r.valid) {
      markInputInvalid(el, r.error);
      return { ok: false };
    }
    return { ok: true, value: String(r.clean) };
  }
  const v = validateSettingValue(key, rawVal, el);
  if (!v.ok) return { ok: false };
  return { ok: true, value: v.value !== undefined ? String(v.value) : rawVal };
}

function applyOptimisticSettingState(key, cleanValue, res, prevConnected) {
  if (key === 'PROVIDER') {
    state.status = state.status || {};
    state.status.provider = cleanValue;
    if (!prevConnected) state.status.active_provider = cleanValue;
    state.status.provider_configured = true;
    const sgNow = String(state.status.server_group || state.settings?.server_group || 'standard').toLowerCase();
    state.status.supports_pools = !['custom', 'manual', 'static'].includes(cleanValue) && sgNow === 'standard' && providerSupportsPools(cleanValue);
    state.settings = state.settings || {};
    state.settings.provider = cleanValue;
    state.settings.supports_pools = state.status.supports_pools;
    window.clearDestinationCache?.();
  } else if (key === 'SERVER_GROUP') {
    state.status = state.status || {};
    state.status.server_group = cleanValue;
    state.settings = state.settings || {};
    state.settings.server_group = cleanValue;
  } else if (key === 'KILL_SWITCH') {
    const isStrict = (cleanValue === '1' || cleanValue === 'on' || cleanValue === 'true' || cleanValue === 'strict');
    if (state.status) {
      state.status.kill_switch = isStrict;
      state.status.kill_switch_configured = isStrict;
    }
    if (state.settings) state.settings.kill_switch = isStrict;
  } else if (key === 'AUTO_CONNECT') {
    const isAuto = (cleanValue === '1' || cleanValue === 'on' || cleanValue === 'true');
    if (state.status) state.status.auto_connect = isAuto;
    if (state.settings) state.settings.auto_connect = isAuto;
  } else if (key === 'CLOCK_SYNC_MODE') {
    if (state.status) state.status.clock_sync_mode = cleanValue;
    if (state.settings) state.settings.clock_sync_mode = cleanValue;
  } else if (key === 'TOD_ROTATION_SCHEDULE') {
    state.settings = state.settings || {};
    state.settings.tod_rotation_schedule = cleanValue;
  } else if (key === 'TIME_FORMAT') {
    state.settings = state.settings || {};
    state.settings.time_format = cleanValue;
    state.settings.TIME_FORMAT = cleanValue;
    if (state.status) state.status.time_format = cleanValue;
  } else if (key === 'IDLE_LOCK_MINUTES') {
    state.settings = state.settings || {};
    state.settings.idle_lock_minutes = Number(cleanValue);
    if (state.status) state.status.idle_lock_minutes = Number(cleanValue);
  } else if (key === 'MAX_RAM_PCT') {
    state.settings = state.settings || {};
    state.settings.max_ram_pct = Number(cleanValue);
    if (state.status) state.status.max_ram_pct = Number(cleanValue);
  } else if (key === 'DNS' && state.dnsRace?.data) {
    const d = state.dnsRace.data;
    const effDns = cleanValue === 'cloudflare'
      ? COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY
      : cleanValue === 'quad9'
        ? COCKPIT_DEFAULTS.DNS_QUAD9_PRIMARY
        : cleanValue.startsWith('custom:')
          ? cleanValue.slice(7).trim()
          : (res?.effective_dns || res?.value || 'Provider Default');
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
  } else if (key === 'MTU' && state.mtuProbe?.data) {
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
}

export function getProviderTokenPromptMeta(provider) {
  const id = String(provider || '').trim().toLowerCase();
  const pMeta = getProviderMeta(id);
  if (id === 'mullvad') {
    return {
      shortLabel: 'Account Number',
      fullLabel: '16-Digit Account Number',
      placeholder: 'Enter 16-digit Mullvad® Account Number (spaces optional)',
      switchPlaceholder: '44-char Base64 PrivateKey (=) or 16-Digit Account Number...',
      stripWhitespace: true
    };
  }
  if (id === 'pia') {
    return {
      shortLabel: 'Account Login',
      fullLabel: 'Account Login (username:password)',
      placeholder: 'Enter PIA® Account Login (user:pass) or Token',
      switchPlaceholder: '44-char Base64 PrivateKey (=) or Account Login (user:pass)...',
      stripWhitespace: false
    };
  }
  return {
    shortLabel: 'Access Token',
    fullLabel: 'Access Token',
    placeholder: pMeta?.tokenPlaceholder || 'Paste provider Access Token...',
    switchPlaceholder: '44-char Base64 PrivateKey (=) or Access Token...',
    stripWhitespace: Boolean(pMeta?.stripTokenWhitespace)
  };
}

export function validateProviderTokenInput(provider, rawVal, label) {
  const id = String(provider || '').trim().toLowerCase();
  const tokMeta = getProviderTokenPromptMeta(id);
  let clean = stripInvisibleChars(rawVal);
  if (tokMeta.stripWhitespace) clean = clean.replace(/\s+/g, '');
  if (id === 'pia' && clean.includes(':')) {
    const sep = clean.indexOf(':');
    const user = clean.slice(0, sep).trim();
    const pass = clean.slice(sep + 1);
    if (!user || !pass || /\s/.test(user) || clean.length < 5 || clean.length > 256) {
      return {
        ok: false,
        valid: false,
        value: '',
        clean: '',
        error: `${label}: Enter a valid PIA® Account Login as username:password (no spaces in username).`
      };
    }
    return { ok: true, valid: true, value: `${user}:${pass}`, clean: `${user}:${pass}`, error: '' };
  }
  return validateFieldValue('api_token', clean, { required: true, label });
}

async function ensureProviderReadyForBatchSwitch(nextProv, prevProv) {
  if (nextProv === 'custom') {
    const [cfgRes, ovpnRes] = await Promise.all([
      callRpc('getConfigs').catch(() => null),
      callRpc('getOvpnStatus').catch(() => null)
    ]);
    const wgCount = Array.isArray(cfgRes?.configs) ? cfgRes.configs.length : 0;
    const ovpnCount = Array.isArray(ovpnRes?.profiles) ? ovpnRes.profiles.length : 0;
    if (wgCount === 0 && ovpnCount === 0) {
      const goImport = await showCockpitConfirm(
        'No personal .conf or .ovpn profile is stored on the router yet.\n\nBefore switching to Static Config Mode, please import and validate at least one .conf or .ovpn profile on the Tunnel Configs screen so your active VPN connection stays uninterrupted.',
        { title: '📁 Import a Profile Before Switching to Static Config Mode', confirmText: 'Go to Tunnel Configs', cancelText: 'Keep ' + (prevProv || 'Current').toUpperCase() }
      );
      if (goImport) navigate('configs');
      return false;
    }
    return true;
  }
  const vStatus = await callRpc('getVaultStatus').catch(() => state.vaultStatus);
  if (vStatus) state.vaultStatus = vStatus;
  const pInfo = (vStatus?.providers || []).find(p => String(p.id || '').toLowerCase() === nextProv);
  if (pInfo && !pInfo.has_key) {
    const pLabel = pInfo.label || nextProv.toUpperCase();
    const canToken = !!pInfo.supports_tokens;
    const tokMeta = getProviderTokenPromptMeta(nextProv);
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
      showToast(`⏩ Provider switch cancelled — remaining on ${(prevProv || 'current').toUpperCase()}.`, 'info');
      return false;
    }
    const rawSecret = stripInvisibleChars(promptRes.value);
    const isWgKey = /^[A-Za-z0-9+/]{42,43}=$/.test(rawSecret);
    const vCheck = isWgKey
      ? validateFieldValue('wg_key', rawSecret, { required: true, label: `${pLabel} Private Key` })
      : (canToken
        ? validateProviderTokenInput(nextProv, rawSecret, `${pLabel} ${tokMeta.shortLabel}`)
        : validateFieldValue('wg_key', rawSecret, { required: true, label: `${pLabel} Credential` }));
    if (!vCheck.ok) {
      showToast('⚠️ ' + vCheck.error + ` — remaining on ${(prevProv || 'current').toUpperCase()}.`, 'error');
      return false;
    }
    showFlightProgressModal(`Verifying ${pLabel} Credential...`, 'Validating and encrypting credential in AES-256 Hardware Vault — please wait...', 0);
    const vAct = await callRpc('vaultAction', {
      provider: nextProv,
      action: isWgKey ? 'replace_key' : 'replace_token',
      secret: vCheck.value,
      value: vCheck.value,
      sync_configs: '1'
    }).catch(e => ({ status: 'error', message: e.message }));
    hideFlightProgressModal();
    if (!vAct || vAct.status !== 'ok') {
      showToast('⚠️ ' + (vAct?.message || `Credential verification failed — remaining on ${(prevProv || 'current').toUpperCase()}.`), 'error');
      return false;
    }
    if (!isWgKey) {
      const vAfter = await callRpc('getVaultStatus').catch(() => null);
      if (vAfter) state.vaultStatus = vAfter;
      const pAfter = (vAfter?.providers || []).find(p => String(p.id || '').toLowerCase() === nextProv);
      if (pAfter && !pAfter.has_key) {
        showToast(`⚠️ ${tokMeta.shortLabel} saved, but a 44-character WireGuard Private Key is still required before switching to ${pLabel}.`, 'warning');
        return false;
      }
    }
  }
  return true;
}

export function collectDirtyCardMutations(cardId, rootEl = null) {
  const normCardId = normalizeBatchCardId(cardId);
  const isFullPage = normCardId === '__fullpage__';
  const targetCards = isFullPage ? BATCH_SAVE_CARD_IDS : [normCardId];
  const items = [];
  const seenKeys = new Set();
  const actions = [];
  let isDirty = false;
  const runApply = (key, val) => (window.WGOPilotApp?.applySetting || applySetting)(key, val);
  const popRoot = rootEl || document.getElementById('card-popup-modal') || document.getElementById('card-popup-backdrop');
  const cardScope = isFullPage
    ? (rootEl || document.getElementById('content-area') || document)
    : (rootEl
      || (state.cardPopup?.active ? popRoot : null)
      || (normCardId === 'maint-autopilot' ? (document.getElementById('maint-watchdog-group') || document.getElementById('maint-autopilot')) : null)
      || document.getElementById(normCardId)
      || document.querySelector(`[data-card-id="${normCardId}"]`));
  const getCardEl = (id, fallbackSelector = '') => {
    if (cardScope) {
      const scoped = cardScope.querySelector(`#${id}`) || (fallbackSelector ? cardScope.querySelector(fallbackSelector) : null);
      if (scoped) return scoped;
      if (rootEl || isFullPage || !state.cardPopup?.active) return null;
    }
    return getActiveEl(id) || (fallbackSelector ? document.querySelector(fallbackSelector) : null);
  };
  const isUserEdited = (el) => {
    if (!el || el.disabled) return false;
    if (el.hasAttribute('data-initial-val') && typeof window.isControlModifiedByUser === 'function') {
      return window.isControlModifiedByUser(el);
    }
    return true;
  };
  const markItem = (spec) => {
    const dedupeKey = spec.dedupeKey || `${spec.kind || 'action'}:${spec.key || items.length}`;
    if (seenKeys.has(dedupeKey)) return;
    seenKeys.add(dedupeKey);
    const entry = {
      ...spec,
      dedupeKey,
      label: spec.label || getStagedLabel(spec.key),
      priority: spec.priority ?? getStagedPriority(spec.key),
      orderIdx: items.length
    };
    items.push(entry);
    isDirty = true;
    if (entry.exec) actions.push(entry.exec);
  };
  const markDirty = (fn, meta = {}) => {
    markItem({
      kind: 'action',
      key: meta.key || `ACTION_${items.length}`,
      label: meta.label || 'Configuration',
      priority: meta.priority ?? 6,
      el: meta.el || null,
      cardId: meta.cardId || normCardId,
      exec: fn
    });
  };
  const addSettingIfDirty = (key, el, origVal, cid, opts = {}) => {
    if (!el || el.disabled || !isUserEdited(el)) return false;
    if (opts.requireSelect && el.tagName !== 'SELECT') return false;
    const rawCur = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '').trim();
    const curVal = opts.lower ? rawCur.toLowerCase() : rawCur;
    const cleanOrig = opts.lower ? String(origVal ?? '').trim().toLowerCase() : String(origVal ?? '').trim();
    if (opts.requireNonEmpty && !curVal) return false;
    const compareOrig = opts.useInitialAttr && el.hasAttribute('data-initial-val')
      ? (opts.lower ? String(el.dataset.initialVal ?? '').trim().toLowerCase() : String(el.dataset.initialVal ?? '').trim())
      : cleanOrig;
    if (curVal === compareOrig) return false;
    markItem({
      kind: 'setting',
      key,
      value: curVal,
      prevValue: cleanOrig,
      el,
      cardId: cid,
      priority: getStagedPriority(key),
      exec: () => runApply(key, curVal)
    });
    return true;
  };

  for (const cid of targetCards) {
    if (cid === 'settings-aliases') {
      const nEl = getCardEl('alias-name');
      const cEl = getCardEl('alias-city');
      const ccEl = getCardEl('alias-cc');
      const n = (isUserEdited(nEl) ? nEl?.value.trim() : '') || '';
      const c = (isUserEdited(cEl) ? cEl?.value.trim() : '') || '';
      const cc = (isUserEdited(ccEl) ? ccEl?.value.trim() : '') || '';
      if (n || c || cc) markDirty(() => addCustomAliasUI(), { key: 'ALIAS_ADD', label: 'Custom Destination Alias', cardId: cid });
    } else if (
      cid === 'settings-core' ||
      cid === 'settings-card-network' ||
      cid === 'settings-card-shield' ||
      cid === 'settings-card-stealth' ||
      cid === 'settings-card-appearance'
    ) {
      const S = (state.settings && state.settings.status === 'ok') ? state.settings : null;
      if (S) {
        const queuedKeys = new Set();
        const sProvLow = String(S.provider || state.status?.provider || '').toLowerCase();
        if (cid === 'settings-core') {
          if (addSettingIfDirty('PROVIDER', getCardEl('set-PROVIDER'), sProvLow, cid, { lower: true })) queuedKeys.add('PROVIDER');
          if (addSettingIfDirty('SERVER_GROUP', getCardEl('set-SERVER_GROUP'), String(S.server_group || state.status?.server_group || 'standard'), cid)) queuedKeys.add('SERVER_GROUP');

          const gateEl = getCardEl('select-settings-gateselect');
          if (gateEl && isUserEdited(gateEl)) {
            const auto = Boolean(S.provider_automated);
            const supPoolsNow = !['custom', 'manual', 'static'].includes(sProvLow) && (S.server_group || 'standard') === 'standard' && providerSupportsPools(sProvLow) && (S.supports_pools !== undefined ? Boolean(S.supports_pools) : true);
            const effGateSel = auto ? ((!supPoolsNow && S.gate_select === 'pool') ? 'server' : String(S.gate_select || state.status?.gate_select || 'pool')) : 'custom';
            const nextGate = String(gateEl.value ?? '').trim();
            if (nextGate && nextGate !== effGateSel) {
              queuedKeys.add('GATE_SELECT');
              markItem({
                kind: 'rpc',
                key: 'GATE_SELECT',
                value: nextGate,
                prevValue: effGateSel,
                el: gateEl,
                cardId: cid,
                priority: getStagedPriority('GATE_SELECT'),
                exec: () => (typeof window.setGateSelectMode === 'function' ? window.setGateSelectMode(nextGate) : callRpc('setGateSelect', { mode: nextGate }))
              });
            }
          }

          const protoEl = getCardEl('settings-core-proto-sel');
          if (protoEl && isUserEdited(protoEl)) {
            const ovAct = Boolean(state.status?.ovpn_active || state.ovpn?.active);
            const curProto = ovAct
              ? (state.ovpn?.protocol && state.ovpn.protocol !== 'wireguard' ? state.ovpn.protocol : 'openvpn_tcp')
              : (state.status?.tunnel_protocol || state.ovpn?.protocol || 'wireguard');
            const nextProto = String(protoEl.value ?? '').trim();
            if (nextProto && nextProto !== curProto) {
              queuedKeys.add('TUNNEL_PROTOCOL');
              markItem({
                kind: 'rpc',
                key: 'TUNNEL_PROTOCOL',
                value: nextProto,
                prevValue: curProto,
                el: protoEl,
                cardId: cid,
                priority: getStagedPriority('TUNNEL_PROTOCOL'),
                exec: () => (typeof window.setTunnelProtocolMode === 'function' ? window.setTunnelProtocolMode(nextProto, undefined) : callRpc('setTunnelProtocol', { protocol: nextProto }))
              });
            }
          }

          if (addSettingIfDirty('KILL_SWITCH', getCardEl('btn-settings-ks'), S.kill_switch ? 'on' : 'off', cid, { requireSelect: true })) queuedKeys.add('KILL_SWITCH');
          if (addSettingIfDirty('AUTO_CONNECT', getCardEl('set-AUTO_CONNECT'), (S.auto_connect !== false && S.auto_connect !== '0') ? '1' : '0', cid)) queuedKeys.add('AUTO_CONNECT');
          if (addSettingIfDirty('CLOCK_SYNC_MODE', getCardEl('set-CLOCK_SYNC_MODE'), String(S.clock_sync_mode || state.status?.clock_sync_mode || 'auto_https').toLowerCase(), cid, { lower: true })) queuedKeys.add('CLOCK_SYNC_MODE');
        }

        const checkKeysByCard = {
          'settings-core': [],
          'settings-card-network': [
            ['MTU', String(S.mtu ?? '')],
            ['KEEPALIVE', String(S.keepalive ?? '')],
            ['IPV6_MODE', String(S.ipv6_mode ?? 'block')],
            ['INTERFACE', String(S.interface ?? '')],
            ['WAN_GW', String(S.wan_gw ?? '')],
            ['LED_DEVICE', String(S.led?.device ?? '')],
            ['LED_MODE', String(S.led?.mode ?? 'pulse')]
          ],
          'settings-card-shield': [
            ['MAX_RAM_PCT', String(S.max_ram_pct ?? state.status?.max_ram_pct ?? (COCKPIT_DEFAULTS.MAX_RAM_PCT ?? 80))]
          ],
          'settings-card-stealth': [
            ['IDLE_LOCK_MINUTES', String(S.idle_lock_minutes ?? state.status?.idle_lock_minutes ?? (COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES ?? 15)), { elId: 'sel-idle-lock-minutes' }]
          ],
          'settings-card-appearance': [
            ['SITE_LABEL', String(S.site_label ?? '')],
            ['TIME_FORMAT', String(S.time_format || S.TIME_FORMAT || state.status?.time_format || '24h').toLowerCase(), { lower: true }],
            ['IDLE_LOCK_MINUTES', String(S.idle_lock_minutes ?? state.status?.idle_lock_minutes ?? (COCKPIT_DEFAULTS.IDLE_LOCK_MINUTES ?? 15)), { elId: 'sel-idle-lock-minutes' }],
            ['MAX_RAM_PCT', String(S.max_ram_pct ?? state.status?.max_ram_pct ?? (COCKPIT_DEFAULTS.MAX_RAM_PCT ?? 80))]
          ]
        };
        const checkKeys = checkKeysByCard[cid] || [];
        for (const [k, orig, opts] of checkKeys) {
          const el = getCardEl(opts?.elId || `set-${k}`);
          if (addSettingIfDirty(k, el, orig, cid, opts)) {
            queuedKeys.add(k);
          }
        }
        if (popRoot && state.cardPopup?.active && state.cardPopup.cardId === cid) {
          for (const el of popRoot.querySelectorAll('[data-popup-setting]')) {
            const k = el.getAttribute('data-popup-setting');
            if (!k || queuedKeys.has(k) || el.disabled || !isUserEdited(el)) continue;
            const attrOrig = el.getAttribute('data-orig-val');
            const stateOrig = S[k] ?? S[String(k).toLowerCase()];
            const orig = attrOrig !== null ? attrOrig : (stateOrig !== undefined ? String(stateOrig) : '');
            const cur = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '').trim();
            if ((attrOrig !== null || orig !== '') && cur !== String(orig).trim()) {
              queuedKeys.add(k);
              markItem({
                kind: 'setting',
                key: k,
                value: cur,
                prevValue: String(orig).trim(),
                el,
                cardId: cid,
                priority: getStagedPriority(k),
                exec: () => runApply(k, cur)
              });
            }
          }
        }
        if (cid === 'settings-card-network') {
          const dnsModeEl = getCardEl('set-DNS_MODE');
          const dnsCustEl = getCardEl('set-DNS_CUSTOM');
          if (dnsModeEl && (isUserEdited(dnsModeEl) || isUserEdited(dnsCustEl))) {
            const mode = dnsModeEl.value;
            const cust = dnsCustEl?.value.trim() || '';
            const rawDnsMode = String(S.dns?.mode || '').toLowerCase();
            const rawDnsEff = String(S.dns?.effective || '').trim();
            const curMode = (rawDnsMode === 'cloudflare' || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE_PRIMARY || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE || rawDnsEff === COCKPIT_DEFAULTS.DNS_CLOUDFLARE.replace(',', ''))
              ? 'cloudflare'
              : ((rawDnsMode === 'quad9' || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9_PRIMARY || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9 || rawDnsEff === COCKPIT_DEFAULTS.DNS_QUAD9.replace(',', ''))
                ? 'quad9'
                : (rawDnsMode === 'custom' ? 'custom' : 'provider'));
            const curCust = curMode === 'custom' ? rawDnsEff : '';
            if (mode !== curMode || (mode === 'custom' && cust !== curCust)) {
              const dnsVal = mode === 'custom' ? `custom:${cust}` : mode;
              markItem({
                kind: 'setting',
                key: 'DNS',
                value: dnsVal,
                prevValue: curMode === 'custom' ? `custom:${curCust}` : curMode,
                el: mode === 'custom' ? (dnsCustEl || dnsModeEl) : dnsModeEl,
                cardId: cid,
                priority: getStagedPriority('DNS'),
                exec: () => runApply('DNS', dnsVal)
              });
            }
          }
          const wanUplinkEl = getCardEl('sel-wan-uplink');
          if (wanUplinkEl && isUserEdited(wanUplinkEl)) {
            const curUplink = String(S.wan_interface || state.status?.wan_interface || 'auto');
            const nextUplink = String(wanUplinkEl.value || 'auto');
            if (nextUplink !== curUplink) {
              markItem({
                kind: 'rpc',
                key: 'WAN_UPLINK',
                value: nextUplink,
                prevValue: curUplink,
                el: wanUplinkEl,
                cardId: cid,
                priority: 6,
                exec: async () => (await window.applyWanUplinkUI?.(nextUplink)) !== false
              });
            }
          }
          const netToggleLive = (S.advanced?.mtu_fix !== undefined ? !!S.advanced.mtu_fix : (state.status?.mtu_fix !== false)) ? '1' : '0';
          const netMtuBtn = cardScope?.querySelector?.('[data-staged-toggle="MTU_FIX"]') || getCardEl('set-MTU_FIX-net') || getCardEl('set-MTU_FIX');
          const netMtuVal = state._stagedToggles?.MTU_FIX !== undefined
            ? String(state._stagedToggles.MTU_FIX)
            : (netMtuBtn?.hasAttribute('data-staged-toggle') ? String(netMtuBtn.dataset.val ?? netToggleLive) : netToggleLive);
          if (netMtuVal !== netToggleLive) {
            markItem({
              kind: 'setting',
              key: 'MTU_FIX',
              value: netMtuVal,
              prevValue: netToggleLive,
              el: netMtuBtn || null,
              cardId: cid,
              priority: getStagedPriority('MTU_FIX'),
              exec: () => runApply('MTU_FIX', netMtuVal)
            });
          }
        }
        if (cid === 'settings-card-shield') {
          const shModeEl = getCardEl('set-DNS_SHIELD_MODE');
          const shUrlEl = getCardEl('set-DNS_SHIELD_URL');
          if (shModeEl && (isUserEdited(shModeEl) || isUserEdited(shUrlEl))) {
            const rawSh = String(S.dns_shield_mode || S.DNS_SHIELD_MODE || state.status?.dns_shield_mode || 'off');
            const origShMode = rawSh === 'ads_malware' ? 'ads' : rawSh;
            const origShUrl = String(S.dns_shield_url || S.DNS_SHIELD_URL || '').trim();
            if (shModeEl.value !== origShMode || (shUrlEl && shUrlEl.value.trim() !== origShUrl)) {
              markDirty(async () => (await window.saveDnsShieldUI?.('set-DNS_SHIELD_MODE', 'set-DNS_SHIELD_URL')) !== false, { key: 'DNS_SHIELD', label: 'DNS Threat Shield', cardId: cid });
            }
          }
        }
        if (cid === 'settings-card-stealth') {
          const awgEl = getCardEl('sel-awg-preset');
          if (awgEl && isUserEdited(awgEl) && awgEl.value !== String(S.awg_preset || state.status?.awg_preset || 'off')) {
            const v = awgEl.value;
            markDirty(async () => (await window.applyAwgPresetUI?.(v)) !== false, { key: 'AWG_PRESET', label: 'AmneziaWG Framing Preset', cardId: cid });
          }
          const btnTrigEl = getCardEl('sel-settings-button-trigger');
          if (btnTrigEl && isUserEdited(btnTrigEl) && btnTrigEl.value !== String(S.duress_button_mode || state.status?.duress_button_mode || 'off')) {
            const v = btnTrigEl.value;
            markDirty(async () => (await window.applyPhysicalButtonTrigger?.(v)) !== false, { key: 'BUTTON_TRIGGER', label: 'Physical Button Trigger', cardId: cid });
          }
          const bootGuardEl = getCardEl('sel-settings-cold-boot-guard');
          if (bootGuardEl && isUserEdited(bootGuardEl) && bootGuardEl.value !== String(S.cold_boot_guard || state.status?.cold_boot_guard || 'off')) {
            const v = bootGuardEl.value;
            markDirty(async () => (await window.applyColdBootGuardUI?.(v)) !== false, { key: 'COLD_BOOT_GUARD', label: 'Power-Loss Standby Guard', cardId: cid });
          }
          const domBypEl = getCardEl('sel-settings-domestic-bypass');
          if (domBypEl && isUserEdited(domBypEl) && domBypEl.value !== String(S.domestic_bypass || state.status?.domestic_bypass || 'off')) {
            const v = domBypEl.value;
            markDirty(async () => (await window.applyDomesticCountryBypass?.(v)) !== false, { key: 'DOMESTIC_BYPASS', label: 'Regional Domestic Bypass', cardId: cid });
          }
          const wanMacEl = getCardEl('sel-wan-mac-mode');
          const rawWanMac = String(S.wan_mac_mode || state.status?.wan_mac_mode || 'restore');
          const normWanMac = (rawWanMac === 'default' || !rawWanMac) ? 'restore' : rawWanMac;
          if (wanMacEl && isUserEdited(wanMacEl) && wanMacEl.value !== normWanMac) {
            const v = wanMacEl.value;
            markDirty(async () => (await window.applyWanMacPrivacy?.(v)) !== false, { key: 'WAN_MAC_MODE', label: 'WAN MAC Privacy', cardId: cid });
          }
          const stealthLiveMap = {
            STEALTH_MODE: (S.stealth_mode || state.status?.stealth_mode || S.STEALTH_MODE === '1') ? '1' : '0',
            DISCREET_MODE: (typeof window.isDiscreetModeActive === 'function' ? window.isDiscreetModeActive() : Boolean(S.discreet_mode || state.status?.discreet_mode)) ? '1' : '0',
            COVER_AUDIT_LOG: (S.cover_audit_log === true || S.cover_audit_log === '1' || state.status?.cover_audit_enabled === true) ? '1' : '0'
          };
          for (const [tKey, tLive] of Object.entries(stealthLiveMap)) {
            const tBtn = cardScope?.querySelector?.(`[data-staged-toggle="${tKey}"]`) || null;
            const tVal = state._stagedToggles?.[tKey] !== undefined
              ? String(state._stagedToggles[tKey])
              : (tBtn ? String(tBtn.dataset.val ?? tLive) : tLive);
            if (tVal === tLive) continue;
            if (tKey === 'STEALTH_MODE') {
              markItem({
                kind: 'rpc',
                key: 'STEALTH_MODE',
                value: tVal,
                prevValue: tLive,
                el: tBtn,
                cardId: cid,
                priority: 6,
                exec: async () => {
                  const res = await callRpc('setStealthPreset', { enabled: tVal });
                  if (!res || res.status !== 'ok') {
                    if (res?.status !== 'busy') showToast(res?.message || 'Could not update Stealth Mode.', 'error');
                    return false;
                  }
                  if (state.status) state.status.stealth_mode = (tVal === '1');
                  if (state.settings) state.settings.stealth_mode = (tVal === '1');
                  if (state.cardPopup?.active) {
                    recordPopupUndo('Revert Stealth Mode Preset', () => callRpc('setStealthPreset', { enabled: tLive }));
                  }
                  return true;
                }
              });
            } else if (tKey === 'DISCREET_MODE') {
              markItem({
                kind: 'rpc',
                key: 'DISCREET_MODE',
                value: tVal,
                prevValue: tLive,
                el: tBtn,
                cardId: cid,
                priority: 99,
                exec: async () => {
                  if (typeof window.toggleDiscreetModeUI === 'function') {
                    window.hideFlightProgressModal?.();
                    await window.toggleDiscreetModeUI(tVal === '1');
                    return true;
                  }
                  return false;
                }
              });
            } else {
              markItem({
                kind: 'setting',
                key: tKey,
                value: tVal,
                prevValue: tLive,
                el: tBtn,
                cardId: cid,
                priority: 6,
                exec: () => runApply(tKey, tVal)
              });
            }
          }
        }
      }
    } else if (cid === 'settings-advanced') {
      const A = state.settings?.advanced || {};
      const queuedKeys = new Set();
      const advKeys = [
        ['WG_ENDPOINT_PORT', String(A.wg_endpoint_port || '')],
        ['WG_LISTEN_PORT', String(A.wg_listen_port || '')],
        ['WG_FWMARK', String(A.wg_fwmark || '')],
        ['ALLOWED_IPS_OVERRIDE', String(A.allowed_ips_override || '')],
        ['WG_METRIC', String(A.wg_metric || '')],
        ['TTL_SPOOF', String(A.ttl_spoof ?? 0)],
        ['HANDSHAKE_TIMEOUT', String(A.handshake_timeout ?? (COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180))],
        ['STREAM_GUARD_KBPS', String(A.stream_guard_kbps ?? COCKPIT_DEFAULTS.STREAM_GUARD_KBPS)],
        ['FLOW_OFFLOADING', String(A.flow_offloading ?? 0), { fallbackSelector: 'select[data-key="FLOW_OFFLOADING"]' }],
        ['EXTERNAL_TRANSPORT_IFACE', String(A.external_transport_iface ?? state.settings?.external_transport_iface ?? '')],
        ['HOOK_POST_UP', String(A.hook_post_up || '')],
        ['HOOK_POST_DOWN', String(A.hook_post_down || '')],
        ['HOOK_PORT_CHANGE', String(A.hook_port_change || '')],
        ['ROTATE_SCHEDULE', String(A.rotate_schedule || 'off'), { fallbackSelector: 'select[data-key="ROTATE_SCHEDULE"]' }],
        ['KEY_ROTATE_SCHEDULE', String(A.key_rotate_schedule || 'off'), { fallbackSelector: 'select[data-key="KEY_ROTATE_SCHEDULE"]' }]
      ];
      for (const [k, orig, opts] of advKeys) {
        const el = getCardEl(`set-${k}`, opts?.fallbackSelector || '');
        if (addSettingIfDirty(k, el, orig, cid, opts)) {
          queuedKeys.add(k);
        }
      }
      if (popRoot && state.cardPopup?.active && state.cardPopup.cardId === 'settings-advanced') {
        for (const el of popRoot.querySelectorAll('[data-popup-setting]')) {
          const k = el.getAttribute('data-popup-setting');
          if (!k || queuedKeys.has(k) || el.disabled || !isUserEdited(el)) continue;
          const orig = el.getAttribute('data-orig-val') ?? '';
          const cur = el.type === 'checkbox' ? (el.checked ? '1' : '0') : String(el.value ?? '').trim();
          if (cur !== orig.trim()) {
            queuedKeys.add(k);
            markItem({
              kind: 'setting',
              key: k,
              value: cur,
              prevValue: orig.trim(),
              el,
              cardId: cid,
              priority: getStagedPriority(k),
              exec: () => runApply(k, cur)
            });
          }
        }
      }
      const pskEl = getCardEl('set-WG_PRESHARED_KEY');
      if (pskEl && isUserEdited(pskEl) && pskEl.value.trim()) {
        const pskVal = pskEl.value.trim();
        markItem({
          kind: 'setting',
          key: 'WG_PRESHARED_KEY',
          value: pskVal,
          prevValue: '',
          el: pskEl,
          cardId: cid,
          priority: 6,
          exec: () => runApply('WG_PRESHARED_KEY', pskVal)
        });
      }
      const advToggleLiveMap = {
        ROUTE_ALLOWED_IPS: A.route_allowed_ips === false ? '0' : '1',
        WG_NOHOSTROUTE: A.wg_nohostroute ? '1' : '0',
        DNS_HIJACK: A.dns_hijack ? '1' : '0',
        BLOCK_DOT_DOH: A.block_dot_doh ? '1' : '0',
        BLOCK_QUIC: A.block_quic ? '1' : '0',
        MTU_FIX: A.mtu_fix === false ? '0' : '1',
        DOH_BOOTSTRAP: (A.doh_bootstrap || state.settings?.doh_bootstrap || state.status?.doh_bootstrap) ? '1' : '0',
        ENDPOINT_WATCHDOG: A.endpoint_watchdog === false ? '0' : '1',
        PACKET_STEERING: A.packet_steering ? '1' : '0',
        SYSLOG_MIRROR: A.syslog_mirror === false ? '0' : '1'
      };
      for (const [tKey, tLive] of Object.entries(advToggleLiveMap)) {
        const tBtn = cardScope?.querySelector?.(`[data-staged-toggle="${tKey}"]`) || null;
        const tVal = state._stagedToggles?.[tKey] !== undefined
          ? String(state._stagedToggles[tKey])
          : (tBtn ? String(tBtn.dataset.val ?? tLive) : tLive);
        if (tVal !== tLive) {
          markItem({
            kind: 'setting',
            key: tKey,
            value: tVal,
            prevValue: tLive,
            el: tBtn,
            cardId: cid,
            priority: getStagedPriority(tKey),
            exec: () => runApply(tKey, tVal)
          });
        }
      }
    } else if (cid === 'settings-portforward') {
      const ipEl = getCardEl('pf-target-ip');
      const portEl = getCardEl('pf-target-port');
      if ((ipEl && isUserEdited(ipEl)) || (portEl && isUserEdited(portEl))) {
        const curIp = String(state.portForward?.target_ip || '').trim();
        const curPort = String(state.portForward?.target_port || '').trim();
        const nextIp = ipEl?.value.trim() || '';
        const nextPort = portEl?.value.trim() || '';
        if (nextIp !== curIp || nextPort !== curPort) {
          markDirty(() => savePortForwardTarget(), { key: 'PORT_FORWARD', label: 'Port Forward Target', cardId: cid });
        }
      }
    } else if (cid === 'settings-dns-race') {
      const lblEl = getCardEl('custom-dns-label');
      const ipEl = getCardEl('custom-dns-ip');
      const lbl = (isUserEdited(lblEl) ? lblEl?.value.trim() : '') || '';
      const ip = (isUserEdited(ipEl) ? ipEl?.value.trim() : '') || '';
      if (lbl || ip) {
        markDirty(async () => {
          if (!lbl) {
            markInputInvalid(lblEl, 'Enter a resolver label (e.g. Control D, NextDNS, Pi-hole).');
            return false;
          }
          const vIp = validateFieldValue('ipv4', ip, { required: true, label: 'Custom DNS IPv4' });
          if (!vIp.ok) {
            markInputInvalid(ipEl, vIp.error);
            return false;
          }
          const res = await callRpc('addCustomDns', { label: lbl, ip: vIp.value });
          if (res && res.status === 'ok') {
            if (state.cardPopup?.active) {
              recordPopupUndo(`Remove custom DNS ${vIp.value}`, () => callRpc('removeCustomDns', { ip: vIp.value }));
            }
            if (lblEl) lblEl.value = '';
            if (ipEl) ipEl.value = '';
            showToast(res.message || `Added ${lbl} (${vIp.value})! Re-open DNS Speed Race to benchmark it.`, 'success');
            return true;
          }
          if (res?.status !== 'busy') {
            markInputInvalid(ipEl, res?.message || 'Could not add custom DNS.');
          }
          return false;
        }, { key: 'CUSTOM_DNS_ADD', label: 'Custom DNS Resolver', cardId: cid });
      }
    } else if (cid === 'server-remote-guard') {
      if (state._serverLoadedOnce || state.cardPopup?.active) {
        const pEl = getCardEl('rg-input-primary-port');
        const fbEl = getCardEl('rg-input-fallback-port');
        const mEl = getCardEl('rg-sel-mesh-failover');
        const uEl = getCardEl('rg-chk-upnp');
        const s = state.server || {};
        const rg = s.remote_guard || {};
        const dirty = Boolean(
          (pEl && isUserEdited(pEl) && String(pEl.value).trim() !== String(s.port || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821))) ||
          (fbEl && isUserEdited(fbEl) && String(fbEl.value).trim() !== String(rg.fallback_port ?? (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443))) ||
          (mEl && isUserEdited(mEl) && String(mEl.value) !== String(rg.mesh_mode || rg.mesh_failover || 'auto')) ||
          (uEl && isUserEdited(uEl) && Boolean(uEl.checked) !== (rg.upnp !== false))
        );
        if (dirty) markDirty(() => saveRemoteGuardUI(), { key: 'REMOTE_GUARD', label: 'Remote Guard Configuration', cardId: cid });
      }
    } else if (cid === 'server-profile-cfg') {
      if (state._serverLoadedOnce || state.cardPopup?.active) {
        const rEl = getCardEl('srv-select-routing');
        const dEl = getCardEl('srv-input-dns');
        const epEl = getCardEl('srv-input-endpoint');
        const pEl = getCardEl('srv-input-port');
        const kEl = getCardEl('srv-input-keepalive');
        const ddnsEnEl = getCardEl('srv-chk-ddns-enabled');
        const ddnsProvEl = getCardEl('srv-select-ddns-provider');
        const ddnsDomEl = getCardEl('srv-input-ddns-domain');
        const ddnsTokEl = getCardEl('srv-input-ddns-token');
        const s = state.server || {};
        const ddns = s.ddns || {};
        const dirty = Boolean(
          (rEl && isUserEdited(rEl) && String(rEl.value) !== String(s.routing || 'full')) ||
          (dEl && isUserEdited(dEl) && String(dEl.value).trim() !== String(s.client_dns || getDynamicServerDefaultDns()).trim()) ||
          (epEl && isUserEdited(epEl) && String(epEl.value).trim() !== String(s.custom_endpoint || '').trim()) ||
          (pEl && isUserEdited(pEl) && String(pEl.value).trim() !== String(s.port || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821))) ||
          (kEl && isUserEdited(kEl) && String(kEl.value).trim() !== String(s.keepalive ?? (COCKPIT_DEFAULTS.KEEPALIVE ?? 25))) ||
          (ddnsEnEl && isUserEdited(ddnsEnEl) && Boolean(ddnsEnEl.checked) !== Boolean(ddns.enabled)) ||
          (ddnsProvEl && isUserEdited(ddnsProvEl) && String(ddnsProvEl.value) !== String(ddns.provider || 'duckdns')) ||
          (ddnsDomEl && isUserEdited(ddnsDomEl) && String(ddnsDomEl.value).trim() !== String(ddns.domain || '').trim()) ||
          (ddnsTokEl && isUserEdited(ddnsTokEl) && String(ddnsTokEl.value).trim() !== '' && !String(ddnsTokEl.value).includes('••••'))
        );
        if (dirty) markDirty(() => saveServerConfig(), { key: 'SERVER_PROFILE_CFG', label: 'Inbound Server Profile', cardId: cid });
      }
    } else if (cid === 'split-presets') {
      if (state.bypassTreeUI?.dirtySelection) {
        markDirty(async () => {
          if (typeof window.saveAndApplyBypassTreeUI === 'function') {
            return (await window.saveAndApplyBypassTreeUI()) !== false;
          }
          return true;
        }, { key: 'BYPASS_TREE', label: 'App & Service Bypass Tree', cardId: cid });
      }
    } else if (cid === 'split-devices') {
      const ipEl = getCardEl('manual-device-ip');
      const nmEl = getCardEl('manual-device-name');
      const ip = (isUserEdited(ipEl) ? ipEl?.value.trim() : '') || '';
      const nm = (isUserEdited(nmEl) ? nmEl?.value.trim() : '') || '';
      if (ip || nm) markDirty(() => addManualDeviceBypass(), { key: 'DEVICE_BYPASS_ADD', label: 'Device Bypass Rule', cardId: cid });
      const devDraft = state._splitDeviceDraft || {};
      const devices = state.splitTunnel?.devices || [];
      const rules = state.splitTunnel?.rules || [];
      const getLivePol = (devIp) => {
        const md = devices.find(d => d.ip === devIp);
        const mr = rules.find(r => r.ip === devIp);
        const raw = md?.policy || mr?.policy || (md?.bypassed ? 'wan' : (mr ? 'wan' : 'vpn'));
        return raw === 'vpn_only' ? 'vpn_strict' : raw;
      };
      if (devDraft.policies && typeof devDraft.policies === 'object') {
        for (const [devIp, entry] of Object.entries(devDraft.policies)) {
          if (!entry || !entry.policy) continue;
          const livePol = getLivePol(devIp);
          if (entry.policy === livePol) continue;
          markItem({
            kind: 'rpc',
            key: `DEVICE_POLICY_${devIp}`,
            label: `Device Policy (${entry.name || devIp})`,
            value: entry.policy,
            prevValue: livePol,
            cardId: cid,
            priority: 6,
            exec: async () => {
              const res = await callRpc('setDevicePolicy', { ip: devIp, policy: entry.policy, name: entry.name || '' });
              if (!res || res.status !== 'ok') {
                if (res?.status !== 'busy') showToast(res?.message || `Could not update policy for ${entry.name || devIp}.`, 'error');
                return false;
              }
              if (state.cardPopup?.active) {
                recordPopupUndo(`Revert ${entry.name || devIp} policy to ${livePol}`, () => callRpc('setDevicePolicy', { ip: devIp, policy: livePol, name: entry.name || '' }));
              }
              return true;
            }
          });
        }
      }
      const liveBed = String(state.settings?.device_bedtime_schedule || 'off').trim() || 'off';
      if (devDraft.bedtimeSchedule !== undefined && (String(devDraft.bedtimeSchedule || 'off').trim() || 'off') !== liveBed) {
        const nextBed = String(devDraft.bedtimeSchedule || 'off').trim() || 'off';
        markItem({
          kind: 'setting',
          key: 'DEVICE_BEDTIME_SCHEDULE',
          value: nextBed,
          prevValue: liveBed,
          cardId: cid,
          priority: 6,
          exec: () => runApply('DEVICE_BEDTIME_SCHEDULE', nextBed)
        });
      }
      const normIps = (raw) => Array.from(new Set(String(raw || '').split(/[\s,]+/).map(s => s.trim()).filter(Boolean))).join(',');
      const liveBedIps = normIps(state.settings?.device_bedtime_ips || '');
      if (devDraft.bedtimeIps !== undefined && normIps(devDraft.bedtimeIps) !== liveBedIps) {
        const nextBedIps = normIps(devDraft.bedtimeIps);
        markItem({
          kind: 'setting',
          key: 'DEVICE_BEDTIME_IPS',
          value: nextBedIps,
          prevValue: liveBedIps,
          cardId: cid,
          priority: 6,
          exec: () => runApply('DEVICE_BEDTIME_IPS', nextBedIps)
        });
      }
    } else if (cid === 'split-domains') {
      const domEl = getCardEl('new-domain-input');
      const hasInit = domEl && domEl.hasAttribute('data-initial-val');
      const initVal = hasInit ? String(domEl.getAttribute('data-initial-val') || '').trim() : '';
      const dom = (domEl && isUserEdited(domEl)) ? domEl.value.trim() : '';
      if (dom && dom !== initVal) markDirty(() => addDomainBypass(), { key: 'DOMAIN_BYPASS_ADD', label: 'Domain Bypass Rule', cardId: cid });
    } else if (cid === 'maint-autopilot') {
      if (state.maintenance?.loaded || state.cardPopup?.active || isFullPage) {
        const ap = state.maintenance?.autopilot || {};
        const apSchedEl = getCardEl('maint-autopilot-sched');
        const curApSched = (ap.enabled && ap.schedule) ? String(ap.schedule).trim() : 'off';
        if (apSchedEl && isUserEdited(apSchedEl)) {
          const initAp = apSchedEl.hasAttribute('data-initial-val') ? String(apSchedEl.dataset.initialVal || '').trim() : curApSched;
          const nextAp = String(apSchedEl.value || 'off').trim();
          if (nextAp && nextAp !== initAp) {
            markItem({
              kind: 'cron',
              key: 'autopilot.sh',
              value: nextAp,
              prevValue: curApSched,
              el: apSchedEl,
              cardId: cid,
              priority: 6,
              exec: () => window.setCronJobSchedule?.('autopilot.sh', nextAp)
            });
          }
        }
        const loadEl = getCardEl('set-LOAD_THRESHOLD', '#maint-input-load-thr');
        const lossEl = getCardEl('set-MAX_LOSS_PCT', '#maint-input-max-loss');
        const rttEl = getCardEl('set-MAX_RTT_MS', '#maint-input-max-rtt');
        const todEl = getCardEl('set-TOD_ROTATION_SCHEDULE');
        const pinEl = getCardEl('maint-standby-pin-input');
        const curLoad = String(ap.load_threshold ?? state.settings?.load_threshold ?? (COCKPIT_DEFAULTS.LOAD_THRESHOLD ?? 80));
        const curLoss = String(ap.max_loss_pct ?? state.settings?.advanced?.max_loss_pct ?? state.settings?.max_loss_pct ?? (COCKPIT_DEFAULTS.MAX_LOSS_PCT ?? 40));
        const curRtt = String(ap.max_rtt_ms ?? state.settings?.advanced?.max_rtt_ms ?? state.settings?.max_rtt_ms ?? (COCKPIT_DEFAULTS.MAX_RTT_MS ?? 450));
        const rawTod = String(state.settings?.tod_rotation_schedule ?? ap.tod_rotation_schedule ?? '').trim();
        const curTod = rawTod.toLowerCase() === 'off' ? '' : rawTod;
        addSettingIfDirty('LOAD_THRESHOLD', loadEl, curLoad, cid);
        addSettingIfDirty('MAX_LOSS_PCT', lossEl, curLoss, cid);
        addSettingIfDirty('MAX_RTT_MS', rttEl, curRtt, cid);
        if (todEl && isUserEdited(todEl)) {
          const nextTod = todEl.value.trim().toLowerCase() === 'off' ? '' : todEl.value.trim();
          if (nextTod !== curTod) {
            const v = nextTod || 'off';
            markItem({
              kind: 'setting',
              key: 'TOD_ROTATION_SCHEDULE',
              value: v,
              prevValue: curTod || 'off',
              el: todEl,
              cardId: cid,
              priority: 6,
              exec: () => runApply('TOD_ROTATION_SCHEDULE', v)
            });
          }
        }
        const origPin = (state.maintenance?.standby?.pin_target || '').trim();
        const sbSelEl = getCardEl('maint-standby-select') || getCardEl('maint-standby-conf-select');
        const nextSb = sbSelEl ? String(sbSelEl.value || '__auto__').trim() : '';
        const initSb = sbSelEl && sbSelEl.hasAttribute('data-initial-val') ? String(sbSelEl.dataset.initialVal || '__auto__').trim() : '__auto__';
        const sbSelEdited = Boolean(sbSelEl && isUserEdited(sbSelEl) && nextSb && nextSb !== initSb);
        if (sbSelEdited && nextSb !== '__custom__') {
          if (nextSb === '__auto__') {
            markDirty(async () => {
              const prevTarget = String(state.maintenance?.standby?.pin_target || state.settings?.standby?.pin_target || '');
              const res = await callRpc('unpinStandby');
              if (res && res.status === 'ok') {
                if (state.cardPopup?.active && prevTarget) {
                  recordPopupUndo(`Re-pin Warm Standby to ${prevTarget}`, () => callRpc('pinStandby', { target: prevTarget }));
                }
                return true;
              }
              if (res?.status !== 'busy') showToast(res?.message || 'Could not unpin standby.', 'error');
              return false;
            }, { key: 'STANDBY_MODE', label: 'Warm Standby Mode (Auto-Follow)', cardId: cid, el: sbSelEl });
          } else {
            markDirty(async () => {
              const prevSb = state.maintenance?.standby || state.settings?.standby || {};
              const wasPinned = Boolean(prevSb.pinned);
              const prevTarget = String(prevSb.pin_target || '');
              const res = await callRpc('pinStandby', { target: nextSb, ip: '', pubkey: '', port: '' });
              if (res && res.status === 'ok') {
                if (state.cardPopup?.active) {
                  recordPopupUndo('Revert Warm Standby Pin', () =>
                    wasPinned && prevTarget ? callRpc('pinStandby', { target: prevTarget }) : callRpc('unpinStandby')
                  );
                }
                return true;
              }
              if (res?.status !== 'busy') showToast(res?.message || 'Could not pin standby target.', 'error');
              return false;
            }, { key: 'STANDBY_MODE', label: 'Warm Standby Target', cardId: cid, el: sbSelEl });
          }
        } else if ((sbSelEdited && nextSb === '__custom__') || (pinEl && isUserEdited(pinEl) && pinEl.value.trim() && pinEl.value.trim() !== origPin)) {
          markItem({
            kind: 'rpc',
            key: 'STANDBY_PIN',
            value: pinEl?.value.trim() || '',
            prevValue: origPin,
            label: 'Warm Standby Pin',
            el: pinEl || sbSelEl,
            cardId: cid,
            priority: 6
          });
        }
      }
    } else if (cid === 'settings-report-cleanup') {
      const S = (state.settings && state.settings.status === 'ok') ? state.settings : {};
      const D = state.debugRecorder?.data || {};
      const curSched = String(S.report_cleanup_days || D.report_cleanup_days || '7d').toLowerCase();
      addSettingIfDirty('REPORT_CLEANUP_DAYS', getCardEl('set-REPORT_CLEANUP_DAYS'), curSched, cid, { lower: true });
    } else if (cid === 'software-updates') {
      const auEl = getCardEl('select-autoupdate-mode-software-updates') || cardScope?.querySelector('select[id^="select-autoupdate-mode-"]');
      if (auEl && isUserEdited(auEl)) {
        const origAu = state.updateInfo?.auto_update ? '1' : '0';
        const nextAu = String(auEl.value ?? '').trim();
        if ((nextAu === '1' || nextAu === '0') && nextAu !== origAu) {
          markDirty(async () => {
            const enabled = nextAu === '1';
            let res = null;
            try {
              res = await callRpc('setAutoUpdate', { enabled });
            } catch (_) {
              res = await callRpc('setSetting', { key: 'AUTO_UPDATE', value: nextAu });
            }
            if (res && (res.status === 'ok' || res.auto_update !== undefined)) {
              if (state.cardPopup?.active) {
                const prevEnabled = origAu === '1';
                recordPopupUndo('Revert Software Update Mode', () =>
                  callRpc('setAutoUpdate', { enabled: prevEnabled }).catch(() => callRpc('setSetting', { key: 'AUTO_UPDATE', value: origAu }))
                );
              }
              if (state.updateInfo) state.updateInfo.auto_update = enabled;
              if (state.wizard) state.wizard.autoUpdate = enabled;
              if (state.settings && typeof state.settings === 'object') state.settings.auto_update = enabled;
              updateVersionBadgesUI?.();
              return true;
            }
            if (res?.status !== 'busy') showToast(res?.message || 'Could not update Auto-Update setting.', 'error');
            return false;
          }, { key: 'AUTO_UPDATE', label: 'Software Update Mode', cardId: cid, el: auEl });
        }
      }
      const advEl = getCardEl('select-advisories-enabled-software-updates') || cardScope?.querySelector('select[id^="select-advisories-enabled-"]');
      if (advEl && isUserEdited(advEl)) {
        const origAdv = (state.updateInfo?.advisories_enabled !== false && state.status?.advisories_enabled !== false && state.settings?.advisories_enabled !== false) ? '1' : '0';
        const nextAdv = String(advEl.value ?? '').trim();
        if ((nextAdv === '1' || nextAdv === '0') && nextAdv !== origAdv) {
          markDirty(async () => {
            const enabled = nextAdv === '1';
            const res = await callRpc('setSetting', { key: 'ADVISORIES_ENABLED', value: nextAdv });
            if (res && res.status === 'ok') {
              if (state.cardPopup?.active) {
                recordPopupUndo('Revert Static Advisories Setting', () => callRpc('setSetting', { key: 'ADVISORIES_ENABLED', value: origAdv }));
              }
              if (state.updateInfo) state.updateInfo.advisories_enabled = enabled;
              if (state.status) {
                state.status.advisories_enabled = enabled;
                if (!enabled) state.status.active_advisories = [];
              }
              if (state.settings && typeof state.settings === 'object') state.settings.advisories_enabled = enabled;
              window.renderUserAdvisoriesBanner?.();
              return true;
            }
            if (res?.status !== 'busy') showToast(res?.message || 'Could not update Static Advisories setting.', 'error');
            return false;
          }, { key: 'ADVISORIES_ENABLED', label: 'Static Advisories', cardId: cid, el: advEl });
        }
      }
    } else if (cid === 'maint-cron') {
      if (state.maintenance?.loaded || state.cardPopup?.active || isFullPage) {
        const cr = state.maintenance?.cron || {};
        const jobs = Array.isArray(cr.jobs) ? cr.jobs : [];
        const cronSelectSpecs = [
          ['select-cron-buildcache', 'build_cache.sh', 'build_cache'],
          ['select-cron-syncairports', 'sync_airports.sh', 'sync_airports'],
          ['select-cron-usagetracker', 'usage_tracker.sh', 'usage_tracker'],
          ['select-cron-capsulesync', 'periodic-capsule-sync', 'periodic-capsule-sync']
        ];
        for (const [elId, jobName, matchSub] of cronSelectSpecs) {
          const selEl = getCardEl(elId);
          if (!selEl || selEl.disabled || !isUserEdited(selEl)) continue;
          const jobObj = jobs.find(j => j.command && j.command.includes(matchSub));
          const curSched = jobObj ? String(jobObj.schedule || '').trim() : 'off';
          const initSched = selEl.hasAttribute('data-initial-val') ? String(selEl.dataset.initialVal || '').trim() : curSched;
          const nextSched = String(selEl.value || 'off').trim();
          if (nextSched && nextSched !== initSched) {
            markItem({
              kind: 'cron',
              key: jobName,
              value: nextSched,
              prevValue: curSched,
              el: selEl,
              cardId: cid,
              priority: 6,
              exec: () => window.setCronJobSchedule?.(jobName, nextSched)
            });
          }
        }
        const modeEl = getCardEl('maint-fs-mode-pop') || getCardEl('maint-flight-sched-mode');
        const startEl = getCardEl('maint-fs-start-pop') || getCardEl('maint-flight-sched-start');
        const endEl = getCardEl('maint-fs-end-pop') || getCardEl('maint-flight-sched-end');
        if (modeEl && startEl && endEl && (isUserEdited(modeEl) || isUserEdited(startEl) || isUserEdited(endEl))) {
          const curMode = String(cr.flight_schedule_mode || state.settings?.flight_schedule_mode || state.settings?.FLIGHT_SCHEDULE_MODE || state.status?.flight_schedule_mode || 'off');
          const rawStart = parseInt(String(cr.flight_schedule_start ?? state.settings?.flight_schedule_start ?? state.settings?.FLIGHT_SCHEDULE_START ?? 22), 10);
          const rawEnd = parseInt(String(cr.flight_schedule_end ?? state.settings?.flight_schedule_end ?? state.settings?.FLIGHT_SCHEDULE_END ?? 6), 10);
          const curStart = String(Number.isFinite(rawStart) ? rawStart : 22);
          const curEnd = String(Number.isFinite(rawEnd) ? rawEnd : 6);
          if (String(modeEl.value) !== curMode || String(startEl.value) !== curStart || String(endEl.value) !== curEnd) {
            const mId = modeEl.id;
            const sId = startEl.id;
            const eId = endEl.id;
            markDirty(async () => {
              const res = await window.saveFlightScheduleUI?.(mId, sId, eId);
              return res !== false;
            }, { key: 'FLIGHT_SCHEDULE', label: 'Daily Flight Schedule Window', cardId: cid });
          }
        }
      }
    } else if (cid === 'notif-engine') {
      if (state.notifications?.loaded || state.notifications?._loadedOnce || state.cardPopup?.active) {
        const cfg = state.notifications?.config || {};
        const ntfyTop = getCardEl('notif-input-ntfy-topic') || getCardEl('notif-ntfy-topic');
        const ntfySrv = getCardEl('notif-input-ntfy-server') || getCardEl('notif-ntfy-server');
        const disc = getCardEl('notif-input-discord-webhook') || getCardEl('notif-discord-webhook');
        const tgTok = getCardEl('notif-input-tg-token') || getCardEl('notif-tg-token');
        const tgChat = getCardEl('notif-input-tg-chat') || getCardEl('notif-tg-chat');
        const smHost = getCardEl('notif-input-smtp-host') || getCardEl('notif-smtp-host');
        const smPort = getCardEl('notif-input-smtp-port') || getCardEl('notif-smtp-port');
        const smSec = getCardEl('notif-input-smtp-sec');
        const smFrom = getCardEl('notif-input-smtp-from') || getCardEl('notif-smtp-from');
        const smTo = getCardEl('notif-input-smtp-to') || getCardEl('notif-smtp-to');
        const smUser = getCardEl('notif-input-smtp-user');
        const smPass = getCardEl('notif-input-smtp-pass') || getCardEl('notif-smtp-pass');
        const genUrl = getCardEl('notif-input-generic-url') || getCardEl('notif-generic-url');
        const dmUrl = getCardEl('notif-input-deadman-url');
        const dmChk = getCardEl('notif-chk-deadman');
        const thrEl = getCardEl('notif-sel-throttle');
        const wdEl = getCardEl('notif-sel-wandown');
        const kaEl = getCardEl('notif-sel-keyage');
        const peerConnChk = getCardEl('notif-peer-connect-toggle');
        const peerChk = getCardEl('notif-chk-peer-enabled');
        const pNtfyTop = getCardEl('notif-input-peer-ntfy-topic');
        const pNtfySrv = getCardEl('notif-input-peer-ntfy-server');
        const pDisc = getCardEl('notif-input-peer-discord-webhook');
        const pTgTok = getCardEl('notif-input-peer-tg-token');
        const pTgChat = getCardEl('notif-input-peer-tg-chat');
        const pGenUrl = getCardEl('notif-input-peer-generic-url');
        const pSmtpTo = getCardEl('notif-input-peer-smtp-to');
        const pDmChk = getCardEl('notif-chk-peer-deadman');
        const pDmUrl = getCardEl('notif-input-peer-deadman-url');
        const dirty = Boolean(
          (ntfyTop && isUserEdited(ntfyTop) && ntfyTop.value.trim() !== String(cfg.ntfy_topic || '').trim()) ||
          (ntfySrv && isUserEdited(ntfySrv) && ntfySrv.value.trim() !== String(cfg.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER).trim()) ||
          (disc && isUserEdited(disc) && disc.value.trim() && !disc.value.includes('••••') && disc.value.trim() !== String(cfg.discord_webhook || '').trim()) ||
          (tgTok && isUserEdited(tgTok) && tgTok.value.trim() && !tgTok.value.includes('••••') && tgTok.value.trim() !== String(cfg.telegram_bot_token || '').trim()) ||
          (tgChat && isUserEdited(tgChat) && tgChat.value.trim() !== String(cfg.telegram_chat_id || '').trim()) ||
          (smHost && isUserEdited(smHost) && smHost.value.trim() !== String(cfg.smtp_host || '').trim()) ||
          (smPort && isUserEdited(smPort) && String(smPort.value).trim() !== String(cfg.smtp_port || (COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ?? 587))) ||
          (smSec && isUserEdited(smSec) && String(smSec.value) !== String(cfg.smtp_security || 'starttls')) ||
          (smFrom && isUserEdited(smFrom) && smFrom.value.trim() !== String(cfg.smtp_from || '').trim()) ||
          (smTo && isUserEdited(smTo) && smTo.value.trim() !== String(cfg.smtp_to || '').trim()) ||
          (smUser && isUserEdited(smUser) && smUser.value.trim() !== String(cfg.smtp_user || '').trim()) ||
          (smPass && isUserEdited(smPass) && smPass.value.trim() && !smPass.value.includes('••••')) ||
          (genUrl && isUserEdited(genUrl) && genUrl.value.trim() !== String(cfg.generic_url || '').trim()) ||
          (dmUrl && isUserEdited(dmUrl) && dmUrl.value.trim() !== String(cfg.deadman_url || '').trim()) ||
          (dmChk && isUserEdited(dmChk) && Boolean(dmChk.checked) !== Boolean(cfg.deadman_enabled)) ||
          (thrEl && isUserEdited(thrEl) && String(thrEl.value) !== String(cfg.throttle_minutes ?? (COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN ?? 30))) ||
          (wdEl && isUserEdited(wdEl) && String(wdEl.value) !== String(cfg.wan_down_threshold_min ?? (COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN ?? 10))) ||
          (kaEl && isUserEdited(kaEl) && String(kaEl.value) !== String(cfg.key_age_days ?? (COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS ?? 60))) ||
          (peerConnChk && isUserEdited(peerConnChk) && Boolean(peerConnChk.checked) !== Boolean(cfg.notify_peer_connect)) ||
          (peerChk && isUserEdited(peerChk) && Boolean(peerChk.checked) !== Boolean(cfg.peer_enabled)) ||
          (pNtfyTop && isUserEdited(pNtfyTop) && pNtfyTop.value.trim() !== String(cfg.peer_ntfy_topic || '').trim()) ||
          (pNtfySrv && isUserEdited(pNtfySrv) && pNtfySrv.value.trim() !== String(cfg.peer_ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER).trim()) ||
          (pDisc && isUserEdited(pDisc) && pDisc.value.trim() && !pDisc.value.includes('••••')) ||
          (pTgTok && isUserEdited(pTgTok) && pTgTok.value.trim() && !pTgTok.value.includes('••••')) ||
          (pTgChat && isUserEdited(pTgChat) && pTgChat.value.trim() !== String(cfg.peer_telegram_chat_id || '').trim()) ||
          (pGenUrl && isUserEdited(pGenUrl) && pGenUrl.value.trim() !== String(cfg.peer_generic_url || '').trim()) ||
          (pSmtpTo && isUserEdited(pSmtpTo) && pSmtpTo.value.trim() !== String(cfg.peer_smtp_to || '').trim()) ||
          (pDmChk && isUserEdited(pDmChk) && Boolean(pDmChk.checked) !== Boolean(cfg.peer_deadman_enabled)) ||
          (pDmUrl && isUserEdited(pDmUrl) && pDmUrl.value.trim() !== String(cfg.peer_deadman_url || '').trim())
        );
        if (dirty) markDirty(() => saveNotificationConfig(), { key: 'NOTIFICATIONS', label: 'Notification Settings', cardId: cid });
      }
    } else if (cid === 'server-hangar') {
      const nmEl = getCardEl('new-client-name');
      const subEl = getCardEl('new-client-subnet');
      const nm = (isUserEdited(nmEl) ? nmEl?.value.trim() : '') || '';
      const sub = (isUserEdited(subEl) ? subEl?.value.trim() : '') || '';
      if (nm || sub) {
        markDirty(async () => {
          if (typeof window.addServerClient === 'function') await window.addServerClient();
          return true;
        }, { key: 'SERVER_CLIENT_ADD', label: 'Client Device', cardId: cid });
      }
    } else if (cid === 'diag-support-debug') {
      const codeEl = getCardEl('support-debug-code-input');
      const code = (isUserEdited(codeEl) ? codeEl?.value.trim() : '') || '';
      if (code) markDirty(() => startSupportDebugTrace('diag-support-debug'), { key: 'SUPPORT_TRACE', label: 'Support Debug Trace', cardId: cid });
    } else if (cid === 'ovpn-engine') {
      const uEl = getCardEl('ovpn-vault-user');
      const pEl = getCardEl('ovpn-vault-pass');
      const u = (isUserEdited(uEl) ? uEl?.value.trim() : '') || '';
      const p = (isUserEdited(pEl) ? pEl?.value.trim() : '') || '';
      if (u || p) markDirty(() => saveOvpnVaultCreds(), { key: 'OVPN_CREDS', label: 'OpenVPN® Credentials', cardId: cid });
      const liveProto = String(state.ovpn?.protocol || state.status?.tunnel_protocol || 'wireguard');
      const liveFb = Boolean(state.ovpn?.stealth_fallback || state.status?.ovpn_stealth_fallback);
      const ovDraft = state._ovpnDraft || {};
      const selEl = getCardEl('ovpn-select-protocol');
      const nextProto = ovDraft.protocol !== undefined
        ? String(ovDraft.protocol)
        : (selEl && !selEl.disabled && isUserEdited(selEl) ? String(selEl.value || liveProto) : liveProto);
      const nextFb = ovDraft.stealthFallback !== undefined ? Boolean(ovDraft.stealthFallback) : liveFb;
      if (nextProto !== liveProto || nextFb !== liveFb) {
        markItem({
          kind: 'rpc',
          key: 'TUNNEL_PROTOCOL',
          label: 'Tunnel Protocol & Stealth Failover',
          value: nextProto,
          stealthFallback: nextFb,
          prevValue: liveProto,
          prevFallback: liveFb,
          el: selEl || null,
          cardId: cid,
          priority: getStagedPriority('TUNNEL_PROTOCOL'),
          exec: () => (typeof window.setTunnelProtocolMode === 'function' ? window.setTunnelProtocolMode(nextProto, nextFb) : callRpc('setTunnelProtocol', { protocol: nextProto, stealth_fallback: nextFb ? '1' : '0' }))
        });
      }
    }
  }

  // Strict B-02 Dependency Order:
  // 1. PROVIDER -> 2. SERVER_GROUP -> 3. GATE_SELECT -> 4. TUNNEL_PROTOCOL -> 5. KILL_SWITCH -> 6. All others
  const sortedItems = items.slice().sort((a, b) => (a.priority - b.priority) || (a.orderIdx - b.orderIdx));

  return {
    isDirty,
    count: sortedItems.length,
    items: sortedItems,
    actions: sortedItems.map(i => i.exec).filter(fn => typeof fn === 'function'),
    async commitAll({ forceSaveFormCards = false } = {}) {
      if (forceSaveFormCards && sortedItems.length === 0) {
        if (normCardId === 'server-remote-guard') return Boolean(await saveRemoteGuardUI());
        if (normCardId === 'server-profile-cfg') return Boolean(await saveServerConfig());
        if (normCardId === 'notif-engine') return Boolean(await saveNotificationConfig());
      }
      for (const item of sortedItems) {
        if (typeof item.exec !== 'function') continue;
        const ok = await item.exec();
        if (!ok) return false;
      }
      return true;
    }
  };
}
window.collectDirtyCardMutations = collectDirtyCardMutations;

export function updatePopupStagedBadge(cardId = state.cardPopup?.cardId, popupEl = null) {
  if (!state.cardPopup?.active) return 0;
  const scope = popupEl || document.getElementById('card-popup-modal') || document.getElementById('card-popup-backdrop');
  if (!scope) return 0;
  const cid = cardId || state.cardPopup.cardId || '';
  const undoCount = Array.isArray(state.cardPopup.undoStack) ? state.cardPopup.undoStack.length : 0;
  const dirtyCount = cid ? (collectDirtyCardMutations(cid, scope).count || 0) : 0;
  const total = undoCount + dirtyCount;
  let badge = scope.querySelector('#card-popup-staged-badge');
  if (total <= 0) {
    badge?.remove();
    return 0;
  }
  const label = `${total} CHANGE${total === 1 ? '' : 'S'} STAGED`;
  if (badge) {
    badge.textContent = label;
    return total;
  }
  const headerRow = scope.querySelector('.card-popup-header .u-flex-center-wrap');
  if (headerRow) {
    badge = document.createElement('span');
    badge.id = 'card-popup-staged-badge';
    badge.className = 'badge-warn';
    badge.style.fontSize = '10px';
    badge.textContent = label;
    headerRow.appendChild(badge);
  }
  return total;
}
window.updatePopupStagedBadge = updatePopupStagedBadge;

export async function commitStagedMutations(cardId, scopeRoot = null, { isPopup = false } = {}) {
  const _preMainScrollEl = document.querySelector('.main-content');
  const _preDocScrollEl = document.scrollingElement || document.documentElement;
  const _savedMainScrollTop = _preMainScrollEl ? _preMainScrollEl.scrollTop : 0;
  const _savedDocScrollTop = _preDocScrollEl ? _preDocScrollEl.scrollTop : (window.scrollY || window.pageYOffset || 0);
  const normCardId = normalizeBatchCardId(cardId);
  const meta = CARD_POPUP_META[normCardId] || {};
  const mutations = collectDirtyCardMutations(normCardId, scopeRoot);
  const items = mutations.items || [];

  if (items.length === 0) {
    if (isPopup && (normCardId === 'server-remote-guard' || normCardId === 'server-profile-cfg' || normCardId === 'notif-engine')) {
      showFlightProgressModal(
        `Saving ${meta.title || 'Configuration'}...`,
        'Validating settings & updating router configuration — please wait...',
        80,
        { isPopupClose: true }
      );
      try {
        const ok = await mutations.commitAll({ forceSaveFormCards: true });
        if (!ok) {
          hideFlightProgressModal();
          return false;
        }
        hideFlightProgressModal();
        await finishAndCloseCardPopup();
        return true;
      } catch (e) {
        hideFlightProgressModal();
        showToast('Could not complete save: ' + e.message, 'error');
        return false;
      }
    }
    if (isPopup) {
      await finishAndCloseCardPopup({ skipRefresh: true });
    }
    return true;
  }

  // 1. Validate ALL dirty inputs BEFORE firing any router RPC (zero partial saves)
  for (const item of items) {
    if (item.kind === 'setting' || (item.kind === 'rpc' && item.key === 'STANDBY_PIN')) {
      const v = validateStagedItem(item);
      if (!v.ok) {
        hideFlightProgressModal();
        return false;
      }
      item.cleanValue = v.value;
    } else {
      item.cleanValue = item.value;
    }
  }

  const prevConnected = Boolean(state.status?.connected);
  const prevProv = String(state.settings?.provider || state.status?.provider || '').toLowerCase();
  const providerItem = items.find(i => i.kind === 'setting' && i.key === 'PROVIDER');
  const gateItem = items.find(i => i.kind === 'rpc' && i.key === 'GATE_SELECT');
  const hasProviderChange = Boolean(providerItem && String(providerItem.cleanValue).toLowerCase() !== prevProv);
  const nextProv = providerItem ? String(providerItem.cleanValue).toLowerCase() : prevProv;
  const gateChangedToCustom = Boolean(gateItem && gateItem.cleanValue === 'custom');

  // 2. Single pre-flight confirmation checks (Away Mode, low-level routing, Provider vault/profile readiness)
  const awayAffected = items.filter(i => BATCH_AWAY_MODE_KEYS.has(i.key));
  if (awayAffected.length > 0 && window.isAwayModeActive?.()) {
    const labels = awayAffected.map(i => i.label).join(', ');
    const awayOk = await window.confirmAwayModeChange?.(
      `Update ${awayAffected.length === 1 ? labels : `${awayAffected.length} Router Settings`}`,
      `Changing ${labels} while Away Mode is active will reconfigure tunnel, routing, or firewall rules on the router.`
    );
    if (!awayOk) return false;
  }

  const lowLevelAffected = items.filter(i => i.kind === 'setting' && BATCH_LOW_LEVEL_ROUTING_KEYS.has(i.key));
  if (lowLevelAffected.length > 0) {
    const summary = lowLevelAffected.map(i => `${i.key} (${i.cleanValue || 'default'})`).join(', ');
    const routeOk = await showCockpitConfirm(
      `Apply low-level routing/interface override for ${summary}?\n\nIncorrect gateway, interface, or AllowedIPs values can disrupt VPN or WAN routing until reverted.`,
      { title: `⚙️ Confirm Routing Override`, confirmText: 'Apply Changes', danger: true }
    );
    if (!routeOk) return false;
  }

  if (hasProviderChange) {
    const ready = await ensureProviderReadyForBatchSwitch(nextProv, prevProv);
    if (!ready) return false;
  }

  // 3. ONE unified progress modal for the entire dependency-ordered batch
  const n = items.length;
  const progressTitle = n === 1
    ? `Saving ${items[0].label}...`
    : `Saving ${n} Configuration Changes...`;
  showFlightProgressModal(
    progressTitle,
    n === 1
      ? `Updating ${items[0].label} on router & verifying live state — please wait...`
      : `Applying ${n} changes in safe dependency order — please wait...`,
    isPopup ? 80 : 120,
    isPopup ? { isPopupClose: true } : undefined
  );

  let savedCount = 0;
  let singleSuccessMsg = '';
  let errMsg = '';
  let shouldWaitGateSync = false;
  let gateSyncTargetDisp = '';
  let gateSyncTargetVal = '';
  const prevHost = state.status?.hostname || '';
  const prevEp = state.status?.endpoint || '';
  const prevPubkey = state.status?.pubkey || '';
  const wasConnWg = Boolean(state.status?.connected && !state.status?.ovpn_active);

  try {
    for (const item of items) {
      if (item.kind === 'setting') {
        const key = item.key === 'PERSISTENT_KEEPALIVE' ? 'KEEPALIVE' : item.key;
        const cleanValue = String(item.cleanValue ?? '');
        const res = await callRpc('setSetting', { key, value: cleanValue });
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || `Could not save ${item.label}.`;
          break;
        }
        savedCount++;
        if (n === 1) singleSuccessMsg = res.message || `✓ Saved ${item.label}.`;
        if (isPopup && state.cardPopup?.active && item.prevValue !== undefined && item.prevValue !== null && String(item.prevValue) !== cleanValue) {
          recordPopupUndo(`Revert ${key}`, () => callRpc('setSetting', { key, value: String(item.prevValue) }));
        }
        applyOptimisticSettingState(key, cleanValue, res, prevConnected);
      } else if (item.kind === 'rpc' && item.key === 'GATE_SELECT') {
        const mode = String(item.cleanValue || '');
        const res = await callRpc('setGateSelect', { mode, skip_sync: hasProviderChange });
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || 'Could not change Gate Select mode.';
          break;
        }
        savedCount++;
        if (n === 1) singleSuccessMsg = res.message || `Gate Select Mode updated to ${res.gate_select_display || mode}.`;
        if (isPopup && state.cardPopup?.active && item.prevValue !== undefined && item.prevValue !== res.gate_select) {
          recordPopupUndo(`Revert Gate Select Mode to ${item.prevValue}`, () => callRpc('setGateSelect', { mode: item.prevValue }));
        }
        if (state.status) {
          state.status.gate_select = res.gate_select;
          if (res.gate_select_display) state.status.gate_select_display = res.gate_select_display;
          if (res.provider) state.status.provider = res.provider;
        }
        if (state.settings && typeof state.settings === 'object') {
          state.settings.gate_select = res.gate_select;
          if (res.gate_select_display) state.settings.gate_select_display = res.gate_select_display;
          if (res.provider) state.settings.provider = res.provider;
        }
        const effProv = String(res.provider || state.status?.provider || state.settings?.provider || '').toLowerCase();
        const isAutoProv = Boolean(effProv && !['custom', 'manual', 'static'].includes(effProv));
        if (!hasProviderChange && wasConnWg && isAutoProv && (res.gate_select === 'pool' || res.gate_select === 'server') && (res.syncing === true || (res.syncing !== false && item.prevValue !== res.gate_select))) {
          shouldWaitGateSync = true;
          gateSyncTargetDisp = res.gate_select_display || mode;
          gateSyncTargetVal = res.gate_select;
        }
      } else if (item.kind === 'rpc' && item.key === 'TUNNEL_PROTOCOL') {
        const nextProto = String(item.cleanValue || '');
        const nextFallback = item.stealthFallback !== undefined
          ? Boolean(item.stealthFallback)
          : Boolean(state.ovpn?.stealth_fallback || state.status?.ovpn_stealth_fallback);
        const prevFb = item.prevFallback !== undefined ? Boolean(item.prevFallback) : nextFallback;
        const wasOvpnToWg = Boolean(String(item.prevValue || '').startsWith('openvpn') && (nextProto === 'wireguard' || nextProto === 'wg' || nextProto === 'amneziawg' || nextProto === 'awg'));
        const wasConn = Boolean(state.status?.connected || state.status?.ovpn_active || state.ovpn?.active);
        const res = await callRpc('setTunnelProtocol', { protocol: nextProto, stealth_fallback: nextFallback ? '1' : '0' });
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || 'Could not update tunnel protocol.';
          break;
        }
        savedCount++;
        const protoLabel = (res.protocol || nextProto) === 'wireguard' ? 'WireGuard®' : (res.protocol || nextProto);
        if (n === 1) singleSuccessMsg = res.message || `Tunnel protocol updated to ${protoLabel}.`;
        if (state.ovpn) {
          state.ovpn.protocol = res.protocol || nextProto;
          state.ovpn.stealth_fallback = Boolean(res.stealth_fallback);
        }
        if (state.status) {
          state.status.tunnel_protocol = res.protocol || nextProto;
          state.status.ovpn_stealth_fallback = Boolean(res.stealth_fallback);
        }
        if ((res.reconnecting || res.activating || (wasConn && nextProto !== item.prevValue)) && typeof window.waitForRouterOperationComplete === 'function') {
          await window.waitForRouterOperationComplete({
            expectConnected: (wasOvpnToWg && wasConn) ? true : undefined,
            minWaitMs: 600,
            maxWaitMs: (wasOvpnToWg && wasConn) ? 20000 : 15000,
            idleUnlockPolls: (wasOvpnToWg && wasConn) ? 6 : 8
          });
        }
        if (isPopup && state.cardPopup?.active && ((item.prevValue && item.prevValue !== (res.protocol || nextProto)) || prevFb !== Boolean(res.stealth_fallback))) {
          recordPopupUndo(`Revert Tunnel Protocol to ${item.prevValue || nextProto}`, () => callRpc('setTunnelProtocol', { protocol: item.prevValue || nextProto, stealth_fallback: prevFb ? '1' : '0' }));
        }
      } else if (item.kind === 'rpc' && item.key === 'WAN_UPLINK') {
        const iface = String(item.cleanValue || 'auto');
        const res = await callRpc('setWanUplink', { interface: iface });
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || 'Could not switch WAN uplink interface.';
          break;
        }
        savedCount++;
        const bound = res.interface || iface;
        if (n === 1) singleSuccessMsg = res.message || `📱 Upstream WAN interface set to ${bound}.`;
        if (state.status) state.status.wan_interface = bound;
        if (state.settings) {
          state.settings.wan_interface = bound;
          state.settings.WAN_INTERFACE = bound;
        }
        if (isPopup && state.cardPopup?.active && item.prevValue && item.prevValue !== bound) {
          recordPopupUndo(`Revert WAN Uplink to ${item.prevValue}`, () => callRpc('setWanUplink', { interface: item.prevValue }));
        }
      } else if (item.kind === 'rpc' && item.key === 'STANDBY_PIN') {
        const clean = String(item.cleanValue || '');
        const prevSb = state.maintenance?.standby || state.settings?.standby || {};
        const wasPinned = Boolean(prevSb.pinned);
        const prevTarget = String(prevSb.pin_target || '');
        const res = await callRpc('pinStandby', { target: clean, ip: '', pubkey: '', port: '' });
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || 'Could not pin standby target.';
          break;
        }
        savedCount++;
        if (n === 1) singleSuccessMsg = res.message || `📌 Pinned ${res.host || clean} as Warm Standby!`;
        if (isPopup && state.cardPopup?.active) {
          recordPopupUndo('Revert Warm Standby Pin', () =>
            wasPinned && prevTarget ? callRpc('pinStandby', { target: prevTarget }) : callRpc('unpinStandby')
          );
        }
      } else if (item.kind === 'cron') {
        const job = item.key;
        const schedule = String(item.cleanValue || 'off');
        let res = await callRpc('setCronSchedule', { job, schedule });
        if (res && res.status === 'error' && job.endsWith('.sh')) {
          res = await callRpc('setCronSchedule', { job: job.replace(/\.sh$/, ''), schedule });
        }
        if (!res || res.status !== 'ok') {
          if (res?.status !== 'busy') errMsg = res?.message || `Could not update ${item.label}.`;
          break;
        }
        savedCount++;
        if (n === 1) singleSuccessMsg = res.message || `Updated ${item.label}.`;
        if (isPopup && state.cardPopup?.active && item.prevValue !== undefined && item.prevValue !== schedule) {
          recordPopupUndo(`Revert Cron Schedule for ${job}`, () => callRpc('setCronSchedule', { job, schedule: item.prevValue }));
        }
      } else if (typeof item.exec === 'function') {
        const ok = await item.exec();
        if (!ok) {
          break;
        }
        savedCount++;
        if (n === 1) singleSuccessMsg = `✓ Saved ${item.label}.`;
      }
    }

    if (shouldWaitGateSync && typeof window.waitForRouterOperationComplete === 'function') {
      await window.waitForRouterOperationComplete({
        expectConnected: true,
        requirePeerChange: true,
        prevHost,
        prevEndpoint: prevEp,
        prevPubkey,
        minWaitMs: 1200,
        maxWaitMs: 16000,
        idleUnlockPolls: 4,
        busySubtext: `Switching active tunnel gateway to ${gateSyncTargetDisp} & verifying handshake — please wait...`
      });
    }

    if (savedCount > 0) {
      const refreshTasks = [
        callRpc('getSettings').then(sRes => {
          if (sRes && sRes.status === 'ok') {
            state.settings = sRes;
            window.reconcileServerDiscreetAndStealthState?.(sRes, { allowRender: false });
          }
        }).catch(() => null),
        refreshTelemetry({ force: true })
      ];
      if (state.currentRoute && state.currentRoute !== 'cockpit') {
        refreshTasks.push(fetchRouteData(state.currentRoute, { silent: true }).catch(() => null));
      }
      if (isPopup && (normCardId === 'maint-autopilot' || normCardId === 'maint-cron') && state.currentRoute !== 'maintenance') {
        refreshTasks.push(fetchRouteData('maintenance', { silent: true }).catch(() => null));
      }
      await Promise.all(refreshTasks);
    }

    hideFlightProgressModal();

    if (errMsg || savedCount < n) {
      if (errMsg) showToast(savedCount > 0 ? `Saved ${savedCount} of ${n} changes before stopping: ${errMsg}` : errMsg, 'error');
      return false;
    }

    if (typeof window.clearStagedStateForCard === 'function') {
      window.clearStagedStateForCard(normCardId);
    }
    if (isPopup) {
      await finishAndCloseCardPopup({ skipRefresh: true });
    }
    const _curMainEl = document.querySelector('.main-content');
    const _curDocEl = document.scrollingElement || document.documentElement;
    const _targetMainTop = (_curMainEl && _curMainEl.scrollTop > 0) ? _curMainEl.scrollTop : _savedMainScrollTop;
    const _targetDocTop = (_curDocEl && _curDocEl.scrollTop > 0)
      ? _curDocEl.scrollTop
      : ((window.scrollY || window.pageYOffset || 0) > 0 ? (window.scrollY || window.pageYOffset || 0) : _savedDocScrollTop);
    if (typeof window.renderApp === 'function') {
      window.renderApp();
    } else {
      renderContentArea();
    }
    if (!isPopup && (_targetMainTop > 0 || _targetDocTop > 0)) {
      const _restoreSavedScroll = () => {
        const mc = document.querySelector('.main-content');
        if (mc && _targetMainTop > 0) mc.scrollTop = _targetMainTop;
        const ds = document.scrollingElement || document.documentElement;
        if (ds && _targetDocTop > 0) ds.scrollTop = _targetDocTop;
        if (_targetDocTop > 0) window.scrollTo(0, _targetDocTop);
      };
      _restoreSavedScroll();
      requestAnimationFrame(() => {
        _restoreSavedScroll();
        requestAnimationFrame(_restoreSavedScroll);
      });
    }
    window.updateFullPageUnsavedBar?.();

    const toastMsg = savedCount === 1
      ? (singleSuccessMsg || `✓ Saved ${items[0].label}.`)
      : `✓ Saved ${savedCount} configuration changes.`;
    showToast(toastMsg, 'success');

    // Single end-of-batch follow-up prompt (never mid-batch!)
    if ((hasProviderChange && nextProv === 'custom') || (!hasProviderChange && gateChangedToCustom)) {
      await window.showStaticModeModal?.();
    } else if (hasProviderChange && nextProv !== 'custom' && nextProv !== 'static' && prevConnected && prevProv !== nextProv) {
      const provLabel = getProviderMeta(nextProv)?.name || nextProv.toUpperCase();
      const openDest = await showCockpitConfirm(
        `Preferred provider saved as ${provLabel}. Your current tunnel is still active so household traffic isn't interrupted — open Select Destination to pick a ${provLabel} gate now?`,
        { title: `🌐 Pick a ${provLabel} Destination?`, confirmText: '🌐 Open Destination Picker', cancelText: 'Keep Current Tunnel' }
      );
      if (openDest) {
        window.openCardPopup?.('servers-gate');
      }
    }
    return true;
  } catch (e) {
    hideFlightProgressModal();
    showToast('Could not complete save: ' + e.message, 'error');
    return false;
  }
}
window.commitStagedMutations = commitStagedMutations;

export async function finishAndCloseCardPopup({ skipRefresh = false } = {}) {
  if (!state.cardPopup?.active) return;
  const closingCardId = state.cardPopup.cardId || '';
  if (typeof window.clearStagedStateForCard === 'function') {
    window.clearStagedStateForCard(closingCardId);
  }
  const returnHelp = state.cardPopup.returnToHelpTopic || '';
  const returnQs = state.cardPopup.returnToQuickSetupId || '';
  const returnSpot = state.cardPopup.returnToSpotlight || null;
  state.cardPopup = {
    active: false,
    cardId: '',
    returnToHelpTopic: '',
    returnToQuickSetupId: '',
    returnToSpotlight: null,
    renderingPopup: false,
    loading: false,
    committing: false,
    cancelling: false,
    undoStack: []
  };
  if (returnSpot && !returnQs && !returnHelp) {
    state.interfaceSearchModal = returnSpot;
  }
  if (skipRefresh && !returnQs && !returnHelp && !returnSpot) {
    document.getElementById('card-popup-backdrop')?.remove();
    notifyPopupClosedComplete();
    return;
  }
  renderContentArea();
  notifyPopupClosedComplete();
  if (!skipRefresh) {
    Promise.all([
      fetchRouteData(state.currentRoute, { silent: true }).catch(() => {}),
      state.currentRoute === 'quick-setup' && typeof window.ensureQuickSetupDataLoaded === 'function'
        ? window.ensureQuickSetupDataLoaded().catch(() => {})
        : Promise.resolve()
    ]).then(() => {
      renderContentArea();
    });
    refreshTelemetry();
  }
  if (returnQs && typeof window.openQuickSetupModal === 'function') {
    await window.openQuickSetupModal(returnQs);
  } else if (returnHelp && typeof window.showHelpModal === 'function') {
    await window.showHelpModal(returnHelp);
  } else if (returnSpot) {
    setTimeout(() => {
      const inp = document.getElementById('spotlight-interface-search-input');
      if (inp) {
        inp.focus();
        const len = inp.value.length;
        inp.setSelectionRange(len, len);
      }
    }, 20);
  }
}

export async function commitCardPopup() {
  if (!state.cardPopup?.active || state.cardPopup.committing || state.cardPopup.cancelling) return;
  const cardId = state.cardPopup.cardId;
  state.cardPopup.committing = true;
  try {
    const ok = await commitStagedMutations(cardId, document.getElementById('card-popup-modal'), { isPopup: true });
    if (!ok && state.cardPopup?.active) {
      state.cardPopup.committing = false;
    }
    return ok;
  } catch (e) {
    if (state.cardPopup) state.cardPopup.committing = false;
    hideFlightProgressModal();
    showToast('Could not complete save: ' + e.message, 'error');
    return false;
  } finally {
    notifyPopupClosedComplete();
  }
}
window.commitCardPopup = commitCardPopup;

export function hasDirtyInputsInCard(cardId) {
  return collectDirtyCardMutations(cardId).isDirty;
}
window.hasDirtyInputsInCard = hasDirtyInputsInCard;

export async function commitDirtyCard(cardId) {
  const mutations = collectDirtyCardMutations(cardId);
  return mutations.isDirty ? await mutations.commitAll() : true;
}
window.commitDirtyCard = commitDirtyCard;

const ROUTE_CARD_IDS = {
  'settings': ['settings-core', 'settings-card-network', 'settings-card-shield', 'settings-card-stealth', 'settings-card-appearance', 'settings-advanced', 'settings-aliases', 'settings-portforward', 'settings-dns-race', 'settings-report-cleanup'],
  'notifications': ['notif-engine'],
  'server-mode': ['server-remote-guard', 'server-profile-cfg', 'server-hangar', 'ovpn-engine'],
  'split-tunnel': ['split-devices', 'split-domains'],
  'maintenance': ['maint-autopilot', 'maint-cron', 'software-updates'],
  'diagnostics': ['diag-support-debug'],
  'configs': ['ovpn-engine']
};

export async function checkUnsavedBeforeRouteChange() {
  // 1. Check active Card Help Modal note
  if (state.helpModal) {
    const txtArea = document.getElementById('modal-note-text');
    const isModified = !txtArea || !txtArea.hasAttribute('data-initial-val') || (typeof window.isControlModifiedByUser === 'function' ? window.isControlModifiedByUser(txtArea) : true);
    const currentText = txtArea ? txtArea.value : '';
    const savedText = state.modalNote?.text || '';
    const topic = state.modalNote?.topic || state.helpModal || '';
    if (isModified && topic && currentText.trim() !== savedText.trim()) {
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in your Card Help note ("${topic}").\n\nWould you like to save your note before leaving, or continue without saving?`,
        {
          title: '📝 Unsaved Card Help Note',
          confirmText: '💾 Save Note & Continue',
          cancelText: 'Don\'t Save & Continue',
          danger: false
        }
      );
      if (shouldSave && typeof window.saveModalNote === 'function') {
        const savedOk = await window.saveModalNote();
        if (savedOk === false) return false;
      }
    }
    state.helpModal = null;
  }

  // 2. Check active In-Place Card Popup
  if (state.cardPopup?.active) {
    const cardId = state.cardPopup.cardId;
    const meta = CARD_POPUP_META[cardId] || {};
    const undoStack = (state.cardPopup.undoStack || []).slice();
    if (hasDirtyInputsInCard(cardId) || undoStack.length > 0) {
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in "${meta.title || cardId}".\n\nWould you like to save your changes before leaving, or continue without saving?`,
        {
          title: '📝 Unsaved Popup Changes',
          confirmText: '💾 Save & Continue',
          cancelText: 'Don\'t Save & Continue',
          danger: false
        }
      );
      if (shouldSave) {
        const ok = await commitDirtyCard(cardId);
        if (!ok) return false;
      } else if (undoStack.length > 0) {
        for (let i = undoStack.length - 1; i >= 0; i--) {
          try {
            await undoStack[i].undoFn();
          } catch (e) {}
        }
      }
    }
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
    document.getElementById('card-popup-backdrop')?.remove();
  }

  // 3. Check Pilot's Logbook & Notes (#/notes)
  if (state.currentRoute === 'notes' && typeof window.checkUnsavedLogbookNote === 'function') {
    const ok = await window.checkUnsavedLogbookNote();
    if (!ok) return false;
  }

  // 4. Check Knowledge Base & Help (#/help) personal note
  if (state.currentRoute === 'help') {
    const ed = document.getElementById('doc-note-editor');
    const isModified = !ed || !ed.hasAttribute('data-initial-val') || (typeof window.isControlModifiedByUser === 'function' ? window.isControlModifiedByUser(ed) : true);
    const curDocNote = ed ? ed.value : (state.docNoteContent || '');
    const savedDocNote = state.docNoteContent || '';
    if (isModified && curDocNote.trim() !== savedDocNote.trim()) {
      const topic = state.selectedWebDocTopic || 'quick-start';
      const shouldSave = await showCockpitConfirm(
        `You have unsaved changes in your personal note for "${topic}".\n\nWould you like to save your note before leaving, or continue without saving?`,
        {
          title: '📝 Unsaved Help Note',
          confirmText: '💾 Save Note & Continue',
          cancelText: 'Don\'t Save & Continue',
          danger: false
        }
      );
      if (shouldSave && typeof window.saveDocNote === 'function') {
        await window.saveDocNote();
      } else {
        if (ed) ed.value = savedDocNote;
      }
    }
  }

  // 5. Check any dirty cards on the current route
  const routeCards = ROUTE_CARD_IDS[state.currentRoute] || [];
  const dirtyCards = routeCards.filter(cid => hasDirtyInputsInCard(cid));
  if (dirtyCards.length > 0) {
    const titles = dirtyCards.map(cid => CARD_POPUP_META[cid]?.title || cid);
    const shouldSave = await showCockpitConfirm(
      `You have unsaved changes in:\n• ${titles.join('\n• ')}\n\nWould you like to save your changes before leaving this screen, or continue without saving?`,
      {
        title: '📝 Unsaved Changes on This Screen',
        confirmText: '💾 Save & Continue',
        cancelText: 'Don\'t Save & Continue',
        danger: false
      }
    );
    if (shouldSave) {
      for (const cid of dirtyCards) {
        const ok = await commitDirtyCard(cid);
        if (!ok) return false;
      }
    }
  }

  return true;
}
window.checkUnsavedBeforeRouteChange = checkUnsavedBeforeRouteChange;

window.finishAndCloseCardPopup = finishAndCloseCardPopup;
export async function cancelCardPopup(opts = {}) {
  if (!state.cardPopup?.active || state.cardPopup.cancelling) return;
  const cardId = state.cardPopup.cardId;
  const meta = CARD_POPUP_META[cardId] || {};
  if (meta.actionOnly) {
    await finishAndCloseCardPopup();
    notifyPopupClosedComplete();
    return;
  }
  if (!opts.skipUnsavedPrompt && hasDirtyInputsInCard(cardId)) {
    const shouldSave = await showCockpitConfirm(
      `You have unsaved changes in "${meta.title || cardId}".\n\nWould you like to save your changes before closing, or discard them?`,
      {
        title: `📝 Unsaved Changes in ${meta.title || 'Popup'}`,
        confirmText: '💾 Save & Close',
        cancelText: 'Discard & Close',
        danger: false
      }
    );
    if (shouldSave) {
      await commitCardPopup();
      return;
    }
  }
  const undoStack = (state.cardPopup.undoStack || []).slice();
  if (undoStack.length === 0) {
    await finishAndCloseCardPopup({ skipRefresh: true });
    return;
  }

  state.cardPopup.cancelling = true;
  state._localBgActionUntil = Math.max(state._localBgActionUntil || 0, Date.now() + 18000);
  renderContentArea();
  showFlightProgressModal(
    'Reverting Staged Changes...',
    'Restoring previous router settings — please wait...',
    80,
    { isPopupClose: true }
  );

  try {
    // Coalesce duplicate undo keys so repeated toggles of the same setting revert once to the earliest prevVal
    const seenUndoKeys = new Set();
    const dedupedUndo = [];
    for (let i = 0; i < undoStack.length; i++) {
      const entry = undoStack[i];
      if (!entry || typeof entry.undoFn !== 'function') continue;
      const rawLabel = String(entry.label || '').trim();
      const undoKey = /^Revert\b/i.test(rawLabel)
        ? rawLabel.replace(/\s+to\s+.+$/i, '').toLowerCase()
        : (rawLabel || `__idx_${i}`);
      if (seenUndoKeys.has(undoKey)) continue;
      seenUndoKeys.add(undoKey);
      dedupedUndo.push(entry);
    }

    let revertedCount = 0;
    for (let i = dedupedUndo.length - 1; i >= 0; i--) {
      try {
        await dedupedUndo[i].undoFn();
        revertedCount++;
      } catch (e) {}
    }

    if (revertedCount > 0) {
      showToast(`↩️ Cancelled & reverted ${revertedCount} change${revertedCount === 1 ? '' : 's'} to previous settings.`, 'info');
    }
    await finishAndCloseCardPopup();
  } finally {
    if (state.cardPopup) state.cardPopup.cancelling = false;
    notifyPopupClosedComplete();
  }
}
window.cancelCardPopup = cancelCardPopup;

export function renderCardPopupBody(cardId) {
  if (cardId === 'software-updates') return renderSoftwareUpdatesCard('software-updates', true);
  if (cardId === 'settings-report-cleanup') return renderReportCleanupCard('settings-report-cleanup', true);
  if (cardId === 'settings-workload') return renderWorkloadOptimizerCard('settings-workload', true);
  if (cardId === 'settings-mtu') return renderMtuProbeCard('settings-mtu', true);
  if (cardId === 'settings-dns-race') return renderDnsRaceCard('settings-dns-race', true);
  if (cardId === 'settings-advanced') return renderAdvancedSettingsCard(true);
  if (cardId === 'diag-support-debug') return renderSupportDebugCard('diag-support-debug', true);
  if (cardId === 'ovpn-engine') return renderOvpnEngineCard('ovpn-engine', true);

  if (
    cardId === 'settings-core' ||
    cardId === 'settings-card-network' ||
    cardId === 'settings-card-shield' ||
    cardId === 'settings-card-stealth' ||
    cardId === 'settings-card-appearance'
  ) {
    return `
      <div class="card u-mb-0" >
        ${settingsRowsHtml(true, cardId)}
      </div>
    `;
  }

  if (cardId === 'maint-firewall') return renderMaintFirewallCard({ inPopup: true });
  if (cardId === 'maint-repair') return renderMaintRepairCard({ inPopup: true });
  if (cardId === 'settings-aliases') return renderSettingsAliasesCard({ inPopup: true });
  if (cardId === 'settings-portforward') return renderSettingsPortForwardCard({ inPopup: true });
  if (cardId === 'settings-vault') return renderSettingsVaultCard({ inPopup: true });
  if (cardId === 'server-remote-guard') return renderServerRemoteGuardCard({ inPopup: true });
  if (cardId === 'server-profile-cfg') return renderServerProfileCfgCard({ inPopup: true });
  if (cardId === 'split-interfaces') return renderSplitInterfacesCard({ inPopup: true });
  if (cardId === 'maint-autopilot') return renderMaintAutopilotCard({ inPopup: true });
  if (cardId === 'maint-cron') return renderMaintCronCard({ inPopup: true });

  const renderSplitPopupSwitcher = (activeId) => `
    <div style="display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 14px; padding-bottom: 12px; border-bottom: 1px solid var(--border-subtle);">
      <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('split-presets')" style="font-size: 12px; font-weight: 800; padding: 6px 14px; ${activeId === 'split-presets' ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--accent-cyan);'}">🌳 App &amp; Service Bypass Tree</button>
      <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('split-domains')" style="font-size: 12px; font-weight: 800; padding: 6px 14px; ${activeId === 'split-domains' ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--accent-cyan);'}">🔀 Custom Domains &amp; Probe (${(state.splitTunnel?.domains || []).length})</button>
    </div>
  `;

  if (cardId === 'split-presets') {
    return renderBypassTreePopupContent(renderSplitPopupSwitcher('split-presets'), { inPopup: true });
  }
  if (cardId === 'split-domains') {
    return renderSplitDomainsCard({ inPopup: true, switcherHtml: renderSplitPopupSwitcher('split-domains') });
  }
  if (cardId === 'split-devices') {
    return `<div class="card" style="margin-bottom: 0; padding: 18px 20px;">${renderSplitDevicesCoreSection({ compact: true })}</div>`;
  }
  if (cardId === 'notif-engine') {
    return `<div class="card" style="margin-bottom: 0; padding: 18px 20px;">${renderNotifEngineCoreSection({ compact: true })}</div>`;
  }
  if (cardId === 'speedtest-main') {
    return `<div class="card" style="margin-bottom: 0; text-align: center; padding: 24px 18px;">${renderSpeedtestCoreSection({ compact: true })}</div>`;
  }
  if (cardId === 'speedtest-bottleneck') {
    return renderBottleneckCard('speedtest-bottleneck', true);
  }
  if (cardId === 'leak-audit') {
    const isRunning = Boolean(state.leakTest?.running);
    const hasRes = Boolean(state.leakTest?.result);
    return `
      <div class="card" style="margin-bottom: 0; padding: 16px 18px;">
        <div style="display: flex; justify-content: flex-end; align-items: center; margin-bottom: 12px; flex-wrap: wrap; gap: 8px;">
          <button id="btn-run-leaktest" type="button" class="hud-toggle-btn btn-save-setting btn-sm" ${isRunning ? 'disabled' : ''}>
            ${isRunning ? '⏳ Auditing...' : (hasRes ? '🛡️ Re-Run Audit' : '🛡️ Run Audit')}
          </button>
        </div>
        ${renderLeakAuditCoreSection({ compact: true })}
      </div>
    `;
  }
  if (cardId === 'diag-usage') {
    const u = state.usage;
    if (!u || !u.today) {
      return '<div class="card" style="padding: 20px; text-align: center; color: var(--text-dim);">Collecting RAM bandwidth accounting telemetry...</div>';
    }
    const isRamOnly = u.ram_only !== false;
    const resetDay = Number(u.billing_reset_day ?? state.settings?.billing_reset_day ?? 1);
    return `
      <div class="card" style="margin-bottom: 0; padding: 18px 20px;">
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px; flex-wrap: wrap; gap: 8px;">
          <div>
            <strong style="font-size: 14px; color: var(--text-main);">📈 Session &amp; Monthly Bandwidth Accounting (${isRamOnly ? 'RAM-Only' : 'Persistent Cap Ledger'})</strong>
            <div class="u-text-115-muted">${isRamOnly ? 'Zero flash wear — tracks total tunnel download (↓) and upload (↑); counters reset on router reboot' : `Persisted across reboots for monthly data-cap tracking (billing cycle resets Day ${escapeHtml(String(resetDay))})`}</div>
          </div>
          <div class="u-flex-wrap-gap8">
            <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.openCardPopup('speedtest-main')">⚡ Open Speedometer</button>
            <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.openCardPopup('maint-cron')" title="Configure background sampling interval in Scheduled Maintenance">⏰ Sampling Interval</button>
            <button id="btn-reset-usage" class="hud-toggle-btn btn-muted btn-sm">🔄 Reset Counters</button>
          </div>
        </div>
        ${renderDiagUsageSummaryGrid(u, { compact: true })}
        ${typeof window.renderDiagUsageChartsHtml === 'function' ? window.renderDiagUsageChartsHtml(u, { compact: true }) : ''}
      </div>
    `;
  }
  if (cardId === 'backup-main') {
    const backupsCount = Array.isArray(state.backups) ? state.backups.length : 0;
    return `
      <div class="card" style="margin-bottom: 0; padding: 18px 20px;">
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; flex-wrap: wrap; gap: 8px;">
          <div>
            <strong style="font-size: 13.5px; color: var(--text-main);">💾 Saved Snapshots (${backupsCount})</strong>
            <div class="u-text-115-muted">Create a new snapshot or upload an existing .tar.gz / .enc archive</div>
          </div>
          <div class="u-flex-wrap-gap8">
            ${typeof window.openTravelCapsuleFromBackupUI === 'function' ? `<button type="button" class="hud-toggle-btn btn-warning btn-sm" onclick="window.openTravelCapsuleFromBackupUI?.()" style="font-weight: 800;" title="Create a self-contained AES-256 encrypted Travel &amp; Privacy Capsule">🧳 Travel &amp; Privacy Capsule</button>` : ''}
            <input type="file" id="backup-upload-input" accept=".tar.gz,.tgz,.bak,.enc,.bin" style="display: none;">
            <button id="btn-upload-backup" type="button" class="hud-toggle-btn btn-save-setting btn-sm" title="Upload a standard (.tar.gz) or passphrase-encrypted (.tar.gz.enc / sys-gateway-diag.bin) snapshot archive">📤 Upload Snapshot</button>
            <button id="btn-create-backup" type="button" class="hud-toggle-btn btn-primary btn-sm">💾 Create Snapshot</button>
          </div>
        </div>
        ${renderBackupCoreSection({ compact: true })}
      </div>
    `;
  }
  if (cardId === 'servers-gate') {
    const curProv = String((state.currentRoute === 'setup' ? state.wizard?.provider : (state.settings?.provider || state.status?.provider)) || '').toLowerCase();
    const isCustomMode = ['custom', 'manual', 'static'].includes(curProv) || (state.currentRoute !== 'setup' && state.status?.gate_select === 'custom');
    const { cityToAirport, userAliasEntries, isCityMatchedInCountry, filtered, directCityMatches, missingCityHint } = buildDestinationCatalogView(state.destSearchQuery);
    const normTok = (v) => String(v || '').trim().normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[\s_]+/g, '-');
    const rawQ = String(state.destSearchQuery || '').trim().toLowerCase();
    const isoQuery = rawQ === 'uk' ? 'gb' : rawQ;
    const _genericLocs = ['connected', 'direct wan (native)', 'native wan (direct)', 'unavailable', 'unknown', 'none'];
    const _isHostLike = (val) => /^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/i.test(String(val || '').trim());
    const _isConnOrWizard = state.currentRoute === 'setup' || Boolean(state.status?.connected);
    const _rawCitySrc = _isConnOrWizard
      ? String((state.currentRoute === 'setup' ? state.wizard?.city : (state.status?.city || state.status?.location)) || '').trim()
      : '';
    const _rawLocParts = _rawCitySrc.split(',').map(p => p.trim()).filter(Boolean);
    const _cityBeforeComma = _rawLocParts[0] ? _rawLocParts[0].replace(/\s*\([A-Za-z]{2}\)\s*$/, '').trim() : '';
    const _ccFromLoc = (_rawCitySrc.match(/\(([A-Za-z]{2})\)\s*$/)?.[1] || (_rawLocParts.length > 1 && _rawLocParts[_rawLocParts.length - 1].length === 2 ? _rawLocParts[_rawLocParts.length - 1] : '')).toLowerCase();
    const rawActiveCity = (_genericLocs.includes(_cityBeforeComma.toLowerCase()) || _isHostLike(_cityBeforeComma)) ? '' : _cityBeforeComma;
    const activeCityParts = rawActiveCity.split(':');
    const curSelCity = normTok(activeCityParts[0] || '');
    const curSelCc = String(activeCityParts[1] || _ccFromLoc || state.status?.country_code || state.status?.country || '').trim().toLowerCase();
    const curSelFull = (curSelCity && curSelCc) ? `${curSelCity}:${curSelCc}` : curSelCity;
    const provBadgeHtml = window.renderProviderContextBadge?.(curProv, { compact: true }) || '';
    return `
      <div class="card" style="margin-bottom: 0; padding: 18px 20px;">
        ${provBadgeHtml ? `<div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: 12px;">${provBadgeHtml}</div>` : ''}
        ${isCustomMode ? `
          <div style="margin-bottom: 14px; padding: 12px 16px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.35); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div style="font-size: 12px; color: var(--text-main);">
              📁 <strong>Static / Custom Config Mode Active:</strong> You are currently using custom <code>.conf</code> / <code>.ovpn</code> profiles. Manage your static profile files in Config Files, or pick a provider destination below.
            </div>
            <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.expandCardPopupToFullPage('configs')">📁 Open Config Files</button>
          </div>
        ` : ''}
        <div style="display: flex; gap: 8px; margin-bottom: ${(directCityMatches.length > 0 || missingCityHint) ? '10px' : '14px'}; align-items: stretch;">
          <input type="text" id="popup-dest-search-input" class="cockpit-input" placeholder="🔍 Search by Country (US, GB, CA), City, 3-Letter Airport Code (CLT, ATL, LHR), or Alias..." value="${escapeHtml(state.destSearchQuery || '')}" style="flex: 1;">
          ${state.destSearchQuery ? `<button type="button" class="hud-toggle-btn btn-danger" onclick="state.destSearchQuery=''; window.renderContentArea();" style="padding: 0 14px;">✕ Clear</button>` : ''}
        </div>
        ${directCityMatches.length > 0 ? `
          <div id="popup-dest-direct-matches" style="padding: 9px 12px; margin-bottom: 12px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.10); border: 1.5px solid var(--accent-cyan); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span style="font-size: 11px; font-weight: 800; color: var(--accent-cyan); text-transform: uppercase; letter-spacing: 0.4px; margin-right: 4px;">
              🎯 Direct Match — Click to Fly:
            </span>
            ${directCityMatches.slice(0, 8).map(m => {
              const cityTarget = `${m.city}:${m.countryCode}`;
              const mCityNorm = normTok(m.city);
              const mCcLower = String(m.countryCode || '').toLowerCase();
              const isDirectActive = Boolean(curSelCity && (curSelFull.includes(':') ? (`${mCityNorm}:${mCcLower}` === curSelFull) : (curSelCity === mCityNorm)));
              const niceCity = m.city.replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
              return `
                <button type="button" class="hud-toggle-btn btn-popup-pick-city" data-city="${escapeHtml(cityTarget)}" style="font-size: 12px; padding: 5px 11px; ${isDirectActive ? 'background: rgba(16, 185, 129, 0.2); border: 1.5px solid var(--status-emerald); color: var(--status-emerald); font-weight: 800;' : 'background: rgba(0, 180, 216, 0.24); border: 1.5px solid var(--accent-cyan); color: var(--accent-cyan); font-weight: 800;'}"${isDirectActive ? ' title="Currently active VPN city"' : ''}>
                  ${isDirectActive ? '✓ ' : '📍 '}${escapeHtml(niceCity)} (${escapeHtml(m.countryCode)})${m.iata ? ` <span style="font-family: var(--font-mono); font-size: 10.5px; opacity: 0.85;">[${escapeHtml(m.iata)}]</span>` : ''}${m.aliasName ? ` <span style="font-family: var(--font-mono); font-size: 10px; color: var(--status-emerald);">🏷️ ${escapeHtml(m.aliasName)}</span>` : ''}
                </button>
              `;
            }).join('')}
          </div>
        ` : ''}
        ${missingCityHint ? `
          <div id="popup-dest-missing-city-hint" style="padding: 9px 12px; margin-bottom: 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); color: var(--status-amber); font-size: 12px; line-height: 1.45;">
            ⚠️ ${escapeHtml(missingCityHint)}
          </div>
        ` : ''}
        ${(() => {
          const aliasList = Array.isArray(userAliasEntries) ? userAliasEntries : [];
          const rawRecent = Array.isArray(state.recentDestinations) ? state.recentDestinations : [];
          const seenRec = new Set();
          const recentChips = rawRecent.filter(rec => {
            const cleanRec = String(rec || '').split(';')[0].split('^')[0].trim();
            if (!cleanRec) return false;
            const parts = cleanRec.split(':');
            const rCity = (parts[0] || '').trim();
            const rCc = (parts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
            const key = rCc ? `${normTok(rCity)}:${rCc}` : normTok(rCity);
            if (!key || seenRec.has(key)) return false;
            seenRec.add(key);
            return true;
          }).slice(0, 6);
          if (aliasList.length === 0 && recentChips.length === 0) return '';
          return `
            <div style="display: flex; flex-direction: column; gap: 8px; margin-bottom: 12px; padding: 10px 12px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
              ${recentChips.length > 0 ? `
                <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                  <span style="font-size: 10.5px; font-weight: 800; color: var(--text-dim); text-transform: uppercase; letter-spacing: 0.4px;">🕓 Recent:</span>
                  ${recentChips.map(rec => {
                    const cleanRec = String(rec || '').split(';')[0].split('^')[0].trim();
                    const parts = cleanRec.split(':');
                    const rCity = (parts[0] || '').trim();
                    const rCc = (parts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
                    const rawTarget = rCc ? `${rCity}:${rCc}` : rCity;
                    const iata = rCc ? (cityToAirport[`${rCity.toLowerCase()}:${rCc.toLowerCase()}`] || '') : '';
                    const niceCity = rCity.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
                    const lbl = rCc ? `${niceCity} (${rCc})${iata ? ` [${iata}]` : ''}` : niceCity;
                    return `<button type="button" class="hud-toggle-btn btn-popup-pick-city" data-city="${escapeHtml(rawTarget)}" style="font-size: 11.5px; padding: 4px 10px; background: rgba(0, 180, 216, 0.1); border-color: rgba(0, 180, 216, 0.35); color: var(--text-main);">🕓 ${escapeHtml(lbl)}</button>`;
                  }).join('')}
                </div>
              ` : ''}
              ${aliasList.length > 0 ? `
                <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                  <span style="font-size: 10.5px; font-weight: 800; color: var(--text-dim); text-transform: uppercase; letter-spacing: 0.4px;">🏷️ Aliases:</span>
                  ${aliasList.slice(0, 8).map(([alName, alTarget]) => {
                    const [alCity, alCc] = String(alTarget || '').split(':');
                    const niceCity = (alCity || '').replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
                    return `<button type="button" class="hud-toggle-btn btn-popup-pick-city" data-city="${escapeHtml(alTarget)}" style="font-size: 11.5px; padding: 4px 10px; background: rgba(16, 185, 129, 0.12); border-color: rgba(16, 185, 129, 0.38); color: var(--status-emerald); font-weight: 700;">🏷️ ${escapeHtml(alName)} → ${escapeHtml(niceCity)}${alCc ? ` (${escapeHtml(alCc.toUpperCase())})` : ''}</button>`;
                  }).join('')}
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="window.openCardPopup('settings-aliases')" style="font-size: 10.5px; padding: 3px 8px; color: var(--accent-cyan);">⚙️ Manage</button>
                </div>
              ` : ''}
            </div>
          `;
        })()}
        <div class="destinations-country-grid" style="padding-right: 4px;">
          ${filtered.length === 0 ? `<div class="card" style="grid-column: 1 / -1; color: var(--text-dim); padding: 18px;">${(!state.destinations || state.destinations.length === 0) ? (isCustomMode ? '📁 Static Config Mode is active. Click "Open Config Files" above to select or upload a .conf / .ovpn profile.' : (state.destinationsLoaded ? '⚠️ Destination cache is currently empty for this provider. Refresh your Server Cache from the full Select Destination page or verify provider credentials.' : '⏳ Loading live destinations from the router...')) : 'No destinations matched your search.'}</div>` : ''}
          ${(() => {
            const orderedFiltered = (!rawQ && curSelCc)
              ? filtered.slice().sort((a, b) => {
                  const aAct = String(a?.code || '').toLowerCase() === curSelCc;
                  const bAct = String(b?.code || '').toLowerCase() === curSelCc;
                  if (aAct !== bAct) return aAct ? -1 : 1;
                  return 0;
                })
              : filtered;
            return orderedFiltered.map(d => {
            const dCodeLower = String(d.code || '').toLowerCase();
            const dCodeUpper = String(d.code || '').toUpperCase();
            const dNameNorm = String(d.name || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
            const allCities = Array.isArray(d.cities) ? d.cities : [];
            const matchedCitiesInCountry = rawQ ? allCities.filter(c => isCityMatchedInCountry(c, dCodeLower)) : [];
            const isExactCountryQuery = Boolean(rawQ && (dCodeLower === rawQ || dCodeLower === isoQuery || dNameNorm === rawQ));
            const showOnlyMatchedCities = Boolean(rawQ && matchedCitiesInCountry.length > 0 && !isExactCountryQuery);
            const displayedCities = (showOnlyMatchedCities ? matchedCitiesInCountry : allCities).slice().sort((a, b) => {
              const aHit = isCityMatchedInCountry(a, dCodeLower) ? 1 : 0;
              const bHit = isCityMatchedInCountry(b, dCodeLower) ? 1 : 0;
              if (aHit !== bHit) return bHit - aHit;
              return String(a || '').localeCompare(String(b || ''));
            });
            return `
              <div class="card" style="padding: 13px 16px; background: var(--bg-surface-recessed);">
                <div style="display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px;">
                  <div>
                    <strong style="font-size: 14.5px; color: var(--text-main);">${escapeHtml(d.name)}</strong>
                    <span style="font-size: 10.5px; margin-left: 6px; padding: 2px 6px; background: rgba(0, 180, 216, 0.15); color: var(--accent-cyan); border-radius: 4px; font-family: var(--font-mono); font-weight: 700;">${escapeHtml(dCodeUpper)}</span>
                  </div>
                  <span class="u-text-xs-dim">${showOnlyMatchedCities ? `${displayedCities.length} of ${allCities.length}` : allCities.length} ${allCities.length === 1 ? 'City' : 'Cities'}</span>
                </div>
                <div style="padding-top: 8px; border-top: 1px solid var(--border-subtle); display: flex; gap: 6px; flex-wrap: wrap;">
                  ${displayedCities.map(c => {
                    const cLower = String(c || '').toLowerCase();
                    const cNorm = normTok(c);
                    const cityTarget = `${c}:${dCodeUpper}`;
                    const iata = cityToAirport[`${cLower}:${dCodeLower}`] || '';
                    const niceCity = String(c || '').replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
                    const isPicked = Boolean(curSelCity && (curSelFull.includes(':') ? (`${cNorm}:${dCodeLower}` === curSelFull) : (curSelCity === cNorm)));
                    const isMatched = isCityMatchedInCountry(c, dCodeLower);
                    return `
                      <button type="button" class="hud-toggle-btn btn-popup-pick-city" data-city="${escapeHtml(cityTarget)}" style="font-size: 12px; padding: 5px 11px; ${isPicked ? 'background: rgba(16, 185, 129, 0.2); border-color: var(--status-emerald); color: var(--status-emerald); font-weight: 800;' : (isMatched ? 'background: rgba(0, 180, 216, 0.22); border-color: var(--accent-cyan); color: var(--accent-cyan); font-weight: 800;' : '')}"${isPicked ? ' title="Currently active VPN city"' : ''}>
                        ${isPicked ? '✓ ' : '📍 '}${escapeHtml(niceCity)}${iata ? ` <span style="font-family: var(--font-mono); font-size: 10.5px; opacity: 0.85;">[${escapeHtml(iata)}]</span>` : ''}
                      </button>
                    `;
                  }).join('')}
                </div>
              </div>
            `;
          }).join('');
          })()}
        </div>
      </div>
    `;
  }

  return '<div class="card">Card unavailable.</div>';
}
window.renderPopupCardContent = renderCardPopupBody;

export function bindCardPopupEvents(cardId) {
  const modal = document.getElementById('card-popup-backdrop') || document;
  if (
    cardId === 'settings-core' ||
    cardId === 'settings-card-network' ||
    cardId === 'settings-card-shield' ||
    cardId === 'settings-card-stealth' ||
    cardId === 'settings-card-appearance' ||
    cardId === 'settings-advanced'
  ) {
    bindSettingsHandlers(modal);
    window.enhanceLedDeviceControl?.(modal);
  }
  if (cardId === 'servers-gate') {
    const searchInp = modal.querySelector('#popup-dest-search-input');
    if (searchInp) {
      bindDebouncedSearchInput(searchInp, {
        key: 'popup-dest-search-input',
        stateField: 'destSearchQuery',
        delayMs: 120,
        resolveInput: () => getActiveEl('popup-dest-search-input')
      });
    }
    const _closeServersGatePopup = (opts = {}) => {
      state.cardPopup = {
        active: false,
        cardId: '',
        focusSelector: '',
        returnToHelpTopic: '',
        returnToQuickSetupId: '',
        returnToSpotlight: null,
        renderingPopup: false,
        loading: false,
        committing: false,
        cancelling: false,
        undoStack: []
      };
      if (!opts.skipRender) renderContentArea();
      notifyPopupClosedComplete();
    };
    modal.querySelectorAll('.btn-popup-pick-city').forEach(btn => {
      btn.addEventListener('click', async () => {
        const chosen = btn.getAttribute('data-city');
        if (!chosen) return;
        if (state.currentRoute === 'setup') {
          state.wizard.city = chosen;
          _closeServersGatePopup();
        } else if (state.status?.gate_select === 'manual') {
          _closeServersGatePopup();
          if (state.currentRoute !== 'servers') {
            await window.navigate?.('servers');
          }
          if (state.currentRoute === 'servers' && typeof window.handleCityClick === 'function') {
            await window.handleCityClick(chosen);
          }
        } else {
          const fn = typeof window.handleCityClick === 'function' ? window.handleCityClick : window.switchDestination;
          if (typeof fn === 'function') {
            const prevPopup = state.cardPopup;
            _closeServersGatePopup({ skipRender: true });
            const res = await fn(chosen);
            if (res === false) {
              state.cardPopup = prevPopup;
              renderContentArea();
            }
          } else {
            _closeServersGatePopup();
          }
        }
      });
    });
  }
  if (cardId === 'maint-firewall') bindMaintFirewallCardEvents(modal);
  if (cardId === 'maint-repair') bindMaintRepairCardEvents(modal);
  if (cardId === 'settings-aliases') bindSettingsAliasesCardEvents(modal);
  if (cardId === 'settings-portforward') bindSettingsPortForwardCardEvents(modal);
  if (cardId === 'server-remote-guard') bindServerRemoteGuardCardEvents(modal);
  if (cardId === 'server-profile-cfg') bindServerProfileCfgCardEvents(modal);
  if (cardId === 'split-devices') bindSplitDevicesCardEvents(modal);
  if (cardId === 'split-interfaces') bindSplitInterfacesCardEvents(modal);
  if (cardId === 'split-presets') {
    syncBypassTreeCheckboxes(modal);
    modal.querySelectorAll('.btn-preset-add').forEach(btn =>
      btn.addEventListener('click', () => addServicePreset(btn.getAttribute('data-preset')))
    );
  }
  if (cardId === 'split-domains') bindSplitDomainsCardEvents(modal);
  if (cardId === 'maint-autopilot') bindMaintAutopilotCardEvents(modal);
  if (cardId === 'maint-cron') bindMaintCronCardEvents(modal);
  if (cardId === 'notif-engine') bindNotifEngineCardEvents(modal);
  if (cardId === 'leak-audit') bindLeakAuditCardEvents(modal);
  if (cardId === 'diag-usage') bindDiagUsageCardEvents(modal);
  if (cardId === 'backup-main') bindBackupCardEvents(modal);
}

export function hasDirtyPopupInputs() {
  if (!state.cardPopup?.active) return false;
  const cardId = state.cardPopup.cardId;
  const hasUndo = Boolean(state.cardPopup.undoStack && state.cardPopup.undoStack.length > 0);
  const hasDirtyFields = cardId ? hasDirtyInputsInCard(cardId) : false;
  return Boolean(hasUndo || hasDirtyFields);
}
window.hasDirtyPopupInputs = hasDirtyPopupInputs;

const POPUP_TO_FULLPAGE_DOM_ID = Object.freeze({
  'settings-workload': 'diag-workload',
  'settings-mtu': 'diag-mtu',
  'settings-dns-race': 'diag-dns-race',
  'qs-provider-wizard': 'card-qs-provider-wizard',
  'leak-audit': 'leak-audit-card',
  'speedtest-bottleneck': 'speedtest-bottleneck'
});

export async function expandCardPopupToFullPage(route, cardId = '') {
  if (hasDirtyPopupInputs()) {
    const ok = await (window.uiConfirm || window.showCockpitConfirm)(
      'You have unsaved changes in this popup. Discard changes and navigate to the full page?',
      { title: 'Unsaved Changes', confirmText: 'Discard & Navigate', danger: true }
    );
    if (!ok) return;
    const undoStack = (state.cardPopup?.undoStack || []).slice();
    if (undoStack.length > 0) {
      let revertedCount = 0;
      for (let i = undoStack.length - 1; i >= 0; i--) {
        try {
          await undoStack[i].undoFn();
          revertedCount++;
        } catch (e) {}
      }
      if (revertedCount > 0) {
        showToast(`↩️ Reverted ${revertedCount} staged change${revertedCount === 1 ? '' : 's'}.`, 'info');
      }
    }
  }
  const effectiveCardId = cardId || state.cardPopup?.cardId || '';
  const targetDomId = effectiveCardId ? (POPUP_TO_FULLPAGE_DOM_ID[effectiveCardId] || effectiveCardId) : '';
  state.cardPopup = { active: false, cardId: null, loading: false, committing: false, cancelling: false, undoStack: [] };
  document.getElementById('card-popup-backdrop')?.remove();

  if (route && state.routeSection && Object.prototype.hasOwnProperty.call(state.routeSection, route)) {
    state.routeSection[route] = 'all';
  }
  if (targetDomId) {
    setCardOpen(targetDomId, true, false);
    if (effectiveCardId && effectiveCardId !== targetDomId) {
      setCardOpen(effectiveCardId, true, false);
    }
    if (effectiveCardId === 'maint-autopilot' || targetDomId === 'maint-autopilot') {
      setCardOpen('maint-watchdog-group', true, false);
    }
    if (effectiveCardId === 'server-remote-guard' || effectiveCardId === 'server-profile-cfg') {
      setCardOpen('server-hangar', true, false);
    }
  }

  await window.navigate(route);

  if (targetDomId) {
    const scrollAndPulse = () => {
      const targetEl = document.getElementById(targetDomId) || document.querySelector(`[data-card-id="${targetDomId}"]`);
      if (!targetEl) return false;
      targetEl.scrollIntoView({ behavior: 'smooth', block: 'start' });
      targetEl.classList.remove('search-spotlight-target');
      void targetEl.offsetWidth;
      targetEl.classList.add('search-spotlight-target');
      setTimeout(() => targetEl.classList.remove('search-spotlight-target'), 2200);
      return true;
    };
    setTimeout(() => {
      if (!scrollAndPulse()) {
        setTimeout(scrollAndPulse, 180);
      }
    }, 80);
  }
}
window.expandCardPopupToFullPage = expandCardPopupToFullPage;

export function renderCardPopupModal(container) {
  if (!state.cardPopup?.active || !container) return;
  const cardId = state.cardPopup.cardId;
  const meta = CARD_POPUP_META[cardId] || { icon: '⚙️', title: 'Quick Card Editor', subtitle: 'Edit settings in place' };
  const undoCount = (state.cardPopup.undoStack || []).length;

  state.cardPopup.renderingPopup = true;
  const bodyHtml = state.cardPopup.loading
    ? `<div class="card" style="padding: 28px; text-align: center; color: var(--accent-cyan);">⏳ Loading ${escapeHtml(meta.title)}...</div>`
    : renderCardPopupBody(cardId);
  state.cardPopup.renderingPopup = false;

  const popupHtml = `
    <div id="card-popup-backdrop" class="cockpit-modal-backdrop" style="z-index: 1650;">
      <div id="card-popup-modal" class="cockpit-modal card-popup-modal" role="dialog" aria-modal="true">
        <div class="card-popup-header">
          <div>
            <div class="u-flex-center-wrap">
              <span style="font-size: 20px;">${meta.icon}</span>
              <span style="font-size: 16.5px; font-weight: 800; color: var(--text-main);">${escapeHtml(meta.title)}</span>
              <button type="button" class="card-help-btn" onclick="window.showHelpModal('${escapeJsAttr(meta.helpTopic || cardId)}')" title="Open Help for ${escapeHtml(meta.title)}">ℹ️ Help</button>
              ${renderRelatedMenuBtn(cardId)}
              ${meta.route && meta.route !== state.currentRoute ? `<button type="button" class="hud-toggle-btn card-fullpage-btn u-text-cyan" onclick="window.expandCardPopupToFullPage('${escapeJsAttr(meta.route)}', '${escapeJsAttr(cardId)}')" title="Switch to the full ${escapeHtml(getRouteTitle(meta.route))} page">↗️ Full Page</button>` : ''}
              ${undoCount > 0 ? `<span id="card-popup-staged-badge" class="badge-warn" style="font-size: 10px;">${undoCount} CHANGE${undoCount === 1 ? '' : 'S'} STAGED</span>` : ''}
            </div>
            <div class="u-card-sub">
              ${escapeHtml(meta.subtitle)}
            </div>
          </div>
          <button type="button" class="hud-toggle-btn modal-close-btn" onclick="${meta.actionOnly ? 'window.finishAndCloseCardPopup()' : 'window.cancelCardPopup()'}" title="Close (Esc)">✕</button>
        </div>
        <div id="card-popup-body-container" class="card-popup-body">
          ${bodyHtml}
        </div>
        <div class="card-popup-footer">
          <div class="u-text-115-dim">
            ${meta.actionOnly
              ? 'ℹ️ Actions in this panel run immediately or display live read-only telemetry.'
              : '🔒 All typed fields are validated before saving. Clicking <strong>Cancel</strong> rolls back any changes made in this popup.'}
          </div>
          <div style="display: flex; gap: 10px; align-items: center;">
            ${meta.actionOnly ? `
              <button type="button" class="hud-toggle-btn" onclick="window.finishAndCloseCardPopup()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 22px; box-shadow: 0 4px 16px var(--accent-cyan-glow);">
                ✓ Close
              </button>
            ` : `
              <button type="button" class="hud-toggle-btn" onclick="window.cancelCardPopup()" ${state.cardPopup.cancelling ? 'disabled' : ''} style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 800; padding: 9px 18px;">
                ${state.cardPopup.cancelling ? '⏳ Reverting...' : `✕ Cancel${undoCount > 0 ? ` (Revert ${undoCount})` : ''}`}
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.commitCardPopup()" ${state.cardPopup.committing ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 22px; box-shadow: 0 4px 16px var(--accent-cyan-glow);">
                ${state.cardPopup.committing ? '⏳ Validating & Saving...' : '✓ OK (Save & Close)'}
              </button>
            `}
          </div>
        </div>
      </div>
    </div>
  `;

  container.insertAdjacentHTML('beforeend', popupHtml);
  const popBackdrop = document.getElementById('card-popup-backdrop');
  bindFieldStateEditTracking(popBackdrop);
  bindCardPopupEvents(cardId);
  if (!state.cardPopup.loading) {
    notifyPopupRenderComplete();
  }
}

export function bindFieldStateEditTracking(backdropEl) {
  if (!backdropEl || backdropEl._fieldStateBound) return;
  backdropEl._fieldStateBound = true;
  const onFieldEdit = (e) => {
    const t = e.target;
    if (!t || !['INPUT', 'SELECT', 'TEXTAREA'].includes(t.tagName)) return;
    if (t.type === 'file') return;
    if (t.tagName === 'SELECT' && t.hasAttribute('data-initial-val')) {
      const isDirty = syncSelectDirtyElement(t);
      const grp = t.closest('.form-group, .setting-row, .card-row');
      if (grp) {
        grp.classList.toggle('field-state-pending', isDirty);
        if (isDirty) {
          grp.classList.remove('field-state-recommended', 'field-state-will-change');
        }
      }
      updatePopupStagedBadge();
      return;
    }
    const hasInit = t.hasAttribute('data-initial-val');
    const isDirty = !hasInit || (t.type === 'checkbox' ? (t.checked ? '1' : '0') : String(t.value ?? '').trim()) !== String(t.dataset.initialVal ?? '').trim();
    if (isDirty) {
      t.classList.remove('input-companion-inactive');
      t.classList.add('input-unsaved');
    } else {
      t.classList.remove('input-unsaved');
    }
    const grp = t.closest('.form-group, .setting-row, .card-row');
    if (grp) {
      if (isDirty) {
        grp.classList.remove('field-state-recommended', 'field-state-will-change');
        grp.classList.add('field-state-pending');
      } else {
        grp.classList.remove('field-state-pending');
      }
    }
    updatePopupStagedBadge();
  };
  backdropEl.addEventListener('input', onFieldEdit);
  backdropEl.addEventListener('change', onFieldEdit);
}
window.bindFieldStateEditTracking = bindFieldStateEditTracking;


function getClientQrPorts(srv = state.server) {
  const s = srv || {};
  const srvPort = Number(s.port) || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821);
  const fbPort = Number(s.remote_guard?.fallback_port ?? (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443));
  const targetFbPort = fbPort > 0 ? fbPort : (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
  const ovpnTcpPort = Number(s.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
  const ovpnUdpPort = Number(s.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
  return { srvPort, fbPort, targetFbPort, ovpnTcpPort, ovpnUdpPort };
}

function getClientConfDownloadSuffix(fmt, srv = state.server) {
  const { targetFbPort, ovpnTcpPort, ovpnUdpPort } = getClientQrPorts(srv);
  if (fmt === 'awg') return '-amneziawg.conf';
  if (fmt === 'wg_443') return `-udp${targetFbPort}.conf`;
  if (fmt === 'wg_split') return '-split.conf';
  if (fmt === 'wg_split_443') return `-split-udp${targetFbPort}.conf`;
  if (fmt === 'ovpn_tcp') return `-tcp${ovpnTcpPort}.ovpn`;
  if (fmt === 'ovpn_udp') return `-udp${ovpnUdpPort}.ovpn`;
  return '.conf';
}

function renderClientQrFormatTabsAndWarning(peerName, curFmt, mode = 'single') {
  const s = state.server || {};
  const { srvPort, fbPort, targetFbPort, ovpnTcpPort, ovpnUdpPort } = getClientQrPorts(s);
  const awgInstalled = Boolean(state.status?.amnezia_installed);
  const wgSrvOn = Boolean(s.active || state.status?.wg_server_active);
  const ovpnSrvOn = Boolean(s.ovpn_server_active || state.status?.ovpn_server_active);
  const rgOn = Boolean(s.remote_guard?.enabled || state.status?.remote_guard_enabled);
  const switchFn = mode === 'all' ? 'window.selectAllClientsQrPeer' : 'window.switchClientConfFormat';
  const safePeer = escapeJsAttr(peerName || '');
  let doorBannerHtml = '';
  if ((curFmt === 'ovpn_tcp' || curFmt === 'ovpn_udp') && !ovpnSrvOn) {
    doorBannerHtml = `
      <div style="margin-bottom: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1.5px solid rgba(245, 158, 11, 0.5); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <span style="font-size: 12px; color: var(--status-amber); font-weight: 700;">⚠️ OpenVPN® Travel Listener (:${ovpnTcpPort} / :${ovpnUdpPort}) is currently OFF — start it so peers can connect with this <code>.ovpn</code> profile.</span>
        <button type="button" class="hud-toggle-btn btn-sm" onclick="window.toggleOvpnTravelServerUI?.()" style="background: var(--status-amber); color: var(--accent-contrast-text, #040914); font-weight: 800; white-space: nowrap;">▶️ Start OpenVPN® Listener</button>
      </div>
    `;
  } else if ((curFmt === 'wg_443' || curFmt === 'wg_split_443') && (!wgSrvOn || !rgOn || fbPort <= 0)) {
    const needsBoth = !wgSrvOn && (!rgOn || fbPort <= 0);
    const warnMsg = !wgSrvOn
      ? `Inbound Server for WireGuard®${(!rgOn || fbPort <= 0) ? ` and Stealth UDP :${targetFbPort} listener` : ''} ${needsBoth ? 'are' : 'is'} currently OFF.`
      : `Away Mode Stealth UDP :${targetFbPort} fallback redirect is currently OFF.`;
    const actOnClick = needsBoth
      ? `(async()=>{if(window.toggleServer && (await window.toggleServer()) === true && window.saveRemoteGuardUI){await window.saveRemoteGuardUI({enabled:true,fallback_port:${targetFbPort}});}})()`
      : (!wgSrvOn
        ? 'window.toggleServer?.()'
        : `window.saveRemoteGuardUI?.({ enabled: true, fallback_port: ${targetFbPort} })`);
    const actLabel = needsBoth
      ? `▶️ Start Server &amp; UDP :${targetFbPort}`
      : (!wgSrvOn ? '▶️ Start Inbound Server (WireGuard®)' : `🛫 Start UDP :${targetFbPort} Listener`);
    doorBannerHtml = `
      <div style="margin-bottom: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1.5px solid rgba(245, 158, 11, 0.5); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <span style="font-size: 12px; color: var(--status-amber); font-weight: 700;">⚠️ ${warnMsg}</span>
        <button type="button" class="hud-toggle-btn btn-sm" onclick="${actOnClick}" style="background: var(--status-amber); color: var(--accent-contrast-text, #040914); font-weight: 800; white-space: nowrap;">${actLabel}</button>
      </div>
    `;
  } else if ((curFmt === 'wg' || curFmt === 'wg_split' || curFmt === 'awg') && !wgSrvOn) {
    doorBannerHtml = `
      <div style="margin-bottom: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1.5px solid rgba(245, 158, 11, 0.5); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <span style="font-size: 12px; color: var(--status-amber); font-weight: 700;">⚠️ Inbound Server for WireGuard® (UDP :${escapeHtml(String(srvPort))}) is currently OFF — start it before connecting.</span>
        <button type="button" class="hud-toggle-btn btn-sm" onclick="window.toggleServer?.()" style="background: var(--status-amber); color: var(--accent-contrast-text, #040914); font-weight: 800; white-space: nowrap;">▶️ Start Inbound Server (WireGuard®)</button>
      </div>
    `;
  }
  return `
    <div style="display: flex; gap: 8px; margin-bottom: 14px; justify-content: center; align-items: center; flex-wrap: wrap;">
      <button type="button" class="hud-toggle-btn" data-client-format="wg" onclick="${switchFn}('${safePeer}', 'wg')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'wg' ? 'var(--accent-cyan)' : 'var(--text-dim)'}; border-color: ${curFmt === 'wg' ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
        🛡️ WireGuard® (.conf)
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="wg_443" onclick="${switchFn}('${safePeer}', 'wg_443')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'wg_443' ? 'var(--accent-cyan)' : 'var(--text-dim)'}; border-color: ${curFmt === 'wg_443' ? 'var(--accent-cyan)' : 'var(--border-subtle)'};" title="WireGuard® profile rewritten to use your Remote Guard Stealth UDP :${targetFbPort} fallback port to bypass strict hotel/airport UDP filters">
        🛡️ WireGuard® Stealth (UDP :${targetFbPort})
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="wg_split" onclick="${switchFn}('${safePeer}', 'wg_split')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'wg_split' ? 'var(--accent-cyan)' : 'var(--text-dim)'}; border-color: ${curFmt === 'wg_split' ? 'var(--accent-cyan)' : 'var(--border-subtle)'};" title="Home-LAN Split profile: routes only your home router LAN &amp; VPN subnet through the tunnel while keeping direct local internet speed">
        🏠 Home-LAN Split (UDP :${escapeHtml(String(srvPort))})
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="wg_split_443" onclick="${switchFn}('${safePeer}', 'wg_split_443')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'wg_split_443' ? 'var(--accent-cyan)' : 'var(--text-dim)'}; border-color: ${curFmt === 'wg_split_443' ? 'var(--accent-cyan)' : 'var(--border-subtle)'};" title="Home-LAN Split profile using Stealth UDP :${targetFbPort} endpoint to reach your home LAN from restrictive hotel/corporate networks">
        🏠 Home-LAN Split (UDP :${targetFbPort})
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="ovpn_tcp" onclick="${switchFn}('${safePeer}', 'ovpn_tcp')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'ovpn_tcp' ? 'var(--status-emerald)' : 'var(--text-dim)'}; border-color: ${curFmt === 'ovpn_tcp' ? 'var(--status-emerald)' : 'var(--border-subtle)'};" title="Self-contained OpenVPN® Stealth TCP :${ovpnTcpPort} profile (with UDP :${ovpnUdpPort} fallback) for strict hotel/corporate Wi-Fi">
        🛡️ OpenVPN® Stealth (TCP :${ovpnTcpPort})
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="ovpn_udp" onclick="${switchFn}('${safePeer}', 'ovpn_udp')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'ovpn_udp' ? 'var(--status-emerald)' : 'var(--text-dim)'}; border-color: ${curFmt === 'ovpn_udp' ? 'var(--status-emerald)' : 'var(--border-subtle)'};" title="Self-contained OpenVPN® Fast UDP :${ovpnUdpPort} profile (with TCP :${ovpnTcpPort} fallback)">
        ⚡ OpenVPN® Fast (UDP :${ovpnUdpPort})
      </button>
      <button type="button" class="hud-toggle-btn" data-client-format="awg" ${awgInstalled ? `onclick="${switchFn}('${safePeer}', 'awg')"` : 'disabled'} style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; color: ${curFmt === 'awg' ? 'var(--status-emerald)' : 'var(--text-dim)'}; border-color: ${curFmt === 'awg' ? 'var(--status-emerald)' : 'var(--border-subtle)'}; ${awgInstalled ? '' : 'opacity: 0.45; cursor: not-allowed;'}" title="${awgInstalled ? 'Uses unique per-router S1/S2/H1–H4 bidirectional header obfuscation + Jc/Jmin/Jmax junk packets for the AmneziaWG app' : 'Locked: Requires AmneziaWG Engine (kmod-amneziawg) installed on this router so both ends share real S1/S2/H1–H4 header obfuscation'}">
        ${awgInstalled ? '🥷 AmneziaWG App' : '🔒 AmneziaWG'}
      </button>
    </div>${doorBannerHtml}`;
}

export function renderGlobalModals(container) {
  if (!container) container = document.getElementById('content-area') || document.body;
  if (!container) return;
  // Append Client QR & Config Modal if active
  if (state.clientModal) {
    const rawConfText = String(state.clientModal.conf || state.clientModal.config || '');
    const rawSvgText = sanitizeQrSvg(state.clientModal.svg || state.clientModal.qr_svg || '');
    const isOvpnModal = String(state.clientModal.format || '').startsWith('ovpn') || /\.ovpn$/i.test(String(state.clientModal.name || '')) || /<(?:ca|cert|key|tls-crypt|tls-auth)>/i.test(rawConfText);
    const maskedClientConf = rawConfText
      .replace(/^(\s*(?:PrivateKey|PublicKey|PresharedKey)\s*=\s*)(\S+)/gim, '$1••••••••••••••••••••••••••••••••••••••••••••')
      .replace(/(<(?:key|tls-crypt|tls-auth|tls-crypt-v2)>)\s*[\s\S]*?\s*(<\/(?:key|tls-crypt|tls-auth|tls-crypt-v2)>)/gi, '$1\n[PROTECTED_FOR_CLIPBOARD_SAFETY — USE DOWNLOAD BUTTON FOR FULL PROFILE]\n$2');
    const s = state.server || {};
    const { targetFbPort } = getClientQrPorts(s);
    const modalHtml = `
      <div id="client-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" role="dialog" aria-modal="true">
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 16px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 12px;">
            <div style="font-size: 16px; font-weight: 700; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
              <span>📱 Client Profile: <span style="color: var(--accent-cyan); font-family: var(--font-mono);">${escapeHtml(state.clientModal.name)}</span></span>
              <button type="button" class="card-help-btn" onclick="window.showHelpModal('server-profile-cfg')" title="Learn about Client Peer Profiles &amp; QR Setup">ℹ️ Help</button>
            </div>
            <button type="button" id="btn-close-modal" class="hud-toggle-btn modal-close-btn" title="Close (Esc)">✕</button>
          </div>

          <!-- Client App Format Selector (Shared Helper) -->
          ${renderClientQrFormatTabsAndWarning(state.clientModal.name, state.clientModal.format || 'wg', 'single')}

          <!-- Embedded Native SVG QR Code -->
          ${rawSvgText ? `
            <div id="client-qr-container" style="text-align: center; margin-bottom: 20px; padding: 16px; background: #ffffff; border-radius: var(--radius-md); display: inline-block; width: 100%; box-sizing: border-box;">
              <div style="max-width: 220px; margin: 0 auto;">
                ${rawSvgText}
              </div>
              <div style="color: #0b132b; font-size: 12px; font-weight: 700; margin-top: 8px;">
                ${state.clientModal.format === 'awg' ? 'Scan with AmneziaWG or Amnezia VPN app on iOS, Android, Windows, or macOS' : (state.clientModal.format === 'wg_443' ? `Scan with WireGuard® app on iOS or Android (Stealth UDP :${targetFbPort} Endpoint)` : (state.clientModal.format === 'wg_split' ? 'Scan with WireGuard® app on iOS or Android (Home-LAN Split Tunnel)' : (state.clientModal.format === 'wg_split_443' ? `Scan with WireGuard® app on iOS or Android (Home-LAN Split • Stealth UDP :${targetFbPort})` : 'Scan with WireGuard® app on iOS or Android')))}
              </div>
            </div>
          ` : ''}

          <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 6px;">
            ${isOvpnModal ? 'OpenVPN® Configuration (.ovpn • Keys Masked for Clipboard Safety)' : 'WireGuard® Configuration (.conf • Keys Masked for Clipboard Safety)'}
          </div>
          <textarea id="modal-conf-text" class="cockpit-input" readonly style="width: 100%; height: 160px; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); color: var(--accent-cyan); font-family: var(--font-mono); font-size: 11.5px; padding: 10px; resize: none; margin-bottom: 12px;">${escapeHtml(maskedClientConf)}</textarea>

          <div style="margin-bottom: 14px; padding: 9px 12px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); font-size: 11.5px; color: var(--text-muted); line-height: 1.5;">
            ${isOvpnModal ? `
              <div>📱 <strong>Phone / Laptop:</strong> Download the <code>.ovpn</code> file below and import it into <em>OpenVPN® Connect</em> (iOS, Android, Windows, macOS).</div>
              <div>🧳 <strong>Travel Router:</strong> Upload the downloaded <code>.ovpn</code> file under <em>GL.iNet®</em> Admin Panel → <em>VPN → Client (OpenVPN®)</em>.</div>
            ` : `
              <div>📱 <strong>Phone / Laptop:</strong> Scan the QR code above (or import the <code>.conf</code> file) in the official <em>${(state.clientModal.format || 'wg') === 'awg' ? 'AmneziaWG' : 'WireGuard®'}</em> app.</div>
              <div>🧳 <strong>Travel Router:</strong> Download the <code>.conf</code> file below and upload it under <em>GL.iNet®</em> Admin Panel → <em>VPN → Client (WireGuard®)</em>.</div>
            `}
          </div>

          <div style="display: flex; gap: 10px; justify-content: space-between; align-items: center; border-top: 1px solid var(--border-subtle); padding-top: 12px; flex-wrap: wrap;">
            <button type="button" id="btn-footer-close-client" class="hud-toggle-btn" style="padding: 8px 16px; font-weight: 700; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08);">✕ Close</button>
            <div style="display: flex; gap: 10px; flex-wrap: wrap;">
              <button type="button" class="hud-toggle-btn" onclick="window.printClientSetupSheet()" style="color: var(--accent-cyan); font-weight: 700;">🖨️ Print Setup Sheet</button>
              <button type="button" id="btn-copy-conf" class="hud-toggle-btn" style="color: var(--text-main); font-weight: 700;" title="Copies masked configuration without exposing PrivateKey to clipboard">📋 Copy Masked Config</button>
              <button type="button" id="btn-download-conf" class="hud-toggle-btn btn-primary">💾 Download ${(state.clientModal.format || 'wg').startsWith('ovpn') ? '.ovpn' : '.conf'}</button>
            </div>
          </div>
        </div>
      </div>
    `;

    container.insertAdjacentHTML('beforeend', modalHtml);

    document.getElementById('btn-close-modal')?.addEventListener('click', closeClientModal);
    document.getElementById('btn-footer-close-client')?.addEventListener('click', closeClientModal);
    document.getElementById('btn-copy-conf')?.addEventListener('click', (e) => {
      const txt = document.getElementById('modal-conf-text');
      if (txt && txt.value) {
        copyTextWithAutoClear(txt.value, { autoClearSeconds: 60, label: 'Masked client configuration (keys protected)', btnEl: e.currentTarget });
      }
    });
    document.getElementById('btn-download-conf')?.addEventListener('click', () => {
      const dlConf = state.clientModal.conf || state.clientModal.config || '';
      const fmt = state.clientModal.format || 'wg';
      const suffix = getClientConfDownloadSuffix(fmt, state.server);
      downloadBlobFile(`${state.clientModal.name}${suffix}`, dlConf, 'text/plain', 1000);
    });
  }

  // Render Interface Search Results / Spotlight Modal
  if (state.interfaceSearchModal && Array.isArray(state.interfaceSearchModal.results)) {
    const sm = state.interfaceSearchModal;
    const trimmedQ = String(sm.query || '').trim();
    const modalHtml = `
      <div id="interface-search-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1900;" onclick="if (event.target === this) window.closeInterfaceSearchModal()">
        <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 720px; width: calc(100vw - 28px); border-color: var(--accent-cyan); position: relative;">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; margin-bottom: 12px; gap: 10px;">
            <div>
              <div class="u-flex-center-wrap">
                <span style="font-size: 20px;">🔍</span>
                <span id="spotlight-results-heading" style="font-size: 16.5px; font-weight: 800; color: var(--text-main);">
                  ${trimmedQ ? `Spotlight Command Search — ${sm.results.length} Result${sm.results.length === 1 ? '' : 's'} for "${escapeHtml(trimmedQ)}"` : 'Spotlight Command Search'}
                </span>
              </div>
              <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 3px;">
                Search settings, tools, airport codes (<code>CLT</code>, <code>LHR</code>), or cities to fly directly • <kbd>↑</kbd>/<kbd>↓</kbd> navigate • <kbd>Enter</kbd> launch • <kbd>Esc</kbd> close
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeInterfaceSearchModal()" title="Close (Esc)">✕</button>
          </div>

          <div style="margin-bottom: 12px;">
            <input
              id="spotlight-interface-search-input"
              type="text"
              class="cockpit-input"
              placeholder="Type a setting, tool, city, or airport code (e.g. charlotte, ntfy, mtu, dns, standby)..."
              value="${escapeHtml(sm.query || '')}"
              oninput="window.updateSpotlightSearchInput(this.value)"
              onkeydown="window.handleSpotlightKeydown(event)"
              style="width: 100%; font-size: 13.5px; padding: 10px 14px; border: 1.5px solid var(--accent-cyan); background: var(--bg-surface-recessed);"
            >
          </div>

          <div id="spotlight-results-list" style="display: flex; flex-direction: column; gap: 8px; max-height: 52vh; overflow-y: auto; padding-right: 4px; margin-bottom: 14px;">
            ${_renderSpotlightResultsInnerHtml(sm)}
          </div>

          <div style="display: flex; justify-content: space-between; align-items: center; border-top: 1px solid var(--border-subtle); padding-top: 12px; flex-wrap: wrap; gap: 8px;">
            ${trimmedQ ? `
              <button type="button" class="hud-toggle-btn" onclick="const q = '${escapeJsAttr(trimmedQ)}'; window.closeInterfaceSearchModal(); window.navigate('help').then(() => window.runKbSearch(q));" style="font-size: 11.5px; color: var(--accent-cyan); font-weight: 700;">
                📖 Search "${escapeHtml(trimmedQ)}" in Knowledge Base Docs Instead
              </button>
            ` : `<span class="u-text-xs-dim">Tip: Press <kbd>Ctrl+K</kbd> (or <kbd>/</kbd>) from any WGOPilot™ screen to open Spotlight Command Search</span>`}
            <button type="button" class="hud-toggle-btn" onclick="window.closeInterfaceSearchModal()" style="font-size: 12px; font-weight: 700; padding: 6px 16px;">
              Close
            </button>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', modalHtml);
  }

  // Render Unified All-Clients QR Codes Viewer Modal
  if (state.allClientsQrModal?.open) {
    const qm = state.allClientsQrModal;
    const allClients = Array.isArray(state.server?.clients) ? state.server.clients : [];
    const enabledClients = allClients.filter(c => c && c.enabled !== false && c.name);
    const fmt = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'ovpn_tcp', 'ovpn_udp', 'awg'].includes(qm.format) ? qm.format : 'wg';
    const isAllOvpn = fmt.startsWith('ovpn');
    const { targetFbPort: targetFbPortAll } = getClientQrPorts(state.server);
    const activeName = qm.activePeer || enabledClients[0]?.name || '';
    const cacheKey = `${activeName}::${fmt}`;
    const entry = qm.cache?.[cacheKey] || null;
    const safeAllQrSvg = sanitizeQrSvg(entry?.svg || '');
    const maskedConf = String(entry?.conf || entry?.config || '')
      .replace(/^(\s*(?:PrivateKey|PublicKey|PresharedKey)\s*=\s*)(\S+)/gim, '$1••••••••••••••••••••••••••••••••••••••••••••')
      .replace(/(<(?:key|tls-crypt|tls-auth|tls-crypt-v2)>)\s*[\s\S]*?\s*(<\/(?:key|tls-crypt|tls-auth|tls-crypt-v2)>)/gi, '$1\n[PROTECTED_FOR_CLIPBOARD_SAFETY — USE DOWNLOAD BUTTON FOR FULL PROFILE]\n$2');

    const allQrHtml = `
      <div id="all-clients-qr-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 720px; width: calc(100vw - 28px); border-color: var(--accent-cyan);">
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 10px; gap: 10px;">
            <div style="font-size: 16.5px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
              <span>📱 All Authorized Client QR Codes (${enabledClients.length})</span>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeAllClientsQrModal()" title="Close (Esc)">✕</button>
          </div>

          <div style="display: flex; gap: 6px; overflow-x: auto; -webkit-overflow-scrolling: touch; flex-wrap: nowrap; padding-bottom: 10px; margin-bottom: 12px; border-bottom: 1px solid var(--border-subtle);">
            ${enabledClients.map(c => {
              const isAct = c.name === activeName;
              return `
                <button type="button" class="hud-toggle-btn" onclick="window.selectAllClientsQrPeer('${escapeJsAttr(c.name)}')" style="font-size: 11.5px; font-weight: 800; padding: 6px 12px; white-space: nowrap; flex-shrink: 0; ${isAct ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--text-main);'}">
                  📱 ${escapeHtml(c.name)}${c.ip ? ` <span style="opacity:0.8;font-family:var(--font-mono);font-size:10.5px;">(${escapeHtml(c.ip)})</span>` : ''}
                </button>
              `;
            }).join('')}
          </div>

          ${renderClientQrFormatTabsAndWarning(activeName, fmt, 'all')}

          ${qm.loading && !entry ? `
            <div class="card" style="padding: 36px; text-align: center; color: var(--accent-cyan); margin-bottom: 16px;">
              ⏳ Generating ${isAllOvpn ? 'OpenVPN® profile' : 'QR code &amp; peer configuration'} for <strong>${escapeHtml(activeName)}</strong>...
            </div>
          ` : (qm.error && !entry ? `
            <div class="card" style="padding: 20px; text-align: center; color: var(--status-coral); border-color: rgba(239,68,68,0.45); margin-bottom: 16px;">
              ⚠️ ${escapeHtml(qm.error)}
            </div>
          ` : `
            ${safeAllQrSvg ? `
              <div id="all-clients-qr-svg-wrap" style="text-align: center; margin-bottom: 16px; padding: 14px; background: #ffffff; border-radius: var(--radius-md); width: 100%; box-sizing: border-box;">
                <div style="max-width: 220px; margin: 0 auto;">${safeAllQrSvg}</div>
                <div style="color: #0b132b; font-size: 12px; font-weight: 700; margin-top: 8px;">
                  ${escapeHtml(activeName)} • ${fmt === 'awg' ? 'Scan with AmneziaWG / Amnezia VPN app' : (fmt === 'wg_443' ? `Scan with WireGuard® app (Stealth UDP :${targetFbPortAll})` : (fmt === 'wg_split' ? 'Scan with WireGuard® app (Home-LAN Split)' : (fmt === 'wg_split_443' ? `Scan with WireGuard® app (Home-LAN Split • UDP :${targetFbPortAll})` : 'Scan with WireGuard® app on iOS or Android')))}
                </div>
              </div>
            ` : ''}
            <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 6px;">
              ${isAllOvpn ? 'OpenVPN® Configuration (.ovpn • Keys Masked for Clipboard Safety)' : 'Peer Configuration (.conf • Keys Masked for Clipboard Safety)'}
            </div>
            <textarea id="all-clients-modal-conf-text" class="cockpit-input" readonly style="width: 100%; height: 130px; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); color: var(--accent-cyan); font-family: var(--font-mono); font-size: 11.5px; padding: 10px; resize: none; margin-bottom: 14px;">${escapeHtml(maskedConf)}</textarea>
          `)}

          <div style="display: flex; gap: 10px; justify-content: space-between; align-items: center; border-top: 1px solid var(--border-subtle); padding-top: 12px; flex-wrap: wrap;">
            <button type="button" class="hud-toggle-btn" onclick="window.closeAllClientsQrModal()" style="padding: 8px 16px; font-weight: 700; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08);">✕ Close</button>
            <div class="u-flex-wrap-gap8">
              <button type="button" class="hud-toggle-btn" onclick="window.printAllClientsQrSheet()" ${!entry ? 'disabled' : ''} style="color: var(--accent-cyan); font-weight: 700;">🖨️ Print Setup Sheet</button>
              <button type="button" class="hud-toggle-btn" onclick="window.copyAllClientsModalConf(this)" ${!entry ? 'disabled' : ''} style="color: var(--text-main); font-weight: 700;">📋 Copy Masked Config</button>
              <button type="button" class="hud-toggle-btn btn-primary" onclick="window.downloadActiveAllClientsConf()" ${!entry ? 'disabled' : ''}>💾 Download ${isAllOvpn ? '.ovpn' : '.conf'}</button>
            </div>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', allQrHtml);
  }

  // Render Contextual Card Help Modal
  if (state.helpModal && DOCS_TOPICS[state.helpModal]) {
    const doc = DOCS_TOPICS[state.helpModal];
    const helpModalHtml = `
      <div id="help-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1850;" onclick="if (event.target === this) window.dismissHelpModalSafely()">
        <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 620px; border-color: var(--accent-cyan); position: relative;">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; margin-bottom: 14px;">
            <div>
              <div style="display: flex; align-items: center; gap: 8px;">
                <span style="font-size: 22px;">${doc.icon}</span>
                <span style="font-size: 17px; font-weight: 800; color: var(--text-main);">${escapeHtml(doc.title)}</span>
              </div>
              <div style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 700; margin-top: 3px; letter-spacing: 0.5px;">
                ${escapeHtml(doc.badge || 'WGOPilot Cockpit Help')}
              </div>
            </div>
            <button type="button" id="btn-close-help-modal" class="hud-toggle-btn modal-close-btn" title="Close (Esc)">✕</button>
          </div>

          <div style="display: flex; align-items: center; gap: 8px; margin-bottom: 12px; padding: 8px 10px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm);">
            <span style="font-size: 11.5px; font-weight: 700; color: var(--accent-cyan); white-space: nowrap;">📖 Browse Topic:</span>
            <select class="cockpit-select" onchange="window.showHelpModal(this.value)" style="flex: 1; font-size: 12px; padding: 5px 8px;">
              ${Object.entries(DOCS_TOPICS).map(([k, v]) => `<option value="${escapeHtml(k)}" ${k === state.helpModal ? 'selected' : ''}>${escapeHtml(v.title)}</option>`).join('')}
            </select>
          </div>

          <div style="background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); padding: 10px 14px; border-radius: var(--radius-sm); font-size: 12.5px; color: var(--text-muted); line-height: 1.5; margin-bottom: 16px;">
            ${escapeHtml(doc.summary)}
          </div>

          <div class="doc-content" style="font-size: 13px; color: var(--text-main); line-height: 1.6; max-height: 48vh; overflow-y: auto; padding-right: 6px; margin-bottom: 16px;">
            ${state.helpModal !== 'glossary' ? decorateHtmlWithGlossaryTerms(doc.content) : doc.content}
            ${!String(doc.content || '').includes('help-connected-pills') ? renderConnectedCardsHelpBox(state.helpModal) : ''}
          </div>

          <!-- Personal Logbook Note for this Topic -->
          <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 12px; margin-bottom: 16px;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; flex-wrap: wrap; gap: 6px;">
              <span style="font-size: 11.5px; font-weight: 700; color: var(--accent-cyan); text-transform: uppercase; letter-spacing: 0.5px;">
                📝 My Personal Note
              </span>
              <div style="display: flex; gap: 5px; align-items: center; flex-wrap: wrap;">
                <button type="button" class="hud-toggle-btn" onclick="window.copyModalNote()" style="padding: 2px 8px; font-size: 11px;" title="Copy note text to clipboard">📋 Copy</button>
                <button type="button" class="hud-toggle-btn" onclick="window.downloadModalNote()" style="padding: 2px 8px; font-size: 11px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);" title="Download this individual note as a .txt file">📥 Download</button>
                <button type="button" class="hud-toggle-btn" onclick="window.clearModalNote()" style="padding: 2px 8px; font-size: 11px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.35);" title="Clear note text for this topic">🧹 Clear</button>
                <button id="btn-send-note-to-logbook" type="button" class="hud-toggle-btn" onclick="window.openLogbookFromHelpNote(false)" style="padding: 2px 10px; font-size: 11px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);" title="Open Pilot's Logbook & Notes with this note pre-filled so you can pick or create a Logbook page and save it">
                  📓 Add to Pilot's Logbook
                </button>
                <button id="btn-save-modal-note" type="button" class="hud-toggle-btn" onclick="window.saveModalNote()" style="padding: 2px 10px; font-size: 11px; font-weight: 700; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4);">
                  💾 Save Note
                </button>
              </div>
            </div>
            <textarea id="modal-note-text" class="cockpit-input" oninput="window.updateModalNoteCounter(this)" style="width: 100%; height: 60px; font-size: 12px; line-height: 1.4; resize: vertical;" placeholder="Type your personal observations, device names, or notes for this feature here...">${escapeHtml(state.modalNote?.text || '')}</textarea>
            <div style="display: flex; justify-content: space-between; align-items: center; margin-top: 4px; font-size: 10.5px; color: var(--text-dim);">
              <span>Saved to <code>${escapeHtml(COCKPIT_DEFAULTS.PATHS.NOTES)}/${escapeHtml(state.helpModal)}.txt</code></span>
              <span id="modal-note-char-count">${(state.modalNote?.text || '').length.toLocaleString()} / 65,536 chars (${(((state.modalNote?.text || '').length) / 1024).toFixed(1)} / 64 KB)</span>
            </div>
          </div>

          <div style="display: flex; gap: 10px; justify-content: space-between; align-items: center; border-top: 1px solid var(--border-subtle); padding-top: 14px;">
            <button id="btn-jump-full-docs" class="hud-toggle-btn" style="color: var(--accent-cyan); font-weight: 700; font-size: 12px;">
              📖 Open Web Knowledge Base
            </button>
            <button id="btn-dismiss-help-modal" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 18px;">
              Got It
            </button>
          </div>
        </div>
      </div>
    `;

    container.insertAdjacentHTML('beforeend', helpModalHtml);
    notifyPopupRenderComplete();

    document.getElementById('btn-close-help-modal')?.addEventListener('click', () => window.dismissHelpModalSafely());
    document.getElementById('btn-dismiss-help-modal')?.addEventListener('click', () => window.dismissHelpModalSafely());
    document.querySelectorAll('#help-modal-backdrop details').forEach(det => {
      det.addEventListener('toggle', () => {
        if (det.open) {
          setTimeout(() => det.scrollIntoView({ behavior: 'smooth', block: 'nearest' }), 60);
        }
      });
    });
    document.getElementById('btn-jump-full-docs')?.addEventListener('click', async () => {
      const topic = state.helpModal;
      await window.dismissHelpModalSafely();
      state.selectedWebDocTopic = topic;
      state.helpViewMode = 'web';
      navigate('help');
    });
  }

  // Render Quick Pilot's Logbook & Notes Popup (Triggered from Card Help / Knowledge Base Note Box)
  if (state.logbookQuickModal && state.logbookQuickModal.open) {
    const lm = state.logbookQuickModal;
    const pages = Array.isArray(lm.pages) && lm.pages.length > 0 ? lm.pages : ['general'];
    const isNewPage = lm.selectedPage === '__new__';
    const logbookModalHtml = `
      <div id="logbook-quick-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 2100;">
        <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 600px; border-color: var(--accent-cyan); position: relative;">
          <div class="u-divider-hdr">
            <div>
              <div style="display: flex; align-items: center; gap: 8px;">
                <span style="font-size: 20px;">📝</span>
                <span style="font-size: 16.5px; font-weight: 800; color: var(--text-main);">Pilot's Logbook &amp; Notes — Add Note</span>
              </div>
              <div class="u-card-sub-mt3">
                Your note from <strong class="u-text-cyan">${escapeHtml(lm.sourceTitle || lm.sourceTopic || 'Card Help')}</strong> is pre-populated below. Choose an existing Logbook page or create a new page, then save to return to ${lm.returnToHelpTopic ? `<strong>Card Help (${escapeHtml(lm.sourceTitle || lm.returnToHelpTopic)})</strong>` : 'your current screen'}.
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeLogbookQuickModal()" title="Close & Return (Esc)">✕</button>
          </div>

          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 12px;">
            <div>
              <label class="form-label">1. Select Logbook Page</label>
              <select id="logbook-quick-page-select" class="cockpit-select u-w-100" onchange="window.onLogbookQuickPageChange(this.value)">
                ${pages.map(p => `<option value="${escapeHtml(p)}" ${p === lm.selectedPage ? 'selected' : ''}>📄 ${escapeHtml(p)}</option>`).join('')}
                <option value="__new__" ${isNewPage ? 'selected' : ''}>➕ Create a New Logbook Page...</option>
              </select>
            </div>
            <div>
              <label class="form-label">2. Subtopic / Section Heading (Optional)</label>
              <input type="text" id="logbook-quick-subtopic" class="cockpit-input" placeholder="e.g. Gateway Notes, ISP Quirks, Travel" value="${escapeHtml(lm.subtopic || '')}" oninput="if (state.logbookQuickModal) state.logbookQuickModal.subtopic = this.value;">
            </div>
          </div>

          <div style="margin-bottom: 12px;">
            <label class="form-label">3. How to Save on Page</label>
            <select id="logbook-quick-save-mode" class="cockpit-select u-w-100" onchange="if (state.logbookQuickModal) state.logbookQuickModal.saveMode = this.value;">
              <option value="append" ${(lm.saveMode || 'append') === 'append' ? 'selected' : ''}>➕ Append Under Subtopic / End of Page (Keep Existing Notes)</option>
              <option value="replace" ${lm.saveMode === 'replace' ? 'selected' : ''}>📝 Replace Entire Page Content</option>
            </select>
          </div>

          ${isNewPage ? `
            <div style="margin-bottom: 12px; padding: 10px 12px; background: var(--bg-surface-recessed); border: 1px solid rgba(0, 180, 216, 0.35); border-radius: var(--radius-sm);">
              <label class="form-label" style="margin-bottom: 4px;">New Logbook Page Name (letters, numbers, hyphens)</label>
              <input type="text" id="logbook-quick-new-page" class="cockpit-input" placeholder="e.g. gateway-notes or travel-checklist" value="${escapeHtml(lm.newPageName || '')}" oninput="if (state.logbookQuickModal) state.logbookQuickModal.newPageName = this.value;">
            </div>
          ` : ''}

          <div style="margin-bottom: 14px;">
            <label class="form-label">4. Logbook Note Content (Pre-Filled — Edit if Desired)</label>
            <textarea id="logbook-quick-note-text" class="cockpit-input" style="width: 100%; height: 140px; font-size: 12.5px; line-height: 1.5; resize: vertical;" oninput="if (state.logbookQuickModal) state.logbookQuickModal.noteText = this.value;">${escapeHtml(lm.noteText || '')}</textarea>
          </div>

          <div class="u-divider-top">
            <button type="button" class="hud-toggle-btn" onclick="window.closeLogbookQuickModal()" style="color: ${lm.hasSavedAtLeastOnce ? 'var(--status-emerald)' : 'var(--text-muted)'}; font-weight: 700;">
              ${lm.hasSavedAtLeastOnce ? '✓ Done & Return' : '✕ Close / Return'}
            </button>
            <div class="u-flex-center-wrap">
              ${lm.hasSavedAtLeastOnce ? `<span style="font-size: 11.5px; color: var(--status-emerald); font-weight: 700;">✓ Saved to "${escapeHtml(lm.selectedPage)}"</span>` : ''}
              <button type="button" class="hud-toggle-btn" onclick="window.saveLogbookQuickModal()" ${lm.saving ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
                ${lm.saving ? '⏳ Saving to Logbook...' : '💾 Save Note'}
              </button>
            </div>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', logbookModalHtml);
  }

  // Render Static Mode & Autopilot Standby Failover Modal
  if (state.staticModal) {
    const wgConfigs = Array.isArray(state.staticModal.configs) ? state.staticModal.configs : [];
    const ovpnProfiles = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : [];
    const seenPrimary = new Set(wgConfigs.map(c => String(c.relative_path || c.filename || c.name || '').toLowerCase()));
    const ovpnEntries = ovpnProfiles
      .map(p => {
        const fn = String(p?.filename || p?.name || p || '').trim();
        return fn ? { filename: fn, relative_path: fn, name: fn, size: Number(p?.size || 0), is_standby: false, is_ovpn: true } : null;
      })
      .filter(p => p && !seenPrimary.has(p.relative_path.toLowerCase()));
    const configs = wgConfigs;
    const primaryConfigs = [...wgConfigs, ...ovpnEntries];
    const activeProfRaw = String(state.status?.profile || state.ovpn?.active_profile || '').trim().toLowerCase();
    const activeProfBase = activeProfRaw.replace(/\.(?:conf|ovpn)$/i, '');
    const isPrimaryActive = (c) => {
      if (!activeProfRaw) return false;
      const candRel = String(c.relative_path || c.name || c.filename || '').trim().toLowerCase();
      const candFile = String(c.filename || c.name || '').trim().toLowerCase();
      return candRel === activeProfRaw || candFile === activeProfRaw || candFile.replace(/\.(?:conf|ovpn)$/i, '') === activeProfBase;
    };
    const armedStandby = configs.find(c => c.is_standby);

    const staticModalHtml = `
      <div id="static-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" style="max-width: 600px; border-color: var(--accent-cyan); position: relative;">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; margin-bottom: 14px;">
            <div>
              <div style="display: flex; align-items: center; gap: 8px;">
                <span style="font-size: 22px;">📁</span>
                <span style="font-size: 17px; font-weight: 800; color: var(--text-main);">Static Config Mode &amp; Autopilot Failover</span>
              </div>
              <div style="font-size: 11px; text-transform: uppercase; color: var(--status-amber); font-weight: 700; margin-top: 3px; letter-spacing: 0.5px;">
                Custom Tunnel Profiles (.conf)
              </div>
            </div>
            <button type="button" id="btn-close-static-modal" class="hud-toggle-btn modal-close-btn" title="Close (Esc)">✕</button>
          </div>

          <div style="background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); padding: 10px 14px; border-radius: var(--radius-sm); font-size: 12.5px; color: var(--text-muted); line-height: 1.5; margin-bottom: 16px;">
            In <strong>Static Config Mode</strong>, background API automation (live city discovery and server loads) is locked down. WireGuard® connects using your personal <code>.conf</code> profiles (and OpenVPN® via <code>.ovpn</code>), backed by <strong>Autopilot High Availability</strong> auto-failover.
          </div>

          ${primaryConfigs.length === 0 ? `
            <div style="background: rgba(239, 68, 68, 0.08); border: 1px solid rgba(239, 68, 68, 0.3); border-radius: var(--radius-md); padding: 18px; text-align: center; margin-bottom: 16px;">
              <div style="font-size: 28px; margin-bottom: 6px;">📂</div>
              <div style="font-size: 14px; font-weight: 700; color: var(--status-coral); margin-bottom: 6px;">No WireGuard® .conf Files Found</div>
              <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 14px;">
                You do not have any .conf configuration profiles in router storage yet.
              </div>
              <button id="btn-static-open-dropzone" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; margin: 0 auto;">
                📁 Open Config Files Dropzone
              </button>
            </div>
          ` : `
            <!-- Primary Config Selection -->
            <div style="background: var(--bg-surface-subtle); border: 1px solid var(--border-subtle); border-radius: var(--radius-md); padding: 14px; margin-bottom: 14px;">
              <div style="font-size: 13px; font-weight: 700; color: var(--accent-cyan); margin-bottom: 4px;">
                1️⃣ Primary VPN Connection
              </div>
              <div class="u-card-sub-mb10">
                Select the primary configuration profile to connect:
              </div>
              <div class="u-flex-center">
                <select id="static-primary-select" class="cockpit-select" style="flex: 1;">
                  ${primaryConfigs.map(c => {
                    const val = c.relative_path || c.name || c.filename;
                    const activeMark = isPrimaryActive(c) ? ' ✓ (Active)' : '';
                    const provTag = inferProfileProvider(c).toUpperCase();
                    const typeTag = c.is_ovpn ? ' [OpenVPN®]' : '';
                    return `<option value="${escapeHtml(val)}" ${isPrimaryActive(c) ? 'selected' : ''}>[${escapeHtml(provTag)}] ${escapeHtml(c.relative_path || c.filename)}${typeTag}${activeMark}${c.size ? ` (${formatBytes(c.size)})` : ''}</option>`;
                  }).join('')}
                </select>
                <button id="btn-static-connect-primary" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; white-space: nowrap;">
                  ⚡ Connect &amp; Fly
                </button>
              </div>
            </div>

            <!-- Autopilot Auto-Failover (Standby Config) -->
            <div style="background: var(--bg-surface-subtle); border: 1px solid var(--border-subtle); border-radius: var(--radius-md); padding: 14px; margin-bottom: 16px;">
              <div style="font-size: 13px; font-weight: 700; color: var(--status-emerald); margin-bottom: 4px;">
                2️⃣ Autopilot Auto-Failover (Standby Config)
              </div>
              <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 10px; line-height: 1.45;">
                Assign an armed <strong>Standby .conf</strong> profile. If your primary profile loses its handshake or stalls, Autopilot automatically swaps to your Standby config in the background.
              </div>
              <div style="display: flex; gap: 8px; align-items: center; margin-bottom: 8px;">
                <select id="static-standby-select" class="cockpit-select" style="flex: 1;">
                  <option value="">-- Select Standby Failover Profile --</option>
                  ${configs.map(c => `<option value="${escapeHtml(c.relative_path || c.name || c.filename)}" ${c.is_standby ? 'selected' : ''}>[${escapeHtml(inferProfileProvider(c).toUpperCase())}] ${escapeHtml(c.relative_path || c.filename)} ${c.is_standby ? '🛡️ (Armed)' : ''}</option>`).join('')}
                </select>
                <button id="btn-static-arm-standby" class="hud-toggle-btn" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4); font-weight: 700; white-space: nowrap;">
                  🛡️ Arm Standby
                </button>
              </div>
              <div class="u-text-115-dim" style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                Active failover profile: <strong style="color: ${armedStandby ? 'var(--status-emerald)' : 'var(--text-muted)'};">${armedStandby ? escapeHtml(armedStandby.relative_path || armedStandby.filename) + ' ⚡ (Armed &amp; Ready)' : 'None assigned (Optional)'}</strong>
                ${armedStandby ? `<span class="badge-neutral" style="font-size: 9.5px; padding: 1px 6px; font-family: var(--font-mono);">${escapeHtml(inferProfileProvider(armedStandby).toUpperCase())}</span>` : ''}
              </div>
            </div>
          `}

          <div style="display: flex; gap: 10px; justify-content: space-between; align-items: center; border-top: 1px solid var(--border-subtle); padding-top: 14px;">
            <button id="btn-static-goto-configs" class="hud-toggle-btn" style="color: var(--accent-cyan); font-weight: 700; font-size: 12px;">
              📁 Manage Config Files Dropzone
            </button>
            <button id="btn-dismiss-static-modal" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 18px;">
              Done
            </button>
          </div>
        </div>
      </div>
    `;

    container.insertAdjacentHTML('beforeend', staticModalHtml);

    document.getElementById('btn-close-static-modal')?.addEventListener('click', closeStaticModal);
    document.getElementById('btn-dismiss-static-modal')?.addEventListener('click', closeStaticModal);
    document.getElementById('btn-static-open-dropzone')?.addEventListener('click', () => {
      closeStaticModal();
      navigate('configs');
    });
    document.getElementById('btn-static-goto-configs')?.addEventListener('click', () => {
      closeStaticModal();
      navigate('configs');
    });

    document.getElementById('btn-static-connect-primary')?.addEventListener('click', async () => {
      const sel = document.getElementById('static-primary-select');
      if (sel && sel.value) {
        const chosen = sel.value;
        closeStaticModal();
        if (/\.ovpn$/i.test(chosen) && typeof window.activateOvpn === 'function') {
          await window.activateOvpn(chosen, /tcp/i.test(chosen) ? 'openvpn_tcp' : 'openvpn_udp');
        } else {
          await activateConfig(chosen);
        }
      }
    });

    document.getElementById('btn-static-arm-standby')?.addEventListener('click', async () => {
      const sel = document.getElementById('static-standby-select');
      if (sel && sel.value) {
        await toggleStandbyConfig(sel.value, true);
        const res = await ubus.call('wgopilot', 'getConfigs');
        state.staticModal.configs = res?.configs || [];
        renderContentArea();
      } else {
        showToast('Please select a profile to arm as Standby', 'error');
      }
    });
  }

  // Render Unified Pause VPN & Hotel Wi-Fi Captive Portal Modal (W-02 / D-02)
  if (state.pauseVpnModal && state.pauseVpnModal.open) {
    const cpActive = Boolean(state.status?.captive_portal_active || state.settings?.captive_portal_active);
    const isConn = Boolean(state.status?.connected);
    const pauseHtml = `
      <div id="pause-vpn-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" style="max-width: 580px; width: 95%; border-color: var(--status-amber); position: relative;">
          <div class="u-divider-hdr">
            <div>
              <div style="font-size: 16px; font-weight: 800; color: var(--text-main);">
                ⏸️ Pause VPN or Hotel Wi-Fi Login (Auto-Resume)
              </div>
              <div class="u-card-sub-mt3">
                Choose a normal temporary pause or Hotel / Airport Wi-Fi Captive Portal Assist — protection re-seals automatically when the timer expires.
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closePauseVpnModal()" title="Close (Esc)">✕</button>
          </div>

          <div style="padding: 12px 14px; border-radius: var(--radius-md); background: rgba(0, 180, 216, 0.1); border: 1.5px solid rgba(0, 180, 216, 0.4); margin-bottom: 14px;">
            <div style="font-size: 12.5px; font-weight: 800; color: var(--accent-cyan); margin-bottom: 4px;">
              💡 Tip: Need just one app, bank, or TV to bypass VPN?
            </div>
            <div style="font-size: 12px; color: var(--text-main); line-height: 1.45; margin-bottom: 8px;">
              Use <strong>1-Click App Presets</strong> instead of pausing your whole home VPN.
            </div>
            <button type="button" class="hud-toggle-btn" onclick="window.closePauseVpnModal(); window.openCardPopup('split-presets');" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.5); font-weight: 800; font-size: 11.5px; padding: 6px 12px;" title="Open 1-Click App &amp; Domain Presets in place">
              🌳 Open 1-Click App Presets (Split-Tunnel)
            </button>
          </div>

          ${isConn ? `
          <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); margin-bottom: 12px;">
            <div style="font-size: 13px; font-weight: 800; color: var(--text-main); margin-bottom: 4px;">⏸️ Normal Temporary Pause</div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 10px;">Temporarily pause the VPN tunnel for quick troubleshooting or checkout; WGOPilot automatically reconnects when the timer ends.</div>
            <div style="display: flex; gap: 8px; flex-wrap: wrap;">
              <button type="button" class="hud-toggle-btn" onclick="window.triggerPauseVpn(5)" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.5); font-weight: 800; padding: 7px 15px;">
                ⏸️ Pause 5 Minutes
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.triggerPauseVpn(15)" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.5); font-weight: 800; padding: 7px 15px;">
                ⏸️ Pause 15 Minutes
              </button>
            </div>
          </div>
          ` : ''}

          <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid rgba(0, 180, 216, 0.35); margin-bottom: 14px;">
            <div style="font-size: 13px; font-weight: 800; color: var(--accent-cyan); margin-bottom: 4px;">🏨 Hotel / Airport Wi-Fi Captive Portal Assist</div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 10px;">Unseals the VPN tunnel &amp; Kill Switch so hotel, airport, or cafe Wi-Fi sign-in pages can load, then automatically re-seals protection.</div>
            <div style="display: flex; gap: 8px; flex-wrap: wrap;">
              ${cpActive ? `
                <button type="button" class="hud-toggle-btn" onclick="window.closePauseVpnModal(); window.toggleCaptivePortalAssistUI('stop');" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 16px;">
                  🔒 Re-Seal VPN &amp; Kill Switch Now
                </button>
              ` : `
                <button type="button" class="hud-toggle-btn" onclick="window.closePauseVpnModal(); window.toggleCaptivePortalAssistUI('start', 5);" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.5); font-weight: 800; padding: 7px 15px;">
                  🏨 Hotel Wi-Fi Login (5m)
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.closePauseVpnModal(); window.toggleCaptivePortalAssistUI('start', 15);" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.5); font-weight: 800; padding: 7px 15px;">
                  🏨 Hotel Wi-Fi Login (15m)
                </button>
              `}
            </div>
          </div>

          <div style="display: flex; gap: 10px; flex-wrap: wrap; justify-content: flex-end; border-top: 1px solid var(--border-subtle); padding-top: 12px;">
            <button type="button" class="hud-toggle-btn" onclick="window.closePauseVpnModal()" style="padding: 8px 16px; font-weight: 700; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08);">
              ✕ Cancel
            </button>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', pauseHtml);
  }

  // Render Vault-Aware View / Edit Config (.conf / .ovpn) Modal (D-05)
  if (state.viewConfigModal) {
    const vc = state.viewConfigModal;
    const activeName = vc.newFilename || vc.filename;
    const isRenamed = Boolean(vc.newFilename && vc.newFilename !== vc.filename);
    const isOvpnModal = String(activeName || '').toLowerCase().endsWith('.ovpn');
    const buildConfMtuBannerHtml = (contentStr) => {
      const info = (typeof window.inspectConfMtuWarning === 'function')
        ? window.inspectConfMtuWarning(contentStr, isOvpnModal)
        : { valid: true, error: '', ipv6Warning: '' };
      if (!info.valid && info.error) {
        return `<div style="margin-bottom: 12px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.12); border: 1px solid var(--status-coral); color: var(--status-coral); font-size: 12px; font-weight: 700;">⚠️ ${escapeHtml(info.error)}</div>`;
      }
      if (info.ipv6Warning) {
        return `<div style="margin-bottom: 12px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid var(--status-amber); color: var(--status-amber); font-size: 12px; font-weight: 700;">${escapeHtml(info.ipv6Warning)}</div>`;
      }
      return '';
    };
    const viewConfHtml = `
      <div id="view-conf-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" style="max-width: 720px; width: 95%; border-color: var(--accent-cyan); position: relative; max-height: 90vh; overflow-y: auto;">
          <div class="u-divider-hdr">
            <div>
              <div style="font-size: 16px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                <span>👁️ View / ✏️ Edit Profile:</span>
                <span style="color: var(--accent-cyan); font-family: var(--font-mono);">${escapeHtml(activeName)}</span>
                <span id="view-conf-dirty-badge" class="badge-warn" style="font-size: 10px; display: ${vc.dirty ? 'inline-flex' : 'none'};">● Unsaved Changes</span>
              </div>
              <div style="font-size: 11.5px; color: var(--text-dim); font-family: var(--font-mono); margin-top: 3px;">
                ${escapeHtml(vc.path)} • ${vc.keysRevealed ? '<span style="color: var(--status-amber); font-weight: 700;">🔓 Keys Revealed in Editor (Click 🔒 Hide Keys anytime)</span>' : '<span style="color: var(--status-emerald);">🔒 Keys Protected in Hardware Vault (Masked below)</span>'}
              </div>
            </div>
            <button type="button" id="btn-close-view-conf" class="hud-toggle-btn modal-close-btn" onclick="window.closeViewConfigModal()" title="Close (Esc)">✕</button>
          </div>

          ${isRenamed ? `
            <div style="margin-bottom: 12px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.12); border: 1px solid var(--accent-cyan); font-size: 12px; color: var(--text-main); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
              <div>
                🔄 <strong>Profile Upgrade / Rename Staged:</strong> <code>${escapeHtml(vc.filename)}</code> → <code style="color: var(--accent-cyan); font-weight: 700;">${escapeHtml(vc.newFilename)}</code>
                (${vc.keepOld !== false ? 'Keeping old profile as fallback copy' : 'Will remove old profile after saving'})
              </div>
              <button type="button" class="hud-toggle-btn" onclick="window.toggleViewConfigKeepOld()" style="font-size: 11px; padding: 3px 9px; color: var(--accent-cyan);">
                ${vc.keepOld !== false ? '📁 Keep Old File: YES (Click to Delete Old)' : '🗑️ Delete Old File: YES (Click to Keep Old)'}
              </button>
            </div>
          ` : ''}

          ${vc.validationError ? `
            <div id="view-conf-validation-banner" style="margin-bottom: 12px; padding: 12px 14px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.14); border: 1.5px solid var(--status-coral); color: var(--text-main); font-size: 12.5px; line-height: 1.45;">
              <div style="font-weight: 800; color: var(--status-coral); margin-bottom: 4px;">
                ⚠️ Key / Configuration Validation Issue ${vc.validationField ? '(' + escapeHtml(vc.validationField) + ')' : ''}
              </div>
              <div>${escapeHtml(vc.validationError)}</div>
              <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 4px;">
                Fix the issue directly in the editor below (click <strong>🔓 Reveal Keys</strong> if you need to inspect or edit key lines) and click <strong>💾 Save &amp; Protect in Vault</strong> again.
              </div>
            </div>
          ` : ''}

          ${vc.conflictMessage && !vc.validationError ? `
            <div id="view-conf-conflict-banner" style="margin-bottom: 12px; padding: 12px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.14); border: 1.5px solid var(--status-amber); color: var(--text-main); font-size: 12.5px; line-height: 1.45; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
              <div>
                <div style="font-weight: 800; color: var(--status-amber); margin-bottom: 2px;">⚠️ Profile Updated in Another Session</div>
                <div>${escapeHtml(vc.conflictMessage)}</div>
              </div>
              <button type="button" class="hud-toggle-btn" onclick="window.viewConfigModal('${escapeJsAttr(vc.filename)}')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.55); font-weight: 800; white-space: nowrap;">
                🔄 Reload Latest
              </button>
            </div>
          ` : ''}

          <div style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 8px; line-height: 1.4;">
            Edit endpoints, DNS, MTU (1200–1500), AllowedIPs, or keys directly below, or click <strong>📤 Replace / Upgrade from File</strong> if your network administrator sent an updated config file. When you save, WGOPilot validates all keys and automatically encrypts them in the AES-256 Hardware Vault.
          </div>

          <div id="view-conf-mtu-ipv6-warn">${buildConfMtuBannerHtml(vc.content)}</div>

          <textarea id="view-conf-textarea" class="cockpit-input" spellcheck="false" style="width: 100%; height: 260px; background: var(--bg-input); border: 1px solid ${vc.validationError ? 'var(--status-coral)' : 'var(--border-subtle)'}; border-radius: var(--radius-sm); color: var(--accent-cyan); font-family: var(--font-mono); font-size: 12px; line-height: 1.5; padding: 12px; resize: vertical; margin-bottom: 14px;">${escapeHtml(vc.content)}</textarea>
          <input type="file" id="replace-conf-file-input" accept=".conf,.ovpn" style="display: none;">

          <div style="display: flex; gap: 8px; justify-content: space-between; align-items: center; flex-wrap: wrap;">
            <div class="u-flex-wrap-gap8">
              <button type="button" id="btn-toggle-reveal-keys" class="hud-toggle-btn" onclick="window.toggleViewConfigKeys()" style="color: ${vc.keysRevealed ? 'var(--status-emerald)' : 'var(--status-amber)'}; border-color: ${vc.keysRevealed ? 'rgba(16, 185, 129, 0.45)' : 'rgba(245, 158, 11, 0.45)'}; font-weight: 800;">
                ${vc.keysRevealed ? '🔒 Hide Keys' : '🔓 Reveal Keys'}
              </button>
              <button type="button" id="btn-replace-conf-file" class="hud-toggle-btn" onclick="document.getElementById('replace-conf-file-input')?.click()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Import a replacement or updated .conf/.ovpn file from your computer and encrypt its keys in the Hardware Vault">
                📤 Replace / Upgrade from File
              </button>
            </div>
            <div class="u-flex-wrap-gap8">
              <button type="button" id="btn-copy-view-conf" class="hud-toggle-btn" style="color: var(--text-main); font-weight: 700;">📋 Copy</button>
              <button type="button" class="hud-toggle-btn" onclick="window.exportConfigWithKeys('${escapeJsAttr(vc.filename)}')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700;">${isOvpnModal ? '📥 Export .ovpn' : '📥 Export .conf'}</button>
              <button type="button" class="hud-toggle-btn" onclick="window.closeViewConfigModal()" style="padding: 6px 14px; font-weight: 700; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08);">✕ Cancel / Close</button>
              <button type="button" id="btn-save-view-conf" class="hud-toggle-btn" onclick="window.saveViewConfigModal()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 16px;">💾 Save &amp; Protect in Vault</button>
            </div>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', viewConfHtml);

    document.getElementById('view-conf-textarea')?.addEventListener('input', (e) => {
      if (!state.viewConfigModal) return;
      state.viewConfigModal.content = e.target.value;
      state.viewConfigModal.dirty = (state.viewConfigModal.content !== state.viewConfigModal.initialContent) || Boolean(state.viewConfigModal.newFilename && state.viewConfigModal.newFilename !== state.viewConfigModal.filename);
      const dirtyBadge = document.getElementById('view-conf-dirty-badge');
      if (dirtyBadge) dirtyBadge.style.display = state.viewConfigModal.dirty ? 'inline-flex' : 'none';
      const warnSlot = document.getElementById('view-conf-mtu-ipv6-warn');
      if (warnSlot) warnSlot.innerHTML = buildConfMtuBannerHtml(e.target.value);
    });
    document.getElementById('replace-conf-file-input')?.addEventListener('change', (e) => {
      const f = e.target.files?.[0];
      if (f) window.handleReplaceConfigFromFile(f);
      e.target.value = '';
    });
    document.getElementById('btn-copy-view-conf')?.addEventListener('click', (e) => {
      const txt = document.getElementById('view-conf-textarea');
      if (txt) {
        copyTextWithAutoClear(txt.value, {
          autoClearSeconds: 60,
          label: state.viewConfigModal?.keysRevealed ? 'Configuration' : 'Masked configuration',
          btnEl: e.currentTarget
        });
      }
    });
  }

  // Render Support Email Composer Modal (Hybrid Local Mailto + Direct Router SMTPS with Request ID)
  if (state.supportEmailModal && state.supportEmailModal.open) {
    const m = state.supportEmailModal;
    const cfg = state.notifications?.config || {};
    const smtpConfigured = Boolean(cfg.smtp_host && cfg.smtp_from && cfg.smtp_pass_set);
    const supModalHtml = `
      <div id="support-email-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1750;">
        <div class="cockpit-modal" style="max-width: 720px; width: 95%; border-color: var(--accent-cyan); position: relative; max-height: 90vh; overflow-y: auto;">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 14px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 12px;">
            <div>
              <div style="font-size: 16px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                <span>✉️</span>
                <span>Support Email Composer</span>
                <span class="badge-pass" style="font-size: 11px; font-family: var(--font-mono);">ID: ${escapeHtml(m.reqId)}</span>
              </div>
              <div class="u-card-sub-mt3">
                Your <strong>Router Support Request ID</strong> and sanitized diagnostic summary are pre-populated below. Choose whether to open in your own email app (zero router storage) or send directly via Router SMTPS.
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeSupportEmailModal()" title="Close / Cancel (Esc)">✕</button>
          </div>

          <!-- Two Delivery Choices Banner -->
          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 12px; margin-bottom: 14px;">
            <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: rgba(16, 185, 129, 0.08); border: 1px solid rgba(16, 185, 129, 0.38);">
              <div style="font-size: 12.5px; font-weight: 800; color: var(--status-emerald);">
                🛡️ Option A: Open in My Default Email App (Recommended)
              </div>
              <div style="font-size: 11.5px; color: var(--text-main); margin-top: 4px; line-height: 1.45;">
                <strong>Zero Credentials Stored on Router.</strong> Copies the full pre-filled message &amp; redacted report to your clipboard and opens your computer or phone's email client with the Subject and Request ID ready.
              </div>
            </div>
            <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.38); display: flex; flex-direction: column; justify-content: space-between; gap: 8px;">
              <div>
                <div style="font-size: 12.5px; font-weight: 800; color: var(--accent-cyan);">
                  📤 Option B: Send Directly from Router via SMTPS
                </div>
                <div style="font-size: 11.5px; color: var(--text-main); margin-top: 4px; line-height: 1.45;">
                  Uses your AES-256 Hardware Vault SMTPS credentials (${smtpConfigured ? `<span style="color: var(--status-emerald); font-weight: 700;">Configured: ${escapeHtml(cfg.smtp_from)}</span>` : '<span style="color: var(--status-amber); font-weight: 700;">Not Configured Yet</span>'}). Automatically bypasses a downed VPN tunnel via physical WAN.
                </div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.openSmtpVaultSetupModal()" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);">
                  🔒 ${smtpConfigured ? 'Manage / Edit SMTPS Vault' : 'Configure SMTPS Vault'}
                </button>
              </div>
            </div>
          </div>

          <!-- Highlighted Bot Subject vs. Body Requirement Notice -->
          <div style="padding: 9px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); margin-bottom: 10px; font-size: 11.5px; color: var(--text-main); line-height: 1.45;">
            <strong style="color: var(--status-amber);">🤖 Bot Subject Line Requirement (Subject vs. Body Priority):</strong>
            The Automated Key Bot reads the <strong>Subject line first</strong> (before checking the message body) and requires a valid <code style="color: var(--accent-cyan); font-weight: 700;">REQ-XXXX-XXXX</code> ID (currently <code style="color: var(--status-emerald); font-weight: 700;">${escapeHtml(m.reqId)}</code>). <strong>Keep <code class="u-text-cyan">${escapeHtml(m.reqId)}</code> in the Subject line</strong>—if removed from the Subject, the bot falls back to the first <code>REQ-XXXX-XXXX</code> found in the body (or rejects the email if missing from both).
          </div>

          <div class="grid-2" style="gap: 12px; margin-bottom: 12px;">
            <div>
              <label class="form-label">${window.isDiscreetModeActive?.() ? 'Recipient Email Address(es)' : 'Recipient Email Address(es) (Pre-Filled: Automated Unlock Key Bot)'}</label>
              <input type="text" id="sup-email-to" class="cockpit-input" placeholder="${window.isDiscreetModeActive?.() ? 'support@example.com' : 'wgopilot.keybot@gmail.com'}" value="${escapeHtml(m.toEmail || (window.isDiscreetModeActive?.() ? '' : 'wgopilot.keybot@gmail.com'))}">
            </div>
            <div>
              <label class="form-label">Auto-Generated Subject Line (Read-Only — Includes <code class="u-text-cyan">${escapeHtml(m.reqId)}</code>)</label>
              <input type="text" id="sup-email-subject" class="cockpit-input" readonly style="font-family: var(--font-mono); font-size: 12px; opacity: 0.9; cursor: default;" value="${escapeHtml(m.subject)}">
            </div>
          </div>

          <div style="margin-bottom: 12px;">
            <label class="form-label">Brief Description of What Happened (Sent via Both Option A &amp; Option B)</label>
            <input type="text" id="sup-email-note" class="cockpit-input" placeholder="e.g. Tunnel connects but streaming device on ${getDynamicLanExampleIp(50)} cannot resolve DNS..." value="${escapeHtml(m.userNote || '')}">
          </div>

          <div style="margin-bottom: 14px;">
            <label class="form-label">Pre-Populated Email Body Preview (Read-Only — Request ID + Redacted Report)</label>
            <textarea id="sup-email-body" class="cockpit-input" readonly style="width: 100%; height: 210px; font-family: var(--font-mono); font-size: 11.5px; line-height: 1.45; padding: 10px 12px; resize: vertical; opacity: 0.92;">${escapeHtml(m.bodyPreview)}</textarea>
          </div>

          <div class="u-divider-top">
            <button type="button" class="hud-toggle-btn" onclick="window.closeSupportEmailModal()" style="padding: 8px 16px; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08); font-weight: 700;">
              ✕ Cancel
            </button>
            <div style="display: flex; gap: 10px; flex-wrap: wrap;">
              <button type="button" class="hud-toggle-btn" onclick="window.openSupportMailtoClient()" style="background: rgba(16, 185, 129, 0.16); border-color: var(--status-emerald); color: var(--status-emerald); font-weight: 800; padding: 8px 16px;">
                ✉️ Open in My Default Email App (Zero Router Storage)
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.sendSupportEmailViaRouter()" ${m.sending ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
                ${m.sending ? '⏳ Sending via SMTPS...' : '📤 Send Directly via Router SMTPS'}
              </button>
            </div>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', supModalHtml);
  }

  // Render Quick SMTPS Hardware Vault Setup Modal (with Explicit Privacy Consent & Cancel Option)
  if (state.smtpVaultModal && state.smtpVaultModal.open) {
    const cfg = state.notifications?.config || {};
    const sv = state.smtpVaultModal;
    const smtpVaultHtml = `
      <div id="smtp-vault-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1800;">
        <div class="cockpit-modal" style="max-width: 640px; width: 95%; border-color: var(--accent-cyan); position: relative; max-height: 90vh; overflow-y: auto;">
          <div class="u-divider-hdr">
            <div>
              <div style="font-size: 16px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                <span>🔒 SMTPS Email Hardware Vault Setup</span>
                <button type="button" class="card-help-btn" onclick="window.showHelpModal('notif-engine')" title="Learn about SMTPS Email Hardware Vault Setup">ℹ️ Help</button>
              </div>
              <div class="u-card-sub">
                Configure outbound TLS email for router notifications and 1-click Support report delivery
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeSmtpVaultSetupModal()" title="Close / Cancel (Esc)">✕</button>
          </div>

          <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding: 9px 12px; border-radius: var(--radius-sm); background: var(--bg-surface-subtle); border: 1px solid var(--border-subtle); margin-bottom: 12px;">
            <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
              <span style="font-size: 11px; font-weight: 700; color: var(--text-dim); text-transform: uppercase;">SMTPS Engine:</span>
              ${cfg.smtp_engine_installed
                ? `<span class="badge-pass" style="font-size: 11px;">🟢 Ready (${escapeHtml(cfg.smtp_engine_bin || 'curl/msmtp')})</span>`
                : '<span class="badge-warn" style="font-size: 11px;">🟡 Not Installed (~96 KB msmtp)</span>'}
            </div>
            ${!cfg.smtp_engine_installed ? `
              <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.installSmtpEngineUI?.()" ${state.notifications?.installingSmtp ? 'disabled' : ''}>
                ${state.notifications?.installingSmtp ? '⏳ Installing...' : '📦 Install msmtp (~96 KB)'}
              </button>
            ` : ''}
          </div>

          <!-- Explicit Consent Warning -->
          <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.1); border: 1.5px solid rgba(245, 158, 11, 0.45); margin-bottom: 14px; font-size: 12px; color: var(--text-main); line-height: 1.5;">
            <strong style="color: var(--status-amber);">🔒 Hardware Vault Storage Consent:</strong><br>
            Saving below stores your Sender Email, Recipient Email, and SMTP App Password inside your router's encrypted <strong>AES-256-CBC Hardware Vault</strong> (<code>${escapeHtml(COCKPIT_DEFAULTS.PATHS.VAULT)}</code>, <code>0600</code> permissions).<br>
            • Always use a revocable <strong>App-Specific Password</strong> (never your primary email password).<br>
            • If you <strong>do not</strong> want your email address or App Password stored on the router, click <strong>"✕ Cancel — Do Not Store on Router"</strong> below.
          </div>

          <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: 12px;">
            <div style="display: flex; gap: 6px; flex-wrap: wrap; align-items: center;">
              <span style="font-size: 11px; color: var(--text-muted); font-weight: 700;">Presets:</span>
              <button type="button" class="hud-toggle-btn" onclick="window.applySmtpPreset('gmail', 'modal-smtp')" style="font-size: 11px; padding: 4px 8px;">Gmail</button>
              <button type="button" class="hud-toggle-btn" onclick="window.applySmtpPreset('icloud', 'modal-smtp')" style="font-size: 11px; padding: 4px 8px;">iCloud</button>
              <button type="button" class="hud-toggle-btn" onclick="window.applySmtpPreset('outlook', 'modal-smtp')" style="font-size: 11px; padding: 4px 8px;">Outlook</button>
              <button type="button" class="hud-toggle-btn" onclick="window.applySmtpPreset('fastmail', 'modal-smtp')" style="font-size: 11px; padding: 4px 8px;">Fastmail</button>
              <button type="button" class="hud-toggle-btn" onclick="window.applySmtpPreset('yahoo', 'modal-smtp')" style="font-size: 11px; padding: 4px 8px;">Yahoo</button>
            </div>
            ${(cfg.smtp_from || cfg.smtp_host || cfg.smtp_pass_set) ? `
              <button type="button" class="hud-toggle-btn" onclick="window.shredSmtpCredentialsUI(false)" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); font-size: 11px; font-weight: 800; padding: 4px 10px;">
                🗑️ Clear Stored Email &amp; Vault Credentials
              </button>
            ` : ''}
          </div>

          <div class="grid-2" style="gap: 12px; margin-bottom: 12px;">
            <div>
              <label class="form-label">SMTP Server Host</label>
              <input type="text" id="modal-smtp-host" class="cockpit-input" placeholder="smtp.gmail.com" value="${escapeHtml(cfg.smtp_host || '')}">
            </div>
            <div>
              <label class="form-label">Port &amp; TLS Mode</label>
              <div style="display: flex; gap: 6px;">
                <input type="number" id="modal-smtp-port" class="cockpit-input" style="width: 90px; font-family: var(--font-mono);" value="${escapeHtml(cfg.smtp_port || (COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ?? 587))}">
                <select id="modal-smtp-sec" class="cockpit-select" style="flex: 1;">
                  <option value="starttls" ${(cfg.smtp_security || 'starttls') === 'starttls' ? 'selected' : ''}>STARTTLS (:${COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ?? 587})</option>
                  <option value="tls" ${(cfg.smtp_security === 'tls' || cfg.smtp_security === 'smtps') ? 'selected' : ''}>Implicit TLS (:${COCKPIT_DEFAULTS.SMTP_PORT_TLS ?? 465})</option>
                </select>
              </div>
            </div>
            <div>
              <label class="form-label">Sender Email Address (From)</label>
              <input type="email" id="modal-smtp-from" class="cockpit-input" placeholder="you@domain.com" value="${escapeHtml(cfg.smtp_from || '')}">
            </div>
            <div>
              <label class="form-label">Default Recipient Email (To)</label>
              <input type="email" id="modal-smtp-to" class="cockpit-input" placeholder="you@domain.com" value="${escapeHtml(cfg.smtp_to || cfg.smtp_from || '')}">
            </div>
            <div>
              <label class="form-label">SMTP Username (Optional)</label>
              <input type="text" id="modal-smtp-user" class="cockpit-input" placeholder="Defaults to Sender Email" value="${escapeHtml(cfg.smtp_user || '')}">
            </div>
            <div>
              <label class="form-label">App-Specific Password (Vault)</label>
              <div class="secret-input-wrap">
                <input type="password" id="modal-smtp-pass" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.smtp_pass_set ? '•••••••• (Stored in Vault)' : '16-character App Password'}" value="">
                <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('modal-smtp-pass', this)" title="Show / Hide App Password (Copy & Right-Click Disabled)">👁️</button>
              </div>
            </div>
          </div>

          <div class="u-divider-top">
            <button type="button" class="hud-toggle-btn" onclick="window.closeSmtpVaultSetupModal()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08); font-weight: 800; padding: 8px 14px;">
              ✕ Cancel — Do Not Store on Router
            </button>
            <button type="button" class="hud-toggle-btn" onclick="window.saveSmtpVaultModal()" ${sv.saving ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
              ${sv.saving ? '⏳ Encrypting in Vault...' : '🔒 Encrypt & Save in Hardware Vault'}
            </button>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', smtpVaultHtml);
  }

  // On-Demand Single-Language Pack (i18n) Switcher & Offline Sideload Modal
  if (state.i18n?.modalOpen && typeof window.renderLanguageModalHtml === 'function') {
    container.insertAdjacentHTML('beforeend', window.renderLanguageModalHtml());
    notifyPopupRenderComplete();
  }

  // Quick Feature Setup Popup Card Modal
  if (state.quickSetupModal?.active && typeof window.renderQuickSetupModalHtml === 'function') {
    container.insertAdjacentHTML('beforeend', window.renderQuickSetupModalHtml());
    notifyPopupRenderComplete();
    const qsBackdrop = document.getElementById('quick-setup-modal-backdrop');
    bindFieldStateEditTracking(qsBackdrop);
  }

  // Guided Connection & Handshake Recovery Modal (H-02 & H-09)
  if (state.connectionRecoveryModal) {
    const rm = state.connectionRecoveryModal;
    const tgtLabel = rm.targetLabel || 'VPN Gateway';
    const reason = rm.reasonMsg || 'The WireGuard® / OpenVPN® handshake did not complete within the timeout window.';
    const ksActive = Boolean(state.status?.kill_switch || state.status?.killswitch);
    const recoveryHtml = `
      <div id="connection-recovery-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1820;">
        <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 620px; width: 95%; border-color: ${ksActive ? 'var(--status-amber)' : 'var(--status-coral)'}; position: relative;">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 14px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 12px;">
            <div>
              <div style="font-size: 16px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                <span>⚠️</span> Guided Connection &amp; Handshake Recovery
              </div>
              <div class="u-card-sub-mt3">
                Destination: <strong style="color: var(--accent-cyan); font-family: var(--font-mono);">${escapeHtml(tgtLabel)}</strong>
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeConnectionRecoveryModal()" title="Close Recovery Modal">✕</button>
          </div>

          <div style="margin-bottom: 16px; padding: 12px 14px; border-radius: var(--radius-sm); background: ${ksActive ? 'rgba(245, 158, 11, 0.1)' : 'rgba(239, 68, 68, 0.12)'}; border: 1.5px solid ${ksActive ? 'var(--status-amber)' : 'var(--status-coral)'};">
            <div style="font-size: 13px; font-weight: 700; color: ${ksActive ? 'var(--status-amber)' : 'var(--status-coral)'}; display: flex; align-items: center; gap: 6px;">
              ${ksActive
                ? '<span>🔒</span> Cabin Seal (Kill Switch) is Active — Zero Leaks'
                : '<span>⚠️</span> Cabin Seal (Kill Switch) is OFF — Traffic May Use Direct ISP WAN'}
            </div>
            <div style="font-size: 12px; color: var(--text-main); margin-top: 4px; line-height: 1.45;">
              ${escapeHtml(reason)}
            </div>
            <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 6px;">
              ${ksActive
                ? 'Your internet traffic remains strictly sealed by firewall rules to prevent IP leaks. Use the guided in-place tools below to recover your connection without bouncing through menus.'
                : 'Cabin Seal (Kill Switch) is currently disabled, so unencrypted internet traffic is NOT blocked while the VPN is down. Reconnect below or enable Cabin Seal for leak protection.'}
            </div>
          </div>

          <div class="u-label-caps-mb10">
            In-Place Recovery Actions:
          </div>

          <div style="display: flex; flex-direction: column; gap: 10px; margin-bottom: 16px;">
            <button type="button" class="hud-toggle-btn" onclick="window.retryConnectionRecoveryUI()" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 16px; justify-content: flex-start; text-align: left; gap: 10px; white-space: normal; width: 100%; height: auto;">
              <span style="font-size: 16px;">🔄</span>
              <div>
                <div style="font-size: 13px;">Retry Connection Now</div>
                <div style="font-size: 11px; font-weight: normal; opacity: 0.85;">Re-trigger tunnel handshake to ${escapeHtml(tgtLabel)}</div>
              </div>
            </button>

            <button type="button" class="hud-toggle-btn" onclick="window.closeConnectionRecoveryModal(); window.openCardPopup('maint-autopilot');" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 9px 16px; justify-content: flex-start; text-align: left; gap: 10px; white-space: normal; width: 100%; height: auto;">
              <span style="font-size: 16px;">⚡</span>
              <div>
                <div style="font-size: 13px;">Open Warm Standby &amp; Failover</div>
                <div style="font-size: 11px; color: var(--text-muted); font-weight: normal;">Switch to warm backup server or tune Autopilot failover thresholds</div>
              </div>
            </button>

            <button type="button" class="hud-toggle-btn" onclick="window.closeConnectionRecoveryModal(); window.openCardPopup('settings-vault');" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; padding: 9px 16px; justify-content: flex-start; text-align: left; gap: 10px; white-space: normal; width: 100%; height: auto;">
              <span style="font-size: 16px;">🔑</span>
              <div>
                <div style="font-size: 13px;">Check Hardware Vault Keys &amp; Credentials</div>
                <div style="font-size: 11px; color: var(--text-muted); font-weight: normal;">Verify WireGuard® private keys or OpenVPN® service credentials in Vault</div>
              </div>
            </button>

            <button type="button" class="hud-toggle-btn" onclick="window.closeConnectionRecoveryModal(); window.openQuickSetupModal('qs-restricted-wifi');" style="color: var(--text-main); border-color: var(--border-subtle); font-weight: 700; padding: 9px 16px; justify-content: flex-start; text-align: left; gap: 10px; white-space: normal; width: 100%; height: auto;">
              <span style="font-size: 16px;">🏨</span>
              <div>
                <div style="font-size: 13px;">Connect Safely on Hotel &amp; Public Wi-Fi</div>
                <div style="font-size: 11px; color: var(--text-muted); font-weight: normal;">Use HTTPS port :443, safe packet size, and hotel MAC privacy for strict Wi-Fi</div>
              </div>
            </button>

            <button type="button" class="hud-toggle-btn" onclick="window.closeConnectionRecoveryModal(); window.openCardPopup('settings-card-network');" style="color: var(--text-main); border-color: var(--border-subtle); font-weight: 700; padding: 9px 16px; justify-content: flex-start; text-align: left; gap: 10px; white-space: normal; width: 100%; height: auto;">
              <span style="font-size: 16px;">📐</span>
              <div>
                <div style="font-size: 13px;">Network, MTU &amp; DNS Tuning</div>
                <div style="font-size: 11px; color: var(--text-muted); font-weight: normal;">Tune tunnel MSS clamping, WAN gateway detection, and DNS resolvers</div>
              </div>
            </button>
          </div>

          <div style="display: flex; justify-content: flex-end; border-top: 1px solid var(--border-subtle); padding-top: 12px;">
            <button type="button" class="hud-toggle-btn" onclick="window.closeConnectionRecoveryModal()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); font-weight: 700; padding: 7px 16px;">
              ✕ Dismiss
            </button>
          </div>
        </div>
      </div>
    `;
    container.insertAdjacentHTML('beforeend', recoveryHtml);
    notifyPopupRenderComplete();
  }

  // Centered Glossary Term Definition Pop-Up Modal (z-index 2150 sits above Card Help & Logbook modals)
  if (state.glossaryTermModal?.open) {
    const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
    const term = glossaryList.find(t => t && t.id === state.glossaryTermModal.termId);
    if (term) {
      const cardMeta = term.cardId && CARD_POPUP_META[term.cardId] ? CARD_POPUP_META[term.cardId] : null;
      const openCardAction = cardMeta
        ? `if (state.helpModal && window.openPopupFromHelp) { window.closeGlossaryTermModal(); window.openPopupFromHelp('${escapeJsAttr(term.cardId)}'); } else { window.closeGlossaryTermModal(); window.openCardPopup('${escapeJsAttr(term.cardId)}'); }`
        : '';
      const openWizardAction = term.wizardId
        ? `window.closeGlossaryTermModal(); if (state.helpModal && window.dismissHelpModalSafely) { window.dismissHelpModalSafely().then(() => window.openQuickSetupModal('${escapeJsAttr(term.wizardId)}')); } else { window.openQuickSetupModal('${escapeJsAttr(term.wizardId)}'); }`
        : '';
      const glossaryModalHtml = `
        <div id="glossary-term-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 2150; display: flex; align-items: center; justify-content: center;" onclick="if (event.target === this) window.closeGlossaryTermModal()">
          <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 600px; width: calc(100vw - 28px); border-color: var(--accent-cyan); position: relative;">
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; margin-bottom: 14px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 12px;">
              <div>
                <div class="u-flex-center-wrap">
                  <span style="font-size: 20px;">🔤</span>
                  <span style="font-size: 16.5px; font-weight: 800; color: var(--text-main);">${escapeHtml(term.term)}</span>
                  ${term.category ? `<span class="badge-neutral" style="font-size: 10.5px; color: var(--accent-cyan); border: 1px solid rgba(0, 180, 216, 0.35); background: rgba(0, 180, 216, 0.1);">${escapeHtml(term.category)}</span>` : ''}
                </div>
              </div>
              <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeGlossaryTermModal()" title="Close (Esc)">✕</button>
            </div>

            <div style="background: rgba(16, 185, 129, 0.08); border-left: 3px solid var(--status-emerald); padding: 12px 14px; border-radius: var(--radius-sm); margin-bottom: 12px;">
              <div style="font-size: 12px; font-weight: 800; color: var(--status-emerald); margin-bottom: 5px;">
                🟢 Definition
              </div>
              <div style="font-size: 13px; color: var(--text-main); line-height: 1.55;">
                ${escapeHtml(term.definition || '')}
              </div>
            </div>

            <div style="background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); padding: 12px 14px; border-radius: var(--radius-sm); margin-bottom: 16px;">
              <div style="font-size: 12px; font-weight: 800; color: var(--accent-cyan); margin-bottom: 5px;">
                🛠️ Technical Description
              </div>
              <div style="font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
                ${escapeHtml(term.technical || '')}
              </div>
            </div>

            <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; border-top: 1px solid var(--border-subtle); padding-top: 12px; flex-wrap: wrap;">
              <div class="u-flex-wrap-gap8">
                ${cardMeta ? `
                  <button type="button" class="hud-toggle-btn" onclick="${openCardAction}" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 12px; padding: 6px 12px;">
                    🪟 Open ${escapeHtml(cardMeta.title)}
                  </button>
                ` : ''}
                ${term.wizardId ? `
                  <button type="button" class="hud-toggle-btn" onclick="${openWizardAction}" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45); font-weight: 700; font-size: 12px; padding: 6px 12px;">
                    🚀 Launch Wizard
                  </button>
                ` : ''}
                <button type="button" class="hud-toggle-btn" onclick="window.jumpToGlossaryTermInKb('${escapeJsAttr(term.id)}')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 6px 14px;">
                  📖 View &amp; Center in Full A–Z Glossary
                </button>
              </div>
              <button type="button" class="hud-toggle-btn" onclick="window.closeGlossaryTermModal()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); font-weight: 700; font-size: 12px; padding: 6px 14px;">
                ✕ Close
              </button>
            </div>
          </div>
        </div>
      `;
      container.insertAdjacentHTML('beforeend', glossaryModalHtml);
      notifyPopupRenderComplete();
    }
  }

  const qsBack = document.getElementById('quick-setup-modal-backdrop');
  if (qsBack) bindFieldStateEditTracking(qsBack);
}
window.renderGlobalModals = renderGlobalModals;

export async function dismissHelpModalSafely() {
  const txtArea = document.getElementById('modal-note-text');
  const currentText = txtArea ? txtArea.value : '';
  const savedText = state.modalNote?.text || '';
  const topic = state.modalNote?.topic || state.helpModal || '';
  if (topic && currentText.trim() !== savedText.trim()) {
    const shouldSave = await showCockpitConfirm(
      `You have unsaved edits in your personal note for "${topic}". Would you like to save your note before closing Card Help?`,
      {
        title: '📝 Save Unsaved Card Help Note?',
        confirmText: '💾 Save Note & Close',
        cancelText: 'Discard Edits & Close',
        danger: false
      }
    );
    if (shouldSave && typeof window.saveModalNote === 'function') {
      await window.saveModalNote();
    }
  }
  closeHelpModal();
}
window.dismissHelpModalSafely = dismissHelpModalSafely;

export async function openLogbookFromHelpNote(fromKbPage = false) {
  const topic = fromKbPage ? (state.selectedWebDocTopic || 'quick-start') : (state.helpModal || state.modalNote?.topic || 'general');
  const docTitle = DOCS_TOPICS[topic]?.title || topic;
  const txtArea = document.getElementById(fromKbPage ? 'doc-note-editor' : 'modal-note-text');
  const currentText = txtArea ? txtArea.value : (fromKbPage ? (state.docNoteContent || '') : (state.modalNote?.text || ''));
  const savedText = fromKbPage ? (state.docNoteContent || '') : (state.modalNote?.text || '');

  if (currentText.trim() !== savedText.trim()) {
    const saveInHelpToo = await showCockpitConfirm(
      `You haven't saved your note in ${fromKbPage ? 'this Knowledge Base topic' : 'Card Help'} (${topic}) yet.\n\nWould you like to save this note in ${fromKbPage ? 'Knowledge Base Help' : 'Card Help'} as well before opening Pilot's Logbook & Notes?`,
      {
        title: '📝 Save Note in Card Help Too?',
        confirmText: '💾 Save in Help & Open Logbook',
        cancelText: 'Just Open Logbook (Don\'t Save Here)',
        danger: false
      }
    );
    if (saveInHelpToo) {
      if (fromKbPage && typeof window.saveDocNote === 'function') {
        const savedOk = await window.saveDocNote();
        if (savedOk === false) return;
      } else if (typeof window.saveModalNote === 'function') {
        const savedOk = await window.saveModalNote();
        if (savedOk === false) return;
      }
    }
  }

  const returnToHelpTopic = fromKbPage ? '' : (state.helpModal || '');
  if (returnToHelpTopic) {
    state.helpModal = null;
  }

  let pages = ['general'];
  try {
    const res = await ubus.call('wgopilot', 'listNotes');
    const rawList = Array.isArray(res?.notes) ? res.notes.map(item => (typeof item === 'string' ? item : item.topic)).filter(Boolean) : [];
    if (rawList.length > 0) pages = rawList;
  } catch (e) {}
  if (!pages.includes('general')) pages.unshift('general');

  const cleanSubTitle = String(docTitle || topic).replace(/\s*\(Card Help\)\s*/i, '').trim();

  const initialPage = pages.includes(topic) ? topic : 'general';
  const initialNote = (currentText || '').trim();
  state.logbookQuickModal = {
    open: true,
    sourceTopic: topic,
    sourceTitle: docTitle,
    returnToHelpTopic,
    pages,
    selectedPage: initialPage,
    subtopic: cleanSubTitle,
    saveMode: 'append',
    newPageName: '',
    noteText: currentText || '',
    savedSnapshot: JSON.stringify({ page: initialPage, sub: cleanSubTitle, text: initialNote }),
    hasSavedAtLeastOnce: false,
    saving: false
  };
  renderContentArea();
}
window.openLogbookFromHelpNote = openLogbookFromHelpNote;

window.updateModalNoteCounter = function(el) {
  const txt = el ? el.value : '';
  const len = txt.length;
  const over = len > 65536;
  const badge = document.getElementById('modal-note-char-count');
  if (badge) {
    badge.style.color = over ? 'var(--status-coral)' : 'var(--text-dim)';
    badge.style.fontWeight = over ? '800' : '400';
    badge.innerText = `${len.toLocaleString()} / 65,536 chars (${(len / 1024).toFixed(1)} / 64 KB)`;
  }
};

window.copyModalNote = function() {
  const txtArea = document.getElementById('modal-note-text');
  const txt = txtArea ? txtArea.value : (state.modalNote?.text || '');
  if (!txt) {
    showToast('Note is empty — nothing to copy.', 'warning');
    return;
  }
  window.copyTextToClipboard(txt, '📋 Copied Card Help note to clipboard!');
};

window.clearModalNote = async function() {
  const topic = state.modalNote?.topic || state.helpModal;
  const txtArea = document.getElementById('modal-note-text');
  if (!txtArea || (!txtArea.value && !state.modalNote?.text)) {
    showToast('Note is already empty.', 'info');
    return;
  }
  if (!(await showCockpitConfirm(`Clear your personal note for "${topic}"?`, { title: '🧹 Clear Card Help Note', confirmText: '🧹 Clear Note', danger: true }))) return;
  txtArea.value = '';
  window.updateModalNoteCounter(txtArea);
  await window.saveModalNote();
};

window.downloadModalNote = function() {
  const topic = state.modalNote?.topic || state.helpModal || 'note';
  const txtArea = document.getElementById('modal-note-text');
  const txt = txtArea ? txtArea.value : (state.modalNote?.text || '');
  if (!txt.trim()) {
    showToast('Note is empty — enter some text before downloading.', 'warning');
    return;
  }
  const dateStamp = new Date().toISOString().slice(0, 10);
  const content = [
    '======================================================================',
    `WGOPilot™ Card Help Personal Note — Topic: "${topic}"`,
    `Exported: ${new Date().toLocaleString()}`,
    '======================================================================',
    '',
    txt.trim(),
    ''
  ].join('\r\n');
  if (typeof window.triggerTextFileDownload === 'function') {
    window.triggerTextFileDownload(`wgopilot-help-note-${topic}-${dateStamp}.txt`, content);
  }
  showToast(`📥 Downloaded note for "${topic}"!`, 'success');
};

export function onLogbookQuickPageChange(val) {
  if (!state.logbookQuickModal) return;
  const noteEl = document.getElementById('logbook-quick-note-text');
  if (noteEl) state.logbookQuickModal.noteText = noteEl.value;
  const subEl = document.getElementById('logbook-quick-subtopic');
  if (subEl) state.logbookQuickModal.subtopic = subEl.value;
  const modeEl = document.getElementById('logbook-quick-save-mode');
  if (modeEl) state.logbookQuickModal.saveMode = modeEl.value;
  state.logbookQuickModal.selectedPage = val;
  renderContentArea();
  if (val === '__new__') {
    setTimeout(() => document.getElementById('logbook-quick-new-page')?.focus(), 50);
  }
}
window.onLogbookQuickPageChange = onLogbookQuickPageChange;

export async function saveLogbookQuickModal() {
  if (!state.logbookQuickModal || state.logbookQuickModal.saving) return;
  const lm = state.logbookQuickModal;
  const noteEl = document.getElementById('logbook-quick-note-text');
  const subEl = document.getElementById('logbook-quick-subtopic');
  const modeEl = document.getElementById('logbook-quick-save-mode');
  const newPageEl = document.getElementById('logbook-quick-new-page');
  const noteText = (noteEl ? noteEl.value : lm.noteText || '').trim();
  const subtopic = (subEl ? subEl.value : lm.subtopic || '').trim();
  const saveMode = modeEl ? modeEl.value : (lm.saveMode || 'append');

  let targetPage = lm.selectedPage || 'general';
  if (targetPage === '__new__') {
    const rawNew = (newPageEl ? newPageEl.value : lm.newPageName || '').trim().toLowerCase().replace(/[^a-z0-9_-]/g, '-').replace(/-+/g, '-').replace(/^-|-$/g, '');
    if (!rawNew) {
      showToast('Please enter a name for the new Logbook page.', 'warning');
      newPageEl?.focus();
      return;
    }
    targetPage = rawNew;
  }

  if (!noteText) {
    showToast('Please enter note text to save to the Logbook.', 'warning');
    noteEl?.focus();
    return;
  }

  lm.noteText = noteEl ? noteEl.value : lm.noteText;
  lm.subtopic = subEl ? subEl.value : lm.subtopic;
  lm.saveMode = saveMode;
  lm.saving = true;
  renderContentArea();
  try {
    const cleanSub = subtopic.replace(/^#+\s*/, '').trim();
    const formattedEntry = cleanSub && !noteText.startsWith('## ') ? `## ${cleanSub}\n${noteText}` : noteText;
    let finalNote = formattedEntry;
    let appendMtime;
    if (saveMode === 'append' && lm.selectedPage !== '__new__') {
      const existingRes = await ubus.call('wgopilot', 'getNotes', { topic: targetPage }).catch(() => null);
      if (existingRes && existingRes.mtime !== undefined) {
        appendMtime = recordNoteMtime(targetPage, existingRes.mtime);
      }
      const existingText = (existingRes?.note || '').trim();
      if (existingText && existingText !== formattedEntry) {
        finalNote = `${existingText}\n\n${formattedEntry}`;
      }
    }
    if (finalNote.length > 65536) {
      lm.saving = false;
      renderContentArea();
      const overBy = finalNote.length - 65536;
      await showCockpitConfirm(
        `Saving this note to page "${targetPage}" would bring the total page size to ${(finalNote.length / 1024).toFixed(1)} / 64 KB (${finalNote.length.toLocaleString()} characters), exceeding the maximum 64 KB (65,536 characters) page limit by ${overBy.toLocaleString()} characters.\n\nThe app cannot save the note as-is. Please shorten the note or select a new Logbook page.`,
        {
          title: '⚠️ Page Size Limit Exceeded (64 KB Max)',
          confirmText: 'Understood',
          hideCancel: true,
          danger: true
        }
      );
      return false;
    }
    const outcome = await saveNoteWithConcurrency(
      targetPage,
      finalNote,
      appendMtime !== undefined ? { baseMtimeOverride: appendMtime } : {}
    );
    if (!outcome.ok) {
      lm.saving = false;
      renderContentArea();
      if (!outcome.conflict && !outcome.busy) {
        showToast('Failed to save to Logbook: ' + (outcome.message || 'Unknown error'), 'error');
      }
      return false;
    }
    const listRes = await ubus.call('wgopilot', 'listNotes').catch(() => null);
    if (listRes?.notes) state.notes.list = listRes.notes;
    if (state.notes.activeTopic === targetPage) state.notes.currentContent = finalNote;
    if (cleanSub) state.notes.activeSubtopic = cleanSub;
    if (lm.sourceTopic === targetPage && state.modalNote?.topic === targetPage) {
      state.modalNote.text = finalNote;
    }
    if (!lm.pages.includes(targetPage)) lm.pages.push(targetPage);
    lm.selectedPage = targetPage;
    lm.newPageName = '';
    lm.noteText = noteText;
    lm.subtopic = cleanSub;
    lm.saving = false;
    lm.hasSavedAtLeastOnce = true;
    lm.savedSnapshot = JSON.stringify({ page: targetPage, sub: cleanSub, text: noteText });
    showToast(`📓 Saved note to Pilot's Logbook page "${targetPage}"! You can keep editing or click Done & Return.`, 'success');
    renderContentArea();
    return true;
  } catch (e) {
    lm.saving = false;
    renderContentArea();
    showToast('Failed to save to Logbook: ' + e.message, 'error');
    return false;
  }
}
window.saveLogbookQuickModal = saveLogbookQuickModal;

export async function closeLogbookQuickModal() {
  const lm = state.logbookQuickModal;
  if (!lm) return;
  const noteEl = document.getElementById('logbook-quick-note-text');
  const subEl = document.getElementById('logbook-quick-subtopic');
  const curText = (noteEl ? noteEl.value : lm.noteText || '').trim();
  const curSub = (subEl ? subEl.value : lm.subtopic || '').trim().replace(/^#+\s*/, '');
  const curPage = lm.selectedPage === '__new__'
    ? (document.getElementById('logbook-quick-new-page')?.value || lm.newPageName || '__new__').trim()
    : (lm.selectedPage || 'general');
  const curSnap = JSON.stringify({ page: curPage, sub: curSub, text: curText });
  const isDirty = curText.length > 0 && (!lm.hasSavedAtLeastOnce || curSnap !== lm.savedSnapshot);
  if (isDirty) {
    const shouldSave = await showCockpitConfirm(
      `You have unsaved changes in your Logbook note for page "${curPage}".\n\nWould you like to save your note to Pilot's Logbook before returning?`,
      {
        title: '📝 Unsaved Logbook Note',
        confirmText: '💾 Save & Return',
        cancelText: 'Don\'t Save & Return',
        danger: false
      }
    );
    if (shouldSave) {
      const ok = await saveLogbookQuickModal();
      if (!ok) return;
    }
  }
  const returnHelp = lm.returnToHelpTopic || '';
  state.logbookQuickModal = null;
  renderContentArea();
  if (returnHelp && typeof window.showHelpModal === 'function') {
    await window.showHelpModal(returnHelp);
  }
}
window.closeLogbookQuickModal = closeLogbookQuickModal;

window.findInterfaceMatches = findInterfaceMatches;
window.positionTopbarSearchPopover = positionTopbarSearchPopover;
window.highlightKbHtml = highlightKbHtml;
window.renderTopicWithHighlights = renderTopicWithHighlights;
window.scrollActiveKbHitIntoView = scrollActiveKbHitIntoView;
window.ensureCardPopupData = ensureCardPopupData;
window.renderCardPopupBody = renderCardPopupBody;
window.bindCardPopupEvents = bindCardPopupEvents;
window.renderCardPopupModal = renderCardPopupModal;

// ==============================================================================
// 3-Level App & Domain Bypass Tree Manager (Group -> App/Service -> Domains)
// ==============================================================================
export const DEFAULT_BYPASS_TREE = [
  {
    id: 'streaming',
    icon: '🎬',
    name: 'Streaming Services',
    apps: [
      { id: 'netflix', name: 'Netflix', icon: '🎬', domains: ['netflix.com', 'nflxvideo.net', 'nflximg.net', 'nflxext.com', 'netflixdnstest0.com'] },
      { id: 'prime', name: 'Prime Video', icon: '📺', domains: ['primevideo.com', 'amazonvideo.com', 'aiv-cdn.net', 'aiv-delivery.net', 'atv-ps.amazon.com'] },
      { id: 'disney', name: 'Disney+', icon: '🎞️', domains: ['disneyplus.com', 'bamgrid.com', 'dssott.com', 'disney-plus.net'] },
      { id: 'hulu', name: 'Hulu', icon: '🟢', domains: ['hulu.com', 'hulustream.com'] },
      { id: 'paramount', name: 'Paramount+', icon: '⛰️', domains: ['paramountplus.com', 'pplusstatic.com', 'cbsi.com', 'cbsivideo.com', 'cbsaavideo.com'] },
      { id: 'max', name: 'Max (HBO)', icon: '🎭', domains: ['max.com', 'hbomax.com', 'warnermediacdn.com', 'hbo.com'] },
      { id: 'peacock', name: 'Peacock TV', icon: '🦚', domains: ['peacocktv.com', 'peacock.com', 'nbcuni.com'] }
    ]
  },
  {
    id: 'fast_tv',
    icon: '📡',
    name: 'Free TV & Live Streaming',
    apps: [
      { id: 'tubi', name: 'Tubi', icon: '📺', domains: ['tubitv.com', 'tubi.io', 'tubi.video', 'adrise.tv'] },
      { id: 'plutotv', name: 'Pluto TV', icon: '🪐', domains: ['pluto.tv', 'plutotv.net'] },
      { id: 'rokuchannel', name: 'The Roku Channel', icon: '🟣', domains: ['rokuchannel.roku.com', 'roku.com', 'ravm.tv'] },
      { id: 'plex', name: 'Plex TV', icon: '▶️', domains: ['plex.tv', 'plex.direct'] }
    ]
  },
  {
    id: 'banking',
    icon: '🏦',
    name: 'Banking & Financial',
    apps: [
      { id: 'chase', name: 'Chase', icon: '🏦', domains: ['chase.com', 'jpmorganchase.com'] },
      { id: 'bofa', name: 'Bank of America', icon: '🏛️', domains: ['bankofamerica.com', 'bofa.com'] },
      { id: 'wellsfargo', name: 'Wells Fargo', icon: '🏦', domains: ['wellsfargo.com', 'wf.com'] },
      { id: 'capitalone', name: 'Capital One', icon: '💳', domains: ['capitalone.com'] },
      { id: 'citi', name: 'Citibank', icon: '🏦', domains: ['citi.com', 'citibank.com'] },
      { id: 'amex', name: 'American Express', icon: '💳', domains: ['americanexpress.com', 'aexp-static.com'] }
    ]
  },
  {
    id: 'ai_cloud',
    icon: '🤖',
    name: 'AI & Cloud Platforms',
    apps: [
      { id: 'google_ai', name: 'Google & Gemini', icon: '✨', domains: ['googleapis.com', 'daily-cloudcode-pa.googleapis.com', 'antigravity-unleash.goog', 'antigravity.google', 'googleusercontent.com', 'gstatic.com', 'accounts.google.com', 'gemini.google.com', 'dl.google.com'] },
      { id: 'openai', name: 'OpenAI / ChatGPT', icon: '🤖', domains: ['openai.com', 'chatgpt.com'] },
      { id: 'anthropic', name: 'Anthropic / Claude', icon: '🧠', domains: ['claude.ai', 'anthropic.com'] }
    ]
  },
  {
    id: 'gaming',
    icon: '🎮',
    name: 'Gaming & Consoles',
    apps: [
      { id: 'steam', name: 'Steam', icon: '🎮', domains: ['steampowered.com', 'steamcommunity.com', 'steamcontent.com', 'steamstatic.com'] },
      { id: 'playstation', name: 'PlayStation Network', icon: '🕹️', domains: ['playstation.com', 'playstation.net', 'sonyentertainmentnetwork.com'] },
      { id: 'xbox', name: 'Xbox Live', icon: '🟢', domains: ['xbox.com', 'xboxlive.com', 'live.com'] }
    ]
  }
];

function _cloneTree(tree) {
  return JSON.parse(JSON.stringify(Array.isArray(tree) && tree.length > 0 ? tree : DEFAULT_BYPASS_TREE));
}

export function getBypassTreeData() {
  const backendTree = state.splitTunnel?.bypass_tree;
  if (Array.isArray(backendTree) && backendTree.length > 0) {
    return backendTree;
  }
  return DEFAULT_BYPASS_TREE;
}
window.getBypassTreeData = getBypassTreeData;

export function ensureBypassTreeState(forceResyncFromActive = false) {
  const activeDoms = (state.splitTunnel?.domains || []).map(d => String(d).toLowerCase().trim()).filter(Boolean);
  if (!state.bypassTreeUI) {
    const initialTree = _cloneTree(getBypassTreeData());
    const expGroups = {};
    if (initialTree[0]) expGroups[initialTree[0].id] = true;
    state.bypassTreeUI = {
      tree: initialTree,
      selectedDomains: new Set(activeDoms),
      dirtySelection: false,
      expandedGroups: expGroups,
      expandedApps: {},
      searchFilter: '',
      targetGroupId: initialTree[0]?.id || 'streaming',
      mtime: Number(state.splitTunnel?.presetsMtime || 0) || 0
    };
  } else {
    if (Array.isArray(state.splitTunnel?.bypass_tree) && state.splitTunnel.bypass_tree.length > 0 && !state.bypassTreeUI.dirtyStructure) {
      state.bypassTreeUI.tree = _cloneTree(state.splitTunnel.bypass_tree);
      state.bypassTreeUI.mtime = Number(state.splitTunnel?.presetsMtime || state.bypassTreeUI.mtime || 0) || 0;
    }
    if (forceResyncFromActive || !state.bypassTreeUI.dirtySelection) {
      state.bypassTreeUI.selectedDomains = new Set(activeDoms);
      state.bypassTreeUI.dirtySelection = false;
    }
  }
  return state.bypassTreeUI;
}

export function syncBypassTreeCheckboxes(rootEl = document) {
  const scope = rootEl && typeof rootEl.querySelectorAll === 'function' ? rootEl : document;
  scope.querySelectorAll('input[type="checkbox"].bypass-tree-cb').forEach(cb => {
    const isIndet = cb.getAttribute('data-indeterminate') === '1';
    cb.indeterminate = isIndet;
  });
}
window.syncBypassTreeCheckboxes = syncBypassTreeCheckboxes;

function _captureBypassTreeInteractionState() {
  const active = document.activeElement;
  const activeId = (active && (active.id === 'bypass-tree-filter-input' || active.id === 'tree-discover-app-input')) ? active.id : '';
  const selStart = activeId ? active.selectionStart : null;
  const selEnd = activeId ? active.selectionEnd : null;
  const discVal = document.getElementById('tree-discover-app-input')?.value || '';
  return { activeId, selStart, selEnd, discVal };
}

function _restoreBypassTreeInteractionState(snap) {
  if (!snap) return;
  if (snap.discVal) {
    const dInp = document.getElementById('tree-discover-app-input');
    if (dInp && dInp.value !== snap.discVal) dInp.value = snap.discVal;
  }
  if (snap.activeId) {
    const inp = document.getElementById(snap.activeId);
    if (inp) {
      inp.focus();
      try {
        if (snap.selStart !== null) inp.setSelectionRange(snap.selStart, snap.selEnd ?? snap.selStart);
      } catch (_) {}
    }
  }
}

function _rerenderBypassTreeUI() {
  if (state.cardPopup?.active && state.cardPopup.cardId === 'split-presets') {
    const bodyEl = document.getElementById('card-popup-body-container');
    if (bodyEl) {
      const prevScroll = bodyEl.scrollTop || 0;
      const snap = _captureBypassTreeInteractionState();
      bodyEl.innerHTML = renderCardPopupBody('split-presets');
      bindCardPopupEvents('split-presets');
      syncBypassTreeCheckboxes(bodyEl);
      _restoreBypassTreeInteractionState(snap);
      if (prevScroll > 0) bodyEl.scrollTop = prevScroll;
      return;
    }
  }
  const inlineHost = document.getElementById('split-presets-inline-host');
  if (inlineHost) {
    const prevWinScroll = window.scrollY || 0;
    const scrollContainer = document.querySelector('.content-scroll, .main-content, main');
    const prevContainerScroll = scrollContainer ? scrollContainer.scrollTop : 0;
    const snap = _captureBypassTreeInteractionState();
    inlineHost.innerHTML = renderBypassTreePopupContent('', { inPopup: false });
    syncBypassTreeCheckboxes(inlineHost);
    _restoreBypassTreeInteractionState(snap);
    if (scrollContainer && prevContainerScroll > 0) scrollContainer.scrollTop = prevContainerScroll;
    if (prevWinScroll > 0) window.scrollTo(0, prevWinScroll);
    return;
  }
  if (typeof window.renderContentArea === 'function') {
    window.renderContentArea();
  }
}

function _bypassTreeSaveActionLabel() {
  return (state.cardPopup?.active && state.cardPopup.cardId === 'split-presets')
    ? '✓ OK (Save & Close)'
    : '💾 Save & Apply Selected Domains';
}

async function _persistBypassTreeStructureOnly(toastMsg = '') {
  const ui = ensureBypassTreeState(false);
  try {
    const baseMtime = Number(ui.mtime || state.splitTunnel?.presetsMtime || 0) || 0;
    const payload = {
      tree_json: JSON.stringify(ui.tree),
      apply_domains: '0'
    };
    if (baseMtime > 0) payload.base_mtime = baseMtime;
    const res = await ubus.call('wgopilot', 'saveServicePreset', payload);
    if (res && res.status === 'ok') {
      const nextMtime = Number(res.mtime || 0) || 0;
      ui.mtime = nextMtime;
      if (state.splitTunnel) state.splitTunnel.presetsMtime = nextMtime;
      if (Array.isArray(res.bypass_tree)) {
        state.splitTunnel.bypass_tree = res.bypass_tree;
        ui.tree = _cloneTree(res.bypass_tree);
      }
      ui.dirtyStructure = false;
      if (toastMsg) showToast(toastMsg, 'success');
      _rerenderBypassTreeUI();
      if (state.currentRoute === 'split-tunnel' && typeof window.renderContentArea === 'function') {
        window.renderContentArea();
      }
      return true;
    }
    if (res && res.status === 'conflict') {
      const curMtime = (res.current_mtime !== undefined && res.current_mtime !== null) ? (Number(res.current_mtime) || 0) : 0;
      ui.mtime = curMtime;
      if (state.splitTunnel) state.splitTunnel.presetsMtime = curMtime;
      showToast(CONFLICT_TOAST_MSG, 'warning');
      return false;
    }
    if (res && res.status === 'busy') {
      return false;
    }
    showToast(res?.message || 'Could not save tree structure', 'error');
  } catch (e) {
    showToast('Failed to save tree structure: ' + e.message, 'error');
  }
  return false;
}

export async function openBypassTreePopup(focusGroupId = '') {
  const ui = ensureBypassTreeState(true);
  if (focusGroupId) {
    ui.expandedGroups[focusGroupId] = true;
    ui.targetGroupId = focusGroupId;
  }
  await openCardPopup('split-presets');
  if (focusGroupId) {
    setTimeout(() => {
      const grpEl = document.getElementById(`bypass-tree-group-${focusGroupId}`);
      if (grpEl && typeof grpEl.scrollIntoView === 'function') {
        grpEl.scrollIntoView({ behavior: 'smooth', block: 'nearest' });
      }
    }, 80);
  }
}
window.openBypassTreePopup = openBypassTreePopup;

export function getGroupSelectionStats(group, activeDomainSet) {
  const apps = Array.isArray(group?.apps) ? group.apps : [];
  let selectedAppsCount = 0;
  let fullySelectedAppsCount = 0;
  let totalDomainsCount = 0;
  let selectedDomainsCount = 0;
  const selectedAppNames = [];

  for (const app of apps) {
    const doms = (Array.isArray(app?.domains) ? app.domains : []).map(d => String(d).toLowerCase().trim()).filter(Boolean);
    totalDomainsCount += doms.length;
    const hitCount = doms.filter(d => activeDomainSet.has(d)).length;
    selectedDomainsCount += hitCount;
    if (hitCount > 0) {
      selectedAppsCount++;
      selectedAppNames.push(hitCount === doms.length ? app.name : `${app.name} (${hitCount}/${doms.length})`);
    }
    if (doms.length > 0 && hitCount === doms.length) {
      fullySelectedAppsCount++;
    }
  }

  const allChecked = totalDomainsCount > 0 && selectedDomainsCount === totalDomainsCount;
  const partialChecked = selectedDomainsCount > 0 && selectedDomainsCount < totalDomainsCount;

  return {
    totalApps: apps.length,
    selectedAppsCount,
    fullySelectedAppsCount,
    totalDomainsCount,
    selectedDomainsCount,
    selectedAppNames,
    allChecked,
    partialChecked
  };
}

export function renderBypassTreeCardSummary() {
  const tree = getBypassTreeData();
  const activeSet = new Set((state.splitTunnel?.domains || []).map(d => String(d).toLowerCase().trim()).filter(Boolean));
  let totalSelectedApps = 0;
  tree.forEach(g => {
    const st = getGroupSelectionStats(g, activeSet);
    totalSelectedApps += st.selectedAppsCount;
  });

  return `
    <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; margin-bottom: 14px; padding: 12px 16px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid rgba(0, 180, 216, 0.28);">
      <div>
        <div style="font-size: 13px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
          <span>🌳 App &amp; Service Bypass Groups</span>
          <span class="${totalSelectedApps > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">
            ${totalSelectedApps > 0 ? `🟢 ${totalSelectedApps} ${totalSelectedApps === 1 ? 'App' : 'Apps'} Active Across Groups` : '⚪ 0 Apps Selected'}
          </span>
        </div>
        <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 3px;">
          Click any group below (or <strong>Manage App &amp; Domain Tree</strong>) to check/uncheck groups, specific streaming/banking apps, or individual domains in a 3-level tree view.
        </div>
      </div>
      <button type="button" class="hud-toggle-btn" onclick="window.openBypassTreePopup()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12.5px; padding: 9px 16px; white-space: nowrap;">
        ☑️ Select &amp; Manage App / Domain Tree
      </button>
    </div>
    <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(235px, 1fr)); gap: 10px;">
      ${tree.map(g => {
        const st = getGroupSelectionStats(g, activeSet);
        const hasActive = st.selectedAppsCount > 0;
        return `
          <div
            class="hud-toggle-btn"
            role="button"
            tabindex="0"
            onclick="window.openBypassTreePopup('${escapeJsAttr(g.id)}')"
            onkeydown="if(event.key==='Enter'||event.key===' '){event.preventDefault();window.openBypassTreePopup('${escapeJsAttr(g.id)}');}"
            style="display: flex; flex-direction: column; align-items: flex-start; justify-content: space-between; gap: 8px; padding: 13px 15px; text-align: left; height: auto; cursor: pointer; background: ${hasActive ? 'rgba(16, 185, 129, 0.07)' : 'var(--bg-surface-recessed)'}; border: 1.5px solid ${hasActive ? 'rgba(16, 185, 129, 0.45)' : 'var(--border-subtle)'};"
            title="Click to open ${escapeHtml(g.name)} in the 3-Level App &amp; Domain Tree Manager"
          >
            <div style="display: flex; justify-content: space-between; align-items: center; width: 100%; gap: 8px; flex-wrap: wrap;">
              <div style="font-weight: 800; font-size: 13.5px; color: var(--text-main); display: flex; align-items: center; gap: 7px; flex: 1 1 135px; min-width: 0;">
                <span style="font-size: 16px; flex-shrink: 0;">${escapeHtml(g.icon || '📁')}</span>
                <span style="overflow-wrap: break-word;">${escapeHtml(g.name)}</span>
              </div>
              <span class="${hasActive ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px; font-weight: 800; white-space: nowrap; flex-shrink: 0;">
                ${st.selectedAppsCount} / ${st.totalApps} Apps
              </span>
            </div>
            <div style="font-size: 11.5px; color: ${hasActive ? 'var(--status-emerald)' : 'var(--text-dim)'}; line-height: 1.35; width: 100%; white-space: normal;">
              ${hasActive
                ? `✓ Active: <strong>${escapeHtml(st.selectedAppNames.join(', '))}</strong>`
                : `0 of ${st.totalApps} apps selected — click to choose`}
            </div>
          </div>
        `;
      }).join('')}
    </div>
  `;
}
window.renderBypassTreeCardSummary = renderBypassTreeCardSummary;

export function renderBypassTreePopupContent(headerSwitcherHtml = '', opts = {}) {
  const inPopup = opts?.inPopup !== false;
  const ui = ensureBypassTreeState(false);
  const tree = ui.tree || [];
  const selSet = ui.selectedDomains || new Set();
  const savedSet = new Set((state.splitTunnel?.domains || []).map(d => String(d).toLowerCase().trim()).filter(Boolean));
  const filterQ = String(ui.searchFilter || '').trim().toLowerCase();

  let totalSelectedApps = 0;
  let totalSelectedDoms = 0;
  tree.forEach(g => {
    const st = getGroupSelectionStats(g, selSet);
    totalSelectedApps += st.selectedAppsCount;
    totalSelectedDoms += st.selectedDomainsCount;
  });

  return `
    <div class="${inPopup ? 'card' : 'bypass-tree-inline-wrap'}" style="${inPopup ? 'margin-bottom: 0; padding: 18px 20px;' : 'margin: 0; padding: 0;'}">
      ${headerSwitcherHtml}

      <!-- Top Bar: Auto-Discover App Domains & Add to Group + Group Controls -->
      <div style="margin-bottom: 14px; padding: 12px 14px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid rgba(0, 180, 216, 0.3);">
        <div style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 800; margin-bottom: 8px; letter-spacing: 0.4px;">
          🔎 Find App Domains &amp; Add to Group (or Add Custom Group / App)
        </div>
        <div class="u-flex-center-wrap">
          <select id="tree-discover-group-select" class="cockpit-select" onchange="window.setBypassTreeTargetGroup(this.value)" style="width: auto; min-width: 185px; font-size: 12.5px; padding: 8px 10px;" title="Select which Group to add the discovered app under">
            ${tree.map(g => `<option value="${escapeHtml(g.id)}" ${ui.targetGroupId === g.id ? 'selected' : ''}>${escapeHtml(g.icon || '📁')} ${escapeHtml(g.name)}</option>`).join('')}
          </select>
          <input
            type="text"
            id="tree-discover-app-input"
            class="cockpit-input"
            placeholder="Enter app/service name (e.g. peacock, espn, tubi, spotify, discord)..."
            onkeydown="if(event.key==='Enter'){event.preventDefault();window.discoverAndAddTreeAppUI();}"
            style="flex: 1 1 220px; font-size: 12.5px; padding: 8px 12px;"
          >
          <button type="button" class="hud-toggle-btn" onclick="window.discoverAndAddTreeAppUI()" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 8px 14px; white-space: nowrap;" title="Auto-discover domains for this app and add it to the selected Group">
            🔎 Find &amp; Add App
          </button>
          <button type="button" class="hud-toggle-btn" onclick="window.addBypassTreeGroupUI()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; font-size: 12px; padding: 8px 12px; white-space: nowrap;" title="Create a new top-level Group (e.g. Sports, Shopping, Work)">
            ➕ New Group
          </button>
        </div>
      </div>

      <!-- Filter & Expand/Collapse Toolbar -->
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: 12px;">
        <input
          type="text"
          id="bypass-tree-filter-input"
          class="cockpit-input"
          placeholder="🔍 Filter tree by group, app name, or domain..."
          value="${escapeHtml(ui.searchFilter || '')}"
          oninput="window.setBypassTreeFilter(this.value)"
          style="flex: 1 1 220px; font-size: 12px; padding: 7px 12px;"
        >
        <div class="u-flex-gap6-wrap">
          <button type="button" class="hud-toggle-btn" onclick="window.expandAllBypassTree(true)" style="font-size: 11px; padding: 5px 10px;" title="Expand all Groups &amp; Apps">▾ Expand All</button>
          <button type="button" class="hud-toggle-btn" onclick="window.expandAllBypassTree(false)" style="font-size: 11px; padding: 5px 10px;" title="Collapse all Groups &amp; Apps">▸ Collapse All</button>
          ${inPopup ? `<button type="button" class="hud-toggle-btn" onclick="window.resetServicePresetsUI()" style="font-size: 11px; padding: 5px 10px; color: var(--text-muted);" title="Restore default Groups, Apps &amp; Domains">🔄 Reset Defaults</button>` : ''}
        </div>
      </div>

      <!-- 3-Level Tree Container (Single outer scroll surface — no nested vertical scrollbars) -->
      <div id="bypass-tree-scroll-container" style="display: block;">
        ${tree.map(group => {
          const apps = Array.isArray(group.apps) ? group.apps : [];
          const filteredApps = !filterQ ? apps : apps.filter(a => {
            const gMatch = String(group.name || '').toLowerCase().includes(filterQ);
            const aMatch = String(a.name || '').toLowerCase().includes(filterQ);
            const dMatch = (a.domains || []).some(d => String(d).toLowerCase().includes(filterQ));
            return gMatch || aMatch || dMatch;
          });
          if (filterQ && filteredApps.length === 0 && !String(group.name || '').toLowerCase().includes(filterQ)) {
            return '';
          }

          const gStats = getGroupSelectionStats(group, selSet);
          const isGroupOpen = Boolean(filterQ || ui.expandedGroups[group.id]);
          const gBorderColor = gStats.allChecked
            ? 'rgba(16, 185, 129, 0.55)'
            : (gStats.partialChecked ? 'rgba(0, 180, 216, 0.5)' : 'var(--border-subtle)');

          return `
            <div id="bypass-tree-group-${escapeHtml(group.id)}" class="card" style="padding: 0; margin-bottom: 10px; flex-shrink: 0; background: var(--bg-surface-recessed); border: 1.5px solid ${gBorderColor}; overflow: visible;">
              <!-- Level 1: Group Header Row -->
              <div style="display: flex; justify-content: space-between; align-items: center; min-height: 48px; padding: 10px 14px; line-height: 1.4; background: rgba(255, 255, 255, 0.03); gap: 8px; flex-wrap: wrap;">
                <div style="display: flex; align-items: center; gap: 10px; flex: 1 1 auto; min-width: 200px;">
                  <button
                    type="button"
                    class="hud-toggle-btn"
                    onclick="window.toggleBypassTreeGroupExpand('${escapeJsAttr(group.id)}')"
                    style="padding: 3px 8px; font-size: 12px; border-color: transparent; background: rgba(255,255,255,0.05);"
                    title="${isGroupOpen ? 'Collapse Group' : 'Expand Group'}"
                  >${isGroupOpen ? '▾' : '▸'}</button>
                  <input
                    type="checkbox"
                    class="bypass-tree-cb"
                    data-indeterminate="${gStats.partialChecked ? '1' : '0'}"
                    aria-label="${gStats.allChecked ? `Unselect all apps and domains in ${escapeHtml(group.name)}` : `Select all apps and domains in ${escapeHtml(group.name)}`}"
                    aria-checked="${gStats.allChecked ? 'true' : (gStats.partialChecked ? 'mixed' : 'false')}"
                    ${gStats.allChecked ? 'checked' : ''}
                    onchange="window.toggleBypassTreeGroupCheck('${escapeJsAttr(group.id)}')"
                    title="${gStats.allChecked ? 'Unselect all apps &amp; domains in this group' : 'Select all apps &amp; domains in this group'}"
                  >
                  <div
                    onclick="window.toggleBypassTreeGroupExpand('${escapeJsAttr(group.id)}')"
                    style="cursor: pointer; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;"
                  >
                    <span style="font-size: 16px;">${escapeHtml(group.icon || '📁')}</span>
                    <strong style="font-size: 13.5px; color: var(--text-main);">${escapeHtml(group.name)}</strong>
                    <span class="${gStats.selectedAppsCount > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">
                      ${gStats.selectedAppsCount} / ${gStats.totalApps} ${gStats.totalApps === 1 ? 'App' : 'Apps'} (${gStats.selectedDomainsCount}/${gStats.totalDomainsCount} ${gStats.totalDomainsCount === 1 ? 'domain' : 'domains'})
                    </span>
                  </div>
                </div>
                <div style="display: flex; gap: 5px; align-items: center; flex-wrap: wrap;">
                  <button type="button" class="hud-toggle-btn" onclick="window.addBypassTreeAppUI('${escapeJsAttr(group.id)}')" style="font-size: 11px; padding: 4px 9px; color: var(--accent-cyan); font-weight: 700;" title="Add an App / Service under ${escapeHtml(group.name)}">➕ Add App</button>
                  <button type="button" class="hud-toggle-btn" onclick="window.editBypassTreeGroupUI('${escapeJsAttr(group.id)}')" style="font-size: 11px; padding: 4px 8px;" title="Rename or change icon for Group '${escapeHtml(group.name)}'">✏️</button>
                  <button type="button" class="hud-toggle-btn" onclick="window.deleteBypassTreeGroupUI('${escapeJsAttr(group.id)}')" style="font-size: 11px; padding: 4px 8px; color: var(--status-coral);" title="Delete Group '${escapeHtml(group.name)}'">🗑️</button>
                </div>
              </div>

              <!-- Level 2: Apps / Services Under Group -->
              ${!isGroupOpen ? '' : `
                <div style="padding: 12px 14px 12px 24px; display: block; border-top: 1px solid var(--border-subtle);">
                  ${filteredApps.length === 0 ? `
                    <div style="font-size: 12px; color: var(--text-dim); padding: 6px 0;">
                      No apps in this group yet. Click <strong>➕ Add App</strong> to add one.
                    </div>
                  ` : filteredApps.map(app => {
                    const doms = (Array.isArray(app.domains) ? app.domains : []).map(d => String(d).toLowerCase().trim()).filter(Boolean);
                    const selCount = doms.filter(d => selSet.has(d)).length;
                    const appAll = doms.length > 0 && selCount === doms.length;
                    const appPart = selCount > 0 && selCount < doms.length;
                    const appExpKey = `${group.id}:${app.id}`;
                    const isAppOpen = Boolean(filterQ || ui.expandedApps[appExpKey]);

                    return `
                      <div style="border-left: 3px solid ${appAll ? 'var(--status-emerald)' : (appPart ? 'var(--accent-cyan)' : 'var(--border-subtle)')}; background: rgba(0, 0, 0, 0.16); border-radius: var(--radius-sm); padding: 10px 12px; margin-bottom: 8px; line-height: 1.4;">
                        <div class="u-flex-between-wrap">
                          <div style="display: flex; align-items: center; gap: 8px; flex: 1 1 220px; min-width: 0;">
                            <button
                              type="button"
                              class="hud-toggle-btn"
                              onclick="window.toggleBypassTreeAppExpand('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')"
                              style="padding: 2px 7px; font-size: 11.5px; border-color: transparent; background: rgba(255,255,255,0.04);"
                              title="${isAppOpen ? 'Hide individual domains' : 'Expand to select/unselect or edit individual domains'}"
                            >${isAppOpen ? '▾' : '▸'}</button>
                            <input
                              type="checkbox"
                              class="bypass-tree-cb"
                              data-indeterminate="${appPart ? '1' : '0'}"
                              aria-label="${appAll ? `Unselect all domains for ${escapeHtml(app.name)}` : `Select all domains for ${escapeHtml(app.name)}`}"
                              aria-checked="${appAll ? 'true' : (appPart ? 'mixed' : 'false')}"
                              ${appAll ? 'checked' : ''}
                              onchange="window.toggleBypassTreeAppCheck('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')"
                              title="${appAll ? `Unselect all domains for ${escapeHtml(app.name)}` : `Select all domains for ${escapeHtml(app.name)}`}"
                            >
                            <div
                              onclick="window.toggleBypassTreeAppExpand('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')"
                              style="cursor: pointer; min-width: 0; flex: 1 1 auto;"
                            >
                              <div class="u-flex-wrap-gap6">
                                <span>${escapeHtml(app.icon || '⚡')}</span>
                                <strong style="font-size: 13px; color: var(--text-main);">${escapeHtml(app.name)}</strong>
                                <span class="${appAll ? 'badge-pass' : (appPart ? 'badge-warn' : 'badge-neutral')}" style="font-size: 10px;">
                                  ${selCount}/${doms.length} ${doms.length === 1 ? 'domain' : 'domains'}
                                </span>
                              </div>
                              <div style="font-size: 11px; color: var(--text-muted); font-family: var(--font-mono); margin-top: 3px; white-space: normal; overflow-wrap: break-word; display: inline-flex; flex-wrap: wrap; gap: 2px 8px;">
                                ${doms.length > 0
                                  ? doms.map((d, i) => `<span style="white-space: nowrap;">${escapeHtml(d)}${i < doms.length - 1 ? ',' : ''}</span>`).join('')
                                  : '<em>No domains — click + Domain</em>'}
                              </div>
                            </div>
                          </div>
                          <div style="display: flex; gap: 4px; align-items: center; flex-shrink: 0; flex-wrap: wrap; justify-content: flex-end;">
                            <button type="button" class="hud-toggle-btn" onclick="window.addBypassTreeDomainUI('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')" style="font-size: 10.5px; padding: 3px 8px; color: var(--accent-cyan);" title="Add domains to ${escapeHtml(app.name)}">+ Domain</button>
                            <button type="button" class="hud-toggle-btn" onclick="window.editBypassTreeAppUI('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')" style="font-size: 10.5px; padding: 3px 7px;" title="Rename ${escapeHtml(app.name)}">✏️</button>
                            <button type="button" class="hud-toggle-btn" onclick="window.deleteBypassTreeAppUI('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}')" style="font-size: 10.5px; padding: 3px 7px; color: var(--status-coral);" title="Delete ${escapeHtml(app.name)}">🗑️</button>
                          </div>
                        </div>

                        <!-- Level 3: Individual Domains Under App -->
                        ${!isAppOpen ? '' : `
                          <div style="margin-top: 8px; padding: 8px 10px 4px 28px; border-top: 1px dashed var(--border-subtle); display: flex; flex-direction: column; gap: 5px;">
                            ${doms.map(dom => {
                              const isDomChecked = selSet.has(dom);
                              const wasSaved = savedSet.has(dom);
                              return `
                                <div style="display: flex; justify-content: space-between; align-items: center; padding: 4px 8px; border-radius: var(--radius-sm); background: ${isDomChecked ? 'rgba(16, 185, 129, 0.08)' : 'rgba(255, 255, 255, 0.02)'}; border: 1px solid ${isDomChecked ? 'rgba(16, 185, 129, 0.3)' : 'transparent'}; gap: 8px;">
                                  <label
                                    style="display: flex; align-items: center; gap: 8px; cursor: pointer; flex: 1 1 auto; min-width: 0; margin: 0;"
                                  >
                                    <input
                                      type="checkbox"
                                      class="bypass-tree-cb"
                                      aria-label="Bypass ${escapeHtml(dom)}"
                                      ${isDomChecked ? 'checked' : ''}
                                      onchange="window.toggleBypassTreeDomainCheck('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}', '${escapeJsAttr(dom)}')"
                                    >
                                    <span style="font-family: var(--font-mono); font-size: 12px; color: ${isDomChecked ? 'var(--status-emerald)' : 'var(--text-muted)'}; font-weight: ${isDomChecked ? '700' : '400'}; overflow-wrap: break-word;">${escapeHtml(dom)}</span>
                                    ${isDomChecked && wasSaved ? '<span style="font-size: 10px; color: var(--status-emerald); white-space: nowrap;">● Active</span>' : ''}
                                    ${isDomChecked && !wasSaved ? '<span style="font-size: 10px; color: var(--status-amber); white-space: nowrap;">● Will Add on Save</span>' : ''}
                                    ${!isDomChecked && wasSaved ? '<span style="font-size: 10px; color: var(--status-coral); white-space: nowrap;">● Will Remove on Save</span>' : ''}
                                  </label>
                                  <div style="display: flex; gap: 4px; flex-shrink: 0;">
                                    <button type="button" class="hud-toggle-btn" onclick="window.editBypassTreeDomainUI('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}', '${escapeJsAttr(dom)}')" style="font-size: 10px; padding: 2px 6px;" title="Edit domain ${escapeHtml(dom)}">✏️</button>
                                    <button type="button" class="hud-toggle-btn" onclick="window.deleteBypassTreeDomainUI('${escapeJsAttr(group.id)}', '${escapeJsAttr(app.id)}', '${escapeJsAttr(dom)}')" style="font-size: 10px; padding: 2px 6px; color: var(--status-coral);" title="Remove ${escapeHtml(dom)} from ${escapeHtml(app.name)}">🗑️</button>
                                  </div>
                                </div>
                              `;
                            }).join('')}
                          </div>
                        `}
                      </div>
                    `;
                  }).join('')}
                </div>
              `}
            </div>
          `;
        }).join('')}
      </div>

      <!-- Footer Status & Save Bar (Single Save button inline; cross-screen popup uses footer ✓ OK button) -->
      <div style="margin-top: 16px; padding-top: 14px; border-top: 1.5px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
        <div style="font-size: 12px; color: var(--text-muted);">
          Selected: <strong class="u-text-cyan">${totalSelectedApps} ${totalSelectedApps === 1 ? 'App' : 'Apps'}</strong> (<strong style="color: var(--status-emerald);">${totalSelectedDoms} ${totalSelectedDoms === 1 ? 'Domain' : 'Domains'}</strong>)
          ${ui.dirtySelection
            ? `<span class="badge-warn" style="margin-left: 8px; font-size: 10.5px;">● ${inPopup ? 'Unsaved changes — click ✓ OK (Save &amp; Close) below' : 'Unsaved Selection Changes'}</span>`
            : `<span class="badge-pass" style="margin-left: 8px; font-size: 10.5px;">✓ Synced with Firewall</span>`}
        </div>
        ${inPopup ? '' : `
          <div class="u-flex-center">
            <button type="button" class="hud-toggle-btn" onclick="window.saveAndApplyBypassTreeUI()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 13px; padding: 9px 20px;">
              💾 Save &amp; Apply Selected Domains
            </button>
          </div>
        `}
      </div>
    </div>
  `;
}
window.renderBypassTreePopupContent = renderBypassTreePopupContent;

window.setBypassTreeTargetGroup = function(groupId) {
  const ui = ensureBypassTreeState(false);
  ui.targetGroupId = groupId;
};

window.setBypassTreeFilter = function(val) {
  const ui = ensureBypassTreeState(false);
  ui.searchFilter = String(val || '');
  _rerenderBypassTreeUI();
  const inp = document.getElementById('bypass-tree-filter-input');
  if (inp && document.activeElement !== inp) {
    inp.focus();
    try { inp.setSelectionRange(inp.value.length, inp.value.length); } catch (_) {}
  }
};

window.expandAllBypassTree = function(open) {
  const ui = ensureBypassTreeState(false);
  ui.expandedGroups = {};
  ui.expandedApps = {};
  if (open) {
    (ui.tree || []).forEach(g => {
      ui.expandedGroups[g.id] = true;
      (g.apps || []).forEach(a => {
        ui.expandedApps[`${g.id}:${a.id}`] = true;
      });
    });
  }
  _rerenderBypassTreeUI();
};

window.toggleBypassTreeGroupExpand = function(groupId) {
  const ui = ensureBypassTreeState(false);
  ui.expandedGroups[groupId] = !ui.expandedGroups[groupId];
  _rerenderBypassTreeUI();
};

window.toggleBypassTreeAppExpand = function(groupId, appId) {
  const ui = ensureBypassTreeState(false);
  const k = `${groupId}:${appId}`;
  ui.expandedApps[k] = !ui.expandedApps[k];
  _rerenderBypassTreeUI();
};

window.toggleBypassTreeGroupCheck = function(groupId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  if (!grp) return;
  const st = getGroupSelectionStats(grp, ui.selectedDomains);
  const shouldCheck = !st.allChecked;
  (grp.apps || []).forEach(app => {
    (app.domains || []).forEach(d => {
      const cd = String(d).toLowerCase().trim();
      if (!cd) return;
      if (shouldCheck) ui.selectedDomains.add(cd);
      else ui.selectedDomains.delete(cd);
    });
  });
  ui.dirtySelection = true;
  _rerenderBypassTreeUI();
};

window.toggleBypassTreeAppCheck = function(groupId, appId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!app) return;
  const doms = (app.domains || []).map(d => String(d).toLowerCase().trim()).filter(Boolean);
  const allChecked = doms.length > 0 && doms.every(d => ui.selectedDomains.has(d));
  const shouldCheck = !allChecked;
  doms.forEach(d => {
    if (shouldCheck) ui.selectedDomains.add(d);
    else ui.selectedDomains.delete(d);
  });
  ui.dirtySelection = true;
  _rerenderBypassTreeUI();
};

window.toggleBypassTreeDomainCheck = function(groupId, appId, domain) {
  const ui = ensureBypassTreeState(false);
  const cd = String(domain || '').toLowerCase().trim();
  if (!cd) return;
  if (ui.selectedDomains.has(cd)) ui.selectedDomains.delete(cd);
  else ui.selectedDomains.add(cd);
  ui.dirtySelection = true;
  _rerenderBypassTreeUI();
};

window.addBypassTreeGroupUI = async function() {
  const ui = ensureBypassTreeState(false);
  const raw = await showCockpitPrompt(
    'Enter a name for the new Group (optionally start with an emoji icon, e.g. "⚽ Live Sports" or "🛒 Shopping"):',
    '⚽ Live Sports',
    { title: '➕ Add New Bypass Group', placeholder: 'e.g. ⚽ Live Sports', okText: 'Create Group' }
  );
  if (!raw || !raw.trim()) return;
  const trimmed = raw.trim();
  const iconMatch = /^([^\w\s]+)\s+(.+)$/.exec(trimmed);
  const icon = iconMatch ? iconMatch[1] : '📁';
  const name = iconMatch ? iconMatch[2].trim() : trimmed;
  const id = name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '') || `group_${Date.now()}`;
  if (ui.tree.some(g => g.id === id)) {
    showToast(`A group with ID "${id}" already exists.`, 'warning');
    return;
  }
  ui.tree.push({ id, icon, name, apps: [] });
  ui.expandedGroups[id] = true;
  ui.targetGroupId = id;
  ui.dirtyStructure = true;
  await _persistBypassTreeStructureOnly(`✓ Added group "${icon} ${name}"`);
};

window.editBypassTreeGroupUI = async function(groupId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  if (!grp) return;
  const raw = await showCockpitPrompt(
    `Rename Group "${grp.name}" (you can include an emoji icon at the start):`,
    `${grp.icon || '📁'} ${grp.name}`,
    { title: '✏️ Edit Group Name', okText: 'Save Group' }
  );
  if (!raw || !raw.trim()) return;
  const trimmed = raw.trim();
  const iconMatch = /^([^\w\s]+)\s+(.+)$/.exec(trimmed);
  grp.icon = iconMatch ? iconMatch[1] : (grp.icon || '📁');
  grp.name = iconMatch ? iconMatch[2].trim() : trimmed;
  ui.dirtyStructure = true;
  await _persistBypassTreeStructureOnly(`✓ Updated group "${grp.icon} ${grp.name}"`);
};

window.deleteBypassTreeGroupUI = async function(groupId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  if (!grp) return;
  const ok = await showCockpitConfirm(
    `Delete Group "${grp.icon || ''} ${grp.name}" and its ${(grp.apps || []).length} ${(grp.apps || []).length === 1 ? 'app' : 'apps'} from the tree?`,
    { title: '🗑️ Delete Bypass Group', confirmText: 'Delete Group', danger: true }
  );
  if (!ok) return;
  (grp.apps || []).forEach(a => {
    (a.domains || []).forEach(d => ui.selectedDomains.delete(String(d).toLowerCase().trim()));
  });
  ui.tree = ui.tree.filter(g => g.id !== groupId);
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`Deleted group "${grp.name}". Click "${_bypassTreeSaveActionLabel()}" to update active firewall domains.`);
};

window.addBypassTreeAppUI = async function(groupId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  if (!grp) return;
  const appRaw = await showCockpitPrompt(
    `Enter the App or Service Name to add under "${grp.name}" (e.g. ESPN+, YouTube TV, Spotify, USAA):`,
    '',
    { title: `➕ Add App / Service to ${grp.name}`, placeholder: 'e.g. ESPN+', okText: 'Next: Domains' }
  );
  if (!appRaw || !appRaw.trim()) return;
  const trimmed = appRaw.trim();
  const iconMatch = /^([^\w\s]+)\s+(.+)$/.exec(trimmed);
  const icon = iconMatch ? iconMatch[1] : '⚡';
  const name = iconMatch ? iconMatch[2].trim() : trimmed;
  const appId = name.toLowerCase().replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '') || `app_${Date.now()}`;

  let defaultDomains = '';
  try {
    const disc = await ubus.call('wgopilot', 'discoverAppDomains', { query: name });
    if (disc && disc.status === 'ok' && Array.isArray(disc.domains) && disc.domains.length > 0) {
      defaultDomains = disc.domains.join(' ');
    }
  } catch (_) {}

  const domRaw = await showCockpitPrompt(
    `Enter space- or comma-separated domains for "${name}":`,
    defaultDomains,
    { title: `🌐 Domains for ${name}`, placeholder: 'e.g. espn.com, espncdn.com, bamgrid.com', okText: 'Add App' }
  );
  if (domRaw === null) return;
  const cleanDoms = String(domRaw || '')
    .split(/[\s,;]+/)
    .map(d => d.trim().toLowerCase().replace(/^https?:\/\//, '').replace(/\/.*$/, ''))
    .filter(d => d && d.includes('.'));

  grp.apps = grp.apps || [];
  const existing = grp.apps.find(a => a.id === appId);
  if (existing) {
    cleanDoms.forEach(d => {
      if (!existing.domains.includes(d)) existing.domains.push(d);
      ui.selectedDomains.add(d);
    });
  } else {
    grp.apps.push({ id: appId, name, icon, domains: cleanDoms });
    cleanDoms.forEach(d => ui.selectedDomains.add(d));
  }
  ui.expandedGroups[groupId] = true;
  ui.expandedApps[`${groupId}:${appId}`] = true;
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`✓ Added "${name}" (${cleanDoms.length} domains). Click "${_bypassTreeSaveActionLabel()}" to activate.`);
};

window.editBypassTreeAppUI = async function(groupId, appId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!app) return;
  const raw = await showCockpitPrompt(
    `Rename App / Service "${app.name}":`,
    `${app.icon || '⚡'} ${app.name}`,
    { title: '✏️ Rename App / Service', okText: 'Save Name' }
  );
  if (!raw || !raw.trim()) return;
  const trimmed = raw.trim();
  const iconMatch = /^([^\w\s]+)\s+(.+)$/.exec(trimmed);
  app.icon = iconMatch ? iconMatch[1] : (app.icon || '⚡');
  app.name = iconMatch ? iconMatch[2].trim() : trimmed;
  ui.dirtyStructure = true;
  await _persistBypassTreeStructureOnly(`✓ Renamed app to "${app.name}"`);
};

window.deleteBypassTreeAppUI = async function(groupId, appId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!grp || !app) return;
  const ok = await showCockpitConfirm(
    `Delete "${app.name}" (${(app.domains || []).length} ${(app.domains || []).length === 1 ? 'domain' : 'domains'}) from "${grp.name}"?`,
    { title: '🗑️ Delete App / Service', confirmText: 'Delete App', danger: true }
  );
  if (!ok) return;
  (app.domains || []).forEach(d => ui.selectedDomains.delete(String(d).toLowerCase().trim()));
  grp.apps = grp.apps.filter(a => a.id !== appId);
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`Deleted "${app.name}". Click "${_bypassTreeSaveActionLabel()}" to update active firewall domains.`);
};

window.addBypassTreeDomainUI = async function(groupId, appId) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!app) return;
  const raw = await showCockpitPrompt(
    `Enter one or more domains to add under "${app.name}" (space- or comma-separated):`,
    '',
    { title: `➕ Add Domains to ${app.name}`, placeholder: 'e.g. cdn.example.com, api.example.com', okText: 'Add Domains' }
  );
  if (!raw || !raw.trim()) return;
  const tokens = raw.split(/[\s,;]+/).map(d => d.trim().toLowerCase().replace(/^https?:\/\//, '').replace(/\/.*$/, '')).filter(d => d && d.includes('.'));
  if (tokens.length === 0) {
    showToast('Please enter a valid domain name (e.g. example.com).', 'error');
    return;
  }
  app.domains = app.domains || [];
  let added = 0;
  tokens.forEach(d => {
    if (!app.domains.includes(d)) {
      app.domains.push(d);
      added++;
    }
    ui.selectedDomains.add(d);
  });
  ui.expandedApps[`${groupId}:${appId}`] = true;
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`✓ Added ${added} ${added === 1 ? 'domain' : 'domains'} to "${app.name}".`);
};

window.editBypassTreeDomainUI = async function(groupId, appId, oldDomain) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!app || !Array.isArray(app.domains)) return;
  const raw = await showCockpitPrompt(
    `Modify domain "${oldDomain}" under "${app.name}":`,
    oldDomain,
    { title: '✏️ Edit Domain', okText: 'Save Domain' }
  );
  if (!raw || !raw.trim()) return;
  const clean = raw.trim().toLowerCase().replace(/^https?:\/\//, '').replace(/\/.*$/, '');
  if (!clean.includes('.')) {
    showToast('Please enter a valid domain name (e.g. example.com).', 'error');
    return;
  }
  const idx = app.domains.indexOf(oldDomain);
  if (idx >= 0) app.domains[idx] = clean;
  if (ui.selectedDomains.has(oldDomain)) {
    ui.selectedDomains.delete(oldDomain);
    ui.selectedDomains.add(clean);
  }
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`✓ Updated domain to "${clean}".`);
};

window.deleteBypassTreeDomainUI = async function(groupId, appId, domain) {
  const ui = ensureBypassTreeState(false);
  const grp = (ui.tree || []).find(g => g.id === groupId);
  const app = (grp?.apps || []).find(a => a.id === appId);
  if (!app || !Array.isArray(app.domains)) return;
  const ok = await showCockpitConfirm(
    `Remove domain "${domain}" from "${app.name}" in your App & Domain Bypass Tree?`,
    { title: '🌳 Remove Tree Domain', confirmText: 'Remove Domain', danger: true }
  );
  if (!ok) return;
  app.domains = app.domains.filter(d => d !== domain);
  ui.selectedDomains.delete(String(domain).toLowerCase().trim());
  ui.dirtyStructure = true;
  ui.dirtySelection = true;
  await _persistBypassTreeStructureOnly(`Removed "${domain}" from "${app.name}".`);
};

window.discoverAndAddTreeAppUI = async function() {
  const ui = ensureBypassTreeState(false);
  const inp = document.getElementById('tree-discover-app-input');
  const grpSel = document.getElementById('tree-discover-group-select');
  const query = (inp ? inp.value : '').trim();
  const groupId = (grpSel ? grpSel.value : ui.targetGroupId) || (ui.tree[0]?.id || 'streaming');
  if (!query) {
    markInputInvalid(inp, 'Enter an app or service name first (e.g. peacock, espn, tubi, spotify).');
    return;
  }
  const grp = (ui.tree || []).find(g => g.id === groupId) || ui.tree[0];
  if (!grp) return;

  showFlightProgressModal(`Finding domains for "${query}"...`, 'Searching local & community App Catalog...', 0);
  try {
    const res = await ubus.call('wgopilot', 'discoverAppDomains', { query });
    hideFlightProgressModal();
    if (res && res.status === 'ok' && Array.isArray(res.domains) && res.domains.length > 0) {
      const cleanName = (res.app || query).replace(/^\w/, c => c.toUpperCase());
      const appId = cleanName.toLowerCase().replace(/[^a-z0-9]+/g, '_');
      grp.apps = grp.apps || [];
      let appObj = grp.apps.find(a => a.id === appId || a.name.toLowerCase() === cleanName.toLowerCase());
      if (appObj) {
        res.domains.forEach(d => {
          const cd = String(d).toLowerCase().trim();
          if (cd && !appObj.domains.includes(cd)) appObj.domains.push(cd);
          if (cd) ui.selectedDomains.add(cd);
        });
      } else {
        appObj = {
          id: appId,
          name: cleanName,
          icon: '⚡',
          domains: res.domains.map(d => String(d).toLowerCase().trim()).filter(Boolean)
        };
        grp.apps.push(appObj);
        appObj.domains.forEach(d => ui.selectedDomains.add(d));
      }
      ui.expandedGroups[grp.id] = true;
      ui.expandedApps[`${grp.id}:${appObj.id}`] = true;
      ui.dirtyStructure = true;
      ui.dirtySelection = true;
      if (inp) inp.value = '';
      await _persistBypassTreeStructureOnly(`🔎 Added "${appObj.name}" (${appObj.domains.length} domains) under ${grp.name}! Click "${_bypassTreeSaveActionLabel()}" to activate.`);
    } else {
      showToast(res?.message || `No catalog domains found for "${query}". Click "➕ Add App" on ${grp.name} to enter domains manually.`, 'warning');
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('App discovery error: ' + e.message, 'error');
  }
};

window.saveAndApplyBypassTreeUI = async function() {
  const ui = ensureBypassTreeState(false);
  const allTreeDoms = new Set();
  (ui.tree || []).forEach(g => {
    (g.apps || []).forEach(a => {
      (a.domains || []).forEach(d => {
        const cd = String(d).toLowerCase().trim();
        if (cd) allTreeDoms.add(cd);
      });
    });
  });

  const selectedList = [];
  const unselectedList = [];
  allTreeDoms.forEach(d => {
    if (ui.selectedDomains.has(d)) selectedList.push(d);
    else unselectedList.push(d);
  });

  showFlightProgressModal('Applying App & Domain Bypass Selection...', 'Updating /etc/wgopilot_domains.conf and reloading nftables / dnsmasq sets...', 0);
  try {
    const baseMtime = Number(ui.mtime || state.splitTunnel?.presetsMtime || 0) || 0;
    const payload = {
      tree_json: JSON.stringify(ui.tree),
      selected_domains: selectedList.join(' '),
      unselected_domains: unselectedList.join(' '),
      apply_domains: '1'
    };
    if (baseMtime > 0) payload.base_mtime = baseMtime;
    const res = await ubus.call('wgopilot', 'saveServicePreset', payload);
    hideFlightProgressModal();
    if (res && res.status === 'ok') {
      const nextMtime = Number(res.mtime || 0) || 0;
      ui.mtime = nextMtime;
      if (state.splitTunnel) state.splitTunnel.presetsMtime = nextMtime;
      ui.dirtySelection = false;
      ui.dirtyStructure = false;
      const added = Number(res.added_count || 0);
      const removed = Number(res.removed_count || 0);
      showToast(`✓ Bypass Tree Saved! (${selectedList.length} active tree domains${added ? `, +${added} added` : ''}${removed ? `, -${removed} removed` : ''})`, 'success');
      await fetchRouteData('split-tunnel');
      _rerenderBypassTreeUI();
      return true;
    } else if (res && res.status === 'conflict') {
      const curMtime = (res.current_mtime !== undefined && res.current_mtime !== null) ? (Number(res.current_mtime) || 0) : 0;
      ui.mtime = curMtime;
      if (state.splitTunnel) state.splitTunnel.presetsMtime = curMtime;
      showToast(CONFLICT_TOAST_MSG, 'warning');
      return false;
    } else if (res && res.status === 'busy') {
      return false;
    } else {
      showToast(res?.message || 'Could not apply bypass tree selection', 'error');
      return false;
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Failed to apply bypass selection: ' + e.message, 'error');
    return false;
  }
};

// ==============================================================================
// Quick Feature Setup Hub — 9 Multi-Setting Workflows with Recommended Defaults
// ==============================================================================

export function getQuickSetupCatalog() {
  const s = state.settings || {};
  const adv = s.advanced || {};
  const srv = state.server || {};
  const ap = state.maintenance?.autopilot || {};
  const sb = state.maintenance?.standby || s.standby || {};
  const st = state.splitTunnel || {};
  const nf = state.notifications?.config || {};
  const pf = state.portForward || {};
  const ov = state.ovpn || {};
  const prov = String(s.provider || state.status?.provider || 'nordvpn').toLowerCase();
  const isCustomMode = ['custom', 'manual', 'static'].includes(prov);
  const cfgList = Array.isArray(state.configs) ? state.configs : [];

  return [
    {
      id: 'qs-streaming-bypass',
      icon: '📺',
      title: 'Keep Streaming TVs & Banking Working (Split-Tunnel Bypass)',
      category: 'Household & Split-Tunneling',
      categoryGroup: 'household',
      helpTopic: 'qs-streaming-bypass',
      summary: 'Let streaming apps and banking websites go straight through your home ISP while keeping the rest of your home protected on the VPN.',
      whyTogether: 'Simply adding domains to a bypass list often fails because Smart TVs use hardcoded DNS (8.8.8.8), browsers use encrypted DoH, or IPv6 leaks your tunnel location. This setup enables the Streaming/Banking domain packs AND activates DNS Interception + IPv6 alignment so apps never detect the VPN.',
      deps: [
        { label: 'Streaming & Banking Domain Rules', ready: Array.isArray(st.domains) && st.domains.length >= 3, defaultHint: Array.isArray(st.domains) && st.domains.length > 0 ? `${st.domains.length} domain(s) active` : 'Video Streaming + Banking Packs' },
        { label: 'Smart-TV Hardcoded DNS Intercept (Port 53)', ready: Boolean(adv.dns_hijack), defaultHint: 'Enabled (Forces router dnsmasq)' },
        { label: 'Browser DoH / DoT Bypass Shield', ready: Boolean(adv.block_dot_doh), defaultHint: 'Enabled (Populates bypass table)' },
        { label: 'IPv6 Dual-Stack Leak Prevention', ready: (s.ipv6_mode || 'block') === 'block', defaultHint: 'Block IPv6 Side-Channel' }
      ]
    },
    {
      id: 'qs-self-healing',
      icon: '🤖',
      title: 'Auto-Fix Drops & Slow Servers (Autopilot + < 1s Standby)',
      category: 'Reliability & Uptime',
      categoryGroup: 'household',
      helpTopic: 'qs-self-healing',
      summary: isCustomMode
        ? 'Automatically watches tunnel health and switches to your 2nd backup .conf file if your primary server slows down or drops.'
        : 'Automatically watches ping, packet loss, and connection health—switching in under a second to your Warm Standby backup or next healthy server if your VPN degrades.',
      whyTogether: isCustomMode
        ? 'In Manual Config (.conf) mode, Autopilot cannot switch servers unless at least 2 .conf files are uploaded and a backup profile is pinned to Warm Standby. This card sets up the health thresholds, cron timer, and your backup .conf failover target together.'
        : (window.doesCurrentProviderSupportPools?.()
          ? 'In Provider API Automation mode, self-healing requires coordinating the Autopilot daemon, latency/loss thresholds, dead-peer handshake timer, and Provider Pool / Warm Standby selection so failover happens automatically.'
          : 'In Provider API Automation mode, self-healing requires coordinating the Autopilot daemon, latency/loss thresholds, dead-peer handshake timer, and Warm Standby selection so failover happens automatically.'),
      deps: [
        { label: 'Autopilot Self-Healing Daemon', ready: Boolean(ap.enabled), defaultHint: 'Enabled (Every 2 min)' },
        {
          label: isCustomMode ? 'Backup .conf Profile Pinned (Requires ≥ 2 .conf Files)' : (window.doesCurrentProviderSupportPools?.() ? 'Failover Pool / Warm Standby Armed' : 'Warm Standby Armed'),
          ready: isCustomMode
            ? (cfgList.length >= 2 && (Boolean(sb.pinned || sb.ready) || cfgList.some(c => c.is_standby)))
            : (s.gate_select === 'pool' || Boolean(sb.ready || sb.host || sb.pinned || s.standby?.host || s.standby?.pinned)),
          defaultHint: isCustomMode ? `${cfgList.length} .conf file(s) loaded` : (sb.host ? `Standby: ${sb.host}` : (window.doesCurrentProviderSupportPools?.() ? 'Provider Pool + Warm Standby' : 'Fastest Server + Warm Standby'))
        },
        (() => {
          const rawRtt = ap.max_rtt_ms !== undefined ? ap.max_rtt_ms : (adv.max_rtt_ms !== undefined ? adv.max_rtt_ms : s.max_rtt_ms);
          const effRtt = rawRtt !== undefined ? Number(rawRtt) : (COCKPIT_DEFAULTS.MAX_RTT_MS ?? 450);
          const rawLoss = ap.max_loss_pct !== undefined ? ap.max_loss_pct : (adv.max_loss_pct !== undefined ? adv.max_loss_pct : s.max_loss_pct);
          const effLoss = rawLoss !== undefined ? Number(rawLoss) : (COCKPIT_DEFAULTS.MAX_LOSS_PCT ?? 40);
          return {
            label: 'Smart Ping & Packet-Loss Thresholds',
            ready: effRtt > 0 && effRtt <= 350 && effLoss > 0 && effLoss <= 30,
            defaultHint: `${COCKPIT_DEFAULTS.SELF_HEAL_RTT_MS ?? 250} ms RTT / ${COCKPIT_DEFAULTS.SELF_HEAL_LOSS_PCT ?? 15}% Loss`
          };
        })(),
        { label: 'Dynamic Endpoint DNS & Handshake Guard', ready: adv.endpoint_watchdog !== false, defaultHint: `${COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180}s Handshake Timeout` }
      ]
    },
    {
      id: 'qs-family-shield',
      icon: '🛡️',
      title: 'Block Ads, Trackers & Malware (DNS Threat Shield)',
      category: 'Privacy & Household Safety',
      categoryGroup: 'household',
      helpTopic: 'qs-family-shield',
      summary: 'Whole-home ad, tracker, malware, and optional adult-content blocking that cannot be bypassed by changing device DNS settings.',
      whyTogether: 'Turning on a DNS blocklist by itself is easily bypassed when phones or browsers use custom DNS or encrypted DoH. This setup combines the router-level RAM DNS Shield with mandatory Port 53 redirection, DoH/DoT blocking, and optional daily schedule windows.',
      deps: [
        { label: 'Router RAM DNS Shield & SafeSearch', ready: Boolean(s.dns_shield_mode && s.dns_shield_mode !== 'off'), defaultHint: 'Family Shield (or Ad/Malware Only)' },
        { label: 'Mandatory LAN DNS Redirection (Port 53)', ready: Boolean(adv.dns_hijack), defaultHint: 'Enabled (Blocks 8.8.8.8 workarounds)' },
        { label: 'Encrypted DoT / DoH Workaround Block', ready: Boolean(adv.block_dot_doh), defaultHint: 'Enabled (Enforces router filter)' }
      ]
    },
    {
      id: 'qs-dial-home',
      icon: '🏠',
      title: 'Connect Back Home While Traveling (Inbound VPN Server + QR)',
      category: 'Remote Access & Travel',
      categoryGroup: 'travel',
      helpTopic: 'qs-dial-home',
      summary: 'Reach your home router and LAN devices securely while traveling, with automatic WAN IP change protection and instant QR code setup.',
      whyTogether: 'Turning on the Inbound Server (WireGuard®) alone leaves you stranded if your ISP changes your home IP or if no client profile is provisioned. This setup initializes the server, configures split-tunnel or isolated guest routing, enables the 5-minute WAN IP Change Guard, and generates your travel device QR code in one step.',
      deps: [
        { label: 'Inbound Server Active (wgserver)', ready: Boolean(srv.active), defaultHint: `Active on UDP :${COCKPIT_DEFAULTS.SERVER_PORT ?? 51821}` },
        { label: 'Home WAN Public IP / DDNS Ready', ready: Boolean(srv.custom_endpoint || srv.endpoint || srv.remote_guard?.wan_ip || srv.wan_ip || state.status?.external_ip), defaultHint: srv.custom_endpoint || srv.endpoint || srv.remote_guard?.wan_ip || 'Auto-Detect Home WAN Public IP' },
        { label: '5-Min WAN IP Change & Lockout Guard', ready: Boolean(srv.remote_guard?.enabled), defaultHint: `Enabled (+ UDP :${COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443} Fallback)` },
        { label: 'Travel Device Peer Profile & QR', ready: Array.isArray(srv.clients) && srv.clients.length > 0, defaultHint: Array.isArray(srv.clients) && srv.clients.length > 0 ? `${srv.clients.length} peer(s) ready` : 'Creates "Travel-Laptop"' }
      ]
    },
    {
      id: 'qs-outage-alerts',
      icon: '🔔',
      title: 'Get Alerts If Internet or VPN Drops (Opt-In Push & Email)',
      category: 'Remote Access & Peace of Mind',
      categoryGroup: 'travel',
      helpTopic: 'qs-outage-alerts',
      summary: 'Get notified on your phone or email whenever your VPN drops, switches servers, or your home ISP changes your public IP address.',
      whyTogether: 'Setting up alerts normally requires configuring a delivery channel, choosing cooldown timers, and linking the Remote Guard WAN IP monitor separately. This card pre-fills a 1-step push channel, sets anti-spam cooldowns, links WAN IP change detection, and sends a live test alert.',
      deps: [
        { label: 'Notification Engine Armed', ready: Boolean(nf.enabled), defaultHint: 'Enabled' },
        { label: 'Push / Email Delivery Channel', ready: Boolean(nf.ntfy_topic || nf.discord_webhook_set || nf.telegram_bot_token_set || nf.smtp_to || nf.generic_url), defaultHint: nf.ntfy_topic ? `ntfy: ${nf.ntfy_topic}` : '1-Click ntfy.sh / Webhook / Email' },
        { label: 'Home WAN Public IP Change Alert', ready: Boolean(nf.remote_guard_enabled || srv.remote_guard?.enabled), defaultHint: '5-Min Home WAN Public IP Monitor' }
      ]
    },
    {
      id: 'qs-restricted-wifi',
      icon: '🏨',
      title: 'Connect Safely on Hotel & Public Wi-Fi (Captive Portal + MAC Privacy)',
      category: 'Travel & Network Compatibility',
      categoryGroup: 'travel',
      helpTopic: 'qs-restricted-wifi',
      summary: `Keep your VPN working smoothly on hotel, campus, office, or public Wi-Fi that blocks standard UDP port ${getProviderDefaultPort(prov)} or drops large packets.`,
      whyTogether: `Strict guest networks often block UDP port ${getProviderDefaultPort(prov)}, throttle un-clamped MTU packets, or intercept plain DNS lookups. This card coordinates HTTPS port ${COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443} fallback, safe ${COCKPIT_DEFAULTS.MTU} MTU + TCP MSS clamping, WAN uplink/MAC privacy, and encrypted DoH bootstrap in one place.`,
      deps: [
        { label: 'UDP :443 / Resilient Endpoint Port', ready: adv.wg_endpoint_port === '443' || adv.wg_endpoint_port === '53' || Boolean(s.stealth_mode), defaultHint: `UDP :${COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443} (HTTPS Port)` },
        { label: 'Safe Travel MTU Ceiling (≤ 1380)', ready: Number(s.mtu || COCKPIT_DEFAULTS.MTU) <= 1380, defaultHint: `${COCKPIT_DEFAULTS.MTU} Bytes` },
        { label: 'TCP MSS Clamping (mtu_fix)', ready: adv.mtu_fix !== false, defaultHint: 'Enabled' },
        (() => {
          const rawDoh = adv.doh_bootstrap !== undefined ? adv.doh_bootstrap : s.doh_bootstrap;
          return { label: 'Encrypted DoH Endpoint Bootstrap', ready: rawDoh === true || rawDoh === 1 || rawDoh === '1', defaultHint: 'Enabled (HTTPS DNS)' };
        })()
      ]
    },
    {
      id: 'qs-ovpn-fallback',
      icon: '🛟',
      title: 'Bypass Blocked Hotel & Office Wi-Fi (OpenVPN® Stealth TCP :443)',
      category: 'Reliability & Uptime',
      categoryGroup: 'advanced',
      helpTopic: 'qs-ovpn-fallback',
      summary: 'Set up an automatic OpenVPN® TCP :443 backup tunnel so your VPN stays connected on strict hotel or office Wi-Fi that blocks all UDP traffic.',
      whyTogether: 'When a network blocks all UDP packets, WireGuard® cannot complete a handshake. Having an OpenVPN® TCP :443 backup ready requires the openvpn-openssl engine, an imported .ovpn profile, optional Vault credentials, and enabling the automatic TCP :443 fallback switch.',
      deps: [
        { label: 'OpenVPN® Engine Installed', ready: Boolean(state.status?.ovpn_installed || ov.installed), defaultHint: (state.status?.ovpn_installed || ov.installed) ? 'Installed' : 'Auto-installs openvpn-openssl' },
        { label: '.ovpn Profile Loaded', ready: Array.isArray(ov.profiles) && ov.profiles.length > 0, defaultHint: Array.isArray(ov.profiles) && ov.profiles.length > 0 ? `${ov.profiles.length} profile(s) ready` : 'Upload .ovpn profile' },
        { label: 'Automatic TCP :443 Failover Armed', ready: Boolean(ov.stealth_fallback || state.status?.ovpn_stealth_fallback || state.status?.ovpn_fallback), defaultHint: 'Enabled' }
      ]
    },
    {
      id: 'qs-console-nat',
      icon: '🎮',
      title: 'Fix Game Console Strict NAT (PS5 / Xbox) (Port Forwarding + Packet Steering)',
      category: 'Gaming & Hosting',
      categoryGroup: 'advanced',
      helpTopic: 'qs-console-nat',
      summary: 'Get Open NAT on your PS5, Xbox, or gaming PC with automatic port forwarding, multi-core packet steering, and low-latency tuning.',
      whyTogether: 'Forwarding a port fails if the target device IP isn’t set, if the NAT-PMP lease daemon isn’t running, or if CPU packet steering is off during heavy UDP bursts. This setup configures the target LAN device, starts the port-forward lease loop, and enables multi-core packet steering.',
      deps: [
        { label: 'Automated Port-Forward Daemon', ready: Boolean(pf.enabled), defaultHint: 'Enabled (NAT-PMP / PIA API)' },
        { label: 'Target Console / PC LAN IP', ready: Boolean(pf.target_ip), defaultHint: pf.target_ip ? `${pf.target_ip}:${pf.target_port || 3074}` : 'Select LAN Device + Port' },
        { label: 'Multi-Core CPU Packet Steering', ready: Boolean(adv.packet_steering), defaultHint: 'Enabled Across All CPU Cores' }
      ]
    },
    {
      id: 'qs-datacap-saver',
      icon: '📶',
      title: 'Save Data on Cellular & Metered Hotspots (Monthly Data-Cap Guard)',
      category: 'Metered Connections',
      categoryGroup: 'advanced',
      helpTopic: 'qs-datacap-saver',
      summary: 'Track monthly GB usage, switch background checks to lightweight ping-only probes, and get alerted before hitting your data cap.',
      whyTogether: 'On metered connections (satellite links, 5G cellular home internet, travel hotspots), periodic speed benchmarks can quietly consume gigabytes of data. This setup sets your monthly GB cap and billing reset day, switches health checks to low-data ping mode, and arms an 80%/100% quota alert.',
      deps: [
        { label: 'Monthly Data Cap & Reset Day', ready: Number(s.data_cap_gb || 0) > 0, defaultHint: Number(s.data_cap_gb || 0) > 0 ? `${s.data_cap_gb} GB (Day ${s.billing_reset_day || 1})` : '1000 GB (Reset Day 1)' },
        { label: 'Metered WAN Low-Data Health Probes', ready: Boolean(s.metered_wan_saver), defaultHint: 'Enabled (Ping-only checks)' },
        { label: 'Quota Warning Alert Threshold', ready: Number(s.data_cap_gb || 0) > 0 && Number(s.data_cap_warn_pct || 80) > 0, defaultHint: `Alert at ${s.data_cap_warn_pct || 80}% & 100%` }
      ]
    }
  ].map(item => {
    const total = item.deps.length;
    const readyCount = item.deps.filter(d => d.ready).length;
    // 5S-03: Only show amber "partial" when the wizard's primary opt-in feature is actually enabled;
    // untouched optional wizards whose baseline defaults (e.g. IPv6 block or MTU) happen to match stay neutral "Optional / Not Enabled".
    const primaryActive = Boolean(item.deps[0]?.ready);
    const status = readyCount === total ? 'ready' : ((readyCount > 0 && primaryActive) ? 'partial' : 'none');
    return { ...item, totalCount: total, readyCount, status };
  });
}
window.getQuickSetupCatalog = getQuickSetupCatalog;

export async function ensureQuickSetupDataLoaded() {
  try {
    const [sRes, srvRes, apRes, sbRes, cfgRes, stRes, nfRes, pfRes, ovRes, vRes, stLive] = await Promise.all([
      ubus.call('wgopilot', 'getSettings').catch(() => null),
      ubus.call('wgopilot', 'getServerStatus').catch(() => null),
      ubus.call('wgopilot', 'getAutopilot').catch(() => null),
      ubus.call('wgopilot', 'getStandby').catch(() => null),
      ubus.call('wgopilot', 'getConfigs').catch(() => null),
      ubus.call('wgopilot', 'getSplitTunnel').catch(() => null),
      ubus.call('wgopilot', 'getNotifications').catch(() => null),
      ubus.call('wgopilot', 'getPortForward').catch(() => null),
      callRpc('getOvpnStatus').catch(() => null),
      callRpc('getVaultStatus').catch(() => null),
      ubus.call('wgopilot', 'getStatus').catch(() => null)
    ]);
    if (vRes && (Array.isArray(vRes.providers) || Array.isArray(vRes.vault))) {
      state.vaultStatus = vRes;
    }
    if (stLive && stLive.status === 'ok') {
      state.status = { ...state.status, ...stLive };
    }
    if (sRes && sRes.status === 'ok') {
      state.settings = sRes;
      window.reconcileServerDiscreetAndStealthState?.(sRes, { allowRender: false });
    }
    if (srvRes && srvRes.status === 'ok') { state.server = srvRes; state._serverLoadedOnce = true; }
    if (!state.maintenance) state.maintenance = { loaded: true };
    if (apRes) state.maintenance.autopilot = apRes;
    if (sbRes) state.maintenance.standby = sbRes;
    if (cfgRes && Array.isArray(cfgRes.configs)) { state.configs = cfgRes.configs; state._configsLoadedOnce = true; }
    if (stRes && stRes.status === 'ok') {
      state.splitTunnel = {
        ...stRes,
        presetsMtime: Number(stRes.bypass_tree_mtime ?? stRes.mtime ?? state.splitTunnel?.presetsMtime ?? 0) || 0
      };
      state._splitTunnelLoadedOnce = true;
    }
    if (nfRes && nfRes.status === 'ok') {
      state.notifications.mtime = Number(nfRes.mtime || 0) || 0;
      state.notifications.config = {
        ...state.notifications.config,
        enabled: nfRes.enabled === 1 || nfRes.enabled === true,
        service: nfRes.service || 'ntfy',
        ntfy_topic: nfRes.ntfy_topic || '',
        ntfy_server: nfRes.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER,
        discord_webhook_set: Boolean(nfRes.discord_webhook_set || (nfRes.discord_webhook && String(nfRes.discord_webhook).includes('••••'))),
        telegram_bot_token_set: Boolean(nfRes.telegram_bot_token_set || (nfRes.telegram_bot_token && String(nfRes.telegram_bot_token).includes('••••'))),
        telegram_chat_id: nfRes.telegram_chat_id || '',
        generic_url: nfRes.generic_url || '',
        smtp_to: nfRes.smtp_to || '',
        throttle_minutes: nfRes.throttle_minutes ?? (COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN ?? 30),
        wan_down_threshold_min: nfRes.wan_down_threshold_min ?? (COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN ?? 10),
        remote_guard_enabled: Boolean(nfRes.remote_guard_enabled === 1 || nfRes.remote_guard_enabled === true || nfRes.remote_guard_enabled === '1')
      };
      state.notifications._loadedOnce = true;
    }
    if (pfRes) state.portForward = pfRes;
    if (ovRes && ovRes.status === 'ok') state.ovpn = { ...state.ovpn, ...ovRes, loading: false };
    state._quickSetupLoadedOnce = true;
  } catch (e) {
    console.warn('Quick Setup data load warning:', e);
    state._quickSetupLoadedOnce = true;
  }
}
window.ensureQuickSetupDataLoaded = ensureQuickSetupDataLoaded;

export async function openQuickSetupModal(qsId) {
  if (!qsId) return;
  if (state.helpModal) {
    state.helpModal = null;
    document.getElementById('help-modal-backdrop')?.remove();
  }
  const catalog = getQuickSetupCatalog();
  const item = catalog.find(c => c.id === qsId);
  const title = item ? item.title : 'Flight Wizard';
  const alreadyLoaded = Boolean(state._quickSetupLoadedOnce);
  state.quickSetupModal = { active: true, id: qsId, busy: false, loading: !alreadyLoaded, stepStatus: '', receipt: null };
  showFlightProgressModal(
    `Opening ${title}...`,
    'Loading live router settings & dependency status — please wait...',
    alreadyLoaded ? 60 : 0,
    { isPopupLoad: true }
  );
  if (!alreadyLoaded) {
    renderContentArea();
  }
  try {
    await ensureQuickSetupDataLoaded();
  } finally {
    if (state.quickSetupModal?.active && state.quickSetupModal.id === qsId) {
      state.quickSetupModal.loading = false;
      renderContentArea();
      notifyPopupRenderComplete();
    } else {
      notifyPopupRenderComplete();
    }
  }
}
window.openQuickSetupModal = openQuickSetupModal;

export function closeQuickSetupModal() {
  if (state.quickSetupModal?.busy) return;
  state.quickSetupModal = { active: false, id: '', busy: false, loading: false, stepStatus: '', receipt: null };
  notifyPopupClosedComplete();
  renderContentArea();
  Promise.all([
    ensureQuickSetupDataLoaded().catch(() => {}),
    Promise.resolve(refreshTelemetry?.({ force: true })).catch(() => {})
  ]).then(() => {
    renderContentArea();
  });
  if (typeof window.syncActiveViewSilently === 'function') {
    setTimeout(() => window.syncActiveViewSilently('auto'), 60);
  }
}
window.closeQuickSetupModal = closeQuickSetupModal;

export function openLastWizardRollbackModal() {
  const last = state.lastWizardRollback;
  if (!last || !last.qsId) return;
  state.quickSetupModal = {
    active: true,
    id: last.qsId,
    busy: false,
    loading: false,
    stepStatus: '',
    receipt: last
  };
  renderContentArea();
}
window.openLastWizardRollbackModal = openLastWizardRollbackModal;

export function setQuickSetupCategory(cat = 'all') {
  state.quickSetupCategory = cat || 'all';
  renderContentArea();
}
window.setQuickSetupCategory = setQuickSetupCategory;

export function renderQuickSetupOverviewHtml() {
  const catalog = getQuickSetupCatalog();
  const activeSec = (typeof window.getRouteActiveSection === 'function')
    ? window.getRouteActiveSection('quick-setup')
    : (state.routeSection?.['quick-setup'] || 'all');

  const curProv = (state.status?.active_provider || state.status?.provider || state.settings?.provider || '').toLowerCase();
  const brandMeta = getProviderBrandMeta(curProv);
  const provLabel = brandMeta.label;
  const provIcon = brandMeta.icon;
  const vList = Array.isArray(state.vaultStatus?.providers)
    ? state.vaultStatus.providers
    : (Array.isArray(state.vaultStatus?.vault) ? state.vaultStatus.vault : []);
  const activeVaultEntry = vList.find(p => String(p.id || p.provider || p.key || '').toLowerCase() === curProv);
  const hasVaultKey = curProv === 'custom'
    ? Boolean(state.status?.connected || state.status?.hostname)
    : Boolean(activeVaultEntry?.stored || activeVaultEntry?.has_key || (state.status?.connected && state.status?.active_provider && String(state.status.active_provider).toLowerCase() === curProv));
  const isWanLbl = (v) => !v || /^(none|direct\s+wan|native\s+wan)/i.test(String(v).trim());
  const rawGateLbl = state.status?.connected
    ? (!isWanLbl(state.status?.location) ? state.status.location : (!isWanLbl(state.status?.hostname) ? state.status.hostname : (!isWanLbl(state.status?.city) ? state.status.city : 'Active Tunnel')))
    : (!isWanLbl(state.status?.city) ? state.status.city : (!isWanLbl(state.status?.hostname) ? state.status.hostname : (!isWanLbl(state.status?.location) ? state.status.location : 'Direct WAN (Disconnected)')));
  const gateLabel = (window.formatDestinationLabel && !isWanLbl(rawGateLbl) && rawGateLbl !== 'Active Tunnel' && rawGateLbl !== 'Direct WAN (Disconnected)')
    ? window.formatDestinationLabel(rawGateLbl)
    : rawGateLbl;
  const isConfigured = Boolean(curProv && curProv !== 'none' && (hasVaultKey || curProv === 'custom'));
  const readyTotal = catalog.filter(c => c.status === 'ready').length + (isConfigured ? 1 : 0);
  const partialTotal = catalog.filter(c => c.status === 'partial').length;

  const showProviderWizard = activeSec === 'all' || activeSec === 'qs-provider-wizard';
  const isSingleFeatureSec = Boolean(activeSec && activeSec !== 'all' && activeSec !== 'qs-feature-wizards' && activeSec !== 'qs-provider-wizard');
  const showFeatureWizards = activeSec === 'all' || activeSec === 'qs-feature-wizards' || isSingleFeatureSec;

  const filteredCatalog = isSingleFeatureSec
    ? catalog.filter(c => c.id === activeSec)
    : catalog;
  const curCat = isSingleFeatureSec ? 'all' : (state.quickSetupCategory || 'all');
  const displayedCatalog = curCat === 'all'
    ? filteredCatalog
    : filteredCatalog.filter(c => c.categoryGroup === curCat);
  const focusedItem = isSingleFeatureSec ? (filteredCatalog[0] || null) : null;

  let bannerIcon = '🚀';
  let bannerTitle = 'Flight Wizards (10 Guided) — Onboarding &amp; 1-Click Feature Workflows';
  let bannerDesc = 'Guided configuration for WireGuard® and OpenVPN®: launch the <strong>3-Step Provider, Key &amp; First-Flight Wizard</strong> for initial onboarding, or choose any of the <strong>9 1-Click Feature Wizards</strong> below with <strong>recommended defaults already filled in</strong>.';
  if (activeSec === 'qs-provider-wizard') {
    bannerIcon = '🧭';
    bannerTitle = 'Flight Wizards — 3-Step Provider, Key &amp; First-Flight Wizard';
    bannerDesc = 'Step-by-step onboarding for WireGuard® and OpenVPN®: select your VPN provider, seal your private key into the router Hardware Vault, and choose your destination gate.';
  } else if (activeSec === 'qs-feature-wizards') {
    bannerIcon = '⚡';
    bannerTitle = 'Flight Wizards — 1-Click Multi-Setting Feature Wizards (All 9)';
    bannerDesc = 'Choose any of the <strong>9 1-Click Feature Wizards</strong> below to coordinate multiple router, firewall, DNS, and split-tunnel settings in one pass with recommended defaults pre-filled.';
  } else if (focusedItem) {
    bannerIcon = focusedItem.icon || '⚡';
    bannerTitle = `Flight Wizard — ${escapeHtml(focusedItem.title)}`;
    bannerDesc = `Review the coordinated settings and live readiness checklist for <strong>${escapeHtml(focusedItem.title)}</strong> below, then click <strong>Open Wizard</strong> on the card to customize or apply.`;
  }

  const lastRollback = state.lastWizardRollback;
  const hasRollbackItems = Boolean(lastRollback && Array.isArray(lastRollback.items) && lastRollback.items.some(it => it.changed));

  return `
    <!-- Top Header Banner -->
    <div class="card" style="margin-bottom: 16px; padding: 18px 22px; background: linear-gradient(135deg, rgba(0, 180, 216, 0.12), rgba(15, 23, 42, 0.85)); border: 1.5px solid rgba(0, 180, 216, 0.4);">
      <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; flex-wrap: wrap;">
        <div style="max-width: 780px;">
          <div style="font-size: 18px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>${bannerIcon}</span> ${bannerTitle}
            <button type="button" class="card-help-btn" onclick="window.showHelpModal('${escapeJsAttr(activeSec === 'qs-provider-wizard' ? 'qs-provider-wizard' : (focusedItem?.helpTopic || 'quick-setup-overview'))}')" title="Learn about Flight Wizards">ℹ️ Help</button>
            ${renderRelatedMenuBtn(activeSec === 'qs-provider-wizard' ? 'qs-provider-wizard' : (focusedItem ? focusedItem.id : 'quick-setup-overview'))}
          </div>
          <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 6px; line-height: 1.5;">
            ${bannerDesc}
          </div>
        </div>
        <div class="u-flex-center-wrap">
          ${hasRollbackItems ? `
            <button type="button" class="hud-toggle-btn" onclick="window.openLastWizardRollbackModal()" style="font-size: 11.5px; padding: 5px 11px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); background: rgba(245, 158, 11, 0.10); font-weight: 800;" title="View change summary or roll back settings from ${escapeHtml(lastRollback.title)}">
              ↩️ Last Wizard Receipt / Rollback
            </button>
          ` : ''}
          ${activeSec !== 'all' ? `
            <button type="button" class="hud-toggle-btn" onclick="window.selectRouteSection('quick-setup', 'all')" style="font-size: 11.5px; padding: 5px 11px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Show all Flight Wizards">
              📑 Show All Wizards
            </button>
          ` : ''}
          ${activeSec === 'qs-provider-wizard' ? `
            <span class="${isConfigured ? 'badge-pass' : 'badge-warn'}" style="padding: 5px 10px; font-size: 11.5px;">${isConfigured ? '🟢 3-Step Wizard Configured' : '🟡 Action Needed'}</span>
          ` : (focusedItem ? (() => {
            const fCls = focusedItem.status === 'ready' ? 'badge-pass' : (focusedItem.status === 'partial' ? 'badge-warn' : 'badge-neutral');
            const fTxt = focusedItem.status === 'ready'
              ? `🟢 Configured (${focusedItem.readyCount}/${focusedItem.totalCount})`
              : (focusedItem.status === 'partial' ? `🟡 Partial (${focusedItem.readyCount}/${focusedItem.totalCount} Ready)` : '⚪ Optional — Not Enabled');
            return `<span class="${fCls}" style="padding: 5px 10px; font-size: 11.5px;">${escapeHtml(fTxt)}</span>`;
          })() : `
            <span class="badge-pass" style="padding: 5px 10px; font-size: 11.5px;">🟢 ${readyTotal} Configured</span>
            ${partialTotal > 0 ? `<span class="badge-warn" style="padding: 5px 10px; font-size: 11.5px;">🟡 ${partialTotal} Partial</span>` : ''}
          `)}
        </div>
      </div>
    </div>

    <!-- 🧭 3-Step Provider, Key & First-Flight Wizard Hero Card -->
    ${showProviderWizard ? `
      <div id="card-qs-provider-wizard" class="card" style="margin-bottom: 24px; padding: 22px 24px; background: linear-gradient(135deg, rgba(16, 185, 129, 0.10), rgba(15, 23, 42, 0.90)); border: 1.5px solid rgba(16, 185, 129, 0.45);">
        <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 16px; flex-wrap: wrap; margin-bottom: 16px;">
          <div>
            <div style="font-size: 17px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
              <span>🧭</span> 3-Step Provider, Key &amp; First-Flight Wizard
              <span class="${isConfigured ? 'badge-pass' : 'badge-warn'}" style="font-size: 11px;">${isConfigured ? '🟢 CONFIGURED' : '🟡 ACTION NEEDED'}</span>
              <button type="button" class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('qs-provider-wizard')" title="Open Help for 3-Step Provider, Key &amp; First-Flight Wizard">ℹ️ Help</button>
              ${renderRelatedMenuBtn('qs-provider-wizard')}
            </div>
            <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 4px;">
              Step-by-step first setup for WireGuard® &amp; OpenVPN®: pick your VPN provider, lock your private key into the encrypted Hardware Vault, and choose your destination location.
            </div>
          </div>
          <button type="button" class="hud-toggle-btn" onclick="window.setWizardStep(1); window.navigate('setup');" style="background: var(--status-emerald); color: #040914; font-weight: 800; padding: 8px 16px; font-size: 12.5px; border-radius: var(--radius-sm);" title="Launch full 3-step provider &amp; first-flight wizard">
            🧭 Launch 3-Step Provider Wizard →
          </button>
        </div>

        <!-- 3-Step Status Row: Provider, Vault, Destination Gate -->
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 14px;">
          <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 12px 14px; display: flex; flex-direction: column; justify-content: space-between;">
            <div>
              <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700; letter-spacing: 0.3px;">Step 1: Active Provider</div>
              <div style="font-size: 13.5px; font-weight: 700; color: var(--text-main); margin-top: 5px; display: flex; align-items: center; gap: 6px;">
                <span>${provIcon}</span> ${escapeHtml(provLabel)}
              </div>
            </div>
            <div style="margin-top: 10px;">
              <button type="button" class="hud-toggle-btn" onclick="window.setWizardStep(1); window.navigate('setup');" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);">
                ✏️ Change Provider (Step 1)
              </button>
            </div>
          </div>
          <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 12px 14px; display: flex; flex-direction: column; justify-content: space-between;">
            <div>
              <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700; letter-spacing: 0.3px;">Step 2: Hardware Key Vault</div>
              <div style="font-size: 13.5px; font-weight: 700; color: ${hasVaultKey ? 'var(--status-emerald)' : 'var(--status-amber)'}; margin-top: 5px; display: flex; align-items: center; gap: 6px;">
                <span>🔐</span> ${hasVaultKey ? 'Key Sealed (AES-256)' : (curProv === 'custom' ? 'BYO .conf/.ovpn Profile' : 'No Key Stored')}
              </div>
            </div>
            <div style="margin-top: 10px;">
              <button type="button" class="hud-toggle-btn" onclick="window.setWizardStep(2); window.navigate('setup');" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);">
                🔑 Manage Keys (Step 2)
              </button>
            </div>
          </div>
          <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 12px 14px; display: flex; flex-direction: column; justify-content: space-between;">
            <div>
              <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700; letter-spacing: 0.3px;">Step 3: Destination Gate</div>
              <div style="font-size: 13.5px; font-weight: 700; color: var(--text-main); margin-top: 5px; display: flex; align-items: center; gap: 6px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap;">
                <span>🌐</span> ${escapeHtml(gateLabel)}
              </div>
            </div>
            <div style="margin-top: 10px;">
              <button type="button" class="hud-toggle-btn" onclick="window.setWizardStep(3); window.navigate('setup');" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);">
                🛫 Select Gate (Step 3)
              </button>
            </div>
          </div>
        </div>
      </div>
    ` : ''}

    <!-- ⚡ 9 Multi-Setting Feature Wizards Grid -->
    ${showFeatureWizards ? `
      ${!isSingleFeatureSec ? `
        <div style="margin-bottom: 12px; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px;">
          <strong style="font-size: 15px; color: var(--text-main); display: flex; align-items: center; gap: 6px;">
            <span>⚡</span> 1-Click Multi-Setting Feature Wizards (${displayedCatalog.length})
          </strong>
          <div class="u-flex-gap6-wrap">
            ${[
              { id: 'all', label: `All Wizards (${filteredCatalog.length})` },
              { id: 'household', label: `🏠 Household & Daily VPN (${filteredCatalog.filter(c => c.categoryGroup === 'household').length})` },
              { id: 'travel', label: `✈️ Remote Access & Travel (${filteredCatalog.filter(c => c.categoryGroup === 'travel').length})` },
              { id: 'advanced', label: `🛡️ Reliability, Gaming & Metered (${filteredCatalog.filter(c => c.categoryGroup === 'advanced').length})` }
            ].map(p => {
              const isAct = curCat === p.id;
              return `
                <button type="button" class="hud-toggle-btn" onclick="window.setQuickSetupCategory('${escapeJsAttr(p.id)}')" style="font-size: 11.5px; font-weight: 700; padding: 5px 11px; ${isAct ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--text-main); border-color: var(--border-subtle);'}">
                  ${escapeHtml(p.label)}
                </button>
              `;
            }).join('')}
          </div>
        </div>
      ` : ''}
      <div style="display: grid; grid-template-columns: ${isSingleFeatureSec ? 'minmax(0, 820px)' : 'repeat(auto-fill, minmax(min(380px, 100%), 1fr))'}; gap: 16px;">
        ${displayedCatalog.map(item => {
          const badgeCls = item.status === 'ready' ? 'badge-pass' : (item.status === 'partial' ? 'badge-warn' : 'badge-neutral');
          const badgeTxt = item.status === 'ready'
            ? `🟢 Configured (${item.readyCount}/${item.totalCount})`
            : (item.status === 'partial' ? `🟡 Partial (${item.readyCount}/${item.totalCount} Ready)` : '⚪ Optional — Not Enabled');
          const borderCol = item.status === 'ready'
            ? 'rgba(16, 185, 129, 0.45)'
            : (item.status === 'partial' ? 'rgba(245, 158, 11, 0.45)' : 'var(--border-subtle)');

          return `
            <div
              id="qs-tile-${escapeHtml(item.id)}"
              class="card"
              onclick="window.openQuickSetupModal('${escapeJsAttr(item.id)}')"
              style="margin-bottom: 0; padding: 18px 20px; cursor: pointer; border: 1.5px solid ${borderCol}; display: flex; flex-direction: column; justify-content: space-between; transition: transform 0.15s ease, border-color 0.15s ease;"
              title="Click to open ${escapeHtml(item.title)} Flight Wizard"
            >
              <div>
                <div style="display: flex; justify-content: space-between; align-items: flex-start; flex-wrap: wrap; gap: 10px; margin-bottom: 10px;">
                  <div style="display: flex; align-items: flex-start; gap: 10px; flex: 1 1 210px; min-width: 180px;">
                    <span style="font-size: 22px; flex-shrink: 0; line-height: 1.2;">${item.icon}</span>
                    <div style="min-width: 0; flex: 1;">
                      <div style="font-size: 14.5px; font-weight: 800; color: var(--text-main); line-height: 1.3; overflow-wrap: break-word;">${escapeHtml(item.title)}</div>
                      <div style="font-size: 10.5px; color: var(--accent-cyan); font-weight: 700; text-transform: uppercase; letter-spacing: 0.4px; margin-top: 3px;">${escapeHtml(item.category)}</div>
                    </div>
                  </div>
                  <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap; flex-shrink: 0; margin-left: auto;" onclick="event.stopPropagation();">
                    <span class="${badgeCls}" style="font-size: 10.5px; white-space: nowrap;">${escapeHtml(badgeTxt)}</span>
                    <button type="button" class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('${escapeJsAttr(item.helpTopic || 'quick-start')}')" title="Open Help for ${escapeHtml(item.title)}">ℹ️ Help</button>
                    ${renderRelatedMenuBtn(item.id)}
                  </div>
                </div>

                <div style="font-size: 12px; color: var(--text-muted); line-height: 1.45; margin-bottom: 12px;">
                  ${escapeHtml(item.summary)}
                </div>

                <div style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 12px; margin-bottom: 14px;">
                  <div style="font-size: 10.5px; font-weight: 800; color: var(--text-dim); text-transform: uppercase; margin-bottom: 6px;">Coordinated Settings Included:</div>
                  ${item.deps.map(d => `
                    <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; font-size: 11.5px; padding: 2.5px 0;">
                      <span style="color: ${d.ready ? 'var(--status-emerald)' : 'var(--text-main)'}; display: inline-flex; align-items: center; gap: 5px;">
                        <strong style="font-family: var(--font-mono);">${d.ready ? '✓' : '○'}</strong> ${escapeHtml(d.label)}
                      </span>
                      <span style="color: var(--text-dim); font-size: 10.5px; font-family: var(--font-mono); text-align: right;">${escapeHtml(d.defaultHint)}</span>
                    </div>
                  `).join('')}
                </div>
              </div>

              <div style="display: flex; justify-content: space-between; align-items: center; padding-top: 8px; border-top: 1px solid var(--border-subtle);">
                <span class="u-text-xs-dim">Pre-filled with safe defaults</span>
                <span style="font-size: 12px; font-weight: 800; color: var(--accent-cyan); display: inline-flex; align-items: center; gap: 4px;">
                  ${item.status === 'ready' ? '⚙️ Review / Modify →' : '🚀 Open Wizard →'}
                </span>
              </div>
            </div>
          `;
        }).join('')}
      </div>
    ` : ''}
  `;
}
window.renderQuickSetupOverviewHtml = renderQuickSetupOverviewHtml;

function renderQuickSetupFormFields(item, forceDefaults = Boolean(state.quickSetupModal?.forceDefaults)) {
  const liveS = state.settings || {};
  const liveAdv = liveS.advanced || {};
  const liveSrv = state.server || {};
  const liveAp = state.maintenance?.autopilot || {};
  const liveSb = state.maintenance?.standby || liveS.standby || {};
  const liveSt = state.splitTunnel || {};
  const liveNf = state.notifications?.config || {};
  const livePf = state.portForward || {};
  const liveOv = state.ovpn || {};

  const s = forceDefaults ? {} : liveS;
  const adv = forceDefaults ? {} : liveAdv;
  const srv = liveSrv;
  const sb = forceDefaults ? {} : liveSb;
  const st = liveSt;
  const nf = forceDefaults ? {} : liveNf;
  const pf = forceDefaults ? {} : livePf;
  const ov = liveOv;
  const prov = String(liveS.provider || state.status?.provider || 'nordvpn').toLowerCase();
  const isCustomMode = ['custom', 'manual', 'static'].includes(prov);
  const cfgList = Array.isArray(state.configs) ? state.configs : [];

  const fieldStateMeta = (isMatched, curDisp) => ({
    cls: isMatched ? 'field-state-recommended' : 'field-state-will-change',
    tag: isMatched
      ? `<span class="field-state-tag badge-pass">✓ Active on Router</span>`
      : `<span class="field-state-tag badge-warn">✨ Recommended (Current: ${escapeHtml(String(curDisp ?? 'Not Set'))})</span>`
  });

  if (item.id === 'qs-dial-home') {
    const liveIso = Boolean(liveSrv.isolate_lan || state.status?.server_isolate_lan);
    const rawRouting = (!forceDefaults && srv.active)
      ? (liveIso ? 'guest_isolated' : (srv.routing || 'lan_only'))
      : 'lan_only';
    const defRouting = rawRouting === 'split' ? 'lan_only' : rawRouting;
    const defPort = (!forceDefaults && srv.active && srv.port) ? srv.port : (defRouting === 'guest_isolated' ? 443 : 51821);
    const defEp = srv.custom_endpoint || srv.endpoint || srv.remote_guard?.wan_ip || srv.wan_ip || '';
    const hasPeers = Array.isArray(srv.clients) && srv.clients.length > 0;
    const defPeerName = hasPeers ? '' : 'Travel-Laptop';
    const liveEffRouting = liveSrv.active ? (liveIso ? 'guest_isolated' : (liveSrv.routing === 'split' ? 'lan_only' : (liveSrv.routing || 'lan_only'))) : 'Server Off';
    const fsRouting = fieldStateMeta(Boolean(liveSrv.active && liveEffRouting === defRouting), liveEffRouting);
    const fsPort = fieldStateMeta(Boolean(liveSrv.active && String(liveSrv.port || 51821) === String(defPort)), liveSrv.active ? `UDP :${liveSrv.port || 51821}` : 'Server Off');
    const fsEp = fieldStateMeta(Boolean(defEp && (liveSrv.custom_endpoint === defEp || liveSrv.endpoint === defEp)), liveSrv.custom_endpoint || liveSrv.endpoint || 'Auto');
    const liveGuardOn = Boolean(liveSrv.remote_guard?.enabled || liveNf.remote_guard_enabled || state.status?.remote_guard_enabled);
    const hasLiveGuard = liveSrv.remote_guard?.enabled !== undefined || liveNf.remote_guard_enabled !== undefined || state.status?.remote_guard_enabled !== undefined;
    const defGuard = (!forceDefaults && hasLiveGuard) ? (liveGuardOn ? '1' : '0') : '1';
    const prevNon443Port = (Number(defPort) && Number(defPort) !== 443) ? String(defPort) : '51821';
    const fsGuard = fieldStateMeta(liveGuardOn, liveGuardOn ? 'Enabled' : 'Disabled');
    const fsPeer = fieldStateMeta(hasPeers, hasPeers ? `${srv.clients.length} peer(s)` : '0 peers');
    return `
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsRouting.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Client Routing Mode</span>${fsRouting.tag}</label>
          <select id="qs-dh-routing" class="cockpit-select u-w-100" onchange="const pEl = document.getElementById('qs-dh-port'); if (!pEl) return; if (this.value === 'guest_isolated') { if (pEl.value && pEl.value !== '443') pEl.setAttribute('data-prev-port', pEl.value); pEl.value = '443'; } else if (pEl.value === '443') { pEl.value = pEl.getAttribute('data-prev-port') || '51821'; }">
            <option value="lan_only" ${defRouting === 'lan_only' ? 'selected' : ''}>🏠 Split-Tunnel (Home LAN Access Only — Recommended for Travel)</option>
            <option value="full" ${defRouting === 'full' ? 'selected' : ''}>🌐 Full-Tunnel (Route All Remote Internet + Home LAN)</option>
            <option value="guest_isolated" ${defRouting === 'guest_isolated' ? 'selected' : ''}>🛡️ Guest Internet-Only (Isolate Home LAN + Stealth UDP :443)</option>
          </select>
          <div class="form-help">Split-tunnel keeps home LAN fast; Guest Internet-Only isolates guests from home NAS/LAN and locks UDP :443.</div>
        </div>
        <div class="form-group ${fsPort.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Inbound UDP Listen Port</span>${fsPort.tag}</label>
          <input type="number" id="qs-dh-port" class="cockpit-input u-w-100" min="1" max="65535" data-prev-port="${escapeHtml(prevNon443Port)}" value="${escapeHtml(String(defPort))}" >
          <div class="form-help">Default: <code>51821</code> (or <code>443</code> in Guest Internet-Only mode; forward on upstream ISP router if needed).</div>
        </div>
        <div class="form-group ${fsEp.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Home WAN Public IP or DDNS Hostname</span>${fsEp.tag}</label>
          <input type="text" id="qs-dh-endpoint" class="cockpit-input u-w-100" value="${escapeHtml(defEp)}" placeholder="Auto-detect Home WAN Public IP" >
          <div class="form-help">Pre-filled with your detected Home WAN Public IP (or enter your Dynamic DNS hostname).</div>
        </div>
        <div class="form-group ${fsGuard.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Remote Lockout &amp; 5-Min WAN IP Guard</span>${fsGuard.tag}</label>
          <select id="qs-dh-guard" class="cockpit-select u-w-100" >
            <option value="1" ${defGuard === '1' ? 'selected' : ''}>🟢 Enabled — Monitor Upstream WAN IP &amp; UDP :443 Fallback (Recommended)</option>
            <option value="0" ${defGuard === '0' ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Checks your upstream public IP every 5 minutes and notifies you if your ISP changes it.</div>
        </div>
      </div>
      <div class="grid-2" style="gap: 14px; margin-top: 14px;">
        <div class="form-group ${fsPeer.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>${hasPeers ? `Add Another Travel Device Profile (Optional — ${srv.clients.length} created)` : 'First Travel Device Profile Name (Generates QR)'}</span>${fsPeer.tag}</label>
          <input type="text" id="qs-dh-client" class="cockpit-input u-w-100" value="${escapeHtml(defPeerName)}" placeholder="e.g. Travel-Laptop or iPhone-16" >
          <div class="form-help">${hasPeers ? `Existing peers: ${srv.clients.map(c => escapeHtml(c.name || '')).join(', ')}. Leave blank to keep existing peers only.` : 'Clicking Setup creates this peer and pops open its QR code & .conf download.'}</div>
        </div>
        <div class="form-group u-mb-0" >
          <label class="form-label">Peer Access Expiration (New Profile)</label>
          <select id="qs-dh-expiry" class="cockpit-select u-w-100" >
            <option value="0" selected>♾️ Never Expires (Permanent Peer)</option>
            <option value="1">⏳ 1 Day (24-Hour Guest Pass)</option>
            <option value="7">🗓️ 7 Days (1-Week Trip)</option>
            <option value="30">📅 30 Days (1-Month Trip)</option>
            <option value="90">📆 90 Days (3-Month Trip)</option>
          </select>
          <div class="form-help">Automatically revoke guest or travel-trip peer credentials after the chosen period.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-self-healing') {
    const curActiveProf = String(state.status?.profile || '').replace(/\.conf$/i, '');
    const otherConfigs = cfgList.filter(c => String(c.name || c).replace(/\.conf$/i, '') !== curActiveProf);
    const defStandbyConf = sb.pin_target || (otherConfigs[0] ? (otherConfigs[0].name || otherConfigs[0]) : '');
    const liveRtt = Number(liveAp.max_rtt_ms ?? liveAdv.max_rtt_ms ?? liveS.max_rtt_ms ?? (COCKPIT_DEFAULTS.MAX_RTT_MS ?? 450));
    const liveLoss = Number(liveAp.max_loss_pct ?? liveAdv.max_loss_pct ?? liveS.max_loss_pct ?? (COCKPIT_DEFAULTS.MAX_LOSS_PCT ?? 40));
    const liveHs = Number(liveAdv.handshake_timeout ?? liveS.handshake_timeout ?? (COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180));
    const rawLiveEpWd = liveAdv.endpoint_watchdog ?? liveS.endpoint_watchdog;
    const liveEpWd = rawLiveEpWd !== false && rawLiveEpWd !== '0' && rawLiveEpWd !== 0;
    const defRtt = (!forceDefaults && liveRtt > 0 && liveRtt <= 350) ? liveRtt : (COCKPIT_DEFAULTS.SELF_HEAL_RTT_MS ?? 250);
    const defLoss = (!forceDefaults && liveLoss > 0 && liveLoss <= 30) ? liveLoss : (COCKPIT_DEFAULTS.SELF_HEAL_LOSS_PCT ?? 15);
    const defHs = (!forceDefaults && liveHs > 0) ? liveHs : (COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180);
    const canUsePools = window.doesCurrentProviderSupportPools ? window.doesCurrentProviderSupportPools() : true;
    const liveGateMode = String(liveS.gate_select || state.status?.gate_select || (canUsePools ? 'pool' : 'server'));
    const defGateMode = canUsePools ? 'pool' : 'keep';
    const liveCron = String(liveAp.schedule || 'off').trim();
    const defCron = (!forceDefaults && liveAp.enabled && ['*/1 * * * *', '*/2 * * * *', '*/5 * * * *'].includes(liveCron)) ? liveCron : '*/2 * * * *';

    const fsStandby = fieldStateMeta(Boolean(cfgList.length >= 2 && (liveSb.pinned || liveSb.ready || cfgList.some(c => c.is_standby))), liveSb.pin_target || liveSb.host || 'None');
    const fsGate = fieldStateMeta((defGateMode === 'pool' && liveGateMode === 'pool') || (defGateMode === 'keep' && Boolean(liveSb.ready || liveSb.host)), liveGateMode);
    const fsCron = fieldStateMeta(Boolean(liveAp.enabled && liveCron === defCron), liveAp.enabled ? liveCron : 'Off');
    const fsRtt = fieldStateMeta(liveRtt === Number(defRtt), liveRtt > 0 ? `${liveRtt} ms` : 'Off');
    const fsLoss = fieldStateMeta(liveLoss === Number(defLoss), liveLoss > 0 ? `${liveLoss}%` : 'Off');
    const fsHs = fieldStateMeta(liveHs === Number(defHs), `${liveHs}s`);
    const fsEpWd = fieldStateMeta(liveEpWd, liveEpWd ? 'Enabled' : 'Disabled');

    return `
      <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: ${isCustomMode ? 'rgba(245, 158, 11, 0.1)' : 'rgba(0, 180, 216, 0.1)'}; border: 1px solid ${isCustomMode ? 'rgba(245, 158, 11, 0.4)' : 'rgba(0, 180, 216, 0.4)'}; margin-bottom: 14px;">
        <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
          <div>
            <strong style="font-size: 12.5px; color: var(--text-main);">
              ${isCustomMode ? '📁 Detected Mode: Manual Config Files (.conf)' : `🌐 Detected Mode: Automated Provider API (${escapeHtml(liveS.provider_label || prov.toUpperCase())})`}
            </strong>
            <div class="u-text-sm-muted">
              ${isCustomMode
                ? `You have <strong>${cfgList.length}</strong> WireGuard® <code>.conf</code> profile(s) stored on the router. Self-healing requires at least <strong>2</strong> <code>.conf</code> files so it has a backup server to switch to.`
                : (canUsePools
                  ? 'Autopilot will automatically fail over to your Warm Standby target (alternate regional pool or standalone server) if latency or packet loss exceeds your thresholds.'
                  : 'Autopilot will automatically fail over to your Warm Standby target (standalone server) if latency or packet loss exceeds your thresholds.')}
            </div>
          </div>
          ${isCustomMode ? `
            <label class="hud-toggle-btn" style="cursor: pointer; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
              📁 + Upload Backup .conf File
              <input type="file" accept=".conf" style="display: none;" onchange="window.uploadQuickSetupConfFile(this.files)">
            </label>
          ` : ''}
        </div>
      </div>

      <div class="grid-2" style="gap: 14px;">
        ${isCustomMode ? `
          <div class="form-group ${fsStandby.cls}" style="margin-bottom: 0;">
            <label class="form-label u-flex-between-gap6" ><span>Backup / Failover .conf Profile (Warm Standby)</span>${fsStandby.tag}</label>
            <select id="qs-sh-standby" class="cockpit-select u-w-100" >
              ${cfgList.length === 0 ? '<option value="">⚠️ No .conf files uploaded yet — click Upload above</option>' : ''}
              ${cfgList.map(c => {
                const nm = c.name || c.filename || c;
                const base = String(nm).replace(/\.conf$/i, '');
                const isAct = base === curActiveProf;
                return `<option value="${escapeHtml(nm)}" ${(!isAct && nm === defStandbyConf) ? 'selected' : ''} ${isAct ? 'disabled' : ''}>${escapeHtml(nm)}${isAct ? ' (Currently Active — Unavailable as Standby)' : ' (Backup Candidate)'}</option>`;
              }).join('')}
            </select>
            <div class="form-help">Select a different server <code>.conf</code> file than your active tunnel so Autopilot can swap to it on outage.</div>
          </div>
        ` : `
          <div class="form-group ${fsGate.cls}" style="margin-bottom: 0;">
            <label class="form-label u-flex-between-gap6" ><span>Provider Failover Mode (<code>GATE_SELECT</code>)</span>${fsGate.tag}</label>
            <select id="qs-sh-gatemode" class="cockpit-select u-w-100" >
              ${canUsePools ? `<option value="pool" ${defGateMode === 'pool' ? 'selected' : ''}>🌐 Provider Pool (City/Country + Warm Standby — Recommended)</option>` : ''}
              <option value="keep" ${defGateMode === 'keep' ? 'selected' : ''}>📌 Keep Current Gate Mode &amp; Refresh Warm Standby</option>
            </select>
            <div class="form-help">${canUsePools ? "Provider Pool connects via the provider's City/Country Pool domain (provider assigns backend node) and pairs with Warm Standby for sub-second failover." : 'Refreshes your Warm Standby backup server for sub-second failover.'}</div>
          </div>
        `}
        <div class="form-group ${fsCron.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Autopilot Check Interval (Cron)</span>${fsCron.tag}</label>
          <select id="qs-sh-cron" class="cockpit-select u-w-100" >
            <option value="*/2 * * * *" ${defCron === '*/2 * * * *' ? 'selected' : ''}>⏱️ Every 2 Minutes (Recommended Default)</option>
            <option value="*/1 * * * *" ${defCron === '*/1 * * * *' ? 'selected' : ''}>⚡ Every 1 Minute (Aggressive High-Availability)</option>
            <option value="*/5 * * * *" ${defCron === '*/5 * * * *' ? 'selected' : ''}>🌱 Every 5 Minutes (Light Mode)</option>
          </select>
          <div class="form-help">How often Autopilot verifies tunnel handshakes, ping latency, and packet loss.</div>
        </div>
        <div class="form-group ${fsRtt.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Max Ping Latency Before Failover (ms)</span>${fsRtt.tag}</label>
          <input type="number" id="qs-sh-rtt" class="cockpit-input u-w-100" min="100" max="2000" value="${escapeHtml(String(defRtt))}" >
          <div class="form-help">Default: <code>250 ms</code> (triggers failover if tunnel latency spikes above this ceiling).</div>
        </div>
        <div class="form-group ${fsLoss.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Max Packet Loss Before Failover (%)</span>${fsLoss.tag}</label>
          <input type="number" id="qs-sh-loss" class="cockpit-input u-w-100" min="10" max="90" value="${escapeHtml(String(defLoss))}" >
          <div class="form-help">Default: <code>15%</code> packet loss threshold.</div>
        </div>
        <div class="form-group ${fsHs.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Dead-Peer Handshake Timeout (Seconds)</span>${fsHs.tag}</label>
          <input type="number" id="qs-sh-hs" class="cockpit-input u-w-100" min="60" max="600" value="${escapeHtml(String(defHs))}" >
          <div class="form-help">Default: <code>180s</code> (3 minutes without a WireGuard® handshake triggers recovery).</div>
        </div>
        <div class="form-group ${fsEpWd.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Dynamic Endpoint DNS Watchdog</span>${fsEpWd.tag}</label>
          <select id="qs-sh-epwd" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || rawLiveEpWd === undefined || liveEpWd) ? 'selected' : ''}>🟢 Enabled — Auto-Re-Resolve Server Hostname IPs (Recommended)</option>
            <option value="0" ${(!forceDefaults && rawLiveEpWd !== undefined && !liveEpWd) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Automatically updates peer endpoint IP if your VPN provider rotates server DNS records.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-streaming-bypass') {
    const liveDoms = Array.isArray(liveSt.domains) ? liveSt.domains.map(d => String(d || '').toLowerCase()) : [];
    const liveDomCount = liveDoms.length;
    const lanDevices = Array.isArray(liveSt.devices) ? liveSt.devices : [];
    const hasBypassedDevs = lanDevices.some(d => d && (d.policy === 'wan' || d.bypassed));
    const streamPresetList = getQuickSetupPresetDomains('streaming');
    const bankPresetList = getQuickSetupPresetDomains('banking');
    const zoomPresetList = getQuickSetupPresetDomains('zoom');
    const hasStreamPack = liveDoms.some(d => streamPresetList.includes(d));
    const hasBankPack = liveDoms.some(d => bankPresetList.includes(d));
    const hasZoomPack = liveDoms.some(d => zoomPresetList.includes(d));
    const checkStream = forceDefaults || hasStreamPack || (liveDomCount === 0 && !hasBypassedDevs);
    const checkBank = forceDefaults || hasBankPack || (liveDomCount === 0 && !hasBypassedDevs);
    const checkZoom = !forceDefaults && hasZoomPack;
    const liveHijack = Boolean(liveAdv.dns_hijack ?? liveS.dns_hijack);
    const liveDot = Boolean(liveAdv.block_dot_doh ?? liveS.block_dot_doh);
    const liveIpv6 = String(liveS.ipv6_mode || 'block');
    const fsPacks = fieldStateMeta(liveDomCount >= 3 || hasBypassedDevs, `${liveDomCount} domain(s)`);
    const fsHijack = fieldStateMeta(liveHijack, liveHijack ? 'Enabled' : 'Disabled');
    const fsDot = fieldStateMeta(liveDot, liveDot ? 'Enabled' : 'Disabled');
    const fsIpv6 = fieldStateMeta(liveIpv6 === 'block', liveIpv6);
    return `
      <div class="form-group ${fsPacks.cls}" style="margin-bottom: 14px;">
        <label class="form-label u-flex-between-gap6" ><span>1-Click Domain Bypass Packs to Enable</span>${fsPacks.tag}</label>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 8px; padding: 10px 12px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm);">
          <label style="display: flex; align-items: center; gap: 8px; font-size: 12.5px; cursor: pointer;">
            <input type="checkbox" id="qs-sb-pack-streaming" ${checkStream ? 'checked' : ''}>
            <span>🎬 <strong>Streaming Pack</strong> (Major Video Streaming Platforms &amp; CDNs)</span>
          </label>
          <label style="display: flex; align-items: center; gap: 8px; font-size: 12.5px; cursor: pointer;">
            <input type="checkbox" id="qs-sb-pack-banking" ${checkBank ? 'checked' : ''}>
            <span>🏦 <strong>Banking &amp; Financial Pack</strong> (Major Retail Banks &amp; Payment Portals)</span>
          </label>
          <label style="display: flex; align-items: center; gap: 8px; font-size: 12.5px; cursor: pointer;">
            <input type="checkbox" id="qs-sb-pack-zoom" ${checkZoom ? 'checked' : ''}>
            <span>📞 <strong>Video Calls Pack</strong> (Video Conferencing &amp; Collaboration Direct WAN)</span>
          </label>
        </div>
      </div>
      <div class="form-group" style="margin-bottom: 14px;">
        <label class="form-label">Whole LAN Devices to Bypass VPN (Optional — Smart TV / Console / Apple TV)</label>
        ${lanDevices.length === 0 ? `
          <div style="padding: 9px 12px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); font-size: 11.5px; color: var(--text-dim);">
            No active DHCP LAN devices discovered yet — you can bypass by domain below or manage devices in Split-Tunneling anytime.
          </div>
        ` : `
          <div id="qs-sb-devices-list" style="display: grid; grid-template-columns: repeat(auto-fit, minmax(230px, 1fr)); gap: 8px; max-height: 150px; overflow-y: auto; padding: 10px 12px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm);">
            ${lanDevices.map((d, idx) => {
              const devIp = String(d.ip || '').trim();
              const devName = String(d.custom_name || d.name || d.hostname || 'LAN Device').trim();
              const isByp = Boolean(d.policy === 'wan' || d.bypassed);
              return `
                <label style="display: flex; align-items: center; justify-content: space-between; gap: 8px; font-size: 12px; cursor: pointer; padding: 3px 4px;">
                  <span style="display: flex; align-items: center; gap: 7px; min-width: 0;">
                    <input type="checkbox" id="qs-sb-dev-${idx}" class="qs-sb-dev-cb" value="${escapeHtml(devIp)}" data-name="${escapeHtml(devName)}" ${isByp ? 'checked' : ''}>
                    <span style="overflow: hidden; text-overflow: ellipsis; white-space: nowrap;"><strong>${escapeHtml(devName)}</strong> <code style="font-size: 10.5px; color: var(--text-dim);">${escapeHtml(devIp)}</code></span>
                  </span>
                  ${isByp ? `<span class="badge-pass" style="font-size: 9.5px; flex-shrink: 0;">Bypassed</span>` : ''}
                </label>
              `;
            }).join('')}
          </div>
        `}
        <div class="form-help">Optional: Route an entire Smart TV, Roku, Apple TV, or gaming console directly over your home ISP WAN.</div>
      </div>
      <div class="form-group" style="margin-bottom: 14px;">
        <label class="form-label">Additional Custom Domains or App Names (Optional)</label>
        <input type="text" id="qs-sb-custom" class="cockpit-input u-w-100" placeholder="e.g. stream-service.example.com, mycreditunion.org" >
        <div class="form-help">Comma or space-separated domains or app names to route directly through your ISP WAN.</div>
      </div>
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsHijack.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Force Smart-TVs to Use Router DNS (<code>DNS_HIJACK</code>)</span>${fsHijack.tag}</label>
          <select id="qs-sb-hijack" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || (liveAdv.dns_hijack === undefined && liveS.dns_hijack === undefined) || liveHijack) ? 'selected' : ''}>🟢 Enabled — Intercept Hardcoded 8.8.8.8 on TVs (Required for Bypass)</option>
            <option value="0" ${(!forceDefaults && (liveAdv.dns_hijack !== undefined || liveS.dns_hijack !== undefined) && !liveHijack) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Without this, Smart TVs bypass <code>dnsmasq</code> and streaming apps still see your VPN IP.</div>
        </div>
        <div class="form-group ${fsDot.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Block Browser DoH/DoT Bypass (<code>BLOCK_DOT_DOH</code>)</span>${fsDot.tag}</label>
          <select id="qs-sb-dot" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || (liveAdv.block_dot_doh === undefined && liveS.block_dot_doh === undefined) || liveDot) ? 'selected' : ''}>🟢 Enabled — Force Browsers Through Router DNS Table (Recommended)</option>
            <option value="0" ${(!forceDefaults && (liveAdv.block_dot_doh !== undefined || liveS.block_dot_doh !== undefined) && !liveDot) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Ensures desktop and mobile browser DNS lookups populate the router's bypass routing table.</div>
        </div>
        <div class="form-group ${fsIpv6.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>IPv6 Side-Channel Leak Policy (<code>IPV6_MODE</code>)</span>${fsIpv6.tag}</label>
          <select id="qs-sb-ipv6" class="cockpit-select u-w-100" >
            <option value="block" ${(forceDefaults || liveIpv6 !== 'native') ? 'selected' : ''}>🟢 Block IPv6 — Prevent Dual-Stack Region Mismatch (Recommended)</option>
            <option value="native" ${(!forceDefaults && liveIpv6 === 'native') ? 'selected' : ''}>🌐 Native IPv6</option>
          </select>
          <div class="form-help">Prevents streaming apps from seeing conflicting IPv4 and IPv6 geolocations.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-family-shield') {
    const liveMode = String(liveS.dns_shield_mode || 'off');
    const curMode = (!forceDefaults && liveMode && liveMode !== 'off') ? liveMode : 'family';
    const liveSched = String(liveS.flight_schedule_mode || 'off');
    const curSched = (!forceDefaults && liveS.flight_schedule_mode) ? liveS.flight_schedule_mode : 'off';
    const liveHijack = Boolean(liveAdv.dns_hijack ?? liveS.dns_hijack);
    const liveDot = Boolean(liveAdv.block_dot_doh ?? liveS.block_dot_doh);
    const fsMode = fieldStateMeta(liveMode === curMode && liveMode !== 'off', liveMode);
    const fsHijack = fieldStateMeta(liveHijack, liveHijack ? 'Enabled' : 'Disabled');
    const fsDot = fieldStateMeta(liveDot, liveDot ? 'Enabled' : 'Disabled');
    const fsSched = fieldStateMeta(liveSched === curSched, liveSched);
    return `
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsMode.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Router-Wide DNS Protection Level</span>${fsMode.tag}</label>
          <select id="qs-fs-mode" class="cockpit-select u-w-100" >
            <option value="family" ${curMode === 'family' ? 'selected' : ''}>👨‍👩‍👧‍👦 Family Shield (Block Ads, Trackers, Malware &amp; Adult Sites + SafeSearch)</option>
            <option value="ads_malware" ${curMode === 'ads_malware' || curMode === 'standard' || curMode === 'ads' ? 'selected' : ''}>🛡️ Ad, Tracker &amp; Malware Shield Only (No Adult Content Filter)</option>
          </select>
          <div class="form-help">Runs entirely in <code>/tmp</code> RAM with zero router flash wear.</div>
        </div>
        <div class="form-group ${fsHijack.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Anti-Tamper Port 53 DNS Lock (<code>DNS_HIJACK</code>)</span>${fsHijack.tag}</label>
          <select id="qs-fs-hijack" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || (liveAdv.dns_hijack === undefined && liveS.dns_hijack === undefined) || liveHijack) ? 'selected' : ''}>🟢 Enabled — Redirect Custom Device DNS to Router Filter (Required)</option>
            <option value="0" ${(!forceDefaults && (liveAdv.dns_hijack !== undefined || liveS.dns_hijack !== undefined) && !liveHijack) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Stops devices from bypassing filtering by manually typing <code>8.8.8.8</code> or <code>1.1.1.1</code>.</div>
        </div>
        <div class="form-group ${fsDot.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Block Encrypted DoH / Browser Bypass (<code>BLOCK_DOT_DOH</code>)</span>${fsDot.tag}</label>
          <select id="qs-fs-dot" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || (liveAdv.block_dot_doh === undefined && liveS.block_dot_doh === undefined) || liveDot) ? 'selected' : ''}>🟢 Enabled — Block Browser DoH &amp; Private Relay Workarounds (Recommended)</option>
            <option value="0" ${(!forceDefaults && (liveAdv.block_dot_doh !== undefined || liveS.block_dot_doh !== undefined) && !liveDot) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Forces browsers and mobile OSes to fall back to the router's filtered DNS resolver.</div>
        </div>
        <div class="form-group ${fsSched.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Optional Daily Schedule Window</span>${fsSched.tag}</label>
          <select id="qs-fs-sched" class="cockpit-select u-w-100" >
            <option value="off" ${curSched === 'off' ? 'selected' : ''}>🕒 24/7 Continuous Protection (Recommended Default)</option>
            <option value="connect_window" ${curSched !== 'off' ? 'selected' : ''}>🌙 Enable Daily Scheduled Window (22:00 – 06:00)</option>
          </select>
          <div class="form-help">Keep protection active 24/7 or align with your household's daily schedule window.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-outage-alerts') {
    const curSvc = nf.service || 'ntfy';
    const hostSlug = String(liveS.site_label || liveS.router_hostname || 'router').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 10) || 'home';
    const ntfyPrefix = (typeof window.isDiscreetModeActive === 'function' && window.isDiscreetModeActive()) ? 'sys-gw' : 'wgopilot';
    if (!nf.ntfy_topic && state.quickSetupModal && !state.quickSetupModal._generatedNtfyTopic) {
      state.quickSetupModal._generatedNtfyTopic = `${ntfyPrefix}-${hostSlug}-${Math.floor(1000 + Math.random() * 9000)}`;
    }
    const defTopic = nf.ntfy_topic || state.quickSetupModal?._generatedNtfyTopic || `${ntfyPrefix}-${hostSlug}-alerts`;
    const defThr = (!forceDefaults && liveNf.enabled && liveNf.throttle_minutes) ? liveNf.throttle_minutes : 30;
    const hasLiveChannel = Boolean(liveNf.ntfy_topic || liveNf.discord_webhook_set || liveNf.telegram_bot_token_set || liveNf.generic_url || liveNf.smtp_to);
    const liveWanGuard = Boolean(liveNf.remote_guard_enabled || liveSrv.remote_guard?.enabled);
    const hasLiveWanGuard = liveNf.remote_guard_enabled !== undefined || liveSrv.remote_guard?.enabled !== undefined;
    const defWanGuard = (!forceDefaults && hasLiveWanGuard) ? (liveWanGuard ? '1' : '0') : '1';
    const targetPlaceholder = curSvc === 'discord'
      ? (nf.discord_webhook_set ? '•••••••• (Saved in Vault — paste new URL to replace)' : 'https://discord.com/api/webhooks/...')
      : (curSvc === 'telegram'
        ? (nf.telegram_bot_token_set ? '•••••••• (Saved in Vault — paste new token to replace)' : '123456:ABC-DEF...')
        : (curSvc === 'generic' ? 'https://your-webhook-endpoint.example.com/notify' : `e.g. ${ntfyPrefix}-${hostSlug}-alerts`));
    const fsSvc = fieldStateMeta(Boolean(liveNf.enabled && (liveNf.service || 'ntfy') === curSvc), liveNf.enabled ? (liveNf.service || 'ntfy') : 'Disabled');
    const fsTgt = fieldStateMeta(hasLiveChannel, hasLiveChannel ? 'Configured' : 'Not Set');
    const fsThr = fieldStateMeta(Boolean(liveNf.enabled && Number(liveNf.throttle_minutes || 30) === Number(defThr)), `${liveNf.throttle_minutes || 30} min`);
    const fsWan = fieldStateMeta(liveWanGuard, liveWanGuard ? 'Enabled' : 'Disabled');
    return `
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsSvc.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Notification Delivery Channel</span>${fsSvc.tag}</label>
          <select id="qs-oa-service" class="cockpit-select u-w-100" onchange="window.updateQuickSetupAlertChannelUI(this.value)">
            <option value="ntfy" ${curSvc === 'ntfy' ? 'selected' : ''}>📱 ntfy.sh™ Free Push App (Recommended — Zero Account / API Key Needed)</option>
            <option value="discord" ${curSvc === 'discord' ? 'selected' : ''}>💬 Discord® Channel Webhook</option>
            <option value="telegram" ${curSvc === 'telegram' ? 'selected' : ''}>✈️ Telegram® Bot</option>
            <option value="generic" ${curSvc === 'generic' ? 'selected' : ''}>🔗 Custom Webhook URL</option>
          </select>
          <div class="form-help">With <strong>ntfy.sh</strong>, just install the free ntfy phone app and subscribe to the topic name on the right.</div>
        </div>
        <div class="form-group ${fsTgt.cls}" style="margin-bottom: 0;" id="qs-oa-target-wrap">
          <label class="form-label u-flex-between-gap6" ><span id="qs-oa-target-label">${curSvc === 'discord' ? 'Discord Webhook URL' : (curSvc === 'telegram' ? 'Telegram Bot Token' : (curSvc === 'generic' ? 'Custom Webhook URL' : 'Private ntfy.sh Topic Name (Pre-Generated for You)'))}</span>${fsTgt.tag}</label>
          <input type="text" id="qs-oa-target" class="cockpit-input u-w-100" value="${escapeHtml(curSvc === 'ntfy' ? defTopic : (curSvc === 'generic' ? (nf.generic_url || '') : ''))}" placeholder="${escapeHtml(targetPlaceholder)}" >
          <div class="form-help" id="qs-oa-target-help">${curSvc === 'ntfy' ? `Subscribe to this exact topic in the ntfy iOS/Android app or at ${escapeHtml((nf.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER).replace(/\/+$/, ''))}/${escapeHtml(defTopic)}` : 'Saved securely in the router Hardware Vault.'}</div>
        </div>
        <div class="form-group" style="margin-bottom: 0; display: ${curSvc === 'telegram' ? 'block' : 'none'};" id="qs-oa-tgchat-wrap">
          <label class="form-label">Telegram Chat ID</label>
          <input type="text" id="qs-oa-tgchat" class="cockpit-input u-w-100" value="${escapeHtml(nf.telegram_chat_id || '')}" placeholder="e.g. 123456789 or -100123456789" >
        </div>
        <div class="form-group ${fsThr.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Anti-Spam Alert Cooldown (Minutes)</span>${fsThr.tag}</label>
          <input type="number" id="qs-oa-throttle" class="cockpit-input u-w-100" min="1" max="240" value="${escapeHtml(String(defThr))}" >
          <div class="form-help">Default: <code>30 min</code> minimum gap between repeated alerts.</div>
        </div>
        <div class="form-group ${fsWan.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Home WAN Public IP Change Watchdog</span>${fsWan.tag}</label>
          <select id="qs-oa-wanip" class="cockpit-select u-w-100" >
            <option value="1" ${defWanGuard === '1' ? 'selected' : ''}>🟢 Enabled — Alert Me If My ISP Changes My Home WAN Public IP (Recommended)</option>
            <option value="0" ${defWanGuard === '0' ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Checks your upstream router's Home WAN Public IPv4 every 5 minutes so you never lose remote access.</div>
        </div>
      </div>
      <div style="margin-top: 12px;">
        <label style="display: inline-flex; align-items: center; gap: 8px; font-size: 12.5px; cursor: pointer; color: var(--accent-cyan); font-weight: 700;">
          <input type="checkbox" id="qs-oa-sendtest" checked>
          <span>🔔 Send an instant test notification as soon as Setup completes</span>
        </label>
      </div>
    `;
  }

  if (item.id === 'qs-restricted-wifi') {
    const amneziaInstalled = Boolean(state.status?.amnezia_installed);
    const provDefPort = getProviderDefaultPort(prov);
    const livePort = String(liveAdv.wg_endpoint_port ?? liveS.wg_endpoint_port ?? '');
    const defPort = (!forceDefaults && (livePort === '443' || livePort === '53')) ? livePort : String(COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const liveMtu = Number(liveS.mtu || COCKPIT_DEFAULTS.MTU);
    const defMtu = (!forceDefaults && liveMtu <= 1380) ? liveMtu : COCKPIT_DEFAULTS.MTU;
    const rawLiveMss = liveAdv.mtu_fix ?? liveS.mtu_fix;
    const liveMss = rawLiveMss !== false && rawLiveMss !== '0' && rawLiveMss !== 0;
    const rawLiveDoh = liveAdv.doh_bootstrap !== undefined ? liveAdv.doh_bootstrap : liveS.doh_bootstrap;
    const liveDoh = rawLiveDoh === true || rawLiveDoh === 1 || rawLiveDoh === '1';
    const liveUplink = String(liveS.wan_interface || state.status?.wan_interface || 'auto');
    const liveMac = String(liveS.wan_mac_mode || state.status?.wan_mac_mode || 'restore');
    const defMac = (liveMac === 'random_client') ? 'random_client' : 'restore';
    const curAwg = s.awg_preset || 'off';
    const fsPort = fieldStateMeta(livePort === defPort, livePort || `${provDefPort} (Default)`);
    const fsMtu = fieldStateMeta(liveMtu === Number(defMtu), `${liveMtu} B`);
    const fsMss = fieldStateMeta(liveMss, liveMss ? 'Enabled' : 'Disabled');
    const fsDoh = fieldStateMeta(liveDoh, liveDoh ? 'Enabled' : 'Disabled');
    const fsUplink = fieldStateMeta(true, liveUplink);
    const fsMac = fieldStateMeta(defMac === liveMac && defMac === 'random_client', liveMac === 'random_client' ? 'Consumer OUI' : 'Factory MAC');
    return `
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsPort.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Outbound VPN Endpoint Port (<code>WG_ENDPOINT_PORT</code>)</span>${fsPort.tag}</label>
          <select id="qs-rw-port" class="cockpit-select u-w-100" >
            <option value="443" ${defPort === '443' ? 'selected' : ''}>🟢 UDP :443 (HTTPS Port — Passes Hotel &amp; Campus Firewalls — Recommended)</option>
            <option value="53" ${defPort === '53' ? 'selected' : ''}>🌐 UDP :53 (DNS Port Alternative)</option>
            <option value="auto" ${defPort === 'auto' ? 'selected' : ''}>⚪ Provider Default (:${provDefPort})</option>
          </select>
          <div class="form-help">Many guest networks block port ${provDefPort} but allow UDP ${COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443} (used by HTTP/3 &amp; QUIC).</div>
        </div>
        <div class="form-group ${fsMtu.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Restricted-Wi-Fi Safe MTU (<code>MTU</code>)</span>${fsMtu.tag}</label>
          <input type="number" id="qs-rw-mtu" class="cockpit-input u-w-100" min="1280" max="1420" value="${escapeHtml(String(defMtu))}" >
          <div class="form-help">Default: <code>1350</code> bytes (prevents silent packet drops on double-NAT hotel/cellular links).</div>
        </div>
        <div class="form-group ${fsMss.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>TCP MSS Clamping (<code>MTU_FIX</code>)</span>${fsMss.tag}</label>
          <select id="qs-rw-mss" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || rawLiveMss === undefined || liveMss) ? 'selected' : ''}>🟢 Enabled — Auto-Clamp TCP Segment Size (Recommended)</option>
            <option value="0" ${(!forceDefaults && rawLiveMss !== undefined && !liveMss) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Ensures TLS handshakes never stall over restricted Wi-Fi uplinks.</div>
        </div>
        <div class="form-group ${fsDoh.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Encrypted DNS Endpoint Bootstrap (<code>DOH_BOOTSTRAP</code>)</span>${fsDoh.tag}</label>
          <select id="qs-rw-doh" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || rawLiveDoh === undefined || liveDoh) ? 'selected' : ''}>🟢 Enabled — Resolve VPN Servers via Encrypted HTTPS :443 (Recommended)</option>
            <option value="0" ${(!forceDefaults && rawLiveDoh !== undefined && !liveDoh) ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Bypasses local Wi-Fi DNS interception when connecting to your VPN provider.</div>
        </div>
        <div class="form-group ${fsUplink.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>WAN Uplink Source (Phone Tethering / Repeater)</span>${fsUplink.tag}</label>
          <select id="qs-rw-uplink" class="cockpit-select u-w-100" >
            <option value="auto" ${liveUplink === 'auto' ? 'selected' : ''}>🌐 Auto-Detect Primary WAN (Default)</option>
            <option value="usb0" ${liveUplink === 'usb0' ? 'selected' : ''}>📱 USB Phone Tethering (usb0)</option>
            <option value="rndis0" ${liveUplink === 'rndis0' ? 'selected' : ''}>📱 USB RNDIS Tethering (rndis0)</option>
            <option value="wwan0" ${liveUplink === 'wwan0' ? 'selected' : ''}>📶 Cellular / USB Modem (wwan0)</option>
            <option value="wwan" ${liveUplink === 'wwan' ? 'selected' : ''}>📶 Travel Wi-Fi Hotspot Repeater (wwan)</option>
            <option value="sta0" ${liveUplink === 'sta0' ? 'selected' : ''}>📶 Travel Wi-Fi Client Station (sta0)</option>
          </select>
          <div class="form-help">Switch upstream uplink to a USB-tethered phone or hotel Wi-Fi repeater in the same step.</div>
        </div>
        <div class="form-group ${fsMac.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Hotel WAN MAC Privacy (Client OUI)</span>${fsMac.tag}</label>
          <select id="qs-rw-mac" class="cockpit-select u-w-100" >
            <option value="restore" ${defMac !== 'random_client' ? 'selected' : ''}>⚪ Restore / Factory Default WAN MAC</option>
            <option value="random_client" ${defMac === 'random_client' ? 'selected' : ''}>🎭 Randomize WAN MAC (Consumer Laptop / Phone OUI)</option>
          </select>
          <div class="form-help">Randomizing the WAN MAC disguises router hardware vendor OUI on hotel or public Wi-Fi portals.</div>
        </div>
      </div>

      <div style="margin-top: 14px; padding: 12px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
        <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
          <div style="flex: 1; min-width: 240px;">
            <label class="form-label" style="margin-bottom: 2px;">Optional: AmneziaWG Packet Jitter Framing (<code>AWG_PRESET</code>)</label>
            <div class="u-text-115-muted">
              ${amneziaInstalled
                ? '🟢 <strong>kmod-amneziawg is installed.</strong> You can enable Tier 1 burst-timing jitter (compatible with commercial VPNs &amp; WARP) or generate a free Cloudflare® WARP AWG profile.'
                : '🔒 <strong>Requires kmod-amneziawg:</strong> Standard WireGuard® does not alter packet headers. The 4 compatibility settings above work with standard WireGuard®; install AmneziaWG only if you also need packet-framing jitter.'}
            </div>
          </div>
          ${amneziaInstalled ? `
            <select id="qs-rw-awg" class="cockpit-select" style="min-width: 240px;">
              <option value="keep" ${curAwg === 'off' ? 'selected' : ''}>⚪ Keep Current (${escapeHtml(curAwg)})</option>
              <option value="mobile_light" ${curAwg === 'mobile_light' ? 'selected' : ''}>🟡 Mobile Light Jitter (Commercial VPN / WARP Safe)</option>
              <option value="dpi_balanced" ${curAwg === 'dpi_balanced' ? 'selected' : ''}>🟡 Balanced Jitter (Commercial VPN / WARP Safe)</option>
            </select>
          ` : `
            <button type="button" class="hud-toggle-btn" onclick="window.installAmneziaWgUI()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
              📦 Install AmneziaWG Engine (Optional)
            </button>
          `}
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-console-nat') {
    const lanDevices = Array.isArray(st.devices) ? st.devices : [];
    const defIp = (!forceDefaults && pf.target_ip) ? pf.target_ip : (lanDevices[0]?.ip || getDynamicLanExampleIp(100));
    const defPort = (!forceDefaults && pf.target_port) ? pf.target_port : 3074;
    const livePfIp = String(livePf.target_ip || '');
    const livePfPort = String(livePf.target_port || '');
    const liveSteer = Boolean(liveAdv.packet_steering ?? liveS.packet_steering);
    const fsIp = fieldStateMeta(Boolean(livePf.enabled && livePfIp && livePfIp === defIp), livePfIp || 'Not Set');
    const fsPort = fieldStateMeta(Boolean(livePf.enabled && livePfPort && String(livePfPort) === String(defPort)), livePfPort || 'Not Set');
    const fsSteer = fieldStateMeta(liveSteer, liveSteer ? 'Enabled' : 'Disabled');
    return `
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsIp.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Pick Console or PC from Discovered LAN Devices</span>${fsIp.tag}</label>
          <select id="qs-cn-picker" class="cockpit-select u-w-100" onchange="if(this.value) document.getElementById('qs-cn-ip').value = this.value;">
            <option value="">— Select a connected LAN device (or type IP on right) —</option>
            ${lanDevices.map(d => `<option value="${escapeHtml(d.ip)}" ${d.ip === defIp ? 'selected' : ''}>${escapeHtml(d.name || d.hostname || 'LAN Device')} (${escapeHtml(d.ip)})</option>`).join('')}
          </select>
          <div class="form-help">Selecting a device here automatically fills its LAN IPv4 address.</div>
        </div>
        <div class="form-group ${fsIp.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Target Console / PC LAN IPv4 Address</span>${fsIp.tag}</label>
          <input type="text" id="qs-cn-ip" class="cockpit-input u-w-100" value="${escapeHtml(defIp)}" placeholder="${escapeHtml(getDynamicLanExampleIp(100))}" >
          <div class="form-help">Inbound forwarded VPN traffic will be routed directly to this LAN IP.</div>
        </div>
        <div class="form-group ${fsPort.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Target Local Port (<code>1–65535</code>)</span>${fsPort.tag}</label>
          <input type="number" id="qs-cn-port" class="cockpit-input u-w-100" min="1" max="65535" value="${escapeHtml(String(defPort))}" >
          <div class="form-help">Default: <code>3074</code> (Standard console &amp; PC multiplayer port, or enter your app port).</div>
        </div>
        <div class="form-group ${fsSteer.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Multi-Core CPU Packet Steering &amp; Gaming Queue</span>${fsSteer.tag}</label>
          <select id="qs-cn-steering" class="cockpit-select u-w-100" >
            <option value="gaming" ${(forceDefaults || !s.workload_profile || s.workload_profile === 'gaming') ? 'selected' : ''}>🎮 Enable Multi-Core Packet Steering + Low-Latency Gaming Profile (Recommended)</option>
            <option value="steering_only" ${(!forceDefaults && s.workload_profile && s.workload_profile !== 'gaming') ? 'selected' : ''}>⚡ Enable Multi-Core Packet Steering Only</option>
          </select>
          <div class="form-help">Spreads UDP packet interrupts across all CPU cores to eliminate frame-time jitter.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-ovpn-fallback') {
    const ovInstalled = Boolean(state.status?.ovpn_installed || ov.installed);
    const ovProfiles = Array.isArray(ov.profiles) ? ov.profiles : [];
    const liveFb = Boolean(liveOv.stealth_fallback || state.status?.ovpn_stealth_fallback || state.status?.ovpn_fallback);
    const hasCreds = Boolean(liveOv.has_credentials);
    const fsFb = fieldStateMeta(liveFb, liveFb ? 'Enabled' : 'Disabled');
    const fsProf = fieldStateMeta(ovProfiles.length > 0, ovProfiles.length > 0 ? `${ovProfiles.length} profile(s)` : '0 profiles');
    const fsCreds = fieldStateMeta(hasCreds, hasCreds ? 'Stored in Vault' : 'Optional');
    return `
      ${!providerSupportsOpenVpn(prov) ? (() => {
        const pMeta = getProviderMeta(prov);
        const pName = pMeta?.name || prov.toUpperCase();
        const reason = pMeta?.protocol_notices?.openvpn?.reason || `${pName} operates on WireGuard® only.`;
        return `
        <div style="padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1.5px solid rgba(245, 158, 11, 0.5); margin-bottom: 14px; font-size: 12px; color: var(--text-main); line-height: 1.45;">
          <strong style="color: var(--status-amber);">⚠️ ${escapeHtml(pName)} Advisory (WireGuard®-Only Provider):</strong>
          ${escapeHtml(reason)} To use automatic TCP <code>:443</code> OpenVPN® fallback on strict networks, upload a secondary provider's <code>.ovpn</code> profile above.
        </div>
        `;
      })() : ''}
      <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: ${ovInstalled ? 'rgba(16, 185, 129, 0.1)' : 'rgba(245, 158, 11, 0.1)'}; border: 1px solid ${ovInstalled ? 'rgba(16, 185, 129, 0.4)' : 'rgba(245, 158, 11, 0.4)'}; margin-bottom: 14px; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <div>
          <strong style="font-size: 12.5px; color: var(--text-main);">
            ${ovInstalled ? '🟢 OpenVPN® Engine (openvpn-openssl) Installed' : '📦 OpenVPN® Engine Not Installed Yet'}
          </strong>
          <div class="u-text-sm-muted">
            ${ovInstalled
              ? `You have <strong>${ovProfiles.length}</strong> <code>.ovpn</code> profile(s) imported.`
              : 'When you click Setup below, WGOPilot will automatically install openvpn-openssl and configure TCP :443 fallback.'}
          </div>
        </div>
        <label class="hud-toggle-btn" style="cursor: pointer; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; font-size: 11.5px; padding: 6px 12px;">
          📁 + Upload .ovpn Profile
          <input type="file" accept=".ovpn,.conf" style="display: none;" onchange="window.uploadQuickSetupOvpnFile(this.files)">
        </label>
      </div>

      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsFb.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Automatic TCP :443 Fallback When UDP Is Blocked</span>${fsFb.tag}</label>
          <select id="qs-ov-fallback" class="cockpit-select u-w-100" >
            <option value="1" ${(forceDefaults || (liveOv.stealth_fallback === undefined && state.status?.ovpn_stealth_fallback === undefined && state.status?.ovpn_fallback === undefined) || liveFb) ? 'selected' : ''}>🟢 Enabled — Auto-Switch to OpenVPN® TCP :443 If WireGuard® UDP Fails (Recommended)</option>
            <option value="0" ${(!forceDefaults && (liveOv.stealth_fallback !== undefined || state.status?.ovpn_stealth_fallback !== undefined || state.status?.ovpn_fallback !== undefined) && !liveFb) ? 'selected' : ''}>⚪ Disabled (Manual Switch Only)</option>
          </select>
          <div class="form-help">Allows Autopilot to fall back to TCP port 443 on strict networks that drop all UDP traffic.</div>
        </div>
        <div class="form-group ${fsProf.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Preferred .ovpn Profile</span>${fsProf.tag}</label>
          <select id="qs-ov-profile" class="cockpit-select u-w-100" >
            ${ovProfiles.length === 0 ? '<option value="">(Upload a .ovpn file above or after setup)</option>' : ''}
            ${ovProfiles.map(p => {
              const fn = p.filename || p.name || p;
              return `<option value="${escapeHtml(fn)}" ${p.active ? 'selected' : ''}>${escapeHtml(fn)}</option>`;
            }).join('')}
          </select>
          <div class="form-help">Choose which imported <code>.ovpn</code> profile serves as your TCP :443 backup.</div>
        </div>
        <div class="form-group ${fsCreds.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>OpenVPN® Service Username (Optional — Hardware Vault)</span>${fsCreds.tag}</label>
          <input type="text" id="qs-ov-user" class="cockpit-input u-w-100" placeholder="Leave blank if already saved in Vault" >
          <div class="form-help">Note: Providers like NordVPN® and Proton VPN® use separate "Service Credentials" for OpenVPN®.</div>
        </div>
        <div class="form-group ${fsCreds.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>OpenVPN® Service Password (Optional — Hardware Vault)</span>${fsCreds.tag}</label>
          <div class="secret-input-wrap">
            <input type="password" id="qs-ov-pass" data-secret-protected="1" class="cockpit-input secret-protected-input u-w-100" placeholder="•••••••• (Encrypted in AES-256 Vault)" >
            <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('qs-ov-pass', this)" title="Show / Hide Password (Copy & Right-Click Disabled)">👁️</button>
          </div>
          <div class="form-help">Encrypted in <code>${escapeHtml(COCKPIT_DEFAULTS.PATHS.VAULT)}</code> and injected automatically on connect.</div>
        </div>
      </div>
    `;
  }

  if (item.id === 'qs-datacap-saver') {
    const liveCap = Number(liveS.data_cap_gb || 0);
    const liveDay = Number(liveS.billing_reset_day || 1);
    const liveSaver = liveS.metered_wan_saver === true || liveS.metered_wan_saver === 1 || liveS.metered_wan_saver === '1';
    const liveWarn = Number(liveS.data_cap_warn_pct || 80);
    const defCap = (!forceDefaults && liveCap > 0) ? liveCap : 1000;
    const defDay = (!forceDefaults && liveDay > 0) ? liveDay : 1;
    const defWarn = (!forceDefaults && liveWarn > 0) ? liveWarn : 80;
    const defSaver = (!forceDefaults && liveCap > 0) ? liveSaver : true;
    const fsCap = fieldStateMeta(liveCap > 0 && liveCap === Number(defCap), liveCap > 0 ? `${liveCap} GB` : '0 (Off)');
    const fsDay = fieldStateMeta(liveCap > 0 && liveDay === Number(defDay), `Day ${liveDay}`);
    const fsSaver = fieldStateMeta(liveSaver, liveSaver ? 'Enabled' : 'Disabled');
    const fsWarn = fieldStateMeta(liveCap > 0 && liveWarn === Number(defWarn), `${liveWarn}%`);
    return `
      <div style="display: flex; gap: 8px; align-items: center; flex-wrap: wrap; margin-bottom: 12px;">
        <span style="font-size: 11.5px; color: var(--text-dim); font-weight: 700;">Quick Cap Presets:</span>
        <button type="button" class="hud-toggle-btn" onclick="document.getElementById('qs-dc-cap').value='50'" style="font-size: 11px; padding: 3px 9px;">📱 50 GB Travel Hotspot</button>
        <button type="button" class="hud-toggle-btn" onclick="document.getElementById('qs-dc-cap').value='300'" style="font-size: 11px; padding: 3px 9px;">📡 300 GB 5G Cellular</button>
        <button type="button" class="hud-toggle-btn" onclick="document.getElementById('qs-dc-cap').value='1000'" style="font-size: 11px; padding: 3px 9px;">🛰️ 1000 GB (1 TB Satellite / Home Plan)</button>
      </div>
      <div class="grid-2" style="gap: 14px;">
        <div class="form-group ${fsCap.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Monthly Data Cap Limit (GB)</span>${fsCap.tag}</label>
          <input type="number" id="qs-dc-cap" class="cockpit-input u-w-100" min="1" max="50000" value="${escapeHtml(String(defCap))}" >
          <div class="form-help">Default: <code>1000 GB</code> (enter your ISP, satellite, or hotspot monthly allowance in gigabytes).</div>
        </div>
        <div class="form-group ${fsDay.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Monthly Billing Reset Day (<code>1–31</code>)</span>${fsDay.tag}</label>
          <input type="number" id="qs-dc-day" class="cockpit-input u-w-100" min="1" max="31" value="${escapeHtml(String(defDay))}" >
          <div class="form-help">Day of the month when your ISP resets your data counter (<code>1–31</code>; Default: Day <code>1</code>).</div>
        </div>
        <div class="form-group ${fsSaver.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Metered WAN Low-Data Mode (<code>METERED_WAN_SAVER</code>)</span>${fsSaver.tag}</label>
          <select id="qs-dc-saver" class="cockpit-select u-w-100" >
            <option value="1" ${defSaver ? 'selected' : ''}>🟢 Enabled — Use Ping-Only Health Checks &amp; Skip Heavy Speedtests (Recommended)</option>
            <option value="0" ${!defSaver ? 'selected' : ''}>⚪ Disabled</option>
          </select>
          <div class="form-help">Prevents background tasks from running multi-megabyte download speed tests.</div>
        </div>
        <div class="form-group ${fsWarn.cls}" style="margin-bottom: 0;">
          <label class="form-label u-flex-between-gap6" ><span>Quota Warning Threshold (%)</span>${fsWarn.tag}</label>
          <input type="number" id="qs-dc-warn" class="cockpit-input u-w-100" min="50" max="100" value="${escapeHtml(String(defWarn))}" >
          <div class="form-help">Default: <code>80%</code> (fires a push/email alert at ${escapeHtml(String(defWarn))}% and 100% of your monthly cap).</div>
        </div>
      </div>
    `;
  }

  return '';
}

export function updateQuickSetupAlertChannelUI(svc) {
  const lbl = document.getElementById('qs-oa-target-label');
  const inp = document.getElementById('qs-oa-target');
  const hlp = document.getElementById('qs-oa-target-help');
  const tgWrap = document.getElementById('qs-oa-tgchat-wrap');
  const nf = state.notifications?.config || {};
  const liveS = state.status || {};
  if (tgWrap) tgWrap.style.display = svc === 'telegram' ? 'block' : 'none';
  if (!lbl || !inp || !hlp) return;
  if (svc === 'ntfy') {
    const hostSlug = String(liveS.site_label || liveS.router_hostname || 'home').toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 10) || 'home';
    const ntfyPrefix = (typeof window.isDiscreetModeActive === 'function' && window.isDiscreetModeActive()) ? 'sys-gw' : 'wgopilot';
    if (!nf.ntfy_topic && state.quickSetupModal && !state.quickSetupModal._generatedNtfyTopic) {
      state.quickSetupModal._generatedNtfyTopic = `${ntfyPrefix}-${hostSlug}-${Math.floor(1000 + Math.random() * 9000)}`;
    }
    const defTopic = nf.ntfy_topic || state.quickSetupModal?._generatedNtfyTopic || `${ntfyPrefix}-${hostSlug}-alerts`;
    const ntfyBase = (nf.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER).replace(/\/+$/, '');
    lbl.textContent = 'Private ntfy.sh Topic Name (Pre-Generated for You)';
    inp.value = defTopic;
    inp.placeholder = `e.g. ${ntfyPrefix}-${hostSlug}-alerts`;
    hlp.textContent = `Subscribe to this topic in the free ntfy phone app or at ${ntfyBase}/${defTopic}`;
  } else if (svc === 'discord') {
    lbl.textContent = 'Discord Webhook URL';
    inp.value = '';
    inp.placeholder = nf.discord_webhook_set ? '•••••••• (Saved in Vault — paste new URL to replace)' : 'https://discord.com/api/webhooks/...';
    hlp.textContent = 'Encrypted and stored in the router Hardware Vault.';
  } else if (svc === 'telegram') {
    lbl.textContent = 'Telegram Bot Token';
    inp.value = '';
    inp.placeholder = nf.telegram_bot_token_set ? '•••••••• (Saved in Vault — paste new token to replace)' : '123456:ABC-DEF...';
    hlp.textContent = 'Enter your BotFather token and Telegram Chat ID.';
  } else {
    lbl.textContent = 'Custom Webhook URL';
    inp.value = nf.generic_url || '';
    inp.placeholder = 'https://your-webhook-endpoint.example.com/notify';
    hlp.textContent = 'Receives JSON POST payloads on tunnel events.';
  }
}
window.updateQuickSetupAlertChannelUI = updateQuickSetupAlertChannelUI;

export function resetQuickSetupDefaults(qsId) {
  state.quickSetupModal = { active: true, id: qsId, busy: false, loading: false, stepStatus: '', forceDefaults: true };
  renderContentArea();
  showToast('↺ Restored recommended default values in form fields.', 'info');
}
window.resetQuickSetupDefaults = resetQuickSetupDefaults;

export async function uploadQuickSetupConfFile(files) {
  if (!files || !files.length) return;
  const file = files[0];
  try {
    const content = stripInvisibleChars(await file.text());
    showFlightProgressModal('Uploading Backup .conf Profile...', `Importing ${file.name} and sealing private keys in Hardware Vault...`, 0);
    const res = await ubus.call('wgopilot', 'importConfig', { filename: file.name, content, provider: 'custom' });
    hideFlightProgressModal();
    if (res && res.status === 'ok') {
      showToast(`✓ Imported ${res.filename || file.name}!`, 'success');
      const cfgRes = await ubus.call('wgopilot', 'getConfigs').catch(() => null);
      if (cfgRes && Array.isArray(cfgRes.configs)) state.configs = cfgRes.configs;
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to import .conf file', 'error');
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Upload error: ' + e.message, 'error');
  }
}
window.uploadQuickSetupConfFile = uploadQuickSetupConfFile;

export async function uploadQuickSetupOvpnFile(files) {
  if (!files || !files.length) return;
  const file = files[0];
  try {
    const content = await file.text();
    const prov = String(state.settings?.provider || state.status?.provider || 'custom').toLowerCase();
    showFlightProgressModal('Uploading .ovpn Profile...', `Importing ${file.name}...`, 0);
    const res = await ubus.call('wgopilot', 'importOvpnProfile', { filename: file.name, content, provider: prov });
    hideFlightProgressModal();
    if (res && res.status === 'ok') {
      showToast(`✓ Imported ${file.name}!`, 'success');
      const ovRes = await callRpc('getOvpnStatus').catch(() => null);
      if (ovRes && ovRes.status === 'ok') state.ovpn = { ...state.ovpn, ...ovRes };
      renderContentArea();
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Failed to import .ovpn profile', 'error');
    }
  } catch (e) {
    hideFlightProgressModal();
    showToast('Upload error: ' + e.message, 'error');
  }
}
window.uploadQuickSetupOvpnFile = uploadQuickSetupOvpnFile;

export function renderQuickSetupModalHtml() {
  const modal = state.quickSetupModal;
  if (!modal?.active || !modal.id) return '';
  const catalog = getQuickSetupCatalog();
  const item = catalog.find(c => c.id === modal.id) || catalog[0];
  if (!item) return '';

  const badgeCls = item.status === 'ready' ? 'badge-pass' : (item.status === 'partial' ? 'badge-warn' : 'badge-neutral');
  const badgeTxt = item.status === 'ready'
    ? `🟢 Fully Configured (${item.readyCount}/${item.totalCount})`
    : (item.status === 'partial' ? `🟡 Partially Active (${item.readyCount}/${item.totalCount} Ready)` : '⚪ Optional — Not Enabled');

  const rec = modal.receipt;
  if (rec && Array.isArray(rec.items)) {
    const changedItems = rec.items.filter(it => it.changed);
    const checkedItems = changedItems.filter(it => it.checked !== false);
    const allChecked = changedItems.length > 0 && checkedItems.length === changedItems.length;
    const rollbackBtnTxt = changedItems.length === 0
      ? '↩️ No Changes to Roll Back'
      : (allChecked
          ? `↩️ Rollback All Changes (${changedItems.length})`
          : `↩️ Rollback Selected (${checkedItems.length})`);

    return `
      <div id="quick-setup-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1680;">
        <div class="cockpit-modal card-popup-modal" role="dialog" aria-modal="true" style="max-width: 780px; width: calc(100vw - 28px);">
          <div class="card-popup-header">
            <div>
              <div class="u-flex-center-wrap">
                <span style="font-size: 22px;">${item.icon}</span>
                <span style="font-size: 17px; font-weight: 800; color: var(--text-main);">${escapeHtml(item.title)} — Change Summary</span>
                <span class="badge-pass" style="font-size: 11px;">✅ Applied (${changedItems.length} Updated)</span>
              </div>
              <div class="u-card-sub-mt3">
                Review every setting evaluated by this Flight Wizard below. Uncheck any setting you want to keep, or click <strong>Rollback</strong> to revert selected changes.
              </div>
            </div>
            <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeQuickSetupModal()" ${modal.busy ? 'disabled' : ''} title="Keep changes and close (Esc)">✕</button>
          </div>

          <div class="card-popup-body" style="padding: 18px 22px;">
            <div style="padding: 11px 14px; background: rgba(16, 185, 129, 0.10); border-left: 3px solid var(--status-emerald); border-radius: var(--radius-sm); font-size: 12px; color: var(--text-main); line-height: 1.5; margin-bottom: 14px;">
              <strong style="color: var(--status-emerald);">✓ Flight Wizard Completed:</strong> ${changedItems.length > 0
                ? `${changedItems.length} setting${changedItems.length === 1 ? ' was' : 's were'} updated (${rec.items.length - changedItems.length} already matched recommended values). Select any checkbox below to roll back individual changes.`
                : `All ${rec.items.length} coordinated settings already matched the target values (no router changes were needed).`}
            </div>

            <div class="card" style="margin-bottom: 0; padding: 0; overflow: hidden; border: 1px solid var(--border-subtle);">
              ${changedItems.length > 0 ? `
                <div style="display: flex; justify-content: space-between; align-items: center; padding: 9px 14px; background: var(--bg-surface-recessed); border-bottom: 1px solid var(--border-subtle); font-size: 11.5px;">
                  <label style="display: inline-flex; align-items: center; gap: 8px; cursor: pointer; font-weight: 700; color: var(--text-main); user-select: none;">
                    <input type="checkbox" ${allChecked ? 'checked' : ''} onchange="window.toggleWizardRollbackAll(this.checked)" style="width: 15px; height: 15px; accent-color: var(--accent-cyan); cursor: pointer;">
                    <span>Select / Deselect All Changed Settings (${checkedItems.length}/${changedItems.length} selected for rollback)</span>
                  </label>
                  <span style="color: var(--text-dim); font-size: 11px;">Previous Value → New Value</span>
                </div>
              ` : ''}
              <div>
                ${rec.items.map((it, idx) => `
                  <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; padding: 11px 14px; border-bottom: ${idx < rec.items.length - 1 ? '1px solid var(--border-subtle)' : 'none'}; flex-wrap: wrap; background: ${it.changed ? 'transparent' : 'rgba(255,255,255,0.015)'};">
                    <label style="display: flex; align-items: center; gap: 10px; min-width: 220px; flex: 1 1 240px; cursor: ${it.changed ? 'pointer' : 'default'}; user-select: none;">
                      ${it.changed ? `
                        <input type="checkbox" ${it.checked !== false ? 'checked' : ''} onchange="window.toggleWizardRollbackRow(${idx}, this.checked)" style="width: 15px; height: 15px; accent-color: var(--accent-cyan); cursor: pointer; flex-shrink: 0;">
                      ` : `
                        <span style="width: 15px; display: inline-flex; justify-content: center; color: var(--status-emerald); font-weight: 800; flex-shrink: 0;">✓</span>
                      `}
                      <div>
                        <div style="font-size: 12.5px; font-weight: 700; color: var(--text-main);">${escapeHtml(it.label)}</div>
                        <div class="u-text-xs-dim">${it.changed ? 'Updated by wizard (check to roll back)' : 'Already set to target value'}</div>
                      </div>
                    </label>
                    <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap; justify-content: flex-end; font-family: var(--font-mono); font-size: 11.5px;">
                      ${it.changed ? `
                        <span style="color: var(--text-dim); text-decoration: line-through; background: rgba(239, 68, 68, 0.10); padding: 2px 7px; border-radius: 4px; border: 1px solid rgba(239, 68, 68, 0.25);">${escapeHtml(String(it.oldVal))}</span>
                        <span style="color: var(--text-dim);">→</span>
                        <strong style="color: var(--status-emerald); background: rgba(16, 185, 129, 0.12); padding: 2px 7px; border-radius: 4px; border: 1px solid rgba(16, 185, 129, 0.35);">${escapeHtml(String(it.newVal))}</strong>
                      ` : `
                        <span style="color: var(--text-muted); background: var(--bg-surface-recessed); padding: 2px 8px; border-radius: 4px; border: 1px solid var(--border-subtle);">${escapeHtml(String(it.newVal))} (Unchanged)</span>
                      `}
                    </div>
                  </div>
                `).join('')}
              </div>
            </div>
          </div>

          <div class="card-popup-footer" style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div class="u-text-115-dim">
              💡 The wizard card under the HUD and live telemetry have already been updated.
            </div>
            <div style="display: flex; gap: 10px; align-items: center; flex-wrap: wrap;">
              <button type="button" class="hud-toggle-btn" onclick="window.executeWizardRollback()" ${modal.busy || checkedItems.length === 0 ? 'disabled' : ''} style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); background: rgba(245, 158, 11, 0.10); font-weight: 800; padding: 9px 18px;">
                ${modal.busy ? '⏳ Rolling Back...' : escapeHtml(rollbackBtnTxt)}
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.closeQuickSetupModal()" ${modal.busy ? 'disabled' : ''} style="background: var(--status-emerald); color: #040914; font-weight: 800; padding: 9px 22px;">
                ✓ Done (Keep Changes)
              </button>
            </div>
          </div>
        </div>
      </div>
    `;
  }

  return `
    <div id="quick-setup-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1680;">
      <div class="cockpit-modal card-popup-modal" role="dialog" aria-modal="true" style="max-width: 780px; width: calc(100vw - 28px);">
        <div class="card-popup-header">
          <div>
            <div class="u-flex-center-wrap">
              <span style="font-size: 22px;">${item.icon}</span>
              <span style="font-size: 17px; font-weight: 800; color: var(--text-main);">${escapeHtml(item.title)}</span>
              <span class="${badgeCls}" style="font-size: 11px;">${escapeHtml(badgeTxt)}</span>
              <button type="button" class="card-help-btn" onclick="window.showHelpModal('${escapeJsAttr(item.helpTopic || 'quick-start')}')" title="Open Help for ${escapeHtml(item.title)}">ℹ️ Help</button>
              ${renderRelatedMenuBtn(item.id)}
            </div>
            <div class="u-card-sub-mt3">
              ${escapeHtml(item.summary)}
            </div>
          </div>
          <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeQuickSetupModal()" ${modal.busy ? 'disabled' : ''} title="Cancel and close without making changes (Esc)">✕</button>
        </div>

        <div class="card-popup-body" style="padding: 18px 22px;">
          ${modal.loading ? `
            <div class="card" style="padding: 28px; text-align: center; color: var(--accent-cyan); margin-bottom: 0;">
              ⏳ Loading ${escapeHtml(item.title)} live settings &amp; dependency status...
            </div>
          ` : `
          <!-- Why These Settings Are Grouped Together -->
          <div style="padding: 11px 14px; background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); border-radius: var(--radius-sm); font-size: 12px; color: var(--text-main); line-height: 1.5; margin-bottom: 16px;">
            <strong class="u-text-cyan">💡 Why This Flight Wizard Exists:</strong> ${escapeHtml(item.whyTogether)}
          </div>

          <!-- Coordinated Dependency Checklist -->
          <div style="display: flex; flex-wrap: wrap; gap: 8px; margin-bottom: 16px;">
            ${item.deps.map(d => `
              <span style="display: inline-flex; align-items: center; gap: 5px; font-size: 11.5px; padding: 4px 10px; border-radius: 999px; background: ${d.ready ? 'rgba(16, 185, 129, 0.12)' : 'var(--bg-surface-recessed)'}; border: 1px solid ${d.ready ? 'rgba(16, 185, 129, 0.4)' : 'var(--border-subtle)'}; color: ${d.ready ? 'var(--status-emerald)' : 'var(--text-main)'};">
                <strong>${d.ready ? '✓' : '○'}</strong> ${escapeHtml(d.label)}
              </span>
            `).join('')}
          </div>

          <!-- Editable Settings Pre-Filled with Recommended Defaults -->
          <div class="card" style="margin-bottom: 0; padding: 16px 18px;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; flex-wrap: wrap; gap: 8px;">
              <strong style="font-size: 13px; color: var(--text-main);">⚙️ Pre-Filled Recommended Values (Review or Customize Any Field Before Applying)</strong>
              <button type="button" class="hud-toggle-btn" onclick="window.resetQuickSetupDefaults('${escapeJsAttr(item.id)}')" ${modal.busy ? 'disabled' : ''} style="font-size: 11px; padding: 4px 10px; color: var(--text-dim);">
                ↺ Reset Fields
              </button>
            </div>
            <div class="field-state-legend">
              <span style="font-weight: 700; color: var(--text-main);">Input Border Key:</span>
              <span class="input-border-key-item"><span class="input-border-swatch swatch-recommended"></span> Active on Router</span>
              <span class="input-border-key-item"><span class="input-border-swatch swatch-custom"></span> Recommended Change</span>
              <span class="input-border-key-item"><span class="input-border-swatch swatch-unsaved"></span> Unsaved</span>
            </div>
            ${renderQuickSetupFormFields(item)}
          </div>
          `}

          <div id="qs-step-status-box" style="display: ${modal.stepStatus ? 'block' : 'none'}; margin-top: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.12); border: 1px solid var(--accent-cyan); color: var(--accent-cyan); font-size: 12.5px; font-weight: 700; text-align: center;">
            ${modal.stepStatus ? `⏳ ${escapeHtml(modal.stepStatus)}` : ''}
          </div>
        </div>

        <div class="card-popup-footer" style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div class="u-text-115-dim">
            🔒 Clicking <strong>Cancel / Close</strong> exits immediately without changing any router settings.
          </div>
          <div style="display: flex; gap: 10px; align-items: center; flex-wrap: wrap;">
            <button type="button" class="hud-toggle-btn" onclick="window.closeQuickSetupModal()" ${modal.busy ? 'disabled' : ''} style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 800; padding: 9px 18px;">
              ✕ Cancel / Close
            </button>
            <button type="button" id="btn-quick-setup-apply" class="hud-toggle-btn" onclick="window.applyQuickSetupCard('${escapeJsAttr(item.id)}')" ${modal.busy ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 24px; box-shadow: 0 4px 16px var(--accent-cyan-glow);">
              ${modal.busy ? '⏳ Applying Wizard Settings...' : '🚀 Apply Wizard'}
            </button>
          </div>
        </div>
      </div>
    </div>
  `;
}
window.renderQuickSetupModalHtml = renderQuickSetupModalHtml;

export function toggleWizardRollbackAll(checked) {
  const rec = state.quickSetupModal?.receipt;
  if (!rec || !Array.isArray(rec.items)) return;
  rec.items.forEach(it => {
    if (it.changed) it.checked = Boolean(checked);
  });
  renderContentArea();
}
window.toggleWizardRollbackAll = toggleWizardRollbackAll;

export function toggleWizardRollbackRow(idx, checked) {
  const rec = state.quickSetupModal?.receipt;
  if (!rec || !Array.isArray(rec.items) || !rec.items[idx]) return;
  rec.items[idx].checked = Boolean(checked);
  renderContentArea();
}
window.toggleWizardRollbackRow = toggleWizardRollbackRow;

export async function executeWizardRollback() {
  const modal = state.quickSetupModal;
  const rec = modal?.receipt;
  if (!modal || modal.busy || !rec || !Array.isArray(rec.items)) return;
  const toRevert = rec.items.filter(it => it.changed && it.checked !== false && typeof it.rollbackFn === 'function');
  if (!toRevert.length) return;

  const ok = await showCockpitConfirm(
    `Roll back ${toRevert.length} selected setting${toRevert.length === 1 ? '' : 's'} from "${rec.title}" back to their previous router values?`,
    { title: '↩️ Confirm Wizard Rollback', confirmText: 'Roll Back Selected', danger: true }
  );
  if (!ok) return;

  modal.busy = true;
  renderContentArea();
  showFlightProgressModal(
    `Rolling Back ${toRevert.length} Change${toRevert.length === 1 ? '' : 's'}...`,
    'Restoring previous router settings — please wait...',
    50
  );

  let revertedCount = 0;
  try {
    for (const it of toRevert) {
      try {
        await it.rollbackFn();
        it.changed = false;
        it.checked = false;
        it.newVal = it.oldVal;
        revertedCount++;
      } catch (e) {
        console.warn('Rollback item warning:', e);
      }
    }
    await ensureQuickSetupDataLoaded();
    try { await refreshTelemetry?.({ force: true }); } catch (e) {}
    hideFlightProgressModal(true);
    modal.busy = false;
    const remainingChanged = rec.items.some(it => it.changed);
    if (!remainingChanged) {
      state.lastWizardRollback = null;
      closeQuickSetupModal();
    } else {
      renderContentArea();
    }
    showToast(`↩️ Rolled back ${revertedCount} setting${revertedCount === 1 ? '' : 's'} to previous values!`, 'info');
  } catch (e) {
    hideFlightProgressModal(true);
    modal.busy = false;
    renderContentArea();
    showToast('Rollback error: ' + (e?.message || e), 'error');
  }
}
window.executeWizardRollback = executeWizardRollback;

async function finalizeWizardReceipt(qsId, cardTitle, items, toastMsg, afterFn = null) {
  const modal = state.quickSetupModal;
  await ensureQuickSetupDataLoaded();
  try { await refreshTelemetry?.({ force: true }); } catch (e) {}
  hideFlightProgressModal(true);
  const receipt = {
    qsId,
    title: cardTitle,
    timestamp: Date.now(),
    items: items.map(it => ({
      ...it,
      changed: String(it.oldVal) !== String(it.newVal),
      checked: String(it.oldVal) !== String(it.newVal)
    }))
  };
  state.lastWizardRollback = receipt;
  if (modal) {
    modal.busy = false;
    modal.stepStatus = '';
    modal.receipt = receipt;
  }
  renderContentArea();
  showToast(toastMsg, 'success');
  if (typeof afterFn === 'function') afterFn();
}

function getQuickSetupPresetDomains(packId) {
  const tree = typeof getBypassTreeData === 'function' ? getBypassTreeData() : DEFAULT_BYPASS_TREE;
  const fallbacks = {
    streaming: ['netflix.com', 'nflxvideo.net', 'nflxso.net', 'disneyplus.com', 'bamgrid.com', 'primevideo.com', 'aiv-cdn.net', 'hulu.com', 'max.com'],
    banking: ['chase.com', 'bankofamerica.com', 'wellsfargo.com', 'citi.com', 'capitalone.com', 'paypal.com', 'venmo.com'],
    zoom: ['zoom.us', 'teams.microsoft.com', 'webex.com']
  };
  if (Array.isArray(tree) && tree.length > 0) {
    if (packId === 'streaming' || packId === 'banking') {
      const grp = tree.find(g => g && g.id === packId);
      if (grp && Array.isArray(grp.apps)) {
        const collected = [];
        for (const app of grp.apps) {
          for (const d of (app?.domains || [])) {
            const clean = String(d || '').toLowerCase().trim();
            if (clean && !collected.includes(clean)) collected.push(clean);
          }
        }
        if (collected.length > 0) return collected;
      }
    } else if (packId === 'zoom') {
      const collected = [];
      for (const grp of tree) {
        if (!grp) continue;
        const isVideoGrp = ['video', 'video_calls', 'conferencing', 'meetings', 'calls'].includes(String(grp.id || '').toLowerCase());
        for (const app of (grp.apps || [])) {
          const aid = String(app?.id || '').toLowerCase();
          if (isVideoGrp || ['zoom', 'teams', 'webex'].includes(aid)) {
            for (const d of (app?.domains || [])) {
              const clean = String(d || '').toLowerCase().trim();
              if (clean && !collected.includes(clean)) collected.push(clean);
            }
          }
        }
      }
      if (collected.length > 0) return collected;
    }
  }
  return fallbacks[packId] || [];
}

function validateWizardField(elId, type, opts = {}, defaultIfMissing = '') {
  const el = document.getElementById(elId);
  const raw = el ? el.value : defaultIfMissing;
  const res = validateFieldValue(type, raw, { required: true, ...opts });
  if (!res.ok) {
    markInputInvalid(el || elId, res.error);
    return null;
  }
  return res.clean;
}

export async function applyQuickSetupCard(qsId) {
  const modal = state.quickSetupModal;
  if (!modal || modal.busy) return;
  const catalog = getQuickSetupCatalog();
  const item = catalog.find(c => c.id === qsId);
  const cardTitle = item ? item.title : 'Flight Wizard';
  modal.busy = true;
  const abortWizardWithRpcError = (res, fallbackMsg) => {
    hideFlightProgressModal(true);
    modal.busy = false;
    modal.stepStatus = '';
    renderContentArea();
    if (res?.status !== 'busy') {
      showToast('⚠️ ' + (res?.message || fallbackMsg), 'error');
    } else {
      showToast(res?.message || 'Router is currently busy — please wait a moment and try again.', 'warning');
    }
  };
  const setStep = (msg) => {
    modal.stepStatus = msg;
    showFlightProgressModal(`Configuring ${cardTitle}...`, msg, 0);
    const box = document.getElementById('qs-step-status-box');
    if (box) {
      box.style.display = 'block';
      box.textContent = `⏳ ${msg}`;
    }
  };

  try {
    if (qsId === 'qs-dial-home') {
      const prevSrvActive = Boolean(state.server?.active);
      const prevSrvRouting = String(state.server?.routing || 'lan_only');
      const prevSrvPort = String(state.server?.port || '51821');
      const prevClientDns = String(state.server?.client_dns || getDynamicServerDefaultDns());
      const prevKeepalive = String(state.server?.keepalive ?? (COCKPIT_DEFAULTS.KEEPALIVE ?? 25));
      const prevCustomEndpoint = String(state.server?.custom_endpoint || '');
      const autoDetectedEp = String(state.server?.endpoint || '').trim();
      const prevIsoOn = Boolean(state.server?.isolate_lan || state.status?.server_isolate_lan);
      const prevIso443 = Boolean(prevIsoOn && String(prevSrvPort) === '443');
      const prevRg = { ...(state.server?.remote_guard || {}) };
      const prevGuardEn = (prevRg.enabled || state.notifications?.config?.remote_guard_enabled || state.status?.remote_guard_enabled) ? '1' : '0';
      const prevFbPort = String(prevRg.fallback_port ?? 443);
      const prevUpnp = (prevRg.upnp !== false && prevRg.upnp !== '0' && prevRg.upnp !== 0) ? '1' : '0';
      const prevMeshMode = String(prevRg.mesh_mode || prevRg.mesh_failover || 'auto');

      const rawRouting = document.getElementById('qs-dh-routing')?.value || 'lan_only';
      const isGuestIso = rawRouting === 'guest_isolated';
      const routing = isGuestIso ? 'full' : (rawRouting === 'split' ? 'lan_only' : rawRouting);
      let port = '443';
      if (!isGuestIso) {
        port = validateWizardField('qs-dh-port', 'port', { min: 1, max: 65535, label: 'Inbound UDP Listen Port' }, '51821');
        if (port === null) { modal.busy = false; modal.stepStatus = ''; return; }
      }
      const rawEndpoint = String(document.getElementById('qs-dh-endpoint')?.value || '').trim();
      const effectiveCustomEndpoint = (!prevCustomEndpoint && rawEndpoint && rawEndpoint === autoDetectedEp) ? '' : rawEndpoint;
      const guardEn = document.getElementById('qs-dh-guard')?.value || '1';
      const clientEl = document.getElementById('qs-dh-client');
      const rawClientName = String(clientEl?.value || '').trim();
      let clientName = '';
      if (rawClientName) {
        const vPeer = validateFieldValue('peer_name', rawClientName, { required: true, label: 'Travel Device Profile Name' });
        if (!vPeer.ok) {
          markInputInvalid(clientEl || 'qs-dh-client', vPeer.error);
          modal.busy = false;
          modal.stepStatus = '';
          return;
        }
        clientName = vPeer.clean || vPeer.value || rawClientName;
      }
      const expireDays = String(document.getElementById('qs-dh-expiry')?.value || '0').trim() || '0';

      setStep('Step 1/4: Configuring Inbound Server (WireGuard®) routing & UDP port...');
      const cfgRes = await ubus.call('wgopilot', 'configureServer', {
        routing,
        client_dns: prevClientDns,
        keepalive: prevKeepalive,
        custom_endpoint: effectiveCustomEndpoint,
        port
      });
      if (cfgRes?.status === 'error' || cfgRes?.status === 'busy') {
        abortWizardWithRpcError(cfgRes, 'Failed to configure Inbound Server routing & port.');
        return;
      }

      if (isGuestIso || prevIsoOn) {
        const isoRes = await ubus.call('wgopilot', 'setGuestLanIsolation', {
          enabled: isGuestIso ? '1' : '0',
          use_port_443: isGuestIso ? '1' : '0'
        });
        if (isoRes?.status === 'error' || isoRes?.status === 'busy') {
          abortWizardWithRpcError(isoRes, 'Failed to update Guest LAN Isolation policy.');
          return;
        }
      }

      setStep('Step 2/4: Enabling Remote Lockout & 5-Minute Upstream WAN IP Guard...');
      const rgRes = await ubus.call('wgopilot', 'saveRemoteGuard', {
        enabled: guardEn,
        fallback_port: prevFbPort,
        upnp: prevUpnp,
        mesh_mode: prevMeshMode,
        mesh_failover: prevMeshMode,
        primary_port: port
      });
      if (rgRes?.status === 'error' || rgRes?.status === 'busy') {
        abortWizardWithRpcError(rgRes, 'Failed to save Remote Guard settings.');
        return;
      }

      if (!state.server?.active) {
        setStep('Step 3/4: Starting Inbound Server (WireGuard® / wgserver)...');
        const togRes = await ubus.call('wgopilot', 'toggleServer');
        if (togRes?.status === 'error' || togRes?.status === 'busy') {
          abortWizardWithRpcError(togRes, 'Failed to start Inbound Server daemon (wgserver).');
          return;
        }
        for (let i = 0; i < 10; i++) {
          await new Promise(r => setTimeout(r, 400));
          const pollSrv = await ubus.call('wgopilot', 'getServerStatus').catch(() => null);
          if (pollSrv && pollSrv.active) {
            state.server = pollSrv;
            break;
          }
        }
      }

      let createdPeer = '';
      let createdNewPeer = false;
      if (clientName.length >= 1) {
        const exists = (state.server?.clients || []).some(c => String(c.name).toLowerCase() === clientName.toLowerCase());
        if (!exists) {
          setStep(`Step 4/4: Creating travel profile "${clientName}" & generating QR code...`);
          const addRes = await ubus.call('wgopilot', 'addServerClient', { name: clientName, remote_subnet: '', expire_days: expireDays });
          if (addRes?.status === 'error' || addRes?.status === 'busy' || !addRes || addRes.status !== 'ok') {
            abortWizardWithRpcError(addRes, `Failed to create travel profile "${clientName}".`);
            return;
          }
          createdPeer = clientName;
          createdNewPeer = true;
        } else {
          createdPeer = clientName;
        }
      }

      const receiptItems = [
        {
          label: 'Inbound Server Routing & UDP Port',
          oldVal: `${prevIsoOn ? 'guest_isolated' : prevSrvRouting} (UDP :${prevSrvPort})`,
          newVal: `${isGuestIso ? 'guest_isolated' : routing} (UDP :${port})`,
          rollbackFn: async () => {
            await ubus.call('wgopilot', 'configureServer', {
              routing: prevSrvRouting,
              client_dns: prevClientDns,
              keepalive: prevKeepalive,
              custom_endpoint: prevCustomEndpoint,
              port: prevSrvPort
            });
            if (isGuestIso || prevIsoOn) {
              await ubus.call('wgopilot', 'setGuestLanIsolation', {
                enabled: prevIsoOn ? '1' : '0',
                use_port_443: prevIso443 ? '1' : '0'
              }).catch(() => null);
            }
          }
        },
        {
          label: 'Guest LAN Isolation (Internet-Only)',
          oldVal: prevIsoOn ? 'Isolated (ON)' : 'Home LAN Access (OFF)',
          newVal: isGuestIso ? 'Isolated (ON)' : 'Home LAN Access (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setGuestLanIsolation', {
            enabled: prevIsoOn ? '1' : '0',
            use_port_443: prevIso443 ? '1' : '0'
          })
        },
        {
          label: 'Remote Lockout & 5-Min WAN IP Guard',
          oldVal: prevGuardEn === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: guardEn === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'saveRemoteGuard', {
            enabled: prevGuardEn,
            fallback_port: prevFbPort,
            upnp: prevUpnp,
            mesh_mode: prevMeshMode,
            mesh_failover: prevMeshMode,
            primary_port: prevSrvPort
          })
        },
        {
          label: 'Inbound Server Daemon (wgserver)',
          oldVal: prevSrvActive ? 'Running (ON)' : 'Stopped (OFF)',
          newVal: 'Running (ON)',
          rollbackFn: async () => {
            if (!prevSrvActive && state.server?.active) {
              await ubus.call('wgopilot', 'toggleServer');
            }
          }
        }
      ];
      if (clientName.length >= 2) {
        receiptItems.push({
          label: `Travel Peer Profile (${clientName})`,
          oldVal: createdNewPeer ? 'Not Present' : `Present (${clientName}.conf)`,
          newVal: `Present (${clientName}.conf)`,
          rollbackFn: async () => {
            if (createdNewPeer) {
              await ubus.call('wgopilot', 'removeServerClient', { name: clientName });
            }
          }
        });
      }

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Connect Back Home While Traveling (Inbound VPN Server + QR) configured & armed!', () => {
        if (createdPeer && typeof window.openClientModal === 'function') {
          window.openClientModal(createdPeer);
        }
      });
      return;
    }

    if (qsId === 'qs-self-healing') {
      const s = state.settings || {};
      const adv = s.advanced || {};
      const prov = String(s.provider || state.status?.provider || 'nordvpn').toLowerCase();
      const isCustomMode = ['custom', 'manual', 'static'].includes(prov);
      const prevGateMode = String(s.gate_select || state.status?.gate_select || 'pool');
      const prevRtt = String(state.maintenance?.autopilot?.max_rtt_ms ?? adv.max_rtt_ms ?? s.max_rtt_ms ?? (COCKPIT_DEFAULTS.MAX_RTT_MS ?? 450));
      const prevLoss = String(state.maintenance?.autopilot?.max_loss_pct ?? adv.max_loss_pct ?? s.max_loss_pct ?? (COCKPIT_DEFAULTS.MAX_LOSS_PCT ?? 40));
      const prevHs = String(adv.handshake_timeout ?? s.handshake_timeout ?? (COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180));
      const rawEpWd = adv.endpoint_watchdog ?? s.endpoint_watchdog;
      const prevEpWd = (rawEpWd === false || rawEpWd === 0 || rawEpWd === '0') ? '0' : '1';
      const prevCron = String(state.maintenance?.autopilot?.schedule || '*/5 * * * *');
      const prevApEn = Boolean(state.maintenance?.autopilot?.enabled ?? state.status?.autopilot_enabled);
      const prevStandbyHost = String(state.maintenance?.standby?.host || state.status?.standby_host || '');

      const cronVal = document.getElementById('qs-sh-cron')?.value || '*/2 * * * *';
      const rttVal = validateWizardField('qs-sh-rtt', 'int_range', { min: 100, max: 2000, label: 'Max Ping Latency Before Failover (ms)' }, '250');
      if (rttVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const lossVal = validateWizardField('qs-sh-loss', 'int_range', { min: 10, max: 90, label: 'Max Packet Loss Before Failover (%)' }, '15');
      if (lossVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const hsVal = validateWizardField('qs-sh-hs', 'int_range', { min: 60, max: 600, label: 'Dead-Peer Handshake Timeout (Seconds)' }, '180');
      if (hsVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const epWdVal = document.getElementById('qs-sh-epwd')?.value || '1';
      const standbyVal = document.getElementById('qs-sh-standby')?.value || '';
      const rawGateModeVal = document.getElementById('qs-sh-gatemode')?.value || (window.doesCurrentProviderSupportPools?.() ? 'pool' : 'server');
      const gateModeVal = rawGateModeVal === 'keep' ? prevGateMode : rawGateModeVal;
      const standbyPoolList = Array.isArray(state.maintenance?.standby?.standby_pool) ? state.maintenance.standby.standby_pool : [];
      const wasStandbyArmed = Boolean(
        standbyVal && (
          standbyPoolList.some(f => String(f) === standbyVal || String(f).endsWith('/' + standbyVal)) ||
          (Array.isArray(state.configs) && state.configs.some(c => (c.filename === standbyVal || c.relative_path === standbyVal) && c.is_standby))
        )
      );

      if (isCustomMode) {
        const cfgList = Array.isArray(state.configs) ? state.configs : [];
        if (cfgList.length < 2) {
          modal.busy = false;
          modal.stepStatus = '';
          renderContentArea();
          showToast('⚠️ Manual .conf mode requires at least 2 uploaded .conf files for automatic server failover. Click "+ Upload Backup .conf File" in this card first!', 'warning');
          return;
        }
        if (standbyVal) {
          setStep(`Step 1/4: Pinning backup profile "${standbyVal}" to Warm Standby...`);
          await ubus.call('wgopilot', 'toggleStandbyConfig', { filename: standbyVal, enabled: true }).catch(() => null);
          await ubus.call('wgopilot', 'pinStandby', { target: standbyVal, ip: '', pubkey: '', port: '' }).catch(() => null);
        }
      } else {
        setStep(rawGateModeVal !== 'keep'
          ? 'Step 1/4: Saving Gate Select Mode & refreshing Warm Standby...'
          : 'Step 1/4: Refreshing Warm Standby backup server...');
        if (rawGateModeVal !== 'keep') {
          await ubus.call('wgopilot', 'setGateSelect', { mode: gateModeVal });
        }
        await ubus.call('wgopilot', 'standbyRefresh').catch(() => null);
      }

      setStep('Step 2/4: Applying latency, packet-loss, and handshake recovery thresholds...');
      await ubus.call('wgopilot', 'setSetting', { key: 'MAX_RTT_MS', value: rttVal });
      await ubus.call('wgopilot', 'setSetting', { key: 'MAX_LOSS_PCT', value: lossVal });
      await ubus.call('wgopilot', 'setSetting', { key: 'HANDSHAKE_TIMEOUT', value: hsVal });
      await ubus.call('wgopilot', 'setSetting', { key: 'ENDPOINT_WATCHDOG', value: epWdVal });

      setStep('Step 3/4: Setting Autopilot cron interval...');
      await ubus.call('wgopilot', 'setCronSchedule', { job: 'autopilot.sh', schedule: cronVal });

      setStep('Step 4/4: Arming Autopilot self-healing daemon...');
      await ubus.call('wgopilot', 'setAutopilot', { enabled: true });

      const receiptItems = [
        isCustomMode
          ? {
              label: 'Pinned Warm Standby Profile',
              oldVal: prevStandbyHost || 'Auto',
              newVal: standbyVal || prevStandbyHost || 'Auto',
              rollbackFn: async () => {
                if (standbyVal && !wasStandbyArmed) {
                  await ubus.call('wgopilot', 'toggleStandbyConfig', { filename: standbyVal, enabled: false }).catch(() => null);
                }
                return prevStandbyHost
                  ? ubus.call('wgopilot', 'pinStandby', { target: prevStandbyHost, ip: '', pubkey: '', port: '' })
                  : ubus.call('wgopilot', 'unpinStandby', {});
              }
            }
          : {
              label: 'Gate Select Mode (GATE_SELECT)',
              oldVal: prevGateMode,
              newVal: gateModeVal,
              rollbackFn: () => ubus.call('wgopilot', 'setGateSelect', { mode: prevGateMode })
            },
        {
          label: 'Max Latency Threshold (MAX_RTT_MS)',
          oldVal: `${prevRtt} ms`,
          newVal: `${rttVal} ms`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'MAX_RTT_MS', value: prevRtt })
        },
        {
          label: 'Max Packet Loss Threshold (MAX_LOSS_PCT)',
          oldVal: `${prevLoss}%`,
          newVal: `${lossVal}%`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'MAX_LOSS_PCT', value: prevLoss })
        },
        {
          label: 'Handshake Timeout (HANDSHAKE_TIMEOUT)',
          oldVal: `${prevHs}s`,
          newVal: `${hsVal}s`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'HANDSHAKE_TIMEOUT', value: prevHs })
        },
        {
          label: 'Dynamic Endpoint DNS Watchdog',
          oldVal: prevEpWd === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: epWdVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'ENDPOINT_WATCHDOG', value: prevEpWd })
        },
        {
          label: 'Autopilot Cron Schedule',
          oldVal: prevCron,
          newVal: cronVal,
          rollbackFn: () => ubus.call('wgopilot', 'setCronSchedule', { job: 'autopilot.sh', schedule: prevCron })
        },
        {
          label: 'Autopilot Self-Healing Daemon',
          oldVal: prevApEn ? 'Armed (ON)' : 'Disarmed (OFF)',
          newVal: 'Armed (ON)',
          rollbackFn: () => ubus.call('wgopilot', 'setAutopilot', { enabled: prevApEn })
        }
      ];

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Auto-Fix Drops & Slow Servers (Autopilot + < 1s Standby) configured & active!');
      return;
    }

    if (qsId === 'qs-streaming-bypass') {
      const s = state.settings || {};
      const adv = s.advanced || {};
      const rawHijack = adv.dns_hijack ?? s.dns_hijack;
      const prevHijack = (rawHijack === true || rawHijack === 1 || rawHijack === '1') ? '1' : '0';
      const rawDot = adv.block_dot_doh ?? s.block_dot_doh;
      const prevDot = (rawDot === true || rawDot === 1 || rawDot === '1') ? '1' : '0';
      const prevIpv6 = String(s.ipv6_mode || 'block');
      const prevDomains = new Set((state.splitTunnel?.domains || []).map(d => String(d).toLowerCase()));
      const prevBypassedIps = new Set(
        (state.splitTunnel?.devices || [])
          .filter(d => d && (d.policy === 'wan' || d.bypassed))
          .map(d => String(d.ip || '').trim())
          .filter(Boolean)
      );

      const useStream = Boolean(document.getElementById('qs-sb-pack-streaming')?.checked);
      const useBank = Boolean(document.getElementById('qs-sb-pack-banking')?.checked);
      const useZoom = Boolean(document.getElementById('qs-sb-pack-zoom')?.checked);
      const hasDeviceListEl = Boolean(document.getElementById('qs-sb-devices-list'));
      const selectedDevices = Array.from(document.querySelectorAll('.qs-sb-dev-cb:checked'))
        .map(cb => ({ ip: String(cb.value || '').trim(), name: String(cb.getAttribute('data-name') || cb.value || '').trim() }))
        .filter(d => d.ip);
      const newlyBypassedDevs = selectedDevices.filter(d => !prevBypassedIps.has(d.ip));
      const removedBypassedDevs = hasDeviceListEl
        ? Array.from(document.querySelectorAll('.qs-sb-dev-cb:not(:checked)'))
            .map(cb => ({ ip: String(cb.value || '').trim(), name: String(cb.getAttribute('data-name') || cb.value || '').trim() }))
            .filter(d => d.ip && prevBypassedIps.has(d.ip))
        : [];
      const customDoms = String(document.getElementById('qs-sb-custom')?.value || '').trim();
      const customValidated = [];
      if (customDoms) {
        const rawToks = customDoms.split(/[\s,;]+/).map(d => d.trim()).filter(Boolean);
        for (const tok of rawToks) {
          const vd = validateFieldValue('domain', tok, { required: true, label: 'Custom Domain' });
          const vc = !vd.ok ? validateFieldValue('ipv4_or_cidr', tok, { required: true, label: 'Custom Domain / IP' }) : vd;
          if (!vd.ok && !vc.ok) {
            markInputInvalid(document.getElementById('qs-sb-custom'), vd.error || 'Enter valid domains or IPv4/CIDRs (e.g. zoom.us).');
            modal.busy = false;
            modal.stepStatus = '';
            return;
          }
          customValidated.push(vd.ok ? vd.value : vc.value);
        }
      }
      const hijackVal = document.getElementById('qs-sb-hijack')?.value || '1';
      const dotVal = document.getElementById('qs-sb-dot')?.value || '1';
      const ipv6Val = document.getElementById('qs-sb-ipv6')?.value || 'block';

      setStep('Step 1/4: Enabling Smart-TV Port 53 DNS Interception & DoH Shield...');
      await ubus.call('wgopilot', 'setSetting', { key: 'DNS_HIJACK', value: hijackVal });
      await ubus.call('wgopilot', 'setSetting', { key: 'BLOCK_DOT_DOH', value: dotVal });

      setStep('Step 2/4: Aligning IPv6 Side-Channel Leak Prevention...');
      await ubus.call('wgopilot', 'setSetting', { key: 'IPV6_MODE', value: ipv6Val });

      setStep('Step 3/4: Populating Streaming, Banking & LAN Device bypass rules...');
      const domainsToAdd = [];
      if (useStream) domainsToAdd.push(...getQuickSetupPresetDomains('streaming'));
      if (useBank) domainsToAdd.push(...getQuickSetupPresetDomains('banking'));
      if (useZoom) domainsToAdd.push(...getQuickSetupPresetDomains('zoom'));
      for (const cd of customValidated) domainsToAdd.push(cd);
      const uniqueDomainsToAdd = Array.from(new Set(domainsToAdd.map(d => String(d || '').toLowerCase().trim()).filter(Boolean)));
      const newlyAddedDoms = uniqueDomainsToAdd.filter(d => !prevDomains.has(d));

      for (let i = 0; i < uniqueDomainsToAdd.length; i += 25) {
        const chunk = uniqueDomainsToAdd.slice(i, i + 25);
        await ubus.call('wgopilot', 'addDomainBypass', { domain: chunk.join(',') }).catch(() => null);
      }
      for (const dev of newlyBypassedDevs) {
        await ubus.call('wgopilot', 'addDeviceBypass', { ip: dev.ip, name: dev.name }).catch(() => null);
      }
      for (const dev of removedBypassedDevs) {
        await ubus.call('wgopilot', 'removeDeviceBypass', { ip: dev.ip }).catch(() => null);
      }

      setStep('Step 4/4: Syncing nftables / dnsmasq bypass sets...');
      await ubus.call('wgopilot', 'resyncBypassRules').catch(() => null);

      const receiptItems = [
        {
          label: 'Smart-TV Hardcoded DNS Intercept (DNS_HIJACK)',
          oldVal: prevHijack === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: hijackVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'DNS_HIJACK', value: prevHijack })
        },
        {
          label: 'Browser DoH / DoT Bypass Shield (BLOCK_DOT_DOH)',
          oldVal: prevDot === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: dotVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'BLOCK_DOT_DOH', value: prevDot })
        },
        {
          label: 'IPv6 Dual-Stack Leak Policy (IPV6_MODE)',
          oldVal: prevIpv6,
          newVal: ipv6Val,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'IPV6_MODE', value: prevIpv6 })
        },
        {
          label: 'Streaming & Banking Domain Bypass Rules',
          oldVal: `${prevDomains.size} domain(s)`,
          newVal: `${prevDomains.size + newlyAddedDoms.length} domain(s)${newlyAddedDoms.length > 0 ? ` (+${newlyAddedDoms.length} added)` : ''}`,
          rollbackFn: async () => {
            for (let i = 0; i < newlyAddedDoms.length; i += 25) {
              const chunk = newlyAddedDoms.slice(i, i + 25);
              const rmRes = await ubus.call('wgopilot', 'removeDomainBypass', { domain: chunk.join(',') }).catch(() => null);
              const squashed = chunk.join('').toLowerCase().replace(/[^a-z0-9./_-]/g, '');
              if (chunk.length > 1 && rmRes && rmRes.status === 'ok' && !rmRes.removed_count && !Array.isArray(rmRes.removed_domains) && rmRes.removed === squashed) {
                for (const d of chunk) {
                  await ubus.call('wgopilot', 'removeDomainBypass', { domain: d }).catch(() => null);
                }
              }
            }
            await ubus.call('wgopilot', 'resyncBypassRules').catch(() => null);
          }
        }
      ];
      if (newlyBypassedDevs.length > 0 || removedBypassedDevs.length > 0 || prevBypassedIps.size > 0) {
        const finalBypassedCount = prevBypassedIps.size + newlyBypassedDevs.length - removedBypassedDevs.length;
        const deltaParts = [];
        if (newlyBypassedDevs.length > 0) deltaParts.push(`+${newlyBypassedDevs.map(d => d.name || d.ip).join(', ')}`);
        if (removedBypassedDevs.length > 0) deltaParts.push(`-${removedBypassedDevs.map(d => d.name || d.ip).join(', ')}`);
        receiptItems.push({
          label: 'Whole LAN Device Bypasses (Smart TV / Console)',
          oldVal: `${prevBypassedIps.size} device(s)`,
          newVal: `${Math.max(0, finalBypassedCount)} device(s)${deltaParts.length > 0 ? ` (${deltaParts.join(', ')})` : ''}`,
          rollbackFn: async () => {
            for (const dev of newlyBypassedDevs) {
              await ubus.call('wgopilot', 'removeDeviceBypass', { ip: dev.ip }).catch(() => null);
            }
            for (const dev of removedBypassedDevs) {
              await ubus.call('wgopilot', 'addDeviceBypass', { ip: dev.ip, name: dev.name }).catch(() => null);
            }
            await ubus.call('wgopilot', 'resyncBypassRules').catch(() => null);
          }
        });
      }

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Keep Streaming TVs & Banking Working (Split-Tunnel Bypass) configured!');
      return;
    }

    if (qsId === 'qs-family-shield') {
      const s = state.settings || {};
      const adv = s.advanced || {};
      const prevMode = String(s.dns_shield_mode || 'off');
      const rawHijack = adv.dns_hijack ?? s.dns_hijack;
      const prevHijack = (rawHijack === true || rawHijack === 1 || rawHijack === '1') ? '1' : '0';
      const rawDot = adv.block_dot_doh ?? s.block_dot_doh;
      const prevDot = (rawDot === true || rawDot === 1 || rawDot === '1') ? '1' : '0';
      const prevSched = String(s.flight_schedule_mode || 'off');

      const mode = document.getElementById('qs-fs-mode')?.value || 'family';
      const hijack = document.getElementById('qs-fs-hijack')?.value || '1';
      const dot = document.getElementById('qs-fs-dot')?.value || '1';
      const sched = document.getElementById('qs-fs-sched')?.value || 'off';

      setStep('Step 1/3: Activating RAM-only DNS Blocklist & SafeSearch Shield...');
      await ubus.call('wgopilot', 'setDnsShield', { mode, custom_url: '' });

      setStep('Step 2/3: Locking LAN Port 53 DNS & blocking browser DoH bypass...');
      await ubus.call('wgopilot', 'setSetting', { key: 'DNS_HIJACK', value: hijack });
      await ubus.call('wgopilot', 'setSetting', { key: 'BLOCK_DOT_DOH', value: dot });

      setStep('Step 3/3: Updating daily protection schedule...');
      await ubus.call('wgopilot', 'setFlightSchedule', { mode: sched, start_hour: '22', end_hour: '6' });

      const receiptItems = [
        {
          label: 'RAM-Only DNS Blocklist & SafeSearch Shield',
          oldVal: prevMode,
          newVal: mode,
          rollbackFn: () => ubus.call('wgopilot', 'setDnsShield', { mode: prevMode, custom_url: '' })
        },
        {
          label: 'LAN Port 53 DNS Lock (DNS_HIJACK)',
          oldVal: prevHijack === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: hijack === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'DNS_HIJACK', value: prevHijack })
        },
        {
          label: 'Browser DoH / DoT Bypass Shield (BLOCK_DOT_DOH)',
          oldVal: prevDot === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: dot === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'BLOCK_DOT_DOH', value: prevDot })
        },
        {
          label: 'Daily Protection Schedule',
          oldVal: prevSched,
          newVal: sched,
          rollbackFn: () => ubus.call('wgopilot', 'setFlightSchedule', { mode: prevSched, start_hour: '22', end_hour: '6' })
        }
      ];

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Block Ads, Trackers & Malware (DNS Threat Shield) enabled!');
      return;
    }

    if (qsId === 'qs-outage-alerts') {
      const prevNotif = { ...(state.notifications?.config || {}) };
      const prevRg = { ...(state.server?.remote_guard || {}) };
      const prevGuardEn = (prevRg.enabled || prevNotif.remote_guard_enabled || state.status?.remote_guard_enabled) ? '1' : '0';
      const prevFbPort = String(prevRg.fallback_port ?? 443);
      const prevUpnp = (prevRg.upnp !== false && prevRg.upnp !== '0' && prevRg.upnp !== 0) ? '1' : '0';
      const prevMeshMode = String(prevRg.mesh_mode || prevRg.mesh_failover || 'auto');
      const prevPrimaryPort = String(prevRg.primary_port || state.server?.port || 51821);

      const toFiniteNum = (v, def) => (v !== undefined && v !== null && String(v).trim() !== '' && Number.isFinite(Number(v))) ? Number(v) : def;
      const service = document.getElementById('qs-oa-service')?.value || 'ntfy';
      const target = String(document.getElementById('qs-oa-target')?.value || '').trim();
      const tgChat = String(document.getElementById('qs-oa-tgchat')?.value || '').trim();
      const throttleStr = validateWizardField('qs-oa-throttle', 'int_range', { min: 1, max: 240, label: 'Anti-Spam Alert Cooldown (Minutes)' }, '30');
      if (throttleStr === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const throttle = Number(throttleStr);
      const prevThrottle = toFiniteNum(prevNotif.throttle_minutes, 30);
      const prevWanDownThr = toFiniteNum(prevNotif.wan_down_threshold_min, 10);
      const wanIpAlert = document.getElementById('qs-oa-wanip')?.value || '1';
      const sendTest = Boolean(document.getElementById('qs-oa-sendtest')?.checked);

      if (service === 'ntfy' && !target) {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        markInputInvalid(document.getElementById('qs-oa-target'), 'Please enter or keep the pre-generated ntfy topic name.');
        return;
      }
      if (service === 'discord' && !target && !prevNotif.discord_webhook_set) {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        markInputInvalid(document.getElementById('qs-oa-target'), 'Please enter a Discord® Webhook URL.');
        return;
      }
      if (service === 'telegram' && !target && !prevNotif.telegram_bot_token_set) {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        markInputInvalid(document.getElementById('qs-oa-target'), 'Please enter a Telegram® Bot Token.');
        return;
      }
      if (service === 'telegram' && !tgChat && !prevNotif.telegram_chat_id) {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        markInputInvalid(document.getElementById('qs-oa-tgchat'), 'Please enter your Telegram® Chat ID.');
        return;
      }
      if (service === 'generic' && !target) {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        markInputInvalid(document.getElementById('qs-oa-target'), 'Please enter a Custom Webhook URL.');
        return;
      }

      const buildCleanNotifSnap = (baseObj) => {
        const snap = { ...baseObj };
        delete snap.discord_webhook;
        delete snap.telegram_bot_token;
        delete snap.smtp_pass;
        delete snap.peer_discord_webhook;
        delete snap.peer_telegram_bot_token;
        delete snap.discord_webhook_set;
        delete snap.telegram_bot_token_set;
        delete snap.peer_discord_webhook_set;
        delete snap.peer_telegram_bot_token_set;
        delete snap.smtp_engine_installed;
        delete snap.smtp_engine_bin;
        delete snap.smtp_pass_set;
        delete snap.remote_guard_enabled;
        if (snap.smtp_user && String(snap.smtp_user).includes('••••')) delete snap.smtp_user;
        if (snap.smtp_port != null) snap.smtp_port = String(snap.smtp_port);
        if (snap.notify_peer_connect !== undefined) {
          snap.notify_peer_connect = (snap.notify_peer_connect === true || snap.notify_peer_connect === '1' || snap.notify_peer_connect === 1) ? '1' : '0';
        }
        return snap;
      };
      const prevNotifClean = buildCleanNotifSnap(prevNotif);

      setStep('Step 1/3: Saving push notification channel & anti-spam cooldown...');
      const payload = {
        ...prevNotifClean,
        enabled: true,
        service,
        throttle_minutes: throttle,
        wan_down_threshold_min: prevWanDownThr
      };
      if (service === 'ntfy') payload.ntfy_topic = target;
      if (service === 'discord' && target) payload.discord_webhook = target;
      if (service === 'telegram') {
        if (target) payload.telegram_bot_token = target;
        if (tgChat) payload.telegram_chat_id = tgChat;
      }
      if (service === 'generic') payload.generic_url = target;

      const nfSaveRes = await ubus.call('wgopilot', 'saveNotifications', payload);
      if (!nfSaveRes || nfSaveRes.status === 'busy' || nfSaveRes.status === 'error') {
        abortWizardWithRpcError(nfSaveRes, 'Failed to save notification settings.');
        return;
      }
      if (nfSaveRes && nfSaveRes.status === 'ok') {
        state.notifications.mtime = Number(nfSaveRes.mtime || 0) || 0;
      }

      setStep('Step 2/3: Arming 5-minute Upstream Home WAN IP Change Watchdog...');
      const rgOaRes = await ubus.call('wgopilot', 'saveRemoteGuard', {
        enabled: wanIpAlert,
        fallback_port: prevFbPort,
        upnp: prevUpnp,
        mesh_mode: prevMeshMode,
        mesh_failover: prevMeshMode,
        primary_port: prevPrimaryPort
      });
      if (rgOaRes?.status === 'error' || rgOaRes?.status === 'busy') {
        abortWizardWithRpcError(rgOaRes, 'Failed to update Home WAN IP Change Watchdog.');
        return;
      }

      if (sendTest) {
        setStep('Step 3/3: Dispatching live test alert to your channel...');
        await ubus.call('wgopilot', 'testNotification').catch(() => null);
      }

      const appliedNotifSnap = {
        ...prevNotifClean,
        enabled: true,
        service,
        throttle_minutes: throttle,
        wan_down_threshold_min: prevWanDownThr
      };
      if (service === 'ntfy') appliedNotifSnap.ntfy_topic = target;
      if (service === 'generic') appliedNotifSnap.generic_url = target;
      if (service === 'telegram' && tgChat) appliedNotifSnap.telegram_chat_id = tgChat;

      const receiptItems = [
        {
          label: 'Push & Email Notification Channel',
          oldVal: prevNotif.enabled ? `Enabled (${prevNotif.service || 'ntfy'})` : 'Disabled (OFF)',
          newVal: `Enabled (${service})`,
          rollbackFn: async () => {
            appliedNotifSnap.enabled = Boolean(prevNotif.enabled);
            appliedNotifSnap.service = prevNotif.service || 'ntfy';
            appliedNotifSnap.ntfy_topic = prevNotif.ntfy_topic || '';
            appliedNotifSnap.generic_url = prevNotif.generic_url || '';
            if (prevNotif.telegram_chat_id !== undefined) appliedNotifSnap.telegram_chat_id = prevNotif.telegram_chat_id;
            return ubus.call('wgopilot', 'saveNotifications', { ...appliedNotifSnap });
          }
        },
        {
          label: 'Anti-Spam Alert Cooldown',
          oldVal: `${prevThrottle} min`,
          newVal: `${throttle} min`,
          rollbackFn: async () => {
            appliedNotifSnap.throttle_minutes = prevThrottle;
            return ubus.call('wgopilot', 'saveNotifications', { ...appliedNotifSnap });
          }
        },
        {
          label: '5-Minute Upstream WAN IP Change Watchdog',
          oldVal: prevGuardEn === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: wanIpAlert === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'saveRemoteGuard', {
            enabled: prevGuardEn,
            fallback_port: prevFbPort,
            upnp: prevUpnp,
            mesh_mode: prevMeshMode,
            mesh_failover: prevMeshMode,
            primary_port: prevPrimaryPort
          })
        }
      ];

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Get Alerts If Internet or VPN Drops (Opt-In Push & Email) configured!');
      return;
    }

    if (qsId === 'qs-restricted-wifi') {
      const s = state.settings || {};
      const adv = s.advanced || {};
      const prov = String(s.provider || state.status?.provider || 'nordvpn').toLowerCase();
      const provDefPort = getProviderDefaultPort(prov);
      const prevPort = String(adv.wg_endpoint_port ?? s.wg_endpoint_port ?? '');
      const prevMtu = String(s.mtu || COCKPIT_DEFAULTS.MTU);
      const rawMss = adv.mtu_fix ?? s.mtu_fix;
      const prevMss = (rawMss === false || rawMss === 0 || rawMss === '0') ? '0' : '1';
      const rawDoh = adv.doh_bootstrap ?? s.doh_bootstrap;
      const prevDoh = (rawDoh === true || rawDoh === 1 || rawDoh === '1') ? '1' : '0';
      const prevUplink = String(s.wan_interface || state.status?.wan_interface || 'auto');
      const prevMac = String(s.wan_mac_mode || state.status?.wan_mac_mode || 'restore');
      const prevAwg = String(s.awg_preset || 'off');

      const portVal = document.getElementById('qs-rw-port')?.value || '443';
      const mtuVal = validateWizardField('qs-rw-mtu', 'int_range', { min: 1280, max: 1420, label: 'Restricted-Wi-Fi Safe MTU' }, '1350');
      if (mtuVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const mssVal = document.getElementById('qs-rw-mss')?.value || '1';
      const dohVal = document.getElementById('qs-rw-doh')?.value || '1';
      const uplinkVal = String(document.getElementById('qs-rw-uplink')?.value || 'auto');
      const macVal = String(document.getElementById('qs-rw-mac')?.value || 'restore');
      const awgEl = document.getElementById('qs-rw-awg');
      const awgVal = awgEl ? awgEl.value : 'keep';

      setStep('Step 1/4: Setting outbound endpoint port override & safe MTU...');
      const portRes = await ubus.call('wgopilot', 'setSetting', { key: 'WG_ENDPOINT_PORT', value: portVal }).catch((e) => ({ status: 'error', message: e?.message || 'Port override failed' }));
      const portApplied = !(portRes && portRes.status === 'error');
      const portNote = !portApplied ? (portRes?.message || 'Rolled back to working port') : '';
      await ubus.call('wgopilot', 'setSetting', { key: 'MTU', value: mtuVal });

      setStep('Step 2/4: Enabling TCP MSS clamping & WAN preferences...');
      await ubus.call('wgopilot', 'setSetting', { key: 'MTU_FIX', value: mssVal });
      if (uplinkVal !== prevUplink) {
        await ubus.call('wgopilot', 'setWanUplink', { interface: uplinkVal }).catch(() => null);
      }
      if (macVal !== prevMac) {
        await ubus.call('wgopilot', 'setWanMacPrivacy', { mode: macVal }).catch(() => null);
      }

      setStep('Step 3/4: Activating Encrypted DNS-over-HTTPS (DoH) bootstrap...');
      await ubus.call('wgopilot', 'setSetting', { key: 'DOH_BOOTSTRAP', value: dohVal });

      if (state.status?.amnezia_installed && awgVal && awgVal !== 'keep') {
        setStep('Step 4/4: Applying AmneziaWG burst-timing jitter preset...');
        await ubus.call('wgopilot', 'applyAwgPreset', { preset: awgVal, custom_params: '' }).catch(() => null);
      }

      const receiptItems = [
        {
          label: 'Outbound WireGuard® UDP Port Override (WG_ENDPOINT_PORT)',
          oldVal: prevPort || `${provDefPort} (Default)`,
          newVal: portApplied ? (portVal || `${provDefPort} (Default)`) : `Kept ${prevPort || provDefPort} (Rollback: ${portNote})`,
          rollbackFn: portApplied ? (() => ubus.call('wgopilot', 'setSetting', { key: 'WG_ENDPOINT_PORT', value: prevPort })) : null
        },
        {
          label: 'Tunnel Payload MTU (MTU)',
          oldVal: `${prevMtu} B`,
          newVal: `${mtuVal} B`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'MTU', value: prevMtu })
        },
        {
          label: 'Frame TCP MSS Clamping (MTU_FIX)',
          oldVal: prevMss === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: mssVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'MTU_FIX', value: prevMss })
        },
        {
          label: 'Encrypted DoH Bootstrap (DOH_BOOTSTRAP)',
          oldVal: prevDoh === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: dohVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'DOH_BOOTSTRAP', value: prevDoh })
        },
        {
          label: 'Upstream WAN Uplink Interface',
          oldVal: prevUplink,
          newVal: uplinkVal,
          rollbackFn: () => ubus.call('wgopilot', 'setWanUplink', { interface: prevUplink })
        },
        {
          label: 'Hotel WAN MAC Privacy Mode',
          oldVal: prevMac,
          newVal: macVal,
          rollbackFn: () => ubus.call('wgopilot', 'setWanMacPrivacy', { mode: prevMac })
        }
      ];
      if (state.status?.amnezia_installed && awgVal && awgVal !== 'keep') {
        receiptItems.push({
          label: 'AmneziaWG Packet Jitter Preset (AWG_PRESET)',
          oldVal: prevAwg,
          newVal: awgVal,
          rollbackFn: () => ubus.call('wgopilot', 'applyAwgPreset', { preset: prevAwg, custom_params: '' })
        });
      }

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Connect Safely on Hotel & Public Wi-Fi configured!');
      return;
    }

    if (qsId === 'qs-console-nat') {
      const s = state.settings || {};
      const adv = s.advanced || {};
      const prevPfEn = Boolean(state.portForward?.enabled);
      const prevPfIp = String(state.portForward?.target_ip || '');
      const prevPfPort = String(state.portForward?.target_port || '');
      const rawSteer = adv.packet_steering ?? s.packet_steering;
      const prevSteering = (rawSteer === false || rawSteer === 0 || rawSteer === '0') ? '0' : '1';
      const prevWorkload = String(s.workload_profile || 'streaming');

      const ipVal = validateWizardField('qs-cn-ip', 'ipv4', { label: 'Target Console / PC LAN IPv4 Address' }, '');
      if (ipVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const portVal = validateWizardField('qs-cn-port', 'port', { min: 1, max: 65535, label: 'Target Local Port' }, '3074');
      if (portVal === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const steeringMode = document.getElementById('qs-cn-steering')?.value || 'gaming';

      setStep(`Step 1/3: Binding port-forward target to ${ipVal}:${portVal}...`);
      const tRes = await ubus.call('wgopilot', 'setPortForwardTarget', { target_ip: ipVal, target_port: portVal });
      if (tRes && tRes.status === 'error') {
        hideFlightProgressModal(true);
        modal.busy = false;
        modal.stepStatus = '';
        renderContentArea();
        showToast('⚠️ ' + tRes.message, 'error');
        return;
      }

      setStep('Step 2/3: Starting NAT-PMP / Port-Forward keep-alive daemon...');
      await ubus.call('wgopilot', 'setPortForward', { enabled: true });

      setStep('Step 3/3: Enabling Multi-Core CPU Packet Steering & Low-Latency Gaming profile...');
      await ubus.call('wgopilot', 'setSetting', { key: 'PACKET_STEERING', value: '1' });
      if (steeringMode === 'gaming') {
        await ubus.call('wgopilot', 'applyWorkloadProfile', { profile: 'gaming' }).catch(() => null);
      }

      const receiptItems = [
        {
          label: 'Port-Forward Target (LAN IP : Port)',
          oldVal: prevPfIp ? `${prevPfIp}:${prevPfPort || 'any'}` : 'Not Set',
          newVal: `${ipVal}:${portVal}`,
          rollbackFn: () => ubus.call('wgopilot', 'setPortForwardTarget', { target_ip: prevPfIp, target_port: prevPfPort })
        },
        {
          label: 'NAT-PMP / UPnP Port-Forward Daemon',
          oldVal: prevPfEn ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: 'Enabled (ON)',
          rollbackFn: () => ubus.call('wgopilot', 'setPortForward', { enabled: prevPfEn })
        },
        {
          label: 'Multi-Core CPU Packet Steering (PACKET_STEERING)',
          oldVal: prevSteering === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: 'Enabled (ON)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'PACKET_STEERING', value: prevSteering })
        }
      ];
      if (steeringMode === 'gaming') {
        receiptItems.push({
          label: 'Workload Buffer Optimizer Profile',
          oldVal: prevWorkload,
          newVal: 'gaming',
          rollbackFn: () => ubus.call('wgopilot', 'applyWorkloadProfile', { profile: prevWorkload })
        });
      }

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, `✓ Game Console Strict NAT Fix & Port Forwarding active for ${ipVal}:${portVal}!`);
      return;
    }

    if (qsId === 'qs-ovpn-fallback') {
      const ovInstalled = Boolean(state.status?.ovpn_installed || state.ovpn?.installed);
      const prevFb = (state.ovpn?.stealth_fallback || state.status?.ovpn_stealth_fallback || state.status?.ovpn_fallback) ? '1' : '0';
      const prevProf = String(state.ovpn?.active_profile || (state.ovpn?.profiles || []).find(p => p.active)?.filename || state.settings?.ovpn_profile || '');
      const prevHasCreds = Boolean(state.ovpn?.has_credentials);
      const fbVal = document.getElementById('qs-ov-fallback')?.value || '1';
      const profVal = String(document.getElementById('qs-ov-profile')?.value || '').trim();
      const userVal = String(document.getElementById('qs-ov-user')?.value || '').trim();
      const passVal = String(document.getElementById('qs-ov-pass')?.value || '').trim();
      const prov = String(state.settings?.provider || state.status?.provider || 'custom').toLowerCase();

      if ((userVal && !passVal) || (!userVal && passVal)) {
        const missingEl = document.getElementById(userVal ? 'qs-ov-pass' : 'qs-ov-user');
        markInputInvalid(missingEl, userVal ? 'Enter your OpenVPN® service password too (or leave both blank).' : 'Enter your OpenVPN® service username too (or leave both blank).');
        modal.busy = false;
        modal.stepStatus = '';
        return;
      }

      if (!ovInstalled) {
        setStep('Step 1/3: Installing openvpn-openssl engine on router...');
        const pkgRes = await ubus.call('wgopilot', 'manageOvpnPackage', { action: 'install' });
        if (pkgRes?.status === 'error' || pkgRes?.status === 'busy') {
          abortWizardWithRpcError(pkgRes, 'Failed to install OpenVPN® engine (openvpn-openssl).');
          return;
        }
      }

      if (userVal && passVal) {
        setStep('Step 2/3: Encrypting OpenVPN® service credentials in Hardware Vault...');
        const credRes = await ubus.call('wgopilot', 'saveOvpnCredentials', { provider: prov, username: userVal, password: passVal });
        if (credRes?.status === 'error' || credRes?.status === 'busy') {
          abortWizardWithRpcError(credRes, 'Failed to save OpenVPN® service credentials to Vault.');
          return;
        }
      }

      if (profVal) {
        await ubus.call('wgopilot', 'setSetting', { key: 'OVPN_PROFILE', value: profVal }).catch(() => null);
      }

      setStep('Step 3/3: Arming automatic TCP :443 Stealth Fallback...');
      const protoRes = await ubus.call('wgopilot', 'setTunnelProtocol', { protocol: '', stealth_fallback: fbVal, profile: profVal || undefined });
      if (protoRes?.status === 'error' || protoRes?.status === 'busy') {
        abortWizardWithRpcError(protoRes, 'Failed to arm OpenVPN® TCP :443 Stealth Fallback.');
        return;
      }

      const receiptItems = [
        {
          label: 'Automatic OpenVPN® TCP :443 Stealth Fallback',
          oldVal: prevFb === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: fbVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setTunnelProtocol', { protocol: '', stealth_fallback: prevFb, profile: prevProf || '' })
        }
      ];
      if (profVal) {
        receiptItems.push({
          label: 'Preferred OpenVPN® (.ovpn) Profile',
          oldVal: prevProf || 'Auto',
          newVal: profVal,
          rollbackFn: () => ubus.call('wgopilot', 'setTunnelProtocol', { protocol: '', stealth_fallback: prevFb, profile: prevProf || '' }).catch(() => null)
        });
      }
      if (userVal && passVal) {
        receiptItems.push({
          label: 'OpenVPN® Service Credentials (Hardware Vault)',
          oldVal: prevHasCreds ? 'Stored in Vault' : 'Not Stored',
          newVal: 'Updated & Sealed in Vault',
          rollbackFn: null
        });
      }

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, '✓ Bypass Blocked Hotel & Office Wi-Fi (OpenVPN® Stealth TCP :443) configured!');
      return;
    }

    if (qsId === 'qs-datacap-saver') {
      const s = state.settings || {};
      const prevCap = String(s.data_cap_gb ?? '0');
      const prevDay = String(s.billing_reset_day ?? '1');
      const prevSaver = (s.metered_wan_saver === true || s.metered_wan_saver === 1 || s.metered_wan_saver === '1') ? '1' : '0';
      const prevWarn = String(s.data_cap_warn_pct ?? '80');

      const capGb = validateWizardField('qs-dc-cap', 'int_range', { min: 1, max: 50000, label: 'Monthly Data Cap Limit (GB)' }, '1000');
      if (capGb === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const resetDay = validateWizardField('qs-dc-day', 'int_range', { min: 1, max: 31, label: 'Monthly Billing Reset Day' }, '1');
      if (resetDay === null) { modal.busy = false; modal.stepStatus = ''; return; }
      const saverVal = document.getElementById('qs-dc-saver')?.value || '1';
      const warnPct = validateWizardField('qs-dc-warn', 'int_range', { min: 50, max: 100, label: 'Quota Warning Threshold (%)' }, '80');
      if (warnPct === null) { modal.busy = false; modal.stepStatus = ''; return; }

      setStep('Step 1/3: Saving monthly data cap & billing cycle reset day...');
      await ubus.call('wgopilot', 'setSetting', { key: 'DATA_CAP_GB', value: capGb });
      await ubus.call('wgopilot', 'setSetting', { key: 'BILLING_RESET_DAY', value: resetDay });

      setStep('Step 2/3: Enabling Metered WAN Low-Data health probes...');
      await ubus.call('wgopilot', 'setSetting', { key: 'METERED_WAN_SAVER', value: saverVal });

      setStep('Step 3/3: Arming monthly quota warning threshold...');
      await ubus.call('wgopilot', 'setSetting', { key: 'DATA_CAP_WARN_PCT', value: warnPct });

      const receiptItems = [
        {
          label: 'Monthly Data Cap Limit (DATA_CAP_GB)',
          oldVal: `${prevCap} GB`,
          newVal: `${capGb} GB`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'DATA_CAP_GB', value: prevCap })
        },
        {
          label: 'Monthly Billing Reset Day (BILLING_RESET_DAY)',
          oldVal: `Day ${prevDay}`,
          newVal: `Day ${resetDay}`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'BILLING_RESET_DAY', value: prevDay })
        },
        {
          label: 'Metered WAN Low-Data Probes (METERED_WAN_SAVER)',
          oldVal: prevSaver === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          newVal: saverVal === '1' ? 'Enabled (ON)' : 'Disabled (OFF)',
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'METERED_WAN_SAVER', value: prevSaver })
        },
        {
          label: 'Quota Warning Threshold (DATA_CAP_WARN_PCT)',
          oldVal: `${prevWarn}%`,
          newVal: `${warnPct}%`,
          rollbackFn: () => ubus.call('wgopilot', 'setSetting', { key: 'DATA_CAP_WARN_PCT', value: prevWarn })
        }
      ];

      await finalizeWizardReceipt(qsId, cardTitle, receiptItems, `✓ Monthly Data-Cap Guard configured (${capGb} GB limit, ${warnPct}% alert)!`);
      return;
    }
  } catch (e) {
    hideFlightProgressModal(true);
    modal.busy = false;
    modal.stepStatus = '';
    renderContentArea();
    showToast('Setup error: ' + (e?.message || e), 'error');
  }
}
window.applyQuickSetupCard = applyQuickSetupCard;



// ---------------------------------------------------------------------------
// FEAT-01: Printable / Shareable Client Setup Sheet with QR Code
// ---------------------------------------------------------------------------
export function printClientSetupSheet() {
  if (!state.clientModal) return;
  const cm = state.clientModal;
  const proto = String(cm.format || 'wg').toLowerCase();
  const isOvpn = (proto === 'ovpn_tcp' || proto === 'ovpn_udp' || proto.startsWith('ovpn'));
  const { targetFbPort, ovpnTcpPort, ovpnUdpPort } = getClientQrPorts(state.server);
  const protoLabels = {
    ovpn_tcp: `OpenVPN® TCP :${ovpnTcpPort} (Hotel / Captive Bypass)`,
    ovpn_udp: `OpenVPN® UDP :${ovpnUdpPort} (Fast Fallback)`,
    wg_443: `WireGuard® Stealth UDP :${targetFbPort}`,
    wg_split: 'WireGuard® Home-LAN Only (Split-Tunnel)',
    wg_split_443: `WireGuard® Home-LAN Split + Stealth UDP :${targetFbPort}`,
    awg: 'AmneziaWG (Anti-DPI Cloak)'
  };
  const protoDisplay = protoLabels[proto] || 'Standard WireGuard® (Full Tunnel)';
  const protoTitle = isOvpn ? `OpenVPN® Protocol (TCP :${ovpnTcpPort} / UDP :${ovpnUdpPort})` : 'WireGuard® Protocol';
  const clientName = cm.name || 'Client';
  const addrMatch = (cm.conf || '').match(/Address\s*=\s*([^\r\n]+)/i);
  const epMatch = (cm.conf || '').match(/Endpoint\s*=\s*([^\r\n]+)/i) || (cm.conf || '').match(/^remote\s+([^\r\n]+)/im);
  const clientIp = addrMatch ? addrMatch[1].trim() : 'Auto Assigned';
  const endpoint = epMatch ? epMatch[1].trim() : (state.server?.endpoint || 'Router Endpoint');
  const qrSvg = isOvpn ? '' : sanitizeQrSvg(cm.svg || cm.qr_svg || document.getElementById('client-qr-container')?.querySelector('svg')?.outerHTML || '');

  const win = window.open('', '_blank', 'width=680,height=820');
  if (!win) {
    showToast('Pop-up blocked. Please allow pop-ups to print the setup sheet.', 'warning');
    return;
  }
  win.opener = null;
  win.document.write(`<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>Inbound VPN Client Setup Sheet (${protoTitle}) — ${escapeHtml(clientName)}</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, sans-serif; color: #111; padding: 30px; margin: 0; }
    .header { border-bottom: 2px solid #00b4d8; padding-bottom: 12px; margin-bottom: 20px; }
    .header h1 { margin: 0 0 6px 0; font-size: 20px; color: #040914; }
    .header p { margin: 0; color: #555; font-size: 13px; }
    .details { background: #f4f6f8; border: 1px solid #d0d7de; border-radius: 6px; padding: 14px; margin-bottom: 20px; font-size: 13px; line-height: 1.6; }
    .qr-box { text-align: center; margin: 20px auto; max-width: 240px; }
    .steps { margin-top: 20px; font-size: 13px; line-height: 1.7; }
    .steps ol { padding-left: 20px; }
    .footer { margin-top: 30px; font-size: 11px; color: #777; border-top: 1px solid #eee; padding-top: 10px; }
    @media print {
      body { padding: 15px; }
      @page { margin: 1.5cm; }
    }
  </style>
</head>
<body>
  <div class="header">
    <h1>🛡️ WGOPilot™ Inbound VPN Client Setup Sheet (${protoTitle})</h1>
    <p>Secure peer configuration sheet for <strong>${escapeHtml(clientName)}</strong></p>
  </div>
  <div class="details">
    <div><strong>Client Profile Name:</strong> ${escapeHtml(clientName)}</div>
    <div><strong>Assigned Tunnel IP:</strong> <code>${escapeHtml(clientIp)}</code></div>
    <div><strong>Router Endpoint:</strong> <code>${escapeHtml(endpoint)}</code></div>
    <div><strong>Protocol / App:</strong> ${escapeHtml(protoDisplay)}</div>
  </div>
  ${qrSvg ? `<div class="qr-box">${qrSvg}</div>` : ''}
  <div class="steps">
    <h3>Quick 3-Step Setup Instructions:</h3>
    ${isOvpn ? `
    <ol>
      <li><strong>Install App:</strong> Download the official <em>OpenVPN® Connect</em> app from the iOS App Store, Google Play, or openvpn.net (Windows/macOS).</li>
      <li><strong>Import .ovpn Profile:</strong> Download the <code>${escapeHtml(clientName)}.ovpn</code> file from WGOPilot™, open <em>OpenVPN® Connect</em>, tap <em>"Upload File" / "Import Profile"</em>, and select the <code>.ovpn</code> file.</li>
      <li><strong>Activate Tunnel:</strong> Tap <strong>Connect</strong> to establish an encrypted tunnel for OpenVPN® (${proto === 'ovpn_tcp' ? `TCP :${ovpnTcpPort} Stealth` : `UDP :${ovpnUdpPort} Fast`}) back to your home router!</li>
    </ol>
    ` : `
    <ol>
      <li><strong>Install App:</strong> Download the official <em>WireGuard®</em> (or <em>AmneziaWG</em>) app from the iOS App Store, Google Play, or wireguard.com (Windows/macOS).</li>
      <li><strong>Scan QR Code or Import .conf:</strong> Open the app, tap <em>"+" (Add a Tunnel)</em>, and select <em>"Create from QR code"</em> to scan the code above, or import the exported <code>.conf</code> file.</li>
      <li><strong>Activate Tunnel:</strong> Give the tunnel a name (e.g. <em>"Home Router"</em>) and toggle it <strong>ON</strong>. Your device is now securely connected to your home network through the encrypted tunnel!</li>
    </ol>
    `}
  </div>
  <div class="footer">
    Keep this setup sheet safe as it contains your client cryptographic access configuration.<br>
    Generated locally by WGOPilot™ Web Cockpit. "WGOPilot™" is a trademark of Popeye-D-Sailor. "WireGuard®" is a registered trademark of Jason A. Donenfeld. WGOPilot™ is an independent software project and is not affiliated with or endorsed by Jason A. Donenfeld.
  </div>
</body>
</html>`);
  win.document.close();
  win.focus();
  setTimeout(() => {
    win.print();
  }, 250);
}
window.printClientSetupSheet = printClientSetupSheet;

export async function switchClientConfFormat(name, format = 'wg') {
  const mySeq = (state._clientModalSeq = (state._clientModalSeq || 0) + 1);
  const fmt = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'awg', 'ovpn_tcp', 'ovpn_udp'].includes(format) ? format : 'wg';
  showFlightProgressModal(
    `Loading Client Profile (${name})...`,
    fmt.startsWith('ovpn')
      ? 'Generating self-contained OpenVPN® (.ovpn) travel profile — please wait...'
      : (fmt === 'awg'
          ? 'Generating AmneziaWG anti-DPI QR code & tunnel configuration — please wait...'
          : (fmt === 'wg_443'
              ? 'Generating WireGuard® Stealth (UDP :443) QR code & tunnel configuration — please wait...'
              : (fmt === 'wg_split' || fmt === 'wg_split_443'
                  ? 'Generating Home-LAN Split WireGuard® QR code & tunnel configuration — please wait...'
                  : 'Generating QR code & tunnel configuration — please wait...'))),
    100
  );
  try {
    const res = await ubus.call('wgopilot', 'getClientConf', { name, format: fmt });
    if (mySeq !== state._clientModalSeq || !state.clientModal) return;
    if (res && res.status === 'ok') {
      state.clientModal = {
        name: res.name || name,
        format: res.format || fmt,
        conf: res.conf || res.config || '',
        config: res.config || res.conf || '',
        svg: res.svg || res.qr_svg || '',
        qr_svg: res.qr_svg || res.svg || ''
      };
      renderContentArea();
    } else if (res?.message) {
      showToast(res.message, 'error');
    }
  } catch (e) {
    if (mySeq === state._clientModalSeq && state.clientModal) {
      showToast('Failed to fetch client configuration: ' + e.message, 'error');
    }
  } finally {
    if (mySeq === state._clientModalSeq) {
      hideFlightProgressModal();
    }
  }
}
window.switchClientConfFormat = switchClientConfFormat;

export async function selectAllClientsQrPeer(name, format = null) {
  const qm = state.allClientsQrModal;
  if (!qm?.open || !name) return;
  const mySeq = (qm._seq = (qm._seq || 0) + 1);
  const allowedFmts = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'ovpn_tcp', 'ovpn_udp', 'awg'];
  const fmt = format
    ? (allowedFmts.includes(format) ? format : 'wg')
    : (allowedFmts.includes(qm.format) ? qm.format : 'wg');
  qm.activePeer = name;
  qm.format = fmt;
  qm.error = '';
  const key = `${name}::${fmt}`;
  if (qm.cache && qm.cache[key]) {
    qm.loading = false;
    renderContentArea();
    return;
  }
  qm.loading = true;
  renderContentArea();
  try {
    const res = await ubus.call('wgopilot', 'getClientConf', { name, format: fmt });
    if (state.allClientsQrModal !== qm || !qm.open || qm._seq !== mySeq) return;
    if (res && res.status === 'ok') {
      if (!qm.cache) qm.cache = {};
      qm.cache[key] = {
        name: res.name || name,
        format: res.format || fmt,
        conf: res.conf || res.config || '',
        svg: res.svg || res.qr_svg || ''
      };
      qm.error = '';
    } else {
      qm.error = res?.message || `Could not load QR configuration for ${name}.`;
    }
  } catch (e) {
    if (state.allClientsQrModal !== qm || !qm.open || qm._seq !== mySeq) return;
    qm.error = e?.message || `Failed to load QR configuration for ${name}.`;
  } finally {
    if (state.allClientsQrModal === qm && qm.open && qm._seq === mySeq) {
      qm.loading = false;
      renderContentArea();
    }
  }
}
window.selectAllClientsQrPeer = selectAllClientsQrPeer;

export async function openAllClientsQrModal() {
  const allClients = Array.isArray(state.server?.clients) ? state.server.clients : [];
  const enabledClients = allClients.filter(c => c && c.enabled !== false && c.name);
  if (!enabledClients.length) {
    showToast('No active client peers found. Provision a client device first.', 'info');
    return;
  }
  state.allClientsQrModal = {
    open: true,
    activePeer: enabledClients[0].name,
    format: 'wg',
    loading: true,
    error: '',
    cache: {}
  };
  renderContentArea();
  await selectAllClientsQrPeer(enabledClients[0].name, 'wg');
}
window.openAllClientsQrModal = openAllClientsQrModal;

export function closeAllClientsQrModal() {
  state.allClientsQrModal = null;
  renderContentArea();
}
window.closeAllClientsQrModal = closeAllClientsQrModal;

export function copyAllClientsModalConf(btnEl = null) {
  const el = document.getElementById('all-clients-modal-conf-text');
  if (el && el.value) {
    copyTextWithAutoClear(el.value, { autoClearSeconds: 60, label: 'Masked client configuration (keys protected)', btnEl });
  }
}
window.copyAllClientsModalConf = copyAllClientsModalConf;

export function downloadActiveAllClientsConf() {
  const qm = state.allClientsQrModal;
  if (!qm?.open) return;
  const fmt = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'ovpn_tcp', 'ovpn_udp', 'awg'].includes(qm.format) ? qm.format : 'wg';
  const entry = qm.cache?.[`${qm.activePeer}::${fmt}`];
  if (!entry?.conf) return;
  const suffix = getClientConfDownloadSuffix(fmt, state.server);
  downloadBlobFile(`${entry.name}${suffix}`, entry.conf, 'text/plain', 1000);
}
window.downloadActiveAllClientsConf = downloadActiveAllClientsConf;

export function printAllClientsQrSheet() {
  const qm = state.allClientsQrModal;
  if (!qm?.open) return;
  const fmt = ['wg', 'wg_443', 'wg_split', 'wg_split_443', 'ovpn_tcp', 'ovpn_udp', 'awg'].includes(qm.format) ? qm.format : 'wg';
  const entry = qm.cache?.[`${qm.activePeer}::${fmt}`];
  if (!entry) return;
  const prevCm = state.clientModal;
  state.clientModal = entry;
  try {
    printClientSetupSheet();
  } finally {
    state.clientModal = prevCm;
  }
}
window.printAllClientsQrSheet = printAllClientsQrSheet;

if (typeof document !== 'undefined' && !window._spotlightHotkeyBound) {
  window._spotlightHotkeyBound = true;
  document.addEventListener('keydown', (e) => {
    if (e.defaultPrevented) return;
    if ((e.ctrlKey || e.metaKey) && !e.altKey && String(e.key || '').toLowerCase() === 'k') {
      if (state.auth?.visible || (typeof window.isCoverModeLocked === 'function' && window.isCoverModeLocked())) return;
      e.preventDefault();
      e.stopPropagation();
      openInterfaceSearchModal('');
      return;
    }
    if (e.key === '/' && !e.ctrlKey && !e.metaKey && !e.altKey) {
      const t = e.target;
      const tag = t && t.tagName ? String(t.tagName).toUpperCase() : '';
      if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT' || (t && t.isContentEditable)) return;
      if (state.auth?.visible || (typeof window.isCoverModeLocked === 'function' && window.isCoverModeLocked())) return;
      if (document.querySelector('.cockpit-modal-backdrop, .ui-dialog-backdrop, #card-popup-backdrop, #quick-setup-modal-backdrop, #drawer-backdrop.active')) return;
      e.preventDefault();
      e.stopPropagation();
      openInterfaceSearchModal('');
      return;
    }
  }, true);
}

// ---------------------------------------------------------------------------
// FEAT-02: Interactive Keyboard Shortcuts Overlay (? / Ctrl+/)
// ---------------------------------------------------------------------------
export function openKeyboardShortcutsModal() {
  if (state.auth?.visible || window.isCoverModeLocked?.()) return;
  const existing = document.getElementById('keyboard-shortcuts-modal-backdrop');
  if (existing) { existing.remove(); return; }
  const kbdStyle = 'display:inline-flex;align-items:center;justify-content:center;min-width:26px;padding:3px 7px;border-radius:5px;border:1px solid var(--border-subtle);background:var(--bg-surface-recessed);color:var(--accent-cyan);font-family:var(--font-mono);font-size:11.5px;font-weight:800;box-shadow:inset 0 -1px 0 rgba(0,0,0,0.25);white-space:nowrap;';
  const row = (keysHtml, label) => `<div style="display:flex;align-items:center;justify-content:space-between;gap:12px;padding:6px 0;border-bottom:1px solid var(--border-subtle);"><span style="font-size:12.5px;color:var(--text-main);">${label}</span><span style="display:inline-flex;align-items:center;gap:4px;flex-shrink:0;">${keysHtml}</span></div>`;
  const navRows = [
    ['C', 'Cockpit (Flight Deck)'],
    ['S', 'Select Destination'],
    ['P', 'Split-Tunnel &amp; Policy Routing'],
    ['D', 'Diagnostics &amp; Health Tools'],
    ['M', 'Maintenance Hangar'],
    ['H', 'Inbound Server (Remote Access)'],
    ['K', 'Config Files']
  ].map(([k, lbl]) => row(`<kbd style="${kbdStyle}">${k}</kbd>`, lbl)).join('');
  const actRows = [
    row(`<kbd style="${kbdStyle}">Ctrl+K</kbd> <span style="font-size:11px;color:var(--text-dim);">/</span> <kbd style="${kbdStyle}">/</kbd>`, 'Open Spotlight Command Search (Settings, Cities &amp; Actions)'),
    row(`<kbd style="${kbdStyle}">?</kbd>`, 'Show This Shortcuts Guide'),
    row(`<kbd style="${kbdStyle}">Esc</kbd>`, 'Close Any Open Modal / Dialog')
  ].join('');
  const html = `
    <div id="keyboard-shortcuts-modal-backdrop" class="cockpit-modal-backdrop" style="z-index: 1920;" onclick="if (event.target === this) this.remove()">
      <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 560px; width: calc(100vw - 28px); border-color: var(--accent-cyan);">
        <div class="u-divider-hdr">
          <div style="display:flex;align-items:center;gap:8px;">
            <span style="font-size:20px;">⌨️</span>
            <span style="font-size:16.5px;font-weight:800;color:var(--text-main);">Cockpit Keyboard Shortcuts</span>
          </div>
          <button type="button" class="hud-toggle-btn modal-close-btn" onclick="document.getElementById('keyboard-shortcuts-modal-backdrop')?.remove()" title="Close (Esc)">✕</button>
        </div>
        <div style="display:grid;grid-template-columns:1fr;gap:14px;margin-bottom:16px;">
          <div>
            <div class="u-label-caps" style="margin-bottom:6px;color:var(--accent-cyan);">⚡ Navigation Hotkeys</div>
            ${navRows}
          </div>
          <div>
            <div class="u-label-caps" style="margin-bottom:6px;color:var(--status-emerald);">🛠️ Quick Actions</div>
            ${actRows}
          </div>
        </div>
        <div style="display:flex;justify-content:flex-end;border-top:1px solid var(--border-subtle);padding-top:12px;">
          <button type="button" class="hud-toggle-btn" onclick="document.getElementById('keyboard-shortcuts-modal-backdrop')?.remove()" style="background:var(--accent-cyan);color:var(--accent-contrast-text,#040914);font-weight:800;padding:7px 20px;">Got It</button>
        </div>
      </div>
    </div>
  `;
  document.body.insertAdjacentHTML('beforeend', html);
}
window.openKeyboardShortcutsModal = openKeyboardShortcutsModal;
