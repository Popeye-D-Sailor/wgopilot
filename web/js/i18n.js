import { state, COCKPIT_DEFAULTS, escapeHtml, escapeJsAttr, applyBrowserTranslateGuards } from './state.js';
import { callRpc, showToast, showFlightProgressModal, hideFlightProgressModal } from './ui_dialogs.js';

// ==============================================================================
// WGOPilot™ — On-Demand Single-Language Pack (i18n) & Regional Localization Engine
// Stores at most 1 active pack (/etc/wgopilot/i18n_active.json) on router flash (0 KB for English).
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

const I18N_STORAGE_KEY = 'sys_gw_locale_pack';

export const SUPPORTED_LANGUAGES = [
  { code: 'en', nativeName: 'English', englishName: 'English (Built-In • 0 KB)', flag: '🇺🇸', rtl: false, builtIn: true, priorityRegion: false },
  // Extended Regional & RTL Languages
  { code: 'fa', nativeName: 'فارسی', englishName: 'Persian / Farsi', flag: '🇮🇷', rtl: true, builtIn: false, priorityRegion: true },
  { code: 'zh', nativeName: '中文', englishName: 'Chinese', flag: '🇨🇳', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'ru', nativeName: 'Русский', englishName: 'Russian', flag: '🇷🇺', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'ar', nativeName: 'العربية', englishName: 'Arabic', flag: '🇸🇦', rtl: true, builtIn: false, priorityRegion: true },
  { code: 'he', nativeName: 'עברית', englishName: 'Hebrew', flag: '🇮🇱', rtl: true, builtIn: false, priorityRegion: true },
  { code: 'uk', nativeName: 'Українська', englishName: 'Ukrainian', flag: '🇺🇦', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'tr', nativeName: 'Türkçe', englishName: 'Turkish', flag: '🇹🇷', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'vi', nativeName: 'Tiếng Việt', englishName: 'Vietnamese', flag: '🇻🇳', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'my', nativeName: 'မြန်မာဘာသာ', englishName: 'Burmese', flag: '🇲🇲', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'th', nativeName: 'ไทย', englishName: 'Thai', flag: '🇹🇭', rtl: false, builtIn: false, priorityRegion: true },
  { code: 'id', nativeName: 'Bahasa Indonesia', englishName: 'Indonesian', flag: '🇮🇩', rtl: false, builtIn: false, priorityRegion: true },
  // Major Global & Regional OpenWrt Languages
  { code: 'es', nativeName: 'Español', englishName: 'Spanish', flag: '🇪🇸', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'pt', nativeName: 'Português', englishName: 'Portuguese', flag: '🇧🇷', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'fr', nativeName: 'Français', englishName: 'French', flag: '🇫🇷', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'de', nativeName: 'Deutsch', englishName: 'German', flag: '🇩🇪', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'pl', nativeName: 'Polski', englishName: 'Polish', flag: '🇵🇱', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'hi', nativeName: 'हिन्दी', englishName: 'Hindi', flag: '🇮🇳', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'ja', nativeName: '日本語', englishName: 'Japanese', flag: '🇯🇵', rtl: false, builtIn: false, priorityRegion: false },
  { code: 'ko', nativeName: '한국어', englishName: 'Korean', flag: '🇰🇷', rtl: false, builtIn: false, priorityRegion: false }
];
window.SUPPORTED_LANGUAGES = SUPPORTED_LANGUAGES;

const _origTextNodes = new WeakMap();

export function getActiveLangMeta(codeOverride) {
  const code = String(codeOverride || state.i18n?.lang || 'en').toLowerCase();
  return SUPPORTED_LANGUAGES.find(l => l.code === code) || SUPPORTED_LANGUAGES[0];
}
window.getActiveLangMeta = getActiveLangMeta;

export function t(englishText) {
  const raw = String(englishText ?? '');
  const lang = state.i18n?.lang || 'en';
  if (lang === 'en' || !raw) return raw;
  const dict = state.i18n?.dictionary || {};
  const trimmed = raw.trim();
  if (dict[trimmed]) {
    return raw.replace(trimmed, () => dict[trimmed]);
  }
  return raw;
}
window.t = t;

