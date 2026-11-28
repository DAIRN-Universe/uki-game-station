#!/usr/bin/env python3
"""Verify the DAIRN GAME STATION entry point preserves gamectl behavior."""
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from gamectl_runner import dgs_main, main


class DgsEntryPointTests(unittest.TestCase):
    def run_entrypoint(self, entrypoint, command, arguments, expected):
        bundled_bin = Path("/fake/gamectl")
        with patch("gamectl_runner.get_bundled_bin", return_value=bundled_bin), \
                patch("gamectl_runner.os.access", return_value=True), \
                patch("gamectl_runner.os.execvp") as execvp, \
                patch.object(sys, "argv", [command, *arguments]):
            entrypoint()

        execvp.assert_called_once_with("bash", ["bash", str(bundled_bin), *expected])

    def test_dgs_defaults_to_animated_menu(self):
        self.run_entrypoint(dgs_main, "dgs", [], ["dgs-menu"])

    def test_dgs_entrypoint_points_to_source_assets(self):
        with patch.dict(os.environ):
            os.environ.pop("DGS_ASSET_DIR", None)
            self.run_entrypoint(dgs_main, "dgs", [], ["dgs-menu"])
            self.assertEqual(os.environ["DGS_ASSET_DIR"], str(ROOT / "assets" / "dgs"))

    def test_dgs_passes_cli_arguments_without_shell_interpolation(self):
        arguments = ["launch", "/tmp/a game; echo unsafe"]
        self.run_entrypoint(dgs_main, "dgs", arguments, arguments)

    def test_gamectl_entrypoint_keeps_existing_arguments(self):
        self.run_entrypoint(main, "gamectl", ["--version"], ["--version"])


if __name__ == "__main__":
    unittest.main()