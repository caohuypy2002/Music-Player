import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Controls as Controls
import QtQuick.Effects
import MusicLoader 1.0
import CustomImage 1.0

Window {
    id: root
    width: 1080
    height: 680
    minimumWidth: 540
    minimumHeight: 270
    visible: true
    title: "Music Player • Cockpit Edition"
    color: currentTheme.bgBottom

    property bool forceQuitApp: false
    property bool minimizeToTrayOnClose: false
    property bool isWindowResizing: false
    property real settledSceneWidth: 1080
    property real settledSceneHeight: 680

    Timer {
        id: windowResizeIdleTimer
        interval: 130
        repeat: false
        onTriggered: {
            root.isWindowResizing = false
            root.settledSceneWidth = sceneRoot.width
            root.settledSceneHeight = sceneRoot.height
        }
    }

    onClosing: (close) => {
        if (!forceQuitApp && root.minimizeToTrayOnClose && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun)
            && typeof trayController !== "undefined" && trayController && trayController.systemTrayAvailable) {
            close.accepted = false
            root.hide()
            trayController.notifyMinimizedOnce()
            return
        }
        forceQuitApp = true
        if (musicLoader) musicLoader.pauseMusic()
        if (typeof miniDockWindow !== "undefined") miniDockWindow.close()
        if (typeof desktopLyricBarWindow !== "undefined") desktopLyricBarWindow.close()
        if (typeof playlistWindow !== "undefined") playlistWindow.close()
        if (typeof equalizerWindow !== "undefined") equalizerWindow.close()
        Qt.quit()
    }

    onWidthChanged: {
        root.isWindowResizing = true
        windowResizeIdleTimer.restart()
        if (typeof moreMenu !== "undefined" && moreMenu.isOpen) moreMenu.close()
        if (typeof addMenu !== "undefined" && addMenu.opacity > 0.01) addMenu.close()
    }
    onHeightChanged: {
        root.isWindowResizing = true
        windowResizeIdleTimer.restart()
        if (typeof moreMenu !== "undefined" && moreMenu.isOpen) moreMenu.close()
        if (typeof addMenu !== "undefined" && addMenu.opacity > 0.01) addMenu.close()
    }

    Shortcut {
        sequence: "Ctrl+K"
        context: Qt.ApplicationShortcut
        onActivated: root.toggleCommandPalette()
    }

    Shortcut {
        sequence: "Ctrl+Q"
        context: Qt.ApplicationShortcut
        onActivated: root.requestFullQuit()
    }

    Shortcut {
        sequence: "F11"
        context: Qt.ApplicationShortcut
        onActivated: root.toggleCinemaMode()
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: commandPalette.isOpen || root.isEqSheetOpen || root.isPlaylistDrawerOpen || root.isSongInfoSheetOpen
                 || root.isLyricsStageActive || root.isGalleryStageActive || root.isGalaxyStageActive || root.isCinemaModeActive
                 || lyricShareModal.isOpen || quickTourOverlay.isOpen
                 || (typeof themePopover !== "undefined" && themePopover.isOpen)
                 || (typeof moreMenu !== "undefined" && moreMenu.isOpen)
                 || (typeof addMenu !== "undefined" && addMenu.opacity > 0.01)
        onActivated: {
            if (quickTourOverlay.isOpen) quickTourOverlay.close()
            else if (lyricShareModal.isOpen) lyricShareModal.close()
            else if (commandPalette.isOpen) commandPalette.close()
            else if (typeof themePopover !== "undefined" && themePopover.isOpen) themePopover.close()
            else if (typeof moreMenu !== "undefined" && moreMenu.isOpen) moreMenu.close()
            else if (typeof addMenu !== "undefined" && addMenu.opacity > 0.01) addMenu.close()
            else if (root.isCinemaModeActive) root.toggleCinemaMode()
            else if (root.isSongInfoSheetOpen) root.isSongInfoSheetOpen = false
            else if (root.isEqSheetOpen) root.isEqSheetOpen = false
            else if (root.isPlaylistDrawerOpen) root.isPlaylistDrawerOpen = false
            else if (root.isLyricsStageActive) root.isLyricsStageActive = false
            else if (root.isGalleryStageActive) root.isGalleryStageActive = false
            else if (root.isGalaxyStageActive) root.isGalaxyStageActive = false
        }
    }

    MusicLoader { id: musicLoader }
    readonly property alias appMusicLoader: musicLoader

    // Single-Window Method A Workspace State (Drawer & Frosted Modal Sheets)
    property bool isPlaylistDrawerOpen: false
    property bool isResizingDrawer: false
    property real liveDrawerWidth: musicLoader ? musicLoader.playlistDrawerWidth : 400
    property bool isEqSheetOpen: false
    property bool isSongInfoSheetOpen: false
    property int artBackdropMode: 1 // 1: Optical Bokeh Cover, 2: Fluted Glass, 3: Silk Aurora, 0: Studio Mesh Only
    property bool artWashEnabled: true
    onArtBackdropModeChanged: artWashEnabled = (artBackdropMode > 0)
    readonly property bool hasBlockingModalOpen: quickTourOverlay.isOpen || lyricShareModal.isOpen || commandPalette.isOpen
    readonly property bool hasAnySheetOpen: isEqSheetOpen || isPlaylistDrawerOpen || isSongInfoSheetOpen || hasBlockingModalOpen || isCinemaModeActive

    readonly property color albumColor: (musicLoader && musicLoader.albumDominantColor && musicLoader.albumDominantColor.valid)
                                        ? musicLoader.albumDominantColor
                                        : "#38bdf8"
    readonly property color albumSecondaryColor: (musicLoader && musicLoader.albumSecondaryColor && musicLoader.albumSecondaryColor.valid)
                                        ? musicLoader.albumSecondaryColor
                                        : "#818cf8"
    readonly property color albumHighlightColor: (musicLoader && musicLoader.albumHighlightColor && musicLoader.albumHighlightColor.valid)
                                        ? musicLoader.albumHighlightColor
                                        : "#bae6fd"

    // Luxury Cockpit & Visual Skin Studio Themes (Dark + Braun Daylight + Cyber Neon OLED)
    readonly property var themes: [
        {
            name: "Obsidian Cyan",
            sub: "Porsche / MBUX Cockpit",
            isLight: false,
            bgTop: "#0b121e",
            bgMid: "#121b2b",
            bgBottom: "#070b12",
            cardBg: "#45161f30",
            cardBorder: "#25344d",
            accent: "#38bdf8",
            accentSecondary: "#60a5fa",
            ambientGlow: "#0284c7",
            textPrimary: "#ffffff",
            textSecondary: "#94a3b8"
        },
        {
            name: "Vintage Amber",
            sub: "McIntosh Hi-Fi / Vacuum Tube",
            isLight: false,
            bgTop: "#1c140c",
            bgMid: "#261a0f",
            bgBottom: "#120c07",
            cardBg: "#45241b14",
            cardBorder: "#453424",
            accent: "#f59e0b",
            accentSecondary: "#fbbf24",
            ambientGlow: "#d97706",
            textPrimary: "#fffbeb",
            textSecondary: "#a8a29e"
        },
        {
            name: "Sport Carbon",
            sub: "AMG / Audi RS Red",
            isLight: false,
            bgTop: "#1c0d11",
            bgMid: "#261217",
            bgBottom: "#12080a",
            cardBg: "#45241618",
            cardBorder: "#4a262a",
            accent: "#ef4444",
            accentSecondary: "#f87171",
            ambientGlow: "#dc2626",
            textPrimary: "#ffffff",
            textSecondary: "#a1a1aa"
        },
        {
            name: "Auto Dynamic",
            sub: "Adaptive Album Palette",
            isLight: false,
            bgTop: Qt.darker(root.albumColor, 4.8),
            bgMid: Qt.darker(root.albumColor, 3.6),
            bgBottom: Qt.darker(root.albumColor, 6.2),
            cardBg: Qt.rgba(root.albumColor.r * 0.40, root.albumColor.g * 0.40, root.albumColor.b * 0.40, 0.75),
            cardBorder: Qt.rgba(root.albumColor.r, root.albumColor.g, root.albumColor.b, 0.42),
            accent: String(root.albumColor),
            accentSecondary: String(root.albumSecondaryColor),
            ambientGlow: String(root.albumHighlightColor),
            textPrimary: "#ffffff",
            textSecondary: Qt.rgba(1, 1, 1, 0.85)
        },
        {
            name: "Braun Daylight",
            sub: "Dieter Rams Warm Studio",
            isLight: true,
            bgTop: "#F5F3ED",
            bgMid: "#EAE6DD",
            bgBottom: "#DFDAD0",
            cardBg: "#DCEEEAE2",
            cardBorder: "#2C0F172A",
            accent: "#EA580C",
            accentSecondary: "#0284C7",
            ambientGlow: "#FB923C",
            textPrimary: "#0F172A",
            textSecondary: "#475569"
        },
        {
            name: "Cyber Neon OLED",
            sub: "Pitch-Black Synthwave",
            isLight: false,
            bgTop: "#04030A",
            bgMid: "#090618",
            bgBottom: "#020106",
            cardBg: "#780B071C",
            cardBorder: "#48E879F9",
            accent: "#E879F9",
            accentSecondary: "#22D3EE",
            ambientGlow: "#C026D3",
            textPrimary: "#ffffff",
            textSecondary: "#C4B5FD"
        }
    ]

    readonly property var currentTheme: themes[musicLoader ? Math.min(Math.max(0, musicLoader.themeIndex), themes.length - 1) : 0]
    readonly property color themeAccent: currentTheme ? currentTheme.accent : "#38bdf8"
    readonly property bool isLightTheme: Boolean(currentTheme && currentTheme.isLight)
    readonly property real themeAccentLuma: 0.299 * themeAccent.r + 0.587 * themeAccent.g + 0.114 * themeAccent.b
    readonly property color accentReadable: (!isLightTheme && themeAccentLuma < 0.36) ? Qt.lighter(themeAccent, 1.42) : themeAccent
    readonly property color accentOnText: (themeAccentLuma > 0.54) ? "#060911" : "#FFFFFF"

    property real vinylRotation: 0
    property bool isDraggingVinyl: false
    property bool isDraggingProgress: false
    property bool isDraggingTonearm: false
    property bool isManualCueUp: false
    property bool isForceParked: false
    property real cuePreviewProgress: 0.0
    property bool isLyricsStageActive: false
    property bool isLyricsFullWindow: true
    property bool isGalleryStageActive: false
    property bool isGalaxyStageActive: false
    property int initialGalaxyLayoutMode: 0
    onIsLyricsStageActiveChanged: if (isLyricsStageActive) { isGalleryStageActive = false; isGalaxyStageActive = false }
    onIsGalleryStageActiveChanged: if (isGalleryStageActive) { isLyricsStageActive = false; isGalaxyStageActive = false }
    onIsGalaxyStageActiveChanged: if (isGalaxyStageActive) { isLyricsStageActive = false; isGalleryStageActive = false }
    property bool isCinemaModeActive: false
    property string heroMode: "vinyl" // "vinyl" | "cassette" | "cover"
    property bool cassetteOpenReelMode: false
    readonly property var loaderRef: musicLoader
    property bool _islandArmed: false
    property int lastDarkThemeIndex: 0
    onCurrentThemeChanged: {
        var idx = musicLoader ? musicLoader.themeIndex : -1
        if (idx >= 0 && idx < themes.length && !themes[idx].isLight)
            lastDarkThemeIndex = idx
    }
    function toggleDayNightTheme() {
        if (!musicLoader) return
        var idx = musicLoader.themeIndex
        var lightIdx = 4
        if (idx >= 0 && idx < themes.length && themes[idx].isLight) {
            var targetDark = (lastDarkThemeIndex >= 0 && lastDarkThemeIndex < themes.length && !themes[lastDarkThemeIndex].isLight) ? lastDarkThemeIndex : 0
            musicLoader.setThemeIndex(targetDark)
        } else {
            if (idx >= 0 && idx < themes.length)
                lastDarkThemeIndex = idx
            musicLoader.setThemeIndex(lightIdx)
        }
    }
    onHeroModeChanged: {
        if (_islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
            var modeLabel = (heroMode === "cassette")
                ? (root.cassetteOpenReelMode ? "10.5\" OPEN-REEL STUDIO" : "CASSETTE C-90 DECK")
                : (heroMode === "cover" ? "3D VINYL SLEEVE" : "TURNTABLE PLINTH")
            dynamicIslandToast.showIsland("STAGE", modeLabel, currentTheme.accent)
        }
    }

    function selectDeckMode(mode) {
        root.isLyricsStageActive = false
        root.isGalleryStageActive = false
        root.isGalaxyStageActive = false
        var wasCassette = (root.heroMode === "cassette")
        if (mode === "open_reel") {
            root.cassetteOpenReelMode = true
            root.heroMode = "cassette"
            if (wasCassette && root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
                dynamicIslandToast.showIsland("STAGE", "10.5\" OPEN-REEL STUDIO", currentTheme.accent)
            }
        } else if (mode === "cassette") {
            root.cassetteOpenReelMode = false
            root.heroMode = "cassette"
            if (wasCassette && root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
                dynamicIslandToast.showIsland("STAGE", "CASSETTE C-90 DECK", currentTheme.accent)
            }
        } else if (mode === "cover" || mode === "vinyl") {
            root.heroMode = mode
        }
    }

    function cycleHeroStage() {
        if (root.heroMode === "vinyl") {
            selectDeckMode("cassette")
        } else if (root.heroMode === "cassette" && !root.cassetteOpenReelMode) {
            selectDeckMode("open_reel")
        } else if (root.heroMode === "cassette") {
            selectDeckMode("cover")
        } else {
            selectDeckMode("vinyl")
        }
    }

    function selectCinemaArtMode(modeIdx) {
        if (typeof cinemaStageOverlay !== "undefined") {
            cinemaStageOverlay.cinemaArtMode = modeIdx
        }
        if (!root.isCinemaModeActive) {
            toggleCinemaMode()
        }
    }
    property bool hudExpanded: false
    property alias isTurntableCockpitMode: root.hudExpanded
    readonly property bool isCompactLayout: width <= 620 || height <= 340
    property real lastTimerTime: 0
    property real armElevation: (musicLoader && musicLoader.playing) ? 0.0 : 1.0
    property real armElevLinear: (musicLoader && musicLoader.playing) ? 0.0 : 1.0
    property bool armElevMovingDown: false
    property real smoothArmProgress: 0.0
    property real armParkBlend: 1.0
    property real armParkLinear: 1.0
    property real hoverSettleSec: 0.0
    property real songReCueSec: 0.0
    property real shaderTime: 0.0
    property real smoothBassEnergy: 0.0
    property bool preScratchMuted: false
    property bool wasPlayingBeforeScratch: false
    property bool preCueMuted: false
    property bool wasPlayingBeforeCue: false
    property real scratchAnchorPosition: 0
    property real scratchTargetPosition: 0
    readonly property real secondsPerRevolution: 12.0 // 12s/rev -> 30 deg/s elegant platter rotation
    readonly property real msPerRevolution: secondsPerRevolution * 1000.0

    function smootherstep01(t) {
        var c = Math.max(0.0, Math.min(1.0, t))
        return c * c * c * (c * (c * 6.0 - 15.0) + 10.0)
    }

    function dropOilCurve(lin) {
        var c = Math.max(0.0, Math.min(1.0, lin))
        return Math.pow(c, 1.95)
    }

    function liftCamCurve(lin) {
        var c = Math.max(0.0, Math.min(1.0, lin))
        return 1.0 - Math.pow(1.0 - c, 2.2)
    }

    function stepElevLinear(targetLin, durationSec, dt) {
        var wantDown = (targetLin < 0.5)
        if (wantDown !== root.armElevMovingDown) {
            var curZ = Math.max(0.0, Math.min(1.0, root.armElevation))
            if (wantDown) {
                root.armElevLinear = Math.pow(curZ, 1.0 / 1.95)
            } else {
                root.armElevLinear = 1.0 - Math.pow(Math.max(0.0, 1.0 - curZ), 1.0 / 2.2)
            }
            root.armElevMovingDown = wantDown
        }
        root.armElevLinear = root.moveLinearToward(root.armElevLinear, targetLin, dt / Math.max(0.05, durationSec))
    }

    function moveLinearToward(cur, target, step) {
        if (Math.abs(target - cur) <= step) return target
        return cur + (target > cur ? step : -step)
    }

    function syncVinylToPosition(posMs) {
        var angle = ((posMs / msPerRevolution) * 360.0) % 360.0
        if (angle < 0) angle += 360.0
        root.vinylRotation = angle
    }

    // Reversible Asymmetric Silicone-Damped Cueing & Auto-Return Tonearm Kinematics
    readonly property bool isDeckEngaged: musicLoader ? musicLoader.deckActive : false
    readonly property bool isArmParked: !root.isDraggingTonearm && !root.isManualCueUp &&
                                        (!root.isDeckEngaged && (!musicLoader || musicLoader.position <= 250 || root.isForceParked))
    readonly property real targetArmElevation: (root.isDeckEngaged && !root.isDraggingTonearm && !root.isManualCueUp) ? 0.0 : 1.0
    readonly property real targetArmParkBlend: root.isArmParked ? 1.0 : 0.0

    onArmElevationChanged: {
        if (musicLoader && musicLoader.dspEngine) {
            musicLoader.dspEngine.needleElevationZ = armElevation
        }
    }

    function snapVisualKinematics() {
        var active = (root.isDeckEngaged && !root.isDraggingTonearm && !root.isManualCueUp)
        root.armElevMovingDown = active
        root.armElevLinear = active ? 0.0 : 1.0
        root.armElevation = root.armElevLinear
        var dur = (musicLoader && musicLoader.duration > 0) ? musicLoader.duration : 1
        var p = musicLoader ? Math.max(0.0, Math.min(1.0, musicLoader.precisePositionMs / dur)) : 0.0
        root.smoothArmProgress = root.isDraggingTonearm ? root.cuePreviewProgress : p
        root.armParkLinear = root.isArmParked ? 1.0 : 0.0
        root.armParkBlend = root.armParkLinear
        root.hoverSettleSec = 0.0
        root.songReCueSec = 0.0
    }

    Component.onCompleted: {
        root.settledSceneWidth = sceneRoot.width
        root.settledSceneHeight = sceneRoot.height
        if (musicLoader) {
            musicLoader.needleSyncMode = !(typeof isDiagnosticRun !== "undefined" && isDiagnosticRun)
        }
        snapVisualKinematics()
        if (musicLoader && musicLoader.dspEngine) {
            musicLoader.dspEngine.needleElevationZ = root.armElevation
        }
    }

    // Vsync-Locked Frame Engine (Sequential 2-Stage Viscous Silicone Oil Dashpot + Quintic S-Arm Sweep)
    FrameAnimation {
        id: cockpitFrameAnim
        readonly property bool windowVisibleActive: root.visible && (root.visibility !== Window.Minimized)
        running: (musicLoader && musicLoader.waitingForNeedle) || (windowVisibleActive && (
            root.isDeckEngaged ||
            (musicLoader && musicLoader.dspEngine && Math.abs(musicLoader.dspEngine.currentRpm) > 0.05) ||
            Math.abs(root.armElevLinear - root.targetArmElevation) > 0.001 ||
            Math.abs(root.armParkLinear - root.targetArmParkBlend) > 0.001 ||
            Math.abs(root.armElevation - root.targetArmElevation) > 0.002 ||
            Math.abs(root.armParkBlend - root.targetArmParkBlend) > 0.002 ||
            root.hoverSettleSec > 0.001 ||
            root.songReCueSec > 0.001 ||
            root.isDraggingTonearm
        ))
        onTriggered: {
            var dt = Math.min(0.05, Math.max(0.001, frameTime))
            if (!root.isWindowResizing && root.active && (!root.hasAnySheetOpen || root.isCinemaModeActive)) {
                root.shaderTime += dt
                var rawBass = (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.bassEnergy : 0.0
                root.smoothBassEnergy += (rawBass - root.smoothBassEnergy) * Math.min(1.0, dt * 3.0)
            }

            if (!root.isDraggingVinyl && !root.isDraggingProgress) {
                var speedRatio = (musicLoader && musicLoader.dspEngine)
                    ? musicLoader.dspEngine.motorSpeedRatio
                    : (root.isDeckEngaged ? 1.0 : 0.0)
                if (Math.abs(speedRatio) > 0.0005) {
                    var rate = (musicLoader && musicLoader.playbackRate > 0.05) ? musicLoader.playbackRate : 1.0
                    var rpmFactor = (musicLoader && musicLoader.dspEngine) ? (musicLoader.dspEngine.nominalRpm / 33.3333) : 1.0
                    var degPerSec = (360.0 / root.secondsPerRevolution) * speedRatio * rate * rpmFactor
                    var newRot = (root.vinylRotation + degPerSec * dt) % 360.0
                    if (newRot < 0) newRot += 360.0
                    root.vinylRotation = newRot
                }
            }

            if (root.songReCueSec > 0.0) {
                root.songReCueSec = Math.max(0.0, root.songReCueSec - dt)
            }

            // Smooth track progress first so re-cue aligns to outer lead-in groove cleanly
            var dur = (musicLoader && musicLoader.duration > 0) ? musicLoader.duration : 1
            var targetP = root.isDraggingTonearm
                ? root.cuePreviewProgress
                : (musicLoader ? Math.max(0.0, Math.min(1.0, musicLoader.precisePositionMs / dur)) : 0.0)
            var progDiff = targetP - root.smoothArmProgress
            if (root.isDraggingTonearm || Math.abs(progDiff) > 0.0002) {
                var trackFollowRate = root.isDraggingTonearm ? 24.0 : (root.songReCueSec > 0.0 ? 11.0 : 8.5)
                root.smoothArmProgress += progDiff * Math.min(1.0, dt * trackFollowRate)
            } else {
                root.smoothArmProgress = targetP
            }

            var goalElev = root.targetArmElevation
            var goalPark = root.targetArmParkBlend

            if (root.isDraggingTonearm) {
                root.hoverSettleSec = 0.0
                root.songReCueSec = 0.0
                root.stepElevLinear(1.0, 0.14, dt)
                root.armParkLinear = root.moveLinearToward(root.armParkLinear, 0.0, dt / 0.22)
            } else if (root.songReCueSec > 0.0) {
                root.stepElevLinear(1.0, 0.20, dt)
                root.armParkLinear = root.moveLinearToward(root.armParkLinear, goalPark, dt / 0.48)
                // Hold hovering until arm cleared vinyl AND reached new track lead-in radius
                if (root.songReCueSec <= 0.001 && (root.armElevation < 0.85 || Math.abs(root.smoothArmProgress - targetP) > 0.03)) {
                    root.songReCueSec = 0.04
                }
            } else if (goalPark > 0.5) {
                // Turning OFF / Parking: lift needle straight up cleanly BEFORE sweeping back to cradle
                root.hoverSettleSec = 0.0
                root.stepElevLinear(1.0, 0.24, dt)
                if (root.armElevation >= 0.88) {
                    root.armParkLinear = root.moveLinearToward(root.armParkLinear, 1.0, dt / 0.52)
                }
            } else {
                // Turning ON / Engaging Vinyl: sweep in while raised -> brief optical hover -> silicone oil drop
                if (root.armParkLinear > 0.005) {
                    var wasSwing = root.armParkLinear > 0.01
                    root.stepElevLinear(1.0, 0.22, dt)
                    root.armParkLinear = root.moveLinearToward(root.armParkLinear, 0.0, dt / 0.50)
                    if (wasSwing && root.armParkLinear <= 0.005) {
                        root.hoverSettleSec = 0.07
                    }
                } else if (root.hoverSettleSec > 0.0) {
                    root.hoverSettleSec = Math.max(0.0, root.hoverSettleSec - dt)
                    root.stepElevLinear(1.0, 0.22, dt)
                } else {
                    var elevSec = (goalElev < 0.5) ? 0.46 : 0.24
                    root.stepElevLinear(goalElev, elevSec, dt)
                }
            }

            root.armElevation = root.armElevMovingDown
                ? root.dropOilCurve(root.armElevLinear)
                : root.liftCamCurve(root.armElevLinear)
            root.armParkBlend = root.smootherstep01(root.armParkLinear)

            // Commit real track playback ONLY the instant the diamond stylus physically lands in the vinyl groove!
            if (musicLoader && musicLoader.waitingForNeedle &&
                !root.isDraggingTonearm && !root.isManualCueUp &&
                root.armParkLinear <= 0.005 && root.hoverSettleSec <= 0.001 &&
                root.songReCueSec <= 0.001 && root.armElevation <= 0.06) {
                musicLoader.commitPlaybackFromNeedle()
            }
        }
    }

    Connections {
        target: musicLoader
        property real lastPosition: 0

        function onPlayStateChanged(isPlaying) {
            // Do NOT snap vinylRotation on Pause: platter coasts down naturally from current angle
            if (isPlaying) {
                root.isManualCueUp = false
                root.isForceParked = false
                root.lastTimerTime = Date.now()
            } else {
                root.lastTimerTime = 0
            }
        }

        function onPositionChanged(pos) {
            if (!root.isDraggingVinyl && !root.isDraggingProgress && !root.isDraggingTonearm && musicLoader && musicLoader.playing) {
                var deltaPos = pos - lastPosition
                if (Math.abs(deltaPos) > 600 || deltaPos < -50) {
                    root.syncVinylToPosition(pos)
                }
            }
            lastPosition = pos
        }

        function onCurrentSongChanged() {
            lastPosition = 0
            root.lastTimerTime = 0
            root.isManualCueUp = false
            root.isForceParked = false
            root.isDraggingTonearm = false
            if (musicLoader && musicLoader.isAutoMixing) {
                if (typeof dynamicIslandToast !== "undefined" && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun)) {
                    dynamicIslandToast.showIsland("AUTOMIX", musicLoader.currentTitle + " • " + musicLoader.currentArtist, currentTheme.accent)
                }
                return
            }
            if (root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined" && musicLoader && musicLoader.currentTitle) {
                dynamicIslandToast.showIsland("NOW PLAYING", musicLoader.currentTitle + " — " + musicLoader.currentArtist, currentTheme.accent)
            }
            root._islandArmed = true
            root.vinylRotation = 0
            if (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) {
                root.smoothArmProgress = 0
                root.snapVisualKinematics()
            } else {
                // Organic live track transition: gently lift stylus, glide to new lead-in groove, hover & drop
                root.songReCueSec = 0.24
                root.hoverSettleSec = 0.06
            }
        }

        function onThemeChanged() {
            if (root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
                dynamicIslandToast.showIsland("SKIN", currentTheme.name, currentTheme.accent)
            }
        }
    }

    Connections {
        target: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine : null
        function onCartridgeTypeChanged(ct) {
            if (!root._islandArmed || (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) || typeof dynamicIslandToast === "undefined") {
                return
            }
            if (ct === 0) {
                dynamicIslandToast.showIsland("STYLUS · AUTO", "Đổi màu theo bài hát · Bit-Exact Direct", root.albumColor)
            } else if (ct === 1) {
                dynamicIslandToast.showIsland("STYLUS · WARM", "2M Red · Vocal ấm & Bass mộc (+3.6dB)", "#F87171")
            } else if (ct === 2) {
                dynamicIslandToast.showIsland("STYLUS · WIDE 3D", "MC Shibata · Mở rộng Stereo 3D + Treble sáng", "#FBBF24")
            } else {
                dynamicIslandToast.showIsland("STYLUS · CLUB DJ", "Concorde · Sub-Bass +5dB & Đèn rọi rãnh", "#38BDF8")
            }
        }
    }

    Connections {
        target: musicLoader ? musicLoader : null
        function onSoundLabModeChanged() {
            if (!root._islandArmed || (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) || typeof dynamicIslandToast === "undefined" || !musicLoader) {
                return
            }
            var lm = musicLoader.soundLabMode
            if (lm === 0) dynamicIslandToast.showIsland("SOUND LAB · GỐC", "Tốc độ 1.00x · Bit-Exact Direct", root.themeAccent)
            else if (lm === 1) dynamicIslandToast.showIsland("SLOWED + REVERB", "Tốc độ 0.84x · Trầm mượt & Vang sâu 56%", "#818CF8")
            else if (lm === 2) dynamicIslandToast.showIsland("NIGHTCORE · SPED UP", "Tốc độ 1.20x · Năng lượng cao & Treble sáng", "#F472B6")
            else if (lm === 3) dynamicIslandToast.showIsland("LO-FI STUDY RADIO", "Radio cổ ấm · Băng từ Type I + Hạt đĩa & Mưa", "#F59E0B")
            else dynamicIslandToast.showIsland("CAR SUB-CABIN", "Sub-Bass +4.8 dB @ 58 Hz · Đầu kim Club", "#38BDF8")
        }
        function onChorusJumped(posMs) {
            root.syncVinylToPosition(posMs)
            if (root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
                dynamicIslandToast.showIsland("SMART SONG MAP", "Nhảy tới Điệp khúc (" + root.formatTime(posMs) + ")", "#FBBF24")
            }
        }
        function onHotCueTriggered(slot, posMs, wasSet) {
            root.syncVinylToPosition(posMs)
            if (root._islandArmed && (typeof isDiagnosticRun === "undefined" || !isDiagnosticRun) && typeof dynamicIslandToast !== "undefined") {
                var cueColors = ["#38BDF8", "#F43F5E", "#A855F7", "#22C55E"]
                var msg = wasSet ? ("Đã ghim Cue " + (slot + 1) + " tại " + root.formatTime(posMs))
                                 : ("Nhảy tới Hot Cue " + (slot + 1) + " (" + root.formatTime(posMs) + ")")
                dynamicIslandToast.showIsland("HOT CUE " + (slot + 1), msg, cueColors[slot] || root.themeAccent)
            }
        }
        function onUserNoticeRequested(badge, message, accentHex) {
            if ((typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) || typeof dynamicIslandToast === "undefined") {
                return
            }
            dynamicIslandToast.showIsland(badge, message, (accentHex && accentHex.length > 0) ? accentHex : root.themeAccent)
        }
    }

    function formatTime(ms) {
        var totalSeconds = Math.max(0, Math.floor(ms / 1000))
        var minutes = Math.floor(totalSeconds / 60)
        var seconds = totalSeconds % 60
        return minutes + ":" + (seconds < 10 ? "0" : "") + seconds
    }

    function captureToImage(filePath) {
        if (typeof desktopLyricBarWindow !== "undefined" && desktopLyricBarWindow.visible) {
            desktopLyricBarWindow.contentItem.grabToImage(function(result) {
                result.saveToFile(filePath)
                console.log("QML_DESKTOP_LYRICS_CAPTURE_SAVED: " + filePath)
                Qt.quit()
            })
        } else if (typeof miniDockWindow !== "undefined" && miniDockWindow.visible) {
            miniDockWindow.contentItem.grabToImage(function(result) {
                result.saveToFile(filePath)
                console.log("QML_DOCK_CAPTURE_SAVED: " + filePath)
                Qt.quit()
            })
        } else if (typeof playlistPopoutWindow !== "undefined" && playlistPopoutWindow.visible) {
            playlistPopoutWindow.contentItem.grabToImage(function(result) {
                result.saveToFile(filePath)
                console.log("QML_PLAYLIST_CAPTURE_SAVED: " + filePath)
                Qt.quit()
            })
        } else if (typeof eqPopoutWindow !== "undefined" && eqPopoutWindow.visible) {
            eqPopoutWindow.contentItem.grabToImage(function(result) {
                result.saveToFile(filePath)
                console.log("QML_EQ_CAPTURE_SAVED: " + filePath)
                Qt.quit()
            })
        } else {
            sceneRoot.grabToImage(function(result) {
                result.saveToFile(filePath)
                console.log("QML_CAPTURE_SAVED: " + filePath)
                Qt.quit()
            })
        }
    }

    function toggleCommandPalette() {
        if (typeof commandPalette !== "undefined") {
            commandPalette.toggle()
            if (!commandPalette.isOpen && typeof keyboardHandler !== "undefined") {
                keyboardHandler.forceActiveFocus()
            }
        }
    }

    function openMiniDock() {
        if (typeof commandPalette !== "undefined" && commandPalette.isOpen) commandPalette.close()
        if (typeof playlistWindow !== "undefined" && playlistWindow.visible) playlistWindow.close()
        if (typeof equalizerWindow !== "undefined" && equalizerWindow.visible) equalizerWindow.close()
        if (typeof miniDockWindow !== "undefined") {
            miniDockWindow.visible = true
            miniDockWindow.requestActivate()
        }
        if (typeof trayController !== "undefined" && trayController) {
            trayController.miniDockVisible = true
        }
        root.hide()
    }

    function restoreMainWindow() {
        if (typeof miniDockWindow !== "undefined") {
            miniDockWindow.visible = false
        }
        if (typeof trayController !== "undefined" && trayController) {
            trayController.miniDockVisible = false
        }
        root.show()
        root.raise()
        root.requestActivate()
        if (typeof keyboardHandler !== "undefined") keyboardHandler.forceActiveFocus()
    }

    function toggleMiniDock() {
        if (typeof miniDockWindow !== "undefined" && miniDockWindow.visible) {
            restoreMainWindow()
        } else {
            openMiniDock()
        }
    }

    function toggleDesktopLyrics() {
        if (typeof desktopLyricBarWindow !== "undefined") {
            desktopLyricBarWindow.visible = !desktopLyricBarWindow.visible
            if (typeof trayController !== "undefined" && trayController) {
                trayController.setDesktopLyricsVisible(desktopLyricBarWindow.visible)
            }
        }
    }

    function applyDesktopLyricsTest() {
        if (typeof desktopLyricBarWindow !== "undefined") {
            desktopLyricBarWindow.visible = true
            desktopLyricBarWindow.requestActivate()
        }
        if (typeof trayController !== "undefined" && trayController) {
            trayController.setDesktopLyricsVisible(true)
        }
    }

    function requestFullQuit() {
        root.forceQuitApp = true
        if (musicLoader) musicLoader.pauseMusic()
        if (typeof miniDockWindow !== "undefined") miniDockWindow.close()
        if (typeof desktopLyricBarWindow !== "undefined") desktopLyricBarWindow.close()
        if (typeof playlistWindow !== "undefined") playlistWindow.close()
        if (typeof equalizerWindow !== "undefined") equalizerWindow.close()
        Qt.quit()
    }

    function applyUltraTestConfig(vibeIdx, openDock, openPalette, plTab, enableAbLoop) {
        if (vibeIdx >= 0 && musicLoader) {
            musicLoader.applyVibeScene(vibeIdx)
            if (vibeIdx === 2) root.isLyricsStageActive = true
        }
        if (enableAbLoop && musicLoader && musicLoader.duration > 5000) {
            var aMs = Math.floor(musicLoader.duration * 0.22)
            var bMs = Math.floor(musicLoader.duration * 0.62)
            musicLoader.setAbLoopPoints(aMs, bMs)
        }
        if (plTab >= 0 && typeof playlistWindow !== "undefined") {
            playlistWindow.activeTab = plTab
            playlistWindow.open()
        }
        if (openPalette) {
            toggleCommandPalette()
        }
        if (openDock) {
            openMiniDock()
        }
    }

    function applyTestConfig(themeIdx, trackIdx, seekVal, lyricsActive) {
        if (themeIdx >= 0) musicLoader.setThemeIndex(themeIdx)
        if (trackIdx >= 0) musicLoader.playAt(trackIdx)
        if (seekVal >= 0) {
            var targetMs = 0
            if (seekVal > 1.0) {
                targetMs = Math.floor(seekVal * 1000)
            } else if (musicLoader.duration > 0) {
                targetMs = Math.floor(seekVal * musicLoader.duration)
            }
            musicLoader.setPosition(targetMs)
            root.syncVinylToPosition(targetMs)
        }
        if (lyricsActive !== undefined && lyricsActive) {
            root.isLyricsStageActive = true
        }
        root.snapVisualKinematics()
    }

    function applyAnalogTestConfig(motorMode, cartridgeType, tubeWarmth, microCamActive) {
        if (musicLoader && musicLoader.dspEngine) {
            if (motorMode >= 0) musicLoader.dspEngine.motorMode = motorMode
            if (cartridgeType >= 0) musicLoader.dspEngine.cartridgeType = cartridgeType
            if (tubeWarmth >= 0) musicLoader.dspEngine.tubeWarmth = (tubeWarmth > 0 ? 0.65 : 0.0)
            if (microCamActive >= 0) musicLoader.dspEngine.stylusCamActive = (microCamActive > 0)
        }
    }

    function applyVisualTestConfig(coverMode, hudOpen, splitLyrics) {
        if (coverMode) root.heroMode = "cover"
        if (hudOpen) root.hudExpanded = true
        if (splitLyrics) {
            root.isLyricsFullWindow = false
            if (musicLoader) musicLoader.setKaraokeModeEnabled(true)
        }
        root.snapVisualKinematics()
    }

    function applyV21CollectorConfig(vinylVar, rpm45, pitchPct, eqBoost) {
        if (vinylVar >= 0) heroDeckStage.vinylVariant = vinylVar
        if (musicLoader && musicLoader.dspEngine) {
            if (rpm45) musicLoader.dspEngine.rpm45Mode = true
            if (eqBoost) {
                musicLoader.dspEngine.setEqBandGain(0, 6)
                musicLoader.dspEngine.setEqBandGain(1, 3)
                musicLoader.dspEngine.setEqBandGain(2, -3)
                musicLoader.dspEngine.setEqBandGain(3, 5)
                musicLoader.dspEngine.setEqBandGain(4, 8)
            }
        }
        if (Math.abs(pitchPct) > 0.01 && musicLoader) {
            musicLoader.setPlaybackRate(1.0 + pitchPct / 100.0)
        }
        root.snapVisualKinematics()
    }

    function applyV22FeatureConfig(showSongInfo, infoTab, vizMode, slipmatIdx, dustCover, plGroupName) {
        if (slipmatIdx >= 0) heroDeckStage.slipmatType = slipmatIdx
        if (dustCover) heroDeckStage.dustCoverClosed = true
        if (vizMode >= 0) embeddedEqPanel.spectrumVizMode = vizMode
        if (plGroupName && plGroupName.length > 0) {
            if (plGroupName === "__MORE_MENU__") {
                moreMenu.open(controlConsolePanel)
            } else if (plGroupName === "__CASSETTE__") {
                root.cassetteOpenReelMode = false
                root.heroMode = "cassette"
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = false
            } else if (plGroupName === "__CASSETTE_TYPE1__") {
                root.cassetteOpenReelMode = false
                root.heroMode = "cassette"
                if (musicLoader && musicLoader.dspEngine) {
                    musicLoader.dspEngine.tapeMode = 1
                    musicLoader.dspEngine.tapeDolbyB = true
                    musicLoader.dspEngine.tapeIpsMode = 0
                    musicLoader.dspEngine.tapeWear = 0.50
                }
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = false
            } else if (plGroupName === "__CASSETTE_METAL__") {
                root.cassetteOpenReelMode = false
                root.heroMode = "cassette"
                if (musicLoader && musicLoader.dspEngine) {
                    musicLoader.dspEngine.tapeMode = 3
                    musicLoader.dspEngine.tapeDolbyB = false
                    musicLoader.dspEngine.tapeIpsMode = 0
                    musicLoader.dspEngine.tapeWear = 0.15
                }
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = false
            } else if (plGroupName === "__OPEN_REEL__") {
                root.cassetteOpenReelMode = true
                root.heroMode = "cassette"
                if (musicLoader && musicLoader.dspEngine) {
                    musicLoader.dspEngine.tapeIpsMode = 2
                }
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = false
            } else if (plGroupName === "__OPEN_REEL_VU__") {
                root.cassetteOpenReelMode = true
                root.heroMode = "cassette"
                if (musicLoader && musicLoader.dspEngine) {
                    musicLoader.dspEngine.tapeMode = 2
                    musicLoader.dspEngine.tapeDolbyB = true
                    musicLoader.dspEngine.tapeIpsMode = 2
                    musicLoader.dspEngine.tapeWear = 0.50
                }
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = false
            } else if (plGroupName === "__GALAXY_MOOD__" || plGroupName === "__GALAXY_WHEEL__") {
                var targetMode = (plGroupName === "__GALAXY_WHEEL__") ? 1 : 0
                root.initialGalaxyLayoutMode = targetMode
                root.isLyricsStageActive = false
                root.isGalleryStageActive = false
                root.isGalaxyStageActive = true
                if (galaxyStageLoader.item) {
                    galaxyStageLoader.item.layoutMode = targetMode
                }
            } else if (plGroupName === "__EQ_SCOPE__") {
                embeddedEqPanel.currentTab = 4
                root.isEqSheetOpen = true
            } else if (plGroupName === "__CINEMA_HALO__") {
                cinemaStageOverlay.cinemaArtMode = 0
            } else if (plGroupName === "__CINEMA_CRT__") {
                cinemaStageOverlay.cinemaArtMode = 1
            } else if (plGroupName === "__CINEMA_EDITORIAL__") {
                cinemaStageOverlay.cinemaArtMode = 2
            } else if (plGroupName === "__CINEMA_SILK__") {
                cinemaStageOverlay.cinemaArtMode = 3
            } else if (plGroupName === "__CINEMA_FERRO__") {
                cinemaStageOverlay.cinemaArtMode = 4
            } else if (plGroupName === "__COVER_BACK__") {
                root.heroMode = "cover"
                heroDeckStage.coverFlipped = true
            } else if (plGroupName === "__COVER_FLOW__") {
                root.isLyricsStageActive = false
                root.isGalaxyStageActive = false
                root.isGalleryStageActive = true
                coverGalleryStage.coverFlowMode = true
            } else if (plGroupName === "__SONG_MAP_CUES__") {
                if (musicLoader) {
                    musicLoader.setPosition(38000)
                    musicLoader.triggerHotCue(0)
                    musicLoader.setPosition(92000)
                    musicLoader.triggerHotCue(1)
                    musicLoader.jumpToChorus()
                }
                controlConsolePanel.soundLabOpen = true
            } else if (plGroupName === "__SOUND_LAB_LOFI__") {
                if (musicLoader) {
                    musicLoader.applySoundLabPreset(3)
                }
                controlConsolePanel.soundLabOpen = true
            } else if (plGroupName === "__ISLAND__") {
                if (typeof dynamicIslandToast !== "undefined" && musicLoader) {
                    dynamicIslandToast.showIsland("NOW PLAYING", musicLoader.currentTitle + " — " + musicLoader.currentArtist, currentTheme.accent)
                }
            } else if (plGroupName.indexOf("__SCROLL_") === 0) {
                var scrollPx = parseInt(plGroupName.replace("__SCROLL_", "").replace("__", ""))
                if (!isNaN(scrollPx)) {
                    embeddedPlaylistPanel.refreshSmartViews()
                    Qt.callLater(function() {
                        embeddedPlaylistPanel.scrollActiveViewTo(scrollPx)
                    })
                }
            } else {
                embeddedPlaylistPanel.expandedGroupName = plGroupName
            }
        }
        if (showSongInfo) {
            songInfoDialog.currentTab = (infoTab >= 0) ? infoTab : 0
            songInfoDialog.open()
        }
        root.snapVisualKinematics()
    }

    function applyPauseTestState() {
        if (musicLoader) musicLoader.pauseMusic()
        root.snapVisualKinematics()
    }

    function applyHarmonicFlowTest() {
        if (musicLoader) musicLoader.sortPlaylistHarmonically(true)
        if (typeof playlistWindow !== "undefined") playlistWindow.refreshSmartViews()
    }

    function triggerKaraokeSing() {
        if (!musicLoader) return
        musicLoader.toggleKaraokeSingMode()
        if (musicLoader.karaokeSingActive) {
            root.isGalleryStageActive = false
            root.isGalaxyStageActive = false
            root.isLyricsStageActive = true
        }
    }

    function toggleCinemaMode() {
        root.isCinemaModeActive = !root.isCinemaModeActive
        if (typeof isDiagnosticRun !== "undefined" && isDiagnosticRun) return
        if (root.isCinemaModeActive) {
            if (root.visibility !== Window.FullScreen) root.showFullScreen()
        } else {
            if (root.visibility === Window.FullScreen) root.showNormal()
        }
    }

    function openLyricPosterModal(q1, q2) {
        if (typeof lyricShareModal !== "undefined") {
            lyricShareModal.openWithQuote(q1, q2)
        }
    }

    function openQuickTour() {
        if (typeof quickTourOverlay !== "undefined") {
            quickTourOverlay.open()
        }
    }

    function applyGalleryTest() {
        root.isLyricsStageActive = false
        root.isGalaxyStageActive = false
        root.isGalleryStageActive = true
    }

    function applyMoodRainTest() {
        if (musicLoader) {
            musicLoader.applyVibeScene(0)
            musicLoader.stopPomodoro()
            musicLoader.toggleKaraokeSingMode()
        }
        root.hudExpanded = false
    }

    function applyCinemaTest() {
        root.isGalleryStageActive = false
        root.isLyricsStageActive = false
        root.isCinemaModeActive = true
        if (typeof cinemaStageOverlay !== "undefined") cinemaStageOverlay.wakeControls()
    }

    function applyPosterTest() {
        openLyricPosterModal("", "")
    }

    function applyQuickTourTest() {
        openQuickTour()
    }

    function openEqualizerTab(tabIndex) {
        equalizerWindow.currentTab = tabIndex
        if (tabIndex === 0 && musicLoader && musicLoader.dspEngine) {
            equalizerWindow.applyPreset(1) // Showcase active Bass Boost curve on Tab 0
        }
        equalizerWindow.open()
    }

    function runDspDiagnostics() {
        var engOk = musicLoader ? musicLoader.runEngineDiagnostics() : false
        if (musicLoader && musicLoader.dspEngine) {
            return musicLoader.dspEngine.runDspDiagnostics() && engOk
        }
        return false
    }

    function runHyperAnalogDiagnostics() {
        var uxOk = (typeof heroDeckStage !== "undefined" && heroDeckStage) ? heroDeckStage.verifyHitboxIsolation() : false
        console.log("TC-UX-01 (Turntable Z-Order & Circular ContainmentMask): " + (uxOk ? "PASS" : "FAIL"))
        var perfOk = (musicLoader && typeof root !== "undefined") ? musicLoader.runWindowResizeBenchmark(root) : false
        var idleOk = (musicLoader && typeof root !== "undefined") ? musicLoader.runIdleAndStageDiagnostics(root) : false
        if (musicLoader && musicLoader.dspEngine) {
            return musicLoader.dspEngine.runHyperAnalogDiagnostics() && uxOk && perfOk && idleOk
        }
        return false
    }

    Item {
        id: sceneRoot
        anchors.fill: parent

        // ================= OMNI-COCKPIT HYPER-AMBIENT BACKGROUND ENGINE =================
        AmbientBackdrop {
            id: omniCockpitBackground
            anchors.fill: parent
            z: 0
            currentTheme: root.currentTheme
            albumColor: root.albumColor
            albumArt: musicLoader ? musicLoader.albumArt : null
            artWashEnabled: root.artWashEnabled
            artBackdropMode: root.artBackdropMode
            shaderTime: root.shaderTime
            bassEnergy: root.smoothBassEnergy
            playing: musicLoader ? musicLoader.playing : false
            isResizing: root.isWindowResizing
        }

        WeatherParticlesOverlay {
            id: weatherParticlesOverlay
            anchors.fill: parent
            z: 2
            rainLevel: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.ambientRainLevel : 0.0
            fireLevel: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.ambientFireplaceLevel : 0.0
            activeAllowed: !root.isCinemaModeActive
        }

        // ================= FLAGSHIP UNIFIED STAGE LAYOUT =================
        ColumnLayout {
            id: flagshipShell
            anchors.fill: parent
            anchors.margins: root.isCompactLayout ? 10 : 18
            spacing: root.isCompactLayout ? 8 : 12
            z: 10
            transformOrigin: Item.Center
            scale: (root.isPlaylistDrawerOpen || root.isEqSheetOpen || root.isSongInfoSheetOpen) ? 0.986 : 1.0
            opacity: (root.isPlaylistDrawerOpen || root.isEqSheetOpen || root.isSongInfoSheetOpen) ? 0.56 : 1.0
            Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 220 } }

            // 1. TOP HEADER BAR (Hidden in Compact <= 620x340 Mode)
            Item {
                id: topHeaderBar
                Layout.fillWidth: true
                Layout.preferredHeight: 46
                visible: !root.isCompactLayout
                readonly property real headerW: root.settledSceneWidth > 0 ? root.settledSceneWidth : root.width

                RowLayout {
                    anchors.fill: parent
                    spacing: topHeaderBar.headerW < 740 ? 4 : (topHeaderBar.headerW < 1120 ? 8 : 12)

                    // Left: Brand Mark & Track Source Status
                    RowLayout {
                        spacing: topHeaderBar.headerW < 740 ? 6 : 10
                        Layout.alignment: Qt.AlignVCenter

                        Rectangle {
                            Layout.preferredWidth: topHeaderBar.headerW < 740 ? 28 : 32
                            Layout.preferredHeight: topHeaderBar.headerW < 740 ? 28 : 32
                            radius: topHeaderBar.headerW < 740 ? 9 : 10
                            color: currentTheme.isLight ? "#140F172A" : "#16FFFFFF"
                            border.color: currentTheme.isLight ? "#280F172A" : "#28FFFFFF"
                            border.width: 1
                            AppIcon {
                                anchors.centerIn: parent
                                name: "vinyl"
                                size: topHeaderBar.headerW < 740 ? 15 : 17
                                color: root.accentReadable
                            }
                        }

                        Column {
                            visible: topHeaderBar.headerW >= 700
                            spacing: 0
                            Text {
                                text: "AURALIS"
                                color: currentTheme.textPrimary
                                font.family: "Segoe UI"
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                font.letterSpacing: 1.8
                            }
                            Text {
                                visible: topHeaderBar.headerW >= 960
                                text: (musicLoader && musicLoader.waitingForNeedle)
                                      ? "CUEING STYLUS"
                                      : ((musicLoader && musicLoader.playing) ? "LIVE PLAYBACK" : "STANDBY DECK")
                                color: (musicLoader && musicLoader.deckActive) ? root.accentReadable : currentTheme.textSecondary
                                font.family: "Cascadia Mono"
                                font.pixelSize: 9
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Center: Hero Mode Segmented Pill (Turntable <-> Cassette <-> Cover <-> Lyrics <-> Gallery)
                    Rectangle {
                        Layout.preferredHeight: 36
                        Layout.preferredWidth: modePillRow.implicitWidth + 8
                        radius: 18
                        color: currentTheme.isLight ? "#DFECE7DC" : "#B40B101D"
                        border.color: currentTheme.isLight ? "#2A0F172A" : "#24FFFFFF"
                        border.width: 1

                        RowLayout {
                            id: modePillRow
                            anchors.centerIn: parent
                            spacing: topHeaderBar.headerW < 740 ? 2 : 3

                            // Turntable Hero Button
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: vBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                readonly property bool sel: root.heroMode === "vinyl" && !root.isLyricsStageActive && !root.isGalleryStageActive && !root.isGalaxyStageActive
                                color: sel ? currentTheme.accent : (vBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: vBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "vinyl"; size: 13
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: topHeaderBar.headerW >= 1140 ? "Turntable" : "Vinyl"
                                        visible: topHeaderBar.headerW >= 900
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: vBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.heroMode = "vinyl"; root.isLyricsStageActive = false; root.isGalleryStageActive = false; root.isGalaxyStageActive = false }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Mâm đĩa than Vinyl (T chuyển chế độ)"
                                }
                            }

                            // Tactile Transparent Cassette Deck Button
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: tapeBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                readonly property bool sel: root.heroMode === "cassette" && !root.isLyricsStageActive && !root.isGalleryStageActive && !root.isGalaxyStageActive
                                color: sel ? currentTheme.accent : (tapeBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: tapeBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "cassette"; size: 13
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: topHeaderBar.headerW >= 1140 ? "Cassette" : "Tape"
                                        visible: topHeaderBar.headerW >= 900
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: tapeBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.heroMode = "cassette"; root.isLyricsStageActive = false; root.isGalleryStageActive = false; root.isGalaxyStageActive = false }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Đầu băng Cassette / Open-Reel (T chuyển chế độ)"
                                }
                            }

                            // Sharp Album Cover Hero Button
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: cBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                readonly property bool sel: root.heroMode === "cover" && !root.isLyricsStageActive && !root.isGalleryStageActive && !root.isGalaxyStageActive
                                color: sel ? currentTheme.accent : (cBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: cBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "cover"; size: 13
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: topHeaderBar.headerW >= 1140 ? "Cover Art" : "Cover"
                                        visible: topHeaderBar.headerW >= 900
                                        color: parent.parent.sel ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: cBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: { root.heroMode = "cover"; root.isLyricsStageActive = false; root.isGalleryStageActive = false; root.isGalaxyStageActive = false }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Bìa đĩa 3D & Đĩa trượt (T chuyển chế độ)"
                                }
                            }

                            // Immersive Lyrics Toggle
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: lBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                color: root.isLyricsStageActive ? currentTheme.accent : (lBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: lBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "lyrics"; size: 13
                                        color: root.isLyricsStageActive ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: "Lyrics"
                                        visible: topHeaderBar.headerW >= 900
                                        color: root.isLyricsStageActive ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: lBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.isGalleryStageActive = false
                                        root.isGalaxyStageActive = false
                                        root.isLyricsStageActive = !root.isLyricsStageActive
                                    }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Màn hình lời bài hát đồng bộ (L)"
                                }
                            }

                            // Cover Art Gallery & Personal Stats Wall
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: gBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                color: root.isGalleryStageActive ? currentTheme.accent : (gBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: gBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "grid"; size: 13
                                        color: root.isGalleryStageActive ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: "Gallery"
                                        visible: topHeaderBar.headerW >= 900
                                        color: root.isGalleryStageActive ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: gBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.isLyricsStageActive = false
                                        root.isGalaxyStageActive = false
                                        root.isGalleryStageActive = !root.isGalleryStageActive
                                    }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Thư viện bìa đĩa & Thống kê nghe (C)"
                                }
                            }

                            // Sonic Galaxy Acoustic Constellation Map
                            Rectangle {
                                Layout.preferredHeight: 28
                                Layout.preferredWidth: xBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : (topHeaderBar.headerW < 1140 ? 10 : 14))
                                radius: 14
                                color: root.isGalaxyStageActive ? currentTheme.accent : (xBtnMa.containsMouse ? (currentTheme.isLight ? "#160F172A" : "#1E293B") : "transparent")
                                RowLayout {
                                    id: xBtnRow; anchors.centerIn: parent; spacing: 4
                                    AppIcon {
                                        name: "galaxy"; size: 13
                                        color: root.isGalaxyStageActive ? root.accentOnText : (currentTheme.isLight ? "#334155" : "#CBD5E1")
                                    }
                                    Text {
                                        text: "Galaxy"
                                        visible: topHeaderBar.headerW >= 980
                                        color: root.isGalaxyStageActive ? root.accentOnText : (currentTheme.isLight ? "#1E293B" : "#CBD5E1")
                                        font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                    }
                                }
                                MouseArea {
                                    id: xBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.isLyricsStageActive = false
                                        root.isGalleryStageActive = false
                                        root.isGalaxyStageActive = !root.isGalaxyStageActive
                                    }
                                    Controls.ToolTip.visible: containsMouse
                                    Controls.ToolTip.delay: 450
                                    Controls.ToolTip.text: "Bản đồ chòm sao âm thanh Sonic Galaxy (X)"
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Right: Compact Theme & Art Backdrop Pop-over + Studio HUD + DSP + Queue + Dock + Cinema + Tour + Search
                    RowLayout {
                        spacing: topHeaderBar.headerW < 740 ? 3 : (topHeaderBar.headerW < 1120 ? 5 : 7)

                        // Compact Theme & Art Backdrop Trigger Pill
                        Rectangle {
                            id: themeMenuBtn
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: themeBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 10 : 14)
                            radius: 11
                            color: themePopover.isOpen
                                   ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.22)
                                   : (themeBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF"))
                            border.color: themePopover.isOpen ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1

                            RowLayout {
                                id: themeBtnRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle {
                                    Layout.preferredWidth: 12
                                    Layout.preferredHeight: 12
                                    radius: 6
                                    color: currentTheme.accent
                                    border.color: currentTheme.isLight ? "#450F172A" : "#80FFFFFF"
                                    border.width: 1.2
                                }
                                Text {
                                    text: "Giao diện"
                                    visible: topHeaderBar.headerW >= 1180
                                    color: themePopover.isOpen ? root.accentReadable : currentTheme.textPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                                Text {
                                    text: "▾"
                                    color: themePopover.isOpen ? root.accentReadable : currentTheme.textSecondary
                                    font.pixelSize: 9
                                }
                            }

                            MouseArea {
                                id: themeBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: themePopover.toggle(themeMenuBtn)
                                Controls.ToolTip.visible: containsMouse && !themePopover.isOpen
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Chủ đề giao diện & Nền nghệ thuật (6 chủ đề + Bokeh/Kính/Lụa)"
                            }
                        }

                        // Quick Day/Night Theme Toggle (Braun Daylight <-> Last Dark Theme, Shift+D)
                        Rectangle {
                            id: dayNightQuickBtn
                            width: 34; height: 34
                            Layout.preferredWidth: 34; Layout.preferredHeight: 34
                            radius: 17
                            color: dayNightMa.containsMouse
                                ? Qt.rgba(root.currentTheme.accent.r, root.currentTheme.accent.g, root.currentTheme.accent.b, 0.22)
                                : (root.currentTheme.isLight ? Qt.rgba(0, 0, 0, 0.06) : Qt.rgba(1, 1, 1, 0.07))
                            border.color: dayNightMa.containsMouse
                                ? root.currentTheme.accent
                                : Qt.rgba(root.currentTheme.accent.r, root.currentTheme.accent.g, root.currentTheme.accent.b, 0.35)
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            AppIcon {
                                anchors.centerIn: parent
                                name: root.currentTheme.isLight ? "moon" : "sun"
                                size: 15
                                color: root.currentTheme.isLight ? root.currentTheme.textPrimary : root.currentTheme.accent
                            }
                            MouseArea {
                                id: dayNightMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleDayNightTheme()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: root.currentTheme.isLight
                                    ? "Chuyển nhanh chế độ Tối (Shift+D)"
                                    : "Chuyển nhanh Braun Daylight (Shift+D)"
                            }
                        }

                        // Progressive Disclosure Studio HUD Pill
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: hudBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : 14)
                            radius: 11
                            color: root.hudExpanded ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.22) : (hudBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF"))
                            border.color: root.hudExpanded ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            RowLayout {
                                id: hudBtnRow; anchors.centerIn: parent; spacing: 5
                                AppIcon { name: "hud"; size: 14; color: root.hudExpanded ? root.accentReadable : currentTheme.textPrimary }
                                Text {
                                    text: "HUD"
                                    visible: topHeaderBar.headerW >= 1120
                                    color: root.hudExpanded ? root.accentReadable : currentTheme.textPrimary
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                }
                            }
                            MouseArea {
                                id: hudBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.hudExpanded = !root.hudExpanded
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Ẩn/hiện thanh thông số phòng thu Studio HUD (H)"
                            }
                        }

                        // DSP / Equalizer Sheet Toggle
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: eqBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : 14)
                            radius: 11
                            color: equalizerWindow.visible ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.22) : (eqBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF"))
                            border.color: equalizerWindow.visible ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            RowLayout {
                                id: eqBtnRow; anchors.centerIn: parent; spacing: 5
                                AppIcon { name: "eq"; size: 14; color: equalizerWindow.visible ? root.accentReadable : currentTheme.textPrimary }
                                Text {
                                    text: "DSP"
                                    visible: topHeaderBar.headerW >= 1120
                                    color: equalizerWindow.visible ? root.accentReadable : currentTheme.textPrimary
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                }
                            }
                            MouseArea {
                                id: eqBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: equalizerWindow.toggle()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Bảng xử lý âm thanh EQ / Spectrum / VU / Scope (E)"
                            }
                        }

                        // Queue / Playlist Drawer Toggle
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: plBtnRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : 14)
                            radius: 11
                            color: playlistWindow.visible ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.22) : (plBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF"))
                            border.color: playlistWindow.visible ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            RowLayout {
                                id: plBtnRow; anchors.centerIn: parent; spacing: 5
                                AppIcon { name: "queue"; size: 14; color: playlistWindow.visible ? root.accentReadable : currentTheme.textPrimary }
                                Text {
                                    text: "Danh sách"
                                    visible: topHeaderBar.headerW >= 1120
                                    color: playlistWindow.visible ? root.accentReadable : currentTheme.textPrimary
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                }
                            }
                            MouseArea {
                                id: plBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: playlistWindow.toggle()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Mở danh sách phát & Thư viện (P)"
                            }
                        }

                        // 1-Click Floating Mini Dock Toggle Pill
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: dockTopRow.implicitWidth + (topHeaderBar.headerW < 740 ? 8 : 14)
                            radius: 11
                            color: dockTopMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF")
                            border.color: dockTopMa.containsMouse ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            RowLayout {
                                id: dockTopRow; anchors.centerIn: parent; spacing: 5
                                AppIcon { name: "popout"; size: 13; color: dockTopMa.containsMouse ? root.accentReadable : currentTheme.textPrimary }
                                Text {
                                    text: "Dock"
                                    visible: topHeaderBar.headerW >= 1180
                                    color: currentTheme.textPrimary
                                    font.family: "Segoe UI"; font.pixelSize: 11; font.bold: true
                                }
                            }
                            MouseArea {
                                id: dockTopMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.openMiniDock()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Thu gọn thành cửa sổ Mini Dock nổi (D)"
                            }
                        }

                        // Cinema Party Fullscreen Stage Trigger (F11)
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: topHeaderBar.headerW < 740 ? 28 : 34
                            radius: 11
                            color: root.isCinemaModeActive
                                   ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.25)
                                   : (cinBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF"))
                            border.color: root.isCinemaModeActive ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            AppIcon { anchors.centerIn: parent; name: "maximize"; size: 14; color: root.isCinemaModeActive ? root.accentReadable : currentTheme.textPrimary }
                            MouseArea {
                                id: cinBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleCinemaMode()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Chế độ toàn màn hình Cinema Party (F11)"
                            }
                        }

                        // Quick 30-Second Onboarding Tour (?)
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: topHeaderBar.headerW < 740 ? 28 : 34
                            radius: 11
                            color: helpBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF")
                            border.color: helpBtnMa.containsMouse ? root.accentReadable : (currentTheme.isLight ? "#280F172A" : "#24FFFFFF")
                            border.width: 1
                            AppIcon { anchors.centerIn: parent; name: "help"; size: 15; color: helpBtnMa.containsMouse ? root.accentReadable : currentTheme.textPrimary }
                            MouseArea {
                                id: helpBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.openQuickTour()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Hướng dẫn nhanh 30 giây (?)"
                            }
                        }

                        // Command Palette Trigger
                        Rectangle {
                            Layout.preferredHeight: 34
                            Layout.preferredWidth: topHeaderBar.headerW < 740 ? 28 : 34
                            radius: 11
                            color: cmdBtnMa.containsMouse ? (currentTheme.isLight ? "#200F172A" : "#24FFFFFF") : (currentTheme.isLight ? "#140F172A" : "#12FFFFFF")
                            border.color: currentTheme.isLight ? "#280F172A" : "#24FFFFFF"
                            border.width: 1
                            AppIcon { anchors.centerIn: parent; name: "search"; size: 15; color: currentTheme.textPrimary }
                            MouseArea {
                                id: cmdBtnMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleCommandPalette()
                                Controls.ToolTip.visible: containsMouse
                                Controls.ToolTip.delay: 450
                                Controls.ToolTip.text: "Tìm kiếm nhanh & Lệnh (Ctrl+K)"
                            }
                        }
                    }
                }
            }

            // 2. MAIN SHOWCASE BODY (Hidden in Compact <= 620x340 Mode)
            Item {
                id: mainStageBody
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.isCompactLayout

                readonly property bool showSplitArtwork: !root.isGalleryStageActive && !root.isGalaxyStageActive && (!root.isLyricsStageActive || (!root.isLyricsFullWindow && root.width > 820))

                // Left / Center Dual Hero Stage
                HeroDeckStage {
                    id: heroDeckStage
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: {
                        if (!mainStageBody.showSplitArtwork) return 0
                        if (root.isLyricsStageActive && !root.isLyricsFullWindow) return Math.round(parent.width * 0.42)
                        var ratio = 0.48 + 0.05 * Math.max(0.0, Math.min(1.0, (root.width - 800) / 240.0))
                        return Math.round(parent.width * ratio)
                    }
                    visible: width > 10 && root.heroMode !== "cassette"
                    opacity: (mainStageBody.showSplitArtwork && root.heroMode !== "cassette") ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    musicLoader: musicLoader
                    currentTheme: root.currentTheme
                    albumColor: root.albumColor
                    heroMode: root.heroMode
                    isCompact: false
                    vinylRotation: root.vinylRotation
                    armElevation: root.armElevation
                    armProgress: root.smoothArmProgress
                    armParkBlend: root.armParkBlend
                    isDraggingVinyl: root.isDraggingVinyl
                    isDraggingTonearm: root.isDraggingTonearm
                    isManualCueUp: root.isManualCueUp

                    onRequestToggleHeroMode: {
                        root.heroMode = (root.heroMode === "vinyl") ? "cover" : "vinyl"
                    }
                    onRequestToggleCue: {
                        if (!musicLoader) return
                        if (musicLoader.deckActive && !root.isManualCueUp) {
                            root.isManualCueUp = true
                            root.isForceParked = false
                            musicLoader.pauseMusic()
                        } else {
                            root.isManualCueUp = false
                            root.isForceParked = false
                            musicLoader.playMusic()
                        }
                    }
                    onRequestTogglePark: {
                        if (!musicLoader) return
                        if (root.isArmParked) {
                            root.isForceParked = false
                            root.isManualCueUp = false
                            musicLoader.playMusic()
                        } else {
                            root.isManualCueUp = false
                            root.isForceParked = true
                            musicLoader.pauseMusic()
                        }
                    }
                    onCueDragStarted: {
                        if (!musicLoader) return
                        root.wasPlayingBeforeCue = musicLoader.deckActive
                        root.preCueMuted = musicLoader.muted
                        root.isForceParked = false
                        root.isManualCueUp = true
                        root.isDraggingTonearm = true
                        root.cuePreviewProgress = root.smoothArmProgress
                        musicLoader.pauseMusic()
                    }
                    onCueDragMoved: (progress) => {
                        root.cuePreviewProgress = progress
                        root.smoothArmProgress = progress
                    }
                    onCueDragEnded: (progress) => {
                        root.isDraggingTonearm = false
                        root.isManualCueUp = false
                        root.isForceParked = false
                        if (musicLoader) {
                            if (musicLoader.duration > 0) {
                                var targetMs = Math.max(0, Math.min(musicLoader.duration - 250, Math.round(progress * musicLoader.duration)))
                                musicLoader.setPosition(targetMs)
                                root.syncVinylToPosition(targetMs)
                            }
                            musicLoader.setMuted(root.preCueMuted)
                            musicLoader.playMusic()
                        }
                    }
                    onScratchStarted: {
                        if (!musicLoader) return
                        root.wasPlayingBeforeScratch = musicLoader.playing
                        root.preScratchMuted = musicLoader.muted
                        root.isDraggingVinyl = true
                        musicLoader.setMuted(true)
                        if (root.wasPlayingBeforeScratch) musicLoader.pauseMusic()
                    }
                    onScratchMoved: (deltaDeg, dtSec, nextRot) => {
                        root.vinylRotation = nextRot
                        if (musicLoader && musicLoader.dspEngine) {
                            musicLoader.dspEngine.updateScratchVelocity(deltaDeg, dtSec)
                        }
                    }
                    onScratchEnded: (totalDeltaDeg) => {
                        root.isDraggingVinyl = false
                        if (musicLoader && musicLoader.dspEngine) {
                            musicLoader.dspEngine.stopScratch()
                        }
                        if (musicLoader) {
                            if (Math.abs(totalDeltaDeg) > 2.0 && musicLoader.duration > 0) {
                                var deltaMs = (totalDeltaDeg / 360.0) * root.msPerRevolution
                                var targetPos = Math.max(0, Math.min(musicLoader.duration - 250, musicLoader.position + deltaMs))
                                musicLoader.setPosition(targetPos)
                            }
                            musicLoader.setMuted(root.preScratchMuted)
                            if (root.wasPlayingBeforeScratch) musicLoader.playMusic()
                        }
                    }
                }

                // Transparent Dual-Reel Compact Cassette Deck (heroMode === "cassette") - Lazy Loaded
                Loader {
                    id: cassetteDeckLoader
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: heroDeckStage.width
                    active: root.heroMode === "cassette"
                    visible: mainStageBody.showSplitArtwork && active && width > 10
                    opacity: visible ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 240 } }

                    sourceComponent: Component {
                        CassetteDeckView {
                            anchors.fill: parent
                            musicLoader: root.loaderRef
                            currentTheme: root.currentTheme
                            albumColor: root.albumColor
                            vinylRotation: root.vinylRotation
                            playing: root.loaderRef ? root.loaderRef.deckActive : false
                            positionMs: root.loaderRef ? root.loaderRef.precisePositionMs : 0
                            durationMs: root.loaderRef ? root.loaderRef.duration : 1
                            openReelMode: root.cassetteOpenReelMode
                            onRequestOpenReelMode: (isOpenReel) => { root.cassetteOpenReelMode = isOpenReel }
                        }
                    }
                }

                // Right Flagship Console Card
                ControlConsolePanel {
                    id: controlConsolePanel
                    anchors.left: heroDeckStage.right
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    visible: !root.isLyricsStageActive && !root.isGalleryStageActive && !root.isGalaxyStageActive
                    opacity: visible ? 1.0 : 0.0
                    Behavior on opacity { NumberAnimation { duration: 220 } }

                    musicLoader: musicLoader
                    currentTheme: root.currentTheme
                    accentColor: currentTheme.accent
                    backdropSource: omniCockpitBackground
                    layoutWidth: root.settledSceneWidth > 0 ? Math.round(root.settledSceneWidth * 0.48) : width
                    liveRefreshAllowed: !root.hasAnySheetOpen

                    onRequestOpenLyrics: {
                        root.isGalleryStageActive = false
                        root.isLyricsStageActive = true
                    }
                    onRequestKaraokeSing: root.triggerKaraokeSing()
                    onRequestOpenEqualizer: (tabIdx) => {
                        equalizerWindow.currentTab = tabIdx
                        equalizerWindow.open()
                    }
                    onRequestOpenPlaylist: (tabIdx) => {
                        playlistWindow.activeTab = tabIdx
                        playlistWindow.open()
                    }
                    onRequestOpenSongInfo: (tabIdx) => {
                        songInfoDialog.currentTab = tabIdx
                        songInfoDialog.open()
                    }
                    onRequestAddMenu: (btn) => addMenu.toggle(btn)
                    onRequestMoreMenu: (btn) => moreMenu.toggle(btn)
                    onRequestProgressDragChanged: (dragging) => {
                        root.isDraggingProgress = dragging
                        if (!dragging && musicLoader) root.syncVinylToPosition(musicLoader.position)
                    }
                    onRequestSeekCommitted: (posMs) => root.syncVinylToPosition(posMs)
                }

                // Integrated Immersive Lyrics Stage (Full-Window OR Split Beside Artwork)
                LiveLyricsStage {
                    id: liveLyricsStage
                    readonly property real layoutW: (root.isLyricsStageActive || visible) ? parent.width : root.settledSceneWidth
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    x: (!root.isLyricsFullWindow && layoutW > 820) ? (heroDeckStage.width + 16) : 0
                    width: (!root.isLyricsFullWindow && layoutW > 820) ? (layoutW - heroDeckStage.width - 16) : layoutW
                    Behavior on x { enabled: liveLyricsStage.visible && !root.isWindowResizing; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    Behavior on width { enabled: liveLyricsStage.visible && !root.isWindowResizing; NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                    musicLoader: musicLoader
                    currentTheme: root.currentTheme
                    isLyricsStageActive: root.isLyricsStageActive
                    isSplitMode: !root.isLyricsFullWindow
                    isResizing: root.isWindowResizing
                    opacity: root.isLyricsStageActive ? 1.0 : 0.0
                    scale: root.isLyricsStageActive ? 1.0 : 0.96
                    visible: opacity > 0.01
                    enabled: root.isLyricsStageActive
                    Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.InOutQuad } }
                    Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                    onRequestClose: root.isLyricsStageActive = false
                    onRequestToggleSplitMode: root.isLyricsFullWindow = !root.isLyricsFullWindow
                    onRequestPlaylist: playlistWindow.toggle()
                    onRequestEqualizer: equalizerWindow.toggle()
                    onRequestMoreMenu: (btn) => moreMenu.toggle(btn)
                    onRequestAddMenu: (btn) => addMenu.toggle(btn)
                    onRequestSongInfo: (tab) => {
                        songInfoDialog.currentTab = tab
                        songInfoDialog.open()
                    }
                    onRequestSyncVinyl: (posMs) => root.syncVinylToPosition(posMs)
                    onRequestShareLyricPoster: (q1, q2) => root.openLyricPosterModal(q1, q2)
                }

                // Cover Art Gallery Wall & Personal Stats Stage (deferred geometry update while hidden for zero-lag resize)
                CoverGalleryStage {
                    id: coverGalleryStage
                    x: 0
                    y: 0
                    width: (root.isGalleryStageActive || visible) ? parent.width : root.settledSceneWidth
                    height: (root.isGalleryStageActive || visible) ? parent.height : root.settledSceneHeight
                    musicLoader: musicLoader
                    currentTheme: root.currentTheme
                    opacity: root.isGalleryStageActive ? 1.0 : 0.0
                    scale: root.isGalleryStageActive ? 1.0 : 0.97
                    visible: opacity > 0.01
                    enabled: root.isGalleryStageActive
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.InOutQuad } }
                    Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    onRequestClose: root.isGalleryStageActive = false
                    onRequestOpenTour: root.openQuickTour()
                }

                // Sonic Galaxy Acoustic Constellation Map (Lazy Loaded)
                Loader {
                    id: galaxyStageLoader
                    x: 0
                    y: 0
                    width: (root.isGalaxyStageActive || visible) ? parent.width : root.settledSceneWidth
                    height: (root.isGalaxyStageActive || visible) ? parent.height : root.settledSceneHeight
                    active: root.isGalaxyStageActive || opacity > 0.01
                    opacity: root.isGalaxyStageActive ? 1.0 : 0.0
                    scale: root.isGalaxyStageActive ? 1.0 : 0.97
                    visible: opacity > 0.01
                    enabled: root.isGalaxyStageActive
                    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.InOutQuad } }
                    Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                    sourceComponent: Component {
                        SonicGalaxyStage {
                            anchors.fill: parent
                            musicLoader: root.loaderRef
                            currentTheme: root.currentTheme
                            backdropSource: omniCockpitBackground
                            activeStage: root.isGalaxyStageActive
                            Component.onCompleted: layoutMode = root.initialGalaxyLayoutMode
                            onRequestClose: root.isGalaxyStageActive = false
                            onJourneyStarted: (cnt) => {
                                if (typeof dynamicIslandToast !== "undefined") {
                                    dynamicIslandToast.showIsland("JOURNEY", cnt + " TRACKS QUEUED", root.currentTheme.accent)
                                }
                            }
                        }
                    }
                }
            }

            // 3. COLLAPSIBLE STUDIO HUD BAR (Progressive Disclosure)
            StudioHudBar {
                id: studioHudBar
                Layout.fillWidth: true
                Layout.preferredHeight: 54
                visible: root.hudExpanded && !root.isCompactLayout && !root.isLyricsStageActive && !root.isGalleryStageActive && !root.isGalaxyStageActive
                musicLoader: musicLoader
                currentTheme: root.currentTheme
                backdropSource: omniCockpitBackground
                vinylRotation: root.vinylRotation
                armElevation: root.armElevation
                layoutWidth: root.settledSceneWidth > 0 ? root.settledSceneWidth : width
                liveRefreshAllowed: !root.hasAnySheetOpen
                onRequestOpenMiniDock: root.toggleMiniDock()
                onRequestToggleMoreMenu: (btn) => moreMenu.toggle(btn)
            }

            // 4. DEDICATED COMPACT MINI LAYOUT (Loaded lazily only when width <= 620 || height <= 340)
            Item {
                id: compactMiniCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.isCompactLayout

                Loader {
                    anchors.fill: parent
                    active: compactMiniCard.visible
                    sourceComponent: compactMiniComponent
                }

                Component {
                    id: compactMiniComponent
                Item {
                    anchors.fill: parent

                    FrostedSurface {
                        anchors.fill: parent
                        radius: 16
                        tintColor: currentTheme.isLight ? "#F2EFE8" : "#0B101E"
                        tintOpacity: 0.78
                        borderColor: currentTheme.isLight ? "#320F172A" : "#28FFFFFF"
                        backdropSource: omniCockpitBackground
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: root.height < 300 ? 10 : 14
                        spacing: root.width < 600 ? 12 : 16

                        // Compact Sharp Album Cover (Tap toggles mini vinyl / cover preview)
                        HeroDeckStage {
                            Layout.preferredWidth: Math.min(parent.height, Math.min(210, Math.round(parent.width * 0.36)))
                            Layout.preferredHeight: Layout.preferredWidth
                            Layout.alignment: Qt.AlignVCenter
                            musicLoader: root.appMusicLoader
                            currentTheme: root.currentTheme
                            albumColor: root.albumColor
                            heroMode: "cover"
                            isCompact: true
                            vinylRotation: root.vinylRotation
                            armElevation: root.armElevation
                        }

                        // Compact Transport + Progress Column
                        ColumnLayout {
                            id: compactRightCol
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            RowLayout {
                                Layout.fillWidth: true
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2
                                    Text {
                                        Layout.fillWidth: true
                                        text: (musicLoader && musicLoader.currentTitle !== "") ? musicLoader.currentTitle : "No Track"
                                        color: currentTheme.textPrimary
                                        font.family: "Segoe UI"
                                        font.pixelSize: 16
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: (musicLoader && musicLoader.currentArtist !== "") ? musicLoader.currentArtist : ""
                                        color: currentTheme.textSecondary
                                        font.family: "Segoe UI"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32
                                    radius: 16
                                    color: currentTheme.isLight ? "#140F172A" : "#14FFFFFF"
                                    AppIcon {
                                        anchors.centerIn: parent
                                        name: (musicLoader && musicLoader.isCurrentFavorite) ? "heartFilled" : "heart"
                                        size: 15
                                        color: (musicLoader && musicLoader.isCurrentFavorite) ? "#FB7185" : currentTheme.textSecondary
                                    }
                                    MouseArea {
                                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                        onClicked: if (musicLoader) musicLoader.toggleCurrentFavorite()
                                    }
                                }
                            }

                            Item { Layout.fillHeight: true }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: compactRightCol.width < 290 ? 6 : 10

                                Rectangle {
                                    Layout.preferredWidth: compactRightCol.width < 290 ? 30 : 34
                                    Layout.preferredHeight: compactRightCol.width < 290 ? 30 : 34
                                    radius: 17
                                    color: currentTheme.isLight ? "#140F172A" : "#18FFFFFF"
                                    AppIcon { anchors.centerIn: parent; name: "prev"; size: 15; color: currentTheme.textPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.previousMusic() }
                                }

                                Rectangle {
                                    Layout.preferredWidth: compactRightCol.width < 290 ? 38 : 44
                                    Layout.preferredHeight: compactRightCol.width < 290 ? 38 : 44
                                    radius: 22
                                    color: currentTheme.accent
                                    AppIcon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: (musicLoader && musicLoader.playing) ? 0 : 1
                                        name: (musicLoader && musicLoader.playing) ? "pause" : "play"
                                        size: 18; color: currentTheme.isLight ? "#FFFFFF" : "#060911"
                                    }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.playPauseToggle() }
                                }

                                Rectangle {
                                    Layout.preferredWidth: compactRightCol.width < 290 ? 30 : 34
                                    Layout.preferredHeight: compactRightCol.width < 290 ? 30 : 34
                                    radius: 17
                                    color: currentTheme.isLight ? "#140F172A" : "#18FFFFFF"
                                    AppIcon { anchors.centerIn: parent; name: "next"; size: 15; color: currentTheme.textPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.nextMusic() }
                                }

                                Item { Layout.fillWidth: true }

                                // Compact Theme Color Swatches (always reachable in compact <= 620x340 window)
                                Rectangle {
                                    Layout.preferredHeight: 28
                                    Layout.preferredWidth: compactSwatchRow.implicitWidth + (compactRightCol.width < 290 ? 8 : 12)
                                    radius: 10
                                    color: currentTheme.isLight ? "#140F172A" : "#14FFFFFF"
                                    border.color: currentTheme.isLight ? "#280F172A" : "#24FFFFFF"
                                    border.width: 1

                                    RowLayout {
                                        id: compactSwatchRow
                                        anchors.centerIn: parent
                                        spacing: compactRightCol.width < 290 ? 3 : 5
                                        Repeater {
                                            model: [
                                                { idx: 0, col: "#38bdf8" },
                                                { idx: 1, col: "#f59e0b" },
                                                { idx: 2, col: "#ef4444" },
                                                { idx: 3, col: root.albumColor },
                                                { idx: 4, col: "#F5F3ED" },
                                                { idx: 5, col: "#E879F9" }
                                            ]
                                            Rectangle {
                                                required property var modelData
                                                readonly property bool active: musicLoader && musicLoader.themeIndex === modelData.idx
                                                Layout.preferredWidth: compactRightCol.width < 290 ? 10 : 11
                                                Layout.preferredHeight: compactRightCol.width < 290 ? 10 : 11
                                                radius: 6
                                                color: modelData.col
                                                border.color: active ? (currentTheme.isLight ? "#0F172A" : "#FFFFFF") : (currentTheme.isLight ? "#400F172A" : "#38FFFFFF")
                                                border.width: active ? 2 : 1
                                                MouseArea {
                                                    anchors.fill: parent
                                                    anchors.margins: -3
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: if (musicLoader) musicLoader.setThemeIndex(modelData.idx)
                                                }
                                            }
                                        }
                                    }
                                }

                                Rectangle {
                                    Layout.preferredWidth: compactRightCol.width < 290 ? 30 : 32
                                    Layout.preferredHeight: compactRightCol.width < 290 ? 30 : 32
                                    radius: 10
                                    color: currentTheme.isLight ? "#140F172A" : "#14FFFFFF"
                                    AppIcon { anchors.centerIn: parent; name: "queue"; size: 14; color: currentTheme.textPrimary }
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: playlistWindow.toggle() }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                ProgressBar {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 22
                                    musicLoader: root.appMusicLoader
                                    accentColor: currentTheme.accent
                                    isLight: Boolean(currentTheme && currentTheme.isLight)
                                    onDraggingChanged: root.isDraggingProgress = dragging
                                    onSeekCommitted: (posMs) => root.syncVinylToPosition(posMs)
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text {
                                        text: root.formatTime(musicLoader ? musicLoader.precisePositionMs : 0)
                                        color: currentTheme.textSecondary; font.family: "Cascadia Mono"; font.pixelSize: 10
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: root.formatTime(musicLoader ? musicLoader.duration : 0)
                                        color: currentTheme.textSecondary; font.family: "Cascadia Mono"; font.pixelSize: 10
                                    }
                                }
                            }
                        }
                    }
                }
                }
            }
        }

    // ==================== APPLE MUSIC LIQUID GLASS FLOATING CONTROL PILL (GALLERY MODE) ====================
    Loader {
        id: galleryFloatingPillLoader
        z: 35
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        width: Math.min((active ? parent.width : root.settledSceneWidth) - 36, 668)
        height: 56
        active: (root.isGalleryStageActive || root.isGalaxyStageActive) && !root.isCompactLayout && !root.isCinemaModeActive
        visible: active
        sourceComponent: Component {
    Item {
        id: galleryFloatingPill
        anchors.fill: parent

        FrostedSurface {
            anchors.fill: parent
            radius: 28
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#262628"
            tintOpacity: currentTheme.isLight ? 0.88 : 0.72
            borderColor: currentTheme.isLight ? "#2E0F172A" : "#36FFFFFF"
            backdropSource: omniCockpitBackground
        }

        MouseArea { anchors.fill: parent }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10

            // Left: Prev / Snappy Play-Pause / Next
            RowLayout {
                spacing: 6
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: galPillPrevMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#24FFFFFF") : "transparent"
                    AppIcon { anchors.centerIn: parent; name: "prev"; size: 13; color: currentTheme.textPrimary }
                    MouseArea { id: galPillPrevMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.previousMusic() }
                }
                Rectangle {
                    Layout.preferredWidth: 36; Layout.preferredHeight: 36; radius: 18
                    color: currentTheme.accent
                    scale: galPillPlayMa.pressed ? 0.92 : (galPillPlayMa.containsMouse ? 1.05 : 1.0)
                    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutQuad } }
                    AppIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: (musicLoader && musicLoader.playing) ? 0 : 1
                        name: (musicLoader && musicLoader.playing) ? "pause" : "play"
                        size: 15
                        color: root.accentOnText
                    }
                    MouseArea { id: galPillPlayMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.playPauseToggle() }
                }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: galPillNextMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#24FFFFFF") : "transparent"
                    AppIcon { anchors.centerIn: parent; name: "next"; size: 13; color: currentTheme.textPrimary }
                    MouseArea { id: galPillNextMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.nextMusic() }
                }
            }

            // Center: Mini Cover + LCD Marquee Title + Interactive Seek Bar
            Rectangle {
                Layout.preferredWidth: 34; Layout.preferredHeight: 34; radius: 8; clip: true
                color: currentTheme.isLight ? "#200F172A" : "#1E293B"
                border.color: currentTheme.isLight ? "#260F172A" : "#28FFFFFF"
                border.width: 1
                CustomImage {
                    id: emptyPillArt
                    visible: false
                    width: 0; height: 0
                }
                CustomImage {
                    anchors.fill: parent
                    radius: 7
                    pixmap: musicLoader ? musicLoader.albumArt : emptyPillArt.pixmap
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    MarqueeText {
                        Layout.fillWidth: true
                        text: (musicLoader && musicLoader.currentTitle !== "") ? musicLoader.currentTitle : "No Track Selected"
                        color: currentTheme.textPrimary
                        fontPixelSize: 12
                        fontWeight: Font.DemiBold
                        active: galleryFloatingPill.visible && ((musicLoader && musicLoader.playing) || galPillTitleHover.hovered)
                        HoverHandler { id: galPillTitleHover }
                    }
                    Text {
                        visible: galleryFloatingPill.width >= 480
                        text: root.formatTime(musicLoader ? musicLoader.precisePositionMs : 0) + " / " + root.formatTime(musicLoader ? musicLoader.duration : 0)
                        color: currentTheme.textSecondary
                        font.family: "Cascadia Mono"
                        font.pixelSize: 10
                    }
                }

                Item {
                    id: galPillSeekTrack
                    Layout.fillWidth: true
                    Layout.preferredHeight: 10
                    readonly property real durMs: (musicLoader && musicLoader.duration > 0) ? musicLoader.duration : 1
                    readonly property real curMs: musicLoader ? musicLoader.precisePositionMs : 0
                    readonly property real frac: Math.max(0.0, Math.min(1.0, curMs / durMs))

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.right: parent.right
                        height: galPillSeekMa.containsMouse || galPillSeekMa.pressed ? 5 : 3
                        radius: height / 2
                        color: currentTheme.isLight ? "#220F172A" : "#28FFFFFF"
                        Behavior on height { NumberAnimation { duration: 110 } }
                        Rectangle {
                            anchors.left: parent.left; anchors.top: parent.top; anchors.bottom: parent.bottom
                            width: Math.round(parent.width * galPillSeekTrack.frac)
                            radius: height / 2
                            color: currentTheme.accent
                        }
                    }

                    MouseArea {
                        id: galPillSeekMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        function seekAt(mx) {
                            if (!musicLoader || galPillSeekTrack.width <= 0) return
                            var f = Math.max(0.0, Math.min(1.0, mx / galPillSeekTrack.width))
                            var pos = Math.round(f * galPillSeekTrack.durMs)
                            musicLoader.setPosition(pos)
                            root.syncVinylToPosition(pos)
                        }
                        onPressed: (m) => seekAt(m.x)
                        onPositionChanged: (m) => { if (pressed) seekAt(m.x) }
                    }
                }
            }

            // Right: Mute + Lyrics + Queue Quick Actions
            RowLayout {
                spacing: 4
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: galPillMuteMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#24FFFFFF") : "transparent"
                    AppIcon {
                        anchors.centerIn: parent
                        name: (musicLoader && musicLoader.muted) ? "volumeMute" : "volumeHigh"
                        size: 13
                        color: (musicLoader && musicLoader.muted) ? "#EF4444" : currentTheme.textSecondary
                    }
                    MouseArea { id: galPillMuteMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (musicLoader) musicLoader.setMuted(!musicLoader.muted) }
                }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: galPillLyrMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#24FFFFFF") : "transparent"
                    AppIcon { anchors.centerIn: parent; name: "lyrics"; size: 13; color: currentTheme.textPrimary }
                    MouseArea {
                        id: galPillLyrMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                        onClicked: { root.isGalleryStageActive = false; root.isLyricsStageActive = true }
                    }
                }
                Rectangle {
                    Layout.preferredWidth: 28; Layout.preferredHeight: 28; radius: 14
                    color: galPillQMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#24FFFFFF") : "transparent"
                    AppIcon { anchors.centerIn: parent; name: "queue"; size: 13; color: currentTheme.textPrimary }
                    MouseArea { id: galPillQMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: playlistWindow.toggle() }
                }
            }
        }
    }
        } // end Component
    } // end Loader galleryFloatingPillLoader

    // ==================== UNIFIED RIGHT SLIDE-OVER PLAYLIST DRAWER ====================
    Rectangle {
        anchors.fill: parent
        z: 60
        color: currentTheme.isLight ? "#581E293B" : "#A804070E"
        opacity: root.isPlaylistDrawerOpen ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220 } }

        MouseArea {
            anchors.fill: parent
            onClicked: root.isPlaylistDrawerOpen = false
        }
    }

    Item {
        id: playlistDrawerContainer
        z: 61
        width: Math.min(Math.max(340, root.liveDrawerWidth), Math.max(340, (visible ? sceneRoot.width : root.settledSceneWidth) - 36))
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: 12
        anchors.bottomMargin: 12
        x: root.isPlaylistDrawerOpen ? (parent.width - width - 12) : (parent.width + 24)
        opacity: root.isPlaylistDrawerOpen ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220 } }
        Behavior on x {
            enabled: !root.isWindowResizing && !root.isResizingDrawer && (root.isPlaylistDrawerOpen || playlistDrawerContainer.visible)
            NumberAnimation {
                duration: 260
                easing.type: Easing.OutCubic
                onRunningChanged: {
                    if (!running && root.isPlaylistDrawerOpen) playlistDrawerFrost._commitGeometry()
                }
            }
        }

        // Soft cast drop shadow along left drawer edge for tactile elevation
        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.left
            width: 26
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: currentTheme.isLight ? "#240F172A" : "#78000000" }
            }
        }

        // Block clicks from passing through drawer to scrim
        MouseArea { anchors.fill: parent }

        FrostedSurface {
            id: playlistDrawerFrost
            anchors.fill: parent
            radius: 20
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#090E1B"
            tintOpacity: currentTheme.isLight ? 0.92 : 0.88
            borderColor: Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, currentTheme.isLight ? 0.44 : 0.34)
            backdropSource: omniCockpitBackground
        }

        PlaylistPanel {
            id: embeddedPlaylistPanel
            anchors.fill: parent
            musicLoader: musicLoader
            currentTheme: root.currentTheme
            isPoppedOut: false
            onRequestPopout: playlistWindow.popout()
            onRequestClose: root.isPlaylistDrawerOpen = false
        }

        // Spotify-inspired Left-Edge Resizable Drawer Handle (340px .. 560px)
        Item {
            id: drawerResizeHandle
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 8
            z: 30

            Rectangle {
                anchors.centerIn: parent
                width: 3
                height: 44
                radius: 1.5
                color: (drawerResizeMa.containsMouse || drawerResizeMa.pressed) ? currentTheme.accent : (currentTheme.isLight ? "#400F172A" : "#40FFFFFF")
                opacity: (drawerResizeMa.containsMouse || drawerResizeMa.pressed) ? 0.95 : 0.45
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            MouseArea {
                id: drawerResizeMa
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.SizeHorCursor
                onPressed: root.isResizingDrawer = true
                onPositionChanged: (mouse) => {
                    if (!pressed) return
                    var sx = mapToItem(sceneRoot, mouse.x, 0).x
                    var maxAllowed = Math.min(560, Math.max(340, sceneRoot.width - 36))
                    root.liveDrawerWidth = Math.max(340, Math.min(maxAllowed, sceneRoot.width - 12 - sx))
                }
                onReleased: {
                    root.isResizingDrawer = false
                    if (musicLoader) musicLoader.setPlaylistDrawerWidth(Math.round(root.liveDrawerWidth))
                    playlistDrawerFrost._commitGeometry()
                }
                onCanceled: {
                    root.isResizingDrawer = false
                    playlistDrawerFrost._commitGeometry()
                }
            }
        }
    }

    // ==================== UNIFIED CENTERED FROSTED EQUALIZER STUDIO SHEET ====================
    Rectangle {
        anchors.fill: parent
        z: 65
        color: currentTheme.isLight ? "#581E293B" : "#9904070E"
        opacity: root.isEqSheetOpen ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220 } }

        MouseArea {
            anchors.fill: parent
            onClicked: root.isEqSheetOpen = false
        }
    }

    Item {
        id: eqSheetContainer
        z: 66
        width: Math.min(840, Math.max(320, (visible ? sceneRoot.width : root.settledSceneWidth) - 64))
        height: Math.min(540, Math.max(220, (visible ? sceneRoot.height : root.settledSceneHeight) - 56))
        anchors.centerIn: parent
        opacity: root.isEqSheetOpen ? 1.0 : 0.0
        scale: root.isEqSheetOpen ? 1.0 : 0.94
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        FrostedSurface {
            anchors.fill: parent
            radius: 22
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#0A0E1B"
            tintOpacity: currentTheme.isLight ? 0.92 : 0.80
            borderColor: currentTheme.isLight ? "#300F172A" : "#30FFFFFF"
            backdropSource: omniCockpitBackground
        }

        EqualizerPanel {
            id: embeddedEqPanel
            anchors.fill: parent
            musicLoader: musicLoader
            currentTheme: root.currentTheme
            isPoppedOut: false
            onRequestPopout: equalizerWindow.popout()
            onRequestClose: root.isEqSheetOpen = false
        }
    }

    // ==================== UNIFIED CENTERED FROSTED SONG INFO SHEET ====================
    Rectangle {
        anchors.fill: parent
        z: 65
        color: currentTheme.isLight ? "#581E293B" : "#9904070E"
        opacity: root.isSongInfoSheetOpen ? 1.0 : 0.0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220 } }

        MouseArea {
            anchors.fill: parent
            onClicked: root.isSongInfoSheetOpen = false
        }
    }

    Item {
        id: songInfoSheetContainer
        z: 66
        width: Math.min(760, Math.max(320, (visible ? sceneRoot.width : root.settledSceneWidth) - 72))
        height: Math.min(540, Math.max(220, (visible ? sceneRoot.height : root.settledSceneHeight) - 64))
        anchors.centerIn: parent
        opacity: root.isSongInfoSheetOpen ? 1.0 : 0.0
        scale: root.isSongInfoSheetOpen ? 1.0 : 0.94
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutQuad } }
        Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }

        FrostedSurface {
            anchors.fill: parent
            radius: 22
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#0A0E1B"
            tintOpacity: currentTheme.isLight ? 0.92 : 0.80
            borderColor: currentTheme.isLight ? "#300F172A" : "#30FFFFFF"
            backdropSource: omniCockpitBackground
        }

        SongInfoPanel {
            id: embeddedSongInfoPanel
            anchors.fill: parent
            musicLoader: musicLoader
            currentTheme: root.currentTheme
            onRequestClose: root.isSongInfoSheetOpen = false
            onRequestOpenStageLyrics: {
                root.isSongInfoSheetOpen = false
                root.isGalleryStageActive = false
                root.isLyricsStageActive = true
            }
        }
    }

    CommandPalette {
        id: commandPalette
        z: 150
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        rootWindow: root
        playlistWindow: playlistWindow
        equalizerWindow: equalizerWindow
        backdropSource: omniCockpitBackground
        onClosed: {
            if (typeof keyboardHandler !== "undefined") keyboardHandler.forceActiveFocus()
        }
    }

    // Dismiss overlay for popups (moreMenu, addMenu, themePopover)
    MouseArea {
        id: popupDismissOverlay
        anchors.fill: parent
        enabled: (typeof moreMenu !== "undefined" && moreMenu.isOpen)
                 || (typeof addMenu !== "undefined" && addMenu.opacity > 0.01)
                 || (typeof themePopover !== "undefined" && themePopover.isOpen)
        visible: enabled
        z: 90
        onClicked: {
            if (typeof moreMenu !== "undefined") moreMenu.close()
            if (typeof addMenu !== "undefined") addMenu.close()
            if (typeof themePopover !== "undefined") themePopover.close()
        }
    }

    // More Options Menu Popup (Window-level coordinate space, Frosted Glass, z: 100)
    MoreMenu {
        id: moreMenu
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        backdropSource: omniCockpitBackground
        minimizeToTray: root.minimizeToTrayOnClose
        z: 100
        onRequestAddFiles: addMusicDialog.open()
        onRequestAddFolder: addFolderDialog.open()
        onRequestSongInfo: function(tab) {
            songInfoDialog.currentTab = tab
            songInfoDialog.open()
        }
        onRequestToggleMiniDock: root.toggleMiniDock()
        onRequestToggleDesktopLyrics: root.toggleDesktopLyrics()
        onRequestToggleGallery: {
            root.isLyricsStageActive = false
            root.isGalleryStageActive = !root.isGalleryStageActive
        }
        onRequestToggleGalaxy: {
            root.isLyricsStageActive = false
            root.isGalleryStageActive = false
            root.isGalaxyStageActive = !root.isGalaxyStageActive
        }
        onRequestToggleCinema: root.toggleCinemaMode()
        onRequestSelectDeckMode: (mode) => root.selectDeckMode(mode)
        onRequestOpenPosterShare: root.openLyricPosterModal("", "")
        onRequestOpenQuickTour: root.openQuickTour()
        onRequestToggleCloseToTray: root.minimizeToTrayOnClose = !root.minimizeToTrayOnClose
        onRequestCommandPalette: root.toggleCommandPalette()
        onRequestQuitApp: root.requestFullQuit()
    }

    // Compact Theme & Art Backdrop Pop-over (Frosted Glass, z: 100)
    Item {
        id: themePopover
        readonly property bool isOpen: opacity > 0.01
        width: 256
        height: themePopCol.implicitHeight + 20
        visible: opacity > 0.01
        opacity: 0.0
        z: 100

        FrostedSurface {
            anchors.fill: parent
            radius: 14
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#090D18"
            tintOpacity: currentTheme.isLight ? 0.96 : 0.92
            borderColor: Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.45)
            backdropSource: omniCockpitBackground
            liveRefreshAllowed: false
        }

        Behavior on opacity { NumberAnimation { duration: 120 } }

        function toggle(targetItem) {
            if (opacity > 0.5) close()
            else open(targetItem)
        }

        function open(targetItem) {
            if (!targetItem) return
            if (typeof moreMenu !== "undefined") moreMenu.close()
            if (typeof addMenu !== "undefined") addMenu.close()
            var pt = targetItem.mapToItem(null, 0, 0)
            var targetX = pt.x + targetItem.width - width
            var targetY = pt.y + targetItem.height + 8
            x = Math.max(10, Math.min(root.width - width - 10, targetX))
            y = Math.max(10, Math.min(root.height - height - 10, targetY))
            opacity = 1.0
        }

        function close() {
            opacity = 0.0
        }

        ColumnLayout {
            id: themePopCol
            anchors.fill: parent
            anchors.margins: 10
            spacing: 6

            Text {
                text: "CHỦ ĐỀ GIAO DIỆN"
                color: currentTheme.textSecondary
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.8
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Repeater {
                    model: [
                        { idx: 0, col: "#38bdf8" },
                        { idx: 1, col: "#f59e0b" },
                        { idx: 2, col: "#ef4444" },
                        { idx: 3, col: root.albumColor },
                        { idx: 4, col: "#F5F3ED" },
                        { idx: 5, col: "#E879F9" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: Boolean(musicLoader && musicLoader.themeIndex === modelData.idx)
                        readonly property var tInfo: root.themes[modelData.idx]
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
                        radius: 8
                        color: sel
                               ? Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, currentTheme.isLight ? 0.14 : 0.22)
                               : (themeItemMa.containsMouse ? (currentTheme.isLight ? "#140F172A" : "#18FFFFFF") : "transparent")
                        border.color: sel ? root.accentReadable : "transparent"
                        border.width: sel ? 1 : 0

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            Rectangle {
                                Layout.preferredWidth: 12
                                Layout.preferredHeight: 12
                                radius: 6
                                color: modelData.col
                                border.color: sel ? (currentTheme.isLight ? "#0F172A" : "#FFFFFF") : (currentTheme.isLight ? "#400F172A" : "#40FFFFFF")
                                border.width: sel ? 1.8 : 1
                            }

                            Column {
                                Layout.fillWidth: true
                                spacing: 0
                                Text {
                                    text: tInfo ? tInfo.name : ""
                                    color: sel ? root.accentReadable : currentTheme.textPrimary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 11
                                    font.bold: sel
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                                Text {
                                    text: tInfo ? tInfo.sub : ""
                                    color: currentTheme.textSecondary
                                    font.family: "Segoe UI"
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                    width: parent.width
                                }
                            }

                            Text {
                                visible: sel
                                text: "✓"
                                color: root.accentReadable
                                font.family: "Segoe UI"
                                font.pixelSize: 11
                                font.bold: true
                            }
                        }

                        MouseArea {
                            id: themeItemMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (musicLoader) musicLoader.setThemeIndex(modelData.idx)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                Layout.topMargin: 2
                Layout.bottomMargin: 2
                color: currentTheme.isLight ? "#200F172A" : "#22FFFFFF"
            }

            Text {
                text: "NỀN NGHỆ THUẬT"
                color: currentTheme.textSecondary
                font.family: "Cascadia Mono"
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 0.8
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Repeater {
                    model: [
                        { m: 0, l: "Tắt" },
                        { m: 1, l: "Bokeh" },
                        { m: 2, l: "Kính" },
                        { m: 3, l: "Lụa" }
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        readonly property bool sel: root.artBackdropMode === modelData.m
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 7
                        color: sel
                               ? currentTheme.accent
                               : (artModeMa.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#22FFFFFF") : (currentTheme.isLight ? "#100F172A" : "#12FFFFFF"))
                        border.color: sel ? currentTheme.accent : (currentTheme.isLight ? "#240F172A" : "#22FFFFFF")
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: modelData.l
                            color: sel ? root.accentOnText : currentTheme.textPrimary
                            font.family: "Segoe UI"
                            font.pixelSize: 10
                            font.bold: sel
                        }

                        MouseArea {
                            id: artModeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.artBackdropMode = modelData.m
                        }
                    }
                }
            }
        }
    }

    // Quick Add Menu (Files or Folder, Frosted Glass, z: 100)
    Item {
        id: addMenu
        width: 185
        height: addMenuCol.implicitHeight + 16
        visible: opacity > 0.01
        opacity: 0.0
        z: 100

        FrostedSurface {
            anchors.fill: parent
            radius: 12
            tintColor: currentTheme.isLight ? "#F6F3EC" : "#090D18"
            tintOpacity: currentTheme.isLight ? 0.94 : 0.88
            borderColor: Qt.rgba(root.themeAccent.r, root.themeAccent.g, root.themeAccent.b, 0.45)
            backdropSource: omniCockpitBackground
        }

        Behavior on opacity { NumberAnimation { duration: 120 } }

        function toggle(targetItem) {
            if (opacity > 0.5) close()
            else open(targetItem)
        }

        function open(targetItem) {
            if (!targetItem) return
            var pt = targetItem.mapToItem(null, 0, 0)
            var targetX = pt.x + (targetItem.width - width) / 2
            var targetY = pt.y - height - 8
            if (targetY < 10) {
                targetY = pt.y + targetItem.height + 8
            }
            x = Math.max(10, Math.min(root.width - width - 10, targetX))
            y = Math.max(10, Math.min(root.height - height - 10, targetY))
            opacity = 1.0
        }

        function close() {
            opacity = 0.0
        }

        ColumnLayout {
            id: addMenuCol
            anchors.fill: parent
            anchors.margins: 8
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 6
                color: addFilesArea.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#25ffffff") : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8
                    AppIcon { name: "plus"; size: 12; color: currentTheme.accent }
                    Text { text: "Thêm tệp nhạc..."; color: currentTheme.textPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                }

                MouseArea {
                    id: addFilesArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        addMenu.close()
                        addMusicDialog.open()
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 6
                color: addFolderArea.containsMouse ? (currentTheme.isLight ? "#180F172A" : "#25ffffff") : "transparent"

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 8
                    AppIcon { name: "folder"; size: 12; color: currentTheme.accent }
                    Text { text: "Thêm thư mục nhạc..."; color: currentTheme.textPrimary; font.family: "Segoe UI"; font.pixelSize: 11; Layout.fillWidth: true }
                }

                MouseArea {
                    id: addFolderArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        addMenu.close()
                        addFolderDialog.open()
                    }
                }
            }
        }
    }

    // Fullscreen Cinema / Party Mode Overlay
    CinemaStageOverlay {
        id: cinemaStageOverlay
        isOpen: root.isCinemaModeActive
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        albumColor: root.albumColor
        vinylRotation: root.vinylRotation
        shaderTime: root.shaderTime
        bassEnergy: (musicLoader && musicLoader.dspEngine) ? musicLoader.dspEngine.bassEnergy : 0.0
        onRequestClose: {
            root.isCinemaModeActive = false
            if (root.visibility === Window.FullScreen) root.showNormal()
        }
        onRequestShareLyricPoster: (q1, q2) => root.openLyricPosterModal(q1, q2)
    }

    // Dynamic Island Floating Notification Capsule (positioned below header in desktop mode)
    DynamicIslandToast {
        id: dynamicIslandToast
        topOffset: root.isCinemaModeActive ? 14 : 64
        shaderTime: root.shaderTime
    }

    // 1-Click Lyric Share Poster Card Modal
    LyricShareModal {
        id: lyricShareModal
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        albumColor: root.albumColor
    }

    // Interactive 4-Step Quick Onboarding Tour
    QuickTourOverlay {
        id: quickTourOverlay
        currentTheme: root.currentTheme
        onRequestTryStepAction: (step) => {
            quickTourOverlay.close()
            if (step === 0) {
                root.isLyricsStageActive = false
                root.isGalleryStageActive = true
            } else if (step === 1) {
                root.triggerKaraokeSing()
            } else if (step === 2) {
                if (musicLoader) musicLoader.applyVibeScene(0)
            } else if (step === 3) {
                root.toggleCinemaMode()
            }
        }
    }
    } // end sceneRoot

    // Drag & Drop Area for Audio Files and Folders across Main Window
    DropArea {
        id: mainDropArea
        anchors.fill: parent
        onDropped: (drop) => {
            if (drop.hasUrls) {
                musicLoader.addDroppedUrls(drop.urls)
                drop.acceptProposedAction()
            }
        }
    }

    // High-Tech Automotive Drop Feedback Overlay
    Rectangle {
        anchors.fill: parent
        z: 95
        visible: mainDropArea.containsDrag
        color: "#f0080b12"
        border.color: currentTheme.accent
        border.width: 2
        radius: 12

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 12

            AppIcon {
                name: "folder"
                size: 42
                color: currentTheme.accent
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                text: "Drop Audio Files or Folders Here"
                color: "white"
                font.pixelSize: 18
                font.bold: true
                Layout.alignment: Qt.AlignHCenter
            }

            Text {
                text: "MP3, WAV, FLAC, M4A, AAC, OGG • Auto-stages to Music/ & AI Studio Masters (-14 LUFS + MIR)"
                color: currentTheme.accent
                font.pixelSize: 12
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    // Windows & Dialogs
    MiniDockWindow {
        id: miniDockWindow
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        onRequestRestoreMain: root.restoreMainWindow()
        onRequestCloseDock: root.restoreMainWindow()
    }

    DesktopLyricBar {
        id: desktopLyricBarWindow
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        onRequestClose: {
            desktopLyricBarWindow.visible = false
            if (typeof trayController !== "undefined" && trayController) {
                trayController.setDesktopLyricsVisible(false)
            }
        }
        onRequestRestoreMain: root.restoreMainWindow()
    }

    Connections {
        target: musicLoader
        function onCurrentSongChanged() {
            if (typeof trayController !== "undefined" && trayController && musicLoader) {
                trayController.updateTrackInfo(musicLoader.currentTitle, musicLoader.currentArtist)
            }
        }
        function onPlayStateChanged(isPlaying) {
            if (typeof trayController !== "undefined" && trayController && musicLoader) {
                trayController.updateTrackInfo(musicLoader.currentTitle, musicLoader.currentArtist)
                trayController.updatePlayState(isPlaying)
            }
        }
        function onPomodoroPhaseCompleted(finishedMode) {
            if (typeof trayController !== "undefined" && trayController) {
                trayController.notifyPomodoroFinished(finishedMode)
            }
        }
        function onPlaylistDrawerWidthChanged() {
            if (!root.isResizingDrawer && musicLoader) {
                root.liveDrawerWidth = musicLoader.playlistDrawerWidth
            }
        }
    }

    Connections {
        target: typeof trayController !== "undefined" ? trayController : null
        function onPlayPauseRequested() { if (musicLoader) musicLoader.playPauseToggle() }
        function onNextTrackRequested() { if (musicLoader) musicLoader.nextMusic() }
        function onPrevTrackRequested() { if (musicLoader) musicLoader.previousMusic() }
        function onToggleMainWindowRequested() {
            if (root.visible) root.hide()
            else root.restoreMainWindow()
        }
        function onShowMainWindowRequested() { root.restoreMainWindow() }
        function onMiniDockToggledRequested(showDock) {
            if (showDock) root.openMiniDock()
            else root.restoreMainWindow()
        }
        function onDesktopLyricsToggledRequested(showBar) {
            if (typeof desktopLyricBarWindow !== "undefined") {
                desktopLyricBarWindow.visible = showBar
            }
        }
        function onQuitRequested() { root.requestFullQuit() }
    }

    PlaylistView {
        id: playlistPopoutWindow
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        visible: false
    }

    EqualizerView {
        id: eqPopoutWindow
        musicLoader: musicLoader
        currentTheme: root.currentTheme
        visible: false
    }

    // Method A Compatibility Controller Shims (opens Drawer / Sheet inside Main Window by default, or delegates to Popout Window)
    QtObject {
        id: playlistWindow
        property alias activeTab: embeddedPlaylistPanel.activeTab
        readonly property bool visible: root.isPlaylistDrawerOpen || playlistPopoutWindow.visible

        function open() {
            if (playlistPopoutWindow.visible) {
                playlistPopoutWindow.open()
                return
            }
            root.isEqSheetOpen = false
            root.isSongInfoSheetOpen = false
            root.isPlaylistDrawerOpen = true
            embeddedPlaylistPanel.refreshSmartViews()
        }

        function close() {
            root.isPlaylistDrawerOpen = false
            playlistPopoutWindow.close()
        }

        function toggle() {
            if (playlistPopoutWindow.visible) {
                playlistPopoutWindow.close()
            } else if (root.isPlaylistDrawerOpen) {
                root.isPlaylistDrawerOpen = false
            } else {
                open()
            }
        }

        function popout() {
            root.isPlaylistDrawerOpen = false
            playlistPopoutWindow.activeTab = embeddedPlaylistPanel.activeTab
            playlistPopoutWindow.open()
        }

        function refreshSmartViews() {
            embeddedPlaylistPanel.refreshSmartViews()
            if (playlistPopoutWindow.visible) playlistPopoutWindow.refreshSmartViews()
        }
    }

    QtObject {
        id: equalizerWindow
        property alias currentTab: embeddedEqPanel.currentTab
        readonly property bool visible: root.isEqSheetOpen || eqPopoutWindow.visible

        function applyPreset(idx) {
            embeddedEqPanel.applyPreset(idx)
        }

        function open() {
            if (eqPopoutWindow.visible) {
                eqPopoutWindow.open()
                return
            }
            root.isPlaylistDrawerOpen = false
            root.isSongInfoSheetOpen = false
            root.isEqSheetOpen = true
        }

        function close() {
            root.isEqSheetOpen = false
            eqPopoutWindow.close()
        }

        function toggle() {
            if (eqPopoutWindow.visible) {
                eqPopoutWindow.close()
            } else if (root.isEqSheetOpen) {
                root.isEqSheetOpen = false
            } else {
                open()
            }
        }

        function popout() {
            root.isEqSheetOpen = false
            eqPopoutWindow.currentTab = embeddedEqPanel.currentTab
            eqPopoutWindow.open()
        }
    }

    QtObject {
        id: songInfoDialog
        property alias currentTab: embeddedSongInfoPanel.currentTab
        readonly property bool visible: root.isSongInfoSheetOpen

        function open() {
            root.isPlaylistDrawerOpen = false
            root.isEqSheetOpen = false
            root.isSongInfoSheetOpen = true
        }
        function close() {
            root.isSongInfoSheetOpen = false
        }
        function toggle() {
            if (root.isSongInfoSheetOpen) close()
            else open()
        }
    }

    FileDialog {
        id: addMusicDialog
        title: "Select Audio Files"
        fileMode: FileDialog.OpenFiles
        nameFilters: ["Audio Files (*.mp3 *.wav *.flac *.m4a *.aac *.ogg)", "All Files (*)"]
        onAccepted: {
            for (var i = 0; i < selectedFiles.length; i++) {
                musicLoader.addMusicFile(selectedFiles[i])
            }
        }
    }

    FolderDialog {
        id: addFolderDialog
        title: "Select Music Folder"
        onAccepted: {
            musicLoader.addMusicFolder(selectedFolder)
        }
    }

    KeyboardFunction {
        id: keyboardHandler
        musicLoader: musicLoader
        playlistWindow: playlistWindow
        equalizerWindow: equalizerWindow
        volumeBar: controlConsolePanel
        rootWindow: root
        focus: true
        Component.onCompleted: forceActiveFocus()
    }
}
