#!/bin/sh
# ==============================================================================
# Helper: Partner Deals, Referral Links & Browser Launcher
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"

LINKS_CONF="${PATH_LINKS_CONF:-/etc/wgopilot_links.conf}"
REMOTE_LINKS_MANIFEST_URL="${WGOPILOT_LINKS_MANIFEST_URL:-https://popeye-d-sailor.github.io/go/links.conf}"
PROVIDER_CATALOG_JSON="${PATH_PROVIDER_CATALOG_JSON:-/etc/wgopilot/provider_catalog.json}"
PROVIDER_STATUS_CONF="${PATH_PROVIDER_STATUS_CONF:-/etc/wgopilot/provider_status.conf}"
APP_CATALOG_FILE="${PATH_APP_CATALOG:-/etc/wgopilot/app_catalog.conf}"
REMOTE_PROVIDER_CATALOG_URL="${WGOPILOT_PROVIDER_CATALOG_URL:-https://popeye-d-sailor.github.io/catalog/provider_status.json}"
REMOTE_PROVIDER_STATUS_CONF_URL="${WGOPILOT_PROVIDER_STATUS_URL:-https://popeye-d-sailor.github.io/catalog/provider_status.conf}"
REMOTE_APP_CATALOG_URL="${WGOPILOT_APP_CATALOG_URL:-https://popeye-d-sailor.github.io/catalog/app_catalog.conf}"

# Default Permanent Redirect Links (<=41 chars so they never line-wrap on 42-col Android Termux / iOS Termius screens)
URL_NORDVPN="https://popeye-d-sailor.github.io/go/nord"
URL_MULLVAD="https://popeye-d-sailor.github.io/go/mull"
URL_SURFSHARK="https://popeye-d-sailor.github.io/go/surf"
URL_PROTON="https://popeye-d-sailor.github.io/go/prtn"
URL_PIA="https://popeye-d-sailor.github.io/go/pia"
URL_GLINET="https://popeye-d-sailor.github.io/go/gl"
URL_AMAZON_HW="https://popeye-d-sailor.github.io/go/hw"
URL_SPONSOR="https://popeye-d-sailor.github.io/go/supp"
URL_BOUNTY="https://popeye-d-sailor.github.io/go/bnty"

shorten_cli_url() {
    printf '%s' "$1" | sed \
        -e 's|popeye-d-sailor.github.io/go/nordvpn|popeye-d-sailor.github.io/go/nord|' \
        -e 's|popeye-d-sailor.github.io/go/surfshark|popeye-d-sailor.github.io/go/surf|' \
        -e 's|popeye-d-sailor.github.io/go/mullvad|popeye-d-sailor.github.io/go/mull|' \
        -e 's|popeye-d-sailor.github.io/go/protonvpn|popeye-d-sailor.github.io/go/prtn|' \
        -e 's|popeye-d-sailor.github.io/go/glinet|popeye-d-sailor.github.io/go/gl|' \
        -e 's|popeye-d-sailor.github.io/go/hardware|popeye-d-sailor.github.io/go/hw|' \
        -e 's|popeye-d-sailor.github.io/go/sponsor|popeye-d-sailor.github.io/go/supp|' \
        -e 's|popeye-d-sailor.github.io/go/bounty|popeye-d-sailor.github.io/go/bnty|'
}

load_links_config() {
    URL_NORDVPN=$(shorten_cli_url "$(get_config_value "URL_NORDVPN" "$URL_NORDVPN" "$LINKS_CONF")")
    URL_MULLVAD=$(shorten_cli_url "$(get_config_value "URL_MULLVAD" "$URL_MULLVAD" "$LINKS_CONF")")
    URL_SURFSHARK=$(shorten_cli_url "$(get_config_value "URL_SURFSHARK" "$URL_SURFSHARK" "$LINKS_CONF")")
    URL_PROTON=$(shorten_cli_url "$(get_config_value "URL_PROTON" "$URL_PROTON" "$LINKS_CONF")")
    URL_PIA=$(shorten_cli_url "$(get_config_value "URL_PIA" "$URL_PIA" "$LINKS_CONF")")
    URL_GLINET=$(shorten_cli_url "$(get_config_value "URL_GLINET" "$URL_GLINET" "$LINKS_CONF")")
    URL_AMAZON_HW=$(shorten_cli_url "$(get_config_value "URL_AMAZON_HW" "$URL_AMAZON_HW" "$LINKS_CONF")")
    URL_SPONSOR=$(shorten_cli_url "$(get_config_value "URL_SPONSOR" "$URL_SPONSOR" "$LINKS_CONF")")
    URL_BOUNTY=$(shorten_cli_url "$(get_config_value "URL_BOUNTY" "$URL_BOUNTY" "$LINKS_CONF")")
}

