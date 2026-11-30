#!/bin/sh
# Turns real features on and off in a throwaway Ubuntu container (needs the internet;
# --privileged for Flatpak and for an offline network namespace):
#   docker run --rm --privileged -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/features-test.sh
# Covers every kind of feature: apt packages, a repo it adds (Edge), Flathub apps, scripts,
# DKMS drivers built against Ubuntu's kernel (xpadneo, xone), the offline queue, and the
# installer's job module.
set -eu
SRC=${VICTORIOS_SRC:-/src}
export DEBIAN_FRONTEND=noninteractive
step() { printf '\n== %s\n' "$*"; }
fail() { echo "FAIL: $*" >&2; exit 1; }
st() { victorios-features list | awk -v id="$1" '$2 == id { print $1 }'; }
expect() { s=$(st "$1"); [ "$s" = "$2" ] || fail "$1 is $s, expected $2"; echo "$1: $2"; }
apply() { victorios-features "$@" >"/tmp/f.log" 2>&1 || { tail -40 /tmp/f.log; fail "victorios-features $*"; }; }
installed() { dpkg-query -W -f '${Status}' "$1" 2>/dev/null | grep -q 'ok installed'; }

step "setup"
apt-get update -qq >/dev/null
apt-get install -y -qq dpkg-dev python3 flatpak curl gpg ca-certificates systemd util-linux >/dev/null
flatpak remote-add --system --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
sh "$SRC/features/build-deb.sh" /tmp/dist >/dev/null
apt-get install -y -qq /tmp/dist/victorios-features_*_all.deb >/dev/null
victorios-features list

step "apt feature (Distrobox): on, off; packages that were there before stay"
apt-get install -y -qq podman >/dev/null          # already installed before the feature
expect containers partial
apply enable containers
expect containers on
installed distrobox || fail "distrobox not installed"
apply disable containers
expect containers partial
installed podman || fail "podman was removed although it was there before"
installed distrobox && fail "distrobox still installed"

step "repo feature (Microsoft Edge): key checked, source added and removed again"
apply enable edge
expect edge on
[ -f /etc/apt/sources.list.d/victorios-microsoft-edge.sources ] || fail "edge source missing"
apply disable edge
expect edge off
[ ! -e /etc/apt/sources.list.d/victorios-microsoft-edge.sources ] || fail "edge source left behind"
installed microsoft-edge-stable && fail "edge still installed"

step "Flathub feature (Mission Center)"
apply enable mission-center
expect mission-center on
apply disable mission-center
expect mission-center off

step "script feature (automatic app updates)"
apply enable auto-updates
expect auto-updates on
systemctl -q is-enabled victorios-flatpak-update.timer || fail "timer not enabled"
apply disable auto-updates
expect auto-updates off

step "offline: queued, then carried out by apply-pending"
unshare -n victorios-features apply --queue-offline mission-center >/tmp/f.log 2>&1 || { cat /tmp/f.log; fail "offline apply"; }
grep -q "queued" /tmp/f.log || fail "not queued: $(cat /tmp/f.log)"
[ "$(victorios-features pending)" = mission-center ] || fail "queue: $(victorios-features pending)"
expect mission-center off
apply apply-pending
expect mission-center on
[ -z "$(victorios-features pending)" ] || fail "queue not emptied"

step "the installer's job: picks the Features page's choices out of the package list"
mkdir -p /tmp/fakecal
cat > /tmp/fakecal/libcalamares.py <<'EOF'
import subprocess
class _GS:
    def __init__(self): self.d = {}
    def value(self, k): return self.d.get(k)
    def insert(self, k, v): self.d[k] = v
globalstorage = _GS()
class utils:
    calls = []
    @staticmethod
    def target_env_call(cmd):
        utils.calls.append(cmd)
        return subprocess.call(cmd)
    debug = warning = staticmethod(print)
EOF
PYTHONPATH=/tmp/fakecal python3 - /usr/share/victorios/features/calamares/main.py <<'EOF' || fail "installer job"
import importlib.util, sys
import libcalamares as lc
lc.globalstorage.insert("packageOperations", [
    {"source": "packages", "try_install": ["language-pack-en"]},
    {"source": "netinstall@victorios", "try_install": ["hardinfo", {"package": "openrgb", "pre-script": "", "post-script": ""}]},
])
spec = importlib.util.spec_from_file_location("job", sys.argv[1])
job = importlib.util.module_from_spec(spec)
spec.loader.exec_module(job)
assert job.run() is None
assert lc.globalstorage.value("packageOperations") == [{"source": "packages", "try_install": ["language-pack-en"]}]
assert lc.utils.calls == [["victorios-features", "apply", "--queue-offline", "hardinfo", "openrgb"]], lc.utils.calls
EOF
expect hardinfo on
expect openrgb on

step "DKMS drivers (xpadneo, xone) against Ubuntu's kernel"
apt-get install -y -qq --no-install-recommends linux-image-generic >/tmp/k.log 2>&1 || { tail /tmp/k.log; fail "kernel"; }
echo "kernels: $(ls /lib/modules)"
apply enable xpadneo
expect xpadneo on
find /lib/modules -name 'hid-xpadneo.ko*' | grep -q . || fail "hid-xpadneo module not built"
apply enable xone
expect xone on
find /lib/modules -name 'xone_dongle.ko*' | grep -q . || fail "xone modules not built"
ls /lib/firmware/xone_dongle_*.bin >/dev/null || fail "xone firmware missing"
apply disable xone
expect xone off
apply disable xpadneo
expect xpadneo off
find /lib/modules -name 'hid-xpadneo.ko*' | grep -q . && fail "hid-xpadneo left behind"

step "features that can't be turned off say so"
victorios-features disable drivers >/tmp/f.log 2>&1 && fail "drivers turned off"
grep -q "can't be turned off" /tmp/f.log || fail "$(cat /tmp/f.log)"

printf '\nALL OK\n'
