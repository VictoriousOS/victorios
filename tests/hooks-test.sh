#!/bin/sh
# Runs every hook inside a throwaway Ubuntu container of the base release and checks the result.
# Flatpak needs bubblewrap, hence --privileged:
#   docker run --rm --privileged -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/hooks-test.sh
# (A full ISO build, which also covers the real Kubuntu image, is build.sh.)
set -eu
VICTORIOS_SRC="${VICTORIOS_SRC:-/src}"
export VICTORIOS_SRC
. "$VICTORIOS_SRC/config/victorios.conf"
export DEBIAN_FRONTEND=noninteractive

step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
run_hook() { echo "-- $1"; sh "$VICTORIOS_SRC/hooks/$1" > "/tmp/hook-$1.log" 2>&1 || { tail -40 "/tmp/hook-$1.log"; fail "hook $1"; }; }

step "fake snap seed, as on the Kubuntu ISO"
seed=/var/lib/snapd/seed
mkdir -p "$seed/snaps"
cat > "$seed/seed.yaml" <<'EOF'
snaps:
  - name: snapd
    channel: stable
    file: snapd_27710.snap
  - name: firefox
    channel: stable/ubuntu-26.04
    file: firefox_8763.snap
  - name: core24
    channel: stable
    file: core24_1643.snap
  - name: thunderbird
    channel: stable/ubuntu-26.04
    file: thunderbird_1228.snap
EOF
for f in snapd_27710 firefox_8763 core24_1643 thunderbird_1228; do : > "$seed/snaps/$f.snap"; done

step "Kubuntu's installer configuration, as on the ISO"
apt-get update -qq >/dev/null
apt-get install -y -qq --no-install-recommends calamares >/dev/null 2>&1 || fail "calamares"
(cd /tmp && apt-get download -qq calamares-settings-kubuntu calamares-settings-ubuntu-common-data >/dev/null)
for d in /tmp/calamares-settings-*.deb; do dpkg-deb -x "$d" /tmp/calamares-root; done
cp -r /tmp/calamares-root/etc/calamares /etc/calamares
grep -q pkgselect /etc/calamares/settings.conf || fail "unexpected Kubuntu settings.conf"
# Kubuntu's boot screen, which ours must take over from
apt-get install -y -qq plymouth-theme-kubuntu-logo plymouth-theme-kubuntu-text >/dev/null 2>&1 || fail "Kubuntu's boot screen"

step "hooks"
# the hub's launcher, as its package installs it (packages/ may not have the hub here)
[ -f /usr/share/applications/victorios-hub.desktop ] || printf '[Desktop Entry]
Type=Application
Name=VictoriOS Hub
Exec=victorios-hub
Icon=victorios-hub
'     > /usr/share/applications/victorios-hub.desktop
for hook in "$VICTORIOS_SRC"/hooks/[0-9]*.sh; do
    name=$(basename "$hook")
    [ "$name" = 90-cleanup.sh ] && continue   # run last, after the checks that need apt lists
    run_hook "$name"
done

step "apt: Firefox and Thunderbird resolve to real .debs"
cand=$(apt-cache policy firefox | awk '/Candidate:/ { print $2 }')
[ -n "$cand" ] && [ "$cand" != "(none)" ] || fail "firefox has no candidate"
apt-cache madison firefox | grep " $cand " | grep -q packages.mozilla.org \
    || { apt-cache policy firefox; fail "firefox candidate $cand is not from packages.mozilla.org"; }
case "$cand" in *snap*) fail "firefox candidate is the snap wrapper: $cand" ;; esac
tb=$(dpkg-query -W -f '${Version}' thunderbird) || fail "thunderbird not installed"
case "$tb" in *snap*) fail "thunderbird is the snap wrapper: $tb" ;; esac
apt-cache madison thunderbird | grep " $tb " | grep -q launchpadcontent.net/mozillateam \
    || fail "thunderbird $tb is not from the mozillateam PPA"
[ -f /usr/share/applications/thunderbird.desktop ] || fail "thunderbird.desktop missing (mailto default)"
echo "firefox candidate $cand (Mozilla), thunderbird $tb (PPA)"

