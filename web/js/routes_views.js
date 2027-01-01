import { ubus } from './api.js';
import { DOCS_TOPICS, ensureDocsLoaded, COCKPIT_DEFAULTS, getDynamicLanSubnetExample, getDynamicServerDefaultDns, state, isCardOpen, isRouteSectionVisible, renderCardHeader, renderRouteFilterAndExpandHeader, escapeHtml, escapeJsAttr, formatBytes, saveNoteWithConcurrency } from './state.js';
import { CARD_POPUP_META, renderRelatedMenuBtn, renderInboundNatNoticeBanner, renderConnectedCardsHelpBox, getAutomatedProviderIds, getProviderMeta, providerSupportsPools, providerSupportsTokens, providerSupportsOpenVpn } from './catalogs.js';
import { showToast, showCockpitConfirm, showCockpitPrompt, downloadBlobFile } from './ui_dialogs.js';
import { renderBottleneckCard, renderDeviceInspectorPanel } from './diagnostics_tools.js';
import { renderTopicWithHighlights, decorateHtmlWithGlossaryTerms } from './modals_and_search.js';

const toggleKillSwitch = (...args) => window.toggleKillSwitch(...args);
const toggleDoubleHop = (...args) => window.toggleDoubleHop(...args);
const handleFilesUpload = (...args) => window.handleFilesUpload(...args);
const runSpeedtest = (...args) => window.runSpeedtest(...args);
const runLeakTest = (...args) => window.runLeakTest(...args);
const createBackup = (...args) => window.createBackup(...args);
const restoreBackup = (...args) => window.restoreBackup(...args);
const downloadBackup = (...args) => window.downloadBackup(...args);
const uploadBackupFile = (...args) => window.uploadBackupFile(...args);
const deleteBackup = (...args) => window.deleteBackup(...args);
const toggleServer = (...args) => window.toggleServer(...args);
const addServerClient = (...args) => window.addServerClient(...args);
const removeServerClient = (...args) => window.removeServerClient(...args);
const openClientModal = (...args) => window.openClientModal(...args);
const toggleNotificationMaster = (...args) => window.toggleNotificationMaster(...args);
const selectNotificationService = (...args) => window.selectNotificationService(...args);
const saveNotificationConfig = (...args) => window.saveNotificationConfig(...args);
const testNotificationAlert = (...args) => window.testNotificationAlert(...args);
const setWizardStep = (...args) => window.setWizardStep(...args);
const setWizardProvider = (...args) => window.setWizardProvider(...args);
const finishSetupWizard = (...args) => window.finishSetupWizard(...args);
const getRouteTitle = (...args) => window.getRouteTitle(...args);
const renderContentArea = (...args) => window.renderContentArea(...args);

export function formatEndpointHostPort(ep, port) {
  const host = String(ep ?? '').trim();
  const p = String(port ?? '').trim();
  if (!host) return 'Loading...';
  const formattedHost = (host.includes(':') && !host.startsWith('[')) ? `[${host}]` : host;
  return p ? `${formattedHost}:${p}` : formattedHost;
}
window.formatEndpointHostPort = formatEndpointHostPort;

window.generateSecretNtfyTopic = function generateSecretNtfyTopic(inputId, isPeer = false) {
  const bytes = new Uint8Array(6);
  if (typeof crypto !== 'undefined' && typeof crypto.getRandomValues === 'function') {
    crypto.getRandomValues(bytes);
  } else {
    for (let i = 0; i < bytes.length; i++) bytes[i] = Math.floor(Math.random() * 256);
  }
  const suffix = Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');
  const discreet = Boolean(state.status?.discreet_mode || state.settings?.discreet_mode);
  const prefix = discreet ? (isPeer ? 'peer-ch' : 'relay-ch') : (isPeer ? 'vpn-peers' : 'wgop-alerts');
  const topic = `${prefix}-${suffix}`;
  const inp = (window.getActiveEl ? window.getActiveEl(inputId) : null) || document.getElementById(inputId);
  if (inp) {
    inp.value = topic;
    inp.dispatchEvent(new Event('input', { bubbles: true }));
    inp.focus({ preventScroll: true });
  }
  showToast(`🎲 Generated secret topic "${topic}". Save Notification Preferences to apply.`, 'info');
};

window.openTravelCapsuleFromBackupUI = async function openTravelCapsuleFromBackupUI() {
  const isAcked = typeof window.isStealthSafetyAcked === 'function'
    ? window.isStealthSafetyAcked()
    : (() => {
        if (typeof state.status?.stealth_ack === 'boolean') return state.status.stealth_ack;
        if (typeof state.settings?.stealth_ack === 'boolean') return state.settings.stealth_ack;
        let lsSys = '';
        let lsOld = '';
        try {
          if (typeof localStorage !== 'undefined') {
            lsSys = localStorage.getItem('sys_gw_safety_ack') || '';
            lsOld = localStorage.getItem('wgopilot_stealth_ack') || '';
          }
        } catch (_) {}
        return lsSys === '1' || lsOld === '1';
      })();
  if (!isAcked) {
    showToast('Please review and acknowledge the Safety Briefing in Settings → Travel & Privacy Suite before opening Travel Capsule.', 'warning');
    if (typeof window.selectRouteSection === 'function') {
      await window.selectRouteSection('settings', 'settings-sec-stealth');
    } else if (typeof window.navigate === 'function') {
      if (!state.routeSection) state.routeSection = {};
      state.routeSection.settings = 'settings-sec-stealth';
      await window.navigate('settings');
    }
    setTimeout(() => {
      const btn = document.getElementById('btn-open-stealth-briefing');
      if (btn) {
        btn.scrollIntoView({ behavior: 'smooth', block: 'center' });
        btn.focus({ preventScroll: true });
      }
    }, 180);
    return;
  }
  if (typeof window.openTravelCapsuleModal === 'function') {
    window.openTravelCapsuleModal();
  }
};

// ==============================================================================
// WGOPilot™ — Secondary Route Views (Notes, Help, Speedtest, Leak Audit, Backup, Server, Alerts, Setup)
// Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
// ==============================================================================

const MAX_LOGBOOK_CHARS = 65536;

function parseNoteSubtopics(content) {
  const text = String(content || '');
  const lines = text.split('\n');
  const subtopics = [];
  let offset = 0;
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const m = line.match(/^##\s+(.+?)\s*$/);
    if (m) {
      if (subtopics.length > 0) {
        subtopics[subtopics.length - 1].sectionEnd = offset;
      }
      subtopics.push({
        title: m[1],
        lineIndex: i,
        charStart: offset,
        headingEnd: offset + line.length,
        sectionEnd: text.length
      });
    }
    offset += line.length + 1;
  }
  return subtopics;
}

function splitPageIntoSections(rawPageText) {
  const text = String(rawPageText || '');
  const subs = parseNoteSubtopics(text);
  if (subs.length === 0) {
    return { mainNote: text, subtopics: [] };
  }
  const mainNote = text.slice(0, subs[0].charStart).replace(/\n+$/, '');
  const subtopics = subs.map((s) => {
    const rawBody = text.slice(s.headingEnd, s.sectionEnd);
    const body = rawBody.replace(/^\r?\n/, '').replace(/\n+$/, '');
    return { title: s.title, body };
  });
  return { mainNote, subtopics };
}

function serializePageSections(mainNote, subtopics) {
  const blocks = [];
  const cleanMain = String(mainNote || '').replace(/\n+$/, '');
  if (cleanMain.length > 0) {
    blocks.push(cleanMain);
  }
  for (const s of (subtopics || [])) {
    const cleanBody = String(s.body || '').replace(/^\r?\n/, '').replace(/\n+$/, '');
    blocks.push(cleanBody.length > 0 ? `## ${s.title}\n${cleanBody}` : `## ${s.title}\n`);
  }
  return blocks.join('\n\n');
}

function buildUpdatedFullPageText(rawPageText, activeSubtopic, newSectionText) {
  const parsed = splitPageIntoSections(rawPageText);
  if (!activeSubtopic) {
    parsed.mainNote = String(newSectionText ?? '');
  } else {
    const found = parsed.subtopics.find(s => s.title === activeSubtopic);
    if (found) {
      found.body = String(newSectionText ?? '');
    } else {
      parsed.subtopics.push({ title: activeSubtopic, body: String(newSectionText ?? '') });
    }
  }
  return serializePageSections(parsed.mainNote, parsed.subtopics);
}

function formatPageSizeBadgeText(charCount) {
  const n = Math.max(0, Number(charCount) || 0);
  if (n === 0) return '0 / 64 KB';
  const kb = n / 1024;
  if (kb < 0.1) return '0.1 / 64 KB';
  return `${kb.toFixed(1)} / 64 KB`;
}

async function verifyLogbookPageSizeOrNotify(topic, fullPageText) {
  const len = String(fullPageText || '').length;
  if (len <= MAX_LOGBOOK_CHARS) return true;
  const overBy = len - MAX_LOGBOOK_CHARS;
  await showCockpitConfirm(
    `The total size of page "${topic}" (including its subtopics) is ${formatPageSizeBadgeText(len)} (${len.toLocaleString()} characters), which exceeds the maximum 64 KB (${MAX_LOGBOOK_CHARS.toLocaleString()} characters) page limit by ${overBy.toLocaleString()} characters.\n\nThe app cannot save the note as-is. Please shorten this note or move part of it to a separate Logbook page.`,
    {
      title: '⚠️ Page Size Limit Exceeded (64 KB Max)',
      confirmText: 'Understood',
      hideCancel: true,
      danger: true
    }
  );
  return false;
}

function getNoteContentForTopic(topic, activeTopic, curContent) {
  if (topic === activeTopic) return String(curContent || '');
  const rawList = Array.isArray(state.notes?.list) ? state.notes.list : [];
  const found = rawList.find(item => (typeof item === 'object' && item && item.topic === topic));
  return String(found?.content ?? found?.preview ?? '');
}

function scrollTextareaToCharAndCenter(textarea, charStart, matchLen = 0) {
  if (!textarea) return;
  const text = textarea.value || '';
  const safeStart = Math.max(0, Math.min(charStart, text.length));
  const safeEnd = Math.max(safeStart, Math.min(safeStart + Math.max(0, matchLen), text.length));
  const beforeLines = text.slice(0, safeStart).split('\n').length - 1;
  const style = window.getComputedStyle(textarea);
  const lineHeight = parseFloat(style.lineHeight) || 20;
  const targetScrollTop = Math.max(0, (beforeLines * lineHeight) - (textarea.clientHeight / 2) + lineHeight);
  textarea.focus();
  textarea.setSelectionRange(safeStart, safeEnd);
  textarea.scrollTop = targetScrollTop;
}

function buildLogbookSearchResults(query, allTopics, activeTopic, curContent) {
  const q = String(query || '').trim();
  if (!q) return [];
  const qLower = q.toLowerCase();
  const results = [];

  const searchInSection = (topic, subTitle, sectionText) => {
    const sLower = sectionText.toLowerCase();
    let searchIdx = 0;
    let foundAny = false;
    while (qLower.length > 0 && searchIdx <= sLower.length) {
      const idx = sLower.indexOf(qLower, searchIdx);
      if (idx === -1) break;
      foundAny = true;
      const lineNum = sectionText.slice(0, idx).split('\n').length;
      const snipStart = Math.max(0, idx - 42);
      const snipEnd = Math.min(sectionText.length, idx + q.length + 52);
      const before = sectionText.slice(snipStart, idx).replace(/\n+/g, ' ↵ ');
      const matchTxt = sectionText.slice(idx, idx + q.length).replace(/\n+/g, ' ');
      const after = sectionText.slice(idx + q.length, snipEnd).replace(/\n+/g, ' ↵ ');
      const snippetHtml = `${snipStart > 0 ? '…' : ''}${escapeHtml(before)}<mark style="background: rgba(56, 189, 248, 0.32); color: var(--text-main); padding: 1px 4px; border-radius: 3px; font-weight: 800; border: 1px solid rgba(56, 189, 248, 0.65);">${escapeHtml(matchTxt)}</mark>${escapeHtml(after)}${snipEnd < sectionText.length ? '…' : ''}`;
      results.push({
        topic,
        subtopic: subTitle,
        charStart: idx,
        matchLen: q.length,
        lineNum,
        snippetHtml
      });
      searchIdx = idx + Math.max(1, q.length);
      if (results.length >= 75) break;
    }
    return foundAny;
  };

  for (const topic of allTopics) {
    const content = getNoteContentForTopic(topic, activeTopic, curContent);
    const parsed = splitPageIntoSections(content);
    let foundInTopic = false;
    if (parsed.mainNote) {
      if (searchInSection(topic, '', parsed.mainNote)) foundInTopic = true;
    }
    for (const sub of parsed.subtopics) {
      if (results.length >= 75) break;
      const matchedBody = searchInSection(topic, sub.title, sub.body || '');
      if (matchedBody) {
        foundInTopic = true;
      } else if (sub.title.toLowerCase().includes(qLower)) {
        foundInTopic = true;
        results.push({
          topic,
          subtopic: sub.title,
          charStart: 0,
          matchLen: 0,
          lineNum: 1,
          snippetHtml: `<span style="color: var(--text-muted);">Subtopic title matches <mark style="background: rgba(56, 189, 248, 0.32); color: var(--text-main); padding: 1px 4px; border-radius: 3px; font-weight: 800;">${escapeHtml(q)}</mark></span>`
        });
      }
    }

    if (!foundInTopic && topic.toLowerCase().includes(qLower)) {
      results.push({
        topic,
        subtopic: '',
        charStart: 0,
        matchLen: 0,
        lineNum: 1,
        snippetHtml: `<span style="color: var(--text-muted);">Page title matches <mark style="background: rgba(56, 189, 248, 0.32); color: var(--text-main); padding: 1px 4px; border-radius: 3px; font-weight: 800;">${escapeHtml(q)}</mark></span>`
      });
    }
  }
  return results;
}

window.syncActiveLogbookEditorToState = function() {
  const ed = document.getElementById('logbook-note-editor');
  if (!ed || state.currentRoute !== 'notes') return;
  const activeSub = state.notes.activeSubtopic || '';
  state.notes.currentContent = buildUpdatedFullPageText(
    state.notes.currentContent || '',
    activeSub,
    ed.value
  );
};

window.checkUnsavedLogbookNote = async function() {
  if (state.currentRoute !== 'notes') return true;
  const ed = document.getElementById('logbook-note-editor');
  if (ed && ed.hasAttribute('data-initial-val') && typeof window.isControlModifiedByUser === 'function' && !window.isControlModifiedByUser(ed)) {
    const curState = String(state.notes.currentContent ?? '');
    const savState = String(state.notes.savedContent ?? curState);
    if (curState === savState) return true;
  }
  window.syncActiveLogbookEditorToState();
  const current = String(state.notes.currentContent ?? '');
  const saved = String(state.notes.savedContent ?? current);
  if (current === saved) return true;

  const topic = state.notes.activeTopic || 'general';
  const activeSub = state.notes.activeSubtopic || '';
  const label = activeSub ? `${topic} ▸ ${activeSub}` : topic;

  const shouldSave = await showCockpitConfirm(
    `You have unsaved changes in your Logbook note for "${label}".\n\nWould you like to save your note before leaving, or continue without saving?`,
    {
      title: '📝 Unsaved Logbook Note',
      confirmText: '💾 Save Note & Continue',
      cancelText: 'Don\'t Save & Continue',
      danger: false
    }
  );

  if (shouldSave) {
    if (!(await verifyLogbookPageSizeOrNotify(topic, current))) {
      return false;
    }
    try {
      const outcome = await saveNoteWithConcurrency(topic, current);
      if (!outcome.ok) {
        if (!outcome.conflict && !outcome.busy) {
          showToast(`Failed to save note: ${outcome.message}`, 'error');
        }
        return false;
      }
      state.notes.savedContent = current;
      state.notes._savedTopic = topic;
      const res = await ubus.call('wgopilot', 'listNotes');
      state.notes.list = res?.notes || [];
      showToast(`Note for "${label}" saved to router!`, 'success');
      return true;
    } catch (e) {
      showToast(`Failed to save note: ${e.message}`, 'error');
      return false;
    }
  } else {
    state.notes.currentContent = saved;
    return true;
  }
};

window.selectLogbookPage = async function(topic) {
  const isChanging = state.notes.activeTopic !== topic || Boolean(state.notes.activeSubtopic);
  if (isChanging && !(await window.checkUnsavedLogbookNote())) return;
  state.notes.activeSubtopic = '';
  if (state.notes.activeTopic !== topic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(topic, { skipUnsavedCheck: true });
  } else {
    state.notes.activeTopic = topic;
    renderContentArea();
  }
};

window.saveLogbookCurrentView = async function() {
  const topic = state.notes.activeTopic || 'general';
  const activeSub = state.notes.activeSubtopic || '';
  const ed = document.getElementById('logbook-note-editor');
  const sectionText = ed ? ed.value : '';
  const fullPageText = buildUpdatedFullPageText(state.notes.currentContent || '', activeSub, sectionText);
  if (!(await verifyLogbookPageSizeOrNotify(topic, fullPageText))) {
    return;
  }
  await window.saveCurrentNote(fullPageText);
};

window.clearCurrentNoteKeepPage = async function(topic) {
  const target = topic || state.notes.activeTopic || 'general';
  const activeSub = (state.notes.activeTopic === target && state.notes.activeSubtopic) ? state.notes.activeSubtopic : '';
  const promptMsg = activeSub
    ? `Clear all note text inside subtopic "${activeSub}" while keeping the "${activeSub}" subtopic under page "${target}"?`
    : `Clear the main note text on page "${target}" while keeping the "${target}" page (and any subtopics) in your Logbook?`;
  const confirmed = await showCockpitConfirm(
    promptMsg,
    { title: activeSub ? '🧹 Clear Subtopic Note' : '🧹 Clear Page Note (Keep Page)', confirmText: '🧹 Clear Note', cancelText: 'Cancel', danger: true }
  );
  if (!confirmed) return;
  try {
    const curFull = getNoteContentForTopic(target, state.notes.activeTopic, state.notes.currentContent);
    const updatedFull = buildUpdatedFullPageText(curFull, activeSub, '');
    const outcome = await saveNoteWithConcurrency(target, updatedFull);
    if (!outcome.ok) {
      if (!outcome.conflict && !outcome.busy) {
        showToast(`Failed to clear note: ${outcome.message}`, 'error');
      }
      return;
    }
    if (state.notes.activeTopic === target) {
      state.notes.currentContent = updatedFull;
      state.notes.savedContent = updatedFull;
      state.notes._savedTopic = target;
    }
    const res = await ubus.call('wgopilot', 'listNotes');
    state.notes.list = res?.notes || [];
    showToast(activeSub ? `Cleared note for subtopic "${activeSub}".` : `Cleared note text on "${target}" (page kept).`, 'success');
    renderContentArea();
  } catch (e) {
    showToast(`Failed to clear note: ${e.message}`, 'error');
  }
};

