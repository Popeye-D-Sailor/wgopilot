// Copyright 2026 Popeye-D-Sailor / WGOPilot
// LuCI Direct Controller for WGOPilot Cockpit

import { open } from 'fs';

function is_valid_sid(sid) {
	return (type(sid) == 'string' &&
		match(sid, /^[0-9a-f]{32}$/i) != null &&
		sid != '00000000000000000000000000000000');
}

function is_https_req() {
	if (type(http?.getenv) != 'function')
		return false;
	let https_env = http.getenv('HTTPS');
	if (https_env == 'on' || https_env == '1')
		return true;
	return (http.getenv('HTTP_X_FORWARDED_PROTO') == 'https');
}

function generate_csrf_token() {
	if (type(dispatcher?.randomid) == 'function') {
		let tok = dispatcher.randomid(16);
		if (type(tok) == 'string' && length(tok) > 0)
			return tok;
	}
	let urnd = open('/dev/urandom', 'r');
	if (urnd) {
		let raw = urnd.read(16);
		urnd.close();
		if (type(raw) == 'string' && length(raw) == 16) {
			let hex = [];
			for (let i = 0; i < 16; i++)
				push(hex, sprintf('%02x', ord(raw, i)));
			return join('', hex);
		}
	}
	return null;
}

function launch_cockpit() {
	let sid = ctx?.authsession;
	if (!is_valid_sid(sid) && type(http?.getcookie) == 'function') {
		let cookie_name = is_https_req() ? 'sysauth_https' : 'sysauth_http';
		sid = http.getcookie(cookie_name) || http.getcookie('sysauth');
	}
	if (is_valid_sid(sid)) {
		http.redirect(`/wgopilot/#/cockpit?sid=${sid}`);
	} else {
		http.redirect('/wgopilot/#/cockpit');
	}
}

return {
	action_cockpit: launch_cockpit,
	action_launch: launch_cockpit,

	action_return: function() {
		let sid = http.formvalue('sid', true);
		let admin_url = (type(dispatcher?.build_url) == 'function') ? dispatcher.build_url('admin') : '/cgi-bin/luci/admin/';
		if (is_valid_sid(sid)) {
			// Validate that this sid is an active authenticated rpcd session
			let sdat = ubus.call('session', 'get', { ubus_rpc_session: sid });
			if (sdat && sdat.values && sdat.values.username) {
				// Ensure token exists so LuCI's session_retrieve recognizes it
				if (type(sdat.values.token) != 'string' || length(sdat.values.token) == 0) {
					let token = generate_csrf_token();
					if (!token) {
						http.status(500, 'Internal Server Error');
						http.prepare_content('text/plain');
						http.write('CSPRNG unavailable');
						return;
					}
					ubus.call('session', 'set', {
						ubus_rpc_session: sid,
						values: { token: token }
					});
				}
				let https_active = is_https_req(),
				    cookie_name = https_active ? 'sysauth_https' : 'sysauth_http',
				    cookie_secure = https_active ? '; Secure' : '',
				    cookie_path = (type(dispatcher?.build_url) == 'function') ? dispatcher.build_url() : '/cgi-bin/luci';
				if (type(cookie_path) != 'string' || length(cookie_path) == 0)
					cookie_path = '/cgi-bin/luci';
				http.header('Set-Cookie', `${cookie_name}=${sid}; Path=${cookie_path}; SameSite=Strict; HttpOnly${cookie_secure}`);
				http.redirect(admin_url);
				return;
			}
		}
		http.redirect(admin_url);
	}
};