sync_remote_links() {
    local tmp_m="/tmp/wgopilot_links_remote.$$"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 4 -o "$tmp_m" "$REMOTE_LINKS_MANIFEST_URL" 2>/dev/null
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -T 4 -O "$tmp_m" "$REMOTE_LINKS_MANIFEST_URL" 2>/dev/null
    fi
    if [ -s "$tmp_m" ] && grep -q '^URL_' "$tmp_m" 2>/dev/null; then
        local _line _k _v _cr
        _cr=$(printf '\r')
        while IFS= read -r _line || [ -n "$_line" ]; do
            case "$_line" in
                URL_*=*https://*)
                    _k="${_line%%=*}"
                    _v="${_line#*=}"
                    _v="${_v%"$_cr"}"
                    _v=$(printf '%s' "$_v" | sed -e 's/^"//' -e 's/"$//' -e "s/^'//" -e "s/'$//")
                    case "$_k" in
                        URL_NORDVPN|URL_MULLVAD|URL_SURFSHARK|URL_PROTON|URL_PIA|URL_GLINET|URL_AMAZON_HW|URL_SPONSOR|URL_BOUNTY)
                            set_config_value "$_k" "$_v" "$LINKS_CONF"
                            ;;
                    esac
                    ;;
            esac
        done < "$tmp_m"
        rm -f "$tmp_m" 2>/dev/null
        return 0
    fi
    rm -f "$tmp_m" 2>/dev/null
    return 1
}

fetch_https_manifest() {
    local url="$1"
    local dst="$2"
    case "$url" in
        https://*) ;;
        *) return 1 ;;
    esac
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 4 -o "$dst" "$url" 2>/dev/null && [ -s "$dst" ] && return 0
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -T 4 -O "$dst" "$url" 2>/dev/null && [ -s "$dst" ] && return 0
    fi
    rm -f "$dst" 2>/dev/null
    return 1
}

_is_valid_provider_catalog_json() {
    local j_file="$1"
    [ -s "$j_file" ] || return 1
    local _sz
    _sz=$(wc -c < "$j_file" 2>/dev/null | tr -dc '0-9')
    [ -n "$_sz" ] && [ "$_sz" -le 65536 ] 2>/dev/null || return 1
    is_valid_json_file "$j_file" || return 1
    grep -q '"providers"' "$j_file" 2>/dev/null || return 1
    if command -v jsonfilter >/dev/null 2>&1; then
        jsonfilter -i "$j_file" -e '@.providers' >/dev/null 2>&1 || return 1
    elif command -v jq >/dev/null 2>&1; then
        jq -e '.providers' "$j_file" >/dev/null 2>&1 || return 1
    fi
    return 0
}

