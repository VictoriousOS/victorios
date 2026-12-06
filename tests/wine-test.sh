#!/bin/sh
# The Wine feature, end to end, in a throwaway Ubuntu container (needs the internet):
#   docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/wine-test.sh
# A Windows program opened the way Winnux Explorer, the desktop or a browser opens files
# (xdg-open, on Plasma) runs in Wine, with no question and no Mono/Gecko download prompt;
# KDE's kde-open alone refuses ("launching executables is not allowed in this context").
# Turning the feature off gives xdg-open back untouched.
set -eu
SRC=${VICTORIOS_SRC:-/src}
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok   $*"; }

step "setup"
apt-get update -qq >/dev/null
apt-get install -y -qq dpkg-dev python3 flatpak curl gpg ca-certificates systemd xvfb xauth \
    xdg-utils kde-cli-tools dbus-x11 gcc-mingw-w64-x86-64 >/tmp/setup.log 2>&1 || { tail -30 /tmp/setup.log; fail setup; }
sh "$SRC/features/build-deb.sh" /tmp/dist >/dev/null
apt-get install -y -qq /tmp/dist/victorios-features_*_all.deb >/dev/null
install -D -m 644 "$SRC/overlay/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list
orig=$(sha256sum /usr/bin/xdg-open | cut -c1-64)
printf '[Other]\nkept=1\n' > /etc/xdg/kiorc       # someone's own KIO settings stay

step "turn Wine on"
victorios-features enable wine >/tmp/wine.log 2>&1 || { tail -40 /tmp/wine.log; fail "enable wine"; }
victorios-features list | grep -E '^on +wine\b' >/dev/null || { victorios-features list | grep wine; fail "wine isn't on"; }
dpkg-divert --list /usr/bin/xdg-open | grep -q xdg-open.real || fail "xdg-open isn't diverted"
for f in mono/wine-mono-9.4.0-x86.msi gecko/wine-gecko-2.47.4-x86.msi gecko/wine-gecko-2.47.4-x86_64.msi; do
    [ -f "/usr/share/wine/$f" ] || fail "no $f"
done
grep -A2 '^\[Executable scripts\]' /etc/xdg/kiorc | grep -qx 'behaviourOnLaunch=execute' \
    || { cat /etc/xdg/kiorc; fail "Dolphin and the desktop would still ask before running it"; }
grep -qx 'kept=1' /etc/xdg/kiorc || fail "kiorc lost its other settings"
grep -qx 'application/x-ms-dos-executable=victorios-wine.desktop;' /etc/xdg/mimeapps.list     || { cat /etc/xdg/mimeapps.list; fail "Wine isn't the default app for .exe files"; }
grep -q '^text/html=net.waterfox.waterfox.desktop;' /etc/xdg/mimeapps.list || fail "the default browser was lost"
ok "Wine, its .desktop file, Mono and Gecko installed; xdg-open diverted; KIO runs programs"

step "a Windows program, opened like a file"
cat > /tmp/hello.c <<'EOF'
#include <stdio.h>
int main(void) {
    FILE *f = fopen("Z:\\tmp\\ran-by-wine", "w");
    if (!f) return 1;
    fputs("hello from Windows\n", f);
    fclose(f);
    return 0;
}
EOF
x86_64-w64-mingw32-gcc -o "/tmp/Hello Setup.exe" /tmp/hello.c
chmod 644 "/tmp/Hello Setup.exe"          # downloaded files aren't executable
id tester >/dev/null 2>&1 || useradd -m tester
rm -f /tmp/ran-by-wine
cat > /tmp/run.sh <<'EOF'
export XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true
[ "$(xdg-mime query default application/x-ms-dos-executable)" = victorios-wine.desktop ] \
    || { echo "default app: $(xdg-mime query default application/x-ms-dos-executable)"; exit 3; }
xdg-open "file:///tmp/Hello%20Setup.exe"
i=0
while [ ! -s /tmp/ran-by-wine ] && [ $i -lt 180 ]; do sleep 1; i=$((i + 1)); done
[ -s /tmp/ran-by-wine ] || exit 4
[ -d "$HOME/.wine/drive_c/windows/mono" ] || { echo "Mono wasn't installed in the prefix"; exit 5; }
EOF
su tester -c "xvfb-run -a dbus-run-session -- sh /tmp/run.sh" >/tmp/run.log 2>&1 || {
    grep -v "^$" /tmp/run.log | tail -30; fail "the program didn't run (exit $?)"; }
ok "xdg-open ran it in Wine, with Mono set up and nothing asked"

step "links and other files still go to the real xdg-open"
grep -q 'xdg-open.real' /usr/bin/xdg-open || fail "wrapper missing"
out=$(sed 's#^REAL=.*#REAL=/bin/echo#' /usr/bin/xdg-open > /tmp/xo && sh /tmp/xo "https://example.com/setup.exe")
[ "$out" = "https://example.com/setup.exe" ] || fail "a download link went to Wine: $out"
out=$(sh /tmp/xo /etc/hostname)
[ "$out" = "/etc/hostname" ] || fail "a text file went elsewhere: $out"
ok "a link to an .exe and other files are left to xdg-open"

step "turn Wine off"
victorios-features disable wine >/tmp/wine.log 2>&1 || { tail -40 /tmp/wine.log; fail "disable wine"; }
dpkg-divert --list /usr/bin/xdg-open | grep -q . && fail "xdg-open still diverted"
[ "$(sha256sum /usr/bin/xdg-open | cut -c1-64)" = "$orig" ] || fail "xdg-open isn't the original"
[ -e /usr/share/applications/victorios-wine.desktop ] && fail ".desktop file left"
[ -e /usr/share/wine/mono ] && fail "Mono left"
cmp -s "$SRC/overlay/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list     || { diff "$SRC/overlay/etc/xdg/mimeapps.list" /etc/xdg/mimeapps.list; fail "mimeapps.list not as it was"; }
[ "$(cat /etc/xdg/kiorc)" = "$(printf '[Other]\nkept=1')" ] || { cat /etc/xdg/kiorc; fail "kiorc not as it was"; }
ok "xdg-open is the original again; nothing left behind"
printf '\nWINE TEST PASSED\n'
