# Tasks: 011 Playlist Cover Art & Header Theme Swatches

- [x] T001 Create Spec Kit artifacts (`spec.md`, `plan.md`, `tasks.md`) in `specs/011-playlist-art-and-header-swatches/`
- [x] T002 Fix `CustomImage` repaint lifecycle in `customimage.h` and `customimage.cpp` (`geometryChange`, `itemChange`, `setPixmap`)
- [x] T003 Harden `getLibraryGroups()` cover selection and add `TC-ENG-21` diagnostic check in `musicloader.cpp`
- [x] T004 Fix `PlaylistPanel.qml` direct `pixmap` bindings, `grpCoverImg` `radius: 6`, `cacheBuffer`, header truncation, and `CoverGalleryStage.qml` null fallback
- [x] T005 Restore theme color swatches in `Main.qml` across normal (`1080x680`), smaller (`860x560`), and compact (`580x310`) layouts + `__SCROLL_` test hook
- [x] T006 Build `appASSIGMENT_MusicPlayer.exe`, run full diagnostics (`41/41 PASS`, `TOTAL_LAYOUT_ISSUES=0`), and visually inspect all verification screenshots
