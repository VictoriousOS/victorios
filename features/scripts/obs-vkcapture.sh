#!/bin/sh
# OBS game capture for games installed on the system (Steam, Lutris, Wine): obs-vkcapture's
# Vulkan layer and OpenGL capture library, built from a pinned release. The OBS side (the
# Game Capture source) is the Flathub plugin the feature installs with OBS.
# https://github.com/nowrep/obs-vkcapture (GPL-2.0)
FEATURE=obs-vkcapture
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
VERSION=1.5.6
SHA256=4f0eecd574cf4765bf8a4c5e09b7c764d1c4a9128e6c6fea99e2c6474c494fe0
URL=https://github.com/nowrep/obs-vkcapture/archive/refs/tags/v$VERSION.tar.gz
MANIFEST=$STATE/obs-vkcapture.files
BUILD_DEPS="cmake g++ pkg-config libvulkan-dev libgl-dev libegl-dev libgles-dev libx11-dev libx11-xcb-dev libxcb1-dev libwayland-dev wayland-protocols libdrm-dev"

case "$1" in
install)
    apt-get update -q
    new=""
    for p in $BUILD_DEPS; do
        dpkg-query -W -f '${Status}' "$p" 2>/dev/null | grep -q 'ok installed' || new="$new $p"
    done
    # shellcheck disable=SC2086
    apt_install $BUILD_DEPS
    src=$(mktemp -d)
    fetch "$URL" "$SHA256" "$src"
    cmake -S "$src" -B "$src/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr -DBUILD_PLUGIN=OFF
    cmake --build "$src/build" -j "$(nproc)"
    cmake --install "$src/build"
    mkdir -p "$STATE"
    cp "$src/build/install_manifest.txt" "$MANIFEST"
    rm -rf "$src"
    # the build tools are only needed for building: let autoremove take them later
    # shellcheck disable=SC2086
    [ -z "$new" ] || apt-mark auto $new >/dev/null
    ;;
remove)
    if [ -f "$MANIFEST" ]; then
        while read -r f; do rm -f "$f"; done < "$MANIFEST"
        rm -f "$MANIFEST"
    fi
    ;;
status)
    [ -f "$MANIFEST" ] && [ -x /usr/bin/obs-gamecapture ]
    ;;
*) exit 2 ;;
esac
