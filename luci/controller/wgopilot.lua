-- Copyright 2026 Popeye-D-Sailor / WGOPilot
-- Legacy Lua LuCI Controller for OpenWrt 21.02 / 22.03 SSO Handoff

module("luci.controller.wgopilot", package.seeall)

function index()
	local ret = entry({"wgopilot-return"}, call("action_return"), nil)
	ret.sysauth = false
	ret.leaf = true
end

local function is_valid_sid(sid)
	return type(sid) == "string"
		and sid:match("^[0-9a-fA-F]+$") ~= nil
		and #sid == 32
		and sid ~= "00000000000000000000000000000000"
end

local function is_https_req(http)
	local https_env = http.getenv("HTTPS")
	if https_env == "on" or https_env == "1" then return true end
	return http.getenv("HTTP_X_FORWARDED_PROTO") == "https"
end

local function generate_csrf_token()
	local f = io.open("/dev/urandom", "rb")
	if not f then return nil end
	local bytes = f:read(16)
	f:close()
	if type(bytes) ~= "string" or #bytes ~= 16 then return nil end
	return (bytes:gsub(".", function(c)
		return string.format("%02x", string.byte(c))
	end))
end

function action_return()
	local http = require "luci.http"
	local dsp  = require "luci.dispatcher"
	local util = require "luci.util"
	local sid  = http.formvalue("sid")
	local admin_url = dsp.build_url("admin") or "/cgi-bin/luci/admin/"

	if is_valid_sid(sid) then
		local sdat = util.ubus("session", "get", { ubus_rpc_session = sid })
		if sdat and sdat.values and sdat.values.username then
			if type(sdat.values.token) ~= "string" or #sdat.values.token == 0 then
				local tok = generate_csrf_token()
				if not tok then
					http.status(500, "Internal Server Error")
					http.prepare_content("text/plain")
					http.write("CSPRNG unavailable")
					return
				end
				util.ubus("session", "set", {
					ubus_rpc_session = sid,
					values = { token = tok }
				})
			end
			local https_active = is_https_req(http)
			local cookie_name  = https_active and "sysauth_https" or "sysauth_http"
			local cookie_sec   = https_active and "; Secure" or ""
			local cookie_path  = dsp.build_url() or "/cgi-bin/luci"
			http.header("Set-Cookie", string.format("%s=%s; path=%s; HttpOnly; SameSite=Strict%s",
				cookie_name, sid, cookie_path, cookie_sec))
			-- OpenWrt 21.02 LuCI also reads legacy 'sysauth' cookie
			http.header("Set-Cookie", string.format("sysauth=%s; path=%s; HttpOnly; SameSite=Strict%s",
				sid, cookie_path, cookie_sec))
		end
	end
	http.redirect(admin_url)
end
