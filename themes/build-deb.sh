#!/bin/sh
# Build the victorios-themes package: sh themes/build-deb.sh [outdir]
# Everything the Themes page of the VictoriOS Hub (and System Settings) offers: the community
# Windows-style themes in config/themes.conf, downloaded at their pinned commits, checked
# against their SHA-256 and packaged unmodified, and the Victorious themes built from them
# (build.py). Updates reach installed systems from the VictoriOS apt repository.
# Needs network, curl, bash, python3 with PIL (python3-pil), gtk-update-icon-cache, dpkg-deb.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$HERE/..
# shellcheck source=SCRIPTDIR/../config/victorios.conf
. "$SRC/config/victorios.conf"
OUT=${1:-$SRC/dist}
VERSION=$VICTORIOS_VERSION
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PKG=$TMP/pkg
SHARE=$PKG/usr/share
work=$TMP/src
mkdir -p "$PKG" "$work"

# fetch NAME REPO COMMIT SHA256 -> unpacked in $work/NAME (REPO: GitHub owner/name, or
# opencode.net/owner/name)
fetch_theme() {
    case $2 in
    opencode.net/*) url="https://www.opencode.net/${2#opencode.net/}/-/archive/$3/${2##*/}-$3.tar.gz" ;;
    *) url="https://codeload.github.com/$2/tar.gz/$3" ;;
    esac
    curl -fsSL "$url" -o "$work/$1.tgz"
    echo "$4  $work/$1.tgz" | sha256sum -c --quiet - || { echo "$1: checksum mismatch" >&2; exit 1; }
    mkdir -p "$work/$1"
    tar -xzf "$work/$1.tgz" -C "$work/$1" --strip-components=1
}

# copy_all DEST SRC...: copy what exists
copy_all() {
    dest=$1; shift
    for src in "$@"; do
        [ -e "$src" ] || continue
        mkdir -p "$dest"
        cp -r "$src" "$dest/"
    done
}

install_kde() {   # the folders their install.sh copies, Plasma 6 versions
    d=$work/$1
    copy_all "$SHARE/aurorae/themes" "$d"/aurorae/*
    copy_all "$SHARE/color-schemes" "$d"/color-schemes/*.colors
    copy_all "$SHARE/Kvantum" "$d"/Kvantum/*
    copy_all "$SHARE/plasma/desktoptheme" "$d"/plasma/desktoptheme/*
    if [ -d "$d/plasma/look-and-feel/6.0" ]; then
        copy_all "$SHARE/plasma/look-and-feel" "$d"/plasma/look-and-feel/6.0/*
    else
        for lf in "$d"/plasma/look-and-feel/*/; do copy_all "$SHARE/plasma/look-and-feel" "${lf%/}"; done
    fi
    copy_all "$SHARE/wallpapers" "$d"/wallpaper/*
    for sddm in "$d"/sddm/6.0/*/ "$d"/sddm-*/6.0/*/; do
        if [ -d "$sddm" ]; then copy_all "$SHARE/sddm/themes" "${sddm%/}"; fi
    done
}

sources=
while read -r kind name repo commit sha; do
    case $kind in ''|'#'*) continue ;; esac
    echo "$name ($repo @ $(echo "$commit" | cut -c1-7))"
    fetch_theme "$name" "$repo" "$commit" "$sha"
    case $repo in opencode.net/*) home="https://www.$repo" ;; *) home="https://github.com/$repo" ;; esac
    sources="$sources $name: $home/tree/$commit
"
    d=$work/$name
    case "$kind" in
    kde) install_kde "$name" ;;
    icons)      # their own install.sh (the default color, light and dark)
        (cd "$d" && bash ./install.sh -d "$SHARE/icons" >/dev/null) ;;
    cursors)    # what their install.sh does: dist/ as /usr/share/icons/<name>
        mkdir -p "$SHARE/icons"
        cp -pr "$d/dist" "$SHARE/icons/$name" ;;
    win9x)      # Die4Ever's Windows 95/98/ME themes: everything at the top level
        copy_all "$SHARE/aurorae/themes" "$d"/*-aurorae
        copy_all "$SHARE/color-schemes" "$d"/*.colors
        copy_all "$SHARE/plasma/look-and-feel" "$d"/look-and-feel/*
        ;;
    chicago95)  # its icons, standard cursors and login screen (the rest is for GTK/Xfce)
        copy_all "$SHARE/icons" "$d/Icons/Chicago95" "$d/Cursors/Chicago95_Standard_Cursors"
        copy_all "$SHARE/sddm/themes" "$d/KDE/SDDM/Chicago95"
        ;;
    plasmastyle) # a Plasma style: desktoptheme/<id>, the copy whose folder is its id
        for t in "$d"/desktoptheme/*/; do
            [ -f "$t/metadata.json" ] || continue
            id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["KPlugin"]["Id"])' "$t/metadata.json")
            [ "$(basename "$t")" = "$id" ] || continue
            mkdir -p "$SHARE/plasma/desktoptheme"
            cp -r "${t%/}" "$SHARE/plasma/desktoptheme/"
        done
        ;;
    *) echo "unknown kind $kind" >&2; exit 1 ;;
    esac
done < "$SRC/config/themes.conf"