step "the VictoriOS apt repository: pinned key; the source only once it is published"
. "$VICTORIOS_SRC/config/victorios.conf"
got=$(gpg --homedir "$(mktemp -d)" -q --show-keys --with-colons /usr/share/keyrings/victorios-archive-keyring.asc \
      | awk -F: '$1 == "fpr" { print $10; exit }')
[ "$got" = "$VICTORIOS_APT_KEY_FPR" ] || fail "VictoriOS key $got, expected $VICTORIOS_APT_KEY_FPR"
suite=$(. /etc/os-release && echo "$VERSION_CODENAME")
if curl -fsS -o /dev/null "$VICTORIOS_APT_URL/dists/$suite/InRelease"; then
    [ -f /etc/apt/sources.list.d/victorios.sources ] || fail "the repository is published, but its source wasn't added"
    apt-get update 2>&1 | grep -E "^(E|W):.*victorios" && fail "apt can't use the VictoriOS repository"
    echo "published: source added"
else
    [ ! -e /etc/apt/sources.list.d/victorios.sources ] || fail "source added for an unpublished repository"
    echo "not published yet: no source (as intended)"
fi

step "snap seed"
python3 -I -c '
import sys, yaml
names = [s["name"] for s in yaml.safe_load(open(sys.argv[1]))["snaps"]]
assert names == ["snapd", "core24"], names
' "$seed/seed.yaml" || fail "seed.yaml: $(cat "$seed/seed.yaml")"
[ ! -e "$seed/snaps/firefox_8763.snap" ] && [ ! -e "$seed/snaps/thunderbird_1228.snap" ] \
    || fail "removed snaps still in the seed"
[ -e "$seed/snaps/snapd_27710.snap" ] || fail "snapd was removed from the seed"

step "Flatpak and Discover"
flatpak remotes --system --columns=name | grep -qx flathub || fail "flathub remote missing"
for p in plasma-discover-backend-flatpak plasma-discover-backend-snap kde-config-flatpak snapd; do
    dpkg-query -W -f '${Status}' "$p" 2>/dev/null | grep -q 'ok installed' || fail "$p not installed"
done

step "default browser: Waterfox"
app=$DEFAULT_BROWSER_FLATPAK
flatpak info --system "$app" >/dev/null || fail "$app not installed"
desktop=/var/lib/flatpak/exports/share/applications/$app.desktop
[ -f "$desktop" ] || fail "$desktop missing"
grep -qx "BrowserApplication=$app.desktop" /etc/xdg/kdeglobals || fail "kdeglobals browser"
for mime in text/html application/xhtml+xml x-scheme-handler/http x-scheme-handler/https; do
    grep -qx "$mime=$app.desktop;" /etc/xdg/mimeapps.list || fail "mimeapps.list: $mime"
done
[ "$(readlink -f /etc/alternatives/x-www-browser)" = "$(readlink -f "/var/lib/flatpak/exports/bin/$app")" ] \
    || fail "x-www-browser is $(readlink -f /etc/alternatives/x-www-browser)"

step "the hub on new users' desktops"
[ -x /etc/skel/Desktop/victorios-hub.desktop ] || fail "no executable hub shortcut in /etc/skel/Desktop"

step "os-release"
(
    # shellcheck disable=SC1091
    . /etc/os-release
    # shellcheck disable=SC2153 # NAME comes from os-release
    [ "$NAME" = VictoriOS ] || fail "NAME=$NAME"
    [ "$ID" = victorios ] || fail "ID=$ID"
    [ "$ID_LIKE" = "ubuntu debian" ] || fail "ID_LIKE=$ID_LIKE"
    [ "$VERSION_ID" = "$VICTORIOS_VERSION" ] || fail "VERSION_ID=$VERSION_ID"
    [ -n "$UBUNTU_CODENAME" ] || fail "UBUNTU_CODENAME empty"
    echo "$PRETTY_NAME / $VERSION"
)
dpkg-divert --list /usr/lib/os-release | grep -q os-release.ubuntu || fail "os-release not diverted"

