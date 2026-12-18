# Feature Specification: 014 — Open-Reel 10.5" Studio Deck, Cinema 4 Art Modes & Zero-Lag Window Resize

## Overview
- Eliminate horizontal and general window resize stutter across every UI mode (`Turntable`, `Cassette / Open-Reel`, `Cover Art`, `Lyrics`, `Gallery`, `Cinema`, and frosted drawers/sheets), achieving `< 8.0 ms/step` average polish/resize time (`TC-PERF-02`).
- Upgrade `CassetteDeckView.qml` with a smoked-acrylic transparent cassette window revealing dynamic oxide tape packs + visible tape path over dual rollers, and add a 1-click **10.5" Open-Reel Studio Tape Machine** mode with twin 3-slot brushed-aluminum NAB reels, tension arms, 3-head block, and live analog tape tension/VU gauge.
- Upgrade `CinemaStageOverlay.qml` with a 1-click Art Style switcher cycling **4 Cinema Art Visualizer Modes**: `0 = Halo 360°`, `1 = CRT Wave`, `2 = Tạp Chí`, and `3 = Lụa`.

## Acceptance Criteria
1. **Zero-Lag Resize (`TC-PERF-02`):** Horizontal resize sweep across `Turntable`, `Cover`, `Cassette`, `Lyrics`, and `Gallery` modes averages `< 8.0 ms/step`.
2. **Smoked-Window C-90 & 10.5" Open-Reel (`CassetteDeckView.qml`):** 1-click `[C-90 | 10.5" REEL]` pill toggles cleanly without breaking playback clicks; fixed `468×332` GPU-scaled stage renders crisp details at zero resize CPU cost.
3. **Cinema 360° Radial Halo & 4 Art Styles (`CinemaStageOverlay.qml`):** 1-click dock pill switches cleanly through `Halo 360°`, `CRT Wave`, `Tạp Chí`, and `Lụa` with GPU-scaled canvases and CLI `--pl-group` hooks.
4. **Regression & Visual Check:** All DSP/Analog/Engine diagnostics + `TC-PERF-02` PASS (`exit 0`), `0` `QML_ERROR` warnings, `TOTAL_LAYOUT_ISSUES=0`, and 5 showcase screenshots verified visually.
