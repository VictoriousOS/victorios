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

step "repo with a binary key (Waydroid): apt can read it, and apt-get update still works"
# Waydroid publishes a binary key; saved as .asc, apt failed with NO_PUBKEY and every later
# apt-get update broke, taking the other features (Distrobox) down with it
apply enable waydroid
expect waydroid on
ls /etc/apt/keyrings/victorios-waydroid.*
[ -f /etc/apt/keyrings/victorios-waydroid.gpg ] || fail "waydroid key not saved as .gpg"
apt-get update 2>&1 | tee /tmp/u.log | grep -E "NO_PUBKEY|^E:" && fail "apt-get update fails after Waydroid"
# a source left by the old version (binary key saved as .asc) is repaired
mv /etc/apt/keyrings/victorios-waydroid.gpg /etc/apt/keyrings/victorios-waydroid.asc
sed -i 's/victorios-waydroid.gpg/victorios-waydroid.asc/' /etc/apt/sources.list.d/victorios-waydroid.sources
apt-get update 2>&1 | grep -q NO_PUBKEY || fail "the simulated broken key didn't break apt"
apply enable waydroid
[ ! -e /etc/apt/keyrings/victorios-waydroid.asc ] || fail "the broken .asc key wasn't replaced"
apt-get update 2>&1 | grep -E "NO_PUBKEY|^E:" && fail "apt-get update still fails"
apply enable containers
installed distrobox || fail "distrobox not installed after Waydroid"
apply disable containers
apply disable waydroid
[ ! -e /etc/apt/sources.list.d/victorios-waydroid.sources ] || fail "waydroid source left behind"
ls /etc/apt/keyrings/victorios-waydroid.* 2>/dev/null && fail "waydroid key left behind"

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
find /lib/modules -name 'xpad-noone.ko*' | grep -q . || fail "xpad-noone (Xbox 360 controllers) not built"
grep -qx xpad-noone /etc/modules-load.d/xpad-noone.conf || fail "xpad-noone not loaded at boot"
ls /lib/firmware/xone_dongle_*.bin >/dev/null || fail "xone firmware missing"
apply disable xone
expect xone off
apply disable xpadneo
expect xpadneo off
find /lib/modules -name 'hid-xpadneo.ko*' | grep -q . && fail "hid-xpadneo left behind"

step "features that can't be turned off say so"
victorios-features disable drivers >/tmp/f.log 2>&1 && fail "drivers turned off"
grep -q "can't be turned off" /tmp/f.log || fail "$(cat /tmp/f.log)"

step "release .deb feature (LACT): checksum-checked, installed, service on; removed again"
apply enable lact
expect lact on
installed lact || fail "lact not installed"
systemctl -q is-enabled lactd.service || fail "lactd not enabled"
apply disable lact
expect lact off
installed lact && fail "lact still installed"

step "TV control (HDMI-CEC), live wallpapers"
apply enable hdmi-cec
expect hdmi-cec on
[ -x /usr/lib/systemd/system-sleep/victorios-cec ] || fail "CEC sleep hook"
apply enable live-wallpapers
expect live-wallpapers on
python3 -c 'import json; d=json.load(open("/usr/share/plasma/wallpapers/luisbocanegra.smart.video.wallpaper.reborn/metadata.json")); assert d["KPackageStructure"] == "Plasma/Wallpaper"' \
    || fail "video wallpaper plugin"
apply disable live-wallpapers
# its media packages may have been on the system already (kept), so "partial" is fine
[ "$(st live-wallpapers)" != on ] || fail "live-wallpapers still on"
[ ! -e /usr/share/plasma/wallpapers/luisbocanegra.smart.video.wallpaper.reborn ] || fail "video wallpaper plugin left behind"

