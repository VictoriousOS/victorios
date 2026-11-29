#!/bin/sh
# Identify the system as VictoriOS. The Ubuntu base stays visible to software through
# ID_LIKE and UBUNTU_CODENAME, so anything that checks "is this Ubuntu-like?" still works.
# /usr/lib/os-release belongs to base-files; dpkg-divert keeps upgrades from overwriting ours.
HOOK=branding
. "$VICTORIOS_SRC/hooks/lib.sh"

orig=/usr/lib/os-release
saved=/usr/lib/os-release.ubuntu
if ! dpkg-divert --list "$orig" | grep -q .; then
    dpkg-divert --local --rename --divert "$saved" --add "$orig"
fi

codename=$(sed -n 's/^VERSION_CODENAME=//p' "$saved")
ubuntu_version=$(sed -n 's/^VERSION_ID=//p' "$saved" | tr -d '"')

cat > "$orig" <<EOF
PRETTY_NAME="VictoriOS $VICTORIOS_VERSION"
NAME="VictoriOS"
VERSION_ID="$VICTORIOS_VERSION"
VERSION="$VICTORIOS_VERSION (built on $BASE_NAME $ubuntu_version)"
VERSION_CODENAME=$codename
ID=victorios
ID_LIKE="ubuntu debian"
UBUNTU_CODENAME=$codename
EOF
chmod 0644 "$orig"
ln -sf ../usr/lib/os-release /etc/os-release

# python-apt (add-apt-repository, Software Sources) looks up its repository template by the
# os-release ID: templates/<ID>.info and distro-info/<ID>.csv. Without these, ID=victorios
# makes add-apt-repository fail with "could not find a distribution template".
# VictoriOS uses Ubuntu's archive, so it uses Ubuntu's templates (Linux Mint does the same).
ln -sf ubuntu.info /usr/share/python-apt/templates/victorios.info
ln -sf ubuntu.mirrors /usr/share/python-apt/templates/victorios.mirrors
ln -sf ubuntu.csv /usr/share/distro-info/victorios.csv
log "os-release: VictoriOS $VICTORIOS_VERSION on $BASE_NAME $ubuntu_version ($codename)"
