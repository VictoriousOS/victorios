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

# ini FILE SECTION on|off KEY=VALUE...: on sets each key in [SECTION] (replacing its value);
# off removes those exact lines (a value someone changed since stays). Everything else in
# the file is kept; an emptied section, or file, goes.
ini() {
    python3 - "$@" <<'PY'
import os, sys
path, section, act, *pairs = sys.argv[1:]
head = "[%s]" % section
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
sections, cur = [], [None, []]
for l in lines:
    if l.startswith("["):
        sections.append(cur)
        cur = [l, []]
    else:
        cur[1].append(l)
sections.append(cur)
mine = next((s for s in sections if s[0] == head), None)
if mine is None:
    mine = [head, []]
    sections.append(mine)
keys = {p.split("=", 1)[0] for p in pairs}
if act == "on":
    mine[1] = [l for l in mine[1] if l.split("=", 1)[0] not in keys]
    while mine[1] and not mine[1][-1].strip():
        mine[1].pop()
    mine[1] += pairs
else:
    mine[1] = [l for l in mine[1] if l not in pairs]
if not any(l.strip() for l in mine[1]):
    sections.remove(mine)
out = []
for h, body in sections:
    out += ([h] if h else []) + body
text = "\n".join(out).strip()
if text:
    open(path, "w", encoding="utf-8").write(text + "\n")
elif os.path.exists(path):
    os.remove(path)
PY
}