sync_remote_catalogs() {
    local json_mode="${1:-0}"
    load_config 2>/dev/null
    local sync_mode
    sync_mode=$(get_config_value "REMOTE_CATALOG_SYNC" "manual")
    if [ "$sync_mode" = "off" ] || [ "$sync_mode" = "0" ]; then
        if [ "$json_mode" = "1" ]; then
            printf '{"status":"ok","source":"builtin","message":"Remote catalog sync is disabled (REMOTE_CATALOG_SYNC=off) — using built-in offline catalog."}\n'
        else
            echo "ℹ️ Remote catalog sync is set to Off — using built-in offline catalog."
        fi
        return 0
    fi

    mkdir -p /etc/wgopilot 2>/dev/null
    local synced_links=0 synced_prov=0 synced_apps=0
    local ts
    ts=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "Just now")

    # 1. Partner & referral links (/go/links.conf)
    sync_remote_links >/dev/null 2>&1 && synced_links=1

    # 2. Provider Status & Advisory Catalog (provider_status.json + provider_status.conf)
    local tmp_pj="/tmp/wgopilot_prov_cat.$$.json"
    if fetch_https_manifest "$REMOTE_PROVIDER_CATALOG_URL" "$tmp_pj"; then
        if _is_valid_provider_catalog_json "$tmp_pj"; then
            mv -f "$tmp_pj" "$PROVIDER_CATALOG_JSON" 2>/dev/null
            chmod 644 "$PROVIDER_CATALOG_JSON" 2>/dev/null
            synced_prov=1
        fi
    fi
    rm -f "$tmp_pj" 2>/dev/null

    local tmp_pc="/tmp/wgopilot_prov_stat.$$.conf"
    if fetch_https_manifest "$REMOTE_PROVIDER_STATUS_CONF_URL" "$tmp_pc"; then
        local _line _k _v _cr
        _cr=$(printf '\r')
        local tmp_clean="/tmp/wgopilot_prov_clean.$$.conf"
        : > "$tmp_clean"
        while IFS= read -r _line || [ -n "$_line" ]; do
            _line="${_line%"$_cr"}"
            case "$_line" in
                ''|\#*) continue ;;
                PROVIDER_*=*)
                    _k="${_line%%=*}"
                    _v="${_line#*=}"
                    _k=$(printf '%s' "$_k" | tr -cd 'A-Z0-9_')
                    _v=$(printf '%s' "$_v" | tr -d '\r\n`$' | cut -c1-240)
                    [ -n "$_k" ] && printf '%s=%s\n' "$_k" "$_v" >> "$tmp_clean"
                    ;;
            esac
        done < "$tmp_pc"
        if [ -s "$tmp_clean" ]; then
            mv -f "$tmp_clean" "$PROVIDER_STATUS_CONF" 2>/dev/null
            synced_prov=1
        else
            rm -f "$tmp_clean" 2>/dev/null
        fi
    fi
    rm -f "$tmp_pc" 2>/dev/null

    # 3. Split-Tunnel App Domain Presets Catalog (/catalog/app_catalog.conf)
    local tmp_ac="/tmp/wgopilot_app_cat.$$.conf"
    if fetch_https_manifest "$REMOTE_APP_CATALOG_URL" "$tmp_ac"; then
        local _aline _app _doms _acr _d _valid_doms
        _acr=$(printf '\r')
        touch "$APP_CATALOG_FILE" 2>/dev/null
        while IFS='|' read -r _app _doms || [ -n "$_app" ]; do
            _app=$(printf '%s' "$_app" | tr -d "$_acr" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
            [ -z "$_app" ] && continue
            _valid_doms=""
            for _d in $(printf '%s' "$_doms" | tr -d "$_acr" | tr ',;' '  '); do
                _d=$(printf '%s' "$_d" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9.-')
                case "$_d" in
                    *.*) _valid_doms="${_valid_doms:+$_valid_doms }$_d" ;;
                esac
            done
            if [ -n "$_valid_doms" ]; then
                local tmp_merge="${APP_CATALOG_FILE}.tmp.$$"
                grep -v "^${_app}|" "$APP_CATALOG_FILE" > "$tmp_merge" 2>/dev/null || : > "$tmp_merge"
                printf '%s|%s\n' "$_app" "$_valid_doms" >> "$tmp_merge"
                mv -f "$tmp_merge" "$APP_CATALOG_FILE" 2>/dev/null
                synced_apps=1
            fi
        done < "$tmp_ac"
    fi
    rm -f "$tmp_ac" 2>/dev/null

    local cat_json='{"providers":{}}'
    if [ -s "$PROVIDER_CATALOG_JSON" ] && _is_valid_provider_catalog_json "$PROVIDER_CATALOG_JSON"; then
        cat_json=$(tr '\r\n' '  ' < "$PROVIDER_CATALOG_JSON" 2>/dev/null)
        [ -z "$cat_json" ] && cat_json='{"providers":{}}'
    fi
    local src="builtin"
    local msg="Using built-in offline Provider, Deal & App Catalogs (github.io manifest not published or offline)."
    if [ "$synced_links" -eq 1 ] || [ "$synced_prov" -eq 1 ] || [ "$synced_apps" -eq 1 ]; then
        src="github_io"
        msg="Refreshed Provider Advisories, Deal Links & Split-Tunnel App Catalogs from popeye-d-sailor.github.io (${ts})."
    fi
    if [ "$json_mode" = "1" ]; then
        printf '{"status":"ok","source":"%s","last_synced":"%s","synced_links":%s,"synced_providers":%s,"synced_apps":%s,"message":"%s","provider_catalog":%s}\n' \
            "$src" "$ts" \
            "$([ "$synced_links" -eq 1 ] && echo true || echo false)" \
            "$([ "$synced_prov" -eq 1 ] && echo true || echo false)" \
            "$([ "$synced_apps" -eq 1 ] && echo true || echo false)" \
            "$(printf '%s' "$msg" | sed 's/"/\\"/g')" \
            "$cat_json"
    else
        echo "✓ $msg"
    fi
    return 0
}

