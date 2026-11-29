# Shared by the hooks. They run as root inside the image (a chroot made by
# build.sh) or inside a plain Ubuntu container (tests/hooks-test.sh), with the
# repo at $VICTORIOS_SRC.
set -eu
: "${VICTORIOS_SRC:?VICTORIOS_SRC must point at the victorios repo}"
. "$VICTORIOS_SRC/config/victorios.conf"
export DEBIAN_FRONTEND=noninteractive

log() { printf '[%s] %s\n' "${HOOK:-hook}" "$*"; }

# Print a package list file without comments or blank lines.
pkglist() { sed -e 's/#.*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$VICTORIOS_SRC/config/$1"; }
