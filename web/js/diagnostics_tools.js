import { COCKPIT_DEFAULTS, state, isCardOpen, setCardOpen, escapeHtml, escapeJsAttr, formatBytes, renderCardHeader } from './state.js';
import { recordPopupUndo, getProviderMeta } from './catalogs.js';
import { callRpc, showToast, showCockpitConfirm, flashCopyButtonFeedback, showFlightProgressModal, hideFlightProgressModal, isAwayModeActive, confirmAwayModeChange, formatUserError, downloadBlobFile } from './ui_dialogs.js';
import { getActiveEl, markInputInvalid, validateFieldValue } from './validation.js';

const navigateToCard = (...args) => window.navigateToCard(...args);
const navigate = (...args) => window.navigate(...args);
const refreshTelemetry = (...args) => window.refreshTelemetry(...args);
const toggleTunnel = (...args) => window.toggleTunnel(...args);
const setGateSelectMode = (...args) => window.setGateSelectMode(...args);
const renderDebugBanner = (...args) => window.renderDebugBanner(...args);
const applySetting = (...args) => window.applySetting(...args);
const renderContentArea = (...args) => window.renderContentArea(...args);

// ==============================================================================
// WGOPilot™ — Diagnostic Suites, Self-Analyzer, Flight Recorder & Report Cleanup (diagnostics_tools.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

function renderInlineToolErrorBanner(errorMsg, retryOnClick = '', dismissOnClick = '', retryLabel = '🔄 Retry') {
  if (!errorMsg) return '';
  return `
    <div role="alert" style="margin-bottom: 14px; padding: 11px 14px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral); color: var(--text-main); display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap;">
      <div style="font-size: 12.5px; color: var(--status-coral); font-weight: 700; flex: 1; min-width: 200px;">
        ❌ ${escapeHtml(errorMsg)}
      </div>
      <div class="u-flex-center-wrap" style="gap: 6px;">
        ${retryOnClick ? `<button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="${retryOnClick}">${retryLabel}</button>` : ''}
        ${dismissOnClick ? `<button type="button" class="hud-toggle-btn btn-xs" onclick="${dismissOnClick}" title="Dismiss error">✕</button>` : ''}
      </div>
    </div>
  `;
}

