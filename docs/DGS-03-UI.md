# DGS-03 — gamectl-style cockpit refinement

Based on 68e690d77c96a31f7b9563f6d528c6c39e975c05 and the owner's light-terminal screenshot. Rounded functional borders (ASCII fallback), purple headings, reverse-video selection, neutral unknown metrics, rounded utilization bars. No decorative graphics or new dependencies. Existing telemetry, input and dirty-row renderer retained. Wide layout framed; compact layout unchanged.

Source/bundle module contents checked before replacement. Runtime and PTY tests not executed here; run `./scripts/build.sh --check`, `make lint`, `python3 -m unittest discover -s tests -p 'test_dgs_ui.py' -v`, and verify light/dark terminals, narrow widths, SSH and Linux console before merging. Existing terminal capture is retained as historical evidence.