let _wasNonEnglish = false;

export function applyI18nToDom(root = document.body) {
  if (!root) return;
  const lang = state.i18n?.lang || 'en';
  const meta = getActiveLangMeta(lang);
  const dict = state.i18n?.dictionary || {};
  const hasDict = lang !== 'en' && Object.keys(dict).length > 0;

  if (typeof document !== 'undefined' && document.documentElement) {
    if (document.documentElement.getAttribute('lang') !== meta.code) {
      document.documentElement.setAttribute('lang', meta.code);
    }
    const targetDir = meta.rtl ? 'rtl' : 'ltr';
    if (document.documentElement.dir !== targetDir) {
      document.documentElement.dir = targetDir;
    }
  }

  if (lang === 'en' && !_wasNonEnglish) {
    return;
  }
  applyBrowserTranslateGuards(root);
  _wasNonEnglish = lang !== 'en';

  // Handle RTL direction on prose/card titles without breaking HUD/flex technical rows
  const dirTargets = root.querySelectorAll('.card-title, .login-sub, .doc-content p, .doc-content h1, .doc-content h2, .doc-content h3, .doc-content h4, .doc-content li, .docs-content p, .docs-content h1, .docs-content h2, .docs-content h3, .docs-content h4, .docs-content li');
  dirTargets.forEach(el => {
    if (meta.rtl) {
      el.setAttribute('dir', 'auto');
    } else if (el.getAttribute('dir') === 'auto') {
      el.removeAttribute('dir');
    }
  });

  // Translate placeholder, title, and aria-label attributes
  const attrEls = root.querySelectorAll('[placeholder], [title], [aria-label]');
  attrEls.forEach(el => {
    if (el.closest('[translate="no"], .notranslate, code, pre')) return;
    for (const attr of ['placeholder', 'title', 'aria-label']) {
      if (!el.hasAttribute(attr)) continue;
      const origAttr = `data-i18n-orig-${attr}`;
      if (!el.hasAttribute(origAttr)) {
        el.setAttribute(origAttr, el.getAttribute(attr) || '');
      }
      const baseVal = el.getAttribute(origAttr) || '';
      if (!hasDict) {
        if (el.getAttribute(attr) !== baseVal) el.setAttribute(attr, baseVal);
      } else {
        const trimmed = baseVal.trim();
        if (dict[trimmed]) {
          el.setAttribute(attr, baseVal.replace(trimmed, () => dict[trimmed]));
        }
      }
    }
  });

  // Walk text nodes and translate exact or prefix/suffix-preserved UI & Help/Docs phrases
  if (typeof document === 'undefined' || typeof NodeFilter === 'undefined') return;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
  let node;
  while ((node = walker.nextNode())) {
    const parent = node.parentElement;
    if (!parent) continue;
    const tag = parent.tagName;
    if (tag === 'SCRIPT' || tag === 'STYLE' || tag === 'CODE' || tag === 'PRE' || tag === 'TEXTAREA') continue;
    if (parent.closest('[translate="no"], .notranslate')) continue;

    if (!_origTextNodes.has(node)) {
      _origTextNodes.set(node, node.nodeValue || '');
    }
    const origVal = _origTextNodes.get(node) || '';
    if (!origVal.trim()) continue;

    if (!hasDict) {
      if (node.nodeValue !== origVal) node.nodeValue = origVal;
      continue;
    }

    const trimmed = origVal.trim();
    if (dict[trimmed]) {
      node.nodeValue = origVal.replace(trimmed, () => dict[trimmed]);
      continue;
    }
    // Strip leading emoji/bullet prefix if the phrase after it is in dict
    const mEmoji = /^([\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{23F0}-\u{23FF}\u{2190}-\u{21FF}\u{2139}\u{2197}\u{200D}\u{FE0F}\s•▸➔▲▼✕➕🔄✈️🛡️🧭🌐⚡🩺⚙️📁🔀🔒📖📝🚀🎨🏷️🕓🎯]+)\s*(.+)$/u.exec(trimmed);
    if (mEmoji && dict[mEmoji[2].trim()]) {
      const translatedRest = dict[mEmoji[2].trim()];
      node.nodeValue = origVal.replace(trimmed, () => `${mEmoji[1]} ${translatedRest}`);
    }
  }
}
window.applyI18nToDom = applyI18nToDom;

