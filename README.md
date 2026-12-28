# NeonDial

**A click-through telemetry HUD for KDE Plasma on Wayland.** NeonDial uses Plasma's existing sensor backend instead of running a second general-purpose hardware monitor. The HUD is per-user and doesn't require root access. “Desktop-wide” means it can sit over your apps on the active display in a supported Plasma session, not that it runs on every OS or desktop.

## Does it run after reboot?

The files and saved preferences survive reboot. When you log in to Plasma, KDE registers **Ctrl+Alt+Shift+O** from the installed desktop entry. The HUD itself starts **hidden**: it has no autostart entry and no running service until you press that shortcut or launch **NeonDial** from the app menu. Either action also hides it again. No terminal command is needed after a normal login.

The systemd user unit is intentionally **static** (manually started by the toggle). It is associated with the graphical session. Hiding the HUD stops its process, helper, direct polling and capture requests. KDE's sensor service may still be active if another application uses it.

## Controls

| Gesture | Action |
|---|---|
| Ctrl+Alt+Shift+O | Show / hide |
| Hold Ctrl+Alt+Shift, then left-drag | Move on the active display |
| Hold and left-click | Cycle Compact → Standard → Detailed |
| Hold and right-click | Cycle Midnight → OLED → Frost → Amber → Violet → Neon |
| Hold and scroll over readings | Resize |
| Hold and scroll over the title bar | Adjust opacity |
| Release any of the three modifiers | Restore click-through |

Placement is saved per display. Zoom, opacity, detail level, and theme are shared preferences, stored using **QSettings** in `~/.config/desktop-hud/settings.ini`. That file isn't part of this source snapshot.

## Architecture

```text
KDE KGlobalAccel  →  .desktop entry  →  shell toggle  →  systemd --user
                                                                │
                                                                ▼
   ksystemstats  ── D-Bus ──→  Qt/KDE sensor bindings  ──→  Python + QML HUD
   AMDGPU sysfs  ── GTT used/total ────────────────────────────↗
   KWin v5 modifier state  ──→  C Wayland helper  ──→  edit-mode signal
   Native MangoHud (optional) ──→  temporary frame samples  ──↗
                                                                │
                                                                ▼
                                            KDE LayerShellQt  →  KWin
```

- **Python 3 + PySide6 (Qt 6)** handle lifecycle, saved settings, active-output lookup over D-Bus, GTT, and the optional frame feed. The small **QML / Qt Quick** UI (`Hud.qml`, `HudCard.qml`, `ThemePalette.qml`) displays the stats, including the gestures and styles. It uses Noto Sans for labels and Hack for numbers when available.
- **KDE libksysguard and ksystemstats** supply CPU, GPU, temperatures, memory, battery, clock, fan, disk and network sensor values. The QML client limits refreshes to about **1 second** for load/activity, **2 seconds** for temperatures, clocks and memory, and **5 seconds** for battery. The backend generally publishes every 500 ms; throttling the HUD doesn't reconfigure other apps. Compact and Standard only subscribe to the sensors they need.
- **KDE LayerShellQt** creates the overlay surfaces. Normally there's just a compact layer surface with an empty Wayland input region. During edit mode there's a temporary display-sized coordinate space for smooth dragging; only the HUD card accepts clicks. Neither surface requests keyboard focus.
- **A small C helper** uses `libwayland-client` and KWin's `org_kde_kwin_keystate` protocol (v5). It only sends the parent process a `0` or `1` when the edit chord changes. It doesn't read `/dev/input` or collect ordinary keystrokes. If the protocol is unavailable, the HUD stays click-through.
- **AMD GPU memory:** KSystemStats reports reserved VRAM. Python also reads AMDGPU's `mem_info_gtt_used` / `mem_info_gtt_total` from sysfs on the supported Strix Halo APU, every 2 seconds outside Compact mode. GTT uses system RAM, so don't add both lines together to get physical memory use. GTT use is not in itself evidence of spilling past a Vulkan budget.
- **Game FPS and frame time:** an optional native MangoHud preset provides game-layer frame samples without showing a second overlay. The HUD requests a capture over the local control socket only while visible and uses a temporary runtime directory. It checks for a feed every 2 seconds, reads live samples every 500 ms, and shows a dash for stale or unsupported readings. `~FPS` is estimated from recent samples; `ms` is the latest sample. It does not use compositor FPS.

