#!/bin/sh
# Windows-style community themes for Plasma (config/themes.conf), installed system-wide and
# unmodified; VictoriOS's own Victorious themes built from them (themes/build.py: the same
# looks with the VictoriOS flag instead of Windows'); and Victorious Ten as the default:
# - icon and cursor themes: their own install.sh, run as root (installs to /usr/share/icons)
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
    libkf6config-bin python3-pil >/dev/null

work=$(mktemp -d)
# fetch NAME REPO COMMIT SHA256 -> unpacked in $work/NAME
fetch_theme() {
    curl -fsSL "https://codeload.github.com/$2/tar.gz/$3" -o "$work/$1.tgz"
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
        [ -d "$sddm" ] && copy_all /usr/share/sddm/themes "${sddm%/}"
    done
}

grep -v '^#' "$VICTORIOS_SRC/config/themes.conf" | while read -r kind name repo commit sha; do
    [ -n "$kind" ] || continue
    log "$name ($repo @ ${commit%"${commit#???????}"})"
    fetch_theme "$name" "$repo" "$commit" "$sha"
    case "$kind" in
    kde) install_kde "$name" ;;
    icons|cursors) (cd "$work/$name" && bash ./install.sh >/dev/null) ;;
    *) echo "unknown kind $kind" >&2; exit 1 ;;
    esac
done
rm -rf "$work"

log "Victorious themes"
python3 "$VICTORIOS_SRC/themes/build.py"

log "default look: $DEFAULT_LOOK"
lf=/usr/share/plasma/look-and-feel/$DEFAULT_LOOK
[ -f "$lf/contents/defaults" ] || { echo "$DEFAULT_LOOK not installed" >&2; exit 1; }
meta() { python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))[sys.argv[2]])' "$lf/metadata.json" "$1"; }
DEFAULT_KVANTUM=$(meta X-VictoriOS-Kvantum)
DEFAULT_SDDM=$(meta X-VictoriOS-SDDM)
DEFAULT_WALLPAPER=$(meta X-VictoriOS-Wallpaper)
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

# The wallpaper: Plasma takes the default from the global theme, which doesn't set one, so
# it is applied once per person at first logon.
mkdir -p /usr/libexec/victorios /etc/xdg/autostart
cat > /usr/libexec/victorios/default-wallpaper <<EOF
#!/bin/sh
# Set the default VictoriOS wallpaper once per person (from hooks/60-themes.sh).
done_file=\${XDG_CONFIG_HOME:-\$HOME/.config}/victorios/wallpaper-set
[ -e "\$done_file" ] && exit 0
mkdir -p "\$(dirname "\$done_file")"
command -v plasma-apply-wallpaperimage >/dev/null || exit 0
plasma-apply-wallpaperimage "$DEFAULT_WALLPAPER" && date > "\$done_file"
EOF
chmod 755 /usr/libexec/victorios/default-wallpaper
cat > /etc/xdg/autostart/victorios-default-wallpaper.desktop <<'EOF'
[Desktop Entry]
Type=Application
Name=VictoriOS default wallpaper
Exec=/usr/libexec/victorios/default-wallpaper
OnlyShowIn=KDE;
NoDisplay=true
X-KDE-autostart-phase=2
EOF
