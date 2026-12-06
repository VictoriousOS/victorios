#!/bin/sh
# Windows button order: OK before Cancel (and Yes before No), as on Windows.
# KDE (Qt) programs already put them this way; GNOME's GTK puts Cancel first. What can be
# switched without changing programs:
# - GTK 3 message boxes, with GTK's own setting gtk-alternative-button-order
#   (/etc/gtk-3.0/settings.ini; KDE's GTK settings in ~/.config don't set it).
# - GTK file Open and Save dialogs: GTK 3 (GTK_USE_PORTAL=1) and GTK 4 (GDK_DEBUG=portals)
#   ask the desktop portal for them, so they're KDE's, with Open/Save first. Firefox's
#   dialogs follow GTK_USE_PORTAL too.
# What can't be: GTK 3 dialogs that place their own buttons, GTK 4 (libadwaita) apps, and
# browsers' own prompts (Firefox, Waterfox, Chrome, Edge build the order in for Linux).
# The variables are set for the systemd user session (Plasma starts there) and for login
# shells (Plasma without systemd startup reads its environment from one).
FEATURE=windows-buttons
# shellcheck source=SCRIPTDIR/lib.sh
. "$(dirname "$0")/lib.sh"
GTK3=/etc/gtk-3.0/settings.ini
ENVD=/etc/environment.d/90-victorios-windows-buttons.conf
PROFILE=/etc/profile.d/victorios-windows-buttons.sh

case "$1" in
install)
    mkdir -p "$(dirname "$GTK3")" "$(dirname "$ENVD")" "$(dirname "$PROFILE")"
    ini "$GTK3" Settings on gtk-alternative-button-order=1
    cat > "$ENVD" <<'EOF'
# VictoriOS: KDE's Open and Save dialogs in GTK apps (OK before Cancel, as on Windows)
GTK_USE_PORTAL=1
GDK_DEBUG=portals
EOF
    cat > "$PROFILE" <<'EOF'
# VictoriOS: KDE's Open and Save dialogs in GTK apps (OK before Cancel, as on Windows)
export GTK_USE_PORTAL=1
export GDK_DEBUG=portals
EOF
    chmod 644 "$ENVD" "$PROFILE"
    log "takes effect for programs started after the next sign-in"
    ;;
remove)
    ini "$GTK3" Settings off gtk-alternative-button-order=1
    rm -f "$ENVD" "$PROFILE"
    ;;
status)
    grep -qx "gtk-alternative-button-order=1" "$GTK3" 2>/dev/null && [ -f "$ENVD" ] && [ -f "$PROFILE" ]
    ;;
*) exit 2 ;;
esac