step "add-apt-repository still works with ID=victorios"
python3 -I -c '
from aptsources.distro import get_distro
from aptsources.sourceslist import SourcesList
d = get_distro()
d.get_sources(SourcesList())
assert d.id == "victorios", d.id
print("python-apt template:", d.source_template.description)
' || fail "python-apt has no template for VictoriOS"
add-apt-repository -y -n ppa:git-core/ppa >/tmp/ppa.log 2>&1 || { cat /tmp/ppa.log; fail "add-apt-repository"; }
add-apt-repository -y -r -n ppa:git-core/ppa >/dev/null 2>&1 || fail "add-apt-repository --remove"

step "features: package and the installer's Features page"
command -v victorios-features >/dev/null || fail "victorios-features not installed"
victorios-features list >/tmp/features.txt || fail "victorios-features list"
grep -q " steam " /tmp/features.txt || fail "steam not listed: $(cat /tmp/features.txt)"
systemctl -q is-enabled victorios-features-pending.timer || fail "retry timer not enabled"
# the job module, where Calamares looks for its modules (next to shellprocess)
calmods=$(dirname "$(find /usr/lib -path '*/calamares/modules/shellprocess' -type d | head -1)")
[ -f "$calmods/victoriosfeatures/main.py" ] || fail "Calamares job module missing from $calmods"
check_installer() {
    python3 -I - <<'EOF' || fail "installer configuration"
import yaml
s = yaml.safe_load(open("/etc/calamares/settings.conf"))
pages = [x["show"] for x in s["sequence"] if "show" in x][0]
jobs = [x["exec"] for x in s["sequence"] if "exec" in x][0]
assert pages.count("netinstall@victorios") == 1, pages
assert pages.index("netinstall@victorios") < pages.index("partition"), pages
assert jobs.count("victoriosfeatures") == 1 and jobs.index("victoriosfeatures") < jobs.index("packages"), jobs
assert [i for i in s["instances"] if i["id"] == "victorios"] == [
    {"id": "victorios", "module": "netinstall", "config": "netinstall_victorios.conf"}], s["instances"]
n = yaml.safe_load(open("/etc/calamares/modules/netinstall_victorios.conf"))
ids = [p["name"] for g in n["groups"] for sg in g["subgroups"] for p in sg["packages"]]
assert "steam" in ids and "wine" in ids and "xpadneo" in ids, ids
rec = [sg["name"] for g in n["groups"] for sg in g["subgroups"] if sg["selected"]]
assert rec == ["Recommended drivers", "Media codecs and Microsoft fonts", "Update apps automatically"], rec
# Kubuntu's own install options page is replaced; its options are on the Features page
assert "pkgselect" not in pages, pages
assert not [j for j in jobs if "pkgselect" in j], jobs
assert n["groups"][0]["name"] == "Installation options", n["groups"][0]
assert {"installer:updates", "installer:minimal"} <= set(ids), ids
job = yaml.safe_load(open("/etc/calamares/modules/victoriosfeatures.conf"))
assert any("purge remove" in c for c in job["minimal"]), job
assert any("full-upgrade" in c for c in job["updates"]), job
# VictoriOS branding
assert s["branding"] == "victorios", s["branding"]
b = yaml.safe_load(open("/etc/calamares/branding/victorios/branding.desc"))
assert b["strings"]["productName"] == "VictoriOS", b["strings"]
import os
for f in ("show.qml", "logo.png", "icon.png", "welcome.png"):
    assert os.path.getsize(f"/etc/calamares/branding/victorios/{f}") > 0, f
print("pages:", pages)
print("features page:", len(ids), "entries in", len(n["groups"]), "groups")
EOF
}
check_installer

step "themes: the originals, the Victorious themes, Victorious Ten as the default"
# all of them come in the victorios-themes package (what apt updates)
dpkg -s victorios-themes >/dev/null 2>&1 || fail "victorios-themes not installed"
for f in /usr/share/icons/Chicago95/index.theme /usr/share/plasma/look-and-feel/org.victorios.ninety-eight/metadata.json \
         /usr/share/icons/Win10OS-cursors /usr/bin/victorios-theme /usr/share/plasma/desktoptheme/reactionary \
         /usr/share/plymouth/themes/victorios/victorios.plymouth /usr/share/plymouth/themes/victorios/watermark.png; do
    dpkg -S "$f" >/dev/null 2>&1 || fail "$f isn't from the victorios-themes package"
