import { ubus, callAsyncRpc } from './api.js';
import { state, escapeHtml } from './state.js';
import { CARD_POPUP_META } from './catalogs.js';

const getActiveEl = (...args) => window.getActiveEl(...args);
const closeClientModal = (...args) => window.closeClientModal(...args);
const closeStaticModal = (...args) => window.closeStaticModal(...args);

// ==============================================================================
// WGOPilot™ — Dialogs, Toasts, Secret Reveal & Clipboard Security Guards (ui_dialogs.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

export function isUserEditingOrBusy() {
  const act = document.activeElement;
  if (act && ['INPUT', 'TEXTAREA', 'SELECT'].includes(act.tagName)) {
    return true;
  }
  const dirtyInputs = document.querySelectorAll('#content-area input, #content-area textarea');
  for (const el of dirtyInputs) {
    if (!['checkbox', 'radio', 'hidden', 'button', 'submit', 'file', 'range'].includes(el.type) && el.id !== 'global-cmd-search' && el.offsetParent !== null && el.value !== el.defaultValue) {
      return true;
    }
  }
  if (document.getElementById('fullpage-unsaved-bar') || document.querySelector('#content-area .input-unsaved')) return true;
  if (
    state.helpModal ||
    state.staticModal ||
    state.clientModal ||
    state.viewConfigModal ||
    state.manualCityPicker ||
    state.themeModal ||
    state.i18n?.modalOpen ||
    state.interfaceSearchModal ||
    state.supportEmailModal?.open ||
    state.smtpVaultModal?.open ||
    state.cardPopup?.active ||
    state.quickSetupModal?.active ||
    state.allClientsQrModal?.open ||
    state.glossaryTermModal?.open ||
    state.pauseVpnModal?.open ||
    state.logbookQuickModal?.open ||
    state.connectionRecoveryModal ||
    Boolean(document.getElementById('cockpit-dialog-backdrop')) ||
    Boolean(document.querySelector('[id^="wgopilot-"][id$="-modal"]'))
  ) {
    return true;
  }
  if (
    state.speedtest?.running ||
    state.bottleneck?.running ||
    state.mtuProbe?.running ||
    state.dnsRace?.running ||
    state.leakTest?.running ||
    state.repairWizard?.running ||
    state.domainTest?.running ||
    state.workloadOptimizer?.applying ||
    state.workloadOptimizer?.loading ||
    state.deviceInspector?.loading ||
    state.healthCard?.loading ||
    state.debugRecorder?.submitting
  ) {
    return true;
  }
  return false;
}

// Unified RPC helper wrapping ubus.call('wgopilot', ...)
export async function callRpc(method, args = {}, maxRetries = 3) {
  return ubus.call('wgopilot', method, args, maxRetries);
}
window.callRpc = callRpc;
export { callAsyncRpc };

// ---------------------------------------------------------------------------
// Center-Screen Flight Operation & Configuration Progress Modal ("Please Wait")
// ---------------------------------------------------------------------------
let _flightModalTimer = null;
let _flightSafetyTimer = null;
let _flightLockDepth = 0;

export function showFlightProgressModal(
  title = 'Applying Configuration Changes...',
  subtext = 'Updating router settings & verifying protections — please wait...',
  delayMs = 0,
  opts = {}
) {
  const curScrollY = window.scrollY || window.pageYOffset || document.documentElement?.scrollTop || 0;
  if (curScrollY > 0) {
    state._preserveScrollY = curScrollY;
  } else if ((state._lastUserScrollY || 0) > 0 && !state._preserveScrollY) {
    state._preserveScrollY = state._lastUserScrollY;
  }
  const curPopupTop = document.querySelector('.card-popup-body')?.scrollTop || 0;
  if (curPopupTop > 0) {
    state._preservePopupScrollTop = curPopupTop;
  }
  state.flightOpActive = true;
  state._isRouteLoadingModal = Boolean(opts?.isRouteLoad);
  state._isPopupLoadingModal = Boolean(opts?.isPopupLoad);
  state._isPopupClosingModal = Boolean(opts?.isPopupClose);
  if (_flightModalTimer) {
    clearTimeout(_flightModalTimer);
    _flightModalTimer = null;
  }
  if (_flightSafetyTimer) {
    clearTimeout(_flightSafetyTimer);
  }
  _flightSafetyTimer = setTimeout(() => {
    _flightLockDepth = 0;
    hideFlightProgressModal(true);
  }, 30000);

  const renderModal = () => {
    if (!state.flightOpActive) return;
    let backdrop = document.getElementById('flight-progress-backdrop');
    if (!backdrop) {
      backdrop = document.createElement('div');
      backdrop.id = 'flight-progress-backdrop';
      backdrop.className = 'flight-progress-backdrop';
      backdrop.innerHTML = `
        <div class="flight-progress-modal" role="status" aria-live="polite">
          <div class="flight-progress-spinner"></div>
          <div id="flight-progress-title" class="flight-progress-title"></div>
          <div id="flight-progress-sub" class="flight-progress-sub"></div>
          <div class="flight-progress-bar-track">
            <div class="flight-progress-bar-fill"></div>
          </div>
        </div>
      `;
      document.body.appendChild(backdrop);
    }
    const tEl = document.getElementById('flight-progress-title');
    const sEl = document.getElementById('flight-progress-sub');
    if (tEl) tEl.textContent = title;
    if (sEl) sEl.textContent = subtext;
  };
  if (delayMs > 0 && !document.getElementById('flight-progress-backdrop')) {
    _flightModalTimer = setTimeout(renderModal, delayMs);
  } else {
    renderModal();
  }
}
window.showFlightProgressModal = showFlightProgressModal;

