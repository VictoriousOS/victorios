#!/bin/sh
# Preinstall Waterfox (Flathub) and make it the default browser, and point mail links at
# the Thunderbird .deb.
#
# Kubuntu's defaults live in /usr/share/kubuntu-default-settings/kf5-settings and name the
# Firefox and Thunderbird *snaps*. Plasma reads /etc/xdg first (kubuntu-settings-desktop's
# env.sh sets XDG_CONFIG_DIRS that way), so the files below win key by key and everything
# else in Kubuntu's files still applies.
HOOK=default-browser
. "$VICTORIOS_SRC/hooks/lib.sh"

app=$DEFAULT_BROWSER_FLATPAK
flatpak install --system -y --noninteractive flathub "$app"
log "installed $app"

for f in kdeglobals mimeapps.list; do
    if owner=$(dpkg -S "/etc/xdg/$f" 2>/dev/null); then
        echo "/etc/xdg/$f belongs to ${owner%%:*}; refusing to overwrite it" >&2
        exit 1
    fi
    install -D -m 0644 "$VICTORIOS_SRC/overlay/etc/xdg/$f" "/etc/xdg/$f"
done

# Programs that start "the browser" through Debian's alternative (x-www-browser).
update-alternatives --install /usr/bin/x-www-browser x-www-browser \
    "/var/lib/flatpak/exports/bin/$app" 300
update-alternatives --set x-www-browser "/var/lib/flatpak/exports/bin/$app"
log "default browser: $app"
