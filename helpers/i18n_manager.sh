#!/bin/sh
# shellcheck shell=sh
# ==============================================================================
# Helper: On-Demand Single-Language Pack (i18n) Engine
# OpenWrt 21.02 - 25.12 / BusyBox ash & POSIX sh compliant
#
# Manages on-demand downloadable language packs. Enforces strict zero-bloat
# flash storage: English is 0 KB (built into UI/CLI), and at most ONE
# single language pack (/etc/wgopilot/i18n_active.json) exists on the router.
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
if [ -f "${HELPERS_DIR}/common.sh" ]; then
    . "${HELPERS_DIR}/common.sh"
fi

CONF_FILE="${CONF_FILE:-/etc/wgopilot.conf}"
I18N_ACTIVE_FILE="${I18N_ACTIVE_FILE:-/etc/wgopilot/i18n_active.json}"
I18N_STAGE_FILE="/tmp/wgopilot_i18n_stage.$$.json"
I18N_MANIFEST_FILE="/tmp/wgopilot_i18n_manifest.$$.json"

# Supported language codes: en (built-in default, 0 KB flash) + 19 downloadable packs
SUPPORTED_LANGUAGES="en fa zh ru ar he uk tr vi my th id es pt fr de pl hi ja ko"

trap 'rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null' EXIT
trap 'rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null; trap - EXIT; exit 130' INT
trap 'rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null; trap - EXIT; exit 143' TERM
trap 'rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null; trap - EXIT; exit 129' HUP

is_supported_lang() {
    case "$1" in
        en|fa|zh|ru|ar|he|uk|tr|vi|my|th|id|es|pt|fr|de|pl|hi|ja|ko)
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

get_pack_size() {
    local target_file="${1:-$I18N_ACTIVE_FILE}"
    if [ -f "$target_file" ]; then
        local sz
        sz=$(wc -c < "$target_file" 2>/dev/null | tr -dc '0-9')
        echo "${sz:-0}"
    else
        echo "0"
    fi
}

get_active_language() {
    local l=""
    if command -v get_config_value >/dev/null 2>&1; then
        l=$(get_config_value "UI_LANG" "en")
    elif [ -f "$CONF_FILE" ]; then
        l=$(grep '^UI_LANG=' "$CONF_FILE" 2>/dev/null | tail -n1 | cut -d'=' -f2- | tr -d '\r" '"'")
    fi
    [ -z "$l" ] && l="en"
    if ! is_supported_lang "$l"; then
        l="en"
    fi
    echo "$l"
}

set_active_language() {
    local l="$1"
    if command -v set_config_value >/dev/null 2>&1; then
        set_config_value "UI_LANG" "$l"
    else
        local conf_dir
        conf_dir=$(dirname "$CONF_FILE")
        [ -d "$conf_dir" ] || mkdir -p "$conf_dir" 2>/dev/null
        local tmp_c="${CONF_FILE}.tmp.$$"
        {
            [ -f "$CONF_FILE" ] && grep -v '^UI_LANG=' "$CONF_FILE" 2>/dev/null || true
            echo "UI_LANG=${l}"
        } > "$tmp_c" 2>/dev/null && mv -f "$tmp_c" "$CONF_FILE"
    fi
}

validate_json_file() {
    local check_file="$1"
    [ -f "$check_file" ] || return 1

    local sz
    sz=$(get_pack_size "$check_file")
    if [ "$sz" -le 20 ] 2>/dev/null || [ "$sz" -ge 262144 ] 2>/dev/null; then
        return 1
    fi

    # 1. OpenWrt 22+ ucode validator
    if command -v ucode >/dev/null 2>&1; then
        WGOP_FILE="$check_file" ucode -e 'import { readfile } from "fs"; let d = json(readfile(getenv("WGOP_FILE"))); if (type(d) != "object") exit(1);' 2>/dev/null && return 0
    # 2. OpenWrt legacy jsonfilter validator
    elif command -v jsonfilter >/dev/null 2>&1; then
        jsonfilter -i "$check_file" -e '@' >/dev/null 2>&1 && return 0
    # 3. Development / build host jq validator
    elif command -v jq >/dev/null 2>&1; then
        jq empty "$check_file" >/dev/null 2>&1 && return 0
    # 4. Node.js environment validator
    elif command -v node >/dev/null 2>&1; then
        node -e "const d = JSON.parse(require('fs').readFileSync(process.argv[1], 'utf8')); if (typeof d !== 'object' || d === null) process.exit(1);" "$check_file" >/dev/null 2>&1 && return 0
    # 5. Fallback structural check (starts with '{' and ends with '}')
    else
        local first_char last_char
        first_char=$(head -c 1 "$check_file" 2>/dev/null)
        last_char=$(tail -c 2 "$check_file" 2>/dev/null | tr -d '\r\n ')
        [ "$first_char" = "{" ] && [ "$last_char" = "}" ] && return 0
    fi

    return 1
}

