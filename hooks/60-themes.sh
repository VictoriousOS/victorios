#!/bin/sh
# Windows-style community themes for Plasma (config/themes.conf), installed system-wide and
# unmodified; VictoriOS's own Victorious themes built from them (themes/build.py: the same
# looks with the VictoriOS flag instead of Windows'); and Victorious Ten as the default:
# - icon and cursor themes: their own install.sh, run as root (installs to /usr/share/icons)
# - the classic (95/98) parts: Die4Ever's frames, colors and global themes, Chicago95's
#   icons, cursors and login screen, and the Reactionary Plasma style, copied where Plasma
#   looks for them
# - Plasma themes: the same folders their install.sh copies, but the Plasma 6 versions of the
#   global theme and login screen (their script would copy the Plasma 5 and 6 folders as if
#   they were themes)
# - the default: the global theme's own defaults file, written to /etc/xdg (what applying
#   it in System Settings does for one person), plus its splash, Kvantum style, login
#   screen and the matching wallpaper (set at each person's first logon). Anyone can
#   switch in System Settings > Colors & Themes.
HOOK=themes
. "$VICTORIOS_SRC/hooks/lib.sh"

DEFAULT_LOOK=org.victorios.ten      # its metadata names the Kvantum style, login screen, wallpaper

apt-get install -y -qq --no-install-recommends curl ca-certificates qt6-style-kvantum qt5-style-kvantum \
    libkf6config-bin python3-pil gtk-update-icon-cache >/dev/null

work=$(mktemp -d)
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

# copy_all SRC_GLOB DEST: copy what exists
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
    copy_all /usr/share/aurorae/themes "$d"/aurorae/*
    copy_all /usr/share/color-schemes "$d"/color-schemes/*.colors
    copy_all /usr/share/Kvantum "$d"/Kvantum/*
    copy_all /usr/share/plasma/desktoptheme "$d"/plasma/desktoptheme/*
    if [ -d "$d/plasma/look-and-feel/6.0" ]; then
        copy_all /usr/share/plasma/look-and-feel "$d"/plasma/look-and-feel/6.0/*
    else
        for lf in "$d"/plasma/look-and-feel/*/; do copy_all /usr/share/plasma/look-and-feel "${lf%/}"; done
    fi
    copy_all /usr/share/wallpapers "$d"/wallpaper/*
    for sddm in "$d"/sddm/6.0/*/ "$d"/sddm-*/6.0/*/; do
        if [ -d "$sddm" ]; then copy_all /usr/share/sddm/themes "${sddm%/}"; fi
    done
}

grep -v '^#' "$VICTORIOS_SRC/config/themes.conf" | while read -r kind name repo commit sha; do
    [ -n "$kind" ] || continue
    log "$name ($repo @ ${commit%"${commit#???????}"})"
    fetch_theme "$name" "$repo" "$commit" "$sha"
    case "$kind" in
    kde) install_kde "$name" ;;
    icons|cursors) (cd "$work/$name" && bash ./install.sh >/dev/null) ;;
    win9x)      # Die4Ever's Windows 95/98/ME themes: everything at the top level
        d=$work/$name
        copy_all /usr/share/aurorae/themes "$d"/*-aurorae
        copy_all /usr/share/color-schemes "$d"/*.colors
        copy_all /usr/share/plasma/look-and-feel "$d"/look-and-feel/*
        ;;
    chicago95)  # its icons, standard cursors and login screen (the rest is for GTK/Xfce)
        d=$work/$name
        copy_all /usr/share/icons "$d/Icons/Chicago95" "$d/Cursors/Chicago95_Standard_Cursors"
        copy_all /usr/share/sddm/themes "$d/KDE/SDDM/Chicago95"
        ;;
    plasmastyle) # a Plasma style: desktoptheme/<id>
        d=$work/$name
        for t in "$d"/desktoptheme/*/; do
            [ -f "$t/metadata.json" ] || continue
            id=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["KPlugin"]["Id"])' "$t/metadata.json")
            [ "$(basename "$t")" = "$id" ] || continue    # the copy whose folder is its id
            mkdir -p /usr/share/plasma/desktoptheme
            cp -r "${t%/}" /usr/share/plasma/desktoptheme/
        done
        ;;
    *) echo "unknown kind $kind" >&2; exit 1 ;;
    esac
done
rm -rf "$work"

log "Victorious themes (light and dark)"
python3 "$VICTORIOS_SRC/themes/build.py"
# light/dark switching for the hub, the Control Panel and anyone (victorios-theme mode dark)
install -m 755 "$VICTORIOS_SRC/themes/victorios-theme" /usr/bin/victorios-theme

log "default look: $DEFAULT_LOOK"
lf=/usr/share/plasma/look-and-feel/$DEFAULT_LOOK
[ -f "$lf/contents/defaults" ] || { echo "$DEFAULT_LOOK not installed" >&2; exit 1; }
meta() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$lf/metadata.json" "$1"; }
DEFAULT_KVANTUM=$(meta X-VictoriOS-Kvantum)
DEFAULT_SDDM=$(meta X-VictoriOS-SDDM)
# Its defaults file is "[file][group]" sections of key=value: write each to /etc/xdg/<file>.
python3 - "$lf/contents/defaults" <<'EOF' | while IFS='|' read -r file group key value; do
import re, sys
file = group = None
for line in open(sys.argv[1], encoding="utf-8"):
    line = line.strip()
    m = re.match(r"^\[([^\]]+)\]\[([^\]]+)\]$", line)
    if m:
        file, group = m.groups()
    elif "=" in line and file and not line.startswith("#"):
        key, value = line.split("=", 1)
        print(f"{file}|{group}|{key}|{value}")
EOF
    kwriteconfig6 --file "/etc/xdg/$file" --group "$group" --key "$key" "$value"
done
kwriteconfig6 --file /etc/xdg/kdeglobals --group KDE --key LookAndFeelPackage "$DEFAULT_LOOK"
if [ -d "$lf/contents/splash" ]; then
    kwriteconfig6 --file /etc/xdg/ksplashrc --group KSplash --key Theme "$DEFAULT_LOOK"
    kwriteconfig6 --file /etc/xdg/ksplashrc --group KSplash --key Engine KSplashQML
fi
mkdir -p /etc/xdg/Kvantum
kwriteconfig6 --file /etc/xdg/Kvantum/kvantum.kvconfig --group General --key theme "$DEFAULT_KVANTUM"
if [ -d "/usr/share/sddm/themes/$DEFAULT_SDDM" ]; then
    mkdir -p /etc/sddm.conf.d
    printf '[Theme]\nCurrent=%s\n' "$DEFAULT_SDDM" > /etc/sddm.conf.d/zz-victorios-theme.conf
fi

# The wallpaper and the taskbar come with the global theme's desktop layout (themes/build.py),
# which Plasma runs for each new user.
rm -f /usr/libexec/victorios/default-wallpaper /etc/xdg/autostart/victorios-default-wallpaper.desktop
