#!/bin/sh
# NVIDIA's open kernel modules instead of the closed ones, for the same driver version.
# Turning it off installs the closed modules of that version again.
FEATURE=nvidia-open
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"

# The NVIDIA driver version that is installed, or else the one ubuntu-drivers recommends.
version() {
    v=$(dpkg-query -W -f '${binary:Package} ${Status}\n' 'nvidia-driver-[0-9]*' 2>/dev/null \
        | awk '/ok installed/ { print $1 }' | sed -n 's/^nvidia-driver-\([0-9]*\).*/\1/p' | sort -n | tail -1)
    if [ -z "$v" ]; then
        v=$(ubuntu-drivers list 2>/dev/null | sed -n 's/^nvidia-driver-\([0-9]*\).*/\1/p' | sort -n | tail -1)
    fi
    [ -n "$v" ] || die "no NVIDIA driver for this computer"
    echo "$v"
}

case "$1" in
install)
    apt-get update -q
    v=$(version)
    log "switching to nvidia-driver-$v-open"
    apt_install "nvidia-driver-$v-open"
    ;;
remove)
    apt-get update -q
    v=$(version)
    log "switching back to nvidia-driver-$v"
    apt_install "nvidia-driver-$v"
    ;;
status)
    dpkg-query -W -f '${Status}\n' 'nvidia-driver-*-open' 2>/dev/null | grep -q 'ok installed'
    ;;
*) exit 2 ;;
esac
