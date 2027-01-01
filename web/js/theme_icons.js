import { state, escapeHtml } from './state.js';
import { showToast } from './ui_dialogs.js';

const renderContentArea = (...args) => window.renderContentArea(...args);

// ==============================================================================
// WGOPilot™ — Theme Switcher, Custom Palette Engine & Cockpit SVG Icons (theme_icons.js)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

// ---------------------------------------------------------------------------
// Seamless Crest Alpha-Knockout & Multi-Spectrum Theme Engine
// ---------------------------------------------------------------------------
let _transparentCrestUrl = null;
let _crestProcessing = false;

export function getTransparentCrestSrc() {
  return _transparentCrestUrl || 'img/wgopilot-crest.jpg';
}

export function applyCrestTransparency() {
  if (_transparentCrestUrl) {
    document.querySelectorAll('img.brand-crest-img, img.splash-crest, img.login-crest-img').forEach(el => {
      if (el.src !== _transparentCrestUrl) el.src = _transparentCrestUrl;
    });
    return;
  }
  if (_crestProcessing) return;
  _crestProcessing = true;
  const img = new Image();
  img.onload = () => {
    try {
      const canvas = document.createElement('canvas');
      canvas.width = img.naturalWidth || img.width;
      canvas.height = img.naturalHeight || img.height;
      const ctx = canvas.getContext('2d');
      ctx.drawImage(img, 0, 0);
      const imgData = ctx.getImageData(0, 0, canvas.width, canvas.height);
      const d = imgData.data;
      for (let i = 0; i < d.length; i += 4) {
        const r = d[i], g = d[i + 1], b = d[i + 2];
        const lum = 0.299 * r + 0.587 * g + 0.114 * b;
        // Knock out the dark #070d19 background box while keeping wings/shield crisp
        if (lum < 18 && b < 36) {
          d[i + 3] = 0;
        } else if (lum < 46 && b < 64 && r < 40) {
          d[i + 3] = Math.round(((lum - 18) / 28) * 255);
        }
      }
      ctx.putImageData(imgData, 0, 0);
      _transparentCrestUrl = canvas.toDataURL('image/png');
      document.querySelectorAll('img.brand-crest-img, img.splash-crest, img.login-crest-img').forEach(el => {
        el.src = _transparentCrestUrl;
      });
    } catch (e) {}
    _crestProcessing = false;
  };
  img.onerror = () => { _crestProcessing = false; };
  img.src = 'img/wgopilot-crest.jpg';
}

export const THEME_STORAGE_KEY = 'sys_gw_theme';
export const CUSTOM_THEME_KEY = 'sys_gw_custom_theme';

export const THEME_PRESETS = [
  {
    id: 'titanium',
    name: 'Flight Deck Titanium (Default)',
    desc: 'Balanced 18% slate • Crisp white text & vivid emerald',
    swatches: ['#1b222d', '#252f3e', '#38bdf8'],
    defaults: {
      bg: '#1b222d', card: '#252f3e', accent: '#38bdf8',
      textMain: '#ffffff', textMuted: '#cbd5e1', spotlight: '#38bdf8',
      success: '#10b981', warning: '#fbbf24', error: '#f87171', autoText: true
    }
  },
  {
    id: 'navy',
    name: 'Night Vision Navy',
    desc: 'Deep 9% cockpit dark • Ideal for low-light rooms',
    swatches: ['#0b132b', '#1c2541', '#00b4d8'],
    defaults: {
      bg: '#0b132b', card: '#1c2541', accent: '#00b4d8',
      textMain: '#f8fafc', textMuted: '#94a3b8', spotlight: '#00b4d8',
      success: '#10b981', warning: '#f59e0b', error: '#ef4444', autoText: true
    }
  },
  {
    id: 'pewter',
    name: 'Horizon Pewter',
    desc: 'Soft 27% mid-tone • Warm-neutral gunmetal slate',
    swatches: ['#26333d', '#324350', '#38bdf8'],
    defaults: {
      bg: '#26333d', card: '#324350', accent: '#38bdf8',
      textMain: '#ffffff', textMuted: '#e2e8f0', spotlight: '#38bdf8',
      success: '#10b981', warning: '#fbbf24', error: '#f87171', autoText: true
    }
  },
  {
    id: 'cruiser',
    name: 'Cloud Cruiser',
    desc: 'Glare-free 84% silver-pearl • Dark ink text & deep emerald',
    swatches: ['#d5dde6', '#e9eff5', '#0369a1'],
    defaults: {
      bg: '#d5dde6', card: '#e9eff5', accent: '#0369a1',
      textMain: '#0f172a', textMuted: '#334155', spotlight: '#0284c7',
      success: '#047857', warning: '#b45309', error: '#b91c1c', autoText: true
    }
  },
  {
    id: 'daylight',
    name: 'Daylight Alabaster',
    desc: 'Crisp 96% sunlit mode • High-contrast dark ink text',
    swatches: ['#f1f5f9', '#ffffff', '#0284c7'],
    defaults: {
      bg: '#f1f5f9', card: '#ffffff', accent: '#0284c7',
      textMain: '#0f172a', textMuted: '#334155', spotlight: '#0284c7',
      success: '#059669', warning: '#d97706', error: '#dc2626', autoText: true
    }
  },
  {
    id: 'custom',
    name: 'Custom Palette',
    desc: 'Customize surfaces, text, highlights, border flash & status colors',
    swatches: ['#1b222d', '#252f3e', '#38bdf8'],
    defaults: {
      bg: '#1b222d', card: '#252f3e', accent: '#38bdf8',
      textMain: '#ffffff', textMuted: '#cbd5e1', spotlight: '#38bdf8',
      success: '#10b981', warning: '#fbbf24', error: '#f87171', autoText: true
    }
  }
];

