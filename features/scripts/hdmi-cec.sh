#!/bin/sh
# HDMI-CEC: a systemd sleep hook that puts the TV in standby when the computer sleeps and
# wakes it (and makes this computer the active input) when the computer wakes up. Uses the
# kernel's CEC devices (/dev/cec*): graphics cards and adapters that support CEC.
FEATURE=hdmi-cec
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
HOOK=/usr/lib/systemd/system-sleep/victorios-cec

case "$1" in
install)
    mkdir -p "$(dirname "$HOOK")"
    cat > "$HOOK" <<'HOOK'
#!/bin/sh
# Installed by the VictoriOS feature "TV control (HDMI-CEC)".
# $1 is "pre" (going to sleep) or "post" (waking up).
command -v cec-ctl >/dev/null || exit 0
for dev in /dev/cec*; do
    [ -e "$dev" ] || continue
    cec-ctl -d "$dev" --playback -S >/dev/null 2>&1 || true
    case "$1" in
    pre) cec-ctl -d "$dev" --to 0 --standby >/dev/null 2>&1 || true ;;
    post)
        cec-ctl -d "$dev" --to 0 --image-view-on >/dev/null 2>&1 || true
        cec-ctl -d "$dev" --to 0 --active-source phys-addr="$(cec-ctl -d "$dev" | sed -n 's/.*Physical Address *: *//p' | head -1)" >/dev/null 2>&1 || true
        ;;
    esac
done
exit 0
HOOK
    chmod 755 "$HOOK"
    ;;
remove) rm -f "$HOOK" ;;
status) [ -x "$HOOK" ] ;;
*) exit 2 ;;
esac