export function hideFlightProgressModal(force = false) {
  if (force) {
    _flightLockDepth = 0;
  }
  if (_flightLockDepth > 0) {
    return;
  }
  state.flightOpActive = false;
  state._isRouteLoadingModal = false;
  state._isPopupLoadingModal = false;
  state._isPopupClosingModal = false;
  if (_flightModalTimer) {
    clearTimeout(_flightModalTimer);
    _flightModalTimer = null;
  }
  if (_flightSafetyTimer) {
    clearTimeout(_flightSafetyTimer);
    _flightSafetyTimer = null;
  }
  document.getElementById('flight-progress-backdrop')?.remove();
  const savedY = state._preserveScrollY || state._lastUserScrollY || 0;
  if (savedY > 0 && (window.scrollY || window.pageYOffset || 0) < savedY) {
    window.scrollTo(0, savedY);
  }
}
window.hideFlightProgressModal = hideFlightProgressModal;

// Page-Ready Signal: called as soon as renderContentArea() finishes painting a route whose data is ready
export function notifyPageRenderComplete() {
  if (state._isRouteLoadingModal && _flightLockDepth === 0) {
    hideFlightProgressModal();
  }
}
window.notifyPageRenderComplete = notifyPageRenderComplete;

// Popup-Ready Signal: called as soon as a Popup Card or Popup Help modal finishes painting in DOM
export function notifyPopupRenderComplete() {
  if (state._isPopupLoadingModal) {
    _flightLockDepth = 0;
    hideFlightProgressModal(true);
  }
}
window.notifyPopupRenderComplete = notifyPopupRenderComplete;

// Popup-Closed Signal: called as soon as a Popup Card or Popup Help modal is removed from DOM
export function notifyPopupClosedComplete() {
  if (state._isPopupClosingModal) {
    _flightLockDepth = 0;
    hideFlightProgressModal(true);
  }
}
window.notifyPopupClosedComplete = notifyPopupClosedComplete;

// Format Bytes helper

export function formatUserError(err, fallback = 'Operation failed') {
  console.warn('[WGOPilot]', err);
  const raw = typeof err === 'string' ? err : (err?.message || err?.error || '');
  const name = (err && typeof err === 'object' && err.name) ? String(err.name) : '';
  if (name === 'AbortError' || name === 'TimeoutError') {
    return `${fallback}: The router took too long to respond. Please check connectivity and try again.`;
  }
  if (/failed to fetch|networkerror|load failed|network request failed/i.test(raw)) {
    return `${fallback}: Could not reach the router. Check your network connection or refresh the page.`;
  }
  if (/unexpected token|json\.parse|invalid json|syntaxerror/i.test(`${name} ${raw}`)) {
    return `${fallback}: Received an unexpected response from the router. Please try again.`;
  }
  return raw ? `${fallback}: ${raw}` : fallback;
}
window.formatUserError = formatUserError;

export function downloadBlobFile(filename, data, mime = 'text/plain;charset=utf-8', revokeDelayMs = 500) {
  const blob = data instanceof Blob ? data : new Blob([data], { type: mime });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  setTimeout(() => {
    try { a.remove(); } catch (_) {}
    try { URL.revokeObjectURL(url); } catch (_) {}
  }, Math.max(1000, Number(revokeDelayMs) || 0));
}
window.downloadBlobFile = downloadBlobFile;

