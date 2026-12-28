import math
import os
from pathlib import Path
import signal

from PySide6.QtCore import (
    QLibraryInfo, QMargins, QObject, Property, QProcess, QRect, QSettings,
    QTimer, QUrl, Signal, Slot,
)
from PySide6.QtDBus import QDBusConnection, QDBusMessage
from PySide6.QtGui import QGuiApplication, QRegion
from PySide6.QtQml import QQmlApplicationEngine

from frame_feed import FrameFeed

HERE = Path(__file__).resolve().parent
GIB = 1024 ** 3
THEMES = ("midnight", "oled", "frost", "amber", "violet", "neon")
IDLE_FRAME_INTERVAL_MS = 2000
LIVE_FRAME_INTERVAL_MS = 500


def clamp(value, low, high):
    return max(low, min(high, value))


class HudState(QObject):
    editingChanged = Signal()
    outputChanged = Signal()
    positionChanged = Signal()
    appearanceChanged = Signal()
    gttChanged = Signal()
    framesChanged = Signal()

    def __init__(self, app):
        super().__init__(app)
        self.app = app
        self._editing = False
        self.settings = QSettings(QSettings.Format.IniFormat, QSettings.Scope.UserScope,
                                  "desktop-hud", "settings")
        self._zoom = self.setting("zoom", 1.0, 0.70, 1.65)
        self._alpha = self.setting("opacity", 1.0, 0.35, 1.0)
        self._detail = int(self.setting("detail", 1, 0, 2))
        theme = self.settings.value("theme", THEMES[0], type=str)
        self._theme = theme if theme in THEMES else THEMES[0]
        self._gtt = "—"
        self.gpu = None
        self._output = self.active_output() or app.primaryScreen()
        self._load_position()
        app.screenRemoved.connect(self.screen_removed)
        app.screenAdded.connect(self.screen_added)

        self.gtt_timer = QTimer(self, interval=2000)
        self.gtt_timer.timeout.connect(self.read_gtt)
        self.update_gtt_timer()

        self._frames = "—"
        frame_directory = os.environ.get("RUNTIME_DIRECTORY")
        if frame_directory:
            self.frame_feed = FrameFeed(frame_directory)
            self.frame_timer = QTimer(self, interval=IDLE_FRAME_INTERVAL_MS)
            self.frame_timer.timeout.connect(self.read_frames)
            self.frame_timer.start()
            self.read_frames()
            app.aboutToQuit.connect(self.frame_feed.close)

        self.watch = QProcess(self)
        self.pending = b""
        self.watch.readyReadStandardOutput.connect(self.read_chord)
        self.watch.finished.connect(lambda *_: self.set_editing(False))
        self.watch.errorOccurred.connect(lambda *_: self.set_editing(False))
        self.watch.setProgram(str(HERE / "keystate-watcher"))
        app.aboutToQuit.connect(self.stop_watch)

    def active_output(self):
        message = QDBusMessage.createMethodCall("org.kde.KWin", "/KWin", "org.kde.KWin", "activeOutputName")
        reply = QDBusConnection.sessionBus().call(message, timeout=500)
        name = next(iter(reply.arguments()), "")
        return next((screen for screen in self.app.screens() if screen.name() == name), None)

    def screen_removed(self, screen):
        if self._output == screen:
            self.set_editing(False)
            self._output = self.app.primaryScreen()
            self._load_position()
            self.outputChanged.emit()
            self.positionChanged.emit()

    def screen_added(self, screen):
        if self._output is None:
            self._output = screen
            self._load_position()
            self.outputChanged.emit()
            self.positionChanged.emit()

    def setting(self, key, default, low, high):
        try:
            value = float(self.settings.value(key, default))
            return clamp(value, low, high) if math.isfinite(value) else default
        except (TypeError, ValueError):
            return default

    def _position_path(self):
        return "screen/" + (self._output.name() if self._output else "default") + "/"

    def _load_position(self):
        key = self._position_path()
        self._x = self.setting(key + "x", 1.0, 0, 1)
        self._y = self.setting(key + "y", 0.0, 0, 1)

    def find_apu(self):
        for path in Path("/sys/class/drm").glob("card[0-9]*/device"):
            try:
                if ((path / "vendor").read_text().strip(), (path / "device").read_text().strip()) == ("0x1002", "0x1586"):
                    return path
            except OSError:
                continue
        return None

    def update_gtt_timer(self):
        if self._detail == 0:
            self.gtt_timer.stop()
        elif not self.gtt_timer.isActive():
            self.read_gtt()
            self.gtt_timer.start()

    def read_gtt(self):
        self.gpu = self.gpu or self.find_apu()
        text = "—"
        if self.gpu is not None:
            try:
                used = int((self.gpu / "mem_info_gtt_used").read_text())
                total = int((self.gpu / "mem_info_gtt_total").read_text())
                if total > 0:
                    text = f"{used / GIB:.2f} / {total / GIB:.1f} GiB"
            except (OSError, ValueError):
                self.gpu = None
        if text != self._gtt:
            self._gtt = text
            self.gttChanged.emit()

    def read_frames(self):
        reading = self.frame_feed.sample()
        interval = LIVE_FRAME_INTERVAL_MS if self.frame_feed.connected else IDLE_FRAME_INTERVAL_MS
        if self.frame_timer.interval() != interval:
            self.frame_timer.setInterval(interval)
        if reading != self._frames:
            self._frames = reading
            self.framesChanged.emit()

    def read_chord(self):
        self.pending += bytes(self.watch.readAllStandardOutput())
        *events, self.pending = self.pending.split(b"\n")
        if events:
            self.set_editing(events[-1] == b"1")

    def set_editing(self, editing):
        if editing != self._editing:
            self._editing = editing
            if not editing:
                self.save_position()
            self.editingChanged.emit()

    def stop_watch(self):
        if self.watch.state() != QProcess.ProcessState.NotRunning:
            self.watch.terminate()
            if not self.watch.waitForFinished(250):
                self.watch.kill()
                self.watch.waitForFinished(250)

    @Property(QObject, notify=outputChanged)
    def output(self):
        return self._output

    @Property(bool, notify=editingChanged)
    def editing(self):
        return self._editing

    @Property(float, notify=positionChanged)
    def xFraction(self):
        return self._x

    @Property(float, notify=positionChanged)
    def yFraction(self):
        return self._y

    @Property(float, notify=appearanceChanged)
    def zoom(self):
        return self._zoom

    @Property(float, notify=appearanceChanged)
    def alpha(self):
        return self._alpha

    @Property(int, notify=appearanceChanged)
    def detail(self):
        return self._detail

    @Property(str, notify=appearanceChanged)
    def theme(self):
        return self._theme

    @Property(str, notify=gttChanged)
    def gtt(self):
        return self._gtt

    @Property(str, notify=framesChanged)
    def frames(self):
        return self._frames

    @Slot(float, float)
    def move_to(self, x, y):
        new = (clamp(x, 0.0, 1.0), clamp(y, 0.0, 1.0))
        if new != (self._x, self._y):
            self._x, self._y = new
            self.positionChanged.emit()

    @Slot()
    def save_position(self):
        key = self._position_path()
        self.settings.setValue(key + "x", self._x)
        self.settings.setValue(key + "y", self._y)
        self.settings.sync()

    @Slot()
    def cycle_detail(self):
        self._detail = (self._detail + 1) % 3
        self.update_gtt_timer()
        self.settings.setValue("detail", self._detail)
        self.settings.sync()
        self.appearanceChanged.emit()

    @Slot()
    def cycle_theme(self):
        self._theme = THEMES[(THEMES.index(self._theme) + 1) % len(THEMES)]
        self.settings.setValue("theme", self._theme)
        self.settings.sync()
        self.appearanceChanged.emit()

    @Slot(int, bool)
    def adjust(self, steps, opacity):
        if opacity:
            self._alpha = clamp(round(self._alpha + steps * 0.05, 2), 0.35, 1.0)
            self.settings.setValue("opacity", self._alpha)
        else:
            self._zoom = clamp(round(self._zoom + steps * 0.05, 2), 0.70, 1.65)
            self.settings.setValue("zoom", self._zoom)
        self.settings.sync()
        self.appearanceChanged.emit()

    @Slot(QObject, float, float, float, float)
    def input_rect(self, window, x, y, width, height):
        # An empty Qt mask means unrestricted input. Always pass a nonempty region.
        window.setMask(QRegion(QRect(math.floor(x), math.floor(y),
                                     max(1, math.ceil(width)), max(1, math.ceil(height)))))

    @Slot(int, int, result=QMargins)
    def margins(self, x, y):
        return QMargins(x, y, 0, 0)


def main():
    app = QGuiApplication([])
    app.setApplicationName("NeonDial")
    if app.platformName() != "wayland":
        raise SystemExit("NeonDial requires a Wayland session.")
    # The HUD swaps between two layer surfaces without quitting the application.
    app.setQuitOnLastWindowClosed(False)
    state = HudState(app)
    engine = QQmlApplicationEngine()
    engine.addImportPath(QLibraryInfo.path(QLibraryInfo.LibraryPath.QmlImportsPath))
    engine.rootContext().setContextProperty("hudState", state)
    engine.load(QUrl.fromLocalFile(str(HERE / "Hud.qml")))
    if not engine.rootObjects() or not state.output:
        raise SystemExit("Could not load the hardware HUD on a display.")
    signal.signal(signal.SIGTERM, lambda *_: app.quit())
    state.watch.start()
    return app.exec()


if __name__ == "__main__":
    raise SystemExit(main())