window.addNoteSubtopicUI = async function(topicOverride) {
  const targetTopic = topicOverride || state.notes.activeTopic || 'general';
  if (!(await window.checkUnsavedLogbookNote())) return;
  if (state.notes.activeTopic !== targetTopic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(targetTopic, { skipUnsavedCheck: true });
  }
  const subName = await showCockpitPrompt(
    `Enter a new Subtopic name under page "${targetTopic}":`,
    '',
    { title: `📑 Add Subtopic to "${targetTopic}"`, placeholder: 'e.g., ISP Quirks, Gateway Notes, Port Forwarding', okText: '➕ Add Subtopic' }
  );
  if (!subName || !subName.trim()) return;
  const cleanSub = subName.trim().replace(/^#+\s*/, '');
  const parsed = splitPageIntoSections(state.notes.currentContent || '');
  const existing = parsed.subtopics.find(s => s.title.toLowerCase() === cleanSub.toLowerCase());
  if (existing) {
    state.notes.activeSubtopic = existing.title;
    showToast(`Switched to existing subtopic "${existing.title}".`, 'info');
    renderContentArea();
    return;
  }
  parsed.subtopics.push({ title: cleanSub, body: '' });
  const updated = serializePageSections(parsed.mainNote, parsed.subtopics);
  if (!(await verifyLogbookPageSizeOrNotify(targetTopic, updated))) {
    return;
  }
  try {
    const outcome = await saveNoteWithConcurrency(targetTopic, updated);
    if (!outcome.ok) {
      if (!outcome.conflict && !outcome.busy) {
        showToast(`Could not auto-save subtopic: ${outcome.message}`, 'warning');
      }
      return;
    }
    state.notes.currentContent = updated;
    state.notes.savedContent = updated;
    state.notes._savedTopic = targetTopic;
    state.notes.activeSubtopic = cleanSub;
    const res = await ubus.call('wgopilot', 'listNotes');
    state.notes.list = res?.notes || [];
    showToast(`Subtopic "${cleanSub}" added under "${targetTopic}"!`, 'success');
  } catch (e) {
    showToast(`Could not auto-save subtopic: ${e.message}`, 'warning');
    return;
  }
  renderContentArea();
  setTimeout(() => {
    const newEd = document.getElementById('logbook-note-editor');
    if (newEd) newEd.focus();
  }, 40);
};

window.jumpToNoteSubtopic = async function(topic, subTitle) {
  const targetSub = subTitle || '';
  const isChanging = state.notes.activeTopic !== topic || (state.notes.activeSubtopic || '') !== targetSub;
  if (isChanging && !(await window.checkUnsavedLogbookNote())) return;
  if (state.notes.activeTopic !== topic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(topic, { skipUnsavedCheck: true });
  }
  state.notes.activeSubtopic = targetSub;
  renderContentArea();
  setTimeout(() => {
    const ed = document.getElementById('logbook-note-editor');
    if (ed) ed.focus();
  }, 40);
};

window.deleteNoteSubtopicUI = async function(topic, subTitle) {
  const targetTopic = topic || state.notes.activeTopic || 'general';
  const confirmed = await showCockpitConfirm(
    `Delete subtopic "${subTitle}" and its note from page "${targetTopic}"?\n\nAll other notes and subtopics on "${targetTopic}" will be kept.`,
    { title: '🗑️ Delete Subtopic', confirmText: '🗑️ Delete Subtopic', cancelText: 'Cancel', danger: true }
  );
  if (!confirmed) return;
  if (state.notes.activeTopic !== targetTopic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(targetTopic, { skipUnsavedCheck: true });
  }
  const parsed = splitPageIntoSections(state.notes.currentContent || '');
  parsed.subtopics = parsed.subtopics.filter(s => s.title !== subTitle);
  if (state.notes.activeSubtopic === subTitle) {
    state.notes.activeSubtopic = '';
  }
  const updated = serializePageSections(parsed.mainNote, parsed.subtopics);
  await window.saveCurrentNote(updated);
};

window.renameLogbookPageUI = async function(oldTopic) {
  const target = oldTopic || state.notes.activeTopic || 'general';
  if (!(await window.checkUnsavedLogbookNote())) return;
  const rawNew = await showCockpitPrompt(
    `Enter a new name for Logbook page "${target}" (letters, numbers, hyphens, or underscores):`,
    target,
    { title: `✏️ Rename Logbook Page ("${target}")`, placeholder: 'e.g. gateway-notes, isp_quirks', okText: '💾 Rename Page' }
  );
  if (rawNew === null) return;
  const cleanNew = window.slugifyUnicodeIdentifier ? window.slugifyUnicodeIdentifier(rawNew, 'page', 64) : rawNew.trim().toLowerCase().replace(/[^a-z0-9_-]/g, '-').replace(/-+/g, '-').replace(/^-|-$/g, '');
  if (!cleanNew || cleanNew.length < 2 || cleanNew.length > 64) {
    showToast('Page name must be 2–64 characters.', 'warning');
    return;
  }
  if (cleanNew === target) return;
  try {
    const res = await ubus.call('wgopilot', 'renameNote', { old_topic: target, new_topic: cleanNew });
    if (res && res.status === 'busy') return;
    if (res && res.status === 'error') {
      showToast(res.message || 'Could not rename Logbook page.', 'error');
      return;
    }
    const listRes = await ubus.call('wgopilot', 'listNotes');
    state.notes.list = listRes?.notes || [];
    if (state.notes.activeTopic === target) {
      state.notes.activeTopic = cleanNew;
      state.notes._savedTopic = cleanNew;
    }
    showToast(`✓ Renamed Logbook page "${target}" to "${cleanNew}"!`, 'success');
    renderContentArea();
  } catch (e) {
    showToast('Failed to rename page: ' + e.message, 'error');
  }
};

window.renameNoteSubtopicUI = async function(topic, oldSubTitle) {
  const targetTopic = topic || state.notes.activeTopic || 'general';
  if (!(await window.checkUnsavedLogbookNote())) return;
  if (state.notes.activeTopic !== targetTopic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(targetTopic, { skipUnsavedCheck: true });
  }
  const rawNew = await showCockpitPrompt(
    `Enter a new name for subtopic "${oldSubTitle}" under page "${targetTopic}":`,
    oldSubTitle,
    { title: `✏️ Rename Subtopic ("${oldSubTitle}")`, placeholder: 'e.g. ISP Quirks, Gateway Notes', okText: '💾 Rename Subtopic' }
  );
  if (rawNew === null) return;
  const cleanSub = rawNew.trim().replace(/^#+\s*/, '');
  if (!cleanSub || cleanSub === oldSubTitle) return;
  const parsed = splitPageIntoSections(state.notes.currentContent || '');
  if (parsed.subtopics.some(s => s.title.toLowerCase() === cleanSub.toLowerCase() && s.title !== oldSubTitle)) {
    showToast(`A subtopic named "${cleanSub}" already exists on page "${targetTopic}".`, 'warning');
    return;
  }
  const targetSub = parsed.subtopics.find(s => s.title === oldSubTitle);
  if (!targetSub) return;
  const prevSubTitle = state.notes.activeSubtopic;
  targetSub.title = cleanSub;
  if (state.notes.activeSubtopic === oldSubTitle) {
    state.notes.activeSubtopic = cleanSub;
  }
  const updated = serializePageSections(parsed.mainNote, parsed.subtopics);
  const savedOk = await window.saveCurrentNote(updated);
  if (savedOk) {
    showToast(`✓ Renamed subtopic to "${cleanSub}"!`, 'success');
  } else {
    state.notes.activeSubtopic = prevSubTitle;
  }
};

export function formatReadablePageSections(pageTopic, rawPageText, pageNumber = 1) {
  const parsed = splitPageIntoSections(rawPageText || '');
  const lines = [];
  const mainBody = (parsed.mainNote || '').trim();
  lines.push('======================================================================');
  lines.push(`SECTION ${pageNumber}: PAGE "${pageTopic}" — Overview`);
  lines.push('======================================================================');
  lines.push(mainBody || '(No overview note recorded on this page.)');
  lines.push('');
  (parsed.subtopics || []).forEach((sub, idx) => {
    lines.push('----------------------------------------------------------------------');
    lines.push(`SECTION ${pageNumber}.${idx + 1}: PAGE "${pageTopic}" › SUBTOPIC "${sub.title}"`);
    lines.push('----------------------------------------------------------------------');
    lines.push((sub.body || '').trim() || '(Empty subtopic note)');
    lines.push('');
  });
  return lines.join('\r\n');
}
window.formatReadablePageSections = formatReadablePageSections;

export function triggerTextFileDownload(filename, textContent) {
  const normalized = String(textContent || '').replace(/\r?\n/g, '\r\n');
  downloadBlobFile(filename, normalized, 'text/plain;charset=utf-8', 0);
}
window.triggerTextFileDownload = triggerTextFileDownload;

window.downloadActiveLogbookNote = function() {
  window.syncActiveLogbookEditorToState();
  const topic = state.notes.activeTopic || 'general';
  const sub = state.notes.activeSubtopic || '';
  const ed = document.getElementById('logbook-note-editor');
  const curText = ed ? ed.value : '';
  const dateStamp = new Date().toISOString().slice(0, 10);
  if (sub) {
    const safeSub = sub.toLowerCase().replace(/[^a-z0-9_-]+/g, '-').replace(/^-|-$/g, '') || 'subtopic';
    const header = [
      '======================================================================',
      `WGOPilot™ Pilot's Logbook — Individual Subtopic Note`,
      `SECTION 1.1: PAGE "${topic}" › SUBTOPIC "${sub}"`,
      `Exported: ${new Date().toLocaleString()}`,
      '======================================================================',
      '',
      curText.trim() || '(Empty note)',
      ''
    ].join('\r\n');
    triggerTextFileDownload(`wgopilot-note-${topic}-${safeSub}-${dateStamp}.txt`, header);
    showToast(`📥 Downloaded note for "${topic} › ${sub}"!`, 'success');
  } else {
    const fullPage = state.notes.currentContent || curText || '';
    const header = [
      '======================================================================',
      `WGOPilot™ Pilot's Logbook — Page Export ("${topic}")`,
      `Exported: ${new Date().toLocaleString()}`,
      '======================================================================',
      '',
      formatReadablePageSections(topic, fullPage, 1)
    ].join('\r\n');
    triggerTextFileDownload(`wgopilot-note-${topic}-${dateStamp}.txt`, header);
    showToast(`📥 Downloaded Logbook page "${topic}"!`, 'success');
  }
};

window.exportAllLogbookNotes = async function() {
  window.syncActiveLogbookEditorToState();
  try {
    const res = await ubus.call('wgopilot', 'listNotes').catch(() => null);
    if (res?.notes) state.notes.list = res.notes;
  } catch (e) {}
  const rawList = Array.isArray(state.notes.list) ? state.notes.list : [];
  if (rawList.length === 0) {
    showToast('No Logbook notes found to export.', 'warning');
    return;
  }
  const dateStamp = new Date().toISOString().slice(0, 10);
  const out = [
    '######################################################################',
    'WGOPilot™ — COMPLETE PILOT\'S LOGBOOK & PERSONAL NOTES EXPORT',
    `Exported: ${new Date().toLocaleString()} • Total Pages: ${rawList.length}`,
    '######################################################################',
    ''
  ];
  rawList.forEach((item, idx) => {
    const t = typeof item === 'string' ? item : item.topic;
    const body = (t === state.notes.activeTopic)
      ? (state.notes.currentContent || '')
      : (typeof item === 'object' ? (item.content ?? item.preview ?? '') : '');
    out.push(formatReadablePageSections(t, body, idx + 1));
  });
  triggerTextFileDownload(`wgopilot-logbook-all-notes-${dateStamp}.txt`, out.join('\r\n'));
  showToast(`📥 Exported all ${rawList.length} Logbook page(s) with numbered sections!`, 'success');
};

window.updateDocNoteCounter = function(el) {
  const txt = el ? el.value : '';
  const len = txt.length;
  const over = len > MAX_LOGBOOK_CHARS;
  const badge = document.getElementById('doc-note-char-count');
  if (badge) {
    badge.style.color = over ? 'var(--status-coral)' : 'var(--text-dim)';
    badge.style.fontWeight = over ? '800' : '400';
    badge.innerText = `${len.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} chars (${formatPageSizeBadgeText(len)})`;
  }
};

window.copyDocNote = function() {
  const ed = document.getElementById('doc-note-editor');
  const txt = ed ? ed.value : (state.docNoteContent || '');
  if (!txt) {
    showToast('Note is empty — nothing to copy.', 'warning');
    return;
  }
  window.copyTextToClipboard(txt, '📋 Copied Help note to clipboard!');
};

window.clearDocNote = async function() {
  const topic = state.selectedWebDocTopic || 'quick-start';
  const ed = document.getElementById('doc-note-editor');
  if (!ed || (!ed.value && !state.docNoteContent)) {
    showToast('Note is already empty.', 'info');
    return;
  }
  if (!(await showCockpitConfirm(`Clear your personal note for Help topic "${topic}"?`, { title: '🧹 Clear Help Note', confirmText: '🧹 Clear Note', danger: true }))) return;
  ed.value = '';
  window.updateDocNoteCounter(ed);
  await window.saveDocNote();
};

window.downloadDocNote = function() {
  const topic = state.selectedWebDocTopic || 'quick-start';
  const ed = document.getElementById('doc-note-editor');
  const txt = ed ? ed.value : (state.docNoteContent || '');
  if (!txt.trim()) {
    showToast('Note is empty — enter some text before downloading.', 'warning');
    return;
  }
  const dateStamp = new Date().toISOString().slice(0, 10);
  const content = [
    '======================================================================',
    `WGOPilot™ Knowledge Base Personal Note — Topic: "${topic}"`,
    `Exported: ${new Date().toLocaleString()}`,
    '======================================================================',
    '',
    txt.trim(),
    ''
  ].join('\r\n');
  triggerTextFileDownload(`wgopilot-kb-note-${topic}-${dateStamp}.txt`, content);
  showToast(`📥 Downloaded note for "${topic}"!`, 'success');
};

window.runLogbookSearch = function(query) {
  state.notes.searchQuery = String(query || '');
  state.notes.activeMatchIdx = 0;
  const ed = document.getElementById('logbook-note-editor');
  if (ed) {
    state.notes.currentContent = buildUpdatedFullPageText(
      state.notes.currentContent || '',
      state.notes.activeSubtopic || '',
      ed.value
    );
  }
  renderContentArea();
  setTimeout(() => {
    const inp = document.getElementById('logbook-search-input');
    if (inp) {
      inp.focus();
      const len = inp.value.length;
      inp.setSelectionRange(len, len);
    }
  }, 10);
};

window.clearLogbookSearch = function() {
  state.notes.searchQuery = '';
  state.notes.activeMatch = null;
  state.notes.activeMatchIdx = 0;
  renderContentArea();
};

window.jumpToLogbookSearchResult = async function(idx) {
  const results = state.notes._lastSearchResults || [];
  const item = results[idx];
  if (!item) return;
  const targetSub = item.subtopic || '';
  const isChanging = state.notes.activeTopic !== item.topic || (state.notes.activeSubtopic || '') !== targetSub;
  if (isChanging && !(await window.checkUnsavedLogbookNote())) return;
  state.notes.activeMatchIdx = idx;
  state.notes.activeMatch = item;
  if (state.notes.activeTopic !== item.topic && typeof window.selectNoteTopic === 'function') {
    await window.selectNoteTopic(item.topic, { skipUnsavedCheck: true });
  }
  state.notes.activeSubtopic = targetSub;
  renderContentArea();
  setTimeout(() => {
    const ed = document.getElementById('logbook-note-editor');
    if (ed) {
      scrollTextareaToCharAndCenter(ed, item.charStart, item.matchLen);
    }
  }, 45);
};

window.stepLogbookSearchMatch = async function(delta) {
  const results = state.notes._lastSearchResults || [];
  if (!results.length) return;
  const curIdx = typeof state.notes.activeMatchIdx === 'number' ? state.notes.activeMatchIdx : 0;
  const nextIdx = (curIdx + delta + results.length) % results.length;
  await window.jumpToLogbookSearchResult(nextIdx);
};

// ---------------------------------------------------------------------------
// Knowledge Base Category Grouping & Interactive A-Z Glossary Helpers
// ---------------------------------------------------------------------------
const GLOSSARY_FILTER_PILLS = [
  { id: 'all', label: 'All Terms', tokens: [] },
  { id: 'network', label: '🌐 Network, MTU & DNS', tokens: ['network', 'mtu', 'dns'] },
  { id: 'vpn', label: '🛡️ VPN & Crypto', tokens: ['vpn', 'crypto', 'wireguard', 'openvpn'] },
  { id: 'routing', label: '🔀 Routing & Split-Tunnel', tokens: ['routing', 'split'] },
  { id: 'server', label: '🛩️ Inbound Server & NAT', tokens: ['inbound', 'server', 'nat'] },
  { id: 'cockpit', label: '✈️ Cockpit & Autopilot', tokens: ['cockpit', 'watchdog', 'autopilot'] }
];

function matchesGlossaryCategory(termCategory, filterId) {
  if (!filterId || filterId === 'all') return true;
  const lowCat = String(termCategory || '').toLowerCase();
  const lowFilter = String(filterId || '').toLowerCase();
  if (lowCat === lowFilter) return true;
  const pill = GLOSSARY_FILTER_PILLS.find(p => p.id === filterId || p.label.toLowerCase() === lowFilter);
  if (pill && pill.tokens.length) {
    return pill.tokens.some(tok => lowCat.includes(tok));
  }
  return lowCat.includes(lowFilter);
}

function getFilteredSortedGlossaryTerms() {
  const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
  const searchQ = String(state.glossarySearchQuery || '').trim().toLowerCase();
  const filterCat = String(state.glossaryFilterCategory || 'all');

  return glossaryList
    .filter((t) => {
      if (!t || !t.id) return false;
      if (!matchesGlossaryCategory(t.category, filterCat)) return false;
      if (!searchQ) return true;
      const shortList = Array.isArray(t.shortTerms)
        ? t.shortTerms
        : (typeof t.shortTerms === 'string' ? [t.shortTerms] : []);
      const hay = `${t.term || ''} ${t.id || ''} ${shortList.join(' ')} ${t.category || ''} ${t.definition || ''} ${t.technical || ''}`.toLowerCase();
      return searchQ.split(/\s+/).filter(Boolean).every(tok => hay.includes(tok));
    })
    .slice()
    .sort((a, b) => String(a.term || '').localeCompare(String(b.term || '')));
}

function renderInteractiveGlossaryBodyHtml() {
  const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
  if (!glossaryList.length) return '';
  const filtered = getFilteredSortedGlossaryTerms();
  const highlightedId = String(state.highlightedGlossaryTermId || '');
  const filterCat = String(state.glossaryFilterCategory || 'all');

  return `
    <div style="margin-bottom: 14px; padding: 12px 14px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm);">
      <div style="font-size: 11px; font-weight: 800; text-transform: uppercase; color: var(--accent-cyan); letter-spacing: 0.5px; margin-bottom: 8px;">
        ⚡ A–Z Quick Jump (${filtered.length} Term${filtered.length === 1 ? '' : 's'})
      </div>
      ${filtered.length ? `
        <div style="display: flex; flex-wrap: wrap; gap: 6px;">
          ${filtered.map((t) => {
            const isHi = highlightedId === t.id;
            return `
              <button
                type="button"
                class="hud-toggle-btn"
                onclick="window.focusGlossaryTermCard('${escapeJsAttr(t.id)}')"
                style="font-size: 11.5px; padding: 4px 10px; font-weight: 700; border-radius: 999px; ${isHi ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--text-main); border-color: rgba(0, 180, 216, 0.3);'}"
                title="Jump and center ${escapeHtml(t.term)} on screen"
              >
                ${escapeHtml(t.term)}
              </button>
            `;
          }).join('')}
        </div>
      ` : `
        <div style="font-size: 12.5px; color: var(--text-dim);">
          No glossary terms matched your current filter${filterCat !== 'all' ? ' in this category' : ''}.
        </div>
      `}
    </div>

    <div style="display: flex; flex-direction: column; gap: 14px;">
      ${filtered.map((t) => {
        const isHi = highlightedId === t.id;
        const cardMeta = t.cardId && CARD_POPUP_META[t.cardId] ? CARD_POPUP_META[t.cardId] : null;
        const hasActionBtn = Boolean(cardMeta || t.wizardId);
        const openSettingAction = cardMeta
          ? `window.openCardPopup('${escapeJsAttr(t.cardId)}')`
          : (t.wizardId ? `window.openQuickSetupModal('${escapeJsAttr(t.wizardId)}')` : '');
        const openSettingTitle = cardMeta
          ? `Open ${escapeHtml(cardMeta.title)}`
          : (t.wizardId ? 'Launch Quick Setup Wizard' : '');

        return `
          <div
            id="glossary-card-${escapeHtml(t.id)}"
            class="card glossary-term-card ${isHi ? 'glossary-card-highlighted' : ''}"
            style="padding: 16px 18px; background: var(--bg-surface-recessed);"
          >
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 10px; flex-wrap: wrap; margin-bottom: 12px;">
              <div class="u-flex-center-wrap">
                <span style="font-size: 16px; font-weight: 800; color: var(--text-main);">🔤 ${escapeHtml(t.term)}</span>
                ${t.category ? `<span class="badge-neutral" style="font-size: 10.5px; color: var(--accent-cyan); border: 1px solid rgba(0, 180, 216, 0.35); background: rgba(0, 180, 216, 0.1);">${escapeHtml(t.category)}</span>` : ''}
              </div>
              <div class="u-flex-gap6-wrap">
                <button
                  type="button"
                  class="hud-toggle-btn"
                  onclick="window.focusGlossaryTermCard('${escapeJsAttr(t.id)}')"
                  style="font-size: 11px; padding: 4px 10px; font-weight: 700; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);"
                  title="Center and highlight this term on screen"
                >
                  🎯 Center / Pin
                </button>
                ${hasActionBtn ? `
                  <button
                    type="button"
                    class="hud-toggle-btn"
                    onclick="${openSettingAction}"
                    style="font-size: 11px; padding: 4px 10px; font-weight: 700; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4);"
                    title="${openSettingTitle}"
                  >
                    🪟 Open Setting
                  </button>
                ` : ''}
              </div>
            </div>

            <div style="background: rgba(16, 185, 129, 0.08); border-left: 3px solid var(--status-emerald); padding: 10px 13px; border-radius: var(--radius-sm); margin-bottom: 10px;">
              <div style="font-size: 11.5px; font-weight: 800; color: var(--status-emerald); margin-bottom: 4px;">
                🟢 Definition
              </div>
              <div style="font-size: 13px; color: var(--text-main); line-height: 1.55;">
                ${escapeHtml(t.definition || '')}
              </div>
            </div>

            <div style="background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); padding: 10px 13px; border-radius: var(--radius-sm);">
              <div style="font-size: 11.5px; font-weight: 800; color: var(--accent-cyan); margin-bottom: 4px;">
                🛠️ Technical Description
              </div>
              <div style="font-size: 12.5px; color: var(--text-muted); line-height: 1.55;">
                ${escapeHtml(t.technical || '')}
              </div>
            </div>
          </div>
        `;
      }).join('')}
    </div>
  `;
}

function renderInteractiveGlossaryView() {
  const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
  if (!glossaryList.length) return '';
  const filterCat = String(state.glossaryFilterCategory || 'all');

  return `
    <div id="interactive-glossary-view">
      <div style="padding: 14px 16px; background: rgba(0, 180, 216, 0.05); border: 1.5px solid var(--border-subtle); border-radius: var(--radius-md); margin-bottom: 16px;">
        <div style="display: flex; gap: 8px; align-items: center; flex-wrap: wrap; margin-bottom: 10px;">
          <input
            id="glossary-search-input"
            type="text"
            class="cockpit-input"
            placeholder="🔍 Filter glossary terms (e.g. MTU, CGNAT, Double-NAT, AllowedIPs, Table 100)..."
            value="${escapeHtml(state.glossarySearchQuery || '')}"
            oninput="window.updateGlossaryFilter(this.value)"
            style="flex: 1 1 260px; font-size: 13px; padding: 8px 12px;"
          >
          ${state.glossarySearchQuery ? `
            <button type="button" class="hud-toggle-btn" onclick="const inp = document.getElementById('glossary-search-input'); if (inp) { inp.value = ''; inp.focus(); } window.updateGlossaryFilter('');" style="font-size: 11.5px; padding: 7px 12px; font-weight: 700; color: var(--text-dim);">
              ✕ Clear
            </button>
          ` : ''}
        </div>
        <div style="display: flex; flex-wrap: wrap; gap: 6px;">
          ${GLOSSARY_FILTER_PILLS.map((pill) => {
            const isAct = filterCat === pill.id;
            return `
              <button
                type="button"
                class="hud-toggle-btn"
                onclick="window.setGlossaryCategory('${escapeJsAttr(pill.id)}')"
                style="font-size: 11.5px; padding: 5px 11px; font-weight: 700; ${isAct ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--text-muted);'}"
              >
                ${escapeHtml(pill.label)}
              </button>
            `;
          }).join('')}
        </div>
      </div>

      <div id="glossary-results-container">
        ${renderInteractiveGlossaryBodyHtml()}
      </div>
    </div>
  `;
}

export function toggleKbCategory(catId) {
  if (!state.kbCollapsedCategories) state.kbCollapsedCategories = {};
  state.kbCollapsedCategories[catId] = !state.kbCollapsedCategories[catId];
  renderContentArea();
}
window.toggleKbCategory = toggleKbCategory;

export function updateGlossaryFilter(val) {
  state.glossarySearchQuery = String(val ?? '');
  const box = document.getElementById('glossary-results-container');
  if (box) {
    box.innerHTML = renderInteractiveGlossaryBodyHtml();
  } else {
    renderContentArea();
  }
}
window.updateGlossaryFilter = updateGlossaryFilter;

export function setGlossaryCategory(catId) {
  state.glossaryFilterCategory = catId || 'all';
  renderContentArea();
}
window.setGlossaryCategory = setGlossaryCategory;

export function focusGlossaryTermCard(termId) {
  state.highlightedGlossaryTermId = termId;
  const box = document.getElementById('glossary-results-container');
  if (box) {
    box.innerHTML = renderInteractiveGlossaryBodyHtml();
  } else {
    renderContentArea();
  }
  setTimeout(() => {
    const el = document.getElementById('glossary-card-' + termId);
    if (el) {
      el.scrollIntoView({ behavior: 'smooth', block: 'center' });
    }
  }, 40);
}
window.focusGlossaryTermCard = focusGlossaryTermCard;

export function renderSecondaryRouteContent(container) {
  if (state.currentRoute === 'quick-setup') {
    container.innerHTML = typeof window.renderQuickSetupOverviewHtml === 'function'
      ? window.renderQuickSetupOverviewHtml()
      : '<div class="card" style="padding: 24px;">⏳ Loading Flight Wizards...</div>';
    return;
  }
  if (state.currentRoute === 'notes') {
    const rawList = Array.isArray(state.notes.list)
      ? state.notes.list.map(item => (typeof item === 'string' ? item : item.topic)).filter(Boolean)
      : [];
    const allTopics = rawList.length > 0 ? rawList : ['general'];
    const activeTopic = state.notes.activeTopic && allTopics.includes(state.notes.activeTopic) ? state.notes.activeTopic : allTopics[0];
    const curContent = state.notes.currentContent || '';
    if (state.notes._savedTopic !== activeTopic || state.notes.savedContent === undefined) {
      state.notes.savedContent = curContent;
      state.notes._savedTopic = activeTopic;
    }
    const parsedActive = splitPageIntoSections(curContent);
    const activeSubObj = state.notes.activeSubtopic
      ? parsedActive.subtopics.find(s => s.title === state.notes.activeSubtopic)
      : null;
    if (!activeSubObj && state.notes.activeSubtopic) {
      state.notes.activeSubtopic = '';
    }
    const activeSubtopic = activeSubObj ? activeSubObj.title : '';
    const editorContent = activeSubObj ? activeSubObj.body : parsedActive.mainNote;
    const totalPageChars = curContent.length;
    const isOverLimit = totalPageChars > MAX_LOGBOOK_CHARS;

    const searchQuery = state.notes.searchQuery || '';
    const searchResults = searchQuery.trim()
      ? buildLogbookSearchResults(searchQuery, allTopics, activeTopic, curContent)
      : [];
    state.notes._lastSearchResults = searchResults;
    const activeMatch = (searchQuery.trim() && searchResults.length > 0)
      ? (searchResults[state.notes.activeMatchIdx] || searchResults[0])
      : null;

    container.innerHTML = `
      <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 16px; flex-wrap: wrap; gap: 12px;">
        <div>
          <h2 style="font-size: 19px; font-weight: 800; margin: 0; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
            <span>📝</span> Pilot's Logbook &amp; Personal Notes
            <button type="button" class="card-help-btn" onclick="window.showHelpModal('notes')" title="Learn about Pilot's Logbook &amp; Personal Notes">ℹ️ Help</button>
          </h2>
          <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 4px;">
            Router-persistent engineering logbook with pages and subtopics, automatically preserved across firmware sysupgrades.
          </div>
        </div>
        <div class="u-flex-wrap-gap8">
          <button id="btn-export-all-notes" type="button" class="hud-toggle-btn" onclick="window.exportAllLogbookNotes()" style="font-size: 12px; padding: 6px 14px; font-weight: 700; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);" title="Download all Logbook pages and subtopics in a single .txt file with numbered, human-readable section headers">
            📥 Export All Notes (.txt)
          </button>
          <button id="btn-return-from-notes" class="hud-toggle-btn" onclick="window.navigate(state.helpReturnRoute || 'cockpit')" style="font-size: 12px; padding: 6px 14px; font-weight: 700; color: var(--accent-cyan); border-color: var(--accent-cyan);">
            ⬅️ Return to ${escapeHtml(getRouteTitle(state.helpReturnRoute || 'cockpit'))}
          </button>
        </div>
      </div>

      <!-- Logbook Full-Text Search Bar Across All Pages & Subtopics -->
      <div class="card" style="padding: 12px 16px; margin-bottom: 16px; background: var(--bg-surface-recessed);">
        <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
          <div style="position: relative; flex: 1; min-width: 240px;">
            <input id="logbook-search-input" type="text" class="cockpit-input" value="${escapeHtml(searchQuery)}"
              placeholder="🔍 Search all Logbook pages, subtopics, and notes..."
              oninput="window.runLogbookSearch(this.value)"
              style="width: 100%; padding: 8px 12px; font-size: 13px;" />
          </div>
          ${searchQuery.trim() ? `
            <span style="font-size: 12px; font-weight: 700; color: var(--accent-cyan);">
              ${searchResults.length} ${searchResults.length === 1 ? 'match' : 'matches'}
            </span>
            <button class="hud-toggle-btn" onclick="window.clearLogbookSearch()" style="font-size: 11.5px; padding: 5px 10px;">
              ✕ Clear Search
            </button>
          ` : `
            <span class="u-text-115-dim">
              Tip: Select any search result to jump straight to that Page / Subtopic and center + highlight the phrase.
            </span>
          `}
        </div>

        ${searchQuery.trim() ? `
          <div style="margin-top: 12px; border-top: 1px solid var(--border-subtle); padding-top: 10px; max-height: 210px; overflow-y: auto; display: flex; flex-direction: column; gap: 6px;">
            ${searchResults.length === 0 ? `
              <div style="font-size: 12.5px; color: var(--text-muted); padding: 6px 4px;">
                No Logbook pages or subtopics matched <strong>"${escapeHtml(searchQuery)}"</strong>.
              </div>
            ` : searchResults.map((r, idx) => {
              const isCurMatch = activeMatch === r;
              return `
                <div onclick="window.jumpToLogbookSearchResult(${idx})"
                  style="display: flex; align-items: center; justify-content: space-between; gap: 10px; padding: 8px 12px; border-radius: 6px; cursor: pointer; background: ${isCurMatch ? 'rgba(56, 189, 248, 0.14)' : 'var(--bg-surface-subtle)'}; border: 1px solid ${isCurMatch ? 'rgba(56, 189, 248, 0.5)' : 'var(--border-subtle)'};">
                  <div style="min-width: 0; flex: 1;">
                    <div style="display: flex; align-items: center; gap: 6px; flex-wrap: wrap; margin-bottom: 3px;">
                      <span style="font-size: 12px; font-weight: 800; color: var(--accent-cyan);">📄 ${escapeHtml(r.topic)}</span>
                      ${r.subtopic ? `<span style="font-size: 11.5px; font-weight: 700; color: var(--status-emerald); background: rgba(16, 185, 129, 0.12); padding: 1px 6px; border-radius: 4px;">📑 ${escapeHtml(r.subtopic)}</span>` : ''}
                      <span class="u-text-xs-dim">Line ${r.lineNum}</span>
                    </div>
                    <div style="font-size: 12px; color: var(--text-main); font-family: var(--font-mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
                      ${r.snippetHtml}
                    </div>
                  </div>
                  <span style="font-size: 11.5px; font-weight: 700; color: var(--accent-cyan); white-space: nowrap;">Jump & Highlight ➔</span>
                </div>
              `;
            }).join('')}
          </div>
        ` : ''}
      </div>

      <div class="docs-layout">
        <!-- Sidebar: Note Pages & Nested Subtopics Tree -->
        <div class="card" style="padding: 16px;">
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 12px;">
            <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; letter-spacing: 0.5px;">
              Logbook Pages (${allTopics.length})
            </div>
            <button id="btn-add-note-topic" class="hud-toggle-btn" onclick="window.promptCreateCustomNote()" style="padding: 2px 8px; font-size: 11px; font-weight: 700; color: var(--accent-cyan);">
              ➕ Add Page
            </button>
          </div>
          <div class="u-flex-col-gap6">
            ${allTopics.map(topic => {
              const isPageActive = topic === activeTopic && !activeSubtopic;
              const pageText = getNoteContentForTopic(topic, activeTopic, curContent);
              const pageSubs = parseNoteSubtopics(pageText);
              const pageLen = pageText.length;
              const pageOver = pageLen > MAX_LOGBOOK_CHARS;
              const pageWarn = !pageOver && pageLen > MAX_LOGBOOK_CHARS * 0.8;
              const badgeColor = pageOver ? 'var(--status-coral)' : (pageWarn ? 'var(--status-amber)' : 'var(--text-dim)');
              const badgeBg = pageOver ? 'rgba(239, 68, 68, 0.16)' : (pageWarn ? 'rgba(245, 158, 11, 0.15)' : 'rgba(255, 255, 255, 0.05)');
              return `
                <div style="display: flex; flex-direction: column; gap: 4px;">
                  <div class="hud-toggle-btn ${isPageActive ? 'active' : ''}" role="button" tabindex="0" style="display: flex; align-items: center; justify-content: space-between; gap: 6px; padding: 7px 9px; width: 100%; border-radius: var(--radius-sm); cursor: pointer;" onclick="window.selectLogbookPage(${escapeHtml(JSON.stringify(topic))})">
                    <div style="display: flex; align-items: center; gap: 6px; overflow: hidden; flex: 1; min-width: 0;">
                      <span style="font-size: 14px; flex-shrink: 0;">📄</span>
                      <span style="font-weight: 700; font-size: 12.5px; color: ${isPageActive ? 'var(--accent-cyan)' : 'var(--text-main)'}; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">
                        ${escapeHtml(topic)}
                      </span>
                    </div>
                    <div style="display: flex; align-items: center; gap: 4px; flex-shrink: 0;">
                      <span ${topic === activeTopic ? 'id="active-page-tree-size-badge"' : ''}
                        style="font-size: 10px; font-family: var(--font-mono); padding: 1px 5px; border-radius: 4px; background: ${badgeBg}; color: ${badgeColor}; font-weight: 700; white-space: nowrap;"
                        title="Page size: ${pageLen.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} characters (64 KB max)">
                        ${formatPageSizeBadgeText(pageLen)}
                      </span>
                      <button class="btn-add-subtopic-tree" onclick="event.stopPropagation(); window.addNoteSubtopicUI(${escapeHtml(JSON.stringify(topic))})" title="Add subtopic under '${escapeHtml(topic)}'" style="background: none; border: none; color: var(--accent-cyan); cursor: pointer; padding: 1px 5px; font-size: 13px; font-weight: 900; border-radius: 3px; line-height: 1;" onmouseover="this.style.background='rgba(56,189,248,0.16)'" onmouseout="this.style.background='none'">
                        +
                      </button>
                      <button class="btn-rename-topic" onclick="event.stopPropagation(); window.renameLogbookPageUI(${escapeHtml(JSON.stringify(topic))})" title="Rename page '${escapeHtml(topic)}'" style="background: none; border: none; color: var(--text-dim); cursor: pointer; padding: 1px 4px; font-size: 11.5px; border-radius: 3px; line-height: 1;" onmouseover="this.style.color='var(--accent-cyan)'" onmouseout="this.style.color='var(--text-dim)'">
                        ✏️
                      </button>
                      <button class="btn-del-topic" onclick="event.stopPropagation(); window.deleteNotePage(${escapeHtml(JSON.stringify(topic))})" title="Delete page '${escapeHtml(topic)}'" style="background: none; border: none; color: var(--text-dim); cursor: pointer; padding: 1px 5px; font-size: 12.5px; border-radius: 3px; line-height: 1;" onmouseover="this.style.color='var(--status-coral)'" onmouseout="this.style.color='var(--text-dim)'">
                        ✕
                      </button>
                    </div>
                  </div>
                  ${pageSubs.length > 0 ? `
                    <div style="display: flex; flex-direction: column; gap: 3px; padding-left: 14px; border-left: 2px solid rgba(56, 189, 248, 0.24); margin-left: 10px;">
                      ${pageSubs.map(sub => {
                        const isSubActive = topic === activeTopic && activeSubtopic === sub.title;
                        return `
                          <div onclick="window.jumpToNoteSubtopic(${escapeHtml(JSON.stringify(topic))}, ${escapeHtml(JSON.stringify(sub.title))})"
                            style="display: flex; align-items: center; justify-content: space-between; gap: 6px; padding: 5px 8px; border-radius: 4px; font-size: 11.5px; font-weight: ${isSubActive ? '800' : '600'}; color: ${isSubActive ? 'var(--accent-cyan)' : 'var(--text-muted)'}; background: ${isSubActive ? 'rgba(56, 189, 248, 0.14)' : 'rgba(255,255,255,0.02)'}; border: 1px solid ${isSubActive ? 'rgba(56, 189, 248, 0.45)' : 'transparent'}; cursor: pointer;">
                            <span style="white-space: nowrap; overflow: hidden; text-overflow: ellipsis; flex: 1;">↳ 📑 ${escapeHtml(sub.title)}</span>
                            <div style="display: flex; align-items: center; gap: 2px; flex-shrink: 0;">
                              <button onclick="event.stopPropagation(); window.renameNoteSubtopicUI(${escapeHtml(JSON.stringify(topic))}, ${escapeHtml(JSON.stringify(sub.title))})"
                                title="Rename subtopic '${escapeHtml(sub.title)}'"
                                style="background: none; border: none; color: var(--text-dim); cursor: pointer; padding: 0 4px; font-size: 11px; line-height: 1; border-radius: 3px;"
                                onmouseover="this.style.color='var(--accent-cyan)'"
                                onmouseout="this.style.color='var(--text-dim)'">
                                ✏️
                              </button>
                              <button onclick="event.stopPropagation(); window.deleteNoteSubtopicUI(${escapeHtml(JSON.stringify(topic))}, ${escapeHtml(JSON.stringify(sub.title))})"
                                title="Delete subtopic '${escapeHtml(sub.title)}'"
                                style="background: none; border: none; color: var(--text-dim); cursor: pointer; padding: 0 4px; font-size: 11.5px; line-height: 1; border-radius: 3px;"
                                onmouseover="this.style.color='var(--status-coral)'"
                                onmouseout="this.style.color='var(--text-dim)'">
                                ✕
                              </button>
                            </div>
                          </div>
                        `;
                      }).join('')}
                    </div>
                  ` : ''}
                </div>
              `;
            }).join('')}
          </div>
        </div>

        <!-- Main Editor View -->
        <div class="card" style="padding: 24px; display: flex; flex-direction: column; gap: 14px;">
          <div style="display: flex; align-items: flex-start; justify-content: space-between; flex-wrap: wrap; gap: 12px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 14px;">
            <div>
              <div class="u-flex-center-wrap">
                <span style="font-size: 22px;">${activeSubtopic ? '📑' : '📝'}</span>
                <h3 style="font-size: 18px; font-weight: 800; color: var(--text-main); margin: 0; display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                  <span style="cursor: pointer;" onclick="window.selectLogbookPage(${escapeHtml(JSON.stringify(activeTopic))})" title="View main page note for '${escapeHtml(activeTopic)}'">${escapeHtml(activeTopic)}</span>
                  ${activeSubtopic ? `
                    <span style="color: var(--text-dim); font-weight: 600;">▸</span>
                    <span class="u-text-cyan">${escapeHtml(activeSubtopic)}</span>
                  ` : ''}
                </h3>
                <span class="badge-pass" style="font-size: 10.5px;" title="Router path: ${escapeHtml(COCKPIT_DEFAULTS.PATHS.NOTES)}/${escapeHtml(activeTopic)}.txt">💾 Saved on Router</span>
              </div>
              <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px;">
                ${activeSubtopic
                  ? `Viewing note for subtopic <strong>${escapeHtml(activeSubtopic)}</strong> under page <code>${escapeHtml(activeTopic)}</code>.`
                  : `Viewing main page note for <code>${escapeHtml(activeTopic)}</code>. Click <strong>+</strong> beside the page name in the tree to add a subtopic.`}
              </div>
            </div>
            <div class="u-flex-wrap-gap8">
              <button id="btn-copy-note" class="hud-toggle-btn" style="font-size: 12px; padding: 6px 12px;" title="Copy note text to clipboard">📋 Copy</button>
              <button id="btn-download-single-note" type="button" class="hud-toggle-btn" onclick="window.downloadActiveLogbookNote()" style="font-size: 12px; padding: 6px 12px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);" title="Download this individual note as a .txt file">📥 Download Note</button>
              <button id="btn-clear-note-keep-page" class="hud-toggle-btn" onclick="window.clearCurrentNoteKeepPage(${escapeHtml(JSON.stringify(activeTopic))})" style="font-size: 12px; padding: 6px 12px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.35);" title="${activeSubtopic ? 'Clear this subtopic note while keeping the subtopic' : 'Clear the note text while keeping this Logbook page'}">🧹 Clear Note</button>
              <button id="btn-save-note" class="hud-toggle-btn" onclick="window.saveLogbookCurrentView()" style="font-size: 12px; padding: 6px 16px; background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800;">💾 Save Note</button>
            </div>
          </div>

          ${activeMatch && activeMatch.topic === activeTopic && (activeMatch.subtopic || '') === activeSubtopic ? `
            <div style="display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; padding: 8px 12px; border-radius: 6px; background: rgba(56, 189, 248, 0.12); border: 1px solid rgba(56, 189, 248, 0.4);">
              <div style="font-size: 12px; color: var(--text-main); min-width: 0; flex: 1;">
                <strong class="u-text-cyan">🔍 Highlighted Match (${(state.notes.activeMatchIdx || 0) + 1} of ${searchResults.length}):</strong>
                ${activeMatch.subtopic ? `<span style="margin-left: 6px; font-weight: 700; color: var(--status-emerald);">[📑 ${escapeHtml(activeMatch.subtopic)}]</span>` : ''}
                <span style="margin-left: 8px; font-family: var(--font-mono);">${activeMatch.snippetHtml}</span>
              </div>
              <div style="display: flex; gap: 6px;">
                <button class="hud-toggle-btn" onclick="window.stepLogbookSearchMatch(-1)" style="font-size: 11px; padding: 3px 8px;">◀ Prev</button>
                <button class="hud-toggle-btn" onclick="window.stepLogbookSearchMatch(1)" style="font-size: 11px; padding: 3px 8px;">Next ▶</button>
              </div>
            </div>
          ` : ''}

          <textarea id="logbook-note-editor" class="cockpit-input" style="width: 100%; height: 380px; font-family: var(--font-mono); font-size: 13px; line-height: 1.5; padding: 14px; resize: vertical;" placeholder="${activeSubtopic ? `Type your notes for subtopic '${escapeHtml(activeSubtopic)}' (under ${escapeHtml(activeTopic)}) here...` : `Type your personal observations, network layout, assigned IPs, or troubleshooting tips for ${escapeHtml(activeTopic)} here...`}">${escapeHtml(editorContent)}</textarea>

          <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px; font-size: 11.5px; color: var(--text-dim);">
            <span title="Router flash path: ${escapeHtml(COCKPIT_DEFAULTS.PATHS.NOTES)}/${escapeHtml(activeTopic)}.txt">💾 Persisted on router flash across upgrades</span>
            <span id="note-char-count" style="color: ${isOverLimit ? 'var(--status-coral)' : 'var(--text-dim)'}; font-weight: ${isOverLimit ? '800' : '400'};">
              ${activeSubtopic ? `Subtopic: ${editorContent.length.toLocaleString()} chars • ` : ''}Page Total: ${totalPageChars.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} chars (${formatPageSizeBadgeText(totalPageChars)})
            </span>
          </div>
        </div>
      </div>
    `;

    const ed = document.getElementById('logbook-note-editor');
    if (ed) {
      ed.addEventListener('input', () => {
        const nextFull = buildUpdatedFullPageText(state.notes.currentContent || '', activeSubtopic, ed.value);
        const prevOver = (state.notes.currentContent || '').length > MAX_LOGBOOK_CHARS;
        state.notes.currentContent = nextFull;
        const nextTotal = nextFull.length;
        const nowOver = nextTotal > MAX_LOGBOOK_CHARS;
        const cnt = document.getElementById('note-char-count');
        if (cnt) {
          cnt.style.color = nowOver ? 'var(--status-coral)' : 'var(--text-dim)';
          cnt.style.fontWeight = nowOver ? '800' : '400';
          cnt.innerText = `${activeSubtopic ? `Subtopic: ${ed.value.length.toLocaleString()} chars • ` : ''}Page Total: ${nextTotal.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} chars (${formatPageSizeBadgeText(nextTotal)})`;
        }
        const treeBadge = document.getElementById('active-page-tree-size-badge');
        if (treeBadge) {
          const warn = !nowOver && nextTotal > MAX_LOGBOOK_CHARS * 0.8;
          treeBadge.innerText = formatPageSizeBadgeText(nextTotal);
          treeBadge.style.color = nowOver ? 'var(--status-coral)' : (warn ? 'var(--status-amber)' : 'var(--text-dim)');
          treeBadge.style.background = nowOver ? 'rgba(239, 68, 68, 0.16)' : (warn ? 'rgba(245, 158, 11, 0.15)' : 'rgba(255, 255, 255, 0.05)');
          treeBadge.title = `Page size: ${nextTotal.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} characters (64 KB max)`;
        }
        if (nowOver && !prevOver) {
          showToast(`Page "${activeTopic}" exceeds the 64 KB (${MAX_LOGBOOK_CHARS.toLocaleString()} chars) maximum size limit and cannot be saved as-is.`, 'error');
        }
      });
    }
    document.getElementById('btn-copy-note')?.addEventListener('click', () => {
      if (ed) window.copyTextToClipboard(ed.value, 'Note copied to clipboard!');
    });

  } else if (state.currentRoute === 'help') {
    if (window.isDiscreetModeActive && window.isDiscreetModeActive()) {
      container.innerHTML = `
        <div class="card" style="padding: 24px;">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; margin-bottom: 14px;">
            <div>
              <h2 style="font-size: 18px; font-weight: 800; margin: 0;">🖥️ System Administration Gateway — Interface &amp; Routing Reference</h2>
              <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 4px;">
                Standard router network interface (OpenWrt®), policy routing, and system diagnostics documentation.
              </div>
            </div>
            <button class="hud-toggle-btn" onclick="window.navigate('cockpit')" style="font-size: 12px; padding: 6px 14px; font-weight: 700; color: var(--accent-cyan);">
              ⬅️ Return to Overview
            </button>
          </div>
          <div style="font-size: 13px; color: var(--text-main); line-height: 1.65;">
            <p><strong>1. Upstream WAN &amp; L3 Link Telemetry:</strong> Monitor active WAN interface status, link MTU/MSS clamping, and round-trip ICMP latency from the primary dashboard.</p>
            <p><strong>2. Traffic Policy Routing (PBR):</strong> Assign LAN devices or destination domains to specific routing tables (Table 100 or native WAN gateway) under Traffic Policy Routing.</p>
            <p><strong>3. System Diagnostics &amp; Snapshots:</strong> Run multi-stream throughput benchmarks, inspect nftables/fw4 rulesets, and manage configuration snapshots in <code>/etc/config/network</code>.</p>
          </div>
        </div>
      `;
      return true;
    }
    if (!Object.keys(DOCS_TOPICS).length) {
      ensureDocsLoaded().then(() => renderContentArea());
    }
    const h = state.help;
    const kb = state.kbSearch || { query: '', matches: [], topics: [], activeIdx: 0, wrapNotice: '', showTopicList: false };
    const curTopicKey = state.selectedWebDocTopic || 'quick-start';
    const curTopic = DOCS_TOPICS[curTopicKey] || DOCS_TOPICS['quick-start'] || DOCS_TOPICS['cockpit-status'] || {
      icon: '📖',
      title: 'Loading Documentation...',
      badge: 'WGOPilot Cockpit',
      summary: 'Loading knowledge base topics...',
      content: ''
    };
    const activeMatch = kb.matches && kb.matches[kb.activeIdx] ? kb.matches[kb.activeIdx] : null;
    const activeLocalIdx = (activeMatch && activeMatch.topicKey === curTopicKey) ? activeMatch.localIdx : -1;
    const highlightedTopic = renderTopicWithHighlights(curTopic, kb.query, activeLocalIdx);
    const renderedTitleHtml = highlightedTopic.titleHtml;
    const renderedSummaryHtml = highlightedTopic.summaryHtml;
    const renderedArticleHtml = curTopicKey !== 'glossary'
      ? decorateHtmlWithGlossaryTerms(highlightedTopic.contentHtml)
      : highlightedTopic.contentHtml;
    const topicHitMap = {};
    (kb.topics || []).forEach(t => { topicHitMap[t.topicKey] = t.count; });
    const docCategories = (typeof window !== 'undefined' && Array.isArray(window.DOCS_TOPIC_CATEGORIES)) ? window.DOCS_TOPIC_CATEGORIES : [];
    const glossaryList = (typeof window !== 'undefined' && Array.isArray(window.GLOSSARY_TERMS)) ? window.GLOSSARY_TERMS : [];
    const interactiveGlossaryHtml = (curTopicKey === 'glossary' && glossaryList.length > 0)
      ? renderInteractiveGlossaryView()
      : '';

    container.innerHTML = `
      <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 16px; flex-wrap: wrap; gap: 12px;">
        <div>
          <h2 style="font-size: 19px; font-weight: 800; margin: 0; display: flex; align-items: center; gap: 8px;">
            <span>📖</span> WGOPilot Documentation &amp; Knowledge Base
          </h2>
          <div style="font-size: 12.5px; color: var(--text-muted); margin-top: 4px;">
            Comprehensive WGOPilot™ documentation: Feature overviews, interactive A–Z glossary definitions, and technical CLI reference
          </div>
        </div>
        <div class="u-flex-wrap-gap8">
          <button id="btn-download-offline-handbook" type="button" class="hud-toggle-btn" onclick="window.downloadOfflineHandbook()" style="font-size: 12px; padding: 6px 14px; font-weight: 700; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);" title="Save the complete WGOPilot Knowledge Base as a standalone HTML file to your computer, tablet, or phone for offline reading">
            📥 Download Offline Handbook (.html)
          </button>
          <button id="btn-return-from-docs" class="hud-toggle-btn" onclick="window.navigate(state.helpReturnRoute || 'cockpit')" style="font-size: 12px; padding: 6px 14px; font-weight: 700; color: var(--accent-cyan); border-color: var(--accent-cyan);">
            ⬅️ Return to ${escapeHtml(getRouteTitle(state.helpReturnRoute || 'cockpit'))}
          </button>
        </div>
      </div>

      <!-- Knowledge Base Search Input Bar (Clean & Non-Sticky; Floating Pill at Bottom Handles Stepping) -->
      <div class="card" style="padding: 12px 16px; margin-bottom: 18px; border: 1.5px solid ${kb.query ? 'var(--accent-cyan)' : 'var(--border-subtle)'}; background: rgba(0, 180, 216, 0.05);">
        <div class="u-flex-center-wrap">
          <div style="flex: 1 1 260px; position: relative; display: flex; align-items: center;">
            <input
              id="kb-search-input"
              type="text"
              class="cockpit-input"
              placeholder="🔍 Search Knowledge Base (e.g. netflix, kill switch, slow speed, phone qr, hotel wifi)..."
              value="${escapeHtml(kb.query || '')}"
              onkeydown="if (event.key === 'Enter') { event.preventDefault(); if (this.value.trim() && this.value.trim() === (state.kbSearch?.query || '') && (state.kbSearch?.matches?.length || 0) > 0) { window.stepKbSearch(event.shiftKey ? -1 : 1); } else { window.runKbSearch(this.value); } }"
              style="width: 100%; font-size: 13px; padding: 8px 12px;"
            >
          </div>
          <button type="button" class="hud-toggle-btn" onclick="window.runKbSearch(document.getElementById('kb-search-input')?.value)" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 8px 16px; font-size: 12.5px;">
            🔍 Search Docs
          </button>
          ${kb.query ? `
            <button type="button" class="hud-toggle-btn" onclick="window.clearKbSearch()" style="font-weight: 700; padding: 8px 12px; font-size: 12px; color: var(--text-dim);">
              ✕ Clear Search
            </button>
          ` : ''}
        </div>
        ${kb.query && kb.matches.length === 0 ? `
          <div style="margin-top: 8px; font-size: 12px; color: var(--status-coral); font-weight: 700;">
            ⚠️ No matches found for "${escapeHtml(kb.query)}" across ${Object.keys(DOCS_TOPICS).length} topics.
          </div>
        ` : ''}
      </div>

      <div class="docs-layout" style="margin-bottom: 20px;">
        <!-- Sidebar: Quick Jump + 5 Collapsible Category Groups -->
        <div class="card" style="padding: 16px;">
          <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 8px; letter-spacing: 0.5px;">
            Quick Jump
          </div>
          <div style="display: grid; grid-template-columns: 1fr; gap: 6px; margin-bottom: 14px; padding-bottom: 12px; border-bottom: 1px solid var(--border-subtle);">
            ${[
              { key: 'quick-start', label: '🚀 Quick Start' },
              { key: 'glossary', label: '🔤 A–Z Glossary' },
              { key: 'troubleshooting', label: '🩺 Troubleshooting FAQ' }
            ].map((qItem) => {
              const isAct = curTopicKey === qItem.key;
              const qHits = topicHitMap[qItem.key] || 0;
              return `
                <button
                  type="button"
                  class="hud-toggle-btn ${isAct ? 'active' : ''}"
                  onclick="${qHits > 0 ? `window.jumpKbSearchTopic('${qItem.key}')` : `window.selectWebDocTopic('${qItem.key}')`}"
                  style="display: flex; align-items: center; justify-content: space-between; width: 100%; text-align: left; padding: 8px 11px; font-size: 12.5px; font-weight: 800; border-radius: var(--radius-sm); ${isAct ? 'background: rgba(0, 180, 216, 0.14); color: var(--accent-cyan); border-color: var(--accent-cyan);' : 'color: var(--text-main); border-color: rgba(0, 180, 216, 0.28);'}"
                >
                  <span>${qItem.label}</span>
                  ${qHits > 0 ? `<span class="badge-warn" style="font-size: 10px; padding: 1px 6px;">${qHits}</span>` : ''}
                </button>
              `;
            }).join('')}
          </div>

          <div class="u-label-caps-mb10">
            Cockpit Topics (${Object.keys(DOCS_TOPICS).length})
          </div>
          <div style="display: flex; flex-direction: column; gap: 10px;">
            ${(() => {
              const renderTopicBtn = (key, t) => {
                const isSel = key === curTopicKey;
                const hitCnt = topicHitMap[key] || 0;
                return `
                  <button class="hud-toggle-btn ${isSel ? 'active' : ''}" onclick="${hitCnt > 0 ? `window.jumpKbSearchTopic('${escapeJsAttr(key)}')` : `window.selectWebDocTopic('${escapeJsAttr(key)}')`}" style="display: flex; align-items: center; justify-content: flex-start; text-align: left; padding: 9px 11px; width: 100%; gap: 9px; border-radius: var(--radius-sm); ${hitCnt > 0 && !isSel ? 'border-color: rgba(245, 158, 11, 0.45);' : ''}">
                    <span style="font-size: 17px;">${t.icon || '📖'}</span>
                    <div style="flex: 1; min-width: 0; overflow: hidden;">
                      <div style="font-weight: 700; font-size: 12.5px; color: ${isSel ? 'var(--accent-cyan)' : (hitCnt > 0 ? 'var(--status-amber)' : 'var(--text-main)')}; white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">${escapeHtml(t.title)}</div>
                      <div style="font-size: 10px; color: var(--text-dim);">${escapeHtml(t.badge || '')}</div>
                    </div>
                    ${hitCnt > 0 ? `<span class="badge-warn" style="font-size: 10px; padding: 1px 6px;">${hitCnt}</span>` : ''}
                  </button>
                `;
              };

              if (!docCategories.length) {
                return `<div class="u-flex-col-gap6">${Object.entries(DOCS_TOPICS).map(([key, t]) => renderTopicBtn(key, t)).join('')}</div>`;
              }

              const categorizedKeys = new Set();
              const groups = docCategories.map((cat) => {
                const validTopics = (Array.isArray(cat.topics) ? cat.topics : []).filter(k => DOCS_TOPICS[k]);
                validTopics.forEach(k => categorizedKeys.add(k));
                return { id: cat.id || cat.title, icon: cat.icon || '', title: cat.title || cat.id, topics: validTopics };
              }).filter(g => g.topics.length > 0);

              const uncategorized = Object.keys(DOCS_TOPICS).filter(k => !categorizedKeys.has(k));
              if (uncategorized.length > 0) {
                groups.push({ id: 'uncategorized', icon: '📚', title: 'Additional Topics', topics: uncategorized });
              }

              return groups.map((grp) => {
                const hasCurTopic = grp.topics.includes(curTopicKey);
                const catHits = grp.topics.reduce((acc, k) => acc + (topicHitMap[k] || 0), 0);
                const hasSearchHits = Boolean(kb.query && catHits > 0);
                const isCollapsed = Boolean(state.kbCollapsedCategories?.[grp.id]) && !hasCurTopic && !hasSearchHits;
                const titleText = String(grp.title || '');
                const headerLabel = grp.icon && !titleText.startsWith(grp.icon) ? `${grp.icon} ${titleText}` : titleText;

                return `
                  <div style="border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); background: var(--bg-surface-recessed); overflow: hidden;">
                    <button
                      type="button"
                      onclick="window.toggleKbCategory('${escapeJsAttr(grp.id)}')"
                      style="display: flex; align-items: center; justify-content: space-between; gap: 6px; width: 100%; text-align: left; padding: 9px 11px; background: var(--bg-surface-subtle); border: none; color: var(--text-main); cursor: pointer; font-size: 12px; font-weight: 800;"
                    >
                      <span style="flex: 1; min-width: 0; line-height: 1.3;">${escapeHtml(headerLabel)}</span>
                      <span style="display: inline-flex; align-items: center; gap: 5px; flex-shrink: 0;">
                        ${catHits > 0 ? `<span class="badge-warn" style="font-size: 10px; padding: 1px 5px;">${catHits}</span>` : ''}
                        <span style="font-size: 10.5px; color: var(--text-dim);">${grp.topics.length}</span>
                        <span style="font-size: 11px; color: var(--accent-cyan);">${isCollapsed ? '▸' : '▾'}</span>
                      </span>
                    </button>
                    ${isCollapsed ? '' : `
                      <div style="display: flex; flex-direction: column; gap: 5px; padding: 6px;">
                        ${grp.topics.map(k => renderTopicBtn(k, DOCS_TOPICS[k])).join('')}
                      </div>
                    `}
                  </div>
                `;
              }).join('');
            })()}
          </div>
        </div>

        <!-- Main Article View -->
        <div style="display: flex; flex-direction: column; gap: 20px;">
          <div class="card" style="padding: 24px;">
            <div style="display: flex; align-items: flex-start; justify-content: space-between; margin-bottom: 16px; border-bottom: 1px solid var(--border-subtle); padding-bottom: 16px;">
              <div style="display: flex; align-items: center; gap: 12px;">
                <span style="font-size: 32px;">${curTopic.icon}</span>
                <div>
                  <h3 style="font-size: 19px; font-weight: 800; color: var(--text-main); margin: 0;">${renderedTitleHtml}</h3>
                  <span class="badge-pass" style="margin-top: 6px; font-size: 11px;">${escapeHtml(curTopic.badge || 'WGOPilot Cockpit')}</span>
                </div>
              </div>
            </div>

            <div style="background: rgba(0, 180, 216, 0.08); border-left: 3px solid var(--accent-cyan); padding: 12px 16px; border-radius: var(--radius-sm); font-size: 13px; color: var(--text-muted); line-height: 1.5; margin-bottom: 24px;">
              ${renderedSummaryHtml}
            </div>

            <div class="doc-content" style="font-size: 13.5px; line-height: 1.7; color: var(--text-main);">
              ${interactiveGlossaryHtml || renderedArticleHtml}
              ${!String(renderedArticleHtml || '').includes('help-connected-pills') ? renderConnectedCardsHelpBox(curTopicKey) : ''}
            </div>

            ${kb.query && kb.matches.length > 0 ? `
              <!-- Single Compact Floating Search Navigator Pill (1 Section Selector, Prev/Next, & Wrap Notice) -->
              <div id="kb-floating-search-nav" class="kb-floating-search-nav">
                <span style="font-size: 12px; font-weight: 800; color: var(--status-amber); padding: 0 4px; white-space: nowrap;">
                  🔍 Match ${kb.activeIdx + 1} of ${kb.matches.length}
                </span>
                ${kb.wrapNotice ? `<span class="badge-warn" style="font-size: 10px; padding: 2px 6px;">↩ Wrapped</span>` : ''}
                <button type="button" class="hud-toggle-btn" onclick="window.stepKbSearch(-1)" style="font-weight: 800; padding: 5px 11px; font-size: 12px; border-radius: 999px;" title="Previous match (wraps around)">
                  ◀ Prev
                </button>
                <button type="button" class="hud-toggle-btn" onclick="window.stepKbSearch(1)" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 5px 12px; font-size: 12px; border-radius: 999px;" title="Next match (wraps around)">
                  Next ▶
                </button>
                <select class="cockpit-select" onchange="window.jumpKbSearchTopic(this.value)" style="font-size: 11.5px; padding: 4px 10px; border-radius: 999px; max-width: 240px;" title="Current matching section — click to jump directly to any matching topic">
                  ${kb.topics.map(t => `
                    <option value="${escapeHtml(t.topicKey)}" ${t.topicKey === curTopicKey ? 'selected' : ''}>
                      📑 ${escapeHtml(t.topicTitle)} (${t.count})
                    </option>
                  `).join('')}
                </select>
                <button type="button" class="hud-toggle-btn" onclick="window.clearKbSearch()" style="font-weight: 800; padding: 4px 9px; font-size: 11.5px; color: var(--text-dim); border-radius: 999px;" title="Close search">
                  ✕
                </button>
              </div>
            ` : ''}

            <!-- Personal Note for this Knowledge Base Topic -->
            <div style="margin-top: 24px; padding: 16px; background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm);">
              <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px; flex-wrap: wrap; gap: 8px;">
                <div style="display: flex; align-items: center; gap: 8px;">
                  <span style="font-size: 16px;">📝</span>
                  <span style="font-size: 13px; font-weight: 700; color: var(--accent-cyan);">My Logbook Note for ${escapeHtml(curTopic.title)}</span>
                </div>
                <div class="u-flex-wrap-gap6">
                  <button type="button" class="hud-toggle-btn" onclick="window.copyDocNote()" style="font-size: 11px; padding: 4px 10px;" title="Copy note text to clipboard">📋 Copy</button>
                  <button type="button" class="hud-toggle-btn" onclick="window.downloadDocNote()" style="font-size: 11px; padding: 4px 10px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4);" title="Download this individual note as a .txt file">📥 Download Note</button>
                  <button type="button" class="hud-toggle-btn" onclick="window.clearDocNote()" style="font-size: 11px; padding: 4px 10px; color: var(--status-amber); border-color: rgba(245, 158, 11, 0.35);" title="Clear note text for this topic">🧹 Clear Note</button>
                  <button id="btn-send-kb-note-to-logbook" type="button" class="hud-toggle-btn" onclick="window.openLogbookFromHelpNote(true)" style="font-size: 11.5px; padding: 4px 12px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Open Pilot's Logbook & Notes with this note pre-filled so you can pick or create a Logbook page and save it">
                    📓 Add to Pilot's Logbook
                  </button>
                  <button id="btn-save-doc-note" type="button" class="hud-toggle-btn" onclick="window.saveDocNote()" style="font-size: 11.5px; padding: 4px 14px; background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800;">
                    💾 Save Note
                  </button>
                </div>
              </div>
              <textarea id="doc-note-editor" class="cockpit-input" oninput="window.updateDocNoteCounter(this)" style="width: 100%; height: 75px; font-size: 12.5px; line-height: 1.5; resize: vertical;" placeholder="Add personal remarks, router-specific quirks, or memory aids for this topic...">${escapeHtml(state.docNoteContent || '')}</textarea>
              <div style="display: flex; justify-content: space-between; align-items: center; margin-top: 6px; font-size: 11px; color: var(--text-dim);">
                <span title="Router storage path: ${escapeHtml(COCKPIT_DEFAULTS.PATHS.NOTES)}/${escapeHtml(curTopicKey)}.txt">💾 Persisted on router flash (stays on this screen when saved)</span>
                <span id="doc-note-char-count">${(state.docNoteContent || '').length.toLocaleString()} / ${MAX_LOGBOOK_CHARS.toLocaleString()} chars (${formatPageSizeBadgeText((state.docNoteContent || '').length)})</span>
              </div>
            </div>
          </div>

          <!-- Compact Collapsible Security, Travel Protection & Anti-DPI Suite Bar -->
          <div class="card" style="padding: 14px 18px; border: 1.5px solid rgba(16, 185, 129, 0.38); background: linear-gradient(135deg, rgba(16, 185, 129, 0.06) 0%, rgba(0, 180, 216, 0.04) 100%); border-radius: var(--radius-md);">
            <div style="display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
              <div style="display: flex; align-items: center; gap: 10px; flex: 1 1 260px;">
                <span style="font-size: 22px;">🛡️</span>
                <div>
                  <div class="u-flex-center-wrap">
                    <strong style="font-size: 14.5px; color: var(--text-main);">Security, Travel Protection &amp; Anti-DPI Suite</strong>
                    <span class="badge-pass" style="font-size: 10px; padding: 2px 7px;">20-Language • Anti-DPI • Travel Capsule</span>
                  </div>
                  <div style="font-size: 12px; color: var(--text-muted); margin-top: 2px;">
                    Guided safety briefing, resilient transport presets, discreet mode, and encrypted recovery capsules.
                  </div>
                </div>
              </div>
              <div class="u-flex-wrap-gap8">
                <button type="button" class="hud-toggle-btn" onclick="window.openStealthSafetyBriefingModal && window.openStealthSafetyBriefingModal()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-size: 11.5px; padding: 6px 12px; font-weight: 800;">
                  📘 Safety Briefing
                </button>
                <button type="button" class="hud-toggle-btn" onclick="const d = document.getElementById('enhanced-security-guide-details'); if (d) { d.open = !d.open; if (window.state) window.state.enhancedGuideOpen = d.open; this.innerHTML = d.open ? '▲ Collapse Guide' : '▼ Expand Full Guide'; }" style="font-size: 11.5px; padding: 6px 12px; font-weight: 700; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4);">
                  ${state.enhancedGuideOpen ? '▲ Collapse Guide' : '▼ Expand Full Guide'}
                </button>
              </div>
            </div>

            <details id="enhanced-security-guide-details"${state.enhancedGuideOpen ? ' open' : ''} style="margin-top: 8px;">
              <summary style="display: none;">Details</summary>
              <div style="display: flex; flex-direction: column; gap: 12px; font-size: 12.5px; line-height: 1.65; color: var(--text-main); margin-top: 10px; border-top: 1px solid var(--border-subtle); padding-top: 12px;">
                <div class="u-subpanel">
                  <div class="u-heading-cyan">
                    🌐 1. 20-Language On-Demand Interface &amp; Offline Pack Sideloading
                  </div>
                  <div>
                    Accessible via the <code>🌐</code> button in the Topbar, Login screen, and Settings. Built-in English consumes <code>0 KB</code> extra flash, while 19 on-demand language packs (Persian <code>fa</code>, Chinese <code>zh</code>, Russian <code>ru</code>, Arabic <code>ar</code>, Hebrew <code>he</code>, Ukrainian <code>uk</code>, Turkish <code>tr</code>, Vietnamese <code>vi</code>, Burmese <code>my</code>, Thai <code>th</code>, Indonesian <code>id</code>, Spanish <code>es</code>, Portuguese <code>pt</code>, French <code>fr</code>, German <code>de</code>, Polish <code>pl</code>, Hindi <code>hi</code>, Japanese <code>ja</code>, Korean <code>ko</code>) load dynamically. When GitHub is unreachable, download offline <code>.json</code> translation bundles from a trusted mirror and sideload them in 1 click.
                  </div>
                </div>

                <div style="background: var(--bg-surface-subtle); padding: 12px 14px; border-radius: var(--radius-sm); border-left: 3px solid var(--status-emerald);">
                  <div style="font-weight: 800; font-size: 13.5px; color: var(--status-emerald); margin-bottom: 4px;">
                    🕵️ 2. 1-Click Resilient Transport Preset, DoH Bootstrap, Clock Sync &amp; AmneziaWG
                  </div>
                  <div>
                    Applying the <strong>Stealth &amp; Resilient Transport Preset</strong> prepares your router for restrictive networks and packet filtering:
                    <ul style="margin: 6px 0 0 16px; padding: 0;">
                      <li><strong>Raw-IP HTTPS DoH Bootstrap:</strong> Resolves VPN gateway endpoints directly over HTTPS IP addresses (<code>1.1.1.1</code>, <code>8.8.8.8</code>, <code>9.9.9.9:5053</code>) when upstream UDP port <code>53</code> DNS is filtered or intercepted.</li>
                      <li><strong>HTTPS UTC Clock Sync:</strong> Queries UTC timestamp headers via secure HTTPS over TCP <code>:443</code> when upstream networks block UDP port <code>123</code> (NTP), guaranteeing WireGuard® TAI64N timestamps and OpenVPN® TLS certificates never fail after a power outage or reboot.</li>
                      <li><strong>AmneziaWG Packet Framing:</strong> Preserves packet framing headers (<code>Jc</code>, <code>Jmin</code>, <code>Jmax</code>, <code>S1</code>, <code>S2</code>, <code>H1</code>–<code>H4</code>) across restrictive links, enforces <code>MTU 1320</code> to prevent fragmentation drops, and routes through OpenVPN® Stealth TCP <code>:443</code> or external proxy transports.</li>
                    </ul>
                  </div>
                </div>

                <div class="u-subpanel">
                  <div class="u-heading-cyan">
                    🛡️ 3. RAM-Only DNS Malware/Ad Shield &amp; Dynamic RAM Ceiling
                  </div>
                  <div>
                    Runs 100% in volatile router RAM (<code>0 KB</code> flash wear) with configurable memory bounds (default 80% ceiling) to protect 128MB RAM embedded hardware. Features 4 per-device policies (VPN, Direct WAN Bypass, VPN-Only Strict, or Pause Internet), daily flight schedules, and 1-click Wake-on-LAN (<code>⚡ Wake</code>).
                  </div>
                </div>

                <div style="background: var(--bg-surface-subtle); padding: 12px 14px; border-radius: var(--radius-sm); border-left: 3px solid var(--status-amber);">
                  <div style="font-weight: 800; font-size: 13.5px; color: var(--status-amber); margin-bottom: 4px;">
                    🕵️ 4. 8-Surface Discreet Mode ("System Administration Gateway")
                  </div>
                  <div>
                    When enabled in <code>⚙️ Settings</code>, Discreet Mode uses neutral gateway administration labels across all 8 router surfaces (tab title, splash screen, login, sidebar, cards, router web menu, notifications, and SSH CLI) and hides Help docs while active.
                  </div>
                </div>

                <div class="u-subpanel">
                  <div class="u-heading-cyan">
                    🧳 5. Encrypted System &amp; Travel Capsule (<code>sys-gateway-diag.bin</code>)
                  </div>
                  <div>
                    Located in <code>#/backup</code> and <code>Settings ➔ Maintenance</code>. Bundles WGOPilot™ binaries, Vault keys, profiles, and settings into an AES-256-CBC + PBKDF2 capsule with round-trip RAM verification before optional removal.
                  </div>
                </div>

                <div style="background: var(--bg-surface-subtle); padding: 12px 14px; border-radius: var(--radius-sm); border-left: 3px solid var(--status-coral);">
                  <div style="font-weight: 800; font-size: 13.5px; color: var(--status-coral); margin-bottom: 4px;">
                    🛡️ 6. Secondary Privacy / Duress Login &amp; Physical Button Quick-Action
                  </div>
                  <div>
                    Configure a dedicated Secondary Privacy Password (stored only as a salted SHA-256 hash) or a 3-press WPS/Action physical button trigger for Discreet Mode, Clear Keys, or clean System Capsule Standby. Always download and verify your off-router capsule before arming Step 4.
                  </div>
                </div>

                <div style="background: var(--bg-surface-subtle); padding: 12px 14px; border-radius: var(--radius-sm); border-left: 3px solid var(--status-emerald);">
                  <div style="font-weight: 800; font-size: 13.5px; color: var(--status-emerald); margin-bottom: 4px;">
                    🤝 7. Guest Inbound Relay (UDP :443), Domestic Bypass &amp; WAN MAC Privacy
                  </div>
                  <div>
                    Share an isolated WireGuard® relay on UDP <code>:443</code> with strict LAN isolation, route regional banking/government domains directly via ISP, and optionally spoof your router's WAN MAC address with a consumer client OUI on hotel Wi-Fi.
                  </div>
                </div>
              </div>
            </details>
          </div>

          <!-- Supported Providers & Referral Links Card -->
          <div class="card" style="padding: 20px; margin-bottom: 20px;">
            <div class="card-header" style="margin-bottom: 12px; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
              <div class="card-title"><span>🎁</span> Supported Providers &amp; Referral Links</div>
              <button type="button" class="hud-toggle-btn" onclick="window.openProviderComparisonModal && window.openProviderComparisonModal()" style="font-size: 11.5px; font-weight: 800; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); padding: 5px 12px;">
                📊 Compare All ${getAutomatedProviderIds().length} Providers Side-by-Side
              </button>
            </div>
            <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 14px;">
              Sign-up and control panel links for supported WireGuard® VPN providers. Independent integration — WGOPilot™ is not affiliated with or endorsed by any VPN provider. Optional referral links may support project development.
            </div>
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 10px;">
              ${(h.deals || []).map(d => {
                const rawUrl = String(d.url || '');
                const safeUrl = /^https?:\/\//i.test(rawUrl) ? escapeHtml(rawUrl) : '#';
                return `
                <div class="card" style="display: flex; justify-content: space-between; align-items: center; padding: 10px 14px; background: var(--bg-surface-recessed);">
                  <span style="font-weight: 700; font-size: 13px; color: var(--text-main);">${escapeHtml(d.name)}</span>
                  <a class="hud-toggle-btn" href="${safeUrl}" target="_blank" rel="noopener noreferrer" style="text-decoration: none; color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 4px 10px;">Visit ↗</a>
                </div>
              `;
              }).join('')}
            </div>
          </div>

          <!-- Legal, Dual-License, Privacy & Trademark Notices Card -->
          <div class="card" style="padding: 20px;">
            <div class="card-header" style="margin-bottom: 10px;">
              <div class="card-title"><span>⚖️</span> Legal, Dual-License, Privacy &amp; Trademark Notices</div>
            </div>
            <div style="font-size: 12px; color: var(--text-muted); line-height: 1.65;">
              <p style="margin: 0 0 8px 0;">
                <strong class="u-text-main">Copyright © 2026 Popeye-D-Sailor. All rights reserved.</strong>
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong class="u-text-cyan">1. Personal &amp; Non-Commercial Use (Free):</strong> Individuals and hobbyists are granted a free license to install and use <strong>WGOPilot™</strong> on their personal home routers for non-commercial purposes, provided all copyright and attribution notices remain intact.
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong style="color: var(--status-amber);">2. Commercial Use Requires a License:</strong> Pre-installing or bundling <strong>WGOPilot™</strong> on routers or hardware sold commercially, deploying it as part of a paid IT/MSP service, or using it in a commercial business requires a separate written Commercial License Agreement from <strong>Popeye-D-Sailor</strong> (<a href="https://github.com/Popeye-D-Sailor" target="_blank" rel="noopener" class="u-text-cyan">github.com/Popeye-D-Sailor</a>). See the repository <code>LICENSE</code> file for full terms.
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong>3. OpenWrt® &amp; LuCI Interoperability:</strong> WGOPilot™ interacts with OpenWrt® (GPLv2) and LuCI (Apache-2.0) exclusively via standard system CLI utilities, <code>rpcd</code> JSON-RPC, and <code>ubus</code> IPC boundaries as an independent user-space package.
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong>4. No Warranty &amp; Limitation of Liability ("AS IS"):</strong> WGOPilot™ is provided <em>"AS IS"</em> and <em>"AS AVAILABLE"</em> without warranty of any kind, express or implied, including but not limited to the warranties of merchantability, fitness for a particular purpose, non-infringement, or uninterrupted/leak-free network operation. In no event shall the author or copyright holder be liable for any direct, indirect, incidental, special, exemplary, or consequential damages (including ISP outages, remote lockouts, DNS/IP leaks, or data loss) arising out of the use or inability to use this software.
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong>5. Local-First Privacy &amp; Zero Telemetry:</strong> WGOPilot™ collects zero analytics, zero telemetry, and zero crash reports. All configuration files, logs, and AES-256-CBC encrypted vault credentials remain strictly on your local router (OpenWrt®). Outbound connections occur only to user-configured VPN provider APIs, user-configured webhook/push notification endpoints, public IP/DNS verification resolvers, and GitHub Releases when checking for software updates.
              </p>
              <p style="margin: 0 0 8px 0;">
                <strong>6. Responsible Use &amp; Export Notice:</strong> You are solely responsible for complying with applicable local laws, network policies, and your VPN provider's Terms of Service. This software orchestrates standard cryptographic protocols (WireGuard® and OpenVPN®) already present in OpenWrt® and may be subject to applicable cryptographic export regulations.
              </p>
              <p style="margin: 0; font-size: 11px; color: var(--text-dim);">
                <strong>Third-Party Trademarks &amp; Non-Affiliation:</strong> "WGOPilot™" and the WGOPilot Winged Shield &amp; Jet Crest are trademarks of Popeye-D-Sailor. "WireGuard®" and the "WireGuard" logo are registered trademarks of Jason A. Donenfeld. "OpenVPN®" is a registered trademark of OpenVPN Inc. "OpenWrt®" is a registered trademark of Software in the Public Interest, Inc. (SPI). "Tailscale®" is a registered trademark of Tailscale Inc. "ZeroTier®" is a registered trademark of ZeroTier, Inc. "GL.iNet®" is a registered trademark of GL Technologies. "Linksys®" is a registered trademark of Linksys Holdings, Inc. LuCI is distributed under the Apache License 2.0. Commercial VPN, DNS, monitoring, and notification service names (NordVPN®, ExpressVPN®, Surfshark®, Mullvad®, Proton VPN®, Private Internet Access® / PIA®, CyberGhost®, Windscribe®, IPVanish®, Cloudflare®, Akamai®, Quad9®, AdGuard®, NextDNS®, Control D™, Google®, Prometheus®, Grafana®, Home Assistant™, Discord®, Telegram®, ntfy.sh™) are trademarks™ or registered® trademarks of their respective owners and are used solely for nominative compatibility identification without implying affiliation or endorsement.
              </p>
            </div>
          </div>
        </div>
      </div>
    `;
    container.querySelectorAll('.doc-content details').forEach(det => {
      det.addEventListener('toggle', () => {
        if (det.open) {
          setTimeout(() => det.scrollIntoView({ behavior: 'smooth', block: 'nearest' }), 60);
        }
      });
    });

  } else if (state.currentRoute === 'speedtest') {
    container.innerHTML = `
      ${renderRouteFilterAndExpandHeader('speedtest')}
      <div data-route-sec="speed-sec-main" style="display: ${isRouteSectionVisible('speedtest', 'speed-sec-main') ? '' : 'none'};">
      <div id="speedtest-main" class="card" style="margin-bottom: 24px; text-align: center; padding: 36px 20px;">
        <div style="font-size: 13px; font-weight: 700; text-transform: uppercase; letter-spacing: 1px; color: var(--accent-cyan); margin-bottom: 8px;">
          Multi-Stream Edge Benchmarker
        </div>
        <h2 style="font-size: 20px; font-weight: 700; margin-bottom: 24px; display: flex; align-items: center; justify-content: center; gap: 8px;">Real-Time Tunnel Speedometer &amp; Latency <button class="card-help-btn" onclick="window.showHelpModal('speedtest')" title="Learn about speedometer and benchmarks">ℹ️ Help</button> ${renderRelatedMenuBtn('speedtest-main')}</h2>
        ${renderSpeedtestCoreSection({ compact: false })}
      </div>

      ${(() => {
        const hist = Array.isArray(state.speedtest.history) ? state.speedtest.history : [];
        if (hist.length < 2) return '';
        const bestDl = Math.max(...hist.map(h => Number(h.download || 0)));
        return `
          <div class="card" style="margin-bottom: 24px; padding: 16px 20px;">
            <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; flex-wrap: wrap; gap: 8px;">
              <div style="font-weight: 800; font-size: 14px; color: var(--text-main);">📊 Session Speedtest Comparison History (${hist.length} Runs)</div>
              <span class="u-text-115-muted">Compare tested VPN cities, servers &amp; Direct WAN side-by-side <span class="phone-swipe-hint" style="font-size: 10.5px; color: var(--accent-cyan);">(Swipe →)</span></span>
            </div>
            <div style="overflow-x: auto;">
              <table style="width: 100%; border-collapse: collapse; font-size: 12.5px;">
                <thead>
                  <tr style="border-bottom: 1px solid var(--border-subtle); text-align: left; color: var(--text-dim); font-size: 11px; text-transform: uppercase;">
                    <th style="padding: 7px 10px;">Run / Time</th>
                    <th style="padding: 7px 10px;">Tested Exit Gateway</th>
                    <th style="padding: 7px 10px;">Mode</th>
                    <th style="padding: 7px 10px; text-align: right;">Download</th>
                    <th style="padding: 7px 10px; text-align: right;">Upload</th>
                    <th style="padding: 7px 10px; text-align: right;">Ping</th>
                  </tr>
                </thead>
                <tbody>
                  ${hist.map((h, idx) => {
                    const isFastest = Number(h.download || 0) === bestDl && bestDl > 0;
                    const gateLabel = String(h.endpoint || 'Gateway').split(':')[0];
                    return `
                      <tr style="border-bottom: 1px solid rgba(255,255,255,0.04);">
                        <td style="padding: 8px 10px; font-family: var(--font-mono); color: var(--text-muted);">#${hist.length - idx} • ${escapeHtml(h.timeLabel || 'Recent')}</td>
                        <td style="padding: 8px 10px; font-family: var(--font-mono); font-weight: 700; color: var(--text-main);">${escapeHtml(gateLabel)} ${isFastest ? '<span class="badge-pass" style="font-size: 9.5px; margin-left: 4px;">🏆 FASTEST</span>' : ''}</td>
                        <td style="padding: 8px 10px; color: var(--text-muted);">${h.mode === 'device' ? '💻 Device' : (h.fallbackFromDevice ? '📡 Router (Fallback)' : '📡 Router')}</td>
                        <td style="padding: 8px 10px; text-align: right; font-family: var(--font-mono); font-weight: 700; color: var(--status-emerald);">${Number(h.download || 0).toFixed(1)} Mbps</td>
                        <td style="padding: 8px 10px; text-align: right; font-family: var(--font-mono); color: var(--status-amber);">${Number(h.upload || 0).toFixed(1)} Mbps</td>
                        <td style="padding: 8px 10px; text-align: right; font-family: var(--font-mono); color: var(--accent-cyan);">${Number(h.ping || 0).toFixed(1)} ms</td>
                      </tr>
                    `;
                  }).join('')}
                </tbody>
              </table>
            </div>
          </div>
        `;
      })()}
      </div>

      <div data-route-sec="speed-sec-bottleneck" style="display: ${isRouteSectionVisible('speedtest', 'speed-sec-bottleneck') ? '' : 'none'};">
      ${renderBottleneckCard()}
      </div>

      <!-- Multi-Server Regional Latency Benchmark Section -->
      <div data-route-sec="speed-sec-regional" style="display: ${isRouteSectionVisible('speedtest', 'speed-sec-regional') ? '' : 'none'};">
      <div id="speedtest-regional" data-card-id="speedtest-regional" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'speedtest-regional',
          icon: '📡',
          title: 'Multi-Server Regional Latency Benchmark',
          subtitle: 'Compare live ping response speed across your active VPN server, backup server, and saved config files',
          helpTopic: 'speedtest-regional',
          badgesHtml: window.renderProviderContextBadge?.(state.settings?.provider || state.status?.provider, { compact: true, actionVerb: 'Configured' }) || '',
          open: isCardOpen('speedtest-regional'),
          onToggle: "window.toggleCard('speedtest-regional')",
          extraRightHtml: `
            <button id="btn-run-multi-latency" class="hud-toggle-btn btn-save-setting" onclick="window.runMultiLatencyBenchmark()" ${state.latencyBenchmark.running ? 'disabled' : ''} style="padding: 8px 16px;">
              ${state.latencyBenchmark.running ? '⏳ Pinging Gateways...' : '📡 Compare Regional / Standby Latency'}
            </button>
          `
        })}
        ${!isCardOpen('speedtest-regional') ? '' : `
        <div style="padding: 16px 20px;">
          ${state.latencyBenchmark.error ? `
            <div style="padding: 12px 16px; border-radius: var(--radius-sm); background: rgba(239, 68, 68, 0.12); border: 1px solid var(--status-coral); color: var(--status-coral); font-size: 12.5px; margin-bottom: 12px;">
              ⚠️ ${escapeHtml(state.latencyBenchmark.error)}
            </div>
          ` : ''}

          ${state.latencyBenchmark.running ? `
            <div style="padding: 18px 20px; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.06); border: 1px solid rgba(0, 180, 216, 0.3); text-align: center; color: var(--accent-cyan);">
              <div style="font-weight: 700; font-size: 13.5px;">📡 Probing Active VPN, Armed Warm Standby, Saved .conf Profiles &amp; Regional Gateways...</div>
            </div>
          ` : (state.latencyBenchmark.results ? (
            state.latencyBenchmark.results.length === 0 ? `
              <div style="color: var(--text-dim); text-align: center; padding: 16px;">No endpoints found to benchmark.</div>
            ` : `
              <div style="overflow-x: auto;">
                <table style="width: 100%; border-collapse: collapse; font-size: 13px;">
                  <thead>
                    <tr style="border-bottom: 1px solid var(--border-subtle); text-align: left; color: var(--text-dim); font-size: 11px; text-transform: uppercase;">
                      <th style="padding: 8px 10px;">Role / Category</th>
                      <th style="padding: 8px 10px;">Gateway / Profile</th>
                      <th style="padding: 8px 10px;">Endpoint</th>
                      <th style="padding: 8px 10px; text-align: right;">Live Ping Latency</th>
                    </tr>
                  </thead>
                  <tbody>
                    ${state.latencyBenchmark.results.map(item => {
                      const role = item.role || item.type || item.category || 'Endpoint';
                      const name = item.name || item.label || item.profile || item.hostname || item.endpoint || 'Gateway';
                      const endpoint = item.endpoint || item.host || item.ip || '—';
                      const rawMs = item.latency_ms ?? item.ping_ms ?? item.ms ?? item.latency;
                      const ms = (rawMs !== null && rawMs !== undefined && rawMs !== '' && !isNaN(Number(rawMs)) && Number(rawMs) > 0)
                        ? Number(rawMs)
                        : null;
                      const badgeClass = ms === null ? 'badge-fail' : (ms < 60 ? 'badge-pass' : (ms < 140 ? 'badge-warn' : 'badge-fail'));
                      const badgeText = ms === null ? '🔴 Unreachable' : `${ms < 60 ? '🟢' : (ms < 140 ? '🟡' : '🔴')} ${ms.toFixed(1)} ms`;
                      return `
                        <tr style="border-bottom: 1px solid rgba(255, 255, 255, 0.04);">
                          <td style="padding: 10px; font-weight: 700; color: var(--accent-cyan);">${escapeHtml(role)}</td>
                          <td style="padding: 10px; font-family: var(--font-mono); color: var(--text-main);">${escapeHtml(name)}</td>
                          <td style="padding: 10px; font-family: var(--font-mono); color: var(--text-muted);">${escapeHtml(endpoint)}</td>
                          <td style="padding: 10px; text-align: right;">
                            <span class="${badgeClass}" style="font-family: var(--font-mono);">${badgeText}</span>
                          </td>
                        </tr>
                      `;
                    }).join('')}
                  </tbody>
                </table>
              </div>
            `
          ) : `
            <div style="color: var(--text-dim); text-align: center; padding: 14px 0; font-size: 12.5px;">
              Click <strong>"📡 Compare Regional / Standby Latency"</strong> to measure live RTT across your active tunnel, standby gate, and saved <code>.conf</code> profiles.
            </div>
          `)}
        </div>
        `}
      </div>
      </div>
    `;

    document.getElementById('btn-retry-speedtest')?.addEventListener('click', () => runSpeedtest());

  } else if (state.currentRoute === 'leak-test') {
    const isRunning = Boolean(state.leakTest?.running);
    const leakOpen = isCardOpen('leak-audit-card', true);
    container.innerHTML = `
      <div id="leak-audit-card" data-card-id="leak-audit-card" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'leak-audit-card',
          icon: '🛡️',
          title: 'Automated Security &amp; Leak Audit',
          subtitle: '5&#8209;vector live audit of Public IPv4 identity, DNS resolver isolation, IPv6 leak protection, Cabin Seal Kill Switch, and UPnP / encrypted DNS shields',
          helpTopic: 'leak-audit',
          relatedKey: 'leak-audit',
          open: leakOpen,
          onToggle: "window.toggleCard('leak-audit-card')",
          extraRightHtml: `
            <button id="btn-run-leaktest" class="hud-toggle-btn btn-save-setting" ${isRunning ? 'disabled' : ''}>
              ${isRunning ? '⏳ Auditing...' : '🔄 Re-Run Audit'}
            </button>
          `
        })}
        ${!leakOpen ? '' : renderLeakAuditCoreSection({ compact: false })}
      </div>
    `;
    bindLeakAuditCardEvents(container);

  } else if (state.currentRoute === 'backup') {
    container.innerHTML = `
      <div id="backup-main" class="card" style="margin-bottom: 24px;">
        <div class="card-header" style="flex-wrap: wrap; gap: 12px;">
          <div>
            <div class="card-title"><span>💾</span> Configuration Backup & Restore Manager <button class="card-help-btn" onclick="window.showHelpModal('backup')" title="Learn about configuration snapshots">ℹ️ Help</button> ${renderRelatedMenuBtn('backup-main')}</div>
            <div class="u-card-sub">
              Create full snapshots of VPN profiles (.conf &amp; .ovpn), router network configs, and split-tunnel bypass lists, or download/upload snapshots to your PC for off-router disaster recovery
            </div>
          </div>
          <div class="u-flex-center-wrap">
            <button type="button" class="hud-toggle-btn btn-warning" onclick="window.openTravelCapsuleFromBackupUI()" style="font-size: 11.5px; padding: 6px 12px; font-weight: 800;" title="Create a self-contained AES-256 encrypted capsule (sys-gateway-diag.bin) of WGOPilot™ + Admin Web UI hooks + settings, dispatch to notification channels, and optionally uninstall WGOPilot">🧳 Travel &amp; Privacy Capsule</button>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('maint-cron')" style="font-size: 11.5px; padding: 6px 12px;" title="Configure automated maintenance &amp; cron schedules in place">⏰ Cron Schedules</button>
            <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('software-updates')" style="font-size: 11.5px; padding: 6px 12px;" title="Check software version &amp; updates in place">⬆️ Software Updates</button>
            <input type="file" id="backup-upload-input" accept=".tar.gz,.tgz,.bak,.enc,.bin" style="display: none;">
            <button id="btn-upload-backup" class="hud-toggle-btn btn-save-setting" title="Upload a standard (.tar.gz) or passphrase-encrypted (.tar.gz.enc / sys-gateway-diag.bin) snapshot archive">
              📤 Upload Snapshot (.tar.gz / .enc)
            </button>
            <button id="btn-create-backup" class="hud-toggle-btn btn-primary">
              💾 Create Snapshot (.tar.gz)
            </button>
          </div>
        </div>
        <div style="padding: 20px;">
          ${renderBackupCoreSection({ compact: false })}
        </div>
      </div>
    `;
    bindBackupCardEvents(container);

  } else if (state.currentRoute === 'server-mode') {
    const s = state.server || {};
    const isActive = s.active;
    const enabledPeerCount = Array.isArray(s.clients) ? s.clients.filter(c => c && c.enabled !== false).length : 0;
    const srvPort = Number(s.port) || (COCKPIT_DEFAULTS.SERVER_PORT ?? 51821);
    const rawFbPort = s.remote_guard?.fallback_port;
    const fbPort = (rawFbPort !== undefined && rawFbPort !== null && String(rawFbPort).trim() !== '' && Number.isFinite(Number(rawFbPort)))
      ? Number(rawFbPort)
      : (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const ovpnTcpPort = Number(s.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
    const ovpnUdpPort = Number(s.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
    const ovpnSrvInstalled = Boolean(s.ovpn_installed ?? state.status?.ovpn_installed ?? state.ovpn?.installed);
    const configuredDoors = [];
    if (srvPort > 0) configuredDoors.push(`WireGuard® UDP :${srvPort}`);
    if (fbPort > 0) configuredDoors.push(`Stealth UDP :${fbPort}`);
    if (ovpnSrvInstalled && s.ovpn_server_active) {
      if (ovpnTcpPort > 0) configuredDoors.push(`OpenVPN® Stealth TCP :${ovpnTcpPort}`);
      if (ovpnUdpPort > 0) configuredDoors.push(`Fast UDP :${ovpnUdpPort}`);
    }
    const inboundDoorsTitle = configuredDoors.length > 0
      ? `Self-test configured Inbound Travel Doors (${configuredDoors.join(', ')})`
      : 'Self-test Inbound Travel Doors (no doors currently configured or active)';

    container.innerHTML = `
      ${renderRouteFilterAndExpandHeader('server-mode')}
      <div id="server-hangar" data-card-id="server-hangar" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'server-hangar',
          icon: '🛩️',
          title: 'Inbound VPN Server (Remote Access Hangar)',
          subtitle: 'Host a secure Inbound VPN Server (WireGuard® &amp; OpenVPN®) on your router so remote phones, laptops, and branch routers can reach your Home or Office LAN',
          helpTopic: 'server-mode',
          helpTitle: 'Learn about inbound server mode',
          relatedKey: 'server-hangar',
          open: isCardOpen('server-hangar', true),
          pinCollapseTopRight: true,
          onToggle: "window.toggleCard('server-hangar')",
          extraRightHtml: `
            <button type="button" class="hud-toggle-btn" onclick="window.promptWakeOnLanModal()" style="font-size: 11.5px; padding: 6px 12px; color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.4); font-weight: 700;" title="Send a Wake-on-LAN (WoL) magic packet to wake a sleeping Home/Office PC, NAS, or server while connected remotely">⚡ Wake LAN Device (WoL)</button>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('notif-engine')" style="font-size: 11.5px; padding: 6px 12px; color: var(--accent-cyan);" title="Configure Away Mode &amp; Push Alerts in place without leaving this screen">🔔 Push Alerts</button>
            <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('backup-main')" style="font-size: 11.5px; padding: 6px 12px;" title="Create or download a backup snapshot of your server &amp; client peers in place">💾 Backup Snapshot</button>
            <button id="btn-toggle-server" class="hud-toggle-btn" style="color: ${isActive ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 700;">
              ${isActive ? '🟢 SERVER RUNNING (Click to Stop)' : '⚪ SERVER STOPPED (Click to Start)'}
            </button>
          `
        })}
        ${isCardOpen('server-hangar', true) ? `
        <div style="padding: 20px;">
          <div data-route-sec="srv-sec-clients" style="display: ${isRouteSectionVisible('server-mode', 'srv-sec-clients') ? '' : 'none'};">
          ${(() => {
            const rgOn = Boolean(s.remote_guard?.enabled);
            if (isActive && enabledPeerCount > 0 && rgOn) return '';
            const epStr = String(s.endpoint || '').trim();
            const hasEndpoint = Boolean(epStr && !['auto', 'none', 'unavailable'].includes(epStr.toLowerCase()));
            const hasCustomDomain = Boolean(String(s.custom_endpoint || (s.ddns?.enabled && s.ddns?.domain) || '').trim());
            const isPrivateOrCgnatEp = hasEndpoint && !hasCustomDomain && (
              /^10\./.test(epStr) ||
              /^192\.168\./.test(epStr) ||
              /^172\.(1[6-9]|2\d|3[01])\./.test(epStr) ||
              /^100\.(6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(epStr) ||
              /^127\./.test(epStr) ||
              String(s.nat_status || s.nat_posture || '').toUpperCase().includes('CGNAT')
            );
            const epReady = hasEndpoint && !isPrivateOrCgnatEp;
            return `
              <details id="srv-pretravel-quickstart" class="card" open style="margin-bottom: 16px; padding: 12px 16px; background: rgba(0, 180, 216, 0.07); border: 1.5px solid rgba(0, 180, 216, 0.38);">
                <summary style="cursor: pointer; list-style: none; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap; font-weight: 800; font-size: 13px; color: var(--accent-cyan); user-select: none;">
                  <span>✈️ Pre-Travel Readiness &amp; Travel-Router Quick-Start</span>
                  <span style="font-size: 11px; color: var(--text-muted); font-weight: 600;">${[isActive, epReady, enabledPeerCount > 0, rgOn].filter(Boolean).length}/4 Ready ▾</span>
                </summary>
                <div style="margin-top: 10px; display: flex; gap: 8px; flex-wrap: wrap; align-items: center;">
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="${isActive ? '' : 'window.toggleServer?.()'}" ${isActive ? 'disabled' : ''} style="font-size: 11.5px; padding: 5px 10px; ${isActive ? 'color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;'}">
                    ${isActive ? '✅ 1. Server Running' : '1️⃣ Start Server'}
                  </button>
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="window.openCardPopup('server-profile-cfg', '#srv-input-endpoint')" style="font-size: 11.5px; padding: 5px 10px; ${epReady ? 'color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);' : 'color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700;'}">
                    ${isPrivateOrCgnatEp ? `⚠️ 2. CGNAT / Private (${escapeHtml(epStr)})` : (hasEndpoint ? `✅ 2. DDNS / Endpoint (${escapeHtml(epStr)})` : '2️⃣ Set DDNS / Endpoint')}
                  </button>
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="const el = document.getElementById('new-client-name'); if (el) { el.focus(); el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }" style="font-size: 11.5px; padding: 5px 10px; ${enabledPeerCount > 0 ? 'color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;'}">
                    ${enabledPeerCount > 0 ? `✅ 3. ${enabledPeerCount} Peer(s) Ready` : '3️⃣ Add Peer'}
                  </button>
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="${rgOn ? '' : 'window.saveRemoteGuardUI?.({ enabled: true })'}" ${rgOn ? 'disabled' : ''} style="font-size: 11.5px; padding: 5px 10px; ${rgOn ? 'color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45);' : 'color: var(--status-amber); border-color: rgba(245, 158, 11, 0.45); font-weight: 700;'}">
                    ${rgOn ? '✅ 4. Away Mode ON' : '4️⃣ Enable Away Mode'}
                  </button>
                </div>
                <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 8px; line-height: 1.45;">
                  🧳 <strong>Stock GL.iNet® Travel Router Tip:</strong> Download any peer's <code>.conf</code> (or <code>.ovpn</code>) from <strong>📱 QR &amp; Config</strong> below and upload it under <em>GL.iNet® Admin Panel ➔ VPN Client (WireGuard® / OpenVPN®)</em>.
                </div>
              </details>
            `;
          })()}
          ${renderInboundNatNotice(s, { focusMeshInPlace: false })}
          <div class="grid-2" style="margin-bottom: 20px;">
            <div class="card" style="padding: 14px; background: var(--bg-surface-recessed);">
              <div class="card-row" style="padding: 4px 0;">
                <div>
                  <span class="card-row-label" style="display:block;">Home WAN Public IP / DDNS Endpoint</span>
                  <div class="u-text-xs-dim">Home WAN Public IP or DDNS hostname remote clients dial into</div>
                </div>
                <div class="u-flex-center-wrap" style="gap: 6px; justify-content: flex-end;">
                  <span class="card-row-value" style="font-family: var(--font-mono);">${escapeHtml(s.endpoint ? formatEndpointHostPort(s.endpoint, s.port) : 'Loading...')}</span>
                  ${s.endpoint ? `<button type="button" class="hud-toggle-btn btn-xs" onclick="window.copyTextToClipboard?.('${escapeJsAttr(formatEndpointHostPort(s.endpoint, s.port))}', 'Home WAN Public IP / endpoint copied to clipboard', this)" title="Copy Home WAN Public IP / Endpoint" style="padding: 3px 7px; font-size: 11px;">📋</button>` : ''}
                </div>
              </div>
              <div class="card-row" style="padding: 4px 0;">
                <div>
                  <span class="card-row-label" style="display:block;">Server Listen Port</span>
                  <div class="u-text-xs-dim">Inbound UDP port accepting remote client handshakes</div>
                </div>
                <span class="card-row-value">${s.port ? `${escapeHtml(String(s.port))} (UDP)` : 'Loading...'}</span>
              </div>
              <div class="card-row" style="padding: 4px 0;">
                <div>
                  <span class="card-row-label" style="display:block;">Tunnel Subnet</span>
                  <div class="u-text-xs-dim">Private IPv4 subnet assigned to connected remote peers</div>
                </div>
                <span class="card-row-value">${escapeHtml(s.subnet || 'Loading...')}</span>
              </div>
            </div>
            <div class="card" style="padding: 14px; background: var(--bg-surface-recessed);">
              <div class="card-row" style="padding: 4px 0;">
                <div>
                  <span class="card-row-label" style="display:block;">Server Public Key</span>
                  <div class="u-text-xs-dim">Router public identity key embedded automatically in client QR codes</div>
                </div>
                <span class="card-row-value" style="font-family: var(--font-mono); font-size: 11.5px; color: var(--status-emerald);">🔒 Protected in Vault (Embedded in Client QR)</span>
              </div>
              <div class="card-row" style="padding: 4px 0;">
                <div>
                  <span class="card-row-label" style="display:block;">Authorized Peers</span>
                  <div class="u-text-xs-dim">Total registered remote client devices and site-to-site routers</div>
                </div>
                <span class="card-row-value">${s.clients ? s.clients.length : 0} Configured Device(s)</span>
              </div>
              <div class="card-row" style="padding: 6px 0 2px 0; border-top: 1px solid rgba(255,255,255,0.06); margin-top: 4px;">
                <div>
                  <span class="card-row-label" style="display:block;">🛡️ Dual-Protocol OpenVPN® Travel Server</span>
                  <div class="u-text-xs-dim">Simultaneous Stealth TCP :${ovpnTcpPort} + Fast UDP :${ovpnUdpPort} (.ovpn) alongside WireGuard®</div>
                </div>
                <button type="button" class="hud-toggle-btn" onclick="window.toggleOvpnTravelServerUI && window.toggleOvpnTravelServerUI()" style="font-size: 11px; font-weight: 800; padding: 5px 11px; color: ${s.ovpn_server_active ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; border-color: ${s.ovpn_server_active ? 'var(--status-emerald)' : 'rgba(0, 180, 216, 0.45)'};">
                  ${s.ovpn_server_active ? `🟢 OVPN SERVER ON (:${ovpnTcpPort}/:${ovpnUdpPort})` : `▶️ Enable OVPN Server (:${ovpnTcpPort}/:${ovpnUdpPort})`}
                </button>
              </div>
            </div>
          </div>

          <!-- Add Device / Site-to-Site Peer Form -->
          <div class="card" style="margin-bottom: 24px; padding: 14px 16px; background: var(--bg-surface-recessed); border-color: rgba(255, 255, 255, 0.06);">
            <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 4px;">
              ➕ Provision New Client Device or Site-to-Site Router Peer
            </div>
            <div style="font-size: 11.5px; color: var(--text-muted); margin-bottom: 10px;">
              Leave the <strong>Site-to-Site LAN CIDR</strong> box blank for standard phones, tablets, and laptops. Only enter a subnet (e.g. <code>192.168.50.0/24</code>) when linking an entire remote router/office LAN.
            </div>
            <div style="display: flex; gap: 10px; flex-wrap: wrap; align-items: center;">
              <input type="text" id="new-client-name" aria-label="Device or Peer Name" class="cockpit-input" placeholder="Device / Peer Name (e.g. iphone-15, cabin-router)..." style="flex: 2 1 200px; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px; color: var(--text-main); font-size: 13px;">
              <input type="text" id="new-client-subnet" aria-label="Optional Site-to-Site LAN CIDR (Leave blank for phones and laptops)" class="cockpit-input" placeholder="Optional Site-to-Site CIDR (blank for phone/laptop)" style="flex: 2 1 220px; background: var(--bg-input); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); padding: 10px 14px; color: var(--text-main); font-family: var(--font-mono); font-size: 12.5px;">
              <select id="new-client-expiry" aria-label="Peer Access Expiration" class="cockpit-select" style="flex: 1 1 150px; padding: 10px 12px;">
                <option value="0">♾️ Never Expires</option>
                <option value="1">⏱️ 24 Hours (Guest)</option>
                <option value="7">📅 7 Days (Guest)</option>
                <option value="30">🗓️ 30 Days</option>
                <option value="90">📆 90 Days</option>
              </select>
              <button id="btn-add-client" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 20px; white-space: nowrap;">
                ➕ Add Peer &amp; QR
              </button>
            </div>
          </div>

          <!-- Client Peers List -->
          ${renderDeviceInspectorPanel()}
          ${s.active_admin_peer ? `
            <div class="card" style="margin-bottom: 14px; padding: 12px 16px; background: rgba(0, 180, 216, 0.08); border: 1.5px solid rgba(0, 180, 216, 0.42); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
              <div style="font-size: 12px; color: var(--text-main); line-height: 1.45;">
                <strong class="u-text-cyan">🧳 Active Remote Travel Session Detected:</strong> You are currently administering this router through Inbound Server peer <strong>${escapeHtml(s.active_admin_peer)}</strong> (<code>${escapeHtml(s.active_admin_ip || '')}</code>). <strong>Travel Self-Lockout Guard</strong> is active to prevent accidentally pausing, deleting, or isolating your live tunnel.
              </div>
              <span class="badge-pass" style="font-size: 10px; background: rgba(0, 180, 216, 0.16); color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); white-space: nowrap;">🛡️ SELF-LOCKOUT GUARD ARMED</span>
            </div>
          ` : ''}
          <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; margin-bottom: 12px;">
            <div class="u-label-caps">
              Authorized Client Devices &amp; Site-to-Site Peers (${s.clients ? s.clients.length : 0})
            </div>
            <div class="u-flex-center-wrap">
              <button type="button" id="btn-test-inbound-doors" data-action="test-inbound-doors" class="hud-toggle-btn" onclick="window.runInboundDoorsSelfTestUI && window.runInboundDoorsSelfTestUI()" style="color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.45); background: rgba(16, 185, 129, 0.08); font-weight: 800; font-size: 11.5px; padding: 6px 12px;" title="${escapeHtml(inboundDoorsTitle)}">
                🩺 Verify ${configuredDoors.length === 0 ? 'Travel Doors' : (configuredDoors.length === 1 ? '1 Travel Door' : `All ${configuredDoors.length} Travel Doors`)}
              </button>
              ${enabledPeerCount > 0 ? `
                <button type="button" id="btn-view-all-client-qrs" class="hud-toggle-btn" onclick="window.openAllClientsQrModal()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); background: rgba(0, 180, 216, 0.08); font-weight: 800; font-size: 11.5px; padding: 6px 12px;" title="Open a unified QR viewer with a 1-click switcher for all ${enabledPeerCount} enabled client peers">
                  📱 View All Client QR Codes (${enabledPeerCount})
                </button>
              ` : ''}
            </div>
          </div>
          <div id="server-doors-selftest-box" style="display: none; margin-bottom: 14px;"></div>
          ${(!s.clients || s.clients.length === 0) ? `
            <div style="padding: 24px; text-align: center; color: var(--text-dim);">
              <div style="margin-bottom: 12px;">No client devices registered yet. Enter a device name above to generate a client configuration &amp; QR code.</div>
              <button id="btn-empty-focus-peer" class="hud-toggle-btn" onclick="const el = document.getElementById('new-peer-name') || document.getElementById('new-client-name'); if (el) { if (!el.value.trim()) el.value = 'My-Phone'; el.focus(); el.scrollIntoView({ behavior: 'smooth', block: 'center' }); }" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700; padding: 8px 16px; margin: 0 auto;">
                ➕ Focus New Peer Form
              </button>
            </div>
          ` : `
            <div class="u-flex-col-gap8">
              ${s.clients.map(c => {
                const isEnabled = c.enabled !== false;
                const isExpired = c.expired === true;
                const hsAge = Number(c.latest_handshake ?? -1);
                const isWgOnline = isEnabled && hsAge >= 0 && hsAge <= (COCKPIT_DEFAULTS.HANDSHAKE_TIMEOUT ?? 180);
                const isOvpnOnline = isEnabled && Boolean(c.ovpn_connected || c.active_transport === 'ovpn_tcp' || c.active_transport === 'ovpn_udp');
                const ovpnProto = c.ovpn_proto || (c.active_transport === 'ovpn_udp' ? 'ovpn_udp' : 'ovpn_tcp');
                const ovpnLabel = ovpnProto === 'ovpn_tcp' ? `OpenVPN® TCP :${ovpnTcpPort}` : `OpenVPN® UDP :${ovpnUdpPort}`;
                const ovpnSince = c.ovpn_connected_since || 'Active';
                const isOnline = isWgOnline || isOvpnOnline;
                const statusBadge = !isEnabled
                  ? (isExpired ? '<span class="badge-fail" style="font-size: 10px;">🔴 EXPIRED</span>' : '<span class="badge-warn" style="font-size: 10px;">⏸️ PAUSED</span>')
                  : (isOvpnOnline
                      ? `<span class="badge-pass" style="font-size: 10px;" title="${escapeHtml(`${ovpnLabel} • Connected: ${ovpnSince}${c.ovpn_endpoint ? ` • Endpoint: ${c.ovpn_endpoint}` : ''}`)}">🟢 Connected (${ovpnLabel} • ${escapeHtml(ovpnSince)})</span>`
                      : (isWgOnline ? `<span class="badge-pass" style="font-size: 10px;">🟢 ONLINE (${hsAge}s ago)</span>` : '<span class="badge-neutral" style="font-size: 10px;">⚪ IDLE</span>'));
                const isAdminPeer = Boolean(c.is_admin_session || (s.active_admin_peer && c.name === s.active_admin_peer) || (s.active_admin_ip && c.ip === s.active_admin_ip));
                const expDaysLeft = (c.expires_at && Number(c.expires_at) > Math.floor(Date.now() / 1000))
                  ? Math.ceil((Number(c.expires_at) - Math.floor(Date.now() / 1000)) / 86400)
                  : 0;
                return `
                <div class="card" style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; padding: 12px 16px; background: var(--bg-surface-recessed); border-color: ${isAdminPeer ? 'var(--accent-cyan)' : (!isEnabled ? 'rgba(245, 158, 11, 0.25)' : (isOnline ? 'rgba(16, 185, 129, 0.35)' : 'rgba(255, 255, 255, 0.06)'))}; opacity: ${isEnabled ? '1' : '0.78'};">
                  <div style="min-width: 0; flex: 1 1 200px;">
                    <div class="u-flex-center-wrap" style="min-width: 0;">
                      <strong style="color: var(--text-main); font-size: 14px; overflow-wrap: anywhere; word-break: break-word;">${c.remote_subnet ? '🏢' : '📱'} ${escapeHtml(c.name)}</strong>
                      ${statusBadge}
                      ${isAdminPeer ? `<span class="badge-pass" data-session-badge="YOUR ACTIVE SESSION" style="font-size: 10px; background: rgba(0, 180, 216, 0.16); color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);" title="Protected: Carrying your active remote admin session">🧳 Your Active Travel Session</span>` : ''}
                      ${c.remote_subnet ? `<span class="badge-pass" style="font-size: 10px; background: rgba(0, 180, 216, 0.15); color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.35);">🏢 Site-to-Site: ${escapeHtml(c.remote_subnet)}</span>` : ''}
                      ${expDaysLeft > 0 ? `<span class="badge-neutral" style="font-size: 10px;">⏱️ Expires in ~${expDaysLeft}d</span>` : ''}
                    </div>
                    <div style="font-size: 11.5px; color: var(--text-dim); margin-top: 4px;">
                      Tunnel IP: <span style="font-family: var(--font-mono); color: var(--accent-cyan);">${escapeHtml(c.ip)}</span>
                      • Key: <span style="font-family: var(--font-mono); color: var(--status-emerald);">🔒 Protected in Vault</span>
                      ${isOvpnOnline && c.ovpn_endpoint ? ` • Endpoint: <span style="font-family: var(--font-mono); color: var(--text-main);">${escapeHtml(c.ovpn_endpoint)}</span>` : ''}
                      ${(Number(c.rx_bytes || 0) > 0 || Number(c.tx_bytes || 0) > 0) ? ` • Transfer: <span style="font-family: var(--font-mono); color: var(--text-main);">↓ ${formatBytes(Number(c.rx_bytes || 0))} / ↑ ${formatBytes(Number(c.tx_bytes || 0))}</span>` : ''}
                    </div>
                  </div>
                  <div class="u-flex-gap6-wrap" style="align-items: flex-start;">
                    <button class="hud-toggle-btn btn-view-client" data-name="${escapeHtml(c.name)}" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 6px 12px;">
                      📱 QR &amp; Config
                    </button>
                    <button class="hud-toggle-btn" onclick="window.openClientModal('${escapeJsAttr(c.name)}', 'ovpn_tcp')" style="color: ${!ovpnSrvInstalled ? 'var(--text-dim)' : (s.ovpn_server_active ? 'var(--status-emerald)' : 'var(--text-muted)')}; border-color: ${!ovpnSrvInstalled ? 'var(--border-subtle)' : (s.ovpn_server_active ? 'rgba(16, 185, 129, 0.4)' : 'var(--border-subtle)')}; ${!ovpnSrvInstalled ? 'opacity: 0.72;' : ''} font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="${!ovpnSrvInstalled ? 'Server engine for OpenVPN® is not installed yet — click to view setup options / profile info' : (s.ovpn_server_active ? `Download or view Stealth TCP :${ovpnTcpPort} / UDP :${ovpnUdpPort} OpenVPN® travel profile for this peer` : `Travel server for OpenVPN® is currently OFF — click to view/download profile or enable server`)}">
                      🛡️ .ovpn ${!ovpnSrvInstalled ? '(Not Installed)' : `(:${ovpnTcpPort}/:${ovpnUdpPort}${s.ovpn_server_active ? '' : ' • OFF'})`}
                    </button>
                    <button class="hud-toggle-btn" ${isAdminPeer && isEnabled ? 'disabled data-anti-lockout-guard="1"' : `onclick="window.toggleServerClientState('${escapeJsAttr(c.name)}')"`} style="color: ${isEnabled ? 'var(--status-amber)' : 'var(--status-emerald)'}; font-weight: 700; font-size: 11.5px; padding: 6px 10px; ${isAdminPeer && isEnabled ? 'opacity: 0.65; cursor: not-allowed;' : ''}" title="${isAdminPeer && isEnabled ? 'Protected: Carrying your active remote admin session' : (isEnabled ? 'Temporarily pause this peer without deleting its QR code' : 'Resume access for this peer')}">
                      ${isEnabled ? (isAdminPeer ? '🛡️ Pause' : '⏸️ Pause') : '▶️ Resume'}
                    </button>
                    <details class="peer-manage-details" style="display: inline-block;">
                      <summary class="hud-toggle-btn" style="list-style: none; cursor: pointer; font-weight: 700; font-size: 11.5px; padding: 6px 10px; color: var(--text-muted); user-select: none;">⚙️ Manage ▾</summary>
                      <div class="u-flex-gap6-wrap" style="margin-top: 6px; padding: 8px; border-radius: var(--radius-sm); background: var(--bg-card); border: 1px solid var(--border-subtle);">
                        <button class="hud-toggle-btn" onclick="window.renameServerClientUI('${escapeJsAttr(c.name)}')" style="color: var(--text-main); font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="Rename this client peer without revoking its keys or IP">
                          ✏️ Rename
                        </button>
                        <button class="hud-toggle-btn" onclick="window.quickPeerExpiryUI('${escapeJsAttr(c.name)}', '${escapeJsAttr(c.remote_subnet || '')}')" style="color: ${isExpired ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; border-color: ${isExpired ? 'rgba(16, 185, 129, 0.45)' : 'rgba(0, 180, 216, 0.35)'}; font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="1-click set or extend peer expiration (Never, +24h, +7d, +30d, +90d)">
                          ⏱️ ${isExpired ? 'Renew / Expiry' : 'Expiry'}
                        </button>
                        <button class="hud-toggle-btn" onclick="window.editServerClientMeta('${escapeJsAttr(c.name)}', '${escapeJsAttr(c.remote_subnet || '')}')" style="color: var(--text-muted); font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="Configure Site-to-Site Remote LAN CIDR">
                          🏢 Site-to-Site
                        </button>
                        <button class="hud-toggle-btn" onclick="window.inspectLanDevice('${escapeJsAttr(c.ip)}', '${escapeJsAttr(c.name)}')" style="color: var(--accent-cyan); font-weight: 700; font-size: 11.5px; padding: 6px 10px;" title="See what domains &amp; IPs this remote peer (or devices behind it, e.g. Firestick/Laptop) is actively connected to right now">
                          🔎 Inspect Traffic
                        </button>
                        <button class="hud-toggle-btn btn-remove-client" data-name="${escapeHtml(c.name)}" ${isAdminPeer ? 'disabled data-anti-lockout-guard="1"' : ''} style="color: var(--status-coral); font-weight: 700; font-size: 11.5px; padding: 6px 10px; ${isAdminPeer ? 'opacity: 0.65; cursor: not-allowed;' : ''}" title="${isAdminPeer ? 'Protected: Carrying your active remote admin session' : 'Revoke and delete this client peer'}">
                          ${isAdminPeer ? '🛡️ Revoke' : '🗑️ Revoke'}
                        </button>
                      </div>
                    </details>
                  </div>
                </div>
              `}).join('')}
            </div>
          `}
          </div>
        </div>
        ` : ''}
      </div>

      <div data-route-sec="srv-sec-profile" style="display: ${isRouteSectionVisible('server-mode', 'srv-sec-profile') ? '' : 'none'};">
        ${renderServerProfileCfgCard({ inPopup: false })}
      </div>

      <div data-route-sec="srv-sec-guard" style="display: ${isRouteSectionVisible('server-mode', 'srv-sec-guard') ? '' : 'none'};">
        ${renderServerRemoteGuardCard({ inPopup: false })}
      </div>

      <div data-route-sec="srv-sec-isolation" style="display: ${isRouteSectionVisible('server-mode', 'srv-sec-isolation') ? '' : 'none'};">
        <div id="server-isolation-card" data-card-id="server-isolation-card" class="card" style="margin-bottom: 24px;">
          ${renderCardHeader({
            id: 'server-isolation-card',
            icon: '🛡️',
            title: 'Guest LAN Isolation &amp; 🔀 Double-Hop Client Routing',
            subtitle: 'Isolate guest peers from private home LAN devices or route remote clients out through your commercial VPN tunnel',
            helpTopic: 'server-mode',
            helpTitle: 'Learn about Guest LAN Isolation & Double-Hop Remote Client Routing',
            relatedKey: 'server-profile-cfg',
            open: isCardOpen('server-isolation-card', true),
            onToggle: "window.toggleCard('server-isolation-card')"
          })}
          ${isCardOpen('server-isolation-card', true) ? `
          <div style="padding: 20px;">
            <!-- Guest LAN Isolation (Internet-Only Guest VPN + UDP Stealth Port) -->
            ${(() => {
              const isoOn = !!(s.isolate_lan || state.status?.server_isolate_lan);
              const liveLanCidr = state.status?.lan_subnet || (state.status?.lan_ip && String(state.status.lan_ip).includes('/') ? state.status.lan_ip : getDynamicLanSubnetExample());
              return `
                <div id="server-guest-isolation" class="card" style="margin-bottom: 14px; padding: 14px 18px; background: var(--bg-surface-recessed); display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 16px; border: 1.5px solid ${isoOn ? 'var(--status-emerald)' : 'rgba(0, 180, 216, 0.32)'};">
                  <div style="flex: 1 1 380px;">
                    <div class="u-flex-center-wrap">
                      <span style="font-size: 17px;">🛡️</span>
                      <strong style="color: var(--text-main); font-size: 14px;">Guest LAN Isolation (Internet-Only Guest VPN + UDP :443)</strong>
                      <span class="${isoOn ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">
                        ${isoOn ? '🟢 LAN ISOLATED (INTERNET ONLY)' : '⚪ STANDARD HOME LAN ACCESS'}
                      </span>
                    </div>
                    <div style="font-size: 12px; color: var(--text-muted); margin-top: 4px; line-height: 1.45;">
                      Sharing your home router's internet connection with remote friends or family on restrictive networks? Enabling <strong>Guest LAN Isolation</strong> gives remote peers full internet + DNS (<code>:53</code>) over stealth UDP <code>:443</code> while strictly isolating them from your private home LAN (<code>${escapeHtml(liveLanCidr)}</code>), NAS, and router SSH/Admin Web UI ports.
                    </div>
                  </div>
                  <button id="btn-toggle-guest-isolation" type="button" class="hud-toggle-btn" onclick="window.toggleGuestLanIsolation(${!isoOn})" style="background: ${isoOn ? 'rgba(16, 185, 129, 0.18)' : 'rgba(0, 180, 216, 0.14)'}; color: ${isoOn ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; border-color: ${isoOn ? 'var(--status-emerald)' : 'rgba(0, 180, 216, 0.45)'}; font-weight: 800; padding: 9px 16px; max-width: 100%;">
                    ${isoOn ? '🟢 Guest LAN Isolation: ON (Click to Disable)' : '🛡️ Enable Guest LAN Isolation (Internet-Only + :443)'}
                  </button>
                </div>
              `;
            })()}

            <!-- Double-Hop Remote Client Routing -->
            <div class="card" style="margin-bottom: 0; padding: 14px 18px; background: var(--bg-surface-recessed); border-color: ${s.double_hop && !state.status?.connected ? 'rgba(245, 158, 11, 0.55)' : (s.double_hop ? 'rgba(16, 185, 129, 0.4)' : 'rgba(255, 255, 255, 0.06)')};">
              <div style="display: flex; justify-content: space-between; align-items: center; gap: 16px; flex-wrap: wrap;">
                <div>
                  <div style="font-weight: 700; color: var(--text-main); font-size: 14px; display: flex; align-items: center; gap: 8px; flex-wrap: wrap;"><span>🔀 Double-Hop Remote Client Routing</span></div>
                  <div style="font-size: 12px; color: var(--text-muted); margin-top: 3px; max-width: 560px;">
                    Send remote phone/laptop traffic out through your commercial VPN tunnel. Fail-closed: if the tunnel drops, remote clients lose internet instead of leaking out your home WAN.
                  </div>
                </div>
                <button id="btn-toggle-doublehop" class="hud-toggle-btn" style="color: ${s.double_hop ? 'var(--status-emerald)' : 'var(--text-dim)'}; font-weight: 700; white-space: nowrap;">
                  ${s.double_hop ? '🟢 DOUBLE-HOP ON' : '⚪ DOUBLE-HOP OFF'}
                </button>
              </div>
              ${s.double_hop && !state.status?.connected ? `
                <div style="margin-top: 12px; padding: 10px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
                  <span style="font-size: 12px; font-weight: 700; color: var(--status-amber);">
                    ⚠️ Outbound VPN is disconnected — remote travel clients are fail-closed until outbound VPN connects
                  </span>
                  <button type="button" class="hud-toggle-btn btn-sm" onclick="window.toggleTunnel?.()" style="background: rgba(16, 185, 129, 0.16); color: var(--status-emerald); border-color: rgba(16, 185, 129, 0.5); font-weight: 800; white-space: nowrap;">
                    🛫 Connect Outbound VPN
                  </button>
                </div>
              ` : ''}
            </div>
          </div>
          ` : ''}
        </div>
      </div>
    `;

    document.getElementById('btn-toggle-server')?.addEventListener('click', toggleServer);
    document.getElementById('btn-toggle-doublehop')?.addEventListener('click', toggleDoubleHop);
    document.getElementById('btn-add-client')?.addEventListener('click', addServerClient);
    document.querySelectorAll('.btn-view-client').forEach(btn => {
      btn.addEventListener('click', () => openClientModal(btn.getAttribute('data-name')));
    });
    document.querySelectorAll('.btn-remove-client').forEach(btn => {
      btn.addEventListener('click', () => removeServerClient(btn.getAttribute('data-name')));
    });

  } else if (state.currentRoute === 'notifications') {
    const cfg = state.notifications?.config || {};
    const hasValidTarget = hasValidNotificationTarget(cfg);
    const notifBtnColor = cfg.enabled ? (hasValidTarget ? 'var(--status-emerald)' : 'var(--status-amber)') : 'var(--text-dim)';
    const notifBtnLabel = cfg.enabled
      ? (hasValidTarget ? '🟢 NOTIFICATIONS ACTIVE' : (cfg.service === 'ntfy' || !cfg.service ? '⚠️ ENABLED — TOPIC REQUIRED' : '⚠️ ENABLED — TARGET REQUIRED'))
      : '⚪ NOTIFICATIONS DISABLED';
    container.innerHTML = `
      <!-- Master Notification Status & Live Comms Check -->
      <div id="notif-engine" data-card-id="notif-engine" class="card" style="margin-bottom: 24px;">
        ${renderCardHeader({
          id: 'notif-engine',
          icon: '🔔',
          title: 'Push &amp; Email Alerts Engine',
          subtitle: 'Real-time alerts and scheduled health digests via ntfy.sh™, Discord®, Telegram®, Webhook, or Email (SMTPS) for tunnel failovers, WAN outages, and IP changes',
          helpTopic: 'notif-engine',
          open: isCardOpen('notif-engine', true),
          pinCollapseTopRight: true,
          onToggle: "window.toggleCard('notif-engine')",
          extraRightHtml: `
            <button id="btn-toggle-notif-master" class="hud-toggle-btn" style="color: ${notifBtnColor}; font-weight: 700;${cfg.enabled && !hasValidTarget ? ' border-color: rgba(245, 158, 11, 0.5); background: rgba(245, 158, 11, 0.12);' : ''}">
              ${notifBtnLabel}
            </button>
          `
        })}
        ${isCardOpen('notif-engine', true) ? `
        <div style="padding: 20px;">
          ${renderNotifEngineCoreSection({ compact: false })}
        </div>
        ` : ''}
      </div>

      <!-- Aviation Event Reference Table -->
      <div id="notif-matrix" data-card-id="notif-matrix" class="card">
        ${renderCardHeader({
          id: 'notif-matrix',
          icon: '📋',
          title: 'Aviation Event Notification Matrix',
          subtitle: 'Reference guide to alert event categories, trigger conditions, and severity levels',
          helpTopic: 'notif-matrix',
          open: isCardOpen('notif-matrix', false),
          pinCollapseTopRight: true,
          onToggle: "window.toggleCard('notif-matrix')",
          extraRightHtml: !(state.status?.discreet_mode || state.settings?.discreet_mode)
            ? `<a href="https://github.com/Popeye-D-Sailor/wgopilot/blob/main/docs/NOTIFICATIONS.md" target="_blank" rel="noopener noreferrer" class="hud-toggle-btn btn-sm" onclick="event.stopPropagation();" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.4); font-weight: 700; text-decoration: none;">📖 Full 26-Event Reference Guide ↗</a>`
            : ''
        })}
        ${isCardOpen('notif-matrix', false) ? `
        <div style="padding: 16px 20px;">
          <div style="font-size: 12px; color: var(--text-muted); margin-bottom: 14px;">
            <strong>Top 6 of 26 alert events shown below.</strong> All push notifications utilize cockpit telemetry formatting and WAN routing bypasses.${(state.status?.discreet_mode || state.settings?.discreet_mode) ? ' Full event details remain stored locally on the router.' : ` See the <button type="button" class="hud-toggle-btn btn-xs" onclick="window.showHelpModal('notif-matrix')" style="padding: 1px 7px; color: var(--accent-cyan);">📖 Local Event Guide</button> or the full 26-event reference above for all triggers.`}
          </div>
          <div class="u-flex-col-gap8">
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong style="color: var(--status-amber);">⚡ [AUTOPILOT] Emergency Standby Swap</strong>
                <div class="u-text-115-dim">Triggered when tunnel fails and Autopilot swaps to warm standby peer in &lt;1s</div>
              </div>
              <span class="badge-warn">STANDARD (Level 3/5)</span>
            </div>
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong style="color: var(--status-amber);">🔄 [FLIGHT PLAN] Diverted to Standby Gateway</strong>
                <div class="u-text-115-dim">Triggered when automated rerouting shifts traffic to the next healthy standby server or regional pool</div>
              </div>
              <span class="badge-warn">STANDARD (Level 3/5)</span>
            </div>
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong style="color: var(--status-emerald);">🟢 [ALL CLEAR] Runway Clear — Tunnel Restored</strong>
                <div class="u-text-115-dim">Triggered when VPN tunnel cryptographic handshake and ping test recover</div>
              </div>
              <span class="badge-pass">LOW / INFO (Level 2/5)</span>
            </div>
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong style="color: var(--status-coral);">🚨 [MAYDAY] Autopilot Stalled — Action Req</strong>
                <div class="u-text-115-dim">Triggered when all automatic recovery attempts fail and intervention is needed</div>
              </div>
              <span class="badge-fail">URGENT (Level 5/5)</span>
            </div>
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong class="u-text-cyan">📡 [RADAR CONTACT] Physical WAN Link Restored</strong>
                <div class="u-text-115-dim">Triggered after physical ISP cable/fiber outage finishes and internet recovers</div>
              </div>
              <span class="badge-pass">HIGH (Level 4/5)</span>
            </div>
            <div class="card-row" style="padding: 8px 0;">
              <div>
                <strong class="u-text-main">🔑 [MAINTENANCE] Private Key Rotation Recommended</strong>
                <div class="u-text-115-dim">Dispatched once per week if private key exceeds user policy age</div>
              </div>
              <span class="badge-warn">LOW / INFO (Level 2/5)</span>
            </div>
          </div>
        </div>
        ` : ''}
      </div>
    `;
    bindNotifEngineCardEvents(container);
  } else if (state.currentRoute === 'setup') {
    const w = state.wizard;
    const isSubmitting = w.submitting;
    const isConfiguredNow = Boolean(state.status?.configured);
    const retRoute = (w.returnRoute && w.returnRoute !== 'setup') ? w.returnRoute : (isConfiguredNow ? 'quick-setup' : 'cockpit');
    const glinetVpnDetected = Boolean(
      state.status?.glinet_vpn_detected ||
      (Array.isArray(state.conflicts) && state.conflicts.some(c => {
        const s = String(typeof c === 'string' ? c : (c?.id || c?.type || c?.name || c?.service || '')).toLowerCase();
        return s.includes('gl-inet-vpn') || s.includes('glinet');
      }))
    );
    const glinetBannerHtml = glinetVpnDetected ? `
      <div id="wizard-glinet-vpn-banner" class="card" style="max-width: 720px; margin: 0 auto 18px auto; padding: 14px 18px; background: rgba(245, 158, 11, 0.10); border: 1.5px solid rgba(245, 158, 11, 0.5); text-align: left;">
        <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap;">
          <div style="flex: 1 1 320px;">
            <div style="font-size: 13.5px; font-weight: 800; color: var(--status-amber); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
              <span>🧭</span> Existing Stock VPN (WireGuard®) Detected
            </div>
            <div style="font-size: 12px; color: var(--text-main); margin-top: 4px; line-height: 1.5;">
              Your GL.iNet® router already has a stock WireGuard® VPN client configured. Import your existing WireGuard® private key directly into WGOPilot's encrypted Hardware Vault in 1 click, or stop the GL.iNet® stock VPN client so its firewall rules don't conflict with WGOPilot.
            </div>
          </div>
          <div class="u-flex-wrap-gap8" style="align-items: center;">
            <button type="button" id="btn-import-glinet-vpn" class="hud-toggle-btn" onclick="window.importGlinetVpnUI?.()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 8px 14px;">
              📥 Import Existing GL.iNet® WireGuard® Key
            </button>
            <button type="button" id="btn-disable-glinet-vpn" class="hud-toggle-btn btn-danger" onclick="window.disableGlinetVpnUI?.()" style="font-weight: 700; font-size: 12px; padding: 8px 14px;">
              🛑 Stop GL.iNet® Stock VPN Client
            </button>
          </div>
        </div>
      </div>
    ` : '';

    container.innerHTML = `
      <div class="card" style="margin-bottom: 24px; padding: 32px 24px;">
        <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 20px; flex-wrap: wrap; gap: 10px;">
          <div class="u-flex-center-wrap">
            ${isConfiguredNow ? `
              <button type="button" class="hud-toggle-btn" onclick="window.navigate('${escapeJsAttr(retRoute)}')" style="font-size: 11.5px; padding: 5px 12px; color: var(--text-dim);" title="Return to ${escapeHtml(getRouteTitle(retRoute))}">
                ⬅️ Back to ${escapeHtml(getRouteTitle(retRoute))}
              </button>
            ` : `
              <span class="badge-warn" style="font-size: 11.5px; padding: 5px 11px; font-weight: 800;">✈️ Initial First-Flight Setup Required</span>
            `}
          </div>
          <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap; margin-left: auto;">
            <button type="button" id="btn-wizard-restore-backup" class="hud-toggle-btn" onclick="window.skipFirstFlightToBackupRestore ? window.skipFirstFlightToBackupRestore() : window.navigate('backup')" style="font-size: 11.5px; padding: 5px 12px; color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;" title="Have an existing WGOPilot .tar.gz backup snapshot? Jump to Backup &amp; Restore to upload it">
              💾 Restore From Backup Snapshot
            </button>
            ${!isConfiguredNow ? `
              <button type="button" id="btn-wizard-skip-cockpit" class="hud-toggle-btn" onclick="window.skipFirstFlightWizardToCockpit ? window.skipFirstFlightWizardToCockpit() : window.navigate('cockpit')" style="font-size: 11.5px; padding: 5px 12px; color: var(--text-muted); font-weight: 700;" title="Skip wizard for this browser session and open the Cockpit directly (for Inbound Server-only or advanced manual tuning)">
                ⏭️ Skip to Cockpit (Configure Later)
              </button>
            ` : ''}
          </div>
        </div>
        <!-- Header Stepper -->
        <div class="wizard-stepper">
          <div class="wizard-step-node ${w.step === 1 ? 'active' : (w.step > 1 ? 'completed' : '')}">
            <div class="wizard-step-circle">${w.step > 1 ? '✓' : '1'}</div>
            <span>1. Choose Provider</span>
          </div>
          <div class="wizard-step-line ${w.step > 1 ? 'active' : ''}"></div>
          <div class="wizard-step-node ${w.step === 2 ? 'active' : (w.step > 2 ? 'completed' : '')}">
            <div class="wizard-step-circle">${w.step > 2 ? '✓' : '2'}</div>
            <span>2. Key & Credentials</span>
          </div>
          <div class="wizard-step-line ${w.step > 2 ? 'active' : ''}"></div>
          <div class="wizard-step-node ${w.step === 3 ? 'active' : ''}">
            <div class="wizard-step-circle">3</div>
            <span>3. Destination Gate</span>
          </div>
        </div>

        ${w.step === 1 ? `
          <!-- Step 1: Provider Selection -->
          <div style="text-align: center; margin-bottom: 18px;">
            <h2 style="font-size: 20px; font-weight: 800; color: var(--text-main); margin-bottom: 8px;">Select Your VPN Provider (for WireGuard® &amp; OpenVPN®)</h2>
            <p style="font-size: 13px; color: var(--text-muted); max-width: 640px; margin: 0 auto;">
              Choose your VPN provider below, or select <strong>Static Config Mode (.conf / .ovpn)</strong> if you are connecting to Work, an Office VPN, or a private server.
            </p>
            <div style="margin-top: 12px; display: flex; justify-content: center; align-items: center; gap: 10px; flex-wrap: wrap;">
              ${!w.provider ? `
                <span class="badge-warn" style="font-size: 11.5px; padding: 5px 12px; font-weight: 800;">🧭 Please click a VPN Provider card (or Static Config Mode .conf / .ovpn) below</span>
              ` : `
                <span class="badge-pass" style="font-size: 11.5px; padding: 5px 12px; font-weight: 800;">✓ Selected: ${escapeHtml(w.provider === 'custom' ? 'Static Config Mode (.conf / .ovpn)' : (getProviderMeta(w.provider)?.name || w.provider))}</span>
              `}
              <button type="button" id="btn-wizard-step1-next-top" class="hud-toggle-btn" ${!w.provider ? 'disabled' : ''} style="background: ${w.provider ? 'var(--accent-cyan)' : 'var(--bg-surface-recessed)'}; color: ${w.provider ? 'var(--accent-contrast-text, #040914)' : 'var(--text-dim)'}; font-weight: 800; padding: 7px 18px; font-size: 12.5px; ${!w.provider ? 'opacity: 0.55; cursor: not-allowed;' : ''}">
                Continue to Step 2 →
              </button>
            </div>
            ${w.provider && typeof window.renderProviderServiceAdvisoryBanner === 'function' ? `<div style="max-width: 720px; margin: 10px auto 0 auto;">${window.renderProviderServiceAdvisoryBanner(w.provider, 'wizard_step1')}</div>` : ''}
          </div>
          ${glinetBannerHtml}

          <div class="service-card-grid" style="grid-template-columns: repeat(auto-fit, minmax(240px, 1fr)); gap: 14px; margin-bottom: 18px;">
            ${(() => {
              const badgeFor = (m) => {
                if (!m) return '';
                if (m.status === 'unavailable' || m.status === 'discontinued') {
                  return `<span class="badge-fail" style="font-size: 10px; margin-left: auto;" title="${escapeHtml(m.notice_message || 'Service currently unavailable')}">🚨 UNAVAILABLE</span>`;
                }
                if (m.status === 'advisory' || m.status === 'deprecated' || m.notice_message) {
                  return `<span class="badge-warn" style="font-size: 10px; margin-left: auto;" title="${escapeHtml(m.notice_message || 'Service advisory active')}">⚠️ ADVISORY</span>`;
                }
                return '';
              };
              return getAutomatedProviderIds().map(pid => {
                const m = getProviderMeta(pid) || {};
                const pName = m.name || pid.toUpperCase();
                const pIcon = m.icon || '🌐';
                const pDesc = m.wizardDesc || m.bestFor || `${pName} WireGuard® & OpenVPN® automation.`;
                const pTag = m.wizardTag || `[${m.supports_tokens ? 'Token or 44-char Key' : '44-char Key'}${m.supports_pools ? ' • Auto-Pool' : (m.portForward ? ' • Port Forward' : '')}]`;
                const pDealUrl = m.dealUrl || `https://popeye-d-sailor.github.io/go/${encodeURIComponent(pid)}`;
                const pDealText = m.dealLinkLabel || '🔗 Need an account? Get Official Deal ↗';
                return `
            <div class="service-card ${w.provider === pid ? 'active' : ''} wizard-prov-card" data-provider="${escapeHtml(pid)}">
              <div>
                <div class="service-card-title u-flex-wrap-gap6" ><span>${pIcon}</span> ${escapeHtml(pName)} ${badgeFor(m)}</div>
                <div class="u-card-sub-mb10">
                  ${escapeHtml(pDesc)}
                </div>
              </div>
              <div class="u-flex-col-gap6">
                <div class="service-card-tag">${escapeHtml(pTag)}</div>
                <a href="${escapeHtml(pDealUrl)}" target="_blank" rel="noopener noreferrer" onclick="event.stopPropagation()" style="font-size: 11.5px; color: var(--accent-cyan); text-decoration: none; font-weight: 700;">${escapeHtml(pDealText)}</a>
              </div>
            </div>
                `;
              }).join('');
            })()}

            <div class="service-card ${w.provider === 'custom' ? 'active' : ''} wizard-prov-card" data-provider="custom">
              <div>
                <div class="service-card-title"><span>📁</span> Static Config Mode (.conf / .ovpn)</div>
                <div class="u-card-sub-mb10">
                  Connect to your Work / Office VPN, private VPS, or any third-party WireGuard® (.conf) or OpenVPN® (.ovpn) server.
                </div>
              </div>
              <div class="service-card-tag">[Work / Office / BYO .conf or .ovpn]</div>
            </div>
          </div>

          <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 12px; padding: 12px 16px; margin-bottom: 14px; border-radius: 10px; background: rgba(0, 180, 216, 0.06); border: 1px solid rgba(0, 180, 216, 0.25);">
            <div style="font-size: 12.5px; color: var(--text-muted);">
              💡 <strong class="u-text-main">Not sure which VPN to choose?</strong> Compare speed, WireGuard® key/token &amp; OpenVPN® (.ovpn) protocol support, and current partner deals side-by-side.
            </div>
            <button type="button" class="hud-toggle-btn" onclick="window.openProviderComparisonModal ? window.openProviderComparisonModal() : window.showHelpModal('qs-provider-wizard')" style="font-size: 12px; font-weight: 700; color: var(--accent-cyan); padding: 6px 14px;">
              🎁 Compare All ${getAutomatedProviderIds().length} Providers &amp; Deals →
            </button>
          </div>

          <div style="font-size: 11px; color: var(--text-dim); margin-bottom: 20px; text-align: center;">
            Independent third-party client integration. WireGuard®, OpenVPN®, NordVPN®, NordLynx™, Surfshark®, Proton VPN®, Mullvad®, and Private Internet Access® are trademarks of their respective owners.
          </div>

          <div style="display: flex; justify-content: flex-end; gap: 12px;">
            <button id="btn-wizard-step1-next" class="hud-toggle-btn" ${!w.provider ? 'disabled' : ''} style="background: ${w.provider ? 'var(--accent-cyan)' : 'var(--bg-surface-recessed)'}; color: ${w.provider ? 'var(--accent-contrast-text, #040914)' : 'var(--text-dim)'}; font-weight: 800; padding: 12px 28px; font-size: 14px; ${!w.provider ? 'opacity: 0.55; cursor: not-allowed;' : ''}">
              ${w.provider ? 'Continue to Credentials ➔' : 'Select a Provider Above to Continue'}
            </button>
          </div>
        ` : (w.step === 2 ? `
          <!-- Step 2: Credentials (Browser-Based Encrypted Hardware Vault OR Optional SSH) -->
          <div style="text-align: center; margin-bottom: 20px;">
            <h2 style="font-size: 20px; font-weight: 800; color: var(--text-main); margin-bottom: 8px;">
              Add your ${escapeHtml(w.provider === 'custom' ? 'Custom / Work VPN' : (getProviderMeta(w.provider)?.name || w.provider))} credentials
            </h2>
            <p style="font-size: 13px; color: var(--text-muted); max-width: 640px; margin: 0 auto;">
              ${w.provider === 'custom'
                ? 'Upload your VPN .conf or .ovpn files directly in your browser below, or import them via SSH.'
                : 'Enter your WireGuard® Private Key (and optional API token) directly into the router’s AES-256-CBC Encrypted Hardware Vault below — no SSH required!'}
            </p>
            ${w.provider !== 'custom' ? `
              <div style="margin-top: 8px; font-size: 12px;">
                <a href="${escapeHtml(getProviderMeta(w.provider)?.dealUrl || ('https://popeye-d-sailor.github.io/go/' + encodeURIComponent(w.provider.toLowerCase())))}" target="_blank" rel="noopener noreferrer" style="color: var(--accent-cyan); font-weight: 700; text-decoration: none;">
                  🎁 Don't have a ${escapeHtml(getProviderMeta(w.provider)?.name || w.provider.toUpperCase())} account yet? Get the Official Partner Deal ↗
                </a>
                <span style="color: var(--text-muted); margin: 0 8px;">•</span>
                <a href="#/help" onclick="if (window.openProviderComparisonModal) { window.openProviderComparisonModal(); } else { window.showHelpModal('qs-provider-wizard'); } return false;" style="color: var(--text-muted); text-decoration: underline;">
                  Compare all ${getAutomatedProviderIds().length} providers &amp; deals
                </a>
              </div>
            ` : ''}
          </div>
          ${glinetBannerHtml}

          ${(() => {
            const ovInstalled = Boolean(state.ovpn?.installed || state.status?.ovpn_installed);
            const ovLoading = Boolean(state.ovpn?.loading);
            const freeMb = Number(state.ovpn?.flash_free_mb || state.status?.flash_free_mb || 32);
            const wProvMeta = getProviderMeta(w.provider);
            const isWgOnlyProv = Boolean(w.provider && w.provider !== 'custom' && !providerSupportsOpenVpn(w.provider));
            const ovpnEngineBannerHtml = `
              <div class="card" style="max-width: 680px; margin: 0 auto 20px auto; padding: 14px 18px; background: ${ovInstalled ? 'rgba(16, 185, 129, 0.08)' : 'rgba(0, 180, 216, 0.06)'}; border: 1px solid ${ovInstalled ? 'rgba(16, 185, 129, 0.35)' : 'rgba(0, 180, 216, 0.3)'}; display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; text-align: left;">
                <div style="flex: 1 1 320px;">
                  <div style="font-size: 13px; font-weight: 800; color: var(--text-main); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                    <span>🛡️</span> Optional OpenVPN® Engine (.ovpn &amp; Stealth TCP :443)
                    <span class="${ovInstalled ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">${ovInstalled ? '🟢 INSTALLED' : '⚪ NOT INSTALLED (~450 KB)'}</span>
                    ${isWgOnlyProv ? `<span class="badge-warn" style="font-size: 10.5px;">ℹ️ ${escapeHtml(wProvMeta?.name || w.provider)} is WireGuard® Only</span>` : ''}
                  </div>
                  <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 3px; line-height: 1.45;">
                    ${isWgOnlyProv
                      ? escapeHtml(wProvMeta?.protocol_notices?.openvpn?.reason || `Note: ${wProvMeta?.name || w.provider} operates exclusively on WireGuard®. You only need the OpenVPN® engine (~450 KB) if you also connect to a separate Work / Custom .ovpn server.`)
                      : (ovInstalled
                        ? 'OpenVPN® Engine (openvpn-openssl + kmod-tun) is installed and ready for .ovpn profiles and Stealth TCP :443 firewall fallback.'
                        : `WireGuard® is installed by default. If you use .ovpn config files (for Work, Office, or VPN) or want Stealth TCP :443 fallback on restrictive hotel Wi-Fi, install the OpenVPN® engine (~450 KB • ${freeMb} MB free).`)}
                  </div>
                </div>
                <div>
                  ${!ovInstalled ? `
                    <button type="button" class="hud-toggle-btn" onclick="window.manageOvpnPkg('install')" ${ovLoading ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; font-size: 12px; padding: 8px 14px; white-space: nowrap;">
                      ${ovLoading ? '⏳ Installing (~450 KB)...' : '📦 1-Click Install OpenVPN® (~450 KB)'}
                    </button>
                  ` : `
                    <span style="font-size: 12px; font-weight: 700; color: var(--status-emerald);">✓ Ready for .ovpn &amp; TCP :443</span>
                  `}
                </div>
              </div>
            `;
            if (w.provider === 'custom') {
              const wgCnt = Array.isArray(state.configs) ? state.configs.length : 0;
              const ovCnt = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles.length : 0;
              const totCnt = wgCnt + ovCnt;
              return `
                <div class="card" style="max-width: 680px; margin: 0 auto 16px auto; background: rgba(0, 180, 216, 0.06); border: 1.5px dashed rgba(0, 180, 216, 0.45); padding: 24px; text-align: center;">
                  <div style="font-size: 28px; margin-bottom: 8px;">📂</div>
                  <div style="font-weight: 800; font-size: 15px; color: var(--text-main); margin-bottom: 6px;">Upload WireGuard® .conf or OpenVPN® .ovpn Profiles in Browser</div>
                  <div style="font-size: 12.5px; color: var(--text-muted); margin-bottom: 10px;">Import 1 or multiple Work, Office, VPS, or commercial VPN client <code>.conf</code> or <code>.ovpn</code> files</div>
                  <div style="margin-bottom: 14px;">
                    <span class="${totCnt > 0 ? 'badge-pass' : 'badge-warn'}" style="font-size: 11.5px; padding: 4px 10px;">
                      ${totCnt > 0 ? `🟢 Currently Uploaded: ${wgCnt} .conf & ${ovCnt} .ovpn file(s)` : '⚪ 0 .conf and 0 .ovpn files uploaded yet'}
                    </span>
                  </div>
                  ${totCnt === 0 ? `
                    <div style="margin-bottom: 14px; padding: 10px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); font-size: 12px; color: var(--status-amber); font-weight: 700;">
                      ⚠️ Upload at least one <code>.conf</code> or <code>.ovpn</code> profile to enable Step 3 tunnel activation.
                    </div>
                  ` : ''}
                  <input type="file" id="wizard-conf-upload" multiple accept=".conf,.ovpn" style="display: none;">
                  <div style="display: flex; gap: 10px; justify-content: center; flex-wrap: wrap;">
                    <button type="button" class="hud-toggle-btn" onclick="document.getElementById('wizard-conf-upload')?.click()" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 10px 22px;">
                      📥 Select .conf / .ovpn File(s) from Computer
                    </button>
                    <button type="button" class="hud-toggle-btn" onclick="window.navigate('configs')" style="color: var(--accent-cyan); font-weight: 700; padding: 10px 18px;">
                      📁 Open Full Config Dropzone
                    </button>
                  </div>
                  <div id="upload-status-queue" style="margin-top: 12px; font-size: 13px;"></div>
                </div>
                ${ovpnEngineBannerHtml}
              `;
            }
            const vList = Array.isArray(state.vaultStatus?.providers) ? state.vaultStatus.providers : (Array.isArray(state.vaultStatus?.vault) ? state.vaultStatus.vault : []);
            const pLow = String(w.provider || 'nordvpn').toLowerCase();
            const pMeta = getProviderMeta(pLow);
            const pEntry = vList.find(x => String(x.id || x.provider || x.key || '').toLowerCase() === pLow) || {};
            const hasKey = Boolean(pEntry.stored || pEntry.has_key);
            const hasTok = Boolean(pEntry.has_token);
            const supportsTok = pEntry.supports_tokens !== undefined ? Boolean(pEntry.supports_tokens) : providerSupportsTokens(pLow);
            const tokLabel = pMeta?.tokenLabel || `${pMeta?.name || w.provider.toUpperCase()} Access Token (Auto-Fetches Your Private Key)`;
            const tokPlaceholder = pMeta?.tokenPlaceholder || `Paste ${pMeta?.name || w.provider.toUpperCase()} Access Token`;
            const authSecretLbl = pMeta?.authSecretLabel || 'Access Token';
            const keyHelpNote = pMeta?.portalNote ? escapeHtml(pMeta.portalNote) : `Encrypted with hardware-derived AES-256-CBC in ${escapeHtml(COCKPIT_DEFAULTS.PATHS.VAULT)} (0600 permissions) and immediately zeroed from memory.`;
            return `
              <div class="card" style="max-width: 680px; margin: 0 auto 16px auto; background: var(--bg-surface-recessed); border: 1.5px solid ${(hasKey || hasTok) ? 'rgba(16, 185, 129, 0.45)' : 'rgba(0, 180, 216, 0.4)'}; padding: 20px;">
                <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; margin-bottom: 14px;">
                  <div style="font-size: 13.5px; font-weight: 800; color: var(--text-main);">
                    🔐 Encrypted Hardware Vault (${escapeHtml(getProviderMeta(w.provider)?.name || w.provider)})
                  </div>
                  <div class="u-flex-gap6-wrap">
                    ${hasKey
                      ? `<span class="badge-pass" style="font-size: 11px;">🔒 Private Key Stored in Vault</span>`
                      : `<span class="badge-warn" style="font-size: 11px;">⚪ No Private Key Stored Yet</span>`}
                    ${supportsTok
                      ? (hasTok ? `<span class="badge-pass" style="font-size: 11px;">🔑 ${escapeHtml(authSecretLbl)} Stored &amp; Key Registered</span>` : `<span class="badge-pass" style="font-size: 11px;">🟢 Supports ${escapeHtml(authSecretLbl)} OR 44-Char Key</span>`)
                      : `<span class="badge-neutral" style="font-size: 11px;">🔑 Uses 44-Char Private Key</span>`}
                  </div>
                </div>

                ${supportsTok ? `
                  <div class="form-group" style="margin-bottom: 14px; padding-bottom: 14px; border-bottom: 1px solid var(--border-subtle);">
                    <label class="form-label">Option A — ${escapeHtml(tokLabel)}</label>
                    <div class="u-flex-wrap-gap8">
                      <div class="secret-input-wrap" style="flex: 1 1 260px;">
                        <input type="password" id="wizard-vault-token" data-secret-protected="1" autocomplete="off" class="cockpit-input secret-protected-input" placeholder="${hasTok ? `•••••••••••••••••••••••• (Stored in Vault — enter new ${escapeHtml(authSecretLbl.toLowerCase())} to replace)` : escapeHtml(tokPlaceholder)}" style="width: 100%; font-family: var(--font-mono); font-size: 12.5px;">
                        <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('wizard-vault-token', this)" title="Show / Hide ${escapeHtml(authSecretLbl)} (Copy &amp; Right-Click Disabled)">👁️</button>
                      </div>
                      <button type="button" class="hud-toggle-btn" onclick="window.saveWizardVaultCredential('token')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 16px; white-space: nowrap;">
                        🔑 Fetch &amp; Seal Key in Vault
                      </button>
                    </div>
                    <div class="form-help">Automatically fetches/registers your WireGuard® key with ${escapeHtml(getProviderMeta(w.provider)?.name || w.provider)}, seals both in the AES-256-CBC Hardware Vault (<code>0600</code>), and wipes the input from memory.</div>
                  </div>
                ` : ''}

                <div class="form-group u-mb-0" >
                  <label class="form-label">${supportsTok ? 'Option B — Or Paste ' : ''}44-Character Curve25519 WireGuard® Private Key</label>
                  <div class="u-flex-wrap-gap8">
                    <div class="secret-input-wrap" style="flex: 1 1 260px;">
                      <input type="password" id="wizard-vault-key" data-secret-protected="1" autocomplete="off" class="cockpit-input secret-protected-input" placeholder="${hasKey ? '•••••••••••••••••••••••••••••••••••••••••••= (Key stored — enter new key to replace)' : 'Paste 44-character WireGuard® Private Key ending in ='}" style="width: 100%; font-family: var(--font-mono); font-size: 12.5px;">
                      <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('wizard-vault-key', this)" title="Show / Hide Private Key (Copy & Right-Click Disabled)">👁️</button>
                    </div>
                    <button type="button" class="hud-toggle-btn" onclick="window.saveWizardVaultCredential('key')" style="${supportsTok ? 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);' : 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914);'} font-weight: 800; padding: 9px 18px; white-space: nowrap;">
                      🔒 Validate &amp; Save Key
                    </button>
                  </div>
                  <div class="form-help">${keyHelpNote}</div>
                </div>
              </div>
              ${ovpnEngineBannerHtml}
            `;
          })()}

          <div style="display: flex; justify-content: space-between; gap: 12px; max-width: 680px; margin: 0 auto;">
            <button id="btn-wizard-step2-back" class="hud-toggle-btn" style="color: var(--text-dim); font-weight: 700; padding: 12px 24px;">
              ⬅ Back
            </button>
            <button id="btn-wizard-step2-next" class="hud-toggle-btn" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 12px 28px; font-size: 14px;">
              Continue to Destination Gate ➔
            </button>
          </div>        ` : `
          <!-- Step 3: Destination Gate & Avionics Tuning -->
          <div style="text-align: center; margin-bottom: 24px;">
            <h2 style="font-size: 20px; font-weight: 800; color: var(--text-main); margin-bottom: 8px;">Select Initial Destination Gate &amp; Core Security Defaults</h2>
            <p style="font-size: 13px; color: var(--text-muted); max-width: 640px; margin: 0 auto;">
              Review your destination gate, Kill Switch, Autopilot, router boot auto-connect, and clock drift sync before launching your tunnel.
            </p>
          </div>

          <div id="wizard-step3-card" class="card" style="max-width: 720px; margin: 0 auto 28px auto; background: var(--bg-surface-recessed); padding: 22px 24px;">
            ${w.provider === 'custom' ? `
              <div class="form-group">
                <label class="form-label">Uploaded Work / Custom VPN Profile (.conf / .ovpn)</label>
                <select id="wizard-select-custom-profile" class="cockpit-select u-w-100" >
                  ${(() => {
                    const wgConfigs = Array.isArray(state.configs) ? state.configs : [];
                    const ovpnProfiles = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles : [];
                    const allProfiles = [
                      ...wgConfigs.map(c => ({ name: c.filename, type: 'WireGuard® (.conf)' })),
                      ...ovpnProfiles.map(p => ({ name: p.filename, type: 'OpenVPN® (.ovpn)' }))
                    ];
                    if (allProfiles.length === 0) {
                      return '<option value="">No custom profiles uploaded yet</option>';
                    }
                    return allProfiles.map(p => `<option value="${escapeHtml(p.name)}">${escapeHtml(p.name)} [${escapeHtml(p.type)}]</option>`).join('');
                  })()}
                </select>
                <div class="form-help">Select the uploaded WireGuard® (<code>.conf</code>) or OpenVPN® (<code>.ovpn</code>) profile you want to activate (or keep staged for on-demand use).</div>
              </div>
              <div class="form-group">
                <label class="form-label">Provider City &amp; Server Group Automation</label>
                <div style="padding: 9px 14px; background: rgba(255, 255, 255, 0.03); border: 1px solid var(--border-subtle); border-radius: var(--radius-sm); color: var(--text-muted); font-size: 12px; font-weight: 700;">
                  🔒 Locked — Static <code>.conf</code> / <code>.ovpn</code> Profile Mode (Endpoint, DNS &amp; keys are defined by your uploaded file)
                </div>
              </div>
            ` : `
            <div class="form-group">
              <label class="form-label">Primary Destination City / Gate</label>
              ${(() => {
                const isWanPlaceholder = (v) => !v || /^(none|direct\s+wan|native\s+wan)/i.test(String(v).trim());
                const candCity = !isWanPlaceholder(w.city) ? w.city : (!isWanPlaceholder(state.status?.city) ? state.status.city : (!isWanPlaceholder(state.status?.location) ? state.status.location : 'charlotte'));
                const rawSel = String(candCity || 'charlotte').trim();
                const dispLabel = window.formatDestinationLabel
                  ? window.formatDestinationLabel(rawSel.includes(':') ? rawSel : (state.status?.city && !isWanPlaceholder(state.status.city) && state.status.city.toLowerCase().startsWith(rawSel.toLowerCase()) ? state.status.city : rawSel))
                  : rawSel;
                return `
                  <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; padding: 12px 16px; background: var(--bg-card); border: 1.5px solid rgba(0, 180, 216, 0.45); border-radius: var(--radius-sm);">
                    <div>
                      <div class="u-label-caps">Selected Destination Gate</div>
                      <div style="font-size: 15px; font-weight: 800; color: var(--accent-cyan); margin-top: 2px;">
                        🌐 ${escapeHtml(dispLabel)}
                      </div>
                    </div>
                    <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('servers-gate')" style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 9px 18px; font-size: 13px;">
                      🌐 Select Destination Gate...
                    </button>
                  </div>
                  <input type="hidden" id="wizard-select-city" value="${escapeHtml(rawSel)}">
                `;
              })()}
              <div class="form-help">Click <strong>Select Destination Gate...</strong> to browse ${(state.destinations?.length && (!w.provider || !state.destinationsProvider || String(state.destinationsProvider).toLowerCase() === String(w.provider).toLowerCase())) ? `${state.destinations.length} countries` : 'all available countries'}, cities, 3-letter airport codes, or custom aliases from your provider's live catalog.</div>
            </div>

            <div class="grid-2" style="gap: 14px; margin-bottom: 14px;">
              <div class="form-group u-mb-0" >
                <label class="form-label">🌐 Gate Select Mode</label>
                ${(() => {
                  const pLow = String(w.provider || 'nordvpn').toLowerCase();
                  const provSupportsPools = providerSupportsPools(pLow) && (w.serverGroup || 'standard') === 'standard';
                  const hasDedicated = (w.serverGroup === 'dedicated' || w.gateSelect === 'dedicated');
                  const effGateMode = w.serverGroup === 'dedicated'
                    ? 'dedicated'
                    : ((!provSupportsPools && w.gateSelect === 'pool') ? 'server' : (w.gateSelect || (provSupportsPools ? 'pool' : 'server')));
                  return `
                <select id="wizard-select-gatemode" class="cockpit-select u-w-100" onchange="state.wizard.gateSelect = this.value;">
                  ${provSupportsPools ? `<option value="pool" ${effGateMode === 'pool' ? 'selected' : ''}>🌐 Provider Pool (City/Country Cluster)</option>` : ''}
                  <option value="server" ${effGateMode === 'server' ? 'selected' : ''}>⚡ Fastest Server (Lowest-load standalone server)</option>
                  ${hasDedicated ? `<option value="dedicated" ${effGateMode === 'dedicated' ? 'selected' : ''}>🔒 Dedicated IP</option>` : ''}
                  <option value="manual" ${effGateMode === 'manual' ? 'selected' : ''}>${provSupportsPools ? '🎯 Manual (Pick City Pool domain or standalone server)' : '🎯 Manual (Pick standalone server)'}</option>
                </select>
                  `;
                })()}
              </div>
              <div class="form-group u-mb-0" >
                <label class="form-label">🛡️ Server Specialty Group</label>
                ${(() => {
                  const pLow = String(w.provider || 'nordvpn').toLowerCase();
                  const pMeta = getProviderMeta(pLow);
                  const grps = (pMeta && Array.isArray(pMeta.groups) && pMeta.groups.length) ? pMeta.groups : [['standard', 'Standard']];
                  const curGrp = grps.some(g => g[0] === w.serverGroup) ? w.serverGroup : 'standard';
                  return `
                <select id="wizard-select-servergroup" class="cockpit-select u-w-100" onchange="state.wizard.serverGroup = this.value; window.renderContentArea();">
                  ${grps.map(([k, lbl]) => `<option value="${k}" ${curGrp === k ? 'selected' : ''}>${escapeHtml(lbl)}</option>`).join('')}
                </select>
                  `;
                })()}
              </div>
            </div>
            ${typeof window.renderProviderServiceAdvisoryBanner === 'function' ? window.renderProviderServiceAdvisoryBanner(w.provider, 'wizard_step3') : ''}
            `}

            <div class="grid-2" style="gap: 14px; margin-bottom: 14px;">
              <div class="form-group u-mb-0" >
                <label class="form-label">🔒 Cabin Seal (Firewall Kill Switch)</label>
                <select id="wizard-select-killswitch" class="cockpit-select u-w-100" onchange="state.wizard.killSwitch = (this.value === '1');">
                  <option value="1" ${w.killSwitch !== false ? 'selected' : ''}>🟢 STRICT — Leaks Blocked (Recommended)</option>
                  <option value="0" ${w.killSwitch === false ? 'selected' : ''}>⚪ OFF — Permissive WAN Fallback</option>
                </select>
                <div class="form-help">Blocks unencrypted LAN-to-WAN traffic if the VPN drops.</div>
              </div>
              <div class="form-group u-mb-0" >
                <label class="form-label">✈️ Autopilot Self-Healing</label>
                <select id="wizard-select-autopilot" class="cockpit-select u-w-100" onchange="state.wizard.autopilot = (this.value === '1');">
                  <option value="1" ${w.autopilot !== false ? 'selected' : ''}>🟢 ON — Every 5m Self-Healing (Recommended)</option>
                  <option value="0" ${w.autopilot === false ? 'selected' : ''}>⚪ OFF — Manual Failover Only</option>
                </select>
                <div class="form-help">Monitors tunnel handshake, packet loss &amp; standby failover.</div>
              </div>
            </div>

            <div class="grid-2" style="gap: 14px; margin-bottom: 14px;">
              <div class="form-group u-mb-0" >
                <label class="form-label">🔄 On Router Boot-Up (Auto-Connect)</label>
                <select id="wizard-select-autoconnect" class="cockpit-select u-w-100" onchange="state.wizard.autoConnect = (this.value === '1');">
                  <option value="1" ${w.autoConnect !== false ? 'selected' : ''}>🟢 Auto-Connect VPN on Boot (Recommended)</option>
                  <option value="0" ${w.autoConnect === false ? 'selected' : ''}>⚪ Manual Connect Only After Reboot</option>
                </select>
                <div class="form-help">Automatically restores your VPN tunnel after power loss or reboot.</div>
              </div>
              <div class="form-group u-mb-0" >
                <label class="form-label">🕒 Boot &amp; Runtime Clock Drift Sync</label>
                <select id="wizard-select-clocksync" class="cockpit-select u-w-100" onchange="state.wizard.clockSyncMode = this.value;">
                  <option value="auto_https" ${(w.clockSyncMode || 'auto_https') === 'auto_https' ? 'selected' : ''}>🟢 Auto HTTPS/NTP Clock Drift Fix (Recommended)</option>
                  <option value="ntp_only" ${w.clockSyncMode === 'ntp_only' ? 'selected' : ''}>🟡 Standard OpenWrt® NTP Only (sysntpd)</option>
                  <option value="off" ${w.clockSyncMode === 'off' ? 'selected' : ''}>⚪ Off (Manual Clock Management)</option>
                </select>
                <div class="form-help">Fixes battery-less router clock resets so WireGuard® handshakes never stall.</div>
              </div>
            </div>

            <div class="grid-2" style="gap: 14px;">
              <div class="form-group u-mb-0" >
                <label class="form-label">🛡️ IPv6 Leak Protection Policy</label>
                <select id="wizard-select-ipv6mode" class="cockpit-select u-w-100" onchange="state.wizard.ipv6Mode = this.value;">
                  <option value="block" ${(w.ipv6Mode || 'block') === 'block' ? 'selected' : ''}>🔒 Block Unencrypted IPv6 (IPv4 Tunnel — Recommended)</option>
                  <option value="tunnel" ${w.ipv6Mode === 'tunnel' ? 'selected' : ''}>🌐 Tunnel Encrypted IPv6</option>
                  <option value="native" ${w.ipv6Mode === 'native' ? 'selected' : ''}>⚪ Native ISP IPv6 (Permissive)</option>
                </select>
              </div>
              <div class="form-group u-mb-0" >
                <label class="form-label">🌐 Encrypted Tunnel DNS Resolver</label>
                <select id="wizard-select-dnsmode" class="cockpit-select u-w-100" onchange="state.wizard.dnsMode = this.value;">
                  <option value="provider" ${(w.dnsMode || 'provider') === 'provider' ? 'selected' : ''}>🛡️ Provider Encrypted DNS (Recommended)</option>
                  <option value="cloudflare" ${w.dnsMode === 'cloudflare' ? 'selected' : ''}>⚡ Cloudflare® Privacy DNS (1.1.1.1 / 1.0.0.1)</option>
                  <option value="quad9" ${w.dnsMode === 'quad9' ? 'selected' : ''}>🛡️ Quad9® Malware-Blocking DNS (9.9.9.9)</option>
                </select>
              </div>
            </div>
          </div>

          <div style="display: flex; justify-content: space-between; max-width: 680px; margin: 0 auto;">
            <button id="btn-wizard-step3-back" class="hud-toggle-btn" ${isSubmitting ? 'disabled' : ''} style="color: var(--text-dim); font-weight: 700; padding: 12px 24px;">
              ⬅ Back
            </button>
            <button id="btn-wizard-finish" class="hud-toggle-btn" ${isSubmitting ? 'disabled' : ''} style="background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); font-weight: 800; padding: 12px 32px; font-size: 14px; box-shadow: 0 4px 20px var(--accent-cyan-glow);">
              ${isSubmitting ? '🚀 Connecting Destination Gate...' : '🚀 Finish & Apply'}
            </button>
          </div>
        `)}
      </div>
    `;

    // Bind Wizard Event Listeners
    document.querySelectorAll('.wizard-prov-card').forEach(card => {
      const prov = card.getAttribute('data-provider');
      card.addEventListener('click', () => {
        const now = Date.now();
        const prev = window._lastWizardProvClick;
        window._lastWizardProvClick = { prov, ts: now };
        setWizardProvider(prov);
        if (prev && prev.prov === prov && (now - prev.ts) <= 450) {
          window._lastWizardProvClick = null;
          setWizardStep(2);
        }
      });
      card.addEventListener('dblclick', () => {
        window._lastWizardProvClick = null;
        setWizardProvider(prov);
        setWizardStep(2);
      });
    });

    const onWizardStep1Next = () => {
      if (!w.provider) {
        showToast('🧭 Please select a VPN provider card (or Static Config Mode .conf / .ovpn) first.', 'warning');
        return;
      }
      setWizardStep(2);
    };
    document.getElementById('btn-wizard-step1-next')?.addEventListener('click', onWizardStep1Next);
    document.getElementById('btn-wizard-step1-next-top')?.addEventListener('click', onWizardStep1Next);

    document.getElementById('btn-wizard-step2-back')?.addEventListener('click', () => setWizardStep(1));
    document.getElementById('btn-wizard-step2-next')?.addEventListener('click', async () => {
      if (w.provider === 'custom') {
        const wgCnt = Array.isArray(state.configs) ? state.configs.length : 0;
        const ovCnt = Array.isArray(state.ovpn?.profiles) ? state.ovpn.profiles.length : 0;
        if ((wgCnt + ovCnt) === 0) {
          showToast('⚠️ Please upload at least one .conf or .ovpn profile first before continuing.', 'warning');
          return;
        }
      }
      if (w.provider && w.provider !== 'custom') {
        const keyEl = document.getElementById('wizard-vault-key');
        const tokEl = document.getElementById('wizard-vault-token');
        let savedThisClick = false;
        if (keyEl && keyEl.value.trim()) {
          const ok = await window.saveWizardVaultCredential?.('key');
          if (ok === false || document.getElementById('wizard-vault-key')?.value.trim()) return;
          if (ok === true) savedThisClick = true;
        }
        if (tokEl && tokEl.value.trim()) {
          const ok = await window.saveWizardVaultCredential?.('token');
          if (ok === false || document.getElementById('wizard-vault-token')?.value.trim()) return;
          if (ok === true) savedThisClick = true;
        }
        if (!savedThisClick && !state.vaultStatus?.providers && !state.vaultStatus?.vault) {
          try {
            const vRes = await ubus.call('wgopilot', 'getVaultStatus');
            if (vRes) state.vaultStatus = vRes;
          } catch (_) {}
        }
        const vList = Array.isArray(state.vaultStatus?.providers) ? state.vaultStatus.providers : (Array.isArray(state.vaultStatus?.vault) ? state.vaultStatus.vault : []);
        const pLow = String(w.provider || '').toLowerCase();
        const pEntry = vList.find(x => String(x.id || x.provider || x.key || '').toLowerCase() === pLow) || {};
        const hasStoredCred = Boolean(pEntry.stored || pEntry.has_key || pEntry.has_token);
        if (!savedThisClick && !hasStoredCred) {
          const supportsTok = pEntry.supports_tokens !== undefined ? Boolean(pEntry.supports_tokens) : providerSupportsTokens(pLow);
          const authSecretLbl = getProviderMeta(w.provider)?.authSecretLabel || 'Access Token';
          showToast(
            supportsTok
              ? `🔐 Please enter and save your ${getProviderMeta(w.provider)?.name || w.provider} Private Key or ${authSecretLbl} before continuing.`
              : `🔐 Please enter and save your ${getProviderMeta(w.provider)?.name || w.provider} 44-character WireGuard® Private Key before continuing.`,
            'warning'
          );
          document.getElementById(supportsTok ? 'wizard-vault-token' : 'wizard-vault-key')?.focus();
          return;
        }
      }
      setWizardStep(3);
    });
    document.getElementById('wizard-vault-token')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        window.saveWizardVaultCredential?.('token');
      }
    });
    document.getElementById('wizard-vault-key')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        window.saveWizardVaultCredential?.('key');
      }
    });
    document.getElementById('wizard-conf-upload')?.addEventListener('change', async (e) => {
      const picked = Array.from(e.target.files || []);
      e.target.value = '';
      if (picked.length > 0) {
        await handleFilesUpload(picked);
        if (state.currentRoute === 'setup') renderContentArea();
      }
    });

    document.getElementById('btn-wizard-step3-back')?.addEventListener('click', () => setWizardStep(2));
    document.getElementById('btn-wizard-finish')?.addEventListener('click', finishSetupWizard);
  }
}
window.renderSecondaryRouteContent = renderSecondaryRouteContent;
// ==============================================================================
// Shared Full-Page & In-Place Popup Card Renderers + Event Binders (B-06, B-07, W-01)
// ==============================================================================