step "OBS game capture: obs-vkcapture built and installed for system games, then removed"
sh /usr/share/victorios/features/scripts/obs-vkcapture.sh install >/tmp/vk.log 2>&1 || { tail -30 /tmp/vk.log; fail "obs-vkcapture build"; }
[ -x /usr/bin/obs-gamecapture ] || fail "obs-gamecapture missing"
ls /usr/share/vulkan/implicit_layer.d/*obs* >/dev/null 2>&1 || fail "Vulkan capture layer missing"
sh /usr/share/victorios/features/scripts/obs-vkcapture.sh remove
[ ! -e /usr/bin/obs-gamecapture ] || fail "obs-gamecapture left behind"

step "needs, hardware and translations (a small offline catalog)"
cat="$(mktemp -d)"
mkdir -p "$cat/scripts"
cp /usr/share/victorios/features/scripts/lib.sh "$cat/scripts/"
for s in base addon gpu; do
    # shellcheck disable=SC2016 # the $ belong to the script being written
    printf '#!/bin/sh\nm=/tmp/feat-%s\ncase "$1" in install) touch $m ;; remove) rm -f $m ;; status) [ -e $m ] ;; esac\n' "$s" > "$cat/scripts/$s.sh"
done
cat > "$cat/catalog.json" <<'EOF'
{"groups": [{"id": "g", "name": "Group", "description": "A group"}],
 "features": [
  {"id": "base", "group": "g", "name": "Base", "description": "Base feature", "script": "base", "offline": true},
  {"id": "addon", "group": "g", "name": "Add-on", "description": "Needs base", "script": "addon", "offline": true, "needs": ["base"]},
  {"id": "gpu", "group": "g", "name": "GPU", "description": "Only with NVIDIA", "script": "gpu", "offline": true, "requires": "nvidia"}
 ]}
EOF
mkdir -p "$cat/i18n"
echo '{"groups": {"g": {"name": "Gruppe"}}, "features": {"base": {"name": "Basis"}}}' > "$cat/i18n/de.json"
f() { VICTORIOS_FEATURES_DIR="$cat" VICTORIOS_FEATURES_STATE="$cat/state" victorios-features "$@"; }
f enable addon >/tmp/f.log 2>&1 || { cat /tmp/f.log; fail "enable addon"; }
[ -e /tmp/feat-base ] && [ -e /tmp/feat-addon ] || fail "turning on addon didn't turn on what it needs"
f disable base >/tmp/f.log 2>&1 || { cat /tmp/f.log; fail "disable base"; }
[ ! -e /tmp/feat-addon ] && [ ! -e /tmp/feat-base ] || fail "turning off base didn't turn off what needs it"
VICTORIOS_FEATURES_HARDWARE='' f enable gpu >/tmp/f.log 2>&1 || { cat /tmp/f.log; fail "enable gpu"; }
[ ! -e /tmp/feat-gpu ] || fail "a hardware feature was turned on without the hardware"
grep -q "skipped" /tmp/f.log || fail "no skip message: $(cat /tmp/f.log)"
VICTORIOS_FEATURES_HARDWARE=nvidia f enable gpu >/dev/null 2>&1
[ -e /tmp/feat-gpu ] || fail "hardware feature not turned on with the hardware"
VICTORIOS_FEATURES_HARDWARE='' LANG=de_DE.UTF-8 f list --json | python3 -c '
import json, sys
d = json.load(sys.stdin)
names = {r["id"]: r["name"] for r in d["features"]}
avail = {r["id"]: r["available"] for r in d["features"]}
assert names["base"] == "Basis" and names["addon"] == "Add-on", names
assert d["groups"][0]["name"] == "Gruppe", d["groups"]
assert avail == {"base": True, "addon": True, "gpu": False}, avail
' || fail "translations or hardware flags in list --json"
LANG=pt_BR.UTF-8 victorios-features list --json | python3 -c '
import json, sys
tr = json.load(open("/usr/share/victorios/features/i18n/pt_BR.json"))
d = json.load(sys.stdin)
steam = [r for r in d["features"] if r["id"] == "steam"][0]
assert steam["description"] == tr["features"]["steam"]["description"], steam
' || fail "the real catalog isn't translated"

step "parts of a feature (the hub's advanced mode)"
apply apply "gaming-tools@apt:goverlay"
installed goverlay || fail "goverlay not installed"
# apt may bring other parts along as goverlay's dependencies, but only the part that was
# asked for belongs to the feature, so only it would be removed again
victorios-features list --json | python3 -c '
import json, sys
f = [r for r in json.load(sys.stdin)["features"] if r["id"] == "gaming-tools"][0]
parts = {c["id"]: (c["status"], c["ours"]) for c in f["components"]}
assert parts["apt:goverlay"] == ("on", True), parts
assert [p for p, (st, ours) in parts.items() if ours] == ["apt:goverlay"], parts
' || fail "components in list --json"
apply apply "-gaming-tools@apt:goverlay"
installed goverlay && fail "goverlay not removed"
victorios-features apply "gaming-tools@apt:no-such-package" >/tmp/f.log 2>&1 && fail "an unknown part was accepted"
grep -q "unknown parts" /tmp/f.log || fail "no unknown-parts message: $(cat /tmp/f.log)"

step "queued parts, and unqueue"
victorios-features queue "steam@apt:steam-devices" app-vlc
[ "$(victorios-features pending)" = "steam@apt:steam-devices app-vlc" ] || fail "queue: $(victorios-features pending)"
victorios-features unqueue steam
[ "$(victorios-features pending)" = "app-vlc" ] || fail "unqueue: $(victorios-features pending)"
victorios-features unqueue app-vlc
[ -z "$(victorios-features pending)" ] || fail "queue not empty"

printf '\nALL OK\n'
