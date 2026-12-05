#!/bin/sh
# Build the victorios-vram-boost package: sh vram-boost/build-deb.sh [outdir]
# Valve's VRAM management for graphics cards with little video memory (Linux 7.3 and newer):
# the game in front keeps its video memory, and what's in the background gives way.
#   dmemcg-booster (Valve, MIT): sets up the dmem cgroup controller and its limits
#   plasma-foreground-booster with kcgroups (KDE, LGPL-2.1+), from Natalie Vock's dmemcg
#   branch: tells it which app is in front
# Built from the upstream commits CachyOS packages, checked against their SHA-256.
# Needs network, curl, git, cargo, cmake, Qt 6 and KDE Frameworks 6 development packages
# (see the release workflow's setup line), dpkg-deb.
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
mkdir -p "$PKG"

DMEMCG_COMMIT=4305d7438ca81a5854fc1f62ead89eedd9fc0f0f       # 0.1.3
KCGROUPS_COMMIT=d106f1c8f44c1f231a9050b2bf82a34bb7d5db32     # dmemcg-experimental
KCGROUPS_SHA=0957045b4b6dea3697b3ab6700cf0a666913a63036f116ad3855622aa274b80f
BOOSTER_COMMIT=0553351dd13af58dcfccff52c930cc9bf719d928      # dmemcg-experimental
BOOSTER_SHA=eb7d6f2d79a8f753fa147cf6e999612e823179bcc5f623c6cb442d215ad57612

# github NAME REPO COMMIT SHA256 -> $TMP/NAME
github() {
    curl -fsSL "https://codeload.github.com/$2/tar.gz/$3" -o "$TMP/$1.tgz"
    echo "$4  $TMP/$1.tgz" | sha256sum -c --quiet - || { echo "$1: checksum mismatch" >&2; exit 1; }
    mkdir -p "$TMP/$1"
    tar -xzf "$TMP/$1.tgz" -C "$TMP/$1" --strip-components=1
}

echo "dmemcg-booster"
# Valve's GitLab archives aren't byte-stable, so this one is checked by its git commit
git init -q "$TMP/dmemcg-booster"
git -C "$TMP/dmemcg-booster" fetch -q --depth 1 https://gitlab.steamos.cloud/holo/dmemcg-booster.git "$DMEMCG_COMMIT"
git -C "$TMP/dmemcg-booster" -c advice.detachedHead=false checkout -q FETCH_HEAD
[ "$(git -C "$TMP/dmemcg-booster" rev-parse HEAD)" = "$DMEMCG_COMMIT" ] || { echo "dmemcg-booster: wrong commit" >&2; exit 1; }
(cd "$TMP/dmemcg-booster" && cargo build -q --locked --release)
install -D -m 755 "$TMP/dmemcg-booster/target/release/dmemcg-booster" "$PKG/usr/bin/dmemcg-booster"
install -D -m 644 "$TMP/dmemcg-booster/dmemcg-booster-system.service" "$PKG/usr/lib/systemd/system/dmemcg-booster-system.service"
install -D -m 644 "$TMP/dmemcg-booster/dmemcg-booster-user.service" "$PKG/usr/lib/systemd/user/dmemcg-booster-user.service"

echo "kcgroups"
github kcgroups pixelcluster/kcgroups "$KCGROUPS_COMMIT" "$KCGROUPS_SHA"
cmake -S "$TMP/kcgroups" -B "$TMP/kcgroups-build" -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_BUILD_TYPE=RelWithDebInfo \
    -DBUILD_WITH_QT6=ON -DBUILD_TESTING=OFF >/dev/null
cmake --build "$TMP/kcgroups-build" -j "$(nproc)" >/dev/null
DESTDIR=$PKG cmake --install "$TMP/kcgroups-build" >/dev/null

echo "plasma-foreground-booster"
github booster pixelcluster/kcgroups "$BOOSTER_COMMIT" "$BOOSTER_SHA"
# start after KWin, like CachyOS does: otherwise it can start before Wayland is there and stop
sed -i '/^PartOf=graphical-session.target/a After=plasma-core.target' "$TMP/booster/plasma-foreground-booster.service.in"
CMAKE_PREFIX_PATH=$PKG/usr cmake -S "$TMP/booster" -B "$TMP/booster-build" -DCMAKE_INSTALL_PREFIX=/usr \
    -DCMAKE_BUILD_TYPE=RelWithDebInfo -DBUILD_TESTING=OFF >/dev/null