# Links an installer made to where it put things here point to /usr/share once installed
find "$PKG" -type l | while read -r l; do
    t=$(readlink "$l")
    case $t in "$PKG"/*) ln -sfn "${t#"$PKG"}" "$l" ;; esac
done

echo "Victorious themes (light and dark)"
python3 "$HERE/build.py" --root "$PKG" >/dev/null
# the boot and shutdown screen (Plymouth), and its text-mode version
ply=$SHARE/plymouth/themes
install -D -m 644 -t "$ply/victorios" "$HERE"/plymouth/victorios.plymouth "$HERE"/plymouth/victorios.grub \
    "$HERE"/plymouth/images/*.png
install -D -m 644 -t "$ply/victorios-text" "$HERE"/plymouth/victorios-text.plymouth
# light/dark switching for the hub, the Control Panel and anyone (victorios-theme mode dark)
install -D -m 755 "$HERE/victorios-theme" "$PKG/usr/bin/victorios-theme"

# Icon caches are made on the computer (postinst), for every icon theme here
find "$SHARE/icons" -name icon-theme.cache -delete
icon_dirs=$(cd "$SHARE/icons" && for i in */; do [ -f "$i/index.theme" ] && printf ' %s' "${i%/}"; done)

doc=$PKG/usr/share/doc/victorios-themes
mkdir -p "$doc"
cat > "$doc/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: victorios-themes
Source: https://github.com/VictoriousOS/victorios

Files: usr/share/plasma/look-and-feel/org.victorios.* usr/share/icons/Victorious-*
 usr/share/wallpapers/Victorious-* usr/share/sddm/themes/Victorious-* usr/bin/victorios-theme
Copyright: VictoriOS contributors
License: GPL-3.0-or-later
Comment: Built by themes/build.py from the themes below. The Victorious login screens are
 copies of the originals with VictoriOS's wallpaper, flag and wording.

Files: *
Copyright: their authors (see each project)
License: GPL-3.0 / GPL-2.0+ / MIT, as each project states
Comment: Community themes, unmodified, from these commits:
$(printf '%s' "$sources" | sed 's/^/ /')
 yeyushengfan258's themes: GPL-3.0. Die4Ever's Windows 95/98/ME themes: GPL-3.0.
 Chicago95 by grassmunk: GPL-3.0 (and MIT for parts). Reactionary by phob1an: GPL-2.0+.
 The source is at the commits above.
EOF

mkdir -p "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<EOF
Package: victorios-themes
Version: $VERSION
Architecture: all
Maintainer: VictoriOS contributors <noreply@victorios.invalid>
Section: x11
Priority: optional
Depends: python3, qt6-style-kvantum, plymouth, plymouth-label, plymouth-theme-spinner
Recommends: qt5-style-kvantum, victorios-taskbar, winnux-startmenu, gtk-update-icon-cache
Description: VictoriOS themes
 The Windows-style looks of VictoriOS: Victorious Ten, Eleven, Seven, 95 and 98 (with dark
 versions), and the community themes they are built from (yeyushengfan258's Windows 7/10/11
 themes, Die4Ever's Windows 95/98 themes, Chicago95 and Reactionary). Pick one in the
 VictoriOS Hub or System Settings > Colors & Themes. Also the VictoriOS boot and
 shutdown screen.
EOF
cat > "$PKG/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
if [ "\$1" = configure ]; then
    # the boot screen: above Kubuntu's (150), so it's the one used unless someone picked another
    update-alternatives --install /usr/share/plymouth/themes/default.plymouth default.plymouth \\
        /usr/share/plymouth/themes/victorios/victorios.plymouth 200 \\
        --slave /usr/share/plymouth/themes/default.grub default.plymouth.grub \\
        /usr/share/plymouth/themes/victorios/victorios.grub
    update-alternatives --install /usr/share/plymouth/themes/text.plymouth text.plymouth \\
        /usr/share/plymouth/themes/victorios-text/victorios-text.plymouth 200
fi
if command -v gtk-update-icon-cache >/dev/null; then
    for i in$icon_dirs; do
        [ -d "/usr/share/icons/\$i" ] && gtk-update-icon-cache -qf "/usr/share/icons/\$i" || true
    done
fi
exit 0
EOF
cat > "$PKG/DEBIAN/prerm" <<EOF
#!/bin/sh
set -e
if [ "\$1" = remove ]; then
    update-alternatives --remove default.plymouth /usr/share/plymouth/themes/victorios/victorios.plymouth
    update-alternatives --remove text.plymouth /usr/share/plymouth/themes/victorios-text/victorios-text.plymouth
fi
# the caches postinst made, so removing the package removes the folders
for i in$icon_dirs; do
    rm -f "/usr/share/icons/\$i/icon-theme.cache"
done
exit 0
EOF
# The boot screen is read from the initramfs: initramfs-tools' trigger rebuilds it once, after
# this and any other packages being installed or removed (only when the files here changed)
echo "activate-noawait update-initramfs" > "$PKG/DEBIAN/triggers"
chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/prerm"

mkdir -p "$OUT"
dpkg-deb -Zxz --root-owner-group --build "$PKG" "$OUT/victorios-themes_${VERSION}_all.deb" >/dev/null
echo "built $OUT/victorios-themes_${VERSION}_all.deb"