export function hexToRgb(hex) {
  const m = /^#?([a-f\d]{2})([a-f\d]{2})([a-f\d]{2})$/i.exec(hex || '');
  return m ? { r: parseInt(m[1], 16), g: parseInt(m[2], 16), b: parseInt(m[3], 16) } : { r: 27, g: 34, b: 45 };
}

export function rgbToHex(r, g, b) {
  const clamp = (n) => Math.max(0, Math.min(255, Math.round(n)));
  return '#' + [clamp(r), clamp(g), clamp(b)].map(x => x.toString(16).padStart(2, '0')).join('');
}

export function shiftHexBrightness(hex, delta) {
  const { r, g, b } = hexToRgb(hex);
  return rgbToHex(r + delta, g + delta, b + delta);
}

export function getRelativeLuminance(hex) {
  const { r, g, b } = hexToRgb(hex);
  const srgb = [r / 255, g / 255, b / 255].map(c => (c <= 0.03928 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4)));
  return 0.2126 * srgb[0] + 0.7152 * srgb[1] + 0.0722 * srgb[2];
}

export function computeAutoPaletteForSurface(bgHex, cardHex, accentHex = '#38bdf8') {
  const cardLum = getRelativeLuminance(cardHex || '#252f3e');
  const bgLum = getRelativeLuminance(bgHex || '#1b222d');
  const isLight = (cardLum * 0.65 + bgLum * 0.35) > 0.42;
  return {
    isLight,
    textMain: isLight ? '#0f172a' : '#ffffff',
    textMuted: isLight ? '#334155' : '#cbd5e1',
    textDim: isLight ? '#475569' : '#94a3b8',
    spotlight: accentHex || (isLight ? '#0284c7' : '#38bdf8'),
    success: isLight ? '#047857' : '#10b981',
    warning: isLight ? '#b45309' : '#fbbf24',
    error: isLight ? '#b91c1c' : '#f87171'
  };
}

const DEFAULT_CUSTOM_COLORS = Object.freeze({
  bg: '#1b222d', card: '#252f3e', accent: '#38bdf8',
  textMain: '#ffffff', textMuted: '#cbd5e1', spotlight: '#38bdf8',
  success: '#10b981', warning: '#fbbf24', error: '#f87171', autoText: true
});

function _setInputVal(id, v) {
  const el = document.getElementById(id);
  if (el) el.value = v;
}

export function getSavedCustomColors() {
  try {
    const raw = localStorage.getItem(CUSTOM_THEME_KEY) || localStorage.getItem('wgopilot_custom_colors_v1') || localStorage.getItem('wgopilot_custom_theme');
    if (raw) {
      const parsed = JSON.parse(raw);
      if (parsed && parsed.bg && parsed.card && parsed.accent) {
        const auto = computeAutoPaletteForSurface(parsed.bg, parsed.card, parsed.accent);
        return {
          bg: parsed.bg,
          card: parsed.card,
          accent: parsed.accent,
          textMain: parsed.textMain || auto.textMain,
          textMuted: parsed.textMuted || auto.textMuted,
          spotlight: parsed.spotlight || parsed.accent || auto.spotlight,
          success: parsed.success || auto.success,
          warning: parsed.warning || auto.warning,
          error: parsed.error || auto.error,
          autoText: parsed.autoText !== false
        };
      }
    }
  } catch (e) {}
  return { ...DEFAULT_CUSTOM_COLORS };
}

export function getActivePaletteForModal(themeId) {
  if (themeId === 'custom') return getSavedCustomColors();
  const preset = THEME_PRESETS.find(p => p.id === themeId);
  return preset && preset.defaults ? { ...preset.defaults } : getSavedCustomColors();
}

export function clearCustomCssVars() {
  const props = [
    '--bg-dark', '--bg-sidebar', '--bg-sidebar-header', '--bg-topbar', '--bg-hud',
    '--bg-card', '--bg-card-elevated', '--bg-input', '--bg-power-connected',
    '--bg-surface-recessed', '--bg-surface-subtle', '--bg-modal-backdrop',
    '--border-subtle', '--text-main', '--text-muted', '--text-dim',
    '--accent-cyan', '--accent-cyan-glow', '--accent-contrast-text',
    '--spotlight-color', '--spotlight-glow',
    '--status-emerald', '--status-emerald-glow',
    '--status-amber', '--status-coral'
  ];
  props.forEach(p => document.documentElement.style.removeProperty(p));
}

