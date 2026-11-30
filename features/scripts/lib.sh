# Shared by the feature scripts: sh scripts/<id>.sh install | remove | status
set -eu
# shellcheck disable=SC2034 # used by the scripts that source this file
STATE=${VICTORIOS_FEATURES_STATE:-/var/lib/victorios/features}
export DEBIAN_FRONTEND=noninteractive

log() { printf '[%s] %s\n' "$FEATURE" "$*"; }
die() { printf '[%s] %s\n' "$FEATURE" "$*" >&2; exit 1; }

apt_install() { apt-get install -y -q "$@"; }

# Every kernel installed in /lib/modules (in the installer's chroot this isn't uname -r's).
kernels() { for d in /lib/modules/*/; do [ -d "$d/kernel" ] && basename "$d"; done; }

# Build tools and the headers of every installed kernel, for DKMS drivers.
dkms_prereqs() {
    apt-get update -q
    pkgs="dkms build-essential"
    for k in $(kernels); do pkgs="$pkgs linux-headers-$k"; done
    # shellcheck disable=SC2086
    apt_install $pkgs
}

# fetch URL SHA256 DIR: download a tarball, check it, unpack it into DIR (made empty).
fetch() {
    tmp=$(mktemp)
    curl -fsSL "$1" -o "$tmp" || die "download failed: $1"
    echo "$2  $tmp" | sha256sum -c --quiet - || { rm -f "$tmp"; die "checksum mismatch: $1"; }
    rm -rf "$3"
    mkdir -p "$3"
    tar -xzf "$tmp" -C "$3" --strip-components=1
    rm -f "$tmp"
}

# dkms_install MODULE VERSION: build and install for every installed kernel.
dkms_install() {
    for k in $(kernels); do
        log "building $1 $2 for $k"
        dkms install -m "$1" -v "$2" -k "$k" --force || {
            cat "/var/lib/dkms/$1/$2/build/make.log" >&2 2>/dev/null || true
            die "$1 didn't build for kernel $k"
        }
    done
}

dkms_has() { dkms status -m "$1" -v "$2" 2>/dev/null | grep -q installed; }

# Every person's account (uid 1000-59999), for adding them to a group.
human_users() { awk -F: '$3 >= 1000 && $3 < 60000 { print $1 }' /etc/passwd; }
