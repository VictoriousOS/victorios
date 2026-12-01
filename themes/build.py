#!/usr/bin/python3
# SPDX-License-Identifier: MIT
"""Build the Victorious themes (themes.json) from the community themes installed by
hooks/60-themes.sh, which stay as they are. For each theme this writes:

  /usr/share/plasma/look-and-feel/org.victorios.<id>/   global theme (System Settings > Global Theme)
  /usr/share/wallpapers/Victorious-<Name>/              wallpaper (wallpapers/<id>.jpg, made with Z-Image Turbo)
  /usr/share/icons/Victorious-<Name>/                   icons: the original set (inherited) with the
                                                         Ten wallpaper's star for the Start button and
                                                         the VictoriOS flag for the logo
  /usr/share/sddm/themes/Victorious-<Name>/             login screen: a copy of the original's
                                                         with our wallpaper and flag

The global theme takes the original's defaults and changes what themes.json says, plus the
icons and the window buttons (Windows order: close on the right). Its metadata also names
the Kvantum style and wallpaper, for the VictoriOS Hub to apply with it.

A theme with "dark" also gets a dark version, org.victorios.<id>-dark ("<Name> Dark"), with
its own icons and global theme but the light version's wallpaper and login screen. Each
names the other in its metadata (X-VictoriOS-Light / X-VictoriOS-Dark), which is how
victorios-theme mode light|dark finds it.

  python3 build.py [--root /] [--list]
"""
import argparse
import json
import re
import shutil
import subprocess
from pathlib import Path

HERE = Path(__file__).resolve().parent
BUTTONS = {"ButtonsOnLeft": "M", "ButtonsOnRight": "IAX"}


def dir_name(name):
    return name.replace(" ", "-")


def variants(themes):
    """Each theme, then its dark version if it has one."""
    for t in themes:
        light = {k: v for k, v in t.items() if k != "dark"}
        light.update(family=t["id"], family_name=t["name"], mode="light")
        if "dark" in t:
            light["dark_id"] = f"org.victorios.{t['id']}-dark"
        yield light
        if "dark" in t:
            yield {**light, **t["dark"], "id": f"{t['id']}-dark", "name": f"{t['name']} Dark",
                   "mode": "dark", "light_id": f"org.victorios.{t['id']}", "dark_id": None}


def read_defaults(path):
    """'[file][group]' sections of key=value -> {(file, group): {key: value}} (ordered)."""
    out, cur = {}, None
    for line in path.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        m = re.match(r"^\[([^\]]+)\]\[([^\]]+)\]$", line)
        if m:
            cur = out.setdefault(m.groups(), {})
        elif cur is not None and "=" in line and not line.startswith("#"):
            k, v = line.split("=", 1)
            cur[k] = v
    return out


def write_defaults(path, sections):
    text = []
    for (file, group), kv in sections.items():
        text.append(f"[{file}][{group}]")
        text += [f"{k}={v}" for k, v in kv.items()]
        text.append("")
    path.write_text("\n".join(text), encoding="utf-8")


def render(src_png, dest, size, quality=None):
    """Scale/crop the wallpaper to size (w, h) with Pillow."""
    from PIL import Image
    im = Image.open(src_png).convert("RGB")
    w, h = size
    scale = max(w / im.width, h / im.height)
    im = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    left, top = (im.width - w) // 2, (im.height - h) // 2
    im = im.crop((left, top, left + w, top + h))
    if quality:
        im.save(dest, quality=quality)
    else:
        im.save(dest)


