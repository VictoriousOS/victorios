#!/bin/sh
# Drop apt's caches. /tmp is emptied by build.sh after it has unmounted everything,
# never from in here, where the repo and other host paths may be mounted.
HOOK=cleanup
. "$VICTORIOS_SRC/hooks/lib.sh"

apt-get clean
rm -rf /var/lib/apt/lists/*
log "done"
