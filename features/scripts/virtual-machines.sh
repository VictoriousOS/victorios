#!/bin/sh
# Virtual Machine Manager needs people in the libvirt group (and kvm for acceleration).
FEATURE=virtual-machines
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"

case "$1" in
install)
    for u in $(human_users); do
        for g in libvirt kvm; do getent group "$g" >/dev/null && usermod -aG "$g" "$u"; done
    done
    ;;
remove) : ;;
status) getent group libvirt >/dev/null ;;
*) exit 2 ;;
esac
