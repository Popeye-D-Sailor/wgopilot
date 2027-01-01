#!/bin/sh
# ==============================================================================
# Master Cache Builder - Runs on boot, cron, or on-demand
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
load_config

CACHE_DIR="${CACHE_DIR:-/tmp/wgopilot_cache}"
mkdir -p "$CACHE_DIR"

JSON_FILE="$CACHE_DIR/countries.json"
JSON_TMP="${JSON_FILE}.tmp.$$"
COUNTRY_MENU="$CACHE_DIR/countries_sorted.txt"
COUNTRY_RAW_TMP="${COUNTRY_MENU}.raw.$$"
COUNTRY_SORT_TMP="${COUNTRY_MENU}.tmp.$$"

CITIES_BY_CC="$CACHE_DIR/cities_by_cc.txt"
CITIES_BY_CC_TMP="${CITIES_BY_CC}.tmp.$$"
CITY_CODES="$CACHE_DIR/city_codes.txt"
CITY_CODES_TMP="${CITY_CODES}.tmp.$$"
CITY_CODES_SORT_TMP="${CITY_CODES}.sort.$$"
CACHE_PROV_FILE="$CACHE_DIR/cache_provider.txt"
CACHE_PROV_TMP="${CACHE_PROV_FILE}.tmp.$$"

_BC_LOCK_HELD=0
cleanup_cache_tmp() {
    rm -f "$CACHE_DIR/names.txt" "$CACHE_DIR/codes.txt" "$JSON_TMP" "$COUNTRY_RAW_TMP" "$COUNTRY_SORT_TMP" "$CITIES_BY_CC_TMP" "$CITY_CODES_TMP" "$CITY_CODES_SORT_TMP" "$CACHE_PROV_TMP" 2>/dev/null
    if [ "${_BC_LOCK_HELD:-0}" -eq 1 ]; then
        release_file_lock "build_cache" 2>/dev/null || true
        _BC_LOCK_HELD=0
    fi
}
trap cleanup_cache_tmp EXIT INT TERM HUP

FORCE_BUILD=0
PROV_ARG=""
for _arg in "$@"; do
    case "$_arg" in
        --force|-f) FORCE_BUILD=1 ;;
        *) [ -z "$PROV_ARG" ] && PROV_ARG="$_arg" ;;
    esac
done

