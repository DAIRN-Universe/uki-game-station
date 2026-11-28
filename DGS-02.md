# DGS-02 — Animated Terminal UI

- **Issue:** [DAIRN GAME STATION](https://github.com/DAIRN-Universe/uki-game-station/issues/1)
- **Branch:** `feature/dgs-01`
- **Phase:** 2 implementation complete; awaiting target-server verification.

## Scope and implementation

Added an animated, full-screen Bash menu as the no-argument `dgs` experience and as `gamectl dgs-menu`. The two frontends remain distinct: plain `gamectl` continues to open the original technical dashboard, while `dgs` opens the new DAIRN GAME STATION presentation. Supplying arguments to `dgs` continues to forward them unchanged to the existing `gamectl` CLI.

The DGS Game Collection and DAIRN Games entries suspend the DGS screen and call the existing `library_menu` and `dashboard_menu` functions in the same gamectl process; returning from either destination resumes DGS. This preserves the original library, launcher, runtime, synchronization, and other gamectl core paths without duplicating them or replacing the technical TUI. DGS-specific menu logic and buffered rendering live in `src/tui/75_dgs_menu.sh` and `src/tui/76_dgs_render.sh`; sprites, artwork, themes, and locales remain in `assets/dgs/`.

The implementation is in `src/tui/75_dgs_menu.sh`, included in the generated `bin/gamectl` by `scripts/build.sh`. Locales (`KK`, `RU`, `EN`), the retro theme, and Uki idle/blink/fly sprite frames are separate resources under `assets/dgs/`. The interface includes arrow/Enter/Esc navigation, a pulsing selection cursor, animated branding and background, periodic owl blink/fly motion, a static system-monitor placeholder, settings persistence, resize redraw, reduced-motion mode, and terminal restoration on exit and signals.

The monitor intentionally reports `N/A`; live telemetry and additional emulator adapters are outside Phase 2. Existing `fzf`-based destinations retain their requirements and show a localized missing-dependency message when `fzf` is unavailable. The UI uses ANSI terminal output and does not require Xorg or Wayland.

## Deliverables

- Terminal capture: [`docs/captures/dgs-menu.txt`](docs/captures/dgs-menu.txt). ANSI colors and terminal-control sequences are omitted from this readable text capture.
- Automated PTY coverage: `tests/test_dgs_ui.py`.
- Updated install/package paths for external DGS assets: `install.sh`, Debian, Arch, Nix, and Python packaging metadata.
- User-facing overview and controls: `README.md`.

## Verification

| Check | Result |
| --- | --- |
| `./scripts/build.sh` | PASS — modular Bash sources bundled into `bin/gamectl`. |
| `make lint` | PASS — Bash syntax and module-size checks; ShellCheck is not installed in this environment. |
| `python3 -m unittest discover -s tests -p 'test_dgs_ui.py' -v` | PASS — 7 PTY tests: navigation/settings persistence, all three locales, reduced motion, monitor placeholders, missing-`fzf` fallback, resize, `SIGINT` and `SIGTERM` restoration. |
| `python3 -m unittest discover -s tests -p 'test_dgs_foundation.py' -v` | PASS — 4 entry-point, asset lookup, and CLI compatibility tests. |
| `make test` | ENVIRONMENT-LIMITED — 143/149 checks passed; remaining failures involve unavailable `fzf`, Cargo, and the unbuilt native downloader binary. |

PTY tests exercise a Linux pseudo-terminal. ShellCheck and Cargo were not installed and `bin/gamectl-depot-dl` was not built; the Debian/native-downloader checks in the broader suite therefore could not pass. The Lenovo Ubuntu Server itself and an actual SSH session were not available, so target TTY/SSH behavior remains unverified.

## Clarified architecture acceptance checks

| Acceptance check | Evidence / status |
| --- | --- |
| `dgs` without arguments opens the animated frontend; plain `gamectl` retains the original technical dashboard. | PASS by entry-point and dispatch inspection (`bin/dgs`, `src/main.sh`, `src/gamectl_runner/__init__.py`); the existing foundation tests verify DGS defaults and argument forwarding. |
| Existing `gamectl` commands and arguments continue to use their established routes, including runtime inspection and synchronization. | PARTIAL — the entry point still forwards CLI arguments directly and the existing regression suite covers the CLI; the latest full run was environment-limited (143/149 checks passed). |
| DGS links to the existing library and dashboard using the shared gamectl core, and returns to DGS after those interfaces exit. | PASS by implementation inspection (`dgs_open_existing` suspends DGS, invokes the existing functions, then resumes DGS); interactive nested-screen behavior still needs verification on the target terminal. |
| Switching screens restores terminal modes, cursor visibility, and screen state, including errors and signals. | PARTIAL — PTY tests cover DGS exit and signal restoration; they do not yet exercise every nested-interface error/signal path. |
| Both interfaces work in a Linux TTY and over SSH without a graphical desktop. | PENDING target-server verification; local PTY coverage is not a substitute for the Lenovo TTY/SSH check. |
| The System Monitor presents unavailable values honestly; live telemetry and emulator integration remain deferred. | PASS — the monitor shows `N/A` and explicitly identifies live monitoring as Phase 3 work; PTY coverage checks the placeholder. |

## Target-server follow-up

Stop here for Phase 2. Do not merge into `main`; wait for target-server verification. On the Lenovo server, verify plain `gamectl` still opens the original technical dashboard and no-argument `dgs` opens the animated menu; confirm CLI runtime inspection and synchronization remain available. In a local Linux TTY and an SSH session without `DISPLAY`/Wayland, open each existing destination from DGS and return, test resize and terminal/cursor/screen restoration after normal exit, errors, `Ctrl-C`, and disconnect, and confirm the game collection/dashboard work with `fzf` installed. Report any target-specific issues before beginning Phase 3.