show_cli_provider_advisories() {
    [ -s "$PROVIDER_STATUS_CONF" ] || return 0
    local _l _k _v _p _msg _url
    for _p in NORDVPN SURFSHARK PROTONVPN MULLVAD PIA; do
        local st=$(awk -F= -v k="PROVIDER_${_p}_STATUS" '$1==k {print $2}' "$PROVIDER_STATUS_CONF" 2>/dev/null)
        _msg=$(awk -F= -v k="PROVIDER_${_p}_NOTICE" '$1==k {print $2}' "$PROVIDER_STATUS_CONF" 2>/dev/null)
        _url=$(awk -F= -v k="PROVIDER_${_p}_URL" '$1==k {print $2}' "$PROVIDER_STATUS_CONF" 2>/dev/null)
        if [ -n "$_msg" ] || { [ -n "$st" ] && [ "$st" != "active" ]; }; then
            printf '%s\n' "⚠️ ${_p} Notice (${st:-advisory}):" | fold -s -w 42
            [ -n "$_msg" ] && printf '%s\n' "$_msg" | fold -s -w 39 | sed 's/^/   /'
            [ -n "$_url" ] && printf '%s\n' "$_url" | fold -w 39 | sed 's/^/   /'
            hd
        fi
    done
}

set_link_value() {
    set_config_value "$1" "$2" "$LINKS_CONF"
}

# Browser invocation across Termux, iOS Termius/Blink, Linux, macOS, and Windows SSH
launch_in_browser() {
    local target_url="$1"
    local title="$2"
    local non_interactive="$3"

    echo ""
    echo "🔗 $title"
    hd

    # 1. Check for local Termux Android environment
    if command -v termux-open-url >/dev/null 2>&1; then
        termux-open-url "$target_url" >/dev/null 2>&1
        echo "🚀 Launched in Android browser via Termux."
    # 2. Check for xdg-open (Linux desktop / Wayland / X11)
    elif command -v xdg-open >/dev/null 2>&1 && [ -n "$DISPLAY$WAYLAND_DISPLAY" ]; then
        xdg-open "$target_url" >/dev/null 2>&1 &
        echo "🚀 Launched in default desktop browser."
    # 3. Check for macOS open
    elif command -v open >/dev/null 2>&1 && [ "$(uname)" = "Darwin" ]; then
        open "$target_url" >/dev/null 2>&1 &
        echo "🚀 Launched in default macOS browser."
    # 4. Check for Windows WSL / local SSH environment
    elif command -v cmd.exe >/dev/null 2>&1; then
        cmd.exe /c start "" "$target_url" >/dev/null 2>&1
        echo "🚀 Launched in default Windows browser."
    fi

    # Always output OSC-8 hyperlink + Column-0 un-indented URL (<=42 cols) for mobile/desktop SSH terminals
    echo "💡 Tap or Ctrl+Click Link Below:"
    printf "\033]8;;%s\033\\👉 Open %s\033]8;;\033\\\n" "$target_url" "$title"
    echo ""
    echo "Direct URL (Tap to Open in Browser):"
    echo "$target_url"
    hd

    if [ "$non_interactive" != "1" ] && [ -t 0 ]; then
        if command -v qrencode >/dev/null 2>&1; then
            printf "Press [Enter] to return, or [Q] for QR: "
            local qr_opt=""
            if read_choice qr_opt && { [ "$qr_opt" = "q" ] || [ "$qr_opt" = "Q" ]; }; then
                echo ""
                qrencode -t UTF8 "$target_url" 2>/dev/null
                pause
            fi
        else
            pause
        fi
    fi
    return 0
}