export function renderInboundNatNotice(serverState = state.server, { focusMeshInPlace = false } = {}) {
  return renderInboundNatNoticeBanner(serverState, Boolean(focusMeshInPlace));
}
window.renderInboundNatNotice = renderInboundNatNotice;

export function renderServerRemoteGuardCard({ inPopup = false } = {}) {
  const s = state.server || {};
  const rg = s.remote_guard || {};
  const rgOn = !!rg.enabled;
  const natStatus = String(rg.wan_posture || rg.wan_nat_status || 'public').toUpperCase();
  const natIp = rg.wan_ip || rg.wan_device_ip || s.endpoint || 'Auto';
  const defSrvPort = COCKPIT_DEFAULTS.SERVER_PORT ?? 51821;
  const defFbPort = COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443;
  const ovpnTcpPort = Number(s.ovpn_tcp_port) || (COCKPIT_DEFAULTS.FALLBACK_HTTPS_PORT ?? 443);
  const ovpnUdpPort = Number(s.ovpn_udp_port) || (COCKPIT_DEFAULTS.OVPN_PORT ?? 1194);
  const srvPort = s.port || defSrvPort;
  const fbPort = rg.fallback_port ?? defFbPort;
  const upnpOn = rg.upnp !== false;
  const meshMode = rg.mesh_mode || rg.mesh_failover || 'auto';
  const freeFlash = Number(rg.free_flash_mb ?? state.status?.flash_free_mb ?? 16);
  const ts = rg.tailscale || { installed: !!rg.tailscale_installed, running: !!rg.tailscale_running, ip: rg.tailscale_ip || '' };
  const zt = rg.zerotier || { installed: !!rg.zerotier_installed, running: !!rg.zerotier_running };
  const open = inPopup || isCardOpen('server-remote-guard', false);
  const hasLivePeerHandshake = Array.isArray(s.clients) && s.clients.some(c =>
    c && c.enabled !== false && ((Number(c.latest_handshake ?? -1) >= 0) || Number(c.rx_bytes || 0) > 0 || Boolean(c.ovpn_connected || c.active_transport === 'ovpn_tcp' || c.active_transport === 'ovpn_udp'))
  );
  const isPfVerified = Boolean(s.upstream_pf_verified || rg.upstream_pf_verified || hasLivePeerHandshake);
  const natBadge = natStatus === 'PUBLIC'
    ? `<span class="badge-pass">🟢 Public Routable WAN (${escapeHtml(natIp)})</span>`
    : (natStatus === 'DOUBLE_NAT'
      ? (isPfVerified
          ? `<span class="badge-pass">🟢 Double-NAT Port-Forward Verified (WAN ${escapeHtml(natIp)}${s.endpoint ? ` → Public ${escapeHtml(s.endpoint)}` : ''})</span>`
          : `<span class="badge-warn">🟡 Double-NAT Detected (WAN ${escapeHtml(natIp)}${s.endpoint ? ` • Public ${escapeHtml(s.endpoint)}` : ''}) — UPnP Auto-Pinhole Active</span>`)
      : `<span class="badge-fail">🔴 Carrier-Grade NAT (CGNAT ${escapeHtml(natIp)}) — Mesh Backup Recommended</span>`);

  const rgBadgesHtml = `
    <span class="${rgOn ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10.5px;">${rgOn ? '🟢 AWAY MODE ARMED' : '⚪ DEFAULT OFF'}</span>
    <span class="${natStatus === 'PUBLIC' ? 'badge-pass' : (natStatus === 'DOUBLE_NAT' && isPfVerified ? 'badge-pass' : 'badge-warn')}" style="font-size: 10px;">${natStatus === 'PUBLIC' ? 'PUBLIC WAN' : (natStatus === 'DOUBLE_NAT' ? (isPfVerified ? 'DOUBLE-NAT PF OK' : 'DOUBLE-NAT') : 'CGNAT')}</span>
    ${ts.running ? '<span class="badge-pass" style="font-size: 10px;">Tailscale® ON</span>' : ''}
    ${zt.running ? '<span class="badge-pass" style="font-size: 10px;">ZeroTier® ON</span>' : ''}
  `;
  const rgArmBtnHtml = `
    <button class="hud-toggle-btn" onclick="window.saveRemoteGuardUI({ enabled: ${!rgOn} })" style="background: ${rgOn ? 'rgba(16, 185, 129, 0.18)' : 'var(--accent-cyan)'}; color: ${rgOn ? 'var(--status-emerald)' : 'var(--accent-contrast-text, #040914)'}; border-color: ${rgOn ? 'var(--status-emerald)' : 'var(--accent-cyan)'}; font-weight: 800; padding: 9px 18px; white-space: nowrap;">
      ${rgOn ? '🟢 Away Mode: ON (Click to Turn Off)' : '🛫 Arm Remote Guard (Away Mode)'}
    </button>
  `;

  return `
    <div ${inPopup ? '' : 'id="server-remote-guard" '}data-card-id="server-remote-guard" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'}; background: var(--bg-surface-recessed); border: 1.5px solid ${rgOn ? 'var(--status-emerald)' : 'rgba(0, 180, 216, 0.32)'};">
      ${inPopup ? renderInboundNatNotice(s, { focusMeshInPlace: true }) : ''}
      ${inPopup ? `
      <div class="card-header" style="flex-wrap: wrap; gap: 12px; align-items: center;">
        <div class="u-flex-center-wrap" style="gap: 6px;">${rgBadgesHtml}</div>
        <div class="u-flex-center-wrap" style="margin-left: auto;">${rgArmBtnHtml}</div>
      </div>
      ` : renderCardHeader({
        id: 'server-remote-guard',
        icon: '🛫',
        title: 'Remote Management Guard (Away Mode) &amp; Anti-Lockout Watchdog',
        subtitle: `Turn this ON before traveling. Autopilot verifies every 5 minutes that <code>wgserver</code> and its WAN firewall rules are up, opens a secondary WireGuard® <strong>UDP</strong> fallback port (default <code>UDP :${escapeHtml(String(defFbPort))}</code>; separate from OpenVPN® <code>TCP :${escapeHtml(String(ovpnTcpPort))} / UDP :${escapeHtml(String(ovpnUdpPort))}</code>) so hotel/airport Wi-Fi cannot block your VPN port, dispatches push alerts if your Home WAN Public IP or NAT posture changes, and auto-starts your Mesh backup if CGNAT or a port lockout occurs.`,
        helpTopic: 'server-remote-guard',
        helpTitle: 'Open Help for Remote Management Guard (Away Mode) & Mesh',
        relatedKey: 'server-remote-guard',
        badgesHtml: rgBadgesHtml,
        open,
        inPopup: false,
        headerStyle: 'flex-wrap: wrap; gap: 12px; align-items: flex-start;',
        pinCollapseTopRight: true,
        extraRightHtml: rgArmBtnHtml
      })}
      ${open ? `
      <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; padding: 10px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-subtle); border: 1px solid var(--border-subtle); margin-bottom: 14px;">
        <div class="u-flex-center-wrap">
          <span class="u-label-caps">WAN Inbound Reachability:</span>
          ${natBadge}
        </div>
        <div style="font-size: 11.5px; color: var(--text-muted); font-family: var(--font-mono);">
          WireGuard® Primary: UDP :${escapeHtml(srvPort)} ${Number(fbPort) > 0 ? `• Fallback: UDP :${escapeHtml(fbPort)} → UDP :${escapeHtml(srvPort)}` : '• Fallback Port: Off'} • OpenVPN®: TCP :${escapeHtml(String(ovpnTcpPort))} / UDP :${escapeHtml(String(ovpnUdpPort))}
        </div>
      </div>

      <div style="margin-bottom: 14px;">
        <div style="font-size: 11px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 800; margin-bottom: 8px; letter-spacing: 0.4px;">
          🕸️ Optional Zero-Port-Forward Mesh Backup (Punches Through CGNAT, Cellular &amp; Double-NAT)
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(260px, 1fr)); gap: 12px;">
          <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); border-color: ${ts.running ? 'rgba(16, 185, 129, 0.4)' : 'var(--border-subtle)'}; display: flex; flex-direction: column; justify-content: space-between; gap: 10px;">
            <div>
              <div class="u-flex-between-wrap">
                <strong style="font-size: 13px; color: var(--text-main); flex: 1 1 150px;">🐦 Tailscale® (Mesh Backup)</strong>
                <span class="${ts.running ? 'badge-pass' : (ts.installed ? 'badge-warn' : 'badge-neutral')}" style="font-size: 10px; flex-shrink: 0;">
                  ${ts.running ? '🟢 RUNNING' : (ts.installed ? '⏸️ INSTALLED (STOPPED)' : '⚪ NOT INSTALLED')}
                </span>
              </div>
              <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 5px; line-height: 1.45;">
                <strong>Best for Simplicity:</strong> Sign in with Google, Apple, or GitHub — zero port forwarding required (~12 MB flash; ${freeFlash} MB free).
              </div>
              ${ts.ip ? `
                <div style="margin-top: 6px; display: flex; align-items: center; gap: 6px; flex-wrap: wrap;">
                  <span style="font-size: 11px; color: var(--text-dim);">Tailscale® IP:</span>
                  <code style="font-size: 11.5px; color: var(--accent-cyan); font-family: var(--font-mono);">${escapeHtml(ts.ip)}</code>
                  <button type="button" class="hud-toggle-btn btn-xs" onclick="window.copyTextToClipboard?.('${escapeJsAttr(ts.ip)}', 'Tailscale® IP copied to clipboard', this)" title="Copy Tailscale® IP" style="padding: 2px 7px; font-size: 10.5px;">📋</button>
                </div>
              ` : ''}
            </div>
            <div class="u-flex-wrap-gap8">
              ${!ts.installed ? `
                <button class="hud-toggle-btn btn-save-setting" onclick="window.manageMeshPkg('tailscale', 'install')" style="font-size: 11.5px; padding: 6px 12px;">📦 1-Click Install &amp; Start Tailscale®</button>
              ` : `
                <button class="hud-toggle-btn" onclick="window.manageMeshPkg('tailscale', '${ts.running ? 'stop' : 'start'}')" style="color: ${ts.running ? 'var(--status-amber)' : 'var(--status-emerald)'}; font-weight: 700; font-size: 11.5px; padding: 6px 12px;">${ts.running ? '⏹️ Stop Tailscale®' : '▶️ Start Tailscale®'}</button>
                <button class="hud-toggle-btn btn-danger" onclick="window.manageMeshPkg('tailscale', 'remove')" style="font-size: 11.5px; padding: 6px 10px;">🗑️ Uninstall (Reclaim Flash)</button>
              `}
            </div>
          </div>

          <div class="card" style="padding: 12px 14px; background: var(--bg-surface-recessed); border-color: ${zt.running ? 'rgba(16, 185, 129, 0.4)' : 'var(--border-subtle)'}; display: flex; flex-direction: column; justify-content: space-between; gap: 10px;">
            <div>
              <div class="u-flex-between-wrap">
                <strong style="font-size: 13px; color: var(--text-main); flex: 1 1 150px;">🌐 ZeroTier® (Layer-2 Virtual Ethernet)</strong>
                <span class="${zt.running ? 'badge-pass' : (zt.installed ? 'badge-warn' : 'badge-neutral')}" style="font-size: 10px; flex-shrink: 0;">
                  ${zt.running ? '🟢 RUNNING' : (zt.installed ? '⏸️ INSTALLED (STOPPED)' : '⚪ NOT INSTALLED')}
                </span>
              </div>
              <div style="font-size: 11.5px; color: var(--text-muted); margin-top: 5px; line-height: 1.45;">
                <strong>Best for Compact Flash &amp; L2 Bridging:</strong> Lightweight (~2 MB flash) virtual Ethernet switch that joins your devices by 16-digit Network ID without opening WAN ports.
              </div>
            </div>
            <div class="u-flex-wrap-gap8">
              ${!zt.installed ? `
                <button class="hud-toggle-btn btn-save-setting" onclick="window.manageMeshPkg('zerotier', 'install')" style="font-size: 11.5px; padding: 6px 12px;">📦 1-Click Install &amp; Start ZeroTier®</button>
              ` : `
                <button class="hud-toggle-btn" onclick="window.manageMeshPkg('zerotier', '${zt.running ? 'stop' : 'start'}')" style="color: ${zt.running ? 'var(--status-amber)' : 'var(--status-emerald)'}; font-weight: 700; font-size: 11.5px; padding: 6px 12px;">${zt.running ? '⏹️ Stop ZeroTier®' : '▶️ Start ZeroTier®'}</button>
                <button class="hud-toggle-btn btn-danger" onclick="window.manageMeshPkg('zerotier', 'remove')" style="font-size: 11.5px; padding: 6px 10px;">🗑️ Uninstall (Reclaim Flash)</button>
              `}
            </div>
          </div>
        </div>
      </div>

      <div style="padding-top: 12px; border-top: 1px solid var(--border-subtle);">
        <div class="u-flex-between-mb10">
          <span class="u-label-caps">
            🔬 Advanced Port &amp; Failover Controls (Recommended Defaults Pre-Configured)
          </span>
          <button class="hud-toggle-btn btn-primary" onclick="window.saveRemoteGuardUI()" style="font-size: 11.5px; padding: 6px 14px;">
            💾 Save Guard Tuning
          </button>
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(190px, 1fr)); gap: 12px; align-items: start;">
          <div>
            <label class="form-label" for="rg-input-primary-port">Primary WG Server Port (UDP)</label>
            <input id="rg-input-primary-port" aria-label="Primary WG Server Port (UDP)" type="number" min="1" max="65535" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(srvPort)}">
            <div class="u-text-xs-dim-mt3">Main UDP port for incoming client connections (default <code>${escapeHtml(String(defSrvPort))}</code>)</div>
          </div>
          <div>
            <label class="form-label" for="rg-input-fallback-port">WireGuard® Fallback Port (UDP, 0=Off)</label>
            <input id="rg-input-fallback-port" aria-label="WireGuard Fallback Port (UDP, 0=Off)" type="number" min="0" max="65535" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(fbPort)}" placeholder="${escapeHtml(String(defFbPort))}">
            <div class="u-text-xs-dim-mt3">Secondary WireGuard® UDP port (default <code>UDP :${escapeHtml(String(defFbPort))}</code>) redirected to your WG server port (distinct from OpenVPN® <code>TCP :${escapeHtml(String(ovpnTcpPort))} / UDP :${escapeHtml(String(ovpnUdpPort))}</code>)</div>
          </div>
          <div>
            <label class="form-label" for="rg-sel-mesh-failover">Mesh Auto-Failover Mode</label>
            <select id="rg-sel-mesh-failover" aria-label="Mesh Auto-Failover Mode" class="cockpit-select u-w-100" >
              <option value="auto" ${meshMode === 'auto' ? 'selected' : ''}>🤖 Auto-Start Installed Mesh on CGNAT/Lockout</option>
              <option value="tailscale" ${meshMode === 'tailscale' ? 'selected' : ''}>🐦 Prefer Tailscale® Backup</option>
              <option value="zerotier" ${meshMode === 'zerotier' ? 'selected' : ''}>🌐 Prefer ZeroTier® Backup</option>
              <option value="off" ${meshMode === 'off' ? 'selected' : ''}>⚪ Mesh Auto-Start Off</option>
            </select>
            <div class="u-text-xs-dim-mt3">Automatically starts installed mesh backup if CGNAT or lockout occurs</div>
          </div>
          <div style="padding-top: 22px;">
            <label style="display: flex; align-items: center; gap: 8px; cursor: pointer;">
              <input type="checkbox" id="rg-chk-upnp" ${upnpOn ? 'checked' : ''} style="width: 16px; height: 16px; cursor: pointer;">
              <span class="u-text-sm-bold">UPnP / NAT-PMP Auto-Pinhole (Double-NAT)</span>
            </label>
            <div class="u-text-xs-dim-mt3">Requests automatic UDP port forwarding from your upstream ISP modem</div>
          </div>
        </div>
      </div>
      ` : ''}
    </div>
  `;
}
window.renderServerRemoteGuardCard = renderServerRemoteGuardCard;

