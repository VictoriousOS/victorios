# VictoriOS

A Linux desktop built on **Kubuntu 26.04 LTS** for people who want it to work the way Windows does, without being told that the Linux way is something they just have to get used to.

VictoriOS is a *remix*: stock Kubuntu with its own settings and packages on top, built from the official Kubuntu ISO. It is not a fork. Everything from Ubuntu's archive keeps working, including updates.

## What's different from Kubuntu

| | Kubuntu | VictoriOS |
|---|---|---|
| `apt install firefox` | installs a wrapper that installs the **snap** | installs the real **.deb** from Mozilla's own apt repo |
| `apt install thunderbird` | wrapper for the snap | real **.deb** from the `mozillateam` PPA (preinstalled) |
| Default browser | Firefox (snap) | **Waterfox** (Flathub) |
| Snaps | yes | yes, still: `snap install …` works, and Discover shows them |
| Flatpak | not installed | installed, with **Flathub** set up and shown in Discover |
| Name in *About this System*, `/etc/os-release` | Kubuntu | VictoriOS (`ID_LIKE="ubuntu debian"`, so Ubuntu software still recognises it) |

All three ways of installing software (apt, snap and Flatpak) work and show up together in Discover.

Planned next: the Start Menu, UAC and Setup packages (`../winnux-*`, being renamed to VictoriOS), the boot splash, installer slideshow and wallpaper, and the "Import from Windows" first-boot tool.

## How the build works

`build.sh` takes the official Kubuntu ISO and:

1. unpacks its root filesystem (`/casper/filesystem.squashfs`)
2. runs each `hooks/[0-9]*.sh` inside it, in a chroot
3. packs it again, and writes a new ISO with **the original's boot setup replayed unchanged** (`xorriso -boot_image any replay`), so BIOS, UEFI and Secure Boot behave exactly like Kubuntu's

The live session and the Calamares installer are Kubuntu's own. The build stops if a hook changes the kernel, because the ISO's `vmlinuz` and `initrd` would then no longer match.

| Hook | Does |
|---|---|
| `10-apt-sources.sh` | adds Mozilla's apt repo (checking the key fingerprint) and the mozillateam PPA, and pins Firefox and Thunderbird to them |
| `20-snap-seed.sh` | takes the Firefox and Thunderbird snaps out of the first-boot snap seed. snapd and all other seeded snaps stay. |
| `30-packages.sh` | installs `config/packages.add`, purges `config/packages.remove`, and installs any `.deb` in `packages/` |
| `40-flathub.sh` | adds Flathub as a system-wide Flatpak remote |
| `45-default-browser.sh` | installs Waterfox from Flathub and makes it the default browser (`/etc/xdg/kdeglobals`, `/etc/xdg/mimeapps.list`, `x-www-browser`); mail links go to the Thunderbird .deb |
| `50-branding.sh` | VictoriOS `os-release`, diverted with `dpkg-divert` so `base-files` upgrades keep it |
| `90-cleanup.sh` | clears apt caches |

Settings live in `config/victorios.conf`. Package lists are in `config/packages.add` and `config/packages.remove`.

### Why Waterfox is a Flatpak

Waterfox's only official, up-to-date Linux package is the Flathub one, which is verified as published by waterfox.net. The community apt repository stops at Ubuntu 24.10 and an older Waterfox version. Firefox remains a one-line `apt install firefox` away, as a real .deb.

## Building

Needs root, network access and about 25 GB of free disk space.

```sh
# On Ubuntu / Kubuntu:
sudo sh build.sh                      # downloads the newest Kubuntu 26.04.x ISO to cache/ (SHA256 checked)
sudo sh build.sh --iso kubuntu.iso    # or use one you already have

# Anywhere with Docker (Windows, macOS):
docker run --rm --privileged -v "$PWD:/src" -w /src ubuntu:26.04 sh build.sh
```

The result is `out/victorios-<version>-amd64.iso` plus a `.sha256`. The work happens in `/var/tmp/victorios-build` (set `WORK` to change it). That has to be a Linux filesystem, so inside Docker it stays on the container's own disk, never on a Windows or macOS bind mount.

## Tests

```sh
docker run --rm --privileged -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/hooks-test.sh
```

This runs every hook in a clean Ubuntu 26.04 container, with a fake snap seed shaped like the Kubuntu ISO's, and checks:

- Firefox's apt candidate comes from Mozilla and Thunderbird from the PPA, neither of them a snap wrapper
- the seed keeps snapd but not the Firefox and Thunderbird snaps
- Flathub and the Discover backends are set up
- Waterfox is installed and is the default for web pages and links
- `os-release` and its diversion are correct
- hooks can safely run twice

The Gitea workflow in `.gitea/workflows/ci.yml` runs shellcheck and this test on every push. It needs a runner with Docker.

## Status

- The hooks pass `tests/hooks-test.sh` in Ubuntu 26.04.
- `build.sh` has **not yet produced a full ISO**, and no ISO has been booted, either in a VM or on hardware.

## Trademarks

VictoriOS is not affiliated with or endorsed by Canonical or Microsoft. It is built on Kubuntu. Ubuntu and Kubuntu are trademarks of Canonical Ltd., and Windows is a trademark of Microsoft Corporation. VictoriOS ships no Canonical or Microsoft artwork in its own branding.
