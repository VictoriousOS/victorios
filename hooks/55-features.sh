#!/bin/sh
# Optional features: install victorios-features, and add its Features page to the installer
# (a Calamares netinstall instance listing the features, plus the job that turns the
# picked ones on). After installing, the same features are in the VictoriOS Hub.
HOOK=features
. "$VICTORIOS_SRC/hooks/lib.sh"

out=$(mktemp -d)
sh "$VICTORIOS_SRC/features/build-deb.sh" "$out"
apt-get install -y -qq "$out"/victorios-features_*_all.deb
rm -rf "$out"

CAL=/etc/calamares
if [ ! -f "$CAL/settings.conf" ]; then
    log "no Calamares in this image; skipping the installer page"
    exit 0
fi

log "installer: Features page"
mod=/usr/lib/calamares/modules/victoriosfeatures
mkdir -p "$mod"
cp /usr/share/victorios/features/calamares/module.desc /usr/share/victorios/features/calamares/main.py "$mod/"
victorios-features netinstall-config > "$CAL/modules/netinstall_victorios.conf"

python3 - "$CAL" <<'EOF'
import sys
import yaml

cal = sys.argv[1]
path = f"{cal}/settings.conf"
with open(path) as f:
    s = yaml.safe_load(f)

inst = {"id": "victorios", "module": "netinstall", "config": "netinstall_victorios.conf"}
if not any(i.get("id") == "victorios" and i.get("module") == "netinstall" for i in s["instances"]):
    s["instances"].append(inst)

shows = [step["show"] for step in s["sequence"] if "show" in step]
execs = [step["exec"] for step in s["sequence"] if "exec" in step]
pages, jobs = shows[0], execs[0]
if "netinstall@victorios" not in pages:
    # after Kubuntu's own install options, before the disk is chosen
    at = pages.index("pkgselect") + 1 if "pkgselect" in pages else pages.index("partition")
    pages.insert(at, "netinstall@victorios")
if "victoriosfeatures" not in jobs:
    jobs.insert(jobs.index("packages"), "victoriosfeatures")

with open(path, "w") as f:
    f.write("# Kubuntu's installer sequence, with VictoriOS's Features page (hooks/55-features.sh).\n")
    yaml.safe_dump(s, f, sort_keys=False, default_flow_style=False)

# Kubuntu's install options offer the Thunderbird snap; VictoriOS has the .deb installed.
snap = f"{cal}/modules/pkgselect_snap_context.conf"
try:
    with open(snap) as f:
        c = yaml.safe_load(f)
except FileNotFoundError:
    c = None
if c and c.pop("packages.thunderbirdButton", None) is not None:
    with open(snap, "w") as f:
        yaml.safe_dump(c, f, sort_keys=False, default_flow_style=False)
EOF
