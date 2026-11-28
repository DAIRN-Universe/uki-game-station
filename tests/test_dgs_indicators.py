#!/usr/bin/env python3
"""Verify functional indicators render real fixture values without fake zeros."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
TELEMETRY = ROOT / "src" / "tui" / "77_dgs_telemetry.sh"
RENDERER = ROOT / "src" / "tui" / "76_dgs_terminal_ui.sh"


class DgsIndicatorTests(unittest.TestCase):
    def test_usage_and_vram_bars_use_fixture_percentages(self):
        with tempfile.TemporaryDirectory(prefix="dgs-indicators-") as temp:
            root = Path(temp)
            (root / "stat").write_text("cpu 100 0 50 850 0 0 0 0 0 0\n")
            (root / "meminfo").write_text("MemTotal: 8192 kB\nMemAvailable: 2048 kB\n")
            env = dict(os.environ, DGS_PROC_STAT=str(root / "stat"),
                       DGS_MEMINFO=str(root / "meminfo"), PATH="/usr/bin:/bin")
            script = r'''source "$1"
source "$2"
cpu=$(dgs_telemetry_cpu 950 830)
IFS=$'\t' read -r cpu_percent _ _ <<< "$cpu"
memory=$(dgs_telemetry_memory)
IFS=$'\t' read -r _ _ memory_percent <<< "$memory"
printf 'CPU=%s\nRAM=%s\nGPU=%s\nVRAM=%s\nFULL=%s\nUNKNOWN=%s\nWARN=%s\nUNKNOWN_STATUS=%s\n' \
    "$(dgs_progress_bar "$cpu_percent")" "$(dgs_progress_bar "$memory_percent")" \
    "$(dgs_progress_bar 25)" "$(dgs_progress_bar "$(dgs_ratio_percent 1024 4096)")" \
    "$(dgs_progress_bar 100)" "$(dgs_progress_bar N/A)" \
    "$(dgs_metric_status 95 90)" "$(dgs_metric_status N/A 90)"'''
            output = subprocess.run(
                ["bash", "-c", script, "dgs-test", str(TELEMETRY), str(RENDERER)],
                env=env, text=True, capture_output=True, check=True, timeout=3,
            ).stdout
        values = dict(line.split("=", 1) for line in output.splitlines())
        self.assertEqual(values["CPU"], "[######----]  60%")
        self.assertEqual(values["RAM"], "[#######---]  75%")
        self.assertEqual(values["GPU"], "[##--------]  25%")
        self.assertEqual(values["VRAM"], "[##--------]  25%")
        self.assertEqual(values["FULL"], "[##########] 100%")
        self.assertEqual(values["UNKNOWN"], "[----------] N/A ")
        self.assertEqual(values["WARN"], "WARN")
        self.assertEqual(values["UNKNOWN_STATUS"], "N/A")

    def test_stale_monitor_data_is_explicit(self):
        script = r'''source "$1"
source "$2"
declare -A DGS_STRINGS=([monitor_title]=MONITOR [status_stale]='STALE DATA' \
    [label_cpu]=CPU [label_load]=Load [label_cpu_temp]=Temp [label_memory]=Memory \
    [label_intel_gpu]=Intel [label_session]=Session [label_sample]=Sampling)
declare -A DGS_THEME=()
declare -a DGS_FRAME_LINES=() DGS_FRAME_WIDTHS=() DGS_GPU_NAMES=() DGS_GPU_UTILS=() \
    DGS_GPU_USED=() DGS_GPU_TOTAL=() DGS_GPU_TEMPS=()
DGS_COLUMNS=80 DGS_LINES=20 DGS_COLOR=0 DGS_VIEW=monitor DGS_TELEMETRY_STALE=1
DGS_CPU_PERCENT=N/A DGS_CPU_NAME='Test CPU' DGS_CPU_TEMP=N/A
DGS_MEM_USED=N/A DGS_MEM_TOTAL=N/A DGS_MEM_PERCENT=N/A DGS_GPU_COUNT=0
DGS_INTEL_GPU=N/A DGS_SESSION=TTY DGS_SAMPLE_INTERVAL=2 DGS_WARN_CPU=85
DGS_WARN_MEMORY=90 DGS_WARN_GPU=95 DGS_WARN_VRAM=90 DGS_WARN_CPU_TEMP=85 DGS_WARN_GPU_TEMP=85
DGS_SELECTED=0 DGS_STATUS='' DGS_PREVIOUS_FRAME=() DGS_RENDERED_VIEW=''
dgs_render_content
printf '%s\n' "${DGS_FRAME_LINES[@]}"'''
        output = subprocess.run(
            ["bash", "-c", script, "dgs-test", str(TELEMETRY), str(RENDERER)],
            text=True, capture_output=True, check=True, timeout=3,
        ).stdout
        self.assertIn("STALE DATA", output)
        self.assertIn("N/A", output)


if __name__ == "__main__":
    unittest.main()