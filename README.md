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

## Optional features

Gaming, drivers, Windows programs and Android apps are optional features, in the spirit of Windows' "Turn Windows features on or off". The installer has a **Features** page for them. After installing, the **VictoriOS Hub** app turns them on or off ([`../victorios-hub`](../victorios-hub)), and it opens as the welcome screen at first logon.

| Group | Features |
|---|---|
| Recommended | recommended drivers (`ubuntu-drivers`: NVIDIA, Wi-Fi), media codecs and Microsoft core fonts, daily Flatpak updates, OK before Cancel (GTK apps' message boxes and KDE's Open and Save dialogs for GTK apps) (all on by default); NVIDIA's open kernel modules (shown only on NVIDIA computers) |
| Games | Steam, gaming tools (GameMode, MangoHud, Gamescope, vkBasalt, GOverlay), Lutris, Heroic, ProtonUp-Qt, OBS Studio with game capture (obs-vkcapture), Sunshine game streaming, LACT graphics card control, video memory for the game in front (AMD and Intel Arc only) |
| Controllers and devices | xpadneo (Xbox controllers over Bluetooth), xone with xpad-noone (Xbox Wireless Adapter; Xbox 360 controllers keep working), Input Remapper, OpenTabletDriver, OpenRGB, OpenRazer, DisplayLink docks, TV control (HDMI-CEC) |
| Windows programs | Wine with Winetricks and Bottles (both on by default: `.exe`, `.msi` and `.bat` files run when opened, in File Explorer, Dolphin, on the desktop or from a browser), WinBoat, Microsoft Edge, Teams, ONLYOFFICE, OneDrive with OneDriveGUI, Active Directory join with Group Policy (adsys), live wallpapers |
| Android apps | Waydroid, Google Play for Waydroid |
| Apps | 18 popular Flathub apps (Discord, Spotify, Chrome, Zoom, VLC, GIMP, VS Code, ...) |
| System tools | Distrobox with BoxBuddy (on by default), virtual machines (virt-manager), Flatseal / Warehouse / Gear Lever, Mission Center, HardInfo |

