#!/usr/bin/env python3
"""Build the Wayland helper and install this HUD for the current user."""

import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
from tempfile import TemporaryDirectory

ROOT = Path(__file__).resolve().parent
SOURCE = ROOT / "src"
PACKAGING = ROOT / "packaging"


def battery_root():
    try:
        output = subprocess.check_output(
            ["busctl", "--user", "--json=short", "call", "org.kde.ksystemstats1",
             "/org/kde/ksystemstats1", "org.kde.ksystemstats1", "allSensors"],
            stderr=subprocess.DEVNULL, timeout=3, text=True,
        )
        sensors = json.loads(output)["data"][0]
    except (OSError, subprocess.SubprocessError, KeyError, IndexError, ValueError):
        return ""
    roots = [key.rsplit("/", 1)[0] for key in sensors
             if re.fullmatch(r"power/[a-zA-Z0-9_.:-]+/chargePercentage", key)]
    return min(roots, default="")


def desktop_exec(path):
    text = str(path)
    if "\n" in text or "\r" in text:
        raise ValueError("A newline in the home path cannot be used in the desktop entry")
    text = re.sub(r'([\\`"$])', r'\\\1', text.replace("%", "%%"))
    return '"' + text.replace("\\", "\\\\") + '"'


def write(path, content, mode=0o644):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content, encoding="utf-8")
    path.chmod(mode)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--dest-home", type=Path, default=Path.home(), help="stage files in a different home directory")
    parser.add_argument("--no-reload", action="store_true", help="do not reload systemd or KDE's application database")
    args = parser.parse_args()
    home = args.dest_home.expanduser().resolve()
    app = home / ".local/share/desktop-hud"
    launcher = home / ".local/bin/desktop-hud"
    unit = home / ".config/systemd/user/desktop-hud.service"
    desktop = home / ".local/share/applications/local.desktop-hud.desktop"
    uid = os.getuid()
    frame_dir = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{uid}")) / "desktop-hud-frames"
    battery = battery_root()

    with TemporaryDirectory(prefix="desktop-hud-build-") as directory:
        stage = Path(directory)
        for name in ("build-keystate.sh", "keystate.c", "keystate.xml"):
            shutil.copy2(SOURCE / name, stage / name)
        subprocess.run(["sh", str(stage / "build-keystate.sh")], check=True)
        app.mkdir(parents=True, exist_ok=True)
        shutil.copy2(stage / "keystate-watcher", app / "keystate-watcher")

    for name in ("hud.py", "frame_feed.py", "Hud.qml", "HudCard.qml", "ThemePalette.qml"):
        write(app / name, (SOURCE / name).read_text(encoding="utf-8"))
    write(app / "Telemetry.qml", (SOURCE / "Telemetry.qml").read_text(encoding="utf-8").replace("@BATTERY_ROOT@", battery))
    write(launcher, (PACKAGING / "desktop-hud").read_text(encoding="utf-8"), 0o755)
    write(unit, (PACKAGING / "desktop-hud.service").read_text(encoding="utf-8"))
    write(desktop, (PACKAGING / "local.desktop-hud.desktop.in").read_text(encoding="utf-8").replace("@LAUNCHER@", desktop_exec(launcher)))
    example = (PACKAGING / "MangoHud-desktop-feed.conf.in").read_text(encoding="utf-8")
    write(app / "MangoHud-desktop-feed.conf.example", example.replace("@UID@", str(uid)).replace("@FRAME_DIR@", str(frame_dir)))

    if not args.no_reload and home == Path.home().resolve():
        subprocess.run(["systemctl", "--user", "daemon-reload"], check=True)
        subprocess.run(["kbuildsycoca6"], check=True)
        print("Press Ctrl+Alt+Shift+O in Plasma to open the HUD. No autostart was installed.")
        if not battery:
            print("No battery sensor was detected. Rerun this installer inside Plasma if the battery row should be populated.")
    print(f"HUD files: {app}")


if __name__ == "__main__":
    main()
