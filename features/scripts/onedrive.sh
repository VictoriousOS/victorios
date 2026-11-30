#!/bin/sh
# OneDriveGUI (https://github.com/bpozdena/OneDriveGUI, GPL-3.0): a window and tray icon for
# the onedrive client, as the AppImage its author publishes, pinned by SHA-256.
FEATURE=onedrive
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=2.4.0
SHA256=5333f152af5df7353b2497b068b95d5530448b33c67f52acda89cdbb6304d5f9
URL=https://github.com/bpozdena/OneDriveGUI/releases/download/v$VERSION/OneDriveGUI-$VERSION-x86_64.AppImage
DIR=/opt/onedrivegui
DESKTOP=/usr/share/applications/victorios-onedrivegui.desktop

case "$1" in
install)
    mkdir -p "$DIR"
    tmp=$(mktemp)
    curl -fsSL "$URL" -o "$tmp" || die "download failed: $URL"
    echo "$SHA256  $tmp" | sha256sum -c --quiet - || { rm -f "$tmp"; die "checksum mismatch: $URL"; }
    install -m 755 "$tmp" "$DIR/OneDriveGUI.AppImage"
    rm -f "$tmp"
    printf '%s\n' "[Desktop Entry]" "Type=Application" "Name=OneDrive" "GenericName=OneDrive sync" \
        "Comment=Sync folders with Microsoft OneDrive" "Exec=$DIR/OneDriveGUI.AppImage" \
        "Icon=folder-cloud" "Categories=Network;FileTransfer;" "Keywords=onedrive;microsoft;sync;cloud;" > "$DESKTOP"
    ;;
remove) rm -rf "$DIR" "$DESKTOP" ;;
status) [ -x "$DIR/OneDriveGUI.AppImage" ] && [ -f "$DESKTOP" ] ;;
*) exit 2 ;;
esac
