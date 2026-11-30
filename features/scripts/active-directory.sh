#!/bin/sh
# Active Directory: home folders for domain accounts on first logon (pam_mkhomedir), and
# "Join a domain" in the Start menu. Group Policy is applied by adsys once joined.
FEATURE=active-directory
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
HERE=$(dirname "$0")
HELPER=/usr/bin/victorios-join-domain
DESKTOP=/usr/share/applications/victorios-join-domain.desktop

case "$1" in
install)
    pam-auth-update --enable mkhomedir
    install -m 755 "$HERE/files/victorios-join-domain" "$HELPER"
    install -m 644 "$HERE/files/victorios-join-domain.desktop" "$DESKTOP"
    ;;
remove)
    pam-auth-update --disable mkhomedir || true
    rm -f "$HELPER" "$DESKTOP"
    ;;
status) [ -x "$HELPER" ] ;;
*) exit 2 ;;
esac