export function bindServerRemoteGuardCardEvents(_root = document) {}
window.bindServerRemoteGuardCardEvents = bindServerRemoteGuardCardEvents;

export function renderServerProfileCfgCard({ inPopup = false } = {}) {
  const s = state.server || {};
  const open = inPopup || isCardOpen('server-profile-cfg', false);
  const defDns = getDynamicServerDefaultDns();
  const defSrvPort = COCKPIT_DEFAULTS.SERVER_PORT ?? 51821;
  const defKeepalive = COCKPIT_DEFAULTS.KEEPALIVE ?? 25;
  const fastKeepalive = COCKPIT_DEFAULTS.KEEPALIVE_FAST ?? 15;
  const curRout = (s.routing || 'full') === 'lan_only' ? '🏠 LAN-Only Split' : '🌐 Full Internet';
  const srvSaveBtnHtml = open ? `
    <button id="btn-save-server-cfg" class="hud-toggle-btn btn-primary" onclick="window.saveServerConfig()" style="padding: 7px 16px; white-space: nowrap;">
      💾 Save Server Settings
    </button>
  ` : '';
  return `
    <div ${inPopup ? '' : 'id="server-profile-cfg" '}data-card-id="server-profile-cfg" class="card" style="margin-bottom: ${inPopup ? '0' : '20px'}; background: var(--bg-surface-recessed); border-color: rgba(0, 180, 216, 0.25);">
      ${inPopup ? renderInboundNatNotice(s, { focusMeshInPlace: false }) : ''}
      ${inPopup ? `
      <div class="card-header" style="flex-wrap: wrap; gap: 12px; align-items: center;">
        <span class="badge-neutral" style="font-size: 10.5px;">${curRout} • UDP :${escapeHtml(String(s.port || defSrvPort))}</span>
        <div class="u-flex-center-wrap" style="margin-left: auto;">${srvSaveBtnHtml}</div>
      </div>
      ` : renderCardHeader({
        id: 'server-profile-cfg',
        icon: '⚙️',
        title: 'Remote Client Profile &amp; Routing Policy',
        subtitle: 'Configure whether remote phones/laptops tunnel all internet traffic or only access Home / Office LAN devices (NAS, servers, cameras, PCs). Saving automatically updates existing client <code>.conf</code> &amp; QR profiles.',
        helpTopic: 'server-profile-cfg',
        helpTitle: 'Learn about Remote Client Profile & Routing Policy',
        relatedKey: 'server-profile-cfg',
        badgesHtml: `<span class="badge-neutral" style="font-size: 10.5px;">${curRout} • UDP :${escapeHtml(String(s.port || defSrvPort))}</span>`,
        open,
        inPopup: false,
        headerStyle: 'flex-wrap: wrap; gap: 12px; align-items: flex-start;',
        pinCollapseTopRight: true,
        extraRightHtml: srvSaveBtnHtml
      })}
      ${open ? `
      <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 14px; align-items: start;">
        <div>
          <div style="display: flex; align-items: center; min-height: 24px; margin-bottom: 6px;">
            <label class="form-label" for="srv-select-routing" style="margin-bottom: 0;">Client Routing Policy (AllowedIPs)</label>
          </div>
          <select id="srv-select-routing" aria-label="Client Routing Policy (AllowedIPs)" class="cockpit-select u-w-100" >
            <option value="full" ${(s.routing || 'full') !== 'lan_only' ? 'selected' : ''}>🌐 Full Internet + Home / Office LAN (0.0.0.0/0)</option>
            <option value="lan_only" ${s.routing === 'lan_only' ? 'selected' : ''}>🏠🏢 Home / Office LAN Split-Tunnel Only (NAS/Servers)</option>
          </select>
          <div class="u-text-xs-dim-note">Full-tunnel encrypts all remote traffic; Split-tunnel accesses home LAN only</div>
        </div>
        <div>
          <div style="display: flex; align-items: center; min-height: 24px; margin-bottom: 6px;">
            <label class="form-label" for="srv-input-dns" style="margin-bottom: 0;">Client DNS Resolvers</label>
          </div>
          <input id="srv-input-dns" aria-label="Client DNS Resolvers" type="text" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(s.client_dns || defDns)}" placeholder="${escapeHtml(defDns)}">
          <div class="u-text-xs-dim-note">DNS servers pushed into generated client <code>.conf</code> &amp; QR profiles</div>
        </div>
        <div>
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 6px; min-height: 24px; margin-bottom: 6px;">
            <label class="form-label" for="srv-input-endpoint" style="margin-bottom: 0;">Custom DDNS / Public Hostname</label>
            ${s.wan_ipv6 ? `<button type="button" class="hud-toggle-btn" onclick="const el = (window.getActiveEl ? window.getActiveEl('srv-input-endpoint') : document.getElementById('srv-input-endpoint')); if (el) { el.value = '${escapeJsAttr(s.wan_ipv6)}'; el.dispatchEvent(new Event('input', { bubbles: true })); }" style="font-size: 10px; padding: 1px 7px; color: var(--status-emerald); white-space: nowrap;" title="Use Global IPv6 address (bypasses IPv4 CGNAT)">🌐 Use IPv6</button>` : ''}
          </div>
          <input id="srv-input-endpoint" aria-label="Custom DDNS / Public Hostname" type="text" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(s.custom_endpoint || (s.ddns?.enabled && s.ddns?.domain ? s.ddns.domain : ''))}" placeholder="Auto WAN (${escapeHtml(s.external_ip || s.endpoint || '')})">
          <div class="u-text-xs-dim-note">Leave blank to use detected Public IPv4 (<code>${escapeHtml(s.external_ip || s.endpoint || 'auto')}</code>)${s.wan_ipv6 ? ` or Global IPv6 (<code>[${escapeHtml(s.wan_ipv6)}]</code>)` : ''}, or enter a DDNS domain</div>
        </div>
        <div>
          <div style="display: flex; align-items: center; min-height: 24px; margin-bottom: 6px;">
            <label class="form-label" for="srv-input-port" style="margin-bottom: 0;">UDP Listen Port</label>
          </div>
          <input id="srv-input-port" aria-label="Server UDP Port" type="number" min="1" max="65535" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(s.port || defSrvPort)}">
          <div class="u-text-xs-dim-note">Inbound WireGuard® UDP port (default <code>${escapeHtml(String(defSrvPort))}</code>)</div>
        </div>
        <div>
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 6px; min-height: 24px; margin-bottom: 6px;">
            <label class="form-label" for="srv-input-keepalive" style="margin-bottom: 0;">Keepalive (s)</label>
            <button type="button" class="hud-toggle-btn" onclick="const el = (window.getActiveEl ? window.getActiveEl('srv-input-keepalive') : document.getElementById('srv-input-keepalive')); if (el) { el.value = '${fastKeepalive}'; el.dispatchEvent(new Event('input', { bubbles: true })); }" style="font-size: 10px; padding: 1px 7px; color: var(--accent-cyan); white-space: nowrap;" title="Fast keepalive for 5G, Starlink, or CGNAT networks">${fastKeepalive}s (5G / CGNAT)</button>
          </div>
          <input id="srv-input-keepalive" aria-label="Server Keepalive Seconds" type="number" min="0" max="120" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(s.keepalive ?? defKeepalive)}">
          <div class="u-text-xs-dim-note">NAT heartbeat interval (seconds)</div>
        </div>
      </div>

      <div style="margin-top: 14px; padding-top: 12px; border-top: 1px solid var(--border-subtle);">
        <div class="u-flex-between-mb10">
          <div class="u-flex-center-wrap">
            <label style="display: flex; align-items: center; gap: 7px; cursor: pointer;">
              <input type="checkbox" id="srv-chk-ddns-enabled" ${s.ddns?.enabled ? 'checked' : ''} style="width: 15px; height: 15px; cursor: pointer;">
              <span style="font-size: 11.5px; text-transform: uppercase; color: var(--accent-cyan); font-weight: 800; letter-spacing: 0.4px;">🌐 Built-In Multi-Provider Dynamic DNS (DDNS) Auto-Updater (Dual-Stack IPv4 A + IPv6 AAAA)</span>
            </label>
            <span class="${s.ddns?.enabled ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">${s.ddns?.enabled ? `🟢 AUTO-SYNC (${escapeHtml((s.ddns?.provider || 'duckdns').toUpperCase())})` : '⚪ OPTIONAL'}</span>
          </div>
          <div style="font-size: 11px; color: var(--text-dim); font-family: var(--font-mono);">
            Physical WAN IPv4: <strong class="u-text-main">${escapeHtml(s.external_ip || s.endpoint || 'Probing...')}</strong>${s.wan_ip && s.wan_ip !== (s.external_ip || s.endpoint) ? ` (WAN NIC: ${escapeHtml(s.wan_ip)})` : ''}${s.wan_ipv6 ? ` • IPv6: <strong style="color: var(--status-emerald);">[${escapeHtml(s.wan_ipv6)}]</strong>` : ''}
          </div>
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(200px, 1fr)); gap: 12px; align-items: start;">
          <div>
            <label class="form-label" for="srv-select-ddns-provider">DDNS Service Provider</label>
            <select id="srv-select-ddns-provider" aria-label="DDNS Service Provider" class="cockpit-select u-w-100" >
              <option value="duckdns" ${(s.ddns?.provider || 'duckdns') === 'duckdns' ? 'selected' : ''}>🦆 DuckDNS (duckdns.org — Free IPv4 + IPv6)</option>
              <option value="noip" ${s.ddns?.provider === 'noip' ? 'selected' : ''}>🌐 No-IP (ddns.net / no-ip.org)</option>
              <option value="dynu" ${s.ddns?.provider === 'dynu' ? 'selected' : ''}>⚡ Dynu DNS (dynu.com — IPv4 + IPv6)</option>
              <option value="cloudflare" ${s.ddns?.provider === 'cloudflare' ? 'selected' : ''}>☁️ Cloudflare® DNS API (Custom Domain A + AAAA)</option>
              <option value="freedns" ${s.ddns?.provider === 'freedns' ? 'selected' : ''}>🆓 Afraid.org FreeDNS (Token / Direct URL)</option>
              <option value="custom_url" ${s.ddns?.provider === 'custom_url' ? 'selected' : ''}>🔗 Custom Webhook URL ({IP}, {IPV6}, {DOMAIN})</option>
              <option value="openwrt_ddns" ${s.ddns?.provider === 'openwrt_ddns' ? 'selected' : ''}>📦 OpenWrt® ddns-scripts (/etc/init.d/ddns)</option>
            </select>
            <div class="u-text-xs-dim-mt3">Updates strictly over physical WAN (never leaks VPN exit IP)</div>
          </div>
          <div>
            <label class="form-label" for="srv-input-ddns-domain">DDNS Domain / Hostname</label>
            <input id="srv-input-ddns-domain" aria-label="DDNS Domain / Hostname" type="text" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${escapeHtml(s.ddns?.domain || '')}" placeholder="myrouter.duckdns.org">
            <div class="u-text-xs-dim-mt3">Your DDNS hostname (or update URL for Custom Webhook)</div>
          </div>
          <div>
            <label class="form-label" for="srv-input-ddns-token">DDNS Token / Credentials (Vaulted)</label>
            <input id="srv-input-ddns-token" aria-label="DDNS Token / Credentials" type="password" class="cockpit-input" style="width: 100%; font-family: var(--font-mono);" value="${s.ddns?.token_set ? '••••••••' : ''}" placeholder="${s.ddns?.token_set ? '•••••••• (Saved in Hardware Vault)' : 'Token, user:pass, or ZONE_ID:API_TOKEN'}">
            <div class="u-text-xs-dim-mt3">Encrypted in Hardware Vault (DuckDNS token, No-IP/Dynu <code>user:pass</code>, or Cloudflare <code>ZONE_ID:TOKEN</code>)</div>
          </div>
        </div>
      </div>
      ` : ''}
    </div>
  `;
}
window.renderServerProfileCfgCard = renderServerProfileCfgCard;

