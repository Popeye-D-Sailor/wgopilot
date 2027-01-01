// ==============================================================================
// WGOPilot™ Ubus JSON-RPC Client (api.js)
// Enterprise-grade ubus/RPC communication for OpenWrt® with auto-retry and sleep watchdog
// ==============================================================================

const NULL_SESSION = '00000000000000000000000000000000';
const SESSION_KEY = 'sys_gw_sid';

function _getStorage(storageName) {
  try {
    const scope = typeof window !== 'undefined' ? window : (typeof globalThis !== 'undefined' ? globalThis : null);
    if (!scope) return null;
    const store = scope[storageName];
    return (store && typeof store.getItem === 'function') ? store : null;
  } catch (_) {
    return null;
  }
}

export function safeStorageGet(storageName, key, fallback = null) {
  try {
    const store = _getStorage(storageName);
    if (!store) return fallback;
    const val = store.getItem(key);
    return val !== null ? val : fallback;
  } catch (_) {
    return fallback;
  }
}

export function safeStorageSet(storageName, key, val) {
  try {
    const store = _getStorage(storageName);
    if (!store) return false;
    store.setItem(key, String(val));
    return true;
  } catch (_) {
    return false;
  }
}

export function safeStorageRemove(storageName, key) {
  try {
    const store = _getStorage(storageName);
    if (!store) return false;
    store.removeItem(key);
    return true;
  } catch (_) {
    return false;
  }
}

try {
  if (typeof window !== 'undefined') {
    window.safeStorageGet = safeStorageGet;
    window.safeStorageSet = safeStorageSet;
    window.safeStorageRemove = safeStorageRemove;
  }
} catch (_) {}

const LEGACY_LOCAL_STORAGE_MAP = [
  ['wgopilot_theme_v1', 'sys_gw_theme'],
  ['wgopilot_theme', 'sys_gw_theme'],
  ['wgopilot_custom_colors_v1', 'sys_gw_custom_theme'],
  ['wgopilot_custom_theme', 'sys_gw_custom_theme'],
  ['wgopilot_discreet_mode', 'sys_gw_ui_mode'],
  ['wgopilot_discreet', 'sys_gw_ui_mode'],
  ['wgopilot_stealth_ack', 'sys_gw_safety_ack'],
  ['wgopilot_hud_collapsed', 'sys_gw_hud_collapsed']
];

const LEGACY_LOCAL_STORAGE_DROP = [
  'wgopilot_i18n_pack_v1',
  'wgopilot_i18n_cache_v1'
];

const LEGACY_SESSION_STORAGE_MAP = [
  ['wgopilot_sid', SESSION_KEY],
  ['wgopilot_from_luci', 'sys_gw_luci_ref'],
  ['wgopilot_pilot_unlocked', 'sys_gw_diag_tok'],
  ['wgopilot_last_status', 'sys_gw_state_cache'],
  ['wgopilot_splash_seen', 'sys_gw_init_seen'],
  ['wgopilot_discreet', 'sys_gw_ui_mode']
];

const LEGACY_SESSION_STORAGE_DROP = [
  'wgopilot_cards_v1',
  'wgopilot_cards_v2'
];

const BOOLEAN_FLAG_LEGACY_KEYS = new Set([
  'wgopilot_discreet_mode',
  'wgopilot_discreet',
  'wgopilot_stealth_ack'
]);

export function migrateLegacyStorageKeys() {
  const migrateStore = (storageName, pairs, dropKeys) => {
    const store = _getStorage(storageName);
    if (!store) return;
    for (const [oldKey, newKey] of pairs) {
      try {
        const oldVal = store.getItem(oldKey);
        if (oldVal !== null && oldVal !== '') {
          const skipFalsyFlag = BOOLEAN_FLAG_LEGACY_KEYS.has(oldKey) && /^(0|false|off)$/i.test(oldVal.trim());
          if (!skipFalsyFlag) {
            const curVal = store.getItem(newKey);
            if (curVal === null || curVal === '') {
              store.setItem(newKey, oldVal);
            }
          }
        }
        store.removeItem(oldKey);
      } catch (_) {}
    }
    for (const dropKey of dropKeys) {
      try {
        store.removeItem(dropKey);
      } catch (_) {}
    }
  };

  migrateStore('localStorage', LEGACY_LOCAL_STORAGE_MAP, LEGACY_LOCAL_STORAGE_DROP);
  migrateStore('sessionStorage', LEGACY_SESSION_STORAGE_MAP, LEGACY_SESSION_STORAGE_DROP);
}

