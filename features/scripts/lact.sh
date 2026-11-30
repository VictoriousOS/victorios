#!/bin/sh
# LACT's settings are applied by its system daemon.
FEATURE=lact
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"

case "$1" in
install)
    systemctl enable lactd.service
    if [ -d /run/systemd/system ]; then systemctl start lactd.service || true; fi
    ;;
remove) systemctl disable --now lactd.service 2>/dev/null || true ;;
status) systemctl -q is-enabled lactd.service 2>/dev/null ;;
*) exit 2 ;;
esac
