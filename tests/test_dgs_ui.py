#!/usr/bin/env python3
"""Exercise the DAIRN GAME STATION menu through a real pseudo-terminal."""
import fcntl
import os
from pathlib import Path
import pty
import select
import shutil
import signal
import struct
import subprocess
import termios
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]
GAMECTL = ROOT / "bin" / "gamectl"


class DgsUiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="dgs-ui-")
        self.addCleanup(self.temp.cleanup)
        self.config_root = Path(self.temp.name)
        self.env = dict(os.environ, TERM="xterm-256color",
                        XDG_CONFIG_HOME=str(self.config_root / "config"),
                        DGS_LANG="en",
                        DGS_ASSET_DIR=str(ROOT / "assets" / "dgs"))
        self.process = None
        self.master = None
        self.slave = None

    def start_menu(self, reduced_motion=False, language="en"):
        self.master, self.slave = pty.openpty()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ,
                    struct.pack("HHHH", 30, 100, 0, 0))
        self.original_termios = termios.tcgetattr(self.slave)
        env = dict(self.env)
        env["DGS_LANG"] = language
        if reduced_motion:
            env["DGS_REDUCED_MOTION"] = "1"
        self.process = subprocess.Popen([str(GAMECTL), "dgs-menu"], stdin=self.slave,
                                        stdout=self.slave, stderr=self.slave, env=env,
                                        cwd=ROOT, close_fds=True)
        marker = {
            "en": b"GAME COLLECTION",
            "ru": "КОЛЛЕКЦИЯ ИГР".encode(),
            "kk": "ОЙЫНДАР ЖИНАҒЫ".encode(),
        }.get(language, b"GAME COLLECTION")
        return self.read_until(marker)

    def read_until(self, marker, timeout=4):
        output = bytearray()
        deadline = time.monotonic() + timeout
        while time.monotonic() < deadline:
            if self.process.poll() is not None:
                break
            ready, _, _ = select.select([self.master], [], [], 0.05)
            if ready:
                try:
                    output.extend(os.read(self.master, 65536))
                except OSError:
                    break
                if marker in output:
                    return bytes(output)
        self.fail(f"Timed out waiting for {marker!r}; output was "
                  f"{bytes(output).decode(errors='replace')!r}")

    def send(self, keys):
        os.write(self.master, keys)
        time.sleep(0.08)

    def finish(self):
        if self.process is not None:
            if self.process.poll() is None:
                self.process.send_signal(signal.SIGTERM)
            self.process.wait(timeout=3)
        if self.master is not None:
            os.close(self.master)
        if self.slave is not None:
            os.close(self.slave)

    def test_settings_navigation_persists_language_and_restores_terminal(self):
        self.start_menu()
        for _ in range(3):
            self.send(b"\x1b[B")
        self.send(b"\r")
        settings = self.read_until(b"Language")
        self.assertIn(b"Reduced motion", settings)

        self.send(b"\r")
        self.send(b"\x1b[B")
        self.send(b"\r")
        config = self.config_root / "config" / "dgs" / "ui.conf"
        self.assertIn("reduced_motion=1", config.read_text())
        self.send(b"\x1b")
        localized = self.read_until("КОЛЛЕКЦИЯ ИГР".encode())
        self.assertIn("language=ru", config.read_text())

        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)
        self.assertIn(b"\x1b[?1049l", localized + self.drain_output())

    def drain_output(self):
        output = bytearray()
        while select.select([self.master], [], [], 0.1)[0]:
            try:
                output.extend(os.read(self.master, 65536))
            except OSError:
                break
        return bytes(output)

    def test_reduced_motion_menu_exits_on_escape(self):
        output = self.start_menu(reduced_motion=True)
        self.assertIn(b"DAIRN GAME STATION", output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_idle_animation_updates_only_dirty_rows(self):
        self.start_menu()
        self.drain_output()
        time.sleep(0.45)
        output = self.drain_output()

        self.assertNotIn(b"\x1b[2J", output)
        self.assertNotIn(b"\x1b[J", output)
        self.assertRegex(output, rb"\x1b\[\d+;1H")
        self.assertIn(b"\x1b[K", output)
        self.assertNotIn(b"RETRO TERMINAL GAME CONSOLE", output)
        self.assertIn(b"   >  1. GAME COLLECTION", output)
        self.assertIn(b"   >> 1. GAME COLLECTION", output)

    def test_monitor_uses_deferred_values_and_returns_to_menu(self):
        self.start_menu()
        self.drain_output()
        self.send(b"\x1b[B")
        self.send(b"\x1b[B")
        self.send(b"\r")
        monitor = self.read_until(b"CPU: N/A")
        self.assertIn(b"\x1b[2J", monitor)
        self.assertIn(b"CPU: N/A", monitor)
        self.assertIn(b"planned for Phase 3", monitor)

        self.send(b"\r")
        self.read_until(b"GAME COLLECTION")
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_kazakh_locale_is_rendered(self):
        output = self.start_menu(language="kk") + self.drain_output()
        self.assertIn("ЖҮЙЕ МОНИТОРЫ".encode(), output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_collection_reports_missing_fzf_without_leaving_menu(self):
        if shutil.which("fzf", path=self.env.get("PATH")) is not None:
            self.skipTest("fzf is installed; the missing-dependency path is not applicable")
        self.start_menu()
        self.send(b"\x1b[B")
        self.send(b"\r")
        output = self.read_until(b"Install fzf")
        self.assertIn(b"existing gamectl screen", output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_resize_and_sigterm_leave_terminal_restored(self):
        self.start_menu()
        self.drain_output()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ,
                    struct.pack("HHHH", 20, 70, 0, 0))
        self.process.send_signal(signal.SIGWINCH)
        resized = self.read_until(b"\x1b[2J", timeout=1)
        self.assertEqual(resized.count(b"\x1b[2J"), 1)
        time.sleep(0.25)
        self.assertNotIn(b"\x1b[2J", self.drain_output())
        self.assertIsNone(self.process.poll())
        self.process.send_signal(signal.SIGTERM)
        self.assertEqual(self.process.wait(timeout=3), 143)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_sigint_restores_terminal(self):
        self.start_menu(reduced_motion=True)
        self.process.send_signal(signal.SIGINT)
        self.assertEqual(self.process.wait(timeout=3), 130)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def tearDown(self):
        self.finish()


if __name__ == "__main__":
    unittest.main()