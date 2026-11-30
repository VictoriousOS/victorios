#!/bin/sh
# OpenTabletDriver's daemon runs per person, as a user service, from logon.
FEATURE=opentabletdriver
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
UNIT=opentabletdriver.service

case "$1" in
install) systemctl --global enable "$UNIT" ;;
remove) systemctl --global disable "$UNIT" 2>/dev/null || true ;;
status) systemctl --global -q is-enabled "$UNIT" 2>/dev/null ;;
*) exit 2 ;;
esac
