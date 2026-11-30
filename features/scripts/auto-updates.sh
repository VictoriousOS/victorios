#!/bin/sh
# A daily `flatpak update` (victorios-flatpak-update.timer, shipped in the package).
FEATURE=auto-updates
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
TIMER=victorios-flatpak-update.timer

case "$1" in
install) systemctl enable "$TIMER" ;;
remove) systemctl disable "$TIMER" ;;
status) systemctl -q is-enabled "$TIMER" 2>/dev/null ;;
*) exit 2 ;;
esac