export function applyTheme(themeId, customColors = null) {
  const chosen = themeId || 'titanium';
  state.currentTheme = chosen;
  try {
    localStorage.setItem(THEME_STORAGE_KEY, chosen);
  } catch (e) {}

  clearCustomCssVars();

  if (chosen === 'custom') {
    const c = { ...getSavedCustomColors(), ...(customColors || {}) };
    try {
      localStorage.setItem(CUSTOM_THEME_KEY, JSON.stringify(c));
    } catch (e) {}
    document.documentElement.setAttribute('data-theme', 'custom');
    const auto = computeAutoPaletteForSurface(c.bg, c.card, c.accent);
    const isLight = auto.isLight;
    const { r: br, g: bgG, b: bb } = hexToRgb(c.bg);
    const { r: ar, g: ag, b: ab } = hexToRgb(c.accent);
    const spotHex = c.spotlight || c.accent;
    const { r: sr, g: sg, b: sb } = hexToRgb(spotHex);
    const succHex = c.success || auto.success;
    const { r: er, g: eg, b: eb } = hexToRgb(succHex);
    const warnHex = c.warning || auto.warning;
    const errHex = c.error || auto.error;
    const accentLum = getRelativeLuminance(c.accent);
    const accentContrast = accentLum > 0.34 ? '#040914' : '#ffffff';

    const effTextMain = c.textMain || auto.textMain;
    const effTextMuted = c.textMuted || auto.textMuted;
    const effTextDim = shiftHexBrightness(effTextMuted, isLight ? 24 : -28);

    const rootStyle = document.documentElement.style;
    rootStyle.setProperty('color-scheme', isLight ? 'light' : 'dark');
    rootStyle.setProperty('--bg-dark', c.bg);
    rootStyle.setProperty('--bg-sidebar', shiftHexBrightness(c.bg, isLight ? -12 : -8));
    rootStyle.setProperty('--bg-sidebar-header', shiftHexBrightness(c.bg, isLight ? -20 : -14));
    rootStyle.setProperty('--bg-topbar', `rgba(${br}, ${bgG}, ${bb}, 0.9)`);
    rootStyle.setProperty('--bg-hud', shiftHexBrightness(c.bg, isLight ? -6 : -4));
    rootStyle.setProperty('--bg-card', c.card);
    rootStyle.setProperty('--bg-card-elevated', shiftHexBrightness(c.card, isLight ? -14 : 18));
    rootStyle.setProperty('--bg-input', shiftHexBrightness(c.bg, isLight ? 14 : -10));
    rootStyle.setProperty('--bg-power-connected', isLight ? '#d1fae5' : '#13392c');
    rootStyle.setProperty('--bg-surface-recessed', isLight ? 'rgba(15, 23, 42, 0.055)' : 'rgba(0, 0, 0, 0.24)');
    rootStyle.setProperty('--bg-surface-subtle', isLight ? 'rgba(15, 23, 42, 0.035)' : 'rgba(255, 255, 255, 0.04)');
    rootStyle.setProperty('--bg-modal-backdrop', isLight ? 'rgba(15, 23, 42, 0.48)' : 'rgba(4, 9, 20, 0.78)');
    rootStyle.setProperty('--border-subtle', isLight ? 'rgba(15, 23, 42, 0.14)' : 'rgba(255, 255, 255, 0.12)');
    rootStyle.setProperty('--text-main', effTextMain);
    rootStyle.setProperty('--text-muted', effTextMuted);
    rootStyle.setProperty('--text-dim', effTextDim);
    rootStyle.setProperty('--accent-cyan', c.accent);
    rootStyle.setProperty('--accent-cyan-glow', `rgba(${ar}, ${ag}, ${ab}, 0.25)`);
    rootStyle.setProperty('--accent-contrast-text', accentContrast);
    rootStyle.setProperty('--spotlight-color', spotHex);
    rootStyle.setProperty('--spotlight-glow', `rgba(${sr}, ${sg}, ${sb}, 0.38)`);
    rootStyle.setProperty('--status-emerald', succHex);
    rootStyle.setProperty('--status-emerald-glow', `rgba(${er}, ${eg}, ${eb}, 0.35)`);
    rootStyle.setProperty('--status-amber', warnHex);
    rootStyle.setProperty('--status-coral', errHex);
  } else {
    document.documentElement.style.removeProperty('color-scheme');
    document.documentElement.setAttribute('data-theme', chosen);
  }

  const metaTheme = document.querySelector('meta[name="theme-color"]');
  if (metaTheme) {
    const t = THEME_PRESETS.find(p => p.id === chosen);
    const themeBg = chosen === 'custom'
      ? (customColors?.bg || getSavedCustomColors()?.bg || '#1b222d')
      : (t?.defaults?.bg || t?.bgBase || '#1b222d');
    metaTheme.setAttribute('content', themeBg);
  }
}
window.applyTheme = applyTheme;

export function initTheme() {
  let saved = 'titanium';
  try {
    const oldTheme = localStorage.getItem('wgopilot_theme_v1') || localStorage.getItem('wgopilot_theme');
    if (oldTheme && !localStorage.getItem(THEME_STORAGE_KEY)) {
      localStorage.setItem(THEME_STORAGE_KEY, oldTheme);
    }
    localStorage.removeItem('wgopilot_theme_v1');
    localStorage.removeItem('wgopilot_theme');

    const oldCustom = localStorage.getItem('wgopilot_custom_colors_v1') || localStorage.getItem('wgopilot_custom_theme');
    if (oldCustom && !localStorage.getItem(CUSTOM_THEME_KEY)) {
      localStorage.setItem(CUSTOM_THEME_KEY, oldCustom);
    }
    localStorage.removeItem('wgopilot_custom_colors_v1');
    localStorage.removeItem('wgopilot_custom_theme');

    saved = localStorage.getItem(THEME_STORAGE_KEY) || 'titanium';
  } catch (e) {}
  applyTheme(saved);
  applyCrestTransparency();
  upgradeCockpitIconsInDom();
}

