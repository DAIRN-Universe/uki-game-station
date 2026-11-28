# DGS-02A — Eliminate Terminal Animation Flickering

- **Issue:** DGS-02A, follow-up to Phase 2 of [DAIRN GAME STATION](https://github.com/DAIRN-Universe/uki-game-station/issues/1)
- **Branch:** `feature/dgs-01`
- **Phase:** 2 rendering correction; no Phase 3 work started.

## Implementation

`dgs_render_content()` now composes each frame in memory. `dgs_render()` splits the ANSI-rendered frame into rows, compares it with the previous frame, and emits only changed rows using cursor addressing and erase-to-end-of-line. Changed rows are accumulated and sent in one terminal write; rewriting a moved owl row or clearing a row that disappeared also removes stale sprite characters.

The renderer performs a full-screen redraw only on initial entry, a view transition, or resize/re-entry recovery. Resize state is consumed by the renderer so a `SIGWINCH` received while waiting for input still triggers the next full redraw. Cursor animation uses a fixed-width field so the selected label does not shift between `>` and `>>` frames. Existing background, branding, owl, reduced-motion, localization, navigation, and `gamectl` CLI behavior are retained.

## Verification

| Check | Result |
| --- | --- |
| `python3 -m unittest discover -s tests -p 'test_dgs_*.py' -v` | PASS — 12 entry-point and PTY tests, including no idle full-screen clears, dirty-row updates, stable cursor-label alignment, screen/resize redraws, localization, navigation, and terminal restoration. |
| `make lint` | PASS — Bash syntax and module-size checks; ShellCheck is not installed. |
| `git diff --check` | PASS. |
| `./scripts/build.sh --check` | PASS — `bin/gamectl` synchronized with modular sources. |
| `./tests/test_cli.sh < /dev/null && ./tests/test_tui_ergonomics.sh` | INCOMPLETE — the broader legacy CLI harness exceeded the 120-second limit. Its output included failures in doctor-audit, Debian packaging, native downloader, and release-asset checks; the TUI ergonomics script was not reached. |

PTY tests confirm idle animation emits no `ESC[2J` or `ESC[J` clear sequences, static subtitle rows are not retransmitted, cursor-addressed updates are used, and full redraws occur for screen changes and resize. TTY/SSH verification on the Lenovo Ubuntu Server remains pending; local PTY results do not replace that target check.

## Follow-up

Commit and push this correction to `feature/dgs-01` for review. Do not merge into `main` or proceed to Phase 3; wait for target-server verification.