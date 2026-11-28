# DGS-01 — Phase 1: Foundation and Branding

- **Issue:** [DAIRN GAME STATION MVP](https://github.com/DAIRN-Universe/uki-game-station/issues/1)
- **Branch:** `feature/dgs-01`

**Baseline commit:** `88fe34db1c87e70c1c86682099e24f826f943ed0`

## Phase 1 scope

This phase adds DAIRN GAME STATION branding and a separate `dgs` entry point while retaining the existing `gamectl` CLI and runtime. It does not implement the animated menu, telemetry, or new game/emulator adapters; those belong to later phases and are intentionally deferred pending Phase 1 review.

The upstream MIT license and copyright notice remain intact. The implementation retains the existing Bash/fzf/jq architecture and Rust downloader; no store, DRM, or downloader features were added. Existing downloader behavior is otherwise unchanged.

## Existing architecture interfaces

| Area | Existing interface | Location |
| --- | --- | --- |
| Library discovery | `scan_installed_games` | `src/steam/20_discovery.sh` |
| Existing dashboard | `dashboard_menu`; `dashboard` dispatch | `src/tui/70_dashboard.sh`; `src/main.sh` |
| Native and compatibility launch | `cli_launch`, `launch_game` | `src/runners/50_launcher.sh` |
| PRIME offload | `detect_dgpu_vendor`; `GAMECTL_ACTIVE_PRIME` state consumed by launch | `src/runners/42_graphics_isolation.sh`; `src/runners/40_wrappers.sh`; `src/runners/50_launcher.sh` |
| systemd scope | `check_systemd_scope_support`; `systemd-run --user --scope` launch path | `src/runners/42_graphics_isolation.sh`; `src/runners/50_launcher.sh` |
| Save snapshots | `backup_save`, `restore_save` | `src/core/14_saves.sh` |
| Multi-node save sync | `sync_save_remote`, `pull_save_remote` | `src/runners/51_remote_sync.sh` |
| TUI lifecycle | `enter_tui_screen`, `exit_tui_screen`, signal traps | `src/core/12_tui_primitives.sh` |

`bin/dgs` sends an argument-free invocation to the existing `gamectl dashboard` command and forwards supplied arguments unchanged. The Python package entry point follows the same contract. No changes were made to the generated `bin/gamectl` or its command dispatcher.

## Changes

- Added `bin/dgs`, `dgs.desktop`, Bash completion, and a Python `dgs` script entry point.
- Updated the README and installer defaults to use `DAIRN-Universe/uki-game-station`, while retaining the `gamectl` and `game` commands and desktop launcher.
- Added DGS assets to Debian, Arch, and Nix package recipes and aligned repository metadata with the fork. The Arch stable recipe uses the fork's `main` archive until a release tag is published.
- Added focused entry-point tests and updated `MANIFEST.in`, `Makefile`, and project structure documentation.
- Kept original license/copyright notices, the upstream author metadata, and the `gamectl` CLI implementation intact.

## Verification

| Command | Result |
| --- | --- |
| `python3 -m unittest discover -s tests -p 'test_dgs_foundation.py' -v` | PASS — 3 tests: dashboard default, safe argument forwarding, and unchanged `gamectl` arguments. |
| `python3 -m unittest discover -s tests -p 'test_*.py' -v` | **Not clean:** 41/45 passed; four failures require real `fzf` or the missing Rust downloader. |
| `./bin/dgs --version` | PASS — output remains `gamectl v1.5.0 (sovereign native TUI)`. |
| `./install.sh --dry-run` | Exit 0; listed DGS binary/completion/desktop installation without writing to the system. It also reported required `fzf` missing. |
| `make lint` | PASS — Bash syntax checks and module LOC budget; ShellCheck was unavailable. |
| `make test` | **Not clean:** 143/149 CLI harness checks passed; command exited 2. Existing checks fail because this environment lacks `fzf`, Cargo/Rust, and `bin/gamectl-depot-dl`. Details below. |

Full-suite failures observed:

- Doctor audit and a standalone warning test fail because `fzf` is missing.
- Debian packaging and native downloader compiler/binary checks cannot complete because Cargo/Rust is not installed; a direct `bash packaging/debian/build-deb.sh` attempt confirmed this prerequisite failure.
- Release-asset installer e2e and TUI preview checks are blocked by missing required `fzf` (the preview tests also report that the real menu did not render).
- LuaTools standalone safety test cannot reach its expected authentication hint because `bin/gamectl-depot-dl` is absent.

Terminal capture from the compatibility check:

```text
$ ./bin/dgs --version
gamectl v1.5.0 (sovereign native TUI)
```

## Known limitations and manual verification

- The new `dgs` command intentionally opens the existing dashboard in Phase 1. The animated Uki UI, keyboard/menu work, localization, live hardware monitoring, native/RetroArch adapters, and target-machine validation are **not implemented or claimed as tested**.
- The target Ubuntu/Lenovo/NVIDIA environment was not available for verification. The local environment lacks `fzf`, so interactive TTY/SSH launch could not be exercised. No packages, drivers, boot settings, or services were installed or changed.
- Before proceeding to Phase 2, review this foundation and verify on the target: (1) run `./install.sh --dry-run`; (2) check `dgs` and `gamectl --version`; (3) confirm `dgs` opens and exits the existing dashboard cleanly in a local TTY and an SSH session without `DISPLAY`; and (4) exercise an existing save-sync dry-run on test data.
- After Phase 1 review, later phases must separately verify terminal restoration/signals, missing-sensor behavior, and the documented SuperTuxKart/RetroArch paths; no such hardware or ROM checks were performed here.