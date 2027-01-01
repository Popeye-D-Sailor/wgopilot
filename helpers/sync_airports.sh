#!/bin/sh
# ==============================================================================
# Helper: Multi-Source Airport Code Database Synchronizer
# ==============================================================================

HELPERS_DIR=$(cd "$(dirname "$0")" && pwd)
[ -f "${HELPERS_DIR}/common.sh" ] && . "${HELPERS_DIR}/common.sh"
CACHE_JSON="${CACHE_DIR}/countries.json"
LOG_FILE="/tmp/airport_sync.log"

echo "[$(date '+%Y-%m-%d %H:%M:%S')] Starting Airport Code Database Sync..." | tee "$LOG_FILE"

TMP_DAT="/tmp/airports_raw.$$.dat"
TMP_AIRPORTS="${AIRPORTS_FILE}.tmp.$$"
TMP_SORTED="${AIRPORTS_FILE}.sorted.$$"
AIRPORTS_LOCK_HELD=0

cleanup_airports_tmp() {
    [ "$AIRPORTS_LOCK_HELD" -eq 1 ] && release_file_lock "airports" 2>/dev/null || true
    rm -f "$TMP_DAT" "$TMP_AIRPORTS" "$TMP_SORTED" 2>/dev/null
}
trap cleanup_airports_tmp EXIT INT TERM

rm -f "$TMP_DAT"

# ------------------------------------------------------------------------------
# 3-Tier Public Mirror Fallback Architecture
# ------------------------------------------------------------------------------
# Tier 1: GitHub Raw (Official OpenFlights repository)
# Tier 2: jsDelivr Global CDN (Multi-CDN edge cached: Cloudflare + Fastly)
# Tier 3: Secondary jsDelivr CDN Edge Mirror (Independent dataset)
# Tier 4: Local bedrock file (helpers/airports.txt) preserved if all remote fail
# ------------------------------------------------------------------------------

DOWNLOADED_SRC=""

for src_entry in \
    "https://raw.githubusercontent.com/jpatokal/openflights/master/data/airports.dat|GitHub Raw (OpenFlights)" \
    "https://cdn.jsdelivr.net/gh/jpatokal/openflights@master/data/airports.dat|jsDelivr Global CDN Mirror" \
    "https://cdn.jsdelivr.net/gh/ram-nadella/airport-codes@master/airports.dat|Secondary CDN Edge Mirror"; do

    src_url=$(echo "$src_entry" | cut -d'|' -f1)
    src_label=$(echo "$src_entry" | cut -d'|' -f2)

    echo "  [+] Querying ${src_label}..." | tee -a "$LOG_FILE"
    rm -f "$TMP_DAT"
    if http_download "$src_url" "$TMP_DAT" 12 && [ -s "$TMP_DAT" ]; then
        DOWNLOADED_SRC="$src_label"
        echo "  ✓ Downloaded from ${src_label}." | tee -a "$LOG_FILE"
        break
    fi
    echo "  ⚠️ ${src_label} failed or timed out." | tee -a "$LOG_FILE"
done

if [ -z "$DOWNLOADED_SRC" ] || [ ! -s "$TMP_DAT" ]; then
    echo "  ⚠️ All 3 remote sources unreachable." | tee -a "$LOG_FILE"
    echo "  ✓ Bedrock fallback: Preserving local database (${AIRPORTS_FILE})." | tee -a "$LOG_FILE"
    if [ "$1" = "--interactive" ] || [ -t 1 ]; then
        display_error_banner \
            "Airport Sync Sources Unreachable" \
            "Could not reach GitHub or jsDelivr CDN mirrors." \
            "Your existing airport dictionary (${AIRPORTS_FILE}) remains 100% intact and functional." \
            "wgopilot will continue operating normally with local mappings."
        pause "Press Enter to return..."
    fi
    exit 0
fi

echo "  [+] Processing entries ($(wc -l < "$TMP_DAT" | tr -d ' ') total)..." | tee -a "$LOG_FILE"

if ! acquire_file_lock "airports" 5; then
    echo "  ❌ Airports database is locked by another process; skipping update." | tee -a "$LOG_FILE"
    rm -f "$TMP_AIRPORTS" "$TMP_DAT"
    exit 1
fi
AIRPORTS_LOCK_HELD=1

[ ! -f "$AIRPORTS_FILE" ] && touch "$AIRPORTS_FILE"
cp "$AIRPORTS_FILE" "/tmp/airports.txt.bak.$$" 2>/dev/null && mv -f "/tmp/airports.txt.bak.$$" "/tmp/airports.txt.bak" 2>/dev/null || rm -f "/tmp/airports.txt.bak.$$" 2>/dev/null

