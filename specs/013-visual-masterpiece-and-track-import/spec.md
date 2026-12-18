# Feature Specification: 5 Flagship Visual Upgrades & Import of "Wrong Times (Remake)"

**Feature Branch**: `013-visual-masterpiece-and-track-import`
**Created**: 2026-11-26
**Status**: In Progress

## Overview
Combines two user requests:
1. Import, Studio-Master (`-14 LUFS` ReplayGain, 1024x1024 ID3v2.3 cover art, Demucs + MMS_FA word-synced ELRC, AutoMix MIR analysis, and pre-cached AI Karaoke beat) the newly downloaded track `Wrong Times (Remake)` by `YoungPuppy & Dangrangto (ft. Gaz, Công Hoàng)` into `Music/`.
2. Deliver all 5 visual aesthetic upgrades across the application without altering core playback reliability:
   - **VU-1**: Domain-warped *Liquid Aurora Mesh* GLSL backdrop shader (`shaders/ambient_mesh.frag`) with light/dark mode support + diagonal specular glass rims (`FrostedSurface.qml`).
   - **VU-2**: Interactive 3D parallax sleeve tilt + holographic foil sheen + half-exposed record slide (`HeroDeckStage.qml`, `CoverGalleryStage.qml`) + stationary anisotropic studio light cone across vinyl grooves.
   - **VU-3**: *Apple Music Sing* horizontal syllable liquid sweep, depth-of-field blur on distant lyric lines (`LiveLyricsStage.qml`), and 3 breathing countdown orbs on instrumental/intro breaks (`CinemaStageOverlay.qml`).
   - **VU-4**: 6 Iconic Visual Skins including *Braun Daylight* (Light Mode) and *Cyber Neon OLED*, plus a new *Transparent Compact Cassette Deck* (`CassetteDeckView.qml`) mode with dynamic dual-reel tape transfer.
   - **VU-5**: Redesigned `CinemaStageOverlay.qml` replacing the hard circular backdrop and boxy bars with seamless Liquid Aurora Mesh, a mirrored Catmull-Rom/bezier Silk Ribbon spectrum, an interactive timeline scrubber, and a `DynamicIslandToast.qml` floating pill notification.
