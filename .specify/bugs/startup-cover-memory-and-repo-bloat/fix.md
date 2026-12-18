# Bug Fix: High Startup Cover RAM Footprint, Duplicate Bundle Resources, and Tooling/Script Bloat

- **Slug**: startup-cover-memory-and-repo-bloat
- **Fixed**: 2026-11-24T22:57:35+07:00
- **Assessment**: ./assessment.md
- **Status**: applied

## Summary

Migrated Spec Kit scripts to Python (`--script py`), split artwork caching into `<= 160×160` playlist thumbnails plus on-demand `1024×1024` active cover loading, bounded `m_waveformCache` to 32-entry LRU, eliminated duplicate and unused `Icon/` bundle entries, consolidated `tools/master_track.py`, archived one-off assets/scripts non-destructively via `shutil.move`, and aligned `TrayController`, `.gitignore`, and `README.md` to `AURALIS`.

## Changes

| File | Change | Notes |
|------|--------|-------|
| `.specify/scripts/python/*` | added (`specify init --script py`) | Replaced Windows-blocked PowerShell scripts; `.specify/scripts/powershell` archived under `_backup_audit_20261124/specify_powershell_scripts`. |
| `musicloader.h`, `musicloader.cpp` | modified | Extracted shared ID3/cover helpers, stored `<= 160×160` thumbs in `m_metaMap`, added `loadActiveAlbumArtForPath()` (`1024×1024`), bounded `m_waveformCache` (32 LRU), updated `TC-ENG-03`. |
| `CMakeLists.txt`, `Resource.qrc` | modified | Linked `Resource.qrc` once on `qt_add_executable`, removed duplicate `RESOURCES` block from `qt_add_qml_module`, dropped 5 unused icons. |
| `Icon/*`, `VolumeBar.qrc`, `test_run.log` | archived (`shutil.move`) | Moved 6 unreferenced assets and stale `test_run.log` to `_backup_audit_20261124/`. |
| `traycontroller.cpp` | modified | Replaced all 5 `"VynilPlayer"` strings with `"AURALIS"`. |
| `tools/master_track.py`, `tools/archive_batches/*` | added / archived | Added unified `master_track.py` CLI and archived 25 historical batch files to `tools/archive_batches/`. |
| `.gitignore`, `README.md` | modified | Ignored `test_run.log`, `.venv_ppt/`, `_backup_audit_*/`, `projects/`; updated README to reflect AURALIS architecture. |

## Diff Highlights

```cmake
# CMakeLists.txt — embed Resource.qrc once without duplicating Icon/* inside qt_add_qml_module
qt_add_executable(appASSIGMENT_MusicPlayer
    main.cpp
    Resource.qrc
)
```

```cpp
// musicloader.cpp — compact 160x160 playlist thumbnail cache vs 1024x1024 active hero art
static QPixmap scalePlaylistThumbPixmap(const QPixmap &src) {
    if (src.isNull()) return src;
    constexpr int kMaxThumbDim = 160;
    if (src.width() > kMaxThumbDim || src.height() > kMaxThumbDim) {
        return src.scaled(kMaxThumbDim, kMaxThumbDim, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    }
    return src;
}
```

## Tests Added or Updated

- `MusicLoader::runEngineDiagnostics()` (`TC-ENG-03`) — updated to enforce both `<= 160×160` playlist thumbnail bounds across `m_metaMap` and `512..1024 px` high-resolution active hero artwork (`Active=1024x1024`).

## Local Verification

- Commands run:
  - `C:\Qt\Tools\CMake_64\bin\cmake.exe --build build/Desktop_Qt_6_9_3_llvm_mingw_64_bit-Debug` → `EXIT=0`
  - `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` → `TC-ENG-03: PASS (Active=1024x1024)`, `31/31 PASS`, `QML_ERROR_COUNT=0`.

## Deviations from Assessment

- Exact count of archived historical batch scripts/reports moved to `tools/archive_batches/` was `25` files (24 `.py` batch scripts + `audit_report.json`), leaving `8` reusable tools directly inside `tools/` (`align_lyrics_mms.py`, `analyze_automix_metadata.py`, `audit_disk_bloat.py`, `audit_library.py`, `master_track.py`, `media_common.py`, `separate_vocals.py`, `verify_mastered_library.py`).
- Also added `projects/` alongside `.venv_ppt/`, `test_run.log`, and `_backup_audit_*/` in `.gitignore` so temporary research artifacts stay ignored.

## Follow-ups

- Formal end-to-end verification in Step 5 (`speckit-bug-test`): run `tools/verify_mastered_library.py`, `tools/master_track.py --help`, Spec Kit Python `check_prerequisites.py --paths-only`, and inspect fresh UI screenshots before authoring `test.md`.
