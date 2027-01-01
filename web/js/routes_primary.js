import { ubus } from './api.js';
import { COCKPIT_DEFAULTS, getDynamicLanExampleIp, state, isCardOpen, setCardOpen, escapeHtml, escapeJsAttr, formatBytes, formatMonthName, ROUTE_FLYOUT_SECTIONS, getRouteActiveSection, isRouteSectionVisible, renderRouteSectionHeader, renderCardHeader, renderRouteFilterAndExpandHeader, renderAutopilotRecentEventHtml, bindDebouncedSearchInput } from './state.js';
import { renderRelatedMenuBtn, renderCabinSealLockBanner, PROVIDER_BRAND_CATALOG, normalizeVaultProviderRows, getAutomatedProviderIds, getProviderMeta, providerSupportsPools, providerSupportsTokens, providerSupportsPortForwarding } from './catalogs.js';
import { showToast, showCockpitConfirm } from './ui_dialogs.js';
import { renderReportCleanupCard, renderWorkloadOptimizerCard, renderDeviceInspectorPanel, renderBottleneckCard, renderMtuProbeCard, renderDnsRaceCard, renderHealthCard, renderSupportDebugCard, renderAnomalySamplesDrawer } from './diagnostics_tools.js';
import { validateFieldValue, markInputInvalid } from './validation.js';
import { addCustomAliasUI, removeCustomAliasUI, getAliasCatalogDatalistsHtml, renderDomainBypassListSection, renderBypassTreePopupContent, syncBypassTreeCheckboxes, getBypassTreeData } from './modals_and_search.js';

export function renderRouteSectionPills(_route) {
  // Top horizontal section pill bar under the HUD removed: section switching is
  // handled directly by the left sidebar flyout submenus (ROUTE_FLYOUT_SECTIONS).
  return '';
}
window.renderRouteSectionPills = renderRouteSectionPills;

const renderSoftwareUpdatesCard = (...args) => window.renderSoftwareUpdatesCard(...args);
const navigate = (...args) => window.navigate(...args);
const fetchRouteData = (...args) => window.fetchRouteData(...args);
const handleCityClick = (...args) => window.handleCityClick(...args);
const setServerGroup = (...args) => window.setServerGroup(...args);
const setGateSelectMode = (...args) => window.setGateSelectMode(...args);
const switchDestination = (...args) => window.switchDestination(...args);
const activateConfig = (...args) => window.activateConfig(...args);
const toggleKillSwitch = (...args) => window.toggleKillSwitch(...args);
const addDomainBypass = (...args) => window.addDomainBypass(...args);
const testDomainBypass = (...args) => window.testDomainBypass(...args);
const removeDomainBypass = (...args) => window.removeDomainBypass(...args);
const addServicePreset = (...args) => window.addServicePreset(...args);
const maintAction = (...args) => window.maintAction(...args);
const clearBypasses = (...args) => window.clearBypasses(...args);
const toggleInterfaceBypass = (...args) => window.toggleInterfaceBypass(...args);
const resetUsageCounters = (...args) => window.resetUsageCounters(...args);
const togglePortForward = (...args) => window.togglePortForward(...args);
const savePortForwardTarget = (...args) => window.savePortForwardTarget(...args);
const handleFilesUpload = (...args) => window.handleFilesUpload(...args);
const renderOvpnEngineCard = (cardId = 'ovpn-engine', inPopup = false, hideProfilesList = false) => window.renderOvpnEngineCard(cardId, inPopup, hideProfilesList);
const deleteConfig = (...args) => window.deleteConfig(...args);
const toggleStandbyConfig = (...args) => window.toggleStandbyConfig(...args);
const addManualDeviceBypass = (...args) => window.addManualDeviceBypass(...args);
const removeDeviceBypassRule = (...args) => window.removeDeviceBypassRule(...args);
const settingsRowsHtml = (...args) => window.settingsRowsHtml(...args);
const bindSettingsHandlers = (...args) => window.bindSettingsHandlers(...args);
const renderAdvancedSettingsCard = (...args) => window.renderAdvancedSettingsCard(...args);
const renderContentArea = (...args) => window.renderContentArea(...args);
const applySetting = (...args) => window.applySetting(...args);

function normDestToken(v) {
  return String(v || '').trim().normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase().replace(/[\s_]+/g, '-');
}

function getActiveDestinationInfo() {
  const st = state.status || {};
  if (!st.connected) return { active: false, city: '', countryCode: '', countryName: '', displayCity: '', target: '' };
  const isHostnameLike = (val) => /^[a-z0-9-]+(?:\.[a-z0-9-]+)+$/i.test(String(val || '').trim());
  const genericLocs = ['connected', 'direct wan (native)', 'native wan (direct)', 'unavailable', 'unknown', 'none'];
  const activeHost = String(st.hostname || st.endpoint || '').trim().replace(/:\d+$/, '').replace(/^\[(.+)\]$/, '$1');
  const poolMatch = activeHost.match(/^([a-z][a-z0-9-]+)\.([a-z]{2})\.(?:wg|ovpn)\./i);
  const poolCity = poolMatch ? normDestToken(poolMatch[1]) : '';
  const poolCc = poolMatch ? poolMatch[2].toUpperCase() : '';

  const rawCity = String(st.city || '').trim();
  const cleanRawCity = (!isHostnameLike(rawCity) && !genericLocs.includes(rawCity.toLowerCase())) ? rawCity : '';
  const rawLoc = String(st.location || '').trim();
  const locCcMatch = rawLoc.match(/\(([A-Za-z]{2})\)\s*$/);
  const locParts = rawLoc.split(',').map(s => s.trim()).filter(Boolean);
  const locCityCandidate = locParts.length > 0 ? locParts[0].replace(/\s*\([A-Za-z]{2}\)\s*$/, '').trim() : '';
  const cleanLocCity = (locCityCandidate && !isHostnameLike(locCityCandidate) && !genericLocs.includes(locCityCandidate.toLowerCase())) ? locCityCandidate : '';
  const cityGuess = cleanRawCity || cleanLocCity || '';
  const locTail = locParts.length > 1 ? locParts[locParts.length - 1] : '';
  const cleanLocTail = locTail.replace(/\s*\([A-Za-z]{2}\)\s*$/, '').trim();
  let cc = String(st.country_code || st.country || '').trim().toUpperCase();
  if (!cc && locCcMatch) cc = locCcMatch[1].toUpperCase();
  if (!cc && cleanLocTail.length === 2) cc = cleanLocTail.toUpperCase();
  if (!cc && poolCc) cc = poolCc;

  const normCity = normDestToken(cityGuess || poolCity);
  const normCountryTail = normDestToken(cleanLocTail);
  const rec0 = String((Array.isArray(state.recentDestinations) && state.recentDestinations[0]) || '').split(';')[0].split('^')[0].trim();
  const recParts = rec0.split(':');
  const recCity = (recParts[0] || '').trim();
  const recCc = (recParts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
  const recIsHostname = isHostnameLike(recCity);
  const recMatchesLive = Boolean(recCity && !recIsHostname && (!normCity || normDestToken(recCity) === normCity));
  const recMatchesActiveHost = Boolean(recCity && activeHost && recCity.toLowerCase() === activeHost.toLowerCase());
  if (!cc && recCc && recMatchesLive) cc = recCc;

  let matchedCountry = null;
  let matchedCitySlug = '';
  const dests = Array.isArray(state.destinations) ? state.destinations : [];
  if (dests.length > 0) {
    if (cc) matchedCountry = dests.find(d => String(d.code || '').toUpperCase() === cc) || null;
    if (!matchedCountry && normCountryTail) {
      matchedCountry = dests.find(d => normDestToken(d.name) === normCountryTail || normDestToken(d.code) === normCountryTail) || null;
    }
    if (matchedCountry && normCity) {
      matchedCitySlug = (matchedCountry.cities || []).find(c => normDestToken(c) === normCity || normDestToken(c).includes(normCity) || normCity.includes(normDestToken(c))) || '';
    }
    if (!matchedCountry && normCity) {
      for (const d of dests) {
        const hit = (d.cities || []).find(c => normDestToken(c) === normCity);
        if (hit) { matchedCountry = d; matchedCitySlug = hit; break; }
      }
    }
    if (matchedCountry && !cc) cc = String(matchedCountry.code || '').toUpperCase();
  }
  const poolCityValid = (poolCity && (!normCity || normDestToken(poolCity) === normCity)) ? poolCity : '';
  const liveCitySlug = matchedCitySlug || poolCityValid || (cityGuess ? normDestToken(cityGuess) : '') || poolCity;
  const finalCitySlug = liveCitySlug || (recMatchesLive ? recCity : '');
  const displayBase = (finalCitySlug && !isHostnameLike(finalCitySlug)) ? finalCitySlug : (!isHostnameLike(cityGuess) ? cityGuess : '');
  const displayCity = displayBase.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
  const target = (finalCitySlug && cc)
    ? `${finalCitySlug}:${cc}`
    : (finalCitySlug || ((recMatchesLive || recMatchesActiveHost) ? rec0 : ''));
  return {
    active: Boolean(target || displayCity),
    city: finalCitySlug,
    countryCode: cc,
    countryName: matchedCountry?.name || (cleanLocTail.length > 2 ? cleanLocTail : ''),
    displayCity: displayCity || ((!genericLocs.includes(rawLoc.toLowerCase()) && !isHostnameLike(rawLoc)) ? rawLoc : '') || 'Current City',
    target
  };
}

function getFilteredDiagLogData() {
  const allLogs = Array.isArray(state.diagnostics?.logs) ? state.diagnostics.logs : [];
  const logQ = String(state.diagLogSearchQuery || '').trim().toLowerCase();
  const logChips = Array.isArray(state.diagLogFilterChips) ? state.diagLogFilterChips : [];
  const reErr = /\b(err|error|warn|warning|fail|failed|drop|dropped|timeout|stale|panic|critical|alert|leak)\b/i;
  const reVpn = /\b(wgopilot|wireguard|openvpn|handshake|peer|endpoint|wg0|tun0|tunnel)\b/i;
  const reAp  = /\b(autopilot|standby|failover|healer|watchdog|heartbeat|swap|divert)\b/i;
  const reFw  = /\b(nft|fw4|iptables|dnsmasq|killswitch|kill_switch|table 100|bypass)\b/i;
  const cntErr = allLogs.filter(l => reErr.test(l)).length;
  const cntVpn = allLogs.filter(l => reVpn.test(l)).length;
  const cntAp  = allLogs.filter(l => reAp.test(l)).length;
  const cntFw  = allLogs.filter(l => reFw.test(l)).length;
  const filteredLogs = allLogs.filter(line => {
    if (logChips.length > 0) {
      const mErr = logChips.includes('error') && reErr.test(line);
      const mVpn = logChips.includes('vpn') && reVpn.test(line);
      const mAp  = logChips.includes('autopilot') && reAp.test(line);
      const mFw  = logChips.includes('firewall') && reFw.test(line);
      if (!mErr && !mVpn && !mAp && !mFw) return false;
    }
    if (logQ && !String(line).toLowerCase().includes(logQ)) return false;
    return true;
  });
  return { allLogs, logQ, logChips, cntErr, cntVpn, cntAp, cntFw, filteredLogs };
}

window.rotateCockpitIpUI = function rotateCockpitIpUI() {
  const info = getActiveDestinationInfo();
  if (!info.target) {
    showToast('No active city pool selected to rotate IP. Pick a destination in Select Destination first.', 'info');
    return;
  }
  switchDestination(info.target, { rotate: true });
};

window.jumpToCurrentServerCity = function jumpToCurrentServerCity() {
  let targetEl = document.getElementById('dest-active-city-pill') || document.getElementById('dest-active-country-card');
  if (!targetEl && state.destSearchQuery) {
    state.destSearchQuery = '';
    renderContentArea();
  }
  setTimeout(() => {
    const el = document.getElementById('dest-active-city-pill') || document.getElementById('dest-active-country-card');
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'center' });
      const prevShadow = el.style.boxShadow;
      el.style.boxShadow = '0 0 0 3px rgba(16, 185, 129, 0.55)';
      setTimeout(() => { el.style.boxShadow = prevShadow; }, 1600);
    } else {
      showToast('Connected destination is not in the active catalog filter.', 'info');
    }
  }, 40);
};

window.clearConfigsSearchQuery = function clearConfigsSearchQuery() {
  state.configsSearchQuery = '';
  renderContentArea();
  document.getElementById('configs-search-input')?.focus({ preventScroll: true });
};

window.openConfigsUploadPicker = function openConfigsUploadPicker(acceptExt = '') {
  if (!isCardOpen('configs-dropzone', false)) {
    if (!state.cardOpen) state.cardOpen = {};
    state.cardOpen['configs-dropzone'] = true;
    renderContentArea();
  }
  setTimeout(() => {
    const inp = document.querySelector('#configs-dropzone #file-input') || document.getElementById('file-input');
    if (inp) {
      if (acceptExt) inp.setAttribute('accept', acceptExt);
      else inp.setAttribute('accept', '.conf,.ovpn');
      inp.click();
    }
  }, 20);
};

window.copyFilteredDiagLogs = function copyFilteredDiagLogs(btnEl) {
  const { filteredLogs } = getFilteredDiagLogData();
  if (!filteredLogs || filteredLogs.length === 0) {
    showToast('No filtered log lines to copy.', 'info');
    return;
  }
  window.copyTextToClipboard?.(filteredLogs.join('\n'), `Copied ${filteredLogs.length} filtered log line(s) to clipboard`, btnEl);
};

window.diagTriageSlowSpeeds = function diagTriageSlowSpeeds() {
  if (state.currentRoute === 'diagnostics') {
    let needsRender = false;
    if (state.routeSection?.diagnostics && state.routeSection.diagnostics !== 'all' && state.routeSection.diagnostics !== 'diag-sec-bottleneck') {
      state.routeSection.diagnostics = 'all';
      needsRender = true;
    }
    if (!isCardOpen('diag-bottleneck', false)) {
      setCardOpen('diag-bottleneck', true, false);
      needsRender = true;
    }
    if (needsRender) renderContentArea();
  }
  setTimeout(() => {
    const el = document.getElementById('diag-bottleneck') || document.getElementById('speedtest-bottleneck');
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'start' });
      const prevBorder = el.style.borderColor;
      el.style.borderColor = 'var(--accent-cyan)';
      setTimeout(() => { el.style.borderColor = prevBorder; }, 1600);
      el.querySelector('#btn-run-bottleneck')?.focus({ preventScroll: true });
    } else {
      window.openCardPopup?.('speedtest-bottleneck');
    }
  }, 60);
};

window.diagTriageBlockedOrLeak = function diagTriageBlockedOrLeak() {
  if (state.currentRoute === 'diagnostics') {
    if (state.routeSection?.diagnostics && state.routeSection.diagnostics !== 'all' && state.routeSection.diagnostics !== 'diag-sec-recorder') {
      state.routeSection.diagnostics = 'all';
      renderContentArea();
    }
    setTimeout(() => {
      const inp = document.getElementById('diag-domain-probe-input');
      if (inp) {
        const card = document.getElementById('diag-domain-checker');
        if (card) {
          card.scrollIntoView({ behavior: 'smooth', block: 'center' });
          const prevBorder = card.style.borderColor;
          card.style.borderColor = 'var(--accent-cyan)';
          setTimeout(() => { card.style.borderColor = prevBorder; }, 1600);
        }
        inp.focus({ preventScroll: true });
        return;
      }
      window.openCardPopup?.('leak-audit');
    }, 60);
    return;
  }
  if (typeof window.openDomainChecker === 'function') {
    window.openDomainChecker();
  } else {
    window.openCardPopup?.('leak-audit');
  }
};

window.runDiagDomainProbe = function runDiagDomainProbe(explicitDomain) {
  const inp = document.getElementById('diag-domain-probe-input');
  const raw = String(explicitDomain ?? (inp ? inp.value : '') ?? (state.domainTest?.query || '')).trim();
  if (!raw) {
    markInputInvalid(inp, 'Enter a domain or app name first (e.g. netflix.com, bankofamerica.com, chatgpt.com)');
    return;
  }
  const v = validateFieldValue('domain', raw, { required: true, label: 'Domain to Test' });
  let queryVal = v.ok ? v.value : '';
  if (!queryVal) {
    if (/^[a-zA-Z0-9_+-]{2,32}$/.test(raw)) {
      queryVal = raw.toLowerCase();
    } else {
      markInputInvalid(inp, v.error);
      return;
    }
  }
  state.diagDomainProbeDraft = raw;
  state.domainTest = { running: false, query: queryVal, result: null };
  if (typeof window.testDomainBypass === 'function') {
    window.testDomainBypass(queryVal);
  }
};

function renderDomainTestResultHtml({ idPrefix = 'split', marginBottom = '16px', marginTop = '0' } = {}) {
  const dt = state.domainTest;
  if (!dt) return '';
  const styleBox = `margin-top: ${marginTop}; margin-bottom: ${marginBottom};`;
  const dismissId = idPrefix === 'split' ? ' id="btn-dismiss-domain-test"' : '';
  const dismissErrId = idPrefix === 'split' ? ' id="btn-dismiss-domain-test-err"' : '';
  const dismissAttr = idPrefix === 'split' ? '' : ' onclick="state.domainTest = null; window.renderContentArea();"';
  if (dt.running) {
    return `<div class="card" style="${styleBox} padding: 14px; background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.35); text-align: center; color: var(--accent-cyan);"><strong>⏳ Probing "${escapeHtml(dt.query)}" across VPN Tunnel vs. Physical WAN...</strong></div>`;
  }
  if (dt.error) {
    return `<div class="card" style="${styleBox} padding: 12px 14px; background: rgba(239, 68, 68, 0.12); border: 1px solid var(--status-coral); display: flex; justify-content: space-between; align-items: center; gap: 10px;"><span style="color: var(--status-coral); font-size: 12.5px; font-weight: 700;">❌ ${escapeHtml(dt.error)}</span><button type="button"${dismissErrId} class="hud-toggle-btn btn-sm"${dismissAttr}>✕ Dismiss</button></div>`;
  }
  const r = dt.result;
  if (!r) return '';
  const isBlocked = r.verdict === 'blocked';
  const isRisk = r.verdict === 'risk';
  const borderCol = isBlocked ? 'var(--status-coral)' : (isRisk ? 'var(--status-amber)' : 'var(--accent-cyan)');
  const bgCol = isBlocked ? 'rgba(239, 68, 68, 0.1)' : (isRisk ? 'rgba(245, 158, 11, 0.1)' : 'rgba(0, 180, 216, 0.08)');
  const icon = isBlocked ? '🔴' : (isRisk ? '🟡' : '🔵');
  const badgeCls = isBlocked ? 'badge-fail' : (isRisk ? 'badge-warn' : 'badge-pass');
  const baseDom = r.base_domain || r.domain;
  return `
    <div class="card" style="${styleBox} padding: 14px 16px; background: ${bgCol}; border: 1.5px solid ${borderCol};">
      <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 10px; flex-wrap: wrap;">
        <div>
          <div style="font-size: 13.5px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>${icon} ${escapeHtml(r.title)}</span>
            <span class="${badgeCls}" style="font-family: var(--font-mono);">${escapeHtml(r.domain)}${r.ip ? ` (${escapeHtml(r.ip)})` : ''}</span>
          </div>
          <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px;">${escapeHtml(r.summary)}</div>
        </div>
        <button type="button"${dismissId} class="hud-toggle-btn btn-sm"${dismissAttr}>✕ Dismiss</button>
      </div>
      <div style="display: flex; gap: 8px; flex-wrap: wrap; margin-top: 10px; padding-top: 10px; border-top: 1px solid var(--border-subtle); align-items: center; justify-content: space-between;">
        <div style="display: flex; gap: 8px; flex-wrap: wrap; font-size: 11.5px; font-family: var(--font-mono);">
          <span class="card" style="padding: 4px 8px; background: var(--bg-surface-recessed);">🛡️ VPN: <strong>${r.vpn_up ? `HTTP ${escapeHtml(r.vpn_code)} (${Number(r.vpn_ms || 0)}ms)` : 'Offline'}</strong></span>
          <span class="card" style="padding: 4px 8px; background: var(--bg-surface-recessed);">🌐 WAN: <strong>HTTP ${escapeHtml(r.wan_code)} (${Number(r.wan_ms || 0)}ms)</strong></span>
          ${r.edge_cdn ? `<span class="card" style="padding: 4px 8px; background: var(--bg-surface-recessed);">☁️ Edge: <strong>${escapeHtml(r.edge_cdn)}</strong></span>` : ''}
        </div>
        <div>
          ${r.already_bypassed
            ? `<span class="badge-pass" style="padding: 5px 10px;">✓ ${escapeHtml(baseDom)} is already in Domain Bypass</span>`
            : `<button type="button" class="hud-toggle-btn btn-primary" onclick="Promise.resolve(window.bypassTestedDomain('${escapeJsAttr(baseDom)}')).then(() => { if (window.state?.currentRoute === 'diagnostics') window.renderContentArea(); })" style="padding: 6px 14px; font-size: 11.5px;">➕ Bypass ${escapeHtml(baseDom)} via WAN</button>`}
        </div>
      </div>
    </div>
  `;
}

window.clearDeviceSearchQuery = function clearDeviceSearchQuery() {
  state.deviceSearchQuery = '';
  renderContentArea();
  (window.getActiveEl ? window.getActiveEl('lan-device-search-input') : document.getElementById('lan-device-search-input'))?.focus({ preventScroll: true });
};

function _getSplitDeviceDraft() {
  if (!state._splitDeviceDraft || typeof state._splitDeviceDraft !== 'object') {
    state._splitDeviceDraft = { policies: {}, bedtimeSchedule: undefined, bedtimeIps: undefined };
  }
  if (!state._splitDeviceDraft.policies || typeof state._splitDeviceDraft.policies !== 'object') {
    state._splitDeviceDraft.policies = {};
  }
  return state._splitDeviceDraft;
}

function _normIpListStr(raw) {
  return Array.from(new Set(String(raw || '').split(/[\s,]+/).map(s => s.trim()).filter(Boolean))).join(',');
}

function _getLiveDevPolicy(ip) {
  const devices = state.splitTunnel?.devices || [];
  const rules = state.splitTunnel?.rules || [];
  const matchDev = devices.find(d => d.ip === ip);
  const matchRule = rules.find(r => r.ip === ip);
  const raw = matchDev?.policy || matchRule?.policy || (matchDev?.bypassed ? 'wan' : (matchRule ? 'wan' : 'vpn'));
  return raw === 'vpn_only' ? 'vpn_strict' : raw;
}

window.getSplitDeviceDraftCount = function getSplitDeviceDraftCount() {
  const draft = state._splitDeviceDraft;
  if (!draft) return 0;
  let cnt = 0;
  if (draft.policies && typeof draft.policies === 'object') {
    for (const [ip, entry] of Object.entries(draft.policies)) {
      if (entry && entry.policy && entry.policy !== _getLiveDevPolicy(ip)) cnt++;
    }
  }
  const liveBed = String(state.settings?.device_bedtime_schedule || 'off').trim() || 'off';
  if (draft.bedtimeSchedule !== undefined && (String(draft.bedtimeSchedule || 'off').trim() || 'off') !== liveBed) cnt++;
  const liveIps = _normIpListStr(state.settings?.device_bedtime_ips || '');
  if (draft.bedtimeIps !== undefined && _normIpListStr(draft.bedtimeIps) !== liveIps) cnt++;
  return cnt;
};

function _syncSplitDevicesUnsavedBar() {
  const cnt = window.getSplitDeviceDraftCount();
  const isPopup = Boolean(state.cardPopup?.active && state.cardPopup.cardId === 'split-devices');
  if (isPopup) {
    window.updatePopupStagedBadge?.('split-devices');
  }
  const bar = document.getElementById('split-devices-unsaved-bar');
  if (bar) {
    bar.style.display = cnt > 0 ? 'flex' : 'none';
    const applyBtn = bar.querySelector('#btn-apply-split-device-draft');
    if (applyBtn) {
      applyBtn.textContent = `💾 Apply Device Policies (${cnt} change${cnt === 1 ? '' : 's'})`;
    }
    const statusEl = bar.querySelector('.split-draft-status');
    if (statusEl) {
      statusEl.textContent = `🔵 ${cnt} unsaved device policy change${cnt === 1 ? '' : 's'}`;
    }
  }
}

window.stageDevicePolicy = function stageDevicePolicy(ip, policy, name = '', selectEl = null) {
  const cleanIp = String(ip || '').trim();
  const nextPol = policy === 'vpn_only' ? 'vpn_strict' : String(policy || 'vpn');
  if (!cleanIp) return;
  const draft = _getSplitDeviceDraft();
  const livePol = _getLiveDevPolicy(cleanIp);
  if (nextPol === livePol) {
    delete draft.policies[cleanIp];
  } else {
    draft.policies[cleanIp] = { policy: nextPol, name: String(name || ''), prevPolicy: livePol };
  }
  if (selectEl) {
    selectEl.classList.toggle('input-unsaved', nextPol !== livePol);
    const row = selectEl.closest('.dhcp-client-row');
    if (row) {
      row.style.borderColor = nextPol !== livePol
        ? 'var(--accent-cyan)'
        : (nextPol === 'wan' ? 'rgba(245, 158, 11, 0.35)' : (nextPol === 'block' ? 'rgba(239, 68, 68, 0.35)' : 'rgba(255, 255, 255, 0.06)'));
      const badgeEl = row.querySelector('.dev-policy-badge');
      if (badgeEl) {
        badgeEl.className = `dev-policy-badge ${nextPol === 'wan' ? 'badge-warn' : (nextPol === 'block' ? 'badge-fail' : 'badge-pass')}`;
        badgeEl.textContent = nextPol === 'wan' ? '🌐 DIRECT WAN (Bypassed)' : (nextPol === 'vpn_strict' ? '🔒 VPN-ONLY STRICT' : (nextPol === 'block' ? '🚫 INTERNET PAUSED (LAN-Only)' : '🛡️ ENCRYPTED (VPN)'));
      }
      const pendBadge = row.querySelector('.dev-pending-badge');
      if (nextPol !== livePol && !pendBadge) {
        const nameRow = row.querySelector('.u-flex-center-wrap') || row.firstElementChild;
        if (nameRow) {
          const span = document.createElement('span');
          span.className = 'badge-warn dev-pending-badge';
          span.style.fontSize = '10px';
          span.textContent = '● PENDING';
          nameRow.appendChild(span);
        }
      } else if (nextPol === livePol && pendBadge) {
        pendBadge.remove();
      }
    }
  }
  _syncSplitDevicesUnsavedBar();
};

window.stageBedtimeSetting = function stageBedtimeSetting(key, value, el = null) {
  const draft = _getSplitDeviceDraft();
  if (key === 'DEVICE_BEDTIME_SCHEDULE') {
    const clean = String(value || 'off').trim() || 'off';
    const live = String(state.settings?.device_bedtime_schedule || 'off').trim() || 'off';
    draft.bedtimeSchedule = clean === live ? undefined : clean;
    if (el) el.classList.toggle('input-unsaved', clean !== live);
  } else if (key === 'DEVICE_BEDTIME_IPS') {
    const raw = String(value || '');
    const norm = _normIpListStr(raw);
    const liveNorm = _normIpListStr(state.settings?.device_bedtime_ips || '');
    draft.bedtimeIps = norm === liveNorm ? undefined : raw;
    if (el) el.classList.toggle('input-unsaved', norm !== liveNorm);
  }
  _syncSplitDevicesUnsavedBar();
};

window.discardSplitDeviceDraft = function discardSplitDeviceDraft() {
  state._splitDeviceDraft = { policies: {}, bedtimeSchedule: undefined, bedtimeIps: undefined };
  renderContentArea();
  showToast('Discarded unsaved device policy changes.', 'info');
};

window.applySplitDeviceDraft = async function applySplitDeviceDraft() {
  const draft = _getSplitDeviceDraft();
  const polEntries = Object.entries(draft.policies || {}).filter(([ip, entry]) => entry && entry.policy && entry.policy !== _getLiveDevPolicy(ip));
  const liveBed = String(state.settings?.device_bedtime_schedule || 'off').trim() || 'off';
  const hasBedSched = draft.bedtimeSchedule !== undefined && (String(draft.bedtimeSchedule || 'off').trim() || 'off') !== liveBed;
  const liveIpsNorm = _normIpListStr(state.settings?.device_bedtime_ips || '');
  const hasBedIps = draft.bedtimeIps !== undefined && _normIpListStr(draft.bedtimeIps) !== liveIpsNorm;
  const total = polEntries.length + (hasBedSched ? 1 : 0) + (hasBedIps ? 1 : 0);
  if (total === 0) return true;

  const btn = document.getElementById('btn-apply-split-device-draft');
  if (btn) btn.disabled = true;
  if (typeof window.showFlightProgressModal === 'function') {
    window.showFlightProgressModal(
      total === 1 ? 'Applying Device Policy...' : `Applying ${total} Device Policy Changes...`,
      'Updating firewall split-tunnel & bedtime rules on router — please wait...',
      80
    );
  }
  let saved = 0;
  let errMsg = '';
  try {
    for (const [ip, entry] of polEntries) {
      const ok = await window.setDeviceRoutingPolicy(ip, entry.policy, entry.name, { batchSilent: true });
      if (!ok) {
        errMsg = `Could not update policy for ${entry.name || ip}.`;
        break;
      }
      delete draft.policies[ip];
      saved++;
    }
    if (!errMsg && hasBedSched) {
      const val = String(draft.bedtimeSchedule || 'off').trim() || 'off';
      const ok = await applySetting('DEVICE_BEDTIME_SCHEDULE', val, { batchMode: true });
      if (ok === false || (ok && ok.ok === false)) {
        errMsg = ok?.message || 'Could not update Bedtime Schedule.';
      } else {
        draft.bedtimeSchedule = undefined;
        saved++;
      }
    }
    if (!errMsg && hasBedIps) {
      const val = _normIpListStr(draft.bedtimeIps);
      const ok = await applySetting('DEVICE_BEDTIME_IPS', val, { batchMode: true });
      if (ok === false || (ok && ok.ok === false)) {
        errMsg = ok?.message || 'Could not update Bedtime IPs.';
      } else {
        draft.bedtimeIps = undefined;
        saved++;
      }
    }
    await Promise.all([
      fetchRouteData('split-tunnel', { silent: true }).catch(() => null),
      window.callRpc?.('getSettings').then(sRes => { if (sRes && sRes.status === 'ok') state.settings = sRes; }).catch(() => null)
    ]);
    renderContentArea();
    if (errMsg) {
      showToast(saved > 0 ? `Saved ${saved} of ${total} changes before stopping: ${errMsg}` : errMsg, 'error');
      return false;
    }
    showToast(`✓ Applied ${saved} device policy change${saved === 1 ? '' : 's'}.`, 'success');
    return true;
  } catch (e) {
    showToast('Failed to apply device policies: ' + e.message, 'error');
    return false;
  } finally {
    window.hideFlightProgressModal?.();
    if (btn) btn.disabled = false;
  }
};

window.toggleDeviceBedtimeUI = function toggleDeviceBedtimeUI(ip) {
  const cleanIp = String(ip || '').trim();
  if (!cleanIp) return;
  const draft = _getSplitDeviceDraft();
  const baseRaw = draft.bedtimeIps !== undefined ? draft.bedtimeIps : (state.settings?.device_bedtime_ips || '');
  const curList = _normIpListStr(baseRaw).split(',').filter(Boolean);
  const exists = curList.includes(cleanIp);
  const nextList = exists ? curList.filter(x => x !== cleanIp) : [...curList, cleanIp];
  const nextVal = nextList.join(',');
  const inp = window.getActiveEl ? window.getActiveEl('set-DEVICE_BEDTIME_IPS') : document.getElementById('set-DEVICE_BEDTIME_IPS');
  if (inp) inp.value = nextVal;
  window.stageBedtimeSetting('DEVICE_BEDTIME_IPS', nextVal, inp);
  renderContentArea();
};

function _getChecklistDefaultsDraft() {
  if (!state._checklistDefaultsDraft || typeof state._checklistDefaultsDraft !== 'object') {
    state._checklistDefaultsDraft = {};
  }
  return state._checklistDefaultsDraft;
}

function _getChecklistLiveDefaults(st = state.status || {}) {
  const rawProv = String(st.provider || state.settings?.provider || '').trim().toLowerCase();
  const isProvConfigured = Boolean(st.provider_configured || state.settings?.provider_configured || st.connected);
  const curProv = isProvConfigured ? (rawProv || 'nordvpn') : rawProv;
  const isCustomMode = (curProv && ['custom', 'manual', 'static'].includes(curProv)) || st.gate_select === 'custom';
  const wgConfCount = Number(st.wg_conf_count ?? (Array.isArray(state.configs) ? state.configs.length : 0));
  const ovpnConfCount = Number(st.ovpn_conf_count ?? (Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles.length : 0));
  const totalConfCount = wgConfCount + ovpnConfCount;
  const vList = Array.isArray(state.vaultStatus?.providers) ? state.vaultStatus.providers : (Array.isArray(state.vaultStatus?.vault) ? state.vaultStatus.vault : []);
  const vEntry = curProv ? vList.find(x => String(x.id || x.provider || x.key || '').toLowerCase() === curProv) : null;
  const hasVaultCreds = Boolean(st.has_vault_creds || vEntry?.stored || vEntry?.has_key || vEntry?.has_token);
  const usingConfs = isCustomMode || (totalConfCount > 0 && !hasVaultCreds);
  return {
    KILL_SWITCH: (st.kill_switch_configured !== undefined ? (st.kill_switch_configured !== false) : (st.kill_switch !== false)) ? 'on' : 'off',
    AUTOPILOT: (st.autopilot_enabled !== false) ? '1' : '0',
    AUTO_CONNECT: (st.auto_connect !== false) ? '1' : '0',
    CLOCK_SYNC_MODE: String(st.clock_sync_mode || 'auto_https'),
    GATE_SELECT: usingConfs ? 'custom' : String(st.gate_select || 'pool'),
    SERVER_GROUP: String(st.server_group || 'standard').toLowerCase()
  };
}

function _getChecklistDraftChanges() {
  const draft = state._checklistDefaultsDraft || {};
  const live = _getChecklistLiveDefaults();
  const order = ['SERVER_GROUP', 'GATE_SELECT', 'KILL_SWITCH', 'AUTO_CONNECT', 'CLOCK_SYNC_MODE', 'AUTOPILOT'];
  const changes = [];
  for (const key of order) {
    if (draft[key] !== undefined && String(draft[key]) !== String(live[key])) {
      changes.push({ key, value: String(draft[key]), prevValue: String(live[key]) });
    }
  }
  return changes;
}

window.stageChecklistDefault = function stageChecklistDefault(key, value, el = null) {
  const draft = _getChecklistDefaultsDraft();
  const live = _getChecklistLiveDefaults();
  const nextVal = String(value ?? '');
  if (nextVal === String(live[key] ?? '')) {
    delete draft[key];
  } else {
    draft[key] = nextVal;
  }
  if (el) el.classList.toggle('input-unsaved', nextVal !== String(live[key] ?? ''));
  const changes = _getChecklistDraftChanges();
  const bar = document.getElementById('chk-defaults-action-bar');
  if (bar) {
    bar.style.display = changes.length > 0 ? 'flex' : 'none';
    const applyBtn = bar.querySelector('#btn-chk-apply-defaults');
    if (applyBtn) {
      applyBtn.textContent = `✓ Apply Defaults (${changes.length})`;
    }
    const statusEl = bar.querySelector('#chk-defaults-status');
    if (statusEl) {
      statusEl.textContent = `🔵 ${changes.length} unsaved default change${changes.length === 1 ? '' : 's'}`;
    }
  }
};

window.resetChecklistDefaultsDraft = function resetChecklistDefaultsDraft() {
  state._checklistDefaultsDraft = {};
  renderContentArea();
};

window.applyChecklistDefaultsBatch = async function applyChecklistDefaultsBatch() {
  const changes = _getChecklistDraftChanges();
  if (changes.length === 0) return true;
  const draft = _getChecklistDefaultsDraft();
  const applyBtn = document.getElementById('btn-chk-apply-defaults');
  if (applyBtn) applyBtn.disabled = true;
  if (typeof window.showFlightProgressModal === 'function') {
    window.showFlightProgressModal(
      changes.length === 1 ? 'Applying Security Default...' : `Applying ${changes.length} Default Settings...`,
      'Updating core security, boot auto-connect & gate defaults on router — please wait...',
      80
    );
  }
  let saved = 0;
  let errMsg = '';
  try {
    for (const ch of changes) {
      let ok = true;
      if (ch.key === 'AUTOPILOT') {
        const res = await window.callRpc?.('setAutopilot', { enabled: ch.value === '1' });
        if (!res || res.status !== 'ok') {
          ok = false;
          errMsg = res?.message || 'Could not update Autopilot setting.';
        } else if (state.status) {
          state.status.autopilot_enabled = (ch.value === '1');
        }
      } else if (ch.key === 'GATE_SELECT') {
        const res = await window.callRpc?.('setGateSelect', { mode: ch.value });
        if (!res || res.status !== 'ok') {
          ok = false;
          errMsg = res?.message || 'Could not update Gate Select mode.';
        } else if (state.status) {
          state.status.gate_select = res.gate_select || ch.value;
        }
      } else {
        const res = await window.callRpc?.('setSetting', { key: ch.key, value: ch.value });
        if (!res || res.status !== 'ok') {
          ok = false;
          errMsg = res?.message || `Could not update ${ch.key}.`;
        } else if (state.status) {
          if (ch.key === 'KILL_SWITCH') {
            state.status.kill_switch = ch.value === 'on';
            state.status.kill_switch_configured = ch.value === 'on';
          } else if (ch.key === 'AUTO_CONNECT') {
            state.status.auto_connect = ch.value === '1';
          } else if (ch.key === 'CLOCK_SYNC_MODE') {
            state.status.clock_sync_mode = ch.value;
          } else if (ch.key === 'SERVER_GROUP') {
            state.status.server_group = ch.value;
          }
        }
      }
      if (!ok) break;
      delete draft[ch.key];
      saved++;
    }
    await Promise.all([
      window.callRpc?.('getSettings').then(sRes => { if (sRes && sRes.status === 'ok') state.settings = sRes; }).catch(() => null),
      window.refreshTelemetry?.({ force: true }).catch(() => null)
    ]);
    renderContentArea();
    if (errMsg) {
      showToast(saved > 0 ? `Saved ${saved} of ${changes.length} defaults before stopping: ${errMsg}` : errMsg, 'error');
      return false;
    }
    showToast(`✓ Applied ${saved} security & boot default${saved === 1 ? '' : 's'}.`, 'success');
    return true;
  } catch (e) {
    showToast('Failed to apply defaults: ' + e.message, 'error');
    return false;
  } finally {
    window.hideFlightProgressModal?.();
    if (applyBtn) applyBtn.disabled = false;
  }
};

window.focusMaintenanceAutopilotSched = function focusMaintenanceAutopilotSched() {
  if (!state.cardOpen) state.cardOpen = {};
  const needsRender = !isCardOpen('maint-watchdog-group', true) || (state.routeSection?.maintenance && state.routeSection.maintenance !== 'all' && state.routeSection.maintenance !== 'maint-sec-watchdog');
  state.cardOpen['maint-watchdog-group'] = true;
  if (state.routeSection?.maintenance && state.routeSection.maintenance !== 'all' && state.routeSection.maintenance !== 'maint-sec-watchdog') {
    state.routeSection.maintenance = 'all';
  }
  if (needsRender) renderContentArea();
  setTimeout(() => {
    const sel = document.getElementById('maint-autopilot-sched');
    if (sel) {
      sel.scrollIntoView({ behavior: 'smooth', block: 'center' });
      sel.focus({ preventScroll: true });
      const prevShadow = sel.style.boxShadow;
      sel.style.boxShadow = '0 0 0 3px rgba(0, 180, 216, 0.55)';
      setTimeout(() => { sel.style.boxShadow = prevShadow; }, 1600);
    }
  }, 50);
};

// ==============================================================================
// WGOPilot™ — Primary Route Views (Cockpit, Destinations, Configs, Diagnostics, Split-Tunnel, Settings, Maintenance)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

export function renderPrimaryRouteContent(container) {
  if (!['cockpit', 'servers', 'configs', 'diagnostics', 'split-tunnel', 'settings', 'maintenance'].includes(state.currentRoute)) {
    return false;
  }
  if (state.currentRoute === 'cockpit') {
    const isConn = state.status.connected;
    const cfgProv = String(state.status?.provider || state.settings?.provider || '').trim().toLowerCase();
    const actProv = String(state.status.active_provider || state.status.provider || '').trim().toLowerCase();
    const isPendingProvSwitch = Boolean(isConn && cfgProv && actProv && cfgProv !== actProv);
    const provDisp = isConn
      ? (actProv ? actProv.toUpperCase() : 'VPN TUNNEL')
      : (cfgProv ? `None (Direct WAN • Ready: ${['custom', 'manual', 'static'].includes(cfgProv) ? 'STATIC' : cfgProv.toUpperCase()})` : 'None (Direct WAN)');
    const locDisp = isConn ? (state.status.location || 'Connected') : 'Direct WAN (Native)';
    const rawEp = String(state.status.endpoint || '').trim();
    const epPortMatch = rawEp.match(/:(\d+)$/);
    const cleanEp = rawEp.replace(/:\d+$/, '').replace(/^\[(.+)\]$/, '$1');
    const gateDisp = isConn ? (state.status.hostname || cleanEp || 'Connected') : 'None (Direct WAN)';
    const gateTitleSuffix = (isConn && epPortMatch)
      ? ` (Endpoint ${cleanEp} • Port ${epPortMatch[1]})`
      : (isConn && cleanEp ? ` (Endpoint ${cleanEp})` : '');
    const cockpitActiveDest = getActiveDestinationInfo();
    const liveGate = String(state.status?.gate_select || state.settings?.gate_select || '').toLowerCase();
    const liveGroup = String(state.status?.server_group || state.settings?.server_group || '').toLowerCase();
    const curGateSel = liveGate;
    const curSrvGrp = liveGroup;
    const cockpitSupportsPools = window.doesCurrentProviderSupportPools ? window.doesCurrentProviderSupportPools() : (state.status?.supports_pools !== false && (liveGroup || 'standard') === 'standard');
    const canRotateIp = Boolean(
      isConn &&
      !state.status?.ovpn_active &&
      cockpitActiveDest.target &&
      liveGate !== 'custom' &&
      liveGate !== 'dedicated' &&
      liveGroup !== 'dedicated' &&
      !['custom', 'manual', 'static'].includes(String(state.status?.provider || state.settings?.provider || '').toLowerCase())
    );
    const rotateCityLabel = cockpitActiveDest.displayCity || 'your current city';
    const rotateIpTitle = (curGateSel === 'pool' && cockpitSupportsPools)
      ? `Re-resolve Provider Pool DNS (or switch to an alternate server if pool IP is unchanged) in ${rotateCityLabel}`
      : `Rotate to a different standalone server / IP in ${rotateCityLabel}`;

    container.innerHTML = `
      ${(() => {
        const st = state.status || {};
        if (!st._telemetryHydrated && !st.connected && !st.provider && !st.provider_configured) {
          return '';
        }
        const rawProv = String(st.provider || state.settings?.provider || '').trim().toLowerCase();
        const isProvConfigured = Boolean(st.provider_configured || state.settings?.provider_configured || st.connected);
        const curProv = isProvConfigured ? (rawProv || 'nordvpn') : rawProv;
        const isCustomMode = (curProv && ['custom', 'manual', 'static'].includes(curProv)) || st.gate_select === 'custom';
        const vList = Array.isArray(state.vaultStatus?.providers) ? state.vaultStatus.providers : (Array.isArray(state.vaultStatus?.vault) ? state.vaultStatus.vault : []);
        const vEntry = curProv ? vList.find(x => String(x.id || x.provider || x.key || '').toLowerCase() === curProv) : null;
        const hasVaultCreds = Boolean(st.has_vault_creds || vEntry?.stored || vEntry?.has_key || vEntry?.has_token);
        const wgConfCount = Number(st.wg_conf_count ?? (Array.isArray(state.configs) ? state.configs.length : 0));
        const ovpnConfCount = Number(st.ovpn_conf_count ?? (Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles.length : 0));
        const totalConfCount = wgConfCount + ovpnConfCount;
        const hasAnyCredsOrConfs = hasVaultCreds || totalConfCount > 0;
        const ovpnInstalled = Boolean(st.ovpn_installed || state.ovpn?.installed);
        const needsOvpnEngine = ovpnConfCount > 0 && !ovpnInstalled;
        let dismissedChecklist = false;
        try { dismissedChecklist = (typeof sessionStorage !== 'undefined' && sessionStorage.getItem('sys_gw_checklist_done') === '1'); } catch (_) {}
        const hasGateOrReady = Boolean(st.connected || st.wg_server_active || st.has_initial_gate || dismissedChecklist);

        const provMeta = curProv ? getProviderMeta(curProv) : null;
        const supportsTok = providerSupportsTokens(curProv);
        const provCredPhrase = supportsTok
          ? (provMeta?.tokenCredPhrase ? escapeHtml(provMeta.tokenCredPhrase) : `${escapeHtml(provMeta?.name || curProv.toUpperCase())} Token or 44-Char WireGuard® Key`)
          : `${escapeHtml(provMeta?.name || curProv.toUpperCase())} 44-Char WireGuard® Private Key`;
        const provAdvisoryHtml = (typeof window.renderProviderServiceAdvisoryBanner === 'function' && curProv && isProvConfigured)
          ? window.renderProviderServiceAdvisoryBanner(curProv, 'checklist')
          : '';

        const items = [];
        if (!hasAnyCredsOrConfs && !st.connected && !st.wg_server_active) {
          items.push({
            id: 'chk-creds',
            icon: (!curProv || !isProvConfigured) ? '🧭' : '🔑',
            title: (!curProv || !isProvConfigured)
              ? 'Choose Your VPN Provider &amp; Credentials — or Upload a Work / Custom Profile (.conf / .ovpn)'
              : (isCustomMode
                ? 'Upload Your Work, Office, or Custom VPN Profile (.conf / .ovpn)'
                : `Add Your ${provCredPhrase} — or Upload a Work / Custom Profile (.conf / .ovpn)`),
            desc: (!curProv || !isProvConfigured)
              ? (curProv
                ? `No VPN credentials configured yet (default: ${escapeHtml(provMeta?.name || curProv.toUpperCase())}). Click Choose Provider below (or Compare All ${getAutomatedProviderIds().length} Providers & Deals), enter your credentials into the AES-256 Hardware Vault, or upload a .conf / .ovpn file for Work or a custom VPN.`
                : `No VPN provider is selected yet. Click Choose Provider below (or Compare All ${getAutomatedProviderIds().length} Providers & Deals), enter your credentials into the AES-256 Hardware Vault, or upload a .conf / .ovpn file for Work or a custom VPN.`)
              : (isCustomMode
                ? 'Upload one or more WireGuard® (.conf) or OpenVPN® (.ovpn) files to connect to work, an office network, or a custom VPN server.'
                : (supportsTok
                  ? `Paste your ${provCredPhrase} into the AES-256 Hardware Vault (cleared from memory immediately after sealing), or upload a .conf / .ovpn file.`
                  : `Paste your 44-character Curve25519 WireGuard® private key (generated in your ${escapeHtml(provMeta?.name || curProv.toUpperCase())} web portal) into the AES-256 Hardware Vault, or upload a .conf / .ovpn file.`)),
            actionsHtml: `
              ${(!curProv || !isProvConfigured) ? `
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-core', '#set-PROVIDER')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 7px 14px;">
                  🧭 Choose VPN Provider
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.openProviderComparisonModal && window.openProviderComparisonModal()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 12px; padding: 7px 12px;">
                  🎁 Compare ${getAutomatedProviderIds().length} Providers &amp; Deals
                </button>
              ` : (!isCustomMode ? `
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-vault')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 7px 14px;">
                  🔑 Enter ${escapeHtml(provMeta?.name || curProv.toUpperCase())} ${supportsTok ? `Key / ${escapeHtml(provMeta?.authSecretLabel || 'Token')}` : 'Private Key'}
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-core', '#set-PROVIDER')" style="color: var(--text-main); font-weight: 700; font-size: 12px; padding: 7px 12px;">
                  🔄 Switch Provider
                </button>
              ` : `
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-core', '#set-PROVIDER')" style="color: var(--text-main); font-weight: 700; font-size: 12px; padding: 7px 12px;">
                  🔄 Switch Provider
                </button>
              `)}
              <button type="button" class="hud-toggle-btn" onclick="window.navigate('configs')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 12px; padding: 7px 14px;">
                📁 Upload Work / Custom .conf or .ovpn
              </button>
            `
          });
        }
        if (needsOvpnEngine) {
          const freeMb = Number(st.flash_free_mb || state.ovpn?.flash_free_mb || 32);
          items.push({
            id: 'chk-ovpn-engine',
            icon: '🛡️',
            title: `Install OpenVPN® Engine (~450 KB) for Your Uploaded .ovpn Profile (${ovpnConfCount} file${ovpnConfCount === 1 ? '' : 's'})`,
            desc: `You have ${ovpnConfCount} OpenVPN® (.ovpn) profile${ovpnConfCount === 1 ? '' : 's'} uploaded, but openvpn-openssl + kmod-tun is not installed yet (${freeMb} MB flash free).`,
            actionsHtml: `
              <button type="button" class="hud-toggle-btn" onclick="window.manageOvpnPkg('install')" style="background: var(--status-amber); color: #040914; font-weight: 800; font-size: 12px; padding: 7px 14px;">
                📦 1-Click Install OpenVPN® Engine (~450 KB)
              </button>
            `
          });
        }
        if (!hasGateOrReady && !st.connected && !st.wg_server_active) {
          const usingConfs = isCustomMode || (totalConfCount > 0 && !hasVaultCreds);
          const chkDraft = state._checklistDefaultsDraft || {};
          const ksLive = (st.kill_switch_configured !== undefined ? (st.kill_switch_configured !== false) : (st.kill_switch !== false)) ? 'on' : 'off';
          const apLive = (st.autopilot_enabled !== false) ? '1' : '0';
          const bootLive = (st.auto_connect !== false) ? '1' : '0';
          const clkLive = String(st.clock_sync_mode || 'auto_https');
          const curGateLive = usingConfs ? 'custom' : String(st.gate_select || 'pool');
          const curGroupLive = String(st.server_group || 'standard').toLowerCase();
          const ksVal = chkDraft.KILL_SWITCH !== undefined ? chkDraft.KILL_SWITCH : ksLive;
          const apVal = chkDraft.AUTOPILOT !== undefined ? chkDraft.AUTOPILOT : apLive;
          const bootVal = chkDraft.AUTO_CONNECT !== undefined ? chkDraft.AUTO_CONNECT : bootLive;
          const clkVal = chkDraft.CLOCK_SYNC_MODE !== undefined ? chkDraft.CLOCK_SYNC_MODE : clkLive;
          const curGateMode = chkDraft.GATE_SELECT !== undefined ? chkDraft.GATE_SELECT : curGateLive;
          const curGroup = chkDraft.SERVER_GROUP !== undefined ? chkDraft.SERVER_GROUP : curGroupLive;
          const chkDirtyCount = _getChecklistDraftChanges().length;
          const canPool = !usingConfs && providerSupportsPools(curProv || 'nordvpn') && curGroup === 'standard';
          const groupOptions = (provMeta && Array.isArray(provMeta.groups) && provMeta.groups.length)
            ? provMeta.groups
            : (getProviderMeta('nordvpn')?.groups || [['standard', 'Standard (Fastest)']]);
          items.push({
            id: 'chk-security-defaults',
            icon: '🛡️',
            fullWidthControls: true,
            title: 'Verify Core Security, Router Boot Auto-Connect &amp; Clock Drift Defaults',
            desc: 'Pre-configured for zero-leak security and unattended recovery. Stage any changes below and click Apply Defaults:',
            actionsHtml: `
              <div class="grid-2" style="width: 100%; gap: 10px; margin-top: 6px;">
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-killswitch" style="font-size: 11px; margin-bottom: 3px;">🔒 Cabin Seal (Firewall Kill Switch)</label>
                  <select id="chk-sel-killswitch" data-initial-val="${escapeHtml(ksLive)}" class="cockpit-select${ksVal !== ksLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" onchange="window.stageChecklistDefault('KILL_SWITCH', this.value, this)">
                    <option value="on" ${ksVal === 'on' ? 'selected' : ''}>🟢 STRICT — Leaks Blocked (Recommended)</option>
                    <option value="off" ${ksVal === 'off' ? 'selected' : ''}>🔴 OFF — Permissive WAN Fallback</option>
                  </select>
                </div>
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-autopilot" style="font-size: 11px; margin-bottom: 3px;">✈️ Autopilot Self-Healing</label>
                  <select id="chk-sel-autopilot" data-initial-val="${escapeHtml(apLive)}" class="cockpit-select${apVal !== apLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" onchange="window.stageChecklistDefault('AUTOPILOT', this.value, this)">
                    <option value="1" ${apVal === '1' ? 'selected' : ''}>🟢 ON — Every 5m Self-Healing (Recommended)</option>
                    <option value="0" ${apVal === '0' ? 'selected' : ''}>⚪ OFF — Manual Failover Only</option>
                  </select>
                </div>
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-autoconnect" style="font-size: 11px; margin-bottom: 3px;">🔄 On Router Boot-Up (AUTO_CONNECT)</label>
                  <select id="chk-sel-autoconnect" data-initial-val="${escapeHtml(bootLive)}" class="cockpit-select${bootVal !== bootLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" onchange="window.stageChecklistDefault('AUTO_CONNECT', this.value, this)">
                    <option value="1" ${bootVal === '1' ? 'selected' : ''}>🟢 Auto-Connect VPN on Boot (Recommended)</option>
                    <option value="0" ${bootVal === '0' ? 'selected' : ''}>⚪ Manual Connect Only After Reboot</option>
                  </select>
                </div>
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-clocksync" style="font-size: 11px; margin-bottom: 3px;">🕒 Boot &amp; Runtime Clock Drift Sync</label>
                  <select id="chk-sel-clocksync" data-initial-val="${escapeHtml(clkLive)}" class="cockpit-select${clkVal !== clkLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" onchange="window.stageChecklistDefault('CLOCK_SYNC_MODE', this.value, this)">
                    <option value="auto_https" ${clkVal === 'auto_https' ? 'selected' : ''}>🟢 Auto HTTPS/NTP Clock Drift Fix (Recommended)</option>
                    <option value="ntp_only" ${clkVal === 'ntp_only' ? 'selected' : ''}>🟡 Standard OpenWrt® NTP Only (sysntpd)</option>
                    <option value="off" ${clkVal === 'off' ? 'selected' : ''}>⚪ Off (Manual Clock Management)</option>
                  </select>
                </div>
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-gatemode" style="font-size: 11px; margin-bottom: 3px;">🌐 Gate Select Mode</label>
                  <select id="chk-sel-gatemode" data-initial-val="${escapeHtml(curGateLive)}" class="cockpit-select${curGateMode !== curGateLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" ${usingConfs ? 'disabled' : ''} onchange="window.stageChecklistDefault('GATE_SELECT', this.value, this)">
                    ${usingConfs
                      ? `<option value="custom" selected>🔒 Locked (Static .conf / .ovpn Profile)</option>`
                      : `
                        ${canPool ? `<option value="pool" ${curGateMode === 'pool' ? 'selected' : ''}>🌐 Provider Pool (City/Country)</option>` : ''}
                        <option value="server" ${curGateMode === 'server' || (!canPool && curGateMode === 'pool') ? 'selected' : ''}>⚡ Fastest Server (Standalone)</option>
                        <option value="manual" ${curGateMode === 'manual' ? 'selected' : ''}>${canPool ? '🎯 Manual (Pick Pool or Server)' : '🎯 Manual (Pick Server)'}</option>
                        ${curGroup === 'dedicated' || curGateMode === 'dedicated' ? `<option value="dedicated" ${curGateMode === 'dedicated' ? 'selected' : ''}>🔒 Dedicated IP</option>` : ''}
                      `}
                  </select>
                </div>
                <div class="form-group u-mb-0" >
                  <label class="form-label" for="chk-sel-servergroup" style="font-size: 11px; margin-bottom: 3px;">🛡️ Server Specialty Group</label>
                  <select id="chk-sel-servergroup" data-initial-val="${escapeHtml(curGroupLive)}" class="cockpit-select${curGroup !== curGroupLive ? ' input-unsaved' : ''}" style="width: 100%; font-size: 12px; padding: 5px 8px;" ${usingConfs ? 'disabled' : ''} onchange="window.stageChecklistDefault('SERVER_GROUP', this.value, this)">
                    ${usingConfs
                      ? `<option value="standard" selected>🔒 Locked (Static Profile)</option>`
                      : groupOptions.map(([gKey, gLbl]) => `<option value="${escapeHtml(gKey)}" ${curGroup === gKey ? 'selected' : ''}>${escapeHtml(gLbl)}</option>`).join('')}
                  </select>
                </div>
              </div>
              <div id="chk-defaults-action-bar" style="display: ${chkDirtyCount > 0 ? 'flex' : 'none'}; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; width: 100%; margin-top: 10px; padding: 8px 12px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.1); border: 1px solid rgba(0, 180, 216, 0.4);">
                <span id="chk-defaults-status" style="font-size: 12px; font-weight: 700; color: var(--accent-cyan);">🔵 ${chkDirtyCount} unsaved default change${chkDirtyCount === 1 ? '' : 's'}</span>
                <div style="display: flex; gap: 8px; flex-wrap: wrap;">
                  <button type="button" id="btn-chk-reset-defaults" class="hud-toggle-btn btn-xs" onclick="window.resetChecklistDefaultsDraft()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 700; padding: 6px 12px;">✕ Reset</button>
                  <button type="button" id="btn-chk-apply-defaults" class="hud-toggle-btn btn-xs" onclick="window.applyChecklistDefaultsBatch()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 14px;">✓ Apply Defaults (${chkDirtyCount})</button>
                </div>
              </div>
            `
          });

          const stepLocked = !hasAnyCredsOrConfs;
          items.push({
            id: 'chk-gate',
            icon: stepLocked ? '🔒' : (usingConfs ? '📁' : '🌐'),
            locked: stepLocked,
            title: usingConfs
              ? `🔒 Provider City &amp; Pool API Automation Locked — Activate Uploaded Profile (${totalConfCount} staged) or Keep Ready`
              : `Select Initial Destination City / Gate &amp; Connect Tunnel`,
            desc: stepLocked
              ? 'Waiting for Step 1: Please choose a VPN provider and add your key/token (or upload a Work / Custom .conf or .ovpn file) before selecting a destination gate and connecting.'
              : (usingConfs
                ? 'Because you are using a static .conf / .ovpn configuration file, provider city/pool API lookup is locked. Launch your uploaded profile now, or click "Keep Staged for On-Demand Use".'
                : 'Choose a destination city (or City/Country Pool gateway) to launch your encrypted tunnel (or keep staged for on-demand connection).'),
            actionsHtml: stepLocked ? `
              <span class="badge-neutral" style="font-size: 11px; padding: 6px 12px; color: var(--text-dim);">🔒 Complete Step 1 First</span>
              <button type="button" class="hud-toggle-btn" disabled style="opacity: 0.45; cursor: not-allowed; font-weight: 800; font-size: 12px; padding: 7px 14px;">
                🌐 Pick Destination Gate &amp; Connect
              </button>
            ` : (usingConfs ? `
              <button type="button" class="hud-toggle-btn" onclick="window.navigate('configs')" style="background: var(--status-emerald); color: #040914; font-weight: 800; font-size: 12px; padding: 7px 14px;">
                🛫 Select &amp; Connect Profile (.conf / .ovpn)
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.completeFirstFlightChecklist && window.completeFirstFlightChecklist()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 12px; padding: 7px 14px;">
                ✓ Keep Staged for On-Demand Use
              </button>
            ` : `
              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('servers-gate')" style="background: var(--status-emerald); color: #040914; font-weight: 800; font-size: 12px; padding: 7px 14px;">
                🌐 Pick Destination Gate &amp; Connect
              </button>
              <button type="button" class="hud-toggle-btn" onclick="window.completeFirstFlightChecklist && window.completeFirstFlightChecklist()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 12px; padding: 7px 14px;">
                ✓ Keep Staged for On-Demand Use
              </button>
            `)
          });
        }

        if (items.length === 0) return '';
        return `
          <div id="cockpit-first-flight-checklist" class="card" style="margin-bottom: 24px; padding: 18px 22px; background: rgba(0, 180, 216, 0.08); border: 1.5px solid var(--accent-cyan); border-radius: var(--radius-md);">
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap; margin-bottom: 14px;">
              <div>
                <div style="font-size: 16px; font-weight: 800; color: var(--accent-cyan); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                  <span>✈️</span> First-Flight Setup Checklist
                  <span class="badge-warn" style="font-size: 11px;">${items.length} ${items.length === 1 ? 'ITEM' : 'ITEMS'} REMAINING</span>
                </div>
                <div class="u-card-sub-mt3">
                  Each item below automatically drops off this list as soon as you complete it — or click <strong>Launch 3-Step First-Flight Wizard</strong> for guided step-by-step onboarding.
                </div>
              </div>
              <button id="btn-cockpit-first-flight" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 18px; font-size: 12.5px; white-space: nowrap;">
                🚀 Launch 3-Step First-Flight Wizard
              </button>
            </div>

            <div style="display: flex; flex-direction: column; gap: 10px;">
              ${provAdvisoryHtml}
              ${items.map((it, idx) => `
                <div id="${escapeHtml(it.id)}" class="card" style="padding: 12px 16px; background: var(--bg-surface-recessed); border-left: 3px solid ${it.locked ? 'var(--border-subtle)' : 'var(--accent-cyan)'}; display: flex; ${it.fullWidthControls ? 'flex-direction: column; align-items: stretch;' : 'justify-content: space-between; align-items: center;'} gap: 10px; flex-wrap: wrap; ${it.locked ? 'opacity: 0.58;' : ''}">
                  <div style="${it.fullWidthControls ? 'width: 100%;' : 'flex: 1 1 320px;'}">
                    <div style="font-weight: 800; font-size: 13.5px; color: ${it.locked ? 'var(--text-muted)' : 'var(--text-main)'};">${idx + 1}. ${it.icon} ${it.title}</div>
                    <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 3px; line-height: 1.45;">${it.desc}</div>
                  </div>
                  <div style="display: flex; gap: 8px; flex-wrap: wrap; align-items: center; ${it.fullWidthControls ? 'width: 100%;' : ''}">
                    ${it.actionsHtml}
                  </div>
                </div>
              `).join('')}
            </div>

            <div style="margin-top: 12px; padding-top: 10px; border-top: 1px solid rgba(255, 255, 255, 0.08); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; font-size: 11.5px; color: var(--text-muted);">
              <span>💡 <strong>Inbound Server or Backup Restore?</strong> You can also restore an existing snapshot or run WGOPilot™ as an Inbound Home VPN Server.</span>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.navigate('backup')" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);">💾 Restore Backup Snapshot</button>
                <button type="button" class="hud-toggle-btn" onclick="window.navigate('server-mode')" style="font-size: 11px; padding: 4px 10px; color: var(--text-main);">🛩️ Open Inbound Server Hangar</button>
              </div>
            </div>
          </div>
        `;
      })()}

      ${(() => {
        if (!state.status?._telemetryHydrated) return '';
        const isKsStrict = Boolean(state.status.kill_switch || state.status.killswitch);
        const pu = Number(state.status.paused_until || 0);
        const nowSec = Math.floor(Date.now() / 1000);
        const hasRem = state.status.paused_remaining !== undefined && state.status.paused_remaining !== null;
        const remSec = hasRem ? Number(state.status.paused_remaining) : (pu > nowSec ? (pu - nowSec) : 0);
        const isPaused = Boolean(state.status.paused || remSec > 0);
        if (!isConn && !isPaused && isKsStrict) {
          return renderCabinSealLockBanner();
        }
        return '';
      })()}

      ${(() => {
        const nowSec = Math.floor(Date.now() / 1000);
        const cpActive = Boolean(state.status?.captive_portal_active || state.settings?.captive_portal_active);
        if (!cpActive) {
          state._captivePortalUntil = 0;
          return '';
        }
        const rawCpUntil = Number(state.status?.captive_portal_until || state.status?.paused_until || 0);
        const rawCpRem = (state.status?.captive_portal_remaining !== undefined && state.status?.captive_portal_remaining !== null)
          ? Number(state.status.captive_portal_remaining)
          : ((state.status?.paused_remaining !== undefined && state.status?.paused_remaining !== null) ? Number(state.status.paused_remaining) : 0);
        const cpUntil = rawCpUntil > nowSec ? rawCpUntil : (rawCpRem > 0 ? (nowSec + rawCpRem) : (state._captivePortalUntil > nowSec ? state._captivePortalUntil : (nowSec + 300)));
        state._captivePortalUntil = cpUntil;
        const cpRemSec = Math.max(0, cpUntil - nowSec);
        const cpMmSs = `${String(Math.floor(cpRemSec / 60)).padStart(2, '0')}:${String(Math.floor(cpRemSec % 60)).padStart(2, '0')}`;
        return `
          <div id="cockpit-captive-portal-banner" class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(245, 158, 11, 0.14); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div>
              <div style="font-size: 14.5px; font-weight: 800; color: var(--status-amber);">🏨 Captive Portal Assist Active — ⏱️ Auto-Seals VPN &amp; Kill Switch in <span data-countdown-until="${cpUntil}" style="font-family: var(--font-mono);">${cpMmSs}</span></div>
              <div class="u-text-sm-main-mt3">VPN tunnel and Cabin Seal (Kill Switch) are temporarily unsealed so you can complete hotel, airport, or cafe Wi-Fi login. Click <strong>Re-Seal VPN &amp; Kill Switch Now</strong> as soon as you sign in.</div>
            </div>
            <div class="u-flex-wrap-gap8">
              <button type="button" class="hud-toggle-btn" onclick="window.toggleCaptivePortalAssistUI('stop')" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 16px;">🔒 Re-Seal VPN &amp; Kill Switch Now</button>
            </div>
          </div>
        `;
      })()}

      ${(() => {
        const cpActive = Boolean(state.status?.captive_portal_active || state.settings?.captive_portal_active);
        if (cpActive) return '';
        const pu = Number(state.status.paused_until || 0);
        const nowSec = Math.floor(Date.now() / 1000);
        const hasRem = state.status.paused_remaining !== undefined && state.status.paused_remaining !== null;
        const remSec = hasRem ? Number(state.status.paused_remaining) : (pu > nowSec ? (pu - nowSec) : 0);
        if (remSec > 0) {
          const remMin = Math.max(1, Math.ceil(remSec / 60));
          const pauseUntil = pu > nowSec ? pu : (nowSec + remSec);
          const pauseMmSs = `${String(Math.floor(remSec / 60)).padStart(2, '0')}:${String(Math.floor(remSec % 60)).padStart(2, '0')}`;
          return `
            <div class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(245, 158, 11, 0.12); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
              <div>
                <div style="font-size: 14.5px; font-weight: 800; color: var(--status-amber);">⏸️ VPN Tunnel Temporarily Paused — Auto-Resumes in <span data-countdown-until="${pauseUntil}" style="font-family: var(--font-mono);">${pauseMmSs}</span> (~${remMin} min)</div>
                <div class="u-text-sm-main-mt3">WGOPilot™ will automatically reconnect your encrypted VPN tunnel when the timer finishes. Need a single website or device to bypass VPN permanently? Use <strong>Split-Tunneling</strong> instead.</div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('split-domains')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Open Split-Tunneling (Websites, LAN Devices &amp; Presets) in place without leaving this screen">🔀 Open Split-Tunneling</button>
                <button type="button" class="hud-toggle-btn" onclick="window.triggerPauseVpn(0)" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 16px;">▶️ Resume VPN Now</button>
              </div>
            </div>
          `;
        }
        return '';
      })()}
      ${(() => {
        const flashPct = Number(state.status?.flash_used_pct || 0);
        const ramPct = Number(state.status?.ram_used_pct || 0);
        if (flashPct >= 85 || ramPct >= 85) {
          const isFlashHigh = flashPct >= 85;
          const isRamHigh = ramPct >= 85;
          const metricLabel = isFlashHigh && isRamHigh
            ? `Flash Storage ${flashPct}% & RAM ${ramPct}% Full`
            : (isFlashHigh ? `Flash Storage ${flashPct}% Full (${state.status?.flash_free_mb || 0} MB free)` : `Router RAM ${ramPct}% Full`);
          return `
            <div id="cockpit-resource-health-banner" class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(245, 158, 11, 0.12); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
              <div>
                <div style="font-size: 14px; font-weight: 800; color: var(--status-amber);">⚠️ Router Resource Health Notice: ${escapeHtml(metricLabel)}</div>
                <div class="u-text-sm-main-mt3">Freeing temporary diagnostic reports or old backup archives keeps your router's flash storage and RAM responsive.</div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-report-cleanup')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Clean temporary diagnostic reports and caches in /tmp RAM">🧹 Clean Temp &amp; Reports</button>
                <button type="button" class="hud-toggle-btn btn-warning" onclick="window.openCardPopup('backup-main')" title="Manage or prune configuration backup archives in ${escapeHtml(COCKPIT_DEFAULTS.PATHS.BACKUPS)}">💾 Manage Backups</button>
              </div>
            </div>
          `;
        }
        return '';
      })()}
      ${(() => {
        if (state.status?.boot_deadman_active) {
          const remMin = Math.max(1, Math.ceil((Number(state.status.boot_deadman_remaining) || 0) / 60));
          return `
            <div id="cockpit-boot-deadman-banner" class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(239, 68, 68, 0.14); border: 1.5px solid var(--status-coral); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
              <div>
                <div style="font-size: 14.5px; font-weight: 800; color: var(--status-coral);">⏳ Cold Boot Dead-Man Guard Active (${remMin}m remaining) — Authenticate to confirm router custody</div>
                <div class="u-text-sm-main-mt3">Cold Boot Dead-Man Timer is counting down after power-on. Click <strong>Confirm Router Custody Now</strong> to disarm the timer immediately, or open <strong>Boot Guard Settings</strong>.</div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" data-action="confirm-boot-custody" style="background: var(--status-emerald); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 16px;">✅ Confirm Router Custody Now</button>
                <button type="button" class="hud-toggle-btn" onclick="window.WGOPilotApp.openCardPopup('settings-card-stealth')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px;">⚙️ Boot Guard Settings</button>
              </div>
            </div>
          `;
        }
        return '';
      })()}
      ${(() => {
        const dca = state.status?.data_cap_alert;
        if (dca && dca.active) {
          return `
            <div id="cockpit-data-cap-alert-banner" class="card" style="margin-bottom: 20px; padding: 14px 20px; background: rgba(245, 158, 11, 0.14); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
              <div>
                <div style="font-size: 14.5px; font-weight: 800; color: var(--status-amber);">📶 Monthly VPN Data Cap Alert: ${escapeHtml(String(dca.used_gb || '0'))} GB / ${escapeHtml(String(dca.cap_gb || '0'))} GB (${Number(dca.pct || 0)}%) used</div>
                <div class="u-text-sm-main-mt3">Your monthly VPN transfer threshold has been reached. Review your usage ledger or adjust your monthly data cap threshold.</div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('diag-usage')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;">📊 View Data Usage Ledger</button>
                <button type="button" class="hud-toggle-btn" data-action="dismiss-data-cap-alert" style="color: var(--text-muted); font-weight: 600;">✕ Dismiss</button>
              </div>
            </div>
          `;
        }
        return '';
      })()}

      <div id="cockpit-flight-deck" data-card-id="cockpit-flight-deck" class="card" style="margin-bottom: 24px;">
        <div class="card-header" role="button" tabindex="0" style="cursor: pointer;" onclick="window.toggleCard('cockpit-flight-deck')">
          <div>
            <div class="card-title"><span>🧭</span> Active Flight Deck &amp; Quick Controls <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('cockpit-flight-deck')" title="Learn about Active Flight Deck &amp; Quick Controls">ℹ️ Help</button> ${renderRelatedMenuBtn('cockpit-flight-deck')}</div>
            <div class="u-card-sub">Live tunnel telemetry, gateway routing details, 1-click flight mode presets, and quick avionics controls</div>
          </div>
          <div class="u-flex-center-wrap" onclick="event.stopPropagation()">
            <button type="button" class="hud-toggle-btn" onclick="window.openKeyboardShortcutsModal()" style="font-size: 11px; padding: 4px 8px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);" title="View Keyboard Shortcuts &amp; Hotkeys (or press ? / Ctrl+/)">⌨️ Shortcuts</button>
            ${(() => {
              const cpActive = Boolean(state.status?.captive_portal_active || state.settings?.captive_portal_active);
              return cpActive ? `
                <button type="button" id="btn-cockpit-portal-assist" class="hud-toggle-btn" onclick="window.toggleCaptivePortalAssistUI('stop')" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); font-weight: 700; font-size: 11px; padding: 4px 10px;" title="Captive Portal Assist active (Kill Switch & VPN paused). Click to re-seal VPN & Kill Switch now.">
                  🔒 Re-Seal VPN Now
                </button>
              ` : '';
            })()}
            <span class="${isConn ? 'badge-pass' : 'badge-neutral'}">${isConn ? '🟢 TUNNEL ACTIVE' : '⚪ STANDBY'}</span>
            <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="window.toggleCard('cockpit-flight-deck')">
              ${isCardOpen('cockpit-flight-deck', true) ? '▲ Collapse' : '▼ Expand'}
            </button>
          </div>
        </div>
        ${isCardOpen('cockpit-flight-deck', true) ? `
        <div class="grid-2">
        <!-- Card 1: Active Gateway Details with CLI Aviation Terminology -->
        <div id="cockpit-gateway" data-card-id="cockpit-gateway" class="card" style="margin-bottom: 0; background: var(--bg-surface-recessed);">
          <div class="card-header" style="flex-wrap: wrap; gap: 8px;">
            <div>
              <div class="card-title"><span>✈️</span> Active Gateway Details <button class="card-help-btn" onclick="window.showHelpModal('cockpit-gateway')" title="Learn about Active Gateway Details">ℹ️ Help</button> ${renderRelatedMenuBtn('cockpit-gateway')}</div>
              <div class="u-card-sub">Current VPN provider, city destination, endpoint IP, handshake status, and public exit IP</div>
            </div>
            <div style="display: flex; gap: 6px; flex-wrap: wrap; align-items: center;">
              <button id="btn-pause-vpn" type="button" class="hud-toggle-btn" onclick="window.openPauseVpnModal()" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.4); font-weight: 700;" title="Temporarily pause VPN or enable Hotel / Airport Wi-Fi Captive Portal Assist (5m / 15m auto-resume)">⏸️ Pause / Hotel Wi-Fi</button>
              ${canRotateIp ? `<button id="btn-rotate-ip" type="button" class="hud-toggle-btn" onclick="window.rotateCockpitIpUI()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="${escapeHtml(rotateIpTitle)}">🔄 Rotate VPN IP</button>` : ''}
              <button id="btn-switch-gate" class="hud-toggle-btn" onclick="window.navigateGateOrConfigs()" title="Open Select Destination (or Config Files) to choose a VPN city or server">🌐 Select Destination</button>
            </div>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Active VPN Provider or Static Profile Engine routing your outbound internet traffic">
              <span class="u-block">Flying with</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Active VPN provider or static profile engine</span>
            </span>
            <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap; justify-content: flex-end;">
              <button id="card-val-provider" class="hud-toggle-btn" onclick="window.openCardPopup('settings-core', '#set-PROVIDER')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="Active VPN Provider — Click to switch provider or core tunnel settings">${escapeHtml(provDisp)}</button>
              ${isPendingProvSwitch ? (window.renderProviderContextBadge?.(cfgProv, { compact: true, actionVerb: 'Configured' }) || '') : ''}
            </div>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Geographic VPN Server City/Country (or Direct ISP WAN when disconnected)">
              <span class="u-block">Destination</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Geographic VPN city and country</span>
            </span>
            <button id="card-val-destination" class="hud-toggle-btn" onclick="window.navigateGateOrConfigs()" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="Geographic VPN Server City/Country — Click to select Destination Server or Config Profile">${escapeHtml(locDisp)}</button>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Remote VPN Server Hostname or Endpoint IP:Port where your encrypted tunnel terminates">
              <span class="u-block">Gate (Endpoint)</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Remote VPN server hostname or endpoint IP</span>
            </span>
            <div class="u-flex-center-wrap" style="gap: 6px; justify-content: flex-end; min-width: 0; max-width: 100%;">
              <button id="card-val-gate" class="hud-toggle-btn" onclick="window.navigateGateOrConfigs()" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono); max-width: 100%; overflow: hidden; text-overflow: ellipsis;" title="Remote VPN Server Endpoint${escapeHtml(gateTitleSuffix)} — Click to change Destination Gate or Config Profile">${escapeHtml(gateDisp)}</button>
              <button id="card-btn-copy-gate" type="button" class="hud-toggle-btn btn-xs" onclick="const ep=String(window.state?.status?.endpoint||'').trim().replace(/:\\d+$/,'').replace(/^\\[(.+)\\]$/,'$1'); if(ep){ window.copyTextToClipboard?.(ep, 'Endpoint IP copied to clipboard', this); }" title="${(isConn && cleanEp) ? `Copy Endpoint IP (${escapeHtml(cleanEp)})` : 'Copy Endpoint IP'}" aria-label="Copy Endpoint IP" style="padding: 4px 8px; font-size: 11px;${(isConn && cleanEp) ? '' : ' display: none;'}">📋</button>
            </div>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Encrypted VPN Tunnel Status &amp; Handshake Age (Clear = active traffic flowing, Idle = disconnected)">
              <span class="u-block">VPN Tunnel (Runway)</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Encrypted tunnel status and handshake age</span>
            </span>
            <button id="card-val-runway" class="hud-toggle-btn" onclick="window.openCardPopup('speedtest-main')" style="font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="VPN Tunnel Status &amp; Handshake Age — Click to open Speedometer &amp; Latency Benchmark in place">
              ${isConn ? (state.status.ovpn_active ? `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (OpenVPN® ${escapeHtml(state.status.interface || 'tun_ovpn')})</span>` : `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (Handshake ${escapeHtml(String(state.status.handshake_age_seconds ?? 0))}s)</span>`) : '<span style="color: var(--text-dim); font-weight:700;">⚪ Idle (Disconnected)</span>'}
            </button>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Physical ISP Internet Uplink Status (your router's underlying broadband, fiber, or cellular WAN connection)">
              <span class="u-block">ISP Internet (WAN)</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Underlying physical ISP internet uplink status</span>
            </span>
            <button id="card-val-skies" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network', '#set-WAN_GW')" style="font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="Physical ISP WAN Uplink Status — Click to configure WAN/LAN Topology in place">
              ${state.status?.wan_online === false
                ? `<span style="color: var(--danger, var(--status-coral)); font-weight: 700;">🔴 Offline (Check ISP WAN)</span>`
                : ((!isConn && (state.status.kill_switch || state.status.killswitch))
                    ? `<span class="badge badge-warn" style="font-weight: 700;">🔒 Sealed by Cabin Seal (No Leaks)</span>`
                    : `<span style="color: var(--status-emerald); font-weight:700;">🟢 Clear (Native WAN)</span>`)}
            </button>
          </div>
          ${state.isHudCollapsed ? `
          <div class="card-row">
            <span class="card-row-label" title="Firewall Kill Switch — When STRICT, blocks all LAN-to-WAN internet traffic if the VPN tunnel drops so your real IP never leaks">
              <span class="u-block">Kill Switch (Cabin Seal)</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Blocks unencrypted LAN traffic if the tunnel drops</span>
            </span>
            ${(() => {
              const ksLive = Boolean(state.status.kill_switch);
              const ksCfg = state.status.kill_switch_configured !== undefined ? (state.status.kill_switch_configured !== false) : ksLive;
              const ksPaused = ksCfg && !ksLive;
              return `<span id="card-val-ks" class="badge ${ksLive ? 'badge-pass' : 'badge-warn'}" style="font-weight: 700; font-size: 11px; font-family: var(--font-mono);" title="Cabin Seal (Firewall Kill Switch) status (toggle in Quick Flight Controls &amp; Avionics)">
                ${ksLive ? '🟢 STRICT (Leaks Blocked)' : (ksPaused ? '🟠 OFF (Paused)' : '🟠 OFF (Open)')}
              </span>`;
            })()}
          </div>` : ''}
          <div class="card-row">
            <span class="card-row-label" title="${isConn ? 'Encrypted VPN Exit IPv4 address visible to websites and services on the internet' : 'Direct ISP / WAN IPv4 address visible to websites and services on the internet'}">
              <span class="u-block">${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'}</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">${isConn ? 'Encrypted VPN IPv4 address visible to websites' : 'Direct ISP WAN IPv4 address visible to websites'}</span>
            </span>
            <div class="u-flex-center-wrap" style="gap: 6px; justify-content: flex-end;">
              <button id="card-val-ip" class="hud-toggle-btn" onclick="window.openCardPopup('leak-audit')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'} — Click to run 5-Vector Security &amp; Leak Audit in place">${escapeHtml(state.status.external_ip || 'Unavailable')}</button>
              <button id="card-btn-copy-ip" type="button" class="hud-toggle-btn btn-xs" onclick="const ip=String(window.state?.status?.external_ip||'').trim(); const lbl=window.state?.status?.connected ? 'VPN Exit IP' : 'ISP / WAN IP'; if(ip && ip!=='Unavailable'){ window.copyTextToClipboard?.(ip, lbl + ' copied to clipboard', this); }" title="Copy ${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'}" aria-label="Copy ${isConn ? 'VPN Exit IP' : 'ISP / WAN IP'}" style="padding: 4px 8px; font-size: 11px;${(state.status.external_ip && state.status.external_ip !== 'Unavailable') ? '' : ' display: none;'}">📋</button>
            </div>
          </div>
          <div class="card-row">
            <span class="card-row-label" title="Protocol Engine Network Interface (${escapeHtml(state.status.interface || state.settings?.interface || COCKPIT_DEFAULTS.INTERFACE)}) &amp; Internal Tunnel IP assigned to this router">
              <span class="u-block">Interface / Assigned IP</span>
              <span style="font-size: 11px; color: var(--text-dim); font-weight: 400; display:block;">Kernel tunnel interface and internal VPN IPv4</span>
            </span>
            <button id="card-val-assigned" class="hud-toggle-btn" onclick="window.openCardPopup('settings-advanced', '#adv-row-interface-ip')" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 4px 10px; font-family: var(--font-mono);" title="Active Protocol Engine Interface &amp; Internal Tunnel IPv4 — Click to inspect Interface &amp; Assigned IP in place">${escapeHtml(state.status.interface || state.settings?.interface || COCKPIT_DEFAULTS.INTERFACE)} (${escapeHtml(isConn ? (state.status.internal_ip || 'Assigned') : 'Unassigned')})</button>
          </div>
        </div>

        <!-- Card 2: Quick Flight Controls & Avionics -->
        <div id="cockpit-controls" data-card-id="cockpit-controls" class="card" style="margin-bottom: 0; background: var(--bg-surface-recessed);">
          <div class="card-header">
            <div>
              <div class="card-title"><span>⚡</span> Quick Flight Controls &amp; Avionics <button class="card-help-btn" onclick="window.showHelpModal('cockpit-controls')" title="Learn about Quick Flight Controls &amp; Avionics">ℹ️ Help</button> ${renderRelatedMenuBtn('cockpit-controls')}</div>
              <div class="u-card-sub">1-click flight mode presets, daily split-tunnel &amp; audit shortcuts, Autopilot failover, DNS shield, and avionics</div>
            </div>
          </div>
          <div class="card-row" style="margin-top: 0; padding-top: 4px; padding-bottom: 10px; border-bottom: 1px solid var(--border-subtle); flex-direction: column; align-items: stretch; gap: 6px;">
            ${(() => {
              const rawPreset = String(state.status?.flight_preset || state.settings?.flight_preset || 'wholehome').toLowerCase();
              const normPreset = (rawPreset === 'standard' || !rawPreset) ? 'wholehome' : rawPreset;
              const flightPresets = [
                ['streaming', '📺 4K UHD Media & IPTV'],
                ['gaming', '🎮 Gaming & Video Calls'],
                ['p2p', '🧲 P2P & Torrenting'],
                ['privacy', '🛡️ Maximum Privacy'],
                ['wholehome', '🏠 Whole-Home & Work']
              ];
              const activePresetObj = flightPresets.find(([k]) => k === normPreset);
              const activePresetDisp = activePresetObj ? activePresetObj[1] : rawPreset;
              return `
            <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 6px;">
              <span class="card-row-label" style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 800;">🚀 1-Click Flight Mode Presets</span>
              <span style="font-size: 10.5px; color: var(--text-dim); font-family: var(--font-mono);">Active: ${escapeHtml(activePresetDisp)}</span>
            </div>
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(145px, 1fr)); gap: 6px;">
              ${flightPresets.map(([pKey, pLabel]) => {
                const isCur = normPreset === pKey || (pKey === 'wholehome' && rawPreset === 'standard');
                return `
                  <button type="button" class="hud-toggle-btn" onclick="window.applySetting('FLIGHT_PRESET', '${pKey}')" style="justify-content: center; font-size: 11.5px; font-weight: 700; padding: 6px 8px; ${isCur ? 'background: rgba(0, 180, 216, 0.2); border-color: var(--accent-cyan); color: var(--accent-cyan); font-weight: 800;' : 'color: var(--text-muted);'}">
                    ${pLabel}
                  </button>
                `;
              }).join('')}
            </div>`;
            })()}
          </div>
          <div class="card-row" style="margin-top: 8px; padding-bottom: 10px; border-bottom: 1px solid var(--border-subtle); display: grid; grid-template-columns: repeat(auto-fit, minmax(135px, 1fr)); gap: 7px;">
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700;" onclick="window.openCardPopup('split-devices')" title="Bypass VPN for specific LAN devices (TVs, consoles, PCs) right here">
              📱 Device Split-Tunnel
            </button>
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700;" onclick="window.openCardPopup('split-presets')" title="Bypass VPN for streaming, banking, or gaming apps with 1-Click App Presets">
              🌳 App &amp; Domain Presets
            </button>
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700; color: var(--accent-cyan);" onclick="window.openCardPopup('leak-audit')" title="Run 5-Vector Security &amp; Leak Audit in place">
              🛡️ Security &amp; Leak Audit
            </button>
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700; color: var(--accent-cyan);" onclick="window.openCardPopup('speedtest-main')" title="Run live download/upload speed benchmark in place">
              ⚡ Speedometer
            </button>
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700;" onclick="window.openCardPopup('maint-autopilot')" title="Configure Autopilot &amp; Warm Standby failover in place">
              ✈️ Autopilot &amp; Warm Standby
            </button>
            <button class="hud-toggle-btn" style="justify-content: center; padding: 8px 10px; font-size: 11.5px; font-weight: 700; color: var(--status-emerald);" onclick="window.openCardPopup('diag-support-debug')" title="Run 12-Point System Self-Analyzer &amp; Auto-Doctor in place">
              🩺 Self-Analyzer
            </button>
          </div>
          ${state.isHudCollapsed ? `
          <div class="card-row">
            <div title="Firewall Kill Switch (fw4/nftables or fw3/iptables forward drop rule) — Prevents unencrypted traffic from leaking to your ISP if the VPN disconnects">
              <span class="card-row-label" style="display:block;">Cabin Seal (Firewall Kill Switch)</span>
              <div class="u-text-xs-dim">Strict leak protection drops all traffic if tunnel drops</div>
            </div>
            ${(() => {
              const ksStrict = state.status.kill_switch_configured !== undefined ? (state.status.kill_switch_configured !== false) : Boolean(state.status.kill_switch);
              return `
                <select id="card-btn-ks" aria-label="Cabin Seal (Firewall Kill Switch)" class="cockpit-select" onchange="window.applySetting('KILL_SWITCH', this.value)" style="font-weight: 700; font-size: 12px; color: ${ksStrict ? 'var(--status-emerald)' : 'var(--status-coral)'};" title="Choose Cabin Seal (Firewall Kill Switch) policy">
                  <option value="on" ${ksStrict ? 'selected' : ''}>🟢 STRICT (Leaks Blocked)</option>
                  <option value="off" ${!ksStrict ? 'selected' : ''}>🔴 OFF (Permissive)</option>
                </select>
              `;
            })()}
          </div>
          ${(() => {
            const canCockpitPool = window.doesCurrentProviderSupportPools ? window.doesCurrentProviderSupportPools() : (state.status.supports_pools !== false && (state.status.server_group || 'standard') === 'standard');
            const isCockpitCustom = state.status.provider === 'custom' || state.status.gate_select === 'custom';
            const ovpnOverrideNote = state.status?.ovpn_active ? ' — Applies to automated routing for WireGuard® (currently overridden by active .ovpn tunnel).' : '';
            return `
          <div class="card-row">
            <div title="${canCockpitPool ? "Gate Select Mode — Provider Pool connects via the provider's City/Country Pool domain (provider assigns backend node; individual pool nodes cannot be picked); Fastest Server connects to the lowest-load standalone server (unrelated to the pool); Manual Picker lets you choose either the City Pool domain or any standalone server; or use static .conf/.ovpn files." : "Gate Select Mode — Fastest Server connects to the lowest-load standalone server; Manual Picker lets you choose any standalone server; or use static .conf/.ovpn files."}${ovpnOverrideNote}">
              <span class="card-row-label" style="display:block;">Gate Select Mode</span>
              <div class="u-text-xs-dim">${canCockpitPool ? 'Pool domain, standalone server, manual picker, or static .conf' : 'Standalone server, manual picker, or static .conf'}</div>
            </div>
            <select id="select-cockpit-gateselect" class="cockpit-select" title="${canCockpitPool ? 'Provider Pool = provider City/Country Pool domain; Fastest Server = lowest-load standalone server; Manual = pick City Pool domain or standalone server' : 'Fastest Server = lowest-load standalone server; Manual = pick standalone server'}${ovpnOverrideNote}">
              ${canCockpitPool ? `<option value="pool" ${state.status.gate_select === 'pool' && !isCockpitCustom ? 'selected' : ''}>🌐 Provider Pool (Auto)</option>` : ''}
              <option value="server" ${(state.status.gate_select === 'server' || (!canCockpitPool && state.status.gate_select === 'pool')) && !isCockpitCustom ? 'selected' : ''}>⚡ Fastest Server (Auto)</option>
              <option value="manual" ${state.status.gate_select === 'manual' && !isCockpitCustom ? 'selected' : ''}>${canCockpitPool ? '🎯 Manual (Pick Pool or Server)' : '🎯 Manual (Pick Server)'}</option>
              ${((state.status.server_group || state.settings?.server_group) === 'dedicated' || state.status.gate_select === 'dedicated') ? `<option value="dedicated" ${state.status.gate_select === 'dedicated' && !isCockpitCustom ? 'selected' : ''}>🔒 Dedicated IP</option>` : ''}
              <option value="custom" ${isCockpitCustom ? 'selected' : ''}>📁 Static Config Mode</option>
            </select>
          </div>`;
          })()}` : ''}
          <div class="card-row">
            <div title="Autopilot Self-Healing — Automatically switches to a less congested or standby VPN server when server load or packet loss spikes">
              <span class="card-row-label" style="display:block;">Autopilot Failover</span>
              <div class="u-text-xs-dim">Automated rerouting on congestion</div>
              ${renderAutopilotRecentEventHtml()}
            </div>
            <button id="card-btn-autopilot-failover" class="hud-toggle-btn" onclick="window.openCardPopup('maint-autopilot', '#maint-input-load-thr')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 12px;" title="Click to configure Autopilot Failover Load Threshold (${escapeHtml(String(state.status.load_threshold ?? 80))}%) &amp; Autopilot Settings">
              ⚙️ Failover @ ${escapeHtml(String(state.status.load_threshold ?? 80))}% Load
            </button>
          </div>
          ${(() => {
            const tl = Array.isArray(state.status?.autopilot_timeline) ? state.status.autopilot_timeline : [];
            if (tl.length === 0) return '';
            return `
              <div class="card-row" style="flex-direction: column; align-items: stretch; background: rgba(0, 180, 216, 0.04); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); margin: 6px 0; padding: 10px 12px; gap: 6px;">
                <div style="font-size: 11px; font-weight: 800; text-transform: uppercase; color: var(--accent-cyan); display: flex; align-items: center; justify-content: space-between;">
                  <span>📜 Recent Flight Events (${tl.length})</span>
                  <button type="button" class="hud-toggle-btn" onclick="window.openAutopilotLog()" style="font-size: 10px; padding: 2px 6px;" title="Open the Autopilot Flight Recorder Log">Autopilot Log</button>
                </div>
                <div style="display: flex; flex-direction: column; gap: 4px; max-height: 120px; overflow-y: auto;">
                  ${tl.slice(0, 5).map(ev => {
                    const type = String(ev.type || ev.event || '').toUpperCase();
                    const isError = ev.type === 'error' || type === 'ERROR' || type.includes('FAIL') || type.includes('DOWN') || type.includes('EXHAUSTED');
                    const badge = isError ? '🚨' :
                                  (type.includes('HEAL') || type.includes('UP') || type.includes('CONNECT') ? '🟢' :
                                  (type.includes('SWAP') || type.includes('FAILOVER') || type.includes('REROUTE') ? '⚡' :
                                  (type.includes('BLOCK') || type.includes('SHIELD') || type.includes('SEAL') ? '🛡️' : 'ℹ️')));
                    const labelColor = isError ? 'var(--status-coral)' : 'var(--text-main)';
                    const desc = ev.desc || ev.detail || ev.target || ev.message || JSON.stringify(ev);
                    const rawTs = ev.ts || ev.timestamp || ev.time || '';
                    const time = rawTs ? (window.formatCockpitTime ? window.formatCockpitTime(rawTs) : (ev.time || new Date(Number(rawTs) * 1000).toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' }))) : '';
                    return `
                      <div style="font-size: 11px; display: flex; align-items: center; justify-content: space-between; gap: 6px; color: ${isError ? 'var(--status-coral)' : 'var(--text-muted)'}; font-family: var(--font-mono); ${isError ? 'background: rgba(239, 68, 68, 0.12); border: 1px solid rgba(239, 68, 68, 0.35); border-radius: 4px; padding: 2px 6px;' : ''}">
                        <span>${badge} <strong style="color: ${labelColor};">${escapeHtml(type || 'EVENT')}</strong>: ${escapeHtml(desc)}</span>
                        ${time ? `<span style="font-size: 10px; opacity: 0.7;">${escapeHtml(time)}</span>` : ''}
                      </div>
                    `;
                  }).join('')}
                </div>
              </div>
            `;
          })()}
          <div class="card-row">
            <div title="Encrypted Tunnel DNS Enforcement — Forces LAN DNS queries through the VPN tunnel so your ISP cannot snoop on domains visited">
              <span class="card-row-label" style="display:block;">DNS Leak Shield</span>
              <div class="u-text-xs-dim">Enforce encrypted tunnel DNS resolvers</div>
            </div>
            ${(() => {
              const rawHijack = state.status?.dns_hijack ?? state.settings?.advanced?.dns_hijack ?? state.settings?.dns_hijack;
              const dnsHijackOn = (rawHijack === true || rawHijack === '1' || rawHijack === 1);
              const shieldText = state.status?.connected
                ? (dnsHijackOn ? '🟢 ENFORCED (Hijack + Tunnel DNS)' : '🟢 ACTIVE (Encrypted Tunnel DNS)')
                : '⚪ STANDBY (Tunnel Disconnected)';
              const shieldColor = state.status?.connected ? 'var(--status-emerald)' : 'var(--text-dim)';
              return `<button id="card-btn-dns-shield" class="hud-toggle-btn${state.status?.connected ? ' btn-state-recommended' : ''}" onclick="window.openCardPopup('settings-card-network', '#set-DNS_MODE')" style="color: ${shieldColor}; font-weight: 700; font-size: 11.5px; padding: 5px 12px;" title="Click to configure Tunnel DNS Resolver Profile or Custom Encrypted DNS">${shieldText}</button>`;
            })()}
          </div>
          <div class="card-row">
            <div title="TCP Maximum Segment Size (MSS) Clamping &amp; Tunnel MTU — Prevents packet fragmentation and stalling on HTTPS websites">
              <span class="card-row-label" style="display:block;">Tunnel Frame MSS</span>
              <div class="u-text-xs-dim">MSS clamping prevents TCP fragmentation</div>
            </div>
            ${(() => {
              const activeMtu = Number(state.status.mtu || state.settings?.mtu || COCKPIT_DEFAULTS.MTU);
              const activeMss = activeMtu - (COCKPIT_DEFAULTS.TCP_IP_OVERHEAD ?? 40);
              const mtuFixOn = state.status.mtu_fix !== false;
              return `<button id="card-val-mss" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network', '#set-MTU')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 5px 12px;" title="Click to configure Tunnel MTU (${activeMtu}), TCP MSS Clamping, or run Path MTU Probe">⚙️ ${activeMss}B (MTU ${activeMtu} • ${mtuFixOn ? 'Clamped' : 'Unclamped'})</button>`;
            })()}
          </div>
          <div class="card-row">
            <div title="Persistent Keepalive — Sends periodic UDP keepalive packets to prevent cellular 5G, Starlink, or home NAT routers from closing the tunnel state">
              <span class="card-row-label" style="display:block;">NAT Keepalive (5G / CGNAT)</span>
              <div class="u-text-xs-dim">Prevents 5G, Starlink &amp; CGNAT carrier NAT timeouts (${COCKPIT_DEFAULTS.KEEPALIVE_FAST ?? 15}s fast / ${COCKPIT_DEFAULTS.KEEPALIVE}s standard)</div>
            </div>
            ${(() => {
              const stdKa = COCKPIT_DEFAULTS.KEEPALIVE ?? 25;
              const fastKa = COCKPIT_DEFAULTS.KEEPALIVE_FAST ?? 15;
              const rawKa = state.status?.keepalive ?? state.settings?.keepalive ?? stdKa;
              const ka = Number.isFinite(Number(rawKa)) ? Number(rawKa) : stdKa;
              const isCustomKa = ka !== 0 && ka !== fastKa && ka !== stdKa;
              return `
                <select id="card-btn-keepalive-15s" aria-label="NAT Keepalive (5G / CGNAT)" class="cockpit-select" onchange="window.applySetting('KEEPALIVE', this.value)" style="font-weight: 700; font-size: 12px;" title="Select Persistent NAT Keepalive heartbeat interval">
                  <option value="${stdKa}" ${ka === stdKa ? 'selected' : ''}>⚡ ${stdKa}s Standard (Home Broadband)</option>
                  <option value="${fastKa}" ${ka === fastKa ? 'selected' : ''}>🟢 ${fastKa}s Fast (5G / Starlink / CGNAT)</option>
                  ${isCustomKa ? `<option value="${ka}" selected>⚙️ ${ka}s Custom Keepalive</option>` : ''}
                  <option value="0" ${ka === 0 ? 'selected' : ''}>⚪ Off (0s)</option>
                </select>
              `;
            })()}
          </div>
          <div class="card-row">
            <div title="Protocol Engine — Choose high-speed Kernel WireGuard® (UDP) or On-Demand OpenVPN® (UDP / Stealth TCP :443 to bypass hotel/campus firewalls)">
              <span class="card-row-label" style="display:block;">Tunnel Protocol Engine</span>
              <div class="u-text-xs-dim">Kernel WireGuard® UDP or On-Demand OpenVPN® (UDP / Stealth TCP :443)</div>
            </div>
            ${(() => {
              const tp = state.status.tunnel_protocol || state.ovpn?.protocol || 'wireguard';
              const fb = !!(state.status.ovpn_stealth_fallback || state.ovpn?.stealth_fallback);
              const isStealthTcp = tp === 'openvpn_tcp' || !!state.status.stealth_fallback_active;
              const isAwg = !isStealthTcp && !state.status.ovpn_active && !!state.status.amnezia_active;
              const isAltProto = tp.startsWith('openvpn') || state.status.ovpn_active || isStealthTcp || isAwg;
              const lbl = isStealthTcp
                ? '🥷 OpenVPN® Stealth (TCP :443)'
                : (tp === 'openvpn_udp' || state.status.ovpn_active
                  ? '🛡️ OpenVPN® Standard (UDP)'
                  : (isAwg
                    ? `🛡️ AmneziaWG (Anti-DPI)${fb ? ' + 443 Fallback' : ''}`
                    : `⚡ WireGuard® (Kernel UDP)${fb ? ' + 443 Fallback' : ''}`));
              return `
                <button id="card-btn-ovpn-engine" class="hud-toggle-btn" onclick="window.openCardPopup('ovpn-engine')" style="color: ${isAltProto ? 'var(--status-amber)' : 'var(--accent-cyan)'}; font-weight: 700; font-size: 11.5px; padding: 5px 12px;" title="Configure Tunnel Protocol Engine &amp; OpenVPN® Stealth TCP :443 Fallback">
                  ${lbl}
                </button>
              `;
            })()}
          </div>
          ${(() => {
            const rawFb = state.server?.remote_guard?.fallback_port;
            const fbPort = (rawFb !== undefined && rawFb !== null && rawFb !== '')
              ? Number(rawFb)
              : (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
            const fbDesc = (Number.isFinite(fbPort) && fbPort > 0)
              ? `fallback UDP :${escapeHtml(String(fbPort))}`
              : 'fallback port off';
            const awayOn = !!(state.status.remote_guard_enabled || state.server?.remote_guard?.enabled);
            return `
          <div class="card-row">
            <div>
              <span class="card-row-label" style="display:block;">Away Mode (Remote Guard)</span>
              <div class="u-text-xs-dim">Anti-lockout watchdog, ${fbDesc} &amp; mesh backup</div>
            </div>
            <button id="card-btn-away-mode" class="hud-toggle-btn${awayOn ? ' btn-state-recommended' : ''}" onclick="window.openCardPopup('server-remote-guard')" style="color: ${awayOn ? 'var(--status-emerald)' : 'var(--text-muted)'}; font-weight: 700; font-size: 11.5px; padding: 5px 12px;" title="Configure Remote Management Guard (Away Mode) &amp; Anti-Lockout Watchdog">
              ${awayOn ? '🟢 ARMED (Away Mode)' : '⚪ STANDBY (Click to Arm)'}
            </button>
          </div>`;
          })()}
        </div>
        </div>
        ` : ''}
      </div>
    `;

    document.getElementById('select-cockpit-gateselect')?.addEventListener('change', (e) => setGateSelectMode(e.target.value));
    document.getElementById('btn-cockpit-first-flight')?.addEventListener('click', () => navigate('setup'));

  } else if (state.currentRoute === 'servers') {
    const isCustomMode = (state.status.provider && ['custom', 'manual', 'static'].includes(state.status.provider.toLowerCase())) || state.status.gate_select === 'custom';
    if (isCustomMode) {
      container.innerHTML = `
        <div id="servers-gate" class="card" style="margin-bottom: 24px; padding: 36px 24px; text-align: center;">
          <div style="font-size: 42px; margin-bottom: 12px;">🔒</div>
          <h2 style="font-size: 20px; font-weight: 800; color: var(--text-main); margin-bottom: 8px;">
            Destination & Server Discovery (Automated API Only)
          </h2>
          <div style="font-size: 13px; color: var(--text-muted); max-width: 620px; margin: 0 auto 18px auto; line-height: 1.6;">
            Real-time flight gate selection, airport aliases, and automated city server discovery require an automated VPN provider (NordVPN®, Surfshark®, Mullvad VPN®, Proton VPN®, PIA®).
            <br><br>
            In <strong>Static Config Mode</strong>, your router operates directly using your imported VPN profiles (<code>.conf</code> &amp; <code>.ovpn</code>). You can quick-switch your active profile right here or manage all profiles in your config dropzone.
          </div>
          <div style="max-width: 520px; margin: 0 auto 22px auto; padding: 12px 16px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; text-align: left;">
            <div>
              <div class="u-label-caps">Active Static Profile</div>
              <div style="font-size: 13.5px; font-weight: 800; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 2px;">
                📁 ${escapeHtml((() => {
                  const prof = String(state.status.profile || '').trim();
                  if (!prof) return state.status.hostname || 'None Selected';
                  if (/\.(conf|ovpn)$/i.test(prof)) return prof;
                  return `${prof}${state.status.ovpn_active ? '.ovpn' : '.conf'}`;
                })())}
              </div>
            </div>
            <div>
              <div class="u-label-caps">Warm Standby Failover</div>
              <div style="font-size: 13px; font-weight: 700; color: ${state.status.standby_ready ? 'var(--status-emerald)' : 'var(--text-muted)'}; font-family: var(--font-mono); margin-top: 2px;">
                ${state.status.standby_ready ? `⚡ ${escapeHtml(state.status.standby_host || 'Armed')}` : '⚪ Not Armed'}
              </div>
            </div>
          </div>
          <div style="display: flex; gap: 12px; justify-content: center; flex-wrap: wrap;">
            <button class="hud-toggle-btn" onclick="window.openStaticModal()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 24px; font-size: 13px;">
              ⚡ Quick-Switch Static Profile / Standby
            </button>
            <button class="hud-toggle-btn" onclick="window.navigate('configs')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; padding: 10px 20px; font-size: 13px;">
              📁 Manage All Config Files (.conf / .ovpn)
            </button>
            <button class="hud-toggle-btn" onclick="window.navigate('setup')" style="font-weight: 700; padding: 10px 20px; font-size: 13px;">
              ⚙️ Switch to Automated Provider
            </button>
          </div>
        </div>
      `;
      return true;
    }

    const { rawQ, aliasCity, aliasCountry, matchedAliasKey, cityToAirport, userAliasEntries, isCityMatchedInCountry, filtered, directCityMatches, missingCityHint } = buildDestinationCatalogView(state.destSearchQuery);
    const targetProvKey = String(state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
    const targetProvLabel = getProviderBrandMeta(targetProvKey)?.label || (targetProvKey ? targetProvKey.toUpperCase() : 'this provider');
    const unavailableAliases = (Array.isArray(state.destinations) && state.destinations.length > 0)
      ? userAliasEntries.filter(([, alTarget]) => !isTargetAvailableInDestinations(alTarget))
      : [];

    const S = (state.settings && state.settings.status === 'ok') ? state.settings : {};
    const curGroup = S.server_group || 'standard';
    const groupList = (S.groups && S.groups.length)
      ? S.groups
      : [
          { key: 'standard', label: 'Standard' },
          { key: 'p2p', label: 'P2P Optimized' },
          { key: 'double_vpn', label: 'Double VPN' },
          { key: 'onion', label: 'Onion Over VPN' },
          { key: 'dedicated', label: 'Dedicated IP' }
        ];
    const supportsPools = window.doesCurrentProviderSupportPools ? window.doesCurrentProviderSupportPools() : ((S.supports_pools !== undefined ? !!S.supports_pools : true) && curGroup === 'standard');
    const curGateMode = (!supportsPools && (state.status.gate_select || S.gate_select) === 'pool') ? 'server' : (state.status.gate_select || S.gate_select || (supportsPools ? 'pool' : 'server'));
    const supportsDedicated = curGroup === 'dedicated' || curGateMode === 'dedicated' || groupList.some(g => g.key === 'dedicated');
    const activeDestInfo = getActiveDestinationInfo();

    container.innerHTML = `
      <div id="servers-gate" class="card" style="margin-bottom: 20px;">
        <div class="card-header">
          <div>
            <div class="card-title" style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;"><span>🌐</span> Select Destination Flight Gate ${window.renderProviderContextBadge?.(targetProvKey, { compact: true }) || ''} <button class="card-help-btn" onclick="window.showHelpModal('servers')" title="Learn about flight gates and destinations">ℹ️ Help</button> ${renderRelatedMenuBtn('servers-gate')}</div>
            <div class="u-card-sub">Search by country, city, 3-letter airport code (225+ built-in), or custom alias to connect in 1 click</div>
          </div>
          <div style="display: flex; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div style="display: flex; align-items: center; gap: 6px;">
              <span class="u-text-xs-dim">Server Group:</span>
              <select id="select-dest-servergroup" aria-label="Destination Server Group" class="cockpit-select">
                ${groupList.map(g => `<option value="${escapeHtml(g.key)}" ${g.key === curGroup ? 'selected' : ''}>${escapeHtml(g.label)}</option>`).join('')}
              </select>
            </div>
            <div style="display: flex; align-items: center; gap: 6px;">
              <span class="u-text-xs-dim">Gate Mode:</span>
              <select id="select-dest-gateselect" aria-label="Destination Gate Mode" class="cockpit-select" title="${supportsPools ? 'Provider Pool = provider City/Country Pool domain; Fastest Server = lowest-load standalone server; Manual = pick City Pool domain or standalone server' : 'Fastest Server = lowest-load standalone server; Manual = pick standalone server'}${state.status?.ovpn_active ? ' — Applies to automated routing for WireGuard® (currently overridden by active .ovpn tunnel).' : ''}">
                ${supportsPools ? `<option value="pool" ${curGateMode === 'pool' ? 'selected' : ''}>🌐 Provider Pool (Auto)</option>` : ''}
                <option value="server" ${curGateMode === 'server' ? 'selected' : ''}>⚡ Fastest Server (Auto)</option>
                <option value="manual" ${curGateMode === 'manual' ? 'selected' : ''}>${supportsPools ? '🎯 Manual (Pick Pool or Server)' : '🎯 Manual (Pick Server)'}</option>
                ${supportsDedicated ? `<option value="dedicated" ${curGateMode === 'dedicated' ? 'selected' : ''}>🔒 Dedicated IP</option>` : ''}
              </select>
            </div>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-vault')" style="font-size: 11.5px; padding: 6px 11px; color: var(--accent-cyan);" title="${(() => { const pm = targetProvKey ? getProviderMeta(targetProvKey) : null; return pm?.supports_tokens && pm?.authSecretLabel ? `Validate or replace your VPN Provider Private Key &amp; ${escapeHtml(pm.authSecretLabel)} in place` : 'Validate or replace your VPN Provider Private Key in place'; })()}">
              🔐 Vault Keys
            </button>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-autopilot')" style="font-size: 11.5px; padding: 6px 11px; color: var(--status-emerald);" title="Configure Autopilot &amp; Warm Standby failover in place">
              ⚡ Standby &amp; Failover
            </button>
          </div>
        </div>

        <!-- Search Bar by Country, 3-Letter Airport Code (225+ Built-In), or Custom Alias -->
        <div style="display: flex; gap: 8px; margin-bottom: ${directCityMatches.length > 0 ? '10px' : '14px'}; align-items: stretch;">
          <input type="text" id="dest-search-input" class="cockpit-input" placeholder="🔍 Search by Country (US, GB, CA), City, 3-Letter Airport Code (CLT, LHR, ORD, NRT), or Custom Alias (home, work, hq)..." value="${escapeHtml(state.destSearchQuery)}" style="flex: 1; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px; color: var(--text-main); font-size: 13.5px;">
          ${state.destSearchQuery ? `
            <button type="button" id="btn-clear-dest-search" class="hud-toggle-btn btn-danger" onclick="window.clearDestSearch()" style="padding: 0 14px;" title="Clear search query">
              ✕ Clear
            </button>
          ` : ''}
        </div>
        ${directCityMatches.length > 0 ? `
          <div id="dest-direct-matches" style="padding: 9px 12px; margin-bottom: 14px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.10); border: 1.5px solid var(--accent-cyan); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span style="font-size: 11px; font-weight: 800; color: var(--accent-cyan); text-transform: uppercase; letter-spacing: 0.4px; margin-right: 4px;">
              🎯 Direct Match — Click to Fly:
            </span>
            ${directCityMatches.slice(0, 8).map(m => {
              const cityTarget = `${m.city}:${m.countryCode}`;
              const niceCity = m.city.replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
              const isDirectActive = Boolean(
                activeDestInfo.active &&
                activeDestInfo.city &&
                normDestToken(m.city) === normDestToken(activeDestInfo.city) &&
                (!activeDestInfo.countryCode || String(m.countryCode || '').toUpperCase() === activeDestInfo.countryCode)
              );
              return `
                <button class="hud-toggle-btn btn-city-pill city-pill-matched" data-city="${escapeHtml(cityTarget)}" data-matched="true" style="font-size: 12px; padding: 5px 12px; ${isDirectActive ? 'background: rgba(16, 185, 129, 0.2); border: 1.5px solid var(--status-emerald); color: var(--status-emerald); font-weight: 800;' : 'background: rgba(0, 180, 216, 0.24); border: 1.5px solid var(--accent-cyan); color: var(--accent-cyan); font-weight: 800;'}"${isDirectActive ? ' title="Currently active VPN city"' : ''}>
                  ${isDirectActive ? '✓ ' : '📍 '}${escapeHtml(niceCity)} (${escapeHtml(m.countryCode)})${m.iata ? ` <span style="font-family: var(--font-mono); font-size: 11px;">[${escapeHtml(m.iata)}]</span>` : ''}${m.aliasName ? ` <span style="font-family: var(--font-mono); font-size: 10.5px; color: var(--status-emerald);">🏷️ ${escapeHtml(m.aliasName)}</span>` : ''}
                </button>
              `;
            }).join('')}
          </div>
        ` : ''}
        ${missingCityHint ? `
          <div id="dest-missing-city-hint" style="padding: 9px 12px; margin-bottom: 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); color: var(--status-amber); font-size: 12px; line-height: 1.45;">
            ⚠️ ${escapeHtml(missingCityHint)}
          </div>
        ` : ''}

        <!-- Custom Destination Aliases (Compact Dropdown + Deep-Link to Settings Card) & Recent Destinations -->
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); gap: 14px; margin-bottom: 4px;">
          <div style="padding: 11px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px;">
              <span class="u-label-caps">🏷️ Custom Destination Aliases (${userAliasEntries.length})</span>
              <button class="hud-toggle-btn" onclick="window.openCardPopup('settings-aliases')" style="font-size: 11px; padding: 3px 10px; color: var(--accent-cyan);">⚙️ Manage Aliases</button>
            </div>
            ${userAliasEntries.length === 0 ? `
              <div style="font-size: 12px; color: var(--text-dim);">
                No custom aliases yet — add shortcuts like <b>home</b>, <b>work</b>, <b>hq</b>, or <b>branch</b> in <a href="#/settings" onclick="event.preventDefault(); window.openCardPopup('settings-aliases');" class="u-text-cyan">Manage Aliases</a>.
              </div>
            ` : `
              <div class="u-flex-center">
                <select id="select-custom-alias-fly" aria-label="Select Custom Alias to Fly" class="cockpit-select" style="flex: 1; padding: 7px 10px; font-size: 12.5px;">
                  <option value="">🏷️ Select Custom Alias to Fly (${userAliasEntries.length} saved)...</option>
                  ${userAliasEntries.map(([alName, alTarget]) => {
                    const [alCity, alCc] = (alTarget || '').split(':');
                    const niceCity = (alCity || '').replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
                    const avail = !(Array.isArray(state.destinations) && state.destinations.length > 0) || isTargetAvailableInDestinations(alTarget);
                    return `<option value="${escapeHtml(alTarget)}">${escapeHtml(alName)} → ${escapeHtml(niceCity)} (${escapeHtml((alCc || '').toUpperCase())})${avail ? '' : ` — ⚠️ Not available on ${escapeHtml(targetProvLabel)}`}</option>`;
                  }).join('')}
                </select>
              </div>
              ${unavailableAliases.length > 0 ? `
                <div style="margin-top: 6px; display: flex; flex-wrap: wrap; gap: 4px; align-items: center;">
                  <span class="badge-warn" style="font-size: 10px; padding: 2px 6px;" title="Saved aliases stay portable across providers">⚠️ Not available on ${escapeHtml(targetProvLabel)}: ${escapeHtml(unavailableAliases.map(([k]) => k).join(', '))}</span>
                </div>
              ` : ''}
            `}
          </div>

          <div style="padding: 11px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 8px; margin-bottom: 8px;">
              <span class="u-label-caps">🕓 Recent Destinations (Last 8 Flown)</span>
              ${(state.recentDestinations && state.recentDestinations.length > 0) ? `
                <button class="hud-toggle-btn" onclick="window.clearRecentDestinationsUI()" style="font-size: 11px; padding: 3px 9px; color: var(--text-muted);" title="Clear recent destinations history">🧹 Clear</button>
              ` : ''}
            </div>
            <div style="display: flex; gap: 7px; flex-wrap: wrap;">
              ${activeDestInfo.active ? `
                <button type="button" id="btn-jump-active-city" class="hud-toggle-btn" onclick="window.jumpToCurrentServerCity()" style="background: rgba(16, 185, 129, 0.16); border-color: var(--status-emerald); color: var(--status-emerald); font-size: 11.5px; padding: 4px 10px; font-weight: 800;" title="Scroll directly to your currently active country and city below">
                  🎯 Current City: ${escapeHtml(activeDestInfo.displayCity)}${activeDestInfo.countryCode ? ` (${escapeHtml(activeDestInfo.countryCode)})` : ''}
                </button>
              ` : ''}
              ${(() => {
                const rawRecent = Array.isArray(state.recentDestinations) ? state.recentDestinations : [];
                const activeNormCity = activeDestInfo.active ? normDestToken(activeDestInfo.city) : '';
                const activeNormDisp = activeDestInfo.active ? normDestToken(activeDestInfo.displayCity) : '';
                const activeNormTarget = activeDestInfo.active ? String(activeDestInfo.target || '').trim().toLowerCase() : '';
                const seenRecKeys = new Set();
                const filteredRecent = rawRecent.filter(rec => {
                  const cleanRec = String(rec || '').split(';')[0].split('^')[0].trim();
                  if (!cleanRec) return false;
                  const parts = cleanRec.split(':');
                  const rCity = (parts[0] || '').trim();
                  const rCc = (parts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
                  const normRCity = normDestToken(rCity);
                  const dedupKey = rCc ? `${normRCity}:${rCc}` : normRCity;
                  if (seenRecKeys.has(dedupKey)) return false;
                  seenRecKeys.add(dedupKey);
                  if (activeDestInfo.active) {
                    const ccMatches = !activeDestInfo.countryCode || !rCc || rCc === activeDestInfo.countryCode;
                    const cityMatches = Boolean(normRCity && ((activeNormCity && normRCity === activeNormCity) || (activeNormDisp && normRCity === activeNormDisp)));
                    const targetMatches = Boolean(activeNormTarget && cleanRec.toLowerCase() === activeNormTarget);
                    if ((cityMatches && ccMatches) || targetMatches) return false;
                  }
                  return true;
                }).slice(0, 8);
                if (filteredRecent.length === 0) {
                  return activeDestInfo.active ? '' : `
                    <span style="font-size: 12px; color: var(--text-dim);">Your last 8 unique destinations will appear here automatically as you fly.</span>
                  `;
                }
                return filteredRecent.map(rec => {
                  const cleanRec = String(rec || '').split(';')[0].split('^')[0].trim();
                  const parts = cleanRec.split(':');
                  const rCity = (parts[0] || '').trim();
                  const rCc = (parts[1] || '').replace(/[^a-zA-Z]/g, '').slice(0, 2).toUpperCase();
                  const rawTarget = rCc ? `${rCity}:${rCc}` : rCity;
                  const iata = rCc ? (cityToAirport[`${rCity.toLowerCase()}:${rCc.toLowerCase()}`] || '') : '';
                  const niceCityPart = rCity.replace(/[-_]/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
                  const niceLabel = rCc
                    ? `${niceCityPart} (${rCc.toUpperCase()})${iata ? ` [${iata}]` : ''}`
                    : (rawTarget.includes('.') ? rawTarget : niceCityPart);
                  return `
                    <button class="hud-toggle-btn btn-city-pill" data-city="${escapeHtml(rawTarget)}" style="background: rgba(0, 180, 216, 0.1); border-color: rgba(0, 180, 216, 0.35); color: var(--text-main); font-size: 11.5px; padding: 4px 10px;">
                      🕓 ${escapeHtml(niceLabel)}
                    </button>
                  `;
                }).join('');
              })()}
            </div>
          </div>
        </div>
      </div>

      <!-- Manual Gate Picker now renders as a scroll-preserving overlay modal (#wgop-manual-gate-picker-modal) -->

      <!-- Destinations Responsive Multi-Column Country Grid -->
      <div class="destinations-country-grid">
        ${filtered.length === 0 ? `<div class="card" style="grid-column: 1 / -1; color: var(--text-dim); padding: 20px;">${!state.destinationsLoaded ? '⏳ Loading live destinations from the router...' : (state.destinations.length === 0 ? '⚠️ No destinations are cached yet. Run the cache builder (<a href="#/maintenance" onclick="event.preventDefault(); window.openCardPopup(\'maint-cron\');" style="color: var(--accent-cyan); text-decoration: underline;">Maintenance → Scheduled Maintenance</a>) or check your provider login.' : 'No destinations matched your Country, 3-Letter Airport Code, or Personal Alias search.')}</div>` : ''}
        ${(() => {
          const orderedCountries = (!rawQ && activeDestInfo.active)
            ? filtered.slice().sort((a, b) => {
                const aCode = String(a?.code || '').toUpperCase();
                const bCode = String(b?.code || '').toUpperCase();
                const aAct = Boolean((activeDestInfo.countryCode && aCode === activeDestInfo.countryCode) || (activeDestInfo.countryName && normDestToken(a?.name) === normDestToken(activeDestInfo.countryName)));
                const bAct = Boolean((activeDestInfo.countryCode && bCode === activeDestInfo.countryCode) || (activeDestInfo.countryName && normDestToken(b?.name) === normDestToken(activeDestInfo.countryName)));
                if (aAct !== bAct) return aAct ? -1 : 1;
                return 0;
              })
            : filtered;
          return orderedCountries.map(d => {
          const dCodeLower = d.code.toLowerCase();
          const dCodeUpper = d.code.toUpperCase();
          const dNameNorm = String(d.name || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
          const isoQuery = rawQ === 'uk' ? 'gb' : rawQ;
          const allCities = Array.isArray(d.cities) ? d.cities : [];
          const matchedCitiesInCountry = rawQ ? allCities.filter(c => isCityMatchedInCountry(c, dCodeLower)) : [];
          const isExactCountryQuery = Boolean(rawQ && (dCodeLower === rawQ || dCodeLower === isoQuery || dNameNorm === rawQ));
          const showOnlyMatchedCities = Boolean(rawQ && matchedCitiesInCountry.length > 0 && !isExactCountryQuery);
          const displayedCities = showOnlyMatchedCities ? matchedCitiesInCountry : allCities;
          const isCountryActive = Boolean(activeDestInfo.active && ((activeDestInfo.countryCode && dCodeUpper === activeDestInfo.countryCode) || (activeDestInfo.countryName && normDestToken(d.name) === normDestToken(activeDestInfo.countryName))));
          return `
          <div ${isCountryActive ? 'id="dest-active-country-card"' : ''} class="card" style="padding: 15px 18px;${isCountryActive ? ' border: 1.5px solid var(--status-emerald); background: linear-gradient(180deg, rgba(16, 185, 129, 0.08), transparent 120px);' : ''}">
            <div style="display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 8px; margin-bottom: 10px;">
              <div>
                <strong style="font-size: 15.5px; color: var(--text-main);">${escapeHtml(d.name)}</strong>
                <span style="font-size: 11px; margin-left: 6px; padding: 2px 7px; background: rgba(0, 180, 216, 0.15); color: var(--accent-cyan); border-radius: 4px; font-family: var(--font-mono); font-weight: 700;">${escapeHtml(dCodeUpper)}</span>
                ${isCountryActive ? `<span class="badge-pass" style="font-size: 10px; margin-left: 6px;">⭐ ACTIVE</span>` : ''}
                <span style="font-size: 11.5px; color: var(--text-dim); margin-left: 6px;">${showOnlyMatchedCities ? `(${displayedCities.length} of ${allCities.length} ${allCities.length === 1 ? 'City' : 'Cities'})` : `(${allCities.length} ${allCities.length === 1 ? 'City' : 'Cities'})`}</span>
              </div>
            </div>
            ${displayedCities.length > 0 ? `
              <div style="padding-top: 10px; border-top: 1px solid var(--border-subtle); display: flex; gap: 7px; flex-wrap: wrap;">
                ${displayedCities.slice().sort((a, b) => {
                  const aHit = isCityMatchedInCountry(a, dCodeLower) ? 1 : 0;
                  const bHit = isCityMatchedInCountry(b, dCodeLower) ? 1 : 0;
                  if (aHit !== bHit) return bHit - aHit;
                  return a.localeCompare(b);
                }).map(c => {
                  const iataCode = cityToAirport[`${c.toLowerCase()}:${dCodeLower}`] || '';
                  const isAliasHit = aliasCity && (c.toLowerCase() === aliasCity) && (!aliasCountry || aliasCountry === dCodeLower);
                  const isIataHit = rawQ && iataCode && iataCode.toLowerCase() === rawQ;
                  const isCityActive = Boolean(isCountryActive && activeDestInfo.city && normDestToken(c) === normDestToken(activeDestInfo.city));
                  const highlight = isAliasHit || isIataHit || isCityMatchedInCountry(c, dCodeLower);
                  const cityTarget = `${c}:${dCodeUpper}`;
                  const pillBorder = isCityActive ? 'var(--status-emerald)' : (highlight ? 'var(--accent-cyan)' : 'rgba(255, 255, 255, 0.08)');
                  const pillBg = isCityActive ? 'rgba(16, 185, 129, 0.2)' : (highlight ? 'rgba(0, 180, 216, 0.22)' : 'var(--bg-card)');
                  const pillFg = isCityActive ? 'var(--status-emerald)' : (highlight ? 'var(--accent-cyan)' : 'var(--text-main)');
                  return `
                    <div ${isCityActive ? 'id="dest-active-city-pill"' : ''} style="display: inline-flex; align-items: stretch; border-radius: var(--radius-sm); overflow: hidden; border: 1px solid ${pillBorder}; background: ${pillBg};">
                      <button class="hud-toggle-btn btn-city-pill ${highlight ? 'city-pill-matched' : ''}" data-city="${escapeHtml(cityTarget)}" ${highlight ? 'data-matched="true"' : ''} style="font-size: 12px; padding: 5px 11px; background: transparent; border: none; border-radius: 0; color: ${pillFg}; font-weight: ${(isCityActive || highlight) ? '800' : '500'};"${isCityActive ? ' title="Currently active VPN city"' : ''}>
                        ${isCityActive ? '✓ ' : '📍 '}${escapeHtml(c.replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase()))}${iataCode ? ` <span style="font-family: var(--font-mono); font-size: 10.5px; opacity: 0.85;">[${escapeHtml(iataCode)}]</span>` : ''}${isAliasHit && (!iataCode || matchedAliasKey.toUpperCase() !== iataCode) ? ` [${escapeHtml(matchedAliasKey.toUpperCase())}]` : ''}
                      </button>
                      <button type="button" class="hud-toggle-btn" onclick="event.stopPropagation(); window.quickCreateCityAliasUI('${escapeJsAttr(c)}', '${escapeJsAttr(dCodeUpper)}', '${escapeJsAttr(d.name)}')" title="Create a friendly Custom Alias (e.g. streaming, work) for ${escapeHtml(c.replace(/-/g, ' '))} (${escapeHtml(dCodeUpper)}) without leaving this screen" style="font-size: 10.5px; padding: 4px 6px; background: rgba(255, 255, 255, 0.03); border: none; border-left: 1px solid ${isCityActive ? 'rgba(16, 185, 129, 0.35)' : 'rgba(255, 255, 255, 0.08)'}; border-radius: 0; color: var(--text-dim);">
                        🏷️
                      </button>
                    </div>
                  `;
                }).join('')}
              </div>
            ` : '<div style="color: var(--text-dim); font-size: 12px;">No cities cataloged for this country.</div>'}
          </div>
        `;
        }).join('');
        })()}
      </div>
    `;

    // Bind Search Input (debounced to prevent DOM rebuilds on every keystroke)
    const searchInput = document.getElementById('dest-search-input');
    if (searchInput) {
      bindDebouncedSearchInput(searchInput, {
        key: 'dest-search-input',
        stateField: 'destSearchQuery',
        delayMs: 120,
        resolveInput: () => document.getElementById('dest-search-input'),
        onAfterRender: () => {
          const matchEl = document.getElementById('dest-direct-matches') || document.querySelector('.city-pill-matched');
          if (matchEl) {
            const mr = matchEl.getBoundingClientRect();
            const vh = document.documentElement.clientHeight || window.innerHeight || 768;
            if (mr.bottom > vh - 12) {
              window.scrollBy(0, mr.bottom - vh + 24);
            } else if (mr.top < 64) {
              window.scrollBy(0, mr.top - 72);
            }
          }
        }
      });
    }

    // Bind Server Group & Gate Select Dropdowns
    document.getElementById('select-dest-servergroup')?.addEventListener('change', (e) => setServerGroup(e.target.value));
    document.getElementById('select-dest-gateselect')?.addEventListener('change', (e) => setGateSelectMode(e.target.value));

    // Bind Custom Alias Dropdown
    document.getElementById('select-custom-alias-fly')?.addEventListener('change', (e) => {
      const target = e.target.value;
      if (target) {
        e.target.value = '';
        handleCityClick(target);
      }
    });

    // Bind City Pills
    document.querySelectorAll('.btn-city-pill').forEach(btn => {
      btn.addEventListener('click', () => {
        handleCityClick(btn.getAttribute('data-city'));
      });
    });

  } else if (state.currentRoute === 'configs') {
    const isCustomGateMode = state.status?.gate_select === 'custom' || state.settings?.gate_select === 'custom' || (state.status?.provider && ['custom', 'manual', 'static'].includes(String(state.status.provider).toLowerCase()));
    const wgAll = Array.isArray(state.configs) ? state.configs : [];
    const ovAll = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : [];
    const totalCfgFiles = wgAll.length + ovAll.length;
    const dropOpen = isCardOpen('configs-dropzone', totalCfgFiles === 0);
    container.innerHTML = `
      ${renderRouteFilterAndExpandHeader('configs')}
      <div data-route-sec="configs-sec-list" style="display: ${isRouteSectionVisible('configs', 'configs-sec-list') ? '' : 'none'};">
      ${!isCustomGateMode ? `
      <div class="card" style="margin-bottom: 18px; padding: 12px 16px; background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.35); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
        <div style="font-size: 12.5px; color: var(--text-main); line-height: 1.45;">
          ℹ️ <strong>Gate Mode is currently set to API Automated Mode (${escapeHtml(state.status?.gate_select_display || state.status?.gate_select || (window.doesCurrentProviderSupportPools?.() ? 'Provider Pool' : 'Fastest Server'))}).</strong> You can import and stage <code>.conf</code> / <code>.ovpn</code> files below anytime, or switch Gate Mode to Static Config Mode when you want to fly using imported files.
        </div>
        <button id="btn-switch-custom-gatemode" class="hud-toggle-btn" onclick="window.setGateSelectMode('custom')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 11.5px; padding: 6px 12px; white-space: nowrap;">
          📁 Switch to Static Config Mode (.conf / .ovpn)
        </button>
      </div>
      ` : ''}
      ${(() => {
        const wgList = Array.isArray(state.configs) ? state.configs : [];
        const ovList = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : [];
        const totalFiles = wgList.length + ovList.length;
        const ovInstalled = !!(state.ovpn?.installed || state.status?.ovpn_installed);
        const ovDis = ovInstalled ? '' : 'disabled';
        const rawTab = state.configsTab || 'wireguard';
        const cfgQuery = String(state.configsSearchQuery || '').trim().toLowerCase();
        const cfgChips = Array.isArray(state.configsFilterChips) ? state.configsFilterChips : [];
        const hasWgChip = cfgChips.includes('wg') || cfgChips.includes('inbound') || cfgChips.includes('standby');
        const hasOvChip = cfgChips.includes('ovpn') || cfgChips.includes('active');
        const curTab = (hasWgChip && hasOvChip)
          ? 'all'
          : (hasOvChip && rawTab === 'wireguard' ? 'openvpn' : (hasWgChip && rawTab === 'openvpn' ? 'wireguard' : rawTab));
        const inboundCount = wgList.filter(c => String(c.relative_path || c.path || '').includes('inbound_server') || String(c.path || '').includes('/server/clients/')).length;
        const wgOutboundCount = wgList.length - inboundCount;
        const isStaticConfStandbyArmed = (c) => {
          if (!c || !c.is_standby) return false;
          const liveGate = String(state.status?.gate_select || '').trim().toLowerCase();
          if (isCustomGateMode || liveGate === 'custom') return true;
          const sbHost = String(state.status?.standby_host || '').trim().toLowerCase();
          if (!sbHost) return true;
          const stripConf = (v) => String(v || '').trim().toLowerCase().replace(/^conf:/, '').replace(/\.conf$/i, '');
          const sbNorm = stripConf(sbHost);
          const cFile = String(c.filename || '').trim().toLowerCase();
          const cBase = stripConf(cFile);
          const cRel = String(c.relative_path || '').trim().toLowerCase();
          const cRelBase = stripConf(cRel);
          const cPath = String(c.path || '').trim().toLowerCase();
          const cPathBase = stripConf(cPath);
          return Boolean(
            sbNorm && (
              sbNorm === cBase ||
              sbNorm === cRelBase ||
              sbNorm === cPathBase ||
              (cFile && sbHost === cFile) ||
              (cRel && sbHost === cRel) ||
              (cPath && sbHost === cPath) ||
              (cBase && sbNorm.endsWith('/' + cBase)) ||
              (cFile && sbHost.endsWith('/' + cFile))
            )
          );
        };
        const standbyCount = wgList.filter(isStaticConfStandbyArmed).length;
        const activeOvCount = ovList.filter(p => p.active).length;
        const hasChipFilter = cfgChips.length > 0;
        const showWg = (curTab === 'wireguard' || curTab === 'all') && (!hasChipFilter || cfgChips.includes('wg') || cfgChips.includes('inbound') || cfgChips.includes('standby'));
        const showOv = (curTab === 'openvpn' || curTab === 'all') && (!hasChipFilter || cfgChips.includes('ovpn') || cfgChips.includes('active'));
        const filteredWgList = (showWg ? wgList : []).filter(c => {
          const isInbound = String(c.relative_path || c.path || '').includes('inbound_server') || String(c.path || '').includes('/server/clients/');
          if (hasChipFilter) {
            const matchWg = cfgChips.includes('wg') && !isInbound;
            const matchInb = cfgChips.includes('inbound') && isInbound;
            const matchSb = cfgChips.includes('standby') && isStaticConfStandbyArmed(c);
            if (!matchWg && !matchInb && !matchSb) return false;
          }
          if (cfgQuery) {
            const hay = `${c.filename || ''} ${c.relative_path || ''} ${c.path || ''} wireguard conf ${isInbound ? 'inbound peer server' : 'outbound'}`.toLowerCase();
            if (!hay.includes(cfgQuery)) return false;
          }
          return true;
        });
        const filteredOvList = (showOv ? ovList : []).filter(p => {
          if (hasChipFilter) {
            const matchOv = cfgChips.includes('ovpn');
            const matchAct = cfgChips.includes('active') && !!p.active;
            if (!matchOv && !matchAct) return false;
          }
          if (cfgQuery) {
            const hay = `${p.filename || ''} ${p.path || ''} ${p.remote || ''} ${p.proto || ''} openvpn ovpn`.toLowerCase();
            if (!hay.includes(cfgQuery)) return false;
          }
          return true;
        });
        const chipDefs = [
          { key: 'wg', label: '⚡ Outbound WireGuard®', count: wgOutboundCount },
          ...(inboundCount > 0 ? [{ key: 'inbound', label: '🛩️ Inbound Peers', count: inboundCount }] : []),
          { key: 'ovpn', label: '🛡️ OpenVPN® (.ovpn)', count: ovList.length },
          { key: 'standby', label: '🛡️ Standby Armed', count: standbyCount },
          { key: 'active', label: '🟢 Active OpenVPN®', count: activeOvCount }
        ];
        return `
          <!-- In-Screen Segmented Engine Tabs (Keeps Sidebar Menu 100% Static & Consistent) -->
          <div class="cockpit-tab-bar" role="tablist" aria-label="Tunnel Engine & Profile Tabs">
            <button type="button" class="cockpit-tab-btn ${curTab === 'wireguard' ? 'active' : ''}" onclick="window.setConfigsTab('wireguard')">
              <span>⚡</span>
              <span>WireGuard® Profiles (.conf)</span>
              <span class="badge" style="font-size: 10px;">${wgList.length}</span>
            </button>
            <button type="button" class="cockpit-tab-btn ${curTab === 'openvpn' ? 'active' : ''}" onclick="window.setConfigsTab('openvpn')">
              <span>🛡️</span>
              <span>OpenVPN® Engine &amp; Stealth TCP :443 (.ovpn)</span>
              <span class="${ovInstalled ? 'badge-pass' : 'badge-warn'}" style="font-size: 10px;">${ovInstalled ? `Ready • ${ovList.length}` : `Optional • ${ovList.length}`}</span>
            </button>
            <button type="button" class="cockpit-tab-btn ${curTab === 'all' ? 'active' : ''}" onclick="window.setConfigsTab('all')">
              <span>📂</span>
              <span>All Profiles (${totalFiles})</span>
            </button>
          </div>

          <div id="configs-installed" data-card-id="configs-installed" class="card" style="margin-bottom: 20px;">
            <div class="card-header" role="button" tabindex="0" style="flex-wrap: wrap; gap: 10px; cursor: pointer;" onclick="window.toggleCard('configs-installed')">
              <div>
                <div class="card-title">
                  <span>📁</span>
                  <span>Installed Tunnel Profiles on Router (${totalFiles})</span>
                  <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('configs-list')" title="Learn about Installed Tunnel Profiles on Router">ℹ️ Help</button>
                  ${renderRelatedMenuBtn('configs-list')}
                </div>
                <div class="u-card-sub">View, dry-run verify (<code>🧪 Verify</code>), activate, arm standby failover, or export any stored <code>.conf</code> or <code>.ovpn</code> profile</div>
              </div>
              <div style="display: flex; gap: 6px; flex-wrap: wrap; align-items: center;" onclick="event.stopPropagation();">
                <span class="badge" style="font-size: 10px;">⚡ ${wgList.length} WireGuard®</span>
                <span class="badge badge-amber" style="font-size: 10px;">🛡️ ${ovList.length} OpenVPN®</span>
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-vault')" style="font-size: 11.5px; padding: 5px 10px; color: var(--accent-cyan);" title="Manage Provider Keys &amp; Tokens in place">🔐 Vault Keys</button>
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-core')" style="font-size: 11.5px; padding: 5px 10px;" title="Configure Kill Switch, DNS &amp; Core Settings in place">⚙️ Core &amp; Kill Switch</button>
                <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-autopilot')" style="font-size: 11.5px; padding: 5px 10px; color: var(--status-emerald);" title="Configure Autopilot &amp; Standby in place">⚡ Standby &amp; Failover</button>
                <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('configs-installed')">
                  ${isCardOpen('configs-installed', true) ? '▲ Collapse' : '▼ Expand'}
                </button>
              </div>
            </div>
            ${isCardOpen('configs-installed', true) ? `
            <div style="padding: 10px 18px; background: rgba(0, 180, 216, 0.06); border-bottom: 1px solid var(--border-subtle); font-size: 12px; color: var(--text-muted); line-height: 1.5;">
              <div>💡 <strong>Unified Router Profile Manager:</strong> View, activate, arm standby failover, or delete any <code>.conf</code> or <code>.ovpn</code> file stored on the router directly from this list.</div>
              <div style="margin-top: 4px; color: var(--text-dim);">⚡ <strong>WireGuard® (.conf)</strong> delivers maximum speed &amp; lowest latency for everyday traffic; <strong>OpenVPN® Stealth TCP :443 (.ovpn)</strong> blends into standard HTTPS traffic on restrictive firewalls.</div>
            </div>
            ${totalFiles > 0 ? `
              <div style="padding: 12px 18px; border-bottom: 1px solid var(--border-subtle); background: var(--bg-surface-recessed); display: flex; flex-direction: column; gap: 10px;">
                <div class="u-flex-wrap-gap6">
                  <span style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-right: 4px;">Filter by Type / Status (Multi-Select):</span>
                  ${chipDefs.map(ch => {
                    const isSel = cfgChips.includes(ch.key);
                    return `<button type="button" class="hud-toggle-btn" onclick="window.toggleConfigFilterChip('${ch.key}')" style="font-size: 11px; padding: 3px 9px; border-radius: 999px; background: ${isSel ? 'rgba(0, 180, 216, 0.22)' : 'var(--bg-card)'}; border-color: ${isSel ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; color: ${isSel ? 'var(--accent-cyan)' : 'var(--text-muted)'}; font-weight: ${isSel ? '800' : '600'};">${isSel ? '✓ ' : ''}${ch.label} (${ch.count})</button>`;
                  }).join('')}
                  ${(cfgChips.length > 0 || cfgQuery) ? `<button type="button" class="hud-toggle-btn" onclick="window.clearConfigFilters()" style="font-size: 11px; padding: 3px 9px; color: var(--status-amber);">✕ Reset (${filteredWgList.length + filteredOvList.length}/${totalFiles})</button>` : ''}
                </div>
                <div class="u-flex-center" style="gap: 6px;">
                  <input type="text" id="configs-search-input" class="cockpit-input" placeholder="🔍 Search ${totalFiles} profiles by filename, city, remote endpoint, or protocol..." value="${escapeHtml(state.configsSearchQuery || '')}" style="flex: 1; font-size: 12.5px; padding: 8px 12px;">
                  ${state.configsSearchQuery ? `<button type="button" id="btn-clear-configs-search" class="hud-toggle-btn btn-xs" onclick="window.clearConfigsSearchQuery()" title="Clear profile search" style="padding: 7px 11px; color: var(--text-muted);">✕</button>` : ''}
                </div>
              </div>
            ` : ''}
            <div id="configs-list">
              ${totalFiles === 0 ? `
                <div style="color: var(--text-dim); padding: 22px 18px; text-align: center;">
                  <div style="margin-bottom: 12px;">No custom <code>.conf</code> or <code>.ovpn</code> profiles found on the router yet. Drop <code>.conf</code> or <code>.ovpn</code> files into the dropzone below, or save any server from Select Destination.</div>
                  <div style="display: flex; justify-content: center; gap: 10px; flex-wrap: wrap;">
                    <button id="btn-empty-browse-conf" type="button" class="hud-toggle-btn" onclick="window.openConfigsUploadPicker()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px;">
                      📂 Browse .conf / .ovpn File
                    </button>
                    <button id="btn-empty-browse-servers" type="button" class="hud-toggle-btn" onclick="window.navigate('servers')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 16px;">
                      🌐 Select Destination
                    </button>
                  </div>
                </div>
              ` : (curTab === 'openvpn' && ovList.length === 0 && !cfgQuery && !hasChipFilter ? `
                <div id="configs-empty-ovpn" style="color: var(--text-dim); padding: 22px 18px; text-align: center;">
                  <div style="font-weight: 700; color: var(--text-main); margin-bottom: 6px;">🛡️ No OpenVPN® (<code>.ovpn</code>) profiles uploaded yet.</div>
                  <div style="margin-bottom: 12px; font-size: 12.5px;">Upload an <code>.ovpn</code> profile from your VPN provider to connect over UDP or Stealth TCP :443${ovInstalled ? '' : ' (install the optional OpenVPN® Engine below when ready)'}.</div>
                  <div style="display: flex; justify-content: center; gap: 10px; flex-wrap: wrap;">
                    <button id="btn-empty-upload-ovpn" type="button" class="hud-toggle-btn" onclick="window.openConfigsUploadPicker('.ovpn')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px;">
                      🛡️ Upload .ovpn Profile
                    </button>
                    ${wgList.length > 0 ? `<button type="button" class="hud-toggle-btn" onclick="window.setConfigsTab('wireguard')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 14px;">⚡ View ${wgList.length} WireGuard® Profile${wgList.length === 1 ? '' : 's'}</button>` : ''}
                  </div>
                </div>
              ` : (curTab === 'wireguard' && wgList.length === 0 && !cfgQuery && !hasChipFilter ? `
                <div id="configs-empty-wg" style="color: var(--text-dim); padding: 22px 18px; text-align: center;">
                  <div style="font-weight: 700; color: var(--text-main); margin-bottom: 6px;">⚡ No WireGuard® (<code>.conf</code>) profiles uploaded yet.</div>
                  <div style="margin-bottom: 12px; font-size: 12.5px;">Upload a WireGuard® <code>.conf</code> profile for maximum tunnel throughput and instant failover.</div>
                  <div style="display: flex; justify-content: center; gap: 10px; flex-wrap: wrap;">
                    <button id="btn-empty-upload-wg" type="button" class="hud-toggle-btn" onclick="window.openConfigsUploadPicker('.conf')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px;">
                      ⚡ Upload .conf Profile
                    </button>
                    ${ovList.length > 0 ? `<button type="button" class="hud-toggle-btn" onclick="window.setConfigsTab('openvpn')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 14px;">🛡️ View ${ovList.length} OpenVPN® Profile${ovList.length === 1 ? '' : 's'}</button>` : ''}
                  </div>
                </div>
              ` : (filteredWgList.length === 0 && filteredOvList.length === 0 ? `
                <div style="padding: 20px; text-align: center; color: var(--text-dim); font-size: 12.5px;">
                  No profiles matched your current Search / Filter selection. <button type="button" class="hud-toggle-btn" onclick="window.clearConfigFilters()" style="margin-left: 8px; font-size: 11px; padding: 3px 10px; color: var(--accent-cyan);">✕ Clear Search &amp; Filters</button>
                </div>
              ` : '')))}
              ${filteredWgList.map(c => {
                const isInboundPeer = Boolean(c.isInboundPeer || String(c.relative_path || c.path || '').includes('inbound_server') || String(c.path || '').includes('/server/clients/'));
                const peerName = String(c.filename || '').replace(/\.conf$/i, '');
                const activeProf = String(state.status?.profile || '').trim().toLowerCase().replace(/\.conf$/i, '');
                const cBase = String(c.filename || '').trim().toLowerCase().replace(/\.conf$/i, '');
                const cRelBase = String(c.relative_path || '').trim().toLowerCase().replace(/\.conf$/i, '');
                const isActiveWg = Boolean(c.active || (!state.status?.ovpn_active && activeProf && (activeProf === cBase || activeProf === cRelBase || activeProf.endsWith('/' + cBase))));
                const isStandbyArmed = isStaticConfStandbyArmed(c);
                const cfgProvTag = isInboundPeer ? '' : inferProfileProvider(c).toUpperCase();
                return `
                <div class="card-row">
                  <div style="flex: 1 1 280px; min-width: 240px; overflow-wrap: anywhere;">
                    <div class="u-flex-center-wrap">
                      <span class="badge" style="font-size: 10px;">${isInboundPeer ? '🛩️ Inbound Peer .conf' : '⚡ WireGuard® .conf'}</span>
                      ${cfgProvTag ? `<span class="badge-neutral" style="font-size: 9.5px; padding: 1px 6px; font-family: var(--font-mono);">${escapeHtml(cfgProvTag)}</span>` : ''}
                      <strong style="color: var(--text-main); font-family: var(--font-mono); overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(c.relative_path || c.filename)}</strong>
                      ${isActiveWg ? `<span class="badge-pass" style="font-size: 10px;">🟢 ACTIVE TUNNEL</span>` : ''}
                      ${isStandbyArmed ? `<span class="badge-pass" style="font-size: 10px;">🛡️ STANDBY ARMED</span>` : ''}
                    </div>
                    <div style="font-size: 11px; color: var(--text-dim); margin-top: 2px;" title="Router path: ${escapeHtml(c.path)}">${isInboundPeer ? 'Inbound server peer config' : 'Stored WireGuard® profile'} • ${formatBytes(c.size)}</div>
                  </div>
                  <div class="row-actions-group">
                    ${isInboundPeer ? `
                      <button class="hud-toggle-btn row-cta-primary" onclick="window.openClientModal('${escapeJsAttr(peerName)}')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800;" title="Display scannable mobile QR code & client configuration">
                        📱 QR
                      </button>
                    ` : `
                    <button class="hud-toggle-btn btn-activate-conf row-cta-primary" data-file="${escapeHtml(c.relative_path || c.filename)}" style="background: rgba(0, 180, 216, 0.15); border-color: rgba(0, 180, 216, 0.4); color: var(--accent-cyan); font-weight: 700;">
                      ✈️ Fly with Profile
                    </button>
                    `}
                    <button type="button" class="hud-toggle-btn btn-sm row-more-toggle" aria-expanded="false" onclick="const p=this.parentElement; p.classList.toggle('is-expanded'); this.setAttribute('aria-expanded', p.classList.contains('is-expanded') ? 'true' : 'false');">⋯ More</button>
                    <div class="row-actions-secondary">
                      <button class="hud-toggle-btn" onclick="window.verifySavedConfig('${escapeJsAttr(c.relative_path || c.filename)}')" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4); font-weight: 700;" title="Pre-flight dry-run check: validate keys, endpoint reachability, and LAN IP conflicts">
                        🧪 Verify
                      </button>
                      <button class="hud-toggle-btn" onclick="window.viewConfigModal('${escapeJsAttr(c.relative_path || c.filename)}')" style="color: var(--text-main); border-color: var(--border-subtle); font-weight: 700;" title="View, edit, validate keys, or upgrade this profile from a new file">
                        👁️ View / ✏️ Edit
                      </button>
                      <button class="hud-toggle-btn" onclick="window.exportConfigWithKeys('${escapeJsAttr(c.relative_path || c.filename)}')" title="Export standalone .conf file with vaulted PrivateKey/PresharedKey restored" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.35); font-weight: 700;">
                        📥 Export .conf
                      </button>
                      ${!isInboundPeer ? `
                      <button class="hud-toggle-btn btn-toggle-standby" data-file="${escapeHtml(c.relative_path || c.filename)}" data-standby="${c.is_standby ? 'true' : 'false'}" style="color: ${isStandbyArmed ? 'var(--status-emerald)' : 'var(--text-dim)'}; border-color: ${isStandbyArmed ? 'rgba(16, 185, 129, 0.4)' : 'var(--border-subtle)'}; font-weight: 700;"${(!isStandbyArmed && c.is_standby) ? ' title="Staged for static config mode; not active while an automated provider standby host is armed. Click to clear."' : ''}>
                        ${isStandbyArmed ? '🛡️ Standby (Armed)' : (c.is_standby ? '⏸️ Standby (Staged)' : '⚡ Arm Standby')}
                      </button>
                      ` : ''}
                      <button class="hud-toggle-btn delete-conf-btn" data-file="${escapeHtml(c.relative_path || c.filename)}" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.3);">
                        🗑️ Delete
                      </button>
                    </div>
                  </div>
                </div>
              `;
              }).join('')}
              ${filteredOvList.map(p => {
                const ovProvTag = inferProfileProvider(p).toUpperCase();
                return `
                <div class="card-row">
                  <div style="flex: 1 1 280px; min-width: 240px; overflow-wrap: anywhere;">
                    <div class="u-flex-center-wrap">
                      <span class="badge-warn" style="font-size: 10px;">🛡️ OpenVPN® .ovpn (${escapeHtml((p.proto || 'udp').toUpperCase())})</span>
                      <span class="badge-neutral" style="font-size: 9.5px; padding: 1px 6px; font-family: var(--font-mono);">${escapeHtml(ovProvTag)}</span>
                      <strong style="color: var(--text-main); font-family: var(--font-mono); overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(p.filename)}</strong>
                      <span class="badge-neutral" style="font-size: 10px; font-family: var(--font-mono);">${escapeHtml(p.remote || 'remote')}</span>
                      ${p.active ? `<span class="badge-pass" style="font-size: 10px;">🟢 ACTIVE TUNNEL</span>` : ''}
                    </div>
                    <div style="font-size: 11px; color: var(--text-dim); margin-top: 2px;" title="Router path: ${escapeHtml(p.path || ((COCKPIT_DEFAULTS.PATHS?.OVPN_CONFIG || '/etc/wgopilot/ovpn_config') + '/' + p.filename))}">Stored OpenVPN® profile • ${formatBytes(p.size || 0)}</div>
                  </div>
                  <div class="row-actions-group">
                    <button class="hud-toggle-btn row-cta-primary" ${ovDis} onclick="window.activateOvpn('${escapeJsAttr(p.filename)}', 'openvpn_udp')" style="background: rgba(0, 180, 216, 0.14); border-color: rgba(0, 180, 216, 0.45); color: var(--accent-cyan); font-weight: 700;" title="${ovInstalled ? 'Launch OpenVPN® UDP tunnel with this profile' : 'Install OpenVPN® Engine (~450 KB) below first to launch .ovpn profiles'}">
                      🛡️ Launch UDP
                    </button>
                    <button type="button" class="hud-toggle-btn btn-sm row-more-toggle" aria-expanded="false" onclick="const p=this.parentElement; p.classList.toggle('is-expanded'); this.setAttribute('aria-expanded', p.classList.contains('is-expanded') ? 'true' : 'false');">⋯ More</button>
                    <div class="row-actions-secondary">
                      <button class="hud-toggle-btn" ${ovDis} onclick="window.activateOvpn('${escapeJsAttr(p.filename)}', 'openvpn_tcp')" style="background: rgba(245, 158, 11, 0.14); border-color: rgba(245, 158, 11, 0.45); color: var(--status-amber); font-weight: 700;" title="${ovInstalled ? 'Force TCP Port 443 Stealth mode' : 'Install OpenVPN® Engine (~450 KB) below first to launch Stealth TCP :443'}">
                        🥷 Stealth TCP :443
                      </button>
                      <button class="hud-toggle-btn" onclick="window.verifySavedConfig('${escapeJsAttr(p.filename)}')" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4); font-weight: 700;" title="Pre-flight dry-run check: validate syntax, endpoint reachability, and cipher compatibility">
                        🧪 Verify
                      </button>
                      <button class="hud-toggle-btn" onclick="window.viewConfigModal('${escapeJsAttr(p.filename)}')" style="color: var(--text-main); border-color: var(--border-subtle); font-weight: 700;" title="View, edit, or upgrade this OpenVPN® profile from a new file">
                        👁️ View / ✏️ Edit
                      </button>
                      <button class="hud-toggle-btn" data-action="export-conf" data-name="${escapeHtml(p.name || p.filename)}" onclick="window.exportConfigWithKeys('${escapeJsAttr(p.name || p.filename)}')" title="Export standalone .ovpn profile" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.35); font-weight: 700;">
                        📥 Export
                      </button>
                      <button class="hud-toggle-btn" onclick="window.deleteOvpn('${escapeJsAttr(p.filename)}')" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.3);">
                        🗑️ Delete
                      </button>
                    </div>
                  </div>
                </div>
              `;
              }).join('')}
            </div>
            ` : ''}
          </div>
        `;
      })()}
      </div>

      <div data-route-sec="configs-sec-dropzone" style="display: ${isRouteSectionVisible('configs', 'configs-sec-dropzone') ? '' : 'none'};">
      <div id="configs-dropzone" data-card-id="configs-dropzone" class="card" style="margin-bottom: 20px;">
        <div class="card-header" role="button" tabindex="0" style="cursor: pointer;" onclick="window.toggleCard('configs-dropzone')">
          <div>
            <div class="card-title">
              <span>📥</span> Multi-File Configuration Dropzone (.conf &amp; .ovpn)
              <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('configs-dropzone')" title="Learn about Multi-File Configuration Dropzone">ℹ️ Help</button>
              ${renderRelatedMenuBtn('configs-dropzone')}
              <span class="badge-neutral" style="font-size: 10px; margin-left: 6px;">${totalCfgFiles === 0 ? '⚪ EMPTY' : `📁 ${totalCfgFiles} FILE${totalCfgFiles === 1 ? '' : 'S'} ON ROUTER`}</span>
            </div>
            <div class="u-card-sub">Import 1 or multiple outbound WireGuard® (<code>.conf</code>) or OpenVPN® (<code>.ovpn</code>) client profiles directly from your computer</div>
          </div>
          <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('configs-dropzone')">
            ${dropOpen ? '▲ Collapse' : '▼ Expand'}
          </button>
        </div>
        ${dropOpen ? `
        <div id="dropzone" style="border: 2px dashed rgba(0, 180, 216, 0.4); border-radius: var(--radius-lg); padding: 20px 18px; text-align: center; background: rgba(0, 180, 216, 0.03); cursor: pointer; transition: all 0.2s ease;">
          <div style="font-size: 26px; margin-bottom: 4px;">📂</div>
          <div style="font-weight: 700; font-size: 14.5px; margin-bottom: 3px;">Drag &amp; Drop WireGuard® .conf or OpenVPN® .ovpn files here</div>
          <div class="u-card-sub-mb10" title="Router storage: ${escapeHtml(COCKPIT_DEFAULTS.PATHS.WG_CONFIG)}/custom/outbound_vpn/ (.conf) and ${escapeHtml(COCKPIT_DEFAULTS.PATHS?.OVPN_CONFIG || '/etc/wgopilot/ovpn_config')}/ (.ovpn)">Upload outbound WireGuard® (<code>.conf</code>) or OpenVPN® (<code>.ovpn</code>) client profiles — inbound server peer configs live in Inbound Server Hangar</div>
          <input type="file" id="file-input" multiple accept=".conf,.ovpn" style="display: none;">
          <button type="button" class="hud-toggle-btn" style="margin: 0 auto;" onclick="event.stopPropagation(); (document.querySelector('#configs-dropzone #file-input') || document.getElementById('file-input'))?.click()">
            Browse Files on Computer (.conf / .ovpn)
          </button>
        </div>
        <div id="upload-status-queue" style="margin-top: 10px; font-size: 13px;"></div>
        ` : ''}
      </div>
      </div>

      <div data-route-sec="configs-sec-ovpn" style="display: ${isRouteSectionVisible('configs', 'configs-sec-ovpn') ? '' : 'none'};">
      ${renderOvpnEngineCard('ovpn-engine', false, true)}
      </div>
    `;

    // Dropzone event listeners
    const dropzone = document.getElementById('dropzone');
    const fileInput = document.getElementById('file-input');
    if (dropzone && fileInput) {
      dropzone.addEventListener('click', (e) => {
        if (e.target.closest('button, a, input, select, label')) return;
        fileInput.setAttribute('accept', '.conf,.ovpn');
        fileInput.click();
      });
      dropzone.addEventListener('dragover', (e) => { e.preventDefault(); dropzone.style.background = 'rgba(0, 180, 216, 0.08)'; });
      dropzone.addEventListener('dragleave', () => { dropzone.style.background = 'rgba(0, 180, 216, 0.03)'; });
      dropzone.addEventListener('drop', (e) => {
        e.preventDefault();
        dropzone.style.background = 'rgba(0, 180, 216, 0.03)';
        handleFilesUpload(e.dataTransfer.files);
      });
      fileInput.addEventListener('change', (e) => {
        const picked = Array.from(e.target.files || []);
        e.target.value = '';
        fileInput.setAttribute('accept', '.conf,.ovpn');
        if (picked.length > 0) handleFilesUpload(picked);
      });
    }

    const cfgSearchInput = document.getElementById('configs-search-input');
    if (cfgSearchInput) {
      bindDebouncedSearchInput(cfgSearchInput, {
        key: 'configs-search-input',
        stateField: 'configsSearchQuery',
        delayMs: 120,
        resolveInput: () => document.getElementById('configs-search-input')
      });
    }

    // Bind delete, activate, and standby buttons
    document.querySelectorAll('.delete-conf-btn').forEach(btn => {
      btn.addEventListener('click', () => deleteConfig(btn.getAttribute('data-file')));
    });
    document.querySelectorAll('.btn-activate-conf').forEach(btn => {
      btn.addEventListener('click', () => activateConfig(btn.getAttribute('data-file')));
    });
    document.querySelectorAll('.btn-toggle-standby').forEach(btn => {
      btn.addEventListener('click', () => {
        const fn = btn.getAttribute('data-file');
        const curStandby = btn.getAttribute('data-standby') === 'true';
        toggleStandbyConfig(fn, !curStandby);
      });
    });

  } else if (state.currentRoute === 'diagnostics') {
    container.innerHTML = `
      ${renderRouteSectionPills('diagnostics')}
      ${renderRouteFilterAndExpandHeader('diagnostics')}
      <div id="diag-quick-triage" class="card" style="margin-bottom: 18px; padding: 12px 16px; display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; border-color: rgba(0, 180, 216, 0.35);">
        <div>
          <div style="font-size: 13px; font-weight: 800; color: var(--text-main);">🚑 Quick Triage: What Feels Wrong?</div>
          <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 2px;">
            Launch the targeted check right away (or open <a href="#" onclick="event.preventDefault(); window.openCardPopup('speedtest-main');" class="u-text-cyan">Speedometer</a> / <a href="#" onclick="event.preventDefault(); window.openCardPopup('leak-audit');" class="u-text-cyan">5-Vector Leak Audit</a>)
          </div>
        </div>
        <div class="u-flex-wrap-gap6">
          <button type="button" class="hud-toggle-btn btn-sm" onclick="window.runSystemSelfAnalyzer ? window.runSystemSelfAnalyzer('diag-support-debug') : window.openCardPopup('diag-support-debug')" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 700;" title="Run 12-Point Self-Analyzer for tunnel drops, timeouts, or firewall issues">🔴 Connection Drops → Self-Analyzer</button>
          <button type="button" class="hud-toggle-btn btn-sm" onclick="window.diagTriageSlowSpeeds()" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.4); font-weight: 700;" title="Compare Direct ISP WAN vs. VPN throughput and router CPU load">🐢 Slow Speeds → Bottleneck / Speedtest</button>
          <button type="button" class="hud-toggle-btn btn-sm" onclick="window.diagTriageBlockedOrLeak()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Open VPN vs. WAN Domain Checker (or 5-Vector Security &amp; Leak Audit)">🔍 Site Blocked / Leak Check → Checker</button>
        </div>
      </div>
      <div data-route-sec="diag-sec-recorder" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-recorder') ? '' : 'none'};">
      ${renderRouteSectionHeader('diag-sec-recorder-hdr', '🎙️', '12-Point Self-Analyzer, Support Flight Recorder &amp; Domain Checker', 'Automated root-cause analyzer, RAM-only debug trace recorder, and VPN vs. WAN website/domain checker')}
      ${renderSupportDebugCard('diag-support-debug')}

      <div id="diag-domain-checker" class="card" style="margin-bottom: 24px; padding: 16px 20px; border-color: rgba(0, 180, 216, 0.35);">
        <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; margin-bottom: 12px;">
          <div>
            <div style="font-weight: 800; font-size: 14px; color: var(--text-main); display: flex; align-items: center; gap: 8px;">
              <span>🌐</span> Specific Website, Streaming App, or AI Tool Acting Up?
            </div>
            <div class="u-card-sub-mt3">
              Test how any domain responds over your VPN vs. Direct ISP WAN, detect CDN/stream throttling, and bypass it in 1 click.
            </div>
          </div>
          <a href="#/split-tunnel" onclick="event.preventDefault(); window.navigate('split-tunnel');" class="hud-toggle-btn btn-xs" style="color: var(--accent-cyan); text-decoration: none; font-weight: 700; white-space: nowrap;" title="Open full Split-Tunneling rules &amp; app presets">
            🔀 Full Split-Tunneling →
          </a>
        </div>
        <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: center;">
          <input type="text" id="diag-domain-probe-input" class="cockpit-input" value="${escapeHtml(state.diagDomainProbeDraft ?? state.domainTest?.query ?? '')}" placeholder="e.g. netflix.com, bankofamerica.com, chatgpt.com" oninput="state.diagDomainProbeDraft = this.value" onkeydown="if (event.key === 'Enter') { event.preventDefault(); window.runDiagDomainProbe(); }" style="flex: 1 1 260px; font-family: var(--font-mono); font-size: 13px;">
          <button type="button" id="btn-diag-domain-probe" class="hud-toggle-btn btn-save-setting" onclick="window.runDiagDomainProbe(document.getElementById('diag-domain-probe-input')?.value)" ${state.domainTest?.running ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; padding: 8px 16px;">
            ${state.domainTest?.running ? '⏳ Probing...' : '🔍 Test VPN vs. WAN'}
          </button>
        </div>
        ${renderDomainTestResultHtml({ idPrefix: 'diag', marginBottom: '0', marginTop: '12px' })}
      </div>
      </div>

      <div data-route-sec="diag-sec-bottleneck" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-bottleneck') ? '' : 'none'};">
      ${renderRouteSectionHeader('diag-sec-bottleneck-hdr', '🔎', 'Bottleneck Analyzer, Bandwidth Accounting &amp; Ping Trend', 'Real-time LAN / WAN / VPN bottleneck triage, conflict detection, and RAM-only bandwidth &amp; latency accounting')}
      <!-- Third-Party Routing & DNS Conflict Alert Banner -->
      ${state.conflicts && state.conflicts.length > 0 ? `
        <div class="card" style="margin-bottom: 24px; padding: 18px 20px; background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral);">
          <div style="display: flex; align-items: center; gap: 10px; margin-bottom: 12px;">
            <span style="font-size: 20px;">⚠️</span>
            <div style="font-size: 15px; font-weight: 800; color: var(--status-coral);">Routing / DNS Conflict Detected (${state.conflicts.length})</div>
          </div>
          <div style="display: flex; flex-direction: column; gap: 10px;">
            ${state.conflicts.map(c => `
              <div style="padding: 10px 14px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border-left: 3px solid var(--status-amber);">
                <div style="font-weight: 700; color: var(--text-main); font-size: 13px;">${escapeHtml((c.name || '').toUpperCase())} • ${escapeHtml((c.severity || '').toUpperCase())} PRIORITY</div>
                <div class="u-card-sub-mt3">${escapeHtml(c.message)}</div>
                <div style="font-size: 11.5px; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 4px;">💡 Remedy: ${escapeHtml(c.remedy)}</div>
              </div>
            `).join('')}
          </div>
        </div>
      ` : ''}

      ${renderBottleneckCard('diag-bottleneck')}

      <!-- Bandwidth Accounting & Latency Trend (RAM-only) -->
      ${(() => {
        const u = state.usage;
        const usageOpen = isCardOpen('diag-usage', true);
        if (!u) {
          return `
          <div id="diag-usage" class="card" data-card-id="diag-usage" style="margin-bottom: 24px;">
            ${renderCardHeader({
              id: 'diag-usage',
              icon: '📈',
              title: 'Bandwidth Accounting &amp; Latency Trend',
              subtitle: 'Loading router bandwidth accounting &amp; ping latency history…',
              helpTopic: 'diag-usage',
              relatedKey: 'diag-usage',
              open: usageOpen,
              pinCollapseTopRight: true,
              onToggle: "window.toggleCard('diag-usage')",
              extraRightHtml: `
                <button type="button" class="hud-toggle-btn" onclick="window.fetchRouteData?.('diagnostics')" style="color: var(--accent-cyan); font-weight: 700;">🔄 Retry Loading</button>
              `
            })}
            ${usageOpen ? `<div style="padding: 20px; text-align: center; color: var(--text-dim); font-size: 12.5px;">⏳ Collecting bandwidth accounting &amp; ping response time telemetry… <button type="button" class="hud-toggle-btn btn-xs" onclick="window.fetchRouteData?.('diagnostics')" style="margin-left: 8px; color: var(--accent-cyan);">🔄 Retry</button></div>` : ''}
          </div>`;
        }
        const isRamOnly = u.ram_only !== false;
        const resetDay = Number(u.billing_reset_day ?? state.settings?.billing_reset_day ?? 1);
        return `
        <div id="diag-usage" class="card" data-card-id="diag-usage" style="margin-bottom: 24px;">
          ${renderCardHeader({
            id: 'diag-usage',
            icon: '📈',
            title: 'Bandwidth Accounting &amp; Latency Trend',
            subtitle: isRamOnly
              ? 'Stored in router RAM only (zero flash wear). Counters reset on router reboot.'
              : `Persistent monthly data-cap ledger enabled (billing cycle resets on Day ${escapeHtml(String(resetDay))}; RAM accounting between flushes).`,
            helpTopic: 'diag-usage',
            relatedKey: 'diag-usage',
            open: usageOpen,
            pinCollapseTopRight: true,
            onToggle: "window.toggleCard('diag-usage')",
            extraRightHtml: `
              <button type="button" class="hud-toggle-btn" onclick="window.openQuickSetupModal?.('qs-datacap-saver')" style="color: var(--accent-cyan); font-weight: 700;" title="Configure monthly data cap GB, warning threshold, billing reset day, and Metered WAN Saver">⚙️ Configure Data Cap</button>
              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('speedtest-main')" style="color: var(--accent-cyan); font-weight: 700;" title="Open Real-Time Tunnel Speedometer &amp; Latency in place without leaving Diagnostics">⚡ Open Speedometer</button>
              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-cron')" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan);" title="Configure background sampling interval in Scheduled Maintenance">⏰ Sampling Interval</button>
              <button id="btn-reset-usage" class="hud-toggle-btn" style="color: var(--text-dim);" title="Clear current session counters">🔄 Reset Counters</button>
            `
          })}
          ${usageOpen ? `
          <div style="padding: 20px;">
            ${renderDiagUsageSummaryGrid(u, { compact: false })}
            ${renderDiagUsageChartsHtml(u, { compact: false })}
          </div>
          ` : ''}
        </div>`;
      })()}
      </div>

      <!-- Master Diagnostics & Incident Stream Viewer -->
      <div data-route-sec="diag-sec-logs" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-logs') ? '' : 'none'};">
      ${renderRouteSectionHeader('diag-sec-logs-hdr', '📋', 'Master Diagnostics &amp; Incident Stream', 'Live tracking of tunnel drop alerts, 30-second heartbeat pulses, Autopilot failovers, and kernel logs')}
      ${(() => {
        const activeLogMeta = (() => {
          switch (state.diagnostics.type) {
            case 'heartbeat':
              return {
                label: '💓 Autopilot Latency & Health Heartbeat',
                desc: '30-second triple-ping telemetry across LAN, WAN, and VPN Tunnel',
                emptyIcon: '📡',
                emptyTitle: 'Awaiting Heartbeat Pulses',
                emptyDesc: 'The Autopilot & telemetry heartbeat writes a health pulse to RAM every cycle.'
              };
            case 'autopilot':
              return {
                label: '📋 Autopilot Flight Recorder',
                desc: 'Automatic server failovers, health audits & standby swaps',
                emptyIcon: '✈️',
                emptyTitle: 'Autopilot Incident Log Clear',
                emptyDesc: 'Autopilot has kept connections optimal. No emergency failovers or swaps have been needed.'
              };
            case 'system':
              return {
                label: '📄 System & Kernel Tunnel Log',
                desc: 'System notices and routing service events from your router',
                emptyIcon: '📄',
                emptyTitle: 'No VPN Tunnel Kernel Notices',
                emptyDesc: 'The kernel ring buffer has no recent VPN tunnel warnings or errors.'
              };
            case 'alerts':
            default:
              return {
                label: '🚨 Drop Alerts & Handshake Timeouts',
                desc: 'Live tracking of tunnel drops, stalls, and emergency reconnect events',
                emptyIcon: '🟢',
                emptyTitle: 'No Tunnel Drops Recorded',
                emptyDesc: 'All VPN tunnel handshakes are nominal. The tunnel is rock-solid with zero packet leakage or timeout events.'
              };
          }
        })();

        return `
        <div id="diag-logs" data-card-id="diag-logs" class="card" style="margin-bottom: 24px;">
          ${renderCardHeader({
            id: 'diag-logs',
            icon: '🩺',
            title: 'Master Diagnostics &amp; Incident Stream',
            subtitle: 'Filter and search real-time Drop Alerts, 30-second Heartbeat pulses, Autopilot failover events, and System kernel logs',
            helpTopic: 'diagnostics-stream',
            helpTitle: 'Learn about diagnostics and log streams',
            relatedKey: 'diag-logs',
            open: isCardOpen('diag-logs', true),
            pinCollapseTopRight: true,
            onToggle: "window.toggleCard('diag-logs')",
            extraRightHtml: `
              <div class="cockpit-tab-bar u-mb-0">
                <button type="button" class="cockpit-tab-btn ${state.diagnostics.type === 'alerts' ? 'active' : ''}" onclick="window.setDiagTab('alerts')">🚨 Drop Alerts</button>
                <button type="button" class="cockpit-tab-btn ${state.diagnostics.type === 'heartbeat' ? 'active' : ''}" onclick="window.setDiagTab('heartbeat')">💓 Heartbeat</button>
                <button type="button" class="cockpit-tab-btn ${state.diagnostics.type === 'autopilot' ? 'active' : ''}" onclick="window.setDiagTab('autopilot')">📋 Autopilot</button>
                <button type="button" class="cockpit-tab-btn ${state.diagnostics.type === 'system' ? 'active' : ''}" onclick="window.setDiagTab('system')">📄 System</button>
              </div>
            `
          })}
          ${isCardOpen('diag-logs', true) ? `
          <!-- Active Log Stream Label Banner + Log Retention & Manual Prune Controls -->
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px; padding: 10px 14px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); flex-wrap: wrap; gap: 10px;">
            <div class="u-flex-center-wrap">
              <span class="u-label-caps">Viewing Log Stream:</span>
              <span style="color: var(--accent-cyan); font-weight: 700; font-size: 13px;">${activeLogMeta.label}</span>
              <span class="u-text-115-muted">• ${activeLogMeta.desc}</span>
            </div>
            <div class="u-flex-center-wrap">
              <div style="display: flex; align-items: center; gap: 5px;" title="Automatically prune WGOPilot logs to protect limited router flash & RAM">
                <span style="font-size: 11px; color: var(--text-dim); font-weight: 700;">Auto-Clear:</span>
                <select class="cockpit-select" aria-label="Log Auto-Clear Retention" onchange="window.saveLogRetentionUI(this.value)" style="padding: 3px 8px; font-size: 11.5px;">
                  ${(() => {
                    const curRet = String(state.settings?.log_retention || state.settings?.LOG_RETENTION || '7d').toLowerCase();
                    return [
                      { v: '24h', l: 'Every 24 Hours' },
                      { v: '7d',  l: '7 Days (Default)' },
                      { v: '30d', l: '30 Days' },
                      { v: '365d', l: 'Yearly (365 Days)' },
                      { v: 'reboot', l: 'On Reboot Only' }
                    ].map(o => `<option value="${o.v}" ${curRet === o.v ? 'selected' : ''}>${o.l}</option>`).join('');
                  })()}
                </select>
              </div>
              <button class="hud-toggle-btn" onclick="window.pruneLogsUI('all')" style="padding: 3px 9px; font-size: 11px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.4);" title="Clear all WGOPilot logs now">🧹 Clear Logs Now</button>
              <span class="badge-neutral" style="font-family: var(--font-mono); font-size: 11px;">${(state.diagnostics?.logs || []).length} ${(state.diagnostics?.logs || []).length === 1 ? 'entry' : 'entries'}</span>
              <button class="hud-toggle-btn" onclick="window.setDiagTab('${escapeJsAttr(state.diagnostics?.type || 'alerts')}', '✓ Diagnostic logs refreshed.')" style="padding: 3px 8px; font-size: 11px;" title="Refresh log">🔄 Refresh</button>
            </div>
          </div>

          ${(() => {
            const { allLogs, logQ, logChips, cntErr, cntVpn, cntAp, cntFw, filteredLogs } = getFilteredDiagLogData();
            const diagChipDefs = [
              { key: 'error', label: '🔴 Errors / Warnings', count: cntErr },
              { key: 'vpn', label: '🛡️ VPN Tunnel', count: cntVpn },
              { key: 'autopilot', label: '🤖 Autopilot / Failover', count: cntAp },
              { key: 'firewall', label: '🔥 Firewall / DNS', count: cntFw }
            ];
            return `
              <div style="margin-bottom: 12px; padding: 10px 14px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); display: flex; flex-direction: column; gap: 8px;">
                <div class="u-flex-wrap-gap6">
                  <span style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-right: 4px;">Filter Log Stream (Multi-Select):</span>
                  ${diagChipDefs.map(ch => {
                    const isSel = logChips.includes(ch.key);
                    return `<button type="button" class="hud-toggle-btn" onclick="window.toggleDiagLogFilterChip('${ch.key}')" style="font-size: 11px; padding: 3px 9px; border-radius: 999px; background: ${isSel ? 'rgba(0, 180, 216, 0.22)' : 'var(--bg-card)'}; border-color: ${isSel ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; color: ${isSel ? 'var(--accent-cyan)' : 'var(--text-muted)'}; font-weight: ${isSel ? '800' : '600'};">${isSel ? '✓ ' : ''}${ch.label} (${ch.count})</button>`;
                  }).join('')}
                  ${(logChips.length > 0 || logQ) ? `<button type="button" class="hud-toggle-btn" onclick="window.clearDiagLogFilters()" style="font-size: 11px; padding: 3px 9px; color: var(--status-amber);">✕ Reset (Showing ${filteredLogs.length} of ${allLogs.length})</button>` : ''}
                </div>
                <div class="u-flex-center" style="gap: 8px; flex-wrap: wrap;">
                  <input type="text" id="diag-log-search-input" class="cockpit-input" placeholder="🔍 Search log lines by keyword, IP address, daemon, or event..." value="${escapeHtml(state.diagLogSearchQuery || '')}" style="flex: 1 1 240px; font-size: 12.5px; padding: 7px 12px;">
                  <button type="button" id="btn-copy-filtered-logs" class="hud-toggle-btn btn-sm" onclick="window.copyFilteredDiagLogs(this)" ${filteredLogs.length === 0 ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4); font-weight: 700;" title="Copy all currently shown / filtered log lines to clipboard">📋 Copy Filtered (${filteredLogs.length})</button>
                </div>
              </div>
              <div style="background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-md); padding: 16px; font-family: var(--font-mono); font-size: 12px; max-height: 480px; overflow-y: auto; color: var(--text-main); line-height: 1.6;">
                ${allLogs.length === 0 ? `
                  <div style="text-align: center; padding: 36px 16px; color: var(--text-dim);">
                    <div style="font-size: 32px; margin-bottom: 8px;">${activeLogMeta.emptyIcon}</div>
                    <div style="font-size: 14px; font-weight: 700; color: var(--text-main);">${activeLogMeta.emptyTitle}</div>
                    <div style="font-size: 12px; color: var(--text-muted); margin-top: 6px; max-width: 480px; margin-left: auto; margin-right: auto; line-height: 1.5;">${activeLogMeta.emptyDesc}</div>
                  </div>
                ` : (filteredLogs.length === 0 ? `
                  <div style="text-align: center; padding: 24px 16px; color: var(--text-dim);">
                    No log entries matched your current Search / Filter selection. <button type="button" class="hud-toggle-btn" onclick="window.clearDiagLogFilters()" style="margin-left: 8px; font-size: 11px; padding: 3px 10px; color: var(--accent-cyan);">✕ Clear Search &amp; Filters</button>
                  </div>
                ` : filteredLogs.map(line => `<div>${escapeHtml(line)}</div>`).join(''))}
              </div>
            `;
          })()}
          ` : ''}
        </div>
        `;
      })()}
      </div>

      <!-- UCI & Kernel Configuration Checklist + Log Heuristic Counters -->
      ${(() => {
        const uci = state.uciChecklist || {};
        const rawChecks = Array.isArray(uci.checks)
          ? uci.checks
          : (Array.isArray(uci.items) ? uci.items : (Array.isArray(uci.checklist) ? uci.checklist : null));

        const defaultCheckDefs = [
          { key: 'kernel_module', altKey: 'kmod', label: 'Kernel Module', fallbackDetail: 'kmod-wireguard' },
          { key: 'interface_protocol', altKey: 'proto', label: 'Interface Protocol', fallbackDetail: 'proto=wireguard' },
          { key: 'private_key', altKey: 'privatekey', label: 'Private Key', fallbackDetail: `UCI network.${state.status?.interface || COCKPIT_DEFAULTS.INTERFACE || 'wgopilot'}.private_key` },
          { key: 'tunnel_ip', altKey: 'tunnel_ip_subnet', label: 'Tunnel IP Subnet', fallbackDetail: 'UCI addresses' },
          { key: 'peer_endpoint', altKey: 'endpoint', label: 'Peer Endpoint', fallbackDetail: 'UCI endpoint_host:port' },
          { key: 'peer_pubkey', altKey: 'public_key', label: 'Peer Public Key', fallbackDetail: 'UCI public_key' }
        ];

        const checks = rawChecks && rawChecks.length > 0
          ? rawChecks.map(c => ({
              label: c.label || c.name || c.check || c.item || 'Check',
              ok: c.ok === true || c.passed === true || ['ok', 'pass', 'passed', 'active', 'loaded'].includes(String(c.status || '').toLowerCase()),
              detail: c.detail || c.value || c.message || ''
            }))
          : defaultCheckDefs.map(def => {
              const src = uci.checks || uci;
              const entry = src[def.key] ?? src[def.altKey];
              if (entry && typeof entry === 'object') {
                return {
                  label: entry.label || def.label,
                  ok: entry.ok === true || entry.passed === true || ['ok', 'pass', 'passed'].includes(String(entry.status || '').toLowerCase()),
                  detail: entry.detail || entry.value || entry.message || def.fallbackDetail
                };
              }
              const isOk = entry !== undefined ? Boolean(entry && entry !== 'fail' && entry !== 'missing') : Boolean(state.status.connected || state.status.configured);
              return {
                label: def.label,
                ok: isOk,
                detail: typeof entry === 'string' ? entry : def.fallbackDetail
              };
            });

        const hObj = uci.anomalies || uci.heuristics || uci.counters || uci.log_heuristics || uci;
        const linkFlaps = Number(hObj.link_flaps ?? hObj.flaps ?? 0);
        const hsTimeouts = Number(hObj.handshake_timeouts ?? hObj.timeouts ?? hObj.handshake_errors ?? 0);
        const dnsErrors = Number(hObj.dns_errors ?? hObj.dns_failures ?? 0);

        const okCount = checks.filter(c => c.ok).length;
        const allChecksOk = checks.length > 0 && okCount === checks.length;
        if (!state.cardOpen) state.cardOpen = {};
        if (!Object.prototype.hasOwnProperty.call(state.cardOpen, 'diag-checklist')) {
          if (!allChecksOk) {
            state.cardOpen['diag-checklist'] = true;
            state._diagChecklistAutoExpanded = true;
          }
        } else if (allChecksOk && state._diagChecklistAutoExpanded) {
          state.cardOpen['diag-checklist'] = false;
          state._diagChecklistAutoExpanded = false;
        }
        const chkOpen = isCardOpen('diag-checklist', false);

        return `
          <div data-route-sec="diag-sec-checklist" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-checklist') ? '' : 'none'};">
          ${renderRouteSectionHeader('diag-sec-checklist-hdr', '🔍', 'UCI &amp; Kernel Configuration Checklist', 'Live driver check, router network status, active tunnel keys, and connection counters')}

          <div id="diag-checklist" data-card-id="diag-checklist" class="card" style="margin-bottom: 24px;">
            ${renderCardHeader({
              id: 'diag-checklist',
              icon: '🔍',
              title: 'UCI &amp; Kernel Configuration Checklist',
              subtitle: 'Live driver check, router network status, active tunnel keys, and connection counters',
              helpTopic: 'diag-checklist',
              badgesHtml: `<span class="${okCount === checks.length ? 'badge-pass' : 'badge-warn'}" style="font-size: 10px; margin-left: 8px;">${okCount === checks.length ? '🟢' : '🟡'} ${okCount}/${checks.length} CHECKS OK</span>`,
              open: chkOpen,
              onToggle: "window.toggleCard('diag-checklist')",
              extraRightHtml: `
                <button class="hud-toggle-btn" onclick="window.setDiagTab('${escapeJsAttr(state.diagnostics.type)}', '✓ Re-verified all system & kernel integrity checks.')" style="color: var(--accent-cyan); font-weight: 700;">
                  🔄 Re-Verify Checklist
                </button>
              `
            })}
            ${!chkOpen ? '' : `<div style="padding: 20px;">
              <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 10px; margin-bottom: 18px;">
                ${checks.map(chk => {
                  let fixBtn = '';
                  if (!chk.ok) {
                    const lbl = String(chk.label || '').toLowerCase();
                    if (lbl.includes('private key') || lbl.includes('vault')) {
                      fixBtn = `<button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-vault')" style="font-size: 10.5px; padding: 3px 8px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; margin-top: 5px;">🔑 Open Vault</button>`;
                    } else if (lbl.includes('endpoint') || lbl.includes('pubkey') || lbl.includes('peer')) {
                      fixBtn = `<button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('servers-gate')" style="font-size: 10.5px; padding: 3px 8px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; margin-top: 5px;">🌐 Select Gateway</button>`;
                    } else if (lbl.includes('tunnel ip') || lbl.includes('protocol') || lbl.includes('interface')) {
                      fixBtn = `<button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network')" style="font-size: 10.5px; padding: 3px 8px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; margin-top: 5px;">📐 Edit Network</button>`;
                    } else if (lbl.includes('kernel') || lbl.includes('kmod')) {
                      fixBtn = `<button type="button" class="hud-toggle-btn" onclick="window.runSystemSelfAnalyzer('diag-support-debug')" style="font-size: 10.5px; padding: 3px 8px; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45); font-weight: 700; margin-top: 5px;">🩺 Diagnose Module</button>`;
                    }
                  }
                  return `
                  <div class="card" style="display: flex; justify-content: space-between; align-items: center; padding: 11px 14px; background: var(--bg-surface-recessed); border-color: ${chk.ok ? 'rgba(16, 185, 129, 0.25)' : 'rgba(239, 68, 68, 0.35)'};">
                    <div style="min-width: 0; padding-right: 8px;">
                      <strong style="color: var(--text-main); font-size: 13px;">${escapeHtml(chk.label)}</strong>
                      ${chk.detail ? `<div style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; margin-top: 2px;">${escapeHtml(chk.detail)}</div>` : ''}
                      ${fixBtn}
                    </div>
                    <span class="${chk.ok ? 'badge-pass' : 'badge-fail'}" style="flex-shrink: 0;">
                      ${chk.ok ? '🟢 OK' : '🔴 FAIL'}
                    </span>
                  </div>
                `;
                }).join('')}
              </div>

              <div class="u-label-caps-mb10">
                Recent Connection Stability Counters (From Router System Log — 0 is Ideal)
              </div>
              <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px;">
                <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center;">
                  <div>
                    <div class="u-label-caps">Tunnel Drops</div>
                    <div class="u-text-xs-muted">Disconnect / reconnect events (0 = stable)</div>
                  </div>
                  <span class="${linkFlaps === 0 ? 'badge-pass' : 'badge-warn'}" style="font-family: var(--font-mono); font-size: 13px;">
                    ${linkFlaps === 0 ? '🟢 0' : `🟡 ${linkFlaps}`}
                  </span>
                </div>
                <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center;">
                  <div>
                    <div class="u-label-caps">Handshake Timeouts</div>
                    <div class="u-text-xs-muted">Delayed server key responses (0 = healthy)</div>
                  </div>
                  <span class="${hsTimeouts === 0 ? 'badge-pass' : 'badge-warn'}" style="font-family: var(--font-mono); font-size: 13px;">
                    ${hsTimeouts === 0 ? '🟢 0' : `🟡 ${hsTimeouts}`}
                  </span>
                </div>
                <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center;">
                  <div>
                    <div class="u-label-caps">DNS Lookup Errors</div>
                    <div class="u-text-xs-muted">Website name lookup retries (0 = healthy)</div>
                  </div>
                  <span class="${dnsErrors === 0 ? 'badge-pass' : 'badge-warn'}" style="font-family: var(--font-mono); font-size: 13px;">
                    ${dnsErrors === 0 ? '🟢 0' : `🟡 ${dnsErrors}`}
                  </span>
                </div>
              </div>
              ${renderAnomalySamplesDrawer(hObj)}
            </div>`}
          </div>
          </div>

          <div data-route-sec="diag-sec-tuning" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-tuning') ? '' : 'none'};">
          ${renderRouteSectionHeader('diag-sec-tuning-hdr', '⚡', 'MTU Probe, DNS Race, Workload Optimizer &amp; Flight Data Card', 'Path MTU discovery, encrypted DNS resolver latency race, hardware buffer tuning, and shareable zero-exposure flight data summary')}
          ${renderMtuProbeCard('diag-mtu')}
          ${renderDnsRaceCard('diag-dns-race')}
          ${renderWorkloadOptimizerCard('diag-workload')}
          ${renderHealthCard('diag-healthcard')}
          </div>
        `;
      })()}

      <!-- Enterprise Security & Compliance Posture Audit Card -->
      <div data-route-sec="diag-sec-compliance" style="display: ${isRouteSectionVisible('diagnostics', 'diag-sec-compliance') ? '' : 'none'};">
      ${renderRouteSectionHeader('diag-sec-compliance-hdr', '🏛️', 'Enterprise Security Compliance Audit &amp; Prometheus Telemetry', 'Automated 10-control cryptographic/firewall posture verification and 100% local OpenMetrics / Home Assistant telemetry')}
      ${(() => {
        const comp = state.complianceReport;
        const compOpen = isCardOpen('diag-compliance', false);
        const passed = comp?.passed ?? 0;
        const total = comp?.total ?? 10;
        const grade = comp?.grade || '—';
        return `
          <div id="diag-compliance" data-card-id="diag-compliance" class="card" style="margin-top: 24px;">
            ${renderCardHeader({
              id: 'diag-compliance',
              icon: '🏛️',
              title: 'Enterprise Security &amp; Compliance Audit',
              subtitle: 'Automated 10-control verification (<code>wgopilot audit --report</code>) of kernel crypto, Curve25519 keys, Cabin Seal kill switch, IPv6/DNS shields, and file permissions (0600)',
              helpTopic: 'diag-compliance',
              open: compOpen,
              onToggle: "window.toggleCard('diag-compliance')",
              extraRightHtml: `
                <span class="${!comp ? 'badge-neutral' : (passed >= 9 ? 'badge-pass' : 'badge-warn')}" style="font-size: 10.5px; white-space: nowrap;">
                  ${!comp ? '⚪ EXPAND TO EVALUATE' : `GRADE ${escapeHtml(grade)} (${passed}/${total} PASSED)`}
                </span>
                <button class="hud-toggle-btn" onclick="window.downloadComplianceReport()" style="color: var(--accent-cyan); font-weight: 700; padding: 6px 12px; white-space: nowrap;">
                  📥 Download Report (.txt)
                </button>
              `
            })}
            ${!compOpen ? '' : `
              <div style="padding: 16px 20px;">
                ${!comp ? `<div style="color: var(--text-dim);">Loading compliance posture evaluation...</div>` : `
                  <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(290px, 1fr)); gap: 10px;">
                    ${(comp.controls || []).map(ctrl => `
                      <div class="card" style="padding: 11px 14px; background: var(--bg-surface-recessed); border-left: 3px solid ${ctrl.ok ? 'var(--status-emerald)' : 'var(--status-amber)'};">
                        <div class="u-flex-between-wrap">
                          <strong style="font-size: 13px; color: var(--text-main); flex: 1 1 160px;">${escapeHtml(ctrl.name)}</strong>
                          <span class="${ctrl.ok ? 'badge-pass' : 'badge-warn'}" style="font-size: 10px; flex-shrink: 0;">${ctrl.ok ? 'PASS' : 'WARN'}</span>
                        </div>
                        <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 4px; font-family: var(--font-mono); overflow-wrap: anywhere;">${escapeHtml(ctrl.detail)}</div>
                      </div>
                    `).join('')}
                  </div>
                `}
              </div>
            `}
          </div>
        `;
      })()}

      <!-- Prometheus / Home Assistant Telemetry Exporter Card -->
      ${(() => {
        const met = state.metricsData;
        const metOpen = isCardOpen('diag-prometheus', false);
        return `
          <div id="diag-prometheus" data-card-id="diag-prometheus" class="card" style="margin-top: 24px;">
            ${renderCardHeader({
              id: 'diag-prometheus',
              icon: '📈',
              title: 'Prometheus® &amp; Home Assistant™ Telemetry',
              subtitle: '100% local, on-demand OpenMetrics output (<code>wgopilot metrics</code>) — nothing is sent or exposed in the background unless you manually copy or poll on your LAN',
              helpTopic: 'diag-prometheus',
              open: metOpen,
              onToggle: "window.toggleCard('diag-prometheus')",
              extraRightHtml: `
                <span class="badge-pass" style="font-size: 10px;">🔒 100% LOCAL • ON-DEMAND ONLY</span>
                <button class="hud-toggle-btn" onclick="window.refreshPrometheusMetrics()" style="padding: 6px 12px; font-weight: 700;" title="Refresh Prometheus telemetry">
                  🔄 Refresh
                </button>
                <button class="hud-toggle-btn" onclick="window.copyPrometheusMetrics()" style="color: var(--accent-cyan); font-weight: 700; padding: 6px 12px;">
                  📋 Copy Metrics
                </button>
              `
            })}
            ${!metOpen ? '' : `
              <div style="padding: 16px 20px;">
                <pre style="margin: 0; padding: 14px; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); font-family: var(--font-mono); font-size: 11.5px; color: var(--text-main); overflow-x: auto; line-height: 1.55;">${escapeHtml(met?.prometheus_text || '# Run wgopilot metrics on router CLI')}</pre>
              </div>
            `}
          </div>
        `;
      })()}
      </div>
    `;

    document.getElementById('btn-reset-usage')?.addEventListener('click', resetUsageCounters);
    const diagLogInput = document.getElementById('diag-log-search-input');
    if (diagLogInput) {
      bindDebouncedSearchInput(diagLogInput, {
        key: 'diag-log-search-input',
        stateField: 'diagLogSearchQuery',
        delayMs: 120,
        resolveInput: () => document.getElementById('diag-log-search-input')
      });
    }

  } else if (state.currentRoute === 'split-tunnel') {
    const devices = state.splitTunnel?.devices || [];
    const rules = state.splitTunnel?.rules || [];
    const domains = state.splitTunnel?.domains || [];
    const ifaces = Array.isArray(state.interfaces) ? state.interfaces : [];

    const devCardOpen = isCardOpen('split-devices');
    const domCardOpen = isCardOpen('split-domains');
    const ifaceCardOpen = isCardOpen('split-interfaces');

    container.innerHTML = `
      ${renderRouteSectionPills('split-tunnel')}
      ${renderRouteFilterAndExpandHeader('split-tunnel')}
      <!-- Card 1: Connected LAN Device Split-Tunneling -->
      <div data-route-sec="split-sec-devices" style="display: ${isRouteSectionVisible('split-tunnel', 'split-sec-devices') ? '' : 'none'};">
      ${renderRouteSectionHeader('split-sec-devices-hdr', '📱', 'Connected LAN Device Split-Tunneling', 'Choose which devices use the VPN, bypass straight to your normal internet, stay locked to VPN-only, or pause on a bedtime schedule')}
      <div id="split-devices" data-card-id="split-devices" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'split-devices',
          icon: '📱',
          title: 'Connected LAN Device Split-Tunneling',
          subtitle: 'Choose per-device rules (VPN Tunnel, Direct Internet Bypass, VPN-Only Lock, or Internet Pause), view live connections, or set a bedtime schedule',
          helpTopic: 'split-tunnel-devices',
          helpTitle: 'Learn about device IP split-tunneling',
          relatedKey: 'split-devices',
          open: devCardOpen,
          onToggle: "window.toggleCard('split-devices')",
          extraRightHtml: `
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-dns-race')" style="color: var(--accent-cyan); font-size: 11.5px;" title="Benchmark &amp; switch DNS resolvers in place">⚡ DNS Race</button>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-advanced')" style="color: var(--accent-cyan); font-size: 11.5px;" title="Configure Smart-TV Port 53 Intercept, DoH/DoT &amp; QUIC Shields in place">🔬 DNS &amp; QUIC Shield</button>
            <button id="btn-resync-rules" class="hud-toggle-btn" title="Re-apply saved bypass rules to the routing table">🔁 Re-sync</button>
            ${rules.length > 0 ? '<button id="btn-clear-devices" class="hud-toggle-btn" style="color: var(--status-coral);" title="Remove every device bypass rule">🧹 Clear all</button>' : ''}
            <button id="btn-refresh-devices" class="hud-toggle-btn" style="color: var(--accent-cyan); font-weight: 700;">🔄 Refresh Devices</button>
          `
        })}

        ${!devCardOpen ? '' : `<div style="padding: 20px;">
          ${renderSplitDevicesCoreSection({ compact: false })}
        </div>`}
      </div>
      </div>

      <!-- Card 2: 1-Click App & Domain Presets (Inline 3-Level Tree Manager) -->
      <div data-route-sec="split-sec-presets" style="display: ${isRouteSectionVisible('split-tunnel', 'split-sec-presets') ? '' : 'none'};">
      ${renderRouteSectionHeader('split-sec-presets-hdr', '🌳', '1-Click App &amp; Domain Bypass Tree Manager', 'Expand to select streaming, banking, AI, or gaming groups, apps, and domains directly in a 3-level tree')}
      ${(() => {
        const spOpen = isCardOpen('split-presets');
        const treeGroups = getBypassTreeData();
        return `
      <div id="split-presets" data-card-id="split-presets" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'split-presets',
          icon: '🌳',
          title: '1-Click App &amp; Domain Presets',
          subtitle: 'Expand to select streaming, banking, AI, or gaming groups, apps, and domains directly in a 3-level tree',
          helpTopic: 'split-presets',
          relatedKey: 'split-presets',
          badgesHtml: `<span class="badge-neutral" style="font-size: 10px; margin-left: 8px; color: var(--accent-cyan);">🌳 ${treeGroups.length} GROUPS</span>`,
          open: spOpen,
          onToggle: "window.toggleCard('split-presets')",
          extraRightHtml: `
            <button class="hud-toggle-btn btn-muted" onclick="window.resetServicePresetsUI()" style="padding: 7px 11px; font-size: 11.5px;" title="Restore default Groups, Apps &amp; Domains">
              🔄 Reset Defaults
            </button>
          `
        })}
        ${!spOpen ? '' : `<div id="split-presets-inline-host" style="padding: 18px 20px;">
          ${renderBypassTreePopupContent('', { inPopup: false })}
        </div>`}
      </div>`;
      })()}
      </div>

      <!-- Card 3: Custom Domain & App Bypass Rules -->
      <div data-route-sec="split-sec-domains" style="display: ${isRouteSectionVisible('split-tunnel', 'split-sec-domains') ? '' : 'none'};">
      ${renderRouteSectionHeader('split-sec-domains-hdr', '🔀', 'Custom Domain &amp; App Bypass Rules', 'Discover all domains for an app, compare VPN vs. WAN response, or add custom domain/IP bypass rules')}
      ${renderSplitDomainsCard({ inPopup: false })}
      </div>

      <!-- Card 4: Whole Interface & SSID Bypass (Guest Wi-Fi / IoT VLAN) -->
      <div data-route-sec="split-sec-interfaces" style="display: ${isRouteSectionVisible('split-tunnel', 'split-sec-interfaces') ? '' : 'none'};">
      ${renderRouteSectionHeader('split-sec-interfaces-hdr', '📶', 'Network Interface &amp; Wi-Fi SSID Bypass', 'Route an entire router network interface (such as Guest Wi-Fi or IoT VLAN) directly out physical WAN')}
      ${renderSplitInterfacesCard({ inPopup: false })}
      </div>
    `;

    bindSplitDevicesCardEvents(container);
    bindSplitDomainsCardEvents(container);
    bindSplitInterfacesCardEvents(container);
    syncBypassTreeCheckboxes(container);
    document.getElementById('btn-refresh-devices')?.addEventListener('click', async () => {
      await fetchRouteData('split-tunnel');
      showToast('✓ Connected LAN devices list refreshed.', 'info');
    });
    document.getElementById('btn-resync-rules')?.addEventListener('click', async () => {
      try { await ubus.call('wgopilot', 'resyncBypassRules'); showToast('Bypass rules re-synced.', 'success'); } catch (e) { showToast(e.message, 'error'); }
      fetchRouteData('split-tunnel');
    });
    document.getElementById('btn-clear-devices')?.addEventListener('click', () => clearBypasses('clearDeviceBypasses', 'device'));
    document.querySelectorAll('.btn-preset-add').forEach(btn => {
      btn.addEventListener('click', () => addServicePreset(btn.getAttribute('data-preset')));
    });

  } else if (state.currentRoute === 'settings') {
    const activeSetSec = getRouteActiveSection('settings');
    const isCoreTopVisible = isRouteSectionVisible('settings', ['settings-sec-tunnel', 'settings-sec-network']);
    const isCoreTailVisible = isRouteSectionVisible('settings', ['settings-sec-shield', 'settings-sec-appearance', 'settings-sec-stealth']);
    const pfOpen = activeSetSec === 'settings-sec-vault' || isCardOpen('settings-portforward');
    const aliasesOpen = activeSetSec === 'settings-sec-vault' || isCardOpen('settings-aliases');
    const vaultOpen = activeSetSec === 'settings-sec-vault' || isCardOpen('settings-vault');

    container.innerHTML = `
      ${renderRouteSectionPills('settings')}
      ${renderRouteFilterAndExpandHeader('settings')}
      <div data-route-sec="settings-core-top" style="display: ${isCoreTopVisible ? '' : 'none'};">
        ${settingsRowsHtml(false)}
      </div>

      <div data-route-sec="settings-sec-vault" style="display: ${isRouteSectionVisible('settings', 'settings-sec-vault') ? '' : 'none'};">
      ${renderRouteSectionHeader('settings-sec-vault-hdr', '🔐', 'Hardware Credential Vault, Custom Aliases &amp; Port Forwarding', 'Encrypted key &amp; token storage, custom destination shortcuts, and automatic game/app port forwarding')}
      <div id="settings-vault" data-card-id="settings-vault" class="card" style="margin-bottom: 20px;">
        ${renderSettingsVaultCard({ inPopup: false, forceOpen: vaultOpen, bareWrapper: true })}
      </div>
      ${renderSettingsAliasesCard({ inPopup: false, forceOpen: aliasesOpen })}
      </div>

      <div data-route-sec="settings-sec-vault-pf" style="display: ${isRouteSectionVisible('settings', 'settings-sec-vault') ? '' : 'none'};">
      ${renderSettingsPortForwardCard({ inPopup: false, forceOpen: pfOpen })}
      </div>

      <div data-route-sec="settings-core-tail" style="display: ${isCoreTailVisible ? '' : 'none'};">
        ${settingsRowsHtml(false, '', 'tail')}
      </div>

      <div data-route-sec="settings-sec-advanced" style="display: ${isRouteSectionVisible('settings', 'settings-sec-advanced') ? '' : 'none'};">
      ${renderRouteSectionHeader('settings-sec-advanced-hdr', '🔬', 'Advanced Kernel Avionics, Software Updates &amp; Report Cleanup', 'Custom WireGuard® &amp; OpenVPN® ports, DNS shields, software updates, and temporary file cleanup')}
      ${renderAdvancedSettingsCard()}
      ${(() => {
        const u = state.updateInfo || {};
        const curVer = u.current_version || COCKPIT_DEFAULTS.APP_FALLBACK_VER;
        const latVer = u.latest_version || curVer;
        const avail = !!u.update_available;
        const autoOn = !!u.auto_update;
        return `
        <div id="settings-software-updates-summary" class="card" style="margin-top: 20px; margin-bottom: 20px; padding: 14px 20px;">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
              <strong style="font-size: 13.5px; color: var(--text-main);">⬆️ Software Version &amp; Update Mode</strong>
              <span class="${avail ? 'badge-warn' : 'badge-pass'}" style="font-size: 10px;">
                ${avail ? `⬆️ UPDATE v${escapeHtml(latVer)} AVAILABLE` : `🟢 v${escapeHtml(curVer)} UP TO DATE`}
              </span>
              <span class="badge-neutral" style="font-size: 10.5px;">
                ${autoOn ? '🟢 AUTO-UPDATE: ON' : '🔵 MANUAL (1-CLICK)'}
              </span>
            </div>
            <div class="u-flex-center-wrap" style="gap: 8px;">
              <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.openCardPopup('software-updates')" title="Open full Software Version &amp; Update Mode controls in place">⬆️ Open Software Updates</button>
            </div>
          </div>
        </div>`;
      })()}
      ${renderReportCleanupCard('settings-report-cleanup')}
      </div>
    `;

    bindSettingsHandlers();
    enhanceLedDeviceControl(container);
    bindSettingsPortForwardCardEvents(container);
    bindSettingsAliasesCardEvents(container);

  } else if (state.currentRoute === 'maintenance') {
    const m = state.maintenance;
    if (!m.loaded) {
      container.innerHTML = `<div class="card" style="color: var(--text-dim);">⏳ Reading Autopilot, standby, firewall and scheduler status…</div>`;
    } else {
      const ap = m.autopilot || {}, sb = m.standby || {};
      container.innerHTML = `
        ${renderRouteFilterAndExpandHeader('maintenance')}
        <div data-route-sec="maint-sec-watchdog" style="display: ${isRouteSectionVisible('maintenance', 'maint-sec-watchdog') ? '' : 'none'};">
        ${renderRouteSectionHeader('maint-sec-watchdog-hdr', '✈️', 'Autopilot &amp; Warm Standby Failover', 'Automated tunnel health checks, congestion/loss failover, time-of-day city rotation schedule, and pre-armed standby peer switching')}
        <div id="maint-watchdog-group" data-card-id="maint-watchdog-group" class="card" style="margin-bottom: 20px;">
          ${renderCardHeader({
            id: 'maint-watchdog-group',
            icon: '✈️',
            title: 'Autopilot &amp; Warm Standby',
            subtitle: 'Automated tunnel health checks, congestion/loss failover, time-of-day server rotation, and pre-armed standby peer switching',
            helpTopic: 'maint-autopilot',
            helpTitle: 'Learn about Autopilot & Warm Standby',
            relatedKey: 'maint-autopilot',
            open: isCardOpen('maint-watchdog-group', true),
            pinCollapseTopRight: true,
            onToggle: "window.toggleCard('maint-watchdog-group')",
            extraRightHtml: `
              <span class="${ap.enabled ? 'badge-pass' : 'badge-neutral'}">${ap.enabled ? '✈️ AUTOPILOT ON' : '✈️ AUTOPILOT OFF'}</span>
              <span class="${sb.ready ? 'badge-pass' : 'badge-warn'}">${sb.ready ? '⚡ STANDBY ARMED' : '⚡ NOT ARMED'}</span>
            `
          })}
          ${isCardOpen('maint-watchdog-group', true) ? renderMaintAutopilotCard({ inPopup: false }) : ''}
        </div>
        </div>

        <div data-route-sec="maint-sec-repair" style="display: ${isRouteSectionVisible('maintenance', 'maint-sec-repair') ? '' : 'none'};">
        ${renderRouteSectionHeader('maint-sec-repair-hdr', '🛠️', 'Self-Healing Repair Wizard, Software Updates &amp; Network Restart', '5-step automated connection &amp; firewall repair check, software updates, and full network restart')}
        ${renderMaintRepairCard({ inPopup: false })}

        ${renderSoftwareUpdatesCard('software-updates')}

        <div id="maint-restart" class="card" style="margin-top: 20px;">
          <div class="card-header">
            <div>
              <div class="card-title"><span>🔄</span> Restart Network &amp; VPN Tunnel <button class="card-help-btn" onclick="window.showHelpModal('maint-repair')" title="Learn about network &amp; tunnel restart">ℹ️ Help</button> ${renderRelatedMenuBtn('maint-repair')}</div>
              <div class="u-card-sub">Reloads OpenWrt® networking and bounces the tunnel. The page pauses for about 15 seconds.</div>
            </div>
            <div class="u-flex-center-wrap">
              <button id="btn-restart-network" class="hud-toggle-btn btn-danger">Restart now</button>
            </div>
          </div>
        </div>
        </div>

        <div data-route-sec="maint-sec-cron" style="display: ${isRouteSectionVisible('maintenance', 'maint-sec-cron') ? '' : 'none'};">
        ${renderRouteSectionHeader('maint-sec-cron-hdr', '⏰', 'Scheduled Maintenance &amp; Daily Flight Windows (Cron)', 'Configure background Autopilot, Server Cache, Airport DB, RAM Bandwidth Accounting, and Daily Flight Windows')}
        ${renderMaintCronCard({ inPopup: false })}
        </div>

        <div data-route-sec="maint-sec-firewall" style="display: ${isRouteSectionVisible('maintenance', 'maint-sec-firewall') ? '' : 'none'};">
        ${renderRouteSectionHeader('maint-sec-firewall-hdr', '🧱', 'Firewall &amp; Kill-Switch Integrity Audit', 'Verify VPN firewall zone bindings, LAN-to-VPN forwarding, and Cabin Seal strict kill-switch rules')}
        ${renderMaintFirewallCard({ inPopup: false })}
        </div>
      `;
      bindMaintAutopilotCardEvents(container);
      bindMaintFirewallCardEvents(container);
      document.getElementById('btn-restart-network')?.addEventListener('click', async () => {
        if (await showCockpitConfirm('Restart the router network stack now? Active connections will pause for ~15 seconds.', { title: '🔄 Restart Network & VPN Tunnel', confirmText: 'Restart Now', danger: true })) maintAction('restartNetwork');
      });
    }

  }
  return true;
}

// ==============================================================================
// Shared Full-Page & In-Place Popup Card Renderers + Event Binders (B-06, B-07, W-01)
// ==============================================================================

export function getProviderBrandMeta(provKey) {
  const k = String(provKey || '').toLowerCase();
  if (k === 'custom') {
    return { key: 'custom', label: 'Custom Outbound (.conf / .ovpn)', icon: '📁', supportsTokens: false };
  }
  const meta = getProviderMeta(k);
  const ext = PROVIDER_BRAND_CATALOG?.[k];
  if (meta || ext) {
    return {
      key: k,
      label: ext?.label || meta?.name || k.toUpperCase(),
      icon: ext?.icon || meta?.icon || '🧭',
      supportsTokens: Boolean(meta?.supports_tokens ?? ext?.supportsTokens)
    };
  }
  return { key: k, label: k ? k.toUpperCase() : 'Not Configured', icon: '🧭', supportsTokens: false };
}
window.getProviderBrandMeta = getProviderBrandMeta;
export { normalizeVaultProviderRows };

const MULTI_CODE_AIRPORT_ALIASES = Object.freeze({
  nrt: 'tokyo:jp',
  hnd: 'tokyo:jp',
  tyo: 'tokyo:jp',
  chi: 'chicago:us',
  ord: 'chicago:us',
  mdw: 'chicago:us',
  lon: 'london:gb',
  lhr: 'london:gb',
  lgw: 'london:gb',
  dal: 'dallas:us',
  dfw: 'dallas:us',
  nyc: 'new-york:us',
  jfk: 'new-york:us',
  ewr: 'new-york:us',
  lax: 'los-angeles:us',
  was: 'ashburn:us',
  iad: 'ashburn:us',
  par: 'paris:fr',
  cdg: 'paris:fr',
  fra: 'frankfurt:de',
  ber: 'berlin:de',
  mil: 'milan:it',
  rom: 'rome:it',
  sao: 'sao-paulo:br',
  sel: 'seoul:kr',
  sin: 'singapore:sg',
  clt: 'charlotte:us',
  atl: 'atlanta:us',
  mia: 'miami:us',
  sfo: 'san-francisco:us',
  sea: 'seattle:us',
  den: 'denver:us',
  phx: 'phoenix:us',
  bos: 'boston:us',
  yyz: 'toronto:ca',
  yvr: 'vancouver:ca',
  yul: 'montreal:ca',
  ams: 'amsterdam:nl',
  mad: 'madrid:es',
  bcn: 'barcelona:es',
  zrh: 'zurich:ch',
  sto: 'stockholm:se',
  syd: 'sydney:au',
  mel: 'melbourne:au'
});

function buildCityCodeLookups() {
  const rawCityCodes = (state.destinationCityCodes && typeof state.destinationCityCodes === 'object') ? state.destinationCityCodes : {};
  const cityCodeToTarget = {};
  const cityCcToCodes = {};
  const addCodeMapping = (codeKey, targetVal) => {
    const ck = String(codeKey || '').trim().toLowerCase();
    const tv = String(targetVal || '').trim().toLowerCase();
    if (!ck || !tv) return;
    cityCodeToTarget[ck] = tv;
    const shortCode = ck.includes('-') ? ck.split('-').pop() : '';
    if (shortCode && !cityCodeToTarget[shortCode]) cityCodeToTarget[shortCode] = tv;
    if (!cityCcToCodes[tv]) cityCcToCodes[tv] = [];
    if (!cityCcToCodes[tv].includes(ck)) cityCcToCodes[tv].push(ck);
  };
  Object.entries(rawCityCodes).forEach(([k, v]) => {
    if (Array.isArray(v)) {
      v.forEach(item => addCodeMapping(item, k));
    } else if (typeof v === 'string') {
      const kl = k.toLowerCase();
      const vl = v.toLowerCase();
      if (kl.includes(':') && !vl.includes(':')) addCodeMapping(vl, kl);
      else addCodeMapping(kl, vl);
    }
  });
  return { cityCodeToTarget, cityCcToCodes };
}

export function inferProfileProvider(cfg) {
  const explicit = String(cfg?.provider || '').trim().toLowerCase();
  if (explicit) return explicit;
  const raw = String(cfg?.relative_path || cfg?.path || cfg?.filename || '').trim().toLowerCase();
  if (/inbound_server|\/server\/clients\//.test(raw)) return 'inbound';
  const known = ['nordvpn', 'surfshark', 'mullvad', 'protonvpn', 'pia'];
  for (const k of known) {
    if (raw.includes(`/${k}/`) || raw.startsWith(`${k}/`) || raw.startsWith(`${k}_`) || raw.startsWith(`${k}-`)) {
      return k;
    }
  }
  if (raw.includes('nordhold') || (raw.includes('nord') && !raw.includes('nordic'))) return 'nordvpn';
  if (raw.includes('surfshark')) return 'surfshark';
  if (raw.includes('mullvad')) return 'mullvad';
  if (raw.includes('proton')) return 'protonvpn';
  if (/\bpia[_-]/.test(raw) || /\/pia\//.test(raw) || /^pia\./.test(raw)) return 'pia';
  return 'custom';
}
window.inferProfileProvider = inferProfileProvider;

export function isTargetAvailableInDestinations(targetStr, destinations = state.destinations) {
  if (!Array.isArray(destinations) || destinations.length === 0) return true;
  let t = String(targetStr || '').trim().toLowerCase();
  if (!t || t === 'off') return true;
  if (t.includes('.')) return true;
  const { cityCodeToTarget } = buildCityCodeLookups();
  const combined = Object.assign({}, MULTI_CODE_AIRPORT_ALIASES, cityCodeToTarget, state.aliases || {}, state.userAliases || {});
  if (combined[t]) t = String(combined[t]).trim().toLowerCase();
  const parts = t.split(':');
  const cityNorm = normDestToken(parts[0] || '');
  let ccNorm = String(parts[1] || '').replace(/[^a-z]/g, '').slice(0, 2);
  if (ccNorm === 'uk') ccNorm = 'gb';
  if (!cityNorm && !ccNorm) return true;
  const cityFlat = cityNorm.replace(/-/g, '');
  return destinations.some(d => {
    if (!d) return false;
    const dCode = String(d.code || '').toLowerCase();
    const dNameNorm = normDestToken(d.name || '');
    if (ccNorm && dCode !== ccNorm) return false;
    if (!cityNorm) return Boolean(ccNorm && dCode === ccNorm);
    if (dCode === cityNorm || (cityNorm === 'uk' && dCode === 'gb') || dNameNorm === cityNorm) return true;
    return Array.isArray(d.cities) && d.cities.some(c => {
      const cLower = normDestToken(c);
      return cLower === cityNorm || cLower.startsWith(`${cityNorm}-`) || (cityFlat.length >= 3 && cLower.replace(/-/g, '') === cityFlat);
    });
  });
}
window.isTargetAvailableInDestinations = isTargetAvailableInDestinations;

function renderTargetUnavailableBadge(targetProv) {
  const provKey = String(targetProv || state.destinationsProvider || state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
  const label = getProviderBrandMeta(provKey)?.label || (provKey ? provKey.toUpperCase() : 'this provider');
  return `<span class="badge-warn" style="font-size: 10px; padding: 2px 6px; margin-left: 4px; white-space: nowrap;" title="Saved targets stay portable across providers, but this destination is not in the active ${escapeHtml(label)} catalog">⚠️ Not available on ${escapeHtml(label)}</span>`;
}

export function buildDestinationCatalogView(rawQuery = state.destSearchQuery) {
  const rawQ = String(rawQuery || '').trim().normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
  const rawQNorm = rawQ.replace(/\s+/g, '-');
  const cityToAirport = {};
  const primaryAp = (state.airports && Object.keys(state.airports).length > 0) ? state.airports : (state.aliases || {});
  Object.entries(primaryAp).forEach(([code, target]) => {
    if (code.length === 3 && target && String(target).includes(':')) {
      cityToAirport[String(target).toLowerCase()] = code.toUpperCase();
    }
  });
  Object.entries(MULTI_CODE_AIRPORT_ALIASES).forEach(([code, target]) => {
    const key = String(target).toLowerCase();
    if (!cityToAirport[key]) cityToAirport[key] = code.toUpperCase();
  });
  const { cityCodeToTarget, cityCcToCodes } = buildCityCodeLookups();
  const userAliasEntries = Object.entries(state.userAliases || {});
  const combinedAliases = Object.assign({}, MULTI_CODE_AIRPORT_ALIASES, state.aliases || {}, state.userAliases || {});
  let aliasCity = '', aliasCountry = '', matchedAliasKey = '';
  let isExactAliasQuery = false;
  if (rawQ && combinedAliases[rawQ]) {
    const parts = String(combinedAliases[rawQ]).split(':');
    aliasCity = (parts[0] || '').toLowerCase();
    aliasCountry = (parts[1] || '').toLowerCase();
    matchedAliasKey = rawQ;
    isExactAliasQuery = true;
  } else if (rawQ && cityCodeToTarget[rawQ]) {
    const parts = String(cityCodeToTarget[rawQ]).split(':');
    aliasCity = (parts[0] || '').toLowerCase();
    aliasCountry = (parts[1] || '').toLowerCase();
    matchedAliasKey = rawQ;
    isExactAliasQuery = true;
  } else if (rawQ.length >= 2) {
    const prefixAlias = userAliasEntries.find(([k]) => k.toLowerCase().startsWith(rawQ));
    if (prefixAlias && prefixAlias[1]) {
      const parts = String(prefixAlias[1]).split(':');
      aliasCity = (parts[0] || '').toLowerCase();
      aliasCountry = (parts[1] || '').toLowerCase();
      matchedAliasKey = prefixAlias[0].toLowerCase();
    }
  }
  const matchesAliasCity = (cLower, dCodeLower) => Boolean(
    aliasCity &&
    (cLower === aliasCity || cLower.startsWith(`${aliasCity}-`)) &&
    (!aliasCountry || aliasCountry === dCodeLower)
  );
  const matchesProviderCityCode = (cLower, dCodeLower) => {
    if (!rawQ) return false;
    const provCodes = cityCcToCodes[`${cLower}:${dCodeLower}`] || [];
    return provCodes.some(pc => pc === rawQ || pc.endsWith(`-${rawQ}`) || (rawQ.length >= 2 && pc.startsWith(rawQ)));
  };
  const isCityMatchedInCountry = (c, dCodeLower) => {
    if (!rawQ) return false;
    const cLower = String(c || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    const cSpaced = cLower.replace(/-/g, ' ');
    const iata = (cityToAirport[`${cLower}:${dCodeLower}`] || '').toLowerCase();
    if (matchesAliasCity(cLower, dCodeLower)) return true;
    if (matchesProviderCityCode(cLower, dCodeLower)) return true;
    if (iata && iata === rawQ) return true;
    if (rawQ.length >= 2 && (cLower === rawQ || cLower === rawQNorm || cSpaced === rawQ)) return true;
    if (rawQ.length >= 3 && (cLower.startsWith(rawQ) || cLower.startsWith(rawQNorm) || cSpaced.startsWith(rawQ) || cLower.includes(rawQNorm))) return true;
    return false;
  };
  const isoQuery = rawQ === 'uk' ? 'gb' : rawQ;
  const filtered = (state.destinations || []).filter(d => {
    if (!d) return false;
    if (!rawQ) return true;
    const dCode = String(d.code || '').toLowerCase();
    const dName = String(d.name || '').normalize('NFD').replace(/[\u0300-\u036f]/g, '').toLowerCase();
    if (aliasCountry && dCode === aliasCountry) return true;
    if (dCode === rawQ || dCode === isoQuery) return true;
    if (rawQ.length <= 2) {
      if (dName.startsWith(rawQ) || dCode.startsWith(rawQ)) return true;
    } else if (dName.includes(rawQ) || dCode.includes(rawQ)) {
      return true;
    }
    return Array.isArray(d.cities) && d.cities.some(c => isCityMatchedInCountry(c, dCode));
  });
  if (rawQ) {
    const hasExact = (d) => {
      const dCode = String(d.code || '').toLowerCase();
      if (dCode === rawQ || dCode === isoQuery) return true;
      if (aliasCountry && dCode === aliasCountry) return true;
      return (d.cities || []).some(c => {
        const cLower = String(c || '').toLowerCase();
        const cSpaced = cLower.replace(/-/g, ' ');
        const iata = (cityToAirport[`${cLower}:${dCode}`] || '').toLowerCase();
        return matchesAliasCity(cLower, dCode) ||
               matchesProviderCityCode(cLower, dCode) ||
               (iata && iata === rawQ) || (cLower === rawQ || cLower === rawQNorm || cSpaced === rawQ);
      });
    };
    filtered.sort((a, b) => {
      const aEx = hasExact(a), bEx = hasExact(b);
      if (aEx !== bEx) return aEx ? -1 : 1;
      const aC = String(a.code || '').toLowerCase(), bC = String(b.code || '').toLowerCase();
      if ((aC === rawQ) !== (bC === rawQ)) return aC === rawQ ? -1 : 1;
      const aHit = (a.cities || []).some(c => isCityMatchedInCountry(c, aC));
      const bHit = (b.cities || []).some(c => isCityMatchedInCountry(c, bC));
      if (aHit !== bHit) return aHit ? -1 : 1;
      return String(a.name || '').localeCompare(String(b.name || ''));
    });
  } else {
    filtered.sort((a, b) => String(a.name || '').localeCompare(String(b.name || '')));
  }
  const directCityMatches = [];
  if (rawQ) {
    filtered.forEach(d => {
      const dCodeLower = String(d.code || '').toLowerCase();
      const dCodeUpper = String(d.code || '').toUpperCase();
      (d.cities || []).forEach(c => {
        const cStr = String(c || '');
        if (isCityMatchedInCountry(cStr, dCodeLower)) {
          const cLower = cStr.toLowerCase();
          const iataCode = cityToAirport[`${cLower}:${dCodeLower}`] || '';
          const isAliasHit = matchesAliasCity(cLower, dCodeLower);
          const isCodeHit = matchesProviderCityCode(cLower, dCodeLower);
          const isIataHit = Boolean(iataCode && iataCode.toLowerCase() === rawQ);
          const isUserAlias = Boolean(isAliasHit && state.userAliases && state.userAliases[matchedAliasKey]);
          directCityMatches.push({
            city: cStr,
            countryCode: dCodeUpper,
            countryName: String(d.name || ''),
            iata: iataCode,
            aliasName: isUserAlias ? matchedAliasKey : (isAliasHit && (!iataCode || matchedAliasKey.toUpperCase() !== iataCode) ? matchedAliasKey : ''),
            exact: isAliasHit || isCodeHit || isIataHit || cLower === rawQ || cLower === rawQNorm
          });
        }
      });
    });
    directCityMatches.sort((a, b) => (b.exact ? 1 : 0) - (a.exact ? 1 : 0) || a.city.localeCompare(b.city));
  }
  let missingCityHint = '';
  if (isExactAliasQuery && aliasCity && directCityMatches.length === 0 && Array.isArray(state.destinations) && state.destinations.length > 0) {
    const niceAliasCity = aliasCity.replace(/-/g, ' ').replace(/\b\w/g, l => l.toUpperCase());
    const placePart = aliasCountry ? `${niceAliasCity}, ${aliasCountry.toUpperCase()}` : niceAliasCity;
    const codePart = (rawQ.length <= 6 && rawQ !== aliasCity) ? ` (${rawQ.toUpperCase()})` : '';
    const targetProvKey = String((state.currentRoute === 'setup' ? state.wizard?.provider : (state.destinationsProvider || state.settings?.provider || state.status?.provider)) || '').trim().toLowerCase();
    const provLabel = getProviderBrandMeta(targetProvKey)?.label || (targetProvKey ? targetProvKey.toUpperCase() : 'this provider');
    const tail = (aliasCountry && filtered.length > 0)
      ? `showing other ${aliasCountry.toUpperCase()} cities below, or try another nearby city or switch providers.`
      : 'try another nearby city or switch providers.';
    missingCityHint = `${placePart}${codePart} is not offered by ${provLabel} — ${tail}`;
  }
  return { rawQ, aliasCity, aliasCountry, matchedAliasKey, cityToAirport, userAliasEntries, isCityMatchedInCountry, filtered, directCityMatches, missingCityHint };
}
window.buildDestinationCatalogView = buildDestinationCatalogView;

export function renderDiagUsageSummaryGrid(u = state.usage, { compact = false } = {}) {
  const uToday = u?.today || {};
  const uMonth = u?.month || {};
  const uLat = u?.latency || {};
  const pad = compact ? '12px' : '14px';
  const monthBytes = (uMonth.rx || 0) + (uMonth.tx || 0);
  const dataCapGb = Number(u?.data_cap_gb ?? state.settings?.data_cap_gb ?? state.settings?.DATA_CAP_GB ?? 0);
  const warnPct = Number(u?.data_cap_warn_pct ?? state.settings?.data_cap_warn_pct ?? 80);
  const resetDay = Number(u?.billing_reset_day ?? state.settings?.billing_reset_day ?? 1);
  const capBytes = dataCapGb > 0 ? dataCapGb * 1073741824 : 0;
  const capPctRaw = capBytes > 0 ? (monthBytes / capBytes) * 100 : 0;
  const capPct = Math.min(100, Math.max(0, capPctRaw));
  const capColor = capPctRaw >= 100 ? 'var(--status-coral)' : (capPctRaw >= warnPct ? 'var(--status-amber)' : 'var(--status-emerald)');
  return `
    <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(${compact ? '180px' : '210px'}, 1fr)); gap: 12px; margin-bottom: ${compact ? '12px' : '14px'};">
      <div class="card" style="padding: ${pad}; background: var(--bg-surface-recessed);">
        <div class="u-label-caps">Today's Transfer</div>
        <div style="font-family: var(--font-mono); font-weight: 700; color: var(--accent-cyan); margin-top: 6px; font-size: 14px;">
          <span title="Downloaded today (RX)">${formatBytes(uToday.rx)} ↓</span> <span style="color: var(--text-dim); font-weight: 400;">/</span> <span title="Uploaded today (TX)" style="color: #c084fc;">${formatBytes(uToday.tx)} ↑</span>
        </div>
        ${compact ? '' : `<div style="font-size: 11px; color: var(--text-muted); margin-top: 4px;">Total today: <strong>${formatBytes((uToday.rx || 0) + (uToday.tx || 0))}</strong> (↓ Down / ↑ Up)</div>`}
      </div>
      <div class="card" style="padding: ${pad}; background: var(--bg-surface-recessed);">
        <div class="u-label-caps">${escapeHtml(formatMonthName(uMonth.label || ''))}</div>
        <div style="font-family: var(--font-mono); font-weight: 700; color: var(--accent-cyan); margin-top: 6px; font-size: 14px;">
          <span title="Monthly Download (RX)">${formatBytes(uMonth.rx || 0)} ↓</span> <span style="color: var(--text-dim); font-weight: 400;">/</span> <span title="Monthly Upload (TX)" style="color: #c084fc;">${formatBytes(uMonth.tx || 0)} ↑</span>
        </div>
        ${compact ? '' : `<div style="font-size: 11px; color: var(--text-muted); margin-top: 4px;">Month total: <strong>${formatBytes(monthBytes)}</strong></div>`}
      </div>
      <div class="card" style="padding: ${pad}; background: var(--bg-surface-recessed);">
        <div class="u-label-caps">VPN Ping Average (Fastest–Slowest)</div>
        <div style="font-family: var(--font-mono); font-weight: 700; color: var(--status-emerald); margin-top: 6px; font-size: 14px;">${escapeHtml(String(uLat.avg ?? '--'))} ms <span style="font-size: 12px; color: var(--text-muted);">(${escapeHtml(String(uLat.min ?? '--'))}–${escapeHtml(String(uLat.max ?? '--'))} ms)</span></div>
        <div style="font-size: ${compact ? '10.5px' : '11px'}; color: var(--text-muted); margin-top: 3px;">Recent ping average • Lower is faster</div>
      </div>
    </div>
    <div id="diag-usage-datacap-bar" class="card" style="padding: ${compact ? '10px 12px' : '12px 14px'}; background: var(--bg-surface-recessed); margin-bottom: ${compact ? '0' : '20px'};">
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <div style="font-size: 12px; color: var(--text-main);">
          <strong>📊 Monthly Data Cap:</strong>
          ${dataCapGb > 0
            ? `<span style="font-family: var(--font-mono); color: ${capColor}; font-weight: 700;">${formatBytes(monthBytes)} / ${escapeHtml(String(dataCapGb))} GB (${capPctRaw.toFixed(1)}%)</span> <span style="font-size: 11px; color: var(--text-dim);">• Warn at ${escapeHtml(String(warnPct))}% • Resets Day ${escapeHtml(String(resetDay))}</span>`
            : `<span style="color: var(--text-dim);">Unlimited (No monthly cap set)</span>`}
        </div>
        ${compact ? `<button type="button" class="hud-toggle-btn btn-xs" onclick="window.openQuickSetupModal?.('qs-datacap-saver')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4); font-weight: 700; padding: 4px 10px;">
          ⚙️ Configure Data Cap
        </button>` : ''}
      </div>
      ${dataCapGb > 0 ? `
        <div style="margin-top: 8px; height: 8px; width: 100%; background: var(--bg-surface-subtle); border-radius: 999px; overflow: hidden; border: 1px solid rgba(255,255,255,0.06);">
          <div style="width: ${capPct.toFixed(1)}%; height: 100%; background: ${capColor}; transition: width 0.25s ease;"></div>
        </div>
      ` : ''}
    </div>
  `;
}
window.renderDiagUsageSummaryGrid = renderDiagUsageSummaryGrid;

export function renderDiagUsageChartsHtml(u = state.usage, { compact = false } = {}) {
  if (!u) return '';
  const uLat = u.latency || {};
  const pts = (uLat.points || []).filter(p => p && p.ms != null);
  const W = 600, H = 70;
  // Ensure at least a 10ms vertical window so tiny 0.5ms jitter looks flat & calm instead of spiky
  const vals = pts.map(p => p.ms);
  const lo = vals.length ? Math.min(...vals) : 0;
  const hi = vals.length ? Math.max(...vals) : 0;
  const mid = (lo + hi) / 2;
  const halfSpan = Math.max(5, ((hi - lo) / 2) * 1.25);
  const yMin = Math.max(0, mid - halfSpan), yMax = mid + halfSpan;
  const path = pts.map((p, i) => {
    const x = pts.length > 1 ? (i / (pts.length - 1)) * W : 0;
    const y = H - ((p.ms - yMin) / Math.max(1, yMax - yMin)) * (H - 12) - 6;
    return `${i === 0 ? 'M' : 'L'}${x.toFixed(1)},${y.toFixed(1)}`;
  }).join(' ');
  const maxDay = Math.max(1, ...(u.days || []).map(d => (d.rx || 0) + (d.tx || 0)));
  // Add 25% headroom + 100 MB minimum scale floor so the highest day never hits 100% width and looks "maxed out"
  const barScaleCeiling = Math.max(maxDay * 1.25, 100 * 1024 * 1024);
  const dataCapGb = Number(state.settings?.data_cap_gb ?? state.settings?.DATA_CAP_GB ?? state.status?.data_cap_gb ?? u.data_cap_gb ?? 0);
  const dataCapLabel = dataCapGb > 0 ? `Data cap: ${dataCapGb} GB/mo` : 'No data cap';
  const sparkAria = `VPN response time trend over last ${Number(uLat.samples || pts.length)} checks: fastest ${lo.toFixed(1)} ms, slowest ${hi.toFixed(1)} ms`;
  return `
    <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px; margin-bottom: 6px;${compact ? ' margin-top: 14px;' : ''}">
      <div class="u-label-caps">
        VPN Response Time Trend (last ${Number(uLat.samples || 0)} checks • Lower is faster)
      </div>
      ${pts.length > 1 ? `
        <div style="font-size: 11px; font-family: var(--font-mono); color: var(--text-muted);">
          Fastest: <span style="color: var(--status-emerald); font-weight: 700;">${lo.toFixed(1)} ms</span> • Slowest: <span style="color: var(--accent-cyan); font-weight: 700;">${hi.toFixed(1)} ms</span>
        </div>
      ` : ''}
    </div>
    ${pts.length > 1 ? `
      <svg role="img" aria-label="${escapeHtml(sparkAria)}" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" style="width: 100%; height: 70px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); margin-bottom: ${compact ? '14px' : '20px'};">
        <title>${escapeHtml(sparkAria)}</title>
        <path d="${path}" fill="none" stroke="var(--accent-cyan)" stroke-width="1.8" vector-effect="non-scaling-stroke"/>
      </svg>
    ` : `<div style="color: var(--text-dim); font-size: 12px; margin-bottom: ${compact ? '14px' : '20px'};">Collecting ping response time checks...</div>`}

    <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px; margin-bottom: 8px;">
      <div class="u-label-caps">
        Daily Transfer History (last ${(u.days || []).length} day(s))
      </div>
      <div style="font-size: 11px; color: var(--text-muted);">
        <span style="display: inline-block; width: 8px; height: 8px; border-radius: 2px; background: var(--accent-cyan); margin-right: 4px;"></span>Download (↓)
        <span style="display: inline-block; width: 8px; height: 8px; border-radius: 2px; background: #c084fc; margin: 0 4px 0 10px;"></span>Upload (↑)
        <span style="margin-left: 8px; opacity: 0.85;">• Relative comparison (Peak day: ${formatBytes(maxDay)} — ${escapeHtml(dataCapLabel)})</span>
      </div>
    </div>
    ${(u.days || []).length === 0 ? `<div style="color: var(--text-dim); font-size: 12px;">Collecting data. Totals build up as this page is viewed and as the tunnel carries traffic.</div>` : `
      <div style="display: flex; flex-direction: column; gap: 7px;">
        ${u.days.map(d => {
          const dayTotal = (d.rx || 0) + (d.tx || 0);
          const rxPct = dayTotal > 0 ? Math.max(0.8, (d.rx / barScaleCeiling) * 100) : 0;
          const txPct = dayTotal > 0 ? Math.max(0.4, (d.tx / barScaleCeiling) * 100) : 0;
          const isPeak = dayTotal === maxDay && (u.days || []).length > 1;
          return `
          <div class="usage-day-row" style="display: flex; align-items: center; gap: 10px; font-size: 12px; flex-wrap: wrap;">
            <span class="usage-day-date" style="width: 92px; font-family: var(--font-mono); color: var(--text-muted); flex-shrink: 0;">${escapeHtml(d.date || '')}</span>
            <div class="usage-day-bar" style="flex: 1 1 120px; min-width: 100px; background: var(--bg-surface-subtle); border: 1px solid rgba(255,255,255,0.06); border-radius: 5px; height: 11px; overflow: hidden; display: flex;" title="Total: ${formatBytes(dayTotal)} — Download: ${formatBytes(d.rx)} / Upload: ${formatBytes(d.tx)} (${escapeHtml(dataCapLabel)})">
              <div style="width: ${rxPct.toFixed(1)}%; height: 100%; background: var(--accent-cyan);"></div>
              <div style="width: ${txPct.toFixed(1)}%; height: 100%; background: #c084fc;"></div>
            </div>
            <span class="usage-day-totals" style="min-width: 0; text-align: right; font-family: var(--font-mono); font-size: 11.5px; margin-left: auto;">
              <strong class="u-text-main">${formatBytes(dayTotal)}</strong>
              <span style="color: var(--text-dim);"> (</span><span class="u-text-cyan">${formatBytes(d.rx)} ↓</span> <span style="color: var(--text-dim);">•</span> <span style="color: #c084fc;">${formatBytes(d.tx)} ↑</span><span style="color: var(--text-dim);">)</span>
              ${isPeak ? `<span class="badge-neutral" style="font-size: 9.5px; padding: 1px 5px; margin-left: 4px;" title="Highest traffic day in this list">Peak</span>` : ''}
            </span>
          </div>
        `;}).join('')}
      </div>
    `}
  `;
}
window.renderDiagUsageChartsHtml = renderDiagUsageChartsHtml;

export function bindDiagUsageCardEvents(root = document) {
  root.querySelector('#btn-reset-usage')?.addEventListener('click', resetUsageCounters);
}
window.bindDiagUsageCardEvents = bindDiagUsageCardEvents;

function getLanDeviceEmoji(name) {
  const n = (name || '').toLowerCase();
  if (n.includes('phone') || n.includes('galaxy') || n.includes('iphone') || n.includes('note') || n.includes('android')) return '📱';
  if (n.includes('laptop') || n.includes('macbook') || n.includes('thinkpad') || n.includes('desktop') || n.includes('pc')) return '💻';
  if (n.includes('tv') || n.includes('roku') || n.includes('samsung') || n.includes('appletv') || n.includes('firetv') || n.includes('lg')) return '📺';
  if (n.includes('playstation') || n.includes('xbox') || n.includes('switch') || n.includes('ps5') || n.includes('ps4')) return '🎮';
  return '🖥️';
}

export function renderSplitDevicesCoreSection({ compact = false } = {}) {
  const devices = state.splitTunnel?.devices || [];
  const rules = state.splitTunnel?.rules || [];
  const getDevPol = (d) => {
    const rp = d.policy || (d.bypassed ? 'wan' : 'vpn');
    return rp === 'vpn_only' ? 'vpn_strict' : rp;
  };
  const rulesHtml = rules.length > 0 ? `
    <div style="margin-bottom: ${compact ? '16px' : '20px'};">
      <div style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 700; margin-bottom: 8px; letter-spacing: 0.5px;">
        Active Device Bypass Rules${compact ? '' : ' in Firewall'} (${rules.length})
      </div>
      <div class="u-flex-col-gap8">
        ${rules.map(r => {
          const matchDev = devices.find(d => d.ip === r.ip);
          const dispName = (matchDev && matchDev.custom_name) ? matchDev.custom_name : (r.name || (matchDev && matchDev.name) || r.ip);
          const isOnline = r.connected !== undefined ? r.connected : Boolean(matchDev);
          const rPol = (r.policy === 'vpn_only' || r.policy === 'vpn_strict') ? 'vpn_strict' : (r.policy || 'wan');
          const statusBadge = rPol === 'vpn_strict'
            ? `<span style="color: var(--accent-cyan); font-weight: 700;">[🔒 VPN-Only Strict${compact && !isOnline ? ' • Offline' : ''}]</span>`
            : (rPol === 'block'
              ? `<span style="color: var(--status-coral); font-weight: 700;">[🚫 Internet Paused (LAN-Only)${compact && !isOnline ? ' • Offline' : ''}]</span>`
              : (r.active
                ? `<span style="color: var(--status-emerald); font-weight: 700;">[🟢 Direct WAN Bypass${!isOnline ? ' • Device Offline' : ''}]</span>`
                : `<span style="color: var(--text-dim);">[⚪ Inactive${!isOnline ? ' • Device Offline' : ' • Rule Paused'}]</span>`));
          return `
            <div class="card" style="display: flex; justify-content: space-between; align-items: center; padding: ${compact ? '10px 14px' : '12px 16px'}; background: var(--bg-surface-recessed); border-left: 3px solid ${rPol === 'vpn_strict' ? 'var(--accent-cyan)' : (rPol === 'block' ? 'var(--status-coral)' : 'var(--status-amber)')}; gap: 8px; flex-wrap: wrap;">
              <div style="display: flex; align-items: center; gap: 10px; min-width: 0; flex: 1 1 200px;">
                ${compact ? '' : `<span style="font-size: 20px; flex-shrink: 0;">${getLanDeviceEmoji(dispName)}</span>`}
                <div style="min-width: 0; flex: 1 1 200px;">
                  <strong style="color: var(--text-main); font-size: ${compact ? '13px' : '13.5px'}; overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(dispName)}</strong>
                  <span style="font-size: 11.5px; color: var(--accent-cyan); font-family: var(--font-mono); margin-left: 8px;">${escapeHtml(r.ip)}</span>
                  <span style="font-size: 11px; margin-left: 6px;">${statusBadge}</span>
                </div>
              </div>
              <div class="u-flex-wrap-gap6">
                <button type="button" class="hud-toggle-btn btn-sm" onclick="window.renameLanDeviceUI('${escapeJsAttr(r.ip)}', '${escapeJsAttr(matchDev?.mac || '')}', '${escapeJsAttr(dispName)}')" title="Rename this device across both lists">✏️ Rename</button>
                <button class="hud-toggle-btn btn-remove-device-rule btn-sm" data-ip="${escapeHtml(r.ip)}" title="Remove this device rule from the firewall">🗑️ Remove${compact ? '' : ' Rule'}</button>
              </div>
            </div>
          `;
        }).join('')}
      </div>
    </div>
  ` : '';

  const addFormHtml = `
    <div style="margin-bottom: ${compact ? '16px' : '22px'}; padding: ${compact ? '12px 14px' : '14px 16px'}; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px dashed var(--border-subtle);">
      <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 8px;">
        Add Custom Device or Subnet Bypass${compact ? '' : ' (Static IPs, Smart TVs, Media Servers)'}
      </div>
      <div style="display: flex; gap: 10px; flex-wrap: wrap;">
        <input type="text" id="manual-device-ip" placeholder="IPv4 or CIDR (e.g. ${getDynamicLanExampleIp(50)})" class="cockpit-input" style="flex: 1; min-width: 220px; font-family: var(--font-mono); font-size: 13px;">
        <input type="text" id="manual-device-name" placeholder="Label (e.g. LivingRoom-TV)" class="cockpit-input" style="flex: 1 1 195px; min-width: 0; font-size: 13px;">
        <button id="btn-add-manual-device" class="hud-toggle-btn btn-primary" style="padding: 8px 16px; font-size: 12.5px;">➕ Add Device Bypass</button>
      </div>
    </div>
  `;

  const devQ = String(state.deviceSearchQuery || '').trim().toLowerCase();

  if (compact) {
    const compactDevices = devQ ? devices.filter(d => {
      const p = getDevPol(d);
      const polWords = p === 'wan' ? 'wan bypass direct' : (p === 'vpn_strict' ? 'vpn strict only encrypted' : (p === 'block' ? 'block paused lan-only' : 'vpn encrypted'));
      const hay = `${d.name || ''} ${d.custom_name || ''} ${d.dhcp_name || ''} ${d.ip || ''} ${d.mac || ''} ${polWords}`.toLowerCase();
      return hay.includes(devQ);
    }) : devices;
    return `
      ${rulesHtml}
      ${addFormHtml}
      ${renderDeviceInspectorPanel()}
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: 8px;">
        <div class="u-label-caps">Connected DHCP Clients (${devices.length}${devQ ? ` • Showing ${compactDevices.length}` : ''})</div>
        ${devQ ? `<button type="button" class="hud-toggle-btn btn-warning" onclick="window.clearDeviceFilters()" style="font-size: 11px; padding: 2px 8px;">✕ Clear Search</button>` : ''}
      </div>
      ${devices.length > 0 ? `<div style="display: flex; align-items: center; gap: 6px; margin-bottom: 10px;"><input type="text" id="lan-device-search-input" class="cockpit-input" placeholder="🔍 Search ${devices.length} LAN devices by name, IP address, or MAC..." value="${escapeHtml(state.deviceSearchQuery || '')}" style="flex: 1; font-size: 12.5px; padding: 7px 11px;">${devQ ? `<button type="button" class="hud-toggle-btn btn-xs" onclick="window.clearDeviceSearchQuery()" title="Clear device search" style="padding: 6px 10px; color: var(--text-muted);">✕</button>` : ''}</div>` : ''}
      <div style="display: flex; flex-direction: column; gap: 8px;">
        ${devices.length === 0 ? `
          <div style="padding: 16px; text-align: center; color: var(--text-dim); font-size: 12.5px;">No active DHCP clients found in /tmp/dhcp.leases.</div>
        ` : (compactDevices.length === 0 ? `
          <div style="padding: 16px; text-align: center; color: var(--text-dim); font-size: 12.5px;">No LAN devices matched "${escapeHtml(state.deviceSearchQuery || '')}".</div>
        ` : compactDevices.map(d => {
          const livePol = getDevPol(d);
          const stagedEntry = state._splitDeviceDraft?.policies?.[d.ip];
          const devPol = stagedEntry?.policy || livePol;
          const isStaged = devPol !== livePol;
          return `
            <div class="card dhcp-client-row" style="padding: 10px 14px; background: var(--bg-surface-recessed);${isStaged ? ' border-color: var(--accent-cyan);' : ''}">
              <div style="min-width: 0; flex: 1 1 auto;">
                <strong style="color: var(--text-main); font-size: 13px; overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(d.name)}</strong>
                ${d.custom_name && d.dhcp_name && d.custom_name !== d.dhcp_name ? `<span style="font-size: 11px; color: var(--text-dim); margin-left: 6px;">(DHCP: ${escapeHtml(d.dhcp_name)})</span>` : ''}
                <span style="font-family: var(--font-mono); font-size: 12px; color: var(--accent-cyan); margin-left: 8px;">${escapeHtml(d.ip)}</span>
                <span class="dev-policy-badge ${devPol === 'wan' ? 'badge-warn' : (devPol === 'block' ? 'badge-fail' : 'badge-pass')}" style="margin-left: 8px; font-size: 10px;">${devPol === 'wan' ? '🌐 DIRECT WAN' : (devPol === 'vpn_strict' ? '🔒 VPN STRICT' : (devPol === 'block' ? '🚫 PAUSED' : '🛡️ VPN'))}</span>
                ${isStaged ? `<span class="badge-warn dev-pending-badge" style="margin-left: 6px; font-size: 10px;">● PENDING</span>` : ''}
              </div>
              <div class="dhcp-client-actions">
                ${d.mac && d.mac !== '00:00:00:00:00:00' ? `<button type="button" class="hud-toggle-btn btn-success btn-sm" onclick="window.triggerWakeOnLan('${escapeJsAttr(d.mac)}', '${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.name)}')" title="Send Wake-on-LAN magic packet">⚡ Wake</button>` : ''}
                <button type="button" class="hud-toggle-btn btn-sm" onclick="window.renameLanDeviceUI('${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.mac || '')}', '${escapeJsAttr(d.custom_name || d.name || '')}')" title="Set a friendly display name for this device">✏️ Rename</button>
                <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.inspectLanDevice('${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.name)}')" title="See what domains &amp; IPs this device is actively connected to right now">🔎 Inspect Live Traffic</button>
                <select class="cockpit-select${isStaged ? ' input-unsaved' : ''}" data-initial-val="${escapeHtml(livePol)}" onchange="window.stageDevicePolicy('${escapeJsAttr(d.ip)}', this.value, '${escapeJsAttr(d.name)}', this)" style="font-size: 11px; padding: 4px 8px; font-weight: 700; width: auto;">
                  <option value="vpn" ${devPol === 'vpn' ? 'selected' : ''}>🛡️ VPN</option>
                  <option value="wan" ${devPol === 'wan' ? 'selected' : ''}>🌐 WAN Bypass</option>
                  <option value="vpn_strict" ${devPol === 'vpn_strict' ? 'selected' : ''}>🔒 VPN Strict</option>
                  <option value="block" ${devPol === 'block' ? 'selected' : ''}>🚫 Pause Internet</option>
                </select>
              </div>
            </div>
          `;
        }).join(''))}
      </div>
    `;
  }

  const devChips = Array.isArray(state.deviceFilterChips) ? state.deviceFilterChips : [];
  const vpnDevCount = devices.filter(d => { const p = getDevPol(d); return p === 'vpn' || p === 'vpn_strict'; }).length;
  const wanDevCount = devices.filter(d => getDevPol(d) === 'wan').length;
  const strictDevCount = devices.filter(d => getDevPol(d) === 'vpn_strict').length;
  const blockDevCount = devices.filter(d => getDevPol(d) === 'block').length;
  const namedDevCount = devices.filter(d => d.custom_name && d.custom_name !== d.dhcp_name).length;
  const filteredDevices = devices.filter(d => {
    const p = getDevPol(d);
    if (devChips.length > 0) {
      const mVpn = devChips.includes('vpn') && (p === 'vpn' || p === 'vpn_strict');
      const mWan = devChips.includes('wan') && p === 'wan';
      const mStrict = devChips.includes('vpn_strict') && p === 'vpn_strict';
      const mBlock = devChips.includes('block') && p === 'block';
      const mNamed = devChips.includes('named') && Boolean(d.custom_name && d.custom_name !== d.dhcp_name);
      if (!mVpn && !mWan && !mStrict && !mBlock && !mNamed) return false;
    }
    if (devQ) {
      const polWords = p === 'wan' ? 'wan bypass direct' : (p === 'vpn_strict' ? 'vpn strict only encrypted' : (p === 'block' ? 'block paused lan-only' : 'vpn encrypted'));
      const hay = `${d.name || ''} ${d.custom_name || ''} ${d.dhcp_name || ''} ${d.ip || ''} ${d.mac || ''} ${polWords}`.toLowerCase();
      if (!hay.includes(devQ)) return false;
    }
    return true;
  });
  const devChipDefs = [
    { key: 'vpn', label: '🛡️ VPN Encrypted', count: vpnDevCount },
    { key: 'wan', label: '🌐 Direct WAN Bypass', count: wanDevCount },
    ...(strictDevCount > 0 || devChips.includes('vpn_strict') ? [{ key: 'vpn_strict', label: '🔒 VPN-Only Strict', count: strictDevCount }] : []),
    ...(blockDevCount > 0 || devChips.includes('block') ? [{ key: 'block', label: '🚫 Internet Paused', count: blockDevCount }] : []),
    { key: 'named', label: '🏷️ Custom Named', count: namedDevCount }
  ];
  const liveBed = String(state.settings?.device_bedtime_schedule || 'off').trim() || 'off';
  const liveBedIps = String(state.settings?.device_bedtime_ips || '');
  const splitDraft = state._splitDeviceDraft || {};
  const curBed = splitDraft.bedtimeSchedule !== undefined ? (String(splitDraft.bedtimeSchedule || 'off').trim() || 'off') : liveBed;
  const curBedIps = splitDraft.bedtimeIps !== undefined ? String(splitDraft.bedtimeIps) : liveBedIps;
  const bedtimeIpSet = new Set(curBedIps.split(/[\s,]+/).map(s => s.trim()).filter(Boolean));
  const liveBedtimeIpSet = new Set(liveBedIps.split(/[\s,]+/).map(s => s.trim()).filter(Boolean));
  const bedSchedDirty = curBed !== liveBed;
  const bedIpsDirty = _normIpListStr(curBedIps) !== _normIpListStr(liveBedIps);
  const splitDraftCount = window.getSplitDeviceDraftCount();
  const fmtTime = (t) => window.formatCockpitTime ? window.formatCockpitTime(t) : t;
  const presetWins = ['21:00-06:30', '22:00-06:00', '23:00-07:00'];
  const isCustomBed = curBed && curBed !== 'off' && !presetWins.includes(curBed);

  return `
    ${rulesHtml}
    ${addFormHtml}
    ${renderDeviceInspectorPanel()}
    <div class="u-flex-between-mb10">
      <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; letter-spacing: 0.5px;">Connected DHCP Clients (${devices.length})</div>
      ${devices.length > 0 ? `
        <div class="u-flex-wrap-gap6">
          <span style="font-size: 11px; color: var(--text-dim); font-weight: 700;">Filter by Policy (Multi-Select):</span>
          ${devChipDefs.map(ch => {
            const isSel = devChips.includes(ch.key);
            return `<button type="button" class="hud-toggle-btn" onclick="window.toggleDeviceFilterChip('${ch.key}')" style="font-size: 11px; padding: 3px 9px; border-radius: 999px; background: ${isSel ? 'rgba(0, 180, 216, 0.22)' : 'var(--bg-card)'}; border-color: ${isSel ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; color: ${isSel ? 'var(--accent-cyan)' : 'var(--text-muted)'}; font-weight: ${isSel ? '800' : '600'};">${isSel ? '✓ ' : ''}${ch.label} (${ch.count})</button>`;
          }).join('')}
          ${(devChips.length > 0 || devQ) ? `<button type="button" class="hud-toggle-btn btn-warning" onclick="window.clearDeviceFilters()" style="font-size: 11px; padding: 3px 9px;">✕ Reset (${filteredDevices.length}/${devices.length})</button>` : ''}
        </div>
      ` : ''}
    </div>
    ${devices.length > 0 ? `<div style="display: flex; align-items: center; gap: 6px; margin-bottom: 10px;"><input type="text" id="lan-device-search-input" class="cockpit-input" placeholder="🔍 Search ${devices.length} LAN devices by name, IP address, or MAC..." value="${escapeHtml(state.deviceSearchQuery || '')}" style="flex: 1; font-size: 12.5px; padding: 8px 12px;">${devQ ? `<button type="button" id="btn-clear-lan-search" class="hud-toggle-btn btn-xs" onclick="window.clearDeviceSearchQuery()" title="Clear device search" style="padding: 7px 11px; color: var(--text-muted);">✕</button>` : ''}</div>` : ''}
    ${devices.length > 0 ? `<div style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 12px; line-height: 1.45;">💡 <strong>Route via VPN</strong> follows the router's active tunnel and pause state; <strong>VPN-Only Strict</strong> enforces a dedicated firewall lock so the device cannot reach the internet if the VPN pauses or drops. Stage device &amp; bedtime edits below, then click <strong>Apply Device Policies</strong>.</div>` : ''}
    ${devices.length === 0 ? `
      <div style="padding: 24px; text-align: center; color: var(--text-dim);">No active DHCP clients found in /tmp/dhcp.leases. You can manually bypass static IPs using the form above.</div>
    ` : (filteredDevices.length === 0 ? `
      <div style="padding: 20px; text-align: center; color: var(--text-dim);">No LAN devices matched your Search / Policy Filter. <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.clearDeviceFilters()" style="margin-left: 8px;">✕ Reset Search &amp; Filter</button></div>
    ` : `
      <div style="display: flex; flex-direction: column; gap: 10px;">
        ${filteredDevices.map(d => {
          const livePol = getDevPol(d);
          const stagedEntry = splitDraft.policies?.[d.ip];
          const devPol = stagedEntry?.policy || livePol;
          const isPolStaged = devPol !== livePol;
          const polBadgeClass = devPol === 'wan' ? 'badge-warn' : (devPol === 'block' ? 'badge-fail' : 'badge-pass');
          const polBadgeLabel = devPol === 'wan' ? '🌐 DIRECT WAN (Bypassed)' : (devPol === 'vpn_strict' ? '🔒 VPN-ONLY STRICT' : (devPol === 'block' ? '🚫 INTERNET PAUSED (LAN-Only)' : '🛡️ ENCRYPTED (VPN)'));
          const cleanIp = String(d.ip || '').trim();
          const inBedtime = Boolean(cleanIp && bedtimeIpSet.has(cleanIp));
          const bedDirty = Boolean(cleanIp && (inBedtime !== liveBedtimeIpSet.has(cleanIp)));
          return `
            <div class="card dhcp-client-row" style="background: var(--bg-surface-recessed); border-color: ${isPolStaged || bedDirty ? 'var(--accent-cyan)' : (devPol === 'wan' ? 'rgba(245, 158, 11, 0.35)' : (devPol === 'block' ? 'rgba(239, 68, 68, 0.35)' : 'rgba(255, 255, 255, 0.06)'))};">
              <div class="dhcp-client-info">
                <div style="font-size: 26px; flex-shrink: 0;">${getLanDeviceEmoji(d.name)}</div>
                <div style="min-width: 0;">
                  <div class="u-flex-center-wrap">
                    <strong style="color: var(--text-main); font-size: 14px; overflow-wrap: anywhere; word-break: break-word;">${escapeHtml(d.name)}</strong>
                    ${d.custom_name && d.dhcp_name && d.custom_name !== d.dhcp_name ? `<span style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono);">(DHCP: ${escapeHtml(d.dhcp_name)})</span>` : ''}
                    <span class="dev-policy-badge ${polBadgeClass}">${polBadgeLabel}</span>
                    ${inBedtime ? `<span class="badge-neutral" style="font-size: 10px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);">🌙 Bedtime</span>` : ''}
                    ${(isPolStaged || bedDirty) ? `<span class="badge-warn dev-pending-badge" style="font-size: 10px;">● PENDING</span>` : ''}
                  </div>
                  <div style="font-size: 12px; color: var(--text-dim); margin-top: 3px;">IP: <span style="font-family: var(--font-mono); color: var(--accent-cyan);">${escapeHtml(d.ip)}</span> • MAC: <span style="font-family: var(--font-mono);">${escapeHtml(d.mac)}</span></div>
                </div>
              </div>
              <div class="dhcp-client-actions row-actions-group">
                <select class="cockpit-select row-cta-primary${isPolStaged ? ' input-unsaved' : ''}" data-initial-val="${escapeHtml(livePol)}" onchange="window.stageDevicePolicy('${escapeJsAttr(d.ip)}', this.value, '${escapeJsAttr(d.name)}', this)" style="font-size: 11.5px; padding: 6px 10px; font-weight: 700; width: auto;">
                  <option value="vpn" ${devPol === 'vpn' ? 'selected' : ''}>🛡️ Route via VPN</option>
                  <option value="wan" ${devPol === 'wan' ? 'selected' : ''}>🌐 Direct WAN Bypass</option>
                  <option value="vpn_strict" ${devPol === 'vpn_strict' ? 'selected' : ''}>🔒 VPN-Only Strict</option>
                  <option value="block" ${devPol === 'block' ? 'selected' : ''}>🚫 Pause Internet (LAN-Only)</option>
                </select>
                <button type="button" class="hud-toggle-btn btn-sm row-more-toggle" aria-expanded="false" onclick="const p=this.parentElement; p.classList.toggle('is-expanded'); this.setAttribute('aria-expanded', p.classList.contains('is-expanded') ? 'true' : 'false');">⋯ More</button>
                <div class="row-actions-secondary">
                  ${d.mac && d.mac !== '00:00:00:00:00:00' && d.mac !== 'WG-PEER' ? `<button type="button" class="hud-toggle-btn btn-success" onclick="window.triggerWakeOnLan('${escapeJsAttr(d.mac)}', '${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.name)}')" style="font-size: 12px; padding: 7px 11px;" title="Send a 102-byte Wake-on-LAN (WoL) magic packet">⚡ Wake</button>` : ''}
                  <button type="button" class="hud-toggle-btn btn-bedtime-toggle${bedDirty ? ' input-unsaved' : ''}" onclick="window.toggleDeviceBedtimeUI('${escapeJsAttr(d.ip)}')" style="font-size: 12px; padding: 7px 11px; font-weight: 700; ${inBedtime ? 'color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45);' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);'}" title="${inBedtime ? 'Stage removing this device IP from Scheduled Bedtime Pause' : 'Stage adding this device IP to Scheduled Bedtime Pause'}">${inBedtime ? '✕ Bedtime' : '+ Bedtime'}</button>
                  <button type="button" class="hud-toggle-btn" onclick="window.renameLanDeviceUI('${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.mac || '')}', '${escapeJsAttr(d.custom_name || d.name || '')}')" style="font-weight: 700; font-size: 12px; padding: 7px 12px;" title="Give this device a friendly custom display name">✏️ Rename</button>
                  <button class="hud-toggle-btn btn-save-setting" onclick="window.inspectLanDevice('${escapeJsAttr(d.ip)}', '${escapeJsAttr(d.name)}')" style="font-size: 12px; padding: 7px 12px;" title="See what domains & IPs this device is actively connected to right now">🔎 Inspect Live Traffic</button>
                </div>
              </div>
            </div>
          `;
        }).join('')}
      </div>
    `)}
    <div style="margin-top: 18px; padding-top: 14px; border-top: 1px dashed rgba(255, 255, 255, 0.12); display: flex; flex-direction: column; gap: 8px;">
      <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px;">
        <div style="font-size: 12.5px; font-weight: 700; color: var(--accent-cyan); display: flex; align-items: center; gap: 6px;"><span>🌙</span><span>Scheduled Bedtime Pause</span></div>
        <div class="u-text-xs-dim">Automated curfew pause for target device IPs</div>
      </div>
      <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: center;">
        <select id="set-DEVICE_BEDTIME_SCHEDULE" data-initial-val="${escapeHtml(liveBed)}" class="cockpit-select${bedSchedDirty ? ' input-unsaved' : ''}" style="flex: 1 1 180px; font-size: 12px; padding: 6px 10px;" onchange="window.stageBedtimeSetting('DEVICE_BEDTIME_SCHEDULE', this.value, this)">
          <option value="off" ${(curBed === 'off' || !curBed) ? 'selected' : ''}>Off (No Bedtime Schedule)</option>
          ${presetWins.map(w => { const [st, en] = w.split('-'); return `<option value="${w}" ${curBed === w ? 'selected' : ''}>${escapeHtml(fmtTime(st))} – ${escapeHtml(fmtTime(en))} (${w})</option>`; }).join('')}
          ${isCustomBed ? (() => { const [st, en] = curBed.split('-'); const lbl = (st && en) ? `${fmtTime(st)} – ${fmtTime(en)} (${curBed})` : curBed; return `<option value="${escapeHtml(curBed)}" selected>⏰ Custom: ${escapeHtml(lbl)}</option>`; })() : ''}
        </select>
        <input type="text" id="set-DEVICE_BEDTIME_IPS" data-initial-val="${escapeHtml(liveBedIps)}" class="cockpit-input${bedIpsDirty ? ' input-unsaved' : ''}" placeholder="Target LAN IPs (e.g. ${getDynamicLanExampleIp(105)}, ${getDynamicLanExampleIp(106)})..." value="${escapeHtml(curBedIps)}" oninput="window.stageBedtimeSetting('DEVICE_BEDTIME_IPS', this.value, this)" style="flex: 2 1 240px; font-size: 12px; padding: 6px 10px; font-family: var(--font-mono);">
      </div>
    </div>
    <div id="split-devices-unsaved-bar" style="display: ${splitDraftCount > 0 ? 'flex' : 'none'}; position: sticky; bottom: 12px; z-index: 40; margin-top: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(11, 17, 32, 0.96); border: 1.5px solid var(--accent-cyan); box-shadow: 0 8px 24px rgba(0, 0, 0, 0.45); justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
      <span class="split-draft-status" style="font-size: 12.5px; font-weight: 800; color: var(--accent-cyan);">🔵 ${splitDraftCount} unsaved device policy change${splitDraftCount === 1 ? '' : 's'}</span>
      <div style="display: flex; gap: 8px; flex-wrap: wrap;">
        <button type="button" class="hud-toggle-btn btn-xs" onclick="window.discardSplitDeviceDraft()" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.4); font-weight: 700; padding: 6px 12px;">✕ Discard</button>
        <button type="button" id="btn-apply-split-device-draft" class="hud-toggle-btn btn-xs" onclick="window.applySplitDeviceDraft()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 6px 14px;">💾 Apply Device Policies (${splitDraftCount} change${splitDraftCount === 1 ? '' : 's'})</button>
      </div>
    </div>
  `;
}
window.renderSplitDevicesCoreSection = renderSplitDevicesCoreSection;

export function bindSplitDevicesCardEvents(root = document) {
  root.querySelector('#btn-add-manual-device')?.addEventListener('click', addManualDeviceBypass);
  ['#manual-device-ip', '#manual-device-name'].forEach(sel => {
    root.querySelector(sel)?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        addManualDeviceBypass();
      }
    });
  });
  root.querySelector('#set-DEVICE_BEDTIME_IPS')?.addEventListener('keydown', (e) => {
    if (e.key === 'Enter') {
      e.preventDefault();
      window.stageBedtimeSetting('DEVICE_BEDTIME_IPS', e.target.value || '', e.target);
      window.applySplitDeviceDraft?.();
    }
  });
  root.querySelectorAll('.btn-remove-device-rule').forEach(btn =>
    btn.addEventListener('click', () => removeDeviceBypassRule(btn.getAttribute('data-ip')))
  );
  const lanDevSearchEl = root.querySelector('#lan-device-search-input');
  if (lanDevSearchEl) {
    bindDebouncedSearchInput(lanDevSearchEl, {
      key: 'lan-device-search-input',
      stateField: 'deviceSearchQuery',
      delayMs: 120,
      resolveInput: () => (window.getActiveEl ? window.getActiveEl('lan-device-search-input') : document.getElementById('lan-device-search-input'))
    });
  }
}
window.bindSplitDevicesCardEvents = bindSplitDevicesCardEvents;

export function renderSplitDomainsCard({ inPopup = false, switcherHtml = '' } = {}) {
  const domains = state.splitTunnel?.domains || [];
  const open = inPopup || isCardOpen('split-domains');
  const missingDnsmasqFull = state.splitTunnel && state.splitTunnel.dnsmasq_full_installed === false;
  const appCatPath = COCKPIT_DEFAULTS.PATHS?.APP_CATALOG || '/etc/wgopilot/app_catalog.conf';

  return `
    <div ${inPopup ? '' : 'id="split-domains" '}data-card-id="split-domains" class="card" style="margin-bottom: ${inPopup ? '0' : '24px'};${inPopup ? ' padding: 18px 20px;' : ''}">
      ${inPopup ? switcherHtml : renderCardHeader({
        id: 'split-domains',
        icon: '🔀',
        title: `Custom Domain &amp; App Bypass Rules (${domains.length})`,
        subtitle: 'Enter an app name (e.g. <code style="color:var(--accent-cyan);">tubi</code>, <code style="color:var(--accent-cyan);">plutotv</code>, <code style="color:var(--accent-cyan);">peacock</code>, <code style="color:var(--accent-cyan);">plex</code>) to discover &amp; learn its domains, or paste 1 or multiple domains/IPs to route via WAN',
        helpTopic: 'split-tunnel-domains',
        helpTitle: 'Learn about domain & app bypass rules',
        relatedKey: 'split-domains',
        open,
        onToggle: "window.toggleCard('split-domains')",
        extraRightHtml: domains.length > 0 ? '<button id="btn-clear-domains" class="hud-toggle-btn btn-danger" title="Remove all custom domain bypass rules">🧹 Clear all</button>' : ''
      })}
      ${!open ? '' : `<div style="${inPopup ? '' : 'padding: 20px;'}">
        ${missingDnsmasqFull ? `
          <div class="card" style="margin-bottom: 14px; padding: 12px 16px; background: rgba(245, 158, 11, 0.12); border: 1.5px solid var(--status-amber); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div>
              <div style="font-size: 13px; font-weight: 800; color: var(--status-amber);">⚠️ Missing dnsmasq-full Engine (nftset Required)</div>
              <div style="font-size: 12px; color: var(--text-main); margin-top: 2px;">Domain Split-Tunneling requires dnsmasq-full (with nftset support), which is not currently installed on this OpenWrt® build.</div>
            </div>
            <button type="button" class="hud-toggle-btn" onclick="window.installDnsmasqFullUI()" style="background: var(--status-amber); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px;">📦 Install dnsmasq-full Now</button>
          </div>
        ` : ''}
        <div style="display: flex; gap: 10px; margin-bottom: 14px; flex-wrap: wrap;">
          <input type="text" id="new-domain-input" data-initial-val="" class="cockpit-input" value="${escapeHtml(state.domainInputDraft || '')}" placeholder="Enter app name (e.g. tubi, plutotv, peacock, plex), domain (netflix.com), or IP/CIDR" style="flex: 1 1 220px; font-family: var(--font-mono); font-size: 13px;">
          <button id="btn-discover-app" class="hud-toggle-btn btn-success" ${state.appDiscovery?.running ? 'disabled' : ''} style="font-weight: 800; padding: 9px 14px;" title="Search built-in & online community catalog for all domains used by an app">
            ${state.appDiscovery?.running ? '⏳ Searching...' : '🔎 Find App Domains'}
          </button>
          <button id="btn-test-domain" class="hud-toggle-btn btn-save-setting" ${state.domainTest?.running ? 'disabled' : ''} style="font-weight: 800; padding: 9px 16px;" title="Compare how this domain or app responds over VPN vs. Direct ISP WAN">
            ${state.domainTest?.running ? '⏳ Probing...' : '🔍 Test Domain (VPN vs. WAN)'}
          </button>
          <button id="btn-add-domain" class="hud-toggle-btn btn-primary" style="padding: 9px 18px;">➕ Add Domain(s)</button>
          ${inPopup && domains.length > 0 ? '<button type="button" class="hud-toggle-btn btn-danger" onclick="window.clearDomainBypassesUI()" style="padding: 9px 14px;" title="Remove all custom domain bypass rules">🧹 Clear all</button>' : ''}
        </div>

        ${(() => {
          const ad = state.appDiscovery;
          if (!ad) return '';
          if (ad.running) {
            return `<div class="card" style="margin-bottom: 16px; padding: 14px; background: rgba(16, 185, 129, 0.08); border: 1px solid rgba(16, 185, 129, 0.35); text-align: center; color: var(--status-emerald);"><strong>⏳ Discovering domains for "${escapeHtml(ad.query)}"...</strong></div>`;
          }
          if (ad.error) {
            return `<div class="card" style="margin-bottom: 16px; padding: 12px 14px; background: rgba(239, 68, 68, 0.12); border: 1px solid var(--status-coral); display: flex; justify-content: space-between; align-items: center; gap: 10px;"><span style="color: var(--status-coral); font-size: 12.5px; font-weight: 700;">❌ ${escapeHtml(ad.error)}</span><button class="hud-toggle-btn btn-sm" onclick="window.dismissAppDiscovery()">✕ Dismiss</button></div>`;
          }
          const r = ad.result;
          if (!r || !Array.isArray(r.domains)) return '';
          const bypassedSet = new Set((r.already_bypassed || []).map(x => String(x).toLowerCase()));
          domains.forEach(d => bypassedSet.add(String(d).toLowerCase()));
          const sourceBadge = r.learned_saved
            ? '<span class="badge-pass" style="font-size: 10.5px;">✨ NEW APP LEARNED &amp; SAVED TO CATALOG</span>'
            : (r.source === 'learned_catalog'
              ? '<span class="badge-pass" style="font-size: 10.5px;">📚 SAVED IN LOCAL APP CATALOG</span>'
              : '<span class="badge-neutral" style="font-size: 10.5px; color: var(--accent-cyan);">⚡ BUILT-IN APP CATALOG</span>');
          return `
            <div class="card" style="margin-bottom: 16px; padding: 14px 16px; background: rgba(16, 185, 129, 0.08); border: 1.5px solid rgba(16, 185, 129, 0.45);">
              <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 10px; flex-wrap: wrap;">
                <div>
                  <div style="font-size: 13.5px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                    <span>🔎 Discovered ${r.domains.length} Domain(s) for "${escapeHtml(r.app || r.query)}"</span>
                    ${sourceBadge}
                  </div>
                  <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px;">
                    ${r.learned_saved ? `Automatically saved to ${escapeHtml(appCatPath)} so future lookups for this app work offline.` : 'Bypass all discovered domains below in 1 click, or save them as a reusable 1-Click Preset.'}
                  </div>
                </div>
                <button class="hud-toggle-btn btn-sm" onclick="window.dismissAppDiscovery()">✕ Dismiss</button>
              </div>
              <div style="display: flex; gap: 6px; flex-wrap: wrap; margin-top: 10px;">
                ${r.domains.map(d => {
                  const isByp = bypassedSet.has(String(d).toLowerCase());
                  return `<span class="card" style="padding: 3px 9px; font-family: var(--font-mono); font-size: 11.5px; background: var(--bg-surface-recessed); color: ${isByp ? 'var(--status-emerald)' : 'var(--text-main)'};">${isByp ? '✓ ' : '🌐 '}${escapeHtml(d)}</span>`;
                }).join('')}
              </div>
              <div style="display: flex; gap: 8px; flex-wrap: wrap; margin-top: 12px; justify-content: flex-end;">
                <button class="hud-toggle-btn btn-save-setting" onclick="window.saveDiscoveredAsPreset()" style="padding: 6px 12px; font-size: 11.5px;">💾 Save as 1-Click Preset</button>
                <button class="hud-toggle-btn btn-success-solid" onclick="window.bypassDiscoveredAppDomains()" style="padding: 6px 14px; font-size: 11.5px;">➕ Bypass All ${r.domains.length} Domain(s) via WAN</button>
              </div>
            </div>
          `;
        })()}

        ${renderDomainTestResultHtml({ idPrefix: 'split', marginBottom: '16px', marginTop: '0' })}

        <div id="domains-list">
          ${renderDomainBypassListSection(domains)}
        </div>
      </div>`}
    </div>
  `;
}
window.renderSplitDomainsCard = renderSplitDomainsCard;

export function bindSplitDomainsCardEvents(root = document) {
  const q = (sel) => root.querySelector(sel);
  const newDomEl = q('#new-domain-input');
  newDomEl?.addEventListener('input', (e) => {
    state.domainInputDraft = e.target.value;
  });
  q('#btn-add-domain')?.addEventListener('click', async () => {
    const ok = await addDomainBypass();
    if (ok) state.domainInputDraft = '';
  });
  newDomEl?.addEventListener('keydown', async (e) => {
    if (e.key === 'Enter') {
      e.preventDefault();
      const ok = await addDomainBypass();
      if (ok) state.domainInputDraft = '';
    }
  });
  q('#btn-discover-app')?.addEventListener('click', () => window.discoverAppDomainsUI && window.discoverAppDomainsUI());
  q('#btn-test-domain')?.addEventListener('click', testDomainBypass);
  q('#btn-clear-domains')?.addEventListener('click', () => clearBypasses('clearDomainBypasses', 'domain'));
  const dismissDomainTestFn = () => {
    state.domainTest = null;
    renderContentArea();
  };
  q('#btn-dismiss-domain-test')?.addEventListener('click', dismissDomainTestFn);
  q('#btn-dismiss-domain-test-err')?.addEventListener('click', dismissDomainTestFn);
  const domFilterEl = q('#domain-filter-input');
  if (domFilterEl) {
    bindDebouncedSearchInput(domFilterEl, {
      key: 'domain-filter-input',
      stateField: 'domainFilterQuery',
      delayMs: 120,
      resolveInput: () => (window.getActiveEl ? window.getActiveEl('domain-filter-input') : document.getElementById('domain-filter-input'))
    });
  }
  root.querySelectorAll('.btn-remove-domain').forEach(btn =>
    btn.addEventListener('click', () => removeDomainBypass(btn.getAttribute('data-domain')))
  );
}
window.bindSplitDomainsCardEvents = bindSplitDomainsCardEvents;

export function renderSplitInterfacesCard({ inPopup = false } = {}) {
  const ifaces = Array.isArray(state.interfaces) && state.interfaces.length > 0
    ? state.interfaces
    : (Array.isArray(state.splitTunnel?.interfaces) ? state.splitTunnel.interfaces : []);
  const open = inPopup || isCardOpen('split-interfaces');
  return `
    <div ${inPopup ? '' : 'id="split-interfaces" '}data-card-id="split-interfaces" class="card" style="${inPopup ? 'margin-bottom: 0; padding: 18px 20px;' : 'margin-top: 24px;'}">
      ${inPopup ? `
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px; flex-wrap: wrap; gap: 8px;">
          <div style="font-size: 12px; color: var(--text-muted);">Send an entire network (such as Guest Wi-Fi or an IoT VLAN) straight over your normal internet connection</div>
          ${ifaces.some(i => i.bypassed) ? '<button id="btn-clear-networks" class="hud-toggle-btn btn-danger btn-sm" title="Remove every network bypass rule">🧹 Clear all</button>' : ''}
        </div>
      ` : renderCardHeader({
        id: 'split-interfaces',
        icon: '📶',
        title: `Network Interface &amp; Wi-Fi SSID Bypass (${ifaces.length})`,
        subtitle: 'Send an entire network (such as Guest Wi-Fi or an IoT VLAN) straight over your normal internet connection',
        helpTopic: 'split-interfaces',
        helpTitle: 'Learn about interface & Wi-Fi bypass',
        relatedKey: 'split-interfaces',
        open,
        onToggle: "window.toggleCard('split-interfaces')",
        extraRightHtml: ifaces.some(i => i.bypassed) ? '<button id="btn-clear-networks" class="hud-toggle-btn btn-danger" title="Remove every network bypass rule">🧹 Clear all</button>' : ''
      })}
      ${!open ? '' : `<div style="${inPopup ? '' : 'padding: 20px;'}">
        ${ifaces.length === 0 ? '<div style="color: var(--text-dim); text-align: center; padding: 12px 0;">No configurable network interfaces detected.</div>' : `
          <div style="display: flex; flex-direction: column; gap: 10px;">
            ${ifaces.map(iface => `
              <div class="card" style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; padding: 12px 16px; background: var(--bg-surface-recessed); border-color: ${iface.bypassed ? 'rgba(245, 158, 11, 0.3)' : 'rgba(255, 255, 255, 0.06)'};">
                <div>
                  <div class="u-flex-center-wrap">
                    <strong style="color: var(--text-main); font-size: 14px;">${escapeHtml((iface.interface || '').toUpperCase())}</strong>
                    <span class="${iface.bypassed ? 'badge-warn' : 'badge-pass'}">${iface.bypassed ? '🌐 DIRECT WAN (Bypassed)' : '🛡️ ENCRYPTED (VPN)'}</span>
                  </div>
                  <div style="font-size: 11.5px; color: var(--text-dim); margin-top: 3px; font-family: var(--font-mono);">Device: ${escapeHtml(iface.device || '')} ${iface.ip ? `• Subnet: ${escapeHtml(iface.ip)}` : ''}</div>
                </div>
                <button class="hud-toggle-btn btn-iface-toggle" data-iface="${escapeHtml(iface.interface || '')}" data-dev="${escapeHtml(iface.device || '')}" data-bypassed="${iface.bypassed ? 'true' : 'false'}" style="color: ${iface.bypassed ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-weight: 700; font-size: 12px; padding: 7px 14px; border-color: ${iface.bypassed ? 'rgba(16, 185, 129, 0.4)' : 'rgba(245, 158, 11, 0.4)'};">
                  ${iface.bypassed ? '🛡️ Route via VPN' : '🌐 Bypass VPN'}
                </button>
              </div>
            `).join('')}
          </div>
        `}
      </div>`}
    </div>
  `;
}
window.renderSplitInterfacesCard = renderSplitInterfacesCard;

export function bindSplitInterfacesCardEvents(root = document) {
  root.querySelector('#btn-clear-networks')?.addEventListener('click', () => (window.clearBypasses || clearBypasses)('clearNetworkBypasses', 'network'));
  root.querySelectorAll('.btn-iface-toggle').forEach(btn => {
    btn.addEventListener('click', () => {
      (window.toggleInterfaceBypass || toggleInterfaceBypass)(
        btn.getAttribute('data-iface'),
        btn.getAttribute('data-dev'),
        btn.getAttribute('data-bypassed') === 'true'
      );
    });
  });
}
window.bindSplitInterfacesCardEvents = bindSplitInterfacesCardEvents;

export function formatHardwareLedLabel(rawName) {
  const raw = String(rawName || '').trim();
  if (!raw) return '⚪ Disabled';
  const cap = (seg) => seg.replace(/[-_]+/g, ' ').replace(/\b[a-z]/g, ch => ch.toUpperCase());
  const parts = raw.split(':').filter(Boolean);
  if (parts.length >= 2) {
    const color = cap(parts[parts.length - 2]);
    const func = cap(parts[parts.length - 1]);
    return `${color} — ${func} (${raw})`;
  }
  return `${cap(raw)} (${raw})`;
}

export function enhanceLedDeviceControl(root = document) {
  if (!root || typeof root.querySelector !== 'function') return;
  const ledSel = root.querySelector('#set-LED_DEVICE');
  if (!ledSel) return;
  Array.from(ledSel.options || []).forEach((opt) => {
    if (!opt.value || opt.dataset.ledFormatted === '1') return;
    opt.textContent = formatHardwareLedLabel(opt.value);
    opt.dataset.ledFormatted = '1';
  });
  const parent = ledSel.parentElement;
  if (!parent || parent.querySelector('#btn-blink-led')) return;
  const blinkBtn = document.createElement('button');
  blinkBtn.type = 'button';
  blinkBtn.id = 'btn-blink-led';
  blinkBtn.className = 'hud-toggle-btn btn-sm';
  blinkBtn.style.cssText = 'color: var(--accent-cyan); font-weight: 700; white-space: nowrap;';
  blinkBtn.title = 'Blink the selected physical router LED for 3 seconds to visually identify it';
  blinkBtn.textContent = '💡 Blink LED (3s)';
  blinkBtn.addEventListener('click', (e) => {
    e.preventDefault();
    e.stopPropagation();
    const curLed = String(ledSel.value || '').trim();
    if (!curLed) {
      showToast('Select a physical router LED first before blinking it.', 'warning');
      ledSel.focus();
      return;
    }
    if (typeof window.testLedUI === 'function') {
      window.testLedUI(curLed);
    } else {
      showToast('LED blink test is unavailable on this router firmware.', 'info');
    }
  });
  const modeSel = parent.querySelector('#set-LED_MODE');
  if (modeSel && modeSel.nextSibling) {
    parent.insertBefore(blinkBtn, modeSel.nextSibling);
  } else {
    parent.appendChild(blinkBtn);
  }
}
window.enhanceLedDeviceControl = enhanceLedDeviceControl;

export function renderSettingsVaultCard({ inPopup = false, forceOpen = false, bareWrapper = false } = {}) {
  const providerRows = normalizeVaultProviderRows(state.vaultStatus);
  const storedCount = providerRows.filter(p => p.stored).length;
  const open = inPopup || forceOpen || isCardOpen('settings-vault');
  const vaultPath = COCKPIT_DEFAULTS.PATHS?.VAULT || '/etc/wgopilot/vault';
  const wgCfgPath = COCKPIT_DEFAULTS.PATHS?.WG_CONFIG || '/etc/wgopilot/wg_config';
  const cfgProv = String(state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
  const liveProv = String(state.status?.active_provider || '').trim().toLowerCase();
  const isConn = Boolean(state.status?.connected);
  const isDisc = Boolean(window.isDiscreetModeActive?.());

  const innerHtml = `
    ${renderCardHeader({
      id: 'settings-vault',
      icon: '🔐',
      title: 'Hardware Credential Vault',
      subtitle: `Zero-exposure storage in <code>${escapeHtml(vaultPath)}</code> (AES-256-CBC • <code>0600</code>). No key or token characters are ever displayed in the browser.`,
      helpTopic: 'keys',
      helpTitle: 'Learn about the hardware credential vault',
      relatedKey: 'settings-vault',
      badgesHtml: `<span class="${storedCount > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px; margin-left: 8px;">${storedCount > 0 ? `🟢 ${storedCount} KEY${storedCount === 1 ? '' : 'S'} STORED` : '⚪ EMPTY'}</span>${window.renderProviderContextBadge?.(cfgProv, { compact: true, actionVerb: 'Configured' }) || ''}`,
      open,
      inPopup,
      hideInPopup: true,
      onToggle: "window.toggleCard('settings-vault')"
    })}
    ${!open ? '' : `<div style="padding: 14px 20px 18px 20px;">
      ${providerRows.map(p => {
        const isCfgRow = Boolean(!isDisc && cfgProv && p.key === cfgProv);
        const isLiveRow = Boolean(!isDisc && isConn && liveProv && p.key === liveProv);
        const tokLabel = escapeHtml(p.authSecretLabel || 'Access Token');
        const tokHintAttr = p.authSecretHint ? ` title="${escapeHtml(p.authSecretHint)}"` : '';
        return `
        <div class="card" style="padding: 12px 16px; margin-bottom: 10px; background: var(--bg-surface-recessed); border-color: ${p.stored ? 'rgba(16, 185, 129, 0.28)' : 'var(--border-subtle)'};">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <div class="u-flex-center-wrap">
              <span style="font-size: 18px;">${p.icon}</span>
              <strong style="color: var(--text-main); font-size: 14px;">${escapeHtml(p.label)}</strong>
              ${isCfgRow ? '<span class="badge-neutral" style="font-size: 10.5px;">⚙️ Configured</span>' : ''}
              ${isLiveRow ? '<span class="badge-pass" style="font-size: 10.5px;">🟢 Live Tunnel</span>' : ''}
              ${p.stored ? '<span class="badge-pass" style="font-size: 11px;">🔒 Key Encrypted in Vault (AES-256-CBC • 0600)</span>' : '<span class="badge-neutral" style="font-size: 11px;">⚪ No Key Stored</span>'}
              ${p.supportsTokens ? (p.hasToken ? `<span class="badge-pass" style="font-size: 11px;"${tokHintAttr}>🔑 ${tokLabel} Encrypted in Vault</span>` : `<span class="badge-neutral" style="font-size: 11px;"${tokHintAttr}>🔑 ${tokLabel} Optional (None Stored)</span>`) : ''}
            </div>
            <div class="u-flex-gap6-wrap">
              ${p.stored ? `<button class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.vaultActionUI('${escapeJsAttr(p.key)}', 'validate_key')">🔍 Validate Key</button>` : ''}
              <button class="hud-toggle-btn btn-sm" onclick="window.promptReplaceVaultSecret('${escapeJsAttr(p.key)}', '${escapeJsAttr(p.label)}', 'key')" style="font-weight: 700;">✏️ ${p.stored ? 'Replace Key' : 'Enter Key'}</button>
              ${p.stored ? `<button class="hud-toggle-btn btn-danger btn-sm" onclick="window.vaultActionUI('${escapeJsAttr(p.key)}', 'delete_key')">🗑️ Delete Key</button>` : ''}
              ${p.supportsTokens ? `
                ${p.hasToken ? `<button class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.vaultActionUI('${escapeJsAttr(p.key)}', 'validate_token')"${tokHintAttr}>🔍 Validate ${tokLabel}</button>` : ''}
                <button class="hud-toggle-btn btn-sm" onclick="window.promptReplaceVaultSecret('${escapeJsAttr(p.key)}', '${escapeJsAttr(p.label)}', 'token')" style="font-weight: 700;"${tokHintAttr}>🔑 ${p.hasToken ? `Replace ${tokLabel}` : `Enter ${tokLabel}`}</button>
                ${p.hasToken ? `<button class="hud-toggle-btn btn-danger btn-sm" onclick="window.vaultActionUI('${escapeJsAttr(p.key)}', 'delete_token')">🗑️ Delete ${tokLabel}</button>` : ''}
              ` : ''}
            </div>
          </div>
        </div>
      `;
      }).join('')}
      <div style="margin-top: 10px; padding: 10px 14px; background: rgba(0, 180, 216, 0.07); border-left: 3px solid var(--accent-cyan); border-radius: var(--radius-sm); font-size: 12px; color: var(--text-muted); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
        <span style="flex: 1 1 300px;">🔒 <strong>Saved Profile Sync &amp; Validation:</strong> Replacing a provider key can automatically update saved <code>.conf</code> files in <code>${escapeHtml(wgCfgPath)}/</code> and validate Peer PublicKeys.</span>
        <div class="u-flex-center-wrap">
          <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="${inPopup ? "window.expandCardPopupToFullPage('configs')" : "window.navigate('configs')"}">📁 View Installed .conf / .ovpn Files</button>
          <button type="button" class="hud-toggle-btn btn-danger btn-sm" onclick="window.promptEmergencyClearCredentials()" title="Safely clear stored Vault keys, tokens, and tunnel profiles while keeping WGOPilot installed">🧹 Clear All Stored Keys &amp; Profiles</button>
        </div>
      </div>
    </div>`}
  `;
  return bareWrapper ? innerHtml : `<div class="card" style="margin-bottom: ${inPopup ? '0' : '20px'};">${innerHtml}</div>`;
}
window.renderSettingsVaultCard = renderSettingsVaultCard;

export function renderSettingsAliasesCard({ inPopup = false, forceOpen = false } = {}) {
  const list = state.aliasList || [];
  const open = inPopup || forceOpen || isCardOpen('settings-aliases');
  const cfgProv = String(state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
  const hasCatalog = Array.isArray(state.destinations) && state.destinations.length > 0;
  return `
    <div ${inPopup ? '' : 'id="settings-aliases" '}data-card-id="settings-aliases" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'};">
      ${renderCardHeader({
        id: 'settings-aliases',
        icon: '🏷️',
        title: 'Custom Destination Aliases',
        subtitle: 'Create custom shortcuts like <b>home</b>, <b>work</b>, <b>hq</b>, or <b>branch</b> for gateways you connect to frequently. (All 225+ 3-letter airport codes like <b>CLT</b>, <b>MIA</b>, and <b>LHR</b> are already built-in!)',
        helpTopic: 'settings-aliases',
        badgesHtml: `<span class="badge-neutral" style="font-size: 10px; margin-left: 8px; color: var(--accent-cyan);">🏷️ ${list.length} ALIAS${list.length === 1 ? '' : 'ES'}</span>${window.renderProviderContextBadge?.(cfgProv, { compact: true, actionVerb: 'Configured' }) || ''}`,
        open,
        inPopup,
        hideInPopup: true,
        onToggle: "window.toggleCard('settings-aliases')"
      })}
      ${!open ? '' : `<div style="padding: 16px 20px;">
        ${inPopup ? '<div style="font-size: 12.5px; color: var(--text-muted); margin-bottom: 12px; line-height: 1.5;">Create custom shortcuts like <b>home</b>, <b>work</b>, <b>hq</b>, or <b>branch</b> for gateways you connect to frequently. (All 225+ 3-letter airport codes like <b>CLT</b>, <b>MIA</b>, and <b>LHR</b> are already built-in!)</div>' : ''}
        ${list.length === 0 ? '<div style="color: var(--text-dim); padding: 8px 0;">No custom aliases defined yet (e.g. home, work, hq, branch).</div>' : list.map(a => {
          const isAvail = !hasCatalog || isTargetAvailableInDestinations(`${a.city || ''}:${a.country || ''}`);
          return `
          <div class="card-row">
            <span style="display: inline-flex; align-items: center; flex-wrap: wrap; gap: 4px;"><strong style="font-family: var(--font-mono); color: var(--accent-cyan);">${escapeHtml(a.alias)}</strong> <span class="card-row-label">→ ${escapeHtml(a.city)} (${escapeHtml(String(a.country || '').toUpperCase())})</span>${isAvail ? '' : renderTargetUnavailableBadge(cfgProv)}</span>
            <div style="display: flex; gap: 6px; align-items: center;">
              <button type="button" class="hud-toggle-btn btn-sm" onclick="window.editCustomAliasUI('${escapeJsAttr(a.alias)}', '${escapeJsAttr(a.city)}', '${escapeJsAttr(a.country)}')">✏️ Edit</button>
              <button type="button" class="hud-toggle-btn btn-alias-remove" data-alias="${escapeHtml(a.alias)}">🗑️ Remove</button>
            </div>
          </div>`;
        }).join('')}
        ${getAliasCatalogDatalistsHtml()}
        <div style="display: flex; gap: 10px; flex-wrap: wrap; margin-top: 14px; align-items: flex-end;">
          <div style="flex: 1 1 115px;">
            <label class="form-label">Custom Alias</label>
            <input id="alias-name" class="cockpit-input" placeholder="e.g. home, work, hq" maxlength="16">
            <div class="u-text-xs-dim-mt3">Short name (2–16 chars)</div>
          </div>
          <div style="flex: 1 1 95px;">
            <label class="form-label">Country (2-Letter)</label>
            <input id="alias-cc" list="alias-country-datalist" oninput="window.onAliasCountryInput(this.value)" class="cockpit-input" placeholder="US" maxlength="2" style="text-transform: uppercase;">
            <div class="u-text-xs-dim-mt3">ISO code (e.g. US, GB, CA)</div>
          </div>
          <div style="flex: 2 1 160px;">
            <label class="form-label">Verified Provider City</label>
            <input id="alias-city" list="alias-city-datalist" oninput="window.onAliasCityInput(this.value)" class="cockpit-input" placeholder="Select or type city (e.g. charlotte)">
            <div class="u-text-xs-dim-mt3">City from your VPN provider's server catalog</div>
          </div>
          <button id="btn-alias-add" class="hud-toggle-btn btn-primary alias-add-btn" style="padding: 10px 20px;">💾 Save Alias</button>
        </div>
      </div>`}
    </div>
  `;
}
window.renderSettingsAliasesCard = renderSettingsAliasesCard;

export function bindSettingsAliasesCardEvents(root = document) {
  root.querySelector('#btn-alias-add')?.addEventListener('click', addCustomAliasUI);
  root.querySelectorAll('.btn-alias-remove').forEach(b =>
    b.addEventListener('click', () => removeCustomAliasUI(b.getAttribute('data-alias')))
  );
}
window.bindSettingsAliasesCardEvents = bindSettingsAliasesCardEvents;

export function renderSettingsPortForwardCard({ inPopup = false, forceOpen = false } = {}) {
  const pf = state.portForward || {};
  const open = inPopup || forceOpen || isCardOpen('settings-portforward');
  const curProv = String(state.status?.provider || state.settings?.provider || '').toLowerCase();
  const pfProviders = getAutomatedProviderIds().filter(id => providerSupportsPortForwarding(id));
  const pfTitle = pfProviders.length > 0
    ? `VPN Automated Port Forwarding (NAT-PMP / API — ${pfProviders.map(id => escapeHtml(getProviderMeta(id)?.name || id.toUpperCase())).join(', ')})`
    : 'VPN Automated Port Forwarding (NAT-PMP / API)';
  return `
    <div ${inPopup ? '' : 'id="settings-portforward" '}data-card-id="settings-portforward" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'};">
      ${inPopup ? `
        <div style="padding: 14px 20px 0 20px; display: flex; justify-content: flex-end;">
          <button id="btn-toggle-portforward" class="hud-toggle-btn" style="color: ${pf.enabled ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 700; white-space: nowrap;">
            ${pf.enabled ? `🟢 PORT FORWARD ACTIVE${pf.port ? ` (:${escapeHtml(String(pf.port))})` : ''}` : '⚪ PORT FORWARD DISABLED'}
          </button>
        </div>
      ` : renderCardHeader({
        id: 'settings-portforward',
        icon: '⚡',
        title: pfTitle,
        subtitle: 'Maintains an automated keep-alive lease with your VPN provider and redirects traffic to a local server',
        helpTopic: 'settings-portforward',
        helpTitle: 'Learn about port forwarding',
        relatedKey: 'settings-portforward',
        open,
        inPopup,
        pinCollapseTopRight: true,
        onToggle: "window.toggleCard('settings-portforward')",
        extraRightHtml: `
          <button id="btn-toggle-portforward" class="hud-toggle-btn" style="color: ${pf.enabled ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 700; white-space: nowrap;">
            ${pf.enabled ? `🟢 PORT FORWARD ACTIVE${pf.port ? ` (:${escapeHtml(String(pf.port))})` : ''}` : '⚪ PORT FORWARD DISABLED'}
          </button>
        `
      })}
      ${!open ? '' : `<div style="padding: 20px;">
        ${!providerSupportsPortForwarding(curProv) ? `
          <div style="margin-bottom: 14px; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); font-size: 12px; color: var(--status-amber);">
            ⚠️ <strong>Provider Compatibility Notice:</strong> Automated VPN Port Forwarding (NAT-PMP / API) is only supported by ${getAutomatedProviderIds().filter(id => providerSupportsPortForwarding(id)).map(id => `<strong>${escapeHtml(getProviderMeta(id)?.name || id.toUpperCase())}</strong>`).join(', ')}, and compatible <strong>Custom</strong> gateways. Your active provider (<strong>${escapeHtml((curProv || 'current').toUpperCase())}</strong>) does not support automated inbound port leases.
          </div>
        ` : ''}
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px; margin-bottom: 20px;">
          <div class="card" style="padding: 12px; background: var(--bg-surface-recessed);">
            <div class="u-label-caps">Active Leased Port</div>
            <div style="font-size: 22px; font-weight: 800; color: ${pf.active ? 'var(--accent-cyan)' : 'var(--text-dim)'}; font-family: var(--font-mono); margin-top: 4px;">${pf.active ? escapeHtml(String(pf.port || '--')) : '--'}</div>
            <div class="u-text-xs-muted">${pf.active ? `Renews every 45s (${escapeHtml(pf.protocol || 'NAT-PMP')})` : 'Waiting for lease...'}</div>
          </div>
          <div class="card" style="padding: 12px; background: var(--bg-surface-recessed);">
            <div class="u-label-caps">Forwarded Destination</div>
            <div style="font-size: 15px; font-weight: 700; color: var(--text-main); font-family: var(--font-mono); margin-top: 6px;">${pf.target_ip ? `${escapeHtml(pf.target_ip)}:${escapeHtml(String(pf.target_port || pf.port || ''))}` : 'Local Router'}</div>
            <div class="u-text-xs-muted">Internal LAN redirect destination</div>
          </div>
        </div>
        <div style="display: flex; gap: 10px; align-items: flex-end; flex-wrap: wrap;">
          <div style="flex: 2; min-width: 180px;">
            <label class="form-label">Target LAN Device IP (Leave blank for Router)</label>
            <input type="text" id="pf-target-ip" class="cockpit-input" placeholder="e.g. ${getDynamicLanExampleIp(100)}" value="${escapeHtml(pf.target_ip || '')}">
            <div class="u-text-xs-dim-mt3">LAN device IPv4 receiving inbound forwarded packets (e.g. game console, PC, or NAS)</div>
          </div>
          <div style="flex: 1; min-width: 120px;">
            <label class="form-label">LAN Port (Optional)</label>
            <input type="text" id="pf-target-port" class="cockpit-input" placeholder="e.g. 8080" value="${escapeHtml(pf.target_port || '')}">
            <div class="u-text-xs-dim-mt3">Leave blank to match the leased VPN port</div>
          </div>
          <button id="btn-save-pf-target" class="hud-toggle-btn btn-primary" style="padding: 10px 20px; margin-bottom: 18px;">💾 Save Target</button>
        </div>
      </div>`}
    </div>
  `;
}
window.renderSettingsPortForwardCard = renderSettingsPortForwardCard;

export function bindSettingsPortForwardCardEvents(root = document) {
  root.querySelector('#btn-toggle-portforward')?.addEventListener('click', togglePortForward);
  root.querySelector('#btn-save-pf-target')?.addEventListener('click', savePortForwardTarget);
}
window.bindSettingsPortForwardCardEvents = bindSettingsPortForwardCardEvents;

function formatCronHumanLabel(expr) {
  const s = String(expr || '').trim();
  if (!s || s === 'off') return 'Disabled (Off)';
  if (s === '* * * * *') return 'Every 1 minute';
  const minMatch = s.match(/^\*\/(\d+)\s+\*\s+\*\s+\*\s+\*$/);
  if (minMatch) return `Every ${minMatch[1]} minute${minMatch[1] === '1' ? '' : 's'}`;
  const hrMatch = s.match(/^0\s+\*\/(\d+)\s+\*\s+\*\s+\*$/);
  if (hrMatch) return `Every ${hrMatch[1]} hour${hrMatch[1] === '1' ? '' : 's'}`;
  if (s === '0 3 * * *') return 'Daily at 03:00 AM';
  if (s === '30 3 * * *') return 'Daily at 03:30 AM';
  if (s === '0 4 1 * *') return 'Monthly on the 1st at 04:00 AM';
  if (s === '0 4 * * 0') return 'Weekly on Sunday at 04:00 AM';
  if (s === '30 3 * * 0') return 'Weekly on Sunday at 03:30 AM';
  return `Custom (${s})`;
}

export function renderMaintAutopilotCard({ inPopup = false } = {}) {
  const m = state.maintenance || {};
  const ap = m.autopilot || {}, sb = m.standby || {};
  const lastParts = (ap.last_event || '').split('|');
  const lastEvent = lastParts.length >= 4 ? `${lastParts[1]} • ${lastParts[2]} • ${lastParts[3]}` : (ap.last_event || 'No events recorded yet');
  const curApSched = (ap.enabled && ap.schedule) ? String(ap.schedule).trim() : 'off';
  const defLoad = COCKPIT_DEFAULTS.LOAD_THRESHOLD ?? 80;
  const defLoss = COCKPIT_DEFAULTS.MAX_LOSS_PCT ?? 40;
  const defRtt = COCKPIT_DEFAULTS.MAX_RTT_MS ?? 450;
  const curLoad = ap.load_threshold ?? state.settings?.load_threshold ?? defLoad;
  const curLoss = ap.max_loss_pct ?? state.settings?.advanced?.max_loss_pct ?? state.settings?.max_loss_pct ?? defLoss;
  const curRtt = ap.max_rtt_ms ?? state.settings?.advanced?.max_rtt_ms ?? state.settings?.max_rtt_ms ?? defRtt;
  const isAuto = ap.provider_automated !== false && sb.provider_automated !== false;
  const rawTodCfg = String(state.settings?.tod_rotation_schedule || ap.tod_rotation_schedule || '').trim();
  const rawTod = rawTodCfg.toLowerCase() === 'off' ? '' : rawTodCfg;
  const cfgProv = String(state.settings?.provider || state.status?.provider || '').trim().toLowerCase();
  const provBadgeHtml = window.renderProviderContextBadge?.(cfgProv, { compact: true, actionVerb: 'Configured' }) || '';
  const hasCatalog = Array.isArray(state.destinations) && state.destinations.length > 0;
  const fmtT = (t) => window.formatCockpitTime ? window.formatCockpitTime(t) : t;
  const todEntries = rawTod
    ? rawTod.split(',').map(part => {
        const [tm, dest] = part.trim().split('=');
        const destStr = dest ? dest.trim() : '';
        const tmStr = tm ? tm.trim() : '';
        return {
          raw: part.trim(),
          tm: tmStr,
          dest: destStr,
          label: (tmStr && destStr) ? `${fmtT(tmStr)} → ${destStr}` : part.trim(),
          available: !hasCatalog || !destStr || isTargetAvailableInDestinations(destStr)
        };
      })
    : [];
  const formattedTodPreview = todEntries.map(e => e.label).join(' • ');
  const unavailableTodEntries = todEntries.filter(e => !e.available);

  return `
    <div class="grid-2">
      <div ${inPopup ? '' : 'id="maint-autopilot" '}data-card-id="maint-autopilot" class="card" style="margin-bottom: 0; background: var(--bg-surface-recessed);">
        <div class="card-header" style="flex-wrap: wrap; gap: 8px;">
          <div>
            <div class="card-title" style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;"><span>✈️</span> Autopilot (Self-Healing Monitor) ${provBadgeHtml} ${inPopup ? '' : `<span style="display: inline-flex; align-items: center; gap: 6px; white-space: nowrap; flex-shrink: 0;"><button class="card-help-btn" onclick="window.showHelpModal('maint-autopilot')" title="Learn about Autopilot">ℹ️ Help</button> ${renderRelatedMenuBtn('maint-autopilot')}</span>`}</div>
            ${inPopup ? '' : '<div class="u-card-sub">Configure check frequency, server load/loss/latency failover thresholds, and time-of-day server rotation</div>'}
          </div>
          <button id="btn-maint-autopilot" class="hud-toggle-btn ${ap.enabled ? 'btn-state-recommended' : 'btn-state-custom'}" style="font-weight: 700; color: ${ap.enabled ? 'var(--status-emerald)' : 'var(--text-dim)'};">
            ${ap.enabled ? '🟢 ENABLED (Click to Disable)' : '⚪ DISABLED (Click to Enable)'}
          </button>
        </div>
        <div class="card-row">
          <div>
            <span class="card-row-label" style="display:block;">Autopilot Check Schedule</span>
            <div class="u-text-xs-dim">How often Autopilot verifies tunnel handshakes, ping latency, and server load</div>
          </div>
          <select id="maint-autopilot-sched" data-initial-val="${escapeHtml(curApSched)}" class="cockpit-select" onchange="window.handleStagedControlChange?.(this)" style="font-size: 12px; padding: 5px 10px;">
            <option value="*/5 * * * *" ${curApSched === '*/5 * * * *' ? 'selected' : ''}>Every 5 minutes</option>
            <option value="*/10 * * * *" ${curApSched === '*/10 * * * *' ? 'selected' : ''}>Every 10 minutes</option>
            <option value="*/15 * * * *" ${curApSched === '*/15 * * * *' ? 'selected' : ''}>Every 15 minutes</option>
            <option value="off" ${curApSched === 'off' ? 'selected' : ''}>Disabled (Off)</option>
            ${!['*/5 * * * *', '*/10 * * * *', '*/15 * * * *', 'off'].includes(String(curApSched)) ? `<option value="${escapeHtml(curApSched)}" selected>${escapeHtml(formatCronHumanLabel(curApSched))}</option>` : ''}
          </select>
        </div>
        <div class="card-row" style="flex-wrap: wrap; gap: 8px;">
          <div>
            <span class="card-row-label" style="display:block;">Max Server Load Threshold (%)</span>
            <div class="u-text-xs-dim">Automatically switch servers when active VPN server load exceeds this percentage</div>
          </div>
          <div style="display: flex; flex-direction: column; align-items: flex-end; gap: 3px;">
            <div style="display: flex; gap: 6px; align-items: center;">
              <input id="maint-input-load-thr" data-initial-val="${escapeHtml(String(curLoad))}" oninput="window.handleStagedControlChange?.(this)" onchange="window.handleStagedControlChange?.(this)" class="cockpit-input" type="number" min="0" max="100" value="${escapeHtml(String(curLoad))}" ${!isAuto ? 'disabled title="Automated provider required"' : ''} style="width: 78px; font-size: 12px; padding: 5px 8px; font-family: var(--font-mono);">
            </div>
            <div class="u-text-xs-dim">Default: ${defLoad}%</div>
          </div>
        </div>
        <div class="card-row" style="flex-wrap: wrap; gap: 8px;">
          <div title="Automatically fail over to Warm Standby when packet loss or ping RTT spikes above these limits (0 = off)">
            <span class="card-row-label" style="display:block;">Packet-Loss &amp; Ping RTT Ceilings</span>
            <div class="u-text-xs-dim">Fail over to Warm Standby if packet loss (%) or ping latency (ms) spikes above these limits</div>
          </div>
          <div style="display: flex; flex-direction: column; align-items: flex-end; gap: 3px;">
            <div class="u-flex-wrap-gap6">
              <span class="u-text-xs-dim">Loss %:</span>
              <input id="maint-input-max-loss" data-initial-val="${escapeHtml(String(curLoss))}" oninput="window.handleStagedControlChange?.(this)" onchange="window.handleStagedControlChange?.(this)" class="cockpit-input" type="number" min="0" max="90" value="${escapeHtml(String(curLoss))}" style="width: 68px; font-size: 12px; padding: 5px 8px; font-family: var(--font-mono);">
              <span style="font-size: 11px; color: var(--text-dim); margin-left: 2px;">RTT ms:</span>
              <input id="maint-input-max-rtt" data-initial-val="${escapeHtml(String(curRtt))}" oninput="window.handleStagedControlChange?.(this)" onchange="window.handleStagedControlChange?.(this)" class="cockpit-input" type="number" min="0" max="2000" value="${escapeHtml(String(curRtt))}" style="width: 78px; font-size: 12px; padding: 5px 8px; font-family: var(--font-mono);">
            </div>
            <div class="u-text-xs-dim">Default: ${defLoss}% (0 or 10-90%) &nbsp;|&nbsp; Default: ${defRtt} ms (0 or 100-2000ms)</div>
          </div>
        </div>
        <div class="card-row" style="flex-wrap: wrap; gap: 8px;">
          <div title="Automated time-of-day VPN server rotation schedule (e.g. 08:00=charlotte,22:00=atlanta or off)">
            <span class="card-row-label" style="display:block;">Time-of-Day Flight Schedule</span>
            <div class="u-text-xs-dim">Automatically rotate destination cities by time of day (e.g. <code>08:00=charlotte,22:00=atlanta</code> — ${escapeHtml(fmtT('08:00'))} / ${escapeHtml(fmtT('22:00'))})</div>
            ${formattedTodPreview ? `<div style="font-size: 11px; color: var(--accent-cyan); font-weight: 700; margin-top: 2px;">🕒 Active Schedule: ${escapeHtml(formattedTodPreview)}</div>` : ''}
            ${unavailableTodEntries.length > 0 ? `<div style="display: flex; flex-wrap: wrap; gap: 4px; margin-top: 4px;">${unavailableTodEntries.map(e => renderTargetUnavailableBadge(cfgProv).replace('⚠️ Not available', `⚠️ ${escapeHtml(e.dest)}: Not available`)).join('')}</div>` : ''}
          </div>
          <div style="display: flex; flex-direction: column; align-items: flex-end; gap: 3px; margin-left: auto;">
            <div style="display: flex; gap: 6px; align-items: center; justify-content: flex-end;">
              <input id="set-TOD_ROTATION_SCHEDULE" data-initial-val="${escapeHtml(rawTod)}" oninput="window.handleStagedControlChange?.(this)" class="cockpit-input" type="text" placeholder="e.g. 08:00=clt,22:00=atl or off" value="${escapeHtml(rawTod)}" style="width: 220px; max-width: 100%; font-size: 12px; padding: 5px 8px; font-family: var(--font-mono);">
              ${inPopup ? '' : `<button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.applySetting('TOD_ROTATION_SCHEDULE', (window.getActiveEl ? window.getActiveEl('set-TOD_ROTATION_SCHEDULE') : document.getElementById('set-TOD_ROTATION_SCHEDULE'))?.value || 'off')">Apply</button>`}
            </div>
            <div class="u-text-xs-dim">Format: <code>HH:MM=city[,HH:MM=city]</code> or <code>off</code></div>
          </div>
        </div>
        <div class="card-row">
          <div>
            <span class="card-row-label" style="display:block;">Last Autopilot Event</span>
            <div class="u-text-xs-dim">Most recent Autopilot health check or failover action (click to open log)</div>
          </div>
          <button class="hud-toggle-btn btn-muted btn-sm" onclick="window.openAutopilotLog()" style="font-family: var(--font-mono);" title="Click to open Autopilot Flight Recorder log">${escapeHtml(lastEvent)}</button>
        </div>
      </div>

      <div ${inPopup ? '' : 'id="maint-standby" '}data-card-id="maint-standby" class="card" style="margin-bottom: 0; background: var(--bg-surface-recessed);">
        <div class="card-header" style="flex-wrap: wrap; gap: 8px;">
          <div>
            <div class="card-title" style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap;"><span>⚡</span> ${sb.provider_automated !== false ? 'Warm Standby (Instant Failover)' : 'Standby Failover (.conf Pool)'} ${provBadgeHtml} ${inPopup ? '' : `<span style="display: inline-flex; align-items: center; gap: 6px; white-space: nowrap; flex-shrink: 0;"><button class="card-help-btn" onclick="window.showHelpModal('maint-standby')" title="Learn about Warm Standby Failover">ℹ️ Help</button> ${renderRelatedMenuBtn('maint-standby')}</span>`}</div>
            ${inPopup ? '' : `<div class="u-card-sub">${sb.provider_automated !== false ? 'Pre-resolved backup gateway ready for sub-second failover (auto-follow or pinned target)' : 'Pre-staged backup .conf profile pool for automatic failover if your active profile drops'}</div>`}
          </div>
          <span class="${sb.ready ? 'badge-pass' : 'badge-warn'}">${sb.ready ? 'ARMED' : 'NOT ARMED'}</span>
        </div>
        ${sb.provider_automated !== false ? (() => {
          const sbCands = Array.isArray(sb.candidates) ? sb.candidates : [];
          const sbModeType = sb.mode_type || 'server';
          const curPin = String(sb.pin_target || sb.host || '');
          const candMatched = sb.pinned && sbCands.some(c => c.target === curPin || c.target === sb.host);
          const isCustomPin = Boolean(sb.pinned && curPin && !candMatched);
          const initStandbyVal = !sb.pinned ? '__auto__' : (candMatched ? (sbCands.find(c => c.target === curPin || c.target === sb.host)?.target || curPin) : '__custom__');
          const groupLabel = sbModeType === 'pool' ? '🌐 Top 5 Closest Regional City Pool Domains' : '⚡ Standalone Servers in Active City';
          const autoFollowDesc = sbModeType === 'pool' ? '🔄 Auto-Follow (Recommended — Closest Regional City Pool Domain)' : '🔄 Auto-Follow (Recommended — Best Same-City Standalone Server)';
          return `
            ${(sb.collision_override || state.settings?.standby?.collision_override) ? `
              <div style="margin: 8px 0; padding: 8px 12px; border-radius: 4px; background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.4); font-size: 11.5px; color: var(--status-amber);">
                ⚠️ Pinned Standby (${escapeHtml(sb.collision_pin || sb.pin_target || 'Pinned Gate')}) matches Active Tunnel — temporarily arming alternate gate (${escapeHtml(sb.standby_host || sb.host || 'Auto')}) for failover redundancy.
              </div>
            ` : ''}
            <div class="card-row">
              <div><span class="card-row-label" style="display:block;">Standby Selection Mode</span><div class="u-text-xs-dim">Auto-Follow tracks your active city/region; Pinned locks a specific backup target</div></div>
              <span class="card-row-value">${sb.pinned ? `<span class="badge-warn" style="font-size: 10.5px;">📌 PINNED (${escapeHtml(sb.pin_target || sb.host)})</span>` : `<span class="badge-pass" style="font-size: 10.5px;">🔄 AUTO-FOLLOW (${sbModeType === 'pool' ? 'Regional Pool' : 'Active City'})</span>`}</span>
            </div>
            <div class="card-row">
              <div><span class="card-row-label" style="display:block;">Armed Standby Gate</span><div class="u-text-xs-dim">Backup server hostname pre-staged for instant failover</div></div>
              <span class="card-row-value">${escapeHtml(sb.host || '—')}</span>
            </div>
            <div class="card-row">
              <div><span class="card-row-label" style="display:block;">Endpoint IP &amp; Server Load</span><div class="u-text-xs-dim">Pre-resolved IPv4 address and current load percentage</div></div>
              <span class="card-row-value">${escapeHtml(sb.ip || '—')} • ${escapeHtml(sb.load || '0')}%</span>
            </div>
            <div class="card-row">
              <div><span class="card-row-label" style="display:block;">Last Refreshed</span><div class="u-text-xs-dim">Timestamp of the most recent standby health check</div></div>
              <span class="card-row-value" style="font-size: 11.5px;">${escapeHtml(sb.updated || 'never')}</span>
            </div>
            <div style="margin-top: 12px;">
              <div style="font-size: 11px; color: var(--text-muted); margin-bottom: 5px; font-weight: 600;">Select Warm Standby (${sbModeType === 'pool' ? 'Provider Pool Mode — Pool Domains' : 'Standalone Server Mode'}):</div>
              <select id="maint-standby-select" class="cockpit-input" data-initial-val="${escapeHtml(initStandbyVal)}" onchange="window.onStandbyPickerStageChange ? window.onStandbyPickerStageChange(this, 'maint-standby-custom-row', 'maint-standby-pin-input') : window.onStandbyPickerChange(this.value, 'maint-standby-custom-row', 'maint-standby-pin-input')" style="width: 100%; font-size: 12px; padding: 7px 10px; font-family: var(--font-mono);">
                <option value="__auto__" ${!sb.pinned ? 'selected' : ''}>${autoFollowDesc}</option>
                ${sbCands.length > 0 ? `<optgroup label="${groupLabel}">${sbCands.map(c => `<option value="${escapeHtml(c.target)}" ${(sb.pinned && (c.target === curPin || c.target === sb.host)) ? 'selected' : ''}>${escapeHtml(c.label || c.target)}</option>`).join('')}</optgroup>` : ''}
                <option value="__custom__" ${isCustomPin ? 'selected' : ''}>✏️ Custom Hostname / Dedicated IP / City...</option>
              </select>
            </div>
            <div id="maint-standby-custom-row" style="display: ${isCustomPin ? 'flex' : 'none'}; gap: 6px; margin-top: 8px; align-items: center; flex-wrap: wrap;">
              <input id="maint-standby-pin-input" data-initial-val="${escapeHtml(sb.pin_target || '')}" oninput="window.handleStagedControlChange?.(this)" class="cockpit-input" type="text" placeholder="Pin Dedicated IP, Server, or City" value="${escapeHtml(sb.pin_target || '')}" style="flex: 1 1 170px; font-size: 12px; padding: 6px 10px; font-family: var(--font-mono);">
              <button class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.pinStandbyFromInput('maint-standby-pin-input')">📌 Pin Standby</button>
            </div>
            <div style="display: flex; gap: 10px; flex-wrap: wrap; margin-top: 10px;">
              <button id="btn-standby-swap" class="hud-toggle-btn btn-warning" title="${!sb.ready ? 'No standby gateway is currently armed — click Refresh Standby first' : (sbModeType === 'pool' ? 'Immediately move your live tunnel to the armed standby regional pool gateway' : 'Immediately move your live tunnel to the armed standby server')}">⚡ Swap to Standby Now (Live)</button>
              <button id="btn-standby-refresh" class="hud-toggle-btn btn-save-setting">🔄 Refresh standby</button>
            </div>
          `;
        })() : (() => {
          const poolFiles = Number(sb.pool_files || 0);
          const sbCands = Array.isArray(sb.candidates) ? sb.candidates : [];
          const primaryProfile = sb.standby_profile ? String(sb.standby_profile).replace(/\.conf$/i, '') + '.conf' : '';
          const confTarget = sb.pinned ? (sb.pin_target || primaryProfile || '') : '';
          const initConfVal = (confTarget && sbCands.some(c => c.target === confTarget)) ? confTarget : '__auto__';
          const staticStatusText = poolFiles > 0 ? `ARMED (${poolFiles} .conf profile${poolFiles > 1 ? 's' : ''}${primaryProfile ? ` — Primary: ${primaryProfile}` : ''})` : '⚠️ Not Armed (No standby profiles)';
          return `
            ${(sb.collision_override || state.settings?.standby?.collision_override) ? `
              <div style="margin: 8px 0; padding: 8px 12px; border-radius: 4px; background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.4); font-size: 11.5px; color: var(--status-amber);">
                ⚠️ Pinned Standby (${escapeHtml(sb.collision_pin || sb.pin_target || 'Pinned Gate')}) matches Active Tunnel — temporarily arming alternate gate (${escapeHtml(sb.standby_host || sb.host || 'Auto')}) for failover redundancy.
              </div>
            ` : ''}
            <div class="card-row"><span class="card-row-label">Failover pool</span><span class="card-row-value">${poolFiles} .conf profile(s) armed</span></div>
            ${primaryProfile ? `<div class="card-row"><span class="card-row-label">Primary standby</span><span class="card-row-value">${escapeHtml(primaryProfile)}</span></div>` : ''}
            <div class="card-row"><span class="card-row-label">Mode</span><span class="card-row-value">Static WireGuard® Failover (Continuous Retry on Dual Outage)</span></div>
            <div class="card-row"><span class="card-row-label">Status</span><span class="card-row-value" style="color: ${poolFiles > 0 ? 'var(--status-emerald)' : 'var(--status-coral)'}; font-weight: 700;">${poolFiles > 0 ? `🟢 ${escapeHtml(staticStatusText)}` : escapeHtml(staticStatusText)}</span></div>
            ${sbCands.length > 0 ? `
              <div style="margin-top: 12px;">
                <div style="font-size: 11px; color: var(--text-muted); margin-bottom: 5px; font-weight: 600;">Select Primary Standby (.conf Profile):</div>
                <select id="maint-standby-conf-select" class="cockpit-input" data-initial-val="${escapeHtml(initConfVal)}" onchange="window.onStandbyPickerStageChange ? window.onStandbyPickerStageChange(this) : window.onStandbyPickerChange(this.value)" style="width: 100%; font-size: 12px; padding: 7px 10px; font-family: var(--font-mono);">
                  <option value="__auto__" ${initConfVal === '__auto__' ? 'selected' : ''}>🔄 Auto-Select Distinct .conf (${escapeHtml(primaryProfile || 'Recommended')})</option>
                  <optgroup label="📁 Saved WireGuard® .conf Profiles">
                    ${sbCands.map(c => `<option value="${escapeHtml(c.target)}" ${c.target === initConfVal ? 'selected' : ''}>${escapeHtml(c.label || c.target)}</option>`).join('')}
                  </optgroup>
                </select>
              </div>
            ` : ''}
            <div style="display: flex; gap: 10px; flex-wrap: wrap; margin-top: 14px;">
              <button id="btn-standby-swap" class="hud-toggle-btn btn-warning" title="Immediately move your live tunnel to the armed standby profile">⚡ Swap to Standby Now (Live)</button>
              <button class="hud-toggle-btn btn-save-setting" onclick="${inPopup ? "window.expandCardPopupToFullPage('configs')" : "window.navigate('configs')"}">📁 Manage Standby Profiles</button>
            </div>
          `;
        })()}
      </div>
    </div>
  `;
}
window.renderMaintAutopilotCard = renderMaintAutopilotCard;

export function bindMaintAutopilotCardEvents(root = document) {
  const inPopup = Boolean(root && root.id === 'card-popup-backdrop');
  const runMaint = window.WGOPilotApp?.maintAction || maintAction;
  root.querySelector('#btn-maint-autopilot')?.addEventListener('click', () => {
    if (inPopup && typeof window.toggleHudAutopilot === 'function') {
      window.toggleHudAutopilot();
    } else {
      const enabled = Boolean(state.maintenance?.autopilot?.enabled);
      runMaint('setAutopilot', { enabled: !enabled });
    }
  });
  root.querySelector('#btn-standby-swap')?.addEventListener('click', async () => {
    if (await showCockpitConfirm('Swap to the Warm Standby gate now? Your live connection will immediately move to the armed standby server.', { title: '⚡ Swap to Standby Now (Live)', confirmText: 'Swap Now' })) {
      runMaint('standbySwap');
    }
  });
  root.querySelector('#btn-standby-refresh')?.addEventListener('click', () => runMaint('standbyRefresh'));
}
window.bindMaintAutopilotCardEvents = bindMaintAutopilotCardEvents;

export function renderMaintRepairCard({ inPopup = false } = {}) {
  const steps = Array.isArray(state.repairWizard?.steps) ? state.repairWizard.steps : [];
  const running = Boolean(state.repairWizard?.running);
  const open = inPopup || isCardOpen('maint-repair', true);
  const stepsHtml = steps.length > 0 ? `
    <div style="${inPopup ? '' : 'padding-top: 8px;'}">
      <div class="u-flex-col-gap8">
        ${steps.map(s => {
          const st = String(s.status || 'ok').toLowerCase();
          const isGreen = ['ok', 'pass', 'passed', 'clear', 'healthy'].includes(st);
          return `
            <div class="card-row" style="padding: 8px 12px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm);">
              <div>
                <strong style="color: var(--text-main); font-size: 13px;">${escapeHtml(s.step || 'Audit Step')}</strong>
                ${s.detail ? `<div class="u-text-sm-muted">${escapeHtml(s.detail)}</div>` : ''}
              </div>
              <span class="${isGreen ? 'badge-pass' : 'badge-warn'}">${isGreen ? '🟢' : '🟡'} ${escapeHtml(String(s.status || 'OK').toUpperCase())}</span>
            </div>
          `;
        }).join('')}
      </div>
    </div>
  ` : (inPopup ? `
    <div style="padding: 12px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); font-size: 12.5px; color: var(--text-muted); line-height: 1.5;">
      ${state.repairWizard?.status === 'error' && state.repairWizard?.message
        ? `<span style="color: var(--status-coral); font-weight: 700;">⚠️ ${escapeHtml(state.repairWizard.message)}</span>`
        : 'Audits and repairs kernel modules, UCI network stanzas, firewall zones, PBR routing rules, DNS resolvers, and cron tasks in 5 automated steps.'}
    </div>
  ` : '');

  if (inPopup) {
    return `
      <div data-card-id="maint-repair" class="card" style="margin-bottom: 0; padding: 18px 20px;">
        <div style="display: flex; justify-content: flex-end; align-items: center; margin-bottom: 14px; flex-wrap: wrap; gap: 8px;">
          <button id="btn-run-repair-wizard" type="button" class="hud-toggle-btn btn-primary" onclick="window.runWebRepairWizard()" ${running ? 'disabled' : ''} style="padding: 8px 16px;">
            ${running ? '⏳ Running Repair Audit...' : '🛠️ Run Self-Healing Repair Wizard'}
          </button>
          <button id="btn-restart-network-popup" type="button" class="hud-toggle-btn btn-danger" style="padding: 8px 14px;">
            🔄 Restart Network
          </button>
        </div>
        ${stepsHtml}
      </div>
    `;
  }

  return `
    <div id="maint-repair" data-card-id="maint-repair" class="card" style="margin-bottom: 20px;">
      <div class="card-header">
        <div>
          <div class="card-title"><span>🛠️</span> Self-Healing Repair Wizard <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('maint-repair')" title="Learn about the Self-Healing Repair Wizard">ℹ️ Help</button> ${renderRelatedMenuBtn('maint-repair')}</div>
          <div class="u-card-sub">
            Audits and automatically repairs kernel modules, UCI network stanzas, firewall zones, PBR routing rules, DNS resolvers, and cron tasks (<code>wgopilot --repair</code>)
          </div>
        </div>
        <div class="u-flex-center-wrap">
          <button id="btn-run-repair-wizard" class="hud-toggle-btn btn-primary" onclick="window.runWebRepairWizard()" ${running ? 'disabled' : ''} style="padding: 8px 18px;">
            ${running ? '⏳ Running Repair Audit...' : '🛠️ Run Self-Healing Repair Wizard'}
          </button>
          ${steps.length > 0 ? `
            <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="window.toggleCard('maint-repair')">
              ${open ? '▲ Collapse' : '▼ Expand'}
            </button>
          ` : ''}
        </div>
      </div>
      ${open ? stepsHtml : ''}
    </div>
  `;
}
window.renderMaintRepairCard = renderMaintRepairCard;

export function bindMaintRepairCardEvents(root = document) {
  const runMaint = window.WGOPilotApp?.maintAction || maintAction;
  root.querySelector('#btn-restart-network-popup')?.addEventListener('click', async () => {
    if (await showCockpitConfirm('Restart the router network stack now? Active connections will pause for ~15 seconds.', { title: '🔄 Restart Network & VPN Tunnel', confirmText: 'Restart Now', danger: true })) {
      runMaint('restartNetwork');
    }
  });
}
window.bindMaintRepairCardEvents = bindMaintRepairCardEvents;

export function renderMaintFirewallCard({ inPopup = false } = {}) {
  const fw = state.maintenance?.firewall || {};
  const ksStrict = Boolean(fw.kill_switch ?? state.status?.kill_switch);
  const open = inPopup || isCardOpen('maint-firewall', false);
  const dot = ok => ok ? '🟢' : '🔴';
  return `
    <div ${inPopup ? '' : 'id="maint-firewall" '}data-card-id="maint-firewall" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'};${inPopup ? ' padding: 18px 20px;' : ''}">
      ${inPopup ? `
        <div style="display: flex; justify-content: flex-end; align-items: center; margin-bottom: 12px; flex-wrap: wrap; gap: 8px;">
          <span class="${(fw.vpn_zone && fw.lan_to_vpn && ksStrict) ? 'badge-pass' : 'badge-warn'}">${fw.vpn_zone ? '🟢 ZONE OK' : '🔴 ZONE MISSING'} • ${ksStrict ? '🔒 Kill Switch: STRICT' : '⚠️ Kill Switch: PERMISSIVE'}</span>
        </div>
      ` : `
        <div class="card-header" role="button" tabindex="0" style="flex-wrap: wrap; gap: 8px; cursor: pointer;" onclick="window.toggleCard('maint-firewall')">
          <div>
            <div class="card-title">
              <span>🧱</span> Firewall &amp; Kill-Switch Audit
              <button class="card-help-btn" onclick="event.stopPropagation(); window.showHelpModal('maint-firewall')" title="Learn about Firewall &amp; Kill-Switch Audit">ℹ️ Help</button>
              ${renderRelatedMenuBtn('maint-firewall')}
              <span class="${(fw.vpn_zone && fw.lan_to_vpn && ksStrict) ? 'badge-pass' : 'badge-warn'}" style="font-size: 10px; margin-left: 6px;">
                ${fw.vpn_zone ? '🟢 ZONE OK' : '🔴 ZONE MISSING'} • ${ksStrict ? '🔒 KS STRICT' : '⚠️ KS OFF'}
              </span>
            </div>
            <div class="u-card-sub">Inspect and repair OpenWrt® VPN firewall zone bindings, LAN-to-VPN forwarding, and Cabin Seal kill-switch rules</div>
          </div>
          <button type="button" class="hud-toggle-btn card-collapse-btn" onclick="event.stopPropagation(); window.toggleCard('maint-firewall')">
            ${open ? '▲ Collapse' : '▼ Expand'}
          </button>
        </div>
      `}
      ${!open ? '' : `
        <div class="card-row">
          <div>
            <span class="card-row-label" style="display:block;">VPN Firewall Zone</span>
            ${inPopup ? '' : '<div class="u-text-xs-dim">Isolated router firewall zone binding for the encrypted tunnel interface</div>'}
          </div>
          <span class="card-row-value" style="font-family: var(--font-mono);">${dot(fw.vpn_zone)} ${fw.vpn_zone ? escapeHtml(fw.vpn_zone_name || 'configured') : 'MISSING'}</span>
        </div>
        <div class="card-row">
          <div>
            <span class="card-row-label" style="display:block;">LAN → VPN Forwarding</span>
            ${inPopup ? '' : '<div class="u-text-xs-dim">Permits local home/office LAN devices to route traffic through the VPN zone</div>'}
          </div>
          <span class="card-row-value" style="font-family: var(--font-mono);">${dot(fw.lan_to_vpn)} ${fw.lan_to_vpn ? 'active' : 'MISSING'}</span>
        </div>
        <div class="card-row">
          <div>
            <span class="card-row-label" style="display:block;">Cabin Seal (Kill Switch)</span>
            ${inPopup ? '' : '<div class="u-text-xs-dim">Blocks unencrypted LAN-to-WAN forwarding whenever the VPN tunnel drops</div>'}
          </div>
          <button id="btn-fw-ks" type="button" class="hud-toggle-btn btn-sm ${ksStrict ? 'btn-state-recommended' : 'btn-state-custom'}" onclick="window.toggleKillSwitch()" style="color: ${ksStrict ? 'var(--status-emerald)' : 'var(--status-coral)'}; font-weight: 700;">${ksStrict ? '🟢 STRICT (Leaks Blocked)' : '🔴 OFF (Permissive)'}</button>
        </div>
        ${fw.stale_server_rules ? `<div class="card-row"><span class="card-row-label">Stale server rules</span><span class="card-row-value" style="color: var(--status-amber);">${escapeHtml(String(fw.stale_server_rules))}</span></div>` : ''}
        <div style="display: flex; gap: 10px; flex-wrap: wrap; margin-top: 14px;">
          <button id="btn-fw-patch" type="button" class="hud-toggle-btn" style="font-weight: 700;">🛠️ Patch missing rules</button>
          <button id="btn-fw-rebuild" type="button" class="hud-toggle-btn btn-danger">🧹 Rebuild strict zone</button>
        </div>
      `}
    </div>
  `;
}
window.renderMaintFirewallCard = renderMaintFirewallCard;

export function bindMaintFirewallCardEvents(root = document) {
  const runMaint = window.WGOPilotApp?.maintAction || maintAction;
  root.querySelector('#btn-fw-patch')?.addEventListener('click', () => runMaint('firewallRepair', { rebuild: false }));
  root.querySelector('#btn-fw-rebuild')?.addEventListener('click', async () => {
    if (await showCockpitConfirm('Rebuild the strict VPN firewall zone and re-enable the Cabin Seal kill switch?', { title: '🧹 Rebuild Strict Firewall Zone', confirmText: 'Rebuild Zone', danger: true })) {
      runMaint('firewallRepair', { rebuild: true });
    }
  });
}
window.bindMaintFirewallCardEvents = bindMaintFirewallCardEvents;

export function renderMaintCronCard({ inPopup = false } = {}) {
  const m = state.maintenance || {};
  const ap = m.autopilot || {}, cr = m.cron || { jobs: [] };
  const jobs = cr.jobs || [];
  const open = inPopup || isCardOpen('maint-cron', false);
  const apJob = jobs.find(j => j.command && j.command.includes('autopilot'));
  const bcJob = jobs.find(j => j.command && j.command.includes('build_cache'));
  const saJob = jobs.find(j => j.command && j.command.includes('sync_airports'));
  const utJob = jobs.find(j => j.command && j.command.includes('usage_tracker'));
  const curApSched = apJob ? apJob.schedule.trim() : (ap.enabled && ap.schedule ? ap.schedule.trim() : 'off');
  const curBcSched = bcJob ? bcJob.schedule.trim() : 'off';
  const curSaSched = saJob ? saJob.schedule.trim() : 'off';
  const curUtSched = utJob ? utJob.schedule.trim() : 'off';
  const fsMode = cr.flight_schedule_mode || state.settings?.flight_schedule_mode || state.settings?.FLIGHT_SCHEDULE_MODE || state.status?.flight_schedule_mode || 'off';
  const rawStart = parseInt(String(cr.flight_schedule_start ?? state.settings?.flight_schedule_start ?? state.settings?.FLIGHT_SCHEDULE_START ?? 22), 10);
  const rawEnd = parseInt(String(cr.flight_schedule_end ?? state.settings?.flight_schedule_end ?? state.settings?.FLIGHT_SCHEDULE_END ?? 6), 10);
  const startHour = Number.isFinite(rawStart) ? rawStart : 22;
  const endHour = Number.isFinite(rawEnd) ? rawEnd : 6;
  const fmtHr = (h) => window.formatCockpitHourOption ? window.formatCockpitHourOption(h) : (window.formatCockpitTime ? window.formatCockpitTime(`${String(h).padStart(2, '0')}:00`) : `${String(h).padStart(2, '0')}:00`);
  const fsModeId = inPopup ? 'maint-fs-mode-pop' : 'maint-flight-sched-mode';
  const fsStartId = inPopup ? 'maint-fs-start-pop' : 'maint-flight-sched-start';
  const fsEndId = inPopup ? 'maint-fs-end-pop' : 'maint-flight-sched-end';

  return `
    <div ${inPopup ? '' : 'id="maint-cron" '}data-card-id="maint-cron" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'};${inPopup ? ' padding: 18px 20px;' : ''}">
      ${inPopup ? `
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px; flex-wrap: wrap; gap: 8px;">
          <strong style="font-size: 14px; color: var(--text-main);">⏰ Scheduled Maintenance (Cron) &amp; Cache Builder</strong>
          <div class="u-flex-wrap-gap8">
            <button class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.rebuildServerCache()" title="Immediately download fresh VPN server list &amp; load percentages right now">🔄 Rebuild Cache Now</button>
            <button class="hud-toggle-btn btn-sm" onclick="window.syncAirportDb()" style="font-weight: 700;" title="Immediately update the global IATA airport city database right now">✈️ Sync Airport DB Now</button>
          </div>
        </div>
      ` : renderCardHeader({
        id: 'maint-cron',
        icon: '⏰',
        title: 'Scheduled Maintenance (Cron)',
        subtitle: 'Manage background schedules for Autopilot, Server Cache, Airport DB Sync, RAM Bandwidth Accounting, and Daily Flight Windows',
        helpTopic: 'maint-cron',
        helpTitle: 'Learn about Scheduled Maintenance (Cron)',
        relatedKey: 'maint-cron',
        badgesHtml: `<span class="${jobs.length > 0 ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px; margin-left: 6px;">${jobs.length} ACTIVE JOB${jobs.length === 1 ? '' : 'S'}</span>`,
        open,
        inPopup: false,
        pinCollapseTopRight: true,
        onToggle: "window.toggleCard('maint-cron')",
        extraRightHtml: `
          <button id="btn-rebuild-cache" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.rebuildServerCache()" title="Immediately download fresh VPN server list &amp; load percentages right now">🔄 Rebuild Cache Now</button>
          <button id="btn-sync-airport-db" class="hud-toggle-btn btn-sm" onclick="window.syncAirportDb()" style="font-weight: 700;" title="Immediately update the global IATA airport city database right now">✈️ Sync Airport DB Now</button>
        `
      })}
      ${!open ? '' : `
        <div class="card-row">
          <div><strong style="font-size: 12.5px;">Autopilot Monitor</strong><div class="u-text-xs-dim">Automated tunnel health &amp; failover check interval</div></div>
          <div class="u-flex-center-wrap">
            <span class="${curApSched === 'off' ? 'badge-neutral' : 'badge-pass'}" style="font-size: 11px;" title="${escapeHtml(curApSched === 'off' ? 'Disabled' : `Cron schedule: ${curApSched}`)}">${escapeHtml(formatCronHumanLabel(curApSched))}</span>
            <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="${inPopup ? "window.openCardPopup('maint-autopilot', '#maint-autopilot-sched')" : 'window.focusMaintenanceAutopilotSched()'}">✈️ Configure in Autopilot</button>
          </div>
        </div>
        <div class="card-row">
          <div><div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;"><strong style="font-size: 12.5px;">Server Cache Builder</strong>${window.renderProviderContextBadge?.(state.settings?.provider || state.status?.provider, { compact: true, actionVerb: 'Configured' }) || ''}</div><div class="u-text-xs-dim">Background server list &amp; load refresh schedule</div></div>
          <select id="select-cron-buildcache" data-initial-val="${escapeHtml(curBcSched)}" class="cockpit-select" onchange="window.handleStagedControlChange?.(this)">
            <option value="0 3 * * *" ${curBcSched === '0 3 * * *' ? 'selected' : ''}>Daily at 03:00 AM</option>
            <option value="0 */12 * * *" ${curBcSched === '0 */12 * * *' ? 'selected' : ''}>Every 12 hours</option>
            <option value="off" ${curBcSched === 'off' ? 'selected' : ''}>Disabled (Off)</option>
            ${!['0 3 * * *', '0 */12 * * *', 'off'].includes(String(curBcSched)) ? `<option value="${escapeHtml(curBcSched)}" selected>${escapeHtml(formatCronHumanLabel(curBcSched))}</option>` : ''}
          </select>
        </div>
        <div class="card-row">
          <div><strong style="font-size: 12.5px;">Airport City Database Sync</strong><div class="u-text-xs-dim">Background IATA city code &amp; airport mapping refresh schedule</div></div>
          <select id="select-cron-syncairports" data-initial-val="${escapeHtml(curSaSched)}" class="cockpit-select" onchange="window.handleStagedControlChange?.(this)">
            <option value="0 4 1 * *" ${curSaSched === '0 4 1 * *' ? 'selected' : ''}>Monthly on the 1st at 04:00 AM</option>
            <option value="0 4 * * 0" ${curSaSched === '0 4 * * 0' ? 'selected' : ''}>Weekly on Sunday at 04:00 AM</option>
            <option value="off" ${curSaSched === 'off' ? 'selected' : ''}>Disabled (Off)</option>
            ${!['0 4 1 * *', '0 4 * * 0', 'off'].includes(String(curSaSched)) ? `<option value="${escapeHtml(curSaSched)}" selected>${escapeHtml(formatCronHumanLabel(curSaSched))}</option>` : ''}
          </select>
        </div>
        <div class="card-row">
          <div><strong style="font-size: 12.5px;">RAM Bandwidth &amp; Ping Accounting</strong><div class="u-text-xs-dim">Samples VPN download/upload bytes &amp; ping latency into /tmp RAM (zero flash wear)</div></div>
          <select id="select-cron-usagetracker" data-initial-val="${escapeHtml(curUtSched)}" class="cockpit-select" onchange="window.handleStagedControlChange?.(this)">
            <option value="*/5 * * * *" ${curUtSched === '*/5 * * * *' ? 'selected' : ''}>Every 5 minutes</option>
            <option value="*/15 * * * *" ${curUtSched === '*/15 * * * *' ? 'selected' : ''}>Every 15 minutes</option>
            <option value="* * * * *" ${curUtSched === '* * * * *' ? 'selected' : ''}>Every 1 minute</option>
            <option value="off" ${curUtSched === 'off' ? 'selected' : ''}>Disabled (Off)</option>
            ${!['*/5 * * * *', '*/15 * * * *', '* * * * *', 'off'].includes(String(curUtSched)) ? `<option value="${escapeHtml(curUtSched)}" selected>${escapeHtml(formatCronHumanLabel(curUtSched))}</option>` : ''}
          </select>
        </div>
        <div class="card-row" style="flex-wrap: wrap; gap: 10px;">
          <div>
            <strong style="font-size: 12.5px;">⏰ Daily VPN Flight Schedule Window</strong>
            <div class="u-text-xs-dim">Automatically pause or connect the VPN tunnel during a daily time window</div>
          </div>
          <div class="u-flex-wrap-gap6">
            <select id="${fsModeId}" data-initial-val="${escapeHtml(fsMode)}" class="cockpit-select" style="width: auto; font-size: 12px;" onchange="window.handleStagedControlChange?.(this)">
              <option value="off" ${fsMode === 'off' ? 'selected' : ''}>⚪ Always Manual / 24x7 (Off)</option>
              <option value="pause_window" ${fsMode === 'pause_window' ? 'selected' : ''}>⏸️ Pause VPN During Window (Auto-Resume After)</option>
              <option value="connect_window" ${fsMode === 'connect_window' ? 'selected' : ''}>🛫 Connect VPN Only During Window</option>
            </select>
            <select id="${fsStartId}" data-initial-val="${escapeHtml(String(startHour))}" class="cockpit-select" style="width: auto; font-family: var(--font-mono); font-size: 12px; padding: 6px 8px;" title="Start hour (0-23)" onchange="window.handleStagedControlChange?.(this)">
              ${Array.from({ length: 24 }, (_, h) => `<option value="${h}" ${startHour === h ? 'selected' : ''}>${escapeHtml(String(fmtHr(h)))}</option>`).join('')}
            </select>
            <span class="u-text-115-dim">to</span>
            <select id="${fsEndId}" data-initial-val="${escapeHtml(String(endHour))}" class="cockpit-select" style="width: auto; font-family: var(--font-mono); font-size: 12px; padding: 6px 8px;" title="End hour (0-23)" onchange="window.handleStagedControlChange?.(this)">
              ${Array.from({ length: 24 }, (_, h) => `<option value="${h}" ${endHour === h ? 'selected' : ''}>${escapeHtml(String(fmtHr(h)))}</option>`).join('')}
            </select>
          </div>
        </div>
        ${!(cr.duress_enabled || state.status?.duress_enabled || state.settings?.duress_enabled) ? '' : (() => {
          const capJob = jobs.find(j => j.command && j.command.includes('periodic-capsule-sync'));
          const curCapSched = capJob ? capJob.schedule.trim() : 'off';
          return `
            <div class="card-row">
              <div><strong style="font-size: 12.5px;">🧳 Periodic Encrypted Capsule Auto-Sync (Secondary Login Armed)</strong><div class="u-text-xs-dim">Automatically refreshes &amp; dispatches encrypted <code>sys-gateway-diag.bin</code> while Secondary Privacy Login is armed</div></div>
              <select id="select-cron-capsulesync" data-initial-val="${escapeHtml(curCapSched)}" class="cockpit-select" onchange="window.handleStagedControlChange?.(this)">
                <option value="0 */6 * * *" ${curCapSched === '0 */6 * * *' ? 'selected' : ''}>Every 6 hours</option>
                <option value="0 */12 * * *" ${curCapSched === '0 */12 * * *' ? 'selected' : ''}>Every 12 hours</option>
                <option value="30 3 * * *" ${curCapSched === '30 3 * * *' ? 'selected' : ''}>Daily at 03:30 AM</option>
                <option value="30 3 * * 0" ${curCapSched === '30 3 * * 0' ? 'selected' : ''}>Weekly on Sunday at 03:30 AM</option>
                <option value="off" ${curCapSched === 'off' ? 'selected' : ''}>Manual / On-Arm Only (Off)</option>
                ${!['0 */6 * * *', '0 */12 * * *', '30 3 * * *', '30 3 * * 0', 'off'].includes(String(curCapSched)) ? `<option value="${escapeHtml(curCapSched)}" selected>${escapeHtml(formatCronHumanLabel(curCapSched))}</option>` : ''}
              </select>
            </div>
          `;
        })()}
        ${inPopup ? '' : `
          <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin: 10px 0 6px 0;">Active Crontab Entries (${jobs.length})</div>
          ${jobs.length === 0 ? '<div style="color: var(--text-dim); font-size: 12px;">No WGOPilot jobs are scheduled.</div>' : jobs.map(j => {
            const s = String(j.schedule || '').trim();
            const cmd = String(j.command || '');
            const humanSched = formatCronHumanLabel(s);
            const humanTask = cmd.includes('autopilot') ? 'Autopilot Monitor'
              : cmd.includes('build_cache') ? 'Server Cache Builder'
              : cmd.includes('sync_airports') ? 'Airport City Database Sync'
              : cmd.includes('usage_tracker') ? 'RAM Bandwidth & Ping Accounting'
              : cmd.includes('periodic-capsule-sync') ? 'Periodic Encrypted Capsule Auto-Sync'
              : 'Maintenance Task';
            return `
              <div class="card-row" style="align-items: center; gap: 8px;">
                <div>
                  <div class="u-text-sm-bold">${escapeHtml(humanTask)} — <span class="u-text-cyan">${escapeHtml(humanSched)}</span></div>
                  <div style="font-size: 10.5px; color: var(--text-dim); font-family: var(--font-mono); margin-top: 2px;">${escapeHtml(cmd)}</div>
                </div>
                <span class="badge-neutral" style="font-family: var(--font-mono); font-size: 11px; white-space: nowrap;">${escapeHtml(s)}</span>
              </div>
            `;
          }).join('')}
        `}
      `}
    </div>
  `;
}
window.renderMaintCronCard = renderMaintCronCard;

export function bindMaintCronCardEvents(_root = document) {}
window.bindMaintCronCardEvents = bindMaintCronCardEvents;

window.renderPrimaryRouteContent = renderPrimaryRouteContent;