export function showToast(message, type = 'info') {
  let container = document.getElementById('toast-container');
  if (!container) {
    container = document.createElement('div');
    container.id = 'toast-container';
    document.body.appendChild(container);
  }

  const icons = {
    error: '🚨',
    success: '🎉',
    warning: '⚠️',
    info: 'ℹ️'
  };

  const safeType = ['error', 'success', 'warning', 'info'].includes(type) ? type : 'info';
  const msgText = String(message ?? '');

  const dismissMs = safeType === 'error' ? 10000 : (safeType === 'warning' ? 7000 : 5000);
  const scheduleDismiss = (el) => {
    if (el._dismissTimer) clearTimeout(el._dismissTimer);
    if (el._removeTimer) clearTimeout(el._removeTimer);
    el._dismissTimer = setTimeout(() => {
      el.classList?.add?.('toast-leaving');
      el._removeTimer = setTimeout(() => el.remove?.(), 350);
    }, dismissMs);
  };

  // Deduplicate identical active toasts: pulse & refresh dismiss timer instead of stacking
  const existing = typeof container.querySelectorAll === 'function'
    ? Array.from(container.querySelectorAll('.toast:not(.toast-leaving)')).find(
        el => el.dataset?.toastType === safeType && el.dataset?.toastMsg === msgText
      )
    : null;
  if (existing) {
    if (existing._dismissTimer) clearTimeout(existing._dismissTimer);
    if (existing._removeTimer) clearTimeout(existing._removeTimer);
    if (existing.style) {
      existing.style.animation = 'none';
      void existing.offsetWidth;
      existing.style.animation = 'toastSlideIn 0.2s cubic-bezier(0.16, 1, 0.3, 1) forwards';
    }
    scheduleDismiss(existing);
    return;
  }

  const toast = document.createElement('div');
  toast.className = `toast toast-${safeType}`;
  if (toast.dataset) {
    toast.dataset.toastType = safeType;
    toast.dataset.toastMsg = msgText;
  }
  toast.innerHTML = `
    <span>${icons[safeType] || 'ℹ️'}</span>
    <span style="flex: 1; word-break: break-word;">${escapeHtml(message)}</span>
    <button style="background: none; border: none; color: inherit; cursor: pointer; font-size: 14px; opacity: 0.7; padding: 0 4px;" onclick="this.parentElement.remove()">✕</button>
  `;

  if (typeof toast.addEventListener === 'function') {
    toast.addEventListener('mouseenter', () => {
      if (toast._dismissTimer) clearTimeout(toast._dismissTimer);
    });
    toast.addEventListener('mouseleave', () => scheduleDismiss(toast));
  }

  container.appendChild?.(toast);
  scheduleDismiss(toast);
}

// ---------------------------------------------------------------------------
// Dark-Themed Cockpit Modal Dialogs (Replaces Native White Browser Dialogs)
// ---------------------------------------------------------------------------
export function createCockpitOverlay(id, { maxWidth = '640px', border = '1px solid var(--accent-cyan)', zIndex = 10040, padding = '20px', dismissOnBackdrop = true } = {}) {
  if (id) document.getElementById(id)?.remove();
  const overlay = document.createElement('div');
  if (id) overlay.id = id;
  overlay.className = 'cockpit-modal-backdrop';
  overlay.style.zIndex = String(zIndex);
  const card = document.createElement('div');
  card.className = 'card cockpit-modal';
  card.setAttribute('role', 'dialog');
  card.setAttribute('aria-modal', 'true');
  card.style.cssText = `max-width: ${maxWidth}; width: 100%; max-height: 88vh; overflow-y: auto; padding: ${padding}; border: ${border}; background: var(--bg-card); box-shadow: 0 18px 50px rgba(0,0,0,0.55);`;
  overlay.appendChild(card);
  if (dismissOnBackdrop) {
    overlay.addEventListener('click', (e) => {
      if (e.target === overlay) overlay.remove();
    });
  }
  return { overlay, card };
}
window.createCockpitOverlay = createCockpitOverlay;

// Cancel hook of the currently open cockpit dialog (null when none is open).
// Used so a replaced/force-closed dialog always settles its caller's promise
// with the safe "cancel" result instead of being silently removed from the DOM.
let _activeCockpitDialogCancel = null;

export function closeCockpitDialog() {
  const cancel = _activeCockpitDialogCancel;
  _activeCockpitDialogCancel = null;
  if (typeof cancel === 'function') {
    try { cancel(); } catch (_) {}
  }
  document.getElementById('cockpit-dialog-backdrop')?.remove();
}
window.closeCockpitDialog = closeCockpitDialog;

