#!/usr/bin/env python3
"""Exercise DGS telemetry parsing against isolated procfs/sysfs fixtures."""
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]
TELEMETRY = ROOT / "src" / "tui" / "77_dgs_telemetry.sh"


class DgsTelemetryTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="dgs-telemetry-")
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.proc_stat = self.root / "stat"
        self.meminfo = self.root / "meminfo"
        self.cpuinfo = self.root / "cpuinfo"
        self.hwmon = self.root / "hwmon"
        self.thermal = self.root / "thermal"
        self.drm = self.root / "drm"
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.proc_stat.write_text("cpu 100 0 50 850 0 0 0 0 0 0\n")
        self.meminfo.write_text("MemTotal: 8192 kB\nMemAvailable: 2048 kB\n")
        self.cpuinfo.write_text("model name : Fixture CPU\n")
        self.hwmon.mkdir()
        self.thermal.mkdir()
        self.drm.mkdir()

    def collect(self, previous_total="", previous_idle=""):
        env = dict(os.environ)
        env.update({
            "DGS_PROC_STAT": str(self.proc_stat),
            "DGS_MEMINFO": str(self.meminfo),
            "DGS_CPUINFO": str(self.cpuinfo),
            "DGS_HWMON_ROOT": str(self.hwmon),
            "DGS_THERMAL_ROOT": str(self.thermal),
            "DGS_DRM_ROOT": str(self.drm),
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "PREVIOUS_TOTAL": previous_total,
            "PREVIOUS_IDLE": previous_idle,
        })
        result = subprocess.run(
            ["bash", "-c", 'source "$1"; dgs_telemetry_collect "$PREVIOUS_TOTAL" "$PREVIOUS_IDLE"',
             "dgs-test", str(TELEMETRY)],
            env=env, text=True, capture_output=True, check=True, timeout=4,
        )
        return dict(line.split("=", 1) for line in result.stdout.splitlines())

    def nvidia_stub(self, body):
        executable = self.bin / "nvidia-smi"
        executable.write_text(f"#!/bin/sh\n{body}\n")
        executable.chmod(0o755)

    def test_cpu_delta_and_available_memory_are_calculated(self):
        sample = self.collect(previous_total="950", previous_idle="830")
        self.assertEqual(sample["CPU_PERCENT"], "60")
        self.assertEqual(sample["CPU_TOTAL"], "1000")
        self.assertEqual(sample["MEM_USED"], "6")
        self.assertEqual(sample["MEM_TOTAL"], "8")
        self.assertEqual(sample["MEM_PERCENT"], "75")
        self.assertEqual(sample["CPU_NAME"], "Fixture CPU")

    def test_first_sample_and_malformed_proc_values_are_unavailable(self):
        first = self.collect()
        self.assertEqual(first["CPU_PERCENT"], "N/A")
        self.proc_stat.write_text("cpu invalid 0 0 0\n")
        self.meminfo.write_text("MemTotal: invalid kB\nMemAvailable: 20 kB\n")
        malformed = self.collect(previous_total="1", previous_idle="1")
        self.assertEqual(malformed["CPU_PERCENT"], "N/A")
        self.assertEqual(malformed["MEM_PERCENT"], "N/A")

    def test_cpu_temperature_uses_cpu_sensors_not_unrelated_zones(self):
        sensor = self.hwmon / "hwmon0"
        sensor.mkdir()
        (sensor / "name").write_text("coretemp\n")
        (sensor / "temp1_label").write_text("Package id 0\n")
        (sensor / "temp1_input").write_text("52000\n")
        unrelated = self.thermal / "thermal_zone0"
        unrelated.mkdir()
        (unrelated / "type").write_text("gpu\n")
        (unrelated / "temp").write_text("99000\n")
        self.assertEqual(self.collect()["CPU_TEMP"], "52 C")

        (sensor / "name").write_text("acpitz\n")
        self.assertEqual(self.collect()["CPU_TEMP"], "N/A")

    def test_intel_gpu_reads_only_intel_drm_utilization(self):
        for index, vendor, busy in ((0, "0x8086", "37"), (1, "0x10de", "91")):
            device = self.drm / f"card{index}" / "device"
            device.mkdir(parents=True)
            (device / "vendor").write_text(f"{vendor}\n")
            (device / "gpu_busy_percent").write_text(f"{busy}\n")
        self.assertEqual(self.collect()["INTEL_GPU"], "37%")

    def test_multiple_nvidia_devices_and_malformed_fields(self):
        self.nvidia_stub("printf 'NVIDIA A, 42, 1024, 8192, 67\\nNVIDIA B, 0, 0, 4096, 40\\n'")
        sample = self.collect()
        self.assertEqual(sample["GPU_COUNT"], "2")
        self.assertEqual(sample["GPU_1_NAME"], "NVIDIA A")
        self.assertEqual(sample["GPU_1_UTIL"], "42")
        self.assertEqual(sample["GPU_2_VRAM_TOTAL"], "4096")

        self.nvidia_stub("printf 'malformed row\\n'")
        malformed = self.collect()
        self.assertEqual(malformed["GPU_COUNT"], "1")
        self.assertEqual(malformed["GPU_1_UTIL"], "N/A")
        self.assertEqual(malformed["GPU_1_TEMP"], "N/A")

    def test_nvidia_query_error_and_timeout_are_bounded(self):
        self.nvidia_stub("exit 1")
        self.assertEqual(self.collect()["GPU_COUNT"], "0")

        self.nvidia_stub("exec sleep 5")
        started = time.monotonic()
        sample = self.collect()
        self.assertLess(time.monotonic() - started, 2)
        self.assertEqual(sample["GPU_COUNT"], "0")


if __name__ == "__main__":
    unittest.main()