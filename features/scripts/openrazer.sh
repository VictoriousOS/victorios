#!/bin/sh
# OpenRazer's daemon only talks to people in the plugdev group.
FEATURE=openrazer
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"

case "$1" in
install) for u in $(human_users); do usermod -aG plugdev "$u"; done ;;
remove) : ;;          # plugdev is Ubuntu's own group; leave people in it
status) getent group plugdev >/dev/null ;;
*) exit 2 ;;
esac
