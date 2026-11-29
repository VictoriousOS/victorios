#!/bin/sh
# Flathub as a system-wide Flatpak remote, so Discover can install Flatpak apps out of the box.
HOOK=flathub
. "$VICTORIOS_SRC/hooks/lib.sh"

flatpak remote-add --system --if-not-exists flathub "$FLATHUB_URL"
log "flathub added"
