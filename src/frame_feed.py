"""Read temporary MangoHud samples from controlled or passive captures."""

import math
import os
from pathlib import Path
import socket
import struct
import time


class FrameFeed:
    def __init__(self, directory):
        self.directory = Path(directory)
        # A producer with no shared control socket can write compatible CSVs
        # to a private runtime directory which the user explicitly selects.
        passive_directory = os.environ.get("NEONDIAL_FRAME_FEED_DIR")
        self.passive_directory = Path(passive_directory) if passive_directory else None
        self.passive_live = False
        self.prefix = f"desktop-hud-{os.getuid()}-"
        self.client = None
        self.name = None
        self.target = None
        self.scan_at = 0.0
        self.capture_at = 0
        self.messages = b""

    @property
    def connected(self):
        return self.client is not None or self.passive_live

    def _find_target(self):
        names = set()
        try:
            with open("/proc/net/unix", encoding="utf-8", errors="replace") as sockets:
                for line in sockets:
                    name = line.rsplit(maxsplit=1)[-1]
                    if name.startswith("@" + self.prefix) and name[len(self.prefix) + 1:].isdigit():
                        names.add(name[1:])
        except OSError:
            return None
        # A system-wide HUD can't tell which game to watch when several are live.
        return next(iter(names)) if len(names) == 1 else None

    def _connect(self, name):
        client = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            client.setblocking(False)
            client.connect("\0" + name)
            peer = client.getsockopt(socket.SOL_SOCKET, socket.SO_PEERCRED, struct.calcsize("3i"))
            pid, uid, _ = struct.unpack("3i", peer)
            if uid != os.getuid() or name != self.prefix + str(pid):
                client.close()
                return
            self.client = client
            self.name = name
            self._start_capture()
        except OSError:
            client.close()
            self.client = None
            self.name = None

    def _start_capture(self):
        self.capture_at = time.time_ns()
        self.client.sendall(b":logging=1;")
        # Keep only recent captures, but never unlink a paused game's open log.
        for path in self.directory.glob("*.csv"):
            try:
                if self.capture_at - path.stat().st_mtime_ns > 10_000_000_000:
                    path.unlink(missing_ok=True)
            except OSError:
                pass

    def close(self):
        if self.client is not None:
            try:
                self.client.sendall(b":logging=0;")
            except OSError:
                pass
            self.client.close()
        self.client = None
        self.name = None
        self.capture_at = 0
        self.messages = b""

    def _messages(self):
        try:
            data = self.client.recv(4096)
        except BlockingIOError:
            return
        if not data:
            self.close()
            return
        self.messages = (self.messages + data)[-8192:]
        if b":LoggingFinished" in self.messages:
            self.messages = b""
            self._start_capture()

    def _reading(self, directory, capture_at=0):
        newest = (0, None)
        now = time.time_ns()
        for path in directory.glob("*.csv"):
            if path.name.endswith("_summary.csv"):
                continue
            try:
                modified = path.stat().st_mtime_ns
            except FileNotFoundError:
                continue
            if modified >= capture_at and now - modified <= 2_000_000_000 and modified > newest[0]:
                newest = (modified, path)
        if newest[1] is None:
            return "—"
        with newest[1].open("rb") as log:
            offset = max(0, log.seek(0, os.SEEK_END) - 2048)
            log.seek(offset)
            contents = log.read(4096)
        # Ignore a partial line at either end of the capture window.
        samples = []
        for line in contents.split(b"\n")[int(offset > 0):-1][-4:]:
            try:
                fps, ms, *_ = line.split(b",", 2)
                fps, ms = float(fps), float(ms)
            except ValueError:
                continue
            if math.isfinite(fps) and math.isfinite(ms) and 0 < fps < 10000 and 0 < ms < 10000:
                samples.append(ms)
        if not samples:
            return "—"
        fps = 1000 * len(samples) / sum(samples)
        return f"~{fps:.0f} FPS · {samples[-1]:.1f} ms"

    def sample(self):
        try:
            passive = self._reading(self.passive_directory) if self.passive_directory else "—"
        except OSError:
            passive = "—"
        self.passive_live = passive != "—"
        if self.passive_live:
            # Don't start a second capture while receiving a passive feed.
            if self.client is not None:
                self.close()
            return passive

        if not self.directory.is_dir():
            self.close()
            return "—"
        now = time.monotonic()
        if now >= self.scan_at:
            self.scan_at = now + 2.0
            self.target = self._find_target()
            if self.target != self.name:
                self.close()
                if self.target is not None:
                    self._connect(self.target)
        if self.client is None:
            return "—"
        try:
            self._messages()
        except OSError:
            self.close()
        if self.client is None:
            return "—"
        try:
            return self._reading(self.directory, self.capture_at)
        except OSError:
            return "—"