_ref_cockpit_url() {
    local _rip="${1:-}"
    [ -z "$_rip" ] && _rip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
    local _u=""
    if command -v format_web_cockpit_url >/dev/null 2>&1; then
        _u=$(format_web_cockpit_url "$_rip" 2>/dev/null)
    fi
    if [ -z "$_u" ]; then
        local _fb_h="${_rip#[}"; _fb_h="${_fb_h%]}"
        case "$_fb_h" in *:*) _fb_h="[${_fb_h}]" ;; esac
        _u="http://${_fb_h}/wgopilot/"
    fi
    printf '%s' "${_u%/}/"
}

list_all_links() {
    load_links_config
    local r_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
    local _c_url=$(_ref_cockpit_url "$r_ip")
    hr
    echo "  🎁 OFFICIAL VPN & HARDWARE DEALS 🎁     "
    hr
    echo "🌐 Full Side-by-Side Web Comparison Table:"
    printf '%s\n' "${_c_url}#/setup?compare=1" | fold -w 42
    hd
    echo "1) NordVPN® (Token/Key • WG® + OpenVPN®):"
    printf '%s\n' "$URL_NORDVPN" | fold -w 42
    echo "2) Surfshark® (44-char Key • WG® + OVPN®):"
    printf '%s\n' "$URL_SURFSHARK" | fold -w 42
    echo "3) Mullvad® (16d Acct #/Key • WG® Only):"
    printf '%s\n' "$URL_MULLVAD" | fold -w 42
    echo "4) Proton VPN® (44c Key • WG® + OVPN®):"
    printf '%s\n' "$URL_PROTON" | fold -w 42
    echo "5) PIA® (Login/Key • WG® + OVPN®):"
    printf '%s\n' "$URL_PIA" | fold -w 42
    echo "6) GL.iNet® Travel & Home Routers:"
    printf '%s\n' "$URL_GLINET" | fold -w 42
    echo "7) Recommended OpenWrt® Hardware:"
    printf '%s\n' "$URL_AMAZON_HW" | fold -w 42
    echo "8) Support WGOPilot™ (Sponsors):"
    printf '%s\n' "$URL_SPONSOR" | fold -w 42
    echo "9) Sponsor a New Provider Adapter:"
    printf '%s\n' "$URL_BOUNTY" | fold -w 42
    hr
}

show_cli_provider_comparison() {
    load_links_config
    local r_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
    local _c_url=$(_ref_cockpit_url "$r_ip")
    clear_screen
    hr
    echo "   📊  5-PROVIDER COMPARISON & WEB LINK   "
    hr
    echo "🌐 Open Full Side-by-Side Table on Router:"
    printf '%s\n' "${_c_url}#/setup?compare=1" | fold -w 42
    hd
    show_cli_provider_advisories
    echo "1) 🛡️ NordVPN®     : WG®(NordLynx™)+OVPN®"
    echo "   Auth: Access Token OR 44-char Key"
    echo "   Mode: Regional City Pools + 5 Groups"
    echo "   Deal:"
    printf '%s\n' "$URL_NORDVPN" | fold -w 42
    hd
    echo "2) 🦈 Surfshark®   : WG® + OpenVPN®(:443)"
    echo "   Auth: 44-char Key + OVPN Service Creds"
    echo "   Mode: Regional Pools • Unlimited Devs"
    echo "   Deal:"
    printf '%s\n' "$URL_SURFSHARK" | fold -w 42
    hd
    echo "3) ⚛️ Proton VPN®  : WG® + OpenVPN®(:443)"
    echo "   Auth: 44-char Key + OVPN Service Creds"
    echo "   Mode: Swiss Core + NAT-PMP Port Fwd"
    echo "   Deal:"
    printf '%s\n' "$URL_PROTON" | fold -w 42
    hd
    echo "4) 🦫 Mullvad® VPN : ⚡ WireGuard® ONLY"
    echo "   (Note: OpenVPN® retired by Mullvad®)"
    echo "   Auth: 16-Digit Account Number OR Key"
    echo "   Deal:"
    printf '%s\n' "$URL_MULLVAD" | fold -w 42
    hd
    echo "5) 🌐 PIA®         : WG® + OpenVPN®(:443)"
    echo "   Auth: Account Login OR 44-char Key"
    echo "   Mode: Fastest Server + API Port Fwd"
    echo "   Deal:"
    printf '%s\n' "$URL_PIA" | fold -w 42
    hd
    echo "6) 📁 Custom/Work  : BYO .conf or .ovpn"
    hr
    if is_interactive_tty; then
        pause "Press Enter to return..."
    fi
}

