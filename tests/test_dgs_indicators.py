#!/usr/bin/env python3
"""Verify functional indicators render real fixture values without fake zeros."""
import os
from pathlib import Path
import re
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

    def test_temperature_trends_follow_consecutive_valid_samples(self):
        with tempfile.TemporaryDirectory(prefix="dgs-temperature-trend-") as temp:
            script = r'''source "$1"
source "$2"
DGS_SAMPLE_DIR="$3"
printf 'CPU_TEMP=50 C\nGPU_COUNT=1\nGPU_1_TEMP=60\n' > "$DGS_SAMPLE_DIR/result"
dgs_apply_probe
printf 'FIRST_CPU=%s\nFIRST_GPU=%s\n' "$DGS_CPU_TEMP_TREND" "${DGS_GPU_TEMP_TRENDS[1]}"
printf 'CPU_TEMP=54 C\nGPU_COUNT=1\nGPU_1_TEMP=58\n' > "$DGS_SAMPLE_DIR/result"
dgs_apply_probe
printf 'RISING_CPU=%s\nFALLING_GPU=%s\n' "$DGS_CPU_TEMP_TREND" "${DGS_GPU_TEMP_TRENDS[1]}"
printf 'CPU_TEMP=54 C\nGPU_COUNT=1\nGPU_1_TEMP=58\n' > "$DGS_SAMPLE_DIR/result"
dgs_apply_probe
printf 'STABLE_CPU=%s\nSTABLE_GPU=%s\n' "$DGS_CPU_TEMP_TREND" "${DGS_GPU_TEMP_TRENDS[1]}"
printf 'CPU_TEMP=N/A\nGPU_COUNT=1\nGPU_1_TEMP=N/A\n' > "$DGS_SAMPLE_DIR/result"
dgs_apply_probe
printf 'MISSING_CPU=%s\nMISSING_GPU=%s\n' "$DGS_CPU_TEMP_TREND" "${DGS_GPU_TEMP_TRENDS[1]}"
printf 'CPU_TEMP=52 C\nGPU_COUNT=1\nGPU_1_TEMP=61\n' > "$DGS_SAMPLE_DIR/result"
dgs_apply_probe
printf 'AFTER_GAP_CPU=%s\nAFTER_GAP_GPU=%s\n' "$DGS_CPU_TEMP_TREND" "${DGS_GPU_TEMP_TRENDS[1]}"'''
            result = subprocess.run(
                ["bash", "-c", script, "dgs-test", str(TELEMETRY),
                 str(ROOT / "src" / "tui" / "75_dgs_menu.sh"), temp],
                text=True, capture_output=True, check=True, timeout=3,
            )
        values = dict(line.split("=", 1) for line in result.stdout.splitlines())
        self.assertEqual(values["FIRST_CPU"], "?")
        self.assertEqual(values["FIRST_GPU"], "?")
        self.assertEqual(values["RISING_CPU"], "^")
        self.assertEqual(values["FALLING_GPU"], "v")
        self.assertEqual(values["STABLE_CPU"], "=")
        self.assertEqual(values["STABLE_GPU"], "=")
        self.assertEqual(values["MISSING_CPU"], "N/A")
        self.assertEqual(values["MISSING_GPU"], "N/A")
        self.assertEqual(values["AFTER_GAP_CPU"], "?")
        self.assertEqual(values["AFTER_GAP_GPU"], "?")

    def test_spinner_tracks_only_active_unknown_progress_and_honors_reduced_motion(self):
        script = r'''source "$1"
source "$2"
DGS_PROBE_PID=$$
DGS_REDUCED_MOTION=0
DGS_SPINNER_FRAME=2
printf 'ACTIVE=%s\n' "$(dgs_operation_spinner)"
DGS_SPINNER_FRAME=2
dgs_advance_spinner
printf 'ADVANCED=%s\n' "$DGS_SPINNER_FRAME"
DGS_REDUCED_MOTION=1
printf 'REDUCED=%s\n' "$(dgs_operation_spinner)"
DGS_SPINNER_FRAME=3
dgs_advance_spinner
printf 'REDUCED_FRAME=%s\n' "$DGS_SPINNER_FRAME"
DGS_REDUCED_MOTION=0
DGS_PROBE_PID=99999999
printf 'COMPLETE=%s\n' "$(dgs_operation_spinner)"'''
        result = subprocess.run(
            ["bash", "-c", script, "dgs-test", str(RENDERER),
             str(ROOT / "src" / "tui" / "75_dgs_menu.sh")],
            text=True, capture_output=True, check=True, timeout=3,
        )
        values = dict(line.split("=", 1) for line in result.stdout.splitlines())
        self.assertEqual(values["ACTIVE"], "-")
        self.assertEqual(values["ADVANCED"], "3")
        self.assertEqual(values["REDUCED"], "*")
        self.assertEqual(values["REDUCED_FRAME"], "3")
        self.assertEqual(values["COMPLETE"], "")

    def test_metric_changes_redraw_only_the_changed_row(self):
        with tempfile.TemporaryDirectory(prefix="dgs-incremental-render-") as temp:
            script = r'''source "$1"
source "$2"
declare -A DGS_STRINGS=([monitor_title]=MONITOR [label_cpu]=CPU [label_load]=Load \
    [label_cpu_temp]=Temperature [label_memory]=Memory [label_gpu]=GPU \
    [label_gpu_usage]=Usage [label_vram]=VRAM [label_gpu_temp]=GPU-temp \
    [label_intel_gpu]=Intel [label_session]=Session [label_sample]=Interval)
declare -A DGS_THEME=()
declare -a DGS_PREVIOUS_FRAME=() DGS_FRAME_LINES=() DGS_FRAME_WIDTHS=() \
    DGS_GPU_NAMES=() DGS_GPU_UTILS=() DGS_GPU_USED=() DGS_GPU_TOTAL=() DGS_GPU_TEMPS=()
DGS_COLUMNS=80 DGS_LINES=20 DGS_COLOR=0 DGS_VIEW=monitor DGS_TELEMETRY_STALE=0
DGS_RESIZED=0 DGS_RENDERED_VIEW='' DGS_STATUS='' DGS_SELECTED=0 DGS_REDUCED_MOTION=0
DGS_PROBE_PID='' DGS_SPINNER_FRAME=0 DGS_SAMPLE_INTERVAL=2 DGS_SESSION=TTY
DGS_CPU_PERCENT=20 DGS_CPU_NAME='Fixture CPU' DGS_CPU_TEMP='50 C' DGS_CPU_TEMP_TREND='^'
DGS_MEM_USED=4 DGS_MEM_TOTAL=8 DGS_MEM_PERCENT=50 DGS_GPU_COUNT=1 DGS_INTEL_GPU=N/A
DGS_GPU_NAMES[1]='Fixture GPU' DGS_GPU_UTILS[1]=30 DGS_GPU_USED[1]=1 DGS_GPU_TOTAL[1]=2
DGS_GPU_TEMPS[1]=60 DGS_GPU_TEMP_TRENDS[1]=v
DGS_WARN_CPU=85 DGS_WARN_MEMORY=90 DGS_WARN_GPU=95 DGS_WARN_VRAM=90
DGS_WARN_CPU_TEMP=85 DGS_WARN_GPU_TEMP=85
dgs_render > "$3/initial"
DGS_CPU_PERCENT=60
dgs_render > "$3/update"'''
            subprocess.run(
                ["bash", "-c", script, "dgs-test", str(TELEMETRY), str(RENDERER), temp],
                text=True, capture_output=True, check=True, timeout=3,
            )
            initial = (Path(temp) / "initial").read_bytes()
            update = (Path(temp) / "update").read_bytes()
        self.assertIn(b"\x1b[2J", initial)
        self.assertNotIn(b"\x1b[2J", update)
        self.assertEqual(re.findall(rb"\x1b\[\d+;1H", update), [b"\x1b[4;1H"])
        self.assertIn(b"50 C ^", initial)
        self.assertIn(b"60 C v", initial)


if __name__ == "__main__":
    unittest.main()