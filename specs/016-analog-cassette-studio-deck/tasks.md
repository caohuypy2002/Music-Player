# Tasks — `specs/016-analog-cassette-studio-deck`

- [x] Create `spec.md`, `plan.md`, and `tasks.md`
- [x] Implement physics-grade C++ Tape DSP (`Jiles-Atherton 2×`, `Wow/Flutter/Azimuth`, `7.5/15 IPS`, `Dynamic Dolby B`), WASAPI `350 ms` tail-drain foley, and `TC-DSP-12..14` in `audiodspengine.h/.cpp`
- [x] Integrate Signal Path (`Type/IPS/Wear/Dolby`), Pure reset, and `TC-ENG-25` in `musicloader.cpp`
- [x] Upgrade `CassetteDeckView.qml` (7-pill calibration bar, `MINT/WARM/WORN`, live IPS & shuttle scrub sync) & zero-FBO `HeroDeckStage.qml` halos
- [x] Build with CMake `-O2`, run 51-test diagnostic suite (`TC-PERF-02 < 8ms`), and verify 4 screenshots (`TOTAL_QML_ERRORS=0`)