export function bindServerProfileCfgCardEvents(_root = document) {}
window.bindServerProfileCfgCardEvents = bindServerProfileCfgCardEvents;

export function hasValidNotificationTarget(cfg = {}) {
  const svc = String(cfg?.service || 'ntfy').toLowerCase();
  if (svc === 'ntfy') return Boolean(String(cfg?.ntfy_topic || '').trim());
  if (svc === 'discord') return Boolean(cfg?.discord_webhook_set || String(cfg?.discord_webhook || '').trim());
  if (svc === 'telegram') return Boolean((cfg?.telegram_bot_token_set || String(cfg?.telegram_bot_token || '').trim()) && String(cfg?.telegram_chat_id || '').trim());
  if (svc === 'generic') return Boolean(String(cfg?.generic_url || '').trim());
  if (svc === 'smtp') return Boolean(String(cfg?.smtp_host || '').trim() && String(cfg?.smtp_to || '').trim() && (cfg?.smtp_pass_set || String(cfg?.smtp_pass || '').trim()));
  return false;
}
window.hasValidNotificationTarget = hasValidNotificationTarget;

export function renderNotifEngineCoreSection({ compact = false } = {}) {
  const n = state.notifications || {};
  const cfg = n.config || {};
  const isTesting = Boolean(n.testing);
  const isSaved = Boolean(n.savedSuccess);
  const testRes = n.testResult;
  const hbVal = String(cfg.notify_heartbeat || state.settings?.notify_heartbeat || '0');
  const vaultPath = COCKPIT_DEFAULTS.PATHS?.VAULT || '/etc/wgopilot/vault';
  const defSmtpPort = COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ?? 587;
  const defThrottle = COCKPIT_DEFAULTS.NOTIF_THROTTLE_MIN ?? 30;
  const defWanDown = COCKPIT_DEFAULTS.NOTIF_WAN_DOWN_MIN ?? 10;
  const defKeyAge = COCKPIT_DEFAULTS.NOTIF_KEY_AGE_DAYS ?? 60;

  return `
    ${isSaved ? `
      <div style="margin-bottom: ${compact ? '14px' : '18px'}; padding: 10px 14px; border-radius: var(--radius-sm); background: rgba(16, 185, 129, 0.15); border: 1.5px solid var(--status-emerald); color: var(--status-emerald); font-weight: 700; font-size: ${compact ? '12.5px' : '13px'}; display: flex; align-items: center; gap: 8px;">
        <span>✓</span> Notification preferences and delivery credentials saved successfully!
      </div>
    ` : ''}

    ${testRes ? `
      <div id="notif-test-result-banner" style="margin-bottom: ${compact ? '14px' : '18px'}; padding: 10px 14px; border-radius: var(--radius-sm); background: ${testRes.status === 'ok' ? 'rgba(16, 185, 129, 0.15)' : 'rgba(239, 68, 68, 0.15)'}; border: 1.5px solid ${testRes.status === 'ok' ? 'var(--status-emerald)' : 'var(--status-coral)'}; color: ${testRes.status === 'ok' ? 'var(--status-emerald)' : 'var(--status-coral)'}; font-weight: 700; font-size: ${compact ? '12.5px' : '13px'}; display: flex; align-items: center; justify-content: space-between; flex-wrap: wrap; gap: 10px;">
        <div style="display: flex; align-items: center; gap: 8px;">
          <span>${testRes.status === 'ok' ? '🎉' : '⚠️'}</span>
          <span>${escapeHtml(testRes.message)}</span>
        </div>
        <div style="display: flex; align-items: center; gap: 8px; flex-wrap: wrap; justify-content: flex-end;">
          ${(testRes.status !== 'ok' && /msmtp|smtp/i.test(testRes.message || '')) ? `
            <button type="button" class="hud-toggle-btn btn-danger-solid" onclick="window.installSmtpEngineUI()" style="padding: 4px 10px; font-size: 11px;">📦 Install SMTP Engine (msmtp)</button>
          ` : ''}
          ${(testRes.status !== 'ok' && /vault|token|credential|password/i.test(testRes.message || '')) ? `
            <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openSmtpVaultSetupModal ? window.openSmtpVaultSetupModal() : window.openCardPopup('settings-vault')" style="padding: 4px 10px; font-size: 11px;">🔑 Open Vault Credentials</button>
          ` : ''}
          <button id="btn-dismiss-test-banner" type="button" style="background: none; border: none; color: inherit; cursor: pointer; font-size: 14px;">✕</button>
        </div>
      </div>
    ` : ''}

    ${compact ? (() => {
      const hasValidTarget = hasValidNotificationTarget(cfg);
      const btnColor = cfg.enabled ? (hasValidTarget ? 'var(--status-emerald)' : 'var(--status-amber)') : 'var(--text-dim)';
      const btnLabel = cfg.enabled
        ? (hasValidTarget ? '🟢 NOTIFICATIONS ACTIVE' : (cfg.service === 'ntfy' || !cfg.service ? '⚠️ ENABLED — TOPIC REQUIRED' : '⚠️ ENABLED — TARGET REQUIRED'))
        : '⚪ NOTIFICATIONS DISABLED';
      return `
      <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 14px; flex-wrap: wrap; gap: 10px;">
        <span style="font-size: 12.5px; color: var(--text-muted); font-weight: 600;">Master Alert Engine Status</span>
        <button id="btn-toggle-notif-master" class="hud-toggle-btn" style="color: ${btnColor}; font-weight: 700;${cfg.enabled && !hasValidTarget ? ' border-color: rgba(245, 158, 11, 0.5); background: rgba(245, 158, 11, 0.12);' : ''}">
          ${btnLabel}
        </button>
      </div>
    `;
    })() : `
      <div style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 8px; margin-bottom: 12px;">
        <div class="u-label-caps">Select Primary Delivery Channel (5 Built-In Channels)</div>
        <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openSmtpVaultSetupModal()" style="font-size: 11px; padding: 5px 12px;">🔒 Quick SMTPS Vault Setup / Manage Email</button>
      </div>
    `}

    <div class="service-card-grid" style="${compact ? 'margin-bottom: 16px;' : ''}">
      <div class="service-card ${cfg.service === 'ntfy' ? 'active' : ''}" data-service="ntfy">
        <div>
          <div class="service-card-title"><span>📢</span> ntfy.sh™</div>
          ${compact ? '' : '<div class="u-card-sub-mb8">Instant push notifications to mobile &amp; desktop without creating an account.</div>'}
        </div>
        <div class="service-card-tag">[Free • Mobile App]</div>
      </div>
      <div class="service-card ${cfg.service === 'discord' ? 'active' : ''}" data-service="discord">
        <div>
          <div class="service-card-title"><span>💬</span> Discord®</div>
          ${compact ? '' : '<div class="u-card-sub-mb8">Rich embed alerts with color-coded severity sent directly to a Discord channel.</div>'}
        </div>
        <div class="service-card-tag">[Free • Rich Embeds]</div>
      </div>
      <div class="service-card ${cfg.service === 'telegram' ? 'active' : ''}" data-service="telegram">
        <div>
          <div class="service-card-title"><span>✈️</span> Telegram®</div>
          ${compact ? '' : '<div class="u-card-sub-mb8">Encrypted messages delivered straight to your Telegram chat or channel.</div>'}
        </div>
        <div class="service-card-tag">[Free • Bot API]</div>
      </div>
      <div class="service-card ${cfg.service === 'generic' ? 'active' : ''}" data-service="generic">
        <div>
          <div class="service-card-title"><span>🌐</span> Webhook</div>
          ${compact ? '' : '<div class="u-card-sub-mb8">Standard JSON POST payloads for Home Assistant, Node-RED, or custom servers.</div>'}
        </div>
        <div class="service-card-tag">[Free • JSON POST]</div>
      </div>
      <div class="service-card ${cfg.service === 'smtp' ? 'active' : ''}" data-service="smtp">
        <div>
          <div class="service-card-title"><span>📧</span> Email (SMTPS)</div>
          ${compact ? '' : '<div class="u-card-sub-mb8">TLS-encrypted email alerts &amp; 1-click Support reports via your own SMTP server.</div>'}
        </div>
        <div class="service-card-tag">[🔒 Vault AES-256 • WAN Bypass]</div>
      </div>
    </div>

    <div class="${compact ? '' : 'card'}" style="${compact ? 'margin-bottom: 14px;' : 'background: var(--bg-surface-recessed); padding: 18px 20px; margin-bottom: 24px;'}">
      ${cfg.service === 'ntfy' ? `
        <div class="form-group">
          <label class="form-label">ntfy Topic Name</label>
          <div class="u-flex-wrap-gap8">
            <input type="text" id="notif-input-ntfy-topic" class="cockpit-input" placeholder="e.g. my-wgopilot-cockpit-742" value="${escapeHtml(cfg.ntfy_topic || '')}" style="flex: 1 1 220px;">
            <button type="button" class="hud-toggle-btn btn-sm" onclick="window.generateSecretNtfyTopic('notif-input-ntfy-topic', false)" style="white-space: nowrap; color: var(--accent-cyan); font-weight: 700;" title="Generate an unpredictable random topic name">🎲 Generate Secret Topic</button>
          </div>
          ${compact ? '' : '<div class="form-help">Choose a secret topic name, then subscribe in the free <strong>ntfy app</strong> (iOS / Android).</div>'}
        </div>
        <div class="form-group">
          <label class="form-label">ntfy Server URL (Optional)</label>
          <input type="text" id="notif-input-ntfy-server" class="cockpit-input" placeholder="${escapeHtml(COCKPIT_DEFAULTS.NTFY_SERVER)}" value="${escapeHtml(cfg.ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER)}">
        </div>
      ` : ''}
      ${cfg.service === 'discord' ? `
        <div class="form-group">
          <label class="form-label">Discord Webhook URL</label>
          <div class="secret-input-wrap">
            <input type="password" id="notif-input-discord-webhook" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.discord_webhook_set ? '•••••••• (Configured — leave blank to keep)' : 'https://discord.com/api/webhooks/...'}" value="${escapeHtml(cfg.discord_webhook || '')}">
            <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('notif-input-discord-webhook', this)" title="Show / Hide Webhook (Copy & Right-Click Disabled)">👁️</button>
          </div>
          ${compact ? '' : `<div class="form-help">${cfg.discord_webhook_set ? '<span style="color: var(--status-emerald); font-weight: 600;">✓ Webhook stored securely in vault.</span> ' : ''}In Discord: Server Settings ➔ Integrations ➔ Webhooks ➔ Copy Webhook URL.</div>`}
        </div>
      ` : ''}
      ${cfg.service === 'telegram' ? `
        <div class="form-group">
          <label class="form-label">Telegram Bot Token</label>
          <div class="secret-input-wrap">
            <input type="password" id="notif-input-tg-token" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.telegram_bot_token_set ? '•••••••• (Configured — leave blank to keep)' : 'e.g. 123456789:ABC-DEF...'}" value="${escapeHtml(cfg.telegram_bot_token || '')}">
            <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('notif-input-tg-token', this)" title="Show / Hide Token (Copy & Right-Click Disabled)">👁️</button>
          </div>
        </div>
        <div class="form-group">
          <label class="form-label">Telegram Chat ID</label>
          <input type="text" id="notif-input-tg-chat" class="cockpit-input" placeholder="e.g. 987654321 or -100123456789" value="${escapeHtml(cfg.telegram_chat_id || '')}">
          <div class="form-help">Create your bot with <strong>@BotFather</strong> for the Bot Token, then find your numeric Chat ID via <strong>@userinfobot</strong> (or use a <code>-100...</code> ID for groups/channels).</div>
        </div>
      ` : ''}
      ${cfg.service === 'generic' ? `
        <div class="form-group">
          <label class="form-label">Target Webhook URL</label>
          <input type="text" id="notif-input-generic-url" class="cockpit-input" placeholder="https://homeassistant.local:8123/api/webhook/wgopilot" value="${escapeHtml(cfg.generic_url || '')}">
          <div class="form-help">Dispatches an HTTP <code>POST</code> request with <code>Content-Type: application/json</code> payload: <code>{"title","message","severity","timestamp","router"}</code>.</div>
        </div>
      ` : ''}
      ${cfg.service === 'smtp' ? `
        <div style="padding: ${compact ? '10px 12px' : '14px 16px'}; border-radius: var(--radius-sm); background: rgba(0, 180, 216, 0.08); border: 1px solid rgba(0, 180, 216, 0.38); margin-bottom: 14px; font-size: 12px; color: var(--text-main);">
          <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap;">
            <div style="flex: 1 1 320px; line-height: 1.5;">
              <strong class="u-text-cyan">🔒 Encrypted Hardware Vault Notice:</strong> Your sender email, recipient email, and App Password are encrypted with AES-256-CBC inside <code>${escapeHtml(vaultPath)}</code> (<code>0600</code> permissions).
            </div>
            <div class="u-flex-wrap-gap8">
              <button type="button" class="hud-toggle-btn btn-danger" onclick="window.selectNotificationService('ntfy', { skipConfirm: true })" style="font-size: 11px; padding: 5px 10px;">✕ Cancel — Do Not Store Email</button>
              ${(!compact && (cfg.smtp_from || cfg.smtp_host || cfg.smtp_pass_set)) ? `
                <button type="button" class="hud-toggle-btn btn-danger" onclick="window.shredSmtpCredentialsUI(false)" ${n.shreddingSmtp ? 'disabled' : ''} style="font-size: 11px; padding: 5px 10px;">${n.shreddingSmtp ? '⏳ Clearing...' : '🗑️ Clear Saved Email & Vault'}</button>
              ` : ''}
            </div>
          </div>
        </div>
        <div style="display: flex; justify-content: space-between; align-items: center; gap: ${compact ? '8px' : '12px'}; flex-wrap: wrap; padding: ${compact ? '8px 10px' : '10px 14px'}; border-radius: var(--radius-sm); background: var(--bg-surface-subtle); border: 1px solid var(--border-subtle); margin-bottom: ${compact ? '12px' : '16px'};">
          <div class="u-flex-center-wrap">
            <span style="font-size: 11.5px; font-weight: 700; color: var(--text-dim); text-transform: uppercase;">SMTPS TLS Transport Engine:</span>
            ${cfg.smtp_engine_installed
              ? `<span class="badge-pass" style="font-size: 11px;">🟢 Ready (${escapeHtml(cfg.smtp_engine_bin || 'curl/msmtp')})</span>`
              : '<span class="badge-warn" style="font-size: 11px;">🟡 Not Installed (~96 KB msmtp package)</span>'}
          </div>
          <div class="u-flex-center-wrap">
            <span style="font-size: 11px; color: var(--text-muted);">Presets:</span>
            <button type="button" class="hud-toggle-btn btn-sm" onclick="window.applySmtpPreset('gmail')">Gmail</button>
            <button type="button" class="hud-toggle-btn btn-sm" onclick="window.applySmtpPreset('icloud')">iCloud</button>
            <button type="button" class="hud-toggle-btn btn-sm" onclick="window.applySmtpPreset('outlook')">Outlook</button>
            <button type="button" class="hud-toggle-btn btn-sm" onclick="window.applySmtpPreset('fastmail')">Fastmail</button>
            <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.installSmtpEngineUI()" ${n.installingSmtp ? 'disabled' : ''}>${n.installingSmtp ? '⏳ Installing...' : '📦 Install msmtp (~96 KB)'}</button>
          </div>
        </div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 12px;">
          <div class="form-group"><label class="form-label">SMTP Server Hostname</label><input type="text" id="notif-input-smtp-host" class="cockpit-input" placeholder="e.g. smtp.gmail.com" value="${escapeHtml(cfg.smtp_host || '')}"></div>
          <div class="form-group"><label class="form-label">SMTP Port &amp; Encryption</label>
            <div style="display: flex; gap: 8px;">
              <input type="number" id="notif-input-smtp-port" class="cockpit-input" style="width: 92px; font-family: var(--font-mono);" value="${escapeHtml(cfg.smtp_port || defSmtpPort)}" min="1" max="65535">
              <select id="notif-input-smtp-sec" class="cockpit-select" style="flex: 1;">
                <option value="starttls" ${(cfg.smtp_security || 'starttls') === 'starttls' ? 'selected' : ''}>STARTTLS (:${defSmtpPort})</option>
                <option value="tls" ${(cfg.smtp_security === 'tls' || cfg.smtp_security === 'smtps') ? 'selected' : ''}>Implicit TLS (:465)</option>
              </select>
            </div>
          </div>
          <div class="form-group"><label class="form-label">Sender Email Address (From)</label><input type="email" id="notif-input-smtp-from" class="cockpit-input" placeholder="e.g. router-alerts@domain.com" value="${escapeHtml(cfg.smtp_from || '')}"></div>
          <div class="form-group"><label class="form-label">Recipient Email(s) (To)</label><input type="text" id="notif-input-smtp-to" class="cockpit-input" placeholder="e.g. admin@domain.com" value="${escapeHtml(cfg.smtp_to || '')}"></div>
          <div class="form-group"><label class="form-label">SMTP Login Username (Optional)</label><input type="text" id="notif-input-smtp-user" class="cockpit-input" placeholder="Defaults to Sender Email if blank" value="${escapeHtml(cfg.smtp_user || '')}"></div>
          <div class="form-group"><label class="form-label">SMTP App-Specific Password (Vault)</label><div class="secret-input-wrap"><input type="password" id="notif-input-smtp-pass" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.smtp_pass_set ? '•••••••• (Encrypted in Vault — leave blank to keep)' : 'Enter 16-char App Password'}" value=""><button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('notif-input-smtp-pass', this)" title="Show / Hide Password (Copy & Right-Click Disabled)">👁️</button></div></div>
        </div>
      ` : ''}
    </div>

    ${compact ? `
      <div class="grid-2" style="gap: 12px; margin-bottom: 14px; padding-top: 12px; border-top: 1px solid var(--border-subtle);">
        <div class="form-group u-mb-0" >
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 4px;">
            <label class="form-label u-mb-0" >💓 Dead-Man's Switch Ping URL</label>
            <label style="display: flex; align-items: center; gap: 6px; font-size: 11px; cursor: pointer;">
              <input type="checkbox" id="notif-chk-deadman" ${cfg.deadman_enabled ? 'checked' : ''}>
              <span>Enable</span>
            </label>
          </div>
          <input type="text" id="notif-input-deadman-url" class="cockpit-input" placeholder="https://hc-ping.com/your-uuid" value="${escapeHtml(cfg.deadman_url || '')}">
          <div class="form-help">Pinged every 5 minutes on the Autopilot / Cron cadence over Direct WAN.</div>
        </div>
        <div class="form-group u-mb-0" >
          <label class="form-label">💓 Scheduled Health Heartbeat Digest</label>
          <select id="notif-sel-heartbeat" class="cockpit-select u-w-100">
            <option value="0" ${(hbVal === '0' || !hbVal) ? 'selected' : ''}>0 (Off)</option>
            <option value="daily" ${hbVal === 'daily' ? 'selected' : ''}>Daily Health Digest</option>
            <option value="weekly" ${hbVal === 'weekly' ? 'selected' : ''}>Weekly Health Digest</option>
          </select>
        </div>
        <div class="form-group" style="margin-bottom: 0; grid-column: 1 / -1;">
          <label style="display: flex; align-items: center; gap: 8px; cursor: pointer;">
            <input type="checkbox" id="notif-peer-connect-toggle" ${cfg.notify_peer_connect ? 'checked' : ''} style="cursor: pointer; width: 15px; height: 15px;">
            <span class="u-text-sm-bold">Inbound Server Peer Connect Alerts</span>
            <span style="font-size: 11px; color: var(--text-muted);">(Send a push/email alert when a road-warrior device connects to your Inbound Server (WireGuard® or OpenVPN®); always logged in Flight Recorder)</span>
          </label>
        </div>
      </div>
    ` : `
      <div class="card" style="background: var(--bg-surface-recessed); padding: 18px 20px; margin-bottom: 24px;">
        <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap; margin-bottom: 12px;">
          <div style="flex: 1 1 320px;">
            <div style="font-size: 13px; font-weight: 700; color: var(--accent-cyan);">💓 Dead-Man's Switch (External Watchdog Heartbeat)</div>
            <div class="u-card-sub">External monitoring services (Healthchecks.io, Uptime Kuma, Cronitor) alert you if your router loses power or internet connectivity</div>
          </div>
          <label style="display: flex; align-items: center; gap: 8px; cursor: pointer; flex-shrink: 0;">
            <input type="checkbox" id="notif-chk-deadman" ${cfg.deadman_enabled ? 'checked' : ''} style="cursor: pointer; width: 16px; height: 16px;">
            <span class="u-text-sm-bold">Enable Heartbeat</span>
          </label>
        </div>
        <div class="form-group u-mb-0" >
          <label class="form-label">Heartbeat Ping URL</label>
          <input type="text" id="notif-input-deadman-url" class="cockpit-input" placeholder="https://hc-ping.com/your-uuid-here" value="${escapeHtml(cfg.deadman_url || '')}">
          <div class="form-help">Pinged automatically on the 5-minute Autopilot / Cron cadence over Direct WAN (bypassing the VPN tunnel so router outages alert immediately).</div>
        </div>
      </div>

      <div class="card" style="background: var(--bg-surface-recessed); padding: 18px 20px; margin-bottom: 24px; border: 1px solid ${cfg.remote_guard_enabled ? 'var(--status-emerald)' : 'var(--border-subtle)'};">
        <div style="display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div style="flex: 1 1 380px;">
            <div style="font-size: 13px; font-weight: 700; color: var(--accent-cyan);">🛫 Remote Management Guard (Away Mode) Alerts</div>
            <div class="u-card-sub-mt3"><strong>Default: OFF.</strong> Receive instant push notifications if your router's public WAN IP changes, if your ISP switches to CGNAT/Double-NAT, or if Autopilot auto-heals <code>wgserver</code>.</div>
          </div>
          <div class="u-flex-center-wrap">
            <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('server-remote-guard')" style="font-size: 11.5px; padding: 6px 12px;">⚙️ Configure Away Mode &amp; Mesh</button>
            <button type="button" class="hud-toggle-btn" onclick="window.saveRemoteGuardUI({ enabled: ${!cfg.remote_guard_enabled} })" style="color: ${cfg.remote_guard_enabled ? 'var(--status-emerald)' : 'var(--text-dim)'}; border-color: ${cfg.remote_guard_enabled ? 'var(--status-emerald)' : 'var(--border-subtle)'}; font-weight: 800; padding: 7px 14px;">
              ${cfg.remote_guard_enabled ? '🟢 AWAY MODE ALERTS: ON' : '⚪ AWAY MODE ALERTS: OFF'}
            </button>
          </div>
        </div>
      </div>

      <div id="maint-notifications" class="card" style="background: var(--bg-surface-recessed); padding: 18px 20px; margin-bottom: 24px;">
        <div style="font-size: 13px; font-weight: 700; color: var(--accent-cyan); margin-bottom: 12px;">🛡️ Anti-Spam &amp; Outage Policies</div>
        <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(220px, 1fr)); gap: 16px;">
          <div class="form-group u-mb-0" >
            <label class="form-label">Anti-Spam Alert Cooldown</label>
            <select id="notif-sel-throttle" class="cockpit-select u-w-100" >
              <option value="5" ${cfg.throttle_minutes === 5 ? 'selected' : ''}>5 Minutes</option>
              <option value="15" ${cfg.throttle_minutes === 15 ? 'selected' : ''}>15 Minutes</option>
              <option value="30" ${(cfg.throttle_minutes ?? defThrottle) === 30 ? 'selected' : ''}>30 Minutes (Recommended)</option>
              <option value="60" ${cfg.throttle_minutes === 60 ? 'selected' : ''}>60 Minutes</option>
              <option value="120" ${cfg.throttle_minutes === 120 ? 'selected' : ''}>120 Minutes</option>
            </select>
          </div>
          <div class="form-group u-mb-0" >
            <label class="form-label">WAN Outage Notice Threshold</label>
            <select id="notif-sel-wandown" class="cockpit-select u-w-100" >
              <option value="2" ${cfg.wan_down_threshold_min === 2 ? 'selected' : ''}>2 Minutes</option>
              <option value="5" ${cfg.wan_down_threshold_min === 5 ? 'selected' : ''}>5 Minutes</option>
              <option value="10" ${(cfg.wan_down_threshold_min ?? defWanDown) === 10 ? 'selected' : ''}>10 Minutes (Standard)</option>
              <option value="15" ${cfg.wan_down_threshold_min === 15 ? 'selected' : ''}>15 Minutes</option>
              <option value="30" ${cfg.wan_down_threshold_min === 30 ? 'selected' : ''}>30 Minutes</option>
            </select>
          </div>
          <div class="form-group u-mb-0" >
            <label class="form-label">Private Key Rotation Policy</label>
            <select id="notif-sel-keyage" class="cockpit-select u-w-100" >
              <option value="0" ${cfg.key_age_days === 0 ? 'selected' : ''}>Disabled</option>
              <option value="30" ${cfg.key_age_days === 30 ? 'selected' : ''}>30 Days</option>
              <option value="60" ${(cfg.key_age_days ?? defKeyAge) === 60 ? 'selected' : ''}>60 Days (Recommended)</option>
              <option value="90" ${cfg.key_age_days === 90 ? 'selected' : ''}>90 Days</option>
              <option value="180" ${cfg.key_age_days === 180 ? 'selected' : ''}>180 Days</option>
            </select>
          </div>
          <div class="form-group u-mb-0" >
            <label class="form-label">💓 Scheduled Health Heartbeat Digest</label>
            <select id="notif-sel-heartbeat" class="cockpit-select u-w-100">
              <option value="0" ${(hbVal === '0' || !hbVal) ? 'selected' : ''}>0 (Off)</option>
              <option value="daily" ${hbVal === 'daily' ? 'selected' : ''}>Daily Health Digest</option>
              <option value="weekly" ${hbVal === 'weekly' ? 'selected' : ''}>Weekly Health Digest</option>
            </select>
          </div>
        </div>
        <div style="margin-top: 14px; padding-top: 12px; border-top: 1px solid var(--border-subtle); display: flex; justify-content: space-between; align-items: center; gap: 12px; flex-wrap: wrap;">
          <div style="flex: 1 1 320px;">
            <div style="font-size: 12.5px; font-weight: 700; color: var(--text-main);">📱 Inbound Server Peer Connect Alerts</div>
            <div class="u-text-sm-muted">Send a push/email alert when a road-warrior device connects to your Inbound Server (WireGuard® or OpenVPN®); always logged in Flight Recorder</div>
          </div>
          <label style="display: flex; align-items: center; gap: 8px; cursor: pointer; flex-shrink: 0;">
            <input type="checkbox" id="notif-peer-connect-toggle" ${cfg.notify_peer_connect ? 'checked' : ''} style="cursor: pointer; width: 16px; height: 16px;">
            <span class="u-text-sm-bold">Alert on Peer Connect</span>
          </label>
        </div>
      </div>

      ${(() => {
        const peerEn = Boolean(cfg.peer_enabled);
        const peerSrv = cfg.peer_service || 'ntfy';
        const isTestingPeer = Boolean(n.testingPeer);
        return `
          <div id="notif-peer-broadcast" class="card" style="background: var(--bg-surface-recessed); padding: 18px 20px; margin-bottom: 24px; border: 1px solid ${peerEn ? 'rgba(0, 180, 216, 0.45)' : 'var(--border-subtle)'};">
            <div style="display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; flex-wrap: wrap; margin-bottom: 12px;">
              <div style="flex: 1 1 380px;">
                <div style="font-size: 13px; font-weight: 700; color: var(--accent-cyan); display: flex; align-items: center; gap: 8px; flex-wrap: wrap;">
                  <span>📡 Server-User Broadcast Channel (Shared Inbound VPN Peers)</span>
                  <span class="${peerEn ? 'badge-pass' : 'badge-neutral'}" style="font-size: 10px;">${peerEn ? '🟢 BROADCAST ENABLED' : '⚪ OPTIONAL'}</span>
                </div>
                <div class="u-card-sub-mt3">Separate announcement channel for other people sharing your Inbound VPN Server whenever your router's public WAN endpoint IP or inbound port changes. <strong class="u-text-main">Leave OFF if only you connect remotely (your primary channel above already receives Away Mode WAN-IP alerts).</strong></div>
              </div>
              <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
                <label style="display: flex; align-items: center; gap: 8px; cursor: pointer;">
                  <input type="checkbox" id="notif-chk-peer-enabled" ${peerEn ? 'checked' : ''} style="cursor: pointer; width: 16px; height: 16px;">
                  <span class="u-text-sm-bold">Enable Server-User Broadcast</span>
                </label>
                <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.testPeerNotificationAlert()" ${isTestingPeer ? 'disabled' : ''} style="font-size: 11.5px; padding: 6px 12px;">${isTestingPeer ? '⏳ Testing Broadcast...' : '📡 Test Peer Broadcast'}</button>
              </div>
            </div>
            <div style="display: flex; gap: 6px; flex-wrap: wrap; margin-bottom: 14px;">
              ${[['ntfy', '📢 ntfy.sh'], ['discord', '💬 Discord'], ['telegram', '✈️ Telegram'], ['generic', '🌐 Webhook'], ['smtp', '📧 Email (SMTPS)']].map(([k, lbl]) => `
                <button type="button" class="hud-toggle-btn" onclick="window.selectPeerNotificationService('${escapeJsAttr(k)}')" style="font-size: 11.5px; padding: 5px 12px; font-weight: ${peerSrv === k ? '800' : '600'}; ${peerSrv === k ? 'background: rgba(0, 180, 216, 0.2); border-color: var(--accent-cyan); color: var(--accent-cyan);' : 'color: var(--text-muted);'}">${lbl}</button>
              `).join('')}
            </div>
            <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(230px, 1fr)); gap: 12px;">
              ${peerSrv === 'ntfy' ? `
                <div class="form-group u-mb-0" >
                  <label class="form-label">Peer Broadcast ntfy Topic</label>
                  <div class="u-flex-wrap-gap8">
                    <input type="text" id="notif-input-peer-ntfy-topic" class="cockpit-input" placeholder="e.g. family-vpn-status-742" value="${escapeHtml(cfg.peer_ntfy_topic || '')}" style="flex: 1 1 180px;">
                    <button type="button" class="hud-toggle-btn btn-sm" onclick="window.generateSecretNtfyTopic('notif-input-peer-ntfy-topic', true)" style="white-space: nowrap; color: var(--accent-cyan); font-weight: 700;" title="Generate an unpredictable random ntfy topic for peers">🎲 Generate Secret Topic</button>
                  </div>
                  <div class="form-help">Peers subscribe to this topic in the free ntfy app to receive public IP or port change alerts.</div>
                </div>
                <div class="form-group u-mb-0" ><label class="form-label">Peer ntfy Server URL</label><input type="text" id="notif-input-peer-ntfy-server" class="cockpit-input" placeholder="${escapeHtml(COCKPIT_DEFAULTS.NTFY_SERVER)}" value="${escapeHtml(cfg.peer_ntfy_server || COCKPIT_DEFAULTS.NTFY_SERVER)}"></div>
              ` : ''}
              ${peerSrv === 'discord' ? `
                <div class="form-group" style="margin-bottom: 0; grid-column: 1 / -1;"><label class="form-label">Peer Broadcast Discord Webhook URL</label><div class="secret-input-wrap"><input type="password" id="notif-input-peer-discord-webhook" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.peer_discord_webhook_set ? '•••••••• (Configured — leave blank to keep)' : 'https://discord.com/api/webhooks/...'}" value="${escapeHtml(cfg.peer_discord_webhook || '')}"><button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('notif-input-peer-discord-webhook', this)" title="Show / Hide Webhook">👁️</button></div></div>
              ` : ''}
              ${peerSrv === 'telegram' ? `
                <div class="form-group u-mb-0" ><label class="form-label">Peer Telegram Bot Token</label><div class="secret-input-wrap"><input type="password" id="notif-input-peer-tg-token" data-secret-protected="1" class="cockpit-input secret-protected-input" placeholder="${cfg.peer_telegram_bot_token_set ? '•••••••• (Configured — leave blank to keep)' : '123456789:ABC-DEF...'}" value="${escapeHtml(cfg.peer_telegram_bot_token || '')}"><button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('notif-input-peer-tg-token', this)" title="Show / Hide Token (Copy & Right-Click Disabled)">👁️</button></div></div>
                <div class="form-group u-mb-0" >
                  <label class="form-label">Peer Telegram Chat / Channel ID</label>
                  <input type="text" id="notif-input-peer-tg-chat" class="cockpit-input" placeholder="e.g. -100123456789" value="${escapeHtml(cfg.peer_telegram_chat_id || '')}">
                  <div class="form-help">Create via <strong>@BotFather</strong>; retrieve Chat ID via <strong>@userinfobot</strong> or use a <code>-100...</code> group/channel ID.</div>
                </div>
              ` : ''}
              ${peerSrv === 'generic' ? `
                <div class="form-group" style="margin-bottom: 0; grid-column: 1 / -1;">
                  <label class="form-label">Peer Broadcast Webhook URL</label>
                  <input type="text" id="notif-input-peer-generic-url" class="cockpit-input" placeholder="https://status.example.com/webhook/peers" value="${escapeHtml(cfg.peer_generic_url || '')}">
                  <div class="form-help">Dispatches HTTP <code>POST</code> JSON payloads (<code>{"title","message","severity","timestamp","router"}</code>) when server endpoint/port changes.</div>
                </div>
              ` : ''}
              ${peerSrv === 'smtp' ? `
                ${!(cfg.smtp_host && cfg.smtp_from && cfg.smtp_pass_set) ? `
                  <div style="grid-column: 1 / -1; padding: 10px 12px; border-radius: var(--radius-sm); background: rgba(245, 158, 11, 0.12); border: 1px solid rgba(245, 158, 11, 0.45); display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
                    <span style="font-size: 12px; color: var(--status-amber); font-weight: 700;">⚠️ Primary SMTPS Server is not configured yet — peer emails require Primary SMTPS Vault settings.</span>
                    <button type="button" class="hud-toggle-btn btn-sm" onclick="window.openSmtpVaultSetupModal?.()" style="color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45); font-weight: 700;">🔒 Configure Primary SMTPS Vault</button>
                  </div>
                ` : ''}
                <div class="form-group" style="margin-bottom: 0; grid-column: 1 / -1;"><label class="form-label">Peer Recipient Email(s) (To — Uses Primary SMTPS Server)</label><input type="text" id="notif-input-peer-smtp-to" class="cockpit-input" placeholder="e.g. user1@domain.com, user2@domain.com" value="${escapeHtml(cfg.peer_smtp_to || '')}"></div>
              ` : ''}
            </div>
            <div style="margin-top: 12px; padding-top: 12px; border-top: 1px solid var(--border-subtle); display: flex; align-items: center; gap: 12px; flex-wrap: wrap;">
              <label style="display: flex; align-items: center; gap: 8px; cursor: pointer; white-space: nowrap;">
                <input type="checkbox" id="notif-chk-peer-deadman" ${cfg.peer_deadman_enabled ? 'checked' : ''} style="cursor: pointer; width: 15px; height: 15px;">
                <span class="u-text-sm-bold">Peer Dead-Man Heartbeat URL:</span>
              </label>
              <input type="text" id="notif-input-peer-deadman-url" class="cockpit-input" style="flex: 1 1 240px; font-size: 12px; padding: 6px 10px;" placeholder="Optional external status page ping URL (https://hc-ping.com/...)" value="${escapeHtml(cfg.peer_deadman_url || '')}">
            </div>
            <div class="form-help" style="margin-top: 4px;">Pinged every 5 minutes on the Autopilot / Cron cadence over Direct WAN when enabled.</div>
          </div>
        `;
      })()}
    `}

    <div style="display: flex; gap: 10px; flex-wrap: wrap; justify-content: flex-end; align-items: center; ${compact ? '' : 'border-top: 1px solid var(--border-subtle); padding-top: 20px;'}">
      <button id="btn-test-saved-notif" type="button" class="hud-toggle-btn" ${isTesting ? 'disabled' : ''} title="Dispatches a live test alert immediately using your existing saved router notification settings without overwriting or saving anything" style="padding: ${compact ? '8px 14px' : '10px 18px'};">
        ${isTesting && n.testingMode === 'saved' ? '⏳ Sending Test Alert...' : '📡 Send Test Alert (Saved Settings)'}
      </button>
      <button id="btn-test-notif" type="button" class="hud-toggle-btn btn-save-setting" ${isTesting ? 'disabled' : ''} title="Automatically saves your current on-screen settings and dispatches a live test alert" style="padding: ${compact ? '8px 16px' : '10px 20px'};">
        ${isTesting && n.testingMode !== 'saved' ? '⏳ Saving &amp; Testing Comms Link...' : '🚀 Save &amp; Send Live Test Alert'}
      </button>
      <button id="btn-save-notif" type="button" class="hud-toggle-btn btn-primary" style="padding: ${compact ? '8px 18px' : '10px 24px'};">
        💾 Save Notification Preferences
      </button>
    </div>
  `;
}
window.renderNotifEngineCoreSection = renderNotifEngineCoreSection;