function _openCockpitDialog({ title, titleColor, bodyHtml, okText, cancelText, hideCancel = false, danger = false, onOk, onCancel, focusId = 'cockpit-dlg-ok', selectInput = false }) {
  // Settle any dialog being replaced as "cancelled" (never leave its promise pending).
  closeCockpitDialog();
  const rawCancel = cancelText || 'Cancel';
  const cleanCancel = /^[✕✖↩]/.test(rawCancel) ? rawCancel : `✕ ${rawCancel}`;

  const backdrop = document.createElement('div');
  backdrop.id = 'cockpit-dialog-backdrop';
  backdrop.innerHTML = `
    <div class="cockpit-dialog-card" role="dialog" aria-modal="true">
      <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; margin-bottom: 12px; padding-bottom: 10px; border-bottom: 1px solid var(--border-subtle);">
        <div style="font-size: 15px; font-weight: 800; color: ${titleColor};">${escapeHtml(title)}</div>
        <button type="button" id="cockpit-dlg-x" class="hud-toggle-btn modal-close-btn" title="Close (Esc)">✕</button>
      </div>
      ${bodyHtml}
      <div style="display: flex; justify-content: flex-end; gap: 10px; flex-wrap: wrap; align-items: center;">
        ${hideCancel ? '' : `<button type="button" id="cockpit-dlg-cancel" class="hud-toggle-btn" style="padding: 8px 16px; font-weight: 700; color: var(--status-coral); border-color: rgba(239, 68, 68, 0.45); background: rgba(239, 68, 68, 0.08);">${escapeHtml(cleanCancel)}</button>`}
        <button type="button" id="cockpit-dlg-ok" class="hud-toggle-btn" style="padding: 8px 20px; font-weight: 800; background: ${danger ? 'var(--status-coral)' : 'var(--accent-cyan)'}; color: ${danger ? '#ffffff' : 'var(--accent-contrast-text, #040914)'}; border: none;">${escapeHtml(okText)}</button>
      </div>
    </div>
  `;
  let closed = false;
  const closeWith = (cb) => {
    if (closed) return;
    closed = true;
    document.removeEventListener('keydown', onKey);
    if (_activeCockpitDialogCancel === cancelSelf) _activeCockpitDialogCancel = null;
    try {
      if (typeof cb === 'function') cb();
    } finally {
      backdrop.remove();
    }
  };
  const cancelSelf = () => closeWith(onCancel);
  _activeCockpitDialogCancel = cancelSelf;
  const onKey = (e) => {
    if (!backdrop.isConnected) { document.removeEventListener('keydown', onKey); return; }
    // Only react to keys aimed at this dialog (or with no focused control). Keys typed
    // into other inputs (e.g. the login password field) must never approve/cancel it.
    const t = e.target;
    if (!(t === document.body || t === document.documentElement || !t || backdrop.contains(t))) return;
    if (e.key === 'Escape') { e.preventDefault(); closeWith(onCancel); }
    else if (e.key === 'Enter') {
      if (e.target && (e.target.id === 'cockpit-dlg-cancel' || e.target.id === 'cockpit-dlg-x' || e.target.classList?.contains('secret-toggle-btn'))) return;
      e.preventDefault();
      closeWith(onOk);
    }
  };
  document.addEventListener('keydown', onKey);
  backdrop.addEventListener('click', (e) => { if (e.target === backdrop) closeWith(onCancel); });
  document.body.appendChild(backdrop);
  document.getElementById('cockpit-dlg-cancel')?.addEventListener('click', () => closeWith(onCancel));
  document.getElementById('cockpit-dlg-x')?.addEventListener('click', () => closeWith(onCancel));
  document.getElementById('cockpit-dlg-ok')?.addEventListener('click', () => closeWith(onOk));
  // Move focus into the dialog right away so key routing (which ignores keys aimed
  // outside the dialog) works immediately; re-assert after layout settles.
  try {
    const earlyFocus = document.getElementById(focusId);
    if (earlyFocus) earlyFocus.focus({ preventScroll: true });
  } catch (_) {}
  setTimeout(() => {
    if (closed) return;
    const focusEl = document.getElementById(focusId);
    if (focusEl) {
      try { focusEl.focus({ preventScroll: true }); } catch (_) { focusEl.focus(); }
      if (selectInput && typeof focusEl.select === 'function') focusEl.select();
    }
  }, 20);
}

export function showCockpitConfirm(message, opts = {}) {
  return new Promise((resolve) => {
    const danger = !!opts.danger;
    _openCockpitDialog({
      title: opts.title || '✈️ Confirm Flight Control Action',
      titleColor: danger ? 'var(--status-coral)' : 'var(--accent-cyan)',
      bodyHtml: `<div style="font-size: 13px; color: var(--text-main); line-height: 1.55; margin-bottom: 18px; white-space: pre-line;">${escapeHtml(message)}</div>`,
      okText: opts.confirmText || 'OK',
      cancelText: opts.cancelText || 'Cancel',
      hideCancel: !!opts.hideCancel,
      danger,
      onOk: () => resolve(true),
      onCancel: () => resolve(false),
      focusId: 'cockpit-dlg-ok'
    });
  });
}
window.showCockpitConfirm = showCockpitConfirm;

// ---------------------------------------------------------------------------
// Away Mode (Remote Management Guard) VPN & Network Change Guard
// ---------------------------------------------------------------------------
export function isAwayModeActive() {
  return !!(
    state.status?.remote_guard_enabled ||
    state.server?.remote_guard?.enabled ||
    state.notifications?.config?.remote_guard_enabled
  );
}
window.isAwayModeActive = isAwayModeActive;