## Install or restore on KDE Wayland

Tested on Fedora with Plasma 6.8, Qt/PySide6 6.12, and KWin's version 5 modifier protocol. For Fedora, the relevant packages are:

```bash
sudo dnf install python3-pyside6 qt6-qtwayland layer-shell-qt libksysguard ksystemstats \
  gcc wayland-devel pkgconf-pkg-config google-noto-sans-fonts source-foundry-hack-fonts
```

Run from the repo **inside your Plasma Wayland session**:

```bash
/usr/bin/python3 install.py
```

This builds just the C Wayland helper and installs the HUD into `~/.local/share/desktop-hud/`, the toggle into `~/.local/bin/`, the desktop entry into `~/.local/share/applications/`, and the service into `~/.config/systemd/user/`. The installer detects the battery sensor when available and won't overwrite the HUD's saved preferences or any game launcher configuration. If the HUD was already running, hide and reopen it to load an update. The installer targets the standard per-user KDE/systemd directories on Fedora.

Basic CPU, RAM, swap, disk and network readings come from KDE's standard sensors, so they aren't tied to one laptop. Battery is discovered at install time. The source started as a Strix Halo/ASUS profile: fan IDs and GPU paths in `src/Telemetry.qml` may need adapting, and the extra GTT reading explicitly matches the AMD Strix Halo PCI ID in `src/hud.py`. Missing readings stay blank, and FPS requires the optional native MangoHud feed.

Fedora/KDE Wayland is the tested target, not a certification of every Plasma distribution or GPU. The current overlay/edit implementation is KWin-specific; GNOME, other compositors, X11, Windows, and macOS aren't supported.

### Optional native FPS setup

On a native build with **live log writes** (tested with MangoHud 0.8.5-rc2), point your game launcher at the generated template:

```bash
MANGOHUD=1 MANGOHUD_CONFIGFILE="$HOME/.local/share/desktop-hud/MangoHud-desktop-feed.conf.example" your-vulkan-game
```

The installer doesn't fetch or modify a graphics layer. For an independently managed frame feed, you can set `NEONDIAL_FRAME_FEED_DIR` in the HUD service environment to a private directory containing compatible live CSV samples. The first two columns of each sample are FPS and frame time in milliseconds. Old samples are ignored.

### Check or stop the service

```bash
systemctl --user status desktop-hud.service
journalctl --user -u desktop-hud.service -n 20 --no-pager
systemctl --user stop desktop-hud.service
```

To remove it, stop the service, remove the four installed HUD paths (its `~/.local/share/desktop-hud/` directory, `~/.local/bin/desktop-hud`, `~/.local/share/applications/local.desktop-hud.desktop`, and `~/.config/systemd/user/desktop-hud.service`), then run `systemctl --user daemon-reload` and `kbuildsycoca6`. Remove `~/.config/desktop-hud/settings.ini` only if you also want to discard your preferences. Restore any game launcher path you manually pointed at the optional example.

## GitHub backup

A private repo is a good place to preserve the source, installer, and documentation. Keep your personal settings, game paths, captured samples, and compiled helper out of Git. See `THIRD_PARTY_NOTICES.md` before publishing publicly. To publish an initial local commit, create an **empty** GitHub repository and then add its remote:

```bash
git config user.name "YOUR NAME"
git config user.email "YOUR GITHUB NOREPLY EMAIL"
git add .
git commit -m "Add NeonDial HUD for KDE Wayland"
git remote add origin git@github.com:YOUR_USERNAME/neondial.git
git push -u origin main
```

Use GitHub's SSH setup or an authenticated HTTPS remote. Never paste credentials into the repository or its configuration files.
