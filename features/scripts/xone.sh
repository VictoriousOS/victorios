#!/bin/sh
# Xbox Wireless Adapter and wired Xbox One / Series controllers: https://github.com/dlundqvist/xone
# (GPL-2.0; the maintained fork of medusalix/xone, which Bazzite ships). xone has to keep
# the stock xpad driver away from Xbox One controllers, so like Bazzite it comes with
# xpad-noone (https://github.com/forkymcforkface/xpad-noone): xpad without Xbox One support,
# which keeps original Xbox and Xbox 360 controllers working.
FEATURE=xone
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=0.5.8
SHA256=f1905d5046ce79b94df0501045008203c4ae4ce6f43dbcf8bd04d7c944bf420e
URL=https://github.com/dlundqvist/xone/archive/refs/tags/v$VERSION.tar.gz
SRC=/usr/src/xone-$VERSION
NOONE_COMMIT=bc5faaaa72e01129fd10cbb42e8a996d46d2fa8a
NOONE_SHA256=e6ec1ace74fa278a3a77cc1bfa80c673d048a209cdb692d90e75c902caffdcf3
NOONE_URL=https://codeload.github.com/forkymcforkface/xpad-noone/tar.gz/$NOONE_COMMIT
NOONE_VERSION=1.0               # what its dkms.conf calls itself
NOONE_SRC=/usr/src/xpad-noone-$NOONE_VERSION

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
    # xpad-noone takes over the older controllers from the blacklisted xpad.
    [ -f "$NOONE_SRC/dkms.conf" ] || fetch "$NOONE_URL" "$NOONE_SHA256" "$NOONE_SRC"
    dkms add -m xpad-noone -v "$NOONE_VERSION" 2>/dev/null || true
    dkms_install xpad-noone "$NOONE_VERSION"
    echo xpad-noone > /etc/modules-load.d/xpad-noone.conf
    # The adapter's firmware, from Microsoft's driver download (checksums in the script).
    (cd "$(mktemp -d)" && bash "$SRC/install/firmware.sh" --skip-disclaimer)
    ;;
remove)
    for m in xone_dongle xone_wired xone_gip_gamepad xone_gip_headset xone_gip_chatpad xone_gip xpad_noone; do
        modprobe -r "$m" 2>/dev/null || true
    done
    dkms remove -m xone -v "$VERSION" --all 2>/dev/null || true
    dkms remove -m xpad-noone -v "$NOONE_VERSION" --all 2>/dev/null || true
    rm -rf "$SRC" "$NOONE_SRC" /etc/modprobe.d/xone-blacklist.conf /etc/modules-load.d/xpad-noone.conf \
        /lib/firmware/xone_dongle_*.bin
    ;;
status)
    dkms_has xone "$VERSION" && dkms_has xpad-noone "$NOONE_VERSION" && [ -f /etc/modprobe.d/xone-blacklist.conf ]
    ;;
*) exit 2 ;;
esac