export async function confirmAwayModeChange(actionTitle, impactDetail = '', opts = {}) {
  if (!isAwayModeActive()) return true;
  const impact = impactDetail || 'Making this change while remote may briefly interrupt or drop your active VPN or remote management connection if the new configuration cannot reach the router.';
  const message =
    `You are currently operating with Away Mode (Remote Management Guard) armed.\n\n` +
    `• Action: ${actionTitle}\n` +
    `• Impact: ${impact}\n\n` +
    `Do you want to proceed with this change or cancel?`;
  return showCockpitConfirm(message, {
    title: opts.title || '✈️ Away Mode Active — Confirm VPN / Network Change',
    confirmText: opts.confirmText || 'Proceed with Change',
    cancelText: opts.cancelText || 'Cancel',
    danger: opts.danger !== undefined ? !!opts.danger : true
  });
}
window.confirmAwayModeChange = confirmAwayModeChange;

export function showCockpitPrompt(message, defaultValue = '', opts = {}) {
  return new Promise((resolve) => {
    const placeholder = opts.placeholder || '';
    const isSecret = !!opts.secret;
    const checkboxLabel = opts.checkboxLabel || '';
    const checkboxDefault = opts.checkboxDefault !== false;
    const returnObject = !!opts.returnObject;

    const bodyHtml = `
      <div style="font-size: 12.5px; color: var(--text-muted); line-height: 1.5; margin-bottom: 12px; white-space: pre-line;">${escapeHtml(message)}</div>
      ${isSecret ? `
        <div class="secret-input-wrap" style="margin-bottom: ${checkboxLabel ? '12px' : '16px'}; width: 100%;">
          <input id="cockpit-dlg-input" type="password" data-secret-protected="1" class="cockpit-input secret-protected-input" value="${escapeHtml(defaultValue ?? '')}" placeholder="${escapeHtml(placeholder)}" style="width: 100%; font-family: var(--font-mono); font-size: 13px;">
          <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('cockpit-dlg-input', this)" title="Show / Hide Secret (Copy & Right-Click Disabled)">👁️</button>
        </div>
      ` : `
        <input id="cockpit-dlg-input" type="text" class="cockpit-input" value="${escapeHtml(defaultValue ?? '')}" placeholder="${escapeHtml(placeholder)}" style="width: 100%; font-family: var(--font-mono); font-size: 13px; margin-bottom: ${checkboxLabel ? '12px' : '16px'};">
      `}
      ${checkboxLabel ? `
        <label style="display: flex; align-items: flex-start; gap: 8px; cursor: pointer; margin-bottom: 16px; padding: 9px 12px; border-radius: 6px; background: rgba(56, 189, 248, 0.08); border: 1px solid rgba(56, 189, 248, 0.3);">
          <input type="checkbox" id="cockpit-dlg-chk" ${checkboxDefault ? 'checked' : ''} style="margin-top: 2px; width: 15px; height: 15px; cursor: pointer;">
          <span style="font-size: 12px; color: var(--text-main); line-height: 1.4;">${escapeHtml(checkboxLabel)}</span>
        </label>
      ` : ''}
    `;

    _openCockpitDialog({
      title: opts.title || '✏️ Enter Value',
      titleColor: 'var(--accent-cyan)',
      bodyHtml,
      okText: opts.okText || 'Save',
      cancelText: opts.cancelText || 'Cancel',
      onOk: () => {
        const inp = document.getElementById('cockpit-dlg-input');
        const chk = document.getElementById('cockpit-dlg-chk');
        const v = inp ? inp.value : '';
        resolve(returnObject ? { value: v, checked: chk ? !!chk.checked : checkboxDefault } : v);
      },
      onCancel: () => resolve(null),
      focusId: 'cockpit-dlg-input',
      selectInput: true
    });
  });
}
window.showCockpitPrompt = showCockpitPrompt;

// ---------------------------------------------------------------------------
// Universal Secret Input Reveal Toggle & Clipboard / Right-Click OS Menu Lock
// ---------------------------------------------------------------------------
export function toggleSecretReveal(inputId, btnEl) {
  const inp = getActiveEl(inputId);
  if (!inp) return;
  const reveal = inp.type === 'password';
  inp.type = reveal ? 'text' : 'password';
  inp.setAttribute('data-secret-protected', '1');
  inp.classList.add('secret-protected-input');
  if (btnEl) {
    btnEl.textContent = reveal ? '🙈' : '👁️';
    btnEl.title = reveal ? 'Hide Secret (Copy & Right-Click Disabled)' : 'Show Secret (Copy & Right-Click Disabled)';
  }
}
window.toggleSecretReveal = toggleSecretReveal;

export function isProtectedSecretInput(el) {
  if (!el || el.tagName !== 'INPUT') return false;
  if (el.type === 'password') return true;
  if (el.getAttribute('data-secret-protected') === '1' || el.classList.contains('secret-protected-input')) return true;
  if (el.closest && el.closest('.secret-input-wrap')) return true;
  return false;
}