try {
  migrateLegacyStorageKeys();
  if (typeof window !== 'undefined') {
    window.migrateLegacyStorageKeys = migrateLegacyStorageKeys;
  }
} catch (_) {}

class UbusClient {
  constructor() {
    // Session id lives in sessionStorage only: it disappears when the tab closes
    // and is never written to disk-persistent storage.
    let sid = '';

    // 1. Fresh handoff token from LuCI redirect takes highest precedence over stale storage
    // Prefer hash query (#/route?sid=...) over location.search (?sid=...), keep search fallback
    // for QA harnesses & legacy bookmarks, reject NULL_SESSION, and strip sid from URL immediately.
    try {
      let qSid = '';
      let hadHashQuery = false;
      if (window.location.hash.includes('?')) {
        const hashQuery = window.location.hash.split('?')[1];
        const hSid = new URLSearchParams(hashQuery).get('sid');
        if (hSid !== null) {
          qSid = hSid;
          hadHashQuery = true;
        }
      }
      const searchParams = new URLSearchParams(window.location.search);
      const hadSearchSid = searchParams.has('sid');
      if (!qSid && hadSearchSid) {
        qSid = searchParams.get('sid') || '';
      }
      const isValidSid = Boolean(qSid && /^[0-9a-f]{32}$/i.test(qSid) && qSid.toLowerCase() !== NULL_SESSION);
      if (isValidSid) {
        sid = qSid;
        safeStorageSet('sessionStorage', SESSION_KEY, sid);
        safeStorageSet('sessionStorage', 'sys_gw_luci_ref', '1');
        safeStorageRemove('sessionStorage', 'wgopilot_sid');
        safeStorageRemove('sessionStorage', 'wgopilot_from_luci');
      }
      if (hadHashQuery || hadSearchSid) {
        searchParams.delete('sid');
        const remSearch = searchParams.toString();
        const cleanHash = hadHashQuery ? window.location.hash.split('?')[0] : window.location.hash;
        const cleanUrl = window.location.pathname + (remSearch ? `?${remSearch}` : '') + cleanHash;
        window.history.replaceState(null, '', cleanUrl);
      }
    } catch (e) {}

    // 2. If no fresh token in URL, use active session from sessionStorage
    if (!sid) {
      sid = safeStorageGet('sessionStorage', SESSION_KEY, '') || '';
    }

    this.session = sid || NULL_SESSION;
    this.rpcUrl = '/ubus';
    this.fallbackRpcUrl = '/cgi-bin/luci/admin/ubus';
    // Endpoint that last answered successfully. Once /ubus fails and the LuCI
    // fallback works, keep using the fallback first so each call is 1 request, not 2.
    this._activeRpcUrl = this.rpcUrl;
    this._pollInFlight = false;
    this._pollRequeue = false;
    this.reqId = 1;
    this.isPollingPaused = false;
    this.pollingCallbacks = [];
    this.pollingIntervalMs = 2500;
    this.pollingTimer = null;
    this.onBusyCallback = null;
    this.onSessionExpiredCallback = null;
    // True once the router has answered "access denied" and until a sign-in succeeds.
    // While true, background polling is suspended so a locked-out page stays quiet.
    this.needsLogin = !this.isAuthenticated;

    this.setupSleepWatchdog();
  }

  get isAuthenticated() {
    return this.session !== NULL_SESSION;
  }

  _createTimeoutSignal(timeoutMs) {
    if (typeof AbortSignal !== 'undefined' && typeof AbortSignal.timeout === 'function') {
      return { signal: AbortSignal.timeout(timeoutMs), cleanup: () => {} };
    }
    if (typeof AbortController !== 'undefined') {
      const controller = new AbortController();
      const timer = setTimeout(() => {
        try { controller.abort(); } catch (_) {}
      }, timeoutMs);
      return { signal: controller.signal, cleanup: () => clearTimeout(timer) };
    }
    return { signal: undefined, cleanup: () => {} };
  }