if [ -s "$CACHE_JSON" ]; then
    awk -v dat="$TMP_DAT" -v cur="$AIRPORTS_FILE" '
    BEGIN {
        while ((getline line < cur) > 0) {
            gsub(/\r/, "", line)
            if (line ~ /=/) {
                split(line, a, "=")
                k = tolower(a[1])
                v = tolower(a[2])
                if (length(v) == 3) {
                    if (existing[k] == "") existing[k] = v
                    pairs[k "=" v] = 1
                }
            }
        }
        close(cur)

        while ((getline line < dat) > 0) {
            n = split(line, parts, "\"")
            if (n >= 8) {
                c_name = tolower(parts[4])
                c_code = tolower(parts[8])
                if (length(c_code) == 3 && c_code != "\\n") {
                    gsub(/ /, "-", c_name)
                    if (openflights[c_name] == "") {
                        openflights[c_name] = c_code
                    }
                }
            }
        }
        close(dat)
    }
    {
        gsub(/\{"id":/, "\n{\"id\":")
        cnt = split($0, lns, "\n")
        curr_cc = ""
        for (i = 1; i <= cnt; i++) {
            ln = lns[i]
            if (match(ln, /"code":"[A-Za-z]+"/)) {
                c_str = substr(ln, RSTART, RLENGTH)
                sub(/.*"code":"/, "", c_str)
                sub(/".*/, "", c_str)
                curr_cc = tolower(c_str)
            }
            if (curr_cc != "" && match(ln, /"dns_name":"[^"]+"/)) {
                d_str = substr(ln, RSTART, RLENGTH)
                sub(/.*"dns_name":"/, "", d_str)
                sub(/".*/, "", d_str)
                key = tolower(d_str) ":" curr_cc
                if (existing[key] == "" && openflights[tolower(d_str)] != "") {
                    existing[key] = openflights[tolower(d_str)]
                    pairs[key "=" existing[key]] = 1
                }
            }
        }
    }
    END {
        for (p in pairs) {
            print p
        }
    }' "$CACHE_JSON" > "$TMP_AIRPORTS"
else
    awk -v dat="$TMP_DAT" -v cur="$AIRPORTS_FILE" -v cdir="${CACHE_DIR:-/tmp/wgopilot_cache}" '
    BEGIN {
        while ((getline line < cur) > 0) {
            gsub(/\r/, "", line)
            if (line ~ /=/) {
                split(line, a, "=")
                k = tolower(a[1])
                v = tolower(a[2])
                if (length(v) == 3) {
                    if (existing[k] == "") existing[k] = v
                    pairs[k "=" v] = 1
                }
                split(k, kp, ":")
                if (kp[1] != "") known_cities[kp[1]] = kp[2]
            }
        }
        close(cur)

        cfile = cdir "/cities_by_cc.txt"
        while ((getline line < cfile) > 0) {
            split(line, cp, "|")
            cc = tolower(cp[1])
            n_c = split(cp[2], clist, " ")
            for (j = 1; j <= n_c; j++) {
                ct = tolower(clist[j])
                if (ct != "" && cc != "") known_cities[ct] = cc
            }
        }
        close(cfile)

        while ((getline line < dat) > 0) {
            n = split(line, parts, "\"")
            if (n >= 8) {
                c_name = tolower(parts[4])
                c_code = tolower(parts[8])
                if (length(c_code) == 3 && c_code != "\\n") {
                    gsub(/ /, "-", c_name)
                    if (openflights[c_name] == "") {
                        openflights[c_name] = c_code
                    }
                }
            }
        }
        close(dat)

        for (ct in known_cities) {
            cc = known_cities[ct]
            key = (cc != "") ? (ct ":" cc) : ct
            if (existing[key] == "" && openflights[ct] != "") {
                existing[key] = openflights[ct]
                pairs[key "=" existing[key]] = 1
            }
        }
        for (p in pairs) {
            print p
        }
    }' </dev/null > "$TMP_AIRPORTS"
fi

if [ -s "$TMP_AIRPORTS" ]; then
    sort "$TMP_AIRPORTS" > "$TMP_SORTED" 2>/dev/null && [ -s "$TMP_SORTED" ] && chmod 644 "$TMP_SORTED" 2>/dev/null && mv -f "$TMP_SORTED" "$AIRPORTS_FILE" 2>/dev/null || rm -f "$TMP_SORTED" 2>/dev/null
    rm -f "$TMP_AIRPORTS"
fi
release_file_lock "airports"
AIRPORTS_LOCK_HELD=0

rm -f "$TMP_DAT"
TOTAL_COUNT=$(grep -c '=' "$AIRPORTS_FILE" 2>/dev/null || echo 0)
echo "✓ Airport dictionary sync complete via ${DOWNLOADED_SRC}." | tee -a "$LOG_FILE"
echo "✓ Total active airport mappings: ${TOTAL_COUNT}" | tee -a "$LOG_FILE"

trim_log_file "$LOG_FILE" 100 100

if [ "$1" = "--interactive" ] || [ -t 1 ]; then
    echo ""
    hr
    echo "       ✈️  AIRPORT SYNC COMPLETE          "
    hr
    echo " Source  : ${DOWNLOADED_SRC}"
    echo " Mappings: ${TOTAL_COUNT} cities active"
    echo " Fallback: /tmp/airports.txt.bak"
    hr
    pause "Press Enter to continue..."
fi
