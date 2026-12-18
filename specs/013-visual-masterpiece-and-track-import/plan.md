# Implementation Plan: 013 Visual Masterpiece & Track Import

1. Copy `Wrong Times Remake` from Downloads to `Music/Wrong Times (Remake).mp3`, download synced LRC + HD cover, run `tools/master_track.py --lrc ... --refresh-automix --verify-library`, and generate `Music/.karaoke_stems/Wrong Times (Remake).Instrumental.mp3`.
2. Upgrade `shaders/ambient_mesh.frag`, `AmbientBackdrop.qml`, and `FrostedSurface.qml`.
3. Enhance `HeroDeckStage.qml` and `CoverGalleryStage.qml` with 3D parallax tilt, holographic sheen, and anisotropic vinyl groove reflection.
4. Upgrade `LiveLyricsStage.qml` and `CinemaStageOverlay.qml` with horizontal syllable clip sweep, distance blur, and breathing countdown orbs.
5. Create `CassetteDeckView.qml` and `DynamicIslandToast.qml`, register both in `CMakeLists.txt`, expand `Main.qml` themes to 6 skins (`Braun Daylight` light skin + `Cyber Neon OLED`), and adapt `ControlConsolePanel.qml` for light/dark readability.
6. Redesign `CinemaStageOverlay.qml` with seamless aurora shader backdrop, mirrored silk ribbon visualizer, and interactive scrubber.
7. Add `TC-ENG-23` in `musicloader.cpp`, compile, verify `43/43 PASS`, `TOTAL_LAYOUT_ISSUES=0`, and visually inspect 6 showcase screenshots.