// Block copy, cut, dragstart, and right-click OS contextmenu on all secret/password inputs
['copy', 'cut', 'dragstart', 'contextmenu'].forEach(evtName => {
  document.addEventListener(evtName, (e) => {
    const target = e.target;
    if (isProtectedSecretInput(target)) {
      e.preventDefault();
      e.stopPropagation();
      if (evtName === 'contextmenu' || evtName === 'copy' || evtName === 'cut') {
        try {
          if (typeof target.setSelectionRange === 'function' && target.type === 'text') {
            const len = (target.value || '').length;
            target.setSelectionRange(len, len);
          }
        } catch (_) {}
        showToast('🔒 Security Policy: Copying or right-clicking secrets/passwords is disabled to protect your clipboard (use Ctrl+V to paste).', 'warning');
      }
      return false;
    }
  }, true);
});

// In-Place Copy-to-Clipboard Button Visual Feedback (Strictly for Safe/Redacted Data)
export function flashCopyButtonFeedback(btnEl, copiedLabel = '✓ Copied!') {
  const el = btnEl || (window.event && window.event.currentTarget) || (document.activeElement && document.activeElement.tagName === 'BUTTON' ? document.activeElement : null);
  if (!el || el.tagName !== 'BUTTON' || el.getAttribute('data-copy-flashing') === '1') return;
  const origHtml = el.innerHTML;
  el.setAttribute('data-copy-flashing', '1');
  el.innerHTML = copiedLabel;
  el.classList.add('btn-success');
  setTimeout(() => {
    if (el.isConnected) {
      el.innerHTML = origHtml;
      el.classList.remove('btn-success');
    }
    el.removeAttribute('data-copy-flashing');
  }, 1800);
}
window.flashCopyButtonFeedback = flashCopyButtonFeedback;

// ---------------------------------------------------------------------------
// 60-Second Clipboard Auto-Clear for Copied Configurations & Sensitive Data
// ---------------------------------------------------------------------------
let _clipboardAutoClearTimer = null;
let _clipboardPendingClear = false;
let _clipboardLastCopied = null;

// Returns false only when we can positively confirm (with an already-granted
// clipboard-read permission, so no paste prompt is ever shown) that the user has
// since copied something else. Any uncertainty falls back to clearing (fail closed).
async function _clipboardStillHoldsOurCopy(expected) {
  if (expected == null) return true;
  try {
    if (!navigator.clipboard || typeof navigator.clipboard.readText !== 'function') return true;
    if (!navigator.permissions || typeof navigator.permissions.query !== 'function') return true;
    const perm = await navigator.permissions.query({ name: 'clipboard-read' });
    if (!perm || perm.state !== 'granted' || document.visibilityState !== 'visible') return true;
    const current = await navigator.clipboard.readText();
    return current === expected;
  } catch (_) {
    return true;
  }
}

export async function clearSensitiveClipboardNow(silent = false) {
  if (_clipboardAutoClearTimer) {
    clearTimeout(_clipboardAutoClearTimer);
    _clipboardAutoClearTimer = null;
  }
  if (!_clipboardPendingClear && silent) return;
  _clipboardPendingClear = false;
  const expected = _clipboardLastCopied;
  _clipboardLastCopied = null;
  try {
    if (!silent && !(await _clipboardStillHoldsOurCopy(expected))) return;
    let cleared = false;
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function') {
      await navigator.clipboard.writeText('');
      cleared = true;
    }
    if (cleared && !silent && document.visibilityState === 'visible') {
      showToast('🧹 Clipboard auto-cleared after 60s for security.', 'info');
    }
  } catch (_) {}
}
window.clearSensitiveClipboardNow = clearSensitiveClipboardNow;

export async function copyTextWithAutoClear(text, { autoClearSeconds = 60, label = 'Configuration', btnEl = null } = {}) {
  const val = String(text ?? '');
  if (!val) return false;
  try {
    const canAutoClear = Boolean(navigator.clipboard && typeof navigator.clipboard.writeText === 'function');
    if (canAutoClear) {
      await navigator.clipboard.writeText(val);
    } else {
      const ta = document.createElement('textarea');
      ta.value = val;
      ta.style.position = 'fixed';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.select();
      const ok = document.execCommand('copy');
      ta.remove();
      if (!ok) {
        showToast('Could not copy to clipboard.', 'error');
        return false;
      }
    }
    if (!canAutoClear) {
      if (btnEl) flashCopyButtonFeedback(btnEl, '✓ Copied (clear manually)');
      showToast(`📋 ${label} copied to clipboard — automatic ${autoClearSeconds}s clearing is unavailable over plain HTTP. Please clear your clipboard manually.`, 'warning');
      return true;
    }
    if (btnEl) flashCopyButtonFeedback(btnEl, `✓ Copied (${autoClearSeconds}s auto-clear)`);
    _clipboardPendingClear = true;
    _clipboardLastCopied = val;
    if (_clipboardAutoClearTimer) clearTimeout(_clipboardAutoClearTimer);
    _clipboardAutoClearTimer = setTimeout(() => {
      _clipboardAutoClearTimer = null;
      clearSensitiveClipboardNow(false);
    }, Math.max(5, Number(autoClearSeconds) || 60) * 1000);
    showToast(`📋 ${label} copied to clipboard — will auto-clear in ${autoClearSeconds}s for security.`, 'success');
    return true;
  } catch (e) {
    showToast('Could not copy to clipboard.', 'error');
    return false;
  }
}
window.copyTextWithAutoClear = copyTextWithAutoClear;