def build_wallpaper_and_login(theme, usr, wall_src, flag):
    """A theme's wallpaper and login screen (its dark version uses the same)."""
    name = theme["family_name"]
    dname = dir_name(name)

    wp = usr / "wallpapers" / dname
    shutil.rmtree(wp, ignore_errors=True)
    (wp / "contents/images").mkdir(parents=True)
    render(wall_src, wp / "contents/images/1920x1080.png", (1920, 1080))
    render(wall_src, wp / "contents/screenshot.png", (400, 225))
    (wp / "metadata.json").write_text(json.dumps({"KPlugin": {
        "Id": dname, "Name": name, "License": "CC-BY-SA-4.0",
        "Authors": [{"Name": "VictoriOS contributors"}]}}, indent=1), encoding="utf-8")

    # login screen: a copy of the original's, with our wallpaper and flag
    base_sddm = usr / "sddm/themes" / theme["sddm"]
    sd = usr / "sddm/themes" / dname
    shutil.rmtree(sd, ignore_errors=True)
    shutil.copytree(base_sddm, sd, symlinks=True)
    for old in ("background.jpeg", "background.jpg", "background.png"):
        (sd / old).unlink(missing_ok=True)
    render(wall_src, sd / "background.png", (1920, 1080))
    render(wall_src, sd / "preview.png", (800, 450))
    shutil.copy(flag, sd / "default-logo.svg")
    conf = sd / "theme.conf"
    conf.write_text(re.sub(r"(?m)^background=.*$", "background=background.png", conf.read_text(encoding="utf-8")),
                    encoding="utf-8")
    login = theme.get("login", {})
    if login.get("text"):
        qml = sd / "main.qml"
        text = qml.read_text(encoding="utf-8")
        for old, new in login["text"].items():
            if old not in text:
                raise SystemExit(f"{name}: login screen has no '{old}' to replace")
            text = text.replace(old, new)
        qml.write_text(text, encoding="utf-8")
    if login.get("flag_image"):
        # the original's Windows flag image -> the VictoriOS flag, at the same size
        from PIL import Image
        img = sd / login["flag_image"]
        size = Image.open(img).size
        Image.open(HERE / "flag.png").convert("RGBA").resize(size, Image.LANCZOS).save(img)
    meta = sd / "metadata.desktop"
    if meta.exists():
        text = meta.read_text(encoding="utf-8")
        text = re.sub(r"(?m)^Name=.*$", f"Name={name}", text)
        text = re.sub(r"(?m)^Theme-Id=.*$", f"Theme-Id={dname}", text)
        text = re.sub(r"(?m)^Description=.*$", f"Description={theme['description']}", text)
        if not re.search(r"(?m)^QtVersion=", text):
            # SDDM runs a theme without QtVersion=6 in its Qt 5 greeter, which Kubuntu no
            # longer ships; the classic Chicago95 screen's QML works in the Qt 6 one
            text = text.rstrip("\n") + "\nQtVersion=6\n"
        meta.write_text(text, encoding="utf-8")


