#!/bin/sh
# Build the victorios-features package: sh features/build-deb.sh [outdir]
# Needs dpkg-deb (and python3 to check the catalog).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=SCRIPTDIR/../config/victorios.conf
. "$HERE/../config/victorios.conf"
OUT=${1:-$HERE/../dist}
VERSION=$VICTORIOS_VERSION
PKG=$(mktemp -d)
trap 'rm -rf "$PKG"' EXIT

python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$HERE/catalog.json"

install -D -m 755 "$HERE/victorios-features" "$PKG/usr/bin/victorios-features"
install -D -m 644 "$HERE/catalog.json" "$PKG/usr/share/victorios/features/catalog.json"
for s in "$HERE"/scripts/*.sh; do
    install -D -m 644 "$s" "$PKG/usr/share/victorios/features/scripts/$(basename "$s")"
done
for s in "$HERE"/scripts/files/*; do
    install -D -m 644 "$s" "$PKG/usr/share/victorios/features/scripts/files/$(basename "$s")"
done
for s in "$HERE"/i18n/*.json; do
    [ -e "$s" ] || continue
    install -D -m 644 "$s" "$PKG/usr/share/victorios/features/i18n/$(basename "$s")"
done
install -D -m 644 "$HERE/calamares/module.desc" "$PKG/usr/share/victorios/features/calamares/module.desc"
install -D -m 644 "$HERE/calamares/main.py" "$PKG/usr/share/victorios/features/calamares/main.py"
for u in "$HERE"/systemd/*; do
    install -D -m 644 "$u" "$PKG/usr/lib/systemd/system/$(basename "$u")"
done
install -D -m 644 "$HERE/polkit/org.victorios.features.policy" \
    "$PKG/usr/share/polkit-1/actions/org.victorios.features.policy"
mkdir -p "$PKG/var/lib/victorios/features"

mkdir -p "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<EOF
Package: victorios-features
Version: $VERSION
Architecture: all
Maintainer: VictoriOS contributors <noreply@victorios.invalid>
Section: admin
Priority: optional
Depends: python3, apt, dpkg, curl, ca-certificates, gpg, flatpak, systemd
Recommends: ubuntu-drivers-common, polkitd, victorios-hub
Description: VictoriOS optional features
 Turns optional parts of VictoriOS on or off: Steam and gaming tools, controller
 drivers, Wine, Android apps and more. Used by the installer's Features page and
 by the VictoriOS Hub app (victorios-hub).
EOF
cat > "$PKG/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ] && [ -d /run/systemd/system ]; then
    systemctl daemon-reload || true
fi
# The retry timer is always on; it does nothing while the queue is empty.
systemctl enable victorios-features-pending.timer >/dev/null 2>&1 || true
exit 0
EOF
cat > "$PKG/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
    systemctl disable victorios-features-pending.timer victorios-flatpak-update.timer >/dev/null 2>&1 || true
fi
exit 0
EOF
chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/prerm"

mkdir -p "$OUT"
dpkg-deb --root-owner-group --build "$PKG" "$OUT/victorios-features_${VERSION}_all.deb" >/dev/null
echo "built $OUT/victorios-features_${VERSION}_all.deb"