export async function copyTextToClipboard(text, successMsg = '📋 Copied to clipboard!', btnEl = null) {
  const val = String(text ?? '');
  if (!val) return false;
  let copied = false;
  try {
    if (navigator.clipboard && typeof navigator.clipboard.writeText === 'function' && window.isSecureContext) {
      await navigator.clipboard.writeText(val);
      copied = true;
    }
  } catch (_) {}
  if (!copied) {
    try {
      const ta = document.createElement('textarea');
      ta.value = val;
      ta.setAttribute('readonly', '');
      ta.style.position = 'fixed';
      ta.style.top = '-9999px';
      ta.style.opacity = '0';
      document.body.appendChild(ta);
      ta.focus();
      ta.select();
      copied = document.execCommand('copy');
      ta.remove();
    } catch (_) {
      copied = false;
    }
  }
  if (copied) {
    flashCopyButtonFeedback(btnEl);
    if (successMsg) showToast(successMsg, 'success');
    return true;
  }
  showToast('Could not copy to clipboard.', 'error');
  return false;
}
window.copyTextToClipboard = copyTextToClipboard;

window.addEventListener('pagehide', () => { clearSensitiveClipboardNow(true); });

// FEAT-02: Global Keyboard Shortcuts & Navigation Hotkeys ('?', 'Ctrl+/', single-key navigation)
document.addEventListener('keydown', (e) => {
  const act = document.activeElement;
  if (act && (['INPUT', 'TEXTAREA', 'SELECT'].includes(act.tagName) || act.isContentEditable)) {
    return;
  }
  if (state.auth?.visible || window.isCoverModeLocked?.()) {
    return;
  }
  if (e.defaultPrevented) return;

  // Navigation hotkeys (only when no modifier keys are held down, no modal backdrop is open, and user is not busy/editing)
  const drawerBackdrop = document.getElementById('drawer-backdrop');
  const hasVisibleDrawer = Boolean(drawerBackdrop && drawerBackdrop.classList.contains('active'));
  const hasVisibleModalBackdrop = hasVisibleDrawer || ['.cockpit-modal-backdrop', '.ui-dialog-backdrop', '#card-popup-backdrop', '#quick-setup-modal-backdrop', '#client-modal-backdrop', '#wgop-manual-gate-picker-modal']
    .some((sel) => {
      const el = document.querySelector(sel);
      return Boolean(el && el.style.display !== 'none' && el.getAttribute('aria-hidden') !== 'true');
    });

  // Shortcuts overlay: '?' or 'Ctrl+/' (allow toggle-close when kbModal itself is open)
  if ((e.key === '?' || (e.ctrlKey && e.key === '/')) && !e.altKey && !e.metaKey) {
    const kbModal = document.getElementById('keyboard-shortcuts-modal-backdrop');
    if (kbModal) {
      e.preventDefault();
      kbModal.remove();
      return;
    }
    if (!hasVisibleModalBackdrop && !isUserEditingOrBusy()) {
      e.preventDefault();
      if (typeof window.openKeyboardShortcutsModal === 'function') {
        window.openKeyboardShortcutsModal();
      }
    }
    return;
  }

  if (!e.ctrlKey && !e.altKey && !e.metaKey && !hasVisibleModalBackdrop && !isUserEditingOrBusy()) {
    const k = e.key.toLowerCase();
    const navMap = {
      'c': 'cockpit',
      's': 'servers',
      'p': 'split-tunnel',
      'd': 'diagnostics',
      'm': 'maintenance',
      'h': 'server-mode',
      'k': 'configs'
    };
    if (navMap[k]) {
      e.preventDefault();
      window.navigate?.(navMap[k]);
    }
  }
});

