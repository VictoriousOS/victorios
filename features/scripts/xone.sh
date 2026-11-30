#!/bin/sh
# Xbox Wireless Adapter and wired Xbox One / Series controllers: https://github.com/dlundqvist/xone
# (GPL-2.0; the maintained fork of medusalix/xone, which Bazzite ships).
FEATURE=xone
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=0.5.8
SHA256=f1905d5046ce79b94df0501045008203c4ae4ce6f43dbcf8bd04d7c944bf420e
URL=https://github.com/dlundqvist/xone/archive/refs/tags/v$VERSION.tar.gz
SRC=/usr/src/xone-$VERSION

case "$1" in
install)
    dkms_prereqs
    apt_install curl libarchive-tools
    if [ ! -f "$SRC/dkms.conf" ]; then
        fetch "$URL" "$SHA256" "$SRC"
        # What its install.sh does, for every kernel instead of only the running one.
        find "$SRC" -type f \( -name dkms.conf -o -name '*.c' \) -exec sed -i "s/#VERSION#/$VERSION/" {} +
    fi
    dkms add -m xone -v "$VERSION" 2>/dev/null || true
    dkms_install xone "$VERSION"
    # xone and xpad both claim Xbox One controllers, and mt76x2u the adapter.
    install -D -m 644 "$SRC/install/modprobe.conf" /etc/modprobe.d/xone-blacklist.conf
    # The adapter's firmware, from Microsoft's driver download (checksums in the script).
    (cd "$(mktemp -d)" && bash "$SRC/install/firmware.sh" --skip-disclaimer)
    ;;
remove)
    for m in xone_dongle xone_wired xone_gip_gamepad xone_gip_headset xone_gip_chatpad xone_gip; do
        modprobe -r "$m" 2>/dev/null || true
    done
    dkms remove -m xone -v "$VERSION" --all 2>/dev/null || true
    rm -rf "$SRC" /etc/modprobe.d/xone-blacklist.conf /lib/firmware/xone_dongle_*.bin
    ;;
status)
    dkms_has xone "$VERSION" && [ -f /etc/modprobe.d/xone-blacklist.conf ]
    ;;
*) exit 2 ;;
esac