  // Fetch with a timeout. When parseJson is true the JSON body of a 2xx reply is read
  // INSIDE the timeout window (so a stalled body is aborted too) and returned as
  // { res, data }; otherwise the raw Response is returned.
  async _fetchWithTimeout(url, opts, timeoutMs, parseJson = false) {
    const { signal, cleanup } = this._createTimeoutSignal(timeoutMs);
    try {
      const res = await fetch(url, signal ? { ...opts, signal } : opts);
      if (!parseJson) return res;
      const data = res.ok ? await res.json() : null;
      return { res, data };
    } finally {
      cleanup();
    }
  }

  _alternateRpcUrl(url) {
    if (!this.fallbackRpcUrl || this.fallbackRpcUrl === this.rpcUrl) return null;
    return url === this.rpcUrl ? this.fallbackRpcUrl : this.rpcUrl;
  }

  _rememberWorkingRpcUrl(url) {
    if (url === this.rpcUrl || url === this.fallbackRpcUrl) this._activeRpcUrl = url;
  }

  // Authenticate against the router's own rpcd/ubus user database (the same
  // root password used for LuCI and SSH). Nothing is stored except the
  // short-lived session id.
  async login(username, password, timeoutSec = 3600) {
    const payload = {
      jsonrpc: '2.0',
      id: this.reqId++,
      method: 'call',
      params: [NULL_SESSION, 'session', 'login', { username, password, timeout: timeoutSec }]
    };
    const reqOpts = {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      credentials: 'same-origin',
      body: JSON.stringify(payload)
    };
    let url = this._activeRpcUrl;
    let { res, data } = await this._fetchWithTimeout(url, reqOpts, 15000, true);
    const altUrl = this._alternateRpcUrl(url);
    if (!res.ok && altUrl) {
      url = altUrl;
      ({ res, data } = await this._fetchWithTimeout(url, reqOpts, 15000, true));
    }
    if (!res.ok) throw new Error(`Login failed (HTTP ${res.status})`);
    this._rememberWorkingRpcUrl(url);
    const sid = data?.result?.[1]?.ubus_rpc_session;
    if (!sid) {
      throw new Error('Incorrect username or password.');
    }
    this.session = sid;
    safeStorageSet('sessionStorage', SESSION_KEY, sid);
    this.needsLogin = false;
    window.touchUserActivity?.();
    return true;
  }

  async logout() {
    const sid = this.session;
    this.needsLogin = true;
    this.clearSession();
    try {
      const reqOpts = {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        credentials: 'same-origin',
        body: JSON.stringify({ jsonrpc: '2.0', id: this.reqId++, method: 'call', params: [sid, 'session', 'destroy', {}] })
      };
      const url = this._activeRpcUrl;
      const res = await this._fetchWithTimeout(url, reqOpts, 5000);
      const altUrl = this._alternateRpcUrl(url);
      if (!res.ok && altUrl) {
        await this._fetchWithTimeout(altUrl, reqOpts, 5000);
      }
    } catch (e) { /* best effort */ }
  }

  clearSession() {
    this.session = NULL_SESSION;
    safeStorageRemove('sessionStorage', SESSION_KEY);
    safeStorageRemove('sessionStorage', 'sys_gw_luci_ref');
    safeStorageRemove('sessionStorage', 'sys_gw_state_cache');
    safeStorageRemove('sessionStorage', 'sys_gw_diag_tok');
  }

  // reqSid = the session id the denied request was sent with. If the user has signed
  // in again since (session changed), a late denial of the old request must not wipe
  // the new session; it is surfaced as a retryable error instead.
  _handleAuthExpired(reqSid) {
    if (reqSid !== undefined && reqSid !== this.session) {
      const staleErr = new Error('Request was sent with a previous session.');
      staleErr.code = 'AUTH_STALE_SESSION';
      throw staleErr;
    }
    this.clearSession();
    this.needsLogin = true;
    if (this.onSessionExpiredCallback) this.onSessionExpiredCallback();
    const authErr = new Error('Authentication required. Please sign in.');
    authErr.noRetry = true;
    authErr.code = 'AUTH_REQUIRED';
    throw authErr;
  }

