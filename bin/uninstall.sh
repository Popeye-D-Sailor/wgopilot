#!/bin/sh
INSTALL_DIR=$(cd "$(dirname "$0")" && pwd)
if [ ! -d "${INSTALL_DIR}/helpers" ] && [ -d "${INSTALL_DIR}/../helpers" ]; then
    INSTALL_DIR=$(cd "${INSTALL_DIR}/.." && pwd)
fi
[ ! -f "${INSTALL_DIR}/helpers/uninstall_wizard.sh" ] && [ -d "/usr/share/wgopilot/helpers" ] && INSTALL_DIR="/usr/share/wgopilot"
exec "${INSTALL_DIR}/helpers/uninstall_wizard.sh" "$@"

