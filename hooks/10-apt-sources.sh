#!/bin/sh
# Add Mozilla's apt repo and the mozillateam PPA, and pin Firefox/Thunderbird to them
# so that apt never swaps them for Ubuntu's snap wrapper packages.
HOOK=apt-sources
. "$VICTORIOS_SRC/hooks/lib.sh"

apt-get update -qq
apt-get install -y -qq --no-install-recommends ca-certificates curl gpg software-properties-common >/dev/null

log "Mozilla apt key"
install -d -m 0755 /etc/apt/keyrings
key=/etc/apt/keyrings/packages.mozilla.org.asc
curl -fsSL "$MOZILLA_KEY_URL" -o "$key.new"
gnupg=$(mktemp -d)
fpr=$(gpg --homedir "$gnupg" -q --show-keys --with-colons "$key.new" | awk -F: '$1 == "fpr" { print $10; exit }')
rm -rf "$gnupg"
if [ "$fpr" != "$MOZILLA_KEY_FPR" ]; then
    rm -f "$key.new"
    echo "Mozilla key fingerprint is '$fpr', expected '$MOZILLA_KEY_FPR'" >&2
    exit 1
fi
chmod 0644 "$key.new"
mv "$key.new" "$key"

log "sources and pins"
install -m 0644 "$VICTORIOS_SRC/overlay/etc/apt/sources.list.d/mozilla.sources" /etc/apt/sources.list.d/
install -m 0644 "$VICTORIOS_SRC/overlay/etc/apt/preferences.d/victorios-mozilla.pref" /etc/apt/preferences.d/
add-apt-repository -y -n "$MOZILLATEAM_PPA" >/dev/null

log "VictoriOS apt repository"
# Updates of VictoriOS's own packages. The source is added only once the repository is
# published: one that doesn't answer would make every apt update on installed systems fail.
vkey=/usr/share/keyrings/victorios-archive-keyring.asc
gnupg=$(mktemp -d)
fpr=$(gpg --homedir "$gnupg" -q --show-keys --with-colons "$VICTORIOS_SRC/overlay$vkey" | awk -F: '$1 == "fpr" { print $10; exit }')
rm -rf "$gnupg"
if [ "$fpr" != "$VICTORIOS_APT_KEY_FPR" ]; then
    echo "VictoriOS key fingerprint is '$fpr', expected '$VICTORIOS_APT_KEY_FPR'" >&2
    exit 1
fi
install -D -m 0644 "$VICTORIOS_SRC/overlay$vkey" "$vkey"
suite=$(. /etc/os-release && echo "$VERSION_CODENAME")
if curl -fsS -o /dev/null "$VICTORIOS_APT_URL/dists/$suite/InRelease"; then
    printf '%s\n' "# VictoriOS packages (Start menu, taskbar, Control Panel, Hub, ...) and their updates" \
        "Types: deb" "URIs: $VICTORIOS_APT_URL" "Suites: $suite" "Components: main" "Signed-By: $vkey" \
        > /etc/apt/sources.list.d/victorios.sources
else
    rm -f /etc/apt/sources.list.d/victorios.sources
    log "WARNING: $VICTORIOS_APT_URL isn't published yet: this image won't get VictoriOS package updates"
fi

apt-get update -qq