done
[ "$(readlink /usr/share/icons/We10X/preferences/22)" = /usr/share/icons/We10X/preferences/32 ] || fail "We10X link"
[ -s /usr/share/icons/Victorious-Ten/icon-theme.cache ] || fail "no icon cache made on install"
# the boot and shutdown screen: ours, ahead of Kubuntu's
[ "$(readlink -f /usr/share/plymouth/themes/default.plymouth)" = /usr/share/plymouth/themes/victorios/victorios.plymouth ] \
    || fail "boot screen: $(update-alternatives --display default.plymouth)"
[ "$(readlink -f /usr/share/plymouth/themes/default.grub)" = /usr/share/plymouth/themes/victorios/victorios.grub ] || fail "boot screen grub colors"
[ "$(readlink -f /usr/share/plymouth/themes/text.plymouth)" = /usr/share/plymouth/themes/victorios-text/victorios-text.plymouth ] \
    || fail "text boot screen"
ls /usr/share/plymouth/themes/victorios/throbber-0001.png /usr/share/plymouth/themes/victorios/entry.png >/dev/null || fail "boot screen images"
for d in /usr/share/plasma/look-and-feel/com.github.yeyushengfan258.We10XOS-dark \
         /usr/share/plasma/look-and-feel/com.github.yeyushengfan258.Win11OS-light \
         /usr/share/plasma/desktoptheme/Win7OS /usr/share/icons/We10X /usr/share/icons/Win11 \
         /usr/share/icons/Win10OS-cursors /usr/share/sddm/themes/We10XOS-dark; do
    [ -e "$d" ] || fail "community theme part missing: $d"
done
for id in ten eleven seven; do
    lf=/usr/share/plasma/look-and-feel/org.victorios.$id
    [ -f "$lf/metadata.json" ] && [ -f "$lf/contents/defaults" ] && [ -f "$lf/contents/splash/Splash.qml" ] \
        && [ -s "$lf/contents/previews/fullscreenpreview.jpg" ] || fail "Victorious theme $id incomplete"
    grep -qx "ButtonsOnRight=IAX" "$lf/contents/defaults" || fail "$id: window buttons not on the right"
    grep -qx "ButtonsOnLeft=M" "$lf/contents/defaults" || fail "$id: buttons left"
done
grep -qx "Theme=Victorious-Ten" /usr/share/plasma/look-and-feel/org.victorios.ten/contents/defaults || fail "Ten icons"
grep -q "^Inherits=We10X," /usr/share/icons/Victorious-Ten/index.theme || fail "Ten icons inherit"
grep -q "The Start button" /usr/share/icons/Victorious-Ten/places/scalable/start-here.svg || fail "Ten start-here"
[ -s /usr/share/wallpapers/Victorious-Ten/contents/images/1920x1080.png ] || fail "Ten wallpaper"
grep -q "^background=background.png" /usr/share/sddm/themes/Victorious-Ten/theme.conf || fail "Ten login background"
# dark versions: their own colors, icons and Kvantum style, the light version's wallpaper
for id in ten eleven; do
    lf=/usr/share/plasma/look-and-feel/org.victorios.$id-dark
    [ -f "$lf/contents/defaults" ] || fail "no dark version of $id"
    grep -q "\"X-VictoriOS-Mode\": \"dark\"" "$lf/metadata.json" || fail "$id-dark mode"
    grep -q "\"X-VictoriOS-Light\": \"org.victorios.$id\"" "$lf/metadata.json" || fail "$id-dark -> light"
    grep -q "\"X-VictoriOS-Dark\": \"org.victorios.$id-dark\"" "/usr/share/plasma/look-and-feel/org.victorios.$id/metadata.json" \
        || fail "$id -> dark"
    grep -qx "ButtonsOnRight=IAX" "$lf/contents/defaults" || fail "$id-dark: window buttons"