cmake --build "$TMP/booster-build" -j "$(nproc)" >/dev/null
DESTDIR=$PKG cmake --install "$TMP/booster-build" >/dev/null

# headers and CMake files are for building against kcgroups; nobody here does
rm -rf "$PKG/usr/include" "$PKG"/usr/lib/*/cmake "$PKG/usr/mkspecs" "$PKG"/usr/lib/*/qt6/mkspecs
find "$PKG/usr/lib" -name '*.so' -type l -delete
find "$PKG" -type d -empty -delete
strip --strip-unneeded "$PKG/usr/bin/"* "$PKG"/usr/lib/*/*.so.* 2>/dev/null || true

doc=$PKG/usr/share/doc/victorios-vram-boost
mkdir -p "$doc"
cp "$TMP/dmemcg-booster/LICENSE" "$doc/LICENSE.dmemcg-booster"
cp "$TMP/kcgroups/LICENSES/"* "$doc/" 2>/dev/null || true
cat > "$doc/copyright" <<EOF
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: victorios-vram-boost
Source: https://github.com/VictoriousOS/victorios

Files: usr/bin/dmemcg-booster usr/lib/systemd/*/dmemcg-booster-*.service
Copyright: 2026 Valve Corporation
License: MIT
Comment: https://gitlab.steamos.cloud/holo/dmemcg-booster at $DMEMCG_COMMIT (0.1.3).
 The full license is in LICENSE.dmemcg-booster.

Files: *
Copyright: KDE contributors, Natalie Vock
License: LGPL-2.1-or-later
Comment: kcgroups and plasma-foreground-booster from Natalie Vock's dmemcg branch,
 https://github.com/pixelcluster/kcgroups at $KCGROUPS_COMMIT and $BOOSTER_COMMIT
 (upstream: https://invent.kde.org/libraries/kcgroups). The license texts are here.
EOF

# the libraries it links to (dpkg-shlibdeps wants a debian/control to sit next to)
mkdir -p "$TMP/debian"
: > "$TMP/debian/control"
# (the kcgroups library is in this package, so it needs no information about it)
libs=$(cd "$TMP" && dpkg-shlibdeps -O --ignore-missing-info -l"$PKG/usr/lib/x86_64-linux-gnu" \
    pkg/usr/bin/* pkg/usr/lib/x86_64-linux-gnu/*.so.* 2>"$TMP/shlibdeps.log" | sed -n 's/^shlibs:Depends=//p')
[ -n "$libs" ] || { cat "$TMP/shlibdeps.log" >&2; echo "dpkg-shlibdeps found nothing" >&2; exit 1; }
echo "depends: $libs"

mkdir -p "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<EOF
Package: victorios-vram-boost
Version: $VERSION
Architecture: amd64
Maintainer: VictoriOS contributors <noreply@victorios.invalid>
Section: games
Priority: optional
Depends: $libs, systemd
Conflicts: dmemcg-booster, kcgroups, plasma-foreground-booster
Description: Keeps video memory for the game in front (AMD and Intel graphics)
 Valve's VRAM management for graphics cards with little video memory: the game or app
 in front keeps its video memory, and apps in the background give way, so games stutter
 less when memory runs short. Needs Linux 7.3 or newer and the amdgpu or xe driver.
 .
 dmemcg-booster (Valve) and plasma-foreground-booster with kcgroups (KDE).
EOF
cat > "$PKG/DEBIAN/postinst" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = configure ]; then
    systemctl daemon-reload 2>/dev/null || true
    systemctl enable dmemcg-booster-system.service
    systemctl --global enable dmemcg-booster-user.service
    if [ -d /run/systemd/system ]; then systemctl restart dmemcg-booster-system.service || true; fi
fi
exit 0
EOF
cat > "$PKG/DEBIAN/prerm" <<'EOF'
#!/bin/sh
set -e
if [ "$1" = remove ]; then
    systemctl disable --now dmemcg-booster-system.service 2>/dev/null || true
    systemctl --global disable dmemcg-booster-user.service 2>/dev/null || true
fi
exit 0
EOF
chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/prerm"
echo "activate-noawait ldconfig" > "$PKG/DEBIAN/triggers"

mkdir -p "$OUT"
dpkg-deb -Zxz --root-owner-group --build "$PKG" "$OUT/victorios-vram-boost_${VERSION}_amd64.deb" >/dev/null
echo "built $OUT/victorios-vram-boost_${VERSION}_amd64.deb"
