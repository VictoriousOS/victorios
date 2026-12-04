#!/bin/sh
# Build the VictoriOS ISO by remastering the official Kubuntu ISO:
#   unpack its root filesystem, run hooks/[0-9]*.sh inside it, pack it again,
#   and write a new ISO that boots exactly like the original (same boot setup).
#
#   sudo sh build.sh [--iso kubuntu.iso]
#   docker run --rm --privileged -v "$PWD/../..:/r" -w /r/winnux/victorios ubuntu:26.04 sh build.sh
#   (mounting the repos folder, so ../victorios-controlpanel, ../victorios-hub and
#   ../../WinnuxFileExplorer are built in)
#
# Without --iso, the newest Kubuntu point release is downloaded to cache/ and its
# SHA256 checked. The ISO lands in out/. Needs root, ~25 GB free in $WORK and network.
# $WORK must be a Linux filesystem (not a Windows/macOS bind mount), so it defaults
# to /var/tmp, which inside Docker is the container's own disk.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/config/victorios.conf"
WORK=${WORK:-/var/tmp/victorios-build}
OUT=${OUT:-$HERE/out}
CACHE=${CACHE:-$HERE/cache}
ISO=

while [ $# -gt 0 ]; do
    case "$1" in
        --iso) ISO=$2; shift 2 ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

step() { printf '\n== %s\n' "$*"; }
die() { echo "build.sh: $*" >&2; exit 1; }
[ "$(id -u)" -eq 0 ] || die "run as root"

step "build tools"
need=
for tool in xorriso:xorriso unsquashfs:squashfs-tools mksquashfs:squashfs-tools curl:curl md5sum:coreutils python3:python3 dpkg-deb:dpkg-dev; do
    command -v "${tool%%:*}" >/dev/null || need="$need ${tool#*:}"
done
if [ -n "$need" ]; then
    apt-get update -qq
    # shellcheck disable=SC2086
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq ca-certificates $need >/dev/null
fi