export function bindNotifEngineCardEvents(root = document) {
  const q = (sel) => root.querySelector(sel);
  const saveHeartbeatIfChanged = async () => {
    const hbEl = q('#notif-sel-heartbeat');
    if (!hbEl) return true;
    const curSaved = String(state.notifications?.config?.notify_heartbeat || state.settings?.notify_heartbeat || '0');
    if (String(hbEl.value) === curSaved) return true;
    if (typeof window.applySetting === 'function') {
      const ok = await window.applySetting('NOTIFY_HEARTBEAT', hbEl.value);
      if (ok && state.notifications?.config) state.notifications.config.notify_heartbeat = hbEl.value;
      return ok;
    }
    return true;
  };
  q('#btn-toggle-notif-master')?.addEventListener('click', toggleNotificationMaster);
  q('#btn-save-notif')?.addEventListener('click', async () => {
    const saved = await saveNotificationConfig();
    if (saved) await saveHeartbeatIfChanged();
  });
  q('#btn-test-notif')?.addEventListener('click', () => testNotificationAlert({ skipSave: false }));
  q('#btn-test-saved-notif')?.addEventListener('click', () => testNotificationAlert({ skipSave: true }));
  q('#btn-dismiss-test-banner')?.addEventListener('click', () => {
    if (state.notifications) state.notifications.testResult = null;
    q('#notif-test-result-banner')?.remove();
  });
  q('#notif-input-smtp-sec')?.addEventListener('change', (e) => {
    const portEl = q('#notif-input-smtp-port');
    if (!portEl) return;
    const pVal = String(portEl.value || '').trim();
    const sec = e.target.value;
    const startTlsDefault = String(COCKPIT_DEFAULTS.SMTP_PORT_STARTTLS ?? 587);
    if ((sec === 'tls' || sec === 'smtps') && (!pVal || pVal === startTlsDefault)) {
      portEl.value = '465';
      portEl.dispatchEvent(new Event('input', { bubbles: true }));
    } else if (sec === 'starttls' && (!pVal || pVal === '465')) {
      portEl.value = startTlsDefault;
      portEl.dispatchEvent(new Event('input', { bubbles: true }));
    }
  });
  root.querySelectorAll('.service-card').forEach(card =>
    card.addEventListener('click', () => selectNotificationService(card.getAttribute('data-service')))
  );
}
window.bindNotifEngineCardEvents = bindNotifEngineCardEvents;