  // Execute authenticated RPC call to /ubus (or fallback /cgi-bin/luci/admin/ubus)
  async call(object, method, params = {}, maxRetries = 3) {
    let attempt = 0;

    const isPackageOrUpdateRpc = /^(manageOvpnPackage|manageMeshPackage|installDnsmasqFull|installAmneziaWg|installSmtpEngine|runUpdate)$/.test(method);
    const isHeavyRpc = isPackageOrUpdateRpc || /^(run|apply|install|uninstall|update|probe|discover|switch|toggle|activate|repair)[A-Z]/.test(method) || /^(checkUpdate|checkUpdates|fixAndRetryUpdate|createBackup|restoreBackup|uploadBackup|pinStandby|unpinStandby|standbyRefresh|standbySwap|generateSupportReport|testCustomResolver|createTravelCapsule|triggerDuressAction|buildCache|rebuildCache|syncAirports|syncRemoteCatalogs|syncDdnsEndpoint|rotateKeysNow|generateWarpProfile|exportConfig|setLanguage|setDnsShield|setSetting|setGateSelect|cycleGateSelect|setTunnelProtocol|setKillSwitch|setDoubleHop|setDomesticBypass|setGuestLanIsolation|setPortForward|setPortForwardTarget|setAutopilot|setCronSchedule|setFlightSchedule|setColdBootGuard|setWanMacPrivacy|setWanUplink|setDevicePolicy|setDeviceName|addDeviceBypass|removeDeviceBypass|addDomainBypass|removeDomainBypass|addInterfaceBypass|removeInterfaceBypass|addServicePreset|saveServicePreset|resetServicePresets|resyncBypassRules|clearDeviceBypasses|clearDomainBypasses|clearNetworkBypasses|testDomainBypass|saveNotifications|saveServerConfig|saveRemoteGuard|saveEditedConfig|addServerClient|removeServerClient|toggleServerClient|updateServerClient|pauseVpn|resumeVpn|captivePortalAssist|firewallRepair|restartNetwork|configureServer|inspectDeviceConnections|testNotification|testPeerNotifications|testLed|importGlinetVpn|disableGlinetVpn|sendSupportEmail|stopDebugTrace|startDebugTrace|skipSelfAnalyzerFix|cleanupReports)$/.test(method);
    const isNoRetryOnTimeout = isPackageOrUpdateRpc || /^(uninstall|install|apply|switch|toggle|activate|repair)[A-Z]/.test(method) || /^(checkUpdate|checkUpdates|fixAndRetryUpdate|pinStandby|unpinStandby|standbyRefresh|standbySwap|runRepairWizard|runLatencyBenchmark|runPeriodicCapsuleSync|runDiagnostic|generateSupportReport|testCustomResolver|runSpeedtest|createTravelCapsule|triggerDuressAction|createBackup|restoreBackup|uploadBackup|configureServer|setLanguage|setDnsShield|setSetting|setGateSelect|cycleGateSelect|setTunnelProtocol|setKillSwitch|setDoubleHop|setDomesticBypass|setGuestLanIsolation|setPortForward|setPortForwardTarget|setAutopilot|setCronSchedule|setFlightSchedule|setColdBootGuard|setWanMacPrivacy|setWanUplink|setDevicePolicy|setDeviceName|addDeviceBypass|removeDeviceBypass|addDomainBypass|removeDomainBypass|addInterfaceBypass|removeInterfaceBypass|addServicePreset|saveServicePreset|resetServicePresets|resyncBypassRules|clearDeviceBypasses|clearDomainBypasses|clearNetworkBypasses|testDomainBypass|saveNotifications|saveServerConfig|saveRemoteGuard|saveEditedConfig|addServerClient|removeServerClient|toggleServerClient|updateServerClient|pauseVpn|resumeVpn|captivePortalAssist|firewallRepair|restartNetwork|rebuildCache|syncDdnsEndpoint|updateDdns|rotateKeysNow|runBottleneckAnalysis|testNotification|testPeerNotifications|testLed|importGlinetVpn|disableGlinetVpn|sendSupportEmail|inspectDeviceConnections|runLeakTest|runSelfAnalyzer|runDnsRace|probePathMtu|startDebugTrace|stopDebugTrace|skipSelfAnalyzerFix|cleanupReports)$/.test(method);
    const timeoutMs = isPackageOrUpdateRpc ? 120000 : (isHeavyRpc ? 45000 : 15000);

    while (attempt <= maxRetries) {
      attempt++;
      let url = this._activeRpcUrl;
      const reqSid = this.session;
      try {
        const payload = {
          jsonrpc: '2.0',
          id: this.reqId++,
          method: 'call',
          params: [reqSid, object, method, params]
        };

        const reqOpts = {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          credentials: 'same-origin',
          body: JSON.stringify(payload)
        };

        let { res, data } = await this._fetchWithTimeout(url, reqOpts, timeoutMs, true);

        if (res.status === 401 || res.status === 403) {
          this._handleAuthExpired(reqSid);
        }

        // Fallback to the other endpoint if the preferred one fails
        const altUrl = this._alternateRpcUrl(url);
        if (!res.ok && altUrl) {
          url = altUrl;
          ({ res, data } = await this._fetchWithTimeout(url, reqOpts, timeoutMs, true));

          if (res.status === 401 || res.status === 403) {
            this._handleAuthExpired(reqSid);
          }
        }

        if (!res.ok) {
          throw new Error(`HTTP error ${res.status}`);
        }
        this._rememberWorkingRpcUrl(url);
        if (!data || typeof data !== 'object') {
          throw new Error('Invalid RPC response from router');
        }

        // Session missing / expired / not allowed: ask the UI to log in again.
        const deniedByRpc = data.error && (data.error.code === -32002 || data.error.message === 'Access denied');
        const deniedByUbus = Array.isArray(data.result) && data.result[0] === 6 && !data.result[1];
        if (deniedByRpc || deniedByUbus) {
          this._handleAuthExpired(reqSid);
        }

        if (data.error) {
          throw new Error(data.error.message || 'RPC Error');
        }

        if (data.result && Array.isArray(data.result)) {
          const ubusCode = data.result[0];
          if (ubusCode !== 0 && !data.result[1]) {
            // Official ubus status codes (libubox/ubus UBUS_STATUS_*)
            const codeMessages = {
              1: 'Invalid command',
              2: 'Invalid argument supplied to router',
              3: 'RPC method not found',
              4: 'Requested object or record not found',
              5: 'No data returned by router',
              6: 'Access denied',
              7: 'Router execution timed out',
              8: 'Operation not supported by router',
              9: 'Unknown router error',
              10: 'Router RPC connection failed'
            };
            const e = new Error(codeMessages[ubusCode] || `Ubus error code ${ubusCode}`);
            // Argument/method errors will never succeed on retry.
            if ([1, 2, 3, 4, 8].includes(ubusCode) || (ubusCode === 7 && isNoRetryOnTimeout)) e.noRetry = true;
            throw e;
          }
        }

        const result = data.result ? data.result[1] : null;

        // Check for router busy lock with automatic backoff
        if (result && result.status === 'busy' && attempt <= maxRetries) {
          const waitSec = result.retry_after || 2;
          if (this.onBusyCallback) {
            this.onBusyCallback(true, `Router is busy with background task. Retrying in ${waitSec}s (${attempt}/${maxRetries})...`);
          }
          await new Promise(r => setTimeout(r, waitSec * 1000));
          continue;
        }

        if (this.onBusyCallback) {
          this.onBusyCallback(false, '');
        }

        return result;
      } catch (err) {
        if (isNoRetryOnTimeout && (err?.name === 'AbortError' || err?.name === 'TimeoutError')) {
          err.noRetry = true;
        }
        if (err.noRetry || attempt > maxRetries) throw err;
        await new Promise(r => setTimeout(r, 1200));
      }
    }
  }