export function openThemeModal() {
  state.themeModal = true;
  document.getElementById('theme-modal-backdrop')?.remove();
  const activeTheme = state.currentTheme || 'titanium';
  const pal = getActivePaletteForModal(activeTheme);
  const savedCustom = getSavedCustomColors();

  const backdrop = document.createElement('div');
  backdrop.id = 'theme-modal-backdrop';
  backdrop.className = 'cockpit-modal-backdrop';
  backdrop.setAttribute('style', 'z-index: 1750;');
  backdrop.innerHTML = `
    <div class="cockpit-modal" role="dialog" aria-modal="true" style="max-width: 620px;">
      <div class="card-header" style="margin-bottom: 12px; padding-bottom: 10px;">
        <div>
          <div class="card-title" style="color: var(--accent-cyan); font-size: 16px;">
            <span>🎨</span> Cockpit Color Theme &amp; Full Signal Customizer
          </div>
          <div style="font-size: 12px; color: var(--text-muted); margin-top: 2px;">
            Every screen, popup, dialog, spotlight border, and message adapts dynamically to your theme.
          </div>
        </div>
        <button type="button" class="hud-toggle-btn modal-close-btn" onclick="window.closeThemeModal()" title="Close (Esc)">✕</button>
      </div>

      <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 8px; letter-spacing: 0.5px;">
        1. Preconfigured Spectrum Themes (Dark ➔ Mid-Tone ➔ Light)
      </div>
      <div class="theme-preset-grid">
        ${THEME_PRESETS.map(p => {
          const sw = p.id === 'custom' ? [savedCustom.bg, savedCustom.card, savedCustom.accent] : p.swatches;
          const isAct = activeTheme === p.id;
          return `
            <button type="button" class="theme-preset-btn ${isAct ? 'active' : ''}" onclick="window.selectThemePreset('${p.id}')">
              <div class="theme-swatch-pair">
                <div class="theme-swatch-half" style="background: ${sw[0]};"></div>
                <div class="theme-swatch-half" style="background: ${sw[1]};"></div>
                <div class="theme-swatch-half" style="background: ${sw[2]};"></div>
              </div>
              <div style="min-width: 0; flex: 1;">
                <div style="font-size: 12.5px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 5px;">
                  <span>${escapeHtml(p.name)}</span>
                  ${isAct ? '<span style="color: var(--status-emerald); font-size: 11px;">✓</span>' : ''}
                </div>
                <div style="font-size: 10.5px; color: var(--text-muted); line-height: 1.3; margin-top: 2px;">
                  ${escapeHtml(p.desc)}
                </div>
              </div>
            </button>
          `;
        }).join('')}
      </div>

      <div style="border-top: 1px solid var(--border-subtle); padding-top: 12px; margin-top: 4px;">
        <div style="display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 8px; margin-bottom: 6px;">
          <div>
            <div style="font-size: 11.5px; font-weight: 800; color: var(--text-main);">
              🛠️ 2. Surfaces, Text, Spotlight Flashing &amp; Message Colors
            </div>
            <div style="font-size: 11px; color: var(--text-dim);">
              Changing any picker activates your Custom Palette. Toggle Auto-Contrast to auto-tune text readability.
            </div>
          </div>
          <div style="display: flex; align-items: center; gap: 8px;">
            <label style="display: inline-flex; align-items: center; gap: 5px; font-size: 11px; font-weight: 700; color: var(--text-muted); cursor: pointer;" title="Automatically adjust Primary, Muted, and Status colors for high readability when you change Background or Card surfaces">
              <input type="checkbox" id="custom-auto-contrast" ${pal.autoText !== false ? 'checked' : ''} onchange="window.updateCustomThemeLive('autoToggle')">
              Auto-Contrast Text
            </label>
            <button type="button" class="hud-toggle-btn" onclick="window.autoTuneCustomColorsNow()" style="padding: 3px 8px; font-size: 10.5px; color: var(--accent-cyan); font-weight: 700;" title="Recalculate optimal text &amp; status contrast for the current Background and Card colors">
              ✨ Auto-Tune
            </button>
          </div>
        </div>

        <div style="font-size: 10.5px; font-weight: 700; text-transform: uppercase; color: var(--text-dim); margin-top: 8px; letter-spacing: 0.4px;">
          Surfaces &amp; Primary Highlight
        </div>
        <div class="theme-custom-row">
          <div class="theme-color-well">
            <label for="custom-color-bg">Background Canvas</label>
            <input type="color" id="custom-color-bg" value="${escapeHtml(pal.bg)}" oninput="window.updateCustomThemeLive('surface')">
          </div>
          <div class="theme-color-well">
            <label for="custom-color-card">Card / Popup Surface</label>
            <input type="color" id="custom-color-card" value="${escapeHtml(pal.card)}" oninput="window.updateCustomThemeLive('surface')">
          </div>
          <div class="theme-color-well">
            <label for="custom-color-accent">Accent &amp; Highlight</label>
            <input type="color" id="custom-color-accent" value="${escapeHtml(pal.accent)}" oninput="window.updateCustomThemeLive('accent')">
          </div>
        </div>

        <div style="font-size: 10.5px; font-weight: 700; text-transform: uppercase; color: var(--text-dim); margin-top: 10px; letter-spacing: 0.4px; display: flex; justify-content: space-between; align-items: center;">
          <span>Typography &amp; Spotlight Border Flashing</span>
          <button type="button" class="hud-toggle-btn" onclick="window.previewThemeSpotlightFlash()" style="padding: 2px 8px; font-size: 10px; color: var(--spotlight-color, var(--accent-cyan)); border-color: var(--spotlight-color, var(--accent-cyan)); font-weight: 700;">
            ⚡ Test Border Flash
          </button>
        </div>
        <div class="theme-custom-row">
          <div class="theme-color-well">
            <label for="custom-color-text-main">Primary Text</label>
            <input type="color" id="custom-color-text-main" value="${escapeHtml(pal.textMain)}" oninput="window.updateCustomThemeLive('manualText')">
          </div>
          <div class="theme-color-well">
            <label for="custom-color-text-muted">Secondary / Muted Text</label>
            <input type="color" id="custom-color-text-muted" value="${escapeHtml(pal.textMuted)}" oninput="window.updateCustomThemeLive('manualText')">
          </div>
          <div class="theme-color-well" id="theme-well-spotlight">
            <label for="custom-color-spotlight">Spotlight Border Flash</label>
            <input type="color" id="custom-color-spotlight" value="${escapeHtml(pal.spotlight || pal.accent)}" oninput="window.updateCustomThemeLive('spotlight')">
          </div>
        </div>

        <div style="font-size: 10.5px; font-weight: 700; text-transform: uppercase; color: var(--text-dim); margin-top: 10px; letter-spacing: 0.4px;">
          General, Warning &amp; Error Message Colors
        </div>
        <div class="theme-custom-row">
          <div class="theme-color-well">
            <label for="custom-color-success">General / Success</label>
            <input type="color" id="custom-color-success" value="${escapeHtml(pal.success)}" oninput="window.updateCustomThemeLive('status')">
          </div>
          <div class="theme-color-well">
            <label for="custom-color-warning">Warning / Caution</label>
            <input type="color" id="custom-color-warning" value="${escapeHtml(pal.warning)}" oninput="window.updateCustomThemeLive('status')">
          </div>
          <div class="theme-color-well">
            <label for="custom-color-error">Error / Danger Alert</label>
            <input type="color" id="custom-color-error" value="${escapeHtml(pal.error)}" oninput="window.updateCustomThemeLive('status')">
          </div>
        </div>

        <!-- Live Readability & Signal Preview Strip -->
        <div id="theme-live-preview-box" style="margin-top: 12px; padding: 10px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 8px;">
          <div>
            <div style="font-size: 12.5px; font-weight: 800; color: var(--text-main);">Live Contrast &amp; Signal Preview</div>
            <div style="font-size: 11px; color: var(--text-muted);">Secondary description text &amp; status badges on your active surface</div>
          </div>
          <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
            <span class="badge-pass" style="font-size: 10.5px; padding: 3px 8px;">🟢 Connected</span>
            <span class="badge-warn" style="font-size: 10.5px; padding: 3px 8px;">🟡 Warning</span>
            <span class="badge-fail" style="font-size: 10.5px; padding: 3px 8px;">🔴 Error Alert</span>
          </div>
        </div>
      </div>

      <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; margin-top: 16px; padding-top: 12px; border-top: 1px solid var(--border-subtle);">
        <button type="button" class="hud-toggle-btn" onclick="window.resetCustomColorsToDefault()" title="Restore Flight Deck Titanium default theme and reset custom colors">
          ↺ Reset to Default (Titanium)
        </button>
        <button type="button" class="hud-toggle-btn" onclick="window.closeThemeModal()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 7px 18px;">
          ✓ Done
        </button>
      </div>
    </div>
  `;
  backdrop.addEventListener('click', (e) => {
    if (e.target === backdrop) closeThemeModal();
  });
  document.body.appendChild(backdrop);
}
window.openThemeModal = openThemeModal;

