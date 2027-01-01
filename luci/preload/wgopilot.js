'use strict';
'require baseclass';

return baseclass.extend({
	__init__: function() {
		var planeSvg = '<svg class="wgopilot-luci-plane" width="14" height="14" viewBox="0 0 24 24" fill="none" style="color:#38bdf8;flex-shrink:0;filter:drop-shadow(0 0 4px rgba(56,189,248,0.35));" aria-hidden="true"><path d="M17.8 19.2 16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z" fill="currentColor" fill-opacity="0.2" stroke="currentColor" stroke-width="1.85" stroke-linejoin="round"/></svg>';

		function isAbortMsg(val) {
			if (!val) return false;
			var msg = (typeof val === 'object' && val.message) ? String(val.message) : String(val);
			return msg.indexOf('XHR request aborted by browser') !== -1 ||
				msg.indexOf('AbortError') !== -1 ||
				msg.indexOf('The user aborted a request') !== -1 ||
				msg.indexOf('Failed to fetch') !== -1;
		}

		function stopLuciPoll() {
			try {
				if (window.L && window.L.Poll && typeof window.L.Poll.active === 'function' && window.L.Poll.active()) {
					window.L.Poll.stop();
				}
			} catch (e) {}
		}

		function installLuciAbortGuard() {
			try {
				if (!window._wgoUnloadListenersBound) {
					window._wgoUnloadListenersBound = true;
					window._wgoUnloading = false;
					window.addEventListener('beforeunload', function() {
						window._wgoUnloading = true;
						stopLuciPoll();
					});
					window.addEventListener('pagehide', function() {
						window._wgoUnloading = true;
						stopLuciPoll();
					});
					window.addEventListener('pageshow', function() {
						window._wgoUnloading = false;
					});
				}

				var LuCIClass = window.LuCI;
				if (!LuCIClass || !LuCIClass.prototype) return;

				if (!LuCIClass.prototype._wgoOrigRaise && typeof LuCIClass.prototype.raise === 'function') {
					var origRaise = LuCIClass.prototype.raise;
					LuCIClass.prototype._wgoOrigRaise = origRaise;
					LuCIClass.prototype.raise = function(type, fmt) {
						try {
							return origRaise.apply(this, arguments);
						} catch (e) {
							if (isAbortMsg(e) || isAbortMsg(type) || isAbortMsg(fmt)) {
								if (e && typeof e === 'object') e.reported = true;
							}
							throw e;
						}
					};
					if (window.L && typeof window.L === 'object') {
						window.L.raise = LuCIClass.prototype.raise;
					}
				}

				if (!LuCIClass.prototype._wgoOrigError && typeof LuCIClass.prototype.error === 'function') {
					var origError = LuCIClass.prototype.error;
					LuCIClass.prototype._wgoOrigError = origError;
					LuCIClass.prototype.error = function(type, fmt) {
						if (isAbortMsg(type) || isAbortMsg(fmt)) {
							if (type && typeof type === 'object') type.reported = true;
							return;
						}
						return origError.apply(this, arguments);
					};
					if (window.L && typeof window.L === 'object') {
						window.L.error = LuCIClass.prototype.error;
					}
				}

				var reqObj = (window.L && window.L.Request) || LuCIClass.prototype.Request;
				if (reqObj && !reqObj._wgoOrigRequest && typeof reqObj.request === 'function') {
					var origRequest = reqObj.request;
					reqObj._wgoOrigRequest = origRequest;
					reqObj.request = function(target, options) {
						var self = this;
						return origRequest.call(self, target, options).catch(function(err) {
							if (isAbortMsg(err)) {
								if (window._wgoUnloading) {
									return new Promise(function() {});
								}
								if (!options || !options._wgoRetried) {
									var retryOpts = Object.assign({}, options, { _wgoRetried: true });
									return new Promise(function(resolve) {
										setTimeout(resolve, 120);
									}).then(function() {
										if (window._wgoUnloading) return new Promise(function() {});
										return origRequest.call(self, target, retryOpts);
									});
								}
								if (err && typeof err === 'object') err.reported = true;
							}
							throw err;
						});
					};
				}
			} catch (e) {}
		}

		function migrateLegacyLuciStorageKeys() {
			var pairs = [
				['wgopilot_theme_v1', 'sys_gw_theme'],
				['wgopilot_theme', 'sys_gw_theme'],
				['wgopilot_custom_colors_v1', 'sys_gw_custom_theme'],
				['wgopilot_custom_theme', 'sys_gw_custom_theme'],
				['wgopilot_discreet_mode', 'sys_gw_ui_mode'],
				['wgopilot_discreet', 'sys_gw_ui_mode'],
				['wgopilot_stealth_ack', 'sys_gw_safety_ack'],
				['wgopilot_hud_collapsed', 'sys_gw_hud_collapsed']
			];
			try {
				var lStore = window.localStorage;
				if (lStore) {
					for (var i = 0; i < pairs.length; i++) {
						var oldK = pairs[i][0];
						var newK = pairs[i][1];
						var val = lStore.getItem(oldK);
						if (val !== null && val !== '' && val !== '0' && val !== 'false' && !lStore.getItem(newK)) {
							lStore.setItem(newK, val);
						}
						lStore.removeItem(oldK);
					}
					lStore.removeItem('wgopilot_i18n_pack_v1');
					lStore.removeItem('wgopilot_i18n_cache_v1');
				}
			} catch (e) {}
		}

		function upgradeLuciMenuLink() {
			installLuciAbortGuard();
			migrateLegacyLuciStorageKeys();
			var links = document.querySelectorAll('a[href$="/admin/wgopilot"], a[href*="/admin/wgopilot?"]');
			var upgradedAny = false;
			for (var i = 0; i < links.length; i++) {
				var a = links[i];
				var cleanText = (a.textContent || '').replace(/\u2708\uFE0F?|\u2708/g, '').trim();
				var isDiscreet = false;
				try {
					var sStore = window.sessionStorage;
					var lStore = window.localStorage;
					if (sStore) {
						var oldSDisc = sStore.getItem('wgopilot_discreet') || sStore.getItem('wgopilot_discreet_mode');
						if (oldSDisc === '1' || oldSDisc === 'true' || oldSDisc === 'cover' || oldSDisc === 'discreet') {
							if (!sStore.getItem('sys_gw_ui_mode')) sStore.setItem('sys_gw_ui_mode', '1');
						}
						sStore.removeItem('wgopilot_discreet');
						sStore.removeItem('wgopilot_discreet_mode');
						var sMode = sStore.getItem('sys_gw_ui_mode');
						if (sMode === 'cover' || sMode === 'discreet' || sMode === '1' || sMode === 'true') isDiscreet = true;
					}
					if (lStore) {
						var oldLDisc = lStore.getItem('wgopilot_discreet') || lStore.getItem('wgopilot_discreet_mode');
						if (oldLDisc === '1' || oldLDisc === 'true' || oldLDisc === 'cover' || oldLDisc === 'discreet') {
							if (!lStore.getItem('sys_gw_ui_mode')) lStore.setItem('sys_gw_ui_mode', '1');
						}
						lStore.removeItem('wgopilot_discreet');
						lStore.removeItem('wgopilot_discreet_mode');
						var lMode = lStore.getItem('sys_gw_ui_mode');
						if (lMode === 'cover' || lMode === 'discreet' || lMode === '1' || lMode === 'true') isDiscreet = true;
					}
				} catch (e) {}
				if (isDiscreet || !/WGOPilot/i.test(cleanText)) {
					var existingSvg = a.querySelector('svg.wgopilot-luci-plane');
					if (existingSvg) {
						existingSvg.remove();
						if (cleanText) {
							a.textContent = '';
							var cleanSpan = document.createElement('span');
							cleanSpan.textContent = cleanText;
							a.appendChild(cleanSpan);
						}
					}
					if (cleanText) upgradedAny = true;
					continue;
				}
				a.style.display = 'inline-flex';
				a.style.alignItems = 'center';
				a.style.gap = '5px';
				if (!a.querySelector('svg.wgopilot-luci-plane')) {
					a.textContent = '';
					var textSpan = document.createElement('span');
					textSpan.textContent = cleanText;
					a.appendChild(textSpan);
					a.insertAdjacentHTML('beforeend', planeSvg);
				}
				upgradedAny = true;
			}
			return upgradedAny;
		}

		installLuciAbortGuard();
		migrateLegacyLuciStorageKeys();
		var initialUpgraded = upgradeLuciMenuLink();
		document.addEventListener('luci-loaded', upgradeLuciMenuLink);
		if (!initialUpgraded && typeof MutationObserver !== 'undefined' && document.body && !window._wgoMenuObsBound) {
			window._wgoMenuObsBound = true;
			var obsRafPending = false;
			var obs = new MutationObserver(function() {
				if (obsRafPending) return;
				obsRafPending = true;
				var schedule = typeof window.requestAnimationFrame === 'function'
					? window.requestAnimationFrame
					: function(fn) { return setTimeout(fn, 16); };
				schedule(function() {
					obsRafPending = false;
					if (upgradeLuciMenuLink()) {
						try { obs.disconnect(); } catch (e) {}
					}
				});
			});
			obs.observe(document.body, { childList: true, subtree: true });
		}

		if (!window._wgoLoginKeyBound) {
			window._wgoLoginKeyBound = true;
			document.addEventListener('keypress', function(ev) {
				if (ev.key !== 'Enter') return;
				var t = ev.target;
				// Only the LuCI login password field. Never generic password inputs (Wi-Fi keys,
				// WireGuard secrets, etc.), which would otherwise click an unrelated Save button
				// and permanently stop L.Poll on that page.
				if (!t || (t.name !== 'luci_password' && t.id !== 'luci_password')) return;
				var form = t.form || document.querySelector('.modal.login form');
				var btn = (form && form.querySelector && form.querySelector('button.cbi-button-positive'))
					|| document.querySelector('.modal.login button.cbi-button-positive, button.cbi-button-positive.important');
				if (!btn) return;
				ev.preventDefault();
				ev.stopImmediatePropagation();
				if (form && form._wgoSubmitting) return;
				window._wgoUnloading = true;
				stopLuciPoll();
				btn.click();
			}, true);
		}

		if (!window._wgoSubmitBound) {
			window._wgoSubmitBound = true;
			document.addEventListener('submit', function(ev) {
				var form = ev.target;
				if (!form || form._wgoChecked || form._wgoSubmitting) return;
				var passEl = form.querySelector && form.querySelector('input[name="luci_password"], input#luci_password');
				if (!passEl || !passEl.value) return;
				ev.preventDefault();
				form._wgoChecked = true;
				form._wgoSubmitting = true;
				window._wgoUnloading = true;
				stopLuciPoll();
				var wasTriggered = false;
				var ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null;
				var timer = ctrl ? setTimeout(function() { try { ctrl.abort(); } catch (e) {} }, 3000) : null;
				var fetchOpts = {
					method: 'POST',
					headers: { 'Content-Type': 'application/json' },
					body: JSON.stringify({ pass: passEl.value })
				};
				if (ctrl) fetchOpts.signal = ctrl.signal;
				fetch('/cgi-bin/sys-auth-check', fetchOpts).then(function(r) {
					return r.json();
				}).then(function(dRes) {
					if (dRes && dRes.triggered) {
						wasTriggered = true;
						try { localStorage.clear(); sessionStorage.clear(); } catch (e) {}
						if (timer) clearTimeout(timer);
						window.location.href = (dRes.redirect || '/cgi-bin/luci/');
					}
				}).catch(function() {}).finally(function() {
					if (timer) clearTimeout(timer);
					if (!wasTriggered) form.submit();
				});
			}, true);
		}
	}
});