done
grep -qx "ColorScheme=We10XOSDark" /usr/share/plasma/look-and-feel/org.victorios.ten-dark/contents/defaults || fail "Ten Dark colors"
grep -q '"X-VictoriOS-Kvantum": "We10XOS-dark"' /usr/share/plasma/look-and-feel/org.victorios.ten-dark/metadata.json || fail "Ten Dark Kvantum"
grep -q "^Inherits=We10X-dark," /usr/share/icons/Victorious-Ten-Dark/index.theme || fail "Ten Dark icons"
grep -q "Victorious-Ten/contents/images" \
    /usr/share/plasma/look-and-feel/org.victorios.ten-dark/contents/layouts/org.kde.plasma.desktop-layout.js || fail "Ten Dark wallpaper"
[ ! -e /usr/share/wallpapers/Victorious-Ten-Dark ] || fail "Ten Dark has its own wallpaper"
# victorios-theme: pairs light and dark (applying needs a Plasma session; not run here)
victorios-theme list | grep -q "^org.victorios.ten-dark	dark	Victorious Ten Dark$" || fail "victorios-theme list: $(victorios-theme list)"
victorios-theme list | grep -q "^org.victorios.seven	light	" || fail "victorios-theme list seven"
python3 - <<'EOF' || fail "victorios-theme pairing"
import importlib.machinery, importlib.util
loader = importlib.machinery.SourceFileLoader("vt", "/usr/bin/victorios-theme")
spec = importlib.util.spec_from_loader("vt", loader)
vt = importlib.util.module_from_spec(spec); loader.exec_module(vt)
a = vt.themes()
assert vt.counterpart(a["org.victorios.ten"], "dark", a) == "org.victorios.ten-dark"
assert vt.counterpart(a["org.victorios.ten-dark"], "light", a) == "org.victorios.ten"
assert vt.counterpart(a["org.victorios.eleven"], "dark", a) == "org.victorios.eleven-dark"
assert vt.counterpart(a["org.victorios.seven"], "dark", a) is None
assert vt.counterpart(a["com.github.yeyushengfan258.Win11OS-light"], "dark", a) == "com.github.yeyushengfan258.Win11OS-dark"
assert vt.kvantum_for(a["com.github.yeyushengfan258.Win11OS-dark"]) == "Win11OS-dark"
EOF
# the originals stay untouched: their own buttons-on-the-left defaults are still theirs
grep -qx "ButtonsOnLeft=XAI" /usr/share/plasma/look-and-feel/com.github.yeyushengfan258.We10XOS-dark/contents/defaults \
    || fail "an original theme was modified"
# the classic themes: Die4Ever's frames, colors and global themes, Chicago95's icons, cursors
# and login screen, the Reactionary Plasma style; Victorious 95 and 98 (and Dark) from them
for d in /usr/share/aurorae/themes/windows95-aurorae /usr/share/aurorae/themes/windows98-aurorae \
         /usr/share/aurorae/themes/windows98-dark-aurorae /usr/share/color-schemes/Win98.colors \
         /usr/share/plasma/look-and-feel/Reactionary95/contents/defaults /usr/share/plasma/look-and-feel/Reactionary98Dark \
         /usr/share/icons/Chicago95/index.theme /usr/share/icons/Chicago95_Standard_Cursors/cursors/left_ptr \
         /usr/share/plasma/desktoptheme/reactionary/metadata.json /usr/share/sddm/themes/Chicago95/main.qml; do
    [ -e "$d" ] || fail "classic theme part missing: $d"
