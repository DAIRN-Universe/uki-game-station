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
        self.assertIn(b"GAME STATION", output)
        self.assertIn(b"\x1b[?25l", output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)
        self.assertEqual(termios.tcgetattr(self.slave), self.original_termios)
        self.assertIn(b"\x1b[?25h", self.drain_output())

    def test_visual_layout_has_logo_owl_menu_and_monitor_panel(self):
        output = self.start_menu() + self.drain_output()
        text = self.plain_text(output)
        rows = text.splitlines()
        owl_row = next(i for i, row in enumerate(rows) if "o   o" in row)
        menu_row = next(i for i, row in enumerate(rows)
                        if "01. GAME COLLECTION" in row)

        self.assertIn("DDDD", text)
        self.assertIn("GAME STATION", text)
        self.assertEqual(owl_row, menu_row + 2)
        self.assertLess(rows[owl_row].index("o   o"),
                        rows[menu_row].index("01. GAME COLLECTION"))
        self.assertIn("SYSTEM MONITOR", text)
        self.assertIn("CPU: N/A", text)
        self.assertIn("MEMORY: N/A", text)
        self.assertIn("GPU: N/A", text)
        self.assertRegex(output, rb"\x1b\[(?:44|48;5;17)m")
        self.assertIn(b"\x1b[?25l", output)

    def test_compact_dimensions_keep_owl_menu_and_monitor_panel_aligned(self):
        output = self.start_menu(reduced_motion=True, columns=70, lines=20)
        rows = self.plain_text(output).splitlines()
        owl_row = next(i for i, row in enumerate(rows) if "o   o" in row)
        menu_row = next(i for i, row in enumerate(rows)
                        if "01. GAME COLLECTION" in row)

        self.assertEqual(owl_row, menu_row + 2)
        self.assertLess(rows[owl_row].index("o   o"),
                        rows[menu_row].index("01. GAME COLLECTION"))
        self.assertIn("SYSTEM MONITOR", "\n".join(rows))
        self.assertIn("CPU: N/A", "\n".join(rows))
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_narrow_layout_keeps_menu_clear_of_owl_and_monitor_values(self):
        output = self.start_menu(reduced_motion=True, columns=50, lines=20)
        rows = self.plain_text(output).splitlines()
        owl_row = next(i for i, row in enumerate(rows) if "o   o" in row)
        menu_row = next(i for i, row in enumerate(rows)
                        if "01. GAME COLLECTION" in row)

        self.assertEqual(owl_row, menu_row + 2)
        self.assertLess(rows[menu_row].index("01. GAME COLLECTION"), 50)
        self.assertIn("CPU: N/A", "\n".join(rows))
        self.assertIn("GPU: N/A", "\n".join(rows))
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_redesigned_frame_borders_share_the_same_width(self):
        output = self.start_menu(reduced_motion=True) + self.drain_output()
        rows = self.plain_text(output).splitlines()
        borders = [row for row in rows if row.strip().startswith("+")
                   and row.strip().endswith("+")]
        self.assertGreaterEqual(len(borders), 3)
        self.assertEqual(len({len(row.strip()) for row in borders}), 1)
        self.assertEqual(len({len(row) - len(row.lstrip()) for row in borders}), 1)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_16_color_terminal_uses_dark_blue_background(self):
        self.env["TERM"] = "linux"
        output = self.start_menu(reduced_motion=True)
        self.assertIn(b"\x1b[44m", output)
        self.send(b"\x1b")
        self.assertEqual(self.process.wait(timeout=3), 0)

    def test_idle_animation_updates_only_dirty_rows(self):
        self.start_menu()
        self.drain_output()
        time.sleep(0.45)
        output = self.drain_output()

        self.assertNotIn(b"\x1b[2J", output)
        self.assertNotIn(b"\x1b[J", output)
        self.assertRegex(output, rb"\x1b\[\d+;1H")
        self.assertIn(b"\x1b[K", output)
        self.assertNotIn(b"GAME STATION", output)
        self.assertNotIn(b"SYSTEM MONITOR", output)
        self.assertIn(b"01. GAME COLLECTION", output)
        menu_updates = []
        for match in re.finditer(rb"\x1b\[(\d+);1H(.*?)(?=\x1b\[K)", output, re.S):
            row = self.plain_text(match.group(2)).encode()
            label = row.find(b"01. GAME COLLECTION")
            if label >= 0:
                menu_updates.append((label, row[label - 4:label]))
        self.assertGreaterEqual(len(menu_updates), 2)
        self.assertEqual(len({position for position, _ in menu_updates}), 1)
        self.assertEqual({prefix for _, prefix in menu_updates}, {b" >  ", b" >> "})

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