export function closeThemeModal() {
  state.themeModal = false;
  document.getElementById('theme-modal-backdrop')?.remove();
  if (state.currentRoute === 'settings' || state.cardPopup?.active) renderContentArea();
}
window.closeThemeModal = closeThemeModal;

export function selectThemePreset(themeId) {
  applyTheme(themeId);
  const sel = window.getActiveEl('settings-theme-select');
  if (sel) sel.value = themeId;
  openThemeModal();
}
window.selectThemePreset = selectThemePreset;

export function resetCustomColorsToDefault() {
  try {
    localStorage.removeItem(CUSTOM_THEME_KEY);
  } catch (e) {}
  selectThemePreset('titanium');
  showToast('🎨 Restored Flight Deck Titanium default theme & signal colors.', 'info');
}
window.resetCustomColorsToDefault = resetCustomColorsToDefault;

export function autoTuneCustomColorsNow() {
  const bg = document.getElementById('custom-color-bg')?.value || DEFAULT_CUSTOM_COLORS.bg;
  const card = document.getElementById('custom-color-card')?.value || DEFAULT_CUSTOM_COLORS.card;
  const accent = document.getElementById('custom-color-accent')?.value || DEFAULT_CUSTOM_COLORS.accent;
  const auto = computeAutoPaletteForSurface(bg, card, accent);
  _setInputVal('custom-color-text-main', auto.textMain);
  _setInputVal('custom-color-text-muted', auto.textMuted);
  _setInputVal('custom-color-spotlight', auto.spotlight);
  _setInputVal('custom-color-success', auto.success);
  _setInputVal('custom-color-warning', auto.warning);
  _setInputVal('custom-color-error', auto.error);
  const chk = document.getElementById('custom-auto-contrast');
  if (chk) chk.checked = true;
  updateCustomThemeLive('autoTune');
}
window.autoTuneCustomColorsNow = autoTuneCustomColorsNow;

export function previewThemeSpotlightFlash() {
  const box = document.getElementById('theme-live-preview-box');
  const well = document.getElementById('theme-well-spotlight');
  [box, well].forEach(el => {
    if (!el) return;
    el.classList.remove('search-spotlight-target');
    void el.offsetWidth;
    el.classList.add('search-spotlight-target');
    setTimeout(() => el.classList.remove('search-spotlight-target'), 3400);
  });
}
window.previewThemeSpotlightFlash = previewThemeSpotlightFlash;

export function updateCustomThemeLive(source = 'surface') {
  const bg = document.getElementById('custom-color-bg')?.value || DEFAULT_CUSTOM_COLORS.bg;
  const card = document.getElementById('custom-color-card')?.value || DEFAULT_CUSTOM_COLORS.card;
  const accent = document.getElementById('custom-color-accent')?.value || DEFAULT_CUSTOM_COLORS.accent;
  const autoChk = document.getElementById('custom-auto-contrast');
  let autoText = autoChk ? !!autoChk.checked : true;

  if (source === 'manualText') {
    autoText = false;
    if (autoChk) autoChk.checked = false;
  }

  const auto = computeAutoPaletteForSurface(bg, card, accent);
  let textMain = document.getElementById('custom-color-text-main')?.value || auto.textMain;
  let textMuted = document.getElementById('custom-color-text-muted')?.value || auto.textMuted;
  let spotlight = document.getElementById('custom-color-spotlight')?.value || accent;
  let success = document.getElementById('custom-color-success')?.value || auto.success;
  let warning = document.getElementById('custom-color-warning')?.value || auto.warning;
  let error = document.getElementById('custom-color-error')?.value || auto.error;

  if ((source === 'surface' || source === 'autoToggle') && autoText) {
    textMain = auto.textMain;
    textMuted = auto.textMuted;
    success = auto.success;
    warning = auto.warning;
    error = auto.error;
    _setInputVal('custom-color-text-main', textMain);
    _setInputVal('custom-color-text-muted', textMuted);
    _setInputVal('custom-color-success', success);
    _setInputVal('custom-color-warning', warning);
    _setInputVal('custom-color-error', error);
  }
  if (source === 'accent') {
    spotlight = accent;
    _setInputVal('custom-color-spotlight', spotlight);
  }

  applyTheme('custom', {
    bg, card, accent, textMain, textMuted, spotlight, success, warning, error, autoText
  });
  const sel = window.getActiveEl('settings-theme-select');
  if (sel) sel.value = 'custom';
  document.querySelectorAll('.theme-preset-btn').forEach((btn, idx) => {
    const isCustomBtn = THEME_PRESETS[idx]?.id === 'custom';
    btn.classList.toggle('active', isCustomBtn);
    if (isCustomBtn) {
      const halves = btn.querySelectorAll('.theme-swatch-half');
      if (halves[0]) halves[0].style.background = bg;
      if (halves[1]) halves[1].style.background = card;
      if (halves[2]) halves[2].style.background = accent;
    }
  });
}
window.updateCustomThemeLive = updateCustomThemeLive;

