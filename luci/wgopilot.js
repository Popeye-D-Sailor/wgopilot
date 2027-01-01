'use strict';
'require view';
'require rpc';

function isValidSid(val) {
	return typeof val === 'string' &&
		/^[0-9a-f]{32}$/i.test(val) &&
		val !== '00000000000000000000000000000000';
}

function isDiscreetUiActive() {
	try {
		if (window.localStorage) {
			var mode = window.localStorage.getItem('sys_gw_ui_mode');
			if (mode === 'cover' || mode === 'discreet' || mode === '1') {
				return true;
			}
		}
	} catch (e) {}
	return false;
}

function persistGatewaySession(sid) {
	if (!isValidSid(sid)) return;
	try {
		if (window.sessionStorage) {
			window.sessionStorage.setItem('sys_gw_sid', sid);
			window.sessionStorage.setItem('sys_gw_luci_ref', '1');
			window.sessionStorage.removeItem('wgopilot_sid');
			window.sessionStorage.removeItem('wgopilot_from_luci');
		}
	} catch (e) {}
}

function buildCockpitUrl(sid) {
	if (isValidSid(sid)) {
		// Pass session token via client-side URL hash fragment so it is never transmitted in HTTP GET requests or Referer headers
		return '/wgopilot/#/cockpit?sid=' + encodeURIComponent(sid);
	}
	return '/wgopilot/#/cockpit';
}

return view.extend({
	load: function() {
		return Promise.resolve();
	},

	render: function() {
		var sid = '';
		try {
			if (typeof rpc !== 'undefined' && typeof rpc.getSessionID === 'function') {
				sid = rpc.getSessionID();
			}
			if (!isValidSid(sid) && typeof L !== 'undefined' && L.env && L.env.sessionid) {
				sid = L.env.sessionid;
			}
		} catch (e) {}

		persistGatewaySession(sid);
		var targetUrl = buildCockpitUrl(sid);
		var discreet = isDiscreetUiActive();
		var titleText = discreet ? 'System Administration Gateway' : 'WGOPilot Cockpit';
		var descText = discreet ? 'Redirecting to System Administration Gateway...' : 'Redirecting to WGOPilot Cockpit...';
		var btnText = discreet ? 'Open System Gateway \u2794' : 'Launch WGOPilot Cockpit \u2794';

		window._wgoUnloading = true;
		try {
			if (typeof L !== 'undefined' && L.Poll && typeof L.Poll.active === 'function' && L.Poll.active()) {
				L.Poll.stop();
			}
		} catch (e) {}

		// Defer location.replace briefly so View.__init__ finishes cleanly without aborting in-flight LuCI menu XHRs
		setTimeout(function() {
			window.location.replace(targetUrl);
		}, 20);

		return E('div', { class: 'cbi-map' }, [
			E('h2', {}, [ titleText ]),
			E('p', { class: 'cbi-map-descr' }, descText),
			E('div', { class: 'cbi-page-actions' }, [
				E('a', {
					class: 'cbi-button cbi-button-action',
					href: targetUrl,
					click: function(ev) {
						if (ev && typeof ev.preventDefault === 'function') {
							ev.preventDefault();
						}
						var freshSid = sid;
						try {
							if (typeof rpc !== 'undefined' && typeof rpc.getSessionID === 'function') {
								var candidate = rpc.getSessionID();
								if (isValidSid(candidate)) freshSid = candidate;
							}
						} catch (e) {}
						persistGatewaySession(freshSid);
						window._wgoUnloading = true;
						window.location.replace(buildCockpitUrl(freshSid));
					}
				}, btnText)
			])
		]);
	}
});
