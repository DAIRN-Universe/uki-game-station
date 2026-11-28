#!/usr/bin/env python3
"""Exercise the DAIRN GAME STATION menu through a real pseudo-terminal."""
import fcntl
import os
from pathlib import Path
import pty
import re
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
ANSI_ESCAPE = re.compile(rb"\x1b(?:\[[0-?]*[ -/]*[@-~]|[@-_])")


class DgsUiTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="dgs-ui-")
        self.addCleanup(self.temp.cleanup)
        self.config_root = Path(self.temp.name)
        self.env = dict(os.environ, TERM="xterm-256color",
                        XDG_CONFIG_HOME=str(self.config_root / "config"),
                        DGS_LANG="en",
                        DGS_ASSET_DIR=str(ROOT / "assets" / "dgs"))
        self.env.pop("NO_COLOR", None)
        self.process = None
        self.master = None
        self.slave = None

    def start_menu(self, reduced_motion=False, language="en",
                   columns=100, lines=30):
        self.master, self.slave = pty.openpty()
        fcntl.ioctl(self.slave, termios.TIOCSWINSZ,
                    struct.pack("HHHH", lines, columns, 0, 0))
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

    @staticmethod
    def plain_text(output):
        return ANSI_ESCAPE.sub(b"", output).decode(errors="replace")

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
        self.send(b"\r")
        self.send(b"\x1b[B")
        self.send(b"\r")
        for _ in range(7):
            self.send(b"\x1b[B")
        self.send(b"\r")
        config = self.config_root / "config" / "dgs" / "ui.conf"
        self.assertIn("sample_interval=5", config.read_text())
        self.assertIn("warn_gpu=95", config.read_text())
        self.assertIn("warn_vram=90", config.read_text())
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

    def test_legacy_reduced_motion_setting_is_preserved_and_escape_restores_terminal(self):
        legacy_config = self.config_root / "config" / "dgs" / "ui.conf"
        legacy_config.parent.mkdir(parents=True)
        legacy_config.write_text("language=en\nreduced_motion=1\n")
        output = self.start_menu()
        self.assertIn(b"DAIRN GAME STATION", output)
        self.assertNotIn(b"UKI THE OWL", output)
        self.assertIn(b"\x1b[?25l", output)
        self.send(b"\x1b[B" * 3)
        self.send(b"\r")
        settings = self.read_until(b"Reduced motion: ON")
        self.assertIn(b"Sample interval: 2s", settings)
        self.assertIn(b"Memory:", output)
        self.send(b"\x1b")
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)
        self.assertIn(b"\x1b[?25h", self.drain_output())

    def test_reduced_motion_override_keeps_live_telemetry_enabled(self):
        output = self.start_menu(reduced_motion=True)
        self.assertIn(b"Memory:", output)
        for _ in range(3):
            self.send(b"\x1b[B")
        self.send(b"\r")
        settings = self.read_until(b"Reduced motion: ON")
        self.assertIn(b"Sample interval: 2s", settings)
        self.send(b"\x1b")
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_wide_layout_shows_static_menu_and_live_monitor(self):
        output = self.start_menu() + self.drain_output()
        text = self.plain_text(output)
        self.assertIn("DAIRN GAME STATION", text)
        self.assertIn("01. GAME COLLECTION", text)
        self.assertIn("02. GAMECTL DASHBOARD", text)
        self.assertNotIn("DAIRN GAMES", text)
        self.assertIn("SYSTEM MONITOR", text)
        self.assertIn("CPU temperature", text)
        self.assertIn("Memory:", text)
        self.assertIn("[----------] N/A", text)
        self.assertNotIn("UKI THE OWL", text)
        self.assertNotIn("READY TO PLAY", text)
        self.assertRegex(output, rb"\x1b\[(?:1;35|35|1;7|38;5;60|1;38;5;97)m")
        self.assertIn(b"\x1b[?25l", output)

    def test_wide_cockpit_has_functional_borders(self):
        output = self.start_menu(reduced_motion=True, columns=100, lines=30)
        text = self.plain_text(output)
        self.assertRegex(text, r"[+╭].*DAIRN GAME STATION")
        self.assertRegex(text, r"[|│].*SYSTEM MONITOR")
        self.assertIn("01. GAME COLLECTION", text)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_compact_dimensions_keep_monitor_and_menu_visible(self):
        output = self.start_menu(reduced_motion=True, columns=70, lines=20)
        text = self.plain_text(output)
        self.assertIn("01. GAME COLLECTION", text)
        self.assertIn("SYSTEM MONITOR", text)
        self.assertIn("CPU temperature", text)
        self.assertNotIn("o   o", text)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_narrow_layout_keeps_controls_and_menu_visible(self):
        output = self.start_menu(reduced_motion=True, columns=50, lines=20)
        text = self.plain_text(output)
        self.assertIn("01. GAME COLLECTION", text)
        self.assertIn("SYSTEM MONITOR", text)
        self.assertRegex(text, r"CPU: \[[#-]{6}\]\s*(?:\d+%|N/A)")
        self.assertRegex(text, r"RAM: \[[#-]{6}\]\s*(?:\d+%|N/A)")
        self.assertRegex(text, r"GPU: \[[#-]{6}\]\s*(?:\d+%|N/A)\s+VRAM: \[[#-]{6}\]")
        self.assertNotIn("o   o", text)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_narrow_rows_fit_terminal_width(self):
        output = self.start_menu(reduced_motion=True, columns=50, lines=20)
        rows = self.plain_text(output).splitlines()
        self.assertTrue(all(len(row) <= 50 for row in rows))
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_16_color_terminal_uses_foreground_colors_without_background_fill(self):
        self.env["TERM"] = "linux"
        output = self.start_menu(reduced_motion=True)
        self.assertRegex(output, rb"\x1b\[(?:1;35|35|1;7|38;5;60|1;38;5;97)m")
        self.assertNotIn(b"\x1b[44m", output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_idle_menu_has_no_animation_or_repeated_full_redraw(self):
        self.start_menu()
        self.drain_output()
        time.sleep(0.5)
        self.drain_output()
        time.sleep(0.35)
        output = self.drain_output()

        self.assertNotIn(b"\x1b[2J", output)
        self.assertEqual(output, b"")

    def test_monitor_shows_hardware_metrics_and_returns_to_menu(self):
        self.start_menu()
        self.drain_output()
        self.send(b"\x1b[B")
        self.send(b"\x1b[B")
        self.send(b"\r")
        monitor = self.read_until(b"CPU temperature")
        self.assertIn(b"\x1b[2J", monitor)
        self.assertIn(b"Memory:", monitor)
        self.assertNotIn(b"planned for Phase 3", monitor)

        self.send(b"\r")
        self.read_until(b"GAME COLLECTION")
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)

    def test_no_color_environment_disables_sgr_colors(self):
        self.env["NO_COLOR"] = "1"
        output = self.start_menu()
        self.assertNotRegex(output, rb"\x1b\[(?:[1-9][0-9]*(?:;[0-9]+)*)m")
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_navigation_remains_responsive_during_nvidia_timeout(self):
        stub_dir = self.config_root / "bin"
        stub_dir.mkdir()
        nvidia = stub_dir / "nvidia-smi"
        nvidia.write_text("#!/bin/sh\nexec sleep 5\n")
        nvidia.chmod(0o755)
        self.env["PATH"] = f"{stub_dir}:{self.env.get('PATH', '')}"
        self.start_menu()
        started = time.monotonic()
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertLess(time.monotonic() - started, 2.5)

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