edit_single_link() {
    local key="$1"
    local name="$2"
    local default_val="$3"

    printf "Enter %s URL (0 cancel, '-' reset): " "$name"
    local new_u=""
    if ! read_choice new_u; then return 0; fi
    if [ "$new_u" = "-" ]; then
        set_link_value "$key" "$default_val"
        echo "✓ Reset to default."
    elif [ -n "$new_u" ] && [ "$new_u" != "0" ]; then
        set_link_value "$key" "$new_u"
        echo "✓ Link updated."
    else
        echo "⏩ Link unchanged."
    fi
    pause
}

edit_links_menu() {
    while true; do
        load_links_config
        clear_screen
        hr
        echo "   ⚙️  REFERRAL & PARTNER LINKS ⚙️"
        hr
        printf '%s\n' "Config File: $LINKS_CONF" | fold -w 42
        hd
        echo "  1) NordVPN URL:"
        printf '%s\n' "$URL_NORDVPN" | fold -w 42
        echo "  2) Mullvad URL:"
        printf '%s\n' "$URL_MULLVAD" | fold -w 42
        echo "  3) Surfshark URL:"
        printf '%s\n' "$URL_SURFSHARK" | fold -w 42
        echo "  4) Proton VPN URL:"
        printf '%s\n' "$URL_PROTON" | fold -w 42
        echo "  5) PIA URL:"
        printf '%s\n' "$URL_PIA" | fold -w 42
        echo "  6) GL.iNet URL:"
        printf '%s\n' "$URL_GLINET" | fold -w 42
        echo "  7) Hardware URL:"
        printf '%s\n' "$URL_AMAZON_HW" | fold -w 42
        echo "  8) Sponsor URL:"
        printf '%s\n' "$URL_SPONSOR" | fold -w 42
        echo "  9) 🔄 Sync Remote Links Manifest"
        echo "  0) $(get_menu_exit_label)"
        echo " 00) 🚪 Main Cockpit"
        hr
        printf "Option [0/q back, 1-9, 00]: "
        if ! read_choice EDIT_OPT; then return 0; fi

        case "$EDIT_OPT" in
            1) edit_single_link "URL_NORDVPN" "NordVPN" "https://popeye-d-sailor.github.io/go/nord" ;;
            2) edit_single_link "URL_MULLVAD" "Mullvad" "https://popeye-d-sailor.github.io/go/mull" ;;
            3) edit_single_link "URL_SURFSHARK" "Surfshark" "https://popeye-d-sailor.github.io/go/surf" ;;
            4) edit_single_link "URL_PROTON" "Proton VPN" "https://popeye-d-sailor.github.io/go/prtn" ;;
            5) edit_single_link "URL_PIA" "Private Internet Access" "https://popeye-d-sailor.github.io/go/pia" ;;
            6) edit_single_link "URL_GLINET" "GL.iNet Routers" "https://popeye-d-sailor.github.io/go/gl" ;;
            7) edit_single_link "URL_AMAZON_HW" "Router Hardware" "https://popeye-d-sailor.github.io/go/hw" ;;
            8) edit_single_link "URL_SPONSOR" "Sponsor/Support" "https://popeye-d-sailor.github.io/go/supp" ;;
            9)
                if sync_remote_catalogs 0; then
                    echo "✓ Synced latest partner links, provider advisories & app presets."
                else
                    echo "ℹ️ Using current built-in offline catalogs."
                fi
                pause
                ;;
            00) return 99 ;;
            0|[qQ]|[cC]) return 0 ;;
        esac
    done
}

