# DGS-03 — Minimal Terminal UI and Live Hardware Monitor

**GitHub issue:** [DAIRN-Universe/uki-game-station#2](https://github.com/DAIRN-Universe/uki-game-station/issues/2)

**Branch:** `feature/dgs-03`

**Baseline:** owner-tested `design/dgs-02b`, commit `2dc16be7640e47d187ca13b274cea178cd9320cf`

## Scope

DGS-03 replaces the active DGS artwork and animation with a minimal, color-coded terminal menu and read-only hardware monitor. The original `gamectl` command architecture, CLI arguments, library/dashboard screens, and `dgs-menu` entry point remain compatible. The explicit `GAMECTL DASHBOARD` item opens the existing dashboard; the separate `DAIRN GAMES` label is removed.

The legacy artwork and theme files remain in the repository as historical assets. The DGS build uses `src/tui/76_dgs_terminal_ui.sh`; the artwork loader is not called and returns without reading visual assets.

## Behavior

- Wide terminals show the menu on the left and system metrics on the right; compact terminals use a stacked layout. The renderer clips to terminal dimensions, uses foreground ANSI colors only, honors `NO_COLOR` and `TERM=dumb`, and updates only changed rows between samples.
- Sampling runs asynchronously at a configurable 1/2/5/10-second interval, defaults to two seconds, and never overlaps probes. A bounded `nvidia-smi` query has a one-second timeout and 0.2-second kill grace; input navigation remains responsive while it runs.
- CPU load comes from `/proc/stat`; memory usage uses `MemAvailable` from `/proc/meminfo`; CPU temperature is read only from recognized CPU hwmon/thermal sensors; NVIDIA device utilization, temperature, and VRAM use `nvidia-smi`; Intel utilization is read from matching Intel DRM sysfs devices.
- CPU, RAM, GPU utilization, and VRAM use fixed-width ASCII bars based on current telemetry, including compact bars in narrow layouts. CPU and GPU temperature trend marks (`^`, `v`, `=`, `?`) compare consecutive valid samples only; a missing reading displays `N/A` and breaks the trend history. Warning thresholds are configurable for CPU, memory, GPU utilization, VRAM, and CPU/GPU temperatures; thresholded metrics show `OK`, `WARN`, or `N/A` as well as color. Delayed samples are marked `STALE` rather than presented as current.
- The sampling worker displays a small ASCII spinner only while its process is active and has no known progress percentage. Reduced-motion mode freezes it to a static `*`; telemetry and warnings continue updating. No DGS game operation currently exposes a known-progress API, so game-launch progress UI remains deferred rather than simulated.
- Existing `reduced_motion` configuration and the `DGS_REDUCED_MOTION=0|1` override are preserved. Decorative motion remains removed; live telemetry bars update only when real samples arrive, and incremental rendering touches only rows whose values or active-operation indicator changed.
- Settings and locale labels are available in English, Russian, and Kazakh. Game collection and dashboard entries continue to use existing gamectl/fzf screens.

## Captures

Fresh PTY captures are stored separately from earlier DGS captures:

- [`docs/captures/dgs-03-wide.txt`](docs/captures/dgs-03-wide.txt) — 100×30 terminal.
- [`docs/captures/dgs-03-narrow.txt`](docs/captures/dgs-03-narrow.txt) — 50×20 terminal.
- Generate both with `python3 scripts/capture_dgs_pty.py`; this captures the visible screen before terminal cleanup clears the PTY.

The captures contain readings from the development host at capture time, not fixture values or promises about another machine. The host exposed CPU, RAM, temperature, and session readings; NVIDIA and Intel utilization were unavailable. Sampling overhead was not separately benchmarked.

## Verification

- `./scripts/build.sh` — passed; generated `bin/gamectl` from modular sources.
- `python3 -m unittest discover -s tests -p 'test_dgs_*.py' -v` — 31 DGS tests passed, including PTY navigation/restoration, three locales, reduced-motion compatibility, timeout responsiveness, malformed/missing sensor data, multiple GPUs, stale status, live metric bars, temperature trends, active-probe spinner state, and dirty-row rendering.
- `make lint`, `./scripts/build.sh --check`, and `git diff --check` — passed. `shellcheck` is not installed; the lint target completed its syntax and module-size checks.
- `make test` — 143/149 checks passed. Remaining failures are outside DGS: the environment lacks `fzf` and the built native depot downloader, and the Debian packaging/release-asset checks fail without diagnostics. The TUI and standalone safety tests also report failures involving those unavailable dependencies.

## Boundaries

This change is limited to DGS-03. It is not merged into `main` and does not start DGS-04 work.