export function renderSpeedtestCoreSection({ compact = false } = {}) {
  const sp = state.speedtest || {};
  const res = sp.result;
  const isRunning = Boolean(sp.running);
  const dlTxt = res ? Number(res.download ?? 0).toFixed(1) : '--';
  const ulTxt = res ? Number(res.upload ?? 0).toFixed(1) : '--';
  const pingTxt = res
    ? `${Number(res.ping ?? 0).toFixed(1)} ms`
    : '--';
  const isConn = Boolean(state.status?.connected);
  const isResDirectWan = res
    ? (!res.endpoint || /^(direct|wan|none|native|isp)/i.test(String(res.endpoint).trim()))
    : !isConn;
  const pathLabel = isResDirectWan ? 'Direct ISP WAN' : 'Encrypted Tunnel';
  const gateEndpoint = String(res ? (res.endpoint || 'Direct WAN') : (isConn ? (state.status?.hostname || state.status?.endpoint || 'VPN') : 'Direct WAN')).split(':')[0];
  const exitIp = res ? (res.pub_ip || 'Auto') : (state.status?.external_ip || 'Auto');

  return `
    ${sp.error ? `
      <div style="margin: 0 auto ${compact ? '16px' : '24px'} auto; max-width: 640px; padding: 12px 16px; border-radius: var(--radius-md); background: rgba(239, 68, 68, 0.12); border: 1.5px solid var(--status-coral); color: var(--status-coral); text-align: left; display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap;">
        <div>
          ${compact ? '' : '<div style="font-weight: 700; font-size: 13.5px;">⚠️ Speed Benchmark Stalled</div>'}
          <div style="font-size: 12px; color: ${compact ? 'var(--status-coral); font-weight: 700;' : 'var(--text-main); margin-top: 3px;'}">${compact ? '❌ ' : ''}${escapeHtml(sp.error)}</div>
        </div>
        <button ${compact ? 'type="button"' : 'id="btn-retry-speedtest"'} class="hud-toggle-btn ${compact ? 'btn-save-setting btn-sm' : 'btn-danger'}" ${compact ? `onclick="window.runSpeedtest('${escapeJsAttr(sp.mode || 'router')}')"` : ''}>🔄 Retry${compact ? ' Benchmark' : ''}</button>
      </div>
    ` : ''}
    ${sp.fallbackNotice ? `
      <div style="margin: 0 auto ${compact ? '16px' : '22px'} auto; max-width: 720px; padding: 11px 15px; border-radius: var(--radius-md); background: rgba(0, 180, 216, 0.10); border: 1.5px solid rgba(0, 180, 216, 0.45); color: var(--text-main); text-align: left; display: flex; align-items: center; justify-content: space-between; gap: 10px;">
        <div>
          <div style="font-weight: 800; font-size: 12.5px; color: var(--accent-cyan);">ℹ️ Automatic Router Fallback Used</div>
          <div style="font-size: 11.5px; margin-top: 2px; color: var(--text-muted);">${escapeHtml(sp.fallbackNotice)}</div>
        </div>
        <button type="button" class="hud-toggle-btn btn-xs" onclick="window.dismissSpeedtestFallbackNotice ? window.dismissSpeedtestFallbackNotice() : (state.speedtest.fallbackNotice = null, window.renderContentArea())">✕${compact ? '' : ' Dismiss'}</button>
      </div>
    ` : ''}

    <div class="speed-dial ${isRunning ? 'pulsing' : ''}" style="margin-bottom: ${compact ? '20px' : '28px'};">
      ${isRunning ? `
        <div style="font-size: ${compact ? '30px' : '32px'}; animation: radarPulse 1s infinite;">⚡</div>
        <div class="speed-dial-phase-title" style="font-size: 13px; font-weight: 700; color: var(--accent-cyan); margin-top: 6px; padding: 0 10px;">${escapeHtml(sp.phaseTitle || 'Testing Throughput...')}</div>
        <div class="speed-dial-phase-sub" style="font-size: 11px; color: var(--text-dim); margin-top: 3px; padding: 0 12px;">${escapeHtml(sp.phaseSub || 'Pinging edge nodes')}</div>
      ` : `
        <div style="font-size: ${compact ? '38px' : '42px'}; font-weight: 800; font-family: var(--font-mono); color: var(--text-main); line-height: 1;">${dlTxt}</div>
        <div style="font-size: ${compact ? '12px' : '13px'}; font-weight: 700; color: var(--accent-cyan); text-transform: uppercase; margin-top: 4px;">Mbps Download</div>
        <div style="font-size: 11px; color: var(--text-muted); margin-top: ${compact ? '4px' : '6px'};">${res ? `Upload: ${ulTxt} Mbps` : 'Ready to benchmark'}</div>
      `}
    </div>
    ${res && !isRunning ? `
      <div style="font-size: 11.5px; color: var(--text-muted); margin: -${compact ? '12px' : '18px'} auto ${compact ? '14px' : '22px'} auto;">
        ${res.timeLabel ? `🕒 ${escapeHtml(res.timeLabel)} • ` : ''}${res.mode === 'device' ? '💻 Device Mode' : (res.fallbackFromDevice ? '📡 Router Mode (Fallback)' : '📡 Router Mode')} • ${escapeHtml(pathLabel)}
      </div>
    ` : ''}

    ${!compact ? (() => {
      const prev = sp.previousResult;
      if (!res || !prev || typeof prev.download !== 'number') return '';
      const dlDiff = res.download - prev.download;
      const dlPct = prev.download > 0 ? ((dlDiff / prev.download) * 100) : 0;
      const ulDiff = (res.upload || 0) - (prev.upload || 0);
      const pingDiff = (res.ping || 0) - (prev.ping || 0);
      const prevGate = String(prev.endpoint || 'Previous Run').split(':')[0];
      const isFaster = dlDiff >= 0;
      return `
        <div style="max-width: 820px; margin: 0 auto 20px auto; padding: 12px 16px; border-radius: var(--radius-md); background: ${isFaster ? 'rgba(16, 185, 129, 0.12)' : 'rgba(245, 158, 11, 0.12)'}; border: 1.5px solid ${isFaster ? 'rgba(16, 185, 129, 0.45)' : 'rgba(245, 158, 11, 0.45)'}; display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: 10px; text-align: left;">
          <div style="display: flex; align-items: center; gap: 10px; flex-wrap: wrap;">
            <span class="${isFaster ? 'badge-pass' : 'badge-warn'}" style="font-size: 11px; font-weight: 800; padding: 4px 9px;">📊 ${isFaster ? '⚡ FASTER' : '📉 SLOWER'} vs. Previous Run (${escapeHtml(prevGate)})</span>
            <span style="font-size: 12.5px; font-family: var(--font-mono); color: var(--text-main);">
              Download: <strong style="color: ${dlDiff >= 0 ? 'var(--status-emerald)' : 'var(--status-amber)'};">${dlDiff >= 0 ? '+' : ''}${dlDiff.toFixed(1)} Mbps (${dlPct >= 0 ? '+' : ''}${dlPct.toFixed(0)}%)</strong>
              • Upload: <strong style="color: ${ulDiff >= 0 ? 'var(--status-emerald)' : 'var(--status-amber)'};">${ulDiff >= 0 ? '+' : ''}${ulDiff.toFixed(1)} Mbps</strong>
              • Ping: <strong style="color: ${pingDiff <= 0 ? 'var(--status-emerald)' : 'var(--status-amber)'};">${pingDiff > 0 ? '+' : ''}${pingDiff.toFixed(1)} ms</strong>
            </span>
          </div>
          <div style="font-size: 11.5px; color: var(--text-muted); font-family: var(--font-mono);">Prev (${escapeHtml(prevGate)}): ${prev.download.toFixed(1)} Mbps ↓ / ${prev.upload.toFixed(1)} Mbps ↑ / ${prev.ping.toFixed(1)} ms</div>
        </div>
      `;
    })() : ''}

    <div style="display: grid; grid-template-columns: repeat(auto-fit, minmax(${compact ? '150px' : '185px'}, 1fr)); gap: ${compact ? '10px' : '14px'}; ${compact ? 'margin-bottom: 18px;' : 'max-width: 820px; margin: 0 auto 28px auto;'}">
      <div class="card" style="padding: ${compact ? '12px' : '14px'}; background: var(--bg-surface-recessed);">
        <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700;">Ping Latency</div>
        <div style="font-size: ${compact ? '18px' : '20px'}; font-weight: 700; color: var(--accent-cyan); margin-top: 4px; font-family: var(--font-mono);">${pingTxt}</div>
        <div class="u-text-xs-muted">${res ? `±${Number(res.jitter || 0).toFixed(1)}ms jitter` : 'Round-Trip Delay (ICMP Ping)'}</div>
      </div>
      <div class="card" style="padding: ${compact ? '12px' : '14px'}; background: var(--bg-surface-recessed);">
        <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700;">Download Speed</div>
        <div style="font-size: ${compact ? '18px' : '20px'}; font-weight: 700; color: var(--status-emerald); margin-top: 4px; font-family: var(--font-mono);">${res ? `${dlTxt} Mbps` : '--'}</div>
        <div class="u-text-xs-muted">${pathLabel} Download</div>
      </div>
      <div class="card" style="padding: ${compact ? '12px' : '14px'}; background: var(--bg-surface-recessed);">
        <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700;">Upload Speed</div>
        <div style="font-size: ${compact ? '18px' : '20px'}; font-weight: 700; color: var(--status-amber); margin-top: 4px; font-family: var(--font-mono);">${res ? `${ulTxt} Mbps` : '--'}</div>
        <div class="u-text-xs-muted">${pathLabel} Upload</div>
      </div>
      <div class="card" ${compact ? '' : 'onclick="window.navigateGateOrConfigs()" '}style="padding: ${compact ? '12px' : '14px'}; background: var(--bg-surface-recessed);${compact ? '' : ' cursor: pointer;'}" title="${res ? 'Tested VPN Server Endpoint &amp; Public Exit IP' : 'Active VPN Server Endpoint &amp; Public Exit IP that will be benchmarked'}">
        <div style="font-size: 11px; color: var(--text-dim); text-transform: uppercase; font-weight: 700;">${res ? 'Tested Exit Gateway' : 'Target Exit Gateway'}</div>
        <div style="font-size: 12.5px; font-weight: 700; color: var(--text-main); margin-top: 5px; font-family: var(--font-mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">Gate: ${escapeHtml(gateEndpoint)}</div>
        <div style="font-size: 12.5px; font-weight: 700; color: var(--text-main); margin-top: 3px; font-family: var(--font-mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis;">Exit IP: ${escapeHtml(exitIp)}</div>
      </div>
    </div>

    <div style="display: flex; gap: ${compact ? '10px' : '12px'}; justify-content: center; flex-wrap: wrap; margin-bottom: ${compact ? '10px' : '6px'};">
      <button ${compact ? '' : 'id="btn-run-speedtest" '}type="button" class="hud-toggle-btn" onclick="window.runSpeedtest('router')" ${isRunning ? 'disabled' : ''} style="padding: ${compact ? '9px 18px; font-size: 12px;' : '11px 22px; font-size: 13px;'} font-weight: 800; ${(sp.mode || 'router') !== 'device' ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);'}">
        ${isRunning && (sp.mode || 'router') !== 'device' ? '⏳ Running Router Benchmark...' : '📡 Run on Router (4-Stream Tunnel)'}
      </button>
      <button ${compact ? '' : 'id="btn-run-speedtest-device" '}type="button" class="hud-toggle-btn" onclick="window.runSpeedtest('device')" ${isRunning ? 'disabled' : ''} title="Browser → Router → VPN throughput test (~49 MB data used per run)" style="padding: ${compact ? '9px 18px; font-size: 12px;' : '11px 22px; font-size: 13px;'} font-weight: 800; ${sp.mode === 'device' ? 'background: var(--accent-cyan); color: var(--accent-contrast-text, #040914); border-color: var(--accent-cyan);' : 'color: var(--accent-cyan); border-color: rgba(0, 180, 216, 0.45);'}">
        ${isRunning && sp.mode === 'device' ? '⏳ Running Device Benchmark...' : '💻 Run from This Device (~49 MB)'}
      </button>
    </div>
    <div style="text-align: center; font-size: 11px; color: var(--text-dim); max-width: 760px; margin: 0 auto ${compact ? '10px' : '6px'} auto; line-height: 1.45;">
      💡 <strong>Tip:</strong> <em>Run on Router</em> shares router CPU between HTTPS downloads and VPN encryption (often 30–60% lower on older CPUs). <em>Run from This Device</em> measures true LAN → VPN forwarding speed (uses ~49 MB of data per run — avoid on metered plans; for maximum accuracy, use a wired PC or native speedtest app rather than lightweight TV/mobile browsers).
    </div>

    ${compact ? `
      <div style="display: flex; gap: 10px; justify-content: center; flex-wrap: wrap;">
        <button class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('diag-usage')" style="padding: 8px 14px;">📈 Bandwidth &amp; Ping History</button>
        <button class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('settings-workload')" style="padding: 8px 14px;">🎯 Tune Buffers &amp; CPU</button>
        <button class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('settings-mtu')" style="padding: 8px 14px;">📏 Probe Path MTU</button>
      </div>
    ` : `
      <div style="margin: 22px auto 0 auto; max-width: 820px; padding: 12px 16px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle); display: flex; align-items: center; justify-content: center; gap: 8px; flex-wrap: wrap;">
        <span style="font-size: 11.5px; color: var(--text-muted); font-weight: 700; margin-right: 4px;">⚡ Tune Speed &amp; Latency In-Place:</span>
        <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('settings-workload')" style="font-size: 11.5px; padding: 6px 12px;">🎯 Workload &amp; CPU Optimizer</button>
        <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('settings-mtu')" style="font-size: 11.5px; padding: 6px 12px;">📏 Probe Path MTU</button>
        <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('settings-dns-race')" style="font-size: 11.5px; padding: 6px 12px;">⚡ DNS Speed Race</button>
        <button type="button" class="hud-toggle-btn btn-save-setting" onclick="window.openCardPopup('diag-usage')" style="font-size: 11.5px; padding: 6px 12px;">📈 Bandwidth &amp; Ping History</button>
        <button type="button" class="hud-toggle-btn" onclick="window.openCardPopup('settings-card-network', '#set-MTU')" style="font-size: 11.5px; padding: 6px 12px;">⚙️ MTU / MSS Settings</button>
        <button type="button" class="hud-toggle-btn" onclick="window.navigateGateOrConfigs()" style="font-size: 11.5px; padding: 6px 12px;">🌐 Select Destination</button>
      </div>
    `}
  `;
}
window.renderSpeedtestCoreSection = renderSpeedtestCoreSection;