  // Register telemetry callback for automatic polling
  registerPolling(callback) {
    if (typeof callback === 'function') {
      this.pollingCallbacks.push(callback);
      // Immediately poll once (unless the router already demanded a sign-in). Goes
      // through the shared in-flight guard so it never overlaps a running cycle.
      if (!this.needsLogin) this._runPollCycle(true);
    }
    if (!this.pollingTimer) {
      this.startPollingLoop();
    }
  }

  // Resume polling right after a successful sign-in
  pollNow() {
    this._runPollCycle(true);
  }

  // Runs every registered callback once, sequentially. Only one cycle runs at a time;
  // a forced request (sign-in / registration) that arrives mid-cycle is queued and
  // runs right after the current cycle finishes instead of overlapping it.
  async _runPollCycle(force = false) {
    if (this._pollInFlight) {
      if (force) this._pollRequeue = true;
      return;
    }
    this._pollInFlight = true;
    try {
      for (const cb of this.pollingCallbacks) {
        try {
          await cb();
        } catch (e) {
          console.warn('Polling callback warning:', e);
        }
      }
    } finally {
      this._pollInFlight = false;
    }
    if (this._pollRequeue) {
      this._pollRequeue = false;
      if (!this.needsLogin) this._runPollCycle(false);
    }
  }

