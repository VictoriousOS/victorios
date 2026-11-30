#!/bin/sh
# WinBoat runs Windows in a Docker container with KVM: everyone may use both.
FEATURE=winboat
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"

case "$1" in
install)
    systemctl enable docker.service
    if [ -d /run/systemd/system ]; then systemctl start docker.service || true; fi
    for u in $(human_users); do
        for g in docker kvm; do getent group "$g" >/dev/null && usermod -aG "$g" "$u"; done
    done
    ;;
remove) : ;;       # docker.io itself is removed with the feature's packages
status) getent group docker >/dev/null ;;
*) exit 2 ;;
esac