referral_menu() {
    while true; do
        load_links_config
        local r_ip=$(detect_lan_ip 2>/dev/null || uci -q get network.lan.ipaddr 2>/dev/null || echo "192.168.1.1")
        local _c_url=$(_ref_cockpit_url "$r_ip")
        clear_screen
        hr
        echo "   🎁  PROVIDER LINKS & REFERRALS 🎁      "
        hr
        echo "🌐 Side-by-Side Web Comparison on Router:"
        printf '%s\n' "${_c_url}#/setup?compare=1" | fold -w 42
        hd
        echo "  C) 📊 Compare All 5 Providers (Summary)"
        echo "  1) 🛡️  NordVPN® (WG® + OpenVPN®)"
        echo "  2) 🔒  Mullvad® (WG® Only • 16d Acct #)"
        echo "  3) 🦈  Surfshark® (WG® + OpenVPN®)"
        echo "  4) 🛡️  Proton VPN® (WG® + OpenVPN®)"
        echo "  5) 🌐  PIA® (WG® + OpenVPN®)"
        echo "  6) 📡  GL.iNet® OpenWrt® Routers"
        echo "  7) 🖥️  Recommended Router Hardware"
        echo "  8) 💖  Support Project (Sponsors)"
        echo "  9) 🎯  Request/Sponsor Provider Adapter"
        echo " 10) ⚙️  Configure / Sync Links"
        echo "  0) $(get_menu_exit_label)"
        echo_cockpit_exit
        hr
        printf "Option [0/q back, C, 1-10, 00, ?]: "
        if ! read_choice R_CHOICE; then return 0; fi

        case "$R_CHOICE" in
            \?|help|h|[hH])
                local doc_h="${HELPERS_DIR}/help_viewer.sh"
                [ -f "$doc_h" ] && "$doc_h" "providers"
                ;;
            [cC]|compare)
                show_cli_provider_comparison
                ;;
            1) launch_in_browser "$URL_NORDVPN" "NordVPN Discount Deal" ;;
            2) launch_in_browser "$URL_MULLVAD" "Mullvad VPN" ;;
            3) launch_in_browser "$URL_SURFSHARK" "Surfshark VPN Deal" ;;
            4) launch_in_browser "$URL_PROTON" "Proton VPN Deal" ;;
            5) launch_in_browser "$URL_PIA" "Private Internet Access" ;;
            6) launch_in_browser "$URL_GLINET" "GL.iNet OpenWrt Routers" ;;
            7) launch_in_browser "$URL_AMAZON_HW" "Recommended Router Hardware" ;;
            8) launch_in_browser "$URL_SPONSOR" "WGOPilot Project Sponsorship" ;;
            9) launch_in_browser "$URL_BOUNTY" "Sponsor a New Provider Adapter" ;;
            10)
                edit_links_menu
                [ $? -eq 99 ] && return 99
                ;;
            00) return 99 ;;
            0|[qQ]) return 0 ;;
            *)
                echo "❌ Invalid option '$R_CHOICE'. Enter 1–10, 0, 00, or ?."
                sleep 1
                ;;
        esac
    done
}

case "$1" in
    --sync-remote)
        sync_remote_links
        exit $?
        ;;
    --sync-catalogs)
        sync_remote_catalogs 0
        exit $?
        ;;
    --sync-catalogs-json)
        sync_remote_catalogs 1
        exit $?
        ;;
    --list-links|--list)
        list_all_links
        exit 0
        ;;
    --compare|compare)
        show_cli_provider_comparison
        exit 0
        ;;
    --open)
        load_links_config
        launch_in_browser "$2" "${3:-Partner Link}" "1"
        exit 0
        ;;
    *)
        referral_menu
        exit $?
        ;;
esac
