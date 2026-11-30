#!/bin/sh
# Sunshine's .deb ships a user service; start it for everyone at logon.
FEATURE=sunshine
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
UNIT=app-dev.lizardbyte.app.Sunshine.service

case "$1" in
install) systemctl --global enable "$UNIT" ;;
remove) systemctl --global disable "$UNIT" 2>/dev/null || true ;;
status) systemctl --global -q is-enabled "$UNIT" 2>/dev/null ;;
*) exit 2 ;;
esac
