#!/bin/sh
# Wine: Windows programs (.exe, .msi, .bat, .lnk) run when they're opened, like on Windows.
# - Wine's own .desktop file (Debian ships it only as an example) is their default app
#   (/etc/xdg/mimeapps.list names victorios-wine.desktop).
# - xdg-open hands them to it. On Plasma, xdg-open goes to KDE's kde-open, which refuses to
#   launch any program ("For security reasons, launching executables is not allowed in this
#   context"), so Winnux Explorer, browsers' "Open" and everything else that uses xdg-open
#   couldn't run them. A wrapper (dpkg-divert) opens local Windows programs through GIO,
#   which starts their default app; everything else goes to the real xdg-open untouched.
# - Dolphin and the Plasma desktop do open them in their default app, but ask "Execute?"
#   first every time; /etc/xdg/kiorc's behaviourOnLaunch=execute runs them straight away,
#   like Windows (only programs marked executable: downloads still get KIO's warning).
# - Wine Mono (.NET) and Wine Gecko (HTML) are installed where Wine looks for them, so the
#   first program doesn't stop to ask to download them.
FEATURE=wine
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
HERE=$(dirname "$0")
DESKTOP=/usr/share/applications/victorios-wine.desktop
OPEN=/usr/bin/xdg-open
REAL=/usr/bin/xdg-open.real
SHARE=/usr/share/wine
# What Wine 10.0 asks for (dlls/appwiz.cpl/addons.c, dlls/mscoree)
ADDONS="
mono wine-mono-9.4.0-x86.msi https://dl.winehq.org/wine/wine-mono/9.4.0/wine-mono-9.4.0-x86.msi cf6173ae94b79e9de13d9a74cdb2560a886fc3d271f9489acb1cfdbd961cacb2
gecko wine-gecko-2.47.4-x86.msi https://dl.winehq.org/wine/wine-gecko/2.47.4/wine-gecko-2.47.4-x86.msi 26cecc47706b091908f7f814bddb074c61beb8063318e9efc5a7f789857793d6
gecko wine-gecko-2.47.4-x86_64.msi https://dl.winehq.org/wine/wine-gecko/2.47.4/wine-gecko-2.47.4-x86_64.msi e590b7d988a32d6aa4cf1d8aa3aa3d33766fdd4cf4c89c2dcc2095ecb28d066f
"

addons() {
    echo "$ADDONS" | while read -r dir file url sum; do
        [ -n "$dir" ] || continue
        "$@" "$dir" "$file" "$url" "$sum" || exit 1      # (the loop's own subshell)
    done
}

get_addon() {
    [ -f "$SHARE/$1/$2" ] && echo "$4  $SHARE/$1/$2" | sha256sum -c --quiet - 2>/dev/null && return 0
    log "downloading $2"
    mkdir -p "$SHARE/$1"
    tmp=$(mktemp)
    curl -fsSL "$3" -o "$tmp" || { rm -f "$tmp"; die "download failed: $3"; }
    echo "$4  $tmp" | sha256sum -c --quiet - || { rm -f "$tmp"; die "checksum mismatch: $3"; }
    install -m 644 "$tmp" "$SHARE/$1/$2"
    rm -f "$tmp"
}

drop_addon() { rm -f "$SHARE/$1/$2"; rmdir "$SHARE/$1" 2>/dev/null || true; }
has_addon() { [ -f "$SHARE/$1/$2" ]; }

diverted() { dpkg-divert --list "$OPEN" 2>/dev/null | grep -q "$REAL"; }

KIORC=/etc/xdg/kiorc
MIMEAPPS=/etc/xdg/mimeapps.list
TYPES="application/x-ms-dos-executable application/x-msdownload application/x-msi application/x-ms-shortcut application/x-bat application/vnd.microsoft.portable-executable"

settings() {
    # Dolphin and the desktop run programs when opened, without asking first
    ini "$KIORC" "Executable scripts" "$1" behaviourOnLaunch=execute
    # Windows programs open in Wine (Bottles also offers to; Wine is the default)
    # shellcheck disable=SC2046
    ini "$MIMEAPPS" "Default Applications" "$1" $(for t in $TYPES; do echo "$t=victorios-wine.desktop;"; done)
}

case "$1" in
install)
    addons get_addon
    install -m 644 "$HERE/files/victorios-wine.desktop" "$DESKTOP"
    if ! diverted; then
        dpkg-divert --local --rename --add --divert "$REAL" "$OPEN"
    fi
    install -m 755 "$HERE/files/victorios-xdg-open" "$OPEN"
    settings on
    update-desktop-database -q /usr/share/applications 2>/dev/null || true
    ;;
remove)
    if diverted; then
        rm -f "$OPEN"
        dpkg-divert --local --rename --remove "$OPEN"
    fi
    rm -f "$DESKTOP"
    settings off
    addons drop_addon
    update-desktop-database -q /usr/share/applications 2>/dev/null || true
    ;;
status)
    [ -f "$DESKTOP" ] && diverted && grep -qx "behaviourOnLaunch=execute" "$KIORC" 2>/dev/null \
        && grep -q "=victorios-wine.desktop;" "$MIMEAPPS" \
        && addons has_addon
    ;;
*) exit 2 ;;
esac