// Universal Escape Key Dismissal for All Modals (Routes to the exact same Cancel/Close handler as the footer & top-right ✕)
document.addEventListener('keydown', (e) => {
  if (e.key !== 'Escape') return;
  if (document.getElementById('cockpit-dialog-backdrop')) return; // z-index 26000 — Handled by showCockpitConfirm/Prompt

  // 1. Splash screen
  const splash = document.getElementById('wgopilot-splash');
  if (splash) { splash.remove(); return; }

  // 2. Language modal (z-index 20050)
  if (state.i18n?.modalOpen || document.getElementById('language-modal-backdrop')) {
    e.preventDefault();
    window.closeLanguageModal?.();
    return;
  }

  // 3. createCockpitOverlay modals (z-index 10040+)
  const cockpitOverlays = Array.from(document.querySelectorAll('[id^="wgopilot-"][id$="-modal"]'));
  if (cockpitOverlays.length > 0) {
    cockpitOverlays.sort((a, b) => (Number(a.style.zIndex) || 10040) - (Number(b.style.zIndex) || 10040));
    e.preventDefault();
    cockpitOverlays[cockpitOverlays.length - 1].remove();
    return;
  }

  // 4. Glossary Term modal (z-index 2150)
  if (state.glossaryTermModal?.open) {
    e.preventDefault();
    window.closeGlossaryTermModal?.();
    return;
  }

  // 5. Quick Log Note modal (z-index 2100)
  if (state.logbookQuickModal?.open) {
    e.preventDefault();
    if (typeof window.closeQuickLogNoteModal === 'function') { window.closeQuickLogNoteModal(); return; }
    if (typeof window.closeLogbookQuickModal === 'function') { window.closeLogbookQuickModal(); return; }
  }

  // 5b. Keyboard Shortcuts overlay (z-index 1920)
  const kbModal = document.getElementById('keyboard-shortcuts-modal-backdrop');
  if (kbModal) {
    e.preventDefault();
    kbModal.remove();
    return;
  }

  // 5c. Spotlight / Interface Search modal (z-index 1900)
  if ((state.interfaceSearchModal || document.getElementById('interface-search-modal-backdrop')) && typeof window.closeInterfaceSearchModal === 'function') {
    e.preventDefault();
    window.closeInterfaceSearchModal();
    return;
  }

  // 5d. Provider Comparison modal (z-index 1860)
  if (document.getElementById('provider-comparison-modal-backdrop')) {
    e.preventDefault();
    window.closeProviderComparisonModal?.();
    return;
  }

  // 6. Help modal (z-index 1850)
  if (state.helpModal) { e.preventDefault(); (window.dismissHelpModalSafely || window.closeHelpModal)?.(); return; }

  // 6b. Connection Recovery modal (z-index 1820)
  if (state.connectionRecoveryModal) { e.preventDefault(); window.closeConnectionRecoveryModal?.(); return; }

  // 7. SMTP Vault Setup modal (z-index 1800)
  if (state.smtpVaultModal?.open) { e.preventDefault(); window.closeSmtpVaultSetupModal?.(); return; }

  // 8. Standard overlay modals (z-index 1750)
  if (state.themeModal) { e.preventDefault(); window.closeThemeModal?.(); return; }
  if (state.pauseVpnModal?.open) {
    e.preventDefault();
    if (typeof window.closePauseModal === 'function') { window.closePauseModal(); return; }
    if (typeof window.closePauseVpnModal === 'function') { window.closePauseVpnModal(); return; }
  }
  if (state.supportEmailModal?.open) { e.preventDefault(); window.closeSupportEmailModal?.(); return; }
  if (state.viewConfigModal) { e.preventDefault(); window.closeViewConfigModal?.(); return; }
  if (state.allClientsQrModal?.open) { e.preventDefault(); window.closeAllClientsQrModal?.(); return; }
  if (state.clientModal) { e.preventDefault(); (window.closeClientModal || closeClientModal)?.(); return; }
  if (state.staticModal) { e.preventDefault(); (window.closeStaticModal || closeStaticModal)?.(); return; }

  // 9. Quick Setup modal (z-index 1680)
  if (state.quickSetupModal?.active) { e.preventDefault(); window.closeQuickSetupModal?.(); return; }

  // 10. Card Popup modal (z-index 1650)
  if (state.cardPopup?.active) {
    e.preventDefault();
    if (CARD_POPUP_META?.[state.cardPopup.cardId]?.actionOnly) {
      window.finishAndCloseCardPopup?.();
    } else {
      window.cancelCardPopup?.();
    }
    return;
  }

  // 11. Topbar inline search (z-index 1550) & Manual Gate / City Picker modal (z-index 1550)
  if (state.interfaceSearchOpen || document.getElementById('topbar-search-wrap')?.classList.contains('open')) {
    e.preventDefault();
    if (typeof window.closeTopbarSearch === 'function') {
      window.closeTopbarSearch();
      return;
    }
  }
  if (state.manualCityPicker) { e.preventDefault(); window.closeManualGatePickerModal?.(); return; }
});


window.isUserEditingOrBusy = isUserEditingOrBusy;
window.showToast = showToast;
window.isProtectedSecretInput = isProtectedSecretInput;