download_file() {
    local url="$1"
    local dest="$2"

    if command -v curl >/dev/null 2>&1; then
        curl -sL --connect-timeout 5 -m 15 -o "$dest" "$url" 2>/dev/null
        if [ ! -s "$dest" ] && command -v resolve_via_doh >/dev/null 2>&1; then
            local host_part doh_ip
            host_part=$(printf '%s' "$url" | sed -e 's|^https*://||' -e 's|/.*$||' -e 's|:.*$||')
            doh_ip=$(resolve_via_doh "$host_part" 2>/dev/null)
            if [ -n "$doh_ip" ]; then
                curl -sL --resolve "${host_part}:443:${doh_ip}" --connect-timeout 5 -m 15 -o "$dest" "$url" 2>/dev/null
            fi
        fi
    elif command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -q -O - --timeout=8 "$url" > "$dest" 2>/dev/null
    elif command -v wget >/dev/null 2>&1; then
        wget -q -T 10 -O "$dest" "$url" 2>/dev/null
    else
        return 1
    fi
}

cmd_status_json() {
    local lang
    lang=$(get_active_language)

    local is_installed="false"
    local sz=0

    if [ "$lang" != "en" ] && [ -s "$I18N_ACTIVE_FILE" ]; then
        if validate_json_file "$I18N_ACTIVE_FILE"; then
            is_installed="true"
            sz=$(get_pack_size "$I18N_ACTIVE_FILE")
        fi
    fi

    printf '{"status":"ok","lang":"%s","pack_installed":%s,"pack_size":%s}\n' \
        "$lang" "$is_installed" "$sz"
}

cmd_get_pack_json() {
    local lang
    lang=$(get_active_language)

    local is_installed="false"
    local sz=0

    if [ "$lang" != "en" ] && [ -s "$I18N_ACTIVE_FILE" ]; then
        if validate_json_file "$I18N_ACTIVE_FILE"; then
            is_installed="true"
            sz=$(get_pack_size "$I18N_ACTIVE_FILE")
        fi
    fi

    if [ "$is_installed" = "true" ]; then
        printf '{"status":"ok","lang":"%s","pack_installed":true,"pack_size":%s,"dictionary":' "$lang" "$sz"
        cat "$I18N_ACTIVE_FILE"
        printf '}\n'
    else
        printf '{"status":"ok","lang":"%s","pack_installed":false,"pack_size":0,"dictionary":{}}\n' "$lang"
    fi
}

compute_sha256() {
    local f="$1"
    [ -f "$f" ] || return 1
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$f" 2>/dev/null | awk '{print tolower($1)}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$f" 2>/dev/null | awk '{print tolower($NF)}'
    else
        return 1
    fi
}