export async function initI18n() {
  if (!state.i18n) {
    state.i18n = { lang: 'en', packInstalled: false, packSize: 0, dictionary: {}, modalOpen: false };
  }
  // Load cached pack from localStorage first for 0ms startup
  try {
    localStorage.removeItem('wgopilot_i18n_pack_v1');
    localStorage.removeItem('wgopilot_i18n_cache_v1');
    const cachedRaw = localStorage.getItem(I18N_STORAGE_KEY);
    if (cachedRaw) {
      const cached = JSON.parse(cachedRaw);
      if (cached && cached.lang && cached.dictionary) {
        state.i18n.lang = cached.lang;
        state.i18n.packInstalled = cached.lang !== 'en';
        state.i18n.packSize = Number(cached.packSize || 0);
        state.i18n.dictionary = cached.dictionary || {};
        if (cached.lang !== 'en') {
          applyI18nToDom(document.body);
        }
      }
    }
  } catch (e) {}

  // Sync with router i18n pack if authenticated
  try {
    const res = await callRpc('getLanguagePack');
    if (res && res.status === 'ok' && res.lang) {
      state.i18n.lang = res.lang;
      state.i18n.packInstalled = Boolean(res.pack_installed);
      state.i18n.packSize = Number(res.pack_size || 0);
      if (res.lang === 'en') {
        state.i18n.dictionary = {};
        try { localStorage.removeItem(I18N_STORAGE_KEY); } catch (e) {}
      } else if (res.dictionary && typeof res.dictionary === 'object') {
        const strings = res.dictionary.strings || res.dictionary;
        if (Object.keys(strings).length > 0) {
          state.i18n.dictionary = strings;
          try {
            localStorage.setItem(I18N_STORAGE_KEY, JSON.stringify({
              lang: res.lang,
              packSize: state.i18n.packSize,
              dictionary: strings
            }));
          } catch (e) {}
        }
      }
    }
  } catch (e) {}
  applyI18nToDom(document.body);
}
window.initI18n = initI18n;

export async function selectUiLanguage(langCode, offlinePackJson = '') {
  const cleanCode = String(langCode || 'en').trim().toLowerCase();
  const meta = getActiveLangMeta(cleanCode);
  showFlightProgressModal(
    cleanCode === 'en' ? 'Switching to Built-In English...' : `Activating ${meta.flag} ${meta.nativeName} (${meta.englishName})...`,
    cleanCode === 'en'
      ? 'Removing active language pack from router flash (reclaiming to 0 KB)...'
      : `Installing single on-demand language pack (${COCKPIT_DEFAULTS.PATHS.I18N_ACTIVE})...`,
    120
  );
  try {
    const args = { lang: cleanCode };
    if (offlinePackJson) args.pack_json = offlinePackJson;
    const res = await callRpc('setLanguage', args);
    if (res && res.status === 'ok') {
      const packRes = await callRpc('getLanguagePack');
      const rawDict = packRes?.dictionary?.strings || packRes?.dictionary || {};
      state.i18n = {
        lang: cleanCode,
        packInstalled: cleanCode !== 'en',
        packSize: Number(packRes?.pack_size || res.pack_size || 0),
        dictionary: cleanCode === 'en' ? {} : rawDict,
        modalOpen: false
      };
      try {
        if (cleanCode === 'en') {
          localStorage.removeItem(I18N_STORAGE_KEY);
        } else {
          localStorage.setItem(I18N_STORAGE_KEY, JSON.stringify({
            lang: cleanCode,
            packSize: state.i18n.packSize,
            dictionary: state.i18n.dictionary
          }));
        }
      } catch (e) {}
      if (typeof document !== 'undefined' && document.documentElement) {
        document.documentElement.setAttribute('lang', meta.code);
        document.documentElement.dir = meta.rtl ? 'rtl' : 'ltr';
      }
      window.renderApp?.();
      if (state.auth?.visible) window.renderLoginOverlay?.();
      applyI18nToDom(document.body);
      showToast(
        cleanCode === 'en'
          ? '🇺🇸 Switched to built-in English (0 KB router flash used).'
          : `${meta.flag} Activated ${meta.nativeName} (${meta.englishName})!`,
        'success'
      );
    } else if (res?.status !== 'busy') {
      showToast(res?.message || `Could not install language pack for ${meta.englishName}. You can also sideload an offline .json pack.`, 'error');
    }
  } catch (e) {
    showToast(`Language switch failed: ${e.message}`, 'error');
  } finally {
    hideFlightProgressModal();
  }
}
window.selectUiLanguage = selectUiLanguage;