The gaming and controller set follows what [Bazzite](https://bazzite.gg) ships, where Ubuntu has it. The Windows and Android set covers what Winux offers, using free software and no paid add-ons. Feature names and descriptions are translated into Spanish, Brazilian Portuguese, German and French (`features/i18n/`).

How it works ([`features/`](features)):
- **The list:** `features/catalog.json` describes every feature: its apt packages (from Ubuntu, or from a repo it adds after checking the key's fingerprint), release `.deb` packages pinned by SHA-256, its Flathub apps, and an optional script in `features/scripts/`. A feature can need another (Google Play needs Waydroid) or be only for some hardware (NVIDIA).
- **The command:** `victorios-features` turns features on and off. Turning one off removes only what turning it on added, so packages you already had stay.
- **The drivers:** xpadneo, xone and xpad-noone are built with DKMS from pinned, checksummed sources, for every installed kernel.
- **The installer page:** a Calamares `netinstall` instance generated from the catalog. It replaces Kubuntu's own install options page: "Download updates while installing" and "Minimal installation" move onto it and run Kubuntu's own commands. A small job module (`features/calamares/main.py`) takes the picks out of the package list and passes them to `victorios-features`.
- **The offline queue:** features that need the internet wait in a queue when it isn't reachable. A timer retries them after boot, then hourly.

**Video memory for the game in front** ([`vram-boost/`](vram-boost/build-deb.sh)) is Valve's fix for graphics cards with little video memory, merged in Linux 7.3: the game in front keeps its video memory, and apps in the background give way. It needs three things. The kernel comes from Ubuntu: the feature installs the 26.04 hardware enablement "edge" kernel, which moves to 7.3 once Ubuntu releases it there. The other two are small programs: Valve's `dmemcg-booster` (MIT) and KDE's `plasma-foreground-booster` with `kcgroups` (LGPL-2.1+, from Natalie Vock's dmemcg branch), which tells it which app is in front. Ubuntu doesn't package them, so this repo builds them from pinned upstream commits as the `victorios-vram-boost` package. The feature is only offered on AMD graphics, and on Intel graphics using the `xe` driver (Arc): NVIDIA's driver doesn't support it.

Not included yet: Bazzite's Game Mode (booting into Steam), handheld support and its sched-ext CPU schedulers.

## Taskbar and File Explorer

- **The taskbar** is the Windows 10 one ([`../victorios-taskbar`](../victorios-taskbar)):
  - Start, the search box, Task View, pinned and running apps, the notification area, the clock with the date, and the Show desktop strip;
  - Windows-style buttons;
  - Windows' right-click jump lists and Shift+right-click window menus.

  The Victorious themes bring the matching taskbar: Windows 10's for Ten, Windows 11's (centered) for Eleven, Windows 7's for 7, and the classic Windows 98 and 95 ones (the raised Start button) for 98 and 95.
- **Winnux Explorer** ([`../../WinnuxFileExplorer`](../../WinnuxFileExplorer)) is the default file manager. Folders, the Start menu's places and the taskbar's pinned File Explorer open in it (`hooks/65-file-explorer.sh`). Dolphin stays installed.

## Themes

VictoriOS looks like Windows 10 out of the box, with its own flag where Windows has the Windows logo. There are five Victorious themes, and the community themes they are based on are installed too; the VictoriOS Hub's **Themes** section switches between them (as does System Settings > Global Theme).

| Theme | Based on | Look | Dark version |
|---|---|---|---|
| **Victorious Ten** (default) | We10XOS | a dark taskbar with light windows | Victorious Ten Dark |
| Victorious Eleven | Win11OS | light, rounded | Victorious Eleven Dark |
| Victorious 7 | Win7OS | glassy blue taskbar and frames | none |
| Victorious 98 | Reactionary 98 (Die4Ever) | grey 3D windows with gradient title bars, Quick Launch, the classic Start menu; a cloudy sky | Victorious 98 Dark |
| Victorious 95 | Reactionary 95 (Die4Ever) | grey 3D windows with navy title bars, the classic Start menu; a teal desktop | Victorious 95 Dark |

**Dark mode:** the hub's Themes section has a Light/Dark switch, and the Control Panel's Personalization page has "Turn dark mode on or off", which opens it. From a terminal, `victorios-theme mode dark` (or `light`, `toggle`) does the same. The switch applies the theme's other version: colors, window frames, icons and the Kvantum widget style, which keeps its own colors whatever the color scheme. The wallpaper and the taskbar stay as they are.

**One package:** all of them, originals and Victorious versions, are the `victorios-themes` package ([`themes/build-deb.sh`](themes/build-deb.sh)), released with this repo and published in the VictoriOS apt repository, so new and updated themes reach installed systems with their other updates (the VictoriOS Hub depends on it). `build.sh` builds it into the ISO.

- **The originals** ([`config/themes.conf`](config/themes.conf)), pinned by commit and checksum and packaged as their authors publish them:
  - We10XOS, Win11OS and Win7OS (Plasma), the We10X and Win11 icons and two cursor sets, by yeyushengfan258 (GPL-3.0);
  - for 95 and 98: Die4Ever's Windows 95/98/ME window frames, colors and global themes (GPL-3.0), Chicago95's icons, cursors and login screen by grassmunk (GPL-3.0/MIT), and the Reactionary Plasma style by phob1an (GPL-2.0+, from opencode.net). Die4Ever's own global themes expect a Plasma style, icons and cursors that are only on the KDE Store, so on their own they fall back to Breeze for those; the Victorious versions use the parts above.
- **The Victorious themes** ([`themes/`](themes)) take each original's colors, panel, window frames and widget style and change what carries the Windows flag:
  - the wallpaper ([`themes/wallpapers/`](themes/wallpapers), made with Z-Image Turbo; 95's is pixel art drawn by a script)
  - the Start button (the star from the Victorious Ten wallpaper) and logo icons (a small icon theme that inherits the original's and adds the flag)
  - the login screen (a copy of We10XOS's, with our wallpaper and flag; for 95 and 98, of Chicago95's "Welcome to Windows" dialog, reworded and with our flag)
  - the startup screen
- **Window buttons** are on the right, in Windows' order. (The originals put them on the left, Mac-style.)
- **The Start menu** follows the theme: 95 and 98 ask for its Classic style and skin (`X-VictoriOS-StartMenu`), unless someone chose a style in Start Menu Settings. Their widget style is Qt's own Windows style, not Kvantum.
- **Boot and shutdown screen:** our own Plymouth theme in place of Kubuntu's ([`themes/plymouth/`](themes/plymouth)): the flag and name on the startup screen's dark blue, with a gold spinner, "Shutting down" or "Restarting" when the computer turns off, and a matching box for unlocking an encrypted disk. Installing the package rebuilds the initramfs, which holds it; `build.sh` also puts the rebuilt initramfs on the ISO, so the live session starts with it.
- **Installer:** Kubuntu's installer runs with VictoriOS branding: logo, colors and a slideshow drawn in QML ([`installer/branding/`](installer/branding)).

Planned next: a release of the Setup wizard (`../winnux-setup`) and the "Import from Windows" first-boot tool.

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
| `30-packages.sh` | installs `config/packages.add`, purges `config/packages.remove`, and installs any `.deb` in `packages/` (`build.sh` builds `victorios-features` and `victorios-themes` and, from the repos next to this one, the Control Panel, the VictoriOS Hub and the taskbar into it, and copies in Winnux Explorer's newest `.deb` from `../../WinnuxFileExplorer/dist/linux/x64`) |
| `40-flathub.sh` | adds Flathub as a system-wide Flatpak remote |
| `45-default-browser.sh` | installs Waterfox from Flathub and makes it the default browser (`/etc/xdg/kdeglobals`, `/etc/xdg/mimeapps.list`, `x-www-browser`); mail links go to the Thunderbird .deb |
| `50-branding.sh` | VictoriOS `os-release`, diverted with `dpkg-divert` so `base-files` upgrades keep it |
| `55-features.sh` | adds the Features page (in place of Kubuntu's install options page), its job and VictoriOS branding to Kubuntu's installer |
| `60-themes.sh` | makes sure `victorios-themes` is installed (building it if `packages/` didn't have it) and makes Victorious Ten the default: global theme, Kvantum style, login screen, startup screen, and a desktop layout that sets the wallpaper and the Windows 10 taskbar |
| `65-file-explorer.sh` | makes Winnux Explorer the default file manager when it's installed |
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
docker run --rm --privileged -v "$PWD/../..:/r" -w /r/winnux/victorios ubuntu:26.04 sh build.sh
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
- the installer gets the Features page before the disk page, and its job runs before the packages are installed (checked against Kubuntu 26.04's real Calamares configuration)
- hooks can safely run twice

```sh
docker run --rm --privileged -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/features-test.sh
```

This one turns real features on and off and checks each kind:
- apt packages, keeping the ones that were already installed
- a repo the feature adds (Microsoft Edge)
- Flathub apps
- scripts
- the offline queue (using a network namespace without a network)
- the installer's job module
- the xpadneo and xone drivers, built with DKMS against Ubuntu 26.04's kernel

It needs the internet and takes several minutes.

```sh
docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/wine-test.sh
```

This one checks the Wine feature end to end. A Windows program (built with MinGW) opened the way Winnux Explorer, the desktop or a browser opens files (`xdg-open`, as on Plasma) runs in Wine, with no question and no Mono or Gecko download prompt. KDE's own `kde-open` refuses to launch programs, so the feature diverts `xdg-open` for local Windows programs only. Turning the feature off puts `xdg-open`, `/etc/xdg/kiorc` and `/etc/xdg/mimeapps.list` back as they were.

```sh
docker run --rm -v "$PWD:/src:ro" ubuntu:26.04 sh /src/tests/windows-buttons-test.sh
```

This one checks "OK before Cancel". A real GTK 3 message box puts OK first with the feature on and Cancel first without it. GTK apps get the variables that send their Open and Save dialogs to the desktop portal (KDE's dialog), both in login shells and in the systemd user session. Turning the feature off leaves `/etc/gtk-3.0/settings.ini` as it was. GTK 3 dialogs that place their own buttons, GTK 4 (libadwaita) apps and browsers' own prompts keep Cancel first: their order is fixed when they're built.

The Gitea workflow in `.gitea/workflows/ci.yml` runs shellcheck, the hook and features tests and the OK-before-Cancel test on every push. It needs a runner with Docker.

## Status

- The hooks pass `tests/hooks-test.sh` and the features pass `tests/features-test.sh` in Ubuntu 26.04.
- The Features page has been checked only as configuration. The installer itself hasn't been run with it yet, because that needs the ISO.
- `build.sh` has **not yet produced a full ISO**, and no ISO has been booted, either in a VM or on hardware.

## Trademarks

VictoriOS is not affiliated with or endorsed by Canonical or Microsoft. It is built on Kubuntu. Ubuntu and Kubuntu are trademarks of Canonical Ltd., and Windows is a trademark of Microsoft Corporation. VictoriOS ships no Canonical or Microsoft artwork in its own branding.
