# Bug Assessment: High Startup Cover RAM Footprint, Duplicate Bundle Resources, and Tooling/Script Bloat

- **Slug**: startup-cover-memory-and-repo-bloat
- **Created**: 2026-11-24T22:48:00+07:00
- **Source**: Whole-repository audit report (`ponytail-audit` findings `#5`, `#6`, `#7`, `#8`)
- **Verdict**: valid
- **Severity**: medium

## Report (verbatim or summarized)

> 1. `#5` Spec Kit PowerShell `.ps1` scripts fail under Windows `ExecutionPolicy` unless switched to the Python script backend (`--script py`). *(Resolved via `specify init --script py` in Step 1.)*
> 2. `#6` `ScanMusicFiles()` retains full `1024×1024` `QPixmap` cover art (`~4 MB` RGBA per song) inside `m_metaMap` for all library tracks on the GUI thread even though playlist delegates only display compact thumbnails, and `m_waveformCache` grows unbounded.
> 3. `#7` All 19 `Icon/*` assets are embedded twice (`CMakeLists.txt` `RESOURCES` + `Resource.qrc`), alongside 6 unreferenced assets (`Icon/vinyl-realistic.png` 223 KB, `Icon/rose-petals.svg`, `Icon/heart.svg`, `Icon/heart-filled.svg`, `Icon/repeat.svg`, `VolumeBar.qrc`).
> 4. `#8` `tools/` contains 27 single-use batch scripts (`~2,600` duplicate lines), `traycontroller.cpp` hardcodes `"VynilPlayer"`, `README.md` is stale, and `.gitignore` omits `test_run.log`, `.venv_ppt/`, `_backup_*/`.

## Symptom

As the music library scales from 35 to hundreds of tracks, uncompressed `1024×1024` `QPixmap` storage in `m_metaMap` consumes multiple megabytes per track (`~140 MB` at 35 tracks -> `~2+ GB` at 500 tracks) and `m_waveformCache` never evicts old entries. Meanwhile, the executable embeds duplicate and orphaned `Icon/` resources, the System Tray announces `"VynilPlayer"` instead of `"AURALIS"`, and `tools/` requires reading batch scripts instead of one reusable mastering CLI.

## Reproduction

1. Inspect `musicloader.cpp:711-758, 824-857` and check every `getAlbumArt` caller across `*.qml` (`PlaylistPanel.qml:706, 1076, 1202, 1357`): full `1024×1024` cover pixmaps are stored in `m_metaMap` for every file despite only `PlaylistPanel.qml` thumbnails calling `getAlbumArt()`, while main stage cover/vinyl art reads `musicLoader.albumArt`.
2. Inspect `CMakeLists.txt:45-65` and `Resource.qrc:1-23`: both register the exact same `Icon/*` paths, and `Select-String` shows 0 references to `vinyl-realistic.png`, `rose-petals.svg`, `heart.svg`, `heart-filled.svg`, `repeat.svg`, and `VolumeBar.qrc`.
3. Inspect `traycontroller.cpp:49, 80, 84, 111, 137`: displays `"VynilPlayer"`.
4. Run `Get-ChildItem .\tools\*.py`: 30 Python files including 24+ one-off batch scripts.

## Suspected Code Paths

- `musicloader.cpp:464-471, 711-758, 849-853, 376-384, 880-885` (`scaleCoverArtPixmap`, `parseId3AndCompanionLyrics`, `ScanMusicFiles`, `playAtInternal`)
- `musicloader.cpp:98-105, 2380-2398` and `musicloader.h:616` (`m_waveformCache`)
- `CMakeLists.txt:13-77` & `Resource.qrc:1-23` & `VolumeBar.qrc` & unused `Icon/*`
- `traycontroller.cpp:49, 80, 84, 111, 137`
- `tools/*batch*.py`, `.gitignore`, `README.md`

## Root Cause Hypothesis

Confidence: **high**. Rapid feature iteration preserved backward-compatible resource lists in `CMakeLists.txt` alongside `Resource.qrc`, retained legacy `"VynilPlayer"` strings in `TrayController`, kept full `1024×1024` `m_albumArt` scaling logic for `m_metaMap` cache entries, and left per-batch Python scripts unmerged in `tools/`.

## Proposed Remediation

**Preferred**:
1. Store compact `160×160` cover thumbnails (`scalePlaylistThumbPixmap`) in `m_metaMap[file].albumArt` for `getAlbumArt(file)`, and load high-resolution `1024×1024` artwork on demand (`loadHighResTrackCover(filePath)`) only when updating active `musicLoader.albumArt`. Bound `m_waveformCache` to an LRU cap of 32 entries. Update `TC-ENG-03` to enforce both thumbnail (`<= 160×160`) and active high-res (`<= 1024×1024`) bounds.
2. Pass `Resource.qrc` once to `qt_add_executable(...)` in `CMakeLists.txt`, remove the duplicate `RESOURCES` block from `qt_add_qml_module(...)`, archive the 6 unreferenced assets (`Icon/vinyl-realistic.png`, `Icon/rose-petals.svg`, `Icon/heart.svg`, `Icon/heart-filled.svg`, `Icon/repeat.svg`, `VolumeBar.qrc`) safely via `shutil.move` into `_backup_audit_20261124/unused_assets/`, and remove their 5 entries from `Resource.qrc`.
3. Update `"VynilPlayer"` → `"AURALIS"` in `traycontroller.cpp`.
4. Consolidate mastering workflows into one parameterized CLI `tools/master_track.py`, archive the 25 one-off batch scripts/reports cleanly via `shutil.move` to `tools/archive_batches/`, archive leftover `test_run.log` to `_backup_audit_20261124/`, update `.gitignore`, and bring `README.md` in sync with AURALIS architecture.

**Alternatives**:
- Decode covers asynchronously on a background thread (`QQuickImageProvider` with worker pool) — deferred unless cold startup over >1,000 tracks still shows >200ms ID3 parsing delay, because scaling down to 160×160 already cuts RAM ~97.5% with near-zero complexity.

**Files likely to change**:
- `musicloader.h`, `musicloader.cpp`
- `CMakeLists.txt`, `Resource.qrc`
- `traycontroller.cpp`
- `tools/master_track.py` (+ move batch files to `tools/archive_batches/`)
- `.gitignore`, `README.md`

**Tests to add or update**:
- `MusicLoader::runEngineDiagnostics()` → update `TC-ENG-03` to verify bounded thumbnail memory (`<= 160×160`) and active HD cover (`512..1024 px`).
- `tools/verify_mastered_library.py` & `tools/master_track.py --help`.

## Risks & Considerations

- Changing QML `RESOURCES` in `CMakeLists.txt`: confirm no QML component uses `qrc:/qt/qml/ASSIGMENT_MusicPlayer/Icon/...` paths (`Select-String` confirmed 100% of usages use `qrc:/Icon/...` or `:/Icon/...`, both served cleanly by `Resource.qrc` under `prefix="/"`).
- Non-destructive archival rule (`AGENTS.md` Principle II): never delete archived assets or batch scripts; relocate strictly via Python `shutil.move`.

## Open Questions

- None.