export function openLanguageModal() {
  if (!state.i18n) state.i18n = { lang: 'en', packInstalled: false, packSize: 0, dictionary: {}, modalOpen: true };
  else state.i18n.modalOpen = true;
  window.renderContentArea?.();
}
window.openLanguageModal = openLanguageModal;

export function closeLanguageModal() {
  if (state.i18n) state.i18n.modalOpen = false;
  window.renderContentArea?.();
  window.notifyPopupClosedComplete?.();
}
window.closeLanguageModal = closeLanguageModal;

export async function handleOfflineLanguagePackUpload(inputEl) {
  const file = inputEl?.files?.[0];
  if (!file) return;
  try {
    const text = await file.text();
    const parsed = JSON.parse(text);
    const code = String(parsed?._meta?.code || file.name.replace(/\.json$/i, '')).toLowerCase();
    const valid = SUPPORTED_LANGUAGES.find(l => l.code === code && !l.builtIn);
    const dictCandidate = (parsed && typeof parsed === 'object' && !Array.isArray(parsed)) ? (parsed.strings ?? parsed) : null;
    if (!valid || !dictCandidate || typeof dictCandidate !== 'object' || Array.isArray(dictCandidate) || Object.keys(dictCandidate).length === 0) {
      showToast('Invalid WGOPilot™ language pack (.json). Choose a valid <lang>.json file.', 'error');
      return;
    }
    await selectUiLanguage(valid.code, text);
  } catch (e) {
    showToast(`Offline language pack error: ${e.message}`, 'error');
  } finally {
    if (inputEl) inputEl.value = '';
  }
}
window.handleOfflineLanguagePackUpload = handleOfflineLanguagePackUpload;

