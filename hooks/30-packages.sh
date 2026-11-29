#!/bin/sh
# Install config/packages.add and purge config/packages.remove. Firefox and Thunderbird
# come from the pinned Mozilla sources; --allow-downgrades is needed because Ubuntu's
# snap wrappers carry an epoch ("1:1snap1") that sorts above Mozilla's versions.
HOOK=packages
. "$VICTORIOS_SRC/hooks/lib.sh"

add=$(pkglist packages.add)
remove=$(pkglist packages.remove)

if [ -n "$remove" ]; then
    log "purging: $(echo "$remove" | tr '\n' ' ')"
    # shellcheck disable=SC2086
    apt-get purge -y -qq $remove
fi

log "installing: $(echo "$add" | tr '\n' ' ')"
# shellcheck disable=SC2086
apt-get install -y -qq --allow-downgrades $add

# Local packages (e.g. the VictoriOS Start Menu and UAC setup packages) dropped into packages/.
set -- "$VICTORIOS_SRC"/packages/*.deb
if [ -e "$1" ]; then
    log "installing local packages: $*"
    apt-get install -y -qq "$@"
fi

apt-get autoremove -y -qq
