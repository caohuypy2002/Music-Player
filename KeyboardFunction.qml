import QtQuick
import QtQuick.Controls

Item {
    id: keyboardHandlerItem
    property var musicLoader
    property var playlistWindow
    property var equalizerWindow
    property var volumeBar
    property var rootWindow
    focus: true
    property bool isPlaying: false

    Connections {
        target: musicLoader
        function onPlayStateChanged(isPlaying) {
            keyboardHandlerItem.isPlaying = isPlaying
        }
    }

    onActiveFocusChanged: {
        if (!activeFocus && (!rootWindow || !rootWindow.activeFocusItem || rootWindow.activeFocusItem === rootWindow.contentItem)) {
            Qt.callLater(function() { keyboardHandlerItem.forceActiveFocus() })
        }
    }

    Keys.onPressed: (event) => {
        var focused = rootWindow ? rootWindow.activeFocusItem : null
        if (focused && focused !== keyboardHandlerItem && focused.text !== undefined) {
            return
        }
        if (rootWindow && rootWindow.hasBlockingModalOpen) {
            return
        }
        var hasCtrlOrAlt = Boolean(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))
        switch (event.key) {
        case Qt.Key_Space:
        case Qt.Key_MediaTogglePlayPause:
            if (musicLoader) {
                musicLoader.playPauseToggle()
            }
            event.accepted = true
            break
        case Qt.Key_MediaPlay:
            if (musicLoader) musicLoader.playMusic()
            event.accepted = true
            break
        case Qt.Key_MediaPause:
        case Qt.Key_MediaStop:
            if (musicLoader) musicLoader.pauseMusic()
            event.accepted = true
            break
        case Qt.Key_Right:
        case Qt.Key_MediaNext:
            if (musicLoader) musicLoader.nextMusic()
            event.accepted = true
            break
        case Qt.Key_Left:
        case Qt.Key_MediaPrevious:
            if (musicLoader) musicLoader.previousMusic()
            event.accepted = true
            break
        case Qt.Key_Up:
        case Qt.Key_VolumeUp:
            if (musicLoader) musicLoader.setVolume(Math.min(musicLoader.volume + 0.05, 1.0))
            event.accepted = true
            break
        case Qt.Key_Down:
        case Qt.Key_VolumeDown:
            if (musicLoader) musicLoader.setVolume(Math.max(musicLoader.volume - 0.05, 0.0))
            event.accepted = true
            break
        case Qt.Key_M:
        case Qt.Key_VolumeMute:
            if (hasCtrlOrAlt && event.key === Qt.Key_M) break
            if (volumeBar) {
                volumeBar.toggleMute()
            } else if (musicLoader) {
                musicLoader.setMuted(!musicLoader.muted)
            }
            event.accepted = true
            break
        case Qt.Key_S:
            if (hasCtrlOrAlt) break
            if (musicLoader) musicLoader.setShuffle(!musicLoader.isShuffle)
            event.accepted = true
            break
        case Qt.Key_R:
            if (hasCtrlOrAlt) break
            if (musicLoader) musicLoader.cycleRepeatMode()
            event.accepted = true
            break
        case Qt.Key_F:
            if (hasCtrlOrAlt) break
            if (musicLoader) musicLoader.toggleCurrentFavorite()
            event.accepted = true
            break
        case Qt.Key_L:
            if (hasCtrlOrAlt) break
            if (rootWindow) {
                var nextL = !rootWindow.isLyricsStageActive
                if (nextL) rootWindow.isGalleryStageActive = false
                rootWindow.isLyricsStageActive = nextL
            }
            event.accepted = true
            break
        case Qt.Key_P:
            if (hasCtrlOrAlt) break
            if (playlistWindow) playlistWindow.toggle()
            event.accepted = true
            break
        case Qt.Key_E:
            if (hasCtrlOrAlt) break
            if (equalizerWindow) equalizerWindow.toggle()
            event.accepted = true
            break
        case Qt.Key_BracketLeft:
            if (musicLoader) musicLoader.adjustLatencyOffset(-25)
            event.accepted = true
            break
        case Qt.Key_BracketRight:
            if (musicLoader) musicLoader.adjustLatencyOffset(25)
            event.accepted = true
            break
        case Qt.Key_B:
            if (musicLoader && !(event.modifiers & Qt.ControlModifier)) {
                musicLoader.toggleAbLoopStep()
                event.accepted = true
            }
            break
        case Qt.Key_J:
            if (musicLoader && !hasCtrlOrAlt) {
                musicLoader.jumpToChorus()
                event.accepted = true
            }
            break
        case Qt.Key_1:
        case Qt.Key_2:
        case Qt.Key_3:
        case Qt.Key_4:
            if (musicLoader && !hasCtrlOrAlt) {
                var cueSlot = event.key - Qt.Key_1
                if (event.modifiers & Qt.ShiftModifier) {
                    musicLoader.clearHotCue(cueSlot)
                } else {
                    musicLoader.triggerHotCue(cueSlot)
                }
                event.accepted = true
            }
            break
        case Qt.Key_D:
            if (rootWindow && (event.modifiers & Qt.ShiftModifier) && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.toggleDayNightTheme()
                event.accepted = true
            } else if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.toggleMiniDock()
                event.accepted = true
            }
            break
        case Qt.Key_G:
            if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.toggleDesktopLyrics()
                event.accepted = true
            }
            break
        case Qt.Key_T:
            if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.cycleHeroStage()
                event.accepted = true
            }
            break
        case Qt.Key_C:
            if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.isLyricsStageActive = false
                rootWindow.isGalaxyStageActive = false
                rootWindow.isGalleryStageActive = !rootWindow.isGalleryStageActive
                event.accepted = true
            }
            break
        case Qt.Key_X:
            if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.isLyricsStageActive = false
                rootWindow.isGalleryStageActive = false
                rootWindow.isGalaxyStageActive = !rootWindow.isGalaxyStageActive
                event.accepted = true
            }
            break
        case Qt.Key_H:
            if (rootWindow && !(event.modifiers & Qt.ControlModifier)) {
                rootWindow.hudExpanded = !rootWindow.hudExpanded
                event.accepted = true
            }
            break
        case Qt.Key_Question:
            if (rootWindow) {
                rootWindow.openQuickTour()
                event.accepted = true
            }
            break
        case Qt.Key_K:
            if (rootWindow && (event.modifiers & Qt.ControlModifier)) {
                rootWindow.toggleCommandPalette()
                event.accepted = true
            }
            break
        case Qt.Key_Q:
            if (rootWindow && (event.modifiers & Qt.ControlModifier)) {
                rootWindow.requestFullQuit()
                event.accepted = true
            }
            break
        }
    }
}
