#!/bin/sh
# Xbox One / Series controllers over Bluetooth: https://github.com/atar-axis/xpadneo (GPL-3.0)
FEATURE=xpadneo
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=0.10.5
SHA256=084c1ef57b4567c54cb4e4c01c9ae47b180c59a001457ad1e0ed574fdd09b59b
URL=https://github.com/atar-axis/xpadneo/archive/refs/tags/v$VERSION.tar.gz
DKMS_VERSION=v$VERSION          # the version file in the release says "v0.10.5"

case "$1" in
install)
    dkms_prereqs
    src=$(mktemp -d)
    fetch "$URL" "$SHA256" "$src"
    # Its Makefile copies the source to /usr/src, installs the udev rules and modprobe
    # options, and registers the module with DKMS. (No udevd to reload in the installer's
    # chroot; the rules apply from the next boot, or when the device is next plugged in.)
    if ! dkms status -m hid-xpadneo -v "$DKMS_VERSION" | grep -q .; then
        make -C "$src" -s UDEVADM=true install
    fi
    udevadm control --reload 2>/dev/null || true
    dkms_install hid-xpadneo "$DKMS_VERSION"
    rm -rf "$src"
    ;;
remove)
    modprobe -r hid_xpadneo 2>/dev/null || true
    dkms remove -m hid-xpadneo -v "$DKMS_VERSION" --all 2>/dev/null || true
    rm -rf "/usr/src/hid-xpadneo-$DKMS_VERSION" /etc/modprobe.d/xpadneo.conf \
        /etc/udev/rules.d/60-xpadneo.rules /etc/udev/rules.d/70-xpadneo-disable-hidraw.rules \
        /usr/share/doc/xpadneo
    ;;
status)
    dkms_has hid-xpadneo "$DKMS_VERSION"
    ;;
*) exit 2 ;;
esac
