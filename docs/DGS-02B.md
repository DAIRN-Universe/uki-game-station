# DGS-02B — Layout refinement (proposed)

Baseline: `c051b6a1b7f93310dc3c4ac3b8f8b387d205b089`. The actual `docs/captures/dgs-menu.txt` recording is kept intact.

- Rounded owl silhouette, facial disks and wings; five-row animation frames and fixed eye position.
- Consistent centered frame width, three-row steppe horizon and better-balanced main scene.
- Dedicated settings and monitor areas; narrow terminal fallback and last-column auto-wrap protection.
- Preserve incremental rendering, launcher behavior, locales and reduced motion. Monitoring is still a placeholder.

Verification: original renderer matched the bundled module and both were updated together. Runtime tests have not been executed. Run `./scripts/build.sh --check`, `make lint` and `python3 -m unittest discover -s tests -p 'test_dgs_ui.py' -v`, then check TTY/SSH on Lenovo and regenerate the real capture.
