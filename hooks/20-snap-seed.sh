#!/bin/sh
# Take the snaps that a .deb replaces out of the first-boot snap seed. Without this,
# the installed system would still get the Firefox and Thunderbird snaps on first boot,
# next to the .deb ones. snapd and all other seeded snaps are left alone.
HOOK=snap-seed
. "$VICTORIOS_SRC/hooks/lib.sh"

seed=/var/lib/snapd/seed
if [ ! -f "$seed/seed.yaml" ]; then
    log "no snap seed in this image, nothing to do"
    exit 0
fi

apt-get install -y -qq --no-install-recommends python3-yaml >/dev/null

# Prints the file names of the removed snaps, which are then deleted.
# shellcheck disable=SC2086 # one argument per snap name
removed=$(python3 -I - "$seed/seed.yaml" $SEED_SNAPS_REMOVE <<'EOF'
import sys, yaml
path, drop = sys.argv[1], set(sys.argv[2:])
with open(path) as f:
    data = yaml.safe_load(f)
keep, gone = [], []
for snap in data.get("snaps", []):
    (gone if snap.get("name") in drop else keep).append(snap)
data["snaps"] = keep
with open(path, "w") as f:
    yaml.safe_dump(data, f, default_flow_style=False, sort_keys=False)
for snap in gone:
    print(snap.get("file", ""))
EOF
)

for file in $removed; do
    case "$file" in */*|'') continue ;; esac   # only plain names inside the seed
    rm -f "$seed/snaps/$file"
    log "removed $file from the seed"
done
