#!/bin/sh
# The "OK before Cancel" feature, in a throwaway Ubuntu container:
#   docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/windows-buttons-test.sh
# A real GTK 3 message box puts OK first with it on and Cancel first without; GTK apps get
# the variables that send their Open and Save dialogs to the desktop portal (KDE's), in the
# systemd user session and in login shells. Turning it off leaves settings.ini as it was.
set -eu
SRC=${VICTORIOS_SRC:-/src}
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok   $*"; }

step "setup"
apt-get update -qq >/dev/null
apt-get install -y -qq dpkg-dev python3 python3-gi gir1.2-gtk-3.0 xvfb xauth systemd flatpak curl gpg \
    ca-certificates >/tmp/setup.log 2>&1 || { tail -30 /tmp/setup.log; fail setup; }
sh "$SRC/features/build-deb.sh" /tmp/dist >/dev/null
apt-get install -y -qq /tmp/dist/victorios-features_*_all.deb >/dev/null
mkdir -p /etc/gtk-3.0
printf '[Settings]\ngtk-theme-name=Breeze\n' > /etc/gtk-3.0/settings.ini     # someone's own GTK settings stay
cp /etc/gtk-3.0/settings.ini /tmp/settings.before
id tester >/dev/null 2>&1 || useradd -m -s /bin/sh tester

cat > /tmp/order.py <<'EOF'
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk, GLib
d = Gtk.MessageDialog(buttons=Gtk.ButtonsType.OK_CANCEL, text="Save changes?")
def measure():
    ok = d.get_widget_for_response(Gtk.ResponseType.OK).get_allocation().x
    cancel = d.get_widget_for_response(Gtk.ResponseType.CANCEL).get_allocation().x
    print("OK-first" if ok < cancel else "Cancel-first")
    Gtk.main_quit()
    return False
d.show_all()
GLib.timeout_add(700, measure)
Gtk.main()
EOF
order() { su - tester -c "xvfb-run -a python3 /tmp/order.py" 2>/dev/null; }
[ "$(order)" = Cancel-first ] || fail "GTK's own order isn't Cancel first ($(order))"
ok "without the feature, GTK puts Cancel first"

step "turn it on"
victorios-features enable windows-buttons >/tmp/on.log 2>&1 || { cat /tmp/on.log; fail "enable"; }
victorios-features list | grep -E '^on +windows-buttons\b' >/dev/null || { victorios-features list | grep windows-buttons; fail "it isn't on"; }
[ "$(order)" = OK-first ] || fail "a GTK message box still puts Cancel first ($(order))"
ok "a GTK message box puts OK first"
grep -qx 'gtk-theme-name=Breeze' /etc/gtk-3.0/settings.ini || fail "settings.ini lost its other settings"
# shellcheck disable=SC2016
login=$(su - tester -c 'echo "$GTK_USE_PORTAL $GDK_DEBUG"')
[ "$login" = "1 portals" ] || fail "a login shell gets '$login'"
gen=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
if ! "$gen" | grep -qx GTK_USE_PORTAL=1 || ! "$gen" | grep -qx GDK_DEBUG=portals; then
    "$gen"; fail "the systemd user session doesn't get the portal variables"
fi
ok "GTK apps' Open and Save dialogs go to the portal (login shells and the systemd user session)"

step "turn it off"
victorios-features disable windows-buttons >/tmp/off.log 2>&1 || { cat /tmp/off.log; fail "disable"; }
cmp -s /etc/gtk-3.0/settings.ini /tmp/settings.before || { cat /etc/gtk-3.0/settings.ini; fail "settings.ini isn't as it was"; }
[ "$(order)" = Cancel-first ] || fail "still $(order) after turning it off"
[ ! -e /etc/environment.d/90-victorios-windows-buttons.conf ] && [ ! -e /etc/profile.d/victorios-windows-buttons.sh ] \
    || fail "the portal variables are still set"
ok "off: GTK's order and settings.ini are back as they were"
echo; echo "ALL OK"