ACTIVE_PROV_LC=$(printf '%s' "${PROV_ARG:-${PROVIDER:-nordvpn}}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
[ -z "$ACTIVE_PROV_LC" ] && ACTIVE_PROV_LC="nordvpn"
CACHE_PROV_CUR=""
if [ -f "$CACHE_PROV_FILE" ]; then
    CACHE_PROV_CUR=$(tr -d '\r\n ' < "$CACHE_PROV_FILE" 2>/dev/null | tr 'A-Z' 'a-z')
fi

# Metered WAN Saver: skip automatic background cache refresh unless --force, cache is empty, or provider changed
if [ "$FORCE_BUILD" -eq 0 ] && [ "$(get_config_value "METERED_WAN_SAVER" "0" 2>/dev/null)" = "1" ] && [ -s "$COUNTRY_MENU" ] && [ "$CACHE_PROV_CUR" = "$ACTIVE_PROV_LC" ]; then
    exit 0
fi

_bc_wait=0
[ "$FORCE_BUILD" -eq 1 ] && _bc_wait=15
if ! acquire_file_lock "build_cache" "$_bc_wait"; then
    [ "$FORCE_BUILD" -eq 1 ] && { echo "Cache builder is busy; please retry." >&2; exit 1; }
    exit 0
fi
_BC_LOCK_HELD=1

PROVIDER_SCRIPT=$(get_provider_script "$PROV_ARG")

# Prune relay caches belonging to inactive providers or stale country/group caches so /tmp RAM stays minimal
for _p in $(list_available_providers); do
    _pref=$(provider_cap "$_p" get_cache_prefix "${_p}_")
    case "$_pref" in ""|*/*|*"*"*|*"?"*) continue ;; esac
    if [ "$_p" = "$ACTIVE_PROV_LC" ]; then
        find "$CACHE_DIR" -maxdepth 1 -name "${_pref}servers_*.txt" -mtime +1 -exec rm -f {} \; 2>/dev/null
    else
        rm -f "${CACHE_DIR}/${_pref}"* 2>/dev/null
    fi
done
case "$ACTIVE_PROV_LC" in
    custom|manual|static)
        rm -f "$CACHE_DIR/countries.json" "$CACHE_DIR/countries_sorted.txt" "$CACHE_DIR/cities_by_cc.txt" "$CITY_CODES" "$CACHE_PROV_FILE" 2>/dev/null
        exit 0
        ;;
esac

# Download the master countries database to a temporary file first so an offline failure never wipes an existing cache
_bc_downloaded=0
if sh "$PROVIDER_SCRIPT" get_countries > "$JSON_TMP" 2>/dev/null && \
   [ -s "$JSON_TMP" ] && \
   grep -q '"cities":\[' "$JSON_TMP" 2>/dev/null && \
   grep -q '"dns_name":"' "$JSON_TMP" 2>/dev/null && \
   is_valid_json_file "$JSON_TMP"; then
    mv -f "$JSON_TMP" "$JSON_FILE" 2>/dev/null && _bc_downloaded=1
else
    rm -f "$JSON_TMP" 2>/dev/null
fi

# Legacy cache migration fallback (NordVPN only)
if [ "$_bc_downloaded" -eq 0 ] && [ "$ACTIVE_PROV_LC" = "nordvpn" ] && [ ! -s "$JSON_FILE" ] && [ -s "/tmp/nord_cache/countries.json" ]; then
    cp "/tmp/nord_cache/countries.json" "$JSON_FILE" 2>/dev/null && _bc_downloaded=1
fi

_cfg_prov_lc=$(printf '%s' "${PROVIDER:-nordvpn}" | tr 'A-Z' 'a-z' | tr -cd 'a-z0-9_-')
[ -z "$_cfg_prov_lc" ] && _cfg_prov_lc="nordvpn"
_can_parse_existing=0
if [ "$_bc_downloaded" -eq 1 ]; then
    _can_parse_existing=1
elif [ -n "$CACHE_PROV_CUR" ] && [ "$CACHE_PROV_CUR" = "$ACTIVE_PROV_LC" ]; then
    _can_parse_existing=1
elif [ -z "$CACHE_PROV_CUR" ] && [ "$ACTIVE_PROV_LC" = "$_cfg_prov_lc" ]; then
    _can_parse_existing=1
fi

if [ "$_can_parse_existing" -eq 1 ] && [ -s "$JSON_FILE" ]; then
    rm -f "$COUNTRY_RAW_TMP" "$COUNTRY_SORT_TMP" "$CITIES_BY_CC_TMP" "$CITY_CODES_TMP" "$CITY_CODES_SORT_TMP" "$CACHE_PROV_TMP" 2>/dev/null
    # Single-pass parser: builds countries_sorted.txt, packed cities_by_cc.txt, and companion city_codes.txt
    awk -v cfile="$CITIES_BY_CC_TMP" -v cmenu="$COUNTRY_RAW_TMP" -v ccfile="$CITY_CODES_TMP" '
    {
        gsub(/\{"id":/, "\n{\"id\":")
        n = split($0, lines, "\n")
        curr_code = ""
        for (i = 1; i <= n; i++) {
            line = lines[i]
            if (line ~ /"cities":\[/) {
                c_name = ""; c_code = ""
                if (match(line, /"name":"[^"]+"/)) {
                    c_name = substr(line, RSTART, RLENGTH)
                    sub(/.*"name":"/, "", c_name)
                    sub(/".*/, "", c_name)
                }
                if (match(line, /"code":"[A-Za-z]+"/)) {
                    c_code = substr(line, RSTART, RLENGTH)
                    sub(/.*"code":"/, "", c_code)
                    sub(/".*/, "", c_code)
                }
                if (c_name != "" && c_code != "") {
                    curr_code = c_code
                    countries[c_code] = c_name
                }
            }
            if (curr_code != "" && match(line, /"dns_name":"[^"]+"/)) {
                city_str = substr(line, RSTART, RLENGTH)
                sub(/.*"dns_name":"/, "", city_str)
                sub(/".*/, "", city_str)
                if (cities[curr_code] == "") {
                    cities[curr_code] = city_str
                } else {
                    cities[curr_code] = cities[curr_code] " " city_str
                }
                if (line !~ /"cities":\[/) {
                    c_id = ""
                    if (match(line, /"city_code":"[^"]+"/)) {
                        c_id = substr(line, RSTART, RLENGTH)
                        sub(/.*"city_code":"/, "", c_id)
                        sub(/".*/, "", c_id)
                    } else if (match(line, /"id":"[^"]+"/)) {
                        c_id = substr(line, RSTART, RLENGTH)
                        sub(/.*"id":"/, "", c_id)
                        sub(/".*/, "", c_id)
                    }
                    if (c_id != "" && c_id ~ /^[A-Za-z0-9._-]+$/ && !(c_id ~ /^[0-9]+$/) && tolower(c_id) != tolower(city_str)) {
                        ckey = toupper(curr_code) "|" tolower(city_str) "|" tolower(c_id)
                        if (!seen_ccode[ckey]++) {
                            ccodes[++nc_codes] = ckey
                        }
                    }
                }
            }
        }
    }
    END {
        for (c in countries) {
            print countries[c] " [" c "]" >> cmenu
        }
        close(cmenu)
        for (c in cities) {
            nc = split(cities[c], clist, " ")
            delete seen_ct
            u = 0
            for (j = 1; j <= nc; j++) {
                ct = clist[j]
                if (ct == "") continue
                ctl = tolower(ct)
                if (!seen_ct[ctl]++) {
                    uniq[++u] = ct
                }
            }
            for (j = 2; j <= u; j++) {
                key_c = uniq[j]
                key_l = tolower(key_c)
                k = j - 1
                while (k >= 1 && tolower(uniq[k]) > key_l) {
                    uniq[k + 1] = uniq[k]
                    k--
                }
                uniq[k + 1] = key_c
            }
            sorted_c = ""
            for (j = 1; j <= u; j++) {
                sorted_c = (j == 1) ? uniq[j] : (sorted_c " " uniq[j])
            }
            if (sorted_c != "") {
                print toupper(c) "|" sorted_c >> cfile
            }
        }
        close(cfile)
        for (i = 1; i <= nc_codes; i++) {
            print ccodes[i] >> ccfile
        }
        close(ccfile)
    }' "$JSON_FILE"

    if [ -s "$CITIES_BY_CC_TMP" ]; then
        sort -u "$CITIES_BY_CC_TMP" > "${CITIES_BY_CC_TMP}.s" 2>/dev/null && mv -f "${CITIES_BY_CC_TMP}.s" "$CITIES_BY_CC_TMP" 2>/dev/null
        mv -f "$CITIES_BY_CC_TMP" "$CITIES_BY_CC" 2>/dev/null
        for f in "$CACHE_DIR"/cities_*.txt; do
            [ "$f" = "$CITIES_BY_CC" ] && continue
            rm -f "$f" 2>/dev/null
        done
    else
        rm -f "$CITIES_BY_CC_TMP" 2>/dev/null
    fi

    if [ -s "$CITY_CODES_TMP" ]; then
        sort -u "$CITY_CODES_TMP" > "$CITY_CODES_SORT_TMP" 2>/dev/null
        if [ -s "$CITY_CODES_SORT_TMP" ]; then
            mv -f "$CITY_CODES_SORT_TMP" "$CITY_CODES" 2>/dev/null
        else
            rm -f "$CITY_CODES_SORT_TMP" 2>/dev/null
        fi
        rm -f "$CITY_CODES_TMP" 2>/dev/null
    else
        rm -f "$CITY_CODES_TMP" "$CITY_CODES" 2>/dev/null
    fi

    if [ -s "$COUNTRY_RAW_TMP" ]; then
        sort -f -u "$COUNTRY_RAW_TMP" > "$COUNTRY_SORT_TMP"
        if [ -s "$COUNTRY_SORT_TMP" ]; then
            if mv -f "$COUNTRY_SORT_TMP" "$COUNTRY_MENU" && [ -s "$CITIES_BY_CC" ]; then
                printf '%s\n' "$ACTIVE_PROV_LC" > "$CACHE_PROV_TMP" && mv -f "$CACHE_PROV_TMP" "$CACHE_PROV_FILE" 2>/dev/null
            fi
        else
            rm -f "$COUNTRY_SORT_TMP" 2>/dev/null
        fi
        rm -f "$COUNTRY_RAW_TMP" 2>/dev/null
        exit 0
    fi
fi

net_diag=$(diagnose_network_health)
diag_desc=$(echo "$net_diag" | cut -d'|' -f2-)
display_error_banner \
    "Failed to Build Server & Country Location Cache" \
    "${diag_desc:-Provider API did not return countries database to $JSON_FILE}" \
    "Verify your router has active internet access (ping 1.1.1.1)." \
    "Ensure DNS is resolving via $(nav_hint diag) (Diagnostics)." \
    "Check available RAM in /tmp using 'df -h /tmp'."
exit 1