done
for id in ninety-five ninety-eight; do
    lf=/usr/share/plasma/look-and-feel/org.victorios.$id
    [ -f "$lf/contents/defaults" ] && [ -f "$lf-dark/contents/defaults" ] || fail "Victorious $id (or its dark version) missing"
    n=${id#ninety-}; n=$( [ "$n" = five ] && echo 95 || echo 98 )
    for f in "$lf" "$lf-dark"; do
        grep -qx "name=reactionary" "$f/contents/defaults" || fail "$id: not the Reactionary Plasma style"
        grep -qx "cursorTheme=Chicago95_Standard_Cursors" "$f/contents/defaults" || fail "$id: cursors"
        grep -qx "widgetStyle=Windows" "$f/contents/defaults" || fail "$id: Qt's Windows style"
        grep -qx "ButtonsOnRight=IAX" "$f/contents/defaults" || fail "$id: window buttons"
        grep -q '"style": "classic"' "$f/metadata.json" || fail "$id: the classic Start menu"
        grep -q "X-VictoriOS-Kvantum" "$f/metadata.json" && fail "$id: no Kvantum style for the classic looks"
    done
    grep -qx "theme=__aurorae__svg__windows$n-aurorae" "$lf/contents/defaults" || fail "$id: window frames"
    grep -qx "theme=__aurorae__svg__windows$n-dark-aurorae" "$lf-dark/contents/defaults" || fail "$id-dark: window frames"
    grep -qx "ColorScheme=Win98Dark" "$lf-dark/contents/defaults" || fail "$id-dark: colors"
    grep -q "^Inherits=Chicago95," "/usr/share/icons/Victorious-$n/index.theme" || fail "$id: icons"
    grep -q "loadTemplate(\"org.victorios.taskbar.windows$n\")" "$lf/contents/layouts/org.kde.plasma.desktop-layout.js" \
        || fail "$id: the Windows $n taskbar"
    sd=/usr/share/sddm/themes/Victorious-$n
    grep -q "Welcome to VictoriOS" "$sd/main.qml" && ! grep -q "Windows" "$sd/main.qml" || fail "$id: login screen wording"
    grep -qx "QtVersion=6" "$sd/metadata.desktop" || fail "$id: login screen for the Qt 6 greeter"
    cmp -s "$sd/start.png" /usr/share/sddm/themes/Chicago95/start.png && fail "$id: the Windows flag on the login screen"
    [ -s "/usr/share/wallpapers/Victorious-$n/contents/images/1920x1080.png" ] || fail "$id wallpaper"
done
grep -q "Welcome to Windows" /usr/share/sddm/themes/Chicago95/main.qml || fail "the original Chicago95 login screen was modified"
grep -qx "theme=__aurorae__svg__windows95-aurorae" /usr/share/plasma/look-and-feel/Reactionary95/contents/defaults \
    || fail "an original classic theme was modified"
check_defaults() {
    grep -qx "LookAndFeelPackage=org.victorios.ten" /etc/xdg/kdeglobals || fail "default global theme: $(cat /etc/xdg/kdeglobals)"
    grep -qx "ColorScheme=We10XOSLight" /etc/xdg/kdeglobals || fail "default colors"
    grep -qx "Theme=Victorious-Ten" /etc/xdg/kdeglobals || fail "default icons"
    grep -qx "BrowserApplication=net.waterfox.waterfox.desktop" /etc/xdg/kdeglobals || fail "browser default lost"
    grep -qx "ButtonsOnRight=IAX" /etc/xdg/kwinrc || fail "default window buttons: $(cat /etc/xdg/kwinrc)"
    grep -qx "theme=We10XOS-light" /etc/xdg/Kvantum/kvantum.kvconfig || fail "default Kvantum style"
    grep -qx "Current=Victorious-Ten" /etc/sddm.conf.d/zz-victorios-theme.conf || fail "default login screen"
    lay=/usr/share/plasma/look-and-feel/org.victorios.ten/contents/layouts/org.kde.plasma.desktop-layout.js
    grep -q "Victorious-Ten/contents/images" "$lay" || fail "default wallpaper in the layout"
    grep -q 'loadTemplate("org.victorios.taskbar.windows10")' "$lay" || fail "Windows 10 taskbar in the layout"
}
check_defaults

step "hooks can run twice"
for name in 10-apt-sources.sh 20-snap-seed.sh 40-flathub.sh 45-default-browser.sh 50-branding.sh 55-features.sh 60-themes.sh; do
    run_hook "$name"
done
check_installer
check_defaults
[ "$(dpkg-divert --list /usr/lib/os-release | wc -l)" -eq 1 ] || fail "os-release diverted twice"
grep -q '^NAME="VictoriOS"' /etc/os-release || fail "os-release after second run"

step "cleanup"
run_hook 90-cleanup.sh
[ -z "$(find /var/lib/apt/lists -mindepth 1 -maxdepth 1 ! -name lock ! -name partial)" ] || fail "apt lists left behind"

printf '\nALL OK\n'
