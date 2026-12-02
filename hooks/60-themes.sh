#!/bin/sh
# The themes (the victorios-themes package, themes/build-deb.sh: the Windows-style community
# themes in config/themes.conf, unmodified, and VictoriOS's own Victorious themes built from
# them), and Victorious Ten as the default. build.sh puts the package in packages/, which
# hooks/30-packages.sh installs; without it (e.g. in tests/hooks-test.sh) it is built here.
# Updates come from the VictoriOS apt repository.
# - the default: the global theme's own defaults file, written to /etc/xdg (what applying
#   it in System Settings does for one person), plus its splash, Kvantum style, login
#   screen and the matching wallpaper (set at each person's first logon). Anyone can
#   switch in the VictoriOS Hub or System Settings > Colors & Themes.
HOOK=themes
. "$VICTORIOS_SRC/hooks/lib.sh"

DEFAULT_LOOK=org.victorios.ten      # its metadata names the Kvantum style, login screen, wallpaper

apt-get install -y -qq --no-install-recommends qt6-style-kvantum qt5-style-kvantum libkf6config-bin >/dev/null

if ! dpkg -s victorios-themes >/dev/null 2>&1; then
    log "building victorios-themes"
    apt-get install -y -qq --no-install-recommends curl ca-certificates python3-pil gtk-update-icon-cache dpkg-dev >/dev/null
    out=$(mktemp -d)
    sh "$VICTORIOS_SRC/themes/build-deb.sh" "$out"
    apt-get install -y -qq --no-install-recommends "$out"/victorios-themes_*.deb
    rm -rf "$out"
fi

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