// Check if user is actively typing in an input or if a live benchmark/modal is active

// ---------------------------------------------------------------------------
// Avionics Vector SVG Icon Engine (Zero-CDN, Theme-Adaptive Duotone SVGs)
// ---------------------------------------------------------------------------
export const COCKPIT_SVG_PATHS = {
  cockpit: {
    color: 'var(--accent-cyan)',
    body: '<rect x="3" y="3" width="18" height="18" rx="3" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M7 16v-4M12 16V8M17 16v-6" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/>'
  },
  plane: {
    color: 'var(--accent-cyan)',
    body: '<path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.75" stroke-linejoin="round"/>'
  },
  globe: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="12" cy="12" r="9" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><ellipse cx="12" cy="12" rx="4.2" ry="9" stroke="currentColor" stroke-width="1.6"/><path d="M3.5 9h17M3.5 15h17" stroke="currentColor" stroke-width="1.6" stroke-linecap="round"/>'
  },
  lock: {
    color: 'var(--status-amber)',
    body: '<rect x="4" y="11" width="16" height="10" rx="2.5" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.8"/><path d="M8 11V7a4 4 0 0 1 8 0v4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><circle cx="12" cy="16" r="1.4" fill="currentColor"/>'
  },
  unlock: {
    color: 'var(--text-muted)',
    body: '<rect x="4" y="11" width="16" height="10" rx="2.5" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M8 11V7a4 4 0 0 1 7.4-2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>'
  },
  key: {
    color: 'var(--status-amber)',
    body: '<circle cx="7.5" cy="15.5" r="4.5" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.8"/><path d="m10.7 12.3 9.3-9.3M16 7l3 3M18.5 4.5 21 7" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  folder: {
    color: 'var(--status-amber)',
    body: '<path d="M3 6.5A2.5 2.5 0 0 1 5.5 4h3.9a2 2 0 0 1 1.6.8l1.2 1.7h6.3A2.5 2.5 0 0 1 21 9v8.5a2.5 2.5 0 0 1-2.5 2.5h-13A2.5 2.5 0 0 1 3 17.5v-11z" fill="currentColor" fill-opacity="0.18" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>'
  },
  split: {
    color: 'var(--accent-cyan)',
    body: '<path d="M16 3h5v5M4 20 21 3M21 16v5h-5M15 15l6 6M4 4l5 5" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  shield: {
    color: 'var(--status-emerald)',
    body: '<path d="M12 2.5 4.5 5.8v5.7c0 5.2 3.2 9.8 7.5 11.2 4.3-1.4 7.5-6 7.5-11.2V5.8L12 2.5z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/><path d="m9 12.2 2.1 2.1 4.1-4.1" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  hangar: {
    color: 'var(--status-coral)',
    body: '<path d="M4.9 19.1C3 17.2 2 14.7 2 12s1-5.2 2.9-7.1M19.1 4.9C21 6.8 22 9.3 22 12s-1 5.2-2.9 7.1M7.8 16.2c-1.1-1.1-1.8-2.6-1.8-4.2s.7-3.1 1.8-4.2M16.2 7.8c1.1 1.1 1.8 2.6 1.8 4.2s-.7 3.1-1.8 4.2" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/><circle cx="12" cy="12" r="2.2" fill="currentColor"/><path d="M12 14.2V21" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  },
  gear: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="12" cy="12" r="3.2" fill="currentColor" fill-opacity="0.18" stroke="currentColor" stroke-width="1.8"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 1 1-4 0v-.09A1.65 1.65 0 0 0 9 19.4a1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 1 1 0-4h.09A1.65 1.65 0 0 0 4.6 9a1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 1 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.77 1.02 1.51 1H21a2 2 0 1 1 0 4h-.09a1.65 1.65 0 0 0-1.51 1z" stroke="currentColor" stroke-width="1.65"/>'
  },
  bolt: {
    color: 'var(--status-amber)',
    body: '<path d="M13 2 4 14h7l-1 8 9-12h-7l1-8z" fill="currentColor" fill-opacity="0.2" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/>'
  },
  pulse: {
    color: 'var(--accent-cyan)',
    body: '<path d="M2.5 12h3.8l2.4-6.5 4.2 13 2.8-6.5h5.8" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  wrench: {
    color: 'var(--accent-cyan)',
    body: '<path d="M14.7 6.3a1 1 0 0 0 0 1.4l1.6 1.6a1 1 0 0 0 1.4 0l3.77-3.77a6 6 0 0 1-7.94 7.94l-6.91 6.91a2.12 2.12 0 0 1-3-3l6.91-6.91a6 6 0 0 1 7.94-7.94l-3.76 3.76z" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>'
  },
  bell: {
    color: 'var(--status-amber)',
    body: '<path d="M18 8A6 6 0 0 0 6 8c0 7-3 9-3 9h18s-3-2-3-9" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/><path d="M13.73 21a2 2 0 0 1-3.46 0" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>'
  },
  vault: {
    color: 'var(--accent-cyan)',
    body: '<path d="M19 21H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11l5 5v11a2 2 0 0 1-2 2z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/><path d="M17 21v-8H7v8M7 3v5h8" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  logbook: {
    color: 'var(--status-emerald)',
    body: '<rect x="5" y="3" width="14" height="18" rx="2" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M9 8h6M9 12h6M9 16h4" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>'
  },
  book: {
    color: 'var(--accent-cyan)',
    body: '<path d="M2 4h6a4 4 0 0 1 4 4v13a3 3 0 0 0-3-3H2V4zM22 4h-6a4 4 0 0 0-4 4v13a3 3 0 0 1 3-3h7V4z" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>'
  },
  update: {
    color: 'var(--accent-cyan)',
    body: '<rect x="3" y="3" width="18" height="18" rx="4" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.8"/><path d="m8 12 4-4 4 4M12 8v8" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  sync: {
    color: 'currentColor',
    body: '<path d="M21 12a9 9 0 0 0-15.4-6.4L3 8M3 3v5h5M3 12a9 9 0 0 0 15.4 6.4L21 16M21 21v-5h-5" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  power: {
    color: 'currentColor',
    body: '<path d="M12 2.5v9" stroke="currentColor" stroke-width="2.3" stroke-linecap="round"/><path d="M17.6 5.8a8.5 8.5 0 1 1-11.2 0" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round"/>'
  },
  anchor: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="12" cy="5" r="2.5" stroke="currentColor" stroke-width="1.8"/><path d="M12 7.5V21M5 12H2a10 10 0 0 0 20 0h-3" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  router: {
    color: 'var(--accent-cyan)',
    body: '<rect x="2" y="13" width="20" height="7" rx="2" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.8"/><path d="M6 13V6M18 13V4M6 16.5h.01M10 16.5h.01" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  },
  phone: {
    color: 'var(--accent-cyan)',
    body: '<rect x="6" y="2.5" width="12" height="19" rx="2.5" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M11 18.5h2" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  },
  laptop: {
    color: 'var(--accent-cyan)',
    body: '<rect x="4" y="4" width="16" height="11" rx="2" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M2 18.5h20" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  },
  tv: {
    color: 'var(--accent-cyan)',
    body: '<rect x="2.5" y="4" width="19" height="12.5" rx="2" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M8 20h8M12 16.5V20" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>'
  },
  palette: {
    color: 'var(--accent-cyan)',
    body: '<path d="M12 2a10 10 0 0 0 0 20 2.5 2.5 0 0 0 2.5-2.5c0-.6-.2-1.2-.6-1.6-.4-.4-.6-1-.6-1.6A2.5 2.5 0 0 1 15.8 14H17a5 5 0 0 0 5-5c0-3.9-4.5-7-10-7z" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.8"/><circle cx="7.5" cy="10.5" r="1.2" fill="currentColor"/><circle cx="11.5" cy="7.5" r="1.2" fill="currentColor"/><circle cx="15.5" cy="9.5" r="1.2" fill="currentColor"/>'
  },
  target: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="12" cy="12" r="9" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.8"/><circle cx="12" cy="12" r="5" stroke="currentColor" stroke-width="1.6"/><circle cx="12" cy="12" r="1.8" fill="currentColor"/>'
  },
  tag: {
    color: 'var(--accent-cyan)',
    body: '<path d="M20.6 13.4 13.4 20.6a2 2 0 0 1-2.8 0L3 13V3h10l7.6 7.6a2 2 0 0 1 0 2.8z" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/><circle cx="7.5" cy="7.5" r="1.5" fill="currentColor"/>'
  },
  search: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="11" cy="11" r="7" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.9"/><path d="m20 20-3.8-3.8" stroke="currentColor" stroke-width="2" stroke-linecap="round"/>'
  },
  flame: {
    color: 'var(--status-coral)',
    body: '<path d="M12 2.5c1.5 3.5 5 5.2 5 9.8a5 5 0 0 1-10 0c0-2.6 1.5-4.8 2.8-6.3.5 1.8 1.8 2.5 2.2 2.5.4-1.8 0-4.2 0-6z" fill="currentColor" fill-opacity="0.2" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>'
  },
  clock: {
    color: 'var(--accent-cyan)',
    body: '<circle cx="12" cy="12" r="9" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M12 7v5l3.2 2" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>'
  },
  info: {
    color: 'currentColor',
    body: '<circle cx="12" cy="12" r="9" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.8"/><path d="M12 16v-4.5M12 8h.01" stroke="currentColor" stroke-width="2.1" stroke-linecap="round"/>'
  }
};

