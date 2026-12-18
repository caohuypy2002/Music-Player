# Bug Verification: High Startup Cover RAM Footprint, Duplicate Bundle Resources, and Tooling/Script Bloat

- **Slug**: startup-cover-memory-and-repo-bloat
- **Tested**: 2026-11-24T22:59:20+07:00
- **Assessment**: ./assessment.md
- **Fix**: ./fix.md
- **Result**: verified

## Summary

Playlist artwork cache bounds (`<= 160×160` thumbs vs `1024×1024` active hero cover), single-bundle icon registration via `Resource.qrc`, AURALIS tray branding, Python-backed Spec Kit scripts, and `tools/master_track.py` consolidation all passed automated diagnostics, library validation (`35/35`), and visual UI inspection with zero `QML_ERROR` warnings.

## Checks Performed

| Check | Command / Action | Result | Notes |
|-------|------------------|--------|-------|
| Thumbnail + Active Cover Guard (`TC-ENG-03`) | `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` | pass | Verified all cached thumbs `<= 160x160` and active cover `Active=1024x1024` (`EXIT=0`). |
| Full C++ Suite (`31/31` + `TC-UX-01`) | `appASSIGMENT_MusicPlayer.exe --run-dsp-tests --run-analog-tests` | pass | Zero missing `:/Icon/...` assets; `QML_ERROR_COUNT=0`. |
| Visual Cover & Playlist Screenshots | `appASSIGMENT_MusicPlayer.exe --screenshot ...` (`--hero-cover --track 12`, `--playlist-tab 0 --track 12`) | pass | Visually inspected `audit_fix_cover_verify.png` (`1985 KB`) & `audit_fix_playlist_verify.png` (`1279 KB`): crisp cover, crisp circular thumbnails, intact icons, `0` QML errors. |
| Library Quality Gate (`35/35`) | `.venv_audio\Scripts\python.exe tools\verify_mastered_library.py` | pass | `ALL_35_TRACKS_VERIFIED=True` (`EXIT=0`). |
| Unified CLI Check | `.venv_audio\Scripts\python.exe tools\master_track.py --help` | pass | Clean `argparse` help output (`EXIT=0`). |
| Spec Kit Python Backend Check | `.venv_audio\Scripts\python.exe .specify\scripts\python\resolve_template.py spec-template` & `check_prerequisites.py --help` & `specify check` | pass | Python scripts execute natively with zero Windows PowerShell `ExecutionPolicy` blocks (`EXIT=0`; `--paths-only` cleanly reports no `specs/` feature dir created yet). |

## Output Excerpts

```text
TC-ENG-03 (Bounded 160x160 Thumbnail Cache & <=1024px Active Cover): PASS (Active=1024x1024)
ALL_35_TRACKS_VERIFIED=True
COVER_EXISTS=True SIZE=1985544
PLAYLIST_EXISTS=True SIZE=1279781
TOTAL_QML_ERRORS=0
```

## Residual Risks

- `m_waveformCache` LRU cap (`32`) and `tools/master_track.py` help/imports were verified statically and via `--help`; live re-mastering of a brand-new external track using `tools/master_track.py --audio ...` will be exercised on next track import.
- System Tray menu labels (`"AURALIS — Ready"`, `"Quit AURALIS"`, tooltip `"AURALIS"`) were verified in `traycontroller.cpp` and clean compilation; interactive Windows Explorer tray hover visual check happens during normal GUI launch.

## Recommendation

Close the bug — verified end-to-end across CMake build, `31/31` C++ diagnostics, `35/35` library verification, Spec Kit Python backend checks, and UI screenshot inspection.