extract_manifest_sha256() {
    local mfile="$1"
    local lang="$2"
    [ -s "$mfile" ] && [ -n "$lang" ] || return 1
    local h=""
    if command -v ucode >/dev/null 2>&1; then
        h=$(WGOP_M="$mfile" WGOP_L="$lang" ucode -e 'import { readfile } from "fs"; let d = json(readfile(getenv("WGOP_M"))); let l = getenv("WGOP_L"); if (type(d) == "object" && type(d.languages) == "array") { for (let x in d.languages) { if (x && x.code == l && type(x.sha256) == "string") { print(lc(x.sha256)); exit(0); } } } exit(1);' 2>/dev/null)
    elif command -v jq >/dev/null 2>&1; then
        h=$(jq -r --arg l "$lang" '.languages[]? | select(.code == $l) | .sha256 // empty' "$mfile" 2>/dev/null | tr 'A-Z' 'a-z')
    else
        h=$(awk -v lang="$lang" '
            BEGIN { RS="}" }
            $0 ~ "\"code\"[ \t]*:[ \t]*\"" lang "\"" {
                if (match($0, /"sha256"[ \t]*:[ \t]*"[0-9a-fA-F]{64}"/)) {
                    s = substr($0, RSTART, RLENGTH)
                    sub(/.*"sha256"[ \t]*:[ \t]*"/, "", s)
                    sub(/".*/, "", s)
                    print tolower(s)
                    exit
                }
            }
        ' "$mfile" 2>/dev/null)
    fi
    case "$h" in
        [0-9a-f]*)
            [ "${#h}" -eq 64 ] || return 1
            printf '%s' "$h"
            return 0
            ;;
    esac
    return 1
}

verify_pack_sha256() {
    local pack_file="$1"
    local lang="$2"
    local mfile="$3"
    local expected actual
    expected=$(extract_manifest_sha256 "$mfile" "$lang") || return 1
    actual=$(compute_sha256 "$pack_file") || return 1
    [ -n "$actual" ] && [ "$actual" = "$expected" ]
}

cmd_set_lang() {
    local target_lang="$1"
    local offline_source="$2"

    if [ -z "$target_lang" ] || ! is_supported_lang "$target_lang"; then
        printf '{"status":"error","message":"Unsupported language code."}\n'
        exit 1
    fi

    # Switch to built-in English (0 KB flash used)
    if [ "$target_lang" = "en" ]; then
        rm -f "$I18N_ACTIVE_FILE" 2>/dev/null
        set_active_language "en"
        printf '{"status":"ok","lang":"en","pack_installed":false,"pack_size":0,"message":"Switched to built-in English (0 KB flash used)."}\n'
        exit 0
    fi

    rm -f "$I18N_STAGE_FILE" 2>/dev/null

    # 1. Offline file check if provided
    if [ -n "$offline_source" ]; then
        if [ -s "$offline_source" ] && validate_json_file "$offline_source"; then
            cp "$offline_source" "$I18N_STAGE_FILE" 2>/dev/null
        else
            printf '{"status":"error","message":"Invalid or corrupted offline language pack."}\n'
            exit 1
        fi
    fi

    # 2. Local fallback / development / pre-cached pack check
    if [ ! -s "$I18N_STAGE_FILE" ]; then
        local local_file=""
        if [ -s "/usr/share/wgopilot/i18n/${target_lang}.json" ]; then
            local_file="/usr/share/wgopilot/i18n/${target_lang}.json"
        elif [ -n "${INSTALL_DIR:-}" ] && [ -s "${INSTALL_DIR}/i18n/${target_lang}.json" ]; then
            local_file="${INSTALL_DIR}/i18n/${target_lang}.json"
        elif [ -s "/tmp/wgopilot_i18n/${target_lang}.json" ]; then
            local_file="/tmp/wgopilot_i18n/${target_lang}.json"
        fi

        if [ -n "$local_file" ] && validate_json_file "$local_file"; then
            cp "$local_file" "$I18N_STAGE_FILE" 2>/dev/null
        fi
    fi

    # 3. Download on-demand from GitHub endpoints (honoring UPDATE_REPO if customized)
    local _dl_verified=0
    if [ ! -s "$I18N_STAGE_FILE" ]; then
        local repo_slug=""
        if command -v get_config_value >/dev/null 2>&1; then
            repo_slug=$(get_config_value "UPDATE_REPO" "Popeye-D-Sailor/wgopilot")
        fi
        repo_slug="${UPDATE_REPO:-${repo_slug:-Popeye-D-Sailor/wgopilot}}"
        local lang_raw_base="${LANG_RAW_BASE:-https://raw.githubusercontent.com/${repo_slug}/main/i18n}"
        local dl_bases="$lang_raw_base"
        if [ -z "${LANG_RAW_BASE:-}" ]; then
            dl_bases="${dl_bases} https://cdn.jsdelivr.net/gh/${repo_slug}@main/i18n"
        fi
        local _sha_mismatch=0
        for base_url in $dl_bases; do
            rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null
            if ! download_file "${base_url}/manifest.json" "$I18N_MANIFEST_FILE" || ! validate_json_file "$I18N_MANIFEST_FILE"; then
                rm -f "$I18N_MANIFEST_FILE" 2>/dev/null
                continue
            fi
            if download_file "${base_url}/${target_lang}.json" "$I18N_STAGE_FILE" && validate_json_file "$I18N_STAGE_FILE"; then
                if verify_pack_sha256 "$I18N_STAGE_FILE" "$target_lang" "$I18N_MANIFEST_FILE"; then
                    _dl_verified=1
                    rm -f "$I18N_MANIFEST_FILE" 2>/dev/null
                    break
                else
                    _sha_mismatch=1
                    rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null
                fi
            else
                rm -f "$I18N_STAGE_FILE" "$I18N_MANIFEST_FILE" 2>/dev/null
            fi
        done
        if [ "$_dl_verified" -ne 1 ] && [ "$_sha_mismatch" -eq 1 ]; then
            printf '{"status":"error","message":"Language pack SHA-256 verification failed for '\''%s'\''; download rejected."}\n' "$(jesc "$target_lang")"
            exit 1
        fi
    fi

    # 4. Final verification of staged pack
    if [ ! -s "$I18N_STAGE_FILE" ] || ! validate_json_file "$I18N_STAGE_FILE"; then
        rm -f "$I18N_STAGE_FILE" 2>/dev/null
        printf '{"status":"error","message":"Failed to acquire valid language pack for '\''%s'\''."}\n' "$(jesc "$target_lang")"
        exit 1
    fi

    # 5. Atomically commit active pack (at most 1 pack on router flash)
    local active_dir active_tmp
    active_dir=$(dirname "$I18N_ACTIVE_FILE")
    active_tmp="${I18N_ACTIVE_FILE}.tmp.$$"
    mkdir -p "$active_dir" 2>/dev/null
    if ! cp -f "$I18N_STAGE_FILE" "$active_tmp" 2>/dev/null || [ ! -s "$active_tmp" ]; then
        rm -f "$active_tmp" "$I18N_STAGE_FILE" 2>/dev/null
        printf '{"status":"error","message":"Failed to write language pack for '\''%s'\''."}\n' "$(jesc "$target_lang")"
        exit 1
    fi
    chmod 644 "$active_tmp" 2>/dev/null
    if ! mv -f "$active_tmp" "$I18N_ACTIVE_FILE" 2>/dev/null; then
        rm -f "$active_tmp" "$I18N_STAGE_FILE" 2>/dev/null
        printf '{"status":"error","message":"Failed to finalize language pack for '\''%s'\''."}\n' "$(jesc "$target_lang")"
        exit 1
    fi
    rm -f "$I18N_STAGE_FILE" 2>/dev/null

    # 6. Persist UI_LANG setting
    set_active_language "$target_lang"

    local final_bytes
    final_bytes=$(get_pack_size "$I18N_ACTIVE_FILE")
    printf '{"status":"ok","lang":"%s","pack_installed":true,"pack_size":%s,"message":"Language pack installed."}\n' \
        "$target_lang" "$final_bytes"
    exit 0
}

cmd_refresh() {
    local cur_lang
    cur_lang=$(get_active_language)

    if [ "$cur_lang" != "en" ]; then
        cmd_set_lang "$cur_lang" ""
    else
        printf '{"status":"ok","lang":"en","pack_installed":false,"pack_size":0,"message":"Built-in English active, no refresh needed."}\n'
        exit 0
    fi
}

cmd_help() {
    echo "=================================================="
    echo "  🌐 WGOPilot i18n On-Demand Language Manager"
    echo "=================================================="
    echo "Usage: $(basename "$0") [COMMAND]"
    echo ""
    echo "Commands:"
    echo "  --status-json              Output current language and pack status"
    echo "  --get-pack-json            Output active language dictionary JSON"
    echo "  --set-lang <code|en>       Install single pack or restore English"
    echo "    [--offline-file <path>]  Use local/uploaded JSON pack instead of GitHub"
    echo "  --refresh                  Update active language pack to latest release"
    echo "  --help|-h                  Display this help message"
    echo ""
    echo "Supported languages (${SUPPORTED_LANGUAGES})"
    echo "=================================================="
    exit 0
}

# CLI Argument Dispatcher
ACTION=""
SET_LANG=""
OFFLINE_FILE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --status-json|--status|status)
            ACTION="status_json"
            shift
            ;;
        --get-pack-json|--get-pack|get-pack)
            ACTION="get_pack_json"
            shift
            ;;
        --set-lang|--set|set)
            ACTION="set_lang"
            SET_LANG="$2"
            shift 2 2>/dev/null || shift
            ;;
        --offline-file)
            OFFLINE_FILE="$2"
            shift 2 2>/dev/null || shift
            ;;
        --refresh|refresh)
            ACTION="refresh"
            shift
            ;;
        --help|-h|help)
            ACTION="help"
            shift
            ;;
        *)
            shift
            ;;
    esac
done

case "$ACTION" in
    status_json)
        cmd_status_json
        ;;
    get_pack_json)
        cmd_get_pack_json
        ;;
    set_lang)
        cmd_set_lang "$SET_LANG" "$OFFLINE_FILE"
        ;;
    refresh)
        cmd_refresh
        ;;
    help)
        cmd_help
        ;;
    *)
        cmd_status_json
        ;;
esac
