# Implementation Plan: Playlist Smart-Group Cover Art & Responsive Theme Swatches

## Technical Approach
1. **C++ `CustomImage` (`customimage.h`, `customimage.cpp`)**:
   - Override `geometryChange(const QRectF &, const QRectF &)` and `itemChange(ItemChange, const ItemChangeData &)` to schedule `update()` once layout sizing resolves after delegate creation/recycling.
   - Strengthen `setPixmap()` dirty check to compare `cacheKey()`, `size()`, and `isNull()`, and still schedule `update()` for non-null pixmaps.
2. **C++ `MusicLoader` (`musicloader.cpp`)**:
   - Update `getLibraryGroups()` to pick the first track index whose `m_metaMap` entry has `!albumArt.isNull()`.
   - Add `TC-ENG-21` in `runEngineDiagnostics()` validating non-null `getAlbumArt()` (`>= 32x32`) across all `m_musicFiles` and all `album`, `artist`, and `genre` groups.
3. **QML `PlaylistPanel.qml` & `CoverGalleryStage.qml`**:
   - Add a `0x0` hidden `CustomImage` placeholder (`emptyArtHolder` / `emptyGalleryArtHolder`) so QML `pixmap` bindings always evaluate to a `QPixmap` rather than `null`.
   - Replace `Binding {}` blocks inside `tileCoverImg`, `detailCoverImg`, and `grpCoverImg` with direct qualified bindings (`tileSlot.modelData`, `groupCard.modelData`).
   - Add `radius: 6` on `grpCoverImg`, `cacheBuffer: 1200` on `albumArtistGridView` and `groupsListView`, integer `border.width: 1`, and `scrollActiveViewTo(yPx)` test helper.
   - Remove redundant `favFilterPill` from `PlaylistPanel` header bar so counts fit untruncated.
4. **QML `Main.qml`**:
   - Keep `quickLookRow` container `visible: true` across normal windows (`> 620px`); hide `| ART` sub-pill below `920px`; collapse center mode labels below `780px` and `HUD`/`DSP`/`Queue` labels below `1020px`.
   - Add a compact 4-dot theme selector pill to the compact transport `RowLayout`.
   - Support `__SCROLL_<px>__` in `applyV22FeatureConfig` to deterministically screenshot scrolled `PlaylistPanel` tabs.
