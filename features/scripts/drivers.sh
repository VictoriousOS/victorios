#!/bin/sh
# Ubuntu's recommended proprietary drivers for this hardware (NVIDIA, Broadcom Wi-Fi, ...).
FEATURE=drivers
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
MARK=$STATE/drivers.done

case "$1" in
install)
    apt-get update -q
    apt_install ubuntu-drivers-common
    ubuntu-drivers list || true
    ubuntu-drivers install
    mkdir -p "$STATE"
    date > "$MARK"
    ;;
remove)
    die "drivers stay installed"
    ;;
status)
    [ -e "$MARK" ]
    ;;
*) exit 2 ;;
esac