export function renderLanguageModalHtml() {
  if (!state.i18n?.modalOpen) return '';
  const curLang = state.i18n?.lang || 'en';
  const curMeta = getActiveLangMeta(curLang);
  const packKb = state.i18n?.packSize ? `${(state.i18n.packSize / 1024).toFixed(1)} KB` : '0 KB';

  const priorityLangs = SUPPORTED_LANGUAGES.filter(l => l.priorityRegion);
  const globalLangs = SUPPORTED_LANGUAGES.filter(l => !l.builtIn && !l.priorityRegion);

  const renderLangBtn = (l) => {
    const isSel = l.code === curLang;
    return `
      <button type="button" class="hud-toggle-btn" translate="no"
        onclick="window.selectUiLanguage('${escapeJsAttr(l.code)}')"
        style="display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 10px 12px; border-radius: var(--radius-sm); text-align: start; background: ${isSel ? 'rgba(0, 180, 216, 0.16)' : 'var(--bg-surface-recessed)'}; border: 1.5px solid ${isSel ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; color: var(--text-main);">
        <div style="display: flex; align-items: center; gap: 9px; min-width: 0;">
          <span style="font-size: 18px; line-height: 1;">${l.flag}</span>
          <div style="min-width: 0;">
            <div style="font-weight: 800; font-size: 13px; color: var(--text-main); white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
              ${escapeHtml(l.nativeName)}
            </div>
            <div style="font-size: 11px; color: var(--text-muted);">
              ${escapeHtml(l.englishName)} <span style="font-family: var(--font-mono); opacity: 0.75;">[${escapeHtml(l.code.toUpperCase())}]</span>
            </div>
          </div>
        </div>
        ${isSel ? `<span class="badge-pass" style="font-size: 10px;">✓ ACTIVE</span>` : ''}
      </button>
    `;
  };

  return `
    <div id="language-modal-backdrop" class="cockpit-modal-backdrop" onclick="if(event.target===this) window.closeLanguageModal()" style="z-index: 20050;">
      <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 760px; width: 95%; max-height: 88vh; overflow-y: auto; border: 1.5px solid var(--accent-cyan);">
        <div class="card-header" style="border-bottom: 1px solid var(--border-subtle); padding-bottom: 12px; margin-bottom: 14px;">
          <div>
            <div class="card-title" style="font-size: 16px;">
              <span>🌐</span> Interface Language / Idioma / भाषा / 语言 / زبان
            </div>
            <div style="font-size: 12px; color: var(--text-muted); margin-top: 3px;">
              Only 1 active language pack (~6–11 KB) is stored on router flash (0 KB for built-in English). Choose from 20 languages (19 downloadable packs, including 11 Extended Regional &amp; 3 RTL Arabic/Persian/Hebrew packs). Every language is shown in its native script so you can always switch directly to any language.
            </div>
          </div>
          <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeLanguageModal()" title="Close (Esc)">✕</button>
        </div>

        <!-- Current Language & Zero-Flash Built-In English Reset Row -->
        <div style="display: flex; align-items: center; justify-content: space-between; gap: 12px; flex-wrap: wrap; padding: 12px 14px; margin-bottom: 16px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.35);">
          <div>
            <div style="font-size: 12px; font-weight: 800; color: var(--accent-cyan);" translate="no">
              Active: ${curMeta.flag} ${escapeHtml(curMeta.nativeName)} — ${escapeHtml(curMeta.englishName)} (${curLang === 'en' ? '0 KB Built-In' : packKb + ' on ' + COCKPIT_DEFAULTS.PATHS.I18N_ACTIVE})
            </div>
            <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 2px;">
              Applies to Web Cockpit screens, dialogs, and Help &amp; Documentation modals while keeping technical tokens (<code translate="no">${escapeHtml(state.status?.interface || COCKPIT_DEFAULTS.INTERFACE)}</code>, <code translate="no">tun_ovpn</code>, IPs) untouched.
            </div>
          </div>
          <div style="display: flex; gap: 8px; align-items: center; flex-wrap: wrap;">
            <button type="button" class="hud-toggle-btn" translate="no" onclick="window.selectUiLanguage('en')"
              style="padding: 7px 12px; font-weight: 800; border-color: ${curLang === 'en' ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; color: ${curLang === 'en' ? 'var(--status-emerald)' : 'var(--text-main)'};">
              🇺🇸 English (Built-In • 0 KB)
            </button>
            <label class="hud-toggle-btn" style="padding: 7px 12px; cursor: pointer; font-size: 11.5px; color: var(--accent-cyan);" title="Sideload a downloaded .json language pack from your device without internet access">
              📁 Sideload Offline .json
              <input type="file" accept=".json,application/json" style="display: none;" onchange="window.handleOfflineLanguagePackUpload(this)">
            </label>
          </div>
        </div>

        <!-- Extended Regional & RTL Languages -->
        <div style="font-size: 11.5px; font-weight: 800; text-transform: uppercase; ${curMeta.rtl ? '' : 'letter-spacing: 0.5px; '}color: var(--status-emerald); margin-bottom: 8px;">
          🌐 Extended Regional &amp; RTL Languages (${priorityLangs.length})
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fill, minmax(215px, 1fr)); gap: 8px; margin-bottom: 18px;">
          ${priorityLangs.map(renderLangBtn).join('')}
        </div>

        <!-- Major Global & Regional OpenWrt Languages -->
        <div style="font-size: 11.5px; font-weight: 800; text-transform: uppercase; ${curMeta.rtl ? '' : 'letter-spacing: 0.5px; '}color: var(--accent-cyan); margin-bottom: 8px;">
          🌍 Major Global &amp; Regional Languages (${globalLangs.length})
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fill, minmax(215px, 1fr)); gap: 8px;">
          ${globalLangs.map(renderLangBtn).join('')}
        </div>
      </div>
    </div>
  `;
}
window.renderLanguageModalHtml = renderLanguageModalHtml;
