#!/bin/sh
# Winnux Explorer (../../WinnuxFileExplorer, built into packages/ by build.sh) as the default
# file manager: folders, "Open containing folder" and the Start menu's places open in it.
HOOK=file-explorer
. "$VICTORIOS_SRC/hooks/lib.sh"

APP=io.github.tcgm.WinnuxExplorer.desktop
if [ ! -f "/usr/share/applications/$APP" ]; then
    log "Winnux Explorer isn't installed; Dolphin stays the file manager"
    exit 0
fi

log "default file manager: $APP"
python3 - "$APP" <<'EOF'
import sys

app = sys.argv[1]
path = "/etc/xdg/mimeapps.list"
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []

def put(section, key, value):
    """Set key=value in [section], adding the section if needed (keeps everything else)."""
    global lines
    try:
        start = lines.index(f"[{section}]")
    except ValueError:
        lines += ["", f"[{section}]", f"{key}={value}"]
        return
    end = next((i for i in range(start + 1, len(lines)) if lines[i].startswith("[")), len(lines))
    for i in range(start + 1, end):
        if lines[i].split("=", 1)[0] == key:
            lines[i] = f"{key}={value}"
            return
    lines.insert(end, f"{key}={value}")

put("Default Applications", "inode/directory", f"{app};")
put("Added Associations", "inode/directory", f"{app};")
open(path, "w", encoding="utf-8").write("\n".join(lines).strip() + "\n")
EOF
