#!/bin/sh
# Optional features and the installer:
# - victorios-features (built and installed here unless packages/ already brought it)
# - the installer's Features page: a Calamares netinstall instance listing the features,
#   which also replaces Kubuntu's own install options page (its "minimal installation" and
#   "download updates" options move onto the Features page, with Kubuntu's own commands)
# - the job that carries out the page, and VictoriOS branding for the installer
# After installing, the same features are in the VictoriOS Hub.
HOOK=features
. "$VICTORIOS_SRC/hooks/lib.sh"

if ! command -v victorios-features >/dev/null; then
    out=$(mktemp -d)
    sh "$VICTORIOS_SRC/features/build-deb.sh" "$out"
    apt-get install -y -qq "$out"/victorios-features_*_all.deb
    rm -rf "$out"
fi

CAL=/etc/calamares
if [ ! -f "$CAL/settings.conf" ]; then
    log "no Calamares in this image; skipping the installer"
    exit 0
fi

log "installer: Features page and its job"
# next to Calamares' own modules (Ubuntu's looks only in its multiarch directory)
moddir=$(dirname "$(find /usr/lib -path '*/calamares/modules/shellprocess' -type d | head -1)")
[ "$moddir" != . ] || { echo "Calamares' module directory not found" >&2; exit 1; }
mod=$moddir/victoriosfeatures
rm -rf /usr/lib/calamares/modules/victoriosfeatures      # where earlier builds put it
mkdir -p "$mod"
cp /usr/share/victorios/features/calamares/module.desc /usr/share/victorios/features/calamares/main.py "$mod/"
victorios-features netinstall-config > "$CAL/modules/netinstall_victorios.conf"

log "installer: branding"
apt-get install -y -qq --no-install-recommends librsvg2-bin python3-yaml >/dev/null
brand=$CAL/branding/victorios
mkdir -p "$brand"
sed "s/@VERSION@/$VICTORIOS_VERSION/g" "$VICTORIOS_SRC/installer/branding/branding.desc" > "$brand/branding.desc"
cp "$VICTORIOS_SRC/installer/branding/show.qml" "$brand/"
rsvg-convert -w 256 -h 256 "$VICTORIOS_SRC/installer/branding/logo.svg" -o "$brand/icon.png"
rsvg-convert -w 64 -h 64 "$VICTORIOS_SRC/installer/branding/logo.svg" -o "$brand/logo.png"
rsvg-convert -w 520 -h 200 "$VICTORIOS_SRC/installer/branding/welcome.svg" -o "$brand/welcome.png"

python3 - "$CAL" <<'EOF'
import sys
import yaml

cal = sys.argv[1]

# Kubuntu's install options, carried over: the job runs the same commands.
try:
    with open(f"{cal}/modules/pkgselect_context.conf") as f:
        kub = yaml.safe_load(f) or {}
except FileNotFoundError:
    kub = {}
def commands(key):
    v = (kub.get(key) or {}).get(True) or (kub.get(key) or {}).get("true") or []
    return [v] if isinstance(v, str) else list(v)
job = {"minimal": commands("packages.minimalButton"), "updates": commands("packages.updatesButton")}
with open(f"{cal}/modules/victoriosfeatures.conf", "w") as f:
    f.write("# Commands for the Features page's installation options, copied from Kubuntu's\n"
            "# pkgselect page by hooks/55-features.sh.\n")
    yaml.safe_dump(job, f, sort_keys=False, default_flow_style=False)

path = f"{cal}/settings.conf"
with open(path) as f:
    s = yaml.safe_load(f)

if not any(i.get("id") == "victorios" and i.get("module") == "netinstall" for i in s["instances"]):
    s["instances"].append({"id": "victorios", "module": "netinstall", "config": "netinstall_victorios.conf"})

pages = [step["show"] for step in s["sequence"] if "show" in step][0]
jobs = [step["exec"] for step in s["sequence"] if "exec" in step][0]
if "netinstall@victorios" not in pages:
    # in place of Kubuntu's install options page: after the keyboard, before the disk
    at = pages.index("pkgselect") if "pkgselect" in pages else pages.index("partition")
    pages.insert(at, "netinstall@victorios")
for kubuntu_page in ("pkgselect",):
    while kubuntu_page in pages:
        pages.remove(kubuntu_page)
for kubuntu_job in ("contextualprocess@pkgselect_action", "contextualprocess@pkgselect_snap_action"):
    while kubuntu_job in jobs:
        jobs.remove(kubuntu_job)
if "victoriosfeatures" not in jobs:
    jobs.insert(jobs.index("packages"), "victoriosfeatures")
s["branding"] = "victorios"

with open(path, "w") as f:
    f.write("# Kubuntu's installer sequence with VictoriOS's Features page and branding\n"
            "# (hooks/55-features.sh).\n")
    yaml.safe_dump(s, f, sort_keys=False, default_flow_style=False)
EOF