export function cockpitIcon(name, size = 16, customColor = '') {
  const def = COCKPIT_SVG_PATHS[name] || COCKPIT_SVG_PATHS.cockpit;
  const col = customColor || def.color || 'currentColor';
  return `<svg class="cockpit-svg-icon" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" style="color: ${col};" aria-hidden="true">${def.body}</svg>`;
}
window.cockpitIcon = cockpitIcon;

export const EMOJI_TO_ICON_NAME = {
  '📊': 'cockpit',
  '📈': 'cockpit',
  '✈️': 'plane',
  '🛫': 'plane',
  '🛬': 'plane',
  '🛩️': 'hangar',
  '🚀': 'plane',
  '🌐': 'globe',
  '🌍': 'globe',
  '🧭': 'globe',
  '🔒': 'lock',
  '🔐': 'lock',
  '🔓': 'unlock',
  '🔑': 'key',
  '📁': 'folder',
  '📂': 'folder',
  '🔀': 'split',
  '🔁': 'split',
  '🛡️': 'shield',
  '📡': 'hangar',
  '⚙️': 'gear',
  '⚡': 'bolt',
  '🩺': 'pulse',
  '🧪': 'pulse',
  '🔬': 'pulse',
  '🛠️': 'wrench',
  '🔧': 'wrench',
  '🧹': 'wrench',
  '📏': 'wrench',
  '🔔': 'bell',
  '💾': 'vault',
  '📦': 'vault',
  '📝': 'logbook',
  '📋': 'logbook',
  '📚': 'book',
  '📖': 'book',
  '⬆️': 'update',
  '🔄': 'sync',
  '⏻': 'power',
  '⚓': 'anchor',
  '🖥️': 'router',
  '📱': 'phone',
  '💻': 'laptop',
  '📺': 'tv',
  '🎨': 'palette',
  '🎯': 'target',
  '📌': 'target',
  '🏷️': 'tag',
  '🔍': 'search',
  '👁️': 'search',
  '🔥': 'flame',
  '🧱': 'shield',
  '⏱️': 'clock',
  '🕒': 'clock',
  '⏰': 'clock',
  'ℹ️': 'info',
  '🛰️': 'hangar',
  '🏛️': 'shield',
  '🏥': 'pulse',
  '💓': 'pulse',
  '🚨': 'bell',
  '🪟': 'cockpit',
  '🔗': 'split',
  '📓': 'logbook',
  '📄': 'logbook',
  '📑': 'logbook',
  '🎁': 'tag',
  '⚖️': 'shield',
  '🥷': 'shield',
  '🕸️': 'globe',
  '🐦': 'globe',
  '✉️': 'bell',
  '📤': 'update',
  '📥': 'vault',
  '🗑️': 'flame',
  '➕': 'bolt',
  '🎬': 'tv'
};

