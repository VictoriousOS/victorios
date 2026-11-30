#!/bin/sh
# Waydroid's Android image with Google Play (GAPPS), and "Register Google Play" in the
# Start menu: Google only lets uncertified devices use Play after registering their ID.
FEATURE=google-play
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
CFG=/var/lib/waydroid/waydroid.cfg
HELPER=/usr/bin/victorios-register-google-play
DESKTOP=/usr/share/applications/victorios-register-google-play.desktop
HERE=$(dirname "$0")

case "$1" in
install)
    command -v waydroid >/dev/null || die "Waydroid isn't installed"
    waydroid session stop >/dev/null 2>&1 || true
    waydroid init -s GAPPS -f
    install -m 755 "$HERE/files/victorios-register-google-play" "$HELPER"
    install -m 644 "$HERE/files/victorios-register-google-play.desktop" "$DESKTOP"
    ;;
remove)
    waydroid session stop >/dev/null 2>&1 || true
    # back to the plain Android image the next time Waydroid starts
    rm -rf /var/lib/waydroid/images /var/lib/waydroid/rootfs "$CFG" "$HELPER" "$DESKTOP"
    ;;
status) [ -f "$CFG" ] && grep -qi gapps "$CFG" && [ -x "$HELPER" ] ;;
*) exit 2 ;;
esac