export function renderLeakAuditCoreSection({ compact = false } = {}) {
  const lt = state.leakTest || {};
  const res = lt.result;
  const isRunning = Boolean(lt.running);
  const isTunnelDown = Boolean(res && (!res.endpoint || res.endpoint === 'None'));
  const isKsSealedDown = Boolean(isTunnelDown && res?.kill_switch_strict);
  const dnsStatus = String(res?.dns_status || '').toLowerCase();
  const isDnsUnreachable = dnsStatus === 'unreachable';
  const isDnsKsSealed = dnsStatus === 'ks_sealed';
  const isDnsTimeoutShielded = dnsStatus === 'timeout_shielded';
  const dnsShieldCount = res ? ((res.dns_hijack ? 1 : 0) + (res.block_dot_doh ? 1 : 0)) : 0;
  const curShield = state.status?.dns_shield_mode || state.settings?.DNS_SHIELD_MODE || state.settings?.dns_shield_mode || 'off';

  return `
    ${lt.error ? `
      <div style="margin: ${compact ? '0 0 14px 0' : '16px 20px'}; padding: 12px 16px; border-radius: var(--radius-md); background: rgba(239, 68, 68, 0.14); border: 1.5px solid var(--status-coral); color: var(--status-coral); font-weight: 700; display: flex; justify-content: space-between; align-items: center; gap: 10px; flex-wrap: wrap;">
        <span>❌ Leak Audit Error: ${escapeHtml(lt.error)}</span>
        <button type="button" class="hud-toggle-btn btn-save-setting btn-sm" onclick="window.runLeakTest()">🔄 Retry Audit</button>
      </div>
    ` : ''}
    ${isRunning ? `
      <div style="padding: ${compact ? '28px' : '48px 20px'}; text-align: center; color: var(--accent-cyan);">
        ${compact ? '⏳ Testing Public IPv4, DNS Resolver, IPv6 routes &amp; Cabin Seal Kill Switch...' : `
          <div style="font-size: 36px; animation: radarPulse 1.2s infinite ease-in-out;">🛡️</div>
          <div style="margin-top: 12px; font-weight: 700; font-size: 16px;">Running Deep Security &amp; Leak Audit...</div>
          <div style="font-size: 12px; color: var(--text-dim); margin-top: 4px;">Testing Akamai® resolver whoami, IPv6 dual-stack, and firewall drop policies</div>
        `}
      </div>
    ` : (!res ? `
      <div style="padding: ${compact ? '20px' : '30px'}; text-align: center; color: var(--text-dim);">Click <strong>Run Audit</strong> to verify your tunnel security posture.</div>
    ` : `
      <div style="margin: ${compact ? '0 0 14px 0' : '16px 20px'}; padding: ${compact ? '12px 16px' : '16px 20px'}; border-radius: var(--radius-md); background: ${res.dns_leak || res.ipv6_leak ? 'rgba(239, 68, 68, 0.15)' : (isKsSealedDown ? 'rgba(0, 180, 216, 0.14)' : ((isTunnelDown || isDnsUnreachable) ? 'rgba(245, 158, 11, 0.14)' : 'rgba(16, 185, 129, 0.12)'))}; border: 1.5px solid ${res.dns_leak || res.ipv6_leak ? 'var(--status-coral)' : (isKsSealedDown ? 'var(--accent-cyan)' : ((isTunnelDown || isDnsUnreachable) ? 'var(--status-amber)' : 'var(--status-emerald)'))}; display: flex; align-items: center; justify-content: space-between; gap: 10px;">
        <div>
          <div style="font-size: ${compact ? '13.5px' : '15px'}; font-weight: 800; color: ${res.dns_leak || res.ipv6_leak ? 'var(--status-coral)' : (isKsSealedDown ? 'var(--accent-cyan)' : ((isTunnelDown || isDnsUnreachable) ? 'var(--status-amber)' : 'var(--status-emerald)'))};">
            ${res.dns_leak || res.ipv6_leak ? '🚨 CRITICAL LEAK(S) DETECTED!' : (isKsSealedDown ? '🔒 TUNNEL DISCONNECTED — SEALED BY KILL SWITCH' : (isTunnelDown ? '⚠️ TUNNEL DISCONNECTED — AUDITING DIRECT WAN' : (isDnsUnreachable ? '⚠️ DNS PROBE UNREACHABLE — VERIFY RESOLVER' : '🎉 PASS: ZERO CRITICAL LEAKS DETECTED!')))}
          </div>
          ${compact ? '' : `<div class="u-card-sub">${res.dns_leak || res.ipv6_leak ? 'Your physical WAN IP or DNS may be exposed to outside observers.' : (isKsSealedDown ? 'No active VPN tunnel is connected, and Cabin Seal (Strict Kill Switch) is blocking unencrypted LAN-to-WAN traffic so your IP stays sealed.' : (isTunnelDown ? 'No active VPN tunnel is connected right now. Connect a VPN gate to seal traffic inside the encrypted tunnel.' : (isDnsUnreachable ? 'The DNS resolver probe could not be reached. Verify tunnel connectivity and DNS settings before assuming DNS is leak-free.' : 'All DNS, IPv4, and IPv6 traffic is completely sealed within the encrypted VPN tunnel.')))}</div>`}
        </div>
        ${compact ? '' : `<span style="font-size: 26px;">${res.dns_leak || res.ipv6_leak ? '🚨' : (isKsSealedDown ? '🔒' : ((isTunnelDown || isDnsUnreachable) ? '⚠️' : '🛡️'))}</span>`}
      </div>

      <div class="grid-2" style="${compact ? '' : 'padding: 0 20px 20px 20px;'}">
        <div class="card" style="padding: ${compact ? '12px' : '16px'}; background: var(--bg-surface-recessed);">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: ${compact ? '6px' : '12px'};">
            <strong class="u-text-main">1. Public IPv4 Identity</strong>
            <span class="${!isTunnelDown ? 'badge-pass' : (isKsSealedDown ? 'badge-neutral' : 'badge-warn')}">${!isTunnelDown ? '✓ ENCRYPTED' : (isKsSealedDown ? '🔒 SEALED BY KS' : '⚠️ DIRECT WAN')}</span>
          </div>
          <div class="card-row"><span class="card-row-label">${!isTunnelDown ? 'VPN Exit IP' : 'ISP / WAN IP'}</span><span class="card-row-value">${escapeHtml(res.public_ip)}</span></div>
          ${compact ? '' : `<div class="card-row"><span class="card-row-label">ISP / Organization</span><span class="card-row-value">${escapeHtml(res.isp)}</span></div>`}
          <div class="card-row"><span class="card-row-label">Location</span><span class="card-row-value">${escapeHtml(res.location)}</span></div>
          ${compact ? '' : `
            <div class="card-row"><span class="card-row-label">Active Tunnel Endpoint</span><span class="card-row-value">${escapeHtml(res.endpoint)}</span></div>
            <div class="card-row">
              <span class="card-row-label">Quick Action</span>
              <div class="u-flex-gap6-wrap">
                <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.navigateGateOrConfigs()">🌐 Select Destination</button>
                <button type="button" class="hud-toggle-btn btn-xs" onclick="window.openCardPopup('split-devices')">🔀 Split-Tunnel</button>
              </div>
            </div>
          `}
        </div>

        <div class="card" style="padding: ${compact ? '12px' : '16px'}; background: var(--bg-surface-recessed);">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: ${compact ? '6px' : '12px'};">
            <strong class="u-text-main">2. DNS Resolver Shield</strong>
            <span class="${res.dns_leak ? 'badge-fail' : (isDnsUnreachable ? 'badge-warn' : 'badge-pass')}">${res.dns_leak ? '🚨 LEAKING' : (isDnsUnreachable ? '⚠️ UNREACHABLE' : (isDnsKsSealed ? '🔒 SEALED BY KS' : (isDnsTimeoutShielded ? '🛡️ TIMED OUT (SEALED)' : '✓ SECURE')))}</span>
          </div>
          <div class="card-row"><span class="card-row-label">Active Resolver</span><span class="card-row-value">${escapeHtml(res.dns_resolver)}</span></div>
          <div class="card-row"><span class="card-row-label">DNS Provider</span><span class="card-row-value">${escapeHtml(res.dns_provider)}</span></div>
          ${compact ? '' : `
            <div class="card-row"><span class="card-row-label">Provider Encrypted DNS</span><span class="card-row-value" style="color: ${res.dns_leak ? 'var(--status-coral)' : (isDnsUnreachable ? 'var(--status-amber)' : (res.is_provider_dns ? 'var(--status-emerald)' : 'var(--text-main)'))};">${res.dns_leak ? '🚨 Unencrypted / Leaking DNS' : (isDnsUnreachable ? '⚠️ DNS Probe Unreachable' : (isDnsKsSealed ? '🔒 Blocked & Sealed by Kill Switch' : (isDnsTimeoutShielded ? '🛡️ Query Timed Out (Tunnel Sealed)' : (res.is_provider_dns ? `✓ Verified ${escapeHtml((state.status.provider || 'Provider').toUpperCase())} Private DNS` : (res.dns_hijack ? '🟢 Enforced (All LAN Port 53 Redirected)' : 'Standard Encrypted Tunnel DNS')))))}</span></div>
          `}
          ${res.dns_leak ? `
            <div class="card-row" style="border-top: 1px solid var(--border-subtle); margin-top: 6px; padding-top: 8px;">
              <span class="card-row-label" style="color: var(--status-coral); font-weight: 700;">1-Click Remediation</span>
              <div class="u-flex-gap6-wrap">
                <button id="btn-fix-dns-leak" class="hud-toggle-btn btn-sm btn-save-setting" onclick="window.openCardPopup('settings-card-network', '#set-DNS_MODE')">🛡️ Configure Tunnel DNS</button>
                <button id="btn-enforce-dns-hijack" class="hud-toggle-btn btn-sm btn-success" onclick="window.applySetting('DNS_HIJACK', '1').then(() => window.runLeakTest && window.runLeakTest())">⚡ Enforce DNS Hijack Now</button>
              </div>
            </div>
          ` : (compact ? '' : `
            <div class="card-row">
              <span class="card-row-label">Quick Action</span>
              <div class="u-flex-gap6-wrap">
                <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.openCardPopup('settings-dns-race')">⚡ DNS Speed Race</button>
                <button type="button" class="hud-toggle-btn btn-xs" onclick="window.openCardPopup('settings-card-network', '#set-DNS_MODE')">⚙️ DNS Settings</button>
              </div>
            </div>
          `)}
        </div>

        <div class="card" style="padding: ${compact ? '12px' : '16px'}; background: var(--bg-surface-recessed);">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: ${compact ? '6px' : '12px'};">
            <strong class="u-text-main">3. IPv6 Leak Protection</strong>
            <span class="${res.ipv6_leak ? 'badge-fail' : 'badge-pass'}">${res.ipv6_leak ? '🚨 LEAK' : '✓ SEALED'}</span>
          </div>
          <div class="card-row"><span class="card-row-label">IPv6 Policy</span><span class="card-row-value">${res.ipv6_mode === 'block' ? '🟢 Blocked (IPv4 Only)' : (res.ipv6_mode === 'tunnel' ? '🟢 Tunnel Encrypted IPv6' : '🟡 Native / Permissive')}</span></div>
          ${compact ? '' : `
            <div class="card-row"><span class="card-row-label">Leak Audit Result</span><span class="card-row-value" style="color: ${res.ipv6_leak ? 'var(--status-coral)' : 'var(--status-emerald)'};">${res.ipv6_leak ? 'Native IPv6 leaking outside VPN!' : 'No unencrypted IPv6 routes present'}</span></div>
          `}
          ${res.ipv6_leak
            ? `<div class="card-row"><span class="card-row-label" style="color: var(--status-coral); font-weight: 700;">1-Click Remediation</span><button id="btn-fix-ipv6-leak" class="hud-toggle-btn btn-sm btn-danger" onclick="window.applySetting('IPV6_MODE', 'block').then(() => window.runLeakTest && window.runLeakTest())">🔒 Block IPv6 Leaks Now</button></div>`
            : (compact ? '' : `<div class="card-row"><span class="card-row-label">Quick Action</span><button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.openCardPopup('settings-card-network', '#set-IPV6_MODE')">⚙️ Change IPv6 Policy (Block / Encrypted Tunnel)</button></div>`)}
        </div>

        <div class="card" style="padding: ${compact ? '12px' : '16px'}; background: var(--bg-surface-recessed);">
          <div style="display: flex; justify-content: space-between; align-items: center; gap: 8px; flex-wrap: wrap; margin-bottom: ${compact ? '6px' : '12px'};">
            <strong class="u-text-main">4. Cabin Seal (Kill Switch)</strong>
            <span class="${res.kill_switch_strict ? 'badge-pass' : 'badge-warn'}">${res.kill_switch_strict ? '✓ STRICT' : '⚠️ PERMISSIVE'}</span>
          </div>
          ${compact ? '' : `<div class="card-row"><span class="card-row-label">Firewall Drop Policy</span><span class="card-row-value" style="color: ${res.kill_switch_strict ? 'var(--status-emerald)' : 'var(--status-amber)'}; font-weight: 700;">${res.kill_switch_strict ? '🟢 STRICT (Drop on Stalled Tunnel)' : '🔴 OFF (Permissive Failover)'}</span></div>`}
          <div class="card-row"><span class="card-row-label">Action</span><button id="btn-leak-toggle-ks" class="hud-toggle-btn btn-xs btn-save-setting">Toggle Kill Switch</button></div>
        </div>

        <div class="card" style="padding: ${compact ? '12px' : '16px'}; background: var(--bg-surface-recessed); grid-column: 1 / -1;">
          <div style="display: flex; justify-content: space-between; align-items: center; margin-bottom: 6px; flex-wrap: wrap; gap: 8px;">
            <strong class="u-text-main">5. UPnP WAN Exposure &amp; Encrypted DNS Hardening Shield</strong>
            <span class="${res.upnp_active ? 'badge-warn' : (dnsShieldCount === 2 ? 'badge-pass' : (dnsShieldCount === 1 ? 'badge-warn' : 'badge-neutral'))}">
              ${res.upnp_active ? '⚠️ UPnP ACTIVE ON WAN' : (dnsShieldCount === 2 ? '✓ MAXIMUM DNS SHIELD (2/2)' : (dnsShieldCount === 1 ? '🟡 PARTIAL DNS SHIELD (1/2)' : '✓ NO UPnP • DNS SHIELD 0/2'))}
            </span>
          </div>
          <div class="card-row"><span class="card-row-label">Automatic Port Opening (UPnP / NAT-PMP)</span><span class="card-row-value" style="color: ${res.upnp_active ? 'var(--status-amber)' : 'var(--status-emerald)'}; font-weight: 700;">${res.upnp_active ? '⚠️ Active (LAN apps can open WAN ports)' : '🟢 Disabled (No unsolicited WAN pinholes)'}</span></div>
          <div class="card-row">
            <div>
              <span class="card-row-label" style="display:block;">Smart-TV &amp; IoT Hardcoded DNS Redirect (Port 53)</span>
              ${compact ? '' : '<div class="u-text-xs-dim">Redirects hardcoded device DNS queries (e.g. 8.8.8.8) into your router\'s encrypted DNS</div>'}
            </div>
            <div class="u-flex-center">
              <span class="card-row-value">${res.dns_hijack ? '🟢 Enforced' : '⚪ Off'}</span>
              <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.applySetting('DNS_HIJACK', '${res.dns_hijack ? '0' : '1'}').then(() => window.runLeakTest && window.runLeakTest())">${res.dns_hijack ? 'Disable' : 'Enforce Port 53'}</button>
            </div>
          </div>
          <div class="card-row">
            <span class="card-row-label">Encrypted Browser &amp; App DNS Bypass Shield (DoT / DoH)</span>
            <div class="u-flex-center">
              <span class="card-row-value">${res.block_dot_doh ? '🟢 Blocked' : '⚪ Off'}</span>
              <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.applySetting('BLOCK_DOT_DOH', '${res.block_dot_doh ? '0' : '1'}').then(() => window.runLeakTest && window.runLeakTest())">${res.block_dot_doh ? 'Disable' : 'Enable Shield'}</button>
            </div>
          </div>
          ${compact ? '' : (() => {
            const shieldLabels = {
              off: '⚪ Off',
              malware: '🛡️ Malware & Phishing',
              ads: '🧹 Ads, Trackers & Malware',
              ads_malware: '🧹 Ads, Trackers & Malware',
              family: '👨‍👩‍👧‍👦 Family & Kids Shield',
              custom: '🔗 Custom Blocklist URL'
            };
            const shieldKey = String(curShield || 'off').toLowerCase();
            const shieldLabel = shieldLabels[shieldKey] || shieldKey;
            const shieldBadgeCls = shieldKey === 'off' ? 'badge-neutral' : 'badge-pass';
            return `
            <div class="card-row" style="flex-wrap: wrap; gap: 8px;">
              <div>
                <span class="card-row-label" style="display:block;">🧹 RAM-Only DNS Malware, Phishing &amp; Ad/Tracker Shield (0 KB Flash)</span>
                <div class="u-text-xs-dim">Blocks malware, phishing, ads, and optional adult domains entirely in volatile router RAM</div>
              </div>
              <div class="u-flex-center-wrap" style="gap: 8px;">
                <span class="${shieldBadgeCls}" style="font-size: 11px;">${escapeHtml(shieldLabel)}</span>
                <button type="button" class="hud-toggle-btn btn-xs btn-save-setting" onclick="window.openCardPopup('settings-card-shield', '#set-DNS_SHIELD_MODE')" title="Configure Threat Shield mode and custom blocklist URL in Settings">🛡️ Configure Threat Shield</button>
              </div>
            </div>
            `;
          })()}
        </div>
      </div>
    `)}
  `;
}
window.renderLeakAuditCoreSection = renderLeakAuditCoreSection;

export function bindLeakAuditCardEvents(root = document) {
  root.querySelector('#btn-run-leaktest')?.addEventListener('click', runLeakTest);
  root.querySelector('#btn-leak-toggle-ks')?.addEventListener('click', async () => {
    if (await toggleKillSwitch()) runLeakTest();
  });
}
window.bindLeakAuditCardEvents = bindLeakAuditCardEvents;

function _backupSortTimestamp(b) {
  const m = Number(b?.mtime || b?.timestamp || 0);
  if (Number.isFinite(m) && m > 0) return m;
  const dateStr = String(b?.date || '').trim();
  if (dateStr) {
    const parsed = Date.parse(dateStr.replace(' ', 'T'));
    if (Number.isFinite(parsed) && parsed > 0) return Math.floor(parsed / 1000);
  }
  const fn = String(b?.filename || '');
  const fm = fn.match(/(\d{4})[-_]?(\d{2})[-_]?(\d{2})[_-]?(\d{2})(\d{2})(\d{2})?/);
  if (fm) {
    const iso = `${fm[1]}-${fm[2]}-${fm[3]}T${fm[4]}:${fm[5]}:${fm[6] || '00'}Z`;
    const t = Date.parse(iso);
    if (Number.isFinite(t)) return Math.floor(t / 1000);
  }
  return 0;
}

export function renderBackupCoreSection({ compact = false } = {}) {
  const backups = Array.isArray(state.backups) ? state.backups.slice() : [];
  backups.sort((a, b) => _backupSortTimestamp(b) - _backupSortTimestamp(a) || String(b?.filename || '').localeCompare(String(a?.filename || '')));
  const fullSnapshots = backups.filter(b => !String(b?.filename || '').toLowerCase().endsWith('.bak'));
  const bakSnapshots = backups.filter(b => String(b?.filename || '').toLowerCase().endsWith('.bak'));
  const backupsPath = COCKPIT_DEFAULTS.PATHS?.BACKUPS || '/etc/wgopilot/backups';
  const encChecked = Boolean(state._backupEncryptEnabled);

  const renderBackupRow = (b) => {
    const isEnc = /\.enc$/i.test(String(b.filename || ''));
    return `
      <div class="card" style="display: flex; justify-content: space-between; align-items: center; flex-wrap: wrap; gap: ${compact ? '8px' : '10px'}; padding: ${compact ? '10px 14px' : '12px 16px'}; background: var(--bg-surface-recessed);">
        <div>
          <div class="u-flex-center-wrap" style="gap: 6px;">
            <strong style="color: var(--text-main); font-family: var(--font-mono); font-size: ${compact ? '12.5px' : '13px'};">${escapeHtml(b.filename)}</strong>
            ${isEnc ? '<span class="badge-pass" style="font-size: 10px;">🔐 ENCRYPTED</span>' : ''}
          </div>
          <div style="font-size: ${compact ? '11px' : '11.5px'}; color: var(--text-dim); margin-top: 2px;">${compact ? '' : 'Created: '}${escapeHtml(b.date || 'Recent')} • ${compact ? '' : 'Size: '}${formatBytes(b.size)}</div>
        </div>
        <div style="display: flex; gap: ${compact ? '6px' : '8px'}; flex-wrap: wrap;">
          <button class="hud-toggle-btn btn-download-backup btn-save-setting" data-file="${escapeHtml(b.filename)}" style="font-size: ${compact ? '11.5px' : '12px'}; padding: ${compact ? '5px 10px' : '6px 12px'};">${compact ? '📥 Download' : '⬇️ Download to PC'}</button>
          <button class="hud-toggle-btn btn-restore-backup" data-file="${escapeHtml(b.filename)}" style="font-size: ${compact ? '11.5px' : '12px'}; padding: ${compact ? '5px 10px' : '6px 12px'};">${compact ? '🔄 Restore' : '🔄 Restore Config'}</button>
          <button class="hud-toggle-btn btn-delete-backup" data-file="${escapeHtml(b.filename)}" style="font-size: ${compact ? '11.5px' : '12px'}; padding: ${compact ? '5px 10px' : '6px 10px'};">🗑️ Delete</button>
        </div>
      </div>
    `;
  };

  return `
    <div style="display: flex; align-items: center; justify-content: space-between; gap: 10px; flex-wrap: wrap; padding: 10px 14px; margin-bottom: 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
      <label style="display: inline-flex; align-items: center; gap: 8px; cursor: pointer; font-size: 12.5px; font-weight: 700; color: var(--text-main);">
        <input type="checkbox" id="backup-encrypt-toggle" ${encChecked ? 'checked' : ''} style="width: 15px; height: 15px; cursor: pointer;">
        <span>🔐 Encrypt Snapshot (Optional AES-256 Passphrase)</span>
      </label>
      <div id="backup-encrypt-pass-wrap" class="secret-input-wrap" style="display: ${encChecked ? 'flex' : 'none'}; flex: 1 1 240px; max-width: 340px;">
        <input type="password" id="backup-encrypt-passphrase" data-secret-protected="1" autocomplete="new-password" class="cockpit-input secret-protected-input" placeholder="Enter passphrase to encrypt new snapshot..." style="width: 100%; font-family: var(--font-mono); font-size: 12px; padding: 6px 34px 6px 10px;">
        <button type="button" class="secret-toggle-btn" onclick="window.toggleSecretReveal('backup-encrypt-passphrase', this)" title="Show / Hide Passphrase (Copy &amp; Right-Click Disabled)">👁️</button>
      </div>
    </div>

    <div style="font-size: 11px; text-transform: uppercase; color: var(--text-dim); font-weight: 700; margin-bottom: 10px;" title="Router storage path: ${escapeHtml(backupsPath)}">
      Full WGOPilot Snapshots (.tar.gz / .enc) — Newest First (${fullSnapshots.length})
    </div>
    ${fullSnapshots.length === 0 ? `
      <div style="padding: ${compact ? '16px' : '22px'}; text-align: center; color: var(--text-dim);">
        ${compact
          ? 'No full WGOPilot snapshots saved yet. Click <strong>Create Snapshot</strong> above to save a backup.'
          : `<div style="margin-bottom: 12px;">No full WGOPilot snapshots saved yet. Create your first snapshot now or upload an existing archive.</div>
             <button id="btn-empty-create-backup" class="hud-toggle-btn btn-primary" onclick="document.getElementById('btn-create-backup')?.click()" style="padding: 8px 16px; margin: 0 auto;">📸 Create First Snapshot Now</button>`}
      </div>
    ` : `
      <div style="display: flex; flex-direction: column; gap: 8px;">
        ${fullSnapshots.map(renderBackupRow).join('')}
      </div>
    `}
    ${bakSnapshots.length > 0 ? `
      <details style="margin-top: 16px; padding: 10px 14px; border-radius: var(--radius-sm); background: var(--bg-surface-recessed); border: 1px solid var(--border-subtle);">
        <summary style="cursor: pointer; font-size: 12px; font-weight: 700; color: var(--text-muted); user-select: none;">
          🛡️ Auto-Rollback Network Configs (<code>.bak</code> — <code>/etc/config/network</code> only) (${bakSnapshots.length})
        </summary>
        <div style="font-size: 11.5px; color: var(--text-dim); margin: 8px 0 10px 0;">
          Automatic safety backups of <code>/etc/config/network</code> created before tunnel changes (does not include Vault keys or profiles).
        </div>
        <div style="display: flex; flex-direction: column; gap: 8px;">
          ${bakSnapshots.map(renderBackupRow).join('')}
        </div>
      </details>
    ` : ''}
  `;
}
window.renderBackupCoreSection = renderBackupCoreSection;

export function bindBackupCardEvents(root = document) {
  const encToggle = root.querySelector('#backup-encrypt-toggle');
  const encWrap = root.querySelector('#backup-encrypt-pass-wrap');
  const encPass = root.querySelector('#backup-encrypt-passphrase');
  if (encToggle) {
    encToggle.addEventListener('change', () => {
      state._backupEncryptEnabled = Boolean(encToggle.checked);
      if (encWrap) encWrap.style.display = encToggle.checked ? 'flex' : 'none';
      if (encToggle.checked && encPass) encPass.focus();
      else if (encPass) encPass.value = '';
    });
  }
  root.querySelector('#btn-create-backup')?.addEventListener('click', () => {
    const wantsEnc = Boolean(encToggle?.checked);
    if (wantsEnc) {
      const pass = String(encPass?.value || '').trim();
      if (!pass) {
        showToast('🔐 Enter a passphrase to encrypt this snapshot, or uncheck Encrypt Snapshot.', 'warning');
        encPass?.focus();
        return;
      }
      if (encPass) encPass.value = '';
      createBackup(pass);
      return;
    }
    createBackup();
  });
  const upBtn = root.querySelector('#btn-upload-backup');
  const upInp = root.querySelector('#backup-upload-input');
  if (upBtn && upInp) {
    upBtn.addEventListener('click', () => upInp.click());
    upInp.addEventListener('change', (e) => {
      if (e.target.files && e.target.files[0]) {
        uploadBackupFile(e.target.files[0]);
        e.target.value = '';
      }
    });
  }
  root.querySelectorAll('.btn-download-backup').forEach(btn =>
    btn.addEventListener('click', () => downloadBackup(btn.getAttribute('data-file')))
  );
  root.querySelectorAll('.btn-restore-backup').forEach(btn =>
    btn.addEventListener('click', () => restoreBackup(btn.getAttribute('data-file')))
  );
  root.querySelectorAll('.btn-delete-backup').forEach(btn =>
    btn.addEventListener('click', () => deleteBackup(btn.getAttribute('data-file')))
  );
}
window.bindBackupCardEvents = bindBackupCardEvents;
