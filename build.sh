#!/bin/sh
# Build the VictoriOS ISO by remastering the official Kubuntu ISO:
#   unpack its root filesystem, run hooks/[0-9]*.sh inside it, pack it again,
#   and write a new ISO that boots exactly like the original (same boot setup).
#
#   sudo sh build.sh [--iso kubuntu.iso]
#   docker run --rm --privileged -v "$PWD:/src" -w /src ubuntu:26.04 sh build.sh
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
for tool in xorriso:xorriso unsquashfs:squashfs-tools mksquashfs:squashfs-tools curl:curl md5sum:coreutils; do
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
    -extract /md5sum.txt "$WORK/md5sum.txt" \
    -extract /boot/grub/grub.cfg "$WORK/grub.cfg" \
    -extract /boot/grub/loopback.cfg "$WORK/loopback.cfg" \
    -extract /.disk/info "$WORK/info" 2>/dev/null
chmod u+w "$WORK"/*
ROOT=$WORK/root
unsquashfs -q -d "$ROOT" "$WORK/filesystem.squashfs"
rm "$WORK/filesystem.squashfs"
modules_before=$(ls "$ROOT/lib/modules")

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
}
unprepare() {
    for m in "$SRC" /dev/pts /dev /sys /proc; do
        if mountpoint -q "$ROOT$m"; then umount "$ROOT$m" || umount -l "$ROOT$m"; fi
    done
    if [ -e "$ROOT/etc/resolv.conf.victorios" ] || [ -L "$ROOT/etc/resolv.conf.victorios" ]; then
        rm -f "$ROOT/etc/resolv.conf"
        mv "$ROOT/etc/resolv.conf.victorios" "$ROOT/etc/resolv.conf"
    fi
    rm -f "$ROOT/usr/sbin/policy-rc.d"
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

# md5sum.txt lists "<md5>  ./<path>"; refresh the four files that changed.
set_md5() {
    sum=$(md5sum "$1" | cut -d' ' -f1)
    awk -v p="./$2" -v s="$sum" '$2 == p { $0 = s "  " p } { print }' "$WORK/md5sum.txt" > "$WORK/md5sum.new"
    mv "$WORK/md5sum.new" "$WORK/md5sum.txt"
}
set_md5 "$WORK/filesystem.squashfs" casper/filesystem.squashfs
set_md5 "$WORK/grub.cfg" boot/grub/grub.cfg
set_md5 "$WORK/loopback.cfg" boot/grub/loopback.cfg
set_md5 "$WORK/info" .disk/info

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
    -boot_image any replay 2>&1 | grep -iE 'error|fail' && die "xorriso failed"
[ -s "$out" ] || die "xorriso wrote no ISO"
(cd "$OUT" && sha256sum "$(basename "$out")" > "$(basename "$out").sha256")
rm -rf "$WORK"
echo "built $out"