def build(theme, root):
    tid, name = theme["id"], theme["name"]
    dname = dir_name(name)
    shared = dir_name(theme["family_name"])     # the wallpaper and login screen
    lnf_id = f"org.victorios.{tid}"
    usr = root / "usr/share"
    wall_src = HERE / "wallpapers" / f"{theme['family']}.jpg"
    flag, flag_sym = HERE / "flag.svg", HERE / "flag-symbolic.svg"
    if theme["mode"] == "light":
        build_wallpaper_and_login(theme, usr, wall_src, flag)

    # icons: the original set, with the Ten wallpaper's star for the Start button and the
    # VictoriOS flag for the logo
    ic = usr / "icons" / dname
    shutil.rmtree(ic, ignore_errors=True)
    for sub in ("places/scalable", "apps/scalable", "places/symbolic"):
        (ic / sub).mkdir(parents=True)
    for n in ("start-here", "start-here-kde", "start-here-kde-plasma", "kde"):
        shutil.copy(HERE / "start-star.svg", ic / "places/scalable" / f"{n}.svg")
        shutil.copy(flag_sym, ic / "places/symbolic" / f"{n}-symbolic.svg")
    for n in ("distributor-logo", "distributor-logo-victorios", "victorios"):
        shutil.copy(flag, ic / "apps/scalable" / f"{n}.svg")
    fallback = "breeze-dark" if theme["mode"] == "dark" else "breeze"
    (ic / "index.theme").write_text(
        "[Icon Theme]\n"
        f"Name={name}\n"
        f"Comment={theme['icons']} icons with the VictoriOS flag\n"
        f"Inherits={theme['icons']},{fallback},hicolor\n"
        "Directories=places/scalable,places/symbolic,apps/scalable\n\n"
        "[places/scalable]\nContext=Places\nSize=64\nMinSize=8\nMaxSize=512\nType=Scalable\n\n"
        "[places/symbolic]\nContext=Places\nSize=16\nMinSize=8\nMaxSize=512\nType=Scalable\n\n"
        "[apps/scalable]\nContext=Applications\nSize=64\nMinSize=8\nMaxSize=512\nType=Scalable\n",
        encoding="utf-8")

    # global theme
    base = usr / "plasma/look-and-feel" / theme["base"] / "contents/defaults"
    sections = read_defaults(base)
    for path, value in theme.get("set", {}).items():
        file, group, key = path.split("/")
        sections.setdefault((file, group), {})[key] = value
    sections.setdefault(("kdeglobals", "Icons"), {})["Theme"] = dname
    sections.setdefault(("kwinrc", "org.kde.kdecoration2"), {}).update(BUTTONS)
    lf = usr / "plasma/look-and-feel" / lnf_id
    shutil.rmtree(lf, ignore_errors=True)
    for sub in ("contents/previews", "contents/splash/images"):
        (lf / sub).mkdir(parents=True)
    write_defaults(lf / "contents/defaults", sections)
    shutil.copy(HERE / "splash/Splash.qml", lf / "contents/splash/Splash.qml")
    shutil.copy(flag, lf / "contents/splash/images/flag.svg")
    render(wall_src, lf / "contents/splash/images/background.png", (1920, 1080))
    render(wall_src, lf / "contents/previews/preview.png", (600, 338))
    render(wall_src, lf / "contents/previews/fullscreenpreview.jpg", (1920, 1080), quality=88)
    render(wall_src, lf / "contents/previews/splash.png", (600, 338))
    # the desktop layout for new users (and "Apply desktop layout" in System Settings): the
    # theme's wallpaper, and its taskbar from victorios-taskbar (Plasma's default panel if
    # that isn't installed)
    (lf / "contents/layouts").mkdir(parents=True)
    image = f"file:///usr/share/wallpapers/{shared}/contents/images/1920x1080.png"
    (lf / "contents/layouts/org.kde.plasma.desktop-layout.js").write_text(
        "// " + name + ": wallpaper and taskbar (themes/build.py)\n"
        "var desktopsArray = desktopsForActivity(currentActivity());\n"
        "for (var j = 0; j < desktopsArray.length; j++) {\n"
        "    var d = desktopsArray[j];\n"
        "    d.wallpaperPlugin = \"org.kde.image\";\n"
        "    d.currentConfigGroup = [\"Wallpaper\", \"org.kde.image\", \"General\"];\n"
        f"    d.writeConfig(\"Image\", \"{image}\");\n"
        "}\n"
        f"if (!loadTemplate(\"{theme['layout']}\")) {{\n"
        "    loadTemplate(\"org.kde.plasma.desktop.defaultPanel\");\n"
        "}\n", encoding="utf-8")
    meta = {
        "KPackageStructure": "Plasma/LookAndFeel",
        "KPlugin": {
            "Id": lnf_id, "Name": name, "Description": theme["description"],
            "Authors": [{"Name": "VictoriOS contributors"}],
            "Category": "Global Themes (Plasma 6)", "License": "GPL-3.0-or-later",
            "EnabledByDefault": True,
        },
        "X-Plasma-MainScript": "defaults",
        "X-Plasma-APIVersion": "2",
        "X-KDE-fallbackPackage": "org.kde.breeze.desktop",
        "X-VictoriOS-BasedOn": theme["base"],
        "X-VictoriOS-Wallpaper": f"/usr/share/wallpapers/{shared}",
        "X-VictoriOS-SDDM": shared,
        "X-VictoriOS-Mode": theme["mode"],
    }
    if theme.get("kvantum"):
        meta["X-VictoriOS-Kvantum"] = theme["kvantum"]
    if theme.get("startmenu"):
        meta["X-VictoriOS-StartMenu"] = theme["startmenu"]
    if theme.get("light_id"):
        meta["X-VictoriOS-Light"] = theme["light_id"]
    if theme.get("dark_id"):
        meta["X-VictoriOS-Dark"] = theme["dark_id"]
    (lf / "metadata.json").write_text(json.dumps(meta, indent=1), encoding="utf-8")
    return lnf_id


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default="/")
    ap.add_argument("--list", action="store_true", help="print the theme ids and names")
    a = ap.parse_args()
    themes = list(variants(json.loads((HERE / "themes.json").read_text(encoding="utf-8"))["themes"]))
    if a.list:
        for t in themes:
            print(f"org.victorios.{t['id']}\t{t['name']}")
        return
    for t in themes:
        print("built", build(t, Path(a.root)))
    if shutil.which("gtk-update-icon-cache"):
        for t in themes:
            subprocess.run(["gtk-update-icon-cache", "-qf", str(Path(a.root) / "usr/share/icons" / dir_name(t["name"]))])


if __name__ == "__main__":
    main()
