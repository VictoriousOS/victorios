#!/bin/sh
# Smart Video Wallpaper Reborn (https://github.com/luisbocanegra/plasma-smart-video-wallpaper-reborn,
# GPL-2.0+): the Plasma wallpaper plugin package its author publishes, pinned by SHA-256.
FEATURE=live-wallpapers
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=2.17.0
SHA256=25c13564016b495bc20949df0b798e7afd897945b7956a739a9c926b6f9cb9c0
URL=https://github.com/luisbocanegra/plasma-smart-video-wallpaper-reborn/releases/download/v$VERSION/plasma-smart-video-wallpaper-reborn-v$VERSION.tar.gz
DIR=/usr/share/plasma/wallpapers/luisbocanegra.smart.video.wallpaper.reborn

case "$1" in
install)
    tmp=$(mktemp)
    curl -fsSL "$URL" -o "$tmp" || die "download failed: $URL"
    echo "$SHA256  $tmp" | sha256sum -c --quiet - || { rm -f "$tmp"; die "checksum mismatch: $URL"; }
    rm -rf "$DIR"
    mkdir -p "$DIR"
    tar -xzf "$tmp" -C "$DIR"
    rm -f "$tmp"
    [ -f "$DIR/metadata.json" ] || die "unexpected package layout"
    ;;
remove) rm -rf "$DIR" ;;
status) [ -f "$DIR/metadata.json" ] ;;
*) exit 2 ;;
esac