if [ -z "$ISO" ]; then
    step "base ISO"
    mkdir -p "$CACHE"
    curl -fsSL "$BASE_ISO_DIR/SHA256SUMS" -o "$CACHE/SHA256SUMS"
    # Lines look like "<sha256> *kubuntu-26.04.1-desktop-amd64.iso"; take the newest point release.
    line=$(sed 's/ \*/ /' "$CACHE/SHA256SUMS" | while read -r sum name; do
        # shellcheck disable=SC2254
        case "$name" in $BASE_ISO_GLOB) echo "$name $sum" ;; esac
    done | sort -V | tail -1)
    [ -n "$line" ] || die "no ISO matching $BASE_ISO_GLOB in $BASE_ISO_DIR/SHA256SUMS"
    name=${line% *}; sum=${line#* }
    ISO=$CACHE/$name
    if [ ! -f "$ISO" ] || ! echo "$sum  $ISO" | sha256sum -c --quiet - 2>/dev/null; then
        echo "downloading $name"
        curl -fL --progress-bar "$BASE_ISO_DIR/$name" -o "$ISO.part"
        mv "$ISO.part" "$ISO"
        echo "$sum  $ISO" | sha256sum -c --quiet - || die "$name: SHA256 mismatch"
    fi
fi
[ -f "$ISO" ] || die "no such ISO: $ISO"
echo "base: $ISO"

step "unpack"
rm -rf "$WORK"
mkdir -p "$WORK"
xorriso -osirrox on -indev "$ISO" \
    -extract /casper/filesystem.squashfs "$WORK/filesystem.squashfs" \
    -extract /casper/initrd "$WORK/initrd" \
    -extract /md5sum.txt "$WORK/md5sum.txt" \
    -extract /boot/grub/grub.cfg "$WORK/grub.cfg" \
    -extract /boot/grub/loopback.cfg "$WORK/loopback.cfg" \
    -extract /.disk/info "$WORK/info" 2>/dev/null
chmod u+w "$WORK"/*
ROOT=$WORK/root
unsquashfs -q -d "$ROOT" "$WORK/filesystem.squashfs"
rm "$WORK/filesystem.squashfs"
modules_before=$(ls "$ROOT/lib/modules")

step "VictoriOS packages"
# victorios-features and victorios-themes from this repo, and the VictoriOS apps from the repos next to it when
# they are there (../victorios-controlpanel, ../victorios-hub). They land in packages/,
# which hooks/30-packages.sh installs. Each is built from a copy, so a checkout's own
# node_modules or build folders (maybe from another OS) are never used or changed.
mkdir -p "$HERE/packages"
rm -f "$HERE"/packages/victorios-*.deb "$HERE"/packages/winnux-*.deb "$HERE"/packages/winnuxexplorer_*.deb "$HERE"/packages/kubuntu-installer-prompt_*.deb
sh "$HERE/features/build-deb.sh" "$HERE/packages"
sh "$HERE/themes/build-deb.sh" "$HERE/packages"
copy_repo() {   # copy_repo NAME -> path of a clean copy in $WORK
    mkdir -p "$WORK/pkgsrc/$1"
    tar -C "$HERE/../$1" --exclude=.git --exclude=node_modules --exclude=dist --exclude=dist-deb \
        --exclude=release --exclude=build --exclude=shots -cf - . | tar -C "$WORK/pkgsrc/$1" -xf -
    echo "$WORK/pkgsrc/$1"
}
if [ -f "$HERE/../victorios-controlpanel/build-deb.sh" ]; then
    command -v python3 >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq python3 >/dev/null
    src=$(copy_repo victorios-controlpanel)
    (cd "$src" && sh build-deb.sh >/dev/null)
    cp "$src"/dist/victorios-controlpanel_*_all.deb "$HERE/packages/"
else
    echo "no ../victorios-controlpanel: building without the Control Panel"
fi
if [ -f "$HERE/../victorios-hub/build-deb.sh" ]; then
    command -v npm >/dev/null || DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nodejs npm >/dev/null
    src=$(copy_repo victorios-hub)
    sh "$src/build-deb.sh" "$HERE/packages" >"$WORK/hub-build.log" 2>&1 || { tail -30 "$WORK/hub-build.log"; die "victorios-hub build failed"; }
else
    echo "no ../victorios-hub: building without the VictoriOS Hub"
fi
if [ -f "$HERE/../victorios-taskbar/build-deb.sh" ]; then
    src=$(copy_repo victorios-taskbar)
    # shellcheck disable=SC2046 # one argument per package
    DEBIAN_FRONTEND=noninteractive apt-get install -y -qq $(cat "$src/deps.txt") >/dev/null
    sh "$src/build-deb.sh" "$HERE/packages" >"$WORK/taskbar-build.log" 2>&1 || { tail -30 "$WORK/taskbar-build.log"; die "victorios-taskbar build failed"; }
else
    echo "no ../victorios-taskbar: building without the VictoriOS taskbar"
fi
# the live-session launcher (Try / Install VictoriOS), replacing Kubuntu's
if [ -f "$HERE/../victorios-installer-prompt/build-deb.sh" ]; then
    src=$(copy_repo victorios-installer-prompt)
    sh "$src/build-deb.sh" "$HERE/packages" >"$WORK/prompt-build.log" 2>&1 || { tail -30 "$WORK/prompt-build.log"; die "launcher build failed"; }
else
    echo "no ../victorios-installer-prompt: keeping Kubuntu's live-session launcher"
fi
# the Start menu and UAC (../winnux-startmenu, ../vic-uac)
for r in winnux-startmenu vic-uac; do
    if [ -f "$HERE/../$r/build-deb.sh" ]; then
        src=$(copy_repo "$r")
        (cd "$src" && sh build-deb.sh >/dev/null)
        cp "$src"/dist/"$r"_*_all.deb "$HERE/packages/"
    else
        echo "no ../$r: building without it"
    fi
done
# Winnux Explorer is built by its own Docker pipeline (npm run package:linux in that repo);
# take its newest .deb. It lives next to the winnux folder, not in it.
explorer=
for d in "$HERE/../WinnuxFileExplorer" "$HERE/../../WinnuxFileExplorer"; do
    for f in "$d"/dist/linux/x64/winnuxexplorer_*_amd64.deb; do
        [ -f "$f" ] && explorer=$f
    done
done
if [ -n "$explorer" ]; then
    cp "$explorer" "$HERE/packages/"
else
    echo "no Winnux Explorer .deb (WinnuxFileExplorer/dist/linux/x64): building without it"
fi
ls -l "$HERE"/packages/*.deb

step "hooks"
# Everything below is undone by unprepare, also when a hook fails.
SRC=/victorios-src
prepare() {
    mount -t proc proc "$ROOT/proc"
    mount -t sysfs sys "$ROOT/sys"
    mount --bind /dev "$ROOT/dev"
    mount --bind /dev/pts "$ROOT/dev/pts"
    mkdir -p "$ROOT$SRC"
    mount --bind "$HERE" "$ROOT$SRC"
    mount -o remount,bind,ro "$ROOT$SRC"
    # The image's resolv.conf is a symlink into /run; keep it, use the host's DNS meanwhile.
    mv "$ROOT/etc/resolv.conf" "$ROOT/etc/resolv.conf.victorios"
    cp -L /etc/resolv.conf "$ROOT/etc/resolv.conf"
    # Packages must not start services inside the build.
    printf '#!/bin/sh\nexit 101\n' > "$ROOT/usr/sbin/policy-rc.d"
    chmod 0755 "$ROOT/usr/sbin/policy-rc.d"
    # The live image has an apt source for its own CD (file:/cdrom), which only exists when
    # it runs from the ISO: switch it off meanwhile (the originals come back in unprepare;
    # the installer removes it from installed systems).
    (cd "$ROOT" && for f in etc/apt/sources.list etc/apt/sources.list.d/*; do
        if [ -f "$f" ] && grep -q "/cdrom" "$f"; then
            mkdir -p "$CDROM_BACKUP"
            cp -p --parents "$f" "$CDROM_BACKUP/"
            python3 - "$f" <<'EOF'
import sys
path = sys.argv[1]
text = open(path).read()
if path.endswith(".sources"):
    # deb822: switch off the stanzas that point at the CD
    out = []
    for stanza in text.split("\n\n"):
        if "/cdrom" in stanza and "Enabled:" not in stanza:
            stanza = stanza.rstrip("\n") + "\nEnabled: no"
        out.append(stanza)
    text = "\n\n".join(out)
else:
    text = "\n".join("# " + l if "/cdrom" in l and not l.lstrip().startswith("#") else l
                     for l in text.split("\n"))
open(path, "w").write(text)
EOF
        fi
    done)
}
CDROM_BACKUP=$WORK/cdrom-sources
unprepare() {
    for m in "$SRC" /dev/pts /dev /sys /proc; do
        if mountpoint -q "$ROOT$m"; then umount "$ROOT$m" || umount -l "$ROOT$m"; fi
    done
    if [ -e "$ROOT/etc/resolv.conf.victorios" ] || [ -L "$ROOT/etc/resolv.conf.victorios" ]; then
        rm -f "$ROOT/etc/resolv.conf"
        mv "$ROOT/etc/resolv.conf.victorios" "$ROOT/etc/resolv.conf"
    fi
    rm -f "$ROOT/usr/sbin/policy-rc.d"
    if [ -d "$CDROM_BACKUP" ]; then
        cp -a "$CDROM_BACKUP/." "$ROOT/"
        rm -rf "$CDROM_BACKUP"
    fi
}
trap unprepare EXIT
prepare
for hook in "$HERE"/hooks/[0-9]*.sh; do
    echo "-- $(basename "$hook")"
    chroot "$ROOT" /usr/bin/env VICTORIOS_SRC="$SRC" /bin/sh "$SRC/hooks/$(basename "$hook")"
done
unprepare
trap - EXIT
rmdir "$ROOT$SRC"
# Only now, with nothing mounted inside the image, is it safe to empty its temp dirs.
find "$ROOT/tmp" "$ROOT/var/tmp" -mindepth 1 -delete
[ "$(ls "$ROOT/lib/modules")" = "$modules_before" ] \
    || die "the hooks changed the kernel; the ISO's /casper/vmlinuz and initrd would no longer match"

step "pack"
mksquashfs "$ROOT" "$WORK/filesystem.squashfs" -noappend -comp xz -no-progress >/dev/null
sed -i "s/$BASE_NAME/VictoriOS/g" "$WORK/grub.cfg" "$WORK/loopback.cfg"
base_label=$(cat "$WORK/info")
printf 'VictoriOS %s (built on %s)\n' "$VICTORIOS_VERSION" "$base_label" > "$WORK/info"

# md5sum.txt lists "<md5>  ./<path>"; refresh the files that changed.
set_md5() {
    sum=$(md5sum "$1" | cut -d' ' -f1)
    awk -v p="./$2" -v s="$sum" '$2 == p { $0 = s "  " p } { print }' "$WORK/md5sum.txt" > "$WORK/md5sum.new"
    mv "$WORK/md5sum.new" "$WORK/md5sum.txt"
}
set_md5 "$WORK/filesystem.squashfs" casper/filesystem.squashfs
set_md5 "$WORK/grub.cfg" boot/grub/grub.cfg
set_md5 "$WORK/loopback.cfg" boot/grub/loopback.cfg
set_md5 "$WORK/info" .disk/info
# The ISO's /casper/initrd is the image's own /boot/initrd.img. Hooks that change what goes in it
# (the VictoriOS boot screen) rebuild that one, so the live session starts with it too.
kver=$(ls "$ROOT/lib/modules")
if ! cmp -s "$ROOT/boot/initrd.img-$kver" "$WORK/initrd"; then
    echo "the hooks rebuilt the initrd: using it for the live session"
    cp "$ROOT/boot/initrd.img-$kver" "$WORK/initrd"
    set_md5 "$WORK/initrd" casper/initrd
fi

step "ISO"
mkdir -p "$OUT"
out=$OUT/victorios-$VICTORIOS_VERSION-amd64.iso
rm -f "$out"
xorriso -indev "$ISO" -outdev "$out" \
    -map "$WORK/filesystem.squashfs" /casper/filesystem.squashfs \
    -map "$WORK/md5sum.txt" /md5sum.txt \
    -map "$WORK/grub.cfg" /boot/grub/grub.cfg \
    -map "$WORK/loopback.cfg" /boot/grub/loopback.cfg \
    -map "$WORK/info" /.disk/info \
    -map "$WORK/initrd" /casper/initrd \
    -boot_image any replay 2>&1 | grep -iE 'error|fail' && die "xorriso failed"
[ -s "$out" ] || die "xorriso wrote no ISO"
(cd "$OUT" && sha256sum "$(basename "$out")" > "$(basename "$out").sha256")
rm -rf "$WORK"
echo "built $out"