// ---------------------------------------------------------------------------
// VPN Workload Optimizer & Flight Profile Advisor (Zero Continuous Overhead)
// Shared across both Settings & Tuning and Diagnostics & Recorder tabs
// ---------------------------------------------------------------------------
export async function selectWorkloadProfile(profile) {
  if (!profile) return;
  const normProf = (p) => String(p || '').toLowerCase() === 'standard' ? 'wholehome' : String(p || '').toLowerCase();
  state.workloadOptimizer.loading = true;
  state.workloadOptimizer.error = '';
  renderContentArea();
  showFlightProgressModal('Inspecting Workload Profile...', `Auditing router kernel & tunnel settings for ${profile} — please wait...`, 80);
  try {
    const res = await callRpc('getWorkloadAudit', { profile });
    if (res && res.status === 'ok') {
      const hadData = Boolean(state.workloadOptimizer.data);
      state.workloadOptimizer.selectedProfile = normProf(res.profile || profile);
      state.workloadOptimizer.data = res;
      state.workloadOptimizer.error = '';
      if (hadData) showToast('✓ Workload metrics and tuning recommendations refreshed.', 'info');
    } else if (res?.status !== 'busy') {
      const errMsg = res?.message || 'Could not inspect workload profile.';
      state.workloadOptimizer.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Could not inspect workload profile');
    state.workloadOptimizer.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.workloadOptimizer.loading = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.selectWorkloadProfile = selectWorkloadProfile;

export async function applyWorkloadOptimization(profile) {
  const targetProf = profile || state.workloadOptimizer.selectedProfile || 'streaming';
  if (state.workloadOptimizer.applying) return;
  state.workloadOptimizer.applying = true;
  state.workloadOptimizer.error = '';
  renderContentArea();
  showFlightProgressModal('Applying Workload Optimization...', `Tuning kernel buffers & tunnel parameters for ${targetProf} — please wait...`, 0);
  try {
    const res = await callRpc('applyWorkloadProfile', { profile: targetProf });
    if (res && res.status === 'ok') {
      const normP = String(res.profile || targetProf || '').toLowerCase();
      state.workloadOptimizer.data = res;
      state.workloadOptimizer.selectedProfile = normP === 'standard' ? 'wholehome' : normP;
      state.workloadOptimizer.error = '';
      showToast(`🎉 Router optimized for ${res.title || targetProf}!`, 'success');
      const sRes = await callRpc('getSettings').catch(() => null);
      if (sRes) state.settings = sRes;
      await refreshTelemetry({ force: true });
    } else if (res?.status !== 'busy') {
      const errMsg = res?.message || 'Failed to apply workload profile.';
      state.workloadOptimizer.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Failed to apply workload profile');
    state.workloadOptimizer.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.workloadOptimizer.applying = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.applyWorkloadOptimization = applyWorkloadOptimization;

export async function resetWorkloadOptimization() {
  if (state.workloadOptimizer.applying) return;
  if (!(await showCockpitConfirm('Restore stock kernel socket buffer and conntrack defaults?', { title: '↩️ Reset Workload Optimization', confirmText: 'Reset to Defaults', danger: true }))) return;
  state.workloadOptimizer.applying = true;
  renderContentArea();
  showFlightProgressModal('Restoring Default Tuning...', 'Resetting OpenWrt® kernel buffer defaults — please wait...', 0);
  try {
    const res = await callRpc('resetWorkloadProfile');
    if (res && res.status === 'ok') {
      state.workloadOptimizer.data = res;
      if (res.profile) {
        const normP = String(res.profile).toLowerCase();
        state.workloadOptimizer.selectedProfile = normP === 'standard' ? 'wholehome' : normP;
      }
      showToast('↩️ Stock OpenWrt® kernel buffer defaults restored.', 'info');
      const sRes = await callRpc('getSettings').catch(() => null);
      if (sRes) state.settings = sRes;
      await refreshTelemetry({ force: true });
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not restore defaults.', 'error');
    }
  } catch (e) {
    showToast('Reset failed: ' + e.message, 'error');
  } finally {
    state.workloadOptimizer.applying = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.resetWorkloadOptimization = resetWorkloadOptimization;

export async function saveReportCleanupDaysUI(val) {
  if (!val) return;
  const ok = await applySetting('REPORT_CLEANUP_DAYS', val);
  if (ok) {
    if (state.settings) state.settings.report_cleanup_days = val;
    if (state.debugRecorder?.data) state.debugRecorder.data.report_cleanup_days = val;
    renderContentArea();
  }
}
window.saveReportCleanupDaysUI = saveReportCleanupDaysUI;

export async function cleanupReportsNowUI(btnEl = null) {
  if (state.debugRecorder.cleaning) return;
  if (!(await showCockpitConfirm('Delete all temporary diagnostic reports, trace logs, and Auto-Doctor temp files from /tmp RAM now?', { title: '🧹 Clean Up Reports & Temp Files', confirmText: 'Clean Up Now', danger: true }))) return;
  state.debugRecorder.cleaning = true;
  renderContentArea();
  showFlightProgressModal('Cleaning Up Diagnostic Temp Files...', 'Removing stale reports & trace logs from /tmp RAM — please wait...', 0);
  try {
    const res = await callRpc('cleanupReports').catch(() => callRpc('pruneLogs', { retention: 'reports' }));
    if (res && res.status === 'ok') {
      showToast('🧹 ' + (res.message || 'Cleaned up diagnostic reports & temporary files in /tmp RAM!'), 'success');
      if (state.settings) {
        state.settings.report_temp_files_count = 0;
        state.settings.report_temp_files_kb = 0;
      }
      if (state.debugRecorder) {
        state.debugRecorder.analyzer = null;
        const dbg = await callRpc('getDebugStatus').catch(() => null);
        if (dbg && dbg.status === 'ok') state.debugRecorder.data = dbg;
      }
      if (btnEl) flashCopyButtonFeedback(btnEl, '✓ Cleaned!');
    } else {
      showToast(res?.message || 'Could not clean up report & temp files.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Cleanup error'), 'error');
  } finally {
    state.debugRecorder.cleaning = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.cleanupReportsNowUI = cleanupReportsNowUI;

export function renderReportCleanupCard(cardId = 'settings-report-cleanup', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const S = (state.settings && state.settings.status === 'ok') ? state.settings : {};
  const D = state.debugRecorder?.data || {};
  const curSched = String(S.report_cleanup_days || D.report_cleanup_days || '7d').toLowerCase();
  const filesCnt = Number(D.report_temp_files_count ?? S.report_temp_files_count ?? 0);
  const filesKb = Number(D.report_temp_files_kb ?? S.report_temp_files_kb ?? 0);
  const ramTotal = Number(state.status?.ram_total_mb || 0);
  const ramPct = Number(state.status?.ram_used_pct ?? state.status?.ram_pct ?? 0);
  const ramFree = state.status?.ram_free_mb !== undefined && state.status?.ram_free_mb !== null
    ? Number(state.status.ram_free_mb)
    : (ramTotal > 0 ? Math.max(0, Math.round(ramTotal * (100 - ramPct) / 100)) : 0);
  const freeKb = Number(D.free_ram_kb || S.free_ram_kb || (ramFree > 0 ? ramFree * 1024 : 0));
  const freeMb = (freeKb / 1024).toFixed(1);
  const open = isPopup || isCardOpen(cardId, false);
  const cleaning = !!state.debugRecorder?.cleaning;
  const dbgReportPath = COCKPIT_DEFAULTS.PATHS?.DEBUG_REPORT || '/tmp/wgopilot_support_report.txt';
  const dbgTracePath = COCKPIT_DEFAULTS.PATHS?.DEBUG_TRACE || '/tmp/wgopilot_debug.trace';

  const schedOpts = [
    { v: '1d',     l: '🕒 1 Day (24 Hours)' },
    { v: '3d',     l: '📅 3 Days' },
    { v: '7d',     l: '🗓️ 7 Days (1 Week — Recommended Default)' },
    { v: '14d',    l: '🗓️ 14 Days (2 Weeks)' },
    { v: '30d',    l: '📆 1 Month (30 Days)' },
    { v: '60d',    l: '📆 2 Months (60 Days)' },
    { v: '90d',    l: '📆 3 Months (90 Days)' },
    { v: 'manual', l: '🔒 Manual Only / On Router Reboot' }
  ];
  const curLabel = (schedOpts.find(o => o.v === curSched) || schedOpts[2]).l;

  return `
    <div ${isPopup ? '' : `id="${escapeHtml(cardId)}" `}data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '20px'}; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
      ${renderCardHeader({
        id: cardId,
        icon: '🧹',
        title: 'Diagnostic Reports &amp; Temp File Cleanup',
        subtitle: 'Configure how long Support Flight Recorder reports, Self-Analyzer snapshots, and <code>/tmp</code> RAM files are kept before automatic cleanup',
        helpTopic: 'settings-report-cleanup',
        open,
        inPopup: isPopup,
        hideInPopup: true,
        pinCollapseTopRight: true,
        extraRightHtml: `
          <span class="badge-pass" style="font-size: 10px;">AUTO: ${escapeHtml(curSched.toUpperCase())}</span>
          <span class="badge-neutral" style="font-size: 10px;">${filesCnt} FILE${filesCnt === 1 ? '' : 'S'} (${filesKb} KB)</span>
        `
      })}
      ${!open ? '' : `
        <div style="padding: 18px 20px;">
          <!-- Advisory Notice on Regular Cleanup vs. Busy Admin Flexibility -->
          <div style="padding: 13px 16px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.09); border: 1.5px solid rgba(245, 158, 11, 0.42); margin-bottom: 16px;">
            <div style="font-weight: 800; font-size: 13px; color: var(--status-amber); margin-bottom: 4px;">
              🧹 Router RAM Hygiene Notice — Regular Cleanup Recommended
            </div>
            <div style="font-size: 12px; color: var(--text-main); line-height: 1.55;">
              When you run the <strong>12-Point Self-Analyzer</strong>, request a <strong>Support Unlock Code</strong>, or record a <strong>Debug Trace</strong>, WGOPilot generates diagnostic reports (<code>${escapeHtml(dbgReportPath)}</code>), trace logs (<code>${escapeHtml(dbgTracePath)}</code>), and temporary audit files in router RAM (<code>/tmp</code>).<br>
              • <strong>Why Regular Cleanup Matters:</strong> On routers that run for weeks or months without rebooting, these files accumulate in RAM and should be cleaned up regularly once your troubleshooting is complete.<br>
              • <strong>Flexible Retention for Busy Admins:</strong> If you are waiting to get back to a Support Unlock Code email or a busy schedule keeps you away for several days, choose a longer retention window below (days or months) so your report and Self-Analyzer unlock state remain waiting for you when you return.
            </div>
          </div>

          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 16px;">
            <div class="card u-subpanel-recessed" >
              <div class="u-label-caps-xs">Current Report &amp; Temp Files in /tmp</div>
              <div style="font-size: 15px; font-weight: 800; color: ${filesCnt > 0 ? 'var(--accent-cyan)' : 'var(--status-emerald)'}; font-family: var(--font-mono); margin-top: 4px;">
                ${filesCnt > 0 ? `📄 ${filesCnt} File${filesCnt === 1 ? '' : 's'} (${filesKb} KB Used)` : '✨ 0 Files (Clean)'}
              </div>
              <div class="u-text-xs-muted">
                Includes support reports, trace logs, Auto-Doctor logs &amp; temp caches
              </div>
            </div>
            <div class="card u-subpanel-recessed" >
              <div class="u-label-caps-xs">Active Auto-Cleanup Policy</div>
              <div style="font-size: 13.5px; font-weight: 800; color: var(--status-emerald); margin-top: 4px;">
                ${escapeHtml(curLabel)}
              </div>
              <div class="u-text-xs-muted">
                Checked automatically by Autopilot (never interrupts an active Debug Trace)
              </div>
            </div>
            <div class="card u-subpanel-recessed" >
              <div class="u-label-caps-xs">Available /tmp Router RAM</div>
              <div style="font-size: 15px; font-weight: 800; color: var(--status-emerald); font-family: var(--font-mono); margin-top: 4px;">
                🟢 ${freeMb} MB Free (${freeKb} KB)
              </div>
              <div class="u-text-xs-muted">
                Zero flash wear — all diagnostic files live strictly in volatile RAM
              </div>
            </div>
          </div>

          <div class="card-row setting-row" style="padding: 14px 16px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); margin-bottom: 12px;">
            <div style="flex: 1 1 280px;">
              <strong>Automatic Stale Report &amp; Temp File Cleanup Schedule (<code>REPORT_CLEANUP_DAYS</code>)</strong>
              <div class="u-card-sub">
                Select how many days or months WGOPilot should retain generated Support Reports, Self-Analyzer snapshots, and temporary trace logs before automatically cleaning them up
              </div>
            </div>
            <div class="setting-control">
              <select id="set-REPORT_CLEANUP_DAYS" aria-label="Automatic Stale Report Cleanup Schedule" class="cockpit-select setting-sel" data-key="REPORT_CLEANUP_DAYS" data-initial-val="${escapeHtml(curSched)}" onchange="window.handleStagedControlChange?.(this)" style="min-width: min(240px, 100%); max-width: 100%;">
                ${schedOpts.map(o => `<option value="${o.v}" ${curSched === o.v ? 'selected' : ''}>${o.l}</option>`).join('')}
              </select>
            </div>
          </div>

          <div class="card-row setting-row" style="padding: 14px 16px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px solid var(--border-subtle);">
            <div style="flex: 1 1 280px;">
              <strong>On-Demand Report &amp; Temporary File Cleanup</strong>
              <div class="u-card-sub">
                Immediately remove <code>${escapeHtml(dbgReportPath)}</code>, closed trace logs (<code>${escapeHtml(dbgTracePath)}</code>), Auto-Doctor logs, and temporary cache files to free router RAM
              </div>
            </div>
            <div class="setting-control">
              <button type="button" id="btn-cleanup-reports-now" class="hud-toggle-btn btn-primary" onclick="window.cleanupReportsNowUI(this)" ${cleaning ? 'disabled' : ''} style="padding: 9px 18px;">
                ${cleaning ? '⏳ Cleaning Up Files...' : `🧹 Clean Up Reports & Temp Files Now (${filesCnt} File${filesCnt === 1 ? '' : 's'})`}
              </button>
            </div>
          </div>
        </div>
      `}
    </div>
  `;
}
window.renderReportCleanupCard = renderReportCleanupCard;

export function renderWorkloadOptimizerCard(cardId = 'settings-workload', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const wo = state.workloadOptimizer || {};
  const d = wo.data;
  const rawProf = wo.selectedProfile || d?.profile || 'streaming';
  const curProf = rawProf === 'standard' ? 'wholehome' : rawProf;
  const open = isPopup || isCardOpen(cardId);

  const profiles = [
    { id: 'streaming', icon: '📺', name: '4K UHD Media & IPTV',   sub: '4K Remux • High-Bitrate Streams • IPTV' },
    { id: 'gaming',    icon: '🎮', name: 'Gaming & Video Calls',  sub: 'Low Jitter • Consoles • VoIP' },
    { id: 'p2p',       icon: '🧲', name: 'P2P & Torrenting',      sub: 'High Conntrack • Seeding • Leak Lock' },
    { id: 'privacy',   icon: '🛡️', name: 'Maximum Privacy',       sub: 'Strict Kill Switch • IPv6 & DNS Shield' },
    { id: 'wholehome', icon: '🏠', name: 'Whole-Home & Work',     sub: 'Pool Failover • Banking & AI Bypasses' }
  ];

  const normActiveProfile = d?.active_profile
    ? (String(d.active_profile).toLowerCase() === 'standard' ? 'wholehome' : String(d.active_profile).toLowerCase())
    : '';
  const activeProfileLabel = (profiles.find(p => p.id === normActiveProfile)?.name) || d?.active_profile || '';
  const hw = d?.hardware || {};
  const score = d?.score || { optimal: 0, total: 0, state: 'OPTIMAL' };
  const checks = Array.isArray(d?.checks) ? d.checks : [];
  const allOptimal = score.total > 0 && score.optimal >= score.total;
  const tuneCount = Math.max(0, score.total - score.optimal);

  return `
    <div id="${escapeHtml(cardId)}" data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '20px'}; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'rgba(0, 180, 216, 0.28)'};">
      ${renderCardHeader({
        id: cardId,
        icon: '🎯',
        title: 'VPN Workload Optimizer &amp; Flight Profile Advisor',
        subtitle: 'Zero-overhead on-demand kernel &amp; UCI advisor — tune socket buffers, NAT tables, CPU packet steering, and tunnel parameters for your use case',
        helpTopic: 'workload-optimizer',
        relatedKey: 'settings-workload',
        badgesHtml: normActiveProfile ? `<span class="badge-pass" style="font-size: 10.5px; margin-left: 6px;">🟢 ACTIVE: ${escapeHtml(activeProfileLabel)}${score.total > 0 ? ` (${score.optimal}/${score.total} OPTIMAL)` : ''}</span>` : '',
        open,
        inPopup: isPopup,
        hideInPopup: true
      })}

      ${!open ? '' : `<div style="padding: 20px;">
        ${renderInlineToolErrorBanner(wo.error, `window.selectWorkloadProfile('${escapeJsAttr(curProf)}')`, "state.workloadOptimizer.error=''; window.renderContentArea();")}
        <!-- 5 Workload Profile Selector Tiles -->
        <div class="u-label-caps-mb10">
          1. Select Your Primary Router VPN Use Case:
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(175px, 1fr)); gap: 10px; margin-bottom: 20px;">
          ${profiles.map(p => {
            const isSel = curProf === p.id;
            const isSaved = normActiveProfile === p.id;
            return `
              <div onclick="window.selectWorkloadProfile('${escapeJsAttr(p.id)}')" style="cursor: pointer; padding: 12px 14px; border-radius: var(--radius-sm); background: ${isSel ? 'rgba(0, 180, 216, 0.14)' : 'rgba(0, 0, 0, 0.25)'}; border: 1.5px solid ${isSel ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; transition: all 0.15s ease;">
                <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 4px;">
                  <span style="font-size: 20px;">${p.icon}</span>
                  ${isSaved ? `<span class="badge-pass" style="font-size: 9.5px; padding: 2px 6px;">ACTIVE</span>` : (isSel ? `<span style="font-size: 10px; color: var(--accent-cyan); font-weight: 800;">SELECTED</span>` : '')}
                </div>
                <div style="font-weight: 800; font-size: 13px; color: ${isSel ? 'var(--accent-cyan)' : 'var(--text-main)'};">${escapeHtml(p.name)}</div>
                <div class="u-text-xs-muted">${escapeHtml(p.sub)}</div>
              </div>
            `;
          }).join('')}
        </div>

        ${wo.loading && !d ? `
          <div style="padding: 24px; text-align: center; color: var(--accent-cyan);">
            ⏳ Auditing live router kernel buffers, CPU cores, and VPN tunnel parameters...
          </div>
        ` : (!d ? `
          <div style="padding: 18px; text-align: center;">
            <button class="hud-toggle-btn" onclick="window.selectWorkloadProfile('${escapeJsAttr(curProf)}')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 20px;">
              🔍 Audit Router for Selected Use Case
            </button>
          </div>
        ` : `
          <!-- Profile Report Card Header Banner -->
          <div style="padding: 16px 18px; border-radius: var(--radius-sm); background: ${allOptimal ? 'rgba(16, 185, 129, 0.1)' : 'rgba(245, 158, 11, 0.1)'}; border: 1.5px solid ${allOptimal ? 'var(--status-emerald)' : 'var(--status-amber)'}; margin-bottom: 16px; display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap;">
            <div style="flex: 1 1 320px;">
              <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
                <span style="font-size: 15px; font-weight: 800; color: var(--text-main);">
                  ${allOptimal ? '🟢' : '🟡'} ${escapeHtml(d.title || 'Workload Audit')}
                </span>
                <span class="${allOptimal ? 'badge-pass' : 'badge-warn'}" style="font-family: var(--font-mono);">
                  ${score.optimal}/${score.total} Optimal ${allOptimal ? '✓' : `(${tuneCount} Fix${tuneCount === 1 ? '' : 'es'} Available)`}
                </span>
              </div>
              <div style="font-size: 12px; color: var(--text-muted); margin-top: 5px; line-height: 1.45;">
                ${escapeHtml(d.summary || '')}
              </div>
            </div>
            <div class="u-flex-center-wrap">
              <button class="hud-toggle-btn" onclick="window.applyWorkloadOptimization('${escapeJsAttr(curProf)}')" ${wo.applying ? 'disabled' : ''} style="background: ${allOptimal ? 'rgba(16, 185, 129, 0.2)' : 'var(--accent-cyan)'}; color: ${allOptimal ? 'var(--status-emerald)' : 'var(--accent-contrast-text, #040914)'}; border-color: ${allOptimal ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; font-weight: 800; padding: 9px 18px; font-size: 12.5px;">
                ${wo.applying ? '⏳ Applying Optimizations...' : (allOptimal ? '✓ Re-Apply / Lock Profile' : `⚡ Optimize Router (${tuneCount} Fix${tuneCount === 1 ? '' : 'es'})`)}
              </button>
              <button class="hud-toggle-btn" onclick="window.selectWorkloadProfile('${escapeJsAttr(curProf)}')" ${wo.loading || wo.applying ? 'disabled' : ''} title="Re-check live kernel & UCI values" style="padding: 8px 12px; font-size: 12px;">
                🔄 Re-Scan
              </button>
              <button class="hud-toggle-btn" onclick="window.resetWorkloadOptimization()" ${wo.applying ? 'disabled' : ''} title="Restore OpenWrt® stock kernel socket buffer and conntrack defaults" style="padding: 8px 12px; font-size: 12px; color: var(--text-dim);">
                ↩️ Stock Defaults
              </button>
            </div>
          </div>

          <!-- Detailed Check Items -->
          <div style="display: flex; flex-direction: column; gap: 10px;">
            ${checks.map(chk => `
              <div class="card" style="padding: 13px 16px; background: var(--bg-surface-recessed); border-left: 3.5px solid ${chk.optimal ? 'var(--status-emerald)' : 'var(--status-amber)'};">
                <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap;">
                  <div style="flex: 1 1 280px;">
                    <div class="u-flex-center-wrap">
                      <span class="${chk.optimal ? 'badge-pass' : 'badge-warn'}" style="font-size: 10.5px;">
                        ${chk.optimal ? '🟢 OPTIMAL' : '🟡 TUNE RECOMMENDED'}
                      </span>
                      <span style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 700;">
                        ${escapeHtml(chk.category || '')}
                      </span>
                      <strong style="color: var(--text-main); font-size: 13.5px;">
                        ${escapeHtml(chk.label)}
                      </strong>
                    </div>
                    <div style="font-size: 12px; color: var(--text-muted); margin-top: 6px; line-height: 1.45;">
                      ${escapeHtml(chk.reason)}
                    </div>
                  </div>
                  <div style="display: flex; gap: 8px; align-items: center; font-family: var(--font-mono); font-size: 12px; flex-wrap: wrap;">
                    <div style="padding: 6px 10px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
                      <span style="color: var(--text-dim); font-size: 10.5px;">Current:</span>
                      <strong style="color: ${chk.optimal ? 'var(--status-emerald)' : 'var(--status-amber)'}; margin-left: 4px;">${escapeHtml(chk.current)}</strong>
                    </div>
                    ${!chk.optimal ? `
                      <span style="color: var(--text-dim);">➔</span>
                      <div style="padding: 2px 0 2px 8px; border-left: 2.5px solid var(--accent-cyan);">
                        <span style="color: var(--text-dim); font-size: 10.5px;">Recommended:</span>
                        <strong style="color: var(--accent-cyan); margin-left: 4px;">${escapeHtml(chk.recommended)}</strong>
                      </div>
                    ` : ''}
                  </div>
                </div>
              </div>
            `).join('')}
          </div>
        `)}
      </div>`}
    </div>
  `;
}

// ---------------------------------------------------------------------------
// 5 Smart Network Advisor Tools (Zero Continuous Background Overhead)
// 1. Live Device Connection Inspector
// 2. ISP vs. VPN Bottleneck Analyzer (Gate-Mode & Custom-Config Aware)
// 3. Auto-MTU & Double-NAT Path Prober
// 4. Customizable DNS Resolver Speed Race
// 5. Zero-Exposure Validated Flight Data Card
// ---------------------------------------------------------------------------
export async function inspectLanDevice(ip, name) {
  if (!ip) return;
  state.deviceInspector = { ip, name: name || ip, loading: true, data: null, error: '' };
  renderContentArea();
  showFlightProgressModal(`Inspecting ${name || ip}...`, 'Reading live connection table & VPN/WAN routing paths — please wait...', 0);
  try {
    const res = await callRpc('inspectDeviceConnections', { ip });
    if (res && res.status === 'ok') {
      state.deviceInspector.data = res;
      state.deviceInspector.error = '';
      showToast(`✓ Active connection snapshot refreshed for ${name || ip}.`, 'info');
    } else {
      const errMsg = res?.message || 'Could not inspect device connections.';
      state.deviceInspector.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Device inspection failed');
    state.deviceInspector.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.deviceInspector.loading = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.inspectLanDevice = inspectLanDevice;

export function closeDeviceInspector() {
  state.deviceInspector = { ip: '', name: '', loading: false, data: null };
  renderContentArea();
}
window.closeDeviceInspector = closeDeviceInspector;

export async function bypassInspectorTarget(target, isIp = false) {
  const clean = (target || '').trim();
  if (!clean) return;
  try {
    const res = await callRpc('addDomainBypass', { domain: clean });
    if (res && res.status === 'ok') {
      showToast(`🌐 Bypassed ${isIp ? 'IP ' : ''}${clean} to Direct WAN!`, 'success');
      if (typeof window.fetchRouteData === 'function') await window.fetchRouteData('split-tunnel', { silent: true });
      if (state.deviceInspector?.ip) {
        await inspectLanDevice(state.deviceInspector.ip, state.deviceInspector.name);
      }
    } else {
      showToast(res?.message || `Failed to bypass ${clean}.`, 'error');
    }
  } catch (e) {
    showToast(`Failed to bypass ${clean}: ` + e.message, 'error');
  }
}
window.bypassInspectorTarget = bypassInspectorTarget;

export async function undoInspectorBypass(target) {
  const clean = (target || '').trim();
  if (!clean) return;
  if (!(await showCockpitConfirm(`Remove Direct WAN bypass for "${clean}" and return its traffic to the VPN tunnel?`, { title: '↩️ Remove Bypass Rule', confirmText: 'Remove Bypass', danger: true }))) return;
  try {
    const res = await callRpc('removeDomainBypass', { domain: clean });
    if (res && res.status === 'ok') {
      showToast(`🛡️ Removed WAN bypass for ${clean} (returned to VPN tunnel).`, 'info');
      if (typeof window.fetchRouteData === 'function') await window.fetchRouteData('split-tunnel', { silent: true });
      if (state.deviceInspector?.ip) {
        await inspectLanDevice(state.deviceInspector.ip, state.deviceInspector.name);
      }
    } else {
      showToast(res?.message || `Failed to remove bypass for ${clean}.`, 'error');
    }
  } catch (e) {
    showToast(`Failed to undo bypass for ${clean}: ` + e.message, 'error');
  }
}
window.undoInspectorBypass = undoInspectorBypass;

export function renderDeviceInspectorPanel() {
  const di = state.deviceInspector;
  if (!di || !di.ip) return '';
  const d = di.data;
  const conns = Array.isArray(d?.connections) ? d.connections : [];

  return `
    <div class="card" style="margin-bottom: 20px; border: 1.5px solid var(--accent-cyan); background: rgba(0, 180, 216, 0.06);">
      ${renderCardHeader({
        icon: '🔎',
        title: `Live Traffic &amp; Connection Inspector: ${escapeHtml(d?.name || di.name)} (<span style="font-family: var(--font-mono);">${escapeHtml(di.ip)}</span>)`,
        subtitle: 'Real-time snapshot of active TCP/UDP flows from this device in <code>/proc/net/nf_conntrack</code> and whether each flow exits via VPN Tunnel or Direct WAN',
        helpTopic: 'split-tunnel-devices',
        helpTitle: 'Learn about Live Traffic & Connection Inspector',
        relatedKey: false,
        collapsible: false,
        headerStyle: 'flex-wrap: wrap; gap: 10px;',
        titleStyle: 'color: var(--accent-cyan);',
        extraRightHtml: `
          <button class="hud-toggle-btn" onclick="window.inspectLanDevice('${escapeJsAttr(di.ip)}', '${escapeJsAttr(di.name)}')" ${di.loading ? 'disabled' : ''} style="color: var(--accent-cyan); font-weight: 700;">
            ${di.loading ? '⏳ Scanning...' : '🔄 Refresh Snapshot'}
          </button>
          <button class="hud-toggle-btn" onclick="window.closeDeviceInspector()" style="color: var(--status-coral);">✕ Close</button>
        `
      })}
      <div style="padding: 16px 20px;">
        ${renderInlineToolErrorBanner(di.error, `window.inspectLanDevice('${escapeJsAttr(di.ip)}', '${escapeJsAttr(di.name)}')`, "state.deviceInspector.error=''; window.renderContentArea();", '🔄 Retry Snapshot')}
        ${di.loading ? `
          <div style="padding: 20px; text-align: center; color: var(--accent-cyan);">
            ⏳ Reading live connection table for ${escapeHtml(di.ip)}...
          </div>
        ` : (conns.length === 0 ? `
          <div style="padding: 20px; text-align: center; color: var(--text-dim);">
            No active external connections detected for <strong>${escapeHtml(di.ip)}</strong> right now. Start a video stream or open an app on that device and click <strong>Refresh Snapshot</strong>.
          </div>
        ` : `
          <div class="u-flex-col-gap8">
            ${conns.map(c => {
              const isWan = c.route === 'WAN';
              const domBypassed = !!c.domain_bypassed;
              const ipBypassed = !!c.ip_bypassed;
              return `
                <div class="card" style="padding: 11px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap; border-left: 3px solid ${isWan ? 'var(--status-amber)' : 'var(--status-emerald)'};">
                  <div style="min-width: 0; flex: 1;">
                    <div class="u-flex-center-wrap">
                      <span class="${isWan ? 'badge-warn' : 'badge-pass'}" style="font-size: 10.5px;">
                        ${isWan ? '🌐 DIRECT WAN' : '🛡️ VPN TUNNEL'}
                      </span>
                      <strong style="color: var(--text-main); font-size: 13px;">${escapeHtml(c.service || 'Remote Endpoint')}</strong>
                      <span style="font-family: var(--font-mono); font-size: 12px; color: var(--accent-cyan);">
                        ${escapeHtml(c.remote_ip)}:${c.port} (${escapeHtml(c.proto)})
                      </span>
                    </div>
                    <div style="font-size: 11.5px; color: var(--text-dim); margin-top: 3px; font-family: var(--font-mono); word-break: break-all;">
                      Traffic: ${formatBytes(c.bytes || 0)} across ${c.flows || 1} flow(s)${c.hostname ? ` • PTR: ${escapeHtml(c.hostname)}` : ''}${c.base_domain ? ` • Domain: ${escapeHtml(c.base_domain)}` : ''}
                    </div>
                  </div>
                  <div style="display: flex; gap: 8px; align-items: center; flex-shrink: 0; margin-left: auto; flex-wrap: wrap; justify-content: flex-end;">
                    ${domBypassed ? `
                      <span class="badge-pass" style="font-size: 11px;">✓ ${escapeHtml(c.base_domain)} Bypassed</span>
                      <button class="hud-toggle-btn" onclick="window.undoInspectorBypass('${escapeJsAttr(c.base_domain)}')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; padding: 6px 12px; font-size: 11.5px;" title="Remove domain bypass and return traffic to VPN tunnel">
                        ↩️ Undo Bypass
                      </button>
                      ${!isWan && !ipBypassed ? `
                        <button class="hud-toggle-btn" onclick="window.bypassInspectorTarget('${escapeJsAttr(c.remote_ip)}', true)" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 6px 12px; font-size: 11.5px;" title="Bypass this specific IP directly to WAN immediately">
                          ➕ Bypass IP ${escapeHtml(c.remote_ip)}
                        </button>
                      ` : ''}
                    ` : (ipBypassed ? `
                      <span class="badge-pass" style="font-size: 11px;">✓ ${escapeHtml(c.remote_ip)} Bypassed</span>
                      <button class="hud-toggle-btn" onclick="window.undoInspectorBypass('${escapeJsAttr(c.remote_ip)}')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; padding: 6px 12px; font-size: 11.5px;" title="Remove IP bypass and return traffic to VPN tunnel">
                        ↩️ Undo Bypass
                      </button>
                    ` : (c.base_domain ? `
                      <button class="hud-toggle-btn" onclick="window.bypassInspectorTarget('${escapeJsAttr(c.base_domain)}', false)" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 6px 12px; font-size: 11.5px;">
                        ➕ Bypass ${escapeHtml(c.base_domain)}
                      </button>
                    ` : `
                      <button class="hud-toggle-btn" onclick="window.bypassInspectorTarget('${escapeJsAttr(c.remote_ip)}', true)" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 6px 12px; font-size: 11.5px;">
                        ➕ Bypass IP ${escapeHtml(c.remote_ip)}
                      </button>
                    `))}
                  </div>
                </div>
              `;
            }).join('')}
          </div>
        `)}
      </div>
    </div>
  `;
}

export async function runBottleneckAnalyzer() {
  if (state.bottleneck.running) return;
  setCardOpen('diag-bottleneck', true, false);
  state.bottleneck.running = true;
  state.bottleneck.error = '';
  renderContentArea();
  showFlightProgressModal('Running Bottleneck Analyzer...', 'Comparing Direct WAN vs. VPN Tunnel latency & throughput — please wait...', 0);
  try {
    const res = await callRpc('runBottleneckAnalysis');
    if (res && res.status === 'ok') {
      state.bottleneck.data = res;
      state.bottleneck.error = '';
    } else {
      const errMsg = res?.message || 'Bottleneck analysis failed.';
      state.bottleneck.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Bottleneck analysis failed');
    state.bottleneck.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.bottleneck.running = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.runBottleneckAnalyzer = runBottleneckAnalyzer;

export async function executeBottleneckAction(type, target) {
  if (!type || type === 'none') return;
  if (type === 'open_configs') {
    return navigate('configs');
  }
  if (type === 'open_servers') {
    return navigate('servers');
  }
  if (type === 'connect_vpn') {
    return toggleTunnel();
  }
  if (type === 'reconnect_fastest' && !state.status?.connected) {
    return toggleTunnel();
  }
  if (type === 'reconnect_fastest' && state.status?.connected && state.status.city && typeof window.switchDestination === 'function') {
    return window.switchDestination(state.status.city);
  }
  if (type === 'optimize_streaming') {
    if (typeof window.openCardPopup === 'function') {
      return window.openCardPopup('settings-workload');
    }
    return navigate('diagnostics');
  }
  if (isAwayModeActive() && !(await confirmAwayModeChange(
    `Apply Bottleneck Remediation (${type.replace(/_/g, ' ')})`,
    'Applying this bottleneck remediation will reconfigure or swap the active VPN tunnel while Away Mode is armed.'
  ))) {
    return;
  }
  if (type === 'switch_conf' && target) {
    showFlightProgressModal(`Activating Profile ${target}...`, 'Applying tunnel configuration & verifying handshake — please wait...', 0);
    try {
      const prevHost = state.status?.hostname || '';
      const prevEndpoint = state.status?.endpoint || '';
      const prevPubkey = state.status?.pubkey || '';
      const res = await callRpc('activateConfig', { filename: target });
      if (res && res.status === 'ok') {
        if (typeof window.waitForRouterOperationComplete === 'function') {
          await window.waitForRouterOperationComplete({ expectConnected: true, prevHost, prevEndpoint, prevPubkey, minWaitMs: 800, maxWaitMs: 25000 });
        }
        await refreshTelemetry({ force: true });
        renderContentArea();
        showToast(res.message || `Switched to ${target}!`, 'success');
      } else if (res?.status !== 'busy') {
        showToast(res?.message || `Failed to switch to ${target}.`, 'error');
      }
    } catch (e) {
      showToast('Failed to switch config: ' + e.message, 'error');
    } finally {
      hideFlightProgressModal();
    }
    return;
  }
  if (type === 'standby_swap') {
    showFlightProgressModal('Swapping to Warm Standby Gate...', 'Performing instant failover swap & verifying handshake — please wait...', 0);
    try {
      const res = await callRpc('standbySwap');
      if (res && res.status === 'ok') {
        await refreshTelemetry({ force: true });
        renderContentArea();
        showToast(res.message || 'Swapped to armed Warm Standby gate!', 'success');
      } else if (res?.status !== 'busy') {
        showToast(res?.message || 'Standby swap failed.', 'error');
      }
    } catch (e) {
      showToast('Standby swap failed: ' + e.message, 'error');
    } finally {
      hideFlightProgressModal();
    }
    return;
  }
  if (type === 'switch_to_fastest_server') {
    const okGrp = await applySetting('SERVER_GROUP', 'standard');
    if (!okGrp) return;
    const okGate = await setGateSelectMode('server');
    if (okGate) {
      showToast('Switched to Fastest Server mode!', 'success');
    }
    return;
  }
  if (type === 'reconnect_fastest') {
    showFlightProgressModal('Reconnecting Fastest VPN Node...', 'Negotiating fresh encrypted tunnel handshake — please wait...', 0);
    try {
      const res = await callRpc('toggleTunnel', { action: 'up' });
      if (res && res.status === 'ok') {
        if (typeof window.waitForRouterOperationComplete === 'function') {
          await window.waitForRouterOperationComplete({ expectConnected: true, minWaitMs: 800, maxWaitMs: 18000 });
        }
        await refreshTelemetry({ force: true });
        renderContentArea();
        showToast(res.message || 'Reconnected to fastest uncongested node!', 'success');
      } else if (res?.status !== 'busy') {
        showToast(res?.message || 'Reconnect failed.', 'error');
      }
    } catch (e) {
      showToast('Reconnect failed: ' + e.message, 'error');
    } finally {
      hideFlightProgressModal();
    }
  }
}
window.executeBottleneckAction = executeBottleneckAction;

export function renderBottleneckCard(cardId = 'speedtest-bottleneck', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const isDiag = cardId === 'diag-bottleneck';
  const b = state.bottleneck || {};
  const d = b.data;
  const open = isPopup || (isDiag ? (isCardOpen(cardId, false) || Boolean(b.running)) : true);

  return `
    <div ${isPopup ? '' : `id="${escapeHtml(cardId)}" `}data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '24px'};${isDiag ? ` border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};` : ''}">
      ${isPopup ? `
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding: 14px 20px 0 20px;">
        <span class="u-text-115-muted">Compare Direct ISP WAN vs. VPN Tunnel throughput and router CPU encryption load</span>
        <button id="btn-run-bottleneck" class="hud-toggle-btn" onclick="window.runBottleneckAnalyzer()" ${b.running ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
          ${b.running ? '⏳ Testing WAN vs. VPN + CPU...' : '⚖️ Analyze ISP vs. VPN Bottleneck'}
        </button>
      </div>
      ` : renderCardHeader({
        id: cardId,
        icon: '⚖️',
        title: 'ISP WAN vs. VPN Bottleneck Analyzer (Gate &amp; Hardware Aware)',
        subtitle: 'Compares Direct ISP WAN speed against VPN Tunnel speed while sampling router CPU encryption load to pinpoint whether slowdowns are ISP, VPN Server, or Router CPU',
        helpTopic: 'bottleneck-analyzer',
        relatedKey: 'speedtest-bottleneck',
        collapsible: isDiag,
        open,
        inPopup: false,
        onToggle: isDiag ? `window.toggleCard('${escapeJsAttr(cardId)}')` : '',
        extraRightHtml: `
          <button id="btn-run-bottleneck" class="hud-toggle-btn" onclick="window.runBottleneckAnalyzer()" ${b.running ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 18px;">
            ${b.running ? '⏳ Testing WAN vs. VPN + CPU...' : '⚖️ Analyze ISP vs. VPN Bottleneck'}
          </button>
        `
      })}
      ${!open ? '' : `<div style="padding: 18px 20px;">
        ${renderInlineToolErrorBanner(b.error, 'window.runBottleneckAnalyzer()', "state.bottleneck.error=''; window.renderContentArea();", '🔄 Retry Analysis')}
        ${b.running ? `
          <div style="padding: 18px 20px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.06); border: 1px solid rgba(0, 180, 216, 0.3); text-align: center;">
            <div style="font-weight: 800; font-size: 13.5px; color: var(--accent-cyan); margin-bottom: 12px;">
              ⏳ Running Live 3-Stage Hardware &amp; Tunnel Bottleneck Analysis (~8 seconds)...
            </div>
            <div style="display: flex; justify-content: center; gap: 10px; flex-wrap: wrap;">
              <span class="badge-pass" style="padding: 6px 12px; font-size: 11.5px;">🌐 1. Direct WAN Burst (Table 100)</span>
              <span class="badge-pass" style="padding: 6px 12px; font-size: 11.5px;">🛡️ 2. VPN Tunnel Burst</span>
              <span class="badge-pass" style="padding: 6px 12px; font-size: 11.5px;">🖥️ 3. CPU Core Crypto Sampling</span>
            </div>
          </div>
        ` : (!d ? `
          <div style="color: var(--text-dim); font-size: 12.5px; text-align: center; padding: 8px 0;">
            Click <strong>"⚖️ Analyze ISP vs. VPN Bottleneck"</strong> to measure VPN retention % and CPU encryption load without disconnecting your tunnel.
          </div>
        ` : (() => {
          const isOpt = d.verdict === 'OPTIMAL';
          const isWarn = d.verdict === 'SERVER_CONGESTED' || d.verdict === 'CPU_CEILING';
          const col = isOpt ? 'var(--status-emerald)' : (isWarn ? 'var(--status-amber)' : 'var(--accent-cyan)');
          const bg = isOpt ? 'rgba(16, 185, 129, 0.1)' : (isWarn ? 'rgba(245, 158, 11, 0.1)' : 'rgba(0, 180, 216, 0.08)');
          const act = d.action || {};
          return `
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 12px; margin-bottom: 16px;">
              <div class="card u-subpanel-recessed" >
                <div class="u-label-caps">🌐 Direct ISP WAN (On-Router)</div>
                <div style="font-size: 20px; font-weight: 800; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 4px;">${d.wan_mbps} Mbps</div>
                <div class="u-text-xs-muted">Ping: ${d.wan_ping_ms} ms (Bypass Table 100)</div>
              </div>
              <div class="card u-subpanel-recessed" >
                <div class="u-label-caps">🛡️ VPN Tunnel (On-Router)</div>
                <div style="font-size: 20px; font-weight: 800; color: var(--status-emerald); font-family: var(--font-mono); margin-top: 4px;">${d.vpn_mbps} Mbps (${d.retention_pct}%)</div>
                <div class="u-text-xs-muted">Ping: ${d.vpn_ping_ms} ms • Gate Mode: ${escapeHtml(d.context?.gate_select || 'auto')}</div>
              </div>
              <div class="card u-subpanel-recessed" >
                <div class="u-label-caps">🖥️ Router CPU Crypto Load</div>
                <div style="font-size: 20px; font-weight: 800; color: ${d.cpu_load_pct >= 85 ? 'var(--status-amber)' : 'var(--text-main)'}; font-family: var(--font-mono); margin-top: 4px;">${d.cpu_load_pct}% CPU</div>
                <div class="u-text-xs-muted">HW Ceiling: ~${d.hardware?.crypto_ceiling_mbps || 360} Mbps (${escapeHtml(d.hardware?.cpu || 'SoC')})</div>
              </div>
            </div>
            <div style="padding: 14px 18px; border-radius: var(--radius-sm); background: ${bg}; border: 1.5px solid ${col}; display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap;">
              <div style="flex: 1 1 300px;">
                <div style="font-weight: 800; font-size: 14.5px; color: ${col};">${isOpt ? '🟢' : '🟡'} ${escapeHtml(d.title)}</div>
                <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px; line-height: 1.45;">${escapeHtml(d.summary)}</div>
              </div>
              ${act.type && act.type !== 'none' ? `
                <button class="hud-toggle-btn" onclick="window.executeBottleneckAction('${escapeJsAttr(act.type)}', '${escapeJsAttr(act.target || '')}')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 16px;">
                  ${escapeHtml(act.label)}
                </button>
              ` : ''}
            </div>
          `;
        })())}
      </div>`}
    </div>
  `;
}

export async function runMtuProber(cardId = 'settings-mtu') {
  if (state.mtuProbe.running) return;
  setCardOpen(cardId, true, false);
  state.mtuProbe.running = true;
  state.mtuProbe.error = '';
  renderContentArea();
  showFlightProgressModal('Probing End-to-End Path MTU...', 'Binary-searching non-fragmented packet ceiling across WAN & VPN — please wait...', 0);
  try {
    const res = await callRpc('probePathMtu');
    if (res && res.status === 'ok') {
      state.mtuProbe.data = res;
      state.mtuProbe.error = '';
    } else {
      const errMsg = res?.message || 'Path MTU probe failed.';
      state.mtuProbe.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Path MTU probe failed');
    state.mtuProbe.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.mtuProbe.running = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.runMtuProber = runMtuProber;

export function renderMtuProbeCard(cardId = 'settings-mtu', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const mp = state.mtuProbe || {};
  const d = mp.data;
  const open = isPopup || isCardOpen(cardId) || !!mp.running;
  const curMtu = d?.current_wg_mtu || state.status?.mtu || state.settings?.mtu || COCKPIT_DEFAULTS.MTU;

  return `
    <div id="${escapeHtml(cardId)}" data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '20px'}; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
      ${isPopup ? `
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding: 14px 20px 0 20px;">
        <span class="${d ? (d.optimal ? 'badge-pass' : 'badge-warn') : 'badge-neutral'}" style="font-size: 11px; font-family: var(--font-mono);">
          ${d ? (d.optimal ? `🟢 MTU ${d.current_wg_mtu} OPTIMAL` : `🟡 MTU ${d.current_wg_mtu} ➔ ${d.recommended_wg_mtu}`) : `Active MTU: ${escapeHtml(curMtu)}`}
        </span>
        <button id="btn-probe-path-mtu" class="hud-toggle-btn" onclick="window.runMtuProber('${escapeJsAttr(cardId)}')" ${mp.running ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; padding: 7px 14px;">
          ${mp.running ? '⏳ Probing Path MTU...' : '📏 Probe Path MTU'}
        </button>
      </div>
      ` : renderCardHeader({
        id: cardId,
        icon: '📏',
        title: 'Auto-MTU &amp; Double-NAT Path Prober',
        subtitle: "Sends Don't-Fragment (<code>DF</code>) probes through all upstream NAT routers and your VPN tunnel to find your exact byte ceiling",
        helpTopic: 'mtu-prober',
        relatedKey: 'settings-mtu',
        badgesHtml: `<span class="${d ? (d.optimal ? 'badge-pass' : 'badge-warn') : 'badge-neutral'}" style="font-size: 10.5px; margin-left: 6px; font-family: var(--font-mono);">${d ? (d.optimal ? `🟢 MTU ${d.current_wg_mtu} OPTIMAL` : `🟡 MTU ${d.current_wg_mtu} ➔ ${d.recommended_wg_mtu}`) : `MTU: ${escapeHtml(curMtu)}`}</span>`,
        open,
        inPopup: false,
        extraRightHtml: `
          <button id="btn-probe-path-mtu" class="hud-toggle-btn" onclick="window.runMtuProber('${escapeJsAttr(cardId)}')" ${mp.running ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 800; padding: 7px 14px;">
            ${mp.running ? '⏳ Probing Path MTU...' : '📏 Probe Path MTU'}
          </button>
        `
      })}
      ${!open ? '' : `
      ${mp.error ? `<div style="padding: 14px 20px 0 20px;">${renderInlineToolErrorBanner(mp.error, `window.runMtuProber('${escapeJsAttr(cardId)}')`, "state.mtuProbe.error=''; window.renderContentArea();", '🔄 Retry Probe')}</div>` : ''}
      ${mp.running ? `
        <div style="padding: 20px; text-align: center; color: var(--accent-cyan);">
          ⏳ Binary-searching non-fragmented packet sizes across WAN &amp; VPN Tunnel...
        </div>
      ` : (d ? `
        <div style="padding: 16px 20px;">
          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(170px, 1fr)); gap: 10px; margin-bottom: 14px;">
            <div class="card" style="padding: 10px 14px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">Upstream WAN Topology</div>
              <div style="font-size: 13.5px; font-weight: 700; color: var(--text-main); margin-top: 4px;">
                ${d.double_nat ? `🔗 Double-NAT (${escapeHtml(d.wan_ip)} ➔ ${escapeHtml(d.wan_gw)})` : `🌐 Direct WAN (${escapeHtml(d.wan_ip || 'Online')})`}
              </div>
            </div>
            <div class="card" style="padding: 10px 14px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">End-to-End WAN Ceiling</div>
              <div style="font-size: 16px; font-weight: 800; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 4px;">${d.wan_path_mtu} bytes</div>
            </div>
            <div class="card" style="padding: 10px 14px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">Current vs. Optimal WG MTU</div>
              <div style="font-size: 16px; font-weight: 800; color: ${d.optimal ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-family: var(--font-mono); margin-top: 4px;">
                ${d.current_wg_mtu} ${d.optimal ? '✓' : `➔ ${d.recommended_wg_mtu}`} bytes
              </div>
            </div>
          </div>
          <div style="padding: 12px 16px; border-radius: var(--radius-sm); background: ${d.optimal ? 'rgba(16, 185, 129, 0.1)' : 'rgba(245, 158, 11, 0.1)'}; border: 1px solid ${d.optimal ? 'var(--status-emerald)' : 'var(--status-amber)'}; display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
            <span style="font-size: 12.5px; color: var(--text-main);">${d.optimal ? '🟢' : '🟡'} ${escapeHtml(d.message)}</span>
            ${!d.optimal ? `
              <button class="hud-toggle-btn" onclick="window.applySetting('MTU', ${d.recommended_wg_mtu})" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
                ⚡ Apply ${d.recommended_wg_mtu} MTU
              </button>
            ` : ''}
          </div>
        </div>
      ` : `
        <div style="padding: 14px 20px; color: var(--text-dim); font-size: 12.5px; text-align: center;">
          Click <strong>"📏 Probe Path MTU"</strong> above to test end-to-end packet delivery across your WAN and VPN tunnel.
        </div>
      `)}
      `}
    </div>
  `;
}

export async function runDnsSpeedRace(cardId = 'settings-dns-race') {
  if (state.dnsRace.running) return;
  setCardOpen(cardId, true, false);
  state.dnsRace.running = true;
  state.dnsRace.error = '';
  renderContentArea();
  showFlightProgressModal('Running DNS Resolver Speed Race...', 'Benchmarking response latency across configured DNS resolvers — please wait...', 0);
  try {
    const res = await callRpc('runDnsRace');
    if (res && res.status === 'ok') {
      state.dnsRace.data = res;
      state.dnsRace.error = '';
    } else {
      const errMsg = res?.message || 'DNS speed race failed.';
      state.dnsRace.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'DNS speed race failed');
    state.dnsRace.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.dnsRace.running = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.runDnsSpeedRace = runDnsSpeedRace;

export async function addCustomDnsResolver() {
  if (state._addingDnsResolver) return false;
  state._addingDnsResolver = true;
  try {
    const lblEl = getActiveEl('custom-dns-label');
    const ipEl = getActiveEl('custom-dns-ip');
    const lbl = lblEl?.value.trim() || '';
    const ip = ipEl?.value.trim() || '';
    if (!lbl) {
      markInputInvalid(lblEl, 'Enter a resolver label (e.g. Control D, NextDNS, Pi-hole).');
      return false;
    }
    const vIp = validateFieldValue('ipv4', ip, { required: true, label: 'Custom DNS IPv4' });
    if (!vIp.ok) {
      markInputInvalid(ipEl, vIp.error);
      return false;
    }
    try {
      const res = await callRpc('addCustomDns', { label: lbl, ip: vIp.value });
      if (res && res.status === 'ok') {
        if (state.cardPopup?.active) {
          recordPopupUndo(`Remove custom DNS ${vIp.value}`, () => callRpc('removeCustomDns', { ip: vIp.value }));
        }
        if (lblEl) lblEl.value = '';
        if (ipEl) ipEl.value = '';
        showToast(res.message || `Added ${lbl} (${vIp.value})!`, 'success');
        await runDnsSpeedRace();
        return true;
      } else {
        if (res?.status !== 'busy') {
          markInputInvalid(ipEl, res?.message || 'Could not add custom DNS.');
        }
        return false;
      }
    } catch (e) {
      showToast('Failed to add custom DNS: ' + e.message, 'error');
      return false;
    }
  } finally {
    state._addingDnsResolver = false;
  }
}
window.addCustomDnsResolver = addCustomDnsResolver;

export async function deleteCustomDnsResolver(ip) {
  if (!ip) return;
  if (!(await showCockpitConfirm(`Remove custom DNS resolver "${ip}" from the DNS Speed Race list?`, { title: '🗑️ Delete Custom DNS Resolver', confirmText: 'Delete Resolver', danger: true }))) return;
  try {
    const res = await callRpc('removeCustomDns', { ip });
    if (res && res.status === 'ok') {
      showToast(res.message || `Removed ${ip}.`, 'info');
      await runDnsSpeedRace();
    }
  } catch (e) {
    showToast('Failed to remove DNS: ' + e.message, 'error');
  }
}
window.deleteCustomDnsResolver = deleteCustomDnsResolver;

export function editCustomDnsResolver(label, ip) {
  const lblEl = getActiveEl('custom-dns-label');
  const ipEl = getActiveEl('custom-dns-ip');
  const cleanLbl = String(label || '').replace(/\s*\([^)]*\)\s*$/, '').trim();
  if (lblEl) {
    lblEl.value = cleanLbl;
    lblEl.focus();
  }
  if (ipEl) ipEl.value = ip || '';
  showToast(`✏️ Loaded "${cleanLbl}" (${ip}) into Custom DNS form.`, 'info');
}
window.editCustomDnsResolver = editCustomDnsResolver;

export function renderDnsRaceCard(cardId = 'settings-dns-race', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const dr = state.dnsRace || {};
  const d = dr.data;
  const list = Array.isArray(d?.resolvers) ? d.resolvers : [];
  const open = isPopup || isCardOpen(cardId) || !!dr.running;
  const effDns = d?.effective_dns || state.settings?.dns?.effective || 'Provider Default';

  return `
    <div id="${escapeHtml(cardId)}" data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '20px'}; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
      ${isPopup ? `
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; padding: 14px 20px 0 20px;">
        <span class="badge-neutral" style="font-size: 11px; font-family: var(--font-mono);">
          🌐 Active DNS: ${escapeHtml(String(effDns).split(' ')[0])}
        </span>
        <button class="hud-toggle-btn" onclick="window.runDnsSpeedRace('${escapeJsAttr(cardId)}')" ${dr.running ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
          ${dr.running ? '⏳ Racing Resolvers...' : '⚡ Run DNS Speed Race'}
        </button>
      </div>
      ` : renderCardHeader({
        id: cardId,
        icon: '⚡',
        title: 'Customizable DNS Resolver Speed Race',
        subtitle: 'Benchmarks live DNS lookup latency inside your tunnel across built-in and custom resolvers (Control D, NextDNS, Mullvad®, Pi-hole)',
        helpTopic: 'dns-race',
        relatedKey: 'settings-dns-race',
        badgesHtml: `<span class="badge-neutral" style="font-size: 10.5px; margin-left: 6px; font-family: var(--font-mono);">🌐 DNS: ${escapeHtml(String(effDns).split(' ')[0])}</span>`,
        open,
        inPopup: false,
        extraRightHtml: `
          <button class="hud-toggle-btn" onclick="window.runDnsSpeedRace('${escapeJsAttr(cardId)}')" ${dr.running ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
            ${dr.running ? '⏳ Racing Resolvers...' : '⚡ Run DNS Speed Race'}
          </button>
        `
      })}
      ${!open ? '' : `<div style="padding: 16px 20px;">
        ${renderInlineToolErrorBanner(dr.error, `window.runDnsSpeedRace('${escapeJsAttr(cardId)}')`, "state.dnsRace.error=''; window.renderContentArea();", '🔄 Retry Race')}
        <!-- Custom DNS Add Form -->
        <div style="display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 14px; padding: 10px 12px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px dashed var(--border-subtle); align-items: center;">
          <span class="u-label-caps">Custom DNS List:</span>
          <input type="text" id="custom-dns-label" class="cockpit-input" placeholder="Label (e.g. Control D, NextDNS)" style="flex: 1 1 160px; font-size: 12.5px; padding: 6px 10px;">
          <input type="text" id="custom-dns-ip" class="cockpit-input" placeholder="IPv4 (e.g. 76.76.2.0)" style="flex: 1 1 140px; font-family: var(--font-mono); font-size: 12.5px; padding: 6px 10px;">
          <button class="hud-toggle-btn" onclick="window.addCustomDnsResolver()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 6px 14px; font-size: 12px; margin-left: auto;">
            ➕ Add to Race List
          </button>
        </div>

        ${dr.running ? `
          <div style="padding: 20px; text-align: center; color: var(--accent-cyan);">
            ⏳ Racing DNS queries through active tunnel...
          </div>
        ` : (list.length === 0 ? `
          <div style="color: var(--text-dim); font-size: 12.5px; text-align: center; padding: 6px 0;">
            Click <strong>"⚡ Run DNS Speed Race"</strong> to benchmark all built-in and custom DNS resolvers.
          </div>
        ` : `
          <div class="u-flex-col-gap8">
            ${list.map(r => `
              <div class="card" style="padding: 10px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; border-left: 3px solid ${r.rank === 1 ? 'var(--status-emerald)' : (r.active ? 'var(--accent-cyan)' : 'var(--border-subtle)')};">
                <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap; min-width: 0; flex: 1;">
                  <span class="${r.rank === 1 ? 'badge-pass' : 'badge-neutral'}" style="font-family: var(--font-mono);">
                    ${r.reachable ? `#${r.rank} • ${r.latency_ms} ms` : 'Unreachable'}
                  </span>
                  <strong style="color: var(--text-main); font-size: 13px;">${escapeHtml(r.label)}</strong>
                  ${r.rank === 1 && r.reachable ? `<span class="badge-pass" style="font-size: 10px;">🏆 FASTEST</span>` : ''}
                  ${r.active ? `<span class="badge-pass" style="font-size: 10px;">⭐ ACTIVE DNS</span>` : ''}
                </div>
                <div style="display: flex; gap: 8px; align-items: center; flex-shrink: 0; margin-left: auto; flex-wrap: wrap; justify-content: flex-end;">
                  ${r.reachable && !r.active ? `
                    <button class="hud-toggle-btn" onclick="window.applySetting('DNS', '${escapeJsAttr(r.apply_value)}')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 6px 14px; font-size: 12px;">
                      ✓ Use This DNS
                    </button>
                  ` : ''}
                  ${!r.builtin ? `
                    <button type="button" class="hud-toggle-btn" onclick="window.editCustomDnsResolver('${escapeJsAttr(r.label)}', '${escapeJsAttr(r.ip)}')" style="color: var(--text-main); padding: 6px 10px; font-size: 11.5px;" title="Edit custom DNS resolver label or IP">✏️ Edit</button>
                    <button class="hud-toggle-btn" onclick="window.deleteCustomDnsResolver('${escapeJsAttr(r.ip)}')" style="color: var(--status-coral); border-color: rgba(239, 68, 68, 0.35); padding: 6px 10px; font-size: 11.5px;" title="Remove from custom DNS list">🗑️</button>
                  ` : ''}
                </div>
              </div>
            `).join('')}
          </div>
        `)}
      </div>`}
    </div>
  `;
}

export async function loadHealthCard(cardId = 'diag-healthcard') {
  if (state.healthCard.loading) return;
  setCardOpen(cardId, true, false);
  state.healthCard.loading = true;
  state.healthCard.error = '';
  renderContentArea();
  showFlightProgressModal('Generating Validated Flight Data Card...', 'Verifying cryptographic keys & Hardware Vault with zero exposure — please wait...', 0);
  try {
    const hadCard = Boolean(state.healthCard.data);
    const res = await callRpc('getHealthCard');
    if (res && res.status === 'ok') {
      state.healthCard.data = res;
      state.healthCard.error = '';
      if (hadCard) showToast('✓ Flight Data Card refreshed. All secrets re-verified with zero exposure.', 'success');
    } else {
      const errMsg = res?.message || 'Could not generate Flight Data Card.';
      state.healthCard.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Failed to generate Flight Data Card');
    state.healthCard.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.healthCard.loading = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.loadHealthCard = loadHealthCard;

export function copyHealthCardText() {
  const txt = state.healthCard?.data?.report;
  if (!txt) return;
  flashCopyButtonFeedback();
  window.copyTextToClipboard(txt, '📋 Copied Zero-Exposure Flight Data Card to clipboard!');
}
window.copyHealthCardText = copyHealthCardText;

export function downloadHealthCardFile() {
  const txt = state.healthCard?.data?.report;
  if (!txt) return;
  const now = new Date();
  const stamp = now.toISOString().slice(0, 10);
  const filename = `wgopilot-flight-card-${stamp}.txt`;
  downloadBlobFile(filename, txt + '\n', 'text/plain;charset=utf-8', 200);
  showToast(`💾 Saved ${filename} to your device!`, 'success');
}
window.downloadHealthCardFile = downloadHealthCardFile;

export function renderHealthCard(cardId = 'diag-healthcard') {
  const hc = state.healthCard || {};
  const d = hc.data;
  const open = isCardOpen(cardId) || !!hc.loading;
  const isVal = s => String(s || '').toUpperCase().startsWith('VALIDATED');
  const activeProvMeta = getProviderMeta(state.status?.provider || state.settings?.provider);
  const provSecretLabel = activeProvMeta?.authSecretLabel ? `Provider ${activeProvMeta.authSecretLabel}` : 'Provider Account / Token';

  return `
    <div id="${escapeHtml(cardId)}" data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: 20px; border: 1.5px solid ${open ? 'var(--accent-cyan)' : 'var(--border-subtle)'};">
      ${renderCardHeader({
        id: cardId,
        icon: '🩺',
        title: 'Zero-Exposure Validated Flight Data Card',
        subtitle: 'Verifies that your keys and tokens are valid without ever displaying secret characters, MAC addresses, or public IPs—safe to copy or save to your device',
        helpTopic: 'diag-healthcard',
        badgesHtml: '<span class="badge-pass" style="font-size: 10px; margin-left: 6px;">🔒 ZERO SECRETS EXPOSED</span>',
        open,
        extraRightHtml: `
          ${d?.report ? `
            <button class="hud-toggle-btn" onclick="window.copyHealthCardText()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
              📋 Copy Safe Report
            </button>
            <button class="hud-toggle-btn" onclick="window.downloadHealthCardFile()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 7px 14px;">
              💾 Save Report (.txt)
            </button>
          ` : ''}
          <button class="hud-toggle-btn" onclick="window.loadHealthCard('${escapeJsAttr(cardId)}')" ${hc.loading ? 'disabled' : ''} style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px;">
            ${hc.loading ? '⏳ Validating...' : (d ? '🔄 Refresh Card' : '🩺 Generate Flight Card')}
          </button>
        `
      })}
      ${!open ? '' : `
      ${hc.error ? `<div style="padding: 14px 20px 0 20px;">${renderInlineToolErrorBanner(hc.error, `window.loadHealthCard('${escapeJsAttr(cardId)}')`, "state.healthCard.error=''; window.renderContentArea();", '🔄 Retry')}</div>` : ''}
      ${d ? `
        <div style="padding: 16px 20px;">
          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(210px, 1fr)); gap: 10px; margin-bottom: 14px;">
            <div class="card" style="padding: 10px 12px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">WireGuard Private Key</div>
              <div style="font-size: 12px; font-weight: 700; color: ${isVal(d.private_key_status) ? 'var(--status-emerald)' : 'var(--status-coral)'}; margin-top: 4px;">
                ${isVal(d.private_key_status) ? '🟢' : '🔴'} ${escapeHtml(d.private_key_status)}
              </div>
            </div>
            <div class="card" style="padding: 10px 12px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">Peer Public Key</div>
              <div style="font-size: 12px; font-weight: 700; color: ${isVal(d.public_key_status) ? 'var(--status-emerald)' : 'var(--status-coral)'}; margin-top: 4px;">
                ${isVal(d.public_key_status) ? '🟢' : '🔴'} ${escapeHtml(d.public_key_status)}
              </div>
            </div>
            <div class="card" style="padding: 10px 12px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">Hardware Vault</div>
              <div style="font-size: 12px; font-weight: 700; color: ${isVal(d.vault_status) ? 'var(--status-emerald)' : 'var(--text-muted)'}; margin-top: 4px;">
                ${isVal(d.vault_status) ? '🟢' : '⚪'} ${escapeHtml(d.vault_status)}
              </div>
            </div>
            <div class="card" style="padding: 10px 12px; background: var(--bg-surface-recessed);">
              <div class="u-label-caps-xs">${escapeHtml(provSecretLabel)}</div>
              <div style="font-size: 12px; font-weight: 700; color: ${isVal(d.token_status) ? 'var(--status-emerald)' : 'var(--text-muted)'}; margin-top: 4px;">
                ${isVal(d.token_status) ? '🟢' : '⚪'} ${escapeHtml(d.token_status)}
              </div>
            </div>
          </div>
          <pre style="background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 14px; font-family: var(--font-mono); font-size: 11.5px; color: var(--text-main); overflow-x: auto; line-height: 1.5; margin: 0;">${escapeHtml(d.report)}</pre>
        </div>
      ` : `
        <div style="padding: 14px 20px; color: var(--text-dim); font-size: 12.5px; text-align: center;">
          Click <strong>"🩺 Generate Flight Card"</strong> above to validate all cryptographic keys and build a zero-exposure support snapshot.
        </div>
      `}
      `}
    </div>
  `;
}

// ---------------------------------------------------------------------------
// Support Flight Recorder (Password-Protected One-Time Debug Trace Engine)
// ---------------------------------------------------------------------------
export async function loadSupportDebugStatus(cardId = 'diag-support-debug') {
  state.debugRecorder.loading = true;
  state.debugRecorder.error = '';
  renderContentArea();
  showFlightProgressModal('Refreshing Flight Recorder...', 'Querying Support Flight Recorder & Self-Analyzer status — please wait...', 80);
  try {
    const res = await callRpc('getDebugStatus');
    if (res && res.status === 'ok') {
      state.debugRecorder.data = res;
      state.debugRecorder.error = '';
      state.status.debug_active = !!res.active;
      if (res.active) setCardOpen(cardId, true, false);
    } else {
      const errMsg = res?.message || 'Could not query Support Flight Recorder status.';
      state.debugRecorder.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Could not query Support Flight Recorder status');
    state.debugRecorder.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.debugRecorder.loading = false;
    renderDebugBanner();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.loadSupportDebugStatus = loadSupportDebugStatus;

export async function startSupportDebugTrace(cardId = 'diag-support-debug', isPerm = false) {
  if (state.debugRecorder.submitting) return false;
  const wasPermUnlocked = !!(state.debugRecorder?.data?.permanent_unlock);
  const inputEl = getActiveEl('support-debug-code-input');
  const rawCode = (inputEl?.value || '').trim();
  let code = 'PERMANENT';
  if (!(isPerm || (wasPermUnlocked && !rawCode))) {
    const vCode = validateFieldValue('wgp_code', rawCode, { required: true, label: 'One-Time Support Unlock Code' });
    if (!vCode.ok) {
      markInputInvalid(inputEl, vCode.error);
      return false;
    }
    code = vCode.value;
  }

  state.debugRecorder.submitting = true;
  renderContentArea();
  showFlightProgressModal('Unlocking Support Flight Recorder...', 'Verifying unlock code & starting diagnostic trace in /tmp RAM — please wait...', 0);
  try {
    const res = await callRpc('startDebugTrace', { code });
    if (res && res.status === 'ok' && res.active) {
      state.debugRecorder.data = res;
      state.status.debug_active = true;
      setCardOpen(cardId, true, false);
      if (!wasPermUnlocked && res.permanent_unlock) {
        showToast('🔓 Master Override Verified! Flight Recorder is now PERMANENTLY UNLOCKED on this router & Debug Trace is ACTIVE!', 'success');
      } else {
        showToast('🛠️ Support Debug Trace is now ACTIVE! Reproduce your issue, then click Close & Export Support Report.', 'success');
      }
      return true;
    } else {
      if ((res?.code === 'LOW_RAM' || res?.capped_by_ram) && typeof window.showRamCeilingModal === 'function') {
        window.showRamCeilingModal(res, {
          context: 'debug_recorder',
          onRetry: async () => {
            const inp = getActiveEl('support-debug-code-input');
            if (inp && !inp.value && code && code !== 'PERMANENT') inp.value = code;
            return startSupportDebugTrace(cardId, isPerm || code === 'PERMANENT');
          }
        });
        return false;
      }
      if (res?.status !== 'busy') {
        markInputInvalid(inputEl, res?.message || 'Invalid or expired Support Unlock Code. Code must match format WGO-XXXX-XXXX.');
      }
      return false;
    }
  } catch (e) {
    showToast('Failed to unlock Support Flight Recorder: ' + e.message, 'error');
    return false;
  } finally {
    state.debugRecorder.submitting = false;
    renderDebugBanner();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.startSupportDebugTrace = startSupportDebugTrace;

export async function stopSupportDebugTrace(cardId = 'diag-support-debug') {
  if (state.debugRecorder.submitting) return;
  state.debugRecorder.submitting = true;
  state.debugRecorder.error = '';
  renderContentArea();
  showFlightProgressModal('Closing & Redacting Support Report...', 'Stopping trace & sanitizing diagnostic report — please wait...', 0);
  try {
    const res = await callRpc('stopDebugTrace');
    if (res && res.status === 'ok') {
      state.debugRecorder.data = res;
      state.debugRecorder.error = '';
      state.status.debug_active = false;
      setCardOpen(cardId, true, false);
      showToast('✅ Support Debug Report closed & saved! Your one-time password has been retired.', 'success');
      const inDebugPopup = Boolean(state.cardPopup?.active && state.cardPopup?.cardId === 'diag-support-debug');
      if (!inDebugPopup && state.currentRoute !== 'diagnostics') {
        if (state.cardPopup?.active) {
          state.cardPopup = { active: false, cardId: '', returnToHelpTopic: '', returnToQuickSetupId: '', returnToSpotlight: null, renderingPopup: false, loading: false, committing: false, cancelling: false, undoStack: [] };
          document.getElementById('card-popup-backdrop')?.remove();
        }
        navigateToCard('diagnostics', 'diag-support-debug');
      }
    } else if (res?.status !== 'busy') {
      const errMsg = res?.message || 'Could not close Support Debug Trace.';
      state.debugRecorder.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Failed to close Support Debug Trace');
    state.debugRecorder.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.debugRecorder.submitting = false;
    renderDebugBanner();
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.stopSupportDebugTrace = stopSupportDebugTrace;

export function openSupportDebugRecorder() {
  navigateToCard('diagnostics', 'diag-support-debug');
}
window.openSupportDebugRecorder = openSupportDebugRecorder;

export function copySupportRequestId() {
  const reqId = state.debugRecorder?.data?.request_id;
  if (!reqId) return;
  flashCopyButtonFeedback();
  window.copyTextToClipboard(reqId, `📋 Copied Support Request ID (${reqId}) to clipboard!`);
}
window.copySupportRequestId = copySupportRequestId;

export function copySupportDebugReport() {
  const txt = state.debugRecorder?.data?.report_text;
  if (!txt) return;
  flashCopyButtonFeedback();
  window.copyTextToClipboard(txt, '📋 Copied Zero-Exposure Support Report to clipboard!');
}
window.copySupportDebugReport = copySupportDebugReport;

export function downloadSupportDebugReport() {
  const txt = state.debugRecorder?.data?.report_text;
  if (!txt) return;
  const now = new Date();
  const stamp = now.toISOString().slice(0, 10);
  const filename = `wgopilot-support-report-${stamp}.txt`;
  downloadBlobFile(filename, txt + '\n', 'text/plain;charset=utf-8', 200);
  showToast(`💾 Saved ${filename} to your device!`, 'success');
}
window.downloadSupportDebugReport = downloadSupportDebugReport;

export async function runSystemSelfAnalyzer(cardId = 'diag-support-debug') {
  state.debugRecorder.analyzing = true;
  state.debugRecorder.error = '';
  if (cardId) setCardOpen(cardId, true, false);
  if (!state.cardPopup?.active && state.currentRoute === 'diagnostics' && state.routeSection?.diagnostics && state.routeSection.diagnostics !== 'all' && state.routeSection.diagnostics !== 'diag-sec-recorder') {
    state.routeSection.diagnostics = 'all';
  }
  renderContentArea();
  if (!state.cardPopup?.active && cardId) {
    setTimeout(() => document.getElementById(cardId)?.scrollIntoView({ behavior: 'smooth', block: 'start' }), 80);
  }
  showFlightProgressModal('Running 12-Point System Self-Analyzer...', 'Auditing firewall, routing table 100, DNS, MTU & Hardware Vault — please wait...', 0);
  try {
    const res = await callRpc('runSelfAnalyzer');
    if (res && res.status === 'ok') {
      state.debugRecorder.analyzer = res;
      state.debugRecorder.error = '';
      const dbg = await callRpc('getDebugStatus');
      if (dbg && dbg.status === 'ok') state.debugRecorder.data = dbg;
      const iss = Number(res.issues_found ?? res.issues ?? 0);
      showToast(iss === 0 ? '✅ System Self-Analyzer passed all 12 checks! Support Request ID unlocked for 30 minutes.' : `🩺 Self-Analyzer found ${iss} item(s) with user-approvable fixes. Support Request ID unlocked for 30 minutes.`, iss === 0 ? 'success' : 'info');
    } else {
      const errMsg = res?.message || 'Self-Analyzer failed to run.';
      state.debugRecorder.error = errMsg;
      showToast(errMsg, 'error');
    }
  } catch (e) {
    const errMsg = formatUserError(e, 'Self-Analyzer error');
    state.debugRecorder.error = errMsg;
    showToast(errMsg, 'error');
  } finally {
    state.debugRecorder.analyzing = false;
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.runSystemSelfAnalyzer = runSystemSelfAnalyzer;

export async function applySelfAnalyzerFixUI(fixId, cardId = 'diag-support-debug') {
  if (!fixId) return;
  if (fixId === 'open_vault') {
    window.openCardPopup?.('settings-vault');
    return;
  }
  if (fixId === 'open_destinations') {
    window.openCardPopup?.('servers-gate');
    return;
  }
  state.debugRecorder.fixingId = fixId;
  renderContentArea();
  showFlightProgressModal('Applying Auto-Doctor Fix...', 'Executing approved repair & re-verifying 12-point audit — please wait...', 0);
  try {
    const res = await callRpc('applySelfAnalyzerFix', { fix_id: fixId });
    if (res && res.status === 'ok') {
      showToast(`🔧 ${res.message || 'Approved fix applied!'} Re-scanning...`, 'success');
      const scan = await callRpc('runSelfAnalyzer');
      if (scan && scan.status === 'ok') state.debugRecorder.analyzer = scan;
      const dbg = await callRpc('getDebugStatus');
      if (dbg && dbg.status === 'ok') state.debugRecorder.data = dbg;
      await refreshTelemetry({ force: true });
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not apply fix.', 'error');
    }
  } catch (e) {
    showToast(formatUserError(e, 'Fix error'), 'error');
  } finally {
    state.debugRecorder.fixingId = '';
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.applySelfAnalyzerFixUI = applySelfAnalyzerFixUI;

export function toggleSkipReasonCustomInput(fixId) {
  const fidDom = String(fixId || '').replace(/[^a-zA-Z0-9_-]/g, '_');
  const sel = getActiveEl('skip-reason-select-' + fidDom) || getActiveEl('skip-reason-select-' + fixId);
  const wrap = getActiveEl('skip-reason-custom-wrap-' + fidDom) || getActiveEl('skip-reason-custom-wrap-' + fixId);
  if (sel && wrap) {
    wrap.style.display = sel.value === 'custom' ? 'block' : 'none';
  }
}
window.toggleSkipReasonCustomInput = toggleSkipReasonCustomInput;

export function cancelSelfAnalyzerFixUI(fixId) {
  if (!fixId) return;
  const fidDom = String(fixId || '').replace(/[^a-zA-Z0-9_-]/g, '_');
  const panel = getActiveEl('skip-fix-panel-' + fidDom) || getActiveEl('skip-fix-panel-' + fixId);
  if (panel) {
    panel.style.display = 'block';
    panel.style.borderColor = 'var(--status-coral)';
    panel.style.background = 'rgba(239, 68, 68, 0.12)';
  }
  const sel = getActiveEl('skip-reason-select-' + fidDom) || getActiveEl('skip-reason-select-' + fixId);
  if (sel) sel.focus();
  showToast('⚠️ Auto-Doctor fix cancelled. Warning: leaving this item unfixed may continue causing WGOPilot problems. Please save your skip reason below.', 'warning');
}
window.cancelSelfAnalyzerFixUI = cancelSelfAnalyzerFixUI;

export async function skipSelfAnalyzerFixUI(fixId, cardId = 'diag-support-debug') {
  if (!fixId) return;
  const fidDom = String(fixId || '').replace(/[^a-zA-Z0-9_-]/g, '_');
  const sel = getActiveEl('skip-reason-select-' + fidDom) || getActiveEl('skip-reason-select-' + fixId);
  const cust = getActiveEl('skip-reason-custom-' + fidDom) || getActiveEl('skip-reason-custom-' + fixId);
  let reason = sel ? sel.value : 'Preserving my custom router/firewall/MTU settings';
  if (reason === 'custom') {
    reason = (cust?.value || '').trim() || 'Custom user configuration reason';
  }
  state.debugRecorder.skippingId = fixId;
  renderContentArea();
  showFlightProgressModal('Saving Auto-Doctor Skip Reason...', 'Recording skip justification in Support Flight Recorder — please wait...', 0);
  try {
    const res = await callRpc('skipSelfAnalyzerFix', { fix_id: fixId, reason });
    if (res && res.status === 'ok') {
      state.debugRecorder.analyzer = res;
      const dbg = await callRpc('getDebugStatus');
      if (dbg && dbg.status === 'ok') state.debugRecorder.data = dbg;
      showToast('📝 Recorded reason for skipping Auto-Doctor in your local Support Report.', 'success');
    } else if (res?.status !== 'busy') {
      showToast(res?.message || 'Could not record skip reason.', 'error');
    }
  } catch (e) {
    showToast('Skip reason error: ' + e.message, 'error');
  } finally {
    state.debugRecorder.skippingId = '';
    renderContentArea();
    hideFlightProgressModal();
  }
}
window.skipSelfAnalyzerFixUI = skipSelfAnalyzerFixUI;


export function renderAnomalySamplesDrawer(hObj) {
  if (!hObj || typeof hObj !== 'object') return '';
  const linkFlaps = Number(hObj.link_flaps ?? hObj.flaps ?? 0);
  const hsTimeouts = Number(hObj.handshake_timeouts ?? hObj.timeouts ?? hObj.handshake_errors ?? 0);
  const dnsErrors = Number(hObj.dns_errors ?? hObj.dns_failures ?? 0);
  const total = linkFlaps + hsTimeouts + dnsErrors;
  if (total <= 0) return '';

  const groups = [
    { label: 'Tunnel Drops', count: linkFlaps, samples: Array.isArray(hObj.flap_samples) ? hObj.flap_samples : [] },
    { label: 'Handshake Timeouts', count: hsTimeouts, samples: Array.isArray(hObj.hs_to_samples) ? hObj.hs_to_samples : [] },
    { label: 'DNS Lookup Errors', count: dnsErrors, samples: Array.isArray(hObj.dns_err_samples) ? hObj.dns_err_samples : [] }
  ].filter(g => g.count > 0);

  return `
    <details style="margin-top: 8px; padding: 8px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.08); border: 1px solid rgba(245, 158, 11, 0.32);">
      <summary style="cursor: pointer; font-size: 11.5px; font-weight: 700; color: var(--status-amber); user-select: none;">
        🔎 View matching router system log entries (${total} in last 500 syslog lines — isolated events during provider switches are normal)
      </summary>
      <div style="margin-top: 8px; display: flex; flex-direction: column; gap: 8px;">
        ${groups.map(g => `
          <div>
            <div style="font-size: 11px; font-weight: 800; color: var(--text-main); margin-bottom: 4px;">
              🟡 ${escapeHtml(g.label)} (${g.count} match${g.count === 1 ? '' : 'es'}${g.samples.length > 0 && g.count > g.samples.length ? `, showing latest ${g.samples.length}` : ''}):
            </div>
            ${g.samples.length > 0 ? `
              <div style="font-family: var(--font-mono); font-size: 11px; color: var(--text-muted); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 6px 8px; overflow-x: auto; white-space: pre-wrap; word-break: break-word; line-height: 1.45;">${g.samples.map(s => escapeHtml(s)).join('\n')}</div>
            ` : `
              <div class="u-text-xs-muted">Matched in recent router syslog ring buffer (re-run analyzer to refresh log excerpts).</div>
            `}
          </div>
        `).join('')}
      </div>
    </details>
  `;
}

export function renderSupportDebugCard(cardId = 'diag-support-debug', inPopup = false) {
  const isPopup = Boolean(inPopup || (state.cardPopup?.active && state.cardPopup?.renderingPopup && state.cardPopup?.cardId === cardId));
  const dr = state.debugRecorder || {};
  const d = dr.data || {};
  const isActive = !!(d.active || state.status?.debug_active);
  const ramOk = d.ram_ok !== undefined ? !!d.ram_ok : true;
  const ramTotal = Number(state.status?.ram_total_mb || 0);
  const ramPct = Number(state.status?.ram_used_pct ?? state.status?.ram_pct ?? 0);
  const ramFree = state.status?.ram_free_mb !== undefined && state.status?.ram_free_mb !== null
    ? Number(state.status.ram_free_mb)
    : (ramTotal > 0 ? Math.max(0, Math.round(ramTotal * (100 - ramPct) / 100)) : 0);
  const freeKb = Number(d.free_ram_kb || (ramFree > 0 ? ramFree * 1024 : 16384));
  const minKb = Number(d.min_ram_kb || 8192);
  const freeMb = (freeKb / 1024).toFixed(1);
  const dbgReportPath = COCKPIT_DEFAULTS.PATHS?.DEBUG_REPORT || '/tmp/wgopilot_support_report.txt';
  const dbgTracePath = COCKPIT_DEFAULTS.PATHS?.DEBUG_TRACE || '/tmp/wgopilot_debug.trace';
  const reqIdUnlocked = (d.req_id_unlocked !== undefined || d.request_id_unlocked !== undefined)
    ? Boolean(d.req_id_unlocked || d.request_id_unlocked)
    : Boolean(dr.analyzer && (dr.analyzer.req_id_unlocked || dr.analyzer.request_id_unlocked));
  const reqId = d.request_id || dr.analyzer?.request_id || 'LOCKED';
  const remSec = Number(d.req_id_expires_in ?? d.self_analysis_remaining_sec ?? dr.analyzer?.req_id_expires_in ?? dr.analyzer?.expires_in_seconds ?? 0);
  const remMin = Math.max(1, Math.ceil(remSec / 60));
  const analyzerData = dr.analyzer;
  const analyzerRan = !!(d.analyzer_ran || d.self_analysis_ran || analyzerData);
  const analyzerTime = d.analyzer_at || d.self_analysis_time || analyzerData?.analyzed_at || analyzerData?.timestamp || '';
  const adLogText = (analyzerData?.autodoctor_log || d.autodoctor_log || '').trim();
  const open = isPopup || isCardOpen(cardId) || isActive || !!dr.submitting || !!dr.analyzing;

  const statusBadgeHtml = `<span class="${isActive ? 'badge-warn' : (analyzerData ? (Number(analyzerData.issues_found ?? analyzerData.issues ?? 0) === 0 ? 'badge-pass' : 'badge-warn') : 'badge-neutral')}" style="font-size: 10px;${isPopup ? '' : ' margin-left: 6px;'}">${isActive ? '🔴 TRACE RECORDING' : (analyzerData ? `🩺 ANALYZED (${Number(analyzerData.issues_found ?? analyzerData.issues ?? 0)} ISSUE${Number(analyzerData.issues_found ?? analyzerData.issues ?? 0) === 1 ? '' : 'S'})` : '⚪ READY TO SCAN')}</span>`;
  const actionButtonsHtml = `
          <button id="btn-run-self-analyzer" class="hud-toggle-btn" onclick="window.runSystemSelfAnalyzer('${escapeJsAttr(cardId)}')" ${dr.analyzing ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 14px;">
            ${dr.analyzing ? '⏳ Analyzing 12 Controls...' : '🩺 Run Self-Analyzer & Auto-Doctor'}
          </button>
          ${isActive ? `
            <button class="hud-toggle-btn" onclick="window.stopSupportDebugTrace('${escapeJsAttr(cardId)}')" ${dr.submitting ? 'disabled' : ''} style="background: var(--status-coral); color: #ffffff; border-color: var(--status-coral); font-weight: 800; padding: 7px 14px;">
              ${dr.submitting ? '⏳ Closing Report...' : '🛑 Close & Build Local Report'}
            </button>
          ` : ''}
          ${(reqIdUnlocked || (d.has_report && d.report_text)) ? `
            <button class="hud-toggle-btn" onclick="window.openSupportEmailModal()" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.5); background: rgba(16, 185, 129, 0.1); font-weight: 800; padding: 7px 14px;" title="Draft a Support Email with your Router Support Request ID and redacted report pre-populated (Local Email App or Router SMTPS)">
              ✉️ Draft / Send Support Email
            </button>
          ` : ''}
          ${d.has_report && d.report_text ? `
            <button class="hud-toggle-btn" onclick="window.copySupportDebugReport()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 7px 14px;" title="Copies redacted text to your local clipboard only — nothing is transmitted">
              📋 Copy Redacted Report (Local)
            </button>
            <button class="hud-toggle-btn" onclick="window.downloadSupportDebugReport()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 700; padding: 7px 14px;" title="Saves redacted .txt file to your device only">
              💾 Save Redacted Report (.txt)
            </button>
          ` : ''}
          <button class="hud-toggle-btn" onclick="window.openCardPopup('settings-report-cleanup')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; padding: 7px 12px;" title="Configure automatic report retention schedule or clean up diagnostic reports & temp files in /tmp RAM">
            🧹 Report &amp; Temp Cleanup
          </button>
          <button class="hud-toggle-btn" onclick="window.loadSupportDebugStatus('${escapeJsAttr(cardId)}')" ${dr.loading ? 'disabled' : ''} style="padding: 7px 12px; font-weight: 700;">
            ${dr.loading ? '⏳...' : '🔄 Refresh'}
          </button>
  `;

  return `
    <div ${isPopup ? '' : `id="${escapeHtml(cardId)}" `}data-card-id="${escapeHtml(cardId)}" class="card" style="margin-bottom: ${isPopup ? '0' : '24px'}; border: 1.5px solid ${isActive ? 'var(--status-amber)' : (open ? 'var(--accent-cyan)' : 'var(--border-subtle)')};">
      ${isPopup ? `
        <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; padding: 14px 20px 0 20px;">
          ${statusBadgeHtml}
          <div class="u-flex-center-wrap" style="gap: 8px;">${actionButtonsHtml}</div>
        </div>
      ` : renderCardHeader({
        id: cardId,
        icon: '🛠️',
        title: 'System Self-Analyzer &amp; Support Flight Recorder',
        subtitle: 'Check built-in documentation, run the 12-point router self-analyzer &amp; Auto-Doctor locally, or generate a 100% redacted local support report',
        helpTopic: 'diag-support-debug',
        helpTitle: 'Learn about Pre-Support System Self-Analyzer & Support Flight Recorder',
        badgesHtml: statusBadgeHtml,
        open,
        inPopup: false,
        pinCollapseTopRight: true,
        extraRightHtml: actionButtonsHtml
      })}

      ${!open ? '' : `
        <div style="padding: 18px 20px;">
          ${renderInlineToolErrorBanner(dr.error, `window.runSystemSelfAnalyzer('${escapeJsAttr(cardId)}')`, "state.debugRecorder.error=''; window.renderContentArea();", '🔄 Retry Self-Analyzer')}
          <!-- Polite Self-Service & Documentation First Banner + 100% Local Privacy Guarantee -->
          <div style="padding: 14px 16px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1.5px solid rgba(0, 180, 216, 0.38); margin-bottom: 16px; display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap;">
            <div style="flex: 1 1 440px;">
              <div style="font-weight: 800; font-size: 13.5px; color: var(--accent-cyan);">
                📖 Friendly Tip Before Contacting Support: Check the Built-In Docs &amp; Run the 12-Point Self-Analyzer
              </div>
              <div style="font-size: 12px; color: var(--text-main); margin-top: 5px; line-height: 1.55;">
                • <strong>1. Check the Built-In Documentation First:</strong> Most connection, DNS, split-tunnel, and MTU questions can be solved in seconds using the <strong>ℹ️ Help</strong> button in the header above (no page navigation needed).<br>
                • <strong>2. Run the 12-Point System Self-Analyzer &amp; Auto-Doctor:</strong> Previews the exact changes each repair will make so you can <strong>Confirm</strong> or <strong>Cancel</strong>. Every approved repair (or reason a repair was skipped) is logged into your local report.<br>
                • <strong>🔒 100% Local Privacy Guarantee:</strong> WGOPilot <strong>never</strong> transmits reports, logs, or telemetry over the internet automatically. Reports are generated strictly in router RAM with all private keys, tokens, webhooks, MAC addresses, and WAN IPs redacted so you can review every line yourself.
              </div>
            </div>
          </div>

          ${analyzerData && Array.isArray(analyzerData.checks) ? (() => {
            const issCount = Number(analyzerData.issues_found ?? analyzerData.issues ?? 0);
            return `
            <!-- Self-Analyzer Results & User-Approved Fixes -->
            <div class="card" style="padding: 14px 16px; margin-bottom: 16px; background: var(--bg-surface-recessed); border: 1px solid ${issCount === 0 ? 'var(--status-emerald)' : 'var(--status-amber)'};">
              <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; margin-bottom: 12px;">
                <div>
                  <span style="font-size: 13.5px; font-weight: 800; color: ${issCount === 0 ? 'var(--status-emerald)' : 'var(--status-amber)'};">
                    ${issCount === 0 ? `✅ All ${analyzerData.checks.length} Hardware, Clock &amp; Routing Checks Passed` : `⚠️ ${issCount} Issue${issCount === 1 ? '' : 's'} Detected — Review Proposed Fix Below to Confirm or Cancel`}
                  </span>
                  <span style="font-size: 11.5px; color: var(--text-muted); margin-left: 8px; font-family: var(--font-mono);">
                    Analyzed: ${escapeHtml(analyzerTime || 'Just now')}
                  </span>
                </div>
                <div class="u-flex-center-wrap">
                  <button type="button" class="hud-toggle-btn" onclick="window.copySelfAnalyzerSummary()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 11.5px; padding: 4px 10px;" title="Copy a compact plain-text summary of all 12 self-analyzer checks to your clipboard">
                    📋 Copy 12-Point Summary
                  </button>
                  <span class="badge-neutral" style="font-size: 10.5px;">🔒 Previews What Will Change • Included in Local Report</span>
                </div>
              </div>
              ${(() => {
                const uci = state.uciChecklist || {};
                const hObj = analyzerData.anomalies || analyzerData.heuristics || analyzerData.counters || uci.anomalies || uci.heuristics || uci.counters || uci.log_heuristics || uci;
                const linkFlaps = Number(hObj.link_flaps ?? hObj.flaps ?? 0);
                const hsTimeouts = Number(hObj.handshake_timeouts ?? hObj.timeouts ?? hObj.handshake_errors ?? 0);
                const dnsErrors = Number(hObj.dns_errors ?? hObj.dns_failures ?? 0);
                return `
                  <div style="display: flex; gap: 8px; flex-wrap: wrap; margin-bottom: 12px; padding: 8px 12px; background: var(--bg-surface-subtle); border-radius: var(--radius-sm); border: 1px solid var(--border-subtle); align-items: center; justify-content: space-between;">
                    <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; display: flex; align-items: center; gap: 6px;">
                      <span>📊</span> Connection Stability Counters (System Log):
                    </div>
                    <div style="display: flex; gap: 14px; flex-wrap: wrap; align-items: center;">
                      <span class="u-text-115-muted">Tunnel Drops: <strong style="color: ${linkFlaps === 0 ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-family: var(--font-mono);">${linkFlaps === 0 ? '🟢 0' : `🟡 ${linkFlaps}`}</strong></span>
                      <span class="u-text-115-muted">Handshake Timeouts: <strong style="color: ${hsTimeouts === 0 ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-family: var(--font-mono);">${hsTimeouts === 0 ? '🟢 0' : `🟡 ${hsTimeouts}`}</strong></span>
                      <span class="u-text-115-muted">DNS Lookup Errors: <strong style="color: ${dnsErrors === 0 ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-family: var(--font-mono);">${dnsErrors === 0 ? '🟢 0' : `🟡 ${dnsErrors}`}</strong></span>
                    </div>
                  </div>
                  ${renderAnomalySamplesDrawer(hObj)}
                `;
              })()}
              <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(310px, 1fr)); gap: 10px;">
                ${analyzerData.checks.map(chk => {
                  const stLow = String(chk.status || '').toLowerCase();
                  const isPass = stLow === 'ok' || stLow === 'pass';
                  const isFail = stLow === 'fail' || stLow === 'error';
                  const badgeColor = isPass ? 'var(--status-emerald)' : (isFail ? 'var(--status-coral)' : 'var(--status-amber)');
                  const chkTitle = chk.name || chk.title || 'Check';
                  const chkDetail = chk.detail || chk.finding || '';
                  const chkAdvice = chk.advice || chk.solution || '';
                  const chkPreview = chk.fix_preview || 'Applies safe automated remediation for this check.';
                  const isNavOnlyFix = chk.fix_id === 'open_vault' || chk.fix_id === 'open_destinations';
                  const canFix = !isPass && Boolean(chk.fix_id) && !isNavOnlyFix;
                  const fidSafe = escapeHtml(chk.fix_id || '');
                  const fidJs = escapeJsAttr(chk.fix_id || '');
                  const fidDom = String(chk.fix_id || '').replace(/[^a-zA-Z0-9_-]/g, '_');
                  const alreadyLoggedSkip = canFix && adLogText.includes('[' + chk.fix_id + ']') && adLogText.includes('SKIPPED_BY_USER');
                  return `
                    <div style="padding: 10px 12px; border-radius: var(--radius-sm); background: var(--bg-surface-subtle); border: 1px solid ${isPass ? 'rgba(16, 185, 129, 0.28)' : (isFail ? 'rgba(239, 68, 68, 0.45)' : 'rgba(245, 158, 11, 0.45)')}; display: flex; flex-direction: column; justify-content: space-between; gap: 8px;">
                      <div>
                        <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px;">
                          <strong style="font-size: 12.5px; color: var(--text-main);">${escapeHtml(chkTitle)}</strong>
                          <span style="font-size: 10.5px; font-weight: 800; color: ${badgeColor}; font-family: var(--font-mono);">${isPass ? 'PASS' : escapeHtml(String(chk.status || 'WARN').toUpperCase())}</span>
                        </div>
                        <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 4px; line-height: 1.4;">${escapeHtml(chkDetail)}</div>
                        ${!isPass && chkAdvice ? `
                          <div style="font-size: 11px; color: var(--accent-cyan); margin-top: 5px; line-height: 1.4;">
                            💡 <strong>Recommendation:</strong> ${escapeHtml(chkAdvice)}
                          </div>
                        ` : ''}
                        ${!isPass ? `
                          <div style="display: flex; gap: 6px; flex-wrap: wrap; margin-top: 6px;">
                            ${(chk.fix_id === 'open_vault' || /vault|private_key/i.test(chk.fix_id || chkTitle)) ? `
                              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-vault')" style="color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700; font-size: 11px; padding: 4px 10px;">🔑 Open Hardware Vault</button>
                            ` : ''}
                            ${(chk.fix_id === 'open_destinations' || /destination|endpoint/i.test(chk.fix_id || chkTitle)) ? `
                              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('servers-gate')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 11px; padding: 4px 10px;">✈️ Open Gateways &amp; Destinations</button>
                            ` : ''}
                            ${(chk.fix_id === 'open_network' || /mtu|subnet|network/i.test(chk.fix_id || chkTitle)) ? `
                              <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network')" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; font-size: 11px; padding: 4px 10px;">📐 Open Network &amp; Tuning</button>
                            ` : ''}
                          </div>
                        ` : ''}
                      </div>
                      ${canFix ? `
                        <div style="margin-top: 6px; padding-top: 8px; border-top: 1px dashed rgba(255,255,255,0.12); display: flex; flex-direction: column; gap: 8px;">
                          <div style="background: rgba(0, 180, 216, 0.07); border-left: 2.5px solid var(--accent-cyan); padding: 6px 9px; border-radius: var(--radius-sm); font-size: 11px; color: var(--text-main); line-height: 1.4;">
                            📋 <strong>What Auto-Doctor Will Fix:</strong> ${escapeHtml(chkPreview)}
                          </div>
                          <div class="u-flex-gap6-wrap">
                            <button class="hud-toggle-btn" onclick="window.applySelfAnalyzerFixUI('${fidJs}', '${escapeJsAttr(cardId)}')" ${dr.fixingId === chk.fix_id ? 'disabled' : ''} style="flex: 1 1 180px; justify-content: center; background: rgba(16, 185, 129, 0.16); border-color: var(--status-emerald); color: var(--status-emerald); font-weight: 800; font-size: 11.5px; padding: 6px 10px;">
                              ${dr.fixingId === chk.fix_id ? '⏳ Applying & Verifying Fix...' : `🔧 Confirm: ${escapeHtml(chk.fix_label || 'Apply Fix')}`}
                            </button>
                            <button class="hud-toggle-btn" onclick="window.cancelSelfAnalyzerFixUI('${fidJs}')" style="justify-content: center; border-color: rgba(245, 158, 11, 0.5); color: var(--status-amber); font-weight: 700; font-size: 11px; padding: 6px 10px;" title="Cancel this auto-fix and record why">
                              ✖ Cancel / Skip Fix
                            </button>
                          </div>
                          <div id="skip-fix-panel-${fidDom}" style="background: rgba(245, 158, 11, 0.08); padding: 8px 10px; border-radius: var(--radius-sm); border: 1px solid rgba(245, 158, 11, 0.35);">
                            <div style="font-size: 10.5px; font-weight: 800; color: var(--status-amber); margin-bottom: 4px; line-height: 1.35;">
                              ⚠️ Warning: Failure to fix this item may continue causing WGOPilot™ problems.
                            </div>
                            <div style="font-size: 10.5px; color: var(--text-muted); margin-bottom: 5px; line-height: 1.35;">
                              💬 <strong>Choosing not to run Auto-Doctor?</strong> Select a brief reason below so Support has context:
                            </div>
                            <div style="display: flex; gap: 6px; flex-wrap: wrap; align-items: center;">
                              <select id="skip-reason-select-${fidDom}" class="cockpit-select" onchange="window.toggleSkipReasonCustomInput('${fidJs}')" style="flex: 1 1 170px; font-size: 11px; padding: 4px 8px;">
                                <option value="Preserving my custom router/firewall/MTU settings">Preserving my custom router/MTU/firewall settings</option>
                                <option value="Already ran Auto-Doctor earlier and the issue returned">Already ran Auto-Doctor earlier and issue returned</option>
                                <option value="Unsure how this fix affects other router services">Unsure how this fix affects other router services</option>
                                <option value="custom">Other reason (type brief note)...</option>
                              </select>
                              <button class="hud-toggle-btn" onclick="window.skipSelfAnalyzerFixUI('${fidJs}', '${escapeJsAttr(cardId)}')" ${dr.skippingId === chk.fix_id ? 'disabled' : ''} style="font-size: 11px; font-weight: 700; padding: 4px 10px; color: ${alreadyLoggedSkip ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; border-color: rgba(0, 180, 216, 0.4);">
                                ${dr.skippingId === chk.fix_id ? '⏳...' : (alreadyLoggedSkip ? '✓ Reason Saved' : '📝 Save Reason')}
                              </button>
                            </div>
                            <div id="skip-reason-custom-wrap-${fidDom}" style="display: none; margin-top: 6px;">
                              <input type="text" id="skip-reason-custom-${fidDom}" class="cockpit-input" placeholder="Brief note for Support (e.g. using custom DNS/MTU for ISP)..." style="width: 100%; font-size: 11px; padding: 5px 8px;">
                            </div>
                          </div>
                        </div>
                      ` : ''}
                    </div>
                  `;
                }).join('')}
              </div>
              ${adLogText ? `
                <div style="margin-top: 12px; padding-top: 10px; border-top: 1px solid var(--border-subtle);">
                  <div style="font-size: 10.5px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 800; margin-bottom: 5px;">
                    🩺 Redacted Auto-Doctor Repair, Failure &amp; Skip Log (Embedded in Local Support Report)
                  </div>
                  <pre style="background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 8px 10px; font-family: var(--font-mono); font-size: 11px; color: var(--text-main); max-height: 140px; overflow-y: auto; line-height: 1.45; margin: 0;">${escapeHtml(adLogText)}</pre>
                </div>
              ` : ''}
            </div>
          `;
          })() : ''}
          <!-- 3-Column Status & Pre-Flight RAM Bar -->
          <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px; margin-bottom: 16px;">
            <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center; gap: 10px;">
              <div>
                <div class="u-label-caps-xs">Router Support Request ID</div>
                ${reqIdUnlocked ? `
                  <div style="font-size: 15px; font-weight: 800; color: var(--accent-cyan); font-family: var(--font-mono); margin-top: 4px;">${escapeHtml(reqId)}</div>
                  <div style="font-size: 11px; color: var(--status-emerald); margin-top: 2px;">🔓 Unlocked (${remMin}m remaining) — share with Support</div>
                ` : `
                  <div style="font-size: 13px; font-weight: 800; color: var(--status-amber); font-family: var(--font-mono); margin-top: 4px;">🔒 Hidden Until Self-Analyzer Runs</div>
                  <div class="u-text-xs-muted">
                    ${analyzerRan ? `Expired (last run: ${escapeHtml(analyzerTime || 'earlier')}) — click Run Self-Analyzer` : 'Click "🩺 Run Self-Analyzer" above to reveal ID'}
                  </div>
                `}
              </div>
              ${reqIdUnlocked ? `
                <div style="display: flex; flex-direction: column; gap: 5px;">
                  <button class="hud-toggle-btn" onclick="window.copySupportRequestId()" style="padding: 4px 10px; font-size: 11px; font-weight: 700;" title="Copy Support Request ID">
                    📋 Copy ID
                  </button>
                  <button class="hud-toggle-btn" onclick="window.openSupportEmailModal()" style="padding: 4px 10px; font-size: 11px; font-weight: 800; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);" title="Open Support Email Composer with this Request ID pre-filled">
                    ✉️ Email ID
                  </button>
                </div>
              ` : `
                <button class="hud-toggle-btn" onclick="window.runSystemSelfAnalyzer('${escapeJsAttr(cardId)}')" ${dr.analyzing ? 'disabled' : ''} style="padding: 5px 10px; font-size: 11px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);">
                  🩺 Unlock ID
                </button>
              `}
            </div>

            <div class="card u-subpanel-recessed" >
              <div class="u-label-caps-xs">Pre-Flight RAM Safety Check</div>
              <div style="font-size: 14px; font-weight: 800; color: ${ramOk ? 'var(--status-emerald)' : 'var(--status-coral)'}; font-family: var(--font-mono); margin-top: 4px;">
                ${ramOk ? `🟢 ${freeMb} MB Free in /tmp` : `🔒 ${freeMb} MB Free (&lt; 8 MB Min)`}
              </div>
              <div class="u-text-xs-muted">
                ${ramOk ? `Sufficient RAM (&ge; ${(minKb / 1024).toFixed(0)} MB required)` : 'Insufficient free RAM — Recorder locked'}
              </div>
            </div>

            <div class="card u-subpanel-recessed" >
              <div class="u-label-caps-xs">Report Audit Timestamps</div>
              <div style="font-size: 12.5px; font-weight: 800; color: ${analyzerRan ? 'var(--status-emerald)' : 'var(--text-muted)'}; margin-top: 4px;">
                ${analyzerRan ? `🩺 Analyzed: ${escapeHtml(analyzerTime)}` : '⚪ Self-Analyzer Not Yet Run'}
              </div>
              <div class="u-text-xs-muted">
                Both Self-Analyzer &amp; Report Created timestamps are embedded in your report
              </div>
            </div>
          </div>

          ${!ramOk && !isActive ? `
            <!-- Low RAM Lockout Warning & Greyed-Out Controls -->
            <div style="padding: 14px 16px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral); margin-bottom: 14px;">
              <div style="font-weight: 800; font-size: 13.5px; color: var(--status-coral);">
                🔒 Support Flight Recorder Locked — Insufficient Router Memory (${freeKb} KB available in /tmp)
              </div>
              <div style="font-size: 12px; color: var(--text-main); margin-top: 4px;">
                Your router currently has less than <strong>8 MB (${minKb} KB)</strong> of free RAM in <code>/tmp</code>. To protect your router from out-of-memory crashes, Debug Trace recording is greyed out and locked until memory is freed.
              </div>
            </div>
            <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: center; padding: 14px 16px; background: var(--bg-surface-recessed); border-radius: var(--radius-sm); border: 1px dashed var(--border-subtle); opacity: 0.45; cursor: not-allowed; user-select: none;">
              <input type="text" class="cockpit-input" disabled placeholder="🔒 Locked: Insufficient Router RAM (< 8 MB free)" style="flex: 1 1 240px; font-family: var(--font-mono); font-size: 13px; cursor: not-allowed;">
              <button class="hud-toggle-btn" disabled style="cursor: not-allowed; font-weight: 800; padding: 9px 18px;">
                🔒 Unlock &amp; Start Debug Trace (Locked)
              </button>
            </div>
          ` : (isActive ? `
            <!-- Active Debug Trace Session Controls & Live Breadcrumb Stream -->
            <div style="padding: 14px 18px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1.5px solid var(--status-amber); margin-bottom: 16px; display: flex; justify-content: space-between; align-items: center; gap: 14px; flex-wrap: wrap;">
              <div>
                <div style="font-weight: 800; font-size: 14px; color: var(--status-amber);">
                  🛠️ Debug Trace Recording in Progress (Started: ${escapeHtml(d.started_at || 'Now')} • ${Number(d.trace_lines || 0)} events logged)
                </div>
                <div style="font-size: 12px; color: var(--text-main); margin-top: 4px; line-height: 1.45;">
                  1. <strong>Reproduce the issue now</strong> in the Web Cockpit or CLI while the Flight Recorder &amp; Live Backend Sentinel monitor router state in RAM (<code>/tmp</code> — zero flash wear).<br>
                  2. Click <strong>"🛑 Close Report &amp; Turn Debugging OFF"</strong> when done to merge the backend anomaly log into your sanitized report, delete temporary trace files, and retire this one-time key.
                </div>
              </div>
              <button class="hud-toggle-btn btn-danger-solid" onclick="window.stopSupportDebugTrace('${escapeJsAttr(cardId)}')" ${dr.submitting ? 'disabled' : ''} style="padding: 10px 20px; font-size: 13px;">
                ${dr.submitting ? '⏳ Building Report & Retiring Key...' : '🛑 Close Report & Turn Debugging OFF'}
              </button>
            </div>

            <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 6px;">
              Live Execution Path Breadcrumbs (<code>${escapeHtml(dbgTracePath)}</code> • Last 30 Events)
            </div>
            <pre style="background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 12px 14px; font-family: var(--font-mono); font-size: 11.5px; color: var(--accent-cyan); max-height: 260px; overflow-y: auto; line-height: 1.5; margin: 0 0 16px 0;">${escapeHtml(d.trace_preview || 'Awaiting actions...')}</pre>
          ` : (d.permanent_unlock ? `
            <!-- Permanently Unlocked 1-Click Start Debug Trace -->
            <div style="display: flex; gap: 12px; flex-wrap: wrap; align-items: center; justify-content: space-between; padding: 14px 16px; background: rgba(16, 185, 129, 0.08); border-radius: var(--radius-sm); border: 1px solid rgba(16, 185, 129, 0.45); margin-bottom: ${d.has_report ? '16px' : '0'};">
              <div style="flex: 1 1 260px;">
                <div style="font-size: 12.5px; font-weight: 800; color: var(--status-emerald);">
                  🔓 Flight Recorder Permanently Unlocked on This Router (No Code Needed)
                </div>
                <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 2px; line-height: 1.45;">
                  <strong>ℹ️ Only Needed for Reproducible Issues:</strong> Starting a live Debug Trace &amp; RAM Backend Monitor (<code>/tmp</code>) is only useful when you can actively recreate the problem while recording (and automatically runs the 12-Point Self-Analyzer if needed). The 8 MB Free RAM safety lock and 30-minute auto-shutoff remain active.
                </div>
              </div>
              <button class="hud-toggle-btn btn-success-solid" onclick="window.startSupportDebugTrace('${escapeJsAttr(cardId)}', true)" ${dr.submitting ? 'disabled' : ''} style="padding: 9px 18px; font-size: 12.5px;">
                ${dr.submitting ? '⏳ Starting Trace...' : '🛠️ Start Debug Trace (Unlocked)'}
              </button>
            </div>
          ` : `
            <!-- Unlock & Start Debug Trace Form (Always Unlocked so delayed WGP emails work immediately) -->
            <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: center; padding: 14px 16px; background: rgba(0, 180, 216, 0.06); border-radius: var(--radius-sm); border: 1px dashed rgba(0, 180, 216, 0.4); margin-bottom: ${d.has_report ? '16px' : '0'};">
              <div style="flex: 1 1 240px;">
                <div style="font-size: 12.5px; font-weight: 800; color: var(--text-main);">
                  🔓 Enter One-Time Support Unlock Code (Only for Issues That Can Be Recreated)
                </div>
                <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 2px; line-height: 1.45;">
                  <strong>ℹ️ Only Needed for Reproducible Issues:</strong> Starting a live Debug Trace &amp; RAM Backend Monitor (<code>/tmp</code>) is only useful when you can actively recreate the problem while recording. For current configuration or connection issues, running the <strong>🩺 Self-Analyzer</strong> above already builds your complete Support Report. Enter your <code>WGO-XXXX-XXXX</code> code from Support below:
                </div>
              </div>
              <input type="text" id="support-debug-code-input" class="cockpit-input" placeholder="WGO-XXXX-XXXX" style="width: 210px; font-family: var(--font-mono); font-size: 13.5px; font-weight: 700; text-transform: uppercase; padding: 8px 12px;">
              <button class="hud-toggle-btn btn-primary" onclick="window.startSupportDebugTrace('${escapeJsAttr(cardId)}')" ${dr.submitting ? 'disabled' : ''} style="padding: 9px 18px; font-size: 12.5px;">
                ${dr.submitting ? '⏳ Verifying Key...' : '🔓 Unlock & Start Debug Trace'}
              </button>
            </div>
          `))}

          ${d.has_report && d.report_text ? `
            <div style="margin-top: 14px;">
              <div style="padding: 8px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.1); border-left: 3px solid var(--status-amber); margin-bottom: 10px; font-size: 11.5px; color: var(--text-main); line-height: 1.45;">
                <strong style="color: var(--status-amber);">✉️ Emailing the Bot?</strong> When using <strong>Draft / Send Support Email</strong>, keep the pre-filled <code style="color: var(--accent-cyan); font-weight: 700;">REQ-XXXX-XXXX</code> ID in the <strong>Subject line</strong>. The Automated Bot checks the <strong>Subject line first</strong> before falling back to the email body (and rejects emails that lack a <code>REQ-XXXX-XXXX</code> ID).
              </div>
              <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; margin-bottom: 8px;">
                <div style="font-size: 11.5px; text-transform: uppercase; color: var(--status-emerald); font-weight: 800; letter-spacing: 0.4px;">
                  ✅ Sanitized Support Flight Recorder Report Ready (<code>${escapeHtml(dbgReportPath)}</code>)
                </div>
                <div class="u-flex-wrap-gap8">
                  <button class="hud-toggle-btn btn-success-solid" onclick="window.openSupportEmailModal()" style="padding: 6px 14px; font-size: 12px;" title="Draft or send Support Email with Request ID and this redacted report pre-populated">
                    ✉️ Draft / Send Support Email (ID Pre-Filled)
                  </button>
                  <button class="hud-toggle-btn btn-primary" onclick="window.copySupportDebugReport()" style="padding: 6px 14px; font-size: 12px;" title="Copies redacted report to your local clipboard only — nothing is sent automatically">
                    📋 Copy Redacted Report (Local Clipboard)
                  </button>
                  <button class="hud-toggle-btn btn-save-setting" onclick="window.downloadSupportDebugReport()" style="padding: 6px 14px; font-size: 12px;" title="Saves redacted .txt file locally to your device">
                    💾 Save Redacted Report (.txt)
                  </button>
                </div>
              </div>
              <pre style="background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 14px; font-family: var(--font-mono); font-size: 11.5px; color: var(--text-main); ${isPopup ? 'overflow-x: auto;' : 'max-height: 420px; overflow-y: auto;'} line-height: 1.5; margin: 0;">${escapeHtml(d.report_text)}</pre>
            </div>
          ` : ''}
        </div>
      `}
    </div>
  `;
}


window.renderWorkloadOptimizerCard = renderWorkloadOptimizerCard;
window.renderDeviceInspectorPanel = renderDeviceInspectorPanel;
window.renderBottleneckCard = renderBottleneckCard;
window.renderMtuProbeCard = renderMtuProbeCard;
window.renderDnsRaceCard = renderDnsRaceCard;
window.renderHealthCard = renderHealthCard;
export function copySelfAnalyzerSummary() {
  const analyzerData = state.debugRecorder?.analyzer || state.debugRecorder?.data?.self_analyzer;
  const checks = Array.isArray(analyzerData?.checks) ? analyzerData.checks : [];
  if (checks.length === 0) {
    showToast('Run the 12-Point Self-Analyzer first to copy a summary.', 'warning');
    return;
  }
  const issCount = Number(analyzerData.issues_found ?? analyzerData.issues ?? 0);
  const analyzedAt = analyzerData.analyzed_at || state.debugRecorder?.analyzerTime || '';
  const lines = [
    '======================================================================',
    `WGOPilot™ 12-Point Pre-Support Self-Analyzer Summary (${issCount === 0 ? 'ALL PASSED' : issCount + ' ISSUE(S)'})`,
    `${analyzedAt ? `Analyzed: ${analyzedAt} | ` : ''}Copied: ${new Date().toLocaleString()}`,
    '======================================================================'
  ];
  checks.forEach((chk, i) => {
    const st = String(chk.status || 'OK').toUpperCase();
    const title = chk.name || chk.title || `Check #${i + 1}`;
    const detail = chk.detail || chk.finding || '';
    lines.push(`[${st}] ${String(i + 1).padStart(2, '0')}. ${title} — ${detail}`);
    if (st !== 'OK' && st !== 'PASS' && (chk.advice || chk.solution)) {
      lines.push(`       ↳ Fix: ${chk.advice || chk.solution}`);
    }
  });
  lines.push('======================================================================');
  window.copyTextToClipboard(lines.join('\r\n'), '📋 Copied 12-Point Self-Analyzer Summary to clipboard!');
}
window.copySelfAnalyzerSummary = copySelfAnalyzerSummary;
window.renderSupportDebugCard = renderSupportDebugCard;