  // Start polling interval
  startPollingLoop() {
    if (this.pollingTimer) clearInterval(this.pollingTimer);
    this.pollingTimer = setInterval(() => {
      if (!this.isAuthenticated || this.isPollingPaused || this.needsLogin || this._pollInFlight) return;
      this._runPollCycle(false);
    }, this.pollingIntervalMs);
  }

  // Page Visibility API watchdog to pause polling on screen saver, lock screen, or background tab
  setupSleepWatchdog() {
    document.addEventListener('visibilitychange', () => {
      if (document.hidden) {
        this.isPollingPaused = true;
        console.log('[WGOPilot Watchdog] Viewport hidden or screen locked - Pausing telemetry polling.');
      } else {
        this.isPollingPaused = false;
        console.log('[WGOPilot Watchdog] Viewport visible - Resuming live telemetry.');
      }
    });

    window.addEventListener('focus', () => {
      if (this.isPollingPaused && !document.hidden) {
        this.isPollingPaused = false;
      }
    });
  }
  testLed(led) {
    return this.call('wgopilot', 'testLed', { led: String(led || '') }, 1);
  }

  importGlinetVpn() {
    return this.call('wgopilot', 'importGlinetVpn', {}, 1);
  }

  disableGlinetVpn() {
    return this.call('wgopilot', 'disableGlinetVpn', {}, 1);
  }
}

export const ubus = new UbusClient();

export async function testLed(led) {
  return ubus.testLed(led);
}

export async function importGlinetVpn() {
  return ubus.importGlinetVpn();
}

export async function disableGlinetVpn() {
  return ubus.disableGlinetVpn();
}

export async function callAsyncRpc(method, args = {}, opts = {}) {
  const timeoutMs = Number(opts.timeoutMs) > 0 ? Number(opts.timeoutMs) : 180000;
  const pollIntervalMs = Number(opts.pollIntervalMs) > 0 ? Number(opts.pollIntervalMs) : 2000;
  const deadline = Date.now() + timeoutMs;
  const res = await ubus.call('wgopilot', method, { ...(args || {}), async: true });
  if (!res || res.status !== 'started' || !res.job_id) {
    return res;
  }
  const jobId = res.job_id;
  while (Date.now() < deadline) {
    await new Promise(r => setTimeout(r, pollIntervalMs));
    let jobRes;
    try {
      jobRes = await ubus.call('wgopilot', 'getAsyncJobStatus', { job_id: jobId }, 1);
    } catch (pollErr) {
      if (pollErr?.code === 'AUTH_REQUIRED' || pollErr?.code === 'AUTH_STALE_SESSION') throw pollErr;
      continue;
    }
    if (typeof opts.onProgress === 'function' && jobRes) {
      try { opts.onProgress(jobRes); } catch (_) {}
    }
    if (jobRes && jobRes.status !== 'running' && jobRes.status !== 'started') {
      return jobRes;
    }
  }
  const err = new Error(`Background task "${method}" timed out after ${Math.round(timeoutMs / 1000)}s.`);
  err.name = 'TimeoutError';
  err.noRetry = true;
  throw err;
}
if (typeof window !== 'undefined') {
  window.callAsyncRpc = callAsyncRpc;
  window.testLed = testLed;
}
