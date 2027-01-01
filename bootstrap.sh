#!/bin/sh
# ==============================================================================
# WGOPilot™ One-Line SSH Bootstrap Installer (for OpenWrt® 21.02 - 25.12+)
# Copyright (c) 2026 Popeye-D-Sailor. All rights reserved.
#
# Usage (One-Line SSH Install):
#   sh -c "$(uclient-fetch -qO- https://raw.githubusercontent.com/Popeye-D-Sailor/wgopilot/main/bootstrap.sh)"
# Or with offline archive staged in /tmp/wgopilot.tar.gz:
#   sh bootstrap.sh --archive /tmp/wgopilot.tar.gz
# ==============================================================================

REPO_TARBALL_URL="${WGOPILOT_TARBALL_URL:-https://github.com/Popeye-D-Sailor/wgopilot/archive/refs/heads/main.tar.gz}"
STAGE_DIR="/tmp/wgopilot-bootstrap-$$"
LOCAL_ARCHIVE="${WGOPILOT_LOCAL_ARCHIVE:-}"
PASSTHROUGH_ARGS=""

while [ $# -gt 0 ]; do
    case "$1" in
        --archive|-a)
            if [ -z "${2:-}" ]; then
                echo "❌ --archive requires a file path."
                exit 1
            fi
            shift
            LOCAL_ARCHIVE="$1"
            ;;
        *)
            PASSTHROUGH_ARGS="${PASSTHROUGH_ARGS} $1"
            ;;
    esac
    shift
done

cleanup_bootstrap() {
    rm -rf "$STAGE_DIR" 2>/dev/null || true
}
trap 'cleanup_bootstrap' EXIT
trap 'cleanup_bootstrap; trap - EXIT; exit 130' INT
trap 'cleanup_bootstrap; trap - EXIT; exit 143' TERM

echo "=========================================="
echo "   ✈️  WGOPilot™ Bootstrap Installer ✈️   "
echo "=========================================="

if [ ! -f /etc/openwrt_release ] && [ ! -f /etc/os-release ]; then
    echo "⚠️ Warning: /etc/openwrt_release not detected."
fi

mkdir -p "$STAGE_DIR" || {
    echo "❌ Failed to create temporary staging folder in /tmp."
    exit 1
}

TAR_PATH="${STAGE_DIR}/wgopilot.tar.gz"

if [ -n "$LOCAL_ARCHIVE" ]; then
    if [ ! -f "$LOCAL_ARCHIVE" ]; then
        echo "❌ Specified local archive not found: ${LOCAL_ARCHIVE}"
        exit 1
    fi
    echo "📦 Using local archive: ${LOCAL_ARCHIVE}"
    cp "$LOCAL_ARCHIVE" "$TAR_PATH" || exit 1
else
    echo "🌐 Downloading WGOPilot™ release archive to /tmp (RAM)..."
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --connect-timeout 15 --max-time 60 "$REPO_TARBALL_URL" -o "$TAR_PATH" 2>/dev/null || rm -f "$TAR_PATH" 2>/dev/null
    fi
    if [ ! -s "$TAR_PATH" ] && command -v uclient-fetch >/dev/null 2>&1; then
        uclient-fetch -qO "$TAR_PATH" "$REPO_TARBALL_URL" 2>/dev/null || rm -f "$TAR_PATH" 2>/dev/null
    fi
    if [ ! -s "$TAR_PATH" ] && command -v wget >/dev/null 2>&1; then
        wget -qO "$TAR_PATH" "$REPO_TARBALL_URL" 2>/dev/null || rm -f "$TAR_PATH" 2>/dev/null
    fi
    if [ ! -s "$TAR_PATH" ] && ! command -v curl >/dev/null 2>&1 && ! command -v uclient-fetch >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
        echo "❌ No HTTP downloader found (curl, uclient-fetch, or wget)."
        exit 1
    fi
fi

if [ ! -s "$TAR_PATH" ]; then
    echo "❌ Failed to download or locate WGOPilot™ archive."
    exit 1
fi

echo "📂 Extracting installer in /tmp..."
tar -xzf "$TAR_PATH" -C "$STAGE_DIR" 2>/dev/null || {
    echo "❌ Archive extraction failed."
    exit 1
}
rm -f "$TAR_PATH" 2>/dev/null

EXTRACTED_ROOT=""
if [ -f "${STAGE_DIR}/install.sh" ]; then
    EXTRACTED_ROOT="$STAGE_DIR"
else
    for d in "${STAGE_DIR}"/*; do
        if [ -d "$d" ] && [ -f "${d}/install.sh" ]; then
            EXTRACTED_ROOT="$d"
            break
        fi
    done
fi

if [ -z "$EXTRACTED_ROOT" ] || [ ! -f "${EXTRACTED_ROOT}/install.sh" ]; then
    echo "❌ Could not locate install.sh inside archive."
    exit 1
fi

chmod +x "${EXTRACTED_ROOT}/install.sh" "${EXTRACTED_ROOT}/bin/"*.sh 2>/dev/null || true

# Attach interactive terminal (/dev/tty) when piped via sh -c "$(uclient-fetch ...)"
if [ -t 0 ]; then
    # shellcheck disable=SC2086
    sh "${EXTRACTED_ROOT}/install.sh" $PASSTHROUGH_ARGS
elif [ -c /dev/tty ] && (: </dev/tty) 2>/dev/null; then
    # shellcheck disable=SC2086
    sh "${EXTRACTED_ROOT}/install.sh" $PASSTHROUGH_ARGS </dev/tty
else
    # shellcheck disable=SC2086
    sh "${EXTRACTED_ROOT}/install.sh" --batch $PASSTHROUGH_ARGS
fi
