# DGS-02A — Rendering Optimization and Visual Redesign

- **Issue:** DGS-02A, follow-up to Phase 2 of [DAIRN GAME STATION](https://github.com/DAIRN-Universe/uki-game-station/issues/1)
- **Branch:** `feature/dgs-01`
- **Phase:** Phase 2 visual/rendering correction; no Phase 3 work started.

## Rendering and presentation

`src/tui/76_dgs_render.sh` builds ANSI-colored rows in memory, compares each row with the previous frame, and batches cursor-addressed dirty-row updates into a single write. Erase-to-end-of-line clears obsolete sprite characters. The only full-screen clears occur on initial entry, a view transition, resize, or screen recovery; animation does not repeatedly clear the display. Terminal dimensions are queried only at entry and on resize, and artwork is loaded once per menu session to reduce CPU and SSH traffic.

The redesigned scene uses a dedicated large ASCII DAIRN wordmark with GAME STATION below, a navy background independent of the terminal palette, a left-side owl and fixed-position right-side menu, animated stars/logo glow/cursor and idle/blink/fly Uki poses, Great Steppe art, decorative borders, and a reserved system-monitor panel. `retro.conf` provides the ANSI 16-color fallback and `retro-256.conf` adds the 256-color palette. Artwork, sprite poses, themes, and KK/RU/EN locale strings remain separate from rendering and menu logic under `assets/dgs/`.

The menu retains reduced-motion mode, keyboard navigation, the existing `gamectl` interface and CLI routes, and terminal cursor/mode restoration. The layout is covered at 100×30, 70×20, and 50×20; narrower terminals fall back to a compact menu. Live telemetry and emulator integration remain deferred.

## Before-and-after captures

- Before: [`docs/captures/dgs-before.png`](docs/captures/dgs-before.png), the screenshot attached to the linked GitHub comment.
- After: [`docs/captures/dgs-menu.txt`](docs/captures/dgs-menu.txt), captured from the updated UI in a 100×30 PTY with reduced motion; ANSI colors and control sequences are omitted for readability.

## Verification

| Check | Result |
| --- | --- |
| `python3 -m unittest discover -s tests -p 'test_dgs_*.py' -v` | PASS — 16 entry-point and PTY tests covering idle no-clear behavior, dirty rows, fixed cursor-label columns, 16-color background fallback, responsive layout, resize/view redraw, localization, reduced motion, and terminal/cursor restoration. |
| `make lint` | PASS — Bash syntax and module-size budget (46 modules); ShellCheck is not installed. |
| `./scripts/build.sh --check` | PASS — generated `bin/gamectl` synchronized with modular sources. |
| `git diff --check` | PASS. |
| `bin/gamectl --version` and `bin/gamectl --help` | PASS — existing CLI entry points remain available. |

The PTY regressions show no `ESC[2J` or `ESC[J` sequences during idle animation, and changed rows are emitted by cursor addressing with erase-to-end-of-line. Local PTY coverage does not replace verification on the Lenovo Ubuntu Server: Linux TTY and SSH checks remain pending.

## Follow-up

Commit and push this Phase 2 correction to `feature/dgs-01`. Do not merge into `main`, close Issue #1, or proceed to Phase 3; wait for target-server verification.