export function upgradeCockpitIconsInDom(rootEl = document) {
  try {
    const scope = rootEl || document;
    // 1. Sidebar nav icons, card header first-child icon spans, service card icons, related menu item icons, creator avatar, power icons, and page/modal header icons
    const iconSpans = scope.querySelectorAll(
      '.nav-icon, .card-title > span:first-child, .service-card-title > span:first-child, .card-related-item > span:first-child, .creator-avatar, .power-icon, ' +
      '.cockpit-modal span[style*="font-size: 22px"], .cockpit-modal span[style*="font-size: 20px"], .cockpit-modal span[style*="font-size: 18px"], ' +
      '.docs-layout button > span:first-child, .docs-layout .hud-toggle-btn span[style*="font-size: 15px"], .docs-layout span[style*="font-size: 32px"], .docs-layout span[style*="font-size: 16px"], ' +
      'h2 > span:first-child'
    );
    for (const el of iconSpans) {
      if (el.querySelector('svg') || el.closest('pre, code')) continue;
      const raw = (el.textContent || '').trim();
      const mapped = EMOJI_TO_ICON_NAME[raw];
      if (mapped) {
        const isPower = el.classList.contains('power-icon');
        const isNav = el.classList.contains('nav-icon');
        const isHero = (el.getAttribute('style') || '').includes('32px');
        const sz = isHero ? 26 : (isPower ? 19 : (isNav ? 17 : 18));
        const col = isPower ? 'currentColor' : '';
        el.innerHTML = cockpitIcon(mapped, sz, col);
      }
    }
    // 2. Contextual Help buttons (.card-help-btn)
    const helpBtns = scope.querySelectorAll('.card-help-btn');
    for (const btn of helpBtns) {
      if (btn.querySelector('svg')) continue;
      const txt = (btn.textContent || '').replace('ℹ️', '').trim() || 'Help';
      btn.innerHTML = `${cockpitIcon('info', 13, 'currentColor')} <span>${escapeHtml(txt)}</span>`;
    }
    // 3. Connected DHCP Client device icon boxes (36x36 boxes in Split-Tunneling)
    const devBoxes = scope.querySelectorAll('div[style*="width: 36px"][style*="height: 36px"]');
    for (const box of devBoxes) {
      if (box.querySelector('svg')) continue;
      const raw = (box.textContent || '').trim();
      const mapped = EMOJI_TO_ICON_NAME[raw];
      if (mapped) {
        box.innerHTML = cockpitIcon(mapped, 20, 'var(--accent-cyan)');
      }
    }
    // 4. Card Help & Web Knowledge Base tier headers, Locate/Popup pills, and Avionics Technical Reference accordions (never touching <pre> or <code> CLI docs)
    const helpInlineEls = scope.querySelectorAll('.help-tier-title, .help-locate-btn, .help-popup-btn, details.help-tech-details > summary, #btn-send-note-to-logbook, #btn-send-kb-note-to-logbook, #btn-save-modal-note, #btn-save-doc-note, #btn-jump-full-docs, #btn-download-offline-handbook');
    const emojiEntries = Object.entries(EMOJI_TO_ICON_NAME).sort((a, b) => b[0].length - a[0].length);
    for (const el of helpInlineEls) {
      if (el.querySelector('svg') || el.closest('pre, code')) continue;
      const rawTxt = (el.textContent || '').trim();
      for (const [emo, iconName] of emojiEntries) {
        if (rawTxt.startsWith(emo)) {
          const rest = rawTxt.slice(emo.length).trim();
          const isBtn = el.tagName === 'BUTTON';
          const sz = isBtn ? 13 : 15;
          const col = isBtn ? 'currentColor' : 'var(--accent-cyan)';
          el.innerHTML = `<span style="display:inline-flex;align-items:center;gap:5px;">${cockpitIcon(iconName, sz, col)}<span>${escapeHtml(rest)}</span></span>`;
          break;
        }
      }
    }
  } catch (e) {}
}
window.upgradeCockpitIconsInDom = upgradeCockpitIconsInDom;

window.getTransparentCrestSrc = getTransparentCrestSrc;
window.applyCrestTransparency = applyCrestTransparency;
window.getActivePaletteForModal = getActivePaletteForModal;
window.clearCustomCssVars = clearCustomCssVars;
window.initTheme = initTheme;
