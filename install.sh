#!/bin/sh
# ==============================================================================
# WGOPilot™ Universal One-Command Installer (for OpenWrt® 21-25 / apk & opkg)
# ==============================================================================

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)

# Check for uninstall or help flags
case "$1" in
    --uninstall|-u)
        if [ -f "${SCRIPT_DIR}/helpers/uninstall_wizard.sh" ]; then
            exec sh "${SCRIPT_DIR}/helpers/uninstall_wizard.sh" "$@"
        elif [ -f "${SCRIPT_DIR}/bin/uninstall.sh" ]; then
            exec sh "${SCRIPT_DIR}/bin/uninstall.sh" "$@"
        elif [ -f "${SCRIPT_DIR}/uninstall.sh" ]; then
            exec sh "${SCRIPT_DIR}/uninstall.sh" "$@"
        elif [ -f /usr/share/wgopilot/helpers/uninstall_wizard.sh ]; then
            exec sh /usr/share/wgopilot/helpers/uninstall_wizard.sh "$@"
        elif [ -f /usr/share/wgopilot/uninstall.sh ]; then
            exec sh /usr/share/wgopilot/uninstall.sh "$@"
        else
            echo "Error: Could not locate WGOPilot uninstaller (helpers/uninstall_wizard.sh or bin/uninstall.sh)." >&2
            exit 1
        fi
        ;;
    --help|-h)
        echo "=========================================="
        echo "   ✈️ WGOPilot Universal Installer ✈️     "
        echo "=========================================="
        echo "Usage: ./install.sh [OPTIONS]"
        echo ""
        echo "Options:"
        echo "  (no args)       Pre-Flight check + Express (1) or Custom (2) install"
        echo "  --express|-e    Run Express Install with recommended defaults"
        echo "  --custom|-c     Run Custom Interactive Install"
        echo "  --batch|-y      Automated non-interactive installation"
        echo "  --uninstall|-u  Cleanly remove WGOPilot, restore router network & LuCI"
        echo "  --help|-h       Display this help message"
        echo "=========================================="
        exit 0
        ;;
esac

# Pre-install: ensure helper permissions (including censorship_shield.sh and i18n_manager.sh)
if [ -d "${SCRIPT_DIR}/helpers" ]; then
    chmod +x "${SCRIPT_DIR}/helpers/"*.sh 2>/dev/null || true
    chmod +x "${SCRIPT_DIR}/helpers/censorship_shield.sh" 2>/dev/null || true
fi

# Zero-bloat guarantee: raw i18n packs are never bulk-copied to router flash.
# Single active pack is fetched on-demand via helpers/i18n_manager.sh (0 KB flash in English).

if [ -f "${SCRIPT_DIR}/bin/setup.sh" ]; then
    exec sh "${SCRIPT_DIR}/bin/setup.sh" "$@"
elif [ -f "${SCRIPT_DIR}/setup.sh" ]; then
    exec sh "${SCRIPT_DIR}/setup.sh" "$@"
elif [ -f /usr/share/wgopilot/setup.sh ]; then
    exec sh /usr/share/wgopilot/setup.sh "$@"
else
    echo "Error: Could not locate WGOPilot setup script (bin/setup.sh or setup.sh)." >&2
    exit 1
fi
