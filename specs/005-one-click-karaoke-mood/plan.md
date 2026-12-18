# Implementation Plan: 1-Click Karaoke Sing Mode, Mood Pills & Glass Weather Particles

- Add `"mic"` icon to [AppIcon.qml](AppIcon.qml).
- Add `karaokeSingActive`, `toggleKaraokeSingMode()`, `applyVibeScene(4)`, and `TC-ENG-17` to [musicloader.h](musicloader.h) & [musicloader.cpp](musicloader.cpp).
- Create [WeatherParticlesOverlay.qml](WeatherParticlesOverlay.qml) for Rain/Fireplace particle feedback.
- Update [ControlConsolePanel.qml](ControlConsolePanel.qml) with 1-Click `Karaoke` + 4 `Mood Pills`.
- Default `wordByWordEnabled: true` and add an inline Guide-Vocal control strip in [LiveLyricsStage.qml](LiveLyricsStage.qml).
