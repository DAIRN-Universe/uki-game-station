#!/usr/bin/env python3
"""Capture the visible DGS screen from a real PTY at wide and narrow sizes."""
import fcntl
import os
from pathlib import Path
import pty
import re
import select
import struct
import subprocess
import tempfile
import termios
import time


ROOT = Path(__file__).resolve().parents[1]
GAMECTL = ROOT / "bin" / "gamectl"
CSI = re.compile(r"\x1b\[([?0-9;]*)([ -/]*)([@-~])")


def visible_screen(data, columns, rows):
    screen = [[" "] * columns for _ in range(rows)]
    row = column = 0
    text = data.decode("utf-8", errors="replace")
    index = 0
    while index < len(text):
        if text[index] == "\x1b":
            match = CSI.match(text, index)
            if match:
                params, _, command = match.groups()
                values = params.lstrip("?").split(";") if params else []
                if command in ("H", "f") and not params.startswith("?"):
                    row = max(0, min(rows - 1, int(values[0] or "1") - 1)) if values else 0
                    column = max(0, min(columns - 1, int(values[1] or "1") - 1)) if len(values) > 1 else 0
                elif command == "J" and values and values[0] == "2":
                    screen = [[" "] * columns for _ in range(rows)]
                elif command == "K" and row < rows:
                    for cell in range(column, columns):
                        screen[row][cell] = " "
                index = match.end()
                continue
            index += 1
            if index < len(text):
                index += 1
            continue
        char = text[index]
        if char == "\r":
            column = 0
        elif char == "\n":
            row = min(rows - 1, row + 1)
        elif char == "\b":
            column = max(0, column - 1)
        elif ord(char) >= 32 and row < rows and column < columns:
            screen[row][column] = char
            column += 1
        index += 1
    return "\n".join("".join(line).rstrip() for line in screen).rstrip() + "\n"


def capture(columns, rows, output_path):
    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", rows, columns, 0, 0))
    with tempfile.TemporaryDirectory(prefix="dgs-capture-") as config:
        env = dict(os.environ, TERM="xterm-256color", NO_COLOR="1",
                   DGS_LANG="en", DGS_ASSET_DIR=str(ROOT / "assets" / "dgs"),
                   XDG_CONFIG_HOME=config)
        proc = subprocess.Popen([str(GAMECTL), "dgs-menu"], stdin=slave,
                                stdout=slave, stderr=slave, env=env,
                                cwd=ROOT, close_fds=True)
        os.close(slave)
        captured = bytearray()
        deadline = time.monotonic() + 3.2
        while time.monotonic() < deadline and proc.poll() is None:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                try:
                    captured.extend(os.read(master, 65536))
                except OSError:
                    break
        screen_bytes = bytes(captured)
        if proc.poll() is None:
            os.write(master, b"\x1b")
        exit_deadline = time.monotonic() + 3
        while proc.poll() is None and time.monotonic() < exit_deadline:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                try:
                    captured.extend(os.read(master, 65536))
                except OSError:
                    break
        if proc.poll() is None:
            proc.terminate()
            proc.wait(timeout=2)
        if not captured:
            raise RuntimeError(f"DGS emitted no PTY output (exit status {proc.returncode})")
        screen = visible_screen(screen_bytes, columns, rows)
        if "DAIRN GAME STATION" not in screen:
            raise RuntimeError(
                f"DGS screen heading missing from {columns}x{rows} PTY capture "
                f"({len(screen_bytes)} bytes), tail={screen_bytes[-300:]!r}"
            )
        output_path.write_text(screen)
        os.close(master)


def main():
    captures = ROOT / "docs" / "captures"
    captures.mkdir(parents=True, exist_ok=True)
    capture(100, 30, captures / "dgs-03-wide.txt")
    capture(50, 20, captures / "dgs-03-narrow.txt")


if __name__ == "__main__":
    main()